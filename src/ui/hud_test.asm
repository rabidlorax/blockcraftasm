; Blockcraft ASM - tests of the drawing primitives and the HUD. Owner: P21 HUD.
; "hud: review pictures" also leaves build/p21_*.bmp: the HUD over the world at
; 20, 7 and 0 hp, with the text block, under water, and a sheet of the font and
; of block icons and stacks.
%include "testlib.inc"

extern CreateFileA, WriteFile, CloseHandle

; the places hud.asm draws at, and the colours of Blockcraft's HUD art there
%define HT_X        138                   ; left edge of hotbar and hearts
%define HT_BAR_Y    282
%define HT_BUB_Y    262                   ; armour (left) and bubbles (right)
%define HT_AIR_X    484                   ; the rightmost (first) bubble
%define HT_BG       0x00203040
%define HT_RED      0x00FB1B18
%define HT_HOLLOW   0x00292929
%define HT_PALE     0x00FDA0A0
%define HT_PLATE    0x00B7B7C5
%define HT_NOPLATE  0x003E3E3E
%define HT_BUBBLE   0x000B93FB
%define HT_POP      0x000B93FB
%define HT_CROSS    0x00DDCDBD            ; |HT_BG - the crosshair's #FDFDFD|

TEST hudt_stack,  "hud: a stack shows icon, count and wear bar"
TEST hudt_hearts, "hud: ten hearts follow the hp"
TEST hudt_armour, "hud: armour bar only while armour is worn"
TEST hudt_air,    "hud: air bubbles only with the eye under water"
TEST hudt_cross,  "hud: the crosshair inverts what is behind it"
TEST hudt_debug,  "hud: the text block follows Show FPS"
TEST hudt_shots,  "hud: review pictures"

; eax = the pixel at (x, y)
%macro PX 2
    mov eax, [framebuf + ((%2) * SCR_W + (%1)) * 4]
%endmacro
; clear r14d unless the pixel at (x, y) has the colour
%macro WANT 3
    PX %1, %2
    cmp eax, %3
    je %%good
    xor r14d, r14d
%%good:
%endmacro
; report r14d and start over
%macro REPORT 1
    mov edx, r14d
    CHECK %1
    mov r14d, 1
%endmacro

section .rdata align=16
hudt_one:      dd 1.0
hudt_p20:      db "build/p21_hud20.bmp", 0
hudt_p7:       db "build/p21_hud7.bmp", 0
hudt_p0:       db "build/p21_hud0.bmp", 0
hudt_pdebug:   db "build/p21_debug.bmp", 0
hudt_pwater:   db "build/p21_water.bmp", 0
hudt_psheet:   db "build/p21_sheet.bmp", 0
hudt_abc1:     db "ABCDEFGHIJKLMNOPQRSTUVWXYZ 0123456789", 0
hudt_abc2:     db "abcdefghijklmnopqrstuvwxyz ", 34, "#$%&'()*+,-./", 0
hudt_abc3:     db ":;<=>?@[\]^_`{|}~ Pickaxe, jogging quickly!", 0
; the pictures' hotbar: id, count, damage
hudt_bar:
    dw I_IRON_PICK, 1, 0
    dw I_STONE_PICK, 1, 24
    dw I_WOOD_SWORD, 1, 30
    dw B_COBBLE, 64, 0
    dw B_CHEST, 2, 0
    dw B_FURNACE, 1, 0
    dw B_WORKBENCH, 12, 0
    dw B_SLAB, 5, 0
    dw I_ARROW, 33, 0
align 4
hudt_bmp:
    db "BM"
    dd 54 + SCR_W * SCR_H * 4
    dw 0, 0
    dd 54
    dd 40, SCR_W, -SCR_H
    dw 1, 32
    dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0

section .text

; the whole screen one flat colour
hudt_clear:
    lea rdx, [framebuf]
    mov ecx, SCR_W * SCR_H
