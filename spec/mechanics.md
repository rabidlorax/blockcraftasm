# Mechanics spec: behaviour of Infdev 20100617-1531

Target: the Java Edition Infdev build of 17 June 2010, 15:31 UTC. Everything below describes that build only. Later features are listed so they are not added by accident.

Source: minecraft.wiki raw wikitext (version pages for Indev and Infdev, history sections of mechanics pages). No game files were inspected.

## How to read this

Values with no tag are stated by the wiki for this build, or for an earlier build with no later removal recorded.

- `[L]` figure taken from a wiki page that describes later versions. Believed unchanged, not verified for this build.
- `[M]` recollection of later or early game behaviour. No page read for this spec confirms it. Treat as a placeholder to verify.
- `[C]` sources disagree. See section 17.
- hp = half a heart. Time in ticks assumes 20 per second `[L]`.
- The original shows its own product name on screen. Our game uses its own name instead.

## 1. World generation

### Shape
- Unlimited in X and Z, 128 blocks tall (y 0 to 127). Sea level 64 (was 65 until 27 March). Open space up to sea level fills with water.
- Terrain is 3D noise: a low field, a high field and a selector that blends them. Reworked 20 April (hillier, less mountainous), 11 June (large islands, far more vertical range, flat-cut peaks at the height limit, overhangs and thin tall pillars) and 16 June (gentler coastlines).
- Surface: grass over dirt over stone. Sand and gravel beaches and shore patches.
- One world type, no biomes, no themes, no seed entry field `[M]`. Each new world gets a random seed.
- Noise breaks down at about 12,550,821 blocks from the centre (terrain wall). A hard limit exists at 32,000,000 `[L]`.

### Bottom of the world
- The lava sea that used to lie under the map is gone in this build.
- Bottom layers are bedrock. The very lowest layer is bedrock with some stone mixed in. Four layers above it also carry bedrock (added 16 June); a ragged transition is likely `[M]`.
- Converting an older world turns its bottom layer to air `[C]`.
- Blocks can be placed in the lowest layer.
- Falling out of the bottom does not kill (that arrives 18 June).

### Caves, lava, springs, blobs
- Caves are regional: some areas dense, others nearly empty. Tunnel thickness varies more than the day before, so branching is more common. Rare large lava areas.
- Cave air below y = 12 fills with lava (added 16 June). This build also says lava no longer generates at bedrock level `[C]`.
- Springs: single water or lava source blocks set into walls underground, and in this build also on the surface. More common than on 16 June.
- New in this build: underground pockets of dirt and of gravel.

### Ores
Coal, iron, gold and diamond generate as clustered veins in stone. From this build the number of veins differs per ore type (before, it was random regardless of type). Vein positions did not depend on the world seed (every world had them at the same offsets; fixed 24 June). Copying that quirk is optional.

Numbers are not published for this build. Starting values `[M]`:

| Feature | Attempts per chunk | Max size | Height range (y below) |
|---|---|---|---|
| Dirt | 20 | 32 | 128 |
| Gravel | 10 | 32 | 128 |
| Coal | 20 | 16 | 128 |
| Iron | 20 | 8 | 64 |
| Gold | 2 | 8 | 32 |
| Diamond | 1 | 7 | 16 |

### Trees and plants
- Only the small tree shape (large branching trees removed 7 June). Trunk of about 4 to 6 logs with a leaf crown of radius 2 then 1 `[M]`. More frequent since 11 June.
- This build says it fixed missing logs inside the top of the crown `[C]`.
- Random patches of dandelions, roses, brown mushrooms and red mushrooms.
- Not generated: dungeons, chests, buildings of any kind, moss stone, clay, cactus, sugar cane, snow, ice, pumpkins, lakes (only oceans, springs and cave lava). The brick pyramids and obsidian walls of early Infdev are gone.

## 2. Chunks, saving, world slots

- Chunks are 16 x 128 x 16, generated as the player approaches and stored on disk when out of range. A per-chunk flag records that trees, ores and plants have been placed.
- One folder per world. `level.dat` (gzipped NBT) holds seed, spawn point, time, last-played stamp, size on disk and the player: position, view angles, motion, on-ground flag, fall distance, health, hurt time, attack time, death time, air, fire timer, score, inventory (slot, id, count, damage).
- One file per chunk, named from base-36 chunk coordinates inside two levels of folders (coordinate modulo 64). Per chunk: block ids (32768 bytes), block data, sky light and block light (4 bits each), 256-byte height map, entities, block entities (chest, furnace, sign), population flag, last update time.
- A `session.lock` timestamp stops two programs sharing one world.
- The game saves by itself while playing. Container contents and most entities persist; arrows do not.
- Five world slots. The select screen shows each world's size on disk (usually too low). Worlds can be created, loaded and deleted. Indev save files cannot be loaded.

