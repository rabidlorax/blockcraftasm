; Blockcraft ASM - the shapes of held things, for the first-person hand
; (view.asm) and for players and mobs in third person (entrender.asm):
; affine matrices with the meaning of glTranslate / glRotate / glScale, the
; display transforms of 1.12's item models, a textured box and a 16 x 16
; picture extruded one texel thick, each drawn with a depth test. The numbers
; are those of the Blockcraft web game (1.12 ItemRenderer, LayerHeldItem).
; Interface and record layout: render/held.inc.
%include "common.inc"
%include "art/models.inc"
%include "render/held.inc"

global hm_identity, hm_translate, hm_rot_x, hm_rot_y, hm_rot_z, hm_scale
global hm_mul, hm_point
global held_kind, held_display, held_set_block, held_set_item
global held_normal, held_shade, held_draw_box, held_draw_sprite

section .rdata align=16
hl_abs4:      dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
hl_eps4:      dd 1.0e-8, 1.0e-8, 1.0e-8, 1.0e-8
hl_one4:      dd 1.0, 1.0, 1.0, 1.0
hl_sign4:     dd 0x80000000, 0x80000000, 0x80000000, 0x80000000
hl_xyz4:      dd 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0
hl_yup:       dd 1.0, -1.0, 1.0, 1.0
hl_centre:    dd 319.5, 179.5, 0.0, 0.0
hl_max4:      dd 1.0e5, 1.0e5, 1.0e5, 1.0e5
hl_minus4:    dd -1.0e5, -1.0e5, -1.0e5, -1.0e5

; translation (pixels), rotation x y z (degrees), scale: DT_* order
align 4
hl_display:
    dd 1.13, 3.2, 1.13,    0.0, -90.0, 25.0,    0.68
    dd 0.0, 0.0, 0.0,      0.0, 45.0, 0.0,      0.4
    dd 0.0, 0.0, 0.0,      0.0, 315.0, 0.0,     0.4
    dd 0.0, 4.0, 0.5,      0.0, -90.0, 55.0,    0.85
    dd 0.0, 3.0, 1.0,      0.0, 0.0, 0.0,       0.55
    dd 0.0, 2.5, 0.0,      75.0, 45.0, 0.0,     0.375
    dd 0.0, 2.5, 0.0,      75.0, 315.0, 0.0,    0.375
    dd -1.0, -2.0, 2.5,    -80.0, 260.0, -40.0, 0.9
%define DT_SIZE 28

hl_f1:        dd 1.0
hl_deg:       dd 0.0174532925
hl_cx:        dd 319.5
hl_cy:        dd 179.5
hl_near:      dd 0.05
hl_huge:      dd 1.0e30
hl_16:        dd 16.0
hl_1_16:      dd 0.0625
hl_nhalf:     dd -0.5
hl_04:        dd 0.4
hl_06:        dd 0.6
hl_tiny:      dd 1.0e-12

; per face: normal axis, negative (MF_* order; MF_RIGHT is -x)
hl_axis:      db 2, 0,  2, 1,  0, 1,  0, 0,  1, 0,  1, 1
; per face: across (axis offset, flip), down (axis offset, flip)
hl_uv:        db 0, 0, 4, 1              ; front
              db 0, 1, 4, 1              ; back
              db 8, 0, 4, 1              ; right
              db 8, 1, 4, 1              ; left
              db 0, 0, 8, 0              ; top
              db 0, 0, 8, 0              ; bottom
; the face entered / left on axis a going (up, down)
hl_face_in:   db MF_RIGHT, MF_LEFT, MF_BOTTOM, MF_TOP, MF_BACK, MF_FRONT
hl_face_out:  db MF_LEFT, MF_RIGHT, MF_TOP, MF_BOTTOM, MF_FRONT, MF_BACK
; blk_tiles column (top, bottom, side, front) of each face. +z is south, as in
; the block models: a furnace's front faces north, a chest's south
hl_tile_std:   db 2, 3, 2, 2, 0, 1
hl_tile_chest: db 3, 2, 2, 2, 0, 1
hl_tile_bench: db 2, 3, 3, 2, 0, 1

section .bss
alignb 16
hl_du:        resd 4                     ; box-space ray per pixel across
hl_dv:        resd 4                     ; and down
hl_base:      resd 4                     ; ray of pixel (0, 0)
hl_lo:        resd 4                     ; eye to the low and high slabs
hl_hi:        resd 4
hl_invs:      resd 4                     ; 1 / size
hl_n:         resd 4                     ; hit point 0..1
hl_dl:        resd 4                     ; ray of the pixel
hl_min:       resd 4                     ; screen rectangle of the box
hl_max:       resd 4
hl_face:      resb 6 * HF_SIZE
hl_add:       resq 6
hl_depth:     resq 1
hl_x0:        resd 1
hl_y0:        resd 1
hl_x1:        resd 1
hl_y1:        resd 1
hl_flags:     resd 1
hl_count:     resd 1

