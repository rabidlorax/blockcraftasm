; Blockcraft ASM - non-cube block shapes for the ray caster.
; Owner: P04 SHAPES.
;
; shape_trace(rcx = ray context, R_* in structs.inc) is called by the ray
; caster for every cell whose blk_shape is not SH_CUBE / SH_NONE / SH_LIQUID.
; In: R_DX/DY/DZ ray direction, R_CX/CY/CZ cell, R_ID, R_DATAV, R_TIN,
;     R_TOUT (where the ray enters / leaves the cell), R_LIGHT;
;     cam_x/y/z (relative) and world_origin_x/z give the ray origin.
; Out: eax 0 = the ray passes, 1 = hit (R_HIT_T, R_HIT_COL shaded), 2 = draw
;     it as a full cube. Runs on the render threads: reads only.
; On the targeted cell it also draws the cracks (render_crack_stage) and the
; wire frame of the selection box (full cubes get theirs in raycast.asm).
;
; BLOCK DATA as drawn here (P10, P13, P14 write it):
;   torch   the face that was clicked, numbered like target_face:
;           1 (or 0) floor, 2 on the wall at +z, 3 at -z, 4 at +x, 5 at -x
;   ladder  the same: 2 wall at +z, 3 at -z, 4 at +x, 5 at -x
;   door    bits 0-1 side of the cell the closed panel stands on (0 -x,
;           1 -z, 2 +x, 3 +z), bit 2 open (the panel turns to side + 1),
;           bit 3 upper half
;   sign    0..15 turns of a = 22.5 degrees, the front faces
;           (-sin a, 0, cos a): 0 = +z, 4 = -x, 8 = -z, 12 = +x
;   crops   stage 0..7;  farmland  moisture, 0 dry;  slab, fire, gear: unused
;
; For P10 / P11 (pure, any thread). Coordinates are inside the cell, 0..1:
;   shapes_box(ecx id, edx data, r8 float out[6] = min xyz, max xyz)
;       -> eax 1 if the box is not the whole cell. It is the selection box
;       and, for solid blocks, the collision box.
;   shapes_ray_box(rcx float ray[6] = origin, direction, edx id, r8d data)
;       -> eax 1 if the ray meets that box, xmm0 distance (units of the
;       direction), edx face entered (numbered like target_face)
%include "common.inc"

global shape_trace, shapes_box, shapes_ray_box

; per call state, at r12
%define F_RAY    0                       ; 6 floats: origin in the cell, direction
%define F_RAY2   24                      ; the same, sheared or turned
%define F_BOX    48                      ; 6 floats
%define F_P      72                      ; 3 floats: point being looked at
%define F_BEST   84                      ; distance of the nearest hit so far
%define F_COL    88                      ; its colour
%define F_FOUND  92
%define F_OWN    96                      ; brightness 0..256 of the cell itself
%define F_TMIN   100
%define F_TMAX   104
%define F_CRACK  108                     ; first texel of the crack tile, or 0
%define F_FRONT  112                     ; distance of a box line, < 0 none
%define F_BACK   116
%define F_YLO    120                     ; table_plane: height range
%define F_YHI    124
%define F_ROWB   128                     ;   tile row = this - floor(y * 16)
%define F_GLOW   132                     ;   rows above this one shine
%define F_TILE   136
%define F_BR     140
%define F_DATA   144
%define F_T      148                     ; distance of the candidate hit
%define F_ULO    152                     ;   u = (coordinate - ulo) * usc
%define F_USC    156
%define F_TN     160
%define F_TF     164
%define F_AN     168
%define F_AF     172
%define F_LOOP   176
%define F_MASK   180
%define F_TEXT   184                     ; qword: sign rows or 0
%define F_SIZE   192

%define LINE_COLOUR  0x00101010
%define TEXT_COLOUR  0x00181008
%define F32(x)       __float32__(x)

; a plane n . p = c; ucoord = byte offset of the coordinate that runs along
; the tile; flat = 1 for a horizontal plane (the row then runs along z)
%macro PLANE 6                           ; nx, ny, nz, c, ucoord, flat
    dd F32(%1), F32(%2), F32(%3), F32(%4), %5, %6
%endmacro
%define PLANE_SIZE 24
%define U_X 0
%define U_Z 8

section .rdata align=16
f_zero:       dd 0.0
f_one:        dd 1.0
f_half:       dd 0.5
f_16:         dd 16.0
f_big:        dd 1.0e30
f_neg_big:    dd -1.0e30
f_tiny:       dd 1.0e-9
f_flat:       dd 1.0e-7                  ; a ray this level misses a plane
f_teps:       dd 0.002
f_tfloor:     dd 0.001
f_line_k:     dd 0.005                   ; half width of a box line per block away
f_line_min:   dd 0.008
f_line_max:   dd 0.03
f_line_eps:   dd 0.004
f_torch_top:  dd 0.625
f_torch_lo:   dd 0.4375
f_torch_hi:   dd 0.5625
f_torch_y0:   dd 0.1875                  ; foot of a wall torch
f_board_hw:   dd 0.48
f_board_sc:   dd 1.0416667               ; 1 / board width
f_board_vsc:  dd 2.0833333               ; 1 / board height
f_96:         dd 96.0
f_40:         dd 40.0

cross_planes:
    PLANE 1.0, 0.0, -1.0, 0.0, U_X, 0
    PLANE 1.0, 0.0, 1.0, 1.0, U_X, 0
crop_planes:
    PLANE 1.0, 0.0, 0.0, 0.25, U_Z, 0
    PLANE 1.0, 0.0, 0.0, 0.75, U_Z, 0
    PLANE 0.0, 0.0, 1.0, 0.25, U_X, 0
    PLANE 0.0, 0.0, 1.0, 0.75, U_X, 0
torch_planes:
    PLANE 1.0, 0.0, 0.0, 0.4375, U_Z, 0
    PLANE 1.0, 0.0, 0.0, 0.5625, U_Z, 0
    PLANE 0.0, 0.0, 1.0, 0.4375, U_X, 0
    PLANE 0.0, 0.0, 1.0, 0.5625, U_X, 0
; flames lean in from the four sides (mask bits 0..3), two more cross (bit 4)
fire_planes:
    PLANE 1.0, -0.2, 0.0, 0.02, U_Z, 0
    PLANE 1.0, 0.2, 0.0, 0.98, U_Z, 0
    PLANE 0.0, -0.2, 1.0, 0.02, U_X, 0
    PLANE 0.0, 0.2, 1.0, 0.98, U_X, 0
    PLANE 1.0, 0.0, -1.0, 0.0, U_X, 0
    PLANE 1.0, 0.0, 1.0, 1.0, U_X, 0
