; Blockcraft ASM - right-click actions of items (IR_USE: hoe, seeds, sign,
; door, buckets) and the rules of the blocks the player handles: torch and
; ladder support, doors, slab on slab, flint from gravel. Owner: P10 INTERACT.
;
; Block data written here (drawn by render/shapes.asm):
;   torch / ladder  the face that was clicked, as target_face (torch: 1 floor,
;                   2..5 wall; ladder: 2..5). A torch with 0 counts as floor;
;                   a ladder with 0 or 1 names no wall and is left alone
;   door            bits 0-1 side the closed panel stands on (0 -x, 1 -z,
;                   2 +x, 3 +z), bit 2 open, bit 3 upper half
;   sign            0..15 turns of 22.5 degrees, front towards the player
;
; itemuse_torch_face / itemuse_ladder_face(ecx x, edx y, r8d z, r9d clicked
;   face) -> eax the face to store, 0 when nothing there can hold it
%include "common.inc"

global itemuse_torch_face, itemuse_ladder_face, itemuse_full

%define HIT_BLOCK   1                    ; IR_USE r8d

; install a block callback / an IR_USE procedure
%macro CB 3                              ; block, field, procedure
    dd %1, %2
    dq %3
%endmacro
%macro USE 2                             ; item, procedure
    dd %1, 0
    dq %2
%endmacro

; ecx, edx, r8d = (r12d, r13d + %1, r14d)
%macro HERE 0-1 0
    mov ecx, r12d
    lea edx, [r13 + (%1)]
    mov r8d, r14d
%endmacro

%macro KEEP_POS 0
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
%endmacro

INIT itemuse_init

section .rdata align=8
cb_table:
    CB B_TORCH,  BR_CANPLACE, torch_canplace
    CB B_TORCH,  BR_NEIGHBOR, torch_neighbor
    CB B_LADDER, BR_CANPLACE, ladder_canplace
    CB B_LADDER, BR_NEIGHBOR, ladder_neighbor
    CB B_DOOR,   BR_USE,      door_toggle
    CB B_DOOR,   BR_NEIGHBOR, door_neighbor
    CB B_DOOR,   BR_REMOVED,  door_removed
    CB B_SLAB,   BR_ADDED,    slab_added
    CB B_GRAVEL, BR_DROPS,    gravel_drops
    dd -1
align 8
use_table:
    USE I_WOOD_HOE,     hoe_use
    USE I_STONE_HOE,    hoe_use
    USE I_IRON_HOE,     hoe_use
    USE I_DIAMOND_HOE,  hoe_use
    USE I_GOLD_HOE,     hoe_use
    USE I_SEEDS,        seeds_use
    USE I_SIGN,         sign_use
    USE I_DOOR,         door_use
    USE I_BUCKET,       bucket_use
    USE I_WATER_BUCKET, pour_use
    USE I_LAVA_BUCKET,  pour_use
    dd -1

align 4
f_pi:        dd 3.14159265
f_sign_step: dd 2.5464791                ; 16 / (2 pi)

section .text

itemuse_init:
    PROC_BEGIN
    lea rsi, [cb_table]
.block:
    mov ecx, [rsi]
    cmp ecx, -1
    je .items
    mov edx, [rsi + 4]
    mov r8, [rsi + 8]
    call blk_set_cb
    add rsi, 16
    jmp .block
.items:
    lea rsi, [use_table]
.item:
    mov eax, [rsi]
    cmp eax, -1
    je .done
    ITM_ROW rax, rax
    mov rcx, [rsi + 8]
    mov [rax + IR_USE], rcx
    add rsi, 16
    jmp .item
.done:
    PROC_END

; ---------------------------------------------------------------- support
; eax = 1 if block id ecx counts as a full block to stand things on: an opaque
; cube, and leaves too with Fast graphics (torches, ladders, doors, spawning).
; leaf: rax
itemuse_full:
    mov eax, ecx
    push rcx
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_OPAQUE
    pop rcx
    jnz .yes
    cmp ecx, B_LEAVES
    jne .no
    cmp dword [opt_fancy], 0
    jne .no
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; eax = 1 if the block beside (ecx, edx, r8d) behind face r9d (1..5) can hold
; a torch or ladder: a full opaque cube, leaves too with Fast graphics
holds:
    PROC_BEGIN
    lea rax, [neighbour_offsets]
    lea rax, [rax + r9 * 4]
    movsx r10d, byte [rax]
    sub ecx, r10d
    movsx r10d, byte [rax + 1]
    sub edx, r10d
    movsx r10d, byte [rax + 2]
    sub r8d, r10d
    call get_block
    mov ecx, eax
    call itemuse_full
    PROC_END

