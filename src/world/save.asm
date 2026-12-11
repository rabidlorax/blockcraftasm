; Blockcraft ASM - world slots, chunk files, the level file, autosave and the
; session lock.
; Owner: P24 SAVE (foundation by ARCH).
;
; Layout:  <exe folder>\saves\world1 .. world5\   (slot 0 = _selftest, tests)
;            level.dat                    player, time, seed, sections
;            level.dat_old                the level file before the last one
;            session.lock                 held open while the world is played
;            <cx&63 hex>\<cz&63 hex>\c.<cx hex8>.<cz hex8>.dat   one per chunk
;
; POWER CUTS. Every file is written to <name>.tmp, flushed to the disk
; (FlushFileBuffers) and only then renamed over the old one (MoveFileEx
; REPLACE_EXISTING | WRITE_THROUGH), so at every moment the previous file or
; the new one is complete. level.dat additionally keeps the one before as
; level.dat_old; loading takes the first good one of level.dat, level.dat.tmp
; (cut between the two renames) and level.dat_old. Every file ends with an
; FNV-1a checksum; a file that fails its checks is renamed to <name>.bad. If
; a world had a level file and none is good, nothing is written to it at all.
;
; AUTOSAVE (TICK hook): every 2 s the changed chunks around the player (two per
; tick) and then level.dat; in between, one changed chunk elsewhere every
; other tick, the same one at most every 20 s. Chunks holding entities, or
; that lost one, count as changed.
;
; INTERFACE (Win64; slot ecx = 1..5, 0 = self-test)
;   save_init()                 once at start
;   save_select_slot(slot) -> eax 1, or 0 when another copy of the game has the
;       world (then nothing is read or written)
;   save_disable()              forget the slot and release its lock
;   save_all() -> eax 1 if everything was written (call before leaving a world)
;   save_world_exists(slot) -> eax
;   save_slot_locked(slot) -> eax 1 if another copy holds it
;   save_world_size(slot) -> rax bytes on disk (walks the folder: ask once per
;       screen, not per frame)
;   save_format_size(rcx buf, rdx bytes) -> rax end of "12.3 MB"
;   save_delete_world(slot) -> eax 1 if gone, 0 if in use
;   save_level_write() / save_level_read() -> eax
%include "common.inc"

extern CreateFileA, ReadFile, WriteFile, CloseHandle, MoveFileExA
extern CreateDirectoryA, GetModuleFileNameA, GetFileAttributesA, DeleteFileA
extern FindFirstFileA, FindNextFileA, FindClose, RemoveDirectoryA
extern FlushFileBuffers, GetLastError, Sleep, GetTickCount
extern GetSystemTimeAsFileTime

global save_init, save_select_slot, save_disable, save_enabled, world_dir
global chunk_file_read, chunk_file_write, chunk_file_path, delete_tree
global save_delete_world, save_world_size, save_format_size
global save_slot_locked, save_cleanup
global save_level_write, save_level_read, save_all, save_world_exists
global fnv1a, file_write_atomic, file_read_all

TICK save_autotick

%define GENERIC_READ     0x80000000
%define GENERIC_WRITE    0x40000000
%define OPEN_EXISTING    3
%define CREATE_ALWAYS    2
%define OPEN_ALWAYS      4
%define FILE_NORMAL      0x80
%define SHARE_READ       1
%define SHARE_READ_DEL   5
%define MOVE_FLAGS       9               ; REPLACE_EXISTING | WRITE_THROUGH
%define ATTR_DIR         0x10
%define ATTR_REPARSE     0x400
%define TAG_SURROGATE    0x20000000      ; reparse tag of a link or junction
%define ERR_ACCESS       5
%define ERR_SHARING      32
%define ERR_LOCK         33
%define ERR_NOT_EMPTY    145
%define BUSY_TRIES       60              ; x 5 ms, for a file another program holds

%define CHUNK_MAGIC      0x31434342      ; "BCC1"
%define LEVEL_MAGIC      0x314C4342      ; "BCL1"
%define CHUNK_HEADER     32
%define CHUNK_FIXED      (CHUNK_HEADER + CHUNK_CELLS + CHUNK_CELLS / 2 + CHUNK_CELLS + 256)
%define LEVEL_MAX        65536
%define TAG_INV          0x30564E49      ; "INV0"
%define TAG_PLAYER       0x30524C50      ; "PLR0"
%define TAG_SAVE         0x30564153      ; "SAV0": velocity, on ground, last played
%define TAG_GRID         0x30445247      ; "GRD0": the crafting table's 3x3 grid
%define SAVE_BYTES       24

; bits of level_mask, in the order of level_names
%define LVL_DAT          1
%define LVL_TMP          2
%define LVL_OLD          4
%define LVL_BAD          8
%define LVL_OLD_BAD      16
%define LVL_NAMES        5

%define NSLOTS           (WCHUNKS * WCHUNKS)
%define AUTO_LEVEL_TICKS 40              ; level.dat and the near chunks: 2 s
%define AUTO_NEAR_STEP   2               ; near chunks written per tick
%define AUTO_BG_TICKS    400             ; one distant chunk at most every 20 s

section .rdata
s_saves:        db "saves\", 0
s_world:        db "world", 0
s_selftest:     db "_selftest", 0
s_level:        db "level.dat", 0
s_level_tmp:    db "level.dat.tmp", 0
s_level_old:    db "level.dat_old", 0
s_level_bad:    db "level.dat.bad", 0
s_old_bad:      db "level.dat_old.bad", 0
s_lock:         db "session.lock", 0
s_tmp:          db ".tmp", 0
s_bad:          db ".bad", 0
s_dat:          db ".dat", 0
s_deleted:      db ".deleted", 0
s_orphan:       db ".orphan", 0
s_slash:        db "\", 0
s_all:          db "\*", 0
s_two:          db "??", 0               ; the chunk folders
s_leftovers:    db "*.deleted*", 0
msg_in_use:     db "WORLD OPEN IN ANOTHER WINDOW - NOT SAVING", 0
msg_damaged:    db "WORLD DATA DAMAGED - NOT SAVING", 0
msg_failed:     db "SAVING FAILED", 0
align 8
level_names:    dq s_level, s_level_tmp, s_level_old, s_level_bad, s_old_bad

section .bss
alignb 8
lock_handle:    resq 1                   ; 0 = no lock held
lock_slot:      resd 1                   ; valid while lock_handle is set
save_enabled:   resd 1
level_on_disk:  resd 1                   ; no chunk is written before level.dat
level_tried:    resd 1                   ; a level file was written or tried
auto_ticks:     resd 1
ckpt_active:    resd 1
ckpt_start:     resd 1
auto_stamp:     resd NSLOTS              ; tick the slot was last autosaved, 0 never
auto_cx:        resd NSLOTS              ; and of which chunk
auto_cz:        resd NSLOTS
ent_now:        resb NSLOTS              ; the slot holds an entity
ent_prev:       resb NSLOTS
ent_file:       resb NSLOTS              ; set by the chunk reader (workers)
hidden:         resb NSLOTS
base_dir:       resb 320                 ; the saves folder
world_dir:      resb 336                 ; folder of the selected world ("" = no saving)
level_buf:      resb LEVEL_MAX

