; Blockcraft ASM - particles: block pieces, flame, smoke, splash, bubble,
; explosion, lava pop, water spray. Owner: P17 ENTRENDER.
; The interface (kinds, particle_spawn, what is made here by itself) is in
; render/entrender.inc. Particles live and move per game tick (20/s) and are
; drawn between their last two positions as small camera-facing squares.
;
; Fixed hooks: render_particles(), particles_rebase(ecx dx, edx dz),
;   particle_spawn(ecx kind, xmm1 x, xmm2 y, xmm3 z)
%include "common.inc"
%include "entity/entdata.inc"
%include "render/entrender.inc"

global render_particles, particles_rebase, particle_spawn
global particles_clear, particle_tick, particles, particle_count

INIT pr_install
TICK particle_tick

%define PR_X         0
%define PR_Y         4
%define PR_Z         8
%define PR_PX        12
%define PR_PY        16
%define PR_PZ        20
%define PR_VX        24                  ; blocks per tick
%define PR_VY        28
%define PR_VZ        32
%define PR_SIZE      36                  ; half size in blocks
%define PR_GRAV      40                  ; taken off VY every tick
%define PR_DRAG      44
%define PR_AGE       48                  ; dd ticks
%define PR_LIFE      52                  ; dd
%define PR_KIND      56                  ; db PK_*
%define PR_TILE      57                  ; db atlas tile
%define PR_FRAME     58                  ; db 8x8 frame, 255 = by age
%define PR_FLAGS     59                  ; db PF_*
%define PR_U         60                  ; db corner of a block piece's texels
%define PR_V         61
%define PR_LUM       62                  ; dw brightness 0..256
%define PR_BYTES     64

%define PF_COLLIDE   1                   ; stopped by solid blocks
%define PF_BRIGHT    2                   ; shines by itself
%define PF_WATER     4                   ; gone outside water
%define PF_SPLAT     8                   ; may vanish on the ground

%define PART_MAX     2048
%define DISPLAY_TRIES 1000               ; blocks near the player looked at per tick
%define TILE_FLAME   250
%define TILE_SMOKE   251
%define TILE_BLAST   252
%define TILE_DROPS   253
%define TILE_LAVA    254
%define TILE_SPRAY   255

; per kind: life base and extra, size low and range, gravity, drag, tile,
; frame, flags
%macro KIND 9
    dd %1, %2, %3, %4, %5, %6
    db %7, %8, %9, 0
%endmacro
%define KD_LIFE      0
%define KD_EXTRA     4
%define KD_SIZE      8
%define KD_RANGE     12
%define KD_GRAV      16
%define KD_DRAG      20
%define KD_TILE      24
%define KD_FRAME     25
%define KD_FLAGS     26
%define KD_BYTES     28

section .rdata align=4
pr_kinds:
    KIND 0.0, 0.0,  0.0, 0.0,    0.0,    1.0,   0, 0, 0
    KIND 4.0, 0.0,  0.05, 0.05,  0.04,   0.98,  0, 0, PF_COLLIDE      ; break
    KIND 4.0, 0.0,  0.03, 0.03,  0.04,   0.98,  0, 0, PF_COLLIDE      ; hit
    KIND 8.0, 4.0,  0.08, 0.05,  0.0,    0.96,  TILE_FLAME, 255, PF_BRIGHT
    KIND 8.0, 0.0,  0.08, 0.05,  -0.004, 0.96,  TILE_SMOKE, 255, PF_COLLIDE
    KIND 20.0, 0.0, 0.22, 0.12,  -0.004, 0.96,  TILE_SMOKE, 255, PF_COLLIDE
    KIND 8.0, 0.0,  0.035, 0.03, -0.002, 0.85,  TILE_DROPS, 0, PF_WATER
    KIND 8.0, 0.0,  0.05, 0.03,  0.04,   0.98,  TILE_DROPS, 1, PF_COLLIDE | PF_SPLAT
    KIND 16.0, 2.0, 0.25, 0.3,   -0.004, 0.9,   TILE_BLAST, 255, 0
    KIND 16.0, 2.0, 0.15, 0.2,   -0.004, 0.9,   TILE_BLAST, 255, 0
    KIND 16.0, 0.0, 0.08, 0.07,  0.03,   0.999, TILE_LAVA, 255, PF_BRIGHT | PF_COLLIDE
    KIND 8.0, 0.0,  0.05, 0.03,  0.04,   0.98,  TILE_SPRAY, 0, PF_COLLIDE | PF_SPLAT

pr_inv24:     dd 5.9604645e-8
pr_half:      dd 0.5
pr_one:       dd 1.0
pr_two:       dd 2.0
pr_zero:      dd 0.0
pr_p01:       dd 0.01
pr_p02:       dd 0.02
pr_p04:       dd 0.04
pr_p05:       dd 0.05
pr_p08:       dd 0.08
pr_p1:        dd 0.1
pr_p12:       dd 0.12
pr_p15:       dd 0.15
pr_p2:        dd 0.2
pr_p25:       dd 0.25
pr_p3:        dd 0.3
pr_p375:      dd 0.375
pr_p4:        dd 0.4
pr_p5:        dd 0.5
pr_p52:       dd 0.52
pr_p6:        dd 0.6
pr_p7:        dd 0.7
pr_p72:       dd 0.72
pr_p8:        dd 0.8
pr_p9:        dd 0.9
pr_p3125:     dd 0.3125
pr_p6875:     dd 0.6875
pr_p003:      dd 0.003
pr_p125:      dd 0.125
pr_p9_2:      dd 0.9                     ; flame height on a wall torch
pr_1p4:       dd 1.4
pr_1p62:      dd 1.62
pr_4:         dd 4.0
pr_n3:        dd -3.0                    ; falling this fast makes a splash
pr_far:       dd 4096.0                  ; 64 blocks, squared
pr_huge:      dd 1.0e30

