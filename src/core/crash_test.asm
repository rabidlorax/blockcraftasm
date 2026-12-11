; Blockcraft ASM - test of the crash report (crash.asm). A second copy of the
; program is started to fault on purpose; it never opens a window and its
; standard output goes nowhere. A crash.log already there is put back.
%include "testlib.inc"

extern GetModuleFileNameA, CreateProcessA, WaitForSingleObject
extern GetExitCodeProcess, TerminateProcess, CloseHandle
extern DeleteFileA, MoveFileExA

%define CREATE_NO_WINDOW    0x08000000
%define USE_STD_HANDLES     0x100

TEST crash_t_log, "crash: a fault is reported in crash.log beside the exe"

section .rdata
ct_quote:       db '"', 0
ct_args:        db '" --crashtest', 0
ct_keep:        db ".keep", 0
ct_time:        db "CRASH: time ", 0
ct_code:        db "CRASH: exception C0000005 at image+", 0
ct_write:       db "CRASH: writing address 0000000000000000", 0

section .bss
alignb 8
ct_startup:     resb 104
ct_process:     resb 24
ct_exe:         resb 320
ct_command:     resb 400
ct_kept:        resb 360
ct_text:        resb 4096

section .text

; eax = 1 if string rcx holds string rdx. leaf
ct_holds:
    xor eax, eax
.start:
    mov r8, rcx
    mov r9, rdx
.next:
    mov al, [r9]
    test al, al
    jz .yes
    cmp al, [r8]
    jne .shift
    inc r8
    inc r9
    jmp .next
.shift:
    cmp byte [rcx], 0
    je .no
    inc rcx
    jmp .start
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

crash_t_log:
    PROC_BEGIN 16
    ; keep a real report out of the way
    lea rcx, [ct_kept]
    lea rdx, [crash_log_path]
    call str_copy
    mov rcx, rax
    lea rdx, [ct_keep]
    call str_copy
    lea rcx, [crash_log_path]
    lea rdx, [ct_kept]
    mov r8d, 1                       ; replace
    call MoveFileExA
    mov r15d, eax                    ; there was one
    ; "<exe>" --crashtest
    xor ecx, ecx
    lea rdx, [ct_exe]
    mov r8d, 300
    call GetModuleFileNameA
    lea rcx, [ct_command]
    lea rdx, [ct_quote]
    call str_copy
    mov rcx, rax
    lea rdx, [ct_exe]
    call str_copy
    mov rcx, rax
    lea rdx, [ct_args]
    call str_copy
    lea rdi, [ct_startup]
    xor eax, eax
    mov ecx, 104 / 8
    rep stosq
    mov dword [ct_startup], 104
    mov dword [ct_startup + 60], USE_STD_HANDLES    ; all of them none
    lea rcx, [ct_exe]
    lea rdx, [ct_command]
    xor r8d, r8d
    xor r9d, r9d
    mov qword [rsp + 32], 0          ; no handles inherited
    mov qword [rsp + 40], CREATE_NO_WINDOW
    mov qword [rsp + 48], 0
    mov qword [rsp + 56], 0
    lea rax, [ct_startup]
    mov [rsp + 64], rax
    lea rax, [ct_process]
    mov [rsp + 72], rax
    call CreateProcessA
    xor ebx, ebx                     ; its exit code
    test eax, eax
    jz .ran
    mov rcx, [ct_process]
    mov edx, 60000
    call WaitForSingleObject
    test eax, eax
    jz .ended
    mov rcx, [ct_process]
    mov edx, 1
    call TerminateProcess
.ended:
    mov rcx, [ct_process]
    lea rdx, LV(0)
    call GetExitCodeProcess
    mov ebx, LV(0)
    mov rcx, [ct_process]
    call CloseHandle
    mov rcx, [ct_process + 8]
    call CloseHandle
.ran:
    xor edx, edx
    cmp ebx, 0xC0000005
    sete dl
    CHECK "crash: a fault ends the program with its code"
    lea rcx, [crash_log_path]
    lea rdx, [ct_text]
    mov r8d, 4095
    call file_read_all
    xor ecx, ecx
    cmp eax, -1
    cmove eax, ecx
    lea rcx, [ct_text]
    mov byte [rcx + rax], 0
    lea rdx, [ct_time]
    call ct_holds
    mov ebx, eax
    lea rcx, [ct_text]
    lea rdx, [ct_code]
    call ct_holds
    and ebx, eax
    lea rcx, [ct_text]
    lea rdx, [ct_write]
    call ct_holds
    mov edx, eax
    and edx, ebx
    CHECK "crash: and leaves the time, the fault and the address in crash.log"
    lea rcx, [crash_log_path]
    call DeleteFileA
    test r15d, r15d
    jz .done
    lea rcx, [ct_kept]
    lea rdx, [crash_log_path]
    mov r8d, 1
    call MoveFileExA
.done:
    PROC_END
