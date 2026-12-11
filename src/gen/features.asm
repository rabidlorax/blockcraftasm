; Blockcraft ASM - ore veins and population. Owner: P01 GEN.
;
; gen_ores(rcx = chunk buffer, edx = cx, r8d = cz): WORKER thread (rules in
;   terrain.asm). Veins of coal, iron, gold and diamond and pockets of dirt
;   and gravel, replacing stone. A vein belongs to the chunk it starts in and
;   may cross into the next, so the 3 x 3 chunks around are replayed. Where
;   veins start depends only on the chunk, not on the world seed (as in the
;   target version).
;
; Fixed hook: gen_populate(ecx = cx, edx = cz)
;   Main thread. Chunks (cx, cz), (cx+1, cz), (cx, cz+1), (cx+1, cz+1) are
;   loaded. Trees, flower and mushroom patches and springs whose origin lies
;   in the 16 x 16 area starting at block (cx*16 + 8, cz*16 + 8); they reach
;   at most 8 blocks beyond it. Writes with world_set_raw (the caller
;   relights the area); springs also get a scheduled tick so they flow.
%include "common.inc"

global gen_ores, gen_populate

%define GOLD          0x9E3779B9
%define SPRING_WATER_DELAY 5
%define SPRING_LAVA_DELAY  30

; context (rbp) of both entry points
%define FC_RNG        0
%define FC_X0         4                  ; population area
%define FC_Z0         8

; vein table row
%define OR_BLOCK      0
%define OR_COUNT      4                  ; veins per chunk
%define OR_SIZE       8                  ; blocks along the vein
%define OR_YMAX       12                 ; ore only below this y
%define OR_ROW        16

section .rdata align=16
ore_table:
    dd B_DIRT,        20, 32, 128
    dd B_GRAVEL,      10, 32, 128
    dd B_COAL_ORE,    20, 16, 128
    dd B_IRON_ORE,    20,  8,  64
    dd B_GOLD_ORE,     2,  8,  32
    dd B_DIAMOND_ORE,  1,  7,  16
%define ORE_KINDS 6

oct_forest:
    dd 2
    dd 65536 / 176, 0, 101
    dd 1.0
    dd 65536 / 72, 0, 102
    dd 0.4

f_ft_inv24:    dd 0.000000059604645
f_ft_half:     dd 0.5
f_ft_one:      dd 1.0
f_ft_two:      dd 2.0
f_ft_three:    dd 3.0
f_ft_four:     dd 4.0
f_ft_five:     dd 5.0
f_ft_eighth:   dd 0.125
f_ft_16th:     dd 0.0625
f_ft_pi:       dd 3.14159265
f_ft_hpi:      dd 1.57079633
f_ft_woods:    dd 18.0
; x, z of a cell and its four neighbours
shade_columns: db 0, 0,  -1, 0,  1, 0,  0, -1,  0, 1

section .text

; ---------------------------------------------------------------- random
; state at [rbp + FC_RNG]. eax = next value. leaf: eax edx
feat_rand:
    mov eax, [rbp + FC_RNG]
    add eax, GOLD
    mov [rbp + FC_RNG], eax
    jmp gen_mix

; xmm0 = [0, 1). leaf: eax edx xmm0
feat_randf:
    sub rsp, 8
    call feat_rand
    add rsp, 8
    shr eax, 8
    cvtsi2ss xmm0, eax
    mulss xmm0, [f_ft_inv24]
    ret

; eax = [0, ecx). leaf: eax ecx edx
feat_range:
    sub rsp, 8
    call feat_rand
    add rsp, 8
    mov edx, ecx
    imul rax, rdx
    shr rax, 32
    ret

%macro RANGE 1
    mov ecx, %1
    call feat_range
%endmacro

; ================================================================ ore veins
gen_ores:
    PROC_BEGIN 128                   ; 0 context, 16 cx, 20 cz, 24 dx, 28 dz,
