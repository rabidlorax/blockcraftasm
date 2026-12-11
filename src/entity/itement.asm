; Blockcraft ASM - dropped item entities (ET_ITEM): falling, merging, pickup,
; burning, 5 minute expiry. Owner: P16 ENTITIES. Record layout: entdata.inc.
;
; itement_spawn(ecx id, edx count, r8d damage) -> rax entity or 0 (unknown id,
;   count <= 0, no free entity). It appears at itement_pos (3 floats, relative:
;   the bottom centre of the item) and pops up with a small random velocity;
;   a caller that wants its own writes E_VX/VY/VZ into the record afterwards.
;   It can be picked up when E_AGE >= 10 (signed): 10 ticks for block drops,
;   40 for a caller that writes E_AGE = -30 (thrown items).
; ETY_HURT does nothing: explosions leave items alone; fire and lava are
; handled here.
%include "common.inc"
%include "entity/entdata.inc"

global itement_spawn, itement_pos, itement_rand, itement_rand_state

%define ITEM_LIFE     6000               ; 5 minutes
%define PICK_DELAY    10
%define FLY_TICKS     3
%define MERGE_MASK    7                  ; look for a partner every 8 ticks

INIT itement_init

section .rdata align=4
it_inv24:      dd 5.9604645e-8
it_pop:        dd 0.2                    ; random sideways pop, -0.1 .. 0.1
it_pop_half:   dd 0.1
it_pop_up:     dd 0.2
it_tau:        dd 6.2831853
it_gravity:    dd 0.04
it_drag:       dd 0.98
it_ground:     dd 0.588
it_void:       dd -64.0
it_mid:        dd 0.125                  ; half the height of the box
it_height:     dd 0.25
it_nudge:      dd 0.1
it_one:        dd 1.0
it_reach:      dd 1.425                  ; 0.3 player + 1.0 + 0.125 item
it_player_h:   dd 1.8
it_chest:      dd 0.8
it_merge_h:    dd 0.75
it_merge_v:    dd 0.5
it_in_lo:      dd 0.126                  ; the box wholly inside one cell
it_in_hi:      dd 0.874
it_in_floor:   dd 0.001
it_in_ceil:    dd 0.749
; ways out of a block: -x +x -z +z +y
it_ways:       db -1,0,0, 1,0,0, 0,0,-1, 0,0,1, 0,1,0

section .data
align 4
; the entities' own generator: drops and shots do not disturb the game's rng
itement_rand_state: dd 0x2545F491

section .bss
itement_pos:   resd 3

section .text

; xmm0 = random float in [0, 1). leaf: eax ecx xmm0
itement_rand:
    mov eax, [itement_rand_state]
    mov ecx, eax
    shl ecx, 13
    xor eax, ecx
    mov ecx, eax
    shr ecx, 17
    xor eax, ecx
    mov ecx, eax
    shl ecx, 5
    xor eax, ecx
    mov [itement_rand_state], eax
    shr eax, 8
    cvtsi2ss xmm0, eax
    mulss xmm0, [it_inv24]
    ret

itement_init:
    mov rax, [ety_rows_ptr]
    lea rcx, [itement_tick]
    mov [rax + ET_ITEM * ETY_SIZE + ETY_TICK], rcx
    lea rcx, [itement_hurt]
    mov [rax + ET_ITEM * ETY_SIZE + ETY_HURT], rcx
    ret

itement_hurt:
    xor eax, eax
    ret