section .text

; ================================================================ matrices
; rcx = identity. leaf
hm_identity:
    xorps xmm0, xmm0
    movups [rcx], xmm0
    movups [rcx + 16], xmm0
    movups [rcx + 32], xmm0
    movups [rcx + 48], xmm0
    mov eax, 0x3F800000
    mov [rcx], eax
    mov [rcx + 20], eax
    mov [rcx + 40], eax
    mov [rcx + 60], eax
    ret

; rcx = m * translate(xmm1, xmm2, xmm3). leaf: xmm0-xmm4
hm_translate:
    shufps xmm1, xmm1, 0
    shufps xmm2, xmm2, 0
    shufps xmm3, xmm3, 0
    movups xmm0, [rcx]
    mulps xmm0, xmm1
    movups xmm4, [rcx + 16]
    mulps xmm4, xmm2
    addps xmm0, xmm4
    movups xmm4, [rcx + 32]
    mulps xmm4, xmm3
    addps xmm0, xmm4
    movups xmm4, [rcx + 48]
    addps xmm0, xmm4
    movups [rcx + 48], xmm0
    ret

; rcx = m * scale(xmm1, xmm2, xmm3). leaf
hm_scale:
    shufps xmm1, xmm1, 0
    shufps xmm2, xmm2, 0
    shufps xmm3, xmm3, 0
    movups xmm0, [rcx]
    mulps xmm0, xmm1
    movups [rcx], xmm0
    movups xmm0, [rcx + 16]
    mulps xmm0, xmm2
    movups [rcx + 16], xmm0
    movups xmm0, [rcx + 32]
    mulps xmm0, xmm3
    movups [rcx + 32], xmm0
    ret

; rcx = m turned by xmm1 degrees: the columns at edx and r8d (leaf but for
; math_sincos, which keeps rcx rdx r8)
hm_turn:
    sub rsp, 40
    movaps xmm0, xmm1
    mulss xmm0, [hl_deg]
    call math_sincos                 ; xmm0 sin, xmm1 cos
    shufps xmm0, xmm0, 0
    shufps xmm1, xmm1, 0
    movups xmm2, [rcx + rdx]         ; a
    movups xmm3, [rcx + r8]          ; b
    movaps xmm4, xmm2
    mulps xmm4, xmm1
    movaps xmm5, xmm3
    mulps xmm5, xmm0
    addps xmm4, xmm5                 ; a cos + b sin
    mulps xmm3, xmm1
    mulps xmm2, xmm0
    subps xmm3, xmm2                 ; b cos - a sin
    movups [rcx + rdx], xmm4
    movups [rcx + r8], xmm3
    add rsp, 40
    ret

; glRotate about x, y, z: rcx = m, xmm1 = degrees
hm_rot_x:
    mov edx, 16
    mov r8d, 32
    jmp hm_turn
hm_rot_y:
    mov edx, 32
    xor r8d, r8d
    jmp hm_turn
hm_rot_z:
    xor edx, edx
    mov r8d, 16
    jmp hm_turn

; rcx = rdx * r8 (rcx may be either of them). leaf: rax xmm0-xmm5
hm_mul:
    sub rsp, 72
    xor eax, eax
.column:
    movups xmm0, [r8 + rax]
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0x00
    movups xmm2, [rdx]
    mulps xmm1, xmm2
    movaps xmm3, xmm0
    shufps xmm3, xmm3, 0x55
    movups xmm2, [rdx + 16]
    mulps xmm3, xmm2
    addps xmm1, xmm3
    movaps xmm3, xmm0
    shufps xmm3, xmm3, 0xAA
    movups xmm2, [rdx + 32]
    mulps xmm3, xmm2
    addps xmm1, xmm3
    shufps xmm0, xmm0, 0xFF
    movups xmm2, [rdx + 48]
    mulps xmm0, xmm2
    addps xmm1, xmm0
    movups [rsp + rax], xmm1
    add eax, 16
    cmp eax, 64
    jb .column
%assign k 0
%rep 4
    movups xmm0, [rsp + k * 16]
    movups [rcx + k * 16], xmm0
%assign k k + 1
%endrep
    add rsp, 72
    ret

; r8 (4 floats) = the point rdx (3 floats) taken through m = rcx. leaf
hm_point:
    movss xmm0, [rdx]
    shufps xmm0, xmm0, 0
    movups xmm1, [rcx]
    mulps xmm0, xmm1
    movss xmm2, [rdx + 4]
    shufps xmm2, xmm2, 0
    movups xmm1, [rcx + 16]
    mulps xmm2, xmm1
    addps xmm0, xmm2
    movss xmm2, [rdx + 8]
    shufps xmm2, xmm2, 0
    movups xmm1, [rcx + 32]
    mulps xmm2, xmm1
    addps xmm0, xmm2
    movups xmm1, [rcx + 48]
    addps xmm0, xmm1
    movups [r8], xmm0
    ret

