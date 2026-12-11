; Blockcraft ASM - F7: an isometric picture of the loaded world.
; Owner: P25 PLATFORM.
;
; Every pixel is a ray of one fixed direction (45 degrees round, 30 down)
; walked through the block window, so what is in front hides what is behind.
; Cubes sample their tile and take the light of the cell in front of the face,
; as the ray caster does; other shapes go through shape_trace; water is seen
; through once. It is always daylight. The picture goes row by row into a
; 32-bit BMP: <exe>\screenshots\blockcraft_iso_0001.bmp, the next free number.
;
;   iso_screenshot() -> eax 1 if written; also tells the player
;   iso_path         the file written (or tried) last
;   iso_folder       where to write instead; "" = screenshots beside the exe
;   iso_project(xmm0 x, xmm1 y, xmm2 z) -> eax column, edx row of that point
;       (relative to the origin) in the last picture
;   iso_width, iso_height   its size
%include "common.inc"

extern GetModuleFileNameA, CreateDirectoryA, CreateFileA, WriteFile
extern CloseHandle, DeleteFileA, GetLastError

global iso_screenshot, iso_project, iso_folder, iso_path, iso_width, iso_height

%define MAX_W        2048
%define MAX_H        2048
%define MAX_SIDE     (31 * CHUNK)        ; blocks along x and z, at most
%define PATH_BYTES   400
%define BACKGROUND   0x00101014
%define WATER_PLAIN  0x003454C0          ; where the water tile is clear
%define GENERIC_WRITE 0x40000000
%define CREATE_NEW   1
%define ERROR_FILE_EXISTS 80
%define ERROR_ALREADY_EXISTS 183

section .rdata align=16
w_through:    dw 96, 96, 96, 96, 0, 0, 0, 0      ; seen through water: the bed
w_water:      dw 160, 160, 160, 160, 0, 0, 0, 0  ; and the surface
; right = (-r, 0, r), up = (ux, uy, ux), forward = (dxz, -0.5, dxz)
f_r:          dd 0.70710678
f_ux:         dd 0.35355339
f_uy:         dd 0.86602540
f_dxz:        dd 0.61237244
f_dy:         dd -0.5
f_dt:         dd 1.63299316              ; 1 / dxz
f_two:        dd 2.0                     ; 1 / -dy, and the smallest scale
f_half:       dd 0.5
f_one:        dd 1.0
f_16:         dd 16.0
f_six:        dd 6.0                     ; pixels per block, at most
f_fit:        dd 1131.0                  ; 1600 / sqrt 2: width / side
f_wide:       dd 1.41421356
f_nudge:      dd 0.001
s_folder:     db "screenshots", 0
s_name:       db 0x5C, "blockcraft_iso_0000.bmp", 0
%define NAME_DIGITS 16                   ; where "0000" starts in s_name
s_saved:      db "Saved screenshots", 0x5C, 0
s_failed:     db "Could not save the screenshot", 0

section .bss
alignb 16
iso_ray:      resb RAY_CTX_SIZE          ; for shape_trace
iso_row:      resd MAX_W
iso_tops:     resb MAX_SIDE * MAX_SIDE   ; per column: highest block + 1
iso_folder:   resb PATH_BYTES
iso_path:     resb PATH_BYTES + 64
iso_msg:      resb 64
iso_hdr:      resb 56
iso_x0:       resd 1                     ; the area, relative to the origin
iso_x1:       resd 1
iso_z0:       resd 1
iso_z1:       resd 1
iso_side:     resd 1
iso_top:      resd 1
iso_x0f:      resd 1
iso_x1f:      resd 1
iso_z0f:      resd 1
iso_z1f:      resd 1
iso_topf:     resd 1
iso_ppb:      resd 1                     ; pixels per block
iso_umin:     resd 1                     ; left edge, top edge of the picture
iso_vmax:     resd 1
iso_w0:       resd 1                     ; the rays start on this plane
iso_ox:       resd 1                     ; origin of the current ray
iso_oy:       resd 1
iso_oz:       resd 1
iso_width:    resd 1
iso_height:   resd 1
iso_keep:     resd 5                     ; cam_x, y, z, sky_darken, target_valid

