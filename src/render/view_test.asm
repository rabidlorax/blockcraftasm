; Blockcraft ASM - tests of the camera, the first-person view and what hands
; hold. Owner: P20.
; With the environment variable BC_VIEW_SHEET set they also write review
; pictures to build\view_*.bmp.
%include "testlib.inc"
%include "art/models.inc"
%include "render/held.inc"
%include "entity/entdata.inc"
%include "mobs/mobs.inc"

extern GetEnvironmentVariableA, CreateFileA, WriteFile, CloseHandle

%define FLOOR_Y      117                 ; the test platform, above the clouds
%define VO_WATER     1
%define VO_FIRE      2
%define VO_BURIED    4

section .rdata align=16
vt_abs:     dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
align 4
vt_eye:     dd 1.62
vt_tiny:    dd 0.001
vt_min_bob: dd 0.02
vt_amt_hi:  dd 0.05
vt_amt_lo:  dd 0.005
vt_four_lo: dd 3.9
vt_four_hi: dd 4.01
vt_near_hi: dd 1.6
vt_wall_z:  dd 3.0
vt_hurt_lo: dd 0.15
vt_dead_lo: dd 0.6
vt_dead_eye: dd 0.6
vt_one:     dd 1.0
env_sheet:  db "BC_VIEW_SHEET", 0
bmp_head:   db "BM"
            dd 54 + SCR_W * SCR_H * 4
            dw 0, 0
            dd 54
            dd 40, SCR_W, -SCR_H
            dw 1, 32
            dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0


; ---------------------------------------------------------------- 1.12
; where the Blockcraft web game's hand transforms (player/hand/animation.js
; and its item display table, run once outside the project at 640 x 360) put
; four corners of what is held: screen x, y per corner. VT_OFF = a corner at
; the eye, not compared
%define VT_OFF 1.0e9
align 4
; corners: of a flat item's front face, of a block, of the arm (the model's
; arm space: x -3..1, y -2..10, z -2..2 pixels)
vt_flat:     dd 0.0, 0.0, 0.53125,  1.0, 0.0, 0.53125,  1.0, 1.0, 0.53125,  0.0, 1.0, 0.53125
vt_cube:     dd 0.0, 0.0, 1.0,  1.0, 0.0, 1.0,  1.0, 1.0, 1.0,  0.0, 1.0, 0.0
vt_arm:      dd -0.1875, 0.625, -0.125,  0.0625, 0.625, -0.125
             dd 0.0625, -0.125, -0.125,  -0.1875, -0.125, 0.125
ex_arm:      dd 492.48, 252.68,  450.71, 279.65,  456.09, 540.07,  688.66, 660.69
ex_arm_sw:   dd 335.17, 289.27,  299.61, 328.94,  439.86, 552.52,  490.08, 457.79
ex_arm_eq:   dd 492.48, 328.07,  450.71, 344.70,  456.09, 664.78,  688.66, 836.82
ex_flat:     dd 511.99, 423.30,  1112.50, 809.94,  642.54, 109.61,  461.75, 215.81
ex_flat_sw:  dd 447.71, 435.10,  342.42, 227.99,  283.57, 228.57,  341.71, 342.06
ex_flat_sw7: dd 475.80, 480.38,  438.64, 362.01,  374.24, 190.20,  408.48, 292.40
ex_flat_eq:  dd 511.99, 518.06,  1112.50, 1200.34,  642.54, 268.65,  461.75, 285.84
ex_block:    dd 648.80, 602.89,  620.43, 436.57,  620.43, 293.75,  418.46, 293.75
ex_block_sw: dd 407.02, 354.21,  473.84, 346.70,  384.58, 281.37,  276.32, 371.01
ex_chest:    dd 418.46, 436.57,  648.80, 602.89,  648.80, 367.67,  463.05, 261.53
ex_bow:      dd 477.35, 472.27,  VT_OFF, VT_OFF,  538.10, -7.66,  428.72, 214.12
ex_bow_5:    dd 464.54, 462.04,  1233.20, 604.88,  501.87, 13.65,  429.93, 213.28
ex_eat:      dd 245.04, 361.31,  448.21, 349.14,  428.15, 141.98,  126.35, 209.50
ex_bob:      dd 494.63, 423.46,  1041.06, 810.95,  616.54, 110.83,  449.86, 216.10
ex_bob_1:    dd 510.44, 450.49,  1096.24, 922.30,  643.31, 160.38,  461.59, 236.89
ex_sway:     dd 503.28, 415.19,  1049.96, 760.95,  632.11, 108.21,  455.76, 212.73
ex_roll:     dd 447.29, 462.63,  936.43, 983.06,  649.85, 189.84,  448.74, 249.15
; third person: the same corners in the arm's model space (blocks, y down)
; after LayerHeldItem and the third person display transforms
tp_tool:     dd -0.0359, 0.4894, 0.2169,  -0.0359, 0.0018, -0.4794
             dd -0.0359, 0.6981, -0.9669,  -0.0359, 1.1857, -0.2706
tp_item:     dd 0.2125, 0.5453, -0.0375,  -0.3375, 0.5453, -0.0375
             dd -0.3375, 0.5453, -0.5875,  0.2125, 0.5453, -0.5875
tp_block:    dd -0.0625, 0.7375, 0.0234,  -0.3277, 0.8061, -0.2327
             dd -0.3277, 0.4439, -0.3298,  0.2027, 0.4439, -0.3298
