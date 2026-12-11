; Blockcraft ASM - audit of the world slice (checklist 1-48): streaming on long
; walks, save and reload, the height limit, the bottom of the world, springs,
; light and the day. Owner: auditor "world". Slot 0 only.
%include "testlib.inc"
%include "entity/entdata.inc"

extern CreateDirectoryA, RemoveDirectoryA, GetTickCount

%define EAST        1.5707964            ; yaw towards +x
%define P_FLOOR     -0.6810              ; top of the floor 2 blocks ahead
%define P_TOP       -0.3011              ; top of a block on that floor
%define P_PIT       -0.7038              ; the side of a block down a pit
%define WALK_STEPS  150                  ; of 8 blocks each: 1200 blocks
%define AW_SEED     12345
%define HASH_R      1                    ; chunks around the marks compared

section .rdata
aw_neigh:       db 0,-1,0, 0,1,0, -1,0,0, 1,0,0, 0,0,-1, 0,0,1
aw_s_tmp:       db "level.dat.tmp", 0
aw_sign:        db "AUDIT SIGN", 0, 0, 0, 0, 0, 0
                db "second row", 0, 0, 0, 0, 0, 0
                db "third", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
                db "fourth", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
; ids generation may leave in a chunk: air stone grass dirt bedrock, water,
; lava, sand, gravel, ores, log, leaves, flowers, mushrooms
aw_allowed:     dq (1 << B_AIR) | (1 << B_STONE) | (1 << B_GRASS) | (1 << B_DIRT) | (1 << B_BEDROCK) | (1 << B_WATER_FLOW) | (1 << B_WATER) | (1 << B_LAVA_FLOW) | (1 << B_LAVA) | (1 << B_SAND) | (1 << B_GRAVEL) | (1 << B_GOLD_ORE) | (1 << B_IRON_ORE) | (1 << B_COAL_ORE) | (1 << B_LOG) | (1 << B_LEAVES) | (1 << B_DANDELION) | (1 << B_ROSE) | (1 << B_MUSH_BROWN) | (1 << B_MUSH_RED) | (1 << B_DIAMOND_ORE)

section .bss
alignb 4096
aw_buf:         resb CHUNKBUF_SIZE
aw_path:        resb 400
aw_hashes:      resd (2 * HASH_R + 1) * (2 * HASH_R + 1)
aw_pcx:         resd 1                   ; chunk of the marks
aw_pcz:         resd 1
aw_mx:          resd 1                   ; the marks: x of the chest, z
aw_mz:          resd 1
aw_bad_area:    resd 1
aw_bad_light:   resd 1
aw_bad_ids:     resd 1
aw_bad_origin:  resd 1

section .text

; ---------------------------------------------------------------- helpers
; eax = chunk x, edx = chunk z of the player
aw_chunk:
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    sar eax, CHUNK_BITS
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    add edx, [world_origin_z]
    sar edx, CHUNK_BITS
    ret

; eax = chunks in range that are missing or (not on the rim) unpopulated
aw_check_area:
    PROC_BEGIN
    call aw_chunk
    mov r12d, eax
    mov r13d, edx
    mov r14d, [load_radius]
    xor r15d, r15d
    mov esi, r14d
    neg esi
.dz:
    mov edi, r14d
    neg edi
.dx:
    lea ecx, [r12 + rdi]
    lea edx, [r13 + rsi]
    call slot_ptr
    lea ecx, [r12 + rdi]
    cmp [rax + CS_CX], ecx
    jne .bad
    lea ecx, [r13 + rsi]
    cmp [rax + CS_CZ], ecx
    jne .bad
    cmp dword [rax + CS_STATE], CSS_READY
    jne .bad
    mov ecx, edi
    neg ecx
    cmovs ecx, edi
    mov edx, esi
    neg edx
    cmovs edx, esi
    cmp ecx, edx
    cmovl ecx, edx
    cmp ecx, r14d
    jge .ok
    test dword [rax + CS_FLAGS], CSF_POPULATED
    jnz .ok
.bad:
    inc r15d
.ok:
    inc edi
    cmp edi, r14d
    jle .dx
    inc esi
    cmp esi, r14d
    jle .dz
    mov eax, r15d
    PROC_END

; eax = cells of the loaded chunk (ecx, edx) that break the light rule
aw_check_light:
    PROC_BEGIN 64                    ; 0 count, 4 x0, 8 z0, 12 sky, 16 block,
    shl ecx, CHUNK_BITS              ; 20 opacity, 24 emit, 28 neighbour
    shl edx, CHUNK_BITS
    mov LV(4), ecx
    mov LV(8), edx
    mov dword LV(0), 0
    xor ebx, ebx                     ; cell y << 8 | z << 4 | x
