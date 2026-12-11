; Blockcraft ASM - tests of fire, flint and steel, primed TNT and explosions.
; Owner: P14 FIRETNT.
%include "testlib.inc"
%include "entity/tntdata.inc"
%include "entity/entdata.inc"

%define TEST_SEED 12345
%define FLOOR     90                     ; stone floor of the arena, air above
%define UP        91                     ; the cell on the floor
%define ARENA     12                     ; x, z in -12 .. 12

section .rdata align=4
ft_half:      dd 0.5
ft_blast_y:   dd 91.5

section .bss
ft_hook:      resq 1                     ; a hurt hook put aside
ft_hurt_hp:   resd 1
ft_dmg:       resd 3

section .text

; ---------------------------------------------------------------- helpers
; a fresh world with a stone floor 4 thick under open air, player at z 11
ft_arena:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    xor ecx, ecx
    mov edx, UP
    xor r8d, r8d
    call game_teleport               ; origin (0, 0): relative = absolute
    call chunks_load_sync
    mov r13d, -ARENA
.z:
    mov r12d, -ARENA
.x:
    mov r14d, FLOOR - 3
.y:
    mov r9d, B_STONE
    cmp r14d, FLOOR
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
    cmp r12d, ARENA
    jle .x
    inc r13d
    cmp r13d, ARENA
    jle .z
    mov ecx, -ARENA
    mov edx, -ARENA
    mov r8d, ARENA + 1
    mov r9d, ARENA + 1
    call light_relight_area
    call entity_clear_all
    call inv_clear
    mov dword [slot], 0
    mov dword [target_valid], 0
    STAND 0.5, 91.0, 11.5, 0.0, 0.0
    PROC_END

; write blocks of id [rsp arg] in the box: ecx = x0, edx = y0, r8d = z0,
; r9d = id; one cell
%macro RAW 4                             ; x, y, z, id
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call world_set_raw
%endmacro

%macro CELL_IS 4                         ; x, y, z, id -> edx = 1 / 0
    BLOCK_IS %1, %2, %3, %4
%endmacro

; and the running flag in edi with the condition code just computed
%macro AND_FLAG 1                        ; setcc suffix
    set%1 al
    movzx eax, al
    and edi, eax
%endmacro
%macro AND_BLOCK 4                       ; x, y, z, id
    BLOCK_IS %1, %2, %3, %4
    and edi, edx
%endmacro

; run ecx game ticks
ft_ticks:
    PROC_BEGIN
    mov ebx, ecx
.next:
    call game_tick
    dec ebx
    jnz .next
    PROC_END

; run ecx entity ticks
ft_entity_ticks:
    PROC_BEGIN
    mov ebx, ecx
.next:
    call entity_tick_all
    dec ebx
    jnz .next
    PROC_END

; eax = number of cells of block ecx in the arena, y FLOOR - 3 .. FLOOR + 15
ft_blocks:
    PROC_BEGIN
    mov r15d, ecx
    xor ebx, ebx
    mov r13d, -ARENA
.z:
    mov r12d, -ARENA
.x:
    mov r14d, FLOOR - 3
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
    cmp r14d, FLOOR + 15
    jle .y
    inc r12d
    cmp r12d, ARENA
    jle .x
    inc r13d
    cmp r13d, ARENA
    jle .z
    mov eax, ebx
    PROC_END

; eax = living entities of type ecx, rdx = the last of them (or 0). leaf
ft_find:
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

; call the callback in field ecx... of block %1 at (%3, %4, %5)
%macro BLOCK_CALL 5                      ; id, field, x, y, z
    mov eax, %1
    BLK_ROW rax, rax
    mov rax, [rax + %2]
    mov ecx, %3
    mov edx, %4
    mov r8d, %5
    call rax
%endmacro

; explode at (0.5, 91.5, 0.5) with power ecx / 10
ft_blast:
    sub rsp, 40
    movss xmm1, [ft_half]
    movss xmm2, [ft_blast_y]
    movss xmm3, [ft_half]
    call explode
    add rsp, 40
    ret

