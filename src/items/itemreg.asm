; Blockcraft ASM - item registry: one 64-byte row per item id 256..327
; (IR_* in structs.inc), from spec/blocks_items_recipes.md sections 3-5.
; Owner: ARCH (data). IR_USE callbacks are installed by INIT hooks of the
; owning packages (see ARCHITECTURE.md). Block ids 1..255 are items too:
; they stack to 64 and place themselves.
%include "common.inc"

global itm_rows, itm_rows_base, item_max_stack, item_name, item_is_tool

; ITEM id, "name", stack, flags, tool, tier, uses, attack, heal, speed,
;      places block, armour slot, armour points
%macro ITEM 13
%if ($ - itm_rows) != ((%1) - I_FIRST) * IR_SIZE
    %error item row %1 is out of order
%endif
    dq %%name
    db %3, %4, %5, %6
    dw %7
    db %8, %9
    dd %10
    dw %11
    db %12, %13
    dq 0                                 ; IR_USE
    times IR_SIZE - 32 db 0
    [section .rdata]
    %%name: db %2, 0
    __?SECT?__
%endmacro

%define TL IF_TOOL
%define FD IF_FOOD
%define AR (IF_ARMOR | IF_TOOL)

section .data
align 16
itm_rows:
ITEM 256, "Iron Shovel",      1, TL, TOOL_SHOVEL, TIER_IRON,    129, 3, 0, 6.0, 0, 0, 0
ITEM 257, "Iron Pickaxe",     1, TL, TOOL_PICK,   TIER_IRON,    129, 4, 0, 6.0, 0, 0, 0
ITEM 258, "Iron Axe",         1, TL, TOOL_AXE,    TIER_IRON,    129, 5, 0, 6.0, 0, 0, 0
ITEM 259, "Flint and Steel",  1, TL, TOOL_NONE,   TIER_ANY,      65, 1, 0, 1.0, 0, 0, 0
ITEM 260, "Apple",            1, FD, TOOL_NONE,   TIER_ANY,       0, 1, 4, 1.0, 0, 0, 0
ITEM 261, "Bow",              1, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 262, "Arrow",           64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 263, "Coal",            64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 264, "Diamond",         64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 265, "Iron Ingot",      64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 266, "Gold Ingot",      64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 267, "Iron Sword",       1, TL, TOOL_SWORD,  TIER_IRON,    129, 8, 0, 1.5, 0, 0, 0
ITEM 268, "Wooden Sword",     1, TL, TOOL_SWORD,  TIER_WOOD,     33, 4, 0, 1.5, 0, 0, 0
ITEM 269, "Wooden Shovel",    1, TL, TOOL_SHOVEL, TIER_WOOD,     33, 1, 0, 2.0, 0, 0, 0
ITEM 270, "Wooden Pickaxe",   1, TL, TOOL_PICK,   TIER_WOOD,     33, 2, 0, 2.0, 0, 0, 0
ITEM 271, "Wooden Axe",       1, TL, TOOL_AXE,    TIER_WOOD,     33, 3, 0, 2.0, 0, 0, 0
ITEM 272, "Stone Sword",      1, TL, TOOL_SWORD,  TIER_STONE,    65, 6, 0, 1.5, 0, 0, 0
ITEM 273, "Stone Shovel",     1, TL, TOOL_SHOVEL, TIER_STONE,    65, 2, 0, 4.0, 0, 0, 0
ITEM 274, "Stone Pickaxe",    1, TL, TOOL_PICK,   TIER_STONE,    65, 3, 0, 4.0, 0, 0, 0
ITEM 275, "Stone Axe",        1, TL, TOOL_AXE,    TIER_STONE,    65, 4, 0, 4.0, 0, 0, 0
ITEM 276, "Diamond Sword",    1, TL, TOOL_SWORD,  TIER_DIAMOND, 513, 10, 0, 1.5, 0, 0, 0
ITEM 277, "Diamond Shovel",   1, TL, TOOL_SHOVEL, TIER_DIAMOND, 513, 4, 0, 8.0, 0, 0, 0
ITEM 278, "Diamond Pickaxe",  1, TL, TOOL_PICK,   TIER_DIAMOND, 513, 5, 0, 8.0, 0, 0, 0
ITEM 279, "Diamond Axe",      1, TL, TOOL_AXE,    TIER_DIAMOND, 513, 6, 0, 8.0, 0, 0, 0
ITEM 280, "Stick",           64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 281, "Bowl",            64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 282, "Mushroom Stew",    1, FD, TOOL_NONE,   TIER_ANY,       0, 1, 10, 1.0, 0, 0, 0
ITEM 283, "Golden Sword",     1, TL, TOOL_SWORD,  TIER_WOOD,     33, 4, 0, 1.5, 0, 0, 0
ITEM 284, "Golden Shovel",    1, TL, TOOL_SHOVEL, TIER_WOOD,     33, 1, 0, 2.0, 0, 0, 0
ITEM 285, "Golden Pickaxe",   1, TL, TOOL_PICK,   TIER_WOOD,     33, 2, 0, 2.0, 0, 0, 0
ITEM 286, "Golden Axe",       1, TL, TOOL_AXE,    TIER_WOOD,     33, 3, 0, 2.0, 0, 0, 0
ITEM 287, "String",          64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 288, "Feather",         64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 289, "Sulphur",         64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 290, "Wooden Hoe",       1, TL, TOOL_HOE,    TIER_WOOD,     33, 1, 0, 1.0, 0, 0, 0
ITEM 291, "Stone Hoe",        1, TL, TOOL_HOE,    TIER_STONE,    65, 1, 0, 1.0, 0, 0, 0
ITEM 292, "Iron Hoe",         1, TL, TOOL_HOE,    TIER_IRON,    129, 1, 0, 1.0, 0, 0, 0
ITEM 293, "Diamond Hoe",      1, TL, TOOL_HOE,    TIER_DIAMOND, 513, 1, 0, 1.0, 0, 0, 0
ITEM 294, "Golden Hoe",       1, TL, TOOL_HOE,    TIER_WOOD,    513, 1, 0, 1.0, 0, 0, 0
ITEM 295, "Seeds",           64, IF_PLACES, TOOL_NONE, TIER_ANY,  0, 1, 0, 1.0, B_CROPS, 0, 0
ITEM 296, "Wheat",           64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 297, "Bread",            1, FD, TOOL_NONE,   TIER_ANY,       0, 1, 5, 1.0, 0, 0, 0
ITEM 298, "Cloth Cap",        1, AR, TOOL_NONE,   TIER_ANY,      33, 1, 0, 1.0, 0, 0, 3
ITEM 299, "Cloth Tunic",      1, AR, TOOL_NONE,   TIER_ANY,      48, 1, 0, 1.0, 0, 1, 8
ITEM 300, "Cloth Pants",      1, AR, TOOL_NONE,   TIER_ANY,      45, 1, 0, 1.0, 0, 2, 6
ITEM 301, "Cloth Boots",      1, AR, TOOL_NONE,   TIER_ANY,      39, 1, 0, 1.0, 0, 3, 3
ITEM 302, "Chain Helmet",     1, AR, TOOL_NONE,   TIER_ANY,      66, 1, 0, 1.0, 0, 0, 3
ITEM 303, "Chain Chestplate", 1, AR, TOOL_NONE,   TIER_ANY,      96, 1, 0, 1.0, 0, 1, 8
ITEM 304, "Chain Leggings",   1, AR, TOOL_NONE,   TIER_ANY,      90, 1, 0, 1.0, 0, 2, 6
ITEM 305, "Chain Boots",      1, AR, TOOL_NONE,   TIER_ANY,      78, 1, 0, 1.0, 0, 3, 3
ITEM 306, "Iron Helmet",      1, AR, TOOL_NONE,   TIER_ANY,     132, 1, 0, 1.0, 0, 0, 3
ITEM 307, "Iron Chestplate",  1, AR, TOOL_NONE,   TIER_ANY,     192, 1, 0, 1.0, 0, 1, 8
ITEM 308, "Iron Leggings",    1, AR, TOOL_NONE,   TIER_ANY,     180, 1, 0, 1.0, 0, 2, 6
ITEM 309, "Iron Boots",       1, AR, TOOL_NONE,   TIER_ANY,     156, 1, 0, 1.0, 0, 3, 3
ITEM 310, "Diamond Helmet",   1, AR, TOOL_NONE,   TIER_ANY,     264, 1, 0, 1.0, 0, 0, 3
ITEM 311, "Diamond Chestplate", 1, AR, TOOL_NONE, TIER_ANY,     384, 1, 0, 1.0, 0, 1, 8
ITEM 312, "Diamond Leggings", 1, AR, TOOL_NONE,   TIER_ANY,     360, 1, 0, 1.0, 0, 2, 6
ITEM 313, "Diamond Boots",    1, AR, TOOL_NONE,   TIER_ANY,     312, 1, 0, 1.0, 0, 3, 3
ITEM 314, "Golden Helmet",    1, AR, TOOL_NONE,   TIER_ANY,      66, 1, 0, 1.0, 0, 0, 3
ITEM 315, "Golden Chestplate", 1, AR, TOOL_NONE,  TIER_ANY,      96, 1, 0, 1.0, 0, 1, 8
ITEM 316, "Golden Leggings",  1, AR, TOOL_NONE,   TIER_ANY,      90, 1, 0, 1.0, 0, 2, 6
ITEM 317, "Golden Boots",     1, AR, TOOL_NONE,   TIER_ANY,      78, 1, 0, 1.0, 0, 3, 3
ITEM 318, "Flint",           64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 319, "Raw Porkchop",     1, FD, TOOL_NONE,   TIER_ANY,       0, 1, 3, 1.0, 0, 0, 0
ITEM 320, "Cooked Porkchop",  1, FD, TOOL_NONE,   TIER_ANY,       0, 1, 8, 1.0, 0, 0, 0
ITEM 321, "Painting",        64, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 322, "Golden Apple",     1, FD, TOOL_NONE,   TIER_ANY,       0, 1, 20, 1.0, 0, 0, 0
ITEM 323, "Sign",             1, IF_PLACES, TOOL_NONE, TIER_ANY,  0, 1, 0, 1.0, B_SIGN, 0, 0
ITEM 324, "Wooden Door",      1, IF_PLACES, TOOL_NONE, TIER_ANY,  0, 1, 0, 1.0, B_DOOR, 0, 0
ITEM 325, "Bucket",           1, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 326, "Water Bucket",     1, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0
ITEM 327, "Lava Bucket",      1, 0,  TOOL_NONE,   TIER_ANY,       0, 1, 0, 1.0, 0, 0, 0

