; Blockcraft ASM - sky and block light. Owner: P02 LIGHT.
;
; Two channels 0..15 per cell, packed sky << 4 | block (world_light). The
; correct light of a cell is
;   sky:   15 if y >= height map (nothing above stops light), else
;          max(six neighbours) - max(1, opacity)
;   block: max(emission, max(six neighbours) - max(1, opacity))
; (never below 0; neighbours in unloaded chunks are ignored). A step always
; costs at least 1, so a field in which every cell obeys this rule is the only
; correct one. Every update is therefore: find the cells that break the rule
; ("dirty" cells), then repair with two breadth-first passes per channel
; (remove what depended on a lowered cell, spread what is left).
;   light_block_changed   dirty = the changed cell and the part of its column
;                         that gained or lost the open sky
;   light_relight_area,   dirty = whatever scan_chunk finds in the chunks
;   light_chunk_loaded,   concerned (16 cells at a time with SSE)
;   light_chunk_unloaded
;   light_init_chunkbuf   worker threads: one chunk on its own, from nothing
; Cost follows what changes: an unchanged value stops at the first cell.
%include "common.inc"

global light_init_chunkbuf, light_block_changed, light_relight_area
global light_chunk_loaded, light_level_at, light_at, light_neighbor_max
global light_chunk_unloaded

%define IDX_Y       (1 << WY_SHIFT)      ; one step in y of a window cell index
%define IDX_TOP     ((WORLD_H - 1) << WY_SHIFT)
%define XMASK       WMASK
%define ZMASK       (WMASK << WBITS)
%define COLMASK     (IDX_Y - 1)          ; (z & 511) << 9 | (x & 511)

%define QADD_N      (1 << 20)            ; cells waiting to spread
%define QREM_N      (1 << 19)            ; removed cells: index | old << 25
%define DIRTY_N     (1 << 17)

%define SCRATCH_N     6                  ; worker queues (u16 chunk indices)
%define SCRATCH_CELLS 65536

; link bits of a chunk: which horizontal neighbour chunks are loaded
%define LINK_MX 1
%define LINK_PX 2
%define LINK_MZ 4
%define LINK_PZ 8

section .rdata align=16
lt_f0:      times 16 db 0xF0
lt_0f:      times 16 db 0x0F
lt_01:      times 16 db 0x01

section .bss align=16
lt_qadd:        resd QADD_N
lt_qrem:        resd QREM_N
lt_dirty:       resd DIRTY_N
lt_scratch:     resw SCRATCH_N * SCRATCH_CELLS
lt_dirty_n:     resd 1
lt_dirty_i:     resd 1
lt_rem_head:    resd 1
lt_rem_tail:    resd 1
lt_busy:        resd 1                   ; bit n: scratch queue n in use
; borders of a freshly loaded chunk that push light into its neighbours
lt_seed_mask:   resd 1                   ; LINK_* (0 = nothing to do)
lt_seed_in:     resd 4                   ; first cell inside, per side
lt_seed_out:    resd 4                   ; the cell across the border
lt_seed_step:   resd 4                   ; index step along the border

section .text

; ================================================================ window BFS
; Register frame of everything below up to lt_flush:
;   r12 world_light, r13 world_blocks, r14 blk_opacity, r15 blk_emit
;   rsi lt_qadd, ebx add-queue head, edi add-queue tail, ebp current cell

; append cell %1 to the add queue. clobbers eax
%macro PUSH_ADD 1
    mov eax, edi
    sub eax, ebx
    cmp eax, QADD_N
    jae %%full
    mov eax, edi
    and eax, QADD_N - 1
    mov [rsi + rax * 4], %1
    inc edi
%%full:
%endmacro

; append eax (cell | old << 25) to the removal queue. clobbers ecx r10 r11
lt_push_rem:
    mov ecx, [lt_rem_tail]
    mov r10d, ecx
    sub r10d, [lt_rem_head]
    cmp r10d, QREM_N
    jae .full
    mov r10d, ecx
    and r10d, QREM_N - 1
    lea r11, [lt_qrem]
    mov [r11 + r10 * 4], eax
    inc ecx
    mov [lt_rem_tail], ecx
.full:
    ret

; ZF = 1 if the chunk next to cell ebp's chunk in direction (dx, dz) is
; loaded. clobbers eax edx r10 r11
%macro LINK_PROC 3                       ; name, dx, dz
%1:
    mov eax, ebp
    shr eax, CHUNK_BITS
    and eax, WCMASK                      ; slot x
    mov edx, ebp
    shr edx, WBITS + CHUNK_BITS
    and edx, WCMASK                      ; slot z
    mov r10d, edx
    shl r10d, 5
    or r10d, eax
    shl r10d, 5                          ; offset of this chunk's slot
    add eax, %2
    and eax, WCMASK
    add edx, %3
    and edx, WCMASK
    shl edx, 5
    or edx, eax
    shl edx, 5                           ; offset of the neighbour's slot
    lea r11, [chunk_slots]
    cmp dword [r11 + rdx + CS_STATE], CSS_READY
    jne %%no
    mov eax, [r11 + r10 + CS_CX]
    add eax, %2
    cmp eax, [r11 + rdx + CS_CX]
    jne %%no
    mov eax, [r11 + r10 + CS_CZ]
    add eax, %3
    cmp eax, [r11 + rdx + CS_CZ]
