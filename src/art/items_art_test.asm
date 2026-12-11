; Blockcraft ASM - tests of the item icons. Owner: P06 ART-ITEMS.
; "items_art: icons draw" also leaves build/p06_items.bmp for review: every
; icon as draw_item_icon shows it, and a real hotbar of nine items.
%include "testlib.inc"

extern CreateFileA, WriteFile, CloseHandle

%define IAT_SLOT_BG   0x00606468         ; the hotbar's slot colour (hud.asm)
%define IAT_COLS      18
%define IAT_CELL      34
%define IAT_LEFT      14
%define IAT_TOP       36

TEST iat_filled, "items_art: every item has an icon with colours of its own"
TEST iat_distinct, "items_art: no two items look the same"
TEST iat_shapes, "items_art: a tool or armour shape is the same in every material"
TEST iat_draw, "items_art: icons draw"

section .rdata align=16
iat_path:      db "build/p06_items.bmp", 0
; groups of ids whose silhouettes must match; each group ends with 0
iat_groups:
    dw 268, 272, 267, 276, 283, 0        ; swords: wood stone iron diamond gold
    dw 269, 273, 256, 277, 284, 0        ; shovels
    dw 270, 274, 257, 278, 285, 0        ; pickaxes
    dw 271, 275, 258, 279, 286, 0        ; axes
    dw 290, 291, 292, 293, 294, 0        ; hoes
    dw 306, 310, 314, 0                  ; helmets: iron diamond gold
    dw 307, 311, 315, 0                  ; chestplates
    dw 308, 312, 316, 0                  ; leggings
    dw 309, 313, 317, 0                  ; boots
    dw 0
iat_hotbar:
    dw 270, 272, 258, 277, 261, 262, 297, 326, 322
align 4
iat_bmp:
    db "BM"
    dd 54 + SCR_W * SCR_H * 4
    dw 0, 0
    dd 54
    dd 40, SCR_W, -SCR_H
    dw 1, 32
    dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0

section .text

; rax = first texel of item id ecx. leaf
iat_tile:
    mov eax, ecx
    sub eax, I_FIRST
    shl eax, 10                          ; 256 texels of 4 bytes
    lea rcx, [item_tiles]
    add rax, rcx
    ret

iat_filled:
    PROC_BEGIN
    mov ebx, I_FIRST                     ; id
    mov r14d, 1                          ; all filled
    mov r15d, 1                          ; all letters had a colour
.item:
    mov ecx, ebx
    call iat_tile
    xor ecx, ecx                         ; texel
    xor edx, edx                         ; painted texels
.texel:
    mov r8d, [rax + rcx * 4]
    test r8d, r8d
    jz .next
    inc edx
    cmp r8d, 0x00FF00FF
    jne .next
    xor r15d, r15d
.next:
    inc ecx
    cmp ecx, 256
    jb .texel
    sub edx, 24                          ; 24..220 texels: a shape, not a blank
    cmp edx, 220 - 24                    ; or a filled square
    jbe .good
    xor r14d, r14d
.good:
    inc ebx
    cmp ebx, I_LAST
    jbe .item
    mov edx, r14d
    CHECK "items_art: all 72 icons are drawn"
    mov edx, r15d
    CHECK "items_art: no letter without a colour"
    PROC_END

iat_distinct:
    PROC_BEGIN
    mov r14d, 1
    mov ebx, I_FIRST
.first:
    lea r12d, [rbx + 1]
.second:
    cmp r12d, I_LAST
    ja .done_first
    mov ecx, ebx
    call iat_tile
    mov rsi, rax
    mov ecx, r12d
    call iat_tile
    mov rdi, rax
    mov ecx, 256
    repe cmpsd
    jne .differ
    xor r14d, r14d
.differ:
    inc r12d
    jmp .second
.done_first:
    inc ebx
    cmp ebx, I_LAST
    jb .first
    mov edx, r14d
    CHECK "items_art: all 72 icons differ"
    PROC_END

iat_shapes:
    PROC_BEGIN
    mov r14d, 1
    lea rbx, [iat_groups]
