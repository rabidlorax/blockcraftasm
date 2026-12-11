; Blockcraft ASM - tests of aiming, breaking, placing and using. Owner: P10.
; The arena: a stone floor at y = 90, air above. The player stands on it at
; (0.5, 91, 0.5), eye at y 92.62, usually looking along +x; origin (0, 0), so
; relative and absolute coordinates are the same.
%include "testlib.inc"
%include "entity/entdata.inc"

%define EAST        1.5707964            ; yaw towards +x
; pitch that meets the point 2 blocks ahead of the eye at some height
%define P_FLOOR     -0.6810              ; floor top, y 91
%define P_SLAB      -0.5114              ; y 91.5
%define P_FARM      -0.3293              ; y 91.9375
%define P_TOP       -0.3011              ; top of a block standing on the floor

section .rdata align=16
iat_abs:      dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
iat_f_floor:  dd 90.0
iat_f_edge:   dd 13.0
iat_f_half:   dd 0.5
iat_f_two:    dd 2.5
iat_f_y:      dd 91.0
iat_f_eye:    dd 92.62

section .bss
alignb 8
iat_spawn:    resq 1                     ; saved hooks
iat_hurt:     resq 1
iat_sign:     resq 1
iat_hit:      resq 1
iat_last:     resd 1                     ; recorder: last id dropped
iat_total:    resd 1                     ; drops since reset
iat_flint:    resd 1
iat_dmg:      resd 1
iat_blows:    resd 1
iat_signs:    resd 3                     ; x y z of the editor opened
iat_opened:   resd 1
iat_fire:     resd 256                   ; the fire tile as this test found it

section .text

; ---------------------------------------------------------------- helpers
iat_setup:
    PROC_BEGIN
    ; ticks animate the fire tile, and a later test reads single texels of it
    lea rcx, [iat_fire]
    lea rdx, [tiles + T_FIRE * 1024]
    mov r8d, 1024
    call mem_copy
    mov ecx, 12345
    mov edx, 2
    call t_world
    xor ecx, ecx
    mov edx, 91
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov r13d, -12
.z:
    mov r12d, -12
.x:
    mov r14d, 90
.y:
    xor r9d, r9d
    cmp r14d, 90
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
    mov dword [slot], 0
    mov dword [mouse_l], 0
    mov dword [mouse_r], 0
    mov dword [click_l], 0
    mov dword [click_r], 0
    STAND 0.5, 91.001, 0.5, EAST, 0.0
    RUN 20
    PROC_END

; at the end of every test
iat_done:
    sub rsp, 40
    lea rcx, [tiles + T_FIRE * 1024]
    lea rdx, [iat_fire]
    mov r8d, 1024
    call mem_copy
    add rsp, 40
    ret

; hold ecx x edx, damage r8d, in hotbar slot 0
iat_hold:
    PROC_BEGIN
    mov r9d, r8d
    mov r8d, edx
    mov edx, ecx
    lea rcx, [inv_main]
    call inv_set
    mov dword [slot], 0
    PROC_END

%macro HOLD 2-3 0                        ; id, count, damage
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    call iat_hold
%endmacro

%macro LOOK 1                            ; pitch
    mov dword [pitch], __float32__(%1)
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

; edx = 1 if the data of block (x, y, z) is d
%macro DATA_IS 4
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    call get_data
    xor edx, edx
    cmp eax, %4
    sete dl
%endmacro

; edx = 1 if the hotbar's first slot holds id x count
%macro SLOT_IS 2
    xor edx, edx
    cmp word [inv_main + ST_ID], %1
    jne %%no
    cmp byte [inv_main + ST_COUNT], %2
    sete dl
%%no:
%endmacro

%macro EQ 2                              ; edx = 1 if dword a == b
    xor edx, edx
    cmp dword %1, %2
    sete dl
%endmacro

%macro SECONDS 3                         ; block, low, high
    mov ecx, %1
    call interact_break_seconds
    IN_RANGE %2, %3
%endmacro

; the drop recorder in place of itement_spawn. Only drops inside the arena
; count: plants in the dark under its floor pop on random ticks.
iat_record:
    movss xmm0, [itement_pos + 4]
    comiss xmm0, [iat_f_floor]
    jb .done
    movss xmm0, [itement_pos]
    andps xmm0, [iat_abs]
    comiss xmm0, [iat_f_edge]
    ja .done
    movss xmm0, [itement_pos + 8]
    andps xmm0, [iat_abs]
    comiss xmm0, [iat_f_edge]
    ja .done
    mov [iat_last], ecx
    add [iat_total], edx
    cmp ecx, I_FLINT
    jne .done
    inc dword [iat_flint]
