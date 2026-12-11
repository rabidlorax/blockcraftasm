; Blockcraft ASM - the Options and Controls screens and the options file.
; Owner: P22 MENUS.
;
; saves\options.txt next to the program, one "name:value" line per setting,
; read once at start and written whenever one of the two screens closes. In
; the test modes (any "--" argument) no file is used, so tests run with the
; defaults and never touch the player's settings.
; The line "name:<text>" is the player's name (default "Player"); there is no
; screen for it, as the original had it from its launcher.
;
; For others:
;   screen_options, screen_controls
;   options_save() -> eax 1 (also when no file is in use); call it after
;       changing a setting outside these screens (the F key)
;   options_load()           read options_file, then apply the render distance
;   options_file (336 B)     the path, "" = none
;   options_key_name(ecx virtual key, rdx buffer of 16) -> rax end
; keybind[] indices: 0 forward, 1 left, 2 back, 3 right, 4 jump, 5 inventory,
; 6 drop, 7 view distance, 8 chat (unused).
%include "common.inc"
%include "ui/menus.inc"

extern GetCommandLineA, GetModuleFileNameA

global screen_options, screen_controls
global options_save, options_load, options_file, options_key_name

INIT options_init

%define OK_BOOL      0
%define OK_DISTANCE  1
%define OK_DIFFICULTY 2
%define OK_GRAPHICS  3

%define OPT_LABEL    32
%define KEY_LABEL    16
%define TEXT_MAX     4096
%define ROW_SIZE     32                  ; of the file table

section .rdata
s_file:         db "saves\options.txt", 0
s_options:      db "Options", 0
s_controls:     db "Controls", 0
s_controls_btn: db "Controls...", 0
s_done:         db "Done", 0
s_waiting:      db "> ? <", 0
s_press:        db "Press a key, or Esc to cancel", 0
s_sep:          db ": ", 0

n_music:        db "Music", 0
n_sound:        db "Sound", 0
n_invert:       db "Invert mouse", 0
n_fps:          db "Show FPS", 0
n_distance:     db "Render distance", 0
n_bobbing:      db "View bobbing", 0
n_anaglyph:     db "3D anaglyph", 0
n_limit:        db "Limit framerate", 0
n_difficulty:   db "Difficulty", 0
n_graphics:     db "Graphics", 0

v_on:           db "ON", 0
v_off:          db "OFF", 0
v_far:          db "Far", 0
v_normal:       db "Normal", 0
v_short:        db "Short", 0
v_tiny:         db "Tiny", 0
v_peaceful:     db "Peaceful", 0
v_easy:         db "Easy", 0
v_hard:         db "Hard", 0
v_fancy:        db "Fancy", 0
v_fast:         db "Fast", 0

a_forward:      db "Forward", 0
a_left:         db "Left", 0
a_back:         db "Back", 0
a_right:        db "Right", 0
a_jump:         db "Jump", 0
a_inventory:    db "Inventory", 0
a_drop:         db "Drop", 0
a_distance:     db "View range", 0

f_name:         db "name:", 0
f_music:        db "music", 0
f_sound:        db "sound", 0
f_invert:       db "invert_mouse", 0
f_fps:          db "show_fps", 0
f_distance:     db "render_distance", 0
f_bobbing:      db "view_bobbing", 0
f_anaglyph:     db "anaglyph", 0
f_limit:        db "limit_framerate", 0
f_difficulty:   db "difficulty", 0
f_graphics:     db "graphics_fancy", 0
f_key_forward:  db "key_forward", 0
f_key_left:     db "key_left", 0
f_key_back:     db "key_back", 0
f_key_right:    db "key_right", 0
f_key_jump:     db "key_jump", 0
f_key_inventory: db "key_inventory", 0
f_key_drop:     db "key_drop", 0
f_key_distance: db "key_fog", 0
f_key_chat:     db "key_chat", 0

