; Blockcraft ASM - tests of crafting and smelting. Owner: P09 CRAFT.
; The recipe list below is a second transcription of spec section 6 (own
; letters, ids as numbers), so a slip in recipes.asm shows up as a mismatch.
; ct_forms holds every legal placement of it; "the grid matches" and "nothing
; else matches" are both checked against that list.
%include "testlib.inc"

%define FORM_SIZE  24                    ; 9 words key, dw result, db count, db spec
%define FORM_MAX   1400
%define SPEC_SIZE  24

; name, result, count, then the three rows ('.' = empty)
%macro SPEC 6
    dq %%name
    dw %2
    db %3
    db %4, %5, %6
    times 4 db 0
    [section .rdata]
    %%name: db %1, 0
    __?SECT?__
%endmacro

; pickaxe, axe, shovel, sword, hoe of one letter
%macro SPEC_TOOLS 7                      ; material name, five ids, letter
    SPEC {%1, " pickaxe"}, %2, 1, {%7, %7, %7}, ".S.", ".S."
    SPEC {%1, " axe"},     %3, 1, {%7, %7, "."}, {%7, "S."}, ".S."
    SPEC {%1, " shovel"},  %4, 1, {%7, ".."}, "S..", "S.."
    SPEC {%1, " sword"},   %5, 1, {%7, ".."}, {%7, ".."}, "S.."
    SPEC {%1, " hoe"},     %6, 1, {%7, %7, "."}, ".S.", ".S."
%endmacro

%macro SPEC_ARMOUR 3                     ; material name, letter, helmet id
    SPEC {%1, " helmet"},     %3,     1, {%2, %2, %2}, {%2, ".", %2}, "..."
    SPEC {%1, " chestplate"}, %3 + 1, 1, {%2, ".", %2}, {%2, %2, %2}, {%2, %2, %2}
    SPEC {%1, " leggings"},   %3 + 2, 1, {%2, %2, %2}, {%2, ".", %2}, {%2, ".", %2}
    SPEC {%1, " boots"},      %3 + 3, 1, {%2, ".", %2}, {%2, ".", %2}, "..."
%endmacro

%macro LETTER 2
    db %1
    dw %2
%endmacro

section .data
align 8
ct_specs:
    SPEC "planks",           5, 4, "L..", "...", "..."
    SPEC "sticks",         280, 4, "P..", "P..", "..."
    SPEC "crafting table",  58, 1, "PP.", "PP.", "..."
    SPEC "chest",           54, 1, "PPP", "P.P", "PPP"
    SPEC "furnace",         61, 1, "CCC", "C.C", "CCC"
    SPEC "torches",         50, 4, "c..", "S..", "..."
    SPEC "slabs",           44, 3, "CCC", "...", "..."
    SPEC "TNT",             46, 1, "gsg", "sgs", "gsg"
    SPEC "bowls",          281, 4, "P.P", ".P.", "..."
    SPEC "stew, red top",  282, 1, "r..", "b..", "w.."
    SPEC "stew, brown top", 282, 1, "b..", "r..", "w.."
    SPEC "bread",          297, 1, "hhh", "...", "..."
    SPEC "golden apple",   322, 1, "KKK", "KaK", "KKK"
    SPEC "painting",       321, 1, "SSS", "SWS", "SSS"
    SPEC "sign",           323, 1, "PPP", "PPP", ".S."
    SPEC "door",           324, 1, "PP.", "PP.", "PP."
    SPEC "ladder",          65, 1, "S.S", "SSS", "S.S"
    SPEC "light gray cloth", 35, 1, "TTT", "TTT", "TTT"
    SPEC "bow",            261, 1, ".ST", "S.T", ".ST"
    SPEC "arrows",         262, 4, "I..", "S..", "f.."
    SPEC "flint and steel", 259, 1, "I..", ".F.", "..."
    SPEC "bucket",         325, 1, "I.I", ".I.", "..."
    SPEC "gold block",      41, 1, "GGG", "GGG", "GGG"
    SPEC "iron block",      42, 1, "III", "III", "III"
    SPEC "diamond block",   57, 1, "DDD", "DDD", "DDD"
    SPEC "gold ingots",    266, 9, "K..", "...", "..."
    SPEC "iron ingots",    265, 9, "N..", "...", "..."
    SPEC "diamonds",       264, 9, "Q..", "...", "..."
    SPEC_TOOLS "wooden",  270, 271, 269, 268, 290, "P"
    SPEC_TOOLS "stone",   274, 275, 273, 272, 291, "C"
    SPEC_TOOLS "iron",    257, 258, 256, 267, 292, "I"
    SPEC_TOOLS "diamond", 278, 279, 277, 276, 293, "D"
    SPEC_TOOLS "golden",  285, 286, 284, 283, 294, "G"
    SPEC_ARMOUR "cloth",   "W", 298
    SPEC_ARMOUR "chain",   "X", 302
    SPEC_ARMOUR "iron",    "I", 306
    SPEC_ARMOUR "diamond", "D", 310
    SPEC_ARMOUR "golden",  "G", 314
