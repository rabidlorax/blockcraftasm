; Blockcraft ASM - audit of the mobs slice (checklist 140-166): the mobs as a
; player meets them. Everything goes through update_game with a window handle
; set (the condition the real game has) and without the test flag
; mobs_spawn_always; blows are real left clicks. Owner: audit a4.
%include "testlib.inc"
%include "entity/entdata.inc"
%include "mobs/mobs.inc"

%define AM_ARENA    14
%define AM_FLOOR    90
%define AM_NIGHT    18000
%define AM_NOON     6000
%define AM_SLOT     0
%define KIND_PASSIVE_ 1

; edx = (a cc b)
%macro AM_IS 3
    cmp %1, %2
    set%3 dl
    movzx edx, dl
%endmacro

; edx = bit %1 of the sounds heard
%macro AM_HEARD 1
    mov rax, [am_heard]
    bt rax, %1
    setc dl
    movzx edx, dl
%endmacro

%macro AM_SPAWN 4                        ; type, x, y, z -> rax and rbx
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

%macro AM_FRAMES 1
    mov ecx, %1
    call am_frames
%endmacro

%macro AM_CLICK 0
    SEND WM_LBUTTONDOWN, 0
    AM_FRAMES 1
    SEND WM_LBUTTONUP, 0
    AM_FRAMES 1
%endmacro

section .rdata
am_f_frame:  dd 0.05
am_f_eye:    dd 1.62
s_passive:   db "   animals after a minute of day: ", 0
s_hostile:   db "   monsters after two minutes of night: ", 0
s_moved:     db "   of them walking: ", 0
s_red:       db "   red pixels: ", 0
s_surface:   db "   of them under the open sky: ", 0

section .bss
alignb 8
am_heard:    resq 1                      ; bit per sound id queued
am_min_hp:   resd 1
am_old_thread: resd 1
am_old_device: resd 1
am_pos:      resd 2 * 64                 ; x, z of the first mobs
am_actors:   resd 1                      ; highest uid of the scene, 0 = any
am_pinned:   resd 1                      ; 1: the player is put back each frame

section .text

; ---------------------------------------------------------------- helpers
; the condition of the real game: there is a window. No sound device is opened
; for it (the mixer counts as started) and no mouse is held
am_window_on:
    mov eax, [sound_thread_started]
    mov [am_old_thread], eax
    mov eax, [sound_device_state]
    mov [am_old_device], eax
    mov dword [sound_thread_started], 1
    mov dword [sound_device_state], 0
    mov qword [hwnd], 1
    mov dword [captured], 0
    ret

am_window_off:
    sub rsp, 40
    mov qword [hwnd], 0
    mov eax, [am_old_thread]
    mov [sound_thread_started], eax
    mov eax, [am_old_device]
    mov [sound_device_state], eax
    mov dword [captured], 1
    call sound_reset
    add rsp, 40
    ret

; run ecx frames of one tick each. The player is kept alive, am_min_hp keeps
; the lowest health seen, am_heard what was to be heard
am_frames:
    PROC_BEGIN
    mov ebx, ecx
.next:
    test ebx, ebx
    jz .done
    cmp dword [am_pinned], 0
    je .loose
    mov dword [player_x], __float32__(0.5)
    mov dword [player_y], __float32__(91.001)
    mov dword [player_z], __float32__(0.5)
    mov dword [vel_x], 0
    mov dword [vel_y], 0
    mov dword [vel_z], 0
.loose:
    mov eax, [player_x]
    mov [cam_x], eax
    movss xmm0, [player_y]
    addss xmm0, [am_f_eye]
    movss [cam_y], xmm0
    mov eax, [player_z]
    mov [cam_z], eax
    call sound_reset
    movss xmm0, [am_f_frame]
    call update_game
    mov eax, [sound_last_id]
    cmp eax, NUM_SOUNDS
    jae .quiet
    bts qword [am_heard], rax
.quiet:
    mov eax, [p_health]
    cmp eax, [am_min_hp]
    jge .kept
    mov [am_min_hp], eax
.kept:
    cmp dword [p_dead], 0
    je .alive
    call ui_close_all
    mov dword [p_dead], 0
    mov dword [captured], 0
