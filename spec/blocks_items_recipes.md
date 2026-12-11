# Blocks, items, recipes, smelting: Infdev 20100617-1531

Target: the Java Edition build of 17 June 2010, 15:31 UTC. Anything added in a later build is excluded.

## How far to trust this

No jar was opened or run. Everything comes from minecraft.wiki history and version pages (Classic, Indev, Infdev), plus knowledge of how the closely related early Alpha code behaves.

| Mark | Meaning |
|---|---|
| (none) | A wiki page states it for this period, or states the change that fixes the value |
| UNCONFIRMED | From memory of early Alpha behaviour, from a current wiki value, or inferred. Verify before treating as exact |

Column headers marked UNCONFIRMED apply to the whole column.

## Not in this version (do not add)

| Added | Features |
|---|---|
| 18 Jun | rail, minecart, falling sand/gravel as moving entities, obsidian dropping itself, death in the void |
| 24 Jun | removal of 15 cloth colours and of the two liquid source blocks (so both still exist here) |
| 25 Jun | monster spawner, dungeons, saddle, chest loot |
| 29 Jun | wood and cobblestone stairs |
| Alpha | wall signs, redstone, levers, buttons, pressure plates, iron door, boats, fishing, snow, ice, clay, cactus, sugar cane, paper, books, craftable bookshelf, craftable bricks, fences, jukebox, leather, lava bucket as fuel, flint-tipped arrows |
| Beta or later | hunger, charcoal, bone meal, dyes, shears, golden tools mining fast, apples from leaves |

---

## 1. Blocks

IDs 0-65. ID 66 and up do not exist yet.

### 1.1 Properties

Tool: "pick+" means a pickaxe is required for the drop; a tier name is the minimum tier. "(fast)" means the tool only speeds digging.
Drop "self" means one of the same block.

| ID | Block | Hardness | Tool | Drop |
|---|---|---|---|---|
| 0 | Air | - | - | - |
| 1 | Stone | 1.5 | pick+ wood | 1 cobblestone |
| 2 | Grass block | 0.6 | shovel (fast) | 1 dirt |
| 3 | Dirt | 0.5 | shovel (fast) | self |
| 4 | Cobblestone | 2 | pick+ wood | self |
| 5 | Planks | 2 | axe (fast) | self |
| 6 | Sapling | 0 | any | self |
| 7 | Bedrock | unbreakable (-1) | none | none |
| 8 | Flowing water | 100 UNCONFIRMED | none | none |
| 9 | Still water | 100 UNCONFIRMED | none | none |
| 10 | Flowing lava | 100 UNCONFIRMED | none | none |
| 11 | Still lava | 100 UNCONFIRMED | none | none |
| 12 | Sand | 0.5 | shovel (fast) | self |
| 13 | Gravel | 0.6 | shovel (fast) | self, or 1 flint instead (10%) |
| 14 | Gold ore | 3 | pick+ iron | self |
| 15 | Iron ore | 3 | pick+ stone | self |
| 16 | Coal ore | 3 | pick+ wood | 1 coal |
| 17 | Log | 2 | axe (fast) | self |
| 18 | Leaves | 0.2 | any | sapling, 1 in 10 |
| 19 | Sponge | 0.6 | any | self UNCONFIRMED |
| 20 | Glass | 0.3 | any | nothing |
| 21-36 | Cloth, 16 colours | 0.8 | any | self (same colour) |
| 37 | Dandelion | 0 | any | self |
| 38 | Rose | 0 | any | self |
| 39 | Brown mushroom | 0 | any | self |
| 40 | Red mushroom | 0 | any | self |
| 41 | Block of gold | 3 | pick+ iron | self |
| 42 | Block of iron | 5 | pick+ stone UNCONFIRMED | self |
| 43 | Double slab | 2 | pick+ wood | slab; count UNCONFIRMED (likely 1, not 2) |
| 44 | Slab (stone) | 2 | pick+ wood | self |
| 45 | Bricks | 2 | pick+ wood (no speed bonus) | self |
| 46 | TNT | 0 | any | nothing; breaking it primes it |
| 47 | Bookshelf | 1.5 | axe (fast) | nothing UNCONFIRMED |
| 48 | Mossy cobblestone | 2 | pick+ wood | self |
| 49 | Obsidian | 10 | pick+ diamond (no speed bonus) | **1 cobblestone** |
| 50 | Torch | 0 | any | self |
| 51 | Fire | 0 | any | nothing |
| 52 | Infinite water source | 0 UNCONFIRMED | any | none UNCONFIRMED |
| 53 | Infinite lava source | 0 UNCONFIRMED | any | none UNCONFIRMED |
| 54 | Chest | 2.5 | axe (fast) | self; contents spill UNCONFIRMED |
| 55 | Gear | 0.5 | cannot be targeted | none |
| 56 | Diamond ore | 3 | pick+ iron | 1 diamond |
| 57 | Block of diamond | 5 | pick+ iron | self |
| 58 | Crafting table | 2.5 | any | self |
| 59 | Wheat crop | 0 | any | see notes |
| 60 | Farmland | 0.6 | any (shovel gives no bonus) | 1 dirt |
| 61 | Furnace | 3.5 | pick+ wood (no speed bonus) | self |
| 62 | Lit furnace | 3.5 | pick+ wood (no speed bonus) | furnace UNCONFIRMED (an Indev note says it drops the lit block) |
| 63 | Standing sign | 1 | any | sign item |
| 64 | Wooden door | 3 | any | door item |
| 65 | Ladder | 0.4 | any | self |

