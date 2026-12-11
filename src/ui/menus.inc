; Blockcraft ASM - records and ids shared by menus.asm, options.asm and the
; menu tests. Owner: P22 MENUS. `%include "ui/menus.inc"`.
%ifndef MENUS_INC
%define MENUS_INC

; a menu screen keeps its descriptor in the spare bytes of the screen record
%define SCR_MENU     56                  ; dq -> MD_*
%define MD_LAYOUT    0                   ; dq void layout(): menu_button calls
%define MD_ACTION    8                   ; dq void action(ecx button id)
%define MD_PAINT     16                  ; dq void paint(): under the buttons

%define BTN_X        0
%define BTN_Y        4
%define BTN_W        8
%define BTN_H        12
%define BTN_LABEL    16                  ; dq string
%define BTN_FLAGS    24
%define BTN_ID       28
%define BTN_SIZE     32
%define BTN_MAX      32

%define BTN_ON       1                   ; can be clicked
%define BTN_ALERT    2                   ; label in red (a key bound twice)

; button ids (select and delete use 0..4 for the five worlds)
%define ID_SINGLE    100
%define ID_MULTI     101
%define ID_OPTIONS   102
%define ID_QUIT      103
%define ID_DELETE    110
%define ID_CANCEL    111
%define ID_YES       120
%define ID_NO        121
%define ID_PAUSE_OPTIONS 130
%define ID_BACK      131
%define ID_CHANGE    132
%define ID_PAUSE_QUIT 133
%define ID_RESPAWN   140
%define ID_TITLE     141
%define ID_OPT0      200                 ; + OPT_* row of the options screen
%define ID_CONTROLS  210
%define ID_DONE      211
%define ID_KEY0      220                 ; + keybind index

%define OPT_MUSIC    0
%define OPT_SOUND    1
%define OPT_INVERT   2
%define OPT_FPS      3
%define OPT_DISTANCE 4
%define OPT_BOBBING  5
%define OPT_ANAGLYPH 6
%define OPT_LIMIT    7
%define OPT_DIFFICULTY 8
%define OPT_GRAPHICS 9
%define OPT_ROWS     10

; keybind[] indices (state.asm)
%define KEYS_SHOWN   8                   ; forward left back right jump
                                         ; inventory drop view-distance

; BUTTON x, y, w, h, label, id, flags - inside a PROC_BEGIN layout procedure;
; no argument may be rax / eax
%macro BUTTON 7
    lea rax, [%5]
    mov [rsp + 32], rax
    mov dword [rsp + 40], %6
    mov dword [rsp + 48], %7
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call menu_button
%endmacro

%endif
