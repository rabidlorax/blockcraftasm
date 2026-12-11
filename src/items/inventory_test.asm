; Blockcraft ASM - tests of the inventory. Owner: P08 INV.
%include "testlib.inc"

%define TEST_SEED 12345
%define INV_STACKS (INV_MAIN + INV_ARMOR + 4 + 2)
%define INV_BYTES  (INV_STACKS * STACK_SIZE)

; armour ids run helmet, chest, legs, boots
%define I_IRON_CHEST     (I_IRON_HELMET + 1)
%define I_IRON_LEGS      (I_IRON_HELMET + 2)
%define I_IRON_BOOTS     (I_IRON_HELMET + 3)
%define I_DIAMOND_CHEST  (I_DIAMOND_HELMET + 1)
%define I_DIAMOND_LEGS   (I_DIAMOND_HELMET + 2)
%define I_DIAMOND_BOOTS  (I_DIAMOND_HELMET + 3)
%define I_GOLD_BOOTS     (I_GOLD_HELMET + 3)

; stack = (id, count), damage 0
%macro PUT 3
    lea rcx, [%1]
    mov edx, %2
    mov r8d, %3
    xor r9d, r9d
    call inv_set
%endmacro

; inv_add(id, count, damage)
%macro ADD_ITEM 3
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    call inv_add
%endmacro

; a check made of several conditions: BEGIN, conditions, DONE "name"
%macro BEGIN 0
    mov r15d, 1
%endmacro
%macro DONE 1
    mov edx, r15d
    CHECK %1
%endmacro
; condition: a 32-bit value equals
%macro IS 2
    xor edx, edx
    cmp dword %1, %2
    sete dl
    and r15d, edx
%endmacro
%macro EAX_IS 1
    IS eax, %1
%endmacro
; condition: the stack holds (id, count); empty = all zero
%macro HAS 3
    xor edx, edx
    %if (%3) == 0
    cmp qword [%1], 0
    sete dl
    %else
    cmp word [%1 + ST_ID], %2
    jne %%no
    cmp byte [%1 + ST_COUNT], %3
    sete dl
%%no:
    %endif
    and r15d, edx
%endmacro

%macro CLICK 2
    lea rcx, [%1]
    mov edx, %2
    call inv_click
%endmacro
%macro TAKE_OUT 0
    lea rcx, [inv_craft_out]
    call inv_take_output
%endmacro

%define MAIN(i)  (inv_main + (i) * STACK_SIZE)
%define ARMOR(i) (inv_armor + (i) * STACK_SIZE)
%define CRAFT(i) (inv_craft + (i) * STACK_SIZE)

section .bss
alignb 16
t_snapshot:   resb INV_BYTES
t_buf:        resb INV_BYTES + 64
t_entity:     resb ENT_SIZE
t_real_spawn: resq 1
t_calls:      resd 1
t_total:      resd 1
t_id:         resd 1
t_count:      resd 1
t_dmg:        resd 1
t_fail:       resd 1

section .text

; stands in for itement_spawn: records the call
t_fake_spawn:
    inc dword [t_calls]
    mov [t_id], ecx
    mov [t_count], edx
    mov [t_dmg], r8d
    add [t_total], edx
    xor eax, eax
    cmp dword [t_fail], 0
    jne .done
    lea rax, [t_entity]
.done:
    ret

t_hook_spawn:
    mov rax, [inv_spawn_fn]
    mov [t_real_spawn], rax
    lea rax, [t_fake_spawn]
    mov [inv_spawn_fn], rax
    xor eax, eax
    mov [t_calls], eax
    mov [t_total], eax
    mov [t_fail], eax
    ret

t_unhook_spawn:
    mov rax, [t_real_spawn]
    mov [inv_spawn_fn], rax
    ret

; edx = 1 if all 46 stacks are zero
t_all_empty:
    lea rax, [inv_main]
    mov ecx, INV_STACKS
    xor edx, edx
.next:
    cmp qword [rax + rcx * STACK_SIZE - STACK_SIZE], 0
    jne .no
    dec ecx
    jnz .next
    mov edx, 1
.no:
    ret

; press and release the drop key, one frame
t_press_q:
    PROC_BEGIN
    SEND WM_KEYDOWN, 'Q'
    RUN 1
    SEND WM_KEYUP, 'Q'
    PROC_END

