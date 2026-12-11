; Blockcraft ASM - tests of the block entities: furnace, chests, signs, files.
; Owner: P15 TILEENTS.
%include "testlib.inc"

%define TEST_SEED 12345
%define TY        118                    ; open sky, above any hill
%define STK(id, count) ((id) | ((count) << 16))

; ecx, edx, r8d = the test cell (dx, dy, dz) away from the base
%macro AT 3
    mov ecx, [tt_x]
    add ecx, %1
    mov edx, TY + (%2)
    mov r8d, [tt_z]
    add r8d, %3
%endmacro

%macro PUT 4                             ; dx, dy, dz, id | data << 8
    AT %1, %2, %3
    mov r9d, %4
    call set_block
%endmacro

; inv_set stack at address %1
%macro FILL 4                            ; address, id, count, damage
    lea rcx, [%1]
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call inv_set
%endmacro

; and the running flag in edi with "dword at address == value"
%macro EXPECT 2
    cmp dword [%1], %2
    sete al
    movzx eax, al
    and edi, eax
%endmacro
%macro EXPECT_W 2
    cmp word [%1], %2
    sete al
    movzx eax, al
    and edi, eax
%endmacro

; and edi with "block (dx, dy, dz) is id"
%macro EXPECT_BLOCK 4
    AT %1, %2, %3
    call get_block
    cmp eax, %4
    sete al
    movzx eax, al
    and edi, eax
%endmacro

%macro BEGIN_CHECK 0
    mov edi, 1
%endmacro
%macro END_CHECK 1
    mov edx, edi
    CHECK %1
%endmacro

; call callback field %5 of block id %4 for cell (dx, dy, dz); r9d is set before
%macro CALLBACK 5
    AT %1, %2, %3
    mov eax, %4
    BLK_ROW rax, rax
    mov rax, [rax + %5]
    call rax
%endmacro

section .rdata
align 4
; id, ticks it burns
tt_fuels:
    dd I_STICK, 80,  B_PLANKS, 240,  I_COAL, 1280,  B_LOG, 240,  B_CHEST, 240
    dd B_BOOKSHELF, 240,  B_WORKBENCH, 240,  B_SAPLING, 0,  B_LADDER, 0
    dd I_DOOR, 0,  I_SIGN, 0,  I_LAVA_BUCKET, 0,  I_WOOD_PICK, 0,  I_BOWL, 0
    dd B_COBBLE, 0,  0, 0
tt_fuels_end:

tt_sign_rows:
    db "Hello", 0
    times 16 - 6 db 0
    db "Blockcraft", 0
    times 16 - 11 db 0
    times 16 db 0
    db "0123456789abcdef"                ; no terminator: cut to 15
tt_row1:    db "Hello", 0
tt_row2:    db "Blockcraft", 0
tt_row3:    db 0
tt_row4:    db "0123456789abcde", 0

section .bss
alignb 16
tt_ent:         resb ENT_SIZE            ; what the recorder "spawns"
tt_x:           resd 1
tt_z:           resd 1
tt_drops:       resd 1
tt_drop_id:     resd 16
tt_drop_count:  resd 16
tt_drop_dmg:    resd 16
tt_drop_pos:    resd 3                   ; of the last drop
tt_opens:       resd 3                   ; chest, furnace, sign screens
alignb 8
tt_saved:       resq 4

section .text

; ---------------------------------------------------------------- helpers
tt_rec_spawn:
    mov eax, [tt_drops]
    cmp eax, 16
    jae .full
    lea r9, [tt_drop_id]
    mov [r9 + rax * 4], ecx
    lea r9, [tt_drop_count]
    mov [r9 + rax * 4], edx
    lea r9, [tt_drop_dmg]
    mov [r9 + rax * 4], r8d
    inc dword [tt_drops]
    mov eax, [itement_pos]
    mov [tt_drop_pos], eax
    mov eax, [itement_pos + 4]
    mov [tt_drop_pos + 4], eax
    mov eax, [itement_pos + 8]
    mov [tt_drop_pos + 8], eax
    lea rax, [tt_ent]
    ret
.full:
    xor eax, eax
    ret

tt_open_chest:
    inc dword [tt_opens]
    ret
tt_open_furnace:
    inc dword [tt_opens + 4]
    ret
tt_open_sign:
    inc dword [tt_opens + 8]
    ret

