; Blockcraft ASM - crafting recipes (spec section 6, all 72) and the smelting
; and fuel tables (spec section 7).
; Owner: P09 CRAFT.
;
; RECIPES: recipe_table holds recipe_count rows of 24 bytes:
;   +0 db width, +1 db height, +2 db result count, +3 db 0, +4 dw result id,
;   +6 dw cells[9] (three per row, the shape top-left, 0 = empty)
; crafting.asm matches them anywhere in a grid and left-right mirrored. The
; mushroom stew has two rows (either mushroom on top), so there are 73.
;
; SMELTING (for the furnace, P15):
;   smelt_result(ecx id) -> eax what one of it smelts into (0: does not smelt;
;       every recipe yields 1)
;   smelt_fuel_ticks(ecx id) -> eax ticks one of it burns (0: not a fuel)
;   smelt_time: dd, ticks to smelt one item. Fuel burn times follow it, so
;       one coal always smelts 8 items.
%include "common.inc"

global recipe_table, recipe_count
global smelt_result, smelt_fuel_ticks, smelt_time

%define RE_SIZE      24
%define SMELT_TICKS  160                 ; 8 s per item

; ---- ingredients, by short name
%define __    0
%define LOG   B_LOG
%define PLK   B_PLANKS
%define STK   I_STICK
%define COB   B_COBBLE
%define INGI  I_IRON_INGOT
%define INGG  I_GOLD_INGOT
%define DIAM  I_DIAMOND
%define TWIN  I_STRING
%define CLTH  B_CLOTH_LGRAY              ; the only cloth recipes take
%define COAL  I_COAL
%define SAND  B_SAND
%define GUNP  I_GUNPOWDER
%define MRED  B_MUSH_RED
%define MBRN  B_MUSH_BROWN
%define BOWL  I_BOWL
%define WHT   I_WHEAT
%define GBLK  B_GOLD_BLOCK
%define IBLK  B_IRON_BLOCK
%define DBLK  B_DIAMOND_BLOCK
%define APPL  I_APPLE
%define FETH  I_FEATHER
%define FLNT  I_FLINT
%define FIRE  B_FIRE                     ; fire as an item makes chain armour

; result, count, width, height, then the three rows of three cells
%macro RECIPE 13
    db %3, %4, %2, 0
    dw %1
    dw %5, %6, %7
    dw %8, %9, %10
    dw %11, %12, %13
%endmacro

; the five tools of one material: pickaxe, axe, shovel, sword, hoe
%macro TOOLS 6
    RECIPE %2, 1, 3, 3,   %1,%1,%1,   __,STK,__,   __,STK,__
    RECIPE %3, 1, 2, 3,   %1,%1,__,   %1,STK,__,   __,STK,__
    RECIPE %4, 1, 1, 3,   %1,__,__,   STK,__,__,   STK,__,__
    RECIPE %5, 1, 1, 3,   %1,__,__,   %1,__,__,    STK,__,__
    RECIPE %6, 1, 2, 3,   %1,%1,__,   __,STK,__,   __,STK,__
%endmacro

; helmet, chestplate, leggings, boots of one material; %2 = the helmet's id
%macro ARMOUR 2
    RECIPE (%2),     1, 3, 2,   %1,%1,%1,   %1,__,%1,   __,__,__
    RECIPE (%2) + 1, 1, 3, 3,   %1,__,%1,   %1,%1,%1,   %1,%1,%1
    RECIPE (%2) + 2, 1, 3, 3,   %1,%1,%1,   %1,__,%1,   %1,__,%1
    RECIPE (%2) + 3, 1, 3, 2,   %1,__,%1,   %1,__,%1,   __,__,__
%endmacro

