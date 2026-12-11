; Blockcraft ASM - block entities: chest (27 / 54), furnace (smelting), sign text.
; Owner: P15 TILEENTS.
;
; One 256-byte record per chest / furnace / sign of the LOADED world, in a list
; per chunk. Records are made by BR_ADDED (or on first use), spilled and freed
; by BR_REMOVED, saved in the chunk file and freed with their chunk.
;
; INTERFACE (Win64; x, y, z = absolute block in ecx, edx, r8d)
; Pointers are only good until the next tick or world change: ask again on every
; draw / click, and call tileents_changed after changing a stack, or the change
; is not saved.
;   tileents_chest(x,y,z) -> rax = 27 stacks, rdx = 27 more (large chest) or 0.
;       Both halves give the same order (smaller x / z first). rax = 0: no chest.
;   tileents_chest_partner(x,y,z) -> eax face of the other half (2 -z, 3 +z,
;       4 -x, 5 +x), 0 single. Reads only (safe on render threads).
;   tileents_furnace(x,y,z) -> rax = furnace data or 0:
;       +0 input stack, +8 fuel stack, +16 output stack (take it with
;       inv_take_output), +24 dw burn ticks left, +26 dw burn ticks of the fuel
;       in use, +28 dw cook ticks (0 .. smelt_time - 1)
;   tileents_furnace_gauges(rcx data, edx arrow_px, r8d flame_px)
;       -> eax filled arrow pixels, edx flame pixels
;   tileents_sign_text(x,y,z) -> rax = 4 rows of 16 bytes (15 chars + NUL) or 0.
;       Reads only (safe on render threads).
;   tileents_sign_set(x,y,z, r9 rows[4][16]) -> eax 1 stored
;   tileents_sign_edit(x,y,z)   call after the player places a sign (P10)
;   tileents_changed(x,y,z)     contents changed: the chunk needs saving
; Recipes, fuels and the time per item are P09's: smelt_result,
; smelt_fuel_ticks, smelt_time (items/recipes.asm).
;
; HOOKS FOR OTHER PACKAGES (qwords, set them in an INIT hook)
;   tileents_chest_open_fn, tileents_furnace_open_fn, tileents_sign_open_fn
;       (ecx x, edx y, r8d z): open the screen (P23)
;   tileents_spawn_fn = itement_spawn (tests swap in a recorder)
%include "common.inc"

global tileents_chunk_save, tileents_chunk_load, tileents_chunk_unload
global tileents_clear, tileents_count
global tileents_chest, tileents_chest_partner
global tileents_furnace, tileents_furnace_gauges
global tileents_sign_text, tileents_sign_set, tileents_sign_edit
global tileents_changed, tileents_spawn_fn
global tileents_chest_open_fn, tileents_furnace_open_fn, tileents_sign_open_fn

%define TE_MAX        8192
%define TE_SIZE       256
%define TE_SHIFT      8
%define TE_PER_CHUNK  128                ; placing is refused beyond this
%define TE_TYPE       0                  ; db TT_*, 0 free
%define TE_Y          1                  ; db
%define TE_NEXT       4                  ; dd next record + 1 (chunk / free list)
%define TE_X          8                  ; dd absolute
%define TE_Z          12                 ; dd absolute
%define TE_DATA       16                 ; chest stacks, furnace data, sign rows

%define TT_CHEST      1
%define TT_FURNACE    2
%define TT_SIGN       3

%define CHEST_SLOTS   27
%define FN_IN         0
%define FN_FUEL       8
%define FN_OUT        16
%define FN_BURN       24
%define FN_BURN_MAX   26
%define FN_COOK       28
%define FURNACE_SLOTS 3

%define SIGN_ROWS     4
%define SIGN_ROW      16                 ; 15 characters and a NUL

; chunk file section: magic, then per block entity
;   db type, (x & 15) | (z & 15) << 4, y, n
;   chest / furnace: n x [db slot, dw id, db count, dw damage]
;   furnace then: dw burn, dw burn of the fuel, dw cook
;   sign: n x [db length, characters]
%define TE_MAGIC      0x31304554         ; "TE01"
%define TE_REC_MAX    176                ; largest saved record

INIT tileents_init
TICK tileents_tick

section .data
align 8
tileents_spawn_fn:          dq itement_spawn
tileents_chest_open_fn:     dq 0
tileents_furnace_open_fn:   dq 0
tileents_sign_open_fn:      dq 0

