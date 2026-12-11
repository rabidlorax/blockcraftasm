; Blockcraft ASM - tests of the mob art on the box models. Owner: P26.
; With the environment variable BC_MOB_SHEET set, the sheet test also writes
; front, side, back and pose pictures of every mob to build\mob_*.bmp.
%include "testlib.inc"
%include "art/models.inc"

extern GetEnvironmentVariableA, CreateFileA, WriteFile, CloseHandle

; sheet entry: model, x, feet y, pixels per block, flags, then floats yaw,
; walk phase, walk amount, swing, head yaw, head pitch
%macro ENTRY 11
    dd %1, %2, %3, %4, %5
    dd %6, %7, %8, %9, %10, %11
%endmacro
%define ENTRY_SIZE 44
%define SIDE -1.5708
%define BACK 2.55

section .rdata align=16
sheet_front:
    ENTRY MDL_PLAYER,    55, 170,  80, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_ZOMBIE,   180, 170,  75, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SKELETON, 315, 170,  75, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_CREEPER,  425, 170,  85, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_PIG,      540, 150, 100, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SHEEP,     80, 340,  95, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SHEEP,    210, 340,  95, MAF_SHORN, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SPIDER,   400, 320,  90, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_GIANT,    575, 345,  13, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    dd -1
sheet_side:
    ENTRY MDL_PLAYER,    55, 170,  80, 0, SIDE, 0.8, 1.0, 0.0, 0.0, 0.0
    ENTRY MDL_ZOMBIE,  180, 170,  75, 0, SIDE, 0.8, 1.0, 0.0, 0.0, 0.0
    ENTRY MDL_SKELETON, 310, 170,  75, 0, SIDE, 0.8, 1.0, 0.0, 0.0, 0.0
    ENTRY MDL_CREEPER,  420, 170,  85, 0, SIDE, 0.8, 1.0, 0.0, 0.0, 0.0
    ENTRY MDL_PIG,      550, 130, 100, 0, SIDE, 0.8, 1.0, 0.0, 0.0, 0.0
    ENTRY MDL_SHEEP,     90, 330,  95, 0, SIDE, 0.8, 1.0, 0.0, 0.0, 0.0
    ENTRY MDL_SHEEP,    260, 330,  95, MAF_SHORN, SIDE, 0.8, 1.0, 0.0, 0.0, 0.0
    ENTRY MDL_SPIDER,   440, 320,  90, 0, SIDE, 0.8, 1.0, 0.0, 0.0, 0.0
    ENTRY MDL_ARROW,    590, 260, 130, 0, SIDE, 0.0, 0.0, 0.0, 0.0, 0.0
    dd -1
sheet_back:
    ENTRY MDL_PLAYER,    60, 170,  80, 0, BACK, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_ZOMBIE,  180, 170,  75, 0, BACK, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SKELETON, 310, 170,  75, 0, BACK, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_CREEPER,  420, 170,  85, 0, BACK, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_PIG,      540, 140, 100, 0, BACK, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SHEEP,     90, 330,  95, 0, BACK, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SHEEP,    250, 330,  95, MAF_SHORN, BACK, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SPIDER,   430, 320,  90, 0, BACK, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_ARROW,    590, 260, 130, 0, -0.5, 0.0, 0.0, 0.0, 0.0, 0.0
    dd -1
; three-quarter views doing things: aiming, hitting, holding, armour
sheet_pose:
    ENTRY MDL_SKELETON,  60, 170,  75, 0, -0.9, 0.0, 0.0, 1.0, 0.0, 0.0
    ENTRY MDL_SKELETON, 175, 170,  75, 0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0
    ENTRY MDL_SKELETON, 300, 170,  75, 0, -1.5708, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_ZOMBIE,   420, 170,  75, 0, -0.7, 1.3, 1.0, 0.4, 0.5, 0.3
    ENTRY MDL_PLAYER,   560, 170,  80, MAF_HOLD, -0.7, 0.8, 1.0, 0.0, 0.0, 0.0
    ENTRY MDL_PLAYER,    60, 345,  75, 0, -0.45, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_ARMOR0+0,  60, 345,  75, 60, -0.45, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_PLAYER,   185, 345,  75, 0, -0.45, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_ARMOR0+1, 185, 345,  75, 60, -0.45, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_PLAYER,   310, 345,  75, 0, -0.45, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_ARMOR0+2, 310, 345,  75, 60, -0.45, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_PLAYER,   435, 345,  75, 0, -0.45, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_ARMOR0+3, 435, 345,  75, 60, -0.45, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_PLAYER,   560, 345,  75, 0, -0.45, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_ARMOR0+4, 560, 345,  75, 60, -0.45, 0.0, 0.0, 0.0, 0.0, 0.0
    dd -1
