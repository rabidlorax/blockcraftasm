; Blockcraft ASM - private constants of the audio modules. Owner: P07 SOUND.
%ifndef SFX_INC
%define SFX_INC

%define SFX_RATE      44100
%define SFX_VARIANTS  3                  ; at most this many takes of one sound
%define SFX_PEAK      26000              ; every sample is normalised to this
%define MAX_VOICES    24
%define MAX_SAME_ID   4                  ; voices of one sound at a time
%define QUEUE_LEN     128                ; play requests, a power of two

; layer record: 20 dwords, all floats (see LAYER in sfx.asm)
%define L_TYPE        0                  ; W_*
%define L_FILT        4                  ; F_*
%define L_START       8                  ; seconds
%define L_DUR         12                 ; seconds
%define L_AMP         16
%define L_F0          20                 ; oscillator Hz at start, middle, end
%define L_FM          24
%define L_F1          28
%define L_ATK         32                 ; attack, seconds
%define L_POW         36                 ; decay (1 - t/dur) ^ pow
%define L_C0          40                 ; filter Hz at start and end
%define L_C1          44
%define L_Q           48
%define L_VHZ         52                 ; vibrato rate and depth (of pitch)
%define L_VD          56
%define L_AHZ         60                 ; tremolo rate and depth
%define L_AD          64
%define L_GHZ         68                 ; grain rate and depth (crackle)
%define L_GD          72
%define LAYER_SIZE    80

; sound record (sfx_table, one per S_* id)
%define SR_LAYERS     0                  ; dq first layer, 0 = no such sound
%define SR_COUNT      8                  ; dd layers
%define SR_VARS       12                 ; dd takes
%define SR_VOL        16                 ; float volume 0..1
%define SR_RANGE      20                 ; float blocks at which it fades out
%define SR_JIT        24                 ; float random pitch +-
%define SR_SIZE       32

%endif
