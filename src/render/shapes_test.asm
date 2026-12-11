; Blockcraft ASM - tests of the block shapes. Owner: P04 SHAPES.
; Rays are cast straight at shape_trace in one cell high in the air.
; Set BC_SHAPES_SHOT=1 to also draw two scenes with every shape to
; build/shapes_a.bmp and build/shapes_b.bmp.
%include "testlib.inc"

extern GetEnvironmentVariableA, CreateFileA, WriteFile, CloseHandle

%define TEST_SEED 12345
%define CX 3
%define CY 110
%define CZ 3

section .rdata align=16
abs4:         dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
f_eps:        dd 0.02
f_deg:        dd 0.01745329252
f_eye:        dd 1.62
env_shot:     db "BC_SHAPES_SHOT", 0
path_a:       db "build/shapes_a.bmp", 0
path_b:       db "build/shapes_b.bmp", 0
path_c:       db "build/shapes_c.bmp", 0
path_d:       db "build/shapes_d.bmp", 0
path_e:       db "build/shapes_e.bmp", 0
bmp_head:     db "BM"
              dd 54 + SCR_W * SCR_H * 4
              dw 0, 0
              dd 54
              dd 40, SCR_W, -SCR_H
              dw 1, 32
              dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0

; one ray: name, id, data, origin in the cell, direction, block put at the
; +z side of the cell, expected result, expected distance
%macro RAY 12
    dq %%name
    dd %2, %3
    dd __float32__(%4), __float32__(%5), __float32__(%6)
    dd __float32__(%7), __float32__(%8), __float32__(%9)
    dd %10, %11
    dd __float32__(%12), 0
    [section .rdata$zz_names rdata]
    %%name: db %1, 0
    __?SECT?__
%endmacro
%define ROW_SIZE 56

