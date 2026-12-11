; Blockcraft ASM - arrows (ET_ARROW) and the bow (IR_USE of I_BOW).
; Owner: P16 ENTITIES. Record layout: entdata.inc.
;
; Flight as in Infdev: 1.5 blocks per tick from the bow, drag 0.99 (water 0.8),
; gravity 0.03: about 15 blocks level, about 52 at 38 degrees. Arrows stick in
; blocks, fall when the block goes, vanish after a minute there, and are never
; saved. Only the player's own arrows can be picked up.
;
; arrow_shoot(rcx = position float[3] relative, rdx = velocity float[3] in
;   blocks per tick, r8d = owner: -1 player, a uid, 0 nobody) -> rax or 0
; arrow_shoot_player(rcx = shooting entity) -> rax or 0   a skeleton's shot at
;   the player: lobbed, 0.6 blocks per tick, inaccurate; plays the bow sound
;
; A hit calls the target's ETY_HURT(rcx target, edx 4, r8 = the arrow) or
; player_hurt(4, HURT_ARROW). A target that returns 0 (and the player on
; Peaceful) makes the arrow bounce back.
%include "common.inc"
%include "entity/entdata.inc"

global arrow_shoot, arrow_shoot_player

%define ARROW_DAMAGE      4
%define ARROW_GROUND_LIFE 1200
%define ARROW_AIR_LIFE    1200
%define ARROW_SHAKE       7
%define ARROW_ARM         5              ; ticks before it can hit its shooter

INIT arrow_init

section .rdata align=4
ar_speed:      dd 1.5
ar_mob_speed:  dd 0.6
ar_gravity:    dd 0.03
ar_drag:       dd 0.99
ar_water_drag: dd 0.8
ar_spread:     dd 0.015                  ; width of the random error per axis
ar_mob_spread: dd 0.18
ar_half:       dd 0.5
ar_one:        dd 1.0
ar_none:       dd 2.0
ar_ten:        dd 10.0
ar_eps:        dd 0.000001
ar_eye:        dd 1.52                   ; the bow, above the feet
ar_side:       dd 0.16                   ; and to the right
ar_mob_eye:    dd 1.4
ar_aim_y:      dd 1.42
ar_lob:        dd 0.2
ar_expand:     dd 0.3                    ; targets are this much bigger
ar_player_hw:  dd 0.6                    ; 0.3 + 0.3
ar_player_up:  dd 2.1                    ; 1.8 + 0.3
ar_bounce:     dd -0.1
ar_void:       dd -64.0
ar_reach:      dd 1.55                   ; pickup: 0.3 + 1.0 + 0.25
ar_reach_down: dd -0.25
ar_reach_up:   dd 2.05
ar_fall_keep:  dd 0.2

section .text

arrow_init:
    mov rax, [ety_rows_ptr]
    lea rcx, [arrow_tick]
    mov [rax + ET_ARROW * ETY_SIZE + ETY_TICK], rcx
    mov eax, I_BOW
    ITM_ROW rax, rax
    lea rcx, [arrow_bow_use]
    mov [rax + IR_USE], rcx
    ret

; yaw and pitch of the arrow rbx from its velocity. leaf (x87)
arrow_orient:
    fld dword [rbx + E_VX]
    fld dword [rbx + E_VZ]
    fpatan                           ; atan2(vx, vz)
    fstp dword [rbx + E_YAW]
    fld dword [rbx + E_VY]
    fld dword [rbx + E_VX]
    fmul st0, st0
    fld dword [rbx + E_VZ]
    fmul st0, st0
    faddp st1, st0
    fsqrt
    fpatan                           ; atan2(vy, horizontal)
    fstp dword [rbx + E_PITCH]
    ret

arrow_shoot:
    PROC_BEGIN
    mov r12, rcx
    mov r13, rdx
    mov r14d, r8d
    mov ecx, ET_ARROW
    call entity_spawn
    test rax, rax
    jz .done
    mov rbx, rax
    mov rcx, rbx
    movss xmm1, [r12]
    movss xmm2, [r12 + 4]
    movss xmm3, [r12 + 8]
    call entity_set_pos
    mov eax, [r13]
    mov [rbx + E_VX], eax
    mov eax, [r13 + 4]
    mov [rbx + E_VY], eax
    mov eax, [r13 + 8]
    mov [rbx + E_VZ], eax
    mov [rbx + AR_OWNER], r14d
    or dword [rbx + E_FLAGS], EF_NOSAVE
    call arrow_orient
    mov rax, rbx