fire_bits:  db 1, 2, 4, 8, 16, 16
ladder_planes:                           ; data 2..5
    PLANE 0.0, 0.0, 1.0, 0.9375, U_X, 0
    PLANE 0.0, 0.0, 1.0, 0.0625, U_X, 0
    PLANE 1.0, 0.0, 0.0, 0.9375, U_Z, 0
    PLANE 1.0, 0.0, 0.0, 0.0625, U_Z, 0
gear_planes:                             ; by face 0 -y .. 5 +x
    PLANE 0.0, 1.0, 0.0, 0.015625, U_X, 1
    PLANE 0.0, 1.0, 0.0, 0.984375, U_X, 1
    PLANE 0.0, 0.0, 1.0, 0.015625, U_X, 0
    PLANE 0.0, 0.0, 1.0, 0.984375, U_X, 0
    PLANE 1.0, 0.0, 0.0, 0.015625, U_Z, 0
    PLANE 1.0, 0.0, 0.0, 0.984375, U_Z, 0
gear_shade: dd 135, 256, 222, 222, 188, 188

; wall torches, data 2..5: axis offset, foot of the post, lean per block up
wall_torch:
    dd 8, F32(0.9375), F32(-0.4)
    dd 8, F32(0.0625), F32(0.4)
    dd 0, F32(0.9375), F32(-0.4)
    dd 0, F32(0.0625), F32(0.4)

; selection boxes: min x y z, max x y z
%define BX_SAPLING  0
%define BX_FLOWER   1
%define BX_MUSHROOM 2
%define BX_TORCH    3                    ; floor, then walls for data 2..5
%define BX_SLAB     8
%define BX_FARMLAND 9
%define BX_FULL     10
%define BX_CROPS    11
%define BX_DOOR     12                   ; by side 0..3
%define BX_LADDER   16                   ; data 2..5
%define BX_SIGN     20
align 4
boxes:
    dd 0.1, 0.0, 0.1,       0.9, 0.8, 0.9
    dd 0.3, 0.0, 0.3,       0.7, 0.6, 0.7
    dd 0.3, 0.0, 0.3,       0.7, 0.4, 0.7
    dd 0.4, 0.0, 0.4,       0.6, 0.625, 0.6
    dd 0.35, 0.1875, 0.625, 0.65, 0.875, 1.0
    dd 0.35, 0.1875, 0.0,   0.65, 0.875, 0.375
    dd 0.625, 0.1875, 0.35, 1.0, 0.875, 0.65
    dd 0.0, 0.1875, 0.35,   0.375, 0.875, 0.65
    dd 0.0, 0.0, 0.0,       1.0, 0.5, 1.0
    dd 0.0, 0.0, 0.0,       1.0, 0.9375, 1.0
    dd 0.0, 0.0, 0.0,       1.0, 1.0, 1.0
    dd 0.0, 0.0, 0.0,       1.0, 0.25, 1.0
    dd 0.0, 0.0, 0.0,       0.1875, 1.0, 1.0
    dd 0.0, 0.0, 0.0,       1.0, 1.0, 0.1875
    dd 0.8125, 0.0, 0.0,    1.0, 1.0, 1.0
    dd 0.0, 0.0, 0.8125,    1.0, 1.0, 1.0
    dd 0.0, 0.0, 0.875,     1.0, 1.0, 1.0
    dd 0.0, 0.0, 0.0,       1.0, 1.0, 0.125
    dd 0.875, 0.0, 0.0,     1.0, 1.0, 1.0
    dd 0.0, 0.0, 0.0,       0.125, 1.0, 1.0
    dd 0.25, 0.0, 0.25,     0.75, 1.0, 0.75
board_box: dd -0.48, 0.52, -0.04,  0.48, 1.0, 0.04
post_box:  dd -0.0416667, 0.0, -0.0416667,  0.0416667, 0.52, 0.0416667
; the door's texture runs from the hinge: mirrored for side + 4 * open
door_flip: db 0, 1, 1, 0, 0, 0, 1, 1
sin_16:                                  ; sin(k * 22.5 degrees)
    dd 0.0, 0.3826834, 0.7071068, 0.9238795, 1.0, 0.9238795, 0.7071068, 0.3826834
    dd 0.0, -0.3826834, -0.7071068, -0.9238795, -1.0, -0.9238795, -0.7071068, -0.3826834

section .text

; ================================================================ helpers
; Inside shape_trace: rbp ray context, r12 state, rsi current ray, ebx id,
; r13d r14d r15d cell. Helpers keep those and clobber rax rcx rdx rdi
; r8-r11 xmm0-xmm5.

; eax = light byte -> eax = level 0..15 as seen now. leaf: r9
level_of:
    mov r9d, eax
    shr r9d, 4
    sub r9d, [sky_darken]
    jns .sky
    xor r9d, r9d
.sky:
    and eax, 15
    cmp eax, r9d
    cmovl eax, r9d
    ret

; eax = level -> eax = brightness 0..256. leaf: r9
bright_of:
    lea r9, [light_bright]
    mov eax, [r9 + rax * 4]
    ret

; eax = brightness of the cell (ecx, edx, r8d), slabs and farmland by the rule
; of light.asm. Clobbers ecx edx r8d. Call from shape_trace itself.
cell_bright:
    sub rsp, 40
    call light_level_at
    add rsp, 40
    jmp bright_of

; eax = clamp(floor(xmm0 * 16), 0, 15). leaf
to16:
    mulss xmm0, [f_16]
    cvttss2si eax, xmm0
    test eax, eax
    jns .low
    xor eax, eax
.low:
    cmp eax, 15
    jle .done
    mov eax, 15
.done:
    ret

; eax = texel (tile eax, column ecx, row edx), 0 = see-through. leaf: r9
texel:
    shl eax, 4
    add eax, edx
    shl eax, 4
    add eax, ecx
    lea r9, [tiles]
    mov eax, [r9 + rax * 4]
    ret

; F_P = the point of ray rsi at distance xmm0. leaf: xmm1
point_at:
%assign a 0
%rep 3
    movss xmm1, [rsi + 12 + a]
    mulss xmm1, xmm0
    addss xmm1, [rsi + a]
    movss [r12 + F_P + a], xmm1
