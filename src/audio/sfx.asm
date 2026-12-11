; Blockcraft ASM - procedural sound effects (S_* ids in items.inc).
; Owner: P07 SOUND.
;
; Every sound is our own: a recipe of up to a few layers (an oscillator or
; noise, a swept state-variable filter, envelope, vibrato, tremolo, grain
; crackle) rendered once at start into 16-bit mono at SFX_RATE.
;   sfx_init()                     renders everything (INIT hook)
;   sfx_get(ecx id, edx take)      rax = samples, edx = count (0 = none)
;   sfx_table                      SR_* record per id (volume, range, takes)
%include "common.inc"
%include "audio/sfx.inc"

global sfx_init, sfx_get, sfx_table

%define SYNTH_MAX   (SFX_RATE * 3)       ; longest sound, samples
%define SFX_POOL    (2 * 1024 * 1024)    ; samples of all sounds together
%define RELEASE_N   200                  ; every layer ends in a short ramp
%define FADE_N      220                  ; and so does the whole sound

; waveforms and filters (floats, they live in the layer records)
%define W_SINE    0.0
%define W_NOISE   1.0
%define W_SAW     2.0
%define W_SQUARE  3.0
%define W_PULSE   4.0                    ; narrow pulse: a voice-like buzz
%define F_NONE    0.0
%define F_LOW     1.0
%define F_BAND    2.0
%define F_HIGH    3.0

; type, filter, start, dur, amp, f0, fm, f1, attack, pow, c0, c1, q
;   [, vib_hz, vib_depth, am_hz, am_depth, grain_hz, grain_depth]
%macro LAYER 13-19 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    dd %1, %2, %3, %4, %5, %6, %7, %8, %9, %10, %11, %12, %13
    dd %14, %15, %16, %17, %18, %19, 0.0
%endmacro

; filtered noise: filter, start, dur, amp, attack, pow, c0, c1, q [, ghz, gd]
%macro NOISE 9-11 0.0, 0.0
    LAYER W_NOISE, %1, %2, %3, %4, 0.0, 0.0, 0.0, %5, %6, %7, %8, %9, 0.0, 0.0, 0.0, 0.0, %10, %11
%endmacro

; a sine with a pitch sweep: start, dur, amp, f0, f1, attack, pow
; (a middle pitch of 0 means halfway between f0 and f1)
%macro TONE 7
    LAYER W_SINE, F_NONE, %1, %2, %3, %4, 0.0, %5, %6, %7, 0.0, 0.0, 1.0
%endmacro

; one formant of an animal voice (a buzz through a band-pass): start, dur,
; amp, f0, fm, f1, attack, pow, formant, q, vib_hz, vib_d, am_hz, am_d
%macro VOICE 14
    LAYER W_PULSE, F_BAND, %1, %2, %3, %4, %5, %6, %7, %8, %9, %9, %10, %11, %12, %13, %14
%endmacro

; ================================================================ recipes
section .data
align 16

; ---- stone: a hard click, gritty mid noise and a small thud
r_dig_stone:
    NOISE F_BAND, 0.0, 0.22, 1.0, 0.002, 3.0, 2600.0, 1300.0, 1.1, 90.0, 0.6
    NOISE F_BAND, 0.0, 0.05, 0.45, 0.001, 2.0, 3800.0, 3400.0, 1.0
    TONE 0.0, 0.09, 0.20, 190.0, 80.0, 0.002, 2.0
r_dig_stone_end:
r_step_stone:
    NOISE F_BAND, 0.0, 0.11, 1.0, 0.002, 3.0, 2100.0, 1400.0, 1.2, 110.0, 0.5
    TONE 0.0, 0.05, 0.12, 150.0, 90.0, 0.002, 2.0
r_step_stone_end:

; ---- wood: a hollow knock
r_dig_wood:
    NOISE F_BAND, 0.0, 0.20, 2.2, 0.001, 3.0, 520.0, 470.0, 7.0
    NOISE F_BAND, 0.0, 0.08, 1.4, 0.001, 2.0, 1500.0, 1300.0, 4.0
    TONE 0.0, 0.14, 0.28, 215.0, 170.0, 0.002, 3.0
r_dig_wood_end:
r_step_wood:
    NOISE F_BAND, 0.0, 0.11, 2.0, 0.002, 3.0, 440.0, 400.0, 6.0
    TONE 0.0, 0.08, 0.25, 170.0, 140.0, 0.002, 3.0
r_step_wood_end:

; ---- gravel: many little stones
r_dig_gravel:
    NOISE F_BAND, 0.0, 0.30, 1.0, 0.004, 2.0, 1300.0, 650.0, 0.8, 75.0, 0.95
    NOISE F_LOW, 0.0, 0.22, 0.55, 0.003, 2.0, 600.0, 350.0, 0.7, 55.0, 0.7
r_dig_gravel_end:
r_step_gravel:
    NOISE F_BAND, 0.0, 0.16, 1.0, 0.006, 2.0, 1200.0, 800.0, 0.8, 140.0, 0.85
    NOISE F_LOW, 0.0, 0.10, 0.40, 0.004, 2.0, 500.0, 350.0, 0.7
