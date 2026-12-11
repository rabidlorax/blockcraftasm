; Blockcraft ASM - the player inventory: stacks, pickup, drop, persistence.
; Owner: P08 INV.
;
; DATA (state.asm, 46 contiguous 8-byte stacks): inv_main[36] (0..8 hotbar,
; 9..35 storage), inv_armor[4] (helmet, chest, legs, boots), inv_craft[4],
; inv_craft_out (a preview, not a real item), inv_cursor. `slot` = selected
; hotbar index. A stack is ST_ID word (0 = empty), ST_COUNT byte, ST_DMG
; word (uses spent). An empty stack is 8 zero bytes: every procedure here
; keeps it so. A "stack" argument may point at ANY stack record (chest,
; furnace, 3x3 grid...), not only at the player's.
;
; INTERFACE (Win64, non-volatile registers preserved)
;   inv_add(ecx id, edx count, r8d damage) -> eax count that did not fit
;       Into inv_main: first tops up equal stacks, then fills empty slots,
;       both in slot order (hotbar first). Pickup calls this.
;   inv_held() -> rax = stack of the selected hotbar slot
;   inv_set(rcx stack, edx id, r8d count, r9d damage)
;       count is clamped to the stack limit; unknown id or count <= 0 empties
;   inv_take(rcx stack, edx count) -> eax removed (use up one: edx = 1)
;   inv_count(ecx id) -> eax number of that item in inv_main
;   inv_remove(ecx id, edx count) -> eax removed from inv_main (arrows)
;   inv_wear(rcx stack, edx uses) -> eax 1 if the tool or armour broke (the
;       stack is then empty). Items without durability are not touched.
;   inv_durability(rcx stack) -> eax uses left, edx uses when new
;       (both 0 for items that never wear)
;   inv_click(rcx stack, edx button)   screen click: 1 left (take all, put
;       all, merge, swap), 2 right (take the larger half, place one, swap).
;       Armour slots accept only their piece. inv_craft_out is ignored.
;   inv_take_output(rcx stack) -> eax 1 if the whole stack moved onto the
;       cursor (crafting / furnace result: all or nothing, then consume)
;   inv_throw(rcx stack, edx count) -> eax thrown from the player as one item
;       entity (Q; click outside a window; closing a screen). 0 and nothing
;       removed if no entity could be made.
;   inv_drop_all()      death: every real stack becomes an item entity and
;       the inventory is left empty
;   inv_armor_points() -> eax 0..20, falling as the pieces wear; also stored
;       in p_armor_pts every tick
;   inv_armor_wear(ecx damage)   every worn piece loses that many uses
;   inv_clear()         empty everything
;   inv_level_save(rcx buf, edx cap) -> eax bytes, inv_level_load(rcx buf,
;       edx len): the level.dat section (save.asm). Load drops bad stacks.
;   inv_spawn_fn        qword, = itement_spawn (tests swap in a recorder)
;
; Thrown entities get E_VX/VY/VZ (blocks per tick) and E_AGE = -30, so a
; "pick up when E_AGE >= 10" rule gives them the longer 40 tick delay.
%include "common.inc"

global inv_add, inv_held, inv_set, inv_take, inv_count, inv_remove
global inv_wear, inv_durability, inv_click, inv_take_output
global inv_throw, inv_drop_all, inv_armor_points, inv_armor_wear
global inv_clear, inv_level_save, inv_level_load, inv_spawn_fn

%define INV_STACKS (INV_MAIN + INV_ARMOR + 4 + 2)
%define INV_BYTES  (INV_STACKS * STACK_SIZE)
%define KB_DROP    6                     ; index into keybind
%define THROWN_AGE -30

TICK inv_tick
FRAME inv_frame

section .data
align 8
inv_spawn_fn:   dq itement_spawn

section .rdata
align 4
inv_f_hand:     dd 1.32                  ; thrown from this far above the feet
inv_f_throw:    dd 0.3                   ; blocks per tick
inv_f_lift:     dd 0.1
inv_f_scatter:  dd 0.5                   ; death: largest sideways speed
inv_f_tau:      dd 6.2831853

section .text