%assign a a + 4
%endrep
    ret

; take distance xmm0 as the candidate: CF set if it is outside the cell or
; behind a hit already found. leaf
take_t:
    comiss xmm0, [r12 + F_TMIN]
    jb .no
    comiss xmm0, [r12 + F_TMAX]
    ja .no
    comiss xmm0, [r12 + F_BEST]
    jae .no
    movss [r12 + F_T], xmm0
    clc
    ret
.no:
    stc
    ret

; the texel eax (not 0) at column ecx, row edx, brightness r8d, distance F_T
; is the nearest hit: crack it, shade it, keep it. leaf: rax r9 r10 xmm0 xmm1
emit:
    cmp dword [r12 + F_CRACK], 0
    je .shade
    mov r9d, edx
    shl r9d, 4
    add r9d, ecx
    add r9d, [r12 + F_CRACK]
    lea r10, [tiles]
    mov r9d, [r10 + r9 * 4]
    test r9d, r9d
    jz .shade
    movd xmm0, eax                       ; texel * crack / 128
    movd xmm1, r9d
    pmovzxbw xmm0, xmm0
    pmovzxbw xmm1, xmm1
    pmullw xmm0, xmm1
    psrlw xmm0, 7
    packuswb xmm0, xmm0
    movd eax, xmm0
.shade:
    movd xmm0, eax
    pmovzxbw xmm0, xmm0
    movd xmm1, r8d
    pshuflw xmm1, xmm1, 0
    pmullw xmm0, xmm1
    psrlw xmm0, 8
    packuswb xmm0, xmm0
    movd eax, xmm0
    mov [r12 + F_COL], eax
    mov eax, [r12 + F_T]
    mov [r12 + F_BEST], eax
    mov dword [r12 + F_FOUND], 1
    ret

; slab test. rcx = ray (origin xyz, direction xyz), rdx = box (min, max).
; eax = 1 if they meet: xmm0 / xmm1 entry / exit distance, r8d / r9d axis of
; the entry / exit face. leaf: rax r8-r10 xmm0-xmm5
box_core:
    movss xmm0, [f_neg_big]
    movss xmm1, [f_big]
    xor r8d, r8d
    xor r9d, r9d
    xor r10d, r10d
.axis:
    movss xmm2, [rcx + r10 * 4 + 12]
    movd eax, xmm2
    and eax, 0x7FFFFFFF
    cmp eax, F32(1.0e-9)
    jae .divide
    movss xmm2, [f_tiny]
.divide:
    movss xmm3, [f_one]
    divss xmm3, xmm2
    movss xmm4, [rdx + r10 * 4]
    subss xmm4, [rcx + r10 * 4]
    mulss xmm4, xmm3
    movss xmm5, [rdx + r10 * 4 + 12]
    subss xmm5, [rcx + r10 * 4]
    mulss xmm5, xmm3
    movaps xmm2, xmm4
    minss xmm4, xmm5
    maxss xmm5, xmm2
    comiss xmm4, xmm0
    jbe .far
    movaps xmm0, xmm4
    mov r8d, r10d
.far:
    comiss xmm5, xmm1
    jae .next
    movaps xmm1, xmm5
    mov r9d, r10d
.next:
    inc r10d
    cmp r10d, 3
    jb .axis
    xor eax, eax
    comiss xmm0, xmm1
    ja .done
    comiss xmm1, [f_zero]
    jb .done
    inc eax
.done:
    ret

; box_core of ray rsi and the box at rdx; keeps the results in the state
box_hit:
    mov rcx, rsi
    call box_core
    movss [r12 + F_TN], xmm0
    movss [r12 + F_TF], xmm1
    mov [r12 + F_AN], r8d
    mov [r12 + F_AF], r9d
    ret

; test the plane at rdi (PLANE) against the current ray and keep a hit
table_plane:
    movss xmm4, [rdi]                    ; normal . direction
    mulss xmm4, [rsi + 12]
    movss xmm0, [rdi + 4]
    mulss xmm0, [rsi + 16]
    addss xmm4, xmm0
    movss xmm0, [rdi + 8]
    mulss xmm0, [rsi + 20]
    addss xmm4, xmm0
    movd eax, xmm4
    and eax, 0x7FFFFFFF
    cmp eax, F32(1.0e-7)
    jb .done
    movss xmm5, [rdi]                    ; normal . origin
    mulss xmm5, [rsi]
    movss xmm0, [rdi + 4]
    mulss xmm0, [rsi + 4]
    addss xmm5, xmm0
    movss xmm0, [rdi + 8]
    mulss xmm0, [rsi + 8]
    addss xmm5, xmm0
    movss xmm0, [rdi + 12]
    subss xmm0, xmm5
    divss xmm0, xmm4
    call take_t
    jc .done
    call point_at
    mov eax, [rdi + 16]
    movss xmm0, [r12 + F_P + rax]
    subss xmm0, [r12 + F_ULO]
    mulss xmm0, [r12 + F_USC]
    comiss xmm0, [f_zero]
    jb .done
    comiss xmm0, [f_one]
    jae .done
    call to16
    mov ecx, eax
    cmp dword [rdi + 20], 0
    jne .flat
    movss xmm0, [r12 + F_P + 4]
    comiss xmm0, [r12 + F_YLO]
    jb .done
    comiss xmm0, [r12 + F_YHI]
    jae .done
    mulss xmm0, [f_16]
    cvttss2si eax, xmm0
    mov edx, [r12 + F_ROWB]
    sub edx, eax
    jns .row_low
    xor edx, edx
.row_low:
    cmp edx, 15
    jle .sample
    mov edx, 15
    jmp .sample
.flat:
    movss xmm0, [r12 + F_P + 8]
    comiss xmm0, [f_zero]
    jb .done
    comiss xmm0, [f_one]
    jae .done
    call to16
    mov edx, eax
.sample:
    mov eax, [r12 + F_TILE]
    call texel
    test eax, eax
    jz .done
    mov r8d, [r12 + F_BR]
    cmp edx, [r12 + F_GLOW]
    jge .keep
    mov r8d, 256
.keep:
    call emit
.done:
    ret

; ecx = column of a box side face at F_P, running left to right as seen.
; eax = axis of the face (0 = x, 2 = z). leaf-ish
side_column:
    cmp eax, 0
    jne .z
    movss xmm0, [r12 + F_P + 8]          ; x face: z, mirrored looking -x
    movss xmm1, [rsi + 12]
    comiss xmm1, [f_zero]
    ja .done
    jmp .mirror