ct_specs_end:

section .rdata
%define SPEC_N ((ct_specs_end - ct_specs) / SPEC_SIZE)

ct_letters:
    LETTER '.', 0
    LETTER 'L', 17
    LETTER 'P', 5
    LETTER 'S', 280
    LETTER 'C', 4
    LETTER 'I', 265
    LETTER 'G', 266
    LETTER 'D', 264
    LETTER 'T', 287
    LETTER 'W', 35
    LETTER 'c', 263
    LETTER 's', 12
    LETTER 'g', 289
    LETTER 'r', 40
    LETTER 'b', 39
    LETTER 'w', 281
    LETTER 'h', 296
    LETTER 'K', 41
    LETTER 'N', 42
    LETTER 'Q', 57
    LETTER 'a', 260
    LETTER 'f', 288
    LETTER 'F', 318
    LETTER 'X', 51
ct_letters_end:
%define LETTER_N ((ct_letters_end - ct_letters) / 3)

; input, what it smelts into
align 2
ct_smelts:      dw 4, 1,  12, 20,  15, 265,  14, 266,  56, 264,  319, 320
%define SMELT_N 6
; fuel, burn ticks (stick 1/2 item, planks and wood 3/2, coal 8, at 160 each)
ct_fuels:       dw 280, 80,  5, 240,  263, 1280,  17, 240,  54, 240,  47, 240,  58, 240
%define FUEL_N 7

section .bss
alignb 16
ct_forms:       resb FORM_MAX * FORM_SIZE
ct_small:       resb FORM_MAX * FORM_SIZE ; the forms that fit a 2x2 grid
ct_screen:      resb SCREEN_SIZE
ct_entity:      resb ENT_SIZE
ct_grid:        resb 9 * STACK_SIZE
ct_out:         resb STACK_SIZE
ct_key:         resw 9
ct_ids:         resw 9
ct_real_spawn:  resq 1
ct_real_screen: resq 1
ct_form_n:      resd 1
ct_small_n:     resd 1
ct_calls:       resd 1
ct_total:       resd 1
ct_fail:        resd 1

section .text

; ---------------------------------------------------------------- the oracle
; eax = id of letter cl (0xFFFF: unknown). leaf: rax rdx r8
ct_letter:
    lea rdx, [ct_letters]
    mov r8d, LETTER_N
.next:
    cmp [rdx], cl
    je .found
    add rdx, 3
    dec r8d
    jnz .next
    mov eax, 0xFFFF
    ret
.found:
    movzx eax, word [rdx + 1]
    ret

; fill ct_forms (all offsets, plain and mirrored) and ct_small
; locals: maxr 0, maxc 4, mirror 8, dr 12, dc 16
ct_build:
    PROC_BEGIN 32
    mov dword [ct_form_n], 0
    mov dword [ct_small_n], 0
    xor r12d, r12d                   ; spec
.spec:
    imul eax, r12d, SPEC_SIZE
    lea rbx, [ct_specs]
    add rbx, rax
    mov dword LV(0), 0
    mov dword LV(4), 0
    xor esi, esi
.cell:
    mov cl, [rbx + 11 + rsi]
    call ct_letter
    lea rdx, [ct_ids]
    mov [rdx + rsi * 2], ax
    test eax, eax
    jz .no_extent
    mov eax, esi
    xor edx, edx
    mov ecx, 3
    div ecx                          ; eax row, edx column
    cmp eax, LV(0)
    jle .row_ok
    mov LV(0), eax
