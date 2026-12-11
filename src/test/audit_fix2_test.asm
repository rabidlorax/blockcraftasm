; Blockcraft ASM - what the playthrough audit left open, kept as checks: flames
; that let the thing be seen, a spider that gets down from a canopy, and a
; painting, a ladder and a fire used the way a player does it (mouse buttons,
; keys, frames and ticks). With the environment variable BC_FIX2_SHOT set the
; tests also write review pictures to build\fix2_*.bmp.
; The arena: stone floor with its top at y = 91, open air above, the player at
; (0.5, 91, 0.5) looking +z.
%include "testlib.inc"
%include "entity/entdata.inc"
%include "mobs/mobs.inc"
%include "player/health.inc"

extern GetEnvironmentVariableA, CreateFileA, WriteFile, CloseHandle

TEST f2_t_flames, "audit fix2: a burning mob shows through its flames"
TEST f2_t_canopy, "audit fix2: a spider gets down from the leaves above the player"
TEST f2_t_painting, "audit fix2: a painting hung, looked at and knocked down"
TEST f2_t_ladder, "audit fix2: ladders put up and climbed, up and down"
TEST f2_t_fire, "audit fix2: a fire lit, walked into and put out"

%define F2_R         12

section .rdata align=4
f2_env:       db "BC_FIX2_SHOT", 0
f2_p_before:  db "build\fix2_unlit.bmp", 0
f2_p_burn:    db "build\fix2_burning.bmp", 0
f2_p_close:   db "build\fix2_close.bmp", 0
f2_p_under:   db "build\fix2_under.bmp", 0
f2_p_third:   db "build\fix2_third.bmp", 0
f2_p_paint:   db "build\fix2_painting.bmp", 0
f2_p_paint2:  db "build\fix2_painting_side.bmp", 0
f2_p_ladder:  db "build\fix2_ladder.bmp", 0
f2_p_ladder2: db "build\fix2_on_ladder.bmp", 0
f2_p_fire:    db "build\fix2_fire.bmp", 0
f2_p_infire:  db "build\fix2_in_fire.bmp", 0
f2_p_wall:    db "build\fix2_fire_wall.bmp", 0
f2_eye:       dd 1.62
align 4
f2_bmp_head:  db "BM"
              dd 54 + SCR_W * SCR_H * 4
              dw 0, 0
              dd 54
              dd 40, SCR_W, -SCR_H
              dw 1, 32
              dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0

section .bss
alignb 16
f2_plain:     resd SCR_W * SCR_H         ; the mob as it is
f2_hurt:      resd SCR_W * SCR_H         ; ... flashing red
f2_burn:      resd SCR_W * SCR_H         ; ... burning
f2_envval:    resb 16
f2_ent:       resq 1
f2_pos:       resd 3

section .text

; ---------------------------------------------------------------- helpers
f2_arena:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 2
    call t_world
    xor ecx, ecx
    mov edx, 91
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov r13d, -F2_R
.z:
    mov r12d, -F2_R
.x:
    mov r14d, 87
.y:
    mov r9d, B_STONE
    cmp r14d, 90
    jle .set
    xor r9d, r9d
.set:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call world_set_raw
    inc r14d
    cmp r14d, WORLD_H
    jb .y
    inc r12d
    cmp r12d, F2_R
    jle .x
    inc r13d
    cmp r13d, F2_R
    jle .z
    mov ecx, -F2_R
    mov edx, -F2_R
    mov r8d, F2_R + 1
    mov r9d, F2_R + 1
    call light_relight_area
    call entity_clear_all
    call particles_clear
    call inv_clear
    mov dword [opt_difficulty], 0
    STAND 0.5, 91.001, 0.5, 0.0, -0.2
    RUN 20
    PROC_END

; eax = a new mob of type ecx at (xmm1, xmm2, xmm3), facing the player
f2_put:
    PROC_BEGIN
    movss [f2_pos], xmm1
    movss [f2_pos + 4], xmm2
    movss [f2_pos + 8], xmm3
    call entity_spawn
    mov rbx, rax
    mov rcx, rax
    movss xmm1, [f2_pos]
    movss xmm2, [f2_pos + 4]
    movss xmm3, [f2_pos + 8]
    call entity_set_pos
    mov dword [rbx + E_YAW], __float32__(3.14159265)
    mov dword [rbx + E_BODYYAW], __float32__(3.14159265)
    mov dword [rbx + E_AGE], 5
    mov [f2_ent], rbx
    PROC_END

