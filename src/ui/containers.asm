; Blockcraft ASM - inventory, crafting table, furnace and chest screens.
; Owner: P23 CONTAINERS (art3: Blockcraft's container art, slot positions and
; labels, 2 framebuffer pixels per GUI pixel, ui/uiart.asm).
;
; Four screens share one slot table, one mouse handler and one close rule:
;   screen_inventory  key binding KB_INV (I): armour, player, 2x2 grid
;   screen_bench      the crafting table (stored in craft_bench_screen)
;   screen_furnace    tileents_furnace_open_fn
;   screen_chest      tileents_chest_open_fn (27 slots, 54 for a pair)
; None of them pauses. The table is rebuilt from the live block data on every
; draw, click and tick; when the block is gone the screen closes.
;
; Clicks: left / right on a slot are inv_click (take all / half, put all /
; one, merge, swap); a crafting result or furnace output moves onto the held
; stack whole; a click outside the window throws the held stack (right: one of
; it). Closing (Esc or I) throws the held stack and the crafting grid out.
; While a screen is up the keyboard does not reach the player.
;
; INTERFACE
;   containers_slot_xy(ecx kind SK_* (ui/containers.inc), edx index)
;       -> eax x, edx y of the centre of that slot of the open screen,
;          eax = -1 if there is none
;   containers_flush(): put the held stack and the crafting grids back into
;       the inventory (call before the world is saved at quit)
%include "common.inc"
%include "ui/containers.inc"
%include "art/models.inc"

global screen_inventory, screen_bench, screen_furnace, screen_chest
global containers_slot_xy, containers_flush

%define KB_INV       5                   ; index into keybind

%define CK_INV       1
%define CK_BENCH     2
%define CK_FURNACE   3
%define CK_CHEST     4

%define SL_X         0                   ; dw, screen pixels: the slot's frame,
%define SL_Y         2                   ; dw  one GUI px outside the item
%define SL_KIND      4                   ; db SK_*
%define SL_INDEX     5                   ; db
%define SL_SIZE      8
%define SL_MAX       96

%define SLOT_PX      36                  ; an 18 GUI px slot
%define COL_LABEL    0x00404040          ; Blockcraft's window text
%define HOVER_ARGB   0x80FFFFFF

INIT cnt_init
FRAME cnt_frame_hook
TICK cnt_tick

section .rdata
s_crafting:   db "Crafting", 0
s_furnace:    db "Furnace", 0
s_chest:      db "Chest", 0
s_large:      db "Large Chest", 0
s_inventory:  db "Inventory", 0

align 4
cnt_f_one:       dd 1.0
cnt_f_minus:     dd -1.0
cnt_f_look:      dd 160.0                ; pointer distance for a full turn
cnt_f_body:      dd 0.55                 ; radians at a full turn
cnt_f_head:      dd 0.45
cnt_f_nod:       dd 0.45

section .data
align 8
cnt_ghosts:      dq uiart_slot_helmet, uiart_slot_chest, uiart_slot_legs, uiart_slot_boots
screen_inventory:
    dq cnt_draw, cnt_key, 0, cnt_mouse, cnt_open_inv, cnt_close
    dd SF_WORLD, 0
    dq 0
screen_bench:
    dq cnt_draw, cnt_key, 0, cnt_mouse, cnt_open_bench, cnt_close
    dd SF_WORLD, 0
    dq 0
screen_furnace:
    dq cnt_draw, cnt_key, 0, cnt_mouse, cnt_open_furnace, cnt_close
    dd SF_WORLD, 0
    dq 0
screen_chest:
    dq cnt_draw, cnt_key, 0, cnt_mouse, cnt_open_chest, cnt_close
    dd SF_WORLD, 0
    dq 0

