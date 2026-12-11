; Blockcraft ASM - entities drawn into framebuf against zbuf: box models, block
; cubes, sprites, paintings, shadows, flames and the third-person player.
; Owner: P17 ENTRENDER.
;
; render_entities() runs after the world is traced. Every solid thing is an
; oriented box: the pixels of its screen rectangle cast the same ray as the
; ray caster (parameter = depth, comparable with zbuf), enter the box, and look
; up the texel of the face; a see-through texel lets the ray reach the far
; face. One thread, after the ray threads are idle.
;
; For other modules (particles): ent_camera_setup, ent_env_at, ent_light_at,
; ent_sprite, ent_water_on / ent_water_y (see render/entrender.inc).
; ent_project(xmm0 x, xmm1 y, xmm2 z) -> eax in front; ent_proj = screen x,
; screen y, depth.
%include "common.inc"
%include "art/models.inc"
%include "entity/entdata.inc"
%include "entity/tntdata.inc"
%include "render/entrender.inc"
%include "render/held.inc"

global render_entities, ent_camera_setup, ent_project, ent_proj
global ent_sprite, ent_env_at, ent_light_at, ent_anim_tick
global ent_water_on, ent_water_y, ent_drawn, ent_pixels, ent_partial
global er_held_world, er_held_arm      ; the last thing held (tests)

INIT ent_init
TICK ent_anim_tick

; face descriptor of the box being drawn
%define FD_PTR       0                   ; dq texels (0 = see-through face)
%define FD_W         8
%define FD_H         12
%define FD_STRIDE    16
%define FD_COL       20                  ; which texel coordinate runs across (0 x, 8 z)
%define FD_ROW       24                  ; and down (4 y, 8 z)
%define FD_CM        28                  ; flip: texel = (t ^ CM) + CB
%define FD_CB        32
%define FD_RM        36
%define FD_RB        40
%define FD_MUL       48                  ; 4 words B G R A, x256
%define FD_ADD       56
%define FD_SIZE      64

; locals of ent_box_draw: 0 saved xmm, 160 texel coordinates
%define L_TC         160

section .rdata align=16
er_abs4:      dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
er_eps4:      dd 1.0e-8, 1.0e-8, 1.0e-8, 1.0e-8
er_one4:      dd 1.0, 1.0, 1.0, 1.0
er_near4:     dd 0.05, 0.05, 0.05, 0.05
er_big4:      dd 1.0e30, 1.0e30, 1.0e30, 1.0e30
er_negbig4:   dd -1.0e30, -1.0e30, -1.0e30, -1.0e30
er_centre4:   dd 319.5, 179.5, 319.5, 179.5
er_scale4:    dd 257.06941, 257.06941, 257.06941, 257.06941   ; 1 / pixel scale
er_zero4:     dd 0.0, 0.0, 0.0, 0.0
er_hi4:       dd 640.0, 360.0, 640.0, 360.0
er_max4:      dd 639.0, 359.0, 639.0, 359.0
er_neg4:      dd -1.0, -1.0, -1.0, -1.0
er_l1:        dd 0.161690, 0.808452, -0.565916, 0.0   ; the two lights of the models
er_l2:        dd -0.161690, 0.808452, 0.565916, 0.0
er_identity:  dd 1.0, 0.0, 0.0, 0.0
              dd 0.0, 1.0, 0.0, 0.0
              dd 0.0, 0.0, 1.0, 0.0
align 4
er_s:         dd 0.0038900               ; the ray caster's pixel scale
er_inv_s:     dd 257.06941
er_cx:        dd 319.5
er_cy:        dd 179.5
er_near:      dd 0.05
er_tan_h:     dd 1.2452
er_tan_v:     dd 0.7002
er_mar_h:     dd 1.6
er_mar_v:     dd 1.23
f_0:          dd 0.0
f_001:        dd 0.001
f_neg001:     dd -0.001
f_002:        dd 0.02
f_005:        dd 0.05
f_neg005:     dd -0.05
f_0625:       dd 0.0625
f_008:        dd 0.008
f_004:        dd 0.004
f_farmland:   dd 0.9375
f_01:         dd 0.1
f_015:        dd 0.15
f_025:        dd 0.25
f_03:         dd 0.3
f_04:         dd 0.4
f_05:         dd 0.5
f_06:         dd 0.6
f_07:         dd 0.7
f_075:        dd 0.75
f_08:         dd 0.8
f_09:         dd 0.9
f_1:          dd 1.0
f_1_12:       dd 0.083333333
f_4_3:        dd 1.3333333
f_5_6:        dd 0.83333333
f_neg90:      dd -90.0
f_180:        dd 180.0
f_held_x:     dd 0.0625
f_held_z:     dd -0.625
f_held_y:     dd 0.125
f_neg1:       dd -1.0
f_2:          dd 2.0
f_205:        dd 2.05
f_22:         dd 2.2
f_25:         dd 2.5
f_27:         dd 2.7
f_4:          dd 4.0
f_8:          dd 8.0
f_10:         dd 10.0
f_20:         dd 20.0
f_40:         dd 40.0
f_100:        dd 100.0
f_160:        dd 160.0
f_256:        dd 256.0
f_far_test:   dd 1.0e29
er_shadow_far: dd 1600.0                 ; 40 blocks, squared
f_18:         dd 1.8
f_pi:         dd 3.14159265
f_2pi:        dd 6.2831853
f_inv_2pi:    dd 0.15915494
f_limb_wrap:  dd 628.31853
f_gait:       dd 0.6662
f_turn:       dd 0.3
f_head_max:   dd 1.309                   ; 75 degrees
f_head_ease:  dd 0.8727                  ; 50 degrees
f_neg_head:   dd -1.309
f_moving:     dd 0.0025
f_murk_k:     dd 11.0
f_lava_k:     dd 40.0
; item spin and arrow, TNT numbers
f_arrow_back: dd 0.44
f_tnt:        dd 0.98
f_049:        dd 0.49
f_hurt_h:     dd 0.12
f_shake_f:    dd 2.5
f_078:        dd 0.7853982
; face tables
er_face_in:   db MF_RIGHT, MF_LEFT, MF_BOTTOM, MF_TOP, MF_BACK, MF_FRONT
er_face_out:  db MF_LEFT, MF_RIGHT, MF_TOP, MF_BOTTOM, MF_FRONT, MF_BACK
; faces of the +axis and -axis of x, y, z
er_axis_face: db MF_LEFT, MF_RIGHT, MF_TOP, MF_BOTTOM, MF_FRONT, MF_BACK
; per face: across (offset, flip), down (offset, flip)
er_uvtab:
    db 0, 0, 4, 1                        ; front
    db 0, 1, 4, 1                        ; back
    db 8, 0, 4, 1                        ; right
    db 8, 1, 4, 1                        ; left
    db 0, 0, 8, 0                        ; top
    db 0, 0, 8, 0                        ; bottom
; which of a block's four tiles each face shows (top, bottom, side, front)
er_face_tile: db 3, 2, 2, 2, 0, 1
align 4
er_uw:        dd 255, 205, 150           ; under water: blue, green, red
; where the copies of a dropped stack sit
er_copies:    dd 0.0, 0.0, 0.0
              dd 0.09, 0.06, -0.07
              dd -0.08, 0.03, 0.08
              dd 0.02, 0.12, 0.05

section .bss
alignb 16
c_pos:        resd 4                     ; the eye
c_fwd:        resd 4                     ; view axis
c_rgt:        resd 4                     ; screen right
c_dwn:        resd 4                     ; screen down
c_du:         resd 4                     ; ray step per pixel across
c_dv:         resd 4                     ; and down
c_base:       resd 4                     ; ray through pixel (0, 0)
bj_row:       resd 12                    ; box rotation, rows
bj_col:       resd 12                    ; and columns
bj_t:         resd 4                     ; low corner
bj_s:         resd 4                     ; size
bj_k:         resd 4                     ; texels per block along each axis
bj_d0:        resd 4
bj_dy:        resd 4
er_c0:        resd 4
er_e:         resd 12
er_corner:    resd 32
er_pos:       resd 4                     ; interpolated entity position
er_v:         resd 4
er_bc:        resd 4                     ; yaw box: bottom centre
er_bs:        resd 4                     ; and size
er_sp:        resb SP_BYTES
er_flame_flip:  resd 1                   ; 15 mirrors the layer being drawn
er_flame_limit: resd 1                   ; blend over what is no farther
er_flame_h:     resd 2                   ; the camera's level forward (x, z)
alignb 16
er_anim:      resb MA_BYTES
bj_face:      resb 6 * FD_SIZE
bj_glow:      resq 1
rc_x0:        resd 1
rc_y0:        resd 1
rc_x1:        resd 1
rc_y1:        resd 1
ent_proj:     resd 3
ent_partial:  resd 1
ent_drawn:    resd 1                     ; entities in view this frame
ent_pixels:   resd 1                     ; pixels they covered
es_lum:       resd 1                     ; 0..256
es_tint:      resd 1
es_tw:        resd 1                     ; tint weight 0..256
es_fog:       resd 1
es_fw:        resd 1                     ; fog weight 0..256
es_uw:        resd 1                     ; under water colour cast
ent_water_on: resd 1                     ; below ent_water_y a surface is in front
ent_water_y:  resd 1
er_wdy:       resd 1
er_mx:        resb MX_BYTES
pl_gait:      resd 3                     ; limb, amount, body yaw of the player
pl_lx:        resd 1
pl_lz:        resd 1
pl_valid:     resd 1
alignb 16
er_draw:      resb HD_SIZE
er_view:      resd 16                    ; world -> camera, x right y up z back
er_held_world: resd 16                   ; the held item's model -> world
er_held_arm:  resb MX_BYTES              ; and the arm that holds it

section .text

; ================================================================ setup
ent_init:
    mov rax, [ety_rows_ptr]
%macro RENDERER 2
    lea rcx, [%2]
    mov [rax + %1 * ETY_SIZE + ETY_RENDER], rcx
%endmacro
    RENDERER ET_ITEM, er_item
    RENDERER ET_ARROW, er_arrow
    RENDERER ET_TNT, er_tnt
    RENDERER ET_PAINTING, er_painting
    RENDERER ET_ZOMBIE, er_mob
    RENDERER ET_SKELETON, er_mob
    RENDERER ET_SPIDER, er_mob
    RENDERER ET_CREEPER, er_mob
    RENDERER ET_PIG, er_mob
    RENDERER ET_SHEEP, er_mob
    RENDERER ET_GIANT, er_mob
    ret

; the camera basis of this frame and the partial tick
ent_camera_setup:
    PROC_BEGIN 32                    ; 0 sin yaw, 4 cos yaw, 8 sin p, 12 cos p
    movss xmm0, [cam_yaw]
    call math_sincos
    movss LV(0), xmm0
    movss LV(4), xmm1
    movss xmm0, [cam_pitch]
    call math_sincos
    movss LV(8), xmm0
    movss LV(12), xmm1
    xor eax, eax
    ; forward
    movss xmm0, LV(0)
    mulss xmm0, LV(12)
    movss [c_fwd], xmm0
    mov ecx, LV(8)
    mov [c_fwd + 4], ecx
    movss xmm0, LV(4)
    mulss xmm0, LV(12)
    movss [c_fwd + 8], xmm0
    mov [c_fwd + 12], eax
    ; right
    movss xmm0, LV(4)
    mulss xmm0, [f_neg1]
    movss [c_rgt], xmm0
    mov [c_rgt + 4], eax
    mov ecx, LV(0)
    mov [c_rgt + 8], ecx
    mov [c_rgt + 12], eax
    ; down
    movss xmm0, LV(0)
    mulss xmm0, LV(8)
    movss [c_dwn], xmm0
    movss xmm0, LV(12)
    mulss xmm0, [f_neg1]
    movss [c_dwn + 4], xmm0
    movss xmm0, LV(4)
    mulss xmm0, LV(8)
    movss [c_dwn + 8], xmm0
    mov [c_dwn + 12], eax
    ; eye
    mov ecx, [cam_x]
    mov [c_pos], ecx
    mov ecx, [cam_y]
    mov [c_pos + 4], ecx
    mov ecx, [cam_z]
    mov [c_pos + 8], ecx
    mov [c_pos + 12], eax
    ; ray = base + du * x + dv * y
    movss xmm0, [er_s]
    shufps xmm0, xmm0, 0
    movaps xmm1, [c_rgt]
    mulps xmm1, xmm0
    movaps [c_du], xmm1
    movaps xmm2, [c_dwn]
    mulps xmm2, xmm0
    movaps [c_dv], xmm2
    movss xmm0, [er_cx]
    shufps xmm0, xmm0, 0
    mulps xmm1, xmm0
    movss xmm0, [er_cy]
    shufps xmm0, xmm0, 0
    mulps xmm2, xmm0
    movaps xmm0, [c_fwd]
    subps xmm0, xmm1
    subps xmm0, xmm2
    movaps [c_base], xmm0
    ; how far into the next tick
    movss xmm0, [tick_accum]
    mulss xmm0, [f_20]
    maxss xmm0, [f_0]
    minss xmm0, [f_1]
    movss [ent_partial], xmm0
    PROC_END

