; Blockcraft ASM - terrain generation. Owner: P01 GEN.
;
; The world is a 3D density field: two fractal noise fields (low, high) are
; blended by a third (the selector) and pulled against a base height that
; comes from 2D "continent", "hill" and "mountain" noise. Where the density is
; positive there is stone, so overhangs, pillars and islands appear by
; themselves; open space up to y = 64 is water, and nothing reaches y =
; GEN_CUT (tall mountains are cut flat there). The field is sampled every
; 4 x 8 x 4 blocks and interpolated. After it: grass / dirt / beaches, ragged
; bedrock, then caves (caves.asm) and ore veins and pockets (features.asm).
; Beyond 12,550,821 blocks from the centre the noise "breaks" into a wall.
;
; Fixed hook: gen_chunk(rcx = chunk buffer, edx = cx, r8d = cz)
;   Runs on a WORKER thread. CB_BLOCKS and CB_DATA arrive zeroed. Writes only
;   the buffer; reads only world_seed and constant tables. All state is on
;   the stack, so several workers may run it at once.
;
; Noise coordinates are 64-bit fixed point (block * frequency in 1/65536), so
; they stay exact millions of blocks out.
%include "common.inc"

global gen_chunk, gen_terrain, gen_column_height
global gen_hash2, gen_noise2, gen_fbm2, gen_fbm3, gen_mix, gen_sin

%define GEN_CUT      121                 ; no terrain at or above this y
%define FAR_EDGE     12550821            ; noise breaks beyond this |x| or |z|
%define SPAWN_R2     36864               ; 192^2: gentle land around the centre

%define COL_FLOATS   20                  ; 17 samples (y = 0, 8, .. 128) padded
%define COL_BYTES    (COL_FLOATS * 4)
%define PLANE_BYTES  (5 * COL_BYTES)

; one octave: horizontal wavelength, vertical wavelength, salt, amplitude
%macro OCT 4
    dd 65536 / (%1), 65536 / (%2), %3
    dd %4
%endmacro

section .rdata align=16
f_abs_mask:     dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
; 16 gradient directions (3D), 4 floats each
grad3:
    dd  1.0,  1.0,  0.0, 0.0
    dd -1.0,  1.0,  0.0, 0.0
    dd  1.0, -1.0,  0.0, 0.0
    dd -1.0, -1.0,  0.0, 0.0
    dd  1.0,  0.0,  1.0, 0.0
    dd -1.0,  0.0,  1.0, 0.0
    dd  1.0,  0.0, -1.0, 0.0
    dd -1.0,  0.0, -1.0, 0.0
    dd  0.0,  1.0,  1.0, 0.0
    dd  0.0, -1.0,  1.0, 0.0
    dd  0.0,  1.0, -1.0, 0.0
    dd  0.0, -1.0, -1.0, 0.0
    dd  1.0,  1.0,  0.0, 0.0
    dd -1.0,  1.0,  0.0, 0.0
    dd  0.0, -1.0,  1.0, 0.0
    dd  0.0, -1.0, -1.0, 0.0
; 8 gradient directions (2D)
grad2:
    dd 1.0, 1.0,  -1.0, 1.0,  1.0, -1.0,  -1.0, -1.0
    dd 1.0, 0.0,  -1.0, 0.0,  0.0,  1.0,   0.0, -1.0

oct_continent:  dd 3
    OCT 384, 384, 11, 1.0
    OCT 160, 160, 12, 0.45
    OCT  64,  64, 13, 0.16
oct_mountain:   dd 2
    OCT 300, 300, 21, 1.0
    OCT 120, 120, 22, 0.4
oct_hill:       dd 2
    OCT  88,  88, 31, 1.0
    OCT  40,  40, 32, 0.4
oct_low:        dd 3
    OCT  96,  64, 41, 1.0
    OCT  48,  32, 42, 0.5
    OCT  24,  24, 43, 0.25
oct_high:       dd 3
    OCT  96,  64, 51, 1.0
    OCT  48,  32, 52, 0.5
    OCT  24,  24, 53, 0.25
oct_select:     dd 2
    OCT  72,  56, 61, 1.0
    OCT  36,  32, 62, 0.5
oct_far:        dd 2
    OCT  40,  40, 63, 1.0
    OCT  16,  24, 64, 0.6
oct_sand:       dd 2
    OCT  64,  64, 71, 1.0
    OCT  20,  20, 72, 0.3
oct_gravel:     dd 2
    OCT  48,  48, 81, 1.0
    OCT  16,  16, 82, 0.4
