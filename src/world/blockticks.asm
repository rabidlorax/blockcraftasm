; Blockcraft ASM - what blocks do on their own: sand and gravel, grass,
; saplings, flowers, mushrooms, leaves, farmland and wheat.
; Owner: P13 BLOCKTICKS.
;
; Interface for other packages (Win64, x y z absolute):
;   blockticks_till(ecx x, edx y, r8d z) -> eax 1 if grass or dirt with air
;       above became farmland (tilled grass sometimes gives seeds): the hoe
;   blockticks_drop_block(ecx x, edx y, r8d z, r9d id | data << 8)
;       spawn what that block drops (its BR_DROPS, else the registry columns)
;   blockticks_spawn_item(ecx x, edx y, r8d z, r9d id)  one item entity
;   blockticks_grow_tree(ecx x, edx y, r8d z) -> eax 1 if a tree grew with
;       its lowest log at (x, y, z)
;   blockticks_growth_rate(ecx x, edx y, r8d z) -> eax wheat growth rate * 16
;   blockticks_walk()   TICK hook: walking players and mobs trample farmland
;   blockticks_spawn_fn qword, = itement_spawn (tests swap in a recorder)
;
; Block data: farmland = moisture 0..7 (0 dry), crops = stage 0..7,
; sapling = age 0..15.
;
; Sand and gravel move at once. A falling block tells its neighbours, which
; may make more blocks fall, so falls go through a queue instead of
; recursing (a floating sand layer can be thousands of blocks).
%include "common.inc"

global blockticks_till, blockticks_drop_block, blockticks_spawn_item
global blockticks_grow_tree, blockticks_growth_rate, blockticks_walk
global blockticks_spawn_fn

%define FALL_MAX    4096                 ; queued positions (power of two)
%define SOAK_RANGE  4                    ; water moistens farmland this far

; ecx, edx, r8d = (r12d + dx, r13d + dy, r14d + dz)
%macro OFFS 3
    lea ecx, [r12 + (%1)]
    lea edx, [r13 + (%2)]
    lea r8d, [r14 + (%3)]
%endmacro

; frame + the cell (ecx, edx, r8d) in r12d, r13d, r14d
%macro CELL_PROC 0
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
%endmacro

; install callback proc for block id
%macro INSTALL 3
    dd %1, %2
    dq %3
%endmacro

INIT blockticks_init
TICK blockticks_walk
RESET blockticks_reset

section .data
align 8
blockticks_spawn_fn:  dq itement_spawn

section .rdata align=8
cb_table:
    INSTALL B_SAND,       BR_ADDED,    gravity_changed
    INSTALL B_SAND,       BR_NEIGHBOR, gravity_changed
    INSTALL B_SAND,       BR_STICK,    gravity_changed
    INSTALL B_GRAVEL,     BR_ADDED,    gravity_changed
    INSTALL B_GRAVEL,     BR_NEIGHBOR, gravity_changed
    INSTALL B_GRAVEL,     BR_STICK,    gravity_changed
    INSTALL B_GRASS,      BR_RTICK,    grass_tick
    INSTALL B_SAPLING,    BR_RTICK,    sapling_tick
    INSTALL B_SAPLING,    BR_NEIGHBOR, plant_check
    INSTALL B_SAPLING,    BR_CANPLACE, soil_canplace
    INSTALL B_DANDELION,  BR_RTICK,    plant_check
    INSTALL B_DANDELION,  BR_NEIGHBOR, plant_check
    INSTALL B_DANDELION,  BR_CANPLACE, soil_canplace
    INSTALL B_ROSE,       BR_RTICK,    plant_check
    INSTALL B_ROSE,       BR_NEIGHBOR, plant_check
    INSTALL B_ROSE,       BR_CANPLACE, soil_canplace
    INSTALL B_MUSH_BROWN, BR_RTICK,    plant_check
    INSTALL B_MUSH_BROWN, BR_NEIGHBOR, plant_check
    INSTALL B_MUSH_BROWN, BR_CANPLACE, mushroom_canplace
    INSTALL B_MUSH_RED,   BR_RTICK,    plant_check
    INSTALL B_MUSH_RED,   BR_NEIGHBOR, plant_check
    INSTALL B_MUSH_RED,   BR_CANPLACE, mushroom_canplace
    INSTALL B_LEAVES,     BR_RTICK,    leaves_tick
    INSTALL B_FARMLAND,   BR_RTICK,    farmland_tick
    INSTALL B_FARMLAND,   BR_NEIGHBOR, farmland_neighbor
    INSTALL B_CROPS,      BR_RTICK,    crops_tick
    INSTALL B_CROPS,      BR_NEIGHBOR, plant_check
    INSTALL B_CROPS,      BR_CANPLACE, crops_canplace
    INSTALL B_CROPS,      BR_DROPS,    crops_drops
    dd -1

