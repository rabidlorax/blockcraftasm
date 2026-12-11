; Blockcraft ASM - entry point, window, input routing and main loop.
; Owner: P25 PLATFORM.
;
; The program opens on the title screen (no world is loaded behind it) and
; saves the world on the way out: closing the window, "Quit game" and Windows
; shutting down (WM_ENDSESSION).
;
; Opening or making a world takes seconds on this one thread. plat_load_hook
; (chunks_load_hook) is called all the way through: it draws the loading
; screen and takes the messages, so the window keeps answering. Meanwhile
; (plat_loading) keys and clicks are dropped and closing waits for the end.
;
; Keys: while a screen is open, keys go to it and never into keys[] or
; pressed[] (but Enter and Space still make an edge on the death screen, for
; player.asm). F11 toggles borderless fullscreen anywhere; F7 (playing)
; writes an isometric picture (isoshot.asm); keybind[7] (playing) cycles the
; four render distances.
;
; The tests drive wndproc directly with hwnd = 0, or with a message-only
; window that is never shown. The mouse is only ever grabbed by a window
; that is visible and in the foreground, so a test can never take it.
%include "common.inc"

extern GetModuleHandleA, RegisterClassExA, AdjustWindowRect, CreateWindowExA
extern DefWindowProcA, PeekMessageA, DispatchMessageA, PostQuitMessage
extern DestroyWindow, LoadCursorA, GetClientRect, ClientToScreen, ClipCursor
extern SetCursorPos, GetCursorPos, ShowCursor, SetCapture, ReleaseCapture
extern IsIconic, GetDC, SetProcessDPIAware, SetStretchBltMode
extern ExitProcess, QueryPerformanceCounter, QueryPerformanceFrequency
extern Sleep, timeBeginPeriod, timeEndPeriod, WaitMessage, TranslateMessage
extern IsWindowVisible, GetForegroundWindow, GetWindowLongPtrA
extern SetWindowLongPtrA, GetWindowPlacement, SetWindowPlacement, SetWindowPos
extern MonitorFromWindow, GetMonitorInfoA, GetTickCount

global start, wndproc, apply_mouse, input_capture_mouse, input_release_mouse
global game_startup, present_frame, present_to
global pres_x, pres_y, pres_w, pres_h
; for the tests (main_test.asm)
global plat_boot, plat_save_world, plat_toggle_fullscreen, plat_fullscreen
global plat_fit, plat_frame_delay, plat_limit_frame
global plat_load_hook, plat_loading, plat_load_stamp, plat_focus_lost

%define WS_OVERLAPPEDWINDOW 0x00CF0000
%define WS_VISIBLE          0x10000000
%define CW_USEDEFAULT       0x80000000
%define SRCCOPY             0x00CC0020
%define BLACKNESS           0x00000042

%define WM_MOVE             0x0003
%define WM_ENDSESSION       0x0016
%define WM_SYSCHAR          0x0106
%define WM_SYSCOMMAND       0x0112
%define SC_KEYMENU          0xF100
%define VK_F4               0x73

%define GWL_STYLE           -16
%define SWP_NOSIZE          0x0001
%define SWP_NOMOVE          0x0002
%define SWP_NOZORDER        0x0004
%define SWP_NOACTIVATE      0x0010
%define SWP_FRAMECHANGED    0x0020
%define SWP_NOOWNERZORDER   0x0200
%define MONITOR_NEAREST     2
%define PLACEMENT_BYTES     44
%define MONITORINFO_BYTES   40

%define KB_DISTANCE         7            ; index into keybind
%define LOAD_REDRAW_MS      33           ; the loading screen, 30 a second
%define LOAD_GAP_MS         500          ; no call for this long: a new load
%define FRAME_CAP           60           ; frames a second with "Limit framerate"

section .rdata align=16
class_name:     db "BlockcraftAsmWindow", 0
window_title:   db "Blockcraft ASM", 0
f_max_dt:       dd 0.1
f_half:         dd 0.5
f_sens:         dd 0.0023
f_pitch_max:    dd 1.55
f_pitch_min:    dd -1.55
f_cloud_speed:  dd 0.8