section .rdata
align 4
recipe_table:
    ; ---- materials, blocks, utility
    RECIPE B_PLANKS,        4, 1, 1,   LOG,__,__,     __,__,__,      __,__,__
    RECIPE I_STICK,         4, 1, 2,   PLK,__,__,     PLK,__,__,     __,__,__
    RECIPE B_WORKBENCH,     1, 2, 2,   PLK,PLK,__,    PLK,PLK,__,    __,__,__
    RECIPE B_CHEST,         1, 3, 3,   PLK,PLK,PLK,   PLK,__,PLK,    PLK,PLK,PLK
    RECIPE B_FURNACE,       1, 3, 3,   COB,COB,COB,   COB,__,COB,    COB,COB,COB
    RECIPE B_TORCH,         4, 1, 2,   COAL,__,__,    STK,__,__,     __,__,__
    RECIPE B_SLAB,          3, 3, 1,   COB,COB,COB,   __,__,__,      __,__,__
    RECIPE B_TNT,           1, 3, 3,   GUNP,SAND,GUNP, SAND,GUNP,SAND, GUNP,SAND,GUNP
    RECIPE I_BOWL,          4, 3, 2,   PLK,__,PLK,    __,PLK,__,     __,__,__
    RECIPE I_STEW,          1, 1, 3,   MRED,__,__,    MBRN,__,__,    BOWL,__,__
    RECIPE I_STEW,          1, 1, 3,   MBRN,__,__,    MRED,__,__,    BOWL,__,__
    RECIPE I_BREAD,         1, 3, 1,   WHT,WHT,WHT,   __,__,__,      __,__,__
    RECIPE I_GOLD_APPLE,    1, 3, 3,   GBLK,GBLK,GBLK, GBLK,APPL,GBLK, GBLK,GBLK,GBLK
    RECIPE I_PAINTING,      1, 3, 3,   STK,STK,STK,   STK,CLTH,STK,  STK,STK,STK
    RECIPE I_SIGN,          1, 3, 3,   PLK,PLK,PLK,   PLK,PLK,PLK,   __,STK,__
    RECIPE I_DOOR,          1, 2, 3,   PLK,PLK,__,    PLK,PLK,__,    PLK,PLK,__
    RECIPE B_LADDER,        1, 3, 3,   STK,__,STK,    STK,STK,STK,   STK,__,STK
    RECIPE B_CLOTH_LGRAY,   1, 3, 3,   TWIN,TWIN,TWIN, TWIN,TWIN,TWIN, TWIN,TWIN,TWIN
    RECIPE I_BOW,           1, 3, 3,   __,STK,TWIN,   STK,__,TWIN,   __,STK,TWIN
    RECIPE I_ARROW,         4, 1, 3,   INGI,__,__,    STK,__,__,     FETH,__,__
    RECIPE I_FLINT_STEEL,   1, 2, 2,   INGI,__,__,    __,FLNT,__,    __,__,__
    RECIPE I_BUCKET,        1, 3, 2,   INGI,__,INGI,  __,INGI,__,    __,__,__
    RECIPE B_GOLD_BLOCK,    1, 3, 3,   INGG,INGG,INGG, INGG,INGG,INGG, INGG,INGG,INGG
    RECIPE B_IRON_BLOCK,    1, 3, 3,   INGI,INGI,INGI, INGI,INGI,INGI, INGI,INGI,INGI
    RECIPE B_DIAMOND_BLOCK, 1, 3, 3,   DIAM,DIAM,DIAM, DIAM,DIAM,DIAM, DIAM,DIAM,DIAM
    RECIPE I_GOLD_INGOT,    9, 1, 1,   GBLK,__,__,    __,__,__,      __,__,__
    RECIPE I_IRON_INGOT,    9, 1, 1,   IBLK,__,__,    __,__,__,      __,__,__
    RECIPE I_DIAMOND,       9, 1, 1,   DBLK,__,__,    __,__,__,      __,__,__
    ; ---- tools: pickaxe, axe, shovel, sword, hoe
    TOOLS PLK,  I_WOOD_PICK, I_WOOD_AXE, I_WOOD_SHOVEL, I_WOOD_SWORD, I_WOOD_HOE
    TOOLS COB,  I_STONE_PICK, I_STONE_AXE, I_STONE_SHOVEL, I_STONE_SWORD, I_STONE_HOE
    TOOLS INGI, I_IRON_PICK, I_IRON_AXE, I_IRON_SHOVEL, I_IRON_SWORD, I_IRON_HOE
    TOOLS DIAM, I_DIAMOND_PICK, I_DIAMOND_AXE, I_DIAMOND_SHOVEL, I_DIAMOND_SWORD, I_DIAMOND_HOE
    TOOLS INGG, I_GOLD_PICK, I_GOLD_AXE, I_GOLD_SHOVEL, I_GOLD_SWORD, I_GOLD_HOE
    ; ---- armour
    ARMOUR CLTH, I_CLOTH_HELMET
    ARMOUR FIRE, I_CHAIN_HELMET
    ARMOUR INGI, I_IRON_HELMET
    ARMOUR DIAM, I_DIAMOND_HELMET
    ARMOUR INGG, I_GOLD_HELMET
recipe_end:

align 4
recipe_count:   dd (recipe_end - recipe_table) / RE_SIZE
smelt_time:     dd SMELT_TICKS

; input, output
smelt_table:
    dw B_COBBLE,      B_STONE
    dw B_SAND,        B_GLASS
    dw B_IRON_ORE,    I_IRON_INGOT
    dw B_GOLD_ORE,    I_GOLD_INGOT
    dw B_DIAMOND_ORE, I_DIAMOND
    dw I_PORK_RAW,    I_PORK_COOKED
smelt_end:
%define SMELT_ROWS ((smelt_end - smelt_table) / 4)

; fuel, half items it smelts
fuel_table:
    dw I_STICK,       1
    dw B_PLANKS,      3
    dw I_COAL,        16
    dw B_LOG,         3
    dw B_CHEST,       3
    dw B_BOOKSHELF,   3
    dw B_WORKBENCH,   3
fuel_end:
%define FUEL_ROWS ((fuel_end - fuel_table) / 4)

section .text

; eax = the value beside key ecx in the pair table rdx of r8d rows, 0 if
; absent. leaf: rax rdx r8
pair_lookup:
.next:
    movzx eax, word [rdx]
    cmp eax, ecx
    je .found
    add rdx, 4
    dec r8d
    jnz .next
    xor eax, eax
    ret
.found:
    movzx eax, word [rdx + 2]
    ret

smelt_result:
    lea rdx, [smelt_table]
    mov r8d, SMELT_ROWS
    jmp pair_lookup

smelt_fuel_ticks:
    sub rsp, 40
    lea rdx, [fuel_table]
    mov r8d, FUEL_ROWS
    call pair_lookup
    imul eax, [smelt_time]
    shr eax, 1
    add rsp, 40
    ret
