; Blockcraft ASM - the sign text editor screen.
; Owner: P23 CONTAINERS (art3: Blockcraft's editor, screens/sign.js: its board
; and post, black text, "> line <" on the typed line, a Done button).
;
; Opened through tileents_sign_open_fn (P10 calls tileents_sign_edit after a
; sign is placed). It pauses the game. Four lines of 15 characters: typing
; and Backspace edit the marked line, Enter and Up / Down move between lines,
; Esc or the Done button stores the text (tileents_sign_set).
%include "common.inc"

extern GetTickCount

global screen_sign

%define LINES        4
%define LINE         16                  ; 15 characters and a NUL
%define MAX_CHARS    (LINE - 1)

%define DONE_X       120
%define DONE_Y       244                 ; clear of the HUD's hearts
%define DONE_W       400
%define DONE_H       40

%define SIGN_X       226                 ; the board art: GUI (113, 68)
%define SIGN_Y       136
%define SIGN_W       94                  ; its width in GUI px
%define TEXT_Y       144                 ; GUI 72, a line each 10
%define TEXT_STEP    20
%define BLINK_MS     300                 ; six ticks

INIT se_init

section .rdata
s_title:  db "Edit sign message", 0
s_done:   db "Done", 0

section .data
align 8
screen_sign:
    dq se_draw, se_key, se_char, se_mouse, se_open, se_close
    dd SF_PAUSES | SF_WORLD, 0
    dq 0

section .bss
alignb 8
se_rows:  resb LINES * LINE
se_x:     resd 1
se_y:     resd 1
se_z:     resd 1
se_line:  resd 1                         ; the marked line
se_shown: resb LINE + 4                  ; "> line <"

section .text

se_init:
    lea rax, [se_use]
    mov [tileents_sign_open_fn], rax
    ret

; a sign was placed (ecx x, edx y, r8d z)
se_use:
    mov [se_x], ecx
    mov [se_y], edx
    mov [se_z], r8d
    lea rcx, [screen_sign]
    jmp ui_open

se_open:
    PROC_BEGIN
    lea rdi, [keys]                  ; walking keys do not stay held
    xor eax, eax
    mov ecx, 256 / 8
    rep stosq
    lea rdi, [se_rows]
    mov ecx, LINES * LINE / 8
    rep stosq
    mov [se_line], eax
    mov dword [mouse_x], SCR_W / 2
    mov dword [mouse_y], SCR_H / 2
    mov ecx, [se_x]
    mov edx, [se_y]
    mov r8d, [se_z]
    call tileents_sign_text
    test rax, rax
    jz .done
    mov rdx, rax
    lea rcx, [se_rows]
    mov r8d, LINES * LINE
    call mem_copy
.done:
    PROC_END

se_close:
    sub rsp, 40
    mov ecx, [se_x]
    mov edx, [se_y]
    mov r8d, [se_z]
    lea r9, [se_rows]
    call tileents_sign_set
    add rsp, 40
    ret

; typed character ecx (auto repeat included). leaf: rax rcx rdx r8
se_char:
    cmp ecx, 13
    jne .not_enter
    jmp se_down
.not_enter:
    mov eax, [se_line]
    shl eax, 4
    lea r8, [se_rows]
    add r8, rax                      ; the marked line
    xor edx, edx                     ; its length
.length:
    cmp byte [r8 + rdx], 0
    je .measured
    inc edx
    cmp edx, MAX_CHARS
    jb .length
.measured:
    cmp ecx, 8
    jne .printable
    test edx, edx
    jz .done
    mov byte [r8 + rdx - 1], 0
    ret
.printable:
    cmp ecx, 32
    jb .done
    cmp ecx, 126
    ja .done
    cmp edx, MAX_CHARS
    jae .done
    mov [r8 + rdx], cl
    mov byte [r8 + rdx + 1], 0       ; at most the 16th byte
.done:
    ret

se_down:
    mov eax, [se_line]
    inc eax
    and eax, LINES - 1
    mov [se_line], eax
    ret