section .data
align 4
pr_state:     dd 0x6C8E9CF5              ; particles have their own random numbers

section .bss
alignb 16
particles:      resb PART_MAX * PR_BYTES
particle_count: resd 1
pr_seed:        resd 1                   ; the world the particles belong to
pr_time:        resd 1
pr_pwet:        resd 1                   ; the player was in water
pr_euid:        resd ENT_MAX             ; whose wet flag it is
pr_ewet:        resb ENT_MAX

section .text

; xmm0 = random float in [0, 1). leaf: eax edx xmm0
pr_rand:
    mov eax, [pr_state]
    mov edx, eax
    shl edx, 13
    xor eax, edx
    mov edx, eax
    shr edx, 17
    xor eax, edx
    mov edx, eax
    shl edx, 5
    xor eax, edx
    mov [pr_state], eax
    shr eax, 8
    cvtsi2ss xmm0, eax
    mulss xmm0, [pr_inv24]
    ret

; xmm0 = random in [-1, 1). leaf: eax edx xmm0
pr_signed:
    call pr_rand
    addss xmm0, xmm0
    subss xmm0, [pr_one]
    ret

particles_clear:
    mov dword [particle_count], 0
    mov dword [hud_particle_count], 0
    ret

; INIT: breaking and mining (player/interact.asm) tell the particles
pr_install:
    lea rax, [pr_break_fx]
    mov [interact_break_fx], rax
    lea rax, [pr_hit_fx]
    mov [interact_hit_fx], rax
    ret

; the origin moved by (ecx, edx) blocks
particles_rebase:
    cvtsi2ss xmm1, ecx
    cvtsi2ss xmm2, edx
    lea rax, [particles]
    mov ecx, [particle_count]
.next:
    test ecx, ecx
    jz .done
    movss xmm0, [rax + PR_X]
    subss xmm0, xmm1
    movss [rax + PR_X], xmm0
    movss xmm0, [rax + PR_PX]
    subss xmm0, xmm1
    movss [rax + PR_PX], xmm0
    movss xmm0, [rax + PR_Z]
    subss xmm0, xmm2
    movss [rax + PR_Z], xmm0
    movss xmm0, [rax + PR_PZ]
    subss xmm0, xmm2
    movss [rax + PR_PZ], xmm0
    add rax, PR_BYTES
    dec ecx
    jmp .next
.done:
    ret

; ================================================================ queries
; eax = id of the block at the relative point (xmm0, xmm1, xmm2)
pr_block_at:
    sub rsp, 8
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    roundss xmm1, xmm1, 1
    cvttss2si edx, xmm1
    roundss xmm2, xmm2, 1
    cvttss2si r8d, xmm2
    add r8d, [world_origin_z]
    call get_block
    add rsp, 8
    ret

; eax = flags of that block
pr_flags_at:
    sub rsp, 40
    call pr_block_at
    lea rcx, [blk_flags]
    mov eax, [rcx + rax * 4]
    add rsp, 40
    ret

; ================================================================ one particle
; rax = a new particle of kind ecx at (xmm6, xmm7, xmm8), at rest, with its
; kind's life, size and look; 0 if there is no room
pr_new:
    PROC_BEGIN
    mov r12d, ecx
    mov eax, [particle_count]
    cmp eax, PART_MAX
    jae .full
    mov ecx, eax
    shl ecx, 6
    lea rbx, [particles]
    add rbx, rcx
    inc eax
    mov [particle_count], eax
    mov [hud_particle_count], eax
    mov rdi, rbx
    xor eax, eax
    mov ecx, PR_BYTES / 8
    rep stosq
    imul eax, r12d, KD_BYTES
    lea rsi, [pr_kinds]
    add rsi, rax
    mov [rbx + PR_KIND], r12b
    movss [rbx + PR_X], xmm6
    movss [rbx + PR_PX], xmm6
    movss [rbx + PR_Y], xmm7
    movss [rbx + PR_PY], xmm7
    movss [rbx + PR_Z], xmm8
    movss [rbx + PR_PZ], xmm8
    mov eax, [rsi + KD_GRAV]
    mov [rbx + PR_GRAV], eax
    mov eax, [rsi + KD_DRAG]
    mov [rbx + PR_DRAG], eax
    mov al, [rsi + KD_TILE]
    mov [rbx + PR_TILE], al
    mov al, [rsi + KD_FRAME]
    mov [rbx + PR_FRAME], al
    mov al, [rsi + KD_FLAGS]
    mov [rbx + PR_FLAGS], al
    ; life = base / (random * 0.8 + 0.2) + extra; pieces 0.9 + 0.1
    call pr_rand
    cmp r12d, PK_HIT
    ja .long
    mulss xmm0, [pr_p9]
    addss xmm0, [pr_p1]
    jmp .divide
.long:
    mulss xmm0, [pr_p8]
    addss xmm0, [pr_p2]
.divide:
    movss xmm1, [rsi + KD_LIFE]
    divss xmm1, xmm0
    addss xmm1, [rsi + KD_EXTRA]
    cvttss2si eax, xmm1
    mov [rbx + PR_LIFE], eax
    call pr_rand
    mulss xmm0, [rsi + KD_RANGE]
    addss xmm0, [rsi + KD_SIZE]
    movss [rbx + PR_SIZE], xmm0
    movss xmm0, xmm6
    movss xmm1, xmm7
    movss xmm2, xmm8
    call ent_light_at
    mov [rbx + PR_LUM], ax
    mov rax, rbx
    jmp .done