section .bss
alignb 8
cnt_slots:    resb SL_MAX * SL_SIZE
cnt_anim:     resb MA_BYTES              ; the player of the inventory screen
cnt_grid_ptr: resq 1                     ; the screen's crafting grid
cnt_out_ptr:  resq 1                     ; and its result stack
cnt_chest_a:  resq 1                     ; 27 stacks
cnt_chest_b:  resq 1                     ; 27 more, or 0
cnt_furn:     resq 1                     ; furnace data
cnt_kind:     resd 1                     ; CK_*, 0 = no screen open
cnt_grid_w:   resd 1
cnt_x:        resd 1                     ; the block of a furnace or chest
cnt_y:        resd 1
cnt_z:        resd 1
cnt_nslots:   resd 1
cnt_pitch:    resd 1                     ; slot width
cnt_row:      resd 1                     ; from one row to the next
cnt_px:       resd 1                     ; the window
cnt_py:       resd 1
cnt_pw:       resd 1
cnt_ph:       resd 1
cnt_mx:       resd 1                     ; the player's rows inside it
cnt_my:       resd 1
cnt_hy:       resd 1

section .text

cnt_init:
    lea rax, [screen_bench]
    mov [craft_bench_screen], rax
    lea rax, [cnt_use_furnace]
    mov [tileents_furnace_open_fn], rax
    lea rax, [cnt_use_chest]
    mov [tileents_chest_open_fn], rax
    ret

; ================================================================ opening
; the block was used (ecx x, edx y, r8d z)
cnt_use_furnace:
    mov [cnt_x], ecx
    mov [cnt_y], edx
    mov [cnt_z], r8d
    lea rcx, [screen_furnace]
    jmp ui_open

cnt_use_chest:
    mov [cnt_x], ecx
    mov [cnt_y], edx
    mov [cnt_z], r8d
    lea rcx, [screen_chest]
    jmp ui_open

; SCR_OPEN procedures
cnt_open_inv:
    mov dword [cnt_kind], CK_INV
    lea rax, [inv_craft]
    mov [cnt_grid_ptr], rax
    mov dword [cnt_grid_w], 2
    lea rax, [inv_craft_out]
    mov [cnt_out_ptr], rax
    jmp cnt_opened
cnt_open_bench:
    mov dword [cnt_kind], CK_BENCH
    lea rax, [craft_grid]
    mov [cnt_grid_ptr], rax
    mov dword [cnt_grid_w], 3
    lea rax, [craft_out]
    mov [cnt_out_ptr], rax
    jmp cnt_opened
cnt_open_furnace:
    mov dword [cnt_kind], CK_FURNACE
    jmp cnt_opened
cnt_open_chest:
    mov dword [cnt_kind], CK_CHEST
cnt_opened:
    sub rsp, 40
    call cnt_release_keys
    mov dword [mouse_x], SCR_W / 2   ; where the pointer was held while playing
    mov dword [mouse_y], SCR_H / 2
    cmp dword [cnt_kind], CK_BENCH
    ja .layout
    call cnt_craft_update
.layout:
    call cnt_layout
    add rsp, 40
    ret

; let go of every key. leaf: rax rcx
cnt_release_keys:
    push rdi
    lea rdi, [keys]
    xor eax, eax
    mov ecx, 256 / 8
    rep stosq
    pop rdi
    ret

; eax = 1 if one of our screens is on top. leaf: rax rcx
cnt_on_top:
    mov rcx, [ui_screen]
    lea rax, [screen_inventory]
    cmp rcx, rax
    je .yes
    lea rax, [screen_bench]
    cmp rcx, rax
    je .yes
    lea rax, [screen_furnace]
    cmp rcx, rax
    je .yes
    lea rax, [screen_chest]
    cmp rcx, rax
    je .yes
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

; FRAME: the inventory key; keys held while a screen is up do nothing
cnt_frame_hook:
    sub rsp, 40
    call cnt_on_top
    test eax, eax
    jz .closed
    call cnt_release_keys
    jmp .done
.closed:
    cmp qword [ui_screen], 0
    jne .done
    cmp dword [p_dead], 0
    jne .done
    movzx eax, byte [keybind + KB_INV]
    lea rcx, [pressed]
    cmp byte [rcx + rax], 0
    je .done
    lea rcx, [screen_inventory]
    call ui_open
.done:
    add rsp, 40
    ret

