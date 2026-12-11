; Blockcraft ASM - multi-threaded voxel ray caster. Owner: P03 RENDER-CORE.
; Every pixel walks the block window (Amanatides & Woo DDA) until it meets a
; block, samples its tile, shades it with the light of the cell in front of
; the face, then applies water or lava, fog and the cloud layer. Writes
; framebuf and zbuf (distance along the view axis, f_far for the sky).
; The colours of the sky come from sky.asm, once per frame.
;
; Hooks it calls (fixed names):
;   view_setup_camera()            VIEW: fills cam_x/y/z, cam_yaw/pitch/roll
;   shape_trace(rcx = ray ctx)     SHAPES: non-cube blocks, see shapes.asm
;   render_entities(), render_particles(), view_render_hand()  after the world
;
; For other packages:
;   render_eye_medium      0 air, 1 the eye is under water, 2 in lava
;   render_crack_stage     0 none, 1..10: cracks drawn on the targeted cube
;   render_liquid_height(ecx x, edx y, r8d z) -> xmm0 surface height 0..1 of
;                          the liquid in that cell (0 if there is none)
%include "common.inc"

extern GetSystemInfo, CreateSemaphoreA, CreateEventA, CreateThread
extern ReleaseSemaphore, WaitForSingleObject, SetEvent, ExitProcess
extern GetEnvironmentVariableA

global render_init, render_frame, render_threads, light_bright, eye_underwater
global render_eye_medium, render_crack_stage, render_liquid_height
global render_world, render_packets, render_has_avx2

%define MAX_THREADS   16
%define ROWS_PER_JOB  4
%define LIQUID_BITS   (BF_WATER | BF_LAVA)

; our fields in the ray context, behind the RAY_CTX_SIZE bytes of structs.inc
%define LX_INW    (RAY_CTX_SIZE + 0)    ; eye under water and the ray still is
%define LX_SURF   (RAY_CTX_SIZE + 4)    ; water surface seen from below
%define LX_ID     (RAY_CTX_SIZE + 8)    ; liquid block id
%define LX_COL    (RAY_CTX_SIZE + 12)   ; colour behind the clouds
%define LX_DXN    (RAY_CTX_SIZE + 16)   ; unit view direction
%define LX_DYN    (RAY_CTX_SIZE + 20)
%define LX_DZN    (RAY_CTX_SIZE + 24)
%define LX_TIN    (RAY_CTX_SIZE + 28)
%define LX_NB     (RAY_CTX_SIZE + 32)   ; 8 neighbour ids (chests)
%define LX_FLAT   (RAY_CTX_SIZE + 48)   ; 4 floats: flat liquid surface
%define LX_TAG    (RAY_CTX_SIZE + 64)   ; 32 cells of the corner height cache
%define LX_HGT    (RAY_CTX_SIZE + 192)  ; 32 x 4 corner heights
%define LX_SIZE   (192 + 32 * 16)

; and behind those, eight rays that walk through open air together (AVX2):
; one dword per ray in each array
%define PK_DX     (RAY_CTX_SIZE + LX_SIZE)  ; direction
%define PK_DY     (PK_DX + 32)
%define PK_DZ     (PK_DX + 64)
%define PK_DLX    (PK_DX + 96)              ; distance between planes
%define PK_DLY    (PK_DX + 128)
%define PK_DLZ    (PK_DX + 160)
%define PK_LIM    (PK_DX + 192)             ; walk limit
%define PK_SX     (PK_DX + 224)             ; steps, -1 or 1
%define PK_SY     (PK_DX + 256)
%define PK_SZ     (PK_DX + 288)
%define PK_TX     (PK_DX + 320)             ; state of a ray that met something:
%define PK_TY     (PK_DX + 352)             ; next planes,
%define PK_TZ     (PK_DX + 384)
%define PK_T      (PK_DX + 416)             ; distance,
%define PK_IX     (PK_DX + 448)             ; cell (absolute)
%define PK_IY     (PK_DX + 480)
%define PK_IZ     (PK_DX + 512)
%define PK_FACE   (PK_DX + 544)             ; and the face it came through
%define PK_IDX    (PK_DX + 576)             ; cell indices of this step
%define PK_HITS   (PK_DX + 608)             ; bit i: ray i met something
%define PK_LANE   (PK_DX + 612)             ; the ray trace_ray is finishing
%define PK_SIZE   640
%define PACKET    8

section .rdata align=16
abs_mask:    dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
w256:        dw 256, 256, 256, 256, 0, 0, 0, 0
uw_tint:     dw 255, 205, 150, 0, 0, 0, 0, 0
f_one:       dd 1.0
f_neg_one:   dd -1.0
f_zero:      dd 0.0
f_half:      dd 0.5
f_two:       dd 2.0
f_four:      dd 4.0
f_8:         dd 8.0
f_9:         dd 9.0
f_16:        dd 16.0
f_64:        dd 64.0
f_256:       dd 256.0
f_512:       dd 512.0
f_pix_scale: dd 0.0038900            ; tan(35 deg) / 180 : 70 deg vertical fov
f_half_w:    dd -319.5
f_half_h:    dd -179.5
f_water_k:   dd 18.0
f_murk_k:    dd 11.0
f_lava_k:    dd 40.0
f_89:        dd 0.8888889
f_lod:       dd 40.0                 ; farther liquid surfaces are drawn flat
f_far:       dd 3.0e38
f_huge:      dd 1.0e30
f_uw_limit:  dd 28.0
f_lava_lim:  dd 4.0
f_15:        dd 15.0
f_095:       dd 0.95
f_005:       dd 0.05
f_horizon:   dd -0.03
f_orbit_min: dd 0.9
f_sun_inv:   dd 3.3333333            ; 1 / half size of the sun (tangent): 60
f_moon_inv:  dd 5.0                  ; and 40 blocks wide, 100 away (Blockcraft)
f_cloud_inv: dd 0.0833333            ; 12-block cloud cells
f_cloud_far: dd 420.0
f_cloud_fade: dd 0.4880952           ; 205 / f_cloud_far
f_tiny:      dd 0.00001
env_threads: db "BC_THREADS", 0
align 4
pk_columns:  dd 0, 1, 2, 3, 4, 5, 6, 7
pk_bits:     dd 1, 2, 4, 8, 16, 32, 64, 128
pk_one:      dd 1
pk_minus:    dd -1

section .data
align 4
render_crack_stage: dd 0
render_packets: dd 1                    ; 0: every ray alone (tests compare)

section .bss
alignb 16
ray_base_x:     resd 1
ray_base_y:     resd 1
ray_base_z:     resd 1
ray_du_x:       resd 1
ray_du_y:       resd 1
ray_du_z:       resd 1
ray_dv_x:       resd 1
ray_dv_y:       resd 1
ray_dv_z:       resd 1
fog_scale:      resd 1
ray_lim_h:      resd 1                  ; walk limit over horizontal length
ray_lim_max:    resd 1                  ; and as a plain ray distance
eye_underwater: resd 1
render_eye_medium: resd 1
eye_cell_liquid: resd 1                 ; trace the eye's own cell too (liquid
                                        ; or a shape in it)
cloud_side:     resd 1                  ; eye below -1, inside 0, above 1
next_row:       resd 1
active_jobs:    resd 1
render_threads: resd 1
render_has_avx2: resd 1
packet_frame:   resd 1                  ; this frame's rays walk in packets
pk_dead:        resd 1                  ; index of pk_air from world_blocks
pk_air:         resd 1                  ; always zero: a ray that has left
light_bright:   resd 16              ; brightness 0..256 of light level 0..15
alignb 8
sem_start:      resq 1
ev_done:        resq 1
ray_tiles:      resb 256 * 4         ; blk_tiles as drawn this frame
env_buf:        resb 16

section .text

; eax = eax * (256 - ecx) / 256 + edx * ecx / 256, per channel
blend:
    movd xmm12, eax
    pmovzxbw xmm12, xmm12
    movd xmm13, edx
    pmovzxbw xmm13, xmm13
    movd xmm14, ecx
    pshuflw xmm14, xmm14, 0
    movdqa xmm15, [w256]
    psubw xmm15, xmm14
    pmullw xmm12, xmm15
    pmullw xmm13, xmm14
    paddw xmm12, xmm13
    psrlw xmm12, 8
    packuswb xmm12, xmm12
    movd eax, xmm12
    ret

; ================================================================ sky
; eax = sky colour along the ray at [rbp] (gradient and dawn glow, the colour
; the fog fades to). Fills LX_DXN..LX_DZN.
; clobbers eax ecx edx xmm8-xmm15
ray_sky_base:
    movss xmm8, [rbp + R_DX]
    movss xmm9, [rbp + R_DY]
    movss xmm10, [rbp + R_DZ]
    movaps xmm11, xmm8
    mulss xmm11, xmm11
    movaps xmm12, xmm9
    mulss xmm12, xmm12
    addss xmm11, xmm12
    movaps xmm12, xmm10
    mulss xmm12, xmm12
    addss xmm11, xmm12
    rsqrtss xmm11, xmm11
    mulss xmm8, xmm11
    mulss xmm9, xmm11
    mulss xmm10, xmm11
    movss [rbp + LX_DXN], xmm8
    movss [rbp + LX_DYN], xmm9
    movss [rbp + LX_DZN], xmm10
    movaps xmm11, xmm9
    mulss xmm11, [f_512]
    cvttss2si ecx, xmm11
    xor eax, eax
    test ecx, ecx
    cmovs ecx, eax
    mov eax, 255
    cmp ecx, eax
    cmovg ecx, eax
    lea rdx, [sky_grad]
    mov eax, [rdx + rcx * 4]
    cmp dword [sky_dusk], 0
    je .done
    mulss xmm8, [sky_dusk_dir]       ; towards the sun's horizon
    comiss xmm8, [f_zero]
    jbe .done
    andps xmm9, [abs_mask]
    mulss xmm9, [f_four]
    movss xmm11, [f_one]
    subss xmm11, xmm9
    comiss xmm11, [f_zero]
    jbe .done
    mulss xmm8, xmm8
    mulss xmm8, xmm11
    cvtsi2ss xmm9, dword [sky_dusk]
    mulss xmm8, xmm9
    cvttss2si ecx, xmm8
    mov edx, [sky_dusk_colour]
    jmp blend
