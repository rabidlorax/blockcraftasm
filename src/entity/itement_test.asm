; Blockcraft ASM - tests of dropped items, arrows, the bow and paintings.
; Owner: P16 ENTITIES.
%include "testlib.inc"
%include "entity/entdata.inc"

%define TEST_SEED 12345
%define FLOOR     90                     ; stone floor of the arena, air above

section .rdata align=4
e_half:     dd 0.5

section .bss
alignb 16
e_save:     resb 4 * ENT_SIZE
e_pos:      resd 3
e_vel:      resd 3
e_box:      resd 6
e_tick:     resq 1                       ; hooks put aside
e_hurt:     resq 1
e_hits:     resd 1
e_hp:       resd 1
e_take:     resd 1

section .text

; ---------------------------------------------------------------- helpers
; a world of chunk radius ecx with a flat floor, x -8..8, z -8..72
e_arena:
    PROC_BEGIN
    mov edx, ecx
    mov ecx, TEST_SEED
    call t_world
    xor ecx, ecx
    mov edx, FLOOR + 1
    xor r8d, r8d
    call game_teleport               ; origin (0, 0): relative = absolute
    call chunks_load_sync
    mov r13d, -8
.z:
    mov r12d, -8
.x:
    mov r14d, FLOOR
.y:
    xor r9d, r9d
    cmp r14d, FLOOR
    jne .set
    mov r9d, B_STONE
.set:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call world_set_raw
    inc r14d
    cmp r14d, WORLD_H
    jb .y
    inc r12d
    cmp r12d, 8
    jle .x
    inc r13d
    cmp r13d, 72
    jle .z
    call entity_clear_all
    call inv_clear
    mov dword [p_dead], 0
    mov dword [slot], 0
    STAND 0.5, 91.0, 0.5, 0.0, 0.0
    PROC_END

; eax = living entities of type ecx
e_count:
    xor eax, eax
    lea rdx, [entities]
    mov r8d, ENT_MAX
.next:
    mov r9d, [rdx + E_FLAGS]
    and r9d, EF_ACTIVE | EF_DEAD
    cmp r9d, EF_ACTIVE
    jne .skip
    cmp [rdx + E_TYPE], ecx
    jne .skip
    inc eax
.skip:
    add rdx, ENT_SIZE
    dec r8d
    jnz .next
    ret

; rax = first living entity of type ecx, or 0
e_first:
    lea rax, [entities]
    mov r8d, ENT_MAX
.next:
    mov r9d, [rax + E_FLAGS]
    and r9d, EF_ACTIVE | EF_DEAD
    cmp r9d, EF_ACTIVE
    jne .skip
    cmp [rax + E_TYPE], ecx
    je .done
.skip:
    add rax, ENT_SIZE
    dec r8d
    jnz .next
    xor eax, eax
.done:
    ret

; run ecx entity ticks
e_ticks:
    PROC_BEGIN
    mov ebx, ecx
.next:
    call entity_tick_all
    dec ebx
    jnz .next
    PROC_END

; an item (ecx id, edx count) at rest at itement_pos -> rax
e_item:
    sub rsp, 40
    xor r8d, r8d
    call itement_spawn
    test rax, rax
    jz .done
    xor ecx, ecx
    mov [rax + E_VX], ecx
    mov [rax + E_VY], ecx
    mov [rax + E_VZ], ecx
.done:
    add rsp, 40
    ret

%macro TITEM 5                           ; x, y, z, id, count -> rax
    mov dword [itement_pos], __float32__(%1)
    mov dword [itement_pos + 4], __float32__(%2)
    mov dword [itement_pos + 8], __float32__(%3)
    mov ecx, %4
    mov edx, %5
    call e_item
%endmacro

%macro ARROW 7                           ; position, velocity, owner -> rax
    mov dword [e_pos], __float32__(%1)
    mov dword [e_pos + 4], __float32__(%2)
    mov dword [e_pos + 8], __float32__(%3)
    mov dword [e_vel], __float32__(%4)
    mov dword [e_vel + 4], __float32__(%5)
    mov dword [e_vel + 8], __float32__(%6)
    lea rcx, [e_pos]
    lea rdx, [e_vel]
    mov r8d, %7
    call arrow_shoot
%endmacro

; tick until the arrow rbx sticks (400 ticks at most)
e_fly:
    PROC_BEGIN
    mov esi, 400
.next:
    cmp dword [rbx + AR_STUCK], 0
    jne .done
    call entity_tick_all
    dec esi
    jnz .next
