; Blockcraft ASM - player movement and spawning. Owner: P11 PLAYER.
; 120 Hz fixed-step physics: walk, jump, swim, ladders, step-up, currents,
; fall distance. No sprint, sneak or flight.
; Positions are relative to the world origin; block lookups add
; world_origin_x / world_origin_z. Velocities are blocks per second.
;
; Fixed hooks: player_spawn(), player_update(xmm0 = frame seconds)
; For others:
;   player_push(xmm0, xmm1, xmm2 = x, y, z blocks per tick)  explosions
;   player_knockback(xmm0 x, xmm1 z = where the blow came from)  mob attacks
;   player_body_touch(xmm0 y lo, xmm1 y hi above the feet, xmm2 half width)
;       -> eax bit 0 water, bit 1 lava, bit 2 fire
;   player_place_at_spawn()      go to spawn_x/y/z, up to free space
;   player_find_beach() -> eax   look for the seed's beach (needs no chunks)
;   player_spawn_centre()        player_spawn without the beach: on the grass
;                                at (0, 0), where the tests build
%include "common.inc"
%include "player/health.inc"

global player_spawn, player_update, physics_step, player_push
global player_knockback, player_body_touch, player_place_at_spawn
global player_motion_reset, player_find_beach, player_spawn_centre

%define STEP_SOUND_DIST 1.8              ; blocks walked per footstep
%define SWIM_STEPS      96               ; 0.8 s of 120 Hz steps
%define BEACH_RINGS     13               ; chunks searched around the centre

section .rdata align=16
f_zero:       dd 0.0
f_one:        dd 1.0
f_half:       dd 0.5
f_halfwidth:  dd 0.3                 ; player is 0.6 x 1.8 x 0.6
f_height:     dd 1.8
f_waist:      dd 0.4
f_chest:      dd 1.4
f_shrunk_hw:  dd 0.299
f_head_in:    dd 1.799
f_edge:       dd 0.001
f_ninth:      dd 0.11111111
f_tiny:       dd 0.0001
f_epsilon:    dd 0.00000001
f_dt:         dd 0.0083333333
f_tps:        dd 20.0
f_walk:       dd 4.3
f_swim:       dd 2.0
f_wade_lava:  dd 1.0
; horizontal: share of the way to the wanted speed per step
f_k_ground:   dd 0.125
f_k_air:      dd 0.042
f_k_water:    dd 0.045
f_k_lava:     dd 0.1
; faster than any walk means something threw the player: only the friction
; of the old game slows that (0.546 a tick on the ground, 0.91 in the air)
f_thrown_sq:  dd 21.16               ; 4.6 blocks a second, squared
f_k_thrown:   dd 0.096
f_k_thrown_air: dd 0.016
; vertical: 0.08 a tick and 0.98 drag, cut into 6 steps
f_jump:       dd 9.1                 ; a bit more than 1.25 blocks high
f_gravity:    dd 0.264384
f_drag:       dd 0.996639
f_water_v:    dd 1.8                 ; sinking, or rising with jump held
f_kv_water:   dd 0.036
f_lava_v:     dd 0.8
f_kv_lava:    dd 0.1
f_water_hop:  dd 6.0                 ; out of the water over an edge
f_climb_up:   dd 2.35
f_climb_down: dd -3.0
f_current:    dd 0.046667            ; 0.014 blocks/tick per tick, per step
f_step_up:    dd 0.51
f_step_down:  dd -0.51
f_step_slack: dd 0.01
f_fall_safe:  dd 3.01                ; 3 blocks, and rounding
f_land_loud:  dd 0.7
f_stride:     dd STEP_SOUND_DIST
f_swim_speed: dd 1.0
f_knock:      dd 8.0
f_under:      dd 0.2
f_world_top:  dd 126.0
f_spawn_yaw:  dd 0.8
f_spawn_pit:  dd -0.2

section .bss
alignb 16
shore_buf:    resb CHUNKBUF_SIZE     ; scratch chunk for the beach search
phys_accum:   resd 1
step_dist:    resd 1
climb_dist:   resd 1
swim_steps:   resd 1
was_water:    resd 1                 ; -1 unknown (no splash)
on_ladder:    resd 1
found_x:      resd 1
found_y:      resd 1
found_z:      resd 1

section .text

