; Blockcraft ASM - chunk streaming. Owner: ARCH.
;
; Every frame chunks_update (main thread):
;   1. moves the floating origin when the player is far from it,
;   2. commits finished jobs (copies the chunk buffer into the window),
;   3. evicts chunks beyond load_radius + 1 (saving them when dirty),
;   4. queues jobs for missing chunks within load_radius, nearest first,
;   5. populates (gen_populate) chunks whose +x, +z and +x+z neighbours are
;      loaded, as Infdev does, then relights the touched columns.
; Jobs run on gen worker threads: read the chunk file, or else generate the
; chunk (gen_chunk) and light it (light_init_chunkbuf).
%include "common.inc"

extern CreateSemaphoreA, ReleaseSemaphore, WaitForSingleObject, CreateThread
extern Sleep, GetEnvironmentVariableA, GetSystemInfo, ExitProcess

global chunks_init, chunks_update, chunks_reset, chunks_load_sync
global chunks_pending, chunks_save_all, chunks_save_failures, gen_threads
global chunk_buf_from_window, chunks_load_hook, chunks_load_report

%define JOBS          8
%define JOB_FREE      0
%define JOB_QUEUED    1
%define JOB_RUNNING   2
%define JOB_DONE      3
%define JOBBUF_STRIDE ((CHUNKBUF_SIZE + 4095) / 4096 * 4096)
%define FILEBUF_SIZE  (CHUNKBUF_SIZE + 4096)
%define REBASE_AT     128.0
%define SAVE_RETRY    600                ; frames until a failed save is retried
%define SYNC_STUCK    300                ; load_sync: give up after so many

section .rdata align=16
env_gen:        db "BC_GEN_THREADS", 0
f_rebase:       dd REBASE_AT
f_rebase_neg:   dd -REBASE_AT
f_inv16:        dd 0.0625

section .bss
alignb 4096
job_bufs:       resb JOBS * JOBBUF_STRIDE
job_files:      resb JOBS * FILEBUF_SIZE
evict_buf:      resb JOBBUF_STRIDE
evict_file:     resb FILEBUF_SIZE
alignb 8
sem_jobs:       resq 1
job_state:      resd JOBS
job_cx:         resd JOBS
job_cz:         resd JOBS
gen_threads:    resd 1
committed:      resd 1
center_cx:      resd 1
center_cz:      resd 1
radius:         resd 1
chunks_save_failures: resd 1
evict_wait:     resd 1                   ; >0: saving fails, leave dirty chunks
env_buf:        resb 16
alignb 8
chunks_load_hook: resq 1             ; 0, or the loading screen (see below)
gone:           resd WCHUNKS * WCHUNKS * 2   ; chunks evict_far unloaded

section .text

; ================================================================ workers
chunk_worker:
    PROC_BEGIN
.wait:
    mov rcx, [sem_jobs]
    mov edx, -1
    call WaitForSingleObject
.find:
    xor ebx, ebx
.scan:
    lea rsi, [job_state]
    mov eax, JOB_QUEUED
    mov ecx, JOB_RUNNING
    lock cmpxchg [rsi + rbx * 4], ecx
    je .got
    inc ebx
    cmp ebx, JOBS
    jb .scan
    jmp .wait
.got:
    imul rdi, rbx, JOBBUF_STRIDE
    lea rax, [job_bufs]
    add rdi, rax
    imul r12, rbx, FILEBUF_SIZE
    lea rax, [job_files]
    add r12, rax
    lea rax, [job_cx]
    mov r13d, [rax + rbx * 4]
    lea rax, [job_cz]
    mov r14d, [rax + rbx * 4]
    ; clean buffer: blocks and data zero, no extras
    push rdi
    xor eax, eax
    mov ecx, (CB_LIGHT) / 8
    rep stosq
    pop rdi
    mov [rdi + CB_CX], r13d
    mov [rdi + CB_CZ], r14d
    mov dword [rdi + CB_FLAGS], 0
    mov dword [rdi + CB_EXTRA_LEN], 0
    mov rcx, rdi
    mov edx, r13d
    mov r8d, r14d
    mov r9, r12
    call chunk_file_read
    test eax, eax
    jnz .done
    push rdi                         ; a bad file may have left bytes behind
    xor eax, eax
    mov ecx, (CB_LIGHT) / 8
    rep stosq
    pop rdi
    mov dword [rdi + CB_FLAGS], 0
    mov dword [rdi + CB_EXTRA_LEN], 0
    mov rcx, rdi
    mov edx, r13d
    mov r8d, r14d
    call gen_chunk
    mov rcx, rdi
    call light_init_chunkbuf