align 8
itm_rows_base:  dq itm_rows - I_FIRST * IR_SIZE

section .rdata
s_nothing:      db "", 0

section .text

; eax = how many of item/block ecx fit in one stack (0 for an invalid id)
item_max_stack:
    cmp ecx, I_LAST
    ja .none
    cmp ecx, I_FIRST
    jae .item
    test ecx, ecx
    jz .none
    mov eax, 64
    ret
.item:
    imul eax, ecx, IR_SIZE
    add rax, [itm_rows_base]
    movzx eax, byte [rax + IR_STACK]
    ret
.none:
    xor eax, eax
    ret

; eax = 1 if item ecx has durability (tools, armour). leaf
item_is_tool:
    xor eax, eax
    cmp ecx, I_FIRST
    jb .done
    cmp ecx, I_LAST
    ja .done
    imul eax, ecx, IR_SIZE
    add rax, [itm_rows_base]
    test byte [rax + IR_FLAGS], IF_TOOL
    setnz al
    movzx eax, al
.done:
    ret

; rax = visible name of item or block ecx
item_name:
    cmp ecx, I_FIRST
    jb .block
    cmp ecx, I_LAST
    ja .unknown
    imul eax, ecx, IR_SIZE
    add rax, [itm_rows_base]
    mov rax, [rax + IR_NAME]
    ret
.block:
    jmp blk_name
.unknown:
    lea rax, [s_nothing]
    ret
