; Blockcraft ASM - flowing water and lava, springs, hardening, currents and
; the bucket helpers. Owner: P12 FLUIDS.
;
; Block data of ids 8..11 (the renderer reads the same): 0 source, 1..7
; flowing (higher = lower surface; lava goes 2, 4, 6), 8 + level = falling.
; A "flowing" id (8, 10) is one with an update pending or just changed; once
; an update changes nothing it becomes the "still" id (9, 11), which costs
; nothing until a neighbour changes. So a sea never ticks by itself.
;
; Updates wait in two queues of this module (water 5 ticks, lava 30), one
; entry per cell, with a fixed budget per tick; they do not use the shared
; scheduler. BR_STICK is installed too, so sched_add on a fluid also works
; (generation does that for its springs: a flowing id with data 0 is a
; source). Freshly populated or loaded chunks are searched once for flowing
; blocks, so flows resume after a save.
;
; Called by others:
;   fluids_flow_at(ecx x, edx y, r8d z) -> xmm0, xmm1, xmm2: direction the
;       water in that cell pushes (unit, or 0); falling water pushes down.
;       Entities are pushed here (not arrows or paintings); only the player
;       is left to P11.
;   fluids_is_source(ecx x, edx y, r8d z) -> eax: the bucket item the cell
;       would fill (I_WATER_BUCKET / I_LAVA_BUCKET), 0 if it is no source
;   fluids_pickup(ecx x, edx y, r8d z) -> eax: the same, and removes it
;   fluids_place(ecx x, edx y, r8d z, r9d bucket item) -> eax 1 if a source
;       was poured (not into a liquid or a block that does not give way)
%include "common.inc"

global fluids_flow_at, fluids_is_source, fluids_pickup, fluids_place
global fluids_pending, fluids_rand_state

%define WATER_DELAY     5
%define LAVA_DELAY      30
%define WATER_BUDGET    256              ; cell updates per tick
%define LAVA_BUDGET     64
%define CHANGE_BUDGET   192              ; block changes per tick and fluid
%define FL_QCAP         32768            ; queued cells per fluid (power of 2)
%define FL_BLOCKED      0x100            ; "id" of a cell that is not loaded
%define FL_SCANNED      0x10000          ; private CS_FLAGS bit (RAM only)
%define SCAN_BUDGET     2                ; new chunks searched per tick
%define FL_SEARCH       4                ; how far a flow looks for a drop

%define FQ_X            0
%define FQ_Y            4
%define FQ_Z            8
%define FQ_DUE          12
%define FQ_SIZE         16

; ecx, r8d = x, z of side %1 (0 -x, 1 +x, 2 -z, 3 +z) of (r12d, r14d)
%macro FL_SIDE 1                         ; 64-bit index register, not rax
    lea rax, [fl_dx]
    mov ecx, r12d
    add ecx, [rax + %1 * 4]
    lea rax, [fl_dz]
    mov r8d, r14d
    add r8d, [rax + %1 * 4]
%endmacro

; ecx, edx, r8d = the cell (r12d, r13d + %1, r14d)
%macro FL_HERE 0-1 0
    mov ecx, r12d
    lea edx, [r13 + (%1)]
    mov r8d, r14d
%endmacro

; keep the position argument in r12d, r13d, r14d
%macro FL_KEEP_POS 0
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
%endmacro

; the window cell bit of (r12d, r13d, r14d): eax = dword index, ecx = bit
%macro FL_BIT 0
    WINDEX ecx, r12d, r13d, r14d, eax
    mov eax, ecx
    shr eax, 5
    and ecx, 31
%endmacro

section .rdata align=16
fl_v_water:     times 16 db B_WATER_FLOW
fl_v_lava:      times 16 db B_LAVA_FLOW
fl_dx:          dd -1, 1, 0, 0
fl_dz:          dd 0, 0, -1, 1
fl_delay:       dd WATER_DELAY, LAVA_DELAY
fl_budget:      dd WATER_BUDGET, LAVA_BUDGET
fl_f_half:      dd 0.5
fl_f_push:      dd 0.014                 ; blocks per tick added by a current
fl_f_feet:      dd 0.1
fl_f_down:      dd -1.0

section .data
fluids_rand_state: dd 0x2F6B1D35            ; lava fire's own random stream

section .bss
alignb 16
fl_ring:        resb 2 * FL_QCAP * FQ_SIZE
fl_bits:        resd WCELLS / 32         ; set = the cell is in a queue
fl_head:        resd 2
fl_count:       resd 2
fluids_pending: resd 1
fl_changes:     resd 1
fl_seed:        resd 1
alignb 8
fl_time:        resq 1

section .text