.pixel:
    mov dword [rdx + rcx * 4 - 4], HT_BG
    dec ecx
    jnz .pixel
    ret

; clear and draw the HUD, a whole second after the last time
hudt_frame:
    PROC_BEGIN
    call hudt_clear
    movss xmm0, [hudt_one]
    call draw_hud
    PROC_END

; eax = 1 if the 40x40 squares at (ecx, edx) and (r8d, r9d) are equal
hudt_same:
    PROC_BEGIN
    imul edx, edx, SCR_W
    add edx, ecx
    imul r9d, r9d, SCR_W
    add r9d, r8d
    lea rax, [framebuf]
    lea rsi, [rax + rdx * 4]
    lea rdi, [rax + r9 * 4]
    mov ebx, 40
.row:
    mov ecx, 40
    push rsi
    push rdi
    repe cmpsd
    pop rdi
    pop rsi
    jne .differ
    add rsi, SCR_W * 4
    add rdi, SCR_W * 4
    dec ebx
    jnz .row
    mov eax, 1
    jmp .done
.differ:
    xor eax, eax
.done:
    PROC_END

; eax = pixels of colour r8d in the 24x16 box at (ecx, edx)
hudt_countpx:
    imul edx, edx, SCR_W
    add edx, ecx
    lea r9, [framebuf]
    lea r9, [r9 + rdx * 4]
    xor eax, eax
    mov edx, 16
.row:
    mov ecx, 24
.pixel:
    cmp [r9 + rcx * 4 - 4], r8d
    jne .next
    inc eax
.next:
    dec ecx
    jnz .pixel
    add r9, SCR_W * 4
    dec edx
    jnz .row
    ret

; draw the stack at LV(0) of the caller (rcx = record) with id, count, damage
; (edx, r8d, r9d) at (x, y) = arg5, arg6
hudt_put:
    PROC_BEGIN
    mov qword [rcx], 0
    mov [rcx + ST_ID], dx
    mov [rcx + ST_COUNT], r8b
    mov [rcx + ST_DMG], r9w
    mov r8, rcx
    mov ecx, ARG(5)
    mov edx, ARG(6)
    call draw_stack
    PROC_END

%macro PUT_STACK 5                       ; id, count, damage, x, y
    mov dword [rsp + 32], %4
    mov dword [rsp + 40], %5
    lea rcx, LV(0)
    mov edx, %1
    mov r8d, %2
    mov r9d, %3
    call hudt_put
%endmacro
%macro ICON 3                            ; id, x, y
    mov ecx, %2
    mov edx, %3
    mov r8d, %1
    call draw_item_icon
%endmacro
%macro SAME 4                            ; clear r14d unless the squares match
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call hudt_same
    and r14d, eax
%endmacro

hudt_stack:
    PROC_BEGIN 16
    call hudt_clear
    mov r14d, 1
    ICON I_ARROW, 100, 100
    PUT_STACK I_ARROW, 1, 0, 200, 100
    SAME 100, 100, 200, 100
    PUT_STACK I_ARROW, 12, 0, 300, 100
    mov ecx, 100
    mov edx, 100
    mov r8d, 300
    mov r9d, 100
    call hudt_same
    xor eax, 1
    and r14d, eax
    mov ecx, 310                         ; white digits at the lower right
    mov edx, 118
    mov r8d, 0x00FFFFFF
    call hudt_countpx
    cmp eax, 40
    jae .digits
    xor r14d, r14d
.digits:
    REPORT "hud: a count is drawn only above one"

    ICON I_IRON_PICK, 100, 160
    PUT_STACK I_IRON_PICK, 1, 0, 200, 160
    SAME 100, 160, 200, 160
    REPORT "hud: an unused tool has no wear bar"
    PUT_STACK I_IRON_PICK, 1, 1, 300, 160
    WANT 329, 186, 0x0004FF00            ; almost full and green
    WANT 329, 189, 0x00000000            ; on its black back
    PUT_STACK I_IRON_PICK, 1, 120, 400, 160
    WANT 404, 186, 0x00FF2400            ; short and red
    WANT 406, 186, 0x00000000            ; the black behind the rest
    REPORT "hud: wear bar shrinks from green to red"

    PUT_STACK 0, 0, 0, 500, 100
    mov ecx, 500
    mov edx, 100
    mov r8d, HT_BG
    call hudt_countpx
    cmp eax, 24 * 16
    je .empty
    xor r14d, r14d