.alive:
    mov dword [p_health], 20
    call am_gatecrashers
    dec ebx
    jmp .next
.done:
    PROC_END

; the actors on stage are all there are: later mobs (natural ones) leave. leaf
am_alone:
    xor ecx, ecx
    lea r8, [entities]
    mov edx, ENT_MAX
.next:
    test dword [r8 + E_FLAGS], EF_ACTIVE
    jz .skip
    cmp [r8 + E_UID], ecx
    cmova ecx, [r8 + E_UID]
.skip:
    add r8, ENT_SIZE
    dec edx
    jnz .next
    mov [am_actors], ecx
    ret

am_gatecrashers:
    cmp dword [am_actors], 0
    je .done
    lea r8, [entities]
    mov edx, ENT_MAX
.next:
    test dword [r8 + E_FLAGS], EF_ACTIVE
    jz .skip
    cmp dword [r8 + E_TYPE], ET_ZOMBIE
    jb .skip
    mov eax, [r8 + E_UID]
    cmp eax, [am_actors]
    jbe .skip
    or dword [r8 + E_FLAGS], EF_DEAD
.skip:
    add r8, ENT_SIZE
    dec edx
    jnz .next
.done:
    ret

; time of day ecx
am_time:
    sub rsp, 40
    mov eax, ecx
    mov [world_time], rax
    call sky_tick
    add rsp, 40
    ret

; set the box of cells rcx (x0 y0 z0 x1 y1 z1 id)
am_fill:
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
    mov ecx, [rsi]
    mov edx, [rsi + 8]
    mov r8d, [rsi + 12]
    inc r8d
    mov r9d, [rsi + 20]
    inc r9d
    call light_relight_area
    PROC_END

; a flat floor of block ecx round the origin at night, the player in the middle
; looking +z, the mouse "captured" so that clicks play
am_arena:
    PROC_BEGIN 32
    mov ebx, ecx
    mov ecx, 12345
    mov edx, 3
    call t_world
    xor ecx, ecx
    mov edx, 91
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    mov dword LV(0), -AM_ARENA
    mov dword LV(4), 60
    mov dword LV(8), -AM_ARENA
    mov dword LV(12), AM_ARENA
    mov dword LV(16), WORLD_H - 1
    mov dword LV(20), AM_ARENA
    mov dword LV(24), B_AIR
    lea rcx, LV(0)
    call am_fill
    mov dword LV(4), AM_FLOOR
    mov dword LV(16), AM_FLOOR
    mov LV(24), ebx
    lea rcx, LV(0)
    call am_fill
    call entity_clear_all
    call inv_clear
    mov dword [am_actors], 0
    mov dword [am_pinned], 0
    mov ecx, AM_NIGHT
    call am_time
    mov dword [mobs_rand_state], 0x12345678
    mov dword [player_x], __float32__(0.5)
    mov dword [player_y], __float32__(91.001)
    mov dword [player_z], __float32__(0.5)
    mov dword [yaw], 0
    mov dword [pitch], 0
    mov dword [p_health], 20
    mov dword [p_dead], 0
    mov qword [am_heard], 0
    mov dword [am_min_hp], 20
    PROC_END

; eax = living entities of type ecx. leaf
am_count:
    xor eax, eax
    lea r8, [entities]
    mov edx, ENT_MAX
.next:
    mov r9d, [r8 + E_FLAGS]
    and r9d, EF_ACTIVE | EF_DEAD
    cmp r9d, EF_ACTIVE
    jne .skip
    cmp [r8 + E_TYPE], ecx
    jne .skip
    inc eax
.skip:
    add r8, ENT_SIZE
    dec edx
    jnz .next
    ret

; rax = the first living entity of type ecx, or 0. leaf
am_first:
    lea rax, [entities]
    mov edx, ENT_MAX
.next:
    mov r9d, [rax + E_FLAGS]
    and r9d, EF_ACTIVE | EF_DEAD
    cmp r9d, EF_ACTIVE
    jne .skip
    cmp [rax + E_TYPE], ecx
    je .done
.skip:
    add rax, ENT_SIZE
    dec edx
    jnz .next
    xor eax, eax
