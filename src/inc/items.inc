; Blockcraft ASM - item ids (spec/blocks_items_recipes.md section 3),
; entity types and sound ids. Owner: ARCH.
%ifndef ITEMS_INC
%define ITEMS_INC

%define I_FIRST          256
%define I_IRON_SHOVEL    256
%define I_IRON_PICK      257
%define I_IRON_AXE       258
%define I_FLINT_STEEL    259
%define I_APPLE          260
%define I_BOW            261
%define I_ARROW          262
%define I_COAL           263
%define I_DIAMOND        264
%define I_IRON_INGOT     265
%define I_GOLD_INGOT     266
%define I_IRON_SWORD     267
%define I_WOOD_SWORD     268
%define I_WOOD_SHOVEL    269
%define I_WOOD_PICK      270
%define I_WOOD_AXE       271
%define I_STONE_SWORD    272
%define I_STONE_SHOVEL   273
%define I_STONE_PICK     274
%define I_STONE_AXE      275
%define I_DIAMOND_SWORD  276
%define I_DIAMOND_SHOVEL 277
%define I_DIAMOND_PICK   278
%define I_DIAMOND_AXE    279
%define I_STICK          280
%define I_BOWL           281
%define I_STEW           282
%define I_GOLD_SWORD     283
%define I_GOLD_SHOVEL    284
%define I_GOLD_PICK      285
%define I_GOLD_AXE       286
%define I_STRING         287
%define I_FEATHER        288
%define I_GUNPOWDER      289
%define I_WOOD_HOE       290
%define I_STONE_HOE      291
%define I_IRON_HOE       292
%define I_DIAMOND_HOE    293
%define I_GOLD_HOE       294
%define I_SEEDS          295
%define I_WHEAT          296
%define I_BREAD          297
%define I_CLOTH_HELMET   298             ; 298..317: helmet, chest, legs, boots
%define I_CHAIN_HELMET   302             ;   for cloth, chain, iron, diamond, gold
%define I_IRON_HELMET    306
%define I_DIAMOND_HELMET 310
%define I_GOLD_HELMET    314
%define I_FLINT          318
%define I_PORK_RAW       319
%define I_PORK_COOKED    320
%define I_PAINTING       321
%define I_GOLD_APPLE     322
%define I_SIGN           323
%define I_DOOR           324
%define I_BUCKET         325
%define I_WATER_BUCKET   326
%define I_LAVA_BUCKET    327
%define I_LAST           327
%define NUM_ITEMS        72              ; I_FIRST .. I_LAST

; item flags (itm_flags)
%define IF_TOOL          0x01            ; has durability, one per stack
%define IF_FOOD          0x02
%define IF_ARMOR         0x04
%define IF_PLACES        0x08            ; ITM_PLACE names the block it places

; ---------------------------------------------------------------- entity types
%define ET_NONE          0
%define ET_ITEM          1               ; dropped item stack
%define ET_ARROW         2
%define ET_TNT           3               ; primed TNT
%define ET_PAINTING      4
%define ET_ZOMBIE        5
%define ET_SKELETON      6
%define ET_SPIDER        7
%define ET_CREEPER       8
%define ET_PIG           9
%define ET_SHEEP         10
%define ET_GIANT         11              ; exists, never spawns naturally
%define NUM_ENT_TYPES    12

; ---------------------------------------------------------------- sounds
; material sounds: S_DIG + MAT_*, S_STEP + MAT_*
%define S_DIG            0               ; 0..6
%define S_STEP           8               ; 8..14
%define S_GLASS_BREAK    16
%define S_POP            17              ; item pickup
%define S_SPLASH         18
%define S_SWIM           19
%define S_BOW            20
%define S_ARROW_HIT      21
%define S_FUSE           22
%define S_EXPLODE        23
%define S_FIRE           24
%define S_HURT           25              ; player
%define S_PIG_IDLE       26
%define S_PIG_HURT       27
%define S_SHEEP_IDLE     28
%define S_SHEEP_HURT     29
%define S_ZOMBIE_IDLE    30
%define S_MOB_HURT       31              ; zombie, skeleton, spider, creeper
%define S_DOOR           32
%define S_CLICK          33              ; UI button
%define S_LAVA_POP       34
%define S_FIZZ           35              ; water meets lava
%define S_FLINT          36
%define S_EAT            37
%define NUM_SOUNDS       48

%endif