%%no:
    ret
%endmacro

LINK_PROC lt_link_px, 1, 0
LINK_PROC lt_link_mx, -1, 0
LINK_PROC lt_link_pz, 0, 1
LINK_PROC lt_link_mz, 0, -1

; call %1 with r9d = each of the (loaded) neighbours of cell ebp.
; The macro itself clobbers eax edx r9 r10 r11.
%macro FOR_NEIGHBOURS 1
    mov eax, ebp
    and eax, CHUNK - 1
    cmp eax, CHUNK - 1
    jne %%px
    call lt_link_px
    jnz %%no_px
%%px:
    lea r9d, [rbp + 1]
    xor r9d, ebp
    and r9d, XMASK
    xor r9d, ebp
    call %1
%%no_px:
    test ebp, CHUNK - 1
    jnz %%mx
    call lt_link_mx
    jnz %%no_mx
%%mx:
    lea r9d, [rbp - 1]
    xor r9d, ebp
    and r9d, XMASK
    xor r9d, ebp
    call %1
%%no_mx:
    mov eax, ebp
    and eax, (CHUNK - 1) << WBITS
    cmp eax, (CHUNK - 1) << WBITS
    jne %%pz
    call lt_link_pz
    jnz %%no_pz
%%pz:
    lea r9d, [rbp + WSPAN]
    xor r9d, ebp
    and r9d, ZMASK
    xor r9d, ebp
    call %1
%%no_pz:
    test ebp, (CHUNK - 1) << WBITS
    jnz %%mz
    call lt_link_mz
    jnz %%no_mz
%%mz:
    lea r9d, [rbp - WSPAN]
    xor r9d, ebp
    and r9d, ZMASK
    xor r9d, ebp
    call %1
%%no_mz:
    cmp ebp, IDX_TOP
    jae %%no_py
    lea r9d, [rbp + IDX_Y]
    call %1
%%no_py:
    cmp ebp, IDX_Y
    jb %%no_my
    lea r9d, [rbp - IDX_Y]
    call %1
%%no_my:
%endmacro

; dst32 = this channel's value of the light byte in dst32
%macro CHAN_GET 2                        ; dst, shift
%if %2
    shr %1, 4
%else
    and %1, 15
%endif
%endmacro

; the procedures of one channel: LT_CHANNEL sky, 4 / LT_CHANNEL blk, 0
%macro LT_CHANNEL 2                      ; name, shift
%if %2
  %define KEEP 0x0F
%else
  %define KEEP 0xF0
%endif

; spread: source value r8d (>= 2) into neighbour r9d
lt_relax_%1:
    movzx eax, byte [r12 + r9]
    mov ecx, eax
    CHAN_GET ecx, %2
    lea edx, [r8 - 1]
    cmp ecx, edx
    jae .done
    movzx edx, byte [r13 + r9]
    movzx edx, byte [r14 + rdx]
    cmp edx, 1
    adc edx, 0                           ; max(1, opacity)
    mov r10d, r8d
    sub r10d, edx
    cmp r10d, ecx
    jle .done
    mov ecx, r10d
%if %2
    shl ecx, %2
%endif
    and eax, KEEP
    or eax, ecx
    mov [r12 + r9], al
    cmp r10d, 1
    jbe .done
    PUSH_ADD r9d
.done:
    ret

lt_run_add_%1:
.next:
    cmp ebx, edi
    je .done
    mov eax, ebx
    and eax, QADD_N - 1
    mov ebp, [rsi + rax * 4]
    inc ebx
    movzx r8d, byte [r12 + rbp]
    CHAN_GET r8d, %2
    cmp r8d, 1
    jbe .next
    FOR_NEIGHBOURS lt_relax_%1
    jmp .next
.done:
    ret

; removal: a cell whose value was r8d is gone, look at neighbour r9d
lt_unlight_%1:
    movzx eax, byte [r12 + r9]
    mov ecx, eax
    CHAN_GET ecx, %2
    test ecx, ecx
    jz .done
    cmp ecx, r8d
    jae .keep                            ; lit from elsewhere
%if %2
    xor edx, edx                         ; (an open-sky cell is 15: never here)
%else
    movzx edx, byte [r13 + r9]
    movzx edx, byte [r15 + rdx]
    cmp ecx, edx
    jbe .keep                            ; its own emission
%endif
    ; Still held up by another neighbour (value >= own + attenuation)?
    ; Then it stays; should that neighbour go too, it is looked at again.
    ; Keeps a change from tearing down everything shaded around it.
    push rax
    push rcx
    push rdx
    push r8
    push r9
    push rbp
    mov ebp, r9d
    xor r8d, r8d
    FOR_NEIGHBOURS lt_max_%1
    movzx eax, byte [r13 + rbp]
    movzx eax, byte [r14 + rax]
    cmp eax, 1
    adc eax, 0
    sub r8d, eax                         ; what the neighbours still give
    pop rbp
    pop r9
    mov eax, r8d
    pop r8
    pop rdx
    pop rcx
    cmp eax, ecx
    pop rax
    jge .keep
    and eax, KEEP
    or eax, edx
    mov [r12 + r9], al
    mov eax, ecx
    shl eax, 25
    or eax, r9d
    call lt_push_rem