.done:
    lea rax, [job_state]
    mov dword [rax + rbx * 4], JOB_DONE
    jmp .find

; start the generation threads (once)
chunks_init:
    PROC_BEGIN 64
    lea rcx, LV(0)
    call GetSystemInfo
    mov eax, LV(32)                  ; processors
    dec eax
    mov ecx, 2
    cmp eax, ecx
    cmovg eax, ecx
    mov ecx, 1
    cmp eax, ecx
    cmovl eax, ecx
    mov [gen_threads], eax
    lea rcx, [env_gen]
    lea rdx, [env_buf]
    mov r8d, 15
    call GetEnvironmentVariableA
    test eax, eax
    jz .count_ok
    movzx eax, byte [env_buf]
    sub eax, '0'
    cmp eax, 1
    jl .count_ok
    cmp eax, 4
    jg .count_ok
    mov [gen_threads], eax
.count_ok:
    xor ecx, ecx
    xor edx, edx
    mov r8d, 0x7FFFFFFF
    xor r9d, r9d
    call CreateSemaphoreA
    mov [sem_jobs], rax
    xor ebx, ebx
.thread:
    xor ecx, ecx
    xor edx, edx
    lea r8, [chunk_worker]
    xor r9d, r9d
    mov qword [rsp + 32], 0
    mov qword [rsp + 40], 0
    call CreateThread
    test rax, rax
    jnz .started
    mov ecx, 3
    call ExitProcess
.started:
    inc ebx
    cmp ebx, [gen_threads]
    jb .thread
    call chunks_reset
    PROC_END

; ================================================================ window <-> buffer
; copy chunk buffer rcx into window slot rdx's place (chunk CB_CX, CB_CZ)
buf_to_window:
    PROC_BEGIN
    mov rsi, rcx
    mov eax, [rsi + CB_CX]
    and eax, WCMASK
    shl eax, CHUNK_BITS
    mov r12d, eax                    ; window x of the chunk
    mov eax, [rsi + CB_CZ]
    and eax, WCMASK
    shl eax, CHUNK_BITS
    mov r13d, eax                    ; window z
    lea r8, [world_blocks]
    lea r9, [world_data]
    lea r10, [world_light]
    xor ebx, ebx                     ; row: y << 4 | z
.row:
    mov eax, ebx
    and eax, 15
    add eax, r13d
    shl eax, WBITS
    or eax, r12d
    mov ecx, ebx
    shr ecx, 4
    shl ecx, WY_SHIFT
    or eax, ecx                      ; window cell of (x0, y, z)
    mov ecx, ebx
    shl ecx, 4                       ; buffer index y << 8 | z << 4
    movdqu xmm0, [rsi + CB_BLOCKS + rcx]
    movdqu [r8 + rax], xmm0
    movdqu xmm0, [rsi + CB_DATA + rcx]
    movdqu [r9 + rax], xmm0
    movdqu xmm0, [rsi + CB_LIGHT + rcx]
    movdqu [r10 + rax], xmm0
    inc ebx
    cmp ebx, WORLD_H * 16
    jb .row
    ; height map rows
    lea r8, [world_hmap]
    xor ebx, ebx
.hrow:
    lea eax, [rbx + r13]
    shl eax, WBITS
    or eax, r12d
    mov ecx, ebx
    shl ecx, 4
    movdqu xmm0, [rsi + CB_HMAP + rcx]
    movdqu [r8 + rax], xmm0
    inc ebx
    cmp ebx, 16
    jb .hrow
    PROC_END

; copy the window cells of chunk (edx = cx, r8d = cz) into buffer rcx
chunk_buf_from_window:
    PROC_BEGIN
    mov rsi, rcx
    mov [rsi + CB_CX], edx
    mov [rsi + CB_CZ], r8d
    mov eax, edx
    and eax, WCMASK
    shl eax, CHUNK_BITS
    mov r12d, eax
    mov eax, r8d
    and eax, WCMASK
    shl eax, CHUNK_BITS
    mov r13d, eax
    lea r8, [world_blocks]
    lea r9, [world_data]
    lea r10, [world_light]
    xor ebx, ebx
