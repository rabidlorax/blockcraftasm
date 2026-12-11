; Blockcraft ASM - menus: title, Select World with delete, the pause menu, the
; death screen, and the buttons the options screens share. Owner: P22 MENUS
; (art3: Blockcraft's logo, buttons, dirt wall, gradients and splash, laid out
; in its GUI pixels, 2 framebuffer pixels each).
;
; Fixed names others use: screen_pause (Esc), screen_death (P11 player_die),
; screen_title (start of the program).
;
; A menu screen is a normal screen record with menu_draw / menu_mouse and, at
; SCR_MENU, a descriptor of three procedures (ui/menus.inc): MD_LAYOUT adds
; the buttons and runs before every draw and every click, so both agree.
; For options.asm and the tests:
;   menu_button(ecx x, edx y, r8d w, r9d h, arg5 label, arg6 id, arg7 flags)
;   menu_find(ecx id) -> eax flags of that button of the top screen (-1 none),
;       ecx, edx its centre, r8 its label
;   menu_backdrop()          the darkened dirt wall
;   menus_splash is drawn tilted and pulsing, as Blockcraft draws it
;   menu_in_world() -> eax   1 if the menus lie over a world
;   menus_slots (5 x dd)     the save slot behind each of the five entries
;   menus_message (dq)       line shown on Select World, pause and death
;   menus_splash (dd)        which splash line the title shows
;   menu_loading(ecx done in thousandths or -1 while searching, edx 1 a new
;       world, r8d 1 closing)  the loading screen (main.asm presents it)
%include "common.inc"
%include "ui/menus.inc"

extern GetTickCount

global screen_pause, screen_death, screen_title
global screen_select, screen_delete, screen_confirm
global menu_draw, menu_mouse, menu_button, menu_find, menu_backdrop
global menu_in_world, menus_slots, menus_message, menus_splash
global menu_loading

INIT menus_init

%define WHITE        0x00FFFFFF
%define TEXT_COL     0x00E0E0E0          ; Blockcraft's button labels
%define HOVER_COL    0x00FFFFA0
%define OFF_COL      0x00A0A0A0
%define ALERT_COL    0x00FF5555
%define SPLASH_COL   0x00FFFF00
%define SPLASH_DARK  0x003F3F00
%define EDGE_COL     0x00120E0B          ; the loading bar's rim
%define LOAD_FILL    0x0070C04A          ; the loading bar
%define LOAD_EMPTY   0x00312D2A

%define LABEL_LEN    48
%define LOGO_X       (SCR_W / 2 - 274)   ; title_logo is 274 x 44 GUI px
%define LOGO_Y       30
%define SPLASH_X     (SCR_W / 2 + 180)   ; the splash's middle
%define SPLASH_Y     110
%define SPL_W        256                 ; splash bitmap: pitch ...
%define SPL_H        9                   ; ... and rows (8 and a shadow)

section .rdata
str_version:    db "Blockcraft Infdev", 0
str_made:       db "x86-64 assembly", 0
str_single:     db "Singleplayer", 0
str_multi:      db "Multiplayer", 0
str_options:    db "Options...", 0
str_quit:       db "Quit game", 0
str_select:     db "Select world", 0
str_delete:     db "Delete world...", 0
str_delete_head: db "Delete world", 0
str_cancel:     db "Cancel", 0
str_sure:       db "Are you sure you want to delete this world?", 0
str_lost:       db " will be lost forever!", 0
str_yes:        db "Yes", 0
str_no:         db "No", 0
str_paused:     db "Game menu", 0
str_back:       db "Back to game", 0
str_change:     db "Change world...", 0
str_over:       db "Game over!", 0
str_respawn:    db "Respawn", 0
str_title_menu: db "Title menu", 0
str_world:      db "World ", 0
str_dash:       db "  -  ", 0
str_empty:      db "  -  empty", 0
str_locked:     db " is open in another window", 0
str_in_use:     db " is in use, not deleted", 0
str_save_failed: db "Saving failed!", 0
str_generating: db "Generating level", 0
str_loading:    db "Loading level", 0
str_building:   db "Building terrain", 0
str_searching:  db "Looking for a place to start", 0
str_closing:    db "The game will close when this is done", 0
str_leave_anyway: db "Saving failed! Click again to leave anyway", 0

