; Blockcraft ASM - block registry: one 128-byte row per block id (BR_* in
; structs.inc), filled from spec/blocks_items_recipes.md. Owner: ARCH (data).
; Callbacks start at 0; each package installs its own in an INIT hook with
; blk_set_cb. Packages may also patch the fields they own (see
; ARCHITECTURE.md "Registry fields"); blk_rebuild runs after all INIT hooks
; and copies the hot fields into the packed tables below.
%include "common.inc"

global blk_rows, blk_rows_ptr, blk_flags, blk_shape, blk_opacity, blk_emit
global blk_tiles, blk_set_cb, blk_rebuild, blk_name

%define CUBE    (BF_SOLID | BF_OPAQUE | BF_TARGET)
%define PLANT   (BF_TARGET | BF_SUPPORT | BF_INSTANT | BF_NODROP_WATER | BF_RTICK | BF_SEETHRU)
%define FLUID_W (BF_LIQUID | BF_WATER | BF_REPLACEABLE)
%define FLUID_L (BF_LIQUID | BF_LAVA | BF_REPLACEABLE)

; BLOCK id, "name", hardness, flags, tile top, bottom, side, front, shape,
;       emit, opacity, tool, tier, material, drop, min, max, chance%,
;       fire spread, flammability, blast resistance
%macro BLOCK 21
%if ($ - blk_rows) != (%1) * BR_SIZE
    %error block row %1 is out of order
%endif
    dq %%name
    dd %3
    dd %4
    db %5, %6, %7, %8
    db %9, %10, %11, %12
    db %13, %14, %16, %17
    dw %15
    db %18, %19
    db %20, 0, 0, 0
    dd %21
    times BR_SIZE - 40 db 0
    [section .rdata]
    %%name: db %2, 0
    __?SECT?__
%endmacro

; same tile on all faces
%define T4(t) t, t, t, t