oct_depth:      dd 1
    OCT  24,  24, 91, 1.0

f_inv24:      dd 0.000000059604645
f_inv65536:   dd 0.0000152587890625
f_inv_2pi:    dd 0.15915494
f_zero:       dd 0.0
f_one:        dd 1.0
f_two:        dd 2.0
f_three:      dd 3.0
f_four:       dd 4.0
f_six:        dd 6.0
f_ten:        dd 10.0
f_fifteen:    dd 15.0
f_half:       dd 0.5
f_quarter:    dd 0.25
f_eighth:     dd 0.125
f_225:        dd 0.225
; terrain shape
f_base:       dd 68.0
f_cont_k:     dd 42.0
f_hill_k:     dd 9.0
f_inv_spawn:  dd 0.000027126736          ; 1 / 192^2
f_spawn_lift: dd 9.0
f_spawn_flat: dd 0.7
f_coast_mid:  dd 63.5
f_coast_soft: dd 3.0
f_mount_th:   dd -0.03
f_mount_k:    dd 3.2
f_mount_amp:  dd 96.0
f_mount_lift: dd 15.0
f_land_from:  dd 60.0
f_land_k:     dd 0.0833333
f_land_min:   dd 0.25
f_amp_min:    dd 15.0
f_below_k:    dd 2.2                     ; the ground below the base is firmer
f_skip_k:     dd 1.2
f_skip_add:   dd 8.0
f_select_k:   dd 5.0
f_floor0:     dd 10.0
f_floor8:     dd 4.0
f_far_amp:    dd 100.0
f_far_top:    dd 114.0
f_far_k:      dd 1.1
f_depth_k:    dd 3.0
f_jitter:     dd 0.15
f_sand_th:    dd 0.0
f_gravel_th:  dd 0.24
f_floor_sand: dd 0.22
f_floor_grav: dd 0.12

section .text

; ================================================================ hashing
; eax = hash(ecx, edx) mixed with the world seed. leaf: eax r8d
gen_hash2:
    imul eax, ecx, 374761393
    imul r8d, edx, 668265263
    add eax, r8d
    imul r8d, dword [world_seed], 1442695041
    add eax, r8d
    mov r8d, eax
    shr r8d, 13
    xor eax, r8d
    imul eax, eax, 1274126177
    mov r8d, eax
    shr r8d, 16
    xor eax, r8d
    ret

; scramble eax (the finaliser of every small generator here). leaf: eax edx
gen_mix:
    mov edx, eax
    shr edx, 16
    xor eax, edx
    imul eax, eax, 0x85EBCA6B
    mov edx, eax
    shr edx, 13
    xor eax, edx
    imul eax, eax, 0xC2B2AE35
    mov edx, eax
    shr edx, 16
    xor eax, edx
    ret

; xmm0 = sin(xmm0), good to about 0.001, same on every machine.
; leaf: xmm0 xmm1 xmm2
gen_sin:
    mulss xmm0, [f_inv_2pi]
    roundss xmm1, xmm0, 0
    subss xmm0, xmm1
    addss xmm0, xmm0                 ; t = angle / pi in [-1, 1]
    movaps xmm1, xmm0
    andps xmm1, [f_abs_mask]
    movss xmm2, [f_one]
    subss xmm2, xmm1
    mulss xmm0, xmm2
    mulss xmm0, [f_four]             ; y = 4 t (1 - |t|)
    movaps xmm1, xmm0
    andps xmm1, [f_abs_mask]
    mulss xmm1, xmm0
    subss xmm1, xmm0
    mulss xmm1, [f_225]
    addss xmm0, xmm1
    ret

; ================================================================ value noise
; xmm0 = value of lattice point (ecx, edx) in [0,1)
lattice:
    call gen_hash2
    shr eax, 8
    cvtsi2ss xmm0, eax
    mulss xmm0, [f_inv24]
    ret