%if %2 == 0
    test edx, edx
    jz .done
    PUSH_ADD r9d
%endif
    ret
.keep:
    cmp ecx, 1
    jbe .done
    PUSH_ADD r9d
.done:
    ret

lt_run_rem_%1:
.next:
    mov eax, [lt_rem_head]
    cmp eax, [lt_rem_tail]
    je .done
    mov ecx, eax
    and ecx, QREM_N - 1
    inc eax
    mov [lt_rem_head], eax
    lea r11, [lt_qrem]
    mov ebp, [r11 + rcx * 4]
    mov r8d, ebp
    shr r8d, 25
    and ebp, 0x1FFFFFF
    FOR_NEIGHBOURS lt_unlight_%1
    jmp .next
.done:
    ret

lt_max_%1:
    movzx eax, byte [r12 + r9]
    CHAN_GET eax, %2
    cmp r8d, eax
    cmovb r8d, eax
    ret

; bring cell ebp in line with the rule; queue the consequences
lt_fix_%1:
    xor r8d, r8d
    FOR_NEIGHBOURS lt_max_%1
    movzx eax, byte [r13 + rbp]
    movzx edx, byte [r14 + rax]
    cmp edx, 1
    adc edx, 0
    sub r8d, edx
    jns .positive
    xor r8d, r8d
.positive:
%if %2
    mov eax, ebp
    shr eax, WY_SHIFT
    mov ecx, ebp
    and ecx, COLMASK
    lea r10, [world_hmap]
    movzx ecx, byte [r10 + rcx]
    cmp eax, ecx
    jb .covered
    mov r8d, 15                          ; open to the sky
.covered:
    xor edx, edx                         ; own source of a lowered cell
%else
    movzx edx, byte [r15 + rax]          ; emission
    cmp r8d, edx
    cmovb r8d, edx
%endif
    movzx eax, byte [r12 + rbp]
    mov ecx, eax
    CHAN_GET ecx, %2
    cmp r8d, ecx
    je .done
    jb .lower
    and eax, KEEP
%if %2
    shl r8d, %2
    or eax, r8d
    shr r8d, %2
%else
    or eax, r8d
%endif
    mov [r12 + rbp], al
    cmp r8d, 1
    jbe .done
    PUSH_ADD ebp
    ret
.lower:
    ; back to what it has by itself; the removal pass takes what hung on it
    and eax, KEEP
    or eax, edx                          ; edx = 0 for sky
    mov [r12 + rbp], al
    mov eax, ecx
    shl eax, 25
    or eax, ebp
    call lt_push_rem
%if %2 == 0
    test edx, edx
    jz .done
    PUSH_ADD ebp
%endif
.done:
    ret

; light of a just loaded chunk's borders that can raise a neighbour chunk
lt_seed_%1:
    xor r8d, r8d                         ; side
.side:
    bt dword [lt_seed_mask], r8d
    jnc .next_side
    xor r9d, r9d                         ; y << WY_SHIFT
.y:
    lea rax, [lt_seed_in]
    mov r10d, [rax + r8 * 4]
    add r10d, r9d
    lea rax, [lt_seed_out]
    mov r11d, [rax + r8 * 4]
    add r11d, r9d
    mov ebp, CHUNK
.cell:
    movzx ecx, byte [r12 + r10]
    CHAN_GET ecx, %2
    movzx edx, byte [r12 + r11]
    CHAN_GET edx, %2
    inc edx
    cmp ecx, edx
    jbe .no
    PUSH_ADD r10d
.no:
    lea rax, [lt_seed_step]
    mov eax, [rax + r8 * 4]
    add r10d, eax
    add r11d, eax
    dec ebp
    jnz .cell
    add r9d, IDX_Y
    cmp r9d, WCELLS
    jb .y
.next_side:
    inc r8d
    cmp r8d, 4
    jb .side
    ret
%undef KEEP
%endmacro

LT_CHANNEL sky, 4
LT_CHANNEL blk, 0

%macro LT_PASS 1                         ; channel
    xor ebx, ebx
    xor edi, edi
    mov [lt_rem_head], ebx
    mov [lt_rem_tail], ebx
    mov [lt_dirty_i], ebx
%%dirty:
    mov eax, [lt_dirty_i]
    cmp eax, [lt_dirty_n]
    jae %%fixed
    lea rcx, [lt_dirty]
    mov ebp, [rcx + rax * 4]
    inc dword [lt_dirty_i]
    call lt_fix_%1
    jmp %%dirty
%%fixed:
    call lt_run_rem_%1
    call lt_seed_%1
    call lt_run_add_%1
%endmacro

; repair around the cells in lt_dirty (and empty it)
lt_flush:
    PROC_BEGIN
    lea r12, [world_light]
    lea r13, [world_blocks]
    lea r14, [blk_opacity]
    lea r15, [blk_emit]
    lea rsi, [lt_qadd]
    LT_PASS sky
    LT_PASS blk
    mov dword [lt_dirty_n], 0
    PROC_END

