; Blockcraft ASM - mob self-tests. Owner: P19 MOBS. A flat arena round the
; origin, driven by game ticks only (the player does not move by itself).
%include "testlib.inc"
%include "entity/entdata.inc"
%include "mobs/mobs.inc"

%define ARENA   14                       ; cells -ARENA .. ARENA
%define FLOOR   90
%define NIGHT   18000
%define NOON    6000

; edx = (condition) after a compare
%macro IS 3                              ; a, b, setcc
    cmp %1, %2
    set%3 dl
    movzx edx, dl
%endmacro

%macro SPAWN 4                           ; type, x, y, z -> rax and rbx
    mov ecx, %1
    mov eax, __float32__(%2)
    movd xmm1, eax
    mov eax, __float32__(%3)
    movd xmm2, eax
    mov eax, __float32__(%4)
    movd xmm3, eax
    call mobs_spawn
    mov rbx, rax
%endmacro

%macro TICKS 1
    mov ecx, %1
    call mt_ticks
%endmacro

%macro FILL 7                            ; x0, y0, z0, x1, y1, z1, block
    [section .rdata]
    align 4
    %%box: dd %1, %2, %3, %4, %5, %6, %7
    __?SECT?__
    lea rcx, [%%box]
    call mt_fill
%endmacro

; call the ETY_HURT of the mob in rbx: hp, source, player's blow
%macro HURT 3
    mov eax, [rbx + E_TYPE]
    ETY_ROW rax, rax
    mov dword [interact_blow], %3
    mov rcx, rbx
    mov edx, %1
    mov r8, %2
    call [rax + ETY_HURT]
    mov dword [interact_blow], 0
%endmacro

; edx = 1 if the float [%1] compares %3 against the literal %2
%macro FCMP 3
    mov eax, __float32__(%2)
    movd xmm1, eax
    movss xmm0, %1
    comiss xmm0, xmm1
    set%3 dl
    movzx edx, dl
%endmacro

section .bss
mt_arrow:   resb ENT_SIZE                ; a made-up arrow

section .text

; run ecx game ticks
mt_ticks:
    PROC_BEGIN
    mov ebx, ecx
.next:
    test ebx, ebx
    jz .done
    call game_tick
    dec ebx
    jmp .next
.done:
    PROC_END

; set the box of cells rcx (x0 y0 z0 x1 y1 z1 id) and relight
mt_fill:
    PROC_BEGIN
    mov rsi, rcx
    mov r12d, [rsi]
.x:
    mov r13d, [rsi + 4]
.y:
    mov r14d, [rsi + 8]
.z:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, [rsi + 24]
    call world_set_raw
    inc r14d
    cmp r14d, [rsi + 20]
    jle .z
    inc r13d
    cmp r13d, [rsi + 16]
    jle .y
    inc r12d
    cmp r12d, [rsi + 12]
    jle .x
    mov ecx, [rsi]
    mov edx, [rsi + 8]
    mov r8d, [rsi + 12]
    inc r8d
    mov r9d, [rsi + 20]
    inc r9d
    call light_relight_area
    PROC_END

; time of day ecx
mt_time:
    sub rsp, 40
    mov eax, ecx
    mov [world_time], rax
    call sky_tick
    add rsp, 40
    ret

; the arena with floor block ecx, at night, the player in the middle
mt_setup:
    PROC_BEGIN 32
    mov ebx, ecx
    mov ecx, 12345
    mov edx, 3
    call t_world
    xor ecx, ecx
    mov edx, 91
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov dword LV(0), -ARENA
    mov dword LV(4), 60
    mov dword LV(8), -ARENA
    mov dword LV(12), ARENA
    mov dword LV(16), WORLD_H - 1
    mov dword LV(20), ARENA
    mov dword LV(24), B_AIR
    lea rcx, LV(0)
    call mt_fill
    mov dword LV(4), FLOOR
    mov dword LV(16), FLOOR
    mov LV(24), ebx
    lea rcx, LV(0)
    call mt_fill
    call entity_clear_all
    call inv_clear
    mov ecx, NIGHT
    call mt_time
    mov dword [mobs_rand_state], 0x12345678
    mov dword [mobs_spawn_always], 0
    mov dword [opt_difficulty], 2
    mov dword [player_x], __float32__(0.5)
    mov dword [player_y], __float32__(91.001)
    mov dword [player_z], __float32__(0.5)
    call mt_heal
    PROC_END

