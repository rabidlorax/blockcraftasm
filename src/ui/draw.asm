; Blockcraft ASM - 2D drawing into framebuf: rectangles, images, the Blockcraft
; font, buttons and panels, block and item icons, item stacks. Owner: P21 HUD
; (art3; every screen uses these). All procedures are Win64; colours are
; 0x00RRGGBB unless an alpha is named (0xAARRGGBB). The framebuffer is 2 x the
; Blockcraft GUI size: one GUI pixel is 2 x 2 here.
;   fill_rect(ecx x, edx y, r8d w, r9d h, arg5 colour)          clipped
;   blend_rect(ecx x, edx y, r8d w, r9d h, arg5 colour)         half and half
;   ui_fill_argb(ecx x, edx y, r8d w, r9d h, arg5 argb)         alpha blended
;   ui_gradient(ecx y0, edx y1, r8d top argb, r9d bottom argb)  full width
;   ui_image(rcx image, edx x, r8d y, r9d scale)      images: ui/uiart.asm
;   ui_blit(the same, arg5 sx, arg6 sy, arg7 sw, arg8 sh)       a part of one
;   ui_blit_diff(the same as ui_image)       difference blend (the crosshair)
;   ui_wall()                          the darkened dirt behind the menus
;   ui_button(ecx x, edx y, r8d w, r9d h, arg5 state 0 off 1 on 2 hover)
;   ui_panel(ecx x, edx y, r8d w, r9d h)    Blockcraft's grey window panel
;   ui_tooltip(rcx string, edx mouse x, r8d mouse y)
;   draw_text(rcx string, edx x, r8d y, r9d scale, arg5 colour)  with shadow
;   draw_text_plain(same arguments)                             no shadow
;   draw_text_fade(the same, arg5 argb, arg6 shadow)    faded
;   draw_text_center(rcx string, edx y, r8d scale, r9d colour)
;   text_width(rcx string, edx scale) -> eax pixels (glyphs are not all alike)
;   draw_icon(ecx x, edx y, r8d block id)          32x32 isometric cube / slab
;   draw_item_icon(ecx x, edx y, r8d id)           32x32 block or item icon
;   draw_stack(ecx x, edx y, r8 stack)   icon, count when above 1 and wear bar
;       of an 8-byte inventory stack (ST_*); nothing for an empty one. Screens
;       use this for every slot.
;   dim_screen()                 Blockcraft's dark veil over the world
;   invert_pixel(ecx x, edx y)
;   append_str(rcx dst, rdx src) / append_int(rcx dst, edx value) -> rax end
; Text is ASCII 32..126; a glyph is 7 rows high, descenders use an eighth.
%include "common.inc"

global fill_rect, blend_rect, draw_text, draw_text_plain, draw_text_center
global text_width, draw_icon, draw_item_icon, draw_stack, dim_screen
global invert_pixel, append_str, append_int, draw_char
global ui_fill_argb, ui_gradient, ui_image, ui_blit, ui_blit_diff, ui_wall
global ui_button, ui_panel, ui_tooltip, draw_text_fade

%define NO_SHADOW 0xFF000000

; button.png sizes (GUI px)
%define BUTTON_W  200
%define BUTTON_H  20

section .rdata align=16
w_255:      dw 255, 255, 255, 255, 0, 0, 0, 0
w_128:      dw 128, 128, 128, 128, 0, 0, 0, 0
; face brightness / 256 of a block icon: top, left, right (Blockcraft's two
; GUI item lights)
icon_light: dd 256, 163, 111

section .data
align 4
glyph_alpha:    dd 255

section .bss
alignb 4
blit_diff:      resd 1

section .text

; fill_rect(ecx x, edx y, r8d w, r9d h, arg5 colour), clipped
fill_rect:
    PROC_BEGIN
    mov eax, ARG(5)
    add r8d, ecx                     ; right
    add r9d, edx                     ; bottom
    xor ebx, ebx
    test ecx, ecx
    cmovs ecx, ebx
    test edx, edx
    cmovs edx, ebx
    mov ebx, SCR_W
    cmp r8d, ebx
    cmovg r8d, ebx
    mov ebx, SCR_H
    cmp r9d, ebx
    cmovg r9d, ebx
    lea rsi, [framebuf]
.row:
    cmp edx, r9d
    jge .done
    imul edi, edx, SCR_W
    mov ebx, ecx