; xmm0 = xmm0 x xmm1. leaf: xmm2 xmm3
%macro CROSS 0
    movaps xmm2, xmm0
    shufps xmm2, xmm2, 0xC9
    movaps xmm3, xmm1
    shufps xmm3, xmm3, 0xC9
    mulps xmm0, xmm3
    mulps xmm2, xmm1
    subps xmm0, xmm2
    shufps xmm0, xmm0, 0xC9
%endmacro

; r8 = the unit outward normal, in drawing space, of face edx (MF_*) of a box
; taken through m = rcx. leaf: rax r9-r11 xmm0-xmm3
held_normal:
    lea rax, [hl_axis]
    movzx r9d, byte [rax + rdx * 2]  ; axis
    movzx r10d, byte [rax + rdx * 2 + 1]
    mov eax, r9d
    inc eax
    cmp eax, 3
    jb .first
    sub eax, 3
.first:
    mov r11d, eax
    shl r11d, 4
    movups xmm0, [rcx + r11]
    inc eax
    cmp eax, 3
    jb .second
    sub eax, 3
.second:
    shl eax, 4
    movups xmm1, [rcx + rax]
    CROSS
    shl r9d, 4
    movups xmm1, [rcx + r9]
    dpps xmm1, xmm0, 0x71            ; the sign of the determinant
    movd eax, xmm1
    shr eax, 31
    xor eax, r10d
    jz .signed
    xorps xmm0, [hl_sign4]
.signed:
    movaps xmm1, xmm0
    dpps xmm1, xmm1, 0x7F
    sqrtps xmm1, xmm1
    divps xmm0, xmm1
    andps xmm0, [hl_xyz4]
    movups [r8], xmm0
    ret

; xmm0 = item lighting of the unit normal rcx with the light directions rdx
; and r8: min(1, 0.4 + 0.6 (max(0, n.l0) + max(0, n.l1))). leaf
held_shade:
    movups xmm0, [rcx]
    movups xmm1, [rdx]
    movups xmm2, [r8]
    movaps xmm3, xmm0
    dpps xmm0, xmm1, 0x71
    dpps xmm3, xmm2, 0x71
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    maxss xmm3, xmm1
    addss xmm0, xmm3
    mulss xmm0, [hl_06]
    addss xmm0, [hl_04]
    minss xmm0, [hl_f1]
    ret

; ================================================================ what is held
; eax = HK_* of item or block id ecx (0 for nothing and unknown ids). leaf
held_kind:
    xor eax, eax
    test ecx, ecx
    jz .done
    cmp ecx, I_LAST
    ja .done
    cmp ecx, I_FIRST
    jae .item
    cmp ecx, NUM_BLOCKS
    jae .done
    lea rdx, [blk_shape]
    movzx edx, byte [rdx + rcx]
    mov eax, HK_BLOCK
    cmp edx, SH_CUBE
    je .done
    cmp edx, SH_SLAB
    je .done
    cmp edx, SH_FARMLAND
    je .done
    mov eax, HK_FLAT
    ret
.item:
    mov eax, HK_BOW
    cmp ecx, I_BOW
    je .done
    mov eax, HK_TOOL
    cmp ecx, I_STICK
    je .done
    mov edx, ecx
    ITM_ROW r8, rdx
    cmp byte [r8 + IR_TOOL], TOOL_NONE
    jne .done
    mov eax, HK_FLAT
.done:
    ret

; rcx = m * display transform edx (DT_*) * translate(-.5, -.5, -.5): after
; it the item model is the unit cube 0..1
held_display:
    PROC_BEGIN
    mov rbx, rcx
    imul eax, edx, DT_SIZE
    lea rsi, [hl_display]
    add rsi, rax
    mov rcx, rbx
    movss xmm1, [rsi]
    mulss xmm1, [hl_1_16]
    movss xmm2, [rsi + 4]
    mulss xmm2, [hl_1_16]
    movss xmm3, [rsi + 8]
    mulss xmm3, [hl_1_16]
    call hm_translate
    mov rcx, rbx
    movss xmm1, [rsi + 12]
    call hm_rot_x
    mov rcx, rbx
    movss xmm1, [rsi + 16]
    call hm_rot_y
    mov rcx, rbx
    movss xmm1, [rsi + 20]
    call hm_rot_z
    mov rcx, rbx
    movss xmm1, [rsi + 24]
    movss xmm2, xmm1
    movss xmm3, xmm1
    call hm_scale
    mov rcx, rbx
    movss xmm1, [hl_nhalf]
    movss xmm2, xmm1
    movss xmm3, xmm1
    call hm_translate
    PROC_END