section .text

; ================================================================ the area
; what is loaded around the player, the size of the picture and the column tops
iso_setup:
    PROC_BEGIN
    mov r12d, [load_radius]
    cmp r12d, 1
    jge .low
    mov r12d, 1
.low:
    cmp r12d, MAX_RADIUS
    jle .radius
    mov r12d, MAX_RADIUS
.radius:
    ; r13d, r14d: absolute x, z of the area's first block
    roundss xmm0, [player_x], 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    sar eax, CHUNK_BITS
    sub eax, r12d
    shl eax, CHUNK_BITS
    mov r13d, eax
    roundss xmm0, [player_z], 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    sar eax, CHUNK_BITS
    sub eax, r12d
    shl eax, CHUNK_BITS
    mov r14d, eax
    lea eax, [r12 * 2 + 1]
    shl eax, CHUNK_BITS
    mov [iso_side], eax
    mov ecx, r13d
    sub ecx, [world_origin_x]
    mov [iso_x0], ecx
    add ecx, eax
    mov [iso_x1], ecx
    mov ecx, r14d
    sub ecx, [world_origin_z]
    mov [iso_z0], ecx
    add ecx, eax
    mov [iso_z1], ecx

    ; the top of every column (0: empty or not loaded)
    xor r15d, r15d                   ; the highest
    xor edi, edi                     ; along z
.z:
    xor esi, esi                     ; along x
.x:
    lea ecx, [r13 + rsi]
    lea r8d, [r14 + rdi]
    call slot_of_block
    xor ebx, ebx
    test rax, rax
    jz .store
    lea eax, [r14 + rdi]
    and eax, WMASK
    shl eax, WBITS
    lea ecx, [r13 + rsi]
    and ecx, WMASK
    or eax, ecx
    lea rdx, [world_blocks]
    mov ebx, WORLD_H
.y:
    lea ecx, [rbx - 1]
    shl ecx, WY_SHIFT
    or ecx, eax
    cmp byte [rdx + rcx], 0
    jne .store
    dec ebx
    jnz .y
.store:
    mov eax, edi
    imul eax, [iso_side]
    add eax, esi
    lea rcx, [iso_tops]
    mov [rcx + rax], bl
    cmp ebx, r15d
    cmova r15d, ebx
    inc esi
    cmp esi, [iso_side]
    jb .x
    inc edi
    cmp edi, [iso_side]
    jb .z
    mov eax, 1
    cmp r15d, eax
    cmovb r15d, eax
    mov [iso_top], r15d

    cvtsi2ss xmm0, dword [iso_x0]
    movss [iso_x0f], xmm0
    cvtsi2ss xmm1, dword [iso_x1]
    movss [iso_x1f], xmm1
    cvtsi2ss xmm2, dword [iso_z0]
    movss [iso_z0f], xmm2
    cvtsi2ss xmm3, dword [iso_z1]
    movss [iso_z1f], xmm3
    cvtsi2ss xmm4, r15d
    movss [iso_topf], xmm4

    ; scale: about 1600 pixels wide, 2 to 6 pixels a block
    movss xmm5, [f_fit]
    cvtsi2ss xmm0, dword [iso_side]
    divss xmm5, xmm0
    maxss xmm5, [f_two]
    minss xmm5, [f_six]
    movss [iso_ppb], xmm5

    ; u = r (z - x): left edge at (z0 - x1), width 2 r side
    movss xmm0, [iso_z0f]
    subss xmm0, [iso_x1f]
    mulss xmm0, [f_r]
    movss [iso_umin], xmm0
    cvtsi2ss xmm0, dword [iso_side]
    mulss xmm0, [f_wide]
    mulss xmm0, xmm5
    roundss xmm0, xmm0, 2
    cvtss2si eax, xmm0
    cmp eax, MAX_W
    jbe .width
    mov eax, MAX_W