.pixel:
    cmp ebx, r8d
    jge .next
    lea r10d, [rdi + rbx]
    mov [rsi + r10 * 4], eax
    inc ebx
    jmp .pixel
.next:
    inc edx
    jmp .row
.done:
    PROC_END

; blend_rect(ecx x, edx y, r8d w, r9d h, arg5 colour): every pixel becomes
; half its old colour and half the given one; clipped
blend_rect:
    PROC_BEGIN
    mov eax, ARG(5)
    and eax, 0x00FEFEFE
    shr eax, 1
    add r8d, ecx                     ; right
    add r9d, edx                     ; bottom
    xor ebx, ebx
    test ecx, ecx
    cmovs ecx, ebx
    test edx, edx
    cmovs edx, ebx
    mov ebx, SCR_W
    cmp r8d, ebx
    cmovg r8d, ebx
    mov ebx, SCR_H
    cmp r9d, ebx
    cmovg r9d, ebx
    lea rsi, [framebuf]
.row:
    cmp edx, r9d
    jge .done
    imul edi, edx, SCR_W
    mov ebx, ecx
.pixel:
    cmp ebx, r8d
    jge .next
    lea r10d, [rdi + rbx]
    mov r11d, [rsi + r10 * 4]
    and r11d, 0x00FEFEFE
    shr r11d, 1
    add r11d, eax
    mov [rsi + r10 * 4], r11d
    inc ebx
    jmp .pixel
.next:
    inc edx
    jmp .row
.done:
    PROC_END

; ---------------------------------------------------------------- alpha
; row_blend(rdi first pixel, ecx count > 0, eax argb): leaf, uses r10 ecx
; xmm0..xmm4
row_blend:
    mov r10d, eax
    shr r10d, 24
    movd xmm2, r10d
    pshuflw xmm2, xmm2, 0            ; the alpha in four words
    movd xmm4, eax
    pmovzxbw xmm4, xmm4
    pmullw xmm4, xmm2                ; source * a
    paddusw xmm4, [w_128]
    movdqa xmm3, [w_255]
    psubw xmm3, xmm2                 ; 255 - a
.pixel:
    movd xmm0, [rdi]
    pmovzxbw xmm0, xmm0
    pmullw xmm0, xmm3
    paddusw xmm0, xmm4
    movdqa xmm1, xmm0
    psrlw xmm1, 8
    paddusw xmm0, xmm1
    psrlw xmm0, 8                    ; / 255, rounded
    packuswb xmm0, xmm0
    movd r10d, xmm0
    and r10d, 0x00FFFFFF
    mov [rdi], r10d
    add rdi, 4
    dec ecx
    jnz .pixel
    ret

; ui_fill_argb(ecx x, edx y, r8d w, r9d h, arg5 argb), clipped
ui_fill_argb:
    PROC_BEGIN
    mov esi, ARG(5)
    add r8d, ecx                     ; right
    add r9d, edx                     ; bottom
    xor eax, eax
    test ecx, ecx
    cmovs ecx, eax
    test edx, edx
    cmovs edx, eax
    mov eax, SCR_W
    cmp r8d, eax
    cmovg r8d, eax
    mov eax, SCR_H
    cmp r9d, eax
    cmovg r9d, eax
    mov r12d, ecx                    ; left
    mov r13d, r8d
    sub r13d, ecx                    ; width
    jle .done
    mov r14d, edx
    mov r15d, r9d
.row:
    cmp r14d, r15d
    jge .done
    imul eax, r14d, SCR_W
    add eax, r12d
    lea rdi, [framebuf]
    lea rdi, [rdi + rax * 4]
    mov ecx, r13d
    mov eax, esi
    call row_blend
    inc r14d
    jmp .row
.done:
    PROC_END

; eax = argb ecx + (argb edx - argb ecx) * r8d / 256. leaf: rax rcx rdx r9..r11
lerp_argb:
    xor eax, eax
    xor r9d, r9d                     ; shift
.channel:
    mov r10d, ecx
    mov r11d, edx
    push rcx
    mov ecx, r9d
    shr r10d, cl
    shr r11d, cl
    and r10d, 255
    and r11d, 255
    sub r11d, r10d
    imul r11d, r8d
    add r11d, 128
    sar r11d, 8
    add r10d, r11d
    shl r10d, cl
    or eax, r10d
    pop rcx
    add r9d, 8
    cmp r9d, 32
    jb .channel
    ret