; a varied inventory: every part used
t_fill:
    PROC_BEGIN
    call inv_clear
    PUT MAIN(0), B_DIRT, 64
    PUT MAIN(20), I_WOOD_PICK, 1
    mov word [MAIN(20) + ST_DMG], 5
    PUT MAIN(35), I_ARROW, 12
    PUT ARMOR(0), I_IRON_HELMET, 1
    mov word [ARMOR(0) + ST_DMG], 40
    PUT CRAFT(2), I_STICK, 3
    PUT inv_cursor, I_COAL, 7
    PROC_END

t_snap:
    sub rsp, 40
    lea rcx, [t_snapshot]
    lea rdx, [inv_main]
    mov r8d, INV_BYTES
    call mem_copy
    add rsp, 40
    ret

; edx = 1 if the inventory equals the snapshot
t_same:
    push rsi
    push rdi
    lea rsi, [inv_main]
    lea rdi, [t_snapshot]
    mov ecx, INV_BYTES
    xor edx, edx
    repe cmpsb
    sete dl
    pop rdi
    pop rsi
    ret

; ---------------------------------------------------------------- stacking
TEST test_inv_add, "inv: stacking to 64, single tools, overflow"
test_inv_add:
    PROC_BEGIN
    call inv_clear
    BEGIN
    ADD_ITEM B_DIRT, 100, 0
    EAX_IS 0
    HAS MAIN(0), B_DIRT, 64
    HAS MAIN(1), B_DIRT, 36
    ADD_ITEM B_DIRT, 30, 0
    EAX_IS 0
    HAS MAIN(1), B_DIRT, 64
    HAS MAIN(2), B_DIRT, 2
    DONE "blocks stack to 64 and spill into the next slot"

    call inv_clear
    PUT MAIN(12), B_DIRT, 10
    BEGIN
    ADD_ITEM B_DIRT, 5, 0
    HAS MAIN(12), B_DIRT, 15
    HAS MAIN(0), 0, 0
    DONE "an existing stack is topped up before an empty slot"

    call inv_clear
    BEGIN
    ADD_ITEM I_WOOD_PICK, 3, 0
    EAX_IS 0
    HAS MAIN(0), I_WOOD_PICK, 1
    HAS MAIN(1), I_WOOD_PICK, 1
    HAS MAIN(2), I_WOOD_PICK, 1
    ADD_ITEM I_IRON_PICK, 1, 40
    movzx eax, word [MAIN(3) + ST_DMG]
    EAX_IS 40
    ADD_ITEM I_APPLE, 2, 0
    HAS MAIN(4), I_APPLE, 1
    HAS MAIN(5), I_APPLE, 1
    DONE "tools and food take one slot each and keep their damage"

    call inv_clear
    BEGIN
    ADD_ITEM B_STONE, INV_MAIN * 64 + 7, 0
    EAX_IS 7
    HAS MAIN(35), B_STONE, 64
    ADD_ITEM B_DIRT, 3, 0
    EAX_IS 3
    HAS ARMOR(0), 0, 0
    HAS inv_cursor, 0, 0
    DONE "a full inventory returns what did not fit"

    call inv_clear
    BEGIN
    ADD_ITEM 999, 5, 0
    EAX_IS 5
    ADD_ITEM 0, 5, 0
    EAX_IS 5
    ADD_ITEM B_DIRT, 0, 0
    EAX_IS 0
    ADD_ITEM B_DIRT, -4, 0
    EAX_IS 0
    HAS MAIN(0), 0, 0
    DONE "unknown ids and empty counts add nothing"
    PROC_END