section .rdata
align 4
te_f_in:        dd 0.1                   ; drops start this far inside the cell
te_f_span:      dd 0.8
te_f_half:      dd 0.5
te_f_scatter:   dd 0.1
; horizontal neighbours: dx, dz, face
te_sides:       db -1, 0, 4,   1, 0, 5,   0, -1, 2,   0, 1, 3

align 8
; block id, registry field, procedure
%macro TE_CB 3
    dd %1, %2
    dq %3
%endmacro
te_callbacks:
    TE_CB B_CHEST,       BR_ADDED,    te_added_chest
    TE_CB B_CHEST,       BR_REMOVED,  te_removed
    TE_CB B_CHEST,       BR_USE,      te_use_chest
    TE_CB B_CHEST,       BR_CANPLACE, te_canplace_chest
    TE_CB B_FURNACE,     BR_ADDED,    te_added_furnace
    TE_CB B_FURNACE,     BR_REMOVED,  te_removed
    TE_CB B_FURNACE,     BR_USE,      te_use_furnace
    TE_CB B_FURNACE,     BR_CANPLACE, te_canplace
    TE_CB B_FURNACE_LIT, BR_ADDED,    te_added_furnace
    TE_CB B_FURNACE_LIT, BR_REMOVED,  te_removed
    TE_CB B_FURNACE_LIT, BR_USE,      te_use_furnace
    TE_CB B_FURNACE_LIT, BR_CANPLACE, te_canplace
    TE_CB B_SIGN,        BR_ADDED,    te_added_sign
    TE_CB B_SIGN,        BR_REMOVED,  te_removed
    TE_CB B_SIGN,        BR_NEIGHBOR, te_sign_neighbor
    TE_CB B_SIGN,        BR_CANPLACE, te_canplace_sign
te_callbacks_end:

section .bss
alignb 16
te_pool:        resb TE_MAX * TE_SIZE
te_head:        resd WCHUNKS * WCHUNKS   ; first record + 1 of each chunk slot
te_free:        resd 1                   ; first free record + 1
te_high:        resd 1                   ; records ever used
tileents_count: resd 1                   ; records in use
te_swapping:    resd 1                   ; furnace is changing lit / unlit

section .text

tileents_init:
    PROC_BEGIN
    lea rbx, [te_callbacks]
.next:
    mov ecx, [rbx]
    mov edx, [rbx + 4]
    mov r8, [rbx + 8]
    call blk_set_cb
    add rbx, 16
    lea rax, [te_callbacks_end]
    cmp rbx, rax
    jb .next
    PROC_END

; ================================================================ the table
; rax = list head of the chunk of column (ecx = x, r8d = z). leaf: rax r9
te_head_ptr:
    mov eax, r8d
    sar eax, CHUNK_BITS
    and eax, WCMASK
    shl eax, 5
    mov r9d, ecx
    sar r9d, CHUNK_BITS
    and r9d, WCMASK
    or eax, r9d
    lea r9, [te_head]
    lea rax, [r9 + rax * 4]
    ret

; rax = record at (ecx, edx, r8d) or 0. Reads only. leaf: rax r9 r10
te_find:
    call te_head_ptr
    mov eax, [rax]
    lea r10, [te_pool]
.next:
    test eax, eax
    jz .done
    dec eax
    shl rax, TE_SHIFT
    add rax, r10
    cmp [rax + TE_X], ecx
    jne .other
    cmp [rax + TE_Z], r8d
    jne .other
    cmp [rax + TE_Y], dl
    je .done
.other:
    mov eax, [rax + TE_NEXT]
    jmp .next
.done:
    ret

; rax = a new zeroed record of type r9d at (ecx, edx, r8d), 0 if full
te_create:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    mov ebx, [te_free]
    test ebx, ebx
    jz .fresh
    lea eax, [rbx - 1]
    shl rax, TE_SHIFT
    lea rsi, [te_pool]
    add rsi, rax
    mov eax, [rsi + TE_NEXT]
    mov [te_free], eax
    jmp .got
.fresh:
    mov ebx, [te_high]
    cmp ebx, TE_MAX
    jae .full
    mov eax, ebx
    shl rax, TE_SHIFT
    lea rsi, [te_pool]
    add rsi, rax
    inc ebx                          ; index + 1
    mov [te_high], ebx
