; Blockcraft ASM - tests of saving: autosave, power cuts, deleting, sizes, the
; session lock, level.dat. Owner: P24 SAVE. Slot 0 only.
; A "power cut" here is opening the world again without saving it: whatever is
; not on disk by then is gone.
%include "testlib.inc"

extern CreateFileA, CloseHandle, GetLastError, GetFileAttributesA, MoveFileExA
extern CreateDirectoryA, DeleteFileA, FindFirstFileA, FindNextFileA, FindClose

%include "entity/entdata.inc"

%define BRICK_Y      120

section .rdata
sv_s_level:     db "level.dat", 0
sv_s_tmp:       db "level.dat.tmp", 0
sv_s_old:       db "level.dat_old", 0
sv_s_bad:       db "level.dat.bad", 0
sv_s_old_bad:   db "level.dat_old.bad", 0
sv_s_lock:      db "session.lock", 0
sv_s_dot_tmp:   db ".tmp", 0
sv_s_chunk_dir: db "00", 0
sv_s_orphans:   db "_selftest.orphan*", 0
sv_s_leftover:  db "_selftest.deleted7", 0
sv_s_file:      db "\x", 0
sv_s_size:      db "1.5 MB", 0
sv_s_zero:      db "0.0 MB", 0

section .bss
alignb 4096
sv_chunk:       resb CHUNKBUF_SIZE
sv_file:        resb CHUNKBUF_SIZE + 4096
sv_a:           resb 4096
sv_b:           resb 4096
sv_junk:        resb 128
sv_path:        resb 400
sv_path2:       resb 400
sv_find:        resb 320
sv_px:          resd 1
sv_pz:          resd 1
sv_len:         resd 1

section .text

; rax = rcx = world folder + name rdx
sv_in_world:
    push rbx
    push rsi
    sub rsp, 40
    mov rbx, rcx
    mov rsi, rdx
    lea rdx, [world_dir]
    call str_copy
    mov rcx, rax
    mov rdx, rsi
    call str_copy
    mov rax, rbx
    mov rcx, rbx
    add rsp, 40
    pop rsi
    pop rbx
    ret

; eax = 1 if file or folder rcx exists
sv_exists:
    sub rsp, 40
    call GetFileAttributesA
    cmp eax, -1
    setne al
    movzx eax, al
    add rsp, 40
    ret

; eax = 1 if the world folder holds a file called rcx
sv_has:
    sub rsp, 40
    mov rdx, rcx
    lea rcx, [sv_path]
    call sv_in_world
    call sv_exists
    add rsp, 40
    ret

; spoil file rcx (as if only part of it had been written)
sv_spoil:
    PROC_BEGIN
    mov rbx, rcx
    lea rdi, [sv_junk]
    mov ecx, 128
    mov al, 0x5A
    rep stosb
    mov rcx, rbx
    mov edx, 100
    lea r8, [sv_junk]
    call file_write_atomic
    PROC_END

; eax = bytes of level.dat read into rcx
sv_read_level:
    PROC_BEGIN
    mov rbx, rcx
    lea rcx, [sv_path]
    lea rdx, [sv_s_level]
    call sv_in_world
    mov rdx, rbx
    mov r8d, 4096
    call file_read_all
    PROC_END

; eax = 1 if level.dat differs from the copy in sv_a (sv_len bytes)
sv_level_changed:
    PROC_BEGIN
    lea rcx, [sv_b]
    call sv_read_level
    cmp eax, [sv_len]
    jne .changed
    lea rsi, [sv_a]
    lea rdi, [sv_b]
    mov ecx, eax
    repe cmpsb
    jne .changed
    xor eax, eax
    jmp .ret
.changed:
    mov eax, 1
.ret:
    PROC_END

; eax = block (ecx, edx, r8d) as its chunk file has it, -1 without a file
sv_block_on_disk:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    lea rcx, [sv_chunk]
    mov edx, r12d
    sar edx, CHUNK_BITS
    mov r8d, r14d
    sar r8d, CHUNK_BITS
    lea r9, [sv_file]
    call chunk_file_read
    test eax, eax
    jz .none
    mov eax, r13d
    shl eax, 4
    mov ecx, r14d
    and ecx, 15
    or eax, ecx
    shl eax, 4
    mov ecx, r12d
    and ecx, 15
    or eax, ecx
    lea rcx, [sv_chunk]
    movzx eax, byte [rcx + CB_BLOCKS + rax]
    jmp .ret