; xmm0 = smooth value noise at (xmm0, xmm1), range [0,1)
gen_noise2:
    PROC_BEGIN 32
    roundss xmm2, xmm0, 1
    roundss xmm3, xmm1, 1
    cvttss2si esi, xmm2
    cvttss2si edi, xmm3
    subss xmm0, xmm2
    subss xmm1, xmm3
    movss xmm2, [f_three]
    subss xmm2, xmm0
    subss xmm2, xmm0
    mulss xmm2, xmm0
    mulss xmm2, xmm0
    movss LV(0), xmm2
    movss xmm2, [f_three]
    subss xmm2, xmm1
    subss xmm2, xmm1
    mulss xmm2, xmm1
    mulss xmm2, xmm1
    movss LV(4), xmm2
    mov ecx, esi
    mov edx, edi
    call lattice
    movss LV(8), xmm0
    lea ecx, [rsi + 1]
    mov edx, edi
    call lattice
    movss LV(12), xmm0
    mov ecx, esi
    lea edx, [rdi + 1]
    call lattice
    movss LV(16), xmm0
    lea ecx, [rsi + 1]
    lea edx, [rdi + 1]
    call lattice
    movaps xmm3, xmm0
    movss xmm0, LV(8)
    movss xmm1, LV(12)
    subss xmm1, xmm0
    mulss xmm1, LV(0)
    addss xmm0, xmm1
    movss xmm2, LV(16)
    subss xmm3, xmm2
    mulss xmm3, LV(0)
    addss xmm2, xmm3
    subss xmm2, xmm0
    mulss xmm2, LV(4)
    addss xmm0, xmm2
    PROC_END

; ================================================================ gradient noise
%define P1 0x27D4EB2D
%define P2 0x165667B1
%define P3 0x1B873593

; [rsp + %2] = smooth step 6t^5 - 15t^4 + 10t^3 of [rsp + %1]
%macro FADE 2
    movss xmm0, [rsp + %1]
    movaps xmm1, xmm0
    mulss xmm1, [f_six]
    subss xmm1, [f_fifteen]
    mulss xmm1, xmm0
    addss xmm1, [f_ten]
    mulss xmm1, xmm0
    mulss xmm1, xmm0
    mulss xmm1, xmm0
    movss [rsp + %2], xmm1
%endmacro

; split coordinate rax (16 bit fraction): [rsp+%1] = t, [rsp+%2] = t - 1,
; eax = lattice cell
%macro SPLIT 2
    movzx edx, ax
    cvtsi2ss xmm0, edx
    mulss xmm0, [f_inv65536]
    movss [rsp + %1], xmm0
    subss xmm0, [f_one]
    movss [rsp + %2], xmm0
    sar rax, 16
%endmacro

; %1 = a + (b - a) * [rsp+%3]; %2 = b is destroyed
%macro LERP 3
    subss %2, %1
    mulss %2, [rsp + %3]
    addss %1, %2
%endmacro

; gradient dot product of one cube corner: %1 = result, %2 = hash offset,
; %3 %4 %5 = distance to the corner
%macro CORNER3 5
    lea eax, [r10 + %2]
    mov edx, eax
    shr edx, 15
    xor eax, edx
    imul eax, eax, 0x2C1B3C6D
    shr eax, 28
    shl eax, 4
    movss %1, [r11 + rax]
    mulss %1, [rsp + %3]
    movss xmm5, [r11 + rax + 4]
    mulss xmm5, [rsp + %4]
    addss %1, xmm5
    movss xmm5, [r11 + rax + 8]
    mulss xmm5, [rsp + %5]
    addss %1, xmm5
%endmacro

%macro CORNER2 4
    lea eax, [r10 + %2]
    mov edx, eax
    shr edx, 15
    xor eax, edx
    imul eax, eax, 0x2C1B3C6D
    shr eax, 29
    movss %1, [r11 + rax * 8]
    mulss %1, [rsp + %3]
    movss xmm5, [r11 + rax * 8 + 4]
    mulss xmm5, [rsp + %4]
    addss %1, xmm5
%endmacro

%macro NOISE_ENTER 0
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48                      ; 0 t, 12 t-1, 24 fade, 36 sum
    mov rsi, r9
    mov r15d, [rsi]
    add rsi, 4
    mov ebx, [world_seed]
    imul ebx, ebx, 0x5F356495
    mov dword [rsp + 36], 0
%endmacro

%macro NOISE_LEAVE 0
    movss xmm0, [rsp + 36]
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
%endmacro

; xmm0 = fractal 3D noise at block (ecx, edx, r8d), r9 = octave table.
; leaf: volatile registers and xmm0..xmm5 only
gen_fbm3:
    NOISE_ENTER
    movsxd r12, ecx
    movsxd r13, edx
    movsxd r14, r8d
    lea r11, [grad3]