.done:
    xor eax, eax
    ret

iat_record_on:
    mov rax, [blockticks_spawn_fn]
    mov [iat_spawn], rax
    lea rax, [iat_record]
    mov [blockticks_spawn_fn], rax
iat_record_reset:
    mov dword [iat_last], 0
    mov dword [iat_total], 0
    mov dword [iat_flint], 0
    ret

iat_record_off:
    mov rax, [iat_spawn]
    mov [blockticks_spawn_fn], rax
    ret

; put block ecx at (2, 92, 0), aim at it and break it at once
iat_break:
    PROC_BEGIN
    mov r9d, ecx
    mov ecx, 2
    mov edx, 92
    xor r8d, r8d
    call set_block
    call iat_record_reset
    LOOK 0.0
    call pick_target
    call do_break
    PROC_END

; eax = number of live entities of type ecx
iat_count:
    xor eax, eax
    lea rdx, [entities]
    mov r8d, ENT_MAX
.next:
    test dword [rdx + E_FLAGS], EF_ACTIVE
    jz .skip
    test dword [rdx + E_FLAGS], EF_DEAD
    jnz .skip
    cmp [rdx + E_TYPE], ecx
    jne .skip
    inc eax
.skip:
    add rdx, ENT_SIZE
    dec r8d
    jnz .next
    ret

iat_zombie_hurt:
    mov [iat_dmg], edx
    mov eax, [interact_blow]             ; counts only as a player's blow
    add [iat_blows], eax
    mov eax, 1
    ret

iat_sign_open:
    mov [iat_signs], ecx
    mov [iat_signs + 4], edx
    mov [iat_signs + 8], r8d
    inc dword [iat_opened]
    ret

; a BR_HIT that takes the block away, as priming TNT does
iat_hit_removes:
    sub rsp, 40
    xor r9d, r9d
    call set_block
    add rsp, 40
    ret

; ---------------------------------------------------------------- times
TEST test_iat_times, "interact: break times by block and tool"
test_iat_times:
    PROC_BEGIN
    call iat_setup
    SECONDS B_STONE, 7.49, 7.51
    CHECK "stone takes 7.5 s by hand"
    SECONDS B_DIRT, 0.74, 0.76
    CHECK "dirt takes 0.75 s by hand"
    SECONDS B_LEAVES, 0.29, 0.31
    CHECK "leaves take 0.3 s"
    SECONDS B_DOOR, 4.49, 4.51
    CHECK "a door takes 4.5 s"
    SECONDS B_TORCH, 0.0, 0.0
    CHECK "a torch breaks at once"
    SECONDS B_BEDROCK, -1.0, -1.0
    CHECK "bedrock never breaks"
    HOLD I_WOOD_PICK, 1
    SECONDS B_STONE, 1.12, 1.13
    CHECK "stone takes 1.13 s with a wooden pickaxe"
    SECONDS B_COAL_ORE, 2.24, 2.26
    CHECK "coal ore takes 2.25 s with a wooden pickaxe"
    SECONDS B_IRON_ORE, 14.9, 15.1
    CHECK "iron ore is 15 s with too weak a pickaxe"
    HOLD I_STONE_PICK, 1
    SECONDS B_IRON_ORE, 1.12, 1.13
    CHECK "iron ore takes 1.13 s with a stone pickaxe"
    HOLD I_IRON_PICK, 1
    SECONDS B_OBSIDIAN, 49.9, 50.1
    CHECK "obsidian is 50 s with an iron pickaxe"
    HOLD I_DIAMOND_PICK, 1
    SECONDS B_OBSIDIAN, 14.9, 15.1
    CHECK "obsidian takes 15 s with a diamond pickaxe"
    HOLD I_IRON_SHOVEL, 1
    SECONDS B_GRAVEL, 0.14, 0.16
    CHECK "an iron shovel digs gravel six times faster"
    HOLD I_WOOD_SWORD, 1
    SECONDS B_DIRT, 0.49, 0.51
    CHECK "a sword is 1.5 times as fast on dirt"
    mov dword [on_ground], 0
    HOLD I_BOW, 1
    SECONDS B_STONE, 37.4, 37.6
    CHECK "off the ground digging is five times slower"
    call iat_done
    PROC_END

