; Blockcraft ASM - tests of the container screens and the sign editor.
; Owner: P23 CONTAINERS. With the environment variable BC_UISHOTS set, the
; last test also writes a picture of every screen to build\ui_*.bmp.
%include "testlib.inc"
%include "ui/containers.inc"

extern CreateFileA, WriteFile, CloseHandle, GetEnvironmentVariableA

%define SEED 12345

; click a slot (kind SK_*, index) with button 1 or 2
%macro CLICK 3
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    call cx_click
%endmacro

; press and release at screen pixel (x, y)
%macro POINT 3
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    call cx_point
%endmacro

; edx = 1 if stack %1 holds item %2, %3 of it (0, 0: empty)
%macro HOLDS 3
    lea rcx, [%1]
    mov edx, %2
    mov r8d, %3
    call cx_holds
%endmacro

%macro PUT 4                             ; stack, id, count, damage
    lea rcx, [%1]
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call inv_set
%endmacro

%macro IS 2                              ; edx = 1 if qword %1 == address %2
    xor edx, edx
    lea rax, [%2]
    cmp [%1], rax
    sete dl
%endmacro

%macro EQ 2                              ; edx = 1 if dword %1 == %2
    xor edx, edx
    cmp dword %1, %2
    sete dl
%endmacro

TEST cx_t_open,    "containers: the inventory key opens and closes the inventory"
TEST cx_t_clicks,  "containers: left and right clicks move stacks"
TEST cx_t_craft,   "containers: 2x2 crafting, armour slots, closing"
TEST cx_t_bench,   "containers: the crafting table screen"
TEST cx_t_furnace, "containers: the furnace screen"
TEST cx_t_chest,   "containers: single and large chest screens"
TEST cx_t_sign,    "containers: the sign editor"
TEST cx_t_flush,   "containers: nothing is lost on quit or death"
TEST cx_t_shots,   "containers: screenshots (only with BC_UISHOTS set)"

section .rdata
s_env:      db "BC_UISHOTS", 0
s_inv:      db "build/ui_inventory.bmp", 0
s_bench:    db "build/ui_bench.bmp", 0
s_furn:     db "build/ui_furnace.bmp", 0
s_chest:    db "build/ui_chest.bmp", 0
s_large:    db "build/ui_large_chest.bmp", 0
s_sign:     db "build/ui_sign.bmp", 0
s_typed:    db "Welcome", 13, "to", 13, "Blockcraft", 0
align 2
bmp_head:   db "BM"
            dd 54 + SCR_W * SCR_H * 4
            dw 0, 0
            dd 54
            dd 40, SCR_W, -SCR_H
            dw 1, 32
            dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0

section .bss
alignb 16
cx_ent:       resb ENT_SIZE
cx_real:      resq 1                     ; the real inv_spawn_fn
cx_id:        resd 1                     ; last thing thrown
cx_count:     resd 1
cx_calls:     resd 1
cx_bx:        resd 1                     ; the block under test
cx_by:        resd 1
cx_bz:        resd 1

section .text

; ---------------------------------------------------------------- helpers
; stands in for itement_spawn: records what was thrown
cx_spawn:
    mov [cx_id], ecx
    mov [cx_count], edx
    inc dword [cx_calls]
    lea rax, [cx_ent]
    ret

cx_no_spawn:
    xor eax, eax
    ret

cx_click:
    PROC_BEGIN
    mov ebx, r8d
    call containers_slot_xy
    cmp eax, -1
    je .done
    mov ecx, eax
    mov r8d, ebx
    call cx_point
.done:
    PROC_END

cx_point:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov ebx, r8d
    mov r9d, 1
    call ui_mouse
    mov ecx, r12d
    mov edx, r13d
    mov r8d, ebx
    xor r9d, r9d
    call ui_mouse
    PROC_END

cx_holds:
    xor eax, eax
    cmp [rcx + ST_ID], dx
    jne .no
    cmp [rcx + ST_COUNT], r8b
    jne .no
    mov eax, 1
.no:
    mov edx, eax
    ret