; ================================================================ cells
; eax = id, edx = data of the cell (ecx, edx, r8d); eax = FL_BLOCKED when it
; is not in the loaded world. Keeps ecx and r8d. leaf: rax rdx r9 r10 r11
fl_cell:
    cmp edx, WORLD_H
    jae .blocked
    call slot_of_block
    test rax, rax
    jz .blocked
    WINDEX eax, ecx, edx, r8d, r9d
    lea r10, [world_data]
    movzx edx, byte [r10 + rax]
    lea r10, [world_blocks]
    movzx eax, byte [r10 + rax]
    ret
.blocked:
    mov eax, FL_BLOCKED
    xor edx, edx
    ret

; r9d = fluid of block id eax: 0 water, 1 lava, -1 neither (springs count)
fl_kind:
    xor r9d, r9d
    cmp eax, B_WATER_FLOW
    je .done
    cmp eax, B_WATER
    je .done
    cmp eax, B_WATER_SPRING
    je .done
    mov r9d, 1
    cmp eax, B_LAVA_FLOW
    je .done
    cmp eax, B_LAVA
    je .done
    cmp eax, B_LAVA_SPRING
    je .done
    mov r9d, -1
.done:
    ret

; eax = level (0..15) of fluid r9d in a cell with id eax, data edx; -1 if the
; cell does not hold that fluid
fl_decay:
    test r9d, r9d
    jnz .lava
    cmp eax, B_WATER_FLOW
    je .data
    cmp eax, B_WATER
    je .data
    cmp eax, B_WATER_SPRING
    je .zero
    jmp .none
.lava:
    cmp eax, B_LAVA_FLOW
    je .data
    cmp eax, B_LAVA
    je .data
    cmp eax, B_LAVA_SPRING
    je .zero
.none:
    mov eax, -1
    ret
.data:
    mov eax, edx
    and eax, 15
    ret
.zero:
    xor eax, eax
    ret

; CF = 1 if a fluid may flow into a cell with id eax (air, fire, the plants
; it washes away). keeps eax; clobbers r10
fl_enterable:
    test eax, eax
    jz .yes
    cmp eax, B_FIRE
    je .yes
    cmp eax, FL_BLOCKED
    je .no
    lea r10, [blk_flags]
    test dword [r10 + rax * 4], BF_NODROP_WATER
    jnz .yes
.no:
    clc
    ret
.yes:
    stc
    ret

; CF = 1 if id eax is a wall to a fluid: neither enterable nor liquid (stone,
; doors, signs, ladders, ...). keeps eax; clobbers r10
fl_blocks_flow:
    call fl_enterable
    jc .no
    cmp eax, FL_BLOCKED
    je .yes
    lea r10, [blk_flags]
    test dword [r10 + rax * 4], BF_LIQUID
    jnz .no
.yes:
    stc
    ret
.no:
    clc
    ret

; set_block that counts against the tick's budget (same arguments)
fl_set:
    inc dword [fl_changes]
    jmp set_block

; the water-meets-lava hiss at block (ecx, edx, r8d)
fl_fizz:
    sub rsp, 40
    sub ecx, [world_origin_x]
    cvtsi2ss xmm1, ecx
    addss xmm1, [fl_f_half]
    cvtsi2ss xmm2, edx
    addss xmm2, [fl_f_half]
    sub r8d, [world_origin_z]
    cvtsi2ss xmm3, r8d
    addss xmm3, [fl_f_half]
    mov ecx, S_FIZZ
    call sound_play
    add rsp, 40
    ret

; ================================================================ queues
; forget everything queued when another world is running (the clock is not
; where the last call left it). leaf
fl_sync:
    mov eax, [world_seed]
    mov rdx, [world_time]
    cmp eax, [fl_seed]
    jne .reset
    mov rax, rdx
    sub rax, [fl_time]
    cmp rax, 1
    ja .reset
    mov [fl_time], rdx
    ret
.reset:
    mov [fl_time], rdx
    mov eax, [world_seed]
    mov [fl_seed], eax
    xor r11d, r11d                   ; fluid
.fluid:
    lea rax, [fl_head]
    mov r8d, [rax + r11 * 4]
    lea rax, [fl_count]
    mov r9d, [rax + r11 * 4]
.entry:
    test r9d, r9d
    jz .next_fluid
    imul eax, r11d, FL_QCAP
    add eax, r8d
    shl eax, 4
    lea r10, [fl_ring]
    add r10, rax
    mov ecx, [r10 + FQ_X]
    mov edx, [r10 + FQ_Y]
    mov eax, [r10 + FQ_Z]
    WINDEX ecx, ecx, edx, eax, r10d
    mov eax, ecx
    shr eax, 5
    and ecx, 31
    lea r10, [fl_bits]
    mov edx, [r10 + rax * 4]
    btr edx, ecx
    mov [r10 + rax * 4], edx
    inc r8d
    and r8d, FL_QCAP - 1
    dec r9d
    jmp .entry