; ---------------------------------------------------------------- mining
TEST test_iat_mine, "interact: holding the button mines, with cracks"
test_iat_mine:
    PROC_BEGIN
    call iat_setup
    call iat_record_on
    SET_BLOCK 2, 92, 0, B_STONE
    SEND WM_LBUTTONDOWN, 0
    RUN 120
    BLOCK_IS 2, 92, 0, B_STONE
    and edx, 1
    cmp dword [render_crack_stage], 3
    je .cracked
    xor edx, edx
.cracked:
    CHECK "after 2 of 7.5 s the stone shows crack stage 3"
    RUN 320
    BLOCK_IS 2, 92, 0, B_STONE
    CHECK "stone by hand is still there at 7.3 s"
    RUN 20
    BLOCK_IS 2, 92, 0, B_AIR
    CHECK "and gone at 7.7 s"
    EQ [iat_total], 0
    CHECK "stone broken by hand drops nothing"
    SEND WM_LBUTTONUP, 0
    RUN 1
    EQ [render_crack_stage], 0
    CHECK "releasing clears the cracks"

    HOLD I_WOOD_PICK, 1
    SET_BLOCK 2, 92, 0, B_STONE
    RUN 30
    SEND WM_LBUTTONDOWN, 0
    RUN 60
    BLOCK_IS 2, 92, 0, B_STONE
    CHECK "a wooden pickaxe has not finished at 1 s"
    RUN 20
    BLOCK_IS 2, 92, 0, B_AIR
    CHECK "and has at 1.33 s"
    SEND WM_LBUTTONUP, 0
    EQ [iat_last], B_COBBLE
    cmp dword [iat_total], 1
    je .one
    xor edx, edx
.one:
    CHECK "the pickaxe brought one cobblestone"
    xor edx, edx
    cmp word [inv_main + ST_DMG], 1
    sete dl
    CHECK "and lost one use"

    SET_BLOCK 2, 92, 0, B_STONE
    RUN 30
    SEND WM_LBUTTONDOWN, 0
    RUN 45
    SEND WM_LBUTTONUP, 0
    RUN 1
    SEND WM_LBUTTONDOWN, 0
    RUN 45
    SEND WM_LBUTTONUP, 0
    BLOCK_IS 2, 92, 0, B_STONE
    CHECK "releasing the button starts the block over"

    ; a block taken away by its BR_HIT (as primed TNT is)
    mov rax, [blk_rows_ptr]
    mov rcx, [rax + B_SPONGE * BR_SIZE + BR_HIT]
    mov [iat_hit], rcx
    lea rcx, [iat_hit_removes]
    mov [rax + B_SPONGE * BR_SIZE + BR_HIT], rcx
    call iat_record_reset
    SET_BLOCK 2, 92, 0, B_SPONGE
    RUN 30
    CLICK_L
    mov rax, [blk_rows_ptr]
    mov rcx, [iat_hit]
    mov [rax + B_SPONGE * BR_SIZE + BR_HIT], rcx
    BLOCK_IS 2, 92, 0, B_AIR
    cmp dword [iat_total], 0
    je .hit_ok
    xor edx, edx
.hit_ok:
    CHECK "BR_HIT runs when digging starts and may take the block"
    call iat_record_off
    call iat_done
    PROC_END

; ---------------------------------------------------------------- drops
TEST test_iat_drops, "interact: drops, ore tiers and tool wear"
test_iat_drops:
    PROC_BEGIN
    call iat_setup
    call iat_record_on
    mov ecx, B_GLASS
    call iat_break
    BLOCK_IS 2, 92, 0, B_AIR
    cmp dword [iat_total], 0
    je .glass
    xor edx, edx
.glass:
    CHECK "glass drops nothing"
    HOLD I_DIAMOND_PICK, 1
    mov ecx, B_OBSIDIAN
    call iat_break
    EQ [iat_last], B_COBBLE
    CHECK "obsidian yields cobblestone"
    HOLD I_WOOD_PICK, 1
    mov ecx, B_IRON_ORE
    call iat_break
    EQ [iat_total], 0
    CHECK "a wooden pickaxe gets no iron ore"
    HOLD I_STONE_PICK, 1
    mov ecx, B_IRON_ORE
    call iat_break
    EQ [iat_last], B_IRON_ORE
    CHECK "a stone pickaxe does"
    HOLD I_STONE_PICK, 1, 64
    mov ecx, B_STONE
    call iat_break
    EQ [iat_total], 0
    cmp word [inv_main + ST_ID], 0
    je .gone
    xor edx, edx
