; Blockcraft ASM - audit of checklist items 49-80 (fluids, falling blocks,
; growth, farming, fire, TNT), driven the way a player meets them: mouse
; buttons, keys, update_game and game ticks. Owner: auditor "physics".
; The arena: stone floor with its top at y = 91, open air above, origin
; (0, 0), the player at (0.5, 91, 0.5), eye at y 92.62.
%include "testlib.inc"
%include "entity/entdata.inc"
%include "entity/tntdata.inc"

%define AP_R        14                   ; the arena is -AP_R .. AP_R

section .rdata align=4
ap_eye:        dd 1.62
ap_f_cut:      dd 0.02

section .bss
ap_mark:       resd 4
ap_flash:      resd 2

section .text

; ---------------------------------------------------------------- helpers
ap_arena:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 2
    call t_world
    xor ecx, ecx
    mov edx, 91
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov r13d, -AP_R
.z:
    mov r12d, -AP_R
.x:
    mov r14d, 87
.y:
    mov r9d, B_STONE
    cmp r14d, 90
    jle .set
    xor r9d, r9d
.set:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call world_set_raw
    inc r14d
    cmp r14d, WORLD_H
    jb .y
    inc r12d
    cmp r12d, AP_R
    jle .x
    inc r13d
    cmp r13d, AP_R
    jle .z
    mov ecx, -AP_R
    mov edx, -AP_R
    mov r8d, AP_R + 1
    mov r9d, AP_R + 1
    call light_relight_area
    call entity_clear_all
    call inv_clear
    mov dword [opt_difficulty], 0        ; no monsters wander into the scene
    STAND 0.5, 91.001, 0.5, 1.5707964, 0.0
    RUN 20
    PROC_END

; hold item ecx x edx in hotbar slot 0 (ecx 0: empty handed)
ap_hold:
    PROC_BEGIN
    mov dword [slot], 0
    mov r8d, edx
    mov edx, ecx
    lea rcx, [inv_main]
    xor r9d, r9d
    call inv_set
    PROC_END

; look from the eye at the point (xmm0, xmm1, xmm2)
ap_aim:
    PROC_BEGIN 32
    subss xmm0, [player_x]
    subss xmm1, [player_y]
    subss xmm1, [ap_eye]
    subss xmm2, [player_z]
    movss LV(0), xmm0
    movss LV(4), xmm1
    movss LV(8), xmm2
    mulss xmm0, xmm0
    mulss xmm2, xmm2
    addss xmm0, xmm2
    sqrtss xmm0, xmm0
    movss LV(12), xmm0
    fld dword LV(0)
    fld dword LV(8)
    fpatan                               ; atan2(dx, dz)
    fstp dword [yaw]
    fld dword LV(4)
    fld dword LV(12)
    fpatan
    fstp dword [pitch]
    PROC_END

%macro AIM 3
    mov eax, __float32__(%1)
    movd xmm0, eax
    mov eax, __float32__(%2)
    movd xmm1, eax
    mov eax, __float32__(%3)
    movd xmm2, eax
    call ap_aim
%endmacro

%macro HOLD 1-2 1
    mov ecx, %1
    mov edx, %2
    call ap_hold
%endmacro

%macro CLICK_R 0
    SEND WM_RBUTTONDOWN, 0
    RUN 1
    SEND WM_RBUTTONUP, 0
%endmacro

%macro CLICK_L 0
    SEND WM_LBUTTONDOWN, 0
    RUN 1
    SEND WM_LBUTTONUP, 0
%endmacro

; eax = data of the water at (ecx, edx, r8d), -1 if there is none
ap_water:
    sub rsp, 40
    call get_cell
    movzx ecx, al
    cmp ecx, B_WATER_FLOW
    je .yes
    cmp ecx, B_WATER
    je .yes
    mov eax, -1
    jmp .done
.yes:
    shr eax, 8
    and eax, 15
.done:
    add rsp, 40
    ret

ap_lava:
    sub rsp, 40
    call get_cell
    movzx ecx, al
    cmp ecx, B_LAVA_FLOW
    je .yes
    cmp ecx, B_LAVA
    je .yes
    mov eax, -1
    jmp .done
.yes:
    shr eax, 8
    and eax, 15
.done:
    add rsp, 40
    ret

; edx = 1 if function %1 at (%2, %3, %4) answers %5
%macro LEVEL_IS 5
    mov ecx, %2
    mov edx, %3
    mov r8d, %4
    call %1
    xor edx, edx
    cmp eax, %5
    sete dl
%endmacro

; the flag in edi: and it with "block (x, y, z) is id" / "level is n"
%macro AND_BLOCK 4
    BLOCK_IS %1, %2, %3, %4
    and edi, edx
%endmacro
%macro AND_LEVEL 5
    LEVEL_IS %1, %2, %3, %4, %5
    and edi, edx