; floor of [player coordinate + offset] + origin into a register
%macro CELL_OF 5                     ; reg, source, op, offset, origin or 0
    movss xmm0, [%2]
    %3 xmm0, [%4]
    roundss xmm0, xmm0, 1
    cvttss2si %1, xmm0
    %ifnidn %5, 0
    add %1, [%5]
    %endif
%endmacro

; move along axis ecx by xmm0; eax = 1 if stopped
move_axis:
    sub rsp, 40
    mov edx, ecx
    movaps xmm3, xmm0
    lea rcx, [player_x]
    movss xmm1, [f_halfwidth]
    movss xmm2, [f_height]
    call phys_move_axis
    add rsp, 40
    ret

; ---------------------------------------------------------------- touching
player_body_touch:
    xor r9d, r9d
    ; fall through

; as player_body_touch; r9 = 0, or 3 floats that get the water's push added
body_scan:
    PROC_BEGIN 64                    ; 0 lowest height, 4 found, 8 x0, 12 x1,
    mov r15, r9                      ; 16 y0, 20 y1, 24 z0, 28 z1
    movss xmm3, [player_y]
    addss xmm3, xmm0
    movss LV(0), xmm3
    roundss xmm3, xmm3, 1
    cvttss2si eax, xmm3
    mov LV(16), eax
    movss xmm3, [player_y]
    addss xmm3, xmm1
    roundss xmm3, xmm3, 1
    cvttss2si eax, xmm3
    mov LV(20), eax
    movss xmm3, [player_x]
    movaps xmm4, xmm3
    subss xmm3, xmm2
    addss xmm4, xmm2
    roundss xmm3, xmm3, 1
    roundss xmm4, xmm4, 1
    cvttss2si eax, xmm3
    add eax, [world_origin_x]
    mov LV(8), eax
    cvttss2si eax, xmm4
    add eax, [world_origin_x]
    mov LV(12), eax
    movss xmm3, [player_z]
    movaps xmm4, xmm3
    subss xmm3, xmm2
    addss xmm4, xmm2
    roundss xmm3, xmm3, 1
    roundss xmm4, xmm4, 1
    cvttss2si eax, xmm3
    add eax, [world_origin_z]
    mov LV(24), eax
    cvttss2si eax, xmm4
    add eax, [world_origin_z]
    mov LV(28), eax
    mov dword LV(4), 0
    mov r12d, LV(8)
.x:
    mov r13d, LV(16)
.y:
    mov r14d, LV(24)
.z:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    cmp eax, B_FIRE
    jne .liquid
    or dword LV(4), 4
    jmp .next
.liquid:
    lea rcx, [blk_flags]
    mov ebx, [rcx + rax * 4]
    test ebx, BF_LIQUID
    jz .next
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_data
    mov ecx, 9                       ; falling liquid fills the cell
    cmp eax, 8
    jae .height
    mov ecx, 8
    sub ecx, eax
.height:
    cvtsi2ss xmm0, ecx
    mulss xmm0, [f_ninth]
    cvtsi2ss xmm1, r13d
    addss xmm0, xmm1
    comiss xmm0, LV(0)
    jbe .next                        ; below the part asked about
    test ebx, BF_LAVA
    jz .water
    or dword LV(4), 2
    jmp .next
.water:
    or dword LV(4), 1
    test r15, r15
    jz .next
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call fluids_flow_at
    addss xmm0, [r15]
    movss [r15], xmm0
    addss xmm1, [r15 + 4]
    movss [r15 + 4], xmm1
    addss xmm2, [r15 + 8]
    movss [r15 + 8], xmm2
.next:
    inc r14d
    cmp r14d, LV(28)
    jle .z
    inc r13d
    cmp r13d, LV(20)
    jle .y
    inc r12d
    cmp r12d, LV(12)
    jle .x
    mov eax, LV(4)
    PROC_END

; eax = 1 if a ladder is in any cell the body passes through
climb_check:
    PROC_BEGIN
    CELL_OF r12d, player_x, addss, f_zero, world_origin_x
    CELL_OF r14d, player_z, addss, f_zero, world_origin_z
    CELL_OF r13d, player_y, addss, f_edge, 0
    CELL_OF r15d, player_y, addss, f_head_in, 0
.cell:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_CLIMB
    jnz .yes
    inc r13d
    cmp r13d, r15d
    jle .cell
    xor eax, eax
    jmp .done
.yes:
    mov eax, 1
.done:
    PROC_END