; the player at x = %1 on the floor, alive, then a TNT blast
%macro BLAST_PLAYER_AT 1
    STAND %1, 91.0, 0.5, 0.0, 0.0
    mov dword [p_dead], 0
    mov dword [p_health], 20
    mov dword [p_invuln], 0
    mov ecx, TNT_POWER
    call ft_blast
%endmacro

; ---------------------------------------------------------------- flint
TEST ft_flint, "fire: flint and steel lights a block, lights up and wears out"
ft_flint:
    PROC_BEGIN
    call ft_arena
    lea rcx, [inv_main]
    mov edx, I_FLINT_STEEL
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    mov dword [target_valid], 1
    mov dword [target_x], 0
    mov dword [target_y], FLOOR
    mov dword [target_z], 0
%macro STRIKE 0
    mov eax, I_FLINT_STEEL
    ITM_ROW rax, rax
    lea rcx, [inv_main]
    mov edx, 1                       ; the top face
    xor r8d, r8d
    call [rax + IR_USE]
%endmacro
    STRIKE
    mov edi, 1
    cmp eax, 1
    AND_FLAG e
    AND_BLOCK 0, UP, 0, B_FIRE
    cmp word [inv_main + ST_DMG], 1
    AND_FLAG e
    mov edx, edi
    CHECK "a fire stands on the block and one use is spent"
    mov ecx, 0
    mov edx, UP
    xor r8d, r8d
    call get_light
    and eax, 15
    mov edi, 1
    cmp eax, 15
    AND_FLAG e
    mov ecx, 2
    mov edx, UP
    xor r8d, r8d
    call get_light
    and eax, 15
    cmp eax, 13
    AND_FLAG e
    mov edx, edi
    CHECK "fire gives light 15"
    mov ebx, 63
.more:
    STRIKE
    dec ebx
    jnz .more
    mov edi, 1
    cmp byte [inv_main + ST_COUNT], 1
    AND_FLAG e
    cmp word [inv_main + ST_DMG], 64
    AND_FLAG e
    STRIKE
    cmp byte [inv_main + ST_COUNT], 0
    AND_FLAG e
    mov edx, edi
    CHECK "flint and steel breaks after 65 uses"
    mov dword [target_valid], 0
    PROC_END

; ---------------------------------------------------------------- support
TEST ft_support, "fire: it needs a floor or something that burns"
ft_support:
    PROC_BEGIN
    call ft_arena
    SET_BLOCK 0, 95, 0, B_FIRE
    CELL_IS 0, 95, 0, B_AIR
    CHECK "fire cannot hang in the air"
    RAW 3, 95, 0, B_PLANKS
    SET_BLOCK 2, 95, 0, B_FIRE
    CELL_IS 2, 95, 0, B_FIRE
    CHECK "it hangs beside planks"
    SET_BLOCK 3, 95, 0, B_AIR
    CELL_IS 2, 95, 0, B_AIR
    CHECK "it goes out when they are removed"
    RAW 3, 95, 0, B_WORKBENCH
    SET_BLOCK 2, 95, 0, B_FIRE
    CELL_IS 2, 95, 0, B_AIR
    CHECK "a crafting table does not burn"
    PROC_END

; ---------------------------------------------------------------- going out
TEST ft_burnout, "fire: with nothing to burn it goes out; punching ends it"
ft_burnout:
    PROC_BEGIN
    call ft_arena
    xor ecx, ecx
    mov edx, UP
    xor r8d, r8d
    call fire_light
    mov ecx, 35
    call ft_ticks
    CELL_IS 0, UP, 0, B_FIRE
    CHECK "a fire on bare stone burns for a while"
    mov ecx, 40
    call ft_ticks
    CELL_IS 0, UP, 0, B_AIR
    CHECK "then it goes out"
    xor ecx, ecx
    mov edx, UP
    xor r8d, r8d
    call fire_light
    BLOCK_CALL B_FIRE, BR_HIT, 0, UP, 0
    CELL_IS 0, UP, 0, B_AIR
    CHECK "punching puts it out"
    PROC_END

; ---------------------------------------------------------------- spreading
TEST ft_spread, "fire: it spreads along what burns and dies when it is eaten"
ft_spread:
    PROC_BEGIN
    call ft_arena
    mov dword [fire_rand_state], 0x1234567
    mov ebx, 1