If a tool wears out on the very block being broken, that block drops nothing.

Hardness values mostly match the current wiki table with no recorded change; treat them as UNCONFIRMED for 2010. Obsidian is the known exception: 10 here (15 s with a diamond pickaxe), 50 today.

### 1.2 Light, collision, shape

| ID | Block | Light emitted (0-15) | Light opacity UNCONFIRMED | Solid (collides) | Shape |
|---|---|---|---|---|---|
| 1-5, 7, 12-17, 21-36, 41, 42, 45-49, 52, 54, 56-58, 61 | ordinary cubes | 0 (53 differs, below) | 15 | yes | cube |
| 6 | Sapling | 0 | 0 | no | cross |
| 8, 9 | Water | 0 | 3 | no | liquid, sloped surface |
| 10, 11 | Lava | 15 | 15 | no | liquid, sloped surface |
| 18 | Leaves | 0 | 1 (15 in Fast graphics UNCONFIRMED) | yes | cube; see-through in Fancy, opaque in Fast |
| 19 | Sponge | 0 | 15 | yes | cube |
| 20 | Glass | 0 | 0 | yes | cube, transparent |
| 37, 38 | Flowers | 0 | 0 | no | cross |
| 39 | Brown mushroom | 1 | 0 | no | cross |
| 40 | Red mushroom | 0 | 0 | no | cross |
| 43 | Double slab | 0 | 15 | yes | cube |
| 44 | Slab | 0 | 15 | yes | bottom half-block (no upper placement) |
| 50 | Torch | 14 | 0 | no | torch post; floor or 4 walls |
| 51 | Fire | 15 | 0 | no | flame planes |
| 53 | Infinite lava source | 15 UNCONFIRMED | 15 | yes UNCONFIRMED | cube |
| 55 | Gear | 0 | 0 | no | animated overlay on the faces of neighbouring solid cubes |
| 59 | Wheat | 0 | 0 | no | four crossed planes, 8 stages |
| 60 | Farmland | 0 | 15 | yes | cube 15/16 high |
| 62 | Lit furnace | 13 | 15 | yes | cube |
| 63 | Sign | 0 | 0 | UNCONFIRMED (solid when added 7 Jun) | post with board, 16 directions UNCONFIRMED |
| 64 | Door | 0 | 0 | yes | thin panel, 2 blocks tall |
| 65 | Ladder | 0 | 0 | partial UNCONFIRMED | flat panel on a wall |