; our own splash lines (26 characters at most)
sp00: db "Written in pure assembly!", 0
sp01: db "No C was harmed!", 0
sp02: db "mov rax, cube", 0
sp03: db "Registers everywhere!", 0
sp04: db "Punch a tree!", 0
sp05: db "Sixty-four to a stack!", 0
sp06: db "Sixteen kinds of cloth!", 0
sp07: db "128 blocks tall!", 0
sp08: db "Never dig straight down!", 0
sp09: db "Mind the lava!", 0
sp10: db "Now with more cubes!", 0
sp11: db "Sand falls. Fast.", 0
sp12: db "Rays, not triangles!", 0
sp13: db "16-byte aligned!", 0
sp14: db "Eight stages of wheat!", 0
sp15: db "Bring a torch!", 0
align 4
sp_cos:         dd 0.939693              ; the splash leans 20 degrees
sp_sin:         dd 0.342020
sp_half:        dd 0.5
sp_two:         dd 2.0
sp_eight:       dd 8.0
sp_base:        dd 1.8
sp_wave:        dd 0.1
sp_hundred:     dd 100.0
sp_pi2:         dd 6.283185
sp_ms:          dd 0.001
align 8
splashes:
    dq sp00, sp01, sp02, sp03, sp04, sp05, sp06, sp07
    dq sp08, sp09, sp10, sp11, sp12, sp13, sp14, sp15
%define SPLASHES 16

section .data
align 4
menus_slots:    dd 1, 2, 3, 4, 5

align 8
screen_title:
    dq menu_draw, 0, 0, menu_mouse, title_open, 0
    dd SF_PAUSES, 0
    dq title_menu
screen_select:
    dq menu_draw, back_key, 0, menu_mouse, select_open, 0
    dd SF_PAUSES, 0
    dq select_menu
screen_delete:
    dq menu_draw, back_key, 0, menu_mouse, 0, 0
    dd SF_PAUSES, 0
    dq delete_menu
screen_confirm:
    dq menu_draw, back_key, 0, menu_mouse, 0, 0
    dd SF_PAUSES, 0
    dq confirm_menu
screen_pause:
    dq menu_draw, back_key, 0, menu_mouse, pause_open, 0
    dd SF_PAUSES | SF_WORLD, 0
    dq pause_menu
screen_death:                            ; no Esc: the player has to choose
    dq menu_draw, 0, 0, menu_mouse, death_open, 0
    dd SF_WORLD, 0
    dq death_menu

title_menu:     dq title_layout, title_action, title_paint
select_menu:    dq select_layout, select_action, select_paint
delete_menu:    dq delete_layout, delete_action, delete_paint
confirm_menu:   dq confirm_layout, confirm_action, confirm_paint
pause_menu:     dq pause_layout, pause_action, pause_paint
death_menu:     dq death_layout, death_action, death_paint

section .bss
alignb 8
btn_list:       resb BTN_MAX * BTN_SIZE
menus_message:  resq 1
slot_labels:    resb 5 * LABEL_LEN
slot_used:      resb 8
msg_buf:        resb 96                  ; the text menus_message points at
confirm_buf:    resb 96
btn_count:      resd 1
menus_splash:   resd 1
spl_bits:       resb SPL_W * SPL_H       ; 1 face, 2 shadow
delete_pick:    resd 1                   ; entry 0..4 being deleted
leave_warned:   resd 1                   ; a save failed once already

section .text

menus_init:
    mov dword [player_respawn_hint], 0   ; our death screen has buttons
    ret

; ================================================================ buttons
menu_button:
    PROC_BEGIN
    mov eax, [btn_count]
    cmp eax, BTN_MAX
    jae .done
    inc dword [btn_count]
    imul eax, eax, BTN_SIZE
    lea rbx, [btn_list]
    add rbx, rax
    mov [rbx + BTN_X], ecx
    mov [rbx + BTN_Y], edx
    mov [rbx + BTN_W], r8d
    mov [rbx + BTN_H], r9d
    mov rax, ARG(5)
    mov [rbx + BTN_LABEL], rax
    mov eax, ARG(6)
    mov [rbx + BTN_ID], eax
    mov eax, ARG(7)
    mov [rbx + BTN_FLAGS], eax
.done:
    PROC_END