%endmacro
%macro AND_CC 1
    set%1 al
    movzx eax, al
    and edi, eax
%endmacro

; eax = cells of block ecx in the arena, y 87 .. 100
ap_count:
    PROC_BEGIN
    mov r15d, ecx
    xor ebx, ebx
    mov r13d, -AP_R
.z:
    mov r12d, -AP_R
.x:
    mov r14d, 87
.y:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call get_block
    cmp eax, r15d
    jne .other
    inc ebx
.other:
    inc r14d
    cmp r14d, 100
    jle .y
    inc r12d
    cmp r12d, AP_R
    jle .x
    inc r13d
    cmp r13d, AP_R
    jle .z
    mov eax, ebx
    PROC_END

; eax = cells of block ecx or ecx + 1 (a flowing and a still fluid)
ap_count2:
    PROC_BEGIN
    mov r12d, ecx
    call ap_count
    mov ebx, eax
    lea ecx, [r12 + 1]
    call ap_count
    add eax, ebx
    PROC_END

; eax = live entities of type ecx, rdx = the last of them. leaf
ap_ents:
    xor eax, eax
    xor edx, edx
    lea r8, [entities]
    mov r9d, ENT_MAX
.next:
    mov r10d, [r8 + E_FLAGS]
    and r10d, EF_ACTIVE | EF_DEAD
    cmp r10d, EF_ACTIVE
    jne .skip
    cmp [r8 + E_TYPE], ecx
    jne .skip
    inc eax
    mov rdx, r8
.skip:
    add r8, ENT_SIZE
    dec r9d
    jnz .next
    ret

; eax = how many of item ecx lie about or were picked up
ap_have:
    PROC_BEGIN
    mov r12d, ecx
    xor ebx, ebx
    lea r8, [entities]
    mov r9d, ENT_MAX