.got:
    mov rdi, rsi
    mov ecx, TE_SIZE / 8
    xor eax, eax
    rep stosq
    mov [rsi + TE_TYPE], r15b
    mov [rsi + TE_Y], r13b
    mov [rsi + TE_X], r12d
    mov [rsi + TE_Z], r14d
    mov ecx, r12d
    mov r8d, r14d
    call te_head_ptr
    mov ecx, [rax]
    mov [rsi + TE_NEXT], ecx
    mov [rax], ebx
    inc dword [tileents_count]
    mov rax, rsi
    jmp .done
.full:
    xor eax, eax
.done:
    PROC_END

; unlink and free record rcx (its contents are gone)
te_release:
    PROC_BEGIN
    mov rsi, rcx
    lea rdi, [te_pool]
    mov rbx, rsi
    sub rbx, rdi
    shr rbx, TE_SHIFT
    inc ebx                          ; index + 1
    mov ecx, [rsi + TE_X]
    mov r8d, [rsi + TE_Z]
    call te_head_ptr                 ; rax = the link to look at
.walk:
    mov edx, [rax]
    test edx, edx
    jz .unlinked
    cmp edx, ebx
    je .unlink
    dec edx
    shl rdx, TE_SHIFT
    lea rax, [rdi + rdx + TE_NEXT]
    jmp .walk
.unlink:
    mov edx, [rsi + TE_NEXT]
    mov [rax], edx
.unlinked:
    mov byte [rsi + TE_TYPE], 0
    mov eax, [te_free]
    mov [rsi + TE_NEXT], eax
    mov [te_free], ebx
    dec dword [tileents_count]
    PROC_END

; eax = TT_* a block id eax needs, 0 none. leaf
te_type_of:
    cmp eax, B_CHEST
    je .chest
    cmp eax, B_FURNACE
    je .furnace
    cmp eax, B_FURNACE_LIT
    je .furnace
    cmp eax, B_SIGN
    je .sign
    xor eax, eax
    ret
.chest:
    mov eax, TT_CHEST
    ret
.furnace:
    mov eax, TT_FURNACE
    ret
.sign:
    mov eax, TT_SIGN
    ret

; rax = record of the block at (ecx, edx, r8d) if it is a loaded block of type
; r9d (made now if it has none), else 0
te_get:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    call get_block
    call te_type_of
    cmp eax, r15d
    jne .none
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call te_find
    test rax, rax
    jz .make
    cmp [rax + TE_TYPE], r15b
    je .done
    mov rcx, rax                     ; left over from another block
    call te_release
.make:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, r15d
    call te_create
    jmp .done
.none:
    xor eax, eax
.done:
    PROC_END

; forget everything (world switch)
tileents_clear:
    push rdi
    lea rdi, [te_head]
    mov ecx, WCHUNKS * WCHUNKS
    xor eax, eax
    rep stosd
    mov [te_free], eax
    mov [te_high], eax
    mov [tileents_count], eax
    mov [te_swapping], eax
    pop rdi
    ret

tileents_changed:
    jmp world_mark_dirty             ; takes ecx = x, r8d = z

; ================================================================ chests
; eax = chest blocks beside (ecx, edx, r8d), edx = face of the first (0 none)
te_chest_sides:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    xor ebx, ebx
    xor esi, esi                     ; count
    xor edi, edi                     ; first face
.side:
    lea eax, [rbx + rbx * 2]
    lea rcx, [te_sides]
    add rcx, rax
    movsx r8d, byte [rcx + 1]
    add r8d, r14d
    movsx ecx, byte [rcx]
    add ecx, r12d
    mov edx, r13d
    call get_block
    cmp eax, B_CHEST
    jne .next
    inc esi
    test edi, edi
    jnz .next
    lea eax, [rbx + rbx * 2]
    lea rcx, [te_sides]
    movzx edi, byte [rcx + rax + 2]
.next:
    inc ebx
    cmp ebx, 4
    jb .side
    mov eax, esi
    mov edx, edi
    PROC_END

tileents_chest_partner:
    sub rsp, 40
    call te_chest_sides
    mov eax, edx
    add rsp, 40
    ret

; move (ecx = x, r8d = z) one block towards face eax. leaf
te_step:
    cmp eax, 4
    jne .not_west
    dec ecx
.not_west:
    cmp eax, 5
    jne .not_east
    inc ecx
.not_east:
    cmp eax, 2
    jne .not_north
    dec r8d
.not_north:
    cmp eax, 3
    jne .done
    inc r8d
.done:
    ret