.z:
    movss xmm0, [r12 + F_P]              ; z face: x, mirrored looking +z
    movss xmm1, [rsi + 20]
    comiss xmm1, [f_zero]
    jbe .done
.mirror:
    movss xmm1, [f_one]
    subss xmm1, xmm0
    movaps xmm0, xmm1
.done:
    call to16
    mov ecx, eax
    ret

; edx = tile row of a side face at F_P (row 0 = top of the cell)
side_row:
    movss xmm0, [f_one]
    subss xmm0, [r12 + F_P + 4]
    call to16
    mov edx, eax
    ret

; eax = brightness eax times the shade of face axis ecx (x 188, y 256 from
; above and 135 from below, z 222)
shade_face:
    cmp ecx, 1
    je .y
    test ecx, ecx
    mov ecx, 188
    jz .mul
    mov ecx, 222
    jmp .mul
.y:
    mov ecx, 256
    cmp dword [rsi + 16], 0              ; the sign bit of dy
    jl .mul
    mov ecx, 135
.mul:
    imul eax, ecx
    shr eax, 8
    ret

; eax = 1 if F_P (at distance xmm0) lies near two sides of F_BOX, i.e. on a
; line of its wire frame
on_edge:
    mulss xmm0, [f_line_k]
    maxss xmm0, [f_line_min]
    minss xmm0, [f_line_max]
    xor eax, eax
    xor ecx, ecx
.axis:
    movss xmm1, [r12 + F_P + rcx * 4]
    subss xmm1, [r12 + F_BOX + rcx * 4]
    comiss xmm1, xmm0
    jb .near
    movss xmm1, [r12 + F_BOX + 12 + rcx * 4]
    subss xmm1, [r12 + F_P + rcx * 4]
    comiss xmm1, xmm0
    jae .next
.near:
    inc eax
.next:
    inc ecx
    cmp ecx, 3
    jb .axis
    cmp eax, 2
    setae al
    movzx eax, al
    ret

; cracks and selection lines of the targeted cell
target_setup:
    cmp dword [target_valid], 0
    je .done
    cmp r13d, [target_x]
    jne .done
    cmp r14d, [target_y]
    jne .done
    cmp r15d, [target_z]
    jne .done
    cmp ebx, B_FIRE                      ; flames have no frame
    je .done
    mov eax, [render_crack_stage]
    test eax, eax
    jle .lines
    cmp eax, 10
    jg .lines
    add eax, T_CRACK - 1
    shl eax, 8
    mov [r12 + F_CRACK], eax
.lines:
    mov ecx, ebx
    mov edx, [r12 + F_DATA]
    lea r8, [r12 + F_BOX]
    call box_of
    lea rdx, [r12 + F_BOX]
    call box_hit
    test eax, eax
    jz .done
    movss xmm0, [r12 + F_TN]
    comiss xmm0, [r12 + F_TMIN]
    jb .back
    call point_at
    call on_edge
    test eax, eax
    jz .back
    mov eax, [r12 + F_TN]
    mov [r12 + F_FRONT], eax
.back:
    movss xmm0, [r12 + F_TF]
    comiss xmm0, [r12 + F_TMIN]
    jb .done
    call point_at
    call on_edge
    test eax, eax
    jz .done
    mov eax, [r12 + F_TF]
    mov [r12 + F_BACK], eax
.done:
    ret

; the pixel of the sign text at u (xmm0, left to right) and v (xmm1, top to
; bottom) of the board: eax = 1 if it is ink. 96 x 40 pixels, 4 lines of 15
; characters of the 5 x 7 font (an eighth row for descenders), each line
; centred, in the case they were typed. Uses F_TEXT.
text_pixel:
    mulss xmm0, [f_96]
    cvttss2si r8d, xmm0                  ; x
    mulss xmm1, [f_40]
    cvttss2si eax, xmm1
    sub eax, 2
    js .no
    xor edx, edx
    mov ecx, 9
    div ecx                              ; eax line, edx row of the glyph
    cmp eax, 4
    jae .no
    cmp edx, 8
    jae .no
    mov r9d, edx
    shl eax, 4
    mov r10, [r12 + F_TEXT]
    add r10, rax                         ; the line
    xor ecx, ecx
.length:
    cmp byte [r10 + rcx], 0
    je .measured
    inc ecx
    cmp ecx, 15
    jb .length
.measured:
    imul eax, ecx, 6
    mov edx, 97
    sub edx, eax
    shr edx, 1                           ; first column of the line
    sub r8d, edx
    js .no
    mov eax, r8d
    xor edx, edx
    mov r11d, 6
    div r11d                             ; eax character, edx column
    cmp eax, ecx
    jae .no
    cmp edx, 5
    jae .no
    movzx eax, byte [r10 + rax]
    sub eax, 32
    cmp eax, 126 - 32
    ja .no
    cmp eax, 'Z' - 32
    ja .small
    cmp r9d, 7
    jae .no
    imul eax, eax, 7
    add eax, r9d
    lea r10, [font]
    movzx eax, byte [r10 + rax]
    mov ecx, 4
    sub ecx, edx
    shr eax, cl
    and eax, 1
    ret
.small:                                  ; lower case from the UI's font (bit 7
    lea r10, [uiart_font_adv]            ; leftmost), narrow glyphs centred
    movzx ecx, byte [r10 + rax]
    mov r11d, 6
    sub r11d, ecx
    sar r11d, 1
    sub edx, r11d
    js .no
    lea eax, [r9 + rax * 8]
    lea r10, [uiart_font]
    movzx eax, byte [r10 + rax]
    mov ecx, 7
    sub ecx, edx
    shr eax, cl
    and eax, 1
    ret
.no:
    xor eax, eax
    ret

