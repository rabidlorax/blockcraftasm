; Blockcraft ASM - health, damage, armour, air, fire, food, death, respawn.
; Owner: P11 PLAYER. Damage causes: player/health.inc.
;
; Fixed hooks:
;   player_hurt(ecx hp, edx cause) -> eax hp the hit did: 0 if it did not
;       land (dead, peaceful, still invulnerable), at least 1 if it did, even
;       when the armour soaked all of it
;   player_level_save(rcx buf, edx cap) -> eax bytes
;   player_level_load(rcx buf, edx len)
; For others:
;   player_heal(ecx hp)          up to 20
;   player_ignite(ecx ticks)     set on fire (water puts it out)
;   player_die()                 drop everything, open the death screen
;   player_respawn()             the death screen's button
;   player_respawn_hint (dd)     1: say "press enter" while dead; the real
;                                death screen sets it to 0
;   player_eat                   IR_USE of every food item (installed here)
%include "common.inc"
%include "player/health.inc"

global player_hurt, player_level_save, player_level_load
global player_heal, player_ignite, player_die, player_respawn, player_eat
global player_respawn_hint, player_state_reset

%define PLAYER_BYTES    16
%define EYE_HEIGHT      1.62
%define HURT_TIME       10               ; ticks of the hurt flash and tilt
%define INVULN_TIME     20               ; the first half blocks equal hits
%define DROWN_AT        -20              ; air at which the water bites
%define DROWN_DAMAGE    2
%define LAVA_BURN       600              ; ticks of burning after lava
%define FIRE_BURN       300              ; ... after fire
%define REGEN_TICKS     20               ; peaceful: 1 hp per second

INIT player_health_init
TICK player_health_tick

section .rdata align=16
f_eye:          dd EYE_HEIGHT
f_one:          dd 1.0
f_zero:         dd 0.0
f_ninth:        dd 0.11111111
f_body_h:       dd 1.8
f_body_hw:      dd 0.299
s_notch:        db "Notch", 0
s_respawn:      db "PRESS ENTER TO RESPAWN", 0

section .data
align 4
player_respawn_hint: dd 1

section .bss
last_hurt:      resd 1                   ; damage of the hit that is still fresh
armor_rem:      resd 1                   ; 25ths of damage carried over
regen_timer:    resd 1

section .text

; ---------------------------------------------------------------- setup
player_health_init:
    PROC_BEGIN
    lea rbx, [player_eat]
    mov esi, I_FIRST
.item:
    ITM_ROW rdi, rsi
    test byte [rdi + IR_FLAGS], IF_FOOD
    jz .next
    mov [rdi + IR_USE], rbx
.next:
    inc esi
    cmp esi, I_LAST
    jbe .item
    PROC_END

; forget the passing state (new world, respawn, load). leaf: eax
player_state_reset:
    xor eax, eax
    mov [p_fire], eax
    mov [p_fall], eax
    mov [p_hurt], eax
    mov [p_invuln], eax
    mov [p_death_ticks], eax
    mov [last_hurt], eax
    mov [armor_rem], eax
    mov [regen_timer], eax
    ret

; ---------------------------------------------------------------- damage
player_hurt:
    PROC_BEGIN
    mov ebx, ecx                     ; hp
    mov r12d, edx                    ; cause
    cmp dword [p_dead], 0
    jne .none
    test ebx, ebx
    jle .none
    ; mob damage follows the difficulty
    cmp r12d, HURT_CREEPER
    ja .timed
    mov eax, [opt_difficulty]
    test eax, eax
    jz .none
    cmp eax, 1
    jne .not_easy
    mov ecx, ebx
    shr ecx, 1
    inc ecx
    cmp ecx, ebx
    cmovl ebx, ecx
    jmp .timed
.not_easy:
    cmp eax, 3
    jne .timed
    lea ebx, [rbx + rbx * 2]
    shr ebx, 1
.timed:
    mov r13d, ebx                    ; damage to apply
    cmp dword [p_invuln], INVULN_TIME / 2
    jle .fresh
    cmp ebx, [last_hurt]             ; only the excess of a harder hit counts
    jle .none
    sub r13d, [last_hurt]
    mov [last_hurt], ebx
    jmp .armour
.fresh:
    mov [last_hurt], ebx
    mov dword [p_invuln], INVULN_TIME
    mov dword [p_hurt], HURT_TIME
    mov ecx, S_HURT
    call sound_play_ui
.armour:
    call inv_armor_points
    mov r14d, eax
    test eax, eax
    jz .apply
    mov ecx, r13d
    call inv_armor_wear
    mov eax, 25                      ; each point takes 4 percent
    sub eax, r14d
    imul eax, r13d
    add eax, [armor_rem]
    xor edx, edx
    mov ecx, 25
    div ecx
    mov [armor_rem], edx
    mov r13d, eax