; TICK: close when the player died or the block is gone
cnt_tick:
    sub rsp, 40
    call cnt_on_top
    test eax, eax
    jz .done
    cmp dword [p_dead], 0
    jne .close
    call cnt_layout
    test eax, eax
    jnz .done
.close:
    call ui_close
.done:
    add rsp, 40
    ret

; ================================================================ layout
; add a slot at (ecx, edx) inside the window, kind r8d, index r9d
; leaf: rax rcx rdx r10
cnt_add:
    mov eax, [cnt_nslots]
    cmp eax, SL_MAX
    jae .done
    add ecx, [cnt_px]
    add edx, [cnt_py]
    lea r10, [cnt_slots]
    mov [r10 + rax * SL_SIZE + SL_X], cx
    mov [r10 + rax * SL_SIZE + SL_Y], dx
    mov [r10 + rax * SL_SIZE + SL_KIND], r8b
    mov [r10 + rax * SL_SIZE + SL_INDEX], r9b
    inc dword [cnt_nslots]
.done:
    ret

; r9d slots of kind r8d in rows from (ecx, edx); arg 5 columns, arg 6 the
; index of the first one
cnt_rows:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    xor ebx, ebx
.next:
    cmp ebx, r15d
    jae .done
    mov eax, ebx
    xor edx, edx
    div dword ARG(5)                 ; eax row, edx column
    imul edx, [cnt_pitch]
    add edx, r12d
    mov ecx, edx
    imul eax, [cnt_row]
    add eax, r13d
    mov edx, eax
    mov r8d, r14d
    mov r9d, ebx
    add r9d, ARG(6)
    call cnt_add
    inc ebx
    jmp .next
.done:
    PROC_END

%macro ROWS 6                            ; x, y, kind, count, columns, first
    mov dword [rsp + 32], %5
    mov dword [rsp + 40], %6
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call cnt_rows
%endmacro

%macro ONE 4                             ; x, y, kind, index
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call cnt_add
%endmacro

; build the slot table of the open screen from what is there now;
; eax = 0 if the screen's block is gone. Window positions are Blockcraft's:
; an item at (x, y) GUI px has its frame at ((x - 1) * 2, (y - 1) * 2)
cnt_layout:
    PROC_BEGIN
    mov dword [cnt_nslots], 0
    mov dword [cnt_pitch], SLOT_PX
    mov dword [cnt_row], SLOT_PX
    mov dword [cnt_px], (SCR_W - 352) / 2
    mov dword [cnt_py], (SCR_H - 332) / 2
    mov dword [cnt_pw], 352              ; 176 x 166 GUI px
    mov dword [cnt_ph], 332
    mov dword [cnt_mx], 14
    mov dword [cnt_my], 166
    mov dword [cnt_hy], 282
    mov eax, [cnt_kind]
    cmp eax, CK_INV
    je .inventory
    cmp eax, CK_BENCH
    je .bench
    cmp eax, CK_FURNACE
    je .furnace
    cmp eax, CK_CHEST
    je .chest
    jmp .gone

.inventory:
    ROWS 14, 14, SK_ARMOR, 4, 1, 0
    ROWS 194, 34, SK_GRID, 4, 2, 0
    ONE 306, 54, SK_RESULT, 0
    jmp .player

.bench:
    ROWS 58, 32, SK_GRID, 9, 3, 0
    ONE 246, 68, SK_RESULT, 0
    jmp .player

.furnace:
    mov ecx, [cnt_x]
    mov edx, [cnt_y]
    mov r8d, [cnt_z]
    call tileents_furnace
    test rax, rax
    jz .gone
    mov [cnt_furn], rax
    ONE 110, 32, SK_FIN, 0
    ONE 110, 104, SK_FUEL, 0
    ONE 230, 68, SK_FOUT, 0
    jmp .player

.chest:
    mov ecx, [cnt_x]
    mov edx, [cnt_y]
    mov r8d, [cnt_z]
    call tileents_chest
    test rax, rax
    jz .gone
    mov [cnt_chest_a], rax
    mov [cnt_chest_b], rdx
    test rdx, rdx
    jnz .large
    mov dword [cnt_py], (SCR_H - 336) / 2    ; 176 x 168
    mov dword [cnt_ph], 336
    mov dword [cnt_my], 168
    mov dword [cnt_hy], 284
    ROWS 14, 34, SK_CHEST, 27, 9, 0
    jmp .player
