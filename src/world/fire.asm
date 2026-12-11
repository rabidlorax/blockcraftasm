; Blockcraft ASM - fire spread, burning out, punching out; flint and steel.
; Owner: P14 FIRETNT.
;
; Fire is block B_FIRE, data = age 0..15. It stands on an opaque block or next
; to something that burns. Every 10 ticks it ages; with nothing to burn it
; goes out (age over 3), on an even age above 2 it tries to eat the six
; blocks around it and to jump to air nearby. At age 15 it only changes on
; random ticks. Burning TNT is primed. Updates wait in a queue of this module
; (not the shared scheduler); after a load, random ticks restart them.
;
; Interface (x y z absolute):
;   fire_light(ecx x, edx y, r8d z) -> eax 1 if a fire now burns there
;       (only into air): flint and steel
;   fire_can_stay(ecx x, edx y, r8d z) -> eax 1 if fire could exist there
;   fire_update(ecx x, edx y, r8d z): one update of the fire in that cell
;   fire_rand(ecx n) -> eax in [0, n), the stream of fire and explosions
;       (they do not disturb the game's rng). leaf: eax ecx edx
%include "common.inc"
%include "entity/tntdata.inc"

global fire_light, fire_can_stay, fire_update, fire_rand, fire_rand_state
global fire_queued

%define FIRE_DELAY      10
%define FIRE_BUDGET     512             ; updates per tick at most
%define FIRE_QCAP       8192            ; queued cells (power of 2)
%define FQ_X            0
%define FQ_Y            4
%define FQ_Z            8
%define FQ_DUE          12
%define FQ_SIZE         16

; ecx, edx, r8d = (r12d + dx, r13d + dy, r14d + dz)
%macro AT 3
    lea ecx, [r12 + (%1)]
    lea edx, [r13 + (%2)]
    lea r8d, [r14 + (%3)]
%endmacro

; frame + the cell (ecx, edx, r8d) in r12d, r13d, r14d
%macro CELL_PROC 0-1 0
    PROC_BEGIN %1
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
%endmacro

; fl: bit of the window cell (r12d, r13d, r14d): eax = dword, r10d = bit
%macro CELL_BIT 0
    WINDEX r10d, r12d, r13d, r14d, eax
    mov eax, r10d
    shr eax, 5
    and r10d, 31
%endmacro

%macro CALLBACK 3                       ; id, field, procedure
    mov ecx, %1
    mov edx, %2
    lea r8, [%3]
    call blk_set_cb
%endmacro

INIT fire_init
TICK fire_tick
RESET fire_reset

section .rdata align=4
fi_half:        dd 0.5

section .data
align 4
fire_rand_state: dd 0x7A3C9E21

section .bss
alignb 16
fire_ring:      resb FIRE_QCAP * FQ_SIZE
fire_bits:      resd WCELLS / 32        ; set = the cell is in the queue
fire_head:      resd 1
fire_queued:    resd 1
fire_now:       resd 1                  ; ticks seen by fire_tick

section .text

fire_init:
    PROC_BEGIN
    CALLBACK B_FIRE, BR_ADDED, fire_added
    CALLBACK B_FIRE, BR_NEIGHBOR, fire_neighbor
    CALLBACK B_FIRE, BR_RTICK, fire_update
    CALLBACK B_FIRE, BR_CANPLACE, fire_can_stay
    CALLBACK B_FIRE, BR_HIT, fire_out
    mov eax, I_FLINT_STEEL
    ITM_ROW rax, rax
    lea rcx, [flint_use]
    mov [rax + IR_USE], rcx
    ; the crafting table does not burn in this version
    mov eax, B_WORKBENCH
    BLK_ROW rax, rax
    and dword [rax + BR_FLAGS], ~BF_FLAMMABLE
    mov word [rax + BR_FIRE_ENC], 0     ; encouragement and flammability
    PROC_END

fire_rand:
    mov eax, [fire_rand_state]
    mov edx, eax
    shl edx, 13
    xor eax, edx
    mov edx, eax
    shr edx, 17
    xor eax, edx
    mov edx, eax
    shl edx, 5
    xor eax, edx
    mov [fire_rand_state], eax
    mul ecx                             ; edx = x * n >> 32
    mov eax, edx
    ret

; ================================================================ neighbours
; eax = how readily the block at (ecx, edx, r8d) catches (0 = does not burn)
fire_fuel:
    sub rsp, 40
    call get_block
    BLK_ROW rax, rax
    movzx eax, byte [rax + BR_FIRE_ENC]
    add rsp, 40
    ret

; eax = the largest fire_fuel of the six blocks around (ecx, edx, r8d)
fire_around:
    CELL_PROC
    xor ebx, ebx
    xor esi, esi
.face:
    lea rax, [neighbour_offsets]
    movsx ecx, byte [rax + rbx * 4]
    add ecx, r12d
    movsx edx, byte [rax + rbx * 4 + 1]
    add edx, r13d
    movsx r8d, byte [rax + rbx * 4 + 2]
    add r8d, r14d
    call fire_fuel
    cmp eax, esi
    cmova esi, eax
    inc ebx
    cmp ebx, 6
    jb .face
    mov eax, esi
    PROC_END

; eax = 1 if (ecx, edx, r8d) is on an opaque block
fire_floored:
    sub rsp, 40
    dec edx
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_OPAQUE
    setnz al
    movzx eax, al
    add rsp, 40
    ret

fire_can_stay:
    CELL_PROC
    call fire_floored
    test eax, eax
    jnz .done
    AT 0, 0, 0
    call fire_around
    test eax, eax
    setnz al
    movzx eax, al
.done:
    PROC_END

; ================================================================ queue
; queue an update of the fire at (ecx, edx, r8d). leaf: rax rcx r9 r10 r11
fire_schedule:
    cmp edx, WORLD_H
    jae .done
    mov r9d, [fire_queued]
    cmp r9d, FIRE_QCAP
    jae .done                           ; random ticks will come by
    WINDEX r10d, ecx, edx, r8d, eax
    mov eax, r10d
    shr eax, 5
    and r10d, 31
    lea r11, [fire_bits]
    bts dword [r11 + rax * 4], r10d
    jc .done
    add r9d, [fire_head]
    and r9d, FIRE_QCAP - 1
    shl r9d, 4                          ; * FQ_SIZE
    lea rax, [fire_ring]
    add rax, r9
    mov [rax + FQ_X], ecx
    mov [rax + FQ_Y], edx
    mov [rax + FQ_Z], r8d
    mov ecx, [fire_now]
    add ecx, FIRE_DELAY
    mov [rax + FQ_DUE], ecx
    inc dword [fire_queued]
.done:
    ret

; RESET: nothing of the last world's fire is pending
fire_reset:
    push rdi
    lea rdi, [fire_bits]
    xor eax, eax
    mov ecx, WCELLS / 32
    rep stosd
    mov [fire_head], eax
    mov [fire_queued], eax
    mov [fire_now], eax
    pop rdi
    ret

; TICK: run the updates that are due (the queue is in due order)
fire_tick:
    PROC_BEGIN
    inc dword [fire_now]
    mov ebx, FIRE_BUDGET
.next:
    cmp dword [fire_queued], 0
    je .done
    mov eax, [fire_head]
    shl eax, 4
    lea rsi, [fire_ring]
    add rsi, rax
    mov eax, [rsi + FQ_DUE]
    sub eax, [fire_now]
    jg .done
    mov r12d, [rsi + FQ_X]
    mov r13d, [rsi + FQ_Y]
    mov r14d, [rsi + FQ_Z]
    mov eax, [fire_head]
    inc eax
    and eax, FIRE_QCAP - 1
    mov [fire_head], eax
    dec dword [fire_queued]
    CELL_BIT
    lea r11, [fire_bits]
    btr dword [r11 + rax * 4], r10d
    AT 0, 0, 0
    call world_is_loaded
    test eax, eax
    jz .skip
    AT 0, 0, 0
    call fire_update
.skip:
    dec ebx
    jnz .next
.done:
    PROC_END

; ================================================================ the fire
; BR_ADDED
fire_added:
    CELL_PROC
    call fire_can_stay
    test eax, eax
    jz .out
    AT 0, 0, 0
    call fire_schedule
    jmp .done
.out:
    AT 0, 0, 0
    call fire_out
.done:
    PROC_END

; BR_NEIGHBOR: out when the floor and everything that burns are gone
fire_neighbor:
    CELL_PROC
    call fire_can_stay
    test eax, eax
    jnz .done
    AT 0, 0, 0
    call fire_out
.done:
    PROC_END

; remove the fire at (ecx, edx, r8d). Also BR_HIT: punching puts it out
fire_out:
    sub rsp, 40
    xor r9d, r9d
    call set_block
    add rsp, 40
    ret

; one update (scheduled or random tick)
fire_update:
    CELL_PROC 16
    call get_block
    cmp eax, B_FIRE
    jne .done
    AT 0, 0, 0
    call get_data
    mov r15d, eax                       ; age before this update
    cmp r15d, 15
    jae .aged
    AT 0, 0, 0
    lea r9d, [r15 + 1]
    call world_set_data
    AT 0, 0, 0
    call fire_schedule
.aged:
    AT 0, 0, 0
    call fire_around
    test eax, eax
    jnz .fuelled
    ; nothing to burn: die on a bare cell, or after a while
    AT 0, 0, 0
    call fire_floored
    test eax, eax
    jz .out
    cmp r15d, 3
    jbe .done
    jmp .out
.fuelled:
    cmp r15d, 15
    jne .spread
    AT 0, -1, 0
    call fire_fuel
    test eax, eax
    jnz .done
    mov ecx, 4
    call fire_rand
    test eax, eax
    jnz .done
.out:
    AT 0, 0, 0
    call fire_out
    jmp .done
.spread:
    cmp r15d, 2
    jbe .done
    test r15d, 1
    jnz .done
%macro TRY_BURN 4                       ; dx, dy, dz, one in
    AT %1, %2, %3
    mov r9d, %4
    call fire_try_burn
%endmacro
    TRY_BURN  1,  0,  0, 300
    TRY_BURN -1,  0,  0, 300
    TRY_BURN  0, -1,  0, 200
    TRY_BURN  0,  1,  0, 250
    TRY_BURN  0,  0, -1, 300
    TRY_BURN  0,  0,  1, 300
    ; jump to air next to fuel: x and z -1..1, y -1..4
    mov esi, -1                         ; dx
.dx:
    mov edi, -1                         ; dz
.dz:
    mov ebp, -1                         ; dy
.dy:
    mov eax, esi
    or eax, edi
    or eax, ebp
    jz .next
    lea ecx, [r12 + rsi]
    lea edx, [r13 + rbp]
    lea r8d, [r14 + rdi]
    call get_block
    test eax, eax
    jnz .next
    lea ecx, [r12 + rsi]
    lea edx, [r13 + rbp]
    lea r8d, [r14 + rdi]
    call fire_around
    test eax, eax
    jz .next
    mov ebx, eax                        ; encouragement
    mov ecx, 100
    lea eax, [rbp - 1]
    test eax, eax
    jle .limit
    imul eax, eax, 100                  ; harder to climb high
    add ecx, eax
.limit:
    call fire_rand
    cmp eax, ebx
    ja .next
    lea ecx, [r12 + rsi]
    lea edx, [r13 + rbp]
    lea r8d, [r14 + rdi]
    mov r9d, B_FIRE
    call set_block
.next:
    inc ebp
    cmp ebp, 4
    jle .dy
    inc edi
    cmp edi, 1
    jle .dz
    inc esi
    cmp esi, 1
    jle .dx
.done:
    PROC_END

; the fire tries to eat (ecx, edx, r8d), one chance in r9d per flammability:
; it turns to fire or to air; TNT is primed
fire_try_burn:
    CELL_PROC
    mov r15d, r9d
    call get_block
    mov ebx, eax
    BLK_ROW rax, rax
    movzx esi, byte [rax + BR_FIRE_BURN]
    test esi, esi
    jz .done
    mov ecx, r15d
    call fire_rand
    cmp eax, esi
    jae .done
    mov ecx, 2
    call fire_rand
    xor r9d, r9d
    test eax, eax
    jnz .set
    mov r9d, B_FIRE
.set:
    AT 0, 0, 0
    call set_block
    cmp ebx, B_TNT
    jne .done
    AT 0, 0, 0
    mov r9d, TNT_FUSE_TICKS
    call tnt_spawn
.done:
    PROC_END

; ================================================================ lighting
fire_light:
    CELL_PROC
    cmp r13d, WORLD_H
    jae .no
    call world_is_loaded                ; keeps ecx, r8d
    test eax, eax
    jz .no
    mov eax, r12d
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    addss xmm1, [fi_half]
    cvtsi2ss xmm2, r13d
    addss xmm2, [fi_half]
    mov eax, r14d
    sub eax, [world_origin_z]
    cvtsi2ss xmm3, eax
    addss xmm3, [fi_half]
    mov ecx, S_FLINT
    call sound_play
    AT 0, 0, 0
    call get_block
    test eax, eax
    jnz .no
    AT 0, 0, 0
    mov r9d, B_FIRE
    call set_block
    AT 0, 0, 0
    call get_block
    cmp eax, B_FIRE                     ; BR_ADDED may have put it out
    sete al
    movzx eax, al
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; IR_USE of flint and steel: rcx = its stack, edx = face of the aimed block.
; Lights the cell in front of the face and wears one use. eax 1 = used
flint_use:
    PROC_BEGIN
    mov rbx, rcx
    cmp dword [target_valid], 0
    je .no
    cmp edx, 5
    ja .no
    lea rax, [neighbour_offsets]
    mov edx, edx
    movsx ecx, byte [rax + rdx * 4]
    add ecx, [target_x]
    movsx r8d, byte [rax + rdx * 4 + 2]
    add r8d, [target_z]
    movsx edx, byte [rax + rdx * 4 + 1]
    add edx, [target_y]
    call fire_light
    mov rcx, rbx
    mov edx, 1
    call inv_wear
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END