; record drops and screen openings instead of making them
tt_hook:
    mov rax, [tileents_spawn_fn]
    mov [tt_saved], rax
    mov rax, [tileents_chest_open_fn]
    mov [tt_saved + 8], rax
    mov rax, [tileents_furnace_open_fn]
    mov [tt_saved + 16], rax
    mov rax, [tileents_sign_open_fn]
    mov [tt_saved + 24], rax
    lea rax, [tt_rec_spawn]
    mov [tileents_spawn_fn], rax
    lea rax, [tt_open_chest]
    mov [tileents_chest_open_fn], rax
    lea rax, [tt_open_furnace]
    mov [tileents_furnace_open_fn], rax
    lea rax, [tt_open_sign]
    mov [tileents_sign_open_fn], rax
    xor eax, eax
    mov [tt_drops], eax
    mov [tt_opens], eax
    mov [tt_opens + 4], eax
    mov [tt_opens + 8], eax
    ret

tt_unhook:
    mov rax, [tt_saved]
    mov [tileents_spawn_fn], rax
    mov rax, [tt_saved + 8]
    mov [tileents_chest_open_fn], rax
    mov rax, [tt_saved + 16]
    mov [tileents_furnace_open_fn], rax
    mov rax, [tt_saved + 24]
    mov [tileents_sign_open_fn], rax
    ret

; base cell = start of the player's chunk + (ecx, ecx)
tt_base:
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_x]
    and eax, -16
    add eax, ecx
    mov [tt_x], eax
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si eax, xmm0
    add eax, [world_origin_z]
    and eax, -16
    add eax, 4
    mov [tt_z], eax
    ret

; fresh world with the recorders installed
tt_setup:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    mov ecx, 2
    call tt_base
    call tt_hook
    PROC_END

; run ecx game ticks
tt_ticks:
    PROC_BEGIN
    mov ebx, ecx
.tick:
    call game_tick
    dec ebx
    jnz .tick
    PROC_END

; ---------------------------------------------------------------- furnace
TEST tt_furnace_time, "tileents: a furnace smelts one item every 8 seconds"
tt_furnace_time:
    PROC_BEGIN
    call tt_setup
    PUT 0, 0, 0, B_FURNACE | 3 << 8
    AT 0, 0, 0
    call tileents_furnace
    mov rbx, rax
    BEGIN_CHECK
    test rbx, rbx
    setnz al
    movzx eax, al
    and edi, eax
    EXPECT_W tileents_count, 1
    END_CHECK "a placed furnace has an empty block entity"
    FILL rbx + 0, B_COBBLE, 2, 0
    FILL rbx + 8, I_COAL, 1, 0
    mov ecx, 1
    call tt_ticks
    BEGIN_CHECK
    EXPECT_BLOCK 0, 0, 0, B_FURNACE_LIT
    AT 0, 0, 0
    call get_data
    cmp eax, 3
    sete al
    movzx eax, al
    and edi, eax
    EXPECT rbx + 8, 0
    EXPECT_W rbx + 24, 1280
    END_CHECK "fuel is taken and the furnace lights, facing unchanged"
    mov ecx, 158
    call tt_ticks
    BEGIN_CHECK
    EXPECT rbx + 16, 0
    EXPECT_W rbx + 28, 159
    AT 0, 0, 0
    call tileents_furnace
    mov rcx, rax
    mov edx, 24
    mov r8d, 14
    call tileents_furnace_gauges
    cmp eax, 23
    sete al
    movzx eax, al
    and edi, eax
    cmp edx, 12                      ; (1280 - 158) * 14 / 1280
    sete al
    movzx eax, al
    and edi, eax
    END_CHECK "after 159 ticks nothing has come out yet"
    mov ecx, 1
    call tt_ticks
    BEGIN_CHECK
    EXPECT rbx + 16, STK(B_STONE, 1)
    EXPECT rbx + 0, STK(B_COBBLE, 1)
    END_CHECK "the 160th tick makes one stone"
    mov ecx, 160
    call tt_ticks
    BEGIN_CHECK
    EXPECT rbx + 16, STK(B_STONE, 2)
    EXPECT rbx + 0, 0
    EXPECT_W rbx + 28, 0
    END_CHECK "the second item takes 160 more"
    mov ecx, 1280 - 320
    call tt_ticks
    BEGIN_CHECK
    EXPECT_BLOCK 0, 0, 0, B_FURNACE_LIT
    mov ecx, 1
    call tt_ticks
    EXPECT_BLOCK 0, 0, 0, B_FURNACE
    EXPECT rbx + 16, STK(B_STONE, 2)
    EXPECT tt_drops, 0
    EXPECT tileents_count, 1
    END_CHECK "coal burns 1280 ticks, then it goes dark and keeps its contents"
    CALLBACK 0, 0, 0, B_FURNACE, BR_USE
    BEGIN_CHECK
    cmp eax, 1
    sete al
    movzx eax, al
    and edi, eax
    EXPECT tt_opens + 4, 1
    END_CHECK "using a furnace asks for its screen"
    call tt_unhook
    PROC_END