.cell:
    mov r12d, ebx
    and r12d, 15
    add r12d, LV(4)                  ; x
    mov r13d, ebx
    shr r13d, 8                      ; y
    mov r14d, ebx
    shr r14d, 4
    and r14d, 15
    add r14d, LV(8)                  ; z
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    lea rcx, [blk_opacity]
    movzx edx, byte [rcx + rax]
    cmp edx, 1
    adc edx, 0
    mov LV(20), edx
    lea rcx, [blk_emit]
    movzx edx, byte [rcx + rax]
    mov LV(24), edx
    mov dword LV(12), 0
    mov dword LV(16), 0
    xor esi, esi                     ; neighbour
.neighbour:
    lea rax, [aw_neigh]
    imul ecx, esi, 3
    movsx edi, byte [rax + rcx]
    add edi, r12d                    ; nx
    movsx r15d, byte [rax + rcx + 1]
    add r15d, r13d                   ; ny
    movsx ebp, byte [rax + rcx + 2]
    add ebp, r14d                    ; nz
    test r15d, r15d
    js .next
    cmp r15d, WORLD_H
    jl .inside
    mov dword LV(12), 15             ; open sky above the world
    jmp .next
.inside:
    mov ecx, edi
    mov r8d, ebp
    call world_is_loaded
    test eax, eax
    jz .next
    mov ecx, edi
    mov edx, r15d
    mov r8d, ebp
    call get_light
    mov ecx, eax
    shr ecx, 4
    cmp ecx, LV(12)
    jle .sky_kept
    mov LV(12), ecx
.sky_kept:
    and eax, 15
    cmp eax, LV(16)
    jle .next
    mov LV(16), eax
.next:
    inc esi
    cmp esi, 6
    jb .neighbour
    ; expected block light
    mov eax, LV(16)
    sub eax, LV(20)
    cmp eax, LV(24)
    cmovl eax, LV(24)
    xor ecx, ecx
    test eax, eax
    cmovs eax, ecx
    mov LV(16), eax
    ; expected sky light
    mov eax, LV(12)
    sub eax, LV(20)
    xor ecx, ecx
    test eax, eax
    cmovs eax, ecx
    mov LV(12), eax
    mov ecx, r12d
    mov r8d, r14d
    call world_hmap_get
    cmp r13d, eax
    jl .covered
    mov dword LV(12), 15
.covered:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_light
    mov ecx, LV(12)
    shl ecx, 4
    or ecx, LV(16)
    cmp eax, ecx
    je .fine
    inc dword LV(0)
.fine:
    inc ebx
    cmp ebx, CHUNK_CELLS
    jb .cell
    mov eax, LV(0)
    PROC_END

; eax = things in chunk (ecx, edx) generation must not make: other blocks and
; trunks of more than 6 logs
aw_check_ids:
    PROC_BEGIN
    mov r8d, edx
    mov edx, ecx
    lea rcx, [aw_buf]
    call chunk_buf_from_window
    lea rsi, [aw_buf + CB_BLOCKS]
    mov r9, [aw_allowed]
    xor r15d, r15d                   ; count
    xor ebx, ebx                     ; column
.column:
    xor r12d, r12d                   ; log run
    xor edi, edi                     ; y
.y:
    mov eax, edi
    shl eax, 8
    or eax, ebx
    movzx eax, byte [rsi + rax]
    cmp eax, 64
    jae .odd
    bt r9, rax
    jc .known
.odd:
    inc r15d
.known:
    cmp eax, B_LOG
    jne .no_log
    inc r12d
    cmp r12d, 7
    jne .next
    inc r15d
    jmp .next
.no_log:
    xor r12d, r12d
.next:
    inc edi
    cmp edi, WORLD_H
    jb .y
    inc ebx
    cmp ebx, 256
    jb .column
    mov eax, r15d
    PROC_END

; eax = hash of the blocks and data of loaded chunk (ecx, edx)
aw_hash:
    PROC_BEGIN
    mov r8d, edx
    mov edx, ecx
    lea rcx, [aw_buf]
    call chunk_buf_from_window
    lea rcx, [aw_buf + CB_BLOCKS]
    mov edx, CB_LIGHT - CB_BLOCKS
    call fnv1a
    PROC_END

; ecx = 0 remember the chunks around the marks, 1 eax = how many differ now
aw_hash_area:
    PROC_BEGIN
    mov r15d, ecx
    xor r14d, r14d                   ; differing
    xor ebx, ebx