; a small world with an empty inventory and the recorder in place; the block
; under test is two east of the spawn point, on stone, in open air
cx_begin:
    PROC_BEGIN
    mov rax, [inv_spawn_fn]
    mov [cx_real], rax
    mov ecx, SEED
    mov edx, 2
    call t_world
    call inv_clear
    lea rax, [cx_spawn]
    mov [inv_spawn_fn], rax
    mov dword [cx_calls], 0
    mov eax, [spawn_x]
    add eax, 2
    mov [cx_bx], eax
    mov eax, [spawn_y]
    inc eax
    mov [cx_by], eax
    mov eax, [spawn_z]
    mov [cx_bz], eax
    xor ebx, ebx                     ; clear room: three layers of three
.air:
    mov eax, ebx
    xor edx, edx
    mov ecx, 3
    div ecx                          ; eax = layer, edx = along z
    mov r8d, [cx_bz]
    add r8d, edx
    mov edx, [cx_by]
    add edx, eax
    mov ecx, [cx_bx]
    xor r9d, r9d
    call set_block
    inc ebx
    cmp ebx, 9
    jb .air
    xor ebx, ebx                     ; and a stone floor
.floor:
    mov ecx, [cx_bx]
    mov edx, [cx_by]
    dec edx
    mov r8d, [cx_bz]
    add r8d, ebx
    mov r9d, B_STONE
    call set_block
    inc ebx
    cmp ebx, 3
    jb .floor
    PROC_END

; set block ecx at the block under test, moved edx along z
cx_set:
    sub rsp, 40
    mov r9d, ecx
    mov r8d, [cx_bz]
    add r8d, edx
    mov ecx, [cx_bx]
    mov edx, [cx_by]
    call set_block
    add rsp, 40
    ret

; right click the block under test (its BR_USE); eax = what it returned
cx_use:
    PROC_BEGIN
    mov ecx, [cx_bx]
    mov edx, [cx_by]
    mov r8d, [cx_bz]
    call get_block
    BLK_ROW rax, rax
    mov rbx, [rax + BR_USE]
    xor eax, eax
    test rbx, rbx
    jz .done
    mov ecx, [cx_bx]
    mov edx, [cx_by]
    mov r8d, [cx_bz]
    call rbx
.done:
    PROC_END

; the coordinates of the block under test as arguments
%macro AT_BLOCK 0
    mov ecx, [cx_bx]
    mov edx, [cx_by]
    mov r8d, [cx_bz]
%endmacro

cx_done:
    sub rsp, 40
    call ui_close_all
    call inv_clear
    mov rax, [cx_real]
    mov [inv_spawn_fn], rax
    add rsp, 40
    ret

; ---------------------------------------------------------------- tests
cx_t_open:
    PROC_BEGIN
    call cx_begin
    SEND WM_KEYDOWN, 'W'
    SEND WM_KEYDOWN, 'E'
    RUN 1
    IS ui_screen, screen_inventory
    CHECK "I opens the inventory"
    EQ [game_paused], 0
    CHECK "the inventory does not pause"
    xor edx, edx
    cmp byte [keys + 'W'], 0
    sete dl
    CHECK "a held movement key is released"
    SEND WM_KEYUP, 'E'
    RUN 2
    IS ui_screen, screen_inventory
    CHECK "it stays open"
    mov dword [slot], 0
    SEND WM_KEYDOWN, '5'
    RUN 1
    EQ [slot], 0
    CHECK "number keys do not reach the game"
    SEND WM_KEYDOWN, 'E'
    RUN 1
    EQ [ui_depth], 0
    CHECK "I closes it and does not open it again"
    SEND WM_KEYUP, 'E'
    SEND WM_KEYDOWN, 'E'
    RUN 1
    IS ui_screen, screen_inventory
    CHECK "it opens again"
    SEND WM_KEYDOWN, VK_ESCAPE
    EQ [ui_depth], 0
    CHECK "Esc closes it"
    call cx_done
    PROC_END