TEST test_inv_helpers, "inv: set, take, count, remove, held"
test_inv_helpers:
    PROC_BEGIN
    call inv_clear
    BEGIN
    PUT MAIN(0), B_DIRT, 100
    HAS MAIN(0), B_DIRT, 64
    PUT MAIN(0), I_APPLE, 5
    HAS MAIN(0), I_APPLE, 1
    PUT MAIN(0), 999, 5
    HAS MAIN(0), 0, 0
    PUT MAIN(0), B_DIRT, 0
    HAS MAIN(0), 0, 0
    DONE "inv_set clamps to the stack limit"

    BEGIN
    PUT MAIN(0), B_DIRT, 10
    lea rcx, [MAIN(0)]
    mov edx, 3
    call inv_take
    EAX_IS 3
    HAS MAIN(0), B_DIRT, 7
    lea rcx, [MAIN(0)]
    mov edx, 50
    call inv_take
    EAX_IS 7
    HAS MAIN(0), 0, 0
    lea rcx, [MAIN(0)]
    mov edx, 1
    call inv_take
    EAX_IS 0
    DONE "inv_take empties the stack at zero"

    call inv_clear
    PUT MAIN(2), I_ARROW, 5
    PUT MAIN(3), B_DIRT, 9
    PUT MAIN(30), I_ARROW, 64
    BEGIN
    mov ecx, I_ARROW
    call inv_count
    EAX_IS 69
    mov ecx, I_ARROW
    mov edx, 7
    call inv_remove
    EAX_IS 7
    HAS MAIN(2), 0, 0
    HAS MAIN(30), I_ARROW, 62
    mov ecx, I_ARROW
    mov edx, 500
    call inv_remove
    EAX_IS 62
    mov ecx, I_ARROW
    call inv_count
    EAX_IS 0
    HAS MAIN(3), B_DIRT, 9
    DONE "inv_count and inv_remove work across slots"

    BEGIN
    mov dword [slot], 3
    call inv_held
    lea rcx, [MAIN(3)]
    xor edx, edx
    cmp rax, rcx
    sete dl
    and r15d, edx
    mov dword [slot], 0
    DONE "inv_held is the selected hotbar slot"
    PROC_END

; ---------------------------------------------------------------- durability
%macro DURA 3                            ; stack, left, max
    lea rcx, [%1]
    call inv_durability
    mov ebx, edx
    EAX_IS %2
    IS ebx, %3
%endmacro
%macro WEAR 3                            ; stack, uses, expected eax
    lea rcx, [%1]
    mov edx, %2
    call inv_wear
    EAX_IS %3
%endmacro

TEST test_inv_wear, "inv: tools wear out after their uses"
test_inv_wear:
    PROC_BEGIN
    call inv_clear
    PUT MAIN(0), I_WOOD_PICK, 1
    BEGIN
    DURA MAIN(0), 33, 33
    WEAR MAIN(0), 32, 0
    DURA MAIN(0), 1, 33
    HAS MAIN(0), I_WOOD_PICK, 1
    WEAR MAIN(0), 1, 1
    HAS MAIN(0), 0, 0
    DONE "a wooden pickaxe breaks on its 33rd use"

    PUT MAIN(1), I_BOW, 1
    PUT MAIN(2), B_DIRT, 5
    BEGIN
    DURA MAIN(1), 0, 0
    DURA MAIN(2), 0, 0
    DURA MAIN(3), 0, 0
    WEAR MAIN(1), 1000, 0
    WEAR MAIN(2), 1000, 0
    HAS MAIN(1), I_BOW, 1
    HAS MAIN(2), B_DIRT, 5
    PUT MAIN(4), I_FLINT_STEEL, 1
    DURA MAIN(4), 65, 65
    DONE "bows and blocks never wear"
    PROC_END