%define O_CX     LV(16)                  ; 32 i, 36 x, 40 y, 44 z, 48 x1,
%define O_CZ     LV(20)                  ; 52 y1, 56 z1, 60 x2, 64 y2, 68 z2,
%define O_DX     LV(24)                  ; 72 r, 76 px, 80 py, 84 pz, 88 t,
%define O_DZ     LV(28)                  ; 92 step, 96 reach, 100 ymax,
%define O_I      LV(32)                  ; 104 block
%define O_X      LV(36)
%define O_Y      LV(40)
%define O_Z      LV(44)
%define O_X1     LV(48)
%define O_Y1     LV(52)
%define O_Z1     LV(56)
%define O_X2     LV(60)
%define O_Y2     LV(64)
%define O_Z2     LV(68)
%define O_R      LV(72)
%define O_PX     LV(76)
%define O_PY     LV(80)
%define O_PZ     LV(84)
%define O_T      LV(88)
%define O_STEP   LV(92)
%define O_REACH  LV(96)
%define O_YMAX   LV(100)
%define O_BLOCK  LV(104)
    lea rbp, LV(0)
    lea rsi, [rcx + CB_BLOCKS]
    mov O_CX, edx
    mov O_CZ, r8d
    lea rdi, [ore_table]
    xor ebx, ebx                     ; kind
.kind:
    mov dword O_DZ, -1
.dz:
    mov dword O_DX, -1
.dx:
    mov dword O_I, 0
.vein:
    ; the vein's own seed: start chunk, kind, number (no world seed)
    mov eax, O_CX
    add eax, O_DX
    imul eax, eax, 0x1F123BB5
    mov ecx, O_CZ
    add ecx, O_DZ
    imul ecx, ecx, 0x5F356495
    add eax, ecx
    imul ecx, ebx, 0x2545F491
    add eax, ecx
    imul ecx, dword O_I, 0x27D4EB2D
    add eax, ecx
    call gen_mix
    mov [rbp + FC_RNG], eax

    mov eax, [rdi + OR_BLOCK]
    mov O_BLOCK, eax
    mov eax, [rdi + OR_YMAX]
    mov O_YMAX, eax
    mov eax, [rdi + OR_SIZE]
    mov ecx, eax
    shr eax, 3
    shr ecx, 4
    lea eax, [rax + rcx + 2]
    mov O_REACH, eax
    RANGE 16
    mov ecx, O_DX
    shl ecx, 4
    add eax, ecx
    mov O_X, eax
    RANGE dword [rdi + OR_YMAX]
    mov O_Y, eax
    RANGE 16
    mov ecx, O_DZ
    shl ecx, 4
    add eax, ecx
    mov O_Z, eax
    ; does it come near this chunk at all?
    mov eax, O_X
    mov ecx, eax
    add eax, O_REACH
    js .next_vein
    sub ecx, O_REACH
    cmp ecx, 16
    jge .next_vein
    mov eax, O_Z
    mov ecx, eax
    add eax, O_REACH
    js .next_vein
    sub ecx, O_REACH
    cmp ecx, 16
    jge .next_vein

    ; a short segment at a random angle
    call feat_randf
    mulss xmm0, [f_ft_pi]
    movss O_T, xmm0
    call gen_sin
    cvtsi2ss xmm1, dword [rdi + OR_SIZE]
    mulss xmm1, [f_ft_eighth]
    mulss xmm0, xmm1
    cvtsi2ss xmm2, dword O_X
    movaps xmm3, xmm2
    addss xmm2, xmm0
    subss xmm3, xmm0
    movss O_X1, xmm2
    movss O_X2, xmm3
    movss xmm0, O_T
    addss xmm0, [f_ft_hpi]
    call gen_sin
    cvtsi2ss xmm1, dword [rdi + OR_SIZE]
    mulss xmm1, [f_ft_eighth]
    mulss xmm0, xmm1
    cvtsi2ss xmm2, dword O_Z
    movaps xmm3, xmm2
    addss xmm2, xmm0
    subss xmm3, xmm0
    movss O_Z1, xmm2
    movss O_Z2, xmm3
    RANGE 3
    add eax, O_Y
    dec eax
    cvtsi2ss xmm0, eax
    movss O_Y1, xmm0
    RANGE 3
    add eax, O_Y
    dec eax
    cvtsi2ss xmm0, eax
    movss O_Y2, xmm0

    mov dword O_STEP, 0
.step:
    cvtsi2ss xmm0, dword O_STEP
    cvtsi2ss xmm1, dword [rdi + OR_SIZE]
    divss xmm0, xmm1
    movss O_T, xmm0
