; Blockcraft ASM - tests of movement, health, death and spawning.
; Owner: P11 PLAYER.
%include "testlib.inc"
%include "player/health.inc"
%include "entity/entdata.inc"

%define TEST_SEED  12345
%define AIR_Y      90                    ; floor of the test arena

%macro HEALTH_IS 1
    xor edx, edx
    cmp dword [p_health], %1
    sete dl
%endmacro

; edx = 1 if the dword at %1 equals %2
%macro DW_IS 2
    xor edx, edx
    cmp dword [%1], %2
    sete dl
%endmacro

; fresh health for the next case
%macro HEAL_UP 0
    mov dword [p_health], 20
    mov dword [p_fall], 0
    mov dword [p_invuln], 0
    mov dword [p_fire], 0
    mov dword [p_air], 300
%endmacro

; a block with data
%macro SET_DATA 5
    SET_BLOCK %1, %2, %3, (%4) | ((%5) << 8)
%endmacro

%macro HURT 2
    mov ecx, %1
    mov edx, %2
    call player_hurt
%endmacro

section .bss
level_a:    resb 64
mark:       resd 1
spawn_a:    resd 3
rng_kept:   resd 1

section .text

; the shared random generator is put back after every test here, so these
; tests change nobody else's luck. leaf: eax
keep_rng:
    mov eax, [rng_state]
    mov [rng_kept], eax
    ret
give_rng:
    mov eax, [rng_kept]
    mov [rng_state], eax
    ret

; a flat stone floor at AIR_Y, air above, x and z in -14..14; the player
; stands in the middle
arena:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    xor ecx, ecx
    mov edx, AIR_Y + 1
    xor r8d, r8d
    call game_teleport                ; origin (0, 0): relative = absolute
    call chunks_load_sync
    mov r13d, -14
.z:
    mov r12d, -14
.x:
    mov r14d, AIR_Y
.y:
    xor r9d, r9d
    cmp r14d, AIR_Y
    jne .set
    mov r9d, B_STONE
.set:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call world_set_raw
    inc r14d
    cmp r14d, AIR_Y + 20
    jb .y
    inc r12d
    cmp r12d, 14
    jle .x
    inc r13d
    cmp r13d, 14
    jle .z
    mov dword [opt_difficulty], 2
    mov dword [opt_sound], 1
    mov dword [on_ground], 0
    HEAL_UP
    STAND 0.5, 91.001, 0.5, 1.5707964, 0.0
    RUN 10
    PROC_END

; cell (ecx, r8d) between four stone walls at height edx, holding block r9d
walled_cell:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    lea ecx, [r12 - 1]
    mov edx, r13d
    mov r8d, r14d
    mov r9d, B_STONE
    call set_block
    lea ecx, [r12 + 1]
    mov edx, r13d
    mov r8d, r14d
    mov r9d, B_STONE
    call set_block
    mov ecx, r12d
    mov edx, r13d
    lea r8d, [r14 - 1]
    mov r9d, B_STONE
    call set_block
    mov ecx, r12d
    mov edx, r13d
    lea r8d, [r14 + 1]
    mov r9d, B_STONE
    call set_block
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, r15d
    call set_block
    PROC_END

%macro POOL 4                            ; x, y, z, block
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call walled_cell
%endmacro

; eax = item entities holding id ecx (0 = any)
count_items:
    PROC_BEGIN
    lea rbx, [entities]
    xor eax, eax
    mov esi, ENT_MAX
.next:
    test dword [rbx + E_FLAGS], EF_ACTIVE
    jz .skip
    cmp dword [rbx + E_TYPE], ET_ITEM
    jne .skip
    test ecx, ecx
    jz .count
    cmp [rbx + IT_ID], cx
    jne .skip
.count:
    inc eax
.skip:
    add rbx, ENT_SIZE
    dec esi
    jnz .next
    PROC_END

