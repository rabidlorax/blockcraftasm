; Blockcraft ASM - the box lists of every model. Owner: P18, redone by P26.
; Included by models.asm (section .data).
; Boxes, pivots and texture offsets are those of the Blockcraft web game's
; entity models (the 1.12 proportions and the standard box unwrap), written in
; the same "sheet space": pixels, +y DOWN, front -z, -x the creature's right,
; feet at y = 24. models.asm turns them into engine space.

; box flags
%define MBF_MIRROR 1                     ; sheet mirrored (left limbs)
%define MBF_FLAT   2                     ; a thin plane showing one d x h picture
%define MBF_HELM   4                     ; = MAF_ armour bits
%define MBF_CHEST  8
%define MBF_LEGS   16
%define MBF_BOOTS  32
%define MBF_SLOTS  (MBF_HELM | MBF_CHEST | MBF_LEGS | MBF_BOOTS)
%define MBF_WOOL   64                    ; hidden when MAF_SHORN
%define MBF_NEG    128                   ; mirrored motion (right/left pairs)

; pose roles
%define MP_STATIC 0
%define MP_HEAD   1
%define MP_LEG_A  2                      ; with the limb phase
%define MP_LEG_B  3                      ; against it
%define MP_ARM_R  4                      ; walking arms (player, armour)
%define MP_ARM_L  5
%define MP_ZARM_R 6                      ; zombie arms, held out
%define MP_ZARM_L 7
%define MP_SARM_R 8                      ; skeleton: bow hand (and the bow)
%define MP_SARM_L 9                      ;   and the drawing arm
%define MP_SPLEG  10

; source record
%define SRC_PART   0
%define SRC_FLAGS  1
%define SRC_W      2
%define SRC_H      3
%define SRC_D      4
%define SRC_U      5                     ; texture offset in the sheet
%define SRC_V      6
%define SRC_SHEET  8                     ; dq sheet, SH_ARMOR1/2, or 0
%define SRC_COLOUR 16                    ; used when SRC_SHEET = 0
%define SRC_PIVOT  20
%define SRC_ORIGIN 32                    ; low corner from the pivot
%define SRC_INFL   44
%define SRC_REST   48                    ; radians about x, y, z
%define SRC_PHASE  60
%define SRC_SIZE   64

%define SH_ARMOR1  1                     ; the model's material, outer layer
%define SH_ARMOR2  2                     ;   and leggings layer

; BOX part, flags, w, h, d, sheet, u, v, pivot x,y,z, origin x,y,z
;     [, inflate, rest rx,ry,rz, phase]
%macro BOX 14-19 0.0, 0.0,0.0,0.0, 0.0
    db %1, %2, %3, %4, %5, %7, %8, 0
    dq %6
    dd 0
    dd %9, %10, %11
    dd %12, %13, %14
    dd %15
    dd %16, %17, %18
    dd %19
%endmacro
; a box of one colour: part, flags, w, h, d, colour, pivot, origin [, inflate]
%macro PLAIN 12-13 0.0
    db %1, %2, %3, %4, %5, 0, 0, 0
    dq 0
    dd %6
    dd %7, %8, %9
    dd %10, %11, %12
    dd %13
    dd 0.0, 0.0, 0.0
    dd 0.0
%endmacro

%define PI_1   3.14159265
%define PI_2   1.57079633
%define PI_4   0.78539816
%define PI_8   0.39269908
%define LEG_Z  0.58119464                ; the middle spider legs' droop

; palette entry of the paintings' pictures (models_paint.inc): char, colour
%macro PC 2
    db %1
    dd %2
%endmacro

%define UNIT_PLAYER 0.05625              ; 32 px = 1.8 blocks
%define UNIT_MOB    0.0625               ; 16 px = 1 block
%define UNIT_ARROW  0.05625