r_step_gravel_end:

; ---- grass: a soft rustle
r_dig_grass:
    NOISE F_BAND, 0.0, 0.26, 1.0, 0.025, 2.0, 3300.0, 2200.0, 0.8, 130.0, 0.65
    NOISE F_LOW, 0.0, 0.13, 0.35, 0.004, 2.0, 800.0, 500.0, 0.7
r_dig_grass_end:
r_step_grass:
    NOISE F_BAND, 0.0, 0.15, 1.0, 0.020, 2.0, 2900.0, 2100.0, 0.8, 150.0, 0.6
    NOISE F_LOW, 0.0, 0.08, 0.30, 0.004, 2.0, 700.0, 450.0, 0.7
r_step_grass_end:

; ---- cloth: muffled
r_dig_cloth:
    NOISE F_LOW, 0.0, 0.19, 1.0, 0.010, 3.0, 750.0, 300.0, 0.7
    TONE 0.0, 0.10, 0.25, 115.0, 70.0, 0.006, 2.0
r_dig_cloth_end:
r_step_cloth:
    NOISE F_LOW, 0.0, 0.12, 1.0, 0.010, 3.0, 620.0, 300.0, 0.7
r_step_cloth_end:

; ---- sand: a dry hiss
r_dig_sand:
    NOISE F_BAND, 0.0, 0.26, 1.0, 0.018, 2.0, 5200.0, 3400.0, 0.7, 320.0, 0.55
    NOISE F_LOW, 0.0, 0.18, 0.28, 0.010, 2.0, 1500.0, 900.0, 0.7
r_dig_sand_end:
r_step_sand:
    NOISE F_BAND, 0.0, 0.15, 1.0, 0.014, 2.0, 4700.0, 3200.0, 0.7, 360.0, 0.55
    NOISE F_LOW, 0.0, 0.09, 0.22, 0.008, 2.0, 1300.0, 900.0, 0.7
r_step_sand_end:

; ---- glass hit / footstep on glass: a clink (breaking is S_GLASS_BREAK)
r_dig_glass:
    TONE 0.0, 0.14, 0.45, 2350.0, 2330.0, 0.001, 3.0
    TONE 0.0, 0.09, 0.30, 3920.0, 3900.0, 0.001, 3.0
    NOISE F_HIGH, 0.0, 0.04, 0.60, 0.001, 2.0, 5000.0, 5000.0, 0.7
    NOISE F_BAND, 0.0, 0.10, 0.60, 0.001, 3.0, 2000.0, 1600.0, 1.5
r_dig_glass_end:
r_step_glass:
    NOISE F_BAND, 0.0, 0.09, 1.0, 0.002, 3.0, 3600.0, 3000.0, 2.0
    TONE 0.0, 0.06, 0.22, 2100.0, 2080.0, 0.001, 3.0
r_step_glass_end:

; ---- glass shatter: a burst and several ringing shards
r_glass_break:
    NOISE F_HIGH, 0.0, 0.50, 1.0, 0.001, 3.0, 3500.0, 4500.0, 0.8, 65.0, 0.85
    NOISE F_BAND, 0.0, 0.07, 0.80, 0.001, 2.0, 2500.0, 1800.0, 1.0
    TONE 0.000, 0.26, 0.20, 2637.0, 2620.0, 0.001, 3.0
    TONE 0.025, 0.34, 0.18, 3520.0, 3500.0, 0.001, 3.0
    TONE 0.070, 0.22, 0.17, 4699.0, 4670.0, 0.001, 3.0
    TONE 0.130, 0.18, 0.13, 6100.0, 6060.0, 0.001, 3.0
    TONE 0.200, 0.24, 0.11, 3136.0, 3120.0, 0.001, 3.0
r_glass_break_end:

; ---- item pickup: a small rising pop
r_pop:
    LAYER W_SINE, F_NONE, 0.0, 0.10, 1.0, 380.0, 720.0, 1350.0, 0.006, 2.0, 0.0, 0.0, 1.0
r_pop_end:

; ---- splash into water, and a swimming stroke
r_splash:
    NOISE F_LOW, 0.0, 0.75, 1.0, 0.012, 2.0, 4200.0, 500.0, 0.8
    NOISE F_BAND, 0.02, 0.60, 0.70, 0.020, 2.0, 1500.0, 900.0, 1.0, 40.0, 0.85
    TONE 0.20, 0.09, 0.22, 320.0, 700.0, 0.010, 1.0
    TONE 0.31, 0.07, 0.18, 420.0, 900.0, 0.008, 1.0
    TONE 0.45, 0.08, 0.12, 280.0, 640.0, 0.008, 1.0
r_splash_end:
r_swim:
    NOISE F_LOW, 0.0, 0.45, 1.0, 0.100, 2.0, 1500.0, 500.0, 1.2, 22.0, 0.45
    TONE 0.14, 0.07, 0.12, 300.0, 620.0, 0.010, 1.0
r_swim_end:

; ---- bow: string twang and the whoosh of the arrow
r_bow:
    LAYER W_SAW, F_LOW, 0.0, 0.22, 0.80, 235.0, 195.0, 175.0, 0.002, 3.0, 2200.0, 600.0, 1.2, 38.0, 0.02
    NOISE F_BAND, 0.0, 0.16, 0.65, 0.025, 2.0, 1200.0, 3600.0, 1.6
r_bow_end:
r_arrow_hit:
    TONE 0.0, 0.09, 1.0, 310.0, 110.0, 0.001, 3.0
    NOISE F_LOW, 0.0, 0.045, 0.70, 0.001, 2.0, 2600.0, 1200.0, 0.8
    LAYER W_SINE, F_NONE, 0.01, 0.24, 0.20, 540.0, 530.0, 520.0, 0.004, 2.0, 0.0, 0.0, 1.0, 0.0, 0.0, 34.0, 0.9
r_arrow_hit_end:

; ---- burning fuse: a steady hiss with sparks
r_fuse:
    NOISE F_BAND, 0.0, 1.50, 1.00, 0.030, 0.0, 3600.0, 4800.0, 0.8, 210.0, 0.45
    NOISE F_BAND, 0.0, 1.50, 0.50, 0.050, 0.0, 6000.0, 6800.0, 2.0, 55.0, 0.80
r_fuse_end:

; ---- explosion: crack, deep boom, rumbling debris
r_explode:
    NOISE F_LOW, 0.0, 1.90, 1.0, 0.004, 3.0, 950.0, 70.0, 0.8
    TONE 0.0, 1.10, 0.85, 88.0, 28.0, 0.004, 2.0
    NOISE F_BAND, 0.05, 1.70, 0.65, 0.030, 2.0, 340.0, 140.0, 0.7, 24.0, 0.75
    NOISE F_HIGH, 0.0, 0.11, 0.30, 0.001, 3.0, 1500.0, 900.0, 0.7
r_explode_end:

; ---- fire: sparse crackles over a low breath
r_fire:
    NOISE F_BAND, 0.0, 1.00, 1.0, 0.060, 1.0, 1900.0, 2400.0, 0.8, 38.0, 1.0
    NOISE F_HIGH, 0.0, 1.00, 0.25, 0.060, 1.0, 4500.0, 4500.0, 0.8, 90.0, 1.0
    NOISE F_LOW, 0.0, 1.00, 0.45, 0.220, 1.0, 420.0, 520.0, 0.7, 9.0, 0.5
r_fire_end:

; ---- player hurt: a short "oof"
r_hurt:
    VOICE 0.0, 0.24, 1.0, 215.0, 180.0, 125.0, 0.008, 2.0, 640.0, 3.5, 0.0, 0.0, 0.0, 0.0
    VOICE 0.0, 0.24, 0.60, 215.0, 180.0, 125.0, 0.008, 2.0, 1080.0, 5.0, 0.0, 0.0, 0.0, 0.0
    NOISE F_LOW, 0.0, 0.07, 0.35, 0.001, 2.0, 700.0, 300.0, 0.7
r_hurt_end:

; ---- pig: two rasping grunts; a squeal when hit
r_pig_idle:
    VOICE 0.00, 0.17, 1.0, 105.0, 165.0, 95.0, 0.012, 1.0, 430.0, 5.0, 0.0, 0.0, 46.0, 0.75
    VOICE 0.00, 0.17, 0.60, 105.0, 165.0, 95.0, 0.012, 1.0, 1050.0, 6.0, 0.0, 0.0, 46.0, 0.75
    VOICE 0.22, 0.24, 0.90, 120.0, 190.0, 90.0, 0.015, 1.0, 470.0, 5.0, 0.0, 0.0, 41.0, 0.75
    VOICE 0.22, 0.24, 0.55, 120.0, 190.0, 90.0, 0.015, 1.0, 1150.0, 6.0, 0.0, 0.0, 41.0, 0.75
    NOISE F_BAND, 0.22, 0.20, 0.30, 0.020, 2.0, 900.0, 700.0, 2.0, 41.0, 0.8
r_pig_idle_end:
r_pig_hurt:
    VOICE 0.0, 0.40, 1.0, 480.0, 920.0, 560.0, 0.012, 1.0, 1350.0, 3.5, 17.0, 0.07, 55.0, 0.35
    VOICE 0.0, 0.40, 0.65, 480.0, 920.0, 560.0, 0.012, 1.0, 2650.0, 5.0, 17.0, 0.07, 55.0, 0.35
    VOICE 0.0, 0.40, 0.35, 480.0, 920.0, 560.0, 0.012, 1.0, 620.0, 4.0, 17.0, 0.07, 0.0, 0.0
r_pig_hurt_end:

; ---- sheep: a wavering "baa"; a short high bleat when hit
r_sheep_idle:
    VOICE 0.0, 0.75, 1.0, 325.0, 365.0, 295.0, 0.060, 1.0, 780.0, 5.0, 8.5, 0.045, 8.5, 0.55
    VOICE 0.0, 0.75, 0.70, 325.0, 365.0, 295.0, 0.060, 1.0, 1450.0, 6.0, 8.5, 0.045, 8.5, 0.55
    VOICE 0.0, 0.75, 0.30, 325.0, 365.0, 295.0, 0.060, 1.0, 2550.0, 7.0, 8.5, 0.045, 8.5, 0.55