; the eight cells around a crop: dx, dz, 1 = beside on x, 2 = on z, 4 = corner
crop_ring:
    db -1, 0, 1,   1, 0, 1,    0, -1, 2,   0, 1, 2
    db -1, -1, 4,  1, -1, 4,   -1, 1, 4,   1, 1, 4

align 4
f_half:       dd 0.5
f_lift:       dd 0.3
f_one:        dd 1.0
f_teleport:   dd 5.0                     ; a bigger move in a tick is no walk
f_stride:     dd 0.6                     ; steps per block walked
f_feet:       dd 0.2                     ; the block stepped on is this far down

section .bss
alignb 4
fall_queue:   resd FALL_MAX * 3
fall_head:    resd 1
fall_tail:    resd 1
fall_busy:    resd 1
last_x:       resd 1                     ; player at the previous tick
last_z:       resd 1
last_ox:      resd 1
last_oz:      resd 1
walk_dist:    resd 1
mob_uid:      resd ENT_MAX
mob_dist:     resd ENT_MAX

section .text

; RESET: no sand in the air, nobody has walked anywhere
blockticks_reset:
    push rdi
    xor eax, eax
    mov [fall_head], eax
    mov [fall_tail], eax
    mov [fall_busy], eax
    mov [walk_dist], eax
    ; "last seen" far away: the first tick measures a jump, not a walk
    mov dword [last_ox], 0x40000000
    lea rdi, [mob_uid]
    mov ecx, ENT_MAX
    rep stosd
    lea rdi, [mob_dist]
    mov ecx, ENT_MAX
    rep stosd
    pop rdi
    ret

blockticks_init:
    PROC_BEGIN
    lea rsi, [cb_table]
.next:
    mov ecx, [rsi]
    cmp ecx, -1
    je .done
    mov edx, [rsi + 4]
    mov r8, [rsi + 8]
    call blk_set_cb
    add rsi, 16
    jmp .next
.done:
    PROC_END

; ================================================================ drops
; one item of id r9d, popped out of the cell (ecx, edx, r8d)
blockticks_spawn_item:
    CELL_PROC
    mov eax, r12d
    sub eax, [world_origin_x]
    cvtsi2ss xmm0, eax
    addss xmm0, [f_half]
    movss [itement_pos], xmm0
    cvtsi2ss xmm0, r13d
    addss xmm0, [f_lift]
    movss [itement_pos + 4], xmm0
    mov eax, r14d
    sub eax, [world_origin_z]
    cvtsi2ss xmm0, eax
    addss xmm0, [f_half]
    movss [itement_pos + 8], xmm0
    mov ecx, r9d
    mov edx, 1
    xor r8d, r8d
    xorps xmm3, xmm3
    call [blockticks_spawn_fn]
    PROC_END

; what the block r9d (id | data << 8) leaves behind at (ecx, edx, r8d)
blockticks_drop_block:
    CELL_PROC
    movzx eax, r9b
    shr r9d, 8
    mov r15d, r9d                    ; data
    BLK_ROW rsi, rax
    mov rax, [rsi + BR_DROPS]
    test rax, rax
    jz .columns
    OFFS 0, 0, 0
    mov r9d, r15d
    call rax
    jmp .done