tp_bow:      dd -0.0824, 0.5234, 0.6293,  0.0373, -0.1642, 0.0611
             dd 0.1378, 0.4158, -0.6197,  0.0181, 1.1034, -0.0515
vt_px:       dd 1.0
vt_off_min:  dd 5.0e8
vt_mm:       dd 0.003
vt_1_12:     dd 0.083333333
vt_four_3:   dd 1.3333333
vt_three_4:  dd 0.75
vt_half:     dd 0.5
vt_five_6:   dd 0.83333333
vt_turn10:   dd 0.17453293
vt_turn6:    dd 0.10471976
vt_front:    dd 2.5                      ; camera orbit for the pictures
vt_side:     dd 1.5707963
vt_pi:       dd 3.14159265

section .bss
alignb 16
vt_saved:   resd SCR_W * SCR_H
env_value:  resb 16
vt_max_x:   resd 1
vt_max_y:   resd 1
vt_first:   resd 1

section .text

; ---------------------------------------------------------------- the stage
; air above a stone platform high in the sky, the player near one end looking
; along +z, empty handed
vt_stage:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 2
    call t_world
    mov ecx, 8
    mov edx, 118
    mov r8d, 4
    call game_teleport
    call chunks_load_sync
    mov r12d, -2                     ; x
.x:
    mov r13d, -2                     ; z
.z:
    mov r14d, FLOOR_Y
.y:
    xor r9d, r9d
    cmp r14d, FLOOR_Y
    jne .set
    mov r9d, B_STONE
.set:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call set_block
    inc r14d
    cmp r14d, WORLD_H
    jb .y
    inc r13d
    cmp r13d, 24
    jle .z
    inc r12d
    cmp r12d, 18
    jle .x
    call entity_clear_all
    call particles_clear
    call inv_clear
    mov dword [slot], 0
    mov dword [sky_darken], 0
    mov dword [view_mode], 0
    mov dword [opt_bobbing], 1
    mov dword [opt_anaglyph], 0
    mov dword [tick_accum], 0
    mov dword [p_hurt], 0
    mov dword [p_fire], 0
    mov dword [p_swing], 0
    STAND 8.5, 118.0, 4.5, 0.0, -0.15
    PROC_END

; a wall at z = ecx, x 0..16, y 118..122: block edx on even x, r8d on odd x;
; ebx = lowest y that gets block r9d instead (WORLD_H: none)
vt_wall:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    xor esi, esi                     ; x
.x:
    mov edi, 118
.y:
    mov r9d, r13d
    test esi, 1
    cmovnz r9d, r14d
    cmp edi, ebx
    cmovge r9d, r15d
    mov ecx, esi
    mov edx, edi
    mov r8d, r12d
    call set_block
    inc edi
    cmp edi, 123
    jb .y
    inc esi
    cmp esi, 16
    jbe .x
    PROC_END

; slot ecx holds r8d of item edx
vt_give:
    lea rax, [inv_main]
    imul ecx, ecx, STACK_SIZE
    add rax, rcx
    mov qword [rax], 0
    mov [rax + ST_ID], dx
    mov [rax + ST_COUNT], r8b
    ret

%macro GIVE 2                            ; slot, item
    mov ecx, %1
    mov edx, %2
    mov r8d, 1
    call vt_give
%endmacro

; remember the picture
vt_keep:
    push rsi
    push rdi
    lea rsi, [framebuf]
    lea rdi, [vt_saved]
    mov ecx, SCR_W * SCR_H
    rep movsd
    pop rdi
    pop rsi
    ret

; eax = pixels of rows ecx .. edx-1 that differ from the remembered picture
vt_diff:
    imul r8d, ecx, SCR_W
    imul r9d, edx, SCR_W
    lea r10, [framebuf]
    lea r11, [vt_saved]
    xor eax, eax
.pixel:
    mov ecx, [r10 + r8 * 4]
    cmp ecx, [r11 + r8 * 4]
    je .same
    inc eax
.same:
    inc r8d
    cmp r8d, r9d
    jb .pixel
    ret

%macro DIFF 2
    mov ecx, %1
    mov edx, %2
    call vt_diff
%endmacro

; eax = first row of column ecx that shows the red cloth, -1 if none
vt_red_row:
    lea r8, [framebuf]
    xor eax, eax
.row:
    mov edx, eax
    imul edx, edx, SCR_W
    add edx, ecx
    mov edx, [r8 + rdx * 4]
    mov r9d, edx
    shr r9d, 16
    and r9d, 255                     ; red
    cmp r9d, 90
    jb .next
    mov r10d, edx                    ; green
    shr r10d, 8
    and r10d, 255
    lea r10d, [r10 * 2]
    cmp r10d, r9d
    jae .next
    movzx r10d, dl
    lea r10d, [r10 * 2]
    cmp r10d, r9d
    jae .next
    ret
.next:
    inc eax
    cmp eax, SCR_H
    jb .row
    mov eax, -1
    ret

; eax = |row of the red edge at column 120 - at column 520|
vt_edge_slope:
    PROC_BEGIN
    mov ecx, 120
    call vt_red_row
    mov ebx, eax
    mov ecx, 520
    call vt_red_row
    sub eax, ebx
    cdq
    xor eax, edx
    sub eax, edx
    PROC_END

; write framebuf to the BMP file rcx if BC_VIEW_SHEET is set
vt_picture:
    PROC_BEGIN 16
    mov rbx, rcx
    lea rcx, [env_sheet]
    lea rdx, [env_value]
    mov r8d, 15
    call GetEnvironmentVariableA
    test eax, eax
    jz .done
    mov rcx, rbx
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

