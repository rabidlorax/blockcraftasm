; Blockcraft ASM - tests of sky and block light. Owner: P02 LIGHT.
; Test structures are built at x/z offsets from the chunk corner (tx, tz)
; next to the player, high above the ground.
%include "testlib.inc"

%define TEST_SEED 12345

section .bss
alignb 16
lt_buf:     resb CHUNKBUF_SIZE
lt_tx:      resd 1
lt_tz:      resd 1
lt_ok:      resd 1
lt_nsky:    resd 1
lt_nblk:    resd 1

section .rdata
lt_s_got:   db "      wrong light at dx, got byte: ", 0
lt_s_bad:   db "      cells breaking the light rule: ", 0

section .text

; ---------------------------------------------------------------- helpers
; remember the corner of the player's chunk
lt_corner:
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    and eax, ~15
    mov [lt_tx], eax
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    and eax, ~15
    mov [lt_tz], eax
    ret

; world_set_raw of a box; rcx -> dd dx0, y0, dz0, dx1, y1, dz1, id
lt_fill:
    PROC_BEGIN
    mov rsi, rcx
    mov r13d, [rsi + 4]                  ; y
.y:
    mov r14d, [rsi + 8]                  ; dz
.z:
    mov r12d, [rsi]                      ; dx
.x:
    mov ecx, r12d
    add ecx, [lt_tx]
    mov edx, r13d
    mov r8d, r14d
    add r8d, [lt_tz]
    mov r9d, [rsi + 24]
    call world_set_raw
    inc r12d
    cmp r12d, [rsi + 12]
    jle .x
    inc r14d
    cmp r14d, [rsi + 20]
    jle .z
    inc r13d
    cmp r13d, [rsi + 16]
    jle .y
    PROC_END

%macro FILL 7                            ; dx0, y0, dz0, dx1, y1, dz1, id
    [section .rdata]
    %%box: dd %1, %2, %3, %4, %5, %6, %7
    __?SECT?__
    lea rcx, [%%box]
    call lt_fill
%endmacro

%macro RELIGHT 4                         ; dx0, dz0, dx1, dz1 (exclusive)
    mov ecx, [lt_tx]
    add ecx, %1
    mov edx, [lt_tz]
    add edx, %2
    mov r8d, [lt_tx]
    add r8d, %3
    mov r9d, [lt_tz]
    add r9d, %4
    call light_relight_area
%endmacro

%macro PUT 4                             ; dx, y, dz, id (as a player would)
    mov ecx, [lt_tx]
    add ecx, %1
    mov edx, %2
    mov r8d, [lt_tz]
    add r8d, %3
    mov r9d, %4
    call set_block
%endmacro

; ecx = dx, edx = y, r8d = dz, r9d = expected byte, r10d = mask of the
; channels to compare; clears lt_ok (and says where) if it differs
lt_expect:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, r9d
    mov r14d, r10d
    add ecx, [lt_tx]
    add r8d, [lt_tz]
    call get_light
    mov ebx, eax
    and eax, r14d
    cmp eax, r13d
    je .done
    mov dword [lt_ok], 0
    lea rcx, [lt_s_got]
    call t_print
    mov ecx, r12d
    call t_print_num
    lea rcx, [lt_s_got]
    call t_print
    mov ecx, ebx
    call t_print_num
.done:
    PROC_END

%macro EXPECT 5                          ; dx, y, dz, value, mask
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    mov r10d, %5
    call lt_expect
%endmacro
%macro SKY 4                             ; dx, y, dz, sky light 0..15
    EXPECT %1, %2, %3, (%4) << 4, 0xF0
%endmacro
%macro BLK 4                             ; dx, y, dz, block light 0..15
    EXPECT %1, %2, %3, %4, 0x0F
%endmacro
%macro BEGIN_CHECK 0
    mov dword [lt_ok], 1
%endmacro
%macro END_CHECK 1
    mov edx, [lt_ok]
    CHECK %1
%endmacro

; add the light of neighbour (ecx, edx, r8d) to lt_nsky / lt_nblk
lt_nb:
    PROC_BEGIN
    cmp edx, WORLD_H
    jl .inside
    mov dword [lt_nsky], 15              ; open sky above the world
    jmp .done
