; Blockcraft ASM - interface of render/held.asm (the shapes of held things,
; first and third person). Include with: %include "render/held.inc"
;
; A matrix is 16 floats, four columns of four: the x, y and z axes and the
; origin (w = 0, 0, 0, 1). It takes local points to a drawing space with the
; eye at 0, x right, y up, looking down -z (view depth = -z, as in zbuf).
; hm_translate / hm_rot_* / hm_scale post-multiply, so a sequence of calls
; reads like glTranslate / glRotate / glScale (degrees).

%ifndef HELD_INC
%define HELD_INC

; what a hand holds (held_kind)
%define HK_NONE     0
%define HK_BLOCK    1                    ; the block's own 3D model
%define HK_FLAT     2                    ; a thick picture (item/generated)
%define HK_TOOL     3                    ; tools, swords, stick (item/handheld)
%define HK_BOW      4

; display transforms (held_display), those of 1.12's item models
%define DT_FP_ITEM  0                    ; first person: items, tools, bow
%define DT_FP_BLOCK 1
%define DT_FP_CHEST 2                    ; front towards the viewer
%define DT_TP_TOOL  3                    ; third person
%define DT_TP_FLAT  4
%define DT_TP_BLOCK 5
%define DT_TP_CHEST 6
%define DT_TP_BOW   7

; the draw record (align 16)
%define HD_MAT      0                    ; local -> drawing space
%define HD_PIX      64                   ; float: width of a pixel at depth 1
%define HD_FLAGS    68                   ; dd HD_ZBUF_TOO
%define HD_DEPTH    72                   ; dq depth buffer, SCR_W * SCR_H floats
%define HD_LO       80                   ; 4 floats: low corner of the box
%define HD_HI       96                   ; and high corner
%define HD_FACE     112                  ; 6 face records, MF_* order
%define HF_PTR      0                    ; dq texels (0 = see through)
%define HF_W        8
%define HF_H        12
%define HF_STRIDE   16
%define HF_MUL      24                   ; 4 words B G R 0, x256
%define HF_SIZE     32
%define HD_ADD      (HD_FACE + 6 * HF_SIZE)   ; 6 qwords: added colour, x256
%define HD_SIZE     (HD_ADD + 48)

%define HD_ZBUF_TOO 1                    ; write zbuf as well as HD_DEPTH

%endif