## 3. Light, time, sky

- 16 light levels (0 to 15), tracked separately for sky light and block light. Open daylight is 15. Sky light falls through dusk to a night minimum of 4.
- Emitters `[L]`: torch 14, lava 15, fire 15, lit furnace 13, brown mushroom 1. Brown mushrooms glow and torches give flame and smoke particles.
- Water and leaves weaken light as it passes `[M]`. No smooth (per-vertex) lighting.
- Full day and night cycle: 20 minutes (24,000 ticks). A 15 June note gives day about 9 min 15 s and night about 8 min, the rest being dawn and dusk. Time 0 is start of day, 12,000 sunset, 13,800 night, 22,200 sunrise `[L]`.
- Sun and moon rise and set. Stars at night `[M]` for this build (present in late Indev).
- No weather, no beds, no sleeping.
- Fog colour #B0D0FF (changes to #C0D8FF on 18 June). Fog and sky darken at night `[M]`.
- Updates: random block ticks drive growth, decay and spreading; scheduled ticks drive fluids and fire. The scheduled tick system was reworked in this build.

## 4. Fluids

### Water
- Source blocks plus flowing blocks of decreasing height, drawn with sloped surfaces. Flow began 15 June.
- Falls before spreading; spreads up to 7 blocks sideways `[L]`, preferring the nearest drop `[L]`; recedes when the source is gone `[M]`. Update delay 5 ticks `[L]`.
- New: a source placed in mid air now spreads sideways as well as falling.
- Pushes entities along the current (shot arrows excepted). New: falling water no longer pushes the player out sideways.

### Lava
- Spreads 3 blocks from the source (4 counting the source); it was 7 before 16 June. Slower than water: about 30 ticks per step `[L]`.
- New: lava springs do not breed new sources, so lava cannot be farmed.
- Sets nearby flammable blocks on fire.

### Shared
- New: flowing water meeting flowing lava makes cobblestone. Flowing water touching a still lava source makes obsidian.
- New: either fluid destroys roses, dandelions, saplings, both mushrooms and wheat crops it flows into. Nothing drops.
- Ladders now survive water.
- No creation of new water sources between two sources is documented (unconfirmed).
- Bucket (3 iron ingots in a V): picks up a water or lava source, also one behind flowing liquid. A full bucket places a source into a cell that is not already liquid. No milk.
- Sponge does nothing. The old Indev "infinite water/lava source" blocks exist as ids but cannot be obtained.

## 5. Gravity, growth, fire, explosions

### Gravity blocks
- Sand and gravel with nothing under them jump instantly to where they would land. No falling-block entity (18 June). Triggered by placing or by a neighbour changing `[M]`.

### Growth and decay
- Grass spreads to lit dirt and turns back to dirt when covered `[M]`.
- Saplings grow into small trees given light `[M]`. Plants need a suitable block below and pop off when it is removed.
- Flowers pop in the dark; ones with open sky survive. Mushrooms want dim light and solid ground `[M]`.
- Hoe on grass or dirt makes farmland. Nearby water moistens it (within 4 blocks `[L]`). Walking on it can turn it back to dirt.
- Wheat has 8 stages. Only the last stage drops anything: wheat and seeds. Seeds first come from hoeing grass. Growth needs light `[M]`.
- Leaves not connected to a log decay. Leaf blocks sometimes drop a sapling `[M]`. No apples from leaves.

### Fire
- Started by flint and steel or by lava. Spreads and burns out. Burns planks, logs, leaves, cloth, bookshelves and TNT.
- Put out by punching. Cannot hang on the side of a non-flammable block.
- Burns mobs, the player and dropped items. Does not smelt.

### TNT and explosions
- Primed by breaking or hitting the block (flint-and-steel-only priming is a much later change), by fire and by other explosions `[M]` for the exact triggers.
- Fuse 4 s, the primed block flashes and falls as an entity. Chain-primed TNT gets a short random fuse, 0.5 to 1.5 s `[L]`.
- Explosion strength: TNT 4, creeper 3 `[L]`. Stronger materials absorb more. Water and lava absorb nearly all `[L]`.
- Hurts and pushes mobs and the player. Dropped items are not destroyed. About 30% of destroyed blocks drop as items `[L]`.
- Blast resistance: obsidian is no tougher than stone in this build; bedrock is effectively indestructible.