%macro MOB 4                             ; type, x, y, z -> rbx
    mov ecx, %1
    mov eax, __float32__(%2)
    movd xmm1, eax
    mov eax, __float32__(%3)
    movd xmm2, eax
    mov eax, __float32__(%4)
    movd xmm3, eax
    call f2_put
    mov rbx, [f2_ent]
%endmacro

; draw a frame and keep it at rcx
f2_frame:
    PROC_BEGIN
    mov rbx, rcx
    call render_frame
    mov rcx, rbx
    lea rdx, [framebuf]
    mov r8d, SCR_W * SCR_H * 4
    call mem_copy
    PROC_END

; draw a frame and write it to the BMP file rcx, if pictures are asked for
f2_shot:
    PROC_BEGIN 16
    mov rsi, rcx
    lea rcx, [f2_env]
    lea rdx, [f2_envval]
    mov r8d, 15
    call GetEnvironmentVariableA
    test eax, eax
    jz .done
    call render_frame
    mov rcx, rsi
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
    lea rdx, [f2_bmp_head]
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

; ---------------------------------------------------------------- flames
; how much of the mob rbx shows while it burns: flash it red with and without
; fire; the pixels that answer to the flash are pixels the mob is seen in.
; eax = 1 if at least nine in ten of them are still there with the fire on
f2_seen:
    PROC_BEGIN
    mov rbx, rcx
    lea rcx, [f2_plain]
    call f2_frame
    mov dword [rbx + E_HURT], 8
    lea rcx, [f2_hurt]
    call f2_frame
    mov dword [rbx + E_FIRE], 100
    call render_frame
    lea rcx, [f2_burn]
    lea rdx, [framebuf]
    mov r8d, SCR_W * SCR_H * 4
    call mem_copy
    mov dword [rbx + E_HURT], 0
    call render_frame
    xor r12d, r12d                   ; the mob's pixels
    xor r13d, r13d                   ; those still there behind the fire
    xor ecx, ecx
    lea r8, [f2_plain]
    lea r9, [f2_hurt]
    lea r10, [f2_burn]
    lea r11, [framebuf]
.pixel:
    mov eax, [r8 + rcx * 4]
    cmp eax, [r9 + rcx * 4]
    je .next
    inc r12d
    mov eax, [r10 + rcx * 4]
    cmp eax, [r11 + rcx * 4]
    je .next
    inc r13d
.next:
    inc ecx
    cmp ecx, SCR_W * SCR_H
    jb .pixel
    xor eax, eax
    cmp r12d, 1000
    jl .done
    imul r13d, r13d, 10
    imul r12d, r12d, 9
    cmp r13d, r12d
    setge al
.done:
    PROC_END

%macro SEEN 1
    call f2_arena
    MOB %1, 0.5, 91.0, 3.0
    mov rcx, rbx
    call f2_seen
    mov edx, eax
%endmacro

f2_t_flames:
    PROC_BEGIN
    SEEN ET_ZOMBIE
    CHECK "a burning zombie is still seen"
    SEEN ET_PIG
    CHECK "a burning pig is still seen"
    SEEN ET_SPIDER
    CHECK "a burning spider is still seen"

    ; pictures
    call f2_arena
    MOB ET_SPIDER, -2.4, 91.0, 5.0
    MOB ET_ZOMBIE, 0.0, 91.0, 4.0
    MOB ET_SKELETON, 1.6, 91.0, 4.5
    MOB ET_PIG, 3.4, 91.0, 5.0
    mov dword [rbx + E_YAW], __float32__(4.4)
    mov dword [rbx + E_BODYYAW], __float32__(4.4)
    lea rcx, [f2_p_before]
    call f2_shot
    lea rbx, [entities]
    xor esi, esi
.light:
    mov dword [rbx + E_FIRE], 100
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .light
    lea rcx, [f2_p_burn]
    call f2_shot
    ; close up
    call f2_arena
    MOB ET_ZOMBIE, 0.5, 91.0, 2.2
    mov dword [rbx + E_FIRE], 100
    lea rcx, [f2_p_close]
    call f2_shot
    ; lying under it, as the dead lie
    STAND 0.5, 89.8, 1.2, 0.0, 0.9
    lea rcx, [f2_p_under]
    call f2_shot
    ; the player burning, seen from behind
    call f2_arena
    mov dword [view_mode], 1
    mov dword [p_fire], 100
    lea rcx, [f2_p_third]
    call f2_shot
    mov dword [view_mode], 0
    mov dword [p_fire], 0
    PROC_END