; ---------------------------------------------------------------- walking
TEST test_player_walk, "player: no sprint, jump height"
test_player_walk:
    PROC_BEGIN 16
    call keep_rng
    call arena
    STAND -8.5, 91.001, 0.5, 1.5707964, 0.0
    RUN 20
    mov eax, [player_x]
    mov [mark], eax
    SEND WM_KEYDOWN, VK_CONTROL
    SEND WM_KEYDOWN, 'W'
    RUN 60
    SEND WM_KEYUP, 'W'
    SEND WM_KEYUP, VK_CONTROL
    RUN 30
    movss xmm0, [player_x]
    subss xmm0, [mark]
    IN_RANGE 3.8, 4.8
    CHECK "control does not make the player sprint"

    RUN 20
    mov eax, [player_y]
    mov [mark], eax
    mov LV(0), eax
    SEND WM_KEYDOWN, VK_SPACE
    xor ebx, ebx
.jump:
    cmp ebx, 4
    jne .step
    SEND WM_KEYUP, VK_SPACE
.step:
    RUN 1
    movss xmm0, LV(0)
    maxss xmm0, [player_y]
    movss LV(0), xmm0
    inc ebx
    cmp ebx, 60
    jb .jump
    movss xmm0, LV(0)
    subss xmm0, [mark]
    IN_RANGE 1.18, 1.32
    CHECK "a jump rises about 1.25 blocks"
    HEALTH_IS 20
    CHECK "and landing from it does not hurt"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- partial blocks
TEST test_player_steps, "player: slab step-up, doors, farmland, signs"
test_player_steps:
    PROC_BEGIN
    call keep_rng
    call arena
    mov ebx, -6
.slabs:
    SET_BLOCK ebx, 91, 0, B_SLAB
    inc ebx
    cmp ebx, -2
    jle .slabs
    STAND -8.5, 91.001, 0.5, 1.5707964, 0.0
    RUN 10
    SEND WM_KEYDOWN, 'W'
    RUN 60
    SEND WM_KEYUP, 'W'
    RUN 20
    movss xmm0, [player_x]
    IN_RANGE -6.0, -2.0
    CHECK "walks onto a slab"
    movss xmm0, [player_y]
    IN_RANGE 91.49, 91.52
    CHECK "stepping up half a block"
    DW_IS on_ground, 1
    CHECK "and stands on it"

    SET_BLOCK 4, 91, 0, B_STONE
    STAND 1.5, 91.001, 0.5, 1.5707964, 0.0
    RUN 10
    SEND WM_KEYDOWN, 'W'
    RUN 90
    SEND WM_KEYUP, 'W'
    movss xmm0, [player_x]
    IN_RANGE 3.65, 3.701
    CHECK "a whole block is not stepped up"
    movss xmm0, [player_y]
    IN_RANGE 91.0, 91.01
    CHECK "the player stays on the floor before it"

    ; a closed door: the panel on the -x side of cell x = 4
    SET_DATA 4, 91, 6, B_DOOR, 0
    SET_DATA 4, 92, 6, B_DOOR, 8
    STAND 1.5, 91.001, 6.5, 1.5707964, 0.0
    RUN 10
    SEND WM_KEYDOWN, 'W'
    RUN 90
    SEND WM_KEYUP, 'W'
    movss xmm0, [player_x]
    IN_RANGE 3.65, 3.701
    CHECK "a closed door stops the player at its panel"
    SET_DATA 4, 91, 6, B_DOOR, 4
    SET_DATA 4, 92, 6, B_DOOR, 12
    SEND WM_KEYDOWN, 'W'
    RUN 60
    SEND WM_KEYUP, 'W'
    movss xmm0, [player_x]
    IN_RANGE 5.0, 9.0
    CHECK "an open door lets the player through"

    SET_BLOCK 0, 90, -6, B_FARMLAND
    STAND 0.5, 91.2, -5.5, 0.0, 0.0
    RUN 30
    movss xmm0, [player_y]
    IN_RANGE 90.93, 90.95
    CHECK "farmland is a little lower than a block"

    SET_BLOCK 3, 91, -8, B_SIGN
    STAND 1.5, 91.001, -7.5, 1.5707964, 0.0
    RUN 10
    SEND WM_KEYDOWN, 'W'
    RUN 60
    SEND WM_KEYUP, 'W'
    movss xmm0, [player_x]
    IN_RANGE 4.5, 8.0
    CHECK "a sign stops nobody"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- ladders
