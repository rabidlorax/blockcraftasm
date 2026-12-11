; Blockcraft ASM - day and night, sky and fog colours, sun, moon, stars and
; cloud data, render distance. Owner: P03 RENDER-CORE. The sun, moon and cloud
; map are Blockcraft's (art/skyart.inc).
;
; The day is 24000 ticks (world_time): 0 sunrise side of morning, 6000 noon,
; 12000 sunset, 13800 night, 18000 midnight, 22200 dawn. sky_darken goes from
; 0 (day) to 11 (night, sky light 4). sky_frame prepares everything the ray
; caster reads once per frame; sky_tick keeps sky_darken right for the game
; even when nothing is drawn.
;
; Fixed hooks: sky_tick (TICK), render_set_distance(ecx = 0 far .. 3 tiny)
%include "common.inc"

global sky_tick, render_set_distance, sky_frame, sky_init, fog_bright
global sky_grad, sky_fog_colour, sky_sun_x, sky_sun_y, sky_stars
global sky_dusk, sky_dusk_colour, sky_dusk_dir
global sky_cloud_colour, sky_cloud_lo, sky_cloud_hi, sky_cloud_ox, sky_cloud_oz
global sky_cloud_map, sky_water_murk, sky_lava_fog, sky_sun_tex, sky_moon_tex

%define CLOUD_Y      108
%define CLOUD_THICK  4
%define CLOUD_CELLS  256                 ; cells a side of the cloud map
%define CLOUD_PERIOD 3072                ; 256 cells of 12 blocks
%define SUN_SIDE     128                 ; texels a side (raycast.asm samples
%define MOON_SIDE    32                  ; sky_sun_tex and sky_moon_tex)

section .rdata align=16
; per option: walk distance, fog start, fog end, chunk radius
dist_table:
    dd 240.0, 150.0, 236.0, 15         ; far
    dd 128.0, 76.0, 120.0, 9           ; normal
    dd 64.0, 34.0, 60.0, 5             ; short
    dd 32.0, 14.0, 30.0, 3             ; tiny