; ---------------------------------------------------------------- the spider
; a tree: a trunk at (6, z 0), leaves 5 x 5 five blocks over the floor
f2_tree:
    PROC_BEGIN
    call f2_arena
    mov r12d, 4
.x:
    mov r13d, -2
.z:
    SET_BLOCK r12d, 96, r13d, B_LEAVES
    inc r13d
    cmp r13d, 2
    jle .z
    inc r12d
    cmp r12d, 8
    jle .x
    mov r12d, 91
.trunk:
    SET_BLOCK 6, r12d, 0, B_LOG
    inc r12d
    cmp r12d, 95
    jle .trunk
    PROC_END

; eax = ticks the spider rbx on the tree takes to stand on the floor again
; (400: never), the player held where they are and kept alive
f2_comes_down:
    PROC_BEGIN
    mov r12d, 400
    xor r13d, r13d
.tick:
    mov dword [p_health], 20
    call game_tick
    inc r13d
    movss xmm0, [rbx + E_Y]
    mov eax, __float32__(92.0)
    movd xmm1, eax
    comiss xmm0, xmm1
    jae .next
    test dword [rbx + E_FLAGS], EF_GROUND
    jnz .down
.next:
    cmp r13d, r12d
    jb .tick
.down:
    mov eax, r13d
    PROC_END

%macro ANGRY_SPIDER 3
    mov ecx, ET_SPIDER
    mov eax, __float32__(%1)
    movd xmm1, eax
    mov eax, __float32__(%2)
    movd xmm2, eax
    mov eax, __float32__(%3)
    movd xmm3, eax
    call mobs_spawn
    mov rbx, rax
    mov dword [rbx + E_TARGET], -1
    or dword [rbx + MD_FLAGS], MDF_ANGRY
%endmacro

f2_t_canopy:
    PROC_BEGIN
    ; under the leaves, a spider right overhead
    call f2_tree
    mov dword [opt_difficulty], 2
    STAND 4.5, 91.001, 0.5, 1.5707964, 0.0
    ANGRY_SPIDER 4.5, 97.0, 0.5
    call f2_comes_down
    xor edx, edx
    cmp eax, 200
    setb dl
    CHECK "a spider on the leaves over the player gets down"
    ; and with the player out in the open, farther off than it will jump
    call f2_tree
    mov dword [opt_difficulty], 2
    STAND -6.5, 91.001, 0.5, 1.5707964, 0.0
    ANGRY_SPIDER 6.5, 97.0, 0.5
    call f2_comes_down
    xor edx, edx
    cmp eax, 200
    setb dl
    CHECK "a spider on a high tree comes down to a player on the ground"
    PROC_END

; ---------------------------------------------------------------- the hands
; hold item ecx x edx in the first hotbar slot
f2_hold:
    PROC_BEGIN
    mov dword [slot], 0
    mov r8d, edx
    mov edx, ecx
    lea rcx, [inv_main]
    xor r9d, r9d
    call inv_set
    PROC_END

; look from the eye at the point (xmm0, xmm1, xmm2)
f2_aim:
    PROC_BEGIN 32
    subss xmm0, [player_x]
    subss xmm1, [player_y]
    subss xmm1, [f2_eye]
    subss xmm2, [player_z]
    movss LV(0), xmm0
    movss LV(4), xmm1
    movss LV(8), xmm2
    mulss xmm0, xmm0
    mulss xmm2, xmm2
    addss xmm0, xmm2
    sqrtss xmm0, xmm0
    movss LV(12), xmm0
    fld dword LV(0)
    fld dword LV(8)
    fpatan
    fstp dword [yaw]
    fld dword LV(4)
    fld dword LV(12)
    fpatan
    fstp dword [pitch]
    PROC_END

%macro AIM 3
    mov eax, __float32__(%1)
    movd xmm0, eax
    mov eax, __float32__(%2)
    movd xmm1, eax
    mov eax, __float32__(%3)
    movd xmm2, eax
    call f2_aim
%endmacro

%macro HOLD 1-2 1
    mov ecx, %1
    mov edx, %2
    call f2_hold
%endmacro

