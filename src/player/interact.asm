; Blockcraft ASM - aiming, breaking, placing, using, attacking. Owner: P10
; INTERACT. Block-specific rules (torch, ladder, door, slab, gravel) and the
; items' right clicks (hoe, seeds, sign, door, buckets) are in
; items/itemuse.asm.
;
; Aim: reach 4. The walk tests the real box of non-cube blocks
; (shapes_ray_box), so the crosshair passes beside a torch; mobs, primed TNT
; and paintings in front of the block take the aim (target_entity, then
; target_valid = 0). target_face: 0 -y, 1 +y, 2 -z, 3 +z, 4 -x, 5 +x.
;
; Left button: hit an entity once per click, or hold to break the aimed block:
;   seconds = hardness x 1.5 / tool speed (drop allowed), else hardness x 5;
;   x5 with the eye in water, x5 off the ground; rounded up to ticks.
; Right button (repeats every 0.25 s): the block's BR_USE, else the held
; item's IR_USE (also with nothing aimed: bow, food), else place the block.
;
; Fixed hooks: pick_target(), interact_update(xmm0 = frame seconds)
; For others (Win64):
;   interact_ray(ecx mode, rdx int out[4] = x y z face) -> eax hit, xmm0
;       distance along the view; mode 1 also stops at a fluid source
;   interact_break_seconds(ecx id) -> xmm0 with what the player holds now
;       (0 at once, -1 unbreakable); interact_can_harvest(ecx id) -> eax
;   interact_place_at(ecx x, edx y, r8d z, r9d id | data << 8, 5th face)
;       -> eax 1 placed (replaceable cell, BR_CANPLACE, nobody in the way)
;   interact_cell_free(ecx x, edx y, r8d z, r9d id | data << 8) -> eax 0 if
;       the player or a mob stands where that block would be solid
;   interact_sound(ecx S_*, edx x, r8d y, r9d z)  sound at a block
;   interact_break_fx / interact_hit_fx: qwords, 0 until the particle package
;       stores (ecx x, edx y, r8d z, r9d id | data << 8) / (.., r9d face)
;   interact_blow: dd 1 while an ETY_HURT call is the player's blow (r8 = 0,
;       as for a blast, which leaves it 0)
; p_swing (0 idle, else 0..1 of a swing) is advanced here; others read it.
%include "common.inc"

global pick_target, interact_update, do_break, do_place, do_pick
global interact_ray, interact_break_seconds, interact_can_harvest
global interact_place_at, interact_cell_free, interact_sound
global interact_break_fx, interact_hit_fx, interact_blow

%define HIT_NONE    0                    ; IR_USE r8d
%define HIT_BLOCK   1
%define HIT_ENTITY  2
%define RAY_CELLS   32

section .rdata align=16
abs_mask4:    dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
f_zero:       dd 0.0
f_one:        dd 1.0
f_half:       dd 0.5
f_eye:        dd 1.62
f_reach:      dd 4.0
f_halfwidth:  dd 0.3
f_height:     dd 1.8
f_big:        dd 1.0e30
f_hard:       dd 5.0                     ; hardness x this without a drop
f_soft:       dd 1.5                     ; hardness x this with one
f_sword:      dd 1.5
f_slow:       dd 5.0                     ; under water, off the ground
f_ticks:      dd 20.0
f_eps:        dd 0.001
f_whole:      dd 0.9999                  ; frames add up to just under 1
f_ten:        dd 10.0
f_swing_rate: dd 3.3333333               ; one swing takes 0.3 s
f_half_swing: dd 0.5
f_minus:      dd -1.0

section .data
align 8
interact_break_fx:  dq 0
interact_hit_fx:    dq 0

section .bss
interact_blow:  resd 1
ip_eye:         resd 3                   ; relative
ip_dir:         resd 3                   ; unit, no component exactly 0
breaking:       resd 1
break_x:        resd 1
break_y:        resd 1
break_z:        resd 1
break_progress: resd 1                   ; 0..1
hit_delay:      resd 1                   ; pause after a block broke
step_timer:     resd 1                   ; mining noise
use_timer:      resd 1                   ; right button repeat
use_count:      resd 1                   ; held count and slot before a use
use_slot:       resd 1

section .text