TEST tt_fuel_values, "tileents: fuel values and what a furnace refuses"
tt_fuel_values:
    PROC_BEGIN
    BEGIN_CHECK
    lea rsi, [tt_fuels]
.fuel:
    lea rax, [tt_fuels_end - 8]
    cmp rsi, rax
    jae .fuels_done
    mov ecx, [rsi]
    call smelt_fuel_ticks
    cmp eax, [rsi + 4]
    sete al
    movzx eax, al
    and edi, eax
    add rsi, 8
    jmp .fuel
.fuels_done:
    END_CHECK "stick half an item, wood 1.5, coal 8, nothing else burns"
    call tt_setup
    ; five furnaces: planks, coal, stick, nothing to smelt, output full
    PUT 0, 0, 0, B_FURNACE
    PUT 2, 0, 0, B_FURNACE
    PUT 4, 0, 0, B_FURNACE
    PUT 6, 0, 0, B_FURNACE
    PUT 8, 0, 0, B_FURNACE
    AT 0, 0, 0
    call tileents_furnace
    mov rbx, rax
    AT 2, 0, 0
    call tileents_furnace
    mov rsi, rax
    AT 4, 0, 0
    call tileents_furnace
    mov r12, rax
    AT 6, 0, 0
    call tileents_furnace
    mov r13, rax
    AT 8, 0, 0
    call tileents_furnace
    mov r14, rax
    FILL rbx + 0, B_SAND, 9, 0
    FILL rbx + 8, B_PLANKS, 1, 0
    FILL rsi + 0, B_SAND, 9, 0
    FILL rsi + 8, I_COAL, 1, 0
    FILL r12 + 0, B_COBBLE, 1, 0
    FILL r12 + 8, I_STICK, 1, 0
    FILL r13 + 0, B_DIRT, 1, 0
    FILL r13 + 8, I_COAL, 1, 0
    FILL r14 + 0, I_PORK_RAW, 1, 0
    FILL r14 + 8, I_COAL, 1, 0
    FILL r14 + 16, I_PORK_COOKED, 1, 0
    mov ecx, 81
    call tt_ticks
    BEGIN_CHECK
    EXPECT_BLOCK 4, 0, 0, B_FURNACE
    EXPECT r12 + 0, STK(B_COBBLE, 1)
    EXPECT r12 + 8, 0
    EXPECT r12 + 16, 0
    EXPECT_W r12 + 28, 0
    END_CHECK "one stick goes out half way and the progress is lost"
    mov ecx, 240 - 81
    call tt_ticks
    BEGIN_CHECK
    EXPECT_BLOCK 0, 0, 0, B_FURNACE_LIT
    mov ecx, 1
    call tt_ticks
    EXPECT_BLOCK 0, 0, 0, B_FURNACE
    EXPECT rbx + 16, STK(B_GLASS, 1)
    EXPECT rbx + 0, STK(B_SAND, 8)
    END_CHECK "one planks smelts one item and burns out at 240 ticks"
    mov ecx, 1281 - 241
    call tt_ticks
    BEGIN_CHECK
    EXPECT rsi + 16, STK(B_GLASS, 8)
    EXPECT rsi + 0, STK(B_SAND, 1)
    END_CHECK "one coal smelts exactly eight"
    BEGIN_CHECK
    EXPECT r13 + 8, STK(I_COAL, 1)
    EXPECT r13 + 0, STK(B_DIRT, 1)
    EXPECT r14 + 8, STK(I_COAL, 1)
    EXPECT r14 + 0, STK(I_PORK_RAW, 1)
    EXPECT_BLOCK 6, 0, 0, B_FURNACE
    EXPECT_BLOCK 8, 0, 0, B_FURNACE
    END_CHECK "no fuel is used without a recipe or room for the result"
    call tt_unhook
    PROC_END

