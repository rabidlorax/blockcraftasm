# Blockcraft ASM

A block-building sandbox for 64-bit Windows, written entirely in x86-64
assembly (NASM). No C, no C runtime, no libraries and no asset files: it calls
the Windows system DLLs directly; textures, mob skins, font and sounds are
built into the program. The processor needs SSE4.1.

Run `blockcraft.exe`. The title screen opens; choose Singleplayer and one of
the five world slots (an empty slot makes a new world).

## Controls

| Input | Action |
|---|---|
| W A S D | move |
| mouse | look |
| Space | jump, swim up, climb |
| left button | break (hold), attack |
| right button | place, use, open, eat, shoot |
| middle button | pick the block you aim at, if it is in the hotbar |
| 1-9, wheel | choose a hotbar slot |
| E | inventory and 2 x 2 crafting |
| Q | drop one of the held item |
| F | cycle render distance (Far, Normal, Short, Tiny) |
| F5 | third person |
| F7 | isometric picture of the world around you (`screenshots\` beside the exe) |
| F11 | fullscreen |
| Esc | pause; close a screen |

Movement, jump, inventory, drop and render distance can be rebound under
Options > Controls.

In the inventory, crafting table, furnace and chest screens the left button
picks up or puts down a whole stack, the right button takes half or puts one,
and a click outside the window throws the held stack. After placing a sign,
type its four lines (Enter or the arrow keys change line) and press Esc or
Done.

## What is in it

- an endless world, 128 blocks high, with the sea at 64: hills, overhangs,
  beaches, caves, lava pools, springs, ore veins, dirt and gravel pockets,
  trees, flowers and mushrooms; far enough out the terrain breaks into a wall
- mining with cracks, tool classes and tiers, tool wear, drops; building with
  slabs, torches, ladders, doors, signs and paintings
- crafting, furnaces, single and large chests, buckets, farming, bow and
  arrows, TNT, flint and steel
- flowing water and lava, falling sand and gravel, growing grass, saplings and
  wheat, decaying leaves, spreading fire
- health, falling, drowning, suffocation, fire, explosions, armour, food,
  death and respawn
- zombie, skeleton, spider, creeper, pig and sheep, with four difficulties
- day and night, sky and block light, sun, moon, stars, clouds, fog, particles
  and entity shadows
- sound effects (no music, as in the target version)
- options: sound, mouse inversion, FPS and debug text, render distance, view
  bobbing, 3D anaglyph, frame limit, difficulty, Fancy or Fast graphics, key
  bindings

How closely each part matches the target version is listed, item by item, in
`coordination/audit/`; the checklist is in `spec/mechanics.md` section 18.

## Files it writes

Everything stays beside the exe: worlds in `saves\world1` .. `saves\world5`,
settings in `saves\options.txt`, F7 pictures in `screenshots\`. A world is
saved while you play, when you pause, when you leave it, when you close the
window and when Windows shuts down. One world can be open in only one copy of
the game at a time.

## Building

Needs NASM and the MinGW-w64 `gcc` (used only as the linker). The WinLibs
package has both: `winget install BrechtSanders.WinLibs.POSIX.UCRT`

    powershell -ExecutionPolicy Bypass -File build.ps1

build.ps1 assembles every `.asm` under `src/` and links them; it works in any
copy of the project.

If the game crashes, `crash.log` beside the exe says where (offsets are
looked up in `build/blockcraft.map`).

## Source

Modules under `src/` (core, world, gen, items, player, entity, mobs, render,
art, ui, audio, test). `coordination/ARCHITECTURE.md` has the module map, the
interfaces and the work packages.

The picture is drawn on the CPU at 640 x 360 and scaled to the window. Each
pixel walks a ray through the block grid on several threads (with AVX2, eight
rays at a time through open air). A further thread enlarges and shows the frame
while the next one is drawn.

## Test modes

    tools/test.sh [prefix]                      build + self-test under a lock
    tools/test.sh --build | --shot FILE ...     build only / build and one frame
    tools/test.sh --perf [w h dist packets]     time of each part of a frame
    blockcraft.exe --selftest [prefix] > r.txt  scripted checks (exit code = failures)
    blockcraft.exe --list                       names of all tests
    blockcraft.exe --shot out.bmp [x y z yaw pitch] [pause] [gallery] [loading]
    blockcraft.exe --bench                      average frame time (not casually)

Environment: BC_THREADS caps render threads, BC_GEN_THREADS chunk threads.

## Workspaces

    tools/ws.sh new <name> | update <name> | merge <name> | status <name> | list | rm <name>