.columns:
    movzx ebx, word [rsi + BR_DROP]
    test ebx, ebx
    jz .done
    movzx edi, byte [rsi + BR_DCHANCE]
    test edi, edi
    jz .sure
    mov ecx, 100
    call rng_range
    cmp eax, edi
    jae .done
.sure:
    movzx edi, byte [rsi + BR_DMIN]
    movzx eax, byte [rsi + BR_DMAX]
    sub eax, edi
    jle .item
    lea ecx, [rax + 1]
    call rng_range
    add edi, eax
.item:
    test edi, edi
    jz .done
    OFFS 0, 0, 0
    mov r9d, ebx
    call blockticks_spawn_item
    dec edi
    jmp .item
.done:
    PROC_END

; remove the block at (ecx, edx, r8d), tell the neighbours, drop what it was
pop_block:
    CELL_PROC
    call get_block
    test eax, eax
    jz .done
    mov ebx, eax
    OFFS 0, 0, 0
    call get_data
    shl eax, 8
    or ebx, eax
    OFFS 0, 0, 0
    xor r9d, r9d
    call set_block
    OFFS 0, 0, 0
    mov r9d, ebx
    call blockticks_drop_block
.done:
    PROC_END

; eax = 1 if every chunk within edx blocks (< 16) of column (ecx, r8d) is
; loaded
area_loaded:
    CELL_PROC                        ; r12d x, r13d range, r14d z
    mov ebx, 3                       ; the four corners
.corner:
    mov eax, r13d
    test ebx, 1
    jnz .x
    neg eax
.x:
    lea ecx, [r12 + rax]
    mov eax, r13d
    test ebx, 2
    jnz .z
    neg eax
.z:
    lea r8d, [r14 + rax]
    call world_is_loaded
    test eax, eax
    jz .done
    dec ebx
    jns .corner
    mov eax, 1
.done:
    PROC_END

; ================================================================ gravity
; BR_ADDED / BR_NEIGHBOR / BR_STICK of sand and gravel: queue the cell; the
; outermost call empties the queue
gravity_changed:
    mov eax, [fall_tail]
    mov r9d, eax
    sub r9d, [fall_head]
    cmp r9d, FALL_MAX
    jae .full
    and eax, FALL_MAX - 1
    lea rax, [rax + rax * 2]
    lea r10, [fall_queue]
    mov [r10 + rax * 4], ecx
    mov [r10 + rax * 4 + 4], edx
    mov [r10 + rax * 4 + 8], r8d
    inc dword [fall_tail]
    cmp dword [fall_busy], 0
    je fall_drain
    ret
.full:
    mov r9d, 1                       ; try again next tick
    jmp sched_add

fall_drain:
    PROC_BEGIN
    mov dword [fall_busy], 1
.next:
    mov eax, [fall_head]
    cmp eax, [fall_tail]
    je .done
    and eax, FALL_MAX - 1
    lea rax, [rax + rax * 2]
    lea r10, [fall_queue]
    mov ecx, [r10 + rax * 4]
    mov edx, [r10 + rax * 4 + 4]
    mov r8d, [r10 + rax * 4 + 8]
    inc dword [fall_head]
    call fall_one
    jmp .next
.done:
    mov dword [fall_busy], 0
    PROC_END

; move the sand or gravel at (ecx, edx, r8d) straight down to where it lands
fall_one:
    CELL_PROC
    call get_block
    mov ebx, eax
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_GRAVITY
    jz .done
    mov r15d, r13d                   ; landing height
.down:
    test r15d, r15d
    jle .landed
    mov ecx, r12d
    lea edx, [r15 - 1]
    mov r8d, r14d
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_REPLACEABLE   ; air, liquids, fire
    jz .landed
    dec r15d
    jmp .down
