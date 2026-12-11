; Blockcraft ASM - the game tick (20 per second). Owner: ARCH.
; game_tick: time, scheduled block ticks, random block ticks, entities, then
; every TICK hook (auto-discovered, see common.inc).
%include "common.inc"

global game_tick, sched_add, sched_clear, sched_count, run_hook_list
global hooks_init_run, hooks_tick_begin, hooks_tick_end
global hooks_frame_begin, hooks_frame_end, random_ticks_per_chunk
global hooks_reset_run

%define SCHED_MAX     8192
%define SCHED_BATCH   1000               ; at most this many fire per tick
; entry: x, y, z, id, due tick (low 32 bits)
%define SE_X  0
%define SE_Y  4
%define SE_Z  8
%define SE_ID 12
%define SE_DUE 16
%define SE_SIZE 20
%define RTICK_RADIUS  8                  ; chunks around the player that tick

; list markers (a null entry each; the runner skips nulls)
[section .rdata$ini_a rdata align=8]
hooks_init_begin: dq 0
[section .rdata$ini_z rdata align=8]
hooks_init_end: dq 0
[section .rdata$tik_a rdata align=8]
hooks_tick_begin: dq 0
[section .rdata$tik_z rdata align=8]
hooks_tick_end: dq 0
[section .rdata$frm_a rdata align=8]
hooks_frame_begin: dq 0
[section .rdata$frm_z rdata align=8]
hooks_frame_end: dq 0
[section .rdata$rst_a rdata align=8]
hooks_reset_begin: dq 0
[section .rdata$rst_z rdata align=8]
hooks_reset_end: dq 0

section .data
align 4
random_ticks_per_chunk: dd 80

section .bss
alignb 8
sched:          resb SCHED_MAX * SE_SIZE
batch:          resb SCHED_BATCH * SE_SIZE
sched_count:    resd 1

section .text

; call every procedure listed between rcx and rdx (xmm0 is passed on)
run_hook_list:
    PROC_BEGIN 16
    mov rsi, rcx
    mov rdi, rdx
    movss LV(0), xmm0
.next:
    cmp rsi, rdi
    jae .done
    mov rax, [rsi]
    test rax, rax
    jz .skip
    movss xmm0, LV(0)
    call rax
.skip:
    add rsi, 8
    jmp .next
.done:
    PROC_END

hooks_init_run:
    sub rsp, 40
    lea rcx, [hooks_init_begin]
    lea rdx, [hooks_init_end]
    call run_hook_list
    add rsp, 40
    ret

hooks_reset_run:
    sub rsp, 40
    lea rcx, [hooks_reset_begin]
    lea rdx, [hooks_reset_end]
    call run_hook_list
    add rsp, 40
    ret

; schedule a tick for the block at (ecx, edx, r8d) in r9d ticks. It fires
; only if the same block id is still there. Duplicates are ignored.
sched_add:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    call get_block
    mov ebx, eax
    ; already pending?
    lea rsi, [sched]
    mov ecx, [sched_count]
.dup:
    test ecx, ecx
    jz .add
    cmp [rsi + SE_X], r12d
    jne .other
    cmp [rsi + SE_Y], r13d
    jne .other
    cmp [rsi + SE_Z], r14d
    jne .other
    cmp [rsi + SE_ID], ebx
    je .done
.other:
    add rsi, SE_SIZE
    dec ecx
    jmp .dup
.add:
    mov eax, [sched_count]
    cmp eax, SCHED_MAX
    jae .done
    imul eax, eax, SE_SIZE
    lea rsi, [sched]
    add rsi, rax
    mov [rsi + SE_X], r12d
    mov [rsi + SE_Y], r13d
    mov [rsi + SE_Z], r14d
    mov [rsi + SE_ID], ebx
    mov eax, [world_time]
    add eax, r15d
    mov [rsi + SE_DUE], eax
    inc dword [sched_count]
.done:
    PROC_END

sched_clear:
    mov dword [sched_count], 0
    ret

; fire the due scheduled ticks
sched_run:
    PROC_BEGIN
    ; move due entries into the batch (they may schedule new ones)
    xor r12d, r12d                   ; batch size
    lea rsi, [sched]
    xor ebx, ebx                     ; index