.octave:
    imul ecx, dword [rsi + 8], 0x2545F491
    add ecx, ebx                     ; salt of this octave
    mov r10d, ecx
    ; x
    movsxd rax, dword [rsi]
    imul rax, r12
    movzx edx, cx
    add rax, rdx
    SPLIT 0, 12
    imul eax, eax, P1
    add r10d, eax
    ; y
    movsxd rax, dword [rsi + 4]
    imul rax, r13
    mov edx, ecx
    shr edx, 8
    movzx edx, dx
    add rax, rdx
    SPLIT 4, 16
    imul eax, eax, P2
    add r10d, eax
    ; z
    movsxd rax, dword [rsi]
    imul rax, r14
    mov edx, ecx
    shr edx, 16
    add rax, rdx
    SPLIT 8, 20
    imul eax, eax, P3
    add r10d, eax
    FADE 0, 24
    FADE 4, 28
    FADE 8, 32
    CORNER3 xmm0, 0,            0,  4,  8
    CORNER3 xmm1, P1,          12,  4,  8
    LERP xmm0, xmm1, 24
    CORNER3 xmm1, P2,           0, 16,  8
    CORNER3 xmm2, P1 + P2,     12, 16,  8
    LERP xmm1, xmm2, 24
    LERP xmm0, xmm1, 28
    CORNER3 xmm1, P3,           0,  4, 20
    CORNER3 xmm2, P1 + P3,     12,  4, 20
    LERP xmm1, xmm2, 24
    CORNER3 xmm2, P2 + P3,      0, 16, 20
    CORNER3 xmm3, P1 + P2 + P3, 12, 16, 20
    LERP xmm2, xmm3, 24
    LERP xmm1, xmm2, 28
    LERP xmm0, xmm1, 32
    mulss xmm0, [rsi + 12]
    addss xmm0, [rsp + 36]
    movss [rsp + 36], xmm0
    add rsi, 16
    dec r15d
    jnz .octave
    NOISE_LEAVE

; xmm0 = fractal 2D noise at column (ecx = x, edx = z), r9 = octave table.
; leaf: volatile registers and xmm0..xmm5 only
gen_fbm2:
    NOISE_ENTER
    movsxd r12, ecx
    movsxd r14, edx
    lea r11, [grad2]
.octave:
    imul ecx, dword [rsi + 8], 0x2545F491
    add ecx, ebx
    mov r10d, ecx
    movsxd rax, dword [rsi]
    imul rax, r12
    movzx edx, cx
    add rax, rdx
    SPLIT 0, 12
    imul eax, eax, P1
    add r10d, eax
    movsxd rax, dword [rsi]
    imul rax, r14
    mov edx, ecx
    shr edx, 16
    add rax, rdx
    SPLIT 8, 20
    imul eax, eax, P3
    add r10d, eax
    FADE 0, 24
    FADE 8, 32
    CORNER2 xmm0, 0,        0,  8
    CORNER2 xmm1, P1,      12,  8
    LERP xmm0, xmm1, 24
    CORNER2 xmm1, P3,       0, 20
    CORNER2 xmm2, P1 + P3, 12, 20
    LERP xmm1, xmm2, 24
    LERP xmm0, xmm1, 32
    mulss xmm0, [rsi + 12]
    addss xmm0, [rsp + 36]
    movss [rsp + 36], xmm0
    add rsi, 16
    dec r15d
    jnz .octave
    NOISE_LEAVE

; ================================================================ density
; clamp register %1 to +-FAR_EDGE, setting r15d if it was outside
%macro FAR_CLAMP 1
    cmp %1, FAR_EDGE
    jle %%low
    mov %1, FAR_EDGE
    mov r15d, 1
%%low:
    cmp %1, -FAR_EDGE
    jge %%ok
    mov %1, -FAR_EDGE
    mov r15d, 1
%%ok:
%endmacro

; the 17 density samples (y = 0, 8, .. 128) of column (ecx = x, edx = z) into
; the COL_FLOATS floats at r8. Positive = stone.
density_column:
    PROC_BEGIN 32                    ; 0 base, 4 amp, 8 low, 12 high, 16 t
    mov r12d, ecx
    mov r13d, edx
    mov r14, r8
    xor eax, eax
    mov [r14 + 68], eax              ; padding
    mov [r14 + 72], eax
    mov [r14 + 76], eax
    xor r15d, r15d
    FAR_CLAMP r12d
    FAR_CLAMP r13d
    xor ebx, ebx                     ; sample index
    test r15d, r15d
    jz .land

    ; beyond the edge the coordinate that overflowed stays put and the noise
    ; runs twice as fast upwards: a wall of stretched ledges and tunnels
