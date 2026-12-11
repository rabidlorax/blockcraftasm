; Blockcraft ASM - audit of the "screens" slice (checklist 167-201): what the
; player does has its sound, Fast graphics, clouds, mouse and key handling,
; and the things of later versions that must not be there. Input goes through
; wndproc and the game's own frame and tick.
%include "testlib.inc"
%include "entity/entdata.inc"
%include "ui/menus.inc"

extern DeleteFileA

%define SEED        12345
%define EAST        1.5707964            ; yaw towards +x

TEST as_sounds,  "screens: what the player does is heard"
TEST as_voices,  "screens: pigs and sheep have voices of their own"
TEST as_fast,    "screens: Fast leaves hold torches, doors and spawns"
TEST as_clouds,  "screens: 3D clouds on Fancy, a flat sheet on Fast"
TEST as_mouse,   "screens: invert mouse"
TEST as_closing, "screens: settings survive closing the window"
TEST as_absent,  "screens: no keys of later versions"
TEST as_third,   "screens: in third person the ears stay with the player"

; edx = 1 if sound id %1 was queued since the last HUSH
%macro HEARD 1
    xor edx, edx
    bt qword [sound_seen], %1
    setc dl
%endmacro

%macro HUSH 0
    call sound_reset
%endmacro

%macro FRAMES 1
    mov ecx, %1
    call as_frames
%endmacro

%macro HOLD 2                            ; id, count into hotbar slot 0
    lea rcx, [inv_main]
    mov edx, %1
    mov r8d, %2
    xor r9d, r9d
    call inv_set
    mov dword [slot], 0
%endmacro

%macro AIM 2                             ; yaw, pitch
    mov dword [yaw], __float32__(%1)
    mov dword [pitch], __float32__(%2)
%endmacro

%macro CLICK_R 0
    SEND WM_RBUTTONDOWN, 0
    FRAMES 1
    SEND WM_RBUTTONUP, 0
%endmacro

%macro FILL 7                            ; x0, y0, z0, x1, y1, z1, block
    [section .rdata]
    align 4
    %%box: dd %1, %2, %3, %4, %5, %6, %7
    __?SECT?__
    lea rcx, [%%box]
    call as_fill
%endmacro

%macro SPAWN 4                           ; type, x, y, z -> rbx
    mov ecx, %1
    mov eax, __float32__(%2)
    movd xmm1, eax
    mov eax, __float32__(%3)
    movd xmm2, eax
    mov eax, __float32__(%4)
    movd xmm3, eax
    call mobs_spawn
    mov rbx, rax
%endmacro

section .bss
alignb 16
as_picture:   resd SCR_W * SCR_H

section .text

; ---------------------------------------------------------------- helpers
; ecx frames as the main loop runs them: the camera (the ears) at the eye
as_frames:
    PROC_BEGIN
    mov ebx, ecx
.next:
    test ebx, ebx
    jz .done
    call view_setup_camera
    mov ecx, 1
    call t_run
    dec ebx
    jmp .next
.done:
    PROC_END

; set the box of cells rcx (x0 y0 z0 x1 y1 z1 id)
as_fill:
    PROC_BEGIN
    mov rsi, rcx
    mov r12d, [rsi]
.x:
    mov r13d, [rsi + 4]
.y:
    mov r14d, [rsi + 8]
.z:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, [rsi + 24]
    call world_set_raw
    inc r14d
    cmp r14d, [rsi + 20]
    jle .z
    inc r13d
    cmp r13d, [rsi + 16]
    jle .y
    inc r12d
    cmp r12d, [rsi + 12]
    jle .x
    PROC_END

; a grass floor at y 90 with open air above, x and z in -12..12; the player
; stands in the middle looking east
as_arena:
    PROC_BEGIN
    mov ecx, SEED
    mov edx, 2
    call t_world
    xor ecx, ecx
    mov edx, 91
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    FILL -12, 88, -12, 12, 89, 12, B_STONE
    FILL -12, 90, -12, 12, 90, 12, B_GRASS
    FILL -12, 91, -12, 12, WORLD_H - 1, 12, B_AIR
    mov ecx, -12
    mov edx, -12
    mov r8d, 25
    mov r9d, 25
    call light_relight_area
    call entity_clear_all
    call inv_clear
    mov dword [mobs_spawn_always], 0
    STAND 0.5, 91.001, 0.5, EAST, 0.0
    FRAMES 30
    PROC_END