se_key:
    cmp ecx, 255
    ja .done
    lea rax, [keys]
    mov byte [rax + rcx], 0
    lea rax, [pressed]
    mov byte [rax + rcx], 0
    test edx, edx
    jz .done
    cmp ecx, VK_ESCAPE
    je .close
    cmp ecx, VK_DOWN
    je se_down
    cmp ecx, VK_UP
    jne .done
    mov eax, [se_line]
    dec eax
    and eax, LINES - 1
    mov [se_line], eax
.done:
    ret
.close:
    jmp ui_close

; eax = 1 if (ecx, edx) is on the Done button. leaf: rax r8
se_on_done:
    xor eax, eax
    lea r8d, [rcx - DONE_X]
    cmp r8d, DONE_W
    jae .done
    lea r8d, [rdx - DONE_Y]
    cmp r8d, DONE_H
    setb al
.done:
    ret

se_mouse:
    sub rsp, 40
    mov [mouse_x], ecx
    mov [mouse_y], edx
    cmp r8d, 1
    jne .done
    test r9d, r9d
    jz .done
    call se_on_done
    test eax, eax
    jz .done
    mov ecx, S_CLICK
    call sound_play_ui
    call ui_close
.done:
    add rsp, 40
    ret

; the screen as Blockcraft draws it
; LV(0) 1 while the marks show
se_draw:
    PROC_BEGIN 16
    call dim_screen
    lea rcx, [s_title]
    mov edx, 80
    mov r8d, 2
    mov r9d, 0x00FFFFFF
    call draw_text_center
    mov dword [rsp + 32], 0          ; the post ends at the Done button (this
    mov dword [rsp + 40], 0          ; screen is 180 GUI px high, not 240)
    mov dword [rsp + 48], SIGN_W
    mov dword [rsp + 56], (DONE_Y - SIGN_Y) / 2
    lea rcx, [uiart_sign]
    mov edx, SIGN_X
    mov r8d, SIGN_Y
    mov r9d, 2
    call ui_blit
    call GetTickCount
    xor edx, edx
    mov ecx, BLINK_MS
    div ecx
    and eax, 1
    xor eax, 1
    mov LV(0), eax

    xor ebx, ebx                     ; line
.line:
    mov eax, ebx
    shl eax, 4
    lea rsi, [se_rows]
    add rsi, rax                     ; its text
    cmp ebx, [se_line]
    jne .shown
    cmp dword LV(0), 0
    je .shown
    lea rdi, [se_shown]
    mov word [rdi], '> '
    add rdi, 2
.copy:
    mov al, [rsi]
    test al, al
    jz .marked
    mov [rdi], al
    inc rsi
    inc rdi
    jmp .copy
.marked:
    mov word [rdi], ' <'
    mov byte [rdi + 2], 0
    lea rsi, [se_shown]
.shown:
    mov rcx, rsi
    mov edx, 1
    call text_width
    shr eax, 1
    mov edx, SCR_W / 4               ; centred on a whole GUI px
    sub edx, eax
    add edx, edx
    mov rcx, rsi
    imul r8d, ebx, TEXT_STEP
    add r8d, TEXT_Y
    mov r9d, 2
    mov dword [rsp + 32], 0
    call draw_text_plain
    inc ebx
    cmp ebx, LINES
    jb .line

    mov ecx, [mouse_x]
    mov edx, [mouse_y]
    call se_on_done
    mov ebx, eax
    mov ecx, DONE_X
    mov edx, DONE_Y
    mov r8d, DONE_W
    mov r9d, DONE_H
    lea eax, [rbx + 1]               ; on, or hovered
    mov [rsp + 32], eax
    call ui_button
    lea rcx, [s_done]
    mov edx, DONE_Y + 12
    mov r8d, 2
    mov r9d, 0x00E0E0E0
    mov eax, 0x00FFFFA0
    test ebx, ebx
    cmovnz r9d, eax
    call draw_text_center
    PROC_END