; gradient_box(ecx x, edx y0, r8d w, r9d y1, arg5 top argb, arg6 bottom argb):
; a vertical gradient, sampled at the pixel centres
gradient_box:
    PROC_BEGIN
    mov r12d, ecx                    ; x
    mov r13d, r8d                    ; width
    mov r14d, edx                    ; y0
    mov r15d, r9d                    ; y1
    mov ebx, edx                     ; row
    xor eax, eax
    test r12d, r12d
    cmovs r12d, eax
    mov eax, SCR_W
    sub eax, r12d
    cmp r13d, eax
    cmovg r13d, eax
    test r13d, r13d
    jle .done
.row:
    cmp ebx, r15d
    jge .done
    cmp ebx, SCR_H
    jae .next                        ; above the screen
    mov eax, ebx
    sub eax, r14d
    lea eax, [rax * 2 + 1]
    shl eax, 7                       ; (row + 0.5 - y0) * 256
    xor edx, edx
    mov ecx, r15d
    sub ecx, r14d
    div ecx
    mov r8d, eax
    mov ecx, ARG(5)
    mov edx, ARG(6)
    call lerp_argb
    mov esi, eax
    imul eax, ebx, SCR_W
    add eax, r12d
    lea rdi, [framebuf]
    lea rdi, [rdi + rax * 4]
    mov ecx, r13d
    mov eax, esi
    call row_blend
.next:
    inc ebx
    jmp .row
.done:
    PROC_END

; ui_gradient(ecx y0, edx y1, r8d top argb, r9d bottom argb): the whole width
ui_gradient:
    PROC_BEGIN
    mov [rsp + 32], r8d
    mov [rsp + 40], r9d
    mov r9d, edx
    mov edx, ecx
    xor ecx, ecx
    mov r8d, SCR_W
    call gradient_box
    PROC_END

; darken the world behind a screen, as Blockcraft does (its worldDim)
dim_screen:
    sub rsp, 40
    xor ecx, ecx
    mov edx, SCR_H
    mov r8d, 0xC0101010
    mov r9d, 0xD0101010
    call ui_gradient
    add rsp, 40
    ret

; invert one pixel (ecx x, edx y) if on screen
invert_pixel:
    cmp ecx, SCR_W
    jae .done
    cmp edx, SCR_H
    jae .done
    imul edx, edx, SCR_W
    add edx, ecx
    lea rax, [framebuf]
    xor dword [rax + rdx * 4], 0x00FFFFFF
.done:
    ret

; ---------------------------------------------------------------- images
; ui_blit(rcx image, edx x, r8d y, r9d scale, arg5 sx, arg6 sy, arg7 sw,
; arg8 sh): the part (sx, sy, sw, sh) of an image of ui/uiart.asm, each texel
; scale x scale pixels, alpha blended, clipped
; LV(0) x, LV(4) y, LV(8) image width, LV(12) palette size, LV(16) block x,
; LV(20) block y
ui_blit:
    PROC_BEGIN 32
    mov rsi, rcx
    mov LV(0), edx
    mov LV(4), r8d
    mov r15d, r9d                    ; scale
    movzx eax, word [rsi]
    mov LV(8), eax
    movzx eax, word [rsi + 4]
    mov LV(12), eax
    lea rbx, [rsi + 8]               ; palette, or the pixels themselves
    lea rdi, [rbx + rax * 4]         ; palette indices
    xor r12d, r12d                   ; texel row
.row:
    cmp r12d, ARG(8)
    jge .done
    mov eax, r12d
    imul eax, r15d
    add eax, LV(4)
    mov LV(20), eax
    xor r13d, r13d                   ; texel column
.column:
    cmp r13d, ARG(7)
    jge .next_row
    mov eax, r12d
    add eax, ARG(6)
    imul eax, LV(8)
    add eax, r13d
    add eax, ARG(5)
    cmp dword LV(12), 0
    je .direct
    movzx eax, byte [rdi + rax]
.direct:
    mov r14d, [rbx + rax * 4]        ; argb
    test r14d, 0xFF000000
    jz .next
    mov eax, r13d
    imul eax, r15d
    add eax, LV(0)
    mov LV(16), eax
    xor ebp, ebp                     ; pixel row of the block
.block_row:
    mov edx, LV(20)
    add edx, ebp
    cmp edx, SCR_H
    jae .block_row_next
    imul edx, edx, SCR_W
    xor ecx, ecx