.full:
    xor eax, eax
.done:
    PROC_END

; random velocity: x, z within +-xmm0, y = xmm1 + random * xmm2 (xmm9..11 free)
pr_throw:
    sub rsp, 8
    movss xmm9, xmm0
    movss xmm10, xmm1
    movss xmm11, xmm2
    call pr_signed
    mulss xmm0, xmm9
    movss [rbx + PR_VX], xmm0
    call pr_signed
    mulss xmm0, xmm9
    movss [rbx + PR_VZ], xmm0
    call pr_rand
    mulss xmm0, xmm11
    addss xmm0, xmm10
    movss [rbx + PR_VY], xmm0
    add rsp, 8
    ret

; give piece rbx a random 4x4 corner of tile eax
pr_piece_texels:
    sub rsp, 8
    mov [rbx + PR_TILE], al
    call pr_rand
    mulss xmm0, [pr_4]
    cvttss2si eax, xmm0
    lea eax, [rax + rax * 2]
    mov [rbx + PR_U], al
    call pr_rand
    mulss xmm0, [pr_4]
    cvttss2si eax, xmm0
    lea eax, [rax + rax * 2]
    mov [rbx + PR_V], al
    add rsp, 8
    ret

; ================================================================ spawning
particle_spawn:
    PROC_BEGIN 144                   ; 0 saved xmm, 96 centre, 112 velocity
    SAVE_XMM 6, 0
    movss LV(96), xmm1
    movss LV(100), xmm2
    movss LV(104), xmm3
    movss xmm6, xmm1
    movss xmm7, xmm2
    movss xmm8, xmm3
    mov r12d, ecx
    and r12d, 255                    ; kind
    mov r13d, ecx
    shr r13d, 8
    and r13d, 255                    ; block id
    mov r14d, ecx
    shr r14d, 16
    and r14d, 15                     ; face
    cmp r12d, PK_BREAK
    je .break
    cmp r12d, PK_HIT
    je .hit
    cmp r12d, PK_SPLASH
    je .splash
    cmp r12d, PK_EXPLOSION
    je .explosion
    cmp r12d, PK_COUNT
    jae .done
    test r12d, r12d
    jz .done
    ; ---- a single particle
    mov ecx, r12d
    call pr_new
    test rax, rax
    jz .done
    mov rbx, rax
    cmp r12d, PK_FLAME
    jne .not_flame
    movss xmm0, [pr_p003]
    movss xmm1, [pr_p003]
    xorps xmm2, xmm2
    jmp .throw
.not_flame:
    cmp r12d, PK_LAVAPOP
    jne .not_lava
    movss xmm0, [pr_p08]
    movss xmm1, [pr_p05]
    movss xmm2, [pr_p4]
    jmp .throw
.not_lava:
    cmp r12d, PK_SPRAY
    jne .not_spray
    movss xmm0, [pr_p04]
    movss xmm1, [pr_p05]
    movss xmm2, [pr_p05]
    jmp .throw
.not_spray:
    cmp r12d, PK_BUBBLE
    jne .not_bubble
    movss xmm0, [pr_p02]
    movss xmm1, [pr_p01]
    movss xmm2, [pr_p02]
    jmp .throw
.not_bubble:
    movss xmm0, [pr_p01]             ; smoke and puffs drift up
    movss xmm1, [pr_p01]
    movss xmm2, [pr_p02]
    cmp r12d, PK_PUFF
    jne .throw
    movss xmm0, [pr_p05]
.throw:
    call pr_throw
    jmp .done

    ; ---- 4 x 4 x 4 pieces of the block, flying apart
.break:
    test r13d, r13d
    jz .done
    xor r15d, r15d                   ; piece
.piece:
    ; offset from the centre: ((i + 0.5) / 4) - 0.5
    mov eax, r15d
    and eax, 3
    cvtsi2ss xmm0, eax
    mulss xmm0, [pr_p25]
    subss xmm0, [pr_p375]
    movss LV(112), xmm0
    mov eax, r15d
    shr eax, 2
    and eax, 3
    cvtsi2ss xmm0, eax
    mulss xmm0, [pr_p25]
    subss xmm0, [pr_p375]
    movss LV(116), xmm0
    mov eax, r15d
    shr eax, 4
    cvtsi2ss xmm0, eax
    mulss xmm0, [pr_p25]
    subss xmm0, [pr_p375]
    movss LV(120), xmm0
    movss xmm6, LV(96)
    addss xmm6, LV(112)
    movss xmm7, LV(100)
    addss xmm7, LV(116)
    movss xmm8, LV(104)
    addss xmm8, LV(120)
    mov ecx, PK_BREAK
    call pr_new
    test rax, rax
    jz .done
    mov rbx, rax
    ; outwards and a little up
%assign k 0
%rep 3
    call pr_signed
    mulss xmm0, [pr_p05]
    movss xmm1, LV(112 + k * 4)
    mulss xmm1, [pr_p2]
    addss xmm0, xmm1
    movss [rbx + PR_VX + k * 4], xmm0
%assign k k + 1
%endrep
    movss xmm0, [rbx + PR_VY]
    addss xmm0, [pr_p1]
    movss [rbx + PR_VY], xmm0
    lea rax, [blk_tiles]
    movzx eax, byte [rax + r13 * 4 + 2]
    call pr_piece_texels
    inc r15d
    cmp r15d, 64
    jb .piece
    jmp .done

    ; ---- one chip off a face (0 -y, 1 +y, 2 -z, 3 +z, 4 -x, 5 +x)