Sky light is 15 by day and falls to 4 (moonlight) at night.

### 1.3 Cloth IDs

| ID | Colour | ID | Colour |
|---|---|---|---|
| 21 | red | 29 | ultramarine |
| 22 | orange | 30 | purple (a wiki icon calls it violet) |
| 23 | yellow | 31 | violet (a wiki icon calls it purple) |
| 24 | chartreuse | 32 | magenta |
| 25 | green | 33 | rose |
| 26 | spring green | 34 | dark gray |
| 27 | cyan | 35 | light gray |
| 28 | capri | 36 | white |

Only light gray can be obtained in normal play (from sheep or 9 string).

### 1.4 Special behaviour

| Block | Behaviour |
|---|---|
| Grass | Spreads to lit dirt; turns back to dirt when covered. A hoe turns it into farmland and may drop seeds (chance 1 in 8 UNCONFIRMED) |
| Sand, gravel | Drop instantly to the lowest free spot when unsupported. No falling animation yet |
| Sapling | Needs grass, dirt or farmland and light. Grows into a normal small tree |
| Flowers | Need grass, dirt or farmland and light or open sky; pop off otherwise. Pop off if support is removed |
| Mushrooms | Need an opaque block under them and dim light UNCONFIRMED. Not edible |
| Leaves | Decay. Rule as last documented (Indev), UNCONFIRMED here: a leaf survives if it sits on a solid or leaf block, or a log lies within a 5x5x2 box around it |
| Water | Newly flowing since 15 Jun. A source placed in the air spreads outward. Horizontal reach 7 UNCONFIRMED. Pushes entities along |
| Lava | Flows, reaching 3 blocks horizontally from the source. Seeks a nearby drop. Sets flammable blocks alight. Springs do not create new sources |
| Water + lava | Flowing water on still lava gives obsidian; flowing water meeting flowing lava gives cobblestone. The wiki's lava page instead says any contact gives obsidian, so check this |
| Water washing | Destroys sapling, flowers, mushrooms, wheat, and drops nothing. Ladders survive. Torch and fire UNCONFIRMED. Lava destroys the same plants |
| Lava damage | Players take 1 per hit (a long-standing bug); other entities take 10 |
| Suffocation | A head inside a solid block now hurts; the screen shows a block texture. Rate UNCONFIRMED |
| Bedrock | Fills the lower layers, mixed with some stone at the very bottom. The old lava sea under the world is gone. Blocks can be placed in the bottom layer |
| Sponge | Does nothing (water absorbing was lost in the Infdev rewrite) |
| TNT | Primed by breaking it, by fire or by another explosion (last two UNCONFIRMED). 4 s fuse |
| Slab | Placing a slab on a slab makes a double slab |
| Torch | Needs a supporting face. Not allowed on farmland. Allowed on leaves in Fast graphics |
| Fire | Lit with flint and steel on top of a solid block, or beside a flammable one. Punching puts it out. Spreads and burns planks, log, leaves, bookshelf, TNT, cloth (list UNCONFIRMED); may burn forever on some blocks |
| Infinite sources | Indev behaviour: keep emitting their liquid around themselves. Behaviour with the 15 Jun liquid system UNCONFIRMED. Not obtainable |
| Chest | 27 slots; two adjacent make a 54-slot large chest UNCONFIRMED. Latch faces away from adjacent solid blocks |
| Crafting table | Opens the 3x3 grid |
| Wheat | Planted on farmland, stages 0-7. Immature drops no wheat. Mature drops 1 wheat plus seeds (0-3 UNCONFIRMED) |
| Farmland | Moistened by nearby water or either source block (range 4 UNCONFIRMED). Can revert to dirt when walked on |
| Furnace | Input, fuel and output slots. Lit while burning |
| Sign | Floor only, no wall form. Text typed on placing (4 lines of 15 UNCONFIRMED); editing pauses the game |
| Door | Two blocks tall, opens on use. Cannot be placed on farmland. Opening by left click UNCONFIRMED |
| Ladder | Climbable if any part of the body touches it, so rungs at every other block work |
| Gear | No function; present only through inventory editing |