.row:
    mov eax, ebx
    and eax, 15
    add eax, r13d
    shl eax, WBITS
    or eax, r12d
    mov ecx, ebx
    shr ecx, 4
    shl ecx, WY_SHIFT
    or eax, ecx
    mov ecx, ebx
    shl ecx, 4
    movdqu xmm0, [r8 + rax]
    movdqu [rsi + CB_BLOCKS + rcx], xmm0
    movdqu xmm0, [r9 + rax]
    movdqu [rsi + CB_DATA + rcx], xmm0
    movdqu xmm0, [r10 + rax]
    movdqu [rsi + CB_LIGHT + rcx], xmm0
    inc ebx
    cmp ebx, WORLD_H * 16
    jb .row
    lea r8, [world_hmap]
    xor ebx, ebx
.hrow:
    lea eax, [rbx + r13]
    shl eax, WBITS
    or eax, r12d
    mov ecx, ebx
    shl ecx, 4
    movdqu xmm0, [r8 + rax]
    movdqu [rsi + CB_HMAP + rcx], xmm0
    inc ebx
    cmp ebx, 16
    jb .hrow
    PROC_END

; empty the window cells of slot rcx (air, full sky light)
clear_slot_cells:
    PROC_BEGIN
    mov eax, [rcx + CS_CX]
    and eax, WCMASK
    shl eax, CHUNK_BITS
    mov r12d, eax
    mov eax, [rcx + CS_CZ]
    and eax, WCMASK
    shl eax, CHUNK_BITS
    mov r13d, eax
    lea r8, [world_blocks]
    lea r9, [world_data]
    lea r10, [world_light]
    pxor xmm0, xmm0
    mov eax, 0xF0F0F0F0
    movd xmm1, eax
    pshufd xmm1, xmm1, 0
    xor ebx, ebx
.row:
    mov eax, ebx
    and eax, 15
    add eax, r13d
    shl eax, WBITS
    or eax, r12d
    mov ecx, ebx
    shr ecx, 4
    shl ecx, WY_SHIFT
    or eax, ecx
    movdqu [r8 + rax], xmm0
    movdqu [r9 + rax], xmm0
    movdqu [r10 + rax], xmm1
    inc ebx
    cmp ebx, WORLD_H * 16
    jb .row
    lea r8, [world_hmap]
    xor ebx, ebx
.hrow:
    lea eax, [rbx + r13]
    shl eax, WBITS
    or eax, r12d
    movdqu [r8 + rax], xmm0
    inc ebx
    cmp ebx, 16
    jb .hrow
    PROC_END

; ================================================================ saving
; save the chunk in slot rcx to its file (window stays as it is).
; eax = 1 on success (or nothing to save)
save_slot:
    PROC_BEGIN 16
    mov rbx, rcx
    test dword [rbx + CS_FLAGS], CSF_DIRTY
    jz .ok
    lea rcx, [evict_buf]
    mov edx, [rbx + CS_CX]
    mov r8d, [rbx + CS_CZ]
    call chunk_buf_from_window
    lea rsi, [evict_buf]
    mov eax, [rbx + CS_FLAGS]
    and eax, CSF_POPULATED
    mov [rsi + CB_FLAGS], eax
    ; extras: [dd len][block entities][dd len][entities]; the entities may
    ; use what the block entities left (a crowded chunk loses none of them)
    mov ecx, [rbx + CS_CX]
    mov edx, [rbx + CS_CZ]
    lea r8, [rsi + CB_EXTRA + 4]
    mov r9d, CB_EXTRA_MAX / 2 - 8
    call tileents_chunk_save
    mov [rsi + CB_EXTRA], eax
    lea rdi, [rsi + CB_EXTRA + 4]
    add rdi, rax
    mov LV(0), rdi
    mov ecx, [rbx + CS_CX]
    mov edx, [rbx + CS_CZ]
    lea r8, [rdi + 4]
    mov r9d, CB_EXTRA_MAX - 8
    sub r9d, [rsi + CB_EXTRA]
    call entity_chunk_save
    mov rdi, LV(0)
    mov [rdi], eax
    lea rdi, [rdi + 4 + rax]
    lea rax, [rsi + CB_EXTRA]
    sub rdi, rax
    mov [rsi + CB_EXTRA_LEN], edi
    mov rcx, rsi
    lea rdx, [evict_file]
    call chunk_file_write
    test eax, eax
    jz .fail
    and dword [rbx + CS_FLAGS], ~CSF_DIRTY
