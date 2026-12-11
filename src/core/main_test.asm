; Blockcraft ASM - tests of the platform layer (main.asm, isoshot.asm).
; Owner: P25 PLATFORM. No window is ever shown: messages go to wndproc
; directly with hwnd = 0, and the fullscreen test works on a message-only
; window, which has no place on any screen.
; World files are only ever those of slot 0 (_selftest). The F7 test leaves
; build\p25_iso\blockcraft_iso_0001.bmp for a look.
%include "testlib.inc"
%include "ui/menus.inc"

extern CreateFileA, ReadFile, CloseHandle, DeleteFileA, SetFilePointer
extern GetFileSize, CreateWindowExA, DestroyWindow, GetWindowRect
extern GetWindowLongPtrA, IsWindowVisible, MonitorFromWindow, GetMonitorInfoA
extern QueryPerformanceCounter, QueryPerformanceFrequency
extern SetWindowLongPtrA, PostMessageA, IsWindow, Sleep
extern CreateCompatibleDC, CreateDIBSection, SelectObject, DeleteDC
extern DeleteObject, StretchDIBits, PatBlt, SetStretchBltMode, GdiFlush
extern GetDC, SetWindowPos

%define TEST_SEED      12345
%define WM_ENDSESSION  0x0016
%define WM_SYSCOMMAND  0x0112
%define SC_KEYMENU     0xF100
%define VK_ALT         0x12
%define REPEATED       0x40000000        ; lParam of a key held down
%define OVERLAPPED     0x00CF0000
%define FLOOR_Y        110

TEST pt_boot,      "platform: the game starts on the title screen"
TEST pt_keys,      "platform: keys stay out of the game while a screen is open"
TEST pt_rebind,    "platform: rebound keys drive the game"
TEST pt_view,      "platform: the view distance key cycles the four distances"
TEST pt_limit,     "platform: frame limit on and off"
TEST pt_letterbox, "platform: the mouse maps into the letterboxed picture"
TEST pt_focus,     "platform: losing focus pauses and lets the keys go"
TEST pt_shutdown,  "platform: Windows shutting down saves the world"
TEST pt_full,      "platform: F11 goes fullscreen and back"
TEST pt_shot,      "platform: F7 writes an isometric picture"
TEST pt_progress,  "platform: opening and making a world report their progress"
TEST pt_screen,    "platform: the loading screen shows how far it is"
TEST pt_answers,   "platform: the window keeps answering while a world is made"
TEST pt_present,   "platform: the enlarged picture is the one GDI would draw"

; a message with its own wParam and lParam
%macro POST 3
    mov edx, %1
    mov r8d, %2
    mov r9d, %3
    call pt_post
%endmacro
; edx = 1 if the screen %1 is on top
%macro ON_TOP 1
    xor edx, edx
    lea rax, [%1]
    cmp [ui_screen], rax
    sete dl
%endmacro
; edx = 1 if the dword %1 equals %2
%macro IS 2
    xor edx, edx
    cmp dword %1, %2
    sete dl
%endmacro
%macro BYTE_IS 2
    xor edx, edx
    cmp byte %1, %2
    sete dl
%endmacro
; edx = 1 if keys[vk] is %2 and pressed[vk] is %3
%macro KEY_STATE 3
    xor edx, edx
    cmp byte [keys + %1], %2
    jne %%no
    cmp byte [pressed + %1], %3
    sete dl
%%no:
%endmacro

section .rdata
pt_static:      db "STATIC", 0
pt_title:       db "bc fullscreen test", 0
pt_dir:         db "build", 0x5C, "p25_iso", 0
pt_first:       db "build", 0x5C, "p25_iso", 0x5C, "blockcraft_iso_0001.bmp", 0
pt_second:      db "build", 0x5C, "p25_iso", 0x5C, "blockcraft_iso_0002.bmp", 0
pt_saved:       db "Saved", 0

section .bss
alignb 16
pt_rect:        resd 4
pt_rect2:       resd 4
pt_info:        resd 10
pt_header:      resb 64
pt_keys_kept:   resq 1
pt_freq:        resq 1
pt_start:       resq 1
pt_now:         resq 1
pt_style:       resq 1
pt_file:        resq 1
pt_proc:        resq 1
pt_calls:       resd 1                   ; loading reports
pt_creating:    resd 1                   ; of them, while a world was made
pt_bad:         resd 1                   ; out of range, or counting backwards
pt_done:        resd 1                   ; the last report
pt_total:       resd 1

section .text

; wndproc(0, edx, r8, r9) -> rax
pt_post:
    sub rsp, 40
    xor ecx, ecx
    call wndproc
    add rsp, 40
    ret

; eax = 1 if the file rcx exists
pt_exists:
    PROC_BEGIN
    mov edx, 0x80000000
    mov r8d, 3
    xor r9d, r9d
    mov dword [rsp + 32], 3          ; OPEN_EXISTING
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .no
    mov rcx, rax
    call CloseHandle
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; read r8d bytes at offset edx of pt_file into rcx
pt_read:
    PROC_BEGIN 16
    mov rbx, rcx
    mov esi, r8d
    mov rcx, [pt_file]
    xor r8d, r8d
    xor r9d, r9d
    call SetFilePointer
    mov rcx, [pt_file]
    mov rdx, rbx
    mov r8d, esi
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call ReadFile
    PROC_END