; ---------------------------------------------------------------- the aim
; set ip_eye and ip_dir from the player
ip_view:
    sub rsp, 40
    movss xmm0, [yaw]
    call math_sincos
    movss [rsp + 32], xmm0               ; sin yaw
    movss [rsp + 36], xmm1               ; cos yaw
    movss xmm0, [pitch]
    call math_sincos                     ; xmm0 sin pitch, xmm1 cos pitch
    movss [ip_dir + 4], xmm0
    movss xmm0, [rsp + 32]
    mulss xmm0, xmm1
    movss [ip_dir], xmm0
    movss xmm0, [rsp + 36]
    mulss xmm0, xmm1
    movss [ip_dir + 8], xmm0
    mov eax, [player_x]
    mov [ip_eye], eax
    movss xmm0, [player_y]
    addss xmm0, [f_eye]
    movss [ip_eye + 4], xmm0
    mov eax, [player_z]
    mov [ip_eye + 8], eax
    xor ecx, ecx
.axis:
    lea rax, [ip_dir]
    mov edx, [rax + rcx * 4]
    mov r8d, edx
    and r8d, 0x7FFFFFFF
    cmp r8d, __float32__(0.000001)
    jae .fine
    and edx, 0x80000000
    or edx, __float32__(0.000001)
    mov [rax + rcx * 4], edx
.fine:
    inc ecx
    cmp ecx, 3
    jb .axis
    add rsp, 40
    ret

; voxel walk from the eye along the view. ecx = mode, rdx = out
interact_ray:
    PROC_BEGIN 112
    ; 0 delta[3], 12 tmax[3], 24 cell[3], 36 step[3], 48 last axis,
    ; 52 entry distance, 56 mode, 64 ray[6], 88 out
    mov LV(56), ecx
    mov LV(88), rdx
    call ip_view
    xor ebx, ebx
.setup:
    lea rax, [ip_eye]
    movss xmm2, [rax + rbx * 4]
    roundss xmm3, xmm2, 1
    cvttss2si eax, xmm3
    cmp ebx, 1
    je .have_cell
    mov ecx, [world_origin_x]
    cmp ebx, 0
    je .add
    mov ecx, [world_origin_z]
.add:
    add eax, ecx
.have_cell:
    mov LV(24 + rbx * 4), eax
    subss xmm2, xmm3                     ; where in the cell
    lea rax, [ip_dir]
    movss xmm0, [rax + rbx * 4]
    movss xmm1, [f_one]
    divss xmm1, xmm0
    andps xmm1, [abs_mask4]
    movss LV(0 + rbx * 4), xmm1
    mov ecx, 1
    movss xmm4, [f_one]
    subss xmm4, xmm2
    comiss xmm0, [f_zero]
    jae .positive
    mov ecx, -1
    movaps xmm4, xmm2
.positive:
    mov LV(36 + rbx * 4), ecx
    mulss xmm4, xmm1
    movss LV(12 + rbx * 4), xmm4
    inc ebx
    cmp ebx, 3
    jb .setup
    mov dword LV(48), 1
    mov dword LV(52), 0
    mov r15d, RAY_CELLS
.walk:
    cmp dword LV(56), 1
    jne .block
    mov ecx, LV(24)
    mov edx, LV(28)
    mov r8d, LV(32)
    call fluids_is_source
    test eax, eax
    jnz .hit_entry
.block:
    mov ecx, LV(24)
    mov edx, LV(28)
    mov r8d, LV(32)
    call get_block
    mov r12d, eax
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_TARGET
    jz .advance
    lea rcx, [blk_shape]
    cmp byte [rcx + rax], SH_CUBE
    je .hit_entry
    ; the real box: the ray with its origin inside this cell
    mov eax, LV(24)
    sub eax, [world_origin_x]
    cvtsi2ss xmm0, eax
    movss xmm1, [ip_eye]
    subss xmm1, xmm0
    movss LV(64), xmm1
    cvtsi2ss xmm0, dword LV(28)
    movss xmm1, [ip_eye + 4]
    subss xmm1, xmm0
    movss LV(68), xmm1
    mov eax, LV(32)
    sub eax, [world_origin_z]
    cvtsi2ss xmm0, eax
    movss xmm1, [ip_eye + 8]
    subss xmm1, xmm0
    movss LV(72), xmm1
    mov rax, [ip_dir]
    mov LV(76), rax
    mov eax, [ip_dir + 8]
    mov LV(84), eax
    mov ecx, LV(24)
    mov edx, LV(28)
    mov r8d, LV(32)
    call get_data
    mov r8d, eax
    mov edx, r12d
    lea rcx, LV(64)
    call shapes_ray_box
    test eax, eax
    jz .advance
    comiss xmm0, [f_reach]
    ja .advance
    mov r13d, edx                        ; face
    jmp .report
.advance:
    xor ebx, ebx
    movss xmm0, LV(12)
    comiss xmm0, LV(16)
    jbe .check_z
    mov ebx, 1
    movss xmm0, LV(16)