section .bss
alignb 16
pause_frame:    resd SCR_W * SCR_H       ; the world behind a pausing screen
center_x:       resd 1
center_y:       resd 1
pause_drawn:    resd 1
pres_x:         resd 1                   ; where the picture sits in the client
pres_y:         resd 1
pres_w:         resd 1
pres_h:         resd 1
seen_options:   resd 1                   ; what pause_frame was drawn with
plat_fullscreen: resd 1
plat_loading:   resd 1                   ; messages come from a load under way
plat_focus_lost: resd 1                  ; focus went away during one
plat_load_stamp: resd 1                  ; when the hook was last called
load_drawn:     resd 1                   ; when the screen was last drawn
load_best:      resd 1                   ; thousandths shown (never goes back)
saved_place:    resb PLACEMENT_BYTES     ; the window before fullscreen
alignb 8
saved_style:    resq 1
seen_screen:    resq 1
hdc:            resq 1

section .text

; everything the program needs before a world or a test runs
game_startup:
    PROC_BEGIN
    call save_init
    call blk_rebuild
    call hooks_init_run              ; packages install callbacks, paint art
    call blk_rebuild
    call render_init
    call chunks_init
    PROC_END

; ================================================================ entry point
start:
    PROC_BEGIN 16
    call crash_init                  ; before anything that could crash
    call SetProcessDPIAware
    call game_startup
    call parse_command_line          ; test modes exit from inside
    call plat_boot                   ; before the window: nothing can pause it
    call create_window
    lea rax, [plat_load_hook]        ; only now: tests and --shot have none
    mov [chunks_load_hook], rax
    call main_loop
    call input_release_mouse
    call plat_save_world
    xor ecx, ecx
    call ExitProcess

; the program begins on the title screen
plat_boot:
    sub rsp, 40
    lea rcx, [screen_title]
    call ui_open
    add rsp, 40
    ret

; put the grids and the held stack back and write the world, if one is held
; (without one no world is written), and the settings: the window may be closed
; over the Options screen. A world still being made is not written: it would
; come back without its spawn. eax = 1 if the world was written
plat_save_world:
    PROC_BEGIN
    call options_save
    xor eax, eax
    cmp dword [game_creating], 0
    jne .done
    call containers_flush
    call game_save
.done:
    PROC_END

; ================================================================ loading
; chunks_load_hook: ecx chunks of edx are done (edx = 0: searching). Takes the
; messages that wait, and draws the screen at most 30 times a second
plat_load_hook:
    PROC_BEGIN 48                    ; MSG
    mov r12d, ecx
    mov r13d, edx
    call GetTickCount
    mov ebx, eax                     ; now
    xor esi, esi                     ; 1: the first call of a load
    sub eax, [plat_load_stamp]
    cmp eax, LOAD_GAP_MS
    jbe .same
    mov dword [load_best], -1
    mov esi, 1
.same:
    mov [plat_load_stamp], ebx
    mov eax, -1
    test r13d, r13d
    jz .counted
    imul eax, r12d, 1000
    xor edx, edx
    div r13d
.counted:
    cmp eax, [load_best]
    jle .pumping
    mov [load_best], eax
.pumping:
    cmp qword [hwnd], 0
    je .draw
    mov dword [plat_loading], 1
.pump:
    lea rcx, LV(0)
    xor edx, edx
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp + 32], 1          ; PM_REMOVE
    call PeekMessageA
    test eax, eax
    jz .pumped
    lea rcx, LV(0)
    call TranslateMessage
    lea rcx, LV(0)
    call DispatchMessageA
    jmp .pump
.pumped:
    mov dword [plat_loading], 0
.draw:
    test esi, esi                    ; the first and the finished picture
    jnz .now                         ; are always drawn
    test r13d, r13d
    jz .timed
    cmp r12d, r13d
    je .now
.timed:
    mov eax, ebx
    sub eax, [load_drawn]
    cmp eax, LOAD_REDRAW_MS
    jb .done
.now:
    mov [load_drawn], ebx
    mov ecx, [load_best]
    mov edx, [game_creating]
    mov r8d, [quit_flag]
    call menu_loading
    cmp qword [hwnd], 0
    je .done
    call present_frame
.done:
    PROC_END