; eax = pixel (ecx, edx) of the open picture
pt_pixel:
    PROC_BEGIN 16
    imul edx, [iso_width]
    add edx, ecx
    lea edx, [rdx * 4 + 54]
    mov dword LV(0), -1
    lea rcx, LV(0)
    mov r8d, 4
    call pt_read
    mov eax, LV(0)
    PROC_END

; a stone floor at FLOOR_Y, x and z in -7..7, open sky above; origin (0, 0)
pt_floor:
    PROC_BEGIN
    xor ecx, ecx
    mov edx, FLOOR_Y + 1
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov r13d, -7
.z:
    mov r12d, -7
.x:
    mov r14d, FLOOR_Y
.y:
    xor r9d, r9d
    cmp r14d, FLOOR_Y
    jne .set
    mov r9d, B_STONE
.set:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call world_set_raw
    inc r14d
    cmp r14d, WORLD_H
    jb .y
    inc r12d
    cmp r12d, 7
    jle .x
    inc r13d
    cmp r13d, 7
    jle .z
    PROC_END

%macro ON_FLOOR 0
    STAND 0.5, 111.001, 0.5, 0.0, 0.0    ; facing +z
    RUN 30
%endmacro

; ---------------------------------------------------------------- tests
pt_boot:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call plat_boot
    ON_TOP screen_title
    CHECK "platform: the title screen is up"
    IS [game_paused], 1
    mov ebx, edx
    IS [ui_depth], 1
    and ebx, edx
    IS [captured], 0
    and edx, ebx
    CHECK "platform: alone, paused, the mouse free"
    SEND WM_KILLFOCUS, 0
    SEND WM_KEYDOWN, VK_ESCAPE
    SEND WM_KEYUP, VK_ESCAPE
    ON_TOP screen_title
    mov ebx, edx
    IS [ui_depth], 1
    and edx, ebx
    CHECK "platform: neither Esc nor losing focus covers it"
    call ui_close_all
    PROC_END

pt_keys:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call clear_edges
    lea rcx, [screen_inventory]
    call ui_open
    SEND WM_KEYDOWN, 'W'
    POST WM_KEYDOWN, 'W', REPEATED
    KEY_STATE 'W', 0, 0
    CHECK "platform: a key held over the inventory never reaches the game"
    SEND WM_KEYDOWN, '5'
    KEY_STATE '5', 0, 0
    CHECK "platform: nor a number key"
    SEND WM_KEYUP, 'W'
    call ui_close_all
    lea rcx, [screen_pause]
    call ui_open
    SEND WM_KEYDOWN, 'D'
    KEY_STATE 'D', 0, 0
    CHECK "platform: nor a key pressed over the game menu"
    SEND WM_KEYUP, 'D'
    call ui_close_all
    lea rcx, [screen_death]
    call ui_open
    SEND WM_KEYDOWN, VK_SPACE
    KEY_STATE VK_SPACE, 0, 1
    mov ebx, edx
    SEND WM_KEYDOWN, VK_RETURN
    KEY_STATE VK_RETURN, 0, 1
    and ebx, edx
    SEND WM_KEYDOWN, 'W'
    KEY_STATE 'W', 0, 0
    and edx, ebx
    CHECK "platform: only Enter and Space reach the death screen's respawn"
    call ui_close_all
    call clear_edges
    SEND WM_KEYDOWN, 'W'
    KEY_STATE 'W', 1, 1
    CHECK "platform: while playing a key is held and pressed"
    call clear_edges
    POST WM_KEYDOWN, 'W', REPEATED
    KEY_STATE 'W', 1, 0
    CHECK "platform: a repeat holds it without pressing it again"
    lea rcx, [screen_pause]
    call ui_open
    SEND WM_KEYUP, 'W'
    KEY_STATE 'W', 0, 0
    CHECK "platform: a key let go over a screen is released"
    call ui_close_all
    call clear_edges
    PROC_END

pt_rebind:
    PROC_BEGIN 16
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    call pt_floor
    mov rax, [keybind]
    mov [pt_keys_kept], rax
    ; forward on K
    mov byte [keybind + 0], 'K'
    ON_FLOOR
    SEND WM_KEYDOWN, 'W'
    RUN 30
    SEND WM_KEYUP, 'W'
    movss xmm0, [player_z]
    IN_RANGE 0.45, 0.55
    CHECK "platform: the old forward key no longer walks"
    SEND WM_KEYDOWN, 'K'
    RUN 30
    SEND WM_KEYUP, 'K'
    movss xmm0, [player_z]
    IN_RANGE 1.5, 6.0
    CHECK "platform: the new one does"
    ; jump on Alt, which Windows sends as a system key
    mov byte [keybind + 4], VK_ALT
    ON_FLOOR
    POST WM_SYSKEYDOWN, VK_ALT, 0x20000000
    RUN 12
    movss xmm0, [player_y]
    IN_RANGE 111.4, 113.0
    CHECK "platform: a jump bound to Alt jumps"
    POST WM_SYSKEYUP, VK_ALT, 0xE0000000
    BYTE_IS [keys + VK_ALT], 0
    CHECK "platform: and Alt is let go"
    POST WM_SYSCOMMAND, SC_KEYMENU, 0
    xor edx, edx
    test rax, rax
    sete dl
    CHECK "platform: Alt does not open the window menu"
    ; the inventory on B
    mov byte [keybind + 5], 'B'
    call clear_edges
    SEND WM_KEYDOWN, 'B'
    RUN 1
    ON_TOP screen_inventory
    CHECK "platform: a rebound inventory key opens the inventory"
    SEND WM_KEYUP, 'B'
    SEND WM_KEYDOWN, 'B'
    SEND WM_KEYUP, 'B'
    IS [ui_depth], 0
    CHECK "platform: and closes it"
    ; drop on N
    mov byte [keybind + 6], 'N'
    call inv_clear
    mov word [inv_main + ST_ID], B_DIRT
    mov byte [inv_main + ST_COUNT], 3
    mov dword [slot], 0
    call clear_edges
    SEND WM_KEYDOWN, 'N'
    RUN 1
    SEND WM_KEYUP, 'N'
    BYTE_IS [inv_main + ST_COUNT], 2
    CHECK "platform: a rebound drop key drops one"
    mov rax, [pt_keys_kept]
    mov [keybind], rax
    call inv_clear
    call clear_edges
    PROC_END