%macro ALONG 3                           ; from, to, result
    movss xmm0, %2
    subss xmm0, %1
    mulss xmm0, O_T
    addss xmm0, %1
    movss %3, xmm0
%endmacro
    ALONG O_X1, O_X2, O_PX
    ALONG O_Y1, O_Y2, O_PY
    ALONG O_Z1, O_Z2, O_PZ
    ; radius: thickest in the middle, a random amount
    movss xmm0, O_T
    mulss xmm0, [f_ft_pi]
    call gen_sin
    addss xmm0, [f_ft_one]
    movss O_R, xmm0
    call feat_randf
    cvtsi2ss xmm1, dword [rdi + OR_SIZE]
    mulss xmm1, [f_ft_16th]
    mulss xmm0, xmm1
    mulss xmm0, O_R
    mulss xmm0, [f_ft_half]
    addss xmm0, [f_ft_half]
    movss O_R, xmm0

    ; bounds in the chunk: r12 x, r13 y, r14 z (end in r8, r9, r10)
%macro SPAN 5                            ; centre, low limit, high limit, first, end
    movss xmm0, %1
    subss xmm0, O_R
    roundss xmm0, xmm0, 1
    cvttss2si %4, xmm0
    mov eax, %2
    cmp %4, eax
    cmovl %4, eax
    movss xmm0, %1
    addss xmm0, O_R
    roundss xmm0, xmm0, 1
    cvttss2si %5, xmm0
    inc %5
    mov eax, %3
    cmp %5, eax
    cmovg %5, eax
    cmp %4, %5
    jge .next_step
%endmacro
    SPAN O_PX, 0, 16, r12d, r8d
    SPAN O_PY, 1, O_YMAX, r13d, r9d
    SPAN O_PZ, 0, 16, r14d, r10d
    movss xmm5, O_R
    mulss xmm5, xmm5
.yc:
    cvtsi2ss xmm0, r13d
    addss xmm0, [f_ft_half]
    subss xmm0, O_PY
    mulss xmm0, xmm0
    mov r11d, r14d
.zc:
    cvtsi2ss xmm1, r11d
    addss xmm1, [f_ft_half]
    subss xmm1, O_PZ
    mulss xmm1, xmm1
    addss xmm1, xmm0
    mov eax, r13d
    shl eax, 8
    mov ecx, r11d
    shl ecx, 4
    or eax, ecx
    mov edx, r12d
.xc:
    cvtsi2ss xmm2, edx
    addss xmm2, [f_ft_half]
    subss xmm2, O_PX
    mulss xmm2, xmm2
    addss xmm2, xmm1
    comiss xmm2, xmm5
    jae .xnext
    mov ecx, eax
    or ecx, edx
    cmp byte [rsi + rcx], B_STONE
    jne .xnext
    mov r15d, O_BLOCK
    mov [rsi + rcx], r15b
.xnext:
    inc edx
    cmp edx, r8d
    jl .xc
    inc r11d
    cmp r11d, r10d
    jl .zc
    inc r13d
    cmp r13d, r9d
    jl .yc
.next_step:
    inc dword O_STEP
    mov eax, O_STEP
    cmp eax, [rdi + OR_SIZE]
    jle .step

.next_vein:
    inc dword O_I
    mov eax, O_I
    cmp eax, [rdi + OR_COUNT]
    jb .vein
    inc dword O_DX
    cmp dword O_DX, 1
    jle .dx
    inc dword O_DZ
    cmp dword O_DZ, 1
    jle .dz
    add rdi, OR_ROW
    inc ebx
    cmp ebx, ORE_KINDS
    jb .kind
    PROC_END

; ================================================================ trees
; a small tree on the surface of column (ecx = x, edx = z), if there is soil
; and room. rbp = context
pop_tree:
    PROC_BEGIN 48                    ; 0 x, 4 z, 8 base y, 12 height, 16 yy,
%define TR_X   LV(0)                     ; 20 radius, 24 dx, 28 dz
%define TR_Z   LV(4)
%define TR_Y   LV(8)
%define TR_H   LV(12)
%define TR_YY  LV(16)
%define TR_RAD LV(20)
%define TR_DX  LV(24)
%define TR_DZ  LV(28)
    mov TR_X, ecx
    mov TR_Z, edx
    mov r8d, edx
    call world_top_block
    cmp edx, B_GRASS
    je .soil
    cmp edx, B_DIRT
    jne .done
.soil:
    inc eax
    mov TR_Y, eax
    RANGE 3
    add eax, 4
    mov TR_H, eax
    add eax, TR_Y
    cmp eax, WORLD_H - 1
    jge .done

%macro CELL 0                            ; ecx, edx, r8d = x+dx, yy, z+dz
    mov ecx, TR_X
    add ecx, TR_DX
    mov edx, TR_YY
    mov r8d, TR_Z
    add r8d, TR_DZ
%endmacro
    ; room: nothing but air and leaves where the tree will be
    mov eax, TR_Y
    mov TR_YY, eax
.check_layer:
    mov eax, TR_YY
    mov ecx, 0
    sub eax, TR_Y
    jz .have_check
    mov ecx, 1
    inc eax
    cmp eax, TR_H
    jl .have_check
    mov ecx, 2
.have_check:
    mov TR_RAD, ecx
    neg ecx
    mov TR_DX, ecx
.check_dx:
    mov eax, TR_RAD
    neg eax
    mov TR_DZ, eax
.check_dz:
    CELL
    call get_block
    test eax, eax
    jz .free
    cmp eax, B_LEAVES
    jne .done
.free:
    inc dword TR_DZ
    mov eax, TR_DZ
    cmp eax, TR_RAD
    jle .check_dz
    inc dword TR_DX
    mov eax, TR_DX
    cmp eax, TR_RAD
    jle .check_dx
    inc dword TR_YY
    mov eax, TR_Y
    add eax, TR_H
    inc eax
    cmp TR_YY, eax
    jle .check_layer

    ; crown: two layers of radius 2, two of radius 1, ragged corners
    mov eax, TR_Y
    add eax, TR_H
    sub eax, 3
    mov TR_YY, eax
.crown:
    mov eax, TR_Y
    add eax, TR_H
    sub eax, TR_YY                   ; 3 .. 0 below the top
    mov ecx, 1
    cmp eax, 2
    jl .have_crown
    mov ecx, 2
.have_crown:
    mov TR_RAD, ecx
    neg ecx
    mov TR_DX, ecx
.crown_dx:
    mov eax, TR_RAD
    neg eax
    mov TR_DZ, eax
.crown_dz:
    mov eax, TR_DX
    mov ecx, eax
    neg eax
    cmovs eax, ecx
    cmp eax, TR_RAD
    jne .leaf
    mov eax, TR_DZ
    mov ecx, eax
    neg eax
    cmovs eax, ecx
    cmp eax, TR_RAD
    jne .leaf
    mov eax, TR_Y                    ; a corner: never on the top layer
    add eax, TR_H
    cmp eax, TR_YY
    je .no_leaf
    RANGE 2
    test eax, eax
    jz .no_leaf
.leaf:
    CELL
    call get_block
    test eax, eax
    jnz .no_leaf
    CELL
    mov r9d, B_LEAVES
    call world_set_raw
.no_leaf:
    inc dword TR_DZ
    mov eax, TR_DZ
    cmp eax, TR_RAD
    jle .crown_dz
    inc dword TR_DX
    mov eax, TR_DX
    cmp eax, TR_RAD
    jle .crown_dx
    inc dword TR_YY
    mov eax, TR_Y
    add eax, TR_H
    cmp TR_YY, eax
    jle .crown

    ; trunk and the dirt under it
    xor ebx, ebx
.trunk:
    mov ecx, TR_X
    mov edx, TR_Y
    add edx, ebx
    mov r8d, TR_Z
    mov r9d, B_LOG
    call world_set_raw
    inc ebx
    cmp ebx, TR_H
    jl .trunk
    mov ecx, TR_X
    mov edx, TR_Y
    dec edx
    mov r8d, TR_Z
    mov r9d, B_DIRT
    call world_set_raw
.done:
    PROC_END

; the area's trees: a few in the open, many where the forest noise is high
pop_trees:
    PROC_BEGIN 16
    mov ecx, [rbp + FC_X0]
    add ecx, 8
    mov edx, [rbp + FC_Z0]
    add edx, 8
    lea r9, [oct_forest]
    call gen_fbm2
    mulss xmm0, [f_ft_woods]
    movss LV(0), xmm0
    call feat_randf
    mulss xmm0, [f_ft_four]
    addss xmm0, LV(0)
    addss xmm0, [f_ft_five]
    divss xmm0, [f_ft_three]
    cvttss2si ebx, xmm0
    xor eax, eax
    test ebx, ebx
    cmovs ebx, eax
    mov eax, 10
    cmp ebx, eax
    cmovg ebx, eax
    RANGE 10
    test eax, eax
    jnz .grow
    inc ebx
.grow:
    test ebx, ebx
    jz .done
    RANGE 16
    mov esi, eax
    add esi, [rbp + FC_X0]
    RANGE 16
    mov edx, eax
    add edx, [rbp + FC_Z0]
    mov ecx, esi
    call pop_tree
    dec ebx
    jmp .grow
.done:
    PROC_END

; ================================================================ plants
; eax = y of the ground (not leaves, logs or plants) in column
; (ecx = x, r8d = z), or -1
ground_y:
    PROC_BEGIN
    mov esi, ecx
    mov edi, r8d
    mov ebx, WORLD_H - 1
.down:
    mov ecx, esi
    mov edx, ebx
    mov r8d, edi
    call get_block
    test eax, eax
    jz .lower
    cmp eax, B_LEAVES
    je .lower
    cmp eax, B_LOG
    je .lower
    cmp eax, B_DANDELION
    jb .found
    cmp eax, B_MUSH_RED
    ja .found
.lower:
    dec ebx
    jns .down
.found:
    mov eax, ebx
    PROC_END

; plant block r9d at (ecx, edx, r8d) if the place suits it
try_plant:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    lea eax, [rdx - 1]
    cmp eax, WORLD_H - 2
    jae .done
    call get_block
    test eax, eax
    jnz .done
    mov ecx, r12d
    lea edx, [r13 - 1]
    mov r8d, r14d
    call get_block
    mov ebx, eax                     ; the block underneath
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_light
    mov esi, eax
    and esi, 15                      ; block light
    shr eax, 4                       ; sky light
    cmp r15d, B_ROSE
    ja .mushroom
    ; flowers: soil and light
    cmp ebx, B_GRASS
    je .soil
    cmp ebx, B_DIRT
    jne .done
.soil:
    cmp eax, 8
    jb .done
    jmp .plant
.mushroom:
    cmp ebx, B_STONE
    je .firm
    cmp ebx, B_DIRT
    je .firm
    cmp ebx, B_GRASS
    je .firm
    cmp ebx, B_GRAVEL
    jne .done
.firm:
    ; a mushroom stays only in light 13 or less (BLOCKTICKS)
    cmp esi, 13
    ja .done                         ; beside lava
    cmp eax, 7                       ; dark already: a cave
    jbe .plant
    ; the stored sky light is from before this population (new trees are not
    ; in it), so look at the blocks: with the cell and its four neighbours all
    ; under cover none of them has sky light 15, so this one has 13 at most
    xor esi, esi                     ; column
.column:
    mov edi, r13d                    ; y
.up:
    lea rax, [shade_columns]
    movsx ecx, byte [rax + rsi * 2]
    add ecx, r12d
    movsx r8d, byte [rax + rsi * 2 + 1]
    add r8d, r14d
    mov edx, edi
    call get_block
    lea rcx, [blk_opacity]
    cmp byte [rcx + rax], 0
    jne .covered
    inc edi
    cmp edi, WORLD_H
    jb .up
    jmp .done                        ; open to the sky
.covered:
    inc esi
    cmp esi, 5
    jb .column
.plant:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, r15d
    call world_set_raw
.done:
    PROC_END

; a patch of plant r9d around (ecx, edx, r8d): 40 tries nearby
pop_patch:
    PROC_BEGIN 16                    ; 0 x
    mov LV(0), ecx
    mov r12d, edx
    mov r13d, r8d
    mov r14d, r9d
    mov ebx, 40
%macro SCATTER 2                         ; centre, spread -> eax
    RANGE %2
    mov esi, eax
    RANGE %2
    sub esi, eax
    add esi, %1
    mov eax, esi
