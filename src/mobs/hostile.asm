; Blockcraft ASM - zombie, skeleton, spider, creeper, giant behaviour.
; Owner: P19 MOBS. Records: mobs/mobs.inc.
;
; mobs_hostile_think(rcx mob), once a tick: who it is after, where it looks
; and walks (MD_SPEED, MD_HEADING, E_YAW, E_PITCH), its pose (MOB_SWING,
; MOB_SWELL) and its attack. A creeper that goes off is removed here.
;
; A monster notices the player within 24 blocks when it can see them, keeps
; after them to 32 blocks and for 10 s out of sight. A spider in bright light
; only does so once hit. Without a target they wander (passive.asm).
%include "common.inc"
%include "player/health.inc"
%include "mobs/mobs.inc"

global mobs_hostile_think

%define LOOK_EVERY      5                ; ticks between looks for the player
%define FORGET_TICKS    200
%define BRIGHT          12               ; spiders are calm at this light
%define MELEE_COOLDOWN  20
%define BOW_COOLDOWN    30
%define CREEPER_BLAST   30               ; explode()'s power, 3.0

section .rdata align=4
h_zero:      dd 0.0
h_1:         dd 1.0
h_05:        dd 0.5
h_notice:    dd 24.0
h_lose:      dd 32.0
h_turn:      dd 0.6
h_eye_p:     dd 1.62
h_eye_k:     dd 0.85
h_pitch_max: dd 0.8
h_pitch_min: dd -0.8
h_player_h:  dd 1.8
h_stop:      dd 0.5                      ; stand this far from the half width
h_reach:     dd 1.1                      ; and strike this far from it
h_swing:     dd 0.17
h_swing_on:  dd 0.05
h_draw:      dd 0.1
h_bow_range: dd 10.0
h_leap_near: dd 2.0
h_leap_far:  dd 6.0
h_leap:      dd 0.4
h_leap_keep: dd 0.2
h_boom_near: dd 3.0
h_boom_lose: dd 7.0
h_fuse:      dd 30.0                     ; MOB_FUSE_TICKS
h_below:     dd -1.5                     ; the player's feet this far under
h_deep:      dd -12.0                    ; but no farther: it does not leap off
h_again:     dd 2.4                      ; cliffs. The next way to try
; melee damage per type from ET_ZOMBIE (0: no melee)
h_attack:    db 5, 0, 2, 0, 0, 0, 50

section .text

; eax = 1 if mob rbx stands in bright light
spider_bright:
    sub rsp, 40
    movss xmm0, [rbx + E_X]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, [rbx + E_Y]
    addss xmm0, [h_05]
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    movss xmm0, [rbx + E_Z]
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call light_level_at
    cmp eax, BRIGHT
    setge al
    movzx eax, al
    add rsp, 40
    ret

mobs_hostile_think:
    ; 0 dx, 4 dy, 8 dz, 12 flat distance, 16 distance, 20 heading
    PROC_BEGIN 32
    mov rbx, rcx
    mov r12d, [rbx + E_TYPE]
    movss xmm0, [player_x]
    subss xmm0, [rbx + E_X]
    movss LV(0), xmm0
    movss xmm1, [player_y]
    subss xmm1, [rbx + E_Y]
    movss LV(4), xmm1
    movss xmm2, [player_z]
    subss xmm2, [rbx + E_Z]
    movss LV(8), xmm2
    mulss xmm0, xmm0
    mulss xmm2, xmm2
    addss xmm0, xmm2
    sqrtss xmm2, xmm0
    movss LV(12), xmm2
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    movss LV(16), xmm0
    cmp dword [p_dead], 0
    jne .lose

    ; look now and then
    mov eax, [rbx + E_AGE]
    add eax, [rbx + E_UID]
    xor edx, edx
    mov ecx, LOOK_EVERY
    div ecx
    test edx, edx
    jnz .known
    mov dword [rbx + MD_SEEN], 0
    movss xmm0, LV(16)
    comiss xmm0, [h_lose]
    ja .known
    mov rcx, rbx
    call mobs_can_see
    mov [rbx + MD_SEEN], eax
.known:
    cmp dword [rbx + E_TARGET], 0
    jne .hunting
    cmp dword [rbx + MD_SEEN], 0
    je .idle
    movss xmm0, LV(16)
    comiss xmm0, [h_notice]
    ja .idle
    cmp r12d, ET_SPIDER
    jne .notice
    call spider_bright
    test eax, eax
    jnz .idle
.notice:
    mov dword [rbx + E_TARGET], -1
    mov dword [rbx + MD_UNSEEN], 0
