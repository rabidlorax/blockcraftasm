; Blockcraft ASM - interface of art/models.asm. Owner: P18 MODELS-ART.
; The skins are Blockcraft's own art (art/mobskins.asm, made by
; tools/mobskins.mjs), cut to the boxes by the standard unwrap.
; Include with: %include "art/models.inc"
;
; ---------------------------------------------------------------- drawing a model
; mdl_models + id * MD_SIZE is a model: MD_COUNT boxes of MB_REC bytes each,
; starting at the pointer MD_BOXES. mdl_of_type[ET_*] gives the model of an
; entity type (MDL_NONE: not a box model: item, TNT, painting).
; For each box:
;     eax = mdl_box_matrix(rcx = box, rdx = anim (MA_*), r8 = out (MX_*))
;   eax = 0: do not draw it (shorn wool, armour slot not worn).
;   Otherwise a point l of the box, 0 <= l <= MX_S (blocks, per box axis),
;   lies in the world at   p = MX_R * l + MX_T   (MX_R row major, its columns
;   are orthonormal, so a world ray goes into the box with the transpose).
;   MX_T already includes the position, body yaw, walk pose, head turn, death
;   roll and the creeper swell of the anim record.
; MAF_HOLD in MA_FLAGS raises the player's right arm (it holds something) and
; MAF_AIM raises both to aim a bow; set them for the armour drawn over that
; pose too. What a hand holds is drawn by the renderer (render/held.asm).
; Box axes: +y up, +z the model's front, -x the model's RIGHT side.
;
; Texels: face image of face f starts at mdl_texels[box.MB_TEX[f]] (dword
; index), row major, row 0 on top. 0 = transparent (then try the face the ray
; leaves by), 0x00RRGGBB = colour, bit 24 set = glows (draw full bright, mask
; the bit off). Face sizes in texels, with TW TH TD = MB_TW MB_TH MB_TD:
;   face        size     column                    row
;   MF_FRONT    TW x TH  l.x / S.x * TW            (S.y - l.y) / S.y * TH
;   MF_BACK     TW x TH  (S.x - l.x) / S.x * TW    (S.y - l.y) / S.y * TH
;   MF_RIGHT    TD x TH  l.z / S.z * TD            (S.y - l.y) / S.y * TH
;   MF_LEFT     TD x TH  (S.z - l.z) / S.z * TD    (S.y - l.y) / S.y * TH
;   MF_TOP      TW x TD  l.x / S.x * TW            l.z / S.z * TD
;   MF_BOTTOM   TW x TD  l.x / S.x * TW            l.z / S.z * TD
;
; Armour: models MDL_ARMOR0 + material ((item id - 298) / 4). Draw the worn
; piece over the player with the same anim record and the MAF_ bit of its slot
; set in MA_FLAGS (MAF_HELMET << ((item id - 298) & 3)).
;
; ---------------------------------------------------------------- 2D preview
; mdl_preview_begin()  clears the preview's own depth buffer, then
; mdl_preview(ecx model, edx screen x of the feet centre, r8d screen y of the
;     feet, r9d pixels per block, [arg 5] anim) draws it into framebuf, seen
;     from the front (+z), tilted down by MA_TILT, turned by MA_YAW. Call it
;     again with an armour model to layer it (inventory screen).
;
; mdl_player_arm (dq) is the player's right-arm box (for the first-person hand);
; its sleeve is the box after it (+MB_REC).
;
; ---------------------------------------------------------------- paintings
; paint_info + i * PI_SIZE: PI_W, PI_H in blocks, PI_OFF = first dword in
; paint_texels; the picture is PI_W*16 x PI_H*16, row 0 on top, all opaque.
; paint_back is the 16x16 board for the sides and back of a painting.

%ifndef MODELS_INC
%define MODELS_INC

%define MDL_PLAYER      0
%define MDL_ZOMBIE      1
%define MDL_SKELETON    2                ; holds its bow
%define MDL_SPIDER      3                ; glowing eyes
%define MDL_CREEPER     4
%define MDL_PIG         5
%define MDL_SHEEP       6                ; MAF_SHORN takes the fleece off
%define MDL_GIANT       7                ; the zombie, six times over
%define MDL_ARROW       8                ; points along +z, pitched by MA_PITCH
%define MDL_ARMOR0      9                ; + 0 cloth, 1 chain, 2 iron, 3 diamond, 4 gold
%define NUM_MODELS      14
%define MDL_NONE        255

%define MF_FRONT        0
%define MF_BACK         1
%define MF_RIGHT        2
%define MF_LEFT         3
%define MF_TOP          4
%define MF_BOTTOM       5

; model record
%define MD_BOXES        0                ; dq first box record
%define MD_COUNT        8                ; dd
%define MD_HEIGHT       12               ; float blocks, nominal
%define MD_SHADOW       16               ; float shadow radius, blocks
%define MD_NAME         24               ; dq its name
%define MD_SIZE         32

; box record (fields below MB_PRIVATE are all a renderer needs)
%define MB_TEX          0                ; 6 dd, one per MF_*
%define MB_TW           24               ; dd texels along x
%define MB_TH           28               ; dd along y
%define MB_TD           32               ; dd along z
%define MB_PRIVATE      36
%define MB_REC          128

; mdl_box_matrix output
%define MX_R            0                ; 9 floats, row major
%define MX_T            36               ; 3 floats
%define MX_S            48               ; 3 floats, box size in blocks
%define MX_BYTES        64

; animation record
%define MA_X            0                ; float feet centre
%define MA_Y            4
%define MA_Z            8
%define MA_YAW          12               ; body yaw (player convention)
%define MA_HEADYAW      16               ; head yaw relative to the body
%define MA_PITCH        20               ; head pitch, + looks up
%define MA_LIMB         24               ; walk phase (E_LIMB)
%define MA_LIMBSPD      28               ; walk amount 0..1 (E_LIMBSPD)
%define MA_AGE          32               ; float ticks, for idle motion
%define MA_SWING        36               ; attack / bow draw 0..1
%define MA_SWELL        40               ; creeper fuse 0..1
%define MA_DEATH        44               ; death fall 0..1
%define MA_FLAGS        48               ; dd MAF_*
%define MA_TILT         52               ; preview only: camera looks down
%define MA_BYTES        64

%define MAF_SHORN       2
%define MAF_HELMET      4                ; armour slots (helmet, chest, legs,
%define MAF_CHEST       8                ;   boots)
%define MAF_LEGS        16
%define MAF_BOOTS       32
%define MAF_HOLD        64               ; something in the right hand
%define MAF_AIM         128              ; the player draws a bow

%define PAINT_COUNT     19
%define PI_W            0
%define PI_H            1
%define PI_OFF          4
%define PI_SIZE         8

%endif
