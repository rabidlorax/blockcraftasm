; Blockcraft ASM - game flow: starting worlds, the per-frame update.
; Owner: ARCH.
;
; update_game(xmm0 = frame seconds), every frame while no pausing screen is
; open: hotbar keys, player_update (physics), interact_update (aim, break,
; place), game ticks at 20 per second, FRAME hooks, then forgets one-frame
; input (pressed[], click_*).
%include "common.inc"

extern GetTickCount

global update_game, clear_edges, game_new_world, game_new_world_at
global game_open_world
global game_teleport, game_save, tick_accum, game_creating

section .rdata align=16
f_tick:       dd 0.05
f_max_dt:     dd 0.25
f_half:       dd 0.5
f_skin:       dd 0.001

section .bss
tick_accum:   resd 1
game_creating: resd 1                ; 1 while a new world is being made

section .text

; put the player's feet on block (ecx, edx, r8d) (centre of the cell) and
; move the origin to its chunk; entities are shifted with it
game_teleport:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov esi, r12d
    and esi, ~(CHUNK - 1)            ; new origin x
    mov edi, r14d
    and edi, ~(CHUNK - 1)
    mov ebx, esi
    sub ebx, [world_origin_x]
    mov r15d, edi
    sub r15d, [world_origin_z]
    mov [world_origin_x], esi
    mov [world_origin_z], edi
    mov ecx, ebx
    mov edx, r15d
    call entity_rebase
    mov ecx, ebx
    mov edx, r15d
    call particles_rebase
    mov eax, r12d
    sub eax, esi
    cvtsi2ss xmm0, eax
    addss xmm0, [f_half]
    movss [player_x], xmm0
    cvtsi2ss xmm0, r13d
    addss xmm0, [f_skin]
    movss [player_y], xmm0
    mov eax, r14d
    sub eax, edi
    cvtsi2ss xmm0, eax
    addss xmm0, [f_half]
    movss [player_z], xmm0
    xor eax, eax
    mov [vel_x], eax
    mov [vel_y], eax
    mov [vel_z], eax
    PROC_END

; reset everything for a world of seed ecx, then place the player, who loads
; the chunks around the spawn (no files are written before level.dat is). The
; centre is not loaded first: chunks dropped unsaved on the way to the beach
; would be made again without the halves of trees their neighbours gave them
game_new_world:
    lea rdx, [player_spawn]
; the same with spawn procedure rdx (the tests start at the centre)
game_new_world_at:
    PROC_BEGIN
    mov r12, rdx
    mov [world_seed], ecx
    call chunks_reset
    xor eax, eax
    mov [world_origin_x], eax
    mov [world_origin_z], eax
    mov [world_time], rax
    mov dword [player_x], __float32__(8.5)
    mov dword [player_y], __float32__(100.0)
    mov dword [player_z], __float32__(8.5)
    call r12
    call chunks_load_sync
    call inv_clear                   ; a new world starts empty handed
    call sky_tick                    ; sky_darken right before the first frame
    mov dword [p_health], 20
    mov dword [p_air], 300
    mov dword [p_dead], 0
    mov dword [tick_accum], 0
    PROC_END

; play world slot ecx (1..5, 0 = self-test folder): load it if it exists,
; else create it with a fresh seed and save its level file.
; eax = 1 if an existing world was loaded.
; What was on the mouse or in a crafting grid when the world was last written
; (the game may have been cut off with a screen open) goes into the inventory
game_open_world:
    PROC_BEGIN
    mov ebx, ecx
    call chunks_reset
    mov ecx, ebx
    call save_select_slot
    call save_level_read
    test eax, eax
    jz .create
    xor ecx, ecx
    mov edx, 1
    call chunks_load_report          ; the loading screen, before any waiting
    call chunks_load_sync
    call sky_tick                    ; the saved time of day
    call containers_flush
    mov eax, 1
    jmp .ret
.create:
    mov dword [game_creating], 1
    xor ecx, ecx
    xor edx, edx
    call chunks_load_report
    call GetTickCount
    mov ecx, eax
    call game_new_world
    call save_level_write
    mov dword [game_creating], 0
    xor eax, eax
.ret:
    PROC_END

; save everything (chunks and level); eax = 1 on success
game_save:
    jmp save_all

; forget one-frame input events
clear_edges:
    lea r8, [pressed]
    xor eax, eax
    mov ecx, 256 / 8
.loop:
    mov [r8 + rcx * 8 - 8], rax
    dec ecx
    jnz .loop
    mov [click_l], eax
    mov [click_r], eax
    mov [click_m], eax
    mov [wheel_steps], eax
    ret

update_game:
    PROC_BEGIN 16
    minss xmm0, [f_max_dt]
    movss LV(0), xmm0
    ; number keys 1..9 and the wheel choose the hotbar slot
    lea rsi, [pressed]
    xor ebx, ebx
.slots:
    lea eax, [rbx + '1']
    cmp byte [rsi + rax], 0
    je .next_slot
    mov [slot], ebx
    mov dword [name_timer], __float32__(2.0)
.next_slot:
    inc ebx
    cmp ebx, INV_HOTBAR
    jb .slots
    movss xmm0, LV(0)
    call player_update
    movss xmm0, LV(0)
    call interact_update
    ; game ticks
    movss xmm0, [tick_accum]
    addss xmm0, LV(0)
    movss [tick_accum], xmm0
.tick:
    movss xmm0, [tick_accum]
    comiss xmm0, [f_tick]
    jb .ticks_done
    subss xmm0, [f_tick]
    movss [tick_accum], xmm0
    call game_tick
    jmp .tick
.ticks_done:
    lea rcx, [hooks_frame_begin]
    lea rdx, [hooks_frame_end]
    movss xmm0, LV(0)
    call run_hook_list
    call clear_edges
    PROC_END