; ================================================================ the hook
shape_trace:
    PROC_BEGIN F_SIZE
    mov rbp, rcx
    lea r12, LV(0)
    mov ebx, [rbp + R_ID]
    mov r13d, [rbp + R_CX]
    mov r14d, [rbp + R_CY]
    mov r15d, [rbp + R_CZ]

    ; the ray in cell coordinates
    mov eax, r13d
    sub eax, [world_origin_x]
    cvtsi2ss xmm0, eax
    movss xmm1, [cam_x]
    subss xmm1, xmm0
    movss [r12 + F_RAY], xmm1
    cvtsi2ss xmm0, r14d
    movss xmm1, [cam_y]
    subss xmm1, xmm0
    movss [r12 + F_RAY + 4], xmm1
    mov eax, r15d
    sub eax, [world_origin_z]
    cvtsi2ss xmm0, eax
    movss xmm1, [cam_z]
    subss xmm1, xmm0
    movss [r12 + F_RAY + 8], xmm1
    mov eax, [rbp + R_DX]
    mov [r12 + F_RAY + 12], eax
    mov eax, [rbp + R_DY]
    mov [r12 + F_RAY + 16], eax
    mov eax, [rbp + R_DZ]
    mov [r12 + F_RAY + 20], eax
    lea rsi, [r12 + F_RAY]

    movss xmm0, [rbp + R_TIN]
    subss xmm0, [f_teps]
    maxss xmm0, [f_tfloor]
    movss [r12 + F_TMIN], xmm0
    movss xmm0, [rbp + R_TOUT]
    addss xmm0, [f_teps]
    movss [r12 + F_TMAX], xmm0
    mov dword [r12 + F_BEST], F32(1.0e30)
    mov dword [r12 + F_FOUND], 0
    mov dword [r12 + F_CRACK], 0
    mov dword [r12 + F_FRONT], F32(-1.0)
    mov dword [r12 + F_BACK], F32(-1.0)
    mov eax, [rbp + R_LIGHT]
    call level_of
    call bright_of
    mov [r12 + F_OWN], eax
    mov [r12 + F_BR], eax
    mov dword [r12 + F_ULO], 0
    mov dword [r12 + F_USC], F32(1.0)
    mov dword [r12 + F_YLO], 0
    mov dword [r12 + F_YHI], F32(1.0)
    mov dword [r12 + F_ROWB], 15
    mov dword [r12 + F_GLOW], 0
    mov eax, [rbp + R_DATAV]
    mov [r12 + F_DATA], eax
    call target_setup

    lea rax, [blk_shape]
    movzx eax, byte [rax + rbx]
    cmp eax, SH_CROSS
    je .cross
    cmp eax, SH_TORCH
    je .torch
    cmp eax, SH_SLAB
    je .slab
    cmp eax, SH_FARMLAND
    je .farmland
    cmp eax, SH_FIRE
    je .fire
    cmp eax, SH_CROPS
    je .crops
    cmp eax, SH_DOOR
    je .door
    cmp eax, SH_LADDER
    je .ladder
    cmp eax, SH_SIGN
    je .sign
    cmp eax, SH_GEAR
    je .gear
    mov eax, 2                           ; an unknown shape: a cube
    jmp .out

    ; ------------------------------------------ two crossed planes
.cross:
    lea rax, [blk_tiles]
    movzx eax, byte [rax + rbx * 4 + 2]
    mov [r12 + F_TILE], eax
    mov dword [r12 + F_ULO], F32(0.05)
    mov dword [r12 + F_USC], F32(1.1111111)
    lea rdi, [cross_planes]
    call table_plane
    add rdi, PLANE_SIZE
    call table_plane
    jmp .finish

    ; ------------------------------------------ wheat: four planes, sunk 1/16
.crops:
    mov eax, [r12 + F_DATA]
    and eax, 7
    add eax, T_CROPS
    mov [r12 + F_TILE], eax
    mov dword [r12 + F_YHI], F32(0.9375)
    mov dword [r12 + F_ROWB], 14
    lea rdi, [crop_planes]
    call table_plane
%rep 3
    add rdi, PLANE_SIZE
    call table_plane
%endrep
    jmp .finish

    ; ------------------------------------------ torch: four planes and a top
.torch:
    mov dword [r12 + F_TILE], T_TORCH
    mov dword [r12 + F_YHI], F32(0.6875)
    mov dword [r12 + F_GLOW], 8
    mov eax, [r12 + F_DATA]
    and eax, 7
    sub eax, 2
    cmp eax, 3
    ja .torch_planes
    ; on a wall: shear the ray so that the leaning post stands upright
    imul eax, eax, 12
    lea rdi, [wall_torch]
    add rdi, rax
%assign a 0
%rep 6
    mov eax, [r12 + F_RAY + a]
    mov [r12 + F_RAY2 + a], eax
%assign a a + 4
%endrep
    movss xmm0, [r12 + F_RAY + 4]
    subss xmm0, [f_torch_y0]
    movss [r12 + F_RAY2 + 4], xmm0       ; height above the foot
    mulss xmm0, [rdi + 8]
    mov eax, [rdi]                       ; sheared axis
    movss xmm1, [r12 + F_RAY + rax]
    subss xmm1, [rdi + 4]
    subss xmm1, xmm0
    addss xmm1, [f_half]
    movss [r12 + F_RAY2 + rax], xmm1
    movss xmm0, [r12 + F_RAY + 16]
    mulss xmm0, [rdi + 8]
    movss xmm1, [r12 + F_RAY + rax + 12]
    subss xmm1, xmm0
    movss [r12 + F_RAY2 + rax + 12], xmm1
    lea rsi, [r12 + F_RAY2]
.torch_planes:
    lea rdi, [torch_planes]
    call table_plane
%rep 3
    add rdi, PLANE_SIZE
    call table_plane
%endrep
    ; the top of the post: the two columns of the two flame rows
    movss xmm0, [f_torch_top]
    subss xmm0, [rsi + 4]
    divss xmm0, [rsi + 16]
    call take_t
    jc .finish
    call point_at
    movss xmm0, [r12 + F_P]
    comiss xmm0, [f_torch_lo]
    jb .finish
    comiss xmm0, [f_torch_hi]
    jae .finish
    call to16
    mov ecx, eax
    movss xmm0, [r12 + F_P + 8]
    comiss xmm0, [f_torch_lo]
    jb .finish
    comiss xmm0, [f_torch_hi]
    jae .finish
    call to16
    lea edx, [rax - 1]
    mov eax, T_TORCH
    call texel
    test eax, eax
    jz .finish
    mov r8d, 256
    call emit
    jmp .finish

    ; ------------------------------------------ slab and farmland
.slab:
    lea rax, [boxes + BX_SLAB * 24]
    jmp .low_block
.farmland:
    lea rax, [boxes + BX_FARMLAND * 24]