World generation here supplies: stone, grass, dirt, sand, gravel, water, lava, springs, the four ores, logs, leaves, flowers, mushrooms, bedrock. There are no structures.

---

## 2. Breaking time

Formula (UNCONFIRMED, but it reproduces the documented 15 s for obsidian):

- Drop allowed: seconds = hardness x 1.5 / speed
- Drop not allowed (tool too weak): seconds = hardness x 5, whatever is held
- Speed 1 for hand or a non-matching tool. Matching tool: wood 2, stone 4, iron 6, diamond 8, gold 2
- Sword on any block: 1.5 (UNCONFIRMED)
- In water, or not standing on ground: 5 times slower each (UNCONFIRMED)

Matching lists:

| Tool | Blocks it speeds up |
|---|---|
| Pickaxe | stone, cobblestone, mossy cobblestone, slab, double slab, coal/iron/gold/diamond ore, blocks of iron/gold/diamond |
| Shovel | grass, dirt, sand, gravel |
| Axe | planks, log, bookshelf, chest |

Bricks, furnace and obsidian are **not** in the pickaxe list. Crafting table, door and sign get no axe bonus (UNCONFIRMED).

Seconds from the formula, before rounding up to whole ticks (1 tick = 0.05 s):

| Block | Hand | Wood/gold | Stone | Iron | Diamond |
|---|---|---|---|---|---|
| Stone (pick) | 7.5 | 1.13 | 0.56 | 0.38 | 0.28 |
| Cobble, mossy, slabs (pick) | 10 | 1.5 | 0.75 | 0.5 | 0.38 |
| Bricks (pick) | 10 | 3 | 3 | 3 | 3 |
| Furnace (pick) | 17.5 | 5.25 | 5.25 | 5.25 | 5.25 |
| Obsidian (pick) | 50 | 50 | 50 | 50 | 15 |
| Coal ore (pick) | 15 | 2.25 | 1.13 | 0.75 | 0.56 |
| Iron ore (pick) | 15 | 15 | 1.13 | 0.75 | 0.56 |
| Gold ore, diamond ore, gold block (pick) | 15 | 15 | 15 | 0.75 | 0.56 |
| Iron block (pick) | 25 | 25 | 1.88 | 1.25 | 0.94 |
| Diamond block (pick) | 25 | 25 | 25 | 1.25 | 0.94 |
| Dirt, sand (shovel) | 0.75 | 0.38 | 0.19 | 0.13 | 0.09 |
| Grass, gravel (shovel) | 0.9 | 0.45 | 0.23 | 0.15 | 0.11 |
| Planks, log (axe) | 3 | 1.5 | 0.75 | 0.5 | 0.38 |
| Chest (axe) | 3.75 | 1.88 | 0.94 | 0.63 | 0.47 |
| Bookshelf (axe) | 2.25 | 1.13 | 0.56 | 0.38 | 0.28 |

Hand-only times: door 4.5, crafting table 3.75, sign 1.5, cloth 1.2, farmland and sponge 0.9, ladder 0.6, glass 0.45, leaves 0.3; hardness 0 is instant.

---

## 3. Items

IDs 256-327 (72 items). Block items use the block ID and stack to 64.

Attack is in health points (2 = one heart). Bare hand and any item not listed below deals 1.

