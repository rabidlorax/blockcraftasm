; Blockcraft ASM - tests of the menus and options screens. Owner: P22 MENUS.
; World files are only ever those of slot 0 (_selftest): menus_slots is
; pointed there, and the options file is put inside that folder.
; "menus: review pictures" leaves build/p22_*.bmp.
%include "testlib.inc"
%include "ui/menus.inc"

extern CreateFileA, WriteFile, CloseHandle, DeleteFileA

%define TEST_SEED   12345
%define SHARE_READ  1

TEST mnt_title,    "menus: title screen, greyed multiplayer, click sound"
TEST mnt_worlds,   "menus: select world creates, saves, sizes and reloads"
TEST mnt_locked,   "menus: a world open elsewhere is refused"
TEST mnt_delete,   "menus: delete world asks first"
TEST mnt_pause,    "menus: pause saves, freezes, resumes and quits"
TEST mnt_options,  "menus: option switches"
TEST mnt_file,     "menus: options file round trip"
TEST mnt_controls, "menus: key rebinding"
TEST mnt_death,    "menus: death screen"
TEST mnt_shots,    "menus: review pictures"

; click the button with this id on the top screen
%macro CLICK 1
    mov ecx, %1
    call mnt_click
%endmacro
; edx = 1 if the flags of button %1 equal %2 (-1: no such button)
%macro FLAGS_ARE 2
    mov ecx, %1
    call menu_find
    xor edx, edx
    cmp eax, %2
    sete dl
%endmacro
; edx = 1 if screen %1 (0 = none) is on top
%macro ON_SCREEN 1
    xor edx, edx
%ifidn %1, 0
    cmp qword [ui_screen], 0
%else
    lea rax, [%1]
    cmp [ui_screen], rax
%endif
    sete dl
%endmacro
; edx = 1 if the dword %1 equals %2
%macro IS 2
    xor edx, edx
    cmp dword %1, %2
    sete dl
%endmacro
%macro KEY 1
    SEND WM_KEYDOWN, %1
    SEND WM_KEYUP, %1
%endmacro

section .rdata
s_lock_name:    db "session.lock", 0
s_opt_name:     db "options_test.txt", 0
s_mb:           db " MB", 0
s_empty_end:    db "empty", 0
s_another:      db "another window", 0
s_space:        db "Space", 0
s_w:            db "W", 0
s_f5:           db "F5", 0
s_num1:         db "Num 1", 0
s_comma:        db ",", 0
s_key255:       db "Key 255", 0
s_junk:         db "difficulty:9", 10, "sound:abc", 10, "key_jump:27", 10
                db "render_distance:2", 13, 10, 10, "::", 10, "unknown:1", 10
                db "show_fps:1x", 10, "key_drop:90"
s_junk_end:
s_lbl_music:    db "Music: OFF", 0
s_lbl_dist:     db "Render distance: Short", 0
s_lbl_diff:     db "Difficulty: Hard", 0
s_lbl_gfx:      db "Graphics: Fast", 0
p_title:        db "build/p22_title.bmp", 0
p_select:       db "build/p22_select.bmp", 0
p_delete:       db "build/p22_delete.bmp", 0
p_confirm:      db "build/p22_confirm.bmp", 0
p_options:      db "build/p22_options.bmp", 0
p_controls:     db "build/p22_controls.bmp", 0
p_pause:        db "build/p22_pause.bmp", 0
p_pauseopt:     db "build/p22_pause_options.bmp", 0
p_death:        db "build/p22_death.bmp", 0
align 4
mnt_bmp:
    db "BM"
    dd 54 + SCR_W * SCR_H * 4
    dw 0, 0
    dd 54
    dd 40, SCR_W, -SCR_H
    dw 1, 32
    dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0

section .bss
old_slots:      resd 5
old_options:    resd 16
old_keys:       resb 16
test_path:      resb 400

section .text

; ---------------------------------------------------------------- helpers
mnt_click:
    PROC_BEGIN
    call menu_find
    cmp eax, -1
    je .done
    mov [mouse_x], ecx
    mov [mouse_y], edx
    mov r8d, 1
    mov r9d, 1
    call ui_mouse