.hunting:
    cmp dword [rbx + MD_SEEN], 0
    je .unseen
    mov dword [rbx + MD_UNSEEN], 0
    jmp .near
.unseen:
    inc dword [rbx + MD_UNSEEN]
    cmp dword [rbx + MD_UNSEEN], FORGET_TICKS
    jg .lose
.near:
    movss xmm0, LV(16)
    comiss xmm0, [h_lose]
    ja .lose
    cmp r12d, ET_SPIDER
    jne .chase
    test dword [rbx + MD_FLAGS], MDF_ANGRY
    jnz .chase
    call spider_bright               ; daylight cools it down
    test eax, eax
    jz .chase
    mov ecx, 100
    call mobs_rand
    test eax, eax
    jnz .chase
.lose:
    mov dword [rbx + E_TARGET], 0
    and dword [rbx + MD_FLAGS], ~(MDF_ANGRY | MDF_DROP)
.idle:
    mov dword [rbx + MOB_SWING], 0
    cmp dword [rbx + MD_FUSE], 0
    jle .roam
    dec dword [rbx + MD_FUSE]
    call .swell
.roam:
    mov rcx, rbx
    call mobs_wander
    jmp .done

.chase:
    ; face the player
    movss xmm0, LV(0)
    movss xmm1, LV(8)
    call mobs_atan2
    movss LV(20), xmm0
    movss [rbx + MD_HEADING], xmm0
    movss xmm1, xmm0
    movss xmm2, [h_turn]
    mov rcx, rbx
    call mobs_turn
    movss xmm0, [rbx + E_H]
    mulss xmm0, [h_eye_k]
    movss xmm1, LV(4)
    addss xmm1, [h_eye_p]
    subss xmm1, xmm0
    movss xmm0, xmm1
    movss xmm1, LV(12)
    call mobs_atan2                  ; atan(rise / run)
    minss xmm0, [h_pitch_max]
    maxss xmm0, [h_pitch_min]
    movss [rbx + E_PITCH], xmm0
    mov dword [rbx + MD_GOAL], 0
    lea rcx, [mobs_speed]
    mov eax, [rcx + r12 * 4 - ET_ZOMBIE * 4]
    mov [rbx + MD_SPEED], eax

    cmp r12d, ET_SKELETON
    je .skeleton
    cmp r12d, ET_CREEPER
    je .creeper
    cmp r12d, ET_SPIDER
    jne .melee

    ; ---- the spider jumps at what is a few blocks off
    movss xmm0, LV(12)
    comiss xmm0, [h_leap_near]
    jbe .melee
    comiss xmm0, [h_leap_far]
    jae .melee
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .melee
    mov ecx, 10
    call mobs_rand
    test eax, eax
    jnz .melee
    movss xmm1, [h_leap]
    divss xmm1, LV(12)
%assign k 0
%rep 2
    movss xmm0, [rbx + E_VX + k]
    mulss xmm0, [h_leap_keep]
    movss xmm2, LV(k)
    mulss xmm2, xmm1
    addss xmm0, xmm2
    movss [rbx + E_VX + k], xmm0
%assign k k + 8
%endrep
    mov eax, [h_leap]
    mov [rbx + E_VY], eax
    and dword [rbx + E_FLAGS], ~EF_GROUND

    ; ---- zombie, spider, giant: walk up and strike
.melee:
    movss xmm0, [rbx + E_HW]
    addss xmm0, [h_stop]
    comiss xmm0, LV(12)
    jbe .walking
    mov dword [rbx + MD_SPEED], 0
.walking:
    ; ---- a spider up above what it is after (leaves, a roof): there is no
    ; path search to lead it down, so it walks one way, drop or not, until it
    ; stands lower
    cmp r12d, ET_SPIDER
    jne .on_foot
    movss xmm0, LV(4)
    test dword [rbx + MD_FLAGS], MDF_DROP
    jz .up_there
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .running                      ; in the air: keep going
    comiss xmm0, [h_below]
    jb .still_up
    and dword [rbx + MD_FLAGS], ~MDF_DROP
    mov dword [rbx + MD_DETOUR], 0
    jmp .on_foot
.still_up:
    cmp dword [rbx + MD_DETOUR], 0
    jg .running
    movss xmm0, [rbx + MD_DETDIR]    ; that way led nowhere
    addss xmm0, [h_again]
    jmp .set_out
.up_there:
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .on_foot
    comiss xmm0, [h_below]
    jae .on_foot
    comiss xmm0, [h_deep]
    jb .on_foot
    movss xmm0, LV(20)               ; towards the player and on past
    movss xmm1, LV(12)
    comiss xmm1, [h_1]
    ja .set_out
    movss xmm0, [rbx + E_YAW]        ; right underneath: straight on