.check_z:
    comiss xmm0, LV(20)
    jbe .chosen
    mov ebx, 2
    movss xmm0, LV(20)
.chosen:
    comiss xmm0, [f_reach]
    ja .miss
    mov LV(48), ebx
    movss LV(52), xmm0
    mov eax, LV(36 + rbx * 4)
    add LV(24 + rbx * 4), eax
    addss xmm0, LV(0 + rbx * 4)
    movss LV(12 + rbx * 4), xmm0
    dec r15d
    jnz .walk
.miss:
    xor eax, eax
    jmp .done
.hit_entry:                              ; the side the walk came in through
    mov ebx, LV(48)
    mov eax, LV(36 + rbx * 4)
    lea rcx, [face_of_axis]
    lea rcx, [rcx + rbx * 2]
    xor edx, edx
    test eax, eax
    sets dl                              ; stepping - enters the + face
    movzx r13d, byte [rcx + rdx]
    movss xmm0, LV(52)
.report:
    mov rcx, LV(88)
    mov eax, LV(24)
    mov [rcx], eax
    mov eax, LV(28)
    mov [rcx + 4], eax
    mov eax, LV(32)
    mov [rcx + 8], eax
    mov [rcx + 12], r13d
    mov eax, 1
.done:
    PROC_END

; the box of entity rcx into rdx (min xyz, max xyz), relative. leaf
ip_entity_box:
    cmp dword [rcx + E_TYPE], ET_PAINTING
    je painting_box
    movss xmm0, [rcx + E_X]
    movaps xmm1, xmm0
    subss xmm0, [rcx + E_HW]
    addss xmm1, [rcx + E_HW]
    movss [rdx], xmm0
    movss [rdx + 12], xmm1
    movss xmm0, [rcx + E_Y]
    movss [rdx + 4], xmm0
    addss xmm0, [rcx + E_H]
    movss [rdx + 16], xmm0
    movss xmm0, [rcx + E_Z]
    movaps xmm1, xmm0
    subss xmm0, [rcx + E_HW]
    addss xmm1, [rcx + E_HW]
    movss [rdx + 8], xmm0
    movss [rdx + 20], xmm1
    ret

; the view ray against the box at rcx: eax 1 = hit, xmm0 = distance. leaf
ip_ray_box:
    xorps xmm0, xmm0                     ; entry, never behind the eye
    movss xmm1, [f_big]                  ; exit
    xor edx, edx
.axis:
    lea rax, [ip_dir]
    movss xmm2, [f_one]
    divss xmm2, [rax + rdx * 4]
    lea rax, [ip_eye]
    movss xmm3, [rax + rdx * 4]
    movss xmm4, [rcx + rdx * 4]
    subss xmm4, xmm3
    mulss xmm4, xmm2
    movss xmm5, [rcx + rdx * 4 + 12]
    subss xmm5, xmm3
    mulss xmm5, xmm2
    movaps xmm3, xmm4
    minss xmm4, xmm5
    maxss xmm5, xmm3
    maxss xmm0, xmm4
    minss xmm1, xmm5
    inc edx
    cmp edx, 3
    jb .axis
    xor eax, eax
    comiss xmm0, xmm1
    ja .done
    inc eax
.done:
    ret

; eax = 1 if the boxes at rcx and rdx overlap. leaf
ip_overlap:
    xor eax, eax
%assign k 0
%rep 3
    movss xmm0, [rcx + k]
    comiss xmm0, [rdx + 12 + k]
    jae .no
    movss xmm0, [rdx + k]
    comiss xmm0, [rcx + 12 + k]
    jae .no
%assign k k + 4
%endrep
    mov eax, 1
.no:
    ret

; fixed hook: what the crosshair is on
pick_target:
    PROC_BEGIN 64                        ; 0 hit, 16 best distance, 24 box
    mov qword [target_entity], 0
    mov dword [target_valid], 0
    xor ecx, ecx
    lea rdx, LV(0)
    call interact_ray
    movss xmm1, [f_reach]
    test eax, eax
    jz .entities
    movaps xmm1, xmm0
    mov eax, LV(12)
    mov [target_face], eax
    lea rdx, [neighbour_offsets]
    lea rdx, [rdx + rax * 4]
    mov eax, LV(0)
    mov [target_x], eax
    movsx ecx, byte [rdx]
    add eax, ecx
    mov [place_x], eax
    mov eax, LV(4)
    mov [target_y], eax
    movsx ecx, byte [rdx + 1]
    add eax, ecx
    mov [place_y], eax
    mov eax, LV(8)
    mov [target_z], eax
    movsx ecx, byte [rdx + 2]
    add eax, ecx
    mov [place_z], eax
    mov dword [target_valid], 1
    ; what is put on a fire goes into its cell and smothers it, not beside it
    mov ecx, [target_x]
    mov edx, [target_y]
    mov r8d, [target_z]
    movss LV(16), xmm1                   ; (get_block may use xmm1)
    call get_block
    movss xmm1, LV(16)
    cmp eax, B_FIRE
    jne .entities
    mov eax, [target_x]
    mov [place_x], eax
    mov eax, [target_y]
    mov [place_y], eax
    mov eax, [target_z]
    mov [place_z], eax