; the sound of the ground under the feet
step_sound:
    PROC_BEGIN
    CELL_OF ecx, player_x, addss, f_zero, world_origin_x
    CELL_OF edx, player_y, subss, f_under, 0
    CELL_OF r8d, player_z, addss, f_zero, world_origin_z
    call get_block
    test eax, eax
    jz .done
    BLK_ROW rax, rax
    movzx ecx, byte [rax + BR_MAT]
    cmp ecx, MAT_NONE
    jae .done
    add ecx, S_STEP
    call sound_play_ui
.done:
    PROC_END

; ---------------------------------------------------------------- one step
; advance the player by 1/120 s
physics_step:
    ; 0 cos, 4 sin, 8 touching, 12 jump held, 16 old x y z, 28 dx, 32 dz,
    ; 36 blocked axes, 40 plain result x y z, 52 its distance, 56 blocked
    ; axes after stepping, 60 was on ground, 64 y before, 68 push x y z,
    ; 80 dy
    PROC_BEGIN 96
    mov dword LV(68), 0
    mov dword LV(72), 0
    mov dword LV(76), 0
    movss xmm0, [f_waist]
    movss xmm1, [f_chest]
    movss xmm2, [f_shrunk_hw]
    lea r9, LV(68)
    call body_scan
    mov LV(8), eax
    mov ecx, eax
    and ecx, 1
    mov [in_water], ecx
    shr eax, 1
    and eax, 1
    mov [in_lava], eax
    call climb_check
    mov [on_ladder], eax

    ; ------------------------------------------ the keys
    xor r12d, r12d                   ; forward
    xor r13d, r13d                   ; right
    mov dword LV(12), 0
    cmp dword [p_dead], 0
    jne .no_keys
    lea rsi, [keys]
    movzx eax, byte [keybind + 0]
    movzx r12d, byte [rsi + rax]
    movzx eax, byte [keybind + 2]
    movzx ecx, byte [rsi + rax]
    sub r12d, ecx
    movzx eax, byte [keybind + 3]
    movzx r13d, byte [rsi + rax]
    movzx eax, byte [keybind + 1]
    movzx ecx, byte [rsi + rax]
    sub r13d, ecx
    movzx eax, byte [keybind + 4]
    movzx eax, byte [rsi + rax]
    mov LV(12), eax
.no_keys:
    cvtsi2ss xmm0, r12d
    cvtsi2ss xmm1, r13d
    fld dword [yaw]
    fsincos
    fstp dword LV(0)
    fstp dword LV(4)
    movaps xmm2, xmm0
    mulss xmm2, LV(4)
    movaps xmm3, xmm1
    mulss xmm3, LV(0)
    subss xmm2, xmm3                 ; wanted x
    movaps xmm3, xmm0
    mulss xmm3, LV(0)
    movaps xmm4, xmm1
    mulss xmm4, LV(4)
    addss xmm3, xmm4                 ; wanted z
    movaps xmm4, xmm2
    mulss xmm4, xmm4
    movaps xmm5, xmm3
    mulss xmm5, xmm5
    addss xmm4, xmm5
    comiss xmm4, [f_tiny]
    jbe .speed
    sqrtss xmm4, xmm4
    divss xmm2, xmm4
    divss xmm3, xmm4
.speed:
    movss xmm4, [f_walk]
    movss xmm5, [f_k_ground]
    cmp dword [in_water], 0
    je .not_water
    movss xmm4, [f_swim]
    movss xmm5, [f_k_water]
    jmp .blend
.not_water:
    cmp dword [in_lava], 0
    je .not_lava
    movss xmm4, [f_wade_lava]
    movss xmm5, [f_k_lava]
    jmp .blend
.not_lava:
    cmp dword [on_ground], 0
    jne .blend
    movss xmm5, [f_k_air]
.blend:
    mov eax, [in_water]
    or eax, [in_lava]
    jnz .steer
    movss xmm0, [vel_x]
    mulss xmm0, xmm0
    movss xmm1, [vel_z]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [f_thrown_sq]
    jbe .steer
    movss xmm5, [f_k_thrown_air]
    cmp dword [on_ground], 0
    je .steer
    movss xmm5, [f_k_thrown]