pt_view:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    mov r12d, [opt_render]
    mov ecx, 1
    call render_set_distance
    mov r13d, [fog_end]
    SEND WM_KEYDOWN, 'F'
    SEND WM_KEYUP, 'F'
    IS [opt_render], 2
    mov ebx, edx
    xor edx, edx
    movd xmm0, r13d
    comiss xmm0, [fog_end]
    seta dl
    and edx, ebx
    CHECK "platform: F goes from Normal to Short, the fog closes in"
    POST WM_KEYDOWN, 'F', REPEATED
    IS [opt_render], 2
    CHECK "platform: holding it does not spin through them"
    SEND WM_KEYDOWN, 'F'
    IS [opt_render], 3
    mov ebx, edx
    SEND WM_KEYDOWN, 'F'
    IS [opt_render], 0
    and ebx, edx
    SEND WM_KEYDOWN, 'F'
    IS [opt_render], 1
    and edx, ebx
    CHECK "platform: then Tiny, Far and Normal again"
    mov byte [keybind + 7], 'V'
    SEND WM_KEYDOWN, 'F'
    IS [opt_render], 1
    mov ebx, edx
    SEND WM_KEYDOWN, 'V'
    IS [opt_render], 2
    and edx, ebx
    CHECK "platform: rebinding moves it to another key"
    lea rcx, [screen_pause]
    call ui_open
    SEND WM_KEYDOWN, 'V'
    IS [opt_render], 2
    CHECK "platform: not while a screen is open"
    call ui_close_all
    mov byte [keybind + 7], 'F'
    mov ecx, r12d
    call render_set_distance
    mov byte [keys + 'F'], 0
    mov byte [keys + 'V'], 0
    call clear_edges
    PROC_END

pt_limit:
    PROC_BEGIN
%macro DELAY 2                           ; ticks gone of 10 MHz, expected
    mov rcx, %1
    mov rdx, 10000000
    call plat_frame_delay
    cmp eax, %2
    sete al
    and bl, al
%endmacro
    mov ebx, 1
    DELAY 0, 1
    DELAY 100000, 1
    DELAY 166000, 0
    DELAY 166666, -1
    DELAY 900000, -1
    mov edx, ebx
    CHECK "platform: sleep, then yield, until a sixtieth has passed"
    mov ebx, [opt_limit_fps]
    lea rcx, [pt_freq]
    call QueryPerformanceFrequency
    mov dword [opt_limit_fps], 1
    lea rcx, [pt_start]
    call QueryPerformanceCounter
    mov rcx, [pt_start]
    mov rdx, [pt_freq]
    call plat_limit_frame
    mov esi, eax
    lea rcx, [pt_now]
    call QueryPerformanceCounter
    mov rax, [pt_now]
    sub rax, [pt_start]
    imul rax, rax, 60
    xor edx, edx
    cmp rax, [pt_freq]
    jl .short
    test esi, esi
    setg dl
.short:
    CHECK "platform: a limited frame lasts its sixtieth of a second"
    mov dword [opt_limit_fps], 0
    mov rcx, [pt_start]
    mov rdx, [pt_freq]
    call plat_limit_frame
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "platform: without the limit nothing waits"
    mov [opt_limit_fps], ebx
    PROC_END

pt_letterbox:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call plat_boot
    mov ecx, 1920                    ; 16:10: bars above and below
    mov edx, 1200
    call plat_fit
    mov ecx, ID_SINGLE
    call menu_find
    mov r12d, ecx                    ; the button's centre in the picture
    mov r13d, edx
    imul eax, r13d, 3
    add eax, 60
    shl eax, 16
    imul ecx, r12d, 3
    or eax, ecx
    mov r9d, eax
    mov edx, WM_LBUTTONDOWN
    mov r8d, 1
    call pt_post
    ON_TOP screen_select
    mov ebx, edx
    IS [mouse_x], r12d
    and ebx, edx
    IS [mouse_y], r13d
    and edx, ebx
    CHECK "platform: a click in a letterboxed window hits its button"
    mov ecx, 1000                    ; square: 1000 x 562 from y 219
    mov edx, 1000
    call plat_fit
    POST WM_MOUSEMOVE, 0, (500 << 16) | 500
    IS [mouse_x], 320
    mov ebx, edx
    IS [mouse_y], 180
    and edx, ebx
    CHECK "platform: the middle is the middle in a square window"
    mov ecx, 2000                    ; wide: bars left and right
    mov edx, 720
    call plat_fit
    POST WM_MOUSEMOVE, 0, (0 << 16) | 360
    IS [mouse_x], 0
    mov ebx, edx
    IS [mouse_y], 0
    and edx, ebx
    CHECK "platform: and the corner follows the side bars"
    xor ecx, ecx
    xor edx, edx
    call plat_fit
    POST WM_MOUSEMOVE, 0, (50 << 16) | 50
    IS [mouse_x], 0
    CHECK "platform: a window without a client area is harmless"
    call ui_close_all
    PROC_END