; ---------------------------------------------------------------- clicks
TEST test_inv_click, "inv: screen clicks pick, place, halve, merge, swap"
test_inv_click:
    PROC_BEGIN
    call inv_clear
    PUT MAIN(0), B_DIRT, 5
    BEGIN
    CLICK MAIN(0), 2
    HAS inv_cursor, B_DIRT, 3
    HAS MAIN(0), B_DIRT, 2
    DONE "right click takes the larger half"
    BEGIN
    CLICK MAIN(1), 2
    HAS MAIN(1), B_DIRT, 1
    HAS inv_cursor, B_DIRT, 2
    CLICK MAIN(1), 2
    HAS MAIN(1), B_DIRT, 2
    HAS inv_cursor, B_DIRT, 1
    DONE "right click places one"
    BEGIN
    CLICK MAIN(1), 1
    HAS MAIN(1), B_DIRT, 3
    HAS inv_cursor, 0, 0
    CLICK MAIN(1), 1
    HAS inv_cursor, B_DIRT, 3
    HAS MAIN(1), 0, 0
    DONE "left click puts down and picks up whole stacks"

    PUT MAIN(2), B_DIRT, 63
    BEGIN
    CLICK MAIN(2), 1
    HAS MAIN(2), B_DIRT, 64
    HAS inv_cursor, B_DIRT, 2
    CLICK MAIN(2), 1
    HAS MAIN(2), B_DIRT, 64
    HAS inv_cursor, B_DIRT, 2
    CLICK MAIN(2), 2
    HAS inv_cursor, B_DIRT, 2
    DONE "merging stops at 64"

    PUT MAIN(3), B_STONE, 10
    PUT MAIN(4), B_PLANKS, 4
    BEGIN
    CLICK MAIN(3), 1
    HAS MAIN(3), B_DIRT, 2
    HAS inv_cursor, B_STONE, 10
    CLICK MAIN(4), 2
    HAS MAIN(4), B_STONE, 10
    HAS inv_cursor, B_PLANKS, 4
    CLICK MAIN(5), 1
    HAS MAIN(5), B_PLANKS, 4
    HAS inv_cursor, 0, 0
    CLICK MAIN(6), 1
    CLICK MAIN(6), 2
    HAS inv_cursor, 0, 0
    CLICK MAIN(5), 3
    HAS MAIN(5), B_PLANKS, 4
    DONE "different items swap"

    call inv_clear
    PUT MAIN(0), I_WOOD_PICK, 1
    mov word [MAIN(0) + ST_DMG], 3
    PUT inv_cursor, I_WOOD_PICK, 1
    BEGIN
    CLICK MAIN(0), 1
    movzx eax, word [MAIN(0) + ST_DMG]
    EAX_IS 0
    movzx eax, word [inv_cursor + ST_DMG]
    EAX_IS 3
    DONE "tools swap instead of stacking"

    call inv_clear
    PUT inv_cursor, B_DIRT, 4
    BEGIN
    CLICK ARMOR(0), 1
    CLICK ARMOR(0), 2
    HAS ARMOR(0), 0, 0
    HAS inv_cursor, B_DIRT, 4
    PUT inv_cursor, I_IRON_CHEST, 1
    CLICK ARMOR(0), 1
    HAS ARMOR(0), 0, 0
    CLICK ARMOR(1), 1
    HAS ARMOR(1), I_IRON_CHEST, 1
    HAS inv_cursor, 0, 0
    mov eax, [p_armor_pts]
    EAX_IS 8
    CLICK ARMOR(1), 1
    HAS inv_cursor, I_IRON_CHEST, 1
    mov eax, [p_armor_pts]
    EAX_IS 0
    PUT ARMOR(0), I_IRON_HELMET, 1
    PUT inv_cursor, I_DIAMOND_HELMET, 1
    CLICK ARMOR(0), 1
    HAS ARMOR(0), I_DIAMOND_HELMET, 1
    HAS inv_cursor, I_IRON_HELMET, 1
    PUT inv_cursor, B_DIRT, 1
    CLICK ARMOR(0), 1
    HAS ARMOR(0), I_DIAMOND_HELMET, 1
    HAS inv_cursor, B_DIRT, 1
    DONE "armour slots take only their own piece"

    call inv_clear
    PUT inv_craft_out, B_PLANKS, 4
    BEGIN
    CLICK inv_craft_out, 1
    HAS inv_craft_out, B_PLANKS, 4
    HAS inv_cursor, 0, 0
    TAKE_OUT
    EAX_IS 1
    HAS inv_craft_out, 0, 0
    HAS inv_cursor, B_PLANKS, 4
    PUT inv_craft_out, B_PLANKS, 4
    TAKE_OUT
    EAX_IS 1
    HAS inv_cursor, B_PLANKS, 8
    TAKE_OUT
    EAX_IS 0
    PUT inv_cursor, B_PLANKS, 62
    PUT inv_craft_out, B_PLANKS, 4
    TAKE_OUT
    EAX_IS 0
    HAS inv_craft_out, B_PLANKS, 4
    HAS inv_cursor, B_PLANKS, 62
    PUT inv_cursor, B_STONE, 1
    TAKE_OUT
    EAX_IS 0
    HAS inv_cursor, B_STONE, 1
    DONE "a result stack moves to the cursor whole or not at all"
    PROC_END

; ---------------------------------------------------------------- armour
%macro POINTS 1
    call inv_armor_points
    EAX_IS %1
%endmacro