.entities:
    movss LV(16), xmm1
    lea rbx, [entities]
    xor esi, esi
.entity:
    mov eax, [rbx + E_FLAGS]
    test eax, EF_ACTIVE
    jz .next
    test eax, EF_DEAD
    jnz .next
    cmp dword [rbx + E_DEATH], 0
    jne .next
    mov eax, [rbx + E_TYPE]
    cmp eax, ET_TNT                      ; TNT, paintings and mobs
    jb .next
    cmp eax, NUM_ENT_TYPES
    jae .next
    mov rcx, rbx
    lea rdx, LV(24)
    call ip_entity_box
    lea rcx, LV(24)
    call ip_ray_box
    test eax, eax
    jz .next
    comiss xmm0, LV(16)
    jae .next
    movss LV(16), xmm0
    mov [target_entity], rbx
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .entity
    cmp qword [target_entity], 0
    je .done
    mov dword [target_valid], 0
.done:
    PROC_END

; ---------------------------------------------------------------- helpers
; play sound ecx at the middle of block (edx, r8d, r9d)
interact_sound:
    sub rsp, 40
    mov eax, edx
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    addss xmm1, [f_half]
    cvtsi2ss xmm2, r8d
    addss xmm2, [f_half]
    mov eax, r9d
    sub eax, [world_origin_z]
    cvtsi2ss xmm3, eax
    addss xmm3, [f_half]
    call sound_play
    add rsp, 40
    ret

; start the arm swing unless one has just started
ip_swing:
    movss xmm0, [p_swing]
    comiss xmm0, [f_zero]
    jbe .start
    comiss xmm0, [f_half_swing]
    jbe .done
.start:
    mov dword [p_swing], __float32__(0.001)
.done:
    ret

; eax = 1 if breaking block ecx with the held item leaves a drop
interact_can_harvest:
    sub rsp, 40
    mov eax, ecx
    BLK_ROW rax, rax
    movzx eax, byte [rax + BR_TIER]
    cmp eax, TIER_ANY
    je .yes
    cmp eax, TIER_NEVER
    je .no
    mov r8d, eax
    call inv_held
    movzx edx, word [rax + ST_ID]
    cmp edx, I_FIRST
    jb .no
    cmp edx, I_LAST
    ja .no
    ITM_ROW rax, rdx
    cmp byte [rax + IR_TOOL], TOOL_PICK
    jne .no
    movzx eax, byte [rax + IR_TIER]
    cmp eax, r8d
    jb .no
.yes:
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    add rsp, 40
    ret

; xmm0 = seconds of holding the button that block ecx takes now
interact_break_seconds:
    PROC_BEGIN 16
    mov r12d, ecx
    mov eax, ecx
    BLK_ROW rax, rax
    mov rsi, rax
    movss xmm0, [rsi + BR_HARD]
    comiss xmm0, [f_zero]
    jb .never
    je .done
    test dword [rsi + BR_FLAGS], BF_INSTANT
    jnz .instant
    mov ecx, r12d
    call interact_can_harvest
    test eax, eax
    jnz .harvest
    movss xmm0, [rsi + BR_HARD]
    mulss xmm0, [f_hard]
    jmp .where
.harvest:
    movss xmm1, [f_one]                  ; speed
    call inv_held
    movzx edx, word [rax + ST_ID]
    cmp edx, I_FIRST
    jb .speed
    cmp edx, I_LAST
    ja .speed
    ITM_ROW rax, rdx
    movzx edx, byte [rax + IR_TOOL]
    cmp edx, TOOL_SWORD
    jne .tool
    movss xmm1, [f_sword]
    jmp .speed
.tool:
    test edx, edx
    jz .speed
    cmp dl, [rsi + BR_TOOL]
    jne .speed
    movss xmm1, [rax + IR_SPEED]
.speed:
    movss xmm0, [rsi + BR_HARD]
    mulss xmm0, [f_soft]
    divss xmm0, xmm1