.apply:
    sub [p_health], r13d
    jg .alive
    call player_die
.alive:
    mov eax, r13d
    test eax, eax
    jnz .done
    mov eax, 1
    jmp .done
.none:
    xor eax, eax
.done:
    PROC_END

; add ecx hp, never above 20
player_heal:
    cmp dword [p_dead], 0
    jne .done
    mov eax, [p_health]
    add eax, ecx
    mov ecx, PLAYER_HEALTH
    cmp eax, ecx
    cmovg eax, ecx
    mov [p_health], eax
.done:
    ret

; burn for at least ecx ticks
player_ignite:
    cmp dword [p_dead], 0
    jne .done
    cmp ecx, [p_fire]
    jle .done
    mov [p_fire], ecx
.done:
    ret

; ---------------------------------------------------------------- food
; IR_USE: rcx = the stack. Eaten at once, even at full health. eax = 1 eaten
player_eat:
    PROC_BEGIN
    cmp dword [p_dead], 0
    jne .no
    mov rbx, rcx
    movzx esi, word [rbx + ST_ID]
    cmp esi, I_FIRST
    jb .no
    cmp esi, I_LAST
    ja .no
    ITM_ROW rdi, rsi
    test byte [rdi + IR_FLAGS], IF_FOOD
    jz .no
    mov rcx, rbx
    call view_eat                    ; the hand brings it to the mouth
    movzx ecx, byte [rdi + IR_HEAL]
    call player_heal
    cmp esi, I_STEW
    jne .gone
    mov rcx, rbx                     ; the bowl stays
    mov edx, I_BOWL
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    jmp .eaten
.gone:
    mov rcx, rbx
    mov edx, 1
    call inv_take
.eaten:
    mov ecx, S_EAT
    call sound_play_ui
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; ---------------------------------------------------------------- death
player_die:
    PROC_BEGIN
    cmp dword [p_dead], 0
    jne .done
    mov dword [p_health], 0
    mov dword [p_dead], 1
    mov dword [p_death_ticks], 0
    mov dword [p_fire], 0
    mov dword [p_fall], 0
    mov dword [p_air], PLAYER_AIR
    call ui_close_all                ; grid and cursor go back first
    call inv_drop_all
    lea rcx, [p_name]
    lea rdx, [s_notch]
    call str_equal
    test eax, eax
    jz .screen
    mov eax, [player_x]
    mov [itement_pos], eax
    movss xmm0, [player_y]
    addss xmm0, [f_one]
    movss [itement_pos + 4], xmm0
    mov eax, [player_z]
    mov [itement_pos + 8], eax
    mov ecx, I_APPLE
    mov edx, 1
    xor r8d, r8d
    call itement_spawn
.screen:
    lea rcx, [screen_death]
    call ui_open
.done:
    PROC_END

; full health, nothing carried, back at the world spawn
player_respawn:
    PROC_BEGIN
    cmp dword [p_dead], 0
    je .done
    call player_state_reset
    mov dword [p_dead], 0
    mov dword [p_health], PLAYER_HEALTH
    mov dword [p_air], PLAYER_AIR
    lea rax, [screen_death]
    cmp [ui_screen], rax
    jne .place
    call ui_close
.place:
    call player_place_at_spawn
.done:
    PROC_END

; ---------------------------------------------------------------- each tick
; eax bit 0 = the eyes are under water, bit 1 = the head is inside a block
head_check:
    PROC_BEGIN 16
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    movss xmm0, [player_y]
    addss xmm0, [f_eye]
    roundss xmm1, xmm0, 1
    cvttss2si r13d, xmm1
    subss xmm0, xmm1
    movss LV(0), xmm0                ; height of the eyes in their cell
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si r14d, xmm0
    add r14d, [world_origin_z]
    xor ebx, ebx
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    mov esi, eax
    lea rcx, [blk_flags]
    mov eax, [rcx + rsi * 4]
    test eax, BF_WATER
    jz .solid
    mov ecx, r12d
    lea edx, [r13 + 1]
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_WATER
    jnz .under
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_data
    cmp eax, 8
    jae .under                       ; falling water fills the cell
    mov ecx, 8
    sub ecx, eax
    cvtsi2ss xmm0, ecx
    mulss xmm0, [f_ninth]            ; surface height
    comiss xmm0, LV(0)
    jbe .done
.under:
    or ebx, 1
    jmp .done