; xmm0 = world vector -> (right, down, forward, 0). leaf: xmm0-xmm2
er_to_cam:
    movaps xmm1, xmm0
    movaps xmm2, xmm0
    dpps xmm0, [c_rgt], 0x71
    dpps xmm1, [c_dwn], 0x72
    dpps xmm2, [c_fwd], 0x74
    orps xmm0, xmm1
    orps xmm0, xmm2
    ret

; xmm0 = world vector -> the box's axes (transpose). leaf: xmm0-xmm2
er_to_box:
    movaps xmm1, xmm0
    movaps xmm2, xmm0
    shufps xmm1, xmm1, 0x00
    shufps xmm2, xmm2, 0x55
    shufps xmm0, xmm0, 0xAA
    mulps xmm1, [bj_row]
    mulps xmm2, [bj_row + 16]
    mulps xmm0, [bj_row + 32]
    addps xmm0, xmm1
    addps xmm0, xmm2
    ret

; eax = 1 if the point (xmm0, xmm1, xmm2) is in front; fills ent_proj. leaf
ent_project:
    unpcklps xmm0, xmm1
    xorps xmm3, xmm3
    movss xmm3, xmm2
    movlhps xmm0, xmm3
    subps xmm0, [c_pos]
    call er_to_cam
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0xAA              ; depth
    movss [ent_proj + 8], xmm1
    comiss xmm1, [er_near]
    jb .behind
    movss xmm2, [er_inv_s]
    divss xmm2, xmm1
    movaps xmm3, xmm0
    shufps xmm3, xmm3, 0x55              ; down
    mulss xmm0, xmm2
    mulss xmm3, xmm2
    addss xmm0, [er_cx]
    addss xmm3, [er_cy]
    movss [ent_proj], xmm0
    movss [ent_proj + 4], xmm3
    mov eax, 1
    ret
.behind:
    xor eax, eax
    ret

; ================================================================ one box
; columns of bj_row into bj_col. leaf: xmm0-xmm3
er_columns:
    movaps xmm0, [bj_row]
    movaps xmm1, xmm0
    unpcklps xmm0, [bj_row + 16]
    unpckhps xmm1, [bj_row + 16]
    movaps xmm2, [bj_row + 32]
    movaps xmm3, xmm0
    shufps xmm3, xmm2, 0xC4
    movaps [bj_col], xmm3
    movaps xmm3, xmm0
    shufps xmm3, xmm2, 0xDE
    movaps [bj_col + 16], xmm3
    shufps xmm1, xmm2, 0xE4
    movaps [bj_col + 32], xmm1
    ret

; grow the rectangle (xmm4 low, xmm5 high) by the camera point xmm0
er_rect_add:
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0xAA
    movaps xmm2, [er_scale4]
    divps xmm2, xmm1
    mulps xmm0, xmm2
    movlhps xmm0, xmm0
    addps xmm0, [er_centre4]
    minps xmm4, xmm0
    maxps xmm5, xmm0
    ret

; add the point where the edge between corners %1 and %2 meets the near plane
%macro ER_EDGE 2
    movss xmm0, [er_corner + %1 * 16 + 8]
    movss xmm1, [er_corner + %2 * 16 + 8]
    subss xmm0, [er_near]
    subss xmm1, [er_near]
    movd eax, xmm0
    movd edx, xmm1
    xor eax, edx
    jns %%same
    movss xmm2, xmm0
    subss xmm2, xmm1
    divss xmm0, xmm2                 ; share of the way to the other end
    shufps xmm0, xmm0, 0
    movaps xmm1, [er_corner + %2 * 16]
    subps xmm1, [er_corner + %1 * 16]
    mulps xmm1, xmm0
    addps xmm1, [er_corner + %1 * 16]
    movaps xmm0, xmm1
    blendps xmm0, [er_near4], 4
    call er_rect_add
    mov r8d, 1
%%same:
%endmacro

; the screen rectangle rc_* of the box (bj_col, bj_t, bj_s), clipped at the
; near plane. eax = 0 if nothing of it is on screen. leaf: xmm0-xmm5
er_box_rect:
    movaps xmm0, [bj_t]
    subps xmm0, [c_pos]
    call er_to_cam
    movaps [er_c0], xmm0
%assign a 0
%rep 3
    movss xmm0, [bj_s + a * 4]
    shufps xmm0, xmm0, 0
    mulps xmm0, [bj_col + a * 16]
    call er_to_cam
    movaps [er_e + a * 16], xmm0
%assign a a + 1
%endrep
%assign i 0
%rep 8
    movaps xmm0, [er_c0]
  %if i & 1
    addps xmm0, [er_e]
  %endif
  %if i & 2
    addps xmm0, [er_e + 16]
  %endif
  %if i & 4
    addps xmm0, [er_e + 32]
  %endif
    movaps [er_corner + i * 16], xmm0
%assign i i + 1
%endrep
    movaps xmm4, [er_big4]
    movaps xmm5, [er_negbig4]
    xor r8d, r8d
    lea r9, [er_corner]
    xor ecx, ecx
.corner:
    mov eax, ecx
    shl eax, 4
    movaps xmm0, [r9 + rax]
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0xAA
    comiss xmm1, [er_near]
    jb .corner_next
    call er_rect_add
    mov r8d, 1
.corner_next:
    inc ecx
    cmp ecx, 8
    jb .corner
    ; edges that cross the near plane
    ER_EDGE 0, 1
    ER_EDGE 0, 2
    ER_EDGE 0, 4
    ER_EDGE 1, 3
    ER_EDGE 1, 5
    ER_EDGE 2, 3
    ER_EDGE 2, 6
    ER_EDGE 3, 7
    ER_EDGE 4, 5
    ER_EDGE 4, 6
    ER_EDGE 5, 7
    ER_EDGE 6, 7
    test r8d, r8d
    jz .none
    maxps xmm4, [er_zero4]
    minps xmm4, [er_hi4]
    maxps xmm5, [er_neg4]
    minps xmm5, [er_max4]
    roundps xmm4, xmm4, 2
    roundps xmm5, xmm5, 1
    cvttps2dq xmm4, xmm4
    cvttps2dq xmm5, xmm5
    movd eax, xmm4
    movd edx, xmm5
    mov [rc_x0], eax
    mov [rc_x1], edx
    cmp eax, edx
    jg .none
    pextrd eax, xmm4, 1
    pextrd edx, xmm5, 1
    mov [rc_y0], eax
    mov [rc_y1], edx
    cmp eax, edx
    jg .none
    mov eax, 1
    ret
.none:
    xor eax, eax
    ret

; one channel of er_colour (0 blue, 1 green, 2 red): r8 multiplier, r9 tint
; share in; the words are collected in r10 (multiplier) and r11 (adder)
%macro ER_CHANNEL 1
    mov eax, [es_tint]
    shr eax, %1 * 8
    and eax, 255
    imul eax, r9d
    shr eax, 8
    mov edx, [es_fog]
    shr edx, %1 * 8
    and edx, 255
    imul edx, [es_fw]
    add eax, edx                     ; adder
    mov ecx, r8d
    cmp dword [es_uw], 0
    je %%dry
    imul ecx, [er_uw + %1 * 4]
    shr ecx, 8
    imul eax, [er_uw + %1 * 4]
    shr eax, 8
%%dry:
    shl rax, %1 * 16
    or r11, rax
    shl rcx, %1 * 16
    or r10, rcx
%endmacro

; the colour of a face: ecx = brightness 0..256 -> rax multiplier, rdx adder
; (4 words, x256) from tint, fog and the water cast. leaf: eax ecx edx r8-r11
er_colour:
    mov eax, 256
    sub eax, [es_tw]
    mov edx, 256
    sub edx, [es_fw]
    imul eax, edx
    shr eax, 8
    imul eax, ecx
    shr eax, 8
    mov r8d, eax                     ; multiplier
    mov r9d, 256
    sub r9d, [es_fw]
    imul r9d, [es_tw]
    xor r10, r10
    xor r11, r11
    ER_CHANNEL 0
    ER_CHANNEL 1
    ER_CHANNEL 2
    mov rax, r10
    mov rdx, r11
    ret

; light the faces of the box: two directional lights times es_lum
er_shade:
    PROC_BEGIN
    xor ebx, ebx                     ; axis
.axis:
    mov eax, ebx
    shl eax, 4
    lea rcx, [bj_col]
    movaps xmm0, [rcx + rax]
    movaps xmm1, xmm0
    dpps xmm0, [er_l1], 0x71
    dpps xmm1, [er_l2], 0x71
    xorps xmm2, xmm2
    movaps xmm3, xmm0
    maxss xmm3, xmm2
    movaps xmm4, xmm1
    maxss xmm4, xmm2
    addss xmm3, xmm4                 ; light on the + face
    xorps xmm4, xmm4
    subss xmm4, xmm0
    maxss xmm4, xmm2
    xorps xmm5, xmm5
    subss xmm5, xmm1
    maxss xmm5, xmm2
    addss xmm4, xmm5                 ; on the - face
    xor esi, esi                     ; 0 +, 1 -
.side:
    movaps xmm0, xmm3
    test esi, esi
    jz .have
    movaps xmm0, xmm4
.have:
    mulss xmm0, [f_06]
    addss xmm0, [f_04]
    minss xmm0, [f_1]
    mulss xmm0, [f_256]
    cvttss2si ecx, xmm0
    imul ecx, [es_lum]
    shr ecx, 8
    call er_colour
    lea r8d, [rbx + rbx]
    add r8d, esi
    lea rcx, [er_axis_face]
    movzx r8d, byte [rcx + r8]
    shl r8d, 6
    lea rcx, [bj_face]
    mov [rcx + r8 + FD_MUL], rax
    mov [rcx + r8 + FD_ADD], rdx
    inc esi
    cmp esi, 2
    jb .side
    inc ebx
    cmp ebx, 3
    jb .axis
    mov ecx, 256
    call er_colour
    mov [bj_glow], rax
    PROC_END

; texture mapping of the six faces for r8d x r9d x r10d texels (x, y, z);
; needs bj_s. Strides default to the face width. leaf: eax ecx edx r11 xmm0
er_set_uv:
    xor ecx, ecx
.face:
    mov eax, ecx
    shl eax, 6
    lea r11, [bj_face]
    add r11, rax
    mov eax, r8d                     ; width
    cmp ecx, MF_RIGHT
    jb .w
    cmp ecx, MF_TOP
    jae .w
    mov eax, r10d
.w:
    mov [r11 + FD_W], eax
    mov [r11 + FD_STRIDE], eax
    mov edx, r9d                     ; height
    cmp ecx, MF_TOP
    jb .h
    mov edx, r10d
.h:
    mov [r11 + FD_H], edx
    push rdx
    push rax
    lea rax, [er_uvtab]
    lea rax, [rax + rcx * 4]
    movzx edx, byte [rax]
    mov [r11 + FD_COL], edx
    movzx edx, byte [rax + 2]
    mov [r11 + FD_ROW], edx
    movzx edx, byte [rax + 1]
    neg edx                          ; 0 or -1
    mov [r11 + FD_CM], edx
    and edx, [rsp]
    mov [r11 + FD_CB], edx
    movzx edx, byte [rax + 3]
    neg edx
    mov [r11 + FD_RM], edx
    and edx, [rsp + 8]
    mov [r11 + FD_RB], edx
    add rsp, 16
    inc ecx
    cmp ecx, 6
    jb .face
    cvtsi2ss xmm0, r8d
    divss xmm0, [bj_s]
    movss [bj_k], xmm0
    cvtsi2ss xmm0, r9d
    divss xmm0, [bj_s + 4]
    movss [bj_k + 4], xmm0
    cvtsi2ss xmm0, r10d
    divss xmm0, [bj_s + 8]
    movss [bj_k + 8], xmm0
    mov dword [bj_k + 12], 0
    ret