.where:
    movss LV(0), xmm0
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, [player_y]
    addss xmm0, [f_eye]
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call get_block
    movss xmm0, LV(0)
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_WATER
    jz .dry
    mulss xmm0, [f_slow]
.dry:
    cmp dword [on_ground], 0
    jne .done
    mulss xmm0, [f_slow]
    jmp .done
.instant:
    xorps xmm0, xmm0
    jmp .done
.never:
    movss xmm0, [f_minus]
.done:
    PROC_END

; ---------------------------------------------------------------- breaking
; break the targeted block now: drop, tool wear, sound
do_break:
    PROC_BEGIN 16                        ; 0 harvest
    cmp dword [target_valid], 0
    je .done
    mov r12d, [target_x]
    mov r13d, [target_y]
    mov r14d, [target_z]
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    test eax, eax
    jz .done
    mov r15d, eax                        ; id
    BLK_ROW rax, rax
    mov rsi, rax
    movss xmm0, [rsi + BR_HARD]
    comiss xmm0, [f_zero]
    jb .done                             ; unbreakable
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_data
    mov edi, eax
    shl edi, 8
    or edi, r15d                         ; id | data << 8
    mov ecx, r15d
    call interact_can_harvest
    mov LV(0), eax
    ; wear first: a tool that breaks on this block leaves no drop
    call inv_held
    mov rbx, rax
    movzx edx, word [rbx + ST_ID]
    cmp edx, I_FIRST
    jb .worn
    cmp edx, I_LAST
    ja .worn
    ITM_ROW rax, rdx
    movzx eax, byte [rax + IR_TOOL]
    mov edx, 2
    cmp eax, TOOL_SWORD
    je .wear
    mov edx, 1
    cmp eax, TOOL_PICK
    je .wear
    cmp eax, TOOL_SHOVEL
    je .wear
    cmp eax, TOOL_AXE
    jne .worn
.wear:
    mov rcx, rbx
    call inv_wear
    test eax, eax
    jz .worn
    mov dword LV(0), 0
.worn:
    mov ecx, S_GLASS_BREAK
    cmp byte [rsi + BR_MAT], MAT_GLASS
    je .noise
    movzx ecx, byte [rsi + BR_MAT]
    add ecx, S_DIG
.noise:
    mov edx, r12d
    mov r8d, r13d
    mov r9d, r14d
    call interact_sound
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    xor r9d, r9d
    call set_block
    test eax, eax
    jz .done
    cmp dword LV(0), 0
    je .fx
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, edi
    call blockticks_drop_block
.fx:
    mov rax, [interact_break_fx]
    test rax, rax
    jz .done
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, edi
    call rax
.done:
    PROC_END

; the button is held on a block: xmm0 = frame seconds
ip_mine:
    PROC_BEGIN 32                        ; 0 dt, 4 seconds
    movss LV(0), xmm0
    mov r12d, [target_x]
    mov r13d, [target_y]
    mov r14d, [target_z]
    cmp dword [breaking], 0
    je .start
    cmp r12d, [break_x]
    jne .start
    cmp r13d, [break_y]
    jne .start
    cmp r14d, [break_z]
    je .go
.start:
    mov dword [breaking], 1
    mov [break_x], r12d
    mov [break_y], r13d
    mov [break_z], r14d
    mov dword [break_progress], 0
    mov dword [step_timer], 0
    mov dword [render_crack_stage], 0
    ; BR_HIT (TNT primes, fire goes out) may take the block away
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    mov r15d, eax
    BLK_ROW rax, rax
    mov rax, [rax + BR_HIT]
    test rax, rax
    jz .go
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call rax
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    cmp eax, r15d
    je .go
    mov dword [breaking], 0
    mov dword [hit_delay], __float32__(0.25)
    jmp .done
.go:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    test eax, eax
    jz .stop
    mov r15d, eax
    BLK_ROW rax, rax
    mov rsi, rax
    movss xmm0, [rsi + BR_HARD]
    comiss xmm0, [f_zero]
    jb .no_crack                         ; unbreakable
    movss xmm0, [hit_delay]
    comiss xmm0, [f_zero]
    ja .no_crack
    mov ecx, r15d
    call interact_break_seconds
    comiss xmm0, [f_zero]
    jbe .harvest
    mulss xmm0, [f_ticks]                ; whole ticks
    subss xmm0, [f_eps]
    roundss xmm0, xmm0, 2
    divss xmm0, [f_ticks]
    movss LV(4), xmm0
    movss xmm0, [step_timer]
    subss xmm0, LV(0)
    movss [step_timer], xmm0
    comiss xmm0, [f_zero]
    ja .quiet
    mov dword [step_timer], __float32__(0.25)
    movzx ecx, byte [rsi + BR_MAT]
    add ecx, S_STEP
    mov edx, r12d
    mov r8d, r13d
    mov r9d, r14d
    call interact_sound
    mov rax, [interact_hit_fx]
    test rax, rax
    jz .quiet
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, [target_face]
    call rax