; ================================================================ chunk scan
; eax = 1 if chunk (ecx = cx, edx = cz) is loaded. leaf: rax r9
lt_chunk_ready:
    mov eax, edx
    and eax, WCMASK
    shl eax, 5
    mov r9d, ecx
    and r9d, WCMASK
    or eax, r9d
    shl eax, 5
    lea r9, [chunk_slots]
    add rax, r9
    cmp [rax + CS_CX], ecx
    jne .no
    cmp [rax + CS_CZ], edx
    jne .no
    cmp dword [rax + CS_STATE], CSS_READY
    jne .no
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; eax = LINK_* bits of chunk (ecx, edx). leaf: rax r9
lt_chunk_links:
    push rbx
    dec ecx
    call lt_chunk_ready
    mov ebx, eax                         ; LINK_MX
    add ecx, 2
    call lt_chunk_ready
    lea ebx, [rbx + rax * 2]             ; LINK_PX
    dec ecx
    dec edx
    call lt_chunk_ready
    lea ebx, [rbx + rax * 4]             ; LINK_MZ
    add edx, 2
    call lt_chunk_ready
    lea ebx, [rbx + rax * 8]             ; LINK_PZ
    dec edx
    mov eax, ebx
    pop rbx
    ret

; add neighbour row xmm4 to the running maxima: xmm2 whole bytes (its high
; nibble is the largest sky value), xmm3 low nibbles only (block)
%macro ACC_ROW 0
    pmaxub xmm2, xmm4
    pand xmm4, xmm7
    pmaxub xmm3, xmm4
%endmacro

; put every cell of the loaded chunk (ecx = cx, edx = cz) that breaks the
; light rule into lt_dirty. Reads the height map of the chunk's columns.
lt_scan_chunk:
    ; locals: 0 att row, 16 emit row, 32 xmm6-9, 96 xl, 100 xr, 104 z- row
    ; bits, 108 z+ row bits, 112 mask, 116 row
    PROC_BEGIN 128
    SAVE_XMM 4, 32
    mov r12d, ecx
    mov r13d, edx
    call lt_chunk_links
    mov ebx, eax
    mov esi, r12d
    and esi, WCMASK
    shl esi, CHUNK_BITS                  ; window x of the chunk
    mov edi, r13d
    and edi, WCMASK
    shl edi, CHUNK_BITS                  ; window z
    lea eax, [rsi - 1]
    and eax, XMASK
    mov LV(96), eax
    lea eax, [rsi + CHUNK]
    and eax, XMASK
    mov LV(100), eax
    lea eax, [rdi - 1]
    and eax, WMASK
    shl eax, WBITS
    mov LV(104), eax
    lea eax, [rdi + CHUNK]
    and eax, WMASK
    shl eax, WBITS
    mov LV(108), eax
    shl edi, WBITS
    or esi, edi                          ; first column of the chunk
    lea r12, [world_light]
    lea r13, [world_blocks]
    lea r14, [blk_opacity]
    lea r15, [blk_emit]
    movdqa xmm6, [lt_f0]
    movdqa xmm7, [lt_0f]
    movdqa xmm8, [lt_01]
    xor edi, edi                         ; y
.y:
    imul eax, edi, 0x01010101
    movd xmm9, eax
    pshufd xmm9, xmm9, 0
    xor ebp, ebp                         ; z in the chunk
.z:
    mov r8d, edi
    shl r8d, WY_SHIFT
    mov eax, ebp
    shl eax, WBITS
    add r8d, eax
    add r8d, esi                         ; cell index of the row
    movdqu xmm0, [r12 + r8]              ; stored light
    ; -x
    movdqa xmm4, xmm0
    pslldq xmm4, 1
    test ebx, LINK_MX
    jz .no_mx
    mov eax, r8d
    and eax, ~XMASK
    or eax, LV(96)
    pinsrb xmm4, byte [r12 + rax], 0
.no_mx:
    movdqa xmm2, xmm4
    movdqa xmm3, xmm4
    pand xmm3, xmm7
    ; +x
    movdqa xmm4, xmm0
    psrldq xmm4, 1
    test ebx, LINK_PX
    jz .no_px
    mov eax, r8d
    and eax, ~XMASK
    or eax, LV(100)
    pinsrb xmm4, byte [r12 + rax], 15
.no_px:
    ACC_ROW
    ; -z
    test ebp, ebp
    jz .mz_edge
    movdqu xmm4, [r12 + r8 - WSPAN]
    jmp .mz_add
.mz_edge:
    pxor xmm4, xmm4
    test ebx, LINK_MZ
    jz .mz_add
    mov eax, r8d
    and eax, ~ZMASK
    or eax, LV(104)
    movdqu xmm4, [r12 + rax]
.mz_add:
    ACC_ROW
    ; +z
    cmp ebp, CHUNK - 1
    je .pz_edge
    movdqu xmm4, [r12 + r8 + WSPAN]
    jmp .pz_add