pt_focus:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call clear_edges
    SEND WM_KEYDOWN, 'W'
    mov dword [mouse_l], 1
    SEND WM_KILLFOCUS, 0
    ON_TOP screen_pause
    mov ebx, edx
    BYTE_IS [keys + 'W'], 0
    and ebx, edx
    IS [mouse_l], 0
    and edx, ebx
    CHECK "platform: losing focus lets go of keys and buttons and pauses"
    SEND WM_KILLFOCUS, 0
    IS [ui_depth], 1
    CHECK "platform: once"
    call ui_close_all
    call clear_edges
    PROC_END

pt_shutdown:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call game_open_world             ; a new world with files
    cvttss2si r12d, [player_x]
    add r12d, [world_origin_x]
    cvttss2si r13d, [player_z]
    add r13d, [world_origin_z]
%macro CHANGE 0                          ; a block, and a stack on the mouse
    SET_BLOCK r12d, 120, r13d, B_GLASS
    call inv_clear
    mov word [inv_cursor + ST_ID], B_DIRT
    mov byte [inv_cursor + ST_COUNT], 7
%endmacro
%macro RELOAD 0
    call save_disable
    call inv_clear
    xor ecx, ecx
    call game_open_world
%endmacro
    CHANGE
    SEND WM_ENDSESSION, 0
    RELOAD
    mov ecx, r12d
    mov edx, 120
    mov r8d, r13d
    call get_block
    xor edx, edx
    cmp eax, B_GLASS
    setne dl
    CHECK "platform: a shutdown that is called off writes nothing"
    CHANGE
    SEND WM_ENDSESSION, 1
    BYTE_IS [inv_cursor + ST_COUNT], 0
    CHECK "platform: shutting down puts the held stack back"
    RELOAD
    mov ecx, r12d
    mov edx, 120
    mov r8d, r13d
    call get_block
    IS eax, B_GLASS
    CHECK "platform: and the world is on disk"
    mov ecx, B_DIRT
    call inv_count
    IS eax, 7
    CHECK "platform: with the inventory"
    call save_disable
    call inv_clear
    xor ecx, ecx
    call save_delete_world
    PROC_END

; eax = 1 if the rectangles at rcx and rdx are the same
pt_same_rect:
    mov rax, [rcx]
    cmp rax, [rdx]
    jne .no
    mov rax, [rcx + 8]
    cmp rax, [rdx + 8]
    jne .no
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; edx = 1 if the window is back as it was before: style, place, not shown
pt_restored:
    PROC_BEGIN
    mov rcx, [hwnd]
    lea rdx, [pt_rect2]
    call GetWindowRect
    lea rcx, [pt_rect]
    lea rdx, [pt_rect2]
    call pt_same_rect
    mov ebx, eax
    mov rcx, [hwnd]
    mov edx, -16
    call GetWindowLongPtrA
    cmp rax, [pt_style]
    sete al
    movzx eax, al
    and ebx, eax
    mov rcx, [hwnd]
    call IsWindowVisible
    test eax, eax
    sete al
    movzx eax, al
    and ebx, eax
    IS [plat_fullscreen], 0
    and edx, ebx
    PROC_END

pt_full:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    mov dword [captured], 0
    ; a message-only window: it can never be seen
    xor ecx, ecx
    lea rdx, [pt_static]
    lea r8, [pt_title]
    mov r9d, OVERLAPPED
    mov dword [rsp + 32], 100
    mov dword [rsp + 40], 120
    mov dword [rsp + 48], 640
    mov dword [rsp + 56], 480
    mov qword [rsp + 64], -3         ; HWND_MESSAGE
    mov qword [rsp + 72], 0
    mov qword [rsp + 80], 0
    mov qword [rsp + 88], 0
    call CreateWindowExA
    mov [hwnd], rax
    xor edx, edx
    test rax, rax
    setnz dl
    CHECK "platform: (the test made its hidden window)"
    cmp qword [hwnd], 0
    je .done
    mov rcx, [hwnd]
    lea rdx, [pt_rect]
    call GetWindowRect
    mov rcx, [hwnd]
    mov edx, -16
    call GetWindowLongPtrA
    mov [pt_style], rax
    mov rcx, [hwnd]
    mov edx, 2
    call MonitorFromWindow
    mov rcx, rax
    mov dword [pt_info], 40
    lea rdx, [pt_info]
    call GetMonitorInfoA

    SEND WM_KEYDOWN, VK_F11
    SEND WM_KEYUP, VK_F11
    mov rcx, [hwnd]
    lea rdx, [pt_rect2]
    call GetWindowRect
    lea rcx, [pt_rect2]
    lea rdx, [pt_info + 4]           ; rcMonitor
    call pt_same_rect
    mov ebx, eax
    IS [plat_fullscreen], 1
    and edx, ebx
    CHECK "platform: F11 covers the whole monitor"
    mov rcx, [hwnd]
    mov edx, -16
    call GetWindowLongPtrA
    xor edx, edx
    test eax, OVERLAPPED
    sete dl
    CHECK "platform: without title bar or borders"
    POST WM_KEYDOWN, VK_F11, REPEATED
    IS [plat_fullscreen], 1
    CHECK "platform: holding F11 does not flicker"
    call input_capture_mouse
    IS [captured], 0
    CHECK "platform: a window nobody sees never takes the mouse"
    SEND WM_KEYDOWN, VK_F11
    call pt_restored
    CHECK "platform: F11 again puts the window back as it was"
    lea rcx, [screen_pause]          ; it works over a screen too
    call ui_open
    SEND WM_KEYDOWN, VK_F11
    IS [plat_fullscreen], 1
    mov ebx, edx
    SEND WM_KEYDOWN, VK_F11
    call pt_restored
    and edx, ebx
    CHECK "platform: and F11 works with a screen open"
    call ui_close_all
    mov rcx, [hwnd]
    call DestroyWindow
    mov qword [hwnd], 0
