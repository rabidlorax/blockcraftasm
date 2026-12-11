; Blockcraft ASM - tests of the box models and painting art. Owner: P18.
; With the environment variable BC_MODEL_SHEET set, the preview test also
; writes review sheets to build\models_*.bmp and build\paintings.bmp.
%include "testlib.inc"
%include "art/models.inc"

extern GetEnvironmentVariableA, CreateFileA, WriteFile, CloseHandle

; sheet entry: model, x, feet y, pixels per block, flags, yaw, walk phase, walk
%macro ENTRY 8
    dd %1, %2, %3, %4, %5
    dd %6, %7, %8
%endmacro
%define ENTRY_SIZE 32

section .rdata align=16
; three quarter views of everything
sheet_a:
    ENTRY MDL_PLAYER,   46, 168,  80, 0, -0.55, 0.0, 0.0
    ENTRY MDL_ZOMBIE,  146, 168,  74, 0, -0.45, 0.0, 0.0
    ENTRY MDL_SKELETON, 262, 168,  80, 0, -0.75, 0.0, 0.0
    ENTRY MDL_CREEPER, 360, 168,  80, 0, -0.50, 0.0, 0.0
    ENTRY MDL_PIG,     464, 160,  88, 0, -0.80, 0.0, 0.0
    ENTRY MDL_SHEEP,   580, 168,  80, 0, -0.80, 0.0, 0.0
    ENTRY MDL_SPIDER,  100, 330,  90, 0, -0.45, 0.0, 0.0
    ENTRY MDL_PLAYER,  244, 345,  80, 0, -0.45, 0.0, 0.0
    ENTRY MDL_ARMOR0+2, 244, 345, 80, 60, -0.45, 0.0, 0.0
    ENTRY MDL_PLAYER,  330, 345,  80, 0, -0.45, 0.0, 0.0
    ENTRY MDL_ARMOR0+4, 330, 345, 80, MAF_HELMET | MAF_BOOTS, -0.45, 0.0, 0.0
    ENTRY MDL_ARMOR0+3, 330, 345, 80, MAF_CHEST, -0.45, 0.0, 0.0
    ENTRY MDL_ARMOR0+0, 330, 345, 80, MAF_LEGS, -0.45, 0.0, 0.0
    ENTRY MDL_SHEEP,   440, 345,  80, MAF_SHORN, -0.80, 0.0, 0.0
    ENTRY MDL_ARROW,   432, 200, 130, 0, -1.10, 0.0, 0.0
    ENTRY MDL_GIANT,   565, 350,  15, 0, -0.45, 0.0, 0.0
    dd -1
; front views, mid stride
sheet_b:
    ENTRY MDL_PLAYER,   50, 170,  82, 0, 0.0, 1.3, 1.0
    ENTRY MDL_ZOMBIE,  150, 170,  74, 0, 0.0, 1.3, 1.0
    ENTRY MDL_SKELETON, 260, 170,  82, 0, 0.0, 1.3, 1.0
    ENTRY MDL_CREEPER, 364, 170,  82, 0, 0.0, 1.3, 1.0
    ENTRY MDL_PIG,     458, 160,  90, 0, 0.0, 1.3, 1.0
    ENTRY MDL_SHEEP,   565, 170,  82, 0, 0.0, 1.3, 1.0
    ENTRY MDL_SPIDER,  120, 330,  95, 0, 0.0, 1.3, 1.0
    ENTRY MDL_PIG,     290, 340,  90, 0, -1.5708, 1.3, 1.0
    ENTRY MDL_SHEEP,   420, 340,  82, 0, -1.5708, 1.3, 1.0
    ENTRY MDL_CREEPER, 540, 340,  82, 0, -1.5708, 1.3, 1.0
    dd -1
