; Blockcraft ASM - tests of the entity renderer and the particles. Owner: P17.
; With the environment variable BC_ENT_SHEET set, the sheet test also writes
; review pictures to build\ent_*.bmp.
%include "testlib.inc"
%include "art/models.inc"
%include "entity/entdata.inc"
%include "entity/tntdata.inc"
%include "render/entrender.inc"

extern GetEnvironmentVariableA, CreateFileA, WriteFile, CloseHandle

; particle record fields read here (render/particles.asm)
%define PR_X         0
%define PR_Y         4
%define PR_Z         8
%define PR_KIND      56
%define PR_BYTES     64

%define FLOOR_Y      117                 ; the test platform, above the clouds

section .rdata
env_sheet:  db "BC_ENT_SHEET", 0
path_mobs:  db "build\ent_mobs.bmp", 0
path_things: db "build\ent_things.bmp", 0
path_close: db "build\ent_close.bmp", 0
path_third: db "build\ent_third.bmp", 0
align 4
step_z:     dd 0.05
step_x:     dd 0.03
ten:        dd 10.0
bmp_head:   db "BM"
            dd 54 + SCR_W * SCR_H * 4
            dw 0, 0
            dd 54
            dd 40, SCR_W, -SCR_H
            dw 1, 32
            dd 0, SCR_W * SCR_H * 4, 2835, 2835, 0, 0

section .bss
alignb 16
saved:      resd SCR_W * SCR_H
env_value:  resb 16
put_ent:    resq 1

section .text

; ---------------------------------------------------------------- the stage
; a stone platform high in the sky, the player on its near edge looking +z
stage:
    PROC_BEGIN
    mov ecx, 12345
    mov edx, 2
    call t_world
    mov ecx, 8
    mov edx, 118
    mov r8d, 8
    call game_teleport
    call chunks_load_sync
    mov r12d, -4                     ; x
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
    sub ecx, 0
    mov edx, r14d
    mov r8d, r13d
    call set_block
    inc r14d
    cmp r14d, WORLD_H
    jb .y
    inc r13d
    cmp r13d, 22
    jle .z
    inc r12d
    cmp r12d, 20
    jle .x
    call entity_clear_all
    call particles_clear
    mov dword [sky_darken], 0
    mov dword [view_mode], 0
    mov dword [opt_fancy], 1
    mov dword [tick_accum], 0
    STAND 8.5, 118.0, 4.5, 0.0, -0.22
    PROC_END

; rbx = a new entity of type ecx at (xmm1, xmm2, xmm3) facing the camera
put:
    PROC_BEGIN 16
    movss LV(0), xmm1
    movss LV(4), xmm2
    movss LV(8), xmm3
    call entity_spawn
    mov rbx, rax
    mov rcx, rax
    movss xmm1, LV(0)
    movss xmm2, LV(4)
    movss xmm3, LV(8)
    call entity_set_pos
    mov dword [rbx + E_YAW], __float32__(3.14159265)
    mov dword [rbx + E_BODYYAW], __float32__(3.14159265)
    mov dword [rbx + E_AGE], 5
    mov [put_ent], rbx
    PROC_END

%macro PUT 4                             ; type, x, y, z -> rbx
    mov ecx, %1
    mov eax, __float32__(%2)
    movd xmm1, eax
    mov eax, __float32__(%3)
    movd xmm2, eax
    mov eax, __float32__(%4)
    movd xmm3, eax
    call put
    mov rbx, [put_ent]
%endmacro

; remember the picture; eax = pixels that differ from the remembered one
keep:
    push rsi
    push rdi
    lea rsi, [framebuf]
    lea rdi, [saved]
    mov ecx, SCR_W * SCR_H
    rep movsd
    pop rdi
    pop rsi
    ret
differences:
    lea r8, [framebuf]
    lea r9, [saved]
    xor eax, eax
    mov ecx, SCR_W * SCR_H - 1
.pixel:
    mov edx, [r8 + rcx * 4]
    cmp edx, [r9 + rcx * 4]
    je .same
    inc eax
.same:
    dec ecx
    jns .pixel
    ret