section .text

; ---------------------------------------------------------------- helpers
; eax = FNV-1a of rdx bytes at rcx. leaf
fnv1a:
    mov eax, 2166136261
    test rdx, rdx
    jz .done
.byte:
    movzx r8d, byte [rcx]
    xor eax, r8d
    imul eax, eax, 16777619
    inc rcx
    dec rdx
    jnz .byte
.done:
    ret

; rcx = rdx followed by r8; rax = the terminator
path_join:
    push rbx
    sub rsp, 32
    mov rbx, r8
    call str_copy
    mov rcx, rax
    mov rdx, rbx
    call str_copy
    add rsp, 32
    pop rbx
    ret

; append the number edx to string rcx
path_number:
    push rbx
    push rsi
    sub rsp, 40
    mov rbx, rcx
    mov esi, edx
    call str_len
    lea rcx, [rbx + rax]
    mov edx, esi
    call str_int
    add rsp, 40
    pop rsi
    pop rbx
    ret

; call right after a failed file call. eax = 1 (after 5 ms) if the file is
; there but held by another program (a sync tool, a virus scanner)
file_busy:
    sub rsp, 40
    call GetLastError
    cmp eax, ERR_ACCESS
    je .wait
    cmp eax, ERR_SHARING
    je .wait
    cmp eax, ERR_LOCK
    je .wait
    cmp eax, ERR_NOT_EMPTY
    je .wait
    xor eax, eax
    jmp .out
.wait:
    mov ecx, 5
    call Sleep
    mov eax, 1
.out:
    add rsp, 40
    ret

; rax = CreateFileA(rcx path, edx access, r8d share, r9d disposition),
; retried while the file is busy; -1 on failure
open_retry:
    PROC_BEGIN
    mov rbx, rcx
    mov r12d, edx
    mov r13d, r8d
    mov r14d, r9d
    mov r15d, BUSY_TRIES
.try:
    mov rcx, rbx
    mov edx, r12d
    mov r8d, r13d
    xor r9d, r9d
    mov [rsp + 32], r14d
    mov dword [rsp + 40], FILE_NORMAL
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    jne .done
    call file_busy
    test eax, eax
    jz .fail
    dec r15d
    jnz .try
.fail:
    mov rax, -1
.done:
    PROC_END

; eax = 1 if file rcx now holds the rdx bytes at r8, on the disk
write_flushed:
    PROC_BEGIN 16
    mov r12d, edx
    mov r13, r8
    mov edx, GENERIC_WRITE
    xor r8d, r8d
    mov r9d, CREATE_ALWAYS
    call open_retry
    cmp rax, -1
    je .fail
    mov rbx, rax
    mov dword LV(0), 0
    mov rcx, rbx
    mov rdx, r13
    mov r8d, r12d
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    xor esi, esi
    test eax, eax
    jz .close
    cmp LV(0), r12d
    jne .close
    mov rcx, rbx
    call FlushFileBuffers
    test eax, eax
    setnz al
    movzx esi, al
.close:
    mov rcx, rbx
    call CloseHandle
    mov eax, esi
    jmp .ret
.fail:
    xor eax, eax
.ret:
    PROC_END

; eax = 1 if rcx was renamed to rdx (replacing a file there)
move_retry:
    PROC_BEGIN
    mov rbx, rcx
    mov r12, rdx
    mov r13d, BUSY_TRIES
.try:
    mov rcx, rbx
    mov rdx, r12
    mov r8d, MOVE_FLAGS
    call MoveFileExA
    test eax, eax
    jnz .ok
    call file_busy
    test eax, eax
    jz .ret
    dec r13d
    jnz .try
    xor eax, eax
    jmp .ret
.ok:
    mov eax, 1
.ret:
    PROC_END

; eax = 1 if writing rdx bytes from r8 to file rcx through rcx.tmp worked
file_write_atomic:
    PROC_BEGIN 336
    mov r12, rcx
    mov r13, rdx
    mov r14, r8
    lea rcx, LV(0)
    mov rdx, r12
    lea r8, [s_tmp]
    call path_join
    lea rcx, LV(0)
    mov rdx, r13
    mov r8, r14
    call write_flushed
    test eax, eax
    jz .fail
    lea rcx, LV(0)
    mov rdx, r12
    call move_retry
    test eax, eax
    jnz .ret
.fail:
    lea rcx, LV(0)
    call DeleteFileA
    xor eax, eax
.ret:
    PROC_END

; eax = bytes read from file rcx into rdx (at most r8d), -1 if it cannot be
; opened
file_read_all:
    PROC_BEGIN 16
    mov r12, rdx
    mov r13d, r8d
    mov edx, GENERIC_READ
    mov r8d, SHARE_READ_DEL
    mov r9d, OPEN_EXISTING
    call open_retry
    cmp rax, -1
    je .none
    mov rbx, rax
    mov rcx, rbx
    mov rdx, r12
    mov r8d, r13d
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call ReadFile
    mov esi, eax
    mov rcx, rbx
    call CloseHandle
    mov eax, -1
    test esi, esi
    jz .ret
    mov eax, LV(0)
    jmp .ret
.none:
    mov eax, -1
.ret:
    PROC_END

; rename file rcx to rcx.bad (keep a damaged file for recovery)
quarantine:
    PROC_BEGIN 336
    mov r12, rcx
    lea rcx, LV(0)
    mov rdx, r12
    lea r8, [s_bad]
    call path_join
    mov rcx, r12
    lea rdx, LV(0)
    call move_retry
    PROC_END

; ---------------------------------------------------------------- slots
; find the saves folder next to the executable
save_init:
    PROC_BEGIN
    xor ecx, ecx
    lea rdx, [base_dir]
    mov r8d, 260
    call GetModuleFileNameA
    lea rsi, [base_dir]
    mov rdi, rsi
.scan:
    mov al, [rsi]
    test al, al
    jz .cut
    inc rsi
    cmp al, '\'
    jne .scan
    mov rdi, rsi
    jmp .scan
.cut:
    mov rcx, rdi
    lea rdx, [s_saves]
    call str_copy
    lea rcx, [base_dir]
    xor edx, edx
    call CreateDirectoryA
    call save_disable
    call save_cleanup
    PROC_END

