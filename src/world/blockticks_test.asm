; Blockcraft ASM - tests of the block behaviour. Owner: P13 BLOCKTICKS.
; Every test builds in an emptied box of sky above the spawn; positions are
; (dx, y, dz) from the player's column. Item drops go to a recorder.
%include "testlib.inc"

%define TEST_SEED 12345
%define ARENA     24                     ; emptied: dx, dz -ARENA..ARENA
%define ARENA_Y   96                     ;          y ARENA_Y..127

section .bss
base_x:     resd 1
base_z:     resd 1
rec:        resd 512                     ; items spawned, per id
saved_rate: resd 1

section .text

; ---------------------------------------------------------------- helpers
; recorder in place of itement_spawn: ecx id, edx count
rec_spawn:
    mov eax, ecx
    and eax, 511
    lea rcx, [rec]
    add [rcx + rax * 4], edx
    lea rax, [rec]
    ret

rec_clear:
    lea rdx, [rec]
    xor eax, eax
    mov ecx, 512
.next:
    mov [rdx + rcx * 4 - 4], eax
    dec ecx
    jnz .next
    ret

; fresh world, daylight, an empty box of sky, drops recorded
setup:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    mov dword [sky_darken], 0
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    mov [base_x], eax
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    mov [base_z], eax
    mov ebx, -ARENA                  ; dx
.x:
    mov esi, -ARENA                  ; dz
.z:
    mov edi, ARENA_Y
.y:
    mov ecx, [base_x]
    add ecx, ebx
    mov edx, edi
    mov r8d, [base_z]
    add r8d, esi
    xor r9d, r9d
    call world_set_raw
    inc edi
    cmp edi, WORLD_H
    jb .y
    inc esi
    cmp esi, ARENA
    jle .z
    inc ebx
    cmp ebx, ARENA
    jle .x
    mov ecx, [base_x]
    sub ecx, ARENA
    mov edx, [base_z]
    sub edx, ARENA
    lea r8d, [rcx + 2 * ARENA + 1]
    lea r9d, [rdx + 2 * ARENA + 1]
    call light_relight_area
    call rec_clear
    lea rax, [rec_spawn]
    mov [blockticks_spawn_fn], rax
    PROC_END

teardown:
    lea rax, [itement_spawn]
    mov [blockticks_spawn_fn], rax
    ret

; random-tick the block at (ecx, edx, r8d)
tick_block:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    call get_block
    BLK_ROW rax, rax
    mov rax, [rax + BR_RTICK]
    test rax, rax
    jz .done
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call rax
.done:
    PROC_END

; eax = BR_CANPLACE of block r9d at (ecx, edx, r8d)
can_place:
    PROC_BEGIN
    mov eax, r9d
    BLK_ROW rax, rax
    mov rax, [rax + BR_CANPLACE]
    mov r9d, 1                       ; on the top face
    call rax
    PROC_END

%macro POS 3                             ; dx, y, dz -> ecx, edx, r8d
    mov ecx, %1
    add ecx, [base_x]
    mov edx, %2
    mov r8d, %3
    add r8d, [base_z]
%endmacro
%macro PUT 4                             ; set_block (callbacks + notify)
    POS %1, %2, %3
    mov r9d, %4
    call set_block
%endmacro
%macro RAW 4                             ; no callbacks
    POS %1, %2, %3
    mov r9d, %4
    call world_set_raw
%endmacro
%macro SET_DATA 4
    POS %1, %2, %3
    mov r9d, %4
    call world_set_data
%endmacro
%macro ID_AT 3                           ; eax = block id
    POS %1, %2, %3
    call get_block
%endmacro
%macro DATA_AT 3
    POS %1, %2, %3
    call get_data
%endmacro
%macro RTICK_AT 3
    POS %1, %2, %3
    call tick_block
%endmacro

; a check of several conditions in r15d: ALL, conditions, DONE "name"
%macro ALL 0
    mov r15d, 1
%endmacro
%macro IS 2                              ; 32-bit value == value
    xor edx, edx
    cmp %1, %2
    sete dl
    and r15d, edx
%endmacro
%macro BETWEEN 3                         ; low <= value <= high
    xor edx, edx
    cmp %1, %2
    jl %%out
    cmp %1, %3
    jg %%out
    mov edx, 1
%%out:
    and r15d, edx
%endmacro
%macro BLOCK 4                           ; block at (dx, y, dz) is id
    ID_AT %1, %2, %3
    IS eax, %4