; the buttons of the top screen
menu_layout:
    PROC_BEGIN
    mov dword [btn_count], 0
    mov rax, [ui_screen]
    test rax, rax
    jz .done
    mov rax, [rax + SCR_MENU]
    test rax, rax
    jz .done
    call [rax + MD_LAYOUT]
.done:
    PROC_END

; rax = the button under (ecx, edx) or 0. leaf: rax r8d r9d
menu_hit:
    lea rax, [btn_list]
    mov r8d, [btn_count]
.next:
    test r8d, r8d
    jz .none
    mov r9d, ecx
    sub r9d, [rax + BTN_X]
    cmp r9d, [rax + BTN_W]
    jae .skip
    mov r9d, edx
    sub r9d, [rax + BTN_Y]
    cmp r9d, [rax + BTN_H]
    jae .skip
    ret
.skip:
    add rax, BTN_SIZE
    dec r8d
    jmp .next
.none:
    xor eax, eax
    ret

menu_find:
    PROC_BEGIN
    mov r12d, ecx
    call menu_layout
    lea rbx, [btn_list]
    xor esi, esi
.next:
    cmp esi, [btn_count]
    jae .none
    cmp [rbx + BTN_ID], r12d
    je .found
    add rbx, BTN_SIZE
    inc esi
    jmp .next
.found:
    mov ecx, [rbx + BTN_W]
    shr ecx, 1
    add ecx, [rbx + BTN_X]
    mov edx, [rbx + BTN_H]
    shr edx, 1
    add edx, [rbx + BTN_Y]
    mov r8, [rbx + BTN_LABEL]
    mov eax, [rbx + BTN_FLAGS]
    jmp .done
.none:
    xor ecx, ecx
    xor edx, edx
    xor r8d, r8d
    mov eax, -1
.done:
    PROC_END

; SCR_MOUSE of every menu
menu_mouse:
    PROC_BEGIN
    cmp r8d, 1
    jne .done
    test r9d, r9d
    jz .done
    mov r12d, ecx
    mov r13d, edx
    call menu_layout
    mov ecx, r12d
    mov edx, r13d
    call menu_hit
    test rax, rax
    jz .done
    test dword [rax + BTN_FLAGS], BTN_ON
    jz .done
    mov r14d, [rax + BTN_ID]
    mov rax, [ui_screen]
    mov rsi, [rax + SCR_MENU]
    mov ecx, S_CLICK
    call sound_play_ui
    mov ecx, r14d
    call [rsi + MD_ACTION]
.done:
    PROC_END

; SCR_DRAW of every menu
menu_draw:
    PROC_BEGIN
    mov rax, [ui_screen]
    mov rsi, [rax + SCR_MENU]
    call [rsi + MD_PAINT]
    call menu_layout
    lea rbx, [btn_list]
    xor r12d, r12d
.next:
    cmp r12d, [btn_count]
    jae .done
    mov rcx, rbx
    call menu_draw_button
    add rbx, BTN_SIZE
    inc r12d
    jmp .next
.done:
    PROC_END

; fill_rect with the colour in eax
menu_box:
    sub rsp, 56
    mov [rsp + 32], eax
    call fill_rect
    add rsp, 56
    ret

%macro BOX 5                             ; x, y, w, h, colour
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    mov eax, %5
    call menu_box
%endmacro

menu_backdrop:
    jmp ui_wall

; one button (rcx), cut from Blockcraft's button art; the label centred on a
; whole GUI pixel
; r12d..r15d its rectangle, esi 0 off, 1 normal, 2 hovered
menu_draw_button:
    PROC_BEGIN
    mov rbx, rcx
    mov r12d, [rbx + BTN_X]
    mov r13d, [rbx + BTN_Y]
    mov r14d, [rbx + BTN_W]
    mov r15d, [rbx + BTN_H]
    xor esi, esi
    test dword [rbx + BTN_FLAGS], BTN_ON
    jz .frame
    mov esi, 1
    mov eax, [mouse_x]
    sub eax, r12d
    cmp eax, r14d
    jae .frame
    mov eax, [mouse_y]
    sub eax, r13d
    cmp eax, r15d
    jae .frame
    mov esi, 2