%macro PICTURE 1                         ; name
    [section .rdata]
    %%p: db "build\view_", %1, ".bmp", 0
    __?SECT?__
    lea rcx, [%%p]
    call vt_picture
%endmacro

; largest offsets of the camera from the eye over ecx frames of walking
vt_watch_camera:
    PROC_BEGIN
    mov ebx, ecx
    mov dword [vt_max_x], 0
    mov dword [vt_max_y], 0
.frame:
    mov ecx, 1
    call t_run
    call view_setup_camera
    movss xmm0, [cam_x]
    subss xmm0, [player_x]
    andps xmm0, [vt_abs]
    maxss xmm0, [vt_max_x]
    movss [vt_max_x], xmm0
    movss xmm0, [cam_y]
    movss xmm1, [player_y]
    addss xmm1, [vt_eye]
    subss xmm0, xmm1
    andps xmm0, [vt_abs]
    maxss xmm0, [vt_max_y]
    movss [vt_max_y], xmm0
    dec ebx
    jnz .frame
    PROC_END

; xmm0 = distance of the camera from the player's eye
vt_cam_distance:
    movss xmm0, [cam_x]
    subss xmm0, [player_x]
    mulss xmm0, xmm0
    movss xmm1, [cam_y]
    subss xmm1, [player_y]
    subss xmm1, [vt_eye]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, [cam_z]
    subss xmm1, [player_z]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    ret

%macro PRESS 1
    SEND WM_KEYDOWN, %1
    RUN 1
    SEND WM_KEYUP, %1
%endmacro


; ---------------------------------------------------------------- held things
; edx = 1 if view_project puts the corners rcx at the screen points rdx
vt_corners:
    PROC_BEGIN 16                    ; 0 projected
    mov rsi, rcx
    mov rdi, rdx
    xor ebx, ebx
    mov r12d, 1
.corner:
    movss xmm0, [rdi + rbx * 8]
    comiss xmm0, [vt_off_min]
    jae .next
    imul eax, ebx, 12
    lea rcx, [rsi + rax]
    lea rdx, LV(0)
    call view_project
    movss xmm0, LV(0)
    subss xmm0, [rdi + rbx * 8]
    andps xmm0, [vt_abs]
    movss xmm1, LV(4)
    subss xmm1, [rdi + rbx * 8 + 4]
    andps xmm1, [vt_abs]
    maxss xmm0, xmm1
    comiss xmm0, [vt_px]
    jbe .next
    xor r12d, r12d                   ; show where it went
    cvtss2si ecx, LV(0)
    call t_print_num
    cvtss2si ecx, LV(4)
    call t_print_num
.next:
    inc ebx
    cmp ebx, 4
    jb .corner
    mov edx, r12d
    PROC_END

; render and compare what the hand drew
%macro CORNERS 3                         ; name, corners, expected
    call render_frame
    lea rcx, [%2]
    lea rdx, [%3]
    call vt_corners
    CHECK %1
%endmacro

; hold item ecx (0 = nothing) in slot 0, fully raised and at rest
vt_hold:
    PROC_BEGIN
    mov ebx, ecx
    mov qword [inv_main], 0
    test ebx, ebx
    jz .given
    GIVE 0, ebx
.given:
    mov dword [p_swing], 0
    mov dword [view_bow_ticks], 0
    mov dword [view_eat_ticks], 0
    STAND 8.5, 118.0, 4.5, 0.0, -0.15
    RUN 40
    PROC_END

%macro HOLD 1
    mov ecx, %1
    call vt_hold
%endmacro

TEST vt_poses, "view: held corners where 1.12 puts them"
vt_poses:
    PROC_BEGIN
    call vt_stage
    HOLD 0
    CORNERS "arm at rest", vt_arm, ex_arm
    mov dword [p_swing], __float32__(0.35)
    CORNERS "arm mid swing", vt_arm, ex_arm_sw
    mov dword [p_swing], 0
    mov dword [view_equip], __float32__(0.5)
    CORNERS "arm half raised", vt_arm, ex_arm_eq

    HOLD I_IRON_PICK
    CORNERS "tool at rest", vt_flat, ex_flat
    mov dword [p_swing], __float32__(0.35)
    CORNERS "tool early in the swing", vt_flat, ex_flat_sw
    mov dword [p_swing], __float32__(0.7)
    CORNERS "tool late in the swing", vt_flat, ex_flat_sw7
    mov dword [p_swing], 0
    mov dword [view_equip], __float32__(0.5)
    CORNERS "tool half raised", vt_flat, ex_flat_eq
    mov dword [view_equip], __float32__(1.0)
    mov dword [view_bob_amt], __float32__(0.1)
    mov dword [view_bob_phase], __float32__(0.5)
    CORNERS "walking: sway to the side, turned", vt_flat, ex_bob
    mov dword [view_bob_phase], __float32__(1.0)
    CORNERS "walking: dipped at the footfall", vt_flat, ex_bob_1
    mov dword [view_bob_amt], 0
    movss xmm0, [yaw]                ; turned right and down just now
    subss xmm0, [vt_turn10]
    movss [yaw], xmm0
    movss xmm0, [pitch]
    subss xmm0, [vt_turn6]
    movss [pitch], xmm0
    CORNERS "the arm lags behind a turn", vt_flat, ex_sway
    HOLD I_IRON_PICK
    mov dword [p_hurt], 9
    mov dword [tick_accum], __float32__(0.02955)
    CORNERS "a hit tilts the hand with the view", vt_flat, ex_roll
    mov dword [p_hurt], 0
    mov dword [tick_accum], 0

    HOLD B_PLANKS
    CORNERS "block at rest", vt_cube, ex_block
    mov dword [p_swing], __float32__(0.35)
    CORNERS "block mid swing", vt_cube, ex_block_sw
    HOLD B_CHEST
    CORNERS "chest shows its front", vt_cube, ex_chest

    HOLD I_BOW
    mov dword [view_bow_ticks], __float32__(19.0)
    CORNERS "bow drawn", vt_flat, ex_bow
    mov dword [view_bow_ticks], __float32__(4.0)
    CORNERS "bow just raised", vt_flat, ex_bow_5

    HOLD I_APPLE
    lea rcx, [inv_main]
    call view_eat
    mov dword [view_eat_ticks], __float32__(16.0)
    CORNERS "apple at the mouth", vt_flat, ex_eat
    mov dword [view_eat_ticks], 0
    PROC_END