.done:
    mov dword [plat_fullscreen], 0
    mov dword [captured], 1
    PROC_END

pt_shot:
    PROC_BEGIN 32
    mov ecx, TEST_SEED
    mov edx, 5
    call t_world
    lea rcx, [iso_folder]
    lea rdx, [pt_dir]
    call str_copy
    lea rcx, [pt_first]
    call DeleteFileA
    lea rcx, [pt_second]
    call DeleteFileA
    ; a gold block in the air over the player
    cvttss2si r12d, [player_x]
    add r12d, [world_origin_x]
    cvttss2si r13d, [player_z]
    add r13d, [world_origin_z]
    SET_BLOCK r12d, 120, r13d, B_GOLD_BLOCK
    ; things the picture borrows
    mov dword [sky_darken], 7
    mov dword [target_valid], 1
    mov dword [cam_x], __float32__(123.0)
    mov qword [msg_ptr], 0
    call clear_edges
    SEND WM_KEYDOWN, VK_F7
    lea rcx, [pt_first]
    call pt_exists
    IS eax, 1
    CHECK "platform: F7 writes a picture"
    IS [sky_darken], 7
    mov ebx, edx
    IS [target_valid], 1
    and ebx, edx
    IS [cam_x], __float32__(123.0)
    and edx, ebx
    CHECK "platform: and gives back what it borrowed"
    xor edx, edx
    mov rax, [msg_ptr]
    test rax, rax
    jz .said
    cmp dword [rax], 'Save'
    sete dl
.said:
    CHECK "platform: the player is told"

    lea rcx, [pt_first]
    mov edx, 0x80000000
    mov r8d, 1
    xor r9d, r9d
    mov dword [rsp + 32], 3
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    mov [pt_file], rax
    cmp rax, -1
    je .no_file
    lea rcx, [pt_header]
    xor edx, edx
    mov r8d, 54
    call pt_read
    xor edx, edx
    cmp word [pt_header], 'BM'
    jne .header
    mov eax, [pt_header + 18]
    cmp eax, [iso_width]
    jne .header
    mov eax, [pt_header + 22]
    neg eax
    cmp eax, [iso_height]
    jne .header
    mov rcx, [pt_file]
    mov rdx, 0
    call GetFileSize
    mov ecx, [iso_width]
    imul ecx, [iso_height]
    lea ecx, [rcx * 4 + 54]
    xor edx, edx
    cmp eax, ecx
    sete dl
.header:
    CHECK "platform: it is a BMP of the size it says"
    ; 11 x 11 chunks at about 6 pixels a block, as wide as the diagonal
    mov eax, [iso_width]
    xor edx, edx
    cmp eax, 1400
    jb .wide
    cmp eax, 1700
    setbe dl
.wide:
    CHECK "platform: the loaded square fits about 1600 pixels"
    ; the gold block's top face is where the projection says
    cvtsi2ss xmm0, r12d
    cvtsi2ss xmm1, dword [world_origin_x]
    subss xmm0, xmm1
    mov eax, __float32__(0.5)
    movd xmm3, eax
    addss xmm0, xmm3
    cvtsi2ss xmm2, r13d
    cvtsi2ss xmm1, dword [world_origin_z]
    subss xmm2, xmm1
    addss xmm2, xmm3
    mov eax, __float32__(121.0)
    movd xmm1, eax
    call iso_project
    mov ecx, eax
    call pt_pixel
    mov ecx, eax
    xor edx, edx
    shr ecx, 16
    and ecx, 255                     ; red
    cmp ecx, 160
    jb .gold
    movzx ecx, ah                    ; green
    cmp ecx, 130
    jb .gold
    movzx ecx, al                    ; blue
    cmp ecx, 150
    setb dl
.gold:
    CHECK "platform: a gold block shows where it stands"
    xor ecx, ecx
    xor edx, edx
    call pt_pixel
    IS eax, 0x00101014
    CHECK "platform: nothing in the corner"
    ; most of the diamond is land and water: sample 24 x 24 pixels
    xor r14d, r14d                   ; found
    xor esi, esi
.sample_y:
    xor edi, edi
.sample_x:
    mov eax, edi
    imul eax, [iso_width]
    xor edx, edx
    mov ecx, 24
    div ecx
    mov ebx, eax
    mov eax, esi
    imul eax, [iso_height]
    xor edx, edx
    mov ecx, 24
    div ecx
    mov edx, eax
    mov ecx, ebx
    call pt_pixel
    cmp eax, 0x00101014
    je .empty
    inc r14d