.done:
    PROC_END

; eax = 1 if string rcx contains string rdx. leaf
mnt_contains:
    mov r8, rcx
    mov r9, rdx
.at:
    mov rcx, r8
    mov rdx, r9
.cmp:
    mov al, [rdx]
    test al, al
    jz .yes
    cmp al, [rcx]
    jne .next
    inc rcx
    inc rdx
    jmp .cmp
.next:
    cmp byte [r8], 0
    je .no
    inc r8
    jmp .at
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; rax = the label of button ecx of the top screen (0: no such button)
mnt_label:
    PROC_BEGIN
    call menu_find
    mov rax, r8
    PROC_END

; the five entries all mean slot 0, which starts empty
mnt_begin:
    PROC_BEGIN
    lea rsi, [menus_slots]
    lea rdi, [old_slots]
    mov ecx, 5
.slot:
    mov eax, [rsi]
    mov [rdi], eax
    mov dword [rsi], 0
    add rsi, 4
    add rdi, 4
    dec ecx
    jnz .slot
    xor ecx, ecx
    call save_delete_world
    PROC_END

mnt_end:
    PROC_BEGIN
    call ui_close_all
    call save_disable
    xor ecx, ecx
    call save_delete_world
    lea rsi, [old_slots]
    lea rdi, [menus_slots]
    mov ecx, 5
    rep movsd
    mov dword [quit_flag], 0
    mov dword [captured], 1
    mov dword [game_paused], 0
    call clear_edges
    call sound_reset
    PROC_END

; remember every setting and key, and put them back
mnt_keep:
    mov eax, [opt_music]
    mov [old_options], eax
    mov eax, [opt_sound]
    mov [old_options + 4], eax
    mov eax, [opt_invert]
    mov [old_options + 8], eax
    mov eax, [opt_show_fps]
    mov [old_options + 12], eax
    mov eax, [opt_render]
    mov [old_options + 16], eax
    mov eax, [opt_bobbing]
    mov [old_options + 20], eax
    mov eax, [opt_anaglyph]
    mov [old_options + 24], eax
    mov eax, [opt_limit_fps]
    mov [old_options + 28], eax
    mov eax, [opt_difficulty]
    mov [old_options + 32], eax
    mov eax, [opt_fancy]
    mov [old_options + 36], eax
    mov rax, [keybind]
    mov [old_keys], rax
    mov rax, [keybind + 8]
    mov [old_keys + 8], rax
    ret

mnt_restore:
    PROC_BEGIN
    mov eax, [old_options]
    mov [opt_music], eax
    mov eax, [old_options + 4]
    mov [opt_sound], eax
    mov eax, [old_options + 8]
    mov [opt_invert], eax
    mov eax, [old_options + 12]
    mov [opt_show_fps], eax
    mov eax, [old_options + 20]
    mov [opt_bobbing], eax
    mov eax, [old_options + 24]
    mov [opt_anaglyph], eax
    mov eax, [old_options + 28]
    mov [opt_limit_fps], eax
    mov eax, [old_options + 32]
    mov [opt_difficulty], eax
    mov eax, [old_options + 36]
    mov [opt_fancy], eax
    mov ecx, [old_options + 16]
    call render_set_distance
    mov rax, [old_keys]
    mov [keybind], rax
    mov rax, [old_keys + 8]
    mov [keybind + 8], rax
    call clear_edges
    call sound_reset
    PROC_END

; test_path = <folder of slot 0> followed by string rcx; the folder exists
; after this and the world is not held
mnt_slot_path:
    PROC_BEGIN
    mov rbx, rcx
    xor ecx, ecx
    call save_select_slot
    lea rcx, [test_path]
    lea rdx, [world_dir]
    call str_copy
    mov rcx, rax
    mov rdx, rbx
    call str_copy
    call save_disable
    PROC_END

