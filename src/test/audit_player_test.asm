; Blockcraft ASM - audit of checklist items 81-139: each flow the way a player
; meets it (window messages, screen clicks, game ticks), across the packages.
; Owner: audit "player".
; The arena: a stone floor two deep (y 89, 90), air above; the player stands
; at (0.5, 91, 0.5), eye at y 92.62; origin (0, 0).
%include "testlib.inc"
%include "ui/containers.inc"
%include "entity/entdata.inc"

%define EAST        1.5707964            ; yaw towards +x
%define SOUTH       0.0                  ; yaw towards +z
%define P_FLOOR     -0.6810              ; floor top 2 blocks ahead
%define P_SIDE      -0.6410              ; side of a block 2 blocks ahead

section .rdata
ap_s_notch:  db "Notch", 0
ap_s_player: db "Player", 0
ap_s_file:   db "build/audit_options.txt", 0

section .text

; ---------------------------------------------------------------- helpers
ap_arena:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 2
    call t_world
    mov dword [random_ticks_per_chunk], 0
    xor ecx, ecx
    mov edx, 91
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov r13d, -12
.z:
    mov r12d, -12
.x:
    mov r14d, 89
.y:
    xor r9d, r9d
    cmp r14d, 90
    jg .set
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
    cmp r12d, 12
    jle .x
    inc r13d
    cmp r13d, 12
    jle .z
    mov ecx, -12
    mov edx, -12
    mov r8d, 25
    mov r9d, 25
    call light_relight_area
    call entity_clear_all
    call inv_clear
    STAND 0.5, 91.001, 0.5, EAST, 0.0
    RUN 20
    PROC_END

%macro LOOK 2                            ; yaw, pitch
    mov dword [yaw], __float32__(%1)
    mov dword [pitch], __float32__(%2)
%endmacro

; press key ecx for one frame
ap_tap:
    PROC_BEGIN
    mov ebx, ecx
    mov edx, ecx
    mov ecx, WM_KEYDOWN
    call t_send
    RUN 1
    mov edx, ebx
    mov ecx, WM_KEYUP
    call t_send
    RUN 1
    PROC_END

%macro TAP 1
    mov ecx, %1
    call ap_tap
%endmacro

; one right click, and the repeat delay after it
ap_use:
    PROC_BEGIN
    SEND WM_RBUTTONDOWN, 0
    RUN 1
    SEND WM_RBUTTONUP, 0
    RUN 20
    PROC_END

; hold the left button for ecx frames
ap_mine:
    PROC_BEGIN
    mov ebx, ecx
    SEND WM_LBUTTONDOWN, 0
    RUN ebx
    SEND WM_LBUTTONUP, 0
    RUN 20
    PROC_END

; hold forward for ecx frames, then come to rest
ap_walk:
    PROC_BEGIN
    mov ebx, ecx
    SEND WM_KEYDOWN, 'W'
    RUN ebx
    SEND WM_KEYUP, 'W'
    RUN 40
    PROC_END

; eax = first inv_main slot holding id ecx, -1 none. leaf: rax rdx
ap_find:
    lea rdx, [inv_main]
    xor eax, eax
.next:
    cmp [rdx + rax * STACK_SIZE + ST_ID], cx
    je .done
    inc eax
    cmp eax, INV_MAIN
    jb .next
    mov eax, -1
.done:
    ret

; click slot (kind ecx, index edx) of the open screen with button r8d
ap_click:
    PROC_BEGIN
    mov ebx, r8d
    call containers_slot_xy
    cmp eax, -1
    je .done
    mov r12d, eax
    mov r13d, edx
    mov ecx, eax
    mov r8d, ebx
    mov r9d, 1
    call ui_mouse
    mov ecx, r12d
    mov edx, r13d
    mov r8d, ebx
    xor r9d, r9d
    call ui_mouse
.done:
    PROC_END

%macro CLICK 3                           ; kind, index, button
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    call ap_click
%endmacro

; click the inventory slot that holds item ecx
ap_click_item:
    PROC_BEGIN
    call ap_find
    cmp eax, -1
    je .done
    mov edx, eax
    mov ecx, SK_MAIN
    mov r8d, 1
    call ap_click