; the faces and bounds of block edx's model into draw record rcx: a cube, a
; slab (lower half of the sides) or farmland (15/16 high)
held_set_block:
    PROC_BEGIN
    mov rdi, rcx
    mov ebx, edx
    lea rsi, [hl_tile_std]
    cmp ebx, B_CHEST
    jne .not_chest
    lea rsi, [hl_tile_chest]
.not_chest:
    cmp ebx, B_WORKBENCH
    jne .not_bench
    lea rsi, [hl_tile_bench]
.not_bench:
    xor r12d, r12d                   ; first row of the side faces
    mov r13d, 16                     ; and their height
    mov r14d, __float32__(1.0)
    lea rax, [blk_shape]
    cmp byte [rax + rbx], SH_SLAB
    jne .not_slab
    mov r12d, 8
    mov r13d, 8
    mov r14d, __float32__(0.5)
.not_slab:
    cmp byte [rax + rbx], SH_FARMLAND
    jne .shaped
    mov r12d, 1
    mov r13d, 15
    mov r14d, __float32__(0.9375)
.shaped:
    xor ecx, ecx
.face:
    movzx eax, byte [rsi + rcx]
    lea eax, [rax + rbx * 4]
    lea rdx, [blk_tiles]
    movzx eax, byte [rdx + rax]
    shl eax, 10
    lea rdx, [tiles]
    add rdx, rax
    mov r8d, 16
    cmp ecx, MF_TOP
    jae .full
    mov eax, r12d
    shl eax, 6
    add rdx, rax
    mov r8d, r13d
.full:
    mov eax, ecx
    shl eax, 5
    mov [rdi + rax + HD_FACE + HF_PTR], rdx
    mov dword [rdi + rax + HD_FACE + HF_W], 16
    mov [rdi + rax + HD_FACE + HF_H], r8d
    mov dword [rdi + rax + HD_FACE + HF_STRIDE], 16
    inc ecx
    cmp ecx, 6
    jb .face
    xor eax, eax
    mov [rdi + HD_LO], eax
    mov [rdi + HD_LO + 4], eax
    mov [rdi + HD_LO + 8], eax
    mov eax, __float32__(1.0)
    mov [rdi + HD_HI], eax
    mov [rdi + HD_HI + 4], r14d
    mov [rdi + HD_HI + 8], eax
    PROC_END

; the picture and bounds of item or flat block edx into draw record rcx: the
; unit square, one texel thick in the middle of the cube. leaf
held_set_item:
    cmp edx, I_FIRST
    jb .block
    mov eax, edx
    sub eax, I_FIRST
    shl eax, 10
    lea r8, [item_tiles]
    jmp .have
.block:
    mov eax, edx
    lea r8, [blk_tiles]
    movzx eax, byte [r8 + rax * 4 + 2]
    shl eax, 10
    lea r8, [tiles]
.have:
    add r8, rax
    mov [rcx + HD_FACE + HF_PTR], r8
    xor eax, eax
    mov [rcx + HD_LO], eax
    mov [rcx + HD_LO + 4], eax
    mov dword [rcx + HD_LO + 8], __float32__(0.46875)
    mov eax, __float32__(1.0)
    mov [rcx + HD_HI], eax
    mov [rcx + HD_HI + 4], eax
    mov dword [rcx + HD_HI + 8], __float32__(0.53125)
    ret

; ================================================================ drawing
; xmm1 = the view depth of the point %1
%macro HL_DEPTH 1
    movaps xmm1, %1
    shufps xmm1, xmm1, 0xAA
    xorps xmm1, [hl_sign4]
%endmacro

; corner edi (xmm5, depth xmm4, behind) to its neighbour along axis %1: plot
; the point where the edge between them meets the near plane
%macro HL_EDGE 1
    mov edx, edi
    xor edx, 1 << %1
    shl edx, 4
    movups xmm0, LV(64 + rdx)
    HL_DEPTH xmm0
    comiss xmm1, [hl_near]
    jb %%none
    movss xmm2, [hl_near]
    subss xmm2, xmm4
    subss xmm1, xmm4
    divss xmm2, xmm1                 ; how far along the edge
    shufps xmm2, xmm2, 0
    subps xmm0, xmm5
    mulps xmm0, xmm2
    addps xmm0, xmm5
    call hl_plot
%%none:
%endmacro

; add axis %1 of corner ecx to the point in xmm0
%macro HL_CORNER 1
    movss xmm1, [rbx + HD_LO + %1 * 4]
    bt ecx, %1
    jnc %%low
    movss xmm1, [rbx + HD_HI + %1 * 4]