## 6. Player movement

No page gives movement numbers for this build. These are `[L]` or `[M]`.

| Quantity | Value | Tag |
|---|---|---|
| Walk speed | 4.3 blocks/s | L |
| Jump height | about 1.25 blocks | L |
| Jump start velocity | 0.42 blocks/tick | M |
| Gravity / vertical drag | 0.08 per tick / x0.98 | M |
| Step up without jumping | 0.5 block (slabs) | M |
| Hitbox / eye height | 0.6 x 1.8 / 1.62 | M |
| Swim speed (surface) | about 2 blocks/s, hold jump to rise | L |
| Ladder up / down | about 2.35 / 3 blocks/s | L |
| Block and entity reach | 4 blocks | M |

- Ladders: walk into one to climb; any part of the body touching it counts, so every-other-block spacing still works.
- Lava and water slow movement; entering water cancels fall distance `[M]`.
- No sprint, sneak, crawl or flight.

## 7. Health and damage

- Maximum 20 hp (10 hearts). No hunger. No natural healing except on Peaceful, about 1 hp/s `[L]`. Food heals at once.
- Brief invulnerability after a hit (about 0.5 s) `[M]`.

| Source | Damage |
|---|---|
| Fall | 1 hp per block beyond 3 `[L]` |
| Drowning | air lasts 15 s `[L]`, then 2 hp per second (changed 25 January) |
| Suffocation (new) | head inside a solid block; 1 hp per half second `[L]` |
| Lava | 1 hp per hit on the player, because of a bug that lasts into Alpha |
| Standing in fire | 1 hp per half second `[L]` |
| Burning afterwards | 1 hp per second `[L]` |
| TNT / creeper | falls off with distance and cover `[L]` |
| Player's arrow | 4 hp |
| Mob attacks | see mob table |
| Void, cactus, starvation, lightning | none |

- Suffocating: the view is covered by a grass-block texture, so walls cannot be seen through.
- Difficulty scales mob damage: Peaceful 0, Easy about half plus 1, Normal x1, Hard x1.5 `[L]`.

### Armour
- Four slots. Sets: cloth (light gray cloth), chain (made from fire blocks, so unobtainable), iron, diamond, gold.
- Armour points are the same for every material: helmet 3, chest 8, legs 6, boots 3 (20 = full bar).
- Better materials last longer. Each point removes about 4% of damage and protection shrinks as pieces wear `[L]`. Armour does not stack.

## 8. Death and respawn

- Death screen with a respawn button (and a way back to the menu `[M]`).
- The camera tips over; the tilt stalls after a few seconds (a bug). The body disappears.
- The whole inventory drops as items. Respawn at the world spawn with full health and nothing carried. A player named "Notch" also drops an apple.
- World spawn is chosen on sand. The player appears at the spawn column and is pushed up to free space.

## 9. Blocks: breaking, placing, using

### Blocks that exist
Stone, grass, dirt, cobblestone, planks, sapling, bedrock, water and lava (flowing and still), sand, gravel, gold ore, iron ore, coal ore, log, leaves, sponge, glass, cloth in 16 colours (red, orange, yellow, chartreuse, green, spring green, cyan, capri, ultramarine, violet, purple, magenta, rose, dark gray, light gray, white), dandelion, rose, brown mushroom, red mushroom, gold block, iron block, slab and double slab, bricks, TNT, bookshelf, mossy cobblestone, obsidian, torch, fire, infinite water and lava sources, chest, gear (unfinished, unobtainable), diamond ore, diamond block, crafting table, wheat crops, farmland, furnace, lit furnace, sign, door, ladder.

### Breaking
- Hold the attack button. A crack overlay grows; changing target or releasing resets it. Slower when underwater or off the ground.
- The right tool class is faster and higher tiers are faster. A wrong tool is penalised (50% slower in Indev).
- Stone and ores drop only when broken with a pickaxe. Tiers as set on 1 February: iron ore needs stone or better, gold ore needs iron or diamond. Diamond ore needs iron or diamond `[M]`. Whether all tiers apply in this build is unconfirmed.
- Logs stopped breaking faster than stone on 19 February (odd, unconfirmed here).
- Bedrock cannot be broken. Fluids cannot be targeted.
- Torches, flowers, mushrooms, saplings, crops and TNT break at once `[M]`.
- If the pickaxe wears out on a stone block, that block drops nothing (quirk from 16 March).