.steer:
    mulss xmm2, xmm4
    mulss xmm3, xmm4
    subss xmm2, [vel_x]
    mulss xmm2, xmm5
    addss xmm2, [vel_x]
    movss [vel_x], xmm2
    subss xmm3, [vel_z]
    mulss xmm3, xmm5
    addss xmm3, [vel_z]
    movss [vel_z], xmm3

    ; ------------------------------------------ up and down
    cmp dword [in_water], 0
    je .no_water_v
    movss xmm1, [f_water_v]
    movss xmm2, [f_kv_water]
    jmp .liquid_v
.no_water_v:
    cmp dword [in_lava], 0
    je .dry
    movss xmm1, [f_lava_v]
    movss xmm2, [f_kv_lava]
.liquid_v:
    cmp dword LV(12), 0
    jne .toward
    xorps xmm3, xmm3
    subss xmm3, xmm1
    movaps xmm1, xmm3
.toward:
    subss xmm1, [vel_y]
    mulss xmm1, xmm2
    movss xmm0, [vel_y]
    addss xmm0, xmm1
    jmp .ladder
.dry:
    cmp dword LV(12), 0
    je .fall
    cmp dword [on_ground], 0
    je .fall
    movss xmm0, [f_jump]
    jmp .ladder
.fall:
    movss xmm0, [vel_y]
    subss xmm0, [f_gravity]
    mulss xmm0, [f_drag]
.ladder:
    cmp dword [on_ladder], 0
    je .set_vy
    maxss xmm0, [f_climb_down]
    cmp dword LV(12), 0
    je .set_vy
    movss xmm0, [f_climb_up]
.set_vy:
    movss [vel_y], xmm0

    ; ------------------------------------------ currents
    cmp dword [in_water], 0
    je .no_current
    movss xmm0, LV(68)
    mulss xmm0, xmm0
    movss xmm1, LV(72)
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, LV(76)
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [f_tiny]
    jbe .no_current
    sqrtss xmm0, xmm0
    movss xmm3, [f_current]
    divss xmm3, xmm0
    movss xmm0, LV(68)
    mulss xmm0, xmm3
    addss xmm0, [vel_x]
    movss [vel_x], xmm0
    movss xmm0, LV(72)
    mulss xmm0, xmm3
    addss xmm0, [vel_y]
    movss [vel_y], xmm0
    movss xmm0, LV(76)
    mulss xmm0, xmm3
    addss xmm0, [vel_z]
    movss [vel_z], xmm0
.no_current:

    ; ------------------------------------------ sideways, with the step up
    mov eax, [player_x]
    mov LV(16), eax
    mov eax, [player_y]
    mov LV(20), eax
    mov eax, [player_z]
    mov LV(24), eax
    movss xmm0, [vel_x]
    mulss xmm0, [f_dt]
    movss LV(28), xmm0
    movss xmm0, [vel_z]
    mulss xmm0, [f_dt]
    movss LV(32), xmm0
    xor ebx, ebx
    movss xmm0, LV(28)
    xor ecx, ecx
    call move_axis
    or ebx, eax
    movss xmm0, LV(32)
    mov ecx, 2
    call move_axis
    lea ebx, [rbx + rax * 2]
    mov LV(36), ebx
    test ebx, ebx
    jz .sideways_done
    cmp dword [on_ground], 0
    je .sideways_done
    ; blocked on the ground: try again half a block higher
    mov eax, [player_x]
    mov LV(40), eax
    mov eax, [player_y]
    mov LV(44), eax
    mov eax, [player_z]
    mov LV(48), eax
    mov eax, LV(16)
    mov [player_x], eax
    mov eax, LV(20)
    mov [player_y], eax
    mov eax, LV(24)
    mov [player_z], eax
    movss xmm0, [f_step_up]
    mov ecx, 1
    call move_axis
    xor ebx, ebx
    movss xmm0, LV(28)
    xor ecx, ecx
    call move_axis
    or ebx, eax
    movss xmm0, LV(32)
    mov ecx, 2
    call move_axis
    lea ebx, [rbx + rax * 2]
    mov LV(56), ebx
    movss xmm0, [f_step_down]
    mov ecx, 1
    call move_axis
    movss xmm0, LV(40)               ; how far the plain move got
    subss xmm0, LV(16)
    mulss xmm0, xmm0
    movss xmm1, LV(48)
    subss xmm1, LV(24)
    mulss xmm1, xmm1
    addss xmm0, xmm1
    addss xmm0, [f_epsilon]
    movss xmm1, [player_x]
    subss xmm1, LV(16)
    mulss xmm1, xmm1
    movss xmm2, [player_z]
    subss xmm2, LV(24)
    mulss xmm2, xmm2
    addss xmm1, xmm2
    comiss xmm1, xmm0
    jbe .no_step
    movss xmm0, LV(20)
    subss xmm0, [f_step_slack]
    comiss xmm0, [player_y]
    ja .no_step
    mov eax, LV(56)
    mov LV(36), eax
    jmp .sideways_done
