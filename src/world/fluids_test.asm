; Blockcraft ASM - tests of water and lava. Owner: P12 FLUIDS.
; Each test builds a stone floor high in the sky (y = 110) around the player
; and pours onto it. Positions are offsets (dx, y, dz) from the arena centre.
%include "testlib.inc"

%define FT_SEED  12345
%define FY       111                     ; the first layer above the floor

; ecx, edx, r8d = arena cell (dx, y, dz)
%macro AT 3
    mov ecx, [ft_x]
    add ecx, %1
    mov edx, %2
    mov r8d, [ft_z]
    add r8d, %3
%endmacro

; set_block with callbacks (value = id | data << 8)
%macro PUT 4
    AT %1, %2, %3
    mov r9d, %4
    call set_block
%endmacro

; world_set_raw: no callbacks, as generation writes
%macro RAW 4
    AT %1, %2, %3
    mov r9d, %4
    call world_set_raw
%endmacro

%macro ARENA 1                           ; floor half width
    mov ecx, %1
    call ft_arena
%endmacro

%macro TICKS 1
    mov ecx, %1
    call ft_ticks
%endmacro

; eax = water / lava level (0..15) of a cell, -1 if it does not hold it
%macro WATER 3
    AT %1, %2, %3
    call ft_water
%endmacro
%macro LAVA 3
    AT %1, %2, %3
    call ft_lava
%endmacro

; eax = block id of a cell
%macro ID 3
    AT %1, %2, %3
    call get_block
%endmacro

; and the result of "eax == value" into bl (bl = 0 fails the check)
%macro WANT 1
    cmp eax, %1
    sete al
    and bl, al
%endmacro

%macro START 0
    mov ebx, 1
%endmacro

; report the collected result
%macro RESULT 1
    movzx edx, bl
    CHECK %1
%endmacro

section .bss
ft_x:       resd 1
ft_z:       resd 1
ft_count:   resd 1
ft_peak:    resd 1
ft_rticks:  resd 1                     ; the random tick rate while tests run

section .text

; fresh world; a stone floor of half width ecx at y = 110, air above. Only
; the arena may move: random ticks stop (ft_done restores them) and what the
; generator set flowing is left alone
ft_arena:
    PROC_BEGIN
    mov r15d, ecx
    mov ecx, FT_SEED
    mov edx, 2
    call t_world
    call sched_clear
    mov eax, [random_ticks_per_chunk]
    test eax, eax
    jz .quiet
    mov [ft_rticks], eax
.quiet:
    mov dword [random_ticks_per_chunk], 0
    lea rax, [chunk_slots]
    mov ecx, WCHUNKS * WCHUNKS
.mark:
    or dword [rax + CS_FLAGS], 0x10000   ; "searched" (fluids.asm)
    add rax, CSLOT_SIZE
    dec ecx
    jnz .mark
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    mov [ft_x], eax
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    mov [ft_z], eax
    mov r12d, r15d
    neg r12d                         ; dx
.x:
    mov r13d, r15d
    neg r13d                         ; dz
.z:
    mov r14d, 108                    ; y
.y:
    xor r9d, r9d
    cmp r14d, 110
    jne .write
    mov r9d, B_STONE
.write:
    AT r12d, r14d, r13d
    call world_set_raw
    inc r14d
    cmp r14d, 120
    jb .y
    inc r13d
    cmp r13d, r15d
    jle .z
    inc r12d
    cmp r12d, r15d
    jle .x
    PROC_END

ft_done:
    mov eax, [ft_rticks]
    mov [random_ticks_per_chunk], eax
    ret

; run ecx game ticks, noting the longest the fluid queue gets
ft_ticks:
    PROC_BEGIN
    mov ebx, ecx
.tick:
    call game_tick
    mov eax, [fluids_pending]
    cmp eax, [ft_peak]
    jle .next
    mov [ft_peak], eax
.next:
    dec ebx
    jnz .tick
    PROC_END

; eax = level of the water at (ecx, edx, r8d), -1 if none
ft_water:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    call get_block
    mov ebx, eax
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_data
    cmp ebx, B_WATER_FLOW
    je .done
    cmp ebx, B_WATER
    je .done
    mov eax, -1
.done:
    PROC_END

ft_lava:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    call get_block
    mov ebx, eax
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_data
    cmp ebx, B_LAVA_FLOW
    je .done
    cmp ebx, B_LAVA
    je .done
    mov eax, -1
.done:
    PROC_END