; write the picture on screen to the BMP rcx; eax = 1 on success
mnt_write:
    PROC_BEGIN 32
    mov edx, 0x40000000
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp + 32], 2
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .fail
    mov rbx, rax
    mov rcx, rbx
    lea rdx, [mnt_bmp]
    mov r8d, 54
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    mov rcx, rbx
    lea rdx, [framebuf]
    mov r8d, SCR_W * SCR_H * 4
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    mov rcx, rbx
    call CloseHandle
    mov eax, 1
    jmp .done
.fail:
    xor eax, eax
.done:
    PROC_END

; draw the top screen (over the world if there is one) into BMP rcx, with
; the mouse on button edx (-1: nowhere); eax = 1 if it was written
mnt_picture:
    PROC_BEGIN
    mov rbx, rcx
    mov esi, edx
    mov dword [mouse_x], -1
    mov dword [mouse_y], -1
    cmp esi, -1
    je .draw
    mov ecx, esi
    call menu_find
    mov [mouse_x], ecx
    mov [mouse_y], edx
.draw:
    call menu_in_world
    test eax, eax
    jz .ui
    call render_frame
    xorps xmm0, xmm0
    call draw_hud
.ui:
    xorps xmm0, xmm0
    call ui_draw
    mov rcx, rbx
    call mnt_write
    PROC_END

; ---------------------------------------------------------------- tests
mnt_title:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call mnt_begin
    lea rcx, [screen_title]
    call ui_open
    IS [game_paused], 1
    CHECK "menus: the title screen pauses"
    FLAGS_ARE ID_SINGLE, BTN_ON
    mov ebx, edx
    FLAGS_ARE ID_OPTIONS, BTN_ON
    and ebx, edx
    FLAGS_ARE ID_QUIT, BTN_ON
    and edx, ebx
    CHECK "menus: Singleplayer, Options and Quit can be clicked"
    FLAGS_ARE ID_MULTI, 0
    CHECK "menus: Multiplayer is greyed out"
    CLICK ID_MULTI
    ON_SCREEN screen_title
    CHECK "menus: clicking Multiplayer does nothing"
    KEY VK_ESCAPE
    ON_SCREEN screen_title
    CHECK "menus: Esc does not leave the title"
    mov dword [opt_sound], 1
    mov dword [sound_last_id], -1
    CLICK ID_OPTIONS
    IS [sound_last_id], S_CLICK
    CHECK "menus: a button press clicks"
    ON_SCREEN screen_options
    CHECK "menus: Options opens from the title"
    call menu_in_world
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "menus: options over the title stand on dirt, not the world"
    CLICK ID_DONE
    ON_SCREEN screen_title
    CHECK "menus: Done returns to the title"
    CLICK ID_SINGLE
    ON_SCREEN screen_select
    CHECK "menus: Singleplayer opens Select World"
    KEY VK_ESCAPE
    ON_SCREEN screen_title
    CHECK "menus: Esc cancels Select World"
    CLICK ID_QUIT
    IS [quit_flag], 1
    CHECK "menus: Quit game on the title quits"
    ; at the start of the program no world is loaded behind the title
    call chunks_reset
    call render_frame
    xorps xmm0, xmm0
    call draw_hud
    xorps xmm0, xmm0
    call ui_draw
    xor edx, edx                     ; the first stone of the logo
    cmp byte [framebuf + (54 * SCR_W + 84) * 4 + 2], 0x60
    seta dl
    CHECK "menus: the title draws with no world loaded"
    call mnt_end
    PROC_END

mnt_worlds:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call mnt_begin
    lea rcx, [screen_title]
    call ui_open
    CLICK ID_SINGLE
    mov r14d, 1
    xor ebx, ebx
.five:
    mov ecx, ebx
    call mnt_label
    test rax, rax
    jz .missing
    mov rcx, rax
    lea rdx, [s_empty_end]
    call mnt_contains
    and r14d, eax
    inc ebx
    cmp ebx, 5
    jb .five
    jmp .counted
.missing:
    xor r14d, r14d