; a fresh, unhurt, standing player
mt_heal:
    sub rsp, 40
    call player_state_reset
    mov dword [p_health], 20
    mov dword [p_dead], 0
    mov dword [p_air], 300
    mov dword [vel_x], 0
    mov dword [vel_y], 0
    mov dword [vel_z], 0
    add rsp, 40
    ret

; leave things as other tests expect them
mt_done:
    sub rsp, 40
    call entity_clear_all
    mov dword [mobs_spawn_always], 0
    mov dword [opt_difficulty], 2
    mov dword [p_health], 20
    mov dword [p_dead], 0
    add rsp, 40
    ret

; eax = living entities of type ecx
mt_count:
    xor eax, eax
    lea r8, [entities]
    mov edx, ENT_MAX
.next:
    mov r9d, [r8 + E_FLAGS]
    and r9d, EF_ACTIVE | EF_DEAD
    cmp r9d, EF_ACTIVE
    jne .skip
    cmp [r8 + E_TYPE], ecx
    jne .skip
    inc eax
.skip:
    add r8, ENT_SIZE
    dec edx
    jnz .next
    ret

; eax = how many of item id ecx lie about
mt_items:
    xor eax, eax
    lea r8, [entities]
    mov edx, ENT_MAX
.next:
    mov r9d, [r8 + E_FLAGS]
    and r9d, EF_ACTIVE | EF_DEAD
    cmp r9d, EF_ACTIVE
    jne .skip
    cmp dword [r8 + E_TYPE], ET_ITEM
    jne .skip
    cmp [r8 + IT_ID], cx
    jne .skip
    movzx r9d, byte [r8 + IT_COUNT]
    add eax, r9d
.skip:
    add r8, ENT_SIZE
    dec edx
    jnz .next
    ret

; xmm0 = flat distance of mob rcx from the player
mt_dist:
    movss xmm0, [rcx + E_X]
    subss xmm0, [player_x]
    mulss xmm0, xmm0
    movss xmm1, [rcx + E_Z]
    subss xmm1, [player_z]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    ret

; tick until the player is hurt, at most ecx ticks; eax = ticks left
mt_until_hurt:
    PROC_BEGIN
    mov ebx, ecx
.next:
    test ebx, ebx
    jz .done
    cmp dword [p_health], 20
    jne .done
    call game_tick
    dec ebx
    jmp .next
.done:
    mov eax, ebx
    PROC_END

; ---------------------------------------------------------------- zombie
TEST test_mob_melee, "mobs: a zombie comes and hits, by difficulty"
test_mob_melee:
    PROC_BEGIN 16
    mov ecx, B_STONE
    call mt_setup
    SPAWN ET_ZOMBIE, 9.5, 91.0, 0.5
    TICKS 12
    IS dword [rbx + E_TARGET], -1, e
    CHECK "a zombie that sees the player goes for them"
    mov ecx, 300
    call mt_until_hurt
    IS dword [p_health], 15, e
    CHECK "its blow takes 5 hp on normal"
    FCMP [vel_x], 0.0, b
    CHECK "and knocks the player away"
    mov rcx, rbx
    call mt_dist
    movss LV(0), xmm0
    FCMP LV(0), 2.0, b
    CHECK "it walked up to them"
    movss xmm0, [rbx + E_YAW]
    call math_sincos
    movss LV(0), xmm0
    FCMP LV(0), -0.9, b
    CHECK "it faces the player"

    mov dword [opt_difficulty], 1
    call mt_heal
    mov dword [rbx + E_COOLDOWN], 0
    mov ecx, 100
    call mt_until_hurt
    IS dword [p_health], 17, e
    CHECK "3 hp on easy"
    mov dword [opt_difficulty], 3
    call mt_heal
    mov dword [rbx + E_COOLDOWN], 0
    mov ecx, 100
    call mt_until_hurt
    IS dword [p_health], 13, e
    CHECK "7 hp on hard"

    mov dword [opt_difficulty], 0
    call mt_heal
    TICKS 3
    mov ecx, ET_ZOMBIE
    call mt_count
    IS eax, 0, e
    CHECK "peaceful removes monsters"
    SPAWN ET_PIG, 5.5, 91.0, 0.5
    TICKS 3
    mov ecx, ET_PIG
    call mt_count
    IS eax, 1, e
    CHECK "and leaves the animals"
    call mt_done
    PROC_END