.none:
    mov eax, -1
.ret:
    PROC_END

; run ecx game ticks
sv_ticks:
    PROC_BEGIN
    mov ebx, ecx
.tick:
    call game_tick
    dec ebx
    jnz .tick
    PROC_END

; a new world in slot 0, loaded and saved
sv_open_fresh:
    PROC_BEGIN
    mov dword [load_radius], 2
    call ui_close_all
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call game_open_world
    mov dword [captured], 1
    mov dword [game_paused], 0
    call game_save
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    mov [sv_px], eax
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    mov [sv_pz], eax
    PROC_END

; eax = pigs with 7 hp, rdx = one of them
sv_pigs:
    lea r8, [entities]
    xor eax, eax
    xor edx, edx
    mov ecx, ENT_MAX
.next:
    test dword [r8 + E_FLAGS], EF_ACTIVE
    jz .skip
    cmp dword [r8 + E_TYPE], ET_PIG
    jne .skip
    cmp dword [r8 + E_HEALTH], 7
    jne .skip
    inc eax
    mov rdx, r8
.skip:
    add r8, ENT_SIZE
    dec ecx
    jnz .next
    ret

sv_done:
    sub rsp, 40
    xor ecx, ecx
    call save_delete_world
    call save_disable
    add rsp, 40
    ret

; ----------------------------------------------------------------
TEST sv_autosave, "save: autosave writes level.dat and changed chunks by itself"
sv_autosave:
    PROC_BEGIN 16
    call sv_open_fresh
    lea rcx, [sv_a]
    call sv_read_level
    mov [sv_len], eax
    mov dword [slot], 5
    mov ecx, [sv_px]
    inc ecx
    mov edx, BRICK_Y
    mov r8d, [sv_pz]
    mov r9d, B_BRICK
    call set_block
    mov ecx, [sv_px]
    add ecx, 32                      ; two chunks away
    mov edx, BRICK_Y
    mov r8d, [sv_pz]
    mov r9d, B_GLASS
    call set_block
    mov ecx, 39
    call sv_ticks
    call sv_level_changed
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "level.dat is not rewritten before 2 seconds"
    mov ecx, 11
    call sv_ticks
    call sv_level_changed
    mov edx, eax
    CHECK "level.dat is saved by itself after 2 seconds"
    mov ecx, [sv_px]
    inc ecx
    mov edx, BRICK_Y
    mov r8d, [sv_pz]
    call sv_block_on_disk
    xor edx, edx
    cmp eax, B_BRICK
    sete dl
    CHECK "a changed chunk by the player is on disk without a save"
    mov ecx, 40
    call sv_ticks
    mov ecx, [sv_px]
    add ecx, 32
    mov edx, BRICK_Y
    mov r8d, [sv_pz]
    call sv_block_on_disk
    xor edx, edx
    cmp eax, B_GLASS
    sete dl
    CHECK "a changed chunk further off follows"
    ; power cut
    mov dword [slot], 0
    xor ecx, ecx
    call game_open_world
    mov ebx, eax
    mov ecx, [sv_px]
    inc ecx
    mov edx, BRICK_Y
    mov r8d, [sv_pz]
    call get_block
    mov esi, eax
    mov ecx, [sv_px]
    add ecx, 32
    mov edx, BRICK_Y
    mov r8d, [sv_pz]
    call get_block
    xor edx, edx
    cmp eax, B_GLASS
    jne .cut_done
    cmp esi, B_BRICK
    jne .cut_done
    cmp ebx, 1
    jne .cut_done
    cmp dword [slot], 5
    sete dl
.cut_done:
    CHECK "after a cut the blocks and the selected slot come back"
    mov dword [slot], 0
    call sv_done
    PROC_END

TEST sv_entities, "save: mobs are autosaved though no block changed"
sv_entities:
    PROC_BEGIN
    call sv_open_fresh
    mov ecx, ET_PIG
    call entity_spawn
    mov rbx, rax
    movss xmm1, [player_x]
    mov eax, __float32__(122.0)
    movd xmm2, eax
    movss xmm3, [player_z]
    mov rcx, rbx
    call entity_set_pos
    mov dword [rbx + E_HEALTH], 7
    or dword [rbx + E_FLAGS], EF_NOGRAV
    mov ecx, 60
    call sv_ticks
    xor ecx, ecx
    call game_open_world             ; cut
    call sv_pigs
    xor edx, edx
    cmp eax, 1
    sete dl
    mov ebx, edx
    CHECK "a mob in an otherwise unchanged chunk survives a cut"
    call sv_pigs
    test rdx, rdx
    jz .no_pig
    mov rcx, rdx
    call entity_remove