; every kind of held thing at rest and mid swing: pixels drawn, and pictures
%macro SHOW 3                            ; item, name, fewest pixels
    HOLD %1
    call render_frame
    PICTURE %%rest
    mov ebx, [view_hand_pixels]
    mov dword [p_swing], __float32__(0.35)
    call render_frame
    PICTURE %%swing
    mov dword [p_swing], 0
    xor edx, edx
    cmp ebx, %3
    jl %%few
    cmp dword [view_hand_pixels], %3 / 4
    setg dl
%%few:
    CHECK %2
%endmacro
%macro SHOWN 4                           ; item, picture, name, fewest pixels
    HOLD %1
    call render_frame
    PICTURE %2
    mov ebx, [view_hand_pixels]
    mov dword [p_swing], __float32__(0.35)
    call render_frame
    [section .rdata]
    %%f: db "build\view_", %2, "_swing.bmp", 0
    __?SECT?__
    lea rcx, [%%f]
    call vt_picture
    mov dword [p_swing], 0
    xor edx, edx
    cmp ebx, %4
    jl %%few
    cmp dword [view_hand_pixels], %4 / 4
    setg dl
%%few:
    CHECK %3
%endmacro

TEST vt_kinds, "view: each kind of held thing is drawn"
vt_kinds:
    PROC_BEGIN
    call vt_stage
    SHOWN 0, "k_arm", "the bare arm", 6000
    SHOWN I_IRON_PICK, "k_pick", "a pickaxe", 4000
    SHOWN I_DIAMOND_SWORD, "k_sword", "a sword", 4000
    SHOWN I_STICK, "k_stick", "a stick", 2000
    SHOWN I_APPLE, "k_apple", "an apple", 3000
    SHOWN I_BOW, "k_bow", "a bow", 3000
    SHOWN B_TORCH, "k_torch", "a torch", 1500
    SHOWN B_SAPLING, "k_sapling", "a sapling", 3000
    SHOWN B_PLANKS, "k_planks", "planks", 15000
    SHOWN B_SLAB, "k_slab", "a slab", 3000
    SHOWN B_CHEST, "k_chest", "a chest", 15000
    SHOWN B_FURNACE, "k_furnace", "a furnace", 15000
    SHOWN B_WORKBENCH, "k_bench", "a crafting table", 15000
    HOLD I_BOW
    mov dword [view_bow_ticks], __float32__(20.0)
    call render_frame
    PICTURE "k_bow_drawn"
    xor edx, edx
    cmp dword [view_hand_pixels], 3000
    setg dl
    CHECK "the drawn bow"
    mov dword [view_bow_ticks], 0
    HOLD I_BREAD
    lea rcx, [inv_main]
    call view_eat
    mov dword [view_eat_ticks], __float32__(18.0)
    call render_frame
    PICTURE "k_eating"
    xor edx, edx
    cmp dword [view_hand_pixels], 3000
    setg dl
    CHECK "bread at the mouth"
    mov dword [view_eat_ticks], 0
    PROC_END

TEST vt_use, "view: eating, the drawn bow and the dip after placing"
vt_use:
    PROC_BEGIN
    call vt_stage
    HOLD I_APPLE
    mov dword [p_health], 10
    lea rcx, [inv_main]
    xor edx, edx
    mov r8d, 0
    call player_eat
    xor edx, edx
    cmp dword [p_health], 14
    jne .ate
    cmp byte [inv_main + ST_COUNT], 0
    sete dl
.ate:
    CHECK "an apple still heals at once"
    RUN 20
    xor edx, edx
    cmp dword [view_shown], I_APPLE
    jne .bite
    cmp dword [view_eat_ticks], 0
    setne dl
.bite:
    CHECK "and stays in the hand while it is eaten"
    RUN 90
    xor edx, edx
    cmp dword [view_eat_ticks], 0
    jne .gone
    cmp dword [view_shown], 0
    sete dl
.gone:
    CHECK "then the empty hand comes up"

    HOLD I_BOW
    GIVE 1, I_ARROW
    mov byte [inv_main + STACK_SIZE + ST_COUNT], 64
    mov dword [mouse_r], 1
    RUN 20
    call render_frame
    xor edx, edx
    movss xmm0, [view_bow_ticks]
    comiss xmm0, [vt_px]
    jbe .drawn
    cmp dword [view_hand_kind], HK_BOW
    sete dl