.done:
    PROC_END

%macro CLICK_ITEM 1
    mov ecx, %1
    call ap_click_item
%endmacro

; edx = 1 if stack %1 holds %3 of %2
%macro HOLDS 3
    xor edx, edx
    cmp word [%1 + ST_ID], %2
    jne %%no
    cmp byte [%1 + ST_COUNT], %3
    sete dl
%%no:
%endmacro

%macro COUNT 2                           ; edx = 1 if the inventory has %2 of %1
    mov ecx, %1
    call inv_count
    xor edx, edx
    cmp eax, %2
    sete dl
%endmacro

%macro SCREEN 1                          ; edx = 1 if %1 is the top screen
    xor edx, edx
    lea rax, [%1]
    cmp [ui_screen], rax
    sete dl
%endmacro

%macro EQ 2                              ; edx = 1 if dword %1 == %2
    xor edx, edx
    cmp dword %1, %2
    sete dl
%endmacro

; ---------------------------------------------------------------- the tools
TEST ap_tools, "audit-player: log to furnace stone, by mouse and keys"
ap_tools:
    PROC_BEGIN
    call ap_arena
    SET_BLOCK 2, 91, 0, B_LOG
    LOOK EAST, P_SIDE
    mov ecx, 200
    call ap_mine
    BLOCK_IS 2, 91, 0, B_AIR
    CHECK "a held button fells the log by hand"
    mov ecx, 40
    call ap_walk
    COUNT B_LOG, 1
    CHECK "walking up to it picks the log up"

    mov ecx, B_LOG                   ; two more, as picked up
    mov edx, 2
    xor r8d, r8d
    call inv_add
    STAND 0.5, 91.001, 0.5, EAST, 0.0
    RUN 20

    TAP 'E'
    SCREEN screen_inventory
    CHECK "I opens the inventory"
    CLICK_ITEM B_LOG
    CLICK SK_GRID, 0, 1
    CLICK SK_RESULT, 0, 1
    CLICK SK_RESULT, 0, 1
    CLICK SK_RESULT, 0, 1
    HOLDS inv_cursor, B_PLANKS, 12
    CHECK "three logs become twelve planks on the mouse"
    CLICK SK_GRID, 0, 2
    CLICK SK_GRID, 1, 2
    CLICK SK_GRID, 2, 2
    CLICK SK_GRID, 3, 2
    CLICK SK_MAIN, 20, 1             ; the other 8 planks
    CLICK SK_RESULT, 0, 1
    CLICK SK_MAIN, 1, 1
    HOLDS inv_main + STACK_SIZE, B_WORKBENCH, 1
    CHECK "four planks in the 2x2 grid make a crafting table"
    TAP VK_ESCAPE

    TAP '2'
    LOOK EAST, P_FLOOR
    call ap_use
    BLOCK_IS 2, 91, 0, B_WORKBENCH
    CHECK "which is placed with the right button"
    COUNT B_WORKBENCH, 0
    CHECK "and leaves the hand"

    TAP '9'
    LOOK EAST, P_SIDE
    call ap_use
    SCREEN screen_bench
    CHECK "right click opens it"
    CLICK SK_MAIN, 20, 1             ; sticks: two planks, one above the other
    CLICK SK_GRID, 1, 2
    CLICK SK_GRID, 4, 2
    CLICK SK_MAIN, 20, 1
    CLICK SK_RESULT, 0, 1
    CLICK SK_MAIN, 21, 1
    CLICK SK_MAIN, 20, 1             ; pickaxe
    CLICK SK_GRID, 0, 2
    CLICK SK_GRID, 1, 2
    CLICK SK_GRID, 2, 2
    CLICK SK_MAIN, 20, 1
    CLICK SK_MAIN, 21, 1
    CLICK SK_GRID, 4, 2
    CLICK SK_GRID, 7, 2
    CLICK SK_MAIN, 21, 1
    CLICK SK_RESULT, 0, 1
    CLICK SK_MAIN, 0, 1
    HOLDS inv_main, I_WOOD_PICK, 1
    CHECK "a wooden pickaxe is crafted on it"
    HOLDS inv_main + 20 * STACK_SIZE, B_PLANKS, 3
    CHECK "from three of the planks"
    TAP VK_ESCAPE

    TAP '1'
    SET_BLOCK 0, 91, 2, B_STONE
    LOOK SOUTH, P_SIDE
    mov ecx, 90
    call ap_mine
    BLOCK_IS 0, 91, 2, B_AIR
    CHECK "the pickaxe mines stone"
    xor edx, edx
    cmp word [inv_main + ST_DMG], 1
    sete dl
    CHECK "and has lost one use"
    mov ecx, 40
    call ap_walk
    COUNT B_COBBLE, 1
    CHECK "cobblestone is picked up"

    mov ecx, B_COBBLE
    mov edx, 7
    xor r8d, r8d
    call inv_add
    STAND 0.5, 91.001, 0.5, EAST, 0.0
    RUN 20
    TAP '9'
    LOOK EAST, P_SIDE
    call ap_use
    CLICK_ITEM B_COBBLE