.done:
    ret

; eax = the whole sky along the ray: base colour plus sun, moon and stars
; clobbers eax ecx edx esi edi xmm8-xmm15
ray_sky_full:
    call ray_sky_base
    movss xmm9, [rbp + LX_DYN]
    comiss xmm9, [f_horizon]
    jbe .done
    ; the direction in the turning sky: ds towards the sun, dt across it
    movss xmm8, [rbp + LX_DXN]
    movss xmm10, [rbp + LX_DZN]      ; dz
    movaps xmm11, xmm8
    mulss xmm11, [sky_sun_x]
    movaps xmm12, xmm9
    mulss xmm12, [sky_sun_y]
    addss xmm11, xmm12               ; ds
    mulss xmm8, [sky_sun_y]
    mulss xmm9, [sky_sun_x]
    subss xmm8, xmm9                 ; dt
    movaps xmm12, xmm11
    andps xmm12, [abs_mask]
    comiss xmm12, [f_orbit_min]
    jbe .stars
    ; sun (ahead) or moon (behind): a square texture, 128 or 32 texels a side
    movaps xmm13, xmm10
    divss xmm13, xmm12               ; u
    movaps xmm14, xmm8
    divss xmm14, xmm12               ; v
    movss xmm15, [f_sun_inv]
    movss xmm12, [f_64]              ; half a side in texels
    mov edi, 128
    lea rsi, [sky_sun_tex]
    comiss xmm11, [f_zero]
    ja .body
    movss xmm15, [f_moon_inv]
    movss xmm12, [f_16]
    mov edi, 32
    lea rsi, [sky_moon_tex]
.body:
    mulss xmm13, xmm15
    mulss xmm14, xmm15
    addss xmm13, [f_one]
    addss xmm14, [f_one]
    mulss xmm13, xmm12
    mulss xmm14, xmm12
    roundss xmm13, xmm13, 1
    roundss xmm14, xmm14, 1
    cvttss2si ecx, xmm13
    cvttss2si edx, xmm14
    cmp ecx, edi
    jae .stars
    cmp edx, edi
    jae .stars
    imul edx, edi
    add edx, ecx
    mov edx, [rsi + rdx * 4]
    test edx, edx
    jz .stars
    movd xmm8, eax
    movd xmm9, edx
    paddusb xmm8, xmm9
    movd eax, xmm8
    ret
.stars:
    cmp dword [sky_stars], 0
    je .done
    ; dominant axis picks a face of a cube around the sky; its 512 x 512
    ; cells hold a star here and there
    movaps xmm12, xmm11
    andps xmm12, [abs_mask]          ; |ds|
    movaps xmm13, xmm8
    andps xmm13, [abs_mask]          ; |dt|
    movaps xmm14, xmm10
    andps xmm14, [abs_mask]          ; |dz|
    comiss xmm12, xmm13
    jb .not_s
    comiss xmm12, xmm14
    jb .face_z
    movaps xmm15, xmm11              ; major ds
    movaps xmm13, xmm8
    movaps xmm14, xmm10
    xor esi, esi
    jmp .face
.not_s:
    comiss xmm13, xmm14
    jb .face_z
    movaps xmm15, xmm8               ; major dt
    movaps xmm13, xmm11
    movaps xmm14, xmm10
    mov esi, 2
    jmp .face
.face_z:
    movaps xmm15, xmm10              ; major dz
    movaps xmm13, xmm11
    movaps xmm14, xmm8
    mov esi, 4
.face:
    comiss xmm15, [f_zero]
    jae .positive
    inc esi
.positive:
    andps xmm15, [abs_mask]
    divss xmm13, xmm15
    divss xmm14, xmm15
    mulss xmm13, [f_256]
    mulss xmm14, [f_256]
    cvttss2si ecx, xmm13             ; -256..256
    cvttss2si edx, xmm14
    add ecx, 256
    add edx, 256
    shl edx, 10
    or ecx, edx
    shl esi, 20
    or ecx, esi
    imul ecx, ecx, 0x9E3779B1
    mov edx, ecx
    shr edx, 15
    xor ecx, edx
    imul ecx, ecx, 0x85EBCA6B
    mov edx, ecx
    shr edx, 13
    xor ecx, edx
    test ecx, 0x3FF
    jnz .done
    shr ecx, 16
    and ecx, 127
    add ecx, 128
    imul ecx, [sky_stars]
    shr ecx, 8
    imul ecx, ecx, 0x00010101
    movd xmm8, eax
    movd xmm9, ecx
    paddusb xmm8, xmm9
    movd eax, xmm8
.done:
    ret

; ---------------------------------------------------------------- clouds
; eax = colour of what is behind, xmm6 = its distance -> eax with the cloud
; layer in front of it. Ends a ray: clobbers all scratch registers.
clouds_over:
    mov [rbp + LX_COL], eax
    movss xmm8, [rbp + R_DY]
    movss xmm9, [sky_cloud_lo]
    subss xmm9, [cam_y]
    movss xmm10, [sky_cloud_hi]
    subss xmm10, [cam_y]
    movaps xmm11, xmm8
    andps xmm11, [abs_mask]
    comiss xmm11, [f_tiny]
    ja .sloped
    comiss xmm9, [f_zero]            ; level ray: only inside the layer
    ja .none
    comiss xmm10, [f_zero]
    jb .none
    xorps xmm9, xmm9
    movaps xmm10, xmm6
    jmp .range
.sloped:
    divss xmm9, xmm8
    divss xmm10, xmm8
    movaps xmm11, xmm9
    minss xmm9, xmm10                ; t0
    maxss xmm10, xmm11               ; t1
    maxss xmm9, [f_zero]
    minss xmm10, xmm6
.range:
    movss xmm11, [rbp + R_DX]
    mulss xmm11, xmm11
    movss xmm12, [rbp + R_DZ]
    mulss xmm12, xmm12
    addss xmm11, xmm12
    sqrtss xmm11, xmm11              ; horizontal length of the direction
    movss xmm12, [f_cloud_far]
    divss xmm12, xmm11
    minss xmm10, xmm12
    comiss xmm9, xmm10
    ja .none
    ; x: xmm12 distance per cell, xmm14 distance of the next border
    movss xmm8, [rbp + R_DX]
    mulss xmm8, [f_cloud_inv]
    movss xmm14, [cam_x]
    addss xmm14, [sky_cloud_ox]
    mulss xmm14, [f_cloud_inv]
    movaps xmm12, xmm8
    mulss xmm12, xmm9
    addss xmm14, xmm12
    roundss xmm12, xmm14, 1
    cvttss2si esi, xmm12             ; cell x
    subss xmm14, xmm12
    movss xmm12, [f_one]
    divss xmm12, xmm8
    andps xmm12, [abs_mask]
    mov r8d, -1
    comiss xmm8, [f_zero]
    jb .x_set
    mov r8d, 1
    movss xmm8, [f_one]
    subss xmm8, xmm14
    movaps xmm14, xmm8
.x_set:
    mulss xmm14, xmm12
    addss xmm14, xmm9
    ; z: xmm13, xmm15
    movss xmm8, [rbp + R_DZ]
    mulss xmm8, [f_cloud_inv]
    movss xmm15, [cam_z]
    addss xmm15, [sky_cloud_oz]
    mulss xmm15, [f_cloud_inv]
    movaps xmm13, xmm8
    mulss xmm13, xmm9
    addss xmm15, xmm13
    roundss xmm13, xmm15, 1
    cvttss2si edi, xmm13             ; cell z
    subss xmm15, xmm13
    movss xmm13, [f_one]
    divss xmm13, xmm8
    andps xmm13, [abs_mask]
    mov r9d, -1
    comiss xmm8, [f_zero]
    jb .z_set
    mov r9d, 1
    movss xmm8, [f_one]
    subss xmm8, xmm15
    movaps xmm15, xmm8
.z_set:
    mulss xmm15, xmm13
    addss xmm15, xmm9

    lea rdx, [sky_cloud_map]
    mov eax, edi
    and eax, 255
    shl eax, 8
    mov ecx, esi
    and ecx, 255
    or eax, ecx
    cmp byte [rdx + rax], 0
    jne .face_y
    mov ecx, 48
.walk:
    comiss xmm14, xmm15
    ja .step_z
    movaps xmm9, xmm14
    addss xmm14, xmm12
    add esi, r8d
    mov r10d, 2                      ; x side shade
    jmp .test
.step_z:
    movaps xmm9, xmm15
    addss xmm15, xmm13
    add edi, r9d
    mov r10d, 3
.test:
    comiss xmm9, xmm10
    ja .none
    mov eax, edi
    and eax, 255
    shl eax, 8
    mov ebx, esi
    and ebx, 255
    or eax, ebx
    cmp byte [rdx + rax], 0
    jne .hit
    dec ecx
    jnz .walk
    jmp .none
.face_y:
    xor r10d, r10d                   ; underside
    cmp dword [opt_fancy], 0
    je .flat_sheet
    movss xmm8, [rbp + R_DY]
    comiss xmm8, [f_zero]
    ja .hit
.flat_sheet:
    mov r10d, 1                      ; top
.hit:
    mulss xmm9, xmm11                ; horizontal distance
    mulss xmm9, [f_cloud_fade]
    cvttss2si ecx, xmm9
    mov edx, 205
    sub edx, ecx
    jle .none
    mov ecx, edx
    lea rdx, [sky_cloud_colour]
    mov edx, [rdx + r10 * 4]
    mov eax, [rbp + LX_COL]
    jmp blend
.none:
    mov eax, [rbp + LX_COL]
    ret

; ================================================================ liquids
; corner heights (0..1) of the liquid of class eax (BF_WATER / BF_LAVA) in the
; cell (r8d, r9d, r10d) -> 4 floats at rdi: (x0 z0) (x1 z0) (x0 z1) (x1 z1).
; Each corner averages the four cells around it; sources weigh more, open
; cells pull the surface down, the same liquid above fills it to the top.
; clobbers eax ecx edx esi xmm8 xmm9
liquid_corners:
    push rbx
    push r11
    push r12
    push r13
    push r14
    push r15
    mov r15d, eax
    xor ebx, ebx                     ; corner