%macro CLICK_R 0
    SEND WM_RBUTTONDOWN, 0
    RUN 1
    SEND WM_RBUTTONUP, 0
    RUN 20
%endmacro

%macro CLICK_L 0
    SEND WM_LBUTTONDOWN, 0
    RUN 1
    SEND WM_LBUTTONUP, 0
    RUN 20
%endmacro

; edx = 1 if %1 %2 %3 (memory against a float, with the jump that is true)
%macro FCMP 3
    mov eax, __float32__(%2)
    movd xmm1, eax
    movss xmm0, [%1]
    xor edx, edx
    comiss xmm0, xmm1
    set%3 dl
%endmacro

; eax = how many entities of type ecx are about
f2_count:
    lea rdx, [entities]
    xor eax, eax
    mov r8d, ENT_MAX
.next:
    test dword [rdx + E_FLAGS], EF_ACTIVE
    jz .skip
    test dword [rdx + E_FLAGS], EF_DEAD
    jnz .skip
    cmp [rdx + E_TYPE], ecx
    jne .skip
    inc eax
.skip:
    add rdx, ENT_SIZE
    dec r8d
    jnz .next
    ret

; the blocks (x0..x1, y0..y1, z0..z1) at rcx (six dd) all set to edx
f2_fill:
    PROC_BEGIN
    mov rsi, rcx
    mov edi, edx
    mov r12d, [rsi]
.x:
    mov r13d, [rsi + 8]
.y:
    mov r14d, [rsi + 16]
.z:
    SET_BLOCK r12d, r13d, r14d, edi
    inc r14d
    cmp r14d, [rsi + 20]
    jle .z
    inc r13d
    cmp r13d, [rsi + 12]
    jle .y
    inc r12d
    cmp r12d, [rsi + 4]
    jle .x
    PROC_END

%macro FILL 7                            ; x0, x1, y0, y1, z0, z1, block
    [section .rdata]
    align 4
    %%box: dd %1, %2, %3, %4, %5, %6
    __?SECT?__
    lea rcx, [%%box]
    mov edx, %7
    call f2_fill
%endmacro

; ---------------------------------------------------------------- painting
f2_t_painting:
    PROC_BEGIN
    call f2_arena
    FILL -5, 5, 91, 96, 4, 4, B_STONE
    HOLD I_PAINTING, 3
    ; the floor takes none
    AIM 0.5, 90.99, 2.5
    CLICK_R
    mov ecx, ET_PAINTING
    call f2_count
    xor edx, edx
    test eax, eax
    jnz .floor
    cmp byte [inv_main + ST_COUNT], 3
    sete dl
.floor:
    CHECK "no picture is hung on the floor"
    AIM 0.5, 93.0, 4.0
    CLICK_R
    mov ecx, ET_PAINTING
    call f2_count
    xor edx, edx
    cmp eax, 1
    jne .hung
    cmp byte [inv_main + ST_COUNT], 2
    sete dl
.hung:
    CHECK "a right click on a wall hangs one"
    lea rcx, [f2_p_paint]
    call f2_shot
    ; it is what the click and the eye find
    RUN 2
    xor edx, edx
    cmp qword [target_entity], 0
    setne dl
    CHECK "the eye finds the picture"
    HOLD 0, 0
    CLICK_L
    mov ecx, ET_PAINTING
    call f2_count
    mov ebx, eax
    mov ecx, ET_ITEM
    call f2_count
    xor edx, edx
    test ebx, ebx
    jnz .down
    cmp eax, 1
    sete dl
.down:
    CHECK "a punch takes it down and leaves the item"
    ; walk up and pick it up
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    SEND WM_KEYDOWN, 'W'
    RUN 60
    SEND WM_KEYUP, 'W'
    RUN 90
    mov ecx, I_PAINTING
    call inv_count
    xor edx, edx
    cmp eax, 1                       ; the hand was emptied by HOLD 0
    sete dl
    CHECK "walking over it picks it up"

    ; each of the four walls shows its picture from in front
    call f2_arena
    FILL -4, 4, 91, 95, 4, 4, B_STONE
    FILL -4, 4, 91, 95, -4, -4, B_STONE
    FILL -4, -4, 91, 95, -3, 3, B_STONE
    FILL 4, 4, 91, 95, -3, 3, B_STONE
    xor esi, esi                     ; walls with a picture seen
    xor edi, edi                     ; wall
