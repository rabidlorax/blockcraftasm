; Blockcraft ASM - camera and first-person view: bobbing, hurt and death tilt,
; third person (F5), the hand and the held item, screen overlays, anaglyph.
; Owner: P20 VIEW.
;
; Fixed hooks:
;   view_setup_camera()  before each frame: fill cam_x/y/z (relative eye),
;                        cam_yaw, cam_pitch, cam_roll
;   view_render_hand()   after entities and particles
;   view_eat(stack)      food is being eaten (health.asm)
;   view_reequip()       a use took some of the held stack (interact.asm)
;
; The ray caster takes no roll, so cam_roll is applied here: the finished
; picture of world, entities and particles is turned about its centre (and
; zoomed a little, mirrored at the edges). Do not add roll to the ray basis
; as well.
;
; The hand is 1.12's, as the Blockcraft web game draws it: the same transform
; chains (ItemRenderer, applyBobbing, the item models' display transforms),
; its own 70 degree view and depth buffer. Matrices and meshes: held.asm.
;
; For tests (read only unless said):
;   view_roll        radians the picture is turned this frame
;   view_bob_amt     bobbing amplitude, 0..0.1 blocks; view_bob_phase 0..2
;   view_equip       1 = the held item is fully raised
;   view_shown       id | slot << 16 of what the hand shows
;   view_hand_pixels pixels of the hand and held item drawn this frame
;   view_hand_mat    the matrix of what was drawn (view_project maps a point
;                    of it to the screen), view_hand_kind its HK_*
;   view_bow_ticks   how long the bow has been drawn (0 = not drawing)
;   view_eat_ticks   ticks of eating left of 32 (0 = not eating)
;   view_overlays    VO_* bits of the overlays drawn this frame
;   view_dist, view_orbit  third person: distance and turn of the camera
;                    about the player (4 and 0 in play; pictures set them)
%include "common.inc"
%include "art/models.inc"
%include "render/held.inc"

global view_setup_camera, view_render_hand
global view_roll, view_bob_amt, view_bob_phase, view_equip, view_shown
global view_hand_pixels, view_overlays
global view_hand_mat, view_hand_kind, view_project
global view_eat, view_reequip, view_bow_ticks, view_eat_ticks
global view_dist, view_orbit

FRAME view_frame
RESET view_reset

%define VO_WATER     1
%define VO_FIRE      2
%define VO_BURIED    4

%define HURT_TICKS   10

section .rdata align=16
vw_abs4:      dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF

align 4
f_0:          dd 0.0
f_1:          dd 1.0
f_neg1:       dd -1.0
f_2:          dd 2.0
f_half:       dd 0.5
f_pi:         dd 3.14159265
f_2pi:        dd 6.2831853
f_inv_2pi:    dd 0.15915494
f_deg:        dd 57.2957795
f_rad:        dd 0.0174532925
f_eye:        dd 1.62
f_cx:         dd 319.5
f_cy:         dd 179.5
f_neg_cx:     dd -319.5
f_neg_cy:     dd -179.5
f_huge:       dd 1.0e30
f_20:         dd 20.0
f_tick_s:     dd 0.05                    ; seconds per tick
f_5:          dd 5.0
f_72000:      dd 72000.0
; bobbing
f_walk_max:   dd 0.1                     ; blocks per tick
f_bob_ease:   dd 8.0                     ; 0.4 per tick
f_step_k:     dd 0.6
f_nod:        dd 0.0872665               ; 5 degrees per block of amplitude
f_nod_phase:  dd 0.2
f_jump:       dd 2.0                     ; farther in one frame: a teleport
f_neg_fall:   dd -0.01                   ; blocks/s -> -(blocks/tick) * 0.2
f_15:         dd 15.0
f_08:         dd 0.8
; tilt
f_hurt_roll:  dd -0.2443461              ; 14 degrees
f_death_roll: dd 0.6981317               ; 40 degrees
f_hurt_t:     dd 0.1                     ; 1 / HURT_TICKS
f_death_sink: dd 1.2
f_death_rise: dd 0.025                   ; 1 / ticks of the tip over
; third person
f_dist_step:  dd 0.1
f_10:         dd 10.0
f_margin:     dd 0.1
f_neg_margin: dd -0.1
; hand
f_equip_rate: dd 8.0                     ; 0.4 per tick
f_sway_deg:   dd 5.729578                ; radians -> degrees, a tenth
; a pixel's width at depth 1: 70 degrees up and down, 60 under water
vw_pix_air:   dd 0.0038900
vw_pix_water: dd 0.0032075
; the two lights of items, in the world
vw_world_lights:
              dd 0.161690, 0.808452, -0.565916
              dd -0.161690, 0.808452, 0.565916
; picture
f_aspect:     dd 1.7777778
f_zoom_k:     dd 0.4
f_65536:      dd 65536.0
f_ana_k:      dd 16.0                    ; pixels of disparity per 1/block
f_ana_conv:   dd 0.1666667               ; 1 / convergence distance
f_ana_max:    dd 7.0
f_ana_min:    dd -7.0
f_pan:        dd 0.89524655               ; degrees per radian / 64
f_veil_fix:   dd 4194304.0               ; texels per tile (64), 16.16
vw_water_tint: dd 255, 205, 150          ; blue, green, red
%include "art/overlayart.inc"

section .data
align 4
view_equip:       dd 1.0
view_shown:       dd -1
view_dist:        dd 4.0
view_orbit:       dd 0.0

section .bss
alignb 16
view_hand_mat:    resd 16
vw_draw:      resb HD_SIZE
vw_l0:        resd 4                     ; the item lights, camera space
vw_l1:        resd 4
alignb 16
vw_depth:     resd SCR_W * SCR_H         ; depth of the hand's pixels
vw_tmp:       resd SCR_W * SCR_H         ; the picture before the roll
vw_line_r:    resd SCR_W
vw_line_gb:   resd SCR_W
view_roll:        resd 1
view_bob_amt:     resd 1
view_bob_phase:   resd 1
view_hand_pixels: resd 1
view_overlays:    resd 1
view_hand_kind:   resd 1
view_bow_ticks:   resd 1
view_eat_ticks:   resd 1
vw_eat_id:    resd 1
vw_eat_slot:  resd 1
vw_sway_ok:   resd 1                     ; the lagging angles hold a value
vw_sy:        resd 1                     ; lagging yaw, now and a tick ago
vw_sy0:       resd 1
vw_sp:        resd 1                     ; lagging pitch
vw_sp0:       resd 1
vw_cp:        resd 1                     ; fall dip, degrees
vw_cp0:       resd 1
vw_dip:       resd 1                     ; 1 - equip of this frame
vw_swing:     resd 1
vw_a1:        resd 1
vw_a2:        resd 1
vw_a3:        resd 1
vw_a4:        resd 1
vw_last:      resd 3                     ; player position of the last frame
vw_light:     resd 1                     ; 0..256
vw_uw:        resd 1                     ; hand under water

section .text

; ================================================================ state
; eax = 1 if the FRAME hook saw the player where he is now (else the world was
; just made or the player was put somewhere: no bobbing, no dip). leaf
vw_fresh:
    mov eax, [player_x]
    cmp eax, [vw_last]
    jne .no
    mov eax, [player_y]
    cmp eax, [vw_last + 4]
    jne .no
    mov eax, [player_z]
    cmp eax, [vw_last + 8]
    jne .no
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; eax = id | slot << 16 of the selected hotbar stack (id 0 = empty). leaf
vw_held:
    mov ecx, [slot]
    xor eax, eax
    cmp ecx, INV_HOTBAR
    jae .done
    lea rdx, [inv_main]
    imul r8d, ecx, STACK_SIZE
    cmp byte [rdx + r8 + ST_COUNT], 0
    je .slot
    movzx eax, word [rdx + r8 + ST_ID]
    cmp eax, I_LAST
    ja .none
    cmp eax, NUM_BLOCKS
    jb .slot
    cmp eax, 256
    jae .slot
.none:
    xor eax, eax
.slot:
    shl ecx, 16
    or eax, ecx
.done:
    ret

; another world: first person, no sway, tilt or dip left over. leaf
view_reset:
    xor eax, eax
    mov [view_mode], eax
    mov [view_bob_amt], eax
    mov [view_bob_phase], eax
    mov [view_roll], eax
    mov [view_hand_pixels], eax
    mov [view_overlays], eax
    mov [view_hand_kind], eax
    mov [view_bow_ticks], eax
    mov [view_eat_ticks], eax
    mov [vw_sway_ok], eax
    mov [vw_cp], eax
    mov [vw_cp0], eax
    mov [view_orbit], eax
    mov dword [view_dist], __float32__(4.0)
    mov [view_equip], eax            ; the hand comes up from below
    mov dword [view_shown], -1
    mov eax, [f_huge]                ; no position seen yet
    mov [vw_last], eax
    mov [vw_last + 4], eax
    mov [vw_last + 8], eax
    ret

; every frame while playing (xmm0 = seconds): F5, walk phase, item dip
view_frame:
    PROC_BEGIN 32                    ; 0 dt, 4 distance walked
    movss LV(0), xmm0
    cmp qword [ui_screen], 0
    jne .keys_done
    cmp byte [pressed + VK_F5], 0
    je .keys_done
    xor dword [view_mode], 1
    and dword [view_mode], 1
.keys_done:
    movss xmm0, [player_x]
    subss xmm0, [vw_last]
    movss xmm1, [player_z]
    subss xmm1, [vw_last + 8]
    mulss xmm0, xmm0
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    movss xmm1, [f_jump]
    comiss xmm1, xmm0
    jae .moved
    xorps xmm0, xmm0                 ; too far for one frame (or no number)
.moved:
    movss LV(4), xmm0
    ; the swing eases towards the speed in blocks per tick, at most 0.1
    xorps xmm1, xmm1
    cmp dword [on_ground], 0
    je .target
    cmp dword [p_dead], 0
    jne .target
    movss xmm2, LV(0)
    comiss xmm2, [f_0]
    jbe .target
    movss xmm1, xmm0
    divss xmm1, xmm2
    mulss xmm1, [f_tick_s]
    minss xmm1, [f_walk_max]
.target:
    movss xmm2, LV(0)
    mulss xmm2, [f_bob_ease]
    minss xmm2, [f_1]
    subss xmm1, [view_bob_amt]
    mulss xmm1, xmm2
    addss xmm1, [view_bob_amt]
    movss [view_bob_amt], xmm1
    cmp dword [on_ground], 0
    je .phase_done
    mulss xmm0, [f_step_k]
    addss xmm0, [view_bob_phase]
.wrap:
    comiss xmm0, [f_2]
    jb .phase_set
    subss xmm0, [f_2]
    jmp .wrap
.phase_set:
    movss [view_bob_phase], xmm0
.phase_done:
    mov eax, [player_x]
    mov [vw_last], eax
    mov eax, [player_y]
    mov [vw_last + 4], eax
    mov eax, [player_z]
    mov [vw_last + 8], eax
    ; eating: the food stays up until the last bite
    cmp dword [view_eat_ticks], 0
    je .not_eating
    mov eax, [slot]
    cmp eax, [vw_eat_slot]
    jne .eaten
    cmp dword [p_dead], 0
    jne .eaten
    movss xmm0, LV(0)
    mulss xmm0, [f_20]
    movss xmm1, [view_eat_ticks]
    subss xmm1, xmm0
    movss [view_eat_ticks], xmm1
    comiss xmm1, [f_0]
    ja .not_eating
.eaten:
    mov dword [view_eat_ticks], 0
    mov dword [view_equip], 0        ; what is left comes up from below
    call vw_held
    mov [view_shown], eax
.not_eating:
    ; the bow is drawn while the use button is held with an arrow to shoot
    ; (the shot itself is instant: only the picture draws)
    cmp qword [ui_screen], 0
    jne .no_draw
    cmp dword [p_dead], 0
    jne .no_draw
    cmp dword [mouse_r], 0
    je .no_draw
    call vw_held
    and eax, 0xFFFF
    cmp eax, I_BOW
    jne .no_draw
    mov ecx, I_ARROW
    call inv_count
    test eax, eax
    jz .no_draw
    movss xmm0, LV(0)
    mulss xmm0, [f_20]
    addss xmm0, [view_bow_ticks]
    minss xmm0, [f_72000]
    movss [view_bow_ticks], xmm0
    jmp .drawn
.no_draw:
    mov dword [view_bow_ticks], 0
.drawn:
    ; a new item or slot: the hand goes down, swaps and comes back
    call vw_held
    movss xmm0, LV(0)
    mulss xmm0, [f_equip_rate]
    cmp dword [view_eat_ticks], 0
    je .compare
    mov eax, [vw_eat_slot]
    shl eax, 16
    or eax, [vw_eat_id]
    mov [view_shown], eax
.compare:
    cmp eax, [view_shown]
    je .raise
    movss xmm1, [view_equip]
    subss xmm1, xmm0
    comiss xmm1, [f_0]
    ja .lowered
    mov [view_shown], eax
    xorps xmm1, xmm1
.lowered:
    movss [view_equip], xmm1
    jmp .done
.raise:
    addss xmm0, [view_equip]
    minss xmm0, [f_1]
    movss [view_equip], xmm0
.done:
    PROC_END

; ================================================================ camera
view_setup_camera:
    PROC_BEGIN 64                    ; 0 partial, 4 eye height, 8 sin yaw,
                                     ; 12 cos yaw, 16 sin p, 20 cos p,
                                     ; 24 right, 28 up
    movss xmm0, [tick_accum]
    mulss xmm0, [f_20]
    maxss xmm0, [f_0]
    minss xmm0, [f_1]
    movss LV(0), xmm0
    mov eax, [f_eye]
    mov LV(4), eax
    mov eax, [yaw]
    mov [cam_yaw], eax
    mov eax, [pitch]
    mov [cam_pitch], eax
    mov dword [view_roll], 0

    cmp dword [p_dead], 0
    je .alive
    ; tipping over: the eye sinks and the view turns, then both stay
    cvtsi2ss xmm0, dword [p_death_ticks]
    addss xmm0, LV(0)
    movss xmm1, xmm0
    mulss xmm1, [f_tick_s]            ; 1 s to reach the ground
    minss xmm1, [f_1]
    mulss xmm1, [f_death_sink]
    movss xmm2, [f_eye]
    subss xmm2, xmm1
    movss LV(4), xmm2
    mulss xmm0, [f_death_rise]        ; 2 s to tip over
    minss xmm0, [f_1]
    movss xmm1, [f_1]
    subss xmm1, xmm0
    mulss xmm1, xmm1
    movss xmm0, [f_1]
    subss xmm0, xmm1
    mulss xmm0, [f_death_roll]
    movss [view_roll], xmm0
    jmp .tilted
.alive:
    cmp dword [p_hurt], 0
    jle .tilted
    ; a quick jolt: sin(f^4 * pi), f running from 1 to 0
    cvtsi2ss xmm0, dword [p_hurt]
    subss xmm0, LV(0)
    mulss xmm0, [f_hurt_t]
    maxss xmm0, [f_0]
    minss xmm0, [f_1]
    mulss xmm0, xmm0
    mulss xmm0, xmm0
    mulss xmm0, [f_pi]
    call math_sincos
    mulss xmm0, [f_hurt_roll]
    movss [view_roll], xmm0
.tilted:
    mov eax, [view_roll]
    mov [cam_roll], eax

    mov eax, [player_x]
    mov [cam_x], eax
    movss xmm0, [player_y]
    addss xmm0, LV(4)
    movss [cam_y], xmm0
    mov eax, [player_z]
    mov [cam_z], eax

    cmp dword [opt_bobbing], 0
    je .bobbed
    cmp dword [p_dead], 0
    jne .bobbed
    cmp dword [view_mode], 0         ; 1.12 bobs the first person only
    jne .bobbed
    call vw_fresh
    test eax, eax
    jz .bobbed
    ; applyBobbing moves the world by (-sin / 2, -|cos|) of the stride in
    ; camera space: the eye goes right and up by that
    movss xmm0, [cam_yaw]
    call math_sincos
    movss LV(8), xmm0
    movss LV(12), xmm1
    movss xmm0, [cam_pitch]
    call math_sincos
    movss LV(16), xmm0
    movss LV(20), xmm1
    movss xmm0, [view_bob_phase]
    mulss xmm0, [f_pi]
    call math_sincos
    mulss xmm0, [view_bob_amt]
    mulss xmm0, [f_half]
    movss LV(24), xmm0
    andps xmm1, [vw_abs4]
    mulss xmm1, [view_bob_amt]
    movss LV(28), xmm1
    ; right = (-cos y, 0, sin y), up = (-sin y sin p, cos p, -cos y sin p)
    movss xmm0, [cam_x]
    movss xmm1, LV(12)
    mulss xmm1, LV(24)
    subss xmm0, xmm1
    movss xmm1, LV(8)
    mulss xmm1, LV(16)
    mulss xmm1, LV(28)
    subss xmm0, xmm1
    movss [cam_x], xmm0
    movss xmm0, LV(20)
    mulss xmm0, LV(28)
    addss xmm0, [cam_y]
    movss [cam_y], xmm0
    movss xmm0, [cam_z]
    movss xmm1, LV(8)
    mulss xmm1, LV(24)
    addss xmm0, xmm1
    movss xmm1, LV(12)
    mulss xmm1, LV(16)
    mulss xmm1, LV(28)
    subss xmm0, xmm1
    movss [cam_z], xmm0
    ; the nod, then the dip of a fall
    movss xmm0, [view_bob_phase]
    mulss xmm0, [f_pi]
    addss xmm0, [f_nod_phase]
    call math_sincos
    andps xmm1, [vw_abs4]
    mulss xmm1, [view_bob_amt]
    mulss xmm1, [f_nod]
    movss xmm0, [cam_pitch]
    subss xmm0, xmm1
    movss xmm1, [vw_cp]
    subss xmm1, [vw_cp0]
    mulss xmm1, LV(0)
    addss xmm1, [vw_cp0]
    mulss xmm1, [f_rad]
    subss xmm0, xmm1
    movss [cam_pitch], xmm0
.bobbed:
    cmp dword [view_mode], 0
    je .done
    call vw_third_person
.done:
    PROC_END

; xmm0 = +margin if bit %1 of the corner r13d is set, else -margin
%macro CORNER_MARGIN 1
    movss xmm0, [f_neg_margin]
    bt r13d, %1
    jnc %%set
    movss xmm0, [f_margin]
%%set:
%endmacro

; pull the camera back from the eye, at most 4 blocks, stopping short of
; anything solid so that it never looks out of a block
vw_third_person:
    PROC_BEGIN 96                    ; 0 dir, 12 eye, 24 point, 36 cell box,
                                     ; 60 distance, 64 best, 68..79 cell
    movss xmm0, [cam_yaw]
    addss xmm0, [view_orbit]
    movss [cam_yaw], xmm0
    movss xmm0, [view_dist]
    mulss xmm0, [f_10]
    cvtss2si r14d, xmm0              ; steps of a tenth
    movss xmm0, [cam_pitch]
    call math_sincos
    movss LV(4), xmm0                ; y = sin p
    movss LV(8), xmm1                ; cos p
    movss xmm0, [cam_yaw]
    call math_sincos
    mulss xmm0, LV(8)
    movss LV(0), xmm0                ; x = sin y cos p
    mulss xmm1, LV(8)
    movss LV(8), xmm1                ; z = cos y cos p
    mov eax, [cam_x]
    mov LV(12), eax
    mov eax, [cam_y]
    mov LV(16), eax
    mov eax, [cam_z]
    mov LV(20), eax
    mov dword LV(64), 0
    mov r12d, 1                      ; step
.step:
    cvtsi2ss xmm0, r12d
    mulss xmm0, [f_dist_step]
    movss LV(60), xmm0
    xor r13d, r13d                   ; corner of a small cube about the eye
.corner:
%assign k 0
%rep 3
    movss xmm0, LV(k * 4)
    mulss xmm0, LV(60)
    movss xmm1, LV(12 + k * 4)
    subss xmm1, xmm0
    CORNER_MARGIN k
    addss xmm1, xmm0
    movss LV(24 + k * 4), xmm1
    roundss xmm0, xmm1, 1
    cvttss2si eax, xmm0
    mov LV(68 + k * 4), eax
    subss xmm1, xmm0
    movss LV(24 + k * 4), xmm1       ; the point inside its cell
%assign k k + 1
%endrep
    mov ecx, LV(68)
    add ecx, [world_origin_x]
    mov edx, LV(72)
    mov r8d, LV(76)
    add r8d, [world_origin_z]
    lea r9, LV(36)
    call phys_cell_box
    test eax, eax
    jz .clear
%assign k 0
%rep 3
    movss xmm0, LV(24 + k * 4)
    comiss xmm0, LV(36 + k * 4)
    jb .clear
    comiss xmm0, LV(48 + k * 4)
    ja .clear
%assign k k + 1
%endrep
    jmp .stop
.clear:
    inc r13d
    cmp r13d, 8
    jb .corner
    mov eax, LV(60)
    mov LV(64), eax
    inc r12d
    cmp r12d, r14d
    jbe .step
.stop:
%assign k 0
%rep 3
    movss xmm0, LV(k * 4)
    mulss xmm0, LV(64)
    movss xmm1, LV(12 + k * 4)
    subss xmm1, xmm0
    movss [cam_x + k * 4], xmm1
%assign k k + 1
%endrep
    PROC_END

; ================================================================ the hand pass
view_render_hand:
    PROC_BEGIN 176
    SAVE_XMM 10, 0
    mov dword [view_hand_pixels], 0
    mov dword [view_overlays], 0
    xorps xmm0, xmm0
    ucomiss xmm0, [view_roll]
    je .rolled
    call vw_roll_picture
.rolled:
    cmp dword [view_mode], 0
    jne .picture
    cmp dword [p_dead], 0
    jne .overlays
    call vw_draw_hand
.overlays:
    call vw_overlays
.picture:
    cmp dword [opt_anaglyph], 0
    je .done
    call vw_anaglyph
.done:
    RESTORE_XMM 10, 0
    PROC_END

; ---------------------------------------------------------------- the roll
; turn framebuf by view_roll about its centre: positive turns the picture
; counter-clockwise. Pixels from outside it are mirrored back in.
vw_roll_picture:
    PROC_BEGIN 48                    ; 0 sin, 4 cos, 8 1/zoom; fixed point:
                                     ; 12 dx per x, 16 dy per x, 20 dx per y,
                                     ; 24 dy per y
    lea rsi, [framebuf]
    lea rdi, [vw_tmp]
    mov ecx, SCR_W * SCR_H
    rep movsd
    movss xmm0, [view_roll]
    call math_sincos
    movss LV(0), xmm0
    movss LV(4), xmm1
    ; cover = cos + aspect * |sin|; zoom a part of the way to it
    andps xmm0, [vw_abs4]
    mulss xmm0, [f_aspect]
    movss xmm2, xmm1
    andps xmm2, [vw_abs4]
    addss xmm0, xmm2
    subss xmm0, [f_1]
    maxss xmm0, [f_0]
    mulss xmm0, [f_zoom_k]
    addss xmm0, [f_1]
    movss xmm1, [f_1]
    divss xmm1, xmm0
    movss LV(8), xmm1
    movss xmm2, LV(4)
    mulss xmm2, xmm1
    mulss xmm2, [f_65536]            ; cos / zoom
    cvtss2si r12d, xmm2
    movss xmm3, LV(0)
    mulss xmm3, xmm1
    mulss xmm3, [f_65536]            ; sin / zoom
    cvtss2si r13d, xmm3
    ; source of pixel (0, 0): centre + (a cos - b sin, a sin + b cos) / zoom
    movss xmm0, [f_neg_cx]
    mulss xmm0, xmm2
    movss xmm1, [f_neg_cy]
    mulss xmm1, xmm3
    subss xmm0, xmm1
    movss xmm1, [f_cx]
    addss xmm1, [f_half]
    mulss xmm1, [f_65536]
    addss xmm0, xmm1
    cvtss2si r14d, xmm0              ; row start x
    movss xmm0, [f_neg_cx]
    mulss xmm0, xmm3
    movss xmm1, [f_neg_cy]
    mulss xmm1, xmm2
    addss xmm0, xmm1
    movss xmm1, [f_cy]
    addss xmm1, [f_half]
    mulss xmm1, [f_65536]
    addss xmm0, xmm1
    cvtss2si r15d, xmm0              ; row start y
    lea rsi, [vw_tmp]
    lea rdi, [framebuf]
    mov ebp, SCR_H
.row:
    mov r8d, r14d
    mov r9d, r15d
    mov ecx, SCR_W
.pixel:
    mov eax, r8d
    sar eax, 16
    jns .x_low
    neg eax
.x_low:
    cmp eax, SCR_W - 1
    jle .x_ok
    neg eax
    add eax, 2 * (SCR_W - 1)
    jns .x_ok
    xor eax, eax
.x_ok:
    mov edx, r9d
    sar edx, 16
    jns .y_low
    neg edx
.y_low:
    cmp edx, SCR_H - 1
    jle .y_ok
    neg edx
    add edx, 2 * (SCR_H - 1)
    jns .y_ok
    xor edx, edx
.y_ok:
    imul edx, edx, SCR_W
    add edx, eax
    mov eax, [rsi + rdx * 4]
    mov [rdi], eax
    add rdi, 4
    add r8d, r12d
    add r9d, r13d
    dec ecx
    jnz .pixel
    sub r14d, r13d
    add r15d, r12d
    dec ebp
    jnz .row
    PROC_END

; ---------------------------------------------------------------- the hand
; eax = how far the next tick is in xmm0 0..1. leaf
vw_partial:
    movss xmm0, [tick_accum]
    mulss xmm0, [f_20]
    maxss xmm0, [f_0]
    minss xmm0, [f_1]
    ret

; every tick: the arm lags behind the camera (it chases yaw and pitch by half
; the gap) and the view dips while falling (1.12 cameraPitch)
view_tick:
    PROC_BEGIN 16
    cmp dword [vw_sway_ok], 0
    jne .follow
    mov eax, [yaw]
    mov [vw_sy], eax
    mov eax, [pitch]
    mov [vw_sp], eax
    mov dword [vw_sway_ok], 1
.follow:
    mov eax, [vw_sy]
    mov [vw_sy0], eax
    movss xmm0, [yaw]
    subss xmm0, [vw_sy]
    call vw_wrap
    mulss xmm0, [f_half]
    addss xmm0, [vw_sy]
    movss [vw_sy], xmm0
    mov eax, [vw_sp]
    mov [vw_sp0], eax
    movss xmm0, [pitch]
    subss xmm0, [vw_sp]
    mulss xmm0, [f_half]
    addss xmm0, [vw_sp]
    movss [vw_sp], xmm0
    mov eax, [vw_cp]
    mov [vw_cp0], eax
    xorps xmm0, xmm0
    cmp dword [on_ground], 0
    jne .have
    cmp dword [p_dead], 0
    jne .have
    movss xmm0, [vel_y]              ; blocks per second
    mulss xmm0, [f_neg_fall]         ; -(per tick) * 0.2
    movss LV(0), xmm0
    fld dword LV(0)
    fld1
    fpatan
    fstp dword LV(0)
    movss xmm0, LV(0)
    mulss xmm0, [f_15]
.have:
    subss xmm0, [vw_cp]
    mulss xmm0, [f_08]
    addss xmm0, [vw_cp]
    movss [vw_cp], xmm0
    PROC_END
TICK view_tick

; xmm0 = xmm0 wrapped into -pi..pi. leaf: xmm1
vw_wrap:
    movss xmm1, xmm0
    mulss xmm1, [f_inv_2pi]
    roundss xmm1, xmm1, 0
    mulss xmm1, [f_2pi]
    subss xmm0, xmm1
    ret

; rcx = the stack being eaten (IR_USE of food): show it brought to the mouth.
; Healing is instant in this version; only the picture takes its 32 ticks. leaf
view_eat:
    mov eax, [slot]
    cmp eax, INV_HOTBAR
    jae .done
    imul eax, eax, STACK_SIZE
    lea rdx, [inv_main]
    add rdx, rax
    cmp rdx, rcx
    jne .done                        ; not the one in the hand
    movzx eax, word [rcx + ST_ID]
    mov [vw_eat_id], eax
    mov eax, [slot]
    mov [vw_eat_slot], eax
    mov dword [view_eat_ticks], __float32__(32.0)
.done:
    ret

; a use that took some of the held stack: it drops out and comes up again. leaf
view_reequip:
    mov dword [view_equip], 0
    ret

; the working matrix moved by %1, %2, %3 (floats)
%macro MT 3
    FIMM xmm1, %1
    FIMM xmm2, %2
    FIMM xmm3, %3
    lea rcx, [view_hand_mat]
    call hm_translate
%endmacro
%macro FIMM 2
    mov eax, __float32__(%2)
    movd %1, eax
%endmacro
; and turned by %2 degrees about axis %1
%macro MR 2
    FIMM xmm1, %2
    lea rcx, [view_hand_mat]
    call hm_rot_%1
%endmacro
; by %2 * [%3] degrees
%macro MRV 3
    movss xmm1, [%3]
    FIMM xmm0, %2
    mulss xmm1, xmm0
    lea rcx, [view_hand_mat]
    call hm_rot_%1
%endmacro

; the swing's sines (s = vw_swing): a1 = sin(sqrt(s) pi), a2 = sin(2 sqrt(s)
; pi), a3 = sin(s pi), a4 = sin(s s pi)
vw_swing_parts:
    sub rsp, 40
    movss xmm0, [vw_swing]
    sqrtss xmm0, xmm0
    mulss xmm0, [f_pi]
    call math_sincos
    movss [vw_a1], xmm0
    mulss xmm1, xmm0
    addss xmm1, xmm1
    movss [vw_a2], xmm1
    movss xmm0, [vw_swing]
    mulss xmm0, [f_pi]
    call math_sincos
    movss [vw_a3], xmm0
    movss xmm0, [vw_swing]
    mulss xmm0, xmm0
    mulss xmm0, [f_pi]
    call math_sincos
    movss [vw_a4], xmm0
    add rsp, 40
    ret