.empty:
    REPORT "hud: an empty stack draws nothing"
    PROC_END

; r14d &= hearts: from heart %1 to heart %2-1 the left half is %3, right %4
%macro HEARTS 4
    %assign %%i %1
    %rep (%2) - (%1)
        WANT HT_X + 16 * %%i + 4, HT_BAR_Y + 6, %3
        WANT HT_X + 16 * %%i + 12, HT_BAR_Y + 6, %4
        %assign %%i %%i + 1
    %endrep
%endmacro

hudt_hearts:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 2
    call t_world
    mov r14d, 1
    mov dword [p_armor_pts], 0
    mov dword [p_health], 20
    call hudt_frame
    call hudt_frame
    HEARTS 0, 10, HT_RED, HT_RED
    REPORT "hud: 20 hp are ten full hearts"

    mov dword [p_health], 7
    call hudt_frame                      ; just hit: the bright phase
    WANT HT_X + 2, HT_BAR_Y, 0x00FDFDFD
    HEARTS 0, 3, HT_RED, HT_RED
    HEARTS 4, 10, HT_PALE, HT_PALE
    REPORT "hud: lost hp show pale in a white frame"
    call hudt_frame                      ; a second later
    WANT HT_X + 2, HT_BAR_Y, 0x00010101
    HEARTS 0, 3, HT_RED, HT_RED
    HEARTS 3, 4, HT_RED, HT_HOLLOW
    HEARTS 4, 10, HT_HOLLOW, HT_HOLLOW
    REPORT "hud: 7 hp are three and a half hearts"

    mov dword [p_health], 0
    call hudt_frame
    call hudt_frame
    HEARTS 0, 10, HT_HOLLOW, HT_HOLLOW   ; (shivering or not)
    REPORT "hud: 0 hp are ten empty hearts"
    mov dword [p_health], 20
    PROC_END

%macro PLATES 4                          ; from, to, left colour, right colour
    %assign %%i %1
    %rep (%2) - (%1)
        WANT HT_X + 16 * %%i + 4, HT_BUB_Y + 6, %3
        WANT HT_X + 16 * %%i + 12, HT_BUB_Y + 6, %4
        %assign %%i %%i + 1
    %endrep
%endmacro

hudt_armour:
    PROC_BEGIN
    mov r14d, 1
    mov dword [p_armor_pts], 0
    call hudt_frame
    PLATES 0, 10, HT_BG, HT_BG
    REPORT "hud: no armour, no armour bar"
    mov dword [p_armor_pts], 20
    call hudt_frame
    PLATES 0, 10, HT_PLATE, HT_PLATE
    REPORT "hud: 20 armour points are ten plates"
    mov dword [p_armor_pts], 7
    call hudt_frame
    PLATES 0, 3, HT_PLATE, HT_PLATE
    PLATES 3, 4, HT_PLATE, HT_NOPLATE
    PLATES 4, 10, HT_NOPLATE, HT_NOPLATE
    REPORT "hud: 7 armour points fill three and a half from the left"
    mov dword [p_armor_pts], 0
    PROC_END

%macro BUBBLES 3                         ; from, to, colour
    %assign %%i %1
    %rep (%2) - (%1)
        WANT HT_AIR_X - 16 * %%i + 2, HT_BUB_Y + 6, %3
        %assign %%i %%i + 1
    %endrep
%endmacro
%macro WATER_AT_EYE 1
    mov ecx, 8                           ; STAND is relative to the origin
    add ecx, [world_origin_x]
    mov edx, 91
    mov r8d, 8
    add r8d, [world_origin_z]
    mov r9d, %1
    call world_set_raw
