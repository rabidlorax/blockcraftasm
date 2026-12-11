; Blockcraft ASM - the picture on its way to the window. Owner: P25 PLATFORM.
; present_submit copies framebuf and hands it to a thread of its own, which
; enlarges it to the size of the picture, draws the black bars around it and
; copies it into the device context. Meanwhile the next frame is drawn, so a
; frame costs the longer of the two, not their sum.
;
; The enlarging is ours (GDI's StretchDIBits takes several milliseconds at
; 2560 x 1440) and takes the same pixels GDI does with COLORONCOLOR:
; destination x of width w shows source floor((2x + 1) * 640 / 2w), and so for
; rows (main_test.asm compares the two).
%include "common.inc"

extern CreateEventA, CreateThread, WaitForSingleObject, SetEvent
extern VirtualAlloc, VirtualFree, SetDIBitsToDevice, StretchDIBits, PatBlt
extern GdiFlush, QueryPerformanceCounter

global present_submit, present_wait, present_scale, present_busy

%define BLACKNESS     0x00000042
%define SRCCOPY       0x00CC0020
%define MEM_COMMIT_RESERVE 0x3000
%define MEM_RELEASE   0x8000
%define PAGE_RW       4
%define SLACK         256                  ; a row may be overrun by a store

section .rdata align=16
src_bmi:    dd 40, SCR_W, -SCR_H
            dw 1, 32
            dd 0, 0, 0, 0, 0, 0

section .bss
alignb 16
src_copy:   resd SCR_W * SCR_H           ; the frame being shown
col_start:  resd SCR_W + 1               ; first destination x of source x
col_width:  resd 1                       ; the width col_start is for
dst_bmi:    resd 11
alignb 8
dst_buf:    resq 1                       ; the enlarged picture
dst_bytes:  resq 1                       ; its room
present_busy: resq 1                     ; counter ticks the thread has worked
ev_go:      resq 1
ev_free:    resq 1                       ; set: nothing is on its way
worker:     resq 1
job_dc:     resq 1
job_cw:     resd 1                       ; the area of the device context
job_ch:     resd 1
job_x:      resd 1                       ; where the picture goes in it
job_y:      resd 1
job_w:      resd 1
job_h:      resd 1

section .text

; present_scale(rcx destination, edx width, r8d height): src_copy enlarged (or
; shrunk) to width x height pixels. The destination needs SLACK bytes beyond
; the picture
present_scale:
    PROC_BEGIN
    mov r12, rcx
    mov r13d, edx                    ; w
    mov r14d, r8d                    ; h
    cmp [col_width], r13d
    je .columns_known
    mov [col_width], r13d
    ; col_start[i] = floor((2 w i + 639) / 1280)
    lea rdi, [col_start]
    mov ecx, SCR_W * 2
    xor ebx, ebx
.column:
    mov eax, r13d
    imul eax, ebx
    lea eax, [rax * 2 + SCR_W - 1]
    xor edx, edx
    div ecx
    mov [rdi + rbx * 4], eax
    inc ebx
    cmp ebx, SCR_W
    jbe .column
.columns_known:
    mov r15d, -1                     ; the source row just written
    xor ebp, ebp                     ; destination row
    mov rdi, r12                     ; its first pixel
.row:
    cmp ebp, r14d
    jae .done
    lea eax, [rbp * 2 + 1]
    imul eax, eax, SCR_H
    xor edx, edx
    lea ecx, [r14 + r14]
    div ecx                          ; the source row
    cmp eax, r15d
    jne .expand
    ; the same as the row above
    mov rsi, r13
    shl rsi, 2
    neg rsi
    add rsi, rdi
    mov ecx, r13d
    mov rbx, rdi
    rep movsd
    mov rdi, rbx
    jmp .next
.expand:
    mov r15d, eax
    imul eax, eax, SCR_W
    lea rsi, [src_copy]
    lea rsi, [rsi + rax * 4]
    cmp r13d, SCR_W
    jne .wider
    mov ecx, SCR_W
    mov rbx, rdi
    rep movsd
    mov rdi, rbx
    jmp .next