.frame:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, r15d
    mov [rsp + 32], esi
    call ui_button
    mov rcx, [rbx + BTN_LABEL]
    mov edx, 1
    call text_width
    mov edx, r14d
    sar edx, 1                       ; width in GUI px
    sub edx, eax
    lea edx, [r12 + rdx + 1]         ; (2 x + width - text + 1) / 2
    sar edx, 1
    add edx, edx
    mov r8d, r15d
    sar r8d, 1
    lea r8d, [r13 + r8 - 8]
    mov eax, OFF_COL
    test esi, esi
    jz .colour
    mov eax, TEXT_COL
    mov ecx, HOVER_COL
    cmp esi, 2
    cmove eax, ecx
    test dword [rbx + BTN_FLAGS], BTN_ALERT
    jz .colour
    mov eax, ALERT_COL
.colour:
    mov [rsp + 32], eax
    mov rcx, [rbx + BTN_LABEL]
    mov r9d, 2
    call draw_text
    PROC_END

menu_in_world:
    mov ecx, [ui_depth]
    lea rdx, [ui_stack]
    lea r8, [screen_title]
.next:
    test ecx, ecx
    jz .yes
    dec ecx
    cmp [rdx + rcx * 8], r8
    jne .next
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

%macro HEADING 3                         ; string, y, scale
    lea rcx, [%1]
    mov edx, %2
    mov r8d, %3
    mov r9d, WHITE
    call draw_text_center
%endmacro

; the line in menus_message, if any, centred at height ecx
menu_message_line:
    PROC_BEGIN
    mov edx, ecx
    mov rcx, [menus_message]
    test rcx, rcx
    jz .done
    mov r8d, 2
    mov r9d, ALERT_COL
    call draw_text_center
.done:
    PROC_END

; the loading screen: the dirt wall, what is going on, a bar and the percent
menu_loading:
    PROC_BEGIN 16
    mov r12d, ecx                    ; thousandths, -1 while searching
    mov r13d, edx                    ; a new world
    mov r14d, r8d                    ; the window is to close
    call menu_backdrop
    lea rcx, [str_loading]
    lea rax, [str_generating]
    test r13d, r13d
    cmovnz rcx, rax
    mov edx, 110
    mov r8d, 2
    mov r9d, WHITE
    call draw_text_center
    lea rcx, [str_building]
    lea rax, [str_searching]
    test r12d, r12d
    cmovs rcx, rax
    mov edx, 158
    mov r8d, 2
    mov r9d, TEXT_COL
    call draw_text_center
    BOX 118, 196, 404, 14, EDGE_COL
    BOX 120, 198, 400, 10, LOAD_EMPTY
    test r12d, r12d
    js .closing
    mov eax, r12d
    imul eax, eax, 400
    xor edx, edx
    mov ecx, 1000
    div ecx
    mov ebx, eax                     ; pixels
    BOX 120, 198, ebx, 10, LOAD_FILL
    mov eax, r12d
    xor edx, edx
    mov ecx, 10
    div ecx
    mov edx, eax
    lea rcx, LV(0)
    call str_int
    mov word [rax], '%'              ; and the terminator
    lea rcx, LV(0)
    mov edx, 220
    mov r8d, 2
    mov r9d, TEXT_COL
    call draw_text_center
.closing:
    test r14d, r14d
    jz .done
    HEADING str_closing, 262, 2
.done:
    PROC_END

; Esc = cancel / back
back_key:
    cmp ecx, VK_ESCAPE
    jne .done
    test edx, edx
    jz .done
    jmp ui_close
.done:
    ret

; ================================================================ worlds
; save the world that is being played; eax = 1 if everything was written
menus_save:
    PROC_BEGIN
    call containers_flush            ; grids and held stack are not saved
    call game_save
    test eax, eax
    jnz .done
    lea rcx, [str_save_failed]
    mov [menus_message], rcx
.done:
    PROC_END

; save and let go of the world. eax = 1 if it may be left: after a failed save
; the player has to ask twice
menus_leave:
    PROC_BEGIN
    call menus_save
    test eax, eax
    jnz .leave
    cmp dword [leave_warned], 0
    jne .leave
    mov dword [leave_warned], 1
    lea rcx, [str_leave_anyway]
    mov [menus_message], rcx
    xor eax, eax
    jmp .done
.leave:
    call save_disable
    mov eax, 1
.done:
    PROC_END

; close everything and show the title screen
menus_to_title:
    PROC_BEGIN
    call ui_close_all
    lea rcx, [screen_title]
    call ui_open
    PROC_END