%endmacro
%macro DONE 1
    mov edx, r15d
    CHECK %1
%endmacro
%define DROPPED(id) dword [rec + (id) * 4]

; ---------------------------------------------------------------- gravity
TEST test_falling, "blockticks: sand and gravel fall at once"
test_falling:
    PROC_BEGIN
    call setup
    PUT 0, 100, 0, B_STONE
    PUT 0, 110, 0, B_SAND
    ALL
    BLOCK 0, 101, 0, B_SAND
    BLOCK 0, 110, 0, B_AIR
    DONE "sand placed in the air is on the ground at once"

    PUT 2, 100, 0, B_STONE
    PUT 2, 105, 0, B_STONE
    PUT 2, 106, 0, B_SAND
    PUT 2, 107, 0, B_GRAVEL
    ALL
    BLOCK 2, 106, 0, B_SAND
    BLOCK 2, 107, 0, B_GRAVEL
    DONE "supported sand and gravel stay"
    PUT 2, 105, 0, B_AIR
    ALL
    BLOCK 2, 101, 0, B_SAND
    BLOCK 2, 102, 0, B_GRAVEL
    BLOCK 2, 106, 0, B_AIR
    BLOCK 2, 107, 0, B_AIR
    DONE "a column drops in order when its support goes"

    PUT 4, 100, 0, B_STONE
    RAW 4, 101, 0, B_WATER
    PUT 4, 108, 0, B_GRAVEL
    ALL
    BLOCK 4, 101, 0, B_GRAVEL
    BLOCK 4, 108, 0, B_AIR
    DONE "gravel sinks through water"

    ; a floating 40 x 40 layer, as generation can leave it
    mov ebx, -20
.lx:
    mov esi, -20
.lz:
    RAW ebx, 120, esi, B_SAND
    inc esi
    cmp esi, 20
    jl .lz
    inc ebx
    cmp ebx, 20
    jl .lx
    PUT -21, 120, 0, B_STONE         ; one neighbour changes
    xor edi, edi                     ; sand left up high
    xor r12d, r12d                   ; columns with the sand on top below
    mov ebx, -20
.cx:
    mov esi, -20
.cz:
    ID_AT ebx, 120, esi
    cmp eax, B_SAND
    jne .gone
    inc edi
.gone:
    POS ebx, 0, esi
    call world_top_block
    cmp edx, B_SAND
    jne .not_top
    inc r12d
.not_top:
    inc esi
    cmp esi, 20
    jl .cz
    inc ebx
    cmp ebx, 20
    jl .cx
    ALL
    IS edi, 0
    IS r12d, 1600
    DONE "a floating layer of 1600 sand all falls from one nudge"
    call teardown
    PROC_END

; ---------------------------------------------------------------- grass
TEST test_grass, "blockticks: grass spreads and dies"
test_grass:
    PROC_BEGIN
    call setup
    mov ebx, -1
.px:
    mov esi, -1
.pz:
    PUT ebx, 100, esi, B_DIRT
    inc esi
    cmp esi, 1
    jle .pz
    inc ebx
    cmp ebx, 1
    jle .px
    PUT 0, 100, 0, B_GRASS
    mov edi, 3000
.spread:
    RTICK_AT 0, 100, 0
    dec edi
    jnz .spread
    ALL
    BLOCK -1, 100, -1, B_GRASS
    BLOCK 0, 100, -1, B_GRASS
    BLOCK 1, 100, -1, B_GRASS
    BLOCK -1, 100, 0, B_GRASS
    BLOCK 1, 100, 0, B_GRASS
    BLOCK -1, 100, 1, B_GRASS
    BLOCK 0, 100, 1, B_GRASS
    BLOCK 1, 100, 1, B_GRASS
    DONE "grass spreads to the lit dirt around it"

    PUT 0, 101, 0, B_STONE
    mov edi, 300
.die:
    ID_AT 0, 100, 0
    cmp eax, B_GRASS
    jne .dead
    RTICK_AT 0, 100, 0
    dec edi
    jnz .die
.dead:
    ALL
    BLOCK 0, 100, 0, B_DIRT
    DONE "covered grass turns back into dirt"

    PUT 1, 100, 0, B_DIRT
    PUT 1, 101, 0, B_STONE
    mov edi, 3000
.covered:
    RTICK_AT 1, 100, 1
    dec edi
    jnz .covered
    ALL
    BLOCK 1, 100, 0, B_DIRT
    DONE "grass does not spread to covered dirt"
    call teardown
    PROC_END

