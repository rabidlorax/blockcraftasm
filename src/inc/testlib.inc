; Blockcraft ASM - macros for test files (*_test.asm). Owner: ARCH.
; A test file: %include "testlib.inc", then for each test procedure
;   TEST my_proc, "module: what it shows"
;   my_proc: PROC_BEGIN ... CHECK s_name (edx = passed) ... PROC_END
; Run: blockcraft.exe --selftest [name prefix]   (exit code = failures)
; Helpers (test/runner.asm): t_check(rcx name, edx ok), t_print(rcx),
;   t_print_num(ecx), t_world(ecx seed, edx radius) fresh world without
;   files, t_send(ecx msg, edx wparam), t_run(ecx frames of 1/60 s).
; t_world puts the player on the grass at (0, 0) and restarts the random
; streams and the tick counter; every test also starts with default options.
%ifndef TESTLIB_INC
%define TESTLIB_INC
%include "common.inc"

%macro SEND 2
    mov ecx, %1
    mov edx, %2
    call t_send
%endmacro

%macro RUN 1
    mov ecx, %1
    call t_run
%endmacro

; put the player at rest at relative (x, y, z) looking along (yaw, pitch)
%macro STAND 5
    mov dword [player_x], __float32__(%1)
    mov dword [player_y], __float32__(%2)
    mov dword [player_z], __float32__(%3)
    mov dword [yaw], __float32__(%4)
    mov dword [pitch], __float32__(%5)
    mov dword [vel_x], 0
    mov dword [vel_y], 0
    mov dword [vel_z], 0
%endmacro

%macro SET_BLOCK 4
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call set_block
%endmacro

; edx = 1 if block (x, y, z) equals id
%macro BLOCK_IS 4
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    call get_block
    xor edx, edx
    cmp eax, %4
    sete dl
%endmacro

; report a check named by a string literal; the result is already in edx
%macro CHECK 1
    [section .rdata]
    %%s: db %1, 0
    __?SECT?__
    lea rcx, [%%s]
    call t_check
%endmacro

; edx = 1 if low <= xmm0 <= high (float literals)
%macro IN_RANGE 2
    xor edx, edx
    mov eax, __float32__(%1)
    movd xmm1, eax
    comiss xmm0, xmm1
    jb %%out
    mov eax, __float32__(%2)
    movd xmm1, eax
    comiss xmm0, xmm1
    ja %%out
    mov edx, 1
%%out:
%endmacro

%endif