.empty:
    inc edi
    cmp edi, 24
    jb .sample_x
    inc esi
    cmp esi, 24
    jb .sample_y
    xor edx, edx
    cmp r14d, 576 * 2 / 5
    setg dl
    CHECK "platform: the land fills the picture"
    mov rcx, [pt_file]
    call CloseHandle
    jmp .numbers
.no_file:
    xor edx, edx
    CHECK "platform: the picture can be read"
.numbers:
    POST WM_KEYDOWN, VK_F7, REPEATED
    lea rcx, [pt_second]
    call pt_exists
    IS eax, 0
    CHECK "platform: holding F7 writes no second one"
    SEND WM_KEYUP, VK_F7
    lea rcx, [screen_pause]
    call ui_open
    SEND WM_KEYDOWN, VK_F7
    call ui_close_all
    lea rcx, [pt_second]
    call pt_exists
    IS eax, 0
    CHECK "platform: nor does F7 over a screen"
    mov ecx, 1                       ; a smaller one for the number
    mov [load_radius], ecx
    SEND WM_KEYDOWN, VK_F7
    SEND WM_KEYUP, VK_F7
    lea rcx, [pt_second]
    call pt_exists
    IS eax, 1
    CHECK "platform: the next F7 takes the next number"
    lea rcx, [pt_second]
    call DeleteFileA
    mov byte [iso_folder], 0
    mov dword [sky_darken], 0
    mov dword [target_valid], 0
    mov byte [keys + VK_F7], 0
    call clear_edges
    PROC_END

; ---------------------------------------------------------------- loading
%define LOAD_FILL   0x0070C04A
%define LOAD_EMPTY  0x00312D2A
%define BAR_Y       203
%define PIXEL(x)    [framebuf + (BAR_Y * SCR_W + (x)) * 4]

; a loading hook that only takes notes: (ecx done, edx total)
pt_record:
    inc dword [pt_calls]
    cmp dword [game_creating], 0
    je .count
    inc dword [pt_creating]
.count:
    test edx, edx
    jz .done
    cmp ecx, edx
    ja .bad                          ; unsigned: also below 0
    cmp edx, [pt_total]
    jne .keep
    cmp ecx, [pt_done]
    jge .keep
.bad:
    inc dword [pt_bad]
.keep:
    mov [pt_done], ecx
    mov [pt_total], edx
.done:
    ret

pt_notes_clear:
    xor eax, eax
    mov [pt_calls], eax
    mov [pt_creating], eax
    mov [pt_bad], eax
    mov [pt_done], eax
    mov [pt_total], eax
    ret

pt_progress:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    xor ecx, ecx
    call save_delete_world
    call pt_notes_clear
    lea rax, [pt_record]
    mov [chunks_load_hook], rax
    xor ecx, ecx
    call game_open_world             ; a new one
    xor edx, edx
    mov eax, [pt_calls]
    cmp eax, 3
    jl .made
    cmp eax, [pt_creating]
    sete dl
.made:
    CHECK "platform: a world being made reports, and says it is being made"
    mov eax, [pt_done]
    xor edx, edx
    cmp eax, 25                      ; 5 x 5 chunks
    jne .full
    IS [pt_total], 25
.full:
    CHECK "platform: up to all its chunks"
    IS [game_creating], 0
    CHECK "platform: and is made when it returns"
    call game_save
    call pt_notes_clear
    xor ecx, ecx
    call game_open_world             ; the same one again
    xor edx, edx
    cmp eax, 1
    jne .opened
    cmp dword [pt_calls], 2
    jl .opened
    IS [pt_creating], 0
.opened:
    CHECK "platform: opening a world reports too"
    xor edx, edx
    cmp dword [pt_bad], 0
    jne .order
    cmp dword [pt_done], 25
    sete dl
.order:
    CHECK "platform: counting up to the end"
    xor eax, eax
    mov [chunks_load_hook], rax
    call save_disable
    xor ecx, ecx
    call save_delete_world
    PROC_END

pt_screen:
    PROC_BEGIN
    mov dword [plat_load_stamp], 0   ; a load of its own
    mov ecx, 30
    mov edx, 100
    call plat_load_hook
    xor edx, edx
    cmp dword PIXEL(160), LOAD_FILL
    jne .part
    cmp dword PIXEL(500), LOAD_EMPTY
    sete dl
.part:
    CHECK "platform: the bar is filled as far as the load is"
    mov ecx, 100
    mov edx, 100
    call plat_load_hook              ; at once: the end is always drawn
    xor edx, edx
    cmp dword PIXEL(500), LOAD_FILL
    sete dl
    CHECK "platform: and full at the end"
    mov ecx, 40
    call Sleep                       ; so that the next call draws
    mov ecx, 10
    mov edx, 100
    call plat_load_hook              ; the same load: no step back
    xor edx, edx
    cmp dword PIXEL(500), LOAD_FILL
    sete dl
    CHECK "platform: it does not run backwards"
    mov dword [plat_load_stamp], 0
    PROC_END

; post message edx (wParam r8d, lParam r9d) to the test's window
pt_mail:
    sub rsp, 40
    mov rcx, [hwnd]
    call PostMessageA
    add rsp, 40
    ret