.inside:
    test edx, edx
    js .done
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    call world_is_loaded
    test eax, eax
    jz .done
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_light
    mov ecx, eax
    shr ecx, 4
    cmp ecx, [lt_nsky]
    jbe .sky_ok
    mov [lt_nsky], ecx
.sky_ok:
    and eax, 15
    cmp eax, [lt_nblk]
    jbe .done
    mov [lt_nblk], eax
.done:
    PROC_END

; eax = cells of all loaded chunks that break the light rule (plus wrong
; height map columns), worked out independently of light.asm
lt_verify:
    PROC_BEGIN 16                        ; 0 height, 4 slot count, 8 expected
    xor r15d, r15d                       ; bad
    lea rbx, [chunk_slots]
    mov dword LV(4), 0
.slot:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .next_slot
    xor edi, edi                         ; column z << 4 | x
.column:
    mov r12d, edi
    and r12d, 15
    mov eax, [rbx + CS_CX]
    shl eax, 4
    add r12d, eax                        ; x
    mov r13d, edi
    shr r13d, 4
    mov eax, [rbx + CS_CZ]
    shl eax, 4
    add r13d, eax                        ; z
    mov r14d, WORLD_H - 1
.height:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call get_block
    lea rcx, [blk_opacity]
    cmp byte [rcx + rax], 0
    jne .found
    dec r14d
    jns .height
.found:
    inc r14d
    mov LV(0), r14d
    mov ecx, r12d
    mov r8d, r13d
    call world_hmap_get
    cmp eax, LV(0)
    je .hmap_ok
    inc r15d
.hmap_ok:
    mov r14d, WORLD_H - 1                ; y
.cell:
    mov dword [lt_nsky], 0
    mov dword [lt_nblk], 0
    xor esi, esi
.side:
    lea rax, [neighbour_offsets]
    movsx ecx, byte [rax + rsi * 4]
    add ecx, r12d
    movsx edx, byte [rax + rsi * 4 + 1]
    add edx, r14d
    movsx r8d, byte [rax + rsi * 4 + 2]
    add r8d, r13d
    call lt_nb
    inc esi
    cmp esi, 6
    jb .side
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call get_block
    mov esi, eax                         ; id
    lea rcx, [blk_opacity]
    movzx eax, byte [rcx + rsi]
    test eax, eax
    jnz .att
    mov eax, 1
.att:
    mov ecx, [lt_nsky]
    sub ecx, eax
    jns .sky_pos
    xor ecx, ecx
.sky_pos:
    cmp r14d, LV(0)
    jl .covered
    mov ecx, 15
.covered:
    mov edx, [lt_nblk]
    sub edx, eax
    jns .blk_pos
    xor edx, edx
.blk_pos:
    lea rax, [blk_emit]
    movzx eax, byte [rax + rsi]
    cmp edx, eax
    jae .emit_done
    mov edx, eax
.emit_done:
    shl ecx, 4
    or ecx, edx
    mov LV(8), ecx
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call get_light
    cmp eax, LV(8)
    je .cell_ok
    inc r15d
.cell_ok:
    dec r14d
    jns .cell
    inc edi
    cmp edi, 256
    jb .column
.next_slot:
    add rbx, CSLOT_SIZE
    inc dword LV(4)
    cmp dword LV(4), WCHUNKS * WCHUNKS
    jb .slot
    mov eax, r15d
    PROC_END

; check that every loaded cell is right
%macro CHECK_ALL 1
    call lt_verify
    mov ebx, eax
    test eax, eax
    jz %%good
    lea rcx, [lt_s_bad]
    call t_print
    mov ecx, ebx
    call t_print_num
%%good:
    xor edx, edx
    test ebx, ebx
    sete dl
    CHECK %1
%endmacro

; eax = sum of the light bytes of the box rcx -> dd dx0,y0,dz0,dx1,y1,dz1
lt_sum:
    PROC_BEGIN
    mov rsi, rcx
    xor ebx, ebx
    mov r13d, [rsi + 4]
.y:
    mov r14d, [rsi + 8]
.z:
    mov r12d, [rsi]