r_sheep_idle_end:
r_sheep_hurt:
    VOICE 0.0, 0.42, 1.0, 430.0, 540.0, 370.0, 0.015, 1.0, 950.0, 4.0, 14.0, 0.07, 14.0, 0.60
    VOICE 0.0, 0.42, 0.75, 430.0, 540.0, 370.0, 0.015, 1.0, 1750.0, 5.0, 14.0, 0.07, 14.0, 0.60
    VOICE 0.0, 0.42, 0.35, 430.0, 540.0, 370.0, 0.015, 1.0, 2900.0, 6.0, 14.0, 0.07, 14.0, 0.60
r_sheep_hurt_end:

; ---- zombie: a slow groan; the common grunt of a struck monster
r_zombie_idle:
    VOICE 0.0, 1.05, 1.0, 82.0, 112.0, 68.0, 0.160, 1.0, 390.0, 4.5, 4.2, 0.08, 23.0, 0.30
    VOICE 0.0, 1.05, 0.65, 82.0, 112.0, 68.0, 0.160, 1.0, 760.0, 5.5, 4.2, 0.08, 23.0, 0.30
    NOISE F_BAND, 0.0, 1.05, 0.16, 0.200, 1.0, 900.0, 650.0, 1.5, 18.0, 0.5
r_zombie_idle_end:
r_mob_hurt:
    VOICE 0.0, 0.26, 1.0, 175.0, 140.0, 85.0, 0.006, 2.0, 580.0, 3.0, 0.0, 0.0, 60.0, 0.5
    VOICE 0.0, 0.26, 0.55, 175.0, 140.0, 85.0, 0.006, 2.0, 1250.0, 5.0, 0.0, 0.0, 60.0, 0.5
    NOISE F_BAND, 0.0, 0.20, 0.45, 0.004, 2.0, 1700.0, 900.0, 1.2
r_mob_hurt_end:

; ---- door: a creak and the clunk of the latch
r_door:
    LAYER W_PULSE, F_BAND, 0.0, 0.17, 2.40, 62.0, 96.0, 118.0, 0.030, 1.0, 800.0, 1150.0, 7.0
    TONE 0.15, 0.11, 0.80, 165.0, 85.0, 0.001, 3.0
    NOISE F_LOW, 0.15, 0.08, 1.0, 0.001, 3.0, 1300.0, 500.0, 0.9
r_door_end:

; ---- menu button
r_click:
    TONE 0.0, 0.040, 1.0, 1150.0, 950.0, 0.001, 2.0
    NOISE F_HIGH, 0.0, 0.010, 0.35, 0.0005, 1.0, 2500.0, 2500.0, 0.7
r_click_end:

; ---- lava bubble
r_lava_pop:
    TONE 0.0, 0.13, 1.0, 85.0, 280.0, 0.012, 1.0
    NOISE F_LOW, 0.11, 0.06, 0.55, 0.001, 2.0, 900.0, 400.0, 0.9
r_lava_pop_end:

; ---- water meeting lava
r_fizz:
    NOISE F_BAND, 0.0, 0.65, 1.0, 0.006, 2.0, 3000.0, 5600.0, 0.7, 160.0, 0.55
    NOISE F_BAND, 0.0, 0.40, 0.45, 0.004, 2.0, 2200.0, 1200.0, 1.0, 70.0, 0.7
r_fizz_end:

; ---- flint and steel
r_flint:
    NOISE F_BAND, 0.0, 0.050, 1.0, 0.001, 2.0, 5200.0, 4300.0, 3.0
    TONE 0.0, 0.085, 0.20, 3350.0, 3300.0, 0.001, 3.0
    NOISE F_BAND, 0.045, 0.100, 0.85, 0.003, 2.0, 3900.0, 5600.0, 2.0, 340.0, 0.8
r_flint_end:

; ---- eating: three crunching bites
r_eat:
    NOISE F_BAND, 0.00, 0.11, 1.0, 0.008, 2.0, 1500.0, 900.0, 1.1, 130.0, 0.85
    NOISE F_BAND, 0.17, 0.11, 0.80, 0.008, 2.0, 1250.0, 800.0, 1.1, 120.0, 0.85
    NOISE F_BAND, 0.34, 0.13, 0.90, 0.008, 2.0, 1400.0, 850.0, 1.1, 140.0, 0.85
    NOISE F_LOW, 0.00, 0.45, 0.18, 0.020, 0.0, 380.0, 380.0, 0.7, 12.0, 0.8
r_eat_end:

; ================================================================ table
; layers, takes, volume, range (blocks), pitch jitter
%macro SND 5
    dq %1
    dd (%{1}_end - %1) / LAYER_SIZE, %2
    dd %3, %4, %5, 0
%endmacro
%macro NOSND 0
    dq 0
    dd 0, 0, 0, 0, 0, 0
%endmacro