; eax = face -> eax = texel where the ray is at distance %1 (all lanes), rbx =
; the face. Uses xmm1 (ray direction), xmm11 (origin), xmm12 (texels/block)
%macro FETCH 1
    movaps xmm0, xmm1
    mulps xmm0, %1
    addps xmm0, xmm11
    mulps xmm0, xmm12
    cvttps2dq xmm0, xmm0
    movdqu LV(L_TC), xmm0
    shl eax, 6
    lea rbx, [bj_face]
    add rbx, rax
    xor eax, eax
    cmp qword [rbx + FD_PTR], 0
    je %%done
    xor r8d, r8d
    mov edx, [rbx + FD_COL]
    mov eax, LV(L_TC + rdx)
    test eax, eax
    cmovs eax, r8d
    mov edx, [rbx + FD_W]
    dec edx
    cmp eax, edx
    cmovg eax, edx
    xor eax, [rbx + FD_CM]
    add eax, [rbx + FD_CB]
    mov edx, [rbx + FD_ROW]
    mov edx, LV(L_TC + rdx)
    test edx, edx
    cmovs edx, r8d
    mov r9d, [rbx + FD_H]
    dec r9d
    cmp edx, r9d
    cmovg edx, r9d
    xor edx, [rbx + FD_RM]
    add edx, [rbx + FD_RB]
    imul edx, [rbx + FD_STRIDE]
    add eax, edx
    mov rdx, [rbx + FD_PTR]
    mov eax, [rdx + rax * 4]
%%done:
%endmacro

; draw the box described by bj_row / bj_col / bj_t / bj_s / bj_k / bj_face
ent_box_draw:
    PROC_BEGIN 192
    SAVE_XMM 10, 0
    call er_box_rect
    test eax, eax
    jz .out
    ; the eye and the ray in the box's own axes
    movaps xmm0, [c_pos]
    subps xmm0, [bj_t]
    call er_to_box
    movaps xmm11, xmm0               ; origin
    xorps xmm9, xmm9
    subps xmm9, xmm11
    blendps xmm9, [er_near4], 8      ; 4th slab: the near plane
    movaps xmm10, [bj_s]
    subps xmm10, xmm11
    blendps xmm10, [er_big4], 8
    movaps xmm0, [c_base]
    call er_to_box
    blendps xmm0, [er_one4], 8
    movaps [bj_d0], xmm0
    movaps xmm0, [c_du]
    call er_to_box
    movaps xmm8, xmm0
    movaps xmm0, [c_dv]
    call er_to_box
    movaps [bj_dy], xmm0
    movaps xmm12, [bj_k]
    mov r15d, [rc_x0]
    mov r12d, [rc_x1]
    mov r13d, [rc_y0]
    mov r14d, [rc_y1]
.row:
    cmp r13d, r14d
    jg .out
    cvtsi2ss xmm0, r13d
    movss xmm1, xmm0
    mulss xmm1, [c_dv + 4]
    addss xmm1, [c_base + 4]
    movss [er_wdy], xmm1             ; world slope of this row
    shufps xmm0, xmm0, 0
    mulps xmm0, [bj_dy]
    addps xmm0, [bj_d0]
    cvtsi2ss xmm1, r15d
    shufps xmm1, xmm1, 0
    mulps xmm1, xmm8
    addps xmm0, xmm1
    movaps xmm7, xmm0                ; ray direction at the first pixel
    imul eax, r13d, SCR_W * 4
    lea rsi, [zbuf]
    add rsi, rax
    lea rdi, [framebuf]
    add rdi, rax
    mov ecx, r15d
.pixel:
    ; no component of the direction may be zero
    movaps xmm0, xmm7
    andps xmm0, [er_abs4]
    cmpltps xmm0, [er_eps4]
    movaps xmm1, xmm0
    andps xmm0, [er_eps4]
    andnps xmm1, xmm7
    orps xmm1, xmm0                  ; xmm1 = direction
    movaps xmm0, [er_one4]
    divps xmm0, xmm1
    movaps xmm2, xmm9
    mulps xmm2, xmm0
    mulps xmm0, xmm10
    movaps xmm3, xmm2
    minps xmm3, xmm0                 ; entry of each slab
    maxps xmm2, xmm0                 ; exit of each slab
    movaps xmm4, xmm3
    shufps xmm4, xmm4, 0x4E
    maxps xmm4, xmm3
    movaps xmm5, xmm4
    shufps xmm5, xmm5, 0xB1
    maxps xmm4, xmm5                 ; t in, in every lane
    movaps xmm5, xmm2
    shufps xmm5, xmm5, 0x4E
    minps xmm5, xmm2
    movaps xmm6, xmm5
    shufps xmm6, xmm6, 0xB1
    minps xmm5, xmm6                 ; t out
    comiss xmm4, xmm5
    ja .next
    comiss xmm4, [rsi + rcx * 4]
    jae .next
    movaps xmm6, xmm3
    cmpeqps xmm6, xmm4
    movmskps eax, xmm6
    bsf eax, eax
    cmp eax, 3
    je .far                          ; the near plane is inside the box
    movmskps edx, xmm1
    bt edx, eax
    adc eax, eax                     ; axis * 2 + going down
    lea rdx, [er_face_in]
    movzx eax, byte [rdx + rax]
    movaps xmm6, xmm4
    FETCH xmm6
    test eax, eax
    jnz .hit
.far:
    comiss xmm5, [rsi + rcx * 4]
    jae .next
    movaps xmm6, xmm2
    cmpeqps xmm6, xmm5
    movmskps eax, xmm6
    bsf eax, eax
    cmp eax, 3
    jae .next
    movmskps edx, xmm1
    bt edx, eax
    adc eax, eax
    lea rdx, [er_face_out]
    movzx eax, byte [rdx + rax]
    movaps xmm6, xmm5
    FETCH xmm6
    test eax, eax
    jz .next
.hit:
    movd xmm0, eax
    pmovzxbw xmm0, xmm0
    bt eax, 24
    jc .glow
    movq xmm4, [rbx + FD_MUL]
    jmp .mul
.glow:
    movq xmm4, [bj_glow]
.mul:
    pmullw xmm0, xmm4
    movq xmm4, [rbx + FD_ADD]
    paddusw xmm0, xmm4
    psrlw xmm0, 8
    packuswb xmm0, xmm0
    cmp dword [ent_water_on], 0
    je .store
    movss xmm4, xmm6
    mulss xmm4, [er_wdy]
    addss xmm4, [c_pos + 4]
    comiss xmm4, [ent_water_y]
    jae .store
    movd xmm4, [rdi + rcx * 4]       ; the surface drawn there shows through
    pavgb xmm0, xmm4
.store:
    movd [rdi + rcx * 4], xmm0
    movss [rsi + rcx * 4], xmm6
    inc dword [ent_pixels]
.next:
    addps xmm7, xmm8
    inc ecx
    cmp ecx, r12d
    jle .pixel
    inc r13d
    jmp .row
.out:
    RESTORE_XMM 10, 0
    PROC_END

; light the current box (textures set) and draw it
er_box_go:
    sub rsp, 40
    call er_columns
    call er_shade
    call ent_box_draw
    add rsp, 40
    ret

; draw model ecx posed by the animation record rdx
er_draw_model:
    PROC_BEGIN 16
    mov r13, rdx
    cmp ecx, NUM_MODELS
    jae .done
    imul eax, ecx, MD_SIZE
    lea r12, [mdl_models]
    add r12, rax
    mov rsi, [r12 + MD_BOXES]
    mov edi, [r12 + MD_COUNT]
.box:
    test edi, edi
    jz .done
    mov rcx, rsi
    mov rdx, r13
    lea r8, [er_mx]
    call mdl_box_matrix
    test eax, eax
    jz .next
%assign r 0
%rep 3
  %assign c 0
  %rep 3
    mov eax, [er_mx + MX_R + r * 12 + c * 4]
    mov [bj_row + r * 16 + c * 4], eax
  %assign c c + 1
  %endrep
    mov dword [bj_row + r * 16 + 12], 0
    mov eax, [er_mx + MX_T + r * 4]
    mov [bj_t + r * 4], eax
    mov eax, [er_mx + MX_S + r * 4]
    mov [bj_s + r * 4], eax
%assign r r + 1
%endrep
    mov dword [bj_t + 12], 0
    mov dword [bj_s + 12], 0
    mov r8d, [rsi + MB_TW]
    mov r9d, [rsi + MB_TH]
    mov r10d, [rsi + MB_TD]
    call er_set_uv
%assign f 0
%rep 6
    mov eax, [rsi + MB_TEX + f * 4]
    lea rcx, [mdl_texels]
    lea rax, [rcx + rax * 4]
    mov [bj_face + f * FD_SIZE + FD_PTR], rax
%assign f f + 1
%endrep
    call er_box_go
.next:
    add rsi, MB_REC
    dec edi
    jmp .box
.done:
    PROC_END

; a box turned by xmm0 about +y: er_bc = centre of its bottom, er_bs = size
er_yaw_box:
    sub rsp, 8
    call math_sincos                 ; xmm0 sin, xmm1 cos
    add rsp, 8
    xor eax, eax
    mov [bj_row + 4], eax
    mov [bj_row + 12], eax
    mov [bj_row + 16], eax
    mov [bj_row + 24], eax
    mov [bj_row + 28], eax
    mov [bj_row + 36], eax
    mov [bj_row + 44], eax
    mov dword [bj_row + 20], 0x3F800000
    movss [bj_row], xmm1
    movss [bj_row + 8], xmm0
    movss [bj_row + 40], xmm1
    xorps xmm2, xmm2
    subss xmm2, xmm0
    movss [bj_row + 32], xmm2
    ; low corner = centre - column x * sx / 2 - column z * sz / 2
    movss xmm2, [er_bs]
    mulss xmm2, [f_05]               ; half x
    movss xmm3, [er_bs + 8]
    mulss xmm3, [f_05]               ; half z
    movss xmm4, xmm1
    mulss xmm4, xmm2
    movss xmm5, xmm0
    mulss xmm5, xmm3
    addss xmm4, xmm5
    movss xmm5, [er_bc]
    subss xmm5, xmm4
    movss [bj_t], xmm5
    mov eax, [er_bc + 4]
    mov [bj_t + 4], eax
    mulss xmm0, xmm2                 ; sin * half x
    mulss xmm1, xmm3                 ; cos * half z
    movss xmm5, [er_bc + 8]
    addss xmm5, xmm0
    subss xmm5, xmm1
    movss [bj_t + 8], xmm5
    mov dword [bj_t + 12], 0
    mov eax, [er_bs]
    mov [bj_s], eax
    mov eax, [er_bs + 4]
    mov [bj_s + 4], eax
    mov eax, [er_bs + 8]
    mov [bj_s + 8], eax
    mov dword [bj_s + 12], 0
    ret

; the tiles of block ecx on the box (bj_s set)
er_block_faces:
    PROC_BEGIN
    mov ebx, ecx
    mov r8d, 16
    mov r9d, 16
    mov r10d, 16
    lea rax, [blk_shape]
    cmp byte [rax + rbx], SH_SLAB
    jne .full
    mov r9d, 8                       ; the lower half of the side tile
.full:
    mov esi, r9d
    call er_set_uv
    xor ecx, ecx
.face:
    lea rax, [er_face_tile]
    movzx eax, byte [rax + rcx]
    lea eax, [rax + rbx * 4]
    lea rdx, [blk_tiles]
    movzx eax, byte [rdx + rax]
    shl eax, 10                      ; 256 texels
    lea rdx, [tiles]
    add rdx, rax
    cmp esi, 8
    jne .set
    cmp ecx, MF_TOP
    jae .set
    add rdx, 8 * 16 * 4
.set:
    mov eax, ecx
    shl eax, 6
    lea r8, [bj_face]
    mov [r8 + rax + FD_PTR], rdx
    mov dword [r8 + rax + FD_STRIDE], 16
    inc ecx
    cmp ecx, 6
    jb .face
    PROC_END

; ================================================================ environment
; fog and medium for something at (xmm0, xmm1, xmm2); no tint, no water.
; leaf: eax ecx xmm0-xmm5
ent_env_at:
    xor eax, eax
    mov [es_tw], eax
    mov [es_tint], eax
    mov [es_uw], eax
    mov [ent_water_on], eax
    cmp dword [render_eye_medium], 0
    jne .medium
    subss xmm0, [c_pos]
    subss xmm2, [c_pos + 8]
    mulss xmm0, xmm0
    mulss xmm2, xmm2
    addss xmm0, xmm2
    sqrtss xmm0, xmm0
    subss xmm0, [fog_start]
    movss xmm3, [fog_end]
    subss xmm3, [fog_start]
    maxss xmm3, [f_1]
    mulss xmm0, [f_256]
    divss xmm0, xmm3
    maxss xmm0, [f_0]
    minss xmm0, [f_256]
    cvttss2si ecx, xmm0
    mov [es_fw], ecx
    mov eax, [sky_fog_colour]
    mov [es_fog], eax
    ret