.x:
    mov ecx, r12d
    add ecx, [lt_tx]
    mov edx, r13d
    mov r8d, r14d
    add r8d, [lt_tz]
    call get_light
    add ebx, eax
    inc r12d
    cmp r12d, [rsi + 12]
    jle .x
    inc r14d
    cmp r14d, [rsi + 20]
    jle .z
    inc r13d
    cmp r13d, [rsi + 16]
    jle .y
    mov eax, ebx
    PROC_END

; a sealed stone room: inside dx 0..20, y 101..106, dz -2..2
lt_room:
    PROC_BEGIN
    FILL -2, 98, -5, 22, 110, 5, B_STONE
    FILL 0, 101, -2, 20, 106, 2, B_AIR
    RELIGHT -2, -5, 23, 6
    PROC_END

section .rdata
lt_room_box: dd 0, 101, -2, 20, 106, 2

section .text

; ---------------------------------------------------------------- tests
TEST test_light_torch, "light: torch in a sealed room"
test_light_torch:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    call lt_corner
    call lt_room
    lea rcx, [lt_room_box]
    call lt_sum
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "a sealed room is dark (sky and block light 0)"
    PUT 14, 101, 0, B_TORCH
    BEGIN_CHECK
    BLK 14, 101, 0, 14
    BLK 15, 101, 0, 13
    BLK 13, 101, 0, 13
    BLK 14, 102, 0, 13
    BLK 14, 101, 1, 13
    BLK 13, 101, 1, 12
    SKY 14, 101, 0, 0
    END_CHECK "a torch lights 14 at itself and 13 one block away"
    BEGIN_CHECK
    BLK 16, 101, 0, 12                   ; the next chunk
    BLK 20, 101, 0, 8
    BLK 1, 101, 0, 1
    BLK 0, 101, 0, 0
    BLK 14, 101, 3, 0                    ; inside the wall
    BLK 14, 101, 6, 0                    ; beyond it
    END_CHECK "its light crosses the chunk border and stops in walls"
    CHECK_ALL "every cell is right with the torch"
    PUT 14, 101, 0, B_AIR
    lea rcx, [lt_room_box]
    call lt_sum
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "removing the torch darkens the whole room again"
    ; two lights: removing one keeps the other's
    PUT 6, 101, 0, B_TORCH
    PUT 12, 101, 0, B_TORCH
    PUT 6, 101, 0, B_AIR
    BEGIN_CHECK
    BLK 12, 101, 0, 14
    BLK 9, 101, 0, 11
    BLK 6, 101, 0, 8
    BLK 0, 101, 0, 2
    END_CHECK "removing one of two torches leaves the other's light"
    ; a block in the way
    PUT 14, 101, 0, B_STONE
    PUT 14, 101, 0, B_AIR
    CHECK_ALL "placing and breaking a block in the light leaves it right"
    PROC_END

TEST test_light_overhang, "light: sky under an overhang"
test_light_overhang:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    call lt_corner
    ; open air with a floor, then a tunnel open towards -x
    FILL -8, 95, -4, 24, 127, 4, B_AIR
    FILL -8, 99, -4, 24, 99, 4, B_STONE
    FILL 0, 100, -2, 20, 103, 2, B_STONE
    FILL 0, 100, -1, 19, 102, 1, B_AIR
    RELIGHT -8, -4, 25, 5
    BEGIN_CHECK
    SKY -1, 101, 0, 15
    SKY 0, 101, 0, 14
    SKY 1, 101, 0, 13
    SKY 5, 101, 0, 9
    SKY 13, 101, 0, 1
    SKY 14, 101, 0, 0
    SKY 19, 101, 0, 0
    SKY 5, 104, 0, 15                    ; on top of the roof
    END_CHECK "sky light spreads under an overhang, one less per block"
    PUT 10, 103, 0, B_AIR
    BEGIN_CHECK
    SKY 10, 101, 0, 15
    SKY 9, 101, 0, 14
    SKY 11, 101, 0, 14
    SKY 12, 101, 0, 13
    SKY 19, 101, 0, 6
    SKY 10, 101, 1, 14
    END_CHECK "breaking a roof block lets the sky in"
    PUT 10, 103, 0, B_STONE
    BEGIN_CHECK
    SKY 10, 101, 0, 4
    SKY 11, 101, 0, 3
    SKY 9, 101, 0, 5
    SKY 19, 101, 0, 0
    END_CHECK "closing the roof takes that light away again"
    CHECK_ALL "every cell is right under the overhang"
    ; a wide roof high in the air shades everything below it, and back
    mov ebx, -6
