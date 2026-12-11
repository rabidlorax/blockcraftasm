; Blockcraft ASM - recipe matching for the 2x2 and 3x3 grids; the crafting table.
; Owner: P09 CRAFT. The recipes themselves are in recipes.asm.
;
; A grid is width x width stacks, row by row: inv_craft (width 2, the
; inventory screen, result shown in inv_craft_out) or craft_grid (width 3,
; the crafting table, result shown in craft_out).
;
; INTERFACE
;   craft_match(rcx = grid, edx = width 2 or 3) -> eax result id, edx result
;       count (0, 0: no recipe). The shape may sit anywhere and be mirrored.
;   craft_update(rcx = grid, edx = width, r8 = out stack): put the result
;       preview into out (emptied when nothing matches). Call after every
;       change to the grid.
;   craft_take(rcx = grid, edx = width, r8 = out stack) -> eax 1 if the result
;       moved onto inv_cursor; then one of every ingredient is used up and the
;       preview renewed. The click on a result slot.
;   craft_consume(rcx = grid, edx = width): use up one of every ingredient
;   craft_close(rcx = grid, edx = width, r8 = out stack): the screen closed:
;       throw the grid out of the player's hands (back into the inventory if
;       no item entity can be made) and empty the preview
;   bench_use: BR_USE of B_WORKBENCH. Opens craft_bench_screen.
;   craft_bench_screen: qword, the crafting table's screen record (SCREEN_SIZE,
;       for ui_open). P23 stores it here in an INIT hook; 0 = no screen yet.
;   craft_level_save(rcx buf, edx cap) -> eax bytes, craft_level_load(rcx buf,
;       edx len): craft_grid's level.dat section (save.asm): an autosave runs
;       while the table is open. A section of the wrong size empties the grid.
%include "common.inc"

global craft_match, craft_update, craft_take, craft_consume, craft_close
global bench_use, craft_bench_screen, craft_grid, craft_out
global craft_level_save, craft_level_load

; recipe row layout (recipes.asm)
%define RE_SIZE      24
%define RE_SHAPE     0                   ; word: width | height << 8
%define RE_COUNT     2
%define RE_RESULT    4
%define RE_CELLS     6                   ; 9 words

INIT craft_init
RESET craft_reset

%define GRID_BYTES   (9 * STACK_SIZE)

section .data
align 8
craft_bench_screen: dq 0

section .bss
alignb 8
craft_grid:     resb 9 * STACK_SIZE
craft_out:      resb STACK_SIZE

section .text

craft_init:
    sub rsp, 40
    mov ecx, B_WORKBENCH
    mov edx, BR_USE
    lea r8, [bench_use]
    call blk_set_cb
    add rsp, 40
    ret

; another world: nothing of the last one's grid
craft_reset:
    xor ecx, ecx
    xor edx, edx
    jmp craft_level_load

; write the 3x3 grid to rcx (at most edx bytes); eax = bytes
craft_level_save:
    xor eax, eax
    cmp edx, GRID_BYTES
    jb .done
    sub rsp, 40
    lea rdx, [craft_grid]
    mov r8d, GRID_BYTES
    call mem_copy
    add rsp, 40
    mov eax, GRID_BYTES
.done:
    ret

; read it back from rcx (edx bytes); stacks that make no sense are dropped
craft_level_load:
    PROC_BEGIN
    mov rsi, rcx
    mov edi, edx
    xor eax, eax
    lea rbx, [craft_grid]
    mov ecx, 9
.clear:
    mov [rbx + rcx * 8 - 8], rax
    dec ecx
    jnz .clear
    mov [craft_out], rax
    cmp edi, GRID_BYTES
    jne .done
    xor edi, edi
.next:
    mov rax, [rsi + rdi * 8]
    mov [rbx + rdi * 8], rax
    lea rcx, [rbx + rdi * 8]
    movzx edx, word [rcx + ST_ID]
    movzx r8d, byte [rcx + ST_COUNT]
    movzx r9d, word [rcx + ST_DMG]
    call inv_set                     ; clamps counts, empties unknown ids
    inc edi
    cmp edi, 9
    jb .next
.done:
    PROC_END

; right click on a crafting table (ecx x, edx y, r8d z); eax = 1: handled
bench_use:
    sub rsp, 40
    xor eax, eax
    mov rcx, [craft_bench_screen]
    test rcx, rcx
    jz .done
    call ui_open
    mov eax, 1
.done:
    add rsp, 40
    ret

; the ids of the occupied part of the grid are moved to the top left of a 3x3
; key (and a mirrored copy of it), which is then compared with every recipe.
; locals: key 0 (9 words), mirrored key 24 (9 words)
craft_match:
    PROC_BEGIN 48
    mov r8d, edx                     ; width
    lea eax, [rdx - 2]
    cmp eax, 1
    ja .none
    xor eax, eax
    mov LV(0), rax
    mov LV(8), rax
    mov LV(16), rax
    mov LV(24), rax
    mov LV(32), rax
    mov LV(40), rax
    ; bounding box: rows r9d..r11d, columns r10d..ebx
    mov r9d, 3
    mov r10d, 3
    mov r11d, -1
    mov ebx, -1
    xor esi, esi                     ; row
    xor r12d, r12d                   ; stack index