TEST test_mob_sight, "mobs: sight, walls and the way round them"
test_mob_sight:
    PROC_BEGIN
    mov ecx, B_STONE
    call mt_setup
    FILL 4, 91, -3, 4, 93, 3, B_STONE
    SPAWN ET_ZOMBIE, 8.5, 91.0, 0.5
    TICKS 12
    IS dword [rbx + E_TARGET], 0, e
    CHECK "a wall hides the player"
    HURT 1, 0, 1
    IS dword [rbx + E_TARGET], -1, e
    CHECK "a blow tells it where they are"
    mov dword [p_dead], 0
    mov esi, 400
.walk:
    call game_tick
    mov dword [p_health], 20
    mov rcx, rbx
    call mt_dist
    mov eax, __float32__(2.0)
    movd xmm1, eax
    comiss xmm0, xmm1
    jb .there
    dec esi
    jnz .walk
.there:
    IS esi, 0, g
    CHECK "it finds the way round the wall"

    ; a step of one block is jumped
    call entity_clear_all
    call mt_heal
    FILL 4, 91, -14, 4, 93, 14, B_AIR
    FILL 4, 91, -14, 4, 91, 14, B_STONE
    SPAWN ET_ZOMBIE, 8.5, 91.0, 0.5
    mov ecx, 300
    call mt_until_hurt
    IS eax, 0, g
    CHECK "it jumps a step in the way"

    ; and a spider goes up a wall that nothing else can pass
    call entity_clear_all
    call mt_heal
    FILL 4, 91, -14, 4, 93, 14, B_STONE
    SPAWN ET_SPIDER, 8.5, 91.0, 0.5
    HURT 1, 0, 1
    mov ecx, 300
    call mt_until_hurt
    IS eax, 0, g
    CHECK "a spider climbs the wall"
    call mt_done
    PROC_END

; ---------------------------------------------------------------- spider
TEST test_mob_spider, "mobs: spiders are calm in bright light"
test_mob_spider:
    PROC_BEGIN
    mov ecx, B_STONE
    call mt_setup
    mov ecx, NOON
    call mt_time
    SPAWN ET_SPIDER, 7.5, 91.0, 0.5
    TICKS 60
    IS dword [rbx + E_TARGET], 0, e
    CHECK "by day it leaves the player alone"
    HURT 1, 0, 1
    IS dword [rbx + E_TARGET], -1, e
    CHECK "until it is hit"
    call entity_clear_all
    mov ecx, NIGHT
    call mt_time
    call mt_heal
    SPAWN ET_SPIDER, 7.5, 91.0, 0.5
    TICKS 8
    IS dword [rbx + E_TARGET], -1, e
    CHECK "in the dark it hunts"
    mov ecx, 300
    call mt_until_hurt
    IS dword [p_health], 18, e
    CHECK "and bites for 2"
    call mt_done
    PROC_END

; ---------------------------------------------------------------- creeper
TEST test_mob_creeper, "mobs: the creeper swells and goes off"
test_mob_creeper:
    PROC_BEGIN
    mov ecx, B_STONE
    call mt_setup
    SPAWN ET_CREEPER, 3.0, 91.0, 0.5
    TICKS 12
    IS dword [rbx + MD_FUSE], 0, g
    CHECK "close by, it starts to swell"
    FCMP [rbx + MOB_SWELL], 0.0, a
    CHECK "and the pose shows it"
    mov dword [player_x], __float32__(-11.5)
    TICKS 14
    IS dword [rbx + MD_FUSE], 0, e
    CHECK "it calms down when the player gets away"
    movss xmm0, [rbx + E_X]
    mov eax, __float32__(2.5)
    movd xmm1, eax
    subss xmm0, xmm1
    movss [player_x], xmm0
    mov eax, [rbx + E_Z]
    mov [player_z], eax
    mov esi, 60
.wait:
    call game_tick
    mov ecx, ET_CREEPER
    call mt_count
    test eax, eax
    jz .gone
    dec esi
    jnz .wait