; eax = pixel index under the world point (xmm0, xmm1, xmm2) as last framed
pixel_of:
    sub rsp, 40
    call ent_project
    cvtss2si eax, dword [ent_proj + 4]
    imul eax, eax, SCR_W
    cvtss2si ecx, dword [ent_proj]
    add eax, ecx
    add rsp, 40
    ret

; eax = r + g + b of colour eax. leaf
brightness:
    mov ecx, eax
    movzx eax, cl
    movzx edx, ch
    add eax, edx
    shr ecx, 16
    and ecx, 255
    add eax, ecx
    ret

; eax = mean r + g + b of the pixels that differ from the remembered picture
changed_brightness:
    xor r8d, r8d                     ; sum
    xor r9d, r9d                     ; count
    mov r10d, SCR_W * SCR_H - 1
    lea r11, [framebuf]
.pixel:
    mov eax, [r11 + r10 * 4]
    lea rcx, [saved]
    cmp eax, [rcx + r10 * 4]
    je .same
    mov ecx, eax
    movzx eax, cl
    movzx edx, ch
    add eax, edx
    shr ecx, 16
    and ecx, 255
    add eax, ecx
    add r8d, eax
    inc r9d
.same:
    dec r10d
    jns .pixel
    mov eax, r8d
    xor edx, edx
    test r9d, r9d
    jz .done
    div r9d
.done:
    ret

; ---------------------------------------------------------------- mobs
TEST test_er_mob, "entrender: a mob is drawn where it stands, with depth"
test_er_mob:
    PROC_BEGIN 16
    call stage
    call render_frame
    call keep
    PUT ET_ZOMBIE, 8.5, 118.0, 8.5
    call render_frame
    xor edx, edx
    cmp dword [ent_pixels], 800
    setg dl
    CHECK "the zombie covers pixels"
    call differences
    xor edx, edx
    cmp eax, 800
    setg dl
    CHECK "the picture changed"
    mov eax, __float32__(8.5)
    movd xmm0, eax
    mov eax, __float32__(118.9)
    movd xmm1, eax
    mov eax, __float32__(8.5)
    movd xmm2, eax
    call pixel_of
    lea rcx, [zbuf]
    movss xmm0, [rcx + rax * 4]
    IN_RANGE 3.6, 4.2
    CHECK "its body is about 4 blocks deep in zbuf"
    ; every kind of mob can be drawn
    xor r12d, r12d                   ; missing
    mov r13d, ET_ZOMBIE
.kind:
    call entity_clear_all
    mov ecx, r13d
    mov eax, __float32__(8.5)
    movd xmm1, eax
    mov eax, __float32__(118.0)
    movd xmm2, eax
    mov eax, __float32__(9.5)
    movd xmm3, eax
    call put
    call render_frame
    cmp dword [ent_pixels], 200
    jg .seen
    inc r12d
.seen:
    inc r13d
    cmp r13d, NUM_ENT_TYPES
    jb .kind
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "all seven mob types draw"
    ; the light of its cell shades it
    call entity_clear_all
    call render_frame
    call keep
    PUT ET_PIG, 8.5, 118.0, 7.0
    call render_frame
    call changed_brightness
    mov r13d, eax                    ; by day
    mov qword [world_time], 18000
    call entity_clear_all
    call render_frame
    call keep
    PUT ET_PIG, 8.5, 118.0, 7.0
    call render_frame
    call changed_brightness
    mov qword [world_time], 0
    mov dword [sky_darken], 0
    imul eax, eax, 2
    xor edx, edx
    cmp eax, r13d
    setl dl
    CHECK "at midnight it is less than half as bright"
    PROC_END

TEST test_er_hidden, "entrender: walls hide entities, nothing behind the eye"
test_er_hidden:
    PROC_BEGIN 16
    call stage
    PUT ET_ZOMBIE, 8.5, 118.0, 8.5
    call render_frame
    mov r15d, [ent_pixels]           ; fully in view
    ; a low wall hides the legs
    mov r12d, 6
