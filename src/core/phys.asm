; Blockcraft ASM - box collision against blocks, shared by the player and
; every entity. Owner: ARCH; extended by P11 PLAYER with the partial boxes of
; slab, farmland, door and ladder (shapes_box); signs stop nothing.
; A box is: position (x, y, z floats, feet centre, relative to the origin),
; half width hw, height h.
;
;   phys_solid_at(ecx x, edx y, r8d z) -> eax 1 if the cell is solid ground
;   phys_cell_box(ecx x, edx y, r8d z, r9 float out[6]) -> eax 1 if the cell
;       stops a box; out = min xyz, max xyz inside the cell (0..1)
;   phys_box_collides(rcx pos, xmm1 hw, xmm2 h) -> eax 1 if it overlaps
;   phys_move_axis(rcx pos, edx axis, xmm1 hw, xmm2 h, xmm3 delta) -> eax 1
;       if something stopped it (it is then flush against it). A box that
;       already overlaps a cell is not held by that cell, so it can get out.
%include "common.inc"

global phys_solid_at, phys_box_collides, phys_move_axis, phys_cell_box

section .rdata align=16
full_box:   dd 0.0, 0.0, 0.0, 1.0, 1.0, 1.0
f_skin:     dd 0.001
f_neg_skin: dd -0.001
f_eps:      dd 0.0005
f_max_step: dd 0.35                      ; longer moves are cut up
f_min_step: dd -0.35
f_zero:     dd 0.0

section .text

; eax = 1 if the cell (ecx, edx, r8d) is solid. Unloaded chunks are solid;
; above and below the world is open (the void can be fallen into; it does no
; harm to the player, entities are removed 64 blocks down).
phys_solid_at:
    cmp edx, WORLD_H
    jae .open                        ; below 0 too
    call slot_of_block
    test rax, rax
    jz .solid
    WINDEX eax, ecx, edx, r8d, r9d
    lea r10, [world_blocks]
    movzx eax, byte [r10 + rax]
    lea r10, [blk_flags]
    test dword [r10 + rax * 4], BF_SOLID
    jz .open
.solid:
    mov eax, 1
    ret
.open:
    xor eax, eax
    ret

phys_cell_box:
    PROC_BEGIN
    mov rbx, r9
    cmp edx, WORLD_H
    jae .none                        ; above or below the world
    call slot_of_block
    test rax, rax
    jz .full
    WINDEX eax, ecx, edx, r8d, r9d
    lea r10, [world_blocks]
    movzx esi, byte [r10 + rax]
    cmp esi, B_LADDER                ; a thin plate, though not solid ground
    je .shaped
    lea r10, [blk_flags]
    test dword [r10 + rsi * 4], BF_SOLID
    jz .none
    cmp esi, B_SIGN
    je .none
    lea r10, [blk_shape]
    cmp byte [r10 + rsi], SH_CUBE
    je .full
.shaped:
    lea r10, [world_data]
    movzx edx, byte [r10 + rax]
    mov ecx, esi
    mov r8, rbx
    call shapes_box
    jmp .yes
.full:
    movups xmm0, [full_box]
    movups [rbx], xmm0
    movsd xmm0, [full_box + 16]
    movsd [rbx + 16], xmm0
.yes:
    mov eax, 1
    jmp .done
.none:
    xor eax, eax
.done:
    PROC_END

; the box of cell (ecx, edx, r8d) relative to the origin -> 6 floats at r9;
; eax = 0 if the cell stops nothing
cell_world_box:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov rbx, r9
    call phys_cell_box
    test eax, eax
    jz .done
    mov ecx, r12d
    sub ecx, [world_origin_x]
    cvtsi2ss xmm0, ecx
    movaps xmm1, xmm0
    addss xmm0, [rbx]
    addss xmm1, [rbx + 12]
    movss [rbx], xmm0
    movss [rbx + 12], xmm1
    cvtsi2ss xmm0, r13d
    movaps xmm1, xmm0
    addss xmm0, [rbx + 4]
    addss xmm1, [rbx + 16]
    movss [rbx + 4], xmm0
    movss [rbx + 16], xmm1
    mov ecx, r14d
    sub ecx, [world_origin_z]
    cvtsi2ss xmm0, ecx
    movaps xmm1, xmm0
    addss xmm0, [rbx + 8]
    addss xmm1, [rbx + 20]
    movss [rbx + 8], xmm0
    movss [rbx + 20], xmm1
    mov eax, 1
.done:
    PROC_END

; the cells a box (6 floats at rcx) reaches -> 6 dwords at rdx: x0 y0 z0
; x1 y1 z1, absolute. leaf: rax xmm0
%macro CELL_RANGE 3                      ; float offset, int offset, origin or 0
    movss xmm0, [rcx + %1]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    %ifnidn %3, 0
    add eax, [%3]
    %endif
    mov [rdx + %2], eax
%endmacro
cell_range:
    CELL_RANGE 0, 0, world_origin_x
    CELL_RANGE 4, 4, 0
    CELL_RANGE 8, 8, world_origin_z
    CELL_RANGE 12, 12, world_origin_x
    CELL_RANGE 16, 16, 0
    CELL_RANGE 20, 20, world_origin_z
    ret

; the box of position rcx (xmm1 = hw, xmm2 = h) -> 6 floats at rdx. leaf: xmm0
entity_box:
    movss xmm0, [rcx]
    subss xmm0, xmm1
    movss [rdx], xmm0
    movss xmm0, [rcx]
    addss xmm0, xmm1
    movss [rdx + 12], xmm0
    movss xmm0, [rcx + 4]
    movss [rdx + 4], xmm0
    addss xmm0, xmm2
    movss [rdx + 16], xmm0
    movss xmm0, [rcx + 8]
    subss xmm0, xmm1
    movss [rdx + 8], xmm0
    movss xmm0, [rcx + 8]
    addss xmm0, xmm1
    movss [rdx + 20], xmm0
    ret