.gone:
    IS esi, 0, g
    CHECK "after a second and a half it is gone"
    IS dword [explosion_blocks], 0, g
    CHECK "and has blown a hole"
    IS dword [p_health], 20, l
    CHECK "and hurt the player"
    mov ecx, I_GUNPOWDER
    call mt_items
    IS eax, 0, e
    CHECK "a creeper that went off leaves no gunpowder"
    call mt_done
    PROC_END

; ---------------------------------------------------------------- skeleton
TEST test_mob_skeleton, "mobs: skeletons shoot arrows"
test_mob_skeleton:
    PROC_BEGIN
    mov ecx, B_STONE
    call mt_setup
    SPAWN ET_SKELETON, 8.5, 91.0, 0.5
    mov esi, 80
.draw:
    call game_tick
    mov ecx, ET_ARROW
    call mt_count
    test eax, eax
    jnz .shot
    dec esi
    jnz .draw
.shot:
    IS esi, 0, g
    CHECK "a skeleton that sees the player shoots"
    FCMP [rbx + MOB_SWING], 1.0, ae
    CHECK "with the bow drawn"
    FCMP [rbx + E_X], 7.0, a
    CHECK "and stays at a distance"
    mov ecx, 400
    call mt_until_hurt
    IS eax, 0, g
    CHECK "its arrows hit"
    call mt_done
    PROC_END

; ---------------------------------------------------------------- sunlight
TEST test_mob_sun, "mobs: the undead burn under the open day sky"
test_mob_sun:
    PROC_BEGIN
    mov ecx, B_STONE
    call mt_setup
    mov ecx, NOON
    call mt_time
    mov dword [p_dead], 1            ; nobody to chase
    SPAWN ET_ZOMBIE, 8.5, 91.0, 0.5
    mov rsi, rbx
    SPAWN ET_SKELETON, -8.5, 91.0, 0.5
    mov rdi, rbx
    SPAWN ET_PIG, 0.5, 91.0, 8.5
    mov r12, rbx
    TICKS 150
    IS dword [rsi + E_FIRE], 0, g
    CHECK "a zombie catches fire"
    IS dword [rdi + E_FIRE], 0, g
    CHECK "a skeleton too"
    IS dword [r12 + E_FIRE], 0, e
    CHECK "a pig does not"
    TICKS 600
    mov ecx, ET_ZOMBIE
    call mt_count
    mov ebx, eax
    mov ecx, ET_SKELETON
    call mt_count
    add eax, ebx
    IS eax, 0, e
    CHECK "and they burn up"

    ; under a roof
    call entity_clear_all
    FILL -14, 95, -14, 14, 95, 14, B_STONE
    SPAWN ET_ZOMBIE, 0.5, 91.0, 0.5
    TICKS 200
    IS dword [rbx + E_FIRE], 0, e
    CHECK "not under a roof"
    call mt_done
    PROC_END

; ---------------------------------------------------------------- hurt
TEST test_mob_hurt, "mobs: blows, knockback, death and what is left"
test_mob_hurt:
    PROC_BEGIN
    mov ecx, B_STONE
    call mt_setup
    SPAWN ET_ZOMBIE, 3.5, 91.0, 0.5
    HURT 4, 0, 1
    IS eax, 1, e
    mov esi, edx
    IS dword [rbx + E_HEALTH], 16, e
    and edx, esi
    CHECK "a blow takes its hp"
    IS dword [rbx + E_HURT], 0, g
    CHECK "the mob flashes"
    FCMP [rbx + E_VX], 0.1, a
    mov esi, edx
    FCMP [rbx + E_VY], 0.1, a
    and edx, esi
    CHECK "it is knocked back and up"
    HURT 4, 0, 1
    IS eax, 0, e
    CHECK "a second blow at once does not count"
    HURT 6, 0, 1
    IS dword [rbx + E_HEALTH], 14, e
    CHECK "a harder one counts the difference"
    mov dword [rbx + E_INVULN], 0
    mov dword [rbx + E_VX], 0
    mov dword [rbx + E_VZ], 0
    HURT 2, 0, 0
    FCMP [rbx + E_VX], 0.0, e
    CHECK "a blast's damage gives no push of its own"
    mov dword [rbx + E_INVULN], 0
    HURT 50, 0, 1
    IS dword [rbx + E_DEATH], 0, g
    CHECK "no hp left: it dies"
    HURT 5, 0, 1
    IS eax, 0, e
    CHECK "the dead are not hit"
    TICKS 17
    mov ecx, ET_ZOMBIE
    call mt_count
    IS eax, 1, e
    CHECK "it takes a second to fall"
    TICKS 4
    mov ecx, ET_ZOMBIE
    call mt_count
    IS eax, 0, e
    CHECK "then it is gone"

    ; thirty of each: always 0 to 2 of the right thing