; eax = cells of the arena (floor half width ecx, y 108..119) holding a block
; with all of the flags edx
ft_count_cells:
    PROC_BEGIN
    mov r15d, ecx
    mov ebx, edx
    mov dword [ft_count], 0
    mov r12d, r15d
    neg r12d
.x:
    mov r13d, r15d
    neg r13d
.z:
    mov r14d, 108
.y:
    AT r12d, r14d, r13d
    call get_block
    lea rcx, [blk_flags]
    mov eax, [rcx + rax * 4]
    and eax, ebx
    cmp eax, ebx
    jne .no
    inc dword [ft_count]
.no:
    inc r14d
    cmp r14d, 120
    jb .y
    inc r13d
    cmp r13d, r15d
    jle .z
    inc r12d
    cmp r12d, r15d
    jle .x
    mov eax, [ft_count]
    PROC_END

; stone walls one high at dz - 1 and dz + 1 for dx in [-9, 9] (ecx = dz)
ft_trench:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, -9
.x:
    lea r14d, [r12 - 1]
    RAW r13d, FY, r14d, B_STONE
    lea r14d, [r12 + 1]
    RAW r13d, FY, r14d, B_STONE
    inc r13d
    cmp r13d, 9
    jle .x
    PROC_END

; ================================================================ spreading
TEST ft_test_water, "fluids: water spreads 7 blocks and drains away"
ft_test_water:
    PROC_BEGIN
    ARENA 12
    PUT 0, FY, 0, B_WATER_FLOW
    TICKS 150
    START
    WATER 7, FY, 0
    WANT 7
    ID 8, FY, 0
    WANT B_AIR
    WATER -7, FY, 0
    WANT 7
    WATER 0, FY, 7
    WANT 7
    WATER 4, FY, -3
    WANT 7
    ID 4, FY, 4
    WANT B_AIR
    RESULT "water runs 7 blocks over flat ground and no further"
    START
    ID 0, FY, 0
    WANT B_WATER
    WATER 0, FY, 0
    WANT 0
    WATER 1, FY, 0
    WANT 1
    WATER 0, FY, -3
    WANT 3
    RESULT "each block is one level lower; the source stays and settles"
    START
    mov ecx, 12
    mov edx, BF_WATER
    call ft_count_cells
    WANT 113                         ; the cells within 7 steps
    ID 3, FY, 0
    WANT B_WATER
    mov eax, [fluids_pending]
    WANT 0
    RESULT "settled water has nothing left to do"
    PUT 0, FY, 0, B_AIR
    TICKS 250
    START
    mov ecx, 12
    mov edx, BF_WATER
    call ft_count_cells
    WANT 0
    RESULT "the water drains away once its source is gone"
    call ft_done
    PROC_END

TEST ft_test_lava, "fluids: lava is slow and reaches 3 blocks"
ft_test_lava:
    PROC_BEGIN
    ARENA 8
    PUT 0, FY, 0, B_LAVA_FLOW
    TICKS 25
    START
    ID 1, FY, 0
    WANT B_AIR
    TICKS 10
    LAVA 1, FY, 0
    WANT 2
    ID 2, FY, 0
    WANT B_AIR
    RESULT "lava takes 30 ticks a step"
    TICKS 200
    START
    LAVA 3, FY, 0
    WANT 6
    ID 4, FY, 0
    WANT B_AIR
    LAVA 0, FY, -3
    WANT 6
    mov ecx, 8
    mov edx, BF_LAVA
    call ft_count_cells
    WANT 25                          ; the cells within 3 steps
    RESULT "lava reaches 3 blocks from its source"
    PUT 0, FY, 0, B_AIR
    TICKS 300
    START
    mov ecx, 8
    mov edx, BF_LAVA
    call ft_count_cells
    WANT 0
    RESULT "lava drains away once its source is gone"
    call ft_done
    PROC_END