.ok:
    mov eax, 1
    jmp .ret
.fail:
    inc dword [chunks_save_failures]
    xor eax, eax
.ret:
    PROC_END

; save (if dirty) and unload the chunk in slot rcx. eax = 0 if saving failed
; (the chunk then stays loaded so nothing is lost)
evict_slot:
    PROC_BEGIN
    mov rbx, rcx
    cmp dword [evict_wait], 0
    je .save
    test dword [rbx + CS_FLAGS], CSF_DIRTY
    jz .save
    xor eax, eax                     ; a save failed lately: not yet again
    jmp .ret
.save:
    call save_slot
    test eax, eax
    jnz .saved
    mov dword [evict_wait], SAVE_RETRY
    jmp .ret
.saved:
    mov ecx, [rbx + CS_CX]
    mov edx, [rbx + CS_CZ]
    call entity_chunk_unload
    mov ecx, [rbx + CS_CX]
    mov edx, [rbx + CS_CZ]
    call tileents_chunk_unload
    mov rcx, rbx
    call clear_slot_cells
    mov dword [rbx + CS_STATE], CSS_EMPTY
    mov dword [rbx + CS_FLAGS], 0
    mov eax, 1
.ret:
    PROC_END

; save every loaded dirty chunk; eax = 1 if all succeeded
chunks_save_all:
    PROC_BEGIN
    mov r12d, 1
    lea rbx, [chunk_slots]
    xor esi, esi
.slot:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .next
    mov rcx, rbx
    call save_slot
    and r12d, eax
.next:
    add rbx, CSLOT_SIZE
    inc esi
    cmp esi, WCHUNKS * WCHUNKS
    jb .slot
    mov eax, r12d
    PROC_END

; ================================================================ frame update
; eax = Chebyshev distance of chunk (ecx, edx) from the centre chunk. leaf
chunk_distance:
    mov eax, ecx
    sub eax, [center_cx]
    mov r9d, eax
    neg eax
    cmovs eax, r9d
    mov r9d, edx
    sub r9d, [center_cz]
    mov r10d, r9d
    neg r9d
    cmovs r9d, r10d
    cmp eax, r9d
    cmovl eax, r9d
    ret

; move the origin by whole chunks when the player is far from it
origin_check:
    PROC_BEGIN
    movss xmm0, [player_x]
    comiss xmm0, [f_rebase]
    ja .move
    comiss xmm0, [f_rebase_neg]
    jb .move
    movss xmm0, [player_z]
    comiss xmm0, [f_rebase]
    ja .move
    comiss xmm0, [f_rebase_neg]
    jb .move
    jmp .done
.move:
    movss xmm0, [player_x]
    mulss xmm0, [f_inv16]
    roundss xmm0, xmm0, 1
    cvttss2si r12d, xmm0
    shl r12d, CHUNK_BITS             ; shift x
    movss xmm0, [player_z]
    mulss xmm0, [f_inv16]
    roundss xmm0, xmm0, 1
    cvttss2si r13d, xmm0
    shl r13d, CHUNK_BITS
    add [world_origin_x], r12d
    add [world_origin_z], r13d
    cvtsi2ss xmm1, r12d
    movss xmm0, [player_x]
    subss xmm0, xmm1
    movss [player_x], xmm0
    cvtsi2ss xmm1, r13d
    movss xmm0, [player_z]
    subss xmm0, xmm1
    movss [player_z], xmm0
    mov ecx, r12d
    mov edx, r13d
    call entity_rebase
    mov ecx, r12d
    mov edx, r13d
    call particles_rebase
.done:
    PROC_END

; work out the centre chunk and radius
set_center:
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    sar eax, CHUNK_BITS
    mov [center_cx], eax
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    sar eax, CHUNK_BITS
    mov [center_cz], eax
    mov eax, [load_radius]
    mov ecx, 1
    cmp eax, ecx
    cmovl eax, ecx
    mov ecx, MAX_RADIUS
    cmp eax, ecx
    cmovg eax, ecx
    mov [radius], eax
    ret

; copy finished jobs into the window
commit_jobs:
    PROC_BEGIN 16
    xor ebx, ebx