.counted:
    mov edx, r14d
    CHECK "menus: five slots, empty ones marked"
    FLAGS_ARE ID_DELETE, 0
    CHECK "menus: nothing to delete in empty slots"
    mov dword [p_dead], 1            ; leftovers of an earlier world
    mov dword [p_health], 0
    mov dword [flying], 1
    CLICK 0
    ON_SCREEN 0
    CHECK "menus: choosing an empty slot starts a game"
    IS [game_paused], 0
    mov ebx, edx
    IS [captured], 1
    and ebx, edx
    IS [p_dead], 0
    and ebx, edx
    IS [p_health], 20
    and ebx, edx
    IS [flying], 0
    and edx, ebx
    CHECK "menus: playing, with a fresh player"
    xor ecx, ecx
    call save_world_exists
    IS eax, 1
    CHECK "menus: the new world is on disk"
    mov r12d, [world_seed]
    KEY VK_ESCAPE
    ON_SCREEN screen_pause
    CHECK "menus: Esc opens the game menu"
    CLICK ID_CHANGE
    ON_SCREEN screen_select
    CHECK "menus: Change world leads to Select World"
    IS [save_enabled], 0
    CHECK "menus: the world that was left is let go"
    mov ecx, 0
    call mnt_label
    mov rcx, rax
    lea rdx, [s_mb]
    call mnt_contains
    IS eax, 1
    CHECK "menus: a used slot shows its size"
    FLAGS_ARE ID_DELETE, BTN_ON
    CHECK "menus: Delete world is offered now"
    CLICK ID_CANCEL
    ON_SCREEN screen_title
    CHECK "menus: Cancel then shows the title"
    CLICK ID_SINGLE
    mov dword [world_seed], 0
    CLICK 0
    ON_SCREEN 0
    mov ebx, edx
    IS [world_seed], r12d
    and edx, ebx
    CHECK "menus: the saved world loads again"
    call mnt_end
    PROC_END

mnt_locked:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call mnt_begin
    lea rcx, [screen_title]          ; make a world, then leave it
    call ui_open
    CLICK ID_SINGLE
    CLICK 0
    KEY VK_ESCAPE
    CLICK ID_CHANGE
    lea rcx, [s_lock_name]
    call mnt_slot_path
    ; hold the lock the way another copy of the game does
    lea rcx, [test_path]
    mov edx, 0x40000000
    mov r8d, SHARE_READ
    xor r9d, r9d
    mov dword [rsp + 32], 4          ; OPEN_ALWAYS
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    mov rbx, rax
    xor edx, edx
    cmp rax, -1
    setne dl
    CHECK "menus: (the test holds the lock)"
    CLICK 0
    ON_SCREEN screen_select
    CHECK "menus: a locked world is not opened"
    xor eax, eax
    mov rcx, [menus_message]
    test rcx, rcx
    jz .said
    lea rdx, [s_another]
    call mnt_contains
.said:
    IS eax, 1
    CHECK "menus: and the screen says why"
    ; a visit to the delete screens must not overwrite that line
    CLICK ID_DELETE
    CLICK 0
    call ui_draw
    CLICK ID_NO
    CLICK ID_CANCEL
    xor eax, eax
    mov rcx, [menus_message]
    test rcx, rcx
    jz .kept
    lea rdx, [s_another]
    call mnt_contains
.kept:
    IS eax, 1
    CHECK "menus: the line survives the delete screens"
    mov rcx, rbx
    call CloseHandle
    call mnt_end
    PROC_END

mnt_delete:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call mnt_begin
    lea rcx, [screen_title]
    call ui_open
    CLICK ID_SINGLE
    CLICK 0
    KEY VK_ESCAPE
    CLICK ID_CHANGE
    CLICK ID_DELETE
    ON_SCREEN screen_delete
    CHECK "menus: Delete world lists the slots"
    CLICK 0
    ON_SCREEN screen_confirm
    CHECK "menus: choosing one asks first"
    CLICK ID_NO
    ON_SCREEN screen_delete
    mov ebx, edx
    xor ecx, ecx
    call save_world_exists
    IS eax, 1
    and edx, ebx
    CHECK "menus: No keeps the world"
    CLICK 0
    CLICK ID_YES
    ON_SCREEN screen_select
    CHECK "menus: Yes returns to Select World"
    xor ecx, ecx
    call save_world_exists
    IS eax, 0
    CHECK "menus: the world is gone"
    xor ecx, ecx
    call mnt_label
    mov rcx, rax
    lea rdx, [s_empty_end]
    call mnt_contains
    IS eax, 1
    CHECK "menus: and its slot reads empty"
    call mnt_end
    PROC_END