.corner:
    xor r11d, r11d                   ; air share in ninths
    xor r12d, r12d                   ; weight
    xor r13d, r13d                   ; cell 0..3
.cell:
    mov ecx, ebx
    and ecx, 1
    mov eax, r13d
    and eax, 1
    lea ecx, [rcx + rax - 1]
    add ecx, r8d
    and ecx, WMASK
    mov edx, ebx
    shr edx, 1
    mov eax, r13d
    shr eax, 1
    lea edx, [rdx + rax - 1]
    add edx, r10d
    and edx, WMASK
    shl edx, WBITS
    or edx, ecx
    mov eax, r9d
    shl eax, WY_SHIFT
    or edx, eax                      ; cell index
    lea rsi, [world_blocks]
    lea r14, [blk_flags]
    cmp r9d, WORLD_H - 1
    jae .this_level
    movzx eax, byte [rsi + rdx + (1 << WY_SHIFT)]
    test [r14 + rax * 4], r15d
    jnz .full
.this_level:
    movzx eax, byte [rsi + rdx]
    mov eax, [r14 + rax * 4]
    test eax, r15d
    jnz .liquid
    test eax, BF_SOLID
    jnz .next
    add r11d, 9                      ; an open cell: all air
    inc r12d
    jmp .next
.liquid:
    lea rsi, [world_data]
    movzx eax, byte [rsi + rdx]
    and eax, 15
    cmp eax, 8                       ; 8+ falling: as full as a source
    jb .level
    xor eax, eax
.level:
    inc eax                          ; ninths of air: 1 source .. 8
    cmp eax, 1
    jne .flowing
    add r11d, 10
    add r12d, 10
.flowing:
    add r11d, eax
    inc r12d
.next:
    inc r13d
    cmp r13d, 4
    jb .cell
    test r12d, r12d
    jz .full
    cvtsi2ss xmm8, r11d
    imul r12d, r12d, 9
    cvtsi2ss xmm9, r12d
    divss xmm8, xmm9
    movss xmm9, [f_one]
    subss xmm9, xmm8
    movss [rdi + rbx * 4], xmm9
    jmp .corner_done
.full:
    mov dword [rdi + rbx * 4], __float32__(1.0)
.corner_done:
    inc ebx
    cmp ebx, 4
    jb .corner
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop rbx
    ret

; height of the ray above the surface at distance %1 -> %2 (negative: below)
; xmm12-14: ray origin inside the cell; rdi: corner heights
%macro ABOVE_SURFACE 2
    movaps xmm9, %1
    mulss xmm9, [rbp + R_DX]
    addss xmm9, xmm12                ; u
    maxss xmm9, [f_zero]
    minss xmm9, [f_one]
    movaps xmm10, %1
    mulss xmm10, [rbp + R_DZ]
    addss xmm10, xmm14               ; v
    maxss xmm10, [f_zero]
    minss xmm10, [f_one]
    movss xmm11, [rdi + 4]
    subss xmm11, [rdi]
    mulss xmm11, xmm9
    addss xmm11, [rdi]               ; z0 edge
    movss xmm15, [rdi + 12]
    subss xmm15, [rdi + 8]
    mulss xmm15, xmm9
    addss xmm15, [rdi + 8]           ; z1 edge
    subss xmm15, xmm11
    mulss xmm15, xmm10
    addss xmm11, xmm15               ; height at (u, v)
    movaps %2, %1
    mulss %2, [rbp + R_DY]
    addss %2, xmm13
    subss %2, xmm11
%endmacro

; the ray is in liquid cell edx (class ecx), entered through face ebx at xmm6
; -> eax = 0 it passes above the surface; 1 hit at xmm6, edi = 1 on the
; surface. LX_ID holds the block id. clobbers ecx edx esi xmm8-xmm15
liquid_hit:
    cmp r9d, WORLD_H - 1
    jae .surface
    movzx esi, byte [r14 + rdx + (1 << WY_SHIFT)]
    lea rdi, [blk_flags]
    test [rdi + rsi * 4], ecx
    jz .surface
    ; the same liquid above: a full cube
    xor edi, edi
    cmp ebx, 1
    jne .full_done
    test r12d, r12d
    sets dil
.full_done:
    mov eax, 1
    ret
.surface:
    comiss xmm6, [f_lod]
    ja .flat
    mov eax, edx
    shr eax, 9
    lea eax, [rax + rax * 4]
    add eax, edx
    and eax, 31
    mov edi, eax
    shl edi, 4
    lea rdi, [rbp + rdi + LX_HGT]
    cmp [rbp + rax * 4 + LX_TAG], edx
    je .have
    mov [rbp + rax * 4 + LX_TAG], edx
    mov eax, ecx
    call liquid_corners
    jmp .have
.flat:
    lea rsi, [world_data]
    movzx eax, byte [rsi + rdx]
    and eax, 15
    cmp eax, 8
    jb .flat_level
    xor eax, eax
.flat_level:
    neg eax
    add eax, 8
    cvtsi2ss xmm8, eax
    divss xmm8, [f_9]
    shufps xmm8, xmm8, 0
    movups [rbp + LX_FLAT], xmm8
    lea rdi, [rbp + LX_FLAT]
.have:
    ; the ray origin relative to this cell
    mov eax, r8d
    sub eax, [world_origin_x]
    cvtsi2ss xmm8, eax
    movss xmm12, [cam_x]
    subss xmm12, xmm8
    cvtsi2ss xmm8, r9d
    movss xmm13, [cam_y]
    subss xmm13, xmm8
    mov eax, r10d
    sub eax, [world_origin_z]
    cvtsi2ss xmm8, eax
    movss xmm14, [cam_z]
    subss xmm14, xmm8
    ABOVE_SURFACE xmm6, xmm8
    comiss xmm8, [f_zero]
    ja .over
    ; entered below the surface: the side (or bottom) of the body
    xor edi, edi
    cmp ebx, 1
    jne .below_done
    test r12d, r12d
    sets dil
.below_done:
    mov eax, 1
    ret
.over:
    movss [rbp + LX_TIN], xmm8       ; height above on the way in
    movaps xmm8, xmm0
    minss xmm8, xmm1
    minss xmm8, xmm2                 ; where the ray leaves the cell
    ABOVE_SURFACE xmm8, xmm15
    comiss xmm15, [f_zero]
    ja .pass
    ; it crosses the surface inside this cell
    movss xmm9, [rbp + LX_TIN]
    movaps xmm10, xmm9
    subss xmm10, xmm15
    divss xmm9, xmm10
    subss xmm8, xmm6
    mulss xmm8, xmm9
    addss xmm6, xmm8
    mov ebx, 1
    mov edi, 1
    mov eax, 1
    ret
.pass:
    xor eax, eax
    ret

; eax = shaded colour of the liquid (LX_ID) at xmm6; edi = 1 surface,
; ebx = face; r8-r10 the cell. clobbers ecx edx esi xmm8 xmm9
liquid_colour:
    mov eax, [rbp + LX_ID]
    mov esi, eax
    shr esi, 1
    and esi, 1                       ; 0 water, 1 lava
    test edi, edi
    jnz .top
    cmp ebx, 1
    je .top
    ; a side: the flowing tile (textures.asm scrolls it)
    and eax, ~1
    lea rcx, [ray_tiles]
    movzx eax, byte [rcx + rax * 4 + 2]
    movss xmm8, [rbp + R_DZ]
    movss xmm9, [cam_z]
    test ebx, ebx
    jz .side_u
    movss xmm8, [rbp + R_DX]
    movss xmm9, [cam_x]
.side_u:
    mulss xmm8, xmm6
    addss xmm8, xmm9
    mulss xmm8, [f_16]
    cvttss2si ecx, xmm8
    movss xmm8, [rbp + R_DY]
    mulss xmm8, xmm6
    addss xmm8, [cam_y]
    mulss xmm8, [f_16]
    cvttss2si edx, xmm8
    not edx
    mov edi, 225
    test ebx, ebx
    jnz .fetch
    mov edi, 200
    jmp .fetch
.top:
    or eax, 1                        ; the still tile
    lea rcx, [ray_tiles]
    movzx eax, byte [rcx + rax * 4]
    movss xmm8, [rbp + R_DX]
    mulss xmm8, xmm6
    addss xmm8, [cam_x]
    mulss xmm8, [f_16]
    cvttss2si ecx, xmm8
    movss xmm8, [rbp + R_DZ]
    mulss xmm8, xmm6
    addss xmm8, [cam_z]
    mulss xmm8, [f_16]
    cvttss2si edx, xmm8
    mov edi, 256
.fetch:
    and ecx, 15
    and edx, 15
    shl eax, 8
    shl edx, 4
    or eax, edx
    or eax, ecx
    movd xmm8, [r15 + rax * 4]
    test esi, esi
    jnz .shade                       ; lava glows
    ; water: a side takes the light in front of it, the surface the
    ; brighter of its cell and the one above
    mov eax, r8d
    mov edx, r10d
    cmp edi, 256
    je .at
    test ebx, ebx
    jnz .front_z
    sub eax, r11d
    jmp .at
.front_z:
    sub edx, r13d
.at:
    and edx, WMASK
    shl edx, WBITS
    and eax, WMASK
    or edx, eax
    mov eax, r9d
    shl eax, WY_SHIFT
    or edx, eax
    mov ecx, 15
    cmp r9d, WORLD_H - 1
    jae .lit
    lea rsi, [world_light]
    movzx ecx, byte [rsi + rdx]
    mov eax, ecx
    cmp edi, 256
    jne .two
    movzx eax, byte [rsi + rdx + (1 << WY_SHIFT)]
.two:
    mov edx, ecx
    shr edx, 4
    mov esi, eax
    shr esi, 4
    cmp edx, esi
    cmovl edx, esi                   ; sky
    sub edx, [sky_darken]
    mov esi, 0
    cmovs edx, esi
    and ecx, 15
    and eax, 15
    cmp ecx, eax
    cmovl ecx, eax                   ; block
    cmp ecx, edx
    cmovl ecx, edx