; ---------------------------------------------------------------- plants
TEST test_plants, "blockticks: flowers and mushrooms"
test_plants:
    PROC_BEGIN
    call setup
    PUT 0, 100, 0, B_GRASS
    PUT 0, 101, 0, B_DANDELION
    mov edi, 50
.open:
    RTICK_AT 0, 101, 0
    dec edi
    jnz .open
    ALL
    BLOCK 0, 101, 0, B_DANDELION
    DONE "a flower on grass under the sky stays"
    PUT 0, 100, 0, B_AIR
    ALL
    BLOCK 0, 101, 0, B_AIR
    IS DROPPED(B_DANDELION), 1
    DONE "a flower pops off and drops when its ground goes"

    ; a closed stone box around (5, 101, 0)
    mov ebx, 4
.bx:
    mov esi, -1
.bz:
    PUT ebx, 100, esi, B_DIRT
    PUT ebx, 102, esi, B_STONE
    cmp ebx, 5
    jne .wall
    test esi, esi
    jz .inside
.wall:
    PUT ebx, 101, esi, B_STONE
.inside:
    inc esi
    cmp esi, 1
    jle .bz
    inc ebx
    cmp ebx, 6
    jle .bx
    PUT 5, 101, 0, B_ROSE
    RTICK_AT 5, 101, 0
    ALL
    BLOCK 5, 101, 0, B_AIR
    IS DROPPED(B_ROSE), 1
    DONE "a flower pops in the dark"

    PUT 5, 100, 0, B_STONE
    PUT 5, 101, 0, B_MUSH_BROWN
    mov edi, 50
.dim:
    RTICK_AT 5, 101, 0
    dec edi
    jnz .dim
    ALL
    BLOCK 5, 101, 0, B_MUSH_BROWN
    DONE "a mushroom lives in the dark on stone"
    PUT -5, 100, 0, B_STONE
    PUT -5, 101, 0, B_MUSH_RED
    RTICK_AT -5, 101, 0
    ALL
    BLOCK -5, 101, 0, B_AIR
    IS DROPPED(B_MUSH_RED), 1
    DONE "a mushroom pops in daylight"

    PUT -8, 100, 0, B_DIRT
    PUT -9, 100, 0, B_STONE
    PUT -10, 100, 0, B_FARMLAND
    ALL
    POS -8, 101, 0
    mov r9d, B_DANDELION
    call can_place
    IS eax, 1
    POS -9, 101, 0
    mov r9d, B_SAPLING
    call can_place
    IS eax, 0
    POS -10, 101, 0
    mov r9d, B_ROSE
    call can_place
    IS eax, 1
    POS -9, 101, 0
    mov r9d, B_MUSH_BROWN
    call can_place
    IS eax, 1
    POS -9, 105, 0
    mov r9d, B_MUSH_RED
    call can_place
    IS eax, 0
    POS -10, 101, 0
    mov r9d, B_CROPS
    call can_place
    IS eax, 1
    POS -8, 101, 0
    mov r9d, B_CROPS
    call can_place
    IS eax, 0
    DONE "plants may only be placed on their own ground"
    call teardown
    PROC_END

; ---------------------------------------------------------------- saplings
; run tick_block over x, z -2..2, y 101..110; eax = leaf blocks left
sweep_crown:
    PROC_BEGIN
    xor r12d, r12d
    mov r13d, 101
.y:
    mov esi, -2
.z:
    mov ebx, -2
.x:
    ID_AT ebx, r13d, esi
    cmp eax, B_LEAVES
    jne .next
    RTICK_AT ebx, r13d, esi
    ID_AT ebx, r13d, esi
    cmp eax, B_LEAVES
    jne .next
    inc r12d
.next:
    inc ebx
    cmp ebx, 2
    jle .x
    inc esi
    cmp esi, 2
    jle .z
    inc r13d
    cmp r13d, 110
    jle .y
    mov eax, r12d
    PROC_END

TEST test_sapling, "blockticks: saplings and their trees"
test_sapling:
    PROC_BEGIN
    call setup
    mov ebx, -2
.px:
    mov esi, -2
.pz:
    PUT ebx, 100, esi, B_GRASS
    inc esi
    cmp esi, 2
    jle .pz
    inc ebx
    cmp ebx, 2
    jle .px
    PUT 0, 101, 0, B_SAPLING
    xor edi, edi                     ; ticks used