.no_pig:
    mov ecx, 60
    call sv_ticks
    xor ecx, ecx
    call game_open_world
    call sv_pigs
    xor edx, edx
    test eax, eax
    sete dl
    and edx, ebx
    CHECK "a removed mob stays removed"
    call sv_done
    PROC_END

TEST sv_cuts, "save: a power cut during a write keeps the previous save"
sv_cuts:
    PROC_BEGIN
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call save_select_slot
    mov dword [world_seed], 111
    call save_level_write
    mov ebx, eax
    mov dword [world_seed], 222
    call save_level_write
    and ebx, eax
    lea rcx, [sv_s_level]
    call sv_has
    and ebx, eax
    lea rcx, [sv_s_old]
    call sv_has
    and ebx, eax
    lea rcx, [sv_s_tmp]
    call sv_has
    xor eax, 1
    and ebx, eax
    mov edx, ebx
    CHECK "level.dat is written whole and the one before is kept"
    ; cut while writing the new file
    lea rcx, [sv_path]
    lea rdx, [sv_s_tmp]
    call sv_in_world
    call sv_spoil
    mov dword [world_seed], 0
    call save_level_read
    xor edx, edx
    cmp eax, 1
    jne .a_done
    cmp dword [world_seed], 222
    sete dl
.a_done:
    CHECK "a half written level.dat.tmp is ignored"
    ; cut between the two renames
    mov dword [world_seed], 333
    call save_level_write
    lea rcx, [sv_path]
    lea rdx, [sv_s_level]
    call sv_in_world
    lea rcx, [sv_path2]
    lea rdx, [sv_s_tmp]
    call sv_in_world
    lea rcx, [sv_path]
    lea rdx, [sv_path2]
    mov r8d, 9
    call MoveFileExA
    mov dword [world_seed], 0
    call save_level_read
    xor edx, edx
    cmp eax, 1
    jne .b_done
    cmp dword [world_seed], 333
    sete dl
.b_done:
    CHECK "a finished level.dat.tmp is used when level.dat is missing"
    ; a damaged level.dat
    lea rcx, [sv_path]
    lea rdx, [sv_s_level]
    call sv_in_world
    call sv_spoil                    ; (its .tmp is replaced and gone)
    mov dword [world_seed], 0
    call save_level_read
    xor ebx, ebx
    cmp eax, 1
    jne .c_done
    cmp dword [world_seed], 222
    jne .c_done
    lea rcx, [sv_s_bad]
    call sv_has
    mov ebx, eax
.c_done:
    mov edx, ebx
    CHECK "a damaged level.dat is set aside and the one before is loaded"
    ; every copy damaged: hands off
    lea rcx, [sv_path]
    lea rdx, [sv_s_level]
    call sv_in_world
    call sv_spoil
    lea rcx, [sv_path]
    lea rdx, [sv_s_old]
    call sv_in_world
    call sv_spoil
    lea rcx, [sv_path2]              ; remember where level.dat would go
    lea rdx, [sv_s_level]
    call sv_in_world
    mov dword [world_seed], 444
    call save_level_read
    mov ebx, eax
    call save_level_write
    xor edx, edx
    test ebx, ebx
    jnz .d_done
    cmp dword [save_enabled], 0
    jne .d_done
    cmp dword [world_seed], 444
    jne .d_done
    lea rcx, [sv_path2]
    call sv_exists
    xor eax, 1
    mov edx, eax