align 8
rays:
    RAY "shapes: torch post is hit", B_TORCH, 1, 0.5, 0.3, -1.0, 0.0, 0.0, 1.0, 0, 1, 1.4375
    RAY "shapes: ray passes beside the torch", B_TORCH, 1, 0.3, 0.3, -1.0, 0.0, 0.0, 1.0, 0, 0, 0.0
    RAY "shapes: ray passes above the torch", B_TORCH, 1, 0.5, 0.8, -1.0, 0.0, 0.0, 1.0, 0, 0, 0.0
    RAY "shapes: torch top seen from above", B_TORCH, 0, 0.47, 2.0, 0.47, 0.0, -1.0, 0.0, 0, 1, 1.375
    RAY "shapes: wall torch leans away from its wall", B_TORCH, 5, 0.1875, 0.5, -1.0, 0.0, 0.0, 1.0, 0, 1, 1.45
    RAY "shapes: no post in the middle of a wall torch's cell", B_TORCH, 5, 0.5, 0.5, -1.0, 0.0, 0.0, 1.0, 0, 0, 0.0
    RAY "shapes: wall torch on the +z wall", B_TORCH, 2, -1.0, 0.5, 0.8125, 1.0, 0.0, 0.0, 0, 1, 1.45
    RAY "shapes: slab lower half is solid", B_SLAB, 0, 0.5, 0.25, -1.0, 0.0, 0.0, 1.0, 0, 1, 1.0
    RAY "shapes: slab upper half is open", B_SLAB, 0, 0.5, 0.75, -1.0, 0.0, 0.0, 1.0, 0, 0, 0.0
    RAY "shapes: slab top at half height", B_SLAB, 0, 0.5, 2.0, 0.5, 0.0, -1.0, 0.0, 0, 1, 1.5
    RAY "shapes: farmland top at 15/16", B_FARMLAND, 0, 0.5, 2.0, 0.5, 0.0, -1.0, 0.0, 0, 1, 1.0625
    RAY "shapes: flower stem on the crossed planes", B_DANDELION, 0, 0.472, 0.22, -1.0, 0.0, 0.0, 1.0, 0, 1, 1.472
    RAY "shapes: ray passes over a flower", B_DANDELION, 0, 0.472, 0.95, -1.0, 0.0, 0.0, 1.0, 0, 0, 0.0
    RAY "shapes: ripe wheat on the near plane", B_CROPS, 7, 0.40625, 0.28, -1.0, 0.0, 0.0, 1.0, 0, 1, 1.25
    RAY "shapes: ray passes over young wheat", B_CROPS, 0, 0.28, 0.6, -1.0, 0.0, 0.0, 1.0, 0, 0, 0.0
    RAY "shapes: closed door fills its side", B_DOOR, 0, -1.0, 0.1, 0.5, 1.0, 0.0, 0.0, 0, 1, 1.0
    RAY "shapes: closed door leaves the cell open the other way", B_DOOR, 0, 0.5, 0.5, -1.0, 0.0, 0.0, 1.0, 0, 0, 0.0
    RAY "shapes: opened door has turned", B_DOOR, 4, 0.5, 0.1, -1.0, 0.0, 0.0, 1.0, 0, 1, 1.0
    RAY "shapes: opened door left its old side", B_DOOR, 4, -1.0, 0.1, 0.5, 1.0, 0.0, 0.0, 0, 0, 0.0
    RAY "shapes: door window is see-through", B_DOOR, 8, -1.0, 0.719, 0.281, 1.0, 0.0, 0.0, 0, 0, 0.0
    RAY "shapes: ladder rung by its wall", B_LADDER, 5, 1.0, 0.1, 0.5, -1.0, 0.0, 0.0, 0, 1, 0.9375
    RAY "shapes: ladder gap between rungs", B_LADDER, 5, 1.0, 0.22, 0.5, -1.0, 0.0, 0.0, 0, 0, 0.0
    RAY "shapes: ladder on the +z wall", B_LADDER, 2, 0.5, 0.1, -1.0, 0.0, 0.0, 1.0, 0, 1, 1.9375
    RAY "shapes: sign post", B_SIGN, 0, 0.5, 0.2, 2.0, 0.0, 0.0, -1.0, 0, 1, 1.458
    RAY "shapes: ray passes beside the sign post", B_SIGN, 0, 0.7, 0.2, 2.0, 0.0, 0.0, -1.0, 0, 0, 0.0
    RAY "shapes: sign board above the post", B_SIGN, 0, 0.7, 0.8, 2.0, 0.0, 0.0, -1.0, 0, 1, 1.46
    RAY "shapes: sign turned a quarter", B_SIGN, 4, -1.0, 0.8, 0.8, 1.0, 0.0, 0.0, 0, 1, 1.46
    RAY "shapes: turned sign is thin the other way", B_SIGN, 4, 0.8, 0.8, -1.0, 0.0, 0.0, 1.0, 0, 0, 0.0
    RAY "shapes: fire has flames low down", B_FIRE, 0, 0.5, 0.04, -1.0, 0.0, 0.0, 1.0, 0, 1, 1.03
    RAY "shapes: gear on a solid neighbour", B_GEAR, 0, 0.5, 0.5, -1.0, 0.0, 0.0, 1.0, B_STONE, 1, 1.984
    RAY "shapes: gear wheel is see-through around", B_GEAR, 0, 0.03, 0.97, -1.0, 0.0, 0.0, 1.0, B_STONE, 0, 0.0
    RAY "shapes: gear without a neighbour shows nothing", B_GEAR, 0, 0.5, 0.5, -1.0, 0.0, 0.0, 1.0, 0, 0, 0.0
rays_end:

section .bss
alignb 16
ctx:        resb RAY_CTX_SIZE + 64
boxv:       resd 6
rayv:       resd 6
written:    resd 1
envbuf:     resb 16

section .text

; a fresh world, the camera at the origin of the test cell
setup:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    mov dword [sky_darken], 0
    mov dword [target_valid], 0
    mov dword [render_crack_stage], 0
    PROC_END

; put block ecx (id | data << 8) in the test cell and ebx's neighbour (edx)
; at its +z side
place:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov ecx, CX
    mov edx, CY
    mov r8d, CZ
    mov r9d, r12d
    call world_set
    mov ecx, CX
    mov edx, CY
    mov r8d, CZ + 1
    mov r9d, r13d
    call world_set
    PROC_END