; ---------------------------------------------------------------- chests
TEST tt_chest_pairs, "tileents: large chest pairing"
tt_chest_pairs:
    PROC_BEGIN
    call tt_setup
    PUT 0, 0, 0, B_CHEST
    AT 0, 0, 0
    call tileents_chest
    mov rbx, rax                     ; the single chest's stacks
    mov rsi, rdx
    BEGIN_CHECK
    test rbx, rbx
    setnz al
    movzx eax, al
    and edi, eax
    test rsi, rsi
    setz al
    movzx eax, al
    and edi, eax
    CALLBACK 1, 0, 0, B_CHEST, BR_CANPLACE
    and edi, eax
    END_CHECK "a single chest has 27 slots and may get a second half"
    PUT 1, 0, 0, B_CHEST
    AT 0, 0, 0
    call tileents_chest
    mov r12, rax
    mov r13, rdx
    AT 1, 0, 0
    call tileents_chest
    BEGIN_CHECK
    cmp rax, r12
    sete al
    movzx eax, al
    and edi, eax
    cmp rdx, r13
    sete al
    movzx eax, al
    and edi, eax
    cmp r12, rbx                     ; the western half comes first
    sete al
    movzx eax, al
    and edi, eax
    test r13, r13
    setnz al
    movzx eax, al
    and edi, eax
    cmp r13, r12
    setne al
    movzx eax, al
    and edi, eax
    AT 0, 0, 0
    call tileents_chest_partner
    cmp eax, 5
    sete al
    movzx eax, al
    and edi, eax
    AT 1, 0, 0
    call tileents_chest_partner
    cmp eax, 4
    sete al
    movzx eax, al
    and edi, eax
    END_CHECK "two side by side give the same 54 slots from either half"
    ; no third chest anywhere against the pair
    BEGIN_CHECK
    CALLBACK 2, 0, 0, B_CHEST, BR_CANPLACE
    xor eax, 1
    and edi, eax
    CALLBACK -1, 0, 0, B_CHEST, BR_CANPLACE
    xor eax, 1
    and edi, eax
    CALLBACK 0, 0, 1, B_CHEST, BR_CANPLACE
    xor eax, 1
    and edi, eax
    CALLBACK 1, 0, -1, B_CHEST, BR_CANPLACE
    xor eax, 1
    and edi, eax
    PUT 0, 0, 5, B_CHEST
    PUT 2, 0, 5, B_CHEST
    CALLBACK 1, 0, 5, B_CHEST, BR_CANPLACE
    xor eax, 1
    and edi, eax
    END_CHECK "no triple chests"
    ; a north-south pair, the southern half placed first
    PUT 6, 0, 2, B_CHEST
    AT 6, 0, 2
    call tileents_chest
    mov r14, rax
    PUT 6, 0, 1, B_CHEST
    AT 6, 0, 2
    call tileents_chest
    BEGIN_CHECK
    cmp rdx, r14
    sete al
    movzx eax, al
    and edi, eax
    cmp rax, r14
    setne al
    movzx eax, al
    and edi, eax
    END_CHECK "the northern half of a pair comes first"
    CALLBACK 1, 0, 0, B_CHEST, BR_USE
    BEGIN_CHECK
    cmp eax, 1
    sete al
    movzx eax, al
    and edi, eax
    EXPECT tt_opens, 1
    PUT 0, 1, 0, B_STONE             ; on the other half
    CALLBACK 1, 0, 0, B_CHEST, BR_USE
    cmp eax, 1
    sete al
    movzx eax, al
    and edi, eax
    EXPECT tt_opens, 1
    PUT 0, 1, 0, B_GLASS
    CALLBACK 1, 0, 0, B_CHEST, BR_USE
    EXPECT tt_opens, 2
    END_CHECK "a chest opens unless a full block lies on either half"
    call tt_unhook
    PROC_END