section .data
align 16
blk_rows:
BLOCK  0, "Air",            0.0, BF_REPLACEABLE, T4(T_NONE), SH_NONE, 0, 0, TOOL_NONE, TIER_ANY, MAT_NONE, 0, 0, 0, 0, 0, 0, 0.0
BLOCK  1, "Stone",          1.5, CUBE, T4(T_STONE), SH_CUBE, 0, 15, TOOL_PICK, TIER_WOOD, MAT_STONE, B_COBBLE, 1, 1, 0, 0, 0, 30.0
BLOCK  2, "Grass",          0.6, CUBE | BF_RTICK, T_GRASS_TOP, T_DIRT, T_GRASS_SIDE, T_GRASS_SIDE, SH_CUBE, 0, 15, TOOL_SHOVEL, TIER_ANY, MAT_GRASS, B_DIRT, 1, 1, 0, 0, 0, 3.0
BLOCK  3, "Dirt",           0.5, CUBE, T4(T_DIRT), SH_CUBE, 0, 15, TOOL_SHOVEL, TIER_ANY, MAT_GRAVEL, B_DIRT, 1, 1, 0, 0, 0, 2.5
BLOCK  4, "Cobblestone",    2.0, CUBE, T4(T_COBBLE), SH_CUBE, 0, 15, TOOL_PICK, TIER_WOOD, MAT_STONE, B_COBBLE, 1, 1, 0, 0, 0, 30.0
BLOCK  5, "Planks",         2.0, CUBE | BF_FLAMMABLE, T4(T_PLANKS), SH_CUBE, 0, 15, TOOL_AXE, TIER_ANY, MAT_WOOD, B_PLANKS, 1, 1, 0, 5, 20, 15.0
BLOCK  6, "Sapling",        0.0, PLANT, T4(T_SAPLING), SH_CROSS, 0, 0, TOOL_NONE, TIER_ANY, MAT_GRASS, B_SAPLING, 1, 1, 0, 0, 0, 0.0
BLOCK  7, "Bedrock",       -1.0, CUBE, T4(T_BEDROCK), SH_CUBE, 0, 15, TOOL_NONE, TIER_NEVER, MAT_STONE, 0, 0, 0, 0, 0, 0, 18000000.0
BLOCK  8, "Water",        100.0, FLUID_W, T4(T_WATER_FLOW), SH_LIQUID, 0, 3, TOOL_NONE, TIER_NEVER, MAT_NONE, 0, 0, 0, 0, 0, 0, 500.0
BLOCK  9, "Water",        100.0, FLUID_W, T4(T_WATER), SH_LIQUID, 0, 3, TOOL_NONE, TIER_NEVER, MAT_NONE, 0, 0, 0, 0, 0, 0, 500.0
BLOCK 10, "Lava",         100.0, FLUID_L, T4(T_LAVA_FLOW), SH_LIQUID, 15, 15, TOOL_NONE, TIER_NEVER, MAT_NONE, 0, 0, 0, 0, 0, 0, 500.0
BLOCK 11, "Lava",         100.0, FLUID_L, T4(T_LAVA), SH_LIQUID, 15, 15, TOOL_NONE, TIER_NEVER, MAT_NONE, 0, 0, 0, 0, 0, 0, 500.0
BLOCK 12, "Sand",           0.5, CUBE | BF_GRAVITY, T4(T_SAND), SH_CUBE, 0, 15, TOOL_SHOVEL, TIER_ANY, MAT_SAND, B_SAND, 1, 1, 0, 0, 0, 2.5
BLOCK 13, "Gravel",         0.6, CUBE | BF_GRAVITY, T4(T_GRAVEL), SH_CUBE, 0, 15, TOOL_SHOVEL, TIER_ANY, MAT_GRAVEL, B_GRAVEL, 1, 1, 0, 0, 0, 3.0
BLOCK 14, "Gold Ore",       3.0, CUBE, T4(T_GOLD_ORE), SH_CUBE, 0, 15, TOOL_PICK, TIER_IRON, MAT_STONE, B_GOLD_ORE, 1, 1, 0, 0, 0, 15.0
BLOCK 15, "Iron Ore",       3.0, CUBE, T4(T_IRON_ORE), SH_CUBE, 0, 15, TOOL_PICK, TIER_STONE, MAT_STONE, B_IRON_ORE, 1, 1, 0, 0, 0, 15.0
BLOCK 16, "Coal Ore",       3.0, CUBE, T4(T_COAL_ORE), SH_CUBE, 0, 15, TOOL_PICK, TIER_WOOD, MAT_STONE, I_COAL, 1, 1, 0, 0, 0, 15.0
BLOCK 17, "Log",            2.0, CUBE | BF_FLAMMABLE, T_LOG_TOP, T_LOG_TOP, T_LOG_SIDE, T_LOG_SIDE, SH_CUBE, 0, 15, TOOL_AXE, TIER_ANY, MAT_WOOD, B_LOG, 1, 1, 0, 5, 5, 10.0
BLOCK 18, "Leaves",         0.2, BF_SOLID | BF_TARGET | BF_RTICK | BF_SEETHRU | BF_FLAMMABLE, T4(T_LEAVES), SH_CUBE, 0, 1, TOOL_NONE, TIER_ANY, MAT_GRASS, B_SAPLING, 1, 1, 10, 30, 60, 1.0
BLOCK 19, "Sponge",         0.6, CUBE, T4(T_SPONGE), SH_CUBE, 0, 15, TOOL_NONE, TIER_ANY, MAT_GRASS, B_SPONGE, 1, 1, 0, 0, 0, 3.0
BLOCK 20, "Glass",          0.3, BF_SOLID | BF_TARGET | BF_SEETHRU, T4(T_GLASS), SH_CUBE, 0, 0, TOOL_NONE, TIER_ANY, MAT_GLASS, 0, 0, 0, 0, 0, 0, 1.5
%assign c 0
%rep 16
    %if c == 0
        %define CNAME "Red Cloth"
    %elif c == 1
        %define CNAME "Orange Cloth"
    %elif c == 2
        %define CNAME "Yellow Cloth"
    %elif c == 3
        %define CNAME "Chartreuse Cloth"
    %elif c == 4
        %define CNAME "Green Cloth"
    %elif c == 5
        %define CNAME "Spring Green Cloth"
    %elif c == 6
        %define CNAME "Cyan Cloth"
    %elif c == 7
        %define CNAME "Capri Cloth"
    %elif c == 8
        %define CNAME "Ultramarine Cloth"
    %elif c == 9
        %define CNAME "Purple Cloth"
    %elif c == 10
        %define CNAME "Violet Cloth"
    %elif c == 11
        %define CNAME "Magenta Cloth"
    %elif c == 12
        %define CNAME "Rose Cloth"
    %elif c == 13
        %define CNAME "Dark Gray Cloth"
    %elif c == 14
        %define CNAME "Light Gray Cloth"
    %else
        %define CNAME "White Cloth"
    %endif