; faces close up
sheet_face:
    ENTRY MDL_PLAYER,   90, 420, 190, 0, -0.3, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_ZOMBIE,  300, 410, 170, 0, -0.3, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SKELETON, 510, 410, 170, 0, -0.3, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_PIG,      90, 330, 150, 0, -0.35, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SHEEP,   260, 390, 140, 0, -0.35, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_SPIDER,  420, 290, 120, 0, -0.2, 0.0, 0.0, 0.0, 0.0, 0.0
    ENTRY MDL_CREEPER, 580, 400, 130, 0, -0.35, 0.0, 0.0, 0.0, 0.0, 0.0
    dd -1

env_sheet:  db "BC_MOB_SHEET", 0
path_front: db "build\mob_front.bmp", 0
path_side:  db "build\mob_side.bmp", 0
path_back:  db "build\mob_back.bmp", 0
path_pose:  db "build\mob_pose.bmp", 0
path_face:  db "build\mob_face.bmp", 0
align 4
bmp_head:   db "BM"
            dd 54 + SCR_W * SCR_H * 4
            dw 0, 0
            dd 54
            dd 40, SCR_W, -SCR_H
            dw 1, 32
            dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0
f_tilt:     dd 0.25
f_half_s:   dd 0.5
f_front:    dd 0.2                       ; a zombie's arm reaches this far
f_ground:   dd -0.13

section .bss
alignb 16
anim:       resb MA_BYTES
mat:        resb MX_BYTES
env_value:  resb 16

section .text

anim_clear:
    xor eax, eax
%assign k 0
%rep MA_BYTES / 4
    mov [anim + k * 4], eax
%assign k k + 1
%endrep
    ret

; rax = box edx of model ecx
box_of:
    imul eax, ecx, MD_SIZE
    lea r8, [mdl_models]
    mov r8, [r8 + rax + MD_BOXES]
    imul eax, edx, MB_REC
    add rax, r8
    ret

; eax = texels of face r8d of box rcx that differ from the sheet rectangle at
; (r9d, arg 5) of sheet rdx, read backwards across when arg 6 is not 0
face_differs:
    PROC_BEGIN
    mov rbx, rcx
    mov rsi, rdx
    mov r12d, r9d                    ; sheet x
    mov r13d, ARG(5)                 ; sheet y
    mov r14d, [rbx + MB_TW]
    mov r15d, [rbx + MB_TH]
    cmp r8d, MF_RIGHT
    jb .sized
    cmp r8d, MF_TOP
    jae .flat
    mov r14d, [rbx + MB_TD]
    jmp .sized
.flat:
    mov r15d, [rbx + MB_TD]
.sized:
    mov edi, [rbx + MB_TEX + r8 * 4]
    lea rax, [mdl_texels]
    lea rdi, [rax + rdi * 4]
    xor r8d, r8d                     ; differing
    xor edx, edx                     ; row
.row:
    xor ecx, ecx                     ; column
.col:
    mov eax, ecx
    cmp dword ARG(6), 0
    je .forward
    mov eax, r14d
    sub eax, ecx
    dec eax
.forward:
    add eax, r12d
    lea r9d, [r13 + rdx]
    imul r9d, [rsi]
    add r9d, eax
    mov eax, [rsi + 8 + r9 * 4]
    mov r9d, edx
    imul r9d, r14d
    add r9d, ecx
    cmp eax, [rdi + r9 * 4]
    je .same
    inc r8d
.same:
    inc ecx
    cmp ecx, r14d
    jb .col
    inc edx
    cmp edx, r15d
    jb .row
    mov eax, r8d
    PROC_END

%macro FACE 7                            ; model, box, face, sheet, x, y, mirrored
    mov ecx, %1
    mov edx, %2
    call box_of
    mov rcx, rax
    lea rdx, [%4]
    mov r8d, %3
    mov r9d, %5
    mov qword [rsp + 32], %6
    mov qword [rsp + 40], %7
    call face_differs
    add r12d, eax