.no_step:
    mov eax, LV(40)
    mov [player_x], eax
    mov eax, LV(44)
    mov [player_y], eax
    mov eax, LV(48)
    mov [player_z], eax
.sideways_done:
    mov ebx, LV(36)
    test ebx, 1
    jz .x_free
    mov dword [vel_x], 0
.x_free:
    test ebx, 2
    jz .z_free
    mov dword [vel_z], 0
.z_free:
    test ebx, ebx
    jz .vertical
    cmp dword [on_ladder], 0         ; walking into a ladder climbs it
    je .no_climb
    mov eax, [f_climb_up]
    mov [vel_y], eax
.no_climb:
    mov eax, LV(8)
    test eax, 3
    jz .vertical
    cmp dword LV(12), 0
    je .vertical
    mov eax, [f_water_hop]
    mov [vel_y], eax

    ; ------------------------------------------ up and down
.vertical:
    mov eax, [on_ground]
    mov LV(60), eax
    mov dword [on_ground], 0
    mov eax, [player_y]
    mov LV(64), eax
    movss xmm0, [vel_y]
    mulss xmm0, [f_dt]
    movss LV(80), xmm0
    mov ecx, 1
    call move_axis
    mov ebx, eax                     ; stopped
    test eax, eax
    jz .moved_y
    movss xmm0, [vel_y]
    comiss xmm0, [f_zero]
    ja .bumped_head
    mov dword [on_ground], 1
.bumped_head:
    mov dword [vel_y], 0
.moved_y:

    ; ------------------------------------------ falling
    cmp dword [in_water], 0
    jne .no_fall
    cmp dword [on_ladder], 0
    jne .no_fall
    movss xmm0, LV(64)
    subss xmm0, [player_y]
    comiss xmm0, [f_zero]
    jbe .fall_added
    addss xmm0, [p_fall]
    movss [p_fall], xmm0
.fall_added:
    cmp dword [on_ground], 0
    je .sounds
    movss xmm0, [p_fall]
    comiss xmm0, [f_fall_safe]
    jbe .landed
    xorps xmm0, xmm0
    movss xmm1, [f_waist]
    movss xmm2, [f_shrunk_hw]
    call player_body_touch
    test eax, 1                      ; shallow water breaks the fall
    jnz .no_fall
    movss xmm0, [p_fall]
    subss xmm0, [f_fall_safe]
    roundss xmm0, xmm0, 2            ; up
    cvttss2si ecx, xmm0
    mov edx, HURT_FALL
    call player_hurt
.landed:
    movss xmm0, [p_fall]
    comiss xmm0, [f_land_loud]
    jbe .no_fall
    call step_sound
.no_fall:
    mov dword [p_fall], 0

    ; ------------------------------------------ sounds
.sounds:
    cmp dword [p_dead], 0
    jne .done
    cmp dword [in_water], 0
    je .on_land
    cmp dword [was_water], 0
    jne .splashed
    mov ecx, S_SPLASH
    call sound_play_ui
.splashed:
    movss xmm0, [vel_x]
    mulss xmm0, xmm0
    movss xmm1, [vel_y]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, [vel_z]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [f_swim_speed]
    jbe .done
    inc dword [swim_steps]
    cmp dword [swim_steps], SWIM_STEPS
    jl .done
    mov dword [swim_steps], 0
    mov ecx, S_SWIM
    call sound_play_ui
    jmp .done
.on_land:
    cmp dword [on_ground], 0
    je .climbing
    movss xmm0, [player_x]
    subss xmm0, LV(16)
    mulss xmm0, xmm0
    movss xmm1, [player_z]
    subss xmm1, LV(24)
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    addss xmm0, [step_dist]
    movss [step_dist], xmm0
    comiss xmm0, [f_stride]
    jb .done
    subss xmm0, [f_stride]
    movss [step_dist], xmm0
    call step_sound
    jmp .done
