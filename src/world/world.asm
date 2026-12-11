; Blockcraft ASM - the loaded world: a toroidal window of 32 x 32 chunks.
; Owner: ARCH. Block coordinates everywhere are absolute 32-bit integers.
;
; Storage (one byte per cell, cell index from WINDEX in common.inc):
;   world_blocks  block id
;   world_data    block data (low 4 bits: fluid level, crop stage, facing...)
;   world_light   sky light << 4 | block light
;   world_hmap    per column: lowest y that sees the sky (above the highest
;                 block with opacity > 0), index (z & 511) << 9 | (x & 511)
; A cell whose chunk is not loaded reads as air with full sky light.
%include "common.inc"

global world_blocks, world_data, world_light, world_hmap, chunk_slots
global get_block, get_data, get_light, set_light, get_cell
global set_block, world_set, world_set_raw, world_set_data, world_notify
global world_is_loaded, world_mark_dirty, world_column_height, world_hmap_get
global world_top_block, slot_ptr, slot_of_block

section .bss
alignb 4096
world_blocks:   resb WCELLS
world_data:     resb WCELLS
world_light:    resb WCELLS
world_hmap:     resb WSPAN * WSPAN
chunk_slots:    resb WCHUNKS * WCHUNKS * CSLOT_SIZE

section .text

; rax = slot of chunk (ecx = cx, edx = cz), whoever occupies it. leaf: rax r9
slot_ptr:
    mov eax, edx
    and eax, WCMASK
    shl eax, 5
    mov r9d, ecx
    and r9d, WCMASK
    or eax, r9d
    shl eax, 5                       ; * CSLOT_SIZE
    lea r9, [chunk_slots]
    add rax, r9
    ret

; rax = slot holding the ready chunk of block (ecx = x, r8d = z), else 0
; leaf: rax r9 r10 r11
slot_of_block:
    mov r10d, ecx
    sar r10d, CHUNK_BITS             ; cx
    mov r11d, r8d
    sar r11d, CHUNK_BITS             ; cz
    mov eax, r11d
    and eax, WCMASK
    shl eax, 5
    mov r9d, r10d
    and r9d, WCMASK
    or eax, r9d
    shl eax, 5
    lea r9, [chunk_slots]
    add rax, r9
    cmp [rax + CS_CX], r10d
    jne .no
    cmp [rax + CS_CZ], r11d
    jne .no
    cmp dword [rax + CS_STATE], CSS_READY
    jne .no
    ret
.no:
    xor eax, eax
    ret

; eax = 1 if the chunk of block (ecx = x, r8d = z) is loaded
world_is_loaded:
    call slot_of_block
    test rax, rax
    setnz al
    movzx eax, al
    ret

; mark the chunk of block (ecx = x, r8d = z) as changed since its file
world_mark_dirty:
    call slot_of_block
    test rax, rax
    jz .done
    or dword [rax + CS_FLAGS], CSF_DIRTY
.done:
    ret

; eax = block id at (ecx = x, edx = y, r8d = z); air when not loaded
; leaf: rax r9 r10 r11
get_block:
    cmp edx, WORLD_H
    jae .air
    call slot_of_block
    test rax, rax
    jz .air
    WINDEX eax, ecx, edx, r8d, r9d
    lea r10, [world_blocks]
    movzx eax, byte [r10 + rax]
    ret
.air:
    xor eax, eax
    ret

; eax = block data (0..15) at (ecx, edx, r8d). leaf: rax r9 r10 r11
get_data:
    cmp edx, WORLD_H
    jae .zero
    call slot_of_block
    test rax, rax
    jz .zero
    WINDEX eax, ecx, edx, r8d, r9d
    lea r10, [world_data]
    movzx eax, byte [r10 + rax]
    ret
.zero:
    xor eax, eax
    ret

; eax = light byte (sky << 4 | block) at (ecx, edx, r8d): above the world
; or unloaded = 0xF0, below = 0. leaf: rax r9 r10 r11
get_light:
    test edx, edx
    js .dark
    cmp edx, WORLD_H
    jge .sky
    call slot_of_block
    test rax, rax
    jz .sky
    WINDEX eax, ecx, edx, r8d, r9d
    lea r10, [world_light]
    movzx eax, byte [r10 + rax]
    ret