.drawn:
    CHECK "holding the button draws the bow"
    mov dword [mouse_r], 0
    RUN 2
    xor edx, edx
    cmp dword [view_bow_ticks], 0
    sete dl
    CHECK "letting go lowers it"

    HOLD B_PLANKS
    mov byte [inv_main + ST_COUNT], 8
    STAND 8.5, 118.0, 4.5, 0.0, -1.0
    RUN 2
    mov dword [click_r], 1
    RUN 1
    xor edx, edx
    cmp byte [inv_main + ST_COUNT], 7
    jne .placed
    movss xmm0, [view_equip]
    comiss xmm0, [vt_half]
    setb dl
.placed:
    CHECK "placing a block dips the hand"
    RUN 30
    movss xmm0, [view_equip]
    xor edx, edx
    comiss xmm0, [vt_one]
    setae dl
    CHECK "and it comes back"
    PROC_END

; clear r12d if axis %1 of the point at LV(0) and of LV(32) differ
%macro NEAR_AXIS 1
    movss xmm0, LV(%1 * 4)
    subss xmm0, LV(32 + %1 * 4)
    andps xmm0, [vt_abs]
    comiss xmm0, [vt_mm]
    jbe %%ok
    xor r12d, r12d
%%ok:
%endmacro

; edx = 1 if the held thing's corners rcx are, in its arm's model space, at
; rdx (er_held_world and er_held_arm of the last frame); r8d = 1 for the
; skeleton's arm (its body turned by xmm3)
vt_in_arm:
    PROC_BEGIN 96                    ; 0 world, 16 box point, 32 expected,
    mov rsi, rcx                     ; 48 skeleton yaw sin, 52 cos
    mov rdi, rdx
    mov r13d, r8d
    movaps xmm0, xmm3
    call math_sincos
    movss LV(48), xmm0
    movss LV(52), xmm1
    movss xmm0, [er_held_arm + MX_S + 4]
    mulss xmm0, [vt_1_12]
    movss LV(56), xmm0               ; a pixel
    xor ebx, ebx
    mov r12d, 1
.corner:
    imul eax, ebx, 12
    lea rdx, [rsi + rax]
    lea rcx, [er_held_world]
    lea r8, LV(0)
    call hm_point
    ; box point = shoulder + 16 pixels * (x, -y, -z)
    imul eax, ebx, 12
    movss xmm1, [er_held_arm + MX_S + 4]
    mulss xmm1, [vt_four_3]          ; 16 pixels
    movss xmm0, [rdi + rax]
    mulss xmm0, xmm1
    movss xmm2, [er_held_arm + MX_S]
    mulss xmm2, [vt_three_4]
    test r13d, r13d
    jz .x
    movss xmm2, [er_held_arm + MX_S]
    mulss xmm2, [vt_half]
.x:
    addss xmm0, xmm2
    movss LV(16), xmm0
    movss xmm0, [er_held_arm + MX_S + 4]
    mulss xmm0, [vt_five_6]
    movss xmm2, [rdi + rax + 4]
    mulss xmm2, xmm1
    subss xmm0, xmm2
    movss LV(20), xmm0
    movss xmm0, [er_held_arm + MX_S + 8]
    mulss xmm0, [vt_half]
    movss xmm2, [rdi + rax + 8]
    mulss xmm2, xmm1
    subss xmm0, xmm2
    movss LV(24), xmm0
%assign r 0
%rep 3
    movss xmm0, [er_held_arm + MX_R + r * 12]
    mulss xmm0, LV(16)
    movss xmm1, [er_held_arm + MX_R + r * 12 + 4]
    mulss xmm1, LV(20)
    addss xmm0, xmm1
    movss xmm1, [er_held_arm + MX_R + r * 12 + 8]
    mulss xmm1, LV(24)
    addss xmm0, xmm1
    addss xmm0, [er_held_arm + MX_T + r * 4]
    movss LV(32 + r * 4), xmm0
%assign r r + 1
%endrep
    test r13d, r13d
    jz .compare
    movss xmm0, LV(56)               ; the skeleton's bow, a pixel along x
    mulss xmm0, LV(52)
    addss xmm0, LV(32)
    movss LV(32), xmm0
    movss xmm0, LV(56)
    mulss xmm0, LV(48)
    movss xmm1, LV(40)
    subss xmm1, xmm0
    movss LV(40), xmm1
.compare:
    NEAR_AXIS 0
    NEAR_AXIS 1
    NEAR_AXIS 2
    inc ebx
    cmp ebx, 4
    jb .corner
    mov edx, r12d
    PROC_END

; ---------------------------------------------------------------- tests
TEST vt_camera, "view: camera at the eye, F5 behind the player"
vt_camera:
    PROC_BEGIN 16
    call vt_stage
    call render_frame
    movss xmm0, [cam_y]
    subss xmm0, [player_y]
    subss xmm0, [vt_eye]
    andps xmm0, [vt_abs]
    xor edx, edx
    comiss xmm0, [vt_tiny]
    ja .eye_done
    cmp dword [cam_roll], 0
    sete dl
.eye_done:
    CHECK "first person looks from the eye, level"

    PRESS VK_F5
    xor edx, edx
    cmp dword [view_mode], 1
    sete dl
    CHECK "F5 turns to third person"
    STAND 8.5, 118.0, 8.5, 0.0, -0.15
    call render_frame
    PICTURE "third"
    call vt_cam_distance
    xor edx, edx
    comiss xmm0, [vt_four_lo]
    jb .back_done
    comiss xmm0, [vt_four_hi]
    ja .back_done
    movss xmm0, [cam_z]
    comiss xmm0, [player_z]
    setb dl