align 8
; name, variable, kind (the rows of the screen, OPT_*)
opt_rows:
    dq n_music,      opt_music,      OK_BOOL
    dq n_sound,      opt_sound,      OK_BOOL
    dq n_invert,     opt_invert,     OK_BOOL
    dq n_fps,        opt_show_fps,   OK_BOOL
    dq n_distance,   opt_render,     OK_DISTANCE
    dq n_bobbing,    opt_bobbing,    OK_BOOL
    dq n_anaglyph,   opt_anaglyph,   OK_BOOL
    dq n_limit,      opt_limit_fps,  OK_BOOL
    dq n_difficulty, opt_difficulty, OK_DIFFICULTY
    dq n_graphics,   opt_fancy,      OK_GRAPHICS
distance_names:   dq v_far, v_normal, v_short, v_tiny
difficulty_names: dq v_peaceful, v_easy, v_normal, v_hard
action_names:
    dq a_forward, a_left, a_back, a_right, a_jump, a_inventory, a_drop
    dq a_distance

; file name, variable, largest, bytes, smallest
%macro FILE_ROW 5
    dq %1, %2
    dd %3, %4, %5, 0
%endmacro
file_rows:
    FILE_ROW f_music,      opt_music,      1, 4, 0
    FILE_ROW f_sound,      opt_sound,      1, 4, 0
    FILE_ROW f_invert,     opt_invert,     1, 4, 0
    FILE_ROW f_fps,        opt_show_fps,   1, 4, 0
    FILE_ROW f_distance,   opt_render,     3, 4, 0
    FILE_ROW f_bobbing,    opt_bobbing,    1, 4, 0
    FILE_ROW f_anaglyph,   opt_anaglyph,   1, 4, 0
    FILE_ROW f_limit,      opt_limit_fps,  1, 4, 0
    FILE_ROW f_difficulty, opt_difficulty, 3, 4, 0
    FILE_ROW f_graphics,   opt_fancy,      1, 4, 0
    FILE_ROW f_key_forward,   keybind + 0, 254, 1, 1
    FILE_ROW f_key_left,      keybind + 1, 254, 1, 1
    FILE_ROW f_key_back,      keybind + 2, 254, 1, 1
    FILE_ROW f_key_right,     keybind + 3, 254, 1, 1
    FILE_ROW f_key_jump,      keybind + 4, 254, 1, 1
    FILE_ROW f_key_inventory, keybind + 5, 254, 1, 1
    FILE_ROW f_key_drop,      keybind + 6, 254, 1, 1
    FILE_ROW f_key_distance,  keybind + 7, 254, 1, 1
    FILE_ROW f_key_chat,      keybind + 8, 254, 1, 1
file_rows_end:

; virtual key, name; ends with key 0
key_names:
    db 0x08, "Back", 0
    db 0x09, "Tab", 0
    db 0x0D, "Enter", 0
    db 0x10, "Shift", 0
    db 0x11, "Ctrl", 0
    db 0x12, "Alt", 0
    db 0x13, "Pause", 0
    db 0x14, "Caps Lock", 0
    db 0x1B, "Esc", 0
    db 0x20, "Space", 0
    db 0x21, "Page Up", 0
    db 0x22, "Page Down", 0
    db 0x23, "End", 0
    db 0x24, "Home", 0
    db 0x25, "Left", 0
    db 0x26, "Up", 0
    db 0x27, "Right", 0
    db 0x28, "Down", 0
    db 0x2D, "Insert", 0
    db 0x2E, "Delete", 0
    db 0x6A, "Num *", 0
    db 0x6B, "Num +", 0
    db 0x6D, "Num -", 0
    db 0x6E, "Num .", 0
    db 0x6F, "Num /", 0
    db 0x90, "Num Lock", 0
    db 0xBA, ";", 0
    db 0xBB, "=", 0
    db 0xBC, ",", 0
    db 0xBD, "-", 0
    db 0xBE, ".", 0
    db 0xBF, "/", 0
    db 0xC0, "`", 0
    db 0xDB, "[", 0
    db 0xDC, 0x5C, 0
    db 0xDD, "]", 0
    db 0xDE, "'", 0
    db 0