.quiet:
    cmp dword [p_swing], 0
    jne .swinging
    call ip_swing
.swinging:
    movss xmm0, LV(0)
    divss xmm0, LV(4)
    addss xmm0, [break_progress]
    movss [break_progress], xmm0
    comiss xmm0, [f_whole]
    jae .harvest
    mulss xmm0, [f_ten]
    cvttss2si eax, xmm0
    inc eax
    mov ecx, 10
    cmp eax, ecx
    cmovg eax, ecx
    mov [render_crack_stage], eax
    jmp .done
.harvest:
    call do_break
    mov dword [breaking], 0
    mov dword [break_progress], 0
    mov dword [render_crack_stage], 0
    mov dword [hit_delay], __float32__(0.25)
    call pick_target
    jmp .done
.stop:
    mov dword [breaking], 0
.no_crack:
    mov dword [render_crack_stage], 0
.done:
    PROC_END

; one blow at the aimed entity
ip_attack:
    PROC_BEGIN
    mov rbx, [target_entity]
    test rbx, rbx
    jz .done
    call inv_held
    mov rsi, rax
    mov edi, 1                           ; a fist
    xor r13d, r13d                       ; tool class
    movzx edx, word [rsi + ST_ID]
    cmp edx, I_FIRST
    jb .hit
    cmp edx, I_LAST
    ja .hit
    ITM_ROW rax, rdx
    movzx edi, byte [rax + IR_ATTACK]
    movzx r13d, byte [rax + IR_TOOL]
.hit:
    mov eax, [rbx + E_TYPE]
    cmp eax, NUM_ENT_TYPES
    jae .done
    ETY_ROW rax, rax
    mov rax, [rax + ETY_HURT]
    test rax, rax
    jz .done
    mov rcx, rbx
    mov edx, edi
    xor r8d, r8d                         ; no source entity
    mov dword [interact_blow], 1
    call rax
    mov dword [interact_blow], 0
    test eax, eax
    jz .done
    cmp dword [rbx + E_TYPE], ET_ZOMBIE
    jb .done                             ; only living things wear a tool
    mov edx, 1
    cmp r13d, TOOL_SWORD
    je .wear
    mov edx, 2
    cmp r13d, TOOL_PICK
    je .wear
    cmp r13d, TOOL_SHOVEL
    je .wear
    cmp r13d, TOOL_AXE
    jne .done
.wear:
    mov rcx, rsi
    call inv_wear
.done:
    PROC_END

; ---------------------------------------------------------------- placing
; eax = 0 if the player, a mob or primed TNT is where the solid block
; r9d (id | data << 8) at (ecx, edx, r8d) would be
interact_cell_free:
    PROC_BEGIN 64                        ; 0 block box, 24 other box
    movzx eax, r9b
    lea r10, [blk_flags]
    test dword [r10 + rax * 4], BF_SOLID
    jz .free
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov ecx, eax
    mov edx, r9d
    shr edx, 8
    lea r8, LV(0)
    call shapes_box
    mov eax, r12d
    sub eax, [world_origin_x]
    cvtsi2ss xmm0, eax
    movss xmm1, LV(0)
    addss xmm1, xmm0
    movss LV(0), xmm1
    addss xmm0, LV(12)
    movss LV(12), xmm0
    cvtsi2ss xmm0, r13d
    movss xmm1, LV(4)
    addss xmm1, xmm0
    movss LV(4), xmm1
    addss xmm0, LV(16)
    movss LV(16), xmm0
    mov eax, r14d
    sub eax, [world_origin_z]
    cvtsi2ss xmm0, eax
    movss xmm1, LV(8)
    addss xmm1, xmm0
    movss LV(8), xmm1
    addss xmm0, LV(20)
    movss LV(20), xmm0
    movss xmm0, [player_x]
    movaps xmm1, xmm0
    subss xmm0, [f_halfwidth]
    addss xmm1, [f_halfwidth]
    movss LV(24), xmm0
    movss LV(36), xmm1
    movss xmm0, [player_y]
    movss LV(28), xmm0
    addss xmm0, [f_height]
    movss LV(40), xmm0
    movss xmm0, [player_z]
    movaps xmm1, xmm0
    subss xmm0, [f_halfwidth]
    addss xmm1, [f_halfwidth]
    movss LV(32), xmm0
    movss LV(44), xmm1
    lea rcx, LV(0)
    lea rdx, LV(24)
    call ip_overlap
    test eax, eax
    jnz .taken
    lea rbx, [entities]
    xor esi, esi