BLOCK B_CLOTH + c, CNAME, 0.8, CUBE | BF_FLAMMABLE, T4(T_CLOTH + c), SH_CUBE, 0, 15, TOOL_NONE, TIER_ANY, MAT_CLOTH, B_CLOTH + c, 1, 1, 0, 30, 60, 4.0
    %assign c c + 1
%endrep
BLOCK 37, "Dandelion",      0.0, PLANT, T4(T_DANDELION), SH_CROSS, 0, 0, TOOL_NONE, TIER_ANY, MAT_GRASS, B_DANDELION, 1, 1, 0, 0, 0, 0.0
BLOCK 38, "Rose",           0.0, PLANT, T4(T_ROSE), SH_CROSS, 0, 0, TOOL_NONE, TIER_ANY, MAT_GRASS, B_ROSE, 1, 1, 0, 0, 0, 0.0
BLOCK 39, "Brown Mushroom", 0.0, PLANT, T4(T_MUSH_BROWN), SH_CROSS, 1, 0, TOOL_NONE, TIER_ANY, MAT_GRASS, B_MUSH_BROWN, 1, 1, 0, 0, 0, 0.0
BLOCK 40, "Red Mushroom",   0.0, PLANT, T4(T_MUSH_RED), SH_CROSS, 0, 0, TOOL_NONE, TIER_ANY, MAT_GRASS, B_MUSH_RED, 1, 1, 0, 0, 0, 0.0
BLOCK 41, "Gold Block",     3.0, CUBE, T4(T_GOLD_BLOCK), SH_CUBE, 0, 15, TOOL_PICK, TIER_IRON, MAT_STONE, B_GOLD_BLOCK, 1, 1, 0, 0, 0, 30.0
BLOCK 42, "Iron Block",     5.0, CUBE, T4(T_IRON_BLOCK), SH_CUBE, 0, 15, TOOL_PICK, TIER_STONE, MAT_STONE, B_IRON_BLOCK, 1, 1, 0, 0, 0, 30.0
BLOCK 43, "Double Slab",    2.0, CUBE, T_SLAB_TOP, T_SLAB_TOP, T_SLAB_SIDE, T_SLAB_SIDE, SH_CUBE, 0, 15, TOOL_PICK, TIER_WOOD, MAT_STONE, B_SLAB, 1, 1, 0, 0, 0, 30.0
BLOCK 44, "Slab",           2.0, BF_SOLID | BF_TARGET, T_SLAB_TOP, T_SLAB_TOP, T_SLAB_SIDE, T_SLAB_SIDE, SH_SLAB, 0, 15, TOOL_PICK, TIER_WOOD, MAT_STONE, B_SLAB, 1, 1, 0, 0, 0, 30.0
BLOCK 45, "Bricks",         2.0, CUBE, T4(T_BRICK), SH_CUBE, 0, 15, TOOL_NONE, TIER_WOOD, MAT_STONE, B_BRICK, 1, 1, 0, 0, 0, 30.0
BLOCK 46, "TNT",            0.0, CUBE | BF_FLAMMABLE | BF_INSTANT, T_TNT_TOP, T_TNT_BOTTOM, T_TNT_SIDE, T_TNT_SIDE, SH_CUBE, 0, 15, TOOL_NONE, TIER_ANY, MAT_GRASS, 0, 0, 0, 0, 15, 100, 0.0
BLOCK 47, "Bookshelf",      1.5, CUBE | BF_FLAMMABLE, T_PLANKS, T_PLANKS, T_BOOKSHELF, T_BOOKSHELF, SH_CUBE, 0, 15, TOOL_AXE, TIER_ANY, MAT_WOOD, 0, 0, 0, 0, 30, 20, 7.5
BLOCK 48, "Mossy Cobblestone", 2.0, CUBE, T4(T_MOSSY), SH_CUBE, 0, 15, TOOL_PICK, TIER_WOOD, MAT_STONE, B_MOSSY, 1, 1, 0, 0, 0, 30.0
BLOCK 49, "Obsidian",      10.0, CUBE, T4(T_OBSIDIAN), SH_CUBE, 0, 15, TOOL_NONE, TIER_DIAMOND, MAT_STONE, B_COBBLE, 1, 1, 0, 0, 0, 30.0
BLOCK 50, "Torch",          0.0, BF_TARGET | BF_SUPPORT | BF_INSTANT | BF_SEETHRU, T4(T_TORCH), SH_TORCH, 14, 0, TOOL_NONE, TIER_ANY, MAT_WOOD, B_TORCH, 1, 1, 0, 0, 0, 0.0
BLOCK 51, "Fire",           0.0, BF_TARGET | BF_REPLACEABLE | BF_RTICK | BF_SEETHRU | BF_INSTANT, T4(T_FIRE), SH_FIRE, 15, 0, TOOL_NONE, TIER_ANY, MAT_NONE, 0, 0, 0, 0, 0, 0, 0.0
BLOCK 52, "Water Spring",   0.0, CUBE | BF_RTICK, T4(T_SPRING_WATER), SH_CUBE, 0, 15, TOOL_NONE, TIER_NEVER, MAT_STONE, 0, 0, 0, 0, 0, 0, 30.0
BLOCK 53, "Lava Spring",    0.0, CUBE | BF_RTICK, T4(T_SPRING_LAVA), SH_CUBE, 15, 15, TOOL_NONE, TIER_NEVER, MAT_STONE, 0, 0, 0, 0, 0, 0, 30.0
BLOCK 54, "Chest",          2.5, CUBE | BF_TILEENT, T_CHEST_TOP, T_CHEST_TOP, T_CHEST_SIDE, T_CHEST_FRONT, SH_CUBE, 0, 15, TOOL_AXE, TIER_ANY, MAT_WOOD, B_CHEST, 1, 1, 0, 0, 0, 12.5
BLOCK 55, "Gear",           0.5, BF_SEETHRU, T4(T_GEAR), SH_GEAR, 0, 0, TOOL_NONE, TIER_NEVER, MAT_NONE, 0, 0, 0, 0, 0, 0, 2.5
BLOCK 56, "Diamond Ore",    3.0, CUBE, T4(T_DIAMOND_ORE), SH_CUBE, 0, 15, TOOL_PICK, TIER_IRON, MAT_STONE, I_DIAMOND, 1, 1, 0, 0, 0, 15.0
BLOCK 57, "Diamond Block",  5.0, CUBE, T4(T_DIAMOND_BLOCK), SH_CUBE, 0, 15, TOOL_PICK, TIER_IRON, MAT_STONE, B_DIAMOND_BLOCK, 1, 1, 0, 0, 0, 30.0
BLOCK 58, "Crafting Table", 2.5, CUBE | BF_FLAMMABLE, T_BENCH_TOP, T_PLANKS, T_BENCH_SIDE, T_BENCH_FRONT, SH_CUBE, 0, 15, TOOL_NONE, TIER_ANY, MAT_WOOD, B_WORKBENCH, 1, 1, 0, 5, 20, 12.5
BLOCK 59, "Crops",          0.0, PLANT, T4(T_CROPS), SH_CROPS, 0, 0, TOOL_NONE, TIER_ANY, MAT_GRASS, 0, 0, 0, 0, 0, 0, 0.0
BLOCK 60, "Farmland",       0.6, BF_SOLID | BF_TARGET | BF_RTICK, T_FARMLAND_DRY, T_DIRT, T_DIRT, T_DIRT, SH_FARMLAND, 0, 15, TOOL_NONE, TIER_ANY, MAT_GRAVEL, B_DIRT, 1, 1, 0, 0, 0, 3.0
BLOCK 61, "Furnace",        3.5, CUBE | BF_TILEENT, T_FURNACE_TOP, T_FURNACE_TOP, T_FURNACE_SIDE, T_FURNACE_FRONT, SH_CUBE, 0, 15, TOOL_NONE, TIER_WOOD, MAT_STONE, B_FURNACE, 1, 1, 0, 0, 0, 17.5
BLOCK 62, "Lit Furnace",    3.5, CUBE | BF_TILEENT, T_FURNACE_TOP, T_FURNACE_TOP, T_FURNACE_SIDE, T_FURNACE_LIT, SH_CUBE, 13, 15, TOOL_NONE, TIER_WOOD, MAT_STONE, B_FURNACE_LIT, 1, 1, 0, 0, 0, 17.5
BLOCK 63, "Sign",           1.0, BF_SOLID | BF_TARGET | BF_TILEENT | BF_SEETHRU, T4(T_PLANKS), SH_SIGN, 0, 0, TOOL_NONE, TIER_ANY, MAT_WOOD, I_SIGN, 1, 1, 0, 0, 0, 5.0
BLOCK 64, "Wooden Door",    3.0, BF_SOLID | BF_TARGET | BF_SEETHRU, T_DOOR_TOP, T_DOOR_BOTTOM, T_DOOR_BOTTOM, T_DOOR_BOTTOM, SH_DOOR, 0, 0, TOOL_NONE, TIER_ANY, MAT_WOOD, I_DOOR, 1, 1, 0, 0, 0, 15.0
BLOCK 65, "Ladder",         0.4, BF_TARGET | BF_SUPPORT | BF_CLIMB | BF_SEETHRU, T4(T_LADDER), SH_LADDER, 0, 0, TOOL_NONE, TIER_ANY, MAT_WOOD, B_LADDER, 1, 1, 0, 0, 0, 2.0
    ; ids 66..255 do not exist: no name, no shape
    times (BLOCK_IDS - NUM_BLOCKS) * BR_SIZE db 0

