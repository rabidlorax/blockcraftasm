; Blockcraft ASM - block ids (spec/blocks_items_recipes.md section 1), block
; flags, shapes, tools and texture tile numbers. Owner: ARCH.
; Tile numbers (T_*) may be ADDED by ART-BLOCKS in the free range 96..239.
%ifndef BLOCKS_INC
%define BLOCKS_INC

%define B_AIR            0
%define B_STONE          1
%define B_GRASS          2
%define B_DIRT           3
%define B_COBBLE         4
%define B_PLANKS         5
%define B_SAPLING        6
%define B_BEDROCK        7
%define B_WATER_FLOW     8
%define B_WATER          9               ; still water
%define B_LAVA_FLOW      10
%define B_LAVA           11              ; still lava
%define B_SAND           12
%define B_GRAVEL         13
%define B_GOLD_ORE       14
%define B_IRON_ORE       15
%define B_COAL_ORE       16
%define B_LOG            17
%define B_LEAVES         18
%define B_SPONGE         19
%define B_GLASS          20
%define B_CLOTH          21              ; 21..36: red orange yellow chartreuse
                                         ; green spring-green cyan capri
                                         ; ultramarine purple violet magenta
                                         ; rose dark-gray light-gray white
%define B_CLOTH_LGRAY    35
%define B_CLOTH_WHITE    36
%define B_DANDELION      37
%define B_ROSE           38
%define B_MUSH_BROWN     39
%define B_MUSH_RED       40
%define B_GOLD_BLOCK     41
%define B_IRON_BLOCK     42
%define B_DOUBLE_SLAB    43
%define B_SLAB           44
%define B_BRICK          45
%define B_TNT            46
%define B_BOOKSHELF      47
%define B_MOSSY          48
%define B_OBSIDIAN       49
%define B_TORCH          50
%define B_FIRE           51
%define B_WATER_SPRING   52              ; Indev infinite water source
%define B_LAVA_SPRING    53              ; Indev infinite lava source
%define B_CHEST          54
%define B_GEAR           55
%define B_DIAMOND_ORE    56
%define B_DIAMOND_BLOCK  57
%define B_WORKBENCH      58
%define B_CROPS          59
%define B_FARMLAND       60
%define B_FURNACE        61
%define B_FURNACE_LIT    62
%define B_SIGN           63
%define B_DOOR           64
%define B_LADDER         65
%define NUM_BLOCKS       66
%define BLOCK_IDS        256             ; registry tables are this long

; ---------------------------------------------------------------- flags (blk_flags)
%define BF_SOLID         0x0001          ; stops entities
%define BF_OPAQUE        0x0002          ; full opaque cube: hides neighbours, suffocates
%define BF_TARGET        0x0004          ; the crosshair can select it
%define BF_REPLACEABLE   0x0008          ; placing a block may overwrite it
%define BF_LIQUID        0x0010
%define BF_WATER         0x0020
%define BF_LAVA          0x0040
%define BF_RTICK         0x0080          ; receives random ticks
%define BF_SEETHRU       0x0100          ; texture has transparent texels (0)
%define BF_FLAMMABLE     0x0200
%define BF_GRAVITY       0x0400          ; sand, gravel
%define BF_SUPPORT       0x0800          ; needs a supporting block (plants, torch...)
%define BF_CLIMB         0x1000          ; ladder
%define BF_TILEENT       0x2000          ; has a block entity (chest, furnace, sign)
%define BF_INSTANT       0x4000          ; breaks at once (hardness 0)
%define BF_NODROP_WATER  0x8000          ; flowing fluids destroy it (no drop)

; ---------------------------------------------------------------- shapes (blk_shape)
%define SH_CUBE          0               ; drawn by the ray caster directly
%define SH_NONE          1               ; air: never drawn
%define SH_CROSS         2               ; sapling, flowers, mushrooms
%define SH_LIQUID        3               ; water, lava (sloped surface by data)
%define SH_TORCH         4
%define SH_SLAB          5               ; lower half
%define SH_FARMLAND      6               ; 15/16 high
%define SH_FIRE          7
%define SH_CROPS         8               ; 4 crossed planes, 8 stages
%define SH_DOOR          9
%define SH_LADDER        10
%define SH_SIGN          11
%define SH_GEAR          12              ; overlay on neighbouring faces