| ID | Item | Stack | Attack | Durability (uses) | Heals | Source in normal play |
|---|---|---|---|---|---|---|
| 256 | Iron shovel | 1 | 3 U | 129 | - | craft |
| 257 | Iron pickaxe | 1 | 4 U | 129 | - | craft |
| 258 | Iron axe | 1 | 5 U | 129 | - | craft |
| 259 | Flint and steel | 1 | 1 | 65 | - | craft |
| 260 | Apple | 1 | 1 | - | 4 | only a player named Notch drops it on death |
| 261 | Bow | 1 | 1 | none | - | craft |
| 262 | Arrow | 64 | shot: 4 | - | - | craft, skeleton (0-2) |
| 263 | Coal | 64 | 1 | - | - | coal ore |
| 264 | Diamond | 64 | 1 | - | - | diamond ore |
| 265 | Iron ingot | 64 | 1 | - | - | smelt |
| 266 | Gold ingot | 64 | 1 | - | - | smelt |
| 267 | Iron sword | 1 | see 4.2 | 129 | - | craft |
| 268-271 | Wooden sword, shovel, pickaxe, axe | 1 | see 4 | 33 | - | craft |
| 272-275 | Stone sword, shovel, pickaxe, axe | 1 | see 4 | 65 | - | craft |
| 276-279 | Diamond sword, shovel, pickaxe, axe | 1 | see 4 | 513 | - | craft |
| 280 | Stick | 64 | 1 | - | - | craft |
| 281 | Bowl | 64 U | 1 | - | - | craft |
| 282 | Mushroom stew | 1 | 1 | - | 10 | craft; leaves a bowl (U) |
| 283-286 | Golden sword, shovel, pickaxe, axe | 1 | see 4 | 33 | - | craft |
| 287 | String | 64 | 1 | - | - | spider (0-2) |
| 288 | Feather | 64 | 1 | - | - | zombie (0-2) |
| 289 | Gunpowder (then called sulphur) | 64 | 1 | - | - | creeper (0-2) |
| 290 | Wooden hoe | 1 | 1 U | 33 | - | craft |
| 291 | Stone hoe | 1 | 1 U | 65 | - | craft |
| 292 | Iron hoe | 1 | 1 U | 129 | - | craft |
| 293 | Diamond hoe | 1 | 1 U | 513 | - | craft |
| 294 | Golden hoe | 1 | 1 U | **513** (quirk) | - | craft |
| 295 | Seeds | 64 | 1 | - | - | hoeing grass, ripe wheat |
| 296 | Wheat | 64 | 1 | - | - | ripe wheat |
| 297 | Bread | 1 | 1 | - | 5 | craft |
| 298-317 | Armour (see section 5) | 1 | 1 | see 5 | - | craft |
| 318 | Flint | 64 | 1 | - | - | gravel |
| 319 | Raw porkchop | 1 | 1 | - | 3 | pig (0-2) |
| 320 | Cooked porkchop | 1 | 1 | - | 8 | smelt |
| 321 | Painting | 64 U | 1 | - | - | craft |
| 322 | Golden apple | 1 U | 1 | - | 20 (full; stored as 42) | craft, so effectively only via Notch's apple |
| 323 | Sign | 1 | 1 | - | - | craft |
| 324 | Wooden door | 1 | 1 | - | - | craft |
| 325 | Bucket | 1 | 1 | - | - | craft |
| 326 | Water bucket | 1 | 1 | - | - | fill bucket |
| 327 | Lava bucket | 1 | 1 | - | - | fill bucket |

"U" = UNCONFIRMED. Food is eaten instantly on use and restores health directly. There is no hunger.

Sheep drop 1-3 light gray cloth when punched, and nothing on death.

### Item behaviour

| Item | Behaviour |
|---|---|
| Hoe | Use on grass or dirt to make farmland |
| Flint and steel | Places fire; 1 use per light |
| Bow | Fires at once on use (no draw time), repeats while held, consumes one arrow |
| Arrow | Ballistic path; about 15 blocks flat, about 52 at 38 degrees |
| Bucket | Picks up water or lava, including a full block behind flowing liquid |
| Water/lava bucket | Empties its liquid. It cannot be poured onto a cell that already holds liquid |
| Painting | Entity hung on a wall, 19 pictures: seven 1x1, four 2x1, one 1x2, five 2x2, one 4x2, one 4x4. Which one appears is chosen among those that fit (UNCONFIRMED) |