.hit:
    test r13d, r13d
    jz .done
%assign k 0
%rep 3
    call pr_signed
    mulss xmm0, [pr_p4]
    addss xmm0, LV(96 + k * 4)
    movss LV(112 + k * 4), xmm0
%assign k k + 1
%endrep
    mov eax, r14d
    cmp eax, 5
    ja .done
    shr eax, 1                       ; 0 y, 1 z, 2 x
    mov ecx, 1
    cmp eax, 0
    je .axis
    mov ecx, 2
    cmp eax, 1
    je .axis
    xor ecx, ecx
.axis:
    movss xmm0, [pr_p6]
    test r14d, 1
    jnz .outward
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, xmm1
.outward:
    addss xmm0, LV(96 + rcx * 4)
    movss LV(112 + rcx * 4), xmm0
    movss xmm6, LV(112)
    movss xmm7, LV(116)
    movss xmm8, LV(120)
    mov ecx, PK_HIT
    call pr_new
    test rax, rax
    jz .done
    mov rbx, rax
    movss xmm0, [pr_p02]
    movss xmm1, [pr_p01]
    movss xmm2, [pr_p02]
    call pr_throw
    lea rax, [blk_tiles]
    movzx eax, byte [rax + r13 * 4 + 2]
    call pr_piece_texels
    jmp .done

    ; ---- drops thrown up from a water surface
.splash:
    mov r15d, 8
.drop:
    call pr_signed
    mulss xmm0, [pr_p3]
    movss xmm6, LV(96)
    addss xmm6, xmm0
    call pr_signed
    mulss xmm0, [pr_p3]
    movss xmm8, LV(104)
    addss xmm8, xmm0
    movss xmm7, LV(100)
    mov ecx, PK_SPLASH
    call pr_new
    test rax, rax
    jz .done
    mov rbx, rax
    test r15d, 1
    jz .frame
    mov byte [rbx + PR_FRAME], 3
.frame:
    movss xmm0, [pr_p1]
    movss xmm1, [pr_p1]
    movss xmm2, [pr_p2]
    call pr_throw
    dec r15d
    jnz .drop
    jmp .done

    ; ---- a burst: fire balls and smoke thrown outwards
.explosion:
    mov r15d, 48
.ball:
%assign k 0
%rep 3
    call pr_signed
    mulss xmm0, [pr_1p4]
    movss LV(112 + k * 4), xmm0
%assign k k + 1
%endrep
    movss xmm6, LV(96)
    addss xmm6, LV(112)
    movss xmm7, LV(100)
    addss xmm7, LV(116)
    movss xmm8, LV(104)
    addss xmm8, LV(120)
    mov ecx, PK_EXPLOSION
    test r15d, 3
    jnz .new_ball
    mov ecx, PK_BIGSMOKE
.new_ball:
    call pr_new
    test rax, rax
    jz .done
    mov rbx, rax
%assign k 0
%rep 3
    movss xmm0, LV(112 + k * 4)
    mulss xmm0, [pr_p12]
    movss [rbx + PR_VX + k * 4], xmm0
%assign k k + 1
%endrep
    dec r15d
    jnz .ball
.done:
    RESTORE_XMM 6, 0
    PROC_END

; spawn kind ecx at the relative point (xmm0, xmm1, xmm2)
pr_emit:
    sub rsp, 40
    movss xmm3, xmm2
    movss xmm2, xmm1
    movss xmm1, xmm0
    call particle_spawn
    add rsp, 40
    ret

; ================================================================ breaking
; xmm1..3 = the centre of block (ecx, edx, r8d), relative. leaf: eax
pr_centre:
    mov eax, ecx
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    addss xmm1, [pr_p5]
    cvtsi2ss xmm2, edx
    addss xmm2, [pr_p5]
    mov eax, r8d
    sub eax, [world_origin_z]
    cvtsi2ss xmm3, eax
    addss xmm3, [pr_p5]
    ret

; interact_break_fx: block (ecx, edx, r8d) of id | data << 8 (r9d) is gone
pr_break_fx:
    sub rsp, 40
    call pr_centre
    movzx ecx, r9b
    shl ecx, 8
    or ecx, PK_BREAK
    call particle_spawn
    add rsp, 40
    ret

; interact_hit_fx: block (ecx, edx, r8d) is being mined on face r9d. It is
; called four times a second: a few chips each time
pr_hit_fx:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    call get_block
    test eax, eax
    jz .done
    shl eax, 8
    or eax, PK_HIT
    shl r15d, 16
    or r15d, eax                     ; kind
    mov ebx, 4
.chip:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call pr_centre
    mov ecx, r15d
    call particle_spawn
    dec ebx
    jnz .chip
.done:
    PROC_END

; ================================================================ ticking
; move every particle, drop the old ones
pr_update:
    PROC_BEGIN 16
    xor r12d, r12d                   ; index
.next:
    cmp r12d, [particle_count]
    jae .done
    mov eax, r12d
    shl eax, 6
    lea rbx, [particles]
    add rbx, rax
    mov eax, [rbx + PR_AGE]
    inc eax
    mov [rbx + PR_AGE], eax
    cmp eax, [rbx + PR_LIFE]
    jge .remove
    mov eax, [rbx + PR_X]
    mov [rbx + PR_PX], eax
    mov eax, [rbx + PR_Y]
    mov [rbx + PR_PY], eax
    mov eax, [rbx + PR_Z]
    mov [rbx + PR_PZ], eax
    movss xmm0, [rbx + PR_VY]
    subss xmm0, [rbx + PR_GRAV]
    movss [rbx + PR_VY], xmm0
    xor r13d, r13d                   ; on the ground
    xor esi, esi                     ; axis