; 1.12 transformSideFirstPerson: the hand's place low on the right, sunk by
; vw_dip while the item changes
vw_pose_side:
    sub rsp, 40
    FIMM xmm1, 0.56
    FIMM xmm3, -0.72
    movss xmm2, [vw_dip]
    FIMM xmm0, -0.6
    mulss xmm2, xmm0
    FIMM xmm0, -0.52
    addss xmm2, xmm0
    lea rcx, [view_hand_mat]
    call hm_translate
    add rsp, 40
    ret

; an item held still or swung: swingTranslate, side, transformFirstPerson
vw_pose_item:
    sub rsp, 40
    call vw_swing_parts
    movss xmm1, [vw_a1]
    FIMM xmm0, -0.4
    mulss xmm1, xmm0
    movss xmm2, [vw_a2]
    FIMM xmm0, 0.2
    mulss xmm2, xmm0
    movss xmm3, [vw_a3]
    FIMM xmm0, -0.2
    mulss xmm3, xmm0
    lea rcx, [view_hand_mat]
    call hm_translate
    call vw_pose_side
    movss xmm1, [vw_a4]
    FIMM xmm0, -20.0
    mulss xmm1, xmm0
    FIMM xmm0, 45.0
    addss xmm1, xmm0
    lea rcx, [view_hand_mat]
    call hm_rot_y
    MRV z, -20.0, vw_a1
    MRV x, -80.0, vw_a1
    MR y, -45.0
    add rsp, 40
    ret

