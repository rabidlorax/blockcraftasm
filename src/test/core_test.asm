; Blockcraft ASM - the v1 gameplay checks, ported to the streamed world.
; Owner: ARCH. Packages that change these behaviours update or replace the
; matching check in THEIR test file and ask ARCH to retire the one here.
%include "testlib.inc"

%define TEST_SEED  12345
%define AIR_Y      90                    ; floor of the test arena

section .bss
counts:     resd 256

section .text

; a flat stone floor at AIR_Y with air above, x and z in -20..20
build_arena:
    PROC_BEGIN
    mov r13d, -20
.z:
    mov r12d, -20
.x:
    mov r14d, AIR_Y
.y:
    xor r9d, r9d
    cmp r14d, AIR_Y
    jne .set
    mov r9d, B_STONE
.set:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    call world_set_raw
    inc r14d
    cmp r14d, WORLD_H
    jb .y
    inc r12d
    cmp r12d, 20
    jle .x
    inc r13d
    cmp r13d, 20
    jle .z
    mov ecx, -20
    mov edx, -20
    mov r8d, 21
    mov r9d, 21
    call light_relight_area
    PROC_END

; census of every loaded chunk into counts[id]
census:
    PROC_BEGIN
    lea rdi, [counts]
    xor eax, eax
    mov ecx, 256
    rep stosd
    lea rbx, [chunk_slots]
    xor r15d, r15d
.slot:
    cmp dword [rbx + CS_STATE], CSS_READY
    jne .next_slot
    mov r12d, [rbx + CS_CX]
    shl r12d, CHUNK_BITS
    mov r13d, [rbx + CS_CZ]
    shl r13d, CHUNK_BITS
    xor esi, esi                     ; y << 8 | z << 4 | x
.cell:
    mov ecx, esi
    and ecx, 15
    add ecx, r12d
    mov r8d, esi
    shr r8d, 4
    and r8d, 15
    add r8d, r13d
    mov edx, esi
    shr edx, 8
    WINDEX eax, ecx, edx, r8d, r9d
    lea rcx, [world_blocks]
    movzx eax, byte [rcx + rax]
    lea rcx, [counts]
    inc dword [rcx + rax * 4]
    inc esi
    cmp esi, CHUNK_CELLS
    jb .cell
.next_slot:
    add rbx, CSLOT_SIZE
    inc r15d
    cmp r15d, WCHUNKS * WCHUNKS
    jb .slot
    PROC_END

TEST test_terrain, "core: terrain, spawn and gravity"
test_terrain:
    PROC_BEGIN 16
    mov ecx, TEST_SEED
    mov edx, 5
    call t_world
    call census
    ; bedrock covers the floor of every loaded chunk (11 x 11 chunks)
    xor edx, edx
    lea rax, [counts]
    cmp dword [rax + B_BEDROCK * 4], 11 * 11 * 256
    setae dl
    CHECK "bedrock covers the whole floor"
    lea rax, [counts]
    xor edx, edx
    cmp dword [rax + B_GRASS * 4], 2000
    jl .terrain_done
    cmp dword [rax + B_LOG * 4], 100
    jl .terrain_done
    cmp dword [rax + B_WATER * 4], 300
    jl .terrain_done
    cmp dword [rax + B_COAL_ORE * 4], 300
    jl .terrain_done
    mov edx, 1
.terrain_done:
    CHECK "terrain has grass, trees, water and ore"
    lea rcx, [player_x]
    mov eax, __float32__(0.3)
    movd xmm1, eax
    mov eax, __float32__(1.8)
    movd xmm2, eax
    call phys_box_collides
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "spawn point is not inside a block"
    RUN 120
    lea rcx, [player_x]
    mov eax, __float32__(0.3)
    movd xmm1, eax
    mov eax, __float32__(1.8)
    movd xmm2, eax
    call phys_box_collides
    xor edx, edx
    test eax, eax
    jnz .land_done
    cmp dword [on_ground], 1
    sete dl
.land_done:
    CHECK "gravity settles the player on the ground"
    PROC_END

TEST test_moves, "core: walking, walls, jumping"
test_moves:
    PROC_BEGIN 16
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    mov ecx, 0
    mov edx, AIR_Y + 1
    xor r8d, r8d
    call game_teleport                ; origin (0, 0): relative = absolute
    call chunks_load_sync
    call build_arena
    STAND -9.5, 91.001, 0.5, 1.5707964, 0.0      ; facing +x
    RUN 30
    mov eax, [player_x]
    mov LV(0), eax
    SEND WM_KEYDOWN, 'W'
    RUN 60
    SEND WM_KEYUP, 'W'
    RUN 30
    movss xmm0, [player_x]
    subss xmm0, LV(0)
    IN_RANGE 3.8, 4.8
    CHECK "W walks about 4.3 blocks in one second"

    mov ebx, -2
.wall_z:
    SET_BLOCK -2, 91, ebx, B_BRICK
    SET_BLOCK -2, 92, ebx, B_BRICK
    SET_BLOCK -2, 93, ebx, B_BRICK
    inc ebx
    cmp ebx, 2
    jle .wall_z
    SEND WM_KEYDOWN, 'W'
    RUN 180
    SEND WM_KEYUP, 'W'
    movss xmm0, [player_x]
    IN_RANGE -2.5, -2.299
    CHECK "a wall stops the player"

    STAND -9.5, 91.001, 5.5, 1.5707964, 0.0
    RUN 30
    mov eax, [player_y]
    mov LV(0), eax
    mov LV(4), eax
    SEND WM_KEYDOWN, VK_SPACE
    xor ebx, ebx