.large:                                  ; Blockcraft's 222 rows would need
    mov dword [cnt_row], 34              ; 444: rows overlap by one GUI px,
    mov dword [cnt_px], 8                ; and the names go in a column at
    mov dword [cnt_py], 0                ; the left
    mov dword [cnt_pw], 488
    mov dword [cnt_ph], SCR_H
    mov dword [cnt_mx], 150
    mov dword [cnt_my], 214
    mov dword [cnt_hy], 320
    ROWS 150, 4, SK_CHEST, 54, 9, 0

.player:
    ROWS [cnt_mx], [cnt_my], SK_MAIN, 27, 9, 9
    ROWS [cnt_mx], [cnt_hy], SK_MAIN, 9, 9, 0
    mov eax, 1
    jmp .done
.gone:
    xor eax, eax
.done:
    PROC_END

; rax = the stack behind slot record rcx. leaf: rax rdx
cnt_stack_of:
    movzx eax, byte [rcx + SL_KIND]
    movzx edx, byte [rcx + SL_INDEX]
    cmp eax, SK_MAIN
    jne .not_main
    lea rax, [inv_main]
    jmp .indexed
.not_main:
    cmp eax, SK_ARMOR
    jne .not_armor
    lea rax, [inv_armor]
    jmp .indexed
.not_armor:
    cmp eax, SK_GRID
    jne .not_grid
    mov rax, [cnt_grid_ptr]
    jmp .indexed
.not_grid:
    cmp eax, SK_RESULT
    jne .not_result
    mov rax, [cnt_out_ptr]
    ret
.not_result:
    cmp eax, SK_CHEST
    jne .not_chest
    mov rax, [cnt_chest_a]
    cmp edx, 27
    jb .indexed
    sub edx, 27
    mov rax, [cnt_chest_b]
    jmp .indexed
.not_chest:
    sub eax, SK_FIN                  ; input, fuel, output: 8 bytes apart
    mov edx, eax
    mov rax, [cnt_furn]
.indexed:
    lea rax, [rax + rdx * STACK_SIZE]
    ret

; rax = the slot record at screen pixel (ecx, edx) or 0. leaf: rax r8 r9 r10
cnt_hit:
    lea rax, [cnt_slots]
    mov r10d, [cnt_nslots]
.next:
    test r10d, r10d
    jz .none
    movsx r8d, word [rax + SL_X]
    mov r9d, ecx
    sub r9d, r8d
    cmp r9d, [cnt_pitch]
    jae .skip                        ; unsigned: also left of it
    movsx r8d, word [rax + SL_Y]
    mov r9d, edx
    sub r9d, r8d
    cmp r9d, [cnt_row]
    jb .done
.skip:
    add rax, SL_SIZE
    dec r10d
    jmp .next
.none:
    xor eax, eax
.done:
    ret

containers_slot_xy:
    PROC_BEGIN
    mov ebx, ecx
    mov esi, edx
    call cnt_layout
    test eax, eax
    jz .none
    lea rdi, [cnt_slots]
    mov r12d, [cnt_nslots]
.next:
    test r12d, r12d
    jz .none
    movzx eax, byte [rdi + SL_KIND]
    cmp eax, ebx
    jne .skip
    movzx eax, byte [rdi + SL_INDEX]
    cmp eax, esi
    jne .skip
    movsx eax, word [rdi + SL_X]
    add eax, SLOT_PX / 2
    movsx edx, word [rdi + SL_Y]
    add edx, SLOT_PX / 2
    jmp .done
.skip:
    add rdi, SL_SIZE
    dec r12d
    jmp .next
.none:
    mov eax, -1
    mov edx, -1
.done:
    PROC_END