; the clicked face if it holds, else the first of ebx..5 that does, else 0
%macro ATTACH_PROC 1                     ; lowest face
    PROC_BEGIN
    KEEP_POS
    mov r15d, r9d
    mov ebx, %1
    cmp r15d, ebx
    jl .search
    cmp r15d, 5
    ja .search
    HERE
    mov r9d, r15d
    call holds
    test eax, eax
    jz .search
    mov eax, r15d
    jmp .done
.search:
    HERE
    mov r9d, ebx
    call holds
    test eax, eax
    jz .next
    mov eax, ebx
    jmp .done
.next:
    inc ebx
    cmp ebx, 5
    jle .search
    xor eax, eax
.done:
    PROC_END
%endmacro

itemuse_torch_face:
    ATTACH_PROC 1

itemuse_ladder_face:
    ATTACH_PROC 2

torch_canplace:
    sub rsp, 40
    call itemuse_torch_face
    test eax, eax
    setnz al
    movzx eax, al
    add rsp, 40
    ret

ladder_canplace:
    sub rsp, 40
    call itemuse_ladder_face
    test eax, eax
    setnz al
    movzx eax, al
    add rsp, 40
    ret

; one item of id r9d out of the cell (ecx, edx, r8d), then remove the block
fall_off:
    PROC_BEGIN
    KEEP_POS
    call blockticks_spawn_item
    HERE
    xor r9d, r9d
    call set_block
    PROC_END

; BR_NEIGHBOR of torch and ladder: gone when what holds it is gone
%macro SUPPORT_PROC 3                    ; block, lowest face, face if the
                                         ; data names none (0: leave it)
    PROC_BEGIN
    KEEP_POS
    call get_block
    cmp eax, %1
    jne .done
    HERE
    call get_data
    cmp eax, %2
    jl .default
    cmp eax, 5
    jle .check
.default:
    mov eax, %3
    test eax, eax
    jz .done
.check:
    mov r9d, eax
    HERE
    call holds
    test eax, eax
    jnz .done
    HERE
    mov r9d, %1
    call fall_off
.done:
    PROC_END
%endmacro

torch_neighbor:
    SUPPORT_PROC B_TORCH, 1, 1

ladder_neighbor:
    SUPPORT_PROC B_LADDER, 2, 0

; ---------------------------------------------------------------- doors
; BR_USE: open or close both halves
door_toggle:
    PROC_BEGIN
    KEEP_POS
    call get_data
    test eax, 8
    jz .lower
    dec r13d
.lower:
    xor ebx, ebx                         ; 0 lower, 1 upper
.half:
    HERE rbx
    call get_block
    cmp eax, B_DOOR
    jne .next
    HERE rbx
    call get_data
    xor eax, 4
    mov r9d, eax
    HERE rbx
    call world_set_data
.next:
    inc ebx
    cmp ebx, 2
    jb .half
    mov ecx, S_DOOR
    mov edx, r12d
    mov r8d, r13d
    mov r9d, r14d
    call interact_sound
    mov eax, 1
    PROC_END

; BR_NEIGHBOR: half a door is no door, and it needs a floor
door_neighbor:
    PROC_BEGIN
    KEEP_POS
    call get_block
    cmp eax, B_DOOR
    jne .done
    HERE
    call get_data
    test eax, 8
    jz .lower
    HERE -1
    call get_block
    cmp eax, B_DOOR
    je .done
    jmp .remove
.lower:
    HERE 1
    call get_block
    cmp eax, B_DOOR
    jne .remove
    HERE -1
    call get_block
    mov ecx, eax
    call itemuse_full
    test eax, eax
    jnz .done
    HERE
    mov r9d, I_DOOR
    call fall_off
    jmp .done
.remove:
    HERE
    xor r9d, r9d
    call set_block
.done:
    PROC_END

; BR_REMOVED: the other half goes too (it drops nothing of its own)
door_removed:
    PROC_BEGIN
    KEEP_POS
    mov r15d, r9d                        ; old data
    mov ebx, 1
    test r15d, 8
    jz .partner
    mov ebx, -1