; ================================================================ window
create_window:
    PROC_BEGIN 128
    xor ecx, ecx
    call GetModuleHandleA
    mov rbx, rax
    lea rdi, LV(0)
    mov ecx, 80 / 8
    xor eax, eax
    rep stosq
    mov dword LV(0), 80
    mov dword LV(4), 0x0023
    lea rax, [wndproc]
    mov LV(8), rax
    mov LV(24), rbx
    xor ecx, ecx
    mov edx, 32512
    call LoadCursorA
    mov LV(40), rax
    lea rax, [class_name]
    mov LV(64), rax
    lea rcx, LV(0)
    call RegisterClassExA
    mov dword LV(96), 0
    mov dword LV(100), 0
    mov dword LV(104), CLIENT_W
    mov dword LV(108), CLIENT_H
    lea rcx, LV(96)
    mov edx, WS_OVERLAPPEDWINDOW
    xor r8d, r8d
    call AdjustWindowRect
    xor ecx, ecx
    lea rdx, [class_name]
    lea r8, [window_title]
    mov r9d, WS_OVERLAPPEDWINDOW | WS_VISIBLE
    mov dword [rsp + 32], CW_USEDEFAULT
    mov dword [rsp + 40], CW_USEDEFAULT
    mov eax, LV(104)
    sub eax, LV(96)
    mov [rsp + 48], eax
    mov eax, LV(108)
    sub eax, LV(100)
    mov [rsp + 56], eax
    mov qword [rsp + 64], 0
    mov qword [rsp + 72], 0
    mov [rsp + 80], rbx
    mov qword [rsp + 88], 0
    call CreateWindowExA
    mov [hwnd], rax
    test rax, rax
    jnz .ok
    mov ecx, 1
    call ExitProcess
.ok:
    mov rcx, rax
    call GetDC
    mov [hdc], rax
    mov rcx, rax
    mov edx, 3
    call SetStretchBltMode
    PROC_END

; borderless fullscreen on the window's monitor, and back to where it was
plat_toggle_fullscreen:
    PROC_BEGIN 64                    ; 0 MONITORINFO
    cmp qword [hwnd], 0
    je .done
    cmp dword [plat_fullscreen], 0
    jne .back
    mov rcx, [hwnd]
    mov edx, GWL_STYLE
    call GetWindowLongPtrA
    mov [saved_style], rax
    mov dword [saved_place], PLACEMENT_BYTES
    mov rcx, [hwnd]
    lea rdx, [saved_place]
    call GetWindowPlacement
    test eax, eax
    jz .done
    mov rcx, [hwnd]
    mov edx, MONITOR_NEAREST
    call MonitorFromWindow
    mov rcx, rax
    mov dword LV(0), MONITORINFO_BYTES
    lea rdx, LV(0)
    call GetMonitorInfoA
    test eax, eax
    jz .done
    mov rcx, [hwnd]
    mov edx, GWL_STYLE
    mov r8, [saved_style]
    and r8, ~WS_OVERLAPPEDWINDOW
    call SetWindowLongPtrA
    mov rcx, [hwnd]
    xor edx, edx                     ; HWND_TOP
    mov r8d, LV(4)                   ; the monitor's left, top
    mov r9d, LV(8)
    mov eax, LV(12)
    sub eax, r8d
    mov [rsp + 32], eax              ; width
    mov eax, LV(16)
    sub eax, r9d
    mov [rsp + 40], eax              ; height
    mov dword [rsp + 48], SWP_NOOWNERZORDER | SWP_FRAMECHANGED | SWP_NOACTIVATE
    call SetWindowPos
    mov dword [plat_fullscreen], 1
    jmp .changed
.back:
    mov rcx, [hwnd]
    mov edx, GWL_STYLE
    mov r8, [saved_style]
    call SetWindowLongPtrA
    mov rcx, [hwnd]
    call IsWindowVisible
    test eax, eax
    jnz .place
    mov dword [saved_place + 8], 0   ; SW_HIDE: a hidden window stays hidden
.place:
    mov rcx, [hwnd]
    lea rdx, [saved_place]
    call SetWindowPlacement
    mov rcx, [hwnd]
    xor edx, edx
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp + 32], 0
    mov dword [rsp + 40], 0
    mov dword [rsp + 48], SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER | SWP_FRAMECHANGED | SWP_NOACTIVATE
    call SetWindowPos
    mov dword [plat_fullscreen], 0