; from behind and the side
sheet_c:
    ENTRY MDL_PLAYER,   60, 170,  82, 0, 2.55, 0.0, 0.0
    ENTRY MDL_ZOMBIE,  170, 170,  74, 0, -1.5708, 1.3, 1.0
    ENTRY MDL_SKELETON, 290, 170,  82, 0, -1.5708, 1.3, 1.0
    ENTRY MDL_SKELETON, 400, 170,  82, 0, 2.55, 0.0, 0.0
    ENTRY MDL_CREEPER, 500, 170,  82, 0, 2.55, 0.0, 0.0
    ENTRY MDL_ZOMBIE,  585, 170,  74, 0, 2.55, 0.0, 0.0
    ENTRY MDL_SPIDER,  110, 330,  95, 0, 2.55, 0.0, 0.0
    ENTRY MDL_PIG,     290, 340,  90, 0, 2.40, 0.0, 0.0
    ENTRY MDL_SHEEP,   440, 340,  82, 0, 2.40, 0.0, 0.0
    ENTRY MDL_PLAYER,  550, 340,  82, 0, -1.5708, 1.3, 1.0
    ENTRY MDL_ARMOR0+1, 550, 340, 82, 60, -1.5708, 1.3, 1.0
    dd -1
; faces, close up
sheet_d:
    ENTRY MDL_PLAYER,  100, 500, 220, 0, -0.30, 0.0, 0.0
    ENTRY MDL_ZOMBIE,  320, 480, 180, 0, -0.25, 0.0, 0.0
    ENTRY MDL_SKELETON, 540, 480, 200, 0, -0.55, 0.0, 0.0
    ENTRY MDL_PIG,     110, 380, 190, 0, -0.35, 0.0, 0.0
    ENTRY MDL_SHEEP,   330, 450, 180, 0, -0.35, 0.0, 0.0
    ENTRY MDL_SPIDER,  530, 330, 150, 0, -0.20, 0.0, 0.0
    dd -1

env_sheet:  db "BC_MODEL_SHEET", 0
path_a:     db "build\models_a.bmp", 0
path_b:     db "build\models_b.bmp", 0
path_c:     db "build\models_c.bmp", 0
path_d:     db "build\models_d.bmp", 0
path_p:     db "build\paintings.bmp", 0
align 4
bmp_head:   db "BM"
            dd 54 + SCR_W * SCR_H * 4
            dw 0, 0
            dd 54
            dd 40, SCR_W, -SCR_H
            dw 1, 32
            dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0
; where each painting goes on the sheet (2 x size)
paint_at:
    dw 6,4, 46,4, 86,4, 126,4, 166,4, 206,4, 246,4
    dw 6,44, 78,44, 150,44, 222,44
    dw 300,4
    dw 6,84, 78,84, 150,84, 222,84, 294,84
    dw 6,156
    dw 380,4
; expected number of each painting size: w, h, count
size_table:
    db 1,1,7, 2,1,4, 1,2,1, 2,2,5, 4,2,1, 4,4,1
f_tilt:     dd 0.30
f_one_t:    dd 1.0
f_low:      dd -0.12
f_high:     dd 0.15
f_lo_h:     dd 0.80
f_hi_h:     dd 1.36
f_stride:   dd 1.57

section .bss
alignb 16
anim:       resb MA_BYTES
mat_a:      resb MX_BYTES
mat_b:      resb MX_BYTES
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

; ---------------------------------------------------------------- built
TEST test_models_built, "models: every model is built and painted"
test_models_built:
    PROC_BEGIN 32
    xor r12d, r12d                   ; model
    xor r13d, r13d                   ; empty models
    xor r14d, r14d                   ; boxes without an opaque texel
    xor r15d, r15d                   ; missing palette colours
.model:
    imul eax, r12d, MD_SIZE
    lea rsi, [mdl_models]
    add rsi, rax
    mov edi, [rsi + MD_COUNT]
    test edi, edi
    jnz .has
    inc r13d
.has:
    mov rbx, [rsi + MD_BOXES]
.box:
    test edi, edi
    jz .next
    xor ecx, ecx                     ; face
    xor r8d, r8d                     ; opaque texels
.face:
    mov eax, [rbx + MB_TW]
    mov edx, [rbx + MB_TH]
    cmp ecx, MF_RIGHT
    jb .size
    mov eax, [rbx + MB_TD]
    cmp ecx, MF_TOP
    jb .size
    mov eax, [rbx + MB_TW]
    mov edx, [rbx + MB_TD]
.size:
    imul eax, edx
    mov r9d, [rbx + MB_TEX + rcx * 4]
    lea r10, [mdl_texels]
    lea r10, [r10 + r9 * 4]