; cast the ray (origin / direction floats at rcx) at block edx, data r8d;
; eax = result of shape_trace
cast:
    PROC_BEGIN
    mov rsi, rcx
    mov dword [ctx + R_CX], CX
    mov dword [ctx + R_CY], CY
    mov dword [ctx + R_CZ], CZ
    mov [ctx + R_ID], edx
    mov [ctx + R_DATAV], r8d
    mov dword [ctx + R_LIGHT], 0xF0
    mov dword [ctx + R_TIN], 0
    mov dword [ctx + R_TOUT], __float32__(100.0)
    mov eax, CX
    sub eax, [world_origin_x]
    cvtsi2ss xmm0, eax
    addss xmm0, [rsi]
    movss [cam_x], xmm0
    mov eax, CY
    cvtsi2ss xmm0, eax
    addss xmm0, [rsi + 4]
    movss [cam_y], xmm0
    mov eax, CZ
    sub eax, [world_origin_z]
    cvtsi2ss xmm0, eax
    addss xmm0, [rsi + 8]
    movss [cam_z], xmm0
    mov eax, [rsi + 12]
    mov [ctx + R_DX], eax
    mov eax, [rsi + 16]
    mov [ctx + R_DY], eax
    mov eax, [rsi + 20]
    mov [ctx + R_DZ], eax
    lea rcx, [ctx]
    call shape_trace
    PROC_END

TEST test_rays, "shapes: rays against every shape"
test_rays:
    PROC_BEGIN
    call setup
    lea rbx, [rays]
.next:
    mov ecx, [rbx + 8]
    mov eax, [rbx + 12]
    shl eax, 8
    or ecx, eax
    mov edx, [rbx + 40]
    call place
    lea rcx, [rbx + 16]
    mov edx, [rbx + 8]
    mov r8d, [rbx + 12]
    call cast
    mov edi, eax
    xor edx, edx
    cmp edi, [rbx + 44]
    jne .report
    mov edx, 1
    test edi, edi
    jz .report
    movss xmm0, [ctx + R_HIT_T]
    subss xmm0, [rbx + 48]
    andps xmm0, [abs4]
    xor edx, edx
    comiss xmm0, [f_eps]
    setbe dl
.report:
    mov rcx, [rbx]
    call t_check
    add rbx, ROW_SIZE
    lea rax, [rays_end]
    cmp rbx, rax
    jb .next
    PROC_END

; locals: ray 0..23
%macro SETRAY 6
    mov dword LV(0), __float32__(%1)
    mov dword LV(4), __float32__(%2)
    mov dword LV(8), __float32__(%3)
    mov dword LV(12), __float32__(%4)
    mov dword LV(16), __float32__(%5)
    mov dword LV(20), __float32__(%6)
%endmacro
; eax = colour of the ray of LV(0) at block %1 data %2, -1 for a miss
%macro CAST 2
    lea rcx, LV(0)
    mov edx, %1
    mov r8d, %2
    call cast
    test eax, eax
    mov eax, -1
    jz %%miss
    mov eax, [ctx + R_HIT_COL]
%%miss:
%endmacro
%macro TARGET 1
    mov dword [target_valid], %1
    mov dword [target_x], CX
    mov dword [target_y], CY
    mov dword [target_z], CZ
%endmacro

TEST test_target, "shapes: selection box and cracks on the targeted shape"
test_target:
    PROC_BEGIN 48
    call setup
    mov ecx, B_SLAB
    xor edx, edx
    call place
    ; just under the top front edge of the slab
    SETRAY 0.3, 0.497, -1.0, 0.0, 0.0, 1.0
    CAST B_SLAB, 0
    mov ebx, eax
    TARGET 1
    CAST B_SLAB, 0
    xor edx, edx
    cmp eax, ebx
    setne dl
    CHECK "shapes: the targeted slab has a line along its edge"
    ; a texel in the middle of the front face that cracks early
    SETRAY 0.46875, 0.45, -1.0, 0.0, 0.0, 1.0
    TARGET 0
    CAST B_SLAB, 0
    mov ebx, eax
    TARGET 1
    CAST B_SLAB, 0
    xor edx, edx
    cmp eax, ebx
    sete dl
    CHECK "shapes: no line in the middle of a face"
    mov dword [render_crack_stage], 10
    CAST B_SLAB, 0
    xor edx, edx
    cmp eax, -1
    je .no_crack
    cmp eax, ebx
    setne dl