.low_block:
    mov rcx, [rax]
    mov [r12 + F_BOX], rcx
    mov rcx, [rax + 8]
    mov [r12 + F_BOX + 8], rcx
    mov rcx, [rax + 16]
    mov [r12 + F_BOX + 16], rcx
    lea rdx, [r12 + F_BOX]
    call box_hit
    test eax, eax
    jz .low_done
    movss xmm0, [r12 + F_TN]
    call take_t
    jc .low_done
    call point_at
    mov eax, [r12 + F_AN]
    cmp eax, 1
    jne .low_side
    ; top (lit like the cell itself) or bottom (lit by the cell below)
    movss xmm0, [r12 + F_P]
    call to16
    mov ecx, eax
    movss xmm0, [r12 + F_P + 8]
    call to16
    mov edi, eax                         ; row
    mov r8d, r15d
    mov eax, T_SLAB_TOP
    cmp ebx, B_FARMLAND
    jne .top_tile
    mov eax, T_FARMLAND_DRY
    cmp dword [r12 + F_DATA], 0
    je .top_tile
    mov eax, T_FARMLAND_WET
.top_tile:
    mov [r12 + F_LOOP], ecx              ; column
    cmp dword [r12 + F_RAY + 16], 0
    jge .under
    mov [r12 + F_TILE], eax              ; looking down: the top
    mov eax, [r12 + F_OWN]
    jmp .low_flat
.under:
    mov eax, T_SLAB_TOP
    cmp ebx, B_FARMLAND
    jne .under_tile
    mov eax, T_DIRT
.under_tile:
    mov [r12 + F_TILE], eax
    mov ecx, r13d
    lea edx, [r14 - 1]
    call cell_bright
.low_flat:
    mov ecx, 1
    call shade_face
    mov r8d, eax
    mov ecx, [r12 + F_LOOP]
    mov edx, edi
    jmp .low_sample
.low_side:
    mov [r12 + F_LOOP], eax              ; axis of the face
    mov ecx, r13d
    mov edx, r14d
    mov r8d, r15d
    cmp eax, 0
    jne .front_z
    dec ecx                              ; the cell in front of the face
    cmp dword [r12 + F_RAY + 12], 0
    jge .front
    add ecx, 2
    jmp .front
.front_z:
    dec r8d
    cmp dword [r12 + F_RAY + 20], 0
    jge .front
    add r8d, 2
.front:
    call cell_bright
    mov ecx, [r12 + F_LOOP]
    call shade_face
    mov r8d, eax
    mov eax, T_SLAB_SIDE
    cmp ebx, B_FARMLAND
    jne .side_tile
    mov eax, T_DIRT
.side_tile:
    mov [r12 + F_TILE], eax
    mov eax, [r12 + F_LOOP]
    call side_column
    call side_row
.low_sample:
    mov eax, [r12 + F_TILE]
    call texel
    test eax, eax
    jz .low_done
    call emit
.low_done:
    cmp ebx, B_FARMLAND
    jne .finish
    ; wheat above reaches a sixteenth down into this cell
    mov ecx, r13d
    lea edx, [r14 + 1]
    mov r8d, r15d
    call get_block
    cmp eax, B_CROPS
    jne .finish
    call cell_bright
    mov [r12 + F_BR], eax
    mov ecx, r13d
    lea edx, [r14 + 1]
    mov r8d, r15d
    call get_data
    and eax, 7
    add eax, T_CROPS
    mov [r12 + F_TILE], eax
    mov dword [r12 + F_CRACK], 0
    mov dword [r12 + F_YLO], F32(0.9375)
    mov dword [r12 + F_ROWB], 30
    lea rdi, [crop_planes]
    call table_plane
%rep 3
    add rdi, PLANE_SIZE
    call table_plane
%endrep
    jmp .finish

    ; ------------------------------------------ fire
.fire:
    xor edi, edi                         ; sides with something to burn
%macro BURNS 4                           ; dx, dy, dz, bit
    lea ecx, [r13 + (%1)]
    lea edx, [r14 + (%2)]
    lea r8d, [r15 + (%3)]
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_FLAMMABLE
    jz %%no
    or edi, %4
%%no:
%endmacro
    BURNS -1, 0, 0, 1
    BURNS 1, 0, 0, 2
    BURNS 0, 0, -1, 4
    BURNS 0, 0, 1, 8
    ; standing on ground, or with nothing beside it: flames all round
    mov ecx, r13d
    lea edx, [r14 - 1]
    mov r8d, r15d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_SOLID
    jnz .all_round
    test edi, edi
    jnz .flames
.all_round:
    mov edi, 31
.flames:
    mov [r12 + F_MASK], edi
    mov dword [r12 + F_TILE], T_FIRE
    mov dword [r12 + F_BR], 256
    mov dword [r12 + F_LOOP], 0
.flame:
    mov eax, [r12 + F_LOOP]
    lea rcx, [fire_bits]
    movzx ecx, byte [rcx + rax]
    test [r12 + F_MASK], ecx
    jz .next_flame
    imul eax, eax, PLANE_SIZE
    lea rdi, [fire_planes]
    add rdi, rax
    call table_plane
.next_flame:
    inc dword [r12 + F_LOOP]
    cmp dword [r12 + F_LOOP], 6
    jb .flame
    jmp .finish

    ; ------------------------------------------ door: a thin panel
.door:
    mov eax, [r12 + F_DATA]
    mov ecx, eax
    and ecx, 3                           ; closed side
    shr eax, 2
    and eax, 1                           ; open
    lea edi, [rcx + rax]
    and edi, 3                           ; the side it stands on now
    lea ecx, [rcx + rax * 4]
    mov [r12 + F_MASK], ecx              ; mirror table index
    mov eax, edi
    imul eax, eax, 24
    lea rcx, [boxes + BX_DOOR * 24]
    add rcx, rax
    mov rax, [rcx]
    mov [r12 + F_BOX], rax
    mov rax, [rcx + 8]
    mov [r12 + F_BOX + 8], rax
    mov rax, [rcx + 16]
    mov [r12 + F_BOX + 16], rax
    and edi, 1
    add edi, edi                         ; thin axis: 0 or 2
    mov [r12 + F_LOOP], edi
    mov eax, T_DOOR_BOTTOM
    mov ecx, T_DOOR_TOP
    test dword [r12 + F_DATA], 8
    cmovnz eax, ecx
    mov [r12 + F_TILE], eax
    lea rdx, [r12 + F_BOX]
    call box_hit
    test eax, eax
    jz .finish
    movss xmm0, [r12 + F_TN]
    call take_t
    jc .finish
    call point_at
    mov eax, [r12 + F_AN]
    cmp eax, [r12 + F_LOOP]
    jne .door_edge
    call .door_face
    jnz .finish
    ; a window: the other face of the panel
    mov eax, [r12 + F_AF]
    cmp eax, [r12 + F_LOOP]
    jne .finish
    movss xmm0, [r12 + F_TF]
    call take_t
    jc .finish
    call point_at
    call .door_face
    jmp .finish