%%low:
    shufps xmm1, xmm1, 0
    movups xmm2, [rbx + %1 * 16]
    mulps xmm1, xmm2
    addps xmm0, xmm1
%endmacro

; from the draw record rbx: copy the faces, set the box-space ray of every
; pixel and the screen rectangle hl_x0..y1; eax = 0: nothing on screen
held_prepare:
    PROC_BEGIN 192                   ; 0 16 32 rows of the inverse, 64..191
    lea rsi, [rbx + HD_FACE]         ; the corners
    lea rdi, [hl_face]
    mov ecx, 6 * HF_SIZE
    rep movsb
    lea rsi, [rbx + HD_ADD]
    lea rdi, [hl_add]
    mov ecx, 48
    rep movsb
    mov rax, [rbx + HD_DEPTH]
    mov [hl_depth], rax
    mov eax, [rbx + HD_FLAGS]
    mov [hl_flags], eax

    movups xmm0, [rbx + 16]
    movups xmm1, [rbx + 32]
    CROSS
    movups LV(0), xmm0
    movups xmm0, [rbx + 32]
    movups xmm1, [rbx]
    CROSS
    movups LV(16), xmm0
    movups xmm0, [rbx]
    movups xmm1, [rbx + 16]
    CROSS
    movups LV(32), xmm0
    movups xmm4, [rbx]
    movups xmm0, LV(0)
    dpps xmm4, xmm0, 0x7F            ; the determinant in every lane
    movaps xmm0, xmm4
    andps xmm0, [hl_abs4]
    comiss xmm0, [hl_tiny]
    jbe .none
%assign i 0
%rep 3
    movups xmm0, LV(i * 16)
    divps xmm0, xmm4                 ; row i of the inverse
    movups xmm1, xmm0
    mulss xmm1, [rbx + HD_PIX]
    movss [hl_du + i * 4], xmm1
    movaps xmm2, xmm0
    shufps xmm2, xmm2, 0x55
    mulss xmm2, [rbx + HD_PIX]
    xorps xmm2, [hl_sign4]
    movss [hl_dv + i * 4], xmm2
    ; ray of pixel (0, 0): -319.5 du - 179.5 dv - row.z
    mulss xmm1, [hl_cx]
    mulss xmm2, [hl_cy]
    addss xmm1, xmm2
    xorps xmm1, [hl_sign4]
    movaps xmm2, xmm0
    shufps xmm2, xmm2, 0xAA
    subss xmm1, xmm2
    movss [hl_base + i * 4], xmm1
    ; slabs: lo + row . origin
    movups xmm3, [rbx + 48]
    dpps xmm0, xmm3, 0x71
    movss xmm1, [rbx + HD_LO + i * 4]
    addss xmm1, xmm0
    movss [hl_lo + i * 4], xmm1
    movss xmm2, [rbx + HD_HI + i * 4]
    addss xmm2, xmm0
    movss [hl_hi + i * 4], xmm2
    subss xmm2, xmm1
    movss xmm1, [hl_f1]
    divss xmm1, xmm2
    movss [hl_invs + i * 4], xmm1
%assign i i + 1
%endrep
    xor eax, eax
    mov [hl_du + 12], eax
    mov [hl_dv + 12], eax
    mov dword [hl_base + 12], __float32__(1.0)
    mov eax, [hl_near]
    mov [hl_lo + 12], eax
    mov eax, [hl_huge]
    mov [hl_hi + 12], eax
    mov dword [hl_invs + 12], __float32__(1.0)

    ; the screen rectangle of the box: its corners, and where its edges
    ; cross the near plane
    xor ecx, ecx
.corner:
    movups xmm0, [rbx + 48]
    HL_CORNER 0
    HL_CORNER 1
    HL_CORNER 2
    mov edx, ecx
    shl edx, 4
    movups LV(64 + rdx), xmm0
    inc ecx
    cmp ecx, 8
    jb .corner
    movaps xmm0, [hl_max4]
    movaps [hl_min], xmm0
    movaps xmm0, [hl_minus4]
    movaps [hl_max], xmm0
    xor edi, edi                     ; corner
.each:
    mov edx, edi
    shl edx, 4
    movups xmm5, LV(64 + rdx)
    HL_DEPTH xmm5
    comiss xmm1, [hl_near]
    jb .behind
    movaps xmm0, xmm5
    call hl_plot
    jmp .next_corner
.behind:
    ; towards each neighbour in front, as far as the near plane
    movss xmm4, xmm1                 ; this corner's depth
%assign k 0
%rep 3
    HL_EDGE k