.changed:
    mov dword [pause_drawn], 0
    call plat_regrab
.done:
    PROC_END

; client coordinates in r15 (lParam) -> ecx, edx framebuffer pixels
to_frame_coords:
    movsx eax, r15w
    sub eax, [pres_x]
    imul eax, eax, SCR_W
    mov ecx, [pres_w]
    test ecx, ecx
    jz .zero
    cdq
    idiv ecx
    mov r8d, eax
    mov eax, r15d
    sar eax, 16
    sub eax, [pres_y]
    imul eax, eax, SCR_H
    mov ecx, [pres_h]
    test ecx, ecx
    jz .zero
    cdq
    idiv ecx
    mov edx, eax
    mov ecx, r8d
    ret
.zero:
    xor ecx, ecx
    xor edx, edx
    ret

; LRESULT wndproc(HWND rcx, UINT edx, WPARAM r8, LPARAM r9)
wndproc:
    PROC_BEGIN 16
    mov r12, rcx
    mov r13d, edx
    mov r14, r8
    mov r15, r9
    cmp dword [plat_loading], 0
    jne .loading
.normal:
    cmp edx, WM_KEYDOWN
    je .keydown
    cmp edx, WM_KEYUP
    je .keyup
    cmp edx, WM_SYSKEYDOWN
    je .syskeydown
    cmp edx, WM_SYSKEYUP
    je .keyup                        ; and no menu mode for Alt or F10
    cmp edx, WM_SYSCHAR
    je .zero                         ; no beep for Alt + a key
    cmp edx, WM_SYSCOMMAND
    je .syscommand
    cmp edx, WM_CHAR
    je .char
    cmp edx, WM_MOUSEMOVE
    je .move
    cmp edx, WM_LBUTTONDOWN
    je .ldown
    cmp edx, WM_LBUTTONUP
    je .lup
    cmp edx, WM_RBUTTONDOWN
    je .rdown
    cmp edx, WM_RBUTTONUP
    je .rup
    cmp edx, WM_MBUTTONDOWN
    je .mdown
    cmp edx, WM_MOUSEWHEEL
    je .wheel
    cmp edx, WM_KILLFOCUS
    je .killfocus
    cmp edx, WM_SIZE
    je .moved
    cmp edx, WM_MOVE
    je .moved
    cmp edx, WM_ENDSESSION
    je .endsession
    cmp edx, WM_ERASEBKGND
    je .one
    cmp edx, WM_CLOSE
    je .close
    cmp edx, WM_DESTROY
    je .destroy
.default:
    mov rcx, r12
    mov edx, r13d
    mov r8, r14
    mov r9, r15
    call DefWindowProcA
    jmp .ret

; a world is loading: nothing reaches the game or the menus (a click would
; open a world again from inside this one), and closing waits
.loading:
    cmp edx, WM_CLOSE
    je .load_close
    cmp edx, WM_KILLFOCUS
    je .load_unfocus
    lea eax, [rdx - WM_KEYDOWN]
    cmp eax, WM_SYSCHAR - WM_KEYDOWN
    ja .load_not_key
    cmp edx, WM_KEYUP                ; a key let go must not stay held
    je .load_keyup
    cmp edx, WM_SYSKEYUP
    je .load_keyup
    cmp edx, WM_SYSKEYDOWN
    jne .zero
    cmp r14d, VK_F4
    je .default                      ; Alt + F4: WM_CLOSE, which waits
    jmp .zero
.load_keyup:
    mov eax, r14d
    and eax, 255
    lea rcx, [keys]
    mov byte [rcx + rax], 0
    jmp .zero
.load_not_key:
    lea eax, [rdx - WM_MOUSEMOVE]
    cmp eax, WM_MOUSEWHEEL - WM_MOUSEMOVE
    ja .normal                       ; size, move, end of session, the rest
    cmp edx, WM_LBUTTONUP
    jne .load_not_left
    mov dword [mouse_l], 0
.load_not_left:
    cmp edx, WM_RBUTTONUP
    jne .zero
    mov dword [mouse_r], 0
    jmp .zero
.load_unfocus:
    lea rdi, [keys]
    xor eax, eax
    mov ecx, 256
    rep stosb
    mov dword [mouse_l], 0
    mov dword [mouse_r], 0
    mov dword [plat_focus_lost], 1   ; the main loop pauses if it stays away
    call input_release_mouse
    jmp .zero