.sky:
    mov eax, 0xF0
    ret
.dark:
    xor eax, eax
    ret

; store light byte r9b at (ecx, edx, r8d) if loaded. leaf
set_light:
    cmp edx, WORLD_H
    jae .done
    mov r11d, r9d
    push r11
    call slot_of_block
    pop r11
    test rax, rax
    jz .done
    WINDEX eax, ecx, edx, r8d, r9d
    lea r10, [world_light]
    mov [r10 + rax], r11b
.done:
    ret

; eax = id | data << 8 | light << 16 at (ecx, edx, r8d), 0 if not loaded
get_cell:
    cmp edx, WORLD_H
    jae .none
    call slot_of_block
    test rax, rax
    jz .none
    WINDEX eax, ecx, edx, r8d, r9d
    lea r10, [world_light]
    movzx r11d, byte [r10 + rax]
    shl r11d, 8
    lea r10, [world_data]
    mov r11b, [r10 + rax]
    shl r11d, 8
    lea r10, [world_blocks]
    mov r11b, [r10 + rax]
    mov eax, r11d
    ret
.none:
    xor eax, eax
    ret

; eax = height map value of column (ecx = x, r8d = z). leaf
world_hmap_get:
    mov eax, r8d
    and eax, WMASK
    shl eax, WBITS
    mov r9d, ecx
    and r9d, WMASK
    or eax, r9d
    lea r9, [world_hmap]
    movzx eax, byte [r9 + rax]
    ret

; recompute and store the height map of column (ecx = x, r8d = z);
; eax = the new value. leaf: rax rdx r9 r10 r11
world_column_height:
    mov r11d, r8d
    and r11d, WMASK
    shl r11d, WBITS
    mov r9d, ecx
    and r9d, WMASK
    or r11d, r9d                     ; column index
    lea r9, [world_blocks]
    lea r10, [blk_opacity]
    mov edx, WORLD_H - 1
.scan:
    mov eax, edx
    shl eax, WY_SHIFT
    or eax, r11d
    movzx eax, byte [r9 + rax]
    cmp byte [r10 + rax], 0
    jne .found
    dec edx
    jns .scan
.found:
    lea eax, [rdx + 1]
    lea r9, [world_hmap]
    mov [r9 + r11], al
    ret

; edx = id and eax = y of the highest non-air block of column (ecx, r8d),
; eax = -1 if the column is empty or not loaded
world_top_block:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, r8d
    mov ebx, WORLD_H - 1
.down:
    mov ecx, r12d
    mov edx, ebx
    mov r8d, r13d
    call get_block
    test eax, eax
    jnz .found
    dec ebx
    jns .down
    mov eax, -1
    xor edx, edx
    jmp .done
.found:
    mov edx, eax
    mov eax, ebx
.done:
    PROC_END

; write id (r9b) and data (bits 8..11 of r9d) at (ecx, edx, r8d) without
; light, height map or callbacks (world generation). eax = 1 if loaded
world_set_raw:
    cmp edx, WORLD_H
    jae .fail
    mov r11d, r9d
    push r11
    call slot_of_block
    pop r11
    test rax, rax
    jz .fail
    or dword [rax + CS_FLAGS], CSF_DIRTY
    WINDEX eax, ecx, edx, r8d, r9d
    lea r10, [world_blocks]
    mov [r10 + rax], r11b
    shr r11d, 8
    and r11d, 15
    lea r10, [world_data]
    mov [r10 + rax], r11b
    mov eax, 1
    ret
.fail:
    xor eax, eax
    ret

; set only the data (r9d) of the block at (ecx, edx, r8d). eax = 1 if loaded
world_set_data:
    cmp edx, WORLD_H
    jae .fail
    mov r11d, r9d
    push r11
    call slot_of_block
    pop r11
    test rax, rax
    jz .fail
    or dword [rax + CS_FLAGS], CSF_DIRTY
    WINDEX eax, ecx, edx, r8d, r9d
    and r11d, 15
    lea r10, [world_data]
    mov [r10 + rax], r11b
    mov eax, 1
    ret