cx_t_clicks:
    PROC_BEGIN
    call cx_begin
    PUT inv_main, B_PLANKS, 10, 0
    lea rcx, [screen_inventory]
    call ui_open
    CLICK SK_MAIN, 0, 1
    HOLDS inv_cursor, B_PLANKS, 10
    CHECK "left click picks up the stack"
    HOLDS inv_main, 0, 0
    CHECK "the slot is left empty"
    CLICK SK_MAIN, 10, 1
    HOLDS inv_main + 10 * STACK_SIZE, B_PLANKS, 10
    CHECK "left click puts it all down"
    CLICK SK_MAIN, 10, 2
    HOLDS inv_cursor, B_PLANKS, 5
    CHECK "right click takes half"
    CLICK SK_MAIN, 11, 2
    HOLDS inv_main + 11 * STACK_SIZE, B_PLANKS, 1
    CHECK "right click places one"
    HOLDS inv_cursor, B_PLANKS, 4
    CHECK "and keeps the rest"
    CLICK SK_MAIN, 11, 1
    HOLDS inv_main + 11 * STACK_SIZE, B_PLANKS, 5
    CHECK "left click merges equal stacks"
    PUT inv_main + 12 * STACK_SIZE, B_DIRT, 3, 0
    CLICK SK_MAIN, 11, 1
    CLICK SK_MAIN, 12, 1
    HOLDS inv_main + 12 * STACK_SIZE, B_PLANKS, 5
    CHECK "left click on another item puts the held one down"
    HOLDS inv_cursor, B_DIRT, 3
    CHECK "and picks that one up"
    ; the window is x 136..503, y 14..356
    POINT 150, 18, 1
    HOLDS inv_cursor, B_DIRT, 3
    CHECK "a click on the window between slots keeps the stack"
    POINT 40, 100, 2
    HOLDS inv_cursor, B_DIRT, 2
    CHECK "right click outside throws one"
    EQ [cx_count], 1
    CHECK "one was thrown"
    POINT 600, 100, 1
    HOLDS inv_cursor, 0, 0
    CHECK "left click outside throws the stack"
    EQ [cx_count], 2
    CHECK "two were thrown"
    call cx_done
    PROC_END

cx_t_craft:
    PROC_BEGIN
    call cx_begin
    PUT inv_main, B_LOG, 3, 0
    lea rcx, [screen_inventory]
    call ui_open
    CLICK SK_MAIN, 0, 1
    CLICK SK_GRID, 0, 2
    HOLDS inv_craft_out, B_PLANKS, 4
    CHECK "a log in the grid shows four planks"
    CLICK SK_RESULT, 0, 1
    HOLDS inv_cursor, B_LOG, 2
    CHECK "the result does not mix with another held item"
    HOLDS inv_craft, B_LOG, 1
    CHECK "and the ingredients stay"
    CLICK SK_GRID, 0, 1              ; 2 held onto 1 in the grid
    HOLDS inv_craft, B_LOG, 3
    CHECK "the grid takes a merged stack"
    CLICK SK_RESULT, 0, 1
    HOLDS inv_cursor, B_PLANKS, 4
    CHECK "a click on the result takes it"
    CLICK SK_RESULT, 0, 1
    HOLDS inv_cursor, B_PLANKS, 8
    CHECK "another click adds to the held stack"
    HOLDS inv_craft, B_LOG, 1
    CHECK "each take uses one ingredient"
    CLICK SK_RESULT, 0, 2
    HOLDS inv_cursor, B_PLANKS, 12
    CHECK "right click on the result takes it too"
    HOLDS inv_craft_out, 0, 0
    CHECK "the empty grid shows no result"
    CLICK SK_MAIN, 1, 1

    PUT inv_main + 3 * STACK_SIZE, I_IRON_HELMET, 1, 0
    CLICK SK_MAIN, 3, 1
    CLICK SK_ARMOR, 1, 1
    HOLDS inv_cursor, I_IRON_HELMET, 1
    CHECK "a helmet does not go on the chest"
    CLICK SK_ARMOR, 0, 1
    HOLDS inv_armor, I_IRON_HELMET, 1
    CHECK "it goes on the head"
    xor edx, edx
    cmp dword [p_armor_pts], 0
    seta dl
    CHECK "and counts as armour"

    PUT inv_main + 4 * STACK_SIZE, B_LOG, 1, 0
    CLICK SK_MAIN, 4, 1
    CLICK SK_GRID, 3, 1
    HOLDS inv_craft_out, B_PLANKS, 4
    CHECK "any grid cell crafts planks"
    CLICK SK_MAIN, 1, 1              ; pick the planks up again
    mov dword [cx_calls], 0
    SEND WM_KEYDOWN, VK_ESCAPE
    HOLDS inv_craft + 3 * STACK_SIZE, 0, 0
    CHECK "closing empties the grid"
    HOLDS inv_craft_out, 0, 0
    CHECK "and the result"
    HOLDS inv_cursor, 0, 0
    CHECK "and the mouse"
    EQ [cx_calls], 2
    CHECK "both stacks are thrown out"
    HOLDS inv_armor, I_IRON_HELMET, 1
    CHECK "armour stays on"

    ; no room for an item entity: closing keeps the items
    lea rax, [cx_no_spawn]
    mov [inv_spawn_fn], rax
    PUT inv_main, B_DIRT, 7, 0
    lea rcx, [screen_inventory]
    call ui_open
    CLICK SK_MAIN, 0, 1
    SEND WM_KEYDOWN, VK_ESCAPE
    HOLDS inv_cursor, 0, 0
    CHECK "nothing stays on the mouse"
    mov ecx, B_DIRT
    call inv_count
    xor edx, edx
    cmp eax, 7
    sete dl
    CHECK "the stack is back in the inventory"
    call cx_done
    PROC_END