.climbing:
    cmp dword [on_ladder], 0
    je .done
    movss xmm0, [player_y]
    subss xmm0, LV(64)
    mulss xmm0, xmm0
    sqrtss xmm0, xmm0
    addss xmm0, [climb_dist]
    movss [climb_dist], xmm0
    comiss xmm0, [f_one]
    jb .done
    mov dword [climb_dist], 0
    mov ecx, S_STEP + MAT_WOOD
    call sound_play_ui
.done:
    mov eax, [in_water]
    mov [was_water], eax
    PROC_END

; ---------------------------------------------------------------- per frame
player_update:
    PROC_BEGIN 16
    movss LV(0), xmm0
    ; enter or space leaves the death screen after a second
    cmp dword [p_dead], 0
    je .alive
    cmp dword [p_death_ticks], 20
    jl .alive
    lea rax, [screen_death]
    cmp [ui_screen], rax
    jne .alive
    mov al, [pressed + VK_RETURN]
    or al, [pressed + VK_SPACE]
    jz .alive
    call player_respawn
.alive:
    movss xmm0, [phys_accum]
    addss xmm0, LV(0)
    movss [phys_accum], xmm0
.phys:
    movss xmm0, [phys_accum]
    comiss xmm0, [f_dt]
    jb .done
    subss xmm0, [f_dt]
    movss [phys_accum], xmm0
    call physics_step
    jmp .phys
.done:
    PROC_END

; ---------------------------------------------------------------- pushes
; add (xmm0, xmm1, xmm2) blocks per tick. leaf
player_push:
    mulss xmm0, [f_tps]
    addss xmm0, [vel_x]
    movss [vel_x], xmm0
    mulss xmm1, [f_tps]
    addss xmm1, [vel_y]
    movss [vel_y], xmm1
    mulss xmm2, [f_tps]
    addss xmm2, [vel_z]
    movss [vel_z], xmm2
    mov dword [on_ground], 0
    ret

; thrown back and up from the point (xmm0 = x, xmm1 = z). leaf
player_knockback:
    subss xmm0, [player_x]
    subss xmm1, [player_z]
    movaps xmm2, xmm0
    mulss xmm2, xmm2
    movaps xmm3, xmm1
    mulss xmm3, xmm3
    addss xmm2, xmm3
    comiss xmm2, [f_tiny]
    jbe .up
    sqrtss xmm2, xmm2
    movss xmm3, [f_knock]
    divss xmm3, xmm2
    mulss xmm0, xmm3
    mulss xmm1, xmm3
    movss xmm2, [vel_x]
    mulss xmm2, [f_half]
    subss xmm2, xmm0
    movss [vel_x], xmm2
    movss xmm2, [vel_z]
    mulss xmm2, [f_half]
    subss xmm2, xmm1
    movss [vel_z], xmm2
.up:
    movss xmm0, [vel_y]
    mulss xmm0, [f_half]
    addss xmm0, [f_knock]
    minss xmm0, [f_knock]
    movss [vel_y], xmm0
    mov dword [on_ground], 0
    ret

; forget the footstep and splash state. leaf: eax
player_motion_reset:
    xor eax, eax
    mov [step_dist], eax
    mov [climb_dist], eax
    mov [swim_steps], eax
    mov [phys_accum], eax
    mov [on_ladder], eax
    mov dword [was_water], -1
    ret

; ---------------------------------------------------------------- spawning
; stand at spawn_x/y/z, pushed up until the body is free
player_place_at_spawn:
    PROC_BEGIN
    mov ecx, [spawn_x]
    mov edx, [spawn_y]
    mov r8d, [spawn_z]
    call game_teleport
    call chunks_load_sync
.up:
    lea rcx, [player_x]
    movss xmm1, [f_halfwidth]
    movss xmm2, [f_height]
    call phys_box_collides
    test eax, eax
    jz .free
    movss xmm0, [player_y]
    comiss xmm0, [f_world_top]
    ja .free
    addss xmm0, [f_one]
    movss [player_y], xmm0
    jmp .up
.free:
    call player_motion_reset
    xor eax, eax
    mov [on_ground], eax
    mov [target_valid], eax
    PROC_END

; eax = 1 if chunk (ecx, edx) may hold a dry beach: its land is near the sea
; level somewhere
shore_possible:
    PROC_BEGIN                       ; r14d lowest, r15d highest sample
    shl ecx, CHUNK_BITS
    shl edx, CHUNK_BITS
    mov esi, ecx
    mov edi, edx
    mov r14d, 1000
    mov r15d, -1000
    xor ebx, ebx