.landed:
    cmp r15d, r13d
    je .done
    OFFS 0, 0, 0
    call get_data
    shl eax, 8
    mov esi, ebx
    or esi, eax                      ; id | data << 8
    OFFS 0, 0, 0
    xor r9d, r9d
    call world_set
    mov ecx, r12d
    mov edx, r15d
    mov r8d, r14d
    mov r9d, esi
    call world_set
    mov ecx, r12d
    mov edx, r15d
    mov r8d, r14d
    mov r9d, ebx
    call world_notify
    OFFS 0, 0, 0
    xor r9d, r9d
    call world_notify
.done:
    PROC_END

; ================================================================ grass
grass_tick:
    CELL_PROC
    OFFS 0, 1, 0
    call get_block
    mov ebx, eax                     ; the block on top
    OFFS 0, 1, 0
    call light_level_at
    cmp eax, 4
    jge .lit
    lea rcx, [blk_opacity]
    cmp byte [rcx + rbx], 2
    jbe .done                        ; merely dark (night)
    mov ecx, 4
    call rng_range
    test eax, eax
    jnz .done
    OFFS 0, 0, 0
    mov r9d, B_DIRT
    call set_block
    jmp .done
.lit:
    cmp eax, 9
    jl .done
    ; spread: x and z -1..1, y -3..1
    mov ecx, 3
    call rng_range
    lea r15d, [r12 + rax - 1]
    mov ecx, 5
    call rng_range
    lea esi, [r13 + rax - 3]
    mov ecx, 3
    call rng_range
    lea edi, [r14 + rax - 1]
    mov ecx, r15d
    mov edx, esi
    mov r8d, edi
    call get_block
    cmp eax, B_DIRT
    jne .done
    mov ecx, r15d
    lea edx, [rsi + 1]
    mov r8d, edi
    call get_block
    lea rcx, [blk_opacity]
    cmp byte [rcx + rax], 2
    ja .done
    mov ecx, r15d
    lea edx, [rsi + 1]
    mov r8d, edi
    call light_level_at
    cmp eax, 4
    jl .done
    mov ecx, r15d
    mov edx, esi
    mov r8d, edi
    mov r9d, B_GRASS
    call set_block
.done:
    PROC_END

; ================================================================ plants
; eax = 1 if the plant at (ecx, edx, r8d) may stay: flowers, saplings and
; wheat need their soil and light (8, or 4 under the open sky), mushrooms an
; opaque block and no bright light. The light is the cell's own, as by day:
; night takes nothing from it (or every flower under a tree would drop at dusk
; and mushrooms would live in the open until morning)
can_stay:
    CELL_PROC
    call get_block
    mov ebx, eax                     ; the plant
    OFFS 0, -1, 0
    call get_block
    mov esi, eax                     ; the ground
    OFFS 0, 0, 0
    call get_light                   ; sky << 4 | block
    mov edi, eax
    shr edi, 4
    and eax, 15
    cmp eax, edi
    cmovg edi, eax
    cmp ebx, B_MUSH_BROWN
    je .mushroom
    cmp ebx, B_MUSH_RED
    je .mushroom
    cmp esi, B_FARMLAND
    je .light
    cmp ebx, B_CROPS
    je .no
    cmp esi, B_GRASS
    je .light
    cmp esi, B_DIRT
    jne .no
.light:
    cmp edi, 8
    jge .yes
    cmp edi, 4
    jl .no
    mov ecx, r12d
    mov r8d, r14d
    call world_hmap_get
    cmp r13d, eax
    jl .no
    jmp .yes
.mushroom:
    lea rcx, [blk_flags]
    test dword [rcx + rsi * 4], BF_OPAQUE
    jz .no
    cmp edi, 13
    jg .no
.yes:
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; BR_NEIGHBOR of every plant, BR_RTICK of flowers and mushrooms
plant_check:
    CELL_PROC
    call can_stay
    test eax, eax
    jnz .done
    OFFS 0, 0, 0
    call pop_block
.done:
    PROC_END