.texel:
    dec eax
    js .face_done
    mov edx, [r10 + rax * 4]
    test edx, edx
    jz .texel
    inc r8d
    cmp edx, 0x00FF00FF
    jne .texel
    inc r15d
    jmp .texel
.face_done:
    inc ecx
    cmp ecx, 6
    jb .face
    test r8d, r8d
    jnz .painted
    inc r14d
.painted:
    add rbx, MB_REC
    dec edi
    jmp .box
.next:
    inc r12d
    cmp r12d, NUM_MODELS
    jb .model
    xor edx, edx
    test r13d, r13d
    setz dl
    CHECK "all models have boxes"
    xor edx, edx
    test r14d, r14d
    setz dl
    CHECK "every box has a painted face"
    xor edx, edx
    test r15d, r15d
    setz dl
    CHECK "no art character without a palette colour"
    xor edx, edx
    cmp dword [mdl_nboxes], 256
    jae .full
    cmp dword [mdl_ntex], 98304 - 1024
    setb dl
.full:
    CHECK "box and texel pools have room"
    xor edx, edx
    cmp qword [mdl_player_arm], 0
    setne dl
    CHECK "the player's arm box is published"
    PROC_END

; ---------------------------------------------------------------- types
TEST test_models_types, "models: entity types map to models"
test_models_types:
    PROC_BEGIN
    xor ebx, ebx                     ; bad entries
    mov ecx, ET_ZOMBIE
.type:
    lea rax, [mdl_of_type]
    movzx eax, byte [rax + rcx]
    cmp eax, NUM_MODELS
    jb .ok
    inc ebx
.ok:
    inc ecx
    cmp ecx, ET_GIANT
    jbe .type
    lea rax, [mdl_of_type]
    cmp byte [rax + ET_ARROW], MDL_ARROW
    je .arrow
    inc ebx
.arrow:
    cmp byte [rax + ET_ITEM], MDL_NONE
    je .item
    inc ebx
.item:
    xor edx, edx
    test ebx, ebx
    setz dl
    CHECK "every mob and the arrow have a model"
    PROC_END

; ---------------------------------------------------------------- proportions
; the lowest and highest corner of model ecx at rest: xmm0 = min y, xmm1 = max
model_extent:
    PROC_BEGIN 32
    mov r12d, ecx
    mov dword LV(0), __float32__(1000.0)
    mov dword LV(4), __float32__(-1000.0)
    imul eax, r12d, MD_SIZE
    lea r8, [mdl_models]
    mov r13d, [r8 + rax + MD_COUNT]
    xor ebx, ebx
.box:
    cmp ebx, r13d
    jae .done
    mov ecx, r12d
    mov edx, ebx
    call box_of
    mov rcx, rax
    lea rdx, [anim]
    lea r8, [mat_a]
    call mdl_box_matrix
    test eax, eax
    jz .next
    xor ecx, ecx                     ; corner
.corner:
    movss xmm0, [mat_a + MX_T + 4]
%macro TERM 1
    bt ecx, %1
    jnc %%skip
    movss xmm1, [mat_a + MX_R + 12 + %1 * 4]
    mulss xmm1, [mat_a + MX_S + %1 * 4]
    addss xmm0, xmm1
%%skip:
%endmacro
    TERM 0
    TERM 1
    TERM 2
    movss xmm1, LV(0)
    minss xmm1, xmm0
    movss LV(0), xmm1
    movss xmm1, LV(4)
    maxss xmm1, xmm0
    movss LV(4), xmm1
    inc ecx
    cmp ecx, 8
    jb .corner
.next:
    inc ebx
    jmp .box
.done:
    movss xmm0, LV(0)
    movss xmm1, LV(4)
    PROC_END

TEST test_models_size, "models: feet on the ground, height near the entity box"
test_models_size:
    PROC_BEGIN 32
    call anim_clear
    mov ebx, ET_ZOMBIE
    xor r14d, r14d                   ; bad feet
    xor r15d, r15d                   ; bad heights
.type:
    lea rax, [mdl_of_type]
    movzx ecx, byte [rax + rbx]
    mov r12d, ecx
    call model_extent
    movss LV(0), xmm0
    movss LV(4), xmm1
    imul eax, ebx, ETY_SIZE
    add rax, [ety_rows_ptr]
    mov eax, [rax + ETY_H]
    mov LV(8), eax
    ; the giant's tolerance grows with it
    movss xmm2, [f_one_t]
    cmp ebx, ET_GIANT
    jne .feet
    movss xmm2, LV(8)