; the bare arm: renderArmFirstPerson, then the model's shoulder and its idle
; lean, so that the matrix maps the player model's arm space (y down)
vw_pose_arm:
    sub rsp, 40
    call vw_swing_parts
    movss xmm1, [vw_a1]
    FIMM xmm0, -0.3
    mulss xmm1, xmm0
    FIMM xmm0, 0.64
    addss xmm1, xmm0
    movss xmm2, [vw_a2]
    FIMM xmm0, 0.4
    mulss xmm2, xmm0
    FIMM xmm0, -0.6
    addss xmm2, xmm0
    movss xmm3, [vw_dip]
    FIMM xmm0, -0.6
    mulss xmm3, xmm0
    addss xmm2, xmm3
    movss xmm3, [vw_a3]
    FIMM xmm0, -0.4
    mulss xmm3, xmm0
    FIMM xmm0, -0.72
    addss xmm3, xmm0
    lea rcx, [view_hand_mat]
    call hm_translate
    MR y, 45.0
    MRV y, 70.0, vw_a1
    MRV z, -20.0, vw_a4
    MT -1.0, 3.6, 3.5
    MR z, 120.0
    MR x, 200.0
    MR y, -135.0
    MT 5.6, 0.0, 0.0
    MT -0.3125, 0.125, 0.0           ; the shoulder, (-5, 2, 0) pixels
    MR z, 5.7295779                  ; 0.1 radians
    add rsp, 40
    ret