.solid:
    and eax, BF_SOLID | BF_OPAQUE
    cmp eax, BF_SOLID | BF_OPAQUE
    jne .done
    lea rcx, [blk_shape]
    cmp byte [rcx + rsi], SH_CUBE
    jne .done
    or ebx, 2
.done:
    mov eax, ebx
    PROC_END

player_health_tick:
    PROC_BEGIN
    cmp dword [p_dead], 0
    je .alive
    inc dword [p_death_ticks]
    cmp dword [ui_depth], 0          ; a world loaded while dead
    jne .dead_hint
    lea rcx, [screen_death]
    call ui_open
.dead_hint:
    cmp dword [player_respawn_hint], 0
    je .done
    mov eax, [p_death_ticks]
    xor edx, edx
    mov ecx, 40
    div ecx
    cmp edx, 20
    jne .done
    lea rcx, [s_respawn]
    call show_message
    jmp .done
.alive:
    cmp dword [p_health], 0
    jg .timers
    call player_die
    jmp .done
.timers:
    cmp dword [p_hurt], 0
    jle .no_hurt
    dec dword [p_hurt]
.no_hurt:
    cmp dword [p_invuln], 0
    jle .no_invuln
    dec dword [p_invuln]
.no_invuln:
    ; peaceful heals
    cmp dword [opt_difficulty], 0
    jne .no_regen
    cmp dword [p_health], PLAYER_HEALTH
    jge .no_regen
    inc dword [regen_timer]
    cmp dword [regen_timer], REGEN_TICKS
    jl .no_regen
    mov dword [regen_timer], 0
    inc dword [p_health]
.no_regen:
    ; breathing
    call head_check
    mov ebx, eax
    test ebx, 1
    jz .breathe
    dec dword [p_air]
    cmp dword [p_air], DROWN_AT
    jg .not_drowning
    mov dword [p_air], 0
    mov ecx, DROWN_DAMAGE
    mov edx, HURT_DROWN
    call player_hurt
    jmp .not_drowning
.breathe:
    mov dword [p_air], PLAYER_AIR
.not_drowning:
    test ebx, 2
    jz .contact
    mov ecx, 1
    mov edx, HURT_SUFFOCATE
    call player_hurt                 ; the invulnerable time spaces the hits
.contact:
    xorps xmm0, xmm0
    movss xmm1, [f_body_h]
    movss xmm2, [f_body_hw]
    call player_body_touch
    mov ebx, eax
    test ebx, 1                      ; water puts fire out
    jz .dry
    mov dword [p_fire], 0
.dry:
    test ebx, 4
    jz .no_fire
    mov ecx, FIRE_BURN
    call player_ignite
    mov ecx, 1
    mov edx, HURT_FIRE
    call player_hurt
.no_fire:
    test ebx, 2
    jz .no_lava
    mov ecx, LAVA_BURN
    call player_ignite
    mov ecx, 1                       ; one hp a hit: the old lava bug
    mov edx, HURT_LAVA
    call player_hurt
.no_lava:
    cmp dword [p_fire], 0
    jle .done
    mov eax, [p_fire]
    xor edx, edx
    mov ecx, 20
    div ecx
    test edx, edx
    jnz .burn_on
    mov ecx, 1
    mov edx, HURT_BURN
    call player_hurt
.burn_on:
    cmp dword [p_fire], 0            ; dying put it out
    jle .done
    dec dword [p_fire]
.done:
    PROC_END

; ---------------------------------------------------------------- level.dat
; health, air, fire ticks, fall distance
player_level_save:
    xor eax, eax
    cmp edx, PLAYER_BYTES
    jb .done
    mov eax, [p_health]
    mov [rcx], eax
    mov eax, [p_air]
    mov [rcx + 4], eax
    mov eax, [p_fire]
    mov [rcx + 8], eax
    mov eax, [p_fall]
    mov [rcx + 12], eax
    mov eax, PLAYER_BYTES
.done:
    ret

player_level_load:
    PROC_BEGIN
    cmp edx, PLAYER_BYTES
    jb .done
    mov rbx, rcx
    call player_state_reset
    call player_motion_reset
    mov eax, [rbx]
    mov ecx, PLAYER_HEALTH
    cmp eax, ecx
    cmovg eax, ecx
    mov [p_health], eax
    mov ecx, [rbx + 4]
    mov edx, PLAYER_AIR
    cmp ecx, edx
    cmovg ecx, edx
    mov [p_air], ecx
    mov ecx, [rbx + 8]
    mov [p_fire], ecx
    mov ecx, [rbx + 12]
    mov [p_fall], ecx
    xor ecx, ecx
    test eax, eax
    setle cl
    mov [p_dead], ecx                ; saved while dead: still dead
.done:
    PROC_END