.row_ok:
    cmp edx, LV(4)
    jle .no_extent
    mov LV(4), edx
.no_extent:
    inc esi
    cmp esi, 9
    jb .cell
    mov dword LV(8), 0
.mirror:
    mov dword LV(12), 0
.dr:
    mov dword LV(16), 0
.dc:
    imul eax, [ct_form_n], FORM_SIZE
    lea rdi, [ct_forms]
    add rdi, rax
    xor eax, eax
    mov [rdi], rax
    mov [rdi + 8], rax
    mov [rdi + 16], rax
    xor esi, esi                     ; r
.r:
    xor r13d, r13d                   ; c
.c:
    lea eax, [rsi + rsi * 2]
    add eax, r13d
    lea rcx, [ct_ids]
    movzx edx, word [rcx + rax * 2]
    mov ecx, r13d                    ; column in the shape
    cmp dword LV(8), 0
    je .plain
    mov ecx, LV(4)
    sub ecx, r13d
.plain:
    add ecx, LV(16)
    mov eax, esi
    add eax, LV(12)
    lea eax, [rax + rax * 2]
    add eax, ecx
    mov [rdi + rax * 2], dx
    inc r13d
    cmp r13d, LV(4)
    jle .c
    inc esi
    cmp esi, LV(0)
    jle .r
    mov ax, [rbx + 8]
    mov [rdi + 18], ax
    mov al, [rbx + 10]
    mov [rdi + 20], al
    mov [rdi + 21], r12b
    inc dword [ct_form_n]
    ; in the top left 2x2? then also a form of the small grid
    mov ax, [rdi + 4]
    or ax, [rdi + 10]
    or ax, [rdi + 12]
    or ax, [rdi + 14]
    or ax, [rdi + 16]
    jnz .big
    imul eax, [ct_small_n], FORM_SIZE
    lea rcx, [ct_small]
    add rcx, rax
    mov rax, [rdi]
    mov [rcx], rax
    mov rax, [rdi + 8]
    mov [rcx + 8], rax
    mov rax, [rdi + 16]
    mov [rcx + 16], rax
    inc dword [ct_small_n]
.big:
    mov eax, LV(16)
    inc eax
    mov LV(16), eax
    add eax, LV(4)
    cmp eax, 2
    jle .dc
    mov eax, LV(12)
    inc eax
    mov LV(12), eax
    add eax, LV(0)
    cmp eax, 2
    jle .dr
    inc dword LV(8)
    cmp dword LV(8), 2
    jb .mirror
    inc r12d
    cmp r12d, SPEC_N
    jb .spec
    PROC_END

; look key rcx (9 words) up in the r9d forms at r8: eax result, edx count
; (0, 0: no placement). leaf: rax rdx r8 r9 r10 r11
ct_oracle:
    mov r10, [rcx]
    mov r11, [rcx + 8]
    movzx eax, word [rcx + 16]
.next:
    test r9d, r9d
    jz .none
    cmp [r8], r10
    jne .skip
    cmp [r8 + 8], r11
    jne .skip
    cmp [r8 + 16], ax
    je .found
.skip:
    add r8, FORM_SIZE
    dec r9d
    jmp .next
.found:
    movzx eax, word [r8 + 18]
    movzx edx, byte [r8 + 20]
    ret
.none:
    xor eax, eax
    xor edx, edx
    ret

; ct_grid (3x3) = one item of every id of key rcx. leaf: rax rdx r8
ct_fill:
    lea r8, [ct_grid]
    xor edx, edx
.next:
    movzx eax, word [rcx + rdx * 2]
    test eax, eax
    jz .store
    or eax, 1 << 16
.store:
    mov [r8 + rdx * STACK_SIZE], rax
    inc edx
    cmp edx, 9
    jb .next
    ret

; edx = 1 if craft_match and the oracle agree on the 3x3 key rcx
ct_agree3:
    PROC_BEGIN
    mov rbx, rcx
    call ct_fill
    lea rcx, [ct_grid]
    mov edx, 3
    call craft_match
    mov esi, eax
    mov edi, edx
    mov rcx, rbx
    lea r8, [ct_forms]
    mov r9d, [ct_form_n]
    call ct_oracle
    xor ecx, ecx
    cmp eax, esi
    jne .done
    cmp edx, edi
    jne .done
    mov ecx, 1