.far:
    mov ecx, r12d
    mov edx, ebx
    shl edx, 4
    mov r8d, r13d
    lea r9, [oct_far]
    call gen_fbm3
    mulss xmm0, [f_far_amp]
    mov eax, ebx
    shl eax, 3
    cvtsi2ss xmm1, eax
    movss xmm2, [f_far_top]
    subss xmm2, xmm1
    mulss xmm2, [f_far_k]
    addss xmm0, xmm2
    jmp .store

.land:
    mov ecx, r12d
    mov edx, r13d
    lea r9, [oct_continent]
    call gen_fbm2
    mulss xmm0, [f_cont_k]
    addss xmm0, [f_base]
    movss LV(0), xmm0
    mov ecx, r12d
    mov edx, r13d
    lea r9, [oct_hill]
    call gen_fbm2
    mulss xmm0, [f_hill_k]
    addss xmm0, LV(0)
    movss LV(0), xmm0
    mov ecx, r12d
    mov edx, r13d
    lea r9, [oct_mountain]
    call gen_fbm2
    ; m = smoothstep of the mountain noise
    subss xmm0, [f_mount_th]
    mulss xmm0, [f_mount_k]
    maxss xmm0, [f_zero]
    minss xmm0, [f_one]
    movaps xmm1, xmm0
    addss xmm1, xmm1
    movss xmm2, [f_three]
    subss xmm2, xmm1
    mulss xmm2, xmm0
    mulss xmm2, xmm0                 ; xmm2 = m
    ; near = 1 - (x^2 + z^2) / 192^2, at least 0
    cvtsi2ss xmm0, r12d
    mulss xmm0, xmm0
    cvtsi2ss xmm1, r13d
    mulss xmm1, xmm1
    addss xmm0, xmm1
    mulss xmm0, [f_inv_spawn]
    movss xmm1, [f_one]
    subss xmm1, xmm0
    maxss xmm1, [f_zero]             ; xmm1 = near
    movaps xmm0, xmm1
    mulss xmm0, [f_spawn_flat]
    movss xmm3, [f_one]
    subss xmm3, xmm0
    mulss xmm2, xmm3                 ; flatter around the centre
    mulss xmm1, [f_spawn_lift]
    addss xmm1, LV(0)
    ; gentle coasts: heights near sea level are squeezed towards it
    subss xmm1, [f_coast_mid]
    movaps xmm0, xmm1
    andps xmm0, [f_abs_mask]
    movaps xmm3, xmm0
    addss xmm3, [f_coast_soft]
    divss xmm0, xmm3
    mulss xmm1, xmm0
    addss xmm1, [f_coast_mid]        ; xmm1 = base
    ; mountains are weaker out at sea
    movaps xmm0, xmm1
    subss xmm0, [f_land_from]
    mulss xmm0, [f_land_k]
    addss xmm0, [f_land_min]
    maxss xmm0, [f_land_min]
    minss xmm0, [f_one]
    mulss xmm2, xmm0
    movaps xmm0, xmm2
    mulss xmm0, [f_mount_amp]
    addss xmm0, [f_amp_min]
    movss LV(4), xmm0                ; amp
    mulss xmm2, [f_mount_lift]
    addss xmm1, xmm2
    movss LV(0), xmm1                ; base

.sample:
    mov eax, ebx
    shl eax, 3
    cvtsi2ss xmm0, eax
    subss xmm0, LV(0)                ; dy
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jae .above
    mulss xmm0, [f_below_k]
.above:
    movss LV(16), xmm0               ; pull towards the base
    ; far from the base the noise cannot change the sign: skip it
    andps xmm0, [f_abs_mask]
    movss xmm1, LV(4)
    mulss xmm1, [f_skip_k]
    addss xmm1, [f_skip_add]
    comiss xmm0, xmm1
    jbe .noise
    xorps xmm0, xmm0
    subss xmm0, LV(16)
    jmp .store
.noise:
    mov ecx, r12d
    mov edx, ebx
    shl edx, 3
    mov r8d, r13d
    lea r9, [oct_low]
    call gen_fbm3
    movss LV(8), xmm0
    mov ecx, r12d
    mov edx, ebx
    shl edx, 3
    mov r8d, r13d
    lea r9, [oct_high]
    call gen_fbm3
    movss LV(12), xmm0
    mov ecx, r12d
    mov edx, ebx
    shl edx, 3
    mov r8d, r13d
    lea r9, [oct_select]
    call gen_fbm3
    mulss xmm0, [f_select_k]
    addss xmm0, [f_half]
    maxss xmm0, [f_zero]
    minss xmm0, [f_one]
    movss xmm1, LV(12)
    subss xmm1, LV(8)
    mulss xmm0, xmm1
    addss xmm0, LV(8)                ; n
    mulss xmm0, LV(4)
    subss xmm0, LV(16)