tileents_chest:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r9d, TT_CHEST
    call te_get
    test rax, rax
    jz .none
    lea rbx, [rax + TE_DATA]
    xor esi, esi                     ; second half
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call tileents_chest_partner
    test eax, eax
    jz .done
    mov r15d, eax
    mov ecx, r12d
    mov r8d, r14d
    call te_step
    mov edx, r13d
    mov r9d, TT_CHEST
    call te_get
    test rax, rax
    jz .done
    lea rsi, [rax + TE_DATA]
    cmp r15d, 4                      ; the other half is west: it comes first
    je .swap
    cmp r15d, 2                      ; or north
    jne .done
.swap:
    xchg rbx, rsi
.done:
    mov rax, rbx
    mov rdx, rsi
    jmp .ret
.none:
    xor eax, eax
    xor edx, edx
.ret:
    PROC_END

; eax = 1 if a full opaque block lies on top of (ecx, edx, r8d). leaf: rax rdx r9-r11
te_covered:
    inc edx
    call get_block
    lea r9, [blk_flags]
    test dword [r9 + rax * 4], BF_OPAQUE
    setnz al
    movzx eax, al
    dec edx
    ret

; BR_USE: a block on either half keeps the lid shut
te_use_chest:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    call te_covered
    test eax, eax
    jnz .handled
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call tileents_chest_partner
    test eax, eax
    jz .open
    mov ecx, r12d
    mov r8d, r14d
    call te_step
    mov edx, r13d
    call te_covered
    test eax, eax
    jnz .handled
.open:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call tileents_chest              ; make the records
    mov rax, [tileents_chest_open_fn]
    test rax, rax
    jz .handled
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call rax
.handled:
    mov eax, 1
    PROC_END

; eax = 1 if the chunk of column (ecx = x, r8d = z) can take one more record
; leaf: rax r9 r10
te_room:
    xor eax, eax
    cmp dword [tileents_count], TE_MAX
    jae .done
    call te_head_ptr
    mov eax, [rax]
    xor r9d, r9d
    lea r10, [te_pool]
.next:
    test eax, eax
    jz .counted
    dec eax
    shl rax, TE_SHIFT
    inc r9d
    mov eax, [r10 + rax + TE_NEXT]
    jmp .next
.counted:
    xor eax, eax
    cmp r9d, TE_PER_CHUNK
    setb al
.done:
    ret

; BR_CANPLACE of a furnace
te_canplace:
    jmp te_room

; no triple chests: at most one chest beside it, and that one must be single
te_canplace_chest:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    call te_room
    test eax, eax
    jz .done
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call te_chest_sides
    cmp eax, 1
    jb .yes
    ja .no
    mov eax, edx
    mov ecx, r12d
    mov r8d, r14d
    call te_step
    mov edx, r13d
    call te_chest_sides
    test eax, eax
    jnz .no
.yes:
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; ================================================================ signs
; BR_CANPLACE: only on top (face 1) of a solid block, no wall signs
te_canplace_sign:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    cmp r9d, 1
    jne .no
    call te_room
    test eax, eax
    jz .done
    mov ecx, r12d
    lea edx, [r13 - 1]
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_SOLID
    jz .no
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; BR_NEIGHBOR: a sign whose support is gone falls off as an item
te_sign_neighbor:
    PROC_BEGIN 16
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    lea edx, [r13 - 1]
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_SOLID
    jnz .done
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    cmp eax, B_SIGN
    jne .done
    mov qword LV(0), 0               ; the dropped stack
    mov word LV(ST_ID), I_SIGN
    mov byte LV(ST_COUNT), 1
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    lea r9, LV(0)
    call te_drop
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    xor r9d, r9d
    call set_block
.done:
    PROC_END

tileents_sign_text:
    call te_find
    test rax, rax
    jz .done
    cmp byte [rax + TE_TYPE], TT_SIGN
    jne .none
    add rax, TE_DATA
.done:
    ret
.none:
    xor eax, eax
    ret

; copy at most r8d bytes of the string at rdx into the zeroed sign row rcx,
; stopping at a NUL; at most 15, other than printable ASCII becomes '?'
; leaf: rax rcx rdx r8 r9
te_copy_row:
    cmp r8d, SIGN_ROW - 1
    jle .start
    mov r8d, SIGN_ROW - 1
.start:
    xor r9d, r9d
.next:
    cmp r9d, r8d
    jge .done
    movzx eax, byte [rdx + r9]
    test eax, eax
    jz .done
    cmp eax, 32
    jb .bad
    cmp eax, 126
    jbe .store
.bad:
    mov al, '?'
.store:
    mov [rcx + r9], al
    inc r9d
    jmp .next
.done:
    ret

