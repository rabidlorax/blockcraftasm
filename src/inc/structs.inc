; Blockcraft ASM - shared record layouts. Owner: ARCH.
; Each record is a fixed-size block of memory; fields are byte offsets.
; Packages may use the bytes reserved for them (E_DATA.., ray R_USER..) freely.
%ifndef STRUCTS_INC
%define STRUCTS_INC

; ---------------------------------------------------------------- item stack (8 bytes)
%define ST_ID        0                   ; word: block id 1..255 or item id 256..327, 0 empty
%define ST_COUNT     2                   ; byte: 1..64 (0 = empty)
%define ST_DMG       4                   ; word: damage taken (tools, armour)
%define STACK_SIZE   8

; player inventory (state.asm): inv_main 36 stacks (0..8 hotbar, 9..35
; storage), inv_armor 4 (helmet, chest, legs, boots), inv_craft 4 (2x2 grid),
; inv_cursor 1 (stack held by the mouse in a screen)
%define INV_MAIN     36
%define INV_HOTBAR   9
%define INV_ARMOR    4

; ---------------------------------------------------------------- entity (256 bytes)
%define E_TYPE       0                   ; dd ET_*
%define E_FLAGS      4                   ; dd EF_*
%define E_X          8                   ; float, feet centre, relative to the origin
%define E_Y          12
%define E_Z          16
%define E_PX         20                  ; position at the start of the tick
%define E_PY         24
%define E_PZ         28
%define E_VX         32                  ; blocks per tick
%define E_VY         36
%define E_VZ         40
%define E_YAW        44                  ; radians, same convention as the player
%define E_PITCH      48
%define E_HW         52                  ; half width of the box
%define E_H          56                  ; height of the box
%define E_HEALTH     60                  ; dd hp
%define E_HURT       64                  ; dd ticks of hurt flash left
%define E_FIRE       68                  ; dd ticks of burning left
%define E_AIR        72                  ; dd ticks of air left
%define E_AGE        76                  ; dd ticks alive
%define E_DEATH      80                  ; dd ticks since death (0 = alive)
%define E_FALL       84                  ; float fall distance
%define E_UID        88                  ; dd unique id (never 0)
%define E_TARGET     92                  ; dd uid of the target entity, -1 = player, 0 none
%define E_COOLDOWN   96                  ; dd attack cooldown ticks
%define E_LIMB       100                 ; float limb swing phase (renderer)
%define E_LIMBSPD    104                 ; float limb swing amount
%define E_BODYYAW    108                 ; float
%define E_INVULN     112                 ; dd ticks of invulnerability left
%define E_DATA       128                 ; 128 bytes for the type (item stack, fuse...)
%define ENT_SIZE     256
%define ENT_MAX      512

%define EF_ACTIVE    0x0001
%define EF_DEAD      0x0002              ; removed at the end of the tick
%define EF_GROUND    0x0004
%define EF_WATER     0x0008
%define EF_LAVA      0x0010
%define EF_COLLIDED  0x0020              ; hit something sideways this tick
%define EF_NOGRAV    0x0040
%define EF_NOSAVE    0x0080              ; not written to chunk files (arrows)

; ---------------------------------------------------------------- entity type row (64 bytes)
%define ETY_NAME     0                   ; dq string
%define ETY_TICK     8                   ; dq void tick(rcx entity)
%define ETY_RENDER   16                  ; dq void render(rcx entity, xmm1 partial tick)
%define ETY_SAVE     24                  ; dq eax bytes = save(rcx entity, rdx buf, r8d cap)
%define ETY_LOAD     32                  ; dq eax ok = load(rcx entity, rdx buf, r8d len)
%define ETY_HW       40                  ; float half width
%define ETY_H        44                  ; float height
%define ETY_HEALTH   48                  ; dd starting hp
%define ETY_HURT     56                  ; dq eax took = hurt(rcx entity, edx hp, r8 source entity or 0)
%define ETY_SIZE     64

; ---------------------------------------------------------------- block registry row (128 bytes)
%define BR_NAME      0                   ; dq string
%define BR_HARD      8                   ; float hardness, -1 unbreakable
%define BR_FLAGS     12                  ; dd BF_*
%define BR_TTOP      16                  ; db tiles: top, bottom, side, front
%define BR_TBOT      17
%define BR_TSIDE     18
%define BR_TFRONT    19
%define BR_SHAPE     20                  ; db SH_*
%define BR_EMIT      21                  ; db light emitted 0..15
%define BR_OPACITY   22                  ; db light absorbed 0..15
%define BR_TOOL      23                  ; db TOOL_* that speeds it up
%define BR_TIER      24                  ; db TIER_* minimum pickaxe tier for a drop
%define BR_MAT       25                  ; db MAT_* sound material
%define BR_DMIN      26                  ; db drop count min
%define BR_DMAX      27                  ; db drop count max
%define BR_DROP      28                  ; dw dropped id (0 none)
%define BR_DCHANCE   30                  ; db drop chance in percent (0 = always)
%define BR_FIRE_ENC  31                  ; db fire spread chance (encouragement)
%define BR_FIRE_BURN 32                  ; db burn chance (flammability)
%define BR_RESIST    36                  ; float blast resistance
; callbacks, 0 = none. All Win64: ecx x, edx y, r8d z (absolute block)
%define BR_RTICK     40                  ; random tick
%define BR_STICK     48                  ; scheduled tick
%define BR_NEIGHBOR  56                  ; neighbour changed (r9d = id of the changed neighbour)
%define BR_ADDED     64                  ; just placed into the world
%define BR_REMOVED   72                  ; just removed (r9d = old data)
%define BR_USE       80                  ; right click: eax 1 = handled (no placing)
%define BR_CANPLACE  88                  ; eax 1 = may be placed here (r9d = face 0..5)
%define BR_DROPS     96                  ; custom drops: drop items at the block (r9d = old data)
%define BR_HIT       104                 ; left click start (TNT priming, fire punching)
%define BR_SIZE      128