.grow:
    RTICK_AT 0, 101, 0
    inc edi
    ID_AT 0, 101, 0
    cmp eax, B_LOG
    je .grown
    cmp edi, 4000
    jb .grow
.grown:
    xor ebx, ebx                     ; trunk height
.trunk:
    lea esi, [rbx + 101]
    ID_AT 0, esi, 0
    cmp eax, B_LOG
    jne .top
    inc ebx
    cmp ebx, 16
    jb .trunk
.top:
    ALL
    BETWEEN edi, 17, 3999
    DONE "a sapling in the light ages, then grows"
    ALL
    BETWEEN ebx, 4, 6
    BLOCK 0, 100, 0, B_DIRT
    lea esi, [rbx + 101]
    ID_AT 0, esi, 0
    IS eax, B_LEAVES
    DONE "the tree has a trunk of 4 to 6 on dirt, leaves on top"
    call sweep_crown
    mov esi, eax
    call sweep_crown
    ALL
    BETWEEN eax, 30, 80
    IS eax, esi
    DONE "the leaves of a standing tree do not decay"
    mov esi, 101
.fell:
    PUT 0, esi, 0, B_AIR
    inc esi
    cmp esi, 108
    jl .fell
    mov edi, 20
.rot:
    call sweep_crown
    test eax, eax
    jz .rotten
    dec edi
    jnz .rot
.rotten:
    ALL
    IS eax, 0
    DONE "the crown decays once the trunk is gone"

    PUT 8, 100, 0, B_GRASS
    PUT 8, 103, 0, B_STONE
    RAW 8, 101, 0, B_SAPLING
    ALL
    POS 8, 101, 0
    call blockticks_grow_tree
    IS eax, 0
    BLOCK 8, 101, 0, B_SAPLING
    BLOCK 8, 100, 0, B_GRASS
    DONE "no tree grows without room"
    call teardown
    PROC_END

; ---------------------------------------------------------------- leaves
TEST test_leaves, "blockticks: leaf decay"
test_leaves:
    PROC_BEGIN
    call setup
    PUT 0, 110, 0, B_LEAVES
    RTICK_AT 0, 110, 0
    ALL
    BLOCK 0, 110, 0, B_AIR
    DONE "a leaf with no log near it decays"
    PUT 2, 110, 0, B_LOG
    PUT 0, 110, 0, B_LEAVES
    RTICK_AT 0, 110, 0
    ALL
    BLOCK 0, 110, 0, B_LEAVES
    DONE "a log two blocks away keeps a leaf"
    PUT 5, 109, 0, B_STONE
    PUT 5, 110, 0, B_LEAVES
    RTICK_AT 5, 110, 0
    ALL
    BLOCK 5, 110, 0, B_LEAVES
    DONE "a leaf resting on a solid block stays"
    call rec_clear
    mov edi, 1000
.drop:
    PUT -5, 110, 0, B_LEAVES
    RTICK_AT -5, 110, 0
    dec edi
    jnz .drop
    ALL
    BETWEEN DROPPED(B_SAPLING), 60, 145
    DONE "one decayed leaf in ten leaves a sapling"
    call teardown
    PROC_END

; ---------------------------------------------------------------- farmland
TEST test_farmland, "blockticks: farmland"
test_farmland:
    PROC_BEGIN
    call setup
    PUT 0, 100, 0, B_FARMLAND
    RAW 4, 100, 4, B_WATER
    mov edi, 150
.wet:
    RTICK_AT 0, 100, 0
    dec edi
    jnz .wet
    ALL
    BLOCK 0, 100, 0, B_FARMLAND
    DATA_AT 0, 100, 0
    IS eax, 7
    DONE "water four blocks away moistens farmland"
    RAW 4, 100, 4, B_AIR
    RAW 5, 100, 0, B_WATER           ; five away: too far
    mov edi, 600
.dry:
    ID_AT 0, 100, 0
    cmp eax, B_FARMLAND
    jne .dried
    RTICK_AT 0, 100, 0
    dec edi
    jnz .dry
.dried:
    ALL
    BLOCK 0, 100, 0, B_DIRT
    DONE "farmland without water dries and turns to dirt"
    RAW 5, 100, 0, B_AIR

    PUT -6, 100, 0, B_FARMLAND
    SET_DATA -6, 100, 0, 7
    PUT -6, 101, 0, B_CROPS
    mov edi, 600