.job:
    lea rax, [job_state]
    cmp dword [rax + rbx * 4], JOB_DONE
    jne .next
    imul rsi, rbx, JOBBUF_STRIDE
    lea rax, [job_bufs]
    add rsi, rax
    mov r12d, [rsi + CB_CX]
    mov r13d, [rsi + CB_CZ]
    mov ecx, r12d
    mov edx, r13d
    call slot_ptr
    mov rdi, rax
    cmp [rdi + CS_CX], r12d
    jne .stale
    cmp [rdi + CS_CZ], r13d
    jne .stale
    cmp dword [rdi + CS_STATE], CSS_LOADING
    jne .stale
    cmp [rdi + CS_JOB], ebx
    jne .stale
    mov ecx, r12d
    mov edx, r13d
    call chunk_distance
    mov ecx, [radius]
    inc ecx
    cmp eax, ecx
    jg .drop
    mov rcx, rsi
    call buf_to_window
    mov eax, [rsi + CB_FLAGS]
    and eax, CSF_POPULATED
    mov [rdi + CS_FLAGS], eax
    mov dword [rdi + CS_STATE], CSS_READY
    ; extras from the file
    mov eax, [rsi + CB_EXTRA_LEN]
    cmp eax, 8
    jb .no_extra
    mov r8d, [rsi + CB_EXTRA]        ; block entities
    lea eax, [r8 + 8]
    cmp eax, [rsi + CB_EXTRA_LEN]
    ja .no_extra
    mov ecx, r12d
    mov edx, r13d
    mov r9d, r8d
    lea r8, [rsi + CB_EXTRA + 4]
    call tileents_chunk_load
    mov eax, [rsi + CB_EXTRA]
    lea r15, [rsi + CB_EXTRA + 4 + rax]
    mov r9d, [r15]                   ; entities
    mov eax, [rsi + CB_EXTRA]
    lea eax, [rax + r9 + 8]
    cmp eax, [rsi + CB_EXTRA_LEN]
    ja .no_extra
    mov ecx, r12d
    mov edx, r13d
    lea r8, [r15 + 4]
    call entity_chunk_load
.no_extra:
    mov ecx, r12d
    mov edx, r13d
    call light_chunk_loaded
    inc dword [committed]
    jmp .free
.drop:
    mov dword [rdi + CS_STATE], CSS_EMPTY
    jmp .free
.stale:
.free:
    lea rax, [job_state]
    mov dword [rax + rbx * 4], JOB_FREE
.next:
    inc ebx
    cmp ebx, JOBS
    jb .job
    PROC_END

; unload chunks that are too far away, then take back the light they had
; spilled into the chunks that stay
evict_far:
    PROC_BEGIN
    xor edi, edi                     ; chunks unloaded
    lea rbx, [chunk_slots]
    xor esi, esi
.slot:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .next
    mov ecx, [rbx + CS_CX]
    mov edx, [rbx + CS_CZ]
    call chunk_distance
    mov ecx, [radius]
    inc ecx
    cmp eax, ecx
    jle .next
    mov rcx, rbx
    call evict_slot
    test eax, eax
    jz .next
    lea rax, [gone]
    mov ecx, [rbx + CS_CX]
    mov [rax + rdi * 8], ecx
    mov ecx, [rbx + CS_CZ]
    mov [rax + rdi * 8 + 4], ecx
    inc edi
.next:
    add rbx, CSLOT_SIZE
    inc esi
    cmp esi, WCHUNKS * WCHUNKS
    jb .slot
    xor esi, esi
.light:
    cmp esi, edi
    jae .done
    lea rax, [gone]
    mov ecx, [rax + rsi * 8]
    mov edx, [rax + rsi * 8 + 4]
    call light_chunk_unloaded
    inc esi
    jmp .light
.done:
    PROC_END

; eax = 1 if chunk (ecx, edx) was queued or is present, 0 if no job is free
request_chunk:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    call slot_ptr
    mov rbx, rax
    cmp dword [rbx + CS_STATE], CSS_EMPTY
    je .empty
    cmp [rbx + CS_CX], r12d
    jne .other
    cmp [rbx + CS_CZ], r13d
    je .present
.other:
    cmp dword [rbx + CS_STATE], CSS_LOADING
    je .present                      ; wait for that job to finish
    mov rcx, rbx                     ; a far chunk still holds the slot
    call evict_slot
    test eax, eax
    jz .present                      ; could not save it: keep it
    mov ecx, [rbx + CS_CX]
    mov edx, [rbx + CS_CZ]
    call light_chunk_unloaded