.chunk:
    mov eax, ebx
    xor edx, edx
    mov ecx, 2 * HASH_R + 1
    div ecx
    lea ecx, [rdx - HASH_R]
    add ecx, [aw_pcx]
    lea edx, [rax - HASH_R]
    add edx, [aw_pcz]
    call aw_hash
    lea rcx, [aw_hashes]
    test r15d, r15d
    jnz .compare
    mov [rcx + rbx * 4], eax
    jmp .next
.compare:
    cmp [rcx + rbx * 4], eax
    je .next
    inc r14d
.next:
    inc ebx
    cmp ebx, (2 * HASH_R + 1) * (2 * HASH_R + 1)
    jb .chunk
    mov eax, r14d
    PROC_END

; walk ecx steps of edx blocks along x: stream, tick, and look around now and
; then (as the main loop does, only faster)
aw_walk:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    xor ebx, ebx                     ; step
.step:
    cvtsi2ss xmm0, r13d
    addss xmm0, [player_x]
    movss [player_x], xmm0
    mov dword [player_y], __float32__(120.0)
    mov dword [vel_y], 0
    call chunks_load_sync
    call aw_chunk
    sub eax, [aw_pcx]
    mov ecx, eax
    neg eax
    cmovs eax, ecx
    cmp eax, 8
    jle .no_tick                     ; water by the marks must not flow on
    call game_tick
    call game_tick
.no_tick:
    mov eax, ebx
    xor edx, edx
    mov ecx, 30
    div ecx
    cmp edx, 29
    jne .next
    call aw_check_area
    add [aw_bad_area], eax
    call aw_chunk
    mov ecx, eax
    call aw_check_light
    add [aw_bad_light], eax
    call aw_chunk
    mov ecx, eax
    add edx, [load_radius]
    dec edx
    call aw_check_light
    add [aw_bad_light], eax
    call aw_chunk
    cmp eax, [aw_pcx]
    je .marks_chunk
    mov ecx, eax
    call aw_check_ids
    add [aw_bad_ids], eax
.marks_chunk:
    ; the origin stays near the player
    movss xmm0, [player_x]
    mulss xmm0, xmm0
    sqrtss xmm0, xmm0
    cvttss2si eax, xmm0
    cmp eax, 160
    jl .next
    inc dword [aw_bad_origin]
.next:
    inc ebx
    cmp ebx, r12d
    jb .step
    PROC_END

; stone platform under the marks and the marks themselves
aw_make_marks:
    PROC_BEGIN 16
    xor ebx, ebx
.floor:
    mov ecx, [aw_mx]
    add ecx, ebx
    mov edx, 99
    mov r8d, [aw_mz]
    mov r9d, B_STONE
    call set_block
    inc ebx
    cmp ebx, 8
    jb .floor
    ; a chest with two stacks
    mov ecx, [aw_mx]
    mov edx, 100
    mov r8d, [aw_mz]
    mov r9d, B_CHEST
    call set_block
    mov ecx, [aw_mx]
    mov edx, 100
    mov r8d, [aw_mz]
    call tileents_chest
    mov rbx, rax
    mov rcx, rbx
    mov edx, I_DIAMOND
    mov r8d, 17
    xor r9d, r9d
    call inv_set
    lea rcx, [rbx + 26 * STACK_SIZE]
    mov edx, I_IRON_PICK
    mov r8d, 1
    mov r9d, 5
    call inv_set
    mov ecx, [aw_mx]
    mov r8d, [aw_mz]
    call tileents_changed
    ; a sign
    mov ecx, [aw_mx]
    add ecx, 2
    mov edx, 100
    mov r8d, [aw_mz]
    mov r9d, B_SIGN
    call set_block
    mov ecx, [aw_mx]
    add ecx, 2
    mov edx, 100
    mov r8d, [aw_mz]
    lea r9, [aw_sign]
    call tileents_sign_set
    ; a torch
    mov ecx, [aw_mx]
    add ecx, 4
    mov edx, 100
    mov r8d, [aw_mz]
    mov r9d, B_TORCH
    call set_block
    ; a tool lying there
    mov eax, [aw_mx]
    add eax, 6
    sub eax, [world_origin_x]
    cvtsi2ss xmm0, eax
    addss xmm0, [aw_f_half]
    movss [itement_pos], xmm0
    mov dword [itement_pos + 4], __float32__(100.0)
    mov eax, [aw_mz]
    sub eax, [world_origin_z]
    cvtsi2ss xmm0, eax
    addss xmm0, [aw_f_half]
    movss [itement_pos + 8], xmm0
    mov ecx, I_GOLD_PICK
    mov edx, 1
    mov r8d, 7
    call itement_spawn
    test rax, rax
    jz .done
    or dword [rax + E_FLAGS], EF_NOGRAV
    mov dword [rax + E_VX], 0
    mov dword [rax + E_VY], 0
    mov dword [rax + E_VZ], 0