; ---------------------------------------------------------------- stacks
; rax = the selected hotbar stack. leaf: rax rcx
inv_held:
    mov eax, [slot]
    lea rcx, [inv_main]
    lea rax, [rcx + rax * STACK_SIZE]
    ret

; empty all 46 stacks. leaf: rax rcx rdx
inv_clear:
    lea rdx, [inv_main]
    xor eax, eax
    mov ecx, INV_STACKS
.next:
    mov [rdx + rcx * STACK_SIZE - STACK_SIZE], rax
    dec ecx
    jnz .next
    mov [p_armor_pts], eax
    ret

; stack rcx = (id edx, count r8d, damage r9d)
inv_set:
    PROC_BEGIN
    mov rbx, rcx
    mov esi, edx
    mov edi, r8d
    mov r12d, r9d
    mov qword [rbx], 0
    mov ecx, esi
    call item_max_stack              ; 0 for unknown ids
    cmp edi, eax
    cmovg edi, eax
    test edi, edi
    jle .done
    mov [rbx + ST_ID], si
    mov [rbx + ST_COUNT], dil
    mov [rbx + ST_DMG], r12w
.done:
    PROC_END

; remove up to edx from stack rcx; eax = removed. leaf: rax
inv_take:
    movzx eax, byte [rcx + ST_COUNT]
    test edx, edx
    jle .none
    cmp edx, eax
    cmovl eax, edx
    sub [rcx + ST_COUNT], al
    jnz .done
    mov qword [rcx], 0
.done:
    ret
.none:
    xor eax, eax
    ret

; fixed hook: give the player r8d-damaged item ecx, edx of them;
; eax = how many did not fit
inv_add:
    PROC_BEGIN
    mov r12d, ecx                    ; id
    mov r13d, edx                    ; left
    mov r14d, r8d                    ; damage
    xor eax, eax
    test r13d, r13d
    jle .ret
    call item_max_stack
    mov r15d, eax
    test r15d, r15d
    jz .left
    cmp r15d, 1
    je .empty                        ; unstackable: never merges
    lea rbx, [inv_main]
    xor esi, esi
.merge:
    cmp [rbx + ST_ID], r12w
    jne .next_merge
    cmp [rbx + ST_DMG], r14w
    jne .next_merge
    movzx eax, byte [rbx + ST_COUNT]
    mov edi, r15d
    sub edi, eax                     ; room
    jle .next_merge
    cmp edi, r13d
    cmovg edi, r13d
    add [rbx + ST_COUNT], dil
    sub r13d, edi
    jz .left
.next_merge:
    add rbx, STACK_SIZE
    inc esi
    cmp esi, INV_MAIN
    jb .merge
.empty:
    lea rbx, [inv_main]
    xor esi, esi
.fill:
    cmp word [rbx + ST_ID], 0
    jne .next_fill
    mov edi, r15d
    cmp edi, r13d
    cmovg edi, r13d
    mov rcx, rbx
    mov edx, r12d
    mov r8d, edi
    mov r9d, r14d
    call inv_set
    sub r13d, edi
    jz .left
.next_fill:
    add rbx, STACK_SIZE
    inc esi
    cmp esi, INV_MAIN
    jb .fill
.left:
    mov eax, r13d
.ret:
    PROC_END

; eax = number of item ecx in inv_main. leaf: rax rdx r8 r9
inv_count:
    xor eax, eax
    test ecx, ecx
    jz .done
    lea rdx, [inv_main]
    mov r8d, INV_MAIN
.next:
    cmp [rdx + ST_ID], cx
    jne .skip
    movzx r9d, byte [rdx + ST_COUNT]
    add eax, r9d
.skip:
    add rdx, STACK_SIZE
    dec r8d
    jnz .next
.done:
    ret

; remove up to edx of item ecx from inv_main; eax = removed
inv_remove:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx                    ; still wanted
    xor r14d, r14d                   ; removed
    test r12d, r12d
    jz .done
    lea rbx, [inv_main]
    mov esi, INV_MAIN
.next:
    test r13d, r13d
    jle .done
    cmp [rbx + ST_ID], r12w
    jne .skip
    mov rcx, rbx
    mov edx, r13d
    call inv_take
    sub r13d, eax
    add r14d, eax
