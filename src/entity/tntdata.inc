; Blockcraft ASM - primed TNT record and the blast damage causes, for the
; packages that draw TNT or take the damage. Owner: P14 FIRETNT.
; Include with: %include "entity/tntdata.inc" (after common.inc)
%ifndef TNTDATA_INC
%define TNTDATA_INC

; ---------------------------------------------------------------- ET_TNT
; E_X/Y/Z is the bottom centre of its 0.98 box. The renderer draws it white
; while tnt_flash(rcx entity) -> eax (0..205 of 256) is not 0.
%define TNT_FUSE        (E_DATA + 0)    ; dd ticks left
%define TNT_FUSE_TICKS  80              ; 4 s
%define TNT_POWER       40              ; explode()'s ecx for TNT

; ---------------------------------------------------------------- damage
; player_hurt's cause (edx), as player/health.inc (P11) numbers them. A blast
; of power 4.0 is TNT's; any other power is a creeper's, which is mob damage
; (scaled by the difficulty).
%include "player/health.inc"

; ---------------------------------------------------------------- particles
; the kinds used here, as render/entrender.inc (P17) numbers them
%ifndef PK_COUNT
%define PK_SMOKE        4
%define PK_EXPLOSION    8
%define PK_PUFF         9
%endif

%endif
