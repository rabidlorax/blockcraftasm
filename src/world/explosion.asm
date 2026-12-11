; Blockcraft ASM - explosions (TNT 4, creeper 3): blocks, drops, damage, push.
; Owner: P14 FIRETNT.
;
; explode(xmm1 x, xmm2 y, xmm3 z relative, ecx = power * 10, at most 80)
;   1352 rays leave the centre with strength power * 0.7 .. 1.3; every 0.3
;   blocks a ray loses 0.225, and in a block (resistance / 5 + 0.3) * 0.3
;   more. What a ray still reaches with strength left is destroyed: water and
;   lava stop rays, bedrock survives.
;   Entities and the player within 2 * power take
;       p = (1 - distance / (2 * power)) * part of their box seen from the centre
;       damage (p * p + p) / 2 * 16 * power + 1
;   and are pushed away by p blocks per tick. Then the blocks go: 30% drop,
;   TNT is primed with a 0.5 .. 1.5 s fuse.
; The caller removes whatever exploded (primed TNT, creeper) first.
;
; explosion_last_damage = what the player was dealt by the last blast (before
; armour and difficulty), explosion_blocks = blocks it destroyed.
%include "common.inc"
%include "entity/tntdata.inc"

global explode, explosion_last_damage, explosion_blocks

%define EX_DIM       32                  ; marked cells: -16 .. 15 around
%define EX_HALF      16
%define EX_CELLS     (EX_DIM * EX_DIM * EX_DIM)
%define EX_RAYS      16                  ; per edge of the cube of directions
%define EX_WALK      64                  ; cells a sight line may cross
%define EX_CHAIN_MIN 10                  ; fuse of a TNT set off by a blast
%define EX_CHAIN_VAR 20

section .rdata align=4
ex_zero:        dd 0.0
ex_one:         dd 1.0
ex_two:         dd 2.0
ex_half:        dd 0.5
ex_eight:       dd 8.0
ex_tenth:       dd 0.1
ex_max_size:    dd 8.0
ex_ray_k:       dd 0.13333334            ; 2 / 15
ex_base:        dd 0.7
ex_spread:      dd 0.6
ex_inv16:       dd 0.0000152587890625    ; 1 / 65536
ex_resist_k:    dd 0.2                   ; registry resistance -> blast units
ex_block_k:     dd 0.3
ex_step:        dd 0.3
ex_decay:       dd 0.225
ex_tiny:        dd 0.0001
ex_huge:        dd 1.0e30
ex_eye:         dd 1.62
ex_pw:          dd 0.3                   ; player half width
ex_pw2:         dd 0.6
ex_ph:          dd 1.8
ex_per_second:  dd 20.0                  ; player velocity is per second

section .bss
alignb 16
ex_grid:        resb EX_CELLS            ; 1 = reached by a ray
ex_c:           resd 3                   ; centre (relative)
ex_size:        resd 1
ex_size2:       resd 1                   ; 2 * size: reach on entities
ex_cell:        resd 3                   ; the centre's block (absolute)
ex_cause:       resd 1
; the thing being hurt
ex_ref:         resd 3                   ; point its distance is measured to
ex_min:         resd 3                   ; its box
ex_ext:         resd 3
ex_push:        resd 3                   ; out: velocity to add, per tick
ex_p:           resd 3                   ; sample point of a sight line
explosion_last_damage: resd 1
explosion_blocks:      resd 1

section .text

; floor([ex_c + off]) + origin into a register
%macro CENTRE_CELL 3                     ; reg, offset, origin or 0
    movss xmm0, [ex_c + %2]
    roundss xmm0, xmm0, 1
    cvttss2si %1, xmm0
    %ifnidn %3, 0
    add %1, [%3]
    %endif
%endmacro

explode:
    PROC_BEGIN
    movss [ex_c], xmm1
    movss [ex_c + 4], xmm2
    movss [ex_c + 8], xmm3
    mov dword [ex_cause], HURT_EXPLOSION
    cmp ecx, TNT_POWER
    je .cause
    mov dword [ex_cause], HURT_CREEPER