.done:
    PROC_END

%macro TICKS 1
    mov ecx, %1
    call e_ticks
%endmacro

%macro RAW 4                             ; x, y, z, id
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call world_set_raw
%endmacro

; edx = 1 if there are %2 living entities of type %1
%macro COUNT_IS 2
    mov ecx, %1
    call e_count
    xor edx, edx
    cmp eax, %2
    sete dl
%endmacro

; edx = 1 if the inventory holds %2 of item %1
%macro HOLDS 2
    mov ecx, %1
    call inv_count
    xor edx, edx
    cmp eax, %2
    sete dl
%endmacro

; and edx with a condition on a dword: AND_IF address, value, jcc-when-false
%macro AND_IF 3
    cmp dword %1, %2
    %3 %%false
    jmp %%true
%%false:
    xor edx, edx
%%true:
%endmacro

%macro PUT 4                             ; stack index, id, count, damage
    lea rcx, [inv_main + (%1) * STACK_SIZE]
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call inv_set
%endmacro

; ---------------------------------------------------------------- items
TEST e_test_pickup, "ent: items fall, lie and are picked up after their delay"
e_test_pickup:
    PROC_BEGIN
    mov ecx, 2
    call e_arena
    TITEM 5.5, 94.0, 5.5, B_DIRT, 3
    mov rbx, rax
    xor edx, edx
    test rax, rax
    setnz dl
    CHECK "itement_spawn makes an item entity"
    TICKS 40
    movss xmm0, [rbx + E_Y]
    IN_RANGE 90.999, 91.01
    test dword [rbx + E_FLAGS], EF_GROUND
    jnz .landed
    xor edx, edx
.landed:
    CHECK "an item falls and lies on the floor"
    HOLDS B_DIRT, 0
    CHECK "out of reach it stays there"
    STAND 5.5, 91.0, 4.5, 0.0, 0.0
    TICKS 1
    HOLDS B_DIRT, 3
    CHECK "walking up to it picks it up"
    TICKS 5
    COUNT_IS ET_ITEM, 0
    CHECK "and it flies into the player and is gone"

    call inv_clear
    call entity_clear_all
    TITEM 5.5, 91.0, 5.5, B_DIRT, 1
    TICKS 9
    HOLDS B_DIRT, 0
    mov r15d, edx
    TICKS 1
    HOLDS B_DIRT, 1
    and edx, r15d
    CHECK "a dropped block can be picked up after 10 ticks"
    TITEM 5.5, 91.0, 5.5, B_DIRT, 1
    mov dword [rax + E_AGE], -30
    TICKS 39
    HOLDS B_DIRT, 1
    mov r15d, edx
    TICKS 1
    HOLDS B_DIRT, 2
    and edx, r15d
    CHECK "a thrown item only after 40"

    call entity_clear_all
    xor ebx, ebx
.fill:
    lea rcx, [inv_main]
    lea rcx, [rcx + rbx * STACK_SIZE]
    mov edx, B_STONE
    mov r8d, 64
    xor r9d, r9d
    call inv_set
    inc ebx
    cmp ebx, INV_MAIN
    jb .fill
    TITEM 5.5, 91.0, 5.5, B_DIRT, 5
    mov rbx, rax
    TICKS 20
    COUNT_IS ET_ITEM, 1
    cmp byte [rbx + IT_COUNT], 5
    je .kept
    xor edx, edx
.kept:
    CHECK "a full inventory leaves the item lying"
    PUT 0, B_DIRT, 62, 0
    TICKS 1
    HOLDS B_DIRT, 64
    cmp byte [rbx + IT_COUNT], 3
    je .part
    xor edx, edx
.part:
    CHECK "what does not fit stays in the entity"
    PROC_END

TEST e_test_stacks, "ent: items merge, expire, burn and leave blocks"
e_test_stacks:
    PROC_BEGIN
    mov ecx, 2
    call e_arena
    STAND -6.5, 91.0, -6.5, 0.0, 0.0
    TITEM 5.5, 91.0, 5.5, B_DIRT, 2
    TITEM 5.9, 91.0, 5.5, B_DIRT, 3
    TICKS 16
    COUNT_IS ET_ITEM, 1
    mov r15d, edx
    mov ecx, ET_ITEM
    call e_first
    xor edx, edx
    test rax, rax
    jz .merged
    cmp byte [rax + IT_COUNT], 5
    sete dl