.next_fluid:
    inc r11d
    cmp r11d, 2
    jb .fluid
    xor eax, eax
    mov [fl_count], rax
    mov [fl_head], rax
    mov [fluids_pending], eax
    ret

; RESET: empty queues, in step with the world that is being set up
fluids_reset:
    push rdi
    lea rdi, [fl_bits]
    xor eax, eax
    mov ecx, WCELLS / 32
    rep stosd
    mov [fl_count], rax
    mov [fl_head], rax
    mov [fluids_pending], eax
    mov [fl_changes], eax
    mov [fl_time], rax               ; the clock of a new world
    mov eax, [world_seed]
    mov [fl_seed], eax
    pop rdi
    ret
RESET fluids_reset

; queue an update of cell (ecx, edx, r8d) in the queue of fluid r9d, one
; delay from now; nothing if the cell is queued already
fl_enqueue:
    push r12
    push r13
    push r14
    push r15
    cmp edx, WORLD_H
    jae .done
    FL_KEEP_POS
    mov r15d, r9d
    call fl_sync
    lea rax, [fl_count]
    cmp dword [rax + r15 * 4], FL_QCAP
    jae .done                        ; full: a random tick will retry
    FL_BIT
    lea rdx, [fl_bits]
    mov r8d, [rdx + rax * 4]
    bts r8d, ecx
    jc .done
    mov [rdx + rax * 4], r8d
    lea rax, [fl_head]
    mov ecx, [rax + r15 * 4]
    lea rax, [fl_count]
    add ecx, [rax + r15 * 4]
    inc dword [rax + r15 * 4]
    and ecx, FL_QCAP - 1
    imul eax, r15d, FL_QCAP
    add eax, ecx
    shl eax, 4
    lea rdx, [fl_ring]
    add rdx, rax
    mov [rdx + FQ_X], r12d
    mov [rdx + FQ_Y], r13d
    mov [rdx + FQ_Z], r14d
    lea rax, [fl_delay]
    mov eax, [rax + r15 * 4]
    add eax, [world_time]
    mov [rdx + FQ_DUE], eax
    inc dword [fluids_pending]
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; run the due updates of fluid ecx, up to its budgets
fl_drain:
    PROC_BEGIN
    mov r15d, ecx
    lea rax, [fl_budget]
    mov ebx, [rax + r15 * 4]
    mov dword [fl_changes], 0
.next:
    test ebx, ebx
    jz .done
    cmp dword [fl_changes], CHANGE_BUDGET
    jae .done
    lea rax, [fl_count]
    cmp dword [rax + r15 * 4], 0
    je .done
    lea rax, [fl_head]
    mov ecx, [rax + r15 * 4]
    imul eax, r15d, FL_QCAP
    add eax, ecx
    shl eax, 4
    lea rsi, [fl_ring]
    add rsi, rax
    mov eax, [rsi + FQ_DUE]
    sub eax, [world_time]
    jle .due
    lea rdx, [fl_delay]
    cmp eax, [rdx + r15 * 4]
    jle .done                        ; not yet (further off = an old clock)
.due:
    inc ecx
    and ecx, FL_QCAP - 1
    lea rax, [fl_head]
    mov [rax + r15 * 4], ecx
    lea rax, [fl_count]
    dec dword [rax + r15 * 4]
    dec dword [fluids_pending]
    mov r12d, [rsi + FQ_X]
    mov r13d, [rsi + FQ_Y]
    mov r14d, [rsi + FQ_Z]
    FL_BIT
    lea rdx, [fl_bits]
    mov r8d, [rdx + rax * 4]
    btr r8d, ecx
    mov [rdx + rax * 4], r8d
    FL_HERE
    mov r9d, r15d
    call fl_run
    dec ebx
    jmp .next
.done:
    PROC_END

; the update of cell (ecx, edx, r8d), taken from the queue of fluid r9d
fl_run:
    PROC_BEGIN
    FL_KEEP_POS
    mov r15d, r9d
    call fl_cell
    call fl_kind
    test r9d, r9d
    js .done                         ; gone or not loaded
    mov ebx, eax
    cmp r9d, r15d
    je .mine
    FL_HERE                          ; it is the other fluid now
    call fl_enqueue
    jmp .done
.mine:
    FL_HERE
    cmp ebx, B_WATER_SPRING
    je .spring
    cmp ebx, B_LAVA_SPRING
    je .spring
    call fl_flow
    jmp .done
.spring:
    call fl_emit
.done:
    PROC_END