s_num:          db "Num ", 0
s_key:          db "Key ", 0

section .data
align 4
capture:        dd -1                    ; keybind index waiting for a key

align 8
screen_options:
    dq menu_draw, options_key, 0, menu_mouse, 0, options_closed
    dd SF_PAUSES, 0
    dq options_menu
screen_controls:
    dq menu_draw, controls_key, 0, menu_mouse, controls_open, controls_closed
    dd SF_PAUSES, 0
    dq controls_menu
options_menu:   dq options_layout, options_action, options_paint
controls_menu:  dq controls_layout, controls_action, controls_paint

section .bss
alignb 16
options_file:   resb 336
opt_labels:     resb OPT_ROWS * OPT_LABEL
key_labels:     resb KEYS_SHOWN * KEY_LABEL
file_text:      resb TEXT_MAX

section .text

; ================================================================ the file
; eax = 1 unless the first argument starts with "--" (a test mode)
normal_start:
    PROC_BEGIN
    call GetCommandLineA
    cmp byte [rax], '"'
    jne .plain
.quoted:
    inc rax
    mov cl, [rax]
    test cl, cl
    jz .yes
    cmp cl, '"'
    jne .quoted
    inc rax
    jmp .spaces
.plain:
    mov cl, [rax]
    test cl, cl
    jz .yes
    cmp cl, ' '
    je .spaces
    inc rax
    jmp .plain
.spaces:
    cmp byte [rax], ' '
    jne .check
    inc rax
    jmp .spaces
.check:
    cmp byte [rax], '-'
    jne .yes
    cmp byte [rax + 1], '-'
    jne .yes
    xor eax, eax
    jmp .done
.yes:
    mov eax, 1
.done:
    PROC_END

options_init:
    PROC_BEGIN
    mov byte [options_file], 0
    call normal_start
    test eax, eax
    jz .done
    xor ecx, ecx
    lea rdx, [options_file]
    mov r8d, 260
    call GetModuleFileNameA
    lea rsi, [options_file]
    mov rdi, rsi                     ; after the last backslash
.scan:
    mov al, [rsi]
    test al, al
    jz .cut
    inc rsi
    cmp al, 0x5C
    jne .scan
    mov rdi, rsi
    jmp .scan
.cut:
    mov rcx, rdi
    lea rdx, [s_file]
    call str_copy
    call options_load
.done:
    PROC_END

; write every setting; eax = 1 on success or without a file
options_save:
    PROC_BEGIN
    mov eax, 1
    cmp byte [options_file], 0
    je .done
    lea rcx, [file_text]
    lea rdx, [f_name]
    call str_copy
    mov rcx, rax
    lea rdx, [p_name]
    call str_copy
    mov byte [rax], 10
    lea rdi, [rax + 1]
    lea rbx, [file_rows]
.row:
    lea rax, [file_rows_end]
    cmp rbx, rax
    jae .write
    mov rcx, rdi
    mov rdx, [rbx]
    call str_copy
    mov byte [rax], ':'
    lea rcx, [rax + 1]
    mov rax, [rbx + 8]
    cmp dword [rbx + 20], 1
    je .byte
    mov edx, [rax]
    jmp .number
.byte:
    movzx edx, byte [rax]
.number:
    call str_int
    mov byte [rax], 10
    lea rdi, [rax + 1]
    add rbx, ROW_SIZE
    jmp .row
.write:
    lea rcx, [options_file]
    lea r8, [file_text]
    mov rdx, rdi
    sub rdx, r8
    call file_write_atomic
.done:
    PROC_END

; read the file: lines that make no sense are skipped
options_load:
    PROC_BEGIN
    cmp byte [options_file], 0
    je .done
    lea rcx, [options_file]
    lea rdx, [file_text]
    mov r8d, TEXT_MAX - 1
    call file_read_all
    cmp eax, -1
    je .apply
    lea rsi, [file_text]
    mov byte [rsi + rax], 0