tileents_sign_set:
    PROC_BEGIN
    mov r12d, ecx
    mov r14d, r8d
    mov rsi, r9
    mov r9d, TT_SIGN
    call te_get
    test rax, rax
    jz .done
    lea rdi, [rax + TE_DATA]
    xor eax, eax
    mov [rdi], rax
    mov [rdi + 8], rax
    mov [rdi + 16], rax
    mov [rdi + 24], rax
    mov [rdi + 32], rax
    mov [rdi + 40], rax
    mov [rdi + 48], rax
    mov [rdi + 56], rax
    xor ebx, ebx
.row:
    mov rcx, rdi
    mov rdx, rsi
    mov r8d, SIGN_ROW - 1
    call te_copy_row
    add rdi, SIGN_ROW
    add rsi, SIGN_ROW
    inc ebx
    cmp ebx, SIGN_ROWS
    jb .row
    mov ecx, r12d
    mov r8d, r14d
    call tileents_changed
    mov eax, 1
.done:
    PROC_END

; the player has just placed a sign: open its editor
tileents_sign_edit:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r9d, TT_SIGN
    call te_get
    test rax, rax
    jz .done
    mov rax, [tileents_sign_open_fn]
    test rax, rax
    jz .done
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call rax
.done:
    PROC_END

; ================================================================ placing, removing
te_added_chest:
    mov r9d, TT_CHEST
    jmp te_added
te_added_furnace:
    mov r9d, TT_FURNACE
    jmp te_added
te_added_sign:
    mov r9d, TT_SIGN
te_added:
    PROC_BEGIN
    cmp dword [te_swapping], 0
    jne .done
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    call te_find
    test rax, rax
    jz .make
    mov rcx, rax
    call te_release
.make:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, r15d
    call te_create
.done:
    PROC_END

; BR_REMOVED: the contents spill out
te_removed:
    PROC_BEGIN
    cmp dword [te_swapping], 0
    jne .done
    call te_find
    test rax, rax
    jz .done
    mov rbx, rax
    lea rsi, [rbx + TE_DATA]
    xor edi, edi                     ; stacks to spill
    cmp byte [rbx + TE_TYPE], TT_CHEST
    jne .not_chest
    mov edi, CHEST_SLOTS
.not_chest:
    cmp byte [rbx + TE_TYPE], TT_FURNACE
    jne .stack
    mov edi, FURNACE_SLOTS
.stack:
    test edi, edi
    jz .gone
    cmp word [rsi + ST_ID], 0
    je .next
    mov ecx, [rbx + TE_X]
    movzx edx, byte [rbx + TE_Y]
    mov r8d, [rbx + TE_Z]
    mov r9, rsi
    call te_drop
.next:
    add rsi, STACK_SIZE
    dec edi
    jmp .stack
.gone:
    mov rcx, rbx
    call te_release
.done:
    PROC_END

; an item entity holding stack r9, somewhere inside block (ecx, edx, r8d)
te_drop:
    PROC_BEGIN
    mov rbx, r9
    mov esi, edx                     ; y
    mov edi, r8d                     ; z
    sub ecx, [world_origin_x]
    sub edi, [world_origin_z]
    cvtsi2ss xmm0, ecx
    movss [itement_pos], xmm0
    cvtsi2ss xmm0, esi
    movss [itement_pos + 4], xmm0
    cvtsi2ss xmm0, edi
    movss [itement_pos + 8], xmm0
    xor esi, esi
.axis:
    call rng_float
    mulss xmm0, [te_f_span]
    addss xmm0, [te_f_in]
    lea rax, [itement_pos]
    addss xmm0, [rax + rsi * 4]
    movss [rax + rsi * 4], xmm0
    inc esi
    cmp esi, 3
    jb .axis
    movzx ecx, word [rbx + ST_ID]
    movzx edx, byte [rbx + ST_COUNT]
    movzx r8d, word [rbx + ST_DMG]
    call qword [tileents_spawn_fn]
    test rax, rax
    jz .done                         ; no room for another entity
    mov rbx, rax
    call rng_float
    subss xmm0, [te_f_half]
    mulss xmm0, [te_f_scatter]
    movss [rbx + E_VX], xmm0
    call rng_float
    subss xmm0, [te_f_half]
    mulss xmm0, [te_f_scatter]
    movss [rbx + E_VZ], xmm0
    mov dword [rbx + E_VY], __float32__(0.2)
.done:
    PROC_END

