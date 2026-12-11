; Blockcraft ASM - tests of the block tile atlas. Owner: P05 ART-BLOCKS.
; Set BC_ATLAS=<file> to also write the raw atlas (256 tiles x 256 dwords)
; there, for looking at the art outside the game.
%include "testlib.inc"

extern GetEnvironmentVariableA, CreateFileA, WriteFile, CloseHandle

%define LAST_BLOCK_TILE  89             ; tiles 1..89 are all in use

section .rdata
env_atlas:      db "BC_ATLAS", 0
; tiles with transparent texels; every other tile 1..89 is fully opaque
seethru:        db T_SAPLING, T_LEAVES, T_GLASS, T_DANDELION, T_ROSE
                db T_MUSH_BROWN, T_MUSH_RED, T_TORCH, T_FIRE, T_GEAR
%assign s 0
%rep 8
                db T_CROPS + s
    %assign s s + 1
%endrep
                db T_DOOR_TOP, T_LADDER
SEETHRU_COUNT   equ $ - seethru
; tiles that must change when the animation steps
moving:         db T_WATER, T_LAVA, T_FIRE, T_GEAR, T_WATER_FLOW, T_LAVA_FLOW
MOVING_COUNT    equ $ - moving

section .bss
path:           resb 260
before:         resd MOVING_COUNT + 1
flow_start:     resd 1

section .text

; eax = how many texels of tile ecx are not transparent. leaf
count_texels:
    shl ecx, 10
    lea rdx, [tiles]
    add rdx, rcx
    xor eax, eax
    mov ecx, 256
.texel:
    cmp dword [rdx], 0
    je .next
    inc eax
.next:
    add rdx, 4
    dec ecx
    jnz .texel
    ret

; eax = hash of tile ecx. leaf
tile_hash:
    shl ecx, 10
    lea rdx, [tiles]
    add rdx, rcx
    xor eax, eax
    mov ecx, 256
.texel:
    imul eax, eax, 31
    add eax, [rdx]
    add rdx, 4
    dec ecx
    jnz .texel
    ret

; eax = 1 if tile ecx is listed as see-through. leaf
is_seethru:
    lea rdx, [seethru]
    mov r8d, SEETHRU_COUNT
    xor eax, eax
.next:
    cmp [rdx], cl
    je .yes
    inc rdx
    dec r8d
    jnz .next
    ret
.yes:
    mov eax, 1
    ret

painted_test:
    PROC_BEGIN
    ; every block tile has art, opaque ones everywhere, the others partly
    xor r12d, r12d                   ; empty tiles
    xor r13d, r13d                   ; opaque tiles with a hole
    xor r14d, r14d                   ; see-through tiles without a hole
    mov ebx, 1
.tile:
    mov ecx, ebx
    call count_texels
    mov esi, eax
    test eax, eax
    jnz .some
    inc r12d
.some:
    mov ecx, ebx
    call is_seethru
    test eax, eax
    jz .opaque
    cmp esi, 256
    jb .next
    inc r14d
    jmp .next
.opaque:
    cmp esi, 256
    je .next
    inc r13d
.next:
    inc ebx
    cmp ebx, LAST_BLOCK_TILE
    jbe .tile
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "tiles 1..89 are all painted"
    xor edx, edx
    test r13d, r13d
    setz dl
    CHECK "solid tiles have no holes"
    xor edx, edx
    test r14d, r14d
    setz dl
    CHECK "see-through tiles have see-through texels"

    ; every registered block: art on each face, and no holes in an opaque cube
    xor r12d, r12d
    mov ebx, 1
.block:
    lea rax, [blk_flags]
    mov r15d, [rax + rbx * 4]
    xor esi, esi                     ; face
.face:
    lea rax, [blk_tiles]
    lea rax, [rax + rbx * 4]
    movzx edi, byte [rax + rsi]
    mov ecx, edi
    call count_texels
    test eax, eax
    jz .bad
    test r15d, BF_OPAQUE
    jz .face_ok
    cmp eax, 256
    je .face_ok
.bad:
    inc r12d
.face_ok:
    inc esi
    cmp esi, 4
    jb .face
    inc ebx
    cmp ebx, NUM_BLOCKS
    jb .block
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "every block face has art, opaque cubes are solid"
    PROC_END
TEST painted_test, "textures: every tile painted"

cracks_test:
    PROC_BEGIN
    xor r12d, r12d                   ; texels that heal from one stage to the next
    lea rsi, [tiles + T_CRACK * 1024]
    mov ecx, 9 * 256
.texel:
    cmp dword [rsi], 0
    je .next
    cmp dword [rsi + 1024], 0
    jne .next
    inc r12d
.next:
    add rsi, 4
    dec ecx
    jnz .texel
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "a crack never closes in a later stage"
    mov ecx, T_CRACK
    call count_texels
    mov ebx, eax
    mov ecx, T_CRACK + 9
    call count_texels
    xor edx, edx
    test ebx, ebx
    jz .report
    lea ecx, [rbx * 4]
    cmp eax, ecx
    jb .report
    cmp eax, 160
    setb dl