.low:
    mov ecx, r12d
    mov edx, 118
    mov r8d, 7
    mov r9d, B_STONE
    call set_block
    inc r12d
    cmp r12d, 10
    jle .low
    call render_frame
    mov eax, [ent_pixels]
    xor edx, edx
    cmp eax, 100
    jle .partial
    mov ecx, r15d
    sub ecx, 200
    cmp eax, ecx
    jge .partial
    mov edx, 1
.partial:
    CHECK "a low wall hides part of it"
    mov r12d, 4
.high_x:
    mov r13d, 118
.high_y:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, 7
    mov r9d, B_STONE
    call set_block
    inc r13d
    cmp r13d, 123
    jl .high_y
    inc r12d
    cmp r12d, 12
    jle .high_x
    call render_frame
    xor edx, edx
    cmp dword [ent_pixels], 0
    sete dl
    CHECK "a high wall hides all of it"
    call stage
    call render_frame
    call keep
    PUT ET_ZOMBIE, 8.5, 118.0, 1.5
    call render_frame
    call differences
    xor edx, edx
    test eax, eax
    setz dl
    CHECK "an entity behind the eye changes nothing"
    PROC_END

TEST test_er_shadow, "entrender: shadows darken the ground, not on Fast"
test_er_shadow:
    PROC_BEGIN 32
    call stage
    call render_frame
    mov eax, __float32__(8.5)
    movd xmm0, eax
    mov eax, __float32__(118.0)
    movd xmm1, eax
    mov eax, __float32__(8.2)
    movd xmm2, eax
    call pixel_of
    mov r12d, eax                    ; the ground just in front of the feet
    lea rcx, [framebuf]
    mov eax, [rcx + r12 * 4]
    call brightness
    mov r13d, eax                    ; bare
    PUT ET_PIG, 8.5, 118.6, 8.4      ; hovering, so it does not cover the spot
    call render_frame
    lea rcx, [framebuf]
    mov eax, [rcx + r12 * 4]
    call brightness
    xor edx, edx
    mov ecx, r13d
    sub ecx, 20
    cmp eax, ecx
    setl dl
    CHECK "the ground under a pig is darker"
    mov dword [opt_fancy], 0
    call render_frame
    lea rcx, [framebuf]
    mov eax, [rcx + r12 * 4]
    call brightness
    sub eax, r13d
    cdq
    xor eax, edx
    sub eax, edx
    xor edx, edx
    cmp eax, 3
    setle dl
    CHECK "Fast graphics draw no shadow"
    mov dword [opt_fancy], 1
    PROC_END

TEST test_er_things, "entrender: items, arrows, TNT and paintings are drawn"
test_er_things:
    PROC_BEGIN 16
    call stage
    PUT ET_ITEM, 8.5, 118.0, 7.0
    mov word [rbx + IT_ID], B_PLANKS
    mov byte [rbx + IT_COUNT], 1
    call render_frame
    mov r12d, [ent_pixels]
    xor edx, edx
    cmp r12d, 100
    setg dl
    CHECK "a dropped block is a small cube"
    mov byte [rbx + IT_COUNT], 32
    call render_frame
    xor edx, edx
    cmp [ent_pixels], r12d
    setg dl
    CHECK "a big stack shows more of them"
    mov word [rbx + IT_ID], I_APPLE
    mov byte [rbx + IT_COUNT], 1
    call render_frame
    xor edx, edx
    cmp dword [ent_pixels], 100
    setg dl
    CHECK "a dropped item is a flat picture"
    call entity_clear_all
    PUT ET_ARROW, 8.5, 118.8, 6.5
    mov dword [rbx + E_YAW], __float32__(1.5707963)
    call render_frame
    xor edx, edx
    cmp dword [ent_pixels], 40
    setg dl
    CHECK "an arrow is drawn"
    call entity_clear_all
    PUT ET_TNT, 8.5, 118.0, 8.5
    mov dword [rbx + TNT_FUSE], 67
    call render_frame
    mov r12d, [ent_pixels]
    xor edx, edx
    cmp r12d, 1500
    setg dl
    CHECK "primed TNT is a block"
    call entity_clear_all
    PUT ET_PAINTING, 8.5, 118.0, 9.0
    mov dword [rbx + PT_ART], 0
    mov dword [rbx + PT_W], 1
    mov dword [rbx + PT_H], 1
    mov dword [rbx + PT_FACE], 2
    call render_frame
    mov r12d, [ent_pixels]
    xor edx, edx
    cmp r12d, 1000
    setg dl
    CHECK "a painting is drawn"
    mov dword [rbx + PT_ART], PAINT_COUNT - 1    ; the 4 x 4 one
    call render_frame
    mov eax, r12d
    imul eax, eax, 6
    xor edx, edx
    cmp [ent_pixels], eax
    setg dl
    CHECK "a 4 x 4 painting covers its blocks"
    PROC_END