.next:
    mov eax, [r8 + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .skip
    cmp dword [r8 + E_TYPE], ET_ITEM
    jne .skip
    cmp dword [r8 + IT_FLY], 0
    jne .skip                            ; already counted in the inventory
    cmp [r8 + IT_ID], r12w
    jne .skip
    movzx eax, byte [r8 + IT_COUNT]
    add ebx, eax
.skip:
    add r8, ENT_SIZE
    dec r9d
    jnz .next
    xor ecx, ecx
    lea r8, [inv_main]
.slot:
    cmp [r8 + rcx * STACK_SIZE + ST_ID], r12w
    jne .other
    movzx eax, byte [r8 + rcx * STACK_SIZE + ST_COUNT]
    add ebx, eax
.other:
    inc ecx
    cmp ecx, 36
    jb .slot
    mov eax, ebx
    PROC_END

; eax = every live item entity.
ap_items:
    sub rsp, 40
    mov ecx, ET_ITEM
    call ap_ents
    add rsp, 40
    ret

ap_ticks:
    PROC_BEGIN
    mov ebx, ecx
.next:
    call game_tick
    dec ebx
    jnz .next
    PROC_END

; 100 ticks of daylight for the growth rules
ap_day:
    sub rsp, 40
    cmp qword [world_time], 9000
    jbe .go
    mov qword [world_time], 1000
.go:
    mov ecx, 100
    call ap_ticks
    add rsp, 40
    ret

; ================================================================ water
TEST ap_t_water, "audit physics: a water bucket floods 7 blocks; scooped up it drains"
ap_t_water:
    PROC_BEGIN
    call ap_arena
    HOLD I_WATER_BUCKET
    AIM 3.5, 90.99, 0.5
    CLICK_R
    mov edi, 1
    AND_LEVEL ap_water, 3, 91, 0, 0
    cmp word [inv_main + ST_ID], I_BUCKET
    AND_CC e
    mov edx, edi
    CHECK "right click pours a source and leaves the empty bucket"
    RUN 240
    mov edi, 1
    AND_LEVEL ap_water, 4, 91, 0, 1
    AND_LEVEL ap_water, 10, 91, 0, 7
    AND_LEVEL ap_water, 11, 91, 0, -1
    AND_LEVEL ap_water, 3, 91, 7, 7
    AND_LEVEL ap_water, 3, 91, 8, -1
    mov edx, edi
    CHECK "it spreads seven blocks, one level lower each"
    movss xmm0, [player_x]
    xor edx, edx
    comiss xmm0, [ap_f_cut]
    mov eax, __float32__(0.45)
    movd xmm1, eax
    comiss xmm0, xmm1
    setb dl
    CHECK "the flood pushes the player away from the source"
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    AIM 3.5, 91.5, 0.5
    CLICK_R
    mov edi, 1
    cmp word [inv_main + ST_ID], I_WATER_BUCKET
    AND_CC e
    AND_BLOCK 3, 91, 0, B_AIR
    mov edx, edi
    CHECK "the empty bucket scoops the source up through the flow"
    RUN 600
    mov ecx, B_WATER_FLOW
    call ap_count2
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "the flood drains away without it"
    PROC_END

TEST ap_t_pillar, "audit physics: water poured high on a pillar falls and spreads"
ap_t_pillar:
    PROC_BEGIN
    call ap_arena
    SET_BLOCK 3, 91, 0, B_STONE
    SET_BLOCK 3, 92, 0, B_STONE
    SET_BLOCK 3, 93, 0, B_STONE
    SET_BLOCK 3, 94, 0, B_STONE
    HOLD I_WATER_BUCKET
    AIM 3.0, 94.5, 0.5
    CLICK_R
    mov edi, 1
    AND_LEVEL ap_water, 2, 94, 0, 0
    mov edx, edi
    CHECK "a source poured on the side of a pillar"
    RUN 150
    mov edi, 1
    AND_LEVEL ap_water, 2, 93, 0, 8
    AND_LEVEL ap_water, 2, 91, 0, 8
    mov edx, edi
    CHECK "it falls to the floor"
    mov edi, 1
    AND_LEVEL ap_water, 1, 94, 0, 1
    AND_LEVEL ap_water, 2, 94, 1, 1
    AND_LEVEL ap_water, 2, 94, -1, 1
    mov edx, edi
    CHECK "and the hanging source spreads sideways too"
    PROC_END

; ================================================================ lava
TEST ap_t_lava, "audit physics: poured lava is slow, reaches 3 and breeds no source"
ap_t_lava:
    PROC_BEGIN
    call ap_arena
    HOLD I_LAVA_BUCKET
    AIM 3.5, 90.99, 0.5
    CLICK_R
    STAND 0.5, 91.001, 9.5, 0.0, 0.0
    RUN 120
    mov edi, 1
    AND_LEVEL ap_lava, 3, 91, 0, 0
    AND_LEVEL ap_lava, 4, 91, 0, 2
    AND_LEVEL ap_lava, 5, 91, 0, -1
    mov edx, edi
    CHECK "after 40 ticks it has moved one block"
    RUN 600
    mov edi, 1
    AND_LEVEL ap_lava, 6, 91, 0, 6
    AND_LEVEL ap_lava, 7, 91, 0, -1
    AND_LEVEL ap_lava, 3, 91, 3, 6
    AND_LEVEL ap_lava, 3, 91, 4, -1
    mov edx, edi
    CHECK "it stops three blocks from the source"
    SET_BLOCK 0, 91, 0, B_STONE
    STAND 0.5, 92.001, 0.5, 0.0, 0.0
    HOLD I_BUCKET
    AIM 3.5, 91.5, 0.5
    CLICK_R
    xor edx, edx
    cmp word [inv_main + ST_ID], I_LAVA_BUCKET
    sete dl
    CHECK "the bucket takes the lava source"
    RUN 900
    RUN 900
    mov ecx, B_LAVA_FLOW
    call ap_count2
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "no new source is left behind: the lava is gone"
    PROC_END

; ================================================================ currents
TEST ap_t_current, "audit physics: currents carry the player and items, falls not sideways"
ap_t_current:
    PROC_BEGIN
    call ap_arena
    mov ebx, -7
.walls:
    SET_BLOCK ebx, 91, -1, B_STONE
    SET_BLOCK ebx, 91, 1, B_STONE
    inc ebx
    cmp ebx, 8
    jle .walls
    SET_BLOCK -7, 91, 0, B_STONE
    SET_BLOCK -6, 91, 0, B_WATER_FLOW
    RUN 180
    STAND -4.5, 91.001, 0.5, 0.0, 0.0
    RUN 60
    movss xmm0, [player_x]
    mov eax, __float32__(4.5)
    movd xmm1, eax
    addss xmm0, xmm1
    IN_RANGE 0.4, 3.0
    CHECK "the current carries a standing player"

    STAND 0.5, 91.001, 9.5, 0.0, 0.0
    mov dword [itement_pos], __float32__(-4.5)
    mov dword [itement_pos + 4], __float32__(91.0)
    mov dword [itement_pos + 8], __float32__(0.5)
    mov ecx, B_COBBLE
    mov edx, 1
    xor r8d, r8d
    call itement_spawn
    mov rbx, rax
    mov dword [rbx + E_AGE], -10000
    mov dword [rbx + E_VX], 0
    mov dword [rbx + E_VZ], 0
    mov dword [rbx + E_VY], 0
    mov ecx, 10
    call ap_ticks
    mov eax, [rbx + E_X]
    mov [ap_mark], eax
    mov ecx, 20
    call ap_ticks
    movss xmm0, [rbx + E_X]
    subss xmm0, [ap_mark]
    IN_RANGE 0.55, 0.85
    CHECK "a dropped item drifts at the current's speed (pushed once)"

    ; a falling column pushes down, never to the side
    SET_BLOCK 0, 96, 9, B_WATER_FLOW
    RUN 150
    mov ecx, 0
    mov edx, 92
    mov r8d, 9
    call ap_water
    xor edx, edx
    cmp eax, 8
    setge dl
    CHECK "water falls in a column"
    STAND 0.5, 91.001, 9.5, 0.0, 0.0
    RUN 60
    movss xmm0, [player_x]
    IN_RANGE 0.49, 0.51
    mov edi, edx
    movss xmm0, [player_z]
    IN_RANGE 9.49, 9.51
    and edx, edi
    CHECK "falling water does not push the player sideways"
    PROC_END

; ================================================================ hardening
TEST ap_t_harden, "audit physics: poured lava and water make obsidian and cobble"
ap_t_harden:
    PROC_BEGIN
    call ap_arena
    HOLD I_LAVA_BUCKET
    AIM 3.5, 90.99, 0.5
    CLICK_R
    HOLD I_WATER_BUCKET
    AIM 3.5, 90.99, 1.5
    CLICK_R
    RUN 4
    mov edi, 1
    AND_BLOCK 3, 91, 0, B_OBSIDIAN
    mov edx, edi
    CHECK "water poured beside a lava source: obsidian"
    SET_BLOCK -6, 91, 9, B_LAVA_FLOW
    STAND 0.5, 91.001, -11.5, 0.0, 0.0
    RUN 300
    SET_BLOCK 3, 91, 9, B_WATER_FLOW
    RUN 300
    mov ecx, B_COBBLE
    call ap_count
    xor edx, edx
    test eax, eax
    setnz dl
    mov edi, edx
    mov ecx, B_OBSIDIAN
    call ap_count
    xor edx, edx
    cmp eax, 1
    sete dl
    and edx, edi
    CHECK "flowing water meeting flowing lava: cobblestone"
    PROC_END

; ================================================================ washing
TEST ap_t_wash, "audit physics: fluids destroy plants without drops, ladders stand"
ap_t_wash:
    PROC_BEGIN
    call ap_arena
    ; a roof, so that mushrooms can stand beside the flowers
    mov r13d, 1
.roof_z:
    mov r12d, -9
.roof_x:
    SET_BLOCK r12d, 94, r13d, B_STONE
    inc r12d
    cmp r12d, 6
    jle .roof_x
    inc r13d
    cmp r13d, 9
    jle .roof_z
    mov ebx, -6
.walls:
    SET_BLOCK ebx, 91, 4, B_STONE
    SET_BLOCK ebx, 91, 6, B_STONE
    SET_BLOCK ebx, 91, -9, B_STONE
    SET_BLOCK ebx, 91, -7, B_STONE
    SET_BLOCK ebx, 90, 5, B_DIRT
    SET_BLOCK ebx, 90, -8, B_DIRT
    inc ebx
    cmp ebx, 3
    jle .walls
    SET_BLOCK -6, 91, 5, B_STONE
    SET_BLOCK -6, 91, -8, B_STONE
    SET_BLOCK -4, 90, 5, B_FARMLAND
    SET_BLOCK -4, 91, 5, B_CROPS | (7 << 8)
    SET_BLOCK -3, 91, 5, B_DANDELION
    SET_BLOCK -2, 91, 5, B_ROSE
    SET_BLOCK -1, 91, 5, B_SAPLING
    SET_BLOCK 0, 91, 5, B_MUSH_BROWN
    SET_BLOCK 1, 91, 5, B_MUSH_RED
    SET_BLOCK 3, 91, 5, B_STONE
    SET_BLOCK 2, 91, 5, B_LADDER | (4 << 8)
    SET_BLOCK -4, 91, -8, B_DANDELION
    SET_BLOCK -3, 91, -8, B_ROSE
    SET_BLOCK -2, 91, -8, B_SAPLING
    mov edi, 1
    AND_BLOCK -4, 91, 5, B_CROPS
    AND_BLOCK -3, 91, 5, B_DANDELION
    AND_BLOCK -2, 91, 5, B_ROSE
    AND_BLOCK -1, 91, 5, B_SAPLING
    AND_BLOCK 0, 91, 5, B_MUSH_BROWN
    AND_BLOCK 1, 91, 5, B_MUSH_RED
    AND_BLOCK 2, 91, 5, B_LADDER
    AND_BLOCK -2, 91, -8, B_SAPLING
    call ap_items
    test eax, eax
    AND_CC z
    mov edx, edi
    CHECK "plants and a ladder stand ready"
    SET_BLOCK -5, 91, 5, B_WATER_FLOW
    SET_BLOCK -5, 91, -8, B_LAVA_FLOW
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    RUN 600
    mov edi, 1
    mov ebx, -4
.cells:
    mov ecx, ebx
    mov edx, 91
    mov r8d, 5
    call ap_water
    not eax
    shr eax, 31
    and edi, eax                         ; water stands where the plant was
    inc ebx
    cmp ebx, 1
    jle .cells
    mov ebx, -4
.hot:
    mov ecx, ebx
    mov edx, 91
    mov r8d, -8
    call ap_lava
    not eax
    shr eax, 31
    and edi, eax
    inc ebx
    cmp ebx, -2
    jle .hot
    mov edx, edi
    CHECK "water and lava flow through the plants"
    call ap_items
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "nothing drops from what they wash away"
    mov edi, 1
    AND_BLOCK 2, 91, 5, B_LADDER
    mov edx, edi
    CHECK "the ladder survives"
    SET_BLOCK 6, 91, 0, B_SPONGE
    SET_BLOCK 5, 91, 0, B_WATER_FLOW
    RUN 100
    mov edi, 1
    AND_BLOCK 6, 91, 0, B_SPONGE
    AND_LEVEL ap_water, 5, 91, 0, 0
    AND_LEVEL ap_water, 6, 91, 1, 2
    mov edx, edi
    CHECK "a sponge soaks nothing up"
    PROC_END

; ================================================================ gravity
TEST ap_t_sand, "audit physics: placed or undermined sand and gravel drop at once"
ap_t_sand:
    PROC_BEGIN
    call ap_arena
    SET_BLOCK 3, 91, 0, B_STONE
    SET_BLOCK 3, 92, 0, B_STONE
    SET_BLOCK 3, 93, 0, B_STONE
    SET_BLOCK 3, 94, 0, B_STONE
    HOLD B_SAND, 4
    AIM 3.0, 94.5, 0.5
    CLICK_R
    mov edi, 1
    AND_BLOCK 2, 91, 0, B_SAND
    AND_BLOCK 2, 94, 0, B_AIR
    cmp byte [inv_main + ST_COUNT], 3
    AND_CC e
    mov edx, edi
    CHECK "sand placed high is on the floor in the same frame"
    HOLD B_GRAVEL, 4
    AIM 3.0, 94.5, 0.5
    CLICK_R
    mov edi, 1
    AND_BLOCK 2, 92, 0, B_GRAVEL
    xor ecx, ecx
    lea r8, [entities]
.any:
    test dword [r8 + E_FLAGS], EF_ACTIVE
    jz .none
    inc ecx
.none:
    add r8, ENT_SIZE
    lea rax, [entities + ENT_MAX * ENT_SIZE]
    cmp r8, rax
    jb .any
    test ecx, ecx
    AND_CC z
    mov edx, edi
    CHECK "gravel lands on it; there is no falling entity"
    STAND 0.5, 91.001, 3.5, 0.0, 0.0
    SET_BLOCK 3, 91, 3, B_DIRT
    SET_BLOCK 3, 92, 3, B_SAND
    SET_BLOCK 3, 93, 3, B_GRAVEL
    HOLD 0, 0
    AIM 3.0, 91.5, 3.5
    SEND WM_LBUTTONDOWN, 0
    RUN 55
    SEND WM_LBUTTONUP, 0
    mov edi, 1
    AND_BLOCK 3, 91, 3, B_SAND
    AND_BLOCK 3, 92, 3, B_GRAVEL
    AND_BLOCK 3, 93, 3, B_AIR
    mov edx, edi
    CHECK "digging out the block below drops the column"
    PROC_END

; ================================================================ farming
TEST ap_t_farm, "audit physics: hoe, seeds, eight stages of wheat, harvest"
ap_t_farm:
    PROC_BEGIN
    call ap_arena
    SET_BLOCK 2, 90, 0, B_GRASS
    SET_BLOCK 3, 90, 0, B_WATER_FLOW
    HOLD I_IRON_HOE
    AIM 2.5, 90.99, 0.5
    CLICK_R
    mov edi, 1
    AND_BLOCK 2, 90, 0, B_FARMLAND
    cmp word [inv_main + ST_DMG], 1
    AND_CC e
    mov edx, edi
    CHECK "the hoe tills grass and wears"
    HOLD I_SEEDS, 5
    AIM 2.5, 90.93, 0.5
    CLICK_R
    mov edi, 1
    AND_BLOCK 2, 91, 0, B_CROPS
    cmp byte [inv_main + ST_COUNT], 4
    AND_CC e
    mov edx, edi
    CHECK "seeds go on the farmland"
    SET_BLOCK -6, 90, 0, B_FARMLAND
    HOLD 0, 0
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    mov ebp, [random_ticks_per_chunk]
    mov dword [random_ticks_per_chunk], 2000
    xor ebx, ebx                         ; stages seen
    mov esi, 120
.grow:
    call ap_day
    mov ecx, 2
    mov edx, 91
    xor r8d, r8d
    call get_data
    bts ebx, eax
    cmp eax, 7
    je .ripe
    dec esi
    jnz .grow
.ripe:
    mov dword [random_ticks_per_chunk], ebp
    mov edi, eax
    xor edx, edx
    cmp edi, 7
    sete dl
    CHECK "wheat grows to its eighth stage"
    popcnt eax, ebx
    xor edx, edx
    cmp eax, 5
    setge dl
    CHECK "through the stages between"
    mov edi, 1
    mov ecx, 2
    mov edx, 90
    xor r8d, r8d
    call get_data
    cmp eax, 7
    AND_CC e
    AND_BLOCK -6, 90, 0, B_DIRT
    mov edx, edi
    CHECK "water keeps the field wet; a dry bare field turns to dirt"
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    AIM 2.5, 91.1, 0.5
    CLICK_L
    RUN 30
    mov ecx, I_WHEAT
    call ap_have
    xor edx, edx
    cmp eax, 1
    sete dl
    mov edi, edx
    AND_BLOCK 2, 91, 0, B_AIR
    mov edx, edi
    CHECK "ripe wheat breaks at a click and gives one wheat"
    PROC_END

TEST ap_t_trample, "audit physics: walking over farmland tramples it"
ap_t_trample:
    PROC_BEGIN
    call ap_arena
    mov ebx, 1
.row:
    SET_BLOCK ebx, 90, -4, B_WATER_FLOW
    SET_BLOCK ebx, 90, -5, B_FARMLAND | (7 << 8)
    inc ebx
    cmp ebx, 8
    jle .row
    mov ebx, 10
.pass:
    STAND 0.2, 91.001, -4.5, 1.5707964, 0.0
    RUN 5
    SEND WM_KEYDOWN, 'W'
    RUN 100
    SEND WM_KEYUP, 'W'
    dec ebx
    jnz .pass
    mov ebx, 1
    xor esi, esi
.count:
    BLOCK_IS ebx, 90, -5, B_DIRT
    add esi, edx
    inc ebx
    cmp ebx, 8
    jle .count
    xor edx, edx
    cmp esi, 1
    setge dl
    CHECK "some of it turned back to dirt"
    PROC_END

; ================================================================ growth
TEST ap_t_growth, "audit physics: grass, a planted sapling, leaf decay, dark flowers"
ap_t_growth:
    PROC_BEGIN
    call ap_arena
    mov r13d, -8
.patch_z:
    mov r12d, -8
.patch_x:
    SET_BLOCK r12d, 90, r13d, B_DIRT
    inc r12d
    cmp r12d, -6
    jle .patch_x
    inc r13d
    cmp r13d, -6
    jle .patch_z
    SET_BLOCK -7, 90, -7, B_GRASS
    SET_BLOCK 6, 90, -8, B_GRASS
    SET_BLOCK 6, 91, -8, B_STONE
    ; a flower walled into the dark, another under the sky
    SET_BLOCK -8, 90, 6, B_DIRT
    SET_BLOCK -9, 91, 6, B_STONE
    SET_BLOCK -7, 91, 6, B_STONE
    SET_BLOCK -8, 91, 5, B_STONE
    SET_BLOCK -8, 91, 7, B_STONE
    SET_BLOCK -8, 92, 6, B_STONE
    SET_BLOCK -8, 91, 6, B_ROSE
    SET_BLOCK 6, 90, 6, B_DIRT
    SET_BLOCK 6, 91, 6, B_DANDELION
    SET_BLOCK 2, 90, 0, B_GRASS
    HOLD B_SAPLING, 2
    AIM 2.5, 90.99, 0.5
    CLICK_R
    mov edi, 1
    AND_BLOCK 2, 91, 0, B_SAPLING
    mov edx, edi
    CHECK "a sapling is planted by hand"
    STAND 0.5, 91.001, -11.5, 0.0, 0.0
    HOLD 0, 0
    mov ebp, [random_ticks_per_chunk]
    mov dword [random_ticks_per_chunk], 2000
    mov esi, 120
.grow:
    call ap_day
    BLOCK_IS 2, 91, 0, B_LOG
    test edx, edx
    jnz .grown
    dec esi
    jnz .grow
.grown:
    mov edi, 1
    AND_BLOCK 2, 91, 0, B_LOG
    AND_BLOCK 2, 94, 0, B_LOG
    mov ecx, B_LEAVES
    call ap_count
    cmp eax, 20
    AND_CC ge
    mov edx, edi
    CHECK "it grows into a tree"
    mov ebx, -8
    xor esi, esi
.spread:
    BLOCK_IS ebx, 90, -8, B_GRASS
    add esi, edx
    BLOCK_IS ebx, 90, -6, B_GRASS
    add esi, edx
    inc ebx
    cmp ebx, -6
    jle .spread
    xor edx, edx
    cmp esi, 3
    setge dl
    CHECK "grass spreads over lit dirt"
    mov edi, 1
    AND_BLOCK 6, 90, -8, B_DIRT
    mov edx, edi
    CHECK "covered grass dies"
    mov edi, 1
    AND_BLOCK -8, 91, 6, B_AIR
    AND_BLOCK 6, 91, 6, B_DANDELION
    mov ecx, B_ROSE
    call ap_have
    test eax, eax
    AND_CC nz
    mov edx, edi
    CHECK "a flower in the dark pops off; one in the sun stays"
    ; fell the trunk: the crown decays
    mov ebx, 91
.fell:
    BLOCK_IS 2, ebx, 0, B_LOG
    test edx, edx
    jz .no_log
    SET_BLOCK 2, ebx, 0, 0
.no_log:
    inc ebx
    cmp ebx, 98
    jle .fell
    mov esi, 60
.decay:
    call ap_day
    mov ecx, B_LEAVES
    call ap_count
    test eax, eax
    jz .gone
    dec esi
    jnz .decay
.gone:
    mov dword [random_ticks_per_chunk], ebp
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "without its trunk every leaf decays"
    mov ecx, B_SAPLING
    call ap_have
    xor edx, edx
    cmp eax, 2                           ; one stayed in the hand
    setge dl
    CHECK "and some leave a sapling"
    PROC_END

; ================================================================ fire
TEST ap_t_fire, "audit physics: flint and steel, punching, smothering, burning out"
ap_t_fire:
    PROC_BEGIN
    call ap_arena
    HOLD I_FLINT_STEEL
    AIM 2.5, 90.99, 0.5
    CLICK_R
    mov edi, 1
    AND_BLOCK 2, 91, 0, B_FIRE
    mov edx, edi
    CHECK "flint and steel lights the floor"
    HOLD 0, 0
    AIM 2.5, 91.5, 0.5
    CLICK_L
    mov edi, 1
    AND_BLOCK 2, 91, 0, B_AIR
    AND_BLOCK 2, 90, 0, B_STONE
    mov edx, edi
    CHECK "a punch puts the fire out"
    HOLD I_FLINT_STEEL
    AIM 2.5, 90.99, 0.5
    CLICK_R
    HOLD B_DIRT, 3
    AIM 2.5, 91.5, 0.5
    CLICK_R
    mov edi, 1
    AND_BLOCK 2, 91, 0, B_DIRT
    AND_BLOCK 2, 92, 0, B_AIR
    mov edx, edi
    CHECK "a block put on a fire takes its place"
    mov ebx, 3
.wall:
    SET_BLOCK ebx, 91, 4, B_PLANKS
    SET_BLOCK ebx, 92, 4, B_PLANKS
    inc ebx
    cmp ebx, 8
    jle .wall
    STAND 4.5, 91.001, 1.5, 0.0, 0.0
    HOLD I_FLINT_STEEL
    AIM 4.5, 91.5, 4.0
    CLICK_R
    mov edi, 1
    AND_BLOCK 4, 91, 3, B_FIRE
    mov edx, edi
    CHECK "fire set against a plank wall"
    STAND 0.5, 91.001, -11.5, 0.0, 0.0
    mov esi, 200
.burn:
    mov ecx, 40
    call ap_ticks
    mov ecx, B_FIRE
    call ap_count
    test eax, eax
    jz .out
    dec esi
    jnz .burn
.out:
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "the fire ends by itself"
    mov ecx, B_PLANKS
    call ap_count
    xor edx, edx
    cmp eax, 11
    setl dl
    CHECK "after eating planks"
    PROC_END

TEST ap_t_firetnt, "audit physics: a fire lit on TNT sets it off"
ap_t_firetnt:
    PROC_BEGIN
    call ap_arena
    SET_BLOCK 3, 91, 0, B_TNT
    HOLD I_FLINT_STEEL
    AIM 3.5, 91.99, 0.5
    CLICK_R
    mov edi, 1
    AND_BLOCK 3, 92, 0, B_FIRE
    mov edx, edi
    CHECK "fire stands on the TNT"
    STAND 0.5, 91.001, -11.5, 0.0, 0.0
    mov esi, 2000
.wait:
    call game_tick
    BLOCK_IS 3, 91, 0, B_TNT
    test edx, edx
    jz .gone
    dec esi
    jnz .wait
.gone:
    mov ecx, ET_TNT
    call ap_ents
    xor edx, edx
    cmp eax, 1
    sete dl
    CHECK "the fire primes it"
    PROC_END

; ================================================================ TNT
TEST ap_t_tnt, "audit physics: struck TNT flashes 4 s, chains, spares items"
ap_t_tnt:
    PROC_BEGIN
    call ap_arena
    HOLD B_TNT, 2
    AIM 3.5, 90.99, 0.5
    CLICK_R
    mov edi, 1
    AND_BLOCK 3, 91, 0, B_TNT
    mov ecx, ET_TNT
    call ap_ents
    test eax, eax
    AND_CC z
    mov edx, edi
    CHECK "placing TNT does not prime it"
    SET_BLOCK 3, 91, 3, B_TNT
    SET_BLOCK 5, 91, 0, B_BEDROCK
    mov dword [itement_pos], __float32__(5.5)
    mov dword [itement_pos + 4], __float32__(91.0)
    mov dword [itement_pos + 8], __float32__(1.5)
    mov ecx, I_DIAMOND
    mov edx, 1
    xor r8d, r8d
    call itement_spawn
    mov dword [rax + E_AGE], -10000
    mov eax, [rax + E_UID]
    mov [ap_mark], eax
    HOLD 0, 0
    AIM 3.5, 91.5, 0.5
    CLICK_L
    mov edi, 1
    AND_BLOCK 3, 91, 0, B_AIR
    mov ecx, ET_TNT
    call ap_ents
    cmp eax, 1
    AND_CC e
    mov rbx, rdx
    mov edx, edi
    CHECK "a hit primes it"
    STAND 0.5, 91.001, -11.5, 0.0, 0.0
    mov r12, [tick_count]
    mov dword [ap_flash], 0
    mov dword [ap_flash + 4], 0
    mov esi, 400
.fuse:
    mov rcx, rbx
    call tnt_flash
    xor ecx, ecx
    test eax, eax
    setnz cl
    lea rdx, [ap_flash]
    mov dword [rdx + rcx * 4], 1
    RUN 1
    test dword [rbx + E_FLAGS], EF_DEAD
    jnz .blown
    test dword [rbx + E_FLAGS], EF_ACTIVE
    jz .blown
    dec esi
    jnz .fuse
.blown:
    mov rax, [tick_count]
    sub rax, r12
    xor edx, edx
    cmp rax, 77
    jb .short
    cmp rax, 81
    setbe dl
.short:
    CHECK "it blows after 4 seconds"
    mov edx, [ap_flash]
    and edx, [ap_flash + 4]
    CHECK "flashing on the way"
    mov edi, 1
    AND_BLOCK 3, 91, 3, B_AIR
    AND_BLOCK 3, 90, 0, B_AIR
    AND_BLOCK 5, 91, 0, B_BEDROCK
    mov edx, edi
    CHECK "the blast digs a crater and leaves bedrock"
    mov ecx, ET_TNT
    call ap_ents
    xor ecx, ecx
    cmp eax, 1
    jne .no_chain
    mov eax, [rdx + TNT_FUSE]
    cmp eax, 29
    ja .no_chain
    test eax, eax
    jz .no_chain
    mov ecx, 1
.no_chain:
    mov edx, ecx
    CHECK "the TNT it reached is primed with a short fuse"
    mov ecx, [ap_mark]
    call entity_find_uid
    xor edx, edx
    test rax, rax
    jz .lost
    test dword [rax + E_FLAGS], EF_DEAD
    setz dl
.lost:
    CHECK "a dropped item survives the blast"
    RUN 120
    mov ecx, ET_TNT
    call ap_ents
    xor edx, edx
    test eax, eax
    sete dl
    mov edi, edx
    cmp dword [p_health], 20
    AND_CC e
    mov edx, edi
    CHECK "the chain ends; a player 12 blocks off is unhurt"
    PROC_END

; ================================================================ the edge
; a stream that reaches a chunk not yet loaded goes on once it is there
TEST ap_t_edge, "audit physics: a stream cut off at the loaded edge goes on later"
ap_t_edge:
    PROC_BEGIN
    call ap_arena
    ; a platform up to x = 47, the last loaded column
    mov r13d, -8
.z:
    mov r12d, 36
.x:
    mov ecx, r12d
    mov edx, 110
    mov r8d, r13d
    mov r9d, B_STONE
    call world_set_raw
    inc r12d
    cmp r12d, 47
    jle .x
    inc r13d
    cmp r13d, 8
    jle .z
    SET_BLOCK 43, 111, 0, B_WATER_FLOW
    RUN 200
    mov ecx, 48
    xor r8d, r8d
    call world_is_loaded
    test eax, eax
    mov edi, 1
    AND_CC z
    AND_LEVEL ap_water, 47, 111, 0, 4
    mov edx, edi
    CHECK "water runs up to the edge of the loaded world"
    mov ecx, 40
    mov edx, 112
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov r13d, -8
.z2:
    mov r12d, 48
.x2:
    mov ecx, r12d
    mov edx, 110
    mov r8d, r13d
    mov r9d, B_STONE
    call world_set_raw
    inc r12d
    cmp r12d, 55
    jle .x2
    inc r13d
    cmp r13d, 8
    jle .z2
    mov ebp, [random_ticks_per_chunk]
    mov dword [random_ticks_per_chunk], 2000
    mov ecx, 200
    call ap_ticks
    mov dword [random_ticks_per_chunk], ebp
    mov edi, 1
    AND_LEVEL ap_water, 48, 111, 0, 5
    AND_LEVEL ap_water, 50, 111, 0, 7
    mov edx, edi
    CHECK "and flows on when the next chunk has loaded"
    PROC_END