.gone:
    CHECK "a pickaxe that wears out on stone leaves no drop"
    HOLD I_WOOD_SWORD, 1
    mov ecx, B_DIRT
    call iat_break
    xor edx, edx
    cmp word [inv_main + ST_DMG], 2
    sete dl
    CHECK "a sword loses 2 uses per block"
    HOLD I_WOOD_HOE, 1
    mov ecx, B_DIRT
    call iat_break
    xor edx, edx
    cmp word [inv_main + ST_DMG], 0
    sete dl
    CHECK "a hoe does not wear from digging"

    call iat_record_reset
    mov ebx, 1000
.gravel:
    xor ecx, ecx
    mov edx, 95
    xor r8d, r8d
    mov r9d, B_GRAVEL
    call blockticks_drop_block
    dec ebx
    jnz .gravel
    xor edx, edx
    cmp dword [iat_total], 1000
    jne .flint
    cmp dword [iat_flint], 60
    jl .flint
    cmp dword [iat_flint], 140
    jg .flint
    mov edx, 1
.flint:
    CHECK "gravel gives flint about one time in ten"
    call iat_record_off
    call iat_done
    PROC_END

; ---------------------------------------------------------------- aim
TEST test_iat_aim, "interact: reach 4 and the real shape of blocks"
test_iat_aim:
    PROC_BEGIN
    call iat_setup
    SET_BLOCK 5, 92, 0, B_STONE
    call pick_target
    EQ [target_valid], 0
    CHECK "a block 4.5 away is out of reach"
    SET_BLOCK 4, 92, 0, B_STONE
    call pick_target
    EQ [target_x], 4
    and edx, [target_valid]
    CHECK "a block 3.5 away is not"

    SET_BLOCK 4, 92, 0, B_AIR
    SET_BLOCK 2, 91, 0, B_STONE
    SET_BLOCK 2, 92, 0, B_TORCH | (1 << 8)
    SET_BLOCK 3, 92, 0, B_STONE
    mov dword [player_z], __float32__(0.8)
    call pick_target
    EQ [target_x], 3
    CHECK "the aim passes beside a torch"
    mov dword [player_z], __float32__(0.5)
    call pick_target
    EQ [target_x], 2
    CHECK "and finds it head on"

    SET_BLOCK 2, 92, 0, B_AIR
    SET_BLOCK 3, 92, 0, B_AIR
    SET_BLOCK 2, 91, 0, B_SLAB
    HOLD B_SLAB, 8
    LOOK P_SLAB
    call pick_target
    EQ [target_y], 91
    cmp dword [target_face], 1
    je .top
    xor edx, edx
.top:
    CHECK "the top of a slab is half a block down"
    CLICK_R
    BLOCK_IS 2, 91, 0, B_DOUBLE_SLAB
    mov ebx, edx
    BLOCK_IS 2, 92, 0, B_AIR
    and edx, ebx
    CHECK "a slab on a slab makes a double slab"
    SLOT_IS B_SLAB, 7
    CHECK "and uses one slab"
    call iat_done
    PROC_END

; ---------------------------------------------------------------- torches
TEST test_iat_attach, "interact: torches and ladders need support"
test_iat_attach:
    PROC_BEGIN
    call iat_setup
    call iat_record_on
    HOLD B_TORCH, 4
    LOOK P_FLOOR
    CLICK_R
    BLOCK_IS 2, 91, 0, B_TORCH
    mov ebx, edx
    DATA_IS 2, 91, 0, 1
    and edx, ebx
    CHECK "a torch stands on the floor"
    SLOT_IS B_TORCH, 3
    CHECK "and one torch is used up"
    SET_BLOCK 2, 91, 0, B_AIR
    SET_BLOCK 2, 92, 0, B_STONE
    LOOK 0.0
    CLICK_R
    DATA_IS 1, 92, 0, 4
    mov ebx, edx
    BLOCK_IS 1, 92, 0, B_TORCH
    and edx, ebx
    CHECK "a torch hangs on the clicked wall"
    call iat_record_reset
    SET_BLOCK 2, 92, 0, B_AIR
    BLOCK_IS 1, 92, 0, B_AIR
    cmp dword [iat_last], B_TORCH
    je .popped
    xor edx, edx