.axis:
    movss xmm0, [rbx + PR_X + rsi * 4]
    addss xmm0, [rbx + PR_VX + rsi * 4]
    movss LV(0), xmm0
    test byte [rbx + PR_FLAGS], PF_COLLIDE
    jz .free
    movss xmm0, [rbx + PR_X]
    movss xmm1, [rbx + PR_Y]
    movss xmm2, [rbx + PR_Z]
    cmp esi, 1
    jb .try_x
    je .try_y
    movss xmm2, LV(0)
    jmp .try
.try_x:
    movss xmm0, LV(0)
    jmp .try
.try_y:
    movss xmm1, LV(0)
.try:
    call pr_flags_at
    test eax, BF_SOLID
    jz .free
    cmp esi, 1
    jne .stop
    movss xmm0, [rbx + PR_VY]
    comiss xmm0, [pr_zero]
    ja .stop
    mov r13d, 1
.stop:
    mov dword [rbx + PR_VX + rsi * 4], 0
    jmp .axis_next
.free:
    mov eax, LV(0)
    mov [rbx + PR_X + rsi * 4], eax
.axis_next:
    inc esi
    cmp esi, 3
    jb .axis
%assign k 0
%rep 3
    movss xmm0, [rbx + PR_VX + k * 4]
    mulss xmm0, [rbx + PR_DRAG]
    movss [rbx + PR_VX + k * 4], xmm0
%assign k k + 1
%endrep
    test r13d, r13d
    jz .air
    movss xmm0, [rbx + PR_VX]
    mulss xmm0, [pr_p7]
    movss [rbx + PR_VX], xmm0
    movss xmm0, [rbx + PR_VZ]
    mulss xmm0, [pr_p7]
    movss [rbx + PR_VZ], xmm0
    test byte [rbx + PR_FLAGS], PF_SPLAT
    jz .air
    call pr_rand
    comiss xmm0, [pr_p5]
    jb .remove
.air:
    test byte [rbx + PR_FLAGS], PF_WATER
    jz .lit
    movss xmm0, [rbx + PR_X]
    movss xmm1, [rbx + PR_Y]
    movss xmm2, [rbx + PR_Z]
    call pr_flags_at
    test eax, BF_WATER
    jz .remove
.lit:
    test dword [rbx + PR_AGE], 3
    jnz .keep
    movss xmm0, [rbx + PR_X]
    movss xmm1, [rbx + PR_Y]
    movss xmm2, [rbx + PR_Z]
    call ent_light_at
    mov [rbx + PR_LUM], ax
.keep:
    inc r12d
    jmp .next
.remove:
    ; the last one takes its place
    mov eax, [particle_count]
    dec eax
    mov [particle_count], eax
    shl eax, 6
    lea rdx, [particles]
    add rdx, rax
    mov rcx, rbx
    mov r8d, PR_BYTES
    call mem_copy
    jmp .next
.done:
    PROC_END

; ================================================================ the world
; blocks near the player now and then give off flames, smoke, pops and spray
pr_display:
    PROC_BEGIN 64                    ; 0 centre x y z, 16 point, 32 count
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    mov LV(0), eax
    movss xmm0, [player_y]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    mov LV(4), eax
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    mov LV(8), eax
    mov dword LV(32), DISPLAY_TRIES
.try:
    ; offsets rand(16) - rand(16), most of them near the player
    call pr_next
    mov ecx, eax
    and ecx, 15
    mov edx, eax
    shr edx, 4
    and edx, 15
    sub ecx, edx
    add ecx, LV(0)
    mov r12d, ecx                    ; x
    mov ecx, eax
    shr ecx, 8
    and ecx, 15
    mov edx, eax
    shr edx, 12
    and edx, 15
    sub ecx, edx
    add ecx, LV(4)
    mov r13d, ecx                    ; y
    mov ecx, eax
    shr ecx, 16
    and ecx, 15
    shr eax, 20
    and eax, 15
    sub ecx, eax
    add ecx, LV(8)
    mov r14d, ecx                    ; z
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    mov r15d, eax
    cmp eax, B_TORCH
    je .torch
    cmp eax, B_FURNACE_LIT
    je .furnace
    cmp eax, B_LAVA
    je .lava
    cmp eax, B_LAVA_FLOW
    je .lava
    cmp eax, B_FIRE
    je .fire
    cmp eax, B_WATER_FLOW
    je .water
.next:
    dec dword LV(32)
    jnz .try
    jmp .done

    ; the corner of the cell, relative
.cell:
    mov eax, r12d
    sub eax, [world_origin_x]
    cvtsi2ss xmm0, eax
    cvtsi2ss xmm1, r13d
    mov eax, r14d
    sub eax, [world_origin_z]
    cvtsi2ss xmm2, eax
    movss LV(16 + 8), xmm0           ; + 8: the return address
    movss LV(20 + 8), xmm1
    movss LV(24 + 8), xmm2
    ret

.torch:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_data
    mov esi, eax
    call .cell
    ; the tip of the post: standing, or leaning off the wall (data 2..5)
    movss xmm0, [pr_p5]
    movss xmm1, [pr_p72]
    movss xmm2, [pr_p5]
    cmp esi, 2
    jb .tip
    cmp esi, 5
    ja .tip
    movss xmm1, [pr_p9_2]
    cmp esi, 2
    jne .t3
    movss xmm2, [pr_p6875]
    jmp .tip