; finish deletions that were cut short
save_cleanup:
    PROC_BEGIN 1024                  ; 0 pattern / path (336), 336 find data
    lea rcx, LV(0)
    lea rdx, [base_dir]
    lea r8, [s_leftovers]
    call path_join
    lea rcx, LV(0)
    lea rdx, LV(336)
    call FindFirstFileA
    cmp rax, -1
    je .done
    mov rbx, rax
.entry:
    test dword LV(336), ATTR_DIR
    jz .next
    lea rcx, LV(0)
    lea rdx, [base_dir]
    lea r8, LV(336 + 44)
    call path_join
    lea rcx, LV(0)
    call delete_tree
.next:
    mov rcx, rbx
    lea rdx, LV(336)
    call FindNextFileA
    test eax, eax
    jnz .entry
    mov rcx, rbx
    call FindClose
.done:
    PROC_END

; build the folder of slot ecx (0 = self-test), with its backslash, into rdx
slot_dir:
    PROC_BEGIN
    mov rbx, rdx
    mov r12d, ecx
    mov rcx, rbx
    lea rdx, [base_dir]
    call str_copy
    mov rcx, rax
    test r12d, r12d
    jnz .numbered
    lea rdx, [s_selftest]
    call str_copy
    jmp .slash
.numbered:
    lea rdx, [s_world]
    call str_copy
    mov rcx, rax
    mov edx, r12d
    call str_int
.slash:
    mov word [rax], '\'
    PROC_END

; the same without the trailing backslash
slot_dir_bare:
    push rbx
    sub rsp, 32
    mov rbx, rdx
    call slot_dir
    mov rcx, rbx
    call str_len
    mov byte [rbx + rax - 1], 0
    add rsp, 32
    pop rbx
    ret

; eax = LVL_* bits of the level files present in folder rcx
level_mask:
    PROC_BEGIN 336
    mov r12, rcx
    xor ebx, ebx                     ; mask
    xor esi, esi
.next:
    lea rcx, LV(0)
    mov rdx, r12
    lea rax, [level_names]
    mov r8, [rax + rsi * 8]
    call path_join
    lea rcx, LV(0)
    call GetFileAttributesA
    cmp eax, -1
    je .skip
    bts ebx, esi
.skip:
    inc esi
    cmp esi, LVL_NAMES
    jb .next
    mov eax, ebx
    PROC_END

; ---------------------------------------------------------------- session lock
; The lock is the open handle itself (others may read the file, not write it),
; so it ends with the program, also after a crash or a power cut.
lock_release:
    sub rsp, 40
    mov rcx, [lock_handle]
    test rcx, rcx
    jz .done
    call CloseHandle
    mov qword [lock_handle], 0
.done:
    add rsp, 40
    ret

; take the lock of world folder rcx and stamp it; eax = 1 if it is ours
lock_acquire:
    PROC_BEGIN 336
    mov rdx, rcx
    lea rcx, LV(0)
    lea r8, [s_lock]
    call path_join
    lea rcx, LV(0)
    mov edx, GENERIC_WRITE
    mov r8d, SHARE_READ
    mov r9d, OPEN_ALWAYS
    call open_retry
    cmp rax, -1
    je .fail
    mov [lock_handle], rax
    mov rbx, rax
    lea rcx, LV(320)
    call GetSystemTimeAsFileTime
    mov rcx, rbx
    lea rdx, LV(320)
    mov r8d, 8
    lea r9, LV(328)
    mov qword [rsp + 32], 0
    call WriteFile
    mov eax, 1
    jmp .ret
.fail:
    xor eax, eax
.ret:
    PROC_END

; eax = 1 if another program holds the world of slot ecx
save_slot_locked:
    PROC_BEGIN 336
    cmp qword [lock_handle], 0
    je .ask
    cmp ecx, [lock_slot]
    je .no                           ; we hold it
.ask:
    lea rdx, LV(0)
    call slot_dir
    lea rcx, LV(0)
    call str_len
    lea rcx, LV(0)
    add rcx, rax
    lea rdx, [s_lock]
    call str_copy
    lea rcx, LV(0)
    mov edx, GENERIC_WRITE
    mov r8d, SHARE_READ
    xor r9d, r9d
    mov dword [rsp + 32], OPEN_EXISTING
    mov dword [rsp + 40], FILE_NORMAL
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .failed
    mov rcx, rax
    call CloseHandle
    jmp .no
.failed:
    call GetLastError
    cmp eax, ERR_SHARING
    jne .no
    mov eax, 1
    jmp .ret
.no:
    xor eax, eax
.ret:
    PROC_END

; a slot with chunk folders but no level file at all is a world whose creation
; was cut short: move it aside (nothing is deleted) so the two never mix
orphan_check:
    PROC_BEGIN 1024                  ; 0 folder (336), 336 find data, 656 other
    mov ebx, ecx
    lea rdx, LV(0)
    call slot_dir
    lea rcx, LV(0)
    call level_mask
    test eax, eax
    jnz .done
    lea rcx, LV(656)
    lea rdx, LV(0)
    lea r8, [s_two]
    call path_join
    lea rcx, LV(656)
    lea rdx, LV(336)
    call FindFirstFileA
    cmp rax, -1
    je .done
    mov rsi, rax
    xor edi, edi                     ; found a chunk folder
.entry:
    test dword LV(336), ATTR_DIR
    jz .next
    cmp byte LV(336 + 44), '.'
    je .next
    mov edi, 1
.next:
    mov rcx, rsi
    lea rdx, LV(336)
    call FindNextFileA
    test eax, eax
    jnz .entry
    mov rcx, rsi
    call FindClose
    test edi, edi
    jz .done
    mov ecx, ebx
    lea rdx, LV(0)
    call slot_dir_bare
    lea rcx, LV(656)
    lea rdx, LV(0)
    lea r8, [s_orphan]
    call path_join
    call GetTickCount
    mov edx, eax
    lea rcx, LV(656)
    call path_number
    lea rcx, LV(0)
    lea rdx, LV(656)
    call move_retry
.done:
    PROC_END

; use world slot ecx (1..5, or 0 for the self-test folder) for all files.
; eax = 1, or 0 if another copy of the game has it
save_select_slot:
    PROC_BEGIN
    mov ebx, ecx
    call save_disable
    mov [world_slot], ebx
    mov ecx, ebx
    call orphan_check
    mov ecx, ebx
    lea rdx, [world_dir]
    call slot_dir
    lea rcx, [world_dir]
    xor edx, edx
    call CreateDirectoryA
    lea rcx, [world_dir]
    call lock_acquire
    test eax, eax
    jnz .locked
    mov byte [world_dir], 0
    lea rcx, [msg_in_use]
    call show_message
    xor eax, eax
    jmp .ret