; start playing save slot ecx (the world is made if the slot is empty)
menus_play:
    PROC_BEGIN
    mov ebx, ecx
    call player_state_reset          ; nothing of the last world's player
    xor eax, eax
    mov [p_dead], eax
    mov [yaw], eax
    mov [pitch], eax
    mov [vel_x], eax
    mov [vel_y], eax
    mov [vel_z], eax
    mov [flying], eax
    mov [on_ground], eax
    mov [slot], eax
    mov [view_mode], eax
    mov [tick_accum], eax
    mov [msg_timer], eax
    mov [name_timer], eax
    mov ecx, ebx
    call game_open_world
    call ui_close_all
    PROC_END

; look at the five slots: labels and which hold a world
menus_refresh:
    PROC_BEGIN
    xor ebx, ebx
.slot:
    imul eax, ebx, LABEL_LEN
    lea rdi, [slot_labels]
    add rdi, rax
    mov rcx, rdi
    lea rdx, [str_world]
    call str_copy
    mov rcx, rax
    lea edx, [rbx + 1]
    call str_int
    mov rsi, rax
    lea rax, [menus_slots]
    mov r12d, [rax + rbx * 4]
    mov ecx, r12d
    call save_world_exists
    lea rcx, [slot_used]
    mov [rcx + rbx], al
    test al, al
    jz .empty
    mov rcx, rsi
    lea rdx, [str_dash]
    call str_copy
    mov rsi, rax
    mov ecx, r12d
    call save_world_size
    mov rdx, rax
    mov rcx, rsi
    call save_format_size
    jmp .next
.empty:
    mov rcx, rsi
    lea rdx, [str_empty]
    call str_copy
.next:
    inc ebx
    cmp ebx, 5
    jb .slot
    PROC_END

; buffer r8 = "World <ecx + 1>" followed by string rdx; rax = the buffer
world_line:
    PROC_BEGIN
    mov ebx, ecx
    mov rsi, rdx
    mov rdi, r8
    mov rcx, rdi
    lea rdx, [str_world]
    call str_copy
    mov rcx, rax
    lea edx, [rbx + 1]
    call str_int
    mov rcx, rax
    mov rdx, rsi
    call str_copy
    mov rax, rdi
    PROC_END

; ================================================================ title
title_open:
    PROC_BEGIN
    call GetTickCount
    shr eax, 4                       ; the clock moves in steps of 15 ms
    xor edx, edx
    mov ecx, SPLASHES
    div ecx
    mov [menus_splash], edx
    PROC_END

title_layout:
    PROC_BEGIN
    BUTTON 120, 166, 400, 40, str_single, ID_SINGLE, BTN_ON
    BUTTON 120, 214, 400, 40, str_multi, ID_MULTI, 0
    BUTTON 120, 286, 196, 40, str_options, ID_OPTIONS, BTN_ON
    BUTTON 324, 286, 196, 40, str_quit, ID_QUIT, BTN_ON
    PROC_END

title_action:
    PROC_BEGIN
    cmp ecx, ID_SINGLE
    jne .not_single
    lea rcx, [screen_select]
    call ui_open
    jmp .done
.not_single:
    cmp ecx, ID_OPTIONS
    jne .not_options
    lea rcx, [screen_options]
    call ui_open
    jmp .done
.not_options:
    cmp ecx, ID_QUIT
    jne .done
    mov dword [quit_flag], 1
.done:
    PROC_END

; the splash line into spl_bits: shadow first, the letters over it
; r12 string, r13d pen, r14d 0 shadow pass / 1 face pass
spl_raster:
    PROC_BEGIN
    mov r12, rcx
    lea rdi, [spl_bits]
    xor eax, eax
    mov ecx, SPL_W * SPL_H / 8
    rep stosq
    xor r14d, r14d
.pass:
    mov rsi, r12
    xor r13d, r13d
.char:
    movzx eax, byte [rsi]
    test eax, eax
    jz .pass_end
    sub eax, 32
    cmp eax, 126 - 32
    ja .skip
    cmp r13d, SPL_W - 10
    jae .skip
    lea rcx, [uiart_font]
    lea r8, [rcx + rax * 8]          ; the glyph
    lea rcx, [uiart_font_adv]
    movzx r15d, byte [rcx + rax]     ; its advance
    xor ebx, ebx                     ; row