.width:
    mov [iso_width], eax
    ; v = ux (x + z) + uy y
    movss xmm0, [iso_x1f]
    addss xmm0, [iso_z1f]
    mulss xmm0, [f_ux]
    movss xmm1, [iso_topf]
    mulss xmm1, [f_uy]
    addss xmm0, xmm1
    movss [iso_vmax], xmm0
    movss xmm1, [iso_x0f]
    addss xmm1, [iso_z0f]
    movaps xmm2, xmm1
    mulss xmm1, [f_ux]
    subss xmm0, xmm1
    mulss xmm0, xmm5
    roundss xmm0, xmm0, 2
    cvtss2si eax, xmm0
    cmp eax, MAX_H
    jbe .height
    mov eax, MAX_H
.height:
    mov [iso_height], eax
    ; w = dxz (x + z) - y / 2: just in front of the nearest corner
    mulss xmm2, [f_dxz]
    movss xmm0, [iso_topf]
    mulss xmm0, [f_half]
    subss xmm2, xmm0
    subss xmm2, [f_one]
    movss [iso_w0], xmm2
    PROC_END

; (xmm0, xmm1, xmm2) -> eax column, edx row of the last picture. leaf
iso_project:
    movaps xmm3, xmm2
    subss xmm3, xmm0
    mulss xmm3, [f_r]
    subss xmm3, [iso_umin]
    mulss xmm3, [iso_ppb]
    cvttss2si eax, xmm3
    addss xmm0, xmm2
    mulss xmm0, [f_ux]
    mulss xmm1, [f_uy]
    addss xmm0, xmm1
    movss xmm3, [iso_vmax]
    subss xmm3, xmm0
    mulss xmm3, [iso_ppb]
    cvttss2si edx, xmm3
    ret

; eax = the 16th of its block (0..15) that coordinate xmm0 lies in. leaf:
; xmm4 xmm5
iso_16th:
    movaps xmm5, xmm0
    roundss xmm4, xmm5, 1
    subss xmm5, xmm4
    mulss xmm5, [f_16]
    cvttss2si eax, xmm5
    cmp eax, 15
    jbe .done
    mov eax, 15
.done:
    ret

; ================================================================ one pixel
; eax = colour of pixel (ecx, edx). In the walk: ebx esi edi the cell
; (relative x, y, z), r12d the face entered (0 x, 1 y, 2 z), r13d the id,
; r14d the window cell, r15d the water in front (-1 none), xmm6 the distance
; into the cell, xmm7-9 to the next x, y, z plane.
; locals: 64 xmm save, 0 texel, 4 water flag
iso_pixel:
    PROC_BEGIN 96
    SAVE_XMM 4, 16
    ; the ray's origin: R u + U v + D w0
    cvtsi2ss xmm0, ecx
    addss xmm0, [f_half]
    divss xmm0, [iso_ppb]
    addss xmm0, [iso_umin]           ; u
    cvtsi2ss xmm1, edx
    addss xmm1, [f_half]
    divss xmm1, [iso_ppb]
    movss xmm2, [iso_vmax]
    subss xmm2, xmm1                 ; v
    movaps xmm3, xmm2
    mulss xmm3, [f_ux]
    movss xmm4, [iso_w0]
    mulss xmm4, [f_dxz]
    addss xmm3, xmm4
    mulss xmm0, [f_r]
    movaps xmm5, xmm3
    subss xmm5, xmm0
    movss [iso_ox], xmm5
    addss xmm3, xmm0
    movss [iso_oz], xmm3
    mulss xmm2, [f_uy]
    movss xmm4, [iso_w0]
    mulss xmm4, [f_half]
    subss xmm2, xmm4
    movss [iso_oy], xmm2

    mov r15d, -1
    ; where the ray enters the area: its low x, its top or its low z side
    movss xmm0, [iso_x0f]
    subss xmm0, [iso_ox]
    mulss xmm0, [f_dt]
    movss xmm1, [iso_oy]
    subss xmm1, [iso_topf]
    mulss xmm1, [f_two]
    movss xmm2, [iso_z0f]
    subss xmm2, [iso_oz]
    mulss xmm2, [f_dt]
    xor r12d, r12d
    movaps xmm6, xmm0
    comiss xmm1, xmm6
    jbe .not_top
    movaps xmm6, xmm1
    mov r12d, 1