.planted:
    RTICK_AT -6, 100, 0
    dec edi
    jnz .planted
    ALL
    BLOCK -6, 100, 0, B_FARMLAND
    DATA_AT -6, 100, 0
    IS eax, 0
    DONE "wheat keeps dry farmland tilled"

    PUT -8, 100, 0, B_FARMLAND
    PUT -8, 101, 0, B_STONE
    ALL
    BLOCK -8, 100, 0, B_DIRT
    DONE "a solid block on farmland turns it to dirt"

    PUT 8, 100, 0, B_DIRT
    PUT 9, 100, 0, B_STONE
    ALL
    POS 8, 100, 0
    call blockticks_till
    IS eax, 1
    BLOCK 8, 100, 0, B_FARMLAND
    POS 9, 100, 0
    call blockticks_till
    IS eax, 0
    BLOCK 9, 100, 0, B_STONE
    DONE "the hoe helper tills grass and dirt only"
    call rec_clear
    mov edi, 800
.till:
    PUT 10, 100, 0, B_GRASS
    POS 10, 100, 0
    call blockticks_till
    dec edi
    jnz .till
    ALL
    BETWEEN DROPPED(I_SEEDS), 60, 145
    DONE "tilled grass gives seeds about one time in eight"
    call teardown
    PROC_END

; ---------------------------------------------------------------- trampling
; eax = farmland cells left among dx 0..7 of row dz = edi
count_strip:
    PROC_BEGIN
    xor r12d, r12d
    xor ebx, ebx
.x:
    ID_AT ebx, 100, edi
    cmp eax, B_FARMLAND
    jne .next
    inc r12d
.next:
    inc ebx
    cmp ebx, 8
    jb .x
    mov eax, r12d
    PROC_END

TEST test_trample, "blockticks: trampling"
test_trample:
    PROC_BEGIN
    call setup
    xor ebx, ebx
.strip:
    PUT ebx, 100, 3, B_FARMLAND
    PUT ebx, 100, 6, B_FARMLAND
    inc ebx
    cmp ebx, 8
    jb .strip
    mov dword [on_ground], 1
    mov dword [flying], 0
    mov dword [p_dead], 0
    POS 0, 101, 3
    sub ecx, [world_origin_x]
    sub r8d, [world_origin_z]
    cvtsi2ss xmm0, ecx
    mov eax, __float32__(0.5)
    movd xmm1, eax
    addss xmm0, xmm1
    movss [player_x], xmm0
    cvtsi2ss xmm0, r8d
    addss xmm0, xmm1
    movss [player_z], xmm0
    mov dword [player_y], __float32__(101.0)
    ; the jump here from wherever an earlier test left the player is no walk
    mov dword [on_ground], 0
    call blockticks_walk
    mov dword [on_ground], 1
    mov edi, 200
.still:
    call blockticks_walk
    dec edi
    jnz .still
    mov edi, 3
    call count_strip
    ALL
    IS eax, 8
    DONE "standing on farmland does not trample it"
    xor esi, esi                     ; step number
    mov eax, [player_x]
    mov r12d, eax                    ; start of the walk
.walk:
    mov eax, esi                     ; 0..28..0, quarter blocks
    xor edx, edx
    mov ecx, 56
    div ecx
    cmp edx, 28
    jle .out
    mov eax, 56
    sub eax, edx
    mov edx, eax
.out:
    cvtsi2ss xmm0, edx
    mov eax, __float32__(0.25)
    movd xmm1, eax
    mulss xmm0, xmm1
    movd xmm1, r12d
    addss xmm0, xmm1
    movss [player_x], xmm0
    call blockticks_walk
    inc esi
    cmp esi, 400
    jb .walk
    mov edi, 3
    call count_strip
    ALL
    BETWEEN eax, 0, 5
    DONE "walking on farmland tramples it"
    mov dword [on_ground], 0

    mov ecx, ET_PIG
    call entity_spawn
    mov rbx, rax
    POS 0, 101, 6
    sub ecx, [world_origin_x]
    sub r8d, [world_origin_z]
    cvtsi2ss xmm0, ecx
    mov eax, __float32__(0.5)
    movd xmm1, eax
    addss xmm0, xmm1
    movss [rbx + E_X], xmm0
    mov eax, __float32__(2.0)
    movd xmm2, eax
    subss xmm0, xmm2
    movss [rbx + E_PX], xmm0
    cvtsi2ss xmm0, r8d
    addss xmm0, xmm1
    movss [rbx + E_Z], xmm0
    movss [rbx + E_PZ], xmm0
    mov dword [rbx + E_Y], __float32__(101.0)
    or dword [rbx + E_FLAGS], EF_GROUND
    mov edi, 100