.feet:
    movss xmm0, LV(0)
    movss xmm1, [f_low]
    mulss xmm1, xmm2
    comiss xmm0, xmm1
    jb .bad_feet
    movss xmm1, [f_high]
    mulss xmm1, xmm2
    comiss xmm0, xmm1
    jbe .feet_ok
.bad_feet:
    inc r14d
    mov ecx, r12d
    call t_print_num
.feet_ok:
    movss xmm0, LV(4)
    movss xmm1, LV(8)
    mulss xmm1, [f_lo_h]
    comiss xmm0, xmm1
    jb .bad_height
    movss xmm1, LV(8)
    mulss xmm1, [f_hi_h]
    comiss xmm0, xmm1
    jbe .height_ok
.bad_height:
    inc r15d
    mov ecx, r12d
    call t_print_num
.height_ok:
    inc ebx
    cmp ebx, ET_GIANT
    jbe .type
    xor edx, edx
    test r14d, r14d
    setz dl
    CHECK "every mob stands on its feet"
    xor edx, edx
    test r15d, r15d
    setz dl
    CHECK "every mob is about as tall as its box"
    PROC_END

; ---------------------------------------------------------------- pose
; eax = number of 32-bit words of R and T that differ between mat_a and mat_b
mat_diff:
    xor eax, eax
    xor ecx, ecx
    lea r8, [mat_a]
    lea r9, [mat_b]
.word:
    mov edx, [r8 + rcx * 4]
    cmp edx, [r9 + rcx * 4]
    je .same
    inc eax
.same:
    inc ecx
    cmp ecx, 12
    jb .word
    ret

; eax = matrix difference of box edx of model ecx between a cleared record and
; the same with float [anim + r8] = r9d
pose_changes:
    PROC_BEGIN
    mov r12d, r8d
    mov r13d, r9d
    call box_of
    mov rbx, rax
    call anim_clear
    mov rcx, rbx
    lea rdx, [anim]
    lea r8, [mat_a]
    call mdl_box_matrix
    lea rax, [anim]
    mov [rax + r12], r13d
    mov dword [anim + MA_LIMBSPD], __float32__(1.0)
    mov rcx, rbx
    lea rdx, [anim]
    lea r8, [mat_b]
    call mdl_box_matrix
    call mat_diff
    PROC_END

; eax = boxes drawn of model ecx with MA_FLAGS = edx
visible_boxes:
    PROC_BEGIN
    mov r12d, ecx
    mov r14d, edx
    call anim_clear
    mov [anim + MA_FLAGS], r14d
    imul eax, r12d, MD_SIZE
    lea r8, [mdl_models]
    mov r13d, [r8 + rax + MD_COUNT]
    xor ebx, ebx
    xor esi, esi
.box:
    cmp ebx, r13d
    jae .done
    mov ecx, r12d
    mov edx, ebx
    call box_of
    mov rcx, rax
    lea rdx, [anim]
    lea r8, [mat_a]
    call mdl_box_matrix
    add esi, eax
    inc ebx
    jmp .box
.done:
    mov eax, esi
    PROC_END

TEST test_models_pose, "models: walking, head turns, shorn wool, armour slots"
test_models_pose:
    PROC_BEGIN
    mov ecx, MDL_PIG
    xor edx, edx                     ; a leg
    mov r8d, MA_LIMB
    mov r9d, __float32__(1.57)
    call pose_changes
    xor edx, edx
    test eax, eax
    setnz dl
    CHECK "the pig's legs swing"
    mov ecx, MDL_PLAYER
    mov edx, 4                       ; the head
    mov r8d, MA_HEADYAW
    mov r9d, __float32__(0.6)
    call pose_changes
    xor edx, edx
    test eax, eax
    setnz dl
    CHECK "the player's head turns"
    mov ecx, MDL_SPIDER
    mov edx, 7                       ; the first leg
    mov r8d, MA_LIMB
    mov r9d, __float32__(1.0)
    call pose_changes
    xor edx, edx
    test eax, eax
    setnz dl
    CHECK "the weaver's legs step"
    mov ecx, MDL_SHEEP
    xor edx, edx
    call visible_boxes
    mov ebx, eax
    mov ecx, MDL_SHEEP
    mov edx, MAF_SHORN
    call visible_boxes
    xor edx, edx
    cmp eax, ebx
    setb dl
    CHECK "a shorn ram loses its fleece"
    mov ecx, MDL_ARMOR0 + 2
    xor edx, edx
    call visible_boxes
    mov ebx, eax
    mov ecx, MDL_ARMOR0 + 2
    mov edx, MAF_HELMET
    call visible_boxes
    mov esi, eax
    mov ecx, MDL_ARMOR0 + 2
    mov edx, MAF_HELMET | MAF_CHEST | MAF_LEGS | MAF_BOOTS
    call visible_boxes
    xor edx, edx
    test ebx, ebx
    jnz .armour
    cmp esi, 1
    jne .armour
    cmp eax, 9
    sete dl
