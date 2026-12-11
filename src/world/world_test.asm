; Blockcraft ASM - tests of the world window, streaming, files and hooks.
; Owner: ARCH.
%include "testlib.inc"

extern GetFileAttributesA

%define TEST_SEED 12345

section .bss
alignb 16
gbuf1:      resb CHUNKBUF_SIZE
gbuf2:      resb CHUNKBUF_SIZE
path_buf:   resb 400
junk:       resb 128
calls_nb:   resd 1
calls_add:  resd 1
calls_tick: resd 1
calls_rt:   resd 1
mark_x:     resd 1
mark_z:     resd 1

section .text

; eax = absolute block x / z under the player
player_block_x:
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    ret
player_block_z:
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    ret

; move the player ecx blocks along +x (relative) and stream until loaded
walk_far:
    PROC_BEGIN
    cvtsi2ss xmm0, ecx
    addss xmm0, [player_x]
    movss [player_x], xmm0
    mov dword [player_y], __float32__(120.0)
    call chunks_load_sync
    PROC_END

TEST test_stream, "world: streaming follows the player"
test_stream:
    PROC_BEGIN 16
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    call chunks_pending
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "every chunk within the radius is loaded and populated"
    call player_block_x
    mov ebx, eax
    call player_block_z
    mov esi, eax
    lea ecx, [rbx + 40]
    lea r8d, [rsi - 40]
    call world_is_loaded
    mov edi, eax
    lea ecx, [rbx + 200]
    mov r8d, esi
    call world_is_loaded
    xor edx, edx
    cmp edi, 1
    jne .near_done
    test eax, eax
    sete dl
.near_done:
    CHECK "near chunks are loaded, far ones are not"
    mov r12d, [world_origin_x]
    mov ecx, 300
    call walk_far
    call player_block_x
    mov ecx, eax
    call player_block_z
    mov r8d, eax
    call world_is_loaded
    mov r13d, eax
    mov ecx, ebx                     ; where the player started
    mov r8d, esi
    call world_is_loaded
    xor edx, edx
    test eax, eax
    jnz .moved_done
    test r13d, r13d
    jz .moved_done
    cmp r12d, [world_origin_x]
    je .moved_done
    movss xmm0, [player_x]
    IN_RANGE -128.0, 128.0
.moved_done:
    CHECK "walking 300 blocks loads new chunks, unloads old ones, moves the origin"
    PROC_END

TEST test_persist, "world: changes survive unloading and reloading"
test_persist:
    PROC_BEGIN 32
    mov dword [load_radius], 3
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call game_open_world
    mov dword [captured], 1
    ; mark: a brick high above the player, a pig with 7 hp next to it
    call player_block_x
    mov [mark_x], eax
    call player_block_z
    mov [mark_z], eax
    mov ecx, [mark_x]
    mov edx, 125
    mov r8d, [mark_z]
    mov r9d, B_BRICK
    call set_block
    mov ecx, ET_PIG
    call entity_spawn
    mov rbx, rax
    mov eax, [player_x]
    mov [rbx + E_X], eax
    mov dword [rbx + E_Y], __float32__(126.0)
    mov eax, [player_z]
    mov [rbx + E_Z], eax
    mov dword [rbx + E_HEALTH], 7
    or dword [rbx + E_FLAGS], EF_NOGRAV
    mov ecx, 400
    call walk_far
    mov ecx, [mark_x]
    mov r8d, [mark_z]
    call world_is_loaded
    xor edx, edx
    test eax, eax
    sete dl
    mov ebx, edx
    lea rcx, [path_buf]
    mov edx, [mark_x]
    sar edx, CHUNK_BITS
    mov r8d, [mark_z]
    sar r8d, CHUNK_BITS
    xor r9d, r9d
    call chunk_file_path
    lea rcx, [path_buf]
    call GetFileAttributesA
    xor edx, edx
    cmp eax, -1
    setne dl
    and edx, ebx
    CHECK "a far chunk is unloaded into its file"
    mov ecx, -400
    call walk_far
    mov ecx, [mark_x]
    mov edx, 125
    mov r8d, [mark_z]
    call get_block
    xor edx, edx
    cmp eax, B_BRICK
    sete dl
    CHECK "coming back loads the changed block from the file"
    ; the pig came back too
    lea rbx, [entities]
    xor esi, esi
    xor edx, edx