.load_close:
    mov dword [quit_flag], 1         ; the main loop saves and ends
    jmp .zero

.syskeydown:
    cmp r14d, VK_F4
    je .default                      ; Alt + F4 closes the window
.keydown:
    mov ecx, r14d
    and ecx, 255
    mov edx, r15d
    shr edx, 30
    and edx, 1                       ; auto repeat
    call key_down
    jmp .zero
.keyup:
    mov ecx, r14d
    and ecx, 255
    call key_up
    jmp .zero
.syscommand:
    mov eax, r14d
    and eax, 0xFFF0
    cmp eax, SC_KEYMENU
    je .zero
    jmp .default
.char:
    mov ecx, r14d
    call ui_char
    jmp .zero
.move:
    cmp qword [ui_screen], 0
    je .zero
    call to_frame_coords
    mov [mouse_x], ecx
    mov [mouse_y], edx
    xor r8d, r8d
    xor r9d, r9d
    call ui_mouse
    jmp .zero

%macro UI_BUTTON 2                       ; button, down
    call to_frame_coords
    mov [mouse_x], ecx
    mov [mouse_y], edx
    mov r8d, %1
    mov r9d, %2
    call ui_mouse
%endmacro

.ldown:
    cmp qword [ui_screen], 0
    je .ldown_game
    UI_BUTTON 1, 1
    jmp .zero
.ldown_game:
    cmp dword [captured], 0
    jne .ldown_play
    call input_capture_mouse
    jmp .zero
.ldown_play:
    mov dword [mouse_l], 1
    mov dword [click_l], 1
    jmp .zero
.lup:
    mov dword [mouse_l], 0
    cmp qword [ui_screen], 0
    je .zero
    UI_BUTTON 1, 0
    jmp .zero
.rdown:
    cmp qword [ui_screen], 0
    je .rdown_game
    UI_BUTTON 2, 1
    jmp .zero
.rdown_game:
    cmp dword [captured], 0
    je .zero
    mov dword [mouse_r], 1
    mov dword [click_r], 1
    jmp .zero
.rup:
    mov dword [mouse_r], 0
    cmp qword [ui_screen], 0
    je .zero
    UI_BUTTON 2, 0
    jmp .zero
.mdown:
    cmp qword [ui_screen], 0
    jne .zero
    cmp dword [captured], 0
    je .zero
    mov dword [click_m], 1
    jmp .zero
.wheel:
    cmp qword [ui_screen], 0
    jne .zero
    cmp dword [captured], 0
    je .zero
    mov rax, r14
    shr eax, 16
    movsx eax, ax
    test eax, eax
    jz .zero
    mov ecx, 1                       ; wheel down: next slot
    js .wheel_apply
    mov ecx, INV_HOTBAR - 1          ; wheel up: previous slot
.wheel_apply:
    mov eax, [slot]
    add eax, ecx
    xor edx, edx
    mov ecx, INV_HOTBAR
    div ecx
    mov [slot], edx
    mov dword [name_timer], __float32__(2.0)
    jmp .zero

.killfocus:
    lea rdi, [keys]
    xor eax, eax
    mov ecx, 256
    rep stosb
    mov dword [mouse_l], 0
    mov dword [mouse_r], 0
    cmp qword [ui_screen], 0
    jne .zero
    lea rcx, [screen_pause]
    call ui_open
    jmp .zero
.moved:
    mov dword [pause_drawn], 0
    call plat_regrab
    jmp .default
.endsession:                         ; shutting down: no WM_CLOSE will come
    test r14, r14
    jz .zero
    call plat_save_world
    jmp .zero
.close:
    call input_release_mouse
    call present_wait                ; nothing may be drawing into it
    mov rcx, r12
    call DestroyWindow
    jmp .zero
.destroy:
    mov dword [quit_flag], 1
    xor ecx, ecx
    call PostQuitMessage
    jmp .zero
.one:
    mov eax, 1
    jmp .ret
.zero:
    xor eax, eax
.ret:
    PROC_END

; ================================================================ keys
; virtual key ecx went down; edx = 1 if it repeats by being held
key_down:
    PROC_BEGIN
    mov ebx, ecx
    mov esi, edx
    cmp ebx, VK_F11
    jne .not_full
    test esi, esi
    jnz .done
    call plat_toggle_fullscreen
    jmp .done
