; Blockcraft ASM - tests of terrain, caves, ores and population. Owner: P01.
; With BC_GEN_MAP set in the environment, "gen: map" also writes
; build/gen_map.bmp (land seen from above) and build/gen_slice.bmp (a vertical
; cut), 640 chunks of the test seed.
%include "testlib.inc"

extern GetEnvironmentVariableA

%define TEST_SEED   12345
%define OTHER_SEED  777001
%define FAR_CX      (12550821 / 16 + 3)

%define MAP_CHUNKS  40
%define MAP_PX      (MAP_CHUNKS * 16)
%define SLICE_H     (WORLD_H * 2)

; counters (stats + n * 4)
%define N_SEA       0
%define N_LAND      1
%define N_OVER      2
%define N_AIRLOW    3
%define N_WATERHI   4
%define N_TOPMAX    5
%define N_SAND      6
%define N_GRAVEL    7
%define N_GRASS     8
%define N_FLAT      9
%define N_MISMATCH  10
%define N_BED0      11
%define N_STONE0    12
%define N_HOLE      13
%define N_BED1      14                   ; .. 17: layers 1 .. 4
%define N_BEDHI     18
%define N_CARVED    19
%define N_LAVALO    20
%define N_LAVAHI    21
%define N_QUIET     22
%define N_BUSY      23
%define N_BREACH    24
%define N_FARSOLID  25
%define N_FARAIR    26
%define N_NEARSOLID 27
%define N_TRUNKS    28
%define N_OUTSPRING 29
%define N_MUSHBAD   30                   ; mushrooms that could not stay
%define N_STATS     32

%define ST(n)       dword [stats + (n) * 4]

section .rdata
env_map:      db "BC_GEN_MAP", 0
path_map:     db "build/gen_map.bmp", 0
path_slice:   db "build/gen_slice.bmp", 0
s_eq:         db " = ", 0
n_sea:        db "  sea columns", 0
n_land:       db "  land columns", 0
n_over:       db "  overhang columns", 0
n_top:        db "  highest land", 0
n_sand:       db "  sand shore columns", 0
n_gravel:     db "  gravel shore columns", 0
n_flat:       db "  cut-flat peaks sampled", 0
n_carved:     db "  carved cells", 0
n_lava:       db "  cave lava cells", 0
n_quiet:      db "  quiet chunks", 0
n_busy:       db "  busy chunks", 0
n_breach:     db "  caves touching the sea", 0
n_dirt:       db "  dirt cells", 0
n_gravc:      db "  gravel cells", 0
n_coal:       db "  coal ore", 0
n_iron:       db "  iron ore", 0
n_gold:       db "  gold ore", 0
n_diam:       db "  diamond ore", 0
n_match:      db "  ore cells compared", 0
n_log:        db "  logs", 0
n_leaves:     db "  leaves", 0
n_flower:     db "  flowers", 0
n_mush:       db "  mushrooms", 0
n_mushbad:    db "  mushrooms that cannot stay", 0
n_spring:     db "  springs", 0
n_outside:    db "  springs in the open", 0
n_trunks:     db "  whole trees", 0
n_ymax:       db "  highest coal/iron/gold/diamond (packed)", 0
n_far:        db "  wall columns far / near", 0
n_farair:     db "  holes in the wall", 0
; map colours by block id, 0 = default
map_colours:
    dd 0x90B8F0, 0x808080, 0x58A040, 0x86603F, 0x707070, 0xA08050, 0x208020, 0x202020
    dd 0x3060D0, 0x3060D0, 0xF07010, 0xF07010, 0xE0D8A0, 0xA09890, 0xF0E040, 0xD8A890
    dd 0x202020, 0x604020, 0x2E6E28

section .bss
alignb 16
tbuf_a:       resb CHUNKBUF_SIZE
tbuf_b:       resb CHUNKBUF_SIZE
stats:        resd N_STATS
census:       resd 256
ymax_of:      resd 256
env_out:      resb 16
map_h:        resb MAP_PX * MAP_PX
map_id:       resb MAP_PX * MAP_PX
bmp:          resb 54 + MAP_PX * MAP_PX * 4

section .text

; print "label = value": rcx = label, edx = value
show:
    PROC_BEGIN
    mov ebx, edx
    call t_print
    lea rcx, [s_eq]
    call t_print
    mov ecx, ebx
    call t_print_num
    PROC_END

%macro SHOW 2
    lea rcx, [%1]
    mov edx, %2
    call show
%endmacro

clear_stats:
    lea r8, [stats]
    xor eax, eax
    mov ecx, N_STATS