.done:
    ret

; print label rcx and number edx
am_note:
    PROC_BEGIN
    mov ebx, edx
    call t_print
    mov ecx, ebx
    call t_print_num
    PROC_END

; remember where the first 64 entities stand. leaf
am_remember:
    lea r8, [entities]
    lea r9, [am_pos]
    mov ecx, 64
.next:
    mov eax, [r8 + E_X]
    mov [r9], eax
    mov eax, [r8 + E_Z]
    mov [r9 + 4], eax
    add r8, ENT_SIZE
    add r9, 8
    dec ecx
    jnz .next
    ret

; eax = how many of them are more than half a block away from there. leaf
am_walked:
    lea r8, [entities]
    lea r9, [am_pos]
    mov ecx, 64
    xor eax, eax
.next:
    mov edx, [r8 + E_FLAGS]
    and edx, EF_ACTIVE | EF_DEAD
    cmp edx, EF_ACTIVE
    jne .skip
    movss xmm0, [r8 + E_X]
    subss xmm0, [r9]
    mulss xmm0, xmm0
    movss xmm1, [r8 + E_Z]
    subss xmm1, [r9 + 4]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    mov edx, __float32__(0.25)
    movd xmm1, edx
    comiss xmm0, xmm1
    jbe .skip
    inc eax
.skip:
    add r8, ENT_SIZE
    add r9, 8
    dec ecx
    jnz .next
    ret

; eax = 1 if every living creature is one the version spawns. leaf
am_natural_only:
    lea r8, [entities]
    mov edx, ENT_MAX
    mov eax, 1
.next:
    mov r9d, [r8 + E_FLAGS]
    and r9d, EF_ACTIVE | EF_DEAD
    cmp r9d, EF_ACTIVE
    jne .skip
    mov r9d, [r8 + E_TYPE]
    cmp r9d, ET_ZOMBIE
    jb .skip
    cmp r9d, ET_SHEEP
    jbe .skip
    xor eax, eax
.skip:
    add r8, ENT_SIZE
    dec edx
    jnz .next
    ret

; eax = living monsters standing under the open sky
am_sky_count:
    PROC_BEGIN
    lea rbx, [entities]
    mov esi, ENT_MAX
    xor edi, edi
.next:
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_DEAD
    cmp eax, EF_ACTIVE
    jne .skip
    mov eax, [rbx + E_TYPE]
    cmp eax, ET_ZOMBIE
    jb .skip
    cmp eax, ET_CREEPER
    ja .skip
    roundss xmm0, [rbx + E_X], 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    roundss xmm0, [rbx + E_Z], 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call world_hmap_get
    cvttss2si edx, [rbx + E_Y]
    inc edx
    cmp edx, eax
    jl .skip
    inc edi
.skip:
    add rbx, ENT_SIZE
    dec esi
    jnz .next
    mov eax, edi
    PROC_END

; ---------------------------------------------------------------- spawning
TEST test_am_loop, "audit mobs: the game loop of a real world spawns and moves them"
test_am_loop:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 9                       ; the Normal render distance
    call t_world
    mov ecx, 12345
    call game_new_world              ; a new game: on the beach
    call chunks_load_sync
    call entity_clear_all
    mov dword [mobs_spawn_always], 0
    mov dword [am_actors], 0
    mov qword [am_heard], 0
    mov dword [am_min_hp], 20
    mov ecx, 1000
    call am_time
    call am_window_on
    AM_FRAMES 1200
    mov ecx, KIND_PASSIVE_
    call mobs_count
    mov ebx, eax
    lea rcx, [s_passive]
    mov edx, ebx
    call am_note
    AM_IS ebx, 0, g
    CHECK "animals turn up by day without the test flag"
    call am_remember
    AM_FRAMES 300
    call am_walked
    mov ebx, eax
    lea rcx, [s_moved]
    mov edx, ebx
    call am_note
    AM_IS ebx, 0, g
    CHECK "and they walk about"
    call am_natural_only
    mov edx, eax
    CHECK "only the four monsters, pigs and sheep"

    mov ecx, AM_NIGHT
    call am_time
    AM_FRAMES 2400
    xor ecx, ecx
    call mobs_count
    mov ebx, eax
    lea rcx, [s_hostile]
    mov edx, ebx
    call am_note
    AM_IS ebx, 0, g
    CHECK "monsters turn up at night"
    call am_sky_count
    mov ebx, eax
    lea rcx, [s_surface]
    mov edx, ebx
    call am_note
    AM_IS ebx, 2, ge
    CHECK "some of them out under the open sky"
    call am_natural_only
    mov edx, eax
    CHECK "no giant or other kind by night either"
    mov dword [opt_difficulty], 0
    AM_FRAMES 100
    xor ecx, ecx
    call mobs_count
    AM_IS eax, 0, e
    CHECK "choosing peaceful clears them and keeps them away"
    mov dword [opt_difficulty], 2
    call am_window_off
    call entity_clear_all
    PROC_END