.line:
    cmp byte [rsi], 0
    je .apply
    cmp dword [rsi], 'name'
    jne .setting
    cmp byte [rsi + 4], ':'
    jne .setting
    lea rcx, [rsi + 5]
    call options_name
    jmp .skip
.setting:
    lea rbx, [file_rows]
.row:
    lea rax, [file_rows_end]
    cmp rbx, rax
    jae .skip
    mov rcx, [rbx]
    mov rdx, rsi
.compare:
    mov al, [rcx]
    test al, al
    jz .name_end
    cmp al, [rdx]
    jne .other
    inc rcx
    inc rdx
    jmp .compare
.name_end:
    cmp byte [rdx], ':'
    jne .other
    xor eax, eax                     ; value
    xor r8d, r8d                     ; digits
.digit:
    inc rdx
    movzx ecx, byte [rdx]
    sub ecx, '0'
    cmp ecx, 9
    ja .number
    imul eax, eax, 10
    add eax, ecx
    inc r8d
    cmp r8d, 4
    jb .digit
    jmp .skip                        ; far too long
.number:
    test r8d, r8d
    jz .skip
    cmp byte [rdx], ' '              ; only the line's end may follow
    ja .skip
    cmp eax, [rbx + 16]
    ja .skip
    cmp eax, [rbx + 24]
    jb .skip
    mov rcx, [rbx + 8]
    cmp dword [rbx + 20], 1
    je .store_key
    mov [rcx], eax
    jmp .skip
.store_key:
    cmp eax, VK_ESCAPE               ; Esc cannot be bound
    je .skip
    mov [rcx], al
    jmp .skip
.other:
    add rbx, ROW_SIZE
    jmp .row
.skip:
    mov al, [rsi]
    test al, al
    jz .apply
    inc rsi
    cmp al, 10
    jne .skip
    jmp .line
.apply:
    mov ecx, [opt_render]
    call render_set_distance
.done:
    PROC_END

; the player's name from rcx up to the line's end: printable ASCII, at most 31
; characters, spaces at the end dropped. An empty one changes nothing
; leaf: rax rcx rdx r8
options_name:
    cmp byte [rcx], ' '
    jbe .done
    lea r8, [p_name]
    xor eax, eax
%assign k 0
%rep 4
    mov [r8 + k], rax
%assign k k + 8
%endrep
    xor edx, edx
.next:
    movzx eax, byte [rcx + rdx]
    cmp eax, ' '
    jb .trim
    cmp eax, 126
    ja .trim
    mov [r8 + rdx], al
    inc edx
    cmp edx, 31
    jb .next
.trim:
    cmp byte [r8 + rdx - 1], ' '     ; the first one is not a space
    jne .done
    mov byte [r8 + rdx - 1], 0
    dec edx
    jmp .trim
.done:
    ret

; ================================================================ key names
; write the name of virtual key ecx at rdx; rax = the terminator
options_key_name:
    PROC_BEGIN
    mov ebx, ecx
    and ebx, 255
    mov rdi, rdx
    lea rsi, [key_names]
.named:
    cmp byte [rsi], 0
    je .ranges
    cmp [rsi], bl
    je .found
.skip:
    inc rsi
    cmp byte [rsi], 0
    jne .skip
    inc rsi
    jmp .named
.found:
    mov rcx, rdi
    lea rdx, [rsi + 1]
    call str_copy
    jmp .done
.ranges:
    cmp ebx, '0'
    jb .other
    cmp ebx, '9'
    jbe .char
    cmp ebx, 'A'
    jb .other
    cmp ebx, 'Z'
    ja .numpad
.char:
    mov [rdi], bl
    mov byte [rdi + 1], 0
    lea rax, [rdi + 1]
    jmp .done
.numpad:
    cmp ebx, 0x60
    jb .other
    cmp ebx, 0x69
    ja .function
    mov rcx, rdi
    lea rdx, [s_num]
    call str_copy
    mov rcx, rax
    lea edx, [rbx - 0x60]
    call str_int
    jmp .done