; stone wall at x = 3 up to height %1, ladders on its face in x = 2
%macro LADDER_WALL 1
    mov ebx, 91
%%wall:
    SET_BLOCK 3, ebx, -1, B_STONE
    SET_BLOCK 3, ebx, 0, B_STONE
    SET_BLOCK 3, ebx, 1, B_STONE
    SET_BLOCK 4, ebx, 0, B_STONE
    inc ebx
    cmp ebx, %1
    jle %%wall
%endmacro

TEST test_player_ladder, "player: ladders"
test_player_ladder:
    PROC_BEGIN
    call keep_rng
    call arena
    LADDER_WALL 94
    mov ebx, 91
.rungs:
    SET_DATA 2, ebx, 0, B_LADDER, 4
    inc ebx
    cmp ebx, 94
    jle .rungs
    STAND 0.5, 91.001, 0.5, 1.5707964, 0.0
    RUN 10
    SEND WM_KEYDOWN, 'W'
    RUN 60
    movss xmm0, [player_y]
    IN_RANGE 92.0, 93.5
    CHECK "walking into a ladder climbs about 2.35 blocks a second"
    RUN 80
    SEND WM_KEYUP, 'W'
    RUN 30
    movss xmm0, [player_y]
    IN_RANGE 94.99, 95.02
    CHECK "and gets over the top of a four block wall"
    HEALTH_IS 20
    CHECK "without a scratch"

    STAND 2.45, 94.0, 0.5, 1.5707964, 0.0
    mov dword [on_ground], 0
    RUN 30
    movss xmm0, [player_y]
    IN_RANGE 92.2, 92.8
    CHECK "on a ladder one slides down slowly"
    RUN 90
    HEALTH_IS 20
    CHECK "and is not hurt at the bottom"

    STAND 2.45, 92.0, 0.5, 1.5707964, 0.0
    mov dword [on_ground], 0
    SEND WM_KEYDOWN, VK_SPACE
    RUN 30
    SEND WM_KEYUP, VK_SPACE
    movss xmm0, [player_y]
    IN_RANGE 92.8, 93.4
    CHECK "jump climbs too"

    ; rungs every other block, three high
    call arena
    LADDER_WALL 93
    SET_DATA 2, 91, 0, B_LADDER, 4
    SET_DATA 2, 93, 0, B_LADDER, 4
    STAND 0.5, 91.001, 0.5, 1.5707964, 0.0
    RUN 10
    SEND WM_KEYDOWN, 'W'
    RUN 140
    SEND WM_KEYUP, 'W'
    RUN 30
    movss xmm0, [player_y]
    IN_RANGE 93.99, 94.02
    CHECK "a ladder with every other rung still works"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- falling
; drop from %1 blocks above the floor at (x %2, z %3)
%macro DROP 3
    HEAL_UP
    STAND %2, %1, %3, 0.0, 0.0
    mov dword [on_ground], 0
    RUN 120
%endmacro

TEST test_player_fall, "player: fall damage"
test_player_fall:
    PROC_BEGIN
    call keep_rng
    call arena
    DROP 94.001, 0.5, 8.5
    HEALTH_IS 20
    CHECK "three blocks do no harm"
    DROP 95.001, 0.5, 8.5
    HEALTH_IS 19
    CHECK "four blocks cost one hp"
    DROP 101.001, 0.5, 8.5
    HEALTH_IS 13
    CHECK "ten blocks cost seven"
    DW_IS p_fall, 0
    CHECK "the fall is forgotten on the ground"
    POOL 6, 91, 8, B_WATER
    DROP 103.001, 6.5, 8.5
    HEALTH_IS 20
    CHECK "water breaks a fall"
    SET_DATA 11, 91, 8, B_LADDER, 4
    SET_BLOCK 12, 91, 8, B_STONE
    SET_DATA 11, 92, 8, B_LADDER, 4
    SET_BLOCK 12, 92, 8, B_STONE
    DROP 103.001, 11.45, 8.5
    HEALTH_IS 20
    CHECK "so does catching a ladder"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- air