%assign k k + 1
%endrep
.next_corner:
    inc edi
    cmp edi, 8
    jb .each
    movaps xmm0, [hl_min]
    movaps xmm1, [hl_max]
    comiss xmm0, xmm1
    ja .none                         ; all of it behind the eye
    roundps xmm0, xmm0, 1
    roundps xmm1, xmm1, 2
    cvtps2dq xmm0, xmm0
    cvtps2dq xmm1, xmm1
    movd eax, xmm0
    pshufd xmm0, xmm0, 0x55
    movd edx, xmm0
    xor ecx, ecx
    test eax, eax
    cmovs eax, ecx
    test edx, edx
    cmovs edx, ecx
    mov [hl_x0], eax
    mov [hl_y0], edx
    movd eax, xmm1
    pshufd xmm1, xmm1, 0x55
    movd edx, xmm1
    mov ecx, SCR_W - 1
    cmp eax, ecx
    cmovg eax, ecx
    mov ecx, SCR_H - 1
    cmp edx, ecx
    cmovg edx, ecx
    mov [hl_x1], eax
    mov [hl_y1], edx
    cmp [hl_x0], eax
    jg .none
    cmp [hl_y0], edx
    jg .none
    mov eax, 1
    jmp .done
.none:
    xor eax, eax
.done:
    PROC_END

; widen hl_min / hl_max by the screen place of the view point xmm0 (not
; behind the near plane), rbx = the record. leaf: xmm0-xmm2
hl_plot:
    HL_DEPTH xmm0
    mulss xmm1, [rbx + HD_PIX]
    shufps xmm1, xmm1, 0
    divps xmm0, xmm1
    mulps xmm0, [hl_yup]             ; screen y runs down
    addps xmm0, [hl_centre]
    maxps xmm0, [hl_minus4]          ; stay small enough to convert
    minps xmm0, [hl_max4]
    movaps xmm2, [hl_min]
    minps xmm2, xmm0
    movaps [hl_min], xmm2
    movaps xmm2, [hl_max]
    maxps xmm2, xmm0
    movaps [hl_max], xmm2
    ret

; set up the ray of pixel (r12d = x0, r14d = y): xmm7 = ray
%macro HL_LOOP_SETUP 0
    movaps xmm8, [hl_du]
    movaps xmm13, [hl_dv]
    movaps xmm9, [hl_lo]
    movaps xmm10, [hl_hi]
    movaps xmm12, [hl_invs]
    mov r13d, [hl_x1]
    mov r15d, [hl_y1]
    mov r14d, [hl_y0]
%endmacro
%macro HL_ROW_SETUP 0
    cvtsi2ss xmm7, r14d
    shufps xmm7, xmm7, 0
    mulps xmm7, xmm13
    addps xmm7, [hl_base]
    cvtsi2ss xmm0, dword [hl_x0]
    shufps xmm0, xmm0, 0
    mulps xmm0, xmm8
    addps xmm7, xmm0
    imul eax, r14d, SCR_W * 4
    mov rsi, [hl_depth]
    add rsi, rax
    lea rdi, [framebuf]
    add rdi, rax
    mov r12d, [hl_x0]
%endmacro

; slabs of the ray xmm7: xmm6 = t in (all lanes), xmm14 = t out, xmm3 = entry
; per axis, xmm2 = exit per axis; jumps to %1 on a miss
%macro HL_SLABS 1
    movaps xmm0, xmm7                ; no component may be zero
    andps xmm0, [hl_abs4]
    cmpltps xmm0, [hl_eps4]
    movaps xmm1, xmm0
    andps xmm0, [hl_eps4]
    andnps xmm1, xmm7
    orps xmm1, xmm0
    movaps [hl_dl], xmm1
    movaps xmm0, [hl_one4]
    divps xmm0, xmm1
    movaps xmm2, xmm9
    mulps xmm2, xmm0
    mulps xmm0, xmm10
    movaps xmm3, xmm2
    minps xmm3, xmm0
    maxps xmm2, xmm0
    movaps xmm6, xmm3
    shufps xmm6, xmm6, 0x4E
    maxps xmm6, xmm3
    movaps xmm0, xmm6
    shufps xmm0, xmm0, 0xB1
    maxps xmm6, xmm0
    movaps xmm14, xmm2
    shufps xmm14, xmm14, 0x4E
    minps xmm14, xmm2
    movaps xmm0, xmm14
    shufps xmm0, xmm0, 0xB1
    minps xmm14, xmm0
    comiss xmm6, xmm14
    ja %1
    comiss xmm6, [rsi + r12 * 4]
    jae %1
%endmacro

; eax = the face of the axis where %1 == %2, table %3, jumps to %4 if the
; axis is the near plane
%macro HL_FACE_OF 4
    movaps xmm0, %1
    cmpeqps xmm0, %2
    movmskps eax, xmm0
    bsf eax, eax
    cmp eax, 3
    jae %4
    movaps xmm0, [hl_dl]
    movmskps edx, xmm0
    bt edx, eax
    adc eax, eax                     ; axis * 2 + going down
    lea rdx, [%3]
    movzx eax, byte [rdx + rax]