.not_top:
    comiss xmm2, xmm6
    jbe .not_side
    movaps xmm6, xmm2
    mov r12d, 2
.not_side:
    ; and where it leaves
    movss xmm3, [iso_x1f]
    subss xmm3, [iso_ox]
    mulss xmm3, [f_dt]
    movss xmm4, [iso_oy]
    mulss xmm4, [f_two]
    movss xmm5, [iso_z1f]
    subss xmm5, [iso_oz]
    mulss xmm5, [f_dt]
    minss xmm3, xmm4
    minss xmm3, xmm5
    comiss xmm6, xmm3
    jae .miss

    ; the first cell
    movaps xmm0, xmm6
    addss xmm0, [f_nudge]
    movaps xmm1, xmm0
    mulss xmm1, [f_dxz]
    movaps xmm2, xmm1
    addss xmm1, [iso_ox]
    addss xmm2, [iso_oz]
    mulss xmm0, [f_half]
    movss xmm3, [iso_oy]
    subss xmm3, xmm0
%macro CELL 4                            ; register, coordinate, low, high
    roundss %2, %2, 1
    cvttss2si %1, %2
    mov eax, %3
    cmp %1, eax
    cmovl %1, eax
    mov eax, %4
    dec eax
    cmp %1, eax
    cmovg %1, eax
%endmacro
    CELL ebx, xmm1, [iso_x0], [iso_x1]
    CELL esi, xmm3, 0, [iso_top]
    CELL edi, xmm2, [iso_z0], [iso_z1]
    cvtsi2ss xmm7, ebx
    addss xmm7, [f_one]
    subss xmm7, [iso_ox]
    mulss xmm7, [f_dt]
    cvtsi2ss xmm0, esi
    movss xmm8, [iso_oy]
    subss xmm8, xmm0
    mulss xmm8, [f_two]
    cvtsi2ss xmm9, edi
    addss xmm9, [f_one]
    subss xmm9, [iso_oz]
    mulss xmm9, [f_dt]

.cell:
    mov eax, edi
    sub eax, [iso_z0]
    imul eax, [iso_side]
    add eax, ebx
    sub eax, [iso_x0]
    lea rcx, [iso_tops]
    movzx eax, byte [rcx + rax]
    cmp esi, eax
    jge .step                        ; open sky above the column
    mov eax, ebx
    add eax, [world_origin_x]
    and eax, WMASK
    mov ecx, edi
    add ecx, [world_origin_z]
    and ecx, WMASK
    shl ecx, WBITS
    or eax, ecx
    mov ecx, esi
    shl ecx, WY_SHIFT
    or eax, ecx
    mov r14d, eax
    lea rcx, [world_blocks]
    movzx r13d, byte [rcx + rax]
    test r13d, r13d
    jz .step
    lea rcx, [blk_shape]
    movzx eax, byte [rcx + r13]
    cmp eax, SH_CUBE
    je .cube
    cmp eax, SH_NONE
    je .step
    cmp eax, SH_LIQUID
    jne .shape
    lea rcx, [blk_flags]
    test dword [rcx + r13 * 4], BF_LAVA
    jnz .cube
    cmp r15d, -1
    jne .step                        ; only the first water surface shows
    mov dword LV(4), 1
    jmp .face
.cube:
    mov dword LV(4), 0
    ; ------------------------------------------ the texel met