; the bow drawn back (view_bow_ticks): side, aim, pull, tremble when full
vw_pose_bow:
    sub rsp, 40
    call vw_pose_side
    MT -0.2785682, 0.18344387, 0.15731531
    MR x, -13.935
    MR y, 35.3
    MR z, -9.785
    movss xmm0, [view_bow_ticks]
    subss xmm0, [f_1]
    maxss xmm0, [f_0]
    movss [vw_a1], xmm0              ; ticks drawn
    mulss xmm0, [f_tick_s]           ; / 20
    movss xmm1, xmm0
    mulss xmm1, xmm0
    addss xmm1, xmm0
    addss xmm1, xmm0
    FIMM xmm0, 0.33333333
    mulss xmm1, xmm0
    minss xmm1, [f_1]
    movss [vw_a2], xmm1              ; pull 0..1
    FIMM xmm0, 0.1
    comiss xmm1, xmm0
    jbe .steady
    movss xmm0, [vw_a1]
    FIMM xmm1, 0.1
    subss xmm0, xmm1
    FIMM xmm1, 1.3
    mulss xmm0, xmm1
    call math_sincos
    movss xmm2, [vw_a2]
    FIMM xmm1, 0.1
    subss xmm2, xmm1
    mulss xmm2, xmm0
    FIMM xmm1, 0.004
    mulss xmm2, xmm1
    xorps xmm1, xmm1
    xorps xmm3, xmm3
    lea rcx, [view_hand_mat]
    call hm_translate