.back_done:
    CHECK "the camera is four blocks behind"
    xor edx, edx
    cmp dword [ent_pixels], 500
    jl .model_done
    cmp dword [view_hand_pixels], 0
    sete dl
.model_done:
    CHECK "the player's model shows instead of the hand"

    ; a wall behind him, z = 2 .. 3
    mov ecx, 2
    mov edx, B_COBBLE
    mov r8d, B_COBBLE
    mov r9d, B_COBBLE
    mov ebx, WORLD_H
    call vt_wall
    STAND 8.5, 118.0, 4.5, 0.0, -0.15
    call render_frame
    call vt_cam_distance
    xor edx, edx
    comiss xmm0, [vt_near_hi]
    ja .close_done
    movss xmm0, [cam_z]
    comiss xmm0, [vt_wall_z]
    seta dl
.close_done:
    CHECK "the camera stops in front of a wall"

    PRESS VK_F5
    STAND 8.5, 118.0, 4.5, 0.0, -0.15
    call render_frame
    call vt_cam_distance
    xor edx, edx
    comiss xmm0, [vt_tiny]
    ja .first_done
    cmp dword [view_mode], 0
    sete dl
.first_done:
    CHECK "F5 again returns to the eye"
    PROC_END

TEST vt_bobbing, "view: bobbing while walking, and off"
vt_bobbing:
    PROC_BEGIN
    call vt_stage
    SEND WM_KEYDOWN, 'W'
    RUN 20
    mov ecx, 40
    call vt_watch_camera
    movss xmm0, [vt_max_y]
    xor edx, edx
    comiss xmm0, [vt_min_bob]
    jbe .up_done
    movss xmm0, [vt_max_x]
    comiss xmm0, [vt_min_bob]
    jbe .up_done
    movss xmm0, [view_bob_amt]
    comiss xmm0, [vt_amt_hi]
    seta dl
.up_done:
    CHECK "walking sways and lifts the view"

    mov dword [opt_bobbing], 0
    mov ecx, 20
    call vt_watch_camera
    movss xmm0, [vt_max_x]
    maxss xmm0, [vt_max_y]
    xor edx, edx
    comiss xmm0, [vt_tiny]
    setbe dl
    CHECK "with View Bobbing off the camera is steady"
    mov dword [opt_bobbing], 1
    SEND WM_KEYUP, 'W'
    RUN 90
    movss xmm0, [view_bob_amt]
    xor edx, edx
    comiss xmm0, [vt_amt_lo]
    setb dl
    CHECK "standing still the swing dies away"
    PROC_END

TEST vt_tilt, "view: hurt and death tilt"
vt_tilt:
    PROC_BEGIN
    call vt_stage
    ; a wall: white over red, the edge near eye height
    mov ebx, 120
    mov ecx, 9
    mov edx, B_CLOTH
    mov r8d, B_CLOTH
    mov r9d, B_CLOTH_WHITE
    call vt_wall
    STAND 8.5, 118.0, 4.5, 0.0, 0.0
    call render_frame
    call vt_edge_slope
    xor edx, edx
    cmp eax, 2
    setle dl
    CHECK "unhurt the horizon is level"

    mov dword [p_hurt], 9
    call render_frame
    PICTURE "hurt"
    movss xmm0, [view_roll]
    andps xmm0, [vt_abs]
    call vt_edge_slope
    movss xmm0, [view_roll]
    andps xmm0, [vt_abs]
    xor edx, edx
    comiss xmm0, [vt_hurt_lo]
    jbe .hurt_done
    cmp eax, 40
    setg dl
.hurt_done:
    CHECK "a hit tilts the view"
    mov dword [p_hurt], 0
    call render_frame
    xor edx, edx
    cmp dword [view_roll], 0
    sete dl
    CHECK "the tilt ends with the hurt time"

    mov dword [p_dead], 1
    mov dword [p_death_ticks], 100
    call render_frame
    PICTURE "death"
    movss xmm0, [view_roll]
    xor edx, edx
    comiss xmm0, [vt_dead_lo]
    jbe .dead_done
    movss xmm0, [cam_y]
    subss xmm0, [player_y]
    comiss xmm0, [vt_dead_eye]
    jae .dead_done
    cmp dword [view_hand_pixels], 0
    sete dl
.dead_done:
    CHECK "dead: tipped over, low down, no hand"
    mov dword [p_dead], 0
    mov dword [p_death_ticks], 0
    PROC_END

TEST vt_hand, "view: the hand and the held item"
vt_hand:
    PROC_BEGIN
    call vt_stage
    call render_frame
    PICTURE "arm"
    call vt_keep
    xor edx, edx
    cmp dword [view_hand_pixels], 4000
    setg dl
    CHECK "an empty hand shows the arm"

    GIVE 0, I_IRON_PICK
    call render_frame
    PICTURE "pick"
    DIFF 200, 360                    ; below the sky, whose tint eases
    xor edx, edx
    cmp eax, 2000
    jl .pick_done
    cmp dword [view_hand_pixels], 1500
    setg dl
