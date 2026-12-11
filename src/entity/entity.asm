; Blockcraft ASM - entity core: a fixed array of ENT_MAX records (E_* in
; structs.inc), the type table, movement with collision, persistence.
; Owner: ARCH. Types get behaviour from their packages: an INIT hook stores
; the tick / render / hurt procedures into their ety_rows row.
%include "common.inc"

global entities, ety_rows, ety_rows_ptr, entity_spawn, entity_remove
global entity_tick_all, entity_move, entity_rebase, entity_clear_all
global entity_chunk_save, entity_chunk_load, entity_chunk_unload
global entity_count, entity_find_uid, entity_chunk_of, entity_set_pos

; TYPE "name", half width, height, health
%macro ETYPE 4
    dq %%name, 0, 0, 0, 0
    dd %2, %3, %4, 0
    dq 0
    [section .rdata]
    %%name: db %1, 0
    __?SECT?__
%endmacro

section .data
align 16
ety_rows:
    ETYPE "",          0.0,   0.0,  0
    ETYPE "Item",      0.125, 0.25, 5
    ETYPE "Arrow",     0.25,  0.5,  1
    ETYPE "TNT",       0.49,  0.98, 1
    ETYPE "Painting",  0.5,   0.5,  1
    ETYPE "Zombie",    0.3,   1.8,  20
    ETYPE "Skeleton",  0.3,   1.8,  20
    ETYPE "Spider",    0.7,   0.9,  20
    ETYPE "Creeper",   0.3,   1.7,  20
    ETYPE "Pig",       0.45,  0.9,  10
    ETYPE "Sheep",     0.45,  1.3,  10
    ETYPE "Giant",     1.8,   10.8, 100
ety_rows_ptr:   dq ety_rows
next_uid:       dd 1

section .bss
alignb 16
entities:       resb ENT_MAX * ENT_SIZE
entity_count:   resd 1

section .text

; rax = new entity of type ecx (zeroed, box and health from its row), or 0
; when the table is full
entity_spawn:
    PROC_BEGIN
    mov r12d, ecx
    lea rbx, [entities]
    xor esi, esi
.find:
    test dword [rbx + E_FLAGS], EF_ACTIVE
    jz .found
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .find
    xor eax, eax
    jmp .ret
.found:
    mov rdi, rbx
    mov ecx, ENT_SIZE / 8
    xor eax, eax
    rep stosq
    mov [rbx + E_TYPE], r12d
    mov dword [rbx + E_FLAGS], EF_ACTIVE
    mov eax, [next_uid]
    mov [rbx + E_UID], eax
    inc eax
    jnz .uid_ok
    inc eax
.uid_ok:
    mov [next_uid], eax
    ETY_ROW rax, r12
    mov ecx, [rax + ETY_HW]
    mov [rbx + E_HW], ecx
    mov ecx, [rax + ETY_H]
    mov [rbx + E_H], ecx
    mov ecx, [rax + ETY_HEALTH]
    mov [rbx + E_HEALTH], ecx
    mov dword [rbx + E_AIR], 300
    inc dword [entity_count]
    mov rax, rbx
.ret:
    PROC_END

; put entity rcx at (xmm1, xmm2, xmm3), relative coordinates, no interpolation
entity_set_pos:
    movss [rcx + E_X], xmm1
    movss [rcx + E_Y], xmm2
    movss [rcx + E_Z], xmm3
    movss [rcx + E_PX], xmm1
    movss [rcx + E_PY], xmm2
    movss [rcx + E_PZ], xmm3
    ret

; mark entity rcx for removal at the end of the tick
entity_remove:
    or dword [rcx + E_FLAGS], EF_DEAD
    ret

; rax = active entity with unique id ecx, or 0
entity_find_uid:
    lea rax, [entities]
    lea rdx, [rax + ENT_MAX * ENT_SIZE]
.loop:
    test dword [rax + E_FLAGS], EF_ACTIVE
    jz .next
    cmp [rax + E_UID], ecx
    je .done
.next:
    add rax, ENT_SIZE
    cmp rax, rdx
    jb .loop
    xor eax, eax
.done:
    ret

; tick every entity, then drop the removed ones
entity_tick_all:
    PROC_BEGIN
    lea rbx, [entities]
    xor esi, esi
.tick:
    test dword [rbx + E_FLAGS], EF_ACTIVE
    jz .next
    test dword [rbx + E_FLAGS], EF_DEAD
    jnz .next
    mov eax, [rbx + E_X]
    mov [rbx + E_PX], eax
    mov eax, [rbx + E_Y]
    mov [rbx + E_PY], eax
    mov eax, [rbx + E_Z]
    mov [rbx + E_PZ], eax
    inc dword [rbx + E_AGE]
    mov eax, [rbx + E_TYPE]
    cmp eax, NUM_ENT_TYPES
    jae .kill
    ETY_ROW rax, rax
    mov rax, [rax + ETY_TICK]
    test rax, rax
    jz .next
    mov rcx, rbx
    call rax
    mov rcx, rbx
    call entity_stay_loaded
    jmp .next