; ================================================================ flowing
; bring fluid cell (ecx, edx, r8d) of fluid r9d up to date: lava hardens next
; to water; a flowing cell takes its level from its neighbours (and vanishes
; when nothing feeds it); then it pours down, or else spreads sideways
fl_flow:
    PROC_BEGIN 32                    ; 0 lowest level around
    FL_KEEP_POS
    mov r15d, r9d
    test r15d, r15d
    jz .read
    call fl_harden
    test eax, eax
    jnz .done
.read:
    FL_HERE
    call fl_cell
    mov esi, eax                     ; id
    mov ebx, edx
    and ebx, 15                      ; level
    lea edi, [r15 + 1]               ; one step: water 1, lava 2
    test ebx, ebx
    jz .stable                       ; a source keeps its level
    mov dword LV(0), 99
    xor ebp, ebp
.near:
    FL_SIDE rbp
    mov edx, r13d
    call fl_cell
    cmp eax, FL_BLOCKED
    je .spread                       ; a neighbour is not loaded: keep the
                                     ; level, and stay a flowing id so that a
    mov r9d, r15d                    ; random tick looks again later
    call fl_decay
    test eax, eax
    js .near_next
    cmp eax, 8
    jb .level
    xor eax, eax                     ; falling counts as full
.level:
    cmp eax, LV(0)
    jge .near_next
    mov LV(0), eax
.near_next:
    inc ebp
    cmp ebp, 4
    jb .near
    mov ebp, -1                      ; new level, -1 = dry
    mov eax, LV(0)
    add eax, edi
    cmp eax, 8
    jge .above
    mov ebp, eax
.above:
    FL_HERE 1
    call fl_cell
    mov r9d, r15d
    call fl_decay
    test eax, eax
    js .compare
    mov ebp, eax                     ; fed from above: falling
    cmp eax, 8
    jae .compare
    lea ebp, [rax + 8]
.compare:
    cmp ebp, ebx
    je .stable
    test ebp, ebp
    jns .relevel
    FL_HERE
    xor r9d, r9d
    call fl_set
    jmp .done
.relevel:
    mov ebx, ebp
    inc dword [fl_changes]
    FL_HERE
    mov r9d, ebx
    call world_set_data
    FL_HERE
    mov r9d, esi
    call world_notify
    FL_HERE
    mov r9d, r15d
    call fl_enqueue                  ; look again, then settle
    jmp .spread
.stable:
    cmp esi, B_WATER_FLOW
    je .settle
    cmp esi, B_LAVA_FLOW
    jne .spread
.settle:
    FL_HERE
    mov r9d, ebx
    shl r9d, 8
    lea eax, [rsi + 1]               ; the still id
    or r9d, eax
    call world_set_raw               ; same light, no callbacks
.spread:
    FL_HERE -1
    call fl_cell
    test r15d, r15d
    jz .below
    cmp eax, B_WATER_FLOW
    je .quench
    cmp eax, B_WATER
    jne .below
.quench:                             ; lava pouring onto water makes cobble
    FL_HERE -1
    mov r9d, B_COBBLE
    call fl_set
    FL_HERE -1
    call fl_fizz
    jmp .done
.below:
    call fl_enterable
    jnc .no_fall
    mov eax, ebx
    cmp eax, 8
    jae .fall
    add eax, 8
.fall:
    shl eax, 8
    lea r9d, [r15 + r15 + B_WATER_FLOW]
    or r9d, eax
    FL_HERE -1
    call fl_set
    jmp .done
.no_fall:
    test ebx, ebx
    jz .sideways                     ; a source always spreads
    call fl_blocks_flow              ; eax: still the id below
    jnc .done                        ; over its own kind: no spreading
.sideways:
    mov eax, edi                     ; falling fluid starts again at one step
    cmp ebx, 8
    jae .next_level
    add eax, ebx
.next_level:
    cmp eax, 8
    jge .done
    mov esi, eax                     ; level of the new cells
    call fl_directions
    mov ebx, eax
    xor ebp, ebp
.flow:
    bt ebx, ebp
    jnc .flow_next
    FL_SIDE rbp
    mov edx, r13d
    call fl_cell
    call fl_enterable
    jnc .flow_next
    FL_SIDE rbp
    mov edx, r13d
    mov r9d, esi
    shl r9d, 8
    lea eax, [r15 + r15 + B_WATER_FLOW]
    or r9d, eax
    call fl_set
.flow_next:
    inc ebp
    cmp ebp, 4
    jb .flow
.done:
    PROC_END

; which sides of (r12d, r13d, r14d) fluid r15d flows to: the ones with the
; shortest way to a drop (all open ones if none is within FL_SEARCH).
; eax = bit per side
fl_directions:
    PROC_BEGIN 16                    ; cost of each side
    xor ebp, ebp