### Break times `[M]` hardness, `[L]` formula
Seconds = hardness x 1.5 (harvestable) or x 5 (not), divided by tool speed: wood 2, stone 4, iron 6, diamond 8, gold 12.
Hardness: leaves 0.2, glass 0.3, ladder 0.4, dirt/sand 0.5, grass/gravel/sponge 0.6, cloth 0.8, stone/sign 1.5 (sign 1), bookshelf 1.5, cobblestone/planks/log/brick/slab/mossy 2, chest/crafting table 2.5, ore 3, door 3, furnace 3.5, metal blocks 5, obsidian 10. A pickaxe or shovel or axe speeds only its own materials.

### Drops
| Block | Drop |
|---|---|
| Stone | cobblestone |
| Grass | dirt `[M]` |
| Coal ore / diamond ore | 1 coal / 1 diamond |
| Iron ore / gold ore | the ore block |
| Log, cloth, flowers, mushrooms, chest, door, sign, ladder, slab | itself (chest also spills contents) |
| Gravel | itself, or flint 10% of the time |
| Glass | nothing |
| Leaves | nothing, or a sapling `[M]` |
| Obsidian | cobblestone (drops itself from 18 June) |
| Mature wheat | wheat and seeds |
| Lit furnace | a lit-furnace item (quirk) |

### Placing and using
- Use button places against the targeted face. Every press within reach swings the arm even if nothing is placed. Entities block placement `[M]`.
- Plants only on their proper ground; torches on floors and walls; ladders on walls; doors are two tall and cannot stand on farmland; breaking the top half drops the door.
- Slab onto slab makes a double slab `[M]`.
- Signs stand on top of a block only (no wall signs), need free space above, are oversized, and open a text editor that pauses the game.
- Use also: opens chest, crafting table, furnace; toggles doors; tills with a hoe; lights with flint and steel; fills or empties a bucket; eats food; fires the bow.
- Crouch-placing does not exist.

## 10. Inventory, items, crafting

### Inventory
- 9 hotbar slots, 27 storage, 4 armour, 2x2 crafting grid. Inventory screen shows a player model.
- Stacks up to 64. Unstackable: tools, weapons, armour, food, doors, buckets `[M]` for buckets.
- Left click: pick up, put down, swap or merge a whole stack. Right click: take half, or place one. Repeated clicks on a crafting result keep adding to the held stack.
- Q drops one item `[M]` for count; clicking outside the window drops the held stack.
- Walk over items to collect them after a short delay. No shift-click, no drag-spread, no double-click gather.

### Tools
| Material | Uses |
|---|---|
| Wood | 33 |
| Stone | 65 |
| Iron | 129 |
| Diamond | 513 |
| Gold | 33 |
| Flint and steel | 65 |

Attack damage in hp (fist 1):

| | Wood | Stone | Iron | Diamond | Gold |
|---|---|---|---|---|---|
| Shovel | 1 | 2 | 3 | 4 | 1 |
| Pickaxe | 2 | 3 | 4 | 5 | 2 |
| Axe | 3 | 4 | 5 | 6 | 3 |
| Sword | 4 | 6 | 8 | 10 | 4 |

A sword loses 1 use per mob hit and 2 per block broken. Swords break soft blocks about 1.5 times faster than a hand. No attack cooldown, no critical hits, no blocking.

### Items
Tools (5 materials of shovel, pickaxe, axe, sword, hoe), flint and steel, bow, arrow, coal, diamond, iron ingot, gold ingot, stick, bowl, mushroom stew, string, feather, sulphur (gunpowder), seeds, wheat, bread, armour pieces, flint, raw and cooked porkchop, painting, apple, golden apple, sign, door, bucket, water bucket, lava bucket.

### Food (hp)
Apple 4, raw porkchop 3, cooked porkchop 8, bread 5, mushroom stew 10, golden apple 20. Mushrooms cannot be eaten.

### Bow
- Fires on use, instantly, no charging; holding the button repeats. Needs and consumes arrows. No durability. Arrows follow a falling arc (about 15 blocks level, about 50 at best angle), stick in blocks, fall if the block goes, and can be collected.