.store:
    ; keep the bottom solid
    test ebx, ebx
    jnz .not0
    maxss xmm0, [f_floor0]
.not0:
    cmp ebx, 1
    jne .not1
    maxss xmm0, [f_floor8]
.not1:
    movss [r14 + rbx * 4], xmm0
    inc ebx
    cmp ebx, 17
    jae .done
    test r15d, r15d
    jnz .far
    jmp .sample
.done:
    PROC_END

; ================================================================ shape
; stone and water of chunk buffer rsi from the density grid of corner columns.
; rcx = grid (5 x 5 columns, [z][x][y])
fill_shape:
    PROC_BEGIN 96                    ; 0 .. 79 one interpolated column
    mov r15, rcx
    xor ebx, ebx                     ; column z << 4 | x
.column:
    mov eax, ebx
    and eax, 3
    cvtsi2ss xmm4, eax
    mulss xmm4, [f_quarter]
    shufps xmm4, xmm4, 0             ; fx
    mov eax, ebx
    shr eax, 4
    and eax, 3
    cvtsi2ss xmm5, eax
    mulss xmm5, [f_quarter]
    shufps xmm5, xmm5, 0             ; fz
    mov eax, ebx
    shr eax, 6                       ; gz
    imul eax, eax, PLANE_BYTES
    mov ecx, ebx
    shr ecx, 2
    and ecx, 3                       ; gx
    imul ecx, ecx, COL_BYTES
    add eax, ecx
    lea rdi, [r15 + rax]
    xor ecx, ecx
.blend:
    movups xmm0, [rdi + rcx]
    movups xmm1, [rdi + rcx + COL_BYTES]
    subps xmm1, xmm0
    mulps xmm1, xmm4
    addps xmm0, xmm1
    movups xmm2, [rdi + rcx + PLANE_BYTES]
    movups xmm3, [rdi + rcx + PLANE_BYTES + COL_BYTES]
    subps xmm3, xmm2
    mulps xmm3, xmm4
    addps xmm2, xmm3
    subps xmm2, xmm0
    mulps xmm2, xmm5
    addps xmm0, xmm2
    movups [rsp + ARGS_AREA + rcx], xmm0
    add ecx, 16
    cmp ecx, COL_BYTES
    jb .blend

    xor edi, edi                     ; y
    mov r8d, ebx                     ; buffer index
    xorps xmm3, xmm3
.segment:
    mov eax, edi
    shr eax, 3
    movss xmm0, [rsp + ARGS_AREA + rax * 4]
    movss xmm1, [rsp + ARGS_AREA + rax * 4 + 4]
    subss xmm1, xmm0
    mulss xmm1, [f_eighth]
.voxel:
    mov edx, B_STONE
    cmp edi, GEN_CUT
    jae .open
    comiss xmm0, xmm3
    ja .set
.open:
    xor edx, edx
    cmp edi, SEA_LEVEL
    ja .set
    mov edx, B_WATER
.set:
    mov [rsi + CB_BLOCKS + r8], dl
    addss xmm0, xmm1
    add r8d, 256
    inc edi
    test edi, 7
    jnz .voxel
    cmp edi, WORLD_H
    jb .segment
    inc ebx
    cmp ebx, 256
    jb .column
    PROC_END

; ================================================================ surface
; grass and dirt on every ledge under open air, sand and gravel at the shore
; and on the sea floor. rsi = buffer, ecx = x0, edx = z0
surface_layers:
    PROC_BEGIN 48                    ; 0 x0, 4 z0, 8 sand, 12 gravel,
    mov LV(0), ecx                   ; 16 jitter, 20 depth, 24 wx, 28 wz
    mov LV(4), edx
    xor ebx, ebx                     ; column z << 4 | x