.row:
    RAW ebx, UP, 0, B_CLOTH_WHITE
    inc ebx
    cmp ebx, 10
    jle .row
    xor ecx, ecx
    mov edx, UP
    xor r8d, r8d
    call fire_light
    mov ebx, 60                      ; up to 6000 ticks
.burn:
    mov ecx, 100
    call ft_ticks
    mov ecx, B_FIRE
    call ft_blocks
    test eax, eax
    jz .out
    dec ebx
    jnz .burn
.out:
    mov ecx, B_FIRE
    call ft_blocks
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "the fire ends once nothing is left to eat"
    mov ecx, B_CLOTH_WHITE
    call ft_blocks
    xor edx, edx
    cmp eax, 4
    setbe dl
    CHECK "it ran along the cloth and burnt most of it"
    mov ecx, B_STONE
    call ft_blocks
    xor edx, edx
    cmp eax, (2 * ARENA + 1) * (2 * ARENA + 1) * 4
    sete dl
    CHECK "stone does not burn"
    PROC_END

TEST ft_eats_tnt, "fire: the TNT it eats is primed"
ft_eats_tnt:
    PROC_BEGIN
    call ft_arena
    mov dword [fire_rand_state], 0x7654321
    RAW 1, UP, 0, B_TNT
    mov ebx, 300
.wait:
    ; light it again should it ever die first
    xor ecx, ecx
    mov edx, UP
    xor r8d, r8d
    call get_block
    cmp eax, B_FIRE
    je .burning
    xor ecx, ecx
    mov edx, UP
    xor r8d, r8d
    call fire_light
.burning:
    mov ecx, 5
    call ft_ticks
    mov ecx, ET_TNT
    call ft_find
    test eax, eax
    jnz .primed
    dec ebx
    jnz .wait
.primed:
    mov edi, 1
    test eax, eax
    AND_FLAG nz
    BLOCK_IS 1, UP, 0, B_TNT
    xor edx, 1
    and edi, edx
    mov edx, edi
    CHECK "the block became a primed TNT"
    call entity_clear_all
    PROC_END

; ---------------------------------------------------------------- TNT
TEST ft_fuse, "tnt: hitting it primes it; it flashes and blows after 4 s"
ft_fuse:
    PROC_BEGIN
    call ft_arena
    RAW 0, UP, 0, B_TNT
    BLOCK_CALL B_TNT, BR_HIT, 0, UP, 0
    mov ecx, ET_TNT
    call ft_find
    mov rsi, rdx
    mov edi, 1
    cmp eax, 1
    AND_FLAG e
    AND_BLOCK 0, UP, 0, B_AIR
    test rsi, rsi
    jz .none
    cmp dword [rsi + TNT_FUSE], 80
    AND_FLAG e
.none:
    mov edx, edi
    CHECK "a hit turns the block into primed TNT"
    test rsi, rsi
    jz .done
    mov rcx, rsi
    call tnt_flash
    mov edi, 1
    test eax, eax
    AND_FLAG nz
    mov dword [rsi + TNT_FUSE], 75
    mov rcx, rsi
    call tnt_flash
    test eax, eax
    AND_FLAG z
    mov dword [rsi + TNT_FUSE], 80
    mov edx, edi
    CHECK "it flashes"
    mov ecx, 79
    call ft_entity_ticks
    mov ecx, ET_TNT
    call ft_find
    mov edi, 1
    cmp eax, 1
    AND_FLAG e
    AND_BLOCK 0, FLOOR, 0, B_STONE
    mov edx, edi
    CHECK "nothing happens for 79 ticks"
    mov ecx, 1
    call ft_entity_ticks
    mov ecx, ET_TNT
    call ft_find
    mov edi, 1
    test eax, eax
    AND_FLAG z
    AND_BLOCK 0, FLOOR, 0, B_AIR
    mov edx, edi
    CHECK "the 80th tick blows a hole in the floor"
.done:
    call entity_clear_all
    PROC_END