.armour:
    CHECK "armour shows only the worn slots"
    PROC_END

; ---------------------------------------------------------------- paintings
TEST test_models_paintings, "models: 19 paintings in the listed sizes"
test_models_paintings:
    PROC_BEGIN 16
    xor ebx, ebx                     ; size row
    xor r14d, r14d                   ; rows with a wrong count
.size:
    lea rax, [size_table]
    lea rcx, [rbx + rbx * 2]
    add rax, rcx
    mov r8b, [rax]
    mov r9b, [rax + 1]
    movzx r10d, byte [rax + 2]
    xor ecx, ecx
    xor edx, edx
.count:
    lea rax, [paint_info]
    cmp [rax + rcx * 8 + PI_W], r8b
    jne .other
    cmp [rax + rcx * 8 + PI_H], r9b
    jne .other
    inc edx
.other:
    inc ecx
    cmp ecx, PAINT_COUNT
    jb .count
    cmp edx, r10d
    je .right
    inc r14d
.right:
    inc ebx
    cmp ebx, 6
    jb .size
    xor edx, edx
    test r14d, r14d
    setz dl
    CHECK "seven 1x1, four 2x1, one 1x2, five 2x2, one 4x2, one 4x4"
    xor r12d, r12d                   ; painting
    xor r14d, r14d                   ; see-through texels
    xor r15d, r15d                   ; dull pictures
    mov dword LV(0), 0
.picture:
    lea rax, [paint_info]
    movzx ecx, byte [rax + r12 * 8 + PI_W]
    movzx edx, byte [rax + r12 * 8 + PI_H]
    mov esi, [rax + r12 * 8 + PI_OFF]
    imul ecx, edx
    shl ecx, 8                       ; texels
    lea rdi, [paint_texels]
    lea rdi, [rdi + rsi * 4]
    xor ebx, ebx
    xor r13d, r13d                   ; colour changes along the rows
.texel:
    mov eax, [rdi + rbx * 4]
    test eax, eax
    jnz .solid
    inc r14d
.solid:
    test ebx, ebx
    jz .first
    cmp eax, [rdi + rbx * 4 - 4]
    je .first
    inc r13d
.first:
    inc ebx
    cmp ebx, ecx
    jb .texel
    shr ecx, 3
    cmp r13d, ecx
    ja .lively
    inc r15d
.lively:
    cmp r14d, LV(0)                  ; name the first holed picture
    je .whole
    mov LV(0), r14d
    mov ecx, r12d
    call t_print_num
.whole:
    inc r12d
    cmp r12d, PAINT_COUNT
    jb .picture
    xor edx, edx
    test r14d, r14d
    setz dl
    CHECK "every picture is fully painted"
    xor edx, edx
    test r15d, r15d
    setz dl
    CHECK "no picture is a flat fill"
    xor edx, edx
    cmp dword [paint_ntex], 20480
    setbe dl
    CHECK "the pictures fit their pool"
    PROC_END

; ---------------------------------------------------------------- preview
sheet_clear:
    lea rax, [framebuf]
    xor edx, edx                     ; row
.row:
    mov r8d, edx
    shr r8d, 3
    mov r9d, 0x00a8c0d4
    mov r10d, r8d
    imul r10d, r10d, 0x00010101
    sub r9d, r10d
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