; ground under (ecx, edx, r8d): eax = its id. keeps ecx, edx, r8d. leaf
%macro GROUND 0
    sub rsp, 40
    dec edx
    call get_block
    inc edx
    add rsp, 40
%endmacro

; BR_CANPLACE: flowers and saplings
soil_canplace:
    GROUND
    cmp eax, B_GRASS
    je .yes
    cmp eax, B_DIRT
    je .yes
    cmp eax, B_FARMLAND
    je .yes
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

mushroom_canplace:
    GROUND
    lea r9, [blk_flags]
    test dword [r9 + rax * 4], BF_OPAQUE
    setnz al
    movzx eax, al
    ret

crops_canplace:
    GROUND
    cmp eax, B_FARMLAND
    sete al
    movzx eax, al
    ret

; ================================================================ saplings
sapling_tick:
    CELL_PROC
    call can_stay
    test eax, eax
    jnz .stays
    OFFS 0, 0, 0
    call pop_block
    jmp .done
.stays:
    OFFS 0, 1, 0
    call light_level_at
    cmp eax, 9
    jl .done
    mov ecx, 5
    call rng_range
    test eax, eax
    jnz .done
    OFFS 0, 0, 0
    call get_data
    cmp eax, 15
    jae .grow
    lea r9d, [rax + 1]
    OFFS 0, 0, 0
    call world_set_data
    jmp .done
.grow:
    OFFS 0, 0, 0
    call blockticks_grow_tree
    test eax, eax
    jnz .done
    OFFS 0, 0, 0                       ; no room: start over
    xor r9d, r9d
    call world_set_data
.done:
    PROC_END

; a normal small tree: trunk 4..6 on grass or dirt, two leaf layers of
; radius 2 under two of radius 1. eax = 0 (nothing changed) without room
blockticks_grow_tree:
    CELL_PROC
    mov ecx, 3
    call rng_range
    lea r15d, [rax + 4]              ; trunk height
    cmp r13d, 1
    jl .no
    lea eax, [r13 + r15 + 1]
    cmp eax, WORLD_H
    jge .no
    OFFS 0, -1, 0
    call get_block
    cmp eax, B_GRASS
    je .ground
    cmp eax, B_DIRT
    jne .no
.ground:
    mov ecx, r12d
    mov edx, 2
    mov r8d, r14d
    call area_loaded
    test eax, eax
    jz .no
    ; room: only air and leaves where the tree will be
    xor ebx, ebx                     ; height above the base
.room_y:
    xor ebp, ebp                     ; radius of this height
    test ebx, ebx
    jz .radius
    mov ebp, 1
    lea eax, [r15 - 1]
    cmp ebx, eax
    jl .radius
    mov ebp, 2
.radius:
    mov esi, ebp
    neg esi
.room_z:
    mov edi, ebp
    neg edi
.room_x:
    mov eax, ebx
    or eax, edi
    or eax, esi
    jz .room_next                    ; the sapling itself
    lea ecx, [r12 + rdi]
    lea edx, [r13 + rbx]
    lea r8d, [r14 + rsi]
    cmp edx, WORLD_H
    jge .no
    call get_block
    test eax, eax
    jz .room_next
    cmp eax, B_LEAVES
    jne .no
.room_next:
    inc edi
    cmp edi, ebp
    jle .room_x
    inc esi
    cmp esi, ebp
    jle .room_z
    inc ebx
    lea eax, [r15 + 1]
    cmp ebx, eax
    jle .room_y

    OFFS 0, -1, 0
    mov r9d, B_DIRT
    call world_set
    ; crown: layers -3..0 relative to the top of the trunk + 1
    mov ebx, -3
.layer:
    mov ebp, 1
    cmp ebx, -2
    jg .leaf_radius
    mov ebp, 2
.leaf_radius:
    mov esi, ebp
    neg esi
.leaf_z:
    mov edi, ebp
    neg edi