.function:
    cmp ebx, VK_F1
    jb .other
    cmp ebx, VK_F1 + 23
    ja .other
    mov byte [rdi], 'F'
    lea rcx, [rdi + 1]
    lea edx, [rbx - VK_F1 + 1]
    call str_int
    jmp .done
.other:
    mov rcx, rdi
    lea rdx, [s_key]
    call str_copy
    mov rcx, rax
    mov edx, ebx
    call str_int
.done:
    PROC_END

; ================================================================ options
; rax = "Name: value" of row ecx, in its label buffer
option_label:
    PROC_BEGIN
    imul ebx, ecx, OPT_LABEL
    lea rax, [opt_labels]
    add rbx, rax
    imul eax, ecx, 24
    lea rsi, [opt_rows]
    add rsi, rax
    mov rcx, rbx
    mov rdx, [rsi]
    call str_copy
    mov rcx, rax
    lea rdx, [s_sep]
    call str_copy
    mov rdi, rax
    mov rax, [rsi + 8]
    mov eax, [rax]
    cmp qword [rsi + 16], OK_DISTANCE
    je .distance
    cmp qword [rsi + 16], OK_DIFFICULTY
    je .difficulty
    cmp qword [rsi + 16], OK_GRAPHICS
    je .graphics
    lea rdx, [v_off]
    lea rcx, [v_on]
    test eax, eax
    cmovnz rdx, rcx
    jmp .value
.distance:
    and eax, 3
    lea rcx, [distance_names]
    mov rdx, [rcx + rax * 8]
    jmp .value
.difficulty:
    and eax, 3
    lea rcx, [difficulty_names]
    mov rdx, [rcx + rax * 8]
    jmp .value
.graphics:
    lea rdx, [v_fast]
    lea rcx, [v_fancy]
    test eax, eax
    cmovnz rdx, rcx
.value:
    mov rcx, rdi
    call str_copy
    mov rax, rbx
    PROC_END