.not_full:
    cmp qword [ui_screen], 0
    jne .screen
    ; ---------------- playing
    lea rax, [keys]
    mov byte [rax + rbx], 1
    test esi, esi
    jnz .done
    lea rax, [pressed]
    mov byte [rax + rbx], 1
    cmp ebx, VK_ESCAPE
    jne .not_pause
    lea rcx, [screen_pause]
    call ui_open
    jmp .done
.not_pause:
    cmp ebx, VK_F7
    jne .not_picture
    call iso_screenshot
    jmp .done
.not_picture:
    movzx eax, byte [keybind + KB_DISTANCE]
    cmp ebx, eax
    jne .done
    mov ecx, [opt_render]
    inc ecx
    and ecx, 3
    call render_set_distance
    call options_save
    jmp .done
    ; ---------------- a screen is open: nothing reaches the game
.screen:
    test esi, esi
    jnz .done
    lea rax, [screen_death]          ; player.asm respawns on Enter or Space
    cmp [ui_screen], rax
    jne .to_screen
    cmp ebx, VK_RETURN
    je .edge
    cmp ebx, VK_SPACE
    jne .to_screen
.edge:
    lea rax, [pressed]
    mov byte [rax + rbx], 1
.to_screen:
    mov ecx, ebx
    mov edx, 1
    call ui_key
.done:
    PROC_END

; virtual key ecx came up
key_up:
    PROC_BEGIN
    mov ebx, ecx
    lea rax, [keys]
    mov byte [rax + rbx], 0
    cmp qword [ui_screen], 0
    je .done
    mov ecx, ebx
    xor edx, edx
    call ui_key
.done:
    PROC_END

; ================================================================ mouse grab
; eax = 1 if our window is shown and is the one the user is working in
plat_active:
    sub rsp, 40
    mov rcx, [hwnd]
    call IsWindowVisible
    test eax, eax
    jz .done
    call GetForegroundWindow
    cmp rax, [hwnd]
    sete al
    movzx eax, al
.done:
    add rsp, 40
    ret

; hold the pointer inside the window and put it in the middle
plat_grab:
    PROC_BEGIN 32
    mov rcx, [hwnd]
    lea rdx, LV(0)
    call GetClientRect
    mov rcx, [hwnd]
    lea rdx, LV(0)
    call ClientToScreen
    mov rcx, [hwnd]
    lea rdx, LV(8)
    call ClientToScreen
    mov eax, LV(0)
    add eax, LV(8)
    sar eax, 1
    mov [center_x], eax
    mov eax, LV(4)
    add eax, LV(12)
    sar eax, 1
    mov [center_y], eax
    lea rcx, LV(0)
    call ClipCursor
    mov ecx, [center_x]
    mov edx, [center_y]
    call SetCursorPos
    PROC_END

; the window moved or changed size under a grabbed pointer. A minimised
; window sits far off every screen: the focus loss that follows lets go
plat_regrab:
    sub rsp, 40
    cmp dword [captured], 0
    je .done
    cmp qword [hwnd], 0
    je .done
    mov rcx, [hwnd]
    call IsIconic
    test eax, eax
    jnz .done
    call plat_active
    test eax, eax
    jz .done
    call plat_grab
.done:
    add rsp, 40
    ret

input_capture_mouse:
    PROC_BEGIN
    cmp dword [captured], 0
    jne .done
    cmp qword [hwnd], 0
    jne .window
    mov dword [captured], 1          ; a test: there is no pointer to grab
    jmp .done
.window:
    call plat_active                 ; never take the mouse from another program
    test eax, eax
    jz .done
    mov dword [captured], 1
    call plat_grab
    xor ecx, ecx
    call ShowCursor
    mov rcx, [hwnd]
    call SetCapture
.done:
    PROC_END

input_release_mouse:
    PROC_BEGIN
    cmp dword [captured], 0
    je .done
    mov dword [captured], 0
    mov dword [mouse_l], 0
    mov dword [mouse_r], 0
    cmp qword [hwnd], 0
    je .done
    xor ecx, ecx
    call ClipCursor
    mov ecx, 1
    call ShowCursor
    call ReleaseCapture