.d_done:
    CHECK "a world with no good level file is not written over"
    xor ecx, ecx
    call save_world_exists
    mov edx, eax
    CHECK "the damaged world still shows in its slot"
    ; cut while writing a chunk
    call sv_open_fresh
    mov ecx, [sv_px]
    mov edx, BRICK_Y
    mov r8d, [sv_pz]
    mov r9d, B_BRICK
    call set_block
    call game_save
    lea rcx, [sv_path]
    mov edx, [sv_px]
    sar edx, CHUNK_BITS
    mov r8d, [sv_pz]
    sar r8d, CHUNK_BITS
    xor r9d, r9d
    call chunk_file_path
    mov rcx, rax
    lea rdx, [sv_s_dot_tmp]
    call str_copy
    lea rcx, [sv_path]
    call sv_spoil
    xor ecx, ecx
    call game_open_world
    mov ecx, [sv_px]
    mov edx, BRICK_Y
    mov r8d, [sv_pz]
    call get_block
    xor edx, edx
    cmp eax, B_BRICK
    sete dl
    CHECK "a half written chunk file leaves the last one in use"
    call sv_done
    PROC_END

TEST sv_delete, "save: sizes on disk and deleting a world"
sv_delete:
    PROC_BEGIN
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call save_world_size
    mov rbx, rax
    xor ecx, ecx
    call save_world_exists
    xor edx, edx
    or rbx, rax
    sete dl
    CHECK "an empty slot has no world and no size"
    call sv_open_fresh
    xor ecx, ecx
    call save_world_size
    mov rbx, rax
    xor ecx, ecx
    call save_world_exists
    xor edx, edx
    test eax, eax
    jz .size_done
    cmp rbx, 16 * 80000
    jb .size_done
    cmp rbx, 100 * 100000
    seta dl
    xor edx, 1
.size_done:
    CHECK "the size of a saved world is the size of its files"
    lea rcx, [sv_path]
    mov edx, 1572864
    call save_format_size
    lea rcx, [sv_path]
    lea rdx, [sv_s_size]
    call str_equal
    mov ebx, eax
    lea rcx, [sv_path]
    xor edx, edx
    call save_format_size
    lea rcx, [sv_path]
    lea rdx, [sv_s_zero]
    call str_equal
    and eax, ebx
    mov edx, eax
    CHECK "sizes read as megabytes with one decimal"
    xor ecx, ecx
    call save_delete_world           ; the world in use
    mov ebx, eax
    xor ecx, ecx
    call save_world_exists
    mov esi, eax
    xor ecx, ecx
    call save_world_size
    xor edx, edx
    test rax, rax
    jnz .gone_done
    test esi, esi
    jnz .gone_done
    cmp ebx, 1
    jne .gone_done
    cmp dword [save_enabled], 0
    sete dl
.gone_done:
    CHECK "delete removes the whole world, also the one in use"
    ; a delete that was cut short: finished at the next start
    xor ecx, ecx
    call save_select_slot
    lea rdi, [sv_path]               ; the saves folder: world_dir without
    mov rcx, rdi                     ; "_selftest\"
    lea rdx, [world_dir]
    call str_copy
    mov byte [rax - 10], 0
    lea rcx, [sv_path2]
    lea rdx, [sv_path]
    call str_copy
    mov rcx, rax
    lea rdx, [sv_s_leftover]
    call str_copy
    lea rcx, [sv_path2]
    xor edx, edx
    call CreateDirectoryA
    lea rcx, [sv_path2]
    call str_len
    lea rcx, [sv_path2]
    add rcx, rax
    lea rdx, [sv_s_file]
    call str_copy
    lea rcx, [sv_path2]
    mov edx, 4
    lea r8, [sv_junk]
    call file_write_atomic
    mov ebx, eax
    call save_cleanup
    lea rcx, [sv_path2]
    call str_len
    lea rcx, [sv_path2]
    mov byte [rcx + rax - 2], 0      ; back to the folder
    call sv_exists
    xor eax, 1
    and eax, ebx
    mov edx, eax
    CHECK "a half deleted world is removed at the next start"
    ; a creation that was cut short: chunk folders but no level file
    xor ecx, ecx
    call save_select_slot
    lea rcx, [sv_path]
    lea rdx, [sv_s_chunk_dir]
    call sv_in_world
    xor edx, edx
    call CreateDirectoryA
    call save_disable
    xor ecx, ecx
    call save_select_slot
    lea rcx, [sv_s_chunk_dir]
    call sv_has
    mov ebx, eax                     ; must be 0
    ; the old folder is kept beside: find it and clear it away
    lea rcx, [sv_path]
    lea rdx, [world_dir]
    call str_copy
    mov byte [rax - 10], 0
    lea rcx, [sv_path2]
    lea rdx, [sv_path]
    call str_copy
    mov rcx, rax
    lea rdx, [sv_s_orphans]
    call str_copy
    xor r12d, r12d                   ; orphans found
    lea rcx, [sv_path2]
    lea rdx, [sv_find]
    call FindFirstFileA
    cmp rax, -1
    je .no_orphan
    mov rsi, rax