.done:
    mov edx, ecx
    PROC_END

; ---------------------------------------------------------------- matching
TEST ct_every, "craft: every recipe matches anywhere in the grid, mirrored too"
ct_every:
    PROC_BEGIN
    call ct_build
    xor edx, edx
    cmp dword [recipe_count], SPEC_N
    sete dl
    CHECK "the table has the spec's recipes and no others"
    xor r12d, r12d                   ; spec
    lea rbx, [ct_forms]
    mov r13d, [ct_form_n]
.spec:
    mov r15d, 1
.form:
    test r13d, r13d
    jz .report
    cmp [rbx + 21], r12b
    jne .report
    mov rcx, rbx
    call ct_fill
    lea rcx, [ct_grid]
    mov edx, 3
    call craft_match
    cmp ax, [rbx + 18]
    jne .bad
    cmp dl, [rbx + 20]
    je .next
.bad:
    xor r15d, r15d
.next:
    add rbx, FORM_SIZE
    dec r13d
    jmp .form
.report:
    ; only the failing recipes are listed by name
    test r15d, r15d
    jnz .passed
    imul eax, r12d, SPEC_SIZE
    lea rcx, [ct_specs]
    mov rcx, [rcx + rax]
    xor edx, edx
    call t_check
.passed:
    inc r12d
    cmp r12d, SPEC_N
    jb .spec
    xor edx, edx
    test r13d, r13d
    sete dl
    CHECK "all placements of all recipes were tried"
    PROC_END

; every possible 2x2 grid of the ingredients, in inv_craft's layout
TEST ct_two, "craft: the 2x2 grid makes exactly the small recipes"
ct_two:
    PROC_BEGIN
    call ct_build
    mov r15d, 1                      ; all agree
    xor r14d, r14d                   ; grids that made something
    xor r12d, r12d                   ; grid number, base LETTER_N
.grid:
    mov eax, r12d
    xor esi, esi                     ; cell
.cell:
    xor edx, edx
    mov ecx, LETTER_N
    div ecx
    lea rcx, [rdx + rdx * 2]
    lea r8, [ct_letters]
    movzx ecx, word [r8 + rcx + 1]
    lea r8, [ct_ids]
    mov [r8 + rsi * 2], cx
    test ecx, ecx
    jz .store
    or ecx, 1 << 16
.store:
    lea r8, [ct_grid]
    mov [r8 + rsi * STACK_SIZE], rcx
    inc esi
    cmp esi, 4
    jb .cell
    ; the same cells at the top left of a 3x3 key
    lea rcx, [ct_key]
    xor eax, eax
    mov [rcx], rax
    mov [rcx + 8], rax
    mov [rcx + 16], ax
    mov eax, [ct_ids]                ; cells 0, 1
    mov [rcx], eax
    mov eax, [ct_ids + 4]            ; cells 2, 3
    mov [rcx + 6], eax
    lea rcx, [ct_grid]
    mov edx, 2
    call craft_match
    mov esi, eax
    mov edi, edx
    lea rcx, [ct_key]
    lea r8, [ct_small]
    mov r9d, [ct_small_n]
    call ct_oracle
    cmp eax, esi
    jne .bad
    cmp edx, edi
    je .agreed
.bad:
    xor r15d, r15d
.agreed:
    test esi, esi
    jz .next
    inc r14d
.next:
    inc r12d
    cmp r12d, LETTER_N * LETTER_N * LETTER_N * LETTER_N
    jb .grid
    mov edx, r15d
    CHECK "every 2x2 grid of ingredients gives the spec's result or none"
    ; one-cell recipes 4 places each (planks, 3 ingots), upright pairs twice
    ; (sticks, torches), crafting table once, flint and steel both ways
    xor edx, edx
    cmp r14d, 4 * 4 + 2 * 2 + 1 + 2
    sete dl
    CHECK "the 2x2 grid has 23 working layouts"
    lea rcx, [ct_grid]
    mov edx, 4
    call craft_match
    xor ecx, ecx
    test eax, eax
    sete cl
    mov edx, ecx
    CHECK "an impossible grid width matches nothing"
    PROC_END