.cause:
    cvtsi2ss xmm0, ecx
    mulss xmm0, [ex_tenth]
    maxss xmm0, [ex_zero]
    minss xmm0, [ex_max_size]
    movss [ex_size], xmm0
    addss xmm0, xmm0
    movss [ex_size2], xmm0
    mov dword [explosion_last_damage], 0
    mov dword [explosion_blocks], 0
    xorps xmm0, xmm0
    comiss xmm0, [ex_size]
    jae .done
    CENTRE_CELL eax, 0, world_origin_x
    mov [ex_cell], eax
    CENTRE_CELL eax, 4, 0
    mov [ex_cell + 4], eax
    CENTRE_CELL eax, 8, world_origin_z
    mov [ex_cell + 8], eax
    lea rdi, [ex_grid]
    mov ecx, EX_CELLS / 8
    xor eax, eax
    rep stosq
    ; blocks are marked first and removed last: they still shield here
    call ex_rays
    call ex_entities
    call ex_player
    call ex_destroy
    mov ecx, S_EXPLODE
    movss xmm1, [ex_c]
    movss xmm2, [ex_c + 4]
    movss xmm3, [ex_c + 8]
    call sound_play
    mov ecx, PK_EXPLOSION
    movss xmm1, [ex_c]
    movss xmm2, [ex_c + 4]
    movss xmm3, [ex_c + 8]
    call particle_spawn
.done:
    PROC_END

; ================================================================ rays
ex_rays:
    PROC_BEGIN 32                    ; 0 direction, 12 position, 24 strength
    xor esi, esi
.i:
    xor edi, edi
.j:
    xor ebp, ebp
.k:
    ; only directions through the surface of the cube
    test esi, esi
    jz .ray
    cmp esi, EX_RAYS - 1
    je .ray
    test edi, edi
    jz .ray
    cmp edi, EX_RAYS - 1
    je .ray
    test ebp, ebp
    jz .ray
    cmp ebp, EX_RAYS - 1
    jne .next
.ray:
    cvtsi2ss xmm0, esi
    mulss xmm0, [ex_ray_k]
    subss xmm0, [ex_one]
    cvtsi2ss xmm1, edi
    mulss xmm1, [ex_ray_k]
    subss xmm1, [ex_one]
    cvtsi2ss xmm2, ebp
    mulss xmm2, [ex_ray_k]
    subss xmm2, [ex_one]
    movaps xmm3, xmm0
    mulss xmm3, xmm3
    movaps xmm4, xmm1
    mulss xmm4, xmm4
    addss xmm3, xmm4
    movaps xmm4, xmm2
    mulss xmm4, xmm4
    addss xmm3, xmm4
    sqrtss xmm3, xmm3
    divss xmm0, xmm3
    divss xmm1, xmm3
    divss xmm2, xmm3
    movss LV(0), xmm0
    movss LV(4), xmm1
    movss LV(8), xmm2
    mov ecx, 65536
    call fire_rand
    cvtsi2ss xmm0, eax
    mulss xmm0, [ex_inv16]
    mulss xmm0, [ex_spread]
    addss xmm0, [ex_base]
    mulss xmm0, [ex_size]
    movss LV(24), xmm0
    mov eax, [ex_c]
    mov LV(12), eax
    mov eax, [ex_c + 4]
    mov LV(16), eax
    mov eax, [ex_c + 8]
    mov LV(20), eax
.step:
    movss xmm0, LV(24)
    comiss xmm0, [ex_zero]
    jbe .next
    movss xmm0, LV(12)
    roundss xmm0, xmm0, 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    movss xmm0, LV(16)
    roundss xmm0, xmm0, 1
    cvttss2si r13d, xmm0
    movss xmm0, LV(20)
    roundss xmm0, xmm0, 1
    cvttss2si r14d, xmm0
    add r14d, [world_origin_z]
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    test eax, eax
    jz .advance
    BLK_ROW rax, rax
    movss xmm0, [rax + BR_RESIST]
    mulss xmm0, [ex_resist_k]
    addss xmm0, [ex_block_k]
    mulss xmm0, [ex_step]
    movss xmm1, LV(24)
    subss xmm1, xmm0
    movss LV(24), xmm1
    comiss xmm1, [ex_zero]
    jbe .next
    mov eax, r12d
    sub eax, [ex_cell]
    add eax, EX_HALF
    cmp eax, EX_DIM
    jae .advance
    mov ecx, r13d
    sub ecx, [ex_cell + 4]
    add ecx, EX_HALF
    cmp ecx, EX_DIM
    jae .advance
    mov edx, r14d
    sub edx, [ex_cell + 8]
    add edx, EX_HALF
    cmp edx, EX_DIM
    jae .advance
    shl ecx, 10
    shl edx, 5
    or eax, ecx
    or eax, edx
    lea rcx, [ex_grid]
    mov byte [rcx + rax], 1