.t3:
    cmp esi, 3
    jne .t4
    movss xmm2, [pr_p3125]
    jmp .tip
.t4:
    cmp esi, 4
    jne .t5
    movss xmm0, [pr_p6875]
    jmp .tip
.t5:
    movss xmm0, [pr_p3125]
.tip:
    addss xmm0, LV(16)
    addss xmm1, LV(20)
    addss xmm2, LV(24)
    movss LV(16), xmm0
    movss LV(20), xmm1
    movss LV(24), xmm2
    mov ecx, PK_SMOKE
    call pr_emit
    movss xmm0, LV(16)
    movss xmm1, LV(20)
    movss xmm2, LV(24)
    mov ecx, PK_FLAME
    call pr_emit
    jmp .next

.furnace:
    ; the front as the ray caster picks it: data 2..5, else away from walls
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_data
    cmp eax, 2
    jb .walls
    cmp eax, 5
    jbe .front
.walls:
    mov esi, 3                       ; +z
    xor edi, edi                     ; bit k = opaque on -z, +z, -x, +x
    xor ebx, ebx
.wall:
    lea rax, [pr_sides]
    movsx ecx, byte [rax + rbx * 2]
    movsx r8d, byte [rax + rbx * 2 + 1]
    add ecx, r12d
    mov edx, r13d
    add r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_OPAQUE
    jz .open_side
    bts edi, ebx
.open_side:
    inc ebx
    cmp ebx, 4
    jb .wall
    test edi, 1
    jnz .east_west
    test edi, 2
    jz .east_west
    mov esi, 2
.east_west:
    mov eax, edi
    shr eax, 2
    and eax, 3                       ; bit 0 west, bit 1 east
    mov ecx, 5
    cmp eax, 1
    je .side_front
    mov ecx, 4
    cmp eax, 2
    jne .have_front
.side_front:
    mov esi, ecx
.have_front:
    mov eax, esi
.front:
    mov esi, eax                     ; 2 -z, 3 +z, 4 -x, 5 +x
    call .cell
    call pr_signed
    mulss xmm0, [pr_p3]
    addss xmm0, [pr_p5]
    movss xmm3, xmm0                 ; along the face
    call pr_rand
    mulss xmm0, [pr_p375]
    addss xmm0, LV(20)
    movss LV(20), xmm0
    movss xmm1, [pr_p52]
    cmp esi, 2
    je .low_side
    cmp esi, 4
    je .low_side
    jmp .out_side
.low_side:
    xorps xmm1, xmm1
    subss xmm1, [pr_p52]
.out_side:
    addss xmm1, [pr_p5]              ; across the face
    cmp esi, 4
    jae .on_x
    addss xmm3, LV(16)
    movss LV(16), xmm3
    addss xmm1, LV(24)
    movss LV(24), xmm1
    jmp .mouth
.on_x:
    addss xmm1, LV(16)
    movss LV(16), xmm1
    addss xmm3, LV(24)
    movss LV(24), xmm3
.mouth:
    movss xmm0, LV(16)
    movss xmm1, LV(20)
    movss xmm2, LV(24)
    mov ecx, PK_SMOKE
    call pr_emit
    movss xmm0, LV(16)
    movss xmm1, LV(20)
    movss xmm2, LV(24)
    mov ecx, PK_FLAME
    call pr_emit
    jmp .next

.lava:
    call pr_next
    xor edx, edx
    mov ecx, 100
    div ecx
    test edx, edx
    jnz .next
    mov ecx, r12d
    lea edx, [r13 + 1]
    mov r8d, r14d
    call get_block
    test eax, eax
    jnz .next
    call .cell
    call pr_rand
    addss xmm0, LV(16)
    movss LV(16), xmm0
    call pr_rand
    addss xmm0, LV(24)
    movss xmm2, xmm0
    movss xmm0, LV(16)
    movss xmm1, LV(20)
    addss xmm1, [pr_one]
    mov ecx, PK_LAVAPOP
    call pr_emit
    jmp .next

.fire:
    call .cell
    call pr_rand
    addss xmm0, LV(16)
    movss LV(16), xmm0
    call pr_rand
    mulss xmm0, [pr_p5]
    addss xmm0, [pr_p5]
    addss xmm0, LV(20)
    movss LV(20), xmm0
    call pr_rand
    addss xmm0, LV(24)
    movss xmm2, xmm0
    movss xmm0, LV(16)
    movss xmm1, LV(20)
    mov ecx, PK_BIGSMOKE
    call pr_emit
    jmp .next

.water:
    ; spray where water falls on something, or runs along an open edge
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_data
    mov esi, eax
    cmp eax, 8
    jb .edge
    mov ecx, r12d
    lea edx, [r13 - 1]
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_WATER
    jnz .next
    call .cell
    call pr_rand
    addss xmm0, LV(16)
    movss LV(16), xmm0
    call pr_rand
    addss xmm0, LV(24)
    movss xmm2, xmm0
    movss xmm0, LV(16)
    movss xmm1, LV(20)
    addss xmm1, [pr_p15]
    mov ecx, PK_SPRAY
    call pr_emit
    jmp .next