; ================================================================ input
; keys: Esc or the inventory key closes; nothing else reaches the game
cnt_key:
    cmp ecx, 255
    ja .done
    lea rax, [keys]
    mov byte [rax + rcx], 0
    movzx r8d, byte [keybind + KB_INV]
    lea rax, [pressed]
    mov byte [rax + rcx], 0          ; or I would open it again at once
    test edx, edx
    jz .done
    cmp ecx, VK_ESCAPE
    je .close
    cmp ecx, r8d
    jne .done
.close:
    jmp ui_close
.done:
    ret

; renew the result preview of the screen's grid
cnt_craft_update:
    mov rcx, [cnt_grid_ptr]
    mov edx, [cnt_grid_w]
    mov r8, [cnt_out_ptr]
    jmp craft_update

; the contents of the furnace / chest changed: save its chunk (both chunks of
; a pair, which may lie across a border)
cnt_changed:
    PROC_BEGIN
    mov ecx, [cnt_x]
    mov edx, [cnt_y]
    mov r8d, [cnt_z]
    call tileents_changed
    cmp dword [cnt_kind], CK_CHEST
    jne .done
    mov ecx, [cnt_x]
    mov edx, [cnt_y]
    mov r8d, [cnt_z]
    call tileents_chest_partner      ; eax: 2 -z, 3 +z, 4 -x, 5 +x
    test eax, eax
    jz .done
    mov ecx, [cnt_x]
    mov edx, [cnt_y]
    mov r8d, [cnt_z]
    cmp eax, 3
    ja .along_x
    lea eax, [rax * 2 - 5]           ; 2 -> -1, 3 -> +1
    add r8d, eax
    jmp .other
.along_x:
    lea eax, [rax * 2 - 9]           ; 4 -> -1, 5 -> +1
    add ecx, eax
.other:
    call tileents_changed
.done:
    PROC_END

; SCR_MOUSE(ecx x, edx y, r8d button, r9d down)
cnt_mouse:
    PROC_BEGIN
    mov [mouse_x], ecx
    mov [mouse_y], edx
    test r9d, r9d
    jz .done
    mov ebx, r8d                     ; button
    lea eax, [rbx - 1]
    cmp eax, 1
    ja .done
    mov r12d, ecx
    mov r13d, edx
    call cnt_layout
    test eax, eax
    jz .gone
    mov ecx, r12d
    mov edx, r13d
    call cnt_hit
    test rax, rax
    jz .no_slot
    mov rsi, rax
    mov rcx, rax
    call cnt_stack_of
    mov rdi, rax
    movzx r14d, byte [rsi + SL_KIND]
    cmp r14d, SK_RESULT
    jne .not_result
    mov rcx, [cnt_grid_ptr]
    mov edx, [cnt_grid_w]
    mov r8, [cnt_out_ptr]
    call craft_take
    jmp .done
.not_result:
    cmp r14d, SK_FOUT
    jne .plain
    mov rcx, rdi
    call inv_take_output
    test eax, eax
    jz .done
    call cnt_changed
    jmp .done
.plain:
    mov rcx, rdi
    mov edx, ebx
    call inv_click
    cmp r14d, SK_GRID
    jne .not_grid
    call cnt_craft_update
    jmp .done
.not_grid:
    cmp r14d, SK_CHEST
    jb .done
    call cnt_changed
    jmp .done
.no_slot:
    ; outside the window: throw what the mouse holds
    mov eax, r12d
    sub eax, [cnt_px]
    cmp eax, [cnt_pw]
    jae .outside
    mov eax, r13d
    sub eax, [cnt_py]
    cmp eax, [cnt_ph]
    jb .done
.outside:
    cmp word [inv_cursor + ST_ID], 0
    je .done
    mov edx, 1
    cmp ebx, 2
    je .throw
    movzx edx, byte [inv_cursor + ST_COUNT]
.throw:
    lea rcx, [inv_cursor]
    call inv_throw
    jmp .done
.gone:
    call ui_close
.done:
    PROC_END

; ================================================================ closing
; move stack rcx into the inventory; what does not fit is thrown out
cnt_stow:
    PROC_BEGIN
    mov rbx, rcx
    movzx ecx, word [rbx + ST_ID]
    test ecx, ecx
    jz .done
    movzx edx, byte [rbx + ST_COUNT]
    movzx r8d, word [rbx + ST_DMG]
    call inv_add                     ; eax = what did not fit
    movzx edx, byte [rbx + ST_COUNT]
    sub edx, eax
    mov rcx, rbx
    call inv_take
    movzx edx, byte [rbx + ST_COUNT]
    mov rcx, rbx
    call inv_throw