.done:
    PROC_END

; eax = marks that are not as they were left (0 = all there)
aw_check_marks:
    PROC_BEGIN
    xor r15d, r15d
    ; chest
    mov ecx, [aw_mx]
    mov edx, 100
    mov r8d, [aw_mz]
    call tileents_chest
    test rax, rax
    jz .no_chest
    cmp word [rax + ST_ID], I_DIAMOND
    jne .no_chest
    cmp byte [rax + ST_COUNT], 17
    jne .no_chest
    cmp word [rax + 26 * STACK_SIZE + ST_ID], I_IRON_PICK
    jne .no_chest
    cmp word [rax + 26 * STACK_SIZE + ST_DMG], 5
    je .sign
.no_chest:
    inc r15d
.sign:
    mov ecx, [aw_mx]
    add ecx, 2
    mov edx, 100
    mov r8d, [aw_mz]
    call tileents_sign_text
    test rax, rax
    jz .no_sign
    mov rsi, rax
    lea rdi, [aw_sign]
    mov ecx, 64
    repe cmpsb
    je .torch
.no_sign:
    inc r15d
.torch:
    mov ecx, [aw_mx]
    add ecx, 4
    mov edx, 100
    mov r8d, [aw_mz]
    call get_block
    cmp eax, B_TORCH
    jne .no_torch
    mov ecx, [aw_mx]
    add ecx, 4
    mov edx, 101
    mov r8d, [aw_mz]
    call get_light
    and eax, 15
    cmp eax, 13
    je .item
.no_torch:
    inc r15d
.item:
    ; exactly one dropped gold pickaxe (stack at E_DATA: id first)
    lea rbx, [entities]
    xor esi, esi
    xor edi, edi
.entity:
    test dword [rbx + E_FLAGS], EF_ACTIVE
    jz .other
    cmp dword [rbx + E_TYPE], ET_ITEM
    jne .other
    cmp word [rbx + IT_ID], I_GOLD_PICK
    jne .other
    cmp word [rbx + IT_DMG], 7
    jne .other
    inc edi
.other:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .entity
    cmp edi, 1
    je .done
    inc r15d
.done:
    mov eax, r15d
    PROC_END

; a new world in slot 0 as game_open_world makes it (but a fixed seed, so
; that every run sees the same land), radius ecx
aw_open_fresh:
    PROC_BEGIN
    mov ebx, ecx
    call ui_close_all
    xor ecx, ecx
    call save_delete_world
    mov [load_radius], ebx
    call chunks_reset
    xor ecx, ecx
    call save_select_slot
    mov ecx, AW_SEED
    call game_new_world
    call save_level_write
    mov dword [captured], 1
    mov dword [game_paused], 0
    PROC_END

aw_delete:
    sub rsp, 40
    xor ecx, ecx
    call save_delete_world
    call save_disable
    add rsp, 40
    ret

; run ecx game ticks
aw_ticks:
    PROC_BEGIN
    mov ebx, ecx
.tick:
    call game_tick
    dec ebx
    jnz .tick
    PROC_END

section .rdata
aw_f_half:      dd 0.5

section .text

; ================================================================ long walk
TEST aw_long_walk, "audit world: a long walk streams, keeps and brings back"
aw_long_walk:
    PROC_BEGIN
    mov dword [random_ticks_per_chunk], 0
    mov ecx, 4
    call aw_open_fresh
    mov dword [aw_bad_area], 0
    mov dword [aw_bad_light], 0
    mov dword [aw_bad_ids], 0
    mov dword [aw_bad_origin], 0
    ; the player waits in the air above the spawn; water settles
    mov dword [player_y], __float32__(120.0)
    mov ecx, 500