.roof_x:
    mov esi, -4
.roof_z:
    PUT ebx, 120, esi, B_STONE
    inc esi
    cmp esi, 4
    jle .roof_z
    inc ebx
    cmp ebx, 6
    jle .roof_x
    BEGIN_CHECK
    SKY 0, 119, 0, 10                    ; 5 steps in from the open edge
    END_CHECK "a roof built block by block shades the middle"
    CHECK_ALL "every cell is right under the new roof"
    mov ebx, -6
.unroof_x:
    mov esi, -4
.unroof_z:
    PUT ebx, 120, esi, B_AIR
    inc esi
    cmp esi, 4
    jle .unroof_z
    inc ebx
    cmp ebx, 6
    jle .unroof_x
    BEGIN_CHECK
    SKY 0, 119, 0, 15
    SKY 0, 100, -3, 15
    SKY 0, 101, 0, 14
    END_CHECK "breaking the roof brings the open sky back"
    CHECK_ALL "every cell is right after the roof is gone"
    PROC_END

TEST test_light_opacity, "light: opacity and emitters"
test_light_opacity:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    call lt_corner
    FILL 0, 95, 0, 16, 127, 10, B_AIR
    FILL 2, 94, 2, 12, 110, 8, B_STONE
    FILL 4, 100, 4, 4, 110, 4, B_WATER
    FILL 8, 100, 4, 8, 109, 4, B_AIR
    FILL 8, 110, 4, 8, 110, 4, B_LEAVES
    FILL 10, 100, 4, 10, 109, 4, B_AIR
    FILL 10, 110, 4, 10, 110, 4, B_GLASS
    ; three sealed tunnels
    FILL 3, 96, 6, 5, 96, 6, B_AIR
    FILL 7, 96, 6, 9, 96, 6, B_AIR
    FILL 3, 98, 6, 5, 98, 6, B_AIR
    FILL 7, 98, 6, 9, 98, 6, B_AIR
    RELIGHT 0, 0, 17, 11
    BEGIN_CHECK
    SKY 4, 110, 4, 12
    SKY 4, 109, 4, 9
    SKY 4, 108, 4, 6
    SKY 4, 107, 4, 3
    SKY 4, 106, 4, 0
    SKY 8, 110, 4, 14
    SKY 8, 109, 4, 13
    SKY 8, 105, 4, 9
    SKY 10, 110, 4, 15
    SKY 10, 100, 4, 15
    END_CHECK "water takes 3 light per block, leaves 1, glass none"
    PUT 3, 96, 6, B_LAVA
    PUT 7, 96, 6, B_FURNACE_LIT
    PUT 3, 98, 6, B_MUSH_BROWN
    PUT 7, 98, 6, B_FIRE
    BEGIN_CHECK
    BLK 3, 96, 6, 15
    BLK 4, 96, 6, 14
    BLK 7, 96, 6, 13
    BLK 8, 96, 6, 12
    BLK 3, 98, 6, 1
    BLK 4, 98, 6, 0
    BLK 7, 98, 6, 15
    BLK 9, 98, 6, 13
    END_CHECK "lava and fire 15, lit furnace 13, brown mushroom 1"
    PUT 3, 96, 6, B_STONE
    PUT 7, 96, 6, B_FURNACE
    BEGIN_CHECK
    BLK 3, 96, 6, 0
    BLK 4, 96, 6, 0
    BLK 8, 96, 6, 0
    END_CHECK "an emitter that stops glowing takes its light with it"
    CHECK_ALL "every cell is right around water, leaves and emitters"
    ; light_level_at: night, and a slab takes its neighbours' light
    mov dword [sky_darken], 11
    mov ecx, [lt_tx]
    add ecx, 10
    mov edx, 105
    mov r8d, [lt_tz]
    add r8d, 4
    call light_level_at
    mov dword [sky_darken], 0
    xor edx, edx
    cmp eax, 4
    sete dl
    CHECK "open sky gives light 4 at night"
    PUT 10, 105, 4, B_SLAB
    mov ecx, [lt_tx]
    add ecx, 10
    mov edx, 105
    mov r8d, [lt_tz]
    add r8d, 4
    call light_level_at
    mov ebx, eax
    mov ecx, [lt_tx]
    add ecx, 10
    mov edx, 105
    mov r8d, [lt_tz]
    add r8d, 4
    WINDEX eax, ecx, edx, r8d, r9d
    mov edx, eax
    call light_neighbor_max
    xor edx, edx
    cmp ebx, 15
    jne .slab_done
    cmp eax, 0xF0
    sete dl