.advance:
%assign k 0
%rep 3
    movss xmm0, LV(k)
    mulss xmm0, [ex_step]
    addss xmm0, LV(12 + k)
    movss LV(12 + k), xmm0
%assign k k + 4
%endrep
    movss xmm0, LV(24)
    subss xmm0, [ex_decay]
    movss LV(24), xmm0
    jmp .step
.next:
    inc ebp
    cmp ebp, EX_RAYS
    jb .k
    inc edi
    cmp edi, EX_RAYS
    jb .j
    inc esi
    cmp esi, EX_RAYS
    jb .i
    PROC_END

; ================================================================ damage
; is the point ex_p in sight of the centre? eax = 1 if no solid block is
; between them
ex_clear:
    PROC_BEGIN 64                    ; 0 cell, 12 end, 24 step, 36 tmax, 48 tdelta
    xor ebx, ebx
.axis:
    lea rax, [ex_p]
    movss xmm0, [rax + rbx * 4]      ; from
    lea rax, [ex_c]
    movss xmm1, [rax + rbx * 4]      ; to
    movaps xmm2, xmm0
    roundss xmm2, xmm2, 1
    cvttss2si eax, xmm2
    mov LV(rbx * 4), eax
    movaps xmm3, xmm1
    roundss xmm3, xmm3, 1
    cvttss2si eax, xmm3
    mov LV(12 + rbx * 4), eax
    subss xmm1, xmm0                 ; delta
    xorps xmm4, xmm4
    comiss xmm1, xmm4
    ja .up
    jb .down
    mov dword LV(24 + rbx * 4), 0
    mov eax, [ex_huge]
    mov LV(36 + rbx * 4), eax
    mov LV(48 + rbx * 4), eax
    jmp .next_axis
.up:
    mov dword LV(24 + rbx * 4), 1
    addss xmm2, [ex_one]
    subss xmm2, xmm0                 ; to the next face
    jmp .rate
.down:
    mov dword LV(24 + rbx * 4), -1
    subss xmm4, xmm1
    movaps xmm1, xmm4                ; |delta|
    movaps xmm5, xmm0
    subss xmm5, xmm2
    movaps xmm2, xmm5
.rate:
    divss xmm2, xmm1
    movss LV(36 + rbx * 4), xmm2
    movss xmm2, [ex_one]
    divss xmm2, xmm1
    movss LV(48 + rbx * 4), xmm2
.next_axis:
    inc ebx
    cmp ebx, 3
    jb .axis
    mov esi, EX_WALK
.walk:
    mov ecx, LV(0)
    add ecx, [world_origin_x]
    mov edx, LV(4)
    mov r8d, LV(8)
    add r8d, [world_origin_z]
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_SOLID
    jnz .blocked
    mov eax, LV(0)
    cmp eax, LV(12)
    jne .on
    mov eax, LV(4)
    cmp eax, LV(16)
    jne .on
    mov eax, LV(8)
    cmp eax, LV(20)
    je .seen
.on:
    xor ebx, ebx                     ; the axis whose face comes first
    movss xmm0, LV(36)
    movss xmm1, LV(40)
    comiss xmm1, xmm0
    jae .not_y
    movaps xmm0, xmm1
    mov ebx, 1
.not_y:
    movss xmm1, LV(44)
    comiss xmm1, xmm0
    jae .not_z
    movaps xmm0, xmm1
    mov ebx, 2
.not_z:
    comiss xmm0, [ex_one]
    ja .seen
    mov eax, LV(24 + rbx * 4)
    add LV(rbx * 4), eax
    movss xmm0, LV(36 + rbx * 4)
    addss xmm0, LV(48 + rbx * 4)
    movss LV(36 + rbx * 4), xmm0
    dec esi
    jnz .walk
.seen:
    mov eax, 1
    jmp .done
.blocked:
    xor eax, eax
.done:
    PROC_END

