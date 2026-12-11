; Blockcraft ASM - tests of the ray caster and the sky. Owner: P03.
; With the environment variable BC_SHOTS set, "render: shots" also writes
; views of day, dusk, night, water, under water and lava to build/*.bmp.
%include "testlib.inc"

extern CreateFileA, WriteFile, CloseHandle, GetEnvironmentVariableA

%define TEST_SEED  12345
%define EYE_HEIGHT 1.62

; world time of day
%macro AT_TIME 1
    mov qword [world_time], %1
%endmacro

; put the eye at (x, y, z) looking along (yaw, pitch)
%macro EYE 5
    mov dword [player_x], __float32__(%1)
    mov dword [player_y], __float32__(%2)
    movss xmm0, [player_y]
    subss xmm0, [f_eye]
    movss [player_y], xmm0
    mov dword [player_z], __float32__(%3)
    mov dword [yaw], __float32__(%4)
    mov dword [pitch], __float32__(%5)
%endmacro

; fill x0..x1, y0..y1, z0..z1 with id | data << 8
%macro BOX 7
    mov dword [box + 0], %1
    mov dword [box + 4], %2
    mov dword [box + 8], %3
    mov dword [box + 12], %4
    mov dword [box + 16], %5
    mov dword [box + 20], %6
    mov ecx, %7
    call fill_box
%endmacro

%macro SHOT 1
    [section .rdata]
    %%n: db %1, 0
    __?SECT?__
    lea rcx, [%%n]
    call save_shot
%endmacro

section .rdata align=16
f_eye:      dd EYE_HEIGHT
env_shots:  db "BC_SHOTS", 0
bmp_head:   db "BM"
            dd 54 + SCR_W * SCR_H * 4
            dw 0, 0
            dd 54
            dd 40, SCR_W, -SCR_H
            dw 1, 32
            dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0

section .bss
box:        resd 6
rt_before:  resd SCR_W * SCR_H          ; a frame to compare with
avg:        resd 3                      ; average red, green, blue
env_value:  resb 16

section .text

; r9d = ecx, box from [box]; blocks written raw
fill_box:
    PROC_BEGIN
    mov r15d, ecx
    mov r12d, [box + 0]
.x:
    mov r13d, [box + 4]
.y:
    mov r14d, [box + 8]
.z:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, r15d
    call world_set_raw
    inc r14d
    cmp r14d, [box + 20]
    jle .z
    inc r13d
    cmp r13d, [box + 16]
    jle .y
    inc r12d
    cmp r12d, [box + 12]
    jle .x
    PROC_END

; a fresh world with the origin at (0, 0): relative = absolute
flat_world:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    xor ecx, ecx
    mov edx, 110
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov dword [target_valid], 0
    PROC_END

; clear a space above y = 90 around the centre and relight it
clear_sky:
    PROC_BEGIN
    BOX -20, 90, -20, 20, 127, 20, B_AIR
    PROC_END

relight:
    PROC_BEGIN
    mov ecx, -24
    mov edx, -24
    mov r8d, 25
    mov r9d, 25
    call light_relight_area
    PROC_END

; average colour of framebuf into avg[]
average:
    lea r8, [framebuf]
    xor r9d, r9d                    ; red
    xor r10d, r10d
    xor r11d, r11d
    xor ecx, ecx
.pixel:
    mov eax, [r8 + rcx * 4]
    movzx edx, al
    add r11d, edx
    movzx edx, ah
    add r10d, edx
    shr eax, 16
    movzx edx, al
    add r9d, edx
    inc ecx
    cmp ecx, SCR_W * SCR_H
    jb .pixel
    mov ecx, SCR_W * SCR_H
    mov eax, r9d
    xor edx, edx
    div ecx
    mov [avg], eax
    mov eax, r10d
    xor edx, edx
    div ecx
    mov [avg + 4], eax
    mov eax, r11d
    xor edx, edx
    div ecx
    mov [avg + 8], eax
    ret

; write framebuf to the BMP file rcx
save_shot:
    PROC_BEGIN 32
    mov edx, 0x40000000
    xor r8d, r8d
    xor r9d, r9d
    mov dword [rsp + 32], 2
    mov dword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .done
    mov rbx, rax
    mov rcx, rbx
    lea rdx, [bmp_head]
    mov r8d, 54
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    mov rcx, rbx
    lea rdx, [framebuf]
    mov r8d, SCR_W * SCR_H * 4
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    mov rcx, rbx
    call CloseHandle
.done:
    PROC_END

; ---------------------------------------------------------------- the sky
TEST test_daylight, "render: day, night, sun and moon"
test_daylight:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 1
    call t_world
    AT_TIME 6000
    call sky_tick
    xor edx, edx
    cmp dword [sky_darken], 0
    sete dl
    CHECK "sky_darken is 0 at noon"
    AT_TIME 18000
    call sky_tick
    xor edx, edx
    cmp dword [sky_darken], 11
    sete dl
    CHECK "sky_darken is 11 at midnight"
    xor ebx, ebx                    ; failures
    AT_TIME 12000
    call sky_tick
    or ebx, [sky_darken]
    AT_TIME 500
    call sky_tick
    or ebx, [sky_darken]
    AT_TIME 13800
    call sky_tick
    mov eax, [sky_darken]
    xor eax, 11
    or ebx, eax
    AT_TIME 22200
    call sky_tick
    mov eax, [sky_darken]
    xor eax, 11
    or ebx, eax
    xor edx, edx
    test ebx, ebx
    sete dl
    CHECK "day until 12000, night from 13800 to 22200"
    AT_TIME 23000 + 24000 * 3
    call sky_tick
    mov eax, [sky_darken]
    xor edx, edx
    dec eax
    cmp eax, 10
    setb dl
    CHECK "dawn is in between, on later days too"

    AT_TIME 6000
    mov ecx, 15
    call sky_frame
    movss xmm0, [sky_sun_y]
    IN_RANGE 0.99, 1.01
    CHECK "the sun is overhead at noon"
    AT_TIME 18000
    mov ecx, 15
    call sky_frame
    movss xmm0, [sky_sun_y]
    IN_RANGE -1.01, -0.99
    CHECK "the sun is under the world at midnight (moon overhead)"
    AT_TIME 0
    mov ecx, 15
    call sky_frame
    movss xmm0, [sky_sun_x]
    IN_RANGE 0.5, 1.01
    CHECK "the sun rises in +x"
    AT_TIME 12000
    mov ecx, 15
    call sky_frame
    movss xmm0, [sky_sun_x]
    IN_RANGE -1.01, -0.5
    CHECK "the sun sets in -x"
    AT_TIME 0
    call sky_tick
    PROC_END

TEST test_distance, "render: four render distances"
test_distance:
    PROC_BEGIN 64
    xor ebx, ebx
    mov r12d, 1                     ; all shrink
.option:
    mov ecx, ebx
    call render_set_distance
    cmp [opt_render], ebx
    jne .bad
    test ebx, ebx
    jz .store
    movss xmm0, [render_dist]
    comiss xmm0, LV(0)
    jae .bad
    movss xmm0, [fog_end]
    comiss xmm0, LV(4)
    jae .bad
    movss xmm0, [fog_start]
    comiss xmm0, LV(8)
    jae .bad
    mov eax, [load_radius]
    cmp eax, LV(12)
    jge .bad
    jmp .store
.bad:
    xor r12d, r12d
.store:
    mov eax, [render_dist]
    mov LV(0), eax
    mov eax, [fog_end]
    mov LV(4), eax
    mov eax, [fog_start]
    mov LV(8), eax
    mov eax, [load_radius]
    mov LV(12), eax
    inc ebx
    cmp ebx, 4
    jb .option
    mov edx, r12d
    CHECK "far to tiny: shorter walk, nearer fog, fewer chunks"
    mov ecx, 1
    call render_set_distance
    PROC_END

TEST test_heavens, "render: sun, moon and stars are drawn"
test_heavens:
    PROC_BEGIN
    call flat_world
    EYE 0.5, 120.5, 0.5, 0.0, 1.5707964
    AT_TIME 6000
    call render_frame
    mov eax, [framebuf + (180 * SCR_W + 320) * 4]
    xor edx, edx
    cmp ah, 230
    jb .sun_done
    shr eax, 16
    cmp al, 240
    setae dl
.sun_done:
    CHECK "looking up at noon shows the sun"
    AT_TIME 18000
    call render_frame
    mov eax, [framebuf + (180 * SCR_W + 320) * 4]
    xor edx, edx
    cmp ah, 150
    seta dl
    CHECK "looking up at midnight shows the moon"
    EYE 0.5, 120.5, 0.5, 1.5707964, 0.8
    call render_frame
    lea r8, [framebuf]
    xor ecx, ecx
    xor ebx, ebx
.pixel:
    cmp byte [r8 + rcx * 4 + 1], 70
    jbe .dim
    inc ebx
.dim:
    inc ecx
    cmp ecx, SCR_W * SCR_H / 2
    jb .pixel
    xor edx, edx
    cmp ebx, 40
    jl .stars_done
    cmp ebx, SCR_W * SCR_H / 16
    setl dl
.stars_done:
    CHECK "stars dot the night sky"
    AT_TIME 0
    call sky_tick
    PROC_END

TEST test_night, "render: night is dark"
test_night:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 4
    call t_world
    mov dword [pitch], __float32__(-0.9)
    AT_TIME 6000
    call render_frame
    call average
    mov ebx, [avg + 4]
    AT_TIME 18000
    call render_frame
    call average
    mov eax, [avg + 4]
    lea eax, [rax + rax * 2]
    xor edx, edx
    cmp eax, ebx
    setl dl
    CHECK "the ground at midnight is under a third as bright"
    mov eax, [zbuf + ((SCR_H - 20) * SCR_W + SCR_W / 2) * 4]
    movd xmm0, eax
    IN_RANGE 0.1, 200.0
    CHECK "depth buffer holds distances at night"
    AT_TIME 0
    call sky_tick
    PROC_END

; ---------------------------------------------------------------- liquids
TEST test_slopes, "render: water slopes with its level"
test_slopes:
    PROC_BEGIN 32
    call flat_world
    call clear_sky
    BOX -2, 99, -2, 12, 99, 6, B_STONE
    SET_BLOCK 2, 100, 2, B_WATER
    SET_BLOCK 3, 100, 2, B_WATER_FLOW | (3 << 8)
    SET_BLOCK 4, 100, 2, B_WATER_FLOW | (6 << 8)
    mov ecx, 2
    mov edx, 100
    mov r8d, 2
    call render_liquid_height
    movss LV(0), xmm0
    mov ecx, 3
    mov edx, 100
    mov r8d, 2
    call render_liquid_height
    movss LV(4), xmm0
    mov ecx, 4
    mov edx, 100
    mov r8d, 2
    call render_liquid_height
    movss LV(8), xmm0
    xor edx, edx
    movss xmm0, LV(0)
    comiss xmm0, LV(4)
    jbe .order_done
    movss xmm0, LV(4)
    comiss xmm0, LV(8)
    seta dl
.order_done:
    CHECK "source stands above level 3 above level 6"
    BOX 7, 100, 1, 9, 100, 3, B_WATER
    mov ecx, 8
    mov edx, 100
    mov r8d, 2
    call render_liquid_height
    IN_RANGE 0.87, 0.91
    CHECK "open water stands eight ninths high"
    SET_BLOCK 8, 101, 2, B_WATER
    mov ecx, 8
    mov edx, 100
    mov r8d, 2
    call render_liquid_height
    IN_RANGE 0.99, 1.01
    CHECK "water under water fills its cell"
    mov ecx, 2
    mov edx, 105
    mov r8d, 2
    call render_liquid_height
    IN_RANGE 0.0, 0.0
    CHECK "air has no surface"
    PROC_END

; a stone basin x, z -6..6 filled with block ecx up to y = 102
build_pool:
    PROC_BEGIN
    mov ebx, ecx
    call flat_world
    call clear_sky
    BOX -7, 96, -7, 7, 102, 7, B_STONE
    BOX -6, 97, -6, 6, 102, 6, ebx
    call relight
    PROC_END

TEST test_underwater, "render: under water and in lava"
test_underwater:
    PROC_BEGIN
    mov ecx, B_WATER
    call build_pool
    EYE 0.5, 101.4, 0.5, 0.0, 0.0
    call render_frame
    call average
    xor edx, edx
    cmp dword [eye_underwater], 1
    jne .uw_done
    cmp dword [render_eye_medium], 1
    sete dl
.uw_done:
    CHECK "an eye in water is under water"
    mov eax, [avg]
    add eax, eax
    xor edx, edx
    cmp [avg + 8], eax
    seta dl
    CHECK "the view under water is blue"
    EYE 0.5, 102.97, 0.5, 0.0, -0.6
    call render_frame
    xor edx, edx
    cmp dword [render_eye_medium], 0
    sete dl
    CHECK "an eye above the water surface is in air"
    mov ecx, B_LAVA
    call build_pool
    EYE 0.5, 101.4, 0.5, 0.0, 0.0
    call render_frame
    call average
    xor edx, edx
    cmp dword [render_eye_medium], 2
    sete dl
    CHECK "an eye in lava is in lava"
    mov eax, [avg + 8]
    imul eax, eax, 3
    xor edx, edx
    cmp [avg], eax
    seta dl
    CHECK "the view in lava is orange"
    PROC_END

; ---------------------------------------------------------------- pictures
; a terrace with water and lava running down their levels
build_falls:
    PROC_BEGIN
    call clear_sky
    BOX -14, 99, -4, 14, 99, 14, B_STONE
    ; water: source then levels 1..7 going towards -z
    BOX -9, 100, 11, -7, 100, 12, B_WATER
    xor ebx, ebx
.water:
    mov r12d, 10
    sub r12d, ebx                   ; z
    mov r13d, ebx
    inc r13d
    shl r13d, 8
    or r13d, B_WATER_FLOW
    BOX -9, 100, r12d, -7, 100, r12d, r13d
    inc ebx
    cmp ebx, 7
    jb .water
    ; a waterfall from a high spring
    BOX -2, 100, 12, -2, 104, 12, B_STONE
    SET_BLOCK -2, 105, 11, B_WATER
    BOX -2, 100, 11, -2, 104, 11, B_WATER_FLOW | (8 << 8)
    SET_BLOCK -1, 100, 11, B_WATER_FLOW | (2 << 8)
    SET_BLOCK -3, 100, 11, B_WATER_FLOW | (2 << 8)
    SET_BLOCK -2, 100, 10, B_WATER_FLOW | (2 << 8)
    SET_BLOCK -2, 100, 9, B_WATER_FLOW | (4 << 8)
    ; lava: levels 0, 2, 4, 6
    BOX 7, 100, 11, 9, 100, 12, B_LAVA
    BOX 7, 100, 10, 9, 100, 10, B_LAVA_FLOW | (2 << 8)
    BOX 7, 100, 9, 9, 100, 9, B_LAVA_FLOW | (4 << 8)
    BOX 7, 100, 8, 9, 100, 8, B_LAVA_FLOW | (6 << 8)
    ; a few blocks for scale
    BOX 2, 100, 12, 4, 102, 12, B_BRICK
    ; a row of blocks with fronts, walls behind so they face the viewer
    SET_BLOCK 0, 100, 10, B_TNT
    SET_BLOCK 1, 100, 10, B_WORKBENCH
    SET_BLOCK 2, 100, 10, B_CHEST
    SET_BLOCK 3, 100, 10, B_CHEST
    SET_BLOCK 4, 100, 10, B_FURNACE
    SET_BLOCK 5, 100, 10, B_FURNACE_LIT
    BOX 2, 100, 11, 5, 100, 11, B_PLANKS
    SET_BLOCK 1, 100, 12, B_LEAVES
    SET_BLOCK 1, 101, 12, B_LEAVES
    SET_BLOCK 5, 101, 11, B_GLASS
    call relight
    PROC_END

TEST test_eyecell, "render: a shape in the eye's own cell"
test_eyecell:
    PROC_BEGIN
    call flat_world
    call clear_sky
    call relight
    EYE 0.5, 101.62, 0.3, 0.0, 0.0
    call render_frame
    lea rsi, [framebuf]
    lea rdi, [rt_before]
    mov ecx, SCR_W * SCR_H
    rep movsd
    BOX 0, 101, 0, 0, 101, 0, B_LADDER | (2 << 8)   ; on the wall at +z
    call render_frame
    lea rsi, [framebuf]
    lea rdi, [rt_before]
    xor ecx, ecx
    xor ebx, ebx
.pixel:
    mov eax, [rsi + rcx * 4]
    cmp eax, [rdi + rcx * 4]
    je .same
    inc ebx
.same:
    inc ecx
    cmp ecx, SCR_W * SCR_H
    jb .pixel
    xor edx, edx
    cmp ebx, SCR_W * SCR_H / 10
    setg dl
    CHECK "a ladder in the camera's cell is drawn"
    PROC_END

TEST test_shots, "render: shots (written when BC_SHOTS is set)"
test_shots:
    PROC_BEGIN 16
    lea rcx, [env_shots]
    lea rdx, [env_value]
    mov r8d, 15
    call GetEnvironmentVariableA
    test eax, eax
    jz .done

    mov ecx, TEST_SEED
    mov edx, 9
    call t_world
    mov dword [target_valid], 0
    movss xmm0, [player_y]
    mov eax, __float32__(9.0)
    movd xmm1, eax
    addss xmm0, xmm1
    movss [player_y], xmm0
    mov dword [yaw], __float32__(0.7)
    mov dword [pitch], __float32__(-0.15)
    AT_TIME 3000
    call render_frame
    SHOT "build/r_day.bmp"
    mov dword [pitch], __float32__(0.45)
    mov dword [yaw], __float32__(1.2)
    call render_frame
    SHOT "build/r_daysky.bmp"
    AT_TIME 12700
    mov dword [yaw], __float32__(-1.35)
    mov dword [pitch], __float32__(0.05)
    call render_frame
    SHOT "build/r_dusk.bmp"
    AT_TIME 16000
    mov dword [yaw], __float32__(1.5707964)
    mov dword [pitch], __float32__(0.2)
    call render_frame
    SHOT "build/r_night.bmp"
    mov dword [opt_fancy], 0
    AT_TIME 3000
    mov dword [yaw], __float32__(0.7)
    mov dword [pitch], __float32__(-0.15)
    call render_frame
    SHOT "build/r_fast.bmp"
    mov dword [opt_fancy], 1
    ; from above the clouds
    mov dword [player_y], __float32__(124.0)
    mov dword [pitch], __float32__(-0.35)
    call render_frame
    SHOT "build/r_above.bmp"

    call flat_world
    call build_falls
    AT_TIME 3000
    EYE 0.5, 105.0, -1.5, 0.0, -0.36
    call render_frame
    SHOT "build/r_liquids.bmp"
    EYE 3.0, 102.1, 6.8, 0.0, -0.45
    call render_frame
    SHOT "build/r_fronts.bmp"
    EYE 0.5, 105.0, -1.5, 0.0, -0.36
    AT_TIME 18000
    call render_frame
    SHOT "build/r_liquids_night.bmp"
    AT_TIME 3000

    mov ecx, B_WATER
    call build_pool
    SET_BLOCK -2, 97, 3, B_BRICK
    SET_BLOCK -2, 98, 3, B_BRICK
    SET_BLOCK 2, 97, 4, B_SAND
    call relight
    EYE 0.5, 99.4, -3.5, 0.0, 0.1
    call render_frame
    SHOT "build/r_underwater.bmp"
    EYE 0.5, 99.4, -3.5, 0.3, 0.75
    call render_frame
    SHOT "build/r_underwater_up.bmp"
    EYE 0.5, 106.0, -7.5, 0.0, -0.65
    call render_frame
    SHOT "build/r_pool.bmp"

    mov ecx, B_LAVA
    call build_pool
    EYE 0.5, 101.4, 0.5, 0.0, 0.0
    call render_frame
    SHOT "build/r_inlava.bmp"
    EYE 0.5, 106.0, -7.5, 0.0, -0.65
    AT_TIME 18000
    call render_frame
    SHOT "build/r_lavapool.bmp"
    AT_TIME 0
    call sky_tick
.done:
    mov edx, 1
    CHECK "pictures done"
    PROC_END

; ---------------------------------------------------------------- packets
; A row of every block on a stone floor, pools of water and lava and a pit,
; seen from all round: the eight-ray walk must give every pixel and depth of
; the one-ray walk
TEST rt_packets, "render: eight rays at once draw the picture of one"

section .rdata align=16
; eye x, y, z, yaw, pitch of each view
pk_views:
    dd 0.5, 113.5, -12.5, 0.0, -0.25
    dd 0.5, 113.5, -12.5, 0.8, 0.30
    dd -14.5, 112.5, 3.5, -1.5708, -0.05
    dd 13.5, 118.5, 13.5, 3.9, -0.55
    dd 0.5, 111.5, 4.5, 3.1416, 0.0
    dd 0.5, 140.5, 0.5, 0.3, -1.2
    dd 0.5, 127.9, 0.5, 2.2, 0.15
    dd 0.5, 72.5, 0.5, 0.7, 1.4
    dd 0.5, 96.5, 0.5, 5.0, -0.8
    dd 8.5, 112.5, -3.5, 5.5, -0.35
    dd 0.5, 133.5, -40.5, 0.0, 0.05
    dd 0.5, 110.9, -8.5, 0.0, 0.0
pk_views_end:

section .bss
alignb 16
pk_depth:   resd SCR_W * SCR_H

section .text
; render the world with packets ecx; the same fog as every other time
pk_render:
    PROC_BEGIN
    mov [render_packets], ecx
    mov dword [fog_bright], __float32__(-1.0)
    call render_world
    PROC_END

rt_packets:
    PROC_BEGIN 16
    call flat_world
    call clear_sky
    BOX -16, 110, -16, 16, 110, 16, B_STONE
    BOX -12, 110, 5, -5, 110, 10, B_WATER
    BOX 5, 110, 5, 10, 110, 9, B_LAVA
    BOX -3, 100, 8, 3, 110, 12, B_AIR         ; a pit
    BOX 14, 111, -4, 14, 114, 6, B_LEAVES
    BOX -14, 111, -4, -14, 113, 6, B_GLASS
    mov ebx, 1                       ; every block, thirteen to a row
.block:
    lea eax, [rbx - 1]
    xor edx, edx
    mov ecx, 13
    div ecx
    lea ecx, [rdx * 2 - 12]
    lea r8d, [rax * 2 - 4]
    mov edx, 111
    mov r9d, ebx
    call world_set_raw
    inc ebx
    cmp ebx, NUM_BLOCKS
    jb .block
    call relight
    mov ebx, [render_has_avx2]
    mov edx, 1
    CHECK "render: (eight at once needs AVX2, which this processor has or has not)"
    ; each view at the short and the far distance
    xor r12d, r12d                   ; wrong pixels
    xor r13d, r13d                   ; round
.round:
    mov ecx, r13d                    ; 0 far, 1 normal
    call render_set_distance
    lea r14, [pk_views]
.view:
    mov eax, [r14]
    mov [player_x], eax
    movss xmm0, [r14 + 4]
    subss xmm0, [f_eye]
    movss [player_y], xmm0
    mov eax, [r14 + 8]
    mov [player_z], eax
    mov eax, [r14 + 12]
    mov [yaw], eax
    mov eax, [r14 + 16]
    mov [pitch], eax
    mov ecx, 1
    call pk_render
    lea rsi, [framebuf]
    lea rdi, [rt_before]
    mov ecx, SCR_W * SCR_H
    rep movsd
    lea rsi, [zbuf]
    lea rdi, [pk_depth]
    mov ecx, SCR_W * SCR_H
    rep movsd
    xor ecx, ecx
    call pk_render
    lea rsi, [framebuf]
    lea rdi, [rt_before]
    lea r8, [zbuf]
    lea r9, [pk_depth]
    xor ecx, ecx
.pixel:
    mov eax, [rsi + rcx * 4]
    cmp eax, [rdi + rcx * 4]
    jne .wrong
    mov eax, [r8 + rcx * 4]
    cmp eax, [r9 + rcx * 4]
    je .same
.wrong:
    inc r12d
.same:
    inc ecx
    cmp ecx, SCR_W * SCR_H
    jb .pixel
    add r14, 20
    lea rax, [pk_views_end]
    cmp r14, rax
    jb .view
    inc r13d
    cmp r13d, 2
    jb .round
    mov dword [render_packets], 1
    mov ecx, 1
    call render_set_distance
    xor edx, edx
    test r12d, r12d
    sete dl
    CHECK "render: every pixel and depth the same in all views"
    test r12d, r12d
    jz .done
    mov ecx, r12d
    call t_print_num
.done:
    PROC_END