cx_t_bench:
    PROC_BEGIN
    call cx_begin
    mov ecx, B_WORKBENCH
    xor edx, edx
    call cx_set
    call cx_use
    xor edx, edx
    cmp eax, 1
    sete dl
    CHECK "using the crafting table is handled"
    IS ui_screen, screen_bench
    CHECK "and opens its screen"
    PUT inv_cursor, B_PLANKS, 3, 0
    CLICK SK_GRID, 0, 2
    CLICK SK_GRID, 1, 2
    CLICK SK_GRID, 2, 2
    PUT inv_cursor, I_STICK, 2, 0
    CLICK SK_GRID, 4, 2
    CLICK SK_GRID, 7, 2
    HOLDS craft_out, I_WOOD_PICK, 1
    CHECK "three planks over two sticks show a wooden pickaxe"
    CLICK SK_RESULT, 0, 1
    HOLDS inv_cursor, I_WOOD_PICK, 1
    CHECK "it is taken"
    HOLDS craft_grid + 4 * STACK_SIZE, 0, 0
    CHECK "the ingredients are used up"
    PUT craft_grid + 8 * STACK_SIZE, B_DIRT, 2, 0
    mov dword [cx_calls], 0
    SEND WM_KEYDOWN, 'E'
    EQ [ui_depth], 0
    CHECK "I closes the crafting table"
    HOLDS craft_grid + 8 * STACK_SIZE, 0, 0
    CHECK "its grid is emptied"
    EQ [cx_calls], 2
    CHECK "grid and mouse are thrown out"
    call cx_done
    PROC_END

cx_t_furnace:
    PROC_BEGIN
    call cx_begin
    mov ecx, B_FURNACE
    xor edx, edx
    call cx_set
    call cx_use
    IS ui_screen, screen_furnace
    CHECK "using a furnace opens its screen"
    PUT inv_cursor, B_IRON_ORE, 2, 0
    CLICK SK_FIN, 0, 1
    PUT inv_cursor, I_COAL, 1, 0
    CLICK SK_FUEL, 0, 1
    AT_BLOCK
    call tileents_furnace
    mov rbx, rax
    HOLDS rbx, B_IRON_ORE, 2
    CHECK "the ore is in the input"
    HOLDS rbx + 8, I_COAL, 1
    CHECK "the coal is in the fuel slot"
    RUN 60
    xorps xmm0, xmm0
    call ui_draw
    AT_BLOCK
    call get_block
    xor edx, edx
    cmp eax, B_FURNACE_LIT
    sete dl
    CHECK "it burns while the screen is open"
    RUN 460
    CLICK SK_FOUT, 0, 1
    HOLDS inv_cursor, I_IRON_INGOT, 1
    CHECK "the ingot is taken from the output"
    CLICK SK_FOUT, 0, 1
    HOLDS inv_cursor, I_IRON_INGOT, 1
    CHECK "an empty output gives and takes nothing"
    AT_BLOCK
    call tileents_furnace
    HOLDS rax + 16, 0, 0
    CHECK "the output is empty"
    mov dword [cx_calls], 0
    mov ecx, B_AIR
    xor edx, edx
    call cx_set
    RUN 4
    EQ [ui_depth], 0
    CHECK "the screen closes when the furnace is gone"
    HOLDS inv_cursor, 0, 0
    CHECK "the held ingot is thrown out"
    EQ [cx_id], I_IRON_INGOT
    CHECK "as an ingot"
    call cx_done
    PROC_END