; xmm0 = part of the box ex_min / ex_ext in sight of the centre (sample
; points every 1 / (2 * side + 1) of each side)
ex_visibility:
    PROC_BEGIN 32                    ; 0 counts, 12 spacing (part of a side)
    xor ebx, ebx
.axis:
    lea rax, [ex_ext]
    movss xmm0, [rax + rbx * 4]
    addss xmm0, xmm0
    addss xmm0, [ex_one]
    cvttss2si eax, xmm0
    inc eax
    mov LV(rbx * 4), eax
    movss xmm1, [ex_one]
    divss xmm1, xmm0
    movss LV(12 + rbx * 4), xmm1
    inc ebx
    cmp ebx, 3
    jb .axis
    xor r12d, r12d                   ; seen
    xor r13d, r13d                   ; tried
    xor esi, esi
.x:
    xor edi, edi
.y:
    xor ebp, ebp
.z:
%macro SAMPLE 2                          ; axis offset, counter
    cvtsi2ss xmm0, %2
    mulss xmm0, LV(12 + %1)
    mulss xmm0, [ex_ext + %1]
    addss xmm0, [ex_min + %1]
    movss [ex_p + %1], xmm0
%endmacro
    SAMPLE 0, esi
    SAMPLE 4, edi
    SAMPLE 8, ebp
    call ex_clear
    add r12d, eax
    inc r13d
    inc ebp
    cmp ebp, LV(8)
    jb .z
    inc edi
    cmp edi, LV(4)
    jb .y
    inc esi
    cmp esi, LV(0)
    jb .x
    cvtsi2ss xmm0, r12d
    cvtsi2ss xmm1, r13d
    divss xmm0, xmm1
    PROC_END

; the thing in ex_ref / ex_min / ex_ext: eax = damage (0 = out of reach),
; ex_push = velocity to add
ex_target:
    PROC_BEGIN 32                    ; 0 offset, 12 length, 16 closeness
    movss xmm0, [ex_ref]
    subss xmm0, [ex_c]
    movss LV(0), xmm0
    mulss xmm0, xmm0
    movss xmm1, [ex_ref + 4]
    subss xmm1, [ex_c + 4]
    movss LV(4), xmm1
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, [ex_ref + 8]
    subss xmm1, [ex_c + 8]
    movss LV(8), xmm1
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    movss LV(12), xmm0
    divss xmm0, [ex_size2]
    movss xmm1, [ex_one]
    subss xmm1, xmm0
    movss LV(16), xmm1               ; 1 - d
    comiss xmm1, [ex_zero]
    jb .miss
    call ex_visibility
    mulss xmm0, LV(16)               ; p
    movss xmm1, xmm0
    mulss xmm1, xmm1
    addss xmm1, xmm0
    mulss xmm1, [ex_half]
    mulss xmm1, [ex_eight]
    mulss xmm1, [ex_size2]
    addss xmm1, [ex_one]
    cvttss2si eax, xmm1
    movss xmm2, LV(12)
    comiss xmm2, [ex_tiny]
    jbe .upwards
    divss xmm0, xmm2                 ; p / length
%assign k 0
%rep 3
    movss xmm1, LV(k)
    mulss xmm1, xmm0
    movss [ex_push + k], xmm1
%assign k k + 4
%endrep
    jmp .done
.upwards:
    mov dword [ex_push], 0
    movss [ex_push + 4], xmm0
    mov dword [ex_push + 8], 0
    jmp .done
.miss:
    xor eax, eax
.done:
    PROC_END

; hurt and push the entities. Primed TNT and items are measured at their
; middle, everything else at its feet
ex_entities:
    PROC_BEGIN
    lea rbx, [entities]
    mov esi, ENT_MAX
.next:
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .skip
    cmp dword [rbx + E_TYPE], NUM_ENT_TYPES
    jae .skip
    movss xmm0, [rbx + E_HW]
    movss xmm1, [rbx + E_X]
    movss [ex_ref], xmm1
    subss xmm1, xmm0
    movss [ex_min], xmm1
    movss xmm1, [rbx + E_Z]
    movss [ex_ref + 8], xmm1
    subss xmm1, xmm0
    movss [ex_min + 8], xmm1
    addss xmm0, xmm0
    movss [ex_ext], xmm0
    movss [ex_ext + 8], xmm0
    movss xmm0, [rbx + E_H]
    movss [ex_ext + 4], xmm0
    movss xmm1, [rbx + E_Y]
    movss [ex_min + 4], xmm1
    cmp dword [rbx + E_TYPE], ET_TNT
    je .middle
    cmp dword [rbx + E_TYPE], ET_ITEM
    jne .feet