.side:
    mov dword LV(rbp * 4), 1000
    FL_SIDE rbp
    mov edx, r13d
    mov esi, ecx
    mov edi, r8d
    call fl_cell
    call fl_blocks_flow
    jc .next
    mov r9d, r15d
    call fl_decay
    test eax, eax
    jz .next                         ; a source of the same fluid
    mov ecx, esi
    lea edx, [r13 - 1]
    mov r8d, edi
    call fl_cell
    call fl_blocks_flow
    jc .search
    mov dword LV(rbp * 4), 0
    jmp .next
.search:
    mov ecx, esi
    mov edx, r13d
    mov r8d, edi
    mov r9d, ebp
    shl r9d, 8
    or r9d, 1                        ; depth 1
    call fl_search
    mov LV(rbp * 4), eax
.next:
    inc ebp
    cmp ebp, 4
    jb .side
    mov eax, LV(0)
    cmp eax, LV(4)
    cmovg eax, LV(4)
    cmp eax, LV(8)
    cmovg eax, LV(8)
    cmp eax, LV(12)
    cmovg eax, LV(12)
    xor edx, edx
    xor ecx, ecx
.pick:
    cmp LV(rcx * 4), eax
    jne .not_best
    bts edx, ecx
.not_best:
    inc ecx
    cmp ecx, 4
    jb .pick
    mov eax, edx
    PROC_END

; eax = steps from cell (ecx, edx, r8d) to a drop (1000 = none within reach);
; r9d = depth | side it was entered by << 8; r15d = fluid
fl_search:
    PROC_BEGIN
    FL_KEEP_POS
    movzx ebx, r9b                   ; depth
    mov esi, r9d
    shr esi, 8
    xor esi, 1                       ; the side leading back
    mov edi, 1000
    xor ebp, ebp
.side:
    cmp ebp, esi
    je .next
    FL_SIDE rbp
    mov edx, r13d
    call fl_cell
    call fl_blocks_flow
    jc .next
    mov r9d, r15d
    call fl_decay
    test eax, eax
    jz .next
    FL_SIDE rbp
    lea edx, [r13 - 1]
    call fl_cell
    call fl_blocks_flow
    jc .deeper
    mov eax, ebx
    jmp .done
.deeper:
    cmp ebx, FL_SEARCH
    jge .next
    FL_SIDE rbp
    mov edx, r13d
    mov r9d, ebp
    shl r9d, 8
    lea eax, [rbx + 1]
    or r9d, eax
    call fl_search
    cmp eax, edi
    cmovl edi, eax
.next:
    inc ebp
    cmp ebp, 4
    jb .side
    mov eax, edi
.done:
    PROC_END

; a spring block (ecx, edx, r8d) of fluid r9d fills the air around its sides
; and under it
fl_emit:
    PROC_BEGIN
    FL_KEEP_POS
    mov r15d, r9d
    xor ebp, ebp
.side:
    FL_SIDE rbp
    mov edx, r13d
    call fl_cell
    call fl_enterable
    jnc .next
    FL_SIDE rbp
    mov edx, r13d
    lea r9d, [r15 + 1]
    shl r9d, 8
    lea eax, [r15 + r15 + B_WATER_FLOW]
    or r9d, eax
    call fl_set
.next:
    inc ebp
    cmp ebp, 4
    jb .side
    FL_HERE -1
    call fl_cell
    call fl_enterable
    jnc .done
    FL_HERE -1
    lea r9d, [r15 + r15 + B_WATER_FLOW + (8 << 8)]
    call fl_set
.done:
    PROC_END

; lava at (ecx, edx, r8d) with water above or beside it turns to stone: a
; source to obsidian, flowing lava to cobblestone. eax = 1 if it did
fl_harden:
    PROC_BEGIN
    FL_KEEP_POS
    call fl_cell
    cmp eax, B_LAVA_FLOW
    je .lava
    cmp eax, B_LAVA
    jne .no
.lava:
    mov ebx, edx
    FL_HERE 1
    call fl_cell
    cmp eax, B_WATER_FLOW
    je .hit
    cmp eax, B_WATER
    je .hit
    xor ebp, ebp
.side:
    FL_SIDE rbp
    mov edx, r13d
    call fl_cell
    cmp eax, B_WATER_FLOW
    je .hit
    cmp eax, B_WATER
    je .hit
    inc ebp
    cmp ebp, 4
    jb .side
.no:
    xor eax, eax
    jmp .done
.hit:
    mov r9d, B_COBBLE
    mov eax, B_OBSIDIAN
    test ebx, 15
    cmovz r9d, eax
    FL_HERE
    call fl_set
    FL_HERE
    call fl_fizz
    mov eax, 1
.done:
    PROC_END