; fall to %2 unless the box at r15 and the cell box in LV(24) overlap on axis %1
%macro OVERLAP 2
    movss xmm0, [r15 + (%1) * 4]
    comiss xmm0, LV(24 + (%1) * 4 + 12)
    jae %2
    movss xmm0, [r15 + (%1) * 4 + 12]
    comiss xmm0, LV(24 + (%1) * 4)
    jbe %2
%endmacro

phys_box_collides:
    PROC_BEGIN 80                    ; 0 box, 24 cell box, 48 cell range
    lea rdx, LV(0)
    call entity_box
    lea r15, LV(0)
    mov rcx, r15
    lea rdx, LV(48)
    call cell_range
    mov r12d, LV(48)
.x:
    mov r13d, LV(52)
.y:
    mov r14d, LV(56)
.z:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    lea r9, LV(24)
    call cell_world_box
    test eax, eax
    jz .next
    OVERLAP 0, .next
    OVERLAP 1, .next
    OVERLAP 2, .next
    mov eax, 1
    jmp .done
.next:
    inc r14d
    cmp r14d, LV(68)
    jle .z
    inc r13d
    cmp r13d, LV(64)
    jle .y
    inc r12d
    cmp r12d, LV(60)
    jle .x
    xor eax, eax
.done:
    PROC_END

; how far the box at rcx (6 floats) may go along axis edx, wanting xmm0:
; xmm0 = the distance, eax = 1 if something cut it short
phys_sweep:
    ; 0 swept box, 24 cell box, 48 cell range, 72 distance, 76 blocked
    PROC_BEGIN 80
    mov r15, rcx
    mov ebx, edx                     ; axis
    movss LV(72), xmm0
    mov dword LV(76), 0
    movups xmm1, [r15]
    movups LV(0), xmm1
    movsd xmm1, [r15 + 16]
    movsd LV(16), xmm1
    comiss xmm0, [f_zero]
    ja .grow_max
    addss xmm0, LV(rbx * 4)
    movss LV(rbx * 4), xmm0
    jmp .grown
.grow_max:
    addss xmm0, LV(rbx * 4 + 12)
    movss LV(rbx * 4 + 12), xmm0
.grown:
    lea rcx, LV(0)
    lea rdx, LV(48)
    call cell_range
    mov r12d, LV(48)
.x:
    mov r13d, LV(52)
.y:
    mov r14d, LV(56)
.z:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    lea r9, LV(24)
    call cell_world_box
    test eax, eax
    jz .next
    test ebx, ebx                    ; the two other axes must overlap
    jz .skip_x
    OVERLAP 0, .next
.skip_x:
    cmp ebx, 1
    je .skip_y
    OVERLAP 1, .next
.skip_y:
    cmp ebx, 2
    je .skip_z
    OVERLAP 2, .next
.skip_z:
    movss xmm1, LV(72)
    comiss xmm1, [f_zero]
    jbe .down
    movss xmm0, LV(24 + rbx * 4)     ; near face of the cell
    subss xmm0, [r15 + rbx * 4 + 12]
    movss xmm2, [f_zero]
    subss xmm2, [f_eps]
    comiss xmm0, xmm2
    jb .next                         ; already past it
    subss xmm0, [f_skin]
    maxss xmm0, [f_zero]
    comiss xmm0, xmm1
    jae .next
    jmp .cut
.down:
    movss xmm0, LV(24 + rbx * 4 + 12)
    subss xmm0, [r15 + rbx * 4]
    comiss xmm0, [f_eps]
    ja .next
    addss xmm0, [f_skin]
    minss xmm0, [f_zero]
    comiss xmm0, xmm1
    jbe .next
.cut:
    movss LV(72), xmm0
    mov dword LV(76), 1
.next:
    inc r14d
    cmp r14d, LV(68)
    jle .z
    inc r13d
    cmp r13d, LV(64)
    jle .y
    inc r12d
    cmp r12d, LV(60)
    jle .x
    movss xmm0, LV(72)
    mov eax, LV(76)
    PROC_END

; move the box at rcx along axis edx (0 x, 1 y, 2 z) by xmm3 (xmm1 = hw,
; xmm2 = h). If it runs into something it stops flush against it.
; eax = 1 if it was stopped
phys_move_axis:
    PROC_BEGIN 48                    ; 0 box, 24 left, 28 hw, 32 h, 36 step
    mov rsi, rcx
    mov ebx, edx
    movss LV(24), xmm3
    movss LV(28), xmm1
    movss LV(32), xmm2
.step:
    movss xmm0, LV(24)
    ucomiss xmm0, [f_zero]
    je .free
    minss xmm0, [f_max_step]
    maxss xmm0, [f_min_step]
    movss LV(36), xmm0
    mov rcx, rsi
    lea rdx, LV(0)
    movss xmm1, LV(28)
    movss xmm2, LV(32)
    call entity_box
    lea rcx, LV(0)
    mov edx, ebx
    movss xmm0, LV(36)
    call phys_sweep
    addss xmm0, [rsi + rbx * 4]
    movss [rsi + rbx * 4], xmm0
    test eax, eax
    jnz .stopped
    movss xmm0, LV(24)
    subss xmm0, LV(36)
    movss LV(24), xmm0
    jmp .step
.stopped:
    mov eax, 1
    jmp .ret
.free:
    xor eax, eax
.ret:
    PROC_END