.slab_done:
    CHECK "a slab is lit by the brightest cell above or beside it"
    PROC_END

TEST test_light_random, "light: random edits"
test_light_random:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    call lt_corner
    ; edits around a chunk corner, through the ground and caves
    mov ebx, 2500
.edit:
    call rng_next
    mov r12d, eax
    and r12d, 31
    sub r12d, 16                         ; dx
    call rng_next
    mov r13d, eax
    and r13d, 31
    sub r13d, 16                         ; dz
    call rng_next
    mov r14d, eax
    and r14d, 31
    add r14d, 52                         ; y 52..83
    test ebx, 15
    jnz .low
    add r14d, 30                         ; now and then high in the air
.low:
    call rng_next
    and eax, 15
    lea rcx, [lt_palette]
    movzx r9d, byte [rcx + rax]
    mov ecx, r12d
    add ecx, [lt_tx]
    mov edx, r14d
    mov r8d, r13d
    add r8d, [lt_tz]
    call world_set
    dec ebx
    jnz .edit
    CHECK_ALL "after 2500 random edits every cell is right"
    PROC_END

TEST test_light_stream, "light: generation, stale light and reloading"
test_light_stream:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    CHECK_ALL "generated and populated chunks are right, borders too"
    ; light that nothing supports (as a stale chunk file would hold)
    call lt_corner
    call lt_room
    mov ecx, [lt_tx]
    add ecx, 15
    mov edx, 103
    mov r8d, [lt_tz]
    mov r9d, 0xDC
    call set_light
    mov ecx, [lt_tx]
    add ecx, 16
    mov edx, 103
    mov r8d, [lt_tz]
    mov r9d, 0xCB
    call set_light
    call lt_verify
    xor edx, edx
    cmp eax, 1
    setge dl
    CHECK "the checker notices light that nothing supports"
    mov ecx, [lt_tx]
    sar ecx, CHUNK_BITS
    mov edx, [lt_tz]
    sar edx, CHUNK_BITS
    call light_chunk_loaded
    lea rcx, [lt_room_box]
    call lt_sum
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "stale light of a loaded chunk is cleared, across the border too"
    ; save, unload and load again
    mov dword [load_radius], 2
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call game_open_world
    mov dword [captured], 1
    call lt_corner
    call lt_room
    PUT 15, 101, 0, B_TORCH
    mov ecx, 400
    call lt_walk
    mov ecx, [lt_tx]
    mov r8d, [lt_tz]
    call world_is_loaded
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "the lit room is unloaded when the player is far away"
    mov ecx, -400
    call lt_walk
    BEGIN_CHECK
    BLK 15, 101, 0, 14
    BLK 16, 101, 0, 13
    BLK 17, 101, 0, 12
    BLK 8, 101, 0, 7
    SKY 16, 101, 0, 0
    END_CHECK "the torch light is back after reloading"
    CHECK_ALL "every cell is right after reloading"
    call save_disable
    xor ecx, ecx
    call save_delete_world
    PROC_END

; light spills across chunk borders; it must go when its chunk does
TEST test_light_evict, "light: nothing stays behind from an unloaded chunk"
test_light_evict:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    mov ecx, 80
    call lt_walk
    CHECK_ALL "after walking on, no chunk keeps light of an unloaded one"
    call player_spawn                    ; the beach: a long jump
    call chunks_load_sync
    CHECK_ALL "nor after the jump to the beach"
    PROC_END