.partner:
    HERE rbx
    call get_block
    cmp eax, B_DOOR
    jne .done
    HERE rbx
    call get_data
    xor eax, r15d
    test eax, 8                          ; only the other half
    jz .done
    HERE rbx
    xor r9d, r9d
    call set_block
.done:
    PROC_END

; eax = number of opaque blocks among (ecx, edx, r8d) and the one above;
; edx = 1 if either is a door
door_side:
    PROC_BEGIN
    KEEP_POS
    xor esi, esi                         ; opaque
    xor edi, edi                         ; door
    xor ebx, ebx
.half:
    HERE rbx
    call get_block
    cmp eax, B_DOOR
    jne .no_door
    mov edi, 1
.no_door:
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_OPAQUE
    jz .next
    inc esi
.next:
    inc ebx
    cmp ebx, 2
    jb .half
    mov eax, esi
    mov edx, edi
    PROC_END

; IR_USE of the door item: on top of an opaque block, two free cells. The
; panel stands on the player's side; beside another door (or with more wall
; on the right) it is hinged the other way.
door_use:
    PROC_BEGIN 48                        ; 0 data, 4 left dx, 8 left dz,
    mov rbx, rcx                         ; 12 left walls, 16 left door
    cmp r8d, HIT_BLOCK
    jne .no
    cmp edx, 1
    jne .no
    mov r12d, [place_x]
    mov r13d, [place_y]
    mov r14d, [place_z]
    cmp r13d, WORLD_H - 1
    jge .no
    xor esi, esi
.free:
    HERE rsi
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_REPLACEABLE
    jz .no
    inc esi
    cmp esi, 2
    jb .free
    HERE -1
    call get_block
    mov ecx, eax
    call itemuse_full
    test eax, eax
    jz .no
    ; side: the one facing where the player looks from
    movss xmm0, [yaw]
    call math_sincos                     ; the look is (xmm0, xmm1)
    movd eax, xmm0
    movd ecx, xmm1
    mov r8d, eax
    mov r9d, ecx
    and r8d, 0x7FFFFFFF
    and r9d, 0x7FFFFFFF
    cmp r8d, r9d
    jbe .along_z
    mov r15d, 0                          ; looking +x: the -x side
    test eax, eax
    jns .side_known
    mov r15d, 2
    jmp .side_known
.along_z:
    mov r15d, 1                          ; looking +z: the -z side
    test ecx, ecx
    jns .side_known
    mov r15d, 3
.side_known:
    ; the player's left
    lea rax, [left_of]
    movsx ecx, byte [rax + r15 * 2]
    mov LV(4), ecx
    movsx ecx, byte [rax + r15 * 2 + 1]
    mov LV(8), ecx
    mov ecx, r12d
    add ecx, LV(4)
    mov edx, r13d
    mov r8d, r14d
    add r8d, LV(8)
    call door_side
    mov LV(12), eax
    mov LV(16), edx
    mov ecx, r12d
    sub ecx, LV(4)
    mov edx, r13d
    mov r8d, r14d
    sub r8d, LV(8)
    call door_side                       ; eax, edx = the right
    cmp dword LV(16), 0
    je .walls
    test edx, edx
    jz .mirror
.walls:
    cmp eax, LV(12)
    jle .hinged
.mirror:                                 ; "open" on the side before: looks
    dec r15d                             ; closed, swings the other way
    and r15d, 3
    or r15d, 4
.hinged:
    mov LV(0), r15d
    ; nobody in either half
    xor esi, esi
.clear:
    HERE rsi
    mov r9d, LV(0)
    shl r9d, 8
    or r9d, B_DOOR
    call interact_cell_free
    test eax, eax
    jz .no
    inc esi
    cmp esi, 2
    jb .clear
    ; the lower half silently, then the upper one, then tell the neighbours
    HERE
    mov r9d, LV(0)
    shl r9d, 8
    or r9d, B_DOOR
    call world_set
    test eax, eax
    jz .no
    HERE 1
    mov r9d, LV(0)
    or r9d, 8
    shl r9d, 8
    or r9d, B_DOOR
    call set_block
    HERE
    mov r9d, B_DOOR
    call world_notify
    mov ecx, S_DIG + MAT_WOOD
    mov edx, r12d
    mov r8d, r13d
    mov r9d, r14d
    call interact_sound
    mov rcx, rbx
    mov edx, 1
    call inv_take
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; ---------------------------------------------------------------- slabs
; BR_ADDED: a slab laid on a slab makes one double slab
slab_added:
    PROC_BEGIN
    KEEP_POS
    test edx, edx
    jz .done
    HERE -1
    call get_block
    cmp eax, B_SLAB
    jne .done
    HERE
    xor r9d, r9d
    call set_block
    HERE -1
    mov r9d, B_DOUBLE_SLAB
    call set_block