; two columns of switches (Blockcraft's options grid), then Controls and Done
options_layout:
    PROC_BEGIN
    xor ebx, ebx
.row:
    mov ecx, ebx
    call option_label
    mov rsi, rax
    mov r12d, ebx
    and r12d, 1
    imul r12d, r12d, 320
    add r12d, 10
    mov r13d, ebx
    shr r13d, 1
    imul r13d, r13d, 44
    add r13d, 48
    lea r14d, [rbx + ID_OPT0]
    BUTTON r12d, r13d, 300, 40, rsi, r14d, BTN_ON
    inc ebx
    cmp ebx, OPT_ROWS
    jb .row
    BUTTON 120, 272, 400, 40, s_controls_btn, ID_CONTROLS, BTN_ON
    BUTTON 120, 316, 400, 40, s_done, ID_DONE, BTN_ON
    PROC_END

options_action:
    PROC_BEGIN
    cmp ecx, ID_CONTROLS
    je .controls
    cmp ecx, ID_DONE
    je .close
    sub ecx, ID_OPT0
    cmp ecx, OPT_ROWS
    jae .done
    imul eax, ecx, 24
    lea rsi, [opt_rows]
    add rsi, rax
    mov rbx, [rsi + 8]               ; the variable
    cmp qword [rsi + 16], OK_DISTANCE
    je .distance
    cmp qword [rsi + 16], OK_DIFFICULTY
    je .difficulty
    xor eax, eax
    cmp dword [rbx], 0
    sete al
    mov [rbx], eax
    jmp .done
.distance:
    mov ecx, [rbx]
    inc ecx
    and ecx, 3
    call render_set_distance
    jmp .done
.difficulty:
    mov eax, [rbx]
    inc eax
    and eax, 3
    mov [rbx], eax
    jmp .done
.controls:
    lea rcx, [screen_controls]
    call ui_open
    jmp .done
.close:
    call ui_close
.done:
    PROC_END

; over the world the menus dim it, from the title they stand on dirt
options_backdrop:
    PROC_BEGIN
    call menu_in_world
    test eax, eax
    jz .wall
    call dim_screen
    jmp .done
.wall:
    call menu_backdrop
.done:
    PROC_END

options_paint:
    PROC_BEGIN
    call options_backdrop
    lea rcx, [s_options]
    mov edx, 22
    mov r8d, 2
    mov r9d, 0x00FFFFFF
    call draw_text_center
    PROC_END

options_key:
    cmp ecx, VK_ESCAPE
    jne .done
    test edx, edx
    jz .done
    jmp ui_close
.done:
    ret

options_closed:
    jmp options_save

; ================================================================ controls
controls_open:
    mov dword [capture], -1
    ret

controls_closed:
    mov dword [capture], -1
    jmp options_save

controls_layout:
    PROC_BEGIN
    xor ebx, ebx
.key:
    ; label: the key's name, or the sign that a key is awaited
    lea rsi, [s_waiting]
    cmp [capture], ebx
    je .labelled
    imul esi, ebx, KEY_LABEL
    lea rax, [key_labels]
    add rsi, rax
    lea rax, [keybind]
    movzx ecx, byte [rax + rbx]
    mov rdx, rsi
    call options_key_name
.labelled:
    ; red if another action has the same key
    mov r14d, BTN_ON
    lea rax, [keybind]
    mov cl, [rax + rbx]
    xor edx, edx
.other:
    cmp edx, ebx
    je .same_row
    cmp [rax + rdx], cl
    jne .same_row
    mov r14d, BTN_ON | BTN_ALERT
.same_row:
    inc edx
    cmp edx, KEYS_SHOWN
    jb .other
    mov r12d, ebx
    shr r12d, 2
    imul r12d, r12d, 310
    add r12d, 172
    mov r13d, ebx
    and r13d, 3
    imul r13d, r13d, 48
    add r13d, 64
    lea r15d, [rbx + ID_KEY0]
    BUTTON r12d, r13d, 136, 40, rsi, r15d, r14d
    inc ebx
    cmp ebx, KEYS_SHOWN
    jb .key
    BUTTON 120, 304, 400, 40, s_done, ID_DONE, BTN_ON
    PROC_END

controls_action:
    PROC_BEGIN
    cmp ecx, ID_DONE
    je .close
    sub ecx, ID_KEY0
    cmp ecx, KEYS_SHOWN
    jae .done
    mov [capture], ecx
    jmp .done
.close:
    call ui_close
.done:
    PROC_END

; the next key pressed goes to the waiting action; Esc keeps the old one
controls_key:
    test edx, edx
    jz .done
    mov eax, [capture]
    cmp eax, KEYS_SHOWN
    jae .idle                        ; -1: not waiting
    mov dword [capture], -1
    cmp ecx, VK_ESCAPE
    je .done
    test ecx, ecx
    jz .done
    lea rdx, [keybind]
    mov [rdx + rax], cl
    ret
.idle:
    cmp ecx, VK_ESCAPE
    jne .done
    jmp ui_close
.done:
    ret

controls_paint:
    PROC_BEGIN
    call options_backdrop
    lea rcx, [s_controls]
    mov edx, 22
    mov r8d, 2
    mov r9d, 0x00FFFFFF
    call draw_text_center
    xor ebx, ebx
.name:
    lea rax, [action_names]
    mov rcx, [rax + rbx * 8]
    mov edx, ebx
    shr edx, 2
    imul edx, edx, 310
    add edx, 36
    mov r8d, ebx
    and r8d, 3
    imul r8d, r8d, 48
    add r8d, 76
    mov r9d, 2
    mov dword [rsp + 32], 0x00FFFFFF
    call draw_text
    inc ebx
    cmp ebx, KEYS_SHOWN
    jb .name
    cmp dword [capture], 0
    jl .done
    lea rcx, [s_press]
    mov edx, 270
    mov r8d, 2
    mov r9d, 0x00FFFF55                  ; Blockcraft's yellow
    call draw_text_center
.done:
    PROC_END