.loop:
    mov [r8 + rcx * 4 - 4], eax
    dec ecx
    jnz .loop
    ret

clear_census:
    lea r8, [census]
    lea r9, [ymax_of]
    xor eax, eax
    mov ecx, 256
.loop:
    mov [r8 + rcx * 4 - 4], eax
    mov [r9 + rcx * 4 - 4], eax
    dec ecx
    jnz .loop
    ret

; gen_terrain / gen_chunk of chunk (ecx, edx) into buffer r8
%macro GEN 4                             ; routine, buffer, cx, cz
    lea rcx, [%2]
    mov edx, %3
    mov r8d, %4
    call %1
%endmacro

; ================================================================ shape
; add the columns of terrain buffer tbuf_a to the shape counters
shape_columns:
    PROC_BEGIN
    lea rsi, [tbuf_a]
    xor ebx, ebx                     ; column
.column:
    xor r12d, r12d                   ; overhang seen
    mov r13d, -1                     ; highest land
    xor r14d, r14d                   ; its block
    mov edi, WORLD_H - 1
.cell:
    mov eax, edi
    shl eax, 8
    or eax, ebx
    movzx ecx, byte [rsi + rax]
    cmp ecx, B_WATER
    jne .not_water
    cmp edi, SEA_LEVEL
    jle .next
    inc ST(N_WATERHI)
    jmp .next
.not_water:
    test ecx, ecx
    jnz .solid
    cmp edi, SEA_LEVEL
    jg .next
    inc ST(N_AIRLOW)
    jmp .next
.solid:
    cmp r13d, -1
    jne .have_top
    mov r13d, edi
    mov r14d, ecx
.have_top:
    cmp edi, 71
    jl .next
    cmp byte [rsi + rax - 256], B_AIR
    jne .next
    mov r12d, 1
.next:
    dec edi
    jns .cell
    add ST(N_OVER), r12d
    cmp byte [rsi + (SEA_LEVEL << 8) + rbx], B_WATER
    jne .not_sea
    inc ST(N_SEA)
.not_sea:
    cmp r13d, SEA_LEVEL
    jl .not_land
    inc ST(N_LAND)
.not_land:
    cmp r13d, ST(N_TOPMAX)
    jle .not_max
    mov ST(N_TOPMAX), r13d
.not_max:
    cmp r14d, B_GRASS
    jne .not_grass
    inc ST(N_GRASS)
.not_grass:
    cmp r13d, SEA_LEVEL - 5
    jl .next_column
    cmp r13d, SEA_LEVEL + 2
    jg .next_column
    cmp r14d, B_SAND
    jne .not_sand
    inc ST(N_SAND)
.not_sand:
    cmp r14d, B_GRAVEL
    jne .next_column
    inc ST(N_GRAVEL)
.next_column:
    inc ebx
    cmp ebx, 256
    jb .column
    PROC_END

TEST test_gen_shape, "gen: land shape"
test_gen_shape:
    PROC_BEGIN 16
    mov dword [world_seed], TEST_SEED
    call clear_stats
    mov r12d, -24
.cz:
    mov r13d, -24
.cx:
    GEN gen_terrain, tbuf_a, r13d, r12d
    call shape_columns
    add r13d, 4
    cmp r13d, 24
    jle .cx
    add r12d, 4
    cmp r12d, 24
    jle .cz
    SHOW n_sea, ST(N_SEA)
    SHOW n_land, ST(N_LAND)
    SHOW n_over, ST(N_OVER)
    SHOW n_top, ST(N_TOPMAX)
    SHOW n_sand, ST(N_SAND)
    SHOW n_gravel, ST(N_GRAVEL)
    xor edx, edx
    cmp ST(N_AIRLOW), 0
    jne .sea_done
    cmp ST(N_WATERHI), 0
    sete dl
.sea_done:
    CHECK "water fills all open space up to y = 64 and none above"
    xor edx, edx
    cmp ST(N_SEA), 43264 / 8
    jl .share_done
    cmp ST(N_LAND), 43264 / 4
    jl .share_done
    mov edx, 1
.share_done:
    CHECK "there is plenty of sea and plenty of land"
    xor edx, edx
    cmp ST(N_OVER), 150
    setg dl
    CHECK "3D noise leaves stone overhanging open air"
    xor edx, edx
    cmp ST(N_SAND), 150
    jl .shore_done
    cmp ST(N_GRAVEL), 50
    jl .shore_done
    cmp ST(N_GRASS), 5000
    jl .shore_done
    mov edx, 1
.shore_done:
    CHECK "grass on the land, sand and gravel along the shores"

    ; peaks: sample a wide area
    mov r12d, -1600