.skip:
    add rbx, STACK_SIZE
    dec esi
    jnz .next
.done:
    mov eax, r14d
    PROC_END

; ---------------------------------------------------------------- durability
; eax = uses left, edx = uses when new of stack rcx (0, 0: never wears).
; leaf: rax rdx r8
inv_durability:
    movzx eax, word [rcx + ST_ID]
    cmp eax, I_FIRST
    jb .none
    cmp eax, I_LAST
    ja .none
    ITM_ROW r8, rax
    test byte [r8 + IR_FLAGS], IF_TOOL
    jz .none
    movzx edx, word [r8 + IR_DURA]
    test edx, edx
    jz .none
    movzx eax, word [rcx + ST_DMG]
    neg eax
    add eax, edx
    jns .done
    xor eax, eax
.done:
    ret
.none:
    xor eax, eax
    xor edx, edx
    ret

; spend edx uses of stack rcx; eax = 1 if it broke
inv_wear:
    PROC_BEGIN
    mov rbx, rcx
    mov esi, edx
    call inv_durability
    test edx, edx
    jz .kept
    test esi, esi
    jle .kept
    cmp esi, eax
    jge .broke
    add [rbx + ST_DMG], si
.kept:
    xor eax, eax
    jmp .done
.broke:
    mov rcx, rbx
    mov edx, 1
    call inv_take
    mov eax, 1
.done:
    PROC_END

; ---------------------------------------------------------------- armour
; eax = armour points of the worn set (spec section 5):
; (base - 1) * uses left / uses when new + 1, summed over the pieces
inv_armor_points:
    PROC_BEGIN
    lea rbx, [inv_armor]
    xor esi, esi
    xor r12d, r12d                   ; base points
    xor r13d, r13d                   ; uses left
    xor r14d, r14d                   ; uses when new
.next:
    mov rcx, rbx
    call inv_durability
    test edx, edx
    jz .skip
    movzx ecx, word [rbx + ST_ID]
    ITM_ROW r8, rcx
    test byte [r8 + IR_FLAGS], IF_ARMOR
    jz .skip
    add r13d, eax
    add r14d, edx
    movzx ecx, byte [r8 + IR_ARMPTS]
    add r12d, ecx
.skip:
    add rbx, STACK_SIZE
    inc esi
    cmp esi, INV_ARMOR
    jb .next
    xor eax, eax
    test r14d, r14d
    jz .done
    lea eax, [r12 - 1]
    imul eax, r13d
    xor edx, edx
    div r14d
    inc eax
.done:
    PROC_END

inv_armor_wear:
    PROC_BEGIN
    mov esi, ecx
    lea rbx, [inv_armor]
    mov edi, INV_ARMOR
.next:
    mov rcx, rbx
    mov edx, esi
    call inv_wear                    ; ignores edx <= 0
    add rbx, STACK_SIZE
    dec edi
    jnz .next
    call inv_tick
    PROC_END

; p_armor_pts follows the worn set (also the TICK hook)
inv_tick:
    sub rsp, 40
    call inv_armor_points
    mov [p_armor_pts], eax
    add rsp, 40
    ret

; ---------------------------------------------------------------- screens
; eax = 1 if item edx may be put into stack rcx. leaf: rax r8
inv_accepts:
    lea rax, [inv_craft_out]
    cmp rcx, rax
    je .no
    lea r8, [inv_armor]
    mov rax, rcx
    sub rax, r8
    cmp rax, INV_ARMOR * STACK_SIZE
    jae .yes                         ; not an armour slot (unsigned)
    cmp edx, I_FIRST
    jb .no
    cmp edx, I_LAST
    ja .no
    ITM_ROW r8, rdx
    test byte [r8 + IR_FLAGS], IF_ARMOR
    jz .no
    shr eax, 3                       ; armour slot index
    cmp al, [r8 + IR_ARMSLOT]
    jne .no
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; click stack rcx with button edx (1 left, 2 right), holding inv_cursor
inv_click:
    PROC_BEGIN
    mov rbx, rcx                     ; slot
    mov r15d, edx                    ; button
    lea eax, [rdx - 1]
    cmp eax, 1
    ja .done
    lea rax, [inv_craft_out]
    cmp rbx, rax
    je .done
    lea rsi, [inv_cursor]
    movzx r12d, word [rbx + ST_ID]
    movzx r13d, word [rsi + ST_ID]
    test r13d, r13d
    jnz .holding
    ; empty cursor: take all, or the larger half
    movzx r14d, byte [rbx + ST_COUNT]
    test r14d, r14d
    jz .done
    cmp r15d, 2
    jne .pick
    inc r14d
    shr r14d, 1