itement_spawn:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    test r13d, r13d
    jle .none
    mov eax, 255
    cmp r13d, eax
    cmovg r13d, eax
    call item_max_stack              ; 0 for unknown ids
    test eax, eax
    jz .none
    mov ecx, ET_ITEM
    call entity_spawn
    test rax, rax
    jz .done
    mov rbx, rax
    mov rcx, rbx
    movss xmm1, [itement_pos]
    movss xmm2, [itement_pos + 4]
    movss xmm3, [itement_pos + 8]
    call entity_set_pos
    mov [rbx + IT_ID], r12w
    mov [rbx + IT_COUNT], r13b
    mov [rbx + IT_DMG], r14w
    call itement_rand
    mulss xmm0, [it_pop]
    subss xmm0, [it_pop_half]
    movss [rbx + E_VX], xmm0
    call itement_rand
    mulss xmm0, [it_pop]
    subss xmm0, [it_pop_half]
    movss [rbx + E_VZ], xmm0
    mov eax, [it_pop_up]
    mov [rbx + E_VY], eax
    call itement_rand
    mulss xmm0, [it_tau]
    movss [rbx + E_LIMB], xmm0
    mov rax, rbx
    jmp .done
.none:
    xor eax, eax
.done:
    PROC_END

; play sound ecx at the entity in rbx
item_sound:
    sub rsp, 40
    movss xmm1, [rbx + E_X]
    movss xmm2, [rbx + E_Y]
    movss xmm3, [rbx + E_Z]
    call sound_play
    add rsp, 40
    ret

; |xmm0| <= [limit], else jump
%macro WITHIN 2                          ; limit, label when farther
    movd eax, xmm0
    and eax, 0x7FFFFFFF
    movd xmm0, eax
    comiss xmm0, [%1]
    ja %2
%endmacro

itement_tick:
    PROC_BEGIN 16
    mov rbx, rcx
    cmp dword [rbx + IT_FLY], 0
    jne .fly
    cmp dword [rbx + E_AGE], ITEM_LIFE
    jge .remove
    movss xmm0, [rbx + E_Y]
    comiss xmm0, [it_void]
    jb .remove
    ; the cell of its middle: r12d, r13d, r14d
    movss xmm0, [rbx + E_X]
    roundss xmm0, xmm0, 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    movss xmm0, [rbx + E_Y]
    addss xmm0, [it_mid]
    roundss xmm0, xmm0, 1
    cvttss2si r13d, xmm0
    movss xmm0, [rbx + E_Z]
    roundss xmm0, xmm0, 1
    cvttss2si r14d, xmm0
    add r14d, [world_origin_z]
    mov ecx, r12d
    mov r8d, r14d
    call world_is_loaded
    test eax, eax
    jz .done                         ; frozen until its chunk is there
    ; fire and lava destroy it
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    mov r15d, eax
    xor esi, esi                     ; damage
    cmp r15d, B_FIRE
    sete sil
    lea rcx, [blk_flags]
    test dword [rcx + r15 * 4], BF_LAVA
    jz .no_lava
    mov esi, 4
.no_lava:
    test esi, esi
    jz .safe
    sub [rbx + E_HEALTH], esi
    jg .safe
    mov ecx, S_FIZZ
    call item_sound
    jmp .remove
.safe:
    ; a block was put where it lies: slide out
    lea rcx, [rbx + E_X]
    movss xmm1, [rbx + E_HW]
    movss xmm2, [rbx + E_H]
    call phys_box_collides
    test eax, eax
    jz .free
    call item_unbury
    jmp .pickup