.pz:
    mov r13d, -1600
.px:
    mov ecx, r13d
    mov edx, r12d
    call gen_column_height
    cmp eax, ST(N_TOPMAX)
    jle .not_max
    mov ST(N_TOPMAX), eax
.not_max:
    cmp eax, 120
    jne .not_flat
    inc ST(N_FLAT)
.not_flat:
    cmp eax, 121
    jl .below_limit
    inc ST(N_MISMATCH)
.below_limit:
    add r13d, 32
    cmp r13d, 1600
    jl .px
    add r12d, 32
    cmp r12d, 1600
    jl .pz
    SHOW n_flat, ST(N_FLAT)
    xor edx, edx
    cmp ST(N_FLAT), 0
    jle .flat_done
    cmp ST(N_MISMATCH), 0
    sete dl
.flat_done:
    CHECK "tall peaks are cut flat at the height limit"
    PROC_END

; ================================================================ bedrock
TEST test_gen_bedrock, "gen: bedrock floor"
test_gen_bedrock:
    PROC_BEGIN
    mov dword [world_seed], TEST_SEED
    call clear_stats
    mov r12d, 0
.cz:
    mov r13d, 0
.cx:
    GEN gen_chunk, tbuf_a, r13d, r12d
    lea rsi, [tbuf_a]
    xor ebx, ebx                     ; cell
.cell:
    movzx eax, byte [rsi + rbx]
    mov ecx, ebx
    shr ecx, 8                       ; y
    test ecx, ecx
    jnz .above
    cmp eax, B_BEDROCK
    jne .low_other
    inc ST(N_BED0)
    jmp .next
.low_other:
    cmp eax, B_STONE
    jne .hole
    inc ST(N_STONE0)
    jmp .next
.above:
    cmp ecx, 5
    jae .high
    test eax, eax
    jz .hole
    cmp eax, B_LAVA
    je .hole
    cmp eax, B_BEDROCK
    jne .next
    lea rdx, [stats + (N_BED1 - 1) * 4]
    inc dword [rdx + rcx * 4]
    jmp .next
.high:
    cmp eax, B_BEDROCK
    jne .next
    inc ST(N_BEDHI)
    jmp .next
.hole:
    inc ST(N_HOLE)
.next:
    inc ebx
    cmp ebx, CHUNK_CELLS
    jb .cell
    inc r13d
    cmp r13d, 3
    jl .cx
    inc r12d
    cmp r12d, 3
    jl .cz
    xor edx, edx
    cmp ST(N_STONE0), 100
    jl .low_done
    cmp ST(N_BED0), 9 * 256 * 3 / 4
    jl .low_done
    cmp ST(N_HOLE), 0
    sete dl
.low_done:
    CHECK "the lowest layer is bedrock with some stone, never open"
    xor edx, edx
    mov eax, ST(N_BED1)
    cmp eax, 9 * 256
    jge .ragged_done
    cmp eax, ST(N_BED1 + 1)
    jle .ragged_done
    mov eax, ST(N_BED1 + 1)
    cmp eax, ST(N_BED1 + 2)
    jle .ragged_done
    mov eax, ST(N_BED1 + 2)
    cmp eax, ST(N_BED1 + 3)
    jle .ragged_done
    cmp ST(N_BED1 + 3), 100
    jl .ragged_done
    cmp ST(N_BEDHI), 0
    sete dl
.ragged_done:
    CHECK "four ragged bedrock layers above it, thinning upwards"
    PROC_END

; ================================================================ caves, ores
; compare the bare land (tbuf_a) with the finished chunk (tbuf_b)
cave_cells:
    PROC_BEGIN
    lea rsi, [tbuf_a]
    lea rdi, [tbuf_b]
    xor r12d, r12d                   ; carved in this chunk
    xor ebx, ebx
.cell:
    movzx eax, byte [rdi + rbx]      ; finished
    ; counts and highest y of every id
    lea rcx, [census]
    inc dword [rcx + rax * 4]
    mov edx, ebx
    shr edx, 8
    lea rcx, [ymax_of]
    cmp edx, [rcx + rax * 4]
    jle .no_max
    mov [rcx + rax * 4], edx
.no_max:
    cmp eax, B_LAVA
    jne .not_lava
    cmp edx, 12
    jae .lava_high
    inc ST(N_LAVALO)
    jmp .not_lava
.lava_high:
    inc ST(N_LAVAHI)
.not_lava:
    movzx ecx, byte [rsi + rbx]      ; bare land
    test ecx, ecx
    jz .next
    cmp ecx, B_WATER
    je .next
    test eax, eax
    jz .carved
    cmp eax, B_LAVA
    jne .next