.find_pig:
    test dword [rbx + E_FLAGS], EF_ACTIVE
    jz .not_pig
    cmp dword [rbx + E_TYPE], ET_PIG
    jne .not_pig
    cmp dword [rbx + E_HEALTH], 7
    jne .not_pig
    mov edx, 1
    jmp .pig_done
.not_pig:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .find_pig
.pig_done:
    CHECK "entities are saved and loaded with their chunk"
    ; whole save, then open the world again from disk
    mov dword [player_x], __float32__(3.25)
    mov eax, [world_origin_x]
    mov LV(0), eax
    call game_save
    mov edx, eax
    CHECK "save succeeds"
    xor ecx, ecx
    call game_open_world
    mov ebx, eax
    mov ecx, [mark_x]
    mov edx, 125
    mov r8d, [mark_z]
    call get_block
    xor edx, edx
    cmp eax, B_BRICK
    jne .reload_done
    cmp ebx, 1
    jne .reload_done
    cmp dword [player_x], __float32__(3.25)
    jne .reload_done
    mov eax, LV(0)
    cmp eax, [world_origin_x]
    jne .reload_done
    mov edx, 1
.reload_done:
    CHECK "opening the world again restores blocks and position"
    PROC_END

TEST test_bad_file, "world: a damaged chunk file is kept aside and regenerated"
test_bad_file:
    PROC_BEGIN 16
    ; the self-test world from test_persist exists on disk; spoil the
    ; player's chunk file
    mov dword [load_radius], 2
    xor ecx, ecx
    call game_open_world
    call game_save
    call player_block_x
    mov r12d, eax
    sar r12d, CHUNK_BITS
    call player_block_z
    mov r13d, eax
    sar r13d, CHUNK_BITS
    lea rcx, [path_buf]
    mov edx, r12d
    mov r8d, r13d
    xor r9d, r9d
    call chunk_file_path
    lea rcx, [junk]
    mov edx, 0x5A
    mov r8d, 128
.fill:
    mov [rcx], dl
    inc rcx
    dec r8d
    jnz .fill
    lea rcx, [path_buf]
    mov edx, 128
    lea r8, [junk]
    call file_write_atomic
    xor ecx, ecx
    call game_open_world
    mov ecx, r12d
    shl ecx, CHUNK_BITS
    mov r8d, r13d
    shl r8d, CHUNK_BITS
    call world_is_loaded
    mov ebx, eax
    lea rcx, [path_buf]
    call str_len
    lea rcx, [path_buf]
    add rcx, rax
    mov dword [rcx], '.bad'
    mov byte [rcx + 4], 0
    lea rcx, [path_buf]
    call GetFileAttributesA
    xor edx, edx
    cmp eax, -1
    setne dl
    and edx, ebx
    CHECK "the chunk loads again and the bad file is kept as .bad"
    xor ecx, ecx
    call save_delete_world
    PROC_END

TEST test_gen_same, "world: generation is the same every time"
test_gen_same:
    PROC_BEGIN
    mov dword [world_seed], TEST_SEED
    lea rcx, [gbuf1]
    mov edx, 5
    mov r8d, -3
    call gen_chunk
    lea rcx, [gbuf2]
    mov edx, 5
    mov r8d, -3
    call gen_chunk
    lea rsi, [gbuf1]
    lea rdi, [gbuf2]
    mov ecx, CHUNK_CELLS
    repe cmpsb
    sete bl
    ; and it is not empty
    lea rsi, [gbuf1]
    xor eax, eax
    xor ecx, ecx
.count:
    cmp byte [rsi + rcx], B_STONE
    jne .not_stone
    inc eax
.not_stone:
    inc ecx
    cmp ecx, CHUNK_CELLS
    jb .count
    xor edx, edx
    cmp eax, 1000
    jl .gen_done
    movzx edx, bl
.gen_done:
    CHECK "two generations of a chunk are identical and solid underneath"
    PROC_END

; test callbacks
cb_neighbor:
    inc dword [calls_nb]
    ret
cb_added:
    inc dword [calls_add]
    ret
cb_stick:
    inc dword [calls_tick]
    ret
cb_rtick:
    inc dword [calls_rt]
    ret