as_done:
    sub rsp, 40
    call ui_close_all
    call entity_clear_all
    call inv_clear
    call clear_edges
    call sound_reset
    mov dword [p_health], 20
    mov dword [p_dead], 0
    mov dword [opt_fancy], 1
    mov dword [opt_invert], 0
    mov dword [view_mode], 0
    add rsp, 40
    ret

; ---------------------------------------------------------------- sounds
as_sounds:
    PROC_BEGIN
    call as_arena
    ; walking on grass
    HUSH
    SEND WM_KEYDOWN, 'W'
    FRAMES 90
    SEND WM_KEYUP, 'W'
    HEARD S_STEP + MAT_GRASS
    CHECK "screens: footsteps on grass"

    ; glass in front of the face
    STAND 0.5, 91.001, 0.5, EAST, 0.0
    FRAMES 20
    SET_BLOCK 2, 92, 0, B_GLASS
    HUSH
    SEND WM_LBUTTONDOWN, 0
    FRAMES 60
    SEND WM_LBUTTONUP, 0
    HEARD S_GLASS_BREAK
    CHECK "screens: glass shatters"

    ; a plank on the floor ahead
    HOLD B_PLANKS, 4
    AIM EAST, -0.6810
    HUSH
    CLICK_R
    HEARD S_DIG + MAT_WOOD
    CHECK "screens: placing a block sounds like it"

    ; an item lying at the feet
    call entity_clear_all
    call inv_clear
    mov eax, [player_x]
    mov [itement_pos], eax
    mov eax, [player_y]
    mov [itement_pos + 4], eax
    mov eax, [player_z]
    mov [itement_pos + 8], eax
    HUSH
    mov ecx, B_DIRT
    mov edx, 1
    xor r8d, r8d
    call itement_spawn
    FRAMES 90
    HEARD S_POP
    CHECK "screens: picking an item up pops"

    ; a fall of seven blocks
    STAND 0.5, 99.0, 0.5, EAST, 0.0
    mov dword [p_fall], 0
    HUSH
    FRAMES 90
    HEARD S_HURT
    mov ebx, edx
    HEARD S_STEP + MAT_GRASS
    and edx, ebx
    CHECK "screens: a hard landing hurts and thuds"
    mov dword [p_health], 10

    ; bread
    HOLD I_BREAD, 1
    AIM EAST, 0.0
    HUSH
    CLICK_R
    HEARD S_EAT
    CHECK "screens: eating"
    mov dword [p_health], 20

    ; a door: placed, then opened
    SET_BLOCK 2, 91, 0, B_AIR
    FRAMES 20
    HOLD I_DOOR, 1
    AIM EAST, -0.6810
    CLICK_R
    FRAMES 30
    AIM EAST, -0.2
    HUSH
    CLICK_R
    HEARD S_DOOR
    CHECK "screens: a door creaks"
    SET_BLOCK 2, 91, 0, B_AIR
    FRAMES 20

    ; the bow
    call inv_clear
    HOLD I_BOW, 1
    lea rcx, [inv_main + STACK_SIZE]
    mov edx, I_ARROW
    mov r8d, 4
    xor r9d, r9d
    call inv_set
    AIM EAST, -0.2
    HUSH
    CLICK_R
    FRAMES 90
    HEARD S_BOW
    CHECK "screens: the bow twangs"
    HEARD S_ARROW_HIT
    CHECK "screens: and the arrow hits"
    call entity_clear_all

    ; splash and swimming
    FILL 3, 87, -2, 8, 90, 2, B_WATER
    STAND 5.5, 92.0, 0.5, EAST, 0.0
    mov dword [p_fall], 0
    HUSH
    FRAMES 30
    HEARD S_SPLASH
    CHECK "screens: falling into water splashes"
    SEND WM_KEYDOWN, VK_SPACE
    SEND WM_KEYDOWN, 'W'
    FRAMES 60
    SEND WM_KEYUP, 'W'
    SEND WM_KEYUP, VK_SPACE
    HEARD S_SWIM
    CHECK "screens: swimming strokes"
    FILL 3, 87, -2, 8, 90, 2, B_GRASS

    ; fire near the player
    FILL -3, 90, 2, 3, 90, 2, B_PLANKS
    FILL -3, 91, 2, 3, 91, 2, B_FIRE
    STAND 0.5, 91.001, 0.5, EAST, 0.0
    HUSH
    FRAMES 360
    HEARD S_FIRE
    CHECK "screens: fire crackles"
    FILL -3, 90, 2, 3, 90, 2, B_GRASS
    FILL -3, 91, 2, 3, 91, 2, B_AIR
    STAND 0.5, 91.001, 0.5, EAST, 0.0
    mov dword [p_fire], 0
    mov dword [p_health], 20
    FRAMES 30

    ; flint and steel on the grass
    HOLD I_FLINT_STEEL, 1
    AIM EAST, -0.6810
    HUSH
    CLICK_R
    HEARD S_FLINT
    CHECK "screens: flint strikes"
    SET_BLOCK 2, 91, 0, B_AIR

    ; a punch primes TNT, then the blast
    call inv_clear
    SET_BLOCK 4, 91, 0, B_TNT
    FRAMES 20
    AIM EAST, -0.35
    HUSH
    SEND WM_LBUTTONDOWN, 0
    FRAMES 1
    SEND WM_LBUTTONUP, 0
    FRAMES 5
    HEARD S_FUSE
    CHECK "screens: the fuse hisses"
    STAND -9.5, 91.001, 0.5, EAST, 0.0
    FRAMES 360
    HEARD S_EXPLODE
    CHECK "screens: the blast booms"

    ; a button in the pause menu
    HUSH
    SEND WM_KEYDOWN, VK_ESCAPE
    SEND WM_KEYUP, VK_ESCAPE
    mov ecx, ID_BACK
    call menu_find
    mov r8d, 1
    mov r9d, 1
    call ui_mouse
    HEARD S_CLICK
    mov ebx, edx
    xor edx, edx
    cmp qword [ui_screen], 0
    sete dl
    and edx, ebx
    CHECK "screens: a button clicks"
    call as_done
    PROC_END