.carved:
    inc r12d
    cmp ebx, CHUNK_CELLS - 256
    jae .sides
    cmp byte [rdi + rbx + 256], B_WATER
    je .breach
.sides:
    mov ecx, ebx
    and ecx, 15
    jz .no_west
    cmp byte [rdi + rbx - 1], B_WATER
    je .breach
.no_west:
    cmp ecx, 15
    je .no_east
    cmp byte [rdi + rbx + 1], B_WATER
    je .breach
.no_east:
    mov ecx, ebx
    and ecx, 0xF0
    jz .no_north
    cmp byte [rdi + rbx - 16], B_WATER
    je .breach
.no_north:
    cmp ecx, 0xF0
    je .next
    cmp byte [rdi + rbx + 16], B_WATER
    jne .next
.breach:
    inc ST(N_BREACH)
.next:
    inc ebx
    cmp ebx, CHUNK_CELLS
    jb .cell
    add ST(N_CARVED), r12d
    cmp r12d, 40
    jge .not_quiet
    inc ST(N_QUIET)
.not_quiet:
    cmp r12d, 700
    jle .done
    inc ST(N_BUSY)
.done:
    PROC_END

; 12 x 12 chunks, bare and finished
survey:
    PROC_BEGIN
    call clear_stats
    call clear_census
    mov r12d, -6
.cz:
    mov r13d, -6
.cx:
    GEN gen_terrain, tbuf_a, r13d, r12d
    GEN gen_chunk, tbuf_b, r13d, r12d
    call cave_cells
    inc r13d
    cmp r13d, 6
    jl .cx
    inc r12d
    cmp r12d, 6
    jl .cz
    PROC_END

%define COUNT(id) dword [census + (id) * 4]
%define YMAX(id)  dword [ymax_of + (id) * 4]

TEST test_gen_caves, "gen: caves"
test_gen_caves:
    PROC_BEGIN
    mov dword [world_seed], TEST_SEED
    call survey
    SHOW n_carved, ST(N_CARVED)
    SHOW n_lava, ST(N_LAVALO)
    SHOW n_quiet, ST(N_QUIET)
    SHOW n_busy, ST(N_BUSY)
    SHOW n_breach, ST(N_BREACH)
    xor edx, edx
    cmp ST(N_CARVED), 20000
    setg dl
    CHECK "caves are carved into the land"
    xor edx, edx
    cmp ST(N_LAVALO), 100
    jl .lava_done
    cmp ST(N_LAVAHI), 0
    sete dl
.lava_done:
    CHECK "cave space below y = 12 holds lava, none above it"
    xor edx, edx
    cmp ST(N_QUIET), 8
    jl .regional_done
    cmp ST(N_BUSY), 4
    setge dl
.regional_done:
    CHECK "caves are regional: some chunks riddled, others nearly solid"
    xor edx, edx
    cmp ST(N_BREACH), 0
    sete dl
    CHECK "no cave opens into the sea"
    PROC_END

TEST test_gen_ores, "gen: ores"
test_gen_ores:
    PROC_BEGIN
    mov dword [world_seed], TEST_SEED
    call survey
    SHOW n_dirt, COUNT(B_DIRT)
    SHOW n_gravc, COUNT(B_GRAVEL)
    SHOW n_coal, COUNT(B_COAL_ORE)
    SHOW n_iron, COUNT(B_IRON_ORE)
    SHOW n_gold, COUNT(B_GOLD_ORE)
    SHOW n_diam, COUNT(B_DIAMOND_ORE)
    SHOW n_coal, YMAX(B_COAL_ORE)
    SHOW n_iron, YMAX(B_IRON_ORE)
    SHOW n_gold, YMAX(B_GOLD_ORE)
    SHOW n_diam, YMAX(B_DIAMOND_ORE)
    xor edx, edx
    mov eax, COUNT(B_COAL_ORE)
    cmp eax, COUNT(B_IRON_ORE)
    jle .counts_done
    mov eax, COUNT(B_IRON_ORE)
    cmp eax, COUNT(B_GOLD_ORE)
    jle .counts_done
    mov eax, COUNT(B_GOLD_ORE)
    cmp eax, COUNT(B_DIAMOND_ORE)
    jle .counts_done
    cmp COUNT(B_DIAMOND_ORE), 20
    setg dl
.counts_done:
    CHECK "each ore has its own abundance: coal > iron > gold > diamond"
    xor edx, edx
    cmp YMAX(B_COAL_ORE), 64
    jl .height_done
    cmp YMAX(B_IRON_ORE), 63
    jg .height_done
    cmp YMAX(B_IRON_ORE), 40
    jl .height_done
    cmp YMAX(B_GOLD_ORE), 31
    jg .height_done
    cmp YMAX(B_DIAMOND_ORE), 15
    jg .height_done
    mov edx, 1