.settle:
    mov ebx, ecx
    mov dword [player_y], __float32__(120.0)
    call game_tick
    mov ecx, ebx
    dec ecx
    jnz .settle
    call chunks_load_sync
    call aw_chunk
    mov [aw_pcx], eax
    mov [aw_pcz], edx
    shl eax, 4
    add eax, 4
    mov [aw_mx], eax
    shl edx, 4
    add edx, 6
    mov [aw_mz], edx
    call aw_make_marks
    call aw_check_marks
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "audit world: the marks are in place before the walk"
    xor ecx, ecx
    call aw_hash_area
    mov ecx, WALK_STEPS
    mov edx, 8
    call aw_walk
    mov ecx, [aw_mx]
    mov r8d, [aw_mz]
    call world_is_loaded
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "audit world: the spawn chunk is unloaded 1200 blocks out"
    mov ecx, WALK_STEPS
    mov edx, -8
    call aw_walk
    cmp dword [aw_bad_area], 0
    sete dl
    movzx edx, dl
    CHECK "audit world: every chunk in range loaded and populated on the way"
    cmp dword [aw_bad_origin], 0
    sete dl
    movzx edx, dl
    CHECK "audit world: the floating origin follows the player"
    cmp dword [aw_bad_light], 0
    sete dl
    movzx edx, dl
    CHECK "audit world: light stays consistent while streaming"
    cmp dword [aw_bad_ids], 0
    sete dl
    movzx edx, dl
    CHECK "audit world: generation makes only Infdev blocks and small trees"
    mov ecx, 1
    call aw_hash_area
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "audit world: the land around the marks comes back identical"
    call aw_check_marks
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "audit world: chest, sign, torch and dropped tool survive the walk"
    ; save, then open the world again from disk
    call game_save
    mov ebx, eax
    xor ecx, ecx
    call game_open_world
    and ebx, eax
    mov edx, ebx
    CHECK "audit world: the walked world saves and opens again"
    mov dword [player_y], __float32__(120.0)
    call aw_check_marks
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "audit world: the marks are there after reopening"
    mov ecx, 1
    call aw_hash_area
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "audit world: and so is the land"
    call aw_delete
    PROC_END

; ================================================================ jumps
; eax = 1 if after loading around block x ecx, z edx everything in range is
; there and lit
aw_jump_check:
    PROC_BEGIN
    mov r8d, edx
    mov edx, 110
    call game_teleport
    call chunks_load_sync
    mov ebx, eax                     ; loaded in time
    call aw_check_area
    test eax, eax
    jnz .no
    call aw_chunk
    mov ecx, eax
    call aw_check_light
    test eax, eax
    jnz .no
    test ebx, ebx
    jz .no
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; jump somewhere and stream one frame only: jobs stay in flight
%macro HOP 2
    mov ecx, %1
    mov edx, 110
    mov r8d, %2
    call game_teleport
    call chunks_update
%endmacro

TEST aw_jumps, "audit world: far jumps with jobs in flight, far lands"
aw_jumps:
    PROC_BEGIN
    mov dword [random_ticks_per_chunk], 0
    mov ecx, 3
    call aw_open_fresh
    ; a brick at home
    xor ecx, ecx
    mov edx, 110
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov ecx, 3
    mov edx, 119
    mov r8d, 3
    mov r9d, B_BRICK
    call world_set
    mov r12d, 12
.hops:
    HOP 5000, 0
    HOP 5128, 64                     ; shares window slots with the first
    HOP 0, 0
    HOP -3000000, 7000000
    HOP 512, 512
    dec r12d
    jnz .hops
    mov ecx, 5000
    xor edx, edx
    call aw_jump_check
    mov edx, eax
    CHECK "audit world: everything loads after jumping with jobs in flight"
    mov ecx, -3000000
    mov edx, 7000000
    call aw_jump_check
    mov edx, eax
    CHECK "audit world: and millions of blocks out in negative x"
    ; far lands
    mov ecx, 12550900
    mov edx, 20
    call aw_jump_check
    mov edx, eax
    CHECK "audit world: the far lands stream and light"
    mov ecx, 12550900
    mov edx, 121
    mov r8d, 20
    mov r9d, B_GLASS
    call world_set
    ; stand on the glass and walk with the keys
    mov ecx, 12550900
    mov edx, 121
    mov r8d, 24
    mov r9d, B_GLASS
    call world_set
    mov r12d, 20
.floor:
    mov ecx, 12550900
    mov edx, 121
    mov r9d, B_GLASS
    mov r8d, r12d
    call world_set
    inc r12d
    cmp r12d, 28
    jbe .floor
    mov eax, 12550900
    sub eax, [world_origin_x]
    cvtsi2ss xmm0, eax
    addss xmm0, [aw_f_half]
    movss [player_x], xmm0
    mov dword [player_y], __float32__(122.001)
    mov eax, 20
    sub eax, [world_origin_z]
    cvtsi2ss xmm0, eax
    addss xmm0, [aw_f_half]
    movss [player_z], xmm0
    mov dword [yaw], 0               ; towards +z
    mov dword [pitch], 0
    mov dword [vel_x], 0
    mov dword [vel_y], 0
    mov dword [vel_z], 0
    RUN 10
    movss xmm0, [player_z]
    movss [aw_hashes], xmm0
    SEND WM_KEYDOWN, 'W'
    RUN 45
    SEND WM_KEYUP, 'W'
    movss xmm0, [player_z]
    subss xmm0, [aw_hashes]
    IN_RANGE 1.5, 5.0
    mov ebx, edx
    movss xmm0, [player_y]
    IN_RANGE 121.9, 122.1
    and edx, ebx
    CHECK "audit world: walking on a block works in the far lands"
    call game_save
    mov ebx, eax
    HOP 0, 0
    xor ecx, ecx
    call game_open_world
    and ebx, eax
    mov ecx, 12550900
    mov edx, 121
    mov r8d, 22
    call get_block
    cmp eax, B_GLASS
    sete al
    movzx eax, al
    and ebx, eax
    ; the player stands there again
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    cmp eax, 12550900
    sete al
    movzx eax, al
    and ebx, eax
    mov edx, ebx
    CHECK "audit world: saving and reopening in the far lands"
    mov ecx, 3
    mov edx, 3
    call aw_jump_check
    mov ecx, 3
    mov edx, 119
    mov r8d, 3
    call get_block
    xor edx, edx
    cmp eax, B_BRICK
    sete dl
    CHECK "audit world: the block placed at home is still there"
    call aw_delete
    PROC_END