.wider:
    lea r8, [col_start]
    xor ebx, ebx                     ; source x
    mov r9d, [r8]                    ; its first destination x
.pixel:
    mov r10d, [r8 + rbx * 4 + 4]
    movd xmm0, [rsi + rbx * 4]
    pshufd xmm0, xmm0, 0
    movdqu [rdi + r9 * 4], xmm0      ; four at once: the next one overwrites
    mov eax, r10d
    sub eax, r9d
    cmp eax, 4
    jbe .pixel_done
.more:
    add r9d, 4
    movdqu [rdi + r9 * 4], xmm0
    sub eax, 4
    cmp eax, 4
    ja .more
.pixel_done:
    mov r9d, r10d
    inc ebx
    cmp ebx, SCR_W
    jb .pixel
.next:
    lea rdi, [rdi + r13 * 4]
    inc ebp
    jmp .row
.done:
    PROC_END

; black over (ecx x, edx y, r8d w, r9d h) of the job's device context
black:
    PROC_BEGIN
    test r8d, r8d
    jle .done
    test r9d, r9d
    jle .done
    mov [rsp + 32], r9d
    mov r9d, r8d
    mov r8d, edx
    mov edx, ecx
    mov rcx, [job_dc]
    mov dword [rsp + 40], BLACKNESS
    call PatBlt
.done:
    PROC_END

; eax = 1 if dst_buf holds at least ecx bytes
room:
    PROC_BEGIN
    mov ebx, ecx
    mov eax, 1
    cmp rbx, [dst_bytes]
    jbe .done
    cmp qword [dst_buf], 0
    je .grow
    mov rcx, [dst_buf]
    xor edx, edx
    mov r8d, MEM_RELEASE
    call VirtualFree
    mov qword [dst_buf], 0
    mov qword [dst_bytes], 0
.grow:
    xor ecx, ecx
    mov rdx, rbx
    mov r8d, MEM_COMMIT_RESERVE
    mov r9d, PAGE_RW
    call VirtualAlloc
    mov [dst_buf], rax
    test rax, rax
    jz .done                         ; eax = 0
    mov [dst_bytes], rbx
    mov eax, 1
.done:
    PROC_END

; draw the job: bars, then the picture
show:
    PROC_BEGIN
    xor ecx, ecx                     ; left
    xor edx, edx
    mov r8d, [job_x]
    mov r9d, [job_ch]
    call black
    mov ecx, [job_x]                 ; right
    add ecx, [job_w]
    xor edx, edx
    mov r8d, [job_cw]
    sub r8d, ecx
    mov r9d, [job_ch]
    call black
    xor ecx, ecx                     ; above
    xor edx, edx
    mov r8d, [job_cw]
    mov r9d, [job_y]
    call black
    xor ecx, ecx                     ; below
    mov edx, [job_y]
    add edx, [job_h]
    mov r8d, [job_cw]
    mov r9d, [job_ch]
    sub r9d, edx
    call black

    mov r12d, [job_w]
    mov r13d, [job_h]
    test r12d, r12d
    jz .done
    test r13d, r13d
    jz .done
    lea r14, [src_copy]              ; as it is, at its own size
    lea r15, [src_bmi]
    cmp r12d, SCR_W
    jne .enlarge
    cmp r13d, SCR_H
    je .copy
.enlarge:
    mov ecx, r12d
    imul ecx, r13d
    lea ecx, [rcx * 4 + SLACK]
    call room
    test eax, eax
    jz .stretch
    mov rcx, [dst_buf]
    mov edx, r12d
    mov r8d, r13d
    call present_scale
    mov dword [dst_bmi], 40
    mov [dst_bmi + 4], r12d
    mov eax, r13d
    neg eax
    mov [dst_bmi + 8], eax
    mov dword [dst_bmi + 12], 1 | (32 << 16)
    mov r14, [dst_buf]
    lea r15, [dst_bmi]