; CF = 1 if the still source (r12d, r13d, r14d) of fluid r15d has anywhere to
; go (so that a neighbour changing deep in a sea wakes nothing)
fl_can_act:
    FL_HERE -1
    call fl_cell
    call fl_enterable
    jc .done
    test r15d, r15d
    jz .sides
    cmp eax, B_WATER_FLOW
    je .yes
    cmp eax, B_WATER
    je .yes
.sides:
%assign fl_i 0
%rep 4
    mov ecx, r12d
    add ecx, [fl_dx + fl_i * 4]
    mov r8d, r14d
    add r8d, [fl_dz + fl_i * 4]
    mov edx, r13d
    call fl_cell
    call fl_enterable
    jc .done
%assign fl_i fl_i + 1
%endrep
    clc
    ret
.yes:
    stc
.done:
    ret

; ================================================================ lava fire
; eax = 0, 1 or 2. A stream of its own: how much lava is loaded must not
; change what everything else draws from the shared generator. leaf
fl_rand3:
    imul eax, [fluids_rand_state], 1664525
    add eax, 1013904223
    mov [fluids_rand_state], eax
    shr eax, 16
    lea eax, [rax + rax * 2]
    shr eax, 16
    ret

; random tick of lava (ecx, edx, r8d): try to light air next to something
; that burns, up to two steps above
fl_ignite:
    PROC_BEGIN
    FL_KEEP_POS
    call fl_rand3
    mov ebx, eax                     ; steps
.step:
    test ebx, ebx
    jz .done
    dec ebx
    call fl_rand3
    lea r12d, [r12 + rax - 1]
    inc r13d
    call fl_rand3
    lea r14d, [r14 + rax - 1]
    FL_HERE
    call fl_cell
    test eax, eax
    jz .air
    cmp eax, FL_BLOCKED
    je .done
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_SOLID
    jnz .done
    jmp .step
.air:
    xor ebp, ebp
.face:
    lea rax, [neighbour_offsets]
    movsx ecx, byte [rax + rbp * 4]
    add ecx, r12d
    movsx edx, byte [rax + rbp * 4 + 1]
    add edx, r13d
    movsx r8d, byte [rax + rbp * 4 + 2]
    add r8d, r14d
    call fl_cell
    cmp eax, FL_BLOCKED
    je .face_next
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_FLAMMABLE
    jnz .burn
.face_next:
    inc ebp
    cmp ebp, 6
    jb .face
    jmp .step
.burn:
    FL_HERE
    mov r9d, B_FIRE
    call set_block
.done:
    PROC_END

; ================================================================ callbacks
; BR_ADDED / BR_NEIGHBOR of every fluid and spring: harden lava, or queue the
; cell (a still fluid becomes flowing first, if it may have to move)
fl_wake:
    PROC_BEGIN
    FL_KEEP_POS
    call fl_cell
    call fl_kind
    test r9d, r9d
    js .done
    mov r15d, r9d
    mov esi, eax                     ; id
    mov ebx, edx                     ; data
    test r15d, r15d
    jz .kept
    FL_HERE
    call fl_harden
    test eax, eax
    jnz .done
.kept:
    cmp esi, B_WATER
    je .still
    cmp esi, B_LAVA
    jne .queue
.still:
    test ebx, 15
    jnz .unsettle
    call fl_can_act
    jnc .done
.unsettle:
    FL_HERE
    mov r9d, ebx
    and r9d, 15
    shl r9d, 8
    lea eax, [rsi - 1]               ; the flowing id
    or r9d, eax
    call world_set_raw
.queue:
    FL_HERE
    mov r9d, r15d
    call fl_enqueue
.done:
    PROC_END

; BR_STICK: somebody used sched_add on a fluid
fl_cb_stick:
    PROC_BEGIN
    FL_KEEP_POS
    call fl_cell
    call fl_kind
    test r9d, r9d
    js .done
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call fl_run
.done:
    PROC_END

; BR_RTICK of flowing water: a flow whose update was lost goes on
fl_cb_resume:
    xor r9d, r9d
    jmp fl_enqueue

; BR_RTICK of lava
fl_cb_lava_rtick:
    PROC_BEGIN
    FL_KEEP_POS
    call fl_cell
    cmp eax, B_LAVA_FLOW
    jne .burn
    FL_HERE
    mov r9d, 1
    call fl_enqueue
.burn:
    FL_HERE
    call fl_ignite
    PROC_END

; BR_RTICK of a spring
fl_cb_spring_rtick:
    PROC_BEGIN
    FL_KEEP_POS
    call fl_cell
    call fl_kind
    test r9d, r9d
    js .done
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call fl_emit
.done:
    PROC_END

%macro FL_CALLBACK 3                     ; id, field, procedure
    mov ecx, %1
    mov edx, %2
    lea r8, [%3]
    call blk_set_cb
%endmacro