; ---------------------------------------------------------------- blows
TEST test_am_blows, "audit mobs: left clicks hurt and kill, drops are picked up"
test_am_blows:
    PROC_BEGIN
    mov ecx, B_STONE
    call am_arena
    lea rcx, [inv_main]
    mov edx, I_IRON_SWORD
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    mov dword [slot], 0
    mov dword [pitch], __float32__(-0.53)
    AM_SPAWN ET_PIG, 0.5, 91.0, 2.5
    SEND WM_LBUTTONDOWN, 0
    AM_FRAMES 1
    SEND WM_LBUTTONUP, 0
    AM_IS dword [rbx + E_HEALTH], 2, e
    CHECK "an iron sword takes 8 from a pig"
    movss xmm0, [rbx + E_Z]
    mov eax, __float32__(2.55)
    movd xmm1, eax
    comiss xmm0, xmm1
    seta dl
    movzx edx, dl
    CHECK "the pig is knocked away"
    movzx eax, word [inv_main + ST_DMG]
    AM_IS eax, 1, e
    CHECK "the sword wears by one"
    AM_HEARD S_PIG_HURT
    CHECK "the pig squeals"

    ; kill pigs until one has left pork behind and the player has it
    mov esi, 8
.pig:
    AM_FRAMES 30                     ; the first half of the second is over
    mov dword [rbx + E_HEALTH], 1
    mov rcx, rbx
    mov eax, __float32__(0.5)
    movd xmm1, eax
    mov eax, __float32__(91.0)
    movd xmm2, eax
    mov eax, __float32__(2.5)
    movd xmm3, eax
    call entity_set_pos
    mov dword [rbx + E_VX], 0
    mov dword [rbx + E_VZ], 0
    mov dword [player_x], __float32__(0.5)
    mov dword [player_z], __float32__(0.5)
    AM_CLICK
    AM_FRAMES 30                     ; it falls and goes
    mov dword [player_z], __float32__(2.5)
    AM_FRAMES 40                     ; walk over what it left
    mov ecx, I_PORK_RAW
    call inv_count
    test eax, eax
    jnz .got
    call entity_clear_all
    mov dword [player_z], __float32__(0.5)
    AM_SPAWN ET_PIG, 0.5, 91.0, 2.5
    dec esi
    jnz .pig
