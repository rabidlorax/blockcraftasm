; Blockcraft ASM - the block tile atlas: Blockcraft's own 16x16 art, unpacked
; into `tiles` at start; water, lava, fire (Blockcraft's frames) and the gear
; are animated every game tick. Owner: ART-BLOCKS.
;
; tiles[tile * 256 + row * 16 + column] = 0x00RRGGBB, 0 = transparent.
; Row 0 is the top of a side face; on a top face rows follow +z, columns +x.
;
; The art is data in art/blocktex.inc (format described there), copied from
; Blockcraft (default/minecraft and its ores pack) with its default plains
; tints on grass and leaves. Ours, because Blockcraft has none: the gear (57,
; made below) and the infinite springs (88, 89). art/skyart.inc holds its sun,
; moon and cloud map for render/sky.asm.
;
; Layouts that shapes and particles rely on:
;   plants, crops (63..70), fire: drawn on crossed planes, row 15 on the ground
;   torch 52: the post is columns 7..8, rows 6..15 (flame rows 6..7); its top
;             face is columns 7..8 of rows 6..7
;   slab 44: rows 8..15 are the side of the lower half
;   door 77 top (see-through panes), 78 bottom; handle near column 12 where the
;             halves meet, hinges at column 0
;   ladder 79: see-through between the rungs
;   sign: board = T_SIGN_BOARD (rows 0..7), post = T_SIGN_POST (columns 7, 8)
;   gear 57: turning wheel, see-through around it
;   large chest: 83 / 84 front halves (viewer's left / right, latch on the
;             shared edge), 85 / 86 back halves
;   cracks 240 + stage: grey texels, 0 elsewhere. The renderer multiplies:
;             block * crack / 128 (Blockcraft's blend; mid grey = unchanged)
;   particles 250..255: each tile is four 8x8 frames, frame f at column
;             (f & 1) * 8, row (f >> 1) * 8:
;               250 flame (the renderer shrinks it)   251 smoke (dense to faint)
;               252 poof (dense to faint)
;               253 bubble, drop, small drop, splash spray
;               254 lava pop
;               255 water-edge spray, dust grain, spark, drip
%include "common.inc"

global tiles, textures_init, textures_animate
global art_sun_quarter, art_moon, art_clouds

section .rdata
align 4
; gear: lit / shaded colour of the hub, inner rim, spoke, web, outer rim, tooth
gear_ramp:     dd 0x2E2A24, 0x2E2A24, 0xDCC27C, 0x7C6430, 0xC4A862, 0xA08646
               dd 0x8A723A, 0x6E5A2C, 0xC8AC66, 0x96803E, 0xD8BC74, 0x7C6430
gear_angle:                             ; angle of each texel, 256 = a turn
    db 160, 163, 166, 170, 174, 179, 184, 189, 195, 200, 205, 210, 214, 218, 221, 224
    db 157, 160, 163, 167, 172, 177, 183, 189, 195, 201, 207, 212, 217, 221, 224, 227
    db 154, 157, 160, 164, 169, 175, 181, 188, 196, 203, 209, 215, 220, 224, 227, 230
    db 150, 153, 156, 160, 165, 171, 179, 187, 197, 205, 213, 219, 224, 228, 231, 234
    db 146, 148, 151, 155, 160, 167, 176, 186, 198, 208, 217, 224, 229, 233, 236, 238
    db 141, 143, 145, 149, 153, 160, 170, 184, 200, 214, 224, 231, 235, 239, 241, 243
    db 136, 137, 139, 141, 144, 150, 160, 179, 205, 224, 234, 240, 243, 245, 247, 248
    db 131, 131, 132, 133, 134, 136, 141, 160, 224, 243, 248, 250, 251, 252, 253, 253
    db 125, 125, 124, 123, 122, 120, 115,  96,  32,  13,   8,   6,   5,   4,   3,   3
    db 120, 119, 117, 115, 112, 106,  96,  77,  51,  32,  22,  16,  13,  11,   9,   8
    db 115, 113, 111, 107, 103,  96,  86,  72,  56,  42,  32,  25,  21,  17,  15,  13
    db 110, 108, 105, 101,  96,  89,  80,  70,  58,  48,  39,  32,  27,  23,  20,  18
    db 106, 103, 100,  96,  91,  85,  77,  69,  59,  51,  43,  37,  32,  28,  25,  22
    db 102,  99,  96,  92,  87,  81,  75,  68,  60,  53,  47,  41,  36,  32,  29,  26
    db  99,  96,  93,  89,  84,  79,  73,  67,  61,  55,  49,  44,  39,  35,  32,  29
    db  96,  93,  90,  86,  82,  77,  72,  67,  61,  56,  51,  46,  42,  38,  35,  32
gear_radius:                            ; distance from the centre * 16
    db 170, 159, 149, 140, 132, 126, 122, 120, 120, 122, 126, 132, 140, 149, 159, 170
    db 159, 147, 136, 126, 118, 111, 107, 104, 104, 107, 111, 118, 126, 136, 147, 159
    db 149, 136, 124, 114, 104,  97,  91,  88,  88,  91,  97, 104, 114, 124, 136, 149
    db 140, 126, 114, 102,  91,  82,  76,  72,  72,  76,  82,  91, 102, 114, 126, 140
    db 132, 118, 104,  91,  79,  69,  61,  57,  57,  61,  69,  79,  91, 104, 118, 132
    db 126, 111,  97,  82,  69,  57,  47,  41,  41,  47,  57,  69,  82,  97, 111, 126
    db 122, 107,  91,  76,  61,  47,  34,  25,  25,  34,  47,  61,  76,  91, 107, 122
    db 120, 104,  88,  72,  57,  41,  25,  11,  11,  25,  41,  57,  72,  88, 104, 120
    db 120, 104,  88,  72,  57,  41,  25,  11,  11,  25,  41,  57,  72,  88, 104, 120
    db 122, 107,  91,  76,  61,  47,  34,  25,  25,  34,  47,  61,  76,  91, 107, 122
    db 126, 111,  97,  82,  69,  57,  47,  41,  41,  47,  57,  69,  82,  97, 111, 126
    db 132, 118, 104,  91,  79,  69,  61,  57,  57,  61,  69,  79,  91, 104, 118, 132
    db 140, 126, 114, 102,  91,  82,  76,  72,  72,  76,  82,  91, 102, 114, 126, 140
    db 149, 136, 124, 114, 104,  97,  91,  88,  88,  91,  97, 104, 114, 124, 136, 149
    db 159, 147, 136, 126, 118, 111, 107, 104, 104, 107, 111, 118, 126, 136, 147, 159
    db 170, 159, 149, 140, 132, 126, 122, 120, 120, 122, 126, 132, 140, 149, 159, 170

%include "art/blocktex.inc"
%include "art/skyart.inc"

section .bss
alignb 16
tiles:          resd NUM_TILES * 256    ; [tile][row * 16 + column]
anim_time:      resd 1

section .text

; ---------------------------------------------------------------- still art
paint_art:
    lea rsi, [art_data]
    lea r9, [tiles]
.tile:
    movzx edi, byte [rsi]
    test edi, edi
    jz .done
    movzx ecx, byte [rsi + 1]        ; colours
    lea rbx, [rsi + 2]               ; palette
    lea rsi, [rbx + rcx * 4]         ; indices
    shl edi, 8
    xor edx, edx
.texel:
    movzx eax, byte [rsi + rdx]
    mov eax, [rbx + rax * 4]
    mov [r9 + rdi * 4], eax
    inc edi
    inc edx
    cmp edx, 256
    jb .texel
    add rsi, 256
    jmp .tile
.done:
    ret

; ---------------------------------------------------------------- animation
; copy the frame of anim_time of every record of anim_table. leaf
%define AN_TILE     0
%define AN_PER      1                    ; ticks per step
%define AN_STEPS    2
%define AN_PAL      4
%define AN_ORDER    12
%define AN_FRAMES   20
%define AN_BYTES    28
anim_frames:
    lea rsi, [anim_table]
.record:
    movzx edi, byte [rsi + AN_TILE]
    test edi, edi
    jz .done
    movzx ecx, byte [rsi + AN_PER]
    mov eax, [anim_time]
    xor edx, edx
    div ecx
    movzx ecx, byte [rsi + AN_STEPS]
    xor edx, edx
    div ecx                          ; edx = step
    mov rax, [rsi + AN_ORDER]
    movzx eax, byte [rax + rdx]      ; frame
    shl eax, 8
    add rax, [rsi + AN_FRAMES]       ; its 256 digits
    mov rbx, [rsi + AN_PAL]
    shl edi, 10
    lea r9, [tiles]
    add r9, rdi
    xor ecx, ecx
.texel:
    movzx edx, byte [rax + rcx]
    mov edx, [rbx + rdx * 4 - '0' * 4]
    mov [r9 + rcx * 4], edx
    inc ecx
    cmp ecx, 256
    jb .texel
    add rsi, AN_BYTES
    jmp .record
.done:
    ret

; the gear wheel turns four 256ths of a turn per tick
anim_gear:
    mov r10d, [anim_time]
    shl r10d, 2
    lea r11, [tiles + T_GEAR * 1024]
    xor edi, edi
.texel:
    lea rax, [gear_angle]
    movzx ebx, byte [rax + rdi]
    add ebx, r10d
    lea rax, [gear_radius]
    movzx eax, byte [rax + rdi]
    xor ecx, ecx                     ; part: hub
    cmp eax, 22
    jb .part
    inc ecx                          ; inner rim
    cmp eax, 40
    jb .part
    cmp eax, 72
    jae .outer
    mov ecx, 2                       ; spoke
    test ebx, 63 - 31                ; (angle & 63) < 18
    jnz .web
    mov edx, ebx
    and edx, 31
    cmp edx, 18
    jb .part
.web:
    mov ecx, 3
    jmp .part
.outer:
    mov ecx, 4
    cmp eax, 96
    jb .part
    cmp eax, 124
    jae .clear
    and ebx, 31
    cmp ebx, 15
    jae .clear
    mov ecx, 5
.part:
    add ecx, ecx
    mov eax, edi                     ; shaded below the anti-diagonal
    shr eax, 4
    mov edx, edi
    and edx, 15
    add eax, edx
    cmp eax, 15
    jb .lit
    inc ecx
.lit:
    lea rax, [gear_ramp]
    mov eax, [rax + rcx * 4]
    jmp .store
.clear:
    xor eax, eax
.store:
    mov [r11 + rdi * 4], eax
    inc edi
    cmp edi, 256
    jb .texel
    ret

; one animation step (TICK hook). The ray caster's threads are idle here.
textures_animate:
    PROC_BEGIN
    inc dword [anim_time]
    call anim_frames
    call anim_gear
    PROC_END

; unpack every tile (INIT hook)
textures_init:
    PROC_BEGIN
    mov dword [anim_time], 0
    call paint_art
    call anim_frames
    call anim_gear
    PROC_END

INIT textures_init
TICK textures_animate