.edge:
    test esi, esi
    jz .next
    call pr_next
    test eax, 7
    jnz .next
    shr eax, 8
    and eax, 3
    lea rcx, [pr_sides]
    movsx ebx, byte [rcx + rax * 2]
    movsx edi, byte [rcx + rax * 2 + 1]
    lea ecx, [r12 + rbx]
    mov edx, r13d
    lea r8d, [r14 + rdi]
    call get_block
    test eax, eax
    jnz .next
    call .cell
    ; on that edge of the cell
    cvtsi2ss xmm0, ebx
    mulss xmm0, [pr_p5]
    addss xmm0, [pr_p5]
    addss xmm0, LV(16)
    cvtsi2ss xmm2, edi
    mulss xmm2, [pr_p5]
    addss xmm2, [pr_p5]
    addss xmm2, LV(24)
    movss xmm1, LV(20)
    addss xmm1, [pr_p7]
    mov ecx, PK_SPRAY
    call pr_emit
    jmp .next
.done:
    PROC_END

section .rdata
pr_sides:     db 0, -1,  0, 1,  -1, 0,  1, 0     ; (dx, dz): -z +z -x +x
section .text

; eax = 32 random bits. leaf: eax edx
pr_next:
    mov eax, [pr_state]
    mov edx, eax
    shl edx, 13
    xor eax, edx
    mov edx, eax
    shr edx, 17
    xor eax, edx
    mov edx, eax
    shl edx, 5
    xor eax, edx
    mov [pr_state], eax
    ret

; ================================================================ entities
; splashes, bubble trails and the puffs of a dying mob
pr_entities:
    PROC_BEGIN 32
    lea rbx, [entities]
    xor esi, esi
.entity:
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .next
    movss xmm0, [rbx + E_X]
    movss xmm1, [rbx + E_Y]
    addss xmm1, [pr_p2]
    movss xmm2, [rbx + E_Z]
    call pr_flags_at
    xor edi, edi
    test eax, BF_WATER
    setnz dil                        ; in water now
    lea rcx, [pr_euid]
    lea rdx, [pr_ewet]
    mov eax, [rbx + E_UID]
    cmp [rcx + rsi * 4], eax
    jne .fresh
    cmp byte [rdx + rsi], 0
    jne .seen
    test edi, edi
    jz .seen
    ; it fell in
    movss xmm0, [rbx + E_PY]
    subss xmm0, [rbx + E_Y]
    comiss xmm0, [pr_p08]
    jb .seen
    movss xmm0, [rbx + E_X]
    movss xmm1, [rbx + E_Y]
    addss xmm1, [pr_p2]
    roundss xmm1, xmm1, 1
    addss xmm1, [pr_p9]
    movss xmm2, [rbx + E_Z]
    mov ecx, PK_SPLASH
    call pr_emit
.seen:
    lea rdx, [pr_ewet]
    mov [rdx + rsi], dil
    jmp .arrow
.fresh:
    mov [rcx + rsi * 4], eax
    mov [rdx + rsi], dil
.arrow:
    cmp dword [rbx + E_TYPE], ET_ARROW
    jne .dying
    test edi, edi
    jz .next
    cmp dword [rbx + AR_STUCK], 0
    jne .next
    movss xmm0, [rbx + E_X]
    movss xmm1, [rbx + E_Y]
    movss xmm2, [rbx + E_Z]
    mov ecx, PK_BUBBLE
    call pr_emit
    jmp .next
.dying:
    mov eax, [rbx + E_TYPE]
    sub eax, ET_ZOMBIE
    cmp eax, ET_GIANT - ET_ZOMBIE
    ja .next
    cmp dword [rbx + E_DEATH], 19
    jne .next
    mov dword LV(0), 20
.puff:
    call pr_signed
    mulss xmm0, [rbx + E_HW]
    addss xmm0, [rbx + E_X]
    movss LV(4), xmm0
    call pr_rand
    mulss xmm0, [rbx + E_H]
    addss xmm0, [rbx + E_Y]
    movss LV(8), xmm0
    call pr_signed
    mulss xmm0, [rbx + E_HW]
    addss xmm0, [rbx + E_Z]
    movss xmm2, xmm0
    movss xmm0, LV(4)
    movss xmm1, LV(8)
    mov ecx, PK_PUFF
    call pr_emit
    dec dword LV(0)
    jnz .puff
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .entity
    PROC_END

; the player: splash on falling into water, bubbles while drowning
pr_player:
    PROC_BEGIN 32
    cmp dword [p_dead], 0
    jne .done
    movss xmm0, [player_x]
    movss xmm1, [player_y]
    addss xmm1, [pr_p4]
    movss xmm2, [player_z]
    call pr_flags_at
    xor ebx, ebx
    test eax, BF_WATER
    setnz bl
    mov eax, [pr_pwet]
    mov [pr_pwet], ebx
    cmp ebx, eax
    jle .no_splash
    movss xmm0, [vel_y]
    comiss xmm0, [pr_n3]
    ja .no_splash
    movss xmm0, [player_x]
    movss xmm1, [player_y]
    addss xmm1, [pr_p4]
    roundss xmm1, xmm1, 1
    addss xmm1, [pr_p9]
    movss xmm2, [player_z]
    mov ecx, PK_SPLASH
    call pr_emit
.no_splash:
    cmp dword [p_air], 0
    jg .done
    mov rax, [tick_count]
    xor edx, edx
    mov ecx, 20
    div rcx
    test edx, edx
    jnz .done
    movss xmm0, [player_x]
    movss xmm1, [player_y]
    addss xmm1, [pr_1p62]
    movss xmm2, [player_z]
    call pr_flags_at
    test eax, BF_WATER
    jz .done
    mov dword LV(0), 8