.block_pixel:
    mov eax, LV(16)
    add eax, ecx
    cmp eax, SCR_W
    jae .block_pixel_next
    add eax, edx
    lea r8, [framebuf]
    lea r8, [r8 + rax * 4]
    cmp dword [blit_diff], 0
    jne .difference
    cmp r14d, 0xFF000000
    jb .blend
    mov eax, r14d
    and eax, 0x00FFFFFF
    mov [r8], eax
    jmp .block_pixel_next
.difference:
    movd xmm0, [r8]
    movd xmm1, r14d
    movdqa xmm2, xmm0
    psubusb xmm0, xmm1
    psubusb xmm1, xmm2
    por xmm0, xmm1                   ; |under - texel|
    movd eax, xmm0
    and eax, 0x00FFFFFF
    mov [r8], eax
    jmp .block_pixel_next
.blend:
    push rcx
    push rdi
    mov rdi, r8
    mov eax, r14d
    mov ecx, 1
    call row_blend
    pop rdi
    pop rcx
.block_pixel_next:
    inc ecx
    cmp ecx, r15d
    jl .block_pixel
.block_row_next:
    inc ebp
    cmp ebp, r15d
    jl .block_row
.next:
    inc r13d
    jmp .column
.next_row:
    inc r12d
    jmp .row
.done:
    PROC_END

; ui_image(rcx image, edx x, r8d y, r9d scale): the whole image
ui_image:
    PROC_BEGIN
    mov qword [rsp + 32], 0
    mov qword [rsp + 40], 0
    movzx eax, word [rcx]
    mov [rsp + 48], rax
    movzx eax, word [rcx + 2]
    mov [rsp + 56], rax
    call ui_blit
    PROC_END

; the same, difference blended: white inverts what is behind it
ui_blit_diff:
    PROC_BEGIN
    mov dword [blit_diff], 1
    call ui_image
    mov dword [blit_diff], 0
    PROC_END

; the menus' wall: Blockcraft's options background, 16 texels over 64 pixels,
; at a quarter of its brightness
ui_wall:
    lea r8, [uiart_dirt + 8]         ; palette
    movzx eax, word [uiart_dirt + 4]
    lea r9, [r8 + rax * 4]           ; 16 x 16 indices
    lea r10, [framebuf]
    xor edx, edx                     ; y
.row:
    mov r11d, edx
    shr r11d, 2
    and r11d, 15
    shl r11d, 4
    xor ecx, ecx                     ; x
.pixel:
    mov eax, ecx
    shr eax, 2
    and eax, 15
    add eax, r11d
    movzx eax, byte [r9 + rax]
    mov eax, [r8 + rax * 4]
    shr eax, 2
    and eax, 0x003F3F3F
    mov [r10], eax
    add r10, 4
    inc ecx
    cmp ecx, SCR_W
    jb .pixel
    inc edx
    cmp edx, SCR_H
    jb .row
    ret

; ---------------------------------------------------------------- widgets
; part of a button: BPART dx, dy, sx, sy, sw, sh (rsi image, r12d x, r13d y)
%macro BPART 6
    mov eax, %5
    mov [rsp + 48], rax
    mov eax, %3
    mov [rsp + 32], rax
    mov eax, %4
    mov [rsp + 40], rax
    mov eax, %6
    mov [rsp + 56], rax
    mov rcx, rsi
    mov eax, %1
    lea edx, [r12 + rax]
    mov eax, %2
    lea r8d, [r13 + rax]
    mov r9d, 2
    call ui_blit
%endmacro

; ui_button(ecx x, edx y, r8d w, r9d h, arg5 state): button art cut as
; Blockcraft cuts it: the left half from its left end, the right half from its
; right end, the top rows from its top and the last two from its bottom
; LV(0) left half GUI px, LV(4) right half, LV(8) rows above the bottom two,
; LV(12) pixels to the bottom rows, LV(16) source x of the right half
ui_button:
    PROC_BEGIN 32
    mov r12d, ecx
    mov r13d, edx
    lea rsi, [uiart_button_off]
    mov eax, ARG(5)
    test eax, eax
    jz .picked
    lea rsi, [uiart_button]
    cmp eax, 2
    jne .picked
    lea rsi, [uiart_button_hover]