; =====================================================================
; PLAYER - Blockcraft's default character, 64x64 with its second layers.
; The right arm and its sleeve come first: mdl_player_arm = the first box.
mdl_src_player:
    BOX MP_ARM_R, 0, 4,12,4, msk_player, 40,16, -5.0,2.0,0.0, -3.0,-2.0,-2.0
    BOX MP_ARM_R, 0, 4,12,4, msk_player, 40,32, -5.0,2.0,0.0, -3.0,-2.0,-2.0, 0.25
    BOX MP_ARM_L, 0, 4,12,4, msk_player, 32,48, 5.0,2.0,0.0, -1.0,-2.0,-2.0
    BOX MP_ARM_L, 0, 4,12,4, msk_player, 48,48, 5.0,2.0,0.0, -1.0,-2.0,-2.0, 0.25
    BOX MP_HEAD, 0, 8,8,8, msk_player, 0,0, 0.0,0.0,0.0, -4.0,-8.0,-4.0
    BOX MP_HEAD, 0, 8,8,8, msk_player, 32,0, 0.0,0.0,0.0, -4.0,-8.0,-4.0, 0.5
    BOX MP_STATIC, 0, 8,12,4, msk_player, 16,16, 0.0,0.0,0.0, -4.0,0.0,-2.0
    BOX MP_STATIC, 0, 8,12,4, msk_player, 16,32, 0.0,0.0,0.0, -4.0,0.0,-2.0, 0.25
    BOX MP_LEG_A, 0, 4,12,4, msk_player, 0,16, -1.9,12.0,0.0, -2.0,0.0,-2.0
    BOX MP_LEG_A, 0, 4,12,4, msk_player, 0,32, -1.9,12.0,0.0, -2.0,0.0,-2.0, 0.25
    BOX MP_LEG_B, 0, 4,12,4, msk_player, 16,48, 1.9,12.0,0.0, -2.0,0.0,-2.0
    BOX MP_LEG_B, 0, 4,12,4, msk_player, 0,48, 1.9,12.0,0.0, -2.0,0.0,-2.0, 0.25
mdl_src_player_end:

; =====================================================================
; ZOMBIE (and the giant, six times as big): the biped, left limbs mirrored.
mdl_src_zombie:
    BOX MP_LEG_A, 0, 4,12,4, msk_zombie, 0,16, -1.9,12.0,0.0, -2.0,0.0,-2.0
    BOX MP_LEG_B, MBF_MIRROR, 4,12,4, msk_zombie, 0,16, 1.9,12.0,0.0, -2.0,0.0,-2.0
    BOX MP_STATIC, 0, 8,12,4, msk_zombie, 16,16, 0.0,0.0,0.0, -4.0,0.0,-2.0
    BOX MP_ZARM_R, 0, 4,12,4, msk_zombie, 40,16, -5.0,2.0,0.0, -3.0,-2.0,-2.0
    BOX MP_ZARM_L, MBF_MIRROR, 4,12,4, msk_zombie, 40,16, 5.0,2.0,0.0, -1.0,-2.0,-2.0
    BOX MP_HEAD, 0, 8,8,8, msk_zombie, 0,0, 0.0,0.0,0.0, -4.0,-8.0,-4.0
    BOX MP_HEAD, 0, 8,8,8, msk_zombie, 32,0, 0.0,0.0,0.0, -4.0,-8.0,-4.0, 0.5
mdl_src_zombie_end:

; =====================================================================
; SKELETON: thin limbs. Its bow is the item itself, held as 1.12 holds it
; (render/entrender.asm).

mdl_src_skeleton:
    BOX MP_LEG_A, 0, 2,12,2, msk_skeleton, 0,16, -2.0,12.0,0.0, -1.0,0.0,-1.0
    BOX MP_LEG_B, MBF_MIRROR, 2,12,2, msk_skeleton, 0,16, 2.0,12.0,0.0, -1.0,0.0,-1.0
    BOX MP_STATIC, 0, 8,12,4, msk_skeleton, 16,16, 0.0,0.0,0.0, -4.0,0.0,-2.0
    BOX MP_SARM_R, 0, 2,12,2, msk_skeleton, 40,16, -5.0,2.0,0.0, -1.0,-2.0,-1.0
    BOX MP_SARM_L, MBF_MIRROR, 2,12,2, msk_skeleton, 40,16, 5.0,2.0,0.0, -1.0,-2.0,-1.0
    BOX MP_HEAD, 0, 8,8,8, msk_skeleton, 0,0, 0.0,0.0,0.0, -4.0,-8.0,-4.0
mdl_src_skeleton_end:

; =====================================================================
; SPIDER: head, neck, abdomen and eight legs; the eyes glow (bit 24 in the
; sheet). Legs in pairs front to back, the right one (-x) first.
; leg: hip x, hip z, origin x, rest ry, rest rz, phase, flags
%macro SLEG 7
    BOX MP_SPLEG, %7, 16,2,2, msk_spider, 18,0, %1,15.0,%2, %3,-1.0,-1.0, 0.0, 0.0,%4,%5, %6