TEST test_er_state, "entrender: flames, hurt tint, third person, walking"
test_er_state:
    PROC_BEGIN 32
    call stage
    PUT ET_ZOMBIE, 8.5, 118.0, 8.5
    call render_frame
    mov r12d, [ent_pixels]
    call keep
    mov dword [rbx + E_FIRE], 100
    call render_frame
    mov eax, r12d
    add eax, 300
    xor edx, edx
    cmp [ent_pixels], eax
    setg dl
    CHECK "a burning mob shows flames"
    mov dword [rbx + E_FIRE], 0
    mov dword [rbx + E_HURT], 8
    call render_frame
    ; redness of the pixels that changed
    xor r13d, r13d                   ; red - green before
    xor r14d, r14d                   ; after
    xor ecx, ecx
    lea r8, [framebuf]
    lea r9, [saved]
.pixel:
    mov eax, [r8 + rcx * 4]
    mov edx, [r9 + rcx * 4]
    cmp eax, edx
    je .next
    mov r10d, eax
    shr r10d, 16
    movzx eax, ah
    sub r10d, eax
    add r14d, r10d
    mov r10d, edx
    shr r10d, 16
    movzx eax, dh
    sub r10d, eax
    add r13d, r10d
.next:
    inc ecx
    cmp ecx, SCR_W * SCR_H
    jb .pixel
    xor edx, edx
    cmp r14d, r13d
    setg dl
    CHECK "a hurt mob turns red"
    ; walking: the limbs swing and the body turns the way it goes
    mov dword [rbx + E_HURT], 0
    mov dword [rbx + E_YAW], __float32__(1.5707963)
    mov dword [rbx + E_BODYYAW], __float32__(1.0)
    mov r13d, 30
.walk:
    movss xmm0, [rbx + E_X]
    movss [rbx + E_PX], xmm0
    addss xmm0, [.step]
    movss [rbx + E_X], xmm0
    mov eax, [rbx + E_Z]
    mov [rbx + E_PZ], eax
    call ent_anim_tick
    dec r13d
    jnz .walk
    movss xmm0, [rbx + E_LIMBSPD]
    IN_RANGE 0.5, 1.0
    CHECK "walking raises the swing amount"
    movss xmm0, [rbx + E_BODYYAW]
    IN_RANGE 1.45, 1.7
    CHECK "the body turns towards the walk"
    ; third person: the camera stays, the player stands ahead of it
    call stage
    call render_frame
    mov dword [player_z], __float32__(7.5)
    mov dword [view_mode], 1
    call render_entities
    mov r12d, [ent_pixels]
    xor edx, edx
    cmp r12d, 1500
    setg dl
    CHECK "third person shows the player"
    call keep
    mov word [inv_armor + STACK_SIZE + ST_ID], I_IRON_HELMET + 1
    mov byte [inv_armor + STACK_SIZE + ST_COUNT], 1
    call render_entities
    call differences
    xor edx, edx
    cmp eax, 200
    setg dl
    CHECK "worn armour shows on the player"
    mov word [inv_main + ST_ID], B_PLANKS
    mov byte [inv_main + ST_COUNT], 1
    mov dword [slot], 0
    call keep
    call render_entities
    call differences
    xor edx, edx
    cmp eax, 20
    setg dl
    CHECK "the held block shows in third person"
    mov dword [view_mode], 0
    PROC_END
.step: dd 0.18