.leaf_x:
    mov eax, edi
    cdq
    xor eax, edx
    sub eax, edx
    cmp eax, ebp
    jne .put
    mov eax, esi
    cdq
    xor eax, edx
    sub eax, edx
    cmp eax, ebp
    jne .put
    test ebx, ebx
    jz .leaf_next                    ; top layer: never the corners
    mov ecx, 2
    call rng_range
    test eax, eax
    jz .leaf_next
.put:
    lea ecx, [r12 + rdi]
    lea edx, [r13 + r15]
    add edx, ebx
    lea r8d, [r14 + rsi]
    call get_block
    lea r9, [blk_flags]
    test dword [r9 + rax * 4], BF_OPAQUE
    jnz .leaf_next
    mov r9d, B_LEAVES
    call world_set
.leaf_next:
    inc edi
    cmp edi, ebp
    jle .leaf_x
    inc esi
    cmp esi, ebp
    jle .leaf_z
    inc ebx
    cmp ebx, 0
    jle .layer
    ; trunk
    xor ebx, ebx
.trunk:
    OFFS 0, rbx, 0
    call get_block
    test eax, eax
    jz .log
    cmp eax, B_LEAVES
    je .log
    cmp eax, B_SAPLING
    jne .trunk_next
.log:
    mov r9d, B_LOG
    call world_set
.trunk_next:
    inc ebx
    cmp ebx, r15d
    jl .trunk
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; ================================================================ leaves
; a leaf stays if it rests on a solid or leaf block, or a log is in the
; 5 x 2 x 5 box beside and below it; else it decays (and may leave a sapling)
leaves_tick:
    CELL_PROC
    OFFS 0, -1, 0
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_SOLID
    jnz .done
    mov ecx, r12d
    mov edx, 2
    mov r8d, r14d
    call area_loaded                 ; a log may sit in a missing chunk
    test eax, eax
    jz .done
    mov ebx, -1                      ; dy
.y:
    mov esi, -2                      ; dz
.z:
    mov edi, -2                      ; dx
.x:
    OFFS rdi, rbx, rsi
    call get_block
    cmp eax, B_LOG
    je .done
    inc edi
    cmp edi, 2
    jle .x
    inc esi
    cmp esi, 2
    jle .z
    inc ebx
    cmp ebx, 0
    jle .y
    OFFS 0, 0, 0
    call pop_block
.done:
    PROC_END

; ================================================================ farmland
farmland_tick:
    CELL_PROC
    mov ecx, 5
    call rng_range
    test eax, eax
    jnz .done
    mov ecx, r12d
    mov edx, SOAK_RANGE
    mov r8d, r14d
    call area_loaded                 ; do not dry out beside a missing chunk
    test eax, eax
    jz .done
    xor ebx, ebx                     ; dy 0..1
.y:
    mov esi, -SOAK_RANGE
.z:
    mov edi, -SOAK_RANGE
.x:
    OFFS rdi, rbx, rsi
    call get_block
    cmp eax, B_WATER_FLOW
    je .wet
    cmp eax, B_WATER
    je .wet
    cmp eax, B_WATER_SPRING
    je .wet
    inc edi
    cmp edi, SOAK_RANGE
    jle .x
    inc esi
    cmp esi, SOAK_RANGE
    jle .z
    inc ebx
    cmp ebx, 1
    jle .y
    OFFS 0, 0, 0
    call get_data
    test eax, eax
    jz .dry
    lea r9d, [rax - 1]
    OFFS 0, 0, 0
    call world_set_data
    jmp .done
.dry:
    OFFS 0, 1, 0
    call get_block
    cmp eax, B_CROPS
    je .done
    OFFS 0, 0, 0
    mov r9d, B_DIRT
    call set_block
    jmp .done
.wet:
    OFFS 0, 0, 0
    mov r9d, 7
    call world_set_data
.done:
    PROC_END

; covered by something solid: back to dirt
farmland_neighbor:
    CELL_PROC
    OFFS 0, 1, 0
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_SOLID
    jz .done
    OFFS 0, 0, 0
    mov r9d, B_DIRT
    call set_block