.got:
    mov ecx, I_PORK_RAW
    call inv_count
    AM_IS eax, 0, g
    CHECK "a dead pig's pork ends up in the inventory"
    mov ecx, ET_PIG
    call am_count
    AM_IS eax, 0, e
    CHECK "and the pig is gone"

    ; a fist on a sheep
    call entity_clear_all
    mov dword [slot], 3
    mov dword [player_x], __float32__(0.5)
    mov dword [player_z], __float32__(0.5)
    mov dword [pitch], __float32__(-0.55)
    AM_SPAWN ET_SHEEP, 0.5, 91.0, 2.2
    AM_CLICK
    test dword [rbx + MOB_FLAGS], MAF_SHORN
    setnz dl
    movzx edx, dl
    mov esi, edx
    AM_IS dword [rbx + E_HEALTH], 9, e
    and edx, esi
    CHECK "a punch shears the sheep and takes 1"
    AM_FRAMES 5
    mov dword [player_z], __float32__(2.2)
    AM_FRAMES 60
    mov ecx, B_CLOTH_LGRAY
    call inv_count
    AM_IS eax, 0, g
    CHECK "the light gray cloth is picked up"
    AM_HEARD S_SHEEP_HURT
    CHECK "the sheep bleats"

    ; the player's own bow
    call entity_clear_all
    lea rcx, [inv_main + 2 * STACK_SIZE]
    mov edx, I_BOW
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    lea rcx, [inv_main + 9 * STACK_SIZE]
    mov edx, I_ARROW
    mov r8d, 5
    xor r9d, r9d
    call inv_set
    mov dword [slot], 2
    mov dword [player_x], __float32__(0.5)
    mov dword [player_z], __float32__(0.5)
    mov dword [pitch], __float32__(-0.17)
    AM_SPAWN ET_PIG, 0.5, 91.0, 5.5
    SEND WM_RBUTTONDOWN, 0
    AM_FRAMES 1
    SEND WM_RBUTTONUP, 0
    AM_FRAMES 10
    AM_IS dword [rbx + E_HEALTH], 6, e
    CHECK "an arrow from the bow takes 4"
    AM_HEARD S_ARROW_HIT
    CHECK "with a thud"

    ; a monster
    call entity_clear_all
    mov dword [slot], 0
    mov dword [player_x], __float32__(0.5)
    mov dword [player_z], __float32__(0.5)
    mov dword [pitch], __float32__(-0.2)
    AM_SPAWN ET_ZOMBIE, 0.5, 91.0, 2.5
    AM_CLICK
    AM_IS dword [rbx + E_HEALTH], 12, e
    CHECK "the sword takes 8 from a zombie"
    AM_HEARD S_MOB_HURT
    CHECK "and it is heard"
    call entity_clear_all
    PROC_END

; ---------------------------------------------------------------- monsters
TEST test_am_creeper, "audit mobs: a creeper comes, hisses and blows up in play"
test_am_creeper:
    PROC_BEGIN
    mov ecx, B_STONE
    call am_arena
    AM_SPAWN ET_CREEPER, 0.5, 91.0, 9.5
    call am_alone
    call am_window_on
    mov esi, 200
.run:
    AM_FRAMES 1
    mov ecx, ET_CREEPER
    call am_count
    test eax, eax
    jz .gone
    dec esi
    jnz .run
.gone:
    AM_FRAMES 5
    call am_window_off
    AM_IS esi, 0, g
    CHECK "it walks over and goes off"
    AM_HEARD S_FUSE
    CHECK "hissing first"
    AM_HEARD S_EXPLODE
    CHECK "with a bang"
    AM_IS dword [am_min_hp], 20, l
    CHECK "the player is hurt"
    AM_IS dword [explosion_blocks], 0, g
    CHECK "and the floor has a hole"
    call entity_clear_all
    PROC_END

TEST test_am_voices, "audit mobs: voices, the skeleton's bow and its arrows"
test_am_voices:
    PROC_BEGIN
    mov ecx, B_GRASS
    call am_arena
    AM_SPAWN ET_PIG, 3.5, 91.0, 0.5
    AM_SPAWN ET_SHEEP, -2.5, 91.0, 0.5
    AM_SPAWN ET_ZOMBIE, 0.5, 91.0, 5.5
    call am_alone
    mov dword [am_pinned], 1         ; or the blows drive him off the floor
    call am_window_on
    AM_FRAMES 1200
    call am_window_off
    AM_HEARD S_PIG_IDLE
    CHECK "the pig grunts now and then"
    AM_HEARD S_SHEEP_IDLE
    CHECK "the sheep bleats"
    AM_HEARD S_ZOMBIE_IDLE
    CHECK "the zombie groans"
    AM_IS dword [am_min_hp], 20, l
    CHECK "and it reaches the player and strikes"
    call entity_clear_all
    mov qword [am_heard], 0
    mov dword [am_min_hp], 20
    mov dword [p_invuln], 0
    AM_SPAWN ET_SKELETON, 0.5, 91.0, 8.5
    call am_alone
    call am_window_on
    AM_FRAMES 400
    call am_window_off
    AM_HEARD S_BOW
    CHECK "the bow twangs"
    AM_HEARD S_ARROW_HIT
    CHECK "the arrow hits"
    AM_IS dword [am_min_hp], 20, l
    CHECK "and hurts"
    call entity_clear_all
    PROC_END