%macro LOOT 3                            ; type, item, name
    call entity_clear_all
    xor edi, edi                     ; most from one
    xor r12d, r12d                   ; all
    mov esi, 30
%%one:
    SPAWN %1, 6.5, 91.0, 0.5
    HURT 200, 0, 0
    mov ecx, %2
    call mt_items
    add r12d, eax
    cmp eax, edi
    cmova edi, eax
    call entity_clear_all
    dec esi
    jnz %%one
    IS edi, 2, e
    mov esi, edx
    IS r12d, 15, g
    and edx, esi
    CHECK %3
%endmacro
    LOOT ET_ZOMBIE, I_FEATHER, "zombies leave 0 to 2 feathers"
    LOOT ET_SKELETON, I_ARROW, "skeletons leave 0 to 2 arrows"
    LOOT ET_SPIDER, I_STRING, "spiders leave 0 to 2 string"
    LOOT ET_CREEPER, I_GUNPOWDER, "creepers leave 0 to 2 gunpowder"
    LOOT ET_PIG, I_PORK_RAW, "pigs leave 0 to 2 raw porkchops"
    SPAWN ET_SHEEP, 6.5, 91.0, 0.5
    HURT 200, 0, 0
    mov ecx, B_CLOTH_LGRAY
    call mt_items
    mov esi, eax
    mov ecx, ET_ITEM
    call mt_count
    or eax, esi
    IS eax, 0, e
    CHECK "a sheep that dies leaves nothing"
    SPAWN ET_GIANT, 8.5, 91.0, 8.5
    IS dword [rbx + E_HEALTH], 100, e
    CHECK "the giant has 100 hp"
    call mt_done
    PROC_END

TEST test_mob_sheep, "mobs: a punched sheep drops its cloth once"
test_mob_sheep:
    PROC_BEGIN
    mov ecx, B_STONE
    call mt_setup
    SPAWN ET_SHEEP, 6.5, 91.0, 0.5
    ; an arrow is no hand
    lea r12, [mt_arrow]
    mov dword [r12 + AR_OWNER], -1
    mov dword [r12 + E_VX], __float32__(1.0)
    HURT 1, r12, 0
    test dword [rbx + MOB_FLAGS], MAF_SHORN
    setz dl
    movzx edx, dl
    mov esi, edx
    mov ecx, B_CLOTH_LGRAY
    call mt_items
    IS eax, 0, e
    and edx, esi
    CHECK "an arrow does not shear it"
    mov dword [rbx + E_INVULN], 0
    HURT 1, 0, 1
    test dword [rbx + MOB_FLAGS], MAF_SHORN
    setnz dl
    movzx edx, dl
    CHECK "a punch does"
    mov ecx, B_CLOTH_LGRAY
    call mt_items
    mov esi, eax
    IS eax, 1, ge
    mov edi, edx
    IS esi, 3, le
    and edx, edi
    CHECK "1 to 3 light gray cloth"
    IS dword [rbx + E_HEALTH], 8, e
    CHECK "and the punch hurts it"
    mov dword [rbx + E_INVULN], 0
    HURT 1, 0, 1
    mov ecx, B_CLOTH_LGRAY
    call mt_items
    IS eax, esi, e
    CHECK "only once"
    call mt_done
    PROC_END