; hold the mob in rbx beside the player and run ticks until sound r12d is
; heard (about 8 s on average between two). eax = 1 if it was
as_wait_voice:
    PROC_BEGIN
    mov r13d, 2400
    HUSH
.tick:
    mov rcx, rbx
    mov eax, __float32__(3.5)
    movd xmm1, eax
    mov eax, __float32__(91.01)
    movd xmm2, eax
    mov eax, __float32__(0.5)
    movd xmm3, eax
    call entity_set_pos
    call game_tick
    bt qword [sound_seen], r12
    jc .yes
    dec r13d
    jnz .tick
    xor eax, eax
    jmp .done
.yes:
    mov eax, 1
.done:
    PROC_END

as_voices:
    PROC_BEGIN
    call as_arena
%macro VOICE 4                           ; type, idle id, hurt id, name
    call entity_clear_all
    SPAWN %1, 3.5, 91.01, 0.5
    call view_setup_camera
    mov r12d, %2
    call as_wait_voice
    xor edx, edx
    cmp eax, 1
    sete dl
    CHECK {"screens: a ", %4, " calls now and then"}
    ; and a punch
    mov rcx, rbx
    mov eax, __float32__(2.5)
    movd xmm1, eax
    mov eax, __float32__(91.01)
    movd xmm2, eax
    mov eax, __float32__(0.5)
    movd xmm3, eax
    call entity_set_pos
    STAND 0.5, 91.001, 0.5, EAST, -0.45
    HUSH
    SEND WM_LBUTTONDOWN, 0
    FRAMES 1
    SEND WM_LBUTTONUP, 0
    HEARD %3
    CHECK {"screens: a punched ", %4, " cries out"}
%endmacro
    VOICE ET_PIG, S_PIG_IDLE, S_PIG_HURT, "pig"
    VOICE ET_SHEEP, S_SHEEP_IDLE, S_SHEEP_HURT, "sheep"
    call as_done
    PROC_END