.done:
    PROC_END

; the hoe: eax 1 if the block became farmland
blockticks_till:
    CELL_PROC
    call get_block
    mov ebx, eax
    cmp ebx, B_GRASS
    je .soil
    cmp ebx, B_DIRT
    jne .no
.soil:
    OFFS 0, 1, 0
    call get_block
    test eax, eax
    jnz .no
    OFFS 0, 0, 0
    mov r9d, B_FARMLAND
    call set_block
    test eax, eax
    jz .no
    cmp ebx, B_GRASS
    jne .yes
    mov ecx, 8
    call rng_range
    test eax, eax
    jnz .yes
    OFFS 0, 1, 0
    mov r9d, I_SEEDS
    call blockticks_spawn_item
.yes:
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; ================================================================ wheat
; growth rate * 16 of the crop at (ecx, edx, r8d), the Java rule: 1, plus 1
; for dry or 3 for wet farmland below, a quarter of that for each of the
; eight around; halved when wheat is packed (a corner, or both directions)
blockticks_growth_rate:
    CELL_PROC
    mov r15d, 16
    mov esi, -1                      ; dz
.z:
    mov edi, -1                      ; dx
.x:
    OFFS rdi, -1, rsi
    call get_block
    cmp eax, B_FARMLAND
    jne .next
    OFFS rdi, -1, rsi
    call get_data
    mov ebx, 16
    test eax, eax
    jz .moist_done
    mov ebx, 48
.moist_done:
    mov eax, edi
    or eax, esi
    jz .add
    shr ebx, 2
.add:
    add r15d, ebx
.next:
    inc edi
    cmp edi, 1
    jle .x
    inc esi
    cmp esi, 1
    jle .z
    ; neighbouring wheat
    xor ebx, ebx                     ; bits of the kinds seen
    xor esi, esi
.ring:
    lea rax, [crop_ring]
    lea rax, [rax + rsi]
    movsx ecx, byte [rax]
    movsx r8d, byte [rax + 1]
    movzx edi, byte [rax + 2]
    add ecx, r12d
    mov edx, r13d
    add r8d, r14d
    call get_block
    cmp eax, B_CROPS
    jne .ring_next
    or ebx, edi
.ring_next:
    add esi, 3
    cmp esi, 8 * 3
    jb .ring
    test ebx, 4
    jnz .halve
    and ebx, 3
    cmp ebx, 3
    jne .done
.halve:
    shr r15d, 1
.done:
    mov eax, r15d
    PROC_END

crops_tick:
    CELL_PROC
    call can_stay
    test eax, eax
    jnz .stays
    OFFS 0, 0, 0
    call pop_block
    jmp .done
.stays:
    OFFS 0, 1, 0
    call light_level_at
    cmp eax, 9
    jl .done
    OFFS 0, 0, 0
    call get_data
    cmp eax, 7
    jae .done
    mov ebx, eax
    OFFS 0, 0, 0
    call blockticks_growth_rate
    mov ecx, eax
    mov eax, 100 * 16
    xor edx, edx
    div ecx
    mov ecx, eax                     ; one chance in 100 / rate
    call rng_range
    test eax, eax
    jnz .done
    lea r9d, [rbx + 1]
    OFFS 0, 0, 0
    call world_set_data
.done:
    PROC_END

; BR_DROPS: ripe wheat (stage 7) gives 1 wheat and 0..3 seeds, younger none
crops_drops:
    CELL_PROC
    cmp r9d, 7
    jl .done
    OFFS 0, 0, 0
    mov r9d, I_WHEAT
    call blockticks_spawn_item
    mov ebx, 3
.seed:
    mov ecx, 15
    call rng_range
    cmp eax, 7
    ja .next
    OFFS 0, 0, 0
    mov r9d, I_SEEDS
    call blockticks_spawn_item
.next:
    dec ebx
    jnz .seed
.done:
    PROC_END