; ---------------------------------------------------------------- water
; eax = mean blue - red of the pixels that differ from the remembered picture
changed_blueness:
    xor eax, eax                     ; sum
    xor r9d, r9d                     ; count
    mov r10d, SCR_W * SCR_H - 1
    lea r11, [framebuf]
    lea r8, [saved]
.pixel:
    mov ecx, [r11 + r10 * 4]
    cmp ecx, [r8 + r10 * 4]
    je .same
    movzx edx, cl
    add eax, edx
    shr ecx, 16
    and ecx, 255
    sub eax, ecx
    inc r9d
.same:
    dec r10d
    jns .pixel
    test r9d, r9d
    jz .done
    cdq
    idiv r9d
.done:
    ret

; blocks id (ecx) over x 6..10, y r8d..r9d, z (edx low word) .. (edx high word)
fill:
    PROC_BEGIN
    mov r15d, ecx
    movzx r13d, dx
    shr edx, 16
    mov edi, edx                     ; last z
    mov esi, r8d                     ; first y
    mov ebx, r9d                     ; last y
.z:
    mov r12d, 6
.x:
    mov r14d, esi
.y:
    mov ecx, r12d
    mov edx, r14d
    mov r8d, r13d
    mov r9d, r15d
    call set_block
    inc r14d
    cmp r14d, ebx
    jle .y
    inc r12d
    cmp r12d, 10
    jle .x
    inc r13d
    cmp r13d, edi
    jle .z
    PROC_END

%macro FILL 5                            ; id, z0, z1, y0, y1
    mov ecx, %1
    mov edx, (%3 << 16) | %2
    mov r8d, %4
    mov r9d, %5
    call fill
%endmacro

; eax = blueness of a TNT block put at (8.5, ecx / 10, 7.5)
tnt_blueness:
    PROC_BEGIN
    mov r12d, ecx
    call entity_clear_all
    call render_frame
    call keep
    PUT ET_TNT, 8.5, 118.0, 7.5
    cvtsi2ss xmm0, r12d
    divss xmm0, [ten]
    movss [rbx + E_Y], xmm0
    movss [rbx + E_PY], xmm0
    mov dword [rbx + TNT_FUSE], 57   ; no white flash
    call render_frame
    call changed_blueness
    PROC_END

TEST test_er_water, "entrender: water in front of and around an entity"
test_er_water:
    PROC_BEGIN 16
    call stage
    STAND 8.5, 118.0, 4.5, 0.0, -0.5
    mov ecx, 1180
    call tnt_blueness
    mov r12d, eax                    ; dry
    FILL B_STONE, 6, 9, 116, 116
    FILL B_WATER, 6, 9, 117, 117
    mov ecx, 1170
    call tnt_blueness
    sub eax, r12d
    xor edx, edx
    cmp eax, 30
    setg dl
    CHECK "under the surface it is seen through water"
    ; and with the eye under water
    call stage
    STAND 8.5, 118.0, 4.5, 0.0, -0.22
    mov ecx, 1180
    call tnt_blueness
    mov r12d, eax
    FILL B_WATER, 3, 9, 118, 121
    mov ecx, 1180
    call tnt_blueness
    sub eax, r12d
    xor edx, edx
    cmp eax, 30
    setg dl
    CHECK "an eye under water sees it through the murk"
    call entity_clear_all
    PROC_END

; ---------------------------------------------------------------- particles
; eax = particles of kind ecx. leaf
count_kind:
    xor eax, eax
    lea r8, [particles]
    mov edx, [particle_count]
.next:
    test edx, edx
    jz .done
    cmp [r8 + PR_KIND], cl
    jne .other
    inc eax
.other:
    add r8, PR_BYTES
    dec edx
    jmp .next
.done:
    ret

; spawn kind ecx at (8.5, 119.5, 7.5)
burst:
    sub rsp, 40
    mov eax, __float32__(8.5)
    movd xmm1, eax
    mov eax, __float32__(119.5)
    movd xmm2, eax
    mov eax, __float32__(7.5)
    movd xmm3, eax
    call particle_spawn
    add rsp, 40
    ret

; run ecx particle ticks
ticks:
    PROC_BEGIN
    mov ebx, ecx