.medium:
    ; depth along the view axis
    subss xmm0, [c_pos]
    mulss xmm0, [c_fwd]
    subss xmm1, [c_pos + 4]
    mulss xmm1, [c_fwd + 4]
    addss xmm0, xmm1
    subss xmm2, [c_pos + 8]
    mulss xmm2, [c_fwd + 8]
    addss xmm0, xmm2
    maxss xmm0, [f_0]
    minss xmm0, [f_100]
    cmp dword [render_eye_medium], 2
    je .lava
    mulss xmm0, [f_murk_k]
    cvttss2si ecx, xmm0
    add ecx, 30
    mov eax, 240
    cmp ecx, eax
    cmovg ecx, eax
    mov [es_fw], ecx
    mov eax, [sky_water_murk]
    mov [es_fog], eax
    mov dword [es_uw], 1
    ret
.lava:
    mulss xmm0, [f_lava_k]
    cvttss2si ecx, xmm0
    add ecx, 175
    mov eax, 252
    cmp ecx, eax
    cmovg ecx, eax
    mov [es_fw], ecx
    mov eax, [sky_lava_fog]
    mov [es_fog], eax
    ret

; eax = brightness 0..256 of the light at (xmm0, xmm1, xmm2)
ent_light_at:
    PROC_BEGIN
    roundss xmm0, xmm0, 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    roundss xmm1, xmm1, 1
    cvttss2si r13d, xmm1
    roundss xmm2, xmm2, 1
    cvttss2si r14d, xmm2
    add r14d, [world_origin_z]
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_OPAQUE
    jz .open
    inc r13d                         ; sunk into a block: the cell above
.open:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call light_level_at
    lea rcx, [light_bright]
    mov eax, [rcx + rax * 4]
    PROC_END

; is the thing at er_pos in water that the eye looks into from above?
er_water:
    PROC_BEGIN
    mov dword [ent_water_on], 0
    cmp dword [render_eye_medium], 0
    jne .done
    movss xmm0, [er_pos]
    roundss xmm0, xmm0, 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    movss xmm0, [er_pos + 4]
    addss xmm0, [f_005]
    roundss xmm0, xmm0, 1
    cvttss2si r13d, xmm0
    movss xmm0, [er_pos + 8]
    roundss xmm0, xmm0, 1
    cvttss2si r14d, xmm0
    add r14d, [world_origin_z]
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_WATER
    jz .done
    mov esi, 16
.up:
    mov ecx, r12d
    lea edx, [r13 + 1]
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_WATER
    jz .top
    inc r13d
    dec esi
    jnz .up
.top:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call render_liquid_height
    cvtsi2ss xmm1, r13d
    addss xmm0, xmm1
    comiss xmm0, [c_pos + 4]
    jae .done
    movss [ent_water_y], xmm0
    mov dword [ent_water_on], 1
.done:
    PROC_END

; er_pos = entity rbx between the last two ticks. leaf: xmm0 xmm1
er_interp:
%assign k 0
%rep 3
    movss xmm0, [rbx + E_X + k * 4]
    movss xmm1, [rbx + E_PX + k * 4]
    subss xmm0, xmm1
    mulss xmm0, [ent_partial]
    addss xmm0, xmm1
    movss [er_pos + k * 4], xmm0
%assign k k + 1
%endrep
    mov dword [er_pos + 12], 0
    ret

; entity rbx, bounding sphere xmm0 around the point xmm1 above its feet:
; eax = 1 if it can be seen; then er_pos and the lighting state are set
er_begin:
    PROC_BEGIN 32                    ; 0 radius, 4 centre height, 8 centre y
    movss LV(0), xmm0
    movss LV(4), xmm1
    call er_interp
    movss xmm0, [er_pos + 4]
    addss xmm0, LV(4)
    movss LV(8), xmm0
    movaps xmm0, [er_pos]
    xorps xmm1, xmm1
    movss xmm1, LV(4)
    pslldq xmm1, 4
    addps xmm0, xmm1
    subps xmm0, [c_pos]
    movaps [er_v], xmm0
    call er_to_cam
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0x55          ; down
    movaps xmm2, xmm0
    shufps xmm2, xmm2, 0xAA          ; forward
    andps xmm0, [er_abs4]
    andps xmm1, [er_abs4]
    movss xmm3, LV(0)
    xorps xmm4, xmm4
    subss xmm4, xmm3
    comiss xmm2, xmm4
    jb .no                           ; behind
    movss xmm4, xmm2
    mulss xmm4, [er_tan_h]
    movss xmm5, xmm3
    mulss xmm5, [er_mar_h]
    addss xmm4, xmm5
    comiss xmm0, xmm4
    ja .no                           ; left or right of the screen
    movss xmm4, xmm2
    mulss xmm4, [er_tan_v]
    movss xmm5, xmm3
    mulss xmm5, [er_mar_v]
    addss xmm4, xmm5
    comiss xmm1, xmm4
    ja .no
    ; smaller than a pixel, or lost in the fog
    mulss xmm2, [er_s]
    mulss xmm2, [f_07]
    comiss xmm3, xmm2
    jb .no
    movss xmm0, [er_v]
    movss xmm1, [er_v + 8]
    mulss xmm0, xmm0
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    subss xmm0, xmm3
    subss xmm0, [f_4]
    comiss xmm0, [fog_end]
    ja .no
    movss xmm0, [er_pos]
    movss xmm1, LV(8)
    movss xmm2, [er_pos + 8]
    call ent_env_at
    movss xmm0, [er_pos]
    movss xmm1, LV(8)
    movss xmm2, [er_pos + 8]
    call ent_light_at
    mov [es_lum], eax
    call er_water
    mov eax, [rbx + E_HURT]
    or eax, [rbx + E_DEATH]
    jz .calm
    mov dword [es_tint], 0x00FF2828
    mov dword [es_tw], 105
.calm:
    inc dword [ent_drawn]
    mov eax, 1
    jmp .out
.no:
    xor eax, eax
.out:
    PROC_END

; ================================================================ mobs
; xmm0 = xmm0 wrapped into -pi..pi. leaf: xmm0 xmm1
er_wrap:
    movss xmm1, xmm0
    mulss xmm1, [f_inv_2pi]
    roundss xmm1, xmm1, 0
    mulss xmm1, [f_2pi]
    subss xmm0, xmm1
    ret

; clear er_anim and put it at er_pos
er_anim_reset:
    xor eax, eax
%assign k 0
%rep MA_BYTES / 4
    mov [er_anim + k * 4], eax
%assign k k + 1
%endrep
    mov eax, [er_pos]
    mov [er_anim + MA_X], eax
    mov eax, [er_pos + 4]
    mov [er_anim + MA_Y], eax
    mov eax, [er_pos + 8]
    mov [er_anim + MA_Z], eax
    ret

er_mob:
    PROC_BEGIN 32                    ; 0 height, 4 body yaw, 8 half width
    mov rbx, rcx
    movss [ent_partial], xmm1
    mov eax, [rbx + E_TYPE]
    lea rcx, [mdl_of_type]
    movzx r12d, byte [rcx + rax]
    cmp r12d, NUM_MODELS
    jae .done
    imul eax, r12d, MD_SIZE
    lea r13, [mdl_models]
    add r13, rax
    mov eax, [r13 + MD_HEIGHT]
    mov LV(0), eax
    movss xmm0, [r13 + MD_HEIGHT]
    mulss xmm0, [f_075]
    movss xmm1, [r13 + MD_SHADOW]
    mulss xmm1, [f_22]
    maxss xmm0, xmm1
    addss xmm0, [f_03]
    movss xmm1, [r13 + MD_HEIGHT]
    mulss xmm1, [f_05]
    call er_begin
    test eax, eax
    jz .done
    call er_anim_reset
    mov eax, [rbx + E_BODYYAW]
    cmp dword [rbx + E_AGE], 0
    jne .body
    mov eax, [rbx + E_YAW]
.body:
    mov [er_anim + MA_YAW], eax
    mov LV(4), eax
    movss xmm0, [rbx + E_YAW]
    subss xmm0, LV(4)
    call er_wrap
    movss [er_anim + MA_HEADYAW], xmm0
    mov eax, [rbx + E_PITCH]
    mov [er_anim + MA_PITCH], eax
    movss xmm0, [f_1]
    subss xmm0, [ent_partial]
    mulss xmm0, [rbx + E_LIMBSPD]
    mulss xmm0, [f_gait]
    movss xmm1, [rbx + E_LIMB]
    subss xmm1, xmm0
    movss [er_anim + MA_LIMB], xmm1
    mov eax, [rbx + E_LIMBSPD]
    mov [er_anim + MA_LIMBSPD], eax
    cvtsi2ss xmm0, dword [rbx + E_AGE]
    addss xmm0, [ent_partial]
    movss [er_anim + MA_AGE], xmm0
    mov eax, [rbx + MOB_SWING]
    mov [er_anim + MA_SWING], eax
    cmp dword [rbx + E_DEATH], 0
    jle .alive
    cvtsi2ss xmm0, dword [rbx + E_DEATH]
    addss xmm0, [ent_partial]
    subss xmm0, [f_1]
    mulss xmm0, [f_008]
    mulss xmm0, [f_10]               ; 1.6 / 20 per tick
    maxss xmm0, [f_0]
    minss xmm0, [f_1]
    sqrtss xmm0, xmm0
    movss [er_anim + MA_DEATH], xmm0
.alive:
    cmp dword [rbx + E_TYPE], ET_SHEEP
    jne .not_sheep
    mov eax, [rbx + MOB_FLAGS]
    and eax, MAF_SHORN
    mov [er_anim + MA_FLAGS], eax
.not_sheep:
    cmp dword [rbx + E_TYPE], ET_CREEPER
    jne .draw
    mov eax, [rbx + MOB_SWELL]
    mov [er_anim + MA_SWELL], eax
    movss xmm0, [rbx + MOB_SWELL]
    comiss xmm0, [f_0]
    jbe .draw
    minss xmm0, [f_1]
    movss xmm1, xmm0
    mulss xmm1, [f_10]
    cvttss2si eax, xmm1
    test eax, 1
    jz .draw
    mulss xmm0, [f_160]
    cvttss2si eax, xmm0
    mov [es_tw], eax
    mov dword [es_tint], 0x00FFFFFF
.draw:
    mov ecx, r12d
    lea rdx, [er_anim]
    call er_draw_model
    cmp dword [rbx + E_TYPE], ET_SKELETON
    jne .no_bow
    ; box 3 of the skeleton is its bow arm
    mov rcx, [mdl_models + MDL_SKELETON * MD_SIZE + MD_BOXES]
    add rcx, 3 * MB_REC
    mov edx, I_BOW
    mov r8d, 1
    call er_layer_held
.no_bow:
    cmp dword [rbx + E_FIRE], 0
    jle .done
    movss xmm0, [rbx + E_HW]
    movss xmm1, LV(0)
    call er_flames
.done:
    PROC_END

; flames over something at er_pos, half width xmm0, height xmm1: the layers of
; Blockcraft's burning overlay (1.12 renderEntityOnFire). f = 1.4 widths; quads
; 1 x 1.4 f, each 0.45 f higher than the last, a tenth narrower and a little
; farther back, standing level, 0.3 f in front of the middle. The fire picture
; has hardly a gap, so where the thing itself is behind, a flame is see-through
er_flames:
    PROC_BEGIN 48                    ; 0 f, 4 height left, 8 base, 12 half,
    movss xmm2, xmm0                 ; 16 level forward x, 20 z, 24 layer's z
    mulss xmm0, [fl_width]
    movss LV(0), xmm0
    movss xmm3, xmm1
    divss xmm3, xmm0
    movss LV(4), xmm3
    mov dword LV(8), 0
    mov dword LV(12), __float32__(0.5)
    ; blend where something is no farther than the back of the thing
    movss xmm3, xmm1
    mulss xmm3, [f_05]
    addss xmm3, [er_pos + 4]
    subss xmm3, [c_pos + 4]
    mulss xmm3, [c_fwd + 4]
    movss xmm4, [er_pos]
    subss xmm4, [c_pos]
    mulss xmm4, [c_fwd]
    addss xmm3, xmm4
    movss xmm4, [er_pos + 8]
    subss xmm4, [c_pos + 8]
    mulss xmm4, [c_fwd + 8]
    addss xmm3, xmm4                 ; depth of its middle
    movss xmm4, xmm3
    addss xmm3, xmm2
    addss xmm3, [fl_back]
    comiss xmm4, [f_2]
    ja .limit
    movss xmm3, [fl_all]             ; right at the eye: all of it, or it blinds