.merged:
    and edx, r15d
    CHECK "equal stacks lying together merge"
    call entity_clear_all
    TITEM 5.5, 91.0, 5.5, B_DIRT, 40
    TITEM 5.7, 91.0, 5.5, B_DIRT, 30
    TITEM 5.5, 91.0, 5.7, B_STONE, 1
    TICKS 16
    COUNT_IS ET_ITEM, 3
    CHECK "not past 64 and not different kinds"

    call entity_clear_all
    TITEM 5.5, 91.0, 5.5, B_DIRT, 1
    mov dword [rax + E_AGE], 5998
    TICKS 1
    COUNT_IS ET_ITEM, 1
    mov r15d, edx
    TICKS 1
    COUNT_IS ET_ITEM, 0
    and edx, r15d
    CHECK "an item vanishes after 5 minutes"

    RAW 3, 91, 3, B_LAVA
    TITEM 3.5, 92.0, 3.5, B_DIRT, 1
    TICKS 30
    COUNT_IS ET_ITEM, 0
    CHECK "lava destroys items"
    RAW -3, 91, 3, B_FIRE
    TITEM -2.5, 91.0, 3.5, B_DIRT, 1
    TICKS 10
    COUNT_IS ET_ITEM, 0
    CHECK "so does fire"

    RAW 2, 91, 2, B_STONE
    TITEM 2.3, 91.2, 2.5, B_DIRT, 1
    mov rbx, rax
    TICKS 30
    lea rcx, [rbx + E_X]
    movss xmm1, [rbx + E_HW]
    movss xmm2, [rbx + E_H]
    call phys_box_collides
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "an item buried by a block slides out"
    PROC_END

TEST e_test_throw, "ent: Q throws an item that is not caught at once"
e_test_throw:
    PROC_BEGIN
    mov ecx, 2
    call e_arena
    PUT 0, B_DIRT, 5, 0
    SEND WM_KEYDOWN, 'Q'
    RUN 1
    SEND WM_KEYUP, 'Q'
    HOLDS B_DIRT, 4
    mov r15d, edx
    mov ecx, ET_ITEM
    call e_first
    xor edx, edx
    test rax, rax
    jz .thrown
    cmp dword [rax + E_AGE], 0
    jge .thrown
    movss xmm0, [rax + E_VZ]
    IN_RANGE 0.2, 0.4
.thrown:
    and edx, r15d
    CHECK "one item leaves the hand, forward, with the long delay"
    PROC_END

; ---------------------------------------------------------------- arrows
TEST e_test_arc, "ent: arrows fly Infdev's arc, stick and fall again"
e_test_arc:
    PROC_BEGIN
    mov ecx, 5
    call e_arena
    STAND -6.5, 91.0, -6.5, 0.0, 0.0
    ARROW 0.5, 92.52, 0.5, 0.0, 0.0, 1.5, 0
    mov rbx, rax
    call e_fly
    movss xmm0, [rbx + E_Z]
    subss xmm0, [e_half]
    IN_RANGE 13.0, 17.0
    CHECK "a level shot flies about 15 blocks"
    movss xmm0, [rbx + E_Y]
    IN_RANGE 90.999, 91.1
    AND_IF [rbx + AR_STUCK], 1, jne
    CHECK "and sticks in the floor, not inside it"
    xor edx, edx
    test dword [rbx + E_FLAGS], EF_NOSAVE
    setnz dl
    CHECK "arrows are not saved"
    call entity_clear_all
    ARROW 0.5, 92.52, 0.5, 0.0, 0.92349, 1.18202, 0
    mov rbx, rax
    call e_fly
    movss xmm0, [rbx + E_Z]
    subss xmm0, [e_half]
    IN_RANGE 47.0, 56.0
    CHECK "at 38 degrees about 52 blocks"

    call entity_clear_all
    RAW 0, 92, 6, B_STONE
    ARROW 0.5, 93.0, 0.5, 0.0, 0.0, 1.5, 0
    mov rbx, rax
    call e_fly
    movss xmm0, [rbx + E_Z]
    IN_RANGE 5.9, 6.0
    AND_IF [rbx + AR_CZ], 6, jne
    AND_IF [rbx + AR_CY], 92, jne
    CHECK "it sticks in the face of a wall"
    RAW 0, 92, 6, B_AIR
    TICKS 60
    movss xmm0, [rbx + E_Y]
    IN_RANGE 90.99, 91.2
    AND_IF [rbx + AR_STUCK], 1, jne
    CHECK "it falls when the block goes, and lands"
    PROC_END

e_hurt_probe:
    inc dword [e_hits]
    mov [e_hp], edx
    mov eax, [e_take]
    ret