.next:
    call particle_tick
    dec ebx
    jnz .next
    PROC_END

TEST test_pr_life, "particles: break pieces, lifetimes, drawing, depth"
test_pr_life:
    PROC_BEGIN 16
    call stage
    mov ecx, 1
    call ticks
    call render_frame
    call keep
    mov ecx, PK_BREAK | (B_PLANKS << 8)
    call burst
    xor edx, edx
    cmp dword [particle_count], 64
    sete dl
    CHECK "a broken block gives 64 pieces"
    xor edx, edx
    cmp dword [hud_particle_count], 64
    sete dl
    CHECK "the HUD count follows"
    call render_frame
    call differences
    xor edx, edx
    cmp eax, 100
    setg dl
    CHECK "the pieces are drawn"
    ; a wall between them and the eye
    mov r12d, 6
.x:
    mov r13d, 118
.y:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, 6
    mov r9d, B_STONE
    call set_block
    inc r13d
    cmp r13d, 123
    jl .y
    inc r12d
    cmp r12d, 11
    jl .x
    call render_frame
    xor edx, edx
    cmp dword [ent_pixels], 0
    sete dl
    CHECK "a wall hides them"
    mov ecx, 45
    call ticks
    xor edx, edx
    cmp dword [particle_count], 0
    sete dl
    CHECK "pieces are gone after 40 ticks"
    ; every kind appears and expires
    xor r12d, r12d                   ; kinds that made nothing
    mov r13d, PK_FLAME
.kind:
    call particles_clear
    mov ecx, r13d
    call burst
    cmp dword [particle_count], 0
    jne .made
    inc r12d
.made:
    inc r13d
    cmp r13d, PK_COUNT
    jb .kind
    xor edx, edx
    test r12d, r12d
    setz dl
    CHECK "every kind spawns"
    call particles_clear
    mov ecx, PK_EXPLOSION
    call burst
    mov ecx, PK_SPLASH
    call burst
    mov ecx, PK_LAVAPOP
    call burst
    mov ecx, PK_PUFF
    call burst
    mov ecx, PK_FLAME
    call burst
    mov ecx, 170
    call ticks
    xor edx, edx
    cmp dword [particle_count], 0
    sete dl
    CHECK "all of them expire"
    mov ecx, PK_SMOKE
    call burst
    mov ecx, 16
    xor edx, edx
    call particles_rebase
    movss xmm0, [particles + PR_X]
    IN_RANGE -7.6, -7.4
    CHECK "a new origin shifts them"
    PROC_END

TEST test_pr_world, "particles: torches, bubbles, mining, broken blocks"
test_pr_world:
    PROC_BEGIN 16
    call stage
    mov ecx, 1
    call ticks
    ; a torch on the floor gives smoke and flame by itself
    mov ecx, 8
    mov edx, 118
    mov r8d, 8
    mov r9d, B_TORCH
    call set_block
    xor r12d, r12d                   ; ticks with a flame
    mov r13d, 300
.torch:
    call particle_tick
    mov ecx, PK_FLAME
    call count_kind
    test eax, eax
    jz .dark
    inc r12d
.dark:
    dec r13d
    jnz .torch
    xor edx, edx
    cmp r12d, 20
    setg dl
    CHECK "a torch flickers with flames"
    mov ecx, 8
    mov edx, 118
    mov r8d, 8
    xor r9d, r9d
    call set_block
    ; bubbles live only in water
    call particles_clear
    mov ecx, PK_BUBBLE
    call burst
    mov ecx, 1
    call ticks
    xor edx, edx
    cmp dword [particle_count], 0
    sete dl
    CHECK "a bubble in air bursts"
    mov ecx, 8
    mov edx, 119
    mov r8d, 7
    mov r9d, B_WATER
    call set_block
    call particles_clear
    mov ecx, PK_BUBBLE
    call burst
    mov ecx, 1
    call ticks
    mov ecx, PK_BUBBLE
    call count_kind
    xor edx, edx
    cmp eax, 1
    sete dl
    CHECK "a bubble in water stays"
    ; interaction's hooks: chips while mining, pieces when it breaks
    call stage
    mov ecx, 1
    call ticks
    mov ecx, 8
    mov edx, FLOOR_Y
    mov r8d, 8
    mov r9d, 1                       ; the top face
    call qword [interact_hit_fx]
    mov ecx, PK_HIT
    call count_kind
    xor edx, edx
    cmp eax, 4
    sete dl
    CHECK "mining knocks chips off"
    call particles_clear
    mov dword [target_valid], 1
    mov dword [target_x], 8
    mov dword [target_y], FLOOR_Y
    mov dword [target_z], 8
    mov dword [target_face], 1
    call do_break
    mov ecx, PK_BREAK
    call count_kind
    xor edx, edx
    cmp eax, 64
    sete dl
    CHECK "a broken block bursts"
    mov dword [target_valid], 0
    call particles_clear
    call entity_clear_all
    PROC_END