.group:
    movzx r12d, word [rbx]               ; the reference id of the group
    test r12d, r12d
    jz .done
.member:
    add rbx, 2
    movzx r13d, word [rbx]
    test r13d, r13d
    jz .group_end
    mov ecx, r12d
    call iat_tile
    mov rsi, rax
    mov ecx, r13d
    call iat_tile
    mov rdi, rax
    xor ecx, ecx
.texel:
    cmp dword [rsi + rcx * 4], 0
    sete al
    cmp dword [rdi + rcx * 4], 0
    sete dl
    cmp al, dl
    je .same
    xor r14d, r14d
.same:
    inc ecx
    cmp ecx, 256
    jb .texel
    jmp .member
.group_end:
    add rbx, 2
    jmp .group
.done:
    mov edx, r14d
    CHECK "items_art: silhouettes match across materials"
    PROC_END

; LV(0) written count, LV(16..87) saved hotbar
iat_draw:
    PROC_BEGIN 96
    mov dword [rsp + 32], 0x00303438
    xor ecx, ecx
    xor edx, edx
    mov r8d, SCR_W
    mov r9d, SCR_H
    call fill_rect

    xor ebx, ebx                         ; item index
    mov r15d, 1                          ; every icon visible
.cell:
    mov eax, ebx
    xor edx, edx
    mov ecx, IAT_COLS
    div ecx                              ; eax row, edx column
    imul r12d, edx, IAT_CELL
    add r12d, IAT_LEFT
    imul r13d, eax, IAT_CELL
    add r13d, IAT_TOP
    mov dword [rsp + 32], IAT_SLOT_BG
    mov ecx, r12d
    mov edx, r13d
    mov r8d, 32
    mov r9d, 32
    call fill_rect
    mov ecx, r12d
    mov edx, r13d
    lea r8d, [rbx + I_FIRST]
    call draw_item_icon
    ; some pixel of the cell is no longer the slot colour
    xor r14d, r14d                       ; changed pixels
    xor edx, edx                         ; y
.row:
    lea eax, [r13 + rdx]
    imul eax, eax, SCR_W
    add eax, r12d
    lea r8, [framebuf]
    lea r8, [r8 + rax * 4]
    xor ecx, ecx
.pixel:
    cmp dword [r8 + rcx * 4], IAT_SLOT_BG
    je .next
    inc r14d
.next:
    inc ecx
    cmp ecx, 32
    jb .pixel
    inc edx
    cmp edx, 32
    jb .row
    cmp r14d, 96                         ; 24 texels at twice the size
    jae .visible
    xor r15d, r15d
.visible:
    inc ebx
    cmp ebx, NUM_ITEMS
    jb .cell
    mov edx, r15d
    CHECK "items_art: every icon is visible in a slot"

    ; the real hotbar with nine items, then put the player's back
    lea rsi, [inv_main]
    xor ebx, ebx
.save:
    mov rax, [rsi + rbx * 8]
    mov LV(16 + rbx * 8), rax
    lea rcx, [iat_hotbar]
    movzx eax, word [rcx + rbx * 2]
    mov word [rsi + rbx * STACK_SIZE + ST_ID], ax
    mov byte [rsi + rbx * STACK_SIZE + ST_COUNT], 1
    mov word [rsi + rbx * STACK_SIZE + ST_DMG], 0
    inc ebx
    cmp ebx, INV_HOTBAR
    jb .save
    mov r12d, [slot]
    mov dword [slot], 0
    mov dword [name_timer], 0
    xorps xmm0, xmm0
    call draw_hud
    mov [slot], r12d
    lea rsi, [inv_main]
    xor ebx, ebx
.restore:
    mov rax, LV(16 + rbx * 8)
    mov [rsi + rbx * 8], rax
    inc ebx
    cmp ebx, INV_HOTBAR
    jb .restore

    ; the review picture (not a check: the folder may be elsewhere)
    lea rcx, [iat_path]
    mov edx, 0x40000000                  ; GENERIC_WRITE
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp + 32], 2              ; CREATE_ALWAYS
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .done
    mov rbx, rax
    mov rcx, rbx
    lea rdx, [iat_bmp]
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