.height_done:
    CHECK "iron stays below 64, gold below 32, diamond below 16"
    xor edx, edx
    cmp COUNT(B_DIRT), 5000
    jl .pocket_done
    cmp COUNT(B_GRAVEL), 3000
    setge dl
.pocket_done:
    CHECK "pockets of dirt and gravel lie underground"
    PROC_END

; ================================================================ same, seeds
TEST test_gen_seeds, "gen: seeds"
test_gen_seeds:
    PROC_BEGIN 16
    call clear_stats
    xor ebx, ebx                     ; chunk number
.chunk:
    mov dword [world_seed], TEST_SEED
    mov r12d, ebx
    sub r12d, 3
    GEN gen_chunk, tbuf_a, r12d, 7
    GEN gen_chunk, tbuf_b, r12d, 7
    lea rsi, [tbuf_a]
    lea rdi, [tbuf_b]
    mov ecx, CHUNK_CELLS
    repe cmpsb
    je .same
    inc ST(N_MISMATCH)
.same:
    mov dword [world_seed], OTHER_SEED
    GEN gen_chunk, tbuf_b, r12d, 7
    lea rsi, [tbuf_a]
    lea rdi, [tbuf_b]
    mov ecx, CHUNK_CELLS
    repe cmpsb
    jne .differs
    inc ST(N_HOLE)
.differs:
    ; below y = 32 an ore of one seed is the same ore in the other seed
    ; wherever that one has rock
    lea rsi, [tbuf_a]
    lea rdi, [tbuf_b]
    xor ecx, ecx
.cell:
    movzx eax, byte [rsi + rcx]
    movzx edx, byte [rdi + rcx]
    cmp eax, B_STONE
    jne .a_not_stone
    mov eax, 1
.a_not_stone:
    cmp eax, B_GOLD_ORE
    jb .a_rock
    cmp eax, B_COAL_ORE
    jbe .a_ore
.a_rock:
    cmp eax, B_DIAMOND_ORE
    je .a_ore
    cmp eax, B_STONE
    jne .next
    ; a is plain stone: b must not hold ore there
    cmp edx, B_DIAMOND_ORE
    je .bad
    cmp edx, B_GOLD_ORE
    jb .next
    cmp edx, B_COAL_ORE
    jbe .bad
    jmp .next
.a_ore:
    cmp edx, B_STONE
    je .bad
    cmp edx, B_DIAMOND_ORE
    je .b_ore
    cmp edx, B_GOLD_ORE
    jb .next
    cmp edx, B_COAL_ORE
    ja .next
.b_ore:
    inc ST(N_STONE0)
    cmp eax, edx
    je .next
.bad:
    inc ST(N_BREACH)
.next:
    inc ecx
    cmp ecx, 32 * 256
    jb .cell
    inc ebx
    cmp ebx, 6
    jb .chunk
    xor edx, edx
    cmp ST(N_MISMATCH), 0
    jne .same_done
    cmp ST(N_HOLE), 0
    sete dl
.same_done:
    CHECK "a seed always gives the same chunk, another seed another"
    SHOW n_match, ST(N_STONE0)
    xor edx, edx
    cmp ST(N_STONE0), 100
    jl .ore_done
    cmp ST(N_BREACH), 0
    sete dl
.ore_done:
    CHECK "ore veins lie in the same places in every world"
    mov dword [world_seed], TEST_SEED
    PROC_END

; ================================================================ far wall
; count solid cells at y = 90 and air cells at y 50 .. 100 of tbuf_a
wall_cells:
    xor ecx, ecx
    xor eax, eax
    lea r8, [tbuf_a]
.col:
    cmp byte [r8 + (90 << 8) + rcx], B_STONE
    je .solid
    cmp byte [r8 + (90 << 8) + rcx], B_DIRT
    je .solid
    cmp byte [r8 + (90 << 8) + rcx], B_GRASS
    jne .next
.solid:
    inc eax
.next:
    inc ecx
    cmp ecx, 256
    jb .col
    ret

TEST test_gen_far, "gen: far lands"
test_gen_far:
    PROC_BEGIN
    mov dword [world_seed], TEST_SEED
    call clear_stats
    xor ebx, ebx
.chunk:
    GEN gen_terrain, tbuf_a, ebx, ebx
    call wall_cells
    add ST(N_NEARSOLID), eax
    lea r12d, [rbx + FAR_CX]
    GEN gen_terrain, tbuf_a, r12d, ebx
    call wall_cells
    add ST(N_FARSOLID), eax
    lea rsi, [tbuf_a]
    mov ecx, 50 << 8