.free:
    ; (water currents push items from fluids.asm's tick, as every entity)
    and dword [rbx + E_FLAGS], ~EF_WATER
    lea rcx, [blk_flags]
    test dword [rcx + r15 * 4], BF_WATER
    jz .dry
    or dword [rbx + E_FLAGS], EF_WATER
.dry:
    movss xmm0, [rbx + E_VY]
    subss xmm0, [it_gravity]
    movss [rbx + E_VY], xmm0
    mov rcx, rbx
    movss xmm1, [rbx + E_VX]
    movss xmm2, [rbx + E_VY]
    movss xmm3, [rbx + E_VZ]
    call entity_move
    movss xmm1, [it_drag]
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .drag
    movss xmm1, [it_ground]
.drag:
    movss xmm0, [rbx + E_VX]
    mulss xmm0, xmm1
    movss [rbx + E_VX], xmm0
    movss xmm0, [rbx + E_VZ]
    mulss xmm0, xmm1
    movss [rbx + E_VZ], xmm0
    movss xmm0, [rbx + E_VY]
    mulss xmm0, [it_drag]
    movss [rbx + E_VY], xmm0
    test dword [rbx + E_AGE], MERGE_MASK
    jnz .pickup
    call item_merge
.pickup:
    cmp dword [p_dead], 0
    jne .done
    cmp dword [rbx + E_AGE], PICK_DELAY
    jl .done
    movss xmm0, [rbx + E_X]
    subss xmm0, [player_x]
    WITHIN it_reach, .done
    movss xmm0, [rbx + E_Z]
    subss xmm0, [player_z]
    WITHIN it_reach, .done
    movss xmm0, [rbx + E_Y]
    subss xmm0, [player_y]
    comiss xmm0, [it_player_h]
    ja .done                         ; above the head
    addss xmm0, [it_height]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jb .done                         ; below the feet
    movzx ecx, word [rbx + IT_ID]
    movzx edx, byte [rbx + IT_COUNT]
    movzx r8d, word [rbx + IT_DMG]
    call inv_add                     ; eax = how many did not fit
    movzx ecx, byte [rbx + IT_COUNT]
    cmp eax, ecx
    jae .done
    test eax, eax
    jz .collected
    mov [rbx + IT_COUNT], al
    jmp .pop
.collected:
    mov dword [rbx + IT_FLY], FLY_TICKS
    or dword [rbx + E_FLAGS], EF_NOSAVE
.pop:
    mov ecx, S_POP
    call item_sound
    jmp .done
.fly:
    ; picked up: into the player over a few ticks, then gone
    cvtsi2ss xmm1, dword [rbx + IT_FLY]
    movss xmm0, [player_x]
    subss xmm0, [rbx + E_X]
    divss xmm0, xmm1
    addss xmm0, [rbx + E_X]
    movss [rbx + E_X], xmm0
    movss xmm0, [player_y]
    addss xmm0, [it_chest]
    subss xmm0, [rbx + E_Y]
    divss xmm0, xmm1
    addss xmm0, [rbx + E_Y]
    movss [rbx + E_Y], xmm0
    movss xmm0, [player_z]
    subss xmm0, [rbx + E_Z]
    divss xmm0, xmm1
    addss xmm0, [rbx + E_Z]
    movss [rbx + E_Z], xmm0
    dec dword [rbx + IT_FLY]
    jnz .done
.remove:
    mov rcx, rbx
    call entity_remove
.done:
    PROC_END

; keep [rbx + off] within [floor(value + bias) + lo, ... + hi]
%macro SQUEEZE 4                         ; off, bias, lo, hi
    movss xmm0, [rbx + %1]
    movaps xmm1, xmm0
    %ifnidn %2, 0
    addss xmm1, [%2]
    %endif
    roundss xmm1, xmm1, 1
    movaps xmm2, xmm1
    addss xmm1, [%3]
    addss xmm2, [%4]
    maxss xmm0, xmm1
    minss xmm0, xmm2
    movss [rbx + %1], xmm0
%endmacro

; the item rbx (middle in cell r12d, r13d, r14d) overlaps a block. With its
; middle inside one: push it 0.1 toward the nearest open neighbour (up when
; there is none). Only an edge inside: move it wholly into its own cell.
item_unbury:
    PROC_BEGIN 32                    ; 0 distances -x +x -z +z +y, 20 best
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call phys_solid_at
    test eax, eax
    jnz .inside
    SQUEEZE E_X, 0, it_in_lo, it_in_hi
    SQUEEZE E_Y, it_mid, it_in_floor, it_in_ceil
    SQUEEZE E_Z, 0, it_in_lo, it_in_hi
    jmp .still
.inside:
    movss xmm0, [rbx + E_X]
    roundss xmm1, xmm0, 1
    subss xmm0, xmm1
    movss LV(0), xmm0
    movss xmm1, [it_one]
    subss xmm1, xmm0
    movss LV(4), xmm1
    movss xmm0, [rbx + E_Z]
    roundss xmm1, xmm0, 1
    subss xmm0, xmm1
    movss LV(8), xmm0
    movss xmm1, [it_one]
    subss xmm1, xmm0
    movss LV(12), xmm1
    movss xmm0, [rbx + E_Y]
    addss xmm0, [it_mid]
    roundss xmm1, xmm0, 1
    subss xmm0, xmm1
    movss xmm1, [it_one]
    subss xmm1, xmm0
    movss LV(16), xmm1
    mov dword LV(20), __float32__(100.0)
    mov edi, 4                       ; chosen way
    xor esi, esi
.way:
    lea rax, [it_ways]
    lea rbp, [rsi + rsi * 2]
    add rbp, rax
    movsx ecx, byte [rbp]
    add ecx, r12d
    movsx edx, byte [rbp + 1]
    add edx, r13d
    movsx r8d, byte [rbp + 2]
    add r8d, r14d
    call phys_solid_at
    test eax, eax
    jnz .next
    movss xmm0, LV(rsi * 4)
    comiss xmm0, LV(20)
    jae .next
    movss LV(20), xmm0
    mov edi, esi
.next:
    inc esi
    cmp esi, 5
    jb .way
    movss xmm0, [it_nudge]
    lea rax, [it_ways]
    lea rcx, [rdi + rdi * 2]
    add rcx, rax
    cmp byte [rcx], 0
    je .not_x
    mov edx, E_X
    cmp byte [rcx], 0
    jg .apply
    jmp .negate
.not_x:
    cmp byte [rcx + 2], 0
    je .up
    mov edx, E_Z
    cmp byte [rcx + 2], 0
    jg .apply
.negate:
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movaps xmm0, xmm1
    jmp .apply
.up:
    mov edx, E_Y
.apply:
    addss xmm0, [rbx + rdx]
    movss [rbx + rdx], xmm0
.still:
    xor eax, eax
    mov [rbx + E_VX], eax
    mov [rbx + E_VY], eax
    mov [rbx + E_VZ], eax
    PROC_END

; join equal stacks lying next to item rbx into it
item_merge:
    PROC_BEGIN
    movzx ecx, word [rbx + IT_ID]
    call item_max_stack
    mov r15d, eax
    lea rsi, [entities]
    xor edi, edi
.next:
    cmp rsi, rbx
    je .skip
    mov eax, [rsi + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .skip
    cmp dword [rsi + E_TYPE], ET_ITEM
    jne .skip
    cmp dword [rsi + IT_FLY], 0
    jne .skip
    mov ax, [rsi + IT_ID]
    cmp ax, [rbx + IT_ID]
    jne .skip
    mov ax, [rsi + IT_DMG]
    cmp ax, [rbx + IT_DMG]
    jne .skip
    movss xmm0, [rsi + E_X]
    subss xmm0, [rbx + E_X]
    WITHIN it_merge_h, .skip
    movss xmm0, [rsi + E_Y]
    subss xmm0, [rbx + E_Y]
    WITHIN it_merge_v, .skip
    movss xmm0, [rsi + E_Z]
    subss xmm0, [rbx + E_Z]
    WITHIN it_merge_h, .skip
    movzx eax, byte [rsi + IT_COUNT]
    movzx ecx, byte [rbx + IT_COUNT]
    add eax, ecx
    cmp eax, r15d
    ja .skip
    mov [rbx + IT_COUNT], al
    mov eax, [rsi + E_AGE]           ; the younger delay and lifetime win
    cmp eax, [rbx + E_AGE]
    jge .age
    mov [rbx + E_AGE], eax
.age:
    mov rcx, rsi
    call entity_remove
.skip:
    add rsi, ENT_SIZE
    inc edi
    cmp edi, ENT_MAX
    jb .next
    PROC_END