---

## 4. Tools

### 4.1 Tiers

| Tier | Uses | Dig speed U | Pickaxe harvests |
|---|---|---|---|
| Wood | 33 | 2 | stone-type, coal ore |
| Stone | 65 | 4 | + iron ore, iron block (U) |
| Iron | 129 | 6 | + gold ore, gold block, diamond ore, diamond block |
| Diamond | 513 | 8 | + obsidian |
| Gold | 33 | 2 | same as wood |

### 4.2 Attack damage

| Tier | Sword (wiki, Indev) U | Sword (Alpha memory) U | Shovel U | Pickaxe U | Axe U |
|---|---|---|---|---|---|
| Wood | 4 | 4 | 1 | 2 | 3 |
| Stone | 8 | 6 | 2 | 3 | 4 |
| Iron | 12 | 8 | 3 | 4 | 5 |
| Diamond | 16 | 10 | 4 | 5 | 6 |
| Gold | 4 | 4 | 1 | 2 | 3 |

**Sword damage is an open conflict.** The wiki's Indev page of 31 Jan 2010 lists 4/8/12/16/4. Later Alpha/Beta used 4/6/8/10/4. No change between them was found.

### 4.3 Wear

| Action | Cost |
|---|---|
| Sword hits a mob | 1 |
| Sword breaks a block | 2 |
| Shovel/pickaxe/axe breaks a block | 1 U |
| Shovel/pickaxe/axe hits a mob | 2 U |
| Hoe tills; flint and steel lights | 1 U |

---

## 5. Armour

Points: 1 point = half an armour icon. Protection is the same for every material; only durability differs.

| IDs (helmet, chest, legs, boots) | Material | Helmet | Chestplate | Leggings | Boots |
|---|---|---|---|---|---|
| 298-301 | Cloth (later renamed leather) | 33 | 48 | 45 | 39 |
| 302-305 | Chain | 66 | 96 | 90 | 78 |
| 306-309 | Iron | 132 | 192 | 180 | 156 |
| 310-313 | Diamond | 264 | 384 | 360 | 312 |
| 314-317 | Gold | 66 | 96 | 90 | 78 |
| all | Protection points | 3 | 8 | 6 | 3 |

(The table body holds durability.)

- Worn points scale with wear: points = floor((base - 1) x remaining durability / max durability) + 1, summed over worn pieces for base, remaining and max.
- Damage taken = damage x (25 - points) / 25, remainder carried to the next hit (U). A new full set blocks 80%.
- Armour reduces every damage type in this era, including falls.
- Each worn piece loses durability equal to the incoming damage (U).

---

## 6. Crafting recipes (72)

Rules: shapes may sit anywhere in the grid; recipes of 2x2 or smaller also work in the inventory grid. Left-right mirrored shapes are accepted (UNCONFIRMED). One of each ingredient is used per slot. `.` is empty.

Key: L log, P planks, S stick, C cobblestone, I iron ingot, G gold ingot, D diamond, T string, W light gray cloth.

### 6.1 Materials, blocks, utility