; ---------------------------------------------------------------- review shots
; write framebuf to the BMP file rcx
save_bmp:
    PROC_BEGIN 16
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

TEST test_er_sheet, "entrender: review pictures (BC_ENT_SHEET)"
test_er_sheet:
    PROC_BEGIN 16
    lea rcx, [env_sheet]
    lea rdx, [env_value]
    mov r8d, 15
    call GetEnvironmentVariableA
    test eax, eax
    jz .done
    ; ---- the mobs in a row, one burning, one dying
    call stage
    STAND 8.5, 118.6, 2.5, 0.0, -0.25
    PUT ET_ZOMBIE, 11.6, 118.0, 8.0
    mov dword [rbx + E_YAW], __float32__(2.7)
    mov dword [rbx + E_BODYYAW], __float32__(2.7)
    PUT ET_SKELETON, 10.2, 118.0, 7.6
    mov dword [rbx + MOB_SWING], __float32__(1.0)
    PUT ET_SPIDER, 8.4, 118.0, 6.8
    PUT ET_CREEPER, 6.7, 118.0, 7.6
    mov dword [rbx + E_LIMB], __float32__(1.2)
    mov dword [rbx + E_LIMBSPD], __float32__(1.0)
    PUT ET_PIG, 5.4, 118.0, 8.4
    mov dword [rbx + E_YAW], __float32__(3.9)
    mov dword [rbx + E_BODYYAW], __float32__(3.9)
    PUT ET_SHEEP, 3.8, 118.0, 9.0
    mov dword [rbx + E_YAW], __float32__(3.8)
    mov dword [rbx + E_BODYYAW], __float32__(3.8)
    PUT ET_ZOMBIE, 12.4, 118.0, 10.5
    mov dword [rbx + E_FIRE], 100
    PUT ET_PIG, 3.4, 118.0, 6.4
    mov dword [rbx + E_DEATH], 14
    mov dword [rbx + E_YAW], __float32__(4.4)
    mov dword [rbx + E_BODYYAW], __float32__(4.4)
    PUT ET_GIANT, 22.0, 118.0, 22.0
    call render_frame
    lea rcx, [path_mobs]
    call save_bmp
    ; ---- things and particles, a pond to the right
    call stage
    mov r12d, 3
.wall_x:
    mov r13d, 118