.no_crack:
    CHECK "shapes: cracks darken the targeted shape"
    TARGET 0
    CAST B_SLAB, 0
    xor edx, edx
    cmp eax, ebx
    sete dl
    CHECK "shapes: cracks stay off other blocks"
    mov dword [render_crack_stage], 0
    ; the torch's box is wider than its post: its edge is drawn in the air
    mov ecx, B_TORCH
    xor edx, edx
    call place
    SETRAY 0.403, 0.3, -1.0, 0.0, 0.0, 1.0
    CAST B_TORCH, 0
    mov ebx, eax
    TARGET 1
    CAST B_TORCH, 0
    xor edx, edx
    cmp ebx, -1
    jne .no_edge
    cmp eax, -1
    setne dl
.no_edge:
    CHECK "shapes: the targeted torch shows its box"
    TARGET 0
    PROC_END

; locals: sign rows 0..63 and the ray at 64
TEST test_sign, "shapes: text on a standing sign"
test_sign:
    PROC_BEGIN 112
    call setup
    mov ecx, CX
    mov edx, CY
    mov r8d, CZ
    mov r9d, B_SIGN
    call set_block
    ; four lines of fifteen H
    xor ecx, ecx
.fill:
    mov al, 'H'
    mov edx, ecx
    and edx, 15
    cmp edx, 15
    jne .char
    xor eax, eax
.char:
    mov LV(0 + rcx), al
    inc ecx
    cmp ecx, 64
    jb .fill
    mov ecx, CX
    mov edx, CY
    mov r8d, CZ
    lea r9, LV(0)
    call tileents_sign_set
    mov edx, eax
    CHECK "shapes: the sign took its text"
    ; the left stroke of the first H, then the gap inside it
    mov dword LV(64), __float32__(0.055)
    mov dword LV(68), __float32__(0.97)
    mov dword LV(72), __float32__(2.0)
    mov dword LV(76), 0
    mov dword LV(80), 0
    mov dword LV(84), __float32__(-1.0)
    lea rcx, LV(64)
    mov edx, B_SIGN
    xor r8d, r8d
    call cast
    mov eax, [ctx + R_HIT_COL]
    shr eax, 16
    xor edx, edx
    cmp eax, 0x30
    setb dl
    CHECK "shapes: sign text is drawn dark"
    mov dword LV(64), __float32__(0.075)
    lea rcx, LV(64)
    mov edx, B_SIGN
    xor r8d, r8d
    call cast
    mov eax, [ctx + R_HIT_COL]
    shr eax, 16
    xor edx, edx
    cmp eax, 0x38
    seta dl
    CHECK "shapes: the board shows between the strokes"
    PROC_END

; eax = 1 if the float at [rcx] is within 0.001 of xmm0
near_f:
    movss xmm1, [rcx]
    subss xmm1, xmm0
    andps xmm1, [abs4]
    xor eax, eax
    comiss xmm1, [f_eps]
    setbe al
    ret

%macro BOX_Y1 3                          ; id, data, expected max y
    mov ecx, %1
    mov edx, %2
    lea r8, [boxv]
    call shapes_box
    lea rcx, [boxv + 16]
    mov eax, __float32__(%3)
    movd xmm0, eax
    call near_f
    and ebx, eax
%endmacro

TEST test_boxes, "shapes: selection boxes and aiming at them"
test_boxes:
    PROC_BEGIN
    mov ebx, 1
    BOX_Y1 B_SLAB, 0, 0.5
    BOX_Y1 B_FARMLAND, 3, 0.9375
    BOX_Y1 B_TORCH, 1, 0.625
    BOX_Y1 B_CROPS, 7, 0.25
    BOX_Y1 B_DANDELION, 0, 0.6
    BOX_Y1 B_MUSH_RED, 0, 0.4
    BOX_Y1 B_SAPLING, 0, 0.8
    mov edx, ebx
    CHECK "shapes: box heights"
    mov ecx, B_STONE
    xor edx, edx
    lea r8, [boxv]
    call shapes_box
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "shapes: a cube's box is the whole cell"
    mov ecx, B_DOOR                      ; side 3, open: turns to side 0
    mov edx, 7
    lea r8, [boxv]
    call shapes_box
    lea rcx, [boxv + 12]
    mov eax, __float32__(0.1875)
    movd xmm0, eax
    call near_f
    mov edx, eax
    CHECK "shapes: an open door's box turns with it"
    ; down onto a torch
    mov dword [rayv], __float32__(0.5)
    mov dword [rayv + 4], __float32__(2.0)
    mov dword [rayv + 8], __float32__(0.5)
    mov dword [rayv + 12], 0
    mov dword [rayv + 16], __float32__(-1.0)
    mov dword [rayv + 20], 0
    lea rcx, [rayv]
    mov edx, B_TORCH
    mov r8d, 1
    call shapes_ray_box
    xor ecx, ecx
    cmp eax, 1
    jne .torch_done
    cmp edx, 1
    jne .torch_done
    movss xmm1, xmm0
    subss xmm1, [f_eye]                  ; 1.375 - 1.62
    andps xmm1, [abs4]
    mov eax, __float32__(0.3)
    movd xmm2, eax
    comiss xmm1, xmm2
    setb cl