%endmacro

; hl_n = (hit point at t = xmm4, all lanes) / size, 0..1
%macro HL_POINT 0
    movaps xmm0, [hl_dl]
    mulps xmm0, xmm4
    subps xmm0, xmm9
    mulps xmm0, xmm12
    movaps [hl_n], xmm0
%endmacro

; eax = face -> eax = its texel at hl_n (0 = see through). leaf: ecx edx
; r8-r11 xmm0 xmm1
hl_fetch:
    mov r8d, eax
    shl r8d, 5
    lea r9, [hl_face]
    add r8, r9
    lea r9, [hl_uv]
    lea r9, [r9 + rax * 4]
    movzx eax, byte [r9]             ; across
    lea rdx, [hl_n]
    movss xmm0, [rdx + rax]
    cmp byte [r9 + 1], 0
    je .u
    movss xmm0, [hl_f1]
    subss xmm0, [rdx + rax]
.u:
    cvtsi2ss xmm1, dword [r8 + HF_W]
    mulss xmm0, xmm1
    cvttss2si ecx, xmm0
    xor r10d, r10d
    test ecx, ecx
    cmovs ecx, r10d
    mov r11d, [r8 + HF_W]
    dec r11d
    cmp ecx, r11d
    cmovg ecx, r11d
    movzx eax, byte [r9 + 2]         ; down
    movss xmm0, [rdx + rax]
    cmp byte [r9 + 3], 0
    je .v
    movss xmm0, [hl_f1]
    subss xmm0, [rdx + rax]
.v:
    cvtsi2ss xmm1, dword [r8 + HF_H]
    mulss xmm0, xmm1
    cvttss2si eax, xmm0
    test eax, eax
    cmovs eax, r10d
    mov r11d, [r8 + HF_H]
    dec r11d
    cmp eax, r11d
    cmovg eax, r11d
    imul eax, [r8 + HF_STRIDE]
    add eax, ecx
    mov rdx, [r8 + HF_PTR]
    mov eax, [rdx + rax * 4]
    and eax, 0x00FFFFFF
    ret

; write texel eax of face ecx at depth xmm4 to pixel (r12d, r14d)
%macro HL_PUT 0
    movd xmm0, eax
    pmovzxbw xmm0, xmm0
    mov edx, ecx
    shl ecx, 5
    lea r8, [hl_face]
    movq xmm1, [r8 + rcx + HF_MUL]
    pmullw xmm0, xmm1
    lea r8, [hl_add]
    movq xmm1, [r8 + rdx * 8]
    paddusw xmm0, xmm1
    psrlw xmm0, 8
    packuswb xmm0, xmm0
    movd [rdi + r12 * 4], xmm0
    movss [rsi + r12 * 4], xmm4
    inc dword [hl_count]
    test dword [hl_flags], HD_ZBUF_TOO
    jz %%no_z
    imul eax, r14d, SCR_W
    add eax, r12d
    lea rdx, [zbuf]
    movss [rdx + rax * 4], xmm4
%%no_z:
%endmacro

; draw the textured box of record rcx; eax = pixels written
held_draw_box:
    PROC_BEGIN 160
    SAVE_XMM 10, 0
    mov rbx, rcx
    mov dword [hl_count], 0
    call held_prepare
    test eax, eax
    jz .out
    HL_LOOP_SETUP
.row:
    cmp r14d, r15d
    jg .out
    HL_ROW_SETUP
.pixel:
    HL_SLABS .next
    movaps xmm4, xmm6
    HL_FACE_OF xmm3, xmm6, hl_face_in, .far
    mov ebx, eax
    HL_POINT
    mov eax, ebx
    call hl_fetch
    test eax, eax
    jnz .hit
.far:                                    ; through a hole to the far side
    comiss xmm14, [rsi + r12 * 4]
    jae .next
    movaps xmm4, xmm14
    HL_FACE_OF xmm2, xmm14, hl_face_out, .next
    mov ebx, eax
    HL_POINT
    mov eax, ebx
    call hl_fetch
    test eax, eax
    jz .next
.hit:
    mov ecx, ebx
    HL_PUT
.next:
    addps xmm7, xmm8
    inc r12d
    cmp r12d, r13d
    jle .pixel
    inc r14d
    jmp .row
.out:
    mov eax, [hl_count]
    RESTORE_XMM 10, 0
    PROC_END

