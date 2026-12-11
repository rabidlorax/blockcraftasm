; Blockcraft ASM - mobs: the shared tick (death, hazards, movement), damage
; and drops, line of sight, natural spawning and despawning.
; Owner: P19 MOBS. Records: mobs/mobs.inc. Behaviour: hostile.asm, passive.asm.
;
; ETY_TICK and ETY_HURT of ET_ZOMBIE .. ET_GIANT are installed here.
;   mobs_spawn(ecx type, xmm1 x, xmm2 y, xmm3 z) -> rax mob or 0 (feet,
;       relative position)
;   mobs_damage(rcx mob, edx hp) -> eax 1 if it took: hurt flash, sound,
;       death and drops, no knockback (ETY_HURT adds the blow's effects)
;   mobs_drop(rcx mob, edx item id, r8d count): items out of its body
;   mobs_sound(rcx mob, edx S_*)
;   mobs_turn(rcx mob, xmm1 yaw, xmm2 most): turn E_YAW towards yaw
;   mobs_atan2(xmm0 x, xmm1 z) -> xmm0 yaw
;   mobs_can_see(rcx mob) -> eax 1 if nothing solid is between it and the
;       player's eyes
;   mobs_count(ecx 0 hostile / 1 passive) -> eax living mobs of that kind
;   mobs_spawn_round(ecx 0 hostile / 1 passive) -> eax mobs spawned by one
;       attempt (a random place round the player; light, ground, distance
;       and cap rules)
;   mobs_spot_ok(ecx x, edx y, r8d z, r9d type) -> eax 1 if a natural spawn
;       may happen there (absolute block of the feet)
;   mobs_rand(ecx n) -> eax in [0, n): the mobs' own generator
;   mobs_speed: walk speed per type from ET_ZOMBIE, floats, blocks per tick
;   mobs_spawn_always (dd): natural spawning and despawning run only in the
;       real game (there is a window); 1 makes them run without one (tests)
%include "common.inc"
%include "entity/entdata.inc"
%include "mobs/mobs.inc"

global mobs_spawn, mobs_damage, mobs_drop, mobs_sound, mobs_turn, mobs_atan2
global mobs_can_see, mobs_count, mobs_spawn_round, mobs_spot_ok
global mobs_rand, mobs_rand_state, mobs_speed, mobs_spawn_always

; kinds
%define KIND_HOSTILE    0
%define KIND_PASSIVE    1
; per type flags
%define MF_HOSTILE      1
%define MF_UNDEAD       2                ; burns in sunlight
%define MF_CLIMB        4

%define RAND_SEED       0x6B8B4567
%define IDLE_CHANCE     160              ; a voice about every 8 s
%define MOB_AIR         300
%define LAVA_BURN       300
%define FIRE_BURN       160
%define SUN_BURN        300
%define SUN_LIGHT       7                ; burns above this
%define SUN_CHANCE      20               ; one tick in this many catches
%define CONTACT_TICKS   10
%define LAVA_DAMAGE     4
%define FEET_PLAYER     24               ; no natural spawn closer than this
%define DESPAWN_FAR     128
%define IDLE_FAR        32
%define IDLE_AGE        600
%define IDLE_VANISH     800              ; 1 in this many per tick
%define SPAWN_REACH     80               ; farthest natural spawn
%define HOSTILE_EVERY   10               ; ticks between tries for a monster
%define CAP_PASSIVE     14
%define HOSTILE_DARK    7                ; hostile at this light or less
%define PASSIVE_LIGHT   9                ; passive at this light or more

INIT mobs_init
RESET mobs_reset
TICK mobs_tick_world

section .rdata align=4
; per type, ET_ZOMBIE .. ET_GIANT
mobs_speed:   dd 0.115, 0.13, 0.17, 0.125, 0.085, 0.085, 0.18
mt_drop:      dw I_FEATHER, I_ARROW, I_STRING, I_GUNPOWDER, I_PORK_RAW, 0, 0
mt_flags:     db MF_HOSTILE | MF_UNDEAD, MF_HOSTILE | MF_UNDEAD
              db MF_HOSTILE | MF_CLIMB, MF_HOSTILE, 0, 0, MF_HOSTILE
mt_hurt:      db S_MOB_HURT, S_MOB_HURT, S_MOB_HURT, S_MOB_HURT
              db S_PIG_HURT, S_SHEEP_HURT, S_MOB_HURT
mt_idle:      db S_ZOMBIE_IDLE, 0xFF, 0xFF, 0xFF, S_PIG_IDLE, S_SHEEP_IDLE, 0xFF
align 4
cap_hostile:  dd 0, 10, 16, 20           ; by difficulty
f_zero:       dd 0.0
f_01:         dd 0.1
f_03:         dd 0.3
f_04:         dd 0.4
f_05:         dd 0.5
f_06:         dd 0.6
f_08:         dd 0.8
f_085:        dd 0.85
f_neg1:       dd -1.0
f_1:          dd 1.0
f_4:          dd 4.0
f_eye:        dd 1.62
f_player_h:   dd 1.8
f_player_hw:  dd 0.3
f_tiny:       dd 0.0001
f_milli:      dd 0.001
f_pi:         dd 3.14159265
f_2pi:        dd 6.2831853
f_inv_2pi:    dd 0.15915494
f_knock:      dd 0.4
f_quarters:   dd 0.63661977              ; quarter turns in a radian
f_quarter:    dd 1.57079633
f_gravity:    dd 0.08
f_vdrag:      dd 0.98
f_ground:     dd 0.546
f_air:        dd 0.91
f_water:      dd 0.8
f_lava:       dd 0.5
f_sink:       dd 0.02
f_swim:       dd 0.04
f_jump:       dd 0.42
f_climb:      dd 0.2
f_climb_out:  dd 0.3
f_air_push:   dd 0.02
f_safe_fall:  dd 3.001
f_crowd:      dd 0.03
f_shove:      dd 0.04
f_void:       dd -64.0
f_far2:       dd 16384.0                 ; DESPAWN_FAR squared
f_idle2:      dd 1024.0                  ; IDLE_FAR squared
f_spawn2:     dd 576.0                   ; FEET_PLAYER squared

section .data
align 4
mobs_rand_state:   dd RAND_SEED
mobs_spawn_always: dd 0

section .text

; ---------------------------------------------------------------- setup
mobs_init:
    PROC_BEGIN
    mov rax, [ety_rows_ptr]
    lea rcx, [mob_tick]
    lea rdx, [mob_hurt]
    mov esi, ET_ZOMBIE
.type:
    imul edi, esi, ETY_SIZE
    mov [rax + rdi + ETY_TICK], rcx
    mov [rax + rdi + ETY_HURT], rdx
    inc esi
    cmp esi, ET_GIANT
    jbe .type
    PROC_END

; a world was made or opened: the mobs themselves went with the entities, only
; the generator is left
mobs_reset:
    mov dword [mobs_rand_state], RAND_SEED
    ret

; ---------------------------------------------------------------- small help
; eax = next value of the mobs' generator, in [0, ecx). leaf: eax edx
mobs_rand:
    mov eax, [mobs_rand_state]
    mov edx, eax
    shl edx, 13
    xor eax, edx
    mov edx, eax
    shr edx, 17
    xor eax, edx
    mov edx, eax
    shl edx, 5
    xor eax, edx
    mov [mobs_rand_state], eax
    test ecx, ecx
    jz .zero
    xor edx, edx
    div ecx
    mov eax, edx
    ret
.zero:
    xor eax, eax
    ret

; xmm0 = atan2(xmm0, xmm1): the yaw that looks along (x, z). leaf
mobs_atan2:
    sub rsp, 24
    movss [rsp], xmm0
    movss [rsp + 4], xmm1
    fld dword [rsp]
    fld dword [rsp + 4]
    fpatan
    fstp dword [rsp]
    movss xmm0, [rsp]
    add rsp, 24
    ret

; turn mob rcx towards yaw xmm1 by at most xmm2. leaf: xmm0..xmm3
mobs_turn:
    subss xmm1, [rcx + E_YAW]
    movss xmm0, xmm1
    mulss xmm0, [f_inv_2pi]
    roundss xmm0, xmm0, 0
    mulss xmm0, [f_2pi]
    subss xmm1, xmm0                 ; -pi .. pi
    minss xmm1, xmm2
    xorps xmm3, xmm3
    subss xmm3, xmm2
    maxss xmm1, xmm3
    addss xmm1, [rcx + E_YAW]
    movss [rcx + E_YAW], xmm1
    ret

; ecx, edx, r8d = the block of the point xmm0 above the feet of mob rbx.
; leaf: ecx edx r8d xmm0
mob_cell:
    addss xmm0, [rbx + E_Y]
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    movss xmm0, [rbx + E_X]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, [rbx + E_Z]
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    ret

mobs_sound:
    sub rsp, 40
    mov r8, rcx
    mov ecx, edx
    movss xmm1, [r8 + E_X]
    movss xmm2, [r8 + E_H]
    mulss xmm2, [f_08]
    addss xmm2, [r8 + E_Y]
    movss xmm3, [r8 + E_Z]
    call sound_play
    add rsp, 40
    ret

mobs_drop:
    PROC_BEGIN
    mov rbx, rcx
    mov esi, edx
    mov edi, r8d
.next:
    test edi, edi
    jle .done
    mov eax, [rbx + E_X]
    mov [itement_pos], eax
    movss xmm0, [rbx + E_H]
    mulss xmm0, [f_05]
    addss xmm0, [rbx + E_Y]
    movss [itement_pos + 4], xmm0
    mov eax, [rbx + E_Z]
    mov [itement_pos + 8], eax
    mov ecx, esi
    mov edx, 1
    xor r8d, r8d
    call itement_spawn
    dec edi
    jmp .next
.done:
    PROC_END

; what a mob leaves behind: 0 to 2 of its thing
mob_loot:
    PROC_BEGIN
    mov rbx, rcx
    mov eax, [rbx + E_TYPE]
    sub eax, ET_ZOMBIE
    lea rcx, [mt_drop]
    movzx esi, word [rcx + rax * 2]
    test esi, esi
    jz .done
    mov ecx, 3
    call mobs_rand
    mov r8d, eax
    mov rcx, rbx
    mov edx, esi
    call mobs_drop
.done:
    PROC_END

mobs_spawn:
    PROC_BEGIN 16
    mov esi, ecx
    movss LV(0), xmm1
    movss LV(4), xmm2
    movss LV(8), xmm3
    call entity_spawn
    test rax, rax
    jz .done
    mov rbx, rax
    mov rcx, rbx
    movss xmm1, LV(0)
    movss xmm2, LV(4)
    movss xmm3, LV(8)
    call entity_set_pos
    mov ecx, 6283
    call mobs_rand
    cvtsi2ss xmm0, eax
    mulss xmm0, [f_milli]
    movss [rbx + E_YAW], xmm0
    mov ecx, 2                       ; which way it walks round things
    call mobs_rand
    mov [rbx + MD_SIDE], eax
    mov rax, rbx
.done:
    PROC_END

; ---------------------------------------------------------------- damage
mobs_damage:
    PROC_BEGIN
    mov rbx, rcx
    mov esi, edx
    test esi, esi
    jle .no
    test dword [rbx + E_FLAGS], EF_DEAD
    jnz .no
    cmp dword [rbx + E_DEATH], 0
    jne .no
    cmp dword [rbx + E_INVULN], MOB_INVULN / 2
    jle .fresh
    mov eax, esi                     ; only the excess of a harder hit counts
    sub eax, [rbx + MD_LASTHURT]
    jle .no
    mov [rbx + MD_LASTHURT], esi
    mov esi, eax
    jmp .apply
.fresh:
    mov [rbx + MD_LASTHURT], esi
    mov dword [rbx + E_INVULN], MOB_INVULN
    mov dword [rbx + E_HURT], MOB_HURT_TICKS
    mov eax, [rbx + E_TYPE]
    lea rcx, [mt_hurt]
    movzx edx, byte [rcx + rax - ET_ZOMBIE]
    mov rcx, rbx
    call mobs_sound
.apply:
    sub [rbx + E_HEALTH], esi
    cmp dword [rbx + E_HEALTH], 0
    jg .yes
    mov dword [rbx + E_HEALTH], 0
    mov dword [rbx + E_DEATH], 1
    mov rcx, rbx
    call mob_loot
.yes:
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; thrown by a blow coming along (xmm1, xmm2): half the old speed, 0.4 away
; and up. leaf: xmm0..xmm3
mob_knock:
    movaps xmm0, xmm1
    mulss xmm0, xmm0
    movaps xmm3, xmm2
    mulss xmm3, xmm3
    addss xmm0, xmm3
    sqrtss xmm0, xmm0
    comiss xmm0, [f_tiny]
    jbe .hop
    movss xmm3, [f_knock]
    divss xmm3, xmm0
    mulss xmm1, xmm3
    mulss xmm2, xmm3
    movss xmm0, [rcx + E_VX]
    mulss xmm0, [f_05]
    addss xmm0, xmm1
    movss [rcx + E_VX], xmm0
    movss xmm0, [rcx + E_VZ]
    mulss xmm0, [f_05]
    addss xmm0, xmm2
    movss [rcx + E_VZ], xmm0
.hop:
    movss xmm0, [rcx + E_VY]
    mulss xmm0, [f_05]
    addss xmm0, [f_knock]
    minss xmm0, [f_knock]
    movss [rcx + E_VY], xmm0
    and dword [rcx + E_FLAGS], ~EF_GROUND
    ret

; ETY_HURT(rcx mob, edx hp, r8 arrow or 0). With r8 0 it is the player's blow
; while interact_blow is set, else a blast (which pushes by itself).
; eax = 1 if it counted
mob_hurt:
    PROC_BEGIN
    mov rbx, rcx
    mov esi, edx
    mov r12, r8
    xor r13d, r13d                   ; 0 blast, 1 the player's hand, 2 arrow
    xor edi, edi                     ; cloth came off
    test r12, r12
    jnz .arrow
    cmp dword [interact_blow], 0
    je .kind
    mov r13d, 1
    jmp .kind
.arrow:
    mov r13d, 2
.kind:
    cmp dword [rbx + E_DEATH], 0
    jne .no
    cmp r13d, 1
    jne .damage
    cmp dword [rbx + E_TYPE], ET_SHEEP
    jne .damage
    mov rcx, rbx
    call mobs_shear
    mov edi, eax
.damage:
    mov rcx, rbx
    mov edx, esi
    call mobs_damage
    test eax, eax
    jz .not_taken
    test r13d, r13d
    jz .yes
    cmp r13d, 1
    je .hand
    ; an arrow: pushed the way it flew; the player's makes it angry
    cmp dword [r12 + AR_OWNER], -1
    jne .along
    call .angry
.along:
    movss xmm1, [r12 + E_VX]
    movss xmm2, [r12 + E_VZ]
    jmp .push
.hand:
    call .angry
    movss xmm1, [rbx + E_X]
    subss xmm1, [player_x]
    movss xmm2, [rbx + E_Z]
    subss xmm2, [player_z]
.push:
    mov rcx, rbx
    call mob_knock
.yes:
    mov eax, 1
    jmp .done
.not_taken:
    mov eax, edi
    jmp .done
.no:
    xor eax, eax
    jmp .done

; (inside the procedure's frame) the mob now hunts the player
.angry:
    mov eax, [rbx + E_TYPE]
    lea rcx, [mt_flags]
    test byte [rcx + rax - ET_ZOMBIE], MF_HOSTILE
    jz .calm
    or dword [rbx + MD_FLAGS], MDF_ANGRY
    mov dword [rbx + E_TARGET], -1
    mov dword [rbx + MD_UNSEEN], 0
.calm:
    ret
.done:
    PROC_END

; ---------------------------------------------------------------- hazards
; water, lava, fire, walls round the head, drowning, burning, sunlight
mob_hazards:
    PROC_BEGIN 16                    ; the three heights looked at
    mov rbx, rcx
    and dword [rbx + E_FLAGS], ~(EF_WATER | EF_LAVA)
    mov dword LV(0), __float32__(0.1)
    movss xmm0, [rbx + E_H]
    mulss xmm0, [f_05]
    movss LV(4), xmm0
    movss xmm0, [rbx + E_H]
    mulss xmm0, [f_085]
    movss LV(8), xmm0
    xor esi, esi                     ; 1 water, 2 lava, 4 fire
    xor edi, edi                     ; block at the head (the last one)
    xor r12d, r12d
.sample:
    movss xmm0, LV(r12 * 4)
    call mob_cell
    call get_block
    mov edi, eax
    lea r9, [blk_flags]
    mov r9d, [r9 + rax * 4]
    test r9d, BF_WATER
    jz .not_water
    or esi, 1
.not_water:
    test r9d, BF_LAVA
    jz .not_lava
    or esi, 2
.not_lava:
    cmp eax, B_FIRE
    jne .not_fire
    or esi, 4
.not_fire:
    inc r12d
    cmp r12d, 3
    jb .sample

    test esi, 1
    jz .dry
    or dword [rbx + E_FLAGS], EF_WATER
    mov dword [rbx + E_FIRE], 0
    mov dword [rbx + E_FALL], 0
.dry:
    test esi, 2
    jz .no_lava
    or dword [rbx + E_FLAGS], EF_LAVA
    mov dword [rbx + E_FALL], 0
    cmp dword [rbx + E_FIRE], LAVA_BURN
    jge .lava_hot
    mov dword [rbx + E_FIRE], LAVA_BURN
.lava_hot:
    mov edx, LAVA_DAMAGE
    call .bite
.no_lava:
    test esi, 4
    jz .no_fire
    cmp dword [rbx + E_FIRE], FIRE_BURN
    jge .fire_hot
    mov dword [rbx + E_FIRE], FIRE_BURN
.fire_hot:
    mov edx, 1
    call .bite
.no_fire:
    lea rcx, [blk_flags]
    test dword [rcx + rdi * 4], BF_OPAQUE
    jz .free
    mov edx, 1
    call .bite
.free:
    cmp dword [rbx + MD_CONTACT], 0
    jle .air
    dec dword [rbx + MD_CONTACT]
.air:
    lea rcx, [blk_flags]
    test dword [rcx + rdi * 4], BF_WATER
    jz .breathe
    dec dword [rbx + E_AIR]
    cmp dword [rbx + E_AIR], -20
    jg .burn
    mov dword [rbx + E_AIR], 0
    mov rcx, rbx
    mov edx, 2
    call mobs_damage
    jmp .burn
.breathe:
    mov dword [rbx + E_AIR], MOB_AIR
.burn:
    cmp dword [rbx + E_FIRE], 0
    jle .cool
    dec dword [rbx + E_FIRE]
    inc dword [rbx + MD_BURN]
    cmp dword [rbx + MD_BURN], TICKS_PER_SEC
    jl .sun
    mov dword [rbx + MD_BURN], 0
    mov rcx, rbx
    mov edx, 1
    call mobs_damage
    jmp .sun
.cool:
    mov dword [rbx + MD_BURN], 0
.sun:
    ; the undead catch fire under an open day sky
    mov eax, [rbx + E_TYPE]
    lea rcx, [mt_flags]
    test byte [rcx + rax - ET_ZOMBIE], MF_UNDEAD
    jz .done
    test esi, 1
    jnz .done
    movss xmm0, LV(8)
    call mob_cell
    call get_light
    shr eax, 4
    sub eax, [sky_darken]
    cmp eax, SUN_LIGHT
    jle .done
    call world_hmap_get              ; ecx, edx, r8d are kept
    cmp edx, eax
    jl .done
    mov ecx, SUN_CHANCE
    call mobs_rand
    test eax, eax
    jnz .done
    mov dword [rbx + E_FIRE], SUN_BURN
    jmp .done

; (inside the frame) contact damage edx, at most every CONTACT_TICKS
.bite:
    cmp dword [rbx + MD_CONTACT], 0
    jg .bitten
    mov dword [rbx + MD_CONTACT], CONTACT_TICKS
    sub rsp, 40
    mov rcx, rbx
    call mobs_damage
    add rsp, 40
.bitten:
    ret
.done:
    PROC_END

; ---------------------------------------------------------------- movement
; what lies one step from mob rcx towards yaw xmm1:
; eax = 0 go on (flat, a step up, a drop of 3 or less), 1 lava, fire or a
; deeper drop, 2 a wall too high to jump
mob_ahead:
    PROC_BEGIN
    mov rbx, rcx
    movss xmm0, xmm1
    call math_sincos
    movss xmm2, [rbx + E_HW]
    addss xmm2, [f_04]
    mulss xmm0, xmm2
    addss xmm0, [rbx + E_X]
    mulss xmm1, xmm2
    addss xmm1, [rbx + E_Z]
    roundss xmm0, xmm0, 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    roundss xmm1, xmm1, 1
    cvttss2si r14d, xmm1
    add r14d, [world_origin_z]
    movss xmm0, [rbx + E_Y]
    addss xmm0, [f_01]
    roundss xmm0, xmm0, 1
    cvttss2si r13d, xmm0
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    cmp eax, B_FIRE
    je .danger
    lea r9, [blk_flags]
    test dword [r9 + rax * 4], BF_LAVA
    jnz .danger
    call phys_solid_at
    test eax, eax
    jz .open
    inc edx                          ; a step: is there room on top of it?
    call phys_solid_at
    test eax, eax
    jnz .wall
    movss xmm1, [rbx + E_H]
    comiss xmm1, [f_1]
    jbe .clear
    inc edx
    call phys_solid_at
    test eax, eax
    jnz .wall
    jmp .clear
.open:
    movss xmm1, [rbx + E_H]
    comiss xmm1, [f_1]
    jbe .down
    inc edx
    call phys_solid_at
    test eax, eax
    jnz .wall
.down:
    mov esi, 4                       ; floors up to 3 blocks below are fine
    mov edx, r13d
.drop:
    dec edx
    call get_block
    cmp eax, B_FIRE
    je .danger
    lea r9, [blk_flags]
    mov r9d, [r9 + rax * 4]
    test r9d, BF_LAVA
    jnz .danger
    test r9d, BF_WATER
    jnz .clear
    call phys_solid_at
    test eax, eax
    jnz .clear
    dec esi
    jnz .drop
    mov eax, 3                       ; nothing but a long way down
    jmp .done
.danger:
    mov eax, 1
    jmp .done
.wall:
    mov eax, 2
    jmp .done
.clear:
    xor eax, eax
.done:
    PROC_END

; walk as the behaviour asked (MD_SPEED, MD_HEADING), fall, swim, collide
mob_move:
    PROC_BEGIN 32                    ; 0 sin, 4 cos, 8 speed, 12 old y, 16 yaw
    mov rbx, rcx
    mov eax, [rbx + E_TYPE]
    lea rcx, [mt_flags]
    movzx r13d, byte [rcx + rax - ET_ZOMBIE]
    mov eax, [rbx + MD_HEADING]
    mov LV(16), eax
    mov eax, [rbx + MD_SPEED]
    mov LV(8), eax
    movss xmm0, LV(8)
    comiss xmm0, [f_zero]
    jbe .steered
    ; walls, cliffs and lava: walk round them
    cmp dword [rbx + MD_DETOUR], 0
    jle .straight
    dec dword [rbx + MD_DETOUR]
    mov eax, [rbx + MD_DETDIR]
    mov LV(16), eax
.straight:
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .steered
    call .look
    jz .steered
    cmp dword [rbx + MD_DETOUR], 0
    jg .other_side
    mov ecx, 20
    call mobs_rand
    add eax, 15
    mov [rbx + MD_DETOUR], eax
    jmp .try                         ; the same way round as last time
.other_side:
    xor dword [rbx + MD_SIDE], 1
.try:
    call .offset
    call .look
    jz .steered
    xor dword [rbx + MD_SIDE], 1
    call .offset
    call .look
    jz .steered
    mov dword LV(8), 0               ; nowhere to go: stand
.steered:
    ; push along the heading until the wanted speed is reached that way
    movss xmm0, LV(8)
    comiss xmm0, [f_zero]
    jbe .pushed
    movss xmm0, LV(16)
    call math_sincos
    movss xmm2, [rbx + E_VX]
    mulss xmm2, xmm0
    movss xmm3, [rbx + E_VZ]
    mulss xmm3, xmm1
    addss xmm2, xmm3                 ; speed along the heading
    movss xmm4, LV(8)
    movss xmm5, [f_air_push]
    test dword [rbx + E_FLAGS], EF_WATER | EF_LAVA
    jz .land
    mulss xmm4, [f_05]
    jmp .accel
.land:
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .accel
    movss xmm5, xmm4
    mulss xmm5, [f_06]
.accel:
    subss xmm4, xmm2
    maxss xmm4, [f_zero]
    minss xmm4, xmm5
    mulss xmm0, xmm4
    addss xmm0, [rbx + E_VX]
    movss [rbx + E_VX], xmm0
    mulss xmm1, xmm4
    addss xmm1, [rbx + E_VZ]
    movss [rbx + E_VZ], xmm1
.pushed:
    test r13d, MF_CLIMB              ; spiders go up what they run into
    jz .no_climb
    test dword [rbx + E_FLAGS], EF_COLLIDED
    jz .no_climb
    movss xmm0, LV(8)
    comiss xmm0, [f_zero]
    jbe .no_climb
    movss xmm0, [rbx + E_VY]
    maxss xmm0, [f_climb]
    movss [rbx + E_VY], xmm0
    mov dword [rbx + E_FALL], 0
.no_climb:
    test dword [rbx + E_FLAGS], EF_WATER | EF_LAVA
    jz .no_swim
    movss xmm0, [rbx + E_VY]         ; keeps its head up
    addss xmm0, [f_swim]
    movss [rbx + E_VY], xmm0
.no_swim:
    mov eax, [rbx + E_Y]
    mov LV(12), eax
    mov rcx, rbx
    movss xmm1, [rbx + E_VX]
    movss xmm2, [rbx + E_VY]
    movss xmm3, [rbx + E_VZ]
    call entity_move

    ; falling
    movss xmm0, LV(12)
    subss xmm0, [rbx + E_Y]
    comiss xmm0, [f_zero]
    jbe .not_down
    addss xmm0, [rbx + E_FALL]
    movss [rbx + E_FALL], xmm0
.not_down:
    test dword [rbx + E_FLAGS], EF_WATER
    jz .no_splash
    mov dword [rbx + E_FALL], 0
.no_splash:
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .drag
    movss xmm0, [rbx + E_FALL]
    mov dword [rbx + E_FALL], 0
    subss xmm0, [f_safe_fall]
    comiss xmm0, [f_zero]
    jbe .drag
    roundss xmm0, xmm0, 2            ; 1 hp per block beyond three
    cvttss2si edx, xmm0
    mov rcx, rbx
    call mobs_damage
.drag:
    movss xmm0, [rbx + E_VX]
    movss xmm1, [rbx + E_VY]
    movss xmm2, [rbx + E_VZ]
    test dword [rbx + E_FLAGS], EF_WATER | EF_LAVA
    jz .dry
    movss xmm3, [f_water]
    test dword [rbx + E_FLAGS], EF_WATER
    jnz .wet
    movss xmm3, [f_lava]
.wet:
    mulss xmm0, xmm3
    mulss xmm1, xmm3
    mulss xmm2, xmm3
    subss xmm1, [f_sink]
    jmp .store
.dry:
    test dword [rbx + E_FLAGS], EF_NOGRAV
    jnz .floats
    subss xmm1, [f_gravity]
.floats:
    mulss xmm1, [f_vdrag]
    movss xmm3, [f_air]
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .friction
    movss xmm3, [f_ground]
.friction:
    mulss xmm0, xmm3
    mulss xmm2, xmm3
.store:
    movss [rbx + E_VX], xmm0
    movss [rbx + E_VY], xmm1
    movss [rbx + E_VZ], xmm2
    ; jump onto what is in the way; out of a liquid, climb
    test dword [rbx + E_FLAGS], EF_COLLIDED
    jz .done
    movss xmm0, LV(8)
    comiss xmm0, [f_zero]
    jbe .done
    mov eax, [f_climb_out]
    test dword [rbx + E_FLAGS], EF_WATER | EF_LAVA
    jnz .hop
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .done
    cmp dword [rbx + MD_DETOUR], 0   ; walking round a wall: slide along it
    jg .done
    mov eax, [f_jump]
.hop:
    mov [rbx + E_VY], eax
    jmp .done

; (inside the frame) LV(16) = along the obstacle: a quarter turn to the
; chosen side of the axis nearest the wanted heading (walls are square)
.offset:
    movss xmm0, [rbx + MD_HEADING]
    mulss xmm0, [f_quarters]
    roundss xmm0, xmm0, 0
    movss xmm1, [f_1]
    cmp dword [rbx + MD_SIDE], 0
    je .plus
    movss xmm1, [f_neg1]
.plus:
    addss xmm0, xmm1
    mulss xmm0, [f_quarter]
    movss [rbx + MD_DETDIR], xmm0
    movss [rsp + 8 + ARGS_AREA + 16], xmm0
    ret

; (inside the frame) ZF = 1 if the way along LV(16) is fine
.look:
    sub rsp, 40
    mov rcx, rbx
    movss xmm1, [rsp + 48 + ARGS_AREA + 16]
    call mob_ahead
    add rsp, 40
    test r13d, MF_CLIMB
    jz .judge
    cmp eax, 2
    jne .judge
    xor eax, eax                     ; a wall is a way up
.judge:
    cmp eax, 3                       ; one that means to get down takes the drop
    jne .judged
    test dword [rbx + MD_FLAGS], MDF_DROP
    jz .judged
    xor eax, eax
.judged:
    test eax, eax
    ret
.done:
    PROC_END

; keep mobs from standing in one another or in the player
mob_crowd:
    PROC_BEGIN
    mov rbx, rcx
    lea rsi, [entities]
    mov edi, ENT_MAX
.other:
    cmp rsi, rbx
    je .next
    mov eax, [rsi + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .next
    mov eax, [rsi + E_TYPE]
    sub eax, ET_ZOMBIE
    cmp eax, ET_GIANT - ET_ZOMBIE
    ja .next
    cmp dword [rsi + E_DEATH], 0
    jne .next
    movss xmm0, [rbx + E_X]
    subss xmm0, [rsi + E_X]
    movss xmm1, [rbx + E_Z]
    subss xmm1, [rsi + E_Z]
    movss xmm2, [rbx + E_HW]
    addss xmm2, [rsi + E_HW]
    movss xmm3, [rsi + E_Y]
    movss xmm4, [rsi + E_H]
    movss xmm5, [f_crowd]
    call .apart
.next:
    add rsi, ENT_SIZE
    dec edi
    jnz .other
    cmp dword [p_dead], 0
    jne .done
    movss xmm0, [rbx + E_X]
    subss xmm0, [player_x]
    movss xmm1, [rbx + E_Z]
    subss xmm1, [player_z]
    movss xmm2, [rbx + E_HW]
    addss xmm2, [f_player_hw]
    movss xmm3, [player_y]
    movss xmm4, [f_player_h]
    movss xmm5, [f_shove]
    call .apart
    jmp .done

; (leaf) offset (xmm0, xmm1) from the other box, reach xmm2, its bottom xmm3
; and height xmm4, strength xmm5: push mob rbx away if the boxes overlap
.apart:
    movd edx, xmm2                   ; positive floats compare as integers
    movd eax, xmm0
    and eax, 0x7FFFFFFF
    cmp eax, edx
    jae .clear
    movd eax, xmm1
    and eax, 0x7FFFFFFF
    cmp eax, edx
    jae .clear
    addss xmm4, xmm3                 ; the other's top
    movss xmm2, [rbx + E_Y]
    comiss xmm2, xmm4
    jae .clear
    addss xmm2, [rbx + E_H]
    comiss xmm2, xmm3
    jbe .clear
    movss xmm2, xmm0
    mulss xmm2, xmm2
    movss xmm3, xmm1
    mulss xmm3, xmm3
    addss xmm2, xmm3
    sqrtss xmm2, xmm2
    comiss xmm2, [f_tiny]
    ja .away
    movss xmm0, [f_1]                ; exactly on top: the two go apart
    cmp rbx, rsi
    ja .side
    movss xmm0, [f_neg1]
.side:
    xorps xmm1, xmm1
    movss xmm2, [f_1]
.away:
    divss xmm5, xmm2
    mulss xmm0, xmm5
    mulss xmm1, xmm5
    addss xmm0, [rbx + E_VX]
    movss [rbx + E_VX], xmm0
    addss xmm1, [rbx + E_VZ]
    movss [rbx + E_VZ], xmm1
.clear:
    ret
.done:
    PROC_END

; ---------------------------------------------------------------- the tick
mob_tick:
    PROC_BEGIN
    mov rbx, rcx
    mov eax, [rbx + E_TYPE]
    sub eax, ET_ZOMBIE
    mov r12d, eax
    lea rcx, [mt_flags]
    movzx r13d, byte [rcx + rax]
    xorps xmm0, xmm0
    call mob_cell
    call world_is_loaded
    test eax, eax
    jz .done                         ; frozen until its chunk is there
    movss xmm0, [rbx + E_Y]
    comiss xmm0, [f_void]
    jb .remove
    test r13d, MF_HOSTILE
    jz .timers
    cmp dword [opt_difficulty], 0
    je .remove                       ; peaceful
.timers:
%macro COUNT_DOWN 1
    cmp dword [rbx + %1], 0
    jle %%zero
    dec dword [rbx + %1]
%%zero:
%endmacro
    COUNT_DOWN E_HURT
    COUNT_DOWN E_INVULN
    COUNT_DOWN E_COOLDOWN
    mov dword [rbx + MD_SPEED], 0
    cmp dword [rbx + E_DEATH], 0
    je .alive
    inc dword [rbx + E_DEATH]
    cmp dword [rbx + E_DEATH], MOB_DEATH_TICKS
    jge .remove
    mov dword [rbx + MOB_SWING], 0
    mov dword [rbx + MOB_SWELL], 0
    jmp .move
.alive:
    mov rcx, rbx
    call mob_hazards
    cmp dword [rbx + E_DEATH], 0
    jne .move
    mov rcx, rbx
    test r13d, MF_HOSTILE
    jz .passive
    call mobs_hostile_think
    jmp .thought
.passive:
    call mobs_wander
.thought:
    test dword [rbx + E_FLAGS], EF_DEAD
    jnz .done                        ; it went off
    lea rcx, [mt_idle]
    movzx esi, byte [rcx + r12]
    cmp esi, 0xFF
    je .move
    mov ecx, IDLE_CHANCE
    call mobs_rand
    test eax, eax
    jnz .move
    mov rcx, rbx
    mov edx, esi
    call mobs_sound
.move:
    mov rcx, rbx
    call mob_move
    cmp dword [rbx + E_DEATH], 0
    jne .done
    mov rcx, rbx
    call mob_crowd
    jmp .done
.remove:
    mov rcx, rbx
    call entity_remove
.done:
    PROC_END

; ---------------------------------------------------------------- sight
mobs_can_see:
    PROC_BEGIN 32                    ; 0 point, 12 step
    mov rbx, rcx
    movss xmm0, [rbx + E_X]
    movss LV(0), xmm0
    movss xmm1, [rbx + E_H]
    mulss xmm1, [f_085]
    addss xmm1, [rbx + E_Y]
    movss LV(4), xmm1
    movss xmm2, [rbx + E_Z]
    movss LV(8), xmm2
    movss xmm3, [player_x]
    subss xmm3, xmm0
    movss xmm4, [player_y]
    addss xmm4, [f_eye]
    subss xmm4, xmm1
    movss xmm5, [player_z]
    subss xmm5, xmm2
    movss xmm0, xmm3
    mulss xmm0, xmm0
    movss xmm1, xmm4
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, xmm5
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    mulss xmm0, [f_4]                ; a sample every quarter block
    cvttss2si esi, xmm0
    inc esi
    cvtsi2ss xmm0, esi
    divss xmm3, xmm0
    divss xmm4, xmm0
    divss xmm5, xmm0
    movss LV(12), xmm3
    movss LV(16), xmm4
    movss LV(20), xmm5
    dec esi
.sample:
    test esi, esi
    jle .clear
%assign k 0
%rep 3
    movss xmm0, LV(k)
    addss xmm0, LV(12 + k)
    movss LV(k), xmm0
%assign k k + 4
%endrep
    movss xmm0, LV(0)
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, LV(4)
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    movss xmm0, LV(8)
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_SOLID
    jnz .blocked
    dec esi
    jmp .sample
.blocked:
    xor eax, eax
    jmp .done
.clear:
    mov eax, 1
.done:
    PROC_END

; ---------------------------------------------------------------- spawning
mobs_count:
    PROC_BEGIN
    xor eax, eax
    lea rsi, [entities]
    mov edi, ENT_MAX
    lea r8, [mt_flags]
.next:
    mov edx, [rsi + E_FLAGS]
    and edx, EF_ACTIVE | EF_DEAD
    cmp edx, EF_ACTIVE
    jne .skip
    mov edx, [rsi + E_TYPE]
    sub edx, ET_ZOMBIE
    cmp edx, ET_GIANT - ET_ZOMBIE
    ja .skip
    cmp dword [rsi + E_DEATH], 0
    jne .skip
    movzx edx, byte [r8 + rdx]
    and edx, MF_HOSTILE
    xor edx, MF_HOSTILE              ; 0 hostile, 1 passive
    cmp edx, ecx
    jne .skip
    inc eax
.skip:
    add rsi, ENT_SIZE
    dec edi
    jnz .next
    PROC_END

mobs_spot_ok:
    PROC_BEGIN 16                    ; position, relative
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    lea eax, [rdx - 1]
    cmp eax, WORLD_H - 3
    ja .no
    call world_is_loaded
    test eax, eax
    jz .no
    mov ecx, r12d
    lea edx, [r13 - 1]
    mov r8d, r14d
    call get_block                   ; what it stands on
    mov esi, eax
    mov ecx, eax
    call itemuse_full                ; leaves too with Fast graphics
    test eax, eax
    jz .no
    lea r9, [blk_flags]
    test dword [r9 + rsi * 4], BF_SOLID
    jz .no
    mov eax, esi
    mov ecx, r12d
    lea edx, [r13 - 1]
    mov r8d, r14d
    cmp r15d, ET_PIG
    je .meadow
    cmp r15d, ET_SHEEP
    jne .cells
.meadow:
    cmp eax, B_GRASS
    jne .no
.cells:
    inc edx                          ; feet and head: no liquid, no fire
    xor esi, esi
.cell:
    call get_block
    cmp eax, B_FIRE
    je .no
    lea r9, [blk_flags]
    test dword [r9 + rax * 4], BF_LIQUID
    jnz .no
    inc edx
    inc esi
    cmp esi, 2
    jb .cell
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call light_level_at
    cmp r15d, ET_PIG
    je .lit
    cmp r15d, ET_SHEEP
    je .lit
    cmp eax, HOSTILE_DARK
    jg .no
    jmp .place
.lit:
    cmp eax, PASSIVE_LIGHT
    jl .no
.place:
    mov eax, r12d
    sub eax, [world_origin_x]
    cvtsi2ss xmm0, eax
    addss xmm0, [f_05]
    movss LV(0), xmm0
    cvtsi2ss xmm1, r13d
    movss LV(4), xmm1
    mov eax, r14d
    sub eax, [world_origin_z]
    cvtsi2ss xmm2, eax
    addss xmm2, [f_05]
    movss LV(8), xmm2
    subss xmm0, [player_x]
    mulss xmm0, xmm0
    subss xmm1, [player_y]
    mulss xmm1, xmm1
    subss xmm2, [player_z]
    mulss xmm2, xmm2
    addss xmm0, xmm1
    addss xmm0, xmm2
    comiss xmm0, [f_spawn2]
    jb .no
    ETY_ROW rax, r15
    movss xmm1, [rax + ETY_HW]
    movss xmm2, [rax + ETY_H]
    lea rcx, LV(0)
    call phys_box_collides
    test eax, eax
    jnz .no
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

mobs_spawn_round:
    PROC_BEGIN 64      ; 0 x, 4 z, 8 y, 12 type, 16 group, 20 spawned, 24 count
                       ; 28 cap, 32 member x, 36 member z, 40 reach
    mov r15d, ecx                    ; kind
    mov dword LV(20), 0
    mov eax, CAP_PASSIVE
    cmp r15d, KIND_PASSIVE
    je .capped
    mov eax, [opt_difficulty]
    and eax, 3
    lea rcx, [cap_hostile]
    mov eax, [rcx + rax * 4]
.capped:
    mov LV(28), eax
    mov ecx, r15d
    call mobs_count
    mov LV(24), eax
    cmp eax, LV(28)
    jge .done
    ; a column somewhere round the player
    mov eax, [load_radius]
    shl eax, 4
    mov ecx, SPAWN_REACH
    cmp eax, ecx
    cmovg eax, ecx
    mov LV(40), eax
%macro SPOT 3                            ; player coordinate, origin, store
    mov eax, LV(40)
    lea ecx, [rax * 2 + 1]
    call mobs_rand
    sub eax, LV(40)
    movss xmm0, [%1]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add eax, ecx
    add eax, [%2]
    mov LV(%3), eax
%endmacro
    SPOT player_x, world_origin_x, 0
    SPOT player_z, world_origin_z, 4
    mov ecx, LV(0)
    mov r8d, LV(4)
    call world_is_loaded
    test eax, eax
    jz .done
    mov ecx, LV(0)
    mov r8d, LV(4)
    call world_top_block
    test eax, eax
    js .done
    cmp r15d, KIND_PASSIVE
    jne .deep
    inc eax                          ; animals: on the surface
    mov LV(8), eax
    mov ecx, 2
    call mobs_rand
    add eax, ET_PIG
    mov LV(12), eax
    mov ecx, 3
    call mobs_rand
    add eax, 2
    mov LV(16), eax
    jmp .group
.deep:                                   ; monsters: every other try on the
    mov r12d, eax                    ; surface, else any floor, caves too
    mov ecx, 2
    call mobs_rand
    test eax, eax
    jz .any_depth
    inc r12d
    jmp .floor
.any_depth:
    lea ecx, [r12 + 1]
    call mobs_rand
    inc eax
    mov r12d, eax
.floor:                                  ; down to an open cell with ground
    cmp r12d, 1                      ; under it (a start in rock goes on
    jle .done                        ; down to the cave below)
    mov ecx, LV(0)
    mov edx, r12d
    mov r8d, LV(4)
    call phys_solid_at
    test eax, eax
    jnz .lower
    mov ecx, LV(0)
    lea edx, [r12 - 1]
    mov r8d, LV(4)
    call phys_solid_at
    test eax, eax
    jnz .found
.lower:
    dec r12d
    jmp .floor
.found:
    mov LV(8), r12d
    mov ecx, 4
    call mobs_rand
    add eax, ET_ZOMBIE
    mov LV(12), eax
    mov ecx, 3
    call mobs_rand
    inc eax
    mov LV(16), eax
.group:
    xor r14d, r14d                   ; member
.member:
    cmp r14d, LV(16)
    jge .done
    mov eax, LV(24)
    cmp eax, LV(28)
    jge .done
    mov eax, LV(0)
    mov LV(32), eax
    mov eax, LV(4)
    mov LV(36), eax
    test r14d, r14d
    jz .heights
    mov ecx, 7
    call mobs_rand
    sub eax, 3
    add LV(32), eax
    mov ecx, 7
    call mobs_rand
    sub eax, 3
    add LV(36), eax
.heights:
    xor r13d, r13d                   ; 0, +1, -1, +2, -2
.height:
    mov r12d, r13d
    inc r12d
    shr r12d, 1
    test r13d, 1
    jnz .up
    neg r12d
.up:
    add r12d, LV(8)
    mov ecx, LV(32)
    mov edx, r12d
    mov r8d, LV(36)
    mov r9d, LV(12)
    call mobs_spot_ok
    test eax, eax
    jnz .place
    inc r13d
    cmp r13d, 5
    jb .height
    jmp .skip
.place:
    mov eax, LV(32)
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    addss xmm1, [f_05]
    cvtsi2ss xmm2, r12d
    mov eax, LV(36)
    sub eax, [world_origin_z]
    cvtsi2ss xmm3, eax
    addss xmm3, [f_05]
    mov ecx, LV(12)
    call mobs_spawn
    test rax, rax
    jz .done
    inc dword LV(20)
    inc dword LV(24)
.skip:
    inc r14d
    jmp .member
.done:
    mov eax, LV(20)
    PROC_END

; the TICK hook: those left far behind vanish, new ones appear
mobs_tick_world:
    PROC_BEGIN
    cmp qword [hwnd], 0
    jne .run
    cmp dword [mobs_spawn_always], 0
    je .done
.run:
    lea rbx, [entities]
    mov esi, ENT_MAX
.next:
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .skip
    mov eax, [rbx + E_TYPE]
    sub eax, ET_ZOMBIE
    cmp eax, ET_GIANT - ET_ZOMBIE
    ja .skip
    movss xmm0, [rbx + E_X]
    subss xmm0, [player_x]
    mulss xmm0, xmm0
    movss xmm1, [rbx + E_Z]
    subss xmm1, [player_z]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [f_far2]
    ja .vanish
    ; idle monsters well away from the player drift off in time
    lea rcx, [mt_flags]
    test byte [rcx + rax], MF_HOSTILE
    jz .skip
    comiss xmm0, [f_idle2]
    jbe .skip
    cmp dword [rbx + E_TARGET], 0
    jne .skip
    cmp dword [rbx + E_AGE], IDLE_AGE
    jle .skip
    mov ecx, IDLE_VANISH
    call mobs_rand
    test eax, eax
    jnz .skip
.vanish:
    mov rcx, rbx
    call entity_remove
.skip:
    add rbx, ENT_SIZE
    dec esi
    jnz .next
    ; an attempt for monsters every HOSTILE_EVERY ticks (most columns are lit,
    ; too near or without a floor), one a second for animals
    mov rax, [tick_count]
    xor edx, edx
    mov ecx, TICKS_PER_SEC
    div rcx
    cmp edx, TICKS_PER_SEC / 2
    je .animals
    mov eax, edx
    xor edx, edx
    mov ecx, HOSTILE_EVERY
    div ecx
    test edx, edx
    jnz .done
    cmp dword [opt_difficulty], 0
    je .done
    mov ecx, KIND_HOSTILE
    call mobs_spawn_round
    jmp .done
.animals:
    mov ecx, KIND_PASSIVE
    call mobs_spawn_round
.done:
    PROC_END