%assign k 0
%rep 9
%if k != 4
    CLICK SK_GRID, k, 2
%endif
%assign k k + 1
%endrep
    CLICK SK_RESULT, 0, 1
    CLICK SK_MAIN, 2, 1
    HOLDS inv_main + 2 * STACK_SIZE, B_FURNACE, 1
    CHECK "eight cobblestone in a ring make a furnace"
    TAP VK_ESCAPE

    TAP '3'
    LOOK SOUTH, P_FLOOR
    call ap_use
    BLOCK_IS 0, 91, 2, B_FURNACE
    CHECK "which is placed"
    mov ecx, B_COBBLE
    mov edx, 1
    xor r8d, r8d
    call inv_add
    TAP '9'
    LOOK SOUTH, P_SIDE
    call ap_use
    SCREEN screen_furnace
    CHECK "and opened"
    CLICK_ITEM B_COBBLE
    CLICK SK_FIN, 0, 1
    CLICK_ITEM B_PLANKS
    CLICK SK_FUEL, 0, 1
    RUN 450                          ; 7.5 s: not yet
    CLICK SK_FOUT, 0, 1
    HOLDS inv_cursor, 0, 0
    CHECK "nothing is ready before 8 seconds"
    RUN 60
    CLICK SK_FOUT, 0, 1
    HOLDS inv_cursor, B_STONE, 1
    CHECK "then a stone, burnt with planks"
    CLICK SK_MAIN, 25, 1
    TAP VK_ESCAPE
    EQ [ui_depth], 0
    CHECK "and the screen closes"
    PROC_END

; ---------------------------------------------------------------- food
TEST ap_food, "audit-player: eating while looking at the ground"
ap_food:
    PROC_BEGIN
    call ap_arena
    mov dword [p_health], 10
    lea rcx, [inv_main]
    mov edx, I_BREAD
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    LOOK EAST, P_FLOOR
    call ap_use
    EQ [p_health], 15
    CHECK "bread heals 5 on a right click"
    HOLDS inv_main, 0, 0
    CHECK "and is gone"
    BLOCK_IS 2, 91, 0, B_AIR
    CHECK "nothing is placed"
    PROC_END

; ---------------------------------------------------------------- armour
TEST ap_armour, "audit-player: armour put on by clicks softens a fall"
ap_armour:
    PROC_BEGIN
    call ap_arena
%assign k 0
%rep 4
    lea rcx, [inv_main + k * STACK_SIZE]
    mov edx, I_IRON_HELMET + k
    mov r8d, 1
    xor r9d, r9d
    call inv_set
%assign k k + 1
%endrep
    TAP 'E'
%assign k 0
%rep 4
    CLICK SK_MAIN, k, 1
    CLICK SK_ARMOR, k, 1
%assign k k + 1
%endrep
    TAP 'E'
    EQ [p_armor_pts], 20
    CHECK "a suit of iron shows 20 points"
    STAND 0.5, 104.0, 0.5, EAST, 0.0
    RUN 150
    EQ [p_health], 18
    CHECK "a 13 block fall costs 2 of its 10 hp"
    xor edx, edx
    cmp word [inv_armor + ST_DMG], 10
    jne .worn
    cmp word [inv_armor + 3 * STACK_SIZE + ST_DMG], 10
    sete dl