%endmacro

mdl_src_spider:
    BOX MP_HEAD, 0, 8,8,8, msk_spider, 32,4, 0.0,15.0,-3.0, -4.0,-4.0,-8.0
    BOX MP_STATIC, 0, 6,6,6, msk_spider, 0,0, 0.0,15.0,0.0, -3.0,-3.0,-3.0
    BOX MP_STATIC, 0, 10,8,12, msk_spider, 0,12, 0.0,15.0,9.0, -5.0,-4.0,-6.0
    SLEG -4.0, 2.0, -15.0, PI_4, -PI_4, 0.0, 0
    SLEG  4.0, 2.0,  -1.0, -PI_4, PI_4, 0.0, MBF_NEG
    SLEG -4.0, 1.0, -15.0, PI_8, -LEG_Z, PI_1, 0
    SLEG  4.0, 1.0,  -1.0, -PI_8, LEG_Z, PI_1, MBF_NEG
    SLEG -4.0, 0.0, -15.0, -PI_8, -LEG_Z, PI_2, 0
    SLEG  4.0, 0.0,  -1.0, PI_8, LEG_Z, PI_2, MBF_NEG
    SLEG -4.0, -1.0, -15.0, -PI_4, -PI_4, 4.71238898, 0
    SLEG  4.0, -1.0,  -1.0, PI_4, PI_4, 4.71238898, MBF_NEG
mdl_src_spider_end:

; =====================================================================
; CREEPER
mdl_src_creeper:
    BOX MP_LEG_A, 0, 4,6,4, msk_creeper, 0,16, -2.0,18.0,4.0, -2.0,0.0,-2.0
    BOX MP_LEG_B, 0, 4,6,4, msk_creeper, 0,16, 2.0,18.0,4.0, -2.0,0.0,-2.0
    BOX MP_LEG_B, 0, 4,6,4, msk_creeper, 0,16, -2.0,18.0,-4.0, -2.0,0.0,-2.0
    BOX MP_LEG_A, 0, 4,6,4, msk_creeper, 0,16, 2.0,18.0,-4.0, -2.0,0.0,-2.0
    BOX MP_STATIC, 0, 8,12,4, msk_creeper, 16,16, 0.0,6.0,0.0, -4.0,0.0,-2.0
    BOX MP_HEAD, 0, 8,8,8, msk_creeper, 0,0, 0.0,6.0,0.0, -4.0,-8.0,-4.0
mdl_src_creeper_end:

; =====================================================================
; PIG: the body box lies on its side (a quarter turn about x).
mdl_src_pig:
    BOX MP_LEG_A, 0, 4,6,4, msk_pig, 0,16, -3.0,18.0,7.0, -2.0,0.0,-2.0
    BOX MP_LEG_B, 0, 4,6,4, msk_pig, 0,16, 3.0,18.0,7.0, -2.0,0.0,-2.0
    BOX MP_LEG_B, 0, 4,6,4, msk_pig, 0,16, -3.0,18.0,-5.0, -2.0,0.0,-2.0
    BOX MP_LEG_A, 0, 4,6,4, msk_pig, 0,16, 3.0,18.0,-5.0, -2.0,0.0,-2.0
    BOX MP_STATIC, 0, 10,16,8, msk_pig, 28,8, 0.0,11.0,2.0, -5.0,-10.0,-7.0, 0.0, PI_2,0.0,0.0
    BOX MP_HEAD, 0, 8,8,8, msk_pig, 0,0, 0.0,12.0,-6.0, -4.0,-4.0,-8.0
    BOX MP_HEAD, 0, 4,3,1, msk_pig, 16,16, 0.0,12.0,-6.0, -2.0,0.0,-9.0
mdl_src_pig_end:

; =====================================================================
; SHEEP: the skin (what a shorn sheep shows) and over it the fleece boxes,
; hidden when MAF_SHORN.
mdl_src_sheep:
    BOX MP_LEG_A, 0, 4,12,4, msk_sheep, 0,16, -3.0,12.0,7.0, -2.0,0.0,-2.0
    BOX MP_LEG_B, 0, 4,12,4, msk_sheep, 0,16, 3.0,12.0,7.0, -2.0,0.0,-2.0
    BOX MP_LEG_B, 0, 4,12,4, msk_sheep, 0,16, -3.0,12.0,-5.0, -2.0,0.0,-2.0
    BOX MP_LEG_A, 0, 4,12,4, msk_sheep, 0,16, 3.0,12.0,-5.0, -2.0,0.0,-2.0
    BOX MP_STATIC, 0, 8,16,6, msk_sheep, 28,8, 0.0,5.0,2.0, -4.0,-10.0,-7.0, 0.0, PI_2,0.0,0.0
    BOX MP_HEAD, 0, 6,6,8, msk_sheep, 0,0, 0.0,6.0,-8.0, -3.0,-4.0,-6.0
    BOX MP_LEG_A, MBF_WOOL, 4,6,4, msk_sheep_fur, 0,16, -3.0,12.0,7.0, -2.0,0.0,-2.0, 0.5
    BOX MP_LEG_B, MBF_WOOL, 4,6,4, msk_sheep_fur, 0,16, 3.0,12.0,7.0, -2.0,0.0,-2.0, 0.5
    BOX MP_LEG_B, MBF_WOOL, 4,6,4, msk_sheep_fur, 0,16, -3.0,12.0,-5.0, -2.0,0.0,-2.0, 0.5
    BOX MP_LEG_A, MBF_WOOL, 4,6,4, msk_sheep_fur, 0,16, 3.0,12.0,-5.0, -2.0,0.0,-2.0, 0.5
    BOX MP_STATIC, MBF_WOOL, 8,16,6, msk_sheep_fur, 28,8, 0.0,5.0,2.0, -4.0,-10.0,-7.0, 1.75, PI_2,0.0,0.0
    BOX MP_HEAD, MBF_WOOL, 6,6,6, msk_sheep_fur, 0,0, 0.0,6.0,-8.0, -3.0,-4.0,-4.0, 0.6
mdl_src_sheep_end:

; =====================================================================
; ARROW: two crossed planes along +z, centred on the entity position, with
; the 16x5 side picture (tip at the front).
mdl_src_arrow:
    BOX MP_HEAD, MBF_FLAT, 1,5,16, msk_arrow, 0,0, 0.0,24.0,0.0, -0.5,-2.5,-8.0, 0.0, 0.0,0.0,PI_4
    BOX MP_HEAD, MBF_FLAT, 1,5,16, msk_arrow, 0,0, 0.0,24.0,0.0, -0.5,-2.5,-8.0, 0.0, 0.0,0.0,-PI_4
mdl_src_arrow_end:

; =====================================================================
; ARMOUR: worn over the player (one model per material).
mdl_src_armor:
    BOX MP_HEAD, MBF_HELM, 8,8,8, SH_ARMOR1, 0,0, 0.0,0.0,0.0, -4.0,-8.0,-4.0, 1.0
    BOX MP_STATIC, MBF_CHEST, 8,12,4, SH_ARMOR1, 16,16, 0.0,0.0,0.0, -4.0,0.0,-2.0, 1.0
    BOX MP_ARM_R, MBF_CHEST, 4,12,4, SH_ARMOR1, 40,16, -5.0,2.0,0.0, -3.0,-2.0,-2.0, 1.0
    BOX MP_ARM_L, MBF_CHEST|MBF_MIRROR, 4,12,4, SH_ARMOR1, 40,16, 5.0,2.0,0.0, -1.0,-2.0,-2.0, 1.0
    BOX MP_STATIC, MBF_LEGS, 8,12,4, SH_ARMOR2, 16,16, 0.0,0.0,0.0, -4.0,0.0,-2.0, 0.5
    BOX MP_LEG_A, MBF_LEGS, 4,12,4, SH_ARMOR2, 0,16, -1.9,12.0,0.0, -2.0,0.0,-2.0, 0.5
    BOX MP_LEG_B, MBF_LEGS|MBF_MIRROR, 4,12,4, SH_ARMOR2, 0,16, 1.9,12.0,0.0, -2.0,0.0,-2.0, 0.5
    BOX MP_LEG_A, MBF_BOOTS, 4,12,4, SH_ARMOR1, 0,16, -1.9,12.0,0.0, -2.0,0.0,-2.0, 1.0
    BOX MP_LEG_B, MBF_BOOTS|MBF_MIRROR, 4,12,4, SH_ARMOR1, 0,16, 1.9,12.0,0.0, -2.0,0.0,-2.0, 1.0
mdl_src_armor_end:
