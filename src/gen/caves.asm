; Blockcraft ASM - caves and cave lava (called from gen_chunk on worker threads).
; Owner: P01 GEN.
;
; Tunnels are random walks that start in some chunk and may reach 8 chunks
; from it. To carve one chunk every start chunk within that range is replayed
; from its own seed and only the part inside the chunk is dug, so a cave is
; the same whichever side of it is generated first. Caves are regional: a
; slow noise field makes some areas riddled and others nearly solid. Cave
; space below y = 12 holds lava; the bedrock layers are never touched, and
; nothing is dug that would let the sea in.
;
; gen_caves(rcx = chunk buffer, edx = cx, r8d = cz): worker thread rules as
; in terrain.asm.
%include "common.inc"

global gen_caves

%define CAVE_RANGE   8                   ; start chunks looked at, each way
%define CAVE_LAVA_Y  12                  ; air below this is lava
%define CAVE_FLOOR   5                   ; nothing is carved below this
%define CAVE_CEIL    121
%define GOLD         0x9E3779B9

; context of one gen_caves call (rbp points at it)
%define CC_BUF       0                   ; dq chunk buffer
%define CC_HEIGHTS   8                   ; 256 bytes: highest land of a column

; tunnel parameters
%define TP_SEED      0
%define TP_X         4                   ; relative to the chunk being carved
%define TP_Y         8
%define TP_Z         12
%define TP_RADIUS    16
%define TP_YAW       20
%define TP_PITCH     24
%define TP_STEP      28                  ; -1: a single round room
%define TP_LEN       32                  ; 0: pick one
%define TP_YSCALE    36
%define TP_SIZE      40

section .rdata align=16
; regional density: dd count, then per octave h freq, v freq, salt, amp
oct_cave_region:
    dd 2
    dd 65536 / 224, 0, 111
    dd 1.0
    dd 65536 / 88, 0, 112
    dd 0.4
f_cr_inv24:   dd 0.000000059604645
f_cr_half:    dd 0.5
f_cr_one:     dd 1.0
f_cr_two:     dd 2.0
f_cr_three:   dd 3.0
f_cr_four:    dd 4.0
f_cr_six:     dd 6.0
f_cr_seven:   dd 7.0
f_cr_eight:   dd 8.0
f_cr_sixteen: dd 16.0
f_cr_margin:  dd 18.0
f_cr_pi:      dd 3.14159265
f_cr_hpi:     dd 1.57079633
f_cr_2pi:     dd 6.28318531
f_cr_pitch:   dd 0.25
f_cr_r15:     dd 1.5
f_cr_tenth:   dd 0.1
f_cr_09:      dd 0.9
f_cr_075:     dd 0.75
f_cr_092:     dd 0.92
f_cr_07:      dd 0.7
f_cr_flat:    dd -0.7
f_cr_room_ys: dd 0.5
f_cr_hall_ys: dd 0.45
f_cr_empty:   dd -0.16
f_cr_dense:   dd 0.13

section .text

; ---------------------------------------------------------------- random
; state in r15d. eax = next value. leaf: eax edx
cave_rand:
    add r15d, GOLD
    mov eax, r15d
    jmp gen_mix

; xmm0 = [0, 1). leaf: eax edx xmm0
cave_randf:
    sub rsp, 8
    call cave_rand
    add rsp, 8
    shr eax, 8
    cvtsi2ss xmm0, eax
    mulss xmm0, [f_cr_inv24]
    ret

; eax = [0, ecx). leaf: eax ecx edx
cave_range:
    sub rsp, 8
    call cave_rand
    add rsp, 8
    mov edx, ecx
    imul rax, rdx
    shr rax, 32
    ret

%macro RANGE 1
    mov ecx, %1
    call cave_range
%endmacro

; ---------------------------------------------------------------- carving
; dig the ellipsoid {float x, y, z, radius, y radius} at rcx out of the chunk
; (rbp = context). The floor is flattened.
cave_carve:
    PROC_BEGIN 64                    ; 0 x, 4 y, 8 z, 12 1/r, 16 1/ry,
    mov eax, [rcx]                   ; 20 dx2, 24 dz2, 28 y0, 32 y1,
    mov LV(0), eax                   ; 36 x1, 40 z1, 44 z0
    mov eax, [rcx + 4]
    mov LV(4), eax
    mov eax, [rcx + 8]
    mov LV(8), eax
    movss xmm4, [rcx + 12]           ; r
    movss xmm5, [rcx + 16]           ; ry
    movss xmm0, [f_cr_one]
    divss xmm0, xmm4
    movss LV(12), xmm0
    movss xmm0, [f_cr_one]
    divss xmm0, xmm5
    movss LV(16), xmm0

%macro BOUNDS 5                          ; centre, radius, min, max, regs lo
    movss xmm0, %1
    subss xmm0, %2
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    mov ecx, %3
    cmp eax, ecx
    cmovl eax, ecx
    movss xmm1, %1
    addss xmm1, %2
    roundss xmm1, xmm1, 1
    cvttss2si edx, xmm1
    inc edx
    mov ecx, %4
    cmp edx, ecx
    cmovg edx, ecx
    cmp eax, edx
    jge .done
    mov %5, eax
%endmacro
    BOUNDS LV(0), xmm4, 0, 16, r12d  ; x
    mov LV(36), edx
    BOUNDS LV(8), xmm4, 0, 16, r13d  ; z
    mov LV(40), edx
    mov LV(44), r13d
    BOUNDS LV(4), xmm5, CAVE_FLOOR, CAVE_CEIL, r14d
    mov LV(28), r14d                 ; y0
    mov LV(32), edx                  ; y1
    mov rsi, [rbp + CC_BUF]
    add rsi, CB_BLOCKS

.xloop:
    cvtsi2ss xmm0, r12d
    addss xmm0, [f_cr_half]
    subss xmm0, LV(0)
    mulss xmm0, LV(12)
    mulss xmm0, xmm0
    movss LV(20), xmm0
    mov r13d, LV(44)
.zloop:
    cvtsi2ss xmm0, r13d
    addss xmm0, [f_cr_half]
    subss xmm0, LV(8)
    mulss xmm0, LV(12)
    mulss xmm0, xmm0
    addss xmm0, LV(20)
    comiss xmm0, [f_cr_one]
    jae .znext
    movss LV(24), xmm0               ; dx2 + dz2
    xor edi, edi                     ; grass was removed in this column
    mov r14d, LV(32)
    dec r14d
.yloop:
    cvtsi2ss xmm0, r14d
    addss xmm0, [f_cr_half]
    subss xmm0, LV(4)
    mulss xmm0, LV(16)
    comiss xmm0, [f_cr_flat]
    jbe .znext                       ; the floor: nothing lower either
    mulss xmm0, xmm0
    addss xmm0, LV(24)
    comiss xmm0, [f_cr_one]
    jae .ynext
    mov eax, r14d
    shl eax, 8
    mov ecx, r13d
    shl ecx, 4
    or eax, ecx
    or eax, r12d                     ; cell index
    movzx edx, byte [rsi + rax]
    cmp edx, B_STONE
    je .rock
    cmp edx, B_GRASS
    je .rock
    cmp edx, B_DIRT
    je .rock
    cmp edx, B_SAND
    je .rock
    cmp edx, B_GRAVEL
    jne .ynext
.rock:
    ; keep the sea out
    cmp r14d, SEA_LEVEL + 2
    jge .dig
    mov ecx, r13d
    shl ecx, 4
    or ecx, r12d
    movzx ebx, byte [rbp + CC_HEIGHTS + rcx]
    cmp ebx, SEA_LEVEL + 2
    jge .land
    sub ebx, 4
    cmp r14d, ebx
    jg .ynext
.land:
    cmp byte [rsi + rax + 256], B_WATER
    je .ynext
    test r12d, r12d
    jz .no_west
    cmp byte [rsi + rax - 1], B_WATER
    je .ynext
.no_west:
    cmp r12d, 15
    je .no_east
    cmp byte [rsi + rax + 1], B_WATER
    je .ynext
.no_east:
    test r13d, r13d
    jz .no_north
    cmp byte [rsi + rax - 16], B_WATER
    je .ynext
.no_north:
    cmp r13d, 15
    je .dig
    cmp byte [rsi + rax + 16], B_WATER
    je .ynext
.dig:
    cmp edx, B_GRASS
    jne .not_grass
    mov edi, 1
.not_grass:
    xor edx, edx
    cmp r14d, CAVE_LAVA_Y
    jge .write
    mov edx, B_LAVA
.write:
    mov [rsi + rax], dl
    ; a cave mouth through the turf leaves grass on its floor
    test edi, edi
    jz .ynext
    cmp byte [rsi + rax - 256], B_DIRT
    jne .ynext
    mov byte [rsi + rax - 256], B_GRASS
.ynext:
    dec r14d
    cmp r14d, LV(28)
    jge .yloop
.znext:
    inc r13d
    cmp r13d, LV(40)
    jl .zloop
    inc r12d
    cmp r12d, LV(36)
    jl .xloop
.done:
    PROC_END

; ---------------------------------------------------------------- tunnels
; walk the tunnel described at rcx, digging what falls inside the chunk
; (rbp = context)
cave_tunnel:
    PROC_BEGIN 128                   ; 0 x, 4 y, 8 z, 12 r, 16 ry, 20 radius,
%define T_X      LV(0)                   ; 24 yaw, 28 pitch, 32 dyaw, 36 dpitch,
%define T_Y      LV(4)                   ; 40 yscale, 44 len, 48 room, 52 steep,
%define T_Z      LV(8)                   ; 56 branch, 60 cos pitch, 64 tmp,
%define T_R      LV(12)                  ; 80 child parameters
%define T_RY     LV(16)
%define T_RADIUS LV(20)
%define T_YAW    LV(24)
%define T_PITCH  LV(28)
%define T_DYAW   LV(32)
%define T_DPITCH LV(36)
%define T_YS     LV(40)
%define T_LEN    LV(44)
%define T_ROOM   LV(48)
%define T_STEEP  LV(52)
%define T_BRANCH LV(56)
%define T_COSP   LV(60)
%define T_TMP    LV(64)
%define T_CHILD  80
    mov r15d, [rcx + TP_SEED]
    mov eax, [rcx + TP_X]
    mov T_X, eax
    mov eax, [rcx + TP_Y]
    mov T_Y, eax
    mov eax, [rcx + TP_Z]
    mov T_Z, eax
    mov eax, [rcx + TP_RADIUS]
    mov T_RADIUS, eax
    mov eax, [rcx + TP_YAW]
    mov T_YAW, eax
    mov eax, [rcx + TP_PITCH]
    mov T_PITCH, eax
    mov eax, [rcx + TP_YSCALE]
    mov T_YS, eax
    mov ebx, [rcx + TP_STEP]
    mov r12d, [rcx + TP_LEN]
    mov dword T_DYAW, 0
    mov dword T_DPITCH, 0
    test r12d, r12d
    jg .have_len
    RANGE 28
    mov r12d, 112
    sub r12d, eax
.have_len:
    mov T_LEN, r12d
    mov dword T_ROOM, 0
    cmp ebx, -1
    jne .not_room
    mov ebx, r12d
    shr ebx, 1
    mov dword T_ROOM, 1
.not_room:
    mov ecx, r12d
    shr ecx, 1
    call cave_range
    mov ecx, r12d
    shr ecx, 2
    add eax, ecx
    mov T_BRANCH, eax
    RANGE 6
    mov T_STEEP, eax                 ; 0 = a steep tunnel

.step:
    cmp ebx, T_LEN
    jge .done
    ; thickness swells in the middle
    cvtsi2ss xmm0, ebx
    mulss xmm0, [f_cr_pi]
    cvtsi2ss xmm1, dword T_LEN
    divss xmm0, xmm1
    call gen_sin
    mulss xmm0, T_RADIUS
    addss xmm0, [f_cr_r15]
    movss T_R, xmm0
    mulss xmm0, T_YS
    movss T_RY, xmm0
    ; advance one block along yaw / pitch
    movss xmm0, T_PITCH
    addss xmm0, [f_cr_hpi]
    call gen_sin
    movss T_COSP, xmm0
    movss xmm0, T_PITCH
    call gen_sin
    addss xmm0, T_Y
    movss T_Y, xmm0
    movss xmm0, T_YAW
    addss xmm0, [f_cr_hpi]
    call gen_sin
    mulss xmm0, T_COSP
    addss xmm0, T_X
    movss T_X, xmm0
    movss xmm0, T_YAW
    call gen_sin
    mulss xmm0, T_COSP
    addss xmm0, T_Z
    movss T_Z, xmm0
    ; wander
    movss xmm0, T_PITCH
    cmp dword T_STEEP, 0
    jne .level
    mulss xmm0, [f_cr_092]
    jmp .damped
.level:
    mulss xmm0, [f_cr_07]
.damped:
    movss xmm1, T_DPITCH
    mulss xmm1, [f_cr_tenth]
    addss xmm0, xmm1
    movss T_PITCH, xmm0
    movss xmm0, T_DYAW
    mulss xmm0, [f_cr_tenth]
    addss xmm0, T_YAW
    movss T_YAW, xmm0

%macro WANDER 3                          ; target, damping, strength
    call cave_randf
    movss T_TMP, xmm0
    call cave_randf
    movss xmm1, T_TMP
    subss xmm1, xmm0
    movss T_TMP, xmm1
    call cave_randf
    mulss xmm0, T_TMP
    mulss xmm0, %3
    movss xmm1, %1
    mulss xmm1, %2
    addss xmm0, xmm1
    movss %1, xmm0
%endmacro
    WANDER T_DPITCH, [f_cr_09], [f_cr_two]
    WANDER T_DYAW, [f_cr_075], [f_cr_four]

    cmp dword T_ROOM, 0
    jne .reach
    cmp ebx, T_BRANCH
    jne .no_branch
    movss xmm0, T_RADIUS
    comiss xmm0, [f_cr_one]
    jbe .no_branch
    ; fork: two thinner tunnels turn left and right and carry on
    xor r13d, r13d
.fork:
    call cave_rand
    mov LV(T_CHILD + TP_SEED), eax
    mov eax, T_X
    mov LV(T_CHILD + TP_X), eax
    mov eax, T_Y
    mov LV(T_CHILD + TP_Y), eax
    mov eax, T_Z
    mov LV(T_CHILD + TP_Z), eax
    call cave_randf
    mulss xmm0, [f_cr_half]
    addss xmm0, [f_cr_half]
    movss LV(T_CHILD + TP_RADIUS), xmm0
    movss xmm0, [f_cr_hpi]
    test r13d, r13d
    jnz .right
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movaps xmm0, xmm1
.right:
    addss xmm0, T_YAW
    movss LV(T_CHILD + TP_YAW), xmm0
    movss xmm0, T_PITCH
    divss xmm0, [f_cr_three]
    movss LV(T_CHILD + TP_PITCH), xmm0
    mov LV(T_CHILD + TP_STEP), ebx
    mov eax, T_LEN
    mov LV(T_CHILD + TP_LEN), eax
    mov dword LV(T_CHILD + TP_YSCALE), __float32__(1.0)
    lea rcx, LV(T_CHILD)
    call cave_tunnel
    inc r13d
    cmp r13d, 2
    jb .fork
    jmp .done

.no_branch:
    RANGE 4
    test eax, eax
    jz .next                         ; the odd step is left standing
.reach:
    ; can the rest of the walk still get to this chunk?
    movss xmm0, T_X
    subss xmm0, [f_cr_eight]
    mulss xmm0, xmm0
    movss xmm1, T_Z
    subss xmm1, [f_cr_eight]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    mov eax, T_LEN
    sub eax, ebx
    cvtsi2ss xmm1, eax
    mulss xmm1, xmm1
    subss xmm0, xmm1
    movss xmm1, T_RADIUS
    addss xmm1, [f_cr_margin]
    mulss xmm1, xmm1
    comiss xmm0, xmm1
    ja .done
    ; is it over the chunk now?
    movss xmm1, T_R
    addss xmm1, xmm1
    addss xmm1, [f_cr_sixteen]
    movss xmm0, T_X
    subss xmm0, [f_cr_eight]
    xorps xmm2, xmm2
    subss xmm2, xmm0
    maxss xmm0, xmm2
    comiss xmm0, xmm1
    ja .carved
    movss xmm0, T_Z
    subss xmm0, [f_cr_eight]
    xorps xmm2, xmm2
    subss xmm2, xmm0
    maxss xmm0, xmm2
    comiss xmm0, xmm1
    ja .carved
    lea rcx, T_X
    call cave_carve