; how far the fog colour leans towards the sky colour, per option
fog_lean:   dd 0.293, 0.240, 0.159, 0.0
sign_mask:  dd 0x80000000, 0x80000000, 0x80000000, 0x80000000
abs_bits:   dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
f_zero:     dd 0.0
f_one:      dd 1.0
f_neg_one:  dd -1.0
f_half:     dd 0.5
f_two:      dd 2.0
f_pi:       dd 3.14159265
f_2pi:      dd 6.2831853
f_third:    dd 0.3333333
f_quarter:  dd 0.25
f_day:      dd 24000.0
f_20:       dd 20.0
f_11:       dd 11.0
f_255:      dd 255.0
f_256:      dd 256.0
f_230:      dd 230.0
f_third_rd: dd 0.3333333
f_ease:     dd 0.15
f_075:      dd 0.75
f_star:     dd 205.0
f_dusk_w:   dd 0.4
f_dusk_k:   dd 235.0
f_006:      dd 0.06
f_094:      dd 0.94
f_009:      dd 0.09
f_091:      dd 0.91
f_01:       dd 0.1
f_09:       dd 0.9
f_015:      dd 0.15
f_085:      dd 0.85
f_02:       dd 0.2
f_04:       dd 0.4
f_06:       dd 0.6
f_08:       dd 0.8
f_03:       dd 0.3
f_07:       dd 0.7
f_period:   dd 3072.0
f_cloud_z:  dd 3.96                      ; Blockcraft's pattern offset, 0.33 cells
; colours as r, g, b floats
col_sky:    dd 136.0, 187.0, 255.0       ; #88BBFF
col_fog:    dd 176.0, 208.0, 255.0       ; #B0D0FF
col_murk:   dd 18.0, 56.0, 104.0
; cloud face shades: underside, top, x side, z side (Blockcraft's)
cloud_shade: dd 0.70, 1.0, 0.90, 0.80

section .data
align 4
sky_cloud_lo:  dd 108.0
sky_cloud_hi:  dd 112.0
sky_lava_fog:  dd 0x00982904
fog_bright:    dd -1.0                   ; eased brightness of the fog

section .bss
alignb 16
sky_grad:         resd 256               ; horizon (0) .. zenith colours
sky_sun_tex:      resd SUN_SIDE * SUN_SIDE
sky_moon_tex:     resd MOON_SIDE * MOON_SIDE
sky_cloud_map:    resb CLOUD_CELLS * CLOUD_CELLS
sky_fog_colour:   resd 1
sky_sun_x:        resd 1                 ; direction of the sun (z is 0)
sky_sun_y:        resd 1
sky_stars:        resd 1                 ; star brightness 0..256
sky_dusk:         resd 1                 ; dawn / dusk glow strength 0..256
sky_dusk_colour:  resd 1
sky_dusk_dir:     resd 1                 ; +1.0 or -1.0: the sun's side of x
sky_cloud_colour: resd 4
sky_cloud_ox:     resd 1
sky_cloud_oz:     resd 1
sky_water_murk:   resd 1

section .text

; xmm0 = sun angle 0..1 (0 = noon, 0.5 = midnight) of tick eax (0..23999)
; plus xmm0 of a tick
celestial:
    sub rsp, 40
    cvtsi2ss xmm1, eax
    addss xmm1, xmm0
    divss xmm1, [f_day]
    subss xmm1, [f_quarter]
    comiss xmm1, [f_zero]
    jae .wrapped
    addss xmm1, [f_one]
.wrapped:
    movss [rsp + 32], xmm1           ; linear part
    movaps xmm0, xmm1
    mulss xmm0, [f_pi]
    call math_sincos                 ; xmm1 = cos
    movss xmm0, [f_one]
    subss xmm0, xmm1
    mulss xmm0, [f_half]             ; eased part
    subss xmm0, [rsp + 32]
    mulss xmm0, [f_third]
    addss xmm0, [rsp + 32]
    add rsp, 40
    ret

; xmm0 = sun angle now
sun_angle_now:
    sub rsp, 40
    mov rax, [world_time]
    xor edx, edx
    mov ecx, DAY_TICKS
    div rcx
    mov eax, edx
    movss xmm0, [tick_accum]         ; part of the next tick
    mulss xmm0, [f_20]
    minss xmm0, [f_one]
    maxss xmm0, [f_zero]
    call celestial
    add rsp, 40
    ret

; sky_darken from xmm1 = cos(angle * 2 pi); xmm0 = daylight 0..1 on return
darken_from_cos:
    movaps xmm0, xmm1
    addss xmm0, xmm0
    addss xmm0, [f_half]
    maxss xmm0, [f_zero]
    minss xmm0, [f_one]
    movss xmm2, [f_one]
    subss xmm2, xmm0
    mulss xmm2, [f_11]
    cvttss2si eax, xmm2
    mov [sky_darken], eax
    ret

sky_tick:
    sub rsp, 40
    mov rax, [world_time]
    xor edx, edx
    mov ecx, DAY_TICKS
    div rcx
    mov eax, edx
    xorps xmm0, xmm0
    call celestial
    mulss xmm0, [f_2pi]
    call math_sincos
    call darken_from_cos
    add rsp, 40
    ret
TICK sky_tick

render_set_distance:
    and ecx, 3
    mov [opt_render], ecx
    shl ecx, 4
    lea rax, [dist_table]
    add rax, rcx
    mov edx, [rax]
    mov [render_dist], edx
    mov edx, [rax + 4]
    mov [fog_start], edx
    mov edx, [rax + 8]
    mov [fog_end], edx
    mov edx, [rax + 12]
    mov [load_radius], edx
    ret

; eax = 0x00RRGGBB of the three floats at rcx (0..255). leaf: eax edx xmm0
pack_rgb:
    movss xmm0, [rcx]
    minss xmm0, [f_255]
    maxss xmm0, [f_zero]
    cvtss2si eax, xmm0
    shl eax, 8
    movss xmm0, [rcx + 4]
    minss xmm0, [f_255]
    maxss xmm0, [f_zero]
    cvtss2si edx, xmm0
    or eax, edx
    shl eax, 8
    movss xmm0, [rcx + 8]
    minss xmm0, [f_255]
    maxss xmm0, [f_zero]
    cvtss2si edx, xmm0
    or eax, edx
    ret

; eax = eax * (256 - ecx) / 256 + edx * ecx / 256 per channel
mix_rgb:
    movd xmm0, eax
    pmovzxbw xmm0, xmm0
    movd xmm1, edx
    pmovzxbw xmm1, xmm1
    movd xmm2, ecx
    pshuflw xmm2, xmm2, 0
    psubw xmm1, xmm0
    pmullw xmm1, xmm2
    psllw xmm0, 8
    paddw xmm0, xmm1
    psrlw xmm0, 8
    packuswb xmm0, xmm0
    movd eax, xmm0
    ret

; prepare the colours of this frame. ecx = light level 0..15 around the eye
; (night not subtracted: it darkens the fog in caves)
; locals: 0 level, 4 daylight, 8 cos, 12 sin, 16 sky rgb, 32 fog rgb,
;         48 work rgb, 64 eye brightness
sky_frame:
    PROC_BEGIN 80
    mov LV(0), ecx
    call sun_angle_now
    mulss xmm0, [f_2pi]
    call math_sincos
    movss LV(12), xmm0
    movss LV(8), xmm1
    movss [sky_sun_y], xmm1
    xorps xmm0, [sign_mask]
    movss [sky_sun_x], xmm0
    movss xmm1, [f_one]
    comiss xmm0, [f_zero]
    jae .dir
    movss xmm1, [f_neg_one]
.dir:
    movss [sky_dusk_dir], xmm1
    movss xmm1, LV(8)
    call darken_from_cos
    movss LV(4), xmm0

    ; brightness around the eye
    mov eax, LV(0)
    and eax, 15
    lea rcx, [light_bright]
    cvtsi2ss xmm0, dword [rcx + rax * 4]
    divss xmm0, [f_256]
    movss LV(64), xmm0

    ; sky = sky colour * daylight; fog dims less
    xor ebx, ebx
.chan:
    lea rax, [col_sky]
    movss xmm0, [rax + rbx * 4]
    mulss xmm0, LV(4)
    movss LV(16 + rbx * 4), xmm0
    movss xmm1, LV(4)
    cmp ebx, 2
    je .blue
    mulss xmm1, [f_094]
    addss xmm1, [f_006]
    jmp .fog_chan
.blue:
    mulss xmm1, [f_091]
    addss xmm1, [f_009]
.fog_chan:
    lea rax, [col_fog]
    mulss xmm1, [rax + rbx * 4]
    ; lean towards the sky colour for long view distances
    movss xmm0, LV(16 + rbx * 4)
    subss xmm0, xmm1
    mov eax, [opt_render]
    and eax, 3
    lea rcx, [fog_lean]
    mulss xmm0, [rcx + rax * 4]
    addss xmm0, xmm1
    movss LV(32 + rbx * 4), xmm0
    inc ebx
    cmp ebx, 3
    jb .chan

    ; fog fades with the light around the eye (more at short distances)
    mov eax, [opt_render]
    and eax, 3
    neg eax
    add eax, 3
    cvtsi2ss xmm1, eax
    mulss xmm1, [f_third_rd]         ; share kept regardless
    movss xmm0, [f_one]
    subss xmm0, xmm1
    mulss xmm0, LV(64)
    addss xmm0, xmm1                 ; target
    movss xmm1, [fog_bright]
    comiss xmm1, [f_zero]
    jb .snap
    movaps xmm2, xmm0
    subss xmm2, xmm1
    mulss xmm2, [f_ease]
    addss xmm1, xmm2
    movaps xmm0, xmm1
.snap:
    movss [fog_bright], xmm0
    xor ebx, ebx
.dim:
    movss xmm1, LV(32 + rbx * 4)
    mulss xmm1, xmm0
    movss LV(32 + rbx * 4), xmm1
    inc ebx
    cmp ebx, 3
    jb .dim

    ; gradient from the horizon (fog colour) up to the sky colour
    lea rcx, LV(16)
    call pack_rgb
    mov r12d, eax                    ; sky
    lea rcx, LV(32)
    call pack_rgb
    mov r13d, eax                    ; fog
    mov [sky_fog_colour], eax
    xor ebx, ebx
.grad:
    cvtsi2ss xmm0, ebx
    divss xmm0, [f_230]
    minss xmm0, [f_one]
    movss xmm1, [f_one]
    subss xmm1, xmm0
    mulss xmm1, xmm1
    movss xmm0, [f_one]
    subss xmm0, xmm1                 ; 1 - (1 - s)^2
    mulss xmm0, [f_256]
    cvttss2si ecx, xmm0
    mov eax, r13d
    mov edx, r12d
    call mix_rgb
    lea rdx, [sky_grad]
    mov [rdx + rbx * 4], eax
    inc ebx
    cmp ebx, 256
    jb .grad

    ; dawn and dusk glow
    mov dword [sky_dusk], 0
    movss xmm0, LV(8)
    andps xmm0, [abs_bits]
    divss xmm0, [f_dusk_w]
    movss xmm1, [f_one]
    subss xmm1, xmm0
    comiss xmm1, [f_zero]
    jbe .no_dusk
    mulss xmm1, [f_dusk_k]
    cvttss2si eax, xmm1
    mov [sky_dusk], eax
    movss xmm0, LV(8)
    divss xmm0, [f_dusk_w]
    mulss xmm0, [f_half]
    addss xmm0, [f_half]             ; p = 0..1
    movaps xmm1, xmm0
    mulss xmm1, [f_03]
    addss xmm1, [f_07]
    mulss xmm1, [f_255]
    movss LV(48), xmm1
    mulss xmm0, xmm0
    mulss xmm0, [f_07]
    addss xmm0, [f_02]
    mulss xmm0, [f_255]
    movss LV(52), xmm0
    movss xmm0, [f_255]
    mulss xmm0, [f_02]
    movss LV(56), xmm0
    lea rcx, LV(48)
    call pack_rgb
    mov [sky_dusk_colour], eax
.no_dusk:

    ; stars: bright only in the real night
    movss xmm0, LV(8)
    addss xmm0, xmm0
    addss xmm0, [f_075]
    movss xmm1, [f_one]
    subss xmm1, xmm0
    maxss xmm1, [f_zero]
    minss xmm1, [f_one]
    mulss xmm1, xmm1
    mulss xmm1, [f_star]
    cvttss2si eax, xmm1
    mov [sky_stars], eax

    ; clouds: white by day, dark blue-grey at night
    xor ebx, ebx
.cloud:
    xor esi, esi
.cloud_chan:
    movss xmm0, LV(4)
    cmp esi, 2
    je .cloud_blue
    mulss xmm0, [f_09]
    addss xmm0, [f_01]
    jmp .cloud_scale
.cloud_blue:
    mulss xmm0, [f_085]
    addss xmm0, [f_015]
.cloud_scale:
    mulss xmm0, [f_255]
    lea rax, [cloud_shade]
    mulss xmm0, [rax + rbx * 4]
    movss LV(48 + rsi * 4), xmm0
    inc esi
    cmp esi, 3
    jb .cloud_chan
    lea rcx, LV(48)
    call pack_rgb
    lea rdx, [sky_cloud_colour]
    mov [rdx + rbx * 4], eax
    inc ebx
    cmp ebx, 4
    jb .cloud

    ; layer height: slabs on Fancy, a flat sheet on Fast
    mov eax, CLOUD_Y
    cmp dword [opt_fancy], 0
    je .flat
    add eax, CLOUD_THICK
.flat:
    cvtsi2ss xmm0, eax
    movss [sky_cloud_hi], xmm0
    ; position: origin (modulo the pattern) plus the drift
    mov eax, [world_origin_x]
    cdq
    mov ecx, CLOUD_PERIOD
    idiv ecx
    cvtsi2ss xmm0, edx
    movss xmm1, [cloud_scroll]
    movaps xmm2, xmm1
    divss xmm2, [f_period]
    roundss xmm2, xmm2, 1
    mulss xmm2, [f_period]
    subss xmm1, xmm2
    addss xmm0, xmm1
    movss [sky_cloud_ox], xmm0
    mov eax, [world_origin_z]
    cdq
    mov ecx, CLOUD_PERIOD
    idiv ecx
    cvtsi2ss xmm0, edx
    addss xmm0, [f_cloud_z]
    movss [sky_cloud_oz], xmm0

    ; under water: darker at night and in unlit places
    movss xmm3, LV(4)
    mulss xmm3, [f_08]
    addss xmm3, [f_02]
    movss xmm0, LV(64)
    mulss xmm0, [f_06]
    addss xmm0, [f_04]
    mulss xmm3, xmm0
    xor ebx, ebx
.murk:
    lea rax, [col_murk]
    movss xmm0, [rax + rbx * 4]
    mulss xmm0, xmm3
    movss LV(48 + rbx * 4), xmm0
    inc ebx
    cmp ebx, 3
    jb .murk
    lea rcx, LV(48)
    call pack_rgb
    mov [sky_water_murk], eax
    PROC_END

; ---------------------------------------------------------------- textures
; unpack Blockcraft's sun, moon and cloud map (art/skyart.inc)
sky_init:
    PROC_BEGIN
    ; ---- sun: its top left quarter, mirrored both ways
    xor ebx, ebx                     ; row * 128 + column
    lea rsi, [art_sun_quarter]
    lea rdi, [sky_sun_tex]
.sun:
    mov eax, ebx
    and eax, SUN_SIDE - 1            ; column
    cmp eax, SUN_SIDE / 2
    jb .column
    xor eax, SUN_SIDE - 1
.column:
    mov ecx, ebx
    shr ecx, 7                       ; row
    cmp ecx, SUN_SIDE / 2
    jb .row
    xor ecx, SUN_SIDE - 1
.row:
    shl ecx, 6
    add eax, ecx
    mov eax, [rsi + rax * 4]
    mov [rdi + rbx * 4], eax
    inc ebx
    cmp ebx, SUN_SIDE * SUN_SIDE
    jb .sun
    ; ---- moon
    lea rsi, [art_moon]
    lea rdi, [sky_moon_tex]
    mov ecx, MOON_SIDE * MOON_SIDE
    rep movsd
    ; ---- clouds: a bit a cell to a byte a cell
    lea rsi, [art_clouds]
    lea rdi, [sky_cloud_map]
    xor ebx, ebx                     ; row * 256 + column
.cell:
    bt [rsi], ebx
    setc al
    mov [rdi + rbx], al
    inc ebx
    cmp ebx, CLOUD_CELLS * CLOUD_CELLS
    jb .cell
    PROC_END
INIT sky_init