.face:
    movaps xmm1, xmm6
    mulss xmm1, [f_dxz]
    movaps xmm2, xmm1
    addss xmm1, [iso_ox]             ; x of the point
    addss xmm2, [iso_oz]             ; z
    movaps xmm3, xmm6
    mulss xmm3, [f_half]
    movss xmm0, [iso_oy]
    subss xmm0, xmm3                 ; y
    cmp r12d, 1
    je .top_face
    call iso_16th
    mov r9d, 15
    sub r9d, eax                     ; row: 0 is the top of the block
    cmp r12d, 0
    jne .z_face
    movaps xmm0, xmm2
    call iso_16th
    mov r8d, eax                     ; column
    jmp .which
.z_face:
    movaps xmm0, xmm1
    call iso_16th
    mov r8d, 15                      ; seen mirrored
    sub r8d, eax
    jmp .which
.top_face:
    movaps xmm0, xmm1
    call iso_16th
    mov r8d, eax
    movaps xmm0, xmm2
    call iso_16th
    mov r9d, eax
.which:
    xor eax, eax                     ; the top tile
    cmp r12d, 1
    je .tile
    ; a side we see: -x (face number 4) or -z (2). The front is on -z unless a
    ; furnace's data turns it
    mov r10d, 2
    cmp r12d, 0
    jne .seen
    mov r10d, 4
.seen:
    mov r11d, 2
    cmp r13d, B_FURNACE
    je .turned
    cmp r13d, B_FURNACE_LIT
    jne .front
.turned:
    lea rcx, [world_data]
    movzx eax, byte [rcx + r14]
    and eax, 15
    lea ecx, [rax - 2]
    cmp ecx, 3
    ja .front
    mov r11d, eax
.front:
    mov eax, 2
    cmp r10d, r11d
    jne .tile
    mov eax, 3
.tile:
    lea rcx, [blk_tiles]
    lea rax, [rax + r13 * 4]
    movzx eax, byte [rcx + rax]
    cmp r13d, B_LEAVES
    jne .sample
    cmp dword [opt_fancy], 0
    jne .sample
    mov eax, T_LEAVES_FAST
.sample:
    shl eax, 4
    add eax, r9d
    shl eax, 4
    add eax, r8d
    lea rcx, [tiles]
    mov eax, [rcx + rax * 4]
    test eax, eax
    jnz .lit
    cmp dword LV(4), 0
    je .step                         ; see-through
    mov eax, WATER_PLAIN
.lit:
    mov LV(0), eax
    ; the light of the cell in front of the face
    mov ecx, ebx
    mov edx, esi
    mov r8d, edi
    cmp r12d, 1
    jne .not_above
    inc edx
    jmp .front_cell
.not_above:
    cmp r12d, 0
    jne .not_west
    dec ecx
    jmp .front_cell
.not_west:
    dec r8d
.front_cell:
    add ecx, [world_origin_x]
    add r8d, [world_origin_z]
    call light_at
    mov ecx, eax
    shr ecx, 4
    and eax, 15
    cmp eax, ecx
    cmovb eax, ecx
    lea rcx, [light_bright]
    mov eax, [rcx + rax * 4]
    mov ecx, 256                     ; face light, as the ray caster has it
    cmp r12d, 1
    je .shade
    mov ecx, 188
    cmp r12d, 0
    je .shade
    mov ecx, 222
.shade:
    imul eax, ecx
    shr eax, 8
    movd xmm0, dword LV(0)
    pmovzxbw xmm0, xmm0
    movd xmm1, eax
    pshuflw xmm1, xmm1, 0
    pmullw xmm0, xmm1
    psrlw xmm0, 8
    packuswb xmm0, xmm0
    movd eax, xmm0
    cmp dword LV(4), 0
    je .hit
    mov r15d, eax                    ; water: remember it and go on down
    jmp .step

    ; ------------------------------------------ plants, torches, doors...
