; Blockcraft ASM - box models of the player and every mob; painting art.
; Owner: P18 MODELS-ART, mob art by P26 MOBSKINS. The interface (data layout,
; how to draw a box, the preview and the paintings) is documented in
; art/models.inc.
; Boxes: models_skins.inc. Their textures: mobskins.asm (Blockcraft's own mob
; art, player skin, armour and arrow, converted by tools/mobskins.mjs) cut by
; the standard box unwrap. Pictures: models_paint.inc (Blockcraft's paintings).
; Box sizes, pivots and walk formulas are those of the Blockcraft web game
; (the 1.12 proportions); positions there are in "sheet space": pixels, +y
; DOWN, front -z, feet at y = 24. This file turns them into the engine's +y up,
; front +z (a half turn about x: x angles stay, y and z angles change sign).
%include "common.inc"
%include "art/models.inc"

global mdl_models, mdl_boxes, mdl_texels, mdl_of_type, mdl_player_arm
global mdl_nboxes, mdl_ntex
global mdl_box_matrix, mdl_preview_begin, mdl_preview
global paint_info, paint_texels, paint_back, paint_ntex

%define MAX_BOXES   256
%define MAX_TEXELS  98304

; private box record fields
%define BX_PART     36
%define BX_FLAGS    40
%define BX_PIVOT    44
%define BX_MIN      56
%define BX_SIZE     68
%define BX_REST     80
%define BX_PHASE    92

; model source table
%define MS_BOXES    0
%define MS_COUNT    8
%define MS_MAT      12
%define MS_UNIT     16
%define MS_HEIGHT   20
%define MS_SHADOW   24
%define MS_NAME     32
%define MS_SIZE     40

section .data
align 16
%include "art/models_skins.inc"
%include "art/models_paint.inc"

%define UNIT_GIANT 0.375                 ; the zombie, six times over

%macro MODEL 7                           ; boxes, end, unit, height, shadow, material, name
    dq %1
    dd (%2 - %1) / SRC_SIZE
    dd %6
    dd %3, %4, %5, 0
    dq %7
%endmacro

align 8
mdl_src_table:
    MODEL mdl_src_player, mdl_src_player_end, UNIT_PLAYER, 1.8, 0.4, 0, mn_player
    MODEL mdl_src_zombie, mdl_src_zombie_end, UNIT_MOB, 1.95, 0.4, 0, mn_zombie
    MODEL mdl_src_skeleton, mdl_src_skeleton_end, UNIT_MOB, 1.95, 0.35, 0, mn_skeleton
    MODEL mdl_src_spider, mdl_src_spider_end, UNIT_MOB, 0.9, 0.8, 0, mn_spider
    MODEL mdl_src_creeper, mdl_src_creeper_end, UNIT_MOB, 1.65, 0.4, 0, mn_creeper
    MODEL mdl_src_pig, mdl_src_pig_end, UNIT_MOB, 1.0, 0.5, 0, mn_pig
    MODEL mdl_src_sheep, mdl_src_sheep_end, UNIT_MOB, 1.35, 0.55, 0, mn_sheep
    MODEL mdl_src_zombie, mdl_src_zombie_end, UNIT_GIANT, 11.7, 2.2, 0, mn_giant
    MODEL mdl_src_arrow, mdl_src_arrow_end, UNIT_ARROW, 0.25, 0.15, 0, mn_arrow
    MODEL mdl_src_armor, mdl_src_armor_end, UNIT_PLAYER, 1.8, 0.0, 0, mn_armor
    MODEL mdl_src_armor, mdl_src_armor_end, UNIT_PLAYER, 1.8, 0.0, 1, mn_armor
    MODEL mdl_src_armor, mdl_src_armor_end, UNIT_PLAYER, 1.8, 0.0, 2, mn_armor
    MODEL mdl_src_armor, mdl_src_armor_end, UNIT_PLAYER, 1.8, 0.0, 3, mn_armor
    MODEL mdl_src_armor, mdl_src_armor_end, UNIT_PLAYER, 1.8, 0.0, 4, mn_armor

; model of each entity type (ET_*)
mdl_of_type:
    db MDL_NONE, MDL_NONE, MDL_ARROW, MDL_NONE, MDL_NONE
    db MDL_ZOMBIE, MDL_SKELETON, MDL_SPIDER, MDL_CREEPER, MDL_PIG, MDL_SHEEP
    db MDL_GIANT

; armour sheets of each material: layer 1 (SH_ARMOR1), layer 2 (SH_ARMOR2)
align 8
mdl_armor_sheets:
    dq msk_armor_cloth_1, msk_armor_cloth_2
    dq msk_armor_chain_1, msk_armor_chain_2
    dq msk_armor_iron_1, msk_armor_iron_2
    dq msk_armor_diamond_1, msk_armor_diamond_2
    dq msk_armor_gold_1, msk_armor_gold_2

section .rdata align=16
mn_player:    db "Player", 0
mn_zombie:    db "Zombie", 0
mn_skeleton:  db "Skeleton", 0
mn_spider:    db "Spider", 0
mn_creeper:   db "Creeper", 0
mn_pig:       db "Pig", 0
mn_sheep:     db "Sheep", 0
mn_giant:     db "Giant", 0
mn_arrow:     db "Arrow", 0
mn_armor:     db "Armour", 0
align 4
f1:       dd 1.0
f_half:   dd 0.5
f_pi:     dd 3.14159265
f_halfpi: dd 1.57079633
f2:       dd 2.0
f4:       dd 4.0
f24:      dd 24.0
f_flat:   dd 0.5                         ; thickness of a flat box, pixels
f_flat_h: dd 0.25
f0_05:    dd 0.05
f0_067:   dd 0.067
f0_09:    dd 0.09
f0_1:     dd 0.1
f0_18:    dd 0.18
f0_4:     dd 0.4
f0_5:     dd 0.5
f0_55:    dd 0.55
f0_6:     dd 0.6
f0_7:     dd 0.7
f0_75:    dd 0.75
f1_08:    dd 1.08
f1_2:     dd 1.2
f1_4:     dd 1.4
f_hold:   dd 0.31415927                  ; pi / 10
f_zbase:  dd -1.39626340                 ; -pi / 2.25: a zombie's arms
f20:      dd 20.0
f256:     dd 256.0
f_big:    dd 1.0e30
f_neg_big: dd -1.0e30
f_eps:    dd 0.000001
f_abs:    dd 0x7FFFFFFF
f_lx:     dd 0.35                        ; preview light direction
f_ly:     dd 0.72
f_lz:     dd 0.60
; face at the low / high end of box axis x, y, z
face_min: db MF_RIGHT, MF_BOTTOM, MF_BACK
face_max: db MF_LEFT, MF_TOP, MF_FRONT

section .bss
alignb 16
mdl_models:     resb NUM_MODELS * MD_SIZE
mdl_boxes:      resb MAX_BOXES * MB_REC
mdl_texels:     resd MAX_TEXELS
mdl_player_arm: resq 1
mdl_nboxes:     resd 1
mdl_ntex:       resd 1
cur_mat:        resd 1
; preview scratch
pv_m:           resb MX_BYTES
pv_ld:          resd 3
pv_lo:          resd 3
pv_shade:       resd 6
pv_cx:          resd 1
pv_cy:          resd 1
pv_scale:       resd 1
pv_inv:         resd 1
pv_st:          resd 1
pv_ct:          resd 1
pv_x0:          resd 1
pv_x1:          resd 1
pv_y0:          resd 1
pv_y1:          resd 1
alignb 16
pv_depth:       resd SCR_W * SCR_H

; one channel of mdl_noise / mdl_scale: eax in, r8d collects
%macro NOISE_CH 1                        ; bit position
    mov edx, eax
    shr edx, %1
    and edx, 255
    add edx, r10d
    jns %%low
    xor edx, edx
%%low:
    cmp edx, 255
    jle %%high
    mov edx, 255
%%high:
    shl edx, %1
    or r8d, edx
%endmacro
%macro SCALE_CH 1
    mov edx, eax
    shr edx, %1
    and edx, 255
    imul edx, ecx
    shr edx, 8
    cmp edx, 255
    jle %%high
    mov edx, 255
%%high:
    shl edx, %1
    or r8d, edx
%endmacro

section .text

; ================================================================ helpers
; eax = hash of (ecx, edx, r8d, r9d). leaf: eax only
mdl_hash:
    push rdx
    imul eax, ecx, 0x1E3779B1
    imul edx, edx, 0x05EBCA77
    xor eax, edx
    imul edx, r8d, 0x42B2AE3D
    xor eax, edx
    imul edx, r9d, 0x27D4EB2F
    xor eax, edx
    mov edx, eax
    shr edx, 15
    xor eax, edx
    imul eax, eax, 0x2545F491
    mov edx, eax
    shr edx, 13
    xor eax, edx
    pop rdx
    ret

; eax = colour eax with the same small offset on every channel, taken from
; hash r10d with amplitude r9d. Transparent stays; flags stay. leaf: eax edx
; r8 r10 r11
mdl_noise:
    test eax, eax
    jz .done
    test r9d, r9d
    jz .done
    push rax
    push rcx
    mov eax, r10d
    xor edx, edx
    lea ecx, [r9 + r9 + 1]
    div ecx
    sub edx, r9d                     ; delta
    mov r10d, edx
    pop rcx
    pop rax
    mov r11d, eax
    and r11d, 0xFF000000
    xor r8d, r8d
    NOISE_CH 0
    NOISE_CH 8
    NOISE_CH 16
    test r8d, r8d
    jnz .nonzero
    mov r8d, 1
.nonzero:
    mov eax, r8d
    or eax, r11d
.done:
    ret

; eax = colour eax scaled by ecx/256 (may brighten). leaf: eax edx r8 r11
mdl_scale:
    test eax, eax
    jz .done
    mov r11d, eax
    and r11d, 0xFF000000
    xor r8d, r8d
    SCALE_CH 0
    SCALE_CH 8
    SCALE_CH 16
    test r8d, r8d
    jnz .nonzero
    mov r8d, 1
.nonzero:
    mov eax, r8d
    or eax, r11d
.done:
    ret

; face ecx of box rbx: eax = width, edx = height in texels. leaf
mdl_face_dims:
    mov eax, [rbx + MB_TW]
    mov edx, [rbx + MB_TH]
    cmp ecx, MF_RIGHT
    jb .done
    cmp ecx, MF_TOP
    jae .flat
    mov eax, [rbx + MB_TD]
    ret
.flat:
    mov edx, [rbx + MB_TD]
.done:
    ret

; ================================================================ textures
; Where face ecx of the source record rsi (box rbx) lies in its sheet: texel
; (col, row) of the face is sheet texel
;     (x0 + dxc * col + dxr * row,  y0 + dyr * row)
; -> eax x0, edx y0, r8d dxc, r9d dxr, r10d dyr. leaf: eax ecx edx r8-r11
mdl_face_src:
    movzx eax, byte [rsi + SRC_U]
    movzx edx, byte [rsi + SRC_V]
    mov r8d, 1
    xor r9d, r9d
    mov r10d, 1
    test byte [rsi + SRC_FLAGS], MBF_FLAT
    jnz .flat
    ; a mirrored box swaps its sides and runs every face backwards
    test byte [rsi + SRC_FLAGS], MBF_MIRROR
    jz .unwrap
    mov r11d, ecx
    sub r11d, MF_RIGHT
    cmp r11d, 1
    ja .unwrap
    xor ecx, 1                       ; right <-> left
.unwrap:
    mov r11d, [rbx + MB_TD]
    cmp ecx, MF_TOP
    jae .caps
    add edx, r11d                    ; the side faces: row d
    cmp ecx, MF_RIGHT
    je .mirror                       ; (u, v+d)
    add eax, r11d
    cmp ecx, MF_FRONT
    je .mirror                       ; (u+d, v+d)
    add eax, [rbx + MB_TW]
    cmp ecx, MF_LEFT
    je .mirror                       ; (u+d+w, v+d)
    add eax, r11d                    ; back: (u+2d+w, v+d)
    jmp .mirror
.caps:
    add eax, r11d                    ; top: (u+d, v)
    cmp ecx, MF_TOP
    je .mirror
    add eax, [rbx + MB_TW]           ; bottom: (u+d+w, v)
.mirror:
    test byte [rsi + SRC_FLAGS], MBF_MIRROR
    jz .done
    push rdx
    push rax
    call mdl_face_dims               ; eax = the face's width
    mov r11d, eax
    pop rax
    pop rdx
    lea eax, [rax + r11 - 1]
    mov r8d, -1
.done:
    ret
; a flat box shows one picture, d x h at (u, v), on its two sides; its thin
; faces take the picture's outermost column or row
.flat:
    cmp ecx, MF_RIGHT
    je .done
    cmp ecx, MF_LEFT
    jne .edge
    add eax, [rbx + MB_TD]
    dec eax
    mov r8d, -1
    ret
.edge:
    xor r8d, r8d
    cmp ecx, MF_BACK
    je .done                         ; column 0
    cmp ecx, MF_FRONT
    jne .cap
    add eax, [rbx + MB_TD]           ; the last column
    dec eax
    ret
.cap:
    mov r9d, 1                       ; top, bottom: along the picture
    xor r10d, r10d
    cmp ecx, MF_TOP
    je .done
    add edx, [rbx + MB_TH]
    dec edx
    ret

; fill box record rbx from the source record rsi, unit xmm0, allocate its
; texels and copy them from the sheet. eax = 0 if every one is see-through
; (the box is then not kept)
%define BB_UNIT  0
%define BB_X0    4
%define BB_Y0    8
%define BB_DXC   12
%define BB_DXR   16
%define BB_DYR   20
%define BB_W     24
%define BB_H     28
%define BB_NTEX  32
%define BB_SEEN  36
%define BB_SHEET 40
mdl_build_box:
    PROC_BEGIN 48
    movss LV(BB_UNIT), xmm0
    movzx eax, byte [rsi + SRC_PART]
    mov [rbx + BX_PART], eax
    movzx eax, byte [rsi + SRC_FLAGS]
    mov [rbx + BX_FLAGS], eax
    movzx eax, byte [rsi + SRC_W]
    mov [rbx + MB_TW], eax
    movzx eax, byte [rsi + SRC_H]
    mov [rbx + MB_TH], eax
    movzx eax, byte [rsi + SRC_D]
    mov [rbx + MB_TD], eax
    ; sheet space (+y down, front -z) to engine space
    movss xmm0, [rsi + SRC_PIVOT]
    mulss xmm0, LV(BB_UNIT)
    movss [rbx + BX_PIVOT], xmm0
    movss xmm0, [f24]
    subss xmm0, [rsi + SRC_PIVOT + 4]
    mulss xmm0, LV(BB_UNIT)
    movss [rbx + BX_PIVOT + 4], xmm0
    xorps xmm0, xmm0
    subss xmm0, [rsi + SRC_PIVOT + 8]
    mulss xmm0, LV(BB_UNIT)
    movss [rbx + BX_PIVOT + 8], xmm0
    ; low corner: x = ox, y = -(oy + h), z = -(oz + d)
    movss xmm0, [rsi + SRC_ORIGIN]
    subss xmm0, [rsi + SRC_INFL]
    mulss xmm0, LV(BB_UNIT)
    movss [rbx + BX_MIN], xmm0
%assign k 1
%rep 2
    cvtsi2ss xmm0, dword [rbx + MB_TW + k * 4]
    addss xmm0, [rsi + SRC_ORIGIN + k * 4]
    addss xmm0, [rsi + SRC_INFL]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, LV(BB_UNIT)
    movss [rbx + BX_MIN + k * 4], xmm1
%assign k k + 1
%endrep
%assign k 0
%rep 3
    cvtsi2ss xmm0, dword [rbx + MB_TW + k * 4]
    movss xmm1, [rsi + SRC_INFL]
    addss xmm1, xmm1
    addss xmm0, xmm1
    mulss xmm0, LV(BB_UNIT)
    movss [rbx + BX_SIZE + k * 4], xmm0
%assign k k + 1
%endrep
    test byte [rsi + SRC_FLAGS], MBF_FLAT
    jz .thick
    cvtsi2ss xmm0, dword [rbx + MB_TW]
    mulss xmm0, [f_half]
    addss xmm0, [rsi + SRC_ORIGIN]
    subss xmm0, [f_flat_h]
    mulss xmm0, LV(BB_UNIT)
    movss [rbx + BX_MIN], xmm0
    movss xmm0, [f_flat]
    mulss xmm0, LV(BB_UNIT)
    movss [rbx + BX_SIZE], xmm0
.thick:
    mov eax, [rsi + SRC_REST]
    mov [rbx + BX_REST], eax
    mov eax, [rsi + SRC_REST + 4]
    xor eax, 0x80000000
    mov [rbx + BX_REST + 4], eax
    mov eax, [rsi + SRC_REST + 8]
    xor eax, 0x80000000
    mov [rbx + BX_REST + 8], eax
    mov eax, [rsi + SRC_PHASE]
    mov [rbx + BX_PHASE], eax
    ; the sheet: 0 = one plain colour, SH_ARMOR1/2 = this material's layer
    mov rax, [rsi + SRC_SHEET]
    cmp rax, SH_ARMOR2
    ja .sheet
    test rax, rax
    jz .sheet
    mov edx, [cur_mat]
    lea rax, [rax + rdx * 2 - SH_ARMOR1]
    lea rdx, [mdl_armor_sheets]
    mov rax, [rdx + rax * 8]
.sheet:
    mov LV(BB_SHEET), rax
    mov eax, [mdl_ntex]
    mov LV(BB_NTEX), eax
    mov dword LV(BB_SEEN), 0
    xor r12d, r12d                   ; face
.face:
    mov ecx, r12d
    call mdl_face_dims
    mov LV(BB_W), eax
    mov LV(BB_H), edx
    imul eax, edx
    mov ecx, [mdl_ntex]
    lea edx, [rcx + rax]
    cmp edx, MAX_TEXELS
    ja .empty
    mov [rbx + MB_TEX + r12 * 4], ecx
    mov [mdl_ntex], edx
    lea rdi, [mdl_texels]
    lea rdi, [rdi + rcx * 4]
    cmp qword LV(BB_SHEET), 0
    je .plain
    mov ecx, r12d
    call mdl_face_src
    mov LV(BB_X0), eax
    mov LV(BB_Y0), edx
    mov LV(BB_DXC), r8d
    mov LV(BB_DXR), r9d
    mov LV(BB_DYR), r10d
.plain:
    xor r14d, r14d                   ; row
.row:
    cmp r14d, LV(BB_H)
    jge .face_next
    xor r13d, r13d                   ; column
.col:
    cmp r13d, LV(BB_W)
    jge .row_next
    mov r15, LV(BB_SHEET)
    test r15, r15
    jnz .copy
    ; a plain colour with a little grain
    mov ecx, r13d
    mov edx, r14d
    mov r8d, r12d
    mov r9d, [mdl_nboxes]
    call mdl_hash
    mov r10d, eax
    mov r9d, 10
    mov eax, [rsi + SRC_COLOUR]
    call mdl_noise
    jmp .store
.copy:
    mov eax, LV(BB_DXC)
    imul eax, r13d
    mov ecx, LV(BB_DXR)
    imul ecx, r14d
    add eax, ecx
    add eax, LV(BB_X0)               ; x
    mov edx, LV(BB_DYR)
    imul edx, r14d
    add edx, LV(BB_Y0)               ; y
    xor ecx, ecx
    cmp eax, [r15]                   ; outside the sheet: see-through
    jae .out_of_sheet
    cmp edx, [r15 + 4]
    jae .out_of_sheet
    imul edx, [r15]
    add edx, eax
    mov ecx, [r15 + 8 + rdx * 4]
.out_of_sheet:
    mov eax, ecx
.store:
    mov [rdi], eax
    add rdi, 4
    or LV(BB_SEEN), eax
    inc r13d
    jmp .col
.row_next:
    inc r14d
    jmp .row
.face_next:
    inc r12d
    cmp r12d, 6
    jb .face
    cmp dword LV(BB_SEEN), 0
    je .empty
    mov eax, 1
    jmp .done
.empty:
    mov eax, LV(BB_NTEX)
    mov [mdl_ntex], eax
    xor eax, eax
.done:
    PROC_END

; ================================================================ models
models_build:
    PROC_BEGIN
    mov dword [mdl_nboxes], 0
    mov dword [mdl_ntex], 0
    xor r12d, r12d                   ; model
.model:
    imul eax, r12d, MS_SIZE
    lea r13, [mdl_src_table]
    add r13, rax
    imul eax, r12d, MD_SIZE
    lea r14, [mdl_models]
    add r14, rax
    mov eax, [mdl_nboxes]
    imul eax, eax, MB_REC
    lea rbx, [mdl_boxes]
    add rbx, rax
    mov [r14 + MD_BOXES], rbx
    mov dword [r14 + MD_COUNT], 0
    mov eax, [r13 + MS_HEIGHT]
    mov [r14 + MD_HEIGHT], eax
    mov eax, [r13 + MS_SHADOW]
    mov [r14 + MD_SHADOW], eax
    mov rax, [r13 + MS_NAME]
    mov [r14 + MD_NAME], rax
    mov eax, [r13 + MS_MAT]
    mov [cur_mat], eax
    mov r15, [r13 + MS_BOXES]
    xor edi, edi                     ; box of this model
.box:
    cmp edi, [r13 + MS_COUNT]
    jae .next
    cmp dword [mdl_nboxes], MAX_BOXES
    jae .next
    mov rsi, r15
    movss xmm0, [r13 + MS_UNIT]
    call mdl_build_box
    test eax, eax
    jz .skip                         ; nothing painted there in the sheet
    add rbx, MB_REC
    inc dword [mdl_nboxes]
    inc dword [r14 + MD_COUNT]
.skip:
    add r15, SRC_SIZE
    inc edi
    jmp .box
.next:
    inc r12d
    cmp r12d, NUM_MODELS
    jb .model
    mov rax, [mdl_models + MDL_PLAYER * MD_SIZE + MD_BOXES]
    mov [mdl_player_arm], rax
    PROC_END

; ================================================================ pose
; add xmm0 radians of turn to the four vectors at rcx, in the plane of
; components edx -> r8d: (x) y,z = 1,2  (y) z,x = 2,0  (z) x,y = 0,1
mdl_rot:
    xorps xmm1, xmm1
    ucomiss xmm0, xmm1
    je .done
    call math_sincos                 ; xmm0 sin, xmm1 cos
    mov r9d, 4
.vector:
    movss xmm2, [rcx + rdx * 4]      ; a
    movss xmm3, [rcx + r8 * 4]       ; b
    movaps xmm4, xmm2
    mulss xmm4, xmm1
    movaps xmm5, xmm3
    mulss xmm5, xmm0
    subss xmm4, xmm5                 ; a cos - b sin
    mulss xmm2, xmm0
    mulss xmm3, xmm1
    addss xmm2, xmm3                 ; a sin + b cos
    movss [rcx + rdx * 4], xmm4
    movss [rcx + r8 * 4], xmm2
    add rcx, 12
    dec r9d
    jnz .vector
.done:
    ret

%macro ROT 3                             ; angle (operand), i, j
    lea rcx, LV(PM_V)
    mov edx, %2
    mov r8d, %3
    movss xmm0, %1
    call mdl_rot
%endmacro
%macro ADDV 2                            ; variable, value in xmm
    addss %2, LV(%1)
    movss LV(%1), %2
%endmacro
%macro SUBV 2
    movss xmm5, LV(%1)
    subss xmm5, %2
    movss LV(%1), xmm5
%endmacro

%define PM_V     0                       ; 4 vectors: box x, y, z, corner
%define PM_AX    48                      ; the part's turn about x, y, z
%define PM_AY    52                      ;   (rest + pose, engine axes)
%define PM_AZ    56
%define PM_CL    60                      ; cos(limb) * amount
%define PM_SPD   64
%define PM_P     68                      ; attack swing / bow draw 0..1
%define PM_SSW   72                      ; sin(pi * swing)
%define PM_NEG   76                      ; +1 / -1
%define PM_T     80
%define PM_U     84
%define PM_S     88                      ; swell scale

; eax = 1 and write MX_* to r8, or 0 if box rcx is not drawn; rdx = MA_*
; The poses are the walk, swing and idle formulas of the Blockcraft web game.
mdl_box_matrix:
    PROC_BEGIN 112
    mov rbx, rcx
    mov rsi, rdx
    mov rdi, r8
    mov eax, [rbx + BX_FLAGS]
    mov ecx, [rsi + MA_FLAGS]
    test eax, MBF_WOOL
    jz .not_wool
    test ecx, MAF_SHORN
    jnz .hidden
.not_wool:
    and eax, MBF_SLOTS
    jz .visible
    test eax, ecx
    jz .hidden
.visible:
    mov eax, [rbx + BX_REST]
    mov LV(PM_AX), eax
    mov eax, [rbx + BX_REST + 4]
    mov LV(PM_AY), eax
    mov eax, [rbx + BX_REST + 8]
    mov LV(PM_AZ), eax
    movss xmm0, [rsi + MA_LIMBSPD]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    minss xmm0, [f1]
    movss LV(PM_SPD), xmm0
    movss xmm0, [rsi + MA_LIMB]
    call math_sincos
    mulss xmm1, LV(PM_SPD)
    movss LV(PM_CL), xmm1
    movss xmm0, [rsi + MA_SWING]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    minss xmm0, [f1]
    movss LV(PM_P), xmm0
    mulss xmm0, [f_pi]
    call math_sincos
    movss LV(PM_SSW), xmm0
    movss xmm0, [f1]
    test dword [rbx + BX_FLAGS], MBF_NEG
    jz .neg_done
    xorps xmm0, xmm0
    subss xmm0, [f1]
.neg_done:
    movss LV(PM_NEG), xmm0

    mov eax, [rbx + BX_PART]
    cmp eax, MP_HEAD
    je .head
    cmp eax, MP_LEG_A
    je .leg_a
    cmp eax, MP_LEG_B
    je .leg_b
    cmp eax, MP_ARM_R
    je .arm_r
    cmp eax, MP_ARM_L
    je .arm_l
    cmp eax, MP_ZARM_R
    je .zarm
    cmp eax, MP_ZARM_L
    je .zarm
    cmp eax, MP_SARM_R
    je .arm_r
    cmp eax, MP_SARM_L
    je .arm_l
    cmp eax, MP_SPLEG
    je .spleg
    jmp .posed

.head:
    movss xmm0, [rsi + MA_PITCH]
    SUBV PM_AX, xmm0
    movss xmm0, [rsi + MA_HEADYAW]
    ADDV PM_AY, xmm0
    jmp .posed
.leg_a:
    movss xmm0, LV(PM_CL)
    mulss xmm0, [f1_4]
    ADDV PM_AX, xmm0
    jmp .posed
.leg_b:
    movss xmm0, LV(PM_CL)
    mulss xmm0, [f1_4]
    SUBV PM_AX, xmm0
    jmp .posed

; ---- a walking arm (right = against its leg), raised when it holds
; something, swung to hit; the skeleton's also aim the bow
.arm_r:
    movss xmm0, LV(PM_CL)
    SUBV PM_AX, xmm0
    ; holding: x = x / 2 - pi / 10 (the skeleton always holds its bow)
    test dword [rsi + MA_FLAGS], MAF_HOLD
    jz .no_hold
    movss xmm0, LV(PM_AX)
    mulss xmm0, [f0_5]
    subss xmm0, [f_hold]
    movss LV(PM_AX), xmm0
.no_hold:
    ; idle sway: age * 0.09 sideways, age * 0.067 forward
    call .sway
    movss xmm0, LV(PM_T)
    SUBV PM_AZ, xmm0
    movss xmm0, LV(PM_U)
    ADDV PM_AX, xmm0
    cmp dword [rbx + BX_PART], MP_SARM_R
    je .aim_r
    test dword [rsi + MA_FLAGS], MAF_AIM
    jnz .aim_player_r
    ; the hit: x -= sin(pi f) 1.2 + sin(pi p) (0.7 + pitch) 0.75
    movss xmm0, LV(PM_P)
    comiss xmm0, [f_eps]
    jbe .posed
    movss xmm1, [f1]
    subss xmm1, xmm0
    mulss xmm1, xmm1
    mulss xmm1, xmm1
    movss xmm0, [f1]
    subss xmm0, xmm1                 ; f = 1 - (1 - p)^4
    mulss xmm0, [f_pi]
    call math_sincos
    mulss xmm0, [f1_2]
    movss xmm1, [f0_7]
    addss xmm1, [rsi + MA_PITCH]
    mulss xmm1, LV(PM_SSW)
    mulss xmm1, [f0_75]
    addss xmm0, xmm1
    SUBV PM_AX, xmm0
    movss xmm0, LV(PM_SSW)
    mulss xmm0, [f0_4]
    ADDV PM_AZ, xmm0
    movss xmm0, LV(PM_P)             ; the turn into the blow
    sqrtss xmm0, xmm0
    mulss xmm0, [f_pi]
    addss xmm0, xmm0
    call math_sincos
    mulss xmm0, [f0_4]
    SUBV PM_AY, xmm0
    jmp .posed

.arm_l:
    movss xmm0, LV(PM_CL)
    ADDV PM_AX, xmm0
    call .sway
    movss xmm0, LV(PM_T)
    ADDV PM_AZ, xmm0
    movss xmm0, LV(PM_U)
    SUBV PM_AX, xmm0
    test dword [rsi + MA_FLAGS], MAF_AIM
    jnz .aim_player_l
    cmp dword [rbx + BX_PART], MP_SARM_L
    jne .posed
    ; ---- aiming: x = -pi/2 - pitch, y inwards
    call .aim_amount                 ; xmm2 = 0..1
    comiss xmm2, [f_eps]
    jbe .posed
    movss xmm3, [rsi + MA_HEADYAW]
    subss xmm3, [f0_5]
    jmp .aim
    ; ---- the player drawing a bow (1.12 BOW_AND_ARROW): both arms up
.aim_player_r:
    movss xmm2, [f1]
    movss xmm3, [rsi + MA_HEADYAW]
    addss xmm3, [f0_1]
    jmp .aim
.aim_player_l:
    movss xmm2, [f1]
    movss xmm3, [rsi + MA_HEADYAW]
    subss xmm3, [f0_5]
    jmp .aim
.aim_r:
    call .aim_amount
    comiss xmm2, [f_eps]
    jbe .posed
    movss xmm3, [rsi + MA_HEADYAW]
    addss xmm3, [f0_1]
.aim:                                ; blend by xmm2 towards yaw xmm3
    xorps xmm0, xmm0
    subss xmm0, [f_halfpi]
    subss xmm0, [rsi + MA_PITCH]
    subss xmm0, LV(PM_AX)
    mulss xmm0, xmm2
    ADDV PM_AX, xmm0
    subss xmm3, LV(PM_AY)
    mulss xmm3, xmm2
    ADDV PM_AY, xmm3
    movss xmm0, [f1]
    subss xmm0, xmm2
    mulss xmm0, LV(PM_AZ)
    movss LV(PM_AZ), xmm0
    jmp .posed

; ---- a zombie's arms, held out in front; sin(pi p) 0.6 turns them inwards
.zarm:
    movss xmm0, LV(PM_P)             ; f1 = sin(pi (1 - (1 - p)^2))
    movss xmm1, [f1]
    subss xmm1, xmm0
    mulss xmm1, xmm1
    movss xmm0, [f1]
    subss xmm0, xmm1
    mulss xmm0, [f_pi]
    call math_sincos
    mulss xmm0, [f0_4]
    movss xmm1, LV(PM_SSW)
    mulss xmm1, [f1_2]
    subss xmm1, xmm0                 ; swing
    addss xmm1, [f_zbase]
    ADDV PM_AX, xmm1
    call .sway
    cmp dword [rbx + BX_PART], MP_ZARM_L
    je .zarm_l
    movss xmm0, LV(PM_SSW)
    mulss xmm0, [f0_6]
    movss xmm1, [f0_1]
    subss xmm1, xmm0
    ADDV PM_AY, xmm1
    movss xmm0, LV(PM_T)
    SUBV PM_AZ, xmm0
    movss xmm0, LV(PM_U)
    ADDV PM_AX, xmm0
    jmp .posed
.zarm_l:
    movss xmm0, LV(PM_SSW)
    mulss xmm0, [f0_6]
    movss xmm1, [f0_1]
    subss xmm1, xmm0
    SUBV PM_AY, xmm1
    movss xmm0, LV(PM_T)
    ADDV PM_AZ, xmm0
    movss xmm0, LV(PM_U)
    SUBV PM_AX, xmm0
    jmp .posed

; ---- spider legs: a yaw wave and a lift while stepping
.spleg:
    movss xmm0, [rsi + MA_LIMB]
    addss xmm0, xmm0
    addss xmm0, [rbx + BX_PHASE]
    call math_sincos
    mulss xmm1, [f0_4]
    mulss xmm1, LV(PM_SPD)
    mulss xmm1, LV(PM_NEG)
    ADDV PM_AY, xmm1
    movss xmm0, [rsi + MA_LIMB]
    addss xmm0, [rbx + BX_PHASE]
    call math_sincos
    movss xmm1, [f_abs]
    andps xmm0, xmm1
    mulss xmm0, [f0_4]
    mulss xmm0, LV(PM_SPD)
    mulss xmm0, LV(PM_NEG)
    SUBV PM_AZ, xmm0
    jmp .posed

; (inside the frame) PM_T = cos(age 0.09) 0.05 + 0.05, PM_U = sin(age 0.067) 0.05
.sway:
    sub rsp, 8
%define SW(x) [rsp + 16 + ARGS_AREA + (x)]
    movss xmm0, [rsi + MA_AGE]
    mulss xmm0, [f0_09]
    call math_sincos
    mulss xmm1, [f0_05]
    addss xmm1, [f0_05]
    movss SW(PM_T), xmm1
    movss xmm0, [rsi + MA_AGE]
    mulss xmm0, [f0_067]
    call math_sincos
    mulss xmm0, [f0_05]
    movss SW(PM_U), xmm0
%undef SW
    add rsp, 8
    ret
; xmm2 = how far the bow is raised: min(1, 4 swing)
.aim_amount:
    movss xmm2, [rsi + MA_SWING]
    mulss xmm2, [f4]
    xorps xmm1, xmm1
    maxss xmm2, xmm1
    minss xmm2, [f1]
    ret

.posed:
    ; the box axes and its low corner, turned x, then y, then z
    xor eax, eax
%assign k 0
%rep 9
    mov LV(PM_V + k * 4), eax
%assign k k + 1
%endrep
    mov eax, 0x3F800000
    mov LV(PM_V + 0), eax
    mov LV(PM_V + 16), eax
    mov LV(PM_V + 32), eax
%assign k 0
%rep 3
    mov eax, [rbx + BX_MIN + k * 4]
    mov LV(PM_V + 36 + k * 4), eax
%assign k k + 1
%endrep
    ROT LV(PM_AX), 1, 2
    ROT LV(PM_AY), 2, 0
    ROT LV(PM_AZ), 0, 1
    ; to the pivot
%assign k 0
%rep 3
    movss xmm0, LV(PM_V + 36 + k * 4)
    addss xmm0, [rbx + BX_PIVOT + k * 4]
    movss LV(PM_V + 36 + k * 4), xmm0
%assign k k + 1
%endrep
    ; falling over when dying, then the body yaw
    movss xmm0, [rsi + MA_DEATH]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    minss xmm0, [f1]
    mulss xmm0, [f_halfpi]
    movss LV(PM_T), xmm0
    ROT LV(PM_T), 0, 1
    ROT [rsi + MA_YAW], 2, 0
    ; swell
    movss xmm0, [rsi + MA_SWELL]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    minss xmm0, [f1]
    mulss xmm0, [f0_18]
    addss xmm0, [f1]
    movss LV(PM_S), xmm0
    ; R (columns = the turned axes), T, size
%assign r 0
%rep 3
%assign c 0
%rep 3
    mov eax, LV(PM_V + c * 12 + r * 4)
    mov [rdi + MX_R + r * 12 + c * 4], eax
%assign c c + 1
%endrep
    movss xmm0, LV(PM_V + 36 + r * 4)
    mulss xmm0, LV(PM_S)
    addss xmm0, [rsi + MA_X + r * 4]
    movss [rdi + MX_T + r * 4], xmm0
    movss xmm0, [rbx + BX_SIZE + r * 4]
    mulss xmm0, LV(PM_S)
    movss [rdi + MX_S + r * 4], xmm0
%assign r r + 1
%endrep
    mov eax, 1
    jmp .done
.hidden:
    xor eax, eax
.done:
    PROC_END

; ================================================================ preview
mdl_preview_begin:
    push rdi
    lea rdi, [pv_depth]
    mov ecx, SCR_W * SCR_H
    mov eax, [f_big]
    rep stosd
    pop rdi
    ret

; per box: ray direction in box space, face brightness, screen rectangle
pv_setup_box:
    sub rsp, 24
%assign c 0
%rep 3
    movss xmm0, [pv_m + MX_R + 12 + c * 4]   ; R[1][c]
    mulss xmm0, [pv_st]
    movss xmm1, [pv_m + MX_R + 24 + c * 4]   ; R[2][c]
    mulss xmm1, [pv_ct]
    addss xmm0, xmm1
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [pv_ld + c * 4], xmm1
    ; light along this box axis
    movss xmm0, [pv_m + MX_R + c * 4]
    mulss xmm0, [f_lx]
    movss xmm1, [pv_m + MX_R + 12 + c * 4]
    mulss xmm1, [f_ly]
    addss xmm0, xmm1
    movss xmm1, [pv_m + MX_R + 24 + c * 4]
    mulss xmm1, [f_lz]
    addss xmm0, xmm1
    movss [rsp + c * 4], xmm0
%assign c c + 1
%endrep
%macro SHADE 3                           ; face, axis, sign
    movss xmm0, [rsp + %2 * 4]
%if %3 < 0
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movaps xmm0, xmm1
%endif
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    mulss xmm0, [f_half]
    addss xmm0, [f0_55]
    minss xmm0, [f1_08]
    mulss xmm0, [f256]
    cvttss2si eax, xmm0
    mov [pv_shade + %1 * 4], eax
%endmacro
    SHADE MF_FRONT, 2, 1
    SHADE MF_BACK, 2, -1
    SHADE MF_RIGHT, 0, -1
    SHADE MF_LEFT, 0, 1
    SHADE MF_TOP, 1, 1
    SHADE MF_BOTTOM, 1, -1
    ; screen bounds of the eight corners
    movss xmm2, [f_big]              ; min x
    movss xmm3, [f_neg_big]          ; max x
    movss xmm4, [f_big]              ; min y
    movss xmm5, [f_neg_big]          ; max y
    xor ecx, ecx
%macro CORNER_TERM 2                     ; row, box axis
    bt ecx, %2
    jnc %%skip
    movss xmm1, [pv_m + MX_R + %1 * 12 + %2 * 4]
    mulss xmm1, [pv_m + MX_S + %2 * 4]
    addss xmm0, xmm1
%%skip:
%endmacro
.corner:
%assign r 0
%rep 3
    movss xmm0, [pv_m + MX_T + r * 4]
    CORNER_TERM r, 0
    CORNER_TERM r, 1
    CORNER_TERM r, 2
    movss [rsp + r * 4], xmm0
%assign r r + 1
%endrep
    movss xmm0, [rsp]
    mulss xmm0, [pv_scale]
    addss xmm0, [pv_cx]
    minss xmm2, xmm0
    maxss xmm3, xmm0
    movss xmm0, [rsp + 4]
    mulss xmm0, [pv_ct]
    movss xmm1, [rsp + 8]
    mulss xmm1, [pv_st]
    subss xmm0, xmm1
    mulss xmm0, [pv_scale]
    movss xmm1, [pv_cy]
    subss xmm1, xmm0
    minss xmm4, xmm1
    maxss xmm5, xmm1
    inc ecx
    cmp ecx, 8
    jb .corner
%macro BOUND 4                           ; xmm, variable, limit, is_max
    cvttss2si eax, %1
%if %4
    inc eax
%else
    dec eax
%endif
    xor edx, edx
    test eax, eax
    cmovs eax, edx
    mov edx, %3
    cmp eax, edx
    cmovg eax, edx
    mov [%2], eax
%endmacro
    BOUND xmm2, pv_x0, SCR_W - 1, 0
    BOUND xmm3, pv_x1, SCR_W - 1, 1
    BOUND xmm4, pv_y0, SCR_H - 1, 0
    BOUND xmm5, pv_y1, SCR_H - 1, 1
    add rsp, 24
    ret

; eax = texel of face ecx of box rbx where the ray is at distance xmm0. leaf
pv_texel:
    movss xmm1, [pv_ld]
    movss xmm2, [pv_ld + 4]
    movss xmm3, [pv_ld + 8]
    mulss xmm1, xmm0
    mulss xmm2, xmm0
    mulss xmm3, xmm0
    addss xmm1, [pv_lo]
    addss xmm2, [pv_lo + 4]
    addss xmm3, [pv_lo + 8]
    ; xmm1..3 = the point; xmm4 = across (0..1), xmm5 = down (0..1)
    cmp ecx, MF_RIGHT
    jae .not_front
    movaps xmm4, xmm1
    test ecx, ecx
    jz .fx
    movss xmm4, [pv_m + MX_S]
    subss xmm4, xmm1
.fx:
    divss xmm4, [pv_m + MX_S]
    jmp .upright
.not_front:
    cmp ecx, MF_TOP
    jae .flat
    movaps xmm4, xmm3
    cmp ecx, MF_RIGHT
    je .sz
    movss xmm4, [pv_m + MX_S + 8]
    subss xmm4, xmm3
.sz:
    divss xmm4, [pv_m + MX_S + 8]
.upright:
    movss xmm5, [pv_m + MX_S + 4]
    subss xmm5, xmm2
    divss xmm5, [pv_m + MX_S + 4]
    jmp .fetch
.flat:
    movaps xmm4, xmm1
    divss xmm4, [pv_m + MX_S]
    movaps xmm5, xmm3
    divss xmm5, [pv_m + MX_S + 8]
.fetch:
    call mdl_face_dims               ; eax = W, edx = H
    cvtsi2ss xmm0, eax
    mulss xmm4, xmm0
    cvtsi2ss xmm0, edx
    mulss xmm5, xmm0
    cvttss2si r8d, xmm4
    cvttss2si r9d, xmm5
    dec eax
    dec edx
    xor r10d, r10d
    test r8d, r8d
    cmovs r8d, r10d
    cmp r8d, eax
    cmovg r8d, eax
    test r9d, r9d
    cmovs r9d, r10d
    cmp r9d, edx
    cmovg r9d, edx
    inc eax
    imul r9d, eax
    add r9d, r8d
    add r9d, [rbx + MB_TEX + rcx * 4]
    lea r10, [mdl_texels]
    mov eax, [r10 + r9 * 4]
    ret

; trace preview pixel (r14d, r15d) against box rbx
pv_pixel:
    sub rsp, 40
    cvtsi2ss xmm0, r14d
    addss xmm0, [f_half]
    subss xmm0, [pv_cx]
    mulss xmm0, [pv_inv]             ; u
    movss xmm1, [pv_cy]
    cvtsi2ss xmm2, r15d
    addss xmm2, [f_half]
    subss xmm1, xmm2
    mulss xmm1, [pv_inv]             ; v
    ; origin 20 blocks out on the viewing side, relative to T
    subss xmm0, [pv_m + MX_T]
    movss [rsp], xmm0
    movss xmm2, [pv_st]
    mulss xmm2, [f20]
    movaps xmm0, xmm1
    mulss xmm0, [pv_ct]
    addss xmm0, xmm2
    subss xmm0, [pv_m + MX_T + 4]
    movss [rsp + 4], xmm0
    movss xmm2, [pv_ct]
    mulss xmm2, [f20]
    movaps xmm0, xmm1
    mulss xmm0, [pv_st]
    subss xmm2, xmm0
    subss xmm2, [pv_m + MX_T + 8]
    movss [rsp + 8], xmm2
%assign c 0
%rep 3
    movss xmm0, [pv_m + MX_R + c * 4]
    mulss xmm0, [rsp]
    movss xmm1, [pv_m + MX_R + 12 + c * 4]
    mulss xmm1, [rsp + 4]
    addss xmm0, xmm1
    movss xmm1, [pv_m + MX_R + 24 + c * 4]
    mulss xmm1, [rsp + 8]
    addss xmm0, xmm1
    movss [pv_lo + c * 4], xmm0
%assign c c + 1
%endrep
    ; slabs: xmm2 near, xmm3 far, r12d / r13d their faces
    movss xmm2, [f_neg_big]
    movss xmm3, [f_big]
    xor r12d, r12d
    xor r13d, r13d
    xor ecx, ecx
    lea r10, [pv_ld]                 ; pv_lo follows it
    lea r11, [pv_m + MX_S]
.axis:
    movss xmm0, [r10 + rcx * 4]
    movss xmm1, [r10 + 12 + rcx * 4]
    movd eax, xmm0
    and eax, 0x7FFFFFFF
    movd xmm4, eax
    comiss xmm4, [f_eps]
    ja .slab
    xorps xmm4, xmm4
    comiss xmm1, xmm4
    jb .done
    comiss xmm1, [r11 + rcx * 4]
    ja .done
    jmp .axis_next
.slab:
    movss xmm4, [f1]
    divss xmm4, xmm0
    xorps xmm5, xmm5
    subss xmm5, xmm1
    mulss xmm5, xmm4                 ; t at the low face
    movss xmm0, [r11 + rcx * 4]
    subss xmm0, xmm1
    mulss xmm0, xmm4                 ; t at the high face
    lea rax, [face_min]
    movzx r8d, byte [rax + rcx]
    movzx r9d, byte [rax + rcx + 3]
    comiss xmm5, xmm0
    jbe .ordered
    movaps xmm4, xmm5
    movaps xmm5, xmm0
    movaps xmm0, xmm4
    xchg r8d, r9d
.ordered:
    comiss xmm5, xmm2
    jbe .far
    movaps xmm2, xmm5
    mov r12d, r8d
.far:
    comiss xmm0, xmm3
    jae .axis_next
    movaps xmm3, xmm0
    mov r13d, r9d
.axis_next:
    inc ecx
    cmp ecx, 3
    jb .axis
    comiss xmm2, xmm3
    ja .done
    movss [rsp + 12], xmm2
    movss [rsp + 16], xmm3
    mov ecx, r12d
    movaps xmm0, xmm2
    call pv_texel
    test eax, eax
    jnz .hit
    mov r12d, r13d                   ; see through: the face behind
    mov ecx, r12d
    movss xmm0, [rsp + 16]
    movss [rsp + 12], xmm0
    call pv_texel
    test eax, eax
    jz .done
.hit:
    imul edx, r15d, SCR_W
    add edx, r14d
    movss xmm0, [rsp + 12]
    lea r8, [pv_depth]
    comiss xmm0, [r8 + rdx * 4]
    jae .done
    movss [r8 + rdx * 4], xmm0
    mov edi, edx
    test eax, 0x01000000
    jnz .glow
    lea r8, [pv_shade]
    mov ecx, [r8 + r12 * 4]
    call mdl_scale
.glow:
    and eax, 0x00FFFFFF
    lea r8, [framebuf]
    mov [r8 + rdi * 4], eax
.done:
    add rsp, 40
    ret

; draw model ecx: feet centre at screen (edx, r8d), r9d pixels per block,
; anim record at the 5th argument
mdl_preview:
    PROC_BEGIN
    cmp ecx, NUM_MODELS
    jae .done
    imul eax, ecx, MD_SIZE
    lea r12, [mdl_models]
    add r12, rax
    cvtsi2ss xmm0, edx
    movss [pv_cx], xmm0
    cvtsi2ss xmm0, r8d
    movss [pv_cy], xmm0
    cvtsi2ss xmm0, r9d
    movss [pv_scale], xmm0
    movss xmm1, [f1]
    divss xmm1, xmm0
    movss [pv_inv], xmm1
    mov rsi, ARG(5)
    movss xmm0, [rsi + MA_TILT]
    call math_sincos
    movss [pv_st], xmm0
    movss [pv_ct], xmm1
    mov rbx, [r12 + MD_BOXES]
    mov edi, [r12 + MD_COUNT]
.box:
    test edi, edi
    jz .done
    mov rcx, rbx
    mov rdx, rsi
    lea r8, [pv_m]
    call mdl_box_matrix
    test eax, eax
    jz .next
    call pv_setup_box
    mov r15d, [pv_y0]
.row:
    cmp r15d, [pv_y1]
    jg .next
    mov r14d, [pv_x0]
.col:
    cmp r14d, [pv_x1]
    jg .row_next
    push rdi
    sub rsp, 8
    call pv_pixel
    add rsp, 8
    pop rdi
    inc r14d
    jmp .col
.row_next:
    inc r15d
    jmp .row
.next:
    add rbx, MB_REC
    dec edi
    jmp .box
.done:
    PROC_END

models_init:
    PROC_BEGIN
    call models_build
    PROC_END

INIT models_init