; ---------------------------------------------------------------- Fast leaves
; eax = block at (2, 91, 0) after trying to put a door there
as_try_door:
    PROC_BEGIN
    SET_BLOCK 2, 91, 0, B_AIR
    SET_BLOCK 2, 92, 0, B_AIR
    HOLD I_DOOR, 1
    STAND 0.5, 91.001, 0.5, EAST, -0.6810
    FRAMES 20
    CLICK_R
    FRAMES 20
    mov ecx, 2
    mov edx, 91
    xor r8d, r8d
    call get_block
    PROC_END

as_fast:
    PROC_BEGIN
    call as_arena
    SET_BLOCK 2, 90, 0, B_LEAVES
    call as_try_door
    xor edx, edx
    cmp eax, B_AIR
    sete dl
    CHECK "screens: no door on Fancy leaves"
    mov dword [opt_fancy], 0
    call as_try_door
    xor edx, edx
    cmp eax, B_DOOR
    sete dl
    CHECK "screens: Fast leaves hold a door"
    mov ecx, 2
    mov edx, 90
    xor r8d, r8d
    mov r9d, B_LEAVES
    call world_notify                ; a neighbour changed under it
    mov ecx, 2
    mov edx, 91
    xor r8d, r8d
    call get_block
    xor edx, edx
    cmp eax, B_DOOR
    sete dl
    CHECK "screens: and it stays there"
    ; spawning: a leaf floor in the dark, far enough from the player
    FILL 4, 90, 4, 6, 90, 6, B_LEAVES
    STAND -30.5, 91.001, 0.5, EAST, 0.0
    mov qword [world_time], 18000
    call sky_tick
    mov ecx, 5
    mov edx, 91
    mov r8d, 5
    mov r9d, ET_ZOMBIE
    call mobs_spot_ok
    mov ebx, eax
    mov dword [opt_fancy], 1
    mov ecx, 5
    mov edx, 91
    mov r8d, 5
    mov r9d, ET_ZOMBIE
    call mobs_spot_ok
    xor edx, edx
    test eax, eax
    jnz .spawn_said
    cmp ebx, 1
    sete dl
.spawn_said:
    CHECK "screens: monsters spawn on Fast leaves only"
    call as_done
    PROC_END

; ---------------------------------------------------------------- clouds
; render the view with opt_fancy = ecx into the frame buffer
as_view:
    PROC_BEGIN
    mov [opt_fancy], ecx
    call render_frame
    PROC_END

; eax = pixels that differ between the Fancy and the Fast view
as_compare:
    PROC_BEGIN
    mov ecx, 1
    call as_view
    lea rsi, [framebuf]
    lea rdi, [as_picture]
    mov ecx, SCR_W * SCR_H
    rep movsd
    xor ecx, ecx
    call as_view
    xor eax, eax
    xor ecx, ecx
    lea rsi, [framebuf]
    lea rdi, [as_picture]
.pixel:
    mov edx, [rsi + rcx * 4]
    cmp edx, [rdi + rcx * 4]
    je .same
    inc eax
.same:
    inc ecx
    cmp ecx, SCR_W * SCR_H
    jb .pixel
    PROC_END

as_clouds:
    PROC_BEGIN
    mov ecx, SEED
    mov edx, 3
    call t_world
    mov dword [target_valid], 0
    mov qword [world_time], 6000
    call sky_tick
    ; the eye between 108 and 112, looking up: a flat sheet at 108 is below,
    ; the sides of 3D clouds are still there
    STAND 0.5, 108.4, 0.5, 0.7, 0.30
    call as_compare
    xor edx, edx
    cmp eax, 1500
    setg dl
    CHECK "screens: inside the layer only 3D clouds are seen"
    call as_done
    PROC_END