.air:
    cmp byte [rsi + rcx], B_AIR
    jne .full
    inc ST(N_FARAIR)
.full:
    inc ecx
    cmp ecx, 100 << 8
    jb .air
    inc ebx
    cmp ebx, 8
    jb .chunk
    SHOW n_far, ST(N_FARSOLID)
    SHOW n_far, ST(N_NEARSOLID)
    SHOW n_farair, ST(N_FARAIR)
    xor edx, edx
    cmp ST(N_FARSOLID), 8 * 256 / 3
    jl .wall_done
    mov eax, ST(N_NEARSOLID)
    add eax, eax
    cmp ST(N_FARSOLID), eax
    jl .wall_done
    cmp ST(N_FARAIR), 500
    setg dl
.wall_done:
    CHECK "past 12,550,821 the land becomes a tall wall full of holes"
    PROC_END

; ================================================================ population
; count every loaded cell by id into census; whole trees into N_TRUNKS
window_census:
    PROC_BEGIN
    call clear_census
    lea rbx, [chunk_slots]
    xor r15d, r15d
.slot:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .next_slot
    mov r12d, [rbx + CS_CX]
    shl r12d, CHUNK_BITS
    mov r13d, [rbx + CS_CZ]
    shl r13d, CHUNK_BITS
    xor esi, esi                     ; y << 8 | z << 4 | x
.cell:
    mov ecx, esi
    and ecx, 15
    add ecx, r12d
    mov r8d, esi
    shr r8d, 4
    and r8d, 15
    add r8d, r13d
    mov edx, esi
    shr edx, 8
    WINDEX eax, ecx, edx, r8d, r9d
    lea rcx, [world_blocks]
    movzx ecx, byte [rcx + rax]
    lea rdx, [census]
    inc dword [rdx + rcx * 4]
    ; a mushroom: an opaque block below it and light 13 or less
    cmp ecx, B_MUSH_BROWN
    je .mushroom
    cmp ecx, B_MUSH_RED
    jne .not_mushroom
.mushroom:
    cmp eax, 1 << WY_SHIFT
    jb .mush_bad
    lea rdx, [world_blocks]
    movzx edx, byte [rdx + rax - (1 << WY_SHIFT)]
    lea r9, [blk_flags]
    test dword [r9 + rdx * 4], BF_OPAQUE
    jz .mush_bad
    lea rdx, [world_light]
    movzx edx, byte [rdx + rax]
    cmp edx, 14 << 4                 ; sky light 13 at most
    jae .mush_bad
    and edx, 15
    cmp edx, 13
    jbe .not_mushroom
.mush_bad:
    inc ST(N_MUSHBAD)
.not_mushroom:
    ; a spring on a hillside: flow block above the sea beside sunlit air
    cmp ecx, B_WATER_FLOW
    jne .no_spring
    cmp esi, (SEA_LEVEL + 2) << 8
    jb .no_spring
    lea rdx, [world_light]
    lea r9, [world_blocks]
%macro OPEN_SIDE 1
    cmp byte [r9 + rax + (%1)], B_AIR
    jne %%no
    cmp byte [rdx + rax + (%1)], 0x80
    jb %%no
    inc ST(N_OUTSPRING)
%%no:
%endmacro
    cmp eax, 1
    jb .no_spring
    cmp eax, WCELLS - (1 << WY_SHIFT)
    jae .no_spring
    OPEN_SIDE -1
    OPEN_SIDE 1
    OPEN_SIDE -WSPAN
    OPEN_SIDE WSPAN
.no_spring:
    ; a trunk: log on dirt, 4 to 6 logs, then leaves
    cmp ecx, B_LOG
    jne .next_cell
    lea rcx, [world_blocks]
    cmp esi, 256
    jb .next_cell
    cmp byte [rcx + rax - (1 << WY_SHIFT)], B_DIRT
    jne .next_cell
    xor edi, edi                     ; height
.up:
    cmp byte [rcx + rax], B_LOG
    jne .top
    inc edi
    add eax, 1 << WY_SHIFT
    cmp eax, WCELLS
    jb .up
    jmp .next_cell
.top:
    cmp byte [rcx + rax], B_LEAVES
    jne .next_cell
    cmp edi, 4
    jl .next_cell
    cmp edi, 6
    jg .next_cell
    inc ST(N_TRUNKS)
.next_cell:
    inc esi
    cmp esi, CHUNK_CELLS
    jb .cell
