; Blockcraft ASM - say where a crash happened instead of dying without a word.
; The code has no unwind tables, so no SEH filter is ever reached; a vectored
; handler runs before any unwinding. It reports the time, the exception, the
; faulting address as image offset, the address that was touched and the words
; on the stack that point into our code (a rough call chain). Offsets are
; looked up in build/blockcraft.map. The report goes to standard output (the
; self test output) and, as the windowed game has none, is added to crash.log
; beside the exe.
%include "common.inc"

extern AddVectoredExceptionHandler, GetModuleHandleA, GetStdHandle, WriteFile
extern GetCurrentProcess, GetCurrentThreadId, TerminateProcess, Sleep
extern GetModuleFileNameA, CreateFileA, CloseHandle, GetLocalTime

global crash_init, crash_log_path

%define CALLERS  16                      ; return addresses reported at most
%define SCAN     2048                    ; stack words looked at, at most

section .rdata align=8
s_head:     db "CRASH: exception ", 0
s_at:       db " at image+", 0
s_abs:      db " (address ", 0
s_thread:   db ") thread ", 0
s_read:     db 13, 10, "CRASH: reading address ", 0
s_write:    db 13, 10, "CRASH: writing address ", 0
s_stack:    db 13, 10, "CRASH: stack", 0
s_plus:     db " image+", 0
s_end:      db 13, 10, 0
s_when:     db "CRASH: time ", 0
s_dash:     db "-", 0
s_space:    db " ", 0
s_colon:    db ":", 0
s_nl:       db 13, 10, 0
s_log:      db "crash.log", 0

section .bss
alignb 8
image_base: resq 1
text_lo:    resq 1
text_hi:    resq 1
busy:       resd 1                       ; one report at a time
written:    resd 1
line_len:   resd 1
line:       resb 1024
now:        resw 8                       ; SYSTEMTIME
crash_log_path: resb 320                 ; filled at start: little to do later

section .text

; append the string at rsi. clobbers rax rcx rsi
put_str:
    mov ecx, [line_len]
.next:
    mov al, [rsi]
    inc rsi
    test al, al
    jz .done
    cmp ecx, 1024
    jae .done
    lea r8, [line]
    mov [r8 + rcx], al
    inc ecx
    jmp .next
.done:
    mov [line_len], ecx
    ret

; append rdx as ecx hex digits (1..16). clobbers rax rcx rdx r8 r9
put_hex:
    mov r9d, ecx
    mov ecx, [line_len]
    cmp ecx, 1024 - 16
    ja .done
    shl r9d, 2                           ; bits
.digit:
    sub r9d, 4
    mov rax, rdx
    xchg ecx, r9d
    shr rax, cl
    xchg ecx, r9d
    and eax, 15
    add eax, '0'
    cmp eax, '9'
    jbe .store
    add eax, 'A' - '9' - 1
.store:
    lea r8, [line]
    mov [r8 + rcx], al
    inc ecx
    test r9d, r9d
    jnz .digit
    mov [line_len], ecx
.done:
    ret

; append eax as ecx decimal digits, zero padded. clobbers rax rcx rdx r8-r10
put_dec:
    mov r10d, [line_len]
    cmp r10d, 1024 - 16
    ja .done
    add r10d, ecx
    mov [line_len], r10d
    mov r9d, 10
.digit:
    xor edx, edx
    div r9d
    add dl, '0'
    dec r10d
    lea r8, [line]
    mov [r8 + r10], dl
    dec ecx
    jnz .digit
.done:
    ret

%macro DEC_FIELD 2                       ; SYSTEMTIME word, digits
    movzx eax, word [now + %1 * 2]
    mov ecx, %2
    call put_dec
%endmacro

%macro SAY 1
    lea rsi, [%1]
    call put_str
%endmacro
%macro HEX 2                             ; value, digits
    mov rdx, %1
    mov ecx, %2
    call put_hex
%endmacro

; LONG handler(EXCEPTION_POINTERS* rcx)
crash_handler:
    PROC_BEGIN
    mov rbx, [rcx]                       ; EXCEPTION_RECORD
    mov r12, [rcx + 8]                   ; CONTEXT
    mov r13d, [rbx]                      ; code
    cmp r13d, 0xC0000005                 ; access violation
    je .ours
    cmp r13d, 0xC0000006                 ; page could not be read in
    je .ours
    cmp r13d, 0xC000001D                 ; illegal instruction
    je .ours
    cmp r13d, 0xC0000094                 ; integer divide by zero
    je .ours
    cmp r13d, 0xC0000095                 ; integer overflow
    je .ours
    cmp r13d, 0xC0000096                 ; privileged instruction
    je .ours
    cmp r13d, 0xC00000FD                 ; stack overflow
    jne .pass