.done:
    PROC_END

mouse_look:
    PROC_BEGIN 16
    lea rcx, LV(0)
    call GetCursorPos
    mov eax, LV(0)
    sub eax, [center_x]
    mov ebx, LV(4)
    sub ebx, [center_y]
    mov ecx, eax
    or ecx, ebx
    jz .done
    mov ecx, eax
    mov edx, ebx
    call apply_mouse
    mov ecx, [center_x]
    mov edx, [center_y]
    call SetCursorPos
.done:
    PROC_END

; turn the view by a mouse movement of (ecx, edx) pixels. leaf
apply_mouse:
    cmp dword [opt_invert], 0
    je .straight
    neg edx
.straight:
    cvtsi2ss xmm0, ecx
    mulss xmm0, [f_sens]
    movss xmm1, [yaw]
    subss xmm1, xmm0
    movss [yaw], xmm1
    cvtsi2ss xmm0, edx
    mulss xmm0, [f_sens]
    movss xmm1, [pitch]
    subss xmm1, xmm0
    minss xmm1, [f_pitch_max]
    maxss xmm1, [f_pitch_min]
    movss [pitch], xmm1
    ret

; ================================================================ presentation
; place the 16:9 picture in a client area of ecx x edx pixels, as large as it
; fits, centred. leaf: rax rcx rdx r8-r11
plat_fit:
    xor eax, eax
    mov [pres_x], eax
    mov [pres_y], eax
    mov [pres_w], eax
    mov [pres_h], eax
    test ecx, ecx
    jz .done
    test edx, edx
    jz .done
    mov r8d, ecx                     ; client width, height
    mov r9d, edx
    mov r10d, ecx                    ; picture width
    mov eax, ecx
    imul eax, eax, SCR_H
    xor edx, edx
    mov r11d, SCR_W
    div r11d
    mov r11d, eax                    ; picture height
    cmp eax, r9d
    jbe .fit
    mov r11d, r9d
    mov eax, r9d
    imul eax, eax, SCR_W
    xor edx, edx
    mov r10d, SCR_H
    div r10d
    mov r10d, eax
.fit:
    mov [pres_w], r10d
    mov [pres_h], r11d
    mov eax, r8d
    sub eax, r10d
    shr eax, 1
    mov [pres_x], eax
    mov eax, r9d
    sub eax, r11d
    shr eax, 1
    mov [pres_y], eax
.done:
    ret

present_frame:
    PROC_BEGIN 16
    mov rcx, [hwnd]
    lea rdx, LV(0)
    call GetClientRect
    mov rcx, [hdc]
    mov edx, LV(8)
    mov r8d, LV(12)
    call present_to
    PROC_END

; draw framebuf into the device context rcx, whose area is edx x r8d pixels:
; the enlarging and the copying happen on present.asm's thread
present_to:
    jmp present_submit

; ================================================================ frame limit
; rcx = counter ticks since the frame began, rdx = ticks a second. eax = -1
; the frame has had its time, 0 yield (under about 2 ms to go), 1 sleep a
; millisecond. leaf: rax rcx rdx r8 r9
plat_frame_delay:
    mov r9, rdx
    mov rax, rdx
    xor edx, edx
    mov r8d, FRAME_CAP
    div r8
    sub rax, rcx
    jle .reached
    shr r9, 9
    cmp rax, r9
    jle .yield
    mov eax, 1
    ret
.yield:
    xor eax, eax
    ret
.reached:
    mov eax, -1
    ret

; with "Limit framerate" on, wait out the frame that began at counter rcx
; (rdx = ticks a second). eax = times it slept
plat_limit_frame:
    PROC_BEGIN 16
    mov r12, rcx
    mov r13, rdx
    xor ebx, ebx
    cmp dword [opt_limit_fps], 0
    je .done
.again:
    lea rcx, LV(0)
    call QueryPerformanceCounter
    mov rcx, LV(0)
    sub rcx, r12
    mov rdx, r13
    call plat_frame_delay
    test eax, eax
    js .done
    mov ecx, eax
    call Sleep
    inc ebx
    jmp .again
.done:
    mov eax, ebx
    PROC_END

