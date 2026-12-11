; Blockcraft ASM - damage causes for player_hurt(ecx = hp, edx = cause).
; Owner: P11 PLAYER. `%include "player/health.inc"`.
%ifndef HEALTH_INC
%define HEALTH_INC

; mob damage: scaled by the difficulty (peaceful none, easy half + 1,
; hard one and a half times)
%ifndef HURT_ARROW
%define HURT_ARROW      1                ; any arrow
%endif
%define HURT_MOB        2                ; a mob's own attack
%define HURT_CREEPER    3                ; a creeper's blast
; the world's damage: the same on every difficulty
%define HURT_FALL       4
%define HURT_DROWN      5
%define HURT_SUFFOCATE  6
%define HURT_LAVA       7
%define HURT_FIRE       8                ; standing in fire
%define HURT_BURN       9                ; still burning
%define HURT_EXPLOSION  10               ; TNT

%define PLAYER_HEALTH   20
%define PLAYER_AIR      300              ; ticks: 15 s

%endif