; ---------------------------------------------------------------- tools
%define TOOL_NONE        0
%define TOOL_PICK        1
%define TOOL_SHOVEL      2
%define TOOL_AXE         3
%define TOOL_SWORD       4
%define TOOL_HOE         5
; harvest tier: minimum pickaxe tier for a drop
%define TIER_ANY         0
%define TIER_WOOD        1
%define TIER_STONE       2
%define TIER_IRON        3
%define TIER_DIAMOND     4
%define TIER_NEVER       255

; ---------------------------------------------------------------- material sounds
%define MAT_STONE        0
%define MAT_WOOD         1
%define MAT_GRAVEL       2
%define MAT_GRASS        3
%define MAT_CLOTH        4
%define MAT_SAND         5
%define MAT_GLASS        6
%define MAT_NONE         7

; ---------------------------------------------------------------- block tiles
; 16x16 tiles in the block atlas `tiles` (256 tiles x 256 texels, 0x00RRGGBB,
; texel 0 = transparent). Item icons are in `item_tiles`, tile = item id - 256.
%define T_NONE           0
%define T_STONE          1
%define T_GRASS_TOP      2
%define T_GRASS_SIDE     3
%define T_DIRT           4
%define T_COBBLE         5
%define T_PLANKS         6
%define T_SAPLING        7
%define T_BEDROCK        8
%define T_WATER          9
%define T_LAVA           10
%define T_SAND           11
%define T_GRAVEL         12
%define T_GOLD_ORE       13
%define T_IRON_ORE       14
%define T_COAL_ORE       15
%define T_LOG_TOP        16
%define T_LOG_SIDE       17
%define T_LEAVES         18
%define T_SPONGE         19
%define T_GLASS          20
%define T_CLOTH          21              ; 21..36, same order as the block ids
%define T_DANDELION      37
%define T_ROSE           38
%define T_MUSH_BROWN     39
%define T_MUSH_RED       40
%define T_GOLD_BLOCK     41
%define T_IRON_BLOCK     42
%define T_SLAB_TOP       43
%define T_SLAB_SIDE      44
%define T_BRICK          45
%define T_TNT_TOP        46
%define T_TNT_SIDE       47
%define T_TNT_BOTTOM     48
%define T_BOOKSHELF      49
%define T_MOSSY          50
%define T_OBSIDIAN       51
%define T_TORCH          52
%define T_FIRE           53
%define T_CHEST_TOP      54
%define T_CHEST_SIDE     55
%define T_CHEST_FRONT    56
%define T_GEAR           57
%define T_DIAMOND_ORE    58
%define T_DIAMOND_BLOCK  59
%define T_BENCH_TOP      60
%define T_BENCH_SIDE     61
%define T_BENCH_FRONT    62
%define T_CROPS          63              ; 63..70, stage 0..7
%define T_FARMLAND_DRY   71
%define T_FARMLAND_WET   72
%define T_FURNACE_TOP    73
%define T_FURNACE_SIDE   74
%define T_FURNACE_FRONT  75
%define T_FURNACE_LIT    76
%define T_DOOR_TOP       77
%define T_DOOR_BOTTOM    78
%define T_LADDER         79
%define T_WATER_FLOW     80
%define T_LAVA_FLOW      81
%define T_LEAVES_FAST    82              ; opaque leaves for Fast graphics
%define T_CHEST_L_FRONT  83              ; large chest halves
%define T_CHEST_R_FRONT  84
%define T_CHEST_L_BACK   85
%define T_CHEST_R_BACK   86
%define T_SIGN_POST      87
%define T_SPRING_WATER   88
%define T_SPRING_LAVA    89
%define T_SIGN_BOARD     96              ; a sign's board
                                         ; 97..239 free for ART-BLOCKS
%define T_CRACK          240             ; 240..249 crack stages 0..9
%define T_PARTICLES      250             ; 250..255 particle sheets
%define NUM_TILES        256

%endif