.scan:
    cmp ebx, [sched_count]
    jae .fire
    cmp r12d, SCHED_BATCH
    jae .fire
    imul eax, ebx, SE_SIZE
    lea rdi, [rsi + rax]
    mov eax, [rdi + SE_DUE]
    sub eax, [world_time]
    jg .keep
    ; copy to batch
    imul ecx, r12d, SE_SIZE
    lea rdx, [batch]
    add rdx, rcx
    movdqu xmm0, [rdi]
    movdqu [rdx], xmm0
    mov eax, [rdi + 16]
    mov [rdx + 16], eax
    inc r12d
    ; remove: move the last entry here
    dec dword [sched_count]
    mov eax, [sched_count]
    imul eax, eax, SE_SIZE
    lea rcx, [rsi + rax]
    movdqu xmm0, [rcx]
    movdqu [rdi], xmm0
    mov eax, [rcx + 16]
    mov [rdi + 16], eax
    jmp .scan
.keep:
    inc ebx
    jmp .scan
.fire:
    xor ebx, ebx
.call:
    cmp ebx, r12d
    jae .done
    imul eax, ebx, SE_SIZE
    lea rdi, [batch]
    add rdi, rax
    mov ecx, [rdi + SE_X]
    mov edx, [rdi + SE_Y]
    mov r8d, [rdi + SE_Z]
    call get_block
    cmp eax, [rdi + SE_ID]
    jne .skip
    BLK_ROW rax, rax
    mov rax, [rax + BR_STICK]
    test rax, rax
    jz .skip
    mov ecx, [rdi + SE_X]
    mov edx, [rdi + SE_Y]
    mov r8d, [rdi + SE_Z]
    call rax
.skip:
    inc ebx
    jmp .call
.done:
    PROC_END

; random ticks: random_ticks_per_chunk cells of every loaded chunk near the
; player; blocks with BF_RTICK get BR_RTICK
random_ticks:
    PROC_BEGIN 16
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    sar eax, CHUNK_BITS
    mov LV(0), eax
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    sar eax, CHUNK_BITS
    mov LV(4), eax
    lea rbx, [chunk_slots]
    xor r15d, r15d
.slot:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .next_slot
    mov eax, [rbx + CS_CX]
    sub eax, LV(0)
    cdq
    xor eax, edx
    sub eax, edx
    cmp eax, RTICK_RADIUS
    jg .next_slot
    mov eax, [rbx + CS_CZ]
    sub eax, LV(4)
    cdq
    xor eax, edx
    sub eax, edx
    cmp eax, RTICK_RADIUS
    jg .next_slot
    mov r14d, [random_ticks_per_chunk]
.cell:
    test r14d, r14d
    jz .next_slot
    dec r14d
    call rng_next
    mov r12d, eax                    ; bits: x 0..3, z 4..7, y 8..14
    mov esi, [rbx + CS_CX]
    shl esi, CHUNK_BITS
    mov ecx, r12d
    and ecx, 15
    add esi, ecx                     ; x
    mov edi, [rbx + CS_CZ]
    shl edi, CHUNK_BITS
    mov ecx, r12d
    shr ecx, 4
    and ecx, 15
    add edi, ecx                     ; z
    mov r13d, r12d
    shr r13d, 8
    and r13d, WORLD_H - 1            ; y
    WINDEX eax, esi, r13d, edi, ecx
    lea rcx, [world_blocks]
    movzx eax, byte [rcx + rax]
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_RTICK
    jz .cell
    BLK_ROW rax, rax
    mov rax, [rax + BR_RTICK]
    test rax, rax
    jz .cell
    mov ecx, esi
    mov edx, r13d
    mov r8d, edi
    call rax
    jmp .cell
.next_slot:
    add rbx, CSLOT_SIZE
    inc r15d
    cmp r15d, WCHUNKS * WCHUNKS
    jb .slot
    PROC_END

; one game tick
game_tick:
    PROC_BEGIN
    inc qword [tick_count]
    inc qword [world_time]
    call sched_run
    call random_ticks
    call entity_tick_all
    lea rcx, [hooks_tick_begin]
    lea rdx, [hooks_tick_end]
    call run_hook_list
    PROC_END