.kill:
    or dword [rbx + E_FLAGS], EF_DEAD
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .tick
    ; sweep
    lea rbx, [entities]
    xor esi, esi
.sweep:
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE | EF_DEAD
    jne .keep
    mov dword [rbx + E_FLAGS], 0
    dec dword [entity_count]
.keep:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .sweep
    PROC_END

; eax = 1 if the chunk under relative (xmm0 = x, xmm1 = z) is loaded. leaf
entity_spot_loaded:
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    roundss xmm1, xmm1, 1
    cvttss2si r8d, xmm1
    add r8d, [world_origin_z]
    jmp world_is_loaded

; Chunks are saved with the entities standing in them, so one that a tick
; carried into a chunk that is not loaded would be lost: entity rcx takes the
; step back. (Unloaded cells are solid, but a box already over the edge, or
; above the world, is not held by them.)
entity_stay_loaded:
    PROC_BEGIN
    mov rbx, rcx
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .done
    movss xmm0, [rbx + E_X]
    movss xmm1, [rbx + E_Z]
    call entity_spot_loaded
    test eax, eax
    jnz .done
    movss xmm0, [rbx + E_PX]
    movss xmm1, [rbx + E_PZ]
    call entity_spot_loaded
    test eax, eax
    jz .done                         ; it was outside already
    mov eax, [rbx + E_PX]
    mov [rbx + E_X], eax
    mov eax, [rbx + E_PZ]
    mov [rbx + E_Z], eax
    mov dword [rbx + E_VX], 0
    mov dword [rbx + E_VZ], 0
    or dword [rbx + E_FLAGS], EF_COLLIDED
.done:
    PROC_END

; move entity rcx by (xmm1, xmm2, xmm3) blocks with collision. Sets EF_GROUND
; and EF_COLLIDED, zeroes the velocity of a blocked axis.
; eax = bit 0 x blocked, bit 1 y blocked, bit 2 z blocked
entity_move:
    PROC_BEGIN 32
    mov rbx, rcx
    movss LV(0), xmm1
    movss LV(4), xmm2
    movss LV(8), xmm3
    xor r12d, r12d
    and dword [rbx + E_FLAGS], ~(EF_GROUND | EF_COLLIDED)
    ; y first, then x, then z
    lea rcx, [rbx + E_X]
    mov edx, 1
    movss xmm1, [rbx + E_HW]
    movss xmm2, [rbx + E_H]
    movss xmm3, LV(4)
    call phys_move_axis
    test eax, eax
    jz .x
    or r12d, 2
    movss xmm0, LV(4)
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    ja .bump
    or dword [rbx + E_FLAGS], EF_GROUND
.bump:
    mov dword [rbx + E_VY], 0
.x:
    lea rcx, [rbx + E_X]
    xor edx, edx
    movss xmm1, [rbx + E_HW]
    movss xmm2, [rbx + E_H]
    movss xmm3, LV(0)
    call phys_move_axis
    test eax, eax
    jz .z
    or r12d, 1
    mov dword [rbx + E_VX], 0
    or dword [rbx + E_FLAGS], EF_COLLIDED
.z:
    lea rcx, [rbx + E_X]
    mov edx, 2
    movss xmm1, [rbx + E_HW]
    movss xmm2, [rbx + E_H]
    movss xmm3, LV(8)
    call phys_move_axis
    test eax, eax
    jz .done
    or r12d, 4
    mov dword [rbx + E_VZ], 0
    or dword [rbx + E_FLAGS], EF_COLLIDED
.done:
    mov eax, r12d
    PROC_END

; the origin moved by (ecx, edx) blocks: shift every entity
entity_rebase:
    cvtsi2ss xmm1, ecx
    cvtsi2ss xmm2, edx
    lea rax, [entities]
    lea rdx, [rax + ENT_MAX * ENT_SIZE]
.loop:
    test dword [rax + E_FLAGS], EF_ACTIVE
    jz .next
    movss xmm0, [rax + E_X]
    subss xmm0, xmm1
    movss [rax + E_X], xmm0
    movss xmm0, [rax + E_PX]
    subss xmm0, xmm1
    movss [rax + E_PX], xmm0
    movss xmm0, [rax + E_Z]
    subss xmm0, xmm2
    movss [rax + E_Z], xmm0
    movss xmm0, [rax + E_PZ]
    subss xmm0, xmm2
    movss [rax + E_PZ], xmm0