; every placement with one cell changed, then random grids
TEST ct_false, "craft: no false matches"
ct_false:
    PROC_BEGIN
    call ct_build
    mov r15d, 1
    xor r12d, r12d                   ; form
.form:
    imul eax, r12d, FORM_SIZE
    lea rbx, [ct_forms]
    add rbx, rax
    xor r13d, r13d                   ; cell
.cell:
    xor r14d, r14d                   ; letter
.letter:
    mov rax, [rbx]
    mov [ct_key], rax
    mov rax, [rbx + 8]
    mov [ct_key + 8], rax
    mov ax, [rbx + 16]
    mov [ct_key + 16], ax
    lea eax, [r14 + r14 * 2]
    lea rcx, [ct_letters]
    movzx eax, word [rcx + rax + 1]
    lea rcx, [ct_key]
    cmp [rcx + r13 * 2], ax
    je .same
    mov [rcx + r13 * 2], ax
    call ct_agree3
    and r15d, edx
.same:
    inc r14d
    cmp r14d, LETTER_N
    jb .letter
    inc r13d
    cmp r13d, 9
    jb .cell
    inc r12d
    cmp r12d, [ct_form_n]
    jb .form
    mov edx, r15d
    CHECK "changing one cell of any recipe never gives a wrong result"

    mov r15d, 1
    mov r12d, 20000
    mov r14d, 0x2545F491             ; own generator: same grids every run
.random:
    xor r13d, r13d
.fill:
    imul r14d, r14d, 1664525
    add r14d, 1013904223
    mov eax, r14d
    shr eax, 8
    xor edx, edx
    mov ecx, LETTER_N * 2            ; the upper half means empty
    div ecx
    xor eax, eax
    cmp edx, LETTER_N
    jae .put
    lea edx, [rdx + rdx * 2]
    lea rcx, [ct_letters]
    movzx eax, word [rcx + rdx + 1]
.put:
    lea rcx, [ct_key]
    mov [rcx + r13 * 2], ax
    inc r13d
    cmp r13d, 9
    jb .fill
    lea rcx, [ct_key]
    call ct_agree3
    and r15d, edx
    dec r12d
    jnz .random
    mov edx, r15d
    CHECK "random grids agree with the spec"

    ; white cloth is not the cloth the painting takes
    mov esi, 0
.around:
    lea rcx, [ct_grid]
    mov rax, I_STICK | (1 << 16)
    mov [rcx + rsi * STACK_SIZE], rax
    inc esi
    cmp esi, 9
    jb .around
    mov rax, B_CLOTH_WHITE | (1 << 16)
    mov [ct_grid + 4 * STACK_SIZE], rax
    lea rcx, [ct_grid]
    mov edx, 3
    call craft_match
    xor ecx, ecx
    test eax, eax
    sete cl
    mov edx, ecx
    CHECK "only light gray cloth makes a painting"
    PROC_END

; ---------------------------------------------------------------- taking
; stack = (id, count)
%macro PUT 3
    lea rcx, [%1]
    mov edx, %2
    mov r8d, %3
    xor r9d, r9d
    call inv_set
%endmacro
; several conditions in one check
%macro BEGIN 0
    mov r15d, 1
%endmacro
%macro DONE 1
    mov edx, r15d
    CHECK %1
%endmacro
%macro IS 2
    xor edx, edx
    cmp %1, %2
    sete dl
    and r15d, edx
%endmacro
%macro HAS 3                             ; stack, id, count (count 0 = empty)
    %if (%3) == 0
    IS qword [%1], 0
    %else
    IS word [%1 + ST_ID], %2
    IS byte [%1 + ST_COUNT], %3
    %endif
%endmacro
%macro TAKE 3                            ; grid, width, out
    lea rcx, [%1]
    mov edx, %2
    lea r8, [%3]
    call craft_take
%endmacro
%macro UPDATE 3
    lea rcx, [%1]
    mov edx, %2
    lea r8, [%3]
    call craft_update
%endmacro

%define SMALL(i) (inv_craft + (i) * STACK_SIZE)
%define GRID(i)  (craft_grid + (i) * STACK_SIZE)

TEST ct_take, "craft: taking the result uses one of each ingredient"
ct_take:
    PROC_BEGIN
    call inv_clear
    xor eax, eax
    mov esi, 9