.pz_edge:
    pxor xmm4, xmm4
    test ebx, LINK_PZ
    jz .pz_add
    mov eax, r8d
    and eax, ~ZMASK
    or eax, LV(108)
    movdqu xmm4, [r12 + rax]
.pz_add:
    ACC_ROW
    ; +y (open sky above the world)
    movdqa xmm4, xmm6
    cmp edi, WORLD_H - 1
    jae .py_add
    movdqu xmm4, [r12 + r8 + IDX_Y]
.py_add:
    ACC_ROW
    ; -y
    pxor xmm4, xmm4
    test edi, edi
    jz .my_add
    movdqu xmm4, [r12 + r8 - IDX_Y]
.my_add:
    ACC_ROW
    ; attenuation (xmm4) and emission (xmm5) of the 16 blocks
    movdqu xmm1, [r13 + r8]
    pxor xmm5, xmm5
    pcmpeqb xmm1, xmm5
    pmovmskb eax, xmm1
    movdqa xmm4, xmm8                    ; all air: 1 and nothing
    cmp eax, 0xFFFF
    je .have_blocks
    lea rdx, [r13 + r8]
    xor ecx, ecx
.block:
    movzx eax, byte [rdx + rcx]
    movzx r9d, byte [r14 + rax]
    cmp r9d, 1
    adc r9d, 0
    mov [rsp + ARGS_AREA + rcx], r9b
    movzx eax, byte [r15 + rax]
    mov [rsp + ARGS_AREA + 16 + rcx], al
    inc ecx
    cmp ecx, CHUNK
    jb .block
    movdqa xmm4, LV(0)
    movdqa xmm5, LV(16)
.have_blocks:
    ; expected sky: max - attenuation, 15 where y >= height map
    pand xmm2, xmm6
    movdqa xmm1, xmm4
    psllw xmm1, 4
    psubusb xmm2, xmm1
    mov eax, r8d
    and eax, COLMASK
    lea rdx, [world_hmap]
    movdqu xmm1, [rdx + rax]
    movdqa xmm0, xmm1
    pminub xmm1, xmm9
    pcmpeqb xmm1, xmm0                   ; height <= y
    pand xmm1, xmm6
    por xmm2, xmm1
    ; expected block: max(max - attenuation, emission)
    psubusb xmm3, xmm4
    pmaxub xmm3, xmm5
    por xmm2, xmm3
    movdqu xmm0, [r12 + r8]
    pcmpeqb xmm2, xmm0
    pmovmskb eax, xmm2
    xor eax, 0xFFFF
    jz .next_row
.bit:
    bsf ecx, eax
    lea edx, [rax - 1]
    and eax, edx
    add ecx, r8d
    mov edx, [lt_dirty_n]
    lea r9, [lt_dirty]
    mov [r9 + rdx * 4], ecx
    inc edx
    mov [lt_dirty_n], edx
    cmp edx, DIRTY_N
    jb .more
    mov LV(112), eax                     ; list full: repair now, go on
    mov LV(116), r8d
    call lt_flush
    mov eax, LV(112)
    mov r8d, LV(116)
.more:
    test eax, eax
    jnz .bit
.next_row:
    inc ebp
    cmp ebp, CHUNK
    jb .z
    inc edi
    cmp edi, WORLD_H
    jb .y
    RESTORE_XMM 4, 32
    PROC_END

; ================================================================ hooks
; A block changed at (ecx, edx, r8d); the height map is already updated.
light_block_changed:
    PROC_BEGIN
    cmp edx, WORLD_H
    jae .done
    mov r12d, edx                        ; y
    call slot_of_block
    test rax, rax
    jz .done
    WINDEX ebx, ecx, edx, r8d, eax       ; the changed cell
    mov esi, ebx
    and esi, COLMASK
    lea rax, [world_hmap]
    movzx edi, byte [rax + rsi]          ; height of the column
    lea r14, [world_light]
    lea r15, [lt_dirty]
    xor ecx, ecx                         ; cells listed
    lea eax, [r12 + 1]
    cmp eax, edi
    jne .not_top
    ; the new top block: cells under it that still have the open sky
    mov r13d, ebx
.down:
    cmp r13d, IDX_Y
    jb .self
    sub r13d, IDX_Y
    cmp byte [r14 + r13], 0xF0
    jb .self
    mov [r15 + rcx * 4], r13d
    inc ecx
    jmp .down
.not_top:
    cmp r12d, edi
    jb .self                             ; under the top: column unchanged
    ; open to the sky: cells from the height map up that do not have it yet
    mov r13d, edi
    shl r13d, WY_SHIFT
    or r13d, esi
.up:
    cmp r13d, WCELLS
    jae .self
    cmp byte [r14 + r13], 0xF0
    jae .self
    mov [r15 + rcx * 4], r13d
    inc ecx
    add r13d, IDX_Y
    jmp .up
.self:
    mov [r15 + rcx * 4], ebx
    inc ecx
    mov [lt_dirty_n], ecx
    call lt_flush
.done:
    PROC_END