.popped:
    CHECK "and falls off when the wall goes"

    HOLD B_LADDER, 4
    LOOK P_FLOOR
    CLICK_R
    BLOCK_IS 2, 91, 0, B_AIR
    CHECK "a ladder cannot stand on the floor"
    SET_BLOCK 2, 92, 0, B_STONE
    LOOK 0.0
    CLICK_R
    DATA_IS 1, 92, 0, 4
    mov ebx, edx
    BLOCK_IS 1, 92, 0, B_LADDER
    and edx, ebx
    CHECK "a ladder hangs on a wall"
    call iat_record_reset
    SET_BLOCK 2, 92, 0, B_AIR
    BLOCK_IS 1, 92, 0, B_AIR
    cmp dword [iat_last], B_LADDER
    je .down
    xor edx, edx
.down:
    CHECK "and falls off with it"
    call iat_record_off
    call iat_done
    PROC_END

; ---------------------------------------------------------------- doors
TEST test_iat_door, "interact: doors are two tall, open and need a floor"
test_iat_door:
    PROC_BEGIN
    call iat_setup
    call iat_record_on
    HOLD I_DOOR, 1
    LOOK P_FLOOR
    CLICK_R
    BLOCK_IS 2, 91, 0, B_DOOR
    mov ebx, edx
    BLOCK_IS 2, 92, 0, B_DOOR
    and ebx, edx
    DATA_IS 2, 91, 0, 0
    and ebx, edx
    DATA_IS 2, 92, 0, 8
    and edx, ebx
    CHECK "a door fills two cells, panel towards the player"
    EQ dword [inv_main], 0
    CHECK "and leaves the hand"
    LOOK 0.0
    CLICK_R
    DATA_IS 2, 91, 0, 4
    mov ebx, edx
    DATA_IS 2, 92, 0, 12
    and edx, ebx
    CHECK "using it opens both halves"
    mov dword [player_z], __float32__(0.1)
    CLICK_R
    DATA_IS 2, 91, 0, 0
    mov ebx, edx
    DATA_IS 2, 92, 0, 8
    and edx, ebx
    CHECK "and closes them again"

    mov dword [player_z], __float32__(0.5)
    LOOK -0.642
    call iat_record_reset
    call pick_target
    EQ [target_y], 91
    mov ebx, edx
    call do_break
    BLOCK_IS 2, 91, 0, B_AIR
    and ebx, edx
    BLOCK_IS 2, 92, 0, B_AIR
    and edx, ebx
    CHECK "breaking one half removes both"
    EQ [iat_total], 1
    cmp dword [iat_last], I_DOOR
    je .item
    xor edx, edx
.item:
    CHECK "for one door"

    HOLD I_DOOR, 1
    LOOK P_FLOOR
    CLICK_R
    call iat_record_reset
    SET_BLOCK 2, 90, 0, B_AIR
    BLOCK_IS 2, 91, 0, B_AIR
    mov ebx, edx
    BLOCK_IS 2, 92, 0, B_AIR
    and ebx, edx
    EQ [iat_total], 1
    and edx, ebx
    CHECK "a door falls when its floor goes"
    SET_BLOCK 2, 90, 0, B_STONE

    ; two side by side: the second is hinged the other way
    HOLD I_DOOR, 1
    mov dword [player_z], __float32__(-0.5)
    CLICK_R
    HOLD I_DOOR, 1
    mov dword [player_z], __float32__(0.5)
    CLICK_R
    DATA_IS 2, 91, -1, 0
    mov ebx, edx
    DATA_IS 2, 91, 0, 7
    and ebx, edx
    DATA_IS 2, 92, 0, 15
    and edx, ebx
    CHECK "a second door beside it makes a double door"
    call iat_record_off
    call iat_done
    PROC_END

; ---------------------------------------------------------------- signs
TEST test_iat_sign, "interact: signs stand on blocks and open the editor"
test_iat_sign:
    PROC_BEGIN
    call iat_setup
    mov rax, [tileents_sign_open_fn]
    mov [iat_sign], rax
    lea rax, [iat_sign_open]
    mov [tileents_sign_open_fn], rax
    mov dword [iat_opened], 0
    HOLD I_SIGN, 1
    LOOK P_FLOOR
    CLICK_R
    BLOCK_IS 2, 91, 0, B_SIGN
    mov ebx, edx
    DATA_IS 2, 91, 0, 4
    and edx, ebx
    CHECK "a sign stands on the floor facing the player"
    EQ [iat_opened], 1
    cmp dword [iat_signs], 2
    jne .not_opened
    cmp dword [iat_signs + 4], 91
    je .opened