pt_answers:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    mov dword [captured], 0
    xor ecx, ecx
    call save_delete_world
    ; a message-only window that answers with the game's own procedure
    xor ecx, ecx
    lea rdx, [pt_static]
    lea r8, [pt_title]
    xor r9d, r9d
    mov dword [rsp + 32], 0
    mov dword [rsp + 40], 0
    mov dword [rsp + 48], 0
    mov dword [rsp + 56], 0
    mov qword [rsp + 64], -3         ; HWND_MESSAGE
    mov qword [rsp + 72], 0
    mov qword [rsp + 80], 0
    mov qword [rsp + 88], 0
    call CreateWindowExA
    mov [hwnd], rax
    xor edx, edx
    test rax, rax
    setnz dl
    CHECK "platform: (the test made its window)"
    cmp qword [hwnd], 0
    je .done
    mov rcx, [hwnd]
    mov edx, -4                      ; GWLP_WNDPROC
    lea r8, [wndproc]
    call SetWindowLongPtrA
    mov [pt_proc], rax
    lea rax, [plat_load_hook]
    mov [chunks_load_hook], rax
    mov dword [plat_load_stamp], 0
    ; as menus_play finds it: Select World still on top
    lea rcx, [screen_select]
    call ui_open
    mov ecx, SCR_W                   ; client pixels = frame pixels
    mov edx, SCR_H
    call plat_fit
    ; what a player does while waiting: Esc, a click on Cancel, another
    ; program, the close button
    mov edx, WM_KEYDOWN
    mov r8d, VK_ESCAPE
    xor r9d, r9d
    call pt_mail
    mov edx, WM_LBUTTONDOWN
    mov r8d, 1
    mov r9d, (323 << 16) | 320
    call pt_mail
    mov edx, WM_KILLFOCUS
    xor r8d, r8d
    xor r9d, r9d
    call pt_mail
    mov edx, WM_CLOSE
    xor r8d, r8d
    xor r9d, r9d
    call pt_mail
    xor ecx, ecx
    call game_open_world
    IS [quit_flag], 1
    CHECK "platform: messages are taken while the world is made"
    mov rcx, [hwnd]
    call IsWindow
    xor edx, edx
    test eax, eax
    setnz dl
    CHECK "platform: closing waits for the end of it"
    IS [ui_depth], 1
    mov ebx, edx
    ON_TOP screen_select
    and edx, ebx
    CHECK "platform: keys and clicks are dropped meanwhile"
    IS [plat_focus_lost], 1
    mov ebx, edx
    IS [plat_loading], 0
    and edx, ebx
    CHECK "platform: a lost focus is remembered for after it"
    mov dword [quit_flag], 0
    ; Windows shutting down halfway through making one writes no half world
    call save_disable
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call save_select_slot
    mov dword [game_creating], 1
    SEND WM_ENDSESSION, 1
    mov dword [game_creating], 0
    xor ecx, ecx
    call save_world_exists
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "platform: a world still being made is not saved"
    xor eax, eax
    mov [chunks_load_hook], rax
    mov rcx, [hwnd]
    mov edx, -4
    mov r8, [pt_proc]
    call SetWindowLongPtrA
    mov rcx, [hwnd]
    call DestroyWindow
    mov qword [hwnd], 0
.done:
    call ui_close_all
    mov dword [plat_focus_lost], 0
    mov dword [captured], 1
    call save_disable
    xor ecx, ecx
    call save_delete_world
    PROC_END

; ---------------------------------------------------------------- presentation
; present.asm enlarges the frame itself, on its own thread. Into off-screen
; pictures of many sizes it has to give what GDI gives: black bars, and the
; frame stretched with COLORONCOLOR
section .rdata align=16
pt_sizes:
    dd 1280, 720,  2560, 1440,  1920, 1200,  1000, 1000,  1366, 768
    dd 1001, 563,  800, 450,  641, 361,  640, 360,  639, 359
    dd 320, 200,  2000, 720,  90, 51,  3000, 1700,  1, 1
pt_sizes_end:

section .bss
alignb 8
pt_dc:          resq 2                   ; ours, GDI's
pt_bmp:         resq 2
pt_old:         resq 2
pt_bits:        resq 2
pt_dib:         resd 11
pt_cw:          resd 1
pt_ch:          resd 1

section .text
; make DIB number ecx of pt_cw x pt_ch pixels, filled with magenta
pt_make:
    PROC_BEGIN
    mov ebx, ecx
    xor ecx, ecx
    call CreateCompatibleDC
    lea rcx, [pt_dc]
    mov [rcx + rbx * 8], rax
    mov dword [pt_dib], 40
    mov eax, [pt_cw]
    mov [pt_dib + 4], eax
    mov eax, [pt_ch]
    neg eax
    mov [pt_dib + 8], eax
    mov dword [pt_dib + 12], 1 | (32 << 16)
    lea rcx, [pt_dc]
    mov rcx, [rcx + rbx * 8]
    lea rdx, [pt_dib]
    xor r8d, r8d
    lea r9, [pt_bits]
    lea r9, [r9 + rbx * 8]
    mov qword [rsp + 32], 0
    mov dword [rsp + 40], 0
    call CreateDIBSection
    lea rcx, [pt_bmp]
    mov [rcx + rbx * 8], rax
    mov rdx, rax
    lea rcx, [pt_dc]
    mov rcx, [rcx + rbx * 8]
    call SelectObject
    lea rcx, [pt_old]
    mov [rcx + rbx * 8], rax
    lea rax, [pt_bits]
    mov rdi, [rax + rbx * 8]
    mov ecx, [pt_cw]
    imul ecx, [pt_ch]
    mov eax, 0x00FF00FF
    rep stosd
    PROC_END