mnt_pause:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call mnt_begin
    lea rcx, [screen_title]
    call ui_open
    CLICK ID_SINGLE
    CLICK 0
    ; a block changed after the world was made, and a stack on the cursor
    cvttss2si r12d, [player_x]
    add r12d, [world_origin_x]
    cvttss2si r13d, [player_z]
    add r13d, [world_origin_z]
    mov ecx, r12d
    mov edx, 120
    mov r8d, r13d
    mov r9d, B_GLASS
    call set_block
    call inv_clear
    mov word [inv_cursor + ST_ID], B_DIRT
    mov byte [inv_cursor + ST_COUNT], 7
    KEY VK_ESCAPE
    ON_SCREEN screen_pause
    mov ebx, edx
    IS [game_paused], 1
    and edx, ebx
    CHECK "menus: the game menu freezes the game"
    xor edx, edx
    cmp word [inv_cursor + ST_ID], 0
    jne .kept
    cmp word [inv_main + ST_ID], B_DIRT
    sete dl
.kept:
    CHECK "menus: the held stack goes back before saving"
    FLAGS_ARE ID_BACK, BTN_ON
    mov ebx, edx
    FLAGS_ARE ID_PAUSE_OPTIONS, BTN_ON
    and ebx, edx
    FLAGS_ARE ID_CHANGE, BTN_ON
    and ebx, edx
    FLAGS_ARE ID_PAUSE_QUIT, BTN_ON
    and edx, ebx
    CHECK "menus: its four buttons"
    CLICK ID_PAUSE_OPTIONS
    ON_SCREEN screen_options
    mov ebx, edx
    call menu_in_world
    IS eax, 1
    and edx, ebx
    CHECK "menus: Options over the paused world"
    KEY VK_ESCAPE
    ON_SCREEN screen_pause
    CHECK "menus: Esc returns to the game menu"
    CLICK ID_BACK
    ON_SCREEN 0
    mov ebx, edx
    IS [game_paused], 0
    and edx, ebx
    CHECK "menus: Back to game resumes"
    KEY VK_ESCAPE
    KEY VK_ESCAPE
    ON_SCREEN 0
    CHECK "menus: Esc resumes too"
    ; the pause saved: forget the files' writer and read the world again
    KEY VK_ESCAPE
    call save_disable
    xor ecx, ecx
    call game_open_world
    mov ecx, r12d
    mov edx, 120
    mov r8d, r13d
    call get_block
    IS eax, B_GLASS
    CHECK "menus: pausing wrote the world to disk"
    CLICK ID_PAUSE_QUIT
    IS [quit_flag], 1
    mov ebx, edx
    IS [save_enabled], 0
    and edx, ebx
    CHECK "menus: Quit game saves and quits"
    call mnt_end
    PROC_END

mnt_options:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call mnt_keep
    mov dword [opt_music], 1
    mov dword [opt_sound], 1
    mov dword [opt_invert], 0
    mov dword [opt_show_fps], 0
    mov dword [opt_bobbing], 1
    mov dword [opt_anaglyph], 0
    mov dword [opt_limit_fps], 1
    mov dword [opt_difficulty], 2
    mov dword [opt_fancy], 1
    mov ecx, 1
    call render_set_distance
    lea rcx, [screen_options]
    call ui_open
    ; every on/off switch flips and flips back
    mov r14d, 1
%macro FLIP 2                            ; row, variable
    mov r12d, [%2]
    CLICK ID_OPT0 + %1
    mov eax, r12d
    xor eax, 1
    cmp [%2], eax
    je %%one
    xor r14d, r14d