TEST ft_test_drop, "fluids: water seeks a drop; a source in mid air"
ft_test_drop:
    PROC_BEGIN
    ARENA 12
    ; a one cell pit three blocks east of the source
    RAW 3, 110, 0, B_AIR
    RAW 3, 108, 0, B_STONE
    RAW 2, 109, 0, B_STONE
    RAW 4, 109, 0, B_STONE
    RAW 3, 109, -1, B_STONE
    RAW 3, 109, 1, B_STONE
    PUT 0, FY, 0, B_WATER_FLOW
    TICKS 100
    START
    ID -1, FY, 0
    WANT B_AIR
    ID 0, FY, 1
    WANT B_AIR
    ID 0, FY, -1
    WANT B_AIR
    WATER 2, FY, 0
    WANT 2
    WATER 3, 110, 0
    cmp eax, 8
    setge al
    and bl, al
    WATER 3, 109, 0
    cmp eax, 0
    setge al
    and bl, al
    RESULT "water heads only for the nearest drop and falls in"
    ; a source hanging in the air, well away from the first
    PUT -7, 115, 7, B_WATER_FLOW
    TICKS 100
    START
    WATER -7, 114, 7
    WANT 8
    WATER -7, 112, 7
    WANT 8
    WATER -6, 115, 7
    WANT 1
    WATER -7, 115, 8
    WANT 1
    WATER -6, FY, 7
    cmp eax, 0
    setge al
    and bl, al
    RESULT "a source in mid air falls and also spreads sideways"
    call ft_done
    PROC_END

; ================================================================ mixing
TEST ft_test_mix, "fluids: water and lava make cobblestone and obsidian"
ft_test_mix:
    PROC_BEGIN
    ARENA 12
    xor ecx, ecx
    call ft_trench
    PUT 4, FY, 0, B_LAVA_FLOW
    TICKS 70
    PUT -4, FY, 0, B_WATER_FLOW
    TICKS 80
    START
    xor r12d, r12d                   ; cobblestone seen
    ID 1, FY, 0
    cmp eax, B_COBBLE
    sete al
    movzx eax, al
    add r12d, eax
    ID 2, FY, 0
    cmp eax, B_COBBLE
    sete al
    movzx eax, al
    add r12d, eax
    ID 3, FY, 0
    cmp eax, B_COBBLE
    sete al
    movzx eax, al
    add r12d, eax
    test r12d, r12d
    setnz al
    and bl, al
    LAVA 4, FY, 0
    WANT 0
    RESULT "flowing water meeting flowing lava makes cobblestone"
    ; a second trench, closed behind the water and behind the lava
    mov ecx, 6
    call ft_trench
    RAW -1, FY, 6, B_STONE
    RAW 5, FY, 6, B_STONE
    PUT 4, FY, 6, B_LAVA_FLOW
    PUT 0, FY, 6, B_WATER_FLOW
    TICKS 80
    START
    ID 4, FY, 6
    WANT B_OBSIDIAN
    RESULT "water reaching a lava source makes obsidian"
    ; lava above a boxed pool pours into it
    RAW 7, FY, -7, B_STONE
    RAW 9, FY, -7, B_STONE
    RAW 8, FY, -8, B_STONE
    RAW 8, FY, -6, B_STONE
    RAW 8, FY, -7, B_WATER
    PUT 8, 112, -7, B_LAVA_FLOW
    TICKS 40
    START
    ID 8, FY, -7
    WANT B_COBBLE
    LAVA 8, 112, -7
    WANT 0
    RESULT "lava pouring onto water turns it to cobblestone"
    call ft_done
    PROC_END

