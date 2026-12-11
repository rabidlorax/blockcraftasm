; Blockcraft ASM - in-game overlay. Owner: P21 HUD (art3).
; Blockcraft's own HUD art and layout (ui/hud.js, 2 framebuffer pixels per GUI
; pixel): the difference-blended crosshair; hotbar and selection with icons,
; counts and wear bars; ten hearts above the left of the hotbar (they flash
; when hp is lost and shiver at 4 hp or less); the armour row above them while
; armour is worn; air bubbles above the right while the eye is under water; the
; name of the selected item; messages; and, with Show FPS (opt_show_fps), the
; text block: version, fps, chunk updates, chunk / entity / particle counts and
; memory use, on grey strips like Blockcraft's debug screen. It stays drawn
; behind open screens (all but the crosshair).
;
; Fixed hooks: draw_hud(xmm0 = frame seconds), show_message(rcx = string)
; hud_particle_count (dd): particles alive, written by P17 for the text block.
%include "common.inc"

extern GlobalMemoryStatusEx, K32GetProcessMemoryInfo

global draw_hud, show_message, hud_particle_count

%define HB_W         364                  ; hotbar.png 182 x 22 at twice size
%define HB_H         44
%define HB_X         ((SCR_W - HB_W) / 2)          ; 138
%define HB_Y         (SCR_H - HB_H)                ; 316
%define SLOT_W       40
%define BAR_Y        (SCR_H - 78)                  ; hearts (Blockcraft H - 39)
%define UPPER_Y      (BAR_Y - 20)                  ; armour left, air right
%define RIGHT_X      (SCR_W / 2 + 182)             ; the hotbar's right end
%define NAME_Y       (SCR_H - 118)
%define MSG_Y        (SCR_H - 144)
%define CROSS_X      (SCR_W / 2 - 14)
%define CROSS_Y      (SCR_H / 2 - 14)
%define STEP         16                            ; from one icon to the next
%define WHITE        0x00FFFFFF
%define DEBUG_TEXT   0x00E0E0E0
%define DEBUG_BACK   0x90505050

; append a string / a number at rdi, which moves to the new end
%macro PUT 1
    mov rcx, rdi
    lea rdx, [%1]
    call append_str
    mov rdi, rax
%endmacro
%macro NUM 1
    mov edx, %1
    mov rcx, rdi
    call append_int
    mov rdi, rax
%endmacro

section .rdata align=16
f_zero:     dd 0.0
f_one:      dd 1.0
f_eye:      dd 1.62
f_blink:    dd 6.6667                     ; 1 / seconds of one flash phase
f_name_a:   dd 512.0                      ; alpha per second left of the name
f_msg_a:    dd 255.0                      ; ... and of a message

str_title:  db "Blockcraft Infdev (", 0
str_fps:    db " fps, ", 0
str_upd:    db " chunk updates)", 0
str_c:      db "C: ", 0
str_e:      db "E: ", 0
str_p:      db "P: ", 0
str_all:    db ". All: ", 0
str_slash:  db "/", 0
str_used:   db "Used memory: ", 0
str_alloc:  db "Allocated memory: ", 0
str_pct:    db "% (", 0
str_of:     db "MB) of ", 0
str_mb:     db "MB", 0
str_mbp:    db "MB)", 0

section .bss
alignb 8
line_buf:     resb 128
mem_status:   resb 64                     ; MEMORYSTATUSEX
mem_counters: resb 72                     ; PROCESS_MEMORY_COUNTERS
hud_seen:     resd WCHUNKS * WCHUNKS      ; key of the chunk seen in each slot
hud_health:   resd 1                      ; hp at the last frame
hud_lost:     resd 1                      ; hp before the last hit
hud_flash:    resd 1                      ; float seconds of flashing left
hud_primed:   resd 1                      ; the chunk scan has run once
hud_chunks:   resd 1                      ; loaded chunks within the radius
hud_updates:  resd 1                      ; chunks that arrived this second
hud_rate:     resd 1                      ; ... and in the second before
hud_second:   resd 1                      ; float
hud_particle_count: resd 1

section .text

; show a message for a few seconds (rcx = string)
show_message:
    mov [msg_ptr], rcx
    mov dword [msg_timer], __float32__(2.5)
    ret

; IMAGE x, y: an image record at rcx, at twice its size
%macro IMAGE 2
    mov edx, %1
    mov r8d, %2
    mov r9d, 2
    call ui_image
%endmacro

draw_hud:
    PROC_BEGIN 16
    movss LV(0), xmm0

    ; crosshair (only while playing)
    cmp qword [ui_screen], 0
    jne .bars
    lea rcx, [uiart_crosshair]
    mov edx, CROSS_X
    mov r8d, CROSS_Y
    mov r9d, 2
    call ui_blit_diff