; ---------------------------------------------------------------- breaking
TEST tt_spill_sign, "tileents: breaking spills the contents; signs need support"
tt_spill_sign:
    PROC_BEGIN
    call tt_setup
    PUT 0, 0, 0, B_CHEST
    AT 0, 0, 0
    call tileents_chest
    mov rbx, rax
    FILL rbx + 0, B_STONE, 64, 0
    FILL rbx + 13 * 8, I_IRON_PICK, 1, 7
    FILL rbx + 26 * 8, I_STICK, 5, 0
    PUT 0, 0, 0, B_AIR
    BEGIN_CHECK
    EXPECT tt_drops, 3
    EXPECT tt_drop_id, B_STONE
    EXPECT tt_drop_count, 64
    EXPECT tt_drop_id + 4, I_IRON_PICK
    EXPECT tt_drop_dmg + 4, 7
    EXPECT tt_drop_id + 8, I_STICK
    EXPECT tt_drop_count + 8, 5
    EXPECT tileents_count, 0
    ; the last one appeared inside the chest's cell
    mov eax, [tt_x]
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    movss xmm0, [tt_drop_pos]
    subss xmm0, xmm1
    IN_RANGE 0.05, 0.95
    and edi, edx
    movss xmm0, [tt_drop_pos + 4]
    IN_RANGE 118.05, 118.95
    and edi, edx
    END_CHECK "a broken chest throws out every stack"
    PUT 0, 0, 0, B_FURNACE
    AT 0, 0, 0
    call tileents_furnace
    mov rbx, rax
    FILL rbx + 0, B_SAND, 3, 0
    FILL rbx + 16, B_GLASS, 2, 0
    PUT 0, 0, 0, B_AIR
    BEGIN_CHECK
    EXPECT tt_drops, 5
    EXPECT tt_drop_id + 12, B_SAND
    EXPECT tt_drop_id + 16, B_GLASS
    EXPECT tileents_count, 0
    END_CHECK "a broken furnace throws out its stacks"
    PUT 4, 0, 0, B_STONE
    BEGIN_CHECK
    mov r9d, 1
    CALLBACK 4, 1, 0, B_SIGN, BR_CANPLACE
    and edi, eax
    mov r9d, 4
    CALLBACK 4, 1, 0, B_SIGN, BR_CANPLACE
    xor eax, 1
    and edi, eax
    mov r9d, 1
    CALLBACK 8, 1, 0, B_SIGN, BR_CANPLACE
    xor eax, 1
    and edi, eax
    END_CHECK "a sign only stands on top of a solid block"
    PUT 4, 1, 0, B_SIGN
    AT 4, 1, 0
    call tileents_sign_edit
    AT 4, 1, 0
    lea r9, [tt_sign_rows]
    call tileents_sign_set
    AT 4, 1, 0
    call tileents_sign_text
    mov rbx, rax
    BEGIN_CHECK
    EXPECT tt_opens + 8, 1
    test rbx, rbx
    jz .no_text
    mov rcx, rbx
    lea rdx, [tt_row1]
    call str_equal
    and edi, eax
    lea rcx, [rbx + 16]
    lea rdx, [tt_row2]
    call str_equal
    and edi, eax
    lea rcx, [rbx + 32]
    lea rdx, [tt_row3]
    call str_equal
    and edi, eax
    lea rcx, [rbx + 48]
    lea rdx, [tt_row4]
    call str_equal
    and edi, eax
    jmp .text_done
.no_text:
    xor edi, edi
.text_done:
    END_CHECK "a placed sign asks for its editor and keeps four lines of 15"
    PUT 4, 0, 0, B_AIR
    BEGIN_CHECK
    EXPECT_BLOCK 4, 1, 0, B_AIR
    EXPECT tt_drops, 6
    EXPECT tt_drop_id + 20, I_SIGN
    EXPECT tt_drop_count + 20, 1
    EXPECT tileents_count, 0
    END_CHECK "without its support a sign drops as an item"
    call tt_unhook
    PROC_END

; ---------------------------------------------------------------- files
; move the player ecx blocks along x and stream until everything is loaded
tt_walk:
    PROC_BEGIN
    cvtsi2ss xmm0, ecx
    addss xmm0, [player_x]
    movss [player_x], xmm0
    mov dword [player_y], __float32__(120.0)
    call chunks_load_sync
    PROC_END

; eax = 1 if the chests, the furnace (ecx stones made so far) and the sign are
; as they were left
tt_verify:
    PROC_BEGIN
    mov r14d, ecx
    mov edi, 1
    EXPECT tileents_count, 4
    AT 0, 0, 0
    call tileents_chest
    test rax, rax
    jz .bad
    test rdx, rdx
    jz .bad
    mov rbx, rax                     ; west half, in one chunk
    mov rsi, rdx                     ; east half, in the next
    EXPECT rbx + 5 * 8, STK(I_DIAMOND, 3)
    EXPECT rsi + 26 * 8, STK(I_IRON_PICK, 1)
    EXPECT_W rsi + 26 * 8 + 4, 99
    AT 3, 0, 0
    call tileents_furnace
    test rax, rax
    jz .bad
    mov rbx, rax
    xor eax, eax                     ; output: r14d stones, or empty
    test r14d, r14d
    jz .expected
    mov eax, r14d
    shl eax, 16
    or eax, B_STONE