; ================================================================ furnaces
tileents_furnace:
    sub rsp, 40
    mov r9d, TT_FURNACE
    call te_get
    add rsp, 40
    test rax, rax
    jz .done
    add rax, TE_DATA
.done:
    ret

te_use_furnace:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    call tileents_furnace
    mov rax, [tileents_furnace_open_fn]
    test rax, rax
    jz .done
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call rax
.done:
    mov eax, 1
    PROC_END

tileents_furnace_gauges:
    mov r9d, edx                     ; arrow width
    movzx eax, word [rcx + FN_COOK]
    imul eax, r9d
    xor edx, edx
    div dword [smelt_time]
    mov r10d, eax
    movzx r9d, word [rcx + FN_BURN_MAX]
    movzx eax, word [rcx + FN_BURN]
    xor edx, edx
    test r9d, r9d
    jz .flame
    imul eax, r8d
    div r9d
    mov edx, eax
.flame:
    mov eax, r10d
    ret

; eax = what furnace data rcx would make now, 0 if nothing (no recipe, or the
; output slot cannot take it)
te_result:
    PROC_BEGIN
    mov rbx, rcx
    xor eax, eax
    cmp byte [rbx + FN_IN + ST_COUNT], 0
    je .done
    movzx ecx, word [rbx + FN_IN + ST_ID]
    call smelt_result
    test eax, eax
    jz .done
    cmp word [rbx + FN_OUT + ST_ID], 0
    je .done
    cmp [rbx + FN_OUT + ST_ID], ax
    jne .no
    mov esi, eax
    mov ecx, eax
    call item_max_stack
    cmp [rbx + FN_OUT + ST_COUNT], al
    jae .no
    mov eax, esi
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; one game tick of furnace record rcx
te_furnace_tick:
    PROC_BEGIN
    mov rbx, rcx
    lea rsi, [rbx + TE_DATA]
    mov r12d, [rbx + TE_X]
    movzx r13d, byte [rbx + TE_Y]
    mov r14d, [rbx + TE_Z]
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    call te_type_of
    cmp eax, TT_FURNACE
    jne .done
    movzx edi, word [rsi + FN_COOK]  ; cook before
    xor r15d, r15d                   ; was burning
    cmp word [rsi + FN_BURN], 0
    je .cold
    mov r15d, 1
    dec word [rsi + FN_BURN]
.cold:
    mov rcx, rsi
    call te_result
    mov ebp, eax
    test ebp, ebp
    jz .no_cook
    cmp word [rsi + FN_BURN], 0
    jne .cook
    ; light the next piece of fuel
    cmp byte [rsi + FN_FUEL + ST_COUNT], 0
    je .no_cook
    movzx ecx, word [rsi + FN_FUEL + ST_ID]
    call smelt_fuel_ticks
    test eax, eax
    jz .no_cook
    mov [rsi + FN_BURN], ax
    mov [rsi + FN_BURN_MAX], ax
    lea rcx, [rsi + FN_FUEL]
    mov edx, 1
    call inv_take
.cook:
    inc word [rsi + FN_COOK]
    movzx eax, word [rsi + FN_COOK]
    cmp eax, [smelt_time]
    jb .cooked
    mov word [rsi + FN_COOK], 0
    lea rcx, [rsi + FN_IN]
    mov edx, 1
    call inv_take
    cmp word [rsi + FN_OUT + ST_ID], 0
    jne .more
    lea rcx, [rsi + FN_OUT]
    mov edx, ebp
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    jmp .cooked
.more:
    inc byte [rsi + FN_OUT + ST_COUNT]
    jmp .cooked
.no_cook:
    mov word [rsi + FN_COOK], 0
.cooked:
    xor eax, eax
    cmp word [rsi + FN_BURN], 0
    setne al
    cmp eax, r15d
    je .same
    ; the fire started or went out: swap the block, keeping its data
    mov ebp, eax
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_data
    shl eax, 8
    or eax, B_FURNACE
    test ebp, ebp
    jz .swap
    add eax, B_FURNACE_LIT - B_FURNACE
.swap:
    mov r9d, eax
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov dword [te_swapping], 1
    call world_set
    mov dword [te_swapping], 0
    jmp .dirty
.same:
    test r15d, r15d
    jnz .dirty
    cmp [rsi + FN_COOK], di
    je .done
.dirty:
    mov ecx, r12d
    mov r8d, r14d
    call tileents_changed
.done:
    PROC_END

; TICK: every furnace of the loaded chunks
tileents_tick:
    PROC_BEGIN
    xor ebx, ebx