TEST ft_test_wash, "fluids: plants wash away, ladders and signs hold"
ft_test_wash:
    PROC_BEGIN
    ARENA 12
    RAW 2, 110, 0, B_DIRT
    RAW 0, 110, 2, B_DIRT
    RAW 2, FY, 0, B_DANDELION
    RAW 0, FY, 2, B_SAPLING
    RAW -2, FY, 0, B_LADDER
    RAW 0, FY, -2, B_SIGN
    mov r12d, [entity_count]
    PUT 0, FY, 0, B_WATER_FLOW
    TICKS 100
    START
    WATER 2, FY, 0
    cmp eax, 0
    setge al
    and bl, al
    WATER 0, FY, 2
    cmp eax, 0
    setge al
    and bl, al
    RESULT "water washes flowers and saplings away"
    START
    ID -2, FY, 0
    WANT B_LADDER
    ID 0, FY, -2
    WANT B_SIGN
    RESULT "ladders and signs survive the water"
    xor edx, edx
    cmp [entity_count], r12d
    sete dl
    CHECK "nothing drops from the washed plants"
    ; (kept away from the floor's edge: a drop within 4 steps would draw it)
    RAW -6, 110, -6, B_DIRT
    RAW -5, 110, -6, B_DIRT
    RAW -5, FY, -6, B_ROSE
    PUT -6, FY, -6, B_LAVA_FLOW
    TICKS 40
    START
    LAVA -5, FY, -6
    WANT 2
    RESULT "lava destroys plants too"
    call ft_done
    PROC_END

; ================================================================ cost
TEST ft_test_sea, "fluids: next to a sea"
ft_test_sea:
    PROC_BEGIN
    ARENA 16
    ; a walled pool of still source water, 11 x 11
    mov r12d, -6
.x:
    mov r13d, -6
.z:
    mov r14d, B_WATER
    cmp r12d, -6
    je .wall
    cmp r12d, 6
    je .wall
    cmp r13d, -6
    je .wall
    cmp r13d, 6
    je .wall
    jmp .put
.wall:
    mov r14d, B_STONE
.put:
    RAW r12d, FY, r13d, r14d
    inc r13d
    cmp r13d, 6
    jle .z
    inc r12d
    cmp r12d, 6
    jle .x
    TICKS 20
    mov r12d, [fluids_pending]
    PUT 0, 112, 0, B_STONE           ; a change over the middle of the pool
    xor edx, edx
    cmp [fluids_pending], r12d
    sete dl
    CHECK "a change deep in a sea wakes nothing"
    PUT 6, FY, 0, B_AIR              ; open the east wall
    mov eax, [fluids_pending]
    sub eax, r12d
    START
    cmp eax, 1
    sete al
    and bl, al
    RESULT "a breach wakes only the water beside it"
    mov dword [ft_peak], 0
    TICKS 150
    START
    WATER 6, FY, 0
    WANT 1
    WATER 12, FY, 0
    WANT 7
    ID 13, FY, 0
    WANT B_AIR
    RESULT "the sea pours 7 blocks out of the breach"
    START
    ID 0, FY, 0
    WANT B_WATER
    ID 5, FY, 0
    WANT B_WATER
    WATER 5, FY, 0
    WANT 0
    mov eax, [ft_peak]
    cmp eax, 60
    setle al
    and bl, al
    RESULT "the sea stays still and the queue stays short"
    call ft_done
    PROC_END

; ================================================================ springs
TEST ft_test_spring, "fluids: springs and flows from generation"
ft_test_spring:
    PROC_BEGIN
    ARENA 12
    ; as P01 places a spring: flowing id, data 0, then a scheduled tick
    RAW -6, FY, -6, B_WATER_FLOW
    AT -6, FY, -6
    mov r9d, 5
    call sched_add
    TICKS 60
    START
    WATER -5, FY, -6
    WANT 1
    WATER -6, FY, -6
    WANT 0
    RESULT "a generated spring pours out on its scheduled tick"
    ; no callbacks and no tick: only the search of new chunks can find it
    TICKS 30
    RAW 6, FY, 6, B_WATER_FLOW
    lea rax, [chunk_slots]
    mov ecx, WCHUNKS * WCHUNKS
.unmark:
    and dword [rax + CS_FLAGS], ~0x10000
    add rax, CSLOT_SIZE
    dec ecx
    jnz .unmark
    TICKS 60
    START
    WATER 5, FY, 6
    WANT 1
    RESULT "flowing blocks of newly loaded chunks start to flow"
    PUT 6, FY, -6, B_WATER_SPRING
    TICKS 60
    START
    WATER 7, FY, -6
    WANT 1
    WATER 8, FY, -6
    WANT 2
    RESULT "an infinite water source block feeds the water around it"
    call ft_done
    PROC_END

; ================================================================ buckets
TEST ft_test_bucket, "fluids: bucket helpers"
ft_test_bucket:
    PROC_BEGIN
    ARENA 12
    START
    AT 0, FY, 0
    mov r9d, I_WATER_BUCKET
    call fluids_place
    WANT 1
    AT 0, FY, 0
    call fluids_is_source
    WANT I_WATER_BUCKET
    AT 0, FY, 0
    mov r9d, I_LAVA_BUCKET
    call fluids_place
    WANT 0                           ; already a liquid
    AT 0, 110, 0
    mov r9d, I_WATER_BUCKET
    call fluids_place
    WANT 0                           ; stone does not give way
    RESULT "a full bucket pours a source into a free cell only"
    TICKS 30
    START
    AT 1, FY, 0
    call fluids_pickup
    WANT 0                           ; flowing water cannot be scooped
    AT 0, FY, 0
    call fluids_pickup
    WANT I_WATER_BUCKET
    ID 0, FY, 0
    WANT B_AIR
    TICKS 150
    ID 1, FY, 0
    WANT B_AIR
    RESULT "an empty bucket takes the source and the flow drains"
    START
    AT 0, FY, 0
    mov r9d, I_LAVA_BUCKET
    call fluids_place
    WANT 1
    TICKS 40
    AT 1, FY, 0
    call fluids_is_source
    WANT 0
    AT 0, FY, 0
    call fluids_pickup
    WANT I_LAVA_BUCKET
    ID 0, FY, 0
    WANT B_AIR
    RESULT "lava can be poured and taken back, its flow cannot"
    call ft_done
    PROC_END

; ================================================================ currents
TEST ft_test_current, "fluids: currents"
ft_test_current:
    PROC_BEGIN 16
    ARENA 12
    xor ecx, ecx
    call ft_trench
    RAW -7, FY, 0, B_STONE
    PUT -6, FY, 0, B_WATER_FLOW
    TICKS 100
    AT -3, FY, 0
    call fluids_flow_at
    movss LV(0), xmm1
    movss LV(4), xmm2
    IN_RANGE 0.9, 1.1
    mov ebx, edx
    movss xmm0, LV(4)
    IN_RANGE -0.1, 0.1
    and ebx, edx
    movss xmm0, LV(0)
    IN_RANGE -0.1, 0.1
    and ebx, edx
    mov edx, ebx
    CHECK "water pushes the way it flows"
    RAW 0, 116, 8, B_WATER_FLOW | (8 << 8)
    AT 0, 116, 8
    call fluids_flow_at
    movaps xmm3, xmm0
    movaps xmm0, xmm1
    movss LV(0), xmm3
    IN_RANGE -1.1, -0.9
    mov ebx, edx
    movss xmm0, LV(0)
    IN_RANGE -0.1, 0.1
    and edx, ebx
    CHECK "falling water pushes down, not sideways"
    ; an item and an arrow in the stream
    mov ecx, ET_ITEM
    call entity_spawn
    mov rsi, rax
    mov ecx, ET_ARROW
    call entity_spawn
    mov rdi, rax
    mov eax, [ft_x]
    sub eax, [world_origin_x]
    sub eax, 3
    cvtsi2ss xmm1, eax
    mov eax, __float32__(0.5)
    movd xmm0, eax
    addss xmm1, xmm0
    mov eax, [ft_z]
    sub eax, [world_origin_z]
    cvtsi2ss xmm3, eax
    addss xmm3, xmm0
    mov eax, __float32__(111.1)
    movd xmm2, eax
    movss LV(0), xmm1
    movss LV(4), xmm3
    mov rcx, rsi
    call entity_set_pos
    movss xmm1, LV(0)
    movss xmm3, LV(4)
    mov eax, __float32__(111.1)
    movd xmm2, eax
    mov rcx, rdi
    call entity_set_pos
    TICKS 1
    movss xmm0, [rsi + E_VX]
    IN_RANGE 0.005, 1.0
    mov ebx, edx
    xor edx, edx
    cmp dword [rdi + E_VX], 0
    sete dl
    and edx, ebx
    CHECK "the current carries items along, but not arrows"
    mov rcx, rsi
    call entity_remove
    mov rcx, rdi
    call entity_remove
    call ft_done
    PROC_END

; ================================================================ fire
TEST ft_test_ignite, "fluids: lava sets what burns alight"
ft_test_ignite:
    PROC_BEGIN
    ARENA 8
    RAW 0, FY, 0, B_LAVA
    mov r12d, -1
.x:
    mov r13d, -1
.z:
    RAW r12d, 113, r13d, B_PLANKS
    inc r13d
    cmp r13d, 1
    jle .z
    inc r12d
    cmp r12d, 1
    jle .x
    mov ebx, 300
.try:
    mov eax, B_LAVA
    BLK_ROW rax, rax
    mov rax, [rax + BR_RTICK]
    mov r12, rax
    AT 0, FY, 0
    call r12
    dec ebx
    jnz .try
    xor r14d, r14d                   ; fires seen
    mov r12d, -3
.fx:
    mov r13d, -3
.fz:
    ID r12d, 112, r13d
    cmp eax, B_FIRE
    jne .no_fire
    inc r14d
.no_fire:
    inc r13d
    cmp r13d, 3
    jle .fz
    inc r12d
    cmp r12d, 3
    jle .fx
    xor edx, edx
    test r14d, r14d
    setnz dl
    CHECK "lava lights the air under planks"
    call ft_done
    PROC_END