; ================================================================ height
; hold ecx x edx in hotbar slot 0
aw_hold:
    PROC_BEGIN
    mov r8d, edx
    mov edx, ecx
    lea rcx, [inv_main]
    xor r9d, r9d
    call inv_set
    mov dword [slot], 0
    PROC_END

%macro CLICK_R 0
    SEND WM_RBUTTONDOWN, 0
    RUN 1
    SEND WM_RBUTTONUP, 0
    RUN 20
%endmacro

; fill the box x0..x1, y0..y1, z0..z1 (arguments) with block %7
%macro FILL 7
    mov r12d, %1
%%x:
    mov r13d, %3
%%y:
    mov r14d, %5
%%z:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, %7
    call world_set
    inc r14d
    cmp r14d, %6
    jle %%z
    inc r13d
    cmp r13d, %4
    jle %%y
    inc r12d
    cmp r12d, %2
    jle %%x
%endmacro

TEST aw_height, "audit world: the height limit and the bottom of the world"
aw_height:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 2
    call t_world
    mov dword [random_ticks_per_chunk], 0
    xor ecx, ecx
    mov edx, 126
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    FILL -3, 4, 125, 127, -2, 2, B_AIR
    FILL -3, 4, 125, 125, -2, 2, B_STONE
    STAND 0.5, 126.001, 0.5, EAST, P_FLOOR
    RUN 20
    mov ecx, B_STONE
    mov edx, 10
    call aw_hold
    CLICK_R
    BLOCK_IS 2, 126, 0, B_STONE
    CHECK "audit world: a block is placed at y = 126"
    mov dword [pitch], __float32__(P_TOP)
    CLICK_R
    BLOCK_IS 2, 127, 0, B_STONE
    CHECK "audit world: and one on top of it at y = 127"
    ; from one block higher, click the top of the y = 127 block
    FILL 0, 0, 126, 126, 0, 0, B_STONE
    STAND 0.5, 127.001, 0.5, EAST, P_TOP
    RUN 20
    CLICK_R
    cmp byte [inv_main + ST_COUNT], 8
    sete dl
    movzx edx, dl
    mov ebx, edx
    mov ecx, 2
    mov edx, 128
    xor r8d, r8d
    call get_block
    xor edx, edx
    test eax, eax
    sete dl
    and edx, ebx
    CHECK "audit world: nothing is placed above y = 127"
    ; ---- the lowest layer
    xor ecx, ecx
    mov edx, 2
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    FILL -2, 4, 1, 6, -2, 2, B_AIR
    FILL -2, 4, 0, 0, -2, 2, B_BEDROCK
    FILL 2, 2, 0, 0, 0, 0, B_AIR
    STAND 0.5, 1.001, 0.5, EAST, P_PIT
    RUN 20
    mov ecx, B_STONE
    mov edx, 10
    call aw_hold
    CLICK_R
    BLOCK_IS 2, 0, 0, B_STONE
    CHECK "audit world: a block can be placed in the lowest layer"
    ; ---- falling out of the world
    FILL 0, 0, 0, 0, 0, 0, B_AIR
    STAND 0.5, 1.001, 0.5, EAST, 0.0
    mov dword [p_health], 20
    RUN 600
    movss xmm0, [player_y]
    IN_RANGE -100000.0, -64.0
    CHECK "audit world: the player falls out of the bottom"
    ; from the void, looking up, the underside of the world is there
    mov dword [player_y], __float32__(-6.0)
    mov dword [vel_y], 0
    mov dword [pitch], __float32__(1.0)
    call render_frame
    mov ecx, [zbuf + (SCR_H / 2 * SCR_W + SCR_W / 2) * 4]
    movd xmm0, ecx
    IN_RANGE 1.0, 12.0
    CHECK "audit world: and sees the world above it"
    mov dword [player_y], __float32__(-90.0)
    cmp dword [p_health], 20
    sete dl
    movzx edx, dl
    mov ebx, edx
    cmp dword [p_dead], 0
    sete dl
    movzx edx, dl
    and edx, ebx
    CHECK "audit world: and does not die of it"
    PROC_END