.not_opened:
    xor edx, edx
.opened:
    CHECK "and its editor opens"
    EQ dword [inv_main], 0
    CHECK "the sign leaves the hand"
    SET_BLOCK 2, 91, 0, B_AIR
    SET_BLOCK 2, 92, 0, B_STONE
    HOLD I_SIGN, 1
    LOOK 0.0
    CLICK_R
    BLOCK_IS 1, 92, 0, B_AIR
    cmp word [inv_main + ST_ID], I_SIGN
    je .no_wall
    xor edx, edx
.no_wall:
    CHECK "there are no wall signs"
    mov rax, [iat_sign]
    mov [tileents_sign_open_fn], rax
    call iat_done
    PROC_END

; ---------------------------------------------------------------- farming
TEST test_iat_farm, "interact: the hoe makes farmland, seeds go on it"
test_iat_farm:
    PROC_BEGIN
    call iat_setup
    SET_BLOCK 2, 91, 0, B_DIRT
    HOLD I_WOOD_HOE, 1
    LOOK P_TOP
    CLICK_R
    BLOCK_IS 2, 91, 0, B_FARMLAND
    CHECK "a hoe tills dirt"
    xor edx, edx
    cmp word [inv_main + ST_DMG], 1
    sete dl
    CHECK "and loses one use"
    HOLD I_SEEDS, 64
    LOOK P_FARM
    CLICK_R
    BLOCK_IS 2, 92, 0, B_CROPS
    mov ebx, edx
    DATA_IS 2, 92, 0, 0
    and edx, ebx
    CHECK "seeds sow wheat on farmland"
    SLOT_IS I_SEEDS, 63
    CHECK "and one seed is used"
    SET_BLOCK 2, 91, 3, B_STONE
    mov dword [player_z], __float32__(3.5)
    LOOK P_TOP
    CLICK_R
    BLOCK_IS 2, 92, 3, B_AIR
    cmp byte [inv_main + ST_COUNT], 63
    je .kept
    xor edx, edx
.kept:
    CHECK "seeds do nothing on stone"
    call iat_done
    PROC_END

; ---------------------------------------------------------------- buckets
TEST test_iat_bucket, "interact: buckets move sources, digging makes none"
test_iat_bucket:
    PROC_BEGIN
    call iat_setup
    SET_BLOCK 2, 91, 0, B_STONE          ; a one-cell pool
    SET_BLOCK 4, 91, 0, B_STONE
    SET_BLOCK 3, 91, -1, B_STONE
    SET_BLOCK 3, 91, 1, B_STONE
    SET_BLOCK 3, 91, 0, B_WATER
    HOLD I_BUCKET, 1
    LOOK -0.236
    CLICK_R
    BLOCK_IS 3, 91, 0, B_AIR
    mov ebx, edx
    SLOT_IS I_WATER_BUCKET, 1
    and edx, ebx
    CHECK "an empty bucket takes a water source"
    CLICK_R
    mov ecx, 3
    mov edx, 91
    xor r8d, r8d
    call fluids_is_source
    xor edx, edx
    cmp eax, I_WATER_BUCKET
    sete dl
    mov ebx, edx
    SLOT_IS I_BUCKET, 1
    and edx, ebx
    CHECK "a full bucket pours it back"
    SET_BLOCK 3, 91, 0, B_WATER_FLOW | (2 << 8)
    CLICK_R
    SLOT_IS I_BUCKET, 1
    CHECK "flowing water is not scooped up"
    SET_BLOCK 3, 91, 0, B_LAVA
    CLICK_R
    SLOT_IS I_LAVA_BUCKET, 1
    CHECK "a lava source fills it too"

    ; below sea level, beside water: no new source appears
    SET_BLOCK 0, 40, 5, B_WATER
    SET_BLOCK 1, 40, 5, B_STONE
    mov dword [target_x], 1
    mov dword [target_y], 40
    mov dword [target_z], 5
    mov dword [target_valid], 1
    call do_break
    BLOCK_IS 1, 40, 5, B_AIR
    CHECK "digging beside water leaves air for it to flow into"
    call iat_done
    PROC_END