; ---------------------------------------------------------------- hazards
TEST test_mob_hazards, "mobs: falls, lava, fire and water"
test_mob_hazards:
    PROC_BEGIN
    mov ecx, B_STONE
    call mt_setup
    mov dword [p_dead], 1
    SPAWN ET_PIG, 8.5, 100.0, 0.5
    TICKS 40
    IS dword [rbx + E_HEALTH], 4, e
    CHECK "a fall of 9 blocks takes 6 hp"

    call entity_clear_all
    FILL 4, 91, 4, 6, 91, 6, B_STONE
    FILL 5, 91, 5, 5, 91, 5, B_LAVA
    SPAWN ET_PIG, 5.5, 91.0, 5.5
    TICKS 2
    IS dword [rbx + E_FIRE], 0, g
    mov esi, edx
    IS dword [rbx + E_HEALTH], 10, l
    and edx, esi
    CHECK "lava burns"
    TICKS 80
    mov ecx, ET_PIG
    call mt_count
    IS eax, 0, e
    CHECK "and kills"

    call entity_clear_all
    FILL 4, 91, 4, 6, 92, 6, B_STONE
    FILL 5, 91, 5, 5, 92, 5, B_AIR
    FILL 5, 91, 5, 5, 91, 5, B_FIRE
    SPAWN ET_PIG, 5.5, 91.0, 5.5
    TICKS 2
    IS dword [rbx + E_FIRE], 0, g
    mov esi, edx
    IS dword [rbx + E_HEALTH], 10, l
    and edx, esi
    CHECK "a mob in fire catches it"

    call entity_clear_all
    FILL 4, 91, 4, 6, 94, 6, B_STONE
    FILL 5, 91, 5, 5, 93, 5, B_WATER
    SPAWN ET_PIG, 5.5, 91.0, 5.5
    mov dword [rbx + E_FIRE], 100
    TICKS 5
    IS dword [rbx + E_FIRE], 0, e
    CHECK "water puts the fire out"
    TICKS 300
    IS dword [rbx + E_HEALTH], 10, e
    CHECK "it holds its breath for 15 s"
    TICKS 40
    IS dword [rbx + E_HEALTH], 10, l
    CHECK "then it drowns"
    call mt_done
    PROC_END

; ---------------------------------------------------------------- animals
TEST test_mob_wander, "mobs: animals wander and keep off cliffs and lava"
test_mob_wander:
    PROC_BEGIN 32
    mov ecx, B_GRASS
    call mt_setup
    ; an island: round it a drop of 10 on three sides and lava on the fourth
    FILL -14, 90, -14, 14, 90, 14, B_AIR
    FILL -14, 80, -14, 14, 80, 14, B_STONE
    FILL -4, 90, -4, 4, 90, 4, B_GRASS
    FILL 5, 90, -4, 6, 90, 4, B_LAVA
    SPAWN ET_PIG, 2.5, 91.0, 2.5
    mov LV(0), rbx
    SPAWN ET_PIG, -2.5, 91.0, 2.5
    mov LV(8), rbx
    SPAWN ET_SHEEP, 2.5, 91.0, -2.5
    mov LV(16), rbx
    SPAWN ET_SHEEP, -2.5, 91.0, -2.5
    mov LV(24), rbx
    xor edi, edi                     ; ticks someone was walking
    mov esi, 2000
.run:
    call game_tick
    mov rax, LV(0)
    mov eax, [rax + E_X]
    cmp eax, __float32__(2.5)
    je .still
    inc edi
.still:
    dec esi
    jnz .run
    IS edi, 100, g
    CHECK "a pig walks about"
    mov ebx, 1
    xor esi, esi
.each:
    mov rax, LV(rsi * 8)
    mov ecx, [rax + E_FLAGS]
    and ecx, EF_ACTIVE | EF_DEAD
    cmp ecx, EF_ACTIVE
    jne .lost
    cmp dword [rax + E_FIRE], 0
    jne .lost
    movss xmm0, [rax + E_Y]
    mov ecx, __float32__(90.5)
    movd xmm1, ecx
    comiss xmm0, xmm1
    ja .kept
.lost:
    xor ebx, ebx
.kept:
    inc esi
    cmp esi, 4
    jb .each
    mov edx, ebx
    CHECK "none fell off or walked into the lava"

    call entity_clear_all
    FILL -14, 90, -14, 14, 90, 14, B_STONE
    SPAWN ET_PIG, 5.5, 91.0, 0.5
    mov LV(0), rbx
    SPAWN ET_PIG, 5.5, 91.0, 0.5
    mov LV(8), rbx
    TICKS 10
    mov rax, LV(0)
    mov rcx, LV(8)
    movss xmm0, [rax + E_X]
    subss xmm0, [rcx + E_X]
    mulss xmm0, xmm0
    movss xmm1, [rax + E_Z]
    subss xmm1, [rcx + E_Z]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss LV(16), xmm0
    FCMP LV(16), 0.2, a
    CHECK "two in one place push apart"
    call mt_done
    PROC_END