.sample:
    mov ecx, ebx
    and ecx, 1
    imul ecx, ecx, 9
    lea ecx, [rsi + rcx + 3]
    mov edx, ebx
    shr edx, 1
    imul edx, edx, 9
    lea edx, [rdi + rdx + 3]
    call gen_column_height
    cmp eax, r14d
    cmovl r14d, eax
    cmp eax, r15d
    cmovg r15d, eax
    inc ebx
    cmp ebx, 4
    jb .sample
    xor eax, eax
    cmp r14d, SEA_LEVEL + 1
    jg .done
    cmp r15d, SEA_LEVEL
    jl .done
    mov eax, 1
.done:
    PROC_END

; eax = y and edx = id of the highest block of column (ecx, edx = x, z in the
; scratch chunk), eax = -1 if empty. leaf: rax rdx r8 r9
shore_top:
    shl edx, 4
    or edx, ecx
    lea r9, [shore_buf + CB_BLOCKS]
    mov eax, WORLD_H - 1
.down:
    mov r8d, eax
    shl r8d, 8
    or r8d, edx
    cmp byte [r9 + r8], 0
    jne .found
    dec eax
    jns .down
    xor edx, edx
    ret
.found:
    movzx edx, byte [r9 + r8]
    ret

; eax = 1 if column (ecx, edx) of the scratch chunk is dry land
shore_dry:
    sub rsp, 40
    call shore_top
    test eax, eax
    js .no
    lea rcx, [blk_flags]
    test dword [rcx + rdx * 4], BF_LIQUID
    jnz .no
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    add rsp, 40
    ret

; look through the land of the world seed outward from (0, 0), a ring of
; chunks at a time, for dry sand: found_x/y/z. Nothing needs to be loaded.
; Prefers a spot with land 2 blocks to every side. eax = 1 if found
player_find_beach:
    ; 0 ring, 4 cx, 8 cz, 12 x, 16 z, 20 best distance, 24 best loose
    ; distance, 28 loose x y z, 40 y, 44 chunk x, 48 chunk z
    PROC_BEGIN 64
    mov dword LV(0), 0
    mov dword LV(20), 0x7FFFFFFF
    mov dword LV(24), 0x7FFFFFFF
.ring:
    mov eax, LV(0)
    neg eax
    mov LV(8), eax
.cz:
    mov eax, LV(0)
    neg eax
    mov LV(4), eax
.cx:
    mov eax, LV(4)                   ; only the edge of the ring
    cdq
    xor eax, edx
    sub eax, edx
    mov ecx, eax
    mov eax, LV(8)
    cdq
    xor eax, edx
    sub eax, edx
    cmp eax, ecx
    cmovl eax, ecx
    cmp eax, LV(0)
    jne .next_chunk
    xor ecx, ecx                     ; the search can be long: the loading
    xor edx, edx                     ; screen stays alive
    call chunks_load_report
    mov ecx, LV(4)
    mov edx, LV(8)
    call shore_possible
    test eax, eax
    jz .next_chunk
    lea rdi, [shore_buf]
    mov ecx, (CB_LIGHT - CB_BLOCKS) / 8
    xor eax, eax
    rep stosq
    lea rcx, [shore_buf]
    mov edx, LV(4)
    mov r8d, LV(8)
    call gen_chunk
    mov eax, LV(4)
    shl eax, CHUNK_BITS
    mov LV(44), eax
    mov eax, LV(8)
    shl eax, CHUNK_BITS
    mov LV(48), eax
    mov dword LV(16), 2
.z:
    mov dword LV(12), 2
.x:
    mov ecx, LV(12)
    mov edx, LV(16)
    call shore_top
    cmp edx, B_SAND
    jne .next_column
    cmp eax, SEA_LEVEL
    jl .next_column
    mov LV(40), eax
    ; squared distance from the world centre
    mov ebx, LV(44)
    add ebx, LV(12)
    imul ebx, ebx
    mov eax, LV(48)
    add eax, LV(16)
    imul eax, eax
    add ebx, eax
    ; land on all four sides?
    mov ecx, LV(12)
    sub ecx, 2
    mov edx, LV(16)
    call shore_dry
    test eax, eax
    jz .loose
    mov ecx, LV(12)
    add ecx, 1
    mov edx, LV(16)
    call shore_dry
    test eax, eax
    jz .loose
    mov ecx, LV(12)
    mov edx, LV(16)
    sub edx, 2
    call shore_dry
    test eax, eax
    jz .loose
    mov ecx, LV(12)
    mov edx, LV(16)
    add edx, 1
    call shore_dry
    test eax, eax
    jz .loose
    cmp ebx, LV(20)
    jge .next_column
    mov LV(20), ebx
    mov eax, LV(44)
    add eax, LV(12)
    mov [found_x], eax
    mov eax, LV(40)
    mov [found_y], eax
    mov eax, LV(48)
    add eax, LV(16)
    mov [found_z], eax
    jmp .next_column