TEST test_player_air, "player: drowning and suffocation"
test_player_air:
    PROC_BEGIN
    call keep_rng
    call arena
    POOL 6, 91, -6, B_WATER
    POOL 6, 92, -6, B_WATER
    POOL 6, 93, -6, B_WATER
    HEAL_UP
    STAND 6.5, 91.001, -5.5, 0.0, 0.0
    RUN 14 * 60
    movss xmm0, [p_air]
    cvtdq2ps xmm0, xmm0
    IN_RANGE 17.0, 23.0
    CHECK "15 seconds of air, counting down under water"
    HEALTH_IS 20
    CHECK "no damage while air is left"
    RUN 150
    HEALTH_IS 18
    CHECK "then the water takes 2 hp"
    RUN 60
    HEALTH_IS 16
    CHECK "and 2 more each second"
    STAND 6.5, 91.001, -5.5, 0.0, 0.0
    SEND WM_KEYDOWN, VK_SPACE
    RUN 90
    SEND WM_KEYUP, VK_SPACE
    movss xmm0, [player_y]
    IN_RANGE 92.8, 94.2
    CHECK "holding jump swims up"
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    RUN 6
    DW_IS p_air, 300
    CHECK "out of the water the air is back"

    HEAL_UP
    RUN 10
    SET_BLOCK 0, 92, 0, B_STONE
    RUN 45
    HEALTH_IS 18
    CHECK "a head inside a block costs 1 hp each half second"
    SET_BLOCK 0, 92, 0, B_GLASS
    HEAL_UP
    RUN 45
    HEALTH_IS 20
    CHECK "glass does not suffocate"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- fire
TEST test_player_fire, "player: lava, fire and burning"
test_player_fire:
    PROC_BEGIN
    call keep_rng
    call arena
    POOL -6, 91, -6, B_LAVA
    POOL -6, 91, 6, B_WATER
    HEAL_UP
    STAND -5.5, 91.001, -5.5, 0.0, 0.0
    RUN 45
    HEALTH_IS 18
    CHECK "lava takes 1 hp each half second"
    xor edx, edx
    cmp dword [p_fire], 500
    setg dl
    CHECK "and sets the player on fire"
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    mov dword [p_invuln], 0
    mov dword [p_health], 20
    RUN 180
    movss xmm0, [p_health]
    cvtdq2ps xmm0, xmm0
    IN_RANGE 16.0, 18.0
    CHECK "burning costs about 1 hp a second"
    STAND -5.5, 91.001, 6.5, 0.0, 0.0
    RUN 6
    DW_IS p_fire, 0
    CHECK "water puts it out"

    HEAL_UP
    SET_BLOCK 5, 91, 5, B_FIRE
    STAND 5.5, 91.001, 5.5, 0.0, 0.0
    RUN 45
    HEALTH_IS 18
    CHECK "standing in fire takes 1 hp each half second"
    xor edx, edx
    cmp dword [p_fire], 200
    setg dl
    CHECK "and keeps burning afterwards"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- damage rules
TEST test_player_damage, "player: armour, invulnerable time, difficulty"
test_player_damage:
    PROC_BEGIN
    call keep_rng
    call arena
    call inv_clear
%assign k 0
%rep 4
    lea rcx, [inv_armor + k * STACK_SIZE]
    mov edx, I_IRON_HELMET + k
    mov r8d, 1
    xor r9d, r9d
    call inv_set