.row:
    movzx edx, byte [r8 + rbx]
    xor ecx, ecx                     ; column
.column:
    mov eax, 7
    sub eax, ecx
    bt edx, eax
    jnc .next
    mov eax, ebx
    mov edi, 2                       ; shadow: one down, one right
    test r14d, r14d
    jnz .face
    inc eax
    imul eax, eax, SPL_W
    lea eax, [rax + rcx + 1]
    jmp .put
.face:
    mov edi, 1
    imul eax, eax, SPL_W
    add eax, ecx
.put:
    add eax, r13d
    lea r9, [spl_bits]
    mov [r9 + rax], dil
.next:
    inc ecx
    cmp ecx, 8
    jb .column
    inc ebx
    cmp ebx, 8
    jb .row
    add r13d, r15d
.skip:
    inc rsi
    jmp .char
.pass_end:
    inc r14d
    cmp r14d, 2
    jb .pass
    PROC_END

; the splash line, yellow, leaning 20 degrees and pulsing over the logo's
; lower right (menus.js): scale (1.8 - |sin| / 10) * 100 / (width + 32)
; LV(0) 1 / (2 x scale), LV(4) half the width, LV(8) text width, LV(12) reach
draw_splash:
    PROC_BEGIN 32
    mov eax, [menus_splash]
    and eax, SPLASHES - 1
    lea rcx, [splashes]
    mov rsi, [rcx + rax * 8]
    mov rcx, rsi
    call spl_raster
    mov rcx, rsi
    mov edx, 1
    call text_width
    mov ebx, eax                     ; width, GUI px
    mov LV(8), eax
    shr eax, 1
    cvtsi2ss xmm0, eax
    movss LV(4), xmm0
    call GetTickCount
    xor edx, edx
    mov ecx, 1000
    div ecx                          ; edx milliseconds of the second
    cvtsi2ss xmm0, edx
    mulss xmm0, [sp_ms]
    mulss xmm0, [sp_pi2]
    call math_sincos
    mulss xmm0, [sp_wave]
    mulss xmm0, xmm0                 ; |x| = sqrt(x * x)
    sqrtss xmm0, xmm0
    movss xmm1, [sp_base]
    subss xmm1, xmm0
    mulss xmm1, [sp_hundred]
    lea eax, [rbx + 32]
    cvtsi2ss xmm2, eax
    divss xmm1, xmm2                 ; the scale f
    mulss xmm1, [sp_two]             ; framebuffer px per text px
    lea eax, [rbx + 24]
    shr eax, 1
    cvtsi2ss xmm0, eax
    mulss xmm0, xmm1
    cvttss2si eax, xmm0
    mov LV(12), eax
    movss xmm0, [sp_two]
    mulss xmm0, [sp_half]            ; 1.0
    divss xmm0, xmm1
    movss LV(0), xmm0

    mov r12d, SPLASH_Y
    sub r12d, LV(12)                 ; row
    xor eax, eax
    test r12d, r12d
    cmovs r12d, eax
.line:
    mov eax, SPLASH_Y
    add eax, LV(12)
    cmp r12d, eax
    jge .done
    cmp r12d, SCR_H
    jge .done
    mov r13d, SPLASH_X
    sub r13d, LV(12)                 ; column
.dot:
    mov eax, SPLASH_X
    add eax, LV(12)
    cmp r13d, eax
    jge .line_next
    cmp r13d, SCR_W
    jge .line_next
    mov eax, r13d
    sub eax, SPLASH_X
    cvtsi2ss xmm0, eax
    addss xmm0, [sp_half]            ; dx
    mov eax, r12d
    sub eax, SPLASH_Y
    cvtsi2ss xmm1, eax
    addss xmm1, [sp_half]            ; dy
    movaps xmm2, xmm0
    mulss xmm2, [sp_cos]
    movaps xmm3, xmm1
    mulss xmm3, [sp_sin]
    subss xmm2, xmm3
    mulss xmm2, LV(0)
    addss xmm2, LV(4)                ; u
    mulss xmm0, [sp_sin]
    mulss xmm1, [sp_cos]
    addss xmm0, xmm1
    mulss xmm0, LV(0)
    addss xmm0, [sp_eight]           ; v
    xorps xmm3, xmm3
    comiss xmm2, xmm3
    jb .dot_next
    comiss xmm0, xmm3
    jb .dot_next
    cvttss2si eax, xmm0
    cmp eax, SPL_H
    jae .dot_next
    cvttss2si ecx, xmm2
    cmp ecx, SPL_W
    jae .dot_next
    imul eax, eax, SPL_W
    add eax, ecx
    lea rcx, [spl_bits]
    movzx eax, byte [rcx + rax]
    test eax, eax
    jz .dot_next
    mov edx, SPLASH_COL
    mov ecx, SPLASH_DARK
    cmp eax, 2
    cmove edx, ecx
    imul eax, r12d, SCR_W
    add eax, r13d
    lea rcx, [framebuf]
    mov [rcx + rax * 4], edx