; Recompute height maps and light of the columns x0 <= x < x1, z0 <= z < z1
; (ecx = x0, edx = z0, r8d = x1, r9d = z1), after blocks were written with
; world_set_raw. Light outside the area that depended on it follows.
light_relight_area:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    cmp r14d, r12d
    jle .done
    cmp r15d, r13d
    jle .done
    mov dword [lt_dirty_n], 0
    mov edi, r13d
.col_z:
    mov esi, r12d
.col_x:
    mov ecx, esi
    mov r8d, edi
    call slot_of_block
    test rax, rax
    jz .col_next
    call world_column_height             ; ecx, r8d kept by slot_of_block
.col_next:
    inc esi
    cmp esi, r14d
    jl .col_x
    inc edi
    cmp edi, r15d
    jl .col_z
    ; chunks of the area
    sar r12d, CHUNK_BITS
    sar r13d, CHUNK_BITS
    dec r14d
    sar r14d, CHUNK_BITS
    dec r15d
    sar r15d, CHUNK_BITS
    mov edi, r13d
.chunk_z:
    mov esi, r12d
.chunk_x:
    mov ecx, esi
    mov edx, edi
    call lt_chunk_ready
    test eax, eax
    jz .chunk_next
    mov ecx, esi
    mov edx, edi
    call lt_scan_chunk
.chunk_next:
    inc esi
    cmp esi, r14d
    jle .chunk_x
    inc edi
    cmp edi, r15d
    jle .chunk_z
    call lt_flush
.done:
    PROC_END

; A chunk (ecx = cx, edx = cz) was just copied into the window: repair what
; is wrong inside it (borders, stale light of its file) and let its borders
; light the neighbouring chunks.
light_chunk_loaded:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    call lt_chunk_ready
    test eax, eax
    jz .done
    mov dword [lt_dirty_n], 0
    call lt_chunk_links
    mov [lt_seed_mask], eax
    mov esi, r12d
    and esi, WCMASK
    shl esi, CHUNK_BITS                  ; x0
    mov edi, r13d
    and edi, WCMASK
    shl edi, CHUNK_BITS                  ; z0
    mov ebx, edi
    shl ebx, WBITS
    or ebx, esi                          ; first column
    ; side 0: -x
    mov [lt_seed_in], ebx
    lea eax, [rsi - 1]
    and eax, XMASK
    mov edx, ebx
    and edx, ~XMASK
    or eax, edx
    mov [lt_seed_out], eax
    mov dword [lt_seed_step], WSPAN
    ; side 1: +x
    lea eax, [rbx + CHUNK - 1]
    mov [lt_seed_in + 4], eax
    lea eax, [rsi + CHUNK]
    and eax, XMASK
    or eax, edx
    mov [lt_seed_out + 4], eax
    mov dword [lt_seed_step + 4], WSPAN
    ; side 2: -z
    mov [lt_seed_in + 8], ebx
    lea eax, [rdi - 1]
    and eax, WMASK
    shl eax, WBITS
    or eax, esi
    mov [lt_seed_out + 8], eax
    mov dword [lt_seed_step + 8], 1
    ; side 3: +z
    lea eax, [rbx + (CHUNK - 1) * WSPAN]
    mov [lt_seed_in + 12], eax
    lea eax, [rdi + CHUNK]
    and eax, WMASK
    shl eax, WBITS
    or eax, esi
    mov [lt_seed_out + 12], eax
    mov dword [lt_seed_step + 12], 1
    mov ecx, r12d
    mov edx, r13d
    call lt_scan_chunk
    call lt_flush
    mov dword [lt_seed_mask], 0
.done:
    PROC_END

; Chunk (ecx = cx, edx = cz) has left the window: light that came across
; its borders into the chunks that stay goes with it (it returns when the
; chunk is loaded again).
light_chunk_unloaded:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov dword [lt_dirty_n], 0
    xor ebx, ebx
.side:
    lea rax, [lt_around + 3]             ; the four horizontal neighbours
    lea rcx, [rbx + rbx * 2]
    movsx edi, byte [rax + rcx]
    movsx esi, byte [rax + rcx + 2]
    add edi, r12d
    add esi, r13d
    mov ecx, edi
    mov edx, esi
    call lt_chunk_ready
    test eax, eax
    jz .next
    mov ecx, edi
    mov edx, esi
    call lt_scan_chunk
.next:
    inc ebx
    cmp ebx, 4
    jb .side
    call lt_flush
    PROC_END

; ================================================================ queries
; eax = light byte (sky << 4 | block) that lights the cell (ecx, edx, r8d).
; As in Infdev, slabs and farmland (opaque, but not full cubes) take the
; brightest of the cell above and the four beside them.
light_at:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    call get_block
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    cmp eax, B_SLAB
    je .around
    cmp eax, B_FARMLAND
    je .around
    call get_light
    jmp .done
.around:
    xor ebx, ebx                         ; sky (as high nibble)
    xor esi, esi                         ; block
    xor edi, edi
.side:
    lea rax, [lt_around]
    movsx ecx, byte [rax + rdi]
    add ecx, r12d
    movsx edx, byte [rax + rdi + 1]
    add edx, r13d
    movsx r8d, byte [rax + rdi + 2]
    add r8d, r14d
    call get_light
    mov ecx, eax
    and ecx, 0xF0
    cmp ebx, ecx
    cmovb ebx, ecx
    and eax, 15
    cmp esi, eax
    cmovb esi, eax
    add edi, 3
    cmp edi, 15
    jb .side
    mov eax, ebx
    or eax, esi