.door_edge:
    ; column 0..2 across the thickness
    mov edi, [r12 + F_LOOP]
    movss xmm0, [r12 + F_P + rdi * 4]
    shr edi, 1
    subss xmm0, [r12 + F_BOX + rdi * 8]
    call to16
    mov ecx, eax
    xor edx, edx                         ; top and bottom: the top rail
    cmp dword [r12 + F_AN], 1
    je .door_edge_lit
    call side_row
.door_edge_lit:
    mov [r12 + F_MASK], ecx
    mov eax, [r12 + F_OWN]
    mov ecx, [r12 + F_AN]
    call shade_face
    mov r8d, eax
    mov ecx, [r12 + F_MASK]
    mov eax, [r12 + F_TILE]
    call texel
    test eax, eax
    jz .finish
    call emit
    jmp .finish

; a large face of the door at F_P: ZF clear if the texel there is solid
; (called from .door only: one return address on the stack, no alignment need)
.door_face:
    mov eax, 2
    sub eax, [r12 + F_LOOP]              ; the coordinate along the face
    movss xmm0, [r12 + F_P + rax * 4]
    mov eax, [r12 + F_MASK]
    lea rcx, [door_flip]
    cmp byte [rcx + rax], 0
    je .unflipped
    movss xmm1, [f_one]
    subss xmm1, xmm0
    movaps xmm0, xmm1
.unflipped:
    call to16
    mov ecx, eax
    mov [r12 + F_TEXT], rcx
    call side_row
    mov eax, [r12 + F_TILE]
    call texel
    test eax, eax
    jz .no_face
    mov edi, eax
    mov eax, [r12 + F_OWN]
    mov ecx, [r12 + F_LOOP]
    call shade_face
    mov r8d, eax
    mov ecx, [r12 + F_TEXT]
    mov eax, edi
    call emit
    or eax, 1                            ; ZF clear
.no_face:
    ret

    ; ------------------------------------------ ladder: one plane by the wall
.ladder:
    mov eax, [r12 + F_DATA]
    and eax, 7
    sub eax, 2
    cmp eax, 3
    jbe .ladder_wall
    xor eax, eax                         ; no wall given: the +z one
.ladder_wall:
    mov dword [r12 + F_TILE], T_LADDER
    mov ecx, 222
    cmp eax, 2
    jb .ladder_lit
    mov ecx, 188
.ladder_lit:
    imul ecx, [r12 + F_OWN]
    shr ecx, 8
    mov [r12 + F_BR], ecx
    imul eax, eax, PLANE_SIZE
    lea rdi, [ladder_planes]
    add rdi, rax
    call table_plane
    jmp .finish

    ; ------------------------------------------ sign: a board on a post
.sign:
    mov ecx, r13d
    mov edx, r14d
    mov r8d, r15d
    call tileents_sign_text
    mov [r12 + F_TEXT], rax
    ; turn the ray: axis 0 to the reader's right, axis 2 out of the front
    mov eax, [r12 + F_DATA]
    and eax, 15
    lea rcx, [sin_16]
    movss xmm3, [rcx + rax * 4]
    xorps xmm4, xmm4
    subss xmm4, xmm3                     ; n.x = -sin a
    add eax, 4
    and eax, 15
    movss xmm5, [rcx + rax * 4]          ; n.z = cos a
%macro TURN 3                            ; x offset, z offset, bias
    movss xmm0, [r12 + F_RAY + %1]
    movss xmm1, [r12 + F_RAY + %2]
%if %3
    subss xmm0, [f_half]
    subss xmm1, [f_half]
%endif
    movaps xmm2, xmm0
    mulss xmm0, xmm5
    movaps xmm3, xmm1
    mulss xmm3, xmm4
    subss xmm0, xmm3                     ; x n.z - z n.x
    movss [r12 + F_RAY2 + %1], xmm0
    mulss xmm2, xmm4
    mulss xmm1, xmm5
    addss xmm2, xmm1                     ; x n.x + z n.z
    movss [r12 + F_RAY2 + %2], xmm2
%endmacro
    TURN 0, 8, 1
    TURN 12, 20, 0
    mov eax, [r12 + F_RAY + 4]
    mov [r12 + F_RAY2 + 4], eax
    mov eax, [r12 + F_RAY + 16]
    mov [r12 + F_RAY2 + 16], eax
    lea rsi, [r12 + F_RAY2]

    ; the board
    lea rdx, [board_box]
    call box_hit
    test eax, eax
    jz .post
    movss xmm0, [r12 + F_TN]
    call take_t
    jc .post
    call point_at
    movss xmm0, [r12 + F_P]
    addss xmm0, [f_board_hw]
    mulss xmm0, [f_board_sc]             ; 0..1 left to right on the front
    mov dword [r12 + F_MASK], 0          ; ink
    cmp dword [r12 + F_AN], 2
    jne .board_coords
    cmp dword [rsi + 20], 0
    jl .reading
    movss xmm1, [f_one]                  ; from behind
    subss xmm1, xmm0
    movaps xmm0, xmm1
    jmp .board_coords
.reading:
    cmp qword [r12 + F_TEXT], 0
    je .board_coords
    movss [r12 + F_LOOP], xmm0
    movss xmm1, [f_one]
    subss xmm1, [r12 + F_P + 4]
    mulss xmm1, [f_board_vsc]
    call text_pixel
    mov [r12 + F_MASK], eax
    movss xmm0, [r12 + F_LOOP]
.board_coords:
    call to16
    mov ecx, eax
    call side_row
    cmp dword [r12 + F_AN], 0
    jne .not_end
    xor ecx, ecx
.not_end:
    cmp dword [r12 + F_AN], 1
    jne .not_lid
    xor edx, edx
.not_lid:
    mov [r12 + F_LOOP], ecx
    mov eax, [r12 + F_OWN]
    mov ecx, [r12 + F_AN]
    call shade_face
    mov r8d, eax
    mov ecx, [r12 + F_LOOP]
    mov eax, T_SIGN_BOARD
    call texel
    cmp dword [r12 + F_MASK], 0
    je .board_wood
    mov eax, TEXT_COLOUR
.board_wood:
    test eax, eax
    jz .post
    call emit
