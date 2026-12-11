; Blockcraft ASM - small helpers every module may use. Owner: ARCH.
; All procedures are Win64; "leaf" ones touch only the registers named.
%include "common.inc"

global rng_next, rng_range, rng_float, rng_seed, rng_state
global str_len, str_copy, str_equal, str_hex, str_int, mem_zero, mem_copy
global math_sincos, floor_int

section .data
align 4
rng_state:  dd 0x9E3779B9

section .rdata align=16
f_inv24:    dd 0.000000059604645            ; 1 / 2^24

section .text

; seed the main-thread generator (ecx = seed, 0 is replaced). leaf
rng_seed:
    test ecx, ecx
    jnz .ok
    mov ecx, 0x9E3779B9
.ok:
    mov [rng_state], ecx
    ret

; eax = next xorshift32 value of the main-thread generator. leaf: eax ecx
; (worker threads must use their own hash, never this)
rng_next:
    mov eax, [rng_state]
    mov ecx, eax
    shl ecx, 13
    xor eax, ecx
    mov ecx, eax
    shr ecx, 17
    xor eax, ecx
    mov ecx, eax
    shl ecx, 5
    xor eax, ecx
    mov [rng_state], eax
    ret

; eax = random integer in [0, ecx). leaf: eax ecx edx r8
rng_range:
    mov r8d, ecx
    call rng_next
    test r8d, r8d
    jz .zero
    xor edx, edx
    div r8d
    mov eax, edx
    ret
.zero:
    xor eax, eax
    ret

; xmm0 = random float in [0, 1). leaf: eax ecx xmm0
rng_float:
    call rng_next
    shr eax, 8
    cvtsi2ss xmm0, eax
    mulss xmm0, [f_inv24]
    ret

; eax = length of string rcx. leaf
str_len:
    xor eax, eax
.loop:
    cmp byte [rcx + rax], 0
    je .done
    inc eax
    jmp .loop
.done:
    ret

; copy string rdx to rcx; rax = address of the terminator written. leaf
str_copy:
    mov al, [rdx]
    mov [rcx], al
    test al, al
    jz .done
    inc rcx
    inc rdx
    jmp str_copy
.done:
    mov rax, rcx
    ret

; eax = 1 if strings rcx and rdx are equal. leaf
str_equal:
    mov al, [rcx]
    cmp al, [rdx]
    jne .no
    inc rcx
    inc rdx
    test al, al
    jnz str_equal
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; write edx as 8 lower-case hex digits at rcx (no terminator); rax = rcx + 8
str_hex:
    mov r8d, 8
.digit:
    rol edx, 4
    mov eax, edx
    and eax, 15
    cmp eax, 10
    jb .num
    add eax, 'a' - 10 - '0'
.num:
    add eax, '0'
    mov [rcx], al
    inc rcx
    dec r8d
    jnz .digit
    mov byte [rcx], 0
    mov rax, rcx
    ret

; write signed edx in decimal at rcx with a terminator; rax = terminator
str_int:
    mov eax, edx
    test eax, eax
    jns .positive
    mov byte [rcx], '-'
    inc rcx
    neg eax
.positive:
    mov r8, rcx
    mov r9d, 10
.split:
    xor edx, edx
    div r9d
    add dl, '0'
    mov [rcx], dl
    inc rcx
    test eax, eax
    jnz .split
    mov byte [rcx], 0
    mov rax, rcx
    dec rcx                          ; reverse the digits in place
.reverse:
    cmp r8, rcx
    jae .done
    mov dl, [r8]
    mov r9b, [rcx]
    mov [r8], r9b
    mov [rcx], dl
    inc r8
    dec rcx
    jmp .reverse
.done:
    ret

; zero rdx bytes at rcx. leaf: rax rcx rdx rdi (rdi restored)
mem_zero:
    push rdi
    mov rdi, rcx
    mov rcx, rdx
    xor eax, eax
    rep stosb
    pop rdi
    ret

; copy r8 bytes from rdx to rcx (no overlap). leaf
mem_copy:
    push rsi
    push rdi
    mov rdi, rcx
    mov rsi, rdx
    mov rcx, r8
    rep movsb
    pop rdi
    pop rsi
    ret

; xmm0 = sin(xmm0), xmm1 = cos(xmm0). leaf (x87)
math_sincos:
    sub rsp, 24
    movss [rsp], xmm0
    fld dword [rsp]
    fsincos
    fstp dword [rsp + 4]             ; cos
    fstp dword [rsp]                 ; sin
    movss xmm0, [rsp]
    movss xmm1, [rsp + 4]
    add rsp, 24
    ret

; eax = floor(xmm0). leaf
floor_int:
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    ret