.done:
    PROC_END

; The same for the renderer: edx = window cell index of a slab or farmland
; cell, eax = its light byte. Every other register is kept. Thread safe.
light_neighbor_max:
    push rcx
    push r8
    push r9
    push r10
    lea r10, [world_light]
%macro NMAX 0                            ; take eax into r8 (sky) r9 (block)
    mov ecx, eax
    and ecx, 0xF0
    cmp r8d, ecx
    cmovb r8d, ecx
    and eax, 15
    cmp r9d, eax
    cmovb r9d, eax
%endmacro
%macro NSIDE 2                           ; index step, mask of that axis
    lea ecx, [rdx + %1]
    xor ecx, edx
    and ecx, %2
    xor ecx, edx
    movzx eax, byte [r10 + rcx]
    NMAX
%endmacro
    mov r8d, 0xF0                        ; above the top of the world
    xor r9d, r9d
    cmp edx, IDX_TOP
    jae .sides
    movzx eax, byte [r10 + rdx + IDX_Y]
    mov r8d, eax
    and r8d, 0xF0
    mov r9d, eax
    and r9d, 15
.sides:
    NSIDE 1, XMASK
    NSIDE -1, XMASK
    NSIDE WSPAN, ZMASK
    NSIDE -WSPAN, ZMASK
    mov eax, r8d
    or eax, r9d
    pop r10
    pop r9
    pop r8
    pop rcx
    ret

; eax = visible light 0..15 at (ecx, edx, r8d): max(sky - sky_darken, block)
light_level_at:
    sub rsp, 40
    call light_at
    add rsp, 40
    mov edx, eax
    shr edx, 4
    sub edx, [sky_darken]
    jns .sky_ok
    xor edx, edx
.sky_ok:
    and eax, 15
    cmp eax, edx
    cmovl eax, edx
    ret

; ================================================================ workers
; Light of one chunk on its own, in the chunk buffer. Indices y<<8|z<<4|x.
;   r12 buffer light, r13 buffer blocks, r14 blk_opacity, r15 blk_emit
;   rdi queue (u16), ebx head, ebp tail
%macro LOCAL_PUSH 1                      ; clobbers eax
    mov eax, ebp
    sub eax, ebx
    cmp eax, SCRATCH_CELLS
    jae %%full
    movzx eax, bp
    mov [rdi + rax * 2], %1
    inc ebp
%%full:
%endmacro

%macro LT_LOCAL 2                        ; name, shift
%if %2
  %define KEEP 0x0F
%else
  %define KEEP 0xF0
%endif
; spread r8d into neighbour r9d
lt_local_relax_%1:
    movzx eax, byte [r12 + r9]
    mov ecx, eax
    CHAN_GET ecx, %2
    lea edx, [r8 - 1]
    cmp ecx, edx
    jae .done
    movzx edx, byte [r13 + r9]
    movzx edx, byte [r14 + rdx]
    cmp edx, 1
    adc edx, 0
    mov r10d, r8d
    sub r10d, edx
    cmp r10d, ecx
    jle .done
    mov ecx, r10d
%if %2
    shl ecx, %2
%endif
    and eax, KEEP
    or eax, ecx
    mov [r12 + r9], al
    cmp r10d, 1
    jbe .done
    LOCAL_PUSH r9w
.done:
    ret

lt_local_add_%1:
.next:
    cmp ebx, ebp
    je .done
    movzx eax, bx
    movzx esi, word [rdi + rax * 2]
    inc ebx
    movzx r8d, byte [r12 + rsi]
    CHAN_GET r8d, %2
    cmp r8d, 1
    jbe .next
    mov eax, esi
    and eax, 15
    cmp eax, 15
    je .no_px
    lea r9d, [rsi + 1]
    call lt_local_relax_%1
.no_px:
    test esi, 15
    jz .no_mx
    lea r9d, [rsi - 1]
    call lt_local_relax_%1
.no_mx:
    mov eax, esi
    and eax, 0xF0
    cmp eax, 0xF0
    je .no_pz
    lea r9d, [rsi + 16]
    call lt_local_relax_%1
.no_pz:
    test esi, 0xF0
    jz .no_mz
    lea r9d, [rsi - 16]
    call lt_local_relax_%1
.no_mz:
    cmp esi, (WORLD_H - 1) << 8
    jae .no_py
    lea r9d, [rsi + 256]
    call lt_local_relax_%1
.no_py:
    cmp esi, 256
    jb .next
    lea r9d, [rsi - 256]
    call lt_local_relax_%1
    jmp .next
.done:
    ret
%undef KEEP
%endmacro

LT_LOCAL sky, 4
LT_LOCAL blk, 0

; Called on a WORKER thread for a freshly generated chunk buffer (rcx):
; fill CB_HMAP and CB_LIGHT from CB_BLOCKS. Thread safe (reads only shared
; tables, writes only the buffer and a scratch queue it reserves).
light_init_chunkbuf:
    PROC_BEGIN 16                        ; 0 scratch number, 4 top layer
    mov rsi, rcx
