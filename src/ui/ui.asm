; Blockcraft ASM - screen stack. Owner: ARCH.
; A screen is a SCREEN_SIZE record (SCR_* in structs.inc) living in the
; package that owns it. While a screen is open the mouse is free, input goes
; to the screen, and the game is paused if the screen has SF_PAUSES.
; Main draws: world (if no screen or SF_WORLD), HUD, then ui_draw.
%include "common.inc"

global ui_open, ui_close, ui_close_all, ui_draw, ui_key, ui_char, ui_mouse

section .text

; open screen rcx on top of the stack
ui_open:
    PROC_BEGIN
    mov rbx, rcx
    mov eax, [ui_depth]
    cmp eax, 8
    jae .done
    lea rcx, [ui_stack]
    mov [rcx + rax * 8], rbx
    inc dword [ui_depth]
    mov [ui_screen], rbx
    call input_release_mouse
    call ui_update_pause
    mov rax, [rbx + SCR_OPEN]
    test rax, rax
    jz .done
    call rax
.done:
    PROC_END

; close the top screen; when none is left the game resumes
ui_close:
    PROC_BEGIN
    mov eax, [ui_depth]
    test eax, eax
    jz .done
    mov rbx, [ui_screen]
    dec eax
    mov [ui_depth], eax
    xor ecx, ecx
    test eax, eax
    jz .top
    lea rcx, [ui_stack]
    mov rcx, [rcx + rax * 8 - 8]
.top:
    mov [ui_screen], rcx
    mov rax, [rbx + SCR_CLOSE]
    test rax, rax
    jz .closed
    call rax
.closed:
    call ui_update_pause
    cmp qword [ui_screen], 0
    jne .done
    call input_capture_mouse
.done:
    PROC_END

ui_close_all:
    PROC_BEGIN
.loop:
    cmp dword [ui_depth], 0
    je .done
    call ui_close
    jmp .loop
.done:
    PROC_END

; game_paused = any open screen has SF_PAUSES
ui_update_pause:
    xor edx, edx
    mov ecx, [ui_depth]
    lea r8, [ui_stack]
.loop:
    test ecx, ecx
    jz .done
    dec ecx
    mov rax, [r8 + rcx * 8]
    test dword [rax + SCR_FLAGS], SF_PAUSES
    jz .loop
    mov edx, 1
.done:
    mov [game_paused], edx
    ret

; draw the top screen (xmm0 = frame seconds)
ui_draw:
    mov rax, [ui_screen]
    test rax, rax
    jz .none
    mov rax, [rax + SCR_DRAW]
    test rax, rax
    jz .none
    jmp rax
.none:
    ret

; pass a key (ecx = vk, edx = 1 down / 0 up) to the top screen; eax = 1 if
; a screen took it
ui_key:
    mov rax, [ui_screen]
    test rax, rax
    jz .none
    mov rax, [rax + SCR_KEY]
    test rax, rax
    jz .taken
    sub rsp, 40
    call rax
    add rsp, 40
.taken:
    mov eax, 1
    ret
.none:
    xor eax, eax
    ret

; pass a typed character (ecx) to the top screen
ui_char:
    mov rax, [ui_screen]
    test rax, rax
    jz .none
    mov rax, [rax + SCR_CHAR]
    test rax, rax
    jz .none
    jmp rax
.none:
    ret

; pass the mouse (ecx x, edx y in framebuffer pixels, r8d button 0 move /
; 1 left / 2 right / 3 middle, r9d 1 down / 0 up) to the top screen
ui_mouse:
    mov rax, [ui_screen]
    test rax, rax
    jz .none
    mov rax, [rax + SCR_MOUSE]
    test rax, rax
    jz .none
    jmp rax
.none:
    ret