%macro FL_RTICK 1                        ; give id %1 random ticks
    mov eax, %1
    BLK_ROW rax, rax
    or dword [rax + BR_FLAGS], BF_RTICK
%endmacro

INIT fluids_init
fluids_init:
    PROC_BEGIN
    mov ebx, B_WATER_FLOW
.fluid:
    FL_CALLBACK ebx, BR_ADDED, fl_wake
    FL_CALLBACK ebx, BR_NEIGHBOR, fl_wake
    FL_CALLBACK ebx, BR_STICK, fl_cb_stick
    inc ebx
    cmp ebx, B_LAVA
    jbe .fluid
    mov ebx, B_WATER_SPRING
.spring:
    FL_CALLBACK ebx, BR_ADDED, fl_wake
    FL_CALLBACK ebx, BR_NEIGHBOR, fl_wake
    FL_CALLBACK ebx, BR_STICK, fl_cb_stick
    FL_CALLBACK ebx, BR_RTICK, fl_cb_spring_rtick
    inc ebx
    cmp ebx, B_LAVA_SPRING
    jbe .spring
    FL_CALLBACK B_WATER_FLOW, BR_RTICK, fl_cb_resume
    FL_CALLBACK B_LAVA_FLOW, BR_RTICK, fl_cb_lava_rtick
    FL_CALLBACK B_LAVA, BR_RTICK, fl_cb_lava_rtick
    FL_RTICK B_WATER_FLOW
    FL_RTICK B_LAVA_FLOW
    FL_RTICK B_LAVA
    PROC_END

; ================================================================ new chunks
; queue every flowing block of chunk (ecx, edx), if it is loaded
fl_scan_chunk:
    PROC_BEGIN
    mov r12d, ecx
    shl r12d, CHUNK_BITS             ; x0
    mov r14d, edx
    shl r14d, CHUNK_BITS             ; z0
    mov ecx, r12d
    mov r8d, r14d
    call slot_of_block
    test rax, rax
    jz .done
    xor r13d, r13d                   ; y
.layer:
    xor esi, esi                     ; z - z0
.row:
    lea eax, [r14 + rsi]
    WINDEX ecx, r12d, r13d, eax, edx
    lea rdx, [world_blocks]
    movdqu xmm0, [rdx + rcx]
    movdqa xmm1, xmm0
    pcmpeqb xmm0, [fl_v_water]
    pcmpeqb xmm1, [fl_v_lava]
    por xmm0, xmm1
    pmovmskb edi, xmm0
.found:
    test edi, edi
    jz .row_next
    bsf ebx, edi
    btr edi, ebx
    lea ecx, [r12 + rbx]
    mov edx, r13d
    lea r8d, [r14 + rsi]
    call fl_cell
    call fl_kind
    lea ecx, [r12 + rbx]
    mov edx, r13d
    lea r8d, [r14 + rsi]
    call fl_enqueue
    jmp .found
.row_next:
    inc esi
    cmp esi, CHUNK
    jb .row
    inc r13d
    cmp r13d, WORLD_H
    jb .layer
.done:
    PROC_END

; search the chunks that were populated (or loaded) since the last tick,
; with the neighbours their population wrote into. The mark lives in the
; slot's flags, which loading a chunk resets
fl_scan:
    PROC_BEGIN
    lea rbx, [chunk_slots]
    xor esi, esi
    mov edi, SCAN_BUDGET
.slot:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .next
    mov eax, [rbx + CS_FLAGS]
    and eax, CSF_POPULATED | FL_SCANNED
    cmp eax, CSF_POPULATED
    jne .next
    or dword [rbx + CS_FLAGS], FL_SCANNED
    xor ebp, ebp
.quad:
    mov ecx, ebp
    and ecx, 1
    add ecx, [rbx + CS_CX]
    mov edx, ebp
    shr edx, 1
    add edx, [rbx + CS_CZ]
    call fl_scan_chunk
    inc ebp
    cmp ebp, 4
    jb .quad
    dec edi
    jz .done
.next:
    add rbx, CSLOT_SIZE
    inc esi
    cmp esi, WCHUNKS * WCHUNKS
    jb .slot
.done:
    PROC_END

; ================================================================ currents
; push every entity standing in flowing water (arrows and paintings excepted)
fl_push_entities:
    PROC_BEGIN
    lea rbx, [entities]
    mov esi, ENT_MAX