.pick_done:
    CHECK "a tool is held up"
    call vt_keep
    mov dword [p_swing], __float32__(0.35)
    call render_frame
    PICTURE "swing"
    DIFF 200, 360
    xor edx, edx
    cmp eax, 1500
    setg dl
    CHECK "a swing moves it"
    mov dword [p_swing], 0
    call render_frame
    DIFF 200, 360
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "and it comes back to rest"

    GIVE 0, B_PLANKS
    call render_frame
    PICTURE "planks"
    mov ebx, [view_hand_pixels]
    xor edx, edx
    cmp ebx, 4000
    setg dl
    CHECK "a block is held as a cube"
    GIVE 0, B_SLAB
    call render_frame
    PICTURE "slab"
    mov eax, [view_hand_pixels]
    xor edx, edx
    cmp eax, ebx
    jge .slab_done
    cmp eax, 1000
    setg dl
.slab_done:
    CHECK "a slab is half a cube"
    GIVE 0, B_TORCH
    call render_frame
    PICTURE "torch"
    mov eax, [view_hand_pixels]
    xor edx, edx
    cmp eax, 100
    jl .torch_done
    cmp eax, ebx
    setl dl
.torch_done:
    CHECK "a torch is held as a picture"
    GIVE 0, B_CHEST
    call render_frame
    PICTURE "chest"
    GIVE 0, I_APPLE
    call render_frame
    PICTURE "apple"
    GIVE 0, I_DIAMOND_SWORD
    call render_frame
    PICTURE "sword"
    mov qword [inv_main], 0
    mov dword [p_swing], __float32__(0.35)
    call render_frame
    PICTURE "punch"
    mov dword [p_swing], 0

    ; the dip when the slot changes
    GIVE 0, I_IRON_PICK
    GIVE 1, I_IRON_SWORD
    RUN 30
    xor edx, edx
    cmp dword [view_shown], I_IRON_PICK
    jne .shown_done
    movss xmm0, [view_equip]
    comiss xmm0, [vt_one]
    setae dl
.shown_done:
    CHECK "the held item is raised"
    PRESS '2'
    movss xmm0, [view_equip]
    xor edx, edx
    comiss xmm0, [vt_one]
    jae .dip_done
    cmp dword [view_shown], I_IRON_PICK
    sete dl
.dip_done:
    CHECK "another slot: the old item sinks first"
    RUN 30
    xor edx, edx
    cmp dword [view_shown], I_IRON_SWORD | (1 << 16)
    jne .new_done
    movss xmm0, [view_equip]
    comiss xmm0, [vt_one]
    setae dl
.new_done:
    CHECK "then the new one comes up"
    mov dword [slot], 0
    PROC_END

TEST vt_over, "view: buried, under water and burning"
vt_over:
    PROC_BEGIN
    call vt_stage
    SET_BLOCK 8, 119, 4, B_STONE
    call render_frame
    PICTURE "buried"
    ; nothing bright is left: a dark grass side covers the view
    lea r8, [framebuf]
    xor ecx, ecx
    xor ebx, ebx
.pixel:
    mov eax, [r8 + rcx * 4]
    and eax, 0x808080
    or ebx, eax
    inc ecx
    cmp ecx, SCR_W * SCR_H
    jb .pixel
    xor edx, edx
    test ebx, ebx
    jnz .buried_done
    test dword [view_overlays], VO_BURIED
    setnz dl
.buried_done:
    CHECK "buried: grass covers the whole view"
    SET_BLOCK 8, 119, 4, B_AIR
    call render_frame
    xor edx, edx
    cmp dword [view_overlays], 0
    sete dl
    CHECK "in the open there is no overlay"

    call vt_keep
    mov dword [p_fire], 100
    call render_frame
    PICTURE "fire"
    DIFF 200, 360
    xor edx, edx
    cmp eax, 8000
    jl .fire_done
    test dword [view_overlays], VO_FIRE
    setnz dl
.fire_done:
    CHECK "burning: flames over the lower view"
    mov dword [p_fire], 0

    SET_BLOCK 8, 118, 4, B_WATER
    SET_BLOCK 8, 119, 4, B_WATER
    SET_BLOCK 8, 120, 4, B_WATER
    call render_frame
    PICTURE "water"
    xor edx, edx
    cmp dword [render_eye_medium], 1
    jne .water_done
    test dword [view_overlays], VO_WATER
    setnz dl
.water_done:
    CHECK "under water: the underwater sheet veils the view"
    PROC_END

; eax = first column from 200 in row 150 where channel byte ecx of the
; picture falls below 90 after being above 150 (-1: none)
vt_edge_column:
    lea r8, [framebuf + 150 * SCR_W * 4]
    add r8, rcx
    mov eax, 200
    xor edx, edx                     ; seen bright
.column:
    movzx r9d, byte [r8 + rax * 4]
    cmp r9d, 150
    jb .dim
    mov edx, 1
.dim:
    cmp r9d, 90
    jae .next
    test edx, edx
    jnz .found
.next:
    inc eax
    cmp eax, 440
    jb .column
    mov eax, -1
.found:
    ret

TEST vt_anaglyph, "view: 3D anaglyph"
vt_anaglyph:
    PROC_BEGIN
    call vt_stage
    ; white and dark stripes two and a half blocks ahead
    mov ebx, WORLD_H
    mov ecx, 7
    mov edx, B_CLOTH_WHITE
    mov r8d, B_OBSIDIAN
    mov r9d, B_STONE
    call vt_wall
    STAND 8.5, 118.0, 4.5, 0.0, 0.0
    call render_frame
    mov ecx, 2                       ; red
    call vt_edge_column
    mov ebx, eax
    mov ecx, 1                       ; green
    call vt_edge_column
    xor edx, edx
    cmp eax, ebx
    jne .plain_done
    cmp eax, -1
    setne dl