.shape:
    lea rax, [iso_ray]
    mov ecx, [f_dxz]
    mov [rax + R_DX], ecx
    mov [rax + R_DZ], ecx
    mov ecx, [f_dy]
    mov [rax + R_DY], ecx
    mov ecx, ebx
    add ecx, [world_origin_x]
    mov [rax + R_CX], ecx
    mov [rax + R_CY], esi
    mov ecx, edi
    add ecx, [world_origin_z]
    mov [rax + R_CZ], ecx
    mov [rax + R_ID], r13d
    lea rcx, [world_data]
    movzx ecx, byte [rcx + r14]
    mov [rax + R_DATAV], ecx
    movss [rax + R_TIN], xmm6
    movaps xmm0, xmm7
    minss xmm0, xmm8
    minss xmm0, xmm9
    movss [rax + R_TOUT], xmm0
    mov [rax + R_FACE], r12d
    mov ecx, [iso_ox]                ; shape_trace starts its ray at the camera
    mov [cam_x], ecx
    mov ecx, [iso_oy]
    mov [cam_y], ecx
    mov ecx, [iso_oz]
    mov [cam_z], ecx
    mov ecx, [rax + R_CX]
    mov edx, esi
    mov r8d, [rax + R_CZ]
    call light_at
    mov [iso_ray + R_LIGHT], eax
    lea rcx, [iso_ray]
    call shape_trace
    cmp eax, 2
    je .cube
    cmp eax, 1
    jne .step
    mov eax, [iso_ray + R_HIT_COL]
    jmp .hit

    ; ------------------------------------------ the next cell
.step:
    comiss xmm7, xmm8
    ja .step_yz
    comiss xmm7, xmm9
    ja .step_z
    movaps xmm6, xmm7
    addss xmm7, [f_dt]
    xor r12d, r12d
    inc ebx
    cmp ebx, [iso_x1]
    jl .cell
    jmp .miss
.step_yz:
    comiss xmm8, xmm9
    ja .step_z
    movaps xmm6, xmm8
    addss xmm8, [f_two]
    mov r12d, 1
    dec esi
    jns .cell
    jmp .miss
.step_z:
    movaps xmm6, xmm9
    addss xmm9, [f_dt]
    mov r12d, 2
    inc edi
    cmp edi, [iso_z1]
    jl .cell
.miss:
    mov eax, r15d
    cmp eax, -1
    jne .done
    mov eax, BACKGROUND
    jmp .done
.hit:
    cmp r15d, -1
    je .done
    movd xmm0, eax
    pmovzxbw xmm0, xmm0
    movd xmm1, r15d
    pmovzxbw xmm1, xmm1
    pmullw xmm0, [w_through]
    pmullw xmm1, [w_water]
    paddw xmm0, xmm1
    psrlw xmm0, 8
    packuswb xmm0, xmm0
    movd eax, xmm0
.done:
    RESTORE_XMM 4, 16
    PROC_END

; ================================================================ the file
; write the picture to the open file rcx; eax = 1 if all of it went
iso_render:
    PROC_BEGIN 16
    mov r12, rcx
    ; the tracer borrows the camera, the daylight and the aim
    mov eax, [cam_x]
    mov [iso_keep], eax
    mov eax, [cam_y]
    mov [iso_keep + 4], eax
    mov eax, [cam_z]
    mov [iso_keep + 8], eax
    mov eax, [sky_darken]
    mov [iso_keep + 12], eax
    mov eax, [target_valid]
    mov [iso_keep + 16], eax
    mov dword [sky_darken], 0
    mov dword [target_valid], 0
    call iso_setup

    ; BITMAPFILEHEADER and BITMAPINFOHEADER, rows top down
    lea rdi, [iso_hdr]
    xor eax, eax
    mov ecx, 56 / 8
    rep stosq
    mov word [iso_hdr], 0x4D42       ; "BM"
    mov eax, [iso_width]
    imul eax, [iso_height]
    shl eax, 2
    mov [iso_hdr + 34], eax
    add eax, 54
    mov [iso_hdr + 2], eax
    mov dword [iso_hdr + 10], 54
    mov dword [iso_hdr + 14], 40
    mov eax, [iso_width]
    mov [iso_hdr + 18], eax
    mov eax, [iso_height]
    neg eax
    mov [iso_hdr + 22], eax
    mov word [iso_hdr + 26], 1
    mov word [iso_hdr + 28], 32
    mov dword [iso_hdr + 38], 2835
    mov dword [iso_hdr + 42], 2835
    mov r14d, 1                      ; still good
    mov rcx, r12
    lea rdx, [iso_hdr]
    mov r8d, 54
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    test eax, eax
    jz .failed

    xor r13d, r13d                   ; row