; eax = 1 if the open screen has slot ecx, edx
cx_has_slot:
    sub rsp, 40
    call containers_slot_xy
    cmp eax, -1
    setne al
    movzx eax, al
    add rsp, 40
    ret

cx_t_chest:
    PROC_BEGIN
    call cx_begin
    mov ecx, B_CHEST
    xor edx, edx
    call cx_set
    call cx_use
    IS ui_screen, screen_chest
    CHECK "using a chest opens its screen"
    mov ecx, SK_CHEST
    mov edx, 26
    call cx_has_slot
    mov edx, eax
    CHECK "27 chest slots"
    mov ecx, SK_CHEST
    mov edx, 27
    call cx_has_slot
    mov edx, eax
    xor edx, 1
    CHECK "and no more"
    PUT inv_main, B_COBBLE, 20, 0
    CLICK SK_MAIN, 0, 1
    CLICK SK_CHEST, 5, 2
    CLICK SK_CHEST, 6, 1
    AT_BLOCK
    call tileents_chest
    mov rbx, rax
    HOLDS rbx + 5 * STACK_SIZE, B_COBBLE, 1
    CHECK "one cobblestone in chest slot 5"
    HOLDS rbx + 6 * STACK_SIZE, B_COBBLE, 19
    CHECK "the rest in slot 6"

    mov ecx, B_CHEST                 ; a neighbour: now a large chest
    mov edx, 1
    call cx_set
    xorps xmm0, xmm0
    call ui_draw
    PUT inv_main + STACK_SIZE, B_DIRT, 4, 0
    CLICK SK_MAIN, 1, 1
    CLICK SK_CHEST, 53, 1
    AT_BLOCK
    call tileents_chest
    mov rbx, rax
    mov rsi, rdx
    xor edx, edx
    test rsi, rsi
    setnz dl
    CHECK "the pair has two halves"
    HOLDS rbx + 6 * STACK_SIZE, B_COBBLE, 19
    CHECK "the first half keeps its place"
    HOLDS rsi + 26 * STACK_SIZE, B_DIRT, 4
    CHECK "slot 53 is the end of the second half"
    mov ecx, SK_MAIN
    mov edx, 8
    call containers_slot_xy
    xor ecx, ecx
    cmp edx, SCR_H - 16
    setle cl
    mov edx, ecx
    CHECK "the large chest screen fits"

    mov ecx, B_AIR
    xor edx, edx
    call cx_set
    RUN 4
    EQ [ui_depth], 0
    CHECK "the screen closes when the chest is gone"
    call cx_done
    PROC_END

; edx = 1 if the sign row at rcx equals the string rdx
%macro ROW_IS 2                          ; row, string
    [section .rdata]
    %%s: db %2, 0
    __?SECT?__
    lea rcx, [rsi + %1 * 16]
    lea rdx, [%%s]
    call str_equal
    mov edx, eax
%endmacro

; type the characters of string rcx as WM_CHAR messages
cx_type:
    PROC_BEGIN
    mov rbx, rcx
.next:
    movzx edx, byte [rbx]
    test edx, edx
    jz .done
    mov ecx, WM_CHAR
    call t_send
    inc rbx
    jmp .next
.done:
    PROC_END

cx_t_sign:
    PROC_BEGIN
    call cx_begin
    mov ecx, B_SIGN
    xor edx, edx
    call cx_set
    AT_BLOCK
    call tileents_sign_edit
    IS ui_screen, screen_sign
    CHECK "a placed sign opens the editor"
    EQ [game_paused], 1
    CHECK "which pauses the game"
    SEND WM_CHAR, 'H'
    SEND WM_CHAR, 'i'
    SEND WM_CHAR, 9                  ; not a character of a sign
    SEND WM_CHAR, 13
    mov esi, 20