.empty:
    xor esi, esi
    lea rdi, [job_state]
.find:
    cmp dword [rdi + rsi * 4], JOB_FREE
    je .found
    inc esi
    cmp esi, JOBS
    jb .find
    xor eax, eax
    jmp .ret
.found:
    lea rax, [job_cx]
    mov [rax + rsi * 4], r12d
    lea rax, [job_cz]
    mov [rax + rsi * 4], r13d
    mov [rbx + CS_CX], r12d
    mov [rbx + CS_CZ], r13d
    mov dword [rbx + CS_FLAGS], 0
    mov [rbx + CS_JOB], esi
    mov dword [rbx + CS_STATE], CSS_LOADING
    mov dword [rdi + rsi * 4], JOB_QUEUED
    mov rcx, [sem_jobs]
    mov edx, 1
    xor r8d, r8d
    call ReleaseSemaphore
.present:
    mov eax, 1
.ret:
    PROC_END

; queue missing chunks, nearest rings first
request_near:
    PROC_BEGIN
    xor r12d, r12d                   ; ring
.ring:
    mov r13d, r12d
    neg r13d                         ; dz
.dz:
    mov r14d, r12d
    neg r14d                         ; dx
.dx:
    mov eax, r14d
    cdq
    xor eax, edx
    sub eax, edx
    mov ecx, r13d
    mov edx, ecx
    sar edx, 31
    xor ecx, edx
    sub ecx, edx
    cmp eax, r12d
    je .on_ring
    cmp ecx, r12d
    jne .skip
.on_ring:
    mov ecx, [center_cx]
    add ecx, r14d
    mov edx, [center_cz]
    add edx, r13d
    call request_chunk
    test eax, eax
    jz .done
.skip:
    inc r14d
    cmp r14d, r12d
    jle .dx
    inc r13d
    cmp r13d, r12d
    jle .dz
    inc r12d
    cmp r12d, [radius]
    jle .ring
.done:
    PROC_END

; rax = slot of chunk (ecx, edx) if it is ready, else 0
ready_slot:
    sub rsp, 40
    mov [rsp + 24], ecx
    mov [rsp + 28], edx
    call slot_ptr
    mov ecx, [rsp + 24]
    mov edx, [rsp + 28]
    add rsp, 40
    cmp [rax + CS_CX], ecx
    jne .no
    cmp [rax + CS_CZ], edx
    jne .no
    cmp dword [rax + CS_STATE], CSS_READY
    jne .no
    ret
.no:
    xor eax, eax
    ret

; populate every ready chunk whose three +x / +z neighbours are ready
populate_ready:
    PROC_BEGIN
    lea rbx, [chunk_slots]
    xor esi, esi
.slot:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .next
    test dword [rbx + CS_FLAGS], CSF_POPULATED
    jnz .next
    mov r12d, [rbx + CS_CX]
    mov r13d, [rbx + CS_CZ]
    lea ecx, [r12 + 1]
    mov edx, r13d
    call ready_slot
    test rax, rax
    jz .next
    mov r14, rax
    mov ecx, r12d
    lea edx, [r13 + 1]
    call ready_slot
    test rax, rax
    jz .next
    mov r15, rax
    lea ecx, [r12 + 1]
    lea edx, [r13 + 1]
    call ready_slot
    test rax, rax
    jz .next
    mov rdi, rax
    or dword [rbx + CS_FLAGS], CSF_POPULATED | CSF_DIRTY
    or dword [r14 + CS_FLAGS], CSF_DIRTY
    or dword [r15 + CS_FLAGS], CSF_DIRTY
    or dword [rdi + CS_FLAGS], CSF_DIRTY
    mov ecx, r12d
    mov edx, r13d
    call gen_populate
    ; relight the four chunks' shared area
    mov ecx, r12d
    shl ecx, CHUNK_BITS
    mov edx, r13d
    shl edx, CHUNK_BITS
    lea r8d, [rcx + 32]
    lea r9d, [rdx + 32]
    call light_relight_area
.next:
    add rbx, CSLOT_SIZE
    inc esi
    cmp esi, WCHUNKS * WCHUNKS
    jb .slot
    PROC_END

; per-frame streaming step (main thread)
chunks_update:
    PROC_BEGIN
    call origin_check
    call set_center
    cmp dword [evict_wait], 0
    je .no_wait
    dec dword [evict_wait]