.post:
    lea rdx, [post_box]
    call box_hit
    test eax, eax
    jz .finish
    movss xmm0, [r12 + F_TN]
    call take_t
    jc .finish
    call point_at
    ; column across the post, whichever side is seen
    movss xmm0, [r12 + F_P]
    cmp dword [r12 + F_AN], 0
    jne .post_column
    movss xmm0, [r12 + F_P + 8]
.post_column:
    addss xmm0, [f_half]
    call to16
    mov ecx, eax
    call side_row
    mov [r12 + F_LOOP], ecx
    mov eax, [r12 + F_OWN]
    mov ecx, [r12 + F_AN]
    call shade_face
    mov r8d, eax
    mov ecx, [r12 + F_LOOP]
    mov eax, T_SIGN_POST
    call texel
    test eax, eax
    jz .finish
    call emit
    jmp .finish

    ; ------------------------------------------ gear: on every solid neighbour
.gear:
    mov dword [r12 + F_TILE], T_GEAR
    mov dword [r12 + F_LOOP], 0
.wheel:
    mov eax, [r12 + F_LOOP]
    lea rcx, [neighbour_offsets]
    lea rcx, [rcx + rax * 4]
    movsx edx, byte [rcx + 1]
    movsx r8d, byte [rcx + 2]
    movsx ecx, byte [rcx]
    add ecx, r13d
    add edx, r14d
    add r8d, r15d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_OPAQUE
    jz .next_wheel
    mov eax, [r12 + F_LOOP]
    lea rcx, [gear_shade]
    mov ecx, [rcx + rax * 4]
    imul ecx, [r12 + F_OWN]
    shr ecx, 8
    mov [r12 + F_BR], ecx
    imul eax, eax, PLANE_SIZE
    lea rdi, [gear_planes]
    add rdi, rax
    call table_plane
.next_wheel:
    inc dword [r12 + F_LOOP]
    cmp dword [r12 + F_LOOP], 6
    jb .wheel

    ; ------------------------------------------ the shape against the frame
.finish:
    cmp dword [r12 + F_FRONT], 0         ; -1.0 reads as a negative integer
    jl .no_front
    mov eax, LINE_COLOUR
    cmp dword [r12 + F_FOUND], 0
    je .front_line
    movss xmm0, [r12 + F_BEST]
    addss xmm0, [f_line_eps]
    comiss xmm0, [r12 + F_FRONT]
    jb .shape
    mov eax, [r12 + F_COL]               ; the line darkens the shape under it
    shr eax, 2
    and eax, 0x003F3F3F
.front_line:
    mov ecx, [r12 + F_FRONT]
    jmp .hit
.no_front:
    cmp dword [r12 + F_FOUND], 0
    jne .shape
    cmp dword [r12 + F_BACK], 0
    jl .miss
    mov eax, LINE_COLOUR
    mov ecx, [r12 + F_BACK]
    jmp .hit
.shape:
    mov eax, [r12 + F_COL]
    mov ecx, [r12 + F_BEST]
.hit:
    mov [rbp + R_HIT_COL], eax
    mov [rbp + R_HIT_T], ecx
    mov eax, 1
    jmp .out
.miss:
    xor eax, eax
.out:
    PROC_END

; ================================================================ boxes
; the selection box of block ecx with data edx -> 6 floats at r8; eax = 1 if
; it is not the whole cell. leaf: rax rcx rdx r9
box_of:
    movzx ecx, cl
    lea rax, [blk_shape]
    movzx eax, byte [rax + rcx]
    cmp eax, SH_CROSS
    jne .not_cross
    mov eax, BX_FLOWER
    cmp ecx, B_SAPLING
    jne .not_sapling
    mov eax, BX_SAPLING
.not_sapling:
    cmp ecx, B_MUSH_BROWN
    je .mushroom
    cmp ecx, B_MUSH_RED
    jne .copy
.mushroom:
    mov eax, BX_MUSHROOM
    jmp .copy
.not_cross:
    cmp eax, SH_TORCH
    jne .not_torch
    and edx, 7
    mov eax, BX_TORCH
    lea ecx, [rdx - 2]
    cmp ecx, 3
    ja .copy
    lea eax, [rdx + BX_TORCH - 1]
    jmp .copy
.not_torch:
    cmp eax, SH_DOOR
    jne .not_door
    mov eax, edx
    shr eax, 2
    and eax, 1
    add eax, edx
    and eax, 3
    add eax, BX_DOOR
    jmp .copy
.not_door:
    cmp eax, SH_LADDER
    jne .not_ladder
    and edx, 7
    lea eax, [rdx + BX_LADDER - 2]
    lea ecx, [rdx - 2]
    cmp ecx, 3
    jbe .copy
    mov eax, BX_LADDER
    jmp .copy
.not_ladder:
    mov ecx, BX_SLAB
    cmp eax, SH_SLAB
    je .found
    mov ecx, BX_FARMLAND
    cmp eax, SH_FARMLAND
    je .found
    mov ecx, BX_CROPS
    cmp eax, SH_CROPS
    je .found
    mov ecx, BX_SIGN
    cmp eax, SH_SIGN
    je .found
    mov ecx, BX_FULL
.found:
    mov eax, ecx
.copy:
    xor r9d, r9d
    cmp eax, BX_FULL
    setne r9b
    imul eax, eax, 24
    lea rcx, [boxes]
    add rcx, rax
    mov rax, [rcx]
    mov [r8], rax
    mov rax, [rcx + 8]
    mov [r8 + 8], rax
    mov rax, [rcx + 16]
    mov [r8 + 16], rax
    mov eax, r9d
    ret

shapes_box:
    jmp box_of

; locals: box 0..23, ray pointer 24
shapes_ray_box:
    PROC_BEGIN 48
    mov rbx, rcx
    mov ecx, edx
    mov edx, r8d
    lea r8, LV(0)
    call box_of
    mov rcx, rbx
    lea rdx, LV(0)
    call box_core
    test eax, eax
    jz .done
    maxss xmm0, [f_zero]
    ; axis r8d and the direction's sign give the face
    mov edx, [rbx + r8 * 4 + 12]
    shr edx, 31                          ; 1 = travelling towards -
    lea rcx, [entry_face]
    lea rdx, [rdx + r8 * 2]
    movzx edx, byte [rcx + rdx]
.done:
    PROC_END

section .rdata
; face entered, per axis: travelling towards + / towards -
entry_face: db 4, 5, 0, 1, 2, 3