### Crafting recipes
| Result | Pattern |
|---|---|
| 4 planks | 1 log |
| 4 sticks | 2 planks stacked |
| 4 torches | coal over stick |
| Crafting table | 2x2 planks |
| Chest | 8 planks ring |
| Furnace | 8 cobblestone ring |
| 3 slabs | row of 3 cobblestone |
| Gold, iron, diamond block | 3x3 of ingot or gem |
| TNT | 3x3 checker, sulphur in corners and centre, sand between |
| Tools | usual shapes from planks, cobblestone, iron, diamond, gold plus sticks |
| Armour | usual shapes (5, 8, 7, 4 units) |
| Bow | 3 string in a column beside 3 sticks bent in a V shape |
| 4 arrows | iron ingot, stick, feather in a column |
| Bread | row of 3 wheat |
| 4 bowls | 3 planks in a V `[M]` for yield |
| Mushroom stew | bowl, red and brown mushroom |
| Golden apple | apple ringed by 8 gold blocks |
| Flint and steel | iron ingot and flint, diagonal |
| Bucket | 3 iron ingots in a V |
| Painting | 8 sticks around a cloth `[C]` |
| Door (1) | 6 planks, 2x3 |
| Sign (1) | 6 planks over 1 stick |
| Ladder (1) | 7 sticks in an H |
| Light gray cloth | 9 string |

### Furnace
- Input, fuel and output slots with flame and progress indicators. 8 s per item. One output per input. Keeps running while the screen is closed.
- Fuel in items smelted: stick 0.5, planks 1.5, coal 8. Other wooden blocks as fuel: unconfirmed.
- Recipes: iron ore to ingot, gold ore to ingot, sand to glass, cobblestone to stone, raw to cooked porkchop. Nothing else.

## 11. Mobs and entities

### Natural mobs
Hostile mobs appear only in darkness, passive ones only in light. Natural spawning resumed 15 April, was thinned 20 April, and hostile spawns were cut sharply on 7 June. Exact light thresholds, group sizes, caps, minimum distance and despawn range are unpublished for this build. Starting values `[M]`: hostile at light 7 or less, passive on grass at light 9 or more, none within 24 blocks of the player, removal when very far (128 blocks).

| Mob | Health (hp) | Attack | Behaviour | Drops |
|---|---|---|---|---|
| Zombie | 20 `[C]` | melee 5 on Normal `[M]` | chases; burns in sunlight above level 7 | 0-2 feathers |
| Skeleton | 20 `[C]` | arrows, about 4 `[M]` | shoots from range; burns in sunlight | 0-2 arrows |
| Spider | 20 `[C]` | melee 2 `[M]` | neutral in bright light unless hit; eyes glow; climbs walls `[M]` | 0-2 string |
| Creeper | 20 `[C]` | explosion | approaches, swells, explodes | 0-2 sulphur |
| Pig | 10 | none | wanders; own sounds | 0-2 raw porkchop |
| Sheep | 10 | none | wanders; own sounds | none on death; punching a woolly sheep drops 1-3 light gray cloth |

- Hostile mobs go for a player within about 24 blocks and tend to avoid cliffs and lava. No true pathfinding is documented.
- Mobs take knockback, drown, burn in lava, take fall damage `[M]`.
- Sheep regrowing cloth: unconfirmed (grass eating was removed in February).

### Present in the files, not in normal play
- Giant: 100 hp, very high damage `[L]`.
- Monster: player-shaped zombie-like, 20 hp, 2 damage `[L]`.
- Mob: player-shaped, cannot walk, can float and look around.

### Other entities
- Dropped item: small block or flat sprite, spins and bobs `[M]`, casts a shadow, flies into the player on pickup, destroyed by fire and lava, expires after 5 minutes `[M]`.
- Arrow: see Bow.
- Primed TNT: see section 5.
- Painting: hangs on walls, drops when hit or unsupported. Sizes in blocks: 1x1 Kebab, Aztec, Alban, Aztec2, Bomb, Plant, Wasteland; 2x1 Pool, Courbet, Sea, Sunset; 1x2 Wanderer; 4x2 Fighters; 2x2 Match, Bust, Stage, Void, SkullAndRoses; 4x4 Pointer. A random one that fits is chosen `[M]`.

## 12. Difficulty

Peaceful, Easy, Normal, Hard, chosen in Options. Peaceful removes hostile mobs, heals the player, and arrows bounce off the player. Damage scaling in section 7.

## 13. Screens and menus