.next:
    add rax, ENT_SIZE
    cmp rax, rdx
    jb .loop
    ret

entity_clear_all:
    push rdi
    lea rdi, [entities]
    mov ecx, ENT_MAX * ENT_SIZE / 8
    xor eax, eax
    rep stosq
    mov dword [entity_count], 0
    pop rdi
    ret

; eax = chunk x, edx = chunk z of entity rcx. leaf
entity_chunk_of:
    movss xmm0, [rcx + E_X]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    sar eax, CHUNK_BITS
    movss xmm0, [rcx + E_Z]
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    add edx, [world_origin_z]
    sar edx, CHUNK_BITS
    ret

; Fixed hook used by chunk saving: write the entities standing in chunk
; (ecx, edx) to r8 (at most r9d bytes); eax = bytes. Each is its raw record
; with x and z made relative to the chunk corner.
entity_chunk_save:
    PROC_BEGIN 16
    mov r12d, ecx
    mov r13d, edx
    mov rdi, r8
    mov r14d, r9d
    xor r15d, r15d                   ; bytes written
    lea rbx, [entities]
    xor esi, esi
.loop:
    mov eax, [rbx + E_FLAGS]
    test eax, EF_ACTIVE
    jz .next
    test eax, EF_DEAD | EF_NOSAVE
    jnz .next
    mov rcx, rbx
    call entity_chunk_of
    cmp eax, r12d
    jne .next
    cmp edx, r13d
    jne .next
    lea eax, [r15 + ENT_SIZE]
    cmp eax, r14d
    ja .done
    lea rcx, [rdi + r15]
    mov rdx, rbx
    mov r8d, ENT_SIZE
    call mem_copy
    lea rcx, [rdi + r15]
    ; to chunk-relative x, z
    mov eax, [world_origin_x]
    mov edx, r12d
    shl edx, CHUNK_BITS
    sub eax, edx
    cvtsi2ss xmm1, eax
    mov eax, [world_origin_z]
    mov edx, r13d
    shl edx, CHUNK_BITS
    sub eax, edx
    cvtsi2ss xmm2, eax
    movss xmm0, [rcx + E_X]
    addss xmm0, xmm1
    movss [rcx + E_X], xmm0
    movss [rcx + E_PX], xmm0
    movss xmm0, [rcx + E_Z]
    addss xmm0, xmm2
    movss [rcx + E_Z], xmm0
    movss [rcx + E_PZ], xmm0
    add r15d, ENT_SIZE
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .loop
.done:
    mov eax, r15d
    PROC_END

; Fixed hook: recreate the entities of chunk (ecx, edx) from r8 (r9d bytes)
entity_chunk_load:
    PROC_BEGIN 16
    mov r12d, ecx
    mov r13d, edx
    mov rsi, r8
    mov r14d, r9d
.record:
    cmp r14d, ENT_SIZE
    jb .done
    mov eax, [rsi + E_TYPE]
    test eax, eax
    jz .skip
    cmp eax, NUM_ENT_TYPES
    jae .skip
    mov ecx, eax
    call entity_spawn
    test rax, rax
    jz .done
    mov rbx, rax
    mov r15d, [rbx + E_UID]
    mov rcx, rbx
    mov rdx, rsi
    mov r8d, ENT_SIZE
    call mem_copy
    mov [rbx + E_UID], r15d
    mov eax, [rbx + E_FLAGS]
    and eax, ~EF_DEAD
    or eax, EF_ACTIVE
    mov [rbx + E_FLAGS], eax
    mov eax, r12d
    shl eax, CHUNK_BITS
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    mov eax, r13d
    shl eax, CHUNK_BITS
    sub eax, [world_origin_z]
    cvtsi2ss xmm2, eax
    movss xmm0, [rbx + E_X]
    addss xmm0, xmm1
    movss [rbx + E_X], xmm0
    movss [rbx + E_PX], xmm0
    movss xmm0, [rbx + E_Z]
    addss xmm0, xmm2
    movss [rbx + E_Z], xmm0
    movss [rbx + E_PZ], xmm0
.skip:
    add rsi, ENT_SIZE
    sub r14d, ENT_SIZE
    jmp .record
.done:
    PROC_END

; Fixed hook: forget the entities standing in chunk (ecx, edx) (it was saved)
entity_chunk_unload:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    lea rbx, [entities]
    xor esi, esi
.loop:
    test dword [rbx + E_FLAGS], EF_ACTIVE
    jz .next
    mov rcx, rbx
    call entity_chunk_of
    cmp eax, r12d
    jne .next
    cmp edx, r13d
    jne .next
    mov dword [rbx + E_FLAGS], 0
    dec dword [entity_count]
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .loop
    PROC_END