%%one:
    CLICK ID_OPT0 + %1
    cmp [%2], r12d
    je %%two
    xor r14d, r14d
%%two:
%endmacro
    FLIP OPT_MUSIC, opt_music
    FLIP OPT_SOUND, opt_sound
    FLIP OPT_INVERT, opt_invert
    FLIP OPT_FPS, opt_show_fps
    FLIP OPT_BOBBING, opt_bobbing
    FLIP OPT_ANAGLYPH, opt_anaglyph
    FLIP OPT_LIMIT, opt_limit_fps
    FLIP OPT_GRAPHICS, opt_fancy
    mov edx, r14d
    CHECK "menus: the eight on/off options toggle"
    CLICK ID_OPT0 + OPT_MUSIC
    mov ecx, ID_OPT0 + OPT_MUSIC
    call mnt_label
    mov rcx, rax
    lea rdx, [s_lbl_music]
    call str_equal
    IS eax, 1
    CHECK "menus: the button shows the new value"
    CLICK ID_OPT0 + OPT_DISTANCE
    IS [opt_render], 2
    mov ebx, edx
    IS [load_radius], 5
    and edx, ebx
    CHECK "menus: render distance Normal -> Short, radius follows"
    mov ecx, ID_OPT0 + OPT_DISTANCE
    call mnt_label
    mov rcx, rax
    lea rdx, [s_lbl_dist]
    call str_equal
    IS eax, 1
    CHECK "menus: and says so"
    CLICK ID_OPT0 + OPT_DISTANCE
    CLICK ID_OPT0 + OPT_DISTANCE
    IS [opt_render], 0
    mov ebx, edx
    CLICK ID_OPT0 + OPT_DISTANCE
    IS [opt_render], 1
    and edx, ebx
    CHECK "menus: Tiny wraps to Far, then Normal"
    CLICK ID_OPT0 + OPT_DIFFICULTY
    IS [opt_difficulty], 3
    mov ebx, edx
    mov ecx, ID_OPT0 + OPT_DIFFICULTY
    call mnt_label
    mov rcx, rax
    lea rdx, [s_lbl_diff]
    call str_equal
    IS eax, 1
    and edx, ebx
    CHECK "menus: difficulty Normal -> Hard"
    CLICK ID_OPT0 + OPT_DIFFICULTY
    IS [opt_difficulty], 0
    CHECK "menus: Hard wraps to Peaceful"
    CLICK ID_OPT0 + OPT_GRAPHICS
    mov ecx, ID_OPT0 + OPT_GRAPHICS
    call mnt_label
    mov rcx, rax
    lea rdx, [s_lbl_gfx]
    call str_equal
    IS eax, 1
    CHECK "menus: Graphics Fancy/Fast"
    CLICK ID_CONTROLS
    ON_SCREEN screen_controls
    CHECK "menus: Controls opens"
    call ui_close_all
    call mnt_restore
    PROC_END