.torch_done:
    mov edx, ecx
    CHECK "shapes: aiming at a torch from above enters its top"
    ; past the torch
    mov dword [rayv], __float32__(0.2)
    lea rcx, [rayv]
    mov edx, B_TORCH
    mov r8d, 1
    call shapes_ray_box
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "shapes: aiming beside a torch misses it"
    PROC_END

; ---------------------------------------------------------------- pictures
; scene table: x, y, z, id | data << 8 (absolute blocks); 0x7FFF ends
%macro AT 4
    dd %1, %2, %3, (%4)
%endmacro
%define D(id, data) ((id) | ((data) << 8))

section .rdata align=4
scene_a:                                 ; things on the ground
    AT -6, 101, 3, B_DANDELION
    AT -5, 101, 3, B_ROSE
    AT -5, 101, 4, B_SAPLING
    AT -4, 101, 3, B_MUSH_BROWN
    AT -4, 101, 4, B_MUSH_RED
    AT -3, 101, 3, D(B_TORCH, 1)
    AT -2, 101, 3, B_SLAB
    AT -1, 101, 3, D(B_FARMLAND, 7)
    AT -1, 102, 3, D(B_CROPS, 7)
    AT 0, 101, 4, D(B_DOOR, 1)
    AT 0, 102, 4, D(B_DOOR, 9)
    AT 1, 101, 4, D(B_DOOR, 5)
    AT 1, 102, 4, D(B_DOOR, 13)
    AT 2, 101, 3, D(B_SIGN, 8)
    AT 3, 101, 4, B_FIRE
    AT 4, 101, 3, D(B_SIGN, 10)
    AT 5, 101, 3, B_FARMLAND
    AT 6, 101, 3, B_SLAB
    AT 6, 101, 4, B_DOUBLE_SLAB
    dd 0x7FFF
scene_b:                                 ; things on walls, wheat stages
    AT -5, 101, 6, D(B_LADDER, 2)
    AT -5, 102, 6, D(B_LADDER, 2)
    AT -5, 103, 6, D(B_LADDER, 2)
    AT -3, 103, 6, D(B_TORCH, 2)
    AT -1, 103, 6, B_GEAR
    AT 0, 103, 6, B_GEAR
    AT 3, 101, 5, B_STONE
    AT 3, 102, 5, B_STONE
    AT 2, 102, 5, D(B_TORCH, 4)
    AT 4, 102, 5, D(B_TORCH, 5)
    AT 5, 101, 6, D(B_LADDER, 2)
    AT -4, 101, 3, D(B_FARMLAND, 7)
    AT -3, 101, 3, D(B_FARMLAND, 7)
    AT -2, 101, 3, D(B_FARMLAND, 7)
    AT -1, 101, 3, D(B_FARMLAND, 7)
    AT 0, 101, 3, B_FARMLAND
    AT 1, 101, 3, B_FARMLAND
    AT 2, 101, 3, B_FARMLAND
    AT 3, 101, 3, B_FARMLAND
    AT -4, 102, 3, D(B_CROPS, 0)
    AT -3, 102, 3, D(B_CROPS, 1)
    AT -2, 102, 3, D(B_CROPS, 2)
    AT -1, 102, 3, D(B_CROPS, 3)
    AT 0, 102, 3, D(B_CROPS, 4)
    AT 1, 102, 3, D(B_CROPS, 5)
    AT 2, 102, 3, D(B_CROPS, 6)
    AT 3, 102, 3, D(B_CROPS, 7)
    dd 0x7FFF
sign_rows:
    db "BLOCKCRAFT", 0, 0, 0, 0, 0, 0
    db "shapes by", 0, 0, 0, 0, 0, 0, 0
    db "P04", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    db "123456789012345", 0

section .text