.column:
    mov eax, ebx
    and eax, 15
    add eax, LV(0)
    mov LV(24), eax
    mov ecx, eax
    mov eax, ebx
    shr eax, 4
    add eax, LV(4)
    mov LV(28), eax
    mov edx, eax
    call gen_hash2
    shr eax, 8
    cvtsi2ss xmm0, eax
    mulss xmm0, [f_inv24]
    movss LV(16), xmm0               ; jitter in [0, 1)
    mov ecx, LV(24)
    mov edx, LV(28)
    lea r9, [oct_sand]
    call gen_fbm2
    movss xmm1, LV(16)
    mulss xmm1, [f_jitter]
    addss xmm0, xmm1
    movss LV(8), xmm0
    mov ecx, LV(24)
    mov edx, LV(28)
    lea r9, [oct_gravel]
    call gen_fbm2
    movss xmm1, LV(16)
    mulss xmm1, [f_jitter]
    addss xmm0, xmm1
    movss LV(12), xmm0
    mov ecx, LV(24)
    mov edx, LV(28)
    lea r9, [oct_depth]
    call gen_fbm2
    mulss xmm0, [f_depth_k]
    addss xmm0, [f_depth_k]
    addss xmm0, LV(16)
    cvttss2si eax, xmm0              ; soil thickness 2 .. 4, rarely 1 or 5
    mov ecx, 1
    cmp eax, ecx
    cmovl eax, ecx
    mov ecx, 5
    cmp eax, ecx
    cmovg eax, ecx
    mov LV(20), eax

    mov edi, WORLD_H - 1             ; y
    mov r12d, -1                     ; soil blocks left; -1 = air above
    xor r13d, r13d                   ; filler
.down:
    mov eax, edi
    shl eax, 8
    or eax, ebx
    movzx ecx, byte [rsi + CB_BLOCKS + rax]
    test ecx, ecx
    jnz .not_air
    mov r12d, -1
    jmp .next
.not_air:
    cmp ecx, B_STONE
    jne .next
    cmp r12d, -1
    jne .below
    ; the top block of a ledge
    mov r14d, B_GRASS                ; top
    mov r13d, B_DIRT                 ; filler
    cmp edi, SEA_LEVEL
    jae .grassy
    mov r14d, B_DIRT
.grassy:
    cmp edi, SEA_LEVEL - 5
    jb .sea_floor
    cmp edi, SEA_LEVEL + 1
    ja .put_top
    movss xmm0, LV(12)
    comiss xmm0, [f_gravel_th]
    jbe .no_gravel
    mov r14d, B_GRAVEL
    mov r13d, B_GRAVEL
.no_gravel:
    movss xmm0, LV(8)
    comiss xmm0, [f_sand_th]
    jbe .put_top
    mov r14d, B_SAND
    mov r13d, B_SAND
    jmp .put_top
.sea_floor:
    movss xmm0, LV(12)
    comiss xmm0, [f_floor_grav]
    jbe .floor_no_gravel
    mov r14d, B_GRAVEL
    mov r13d, B_GRAVEL
.floor_no_gravel:
    movss xmm0, LV(8)
    comiss xmm0, [f_floor_sand]
    jbe .put_top
    mov r14d, B_SAND
    mov r13d, B_SAND
.put_top:
    mov [rsi + CB_BLOCKS + rax], r14b
    mov r12d, LV(20)
    jmp .next
.below:
    test r12d, r12d
    jz .next
    dec r12d
    mov [rsi + CB_BLOCKS + rax], r13b
.next:
    dec edi
    jg .down
    inc ebx
    cmp ebx, 256
    jb .column
    PROC_END

; the bottom: bedrock with a little stone in the lowest layer, four ragged
; layers above it. rsi = buffer, ecx = x0, edx = z0
bedrock_floor:
    PROC_BEGIN 16
    mov LV(0), ecx
    mov LV(4), edx
    xor ebx, ebx                     ; y << 8 | z << 4 | x
.cell:
    mov ecx, ebx
    and ecx, 15
    add ecx, LV(0)
    mov edx, ebx
    shr edx, 4
    and edx, 15
    add edx, LV(4)
    mov eax, ebx
    shr eax, 8                       ; y
    imul r12d, eax, 1103515245
    add edx, r12d
    mov r12d, eax
    call gen_hash2
    mov ecx, 30
    xor edx, edx
    div ecx                          ; edx = 0 .. 29
    mov eax, 25                      ; of 30: layer 0
    test r12d, r12d
    jz .have
    mov eax, 5
    sub eax, r12d
    imul eax, eax, 6                 ; 4/5, 3/5, 2/5, 1/5
.have:
    cmp edx, eax
    jb .rock
    cmp byte [rsi + CB_BLOCKS + rbx], B_BEDROCK
    je .next
    mov byte [rsi + CB_BLOCKS + rbx], B_STONE
    jmp .next