- Title: logo, random yellow splash line, "Single player", "Multi player" (greyed out), "Options...", version text, tiled dirt background. No scrolling background. A quit button there is unconfirmed.
- Select World: five slots (empty ones marked), size per world, "Delete world...", cancel. Delete asks for confirmation `[M]`.
- Options (carried forward, not listed on any one page): Music on/off, Sound on/off, Invert mouse, Show FPS, Render distance (Far, Normal, Short, Tiny), View bobbing, 3D anaglyph, Limit framerate, Difficulty, Graphics (Fancy/Fast, since 15 June), Controls..., Done. No sliders.
- Controls: list of actions with rebindable keys.
- Pause (Esc, stops the game): "Options...", "Back to game", "Change world...", "Quit game".
- Inventory, crafting table (3x3), furnace, chest (27 slots; two adjacent chests give 54), sign editor, death screen.
- HUD: crosshair that inverts the colour behind it, hotbar with counts and wear bar `[M]`, 10 hearts, armour bar when armour is worn, air bubbles underwater, held item and hand.
- Show FPS adds a text block: version, FPS, chunk updates, renderer and entity counts (labels C, E, P, All and others) and memory use.
- No chat, no loading screen, no achievements, no language or resource-pack menus.

## 14. Controls

| Action | Key |
|---|---|
| Move | W A S D |
| Jump / swim up / climb | Space (climbing also by walking into ladder) |
| Break, attack | left mouse |
| Place, use | right mouse |
| Pick the targeted block (if in hotbar) | middle mouse `[M]` |
| Select slot | 1-9, mouse wheel |
| Inventory | I |
| Drop | Q |
| Cycle render distance | F |
| Third person | F5 |
| Isometric world screenshot | F7 |
| Fullscreen | F11 |
| Pause, close screen | Esc |
| Chat | T bound but useless offline `[M]` |

Save-spawn and return-to-spawn keys from Classic (Enter, R): unconfirmed. No F1, F2 or F3 functions.

## 15. Sound

- Positional sound engine (OpenAL). The original is silent today only because its sound files are no longer served; the code plays them.
- Expected events: per-material dig and step sounds (stone, wood, gravel, grass, cloth, sand `[M]`), glass shatter, item pickup pop `[M]`, splash and swim, bow shot and arrow hit, fuse, explosion, fire `[M]`, player hurt, pig idle and hurt, sheep idle and hurt. Zombie, skeleton, spider and creeper have no idle voices of their own yet `[M]` for all but zombie.
- No music. Flowing-water ambience arrives 27 June.

## 16. Rendering

- Render distances: Far, Normal, Short, Tiny; fog end about 256, 128, 64, 32 blocks `[M]`. F reloads chunks when cycling.
- Distance fog; tinted underwater view with water texture; orange fog in lava `[M]`.
- Clouds drift at about y 108 `[M]` for this build: translucent 3D slabs on Fancy, flat sheet on Fast.
- Fast graphics: opaque leaves (which then count as solid for torches, doors and spawning), flat clouds, no entity shadows.
- Particles: block break and hit, flame, smoke, lava pop, water-edge spray, splash, bubble, explosion.
- Held item: hand visible again (hidden by a bug since 11 June) in a new position. Blocks as small cubes, items as thick sprites. Swing on attack and use, dip on item change `[M]`.
- View bobbing while walking (toggle). Hurt tilt `[M]`, death tilt.
- F5 third-person view from behind with the player model; no front view `[M]`. A bug shows rain-like water particles at sea level while F5 is active.
- Selection outline on the targeted block; staged crack overlay.
- Burning entities show flames; fire overlay on the player's view `[M]`.
- Water no longer has raised or offset surface corners (removed in this build).

## 17. Conflicts and open points

1. Bottom layer: the version page says converted worlds get air there; the Bedrock page says an extra bedrock layer with some stone; the Void page dates bedrock to 16 June.
2. Logs inside leaf crowns: 16 June and the Tree page (17 June, first build) say none; this build says that was fixed; the Tree page puts their return on 18 June.
3. Cave lava below y = 12 against "lava no longer generates at bedrock level".
4. Lava plus water: the version page gives cobblestone (both flowing) and obsidian (still lava); the Lava page says obsidian in every case.
5. Day length: 20-minute cycle against the day and night durations of 15 June.
6. Hostile health: the 2 February Indev note gives 10 hp to all six mobs; later pages give hostile mobs 20. Recommended: 20.
7. Painting recipe cloth: light gray only, or any colour.

## 18. Feature checklist

Status: PRESENT, ABSENT, UNCONFIRMED. Test each PRESENT line; check that each ABSENT line does not happen.