; move the player ecx blocks along +x and stream until loaded
lt_walk:
    PROC_BEGIN
    cvtsi2ss xmm0, ecx
    addss xmm0, [player_x]
    movss [player_x], xmm0
    mov dword [player_y], __float32__(120.0)
    call chunks_load_sync
    PROC_END

TEST test_light_chunkbuf, "light: a chunk lit on a worker"
test_light_chunkbuf:
    PROC_BEGIN
    mov dword [world_seed], TEST_SEED
    lea rcx, [lt_buf]
    mov edx, 3
    mov r8d, -2
    call gen_chunk
    ; add emitters, water, leaves and open shafts all over the chunk
    mov ebx, 600
.add:
    call rng_next
    mov r12d, eax
    and r12d, 32767                      ; cell
    mov r13d, eax
    shr r13d, 16
    and r13d, 15
    lea rcx, [lt_palette]
    movzx eax, byte [rcx + r13]
    lea rcx, [lt_buf]
    mov [rcx + CB_BLOCKS + r12], al
    dec ebx
    jnz .add
    lea rcx, [lt_buf]
    call light_init_chunkbuf
    ; check every cell against its own chunk
    lea rsi, [lt_buf]
    lea r12, [blk_opacity]
    lea r13, [blk_emit]
    xor r15d, r15d                       ; bad
    xor ebx, ebx                         ; cell y<<8 | z<<4 | x
.cell:
    xor r8d, r8d                         ; max sky
    xor r9d, r9d                         ; max block
%macro LOOK 1                            ; light byte of cell ebx + %1
    movzx eax, byte [rsi + CB_LIGHT + rbx + (%1)]
    mov ecx, eax
    shr ecx, 4
    cmp r8d, ecx
    cmovb r8d, ecx
    and eax, 15
    cmp r9d, eax
    cmovb r9d, eax
%endmacro
    mov eax, ebx
    and eax, 15
    jz .no_mx
    LOOK -1
.no_mx:
    mov eax, ebx
    and eax, 15
    cmp eax, 15
    je .no_px
    LOOK 1
.no_px:
    test ebx, 0xF0
    jz .no_mz
    LOOK -16
.no_mz:
    mov eax, ebx
    and eax, 0xF0
    cmp eax, 0xF0
    je .no_pz
    LOOK 16
.no_pz:
    cmp ebx, 256
    jb .no_my
    LOOK -256
.no_my:
    cmp ebx, CHUNK_CELLS - 256
    jae .top
    LOOK 256
    jmp .sides_done
.top:
    mov r8d, 15
.sides_done:
    movzx edi, byte [rsi + CB_BLOCKS + rbx]
    movzx eax, byte [r12 + rdi]
    cmp eax, 1
    adc eax, 0
    sub r8d, eax
    jns .sky_pos
    xor r8d, r8d
.sky_pos:
    sub r9d, eax
    jns .blk_pos
    xor r9d, r9d
.blk_pos:
    movzx eax, byte [r13 + rdi]
    cmp r9d, eax
    cmovb r9d, eax
    mov eax, ebx
    and eax, 255
    movzx eax, byte [rsi + CB_HMAP + rax]
    mov ecx, ebx
    shr ecx, 8
    cmp ecx, eax
    jb .covered
    mov r8d, 15
    jmp .compare
.covered:
    ; the height map must stand on a block that stops light
    inc ecx
    cmp ecx, eax
    jne .compare
    test dil, dil
    jz .wrong
    cmp byte [r12 + rdi], 0
    je .wrong
.compare:
    shl r8d, 4
    or r8d, r9d
    cmp r8b, [rsi + CB_LIGHT + rbx]
    je .next
.wrong:
    inc r15d
.next:
    inc ebx
    cmp ebx, CHUNK_CELLS
    jb .cell
    xor edx, edx
    test r15d, r15d
    sete dl
    CHECK "light_init_chunkbuf obeys the light rule in every cell"
    PROC_END

section .rdata
lt_palette:
    db B_AIR, B_AIR, B_AIR, B_AIR, B_STONE, B_STONE, B_STONE, B_GLASS
    db B_WATER, B_LEAVES, B_TORCH, B_LAVA, B_MUSH_BROWN, B_SLAB, B_PLANKS, B_AIR
