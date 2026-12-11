; Blockcraft ASM - what the P16 entities keep in their records (E_DATA..), for
; the packages that draw or touch them. Owner: P16 ENTITIES.
; Include with: %include "entity/entdata.inc" (after common.inc)
%ifndef ENTDATA_INC
%define ENTDATA_INC

; ---------------------------------------------------------------- ET_ITEM
; E_X/Y/Z is the bottom centre of its 0.25 box. E_LIMB = random spin / bob
; phase (radians); spin and bob from E_LIMB + E_AGE.
%define IT_STACK     (E_DATA + 0)        ; an item stack record
%define IT_ID        (IT_STACK + ST_ID)
%define IT_COUNT     (IT_STACK + ST_COUNT)
%define IT_DMG       (IT_STACK + ST_DMG)
%define IT_FLY       (E_DATA + 8)        ; dd >0: picked up, flying into the player

; ---------------------------------------------------------------- ET_ARROW
; E_X/Y/Z is the point of the arrow; E_YAW (player convention) and E_PITCH
; point along its flight (they keep the last value once it sticks).
%define AR_OWNER     (E_DATA + 0)        ; dd -1 player, shooter's uid, 0 nobody
%define AR_STUCK     (E_DATA + 4)        ; dd 1 = in a block
%define AR_CX        (E_DATA + 8)        ; dd that block (absolute)
%define AR_CY        (E_DATA + 12)
%define AR_CZ        (E_DATA + 16)
%define AR_TICKS     (E_DATA + 20)       ; dd ticks in the block
%define AR_SHAKE     (E_DATA + 24)       ; dd quiver ticks left after hitting
%define AR_AIR       (E_DATA + 28)       ; dd ticks in flight

; ---------------------------------------------------------------- ET_PAINTING
; E_X/Y/Z is the middle of the picture's bottom edge, 1/32 out from the wall;
; E_YAW looks out of the wall; PT_ART indexes the 19 pictures of paint_info
; (art/models.inc).
%define PT_ART       (E_DATA + 0)        ; dd
%define PT_AX        (E_DATA + 4)        ; dd the clicked block (absolute)
%define PT_AY        (E_DATA + 8)
%define PT_AZ        (E_DATA + 12)
%define PT_FACE      (E_DATA + 16)       ; dd 2 -z, 3 +z, 4 -x, 5 +x
%define PT_W         (E_DATA + 20)       ; dd size in blocks
%define PT_H         (E_DATA + 24)

; ---------------------------------------------------------------- damage
; player_hurt's cause (edx) for an arrow
%define HURT_ARROW   1

%endif