.done:
    PROC_END

; give the direction at rcx a random error (width xmm0) and length xmm1
arrow_aim:
    PROC_BEGIN 16
    mov rbx, rcx
    movss LV(0), xmm0
    movss LV(4), xmm1
    xor esi, esi
.axis:
    call itement_rand
    subss xmm0, [ar_half]
    mulss xmm0, LV(0)
    addss xmm0, [rbx + rsi * 4]
    mulss xmm0, LV(4)
    movss [rbx + rsi * 4], xmm0
    inc esi
    cmp esi, 3
    jb .axis
    PROC_END

arrow_shoot_player:
    PROC_BEGIN 48                    ; 0 position, 16 direction
    mov rbx, rcx
    movss xmm0, [rbx + E_X]
    movss LV(0), xmm0
    movss xmm1, [player_x]
    subss xmm1, xmm0
    movss LV(16), xmm1
    movss xmm0, [rbx + E_Y]
    addss xmm0, [ar_mob_eye]
    movss LV(4), xmm0
    movss xmm2, [player_y]
    addss xmm2, [ar_aim_y]
    subss xmm2, xmm0
    movss LV(20), xmm2
    movss xmm0, [rbx + E_Z]
    movss LV(8), xmm0
    movss xmm3, [player_z]
    subss xmm3, xmm0
    movss LV(24), xmm3
    ; lob: raise the aim by a fifth of the flat distance, then normalise
    mulss xmm1, xmm1
    mulss xmm3, xmm3
    addss xmm1, xmm3
    sqrtss xmm0, xmm1
    mulss xmm0, [ar_lob]
    addss xmm2, xmm0
    movss LV(20), xmm2
    mulss xmm2, xmm2
    addss xmm1, xmm2
    sqrtss xmm0, xmm1
    maxss xmm0, [ar_eps]
    movss xmm1, LV(16)
    divss xmm1, xmm0
    movss LV(16), xmm1
    movss xmm1, LV(20)
    divss xmm1, xmm0
    movss LV(20), xmm1
    movss xmm1, LV(24)
    divss xmm1, xmm0
    movss LV(24), xmm1
    lea rcx, LV(16)
    movss xmm0, [ar_mob_spread]
    movss xmm1, [ar_mob_speed]
    call arrow_aim
    lea rcx, LV(0)
    lea rdx, LV(16)
    mov r8d, [rbx + E_UID]
    call arrow_shoot
    test rax, rax
    jz .done
    mov rsi, rax
    mov ecx, S_BOW
    movss xmm1, LV(0)
    movss xmm2, LV(4)
    movss xmm3, LV(8)
    call sound_play
    mov rax, rsi
.done:
    PROC_END

; IR_USE of the bow: one arrow, at once. eax 1 = shot
arrow_bow_use:
    PROC_BEGIN 64                    ; 0 position, 16 direction, 32 sin/cos
    cmp dword [p_dead], 0
    jne .no
    mov ecx, I_ARROW
    call inv_count
    test eax, eax
    jz .no
    movss xmm0, [yaw]
    call math_sincos
    movss LV(32), xmm0               ; sin yaw
    movss LV(36), xmm1               ; cos yaw
    movss xmm0, [pitch]
    call math_sincos                 ; xmm0 sin pitch, xmm1 cos pitch
    movss LV(20), xmm0
    movss xmm2, LV(32)
    mulss xmm2, xmm1
    movss LV(16), xmm2
    movss xmm2, LV(36)
    mulss xmm2, xmm1
    movss LV(24), xmm2
    movss xmm0, LV(36)
    mulss xmm0, [ar_side]
    movss xmm1, [player_x]
    subss xmm1, xmm0
    movss LV(0), xmm1
    movss xmm0, [player_y]
    addss xmm0, [ar_eye]
    movss LV(4), xmm0
    movss xmm0, LV(32)
    mulss xmm0, [ar_side]
    addss xmm0, [player_z]
    movss LV(8), xmm0
    lea rcx, LV(16)
    movss xmm0, [ar_spread]
    movss xmm1, [ar_speed]
    call arrow_aim
    lea rcx, LV(0)
    lea rdx, LV(16)
    mov r8d, -1
    call arrow_shoot
    test rax, rax
    jz .no
    mov ecx, I_ARROW
    mov edx, 1
    call inv_remove
    mov ecx, S_BOW
    movss xmm1, LV(0)
    movss xmm2, LV(4)
    movss xmm3, LV(8)
    call sound_play
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; xmm0 = where the segment rcx + t * rdx (0 <= t <= 1) enters the box at r8
; (min x y z, max x y z), 2.0 when it misses. leaf: rax r9 xmm0..xmm5
arrow_seg_box:
    xorps xmm0, xmm0                 ; near
    movss xmm1, [ar_one]             ; far
    xor eax, eax
.axis:
    movss xmm2, [rcx + rax * 4]
    movss xmm3, [rdx + rax * 4]
    movd r9d, xmm3
    and r9d, 0x7FFFFFFF
    movd xmm4, r9d
    comiss xmm4, [ar_eps]
    ja .slope
    comiss xmm2, [r8 + rax * 4]
    jb .miss
    comiss xmm2, [r8 + rax * 4 + 12]
    ja .miss
    jmp .next
.slope:
    movss xmm4, [r8 + rax * 4]
    subss xmm4, xmm2
    divss xmm4, xmm3
    movss xmm5, [r8 + rax * 4 + 12]
    subss xmm5, xmm2
    divss xmm5, xmm3
    movaps xmm2, xmm4
    minss xmm4, xmm5
    maxss xmm5, xmm2
    maxss xmm0, xmm4
    minss xmm1, xmm5
.next:
    inc eax
    cmp eax, 3
    jb .axis
    comiss xmm0, xmm1
    ja .miss
    ret
.miss:
    movss xmm0, [ar_none]
    ret

; eax = 1 if the point rsi[0..2] + xmm0 * rsi[4..6] (floats at rsi and
; rsi + 16) is in a solid block; that cell is left at rsi + 32
arrow_probe:
    sub rsp, 40
    movaps xmm1, xmm0
    mulss xmm1, [rsi + 16]
    addss xmm1, [rsi]
    roundss xmm1, xmm1, 1
    cvttss2si ecx, xmm1
    add ecx, [world_origin_x]
    movaps xmm1, xmm0
    mulss xmm1, [rsi + 20]
    addss xmm1, [rsi + 4]
    roundss xmm1, xmm1, 1
    cvttss2si edx, xmm1
    movaps xmm1, xmm0
    mulss xmm1, [rsi + 24]
    addss xmm1, [rsi + 8]
    roundss xmm1, xmm1, 1
    cvttss2si r8d, xmm1
    add r8d, [world_origin_z]
    mov [rsi + 32], ecx
    mov [rsi + 36], edx
    mov [rsi + 40], r8d
    call phys_solid_at
    add rsp, 40
    ret

; play sound ecx at the arrow rbx
arrow_sound:
    sub rsp, 40
    movss xmm1, [rbx + E_X]
    movss xmm2, [rbx + E_Y]
    movss xmm3, [rbx + E_Z]
    call sound_play
    add rsp, 40
    ret

; |xmm0| <= [limit], else jump
%macro WITHIN 2
    movd eax, xmm0
    and eax, 0x7FFFFFFF
    movd xmm0, eax
    comiss xmm0, [%1]
    ja %2
%endmacro

; locals of arrow_tick: the probe record (start 0, delta 16, cell 32), then
%define L_POS    0
%define L_DEL    16
%define L_CELL   32
%define L_BOX    48                      ; 6 floats
%define L_TBLOCK 72
%define L_BEST   76
%define L_STEPS  80
%define L_LO     84
%define L_HI     88
%define L_BISECT 92
%define L_KIND   96                      ; 0 nothing, 1 entity, 2 player
%define L_HIT    104                     ; qword

arrow_tick:
    PROC_BEGIN 128
    mov rbx, rcx
    cmp dword [rbx + AR_SHAKE], 0
    jle .shaken
    dec dword [rbx + AR_SHAKE]