.picked:
    shr r8d, 1                       ; GUI width
    mov eax, r8d
    shr eax, 1
    mov LV(0), eax
    sub r8d, eax
    mov LV(4), r8d
    mov eax, BUTTON_W
    sub eax, r8d
    mov LV(16), eax
    shr r9d, 1                       ; GUI height
    mov eax, BUTTON_H
    cmp r9d, eax
    cmovg r9d, eax
    lea eax, [r9 - 2]
    mov LV(8), eax
    add eax, eax
    mov LV(12), eax
    mov r14d, LV(0)
    add r14d, r14d                   ; pixels to the right half
    BPART 0, 0, 0, 0, LV(0), LV(8)
    BPART r14d, 0, LV(16), 0, LV(4), LV(8)
    BPART 0, LV(12), 0, BUTTON_H - 2, LV(0), 2
    BPART r14d, LV(12), LV(16), BUTTON_H - 2, LV(4), 2
    PROC_END

; SETG reg, value: a number, or registers plus or minus a number
%macro SETG 2+
    %ifnum %2
    mov %1, %2
    %else
    lea %1, [%2]
    %endif
%endmacro

; PRECT gx, gy, gw, gh, colour: a rectangle of ui_panel in GUI px; ebx is the
; panel's GUI width, esi its height, r12d r13d its corner
%macro PRECT 5
    SETG ecx, %1
    lea ecx, [r12 + rcx * 2]
    SETG edx, %2
    lea edx, [r13 + rdx * 2]
    SETG r8d, %3
    add r8d, r8d
    SETG r9d, %4
    add r9d, r9d
    mov dword [rsp + 32], %5
    call fill_rect
%endmacro

; ui_panel(ecx x, edx y, r8d w, r9d h): Blockcraft's container panel (gui.js
; panel): black outline with rounded corners, grey face, white and dark bevels
ui_panel:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov ebx, r8d
    shr ebx, 1
    mov esi, r9d
    shr esi, 1
    PRECT 2, 0, rbx - 4, 1, 0
    PRECT 2, rsi - 1, rbx - 4, 1, 0
    PRECT 0, 2, 1, rsi - 4, 0
    PRECT rbx - 1, 2, 1, rsi - 4, 0
    PRECT 1, 1, 1, 1, 0
    PRECT rbx - 2, 1, 1, 1, 0
    PRECT 1, rsi - 2, 1, 1, 0
    PRECT rbx - 2, rsi - 2, 1, 1, 0
    PRECT 1, 2, rbx - 2, rsi - 4, 0x00C6C6C6
    PRECT 2, 1, rbx - 4, rsi - 2, 0x00C6C6C6
    PRECT 2, 1, rbx - 5, 2, 0x00FFFFFF
    PRECT 1, 2, 2, rsi - 5, 0x00FFFFFF
    PRECT 3, rsi - 3, rbx - 5, 2, 0x00555555
    PRECT rbx - 3, 3, 2, rsi - 5, 0x00555555
    PRECT rbx - 3, 2, 1, 1, 0x00C6C6C6
    PRECT 2, rsi - 3, 1, 1, 0x00C6C6C6
    PROC_END

; TIPFILL gx, gy, gw, gh: a tooltip rectangle in GUI px around r12d x, r13d y
; (GUI px of the text), r14d text width, colour esi
%macro TIPFILL 4
    SETG ecx, %1
    add ecx, ecx
    SETG edx, %2
    add edx, edx
    SETG r8d, %3
    add r8d, r8d
    SETG r9d, %4
    add r9d, r9d
    mov [rsp + 32], esi
    call ui_fill_argb
%endmacro
%define TIP_BG   0xF0100010
%define TIP_TOP  0x505000FF
%define TIP_BOT  0x5028007F

; ui_tooltip(rcx string, edx mouse x, r8d mouse y): the name box beside the
; pointer (gui.js tooltip, one line)
ui_tooltip:
    PROC_BEGIN 16
    mov LV(0), rcx
    sar edx, 1                       ; GUI px
    sar r8d, 1
    lea r12d, [rdx + 12]
    lea r13d, [r8 - 12]
    mov edx, 1
    call text_width
    mov r14d, eax
    lea eax, [r12 + r14]
    cmp eax, SCR_W / 2
    jle .across
    sub r12d, r14d
    sub r12d, 28