.locked:
    mov [lock_slot], ebx
    mov dword [save_enabled], 1
    lea rcx, [world_dir]
    call level_mask
    and eax, LVL_DAT | LVL_TMP | LVL_OLD
    mov [level_on_disk], eax
    mov dword [level_tried], 0
    call auto_reset
    mov eax, 1
.ret:
    PROC_END

; play without files: nothing is read, writes succeed without writing
save_disable:
    sub rsp, 40
    call lock_release
    mov byte [world_dir], 0
    mov dword [save_enabled], 0
    add rsp, 40
    ret

; eax = 1 if slot ecx holds a world (any level file, damaged ones too)
save_world_exists:
    PROC_BEGIN 336
    lea rdx, LV(0)
    call slot_dir
    lea rcx, LV(0)
    call level_mask
    test eax, eax
    setnz al
    movzx eax, al
    PROC_END

; ---------------------------------------------------------------- chunk files
; write the path of chunk (edx = cx, r8d = cz) to rcx; with r9d = 1 also
; create its two folders. rax = end of the string
chunk_file_path:
    PROC_BEGIN
    mov rbx, rcx
    mov r12d, edx
    mov r13d, r8d
    mov r14d, r9d
    lea rdx, [world_dir]
    call str_copy
    mov r10d, r12d
    and r10d, 63
    mov rcx, rax
    call hex2_at
    mov rdi, rax
    test r14d, r14d
    jz .dir1
    mov byte [rdi], 0
    mov rcx, rbx
    xor edx, edx
    call CreateDirectoryA
.dir1:
    mov byte [rdi], '\'
    inc rdi
    mov r10d, r13d
    and r10d, 63
    mov rcx, rdi
    call hex2_at
    mov rdi, rax
    test r14d, r14d
    jz .dir2
    mov byte [rdi], 0
    mov rcx, rbx
    xor edx, edx
    call CreateDirectoryA
.dir2:
    mov word [rdi], '\c'
    mov byte [rdi + 2], '.'
    lea rcx, [rdi + 3]
    mov edx, r12d
    call str_hex
    mov byte [rax], '.'
    lea rcx, [rax + 1]
    mov edx, r13d
    call str_hex
    mov rcx, rax
    lea rdx, [s_dat]
    call str_copy
    PROC_END

; hex2 with the value in r10d and the output at rcx. leaf
hex2_at:
    mov edx, r10d
    shr edx, 4
    and edx, 15
    lea r11, [hexdig]
    movzx edx, byte [r11 + rdx]
    mov [rcx], dl
    mov edx, r10d
    and edx, 15
    movzx edx, byte [r11 + rdx]
    mov [rcx + 1], dl
    mov byte [rcx + 2], 0
    lea rax, [rcx + 2]
    ret

; write chunk buffer rcx (CB_CX, CB_CZ, CB_FLAGS, extras) to its file, packing
; it in file buffer rdx. eax = 1 on success (always 1 when saving is off)
chunk_file_write:
    PROC_BEGIN 336
    mov rsi, rcx
    mov rdi, rdx
    cmp dword [save_enabled], 0
    je .ok
    cmp dword [level_on_disk], 0
    jne .write
    cmp dword [level_tried], 0       ; world still being made: it can be
    je .ok                           ; made again, so write nothing yet
    call save_level_write            ; made, but the level file failed: try
    cmp dword [level_on_disk], 0     ; again, and say "not saved" if it still
    jne .write                       ; does, so that the chunk stays loaded
    xor eax, eax
    jmp .ret
.write:
    ; header
    mov dword [rdi], CHUNK_MAGIC
    mov dword [rdi + 4], 1
    mov eax, [rsi + CB_CX]
    mov [rdi + 8], eax
    mov eax, [rsi + CB_CZ]
    mov [rdi + 12], eax
    mov eax, [rsi + CB_FLAGS]
    mov [rdi + 16], eax
    mov ecx, [rsi + CB_EXTRA_LEN]
    cmp ecx, CB_EXTRA_MAX
    jbe .extra_ok
    xor ecx, ecx
.extra_ok:
    mov [rdi + 20], ecx
    lea eax, [rcx + CHUNK_FIXED + 4]
    mov [rdi + 24], eax              ; whole file length
    mov dword [rdi + 28], 0
    mov r12d, eax
    ; blocks
    lea rcx, [rdi + CHUNK_HEADER]
    lea rdx, [rsi + CB_BLOCKS]
    mov r8d, CHUNK_CELLS
    call mem_copy
    ; data, two cells per byte
    lea r8, [rdi + CHUNK_HEADER + CHUNK_CELLS]
    xor ecx, ecx
.pack:
    movzx eax, byte [rsi + CB_DATA + rcx * 2]
    and eax, 15
    movzx edx, byte [rsi + CB_DATA + rcx * 2 + 1]
    shl edx, 4
    or eax, edx
    mov [r8 + rcx], al
    inc ecx
    cmp ecx, CHUNK_CELLS / 2
    jb .pack
    lea rcx, [rdi + CHUNK_HEADER + CHUNK_CELLS + CHUNK_CELLS / 2]
    lea rdx, [rsi + CB_LIGHT]
    mov r8d, CHUNK_CELLS + 256       ; light and height map are adjacent
    call mem_copy
    lea rcx, [rdi + CHUNK_FIXED]
    lea rdx, [rsi + CB_EXTRA]
    mov r8d, [rdi + 20]
    call mem_copy
    mov rcx, rdi
    lea edx, [r12 - 4]
    call fnv1a
    lea ecx, [r12 - 4]
    mov [rdi + rcx], eax
    ; file
    lea rcx, LV(0)
    mov edx, [rsi + CB_CX]
    mov r8d, [rsi + CB_CZ]
    mov r9d, 1
    call chunk_file_path
    lea rcx, LV(0)
    mov edx, r12d
    mov r8, rdi
    call file_write_atomic
    jmp .ret
.ok:
    mov eax, 1
.ret:
    PROC_END