.lit:
    lea rax, [light_bright]
    imul edi, [rax + rcx * 4]
    shr edi, 8
.shade:
    movd xmm9, edi
    pshuflw xmm9, xmm9, 0
    pmovzxbw xmm8, xmm8
    pmullw xmm8, xmm9
    psrlw xmm8, 8
    packuswb xmm8, xmm8
    movd eax, xmm8
    ret

; the underwater ray reaches open air at xmm6 (face ebx)
leave_water:
    mov dword [rbp + LX_INW], 0
    movss [rbp + R_WT], xmm6
    cmp ebx, 1
    jne .done
    test r12d, r12d
    js .done
    ; the surface seen from below
    movss xmm8, [rbp + R_DX]
    mulss xmm8, xmm6
    addss xmm8, [cam_x]
    mulss xmm8, [f_16]
    cvttss2si ecx, xmm8
    movss xmm8, [rbp + R_DZ]
    mulss xmm8, xmm6
    addss xmm8, [cam_z]
    mulss xmm8, [f_16]
    cvttss2si edx, xmm8
    and ecx, 15
    and edx, 15
    shl edx, 4
    or edx, ecx
    movzx eax, byte [ray_tiles + B_WATER * 4]
    shl eax, 8
    or eax, edx
    mov eax, [r15 + rax * 4]
    mov [rbp + LX_SURF], eax
.done:
    ret

; ================================================================ cube faces
; sample block eax where the ray met face ebx (0 x, 1 y, 2 z) at distance xmm6
; out: edx texel, ecx / esi = position on the face in 64ths
; clobbers eax edi xmm8 xmm9
texel_at:
    cmp ebx, 1
    je .y_face
    test ebx, ebx
    jnz .z_face
    movss xmm8, [rbp + R_DZ]
    mulss xmm8, xmm6
    addss xmm8, [cam_z]
    jmp .side
.z_face:
    movss xmm8, [rbp + R_DX]
    mulss xmm8, xmm6
    addss xmm8, [cam_x]
.side:
    movss xmm9, [rbp + R_DY]
    mulss xmm9, xmm6
    addss xmm9, [cam_y]
    mulss xmm8, [f_64]
    mulss xmm9, [f_64]
    cvttss2si ecx, xmm8
    cvttss2si esi, xmm9
    and ecx, 63
    and esi, 63
    xor esi, 63                      ; texture row 0 is the top of the block
    ; faces +x and -z are seen with the axis running leftwards: unmirror
    test ebx, ebx
    jnz .flip_z
    test r11d, r11d
    jns .oriented
    xor ecx, 63
    jmp .oriented
.flip_z:
    test r13d, r13d
    js .oriented
    xor ecx, 63
.oriented:
    lea rdi, [ray_tiles]
    mov edx, [rdi + rax * 4]         ; top, bottom, side, front
    shr edx, 16
    cmp dl, dh
    je .plain_side
    call front_tile                  ; eax = tile
    jmp .tile
.plain_side:
    mov edi, 2
    jmp .fetch
.y_face:
    movss xmm8, [rbp + R_DX]
    mulss xmm8, xmm6
    addss xmm8, [cam_x]
    movss xmm9, [rbp + R_DZ]
    mulss xmm9, xmm6
    addss xmm9, [cam_z]
    mulss xmm8, [f_64]
    mulss xmm9, [f_64]
    cvttss2si ecx, xmm8
    cvttss2si esi, xmm9
    and ecx, 63
    and esi, 63
    xor edi, edi                     ; top tile
    test r12d, r12d
    js .fetch
    mov edi, 1                       ; bottom tile
.fetch:
    lea rax, [rax * 4 + rdi]
    lea rdi, [ray_tiles]
    movzx eax, byte [rdi + rax]
.tile:
    shl eax, 8
    mov edi, esi
    and edi, 0x3C
    shl edi, 2                       ; (row / 4) * 16
    add eax, edi
    mov edi, ecx
    shr edi, 2
    add eax, edi
    mov edx, [r15 + rax * 4]
    ret

; eax = block id at (r8d + ecx, r9d, r10d + edx). clobbers ecx edx
nb_at:
    add edx, r10d
    and edx, WMASK
    shl edx, WBITS
    add ecx, r8d
    and ecx, WMASK
    or edx, ecx
    mov eax, r9d
    shl eax, WY_SHIFT
    or edx, eax
    lea rcx, [world_blocks]
    movzx eax, byte [rcx + rdx]
    ret

%macro NEIGHBOUR 3                   ; slot, dx, dz
    mov ecx, %2
    mov edx, %3
    call nb_at
    mov [rbp + LX_NB + %1], al
%endmacro
%macro OPAQUE_NB 2                   ; reg32 = BF_OPAQUE bit of neighbour slot
    movzx eax, byte [rbp + LX_NB + %2]
    lea rdx, [blk_flags]
    mov %1, [rdx + rax * 4]
    and %1, BF_OPAQUE
%endmacro

; the side tile of a block with a front: eax = id, face from ebx and the step
; -> eax = tile number. The crafting table shows its front on the z faces.
; Chests and furnaces turn it away from opaque neighbours (a furnace with a
; face 2..5 in its data uses that instead); two chests share one wide front.
; preserves ecx esi
front_tile:
    push rcx
    push rsi
    mov [rbp + LX_NB + 7], al        ; id
    mov edi, eax
    mov esi, 4                       ; face 4 -x, 5 +x, 2 -z, 3 +z
    test ebx, ebx
    jnz .z
    test r11d, r11d
    jns .have
    mov esi, 5
    jmp .have
.z:
    mov esi, 2
    test r13d, r13d
    jns .have
    mov esi, 3
.have:
    cmp edi, B_CHEST
    je .chest
    cmp edi, B_FURNACE
    je .furnace
    cmp edi, B_FURNACE_LIT
    je .furnace
    cmp esi, 4                       ; crafting table
    jb .front
    jmp .side
.furnace:
    WINDEX eax, r8d, r9d, r10d, edx
    lea rdx, [world_data]
    movzx edi, byte [rdx + rax]
    and edi, 15
    sub edi, 2
    cmp edi, 3
    ja .from_walls
    add edi, 2
    jmp .pick_face
.from_walls:
    NEIGHBOUR 0, 0, -1
    NEIGHBOUR 1, 0, 1
    NEIGHBOUR 2, -1, 0
    NEIGHBOUR 3, 1, 0
    jmp .single
.side:
    mov edi, 2
    jmp .row
.front:
    mov edi, 3
.row:
    movzx eax, byte [rbp + LX_NB + 7]
    lea rax, [rax * 4 + rdi]
    lea rdi, [ray_tiles]
    movzx eax, byte [rdi + rax]
    jmp .out
.chest:
    NEIGHBOUR 0, 0, -1               ; north
    NEIGHBOUR 1, 0, 1                ; south
    NEIGHBOUR 2, -1, 0               ; west
    NEIGHBOUR 3, 1, 0                ; east
    cmp byte [rbp + LX_NB + 0], B_CHEST
    je .along_z
    cmp byte [rbp + LX_NB + 1], B_CHEST
    je .along_z
    cmp byte [rbp + LX_NB + 2], B_CHEST
    je .along_x
    cmp byte [rbp + LX_NB + 3], B_CHEST
    je .along_x
.single:                             ; the front turns away from a wall
    mov edi, 3
    OPAQUE_NB ecx, 0
    test ecx, ecx
    jnz .s_checked                   ; wall to the north: stays +z
    OPAQUE_NB ecx, 1
    test ecx, ecx
    jz .s_checked
    mov edi, 2
.s_checked:
    OPAQUE_NB ecx, 2
    OPAQUE_NB eax, 3
    cmp ecx, eax
    je .pick_face
    mov edi, 5
    test ecx, ecx
    jnz .pick_face
    mov edi, 4
.pick_face:                          ; edi = the front face
    cmp edi, esi
    je .front
    jmp .side
.along_x:                            ; a pair along x faces +z or -z
    cmp esi, 4
    jae .side
    mov edi, 1                       ; partner's offset
    cmp byte [rbp + LX_NB + 2], B_CHEST
    jne .x_partner
    mov edi, -1
.x_partner:
    NEIGHBOUR 4, edi, -1
    NEIGHBOUR 5, edi, 1
    xor edx, edx
    cmp esi, 3
    sete dl
    cmp edi, 1
    sete al
    xor al, dl                       ; 0 when this half is on the left
    push rax
    mov edi, 3
    OPAQUE_NB ecx, 0
    OPAQUE_NB eax, 4
    or ecx, eax
    jnz .x_faced
    OPAQUE_NB ecx, 1
    OPAQUE_NB eax, 5
    or ecx, eax
    jz .x_faced
    mov edi, 2
.x_faced:
    jmp .halves
.along_z:                            ; a pair along z faces +x or -x
    cmp esi, 4
    jb .side
    mov edi, 1
    cmp byte [rbp + LX_NB + 0], B_CHEST
    jne .z_partner
    mov edi, -1
.z_partner:
    NEIGHBOUR 4, -1, edi
    NEIGHBOUR 5, 1, edi
    xor edx, edx
    cmp esi, 5
    sete dl
    cmp edi, -1
    sete al
    xor al, dl
    push rax
    mov edi, 5
    OPAQUE_NB ecx, 2
    OPAQUE_NB eax, 4
    or ecx, eax
    jnz .halves
    OPAQUE_NB ecx, 3
    OPAQUE_NB eax, 5
    or ecx, eax
    jz .halves
    mov edi, 4
.halves:                             ; edi = front face, [rsp] 0 = left half
    pop rax
    mov ecx, T_CHEST_L_FRONT
    mov edx, T_CHEST_L_BACK
    test al, al
    jz .pick
    mov ecx, T_CHEST_R_FRONT
    mov edx, T_CHEST_R_BACK
.pick:
    cmp edi, esi
    cmovne ecx, edx
    mov eax, ecx
.out:
    pop rsi
    pop rcx
    ret