.shaken:
    cmp dword [rbx + AR_STUCK], 0
    jne .stuck
    inc dword [rbx + AR_AIR]
    cmp dword [rbx + AR_AIR], ARROW_AIR_LIFE
    jg .remove
    movss xmm0, [rbx + E_Y]
    comiss xmm0, [ar_void]
    jb .remove
    mov eax, [rbx + E_X]
    mov LV(L_POS), eax
    mov eax, [rbx + E_Y]
    mov LV(L_POS + 4), eax
    mov eax, [rbx + E_Z]
    mov LV(L_POS + 8), eax
    mov eax, [rbx + E_VX]
    mov LV(L_DEL), eax
    mov eax, [rbx + E_VY]
    mov LV(L_DEL + 4), eax
    mov eax, [rbx + E_VZ]
    mov LV(L_DEL + 8), eax
    ; gone if it would leave the loaded world
    movss xmm0, LV(L_POS)
    addss xmm0, LV(L_DEL)
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, LV(L_POS + 8)
    addss xmm0, LV(L_DEL + 8)
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call world_is_loaded
    test eax, eax
    jz .remove

    ; the first solid block on the way, in steps of at most 0.1
    mov dword LV(L_TBLOCK), __float32__(2.0)
    lea rsi, LV(L_POS)
    movss xmm0, LV(L_DEL)
    mulss xmm0, xmm0
    movss xmm1, LV(L_DEL + 4)
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, LV(L_DEL + 8)
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    mulss xmm0, [ar_ten]
    cvttss2si eax, xmm0
    inc eax
    mov LV(L_STEPS), eax
    mov edi, 1
.march:
    cvtsi2ss xmm0, edi
    cvtsi2ss xmm1, dword LV(L_STEPS)
    divss xmm0, xmm1
    call arrow_probe
    test eax, eax
    jnz .blocked
    inc edi
    cmp edi, LV(L_STEPS)
    jle .march
    jmp .marched
.blocked:
    cvtsi2ss xmm1, dword LV(L_STEPS)
    cvtsi2ss xmm0, edi
    divss xmm0, xmm1
    movss LV(L_HI), xmm0
    lea eax, [rdi - 1]
    cvtsi2ss xmm0, eax
    divss xmm0, xmm1
    movss LV(L_LO), xmm0
    mov dword LV(L_BISECT), 6
.bisect:
    movss xmm0, LV(L_LO)
    addss xmm0, LV(L_HI)
    mulss xmm0, [ar_half]
    movss LV(L_TBLOCK), xmm0
    call arrow_probe
    mov ecx, LV(L_TBLOCK)
    test eax, eax
    jz .free_half
    mov LV(L_HI), ecx
    jmp .halved
.free_half:
    mov LV(L_LO), ecx
.halved:
    dec dword LV(L_BISECT)
    jnz .bisect
    movss xmm0, LV(L_HI)
    call arrow_probe                 ; L_CELL = the block that was hit
    mov eax, LV(L_LO)
    mov LV(L_TBLOCK), eax
.marched:

    ; anything alive (or a painting) before the block
    movss xmm0, LV(L_TBLOCK)
    minss xmm0, [ar_one]
    movss LV(L_BEST), xmm0
    mov dword LV(L_KIND), 0
    lea rsi, [entities]
    xor edi, edi