TEST test_hooks, "world: block callbacks and ticks"
test_hooks:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    xor eax, eax
    mov [calls_nb], eax
    mov [calls_add], eax
    mov [calls_tick], eax
    mov [calls_rt], eax
    mov ecx, B_SPONGE
    mov edx, BR_NEIGHBOR
    lea r8, [cb_neighbor]
    call blk_set_cb
    mov ecx, B_SPONGE
    mov edx, BR_ADDED
    lea r8, [cb_added]
    call blk_set_cb
    mov ecx, B_SPONGE
    mov edx, BR_STICK
    lea r8, [cb_stick]
    call blk_set_cb
    mov eax, B_GRASS                 ; grass has a real callback: keep it
    BLK_ROW rax, rax
    mov r14, [rax + BR_RTICK]
    mov ecx, B_GRASS
    mov edx, BR_RTICK
    lea r8, [cb_rtick]
    call blk_set_cb
    call player_block_x
    mov r12d, eax
    call player_block_z
    mov r13d, eax
    SET_BLOCK r12d, 120, r13d, B_SPONGE
    lea ecx, [r12 + 1]
    SET_BLOCK ecx, 120, r13d, B_DIRT
    xor edx, edx
    cmp dword [calls_add], 1
    jne .nb_done
    cmp dword [calls_nb], 1
    sete dl
.nb_done:
    CHECK "placing calls BR_ADDED, a neighbour change calls BR_NEIGHBOR"
    mov ecx, r12d
    mov edx, 120
    mov r8d, r13d
    mov r9d, 3
    call sched_add
    mov ecx, r12d
    mov edx, 120
    mov r8d, r13d
    mov r9d, 3
    call sched_add                   ; duplicate: ignored
    call game_tick
    call game_tick
    mov ebx, [calls_tick]
    call game_tick
    call game_tick
    xor edx, edx
    test ebx, ebx
    jnz .tick_done
    cmp dword [calls_tick], 1
    sete dl
.tick_done:
    CHECK "a scheduled tick fires once, on time"
    xor edx, edx
    cmp dword [calls_rt], 0
    setg dl
    CHECK "random ticks reach grass"
    ; remove the test callbacks
    mov ecx, B_SPONGE
    mov edx, BR_NEIGHBOR
    xor r8d, r8d
    call blk_set_cb
    mov ecx, B_SPONGE
    mov edx, BR_ADDED
    xor r8d, r8d
    call blk_set_cb
    mov ecx, B_SPONGE
    mov edx, BR_STICK
    xor r8d, r8d
    call blk_set_cb
    mov ecx, B_GRASS
    mov edx, BR_RTICK
    mov r8, r14
    call blk_set_cb
    PROC_END

TEST test_light_ent, "world: light and entity movement"
test_light_ent:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    call player_block_x
    mov r12d, eax
    call player_block_z
    mov r13d, eax
    mov ecx, r12d
    mov edx, 110
    mov r8d, r13d
    call get_light
    mov ebx, eax
    SET_BLOCK r12d, 115, r13d, B_STONE
    mov ecx, r12d
    mov edx, 110
    mov r8d, r13d
    call get_light
    xor edx, edx
    cmp ebx, 0xF0
    jne .light_done
    shr eax, 4
    cmp eax, 15
    setl dl
.light_done:
    CHECK "open sky has full light, a roof makes it darker"
    ; a pig dropped from 6 blocks up lands on the ground
    mov ecx, ET_PIG
    call entity_spawn
    mov rbx, rax
    mov eax, [player_x]
    mov [rbx + E_X], eax
    movss xmm0, [player_y]
    mov eax, __float32__(6.0)
    movd xmm1, eax
    addss xmm0, xmm1
    movss [rbx + E_Y], xmm0
    mov eax, [player_z]
    mov [rbx + E_Z], eax
    mov esi, 100
.fall:
    mov rcx, rbx
    xorps xmm1, xmm1
    mov eax, __float32__(-0.2)
    movd xmm2, eax
    xorps xmm3, xmm3
    call entity_move
    dec esi
    jnz .fall
    xor edx, edx
    test dword [rbx + E_FLAGS], EF_GROUND
    jz .ent_done
    lea rcx, [rbx + E_X]
    movss xmm1, [rbx + E_HW]
    movss xmm2, [rbx + E_H]
    call phys_box_collides
    xor edx, edx
    test eax, eax
    sete dl
.ent_done:
    CHECK "a falling entity lands on the ground and is not inside it"
    mov rcx, rbx
    call entity_remove
    PROC_END