; fill chunk buffer rcx with chunk (edx = cx, r8d = cz) from its file, using
; file buffer r9. eax = 1 if read, 0 if there is no good file. Called from
; worker threads: uses only locals and its arguments.
chunk_file_read:
    PROC_BEGIN 336
    mov rsi, rcx
    mov r12d, edx
    mov r13d, r8d
    mov rdi, r9
    cmp dword [save_enabled], 0
    je .none
    lea rcx, LV(0)
    mov edx, r12d
    mov r8d, r13d
    xor r9d, r9d
    call chunk_file_path
    lea rcx, LV(0)
    mov rdx, rdi
    mov r8d, CHUNK_FIXED + CB_EXTRA_MAX + 4
    call file_read_all
    cmp eax, -1
    je .none
    mov r14d, eax
    cmp r14d, CHUNK_FIXED + 4
    jb .bad
    cmp dword [rdi], CHUNK_MAGIC
    jne .bad
    cmp dword [rdi + 4], 1
    jne .bad
    cmp [rdi + 8], r12d
    jne .bad
    cmp [rdi + 12], r13d
    jne .bad
    cmp [rdi + 24], r14d
    jne .bad
    mov eax, [rdi + 20]
    cmp eax, CB_EXTRA_MAX
    ja .bad
    add eax, CHUNK_FIXED + 4
    cmp eax, r14d
    jne .bad
    mov rcx, rdi
    lea edx, [r14 - 4]
    call fnv1a
    lea ecx, [r14 - 4]
    cmp [rdi + rcx], eax
    jne .bad
    ; unpack
    lea rcx, [rsi + CB_BLOCKS]
    lea rdx, [rdi + CHUNK_HEADER]
    mov r8d, CHUNK_CELLS
    call mem_copy
    lea r8, [rdi + CHUNK_HEADER + CHUNK_CELLS]
    xor ecx, ecx
.unpack:
    movzx eax, byte [r8 + rcx]
    mov edx, eax
    and eax, 15
    shr edx, 4
    mov [rsi + CB_DATA + rcx * 2], al
    mov [rsi + CB_DATA + rcx * 2 + 1], dl
    inc ecx
    cmp ecx, CHUNK_CELLS / 2
    jb .unpack
    lea rcx, [rsi + CB_LIGHT]
    lea rdx, [rdi + CHUNK_HEADER + CHUNK_CELLS + CHUNK_CELLS / 2]
    mov r8d, CHUNK_CELLS + 256
    call mem_copy
    mov eax, [rdi + 16]
    and eax, CSF_POPULATED
    mov [rsi + CB_FLAGS], eax
    mov r8d, [rdi + 20]
    mov [rsi + CB_EXTRA_LEN], r8d
    lea rcx, [rsi + CB_EXTRA]
    lea rdx, [rdi + CHUNK_FIXED]
    call mem_copy
    ; remember a file with entities: one may be gone again before the first
    ; sweep sees it
    mov eax, [rsi + CB_EXTRA_LEN]
    cmp eax, 8
    jb .no_entities
    mov ecx, [rsi + CB_EXTRA]        ; length of the block entities
    lea edx, [rax - 8]
    cmp ecx, edx
    ja .no_entities
    cmp dword [rsi + CB_EXTRA + 4 + rcx], 0
    je .no_entities
    mov eax, r13d
    and eax, WCMASK
    shl eax, 5
    mov ecx, r12d
    and ecx, WCMASK
    or eax, ecx
    lea rcx, [ent_file]
    mov byte [rcx + rax], 1
.no_entities:
    ; ids the registry does not know become air
    xor ecx, ecx
    lea r8, [blk_rows]
.ids:
    movzx eax, byte [rsi + CB_BLOCKS + rcx]
    shl eax, 7
    cmp qword [r8 + rax + BR_NAME], 0
    jne .id_ok
    mov byte [rsi + CB_BLOCKS + rcx], 0
.id_ok:
    inc ecx
    cmp ecx, CHUNK_CELLS
    jb .ids
    mov eax, 1
    jmp .ret
.bad:
    lea rcx, LV(0)
    call quarantine
.none:
    xor eax, eax
.ret:
    PROC_END

; ---------------------------------------------------------------- level file
; level.dat: magic, version, seed, origin x, origin z, player x y z, yaw,
; pitch, time (8), spawn x y z, flying, slot   (64 bytes), then sections
; [tag][len][bytes] written by hooks, then the checksum.
save_level_write:
    PROC_BEGIN 1008                  ; 0 level.dat, 336 .tmp, 672 _old
    cmp dword [save_enabled], 0
    je .ok
    mov dword [level_tried], 1
    lea rdi, [level_buf]
    mov dword [rdi], LEVEL_MAGIC
    mov dword [rdi + 4], 1
    mov eax, [world_seed]
    mov [rdi + 8], eax
    mov eax, [world_origin_x]
    mov [rdi + 12], eax
    mov eax, [world_origin_z]
    mov [rdi + 16], eax
    mov eax, [player_x]
    mov [rdi + 20], eax
    mov eax, [player_y]
    mov [rdi + 24], eax
    mov eax, [player_z]
    mov [rdi + 28], eax
    mov eax, [yaw]
    mov [rdi + 32], eax
    mov eax, [pitch]
    mov [rdi + 36], eax
    mov rax, [world_time]
    mov [rdi + 40], rax
    mov eax, [spawn_x]
    mov [rdi + 48], eax
    mov eax, [spawn_y]
    mov [rdi + 52], eax
    mov eax, [spawn_z]
    mov [rdi + 56], eax
    mov eax, [flying]
    shl eax, 8
    or eax, [slot]
    mov [rdi + 60], eax
    lea rbx, [rdi + 64]
    ; sections
    mov dword [rbx], TAG_INV
    lea rcx, [rbx + 8]
    mov edx, 16384
    call inv_level_save
    mov [rbx + 4], eax
    lea rbx, [rbx + rax + 8]
    mov dword [rbx], TAG_GRID
    lea rcx, [rbx + 8]
    mov edx, 16384
    call craft_level_save
    mov [rbx + 4], eax
    lea rbx, [rbx + rax + 8]
    mov dword [rbx], TAG_PLAYER
    lea rcx, [rbx + 8]
    mov edx, 16384
    call player_level_save
    mov [rbx + 4], eax
    lea rbx, [rbx + rax + 8]
    mov dword [rbx], TAG_SAVE
    mov dword [rbx + 4], SAVE_BYTES
    mov eax, [vel_x]
    mov [rbx + 8], eax
    mov eax, [vel_y]
    mov [rbx + 12], eax
    mov eax, [vel_z]
    mov [rbx + 16], eax
    mov eax, [on_ground]
    mov [rbx + 20], eax
    lea rcx, [rbx + 24]
    call GetSystemTimeAsFileTime
    add rbx, 8 + SAVE_BYTES
    mov rcx, rdi
    mov rdx, rbx
    sub rdx, rdi
    mov r12, rdx
    call fnv1a
    mov [rbx], eax
    add r12, 4
    ; write the new one beside, keep the last one, put the new one in place
    lea rcx, LV(0)
    lea rdx, [world_dir]
    lea r8, [s_level]
    call path_join
    lea rcx, LV(336)
    lea rdx, [world_dir]
    lea r8, [s_level_tmp]
    call path_join
    lea rcx, LV(672)
    lea rdx, [world_dir]
    lea r8, [s_level_old]
    call path_join
    lea rcx, LV(336)
    mov rdx, r12
    lea r8, [level_buf]
    call write_flushed
    test eax, eax
    jz .discard
    lea rcx, LV(0)
    lea rdx, LV(672)
    call move_retry                  ; fails harmlessly the first time
    lea rcx, LV(336)
    lea rdx, LV(0)
    call move_retry
    test eax, eax
    jz .ret                          ; .tmp stays: it is the newest good one
    mov dword [level_on_disk], 1