### World
1. Infinite terrain in X and Z — PRESENT
2. Height limit 128 — PRESENT
3. Sea level 64 with water fill — PRESENT
4. 3D noise terrain with overhangs — PRESENT
5. Large islands and tall flat-cut peaks — PRESENT
6. Sand and gravel beaches — PRESENT
7. Bedrock floor — PRESENT
8. Lava sea beneath the map — ABSENT
9. Death by falling out of the world — ABSENT
10. Placing blocks in the lowest layer — PRESENT
11. Regional branching caves — PRESENT
12. Lava lakes low in caves — PRESENT
13. Underground water and lava springs — PRESENT
14. Surface springs — PRESENT
15. Dirt pockets underground — PRESENT
16. Gravel pockets underground — PRESENT
17. Coal, iron, gold, diamond veins — PRESENT
18. Per-ore vein counts — PRESENT
19. Exact ore heights and vein sizes of section 1 — UNCONFIRMED
20. Ore positions independent of seed — PRESENT
21. Small trees — PRESENT
22. Large branching trees — ABSENT
23. Dandelion and rose patches — PRESENT
24. Brown and red mushroom patches — PRESENT
25. Biomes — ABSENT
26. Snow, ice, cactus, clay, sugar cane — ABSENT
27. Dungeons, spawners, loot chests — ABSENT
28. Generated buildings — ABSENT
29. Far terrain wall near 12,550,821 — PRESENT

### Saving
30. Chunked streaming and on-disk chunks — PRESENT
31. Autosave — PRESENT
32. Five world slots — PRESENT
33. Delete world — PRESENT
34. World size shown in slot list — PRESENT
35. Named worlds or seed entry — ABSENT
36. Chest, furnace, sign contents persist — PRESENT
37. Arrows persist after reload — ABSENT
38. Loading screen with progress — ABSENT

### Light and sky
39. Light levels 0-15, sky and block — PRESENT
40. Night sky light of 4 — PRESENT
41. 20-minute day cycle — PRESENT
42. Sun and moon — PRESENT
43. Stars — UNCONFIRMED
44. Torch, lava, fire light — PRESENT
45. Glowing brown mushroom — PRESENT
46. Smooth lighting — ABSENT
47. Weather — ABSENT
48. Beds and sleeping — ABSENT

### Fluids
49. Flowing water — PRESENT
50. Flowing lava, shorter and slower — PRESENT
51. Sloped fluid surfaces — PRESENT
52. Water from a floating source spreads sideways — PRESENT
53. Currents push entities — PRESENT
54. Falling water pushes player out sideways — ABSENT
55. Cobblestone from two flows — PRESENT
56. Obsidian from water on a lava source — PRESENT
57. Fluids destroy plants without drops — PRESENT
58. Water drops the plants it destroys — ABSENT
59. Ladders survive water — PRESENT
60. Infinite lava farming — ABSENT
61. New water source between two sources — UNCONFIRMED
62. Water and lava buckets — PRESENT
63. Working sponge — ABSENT

### Gravity, growth, fire, explosions
64. Sand and gravel drop instantly — PRESENT
65. Animated falling blocks — ABSENT
66. Grass spreading — PRESENT
67. Saplings grow — PRESENT
68. Leaf decay — PRESENT
69. Saplings from leaves — UNCONFIRMED
70. Flowers die in the dark — PRESENT
71. Farmland, moisture, trampling — PRESENT
72. Eight-stage wheat — PRESENT
73. Bone meal — ABSENT
74. Fire spread and burn-out — PRESENT
75. Punch out fire — PRESENT
76. TNT with 4 s flashing fuse — PRESENT
77. TNT primed by hitting it — UNCONFIRMED
78. Chain reactions — PRESENT
79. Explosions weakened by strong blocks — PRESENT
80. Items survive TNT blasts — PRESENT

### Player and health
81. Walk, jump, swim — PRESENT
82. Ladder climbing — PRESENT
83. Sneaking — ABSENT
84. Sprinting — ABSENT
85. Flying — ABSENT
86. Exact movement constants of section 6 — UNCONFIRMED
87. 20 hp health — PRESENT
88. Hunger — ABSENT
89. Instant healing from food — PRESENT
90. Peaceful regeneration — PRESENT
91. Fall damage — PRESENT
92. Drowning with air bubbles — PRESENT
93. Suffocation damage — PRESENT
94. Grass texture covering view when buried — PRESENT
95. Lava damage reduced by bug — PRESENT
96. Fire and burning damage — PRESENT
97. Explosion damage — PRESENT
98. Knockback and hurt flash — UNCONFIRMED
99. Armour reduces damage and wears — PRESENT
100. Death screen and respawn — PRESENT
101. Inventory drops on death — PRESENT
102. Apple drop for the name "Notch" — PRESENT
103. Experience points or levels — ABSENT