.bars:
    call hud_hotbar
    movss xmm0, LV(0)
    call hud_status

    ; name of the selected item, fading out at the end
    cmp qword [ui_screen], 0
    jne .message
    movss xmm0, [name_timer]
    comiss xmm0, [f_zero]
    jbe .message
    subss xmm0, LV(0)
    movss [name_timer], xmm0
    mov eax, [slot]
    lea rcx, [inv_main]
    movzx ecx, word [rcx + rax * STACK_SIZE + ST_ID]
    test ecx, ecx
    jz .message
    call item_name
    mov rbx, rax
    movss xmm0, [name_timer]
    addss xmm0, LV(0)                ; as it was on entry
    mulss xmm0, [f_name_a]
    cvttss2si eax, xmm0
    mov ecx, 255
    cmp eax, ecx
    cmovg eax, ecx
    cmp eax, 3
    jle .message
    mov rcx, rbx
    mov edx, NAME_Y
    mov r8d, 1                       ; with a shadow
    call hud_centred

.message:
    movss xmm0, [msg_timer]
    comiss xmm0, [f_zero]
    jbe .info
    mulss xmm0, [f_msg_a]            ; the alpha of what is left
    cvttss2si eax, xmm0
    movss xmm0, [msg_timer]
    subss xmm0, LV(0)
    movss [msg_timer], xmm0
    mov ecx, 255
    cmp eax, ecx
    cmovg eax, ecx
    cmp eax, 8
    jle .info
    mov rcx, [msg_ptr]
    mov edx, MSG_Y
    xor r8d, r8d                     ; no shadow, as Blockcraft's action bar
    call hud_centred

.info:
    cmp dword [opt_show_fps], 0
    je .no_info
    movss xmm0, LV(0)
    call hud_measure
    call hud_text
    jmp .done
.no_info:
    mov dword [hud_primed], 0        ; count afresh when switched on again
.done:
    PROC_END

; hud_centred(rcx string, edx y, r8d shadow, eax alpha): white, centred
hud_centred:
    PROC_BEGIN
    mov rsi, rcx
    mov r12d, edx
    mov r13d, r8d
    mov r14d, eax
    mov edx, 1
    call text_width
    shr eax, 1
    mov edx, SCR_W / 4               ; the middle in font pixels
    sub edx, eax
    add edx, edx
    mov rcx, rsi
    mov r8d, r12d
    mov r9d, 2
    mov eax, r14d
    shl eax, 24
    or eax, WHITE
    mov [rsp + 32], eax
    mov [rsp + 40], r13d
    call draw_text_fade
    PROC_END

; ---------------------------------------------------------------- hotbar
hud_hotbar:
    PROC_BEGIN
    lea rcx, [uiart_hotbar]
    IMAGE HB_X, HB_Y
    imul edx, dword [slot], SLOT_W   ; the selector, one GUI px outside
    add edx, HB_X - 2
    lea rcx, [uiart_hotbar_sel]
    mov r8d, HB_Y - 2
    mov r9d, 2
    call ui_image

    xor ebx, ebx
.item:
    imul ecx, ebx, SLOT_W
    add ecx, HB_X + 6
    mov edx, HB_Y + 6
    lea r8, [inv_main]
    lea r8, [r8 + rbx * STACK_SIZE]
    call draw_stack
    inc ebx
    cmp ebx, INV_HOTBAR
    jb .item
    PROC_END

; ---------------------------------------------------------------- status bars
; eax != 0 when the player's eye is in water
hud_eye_in_water:
    sub rsp, 40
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
    lea rcx, [blk_flags]
    mov eax, [rcx + rax * 4]
    and eax, BF_WATER
    add rsp, 40
    ret

; hearts, armour and air bubbles (xmm0 = frame seconds)
; r12d hp, r13d 1 in the bright phase of a flash
hud_status:
    PROC_BEGIN 16
    mov r12d, [p_health]             ; 0..20
    xor eax, eax
    test r12d, r12d
    cmovs r12d, eax
    mov eax, 20
    cmp r12d, eax
    cmovg r12d, eax
    cmp r12d, [hud_health]
    jge .no_hit
    mov eax, [hud_health]
    mov [hud_lost], eax
    mov dword [hud_flash], __float32__(0.59)
.no_hit:
    mov [hud_health], r12d
    xor r13d, r13d
    movss xmm1, [hud_flash]
    comiss xmm1, [f_zero]
    jbe .no_flash
    movaps xmm2, xmm1
    mulss xmm2, [f_blink]
    cvttss2si r13d, xmm2
    and r13d, 1
    subss xmm1, xmm0
    movss [hud_flash], xmm1