%endmacro

hudt_air:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 2
    call t_world
    STAND 8.5, 90.0, 8.5, 0.0, 0.0
    mov r14d, 1
    WATER_AT_EYE 0
    mov dword [p_air], 300
    call hudt_frame
    BUBBLES 0, 10, HT_BG
    REPORT "hud: no bubbles out of water"
    WATER_AT_EYE B_WATER
    call hudt_frame
    BUBBLES 0, 10, HT_BUBBLE
    REPORT "hud: ten bubbles with full air"
    mov dword [p_air], 151
    call hudt_frame
    BUBBLES 0, 5, HT_BUBBLE
    WANT HT_AIR_X - 16 * 5, HT_BUB_Y + 8, HT_POP
    BUBBLES 6, 10, HT_BG
    REPORT "hud: half the air is five bubbles and one bursting"
    mov dword [p_air], -5
    call hudt_frame
    BUBBLES 0, 10, HT_BG
    REPORT "hud: no bubbles once the air is gone"
    mov dword [p_air], 300
    PROC_END

hudt_cross:
    PROC_BEGIN
    mov r14d, 1
    call hudt_frame
    WANT 320, 180, HT_CROSS              ; Blockcraft's crosshair, 15 GUI px
    WANT 321, 172, HT_CROSS
    WANT 320, 189, HT_CROSS
    WANT 312, 180, HT_CROSS
    WANT 329, 181, HT_CROSS
    WANT 322, 182, HT_BG
    WANT 320, 170, HT_BG
    WANT 300, 180, HT_BG
    REPORT "hud: the crosshair inverts each of its pixels once"
    mov qword [ui_screen], 1             ; any screen
    call hudt_frame
    mov qword [ui_screen], 0
    WANT 320, 180, HT_BG
    REPORT "hud: no crosshair behind a screen"
    PROC_END

; eax = 1 if the top 80 rows are all the background
hudt_top_clear:
    lea rdx, [framebuf]
    mov ecx, SCR_W * 80
.pixel:
    cmp dword [rdx + rcx * 4 - 4], HT_BG
    jne .no
    dec ecx
    jnz .pixel
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

hudt_debug:
    PROC_BEGIN
    mov r14d, 1
    mov dword [msg_timer], 0
    mov dword [opt_show_fps], 0
    call hudt_frame
    call hudt_top_clear
    and r14d, eax
    REPORT "hud: no text block without Show FPS"
    mov dword [opt_show_fps], 1
    call hudt_frame
    call hudt_frame
    WANT 4, 4, 0x00E0E0E0                ; the B of Blockcraft
    mov ecx, SCR_W - 28                  ; the end of "Used memory: ... MB"
    mov edx, 24
    mov r8d, 0x00E0E0E0
    call hudt_countpx
    test eax, eax
    jnz .memory
    xor r14d, r14d
.memory:
    REPORT "hud: Show FPS draws the version and memory lines"
    mov dword [opt_show_fps], 0
    PROC_END

; ---------------------------------------------------------------- pictures
; write framebuf as a BMP to path rcx (nothing if the folder is missing)
hudt_save:
    PROC_BEGIN 16
    mov edx, 0x40000000                  ; GENERIC_WRITE
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp + 32], 2              ; CREATE_ALWAYS
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .done
    mov rbx, rax
    mov rcx, rbx
    lea rdx, [hudt_bmp]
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
.done:
    PROC_END

; the world with the HUD over it, saved to path rcx
hudt_view:
    PROC_BEGIN
    mov rbx, rcx
    call pick_target
    call render_frame
    xorps xmm0, xmm0
    call draw_hud
    mov rcx, rbx
    call hudt_save
    PROC_END

%macro TEXT 5                            ; string, x, y, scale, colour
    mov dword [rsp + 32], %5
    lea rcx, [%1]
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call draw_text
%endmacro