.pick:
    mov rax, [rbx]
    mov [rsi], rax
    mov [rsi + ST_COUNT], r14b
    mov rcx, rbx
    mov edx, r14d
    call inv_take
    jmp .update
.holding:
    mov rcx, rbx
    mov edx, r13d
    call inv_accepts
    test eax, eax
    jz .done
    test r12d, r12d
    jz .put
    cmp r12d, r13d
    jne .swap
    mov ax, [rbx + ST_DMG]
    cmp ax, [rsi + ST_DMG]
    jne .swap
    mov ecx, r13d
    call item_max_stack
    cmp eax, 1
    jbe .swap
.put:
    mov ecx, r13d
    call item_max_stack
    mov edi, eax
    movzx eax, byte [rbx + ST_COUNT]
    sub edi, eax                     ; room in the slot
    jle .done
    mov r14d, 1
    cmp r15d, 2
    je .amount
    movzx r14d, byte [rsi + ST_COUNT]
.amount:
    cmp r14d, edi
    cmovg r14d, edi
    test r12d, r12d
    jnz .add
    mov rax, [rsi]                   ; empty slot: same id and damage
    mov [rbx], rax
    mov byte [rbx + ST_COUNT], 0
.add:
    add [rbx + ST_COUNT], r14b
    mov rcx, rsi
    mov edx, r14d
    call inv_take
    jmp .update
.swap:
    mov rax, [rbx]
    mov rcx, [rsi]
    mov [rbx], rcx
    mov [rsi], rax
.update:
    call inv_tick
.done:
    PROC_END

; move the whole result stack rcx onto the cursor; eax = 1 if it moved
inv_take_output:
    PROC_BEGIN
    mov rbx, rcx
    movzx r12d, word [rbx + ST_ID]
    test r12d, r12d
    jz .no
    lea rsi, [inv_cursor]
    cmp word [rsi + ST_ID], 0
    jne .holding
    mov rax, [rbx]
    mov [rsi], rax
    jmp .moved
.holding:
    cmp [rsi + ST_ID], r12w
    jne .no
    mov ax, [rbx + ST_DMG]
    cmp ax, [rsi + ST_DMG]
    jne .no
    mov ecx, r12d
    call item_max_stack
    movzx ecx, byte [rbx + ST_COUNT]
    movzx edx, byte [rsi + ST_COUNT]
    add edx, ecx
    cmp edx, eax
    ja .no
    mov [rsi + ST_COUNT], dl
.moved:
    mov qword [rbx], 0
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; ---------------------------------------------------------------- dropping
; item entity for edx of stack rcx at the player's hand; rax = it or 0.
; The stack itself is not changed.
inv_spawn:
    PROC_BEGIN
    mov eax, [player_x]
    mov [itement_pos], eax
    movss xmm0, [player_y]
    addss xmm0, [inv_f_hand]
    movss [itement_pos + 4], xmm0
    mov eax, [player_z]
    mov [itement_pos + 8], eax
    movzx r8d, word [rcx + ST_DMG]
    movzx ecx, word [rcx + ST_ID]
    call qword [inv_spawn_fn]
    PROC_END