.limit:
    movss [er_flame_limit], xmm3
    ; the camera's forward, level: forward plus or minus down (never short)
    movss xmm0, [c_dwn]
    movss xmm1, [c_dwn + 8]
    mov eax, [c_fwd + 4]
    and eax, 0x80000000
    movd xmm2, eax
    xorps xmm0, xmm2
    xorps xmm1, xmm2
    addss xmm0, [c_fwd]
    addss xmm1, [c_fwd + 8]
    movss xmm2, xmm0
    mulss xmm2, xmm2
    movss xmm3, xmm1
    mulss xmm3, xmm3
    addss xmm2, xmm3
    maxss xmm2, [f_03]
    sqrtss xmm2, xmm2
    divss xmm0, xmm2
    divss xmm1, xmm2
    movss LV(16), xmm0
    movss LV(20), xmm1
    movss [er_flame_h], xmm0
    movss [er_flame_h + 4], xmm1
    ; the first layer: (-0.3 + 0.02 per whole f of height) f
    cvttss2si eax, LV(4)
    cvtsi2ss xmm0, eax
    mulss xmm0, [fl_rank]
    subss xmm0, [fl_front]
    mulss xmm0, LV(0)
    movss LV(24), xmm0
    movss xmm0, [er_pos]
    movss xmm1, [er_pos + 4]
    movss xmm2, [er_pos + 8]
    call ent_env_at
    xor ebx, ebx
.layer:
    movss xmm0, LV(4)
    comiss xmm0, [f_0]
    jbe .done
    movss xmm0, LV(16)
    mulss xmm0, LV(24)
    addss xmm0, [er_pos]
    movss [er_sp + SP_X], xmm0
    movss xmm0, LV(20)
    mulss xmm0, LV(24)
    addss xmm0, [er_pos + 8]
    movss [er_sp + SP_Z], xmm0
    movss xmm1, LV(0)
    mulss xmm1, [f_07]               ; half height
    movss [er_sp + SP_HH], xmm1
    addss xmm1, LV(8)
    addss xmm1, [er_pos + 4]
    movss [er_sp + SP_Y], xmm1
    movss xmm0, LV(0)
    mulss xmm0, LV(12)
    movss [er_sp + SP_HW], xmm0
    ; mirrored as Blockcraft's two pictures take turns: layers 0 and 3 of 4
    mov eax, ebx
    shr eax, 1
    xor eax, ebx
    and eax, 1
    dec eax
    and eax, 15
    mov [er_flame_flip], eax
    call er_flame_quad
    movss xmm0, LV(0)
    mulss xmm0, [fl_step]
    addss xmm0, LV(8)
    movss LV(8), xmm0
    movss xmm0, LV(0)
    mulss xmm0, [fl_deeper]
    addss xmm0, LV(24)
    movss LV(24), xmm0
    movss xmm0, LV(12)
    mulss xmm0, [fl_shrink]
    movss LV(12), xmm0
    movss xmm0, LV(4)
    subss xmm0, [fl_step]
    movss LV(4), xmm0
    inc ebx
    cmp ebx, 12                      ; never more layers than this
    jb .layer
.done:
    PROC_END

; one layer of flames: the quad of er_sp (centre, half sizes), the fire tile
; mirrored when er_flame_flip is 15. Over something at er_flame_limit or nearer
; a pixel is three parts flame and five parts what is there
er_flame_quad:
    PROC_BEGIN 160                   ; 0 saved xmm
    SAVE_XMM 10, 0
    movss xmm0, [er_sp + SP_X]
    movss xmm1, [er_sp + SP_Y]
    movss xmm2, [er_sp + SP_Z]
    call ent_project
    test eax, eax
    jz .out
    movss xmm6, [ent_proj + 8]       ; depth
    movss xmm0, [er_inv_s]
    divss xmm0, xmm6
    movss xmm1, [er_sp + SP_HW]
    mulss xmm1, xmm0                 ; half width in pixels
    movss xmm2, [er_sp + SP_HH]
    mulss xmm2, xmm0
    movss xmm8, [ent_proj]
    subss xmm8, xmm1                 ; left
    movss xmm9, [ent_proj + 4]
    subss xmm9, xmm2                 ; top
    movss xmm0, xmm8
    maxss xmm0, [f_0]
    minss xmm0, [er_hi4]
    roundss xmm0, xmm0, 2
    cvttss2si r12d, xmm0             ; x0
    movss xmm0, [ent_proj]
    addss xmm0, xmm1
    maxss xmm0, [f_neg1]
    minss xmm0, [er_max4]
    roundss xmm0, xmm0, 1
    cvttss2si r13d, xmm0             ; x1
    movss xmm0, xmm9
    maxss xmm0, [f_0]
    minss xmm0, [er_hi4 + 4]
    roundss xmm0, xmm0, 2
    cvttss2si r14d, xmm0             ; y0
    movss xmm0, [ent_proj + 4]
    addss xmm0, xmm2
    maxss xmm0, [f_neg1]
    minss xmm0, [er_max4 + 4]
    roundss xmm0, xmm0, 1
    cvttss2si r15d, xmm0             ; y1
    cmp r12d, r13d
    jg .out
    ; the quad stands level: its depth changes from row to row, as
    ; far / (h.forward + h.down x row). xmm6 far, xmm14, xmm15 the two dots
    movss xmm6, [er_sp + SP_X]
    subss xmm6, [c_pos]
    mulss xmm6, [er_flame_h]
    movss xmm3, [er_sp + SP_Z]
    subss xmm3, [c_pos + 8]
    mulss xmm3, [er_flame_h + 4]
    addss xmm6, xmm3
    comiss xmm6, [f_03]
    jbe .out
    movss xmm14, [c_fwd]
    mulss xmm14, [er_flame_h]
    movss xmm3, [c_fwd + 8]
    mulss xmm3, [er_flame_h + 4]
    addss xmm14, xmm3
    movss xmm15, [c_dwn]
    mulss xmm15, [er_flame_h]
    movss xmm3, [c_dwn + 8]
    mulss xmm3, [er_flame_h + 4]
    addss xmm15, xmm3
    movss xmm7, [fl_half_tile]
    divss xmm7, xmm1                 ; texels per pixel across
    movss xmm10, [fl_half_tile]
    divss xmm10, xmm2                ; and down
    mov ecx, 256
    call er_colour
    movq xmm11, rax
    movq xmm12, rdx
.row:
    cmp r14d, r15d
    jg .out
    cvtsi2ss xmm0, r14d
    subss xmm0, xmm9
    mulss xmm0, xmm10
    cvttss2si eax, xmm0
    xor edx, edx
    test eax, eax
    cmovs eax, edx
    mov edx, 15
    cmp eax, edx
    cmovg eax, edx
    shl eax, 6
    lea rbx, [tiles + T_FIRE * 1024]
    add rbx, rax                     ; the texel row
    cvtsi2ss xmm13, r14d
    subss xmm13, [er_cy]
    mulss xmm13, [er_s]
    mulss xmm13, xmm15
    addss xmm13, xmm14
    comiss xmm13, [f_03]
    jbe .skip
    movss xmm5, xmm6
    divss xmm5, xmm13                ; this row's depth
    cvtsi2ss xmm13, r12d
    subss xmm13, xmm8
    mulss xmm13, xmm7                ; texel across at x0
    imul eax, r14d, SCR_W * 4
    lea rdi, [zbuf]
    add rdi, rax
    lea r11, [framebuf]
    add r11, rax
    mov ecx, r12d
.pixel:
    comiss xmm5, [rdi + rcx * 4]
    jae .next
    cvttss2si eax, xmm13
    xor edx, edx
    test eax, eax
    cmovs eax, edx
    mov edx, 15
    cmp eax, edx
    cmovg eax, edx
    xor eax, [er_flame_flip]
    mov eax, [rbx + rax * 4]
    test eax, eax
    jz .next
    movd xmm0, eax
    pmovzxbw xmm0, xmm0
    pmullw xmm0, xmm11
    paddusw xmm0, xmm12
    psrlw xmm0, 8
    packuswb xmm0, xmm0
    movss xmm1, [rdi + rcx * 4]
    comiss xmm1, [er_flame_limit]
    ja .store
    movd xmm1, [r11 + rcx * 4]       ; three parts flame, five what is there
    pavgb xmm0, xmm1
    movdqa xmm2, xmm0
    pavgb xmm2, xmm1
    pavgb xmm0, xmm2
.store:
    movd [r11 + rcx * 4], xmm0
    movss [rdi + rcx * 4], xmm5
    inc dword [ent_pixels]
.next:
    addss xmm13, xmm7
    inc ecx
    cmp ecx, r13d
    jle .pixel
.skip:
    inc r14d
    jmp .row
.out:
    RESTORE_XMM 10, 0
    PROC_END

section .rdata align=4
fl_width:     dd 2.8                 ; half width -> f
fl_front:     dd 0.3
fl_rank:      dd 0.02
fl_step:      dd 0.45
fl_deeper:    dd 0.03
fl_shrink:    dd 0.9
fl_back:      dd 0.45                ; how far behind the box a limb may reach
fl_all:       dd 1.0e30
fl_half_tile: dd 8.0
section .text

; ================================================================ items
; eax = 1 if block ecx is carried as a small cube, not as a flat picture
er_is_cube:
    xor eax, eax
    cmp ecx, 256
    jae .done
    lea rdx, [blk_shape]
    movzx edx, byte [rdx + rcx]
    cmp edx, SH_CUBE
    je .yes
    cmp edx, SH_SLAB
    je .yes
    cmp edx, SH_FARMLAND
    jne .done
.yes:
    mov eax, 1
.done:
    ret

; er_sp's picture = the flat icon of item or block ecx
er_icon:
    cmp ecx, 256
    jb .block
    lea eax, [rcx - 256]
    shl eax, 10
    lea rdx, [item_tiles]
    add rax, rdx
    jmp .set
.block:
    lea rdx, [blk_tiles]
    movzx eax, byte [rdx + rcx * 4 + 2]
    shl eax, 10
    lea rdx, [tiles]
    add rax, rdx
.set:
    mov [er_sp + SP_PTR], rax
    mov dword [er_sp + SP_W], 16
    mov dword [er_sp + SP_H], 16
    mov dword [er_sp + SP_STRIDE], 16
    mov eax, [es_lum]
    mov [er_sp + SP_LUM], eax
    ret

er_item:
    PROC_BEGIN 32                    ; 0 bob, 4 spin
    mov rbx, rcx
    movss [ent_partial], xmm1
    movzx r12d, word [rbx + IT_ID]
    test r12d, r12d
    jz .done
    cmp r12d, I_LAST
    ja .done
    movss xmm0, [f_05]
    movss xmm1, [f_025]
    call er_begin
    test eax, eax
    jz .done
    cvtsi2ss xmm0, dword [rbx + E_AGE]
    addss xmm0, [ent_partial]
    movss LV(8), xmm0
    mulss xmm0, [f_005]
    addss xmm0, [rbx + E_LIMB]
    call er_wrap
    movss LV(4), xmm0                ; spin
    movss xmm0, LV(8)
    mulss xmm0, [f_01]
    addss xmm0, [rbx + E_LIMB]
    call math_sincos
    mulss xmm0, [f_01]
    addss xmm0, [f_01]
    movss LV(0), xmm0                ; bob
    ; one, two, three or four copies show the size of the stack
    movzx eax, byte [rbx + IT_COUNT]
    mov r13d, 1
    cmp eax, 1
    jle .counted
    inc r13d
    cmp eax, 5
    jle .counted
    inc r13d
    cmp eax, 20
    jle .counted
    inc r13d
.counted:
    xor r14d, r14d                   ; copy
.copy:
    imul eax, r14d, 12
    lea rsi, [er_copies]
    add rsi, rax
    mov ecx, r12d
    call er_is_cube
    test eax, eax
    jz .flat
    movss xmm0, [er_pos]
    addss xmm0, [rsi]
    movss [er_bc], xmm0
    movss xmm0, [er_pos + 4]
    addss xmm0, LV(0)
    addss xmm0, [rsi + 4]
    movss [er_bc + 4], xmm0
    movss xmm0, [er_pos + 8]
    addss xmm0, [rsi + 8]
    movss [er_bc + 8], xmm0
    mov eax, [f_025]
    mov [er_bs], eax
    mov [er_bs + 4], eax
    mov [er_bs + 8], eax
    lea rax, [blk_shape]
    cmp byte [rax + r12], SH_SLAB
    jne .cube
    mov dword [er_bs + 4], __float32__(0.125)
.cube:
    movss xmm0, LV(4)
    call er_yaw_box
    mov ecx, r12d
    call er_block_faces
    call er_box_go
    jmp .next