.dot_next:
    inc r13d
    jmp .dot
.line_next:
    inc r12d
    jmp .line
.done:
    PROC_END

title_paint:
    PROC_BEGIN
    call menu_backdrop
    xor ecx, ecx                     ; Blockcraft's haze above, dusk below
    mov edx, SCR_H
    mov r8d, 0x80FFFFFF
    mov r9d, 0x00FFFFFF
    call ui_gradient
    xor ecx, ecx
    mov edx, SCR_H
    xor r8d, r8d
    mov r9d, 0x80000000
    call ui_gradient
    lea rcx, [uiart_logo]
    mov edx, LOGO_X
    mov r8d, LOGO_Y
    mov r9d, 2
    call ui_image
    call draw_splash
    lea rcx, [str_version]
    mov edx, 4
    mov r8d, SCR_H - 20
    mov r9d, 2
    mov dword [rsp + 32], WHITE
    call draw_text
    lea rcx, [str_made]
    mov edx, 2
    call text_width
    mov edx, SCR_W - 4
    sub edx, eax
    lea rcx, [str_made]
    mov r8d, SCR_H - 20
    mov r9d, 2
    mov dword [rsp + 32], WHITE
    call draw_text
    PROC_END

; ================================================================ select world
select_open:
    PROC_BEGIN
    mov qword [menus_message], 0
    call menus_refresh
    PROC_END

select_layout:
    PROC_BEGIN
    xor ebx, ebx
    xor r13d, r13d                   ; is there a world at all
.slot:
    lea rcx, [slot_used]
    movzx eax, byte [rcx + rbx]
    or r13d, eax
    imul esi, ebx, LABEL_LEN
    lea rax, [slot_labels]
    add rsi, rax
    imul r12d, ebx, 44
    add r12d, 56
    BUTTON 120, r12d, 400, 40, rsi, ebx, BTN_ON
    inc ebx
    cmp ebx, 5
    jb .slot
    BUTTON 12, 304, 300, 40, str_delete, ID_DELETE, r13d
    BUTTON 328, 304, 300, 40, str_cancel, ID_CANCEL, BTN_ON
    PROC_END

select_action:
    PROC_BEGIN
    cmp ecx, 5
    jae .other
    mov ebx, ecx
    lea rax, [menus_slots]
    mov r12d, [rax + rbx * 4]
    mov ecx, r12d
    call save_slot_locked
    test eax, eax
    jnz .locked
    mov ecx, r12d
    call menus_play
    jmp .done
.locked:
    mov ecx, ebx
    lea rdx, [str_locked]
    lea r8, [msg_buf]
    call world_line
    mov [menus_message], rax
    jmp .done
.other:
    cmp ecx, ID_DELETE
    jne .cancel
    lea rcx, [screen_delete]
    call ui_open
    jmp .done
.cancel:
    call ui_close
.done:
    PROC_END

select_paint:
    PROC_BEGIN
    call menu_backdrop
    HEADING str_select, 28, 2
    mov ecx, 280
    call menu_message_line
    PROC_END

; ---------------------------------------------------------------- delete
delete_layout:
    PROC_BEGIN
    xor ebx, ebx
.slot:
    lea rcx, [slot_used]
    movzx r13d, byte [rcx + rbx]     ; only a world can be deleted
    imul esi, ebx, LABEL_LEN
    lea rax, [slot_labels]
    add rsi, rax
    imul r12d, ebx, 44
    add r12d, 56
    BUTTON 120, r12d, 400, 40, rsi, ebx, r13d
    inc ebx
    cmp ebx, 5
    jb .slot
    BUTTON 120, 304, 400, 40, str_cancel, ID_CANCEL, BTN_ON
    PROC_END