.done:
    PROC_END

; SCR_CLOSE
cnt_close:
    PROC_BEGIN
    mov eax, [cnt_kind]
    cmp eax, CK_INV
    je .grid
    cmp eax, CK_BENCH
    jne .cursor
.grid:
    mov rcx, [cnt_grid_ptr]
    mov edx, [cnt_grid_w]
    mov r8, [cnt_out_ptr]
    call craft_close
.cursor:
    mov dword [cnt_kind], 0
    cmp word [inv_cursor + ST_ID], 0
    je .done
    movzx edx, byte [inv_cursor + ST_COUNT]
    lea rcx, [inv_cursor]
    call inv_throw
    lea rcx, [inv_cursor]            ; no entity to be had: keep it
    call cnt_stow
.done:
    PROC_END

containers_flush:
    PROC_BEGIN
    lea rbx, [craft_grid]
    mov esi, 9
.bench:
    mov rcx, rbx
    call cnt_stow
    add rbx, STACK_SIZE
    dec esi
    jnz .bench
    lea rbx, [inv_craft]
    mov esi, 4
.hand:
    mov rcx, rbx
    call cnt_stow
    add rbx, STACK_SIZE
    dec esi
    jnz .hand
    lea rcx, [inv_cursor]
    call cnt_stow
    lea rcx, [craft_grid]
    mov edx, 3
    lea r8, [craft_out]
    call craft_update
    lea rcx, [inv_craft]
    mov edx, 2
    lea r8, [inv_craft_out]
    call craft_update
    PROC_END

; ================================================================ drawing
; IMAGE image, x, y inside the window
%macro IMAGE 3
    lea rcx, [%1]
    mov edx, [cnt_px]
    add edx, %2
    mov r8d, [cnt_py]
    add r8d, %3
    mov r9d, 2
    call ui_image
%endmacro

; cnt_label(rcx string, edx x, r8d y inside the window)
cnt_label:
    sub rsp, 40
    add edx, [cnt_px]
    add r8d, [cnt_py]
    mov r9d, 2
    mov dword [rsp + 32], COL_LABEL
    call draw_text_plain
    add rsp, 40
    ret

%macro TEXT 3                            ; string, x inside, y inside
    lea rcx, [%1]
    mov edx, %2
    mov r8d, %3
    call cnt_label
%endmacro

; the window of the open screen
cnt_window:
    PROC_BEGIN
    mov eax, [cnt_kind]
    cmp eax, CK_INV
    je .inventory
    cmp eax, CK_BENCH
    je .bench
    cmp eax, CK_FURNACE
    je .furnace
    cmp dword [cnt_row], SLOT_PX
    jne .large
    IMAGE uiart_chest_top, 0, 0          ; 17 rows, three of 18, 96 below
    IMAGE uiart_chest_row, 0, 34
    IMAGE uiart_chest_row, 0, 70
    IMAGE uiart_chest_row, 0, 106
    IMAGE uiart_chest_bottom, 0, 142
    jmp .done
.large:                                  ; a plain panel with the chest's slot
    mov ecx, [cnt_px]                    ; frames
    mov edx, [cnt_py]
    mov r8d, [cnt_pw]
    mov r9d, [cnt_ph]
    call ui_panel
    xor ebx, ebx
.frame:
    cmp ebx, [cnt_nslots]
    jae .done
    lea rsi, [cnt_slots]
    movsx edx, word [rsi + rbx * SL_SIZE + SL_X]
    movsx r8d, word [rsi + rbx * SL_SIZE + SL_Y]
    mov dword [rsp + 32], 7              ; its first slot
    mov dword [rsp + 40], 0
    mov dword [rsp + 48], 18
    mov dword [rsp + 56], 18
    lea rcx, [uiart_chest_row]
    mov r9d, 2
    call ui_blit
    inc ebx
    jmp .frame