.steady:
    movss xmm3, [vw_a2]
    FIMM xmm0, 0.04
    mulss xmm3, xmm0
    xorps xmm1, xmm1
    xorps xmm2, xmm2
    lea rcx, [view_hand_mat]
    call hm_translate
    movss xmm3, [vw_a2]
    FIMM xmm0, 0.2
    mulss xmm3, xmm0
    addss xmm3, [f_1]
    movss xmm1, [f_1]
    movss xmm2, [f_1]
    lea rcx, [view_hand_mat]
    call hm_scale
    MR y, -45.0
    add rsp, 40
    ret

; eating: bobbing at the mouth, then back (view_eat_ticks left of 32)
vw_pose_eat:
    sub rsp, 40
    movss xmm0, [view_eat_ticks]
    addss xmm0, [f_1]
    movss [vw_a1], xmm0              ; f
    FIMM xmm1, 0.03125
    mulss xmm0, xmm1
    minss xmm0, [f_1]
    movss [vw_a2], xmm0              ; f / 32
    FIMM xmm1, 0.8
    comiss xmm0, xmm1
    jae .no_chew
    movss xmm0, [vw_a1]
    FIMM xmm1, 0.78539816            ; f / 4 * pi
    mulss xmm0, xmm1
    call math_sincos
    andps xmm1, [vw_abs4]
    movss xmm2, xmm1
    FIMM xmm1, 0.1
    mulss xmm2, xmm1
    xorps xmm1, xmm1
    xorps xmm3, xmm3
    lea rcx, [view_hand_mat]
    call hm_translate
.no_chew:
    movss xmm0, [vw_a2]              ; f / 32 to the 27th
    movss xmm1, xmm0
    mulss xmm1, xmm1                 ; 2
    movss xmm2, xmm0
    mulss xmm2, xmm1                 ; 3
    mulss xmm1, xmm1                 ; 4
    mulss xmm1, xmm1                 ; 8
    mulss xmm2, xmm1                 ; 11
    mulss xmm1, xmm1                 ; 16
    mulss xmm2, xmm1                 ; 27
    movss xmm0, [f_1]
    subss xmm0, xmm2
    movss [vw_a3], xmm0
    movss xmm1, xmm0
    FIMM xmm2, 0.6
    mulss xmm1, xmm2
    movss xmm2, xmm0
    FIMM xmm3, -0.5
    mulss xmm2, xmm3
    xorps xmm3, xmm3
    lea rcx, [view_hand_mat]
    call hm_translate
    MRV y, 90.0, vw_a3
    MRV x, 10.0, vw_a3
    MRV z, 30.0, vw_a3
    call vw_pose_side
    add rsp, 40
    ret