align 16
sfx_table:
    ;   0..7: S_DIG + MAT_*
    SND r_dig_stone,  3, 0.80, 16.0, 0.12
    SND r_dig_wood,   3, 0.80, 16.0, 0.12
    SND r_dig_gravel, 3, 0.75, 16.0, 0.12
    SND r_dig_grass,  3, 0.70, 16.0, 0.12
    SND r_dig_cloth,  3, 0.70, 16.0, 0.12
    SND r_dig_sand,   3, 0.65, 16.0, 0.12
    SND r_dig_glass,  3, 0.60, 16.0, 0.10
    NOSND                                ; MAT_NONE is silent
    ;   8..15: S_STEP + MAT_*
    SND r_step_stone,  3, 0.28, 16.0, 0.12
    SND r_step_wood,   3, 0.30, 16.0, 0.12
    SND r_step_gravel, 3, 0.26, 16.0, 0.12
    SND r_step_grass,  3, 0.25, 16.0, 0.12
    SND r_step_cloth,  3, 0.30, 16.0, 0.12
    SND r_step_sand,   3, 0.22, 16.0, 0.12
    SND r_step_glass,  3, 0.22, 16.0, 0.10
    NOSND
    ;   16..
    SND r_glass_break, 2, 0.80, 16.0, 0.08
    SND r_pop,         1, 0.30, 16.0, 0.30
    SND r_splash,      2, 0.60, 16.0, 0.10
    SND r_swim,        3, 0.28, 16.0, 0.12
    SND r_bow,         1, 0.60, 16.0, 0.12
    SND r_arrow_hit,   2, 0.60, 16.0, 0.10
    SND r_fuse,        1, 0.70, 16.0, 0.03
    SND r_explode,     2, 1.00, 64.0, 0.10
    SND r_fire,        3, 0.60, 16.0, 0.12
    SND r_hurt,        1, 0.75, 16.0, 0.10
    SND r_pig_idle,    1, 0.55, 16.0, 0.12
    SND r_pig_hurt,    1, 0.70, 16.0, 0.10
    SND r_sheep_idle,  1, 0.55, 16.0, 0.10
    SND r_sheep_hurt,  1, 0.70, 16.0, 0.10
    SND r_zombie_idle, 1, 0.65, 16.0, 0.12
    SND r_mob_hurt,    1, 0.70, 16.0, 0.15
    SND r_door,        1, 0.65, 16.0, 0.08
    SND r_click,       1, 0.45, 16.0, 0.0
    SND r_lava_pop,    2, 0.45, 16.0, 0.25
    SND r_fizz,        1, 0.55, 16.0, 0.12
    SND r_flint,       1, 0.65, 16.0, 0.08
    SND r_eat,         1, 0.55, 16.0, 0.10
%rep NUM_SOUNDS - S_EAT - 1
    NOSND
%endrep

; ================================================================ renderer
section .rdata align=16
f_rate:       dd 44100.0
f_pi_rate:    dd 0.000071237925          ; pi / SFX_RATE
f_ctl:        dd 0.00072562359           ; 32 / SFX_RATE
f_one:        dd 1.0
f_two:        dd 2.0
f_four:       dd 4.0
f_half:       dd 0.5
f_p225:       dd 0.225
f_neg_pulse:  dd -0.17647059             ; zero mean for a 0.15 duty pulse
f_duty:       dd 0.15
f_neg_one:    dd -1.0
f_inv31:      dd 4.6566129e-10
f_inv24:      dd 5.9604645e-8
f_fc_min:     dd 20.0
f_fc_max:     dd 18000.0
f_peak:       dd 26000.0                 ; SFX_PEAK
f_silent:     dd 1.0e-9
f_dc:         dd 0.995
f_fade_n:     dd 220.0                   ; FADE_N
f_absmask:    dd 0x7FFFFFFF
f_scales:     dd 1.0, 0.92, 1.09         ; pitch of the takes

section .bss
alignb 16
synth_buf:    resd SYNTH_MAX
pool:         resw SFX_POOL
alignb 8
sample_ptr:   resq NUM_SOUNDS * SFX_VARIANTS
sample_len:   resd NUM_SOUNDS * SFX_VARIANTS
pool_used:    resd 1
built:        resd 1
; state of the layer being rendered
syn_scale:    resd 1
syn_fm:       resd 1                     ; middle pitch
syn_noise:    resd 1
syn_grain:    resd 1
syn_gain:     resd 1                     ; current grain gain
syn_period:   resd 1
syn_phase:    resd 1
syn_vphase:   resd 1
syn_aphase:   resd 1
syn_inc:      resd 1
syn_ainc:     resd 1
syn_atk:      resd 1                     ; attack, samples (float)
syn_nf:       resd 1                     ; length, samples (float)
syn_ic1:      resd 1
syn_ic2:      resd 1
syn_k:        resd 1
syn_a1:       resd 1
syn_a2:       resd 1
syn_a3:       resd 1
syn_pow:      resd 1

section .text

; eax = next xorshift32 of the state at %1. clobbers ecx
%macro XORSHIFT 1
    mov eax, [%1]
    mov ecx, eax
    shl ecx, 13
    xor eax, ecx
    mov ecx, eax
    shr ecx, 17
    xor eax, ecx
    mov ecx, eax
    shl ecx, 5
    xor eax, ecx
    mov [%1], eax