.row:
    xor ebx, ebx                     ; column
.pixel:
    mov ecx, ebx
    mov edx, r13d
    call iso_pixel
    lea rcx, [iso_row]
    mov [rcx + rbx * 4], eax
    inc ebx
    cmp ebx, [iso_width]
    jb .pixel
    mov rcx, r12
    lea rdx, [iso_row]
    mov r8d, [iso_width]
    shl r8d, 2
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    test eax, eax
    jz .failed
    inc r13d
    cmp r13d, [iso_height]
    jb .row
    jmp .restore
.failed:
    xor r14d, r14d
.restore:
    mov eax, [iso_keep]
    mov [cam_x], eax
    mov eax, [iso_keep + 4]
    mov [cam_y], eax
    mov eax, [iso_keep + 8]
    mov [cam_z], eax
    mov eax, [iso_keep + 12]
    mov [sky_darken], eax
    mov eax, [iso_keep + 16]
    mov [target_valid], eax
    mov eax, r14d
    PROC_END

; F7: write the next numbered picture and say so. eax = 1 on success
iso_screenshot:
    PROC_BEGIN 16
    lea rsi, [iso_path]
    cmp byte [iso_folder], 0
    je .beside
    mov rcx, rsi
    lea rdx, [iso_folder]
    call str_copy
    jmp .folder
.beside:
    xor ecx, ecx
    mov rdx, rsi
    mov r8d, 260
    call GetModuleFileNameA
    mov rdi, rsi                     ; after the last backslash
.scan:
    mov al, [rsi]
    test al, al
    jz .cut
    inc rsi
    cmp al, 0x5C
    jne .scan
    mov rdi, rsi
    jmp .scan
.cut:
    mov rcx, rdi
    lea rdx, [s_folder]
    call str_copy
.folder:
    mov r15, rax                     ; the end of the folder
    lea rcx, [iso_path]
    xor edx, edx
    call CreateDirectoryA            ; it may be there already
    mov rcx, r15
    lea rdx, [s_name]
    call str_copy
    mov r12d, 1                      ; the number to try
.number:
    mov eax, r12d
    mov ecx, 10
    mov ebx, 3
.digit:
    xor edx, edx
    div ecx
    add dl, '0'
    mov [r15 + NAME_DIGITS + rbx], dl
    dec ebx
    jns .digit
    lea rcx, [iso_path]
    mov edx, GENERIC_WRITE
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp + 32], CREATE_NEW ; never over an older picture
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    jne .opened
    call GetLastError
    cmp eax, ERROR_FILE_EXISTS
    je .taken
    cmp eax, ERROR_ALREADY_EXISTS
    jne .failed
.taken:
    inc r12d
    cmp r12d, 10000
    jb .number
    jmp .failed
.opened:
    mov r13, rax
    mov rcx, rax
    call iso_render
    mov r14d, eax
    mov rcx, r13
    call CloseHandle
    test r14d, r14d
    jnz .saved
    lea rcx, [iso_path]
    call DeleteFileA
    jmp .failed
.saved:
    lea rcx, [iso_msg]
    lea rdx, [s_saved]
    call str_copy
    mov rcx, rax
    lea rdx, [r15 + 1]               ; the file name
    call str_copy
    lea rcx, [iso_msg]
    call show_message
    mov eax, 1
    jmp .done
.failed:
    lea rcx, [s_failed]
    call show_message
    xor eax, eax
.done:
    PROC_END