.wall:
    call entity_clear_all
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    lea rax, [f2_walls]
    imul ecx, edi, 12
    movss xmm0, [rax + rcx]
    movss xmm1, [rax + rcx + 4]
    movss xmm2, [rax + rcx + 8]
    call f2_aim
    HOLD I_PAINTING, 3
    RUN 2
    CLICK_R
    mov ecx, ET_PAINTING
    call f2_count
    cmp eax, 1
    jne .next_wall
    call render_frame
    cmp dword [ent_pixels], 2000
    jl .next_wall
    inc esi
    cmp edi, 3
    jne .next_wall
    lea rcx, [f2_p_paint2]
    call f2_shot
.next_wall:
    inc edi
    cmp edi, 4
    jb .wall
    xor edx, edx
    cmp esi, 4
    sete dl
    CHECK "a picture on each of the four walls shows"
    ; and falls with its wall
    call entity_clear_all
    STAND 0.5, 91.001, 0.5, 0.0, 0.0
    AIM 0.5, 93.0, 4.0
    HOLD I_PAINTING, 3
    CLICK_R
    FILL -4, 4, 91, 95, 4, 4, B_AIR
    RUN 600
    mov ecx, ET_PAINTING
    call f2_count
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "a picture falls when its wall is gone"
    PROC_END

; ---------------------------------------------------------------- ladder
; a block of stone x -2..2, y 91..95, z 3..7, its face towards the player
f2_t_ladder:
    PROC_BEGIN
    call f2_arena
    FILL -2, 2, 91, 95, 3, 7, B_STONE
    HOLD B_LADDER, 8
    mov ebx, 91
.rung:
    cvtsi2ss xmm1, ebx
    mov eax, __float32__(0.5)
    movd xmm0, eax
    addss xmm1, xmm0
    mov eax, __float32__(3.0)
    movd xmm2, eax
    call f2_aim
    CLICK_R
    inc ebx
    cmp ebx, 95
    jle .rung
    xor esi, esi
    mov ebx, 91
.there:
    BLOCK_IS 0, ebx, 2, B_LADDER
    add esi, edx
    inc ebx
    cmp ebx, 95
    jle .there
    xor edx, edx
    cmp esi, 5
    sete dl
    CHECK "ladders go up the wall one click at a time"
    mov dword [yaw], 0
    mov dword [pitch], __float32__(0.3)
    lea rcx, [f2_p_ladder]
    call f2_shot
    ; walking into it climbs it, up and over the top
    HOLD 0, 0
    SEND WM_KEYDOWN, 'W'
    RUN 60
    FCMP player_y, 92.0, a
    CHECK "walking into the ladder climbs it"
    mov dword [pitch], __float32__(-0.9)
    lea rcx, [f2_p_ladder2]
    call f2_shot
    RUN 130
    SEND WM_KEYUP, 'W'
    RUN 30
    FCMP player_y, 95.99, a
    CHECK "and goes over the top onto the wall"
    xor edx, edx
    cmp dword [on_ground], 1
    sete dl
    CHECK "standing there"
    ; let go at the top of the ladder: down it slowly, unhurt
    STAND 0.5, 95.5, 2.5, 0.0, 0.0
    mov dword [opt_difficulty], 2    ; peaceful would heal a bad fall away
    mov dword [p_health], 20
    xor r12d, r12d                   ; fastest fall seen, in blocks/s
    mov ebx, 200
.down:
    RUN 1
    xorps xmm0, xmm0
    subss xmm0, [vel_y]
    cvtss2si eax, xmm0
    cmp eax, r12d
    cmovg r12d, eax
    dec ebx
    jnz .down
    xor edx, edx
    cmp r12d, 3
    setle dl
    CHECK "coming down a ladder is slow"
    FCMP player_y, 91.1, b
    CHECK "and ends on the floor"
    xor edx, edx
    cmp dword [p_health], 20
    sete dl
    CHECK "unhurt"
    ; the jump key climbs too
    STAND 0.5, 91.001, 2.5, 0.0, 0.0
    RUN 10
    SEND WM_KEYDOWN, VK_SPACE
    RUN 90
    FCMP player_y, 93.0, a
    SEND WM_KEYUP, VK_SPACE
    CHECK "holding jump climbs"

    ; the other three ways a ladder can face
    xor esi, esi                     ; ways climbed
    xor edi, edi