.next:
    cmp ebx, [te_high]
    jae .done
    mov eax, ebx
    shl rax, TE_SHIFT
    lea rcx, [te_pool]
    add rcx, rax
    cmp byte [rcx + TE_TYPE], TT_FURNACE
    jne .skip
    call te_furnace_tick
.skip:
    inc ebx
    jmp .next
.done:
    PROC_END

; ================================================================ chunk files
; tileents_chunk_save(ecx cx, edx cz, r8 buf, r9d cap) -> eax bytes
tileents_chunk_save:
    PROC_BEGIN 16
    mov r12d, ecx
    mov r13d, edx
    mov LV(0), r8                    ; start
    mov rdi, r8                      ; write position
    mov eax, r9d
    lea r15, [r8 + rax]              ; end of the buffer
    cmp r9d, 4
    jb .empty
    mov dword [rdi], TE_MAGIC
    add rdi, 4
    mov ecx, r12d
    shl ecx, CHUNK_BITS
    mov r8d, r13d
    shl r8d, CHUNK_BITS
    call te_head_ptr
    mov r14d, [rax]
.record:
    test r14d, r14d
    jz .end
    lea eax, [r14 - 1]
    shl rax, TE_SHIFT
    lea rbx, [te_pool]
    add rbx, rax
    mov r14d, [rbx + TE_NEXT]
    mov eax, [rbx + TE_X]
    sar eax, CHUNK_BITS
    cmp eax, r12d
    jne .record
    mov eax, [rbx + TE_Z]
    sar eax, CHUNK_BITS
    cmp eax, r13d
    jne .record
    mov ecx, [rbx + TE_X]
    movzx edx, byte [rbx + TE_Y]
    mov r8d, [rbx + TE_Z]
    call get_block
    call te_type_of
    cmp al, [rbx + TE_TYPE]
    jne .record                      ; its block is gone
    lea rax, [rdi + TE_REC_MAX]
    cmp rax, r15
    ja .record
    mov al, [rbx + TE_TYPE]
    mov [rdi], al
    mov eax, [rbx + TE_Z]
    and eax, 15
    shl eax, 4
    mov ecx, [rbx + TE_X]
    and ecx, 15
    or eax, ecx
    mov [rdi + 1], al
    mov al, [rbx + TE_Y]
    mov [rdi + 2], al
    lea rsi, [rbx + TE_DATA]
    cmp byte [rbx + TE_TYPE], TT_SIGN
    je .sign
    ; stacks
    mov r8d, CHEST_SLOTS
    cmp byte [rbx + TE_TYPE], TT_CHEST
    je .stacks
    mov r8d, FURNACE_SLOTS
.stacks:
    mov r9, rdi                      ; header, for the count
    add rdi, 4
    xor ecx, ecx                     ; slot
    xor edx, edx                     ; written
.stack:
    mov rax, [rsi + rcx * STACK_SIZE]
    test ax, ax
    jz .next_stack
    mov [rdi], cl
    mov [rdi + 1], ax                ; id
    shr rax, 16
    mov [rdi + 3], al                ; count
    shr rax, 16
    mov [rdi + 4], ax                ; damage
    add rdi, 6
    inc edx
.next_stack:
    inc ecx
    cmp ecx, r8d
    jb .stack
    mov [r9 + 3], dl
    cmp byte [rbx + TE_TYPE], TT_FURNACE
    jne .record
    mov eax, [rsi + FN_BURN]         ; burn and burn of the fuel
    mov [rdi], eax
    mov ax, [rsi + FN_COOK]
    mov [rdi + 4], ax
    add rdi, 6
    jmp .record
.sign:
    mov byte [rdi + 3], SIGN_ROWS
    add rdi, 4
    mov r8d, SIGN_ROWS
.row:
    xor ecx, ecx                     ; length
.char:
    mov al, [rsi + rcx]
    test al, al
    jz .row_end
    mov [rdi + rcx + 1], al
    inc ecx
    cmp ecx, SIGN_ROW - 1
    jb .char
.row_end:
    mov [rdi], cl
    lea rdi, [rdi + rcx + 1]
    add rsi, SIGN_ROW
    dec r8d
    jnz .row
    jmp .record
.end:
    mov rax, rdi
    sub rax, LV(0)
    cmp eax, 4
    jne .done
.empty:
    xor eax, eax
.done:
    PROC_END