TEST test_inv_armor, "inv: armour points fall with wear"
test_inv_armor:
    PROC_BEGIN
    call inv_clear
    BEGIN
    POINTS 0
    PUT ARMOR(0), I_IRON_HELMET, 1
    POINTS 3
    PUT ARMOR(0), I_DIAMOND_HELMET, 1
    PUT ARMOR(1), I_DIAMOND_CHEST, 1
    PUT ARMOR(2), I_DIAMOND_LEGS, 1
    PUT ARMOR(3), I_DIAMOND_BOOTS, 1
    POINTS 20
    DONE "a new full set is 20 points"

    PUT ARMOR(0), I_IRON_HELMET, 1
    PUT ARMOR(1), I_IRON_CHEST, 1
    PUT ARMOR(2), I_IRON_LEGS, 1
    PUT ARMOR(3), I_IRON_BOOTS, 1
    mov word [ARMOR(1) + ST_DMG], 96
    BEGIN
    POINTS 17                        ; 19 * 564 / 660 + 1
    mov word [ARMOR(1) + ST_DMG], 0
    mov ecx, 132                     ; the helmet's whole durability
    call inv_armor_wear
    HAS ARMOR(0), 0, 0
    HAS ARMOR(1), I_IRON_CHEST, 1
    mov eax, [p_armor_pts]
    EAX_IS 5                         ; 16 * 132 / 528 + 1
    mov ecx, 0
    call inv_armor_wear
    POINTS 5
    mov ecx, 1000
    call inv_armor_wear
    HAS ARMOR(1), 0, 0
    HAS ARMOR(3), 0, 0
    mov eax, [p_armor_pts]
    EAX_IS 0
    DONE "damage wears the pieces and breaks them"

    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call inv_clear
    PUT ARMOR(3), I_GOLD_BOOTS, 1
    mov dword [p_armor_pts], 0
    RUN 6
    BEGIN
    mov eax, [p_armor_pts]
    EAX_IS 3
    DONE "p_armor_pts follows the worn set each tick"
    call inv_clear
    PROC_END

; ---------------------------------------------------------------- dropping
TEST test_inv_q, "inv: Q drops one held item"
test_inv_q:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    call inv_clear
    call t_hook_spawn
    mov dword [slot], 2
    PUT MAIN(2), B_DIRT, 3
    mov dword [yaw], 0
    mov dword [pitch], 0
    BEGIN
    SEND WM_KEYDOWN, 'Q'
    RUN 1
    IS [t_calls], 1
    IS [t_id], B_DIRT
    IS [t_count], 1
    HAS MAIN(2), B_DIRT, 2
    RUN 5                            ; still held: no more
    IS [t_calls], 1
    SEND WM_KEYUP, 'Q'
    DONE "Q throws exactly one item per press"

    BEGIN
    movss xmm0, [t_entity + E_VZ]    ; yaw 0 looks along +z
    IN_RANGE 0.29, 0.31
    and r15d, edx
    movss xmm0, [t_entity + E_VX]
    IN_RANGE -0.01, 0.01
    and r15d, edx
    movss xmm0, [t_entity + E_VY]
    IN_RANGE 0.09, 0.11
    and r15d, edx
    IS [t_entity + E_AGE], -30
    mov eax, [player_x]
    IS [itement_pos], eax
    movss xmm0, [itement_pos + 4]
    subss xmm0, [player_y]
    IN_RANGE 1.0, 1.6
    and r15d, edx
    DONE "it flies forwards from the hand with a pickup delay"

    mov dword [yaw], __float32__(1.5707964)
    mov dword [pitch], __float32__(-1.5)
    call t_press_q
    BEGIN
    movss xmm0, [t_entity + E_VX]
    IN_RANGE 0.015, 0.03             ; 0.3 cos(1.5)
    and r15d, edx
    movss xmm0, [t_entity + E_VY]
    IN_RANGE -0.21, -0.19
    and r15d, edx
    HAS MAIN(2), B_DIRT, 1
    DONE "the throw follows the view"

    mov dword [t_fail], 1
    call t_press_q
    BEGIN
    HAS MAIN(2), B_DIRT, 1
    DONE "nothing is lost when no entity can be made"
    mov dword [t_fail], 0

    lea rcx, [screen_pause]
    call ui_open
    mov dword [t_calls], 0
    call t_press_q
    call ui_close_all
    mov dword [p_dead], 1
    call t_press_q
    mov dword [p_dead], 0
    BEGIN
    IS [t_calls], 0
    HAS MAIN(2), B_DIRT, 1
    DONE "no drop with a screen open or when dead"

    call t_press_q
    BEGIN
    HAS MAIN(2), 0, 0
    IS [t_calls], 1
    call t_press_q                   ; empty hand
    IS [t_calls], 1
    DONE "the last item empties the slot; an empty hand drops nothing"

    PUT inv_cursor, B_STONE, 20
    BEGIN
    lea rcx, [inv_cursor]
    mov edx, 64
    call inv_throw
    EAX_IS 20
    IS [t_count], 20
    HAS inv_cursor, 0, 0
    DONE "inv_throw drops a whole stack at once"
    call t_unhook_spawn
    mov dword [slot], 0
    PROC_END