%assign k k + 1
%endrep
    HEAL_UP
    HURT 10, HURT_FALL
    HEALTH_IS 18
    CHECK "a full suit takes four fifths of a hit"
    xor edx, edx
    cmp word [inv_armor + ST_DMG], 10
    sete dl
    CHECK "and wears by the damage it met"
    call inv_clear

    HEAL_UP
    HURT 4, HURT_FALL
    HURT 4, HURT_FALL
    mov [mark], eax
    HEALTH_IS 16
    CHECK "a second hit right away does nothing"
    DW_IS mark, 0
    CHECK "and says so"
    HURT 6, HURT_FALL
    HEALTH_IS 14
    CHECK "a harder one does the difference"
    RUN 40
    HURT 4, HURT_FALL
    HEALTH_IS 10
    CHECK "half a second later hits land again"

    HEAL_UP
    mov dword [opt_difficulty], 0
    HURT 4, HURT_ARROW
    mov [mark], eax
    HEALTH_IS 20
    CHECK "peaceful: arrows do nothing"
    DW_IS mark, 0
    CHECK "peaceful: the arrow is told to bounce"
    mov dword [opt_difficulty], 1
    HEAL_UP
    HURT 4, HURT_ARROW
    HEALTH_IS 17
    CHECK "easy: half and one more"
    mov dword [opt_difficulty], 3
    HEAL_UP
    HURT 4, HURT_MOB
    HEALTH_IS 14
    CHECK "hard: half as much again"
    HEAL_UP
    HURT 4, HURT_FALL
    HEALTH_IS 16
    CHECK "a fall hurts the same on hard"
    mov dword [opt_difficulty], 2

    ; peaceful healing
    HEAL_UP
    mov dword [p_health], 10
    RUN 180
    HEALTH_IS 10
    CHECK "no healing by itself on normal"
    mov dword [opt_difficulty], 0
    RUN 183
    HEALTH_IS 13
    CHECK "peaceful heals 1 hp a second"
    mov dword [opt_difficulty], 2

    ; blows
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    RUN 20
    movss xmm0, [f_two]
    movss xmm1, [f_half_]
    call player_knockback
    movss xmm0, [vel_x]
    IN_RANGE -9.0, -7.0
    CHECK "a blow from +x knocks toward -x"
    movss xmm0, [vel_y]
    IN_RANGE 6.0, 8.1
    CHECK "and up"
    RUN 60
    movss xmm0, [player_x]
    IN_RANGE -3.0, -0.5
    CHECK "a block or two back"

    ; a blast writes straight into the velocity: it must carry
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    RUN 20
    mov dword [vel_x], __float32__(10.0)
    mov dword [vel_y], __float32__(5.0)
    RUN 90
    movss xmm0, [player_x]
    IN_RANGE 2.2, 4.5
    CHECK "a blast's sideways push carries a couple of blocks"
    DW_IS vel_x, 0
    je .settled
    movss xmm0, [vel_x]
    IN_RANGE -0.05, 0.05
.settled:
    CHECK "and then wears off"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- food
%macro EAT 2                             ; item, health before
    lea rcx, [inv_main]
    mov edx, %1
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    mov dword [p_health], %2
    mov rax, %1
    ITM_ROW rax, rax
    lea rcx, [inv_main]
    mov edx, 1
    xor r8d, r8d
    call [rax + IR_USE]
%endmacro

TEST test_player_food, "player: food"
test_player_food:
    PROC_BEGIN
    call keep_rng
    call arena
    EAT I_APPLE, 10
    mov [mark], eax
    HEALTH_IS 14
    CHECK "an apple heals 4 at once"
    DW_IS mark, 1
    CHECK "and reports it was used"
    xor edx, edx
    cmp qword [inv_main], 0
    sete dl
    CHECK "the apple is gone"
    EAT I_STEW, 5
    HEALTH_IS 15
    CHECK "stew heals 10"
    xor edx, edx
    cmp word [inv_main + ST_ID], I_BOWL
    sete dl
    CHECK "and leaves the bowl"
    EAT I_GOLD_APPLE, 1
    HEALTH_IS 20
    CHECK "a golden apple fills all ten hearts"
    EAT I_PORK_COOKED, 15
    HEALTH_IS 20
    CHECK "healing stops at 20"
    EAT I_PORK_RAW, 3
    HEALTH_IS 6
    CHECK "raw porkchop heals 3"
    EAT I_BREAD, 3
    HEALTH_IS 8
    CHECK "bread heals 5"

    ; through the use button, looking at the sky
    STAND 0.5, 91.001, 0.5, 0.0, 1.5
    mov dword [slot], 0
    lea rcx, [inv_main]
    mov edx, I_APPLE
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    mov dword [p_health], 10
    RUN 5
    SEND WM_RBUTTONDOWN, 0
    RUN 1
    SEND WM_RBUTTONUP, 0
    HEALTH_IS 14
    CHECK "right click eats the held apple"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- death