hudt_shots:
    PROC_BEGIN 16
    mov ecx, 12345
    mov edx, 4
    call t_world
    lea rsi, [hudt_bar]
    lea rdi, [inv_main]
    mov ebx, INV_HOTBAR
.fill:
    mov qword [rdi], 0
    mov ax, [rsi]
    mov [rdi + ST_ID], ax
    mov al, [rsi + 2]
    mov [rdi + ST_COUNT], al
    mov ax, [rsi + 4]
    mov [rdi + ST_DMG], ax
    add rsi, 6
    add rdi, STACK_SIZE
    dec ebx
    jnz .fill
    mov dword [slot], 1
    mov dword [name_timer], __float32__(2.0)
    mov dword [msg_timer], 0
    mov dword [p_health], 20
    mov dword [p_armor_pts], 15
    lea rcx, [hudt_p20]
    call hudt_view

    mov dword [opt_show_fps], 1
    call hudt_frame                      ; counts the chunks
    mov dword [hud_particle_count], 0
    lea rcx, [hudt_pdebug]
    call hudt_view
    mov dword [opt_show_fps], 0

    mov dword [p_health], 7
    mov dword [p_armor_pts], 7
    call hudt_frame                      ; past the flash
    mov dword [name_timer], 0
    lea rcx, [hudt_p7]
    call hudt_view

    mov dword [p_health], 0
    mov dword [p_armor_pts], 0
    call hudt_frame
    lea rcx, [hudt_p0]
    call hudt_view

    ; a pool around the player's head
    mov r12d, -3
.x:
    mov r13d, -3
.z:
    mov r14d, -1
.y:
    roundss xmm0, [player_x], 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    add ecx, r12d
    roundss xmm0, [player_y], 1
    cvttss2si edx, xmm0
    add edx, r14d
    roundss xmm0, [player_z], 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    add r8d, r13d
    mov r9d, B_WATER
    cmp r14d, 0
    jge .water
    mov r9d, B_SAND
.water:
    call world_set_raw
    inc r14d
    cmp r14d, 3
    jle .y
    inc r13d
    cmp r13d, 5
    jle .z
    inc r12d
    cmp r12d, 3
    jle .x
    mov dword [p_health], 20
    mov dword [p_air], 151
    call hudt_frame
    call hudt_frame
    lea rcx, [hudt_pwater]
    call hudt_view
    mov dword [p_air], 300

    ; the sheet: every glyph, block icons and a few stacks
    mov dword [rsp + 32], 0x008B8B8B
    xor ecx, ecx
    xor edx, edx
    mov r8d, SCR_W
    mov r9d, SCR_H
    call fill_rect
    TEXT hudt_abc1, 8, 8, 2, 0x00FFFFFF
    TEXT hudt_abc2, 8, 28, 2, 0x00FFFFFF
    TEXT hudt_abc3, 8, 48, 2, 0x00FFE266
    mov ebx, 1                           ; block ids, 17 to a row
.block:
    lea eax, [rbx - 1]
    xor edx, edx
    mov ecx, 17
    div ecx
    imul ecx, edx, 36
    add ecx, 8
    imul edx, eax, 36
    add edx, 72
    mov r8d, ebx
    call draw_item_icon
    inc ebx
    cmp ebx, NUM_BLOCKS
    jb .block
    xor ebx, ebx                         ; the hotbar's stacks again
.stack:
    imul ecx, ebx, 40
    add ecx, 8
    mov edx, 240
    lea r8, [inv_main]
    lea r8, [r8 + rbx * STACK_SIZE]
    call draw_stack
    inc ebx
    cmp ebx, INV_HOTBAR
    jb .stack
    lea rcx, [hudt_psheet]
    call hudt_save

    mov dword [p_health], 20
    mov dword [slot], 0
    call inv_clear
    mov edx, 1
    CHECK "hud: pictures written to build/p21_*.bmp"
    PROC_END