.report:
    CHECK "stage 9 is far more cracked than stage 0, still see-through"

    ; particle sheets: all four frames of all six
    xor r12d, r12d                   ; empty frames
    mov ebx, T_PARTICLES * 4         ; sheet * 4 + frame
.frame:
    mov eax, ebx
    shr eax, 2
    shl eax, 8                       ; first texel of the sheet
    mov ecx, ebx
    and ecx, 1
    shl ecx, 3
    add eax, ecx
    mov ecx, ebx
    and ecx, 2
    shl ecx, 6
    add eax, ecx
    lea rsi, [tiles]
    lea rsi, [rsi + rax * 4]
    xor edi, edi
    xor ecx, ecx
.pixel:
    mov eax, ecx
    shr eax, 3
    shl eax, 4
    mov edx, ecx
    and edx, 7
    add eax, edx
    or edi, [rsi + rax * 4]
    inc ecx
    cmp ecx, 64
    jb .pixel
    test edi, edi
    jnz .framed
    inc r12d
.framed:
    inc ebx
    cmp ebx, (T_PARTICLES + 6) * 4
    jb .frame
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "particle sheets have four frames each"

    ; the sixteen cloths differ
    xor r12d, r12d
    mov ebx, T_CLOTH
.a:
    mov ecx, ebx
    call tile_hash
    mov esi, eax
    lea edi, [rbx + 1]
.b:
    cmp edi, T_CLOTH + 16
    jae .a_done
    mov ecx, edi
    call tile_hash
    cmp eax, esi
    jne .differ
    inc r12d
.differ:
    inc edi
    jmp .b
.a_done:
    inc ebx
    cmp ebx, T_CLOTH + 15
    jb .a
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "sixteen different cloths"
    PROC_END
TEST cracks_test, "textures: cracks, particles, cloth"

anim_test:
    PROC_BEGIN
    call textures_init
    xor ebx, ebx
.save:
    lea rax, [moving]
    movzx ecx, byte [rax + rbx]
    call tile_hash
    lea rcx, [before]
    mov [rcx + rbx * 4], eax
    inc ebx
    cmp ebx, MOVING_COUNT
    jb .save
    mov ecx, T_STONE
    call tile_hash
    mov [before + MOVING_COUNT * 4], eax
    mov ecx, T_WATER_FLOW
    call tile_hash
    mov [flow_start], eax

    call textures_animate
    mov ecx, T_WATER_FLOW
    call tile_hash
    xor edx, edx
    cmp eax, [flow_start]
    setne dl
    CHECK "flowing water moves every tick"
    mov ebx, 31                      ; 32 frames, one a tick
.loop:
    call textures_animate
    dec ebx
    jnz .loop
    mov ecx, T_WATER_FLOW
    call tile_hash
    xor edx, edx
    cmp eax, [flow_start]
    sete dl
    CHECK "flowing water repeats after its 32 frames"
    call textures_init

    mov ebx, 6
.run:
    call textures_animate
    dec ebx
    jnz .run
    xor r12d, r12d                   ; tiles that stayed put
    xor ebx, ebx
.compare:
    lea rax, [moving]
    movzx ecx, byte [rax + rbx]
    call tile_hash
    lea rcx, [before]
    cmp eax, [rcx + rbx * 4]
    jne .moved
    inc r12d
.moved:
    inc ebx
    cmp ebx, MOVING_COUNT
    jb .compare
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "water, lava, fire and gear move"
    mov ecx, T_STONE
    call tile_hash
    xor edx, edx
    cmp eax, [before + MOVING_COUNT * 4]
    sete dl
    CHECK "still tiles stay still"
    ; flames: a hot base under clear air, whatever the frame
    mov ecx, T_FIRE
    call count_texels
    xor edx, edx
    cmp eax, 80
    jb .fire_done
    cmp eax, 230
    setbe dl
.fire_done:
    CHECK "flames fill part of their tile"
    call textures_init
    PROC_END
TEST anim_test, "textures: animation"

dump_test:
    PROC_BEGIN 16
    lea rcx, [env_atlas]
    lea rdx, [path]
    mov r8d, 259
    call GetEnvironmentVariableA
    test eax, eax
    jz .done
    cmp eax, 259
    jae .done
    lea rcx, [path]
    mov edx, 0x40000000              ; GENERIC_WRITE
    xor r8d, r8d
    xor r9d, r9d
    mov qword [rsp + 32], 2          ; CREATE_ALWAYS
    mov qword [rsp + 40], 0x80
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .done
    mov rbx, rax
    mov rcx, rax
    lea rdx, [tiles]
    mov r8d, NUM_TILES * 1024
    lea r9, LV(0)
    mov qword [rsp + 32], 0
    call WriteFile
    mov rcx, rbx
    call CloseHandle
.done:
    PROC_END
TEST dump_test, "textures: atlas dump"