.ok:
    mov eax, 1
    jmp .ret
.discard:
    lea rcx, LV(336)
    call DeleteFileA
    xor eax, eax
.ret:
    PROC_END

; restore the globals and sections of the ecx-byte level file in level_buf
level_apply:
    PROC_BEGIN
    mov r12d, ecx
    lea rdi, [level_buf]
    mov eax, [rdi + 8]
    mov [world_seed], eax
    mov eax, [rdi + 12]
    mov [world_origin_x], eax
    mov eax, [rdi + 16]
    mov [world_origin_z], eax
    mov eax, [rdi + 20]
    mov [player_x], eax
    mov eax, [rdi + 24]
    mov [player_y], eax
    mov eax, [rdi + 28]
    mov [player_z], eax
    mov eax, [rdi + 32]
    mov [yaw], eax
    mov eax, [rdi + 36]
    mov [pitch], eax
    mov rax, [rdi + 40]
    mov [world_time], rax
    mov eax, [rdi + 48]
    mov [spawn_x], eax
    mov eax, [rdi + 52]
    mov [spawn_y], eax
    mov eax, [rdi + 56]
    mov [spawn_z], eax
    movzx eax, byte [rdi + 61]
    and eax, 1
    mov [flying], eax
    movzx eax, byte [rdi + 60]
    cmp eax, INV_HOTBAR
    jb .slot_ok
    xor eax, eax
.slot_ok:
    mov [slot], eax
    xor eax, eax
    mov [vel_x], eax
    mov [vel_y], eax
    mov [vel_z], eax
    xor ecx, ecx                     ; a file without a grid section: empty
    xor edx, edx
    call craft_level_load
    ; sections
    lea rbx, [rdi + 64]
    lea r13, [rdi + r12 - 4]         ; end of the sections
.section:
    lea rax, [rbx + 8]
    cmp rax, r13
    ja .done
    mov esi, [rbx + 4]
    lea rax, [rbx + 8 + rsi]
    cmp rax, r13
    ja .done
    lea rcx, [rbx + 8]
    mov edx, esi
    cmp dword [rbx], TAG_INV
    jne .not_inv
    call inv_level_load
    jmp .next_section
.not_inv:
    cmp dword [rbx], TAG_GRID
    jne .not_grid
    call craft_level_load
    jmp .next_section
.not_grid:
    cmp dword [rbx], TAG_PLAYER
    jne .not_player
    call player_level_load
    jmp .next_section
.not_player:
    cmp dword [rbx], TAG_SAVE
    jne .next_section
    cmp esi, SAVE_BYTES
    jb .next_section
    mov eax, [rbx + 8]
    mov [vel_x], eax
    mov eax, [rbx + 12]
    mov [vel_y], eax
    mov eax, [rbx + 16]
    mov [vel_z], eax
    mov eax, [rbx + 20]
    mov [on_ground], eax
.next_section:
    lea rbx, [rbx + 8 + rsi]
    jmp .section
.done:
    PROC_END

; load level file rcx. eax = 1 restored, 0 damaged (renamed .bad if edx),
; -1 not there; nothing changes unless 1
level_try:
    PROC_BEGIN
    mov rbx, rcx
    mov r14d, edx
    lea rdx, [level_buf]
    mov r8d, LEVEL_MAX
    call file_read_all
    cmp eax, -1
    je .ret
    mov r12d, eax
    cmp eax, 68
    jl .bad
    lea rdi, [level_buf]
    cmp dword [rdi], LEVEL_MAGIC
    jne .bad
    cmp dword [rdi + 4], 1
    jne .bad
    mov rcx, rdi
    lea edx, [r12 - 4]
    call fnv1a
    lea ecx, [r12 - 4]
    cmp [rdi + rcx], eax
    jne .bad
    mov ecx, r12d
    call level_apply
    mov eax, 1
    jmp .ret
.bad:
    test r14d, r14d
    jz .damaged
    mov rcx, rbx
    call quarantine
.damaged:
    xor eax, eax
.ret:
    PROC_END

; read the level of the selected slot. eax = 1 if one was good (globals and
; sections restored), 0 otherwise (nothing changed). A world whose level files
; are all damaged is left alone: saving is switched off.
save_level_read:
    PROC_BEGIN 336
    cmp dword [save_enabled], 0
    je .fail
    lea rcx, [world_dir]
    call level_mask
    and eax, LVL_DAT | LVL_OLD | LVL_BAD | LVL_OLD_BAD
    mov r15d, eax                    ; a complete save existed
%macro TRY_LEVEL 2                       ; name, quarantine
    lea rcx, LV(0)
    lea rdx, [world_dir]
    lea r8, [%1]
    call path_join
    lea rcx, LV(0)
    mov edx, %2
    call level_try
    cmp eax, 1
    je .ret
%endmacro
    TRY_LEVEL s_level, 1
    TRY_LEVEL s_level_tmp, 0
    TRY_LEVEL s_level_old, 1
    test r15d, r15d
    jz .fail
    call save_disable
    lea rcx, [msg_damaged]
    call show_message
.fail:
    xor eax, eax
.ret:
    PROC_END

; ---------------------------------------------------------------- folders
; delete folder rcx (path without a trailing backslash) and everything in it;
; links are removed, not followed. eax = 1 if it is gone
delete_tree:
    PROC_BEGIN 1024                  ; 0 pattern / child path, 336 find data
    mov r12, rcx
    lea rcx, LV(0)
    mov rdx, r12
    lea r8, [s_all]
    call path_join
    lea rcx, LV(0)
    lea rdx, LV(336)
    call FindFirstFileA
    cmp rax, -1
    je .remove
    mov rbx, rax
.entry:
    lea rsi, LV(336 + 44)            ; cFileName
    cmp byte [rsi], '.'
    jne .use
    cmp byte [rsi + 1], 0
    je .next
    cmp byte [rsi + 1], '.'
    jne .use
    cmp byte [rsi + 2], 0
    je .next
.use:
    lea rcx, LV(0)
    mov rdx, r12
    lea r8, [s_slash]
    call path_join
    mov rcx, rax
    mov rdx, rsi
    call str_copy
    lea rcx, LV(0)
    test dword LV(336), ATTR_DIR
    jz .file
    test dword LV(336), ATTR_REPARSE
    jz .folder
    test dword LV(336 + 36), TAG_SURROGATE
    jz .folder
    call RemoveDirectoryA
    jmp .next