pt_unmake:
    PROC_BEGIN
    mov ebx, ecx
    lea rax, [pt_dc]
    mov rcx, [rax + rbx * 8]
    lea rax, [pt_old]
    mov rdx, [rax + rbx * 8]
    call SelectObject
    lea rax, [pt_bmp]
    mov rcx, [rax + rbx * 8]
    call DeleteObject
    lea rax, [pt_dc]
    mov rcx, [rax + rbx * 8]
    call DeleteDC
    PROC_END

pt_present:
    PROC_BEGIN 16
    ; every pixel of the frame different
    lea rdi, [framebuf]
    xor eax, eax
.fill:
    mov ecx, eax
    imul ecx, ecx, 41
    and ecx, 0x00FFFFFF
    mov [rdi + rax * 4], ecx
    inc eax
    cmp eax, SCR_W * SCR_H
    jb .fill
    xor r15d, r15d                   ; sizes that differ
    lea r14, [pt_sizes]
.size:
    mov eax, [r14]
    mov [pt_cw], eax
    mov eax, [r14 + 4]
    mov [pt_ch], eax
    xor ecx, ecx
    call pt_make
    mov ecx, 1
    call pt_make
    mov rcx, [pt_dc]
    mov edx, [pt_cw]
    mov r8d, [pt_ch]
    call present_to
    call present_wait
    ; the same by GDI
    mov rcx, [pt_dc + 8]
    xor edx, edx
    xor r8d, r8d
    mov r9d, [pt_cw]
    mov eax, [pt_ch]
    mov [rsp + 32], eax
    mov dword [rsp + 40], 0x42       ; BLACKNESS
    call PatBlt
    mov rcx, [pt_dc + 8]
    mov edx, 3                       ; COLORONCOLOR
    call SetStretchBltMode
    mov rcx, [pt_dc + 8]
    mov edx, [pres_x]
    mov r8d, [pres_y]
    mov r9d, [pres_w]
    mov eax, [pres_h]
    mov [rsp + 32], eax
    mov dword [rsp + 40], 0
    mov dword [rsp + 48], 0
    mov dword [rsp + 56], SCR_W
    mov dword [rsp + 64], SCR_H
    lea rax, [framebuf]
    mov [rsp + 72], rax
    lea rax, [pt_frame_bmi]
    mov [rsp + 80], rax
    mov dword [rsp + 88], 0
    mov dword [rsp + 96], 0x00CC0020
    cmp dword [pres_w], 0
    je .drawn
    cmp dword [pres_h], 0
    je .drawn
    call StretchDIBits
.drawn:
    call GdiFlush
    mov rsi, [pt_bits]
    mov rdi, [pt_bits + 8]
    mov ecx, [pt_cw]
    imul ecx, [pt_ch]
    xor edx, edx
.compare:
    mov eax, [rsi + rdx * 4]
    xor eax, [rdi + rdx * 4]
    test eax, 0x00FFFFFF
    jnz .differs
    inc edx
    cmp edx, ecx
    jb .compare
    jmp .compared
.differs:
    inc r15d
    mov ecx, [pt_cw]                 ; say which size
    call t_print_num
.compared:
    xor ecx, ecx
    call pt_unmake
    mov ecx, 1
    call pt_unmake
    add r14, 8
    lea rax, [pt_sizes_end]
    cmp r14, rax
    jb .size
    xor edx, edx
    test r15d, r15d
    sete dl
    CHECK "platform: bars and picture pixel for pixel, at fifteen sizes"
    ; a window that changes size and goes away under the drawing thread (a
    ; message-only one: it can never be seen). A deadlock here would hang
    xor ecx, ecx
    lea rdx, [pt_static]
    lea r8, [pt_title]
    mov r9d, OVERLAPPED
    mov dword [rsp + 32], 0
    mov dword [rsp + 40], 0
    mov dword [rsp + 48], 800
    mov dword [rsp + 56], 600
    mov qword [rsp + 64], -3         ; HWND_MESSAGE
    mov qword [rsp + 72], 0
    mov qword [rsp + 80], 0
    mov qword [rsp + 88], 0
    call CreateWindowExA
    mov r12, rax
    test rax, rax
    jz .no_window
    mov rcx, rax
    call GetDC
    mov r13, rax
    mov r14d, 40
.frame:
    mov rcx, r13
    lea edx, [r14 * 8 + 640]
    lea r8d, [r14 * 8 + 360]
    call present_to
    mov rcx, r12                     ; while it is being drawn
    xor edx, edx
    xor r8d, r8d
    xor r9d, r9d
    lea eax, [r14 * 8 + 656]
    mov [rsp + 32], eax
    lea eax, [r14 * 8 + 400]
    mov [rsp + 40], eax
    mov dword [rsp + 48], 0x0016     ; NOMOVE | NOZORDER | NOACTIVATE
    call SetWindowPos
    dec r14d
    jnz .frame
    mov rcx, r13
    mov edx, 1280
    mov r8d, 720
    call present_to
    mov rcx, r12
    call DestroyWindow
    call present_wait
.no_window:
    xor edx, edx
    test r12, r12
    setnz dl
    CHECK "platform: the window may change and close while a frame is shown"
    PROC_END

section .rdata align=16
pt_frame_bmi: dd 40, SCR_W, -SCR_H
              dw 1, 32
              dd 0, 0, 0, 0, 0, 0