.next_slot:
    add rbx, CSLOT_SIZE
    inc r15d
    cmp r15d, WCHUNKS * WCHUNKS
    jb .slot
    PROC_END

TEST test_gen_pop, "gen: population"
test_gen_pop:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 8
    call t_world
    call clear_stats
    call window_census
    SHOW n_log, COUNT(B_LOG)
    SHOW n_leaves, COUNT(B_LEAVES)
    SHOW n_trunks, ST(N_TRUNKS)
    mov eax, COUNT(B_DANDELION)
    add eax, COUNT(B_ROSE)
    mov ebx, eax
    SHOW n_flower, ebx
    mov eax, COUNT(B_MUSH_BROWN)
    add eax, COUNT(B_MUSH_RED)
    mov esi, eax
    SHOW n_mush, esi
    mov eax, COUNT(B_WATER_FLOW)
    add eax, COUNT(B_LAVA_FLOW)
    mov edi, eax
    SHOW n_spring, edi
    SHOW n_outside, ST(N_OUTSPRING)
    xor edx, edx
    cmp ST(N_TRUNKS), 100
    jl .tree_done
    cmp COUNT(B_LEAVES), 2000
    setge dl
.tree_done:
    CHECK "small trees: trunks of 4 to 6 logs under a leaf crown"
    xor edx, edx
    cmp COUNT(B_DANDELION), 20
    jl .flower_done
    cmp COUNT(B_ROSE), 5
    setge dl
.flower_done:
    CHECK "patches of dandelions and roses"
    xor edx, edx
    cmp COUNT(B_MUSH_BROWN), 5
    jl .mush_done
    cmp COUNT(B_MUSH_RED), 3
    setge dl
.mush_done:
    CHECK "patches of brown and red mushrooms"
    SHOW n_mushbad, ST(N_MUSHBAD)
    xor edx, edx
    cmp ST(N_MUSHBAD), 0
    sete dl
    CHECK "every mushroom generated can stay where it is"
    xor edx, edx
    cmp COUNT(B_WATER_FLOW), 5
    jl .spring_done
    cmp COUNT(B_LAVA_FLOW), 1
    setge dl
.spring_done:
    CHECK "water and lava springs in the rock"
    xor edx, edx
    cmp ST(N_OUTSPRING), 0
    setg dl
    CHECK "some springs pour out of hillsides"
    PROC_END

; ================================================================ map dump
; write the BMP of ecx x edx pixels waiting in [bmp] to path r8
write_map:
    PROC_BEGIN
    mov rbx, r8
    lea rdi, [bmp]
    mov word [rdi], 'BM'
    mov eax, ecx
    imul eax, edx
    shl eax, 2
    add eax, 54
    mov [rdi + 2], eax
    mov r12d, eax
    mov dword [rdi + 6], 0
    mov dword [rdi + 10], 54
    mov dword [rdi + 14], 40
    mov [rdi + 18], ecx
    neg edx
    mov [rdi + 22], edx
    mov dword [rdi + 26], 1 | (32 << 16)
    xor eax, eax
    mov [rdi + 30], eax
    mov [rdi + 34], eax
    mov [rdi + 38], eax
    mov [rdi + 42], eax
    mov [rdi + 46], eax
    mov [rdi + 50], eax
    mov rcx, rbx
    mov edx, r12d
    mov r8, rdi
    call file_write_atomic
    PROC_END

; the map pixels of chunk (ecx = map column, edx = map row) from tbuf_a
map_chunk:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    lea rsi, [tbuf_a]
    xor ebx, ebx
.column:
    mov edi, WORLD_H - 1
.down:
    mov eax, edi
    shl eax, 8
    or eax, ebx
    movzx eax, byte [rsi + rax]
    test eax, eax
    jnz .found
    dec edi
    jg .down
.found:
    mov ecx, ebx
    shr ecx, 4
    mov edx, r13d
    shl edx, 4
    add ecx, edx
    imul ecx, ecx, MAP_PX
    mov edx, r12d
    shl edx, 4
    add ecx, edx
    mov edx, ebx
    and edx, 15
    add ecx, edx                     ; pixel
    lea rdx, [map_id]
    mov [rdx + rcx], al
    ; under water remember the depth of the floor instead
    cmp eax, B_WATER
    jne .store
.floor:
    dec edi
    jle .store
    mov eax, edi
    shl eax, 8
    or eax, ebx
    cmp byte [rsi + rax], B_WATER
    je .floor
.store:
    lea rdx, [map_h]
    mov [rdx + rcx], dil
    inc ebx
    cmp ebx, 256
    jb .column
    PROC_END