.ours:
    mov eax, 1
    xchg eax, [busy]
    test eax, eax
    jz .report
    mov ecx, 2000                        ; another thread is reporting
    call Sleep
    jmp .pass
.report:
    mov dword [line_len], 0
    lea rcx, [now]
    call GetLocalTime
    SAY s_when
    DEC_FIELD 0, 4                       ; year
    SAY s_dash
    DEC_FIELD 1, 2                       ; month
    SAY s_dash
    DEC_FIELD 3, 2                       ; day (2 is the day of the week)
    SAY s_space
    DEC_FIELD 4, 2
    SAY s_colon
    DEC_FIELD 5, 2
    SAY s_colon
    DEC_FIELD 6, 2
    SAY s_nl
    mov r14, [r12 + 0xF8]                ; rip
    SAY s_head
    HEX r13, 8
    SAY s_at
    mov rax, r14
    sub rax, [image_base]
    HEX rax, 8
    SAY s_abs
    HEX r14, 16
    SAY s_thread
    call GetCurrentThreadId
    mov edi, eax
    HEX rdi, 8
    cmp r13d, 0xC0000005
    jne .callers
    cmp qword [rbx + 32], 1
    je .wrote
    SAY s_read
    jmp .touched
.wrote:
    SAY s_write
.touched:
    HEX qword [rbx + 40], 16
.callers:
    SAY s_stack
    mov r15, [r12 + 0x98]                ; rsp
    cmp r15, [gs:16]                     ; a broken rsp: do not walk it
    jb .printed
    mov rax, [gs:8]                      ; top of this thread's stack
    sub rax, r15
    jbe .printed
    shr rax, 3
    mov ecx, SCAN
    cmp rax, rcx
    cmova rax, rcx
    mov edi, eax                         ; words left to look at
    xor ebp, ebp                         ; reported
.word:
    test edi, edi
    jz .printed
    mov r14, [r15]
    add r15, 8
    dec edi
    cmp r14, [text_lo]
    jb .word
    cmp r14, [text_hi]
    jae .word
    SAY s_plus
    sub r14, [image_base]
    HEX r14, 8
    inc ebp
    cmp ebp, CALLERS
    jb .word
.printed:
    SAY s_end
    mov ecx, -11                         ; standard output
    call GetStdHandle
    mov rcx, rax
    lea rdx, [line]
    mov r8d, [line_len]
    lea r9, [written]
    mov qword [rsp + 32], 0
    call WriteFile
    ; the same at the end of crash.log
    lea rcx, [crash_log_path]
    mov edx, 4                           ; FILE_APPEND_DATA
    mov r8d, 1                           ; others may read it
    xor r9d, r9d
    mov dword [rsp + 32], 4              ; OPEN_ALWAYS
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .logged
    mov rdi, rax
    mov rcx, rdi
    lea rdx, [line]
    mov r8d, [line_len]
    lea r9, [written]
    mov qword [rsp + 32], 0
    call WriteFile
    mov rcx, rdi
    call CloseHandle
.logged:
    mov dword [busy], 0
    ; in our code nothing can handle it: end here, with the exception code.
    ; Inside a DLL it may still be handled there: carry on searching
    mov rax, [r12 + 0xF8]
    cmp rax, [text_lo]
    jb .pass
    cmp rax, [text_hi]
    jae .pass
    call GetCurrentProcess
    mov rcx, rax
    mov edx, r13d
    call TerminateProcess
.pass:
    xor eax, eax                         ; EXCEPTION_CONTINUE_SEARCH
    PROC_END

; report crashes from now on, on every thread
crash_init:
    PROC_BEGIN
    xor ecx, ecx                         ; <exe folder>\crash.log
    lea rdx, [crash_log_path]
    mov r8d, 260
    call GetModuleFileNameA
    lea rsi, [crash_log_path]
    mov rdi, rsi                         ; after the last backslash
.scan:
    mov al, [rsi]
    test al, al
    jz .cut
    inc rsi
    cmp al, '\'
    jne .scan
    mov rdi, rsi
    jmp .scan
.cut:
    mov rcx, rdi
    lea rdx, [s_log]
    call str_copy
    xor ecx, ecx
    call GetModuleHandleA
    mov [image_base], rax
    mov ecx, [rax + 0x3C]                ; PE header
    add rcx, rax
    mov edx, [rcx + 24 + 20]             ; BaseOfCode
    add rdx, rax
    mov [text_lo], rdx
    mov eax, [rcx + 24 + 4]              ; SizeOfCode
    add rdx, rax
    mov [text_hi], rdx
    mov ecx, 1                           ; first in the list
    lea rdx, [crash_handler]
    call AddVectoredExceptionHandler
    PROC_END