; view bobbing as 1.12's applyBobbing, and the fall dip: the hand moves with
; the camera, whose own part is in view_setup_camera
vw_bob:
    sub rsp, 40
    movss xmm0, [view_bob_phase]
    mulss xmm0, [f_pi]
    call math_sincos
    movss [vw_a1], xmm0
    andps xmm1, [vw_abs4]
    movss [vw_a2], xmm1
    movss xmm1, [vw_a1]
    mulss xmm1, [view_bob_amt]
    FIMM xmm0, -0.5
    mulss xmm1, xmm0
    movss xmm2, [vw_a2]
    mulss xmm2, [view_bob_amt]
    mulss xmm2, [f_neg1]
    xorps xmm3, xmm3
    lea rcx, [view_hand_mat]
    call hm_translate
    movss xmm1, [vw_a1]
    mulss xmm1, [view_bob_amt]
    FIMM xmm0, -3.0
    mulss xmm1, xmm0
    lea rcx, [view_hand_mat]
    call hm_rot_z
    movss xmm0, [view_bob_phase]
    mulss xmm0, [f_pi]
    addss xmm0, [f_nod_phase]
    call math_sincos
    andps xmm1, [vw_abs4]
    mulss xmm1, [view_bob_amt]
    mulss xmm1, [f_5]
    lea rcx, [view_hand_mat]
    call hm_rot_x
    call vw_partial
    movss xmm1, [vw_cp]
    subss xmm1, [vw_cp0]
    mulss xmm1, xmm0
    addss xmm1, [vw_cp0]
    lea rcx, [view_hand_mat]
    call hm_rot_x
    add rsp, 40
    ret

; a tenth of what the arm lags behind the camera
vw_sway:
    sub rsp, 40
    cmp dword [vw_sway_ok], 0
    je .done
    call vw_partial
    movss xmm1, [vw_sp]
    subss xmm1, [vw_sp0]
    mulss xmm1, xmm0
    addss xmm1, [vw_sp0]
    subss xmm1, [pitch]              ; 1.12's pitch is positive downwards
    mulss xmm1, [f_sway_deg]
    lea rcx, [view_hand_mat]
    call hm_rot_x
    call vw_partial
    movss xmm1, [vw_sy]
    subss xmm1, [vw_sy0]
    mulss xmm1, xmm0
    addss xmm1, [vw_sy0]
    movss xmm0, [yaw]
    subss xmm0, xmm1
    call vw_wrap
    mulss xmm0, [f_sway_deg]
    xorps xmm1, xmm1
    subss xmm1, xmm0                 ; and its yaw turns the other way
    lea rcx, [view_hand_mat]
    call hm_rot_y
.done:
    add rsp, 40
    ret

; eax = brightness 0..256 of the cell the eyes are in, never pitch black
vw_eye_light:
    PROC_BEGIN
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, [player_y]
    addss xmm0, [f_eye]
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call light_level_at
    and eax, 15
    lea rcx, [light_bright]
    mov eax, [rcx + rax * 4]
    mov ecx, 24
    cmp eax, ecx
    cmovl eax, ecx
    PROC_END

; the light at the eye, the water cast, and the two item lights (fixed in the
; world) seen from the camera
vw_light_hand:
    PROC_BEGIN 32                    ; 0 sin yaw, 4 cos yaw, 8 sin p, 12 cos p
    call vw_eye_light
    mov [vw_light], eax
    xor eax, eax
    cmp dword [render_eye_medium], 1
    sete al
    mov [vw_uw], eax
    movss xmm0, [cam_yaw]
    call math_sincos
    movss LV(0), xmm0
    movss LV(4), xmm1
    movss xmm0, [cam_pitch]
    call math_sincos
    movss LV(8), xmm0
    movss LV(12), xmm1
    lea rsi, [vw_world_lights]
    lea rdi, [vw_l0]
    mov ebx, 2
.light:
    ; right = (-cos y, 0, sin y)
    movss xmm0, [rsi + 8]
    mulss xmm0, LV(0)
    movss xmm1, [rsi]
    mulss xmm1, LV(4)
    subss xmm0, xmm1
    movss [rdi], xmm0
    ; the horizontal part along the view: x sin y + z cos y
    movss xmm2, [rsi]
    mulss xmm2, LV(0)
    movss xmm1, [rsi + 8]
    mulss xmm1, LV(4)
    addss xmm2, xmm1
    ; up = (-sin y sin p, cos p, -cos y sin p)
    movss xmm0, [rsi + 4]
    mulss xmm0, LV(12)
    movss xmm1, xmm2
    mulss xmm1, LV(8)
    subss xmm0, xmm1
    movss [rdi + 4], xmm0
    ; back = -forward = -(sin y cos p, sin p, cos y cos p)
    mulss xmm2, LV(12)
    movss xmm0, [rsi + 4]
    mulss xmm0, LV(8)
    addss xmm0, xmm2
    mulss xmm0, [f_neg1]
    movss [rdi + 8], xmm0
    mov dword [rdi + 12], 0
    add rsi, 12
    add rdi, 16
    dec ebx
    jnz .light
    PROC_END

; channel %1 (blue, green, red) of the face colour: brightness r8d, tinted
; under water, into word %1 of r9
%macro FACE_CHANNEL 1
    mov eax, r8d
    cmp dword [vw_uw], 0
    je %%dry
    imul eax, [vw_water_tint + %1 * 4]
    shr eax, 8
%%dry:
    shl rax, %1 * 16
    or r9, rax
%endmacro

; light every face of vw_draw by its normal
vw_shade_faces:
    PROC_BEGIN 32                    ; 0 normal
    xor ebx, ebx
.face:
    lea rcx, [vw_draw + HD_MAT]
    mov edx, ebx
    lea r8, LV(0)
    call held_normal
    lea rcx, LV(0)
    lea rdx, [vw_l0]
    lea r8, [vw_l1]
    call held_shade
    cvtsi2ss xmm1, dword [vw_light]
    mulss xmm0, xmm1
    cvttss2si r8d, xmm0              ; brightness 0..256
    xor r9, r9
    FACE_CHANNEL 0
    FACE_CHANNEL 1
    FACE_CHANNEL 2
    mov eax, ebx
    shl eax, 5
    lea rcx, [vw_draw + HD_FACE]
    mov [rcx + rax + HF_MUL], r9
    lea rcx, [vw_draw + HD_ADD]
    mov qword [rcx + rbx * 8], 0
    inc ebx
    cmp ebx, 6
    jb .face
    PROC_END

; the 6 faces of vw_draw from model box record rcx
vw_model_faces:
    xor edx, edx
.face:
    mov eax, [rcx + MB_TEX + rdx * 4]
    lea r8, [mdl_texels]
    lea r8, [r8 + rax * 4]
    mov eax, edx
    shl eax, 5
    lea r9, [vw_draw + HD_FACE]
    add r9, rax
    mov [r9 + HF_PTR], r8
    mov eax, [rcx + MB_TW]
    cmp edx, MF_RIGHT
    jb .width
    cmp edx, MF_TOP
    jae .width
    mov eax, [rcx + MB_TD]
.width:
    mov [r9 + HF_W], eax
    mov [r9 + HF_STRIDE], eax
    mov eax, [rcx + MB_TH]
    cmp edx, MF_TOP
    jb .height
    mov eax, [rcx + MB_TD]
.height:
    mov [r9 + HF_H], eax
    inc edx
    cmp edx, 6
    jb .face
    ret

; vw_draw's box: a model box in the arm space of view_hand_mat (y down, the
; box's own y up). %1 %2 %3 = its low x, high y and high z (blocks), %4 %5 %6
; = its size
%macro ARM_BOX 6
    lea rsi, [view_hand_mat]
    lea rdi, [vw_draw + HD_MAT]
    mov ecx, 16
    rep movsd
    lea rcx, [vw_draw + HD_MAT]
    FIMM xmm1, %1
    FIMM xmm2, %2
    FIMM xmm3, %3
    call hm_translate
    lea rcx, [vw_draw + HD_MAT]
    movss xmm1, [f_1]
    movss xmm2, [f_neg1]
    movss xmm3, [f_neg1]
    call hm_scale
    xor eax, eax
    mov [vw_draw + HD_LO], eax
    mov [vw_draw + HD_LO + 4], eax
    mov [vw_draw + HD_LO + 8], eax
    mov dword [vw_draw + HD_HI], __float32__(%4)
    mov dword [vw_draw + HD_HI + 4], __float32__(%5)
    mov dword [vw_draw + HD_HI + 8], __float32__(%6)