.clear:
    lea rcx, [craft_grid]
    mov [rcx + rsi * STACK_SIZE - STACK_SIZE], rax
    dec esi
    jnz .clear
    PUT SMALL(3), B_LOG, 3
    UPDATE inv_craft, 2, inv_craft_out
    BEGIN
    HAS inv_craft_out, B_PLANKS, 4
    HAS SMALL(3), B_LOG, 3
    DONE "the preview shows the result and uses nothing"
    TAKE inv_craft, 2, inv_craft_out
    BEGIN
    IS eax, 1
    HAS inv_cursor, B_PLANKS, 4
    HAS SMALL(3), B_LOG, 2
    HAS inv_craft_out, B_PLANKS, 4
    DONE "a click takes four planks and one log"
    TAKE inv_craft, 2, inv_craft_out
    TAKE inv_craft, 2, inv_craft_out
    BEGIN
    IS eax, 1
    HAS inv_cursor, B_PLANKS, 12
    HAS SMALL(3), 0, 0
    HAS inv_craft_out, 0, 0
    DONE "repeated clicks add to the held stack"
    TAKE inv_craft, 2, inv_craft_out
    BEGIN
    IS eax, 0
    HAS inv_cursor, B_PLANKS, 12
    DONE "an empty grid gives nothing"

    PUT SMALL(0), B_LOG, 1
    PUT inv_cursor, B_DIRT, 1
    TAKE inv_craft, 2, inv_craft_out
    BEGIN
    IS eax, 0
    HAS inv_cursor, B_DIRT, 1
    HAS SMALL(0), B_LOG, 1
    HAS inv_craft_out, B_PLANKS, 4
    DONE "a different held item blocks the result"
    PUT inv_cursor, B_PLANKS, 62
    TAKE inv_craft, 2, inv_craft_out
    BEGIN
    IS eax, 0
    HAS inv_cursor, B_PLANKS, 62
    HAS SMALL(0), B_LOG, 1
    DONE "a result that does not fit the held stack stays"

    ; the 3x3 grid, a tool
    call inv_clear
    PUT GRID(0), B_COBBLE, 2
    PUT GRID(1), B_COBBLE, 2
    PUT GRID(2), B_COBBLE, 2
    PUT GRID(4), I_STICK, 2
    PUT GRID(7), I_STICK, 5
    TAKE craft_grid, 3, craft_out
    BEGIN
    IS eax, 1
    HAS inv_cursor, I_STONE_PICK, 1
    HAS GRID(0), B_COBBLE, 1
    HAS GRID(2), B_COBBLE, 1
    HAS GRID(4), I_STICK, 1
    HAS GRID(7), I_STICK, 4
    HAS GRID(8), 0, 0
    HAS craft_out, I_STONE_PICK, 1
    DONE "a stone pickaxe from the 3x3 grid"
    TAKE craft_grid, 3, craft_out
    BEGIN
    IS eax, 0
    HAS GRID(0), B_COBBLE, 1
    HAS GRID(7), I_STICK, 4
    DONE "tools do not stack on the cursor"
    mov qword [inv_cursor], 0
    TAKE craft_grid, 3, craft_out
    BEGIN
    IS eax, 1
    HAS GRID(0), 0, 0
    HAS GRID(7), I_STICK, 3
    HAS craft_out, 0, 0
    DONE "the preview goes when an ingredient runs out"
    mov qword [GRID(7)], 0
    call inv_clear
    PROC_END

; ---------------------------------------------------------------- closing
; stands in for itement_spawn
ct_fake_spawn:
    inc dword [ct_calls]
    add [ct_total], edx
    xor eax, eax
    cmp dword [ct_fail], 0
    jne .done
    lea rax, [ct_entity]
.done:
    ret

