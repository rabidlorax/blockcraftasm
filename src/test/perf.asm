; Blockcraft ASM - where the time of a frame goes (--perf). Owner: ARCH.
; perf_run(ecx width, edx height, r8d render distance 0..3) makes the test
; world, turns once around in FRAMES frames and times every part of the frame
; as main_loop runs it, with the picture shown into an off-screen DIB of width
; x height (never a window). Prints microseconds a frame for each part.
%include "common.inc"

extern QueryPerformanceCounter, QueryPerformanceFrequency, CreateCompatibleDC
extern CreateDIBSection, SelectObject, SetStretchBltMode

global perf_run

%define FRAMES   120
%define WARMUP   8
%define PARTS    9
%define SEED     12345

section .rdata align=16
f_dt:         dd 0.003
f_turn:       dd 0.0523598776            ; 2 pi / FRAMES
n_chunks:     db "chunks_update    us ", 0
n_update:     db "update_game      us ", 0
n_world:      db "world (rays)     us ", 0
n_ents:       db "entities         us ", 0
n_parts:      db "particles        us ", 0
n_hand:       db "hand, overlays   us ", 0
n_hud:        db "HUD              us ", 0
n_ui:         db "ui_draw          us ", 0
n_present:    db "present (wait)   us ", 0
n_thread:     db "present thread   us ", 0
n_total:      db "frame total      us ", 0
n_threads:    db "render threads   ", 0
align 8
names:        dq n_chunks, n_update, n_world, n_ents, n_parts, n_hand, n_hud
              dq n_ui, n_present

section .bss
alignb 8
freq:         resq 1
last:         resq 1
now:          resq 1
busy_before:  resq 1
spent:        resq PARTS + 1
dc:           resq 1
dib_bits:     resq 1
bmi:          resd 11
width:        resd 1
height:       resd 1
distance:     resd 1

section .text

; add the time since the last mark to part ecx
mark:
    PROC_BEGIN
    mov ebx, ecx
    lea rcx, [now]
    call QueryPerformanceCounter
    mov rax, [now]
    mov rcx, rax
    sub rax, [last]
    mov [last], rcx
    lea rcx, [spent]
    add [rcx + rbx * 8], rax
    PROC_END

%macro MARK 1
    mov ecx, %1
    call mark
%endmacro

; one frame as main_loop draws it while playing
perf_frame:
    PROC_BEGIN
    lea rcx, [last]
    call QueryPerformanceCounter
    movss xmm0, [yaw]
    addss xmm0, [f_turn]
    movss [yaw], xmm0
    call chunks_update
    MARK 0
    movss xmm0, [f_dt]
    call update_game
    MARK 1
    call render_world
    MARK 2
    call render_entities
    MARK 3
    call render_particles
    MARK 4
    call view_render_hand
    MARK 5
    movss xmm0, [f_dt]
    call draw_hud
    MARK 6
    movss xmm0, [f_dt]
    call ui_draw
    MARK 7
    mov rcx, [dc]
    mov edx, [width]
    mov r8d, [height]
    call present_to
    MARK 8
    PROC_END

; print the name at rcx and the number edx
line:
    PROC_BEGIN
    mov ebx, edx
    call t_print
    mov ecx, ebx
    call t_print_num                 ; ends the line
    PROC_END

perf_run:
    PROC_BEGIN 32
    mov [width], ecx
    mov [height], edx
    mov [distance], r8d
    call save_disable
    mov ecx, [distance]
    call render_set_distance
    mov dword [opt_fancy], 1
    mov dword [opt_bobbing], 1
    mov dword [opt_show_fps], 1
    mov dword [opt_limit_fps], 0
    mov ecx, SEED
    call game_new_world
    mov dword [captured], 1
    mov dword [fps_value], 300
    mov ebx, 200                     ; ten seconds of game: mobs appear
.tick:
    call game_tick
    dec ebx
    jnz .tick
    mov dword [pitch], __float32__(-0.15)

    ; the off-screen picture
    xor ecx, ecx
    call CreateCompatibleDC
    mov [dc], rax
    mov dword [bmi], 40
    mov eax, [width]
    mov [bmi + 4], eax
    mov eax, [height]
    neg eax
    mov [bmi + 8], eax
    mov dword [bmi + 12], 1 | (32 << 16)
    mov rcx, [dc]
    lea rdx, [bmi]
    xor r8d, r8d
    lea r9, [dib_bits]
    mov qword [rsp + 32], 0
    mov dword [rsp + 40], 0
    call CreateDIBSection
    mov rcx, [dc]
    mov rdx, rax
    call SelectObject
    mov rcx, [dc]
    mov edx, 3                       ; COLORONCOLOR, as the window
    call SetStretchBltMode

    lea rcx, [freq]
    call QueryPerformanceFrequency
    mov ebx, WARMUP
.warm:
    call perf_frame
    dec ebx
    jnz .warm
    lea rdi, [spent]
    xor eax, eax
    mov ecx, PARTS + 1
    rep stosq
    call present_wait
    mov rax, [present_busy]
    mov [busy_before], rax
    mov ebx, FRAMES
.frame:
    call perf_frame
    dec ebx
    jnz .frame

    xor r12d, r12d                   ; part
    xor r13d, r13d                   ; total microseconds
.print:
    lea rax, [spent]
    mov rax, [rax + r12 * 8]
    mov rcx, 1000000
    mul rcx
    div qword [freq]
    xor edx, edx
    mov ecx, FRAMES
    div rcx
    add r13d, eax
    mov edx, eax
    lea rax, [names]
    mov rcx, [rax + r12 * 8]
    call line
    inc r12d
    cmp r12d, PARTS
    jb .print
    lea rcx, [n_total]
    mov edx, r13d
    call line
    call present_wait
    mov rax, [present_busy]
    sub rax, [busy_before]
    mov rcx, 1000000
    mul rcx
    div qword [freq]
    xor edx, edx
    mov ecx, FRAMES
    div rcx
    mov edx, eax
    lea rcx, [n_thread]
    call line
    lea rcx, [n_threads]
    call t_print
    mov ecx, [render_threads]
    call t_print_num
    PROC_END