; ---------------------------------------------------------------- attacks
TEST test_iat_attack, "interact: blows hit the aimed mob or painting"
test_iat_attack:
    PROC_BEGIN
    call iat_setup
    mov rax, [ety_rows_ptr]
    mov rcx, [rax + ET_ZOMBIE * ETY_SIZE + ETY_HURT]
    mov [iat_hurt], rcx
    lea rcx, [iat_zombie_hurt]
    mov [rax + ET_ZOMBIE * ETY_SIZE + ETY_HURT], rcx
    mov rsi, [rax + ET_ZOMBIE * ETY_SIZE + ETY_TICK]
    mov qword [rax + ET_ZOMBIE * ETY_SIZE + ETY_TICK], 0
    mov ecx, ET_ZOMBIE
    call entity_spawn
    mov rcx, rax
    movss xmm1, [iat_f_two]
    movss xmm2, [iat_f_y]
    movss xmm3, [iat_f_half]
    call entity_set_pos
    mov dword [iat_blows], 0
    call pick_target
    xor edx, edx
    cmp qword [target_entity], 0
    je .aimed
    cmp dword [target_valid], 0
    sete dl
.aimed:
    CHECK "a mob ahead takes the aim"
    HOLD I_IRON_SWORD, 1
    SEND WM_LBUTTONDOWN, 0
    RUN 30
    SEND WM_LBUTTONUP, 0
    EQ [iat_blows], 1
    cmp dword [iat_dmg], 8
    je .sword
    xor edx, edx
.sword:
    CHECK "one press is one blow of the iron sword"
    xor edx, edx
    cmp word [inv_main + ST_DMG], 1
    sete dl
    CHECK "a sword loses 1 use per blow"
    HOLD I_WOOD_PICK, 1
    CLICK_L
    EQ [iat_dmg], 2
    cmp word [inv_main + ST_DMG], 2
    je .pick
    xor edx, edx
.pick:
    CHECK "a pickaxe hits for 2 and loses 2 uses"
    mov ecx, 2
    mov edx, 91
    xor r8d, r8d
    mov r9d, B_PLANKS
    call interact_cell_free
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "no block can be put where a mob stands"
    SET_BLOCK 1, 92, 0, B_STONE
    call pick_target
    xor edx, edx
    cmp qword [target_entity], 0
    jne .hidden
    cmp dword [target_x], 1
    sete dl
.hidden:
    CHECK "a block in front hides the mob"
    SET_BLOCK 1, 92, 0, B_AIR
    mov rax, [ety_rows_ptr]
    mov rcx, [iat_hurt]
    mov [rax + ET_ZOMBIE * ETY_SIZE + ETY_HURT], rcx
    mov [rax + ET_ZOMBIE * ETY_SIZE + ETY_TICK], rsi

    call entity_clear_all
    SET_BLOCK 4, 92, 0, B_STONE
    mov ecx, 4
    mov edx, 92
    xor r8d, r8d
    mov r9d, 4
    call painting_place
    CLICK_L
    RUN 2
    mov ecx, ET_PAINTING
    call iat_count
    mov ebx, eax
    mov ecx, ET_ITEM
    call iat_count
    xor edx, edx
    test ebx, ebx
    jnz .painting
    cmp eax, 1
    sete dl
.painting:
    CHECK "a blow takes a painting down"
    call iat_done
    PROC_END

; ---------------------------------------------------------------- using
TEST test_iat_use, "interact: the block's use first, then the item's"
test_iat_use:
    PROC_BEGIN
    call iat_setup
    SET_BLOCK 2, 92, 0, B_CHEST
    HOLD B_PLANKS, 8
    CLICK_R
    BLOCK_IS 1, 92, 0, B_AIR
    cmp byte [inv_main + ST_COUNT], 8
    je .kept
    xor edx, edx
.kept:
    CHECK "using a chest places nothing"
    call ui_close_all                    ; the chest screen
    SET_BLOCK 2, 92, 0, B_STONE
    CLICK_R
    BLOCK_IS 1, 92, 0, B_PLANKS
    mov ebx, edx
    SLOT_IS B_PLANKS, 7
    and edx, ebx
    CHECK "on stone the block goes down and the count drops"

    SET_BLOCK 1, 92, 0, B_AIR
    SET_BLOCK 2, 92, 0, B_AIR
    HOLD I_BOW, 1
    lea rcx, [inv_main + STACK_SIZE]
    mov edx, I_ARROW
    mov r8d, 16
    xor r9d, r9d
    call inv_set
    LOOK 1.2                             ; at the sky
    CLICK_R
    mov ecx, ET_ARROW
    call iat_count
    xor edx, edx
    cmp eax, 1
    jne .shot
    cmp byte [inv_main + STACK_SIZE + ST_COUNT], 15
    sete dl