.long:
    SEND WM_CHAR, 'a'
    dec esi
    jnz .long
    SEND WM_CHAR, 8
    SEND WM_KEYDOWN, VK_DOWN
    SEND WM_CHAR, 'c'
    SEND WM_KEYDOWN, VK_UP
    SEND WM_KEYDOWN, VK_UP
    SEND WM_CHAR, '!'
    SEND WM_KEYDOWN, VK_UP
    SEND WM_CHAR, 'z'
    SEND WM_CHAR, 8
    SEND WM_CHAR, 8                  ; on an empty line
    xorps xmm0, xmm0
    call ui_draw
    SEND WM_KEYDOWN, 'E'
    IS ui_screen, screen_sign
    CHECK "I does not close the editor"
    SEND WM_KEYDOWN, VK_ESCAPE
    EQ [ui_depth], 0
    CHECK "Esc closes it"
    EQ [game_paused], 0
    CHECK "the game goes on"
    AT_BLOCK
    call tileents_sign_text
    mov rsi, rax
    xor edx, edx
    test rsi, rsi
    setnz dl
    CHECK "the sign has text"
    ROW_IS 0, "Hi!"
    CHECK "first line"
    ROW_IS 1, "aaaaaaaaaaaaaa"
    CHECK "a line stops at 15, backspace takes one"
    ROW_IS 2, "c"
    CHECK "Down moves to the third line"
    ROW_IS 3, ""
    CHECK "the fourth line is empty"

    AT_BLOCK
    call tileents_sign_edit
    SEND WM_CHAR, '?'
    POINT 320, 272, 1                ; the Done button
    EQ [ui_depth], 0
    CHECK "the Done button closes it"
    AT_BLOCK
    call tileents_sign_text
    mov rsi, rax
    ROW_IS 0, "Hi!?"
    CHECK "editing again starts from the stored text"
    call cx_done
    PROC_END

cx_t_flush:
    PROC_BEGIN
    call cx_begin
    lea rcx, [screen_bench]
    call ui_open
    PUT craft_grid, B_PLANKS, 6, 0
    PUT inv_cursor, I_STICK, 3, 0
    mov dword [cx_calls], 0
    call containers_flush
    mov ecx, B_PLANKS
    call inv_count
    mov ebx, eax
    mov ecx, I_STICK
    call inv_count
    xor edx, edx
    cmp ebx, 6
    jne .no
    cmp eax, 3
    sete dl
.no:
    CHECK "grid and mouse go back into the inventory"
    HOLDS craft_grid, 0, 0
    CHECK "the grid is empty"
    HOLDS inv_cursor, 0, 0
    CHECK "the mouse is empty"
    EQ [cx_calls], 0
    CHECK "nothing is thrown"
    call ui_close_all

    lea rcx, [screen_inventory]
    call ui_open
    mov dword [p_dead], 1
    RUN 4
    xor edx, edx
    lea rax, [screen_inventory]
    cmp [ui_screen], rax
    setne dl
    CHECK "death closes the screen"
    mov dword [p_dead], 0
    call cx_done
    PROC_END

; ---------------------------------------------------------------- pictures
; draw the world and the open screen and write framebuf to the BMP rcx
cx_shot:
    PROC_BEGIN 16
    mov rbx, rcx
    call render_frame
    xorps xmm0, xmm0
    call draw_hud
    xorps xmm0, xmm0
    call ui_draw
    mov rcx, rbx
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

; rest the pointer on a slot
%macro HOVER 2                           ; slot kind, index
    mov ecx, %1
    mov edx, %2
    call containers_slot_xy
    mov ecx, eax
    xor r8d, r8d
    xor r9d, r9d
    call ui_mouse
%endmacro