; ================================================================ springs
; a rock niche round cell (ecx, 100, 0), open to +x, over a floor
aw_niche:
    PROC_BEGIN
    mov ebx, ecx
    lea esi, [rbx + 6]
    lea edi, [rbx - 1]
    FILL edi, esi, 99, 102, -1, 1, B_AIR
    FILL edi, esi, 99, 99, -1, 1, B_STONE
    FILL edi, edi, 100, 100, 0, 0, B_STONE
    FILL ebx, ebx, 100, 100, -1, -1, B_STONE
    FILL ebx, ebx, 100, 100, 1, 1, B_STONE
    FILL ebx, ebx, 101, 101, 0, 0, B_STONE
    PROC_END

; the spring itself, written as generation writes it (id ecx at x edx)
aw_spring:
    PROC_BEGIN
    mov r9d, ecx
    mov ecx, edx
    mov edx, 100
    xor r8d, r8d
    call world_set_raw
    PROC_END

TEST aw_springs, "audit world: generated springs pour, also after a reload"
aw_springs:
    PROC_BEGIN
    mov dword [random_ticks_per_chunk], 0
    mov ecx, 2
    call aw_open_fresh
    xor ecx, ecx
    mov edx, 105
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov ecx, 2
    call aw_niche
    mov ecx, 20
    call aw_ticks
    mov ecx, B_WATER_FLOW
    mov edx, 2
    call aw_spring
    mov ecx, 2
    mov edx, 100
    xor r8d, r8d
    mov r9d, 5
    call sched_add                   ; as gen_populate does
    mov ecx, 40
    call aw_ticks
    mov ecx, 3
    mov edx, 100
    xor r8d, r8d
    call get_block
    sub eax, B_WATER_FLOW            ; flowing, or settled into still water
    cmp eax, 1
    setbe dl
    movzx edx, dl
    CHECK "audit world: a water spring pours out of the rock"
    ; one whose tick is gone with the session that made it
    mov ecx, -10
    call aw_niche
    mov ecx, 10
    call aw_ticks
    mov ecx, B_LAVA_FLOW
    mov edx, -10
    call aw_spring
    call game_save
    xor ecx, ecx
    call game_open_world
    mov ecx, 100
    call aw_ticks
    mov ecx, -9
    mov edx, 100
    xor r8d, r8d
    call get_block
    sub eax, B_LAVA_FLOW
    cmp eax, 1
    setbe dl
    movzx edx, dl
    CHECK "audit world: a lava spring that never ran flows after a reload"
    call aw_delete
    PROC_END

; ================================================================ persistence
; eax = number of live entities of type ecx
aw_count:
    xor eax, eax
    lea rdx, [entities]
    mov r8d, ENT_MAX
.next:
    test dword [rdx + E_FLAGS], EF_ACTIVE
    jz .skip
    test dword [rdx + E_FLAGS], EF_DEAD
    jnz .skip
    cmp [rdx + E_TYPE], ecx
    jne .skip
    inc eax
.skip:
    add rdx, ENT_SIZE
    dec r8d
    jnz .next
    ret

TEST aw_persist, "audit world: arrows go, a crowded chunk stays whole"
aw_persist:
    PROC_BEGIN
    mov dword [random_ticks_per_chunk], 0
    mov ecx, 2
    call aw_open_fresh
    xor ecx, ecx
    mov edx, 110
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    FILL -2, 4, 109, 109, -2, 2, B_STONE
    ; shoot an arrow with the bow
    STAND 0.5, 110.001, 0.5, EAST, 0.3
    mov ecx, I_BOW
    mov edx, 1
    call aw_hold
    lea rcx, [inv_main + STACK_SIZE]
    mov edx, I_ARROW
    mov r8d, 5
    xor r9d, r9d
    call inv_set
    SEND WM_RBUTTONDOWN, 0
    RUN 1
    SEND WM_RBUTTONUP, 0
    RUN 2
    mov ecx, ET_ARROW
    call aw_count
    cmp eax, 1
    sete dl
    movzx edx, dl
    CHECK "audit world: the bow shoots an arrow"
    ; 200 tools lying in one chunk
    mov ebx, 200
