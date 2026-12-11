; Blockcraft ASM - interface of render/particles.asm and render/entrender.asm
; for other packages. Owner: P17 ENTRENDER.
; Include with: %include "render/entrender.inc" (after common.inc)
;
; ---------------------------------------------------------------- particles
; particle_spawn(ecx kind, xmm1 x, xmm2 y, xmm3 z), position relative to the
; origin. kind = PK_* | block id << 8 | face << 16 (id and face only where
; named below; face is numbered like target_face).
;   PK_BREAK     the pieces of a broken block (id), x y z = centre of its cell
;   PK_HIT       one chip off the face of a block (id, face), x y z = centre
;   PK_FLAME, PK_SMOKE, PK_BIGSMOKE, PK_BUBBLE, PK_LAVAPOP, PK_SPRAY
;                one particle at x y z
;   PK_SPLASH    drops thrown up from x y z on a water surface
;   PK_EXPLOSION the burst of a blast centred on x y z
;   PK_PUFF      one grey puff (a block blown away, a mob dying)
; Already made by P17, nobody else needs to: torch, lit furnace and fire smoke
; and flames, lava pops, water spray, splashes, bubbles, the puffs of a dying
; mob (E_DEATH 19), and the pieces and chips of blocks the player breaks and
; mines (through interact_break_fx / interact_hit_fx).
%ifndef ENTRENDER_INC
%define ENTRENDER_INC

%define PK_BREAK       1
%define PK_HIT         2
%define PK_FLAME       3
%define PK_SMOKE       4
%define PK_BIGSMOKE    5
%define PK_BUBBLE      6
%define PK_SPLASH      7
%define PK_EXPLOSION   8
%define PK_PUFF        9
%define PK_LAVAPOP     10
%define PK_SPRAY       11
%define PK_COUNT       12

; ---------------------------------------------------------------- what the
; renderer reads from the records of other packages
; mobs (P19 writes these; all 0 is the resting pose)
%define MOB_SWELL      (E_DATA + 112)    ; float 0..1: creeper fuse
%define MOB_SWING      (E_DATA + 116)    ; float 0..1: attack swing / bow draw
%define MOB_FLAGS      (E_DATA + 120)    ; dd MAF_SHORN (art/models.inc)
; P19 also sets E_YAW (where it looks), E_PITCH, E_HURT, E_DEATH, E_FIRE.
; P17 owns E_BODYYAW, E_LIMB and E_LIMBSPD of the mobs (made from E_YAW and
; their movement in its tick hook).
; primed TNT: entity/tntdata.inc (TNT_FUSE, tnt_flash)

; ---------------------------------------------------------------- sprites
; ent_sprite(rcx = SP record): a camera-facing textured rectangle, tested
; against and written into zbuf. Call ent_camera_setup once per frame and
; ent_env_at(xmm0 x, xmm1 y, xmm2 z) (fog and medium at the sprite) first.
%define SP_X           0                 ; float centre, relative
%define SP_Y           4
%define SP_Z           8
%define SP_HW          12                ; float half size in blocks
%define SP_HH          16
%define SP_LUM         20                ; dd brightness 0..256
%define SP_PTR         24                ; dq first texel (0 = see-through)
%define SP_W           32                ; dd texels
%define SP_H           36
%define SP_STRIDE      40                ; dd texels per atlas row
%define SP_BYTES       48

%endif