cx_t_shots:
    PROC_BEGIN 16
    lea rcx, [s_env]
    lea rdx, LV(0)
    mov r8d, 16
    call GetEnvironmentVariableA
    test eax, eax
    jz .skip
    call cx_begin
    mov dword [yaw], __float32__(-1.57)
    mov dword [pitch], __float32__(-0.25)

    PUT inv_main, I_WOOD_PICK, 1, 12
    PUT inv_main + 1 * STACK_SIZE, I_IRON_SWORD, 1, 90
    PUT inv_main + 2 * STACK_SIZE, B_TORCH, 64, 0
    PUT inv_main + 3 * STACK_SIZE, I_BREAD, 1, 0
    PUT inv_main + 4 * STACK_SIZE, B_COBBLE, 37, 0
    PUT inv_main + 8 * STACK_SIZE, I_BUCKET, 1, 0
    PUT inv_main + 9 * STACK_SIZE, B_PLANKS, 12, 0
    PUT inv_main + 10 * STACK_SIZE, I_COAL, 9, 0
    PUT inv_main + 11 * STACK_SIZE, B_LOG, 5, 0
    PUT inv_main + 12 * STACK_SIZE, B_OBSIDIAN, 3, 0
    PUT inv_main + 17 * STACK_SIZE, I_ARROW, 22, 0
    PUT inv_main + 22 * STACK_SIZE, B_GLASS, 2, 0
    PUT inv_main + 30 * STACK_SIZE, I_DIAMOND, 7, 0
    PUT inv_main + 35 * STACK_SIZE, B_WORKBENCH, 1, 0
    PUT inv_armor, I_IRON_HELMET, 1, 0
    PUT inv_armor + 1 * STACK_SIZE, I_DIAMOND_HELMET + 1, 1, 100
    PUT inv_armor + 3 * STACK_SIZE, I_GOLD_HELMET + 3, 1, 0
    PUT inv_craft, B_PLANKS, 2, 0
    PUT inv_craft + 2 * STACK_SIZE, B_PLANKS, 2, 0

    lea rcx, [screen_inventory]
    call ui_open
    HOVER SK_MAIN, 15
    PUT inv_cursor, I_STICK, 14, 0
    lea rcx, [s_inv]
    call cx_shot
    mov qword [inv_cursor], 0
    call ui_close_all

    PUT inv_armor + 1 * STACK_SIZE, 0, 0, 0
    lea rcx, [screen_bench]
    call ui_open
    PUT craft_grid, B_PLANKS, 3, 0
    PUT craft_grid + 1 * STACK_SIZE, B_PLANKS, 3, 0
    PUT craft_grid + 2 * STACK_SIZE, B_PLANKS, 3, 0
    PUT craft_grid + 4 * STACK_SIZE, I_STICK, 2, 0
    PUT craft_grid + 7 * STACK_SIZE, I_STICK, 2, 0
    lea rcx, [craft_grid]
    mov edx, 3
    lea r8, [craft_out]
    call craft_update
    HOVER SK_RESULT, 0
    lea rcx, [s_bench]
    call cx_shot
    call ui_close_all

    mov ecx, B_FURNACE
    xor edx, edx
    call cx_set
    call cx_use
    PUT inv_cursor, B_IRON_ORE, 9, 0
    CLICK SK_FIN, 0, 1
    PUT inv_cursor, I_COAL, 3, 0
    CLICK SK_FUEL, 0, 1
    RUN 760
    lea rcx, [s_furn]
    call cx_shot
    call ui_close_all

    mov ecx, B_CHEST
    xor edx, edx
    call cx_set
    call cx_use
    PUT inv_cursor, B_BRICK, 48, 0
    CLICK SK_CHEST, 0, 1
    PUT inv_cursor, I_PORK_COOKED, 1, 0
    CLICK SK_CHEST, 13, 1
    PUT inv_cursor, B_SAND, 64, 0
    CLICK SK_CHEST, 26, 1
    lea rcx, [s_chest]
    call cx_shot
    mov ecx, B_CHEST
    mov edx, 1
    call cx_set
    PUT inv_cursor, I_GOLD_INGOT, 31, 0
    CLICK SK_CHEST, 53, 1
    HOVER SK_CHEST, 40
    lea rcx, [s_large]
    call cx_shot
    call ui_close_all

    mov ecx, B_SIGN
    mov edx, 2
    call cx_set
    mov ecx, [cx_bx]
    mov edx, [cx_by]
    mov r8d, [cx_bz]
    add r8d, 2
    call tileents_sign_edit
    lea rcx, [s_typed]
    call cx_type
    lea rcx, [s_sign]
    call cx_shot
    call ui_close_all
    call cx_done
.skip:
    PROC_END