.flat:
    ; offsets across the screen, later copies a hair nearer
    movss xmm0, [c_rgt]
    mulss xmm0, [rsi]
    addss xmm0, [er_pos]
    movss xmm1, [er_pos + 4]
    addss xmm1, LV(0)
    addss xmm1, [f_025]
    addss xmm1, [rsi + 4]
    movss xmm2, [c_rgt + 8]
    mulss xmm2, [rsi]
    addss xmm2, [er_pos + 8]
    cvtsi2ss xmm3, r14d
    mulss xmm3, [f_004]
    movss xmm4, [c_fwd]
    mulss xmm4, xmm3
    subss xmm0, xmm4
    movss xmm4, [c_fwd + 8]
    mulss xmm4, xmm3
    subss xmm2, xmm4
    movss [er_sp + SP_X], xmm0
    movss [er_sp + SP_Y], xmm1
    movss [er_sp + SP_Z], xmm2
    mov eax, [f_025]
    mov [er_sp + SP_HW], eax
    mov [er_sp + SP_HH], eax
    mov ecx, r12d
    call er_icon
    lea rcx, [er_sp]
    call ent_sprite
.next:
    inc r14d
    cmp r14d, r13d
    jb .copy
.done:
    PROC_END

; ================================================================ arrow
er_arrow:
    PROC_BEGIN 48                    ; 0 sin yaw, 4 cos yaw, 8 pitch, 12 sin, 16 cos
    mov rbx, rcx
    movss [ent_partial], xmm1
    movss xmm0, [f_07]
    xorps xmm1, xmm1
    call er_begin
    test eax, eax
    jz .done
    movss xmm0, [rbx + E_YAW]
    call math_sincos
    movss LV(0), xmm0
    movss LV(4), xmm1
    movss xmm0, [rbx + E_PITCH]
    call math_sincos
    movss LV(12), xmm0
    movss LV(16), xmm1
    ; E_X/Y/Z is the point: the middle of the arrow lies behind it
    movss xmm0, LV(0)
    mulss xmm0, LV(16)
    mulss xmm0, [f_arrow_back]
    movss xmm1, [er_pos]
    subss xmm1, xmm0
    movss [er_pos], xmm1
    movss xmm0, LV(12)
    mulss xmm0, [f_arrow_back]
    movss xmm1, [er_pos + 4]
    subss xmm1, xmm0
    movss [er_pos + 4], xmm1
    movss xmm0, LV(4)
    mulss xmm0, LV(16)
    mulss xmm0, [f_arrow_back]
    movss xmm1, [er_pos + 8]
    subss xmm1, xmm0
    movss [er_pos + 8], xmm1
    movss xmm0, [er_pos]
    movss xmm1, [er_pos + 4]
    movss xmm2, [er_pos + 8]
    call ent_light_at
    mov [es_lum], eax
    call er_anim_reset
    mov eax, [rbx + E_YAW]
    mov [er_anim + MA_YAW], eax
    mov eax, [rbx + E_PITCH]
    mov [er_anim + MA_PITCH], eax
    ; quivering after a hit
    mov eax, [rbx + AR_SHAKE]
    test eax, eax
    jle .draw
    cvtsi2ss xmm0, eax
    subss xmm0, [ent_partial]
    movss LV(8), xmm0
    mulss xmm0, [f_shake_f]
    call math_sincos
    mulss xmm0, LV(8)
    mulss xmm0, [f_002]
    addss xmm0, [er_anim + MA_PITCH]
    movss [er_anim + MA_PITCH], xmm0
.draw:
    mov ecx, MDL_ARROW
    lea rdx, [er_anim]
    call er_draw_model
.done:
    PROC_END

; ================================================================ primed TNT
er_tnt:
    PROC_BEGIN 32                    ; 0 ticks left, 4 size
    mov rbx, rcx
    movss [ent_partial], xmm1
    movss xmm0, [f_1]
    movss xmm1, [f_049]
    call er_begin
    test eax, eax
    jz .done
    cvtsi2ss xmm0, dword [rbx + TNT_FUSE]
    subss xmm0, [ent_partial]
    addss xmm0, [f_1]
    movss LV(0), xmm0
    ; it swells over its last half second
    movss xmm1, [f_1]
    comiss xmm0, [f_10]
    jae .sized
    divss xmm0, [f_10]
    subss xmm1, xmm0
    maxss xmm1, [f_0]
    minss xmm1, [f_1]
    mulss xmm1, xmm1
    mulss xmm1, xmm1
    mulss xmm1, [f_03]
    addss xmm1, [f_1]
.sized:
    mulss xmm1, [f_tnt]
    movss LV(4), xmm1
    ; and flashes white as P14 says
    mov rcx, rbx
    call tnt_flash
    test eax, eax
    jz .no_flash
    mov [es_tw], eax
    mov dword [es_tint], 0x00FFFFFF
.no_flash:
    mov eax, [er_pos]
    mov [er_bc], eax
    mov eax, [er_pos + 8]
    mov [er_bc + 8], eax
    movss xmm0, LV(4)
    subss xmm0, [f_tnt]
    mulss xmm0, [f_05]
    movss xmm1, [er_pos + 4]
    subss xmm1, xmm0
    movss [er_bc + 4], xmm1
    mov eax, LV(4)
    mov [er_bs], eax
    mov [er_bs + 4], eax
    mov [er_bs + 8], eax
    xorps xmm0, xmm0
    call er_yaw_box
    mov ecx, B_TNT
    call er_block_faces
    call er_box_go
.done:
    PROC_END

; ================================================================ paintings
; one board of 1 x 1 blocks per cell, each lit by the cell in front of it
er_painting:
    PROC_BEGIN 64                    ; 0 sin, 4 cos, 8 w, 12 h, 16 i, 20 j,
    mov rbx, rcx                     ; 24 across, 28 first texel, 32 shade
    movss [ent_partial], xmm1
    mov eax, [rbx + PT_ART]
    cmp eax, PAINT_COUNT
    jae .done
    lea r12, [paint_info]
    lea r12, [r12 + rax * PI_SIZE]
    movzx eax, byte [r12 + PI_W]
    mov LV(8), eax
    movzx ecx, byte [r12 + PI_H]
    mov LV(12), ecx
    cmp ecx, eax
    cmovl ecx, eax
    cvtsi2ss xmm0, ecx
    mulss xmm0, [f_08]
    cvtsi2ss xmm1, dword LV(12)
    mulss xmm1, [f_05]
    call er_begin
    test eax, eax
    jz .done
    movss xmm0, [rbx + E_YAW]
    call math_sincos
    movss LV(0), xmm0
    movss LV(4), xmm1
    ; shaded like the wall it hangs on
    mov dword LV(32), 225
    andps xmm0, [er_abs4]
    comiss xmm0, [f_05]
    jbe .shaded
    mov dword LV(32), 200
.shaded:
    mov dword LV(20), 0
.row:
    mov dword LV(16), 0
.col:
    ; across = i - width / 2
    cvtsi2ss xmm0, dword LV(16)
    cvtsi2ss xmm1, dword LV(8)
    mulss xmm1, [f_05]
    subss xmm0, xmm1
    movss LV(24), xmm0
    ; light: the middle of the cell in front
    addss xmm0, [f_05]
    movss xmm3, xmm0
    mulss xmm0, LV(4)                ; across * cos
    movss xmm1, LV(0)
    mulss xmm1, [f_05]
    addss xmm0, xmm1
    addss xmm0, [er_pos]
    mulss xmm3, LV(0)                ; across * sin
    movss xmm2, LV(4)
    mulss xmm2, [f_05]
    subss xmm2, xmm3
    addss xmm2, [er_pos + 8]
    cvtsi2ss xmm1, dword LV(20)
    addss xmm1, [f_05]
    addss xmm1, [er_pos + 4]
    call ent_light_at
    imul eax, LV(32)
    shr eax, 8
    mov LV(36), eax
    ; the board: x across the picture, z out of the wall
    xor eax, eax
%assign k 0
%rep 12
    mov [bj_row + k * 4], eax
%assign k k + 1
%endrep
    mov dword [bj_row + 20], 0x3F800000
    mov eax, LV(4)
    mov [bj_row], eax
    mov [bj_row + 40], eax
    mov eax, LV(0)
    mov [bj_row + 8], eax
    xor eax, 0x80000000
    mov [bj_row + 32], eax
    movss xmm0, LV(24)
    mulss xmm0, LV(4)
    movss xmm1, LV(0)
    mulss xmm1, [f_0625]
    mulss xmm1, [f_05]
    subss xmm0, xmm1
    addss xmm0, [er_pos]
    movss [bj_t], xmm0
    cvtsi2ss xmm0, dword LV(20)
    addss xmm0, [er_pos + 4]
    movss [bj_t + 4], xmm0
    movss xmm0, LV(24)
    mulss xmm0, LV(0)
    movss xmm1, LV(4)
    mulss xmm1, [f_0625]
    mulss xmm1, [f_05]
    addss xmm0, xmm1
    movss xmm1, [er_pos + 8]
    subss xmm1, xmm0
    movss [bj_t + 8], xmm1
    mov dword [bj_t + 12], 0
    mov dword [bj_s], 0x3F800000
    mov dword [bj_s + 4], 0x3F800000
    mov eax, [f_0625]
    mov [bj_s + 8], eax
    mov dword [bj_s + 12], 0
    mov r8d, 16
    mov r9d, 16
    mov r10d, 16
    call er_set_uv
    lea rax, [paint_back]
%assign f 0
%rep 6
    mov [bj_face + f * FD_SIZE + FD_PTR], rax
    mov dword [bj_face + f * FD_SIZE + FD_STRIDE], 16
%assign f f + 1
%endrep
    ; this cell's part of the picture, rows from the top
    mov eax, LV(12)
    dec eax
    sub eax, LV(20)
    shl eax, 4
    mov ecx, LV(8)
    shl ecx, 4
    imul eax, ecx
    mov edx, LV(16)
    shl edx, 4
    add eax, edx
    add eax, [r12 + PI_OFF]
    lea rdx, [paint_texels]
    lea rax, [rdx + rax * 4]
    mov [bj_face + MF_FRONT * FD_SIZE + FD_PTR], rax
    mov [bj_face + MF_FRONT * FD_SIZE + FD_STRIDE], ecx
    call er_columns
    mov ecx, LV(36)
    call er_colour
%assign f 0
%rep 6
    mov [bj_face + f * FD_SIZE + FD_MUL], rax
    mov [bj_face + f * FD_SIZE + FD_ADD], rdx
%assign f f + 1
%endrep
    mov [bj_glow], rax
    call ent_box_draw
    inc dword LV(16)
    mov eax, LV(16)
    cmp eax, LV(8)
    jb .col
    inc dword LV(20)
    mov eax, LV(20)
    cmp eax, LV(12)
    jb .row
.done:
    PROC_END

; ================================================================ the player
; third person: the player's model with armour and the held item
er_player:
    PROC_BEGIN 32
    SAVE_XMM 1, 16
    mov eax, [player_x]
    mov [er_pos], eax
    mov eax, [player_y]
    mov [er_pos + 4], eax
    mov eax, [player_z]
    mov [er_pos + 8], eax
    mov dword [er_pos + 12], 0
    movss xmm6, [er_pos + 4]
    addss xmm6, [f_09]
    movss xmm0, [er_pos]
    movss xmm1, xmm6
    movss xmm2, [er_pos + 8]
    call ent_env_at
    movss xmm0, [er_pos]
    movss xmm1, xmm6
    movss xmm2, [er_pos + 8]
    call ent_light_at
    mov [es_lum], eax
    call er_water
    mov eax, [p_hurt]
    or eax, [p_dead]
    jz .calm
    mov dword [es_tint], 0x00FF2828
    mov dword [es_tw], 105
.calm:
    call er_anim_reset
    mov eax, [yaw]
    cmp dword [pl_valid], 0
    je .body
    mov eax, [pl_gait + 8]
.body:
    mov [er_anim + MA_YAW], eax
    movss xmm0, [yaw]
    subss xmm0, [er_anim + MA_YAW]
    call er_wrap
    minss xmm0, [f_head_max]
    maxss xmm0, [f_neg_head]
    movss [er_anim + MA_HEADYAW], xmm0
    mov eax, [pitch]
    mov [er_anim + MA_PITCH], eax
    mov eax, [pl_gait]
    mov [er_anim + MA_LIMB], eax
    mov eax, [pl_gait + 4]
    mov [er_anim + MA_LIMBSPD], eax
    mov eax, [tick_count]
    and eax, 0xFFFFF
    cvtsi2ss xmm0, eax
    addss xmm0, [ent_partial]
    movss [er_anim + MA_AGE], xmm0
    mov eax, [p_swing]
    mov [er_anim + MA_SWING], eax
    cmp dword [p_dead], 0
    je .alive
    cvtsi2ss xmm0, dword [p_death_ticks]
    mulss xmm0, [f_008]
    mulss xmm0, [f_10]
    maxss xmm0, [f_0]
    minss xmm0, [f_1]
    sqrtss xmm0, xmm0
    movss [er_anim + MA_DEATH], xmm0