.orphan:
    inc r12d
    lea rcx, [sv_path2]
    lea rdx, [sv_path]
    call str_copy
    mov rcx, rax
    lea rdx, [sv_find + 44]
    call str_copy
    lea rcx, [sv_path2]
    call delete_tree
    mov rcx, rsi
    lea rdx, [sv_find]
    call FindNextFileA
    test eax, eax
    jnz .orphan
    mov rcx, rsi
    call FindClose
.no_orphan:
    xor edx, edx
    test ebx, ebx
    jnz .orphan_done
    test r12d, r12d
    setnz dl
.orphan_done:
    CHECK "chunks without a level file are moved aside, not mixed in"
    call sv_done
    PROC_END

TEST sv_lock, "save: the session lock keeps a second copy out"
sv_lock:
    PROC_BEGIN
%macro SV_OPEN 2                         ; share mode, disposition -> rax
    lea rcx, [sv_path]
    mov edx, 0x40000000
    mov r8d, %1
    xor r9d, r9d
    mov dword [rsp + 32], %2
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
%endmacro
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call save_select_slot
    mov ebx, eax
    lea rcx, [sv_path]
    lea rdx, [sv_s_lock]
    call sv_in_world
    SV_OPEN 1, 3                     ; what a second copy would do
    xor edx, edx
    cmp rax, -1
    jne .held_done
    call GetLastError
    xor edx, edx
    cmp eax, 32                      ; sharing violation
    jne .held_done
    cmp ebx, 1
    sete dl
.held_done:
    CHECK "a played world cannot be taken by another program"
    xor ecx, ecx
    call save_slot_locked
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "our own lock does not count as taken"
    call save_disable
    SV_OPEN 0, 4                     ; now the test is the other copy
    mov rsi, rax
    xor edx, edx
    cmp rax, -1
    setne dl
    CHECK "leaving the world frees it"
    xor ecx, ecx
    call save_slot_locked
    mov ebx, eax
    xor ecx, ecx
    call save_select_slot
    xor edx, edx
    cmp ebx, 1
    jne .taken_done
    test eax, eax
    jnz .taken_done
    cmp dword [save_enabled], 0
    sete dl
.taken_done:
    CHECK "a world held elsewhere is not opened"
    xor ecx, ecx
    call save_delete_world
    mov ebx, eax
    lea rcx, [sv_path]
    call sv_exists
    xor edx, edx
    test ebx, ebx
    jnz .del_done
    mov edx, eax
.del_done:
    CHECK "a world held elsewhere is not deleted"
    mov rcx, rsi
    call CloseHandle
    xor ecx, ecx
    call save_select_slot
    mov edx, eax
    CHECK "it opens again once the other copy lets go"
    call sv_done
    PROC_END

TEST sv_level, "save: level.dat brings back player, time and inventory"
sv_level:
    PROC_BEGIN
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call save_select_slot
    call inv_clear
%macro SV_FIELDS 1                       ; apply %1 to every saved global
    %1 world_seed, 987654
    %1 world_origin_x, -320
    %1 world_origin_z, 4096
    %1 player_x, __float32__(3.5)
    %1 player_y, __float32__(77.25)
    %1 player_z, __float32__(-9.75)
    %1 yaw, __float32__(1.25)
    %1 pitch, __float32__(-0.5)
    %1 world_time, 123456
    %1 spawn_x, -77
    %1 spawn_y, 70
    %1 spawn_z, 999
    %1 flying, 1
    %1 slot, 3
    %1 vel_x, __float32__(1.0)
    %1 vel_y, __float32__(-2.0)
    %1 vel_z, __float32__(0.5)
    %1 on_ground, 1
    %1 p_health, 13
    %1 p_air, 250
%endmacro
%macro SV_PUT 2
    mov dword [%1], %2
%endmacro
%macro SV_WIPE 2
    mov dword [%1], 0
%endmacro
%macro SV_CHECK 2
    cmp dword [%1], %2
    jne .level_done