.reserve:
    mov eax, [lt_busy]
    not eax
    bsf eax, eax
    cmp eax, SCRATCH_N
    jb .claim
    pause
    jmp .reserve
.claim:
    lock bts dword [lt_busy], eax
    jc .reserve
    mov LV(0), eax
    imul eax, eax, SCRATCH_CELLS * 2
    lea rdi, [lt_scratch]
    add rdi, rax
    lea r12, [rsi + CB_LIGHT]
    lea r13, [rsi + CB_BLOCKS]
    lea r14, [blk_opacity]
    lea r15, [blk_emit]
    ; highest layer that is not all air
    mov ebp, WORLD_H - 1
.layer:
    mov eax, ebp
    shl eax, 8
    movdqu xmm0, [r13 + rax]
%assign lt_off 16
%rep 15
    movdqu xmm1, [r13 + rax + lt_off]
    por xmm0, xmm1
%assign lt_off lt_off + 16
%endrep
    ptest xmm0, xmm0
    jnz .found
    dec ebp
    jns .layer
.found:
    mov LV(4), ebp                       ; -1 if the chunk is empty
    ; everything above it is open sky
    lea eax, [rbp + 1]
    shl eax, 8
    movdqa xmm0, [lt_f0]
.fill:
    cmp eax, CHUNK_CELLS
    jae .filled
    movdqu [r12 + rax], xmm0
    add eax, 16
    jmp .fill
.filled:
    ; columns: height map, sky 15 down to it, emitters
    xor ecx, ecx
.column:
    mov edx, LV(4)                       ; y
    test edx, edx
    js .no_top
    mov eax, edx
    shl eax, 8
    or eax, ecx
.open:
    movzx r8d, byte [r13 + rax]
    cmp byte [r14 + r8], 0
    jne .covered
    movzx r9d, byte [r15 + r8]
    or r9d, 0xF0
    mov [r12 + rax], r9b
    sub eax, 256
    dec edx
    jns .open
.no_top:
    mov byte [rsi + CB_HMAP + rcx], 0
    jmp .column_done
.covered:
    lea r9d, [rdx + 1]
    mov [rsi + CB_HMAP + rcx], r9b
.below:
    movzx r8d, byte [r13 + rax]
    movzx r9d, byte [r15 + r8]
    mov [r12 + rax], r9b
    sub eax, 256
    jns .below
.column_done:
    inc ecx
    cmp ecx, 256
    jb .column
    ; sky seeds: open cells beside a column that is covered at their height
    xor ebx, ebx
    xor ebp, ebp
    xor ecx, ecx
.seed:
    movzx edx, byte [rsi + CB_HMAP + rcx] ; h
    cmp edx, WORLD_H
    jae .seed_next
    mov r8d, edx                         ; highest neighbour
%macro HMAX 1
    movzx eax, byte [rsi + CB_HMAP + rcx + %1]
    cmp r8d, eax
    cmovb r8d, eax
%endmacro
    mov eax, ecx
    and eax, 15
    cmp eax, 15
    je .s_px
    HMAX 1
.s_px:
    test ecx, 15
    jz .s_mx
    HMAX -1
.s_mx:
    cmp ecx, 240
    jae .s_pz
    HMAX 16
.s_pz:
    cmp ecx, 16
    jb .s_mz
    HMAX -16
.s_mz:
    mov eax, WORLD_H - 1
    cmp r8d, eax
    cmova r8d, eax
    mov r9d, edx
    shl r9d, 8
    or r9d, ecx
    shl r8d, 8
    or r8d, ecx
.seed_y:
    cmp r9d, r8d
    ja .seed_next
    LOCAL_PUSH r9w
    add r9d, 256
    jmp .seed_y
.seed_next:
    inc ecx
    cmp ecx, 256
    jb .seed
    call lt_local_add_sky
    ; block seeds: the cells holding block light now are the emitters
    xor ebx, ebx
    xor ebp, ebp
    mov ecx, LV(4)
    inc ecx
    shl ecx, 8                           ; cells up to the top layer
    xor edx, edx
    movdqa xmm1, [lt_0f]
    pxor xmm2, xmm2
.emit:
    cmp edx, ecx
    jae .emit_done
    movdqu xmm0, [r12 + rdx]
    pand xmm0, xmm1
    pcmpeqb xmm0, xmm2
    pmovmskb r8d, xmm0
    xor r8d, 0xFFFF
    jz .emit_next
.emit_bit:
    bsf r9d, r8d
    add r9d, edx
    LOCAL_PUSH r9w
    lea eax, [r8 - 1]
    and r8d, eax
    jnz .emit_bit
.emit_next:
    add edx, 16
    jmp .emit
.emit_done:
    call lt_local_add_blk
    mov eax, LV(0)
    lock btr dword [lt_busy], eax
    PROC_END

section .rdata
; dx, dy, dz of the cells that light a slab or farmland
lt_around:
    db 0, 1, 0,  1, 0, 0,  -1, 0, 0,  0, 0, 1,  0, 0, -1