.expected:
    cmp [rbx + 16], eax
    sete al
    movzx eax, al
    and edi, eax
    mov eax, 5
    sub eax, r14d
    shl eax, 16
    or eax, B_COBBLE
    cmp [rbx], eax
    sete al
    movzx eax, al
    and edi, eax
    EXPECT rbx + 8, 0
    EXPECT_W rbx + 26, 1280
    AT 5, 1, 0
    call tileents_sign_text
    test rax, rax
    jz .bad
    mov rbx, rax
    mov rcx, rbx
    lea rdx, [tt_row1]
    call str_equal
    and edi, eax
    lea rcx, [rbx + 48]
    lea rdx, [tt_row4]
    call str_equal
    and edi, eax
    jmp .done
.bad:
    xor edi, edi
.done:
    mov eax, edi
    PROC_END

TEST tt_files, "tileents: contents survive chunk unload and a reload from disk"
tt_files:
    PROC_BEGIN
    call tt_hook
    mov dword [load_radius], 3
    xor ecx, ecx
    call save_delete_world
    xor ecx, ecx
    call game_open_world
    mov dword [captured], 1
    mov ecx, 15                      ; the large chest crosses a chunk border
    call tt_base
    PUT 0, 0, 0, B_CHEST
    PUT 1, 0, 0, B_CHEST
    PUT 3, 0, 0, B_FURNACE
    PUT 5, 0, 0, B_STONE
    PUT 5, 1, 0, B_SIGN
    AT 5, 1, 0
    lea r9, [tt_sign_rows]
    call tileents_sign_set
    AT 0, 0, 0
    call tileents_chest
    mov rbx, rax
    mov rsi, rdx
    FILL rbx + 5 * 8, I_DIAMOND, 3, 0
    FILL rsi + 26 * 8, I_IRON_PICK, 1, 99
    AT 3, 0, 0
    call tileents_furnace
    mov rbx, rax
    FILL rbx + 0, B_COBBLE, 5, 0
    FILL rbx + 8, I_COAL, 1, 0
    mov ecx, 100
    call tt_ticks
    mov ecx, 400
    call tt_walk
    AT 0, 0, 0
    call world_is_loaded
    BEGIN_CHECK
    test eax, eax
    sete al
    movzx eax, al
    and edi, eax
    EXPECT tileents_count, 0
    END_CHECK "unloading a chunk forgets its block entities"
    mov ecx, -400
    call tt_walk
    BEGIN_CHECK
    xor ecx, ecx
    call tt_verify
    and edi, eax
    AT 3, 0, 0
    call tileents_furnace
    mov rbx, rax
    EXPECT_W rbx + 24, 1280 - 99
    EXPECT_W rbx + 28, 100
    EXPECT_BLOCK 3, 0, 0, B_FURNACE_LIT
    EXPECT tt_drops, 0
    END_CHECK "chests, furnace and sign come back with their chunk"
    mov ecx, 60
    call tt_ticks
    call game_save
    mov ebx, eax
    xor ecx, ecx
    call game_open_world
    BEGIN_CHECK
    and edi, ebx
    mov ecx, 1
    call tt_verify
    and edi, eax
    END_CHECK "saving and opening the world again restores them"
    ; change nothing but a stack in an otherwise clean chunk
    call game_save
    AT 0, 0, 0
    call tileents_chest
    mov rbx, rax
    FILL rbx + 9 * 8, B_GLASS, 12, 0
    AT 0, 0, 0
    call tileents_changed
    mov ecx, 400
    call tt_walk
    mov ecx, -400
    call tt_walk
    AT 0, 0, 0
    call tileents_chest
    mov rbx, rax
    BEGIN_CHECK
    test rbx, rbx
    jz .lost
    EXPECT rbx + 9 * 8, STK(B_GLASS, 12)
    jmp .changed_done
.lost:
    xor edi, edi
.changed_done:
    END_CHECK "tileents_changed gets a moved stack saved"
    xor ecx, ecx
    call save_delete_world
    call save_disable
    call tt_unhook
    PROC_END