blk_rows_ptr:   dq blk_rows

section .bss
alignb 16
blk_flags:      resd BLOCK_IDS          ; BR_FLAGS of every id
blk_tiles:      resb BLOCK_IDS * 4      ; top, bottom, side, front
blk_shape:      resb BLOCK_IDS
blk_opacity:    resb BLOCK_IDS
blk_emit:       resb BLOCK_IDS

section .rdata
s_unknown:      db "?", 0

section .text

; install callback: ecx = block id, edx = field offset (BR_RTICK ...), r8 = fn
blk_set_cb:
    movzx eax, cl
    shl eax, 7
    add rax, [blk_rows_ptr]
    mov edx, edx
    mov [rax + rdx], r8
    ret

; rax = name of block ecx ("?" if it has none). leaf
blk_name:
    movzx eax, cl
    shl eax, 7
    add rax, [blk_rows_ptr]
    mov rax, [rax + BR_NAME]
    test rax, rax
    jnz .done
    lea rax, [s_unknown]
.done:
    ret

; copy the hot fields of every row into the packed tables
blk_rebuild:
    PROC_BEGIN
    lea rsi, [blk_rows]
    xor ebx, ebx
.row:
    mov eax, [rsi + BR_FLAGS]
    lea rdx, [blk_flags]
    mov [rdx + rbx * 4], eax
    mov eax, [rsi + BR_TTOP]
    lea rdx, [blk_tiles]
    mov [rdx + rbx * 4], eax
    mov al, [rsi + BR_SHAPE]
    cmp qword [rsi + BR_NAME], 0
    jne .named
    mov al, SH_NONE                  ; unknown ids are never drawn
.named:
    lea rdx, [blk_shape]
    mov [rdx + rbx], al
    mov al, [rsi + BR_OPACITY]
    lea rdx, [blk_opacity]
    mov [rdx + rbx], al
    mov al, [rsi + BR_EMIT]
    lea rdx, [blk_emit]
    mov [rdx + rbx], al
    add rsi, BR_SIZE
    inc ebx
    cmp ebx, BLOCK_IDS
    jb .row
    PROC_END