%endmacro

; xmm0 = about sin(2 pi (p - 0.5)) for p = xmm0 in [0, 1]. clobbers xmm1 xmm2
fast_sine:
    addss xmm0, xmm0
    subss xmm0, [f_one]                  ; x in [-1, 1]
    movd xmm2, [f_absmask]
    movaps xmm1, xmm0
    andps xmm1, xmm2
    movss xmm2, [f_one]
    subss xmm2, xmm1
    mulss xmm0, xmm2
    mulss xmm0, [f_four]                 ; parabola y
    movd xmm2, [f_absmask]
    movaps xmm1, xmm0
    andps xmm1, xmm2
    mulss xmm1, xmm0
    subss xmm1, xmm0
    mulss xmm1, [f_p225]
    addss xmm0, xmm1                     ; y + 0.225 (y|y| - y)
    ret

; advance the phase at [%1] by xmm0, keep it in [0, 1); xmm0 = new phase
%macro PHASE_ADD 1
    addss xmm0, [%1]
    comiss xmm0, [f_one]
    jb %%keep
    subss xmm0, [f_one]
%%keep:
    movss [%1], xmm0
%endmacro

; ecx = first sample, edx = samples of the layer at rbx
layer_span:
    movss xmm0, [rbx + L_START]
    mulss xmm0, [f_rate]
    cvttss2si ecx, xmm0
    movss xmm0, [rbx + L_DUR]
    mulss xmm0, [f_rate]
    cvttss2si edx, xmm0
    ret

; add one layer to synth_buf: rcx = layer, edx = noise seed, r8d = grain seed
render_layer:
    PROC_BEGIN
    mov rbx, rcx
    mov [syn_noise], edx
    mov [syn_grain], r8d
    call layer_span
    test edx, edx
    jle .done
    mov eax, ecx
    add eax, edx
    cmp eax, SYNTH_MAX
    ja .done
    mov r13d, edx                        ; n
    lea rsi, [synth_buf]
    lea rsi, [rsi + rcx * 4]
    cvtsi2ss xmm0, r13d
    movss [syn_nf], xmm0
    movss xmm0, [rbx + L_ATK]
    mulss xmm0, [f_rate]
    maxss xmm0, [f_four]
    movss [syn_atk], xmm0
    cvttss2si edi, [rbx + L_TYPE]
    cvttss2si ebp, [rbx + L_FILT]
    cvttss2si eax, [rbx + L_POW]
    mov [syn_pow], eax
    ; grain period in samples (the whole layer when there are no grains)
    mov eax, r13d
    movss xmm1, [rbx + L_GHZ]
    comiss xmm1, [f_one]
    jb .period_set
    movss xmm0, [f_rate]
    divss xmm0, xmm1
    cvttss2si eax, xmm0
.period_set:
    mov [syn_period], eax
    movss xmm0, [rbx + L_AHZ]
    divss xmm0, [f_rate]
    movss [syn_ainc], xmm0
    movss xmm0, [rbx + L_FM]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    ja .middle_set
    movss xmm0, [rbx + L_F0]
    addss xmm0, [rbx + L_F1]
    mulss xmm0, [f_half]
.middle_set:
    movss [syn_fm], xmm0
    xor eax, eax
    mov [syn_phase], eax
    mov [syn_vphase], eax
    mov [syn_aphase], eax
    mov [syn_ic1], eax
    mov [syn_ic2], eax
    xor r12d, r12d                       ; i
    xor r14d, r14d                       ; grain countdown
.sample:
    test r12d, 31
    jnz .have_control
    ; ---- pitch: f0 -> fm -> f1, with vibrato
    cvtsi2ss xmm0, r12d
    divss xmm0, [syn_nf]
    addss xmm0, xmm0                     ; 2u
    comiss xmm0, [f_one]
    jae .second_half
    movss xmm1, [syn_fm]
    subss xmm1, [rbx + L_F0]
    mulss xmm1, xmm0
    addss xmm1, [rbx + L_F0]
    jmp .pitch
.second_half:
    subss xmm0, [f_one]
    movss xmm1, [rbx + L_F1]
    subss xmm1, [syn_fm]
    mulss xmm1, xmm0
    addss xmm1, [syn_fm]
.pitch:
    mulss xmm1, [syn_scale]
    movss [syn_inc], xmm1
    movss xmm0, [rbx + L_VHZ]
    mulss xmm0, [f_ctl]
    PHASE_ADD syn_vphase
    call fast_sine
    mulss xmm0, [rbx + L_VD]
    addss xmm0, [f_one]
    mulss xmm0, [syn_inc]
    divss xmm0, [f_rate]
    movss [syn_inc], xmm0
    ; ---- filter coefficients (zero-delay state variable filter)
    test ebp, ebp
    jz .have_control
    cvtsi2ss xmm0, r12d
    divss xmm0, [syn_nf]
    movss xmm1, [rbx + L_C1]
    subss xmm1, [rbx + L_C0]
    mulss xmm0, xmm1
    addss xmm0, [rbx + L_C0]
    mulss xmm0, [syn_scale]
    maxss xmm0, [f_fc_min]
    minss xmm0, [f_fc_max]
    mulss xmm0, [f_pi_rate]
    call math_sincos
    divss xmm0, xmm1                     ; g = tan
    movss xmm1, [f_one]
    divss xmm1, [rbx + L_Q]
    movss [syn_k], xmm1
    addss xmm1, xmm0                     ; g + k
    mulss xmm1, xmm0
    addss xmm1, [f_one]
    movss xmm2, [f_one]
    divss xmm2, xmm1
    movss [syn_a1], xmm2
    mulss xmm2, xmm0
    movss [syn_a2], xmm2
    mulss xmm2, xmm0
    movss [syn_a3], xmm2