.copy:
    mov rcx, [job_dc]
    mov edx, [job_x]
    mov r8d, [job_y]
    mov r9d, r12d
    mov [rsp + 32], r13d
    mov dword [rsp + 40], 0
    mov dword [rsp + 48], 0
    mov dword [rsp + 56], 0
    mov [rsp + 64], r13d
    mov [rsp + 72], r14
    mov [rsp + 80], r15
    mov dword [rsp + 88], 0
    call SetDIBitsToDevice
    jmp .done
.stretch:                            ; no memory for it: GDI can do it
    mov rcx, [job_dc]
    mov edx, [job_x]
    mov r8d, [job_y]
    mov r9d, r12d
    mov [rsp + 32], r13d
    mov dword [rsp + 40], 0
    mov dword [rsp + 48], 0
    mov dword [rsp + 56], SCR_W
    mov dword [rsp + 64], SCR_H
    lea rax, [src_copy]
    mov [rsp + 72], rax
    lea rax, [src_bmi]
    mov [rsp + 80], rax
    mov dword [rsp + 88], 0
    mov dword [rsp + 96], SRCCOPY
    call StretchDIBits
.done:
    call GdiFlush
    PROC_END

present_thread:
    PROC_BEGIN 16
.wait:
    mov rcx, [ev_go]
    mov edx, -1
    call WaitForSingleObject
    lea rcx, LV(0)
    call QueryPerformanceCounter
    call show
    lea rcx, LV(8)
    call QueryPerformanceCounter
    mov rax, LV(8)
    sub rax, LV(0)
    add [present_busy], rax
    mov rcx, [ev_free]
    call SetEvent
    jmp .wait

; start the thread once; eax = 1 if it runs
start_thread:
    PROC_BEGIN
    mov eax, 1
    cmp qword [worker], 0
    jne .done
    xor ecx, ecx                     ; both reset themselves
    xor edx, edx
    xor r8d, r8d
    xor r9d, r9d
    call CreateEventA
    mov [ev_go], rax
    xor ecx, ecx
    xor edx, edx
    mov r8d, 1                       ; nothing on its way yet
    xor r9d, r9d
    call CreateEventA
    mov [ev_free], rax
    xor ecx, ecx
    xor edx, edx
    lea r8, [present_thread]
    xor r9d, r9d
    mov qword [rsp + 32], 0
    mov qword [rsp + 40], 0
    call CreateThread
    mov [worker], rax
    test rax, rax
    setnz al
    movzx eax, al
.done:
    PROC_END

; until the picture handed over last is in its device context
present_wait:
    sub rsp, 40
    cmp qword [worker], 0
    je .done
    mov rcx, [ev_free]
    mov edx, -1
    call WaitForSingleObject
    mov rcx, [ev_free]
    call SetEvent
.done:
    add rsp, 40
    ret

; show framebuf in the device context rcx, whose area is edx x r8d pixels. It
; returns as soon as the frame is copied; the drawing follows on the thread
present_submit:
    PROC_BEGIN
    mov rbx, rcx
    mov r12d, edx
    mov r13d, r8d
    test r12d, r12d
    jz .done
    test r13d, r13d
    jz .done
    call start_thread
    mov r14d, eax
    test eax, eax
    jz .mine
    mov rcx, [ev_free]
    mov edx, -1
    call WaitForSingleObject
.mine:
    mov ecx, r12d
    mov edx, r13d
    call plat_fit                    ; pres_x .. pres_h (the mouse uses them)
    mov [job_dc], rbx
    mov [job_cw], r12d
    mov [job_ch], r13d
    mov eax, [pres_x]
    mov [job_x], eax
    mov eax, [pres_y]
    mov [job_y], eax
    mov eax, [pres_w]
    mov [job_w], eax
    mov eax, [pres_h]
    mov [job_h], eax
    lea rsi, [framebuf]
    lea rdi, [src_copy]
    mov ecx, SCR_W * SCR_H
    rep movsd
    test r14d, r14d
    jz .here                         ; no thread: draw it now
    mov rcx, [ev_go]
    call SetEvent
    jmp .done
.here:
    call show
.done:
    PROC_END