.way:
    call f2_arena
    lea rax, [f2_ways]
    imul ecx, edi, 44
    lea rbx, [rax + rcx]
    mov rcx, rbx
    mov edx, B_STONE
    call f2_fill
    HOLD B_LADDER, 8
    movss xmm0, [rbx + 24]
    movss xmm1, [rbx + 28]
    movss xmm2, [rbx + 32]
    call f2_aim
    CLICK_R
    ; one above the other
    movss xmm0, [rbx + 24]
    movss xmm1, [rbx + 28]
    addss xmm1, [f2_one]
    movss xmm2, [rbx + 32]
    call f2_aim
    CLICK_R
    movss xmm0, [rbx + 24]
    movss xmm1, [rbx + 28]
    addss xmm1, [f2_one]
    addss xmm1, [f2_one]
    movss xmm2, [rbx + 32]
    call f2_aim
    CLICK_R
    mov eax, [rbx + 36]
    mov [yaw], eax
    mov dword [pitch], 0
    SEND WM_KEYDOWN, 'W'
    RUN 100
    SEND WM_KEYUP, 'W'
    movss xmm0, [player_y]
    comiss xmm0, [rbx + 40]
    jbe .next_way
    inc esi
.next_way:
    inc edi
    cmp edi, 3
    jb .way
    xor edx, edx
    cmp esi, 3
    sete dl
    CHECK "ladders facing the other three ways climb as well"
    PROC_END

; ---------------------------------------------------------------- fire
f2_t_fire:
    PROC_BEGIN
    call f2_arena
    HOLD I_FLINT_STEEL
    AIM 0.5, 90.99, 3.5
    CLICK_R
    BLOCK_IS 0, 91, 3, B_FIRE
    CHECK "flint and steel lights the floor ahead"
    lea rcx, [f2_p_fire]
    call f2_shot
    ; walk into it
    mov dword [p_health], 20
    HOLD 0, 0
    mov dword [yaw], 0
    mov dword [pitch], 0
    SEND WM_KEYDOWN, 'W'
    RUN 45
    SEND WM_KEYUP, 'W'
    RUN 30
    xor edx, edx
    cmp dword [p_health], 20
    setl dl
    CHECK "standing in it hurts"
    xor edx, edx
    cmp dword [p_fire], 0
    setg dl
    CHECK "and sets the player alight"
    lea rcx, [f2_p_infire]
    call f2_shot
    SET_BLOCK 0, 91, 3, B_WATER
    RUN 20
    xor edx, edx
    cmp dword [p_fire], 0
    sete dl
    CHECK "water puts the player out"
    ; a plank wall set alight from the front
    call f2_arena
    FILL -2, 2, 91, 94, 4, 4, B_PLANKS
    mov dword [random_ticks_per_chunk], 0
    HOLD I_FLINT_STEEL
    AIM 0.5, 91.5, 4.0
    CLICK_R
    BLOCK_IS 0, 91, 3, B_FIRE
    CHECK "and sets fire against a wooden wall"
    RUN 400
    lea rcx, [f2_p_wall]
    call f2_shot
    ; the flint wears out after its 65 lights
    call f2_arena
    HOLD I_FLINT_STEEL
    mov ebx, 80
.strike:
    AIM 0.5, 90.99, 3.5
    CLICK_R
    SET_BLOCK 0, 91, 3, B_AIR
    cmp byte [inv_main + ST_COUNT], 0
    je .broke
    dec ebx
    jnz .strike
.broke:
    mov eax, 81
    sub eax, ebx
    xor edx, edx
    cmp eax, 65
    sete dl
    CHECK "the flint and steel lasts 65 lights"
    PROC_END

section .rdata align=4
f2_one:       dd 1.0
; where to click on the four walls of a room round the player: +z -z -x +x
f2_walls:     dd 0.5, 93.0, 4.0,  0.5, 93.0, -3.0,  -3.0, 93.0, 0.5,  4.0, 93.0, 0.5
; the other ladders: a wall (x0, x1, y0, y1, z0, z1), the point clicked, the
; yaw that walks into it, the height the climb must pass
f2_ways:      dd -2, 2, 91, 95, -5, -2
              dd 0.5, 91.5, -1.0,  3.14159265, 93.5
              dd 2, 5, 91, 95, -2, 2
              dd 2.0, 91.5, 0.5,  1.5707964, 93.5
              dd -5, -2, 91, 95, -2, 2
              dd -1.0, 91.5, 0.5,  -1.5707964, 93.5
section .text