.fail:
    xor eax, eax
    ret

; world_set(ecx x, edx y, r8d z, r9d id | data << 8): store the block, keep
; the height map and light up to date, call BR_REMOVED of the old block and
; BR_ADDED of the new one. Neighbours are NOT told (see set_block).
; eax = 1 if the block was written (its chunk is loaded)
world_set:
    PROC_BEGIN 16
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    cmp edx, WORLD_H
    jae .fail
    call slot_of_block
    test rax, rax
    jz .fail
    or dword [rax + CS_FLAGS], CSF_DIRTY
    WINDEX ebx, r12d, r13d, r14d, eax
    lea rsi, [world_blocks]
    movzx edi, byte [rsi + rbx]      ; old id
    mov [rsi + rbx], r15b
    lea rax, [world_data]
    movzx ecx, byte [rax + rbx]
    mov LV(0), ecx                   ; old data
    mov ecx, r15d
    shr ecx, 8
    and ecx, 15
    mov [rax + rbx], cl

    ; height map
    mov eax, r14d
    and eax, WMASK
    shl eax, WBITS
    mov ecx, r12d
    and ecx, WMASK
    or eax, ecx
    mov LV(4), eax                   ; column index
    lea rcx, [world_hmap]
    movzx edx, byte [rcx + rax]      ; old height
    movzx eax, r15b
    lea rcx, [blk_opacity]
    cmp byte [rcx + rax], 0
    je .cleared
    cmp r13d, edx
    jl .light
    lea eax, [r13 + 1]
    mov ecx, LV(4)
    lea rdx, [world_hmap]
    mov [rdx + rcx], al
    jmp .light
.cleared:
    lea eax, [r13 + 1]
    cmp eax, edx
    jne .light
    mov ecx, r12d
    mov r8d, r14d
    call world_column_height
.light:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call light_block_changed

    ; callbacks
    movzx eax, r15b
    cmp eax, edi
    je .ok
    BLK_ROW rax, rdi
    mov rax, [rax + BR_REMOVED]
    test rax, rax
    jz .added
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, LV(0)
    call rax
.added:
    movzx eax, r15b
    BLK_ROW rax, rax
    mov rax, [rax + BR_ADDED]
    test rax, rax
    jz .ok
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call rax
.ok:
    mov eax, 1
    jmp .ret
.fail:
    xor eax, eax
.ret:
    PROC_END

; set_block(ecx x, edx y, r8d z, r9d id | data << 8): world_set, then tell
; the six neighbours. eax = 1 if written
set_block:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    call world_set
    test eax, eax
    jz .done
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    movzx r9d, r15b
    call world_notify
    mov eax, 1
.done:
    PROC_END

; call BR_NEIGHBOR of the six blocks around (ecx, edx, r8d); r9d = id of the
; block that changed there
world_notify:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    xor ebx, ebx
.next:
    lea rax, [neighbour_offsets]
    movsx esi, byte [rax + rbx * 4]
    add esi, r12d
    movsx edi, byte [rax + rbx * 4 + 1]
    add edi, r13d
    movsx ebp, byte [rax + rbx * 4 + 2]
    add ebp, r14d
    mov ecx, esi
    mov edx, edi
    mov r8d, ebp
    call get_block
    BLK_ROW rax, rax
    mov rax, [rax + BR_NEIGHBOR]
    test rax, rax
    jz .skip
    mov ecx, esi
    mov edx, edi
    mov r8d, ebp
    mov r9d, r15d
    call rax
.skip:
    inc ebx
    cmp ebx, 6
    jb .next
    PROC_END

section .rdata
; dx, dy, dz, pad for faces 0 -y, 1 +y, 2 -z, 3 +z, 4 -x, 5 +x
global neighbour_offsets
neighbour_offsets:
    db 0, -1, 0, 0
    db 0, 1, 0, 0
    db 0, 0, -1, 0
    db 0, 0, 1, 0
    db -1, 0, 0, 0
    db 1, 0, 0, 0