.jump:
    cmp ebx, 6
    jne .jump_step
    SEND WM_KEYUP, VK_SPACE
.jump_step:
    RUN 1
    movss xmm0, LV(4)
    maxss xmm0, [player_y]
    movss LV(4), xmm0
    inc ebx
    cmp ebx, 90
    jb .jump
    movss xmm0, LV(4)
    subss xmm0, LV(0)
    IN_RANGE 1.10, 1.45
    and edx, [on_ground]
    CHECK "jump rises a bit over one block and lands"

    STAND -9.5, 91.001, 5.5, 0.0, 0.0
    mov ecx, 100
    mov edx, 100
    call apply_mouse
    xor edx, edx
    xorps xmm1, xmm1
    movss xmm0, [yaw]
    comiss xmm0, xmm1
    jae .mouse_done
    movss xmm0, [pitch]
    comiss xmm0, xmm1
    jae .mouse_done
    mov edx, 1
.mouse_done:
    CHECK "mouse right turns right, mouse down looks down"
    STAND -9.5, 91.001, 5.5, 0.0, 0.0
    RUN 10
    SEND WM_KEYDOWN, 'D'
    RUN 60
    SEND WM_KEYUP, 'D'
    movss xmm0, [player_x]
    mov eax, __float32__(-13.0)
    movd xmm1, eax
    xor edx, edx
    comiss xmm0, xmm1
    setb dl
    CHECK "D strafes towards the right of the screen"

    PROC_END

TEST test_blocks, "core: aiming, breaking, placing"
test_blocks:
    PROC_BEGIN 16
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    xor ecx, ecx
    mov edx, AIR_Y + 1
    xor r8d, r8d
    call game_teleport
    call chunks_load_sync
    call build_arena
    SET_BLOCK -7, 92, 10, B_STONE
    STAND -9.5, 91.001, 10.5, 1.5707964, 0.0
    RUN 20
    xor edx, edx
    cmp dword [target_valid], 1
    jne .aim_done
    cmp dword [target_x], -7
    jne .aim_done
    cmp dword [target_y], 92
    jne .aim_done
    cmp dword [target_z], 10
    jne .aim_done
    cmp dword [target_face], 4       ; its -x face
    jne .aim_done
    mov edx, 1
.aim_done:
    CHECK "aiming finds the block ahead and its face"
    call do_break                    ; the timed click is interact_test's
    BLOCK_IS -7, 92, 10, B_AIR
    CHECK "the aimed block can be broken"

    SET_BLOCK -7, 92, 10, B_STONE
    lea rcx, [inv_main + 4 * STACK_SIZE]
    mov edx, B_PLANKS                ; planks in hotbar slot 5
    mov r8d, 64
    xor r9d, r9d
    call inv_set
    SEND WM_KEYDOWN, '5'
    SEND WM_KEYUP, '5'
    RUN 30
    SEND WM_RBUTTONDOWN, 0
    RUN 1
    SEND WM_RBUTTONUP, 0
    BLOCK_IS -8, 92, 10, B_PLANKS
    CHECK "right click places the selected block"

    STAND -9.5, 91.001, 15.5, 1.5707964, -1.55   ; looking at own feet
    RUN 30
    SEND WM_RBUTTONDOWN, 0
    RUN 1
    SEND WM_RBUTTONUP, 0
    BLOCK_IS -10, 91, 15, B_AIR
    cmp dword [target_valid], 1
    je .inside_done
    xor edx, edx
.inside_done:
    CHECK "cannot place a block inside yourself"

    mov dword [target_valid], 1
    mov dword [target_x], 5
    mov dword [target_y], 0
    mov dword [target_z], 5
    call do_break
    BLOCK_IS 5, 0, 5, B_BEDROCK
    CHECK "bedrock cannot be broken"

    mov dword [slot], 0
    SEND WM_MOUSEWHEEL, 0xFF880000   ; one notch down
    xor edx, edx
    cmp dword [slot], 1
    sete dl
    CHECK "mouse wheel changes the slot"
    PROC_END

TEST test_render, "core: renderer"
test_render:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 4
    call t_world
    call render_frame
    lea rsi, [framebuf]
    mov eax, [rsi]
    xor ecx, ecx
    xor ebx, ebx
.differs:
    cmp [rsi + rcx * 4], eax
    je .same
    inc ebx
.same:
    inc ecx
    cmp ecx, SCR_W * SCR_H
    jb .differs
    xor edx, edx
    cmp ebx, SCR_W * SCR_H / 4
    setg dl
    CHECK "renderer draws a varied picture"
    ; the depth buffer holds near distances where the world is drawn
    lea rsi, [zbuf]
    mov eax, [rsi + (SCR_H - 20) * SCR_W * 4 + SCR_W * 2]
    movd xmm0, eax
    IN_RANGE 0.1, 200.0
    CHECK "depth buffer holds the distance of the ground"
    PROC_END