%endmacro

; zombie boxes: legs, legs, body, arm, arm, head
TEST test_skin_unwrap, "mobskins: every face takes its part of the sheet"
test_skin_unwrap:
    PROC_BEGIN 32
    xor r12d, r12d
    FACE MDL_ZOMBIE, 5, MF_FRONT, msk_zombie, 8, 8, 0
    FACE MDL_ZOMBIE, 5, MF_BACK, msk_zombie, 24, 8, 0
    FACE MDL_ZOMBIE, 5, MF_RIGHT, msk_zombie, 0, 8, 0
    FACE MDL_ZOMBIE, 5, MF_LEFT, msk_zombie, 16, 8, 0
    FACE MDL_ZOMBIE, 5, MF_TOP, msk_zombie, 8, 0, 0
    FACE MDL_ZOMBIE, 5, MF_BOTTOM, msk_zombie, 16, 0, 0
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "the zombie head is the head unwrap"
    xor r12d, r12d
    ; the left arm is the right one mirrored: backwards, sides swapped
    FACE MDL_ZOMBIE, 4, MF_FRONT, msk_zombie, 44, 20, 1
    FACE MDL_ZOMBIE, 4, MF_RIGHT, msk_zombie, 48, 20, 1
    FACE MDL_ZOMBIE, 4, MF_LEFT, msk_zombie, 40, 20, 1
    FACE MDL_ZOMBIE, 3, MF_FRONT, msk_zombie, 44, 20, 0
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "mirrored limbs are mirrored"
    xor r12d, r12d
    ; pig body (box 4) and sheep fleece body (box 10)
    FACE MDL_PIG, 4, MF_FRONT, msk_pig, 36, 16, 0
    FACE MDL_SHEEP, 10, MF_BACK, msk_sheep_fur, 48, 14, 0
    FACE MDL_PLAYER, 4, MF_FRONT, msk_player, 8, 8, 0
    FACE MDL_CREEPER, 5, MF_FRONT, msk_creeper, 8, 8, 0
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "pig, sheep, player and creeper faces too"

    ; the spider's eyes glow
    mov ecx, MDL_SPIDER
    xor edx, edx
    call box_of
    mov esi, [rax + MB_TEX + MF_FRONT * 4]
    lea rdi, [mdl_texels]
    lea rdi, [rdi + rsi * 4]
    xor ecx, ecx
    xor eax, eax
.eye:
    test dword [rdi + rcx * 4], 0x01000000
    jz .dim
    inc eax
.dim:
    inc ecx
    cmp ecx, 64
    jb .eye
    xor edx, edx
    cmp eax, 4
    setae dl
    CHECK "the spider's eyes glow"
    PROC_END

; mat = pose of box edx of model ecx with the cleared record
rest_box:
    sub rsp, 40
    call box_of
    mov rcx, rax
    lea rdx, [anim]
    lea r8, [mat]
    call mdl_box_matrix
    add rsp, 40
    ret

; xmm0 = component %1 (0..2) of the box centre in mat
centre:
    lea r8, [mat]
    xorps xmm0, xmm0
%assign k 0
%rep 3
    movss xmm1, [r8 + MX_R + rcx * 4 + k * 4]
    mulss xmm1, [mat + MX_S + k * 4]
    addss xmm0, xmm1
%assign k k + 1
%endrep
    mulss xmm0, [f_half_s]
    ret

TEST test_skin_pose, "mobskins: arms, legs and fleece sit where they should"
test_skin_pose:
    PROC_BEGIN
    call anim_clear
    ; zombie arm (box 3): held out in front
    mov ecx, MDL_ZOMBIE
    mov edx, 3
    call rest_box
    mov ecx, 6                       ; row z of R (rows of 3 floats)
    call centre
    addss xmm0, [mat + MX_T + 8]
    xor edx, edx
    comiss xmm0, [f_front]
    seta dl
    CHECK "a zombie holds its arms out"
    ; spider legs (boxes 3..10): no foot under the ground
    mov ebx, 3
    xor r12d, r12d
.leg:
    mov ecx, MDL_SPIDER
    mov edx, ebx
    call rest_box
    xor r13d, r13d                   ; corner