.alive:
    ; something in the hand raises that arm (and the armour on it)
    xor esi, esi
    mov eax, [slot]
    cmp eax, INV_HOTBAR
    jae .pose
    lea rcx, [inv_main]
    cmp byte [rcx + rax * STACK_SIZE + ST_COUNT], 0
    je .pose
    cmp word [rcx + rax * STACK_SIZE + ST_ID], 0
    je .pose
    mov esi, MAF_HOLD
    cmp dword [view_bow_ticks], 0
    je .pose
    or esi, MAF_AIM                  ; both arms up, no blow
    mov dword [er_anim + MA_SWING], 0
.pose:
    mov [er_anim + MA_FLAGS], esi
    mov ecx, MDL_PLAYER
    lea rdx, [er_anim]
    call er_draw_model
    ; armour: the material's model with only the worn piece
    xor ebx, ebx
.armour:
    lea rax, [inv_armor]
    movzx ecx, word [rax + rbx * STACK_SIZE + ST_ID]
    sub ecx, I_CLOTH_HELMET
    cmp ecx, 20
    jae .armour_next
    cmp byte [rax + rbx * STACK_SIZE + ST_COUNT], 0
    je .armour_next
    mov eax, ecx
    and ecx, 3
    mov edx, MAF_HELMET
    shl edx, cl
    or edx, esi
    mov [er_anim + MA_FLAGS], edx
    shr eax, 2
    lea ecx, [rax + MDL_ARMOR0]
    lea rdx, [er_anim]
    call er_draw_model
.armour_next:
    inc ebx
    cmp ebx, INV_ARMOR
    jb .armour
    mov [er_anim + MA_FLAGS], esi
    mov eax, [slot]
    cmp eax, INV_HOTBAR
    jae .no_item
    lea rcx, [inv_main]
    cmp byte [rcx + rax * STACK_SIZE + ST_COUNT], 0
    je .no_item
    movzx ecx, word [rcx + rax * STACK_SIZE + ST_ID]
    test ecx, ecx
    jz .no_item
    cmp ecx, I_LAST
    ja .no_item
    call er_held
.no_item:
    cmp dword [p_fire], 0
    jle .done
    movss xmm0, [f_03]
    movss xmm1, [f_18]
    call er_flames
.done:
    RESTORE_XMM 1, 16
    PROC_END

; item or block ecx in the right hand of the posed player (er_anim)
er_held:
    sub rsp, 40
    mov edx, ecx
    mov rcx, [mdl_player_arm]
    xor r8d, r8d
    call er_layer_held
    add rsp, 40
    ret

; 1.12 LayerHeldItem: item or block edx in the hand of the arm box rcx, posed
; by er_anim; r8d = 1 for the skeleton's thin arm. The item hangs in the arm's
; own model space (y down, front -z): rotate -90 about x, 180 about y, move
; (1, 2, -10) pixels, then the item model's third person display transform
er_layer_held:
    PROC_BEGIN 48                    ; 0 normal, 16 point
    mov rsi, rcx
    mov r12d, edx
    mov r13d, r8d
    mov ecx, r12d
    call held_kind
    test eax, eax
    jz .done
    mov r14d, eax
    mov rcx, rsi
    lea rdx, [er_anim]
    lea r8, [er_held_arm]
    call mdl_box_matrix
    test eax, eax
    jz .done
    ; M = the arm box
%assign j 0
%rep 3
  %assign r 0
  %rep 3
    mov eax, [er_held_arm + MX_R + r * 12 + j * 4]
    mov [er_held_world + j * 16 + r * 4], eax
  %assign r r + 1
  %endrep
    mov dword [er_held_world + j * 16 + 12], 0
    mov eax, [er_held_arm + MX_T + j * 4]
    mov [er_held_world + 48 + j * 4], eax
%assign j j + 1
%endrep
    mov dword [er_held_world + 60], __float32__(1.0)
    ; the shoulder in the box: (3, 10, 2) pixels, the skeleton's (1, 10, 1);
    ; a pixel is 1/12 of the arm
    test r13d, r13d
    jz .shoulder
    ; ModelSkeleton moves the bow one pixel out along the body's x
    movss xmm0, [er_anim + MA_YAW]
    call math_sincos
    movss xmm2, [er_held_arm + MX_S + 4]
    mulss xmm2, [f_1_12]
    mulss xmm1, xmm2
    addss xmm1, [er_held_world + 48]
    movss [er_held_world + 48], xmm1
    mulss xmm0, xmm2
    movss xmm1, [er_held_world + 56]
    subss xmm1, xmm0
    movss [er_held_world + 56], xmm1
.shoulder:
    movss xmm1, [er_held_arm + MX_S]
    mulss xmm1, [f_05]
    test r13d, r13d
    jnz .half
    addss xmm1, [er_held_arm + MX_S]
    mulss xmm1, [f_05]               ; three quarters
.half:
    movss xmm2, [er_held_arm + MX_S + 4]
    mulss xmm2, [f_5_6]
    movss xmm3, [er_held_arm + MX_S + 8]
    mulss xmm3, [f_05]
    lea rcx, [er_held_world]
    call hm_translate
    ; into arm space: 16 pixels to the unit, y down, z back
    movss xmm1, [er_held_arm + MX_S + 4]
    mulss xmm1, [f_4_3]
    xorps xmm2, xmm2
    subss xmm2, xmm1
    movss xmm3, xmm2
    lea rcx, [er_held_world]
    call hm_scale
    lea rcx, [er_held_world]
    movss xmm1, [f_neg90]
    call hm_rot_x
    lea rcx, [er_held_world]
    movss xmm1, [f_180]
    call hm_rot_y
    lea rcx, [er_held_world]
    movss xmm1, [f_held_x]
    movss xmm2, [f_held_y]
    movss xmm3, [f_held_z]
    call hm_translate
    mov edx, DT_TP_BOW
    cmp r14d, HK_BOW
    je .display
    mov edx, DT_TP_TOOL
    cmp r14d, HK_TOOL
    je .display
    mov edx, DT_TP_FLAT
    cmp r14d, HK_BLOCK
    jne .display
    mov edx, DT_TP_CHEST
    cmp r12d, B_CHEST
    je .display
    mov edx, DT_TP_BLOCK
.display:
    lea rcx, [er_held_world]
    call held_display
    ; the camera: rows right, up, back
%assign j 0
%rep 3
    mov eax, [c_rgt + j * 4]
    mov [er_view + j * 16], eax
    mov eax, [c_dwn + j * 4]
    xor eax, 0x80000000
    mov [er_view + j * 16 + 4], eax
    mov eax, [c_fwd + j * 4]
    xor eax, 0x80000000
    mov [er_view + j * 16 + 8], eax
    mov dword [er_view + j * 16 + 12], 0
%assign j j + 1
%endrep
    ; and the eye at the origin
%assign r 0
%rep 3
    movss xmm0, [er_view + r * 4]
    mulss xmm0, [c_pos]
    movss xmm1, [er_view + 16 + r * 4]
    mulss xmm1, [c_pos + 4]
    addss xmm0, xmm1
    movss xmm1, [er_view + 32 + r * 4]
    mulss xmm1, [c_pos + 8]
    addss xmm0, xmm1
    mulss xmm0, [f_neg1]
    movss [er_view + 48 + r * 4], xmm0
%assign r r + 1
%endrep
    mov dword [er_view + 60], __float32__(1.0)
    lea rcx, [er_draw + HD_MAT]
    lea rdx, [er_view]
    lea r8, [er_held_world]
    call hm_mul
    mov eax, [er_s]
    mov [er_draw + HD_PIX], eax
    mov dword [er_draw + HD_FLAGS], 0
    lea rax, [zbuf]
    mov [er_draw + HD_DEPTH], rax
    lea rcx, [er_draw]
    mov edx, r12d
    cmp r14d, HK_BLOCK
    jne .picture
    call held_set_block
    jmp .light
.picture:
    call held_set_item
.light:
    ; the faces lit as the models are
    xor ebx, ebx
.face:
    lea rcx, [er_held_world]
    mov edx, ebx
    lea r8, LV(0)
    call held_normal
    lea rcx, LV(0)
    lea rdx, [er_l1]
    lea r8, [er_l2]
    call held_shade
    mulss xmm0, [f_256]
    cvttss2si ecx, xmm0
    imul ecx, [es_lum]
    shr ecx, 8
    call er_colour
    mov r8d, ebx
    shl r8d, 5
    lea rcx, [er_draw + HD_FACE]
    mov [rcx + r8 + HF_MUL], rax
    lea rcx, [er_draw + HD_ADD]
    mov [rcx + rbx * 8], rdx
    inc ebx
    cmp ebx, 6
    jb .face
    lea rcx, [er_draw]
    cmp r14d, HK_BLOCK
    jne .flat
    call held_draw_box
    jmp .count
.flat:
    call held_draw_sprite
.count:
    add [ent_pixels], eax
.done:
    PROC_END

; ================================================================ sprites
; rcx = SP record (render/entrender.inc)
ent_sprite:
    PROC_BEGIN 192                   ; 0 saved xmm, 160 left, 164 top, 168 texels
    SAVE_XMM 10, 0                   ; per pixel across, 172 down
    mov rsi, rcx
    movss xmm0, [rsi + SP_X]
    movss xmm1, [rsi + SP_Y]
    movss xmm2, [rsi + SP_Z]
    call ent_project
    test eax, eax
    jz .out
    movss xmm6, [ent_proj + 8]       ; depth
    movss xmm0, [er_inv_s]
    divss xmm0, xmm6
    movss xmm1, [rsi + SP_HW]
    mulss xmm1, xmm0                 ; half width in pixels
    movss xmm2, [rsi + SP_HH]
    mulss xmm2, xmm0
    movss xmm3, [ent_proj]
    subss xmm3, xmm1                 ; left
    movss LV(160), xmm3
    movss xmm4, [ent_proj + 4]
    subss xmm4, xmm2                 ; top
    movss LV(164), xmm4
    ; columns
    movss xmm0, xmm3
    maxss xmm0, [f_0]
    minss xmm0, [er_hi4]
    roundss xmm0, xmm0, 2
    cvttss2si r12d, xmm0             ; x0
    movss xmm0, [ent_proj]
    addss xmm0, xmm1
    maxss xmm0, [f_neg1]
    minss xmm0, [er_max4]
    roundss xmm0, xmm0, 1
    cvttss2si r13d, xmm0             ; x1
    movss xmm0, xmm4
    maxss xmm0, [f_0]
    minss xmm0, [er_hi4 + 4]
    roundss xmm0, xmm0, 2
    cvttss2si r14d, xmm0             ; y0
    movss xmm0, [ent_proj + 4]
    addss xmm0, xmm2
    maxss xmm0, [f_neg1]
    minss xmm0, [er_max4 + 4]
    roundss xmm0, xmm0, 1
    cvttss2si r15d, xmm0             ; y1
    cmp r12d, r13d
    jg .out
    cmp r14d, r15d
    jg .out
    cvtsi2ss xmm0, dword [rsi + SP_W]
    addss xmm1, xmm1
    divss xmm0, xmm1
    movss xmm7, xmm0                 ; texels per pixel across
    cvtsi2ss xmm0, dword [rsi + SP_H]
    addss xmm2, xmm2
    divss xmm0, xmm2
    movss LV(172), xmm0
    mov ecx, [rsi + SP_LUM]
    call er_colour
    movq xmm8, rax
    movq xmm9, rdx
.row:
    cmp r14d, r15d
    jg .out
    cvtsi2ss xmm0, r14d
    movss xmm1, xmm0
    subss xmm0, LV(164)
    mulss xmm0, LV(172)
    cvttss2si eax, xmm0
    xor edx, edx
    test eax, eax
    cmovs eax, edx
    mov edx, [rsi + SP_H]
    dec edx
    cmp eax, edx
    cmovg eax, edx
    imul eax, [rsi + SP_STRIDE]
    mov rbx, [rsi + SP_PTR]
    lea rbx, [rbx + rax * 4]         ; the texel row
    ; is this row under the water that is drawn there?
    xor r10d, r10d
    cmp dword [ent_water_on], 0
    je .dry
    mulss xmm1, [c_dv + 4]
    addss xmm1, [c_base + 4]
    mulss xmm1, xmm6
    addss xmm1, [c_pos + 4]
    comiss xmm1, [ent_water_y]
    setb r10b
.dry:
    cvtsi2ss xmm10, r12d
    subss xmm10, LV(160)
    mulss xmm10, xmm7                ; texel across at x0
    imul eax, r14d, SCR_W * 4
    lea rdi, [zbuf]
    add rdi, rax
    lea r11, [framebuf]
    add r11, rax
    mov ecx, r12d
    mov r8d, [rsi + SP_W]
    dec r8d