.row:
    xor edi, edi                     ; column
.col:
    cmp word [rcx + r12 * STACK_SIZE + ST_ID], 0
    je .next
    cmp esi, r9d
    cmovl r9d, esi
    cmp edi, r10d
    cmovl r10d, edi
    cmp esi, r11d
    cmovg r11d, esi
    cmp edi, ebx
    cmovg ebx, edi
.next:
    inc r12d
    inc edi
    cmp edi, r8d
    jb .col
    inc esi
    cmp esi, r8d
    jb .row
    test r11d, r11d
    js .none                         ; empty grid
    sub r11d, r9d
    inc r11d                         ; box height
    sub ebx, r10d
    inc ebx                          ; box width
    ; r12d = stack index of the box's top left corner
    mov r12d, r9d
    imul r12d, r8d
    add r12d, r10d
    xor esi, esi
.key_row:
    xor edi, edi
.key_col:
    lea eax, [r12 + rdi]
    movzx edx, word [rcx + rax * STACK_SIZE + ST_ID]
    lea eax, [rsi + rsi * 2]
    add eax, edi
    mov LV(0 + rax * 2), dx
    lea eax, [rsi + rsi * 2]
    add eax, ebx
    dec eax
    sub eax, edi
    mov LV(24 + rax * 2), dx
    inc edi
    cmp edi, ebx
    jb .key_col
    add r12d, r8d
    inc esi
    cmp esi, r11d
    jb .key_row

    mov eax, r11d
    shl eax, 8
    or eax, ebx                      ; width | height << 8
    lea rsi, [recipe_table]
    mov edi, [recipe_count]
.recipe:
    cmp [rsi + RE_SHAPE], ax
    jne .skip
    mov rdx, [rsi + RE_CELLS]
    cmp rdx, LV(0)
    jne .mirrored
    mov rdx, [rsi + RE_CELLS + 8]
    cmp rdx, LV(8)
    jne .mirrored
    mov dx, [rsi + RE_CELLS + 16]
    cmp dx, LV(16)
    je .found
.mirrored:
    mov rdx, [rsi + RE_CELLS]
    cmp rdx, LV(24)
    jne .skip
    mov rdx, [rsi + RE_CELLS + 8]
    cmp rdx, LV(32)
    jne .skip
    mov dx, [rsi + RE_CELLS + 16]
    cmp dx, LV(40)
    je .found
.skip:
    add rsi, RE_SIZE
    dec edi
    jnz .recipe
.none:
    xor eax, eax
    xor edx, edx
    jmp .done
.found:
    movzx eax, word [rsi + RE_RESULT]
    movzx edx, byte [rsi + RE_COUNT]
.done:
    PROC_END

; out stack r8 = the result of grid rcx (width edx)
craft_update:
    PROC_BEGIN
    mov rbx, r8
    call craft_match
    mov rcx, rbx
    mov r8d, edx                     ; count 0 empties the stack
    mov edx, eax
    xor r9d, r9d
    call inv_set
    PROC_END

; one of every ingredient of grid rcx (width edx) is used up
craft_consume:
    PROC_BEGIN
    mov rbx, rcx
    mov esi, edx
    imul esi, edx
.next:
    mov rcx, rbx
    mov edx, 1
    call inv_take
    add rbx, STACK_SIZE
    dec esi
    jnz .next
    PROC_END

; take the result: all or nothing onto the cursor; eax = 1 if taken
craft_take:
    PROC_BEGIN
    mov rbx, rcx                     ; grid
    mov esi, edx                     ; width
    mov rdi, r8                      ; out
    call craft_update                ; never hand out a stale preview
    mov rcx, rdi
    call inv_take_output
    test eax, eax
    jz .done
    mov rcx, rbx
    mov edx, esi
    call craft_consume
    mov rcx, rbx
    mov edx, esi
    mov r8, rdi
    call craft_update
    mov eax, 1
.done:
    PROC_END

; the screen closed: nothing stays in the grid
craft_close:
    PROC_BEGIN
    mov rbx, rcx                     ; stack
    mov esi, edx
    imul esi, edx                    ; stacks left
    mov rdi, r8                      ; out
.next:
    mov rcx, rbx
    movzx edx, byte [rbx + ST_COUNT]
    call inv_throw
    movzx edx, byte [rbx + ST_COUNT]
    test edx, edx
    jz .empty
    movzx ecx, word [rbx + ST_ID]    ; no entity: keep what still fits
    movzx r8d, word [rbx + ST_DMG]
    call inv_add                     ; eax = what did not fit
    movzx edx, byte [rbx + ST_COUNT]
    sub edx, eax
    mov rcx, rbx
    call inv_take
.empty:
    add rbx, STACK_SIZE
    dec esi
    jnz .next
    mov qword [rdi], 0
    PROC_END