.worn:
    CHECK "each piece wears by the damage that met it"
    PROC_END

; ---------------------------------------------------------------- death
TEST ap_death, "audit-player: death, the respawn button, the things again"
ap_death:
    PROC_BEGIN
    call ap_arena
    lea rcx, [inv_main]
    mov edx, B_DIRT
    mov r8d, 5
    xor r9d, r9d
    call inv_set
    lea rcx, [inv_main + 12 * STACK_SIZE]
    mov edx, I_IRON_SWORD
    mov r8d, 1
    mov r9d, 3
    call inv_set
    STAND 0.5, 125.0, 0.5, EAST, 0.0
    RUN 200
    EQ [p_dead], 1
    CHECK "a 34 block fall kills"
    SCREEN screen_death
    CHECK "the death screen opens"
    COUNT B_DIRT, 0
    CHECK "the inventory is empty"
    SEND WM_KEYDOWN, VK_ESCAPE
    RUN 90
    SCREEN screen_death
    CHECK "Esc does not leave it"
    mov ecx, 320                     ; the Respawn button
    mov edx, 215
    mov r8d, 1
    mov r9d, 1
    call ui_mouse
    EQ [ui_depth], 0
    CHECK "the button closes it"
    xor edx, edx
    cmp dword [p_dead], 0
    jne .alive
    cmp dword [p_health], 20
    sete dl
.alive:
    CHECK "alive again with 20 hp"
    RUN 20
    COUNT B_DIRT, 0
    CHECK "carrying nothing"
    ; visit what lies about
    mov r14d, 3
.round:
    lea rbx, [entities]
    xor esi, esi
.entity:
    test dword [rbx + E_FLAGS], EF_ACTIVE
    jz .next
    cmp dword [rbx + E_TYPE], ET_ITEM
    jne .next
    mov eax, [rbx + E_X]
    mov [player_x], eax
    mov eax, [rbx + E_Y]
    mov [player_y], eax
    mov eax, [rbx + E_Z]
    mov [player_z], eax
    xor eax, eax
    mov [vel_x], eax
    mov [vel_y], eax
    mov [vel_z], eax
    mov [p_fall], eax
    RUN 20
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .entity
    dec r14d
    jnz .round
    COUNT B_DIRT, 5
    CHECK "the dirt is picked up again"
    mov ecx, I_IRON_SWORD
    call ap_find
    xor edx, edx
    cmp eax, 0
    jl .no_sword
    lea rcx, [inv_main]
    cmp word [rcx + rax * STACK_SIZE + ST_DMG], 3
    sete dl
.no_sword:
    CHECK "and the sword, as worn as before"
    PROC_END

; ---------------------------------------------------------------- sand
TEST ap_buried, "audit-player: sand on the head suffocates"
ap_buried:
    PROC_BEGIN
    call ap_arena
    SET_BLOCK 0, 97, 0, B_SAND       ; lands in the feet cell
    SET_BLOCK 0, 97, 0, B_SAND       ; on top of it, over the eyes
    BLOCK_IS 0, 92, 0, B_SAND
    CHECK "sand drops at once onto the head"
    RUN 90                           ; 1.5 s
    xor edx, edx
    mov eax, 20
    sub eax, [p_health]
    cmp eax, 2
    jl .hurt
    cmp eax, 4
    setle dl
.hurt:
    CHECK "which costs 1 hp each half second"
    PROC_END

; ---------------------------------------------------------------- ladders
TEST ap_ladder, "audit-player: ladders put up by hand are climbed"
ap_ladder:
    PROC_BEGIN
    call ap_arena
    mov ebx, 91
.wall:
    mov ecx, 3
    mov edx, ebx
    xor r8d, r8d
    mov r9d, B_STONE
    call set_block
    inc ebx
    cmp ebx, 95
    jle .wall
    lea rcx, [inv_main]
    mov edx, B_LADDER
    mov r8d, 8
    xor r9d, r9d
    call inv_set
    ; the wall's face at heights 91.5 .. 95.5, from 2.5 blocks away
    LOOK EAST, -0.4210
    call ap_use
    LOOK EAST, -0.0480
    call ap_use
    LOOK EAST, 0.3370
    call ap_use
    LOOK EAST, 0.6450
    call ap_use
    LOOK EAST, 0.8560
    call ap_use
    xor r12d, r12d
    mov ebx, 91