; ================================================================ the ray
; call the shape hook for the cell being tested (eax = id, edx = cell index)
; out: eax = 0 miss, 1 hit (R_HIT_T, R_HIT_COL), 2 draw as a cube
shape_call:
    mov [rbp + R_ID], eax
    lea rcx, [world_data]
    movzx ecx, byte [rcx + rdx]
    mov [rbp + R_DATAV], ecx
    lea rcx, [world_light]
    movzx ecx, byte [rcx + rdx]
    mov [rbp + R_LIGHT], ecx
    cmp eax, B_SLAB
    je .partial
    cmp eax, B_FARMLAND
    jne .light_set
.partial:
    push rax
    call light_neighbor_max          ; edx = cell index
    mov [rbp + R_LIGHT], eax
    pop rax
.light_set:
    mov [rbp + R_CX], r8d
    mov [rbp + R_CY], r9d
    mov [rbp + R_CZ], r10d
    mov [rbp + R_FACE], ebx
    movss [rbp + R_TIN], xmm6
    movaps xmm8, xmm0
    minss xmm8, xmm1
    minss xmm8, xmm2
    movss [rbp + R_TOUT], xmm8
    movss [rbp + R_SAVE], xmm0
    movss [rbp + R_SAVE + 4], xmm1
    movss [rbp + R_SAVE + 8], xmm2
    movss [rbp + R_SAVE + 12], xmm3
    movss [rbp + R_SAVE + 16], xmm4
    movss [rbp + R_SAVE + 20], xmm5
    mov [rbp + R_SAVE + 24], r8d
    mov [rbp + R_SAVE + 28], r9d
    mov [rbp + R_SAVE + 32], r10d
    mov [rbp + R_SAVE + 36], r11d
    sub rsp, 48                      ; rsp is 16-aligned here (two calls deep)
    mov rcx, rbp
    call shape_trace
    add rsp, 48
    movss xmm0, [rbp + R_SAVE]
    movss xmm1, [rbp + R_SAVE + 4]
    movss xmm2, [rbp + R_SAVE + 8]
    movss xmm3, [rbp + R_SAVE + 12]
    movss xmm4, [rbp + R_SAVE + 16]
    movss xmm5, [rbp + R_SAVE + 20]
    mov r8d, [rbp + R_SAVE + 24]
    mov r9d, [rbp + R_SAVE + 28]
    mov r10d, [rbp + R_SAVE + 32]
    mov r11d, [rbp + R_SAVE + 36]
    ret

%macro AXIS_SETUP 6                  ; dir slot, origin, cell, step, tmax, delta
    movss xmm8, [rbp + %1]
    movss %6, [f_one]
    divss %6, xmm8
    andps %6, [abs_mask]
    movss xmm9, [%2]
    roundss xmm10, xmm9, 1
    cvttss2si %3, xmm10
    subss xmm9, xmm10
    mov %4, 1
    movss %5, [f_one]
    subss %5, xmm9
    comiss xmm8, [f_zero]
    jae %%forward
    mov %4, -1
    movaps %5, xmm9
%%forward:
    mulss %5, %6
%endmacro

; eax = colour of the ray at [rbp]. clobbers everything except rbp and rsp
; xmm0-2 next plane distance, xmm3-5 plane spacing, xmm6 distance, xmm7 limit
; r8-r10 cell (absolute), r11-r13 step, r14 world, r15 tiles, ebx face
trace_ray:
    lea r14, [world_blocks]
    lea r15, [tiles]
    mov dword [rbp + R_WATER], 0
    mov dword [rbp + LX_SURF], 0
    mov eax, [eye_underwater]
    mov [rbp + LX_INW], eax
    AXIS_SETUP R_DX, cam_x, r8d, r11d, xmm0, xmm3
    AXIS_SETUP R_DY, cam_y, r9d, r12d, xmm1, xmm4
    AXIS_SETUP R_DZ, cam_z, r10d, r13d, xmm2, xmm5
    add r8d, [world_origin_x]
    add r10d, [world_origin_z]
    ; walk no farther than the fog reaches
    movss xmm8, [rbp + R_DX]
    mulss xmm8, xmm8
    movss xmm9, [rbp + R_DZ]
    mulss xmm9, xmm9
    addss xmm8, xmm9
    rsqrtss xmm7, xmm8
    mulss xmm7, [ray_lim_h]
    minss xmm7, [ray_lim_max]
    xorps xmm6, xmm6
    cmp dword [eye_cell_liquid], 0
    je .step
    mov ebx, 1
    jmp .check

.step:
    comiss xmm0, xmm1
    ja .y_or_z
    comiss xmm0, xmm2
    ja .step_z
    movaps xmm6, xmm0                ; cross an x plane
    addss xmm0, xmm3
    add r8d, r11d
    xor ebx, ebx
    jmp .check
.y_or_z:
    comiss xmm1, xmm2
    ja .step_z
    movaps xmm6, xmm1                ; cross a y plane
    addss xmm1, xmm4
    add r9d, r12d
    mov ebx, 1
    cmp r9d, WORLD_H
    jb .check
    jl .below
    test r12d, r12d
    jns .miss                        ; above it and still climbing
    jmp .check
.below:
    test r12d, r12d
    js .miss                         ; below it and still falling (a ray
    jmp .check                       ; from the void looks up at the world)
.step_z:
    movaps xmm6, xmm2                ; cross a z plane
    addss xmm2, xmm5
    add r10d, r13d
    mov ebx, 2
.check:
    comiss xmm6, xmm7
    ja .miss
    cmp r9d, WORLD_H
    jae .step
.lookup:
    mov eax, r10d
    and eax, WMASK
    shl eax, WBITS
    mov edx, r8d
    and edx, WMASK
    or eax, edx
    mov edx, r9d
    shl edx, WY_SHIFT
    or edx, eax                      ; edx = cell index
    movzx eax, byte [r14 + rdx]
    test eax, eax
    jz .empty
    lea rcx, [blk_shape]
    movzx ecx, byte [rcx + rax]
    test ecx, ecx                    ; SH_CUBE
    jz .cube
    cmp ecx, SH_LIQUID
    je .liquid
    cmp ecx, SH_NONE
    je .empty
    call shape_call
    test eax, eax
    jz .step
    cmp eax, 1
    je .shape_hit
    mov eax, [rbp + R_ID]
    jmp .cube
.empty:
    cmp dword [rbp + LX_INW], 0
    je .step
    call leave_water
    jmp .step

.liquid:
    mov [rbp + LX_ID], eax
    lea rcx, [blk_flags]
    mov ecx, [rcx + rax * 4]
    and ecx, LIQUID_BITS
    test ecx, BF_WATER
    jz .lava
    cmp dword [eye_underwater], 0
    jne .step
    cmp dword [rbp + R_WATER], 0     ; only the first surface shows
    jne .step
    call liquid_hit
    test eax, eax
    jz .step
    call liquid_colour
    mov [rbp + R_WCOL], eax
    movss [rbp + R_WT], xmm6
    mov dword [rbp + R_WATER], 1
    jmp .step
.lava:
    cmp dword [render_eye_medium], 2
    je .step
    call liquid_hit
    test eax, eax
    jz .step
    call liquid_colour
    jmp .post

.cube:
    call texel_at
    test edx, edx
    jz .step                         ; see-through texel

    ; ---------------- shade the hit
    movd xmm10, edx
    mov edi, 256                     ; face light
    cmp ebx, 1
    jne .side_face
    test r12d, r12d
    js .lit_face
    mov edi, 135                     ; underside
    jmp .lit_face
.side_face:
    mov edi, 188
    test ebx, ebx
    jz .lit_face
    mov edi, 222
.lit_face:
    ; light of the empty cell in front of the face
    mov eax, r8d
    mov edx, r10d
    test ebx, ebx
    jnz .not_x
    sub eax, r11d
    mov r11d, r9d
    jmp .have_front
.not_x:
    cmp ebx, 1
    jne .not_y
    mov r11d, r9d
    sub r11d, r12d
    jmp .have_front
.not_y:
    sub edx, r13d
    mov r11d, r9d
.have_front:
    mov r13d, 15
    cmp r11d, WORLD_H
    jge .level
    xor r13d, r13d
    test r11d, r11d
    js .level
    and edx, WMASK
    shl edx, WBITS
    and eax, WMASK
    or edx, eax
    shl r11d, WY_SHIFT
    or edx, r11d
    lea rax, [world_blocks]
    movzx eax, byte [rax + rdx]
    cmp eax, B_SLAB                  ; part-filled cells hold no light of
    je .partial_front                ; their own: borrow their neighbours'
    cmp eax, B_FARMLAND
    je .partial_front
    lea rax, [world_light]
    movzx eax, byte [rax + rdx]
.front_byte:
    mov r13d, eax
    shr r13d, 4
    sub r13d, [sky_darken]
    jns .sky_ok
    xor r13d, r13d
.sky_ok:
    and eax, 15
    cmp eax, r13d
    cmovg r13d, eax