.across:
    mov eax, SCR_H / 2 - 14          ; 8 high, 6 below
    cmp r13d, eax
    cmovg r13d, eax
    mov eax, 4
    cmp r13d, eax
    cmovl r13d, eax

    mov esi, TIP_BG
    TIPFILL r12 - 3, r13 - 4, r14 + 6, 1
    TIPFILL r12 - 3, r13 + 11, r14 + 6, 1
    TIPFILL r12 - 3, r13 - 3, r14 + 6, 14
    TIPFILL r12 - 4, r13 - 3, 1, 14
    TIPFILL r12 + r14 + 3, r13 - 3, 1, 14
    ; the purple frame, fading downwards
    mov dword [rsp + 32], TIP_TOP
    mov dword [rsp + 40], TIP_BOT
    lea ecx, [r12 + r12 - 6]
    lea edx, [r13 + r13 - 4]
    mov r8d, 2
    lea r9d, [r13 + r13 + 20]
    call gradient_box
    mov dword [rsp + 32], TIP_TOP
    mov dword [rsp + 40], TIP_BOT
    lea ecx, [r12 + r14 + 2]
    add ecx, ecx
    lea edx, [r13 + r13 - 4]
    mov r8d, 2
    lea r9d, [r13 + r13 + 20]
    call gradient_box
    mov esi, TIP_TOP
    TIPFILL r12 - 3, r13 - 3, r14 + 6, 1
    mov esi, TIP_BOT
    TIPFILL r12 - 3, r13 + 10, r14 + 6, 1

    mov dword [rsp + 32], 0x00FFFFFF
    mov rcx, LV(0)
    lea edx, [r12 + r12]
    lea r8d, [r13 + r13]
    mov r9d, 2
    call draw_text
    PROC_END

; ---------------------------------------------------------------- text
; draw_char(ecx x, edx y, r8d char, r9d scale, arg5 colour)
draw_char:
    PROC_BEGIN 16
    mov r15d, ARG(5)
    sub r8d, 32
    cmp r8d, 126 - 32
    ja .done
    shl r8d, 3
    lea rsi, [uiart_font]
    add rsi, r8
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r9d
    xor ebx, ebx                     ; row
.row:
    movzx edi, byte [rsi + rbx]
    xor ebp, ebp                     ; column
.column:
    mov ecx, 7
    sub ecx, ebp
    bt edi, ecx
    jnc .skip
    mov ecx, ebp
    imul ecx, r14d
    add ecx, r12d
    mov edx, ebx
    imul edx, r14d
    add edx, r13d
    mov r8d, r14d
    mov r9d, r14d
    mov eax, [glyph_alpha]
    cmp eax, 255
    jae .solid
    shl eax, 24
    mov r10d, r15d
    and r10d, 0x00FFFFFF
    or eax, r10d
    mov [rsp + 32], eax
    call ui_fill_argb
    jmp .skip
.solid:
    mov [rsp + 32], r15d
    call fill_rect
.skip:
    inc ebp
    cmp ebp, 8
    jb .column
    inc ebx
    cmp ebx, 8
    jb .row
.done:
    PROC_END

; draw_text(rcx string, edx x, r8d y, r9d scale, arg5 colour) with a shadow:
; the same colour at a quarter of its brightness, one font pixel down-right
draw_text:
    PROC_BEGIN
    mov eax, ARG(5)
    mov [rsp + 32], eax
    shr eax, 2
    and eax, 0x003F3F3F
    mov [rsp + 40], eax
    call text_run
    PROC_END

; the same without a shadow (dark labels on light panels)
draw_text_plain:
    PROC_BEGIN
    mov eax, ARG(5)
    mov [rsp + 32], eax
    mov dword [rsp + 40], NO_SHADOW
    call text_run
    PROC_END

; draw_text_fade(rcx string, edx x, r8d y, r9d scale, arg5 argb, arg6 1 with
; a shadow / 0 without): text in the colour's alpha
draw_text_fade:
    PROC_BEGIN
    mov eax, ARG(5)
    mov r10d, eax
    shr r10d, 24
    mov [glyph_alpha], r10d
    and eax, 0x00FFFFFF
    mov [rsp + 32], eax
    cmp dword ARG(6), 0
    je .plain
    call draw_text
    jmp .done
.plain:
    call draw_text_plain
.done:
    mov dword [glyph_alpha], 255
    PROC_END

; text_run(rcx string, edx x, r8d y, r9d scale, arg5 colour, arg6 shadow
; colour or NO_SHADOW)
text_run:
    PROC_BEGIN 16
    mov eax, ARG(5)
    mov LV(0), eax
    mov eax, ARG(6)
    mov LV(4), eax
    mov rsi, rcx
    mov r12d, edx
    mov r13d, r8d
    mov r14d, r9d