%endmacro
.try:
    SCATTER LV(0), 8
    mov edi, eax                     ; x
    SCATTER r12d, 4
    mov r15d, eax                    ; y
    SCATTER r13d, 8
    mov r8d, eax
    mov ecx, edi
    mov edx, r15d
    mov r9d, r14d
    call try_plant
    dec ebx
    jnz .try
    PROC_END

; a patch of r9d on the ground at a random spot of the area
patch_on_ground:
    PROC_BEGIN
    mov r12d, r9d
    RANGE 16
    mov esi, eax
    add esi, [rbp + FC_X0]
    RANGE 16
    mov edi, eax
    add edi, [rbp + FC_Z0]
    mov ecx, esi
    mov r8d, edi
    call ground_y
    test eax, eax
    js .done
    lea edx, [rax + 1]
    mov ecx, esi
    mov r8d, edi
    mov r9d, r12d
    call pop_patch
.done:
    PROC_END

; a patch of r9d on a cave floor, if one of a few probes finds a cave
patch_in_cave:
    PROC_BEGIN
    mov r12d, r9d
    mov r13d, 10                     ; probes
.probe:
    RANGE 16
    mov esi, eax
    add esi, [rbp + FC_X0]
    RANGE 16
    mov edi, eax
    add edi, [rbp + FC_Z0]
    RANGE 48
    lea ebx, [rax + 14]              ; y
    mov r14d, 16                     ; look this far down
.down:
    mov ecx, esi
    mov edx, ebx
    mov r8d, edi
    call get_block
    test eax, eax
    jnz .solid
    mov ecx, esi
    lea edx, [rbx - 1]
    mov r8d, edi
    call get_block
    cmp eax, B_STONE
    je .floor
    cmp eax, B_DIRT
    je .floor
    cmp eax, B_GRAVEL
    jne .solid
.floor:
    mov ecx, esi
    mov edx, ebx
    mov r8d, edi
    call get_light
    shr eax, 4
    cmp eax, 7
    ja .next_probe                   ; open to the sky: not a cave
    mov ecx, esi
    mov edx, ebx
    mov r8d, edi
    mov r9d, r12d
    call pop_patch
    jmp .done
.solid:
    dec ebx
    dec r14d
    jnz .down
.next_probe:
    dec r13d
    jnz .probe
.done:
    PROC_END

%macro CHANCE 3                          ; one in %1: routine %2 with block %3
    RANGE %1
    test eax, eax
    jnz %%no
    mov r9d, %3
    call %2
%%no:
%endmacro

pop_plants:
    PROC_BEGIN
    CHANCE 2, patch_on_ground, B_DANDELION
    CHANCE 6, patch_on_ground, B_DANDELION
    CHANCE 4, patch_on_ground, B_ROSE
    CHANCE 3, patch_in_cave, B_MUSH_BROWN
    CHANCE 5, patch_in_cave, B_MUSH_RED
    CHANCE 6, patch_on_ground, B_MUSH_BROWN
    CHANCE 12, patch_on_ground, B_MUSH_RED
    PROC_END

; ================================================================ springs
; eax = 1 for blocks a spring can sit in (ebx = 1: out in the open)
%macro ROCK 0
    cmp eax, B_STONE
    je %%yes
    test ebx, ebx
    jz %%no
    cmp eax, B_DIRT
    je %%yes
    cmp eax, B_GRASS
    je %%yes
%%no:
    xor eax, eax
    jmp %%done
%%yes:
    mov eax, 1
%%done:
%endmacro

; a spring of r9d at (ecx, edx, r8d): rock above, below and on three sides,
; air on the fourth. ARG: ebx at entry through [rbp+12] (1 = surface spring,
; whose open side must see the sky). eax = 1 if placed
pop_spring:
    PROC_BEGIN 16                    ; 0 side, 4 rocks, 8 airs
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    mov ebx, [rbp + 12]
    lea eax, [rdx - 5]
    cmp eax, 113                     ; y 5 .. 117
    ja .fail
    call get_block
    test eax, eax
    jz .cell_ok
    ROCK
    test eax, eax
    jz .fail
.cell_ok:
    mov ecx, r12d
    lea edx, [r13 + 1]
    mov r8d, r14d
    call get_block
    ROCK
    test eax, eax
    jz .fail
    mov ecx, r12d
    lea edx, [r13 - 1]
    mov r8d, r14d
    call get_block
    ROCK
    test eax, eax
    jz .fail
    mov dword LV(0), 0
    mov dword LV(4), 0
    mov dword LV(8), 0