.no_wait:
    mov dword [committed], 0
    call commit_jobs
    call evict_far
    call request_near
    cmp dword [committed], 0
    je .done
    call populate_ready
.done:
    PROC_END

; eax = chunks within the radius still missing or (within radius - 1) not
; yet populated
chunks_pending:
    PROC_BEGIN
    call set_center
    xor edi, edi
    mov r13d, [radius]
    neg r13d
.dz:
    mov r12d, [radius]
    neg r12d
.dx:
    mov ecx, [center_cx]
    add ecx, r12d
    mov edx, [center_cz]
    add edx, r13d
    call ready_slot
    test rax, rax
    jz .missing
    mov eax, r12d
    cdq
    xor eax, edx
    sub eax, edx
    mov ecx, r13d
    mov edx, ecx
    sar edx, 31
    xor ecx, edx
    sub ecx, edx
    cmp eax, ecx
    cmovl eax, ecx
    mov ecx, [radius]
    dec ecx
    cmp eax, ecx
    jge .next
    mov ecx, [center_cx]
    add ecx, r12d
    mov edx, [center_cz]
    add edx, r13d
    call ready_slot
    test dword [rax + CS_FLAGS], CSF_POPULATED
    jnz .next
.missing:
    inc edi
.next:
    inc r12d
    cmp r12d, [radius]
    jle .dx
    inc r13d
    cmp r13d, [radius]
    jle .dz
    mov eax, edi
    PROC_END

; tell the loading screen how far a long load is: ecx chunks of edx are done
; (edx = 0: still searching, no count). Calls chunks_load_hook(ecx, edx),
; which draws and keeps the window answering; nothing happens without one
chunks_load_report:
    mov rax, [chunks_load_hook]
    test rax, rax
    jz .none
    sub rsp, 40
    call rax
    add rsp, 40
.none:
    ret

; stream until everything around the player is loaded and populated.
; eax = 1 on success, 0 after 120 s, or soon when chunks that cannot be saved
; hold the places of the missing ones
chunks_load_sync:
    PROC_BEGIN
    mov ebx, 120000
    xor esi, esi                     ; calls with nothing new while stuck
.loop:
    call chunks_update
    call chunks_pending
    mov edi, eax                     ; still missing
    mov edx, [radius]
    lea edx, [rdx * 2 + 1]
    imul edx, edx                    ; all of them
    mov ecx, edx
    sub ecx, edi
    call chunks_load_report
    test edi, edi
    jz .ok
    cmp dword [evict_wait], 0
    je .wait
    cmp dword [committed], 0
    je .stuck
    xor esi, esi
.stuck:
    inc esi
    cmp esi, SYNC_STUCK
    jae .give_up
.wait:
    mov ecx, 1
    call Sleep
    dec ebx
    jnz .loop
.give_up:
    xor eax, eax
    jmp .ret
.ok:
    mov eax, 1
.ret:
    PROC_END

; forget every loaded chunk without saving (world switch, tests). Waits for
; running jobs.
chunks_reset:
    PROC_BEGIN
    mov dword [evict_wait], 0
.drain:
    xor ebx, ebx
    xor esi, esi                     ; jobs still running
    lea rdi, [job_state]
.job:
    mov eax, JOB_QUEUED
    mov ecx, JOB_FREE
    lock cmpxchg [rdi + rbx * 4], ecx
    cmp dword [rdi + rbx * 4], JOB_RUNNING
    jne .not_running
    inc esi
    jmp .next_job
.not_running:
    mov dword [rdi + rbx * 4], JOB_FREE
.next_job:
    inc ebx
    cmp ebx, JOBS
    jb .job
    test esi, esi
    jz .drained
    mov ecx, 1
    call Sleep
    jmp .drain
.drained:
    lea rbx, [chunk_slots]
    xor esi, esi
.slot:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .blank
    mov rcx, rbx
    call clear_slot_cells
.blank:
    mov dword [rbx + CS_CX], 0x7FFFFFFF
    mov dword [rbx + CS_CZ], 0x7FFFFFFF
    mov dword [rbx + CS_STATE], CSS_EMPTY
    mov dword [rbx + CS_FLAGS], 0
    add rbx, CSLOT_SIZE
    inc esi
    cmp esi, WCHUNKS * WCHUNKS
    jb .slot
    call entity_clear_all
    call tileents_clear
    call sched_clear
    call hooks_reset_run
    PROC_END