%endmacro
    SV_FIELDS SV_PUT
    lea rcx, [inv_main + 14 * STACK_SIZE]
    mov edx, I_DIAMOND
    mov r8d, 7
    xor r9d, r9d
    call inv_set
    call save_level_write
    mov ebx, eax
    SV_FIELDS SV_WIPE
    call inv_clear
    call save_level_read
    and ebx, eax
    xor edx, edx
    cmp ebx, 1
    jne .level_done
    SV_FIELDS SV_CHECK
    cmp word [inv_main + 14 * STACK_SIZE + ST_ID], I_DIAMOND
    jne .level_done
    cmp byte [inv_main + 14 * STACK_SIZE + ST_COUNT], 7
    sete dl
.level_done:
    CHECK "every saved value comes back"
    call inv_clear
    mov dword [slot], 0
    mov dword [flying], 0
    mov dword [p_health], 20
    mov dword [p_air], 300
    mov dword [world_origin_x], 0
    mov dword [world_origin_z], 0
    call sv_done
    PROC_END

; ---------------------------------------------------------------- entities at
; the edge of the loaded world
; eax = items of id ecx lying about (the counts of all their entities)
sv_items:
    lea r8, [entities]
    xor eax, eax
    mov r9d, ENT_MAX
.next:
    test dword [r8 + E_FLAGS], EF_ACTIVE
    jz .skip
    test dword [r8 + E_FLAGS], EF_DEAD
    jnz .skip
    cmp dword [r8 + E_TYPE], ET_ITEM
    jne .skip
    cmp [r8 + IT_ID], cx
    jne .skip
    movzx edx, byte [r8 + IT_COUNT]
    add eax, edx
.skip:
    add r8, ENT_SIZE
    dec r9d
    jnz .next
    ret

; eax = primed TNT entities
sv_tnts:
    lea r8, [entities]
    xor eax, eax
    mov r9d, ENT_MAX
.next:
    test dword [r8 + E_FLAGS], EF_ACTIVE
    jz .skip
    cmp dword [r8 + E_TYPE], ET_TNT
    jne .skip
    inc eax
.skip:
    add r8, ENT_SIZE
    dec r9d
    jnz .next
    ret

; an item of 3 of id ecx at height xmm1, on the loaded side of the world edge
; at absolute column r12d, flying out over it; rax = the entity
sv_fling:
    PROC_BEGIN 16
    mov esi, ecx
    movss LV(0), xmm1
    mov ecx, ET_ITEM
    call entity_spawn
    mov rbx, rax
    mov eax, r12d
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    mov eax, __float32__(0.05)
    movd xmm0, eax
    subss xmm1, xmm0
    movss xmm2, LV(0)
    mov eax, [sv_pz]
    sub eax, [world_origin_z]
    cvtsi2ss xmm3, eax
    mov eax, __float32__(0.5)
    movd xmm0, eax
    addss xmm3, xmm0
    mov rcx, rbx
    call entity_set_pos
    mov [rbx + IT_ID], si
    mov byte [rbx + IT_COUNT], 3
    mov dword [rbx + E_VX], __float32__(0.4)
    mov rax, rbx
    PROC_END

; eax = 1 if entity rcx stands in a loaded chunk
sv_in_loaded:
    movss xmm0, [rcx + E_X]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    movss xmm0, [rcx + E_Z]
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    mov ecx, eax
    jmp world_is_loaded

TEST sv_walkout, "save: an entity cannot leave the loaded world and be lost"
sv_walkout:
    PROC_BEGIN
    call sv_open_fresh
    xor ecx, ecx                     ; opened again: exactly the radius loaded
    call game_open_world
    mov r12d, [sv_px]
.edge:
    inc r12d
    mov ecx, r12d
    mov r8d, [sv_pz]
    call world_is_loaded
    test eax, eax
    jnz .edge
    mov ecx, B_GLASS                 ; inside the world's height: its box is
    mov eax, __float32__(122.0)      ; already over the edge. Primed TNT,
    movd xmm1, eax                   ; which (unlike an item) does not push
    call sv_fling                    ; itself out of the unloaded cells
    mov r13, rax
    mov dword [rax + E_TYPE], ET_TNT
    mov dword [rax + E_HW], __float32__(0.49)
    mov dword [rax + E_H], __float32__(0.98)
    mov qword [rax + E_DATA], 1000   ; the fuse
    mov ecx, B_BRICK                 ; above the world nothing stops it
    mov eax, __float32__(140.0)
    movd xmm1, eax
    call sv_fling
    mov r14, rax
    mov ecx, 20
    call sv_ticks
    mov rcx, r13
    call sv_in_loaded
    mov edx, eax
    CHECK "an entity stops at the edge of the loaded world"
    mov rcx, r14
    call sv_in_loaded
    mov edx, eax
    CHECK "also above the world"
    call game_save
    xor ecx, ecx
    call game_open_world
    call sv_tnts
    xor edx, edx
    cmp eax, 1
    sete dl
    CHECK "and is saved with its chunk"
    mov ecx, B_BRICK
    call sv_items
    xor edx, edx
    cmp eax, 3
    sete dl
    CHECK "the one above the world too"
    call sv_done
    PROC_END