.have_control:
    ; ---- grain gain: 1 - depth + depth * r^4, new every period
    test r14d, r14d
    jnz .grain_ok
    mov r14d, [syn_period]
    XORSHIFT syn_grain
    shr eax, 8
    cvtsi2ss xmm0, eax
    mulss xmm0, [f_inv24]
    mulss xmm0, xmm0
    mulss xmm0, xmm0
    subss xmm0, [f_one]
    mulss xmm0, [rbx + L_GD]
    addss xmm0, [f_one]
    movss [syn_gain], xmm0
.grain_ok:
    dec r14d
    ; ---- source -> xmm3
    cmp edi, 1
    jne .not_noise
    XORSHIFT syn_noise
    cvtsi2ss xmm3, eax
    mulss xmm3, [f_inv31]
    jmp .source_done
.not_noise:
    movss xmm0, [syn_inc]
    PHASE_ADD syn_phase
    test edi, edi
    jnz .not_sine
    call fast_sine
    movaps xmm3, xmm0
    jmp .source_done
.not_sine:
    cmp edi, 2
    jne .not_saw
    movaps xmm3, xmm0
    addss xmm3, xmm3
    subss xmm3, [f_one]
    jmp .source_done
.not_saw:
    cmp edi, 3
    jne .pulse
    movss xmm3, [f_one]
    comiss xmm0, [f_half]
    jb .source_done
    movss xmm3, [f_neg_one]
    jmp .source_done
.pulse:
    movss xmm3, [f_one]
    comiss xmm0, [f_duty]
    jb .source_done
    movss xmm3, [f_neg_pulse]
.source_done:
    ; ---- filter
    test ebp, ebp
    jz .filtered
    movaps xmm0, xmm3
    subss xmm0, [syn_ic2]                ; v3
    movss xmm1, [syn_a1]
    mulss xmm1, [syn_ic1]
    movss xmm2, [syn_a2]
    mulss xmm2, xmm0
    addss xmm1, xmm2                     ; v1
    movss xmm2, [syn_a2]
    mulss xmm2, [syn_ic1]
    mulss xmm0, [syn_a3]
    addss xmm2, xmm0
    addss xmm2, [syn_ic2]                ; v2
    movaps xmm0, xmm1
    addss xmm0, xmm0
    subss xmm0, [syn_ic1]
    movss [syn_ic1], xmm0
    movaps xmm0, xmm2
    addss xmm0, xmm0
    subss xmm0, [syn_ic2]
    movss [syn_ic2], xmm0
    cmp ebp, 1
    jne .not_low
    movaps xmm3, xmm2
    jmp .filtered
.not_low:
    mulss xmm1, [syn_k]                  ; unity gain band
    cmp ebp, 2
    jne .high
    movaps xmm3, xmm1
    jmp .filtered
.high:
    subss xmm3, xmm1
    subss xmm3, xmm2
.filtered:
    ; ---- envelope: attack * (1 - t)^pow * release
    cvtsi2ss xmm0, r12d
    addss xmm0, [f_one]
    divss xmm0, [syn_atk]
    minss xmm0, [f_one]
    mov eax, r13d
    sub eax, r12d                        ; samples left
    cvtsi2ss xmm1, eax
    divss xmm1, [syn_nf]
    mov ecx, [syn_pow]
.power:
    test ecx, ecx
    jz .powered
    mulss xmm0, xmm1
    dec ecx
    jmp .power
.powered:
    cmp eax, RELEASE_N
    jge .released
    mov ecx, RELEASE_N
    cvtsi2ss xmm1, ecx
    dec eax
    cvtsi2ss xmm2, eax
    divss xmm2, xmm1
    mulss xmm0, xmm2
.released:
    mulss xmm3, xmm0
    mulss xmm3, [syn_gain]
    mulss xmm3, [rbx + L_AMP]
    ; ---- tremolo
    movss xmm0, [syn_ainc]
    PHASE_ADD syn_aphase
    call fast_sine
    mulss xmm0, [f_half]
    addss xmm0, [f_half]
    mulss xmm0, [rbx + L_AD]
    movss xmm1, [f_one]
    subss xmm1, xmm0
    mulss xmm3, xmm1
    addss xmm3, [rsi + r12 * 4]
    movss [rsi + r12 * 4], xmm3
    inc r12d
    cmp r12d, r13d
    jb .sample