TEST ft_chain, "tnt: a blast primes the TNT it reaches with a short fuse"
ft_chain:
    PROC_BEGIN
    call ft_arena
    RAW 0, UP, 0, B_TNT
    RAW 3, UP, 0, B_TNT
    xor ecx, ecx
    mov edx, UP
    xor r8d, r8d
    mov r9d, 1
    call tnt_prime
    mov ecx, 1
    call ft_entity_ticks
    mov ecx, ET_TNT
    call ft_find
    mov rsi, rdx
    mov edi, 1
    cmp eax, 1
    AND_FLAG e
    AND_BLOCK 3, UP, 0, B_AIR
    test rsi, rsi
    jz .none
    mov eax, [rsi + TNT_FUSE]
    sub eax, 9
    cmp eax, 20
    AND_FLAG be
.none:
    mov edx, edi
    CHECK "the second TNT has 0.5 to 1.5 s left"
    mov ecx, 40
    call ft_entity_ticks
    mov ecx, ET_TNT
    call ft_find
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "and then goes off too"
    call entity_clear_all
    PROC_END

TEST ft_resist, "tnt: bedrock survives a blast and water swallows it"
ft_resist:
    PROC_BEGIN
    call ft_arena
    RAW 1, UP, 0, B_BEDROCK
    RAW -1, UP, 0, B_OBSIDIAN
    RAW 0, UP, 1, B_STONE
    mov ecx, TNT_POWER
    call ft_blast
    CELL_IS 1, UP, 0, B_BEDROCK
    CHECK "bedrock survives"
    mov edi, 1
    AND_BLOCK -1, UP, 0, B_AIR
    AND_BLOCK 0, UP, 1, B_AIR
    mov edx, edi
    CHECK "obsidian is no tougher than stone"
    ; a pool around the same spot
    call ft_arena
    mov r13d, -2
.z:
    mov r12d, -2
.x:
    mov ebx, UP
.y:
    RAW r12d, ebx, r13d, B_WATER
    inc ebx
    cmp ebx, UP + 2
    jle .y
    inc r12d
    cmp r12d, 2
    jle .x
    inc r13d
    cmp r13d, 2
    jle .z
    RAW 1, UP, 0, B_STONE
    mov ecx, TNT_POWER
    call ft_blast
    mov edi, 1
    cmp dword [explosion_blocks], 0
    AND_FLAG e
    AND_BLOCK 1, UP, 0, B_STONE
    AND_BLOCK 0, FLOOR, 0, B_STONE
    mov edx, edi
    CHECK "under water nothing breaks"
    PROC_END

TEST ft_drops, "tnt: about 3 in 10 broken blocks drop"
ft_drops:
    PROC_BEGIN 16                    ; 0 broken, 4 items
    call ft_arena
    mov dword [p_dead], 1            ; the player is not part of this
    mov dword LV(0), 0
    mov dword LV(4), 0
    mov r15d, 3
.round:
    mov r13d, -4
.z:
    mov r12d, -4
.x:
    mov ebx, UP
.y:
    RAW r12d, ebx, r13d, B_DIRT
    inc ebx
    cmp ebx, UP + 8
    jle .y
    inc r12d
    cmp r12d, 4
    jle .x
    inc r13d
    cmp r13d, 4
    jle .z
    call entity_clear_all
    movss xmm1, [ft_half]
    movss xmm3, [ft_half]
    mov eax, __float32__(95.5)
    movd xmm2, eax
    mov ecx, TNT_POWER
    call explode
    mov eax, [explosion_blocks]
    add LV(0), eax
    lea r8, [entities]
    mov r9d, ENT_MAX
.item:
    test dword [r8 + E_FLAGS], EF_ACTIVE
    jz .skip
    cmp dword [r8 + E_TYPE], ET_ITEM
    jne .skip
    movzx eax, byte [r8 + IT_COUNT]
    add LV(4), eax
.skip:
    add r8, ENT_SIZE
    dec r9d
    jnz .item
    dec r15d
    jnz .round
    xor edx, edx
    cmp dword LV(0), 60
    setae dl
    CHECK "a blast in packed dirt breaks dozens of blocks"
    mov eax, LV(4)
    imul eax, eax, 100
    mov ecx, LV(0)
    imul ecx, ecx, 22
    xor edi, edi
    cmp eax, ecx
    jb .ratio
    mov ecx, LV(0)
    imul ecx, ecx, 38
    cmp eax, ecx
    ja .ratio
    mov edi, 1