delete_action:
    PROC_BEGIN
    cmp ecx, 5
    jae .cancel
    mov [delete_pick], ecx
    lea rcx, [screen_confirm]
    call ui_open
    jmp .done
.cancel:
    call ui_close
.done:
    PROC_END

delete_paint:
    PROC_BEGIN
    call menu_backdrop
    HEADING str_delete_head, 28, 2
    PROC_END

confirm_layout:
    PROC_BEGIN
    BUTTON 10, 252, 300, 40, str_yes, ID_YES, BTN_ON
    BUTTON 330, 252, 300, 40, str_no, ID_NO, BTN_ON
    PROC_END

confirm_action:
    PROC_BEGIN
    cmp ecx, ID_YES
    jne .no
    mov eax, [delete_pick]
    lea rcx, [menus_slots]
    mov ecx, [rcx + rax * 4]
    call save_delete_world
    mov ebx, eax
    call menus_refresh
    mov qword [menus_message], 0
    test ebx, ebx
    jnz .close
    mov ecx, [delete_pick]
    lea rdx, [str_in_use]
    lea r8, [msg_buf]
    call world_line
    mov [menus_message], rax
.close:
    call ui_close                    ; back past the delete list
    call ui_close
    jmp .done
.no:
    call ui_close
.done:
    PROC_END

confirm_paint:
    PROC_BEGIN
    call menu_backdrop
    HEADING str_sure, 140, 2
    mov ecx, [delete_pick]
    lea rdx, [str_lost]
    lea r8, [confirm_buf]
    call world_line
    mov rcx, rax
    mov edx, 180
    mov r8d, 2
    mov r9d, WHITE
    call draw_text_center
    PROC_END

; ================================================================ pause
; the game stands still, so no autosave runs: save now
pause_open:
    PROC_BEGIN
    mov dword [leave_warned], 0
    mov qword [menus_message], 0
    call menus_save
    PROC_END

pause_layout:
    PROC_BEGIN
    BUTTON 120, 106, 400, 40, str_options, ID_PAUSE_OPTIONS, BTN_ON
    BUTTON 120, 154, 400, 40, str_back, ID_BACK, BTN_ON
    BUTTON 120, 202, 400, 40, str_change, ID_CHANGE, BTN_ON
    BUTTON 120, 250, 400, 40, str_quit, ID_PAUSE_QUIT, BTN_ON
    PROC_END

pause_action:
    PROC_BEGIN
    cmp ecx, ID_BACK
    jne .not_back
    call ui_close
    jmp .done
.not_back:
    cmp ecx, ID_PAUSE_OPTIONS
    jne .not_options
    lea rcx, [screen_options]
    call ui_open
    jmp .done
.not_options:
    mov ebx, ecx
    call menus_leave
    test eax, eax
    jz .done
    cmp ebx, ID_PAUSE_QUIT
    je .quit
    call menus_to_title              ; so that Cancel leads to the title
    lea rcx, [screen_select]
    call ui_open
    jmp .done
.quit:
    mov dword [quit_flag], 1
.done:
    PROC_END

pause_paint:
    PROC_BEGIN
    call dim_screen
    HEADING str_paused, 80, 2
    mov ecx, 300
    call menu_message_line
    PROC_END

; ================================================================ death
death_open:
    mov dword [leave_warned], 0
    mov qword [menus_message], 0
    ret

death_layout:
    PROC_BEGIN
    BUTTON 120, 200, 400, 40, str_respawn, ID_RESPAWN, BTN_ON
    BUTTON 120, 248, 400, 40, str_title_menu, ID_TITLE, BTN_ON
    PROC_END

death_action:
    PROC_BEGIN
    cmp ecx, ID_RESPAWN
    jne .title
    call player_respawn
    call ui_close_all
    jmp .done
.title:
    call menus_leave                 ; the world keeps its dead player: the
    test eax, eax                    ; death screen is back when it is loaded
    jz .done
    call menus_to_title
.done:
    PROC_END

death_paint:
    PROC_BEGIN
    xor ecx, ecx                     ; Blockcraft's red veil
    mov edx, SCR_H
    mov r8d, 0x60500000
    mov r9d, 0xA0803030
    call ui_gradient
    HEADING str_over, 120, 4
    mov ecx, 300
    call menu_message_line
    PROC_END