; throw up to edx of stack rcx along the view; eax = how many left the stack
inv_throw:
    PROC_BEGIN 16
    mov rbx, rcx
    movzx esi, byte [rbx + ST_COUNT]
    cmp edx, esi
    cmovl esi, edx
    xor eax, eax
    cmp word [rbx + ST_ID], 0
    je .done
    test esi, esi
    jle .done
    mov rcx, rbx
    mov edx, esi
    call inv_spawn
    test rax, rax
    jz .done                         ; no entity: keep the items
    mov rdi, rax
    movss xmm0, [yaw]
    call math_sincos
    movss LV(0), xmm0                ; sin yaw
    movss LV(4), xmm1                ; cos yaw
    movss xmm0, [pitch]
    call math_sincos                 ; xmm0 sin pitch, xmm1 cos pitch
    mulss xmm1, [inv_f_throw]
    movss xmm2, LV(0)
    mulss xmm2, xmm1
    movss [rdi + E_VX], xmm2
    movss xmm2, LV(4)
    mulss xmm2, xmm1
    movss [rdi + E_VZ], xmm2
    mulss xmm0, [inv_f_throw]
    addss xmm0, [inv_f_lift]
    movss [rdi + E_VY], xmm0
    mov dword [rdi + E_AGE], THROWN_AGE
    mov rcx, rbx
    mov edx, esi
    call inv_take
.done:
    PROC_END

; the player died: scatter every real stack, keep nothing
inv_drop_all:
    PROC_BEGIN 16
    lea rbx, [inv_main]
    mov r12d, INV_STACKS
.next:
    lea rax, [inv_craft_out]
    cmp rbx, rax
    je .empty                        ; a preview, not an item
    cmp word [rbx + ST_ID], 0
    je .empty
    movzx edx, byte [rbx + ST_COUNT]
    mov rcx, rbx
    call inv_spawn
    test rax, rax
    jz .empty
    mov rdi, rax
    call rng_float
    mulss xmm0, [inv_f_scatter]
    movss LV(0), xmm0                ; speed
    call rng_float
    mulss xmm0, [inv_f_tau]
    call math_sincos
    mulss xmm0, LV(0)
    mulss xmm1, LV(0)
    movss [rdi + E_VX], xmm0
    movss [rdi + E_VZ], xmm1
    mov dword [rdi + E_VY], __float32__(0.2)
    mov dword [rdi + E_AGE], THROWN_AGE
.empty:
    mov qword [rbx], 0
    add rbx, STACK_SIZE
    dec r12d
    jnz .next
    mov dword [p_armor_pts], 0
    PROC_END

; every frame while playing: the drop key throws one of the held stack
inv_frame:
    sub rsp, 40
    cmp qword [ui_screen], 0
    jne .done
    cmp dword [p_dead], 0
    jne .done
    movzx eax, byte [keybind + KB_DROP]
    lea rcx, [pressed]
    cmp byte [rcx + rax], 0
    je .done
    call inv_held
    mov rcx, rax
    mov edx, 1
    call inv_throw
.done:
    add rsp, 40
    ret

; ---------------------------------------------------------------- persistence
; fixed hook: write the 46 stacks to rcx (at most edx bytes); eax = bytes
inv_level_save:
    xor eax, eax
    cmp edx, INV_BYTES
    jb .done
    sub rsp, 40
    lea rdx, [inv_main]
    mov r8d, INV_BYTES
    call mem_copy
    add rsp, 40
    mov eax, INV_BYTES
.done:
    ret

; fixed hook: read them back from rcx (edx bytes). Stacks that make no sense
; are dropped; a section of the wrong size leaves the inventory empty (never
; the previous world's).
inv_level_load:
    PROC_BEGIN
    cmp edx, INV_BYTES
    jne .bad
    mov rdx, rcx
    lea rcx, [inv_main]
    mov r8d, INV_BYTES
    call mem_copy
    lea rbx, [inv_main]
    mov esi, INV_STACKS
.next:
    mov rcx, rbx
    movzx edx, word [rbx + ST_ID]
    movzx r8d, byte [rbx + ST_COUNT]
    movzx r9d, word [rbx + ST_DMG]
    call inv_set                     ; clamps counts, empties unknown ids
    movzx edx, word [rbx + ST_ID]
    mov rcx, rbx
    call inv_accepts                 ; armour slots; the craft preview
    test eax, eax
    jnz .ok
    mov qword [rbx], 0
.ok:
    add rbx, STACK_SIZE
    dec esi
    jnz .next
    call inv_tick
    jmp .done
.bad:
    call inv_clear
.done:
    PROC_END