; a creature of type ecx that stands still, at (0.5, 91, z = xmm3) -> rax
e_creature:
    PROC_BEGIN 16
    movss LV(0), xmm3
    call entity_spawn
    mov rbx, rax
    mov rcx, rbx
    movss xmm1, [e_half]
    mov eax, __float32__(91.0)
    movd xmm2, eax
    movss xmm3, LV(0)
    call entity_set_pos
    mov rax, rbx
    PROC_END

TEST e_test_hits, "ent: arrows hit, bounce and come back"
e_test_hits:
    PROC_BEGIN
    mov ecx, 2
    call e_arena
    STAND -6.5, 91.0, -6.5, 0.0, 0.0
    mov eax, ET_PIG
    ETY_ROW rbx, rax
    mov rax, [rbx + ETY_TICK]
    mov [e_tick], rax
    mov rax, [rbx + ETY_HURT]
    mov [e_hurt], rax
    mov qword [rbx + ETY_TICK], 0
    lea rax, [e_hurt_probe]
    mov [rbx + ETY_HURT], rax
    mov ecx, ET_PIG
    mov eax, __float32__(8.5)
    movd xmm3, eax
    call e_creature
    mov dword [e_take], 1
    mov dword [e_hits], 0
    ARROW 0.5, 92.0, 0.5, 0.0, 0.0, 1.5, -1
    TICKS 10
    COUNT_IS ET_ARROW, 0
    AND_IF [e_hits], 1, jne
    AND_IF [e_hp], 4, jne
    CHECK "an arrow takes 4 hp from what it hits"
    mov dword [e_take], 0
    mov dword [e_hits], 0
    ARROW 0.5, 92.0, 0.5, 0.0, 0.0, 1.5, -1
    mov rsi, rax
    TICKS 10
    COUNT_IS ET_ARROW, 1
    AND_IF [e_hits], 0, je
    movss xmm0, [rsi + E_Z]
    comiss xmm0, [e_half]
    jb .no_bounce
    mov eax, __float32__(8.0)
    movd xmm1, eax
    comiss xmm0, xmm1
    jbe .bounced
.no_bounce:
    xor edx, edx
.bounced:
    CHECK "and bounces off what takes no damage"
    mov rax, [e_tick]
    mov [rbx + ETY_TICK], rax
    mov rax, [e_hurt]
    mov [rbx + ETY_HURT], rax
    call entity_clear_all

    ; peaceful: bounce off the player
    mov r15d, [opt_difficulty]
    mov dword [opt_difficulty], 0
    STAND 0.5, 91.0, 8.5, 0.0, 0.0
    ARROW 0.5, 92.0, 0.5, 0.0, 0.0, 1.5, 0
    mov rsi, rax
    TICKS 8
    COUNT_IS ET_ARROW, 1
    movss xmm0, [rsi + E_Z]
    mov eax, __float32__(8.0)
    movd xmm1, eax
    comiss xmm0, xmm1
    jbe .off_player
    xor edx, edx
.off_player:
    CHECK "on Peaceful arrows bounce off the player"
    mov [opt_difficulty], r15d

    ; the skeleton's shot
    call entity_clear_all
    STAND 0.5, 91.0, 0.5, 0.0, 0.0
    mov dword [itement_rand_state], 12345
    mov ecx, ET_SKELETON
    mov eax, __float32__(6.5)
    movd xmm3, eax
    call e_creature
    mov rsi, rax
    mov rcx, rax
    call arrow_shoot_player
    mov rbx, rax
    xor edx, edx
    test rax, rax
    jz .aimed
    mov eax, [rsi + E_UID]
    cmp [rbx + AR_OWNER], eax
    jne .aimed
    movss xmm0, [rbx + E_VZ]
    IN_RANGE -0.7, -0.4
.aimed:
    CHECK "a skeleton shoots toward the player"
    mov rcx, rsi
    call entity_remove
    mov r15d, 16
    mov dword [e_hits], 0            ; ticks on which the arrow was close
.watch:
    call entity_tick_all
    movss xmm0, [rbx + E_Z]
    mov eax, __float32__(2.0)
    movd xmm1, eax
    comiss xmm0, xmm1
    ja .far
    inc dword [e_hits]
