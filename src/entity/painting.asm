; Blockcraft ASM - paintings (ET_PAINTING): hanging, sizes, dropping.
; Owner: P16 ENTITIES. Record layout: entdata.inc (art index, size, wall).
;
; painting_place(ecx x, edx y, r8d z, r9d face) -> rax or 0: hang a picture on
;   that side face (2 -z, 3 +z, 4 -x, 5 +x) of the block: a random one among
;   all 19 that fit there (solid wall behind every part, nothing solid in
;   front, no other painting). Wider pictures reach to the viewer's right from
;   the clicked block, 4 wide / high also one to the left / below.
; painting_box(rcx ent, rdx float out[6]): its thin box (min x y z, max x y z,
;   relative). Aim at paintings with this, not with E_HW.
; The item's IR_USE hangs on (target_x, target_y, target_z), face edx.
; ETY_HURT (any hit) or a lost wall turns it back into an item.
%include "common.inc"
%include "entity/entdata.inc"
%include "art/models.inc"

global painting_place, painting_box

%define CHECK_TICKS  20

; offsets within the record copied to E_DATA
%define Q_ART    (PT_ART - E_DATA)
%define Q_AX     (PT_AX - E_DATA)
%define Q_AY     (PT_AY - E_DATA)
%define Q_AZ     (PT_AZ - E_DATA)
%define Q_FACE   (PT_FACE - E_DATA)
%define Q_W      (PT_W - E_DATA)
%define Q_H      (PT_H - E_DATA)
%define Q_SIZE   28

INIT painting_init

section .rdata align=4
; per face 2..5: the viewer's right (x, z), out of the wall (x, z)
pt_dirs:    db -1,0, 0,-1,   1,0, 0,1,   0,1, -1,0,   0,-1, 1,0
align 4
pt_yaws:    dd 3.14159265, 0.0, -1.5707963, 1.5707963
pt_half:    dd 0.5
pt_off:     dd 0.03125                   ; the picture's plane, off the wall
pt_far:     dd 1.03125
pt_neg_off: dd -0.03125
pt_drop:    dd 0.25
pt_drop_y:  dd 0.125

section .text

painting_init:
    mov rax, [ety_rows_ptr]
    lea rcx, [painting_tick]
    mov [rax + ET_PAINTING * ETY_SIZE + ETY_TICK], rcx
    lea rcx, [painting_hurt]
    mov [rax + ET_PAINTING * ETY_SIZE + ETY_HURT], rcx
    mov eax, I_PAINTING
    ITM_ROW rax, rax
    lea rcx, [painting_use]
    mov [rax + IR_USE], rcx
    ret

; the extent of record rcx: eax..edx = absolute coordinates along the wall,
; r8d..r9d = heights, r10d = the other coordinate of the clicked block
; leaf: rax rdx r8 r9 r10 r11
pt_range:
    mov r11d, [rcx + Q_FACE]
    mov eax, [rcx + Q_AX]
    mov r10d, [rcx + Q_AZ]
    cmp r11d, 4
    jb .axis
    xchg eax, r10d
.axis:
    ; step along the wall: +1 or -1
    mov r8d, -1
    mov r9d, 1
    cmp r11d, 2
    cmove r9d, r8d
    cmp r11d, 5
    cmove r9d, r8d
    cmp dword [rcx + Q_W], 4
    jne .near
    sub eax, r9d
.near:
    mov edx, [rcx + Q_W]
    dec edx
    imul edx, r9d
    add edx, eax
    cmp eax, edx
    jle .ordered
    xchg eax, edx
.ordered:
    mov r8d, [rcx + Q_AY]
    cmp dword [rcx + Q_H], 4
    jne .low
    dec r8d
.low:
    mov r9d, [rcx + Q_H]
    lea r9d, [r8 + r9 - 1]
    ret