%endmacro

; the arm or the held thing, with its own depth buffer
vw_draw_hand:
    PROC_BEGIN
    lea rdi, [vw_depth]
    mov eax, [f_huge]
    mov ecx, SCR_W * SCR_H
    rep stosd
    mov ebx, [view_shown]
    call vw_fresh
    mov r15d, eax                    ; 0: the world was just made or moved to
    test eax, eax
    jz .current
    cmp ebx, -1
    jne .have
.current:
    call vw_held
    mov ebx, eax
.have:
    and ebx, 0xFFFF
    cmp dword [view_eat_ticks], 0
    je .shown
    mov ebx, [vw_eat_id]
.shown:
    call vw_light_hand
    lea rcx, [view_hand_mat]
    call hm_identity
    xorps xmm0, xmm0                 ; the hurt tilt turns the hand too
    ucomiss xmm0, [view_roll]
    je .level
    movss xmm1, [view_roll]
    mulss xmm1, [f_deg]
    lea rcx, [view_hand_mat]
    call hm_rot_z
.level:
    xorps xmm0, xmm0
    movss [vw_dip], xmm0
    test r15d, r15d
    jz .still
    cmp dword [opt_bobbing], 0
    je .no_bob
    call vw_bob
.no_bob:
    call vw_sway
    movss xmm0, [f_1]
    subss xmm0, [view_equip]
    movss [vw_dip], xmm0
.still:
    movss xmm0, [p_swing]
    maxss xmm0, [f_0]
    comiss xmm0, [f_1]
    jb .swing
    xorps xmm0, xmm0
.swing:
    movss [vw_swing], xmm0
    mov eax, [vw_pix_air]
    cmp dword [vw_uw], 0             ; 1.12 narrows the hand's view in water
    je .pix
    mov eax, [vw_pix_water]
.pix:
    mov [vw_draw + HD_PIX], eax
    xor eax, eax
    cmp dword [opt_anaglyph], 0
    je .flags
    mov eax, HD_ZBUF_TOO
.flags:
    mov [vw_draw + HD_FLAGS], eax
    lea rax, [vw_depth]
    mov [vw_draw + HD_DEPTH], rax
    mov ecx, ebx
    call held_kind
    mov r12d, eax
    mov [view_hand_kind], eax
    test eax, eax
    jz .arm
    cmp dword [view_eat_ticks], 0
    je .not_eating
    call vw_pose_eat
    jmp .posed
.not_eating:
    cmp r12d, HK_BOW
    jne .swung
    cmp dword [view_bow_ticks], 0
    je .swung
    call vw_pose_bow
    jmp .posed
.swung:
    call vw_pose_item
.posed:
    mov edx, DT_FP_CHEST
    cmp ebx, B_CHEST
    je .display
    mov edx, DT_FP_BLOCK
    cmp r12d, HK_BLOCK
    je .display
    mov edx, DT_FP_ITEM
.display:
    lea rcx, [view_hand_mat]
    call held_display
    lea rsi, [view_hand_mat]
    lea rdi, [vw_draw + HD_MAT]
    mov ecx, 16
    rep movsd
    lea rcx, [vw_draw]
    mov edx, ebx
    cmp r12d, HK_BLOCK
    jne .flat
    call held_set_block
    call vw_shade_faces
    lea rcx, [vw_draw]
    call held_draw_box
    jmp .count
.flat:
    call held_set_item
    call vw_shade_faces
    lea rcx, [vw_draw]
    call held_draw_sprite
.count:
    add [view_hand_pixels], eax
    jmp .done
.arm:
    cmp qword [mdl_player_arm], 0
    je .done
    call vw_pose_arm
    ; (-3, -2, -2) .. (1, 10, 2) pixels
    ARM_BOX -0.1875, 0.625, 0.125, 0.25, 0.75, 0.25
    mov rcx, [mdl_player_arm]
    call vw_model_faces
    call vw_shade_faces
    lea rcx, [vw_draw]
    call held_draw_box
    add [view_hand_pixels], eax
    ; the sleeve, a quarter of a pixel bigger all round
    ARM_BOX -0.203125, 0.640625, 0.140625, 0.28125, 0.78125, 0.28125
    mov rcx, [mdl_player_arm]
    add rcx, MB_REC
    call vw_model_faces
    call vw_shade_faces
    lea rcx, [vw_draw]
    call held_draw_box
    add [view_hand_pixels], eax
.done:
    PROC_END

; rdx = (x, y on screen) of the point rcx (3 floats) of what the hand last
; drew: item models are the unit cube, the arm is the player model's arm space
; in blocks. For tests
view_project:
    PROC_BEGIN 32                    ; 0 point
    mov rbx, rdx
    mov rdx, rcx
    lea rcx, [view_hand_mat]
    lea r8, LV(0)
    call hm_point
    movss xmm2, LV(8)
    mulss xmm2, [f_neg1]
    mulss xmm2, [vw_draw + HD_PIX]
    movss xmm0, LV(0)
    divss xmm0, xmm2
    addss xmm0, [f_cx]
    movss [rbx], xmm0
    movss xmm1, LV(4)
    divss xmm1, xmm2
    movss xmm0, [f_cy]
    subss xmm0, xmm1
    movss [rbx + 4], xmm0
    PROC_END

; ---------------------------------------------------------------- overlays
; eax = 1 if the player's eyes are inside a full solid block (he suffocates)
vw_buried:
    PROC_BEGIN
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, [player_y]
    addss xmm0, [f_eye]
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call get_block
    lea rcx, [blk_flags]
    mov edx, [rcx + rax * 4]
    and edx, BF_SOLID | BF_OPAQUE
    cmp edx, BF_SOLID | BF_OPAQUE
    jne .no
    lea rcx, [blk_shape]
    cmp byte [rcx + rax], SH_CUBE
    jne .no
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

vw_overlays:
    PROC_BEGIN
    cmp dword [render_eye_medium], 1
    jne .dry
    or dword [view_overlays], VO_WATER
    call vw_water_veil
.dry:
    cmp dword [p_fire], 0
    jle .no_fire
    cmp dword [p_dead], 0
    jne .no_fire
    or dword [view_overlays], VO_FIRE
    mov ecx, 40                      ; left flame
    xor edx, edx
    call vw_flame
    mov ecx, 320                     ; right flame, mirrored
    mov edx, 15
    call vw_flame
.no_fire:
    call vw_buried
    test eax, eax
    jz .done
    or dword [view_overlays], VO_BURIED
    call vw_grass_cover
.done:
    PROC_END