; draw the entry list at rcx
draw_sheet:
    PROC_BEGIN
    mov rbx, rcx
    call sheet_clear
    call mdl_preview_begin
.entry:
    cmp dword [rbx], -1
    je .done
    call anim_clear
    mov eax, [rbx + 16]
    mov [anim + MA_FLAGS], eax
    mov eax, [rbx + 20]
    mov [anim + MA_YAW], eax
    mov eax, [rbx + 24]
    mov [anim + MA_LIMB], eax
    mov eax, [rbx + 28]
    mov [anim + MA_LIMBSPD], eax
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
.done:
    PROC_END

; write framebuf as a BMP to path rcx
save_sheet:
    PROC_BEGIN 16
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

; every painting at twice its size
draw_paintings:
    PROC_BEGIN
    call sheet_clear
    xor ebx, ebx
.picture:
    lea rax, [paint_info]
    movzx r12d, byte [rax + rbx * 8 + PI_W]
    movzx r13d, byte [rax + rbx * 8 + PI_H]
    mov esi, [rax + rbx * 8 + PI_OFF]
    shl r12d, 4                      ; width
    shl r13d, 4
    lea rdi, [paint_texels]
    lea rdi, [rdi + rsi * 4]
    lea rax, [paint_at]
    movzx r14d, word [rax + rbx * 4]
    movzx r15d, word [rax + rbx * 4 + 2]
    xor edx, edx                     ; y
.py:
    xor ecx, ecx                     ; x
.px:
    mov eax, edx
    imul eax, r12d
    add eax, ecx
    mov r8d, [rdi + rax * 4]
    lea eax, [r15 + rdx * 2]
    imul eax, eax, SCR_W
    lea eax, [rax + rcx * 2]
    add eax, r14d
    lea r9, [framebuf]
    mov [r9 + rax * 4], r8d
    mov [r9 + rax * 4 + 4], r8d
    mov [r9 + rax * 4 + SCR_W * 4], r8d
    mov [r9 + rax * 4 + SCR_W * 4 + 4], r8d
    inc ecx
    cmp ecx, r12d
    jb .px
    inc edx
    cmp edx, r13d
    jb .py
    inc ebx
    cmp ebx, PAINT_COUNT
    jb .picture
    PROC_END

TEST test_models_preview, "models: the preview draws every model"
test_models_preview:
    PROC_BEGIN
    xor ebx, ebx                     ; model
    xor r12d, r12d                   ; models that drew nothing
.model:
    call sheet_clear
    call mdl_preview_begin
    call anim_clear
    mov dword [anim + MA_FLAGS], MAF_HELMET | MAF_CHEST | MAF_LEGS | MAF_BOOTS
    mov ecx, ebx
    mov edx, 320
    mov r8d, 300
    mov r9d, 100
    cmp ebx, MDL_GIANT
    jne .scale
    mov r9d, 20
.scale:
    lea rax, [anim]
    mov [rsp + 32], rax
    call mdl_preview
    ; pixels that no longer look like the background
    xor ecx, ecx                     ; changed
    xor edx, edx                     ; row
.row:
    mov eax, edx
    imul eax, eax, SCR_W
    lea r8, [framebuf]
    lea r8, [r8 + rax * 4]
    mov r9d, [r8]                    ; this row's background
    xor eax, eax
.col:
    cmp [r8 + rax * 4], r9d
    je .same
    inc ecx
.same:
    inc eax
    cmp eax, SCR_W
    jb .col
    inc edx
    cmp edx, SCR_H
    jb .row
    cmp ecx, 20
    jae .drawn
    inc r12d
    mov ecx, ebx
    call t_print_num
.drawn:
    inc ebx
    cmp ebx, NUM_MODELS
    jb .model
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "every model shows on screen"

    lea rcx, [env_sheet]
    lea rdx, [env_value]
    mov r8d, 16
    call GetEnvironmentVariableA
    test eax, eax
    jz .done
%macro SHEET 2
    lea rcx, [%1]
    call draw_sheet
    lea rcx, [%2]
    call save_sheet
%endmacro
    SHEET sheet_a, path_a
    SHEET sheet_b, path_b
    SHEET sheet_c, path_c
    SHEET sheet_d, path_d
    call draw_paintings
    lea rcx, [path_p]
    call save_sheet
.done:
    PROC_END