mnt_file:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call mnt_begin
    call mnt_keep
    xor edx, edx
    cmp byte [options_file], 0
    sete dl
    CHECK "menus: the tests use no options file"
    lea rcx, [s_opt_name]
    call mnt_slot_path
    lea rcx, [options_file]
    lea rdx, [test_path]
    call str_copy
    mov dword [opt_music], 0
    mov dword [opt_sound], 0
    mov dword [opt_invert], 1
    mov dword [opt_show_fps], 1
    mov dword [opt_bobbing], 0
    mov dword [opt_anaglyph], 1
    mov dword [opt_limit_fps], 0
    mov dword [opt_difficulty], 3
    mov dword [opt_fancy], 0
    mov ecx, 3
    call render_set_distance
    mov byte [keybind + 0], VK_UP
    mov byte [keybind + 4], 'J'
    call options_save
    IS eax, 1
    CHECK "menus: options are written"
    mov dword [opt_music], 1
    mov dword [opt_sound], 1
    mov dword [opt_invert], 0
    mov dword [opt_show_fps], 0
    mov dword [opt_bobbing], 1
    mov dword [opt_anaglyph], 0
    mov dword [opt_limit_fps], 1
    mov dword [opt_difficulty], 1
    mov dword [opt_fancy], 1
    mov ecx, 1
    call render_set_distance
    mov byte [keybind + 0], 'W'
    mov byte [keybind + 4], VK_SPACE
    call options_load
    IS [opt_music], 0
    mov ebx, edx
    IS [opt_sound], 0
    and ebx, edx
    IS [opt_invert], 1
    and ebx, edx
    IS [opt_show_fps], 1
    and ebx, edx
    IS [opt_bobbing], 0
    and ebx, edx
    IS [opt_anaglyph], 1
    and ebx, edx
    IS [opt_limit_fps], 0
    and ebx, edx
    IS [opt_difficulty], 3
    and ebx, edx
    IS [opt_fancy], 0
    and edx, ebx
    CHECK "menus: every option comes back"
    IS [opt_render], 3
    mov ebx, edx
    IS [load_radius], 3
    and edx, ebx
    CHECK "menus: the loaded render distance is applied"
    xor edx, edx
    cmp byte [keybind + 0], VK_UP
    jne .keys
    cmp byte [keybind + 4], 'J'
    jne .keys
    cmp byte [keybind + 1], 'A'
    sete dl
.keys:
    CHECK "menus: key bindings come back"
    ; nonsense is skipped line by line
    lea rcx, [options_file]
    mov edx, s_junk_end - s_junk
    lea r8, [s_junk]
    call file_write_atomic
    call options_load
    IS [opt_difficulty], 3
    mov ebx, edx
    IS [opt_sound], 0
    and ebx, edx
    IS [opt_show_fps], 1
    and ebx, edx
    xor edx, edx
    cmp byte [keybind + 4], 'J'
    sete dl
    and edx, ebx
    CHECK "menus: bad lines change nothing"
    IS [opt_render], 2
    mov ebx, edx
    xor edx, edx
    cmp byte [keybind + 6], 'Z'
    sete dl
    and edx, ebx
    CHECK "menus: the good lines among them are used"
    ; closing the options screen writes the file
    lea rcx, [screen_options]
    call ui_open
    CLICK ID_OPT0 + OPT_INVERT
    CLICK ID_DONE
    mov dword [opt_invert], 1
    call options_load
    IS [opt_invert], 0
    CHECK "menus: Done saves the options"
    lea rcx, [options_file]
    call DeleteFileA
    mov byte [options_file], 0
    call mnt_restore
    call mnt_end
    PROC_END

mnt_controls:
    PROC_BEGIN 32
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call mnt_keep
    lea rcx, [screen_controls]
    call ui_open
    mov ecx, ID_KEY0 + 4
    call mnt_label
    mov rcx, rax
    lea rdx, [s_space]
    call str_equal
    IS eax, 1
    CHECK "menus: Jump is shown on Space"
    CLICK ID_KEY0 + 4
    KEY 'J'
    xor edx, edx
    cmp byte [keybind + 4], 'J'
    sete dl
    CHECK "menus: the next key pressed is bound"
    CLICK ID_KEY0 + 4
    KEY VK_ESCAPE
    ON_SCREEN screen_controls
    mov ebx, edx
    xor edx, edx
    cmp byte [keybind + 4], 'J'
    sete dl
    and edx, ebx
    CHECK "menus: Esc cancels without binding or leaving"
    FLAGS_ARE ID_KEY0 + 4, BTN_ON
    CHECK "menus: a key of its own is not marked"
    CLICK ID_KEY0 + 4
    KEY 'W'
    FLAGS_ARE ID_KEY0 + 4, BTN_ON | BTN_ALERT
    mov ebx, edx
    FLAGS_ARE ID_KEY0 + 0, BTN_ON | BTN_ALERT
    and edx, ebx
    CHECK "menus: a key bound twice is marked on both"
    KEY VK_ESCAPE
    ON_SCREEN 0
    CHECK "menus: Esc closes the screen"