.side:
    mov eax, LV(0)
    lea rcx, [spring_sides]
    movsx edx, byte [rcx + rax * 2]
    movsx r8d, byte [rcx + rax * 2 + 1]
    lea ecx, [r12 + rdx]
    add r8d, r14d
    mov edx, r13d
    mov esi, ecx
    mov edi, r8d
    call get_block
    test eax, eax
    jnz .not_air
    inc dword LV(8)
    test ebx, ebx
    jz .counted
    mov ecx, esi
    mov edx, r13d
    mov r8d, edi
    call get_light
    cmp eax, 0x80
    jb .fail                         ; a hole inside the hill, not a cliff
    jmp .counted
.not_air:
    ROCK
    add LV(4), eax
.counted:
    inc dword LV(0)
    cmp dword LV(0), 4
    jb .side
    cmp dword LV(4), 3
    jne .fail
    cmp dword LV(8), 1
    jne .fail
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, r15d
    call world_set_raw
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, SPRING_WATER_DELAY
    cmp r15d, B_LAVA_FLOW
    jne .water
    mov r9d, SPRING_LAVA_DELAY
.water:
    call sched_add
    mov eax, 1
    jmp .done
.fail:
    xor eax, eax
.done:
    PROC_END

; a spring of r9d somewhere in the hillside of a random column of the area
surface_spring:
    PROC_BEGIN
    mov r15d, r9d
    mov r12d, 8                      ; columns to try
.column:
    RANGE 16
    mov esi, eax
    add esi, [rbp + FC_X0]
    RANGE 16
    mov edi, eax
    add edi, [rbp + FC_Z0]
    mov ecx, esi
    mov r8d, edi
    call world_top_block
    lea ebx, [rax - 1]
    mov r13d, 20                     ; look this far down
.down:
    cmp ebx, SEA_LEVEL + 2
    jl .next
    mov ecx, esi
    mov edx, ebx
    mov r8d, edi
    mov r9d, r15d
    call pop_spring
    test eax, eax
    jnz .done
    dec ebx
    dec r13d
    jnz .down
.next:
    dec r12d
    jnz .column
.done:
    PROC_END

pop_springs:
    PROC_BEGIN
    mov dword [rbp + 12], 0          ; underground
    mov ebx, 50
.water:
    RANGE 16
    mov esi, eax
    add esi, [rbp + FC_X0]
    RANGE 112
    lea ecx, [rax + 8]
    call feat_range
    mov r12d, eax                    ; y: deeper is likelier
    RANGE 16
    mov r8d, eax
    add r8d, [rbp + FC_Z0]
    mov ecx, esi
    mov edx, r12d
    mov r9d, B_WATER_FLOW
    call pop_spring
    dec ebx
    jnz .water
    mov ebx, 24
.lava:
    RANGE 16
    mov esi, eax
    add esi, [rbp + FC_X0]
    RANGE 104
    lea ecx, [rax + 8]
    call feat_range
    lea ecx, [rax + 8]
    call feat_range
    mov r12d, eax                    ; y: mostly very deep
    RANGE 16
    mov r8d, eax
    add r8d, [rbp + FC_Z0]
    mov ecx, esi
    mov edx, r12d
    mov r9d, B_LAVA_FLOW
    call pop_spring
    dec ebx
    jnz .lava
    mov dword [rbp + 12], 1          ; surface
    CHANCE 3, surface_spring, B_WATER_FLOW
    CHANCE 40, surface_spring, B_LAVA_FLOW
    PROC_END

; ================================================================ population
gen_populate:
    PROC_BEGIN 32                    ; 0 context
    lea rbp, LV(0)
    mov eax, ecx
    shl eax, CHUNK_BITS
    add eax, 8
    mov [rbp + FC_X0], eax
    mov eax, edx
    shl eax, CHUNK_BITS
    add eax, 8
    mov [rbp + FC_Z0], eax
    xor ecx, 0x517CC1B7
    add edx, 0x27220A95
    call gen_hash2
    mov [rbp + FC_RNG], eax
    call pop_trees
    call pop_plants
    call pop_springs
    PROC_END

section .rdata
spring_sides:   db -1, 0,  1, 0,  0, -1,  0, 1