.far:
    dec r15d
    jnz .watch
    xor edx, edx
    cmp dword [e_hits], 0
    setg dl
    CHECK "its lobbed arrow reaches him at 6 blocks"
    mov dword [p_health], 20

    ; collecting
    call entity_clear_all
    call inv_clear
    STAND 0.5, 91.0, -4.0, 0.0, 0.0
    ARROW 0.5, 92.5, 3.5, 0.0, -1.0, 0.0, -1
    TICKS 20
    COUNT_IS ET_ARROW, 1
    mov r15d, edx
    HOLDS I_ARROW, 0
    and edx, r15d
    CHECK "a stuck arrow out of reach stays"
    STAND 0.5, 91.0, 2.5, 0.0, 0.0
    TICKS 1
    COUNT_IS ET_ARROW, 0
    mov r15d, edx
    HOLDS I_ARROW, 1
    and edx, r15d
    CHECK "walking over your own arrow collects it"
    ARROW 0.5, 92.5, 6.5, 0.0, -1.0, 0.0, 0
    TICKS 20
    STAND 0.5, 91.0, 6.5, 0.0, 0.0
    TICKS 2
    COUNT_IS ET_ARROW, 1
    mov r15d, edx
    HOLDS I_ARROW, 1
    and edx, r15d
    CHECK "other arrows cannot be collected"
    PROC_END

; call the IR_USE of item %1 on stack 0, face 2
%macro USE 1
    mov eax, %1
    ITM_ROW rax, rax
    lea rcx, [inv_main]
    mov edx, 2
    xor r8d, r8d
    call [rax + IR_USE]
%endmacro

TEST e_test_bow, "ent: the bow fires at once and uses one arrow"
e_test_bow:
    PROC_BEGIN
    mov ecx, 2
    call e_arena
    PUT 0, I_BOW, 1, 0
    USE I_BOW
    mov r15d, eax
    COUNT_IS ET_ARROW, 0
    test r15d, r15d
    jz .dry
    xor edx, edx
.dry:
    CHECK "without arrows nothing happens"
    PUT 8, I_ARROW, 2, 0
    USE I_BOW
    mov r15d, eax
    HOLDS I_ARROW, 1
    cmp r15d, 1
    je .shot
    xor edx, edx
.shot:
    mov r15d, edx
    mov ecx, ET_ARROW
    call e_first
    xor edx, edx
    test rax, rax
    jz .flies
    cmp dword [rax + AR_OWNER], -1
    jne .flies
    movss xmm0, [rax + E_VZ]
    IN_RANGE 1.45, 1.55
.flies:
    and edx, r15d
    CHECK "a use shoots one arrow along the view"
    USE I_BOW
    USE I_BOW
    mov r15d, eax
    COUNT_IS ET_ARROW, 2
    test r15d, r15d
    jz .empty
    xor edx, edx
.empty:
    CHECK "each shot costs an arrow"
    PROC_END

; ---------------------------------------------------------------- paintings
%macro HANG 4                            ; x, y, z, face -> rax
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call painting_place
%endmacro

TEST e_test_paintings, "ent: paintings fit their wall and come down"
e_test_paintings:
    PROC_BEGIN
    mov ecx, 2
    call e_arena
    RAW 0, 100, 5, B_STONE
    HANG 0, 100, 5, 2
    xor edx, edx
    test rax, rax
    jz .single
    cmp dword [rax + PT_W], 1
    jne .single
    cmp dword [rax + PT_H], 1
    sete dl
.single:
    CHECK "on a single block only a 1x1 picture fits"
    HANG 0, 100, 5, 2
    xor edx, edx
    test rax, rax
    setz dl
    CHECK "no two paintings on one spot"
    HANG 0, 100, 5, 1
    xor edx, edx
    test rax, rax
    setz dl
    CHECK "none on floors"

    call entity_clear_all
    RAW 3, 100, 5, B_STONE
    RAW 2, 100, 5, B_STONE
    mov esi, 30
    mov edi, 1                       ; all fit
    xor r12d, r12d                   ; a wide one was seen
.two:
    HANG 3, 100, 5, 2
    test rax, rax
    jz .bad_two
    cmp dword [rax + PT_H], 1
    jne .bad_two
    cmp dword [rax + PT_W], 2
    jg .bad_two
    jne .next_two
    mov r12d, 1
    jmp .next_two
.bad_two:
    xor edi, edi
.next_two:
    call entity_clear_all
    dec esi
    jnz .two
    mov edx, edi
    and edx, r12d
    CHECK "two blocks side by side take 1 or 2 wide pictures"

    ; a wall x -6..6, y 91..98
    mov r12d, -6
.wx:
    mov r13d, 91