; 1.12's underwater sheet (renderWaterOverlayTexture): Blockcraft's own
; misc/underwater, tiled 4 times over two blocks at half a block ahead in the
; hand's view, lit by the eye's light, half its own alpha, panned as the view
; turns (u = -yaw / 64, v = pitch / 64 in 1.12's degrees)
vw_water_veil:
    PROC_BEGIN 32                    ; 0 light, 4 pan u
    call vw_eye_light
    movd xmm5, eax
    pshuflw xmm5, xmm5, 0
    movss xmm0, [yaw]                ; 1.12's yaw is the other way round
    mulss xmm0, [f_pan]
    roundss xmm1, xmm0, 1
    subss xmm0, xmm1
    movss LV(4), xmm0
    movss xmm1, [pitch]              ; and so is its pitch
    mulss xmm1, [f_pan]
    mulss xmm1, [f_neg1]
    roundss xmm2, xmm1, 1
    subss xmm1, xmm2
    ; texel (16.16) of pixel (0, 0): u = pan + 2 - 2x, v = pan + 2 - 2y with
    ; x = (px - 319.5) w / 2, y = (179.5 - py) w / 2, w the pixel's width
    addss xmm1, [f_2]
    movss xmm2, [vw_pix_water]
    mulss xmm2, [f_cy]
    subss xmm1, xmm2
    mulss xmm1, [f_veil_fix]
    cvtss2si r14d, xmm1              ; v of the first row
    movss xmm0, LV(4)
    addss xmm0, [f_2]
    movss xmm2, [vw_pix_water]
    mulss xmm2, [f_cx]
    addss xmm0, xmm2
    mulss xmm0, [f_veil_fix]
    cvtss2si r12d, xmm0              ; u of the first column
    movss xmm0, [vw_pix_water]
    mulss xmm0, [f_veil_fix]
    cvtss2si r13d, xmm0              ; texels per pixel
    lea rsi, [art_underwater]
    lea rdi, [framebuf]
    mov ebp, SCR_H
.row:
    mov r8d, r14d
    shr r8d, 16
    and r8d, UNDERWATER_SIZE - 1
    imul r8d, r8d, UNDERWATER_SIZE
    mov r9d, r12d
    mov r15d, SCR_W
.pixel:
    mov eax, r9d
    shr eax, 16
    and eax, UNDERWATER_SIZE - 1
    add eax, r8d
    mov eax, [rsi + rax * 4]
    movd xmm0, eax
    pmovzxbw xmm0, xmm0
    pmullw xmm0, xmm5
    psrlw xmm0, 8                    ; lit
    shr eax, 24
    imul eax, eax, 257
    shr eax, 9                       ; half its alpha, in 256ths
    movd xmm1, eax
    pshuflw xmm1, xmm1, 0
    pmullw xmm0, xmm1
    neg eax
    add eax, 256
    movd xmm2, eax
    pshuflw xmm2, xmm2, 0
    movd xmm3, dword [rdi]
    pmovzxbw xmm3, xmm3
    pmullw xmm3, xmm2
    paddw xmm0, xmm3
    psrlw xmm0, 8
    packuswb xmm0, xmm0
    movd [rdi], xmm0
    add rdi, 4
    sub r9d, r13d                    ; u falls to the right
    dec r15d
    jnz .pixel
    add r14d, r13d                   ; v grows downwards
    dec ebp
    jnz .row
    PROC_END

; one flame over the lower view at x = ecx; edx = 15 mirrors it
%define FLAME_W 280
%define FLAME_H 200
%define FLAME_Y 212
vw_flame:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    lea rsi, [tiles + T_FIRE * 1024]
    mov r14d, FLAME_Y
.row:
    mov eax, r14d
    sub eax, FLAME_Y
    shl eax, 4
    xor edx, edx
    mov ecx, FLAME_H
    div ecx
    shl eax, 4
    mov r8d, eax                     ; texel row
    imul r9d, r14d, SCR_W
    add r9d, r12d
    lea rdi, [framebuf]
    lea rdi, [rdi + r9 * 4]
    xor r15d, r15d                   ; x in the quad
.pixel:
    mov eax, r15d
    shl eax, 4
    xor edx, edx
    mov ecx, FLAME_W
    div ecx
    xor eax, r13d
    add eax, r8d
    mov eax, [rsi + rax * 4]
    test eax, eax
    jz .next
    ; 3/4 flame over 1/4 of the view
    mov ecx, [rdi + r15 * 4]
    shr ecx, 2
    and ecx, 0x3F3F3F
    mov edx, eax
    shr edx, 2
    and edx, 0x3F3F3F
    and eax, 0x00FFFFFF
    sub eax, edx
    add eax, ecx
    mov [rdi + r15 * 4], eax
.next:
    inc r15d
    cmp r15d, FLAME_W
    jb .pixel
    inc r14d
    cmp r14d, SCR_H
    jb .row
    PROC_END

; the eyes are inside a block: nothing but a dark grass block's side
vw_grass_cover:
    PROC_BEGIN
    lea rsi, [tiles + T_GRASS_SIDE * 1024]
    lea rdi, [framebuf]
    xor r12d, r12d                   ; y
.row:
    mov eax, r12d
    xor edx, edx
    mov ecx, 23                      ; pixels per texel
    div ecx
    and eax, 15
    shl eax, 4
    mov r8d, eax
    xor r13d, r13d
.pixel:
    mov eax, r13d
    xor edx, edx
    mov ecx, 23
    div ecx
    and eax, 15
    add eax, r8d
    mov eax, [rsi + rax * 4]
    mov edx, eax                     ; 3/8 of its colour
    shr eax, 2
    and eax, 0x3F3F3F
    shr edx, 3
    and edx, 0x1F1F1F
    add eax, edx
    mov [rdi], eax
    add rdi, 4
    inc r13d
    cmp r13d, SCR_W
    jb .pixel
    inc r12d
    cmp r12d, SCR_H
    jb .row
    PROC_END

; ---------------------------------------------------------------- anaglyph
; red / cyan from one picture: each pixel's depth shifts the two eyes apart.
; Colours are first dulled the way the old 3D mode did, so that strong reds
; and cyans do not vanish for one eye.
vw_anaglyph:
    PROC_BEGIN
    xor r15d, r15d                   ; disparity scale 0 over the grass cover
    test dword [view_overlays], VO_BURIED
    jnz .flat
    mov r15d, [f_ana_k]
.flat:
    lea rdi, [framebuf]
    lea r14, [zbuf]
    mov ebp, SCR_H
.row:
    xor ecx, ecx
.split:
    mov eax, [rdi + rcx * 4]
    movzx r8d, al                    ; blue
    mov r9d, eax
    shr r9d, 8
    and r9d, 255                     ; green
    shr eax, 16
    movzx r10d, al                   ; red
    imul r11d, r10d, 77
    imul edx, r9d, 151
    add r11d, edx
    imul edx, r8d, 28
    add r11d, edx
    shr r11d, 8
    shl r11d, 16                     ; the left eye's red
    lea rdx, [vw_line_r]
    mov [rdx + rcx * 4], r11d
    imul r10d, r10d, 77
    imul r9d, r9d, 179
    add r9d, r10d
    and r9d, 0xFF00                  ; green of the right eye, in place
    imul r8d, r8d, 179
    add r8d, r10d
    shr r8d, 8
    or r9d, r8d
    lea rdx, [vw_line_gb]
    mov [rdx + rcx * 4], r9d
    inc ecx
    cmp ecx, SCR_W
    jb .split
    movd xmm3, r15d
    xor ecx, ecx
.merge:
    movss xmm0, [f_1]
    divss xmm0, [r14 + rcx * 4]
    subss xmm0, [f_ana_conv]
    mulss xmm0, xmm3                 ; pixels apart, + for near things
    maxss xmm0, [f_ana_min]
    minss xmm0, [f_ana_max]
    cvtss2si eax, xmm0
    mov r8d, ecx
    sub r8d, eax                     ; the left eye sees near things further
    jns .l_low                       ; right
    xor r8d, r8d
.l_low:
    mov edx, SCR_W - 1
    cmp r8d, edx
    cmovg r8d, edx
    mov r9d, ecx
    add r9d, eax
    jns .r_low
    xor r9d, r9d
.r_low:
    cmp r9d, edx
    cmovg r9d, edx
    lea rdx, [vw_line_r]
    mov eax, [rdx + r8 * 4]
    lea rdx, [vw_line_gb]
    or eax, [rdx + r9 * 4]
    mov [rdi + rcx * 4], eax
    inc ecx
    cmp ecx, SCR_W
    jb .merge
    add rdi, SCR_W * 4
    add r14, SCR_W * 4
    dec ebp
    jnz .row
    PROC_END