.carved:
    cmp dword T_ROOM, 0
    jne .done
.next:
    inc ebx
    jmp .step
.done:
    PROC_END

; ---------------------------------------------------------------- starts
gen_caves:
    PROC_BEGIN 384                   ; 0 context, 272 cx, 276 cz, 280 ox,
%define G_CX     LV(272)                 ; 284 oz, 288 count, 292 tunnels,
%define G_CZ     LV(276)                 ; 296 x, 300 y, 304 z, 308 dense,
%define G_OX     LV(280)                 ; 312 tmp, 320 tunnel parameters
%define G_OZ     LV(284)
%define G_COUNT  LV(288)
%define G_TUNNELS LV(292)
%define G_X      LV(296)
%define G_Y      LV(300)
%define G_Z      LV(304)
%define G_DENSE  LV(308)
%define G_TMP    LV(312)
%define G_TP     320
    lea rbp, LV(0)
    mov [rbp + CC_BUF], rcx
    mov G_CX, edx
    mov G_CZ, r8d

    ; highest land of every column (to stay clear of the sea)
    lea rsi, [rcx + CB_BLOCKS]
    xor ebx, ebx
.column:
    mov edi, WORLD_H - 1
.down:
    mov eax, edi
    shl eax, 8
    or eax, ebx
    movzx eax, byte [rsi + rax]
    test eax, eax
    jz .lower
    cmp eax, B_WATER
    jne .height
.lower:
    dec edi
    jg .down
.height:
    mov [rbp + CC_HEIGHTS + rbx], dil
    inc ebx
    cmp ebx, 256
    jb .column

    mov eax, G_CX
    sub eax, CAVE_RANGE
    mov G_OX, eax
.ox:
    mov eax, G_CZ
    sub eax, CAVE_RANGE
    mov G_OZ, eax
.oz:
    mov ecx, G_OX
    xor ecx, 0x6A09E667
    mov edx, G_OZ
    add edx, 0x3C6EF372
    call gen_hash2
    mov r15d, eax

%macro REL_POS 2                         ; origin chunk, chunk: x or z in it
    RANGE 16
    mov ecx, %1
    sub ecx, %2
    shl ecx, 4
    add eax, ecx
    cvtsi2ss xmm0, eax
%endmacro
    ; a rare wide low hall: the lava lakes
    RANGE 90
    test eax, eax
    jnz .no_hall
    call cave_rand
    mov LV(G_TP + TP_SEED), eax
    REL_POS G_OX, G_CX
    movss LV(G_TP + TP_X), xmm0
    RANGE 6
    add eax, 9
    cvtsi2ss xmm0, eax
    movss LV(G_TP + TP_Y), xmm0
    REL_POS G_OZ, G_CZ
    movss LV(G_TP + TP_Z), xmm0
    call cave_randf
    mulss xmm0, [f_cr_six]
    addss xmm0, [f_cr_seven]
    movss LV(G_TP + TP_RADIUS), xmm0
    mov dword LV(G_TP + TP_YAW), 0
    mov dword LV(G_TP + TP_PITCH), 0
    mov dword LV(G_TP + TP_STEP), -1
    mov dword LV(G_TP + TP_LEN), 0
    mov eax, [f_cr_hall_ys]
    mov LV(G_TP + TP_YSCALE), eax
    lea rcx, LV(G_TP)
    call cave_tunnel