.drop:
    mov dword [itement_pos], __float32__(8.5)
    mov dword [itement_pos + 4], __float32__(118.0)
    mov dword [itement_pos + 8], __float32__(8.5)
    mov ecx, I_IRON_SWORD
    mov edx, 1
    xor r8d, r8d
    call itement_spawn
    test rax, rax
    jz .dropped
    or dword [rax + E_FLAGS], EF_NOGRAV
    mov dword [rax + E_VX], 0
    mov dword [rax + E_VY], 0
    mov dword [rax + E_VZ], 0
.dropped:
    dec ebx
    jnz .drop
    call game_save
    xor ecx, ecx
    call game_open_world
    mov ecx, ET_ARROW
    call aw_count
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "audit world: an arrow does not come back after reloading"
    mov ecx, ET_ITEM
    call aw_count
    cmp eax, 200
    sete dl
    movzx edx, dl
    CHECK "audit world: 200 things lying in one chunk all come back"
    call aw_delete
    PROC_END

; ================================================================ no level file
TEST aw_no_level, "audit world: nothing is lost while level.dat cannot be made"
aw_no_level:
    PROC_BEGIN
    mov dword [random_ticks_per_chunk], 0
    call ui_close_all
    xor ecx, ecx
    call save_delete_world
    mov dword [load_radius], 2
    call chunks_reset
    xor ecx, ecx
    call save_select_slot
    ; a folder where the new level file should go: writing it fails
    lea rcx, [aw_path]
    lea rdx, [world_dir]
    call str_copy
    mov rcx, rax
    lea rdx, [aw_s_tmp]
    call str_copy
    lea rcx, [aw_path]
    xor edx, edx
    call CreateDirectoryA
    mov ecx, 12345
    lea rdx, [player_spawn_centre]
    call game_new_world_at
    call save_level_write
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "audit world: (the level file cannot be written)"
    mov ecx, 3
    mov edx, 119
    mov r8d, 3
    mov r9d, B_BRICK
    call world_set
    ; away (16 chunks: other window slots) and back
    mov ecx, 256
    mov edx, 110
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    xor ecx, ecx
    mov edx, 110
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    BLOCK_IS 3, 119, 3, B_BRICK
    CHECK "audit world: a change survives walking away without a level file"
    ; 32 chunks away the new chunks want the very slots of the unsaved ones
    mov ecx, 512
    mov edx, 110
    xor r8d, r8d
    call game_teleport
    call GetTickCount
    mov ebx, eax
    call chunks_load_sync
    call GetTickCount
    sub eax, ebx
    cmp eax, 20000
    setb dl
    movzx edx, dl
    CHECK "audit world: loading gives up when unsaved chunks are in the way"
    xor ecx, ecx
    mov edx, 110
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov ecx, 3
    mov edx, 119
    mov r8d, 3
    call get_block
    cmp eax, B_BRICK
    sete dl
    movzx edx, dl
    CHECK "audit world: and the change is still not lost"
    ; the disk takes it again: everything is written
    lea rcx, [aw_path]
    call RemoveDirectoryA
    call game_save
    mov ebx, eax
    xor ecx, ecx
    call game_open_world
    and ebx, eax
    mov ecx, 3
    mov edx, 119
    mov r8d, 3
    call get_block
    cmp eax, B_BRICK
    sete al
    movzx eax, al
    and ebx, eax
    mov edx, ebx
    CHECK "audit world: and is written once the level file can be"
    call aw_delete
    PROC_END

; ================================================================ the day
TEST aw_day, "audit world: the day passes, is saved, and nights are dim"
aw_day:
    PROC_BEGIN
    mov ecx, 2
    call aw_open_fresh
    mov rbx, [world_time]
    RUN 600                          ; 10 s of play
    mov rax, [world_time]
    sub rax, rbx
    cmp rax, 198
    setge dl
    movzx edx, dl
    cmp rax, 201
    setle al
    movzx eax, al
    and edx, eax
    CHECK "audit world: 20 ticks of the day pass each second"
    mov qword [world_time], 18000
    call game_tick
    xor ecx, ecx
    mov edx, 110
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    FILL 3, 3, 119, 119, 3, 3, B_STONE
    mov ecx, 3
    mov edx, 120
    mov r8d, 3
    call light_level_at
    cmp eax, 4
    sete dl
    movzx edx, dl
    CHECK "audit world: open sky gives light 4 at midnight"
    call game_save
    mov qword [world_time], 6000
    call sky_tick
    xor ecx, ecx
    call game_open_world
    mov rax, [world_time]
    cmp rax, 18001
    sete dl
    movzx edx, dl
    mov ebx, edx
    cmp dword [sky_darken], 11
    sete dl
    movzx edx, dl
    and edx, ebx
    CHECK "audit world: the time of day is saved with the world"
    call aw_delete
    PROC_END