.middle:
    mulss xmm0, [ex_half]
    addss xmm1, xmm0
.feet:
    movss [ex_ref + 4], xmm1
    call ex_target
    test eax, eax
    jz .skip
    mov edi, eax
    mov eax, [rbx + E_TYPE]
    ETY_ROW rax, rax
    mov rax, [rax + ETY_HURT]
    test rax, rax
    jz .push
    mov rcx, rbx
    mov edx, edi
    xor r8d, r8d
    call rax
.push:
    cmp dword [rbx + E_TYPE], ET_PAINTING
    je .skip
%assign k 0
%rep 3
    movss xmm0, [rbx + E_VX + k]
    addss xmm0, [ex_push + k]
    movss [rbx + E_VX + k], xmm0
%assign k k + 4
%endrep
.skip:
    add rbx, ENT_SIZE
    dec esi
    jnz .next
    PROC_END

ex_player:
    PROC_BEGIN
    cmp dword [p_dead], 0
    jne .done
    movss xmm0, [player_x]
    movss [ex_ref], xmm0
    subss xmm0, [ex_pw]
    movss [ex_min], xmm0
    movss xmm0, [player_y]
    movss [ex_min + 4], xmm0
    addss xmm0, [ex_eye]
    movss [ex_ref + 4], xmm0
    movss xmm0, [player_z]
    movss [ex_ref + 8], xmm0
    subss xmm0, [ex_pw]
    movss [ex_min + 8], xmm0
    mov eax, [ex_pw2]
    mov [ex_ext], eax
    mov [ex_ext + 8], eax
    mov eax, [ex_ph]
    mov [ex_ext + 4], eax
    call ex_target
    test eax, eax
    jz .done
    mov [explosion_last_damage], eax
%assign k 0
%rep 3
    movss xmm0, [ex_push + k]
    mulss xmm0, [ex_per_second]
    addss xmm0, [vel_x + k]
    movss [vel_x + k], xmm0
%assign k k + 4
%endrep
    mov ecx, eax
    mov edx, [ex_cause]
    call player_hurt
.done:
    PROC_END

; ================================================================ blocks
; remove what the rays reached, from the top down (so that plants and sand go
; before what holds them)
ex_destroy:
    PROC_BEGIN
    mov esi, EX_CELLS - 1
.next:
    lea rax, [ex_grid]
    cmp byte [rax + rsi], 0
    je .skip
    mov r12d, esi
    and r12d, EX_DIM - 1
    sub r12d, EX_HALF
    add r12d, [ex_cell]
    mov r13d, esi
    shr r13d, 10
    sub r13d, EX_HALF
    add r13d, [ex_cell + 4]
    mov r14d, esi
    shr r14d, 5
    and r14d, EX_DIM - 1
    sub r14d, EX_HALF
    add r14d, [ex_cell + 8]
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    test eax, eax
    jz .skip                         ; already fell or popped off
    mov ebx, eax
    inc dword [explosion_blocks]
    cmp ebx, B_TNT
    jne .other
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    xor r9d, r9d
    call set_block
    mov ecx, EX_CHAIN_VAR
    call fire_rand
    lea r9d, [rax + EX_CHAIN_MIN]
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call tnt_spawn
    jmp .skip
.other:
    mov ecx, 100
    call fire_rand
    cmp eax, 30
    jae .remove
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_data
    shl eax, 8
    mov r9d, ebx
    or r9d, eax
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call blockticks_drop_block
.remove:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    xor r9d, r9d
    call set_block
    ; a grey puff on some of the places
    mov ecx, 8
    call fire_rand
    test eax, eax
    jnz .skip
    mov eax, r12d
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    addss xmm1, [ex_half]
    cvtsi2ss xmm2, r13d
    addss xmm2, [ex_half]
    mov eax, r14d
    sub eax, [world_origin_z]
    cvtsi2ss xmm3, eax
    addss xmm3, [ex_half]
    mov ecx, PK_PUFF
    call particle_spawn
.skip:
    dec esi
    jns .next
    PROC_END