.count:
    mov ecx, 2
    mov edx, ebx
    xor r8d, r8d
    call get_block
    cmp eax, B_LADDER
    jne .none
    inc r12d
.none:
    inc ebx
    cmp ebx, 95
    jle .count
    EQ r12d, 5
    CHECK "five rungs go up the wall"
    COUNT B_LADDER, 3
    CHECK "from the stack in hand"
    LOOK EAST, 0.0
    mov ecx, 170
    call ap_walk
    movss xmm0, [player_y]
    IN_RANGE 95.9, 96.2
    CHECK "walking into them climbs onto the five block wall"
    EQ [p_health], 20
    CHECK "unhurt"
    PROC_END

; ---------------------------------------------------------------- doors, slabs
TEST ap_door, "audit-player: a door and a slab put down by hand"
ap_door:
    PROC_BEGIN
    call ap_arena
    lea rcx, [inv_main]
    mov edx, I_DOOR
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    lea rcx, [inv_main + STACK_SIZE]
    mov edx, B_SLAB
    mov r8d, 2
    xor r9d, r9d
    call inv_set
    LOOK EAST, P_FLOOR
    call ap_use
    BLOCK_IS 2, 91, 0, B_DOOR
    CHECK "the door stands where it was aimed"
    LOOK EAST, 0.0
    mov ecx, 60
    call ap_walk
    movss xmm0, [player_x]
    IN_RANGE 1.4, 1.75
    CHECK "closed, it stops the player at its panel"
    STAND 0.5, 91.001, 0.5, EAST, -0.3
    RUN 10
    call ap_use                      ; open
    mov ecx, 2
    mov edx, 91
    xor r8d, r8d
    call get_data
    xor edx, edx
    test eax, 4
    setnz dl
    CHECK "a right click opens it"
    LOOK EAST, 0.0
    mov ecx, 60
    call ap_walk
    movss xmm0, [player_x]
    IN_RANGE 2.9, 6.5
    CHECK "and then it lets him through"

    STAND 0.5, 91.001, 4.5, EAST, P_FLOOR
    RUN 10
    TAP '2'
    call ap_use
    BLOCK_IS 2, 91, 4, B_SLAB
    CHECK "a slab goes down"
    LOOK EAST, 0.0
    mov ecx, 25                      ; 1.8 blocks: onto it
    call ap_walk
    movss xmm0, [player_y]
    IN_RANGE 91.45, 91.55
    CHECK "and is walked up onto"
    PROC_END

; ---------------------------------------------------------------- the drop key
TEST ap_drop, "audit-player: Q drops one, which is picked up later"
ap_drop:
    PROC_BEGIN
    call ap_arena
    lea rcx, [inv_main]
    mov edx, I_STICK
    mov r8d, 6
    xor r9d, r9d
    call inv_set
    LOOK EAST, 0.0
    TAP 'Q'
    COUNT I_STICK, 5
    CHECK "one stick leaves the hand"
    RUN 100
    mov ecx, 45
    call ap_walk
    COUNT I_STICK, 6
    CHECK "and comes back when walked over"
    PROC_END