.no_flash:

    mov ebx, 9                       ; from the right: a lower one overlaps
.heart:
    imul r14d, ebx, STEP
    add r14d, HB_X
    mov r15d, BAR_Y
    cmp r12d, 4
    jg .steady
    mov eax, [tick_count]            ; nearly dead: shiver, tick by tick
    imul eax, eax, 0x2545F49
    imul ecx, ebx, 0x6C078965
    add eax, ecx
    shr eax, 17
    and eax, 1
    lea r15d, [r15 + rax * 2]
.steady:
    lea rcx, [uiart_heart_container]
    test r13d, r13d
    jz .container
    lea rcx, [uiart_heart_container_blink]
.container:
    IMAGE r14d, r15d
    lea esi, [rbx * 2 + 1]           ; the hp that half fills this heart
    test r13d, r13d
    jz .current
    cmp esi, [hud_lost]              ; what was just lost, pale
    jg .current
    lea rcx, [uiart_heart_full_blink]
    jl .lost_draw
    lea rcx, [uiart_heart_half_blink]
.lost_draw:
    IMAGE r14d, r15d
.current:
    cmp esi, r12d
    jg .heart_next
    lea rcx, [uiart_heart_full]
    jl .fill_draw
    lea rcx, [uiart_heart_half]
.fill_draw:
    IMAGE r14d, r15d
.heart_next:
    dec ebx
    jns .heart

    ; armour: only while some is worn, filling from the left
    mov r12d, [p_armor_pts]
    test r12d, r12d
    jle .air
    xor ebx, ebx
.armour:
    lea esi, [rbx * 2 + 1]
    lea rcx, [uiart_armor_full]
    cmp esi, r12d
    jl .armour_draw
    lea rcx, [uiart_armor_half]
    je .armour_draw
    lea rcx, [uiart_armor_empty]
.armour_draw:
    imul edx, ebx, STEP
    add edx, HB_X
    mov r8d, UPPER_Y
    mov r9d, 2
    call ui_image
    inc ebx
    cmp ebx, 10
    jb .armour

    ; air: ten bubbles for 300 ticks; each bursts before it goes
.air:
    call hud_eye_in_water
    test eax, eax
    jz .done
    mov eax, [p_air]
    test eax, eax
    jle .done
    imul eax, eax, 10                ; shown = ceil(air * 10 / 300)
    add eax, 299
    xor edx, edx
    mov ecx, 300
    div ecx
    mov r13d, 10
    cmp eax, r13d
    cmovl r13d, eax
    xor r12d, r12d                   ; whole = ceil((air - 2) * 10 / 300)
    mov eax, [p_air]
    sub eax, 2
    jle .bubbles
    imul eax, eax, 10
    add eax, 299
    xor edx, edx
    mov ecx, 300
    div ecx
    mov r12d, eax
.bubbles:
    xor ebx, ebx
.bubble:
    cmp ebx, r13d
    jge .done
    lea rcx, [uiart_air_full]
    cmp ebx, r12d
    jl .bubble_draw
    lea rcx, [uiart_air_burst]
.bubble_draw:
    imul eax, ebx, STEP
    mov edx, RIGHT_X - 18
    sub edx, eax
    mov r8d, UPPER_Y
    mov r9d, 2
    call ui_image
    inc ebx
    jmp .bubble
.done:
    PROC_END

; ---------------------------------------------------------------- Show FPS
; ask Windows how much memory there is and how much the game holds
hud_memory:
    sub rsp, 40
    mov dword [mem_status], 64
    lea rcx, [mem_status]
    call GlobalMemoryStatusEx
    mov dword [mem_counters], 72
    mov rcx, -1                      ; this process
    lea rdx, [mem_counters]
    mov r8d, 72
    call K32GetProcessMemoryInfo
    add rsp, 40
    ret

; count the loaded chunks around the player and the ones that arrived
; (xmm0 = frame seconds)
hud_measure:
    PROC_BEGIN 16
    movss LV(0), xmm0
    movss xmm0, [player_x]
    roundss xmm0, xmm0, 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    sar r12d, CHUNK_BITS
    movss xmm0, [player_z]
    roundss xmm0, xmm0, 1
    cvttss2si r13d, xmm0
    add r13d, [world_origin_z]
    sar r13d, CHUNK_BITS
    mov r14d, [load_radius]
    xor r15d, r15d                   ; loaded within the radius
    xor ebx, ebx
    lea rsi, [chunk_slots]
    lea rdi, [hud_seen]