.folder:
    call delete_tree
    jmp .next
.file:
    call DeleteFileA
.next:
    mov rcx, rbx
    lea rdx, LV(336)
    call FindNextFileA
    test eax, eax
    jnz .entry
    mov rcx, rbx
    call FindClose
.remove:
    mov r13d, BUSY_TRIES
.again:
    mov rcx, r12
    call RemoveDirectoryA
    test eax, eax
    jnz .check
    call file_busy
    test eax, eax
    jz .check
    dec r13d
    jnz .again
.check:
    mov rcx, r12
    call GetFileAttributesA
    cmp eax, -1
    sete al
    movzx eax, al
    PROC_END

; rax = bytes of all files in folder rcx (no trailing backslash)
tree_size:
    PROC_BEGIN 1024
    mov r12, rcx
    xor r13d, r13d                   ; sum
    lea rcx, LV(0)
    mov rdx, r12
    lea r8, [s_all]
    call path_join
    lea rcx, LV(0)
    lea rdx, LV(336)
    call FindFirstFileA
    cmp rax, -1
    je .done
    mov rbx, rax
.entry:
    test dword LV(336), ATTR_DIR
    jnz .folder
    mov eax, LV(336 + 28)
    shl rax, 32
    mov edx, LV(336 + 32)
    or rax, rdx
    add r13, rax
    jmp .next
.folder:
    lea rsi, LV(336 + 44)
    cmp byte [rsi], '.'              ; ".", "..": nothing of ours starts so
    je .next
    test dword LV(336), ATTR_REPARSE
    jz .inside
    test dword LV(336 + 36), TAG_SURROGATE
    jnz .next
.inside:
    lea rcx, LV(0)
    mov rdx, r12
    lea r8, [s_slash]
    call path_join
    mov rcx, rax
    mov rdx, rsi
    call str_copy
    lea rcx, LV(0)
    call tree_size
    add r13, rax
.next:
    mov rcx, rbx
    lea rdx, LV(336)
    call FindNextFileA
    test eax, eax
    jnz .entry
    mov rcx, rbx
    call FindClose
.done:
    mov rax, r13
    PROC_END

; rax = size on disk of world slot ecx
save_world_size:
    PROC_BEGIN 336
    lea rdx, LV(0)
    call slot_dir_bare
    lea rcx, LV(0)
    call tree_size
    PROC_END

; write rdx bytes as "12.3 MB" at rcx; rax = the terminator
save_format_size:
    PROC_BEGIN
    mov rbx, rcx
    mov rax, rdx
    mov ecx, 10
    mul rcx
    shrd rax, rdx, 20                ; tenths of a megabyte
    xor edx, edx
    mov ecx, 10
    div rcx
    mov rsi, rdx
    mov rcx, rbx
    mov edx, eax
    call str_int
    mov byte [rax], '.'
    add esi, '0'
    mov [rax + 1], sil
    mov dword [rax + 2], ' MB'
    add rax, 5
    PROC_END

; delete world slot ecx. The folder is renamed first, so a cut leaves either
; the whole world or none (leftovers go at the next start). eax = 1 if gone
save_delete_world:
    PROC_BEGIN 1008                  ; 0 folder, 336 new name, 672 level file
    mov ebx, ecx
    cmp qword [lock_handle], 0
    je .not_ours
    cmp ebx, [lock_slot]
    jne .not_ours
    call save_disable
.not_ours:
    mov ecx, ebx
    call save_slot_locked
    test eax, eax
    jnz .no
    mov ecx, ebx
    lea rdx, LV(0)
    call slot_dir_bare
    lea rcx, LV(0)
    call GetFileAttributesA
    cmp eax, -1
    je .yes
    lea rcx, LV(336)
    lea rdx, LV(0)
    lea r8, [s_deleted]
    call path_join
    call GetTickCount
    mov edx, eax
    lea rcx, LV(336)
    call path_number
    lea rcx, LV(0)
    lea rdx, LV(336)
    call move_retry
    test eax, eax
    jz .in_place
    lea rcx, LV(336)
    call delete_tree
.yes:
    mov eax, 1
    jmp .ret
.in_place:
    ; something inside is held open: take the level files away first
    mov ecx, ebx
    lea rdx, LV(336)
    call slot_dir
    xor esi, esi
.level:
    lea rcx, LV(672)
    lea rdx, LV(336)
    lea rax, [level_names]
    mov r8, [rax + rsi * 8]
    call path_join
    lea rcx, LV(672)
    call DeleteFileA
    inc esi
    cmp esi, LVL_NAMES
    jb .level
    lea rcx, LV(0)
    call delete_tree
    jmp .ret
.no:
    xor eax, eax
.ret:
    PROC_END

; ---------------------------------------------------------------- saving
; save every dirty chunk and the level. eax = 1 if everything was written
save_all:
    PROC_BEGIN
    cmp dword [save_enabled], 0
    je .chunks
    call save_mark_entities
    cmp dword [level_on_disk], 0
    jne .chunks
    call save_level_write            ; chunks only go into a world with one,
    cmp dword [level_on_disk], 0     ; and stay marked until it has it
    jne .chunks
    xor eax, eax
    jmp .ret
.chunks:
    call chunks_save_all
    mov ebx, eax
    call save_level_write
    and eax, ebx
.ret:
    PROC_END

; ---------------------------------------------------------------- autosave
auto_reset:
    push rdi
    xor eax, eax
    mov [auto_ticks], eax
    mov [ckpt_active], eax
    lea rdi, [auto_stamp]
    mov ecx, NSLOTS
    rep stosd
    lea rdi, [ent_prev]
    mov ecx, NSLOTS
    rep stosb
    lea rdi, [ent_file]
    mov ecx, NSLOTS
    rep stosb
    pop rdi
    ret

; The chunk streamer saves only chunks marked changed, and entities move
; without marking: mark every chunk that holds an entity, and every chunk that
; held one at the last call (or in the file it was just loaded from) and no
; longer does.
save_mark_entities:
    PROC_BEGIN
    cmp dword [save_enabled], 0
    je .done
    lea rdi, [ent_now]
    mov ecx, NSLOTS
    xor eax, eax
    rep stosb
    lea rbx, [entities]
    xor esi, esi
.entity:
    mov eax, [rbx + E_FLAGS]
    test eax, EF_ACTIVE
    jz .next
    test eax, EF_DEAD | EF_NOSAVE
    jnz .next
    mov rcx, rbx
    call entity_chunk_of
    mov r12d, eax
    mov r13d, edx
    mov ecx, eax
    call slot_ptr
    cmp [rax + CS_CX], r12d
    jne .next
    cmp [rax + CS_CZ], r13d
    jne .next
    cmp dword [rax + CS_STATE], CSS_READY
    jne .next
    or dword [rax + CS_FLAGS], CSF_DIRTY
    lea rcx, [chunk_slots]
    sub rax, rcx
    shr rax, 5                       ; / CSLOT_SIZE
    lea rcx, [ent_now]
    mov byte [rcx + rax], 1
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .entity
    lea rbx, [chunk_slots]
    lea r12, [ent_now]
    lea r13, [ent_prev]
    lea r14, [ent_file]
    xor esi, esi