.pixel:
    comiss xmm6, [rdi + rcx * 4]
    jae .next
    cvttss2si eax, xmm10
    xor edx, edx
    test eax, eax
    cmovs eax, edx
    cmp eax, r8d
    cmovg eax, r8d
    mov eax, [rbx + rax * 4]
    test eax, eax
    jz .next
    movd xmm0, eax
    pmovzxbw xmm0, xmm0
    pmullw xmm0, xmm8
    paddusw xmm0, xmm9
    psrlw xmm0, 8
    packuswb xmm0, xmm0
    test r10d, r10d
    jz .store
    movd xmm1, [r11 + rcx * 4]
    pavgb xmm0, xmm1
.store:
    movd [r11 + rcx * 4], xmm0
    movss [rdi + rcx * 4], xmm6
    inc dword [ent_pixels]
.next:
    addss xmm10, xmm7
    inc ecx
    cmp ecx, r13d
    jle .pixel
    inc r14d
    jmp .row
.out:
    RESTORE_XMM 10, 0
    PROC_END

; ================================================================ shadows
; darken the ground below (xmm0, xmm1, xmm2) within radius xmm3: every pixel
; whose depth says it lies on a flat surface under the thing, up to 2 blocks
er_shadow:
    PROC_BEGIN 192                   ; 0 saved xmm, 160 radius^2, 164 1/r^2,
    SAVE_XMM 10, 0                   ; 168 strength x 256
    movss xmm6, xmm0                 ; ex
    movss xmm7, xmm1                 ; ey
    movss xmm8, xmm2                 ; ez
    movss xmm9, xmm3                 ; r
    call ent_env_at
    mov eax, 256
    sub eax, [es_fw]
    jle .out
    cvtsi2ss xmm0, eax
    mulss xmm0, [f_05]
    movss LV(168), xmm0
    movss xmm0, xmm9
    mulss xmm0, xmm0
    movss LV(160), xmm0
    movss xmm1, [f_1]
    divss xmm1, xmm0
    movss LV(164), xmm1
    ; the screen rectangle of the volume the shadow can fall in
%assign k 0
%rep 12
    mov eax, [er_identity + k * 4]
    mov [bj_row + k * 4], eax
%assign k k + 1
%endrep
    movss xmm0, xmm6
    subss xmm0, xmm9
    movss [bj_t], xmm0
    movss xmm0, xmm7
    subss xmm0, [f_2]
    movss [bj_t + 4], xmm0
    movss xmm0, xmm8
    subss xmm0, xmm9
    movss [bj_t + 8], xmm0
    mov dword [bj_t + 12], 0
    movss xmm0, xmm9
    addss xmm0, xmm0
    movss [bj_s], xmm0
    movss [bj_s + 8], xmm0
    mov eax, [f_205]
    mov [bj_s + 4], eax
    mov dword [bj_s + 12], 0
    call er_columns
    call er_box_rect
    test eax, eax
    jz .out
    mov r13d, [rc_y0]
.row:
    cmp r13d, [rc_y1]
    jg .out
    cvtsi2ss xmm0, r13d
    movss xmm10, [c_dv + 4]
    mulss xmm10, xmm0
    addss xmm10, [c_base + 4]        ; slope down this row
    comiss xmm10, [f_neg001]
    ja .row_next                     ; level or looking up: no floor here
    movss xmm11, [c_dv]
    mulss xmm11, xmm0
    addss xmm11, [c_base]            ; ray x at pixel 0
    movss xmm12, [c_dv + 8]
    mulss xmm12, xmm0
    addss xmm12, [c_base + 8]
    imul eax, r13d, SCR_W * 4
    lea rsi, [zbuf]
    add rsi, rax
    lea rdi, [framebuf]
    add rdi, rax
    mov ecx, [rc_x0]
.pixel:
    movss xmm0, [rsi + rcx * 4]      ; depth
    comiss xmm0, [f_far_test]
    jae .next
    movss xmm1, xmm0
    mulss xmm1, xmm10
    addss xmm1, [c_pos + 4]          ; height of what is seen
    movss xmm2, xmm7
    subss xmm2, xmm1                 ; below the feet by
    comiss xmm2, [f_neg005]
    jb .next
    comiss xmm2, [f_2]
    ja .next
    cvtsi2ss xmm3, ecx
    movss xmm4, xmm3
    mulss xmm3, [c_du]
    addss xmm3, xmm11
    mulss xmm3, xmm0
    addss xmm3, [c_pos]
    subss xmm3, xmm6
    mulss xmm3, xmm3
    mulss xmm4, [c_du + 8]
    addss xmm4, xmm12
    mulss xmm4, xmm0
    addss xmm4, [c_pos + 8]
    subss xmm4, xmm8
    mulss xmm4, xmm4
    addss xmm3, xmm4                 ; distance^2 from the axis
    comiss xmm3, LV(160)
    jae .next
    ; only block tops (whole, half and farmland heights) take a shadow
    movss xmm4, xmm1
    addss xmm4, xmm4
    roundss xmm5, xmm4, 0
    subss xmm4, xmm5
    andps xmm4, [er_abs4]
    comiss xmm4, [f_008]
    jbe .flat
    movss xmm4, xmm1
    roundss xmm5, xmm4, 1
    subss xmm4, xmm5
    subss xmm4, [f_farmland]
    andps xmm4, [er_abs4]
    comiss xmm4, [f_004]
    ja .next
.flat:
    ; fainter with height and towards the rim
    maxss xmm2, [f_0]
    mulss xmm2, [f_05]
    movss xmm4, [f_1]
    subss xmm4, xmm2
    mulss xmm3, LV(164)
    movss xmm5, [f_1]
    subss xmm5, xmm3
    mulss xmm5, [f_25]
    minss xmm5, [f_1]
    mulss xmm4, xmm5
    mulss xmm4, LV(168)
    cvttss2si eax, xmm4
    test eax, eax
    jle .next
    neg eax
    add eax, 256
    movd xmm0, eax
    pshuflw xmm0, xmm0, 0
    movd xmm1, [rdi + rcx * 4]
    pmovzxbw xmm1, xmm1
    pmullw xmm1, xmm0
    psrlw xmm1, 8
    packuswb xmm1, xmm1
    movd [rdi + rcx * 4], xmm1
.next:
    inc ecx
    cmp ecx, [rc_x1]
    jle .pixel
.row_next:
    inc r13d
    jmp .row
.out:
    RESTORE_XMM 10, 0
    PROC_END

; shadows of everything that casts one
er_shadows:
    PROC_BEGIN
    lea rbx, [entities]
    xor esi, esi
.entity:
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .next
    mov eax, [rbx + E_TYPE]
    mov edi, __float32__(0.17)
    cmp eax, ET_ITEM
    je .cast
    mov edi, __float32__(0.55)
    cmp eax, ET_TNT
    je .cast
    cmp eax, ET_ZOMBIE
    jb .next
    cmp eax, NUM_ENT_TYPES
    jae .next
    lea rcx, [mdl_of_type]
    movzx eax, byte [rcx + rax]
    imul eax, eax, MD_SIZE
    lea rcx, [mdl_models]
    mov edi, [rcx + rax + MD_SHADOW]
.cast:
    call er_interp
    movss xmm0, [er_pos]
    subss xmm0, [c_pos]
    movss xmm1, [er_pos + 8]
    subss xmm1, [c_pos + 8]
    mulss xmm0, xmm0
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [er_shadow_far]
    ja .next
    movss xmm0, [er_pos]
    movss xmm1, [er_pos + 4]
    movss xmm2, [er_pos + 8]
    movd xmm3, edi
    call er_shadow
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .entity
    cmp dword [view_mode], 0
    je .done
    cmp dword [p_dead], 0
    jne .done
    movss xmm0, [player_x]
    movss xmm1, [player_y]
    movss xmm2, [player_z]
    movss xmm3, [f_04]
    call er_shadow
.done:
    PROC_END

; ================================================================ the frame
render_entities:
    PROC_BEGIN
    call ent_camera_setup
    mov dword [ent_drawn], 0
    mov dword [ent_pixels], 0
    cmp dword [opt_fancy], 0
    je .shadowed                     ; Fast graphics: no entity shadows
    call er_shadows
.shadowed:
    lea rbx, [entities]
    xor esi, esi
.entity:
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .next
    mov eax, [rbx + E_TYPE]
    cmp eax, NUM_ENT_TYPES
    jae .next
    ETY_ROW rax, rax
    mov rax, [rax + ETY_RENDER]
    test rax, rax
    jz .next
    mov rcx, rbx
    movss xmm1, [ent_partial]
    call rax
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .entity
    cmp dword [view_mode], 0
    je .done
    call er_player
.done:
    PROC_END

; ================================================================ walking
; rcx = {limb phase, amount, body yaw}; xmm0, xmm1 = the move of this tick,
; xmm2 = the yaw it looks at
er_gait:
    PROC_BEGIN 32                    ; 0 dx, 4 dz, 8 yaw, 12 target
    mov rbx, rcx
    movss LV(0), xmm0
    movss LV(4), xmm1
    movss LV(8), xmm2
    mulss xmm0, xmm0
    mulss xmm1, xmm1
    addss xmm0, xmm1                 ; distance^2
    movss xmm3, [rbx + 8]
    movss LV(12), xmm3
    comiss xmm0, [f_moving]
    jbe .still
    fld dword LV(0)
    fld dword LV(4)
    fpatan                           ; atan2(dx, dz)
    fstp dword LV(12)
.still:
    sqrtss xmm0, xmm0
    mulss xmm0, [f_4]
    minss xmm0, [f_1]
    subss xmm0, [rbx + 4]
    mulss xmm0, [f_04]
    addss xmm0, [rbx + 4]
    movss [rbx + 4], xmm0
    mulss xmm0, [f_gait]
    addss xmm0, [rbx]
    comiss xmm0, [f_limb_wrap]
    jb .phase
    subss xmm0, [f_limb_wrap]
.phase:
    movss [rbx], xmm0
    movss xmm0, LV(12)
    subss xmm0, [rbx + 8]
    call er_wrap
    mulss xmm0, [f_turn]
    addss xmm0, [rbx + 8]
    movss [rbx + 8], xmm0
    ; the head may only turn so far: the body follows
    movss xmm0, LV(8)
    subss xmm0, [rbx + 8]
    call er_wrap
    minss xmm0, [f_head_max]
    maxss xmm0, [f_neg_head]
    movss xmm2, LV(8)
    subss xmm2, xmm0
    movss xmm1, xmm0
    andps xmm1, [er_abs4]
    comiss xmm1, [f_head_ease]
    jbe .set
    mulss xmm0, [f_002]
    mulss xmm0, [f_10]
    addss xmm2, xmm0
.set:
    movss [rbx + 8], xmm2
    PROC_END

; TICK: walk animation of the mobs and of the player (third person)
ent_anim_tick:
    PROC_BEGIN
    lea rbx, [entities]
    xor esi, esi
.entity:
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .next
    mov eax, [rbx + E_TYPE]
    sub eax, ET_ZOMBIE
    cmp eax, ET_GIANT - ET_ZOMBIE
    ja .next
    cmp dword [rbx + E_AGE], 1
    jg .known
    mov eax, [rbx + E_YAW]
    mov [rbx + E_BODYYAW], eax
.known:
    lea rcx, [rbx + E_LIMB]
    movss xmm0, [rbx + E_X]
    subss xmm0, [rbx + E_PX]
    movss xmm1, [rbx + E_Z]
    subss xmm1, [rbx + E_PZ]
    movss xmm2, [rbx + E_YAW]
    call er_gait
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .entity
    ; the player has no previous position: remember it here
    movss xmm0, [player_x]
    subss xmm0, [pl_lx]
    movss xmm1, [player_z]
    subss xmm1, [pl_lz]
    cmp dword [pl_valid], 0
    je .jump
    movss xmm2, xmm0
    andps xmm2, [er_abs4]
    movss xmm3, xmm1
    andps xmm3, [er_abs4]
    maxss xmm2, xmm3
    comiss xmm2, [f_2]
    jbe .walk
.jump:                               ; a teleport or a new origin
    xorps xmm0, xmm0
    xorps xmm1, xmm1
    cmp dword [pl_valid], 0
    jne .walk
    mov eax, [yaw]
    mov [pl_gait + 8], eax
.walk:
    mov eax, [player_x]
    mov [pl_lx], eax
    mov eax, [player_z]
    mov [pl_lz], eax
    mov dword [pl_valid], 1
    lea rcx, [pl_gait]
    movss xmm2, [yaw]
    call er_gait
    PROC_END