; ================================================================ main loop
; forget pause_frame if another screen is on top or a picture option changed
plat_check_scene:
    mov rax, [ui_screen]
    mov ecx, [opt_fancy]
    shl ecx, 4
    or ecx, [opt_render]
    mov edx, [opt_anaglyph]
    shl edx, 8
    or ecx, edx
    cmp rax, [seen_screen]
    jne .changed
    cmp ecx, [seen_options]
    je .done
.changed:
    mov [seen_screen], rax
    mov [seen_options], ecx
    mov dword [pause_drawn], 0
.done:
    ret

; locals: MSG 0..47, now 48, last 56, freq 64, frame start 72,
;         frame count 80, fps timer 84, dt 88
main_loop:
    PROC_BEGIN 112
    lea rcx, LV(64)
    call QueryPerformanceFrequency
    lea rcx, LV(56)
    call QueryPerformanceCounter
    mov dword LV(80), 0
    mov dword LV(84), 0
    mov ecx, 1
    call timeBeginPeriod
.frame:
.pump:
    lea rcx, LV(0)
    xor edx, edx
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp + 32], 1
    call PeekMessageA
    test eax, eax
    jz .pumped
    lea rcx, LV(0)
    call TranslateMessage
    lea rcx, LV(0)
    call DispatchMessageA
    jmp .pump
.pumped:
    cmp dword [quit_flag], 0
    jne .done
    cmp dword [plat_focus_lost], 0
    je .focus_seen
    mov dword [plat_focus_lost], 0
    cmp qword [ui_screen], 0
    jne .focus_seen
    call plat_active
    test eax, eax
    jnz .focus_seen                  ; back already
    lea rcx, [screen_pause]
    call ui_open
.focus_seen:
    lea rcx, LV(48)
    call QueryPerformanceCounter
    mov rax, LV(48)
    mov LV(72), rax
    mov rcx, rax
    sub rax, LV(56)
    mov LV(56), rcx
    cvtsi2ss xmm0, rax
    cvtsi2ss xmm1, qword LV(64)
    divss xmm0, xmm1
    minss xmm0, [f_max_dt]
    movss LV(88), xmm0
    mov rcx, [hwnd]
    call IsIconic
    test eax, eax
    jz .visible
    mov ecx, 50
    call Sleep
    jmp .frame
.visible:
    inc dword LV(80)
    movss xmm0, LV(84)
    addss xmm0, LV(88)
    movss LV(84), xmm0
    comiss xmm0, [f_half]
    jb .fps_done
    cvtsi2ss xmm1, dword LV(80)
    divss xmm1, xmm0
    cvtss2si eax, xmm1
    mov [fps_value], eax
    mov dword LV(80), 0
    mov dword LV(84), 0
.fps_done:
    cmp dword [game_paused], 0
    jne .paused
    mov dword [pause_drawn], 0
    cmp qword [ui_screen], 0
    jne .no_look
    cmp dword [captured], 0
    je .no_look
    call mouse_look
.no_look:
    movss xmm0, LV(88)
    mulss xmm0, [f_cloud_speed]
    addss xmm0, [cloud_scroll]
    movss [cloud_scroll], xmm0
    call chunks_update
    movss xmm0, LV(88)
    call update_game
    call render_frame
    jmp .overlay
.paused:
    call clear_edges
    call menu_in_world               ; the title and what opens from it cover
    test eax, eax                    ; everything: no world is drawn behind
    jz .menus
    call plat_check_scene
    cmp dword [pause_drawn], 0
    jne .reuse
    mov dword [pause_drawn], 1
    call render_frame
    lea rdi, [pause_frame]
    lea rsi, [framebuf]
    mov ecx, SCR_W * SCR_H
    rep movsd
    jmp .overlay
.reuse:
    lea rsi, [pause_frame]
    lea rdi, [framebuf]
    mov ecx, SCR_W * SCR_H
    rep movsd
.overlay:
    movss xmm0, LV(88)
    call draw_hud
.menus:
    movss xmm0, LV(88)
    call ui_draw
    call present_frame
    cmp dword [game_paused], 0
    je .limit
    call WaitMessage
    jmp .frame
.limit:
    mov rcx, LV(72)
    mov rdx, LV(64)
    call plat_limit_frame
    jmp .frame
.done:
    call present_wait
    mov ecx, 1
    call timeEndPeriod
    PROC_END