.set_out:
    movss [rbx + MD_DETDIR], xmm0
    mov dword [rbx + MD_DETOUR], 50
    or dword [rbx + MD_FLAGS], MDF_DROP
.running:
    mov eax, [rbx + MD_DETDIR]
    mov [rbx + MD_HEADING], eax
    mov [rbx + E_YAW], eax
    mov eax, [mobs_speed + (ET_SPIDER - ET_ZOMBIE) * 4]
    mov [rbx + MD_SPEED], eax
.on_foot:
    movss xmm0, [rbx + MOB_SWING]
    comiss xmm0, [h_zero]
    jbe .strike
    addss xmm0, [h_swing]
    comiss xmm0, [h_1]
    jb .swinging
    xorps xmm0, xmm0
.swinging:
    movss [rbx + MOB_SWING], xmm0
.strike:
    cmp dword [rbx + E_COOLDOWN], 0
    jg .done
    cmp dword [rbx + MD_SEEN], 0
    je .done
    movss xmm0, [rbx + E_HW]
    addss xmm0, [h_reach]
    comiss xmm0, LV(12)
    jbe .done
    movss xmm0, LV(4)                ; the player's feet over ours
    comiss xmm0, [rbx + E_H]
    jae .done
    addss xmm0, [h_player_h]
    comiss xmm0, [h_zero]
    jbe .done
    mov dword [rbx + E_COOLDOWN], MELEE_COOLDOWN
    mov eax, [h_swing_on]
    mov [rbx + MOB_SWING], eax
    lea rcx, [h_attack]
    movzx ecx, byte [rcx + r12 - ET_ZOMBIE]
    mov edx, HURT_MOB
    call player_hurt                 ; the difficulty scales it
    test eax, eax
    jz .done
    movss xmm0, [rbx + E_X]
    movss xmm1, [rbx + E_Z]
    call player_knockback
    jmp .done

    ; ---- the skeleton stands off and shoots
.skeleton:
    cmp dword [rbx + MD_SEEN], 0
    je .lower
    movss xmm0, LV(12)
    comiss xmm0, [h_bow_range]
    ja .lower
    mov dword [rbx + MD_SPEED], 0
    movss xmm0, [rbx + MOB_SWING]
    addss xmm0, [h_draw]
    minss xmm0, [h_1]
    movss [rbx + MOB_SWING], xmm0
    comiss xmm0, [h_1]
    jb .done
    cmp dword [rbx + E_COOLDOWN], 0
    jg .done
    mov rcx, rbx
    call arrow_shoot_player
    mov dword [rbx + E_COOLDOWN], BOW_COOLDOWN
    jmp .done
.lower:
    movss xmm0, [rbx + MOB_SWING]
    subss xmm0, [h_draw]
    maxss xmm0, [h_zero]
    movss [rbx + MOB_SWING], xmm0
    jmp .done

    ; ---- the creeper swells next to the player and goes off
.creeper:
    movss xmm1, [h_boom_near]
    cmp dword [rbx + MD_FUSE], 0
    jle .range
    movss xmm1, [h_boom_lose]        ; once hissing it takes more to stop it
.range:
    cmp dword [rbx + MD_SEEN], 0
    je .deflate
    movss xmm0, LV(16)
    comiss xmm0, xmm1
    jae .deflate
    mov dword [rbx + MD_SPEED], 0
    cmp dword [rbx + MD_FUSE], 0
    jg .hissing
    mov rcx, rbx
    mov edx, S_FUSE
    call mobs_sound
.hissing:
    inc dword [rbx + MD_FUSE]
    call .swell
    cmp dword [rbx + MD_FUSE], MOB_FUSE_TICKS
    jl .done
    mov rcx, rbx                     ; first take it out, then the blast
    call entity_remove
    movss xmm1, [rbx + E_X]
    movss xmm2, [rbx + E_H]
    mulss xmm2, [h_05]
    addss xmm2, [rbx + E_Y]
    movss xmm3, [rbx + E_Z]
    mov ecx, CREEPER_BLAST
    call explode
    jmp .done
.deflate:
    cmp dword [rbx + MD_FUSE], 0
    jle .done
    dec dword [rbx + MD_FUSE]
    call .swell
    jmp .done

; (inside the frame) the pose follows the fuse
.swell:
    cvtsi2ss xmm0, dword [rbx + MD_FUSE]
    divss xmm0, [h_fuse]
    movss [rbx + MOB_SWELL], xmm0
    ret
.done:
    PROC_END