.loose:
    cmp ebx, LV(24)
    jge .next_column
    mov LV(24), ebx
    mov eax, LV(44)
    add eax, LV(12)
    mov LV(28), eax
    mov eax, LV(40)
    mov LV(32), eax
    mov eax, LV(48)
    add eax, LV(16)
    mov LV(36), eax
.next_column:
    inc dword LV(12)
    cmp dword LV(12), CHUNK - 2
    jl .x
    inc dword LV(16)
    cmp dword LV(16), CHUNK - 2
    jl .z
.next_chunk:
    inc dword LV(4)
    mov eax, LV(4)
    cmp eax, LV(0)
    jle .cx
    inc dword LV(8)
    mov eax, LV(8)
    cmp eax, LV(0)
    jle .cz
    cmp dword LV(20), 0x7FFFFFFF
    jne .yes
    inc dword LV(0)
    cmp dword LV(0), BEACH_RINGS
    jle .ring
    cmp dword LV(24), 0x7FFFFFFF
    je .no
    mov eax, LV(28)
    mov [found_x], eax
    mov eax, LV(32)
    mov [found_y], eax
    mov eax, LV(36)
    mov [found_z], eax
.yes:
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; eax = 1 if the 9x9 around (esi, edi) is level grass (centre height ebx)
open_meadow:
    PROC_BEGIN
    mov r13d, -4
.z:
    mov r12d, -4
.x:
    lea ecx, [rsi + r12]
    lea r8d, [rdi + r13]
    call world_top_block
    cmp edx, B_GRASS
    jne .no
    sub eax, ebx
    add eax, 2
    cmp eax, 4
    ja .no
    inc r12d
    cmp r12d, 4
    jle .x
    inc r13d
    cmp r13d, 4
    jle .z
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; the world spawn: sand near the centre (a beach); in a world without one,
; grass in the loaded middle, preferring an open meadow
player_spawn:
    mov ecx, 1
    jmp spawn_at
player_spawn_centre:
    xor ecx, ecx
; ecx = 1 to look for the beach first
spawn_at:
    PROC_BEGIN 16
    mov LV(0), ecx
    call player_state_reset
    cmp dword LV(0), 0
    je .grass
    call player_find_beach
    test eax, eax
    jz .grass
    mov esi, [found_x]
    mov ebx, [found_y]
    mov edi, [found_z]
    jmp .found
.grass:
    call chunks_load_sync            ; the search looks at the loaded blocks
    mov r15d, 1                      ; first pass: meadows only
.pass:
    xor r12d, r12d                   ; search radius
.ring:
    mov r13d, -1
.dz:
    mov r14d, -1
.dx:
    mov esi, r14d
    imul esi, r12d
    mov edi, r13d
    imul edi, r12d
    mov ecx, esi
    mov r8d, edi
    call world_top_block
    mov ebx, eax
    cmp edx, B_GRASS
    jne .next
    test r15d, r15d
    jz .found
    call open_meadow
    test eax, eax
    jnz .found
.next:
    inc r14d
    cmp r14d, 1
    jle .dx
    inc r13d
    cmp r13d, 1
    jle .dz
    add r12d, 3
    cmp r12d, 45
    jle .ring
    dec r15d
    jz .pass
    xor esi, esi                     ; no grass: drop from high up
    xor edi, edi
    mov ebx, WORLD_H - 3
.found:
    mov [spawn_x], esi
    lea eax, [rbx + 1]
    mov [spawn_y], eax
    mov [spawn_z], edi
    call player_place_at_spawn
    mov dword [flying], 0
    mov eax, [f_spawn_yaw]
    mov [yaw], eax
    mov eax, [f_spawn_pit]
    mov [pitch], eax
    PROC_END