; ---------------------------------------------------------------- item registry row (64 bytes)
%define IR_NAME      0                   ; dq string
%define IR_STACK     8                   ; db max stack
%define IR_FLAGS     9                   ; db IF_*
%define IR_TOOL      10                  ; db TOOL_*
%define IR_TIER      11                  ; db TIER_* (gold = TIER_WOOD harvest)
%define IR_DURA      12                  ; dw uses (0 = none)
%define IR_ATTACK    14                  ; db hp dealt to mobs
%define IR_HEAL      15                  ; db hp restored when eaten
%define IR_SPEED     16                  ; float dig speed on matching blocks
%define IR_PLACE     20                  ; dw block placed (IF_PLACES)
%define IR_ARMSLOT   22                  ; db armour slot 0..3
%define IR_ARMPTS    23                  ; db armour points
%define IR_USE       24                  ; dq eax used = use(rcx stack ptr, edx face, r8d hit kind)
%define IR_SIZE      64

; ---------------------------------------------------------------- UI screen (64 bytes)
%define SCR_DRAW     0                   ; dq void draw(xmm0 frame seconds)
%define SCR_KEY      8                   ; dq void key(ecx vk, edx 1 down / 0 up)
%define SCR_CHAR     16                  ; dq void char(ecx character)
%define SCR_MOUSE    24                  ; dq void mouse(ecx x, edx y, r8d button 0 move 1 L 2 R 3 M, r9d down)
%define SCR_OPEN     32                  ; dq void open()
%define SCR_CLOSE    40                  ; dq void close()
%define SCR_FLAGS    48                  ; dd SF_*
%define SCREEN_SIZE  64
%define SF_PAUSES    1                   ; the game does not tick while it is open
%define SF_WORLD     2                   ; draw the world behind it

; ---------------------------------------------------------------- chunk slot (32 bytes)
%define CS_CX        0                   ; dd chunk x
%define CS_CZ        4                   ; dd chunk z
%define CS_STATE     8                   ; dd CSS_*
%define CS_FLAGS     12                  ; dd CSF_*
%define CS_JOB       16                  ; dd job index while loading
%define CSLOT_SIZE   32
%define CSS_EMPTY    0
%define CSS_LOADING  1
%define CSS_READY    2
%define CSF_POPULATED 1                  ; trees, ores, plants placed
%define CSF_DIRTY    2                   ; differs from its file
%define CSF_FLUIDS_SCANNED 0x10000       ; fluids.asm (FL_SCANNED): searched for
                                         ; flowing blocks; RAM only, never saved

; ---------------------------------------------------------------- chunk buffer
; A chunk outside the window (generation job, file image):
%define CB_BLOCKS    0                   ; CHUNK_CELLS bytes, index y<<8 | z<<4 | x
%define CB_DATA      32768               ; CHUNK_CELLS bytes, low 4 bits used
%define CB_LIGHT     65536               ; CHUNK_CELLS bytes: sky << 4 | block
%define CB_HMAP      98304               ; 256 bytes: first y with open sky, index z<<4 | x
%define CB_CX        98560               ; dd
%define CB_CZ        98564               ; dd
%define CB_FLAGS     98568               ; dd CSF_*
%define CB_EXTRA_LEN 98572               ; dd bytes in CB_EXTRA
%define CB_EXTRA     98576               ; block entities + entities from the file
%define CB_EXTRA_MAX 65536
%define CHUNKBUF_SIZE (CB_EXTRA + CB_EXTRA_MAX)

; ---------------------------------------------------------------- ray context (renderer)
; One per render thread; rbp points at it inside the ray caster. Shape hooks
; get it in rcx (see render/shapes.asm).
%define R_DX         0                   ; float ray direction (not normalised)
%define R_DY         4
%define R_DZ         8
%define R_WATER      12                  ; ray went through a water surface
%define R_WCOL       16                  ; colour of that surface
%define R_WT         20                  ; distance to it
%define R_COL        24
%define R_FOG        28
%define R_CX         32                  ; dd absolute cell of the shape being tested
%define R_CY         36
%define R_CZ         40
%define R_ID         44                  ; dd block id
%define R_DATAV      48                  ; dd block data
%define R_TIN        52                  ; float distance where the ray enters the cell
%define R_TOUT       56                  ; float distance where it leaves
%define R_FACE       60                  ; dd entry face: 0 x, 1 y, 2 z
%define R_LIGHT      64                  ; dd light byte of the cell (sky << 4 | block)
%define R_HIT_T      68                  ; out: float distance of the hit
%define R_HIT_COL    72                  ; out: dd final colour (shaded)
%define R_ZT         76                  ; out of the whole ray: float depth for zbuf
%define R_USER       80                  ; 48 bytes free for shape code
%define R_SAVE       128                 ; 160 bytes: ray caster spill area
%define RAY_CTX_SIZE 288

%endif