; tileents_chunk_load(ecx cx, edx cz, r8 buf, r9d len). Reading stops at the
; first thing that does not fit the format; records whose block is not there
; are skipped.
tileents_chunk_load:
    PROC_BEGIN 32
    shl ecx, CHUNK_BITS
    shl edx, CHUNK_BITS
    mov LV(0), ecx                   ; chunk corner
    mov LV(4), edx
    mov rsi, r8
    mov eax, r9d
    lea r15, [r8 + rax]              ; end
    cmp r9d, 4
    jb .done
    cmp dword [rsi], TE_MAGIC
    jne .done
    add rsi, 4
.record:
    lea rax, [rsi + 4]
    cmp rax, r15
    ja .done
    movzx r12d, byte [rsi]           ; type
    movzx eax, byte [rsi + 1]
    mov ecx, eax
    and eax, 15
    add eax, LV(0)
    mov LV(8), eax                   ; x
    shr ecx, 4
    add ecx, LV(4)
    mov LV(12), ecx                  ; z
    movzx r13d, byte [rsi + 2]       ; y
    movzx r14d, byte [rsi + 3]       ; entries
    add rsi, 4
    lea eax, [r12 - 1]
    cmp eax, TT_SIGN - 1
    ja .done                         ; unknown type
    xor ebx, ebx                     ; record, 0 = only skip over it
    cmp r13d, WORLD_H
    jae .body
    mov ecx, LV(8)
    mov edx, r13d
    mov r8d, LV(12)
    mov r9d, r12d
    call te_get
    mov rbx, rax
.body:
    cmp r12d, TT_SIGN
    je .sign
.stack:
    test r14d, r14d
    jz .stacks_done
    lea rax, [rsi + 6]
    cmp rax, r15
    ja .done
    movzx ecx, byte [rsi]            ; slot
    mov eax, CHEST_SLOTS
    cmp r12d, TT_CHEST
    je .limit
    mov eax, FURNACE_SLOTS
.limit:
    cmp ecx, eax
    jae .next_stack
    test rbx, rbx
    jz .next_stack
    lea rcx, [rbx + TE_DATA + rcx * STACK_SIZE]
    movzx edx, word [rsi + 1]
    movzx r8d, byte [rsi + 3]
    movzx r9d, word [rsi + 4]
    call inv_set                     ; clamps counts, empties unknown ids
.next_stack:
    add rsi, 6
    dec r14d
    jmp .stack
.stacks_done:
    cmp r12d, TT_FURNACE
    jne .record
    lea rax, [rsi + 6]
    cmp rax, r15
    ja .done
    test rbx, rbx
    jz .skip_timers
    mov eax, [rsi]
    mov [rbx + TE_DATA + FN_BURN], eax
    movzx eax, word [rsi + 4]
    cmp eax, [smelt_time]
    jb .cook_ok
    xor eax, eax
.cook_ok:
    mov [rbx + TE_DATA + FN_COOK], ax
.skip_timers:
    add rsi, 6
    jmp .record
.sign:
    xor edi, edi                     ; row
.row:
    cmp edi, r14d
    jae .record
    lea rax, [rsi + 1]
    cmp rax, r15
    ja .done
    movzx r8d, byte [rsi]            ; length
    lea rax, [rsi + r8 + 1]
    cmp rax, r15
    ja .done
    test rbx, rbx
    jz .next_row
    cmp edi, SIGN_ROWS
    jae .next_row
    mov eax, edi
    shl eax, 4
    lea rcx, [rbx + rax + TE_DATA]
    lea rdx, [rsi + 1]
    call te_copy_row
.next_row:
    movzx eax, byte [rsi]
    lea rsi, [rsi + rax + 1]
    inc edi
    jmp .row
.done:
    PROC_END

; tileents_chunk_unload(ecx cx, edx cz): the chunk was saved, forget its records
tileents_chunk_unload:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    shl ecx, CHUNK_BITS
    mov r8d, edx
    shl r8d, CHUNK_BITS
    call te_head_ptr
    mov r14d, [rax]
.next:
    test r14d, r14d
    jz .done
    lea eax, [r14 - 1]
    shl rax, TE_SHIFT
    lea rcx, [te_pool]
    add rcx, rax
    mov r14d, [rcx + TE_NEXT]
    mov eax, [rcx + TE_X]
    sar eax, CHUNK_BITS
    cmp eax, r12d
    jne .next
    mov eax, [rcx + TE_Z]
    sar eax, CHUNK_BITS
    cmp eax, r13d
    jne .next
    call te_release
    jmp .next
.done:
    PROC_END