; eax = width, edx = height in blocks of picture esi (P18's table). leaf
pt_size:
    lea rax, [paint_info]
    movzx edx, byte [rax + rsi * PI_SIZE + PI_H]
    movzx eax, byte [rax + rsi * PI_SIZE + PI_W]
    ret

; may the painting described by record rcx hang there? (rdx = the entity to
; leave out of the overlap test, or 0). eax = 1 yes, 0 no, -1 not all loaded
pt_fits:
    PROC_BEGIN 48                    ; 0 u0, 4 u1, 8 y0, 12 y1, 16 plane,
    mov rsi, rcx                     ; 20 nx, 24 nz, 28 u, 32 y
    mov r15, rdx
    mov eax, [rsi + Q_FACE]
    sub eax, 2
    cmp eax, 3
    ja .no
    lea rcx, [pt_dirs]
    movsx edx, byte [rcx + rax * 4 + 2]
    mov LV(20), edx
    movsx edx, byte [rcx + rax * 4 + 3]
    mov LV(24), edx
    mov rcx, rsi
    call pt_range
    mov LV(0), eax
    mov LV(4), edx
    mov LV(8), r8d
    mov LV(12), r9d
    mov LV(16), r10d
    test r8d, r8d
    js .no
    cmp r9d, WORLD_H
    jge .no
    mov eax, LV(0)
    mov LV(28), eax
.column:
    mov eax, LV(8)
    mov LV(32), eax
.cell:
    ; the wall block (r12d, r13d, r14d), then the one in front of it
    mov r12d, LV(28)
    mov r14d, LV(16)
    cmp dword [rsi + Q_FACE], 4
    jb .oriented
    xchg r12d, r14d
.oriented:
    mov r13d, LV(32)
    xor edi, edi                     ; 0 wall, 1 front
.side:
    mov ecx, r12d
    mov r8d, r14d
    call world_is_loaded
    test eax, eax
    jz .unloaded
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    mov eax, [rcx + rax * 4]
    and eax, BF_SOLID
    setnz al
    movzx eax, al
    cmp eax, edi                     ; wall must be solid, front must not
    je .no
    inc edi
    add r12d, LV(20)
    add r14d, LV(24)
    cmp edi, 2
    jb .side
    inc dword LV(32)
    mov eax, LV(32)
    cmp eax, LV(12)
    jle .cell
    inc dword LV(28)
    mov eax, LV(28)
    cmp eax, LV(4)
    jle .column
    ; other paintings on this wall
    lea rbx, [entities]
    xor edi, edi
.other:
    cmp rbx, r15
    je .next
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .next
    cmp dword [rbx + E_TYPE], ET_PAINTING
    jne .next
    mov eax, [rbx + PT_FACE]
    cmp eax, [rsi + Q_FACE]
    jne .next
    lea rcx, [rbx + E_DATA]
    call pt_range
    cmp r10d, LV(16)
    jne .next
    cmp eax, LV(4)
    jg .next
    cmp edx, LV(0)
    jl .next
    cmp r8d, LV(12)
    jg .next
    cmp r9d, LV(8)
    jge .no
.next:
    add rbx, ENT_SIZE
    inc edi
    cmp edi, ENT_MAX
    jb .other
    mov eax, 1
    jmp .done
.unloaded:
    mov eax, -1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

painting_place:
    PROC_BEGIN 64                    ; 0 record, 32 the pictures that fit
    mov dword LV(Q_ART), 0
    mov LV(Q_AX), ecx
    mov LV(Q_AY), edx
    mov LV(Q_AZ), r8d
    mov LV(Q_FACE), r9d
    xor esi, esi                     ; picture
    xor edi, edi                     ; how many fit
.try:
    call pt_size
    lea rcx, LV(0)
    mov LV(Q_W), eax
    mov LV(Q_H), edx
    xor edx, edx
    call pt_fits
    cmp eax, 1
    jne .no_fit
    mov LV(32 + rdi), sil
    inc edi
.no_fit:
    inc esi
    cmp esi, PAINT_COUNT
    jb .try
    test edi, edi
    jz .none
    call itement_rand
    cvtsi2ss xmm1, edi
    mulss xmm0, xmm1
    cvttss2si eax, xmm0              ; 0 .. count - 1
    movzx esi, byte LV(32 + rax)
    mov LV(Q_ART), esi
    call pt_size
    mov LV(Q_W), eax
    mov LV(Q_H), edx
    mov ecx, ET_PAINTING
    call entity_spawn
    test rax, rax
    jz .done
    mov rbx, rax
    lea rcx, [rbx + E_DATA]
    lea rdx, LV(0)
    mov r8d, Q_SIZE
    call mem_copy
    ; position: middle of the bottom edge, just off the wall
    lea rcx, LV(0)
    call pt_range                    ; eax..edx along, r8d bottom, r10d plane
    add eax, edx
    inc eax                          ; twice the middle (absolute)
    cvtsi2ss xmm2, r8d               ; y
    mov ecx, LV(Q_FACE)
    cmp ecx, 4
    jae .x_wall
    sub eax, [world_origin_x]
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    mulss xmm1, [pt_half]            ; x
    sub r10d, [world_origin_z]
    cvtsi2ss xmm3, r10d              ; z
    movss xmm0, [pt_neg_off]
    cmp ecx, 2
    je .z_set
    movss xmm0, [pt_far]
.z_set:
    addss xmm3, xmm0
    jmp .placed
.x_wall:
    sub eax, [world_origin_z]
    sub eax, [world_origin_z]
    cvtsi2ss xmm3, eax
    mulss xmm3, [pt_half]            ; z
    sub r10d, [world_origin_x]
    cvtsi2ss xmm1, r10d              ; x
    movss xmm0, [pt_neg_off]
    cmp ecx, 4
    je .x_set
    movss xmm0, [pt_far]
.x_set:
    addss xmm1, xmm0
.placed:
    mov rcx, rbx
    call entity_set_pos
    mov eax, LV(Q_FACE)
    lea rcx, [pt_yaws]
    mov eax, [rcx + rax * 4 - 8]
    mov [rbx + E_YAW], eax
    mov dword [rbx + E_HW], __float32__(0.5)
    cvtsi2ss xmm0, dword LV(Q_H)
    movss [rbx + E_H], xmm0
    mov rax, rbx
    jmp .done
.none:
    xor eax, eax
.done:
    PROC_END

; leaf: rax xmm0 xmm1
painting_box:
    cvtsi2ss xmm0, dword [rcx + PT_W]
    mulss xmm0, [pt_half]            ; half width
    movss xmm1, [pt_off]
    cmp dword [rcx + PT_FACE], 4
    jb .oriented
    xorps xmm0, xmm1                 ; swap the half extents of x and z
    xorps xmm1, xmm0
    xorps xmm0, xmm1
.oriented:
    movss [rdx + 12], xmm0
    movss [rdx + 20], xmm1
    movss xmm0, [rcx + E_X]
    subss xmm0, [rdx + 12]
    movss [rdx], xmm0
    movss xmm0, [rcx + E_X]
    addss xmm0, [rdx + 12]
    movss [rdx + 12], xmm0
    movss xmm0, [rcx + E_Z]
    subss xmm0, [rdx + 20]
    movss [rdx + 8], xmm0
    movss xmm0, [rcx + E_Z]
    addss xmm0, [rdx + 20]
    movss [rdx + 20], xmm0
    movss xmm0, [rcx + E_Y]
    movss [rdx + 4], xmm0
    cvtsi2ss xmm1, dword [rcx + PT_H]
    addss xmm0, xmm1
    movss [rdx + 16], xmm0
    ret

; IR_USE of the painting item: rcx = its stack, edx = face. eax 1 = hung
painting_use:
    PROC_BEGIN
    mov rbx, rcx
    cmp dword [target_valid], 0
    je .no
    mov r9d, edx
    mov ecx, [target_x]
    mov edx, [target_y]
    mov r8d, [target_z]
    call painting_place
    test rax, rax
    jz .no
    mov rcx, rbx
    mov edx, 1
    call inv_take
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; take the painting rbx down and leave its item in front of it
painting_drop:
    PROC_BEGIN
    mov rcx, rbx
    call entity_remove
    mov eax, [rbx + PT_FACE]
    lea rcx, [pt_dirs]
    movsx edx, byte [rcx + rax * 4 - 8 + 2]
    cvtsi2ss xmm0, edx
    mulss xmm0, [pt_drop]
    addss xmm0, [rbx + E_X]
    movss [itement_pos], xmm0
    movsx edx, byte [rcx + rax * 4 - 8 + 3]
    cvtsi2ss xmm0, edx
    mulss xmm0, [pt_drop]
    addss xmm0, [rbx + E_Z]
    movss [itement_pos + 8], xmm0
    cvtsi2ss xmm0, dword [rbx + PT_H]
    mulss xmm0, [pt_half]
    addss xmm0, [rbx + E_Y]
    subss xmm0, [pt_drop_y]
    movss [itement_pos + 4], xmm0
    mov ecx, I_PAINTING
    mov edx, 1
    xor r8d, r8d
    call itement_spawn
    PROC_END

; any hit takes it down
painting_hurt:
    PROC_BEGIN
    mov rbx, rcx
    xor eax, eax
    test dword [rbx + E_FLAGS], EF_DEAD
    jnz .done
    call painting_drop
    mov eax, 1
.done:
    PROC_END

; now and then: is the wall still there?
painting_tick:
    PROC_BEGIN
    mov rbx, rcx
    mov eax, [rbx + E_AGE]
    xor edx, edx
    mov ecx, CHECK_TICKS
    div ecx
    test edx, edx
    jnz .done
    lea rcx, [rbx + E_DATA]
    mov rdx, rbx
    call pt_fits
    test eax, eax
    jnz .done                        ; fine, or its chunks are not there
    call painting_drop
.done:
    PROC_END