; ---------------------------------------------------------------- items on a
; screen when the power goes
%macro HOLD 3                            ; stack, id, count
    lea rcx, [%1]
    mov edx, %2
    mov r8d, %3
    xor r9d, r9d
    call inv_set
%endmacro

; edx = 1 if the inventory holds %2 of item %1
%macro HAVE 2
    mov ecx, %1
    call inv_count
    xor edx, edx
    cmp eax, %2
    sete dl
%endmacro

; edx = 1 if nothing is on the mouse or in a grid
sv_hands_empty:
    PROC_BEGIN
    xor eax, eax
    or rax, [inv_cursor]
    or rax, [inv_craft]
    or rax, [inv_craft + STACK_SIZE]
    or rax, [inv_craft + 2 * STACK_SIZE]
    or rax, [inv_craft + 3 * STACK_SIZE]
    lea rcx, [craft_grid]
    mov edx, 9
.next:
    or rax, [rcx]
    add rcx, STACK_SIZE
    dec edx
    jnz .next
    test rax, rax
    sete dl
    movzx edx, dl
    PROC_END

; an autosave with the screen still open, then the power goes
sv_cut:
    PROC_BEGIN
    mov ecx, 60
    call sv_ticks
    call save_disable
    call ui_close_all
    call inv_clear
    xor ecx, ecx
    call game_open_world
    PROC_END

TEST sv_grid, "save: the crafting grids and the held stack survive a power cut"
sv_grid:
    PROC_BEGIN
    call sv_open_fresh
    call inv_clear
    lea rcx, [screen_bench]
    call ui_open
    HOLD craft_grid, B_LOG, 1
    HOLD craft_grid + 8 * STACK_SIZE, I_DIAMOND, 2
    HOLD inv_craft + STACK_SIZE, I_COAL, 3
    HOLD inv_cursor, B_DIRT, 5
    call sv_cut
    HAVE B_LOG, 1
    mov ebx, edx
    HAVE I_DIAMOND, 2
    and edx, ebx
    CHECK "what lay in the 3x3 grid is back"
    HAVE I_COAL, 3
    CHECK "and in the 2x2 grid"
    HAVE B_DIRT, 5
    CHECK "and what the mouse held"
    HAVE B_PLANKS, 0
    mov ebx, edx
    call sv_hands_empty
    and edx, ebx
    CHECK "all in the inventory, once, and no result made of them"
    call sv_done
    PROC_END

TEST sv_grid_full, "save: with a full inventory the held items are not lost either"
sv_grid_full:
    PROC_BEGIN
    call sv_open_fresh
    xor ebx, ebx
.fill:
    lea rcx, [inv_main]
    lea rcx, [rcx + rbx * STACK_SIZE]
    mov edx, B_STONE
    mov r8d, 64
    xor r9d, r9d
    call inv_set
    inc ebx
    cmp ebx, INV_MAIN
    jb .fill
    lea rcx, [screen_bench]
    call ui_open
    HOLD craft_grid + 4 * STACK_SIZE, I_DIAMOND, 2
    HOLD inv_cursor, B_DIRT, 5
    call sv_cut
    mov ecx, I_DIAMOND
    call sv_items
    xor ebx, ebx
    cmp eax, 2
    sete bl
    mov ecx, B_DIRT
    call sv_items
    xor edx, edx
    cmp eax, 5
    sete dl
    and edx, ebx
    CHECK "they lie at the player's feet"
    HAVE B_STONE, INV_MAIN * 64
    mov ebx, edx
    call sv_hands_empty
    and edx, ebx
    CHECK "and nothing else changed"
    call sv_done
    PROC_END