.done:
    PROC_END

; render take edx of sound ecx into the pool
render_sound:
    PROC_BEGIN 16
    mov r12d, ecx                        ; id
    mov r13d, edx                        ; take
    mov eax, ecx
    shl eax, 5
    lea r14, [sfx_table]
    add r14, rax
    lea rax, [f_scales]
    mov eax, [rax + r13 * 4]
    mov [syn_scale], eax
    ; total length = end of the last layer
    mov rbx, [r14 + SR_LAYERS]
    mov esi, [r14 + SR_COUNT]
    xor r15d, r15d
.measure:
    call layer_span
    add ecx, edx
    cmp ecx, r15d
    cmovg r15d, ecx
    add rbx, LAYER_SIZE
    dec esi
    jnz .measure
    cmp r15d, SYNTH_MAX
    jg .done
    mov eax, [pool_used]
    add eax, r15d
    cmp eax, SFX_POOL
    ja .done
    lea rdi, [synth_buf]
    mov ecx, r15d
    xor eax, eax
    rep stosd
    mov rbx, [r14 + SR_LAYERS]
    xor esi, esi                         ; layer number
.layer:
    imul eax, r12d, 0x01000193
    imul ecx, r13d, 0x9E3779B1
    xor eax, ecx
    mov r8d, eax
    or r8d, 1                            ; grain seed: same for all layers
    imul ecx, esi, 0x85EBCA6B
    xor eax, ecx
    xor eax, 0x2545F491
    or eax, 1
    mov edx, eax
    mov rcx, rbx
    call render_layer
    add rbx, LAYER_SIZE
    inc esi
    cmp esi, [r14 + SR_COUNT]
    jb .layer
    ; ---- take out drift below hearing (one-pole high-pass, about 35 Hz),
    ; then fade the last 5 ms to nothing
    lea rsi, [synth_buf]
    xorps xmm1, xmm1                     ; previous input
    xorps xmm3, xmm3                     ; previous output
    xor ecx, ecx
.dc:
    movss xmm0, [rsi + rcx * 4]
    mulss xmm3, [f_dc]
    addss xmm3, xmm0
    subss xmm3, xmm1
    movaps xmm1, xmm0
    movss [rsi + rcx * 4], xmm3
    inc ecx
    cmp ecx, r15d
    jb .dc
    mov ecx, r15d
    xor eax, eax                         ; samples from the end
.fade:
    dec ecx
    js .faded
    cvtsi2ss xmm0, eax
    divss xmm0, [f_fade_n]
    mulss xmm0, [rsi + rcx * 4]
    movss [rsi + rcx * 4], xmm0
    inc eax
    cmp eax, FADE_N
    jb .fade
.faded:
    ; ---- normalise to SFX_PEAK and store as 16 bit
    xorps xmm1, xmm1                     ; peak
    movd xmm2, [f_absmask]
    xor ecx, ecx
.peak:
    movss xmm0, [rsi + rcx * 4]
    andps xmm0, xmm2
    maxss xmm1, xmm0
    inc ecx
    cmp ecx, r15d
    jb .peak
    comiss xmm1, [f_silent]
    jbe .done
    movss xmm2, [f_peak]
    divss xmm2, xmm1
    mov eax, [pool_used]
    lea rdi, [pool]
    lea rdi, [rdi + rax * 2]
    xor ecx, ecx
.store:
    movss xmm0, [rsi + rcx * 4]
    mulss xmm0, xmm2
    cvtss2si eax, xmm0
    mov [rdi + rcx * 2], ax
    inc ecx
    cmp ecx, r15d
    jb .store
    imul eax, r12d, SFX_VARIANTS
    add eax, r13d
    lea rcx, [sample_ptr]
    mov [rcx + rax * 8], rdi
    lea rcx, [sample_len]
    mov [rcx + rax * 4], r15d
    add [pool_used], r15d
.done:
    PROC_END

; render every sound (once)
sfx_init:
    PROC_BEGIN
    cmp dword [built], 0
    jne .done
    mov dword [built], 1
    xor r12d, r12d                       ; id
.id:
    mov eax, r12d
    shl eax, 5
    lea rbx, [sfx_table]
    add rbx, rax
    cmp qword [rbx + SR_LAYERS], 0
    je .next
    xor r13d, r13d
.take:
    mov ecx, r12d
    mov edx, r13d
    call render_sound
    inc r13d
    cmp r13d, [rbx + SR_VARS]
    jb .take
.next:
    inc r12d
    cmp r12d, NUM_SOUNDS
    jb .id
.done:
    PROC_END

; rax = samples of take edx of sound ecx, edx = count (0: no such take). leaf
sfx_get:
    cmp ecx, NUM_SOUNDS
    jae .none
    cmp edx, SFX_VARIANTS
    jae .none
    imul eax, ecx, SFX_VARIANTS
    add eax, edx
    lea rcx, [sample_len]
    mov edx, [rcx + rax * 4]
    lea rcx, [sample_ptr]
    mov rax, [rcx + rax * 8]
    ret
.none:
    xor eax, eax
    xor edx, edx
    ret

INIT sfx_init