.entity:
    mov eax, [rbx + E_FLAGS]
    test eax, EF_ACTIVE
    jz .next
    test eax, EF_DEAD
    jnz .next
    mov eax, [rbx + E_TYPE]
    cmp eax, ET_TNT
    je .check
    cmp eax, ET_ZOMBIE                   ; items, arrows, pictures: no
    jb .next
    cmp eax, NUM_ENT_TYPES
    jae .next
.check:
    mov rcx, rbx
    lea rdx, LV(24)
    call ip_entity_box
    lea rcx, LV(0)
    lea rdx, LV(24)
    call ip_overlap
    test eax, eax
    jnz .taken
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .entity
.free:
    mov eax, 1
    jmp .done
.taken:
    xor eax, eax
.done:
    PROC_END

; put block r9d (id | data << 8) into cell (ecx, edx, r8d) the way the player
; does; ARG(5) = the clicked face
interact_place_at:
    PROC_BEGIN 16                        ; 0 face
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov r15d, r9d
    mov eax, ARG(5)
    mov LV(0), eax
    cmp edx, WORLD_H
    jae .no
    call world_is_loaded
    test eax, eax
    jz .no
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_REPLACEABLE
    jz .no
    movzx eax, r15b
    BLK_ROW rax, rax
    mov rax, [rax + BR_CANPLACE]
    test rax, rax
    jz .allowed
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, LV(0)
    call rax
    test eax, eax
    jz .no
.allowed:
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, r15d
    call interact_cell_free
    test eax, eax
    jz .no
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, r15d
    call set_block
    test eax, eax
    jz .no
    movzx eax, r15b
    BLK_ROW rax, rax
    movzx ecx, byte [rax + BR_MAT]
    add ecx, S_DIG
    mov edx, r12d
    mov r8d, r13d
    mov r9d, r14d
    call interact_sound
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; place the held block against the targeted face and use one up
do_place:
    PROC_BEGIN 16
    cmp dword [target_valid], 0
    je .done
    call inv_held
    mov rsi, rax
    movzx r15d, word [rsi + ST_ID]
    test r15d, r15d
    jz .done
    cmp r15d, I_FIRST
    jae .done                            ; items place through IR_USE
    mov r12d, [place_x]
    mov r13d, [place_y]
    mov r14d, [place_z]
    xor ebx, ebx                         ; data
    cmp r15d, B_TORCH
    jne .not_torch
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, [target_face]
    call itemuse_torch_face
    mov ebx, eax
.not_torch:
    cmp r15d, B_LADDER
    jne .data_known
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, [target_face]
    call itemuse_ladder_face
    mov ebx, eax
.data_known:
    mov eax, [target_face]
    mov [rsp + 32], eax
    mov ecx, r12d
    mov edx, r13d
    mov r8d, r14d
    mov r9d, ebx
    shl r9d, 8
    or r9d, r15d
    call interact_place_at
    test eax, eax
    jz .done
    mov rcx, rsi
    mov edx, 1
    call inv_take
.done:
    PROC_END

; one press of the use button
ip_use:
    PROC_BEGIN
    call ip_swing
    call inv_held                    ; what is held before the use
    movzx ecx, byte [rax + ST_COUNT]
    mov [use_count], ecx
    mov ecx, [slot]
    mov [use_slot], ecx
    mov r15d, HIT_ENTITY
    cmp qword [target_entity], 0
    jne .kind_known
    mov r15d, HIT_NONE
    cmp dword [target_valid], 0
    je .kind_known
    mov r15d, HIT_BLOCK
    mov ecx, [target_x]
    mov edx, [target_y]
    mov r8d, [target_z]
    call get_block
    BLK_ROW rax, rax
    mov rax, [rax + BR_USE]
    test rax, rax
    jz .kind_known
    mov ecx, [target_x]
    mov edx, [target_y]
    mov r8d, [target_z]
    call rax
    test eax, eax
    jnz .done                            ; handled: nothing else happens
.kind_known:
    call inv_held
    mov rsi, rax
    movzx ebx, word [rsi + ST_ID]
    test ebx, ebx
    jz .done
    cmp ebx, I_FIRST
    jb .block
    cmp ebx, I_LAST
    ja .done
    ITM_ROW rax, rbx
    mov rax, [rax + IR_USE]
    test rax, rax
    jz .done
    mov rcx, rsi
    mov edx, [target_face]
    mov r8d, r15d
    call rax
    jmp .done