.inventory:
    IMAGE uiart_inventory, 0, 0
    jmp .done
.bench:
    IMAGE uiart_crafting, 0, 0
    jmp .done
.furnace:
    IMAGE uiart_furnace, 0, 0
.done:
    PROC_END

; titles, the furnace's gauges and the player of the open screen
cnt_decor:
    PROC_BEGIN
    mov eax, [cnt_kind]
    cmp eax, CK_INV
    je .inventory
    cmp eax, CK_BENCH
    je .bench
    cmp eax, CK_FURNACE
    je .furnace
    cmp dword [cnt_row], SLOT_PX
    jne .large
    TEXT s_chest, 16, 12
    TEXT s_inventory, 16, 148
    jmp .done
.large:
    TEXT s_large, 16, 14
    TEXT s_inventory, 16, 222
    jmp .done
.inventory:
    TEXT s_crafting, 194, 16
    call cnt_player
    jmp .done
.bench:
    TEXT s_crafting, 56, 12
    TEXT s_inventory, 16, 144
    jmp .done
.furnace:
    lea rcx, [s_furnace]
    mov edx, 1
    call text_width
    mov edx, 176
    sub edx, eax
    shr edx, 1                       ; centred on a whole GUI px
    add edx, edx
    lea rcx, [s_furnace]
    mov r8d, 12
    call cnt_label
    TEXT s_inventory, 16, 144

    mov rcx, [cnt_furn]
    mov edx, 24                      ; arrow GUI px
    mov r8d, 12000                   ; flame steps * 1000, 0 when cold
    call tileents_furnace_gauges
    mov ebx, eax                     ; arrow
    mov esi, edx                     ; flame
    test esi, esi
    jz .arrow
    mov eax, esi
    xor edx, edx
    mov ecx, 1000
    div ecx                          ; k = 0..12: k + 1 rows from below
    mov ecx, 12
    sub ecx, eax                     ; first row
    jns .rows
    xor ecx, ecx
.rows:
    mov dword [rsp + 32], 0
    mov [rsp + 40], ecx
    mov dword [rsp + 48], 14
    mov edx, 13
    sub edx, ecx
    mov [rsp + 56], edx
    mov r8d, [cnt_py]
    lea r8d, [r8 + rcx * 2 + 72]     ; (36 + first row) * 2
    mov edx, [cnt_px]
    add edx, 112
    lea rcx, [uiart_furnace_flame]
    mov r9d, 2
    call ui_blit
.arrow:                              ; columns: min(cooked, 23) + 1
    mov eax, 23
    cmp ebx, eax
    cmova ebx, eax
    inc ebx
    mov dword [rsp + 32], 0
    mov dword [rsp + 40], 0
    mov [rsp + 48], ebx
    mov dword [rsp + 56], 17
    mov edx, [cnt_px]
    add edx, 158
    mov r8d, [cnt_py]
    add r8d, 68
    lea rcx, [uiart_furnace_arrow]
    mov r9d, 2
    call ui_blit
.done:
    PROC_END

; draw model ecx with cnt_anim, standing in the player box. A leaf of
; cnt_player
cnt_model:
    sub rsp, 56
    mov edx, [cnt_px]
    add edx, 102                     ; Blockcraft's preview point (51, 75)
    mov r8d, [cnt_py]
    add r8d, 150
    mov r9d, 60                      ; pixels per block (its scale, 30 GUI)
    lea rax, [cnt_anim]
    mov [rsp + 32], rax
    call mdl_preview
    add rsp, 56
    ret

; xmm0 = eax pixels as a turn between -1 and 1. leaf
cnt_turn:
    cvtsi2ss xmm0, eax
    divss xmm0, [cnt_f_look]
    maxss xmm0, [cnt_f_minus]
    minss xmm0, [cnt_f_one]
    ret