.wy:
    RAW r12d, r13d, 10, B_STONE
    inc r13d
    cmp r13d, 98
    jle .wy
    inc r12d
    cmp r12d, 6
    jle .wx
    mov esi, 40
    mov edi, 1
    xor r12d, r12d
.big:
    HANG 0, 93, 10, 2
    test rax, rax
    jz .bad_big
    mov rbx, rax
    mov rcx, rbx
    lea rdx, [e_box]
    call painting_box
    movss xmm0, [e_box]
    IN_RANGE -6.0, 6.0
    and edi, edx
    movss xmm0, [e_box + 12]
    IN_RANGE -5.0, 7.0
    and edi, edx
    movss xmm0, [e_box + 4]
    IN_RANGE 91.0, 98.0
    and edi, edx
    movss xmm0, [e_box + 16]
    IN_RANGE 92.0, 99.0
    and edi, edx
    movss xmm0, [e_box + 20]
    IN_RANGE 9.9, 10.0
    and edi, edx
    mov eax, [rbx + PT_W]
    imul eax, [rbx + PT_H]
    cmp eax, 4
    jl .next_big
    mov r12d, 1
    jmp .next_big
.bad_big:
    xor edi, edi
.next_big:
    call entity_clear_all
    dec esi
    jnz .big
    mov edx, edi
    and edx, r12d
    CHECK "a big wall takes big pictures, inside the wall"

    HANG 0, 100, 5, 2
    mov rbx, rax
    mov eax, ET_PAINTING
    ETY_ROW rax, rax
    mov rcx, rbx
    mov edx, 1
    xor r8d, r8d
    call [rax + ETY_HURT]
    TICKS 1
    COUNT_IS ET_PAINTING, 0
    mov r15d, edx
    mov ecx, ET_ITEM
    call e_first
    xor edx, edx
    test rax, rax
    jz .hit
    cmp word [rax + IT_ID], I_PAINTING
    sete dl
.hit:
    and edx, r15d
    CHECK "a hit takes it down as an item"

    call entity_clear_all
    HANG 0, 100, 5, 2
    TICKS 25
    COUNT_IS ET_PAINTING, 1
    mov r15d, edx
    RAW 0, 100, 5, B_AIR
    TICKS 25
    COUNT_IS ET_PAINTING, 0
    and r15d, edx
    COUNT_IS ET_ITEM, 1
    and edx, r15d
    CHECK "it drops when its wall goes, not before"

    call entity_clear_all
    RAW 0, 100, 5, B_STONE
    PUT 0, I_PAINTING, 2, 0
    mov dword [target_valid], 1
    mov dword [target_x], 0
    mov dword [target_y], 100
    mov dword [target_z], 5
    USE I_PAINTING
    mov r15d, eax
    USE I_PAINTING
    mov ebx, eax
    COUNT_IS ET_PAINTING, 1
    mov esi, edx
    HOLDS I_PAINTING, 1
    and edx, esi
    cmp r15d, 1
    jne .unused
    test ebx, ebx
    jz .used
.unused:
    xor edx, edx
.used:
    CHECK "using the item hangs one and uses it up"

    ARROW 0.5, 100.6, 1.5, 0.0, 0.0, 1.5, -1
    TICKS 5
    COUNT_IS ET_PAINTING, 0
    CHECK "an arrow knocks it down"

    call entity_clear_all
    HANG 0, 100, 5, 2
    mov rbx, rax
    mov r15d, [rbx + PT_ART]
    ARROW 0.5, 100.5, 3.0, 0.0, 0.0, 0.0, 0
    mov rcx, rbx
    call entity_chunk_of
    mov r12d, eax
    mov r13d, edx
    mov ecx, r12d
    mov edx, r13d
    lea r8, [e_save]
    mov r9d, 4 * ENT_SIZE
    call entity_chunk_save
    mov esi, eax
    call entity_clear_all
    mov ecx, r12d
    mov edx, r13d
    lea r8, [e_save]
    mov r9d, esi
    call entity_chunk_load
    COUNT_IS ET_PAINTING, 1
    mov edi, edx
    COUNT_IS ET_ARROW, 0
    and edi, edx
    mov ecx, ET_PAINTING
    call e_first
    xor edx, edx
    test rax, rax
    jz .loaded
    cmp [rax + PT_ART], r15d
    jne .loaded
    cmp dword [rax + PT_AY], 100
    sete dl
.loaded:
    and edx, edi
    CHECK "paintings are saved with their chunk, arrows not"
    mov dword [target_valid], 0
    call entity_clear_all
    call inv_clear
    PROC_END