.slot:
    xor eax, eax
    cmp dword [rsi + CS_STATE], CSS_READY
    jne .keyed
    imul eax, [rsi + CS_CX], 0x1E3779B1
    imul ecx, [rsi + CS_CZ], 0x05EBCA6B
    xor eax, ecx
    or eax, 1
    mov ecx, [rsi + CS_CX]
    sub ecx, r12d
    mov edx, ecx
    neg ecx
    cmovl ecx, edx
    cmp ecx, r14d
    jg .keyed
    mov ecx, [rsi + CS_CZ]
    sub ecx, r13d
    mov edx, ecx
    neg ecx
    cmovl ecx, edx
    cmp ecx, r14d
    jg .keyed
    inc r15d
.keyed:
    cmp eax, [rdi + rbx * 4]
    je .next
    mov [rdi + rbx * 4], eax
    test eax, eax
    jz .next
    cmp dword [hud_primed], 0
    je .next
    inc dword [hud_updates]
.next:
    add rsi, CSLOT_SIZE
    inc ebx
    cmp ebx, WCHUNKS * WCHUNKS
    jb .slot
    mov [hud_chunks], r15d

    cmp dword [hud_primed], 0
    jne .running
    mov dword [hud_primed], 1
    mov dword [hud_updates], 0
    mov dword [hud_rate], 0
    mov dword [hud_second], 0
    call hud_memory
    jmp .done
.running:
    movss xmm0, [hud_second]
    addss xmm0, LV(0)
    movss [hud_second], xmm0
    comiss xmm0, [f_one]
    jb .done
    mov eax, [hud_updates]
    mov [hud_rate], eax
    mov dword [hud_updates], 0
    mov dword [hud_second], 0
    call hud_memory
.done:
    PROC_END

; line_buf on its grey strip at row ecx (y = 4 + 18 * row), at the left
; (edx = 0) or against the right edge (edx = 1)
hud_line:
    PROC_BEGIN
    imul r12d, ecx, 18
    add r12d, 4
    mov r13d, edx
    lea rcx, [line_buf]
    mov edx, 2
    call text_width
    mov r14d, eax                    ; width
    mov esi, 4
    test r13d, r13d
    jz .placed
    mov esi, SCR_W - 4
    sub esi, r14d
.placed:
    lea ecx, [rsi - 2]
    lea edx, [r12 - 2]
    lea r8d, [r14 + 4]
    mov r9d, 18
    mov dword [rsp + 32], DEBUG_BACK
    call ui_fill_argb
    lea rcx, [line_buf]
    mov edx, esi
    mov r8d, r12d
    mov r9d, 2
    mov dword [rsp + 32], DEBUG_TEXT
    call draw_text_plain
    PROC_END

%macro LINE 2                            ; row, 0 left / 1 right
    mov ecx, %1
    mov edx, %2
    call hud_line
%endmacro

hud_text:
    PROC_BEGIN
    lea rdi, [line_buf]
    PUT str_title
    NUM [fps_value]
    PUT str_fps
    NUM [hud_rate]
    PUT str_upd
    LINE 0, 0

    lea rdi, [line_buf]
    PUT str_c
    NUM [hud_chunks]
    PUT str_slash
    mov eax, [load_radius]
    lea eax, [rax + rax + 1]
    imul eax, eax
    mov ebx, eax
    NUM ebx
    LINE 1, 0

    lea rdi, [line_buf]
    PUT str_e
    NUM [entity_count]
    PUT str_slash
    NUM ENT_MAX
    LINE 2, 0

    lea rdi, [line_buf]
    PUT str_p
    NUM [hud_particle_count]
    PUT str_all
    mov ebx, [entity_count]
    inc ebx                          ; and the player
    NUM ebx
    LINE 3, 0

    mov rbx, [mem_status + 8]        ; physical memory, bytes
    test rbx, rbx
    jz .done
    lea rdi, [line_buf]
    PUT str_used
    mov rsi, [mem_counters + 16]     ; working set
    imul rax, rsi, 100
    xor edx, edx
    div rbx
    NUM eax
    PUT str_pct
    shr rsi, 20
    NUM esi
    PUT str_of
    mov rax, rbx
    shr rax, 20
    mov esi, eax
    NUM esi
    PUT str_mb
    LINE 1, 1

    lea rdi, [line_buf]
    PUT str_alloc
    mov rsi, [mem_counters + 56]     ; committed to this process
    imul rax, rsi, 100
    xor edx, edx
    div rbx
    NUM eax
    PUT str_pct
    shr rsi, 20
    NUM esi
    PUT str_mbp
    LINE 2, 1
.done:
    PROC_END