; the player model of the inventory screen in the window's black box: it looks
; at the pointer and wears what is in the armour slots
cnt_player:
    PROC_BEGIN
    lea rdi, [cnt_anim]
    xor eax, eax
    mov ecx, MA_BYTES / 4
    rep stosd
    mov eax, [mouse_x]
    sub eax, [cnt_px]
    sub eax, 102                     ; from the middle of the box
    call cnt_turn
    movaps xmm1, xmm0
    mulss xmm0, [cnt_f_body]
    movss [cnt_anim + MA_YAW], xmm0
    mulss xmm1, [cnt_f_head]
    movss [cnt_anim + MA_HEADYAW], xmm1
    mov eax, [cnt_py]                ; from the eyes (51, 25)
    add eax, 50
    sub eax, [mouse_y]
    call cnt_turn
    mulss xmm0, [cnt_f_nod]
    movss [cnt_anim + MA_PITCH], xmm0
    mov dword [cnt_anim + MA_TILT], __float32__(0.1)
    cvtsi2ss xmm0, qword [tick_count]
    movss [cnt_anim + MA_AGE], xmm0
    call mdl_preview_begin
    mov ecx, MDL_PLAYER
    call cnt_model
    xor ebx, ebx                     ; armour slot
.piece:
    lea rax, [inv_armor]
    movzx eax, word [rax + rbx * STACK_SIZE + ST_ID]
    sub eax, I_CLOTH_HELMET
    cmp eax, I_GOLD_HELMET + 3 - I_CLOTH_HELMET
    ja .next                         ; empty
    mov ecx, eax
    and ecx, 3                       ; which piece
    mov edx, MAF_HELMET
    shl edx, cl
    mov [cnt_anim + MA_FLAGS], edx
    shr eax, 2                       ; which material
    lea ecx, [rax + MDL_ARMOR0]
    call cnt_model
.next:
    inc ebx
    cmp ebx, INV_ARMOR
    jb .piece
    PROC_END

; SCR_DRAW
; LV(0) the slot under the pointer
cnt_draw:
    PROC_BEGIN 16
    call cnt_layout
    test eax, eax
    jz .gone
    call dim_screen
    call cnt_window
    call cnt_decor
    mov ecx, [mouse_x]
    mov edx, [mouse_y]
    call cnt_hit
    mov LV(0), rax
    xor ebx, ebx
.slot:
    cmp ebx, [cnt_nslots]
    jae .slots_done
    lea rsi, [cnt_slots]
    lea rsi, [rsi + rbx * SL_SIZE]
    movsx r12d, word [rsi + SL_X]
    movsx r13d, word [rsi + SL_Y]
    add r12d, 2                      ; the 32 x 32 inside
    add r13d, 2
    mov rcx, rsi
    call cnt_stack_of
    mov rdi, rax
    cmp word [rdi + ST_ID], 0
    jne .full
    cmp byte [rsi + SL_KIND], SK_ARMOR
    jne .hover
    movzx eax, byte [rsi + SL_INDEX]
    lea rcx, [cnt_ghosts]
    mov rcx, [rcx + rax * 8]
    mov edx, r12d
    mov r8d, r13d
    mov r9d, 2
    call ui_image
    jmp .hover
.full:
    mov ecx, r12d
    mov edx, r13d
    mov r8, rdi
    call draw_stack
.hover:
    cmp rsi, LV(0)
    jne .next
    mov ecx, r12d
    mov edx, r13d
    mov r8d, 32
    mov r9d, 32
    mov dword [rsp + 32], HOVER_ARGB
    call ui_fill_argb
.next:
    inc ebx
    jmp .slot
.slots_done:
    cmp word [inv_cursor + ST_ID], 0
    je .tooltip
    mov ecx, [mouse_x]
    sub ecx, 16
    mov edx, [mouse_y]
    sub edx, 16
    lea r8, [inv_cursor]
    call draw_stack
    jmp .done
.tooltip:                            ; the name of what is pointed at
    mov rcx, LV(0)
    test rcx, rcx
    jz .done
    call cnt_stack_of
    movzx ecx, word [rax + ST_ID]
    test ecx, ecx
    jz .done
    call item_name
    mov rcx, rax
    mov edx, [mouse_x]
    mov r8d, [mouse_y]
    call ui_tooltip
    jmp .done
.gone:
    call ui_close
.done:
    PROC_END