.slot:
    mov al, [r13 + rsi]
    mov cl, [r12 + rsi]
    mov [r13 + rsi], cl
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .following
    cmp byte [r14 + rsi], 0
    je .known
    mov byte [r14 + rsi], 0
    cmp dword [entity_count], ENT_MAX
    jge .known                       ; some may not have fitted: keep them
    mov al, 1
.known:
    test al, al
    jz .following
    test cl, cl
    jnz .following
    or dword [rbx + CS_FLAGS], CSF_DIRTY
.following:
    add rbx, CSLOT_SIZE
    inc esi
    cmp esi, NSLOTS
    jb .slot
.done:
    PROC_END

; save the chunk of slot index ecx alone: the other changed marks are hidden
; from chunks_save_all, which packs and writes it. eax = 1 on success
save_one:
    PROC_BEGIN
    mov r12d, ecx
    lea rbx, [chunk_slots]
    lea rdi, [hidden]
    xor esi, esi
.hide:
    mov byte [rdi + rsi], 0
    cmp esi, r12d
    je .hide_next
    test dword [rbx + CS_FLAGS], CSF_DIRTY
    jz .hide_next
    and dword [rbx + CS_FLAGS], ~CSF_DIRTY
    mov byte [rdi + rsi], 1
.hide_next:
    add rbx, CSLOT_SIZE
    inc esi
    cmp esi, NSLOTS
    jb .hide
    call chunks_save_all
    mov r13d, eax
    lea rbx, [chunk_slots]
    xor esi, esi
.show:
    cmp byte [rdi + rsi], 0
    je .show_next
    or dword [rbx + CS_FLAGS], CSF_DIRTY
.show_next:
    add rbx, CSLOT_SIZE
    inc esi
    cmp esi, NSLOTS
    jb .show
    mov eax, r13d
    PROC_END

; autosave slot index ecx and remember when
auto_save:
    PROC_BEGIN
    mov ebx, ecx
    mov esi, ecx
    shl esi, 5                       ; * CSLOT_SIZE
    lea rax, [chunk_slots]
    add rsi, rax
    lea rcx, [auto_cx]
    mov eax, [rsi + CS_CX]
    mov [rcx + rbx * 4], eax
    lea rcx, [auto_cz]
    mov eax, [rsi + CS_CZ]
    mov [rcx + rbx * 4], eax
    lea rcx, [auto_stamp]
    mov eax, [tick_count]
    mov [rcx + rbx * 4], eax
    mov ecx, ebx
    call save_one
    test eax, eax
    jnz .done
    lea rcx, [msg_failed]
    call show_message
.done:
    PROC_END

; eax = ticks since slot index ecx (record rdx) was autosaved, -1 (the
; largest) if that chunk never was. leaf: rax r8
auto_age:
    lea r8, [auto_stamp]
    cmp dword [r8 + rcx * 4], 0
    je .never
    lea r8, [auto_cx]
    mov eax, [rdx + CS_CX]
    cmp [r8 + rcx * 4], eax
    jne .never
    lea r8, [auto_cz]
    mov eax, [rdx + CS_CZ]
    cmp [r8 + rcx * 4], eax
    jne .never
    lea r8, [auto_stamp]
    mov eax, [tick_count]
    sub eax, [r8 + rcx * 4]
    ret
.never:
    mov eax, -1
    ret

; every game tick while a world with files is played
save_autotick:
    PROC_BEGIN
    cmp dword [save_enabled], 0
    je .done
    inc dword [auto_ticks]
    cmp dword [level_on_disk], 0
    jne .ready
    cmp dword [auto_ticks], AUTO_LEVEL_TICKS
    jb .mark                         ; no chunk is written before level.dat
    mov dword [auto_ticks], 0
    call save_level_write
    jmp .mark
.ready:
    cmp dword [auto_ticks], AUTO_LEVEL_TICKS
    jb .running
    mov dword [auto_ticks], 0
    mov dword [ckpt_active], 1
    mov eax, [tick_count]
    mov [ckpt_start], eax
.running:
    cmp dword [ckpt_active], 0
    je .background
    ; checkpoint: the changed chunks around the player, then level.dat, so
    ; that a chest and the inventory are saved together
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    sar r12d, CHUNK_BITS
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si r13d, xmm0
    add r13d, [world_origin_z]
    sar r13d, CHUNK_BITS
    mov r14d, AUTO_NEAR_STEP
    lea rbx, [chunk_slots]
    xor esi, esi
.near:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .near_next
    test dword [rbx + CS_FLAGS], CSF_DIRTY
    jz .near_next
    mov eax, [rbx + CS_CX]
    sub eax, r12d
    inc eax
    cmp eax, 2
    ja .near_next
    mov eax, [rbx + CS_CZ]
    sub eax, r13d
    inc eax
    cmp eax, 2
    ja .near_next
    mov ecx, esi
    mov rdx, rbx
    call auto_age
    mov ecx, [tick_count]
    sub ecx, [ckpt_start]
    cmp eax, ecx
    jbe .near_next                   ; written during this checkpoint
    test r14d, r14d
    jz .mark                         ; the rest on the next tick
    dec r14d
    mov ecx, esi
    call auto_save
.near_next:
    add rbx, CSLOT_SIZE
    inc esi
    cmp esi, NSLOTS
    jb .near
    mov dword [ckpt_active], 0
    call save_level_write
    test eax, eax
    jnz .mark
    lea rcx, [msg_failed]
    call show_message
    jmp .mark
.background:
    test dword [auto_ticks], 1
    jnz .mark
    lea rbx, [chunk_slots]
    xor esi, esi
    mov edi, -1                      ; slot waiting longest
    mov r12d, AUTO_BG_TICKS - 1      ; its age
.far:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .far_next
    test dword [rbx + CS_FLAGS], CSF_DIRTY
    jz .far_next
    mov ecx, esi
    mov rdx, rbx
    call auto_age
    cmp eax, r12d
    jbe .far_next
    mov r12d, eax
    mov edi, esi
.far_next:
    add rbx, CSLOT_SIZE
    inc esi
    cmp esi, NSLOTS
    jb .far
    cmp edi, -1
    je .mark
    mov ecx, edi
    call auto_save
.mark:
    call save_mark_entities
.done:
    PROC_END

section .rdata
hexdig: db "0123456789abcdef"