; ---------------------------------------------------------------- mouse
as_mouse:
    PROC_BEGIN
    mov ecx, SEED
    mov edx, 1
    call t_world
    AIM 0.0, 0.0
    mov dword [opt_invert], 0
    mov ecx, 40
    mov edx, 100                     ; the mouse pulled towards the player
    call apply_mouse
    xorps xmm0, xmm0
    comiss xmm0, [pitch]
    seta dl
    movzx ebx, dl
    comiss xmm0, [yaw]               ; and to the right: yaw falls
    seta dl
    movzx edx, dl
    and edx, ebx
    CHECK "screens: pulling the mouse looks down"
    AIM 0.0, 0.0
    mov dword [opt_invert], 1
    mov ecx, 40
    mov edx, 100
    call apply_mouse
    movss xmm0, [pitch]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    seta dl
    movzx ebx, dl
    comiss xmm1, [yaw]
    seta dl
    movzx edx, dl
    and edx, ebx
    CHECK "screens: inverted it looks up, left and right unchanged"
    call as_done
    PROC_END

; ---------------------------------------------------------------- closing
; the window closed with the Options screen still open
as_closing:
    PROC_BEGIN
    mov ecx, SEED
    mov edx, 1
    call t_world
    lea rcx, [options_file]
    lea rdx, [as_options]
    call str_copy
    lea rcx, [screen_options]
    call ui_open
    mov ecx, ID_OPT0 + OPT_BOBBING
    call menu_find
    mov r8d, 1
    mov r9d, 1
    call ui_mouse
    call plat_save_world             ; what the end of the main loop does
    mov dword [opt_bobbing], 1
    call options_load
    xor edx, edx
    cmp dword [opt_bobbing], 0
    sete dl
    CHECK "screens: a switch flipped before closing is kept"
    lea rcx, [options_file]
    call DeleteFileA
    mov byte [options_file], 0
    mov dword [opt_bobbing], 1
    call as_done
    PROC_END

; ---------------------------------------------------------------- absent
as_absent:
    PROC_BEGIN
    call as_arena
    mov r12d, [opt_show_fps]
    mov r13d, [view_mode]
    mov r14d, [opt_render]
%macro TAP 1
    SEND WM_KEYDOWN, %1
    FRAMES 1
    SEND WM_KEYUP, %1
%endmacro
    TAP 'T'                          ; no chat
    TAP '/'
    TAP VK_RETURN
    TAP 0x71                         ; F2
    TAP VK_F3
    TAP 0x75                         ; F6
    xor edx, edx
    cmp dword [ui_depth], 0
    jne .said
    cmp [opt_show_fps], r12d
    jne .said
    cmp [view_mode], r13d
    jne .said
    cmp [opt_render], r14d
    sete dl
.said:
    CHECK "screens: T, Enter, F2, F3 and F6 do nothing"
    call as_done
    PROC_END

; ---------------------------------------------------------------- third person
as_third:
    PROC_BEGIN 16
    call as_arena
    call view_setup_camera
    mov ecx, S_PIG_HURT              ; heard 16 blocks
    mov eax, __float32__(15.0)
    movd xmm1, eax
    mov eax, __float32__(92.6)
    movd xmm2, eax
    mov eax, __float32__(0.5)
    movd xmm3, eax
    call sound_gains
    mov r12d, eax
    SEND WM_KEYDOWN, VK_F5
    FRAMES 1
    SEND WM_KEYUP, VK_F5
    call view_setup_camera
    xor edx, edx
    cmp dword [view_mode], 1
    sete dl
    mov ebx, edx
    movss xmm0, [cam_x]
    addss xmm0, [as_f_two]
    comiss xmm0, [player_x]
    setb dl
    movzx edx, dl
    and edx, ebx
    CHECK "screens: F5 puts the camera behind"
    mov ecx, S_PIG_HURT
    mov eax, __float32__(15.0)
    movd xmm1, eax
    mov eax, __float32__(92.6)
    movd xmm2, eax
    mov eax, __float32__(0.5)
    movd xmm3, eax
    call sound_gains
    xor edx, edx
    test r12d, r12d
    jz .said
    test eax, eax
    jz .said
    movzx eax, ax
    movzx ecx, r12w
    sub eax, ecx
    cdq
    xor eax, edx
    sub eax, edx
    xor edx, edx
    cmp eax, 40
    setb dl
.said:
    CHECK "screens: a sound 14 blocks off is as loud as before"
    call as_done
    PROC_END

section .rdata
as_f_two:   dd 2.0
as_options: db "build/audit_options.txt", 0