.entity:
    mov eax, [rsi + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .next_entity
    cmp rsi, rbx
    je .next_entity
    mov eax, [rsi + E_TYPE]
    cmp eax, ET_TNT
    je .hittable
    cmp eax, ET_PAINTING
    je .hittable
    cmp eax, ET_ZOMBIE
    jb .next_entity
    cmp eax, NUM_ENT_TYPES
    jae .next_entity
.hittable:
    ETY_ROW rax, rax
    cmp qword [rax + ETY_HURT], 0
    je .next_entity
    cmp dword [rsi + E_DEATH], 0
    jne .next_entity
    cmp dword [rbx + AR_AIR], ARROW_ARM
    jge .armed
    mov eax, [rsi + E_UID]
    cmp eax, [rbx + AR_OWNER]
    je .next_entity
.armed:
    cmp dword [rsi + E_TYPE], ET_PAINTING
    jne .creature
    mov rcx, rsi
    lea rdx, LV(L_BOX)
    call painting_box
    jmp .test_box
.creature:
    movss xmm1, [rsi + E_HW]
    addss xmm1, [ar_expand]
    movss xmm0, [rsi + E_X]
    subss xmm0, xmm1
    movss LV(L_BOX), xmm0
    movss xmm0, [rsi + E_X]
    addss xmm0, xmm1
    movss LV(L_BOX + 12), xmm0
    movss xmm0, [rsi + E_Z]
    subss xmm0, xmm1
    movss LV(L_BOX + 8), xmm0
    movss xmm0, [rsi + E_Z]
    addss xmm0, xmm1
    movss LV(L_BOX + 20), xmm0
    movss xmm0, [rsi + E_Y]
    subss xmm0, [ar_expand]
    movss LV(L_BOX + 4), xmm0
    movss xmm0, [rsi + E_Y]
    addss xmm0, [rsi + E_H]
    addss xmm0, [ar_expand]
    movss LV(L_BOX + 16), xmm0
.test_box:
    lea rcx, LV(L_POS)
    lea rdx, LV(L_DEL)
    lea r8, LV(L_BOX)
    call arrow_seg_box
    comiss xmm0, LV(L_BEST)
    jae .next_entity
    movss LV(L_BEST), xmm0
    mov LV(L_HIT), rsi
    mov dword LV(L_KIND), 1
.next_entity:
    add rsi, ENT_SIZE
    inc edi
    cmp edi, ENT_MAX
    jb .entity

    ; the player
    cmp dword [p_dead], 0
    jne .no_player
    cmp dword [rbx + AR_AIR], ARROW_ARM
    jge .player_armed
    cmp dword [rbx + AR_OWNER], -1
    je .no_player
.player_armed:
    movss xmm0, [player_x]
    subss xmm0, [ar_player_hw]
    movss LV(L_BOX), xmm0
    movss xmm0, [player_x]
    addss xmm0, [ar_player_hw]
    movss LV(L_BOX + 12), xmm0
    movss xmm0, [player_z]
    subss xmm0, [ar_player_hw]
    movss LV(L_BOX + 8), xmm0
    movss xmm0, [player_z]
    addss xmm0, [ar_player_hw]
    movss LV(L_BOX + 20), xmm0
    movss xmm0, [player_y]
    subss xmm0, [ar_expand]
    movss LV(L_BOX + 4), xmm0
    movss xmm0, [player_y]
    addss xmm0, [ar_player_up]
    movss LV(L_BOX + 16), xmm0
    lea rcx, LV(L_POS)
    lea rdx, LV(L_DEL)
    lea r8, LV(L_BOX)
    call arrow_seg_box
    comiss xmm0, LV(L_BEST)
    jae .no_player
    mov dword LV(L_KIND), 2
.no_player:
    cmp dword LV(L_KIND), 1
    je .hit_entity
    cmp dword LV(L_KIND), 2
    je .hit_player
    movss xmm0, LV(L_TBLOCK)
    comiss xmm0, [ar_one]
    jbe .stick
    jmp .advance

.hit_entity:
    mov rsi, LV(L_HIT)
    mov eax, [rsi + E_TYPE]
    ETY_ROW rax, rax
    mov rax, [rax + ETY_HURT]
    mov rcx, rsi
    mov edx, ARROW_DAMAGE
    mov r8, rbx
    call rax
    test eax, eax
    jz .bounce
    jmp .landed
.hit_player:
    cmp dword [opt_difficulty], 0
    je .bounce
    mov ecx, ARROW_DAMAGE
    mov edx, HURT_ARROW
    call player_hurt
    test eax, eax
    jz .bounce
.landed:
    mov ecx, S_ARROW_HIT
    call arrow_sound
    jmp .remove
.bounce:
    movss xmm1, [ar_bounce]
    movss xmm0, [rbx + E_VX]
    mulss xmm0, xmm1
    movss [rbx + E_VX], xmm0
    movss xmm0, [rbx + E_VY]
    mulss xmm0, xmm1
    movss [rbx + E_VY], xmm0
    movss xmm0, [rbx + E_VZ]
    mulss xmm0, xmm1
    movss [rbx + E_VZ], xmm0
    mov dword [rbx + AR_AIR], 0

.advance:
    movss xmm0, [rbx + E_X]
    addss xmm0, [rbx + E_VX]
    movss [rbx + E_X], xmm0
    movss xmm0, [rbx + E_Y]
    addss xmm0, [rbx + E_VY]
    movss [rbx + E_Y], xmm0
    movss xmm0, [rbx + E_Z]
    addss xmm0, [rbx + E_VZ]
    movss [rbx + E_Z], xmm0
    ; drag, gravity
    movss xmm0, [rbx + E_X]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, [rbx + E_Y]
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    movss xmm0, [rbx + E_Z]
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call get_block
    movss xmm1, [ar_drag]
    and dword [rbx + E_FLAGS], ~EF_WATER
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_WATER
    jz .dry
    movss xmm1, [ar_water_drag]
    or dword [rbx + E_FLAGS], EF_WATER
.dry:
    movss xmm0, [rbx + E_VX]
    mulss xmm0, xmm1
    movss [rbx + E_VX], xmm0
    movss xmm0, [rbx + E_VY]
    mulss xmm0, xmm1
    subss xmm0, [ar_gravity]
    movss [rbx + E_VY], xmm0
    movss xmm0, [rbx + E_VZ]
    mulss xmm0, xmm1
    movss [rbx + E_VZ], xmm0
    call arrow_orient
    jmp .done

.stick:
    cmp dword LV(L_CELL + 4), 0
    jl .remove                       ; the floor of the world
    movss xmm1, LV(L_TBLOCK)
    movss xmm0, [rbx + E_VX]
    mulss xmm0, xmm1
    addss xmm0, [rbx + E_X]
    movss [rbx + E_X], xmm0
    movss xmm0, [rbx + E_VY]
    mulss xmm0, xmm1
    addss xmm0, [rbx + E_Y]
    movss [rbx + E_Y], xmm0
    movss xmm0, [rbx + E_VZ]
    mulss xmm0, xmm1
    addss xmm0, [rbx + E_Z]
    movss [rbx + E_Z], xmm0
    mov dword [rbx + AR_STUCK], 1
    mov eax, LV(L_CELL)
    mov [rbx + AR_CX], eax
    mov eax, LV(L_CELL + 4)
    mov [rbx + AR_CY], eax
    mov eax, LV(L_CELL + 8)
    mov [rbx + AR_CZ], eax
    mov dword [rbx + AR_TICKS], 0
    mov dword [rbx + AR_SHAKE], ARROW_SHAKE
    mov ecx, S_ARROW_HIT
    call arrow_sound
    jmp .done

.stuck:
    mov ecx, [rbx + AR_CX]
    mov r8d, [rbx + AR_CZ]
    call world_is_loaded
    test eax, eax
    jz .done
    mov ecx, [rbx + AR_CX]
    mov edx, [rbx + AR_CY]
    mov r8d, [rbx + AR_CZ]
    call phys_solid_at
    test eax, eax
    jnz .held
    ; the block went: drop, with a little of the old speed
    xor esi, esi
.fall:
    call itement_rand
    mulss xmm0, [ar_fall_keep]
    mulss xmm0, [rbx + rsi * 4 + E_VX]
    movss [rbx + rsi * 4 + E_VX], xmm0
    inc esi
    cmp esi, 3
    jb .fall
    mov dword [rbx + AR_STUCK], 0
    mov dword [rbx + AR_AIR], 0
    jmp .done
.held:
    inc dword [rbx + AR_TICKS]
    cmp dword [rbx + AR_TICKS], ARROW_GROUND_LIFE
    jge .remove
    cmp dword [rbx + AR_OWNER], -1
    jne .done
    cmp dword [rbx + AR_SHAKE], 0
    jg .done
    cmp dword [p_dead], 0
    jne .done
    movss xmm0, [rbx + E_X]
    subss xmm0, [player_x]
    WITHIN ar_reach, .done
    movss xmm0, [rbx + E_Z]
    subss xmm0, [player_z]
    WITHIN ar_reach, .done
    movss xmm0, [rbx + E_Y]
    subss xmm0, [player_y]
    comiss xmm0, [ar_reach_down]
    jb .done
    comiss xmm0, [ar_reach_up]
    ja .done
    mov ecx, I_ARROW
    mov edx, 1
    xor r8d, r8d
    call inv_add
    test eax, eax
    jnz .done                        ; no room
    mov ecx, S_POP
    call arrow_sound
.remove:
    mov rcx, rbx
    call entity_remove
.done:
    PROC_END