.rock:
    mov byte [rsi + CB_BLOCKS + rbx], B_BEDROCK
.next:
    inc ebx
    cmp ebx, 5 * 256
    jb .cell
    PROC_END

; ================================================================ entry points
%define GRID_BYTES (5 * PLANE_BYTES)

; the land of chunk (edx = cx, r8d = cz) into buffer rcx: stone, water, soil,
; beaches and bedrock, without caves or ores
gen_terrain:
    PROC_BEGIN GRID_BYTES + 16       ; 0 grid, GRID_BYTES x0, +4 z0
    mov rsi, rcx
    shl edx, CHUNK_BITS
    shl r8d, CHUNK_BITS
    mov LV(GRID_BYTES), edx
    mov LV(GRID_BYTES + 4), r8d
    xor ebx, ebx                     ; gz * 5 + gx
.sample:
    mov eax, ebx
    xor edx, edx
    mov ecx, 5
    div ecx                          ; eax = gz, edx = gx
    lea ecx, [rdx * 4]
    add ecx, LV(GRID_BYTES)
    lea edx, [rax * 4]
    add edx, LV(GRID_BYTES + 4)
    imul eax, ebx, COL_BYTES
    lea r8, [rsp + ARGS_AREA + rax]
    call density_column
    inc ebx
    cmp ebx, 25
    jb .sample
    lea rcx, LV(0)
    call fill_shape
    mov ecx, LV(GRID_BYTES)
    mov edx, LV(GRID_BYTES + 4)
    call surface_layers
    mov ecx, LV(GRID_BYTES)
    mov edx, LV(GRID_BYTES + 4)
    call bedrock_floor
    PROC_END

; eax = y of the highest land (stone before soil and caves) of column
; (ecx = x, edx = z), absolute
gen_column_height:
    PROC_BEGIN 4 * COL_BYTES + 32    ; 0 four columns, then x, z
    mov LV(4 * COL_BYTES), ecx
    mov LV(4 * COL_BYTES + 4), edx
    xor ebx, ebx
.corner:
    mov ecx, LV(4 * COL_BYTES)
    and ecx, ~3
    mov eax, ebx
    and eax, 1
    lea ecx, [rcx + rax * 4]
    mov edx, LV(4 * COL_BYTES + 4)
    and edx, ~3
    mov eax, ebx
    shr eax, 1
    lea edx, [rdx + rax * 4]
    imul eax, ebx, COL_BYTES
    lea r8, [rsp + ARGS_AREA + rax]
    call density_column
    inc ebx
    cmp ebx, 4
    jb .corner
    mov eax, LV(4 * COL_BYTES)
    and eax, 3
    cvtsi2ss xmm4, eax
    mulss xmm4, [f_quarter]
    mov eax, LV(4 * COL_BYTES + 4)
    and eax, 3
    cvtsi2ss xmm5, eax
    mulss xmm5, [f_quarter]
    mov ebx, GEN_CUT - 1             ; y
.down:
    mov eax, ebx
    shr eax, 3
    lea rsi, [rsp + ARGS_AREA + rax * 4]
    mov eax, ebx
    and eax, 7
    cvtsi2ss xmm3, eax
    mulss xmm3, [f_eighth]
%macro AT_Y 2                            ; register, column offset
    movss %1, [rsi + %2 + 4]
    subss %1, [rsi + %2]
    mulss %1, xmm3
    addss %1, [rsi + %2]
%endmacro
    AT_Y xmm0, 0
    AT_Y xmm1, COL_BYTES
    subss xmm1, xmm0
    mulss xmm1, xmm4
    addss xmm0, xmm1
    AT_Y xmm1, 2 * COL_BYTES
    AT_Y xmm2, 3 * COL_BYTES
    subss xmm2, xmm1
    mulss xmm2, xmm4
    addss xmm1, xmm2
    subss xmm1, xmm0
    mulss xmm1, xmm5
    addss xmm0, xmm1
    comiss xmm0, [f_zero]
    ja .found
    dec ebx
    jg .down
.found:
    mov eax, ebx
    PROC_END

; generate chunk (edx = cx, r8d = cz) into buffer rcx (worker thread)
gen_chunk:
    PROC_BEGIN
    mov rsi, rcx
    mov r12d, edx
    mov r13d, r8d
    call gen_terrain
    mov rcx, rsi
    mov edx, r12d
    mov r8d, r13d
    call gen_caves
    mov rcx, rsi
    mov edx, r12d
    mov r8d, r13d
    call gen_ores
    PROC_END