%macro NAMED 2                           ; virtual key, expected name
    mov ecx, %1
    lea rdx, LV(0)
    call options_key_name
    lea rcx, LV(0)
    lea rdx, [%2]
    call str_equal
    and ebx, eax
%endmacro
    mov ebx, 1
    NAMED VK_SPACE, s_space
    NAMED 'W', s_w
    NAMED VK_F5, s_f5
    NAMED 0x61, s_num1
    NAMED 0xBC, s_comma
    NAMED 0xFF, s_key255
    mov edx, ebx
    CHECK "menus: key names"
    call ui_close_all
    call mnt_restore
    PROC_END

mnt_death:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    call mnt_begin
    mov dword [p_dead], 1
    mov dword [p_health], 0
    lea rcx, [screen_death]
    call ui_open
    IS [game_paused], 0
    CHECK "menus: the world goes on behind the death screen"
    KEY VK_ESCAPE
    ON_SCREEN screen_death
    CHECK "menus: Esc does not skip it"
    CLICK ID_RESPAWN
    ON_SCREEN 0
    mov ebx, edx
    IS [p_dead], 0
    and ebx, edx
    IS [p_health], 20
    and edx, ebx
    CHECK "menus: Respawn brings the player back"
    mov dword [p_dead], 1
    mov dword [p_health], 0
    lea rcx, [screen_death]
    call ui_open
    CLICK ID_TITLE
    ON_SCREEN screen_title
    mov ebx, edx
    IS [save_enabled], 0
    and edx, ebx
    CHECK "menus: Title menu leaves the world"
    mov dword [p_dead], 0
    mov dword [p_health], 20
    call mnt_end
    PROC_END

mnt_shots:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    call mnt_begin
    mov r15d, 1
    lea rcx, [screen_title]
    call ui_open
    mov dword [menus_splash], 0
    lea rcx, [p_title]
    mov edx, ID_SINGLE
    call mnt_picture
    and r15d, eax
    ; a world in the first entry, the rest empty
    CLICK ID_SINGLE
    CLICK 0
    ; slots 6..9 do not exist: the other entries read "empty" in the picture
    mov dword [menus_slots + 4], 6
    mov dword [menus_slots + 8], 7
    mov dword [menus_slots + 12], 8
    mov dword [menus_slots + 16], 9
    KEY VK_ESCAPE
    CLICK ID_CHANGE
    lea rcx, [p_select]
    xor edx, edx
    call mnt_picture
    and r15d, eax
    CLICK ID_DELETE
    lea rcx, [p_delete]
    mov edx, ID_CANCEL
    call mnt_picture
    and r15d, eax
    CLICK 0
    lea rcx, [p_confirm]
    mov edx, ID_NO
    call mnt_picture
    and r15d, eax
    CLICK ID_NO
    CLICK ID_CANCEL
    CLICK ID_CANCEL
    CLICK ID_OPTIONS
    lea rcx, [p_options]
    mov edx, ID_OPT0 + OPT_DISTANCE
    call mnt_picture
    and r15d, eax
    CLICK ID_CONTROLS
    CLICK ID_KEY0 + 4
    lea rcx, [p_controls]
    mov edx, ID_DONE
    call mnt_picture
    and r15d, eax
    call ui_close_all
    ; the screens over a world
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    mov dword [pitch], __float32__(-0.25)
    lea rcx, [screen_pause]
    call ui_open
    lea rcx, [p_pause]
    mov edx, ID_BACK
    call mnt_picture
    and r15d, eax
    CLICK ID_PAUSE_OPTIONS
    lea rcx, [p_pauseopt]
    mov edx, -1
    call mnt_picture
    and r15d, eax
    call ui_close_all
    lea rcx, [screen_death]
    call ui_open
    lea rcx, [p_death]
    mov edx, ID_RESPAWN
    call mnt_picture
    and r15d, eax
    mov edx, r15d
    CHECK "menus: pictures written to build/p22_*.bmp"
    call mnt_end
    PROC_END