; ---------------------------------------------------------------- eyes
; eax = pixels of a bright pure red. leaf
am_red:
    lea r8, [framebuf]
    mov ecx, SCR_W * SCR_H - 1
    xor eax, eax
.pixel:
    mov edx, [r8 + rcx * 4]
    mov r9d, edx
    shr r9d, 16
    and r9d, 255
    cmp r9d, 100
    jb .no
    cmp dh, 40
    jae .no
    cmp dl, 40
    jae .no
    inc eax
.no:
    dec ecx
    jns .pixel
    ret

TEST test_am_eyes, "audit mobs: the spider's eyes shine in the dark"
test_am_eyes:
    PROC_BEGIN
    mov ecx, B_STONE
    call am_arena
    mov dword [pitch], __float32__(-0.4)
    call render_frame
    call am_red
    mov r12d, eax                    ; without the spider
    AM_SPAWN ET_SPIDER, 0.5, 91.0, 3.0
    mov dword [rbx + E_YAW], __float32__(3.14159265)
    mov dword [rbx + E_BODYYAW], __float32__(3.14159265)
    mov dword [rbx + E_AGE], 5
    call render_frame
    call am_red
    mov esi, eax
    lea rcx, [s_red]
    mov edx, r12d
    call am_note
    lea rcx, [s_red]
    mov edx, esi
    call am_note
    mov eax, esi
    sub eax, r12d
    AM_IS eax, 20, g
    CHECK "red eyes show at night"
    call entity_clear_all
    PROC_END

; ---------------------------------------------------------------- the world
TEST test_am_saved, "audit mobs: they are saved with the world and come back"
test_am_saved:
    PROC_BEGIN
    mov dword [load_radius], 3
    call ui_close_all
    mov ecx, AM_SLOT
    call save_delete_world
    mov ecx, AM_SLOT
    call game_open_world
    mov dword [load_radius], 3
    call chunks_load_sync
    call entity_clear_all
    movss xmm1, [player_x]
    mov eax, __float32__(2.0)
    movd xmm0, eax
    addss xmm1, xmm0
    movss xmm2, [player_y]
    addss xmm2, xmm0
    movss xmm3, [player_z]
    mov ecx, ET_PIG
    call mobs_spawn
    mov dword [rax + E_HEALTH], 7
    movss xmm1, [player_x]
    mov eax, __float32__(2.0)
    movd xmm0, eax
    subss xmm1, xmm0
    movss xmm2, [player_y]
    addss xmm2, xmm0
    movss xmm3, [player_z]
    mov ecx, ET_SPIDER
    call mobs_spawn
    call game_save
    mov ecx, AM_SLOT
    call game_open_world
    mov dword [load_radius], 3
    call chunks_load_sync
    mov ecx, ET_SPIDER
    call am_count
    mov esi, eax
    mov ecx, ET_PIG
    call am_count
    add eax, esi
    AM_IS eax, 2, e
    CHECK "both are there after reopening"
    mov ecx, ET_PIG
    call am_first
    xor edx, edx
    test rax, rax
    jz .hp
    cmp dword [rax + E_HEALTH], 7
    sete dl
.hp:
    CHECK "with the health they had"

    ; walk 200 blocks off and back: they wait in their chunk
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si r14d, xmm0
    add r14d, [world_origin_z]
    lea ecx, [r12 + 200]
    mov edx, 100
    mov r8d, r14d
    call game_teleport
    call chunks_load_sync
    mov ecx, ET_PIG
    call am_count
    AM_IS eax, 0, e
    CHECK "gone with their unloaded chunk"
    mov ecx, r12d
    mov edx, 100
    mov r8d, r14d
    call game_teleport
    call chunks_load_sync
    mov ecx, ET_PIG
    call am_count
    AM_IS eax, 1, e
    CHECK "and back when it loads again"
    call save_disable
    mov ecx, AM_SLOT
    call save_delete_world
    call entity_clear_all
    PROC_END