.entity:
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .next
    cmp dword [rbx + E_TYPE], ET_ARROW
    je .next
    cmp dword [rbx + E_TYPE], ET_PAINTING
    je .next
    movss xmm0, [rbx + E_X]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, [rbx + E_Y]
    addss xmm0, [fl_f_feet]
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    movss xmm0, [rbx + E_Z]
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call fluids_flow_at
    mulss xmm0, [fl_f_push]
    addss xmm0, [rbx + E_VX]
    movss [rbx + E_VX], xmm0
    mulss xmm1, [fl_f_push]
    addss xmm1, [rbx + E_VY]
    movss [rbx + E_VY], xmm1
    mulss xmm2, [fl_f_push]
    addss xmm2, [rbx + E_VZ]
    movss [rbx + E_VZ], xmm2
.next:
    add rbx, ENT_SIZE
    dec esi
    jnz .entity
    PROC_END

; direction (xmm0, xmm1, xmm2) the water of cell (ecx, edx, r8d) pushes:
; towards the lower neighbours and drops; (0, -1, 0) in falling water
fluids_flow_at:
    PROC_BEGIN 16                    ; 0 sum x, 4 sum z
    FL_KEEP_POS
    call fl_cell
    cmp eax, B_WATER_FLOW
    je .water
    cmp eax, B_WATER
    jne .none
.water:
    mov ebx, edx
    and ebx, 15
    cmp ebx, 8
    jae .falling
    mov qword LV(0), 0
    xor ebp, ebp
.side:
    FL_SIDE rbp
    mov edx, r13d
    call fl_cell
    mov esi, eax                     ; neighbour id
    xor r9d, r9d
    call fl_decay
    mov edi, ebx                     ; level to compare with
    test eax, eax
    jns .have
    mov eax, esi
    call fl_blocks_flow
    jc .next
    FL_SIDE rbp
    lea edx, [r13 - 1]
    call fl_cell
    xor r9d, r9d
    call fl_decay
    test eax, eax
    js .next
    lea edi, [rbx - 8]               ; water one down pulls hardest
.have:
    cmp eax, 8
    jb .level
    xor eax, eax
.level:
    sub eax, edi                     ; how much lower the water is there
    lea rdx, [fl_dx]
    mov ecx, [rdx + rbp * 4]
    imul ecx, eax
    add LV(0), ecx
    lea rdx, [fl_dz]
    mov ecx, [rdx + rbp * 4]
    imul ecx, eax
    add LV(4), ecx
.next:
    inc ebp
    cmp ebp, 4
    jb .side
    cvtsi2ss xmm0, dword LV(0)
    cvtsi2ss xmm2, dword LV(4)
    xorps xmm1, xmm1
    movaps xmm3, xmm0
    mulss xmm3, xmm3
    movaps xmm4, xmm2
    mulss xmm4, xmm4
    addss xmm3, xmm4
    comiss xmm3, xmm1
    jbe .done                        ; no current
    sqrtss xmm3, xmm3
    divss xmm0, xmm3
    divss xmm2, xmm3
    jmp .done
.falling:
    xorps xmm0, xmm0
    movss xmm1, [fl_f_down]
    xorps xmm2, xmm2
    jmp .done
.none:
    xorps xmm0, xmm0
    xorps xmm1, xmm1
    xorps xmm2, xmm2
.done:
    PROC_END

; ================================================================ buckets
fluids_is_source:
    sub rsp, 40
    call fl_cell
    test edx, 15
    jnz .no
    mov ecx, I_WATER_BUCKET
    cmp eax, B_WATER_FLOW
    je .yes
    cmp eax, B_WATER
    je .yes
    mov ecx, I_LAVA_BUCKET
    cmp eax, B_LAVA_FLOW
    je .yes
    cmp eax, B_LAVA
    je .yes
.no:
    xor ecx, ecx
.yes:
    mov eax, ecx
    add rsp, 40
    ret

fluids_pickup:
    PROC_BEGIN
    FL_KEEP_POS
    call fluids_is_source
    test eax, eax
    jz .done
    mov ebx, eax
    FL_HERE
    xor r9d, r9d
    call set_block
    mov eax, ebx
.done:
    PROC_END

fluids_place:
    PROC_BEGIN
    FL_KEEP_POS
    mov ebx, B_WATER_FLOW
    cmp r9d, I_WATER_BUCKET
    je .cell
    mov ebx, B_LAVA_FLOW
    cmp r9d, I_LAVA_BUCKET
    jne .no
.cell:
    call fl_cell
    cmp eax, FL_BLOCKED
    je .no
    lea rcx, [blk_flags]
    mov eax, [rcx + rax * 4]
    test eax, BF_LIQUID
    jnz .no
    test eax, BF_REPLACEABLE | BF_NODROP_WATER
    jz .no
    FL_HERE
    mov r9d, ebx
    call set_block
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; ================================================================ tick
TICK fluids_tick
fluids_tick:
    PROC_BEGIN
    call fl_sync
    call fl_scan
    xor ecx, ecx
    call fl_drain
    mov ecx, 1
    call fl_drain
    call fl_push_entities
    PROC_END
