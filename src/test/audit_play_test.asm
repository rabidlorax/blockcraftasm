; Blockcraft ASM - what the playthrough audit found, kept as checks. Each one
; goes the way a player meets it: window messages, frames and game ticks.
%include "testlib.inc"

TEST test_night_plants, "audit play: plants at night"
TEST test_sign_case, "audit play: a sign keeps the case that was typed"

%define PY      100                      ; a floor of our own in the open air

section .bss
alignb 16
ap_frame:   resd SCR_W * SCR_H
ap_rows:    resb 64

section .text

%macro PUT 4
    SET_BLOCK %1, %2, %3, %4
%endmacro

; a flower under a roof must not drop at dusk (light is taken as by day), and
; a mushroom in the open must not live there just because it is night
test_night_plants:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 1
    call t_world
    mov dword [random_ticks_per_chunk], 0
    PUT 3, PY - 1, 3, B_GRASS
    PUT 3, PY, 3, B_DANDELION
    PUT 3, PY + 2, 3, B_PLANKS       ; a roof: a little less than open sky
    PUT 8, PY - 1, 3, B_STONE
    mov qword [world_time], 18000    ; the middle of the night
    RUN 12
    xor edx, edx
    cmp dword [sky_darken], 11
    sete dl
    CHECK "audit play: it is night"
    PUT 4, PY, 3, B_DIRT             ; something changes beside the flower
    PUT 4, PY, 3, B_AIR
    RUN 6
    BLOCK_IS 3, PY, 3, B_DANDELION
    CHECK "audit play: a flower under a roof stays through the night"
    PUT 8, PY, 3, B_MUSH_BROWN
    PUT 9, PY, 3, B_DIRT
    PUT 9, PY, 3, B_AIR
    RUN 6
    BLOCK_IS 8, PY, 3, B_AIR
    CHECK "audit play: a mushroom in the open drops by night too"
    PROC_END

; a sign is put down with the right button, typed on and closed; the board in
; the world shows the small letters as small letters
test_sign_case:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 1
    call t_world
    PUT 2, PY - 1, 2, B_STONE
    PUT 2, PY - 1, 0, B_STONE
    mov ecx, 2                       ; onto the near stone, the origin with it
    mov edx, PY
    xor r8d, r8d
    call game_teleport
    mov dword [yaw], 0
    mov dword [pitch], __float32__(-0.68)
    mov ecx, I_SIGN
    mov edx, 1
    xor r8d, r8d
    call inv_add
    RUN 1
    SEND WM_RBUTTONDOWN, 0
    RUN 1
    SEND WM_RBUTTONUP, 0
    RUN 1
    lea rax, [screen_sign]
    xor edx, edx
    cmp [ui_screen], rax
    sete dl
    CHECK "audit play: placing a sign opens its editor"
    SEND WM_CHAR, 'h'
    SEND WM_CHAR, 'e'
    SEND WM_CHAR, 'y'
    SEND WM_KEYDOWN, VK_ESCAPE
    SEND WM_KEYUP, VK_ESCAPE
    RUN 2
    mov ecx, 2
    mov edx, PY
    mov r8d, 2
    call tileents_sign_text
    xor edx, edx
    test rax, rax
    jz .no_text
    cmp dword [rax], 'hey'
    sete dl
.no_text:
    CHECK "audit play: Esc stores what was typed"
    mov dword [pitch], __float32__(-0.40)
    call render_frame
    lea rcx, [ap_frame]
    lea rdx, [framebuf]
    mov r8d, SCR_W * SCR_H * 4
    call mem_copy
    lea rdi, [ap_rows]
    xor eax, eax
    mov ecx, 8
    rep stosq
    mov dword [ap_rows], 'HEY'
    mov ecx, 2
    mov edx, PY
    mov r8d, 2
    lea r9, [ap_rows]
    call tileents_sign_set
    call render_frame
    lea rsi, [framebuf]
    lea rdi, [ap_frame]
    mov ecx, SCR_W * SCR_H
    repe cmpsd
    setne dl
    movzx edx, dl
    CHECK "audit play: small letters look different from capitals on the board"
    PROC_END