| # | Output | Row 1 | Row 2 | Row 3 |
|---|---|---|---|---|
| 1 | 4 planks | `L` | | |
| 2 | 4 sticks | `P` | `P` | |
| 3 | 1 crafting table | `P P` | `P P` | |
| 4 | 1 chest | `P P P` | `P . P` | `P P P` |
| 5 | 1 furnace | `C C C` | `C . C` | `C C C` |
| 6 | 4 torches | `coal` | `S` | |
| 7 | 3 slabs | `C C C` | | |
| 8 | 1 TNT | `gunpowder sand gunpowder` | `sand gunpowder sand` | `gunpowder sand gunpowder` |
| 9 | 4 bowls (count U) | `P . P` | `. P .` | |
| 10 | 1 mushroom stew | `red or brown` | `the other mushroom` | `bowl` |
| 11 | 1 bread | `wheat wheat wheat` | | |
| 12 | 1 golden apple | `gold block ×3` | `gold block, apple, gold block` | `gold block ×3` |
| 13 | 1 painting | `S S S` | `S W S` | `S S S` |
| 14 | 1 sign | `P P P` | `P P P` | `. S .` |
| 15 | 1 wooden door | `P P` | `P P` | `P P` |
| 16 | 1 ladder | `S . S` | `S S S` | `S . S` |
| 17 | 1 light gray cloth | `T T T` | `T T T` | `T T T` |
| 18 | 1 bow | `. S T` | `S . T` | `. S T` |
| 19 | 4 arrows | `I` | `S` | `feather` |
| 20 | 1 flint and steel | `I .` | `. flint` | |
| 21 | 1 bucket | `I . I` | `. I .` | |
| 22 | 1 block of gold | `G G G` | `G G G` | `G G G` |
| 23 | 1 block of iron | `I I I` | `I I I` | `I I I` |
| 24 | 1 block of diamond | `D D D` | `D D D` | `D D D` |
| 25 | 9 gold ingots | `gold block` | | |
| 26 | 9 iron ingots | `iron block` | | |
| 27 | 9 diamonds | `diamond block` | | |

### 6.2 Tools (recipes 28-52)

M = the tier material.

| Tool | Row 1 | Row 2 | Row 3 |
|---|---|---|---|
| Pickaxe | `M M M` | `. S .` | `. S .` |
| Axe | `M M` | `M S` | `. S` |
| Shovel | `M` | `S` | `S` |
| Sword | `M` | `M` | `S` |
| Hoe | `M M` | `. S` | `. S` |

| M | Pickaxe | Axe | Shovel | Sword | Hoe |
|---|---|---|---|---|---|
| P | wooden pickaxe | wooden axe | wooden shovel | wooden sword | wooden hoe |
| C | stone pickaxe | stone axe | stone shovel | stone sword | stone hoe |
| I | iron pickaxe | iron axe | iron shovel | iron sword | iron hoe |
| D | diamond pickaxe | diamond axe | diamond shovel | diamond sword | diamond hoe |
| G | golden pickaxe | golden axe | golden shovel | golden sword | golden hoe |

### 6.3 Armour (recipes 53-72)

| Piece | Row 1 | Row 2 | Row 3 |
|---|---|---|---|
| Helmet | `M M M` | `M . M` | |
| Chestplate | `M . M` | `M M M` | `M M M` |
| Leggings | `M M M` | `M . M` | `M . M` |
| Boots | `M . M` | `M . M` | |

| M | Result set |
|---|---|
| W (light gray cloth only) | cloth cap, tunic, pants, boots |
| fire (block 51 as an item) | chain set; unobtainable in normal play |
| I | iron set |
| D | diamond set |
| G | golden set |

---

## 7. Smelting

Every recipe yields 1.

| Input | Output | Normal play |
|---|---|---|
| Cobblestone | Stone | yes |
| Sand | Glass | yes |
| Iron ore | Iron ingot | yes |
| Gold ore | Gold ingot | yes |
| Diamond ore | Diamond | no (ore drops the gem itself) |
| Raw porkchop | Cooked porkchop | yes |

Not smeltable: coal ore and gravel (both removed in Indev), logs.

### Fuel

| Fuel | Items smelted per unit | Burn ticks at 200 per item U |
|---|---|---|
| Stick | 0.5 | 100 |
| Planks | 1.5 | 300 |
| Coal | 8 | 1600 |
| Log, chest, bookshelf, crafting table | 1.5 U (any block of wood material) | 300 U |

Not fuel: lava bucket, door, sign, ladder, saplings, wooden tools.

**Time per item:** the Infdev history says 8 s (it was 4 s for three days in late March). Early Alpha code used 200 ticks = 10 s. UNCONFIRMED which this build has; keep it as one constant. 8 s would be 160 ticks.