.shot:
    CHECK "the bow fires with nothing aimed at"
    RUN 30
    SEND WM_RBUTTONDOWN, 0
    RUN 60
    SEND WM_RBUTTONUP, 0
    movzx eax, byte [inv_main + STACK_SIZE + ST_COUNT]
    xor edx, edx
    cmp eax, 12
    jg .repeat
    cmp eax, 10
    setge dl
.repeat:
    CHECK "held down, the use button repeats every quarter second"

    call entity_clear_all
    SET_BLOCK 2, 92, 0, B_STONE
    HOLD I_PAINTING, 2
    LOOK 0.0
    RUN 30
    CLICK_R
    mov ecx, ET_PAINTING
    call iat_count
    xor edx, edx
    cmp eax, 1
    jne .hung
    cmp byte [inv_main + ST_COUNT], 1
    sete dl
.hung:
    CHECK "the painting item hangs a picture"
    call iat_done
    PROC_END

; ---------------------------------------------------------------- fire, TNT
TEST test_iat_fire, "interact: lighting, punching out and priming"
test_iat_fire:
    PROC_BEGIN
    call iat_setup
    HOLD I_FLINT_STEEL, 1
    LOOK P_FLOOR
    CLICK_R
    BLOCK_IS 2, 91, 0, B_FIRE
    cmp word [inv_main + ST_DMG], 1
    je .lit
    xor edx, edx
.lit:
    CHECK "flint and steel lights a fire and wears"
    CLICK_L
    BLOCK_IS 2, 91, 0, B_AIR
    CHECK "a punch puts it out"
    SET_BLOCK 2, 92, 0, B_TNT
    LOOK 0.0
    RUN 30
    CLICK_L
    mov ecx, ET_TNT
    call iat_count
    mov ebx, eax
    BLOCK_IS 2, 92, 0, B_AIR
    cmp ebx, 1
    je .primed
    xor edx, edx
.primed:
    CHECK "hitting TNT primes it"
    call entity_clear_all
    call iat_done
    PROC_END

; ---------------------------------------------------------------- placing
%macro PLACE 4                           ; x, y, z, id; eax = placed
    mov dword [rsp + 32], 1
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call interact_place_at
%endmacro

TEST test_iat_place, "interact: placing rules, sounds and picking"
test_iat_place:
    PROC_BEGIN
    call iat_setup
    PLACE 0, 91, 0, B_STONE
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "no block goes inside the player"
    PLACE 0, 91, 5, B_CHEST
    mov ebx, eax
    PLACE 1, 91, 5, B_CHEST
    and ebx, eax
    PLACE 2, 91, 5, B_CHEST
    xor edx, edx
    test eax, eax
    jnz .triple
    mov edx, ebx
.triple:
    CHECK "two chests join, a third is refused"
    PLACE 3, 91, 3, B_ROSE
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "a rose will not stand on stone"
    SET_BLOCK 3, 90, 3, B_DIRT
    PLACE 3, 91, 3, B_ROSE
    mov edx, eax
    CHECK "it does on dirt"

    ; sounds are heard from the camera
    mov eax, [player_x]
    mov [cam_x], eax
    mov dword [cam_y], __float32__(92.62)
    mov eax, [player_z]
    mov [cam_z], eax
    mov dword [opt_sound], 1
    call sound_reset
    PLACE 2, 91, 2, B_PLANKS
    EQ [sound_last_id], S_DIG + MAT_WOOD
    CHECK "placing sounds like the material"
    call sound_reset
    mov ecx, B_GLASS
    call iat_break
    EQ [sound_last_id], S_GLASS_BREAK
    CHECK "glass shatters"

    SET_BLOCK 2, 92, 0, B_DOUBLE_SLAB
    lea rcx, [inv_main + 3 * STACK_SIZE]
    mov edx, B_SLAB
    mov r8d, 5
    xor r9d, r9d
    call inv_set
    call pick_target
    SEND WM_MBUTTONDOWN, 0
    RUN 1
    EQ [slot], 3
    CHECK "middle click picks the matching hotbar slot"
    call iat_done
    PROC_END