.no_hall:
    RANGE 15
    cmp eax, 2
    jae .next_origin
    mov ebx, eax                     ; the roll: 0 or 1
    mov ecx, G_OX
    shl ecx, CHUNK_BITS
    mov edx, G_OZ
    shl edx, CHUNK_BITS
    lea r9, [oct_cave_region]
    call gen_fbm2
    comiss xmm0, [f_cr_empty]
    jbe .next_origin                 ; a quiet region
    mov dword G_DENSE, 0
    comiss xmm0, [f_cr_dense]
    jbe .plain
    mov dword G_DENSE, 1
    jmp .count
.plain:
    test ebx, ebx
    jnz .next_origin
.count:
    RANGE 40
    lea ecx, [rax + 1]
    call cave_range
    lea ecx, [rax + 1]
    call cave_range
    mov G_COUNT, eax
    cmp dword G_DENSE, 0
    je .system
    RANGE 3
    inc eax
    add G_COUNT, eax

.system:
    cmp dword G_COUNT, 0
    jle .next_origin
    dec dword G_COUNT
    REL_POS G_OX, G_CX
    movss G_X, xmm0
    RANGE 120
    lea ecx, [rax + 8]
    call cave_range
    cvtsi2ss xmm0, eax
    movss G_Y, xmm0
    REL_POS G_OZ, G_CZ
    movss G_Z, xmm0
    mov dword G_TUNNELS, 1

%macro START_AT 0
    mov eax, G_X
    mov LV(G_TP + TP_X), eax
    mov eax, G_Y
    mov LV(G_TP + TP_Y), eax
    mov eax, G_Z
    mov LV(G_TP + TP_Z), eax
%endmacro
    RANGE 4
    test eax, eax
    jnz .tunnel
    ; a round room where several tunnels meet
    call cave_rand
    mov LV(G_TP + TP_SEED), eax
    START_AT
    call cave_randf
    mulss xmm0, [f_cr_six]
    addss xmm0, [f_cr_one]
    movss LV(G_TP + TP_RADIUS), xmm0
    mov dword LV(G_TP + TP_YAW), 0
    mov dword LV(G_TP + TP_PITCH), 0
    mov dword LV(G_TP + TP_STEP), -1
    mov dword LV(G_TP + TP_LEN), 0
    mov eax, [f_cr_room_ys]
    mov LV(G_TP + TP_YSCALE), eax
    lea rcx, LV(G_TP)
    call cave_tunnel
    RANGE 4
    add G_TUNNELS, eax

.tunnel:
    call cave_rand
    mov LV(G_TP + TP_SEED), eax
    START_AT
    call cave_randf
    mulss xmm0, [f_cr_2pi]
    movss LV(G_TP + TP_YAW), xmm0
    call cave_randf
    subss xmm0, [f_cr_half]
    mulss xmm0, [f_cr_pitch]
    movss LV(G_TP + TP_PITCH), xmm0
    call cave_randf
    mulss xmm0, [f_cr_two]
    movss G_TMP, xmm0
    call cave_randf
    addss xmm0, G_TMP
    movss LV(G_TP + TP_RADIUS), xmm0
    RANGE 10
    test eax, eax
    jnz .thin
    call cave_randf                  ; now and then a very wide one
    movss G_TMP, xmm0
    call cave_randf
    mulss xmm0, G_TMP
    mulss xmm0, [f_cr_three]
    addss xmm0, [f_cr_one]
    mulss xmm0, LV(G_TP + TP_RADIUS)
    movss LV(G_TP + TP_RADIUS), xmm0
.thin:
    mov dword LV(G_TP + TP_STEP), 0
    mov dword LV(G_TP + TP_LEN), 0
    mov dword LV(G_TP + TP_YSCALE), __float32__(1.0)
    lea rcx, LV(G_TP)
    call cave_tunnel
    dec dword G_TUNNELS
    jg .tunnel
    jmp .system

.next_origin:
    inc dword G_OZ
    mov eax, G_CZ
    add eax, CAVE_RANGE
    cmp G_OZ, eax
    jle .oz
    inc dword G_OX
    mov eax, G_CX
    add eax, CAVE_RANGE
    cmp G_OX, eax
    jle .ox
    PROC_END