; ---------------------------------------------------------------- stew
TEST ap_stew, "audit-player: stew from two mushrooms, the bowl stays"
ap_stew:
    PROC_BEGIN
    call ap_arena
    lea rcx, [inv_main]
    mov edx, B_PLANKS
    mov r8d, 3
    xor r9d, r9d
    call inv_set
    lea rcx, [inv_main + STACK_SIZE]
    mov edx, B_MUSH_BROWN
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    lea rcx, [inv_main + 2 * STACK_SIZE]
    mov edx, B_MUSH_RED
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    SET_BLOCK 2, 91, 0, B_WORKBENCH
    TAP '9'
    LOOK EAST, P_SIDE
    call ap_use
    CLICK SK_MAIN, 0, 1
    CLICK SK_GRID, 0, 2
    CLICK SK_GRID, 4, 2
    CLICK SK_GRID, 2, 2
    CLICK SK_RESULT, 0, 1
    CLICK SK_MAIN, 10, 1
    HOLDS inv_main + 10 * STACK_SIZE, I_BOWL, 4
    CHECK "three planks in a V make four bowls"
    CLICK SK_MAIN, 1, 1
    CLICK SK_GRID, 1, 1
    CLICK SK_MAIN, 2, 1
    CLICK SK_GRID, 4, 1
    CLICK SK_MAIN, 10, 1
    CLICK SK_GRID, 7, 2
    CLICK SK_MAIN, 10, 1
    CLICK SK_RESULT, 0, 1
    CLICK SK_MAIN, 0, 1
    HOLDS inv_main, I_STEW, 1
    CHECK "mushrooms over a bowl make stew"
    TAP VK_ESCAPE
    TAP '1'
    mov dword [p_health], 6
    LOOK EAST, 0.4
    call ap_use
    EQ [p_health], 16
    CHECK "which heals 10"
    HOLDS inv_main, I_BOWL, 1
    CHECK "and leaves the bowl in the hand"
    PROC_END

; ---------------------------------------------------------------- the name
TEST ap_apple, "audit-player: a player named Notch drops an apple"
ap_apple:
    PROC_BEGIN
    call ap_arena
    ; the name comes from the options file
    lea rcx, [options_file]
    lea rdx, [ap_s_file]
    call str_copy
    lea rcx, [p_name]
    lea rdx, [ap_s_notch]
    call str_copy
    call options_save
    lea rcx, [p_name]
    lea rdx, [ap_s_player]
    call str_copy
    call options_load
    mov byte [options_file], 0
    lea rcx, [p_name]
    lea rdx, [ap_s_notch]
    call str_equal
    mov edx, eax
    CHECK "the options file gives the player's name"
    call player_die
    xor r12d, r12d
    lea rbx, [entities]
    xor esi, esi
.entity:
    test dword [rbx + E_FLAGS], EF_ACTIVE
    jz .next
    cmp dword [rbx + E_TYPE], ET_ITEM
    jne .next
    cmp word [rbx + IT_ID], I_APPLE
    jne .next
    inc r12d
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .entity
    EQ r12d, 1
    CHECK "one apple lies where Notch fell"
    lea rcx, [p_name]
    lea rdx, [ap_s_player]
    call str_copy
    call player_respawn
    PROC_END

; ---------------------------------------------------------------- swimming
TEST ap_pool, "audit-player: out of deep water onto the shore"
ap_pool:
    PROC_BEGIN
    call ap_arena
    ; water two deep at x -3..2, z -2..2 with a stone rim; the shore beyond
    ; x = 3 is one block above the lower rim of the water
    mov r12d, -4
.x:
    mov r13d, -3
.z:
    mov r14d, 90
.y:
    mov r9d, B_STONE
    cmp r12d, -4
    je .set
    cmp r13d, -3
    je .set
    cmp r13d, 3
    je .set
    cmp r12d, 2
    jg .set
    mov r9d, B_WATER
.set:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call world_set_raw
    inc r14d
    cmp r14d, 91
    jle .y
    inc r13d
    cmp r13d, 3
    jle .z
    inc r12d
    cmp r12d, 7
    jle .x
    STAND 0.5, 90.2, 0.5, EAST, 0.0
    RUN 10
    EQ [in_water], 1
    CHECK "the player is in the water"
    SEND WM_KEYDOWN, 'W'
    SEND WM_KEYDOWN, VK_SPACE
    RUN 150
    SEND WM_KEYUP, VK_SPACE
    SEND WM_KEYUP, 'W'
    RUN 60
    movss xmm0, [player_x]
    IN_RANGE 3.3, 12.0
    CHECK "swimming at the bank with jump held gets him over it"
    movss xmm0, [player_y]
    IN_RANGE 90.9, 92.1
    CHECK "and he stands dry"
    EQ [in_water], 0
    CHECK "out of the water"
    EQ [p_health], 20
    CHECK "unhurt"
    PROC_END