%macro CARRY 0
    call inv_clear
    lea rcx, [inv_main]
    mov edx, B_STONE
    mov r8d, 64
    xor r9d, r9d
    call inv_set
    lea rcx, [inv_armor]
    mov edx, I_IRON_HELMET
    mov r8d, 1
    xor r9d, r9d
    call inv_set
%endmacro

TEST test_player_death, "player: death, drops, respawn"
test_player_death:
    PROC_BEGIN
    call keep_rng
    call arena
    CARRY
    HEAL_UP
    mov dword [p_health], 3
    HURT 10, HURT_FALL
    DW_IS p_dead, 1
    CHECK "no health left is death"
    HEALTH_IS 0
    CHECK "health reads zero"
    mov rax, [inv_main]
    or rax, [inv_armor]
    or rax, [inv_cursor]
    xor edx, edx
    test rax, rax
    sete dl
    CHECK "the dead carry nothing"
    mov ecx, B_STONE
    call count_items
    mov ebx, eax
    mov ecx, I_IRON_HELMET
    call count_items
    xor edx, edx
    cmp ebx, 1
    jl .drop_done
    cmp eax, 1
    jl .drop_done
    mov edx, 1
.drop_done:
    CHECK "the inventory drops as items"
    mov ecx, I_APPLE
    call count_items
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "no apple from a nobody"
    lea rax, [screen_death]
    xor edx, edx
    cmp [ui_screen], rax
    sete dl
    CHECK "the death screen opens"
    HURT 5, HURT_FALL
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "the dead are not hurt again"
    SEND WM_KEYDOWN, 'W'
    mov eax, [player_x]
    mov [mark], eax
    RUN 70
    SEND WM_KEYUP, 'W'
    mov eax, [mark]
    xor edx, edx
    cmp [player_x], eax
    sete dl
    CHECK "the dead do not walk"
    mov ecx, B_STONE
    call count_items
    xor edx, edx
    cmp eax, 1
    setge dl
    CHECK "nor pick their things up"

    SEND WM_KEYDOWN, VK_RETURN
    RUN 1
    SEND WM_KEYUP, VK_RETURN
    DW_IS p_dead, 0
    CHECK "enter respawns after a second"
    HEALTH_IS 20
    CHECK "with full health"
    DW_IS ui_depth, 0
    CHECK "the death screen closes"
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_z]
    xor edx, edx
    cmp eax, [spawn_x]
    jne .at_done
    cmp ecx, [spawn_z]
    jne .at_done
    mov edx, 1
.at_done:
    CHECK "at the world spawn"
    lea rcx, [player_x]
    movss xmm1, [f_hw]
    movss xmm2, [f_tall]
    call phys_box_collides
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "in free space"

    ; a player called Notch
    call arena
    call inv_clear
    mov rax, `Notch\0\0\0`
    mov rbx, [p_name]
    mov [p_name], rax
    call player_die
    mov [p_name], rbx
    mov ecx, I_APPLE
    call count_items
    xor edx, edx
    cmp eax, 1
    sete dl
    CHECK "Notch also drops an apple"
    call player_respawn
    DW_IS p_dead, 0
    CHECK "respawn can be called by the death screen"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- level.dat
TEST test_player_level, "player: health kept in level.dat"
test_player_level:
    PROC_BEGIN
    call keep_rng
    call arena
    mov dword [p_health], 7
    mov dword [p_air], 123
    mov dword [p_fire], 40
    lea rcx, [level_a]
    mov edx, 64
    call player_level_save
    mov ebx, eax
    HEAL_UP
    lea rcx, [level_a]
    mov edx, ebx
    call player_level_load
    xor edx, edx
    cmp dword [p_health], 7
    jne .back
    cmp dword [p_air], 123
    jne .back
    cmp dword [p_fire], 40
    jne .back
    cmp dword [p_dead], 0
    jne .back
    mov edx, 1