### Blocks, items, crafting
104. Timed breaking with cracks — PRESENT
105. Tool class and tier speeds — PRESENT
106. Pickaxe required for stone and ore drops — PRESENT
107. Ore tier requirements — UNCONFIRMED
108. Gravel sometimes gives flint — PRESENT
109. Glass drops nothing — PRESENT
110. No drop when pickaxe breaks on stone — PRESENT
111. Obsidian yields cobblestone — PRESENT
112. Sixteen cloth colours exist — PRESENT
113. Slabs and double slabs — PRESENT
114. Stairs, fences — ABSENT
115. Doors — PRESENT
116. Ladders — PRESENT
117. Standing signs with editable text — PRESENT
118. Wall signs — ABSENT
119. Paintings (listed set) — PRESENT
120. Single and large chests — PRESENT
121. Crafting table 3x3 and inventory 2x2 — PRESENT
122. Recipe book — ABSENT
123. Stack limit 64 — PRESENT
124. Right-click halves or places one — PRESENT
125. Shift-click transfer — ABSENT
126. Drop with Q — PRESENT
127. Furnace smelting, 8 s per item — PRESENT
128. Fuels stick, planks, coal — PRESENT
129. Lava bucket as fuel — ABSENT
130. Tool durability values of section 10 — PRESENT
131. Swords and tools deal tiered damage — PRESENT
132. Hoes — PRESENT
133. Flint and steel with 65 uses — PRESENT
134. Bow with instant fire — PRESENT
135. Charged bow — ABSENT
136. Collectable arrows — PRESENT
137. Mushroom stew and bowl — PRESENT
138. Bread — PRESENT
139. Golden apple — PRESENT
140. Chain armour craftable in normal play — ABSENT
141. Boats, minecarts, rails — ABSENT
142. Redstone, levers, buttons — ABSENT
143. Dyes — ABSENT
144. Fishing — ABSENT
145. Saddles and pig riding — ABSENT
146. Enchanting, potions — ABSENT

### Mobs
147. Zombie — PRESENT
148. Skeleton shooting arrows — PRESENT
149. Spider, neutral in daylight — PRESENT
150. Glowing spider eyes — PRESENT
151. Creeper explosion — PRESENT
152. Pig — PRESENT
153. Sheep, cloth when punched — PRESENT
154. Cow, chicken, squid, wolf, slime, ghast — ABSENT
155. Natural spawning by light — PRESENT
156. Spawn thresholds, caps, despawn ranges — UNCONFIRMED
157. Undead burn in sunlight — PRESENT
158. Mob drops of section 11 — PRESENT
159. Mob health values — UNCONFIRMED
160. Mob attack damage values — UNCONFIRMED
161. Pathfinding around obstacles — UNCONFIRMED
162. Giants spawn naturally — ABSENT
163. Player-shaped Mob/Monster spawn naturally — ABSENT
164. Breeding, baby animals — ABSENT
165. Four difficulty levels — PRESENT
166. Arrows bounce off player on Peaceful — PRESENT

### Interface, controls, sound, rendering
167. Title screen with splash text — PRESENT
168. Greyed-out multiplayer button — PRESENT
169. Working multiplayer — ABSENT
170. Select World screen — PRESENT
171. Options toggles of section 13 — PRESENT
172. Volume sliders — ABSENT
173. Key rebinding screen — PRESENT
174. Pause menu that freezes the game — PRESENT
175. "Save and quit to title" button — ABSENT
176. Inventory, crafting, furnace, chest screens — PRESENT
177. Hearts, armour bar, hotbar — PRESENT
178. Inverting crosshair — PRESENT
179. FPS and debug text option — PRESENT
180. F3 debug screen, coordinates display — ABSENT
181. Chat — ABSENT
182. F5 third person — PRESENT
183. F7 isometric screenshot — PRESENT
184. F2 screenshot — ABSENT
185. F11 fullscreen — PRESENT
186. F cycles render distance — PRESENT
187. Sound effects — PRESENT
188. Own idle voices for pig and sheep — PRESENT
189. Music — ABSENT
190. Four render distances with fog — PRESENT
191. 3D and 2D clouds — PRESENT
192. Fancy/Fast graphics — PRESENT
193. Break, flame, splash, bubble particles — PRESENT
194. Visible hand and held item — PRESENT
195. View bobbing option — PRESENT
196. 3D anaglyph option — PRESENT
197. Limit framerate option — PRESENT
198. Entity and item shadows — PRESENT
199. Underwater tint and bubbles — PRESENT
200. Dark screen-edge vignette — ABSENT
201. F6 frame-time graph — ABSENT
