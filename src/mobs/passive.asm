; Blockcraft ASM - pig and sheep behaviour, and the wandering every mob does
; when it is after nobody. Owner: P19 MOBS. Records: mobs/mobs.inc.
;
;   mobs_wander(rcx mob), once a tick: now and then pick a spot within 6
;       blocks (animals like grass and light, monsters the dark) and walk
;       there; otherwise stand and look about
;   mobs_shear(rcx sheep) -> eax 1 if its fleece came off (1 to 3 light gray
;       cloth, MOB_FLAGS gets MAF_SHORN). Only once.
%include "common.inc"
%include "mobs/mobs.inc"

global mobs_wander, mobs_shear

%define WANDER_CHANCE   80               ; a new goal about every 4 s
%define LOOK_CHANCE     60
%define SPOTS           8
%define GOAL_TICKS      120

section .rdata align=4
pv_zero:      dd 0.0
pv_05:        dd 0.5
pv_09:        dd 0.9
pv_arrived:   dd 0.36                     ; 0.6 blocks, squared
pv_stroll:    dd 0.75                     ; of the walk speed
pv_turn:      dd 0.3
pv_hundredth: dd 0.01

section .text

mobs_shear:
    PROC_BEGIN
    mov rbx, rcx
    xor eax, eax
    test dword [rbx + MOB_FLAGS], MAF_SHORN
    jnz .done
    or dword [rbx + MOB_FLAGS], MAF_SHORN
    mov ecx, 3
    call mobs_rand
    lea r8d, [rax + 1]
    mov rcx, rbx
    mov edx, B_CLOTH_LGRAY
    call mobs_drop
    mov eax, 1
.done:
    PROC_END

mobs_wander:
    ; 0 x, 4 y, 8 z of the mob's block, 12 best score, 16 best x, 20 best z,
    ; 24 spot x, 28 spot z
    PROC_BEGIN 32
    mov rbx, rcx
    cmp dword [rbx + MD_GOAL], 0
    je .none
    ; walk to the goal
    mov eax, [rbx + MD_GOALX]
    sub eax, [world_origin_x]
    cvtsi2ss xmm0, eax
    addss xmm0, [pv_05]
    subss xmm0, [rbx + E_X]
    mov eax, [rbx + MD_GOALZ]
    sub eax, [world_origin_z]
    cvtsi2ss xmm1, eax
    addss xmm1, [pv_05]
    subss xmm1, [rbx + E_Z]
    movss xmm2, xmm0
    mulss xmm2, xmm2
    movss xmm3, xmm1
    mulss xmm3, xmm3
    addss xmm2, xmm3
    comiss xmm2, [pv_arrived]
    jbe .arrived
    dec dword [rbx + MD_GOALT]
    jle .arrived
    call mobs_atan2
    movss [rbx + MD_HEADING], xmm0
    movss xmm1, xmm0
    movss xmm2, [pv_turn]
    mov rcx, rbx
    call mobs_turn
    mov eax, [rbx + E_TYPE]
    lea rcx, [mobs_speed]
    movss xmm0, [rcx + rax * 4 - ET_ZOMBIE * 4]
    mulss xmm0, [pv_stroll]
    movss [rbx + MD_SPEED], xmm0
    mov dword [rbx + E_PITCH], 0
    jmp .done
.arrived:
    mov dword [rbx + MD_GOAL], 0
    jmp .done

.none:
    movss xmm0, [rbx + E_PITCH]
    mulss xmm0, [pv_09]
    movss [rbx + E_PITCH], xmm0
    mov ecx, WANDER_CHANCE
    call mobs_rand
    test eax, eax
    jnz .look

    ; the best of a few spots round about
    movss xmm0, [rbx + E_X]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    mov LV(0), eax
    movss xmm0, [rbx + E_Y]
    addss xmm0, [pv_05]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    mov LV(4), eax
    movss xmm0, [rbx + E_Z]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    mov LV(8), eax
    mov dword LV(12), -1000
    mov esi, SPOTS
.spot:
    mov ecx, 13
    call mobs_rand
    sub eax, 6
    add eax, LV(0)
    mov LV(24), eax
    mov ecx, 13
    call mobs_rand
    sub eax, 6
    add eax, LV(8)
    mov LV(28), eax
    mov ecx, LV(24)
    mov edx, LV(4)
    mov r8d, LV(28)
    call light_level_at
    mov edi, eax
    mov eax, [rbx + E_TYPE]
    cmp eax, ET_PIG
    je .animal
    cmp eax, ET_SHEEP
    je .animal
    neg edi                          ; monsters: the darker the better
    jmp .score
.animal:
    mov ecx, LV(24)
    mov edx, LV(4)
    dec edx
    mov r8d, LV(28)
    call get_block
    cmp eax, B_GRASS
    jne .score
    mov edi, 100                     ; grass underfoot wins
.score:
    cmp edi, LV(12)
    jle .worse
    mov LV(12), edi
    mov eax, LV(24)
    mov LV(16), eax
    mov eax, LV(28)
    mov LV(20), eax
.worse:
    dec esi
    jnz .spot
    mov eax, LV(16)
    mov [rbx + MD_GOALX], eax
    mov eax, LV(20)
    mov [rbx + MD_GOALZ], eax
    mov dword [rbx + MD_GOALT], GOAL_TICKS
    mov dword [rbx + MD_GOAL], 1
    jmp .done

.look:
    mov ecx, LOOK_CHANCE
    call mobs_rand
    test eax, eax
    jnz .done
    mov ecx, 301                     ; turn up to 1.5 radians
    call mobs_rand
    sub eax, 150
    cvtsi2ss xmm0, eax
    mulss xmm0, [pv_hundredth]
    addss xmm0, [rbx + E_YAW]
    movss [rbx + E_YAW], xmm0
    mov ecx, 61
    call mobs_rand
    sub eax, 30
    cvtsi2ss xmm0, eax
    mulss xmm0, [pv_hundredth]
    movss [rbx + E_PITCH], xmm0
.done:
    PROC_END