; ---------------------------------------------------------------- spawning
TEST test_mob_spawn, "mobs: natural spawning by light, distance and cap"
test_mob_spawn:
    PROC_BEGIN
    mov ecx, B_STONE
    call mt_setup
    ; a patch far enough out: stone, one grass block in it
    FILL 28, 91, -3, 36, WORLD_H - 1, 3, B_AIR
    FILL 28, 90, -3, 36, 90, 3, B_STONE
    FILL 34, 90, 0, 34, 90, 0, B_GRASS
%macro SPOT 5                            ; x, z, type, wanted, name
    mov ecx, %1
    mov edx, 91
    mov r8d, %2
    mov r9d, %3
    call mobs_spot_ok
    IS eax, %4, e
    CHECK %5
%endmacro
    SPOT 30, 0, ET_ZOMBIE, 1, "monsters may appear at night"
    SPOT 8, 0, ET_ZOMBIE, 0, "not within 24 blocks of the player"
    SPOT 34, 0, ET_PIG, 0, "no animals in the dark"
    mov ecx, NOON
    call mt_time
    SPOT 30, 0, ET_ZOMBIE, 0, "no monsters in daylight"
    SPOT 34, 0, ET_PIG, 1, "animals appear on lit grass"
    SPOT 30, 0, ET_SHEEP, 0, "and only on grass"
    mov ecx, NIGHT
    call mt_time
    FILL 30, 91, 1, 30, 91, 1, B_TORCH
    SPOT 30, 0, ET_ZOMBIE, 0, "a torch keeps monsters away"

    ; many attempts: the caps hold and everything appears far off
    mov ecx, NIGHT
    call mt_time
    call entity_clear_all
    mov esi, 1500
.hostile:
    xor ecx, ecx
    call mobs_spawn_round
    dec esi
    jnz .hostile
    xor ecx, ecx
    call mobs_count
    IS eax, 16, e
    CHECK "monsters stop at 16 on normal"
    lea r8, [entities]
    mov esi, ENT_MAX
    mov ebx, 1
.far:
    test dword [r8 + E_FLAGS], EF_ACTIVE
    jz .far_next
    movss xmm0, [r8 + E_X]
    subss xmm0, [player_x]
    mulss xmm0, xmm0
    movss xmm1, [r8 + E_Y]
    subss xmm1, [player_y]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, [r8 + E_Z]
    subss xmm1, [player_z]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    mov eax, __float32__(575.0)
    movd xmm1, eax
    comiss xmm0, xmm1
    ja .far_next
    xor ebx, ebx
.far_next:
    add r8, ENT_SIZE
    dec esi
    jnz .far
    mov edx, ebx
    CHECK "all of them at least 24 blocks away"
    call entity_clear_all
    mov dword [opt_difficulty], 0
    xor ecx, ecx
    call mobs_spawn_round
    IS eax, 0, e
    CHECK "none on peaceful"
    mov dword [opt_difficulty], 2
    mov ecx, NOON
    call mt_time
    mov esi, 1500
.passive:
    mov ecx, 1
    call mobs_spawn_round
    dec esi
    jnz .passive
    mov ecx, 1
    call mobs_count
    IS eax, 14, e
    CHECK "animals stop at 14"

    ; the game's own tick: spawns when switched on, drops the far ones
    call entity_clear_all
    mov ecx, NIGHT
    call mt_time
    TICKS 100
    xor ecx, ecx
    call mobs_count
    IS eax, 0, e
    CHECK "no natural spawning in a test world by itself"
    mov dword [mobs_spawn_always], 1
    mov dword [p_dead], 1            ; nobody to hurt while they gather
    TICKS 400
    xor ecx, ecx
    call mobs_count
    IS eax, 0, g
    CHECK "in the game monsters turn up at night"
    call entity_clear_all
    mov dword [opt_difficulty], 0
    SPAWN ET_PIG, 140.5, 91.0, 0.5
    mov rsi, rbx
    SPAWN ET_PIG, 10.5, 91.0, 0.5
    TICKS 2
    test dword [rsi + E_FLAGS], EF_ACTIVE
    setz dl
    movzx edx, dl
    mov edi, edx
    test dword [rbx + E_FLAGS], EF_ACTIVE
    setnz dl
    movzx edx, dl
    and edx, edi
    CHECK "a mob 128 blocks behind vanishes"
    call mt_done
    PROC_END