.next:
    movzx r8d, byte [rsi]
    test r8d, r8d
    jz .done
    sub r8d, 32
    cmp r8d, 126 - 32
    ja .skip                         ; not in the font: nothing, no width
    cmp dword LV(4), NO_SHADOW
    je .face
    add r8d, 32
    lea ecx, [r12 + r14]
    lea edx, [r13 + r14]
    mov r9d, r14d
    mov eax, LV(4)
    mov [rsp + 32], eax
    call draw_char
.face:
    movzx r8d, byte [rsi]
    mov ecx, r12d
    mov edx, r13d
    mov r9d, r14d
    mov eax, LV(0)
    mov [rsp + 32], eax
    call draw_char
    movzx eax, byte [rsi]
    lea rcx, [uiart_font_adv - 32]
    movzx eax, byte [rcx + rax]
    imul eax, r14d
    add r12d, eax
.skip:
    inc rsi
    jmp .next
.done:
    PROC_END

; eax = width in pixels of string rcx at scale edx. leaf: rax rcx r8 r9
text_width:
    xor eax, eax
    lea r8, [uiart_font_adv]
.next:
    movzx r9d, byte [rcx]
    test r9d, r9d
    jz .done
    inc rcx
    sub r9d, 32
    cmp r9d, 126 - 32
    ja .next
    movzx r9d, byte [r8 + r9]
    add eax, r9d
    jmp .next
.done:
    imul eax, edx
    ret

; draw_text_center(rcx string, edx y, r8d scale, r9d colour): centred as
; Blockcraft centres it, on a whole GUI pixel
draw_text_center:
    PROC_BEGIN
    mov rsi, rcx
    mov r12d, edx
    mov r13d, r8d
    mov r14d, r9d
    mov edx, 1
    call text_width
    mov ebx, eax
    shr ebx, 1                       ; half the width in font pixels
    mov eax, SCR_W / 2
    xor edx, edx
    div r13d                         ; the middle in font pixels
    sub eax, ebx
    imul eax, r13d
    mov edx, eax
    mov rcx, rsi
    mov r8d, r12d
    mov r9d, r13d
    mov [rsp + 32], r14d
    call draw_text
    PROC_END

; ---------------------------------------------------------------- icons
; draw_icon(ecx x, edx y, r8d block): a 32x32 isometric cube seen as
; Blockcraft's inventory shows it. The left face is the block's front tile
; (chest, furnace, crafting table), the right one its side. A slab is the
; lower half of the cube.
; LV(0) tile texel bases of top, left, right
draw_icon:
    PROC_BEGIN 16
    mov r12d, ecx
    mov r13d, edx
    movzx r8d, r8b
    lea rax, [blk_tiles]
    movzx ecx, byte [rax + r8 * 4]       ; top tile
    shl ecx, 8
    mov LV(0), ecx
    movzx ecx, byte [rax + r8 * 4 + 3]   ; front tile
    shl ecx, 8
    mov LV(4), ecx
    movzx ecx, byte [rax + r8 * 4 + 2]   ; side tile
    shl ecx, 8
    mov LV(8), ecx
    lea rsi, [uiart_icon_cube]
    lea rax, [blk_shape]
    cmp byte [rax + r8], SH_SLAB
    jne .shape_done
    lea rsi, [uiart_icon_slab]
.shape_done:
    lea rdi, [tiles]
    xor ebx, ebx                     ; icon pixel
.pixel:
    movzx eax, byte [rsi + rbx * 2]  ; face
    test eax, eax
    jz .next
    movzx ecx, byte [rsi + rbx * 2 + 1]  ; texel
    add ecx, LV(rax * 4 - 4)
    mov r9d, [rdi + rcx * 4]
    test r9d, r9d
    jz .next
    lea rcx, [icon_light]
    movd xmm1, [rcx + rax * 4 - 4]
    pshuflw xmm1, xmm1, 0
    movd xmm0, r9d
    pmovzxbw xmm0, xmm0
    pmullw xmm0, xmm1
    paddusw xmm0, [w_128]
    psrlw xmm0, 8
    packuswb xmm0, xmm0
    mov eax, ebx
    and eax, 31
    add eax, r12d
    cmp eax, SCR_W
    jae .next
    mov ecx, ebx
    shr ecx, 5
    add ecx, r13d
    cmp ecx, SCR_H
    jae .next
    imul ecx, ecx, SCR_W
    add ecx, eax
    lea rax, [framebuf]
    movd [rax + rcx * 4], xmm0