%define DDA(x) LV(160 + (x))
; along one image axis (cell %1, step %2, locals + %3): the step of the cell,
; the t of the next line (DDA 16) and the t between lines (DDA 24)
%macro HL_CROSS 3
    movss xmm0, DDA(8 + %3)          ; texels per unit of t
    movss xmm1, [hl_f1]
    divss xmm1, xmm0
    cvtsi2ss xmm3, %1
    mov %2, -1
    xorps xmm5, xmm5
    comiss xmm0, xmm5
    jbe %%down
    mov %2, 1
    addss xmm3, [hl_f1]
%%down:
    subss xmm3, DDA(%3)
    mulss xmm3, xmm1
    addss xmm3, xmm6
    movss DDA(16 + %3), xmm3
    andps xmm1, [hl_abs4]
    movss DDA(24 + %3), xmm1
%endmacro

; draw the picture of record rcx (face 0's texels, 16 x 16, 0 see through) as
; a slab one texel thick, walked texel by texel so that its edges have sides;
; eax = pixels written
held_draw_sprite:
    PROC_BEGIN 224                   ; DDA: 0 u, 4 v, 8 du/dt, 12 dv/dt,
    SAVE_XMM 10, 0                   ; 16 tu, 20 tv, 24 |1/du|, 28 |1/dv|
    mov rbx, rcx
    mov dword [hl_count], 0
    call held_prepare
    test eax, eax
    jz .out
    mov rbp, [hl_face + HF_PTR]
    HL_LOOP_SETUP
.row:
    cmp r14d, r15d
    jg .out
    HL_ROW_SETUP
.pixel:
    HL_SLABS .next
    movaps xmm4, xmm6
    HL_FACE_OF xmm3, xmm6, hl_face_in, .next
    mov ebx, eax                     ; the entry face
    HL_POINT
    ; texel coordinates at the entry: u across, v down
    movss xmm0, [hl_n]
    mulss xmm0, [hl_16]
    movss DDA(0), xmm0
    movss xmm1, [hl_dl]
    mulss xmm1, [hl_invs]
    mulss xmm1, [hl_16]              ; du/dt
    movss DDA(8), xmm1
    movss xmm0, [hl_f1]
    subss xmm0, [hl_n + 4]
    mulss xmm0, [hl_16]
    movss DDA(4), xmm0
    movss xmm1, [hl_dl + 4]
    mulss xmm1, [hl_invs + 4]
    mulss xmm1, [hl_16]
    xorps xmm1, [hl_sign4]           ; dv/dt
    movss DDA(12), xmm1
    ; the cell: r8d column, r9d row; its steps r10d, r11d
    cvttss2si r8d, dword DDA(0)
    cvttss2si r9d, dword DDA(4)
    xor eax, eax
    test r8d, r8d
    cmovs r8d, eax
    test r9d, r9d
    cmovs r9d, eax
    mov eax, 15
    cmp r8d, eax
    cmovg r8d, eax
    cmp r9d, eax
    cmovg r9d, eax
    mov eax, r9d
    shl eax, 4
    add eax, r8d
    mov eax, [rbp + rax * 4]
    test eax, eax
    jnz .hit
    ; next crossing of a column and a row line
    HL_CROSS r8d, r10d, 0
    HL_CROSS r9d, r11d, 4
    mov ecx, 34
.walk:
    dec ecx
    jz .next
    movss xmm4, DDA(16)
    comiss xmm4, DDA(20)
    ja .walk_v
    movss xmm0, xmm4
    addss xmm0, DDA(24)
    movss DDA(16), xmm0
    add r8d, r10d
    xor edx, edx                     ; stepped along the box's x
    jmp .cell
.walk_v:
    movss xmm4, DDA(20)
    movss xmm0, xmm4
    addss xmm0, DDA(28)
    movss DDA(20), xmm0
    add r9d, r11d
    mov edx, 1                       ; along y
.cell:
    comiss xmm4, xmm14
    ja .next
    cmp r8d, 15
    ja .next
    cmp r9d, 15
    ja .next
    mov eax, r9d
    shl eax, 4
    add eax, r8d
    mov eax, [rbp + rax * 4]
    test eax, eax
    jz .walk
    ; the side of the texel the ray came through
    lea rcx, [hl_dl]
    cmp dword [rcx + rdx * 4], 0
    setl cl                          ; going down that axis
    movzx ecx, cl
    lea edx, [rdx * 2 + rcx]
    lea rcx, [hl_face_in]
    movzx ebx, byte [rcx + rdx]
    comiss xmm4, [rsi + r12 * 4]
    jae .next
    shufps xmm4, xmm4, 0
.hit:
    and eax, 0x00FFFFFF
    mov ecx, ebx
    HL_PUT
.next:
    addps xmm7, xmm8
    inc r12d
    cmp r12d, r13d
    jle .pixel
    inc r14d
    jmp .row
.out:
    mov eax, [hl_count]
    RESTORE_XMM 10, 0
    PROC_END