.done:
    PROC_END

; ---------------------------------------------------------------- gravel
; BR_DROPS: flint one time in ten, else the gravel
gravel_drops:
    PROC_BEGIN
    KEEP_POS
    mov ecx, 10
    call rng_range
    mov r9d, B_GRAVEL
    test eax, eax
    jnz .drop
    mov r9d, I_FLINT
.drop:
    HERE
    call blockticks_spawn_item
    PROC_END

; ---------------------------------------------------------------- items
; IR_USE: rcx = the held stack, edx = face, r8d = what is aimed at;
; eax = 1 if it did something

hoe_use:
    PROC_BEGIN
    mov rbx, rcx
    cmp r8d, HIT_BLOCK
    jne .no
    test edx, edx
    jz .no                               ; not from below
    mov r12d, [target_x]
    mov r13d, [target_y]
    mov r14d, [target_z]
    HERE
    call blockticks_till
    test eax, eax
    jz .no
    mov ecx, S_DIG + MAT_GRAVEL
    mov edx, r12d
    mov r8d, r13d
    mov r9d, r14d
    call interact_sound
    mov rcx, rbx
    mov edx, 1
    call inv_wear
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; seeds go on the top face of farmland
seeds_use:
    PROC_BEGIN
    mov rbx, rcx
    cmp r8d, HIT_BLOCK
    jne .no
    cmp edx, 1
    jne .no
    mov r12d, [target_x]
    mov r13d, [target_y]
    mov r14d, [target_z]
    HERE
    call get_block
    cmp eax, B_FARMLAND
    jne .no
    HERE 1
    call get_block
    test eax, eax
    jnz .no
    mov dword [rsp + 32], 1
    HERE 1
    mov r9d, B_CROPS
    call interact_place_at
    test eax, eax
    jz .no
    mov rcx, rbx
    mov edx, 1
    call inv_take
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; a sign stands on top of a block with free space above, turned to the player,
; and opens its editor
sign_use:
    PROC_BEGIN
    mov rbx, rcx
    cmp r8d, HIT_BLOCK
    jne .no
    cmp edx, 1
    jne .no
    mov r12d, [place_x]
    mov r13d, [place_y]
    mov r14d, [place_z]
    HERE 1
    call get_block
    lea rcx, [blk_flags]
    test dword [rcx + rax * 4], BF_SOLID
    jnz .no
    movss xmm0, [f_pi]
    subss xmm0, [yaw]
    mulss xmm0, [f_sign_step]
    cvtss2si r15d, xmm0
    and r15d, 15
    shl r15d, 8
    or r15d, B_SIGN
    mov dword [rsp + 32], 1
    HERE
    mov r9d, r15d
    call interact_place_at
    test eax, eax
    jz .no
    mov rcx, rbx
    mov edx, 1
    call inv_take
    HERE
    call tileents_sign_edit
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; the empty bucket takes the first source along the view; flowing liquid lets
; the aim through
bucket_use:
    PROC_BEGIN 32                        ; 0 hit
    mov rbx, rcx
    mov ecx, 1
    lea rdx, LV(0)
    call interact_ray
    test eax, eax
    jz .no
    mov ecx, LV(0)
    mov edx, LV(4)
    mov r8d, LV(8)
    call fluids_pickup
    test eax, eax
    jz .no
    mov rcx, rbx
    mov edx, eax
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

; a full bucket pours a source in front of the aimed face
pour_use:
    PROC_BEGIN
    mov rbx, rcx
    cmp r8d, HIT_BLOCK
    jne .no
    mov ecx, [place_x]
    mov edx, [place_y]
    mov r8d, [place_z]
    movzx r9d, word [rbx + ST_ID]
    call fluids_place
    test eax, eax
    jz .no
    mov rcx, rbx
    mov edx, I_BUCKET
    mov r8d, 1
    xor r9d, r9d
    call inv_set
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    PROC_END

section .rdata
; the player's left as (dx, dz), by the side the door panel stands on
left_of:  db 0, -1,   1, 0,   0, 1,   -1, 0
