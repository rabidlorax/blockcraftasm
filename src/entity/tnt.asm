; Blockcraft ASM - primed TNT entity (ET_TNT): 4 s flashing fuse, falls.
; Owner: P14 FIRETNT. Record layout: tntdata.inc.
;
; TNT is primed by hitting the block (BR_HIT), by fire eating it (fire.asm)
; and by a blast (explosion.asm, with a short fuse).
;   tnt_spawn(ecx x, edx y, r8d z, r9d fuse) -> rax entity or 0: a primed TNT
;       in that cell (absolute); the block is not touched
;   tnt_prime(ecx x, edx y, r8d z, r9d fuse) -> eax 1 if the TNT block there
;       became a primed one
;   tnt_flash(rcx entity) -> eax whiteness 0..205 (of 256) for the renderer
%include "common.inc"
%include "entity/tntdata.inc"

global tnt_spawn, tnt_prime, tnt_flash

INIT tnt_init

section .rdata align=4
tn_half:        dd 0.5
tn_gravity:     dd 0.04
tn_drag:        dd 0.98
tn_ground:      dd 0.7
tn_up:          dd 0.2
tn_side:        dd 0.02
tn_angle:       dd 0.0015339808          ; 2 pi / 4096
tn_void:        dd -64.0
tn_smoke_y:     dd 1.0

section .text

tnt_init:
    PROC_BEGIN
    mov rax, [ety_rows_ptr]
    lea rcx, [tnt_tick]
    mov [rax + ET_TNT * ETY_SIZE + ETY_TICK], rcx
    mov ecx, B_TNT
    mov edx, BR_HIT
    lea r8, [tnt_hit]
    call blk_set_cb
    PROC_END

tnt_spawn:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    mov ecx, ET_TNT
    call entity_spawn
    test rax, rax
    jz .done
    mov rbx, rax
    mov eax, r12d
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    addss xmm1, [tn_half]
    cvtsi2ss xmm2, r13d
    mov eax, r14d
    sub eax, [world_origin_z]
    cvtsi2ss xmm3, eax
    addss xmm3, [tn_half]
    mov rcx, rbx
    call entity_set_pos
    ; a small hop in a random direction
    mov ecx, 4096
    call fire_rand
    cvtsi2ss xmm0, eax
    mulss xmm0, [tn_angle]
    call math_sincos
    mulss xmm0, [tn_side]
    mulss xmm1, [tn_side]
    xorps xmm2, xmm2
    subss xmm2, xmm0
    movss [rbx + E_VX], xmm2
    xorps xmm2, xmm2
    subss xmm2, xmm1
    movss [rbx + E_VZ], xmm2
    mov eax, [tn_up]
    mov [rbx + E_VY], eax
    mov [rbx + TNT_FUSE], r15d
    cmp r15d, TNT_FUSE_TICKS / 2
    jl .quiet                        ; chain priming makes no hiss
    mov ecx, S_FUSE
    movss xmm1, [rbx + E_X]
    movss xmm2, [rbx + E_Y]
    movss xmm3, [rbx + E_Z]
    call sound_play
.quiet:
    mov rax, rbx
.done:
    PROC_END

tnt_prime:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    call get_block
    cmp eax, B_TNT
    jne .no
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, r15d
    call tnt_spawn
    test rax, rax
    jz .no                           ; no free entity: the block stays
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    xor r9d, r9d
    call set_block
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; BR_HIT
tnt_hit:
    mov r9d, TNT_FUSE_TICKS
    jmp tnt_prime

tnt_flash:
    mov eax, [rcx + TNT_FUSE]
    xor edx, edx
    test eax, eax
    cmovs eax, edx
    mov r8d, eax
    mov r9d, 5
    div r9d
    test eax, 1                      ; white every other quarter second
    jnz .dark
    mov eax, 100
    sub eax, r8d
    js .dark
    imul eax, eax, 205
    xor edx, edx
    mov r9d, 100
    div r9d
    ret
.dark:
    xor eax, eax
    ret

tnt_tick:
    PROC_BEGIN
    mov rbx, rcx
    movss xmm0, [rbx + E_X]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, [rbx + E_Z]
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call world_is_loaded
    test eax, eax
    jz .done                         ; frozen until its chunk is there
    movss xmm0, [rbx + E_Y]
    comiss xmm0, [tn_void]
    jb .remove
    movss xmm0, [rbx + E_VY]
    subss xmm0, [tn_gravity]
    movss [rbx + E_VY], xmm0
    mov rcx, rbx
    movss xmm1, [rbx + E_VX]
    movss xmm2, [rbx + E_VY]
    movss xmm3, [rbx + E_VZ]
    call entity_move
    movss xmm1, [tn_drag]
    movss xmm0, [rbx + E_VY]
    mulss xmm0, xmm1
    movss [rbx + E_VY], xmm0
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .drag
    mulss xmm1, [tn_ground]
.drag:
    movss xmm0, [rbx + E_VX]
    mulss xmm0, xmm1
    movss [rbx + E_VX], xmm0
    movss xmm0, [rbx + E_VZ]
    mulss xmm0, xmm1
    movss [rbx + E_VZ], xmm0
    dec dword [rbx + TNT_FUSE]
    jg .smoke
    mov rcx, rbx
    call entity_remove
    movss xmm1, [rbx + E_X]
    movss xmm2, [rbx + E_H]
    mulss xmm2, [tn_half]
    addss xmm2, [rbx + E_Y]
    movss xmm3, [rbx + E_Z]
    mov ecx, TNT_POWER
    call explode
    jmp .done
.smoke:
    mov ecx, PK_SMOKE
    movss xmm1, [rbx + E_X]
    movss xmm2, [rbx + E_Y]
    addss xmm2, [tn_smoke_y]
    movss xmm3, [rbx + E_Z]
    call particle_spawn
    jmp .done
.remove:
    mov rcx, rbx
    call entity_remove
.done:
    PROC_END
