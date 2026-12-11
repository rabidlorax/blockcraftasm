; Blockcraft ASM - command line test modes. Owner: ARCH.
;   --selftest [prefix]   run every TEST (auto-discovered) whose name starts
;                         with prefix; exit code = failed checks
;   --list                print the test names
;   --crashtest           fault on purpose (the crash report's test runs it)
;   --shot FILE [x y z yaw pitch] [pause] [gallery] [loading]   one frame
;                         to a BMP; x y z are absolute block coordinates of
;                         the eye; loading = the loading screen at 45 percent
;   --bench               average time to draw a frame (200 frames)
;   --perf [w h dist packets]   time of every part of a frame (test/perf.asm),
;                         shown into an off-screen picture of w x h
; Tests never touch the player's worlds: they run without files, or in
; saves\_selftest (slot 0), which they may delete.
;
; No test may depend on the ones before it: every test starts with default
; options and no input (t_defaults), and t_world also restarts the random
; streams, the tick counter and the tile animation (t_fresh). What a module
; remembers about a world, it forgets in its RESET hook.
%include "testlib.inc"

extern GetCommandLineA, GetStdHandle, WriteFile, CreateFileA, CloseHandle
extern ExitProcess, QueryPerformanceCounter, QueryPerformanceFrequency

global parse_command_line, t_check, t_print, t_print_num, t_world, t_send
global t_run, t_failures, tests_begin, tests_end

%define TEST_SEED  12345

[section .rdata$tst_a rdata align=8]
tests_begin: dq 0, 0
[section .rdata$tst_z rdata align=8]
tests_end: dq 0, 0

section .rdata align=16
arg_selftest: db "--selftest", 0
arg_list:     db "--list", 0
arg_crashtest: db "--crashtest", 0
arg_shot:     db "--shot", 0
arg_bench:    db "--bench", 0
arg_perf:     db "--perf", 0
arg_pause:    db "pause", 0
arg_gallery:  db "gallery", 0
arg_loading:  db "loading", 0
s_pass:       db "PASS  ", 0
s_fail:       db "FAIL  ", 0
s_group:      db "-- ", 0
s_nl:         db 13, 10, 0
s_failed:     db "failed checks: ", 0
s_checks:     db "checks run: ", 0
s_bench:      db "average frame, microseconds: ", 0
s_threads:    db "render threads: ", 0
f_frame:      dd 0.0166666667
f_deg:        dd 0.01745329252
f_half:       dd 0.5
f_eye:        dd 1.62
f_pi_100:     dd 0.0314159265
keys_default: db 'W', 'A', 'S', 'D', VK_SPACE, 'E', 'Q', 'F', 'T', 0, 0, 0, 0, 0, 0, 0
bmp_header:   db "BM"
              dd 54 + SCR_W * SCR_H * 4
              dw 0, 0
              dd 54
              dd 40, SCR_W, -SCR_H
              dw 1, 32
              dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0

section .bss
token:        resb 512
shot_path:    resb 512
filter:       resb 128
num_buf:      resb 32
hout:         resq 1
cursor:       resq 1
t_failures:   resd 1
checks:       resd 1

section .text

; ---------------------------------------------------------------- helpers
; read the next argument into [token]; eax = 0 when there are none
next_token:
    mov r8, [cursor]
    lea r9, [token]
    xor r10d, r10d
    xor ecx, ecx
.skip:
    cmp byte [r8], ' '
    jne .begin
    inc r8
    jmp .skip
.begin:
    cmp byte [r8], 0
    je .none
.char:
    mov al, [r8]
    test al, al
    jz .end
    cmp al, '"'
    jne .not_quote
    xor ecx, 1
    inc r8
    jmp .char
.not_quote:
    cmp al, ' '
    jne .keep
    test ecx, ecx
    jz .end
.keep:
    cmp r10d, 510
    jae .dropped
    mov [r9 + r10], al
    inc r10d
.dropped:
    inc r8
    jmp .char
.end:
    mov byte [r9 + r10], 0
    mov [cursor], r8
    mov eax, 1
    ret
.none:
    mov byte [r9], 0
    mov [cursor], r8
    xor eax, eax
    ret

; eax = integer in [token]
parse_int:
    lea r8, [token]
    xor eax, eax
    xor r9d, r9d
    cmp byte [r8], '-'
    jne .digit
    mov r9d, 1
    inc r8
.digit:
    movzx ecx, byte [r8]
    sub ecx, '0'
    cmp ecx, 9
    ja .end
    imul eax, eax, 10
    add eax, ecx
    inc r8
    jmp .digit
.end:
    test r9d, r9d
    jz .done
    neg eax
.done:
    ret

; write string rcx to standard output
t_print:
    PROC_BEGIN 16
    mov rsi, rcx
    call str_len
    mov rcx, [hout]
    mov rdx, rsi
    mov r8d, eax
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    PROC_END

; write signed ecx and a newline
t_print_num:
    PROC_BEGIN
    mov edx, ecx
    lea rcx, [num_buf]
    call str_int
    lea rcx, [num_buf]
    call t_print
    lea rcx, [s_nl]
    call t_print
    PROC_END

; record a check: rcx = name, edx = passed
t_check:
    PROC_BEGIN
    mov rsi, rcx
    inc dword [checks]
    lea rcx, [s_pass]
    test edx, edx
    jnz .report
    lea rcx, [s_fail]
    inc dword [t_failures]
.report:
    call t_print
    mov rcx, rsi
    call t_print
    lea rcx, [s_nl]
    call t_print
    PROC_END

; send a window message to the game: ecx = message, edx = wParam
t_send:
    PROC_BEGIN
    mov r8d, edx
    mov edx, ecx
    xor ecx, ecx
    xor r9d, r9d
    call wndproc
    PROC_END

; run ecx game frames of 1/60 s
t_run:
    PROC_BEGIN
    mov ebx, ecx
    test ebx, ebx
    jz .done
.frame:
    movss xmm0, [f_frame]
    call update_game
    dec ebx
    jnz .frame
.done:
    PROC_END

; nothing held down, nothing on the message line, the first hotbar slot
t_idle:
    PROC_BEGIN
    xor eax, eax
    lea rdi, [keys]
    mov ecx, 256
    rep stosb
    lea rdi, [pressed]
    mov ecx, 256
    rep stosb
    mov [mouse_l], eax
    mov [mouse_r], eax
    mov [click_l], eax
    mov [click_r], eax
    mov [click_m], eax
    mov [mouse_x], eax
    mov [mouse_y], eax
    mov [wheel_steps], eax
    mov [slot], eax
    mov [view_mode], eax
    mov [msg_timer], eax
    mov [name_timer], eax
    PROC_END

; everything that moves on by itself, back to a fixed start
t_fresh:
    PROC_BEGIN
    call t_idle
    mov dword [rng_state], 0x9E3779B9
    mov dword [fire_rand_state], 0x7A3C9E21
    mov dword [fluids_rand_state], 0x2F6B1D35
    mov dword [itement_rand_state], 0x2545F491
    xor eax, eax
    mov [tick_count], rax
    mov [tick_accum], eax
    mov [cloud_scroll], eax
    call particles_clear
    call sound_reset
    call textures_init
    PROC_END

; the options as the program starts, for the next test
t_defaults:
    PROC_BEGIN
    call ui_close_all
    call save_disable
    call t_idle
    xor eax, eax
    mov [chunks_load_hook], rax
    mov [plat_loading], eax
    mov [plat_focus_lost], eax
    mov [game_creating], eax
    mov ecx, 1
    call render_set_distance
    mov dword [opt_fancy], 1
    mov dword [opt_bobbing], 1
    mov dword [opt_limit_fps], 1
    mov dword [opt_difficulty], 2
    mov dword [opt_music], 1
    mov dword [opt_sound], 1
    mov dword [opt_show_fps], 0
    mov dword [opt_invert], 0
    mov dword [opt_anaglyph], 0
    mov dword [random_ticks_per_chunk], 80
    lea rcx, [keybind]
    lea rdx, [keys_default]
    mov r8d, 16
    call mem_copy
    mov dword [captured], 1
    mov dword [game_paused], 0
    PROC_END

; a fresh world of seed ecx with chunk radius edx, no files, playing. The
; player starts on the grass at the centre (0, 0), not on the beach where a
; real game would put him, so that tests can build there
t_world:
    PROC_BEGIN
    mov ebx, ecx
    mov esi, edx
    call ui_close_all
    call save_disable
    call t_fresh
    mov [load_radius], esi
    mov ecx, ebx
    lea rdx, [player_spawn_centre]
    call game_new_world_at
    mov dword [captured], 1
    mov dword [game_paused], 0
    PROC_END

; ---------------------------------------------------------------- self test
; eax = 1 if string rcx starts with string rdx. leaf
starts_with:
.loop:
    mov al, [rdx]
    test al, al
    jz .yes
    cmp al, [rcx]
    jne .no
    inc rcx
    inc rdx
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

run_selftest:
    PROC_BEGIN
    mov byte [filter], 0
    call next_token
    test eax, eax
    jz .start
    lea rcx, [filter]
    lea rdx, [token]
    call str_copy
.start:
    lea rbx, [tests_begin]
.next:
    lea rax, [tests_end]
    cmp rbx, rax
    jae .done
    cmp qword [rbx], 0
    je .skip
    mov rcx, [rbx + 8]
    lea rdx, [filter]
    call starts_with
    test eax, eax
    jz .skip
    lea rcx, [s_group]
    call t_print
    mov rcx, [rbx + 8]
    call t_print
    lea rcx, [s_nl]
    call t_print
    call t_defaults
    call qword [rbx]
.skip:
    add rbx, 16
    jmp .next
.done:
    lea rcx, [s_checks]
    call t_print
    mov ecx, [checks]
    call t_print_num
    lea rcx, [s_failed]
    call t_print
    mov ecx, [t_failures]
    call t_print_num
    mov ecx, [t_failures]
    call ExitProcess

run_list:
    PROC_BEGIN
    lea rbx, [tests_begin]
.next:
    lea rax, [tests_end]
    cmp rbx, rax
    jae .done
    cmp qword [rbx], 0
    je .skip
    mov rcx, [rbx + 8]
    call t_print
    lea rcx, [s_nl]
    call t_print
.skip:
    add rbx, 16
    jmp .next
.done:
    xor ecx, ecx
    call ExitProcess

; ---------------------------------------------------------------- screenshot
; eax = write framebuf as a BMP to path rcx
write_bmp:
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
    lea rdx, [bmp_header]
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

; a wall of every block id high in the sky, the camera in front of it
build_gallery:
    PROC_BEGIN
    xor ecx, ecx
    mov edx, 112
    mov r8d, -6
    call game_teleport
    call chunks_load_sync
    ; clear the space
    mov r13d, -10
.cz:
    mov r12d, -16
.cx:
    mov r14d, 100
.cy:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    xor r9d, r9d
    call world_set_raw
    inc r14d
    cmp r14d, WORLD_H
    jb .cy
    inc r12d
    cmp r12d, 16
    jle .cx
    inc r13d
    cmp r13d, 14
    jle .cz
    mov ecx, -16
    mov edx, -10
    mov r8d, 17
    mov r9d, 15
    call light_relight_area
    mov ebx, 1
.block:
    lea eax, [rbx - 1]
    xor edx, edx
    mov ecx, 13
    div ecx                          ; eax = row, edx = column
    lea ecx, [rdx * 2 - 12]
    lea edx, [rax * 2 + 110]
    neg edx
    add edx, 228                     ; first row on top: y = 118 - 2 row
    mov r8d, 10
    mov r9d, ebx
    call world_set
    inc ebx
    cmp ebx, NUM_BLOCKS
    jb .block
    xor ecx, ecx
    mov edx, 112
    mov r8d, -6
    call game_teleport               ; feet at (0.5, 112, -5.5)
    mov dword [player_y], __float32__(112.9)
    mov dword [yaw], 0
    mov dword [pitch], 0
    PROC_END

run_shot:
    PROC_BEGIN 16
    call next_token
    test eax, eax
    jz .fail
    lea rcx, [shot_path]
    lea rdx, [token]
    call str_copy
    call save_disable
    mov ecx, TEST_SEED
    call game_new_world
    mov dword [captured], 1
    mov dword [fps_value], 60
    mov dword [name_timer], __float32__(2.0)
    xor ebx, ebx                     ; which number comes next
.arg:
    call next_token
    test eax, eax
    jz .render
    lea rcx, [token]
    lea rdx, [arg_pause]
    call str_equal
    test eax, eax
    jz .not_pause
    lea rcx, [screen_pause]
    call ui_open
    jmp .arg
.not_pause:
    lea rcx, [token]
    lea rdx, [arg_gallery]
    call str_equal
    test eax, eax
    jz .not_gallery
    call build_gallery
    jmp .arg
.not_gallery:
    lea rcx, [token]
    lea rdx, [arg_loading]
    call str_equal
    test eax, eax
    jz .number
    mov ecx, 450
    xor edx, edx
    xor r8d, r8d
    call menu_loading
    jmp .write
.number:
    call parse_int
    cmp ebx, 0
    jne .not_x
    mov LV(0), eax
    jmp .used
.not_x:
    cmp ebx, 1
    jne .not_y
    mov LV(4), eax
    jmp .used
.not_y:
    cmp ebx, 2
    jne .not_z
    ; x y z known: move there (eye mid-cell) and load around it
    mov ecx, LV(0)
    mov edx, LV(4)
    mov r8d, eax
    call game_teleport
    cvtsi2ss xmm0, dword LV(4)
    addss xmm0, [f_half]
    subss xmm0, [f_eye]
    movss [player_y], xmm0
    call chunks_load_sync
    jmp .used
.not_z:
    cvtsi2ss xmm0, eax
    mulss xmm0, [f_deg]
    cmp ebx, 3
    jne .not_yaw
    movss [yaw], xmm0
    jmp .used
.not_yaw:
    movss [pitch], xmm0
.used:
    inc ebx
    jmp .arg
.render:
    call pick_target
    call render_frame
    xorps xmm0, xmm0
    call draw_hud
    xorps xmm0, xmm0
    call ui_draw
.write:
    lea rcx, [shot_path]
    call write_bmp
    test eax, eax
    jz .fail
    xor ecx, ecx
    call ExitProcess
.fail:
    mov ecx, 1
    call ExitProcess

; ---------------------------------------------------------------- benchmark
run_bench:
    PROC_BEGIN 32
    call save_disable
    mov ecx, TEST_SEED
    call game_new_world
    call render_frame
    lea rcx, LV(16)
    call QueryPerformanceFrequency
    lea rcx, LV(0)
    call QueryPerformanceCounter
    mov ebx, 200
.frame:
    movss xmm0, [yaw]
    addss xmm0, [f_pi_100]
    movss [yaw], xmm0
    call render_frame
    dec ebx
    jnz .frame
    lea rcx, LV(8)
    call QueryPerformanceCounter
    mov rax, LV(8)
    sub rax, LV(0)
    mov rcx, 1000000 / 200
    mul rcx
    div qword LV(16)
    mov rbx, rax
    lea rcx, [s_bench]
    call t_print
    mov ecx, ebx
    call t_print_num
    lea rcx, [s_threads]
    call t_print
    mov ecx, [render_threads]
    call t_print_num
    xor ecx, ecx
    call ExitProcess

; ---------------------------------------------------------------- perf
; --perf [width height distance packets]: defaults 1280 720 3 1
run_perf:
    PROC_BEGIN 16
    mov dword LV(0), 1280
    mov dword LV(4), 720
    mov dword LV(8), 3
    mov dword LV(12), 1
    xor ebx, ebx
.arg:
    call next_token
    test eax, eax
    jz .go
    call parse_int
    mov LV(rbx * 4), eax
    inc ebx
    cmp ebx, 4
    jb .arg
.go:
    mov eax, LV(12)
    mov [render_packets], eax
    mov ecx, LV(0)
    mov edx, LV(4)
    mov r8d, LV(8)
    call perf_run
    xor ecx, ecx
    call ExitProcess

; ---------------------------------------------------------------- crash
; a deliberate fault: a write to address 0
run_crashtest:
    xor ecx, ecx
    mov [rcx], ecx
    ret

; ---------------------------------------------------------------- dispatch
; returns for a normal start; test modes never return
parse_command_line:
    PROC_BEGIN
    mov ecx, -11
    call GetStdHandle
    mov [hout], rax
    call GetCommandLineA
    mov [cursor], rax
    call next_token                  ; program name
    call next_token
    test eax, eax
    jz .normal
%macro MODE 2
    lea rcx, [token]
    lea rdx, [%1]
    call str_equal
    test eax, eax
    jz %%no
    call %2
%%no:
%endmacro
    MODE arg_selftest, run_selftest
    MODE arg_crashtest, run_crashtest
    MODE arg_list, run_list
    MODE arg_shot, run_shot
    MODE arg_bench, run_bench
    MODE arg_perf, run_perf
.normal:
    PROC_END