; eax = colour eax scaled by ecx/256, clamped
shade:
    mov r8d, eax
    xor r9d, r9d                     ; result
    mov r10d, 16
.channel:
    mov eax, r8d
    mov r11d, ecx
    mov ecx, r10d
    shr eax, cl
    mov ecx, r11d
    and eax, 255
    imul eax, ecx
    shr eax, 8
    mov edx, 255
    cmp eax, edx
    cmovg eax, edx
    mov r11d, ecx
    mov ecx, r10d
    shl eax, cl
    mov ecx, r11d
    or r9d, eax
    sub r10d, 8
    jns .channel
    mov eax, r9d
    ret

map_colour:                          ; eax = colour of block id eax
    cmp eax, 18
    jbe .table
    cmp eax, B_DIAMOND_ORE
    jne .other
    mov eax, 0x40E0E0
    ret
.other:
    mov eax, 0xE040E0
    ret
.table:
    lea rdx, [map_colours]
    mov eax, [rdx + rax * 4]
    ret

TEST test_gen_map, "gen: map"
test_gen_map:
    PROC_BEGIN 16
    lea rcx, [env_map]
    lea rdx, [env_out]
    mov r8d, 15
    call GetEnvironmentVariableA
    test eax, eax
    jz .done
    mov dword [world_seed], TEST_SEED

    ; from above
    xor r12d, r12d                   ; row
.mz:
    xor r13d, r13d
.mx:
    mov r14d, r13d
    sub r14d, MAP_CHUNKS / 2
    mov r15d, r12d
    sub r15d, MAP_CHUNKS / 2
    GEN gen_chunk, tbuf_a, r14d, r15d
    mov ecx, r13d
    mov edx, r12d
    call map_chunk
    inc r13d
    cmp r13d, MAP_CHUNKS
    jb .mx
    inc r12d
    cmp r12d, MAP_CHUNKS
    jb .mz
    xor ebx, ebx                     ; pixel
.pixel:
    lea rsi, [map_h]
    movzx edi, byte [rsi + rbx]
    ; light from the west: brighter where the ground rises
    mov r12d, edi
    test ebx, ebx
    jz .flat
    movzx eax, byte [rsi + rbx - 1]
    sub r12d, eax
    jmp .slope
.flat:
    xor r12d, r12d
.slope:
    imul r12d, r12d, 14
    lea ecx, [rdi + rdi]
    add ecx, 90                      ; higher is lighter
    add ecx, r12d
    mov eax, 60
    cmp ecx, eax
    cmovl ecx, eax
    lea rsi, [map_id]
    movzx eax, byte [rsi + rbx]
    cmp eax, B_WATER
    jne .land
    lea ecx, [rdi * 4]
    add ecx, 10
.land:
    call map_colour
    call shade
    lea rsi, [bmp + 54]
    mov [rsi + rbx * 4], eax
    inc ebx
    cmp ebx, MAP_PX * MAP_PX
    jb .pixel
    mov ecx, MAP_PX
    mov edx, MAP_PX
    lea r8, [path_map]
    call write_map

    ; a cut along z = 184, two pixels per block of height
    xor r13d, r13d
.sx:
    mov r14d, r13d
    sub r14d, MAP_CHUNKS / 2
    GEN gen_chunk, tbuf_a, r14d, 11
    xor ebx, ebx                     ; y << 4 | x
.cut:
    mov eax, ebx
    shr eax, 4
    shl eax, 8
    mov ecx, ebx
    and ecx, 15
    or eax, ecx
    or eax, 8 << 4
    lea rsi, [tbuf_a]
    movzx eax, byte [rsi + rax]
    mov edi, eax
    call map_colour
    mov ecx, ebx
    shr ecx, 4                       ; y
    test edi, edi
    jnz .block
    cmp ecx, SEA_LEVEL
    jg .block
    mov eax, 0x181018                ; a cave
.block:
    mov edx, WORLD_H - 1
    sub edx, ecx
    add edx, edx                     ; picture row
    imul edx, edx, MAP_PX
    mov ecx, r13d
    shl ecx, 4
    add edx, ecx
    mov ecx, ebx
    and ecx, 15
    add edx, ecx
    lea rsi, [bmp + 54]
    mov [rsi + rdx * 4], eax
    mov [rsi + rdx * 4 + MAP_PX * 4], eax
    inc ebx
    cmp ebx, WORLD_H * 16
    jb .cut
    inc r13d
    cmp r13d, MAP_CHUNKS
    jb .sx
    mov ecx, MAP_PX
    mov edx, SLICE_H
    lea r8, [path_slice]
    call write_map
.done:
    PROC_END