.wall_y:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, 11
    mov r9d, B_PLANKS
    call set_block
    inc r13d
    cmp r13d, 123
    jl .wall_y
    inc r12d
    cmp r12d, 14
    jle .wall_x
    mov ecx, 12
    mov edx, 118
    mov r8d, 9
    mov r9d, B_TORCH
    call set_block
    mov ecx, 1
    call ticks
    STAND 8.5, 118.4, 4.5, 0.0, -0.2
    PUT ET_PAINTING, 11.0, 119.0, 10.96875
    mov dword [rbx + PT_ART], 11
    PUT ET_PAINTING, 8.0, 119.5, 10.96875
    mov dword [rbx + PT_ART], 18
    PUT ET_PAINTING, 5.0, 119.0, 10.96875
    mov dword [rbx + PT_ART], 2
    PUT ET_ITEM, 7.4, 118.0, 6.6
    mov word [rbx + IT_ID], B_GRASS
    mov byte [rbx + IT_COUNT], 1
    PUT ET_ITEM, 8.2, 118.0, 6.6
    mov word [rbx + IT_ID], B_LOG
    mov byte [rbx + IT_COUNT], 40
    mov dword [rbx + E_LIMB], __float32__(0.9)
    PUT ET_ITEM, 9.0, 118.0, 6.6
    mov word [rbx + IT_ID], I_APPLE
    mov byte [rbx + IT_COUNT], 1
    PUT ET_ITEM, 9.8, 118.0, 6.6
    mov word [rbx + IT_ID], I_IRON_PICK
    mov byte [rbx + IT_COUNT], 1
    PUT ET_ITEM, 10.4, 118.0, 7.2
    mov word [rbx + IT_ID], B_ROSE
    mov byte [rbx + IT_COUNT], 1
    PUT ET_ARROW, 6.8, 118.9, 7.0
    mov dword [rbx + E_YAW], __float32__(2.0)
    mov dword [rbx + E_PITCH], __float32__(-0.2)
    PUT ET_TNT, 5.4, 118.0, 8.5
    mov dword [rbx + TNT_FUSE], 63
    mov ecx, PK_BREAK | (B_COBBLE << 8)
    mov eax, __float32__(7.6)
    movd xmm1, eax
    mov eax, __float32__(119.6)
    movd xmm2, eax
    mov eax, __float32__(7.5)
    movd xmm3, eax
    call particle_spawn
    mov ecx, PK_EXPLOSION
    mov eax, __float32__(13.0)
    movd xmm1, eax
    mov eax, __float32__(120.5)
    movd xmm2, eax
    mov eax, __float32__(9.0)
    movd xmm3, eax
    call particle_spawn
    mov ecx, PK_SPLASH
    mov eax, __float32__(9.3)
    movd xmm1, eax
    mov eax, __float32__(119.4)
    movd xmm2, eax
    mov eax, __float32__(7.0)
    movd xmm3, eax
    call particle_spawn
    mov ecx, 5
    call ticks
    call render_frame
    lea rcx, [path_things]
    call save_bmp
    ; ---- close up: the glowing eyes in the dark
    call stage
    mov qword [world_time], 18000
    STAND 8.5, 118.0, 5.2, 0.0, -0.42
    PUT ET_SPIDER, 9.2, 118.0, 7.6
    PUT ET_SKELETON, 7.2, 118.0, 8.2
    mov ecx, 8
    mov edx, 118
    mov r8d, 10
    mov r9d, B_TORCH
    call set_block
    call render_frame
    lea rcx, [path_close]
    call save_bmp
    ; ---- third person with armour and a held block
    call stage
    STAND 8.5, 118.3, 4.5, 0.0, -0.25
    call render_frame
    mov dword [player_x], __float32__(8.2)
    mov dword [player_z], __float32__(7.2)
    mov dword [yaw], __float32__(2.6)
    mov dword [pitch], 0
    ; a few steps towards the camera, so the body turns and the legs swing
    mov dword [player_y], __float32__(118.0)
    mov r12d, 12
.step:
    movss xmm0, [player_z]
    subss xmm0, [step_z]
    movss [player_z], xmm0
    movss xmm0, [player_x]
    addss xmm0, [step_x]
    movss [player_x], xmm0
    call ent_anim_tick
    dec r12d
    jnz .step
    mov word [inv_armor + ST_ID], I_IRON_HELMET
    mov byte [inv_armor + ST_COUNT], 1
    mov word [inv_armor + STACK_SIZE + ST_ID], I_DIAMOND_HELMET + 1
    mov byte [inv_armor + STACK_SIZE + ST_COUNT], 1
    mov word [inv_main + ST_ID], B_PLANKS
    mov byte [inv_main + ST_COUNT], 1
    mov dword [slot], 0
    mov dword [view_mode], 1
    call render_entities
    lea rcx, [path_third]
    call save_bmp
    mov dword [view_mode], 0
    mov qword [world_time], 0
    mov dword [sky_darken], 0
    call entity_clear_all
    call particles_clear
.done:
    PROC_END