.pig:
    call blockticks_walk
    dec edi
    jnz .pig
    ALL
    BLOCK 0, 100, 6, B_DIRT
    BLOCK 1, 100, 6, B_FARMLAND
    DONE "a walking mob tramples the farmland under it"
    mov rcx, rbx
    call entity_remove
    call teardown
    PROC_END

; ---------------------------------------------------------------- wheat
TEST test_wheat, "blockticks: wheat"
test_wheat:
    PROC_BEGIN
    call setup
    PUT 0, 100, 0, B_FARMLAND
    SET_DATA 0, 100, 0, 7
    PUT 0, 101, 0, B_CROPS
    xor edi, edi
    xor ebx, ebx                     ; bits: stages seen
.grow:
    DATA_AT 0, 101, 0
    bts ebx, eax
    cmp eax, 7
    je .ripe
    RTICK_AT 0, 101, 0
    inc edi
    cmp edi, 5000
    jb .grow
.ripe:
    mov edi, 500
.more:
    RTICK_AT 0, 101, 0
    dec edi
    jnz .more
    ALL
    IS ebx, 0xFF
    BLOCK 0, 101, 0, B_CROPS
    DATA_AT 0, 101, 0
    IS eax, 7
    DONE "wheat in the light grows through 8 stages and stops"

    PUT 6, 100, 0, B_FARMLAND
    PUT 6, 101, 0, B_CROPS
    ALL
    POS 6, 101, 0
    call blockticks_growth_rate
    IS eax, 2 * 16
    SET_DATA 6, 100, 0, 7
    POS 6, 101, 0
    call blockticks_growth_rate
    IS eax, 4 * 16
    DONE "wet farmland doubles the growth rate of a lone crop"
    mov ebx, -7
.px:
    mov esi, -1
.pz:
    RAW ebx, 100, esi, B_FARMLAND
    SET_DATA ebx, 100, esi, 7
    inc esi
    cmp esi, 1
    jle .pz
    inc ebx
    cmp ebx, -5
    jle .px
    ALL
    RAW -6, 101, 0, B_CROPS
    RAW -7, 101, 0, B_CROPS
    RAW -5, 101, 0, B_CROPS
    POS -6, 101, 0
    call blockticks_growth_rate
    IS eax, 10 * 16
    RAW -6, 101, -1, B_CROPS
    POS -6, 101, 0
    call blockticks_growth_rate
    IS eax, 5 * 16
    DONE "farmland around speeds wheat up, packed rows halve it"

    call rec_clear
    POS 0, 101, 0
    mov r9d, B_CROPS | (3 << 8)
    call blockticks_drop_block
    ALL
    IS DROPPED(I_WHEAT), 0
    IS DROPPED(I_SEEDS), 0
    DONE "young wheat drops nothing"
    mov edi, 300
.harvest:
    POS 0, 101, 0
    mov r9d, B_CROPS | (7 << 8)
    call blockticks_drop_block
    dec edi
    jnz .harvest
    ALL
    IS DROPPED(I_WHEAT), 300
    BETWEEN DROPPED(I_SEEDS), 400, 560
    DONE "ripe wheat drops one wheat and up to three seeds"
    call rec_clear
    PUT 0, 100, 0, B_DIRT
    ALL
    BLOCK 0, 101, 0, B_AIR
    IS DROPPED(I_WHEAT), 1
    DONE "wheat pops off with its drops when the farmland goes"
    call teardown
    PROC_END

; ---------------------------------------------------------------- the game
TEST test_random, "blockticks: random ticks of the game reach the blocks"
test_random:
    PROC_BEGIN
    call setup
    PUT 0, 120, 0, B_LEAVES
    mov eax, [random_ticks_per_chunk]
    mov [saved_rate], eax
    mov dword [random_ticks_per_chunk], 1000
    mov edi, 600
.tick:
    call game_tick
    ID_AT 0, 120, 0
    test eax, eax
    jz .gone
    dec edi
    jnz .tick
.gone:
    ID_AT 0, 120, 0
    mov ebx, eax
    mov eax, [saved_rate]
    mov [random_ticks_per_chunk], eax
    ALL
    IS ebx, B_AIR
    DONE "a floating leaf decays during play"
    call teardown
    PROC_END