; ================================================================ trampling
; a step lands on (ecx, edx, r8d): farmland turns to dirt one time in four
step_on:
    CELL_PROC
    call get_block
    cmp eax, B_FARMLAND
    jne .done
    mov ecx, 4
    call rng_range
    test eax, eax
    jnz .done
    OFFS 0, 0, 0
    mov r9d, B_DIRT
    call set_block
.done:
    PROC_END

; step_on the block under the feet at rcx (x, y, z floats, relative)
step_at:
    PROC_BEGIN
    mov rbx, rcx
    movss xmm0, [rbx]
    roundss xmm0, xmm0, 1
    cvttss2si ecx, xmm0
    add ecx, [world_origin_x]
    movss xmm0, [rbx + 4]
    subss xmm0, [f_feet]
    roundss xmm0, xmm0, 1
    cvttss2si edx, xmm0
    movss xmm0, [rbx + 8]
    roundss xmm0, xmm0, 1
    cvttss2si r8d, xmm0
    add r8d, [world_origin_z]
    call step_on
    PROC_END

; every tick: add up what the player and each mob walked on the ground, and
; take a step each time that passes one
blockticks_walk:
    PROC_BEGIN
    movss xmm0, [player_x]
    subss xmm0, [last_x]
    mov eax, [world_origin_x]
    sub eax, [last_ox]
    cvtsi2ss xmm1, eax
    addss xmm0, xmm1
    movss xmm2, [player_z]
    subss xmm2, [last_z]
    mov eax, [world_origin_z]
    sub eax, [last_oz]
    cvtsi2ss xmm1, eax
    addss xmm2, xmm1
    mulss xmm0, xmm0
    mulss xmm2, xmm2
    addss xmm0, xmm2
    sqrtss xmm0, xmm0                ; horizontal distance this tick
    mov eax, [player_x]
    mov [last_x], eax
    mov eax, [player_z]
    mov [last_z], eax
    mov eax, [world_origin_x]
    mov [last_ox], eax
    mov eax, [world_origin_z]
    mov [last_oz], eax
    comiss xmm0, [f_teleport]
    ja .mobs
    cmp dword [on_ground], 0
    je .mobs
    cmp dword [flying], 0
    jne .mobs
    cmp dword [p_dead], 0
    jne .mobs
    mulss xmm0, [f_stride]
    addss xmm0, [walk_dist]
    movss [walk_dist], xmm0
    comiss xmm0, [f_one]
    jb .mobs
    subss xmm0, [f_one]
    movss [walk_dist], xmm0
    lea rcx, [player_x]
    call step_at
.mobs:
    lea rbx, [entities]
    xor esi, esi
.mob:
    mov eax, [rbx + E_FLAGS]
    and eax, EF_ACTIVE | EF_GROUND
    cmp eax, EF_ACTIVE | EF_GROUND
    jne .next
    mov eax, [rbx + E_TYPE]
    sub eax, ET_ZOMBIE
    cmp eax, ET_GIANT - ET_ZOMBIE
    ja .next
    lea rdi, [mob_dist]
    lea rcx, [mob_uid]
    mov eax, [rbx + E_UID]
    cmp [rcx + rsi * 4], eax
    je .same
    mov [rcx + rsi * 4], eax         ; a new mob in this record
    mov dword [rdi + rsi * 4], 0
.same:
    movss xmm0, [rbx + E_X]
    subss xmm0, [rbx + E_PX]
    movss xmm1, [rbx + E_Z]
    subss xmm1, [rbx + E_PZ]
    mulss xmm0, xmm0
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    mulss xmm0, [f_stride]
    addss xmm0, [rdi + rsi * 4]
    movss [rdi + rsi * 4], xmm0
    comiss xmm0, [f_one]
    jb .next
    subss xmm0, [f_one]
    minss xmm0, [f_one]
    movss [rdi + rsi * 4], xmm0
    lea rcx, [rbx + E_X]
    call step_at
.next:
    add rbx, ENT_SIZE
    inc esi
    cmp esi, ENT_MAX
    jb .mob
    PROC_END