.bubble:
    call pr_signed
    mulss xmm0, [pr_p4]
    addss xmm0, [player_x]
    movss LV(4), xmm0
    call pr_signed
    mulss xmm0, [pr_p3]
    addss xmm0, [player_y]
    addss xmm0, [pr_1p4]
    movss LV(8), xmm0
    call pr_signed
    mulss xmm0, [pr_p4]
    addss xmm0, [player_z]
    movss xmm2, xmm0
    movss xmm0, LV(4)
    movss xmm1, LV(8)
    mov ecx, PK_BUBBLE
    call pr_emit
    dec dword LV(0)
    jnz .bubble
.done:
    PROC_END

; TICK
particle_tick:
    PROC_BEGIN
    ; a new world starts without particles
    mov eax, [world_seed]
    cmp eax, [pr_seed]
    jne .reset
    mov eax, [world_time]
    cmp eax, [pr_time]
    jae .same
.reset:
    call particles_clear
    mov dword [pr_pwet], 1           ; no splash for starting in water
.same:
    mov eax, [world_seed]
    mov [pr_seed], eax
    mov eax, [world_time]
    mov [pr_time], eax
    call pr_update
    call pr_display
    call pr_entities
    call pr_player
    mov eax, [particle_count]
    mov [hud_particle_count], eax
    PROC_END

; ================================================================ drawing
render_particles:
    PROC_BEGIN 112                   ; 0 SP record, 64 position, 80 age / life
    cmp dword [particle_count], 0
    je .done
    call ent_camera_setup
    xor r12d, r12d
.next:
    cmp r12d, [particle_count]
    jae .done
    mov eax, r12d
    shl eax, 6
    lea rbx, [particles]
    add rbx, rax
%assign k 0
%rep 3
    movss xmm0, [rbx + PR_X + k * 4]
    subss xmm0, [rbx + PR_PX + k * 4]
    mulss xmm0, [ent_partial]
    addss xmm0, [rbx + PR_PX + k * 4]
    movss LV(64 + k * 4), xmm0
%assign k k + 1
%endrep
    movss xmm0, LV(64)
    subss xmm0, [cam_x]
    movss xmm1, LV(72)
    subss xmm1, [cam_z]
    mulss xmm0, xmm0
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [pr_far]
    ja .skip
    movss xmm0, LV(64)
    movss xmm1, LV(68)
    movss xmm2, LV(72)
    call ent_env_at
    ; bubbles are seen through the water surface from above
    test byte [rbx + PR_FLAGS], PF_WATER
    jz .no_surface
    cmp dword [render_eye_medium], 0
    jne .no_surface
    mov eax, [pr_huge]
    mov [ent_water_y], eax
    mov dword [ent_water_on], 1
.no_surface:
    mov eax, LV(64)
    mov LV(SP_X), eax
    mov eax, LV(68)
    mov LV(SP_Y), eax
    mov eax, LV(72)
    mov LV(SP_Z), eax
    mov eax, 256
    test byte [rbx + PR_FLAGS], PF_BRIGHT
    jnz .lum
    movzx eax, word [rbx + PR_LUM]
.lum:
    cmp byte [rbx + PR_KIND], PK_HIT
    ja .whole
    ; a piece of a block: a bit darker, a 4x4 corner of its tile
    imul eax, eax, 154
    shr eax, 8
    mov LV(SP_LUM), eax
    movzx eax, byte [rbx + PR_TILE]
    shl eax, 8
    movzx ecx, byte [rbx + PR_V]
    shl ecx, 4
    add eax, ecx
    movzx ecx, byte [rbx + PR_U]
    add eax, ecx
    mov ecx, 4
    jmp .texels
.whole:
    mov LV(SP_LUM), eax
    movzx ecx, byte [rbx + PR_FRAME]
    cmp ecx, 255
    jne .frame
    mov eax, [rbx + PR_AGE]
    shl eax, 2
    xor edx, edx
    mov ecx, [rbx + PR_LIFE]
    test ecx, ecx
    jz .skip
    div ecx
    mov ecx, 3
    cmp eax, ecx
    cmova eax, ecx
    mov ecx, eax
.frame:
    ; frame f at column (f & 1) * 8, row (f >> 1) * 8
    mov edx, ecx
    shr edx, 1
    shl edx, 7                       ; 8 rows of 16
    and ecx, 1
    lea ecx, [rdx + rcx * 8]
    movzx eax, byte [rbx + PR_TILE]
    shl eax, 8
    add eax, ecx
    mov ecx, 8
.texels:
    mov LV(SP_W), ecx
    mov LV(SP_H), ecx
    mov dword LV(SP_STRIDE), 16
    lea rdx, [tiles]
    lea rax, [rdx + rax * 4]
    mov LV(SP_PTR), rax
    ; flames and lava shrink as they burn out
    movss xmm0, [rbx + PR_SIZE]
    movzx eax, byte [rbx + PR_KIND]
    cmp eax, PK_FLAME
    je .shrink
    cmp eax, PK_LAVAPOP
    jne .sized
.shrink:
    cvtsi2ss xmm1, dword [rbx + PR_AGE]
    cvtsi2ss xmm2, dword [rbx + PR_LIFE]
    maxss xmm2, [pr_one]
    divss xmm1, xmm2
    mulss xmm1, xmm1
    mulss xmm1, [pr_p5]
    movss xmm2, [pr_one]
    subss xmm2, xmm1
    mulss xmm0, xmm2
.sized:
    movss LV(SP_HW), xmm0
    movss LV(SP_HH), xmm0
    lea rcx, LV(0)
    call ent_sprite
.skip:
    inc r12d
    jmp .next
.done:
    PROC_END