.corner:
    movss xmm0, [mat + MX_T + 4]
%macro TERM 1
    bt r13d, %1
    jnc %%skip
    movss xmm1, [mat + MX_R + 12 + %1 * 4]
    mulss xmm1, [mat + MX_S + %1 * 4]
    addss xmm0, xmm1
%%skip:
%endmacro
    TERM 0
    TERM 1
    TERM 2
    comiss xmm0, [f_ground]
    jae .above
    inc r12d
.above:
    inc r13d
    cmp r13d, 8
    jb .corner
    inc ebx
    cmp ebx, 11
    jb .leg
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "the spider stands on its legs"
    ; a shorn sheep keeps its six skin boxes
    mov dword [anim + MA_FLAGS], MAF_SHORN
    xor ebx, ebx
    xor r12d, r12d                   ; drawn
.part:
    mov ecx, MDL_SHEEP
    mov edx, ebx
    call rest_box
    add r12d, eax
    inc ebx
    cmp ebx, [mdl_models + MDL_SHEEP * MD_SIZE + MD_COUNT]
    jb .part
    xor edx, edx
    cmp r12d, 6
    sete dl
    cmp dword [mdl_models + MDL_SHEEP * MD_SIZE + MD_COUNT], 12
    je .twelve
    xor edx, edx
.twelve:
    CHECK "shorn: the sheep's skin, no fleece"
    PROC_END

; ---------------------------------------------------------------- pictures
sheet_clear:
    lea rax, [framebuf]
    xor edx, edx                     ; row
.row:
    mov r9d, 0x008fa8c4
    cmp edx, SCR_H / 2
    jb .fill
    mov r9d, 0x00a8bcd0
.fill:
    xor ecx, ecx
.col:
    mov [rax], r9d
    add rax, 4
    inc ecx
    cmp ecx, SCR_W
    jb .col
    inc edx
    cmp edx, SCR_H
    jb .row
    ret

; draw the entry list at rcx and write it to the file rdx
sheet:
    PROC_BEGIN 32
    mov rbx, rcx
    mov rsi, rdx
    call sheet_clear
    call mdl_preview_begin
.entry:
    cmp dword [rbx], -1
    je .save
    call anim_clear
    mov eax, [rbx + 16]
    mov [anim + MA_FLAGS], eax
    mov eax, [rbx + 20]
    mov [anim + MA_YAW], eax
    mov eax, [rbx + 24]
    mov [anim + MA_LIMB], eax
    mov eax, [rbx + 28]
    mov [anim + MA_LIMBSPD], eax
    mov eax, [rbx + 32]
    mov [anim + MA_SWING], eax
    mov eax, [rbx + 36]
    mov [anim + MA_HEADYAW], eax
    mov eax, [rbx + 40]
    mov [anim + MA_PITCH], eax
    mov eax, [f_tilt]
    mov [anim + MA_TILT], eax
    mov ecx, [rbx]
    mov edx, [rbx + 4]
    mov r8d, [rbx + 8]
    mov r9d, [rbx + 12]
    lea rax, [anim]
    mov [rsp + 32], rax
    call mdl_preview
    add rbx, ENTRY_SIZE
    jmp .entry
.save:
    mov rcx, rsi
    mov edx, 0x40000000
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp + 32], 2
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .done
    mov rbx, rax
    mov rcx, rbx
    lea rdx, [bmp_head]
    mov r8d, 54
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    mov rcx, rbx
    lea rdx, [framebuf]
    mov r8d, SCR_W * SCR_H * 4
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    mov rcx, rbx
    call CloseHandle
.done:
    PROC_END

TEST test_skin_sheet, "mobskins: review pictures (BC_MOB_SHEET)"
test_skin_sheet:
    PROC_BEGIN
    lea rcx, [env_sheet]
    lea rdx, [env_value]
    mov r8d, 15
    call GetEnvironmentVariableA
    test eax, eax
    jz .done
%macro SHEET 2
    lea rcx, [%1]
    lea rdx, [%2]
    call sheet
%endmacro
    SHEET sheet_front, path_front
    SHEET sheet_side, path_side
    SHEET sheet_back, path_back
    SHEET sheet_pose, path_pose
    SHEET sheet_face, path_face
.done:
    PROC_END