TEST ct_close, "craft: closing a screen empties the grid"
ct_close:
    PROC_BEGIN
    mov rax, [inv_spawn_fn]
    mov [ct_real_spawn], rax
    lea rax, [ct_fake_spawn]
    mov [inv_spawn_fn], rax
    mov dword [ct_calls], 0
    mov dword [ct_total], 0
    mov dword [ct_fail], 0
    call inv_clear
    PUT GRID(0), B_LOG, 3
    PUT GRID(8), I_STICK, 20
    PUT craft_out, B_PLANKS, 4
    lea rcx, [craft_grid]
    mov edx, 3
    lea r8, [craft_out]
    call craft_close
    BEGIN
    IS dword [ct_calls], 2
    IS dword [ct_total], 23
    HAS GRID(0), 0, 0
    HAS GRID(8), 0, 0
    HAS craft_out, 0, 0
    DONE "the ingredients are thrown out"

    mov dword [ct_fail], 1
    PUT SMALL(1), B_LOG, 3
    lea rcx, [inv_craft]
    mov edx, 2
    lea r8, [inv_craft_out]
    call craft_close
    mov ecx, B_LOG
    call inv_count
    BEGIN
    IS eax, 3
    HAS SMALL(1), 0, 0
    DONE "with no room to throw they return to the inventory"

    ; a full inventory with room for 4 logs only
    call inv_clear
    xor esi, esi
.full:
    imul eax, esi, STACK_SIZE
    lea rcx, [inv_main]
    add rcx, rax
    mov edx, B_DIRT
    mov r8d, 64
    xor r9d, r9d
    call inv_set
    inc esi
    cmp esi, INV_MAIN
    jb .full
    PUT inv_main, B_LOG, 60
    PUT SMALL(0), B_LOG, 10
    lea rcx, [inv_craft]
    mov edx, 2
    lea r8, [inv_craft_out]
    call craft_close
    BEGIN
    HAS inv_main, B_LOG, 64
    HAS SMALL(0), B_LOG, 6
    DONE "what fits nowhere stays in the grid"

    mov rax, [ct_real_spawn]
    mov [inv_spawn_fn], rax
    call inv_clear
    PROC_END

; ---------------------------------------------------------------- the table block
TEST ct_bench, "craft: using a crafting table opens its screen"
ct_bench:
    PROC_BEGIN
    mov rax, [craft_bench_screen]
    mov [ct_real_screen], rax
    mov eax, B_WORKBENCH
    BLK_ROW rbx, rax
    mov rbx, [rbx + BR_USE]
    BEGIN
    lea rax, [bench_use]
    IS rbx, rax
    DONE "the block's use callback is installed"
    mov qword [craft_bench_screen], 0
    call bench_use
    BEGIN
    IS eax, 0
    IS qword [ui_screen], 0
    DONE "no screen registered: nothing happens"
    lea rax, [ct_screen]
    mov [craft_bench_screen], rax
    mov ecx, 1
    mov edx, 2
    mov r8d, 3
    call bench_use
    BEGIN
    IS eax, 1
    lea rax, [ct_screen]
    IS [ui_screen], rax
    DONE "right click opens the crafting screen"
    call ui_close_all
    mov rax, [ct_real_screen]
    mov [craft_bench_screen], rax
    PROC_END

; ---------------------------------------------------------------- smelting
TEST ct_smelt, "craft: smelting table and fuels"
ct_smelt:
    PROC_BEGIN
    BEGIN
    lea rbx, [ct_smelts]
    mov esi, SMELT_N
.pair:
    movzx ecx, word [rbx]
    call smelt_result
    movzx ecx, word [rbx + 2]
    IS eax, ecx
    add rbx, 4
    dec esi
    jnz .pair
    DONE "the six smelting results"
    xor esi, esi                     ; id
    xor edi, edi                     ; smeltable
    xor r12d, r12d                   ; fuels
.id:
    mov ecx, esi
    call smelt_result
    test eax, eax
    jz .no_smelt
    inc edi
.no_smelt:
    mov ecx, esi
    call smelt_fuel_ticks
    test eax, eax
    jz .no_fuel
    inc r12d
.no_fuel:
    inc esi
    cmp esi, I_LAST + 1
    jb .id
    BEGIN
    IS edi, SMELT_N
    IS r12d, FUEL_N
    DONE "nothing else smelts or burns"
    BEGIN
    IS dword [smelt_time], 160
    lea rbx, [ct_fuels]
    mov esi, FUEL_N
.fuel:
    movzx ecx, word [rbx]
    call smelt_fuel_ticks
    movzx ecx, word [rbx + 2]
    IS eax, ecx
    add rbx, 4
    dec esi
    jnz .fuel
    DONE "stick, planks, coal and wooden blocks burn as listed"
    PROC_END
