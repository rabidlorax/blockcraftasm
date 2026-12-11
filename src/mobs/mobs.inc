; Blockcraft ASM - what the mobs keep in their entity records, shared by
; mobs.asm, hostile.asm, passive.asm and the tests. Owner: P19 MOBS.
; Include with: %include "mobs/mobs.inc" (after common.inc)
;
; MOB_SWELL, MOB_SWING and MOB_FLAGS (E_DATA + 112..) are the pose fields the
; renderer reads (render/entrender.inc). E_BODYYAW, E_LIMB and E_LIMBSPD
; belong to P17 and are never written here.
;
; Everything below survives saving: positions are absolute block numbers, the
; rest are counters.
%ifndef MOBS_INC
%define MOBS_INC
%include "render/entrender.inc"
%include "art/models.inc"

%define MD_SPEED        (E_DATA + 0)     ; float wanted this tick, blocks/tick
%define MD_HEADING      (E_DATA + 4)     ; float direction wanted (yaw)
%define MD_GOAL         (E_DATA + 8)     ; dd 1 = walking to a wander goal
%define MD_GOALX        (E_DATA + 12)    ; dd absolute block
%define MD_GOALZ        (E_DATA + 16)
%define MD_GOALT        (E_DATA + 20)    ; dd ticks before giving the goal up
%define MD_DETOUR       (E_DATA + 24)    ; dd ticks left of walking round
%define MD_SIDE         (E_DATA + 28)    ; dd which way round (0 / 1)
%define MD_LASTHURT     (E_DATA + 32)    ; dd size of the hit still fresh
%define MD_SEEN         (E_DATA + 36)    ; dd 1 = player in sight at last look
%define MD_UNSEEN       (E_DATA + 40)    ; dd ticks since the target was seen
%define MD_FUSE         (E_DATA + 44)    ; dd creeper: ticks swollen
%define MD_CONTACT      (E_DATA + 48)    ; dd ticks before contact hurts again
%define MD_BURN         (E_DATA + 52)    ; dd ticks towards the next burn
%define MD_FLAGS        (E_DATA + 56)    ; dd MDF_*
%define MD_DETDIR       (E_DATA + 60)    ; float heading while walking round
%define MDF_ANGRY       1                ; the player has hit it
%define MDF_DROP        2                ; walking off what it is up on

%define MOB_FUSE_TICKS  30               ; creeper: 1.5 s
%define MOB_DEATH_TICKS 20               ; the renderer puffs at 19
%define MOB_HURT_TICKS  10
%define MOB_INVULN      20               ; the first half blocks equal hits

%endif