; a stone floor and back wall high in the air, then the blocks of table rcx
build:
    PROC_BEGIN
    mov rsi, rcx
    mov ebx, -9
.fx:
    mov edi, -2
.fz:
    mov ecx, ebx
    mov edx, 100
    mov r8d, edi
    mov r9d, B_STONE
    call set_block
    inc edi
    cmp edi, 8
    jl .fz
    mov edi, 101
.fy:
    mov ecx, ebx
    mov edx, edi
    mov r8d, 7
    mov r9d, B_COBBLE
    call set_block
    inc edi
    cmp edi, 106
    jl .fy
    inc ebx
    cmp ebx, 10
    jl .fx
.block:
    cmp dword [rsi], 0x7FFF
    je .done
    mov ecx, [rsi]
    mov edx, [rsi + 4]
    mov r8d, [rsi + 8]
    mov r9d, [rsi + 12]
    call world_set
    add rsi, 16
    jmp .block
.done:
    PROC_END

; draw the view of camera rdx (block x, block z, eye height, pitch) to the
; file rcx
shoot:
    PROC_BEGIN 32
    mov rbx, rcx
    mov rsi, rdx
    mov ecx, [rsi]
    cvttss2si edx, dword [rsi + 8]
    mov r8d, [rsi + 4]
    call game_teleport
    call chunks_load_sync
    movss xmm0, [rsi + 8]
    subss xmm0, [f_eye]
    movss [player_y], xmm0
    mov dword [yaw], 0
    mov eax, [rsi + 12]
    mov [pitch], eax
    call render_frame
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
    lea r9, [written]
    mov qword [rsp + 32], 0
    call WriteFile
    mov rcx, rbx
    lea rdx, [framebuf]
    mov r8d, SCR_W * SCR_H * 4
    lea r9, [written]
    mov qword [rsp + 32], 0
    call WriteFile
    mov rcx, rbx
    call CloseHandle
.done:
    PROC_END

; target block (ecx, edx, r8d) with cracks of stage r9d; stage 0 = no target
aim:
    mov [target_x], ecx
    mov [target_y], edx
    mov [target_z], r8d
    mov [render_crack_stage], r9d
    xor eax, eax
    test r9d, r9d
    setnz al
    mov [target_valid], eax
    ret

%macro AIM 4
    mov ecx, %1
    mov edx, %2
    mov r8d, %3
    mov r9d, %4
    call aim
%endmacro
%macro SHOOT 2
    lea rcx, [%1]
    lea rdx, [%2]
    call shoot
%endmacro

section .rdata align=4
cam_a:      dd 0, -3, __float32__(104.2), __float32__(-0.42)
cam_b:      dd 0, -3, __float32__(104.2), __float32__(-0.3)
cam_sign:   dd 2, 1, __float32__(102.3), __float32__(-0.45)
cam_door:   dd 0, 1, __float32__(102.7), __float32__(-0.25)
cam_torch:  dd -3, 1, __float32__(102.4), __float32__(-0.7)

section .text

TEST test_pictures, "shapes: scenes with every shape render"
test_pictures:
    PROC_BEGIN
    lea rcx, [env_shot]
    lea rdx, [envbuf]
    mov r8d, 15
    call GetEnvironmentVariableA
    test eax, eax
    jz .done
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    mov dword [sky_darken], 0
    lea rcx, [scene_a]
    call build
    mov ecx, 2
    mov edx, 101
    mov r8d, 3
    lea r9, [sign_rows]
    call tileents_sign_set
    mov ecx, 4
    mov edx, 101
    mov r8d, 3
    lea r9, [sign_rows]
    call tileents_sign_set
    ; the slab on the left is targeted and half broken
    AIM -2, 101, 3, 6
    SHOOT path_a, cam_a
    AIM 2, 101, 3, 1
    SHOOT path_c, cam_sign
    AIM 0, 101, 4, 7
    SHOOT path_d, cam_door
    AIM -3, 101, 3, 1
    SHOOT path_e, cam_torch
    AIM 0, 0, 0, 0
    mov ecx, TEST_SEED
    mov edx, 3
    call t_world
    mov dword [sky_darken], 0
    lea rcx, [scene_b]
    call build
    SHOOT path_b, cam_b
    mov edx, 1
    CHECK "shapes: scene pictures written"
.done:
    PROC_END