.ratio:
    mov edx, edi
    CHECK "between 22 and 38 percent of them drop"
    call entity_clear_all
    mov dword [p_dead], 0
    PROC_END

; a hurt hook for the test pig
ft_pig_hurt:
    add [ft_hurt_hp], edx
    mov eax, 1
    ret

TEST ft_damage, "tnt: damage falls with distance and cover; items survive"
ft_damage:
    PROC_BEGIN 16
    call ft_arena
    BLAST_PLAYER_AT 3.5
    mov eax, [explosion_last_damage]
    mov [ft_dmg], eax
    xor edx, edx
    sub eax, 29
    cmp eax, 3
    setbe dl
    CHECK "3 blocks away in the open takes about 31"
    xorps xmm0, xmm0
    mov edi, 1
    comiss xmm0, [vel_x]
    AND_FLAG b
    comiss xmm0, [vel_y]
    AND_FLAG b
    mov edx, edi
    CHECK "and is thrown away from it"
    call ft_arena
    BLAST_PLAYER_AT 6.5
    mov eax, [explosion_last_damage]
    mov edi, 1
    cmp eax, 1
    AND_FLAG g
    mov eax, [explosion_last_damage]
    cmp eax, [ft_dmg]
    AND_FLAG l
    mov edx, edi
    CHECK "farther away hurts less"
    call ft_arena
    mov ebx, -3
.wall_z:
    RAW 2, UP, ebx, B_STONE
    RAW 2, UP + 1, ebx, B_STONE
    RAW 2, UP + 2, ebx, B_STONE
    RAW 2, UP + 3, ebx, B_STONE
    inc ebx
    cmp ebx, 4
    jle .wall_z
    BLAST_PLAYER_AT 3.5
    xor edx, edx
    cmp dword [explosion_last_damage], 1
    sete dl
    CHECK "behind a wall almost nothing gets through"
    call ft_arena
    BLAST_PLAYER_AT 11.5
    xor edx, edx
    cmp dword [explosion_last_damage], 0
    sete dl
    CHECK "beyond 8 blocks nothing"
    ; an item on one side, a pig on the other
    call ft_arena
    mov dword [p_dead], 0
    mov dword [p_health], 20
    mov dword [itement_pos], __float32__(2.5)
    mov dword [itement_pos + 4], __float32__(91.0)
    mov dword [itement_pos + 8], __float32__(0.5)
    mov ecx, B_DIRT
    mov edx, 1
    xor r8d, r8d
    call itement_spawn
    mov rsi, rax
    mov dword [rsi + E_VX], 0
    mov dword [rsi + E_VY], 0
    mov dword [rsi + E_VZ], 0
    mov rax, [ety_rows_ptr]
    mov rcx, [rax + ET_PIG * ETY_SIZE + ETY_HURT]
    mov [ft_hook], rcx
    lea rcx, [ft_pig_hurt]
    mov [rax + ET_PIG * ETY_SIZE + ETY_HURT], rcx
    mov dword [ft_hurt_hp], 0
    mov ecx, ET_PIG
    call entity_spawn
    mov rbx, rax
    mov rcx, rax
    mov eax, __float32__(-2.5)
    movd xmm1, eax
    mov eax, __float32__(91.0)
    movd xmm2, eax
    movss xmm3, [ft_half]
    call entity_set_pos
    mov ecx, TNT_POWER
    call ft_blast
    mov rax, [ety_rows_ptr]
    mov rcx, [ft_hook]
    mov [rax + ET_PIG * ETY_SIZE + ETY_HURT], rcx
    xorps xmm0, xmm0
    mov edi, 1
    mov eax, [rsi + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    AND_FLAG e
    comiss xmm0, [rsi + E_VX]
    AND_FLAG b
    mov edx, edi
    CHECK "a dropped item survives and flies off"
    xorps xmm0, xmm0
    mov edi, 1
    cmp dword [ft_hurt_hp], 20
    AND_FLAG g
    comiss xmm0, [rbx + E_VX]
    AND_FLAG a
    mov edx, edi
    CHECK "a mob is hurt through its hook and pushed"
    call entity_clear_all
    mov dword [p_dead], 0
    mov dword [p_health], 20
    PROC_END