.block:
    cmp r15d, HIT_BLOCK
    jne .done
    call do_place
.done:
    ; a use that took some of the stack: it comes up again (1.12)
    mov eax, [slot]
    cmp eax, [use_slot]
    jne .out
    call inv_held
    movzx eax, byte [rax + ST_COUNT]
    test eax, eax
    jz .out
    cmp eax, [use_count]
    jae .out
    call view_reequip
.out:
    PROC_END

; middle click: select the hotbar slot holding the aimed-at block
do_pick:
    PROC_BEGIN
    cmp dword [target_valid], 0
    je .done
    mov ecx, [target_x]
    mov edx, [target_y]
    mov r8d, [target_z]
    call get_block
    mov ebx, eax
    call ip_find_hotbar
    jns .found
    ; blocks that are held under another id
    lea rsi, [pick_as]
.alias:
    movzx eax, word [rsi]
    test eax, eax
    jz .done
    cmp eax, ebx
    je .other
    add rsi, 4
    jmp .alias
.other:
    movzx ebx, word [rsi + 2]
    call ip_find_hotbar
    js .done
.found:
    mov [slot], ecx
    mov dword [name_timer], __float32__(2.0)
.done:
    PROC_END

; ecx = hotbar slot holding id ebx, sign flag set when none. leaf
ip_find_hotbar:
    lea rax, [inv_main]
    xor ecx, ecx
.find:
    cmp [rax + rcx * STACK_SIZE + ST_ID], bx
    je .found
    inc ecx
    cmp ecx, INV_HOTBAR
    jb .find
    mov ecx, -1
.found:
    test ecx, ecx
    ret

; RESET: no block half broken, no button held over from another world
interact_reset:
    xor eax, eax
    mov [breaking], eax
    mov [break_progress], eax
    mov [hit_delay], eax
    mov [step_timer], eax
    mov [use_timer], eax
    mov [interact_blow], eax
    mov [render_crack_stage], eax
    ret
RESET interact_reset

; per frame while playing: aim, then attack / break, use, pick
interact_update:
    PROC_BEGIN 16
    movss LV(0), xmm0
    cmp dword [p_dead], 0
    jne .idle
    movss xmm0, [hit_delay]
    subss xmm0, LV(0)
    movss [hit_delay], xmm0
    movss xmm0, [use_timer]
    subss xmm0, LV(0)
    movss [use_timer], xmm0
    movss xmm0, [p_swing]
    comiss xmm0, [f_zero]
    jbe .aim
    movss xmm1, LV(0)
    mulss xmm1, [f_swing_rate]
    addss xmm0, xmm1
    comiss xmm0, [f_one]
    jb .swing_set
    xorps xmm0, xmm0
.swing_set:
    movss [p_swing], xmm0
.aim:
    call pick_target
    cmp dword [click_l], 0
    je .held
    call ip_swing
    mov dword [hit_delay], 0             ; a new press works at once
    mov dword [breaking], 0
    call ip_attack
.held:
    mov eax, [mouse_l]
    or eax, [click_l]
    jz .released
    cmp dword [target_valid], 0
    je .released
    movss xmm0, LV(0)
    call ip_mine
    jmp .right
.released:
    mov dword [breaking], 0
    mov dword [break_progress], 0
    mov dword [render_crack_stage], 0
.right:
    cmp dword [click_r], 0
    jne .use
    cmp dword [mouse_r], 0
    je .middle
    movss xmm0, [use_timer]
    comiss xmm0, [f_zero]
    ja .middle
.use:
    mov dword [use_timer], __float32__(0.25)
    call ip_use
    call pick_target
.middle:
    cmp dword [click_m], 0
    je .done
    call do_pick
    jmp .done
.idle:
    mov dword [target_valid], 0
    mov qword [target_entity], 0
    mov dword [breaking], 0
    mov dword [render_crack_stage], 0
.done:
    PROC_END

section .rdata
; target face for each axis: [entered stepping +, entered stepping -]
face_of_axis: db 4, 5, 0, 1, 2, 3
align 2
pick_as:      dw B_DOOR, I_DOOR,  B_SIGN, I_SIGN,  B_CROPS, I_SEEDS
              dw B_GRASS, B_DIRT,  B_DOUBLE_SLAB, B_SLAB,  B_BEDROCK, B_STONE
              dw B_FURNACE_LIT, B_FURNACE,  0, 0