.level:
    lea rax, [light_bright]
    imul edi, [rax + r13 * 4]
    shr edi, 8
    ; the block being aimed at: cracks and an outline
    cmp dword [target_valid], 0
    je .no_outline
    cmp r8d, [target_x]
    jne .no_outline
    cmp r9d, [target_y]
    jne .no_outline
    cmp r10d, [target_z]
    jne .no_outline
    mov eax, [render_crack_stage]
    test eax, eax
    jle .no_crack
    cmp eax, 10
    jg .no_crack
    add eax, T_CRACK - 1
    shl eax, 8
    mov edx, esi
    and edx, 0x3C
    shl edx, 2
    add eax, edx
    mov edx, ecx
    shr edx, 2
    add eax, edx
    mov eax, [r15 + rax * 4]
    test eax, eax
    jz .no_crack
    movd xmm9, eax                   ; block * crack / 128 (Blockcraft's blend)
    pmovzxbw xmm9, xmm9
    pmovzxbw xmm10, xmm10
    pmullw xmm10, xmm9
    psrlw xmm10, 7
    packuswb xmm10, xmm10
.no_crack:
    movaps xmm9, xmm6
    mulss xmm9, [f_half]
    cvttss2si eax, xmm9
    inc eax
    mov edx, 3
    cmp eax, edx
    cmovg eax, edx
    cmp ecx, eax
    jl .edge
    cmp esi, eax
    jl .edge
    neg eax
    add eax, 63
    cmp ecx, eax
    jg .edge
    cmp esi, eax
    jle .no_outline
.edge:
    shr edi, 2
.no_outline:
    movd xmm9, edi
    pshuflw xmm9, xmm9, 0
    pmovzxbw xmm10, xmm10
    pmullw xmm10, xmm9
    psrlw xmm10, 8
    packuswb xmm10, xmm10
    movd eax, xmm10
    jmp .post

.shape_hit:
    movss xmm6, [rbp + R_HIT_T]
    mov eax, [rbp + R_HIT_COL]

    ; ---------------- depth, water, fog, clouds (eax colour, xmm6 distance)
.post:
    movss [rbp + R_ZT], xmm6
    cmp dword [render_eye_medium], 0
    jne .medium
    cmp dword [rbp + R_WATER], 0
    je .fog
    movaps xmm8, xmm6                ; seen through water
    subss xmm8, [rbp + R_WT]
    mulss xmm8, [f_water_k]
    cvttss2si ecx, xmm8
    add ecx, 150
    mov edx, 232
    cmp ecx, edx
    cmovg ecx, edx
    mov edx, [rbp + R_WCOL]
    call blend
    movss xmm6, [rbp + R_WT]         ; fog and clouds go by the surface
.fog:
    movss xmm8, [rbp + R_DX]
    mulss xmm8, xmm8
    movss xmm9, [rbp + R_DZ]
    mulss xmm9, xmm9
    addss xmm8, xmm9
    sqrtss xmm8, xmm8
    mulss xmm8, xmm6                 ; horizontal distance
    subss xmm8, [fog_start]
    mulss xmm8, [fog_scale]
    cvttss2si ecx, xmm8
    test ecx, ecx
    jle .clouds
    mov edx, 256
    cmp ecx, edx
    cmovg ecx, edx
    mov [rbp + R_COL], eax
    mov [rbp + R_FOG], ecx
    call ray_sky_base
    mov edx, eax
    mov eax, [rbp + R_COL]
    mov ecx, [rbp + R_FOG]
    call blend
.clouds:                             ; does the ray reach the cloud layer?
    movss xmm8, [rbp + R_DY]
    mulss xmm8, xmm6
    addss xmm8, [cam_y]              ; height at the hit
    cmp dword [cloud_side], 0
    je clouds_over
    jg .from_above
    comiss xmm8, [sky_cloud_lo]
    ja clouds_over
    ret
.from_above:
    comiss xmm8, [sky_cloud_hi]
    jb clouds_over
    ret

.medium:                             ; the eye is in water or lava
    cmp dword [render_eye_medium], 2
    je .in_lava
    cmp dword [rbp + LX_INW], 0
    jne .murk
    movss xmm6, [rbp + R_WT]         ; the water ended here
    mov edx, [rbp + LX_SURF]
    test edx, edx
    jz .murk
    mov ecx, 100
    call blend
.murk:
    movaps xmm8, xmm6
    mulss xmm8, [f_murk_k]
    cvttss2si ecx, xmm8
    add ecx, 30
    mov edx, 240
    cmp ecx, edx
    cmovg ecx, edx
    mov edx, [sky_water_murk]
    call blend
    movd xmm8, eax
    pmovzxbw xmm8, xmm8
    pmullw xmm8, [uw_tint]
    psrlw xmm8, 8
    packuswb xmm8, xmm8
    movd eax, xmm8
    ret
.in_lava:
    movaps xmm8, xmm6
    mulss xmm8, [f_lava_k]
    cvttss2si ecx, xmm8
    add ecx, 175
    mov edx, 252
    cmp ecx, edx
    cmovg ecx, edx
    mov edx, [sky_lava_fog]
    jmp blend

.miss:
    call ray_sky_full
    mov ecx, [f_far]
    mov [rbp + R_ZT], ecx
    cmp dword [render_eye_medium], 0
    jne .miss_medium
    movss xmm6, [f_far]
    cmp dword [rbp + R_WATER], 0
    je .clouds
    mov edx, [rbp + R_WCOL]          ; water with nothing behind it
    mov ecx, 200
    call blend
    movss xmm6, [rbp + R_WT]
    jmp .fog
.miss_medium:
    movaps xmm6, xmm7
    jmp .medium

.partial_front:
    call light_neighbor_max          ; edx = cell index -> eax = light byte
    jmp .front_byte

; ================================================================ packets
; With AVX2 the walk through open air is done for eight neighbouring rays of a
; row at once. A ray that meets anything but air goes on alone in trace_ray,
; from that very cell and with the same numbers: every float operation here is
; the one trace_ray does, so the picture is the same. Only used while the eye
; is in open air (packet_frame).

; one axis of the eight: %1 direction (ymm), %2 camera coordinate, %3 delta,
; %4 steps, %5 world origin to add (or 0), outputs ymm %6 = next plane,
; %7 = cell. clobbers eax ymm8-ymm12
%macro PK_AXIS 7
    vbroadcastss ymm8, [f_one]
    vdivps ymm9, ymm8, %1
    vbroadcastss ymm10, [abs_mask]
    vandps ymm9, ymm9, ymm10             ; delta
    vmovups [rbp + %3], ymm9
    vmovss xmm10, [%2]
    vroundss xmm11, xmm10, xmm10, 1
    vcvttss2si eax, xmm11
    vsubss xmm10, xmm10, xmm11           ; where in its cell the eye is
%ifnidn %5, 0
    add eax, [%5]
%endif
    vmovd xmm12, eax
    vpbroadcastd %7, xmm12
    vbroadcastss ymm10, xmm10
    vsubps ymm11, ymm8, ymm10            ; 1 - that
    vxorps ymm12, ymm12, ymm12
    vcmpps ymm12, %1, ymm12, 29          ; forward (>= 0)
    vblendvps ymm11, ymm10, ymm11, ymm12
    vmulps %6, ymm11, ymm9
    vpbroadcastd ymm10, [pk_minus]
    vpbroadcastd ymm11, [pk_one]
    vpblendvb ymm10, ymm10, ymm11, ymm12
    vmovdqu [rbp + %4], ymm10
%endmacro

; keep state %2 (ymm) of the rays chosen by ymm11 (all ones: not chosen) in %1
%macro PK_KEEP 2
    vblendvps ymm12, %2, [rbp + %1], ymm11
    vmovups [rbp + %1], ymm12
%endmacro

; walk the eight rays of the columns ecx .. ecx + 7 through the air; rsi ->
; the direction of the row. Leaves their directions, and for the rays in
; PK_HITS their state. clobbers rax rcx rdx r14 and every ymm register
packet_walk:
    lea r14, [world_blocks]
    vmovd xmm0, ecx
    vpbroadcastd ymm0, xmm0
    vpaddd ymm0, ymm0, [pk_columns]
    vcvtdq2ps ymm0, ymm0
%assign k 0
%rep 3
    vbroadcastss ymm1, [ray_du_x + k * 4]
    vmulps ymm1, ymm1, ymm0
    vbroadcastss ymm2, [rsi + k * 4]
    vaddps ymm1, ymm1, ymm2
    vmovups [rbp + PK_DX + k * 32], ymm1
%assign k k + 1
%endrep
    vmovups ymm13, [rbp + PK_DX]
    vmovups ymm14, [rbp + PK_DY]
    vmovups ymm15, [rbp + PK_DZ]
    ; the walk goes no farther than the fog reaches
    vmulps ymm1, ymm13, ymm13
    vmulps ymm2, ymm15, ymm15
    vaddps ymm1, ymm1, ymm2
    vrsqrtps ymm1, ymm1
    vbroadcastss ymm2, [ray_lim_h]
    vmulps ymm1, ymm1, ymm2
    vbroadcastss ymm2, [ray_lim_max]
    vminps ymm1, ymm1, ymm2
    vmovups [rbp + PK_LIM], ymm1
    PK_AXIS ymm13, cam_x, PK_DLX, PK_SX, world_origin_x, ymm0, ymm3
    PK_AXIS ymm14, cam_y, PK_DLY, PK_SY, 0, ymm1, ymm4
    PK_AXIS ymm15, cam_z, PK_DLZ, PK_SZ, world_origin_z, ymm2, ymm5
    vpcmpeqd ymm6, ymm6, ymm6            ; every ray is walking
    mov dword [rbp + PK_HITS], 0

    ; ymm0-2 next planes, ymm3-5 cell, ymm6 walking, ymm7 distance
.loop:
    vcmpps ymm8, ymm0, ymm1, 30          ; x > y
    vcmpps ymm9, ymm0, ymm2, 30          ; x > z
    vcmpps ymm10, ymm1, ymm2, 30         ; y > z
    vminps ymm7, ymm1, ymm2
    vminps ymm7, ymm0, ymm7              ; distance of the plane crossed
    vpor ymm11, ymm8, ymm9               ; not an x step
    vpandn ymm9, ymm10, ymm8             ; y step
    vpandn ymm10, ymm9, ymm11            ; z step
    vpcmpeqd ymm12, ymm12, ymm12
    vpxor ymm8, ymm11, ymm12             ; x step
    vandps ymm12, ymm8, [rbp + PK_DLX]
    vaddps ymm0, ymm0, ymm12
    vandps ymm12, ymm9, [rbp + PK_DLY]
    vaddps ymm1, ymm1, ymm12
    vandps ymm12, ymm10, [rbp + PK_DLZ]
    vaddps ymm2, ymm2, ymm12
    vpand ymm12, ymm8, [rbp + PK_SX]
    vpaddd ymm3, ymm3, ymm12
    vpand ymm12, ymm9, [rbp + PK_SY]
    vpaddd ymm4, ymm4, ymm12
    vpand ymm12, ymm10, [rbp + PK_SZ]
    vpaddd ymm5, ymm5, ymm12
    ; a ray ends past its limit, or out of the world and moving away
    vcmpps ymm11, ymm7, [rbp + PK_LIM], 30
    vpsrld ymm12, ymm4, 7
    vpxor ymm13, ymm13, ymm13
    vpcmpeqd ymm12, ymm12, ymm13         ; 0 <= y < 128
    vpxor ymm13, ymm4, [rbp + PK_SY]
    vpsrad ymm13, ymm13, 31              ; coming back
    vpor ymm13, ymm13, ymm12
    vpandn ymm13, ymm11, ymm13           ; goes on
    vpandn ymm14, ymm13, ymm6            ; ends here
    vpand ymm6, ymm6, ymm13
    vpand ymm12, ymm12, ymm6             ; has a cell to look at
    ; cell indices; the others look at a byte that is always air
    vpslld ymm15, ymm5, 32 - WBITS
    vpsrld ymm15, ymm15, 32 - 2 * WBITS
    vpslld ymm11, ymm3, 32 - WBITS
    vpsrld ymm11, ymm11, 32 - WBITS
    vpor ymm15, ymm15, ymm11
    vpslld ymm11, ymm4, WY_SHIFT
    vpor ymm15, ymm15, ymm11
    vpand ymm15, ymm15, ymm12
    vpbroadcastd ymm11, [pk_dead]
    vpandn ymm11, ymm12, ymm11
    vpor ymm15, ymm15, ymm11
    vmovdqu [rbp + PK_IDX], ymm15
    movsxd rax, dword [rbp + PK_IDX]
    movzx ecx, byte [r14 + rax]
%assign k 1
%rep PACKET - 1
    movsxd rax, dword [rbp + PK_IDX + k * 4]
    or cl, [r14 + rax]
%assign k k + 1
%endrep
    vmovmskps eax, ymm14
    or eax, ecx
    jz .loop

    ; something happened: rays ended, or met something
    xor edx, edx
%assign k PACKET - 1
%rep PACKET
    movsxd rax, dword [rbp + PK_IDX + k * 4]
    cmp byte [r14 + rax], 1              ; carry: air
    adc edx, edx
%assign k k - 1
%endrep
    xor edx, 0xFF                        ; the rays that met something
    jz .still
    or [rbp + PK_HITS], edx
    vmovd xmm12, edx
    vpbroadcastd ymm12, xmm12
    vpand ymm12, ymm12, [pk_bits]
    vpcmpeqd ymm12, ymm12, [pk_bits]     ; their lanes
    vpandn ymm6, ymm12, ymm6             ; they walk no more
    vpcmpeqd ymm11, ymm11, ymm11
    vpxor ymm11, ymm11, ymm12            ; all ones: keep what was stored
    PK_KEEP PK_TX, ymm0
    PK_KEEP PK_TY, ymm1
    PK_KEEP PK_TZ, ymm2
    PK_KEEP PK_T, ymm7
    PK_KEEP PK_IX, ymm3
    PK_KEEP PK_IY, ymm4
    PK_KEEP PK_IZ, ymm5
    vpsrld ymm9, ymm9, 31                ; face: 0 x, 1 y, 2 z
    vpsrld ymm10, ymm10, 31
    vpaddd ymm10, ymm10, ymm10
    vpor ymm9, ymm9, ymm10
    PK_KEEP PK_FACE, ymm9
.still:
    vptest ymm6, ymm6
    jnz .loop
    vzeroupper
    ret

; finish ray ecx of the packet: eax = its colour, R_ZT its depth. It was in
; air all the way, so it goes into trace_ray where a ray looks at a new cell,
; or where one that met nothing ends. clobbers everything except rbp and rsp
packet_ray:
    mov eax, [rbp + PK_DX + rcx * 4]
    mov [rbp + R_DX], eax
    mov eax, [rbp + PK_DY + rcx * 4]
    mov [rbp + R_DY], eax
    mov eax, [rbp + PK_DZ + rcx * 4]
    mov [rbp + R_DZ], eax
    mov dword [rbp + R_WATER], 0
    mov dword [rbp + LX_SURF], 0
    mov dword [rbp + LX_INW], 0
    mov eax, [rbp + PK_HITS]
    bt eax, ecx
    jnc trace_ray.miss
    lea r14, [world_blocks]
    lea r15, [tiles]
    movss xmm0, [rbp + PK_TX + rcx * 4]
    movss xmm1, [rbp + PK_TY + rcx * 4]
    movss xmm2, [rbp + PK_TZ + rcx * 4]
    movss xmm3, [rbp + PK_DLX + rcx * 4]
    movss xmm4, [rbp + PK_DLY + rcx * 4]
    movss xmm5, [rbp + PK_DLZ + rcx * 4]
    movss xmm6, [rbp + PK_T + rcx * 4]
    movss xmm7, [rbp + PK_LIM + rcx * 4]
    mov r8d, [rbp + PK_IX + rcx * 4]
    mov r9d, [rbp + PK_IY + rcx * 4]
    mov r10d, [rbp + PK_IZ + rcx * 4]
    mov r11d, [rbp + PK_SX + rcx * 4]
    mov r12d, [rbp + PK_SY + rcx * 4]
    mov r13d, [rbp + PK_SZ + rcx * 4]
    mov ebx, [rbp + PK_FACE + rcx * 4]
    jmp trace_ray.lookup

; ================================================================ workers
; locals: row 0, row end 4, column 8, row dir 16..27, out 32, zout 40,
;         ray context at 128 (the packet arrays behind it)
render_worker:
    PROC_BEGIN 128 + RAY_CTX_SIZE + LX_SIZE + PK_SIZE
    lea rbp, LV(128)
.wait:
    mov rcx, [sem_start]
    mov edx, -1
    call WaitForSingleObject
    ; the world may have changed: forget the cached surfaces
    lea rdi, [rbp + LX_TAG]
    mov ecx, 32
    mov eax, -1
    rep stosd
.job:
    mov eax, ROWS_PER_JOB
    lock xadd [next_row], eax
    cmp eax, SCR_H
    jge .finished
    mov LV(0), eax
    add eax, ROWS_PER_JOB
    mov LV(4), eax
.row:
    cvtsi2ss xmm0, dword LV(0)
    movss xmm1, [ray_dv_x]
    mulss xmm1, xmm0
    addss xmm1, [ray_base_x]
    movss LV(16), xmm1
    movss xmm1, [ray_dv_y]
    mulss xmm1, xmm0
    addss xmm1, [ray_base_y]
    movss LV(20), xmm1
    movss xmm1, [ray_dv_z]
    mulss xmm1, xmm0
    addss xmm1, [ray_base_z]
    movss LV(24), xmm1
    mov eax, LV(0)
    imul eax, eax, SCR_W
    lea rcx, [framebuf]
    lea rcx, [rcx + rax * 4]
    mov LV(32), rcx
    lea rcx, [zbuf]
    lea rcx, [rcx + rax * 4]
    mov LV(40), rcx
    mov dword LV(8), 0
    cmp dword [packet_frame], 0
    je .pixel
.packet:
    mov ecx, LV(8)
    lea rsi, LV(16)
    call packet_walk
    mov dword [rbp + PK_LANE], 0
.lane:
    mov ecx, [rbp + PK_LANE]
    call packet_ray
    mov edx, LV(8)
    add edx, [rbp + PK_LANE]
    mov rcx, LV(32)
    mov [rcx + rdx * 4], eax
    mov rcx, LV(40)
    mov eax, [rbp + R_ZT]
    mov [rcx + rdx * 4], eax
    mov eax, [rbp + PK_LANE]
    inc eax
    mov [rbp + PK_LANE], eax
    cmp eax, PACKET
    jb .lane
    mov eax, LV(8)
    add eax, PACKET
    mov LV(8), eax
    cmp eax, SCR_W
    jb .packet
    jmp .row_done
.pixel:
    cvtsi2ss xmm0, dword LV(8)
    movss xmm1, [ray_du_x]
    mulss xmm1, xmm0
    addss xmm1, LV(16)
    movss [rbp + R_DX], xmm1
    movss xmm1, [ray_du_y]
    mulss xmm1, xmm0
    addss xmm1, LV(20)
    movss [rbp + R_DY], xmm1
    movss xmm1, [ray_du_z]
    mulss xmm1, xmm0
    addss xmm1, LV(24)
    movss [rbp + R_DZ], xmm1
    call trace_ray
    mov rcx, LV(32)
    mov edx, LV(8)
    mov [rcx + rdx * 4], eax
    mov rcx, LV(40)
    mov eax, [rbp + R_ZT]
    mov [rcx + rdx * 4], eax
    inc edx
    mov LV(8), edx
    cmp edx, SCR_W
    jb .pixel
.row_done:
    mov eax, LV(0)
    inc eax
    mov LV(0), eax
    cmp eax, LV(4)
    jb .row
    jmp .job
.finished:
    lock dec dword [active_jobs]
    jnz .wait
    mov rcx, [ev_done]
    call SetEvent
    jmp .wait

; ================================================================ the frame
; xmm0 = height 0..1 of the liquid surface in the cell (ecx x, edx y, r8d z),
; averaged over its corners; 0 if the cell holds none
render_liquid_height:
    PROC_BEGIN 80
    SAVE_XMM 4, 16
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    call get_block
    lea rcx, [blk_flags]
    mov ebx, [rcx + rax * 4]
    and ebx, LIQUID_BITS
    jz .none
    mov ecx, r12d
    lea edx, [r13 + 1]
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test [rcx + rax * 4], ebx
    movss xmm0, [f_one]
    jnz .done
    mov r8d, r12d
    mov r9d, r13d
    mov r10d, r14d
    mov eax, ebx
    lea rdi, LV(0)
    call liquid_corners
    movss xmm0, LV(0)
    addss xmm0, LV(4)
    addss xmm0, LV(8)
    addss xmm0, LV(12)
    divss xmm0, [f_four]
    jmp .done
.none:
    xorps xmm0, xmm0
.done:
    RESTORE_XMM 4, 16
    PROC_END

; find out whether the eye is inside water or lava (r12d, r13d, r14d = its
; cell). locals: 0 corner heights, 16 saved xmm
eye_medium_check:
    PROC_BEGIN 80
    SAVE_XMM 4, 16
    mov dword [render_eye_medium], 0
    mov dword [eye_underwater], 0
    mov dword [eye_cell_liquid], 0
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    lea rcx, [blk_shape]
    cmp byte [rcx + rax], SH_NONE    ; SH_CUBE 0, SH_NONE 1
    jbe .no_shape
    mov dword [eye_cell_liquid], 1   ; a ladder, door, plant: trace the cell too
.no_shape:
    lea rcx, [blk_flags]
    mov ebx, [rcx + rax * 4]
    and ebx, LIQUID_BITS
    jz .done
    mov dword [eye_cell_liquid], 1
    mov ecx, r12d
    lea edx, [r13 + 1]
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test [rcx + rax * 4], ebx
    jnz .inside
    mov r8d, r12d
    mov r9d, r13d
    mov r10d, r14d
    mov eax, ebx
    lea rdi, LV(0)
    call liquid_corners
    movss xmm0, [cam_x]
    roundss xmm1, xmm0, 1
    subss xmm0, xmm1                 ; u
    movss xmm1, [cam_z]
    roundss xmm2, xmm1, 1
    subss xmm1, xmm2                 ; v
    movss xmm2, LV(4)
    subss xmm2, LV(0)
    mulss xmm2, xmm0
    addss xmm2, LV(0)
    movss xmm3, LV(12)
    subss xmm3, LV(8)
    mulss xmm3, xmm0
    addss xmm3, LV(8)
    subss xmm3, xmm2
    mulss xmm3, xmm1
    addss xmm2, xmm3                 ; surface height here
    movss xmm0, [cam_y]
    roundss xmm1, xmm0, 1
    subss xmm0, xmm1
    comiss xmm0, xmm2
    ja .done
.inside:
    mov eax, 1
    test ebx, BF_WATER
    jnz .medium
    mov eax, 2
.medium:
    mov [render_eye_medium], eax
    cmp eax, 1
    sete al
    movzx eax, al
    mov [eye_underwater], eax
.done:
    RESTORE_XMM 4, 16
    PROC_END

; render the world as seen by the camera into framebuf / zbuf, then the
; entities, particles and the hand
render_frame:
    PROC_BEGIN
    call render_world
    call render_entities
    call render_particles
    call view_render_hand
    PROC_END

; the world alone: the camera, the sky of this frame and every ray
render_world:
    PROC_BEGIN 32                    ; 0 cos yaw, 4 sin yaw, 8 cos p, 12 sin p
    call view_setup_camera

    ; the cell of the eye
    roundss xmm0, [cam_x], 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    roundss xmm0, [cam_y], 1
    cvttss2si r13d, xmm0
    roundss xmm0, [cam_z], 1
    cvttss2si r14d, xmm0
    add r14d, [world_origin_z]
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_light
    mov ecx, eax
    shr ecx, 4
    and eax, 15
    cmp eax, ecx
    cmovg ecx, eax
    call sky_frame
    call eye_medium_check
    ; packets start in open air only: not in a liquid or a shape
    mov eax, [render_has_avx2]
    and eax, [render_packets]
    mov ecx, [render_eye_medium]
    or ecx, [eye_cell_liquid]
    jz .packets_set
    xor eax, eax
.packets_set:
    mov [packet_frame], eax

    ; fog and walk limits
    movss xmm0, [fog_end]
    subss xmm0, [fog_start]
    movss xmm1, [f_one]
    maxss xmm0, xmm1
    movss xmm1, [f_256]
    divss xmm1, xmm0
    movss [fog_scale], xmm1
    mov eax, [render_eye_medium]
    test eax, eax
    jnz .in_liquid
    movss xmm0, [fog_end]
    addss xmm0, [f_two]
    movss [ray_lim_h], xmm0
    addss xmm0, xmm0
    movss [ray_lim_max], xmm0
    jmp .limits_done
.in_liquid:
    mov ecx, [f_huge]
    mov [ray_lim_h], ecx
    mov ecx, [f_uw_limit]
    cmp eax, 1
    je .liquid_limit
    mov ecx, [f_lava_lim]
.liquid_limit:
    mov [ray_lim_max], ecx
.limits_done:

    ; where the eye is against the cloud layer
    movss xmm0, [cam_y]
    mov eax, -1
    comiss xmm0, [sky_cloud_lo]
    jb .side_done
    xor eax, eax
    comiss xmm0, [sky_cloud_hi]
    jbe .side_done
    mov eax, 1
.side_done:
    mov [cloud_side], eax

    ; tiles as drawn: Fast graphics make leaves opaque
    lea rsi, [blk_tiles]
    lea rdi, [ray_tiles]
    mov ecx, 256
    rep movsd
    cmp dword [opt_fancy], 0
    jne .tiles_done
    mov dword [ray_tiles + B_LEAVES * 4], T_LEAVES_FAST * 0x01010101
.tiles_done:

    fld dword [cam_yaw]
    fsincos
    fstp dword LV(0)
    fstp dword LV(4)
    fld dword [cam_pitch]
    fsincos
    fstp dword LV(8)
    fstp dword LV(12)
    movss xmm5, [f_pix_scale]
    movss xmm0, LV(0)
    mulss xmm0, xmm5
    mulss xmm0, [f_neg_one]
    movss [ray_du_x], xmm0
    mov dword [ray_du_y], 0
    movss xmm0, LV(4)
    mulss xmm0, xmm5
    movss [ray_du_z], xmm0
    movss xmm0, LV(4)
    mulss xmm0, LV(12)
    mulss xmm0, xmm5
    movss [ray_dv_x], xmm0
    movss xmm0, LV(8)
    mulss xmm0, xmm5
    mulss xmm0, [f_neg_one]
    movss [ray_dv_y], xmm0
    movss xmm0, LV(0)
    mulss xmm0, LV(12)
    mulss xmm0, xmm5
    movss [ray_dv_z], xmm0
%macro BASE_AXIS 3
    movss xmm1, [%2]
    mulss xmm1, [f_half_w]
    addss xmm0, xmm1
    movss xmm1, [%3]
    mulss xmm1, [f_half_h]
    addss xmm0, xmm1
    movss [%1], xmm0
%endmacro
    movss xmm0, LV(4)
    mulss xmm0, LV(8)
    BASE_AXIS ray_base_x, ray_du_x, ray_dv_x
    movss xmm0, LV(12)
    BASE_AXIS ray_base_y, ray_du_y, ray_dv_y
    movss xmm0, LV(0)
    mulss xmm0, LV(8)
    BASE_AXIS ray_base_z, ray_du_z, ray_dv_z

    mov dword [next_row], 0
    mov edx, [render_threads]
    mov [active_jobs], edx
    mov rcx, [sem_start]
    xor r8d, r8d
    call ReleaseSemaphore
    mov rcx, [ev_done]
    mov edx, -1
    call WaitForSingleObject
    PROC_END

; start the worker threads and build the light curve
render_init:
    PROC_BEGIN 64
    lea rcx, LV(0)
    call GetSystemInfo
    mov eax, LV(32)
    mov ecx, 1
    cmp eax, ecx
    cmovl eax, ecx
    ; above 8 threads leave a quarter for the main thread, the one that shows
    ; the picture and the rest of the machine: 16 processors -> 12
    cmp eax, 8
    jle .counted
    lea eax, [rax + rax * 2]
    shr eax, 2
    mov ecx, 8
    cmp eax, ecx
    cmovl eax, ecx
.counted:
    mov ecx, MAX_THREADS
    cmp eax, ecx
    cmovg eax, ecx
    mov [render_threads], eax
    ; BC_THREADS=n caps the thread count (tests use 2)
    lea rcx, [env_threads]
    lea rdx, [env_buf]
    mov r8d, 15
    call GetEnvironmentVariableA
    test eax, eax
    jz .threads_ok
    movzx eax, byte [env_buf]
    sub eax, '0'
    movzx ecx, byte [env_buf + 1]    ; a second digit
    sub ecx, '0'
    cmp ecx, 9
    ja .one_digit
    lea eax, [rax + rax * 4]
    lea eax, [rcx + rax * 2]
.one_digit:
    cmp eax, 1
    jl .threads_ok
    cmp eax, [render_threads]
    jg .threads_ok
    mov [render_threads], eax
.threads_ok:
    ; AVX2, and the system keeping the wide registers
    xor eax, eax
    cpuid
    cmp eax, 7
    jb .no_avx2
    mov eax, 1
    cpuid
    and ecx, (1 << 27) | (1 << 28)   ; OSXSAVE, AVX
    cmp ecx, (1 << 27) | (1 << 28)
    jne .no_avx2
    xor ecx, ecx
    xgetbv
    and eax, 6                       ; xmm and ymm state
    cmp eax, 6
    jne .no_avx2
    mov eax, 7
    xor ecx, ecx
    cpuid
    bt ebx, 5
    jnc .no_avx2
    mov dword [render_has_avx2], 1
.no_avx2:
    lea rax, [pk_air]
    lea rcx, [world_blocks]
    sub rax, rcx
    mov [pk_dead], eax

    ; light level -> brightness: f = 1 - l/15, b = (1-f)/(3f+1)*0.95 + 0.05
    xor ebx, ebx
.curve:
    cvtsi2ss xmm0, ebx
    divss xmm0, [f_15]
    movss xmm1, [f_one]
    subss xmm1, xmm0                 ; f
    movss xmm2, xmm1
    addss xmm2, xmm1
    addss xmm2, xmm1
    addss xmm2, [f_one]              ; 3f + 1
    divss xmm0, xmm2                 ; (1 - f) / (3f + 1)
    mulss xmm0, [f_095]
    addss xmm0, [f_005]
    mulss xmm0, [f_256]
    cvtss2si eax, xmm0
    lea rcx, [light_bright]
    mov [rcx + rbx * 4], eax
    inc ebx
    cmp ebx, 16
    jb .curve

    xor ecx, ecx
    xor edx, edx
    mov r8d, 64
    xor r9d, r9d
    call CreateSemaphoreA
    mov [sem_start], rax
    xor ecx, ecx
    xor edx, edx
    xor r8d, r8d
    xor r9d, r9d
    call CreateEventA
    mov [ev_done], rax
    xor ebx, ebx
.thread:
    xor ecx, ecx
    xor edx, edx
    lea r8, [render_worker]
    xor r9d, r9d
    mov qword [rsp + 32], 0
    mov qword [rsp + 40], 0
    call CreateThread
    test rax, rax
    jnz .started
    mov ecx, 2
    call ExitProcess
.started:
    inc ebx
    cmp ebx, [render_threads]
    jb .thread
    PROC_END