.next:
    inc ebx
    cmp ebx, 32 * 32
    jb .pixel
    PROC_END

; draw_item_icon(ecx x, edx y, r8d id): cubes for cube-shaped blocks (and
; slabs and farmland), the flat tile (twice size) for other blocks and items
draw_item_icon:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    test r14d, r14d
    jz .done
    cmp r14d, I_FIRST
    jae .item
    lea rax, [blk_shape]
    movzx eax, byte [rax + r14]
    cmp eax, SH_CUBE
    je .cube
    cmp eax, SH_SLAB
    je .cube
    cmp eax, SH_FARMLAND
    jne .flat_block
.cube:
    call draw_icon
    jmp .done
.flat_block:
    lea rax, [blk_tiles]
    movzx esi, byte [rax + r14 * 4]
    shl esi, 8
    lea rdi, [tiles]
    jmp .flat
.item:
    cmp r14d, I_LAST
    ja .done
    lea esi, [r14 - I_FIRST]
    shl esi, 8
    lea rdi, [item_tiles]
.flat:
    xor ebx, ebx                     ; texel
.texel:
    lea eax, [rsi + rbx]
    mov eax, [rdi + rax * 4]
    test eax, eax
    jz .next
    mov ecx, ebx
    and ecx, 15
    add ecx, ecx
    add ecx, r12d
    mov edx, ebx
    shr edx, 4
    add edx, edx
    add edx, r13d
    mov r8d, 2
    mov r9d, 2
    mov [rsp + 32], eax
    call fill_rect
.next:
    inc ebx
    cmp ebx, 256
    jb .texel
.done:
    PROC_END

; draw_stack(ecx x, edx y, r8 stack): a slot's contents in a 32x32 square, as
; Blockcraft decorates them: the icon, then the wear bar of a used tool or
; armour piece (13 steps on black, green to red), then the count of a stack of
; more than one, its right end 2 pixels past the square
draw_stack:
    PROC_BEGIN 32
    mov r12d, ecx
    mov r13d, edx
    mov rbx, r8
    movzx r8d, word [rbx + ST_ID]
    test r8d, r8d
    jz .done
    call draw_item_icon
    mov rcx, rbx
    call inv_durability              ; eax uses left, edx uses when new
    cmp eax, edx
    jae .count                       ; new, or never wears (0, 0)
    mov esi, eax                     ; left
    mov edi, edx                     ; new
    imul eax, esi, 13                ; length = round(13 * left / new)
    mov ecx, edi
    shr ecx, 1
    add eax, ecx
    xor edx, edx
    div edi
    mov r14d, eax
    imul eax, esi, 510               ; hue: 0 red .. 510 green, 2 * left/new
    mov ecx, edi
    shr ecx, 1
    add eax, ecx
    xor edx, edx
    div edi
    mov r15d, 255                    ; green in eax .. up to yellow
    cmp eax, 255
    jbe .low
    mov ecx, 510                     ; past yellow: less and less red
    sub ecx, eax
    shl ecx, 16
    or ecx, 0x0000FF00
    mov r15d, ecx
    jmp .bar
.low:
    shl eax, 8
    or eax, 0x00FF0000
    mov r15d, eax
.bar:
    lea ecx, [r12 + 4]               ; black back, two GUI rows
    lea edx, [r13 + 26]
    mov r8d, 26
    mov r9d, 4
    mov dword [rsp + 32], 0
    call fill_rect
    lea ecx, [r12 + 4]
    lea edx, [r13 + 26]
    lea r8d, [r14 + r14]
    mov r9d, 2
    mov [rsp + 32], r15d
    call fill_rect

.count:
    movzx eax, byte [rbx + ST_COUNT]
    cmp eax, 1
    jbe .done
    lea rcx, LV(0)
    mov edx, eax
    call str_int
    lea rcx, LV(0)
    mov edx, 2
    call text_width
    lea edx, [r12 + 34]
    sub edx, eax
    lea rcx, LV(0)
    lea r8d, [r13 + 18]
    mov r9d, 2
    mov dword [rsp + 32], 0x00FFFFFF
    call draw_text
.done:
    PROC_END

; copy string rdx to rcx; rax = the terminator written. leaf
append_str:
    jmp str_copy

; write signed edx at rcx; rax = the terminator. leaf
append_int:
    jmp str_int