TEST test_inv_death, "inv: death drops the whole inventory"
test_inv_death:
    PROC_BEGIN
    call t_hook_spawn
    call t_fill
    PUT inv_craft_out, B_PLANKS, 4
    mov dword [p_armor_pts], 3
    call inv_drop_all
    BEGIN
    IS [t_calls], 6
    IS [t_total], 64 + 1 + 12 + 1 + 3 + 7
    call t_all_empty
    and r15d, edx
    IS [p_armor_pts], 0
    DONE "every real stack becomes an entity, the preview does not"
    BEGIN
    movss xmm0, [t_entity + E_VX]
    mulss xmm0, xmm0
    movss xmm1, [t_entity + E_VZ]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    IN_RANGE 0.0, 0.2501
    and r15d, edx
    movss xmm0, [t_entity + E_VY]
    IN_RANGE 0.19, 0.21
    and r15d, edx
    IS [t_entity + E_AGE], -30
    DONE "dropped stacks scatter"

    call t_fill
    mov dword [t_fail], 1
    call inv_drop_all
    BEGIN
    call t_all_empty
    and r15d, edx
    DONE "the inventory is empty after death even with no room"
    call t_unhook_spawn
    PROC_END

; ---------------------------------------------------------------- persistence
TEST test_inv_save, "inv: level data round trip"
test_inv_save:
    PROC_BEGIN
    call t_fill
    call t_snap
    BEGIN
    lea rcx, [t_buf]
    mov edx, 100
    call inv_level_save
    EAX_IS 0
    lea rcx, [t_buf]
    mov edx, INV_BYTES + 64
    call inv_level_save
    EAX_IS INV_BYTES
    call inv_clear
    lea rcx, [t_buf]
    mov edx, INV_BYTES
    call inv_level_load
    call t_same
    and r15d, edx
    mov eax, [p_armor_pts]
    EAX_IS 2                         ; (3 - 1) * 92 / 132 + 1
    DONE "save and load restore every stack"

    ; nonsense in the file
    mov byte [t_buf + 0 * STACK_SIZE + ST_COUNT], 200
    mov word [t_buf + 20 * STACK_SIZE + ST_ID], 999
    mov word [t_buf + INV_MAIN * STACK_SIZE + ST_ID], B_DIRT
    mov byte [t_buf + 35 * STACK_SIZE + ST_COUNT], 0
    lea rcx, [t_buf]
    mov edx, INV_BYTES
    call inv_level_load
    BEGIN
    HAS MAIN(0), B_DIRT, 64
    HAS MAIN(20), 0, 0
    HAS MAIN(35), 0, 0
    HAS ARMOR(0), 0, 0
    HAS CRAFT(2), I_STICK, 3
    DONE "bad stacks are dropped on load"
    lea rcx, [t_buf]
    mov edx, 7
    call inv_level_load
    BEGIN
    call t_all_empty
    and r15d, edx
    DONE "a damaged section leaves the inventory empty"

    ; through level.dat in the self-test slot
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call save_select_slot
    call t_fill
    call t_snap
    mov dword [slot], 4
    BEGIN
    call save_level_write
    EAX_IS 1
    call inv_clear
    mov dword [slot], 0
    call save_level_read
    EAX_IS 1
    call t_same
    and r15d, edx
    IS [slot], 4
    DONE "level.dat keeps the inventory and the selected slot"
    xor ecx, ecx
    call save_delete_world
    call save_disable
    call inv_clear
    mov dword [slot], 0
    PROC_END