.back:
    CHECK "health, air and fire come back"
    call player_die
    lea rcx, [level_a]
    mov edx, 64
    call player_level_save
    mov ebx, eax
    call ui_close_all
    mov dword [p_dead], 0
    lea rcx, [level_a]
    mov edx, ebx
    call player_level_load
    DW_IS p_dead, 1
    CHECK "saved while dead stays dead"
    RUN 6
    lea rax, [screen_death]
    xor edx, edx
    cmp [ui_screen], rax
    sete dl
    CHECK "and sees the death screen again"
    call player_respawn
    HEALTH_IS 20
    CHECK "until respawning"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- currents
TEST test_player_current, "player: currents, splash and footsteps"
test_player_current:
    PROC_BEGIN
    call keep_rng
    call arena
    mov ebx, -9
.walls:
    SET_BLOCK ebx, 91, 2, B_STONE
    SET_BLOCK ebx, 91, 4, B_STONE
    inc ebx
    cmp ebx, 4
    jle .walls
    SET_BLOCK -9, 91, 3, B_STONE
    SET_BLOCK -8, 91, 3, B_WATER_FLOW
    RUN 240
    call sound_reset
    STAND -6.7, 91.001, 3.5, 0.0, 0.0
    mov eax, [player_x]
    mov [mark], eax
    RUN 1
    xor edx, edx
    cmp dword [sound_last_id], S_SPLASH
    sete dl
    CHECK "entering water splashes"
    RUN 60
    movss xmm0, [player_x]
    subss xmm0, [mark]
    IN_RANGE 0.5, 2.5
    CHECK "flowing water carries the player along"

    STAND 0.5, 91.001, 0.5, 1.5707964, 0.0
    RUN 20
    call sound_reset
    SEND WM_KEYDOWN, 'W'
    RUN 60
    SEND WM_KEYUP, 'W'
    xor edx, edx
    cmp dword [sound_last_id], S_STEP + MAT_STONE
    sete dl
    CHECK "walking on stone is heard"
    call sound_reset
    HURT 1, HURT_FALL
    xor edx, edx
    cmp dword [sound_last_id], S_HURT
    sete dl
    CHECK "so is being hurt"
    call give_rng
    PROC_END

; ---------------------------------------------------------------- spawning
TEST test_player_spawn, "player: spawns on a beach"
test_player_spawn:
    PROC_BEGIN
    call keep_rng
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    call player_spawn                    ; as a real game spawns
    call chunks_load_sync
    mov ecx, [spawn_x]
    mov edx, [spawn_y]
    dec edx
    mov r8d, [spawn_z]
    call get_block
    xor edx, edx
    cmp eax, B_SAND
    sete dl
    CHECK "the world spawn is on sand"
    mov eax, [spawn_y]
    xor edx, edx
    cmp eax, SEA_LEVEL + 1
    jl .low
    cmp eax, SEA_LEVEL + 2
    setle dl
.low:
    CHECK "at the shore"
    RUN 60
    DW_IS on_ground, 1
    CHECK "standing on it"
    HEALTH_IS 20
    CHECK "unhurt"
    mov eax, [spawn_x]
    mov [spawn_a], eax
    mov eax, [spawn_z]
    mov [spawn_a + 4], eax
    mov ecx, TEST_SEED
    mov edx, 5
    call t_world
    call player_spawn
    xor edx, edx
    mov eax, [spawn_x]
    cmp eax, [spawn_a]
    jne .same
    mov eax, [spawn_z]
    cmp eax, [spawn_a + 4]
    sete dl
.same:
    CHECK "the same seed gives the same spawn"

    ; the search needs no loaded chunks: try some other seeds
    mov r12d, [world_seed]
    xor ebx, ebx                     ; found
    mov esi, 1
.seed:
    mov [world_seed], esi
    call player_find_beach
    add ebx, eax
    inc esi
    cmp esi, 8
    jbe .seed
    mov [world_seed], r12d
    xor edx, edx
    cmp ebx, 7
    setge dl
    CHECK "nearly every seed has a beach near the centre"
    call give_rng
    PROC_END

section .rdata
f_two:      dd 2.0
f_half_:    dd 0.5
f_hw:       dd 0.3
f_tall:     dd 1.8