.plain_done:
    CHECK "without it the colours line up"
    mov dword [opt_anaglyph], 1
    call render_frame
    PICTURE "anaglyph"
    mov ecx, 2
    call vt_edge_column
    mov ebx, eax                     ; the left eye's edge
    mov ecx, 1
    call vt_edge_column
    xor edx, edx
    cmp ebx, -1
    je .shift_done
    cmp eax, -1
    je .shift_done
    sub ebx, eax                     ; near things: red lies to the right
    cmp ebx, 5
    jl .shift_done
    cmp ebx, 12
    setle dl
.shift_done:
    CHECK "red and cyan part by the depth"
    mov dword [opt_anaglyph], 0
    PROC_END

; render the third person with item %1: its corners %2 against %3 in the arm,
; pictures from the front right and the side
%macro THIRD 5                           ; item, corners, expected, name, label
    HOLD %1
    call render_frame
    lea rcx, [%2]
    lea rdx, [%3]
    xor r8d, r8d
    xorps xmm3, xmm3
    call vt_in_arm
    CHECK %5
    mov dword [view_dist], __float32__(2.0)
    mov eax, [vt_front]
    mov [view_orbit], eax
    call render_frame
    [section .rdata]
    %%a: db "build\view_tp_", %4, "_front.bmp", 0
    %%b: db "build\view_tp_", %4, "_side.bmp", 0
    __?SECT?__
    lea rcx, [%%a]
    call vt_picture
    mov eax, [vt_side]
    mov [view_orbit], eax
    call render_frame
    lea rcx, [%%b]
    call vt_picture
    mov dword [view_orbit], 0
    mov dword [view_dist], __float32__(4.0)
%endmacro

TEST vt_third, "view: third person holds things as 1.12 does"
vt_third:
    PROC_BEGIN
    call vt_stage
    mov dword [view_mode], 1
    HOLD 0
    mov dword [view_dist], __float32__(2.0)
    mov eax, [vt_side]
    mov [view_orbit], eax
    call render_frame
    mov ebx, [ent_pixels]
    GIVE 0, B_PLANKS
    call render_frame
    xor edx, edx
    mov eax, [ent_pixels]
    sub eax, ebx
    cmp eax, 200
    setg dl
    CHECK "a held block adds to the player"
    mov dword [view_orbit], 0
    mov dword [view_dist], __float32__(4.0)
    THIRD I_IRON_PICK, vt_flat, tp_tool, "pick", "a tool in the hand"
    THIRD I_APPLE, vt_flat, tp_item, "apple", "an item in the hand"
    THIRD B_PLANKS, vt_cube, tp_block, "planks", "a block in the hand"
    THIRD I_BOW, vt_flat, tp_bow, "bow", "a bow in the hand"
    ; drawing: both arms level, no blow
    HOLD I_BOW
    mov dword [view_bow_ticks], __float32__(20.0)
    mov dword [view_dist], __float32__(2.0)
    mov eax, [vt_side]
    mov [view_orbit], eax
    call render_frame
    PICTURE "tp_aim_side"
    ; the arm's own up axis lies level and points back
    movss xmm0, [er_held_arm + MX_R + 28]    ; box y (up the arm) z in world
    xor edx, edx
    comiss xmm0, [vt_amt_hi]
    jb .aimed
    movss xmm0, [er_held_arm + MX_R + 16]    ; and not upwards
    andps xmm0, [vt_abs]
    comiss xmm0, [vt_hurt_lo]
    setb dl
.aimed:
    movss xmm0, [er_held_arm + MX_R + 28]
    andps xmm0, [vt_abs]
    comiss xmm0, [vt_dead_lo]
    jbe .not_level
    movss xmm0, [er_held_arm + MX_R + 16]
    andps xmm0, [vt_abs]
    comiss xmm0, [vt_hurt_lo]
    setb dl
.not_level:
    CHECK "drawing the bow raises the arm level"
    mov dword [view_bow_ticks], 0
    mov dword [view_orbit], 0
    mov dword [view_dist], __float32__(4.0)
    mov dword [view_mode], 0
    PROC_END

TEST vt_skeleton, "view: a skeleton holds its bow"
vt_skeleton:
    PROC_BEGIN
    call vt_stage
    mov qword [inv_main], 0
    STAND 8.5, 118.0, 4.5, 0.0, -0.15
    mov ecx, ET_SKELETON
    mov eax, __float32__(8.9)
    movd xmm1, eax
    mov eax, __float32__(118.0)
    movd xmm2, eax
    mov eax, __float32__(7.2)
    movd xmm3, eax
    call mobs_spawn
    mov rbx, rax
    mov dword [rbx + E_YAW], __float32__(2.2)
    mov dword [rbx + E_BODYYAW], __float32__(2.2)
    call render_frame
    PICTURE "skeleton"
    lea rcx, [vt_flat]
    lea rdx, [tp_bow]
    mov r8d, 1
    mov eax, __float32__(2.2)
    movd xmm3, eax
    call vt_in_arm
    CHECK "its bow is in its hand"
    mov dword [rbx + MOB_SWING], __float32__(1.0)
    mov dword [rbx + E_YAW], __float32__(3.8)
    mov dword [rbx + E_BODYYAW], __float32__(3.8)
    call render_frame
    PICTURE "skeleton_aim"
    movss xmm0, [er_held_arm + MX_R + 16]
    andps xmm0, [vt_abs]
    xor edx, edx
    comiss xmm0, [vt_hurt_lo]
    setb dl
    CHECK "and level when it takes aim"
    call entity_clear_all
    PROC_END
