; Blockcraft ASM - sound output (waveOut mixer) and positional playback.
; Owner: P07 SOUND.
;
; Fixed hooks (any module, main thread only):
;   sound_play(ecx = S_* id, xmm1 x, xmm2 y, xmm3 z)   relative position
;   sound_play_ui(ecx = S_* id)                        not positional
; The ears are at the camera; in third person they stay with the player.
; The game thread only puts requests into a ring (one producer, one
; consumer). sound_mix takes them into voices and renders 16-bit stereo; it
; is run by the mixer thread, or directly by the tests. The device is opened
; only once there is a game window, so --selftest and --shot never touch it,
; and a machine without a sound device just stays silent.
%include "common.inc"
%include "audio/sfx.inc"

extern waveOutOpen, waveOutPrepareHeader, waveOutWrite, waveOutReset
extern waveOutUnprepareHeader, waveOutClose
extern CreateEventA, CreateThread, SetThreadPriority, WaitForSingleObject
extern CloseHandle

global sound_play, sound_play_ui, sound_gains, sound_mix, sound_reset
global sound_queued, sound_active_voices, sound_open_device
global sound_device_state, sound_thread_started, sound_last_id
global sound_ambient, sound_seen

%define WAVE_MAPPER     0xFFFFFFFF
%define CALLBACK_EVENT  0x00050000
%define WHDR_DONE       1
%define HDR_SIZE        48
%define HDR_DATA        0
%define HDR_LENGTH      8
%define HDR_FLAGS       24

%define SS_CLOSED       0                ; not tried
%define SS_OPEN         1
%define SS_FAILED       2                ; no device: stay silent

%define OUT_BUFFERS     4
%define OUT_FRAMES      1024             ; 23 ms each
%define MIX_CHUNK       1024             ; frames per pass of the mixer

%define V_PTR           0                ; dq samples
%define V_POS           8                ; dq 32.32 position
%define V_LEN           16               ; dd samples, 0 = free
%define V_STEP          20               ; dd 16.16 pitch
%define V_ID            24               ; dd
%define V_GL            28               ; dw gains, Q15
%define V_GR            30               ; dw
%define V_SIZE          32

%define Q_ID            0                ; dd
%define Q_TAKE          4                ; dd
%define Q_GAIN          8                ; dd left | right << 16
%define Q_STEP          12               ; dd
%define Q_SIZE          16

%define KNEE            24000            ; soft limiter: linear up to here
%define CEIL            32700            ; never reached

%define AMB_SAMPLES     128              ; cells looked at per tick
%define AMB_RADIUS      8

section .rdata align=16
f_one:        dd 1.0
f_two:        dd 2.0
f_half:       dd 0.5
f_eight:      dd 8.0
f_eye:        dd 1.62
f_pan:        dd 0.75                    ; how far the quiet ear drops
f_master:     dd 0.8
f_q15:        dd 32767.0
f_q16:        dd 65536.0
f_inv24:      dd 5.9604645e-8
; PCM, 2 channels, 44100 Hz, 4 bytes per frame, 16 bits
wave_format:  dw 1, 2
              dd SFX_RATE, SFX_RATE * 4
              dw 4, 16, 0

section .data
align 4
snd_rng:      dd 0x6C078965              ; our own: gameplay rng is not used

section .bss
alignb 16
mix_acc:      resd MIX_CHUNK * 2
out_data:     resb OUT_BUFFERS * OUT_FRAMES * 4
alignb 8
out_hdr:      resb OUT_BUFFERS * HDR_SIZE
voices:       resb MAX_VOICES * V_SIZE
queue:        resb QUEUE_LEN * Q_SIZE
hwo:          resq 1
wave_event:   resq 1
q_head:       resd 1                     ; written by the game thread
q_tail:       resd 1                     ; written by the mixer
sound_device_state:   resd 1
sound_thread_started: resd 1
sound_last_id:        resd 1             ; id of the last request queued
sound_seen:           resq 1             ; bit per id queued since sound_reset

section .text

; eax = next value of our generator. leaf: eax edx
snd_random:
    mov eax, [snd_rng]
    mov edx, eax
    shl edx, 13
    xor eax, edx
    mov edx, eax
    shr edx, 17
    xor eax, edx
    mov edx, eax
    shl edx, 5
    xor eax, edx
    mov [snd_rng], eax
    ret

; ---------------------------------------------------------------- requests
; eax = left | right << 16 (Q15) of sound ecx at (xmm1, xmm2, xmm3) as heard
; from the camera, 0 if it is not heard
sound_gains:
    PROC_BEGIN 32
    cmp ecx, NUM_SOUNDS
    jae .silent
    mov eax, ecx
    shl eax, 5
    lea rbx, [sfx_table]
    add rbx, rax
    cmp qword [rbx + SR_LAYERS], 0
    je .silent
    cmp dword [view_mode], 0
    je .ears_camera
    subss xmm1, [player_x]               ; third person: the camera is
    subss xmm2, [player_y]               ; blocks behind, the ears are not
    subss xmm2, [f_eye]
    subss xmm3, [player_z]
    jmp .ears_done
.ears_camera:
    subss xmm1, [cam_x]
    subss xmm2, [cam_y]
    subss xmm3, [cam_z]
.ears_done:
    movss LV(0), xmm1                    ; dx
    movss LV(4), xmm3                    ; dz
    mulss xmm1, xmm1
    mulss xmm3, xmm3
    addss xmm1, xmm3                     ; horizontal distance squared
    sqrtss xmm0, xmm1
    movss LV(8), xmm0
    mulss xmm2, xmm2
    addss xmm1, xmm2
    sqrtss xmm1, xmm1                    ; distance
    movss xmm0, [rbx + SR_RANGE]
    comiss xmm1, xmm0
    jae .silent
    divss xmm1, xmm0
    movss xmm0, [f_one]
    subss xmm0, xmm1                     ; 1 - d / range
    mulss xmm0, [rbx + SR_VOL]
    mulss xmm0, [f_master]
    mulss xmm0, [f_q15]
    movss LV(12), xmm0                   ; gain
    ; pan: screen right is (-cos yaw, 0, sin yaw)
    movss xmm0, [cam_yaw]
    call math_sincos                     ; xmm0 sin, xmm1 cos
    mulss xmm0, LV(4)
    mulss xmm1, LV(0)
    subss xmm0, xmm1
    movss xmm1, LV(8)
    maxss xmm1, [f_one]                  ; very close sources stay central
    divss xmm0, xmm1                     ; p in [-1, 1], positive = right
    xorps xmm1, xmm1
    maxss xmm1, xmm0                     ; max(p, 0)
    mulss xmm1, [f_pan]
    movss xmm2, [f_one]
    subss xmm2, xmm1
    mulss xmm2, LV(12)                   ; left
    xorps xmm1, xmm1
    subss xmm1, xmm0
    xorps xmm3, xmm3
    maxss xmm1, xmm3                     ; max(-p, 0)
    mulss xmm1, [f_pan]
    movss xmm3, [f_one]
    subss xmm3, xmm1
    mulss xmm3, LV(12)                   ; right
    cvttss2si eax, xmm2
    cvttss2si ecx, xmm3
    shl ecx, 16
    or eax, ecx
    jmp .done
.silent:
    xor eax, eax
.done:
    PROC_END

; put sound ecx with gains edx (left | right << 16) into the ring; a random
; take and, when r8d is set, a random pitch. A full ring drops the request.
queue_push:
    PROC_BEGIN
    mov r12d, ecx
    mov r13d, edx
    mov r14d, r8d
    mov eax, ecx
    shl eax, 5
    lea rbx, [sfx_table]
    add rbx, rax
    mov eax, [q_head]
    sub eax, [q_tail]
    cmp eax, QUEUE_LEN
    jae .done
    mov eax, [q_head]
    and eax, QUEUE_LEN - 1
    shl eax, 4                           ; * Q_SIZE
    lea rdi, [queue]
    add rdi, rax
    mov [rdi + Q_ID], r12d
    mov [rdi + Q_GAIN], r13d
    call snd_random
    shr eax, 8
    xor edx, edx
    div dword [rbx + SR_VARS]
    mov [rdi + Q_TAKE], edx
    movss xmm0, [f_one]
    test r14d, r14d
    jz .pitch_set
    call snd_random
    shr eax, 8
    cvtsi2ss xmm1, eax
    mulss xmm1, [f_inv24]                ; [0, 1)
    subss xmm1, [f_half]
    mulss xmm1, [f_two]
    mulss xmm1, [rbx + SR_JIT]
    addss xmm0, xmm1
.pitch_set:
    mulss xmm0, [f_q16]
    cvtss2si eax, xmm0
    mov [rdi + Q_STEP], eax
    mov [sound_last_id], r12d
    bts qword [sound_seen], r12
    inc dword [q_head]                   ; publish after the entry is written
.done:
    PROC_END

; start the mixer thread the first time a game window exists
sound_start:
    PROC_BEGIN
    cmp dword [sound_thread_started], 0
    jne .done
    cmp qword [hwnd], 0
    je .done
    mov dword [sound_thread_started], 1
    mov eax, [q_head]                    ; forget requests made before
    mov [q_tail], eax
    xor ecx, ecx
    xor edx, edx
    lea r8, [mixer_thread]
    xor r9d, r9d
    mov qword [rsp + 32], 0
    mov qword [rsp + 40], 0
    call CreateThread
    test rax, rax
    jz .failed
    mov rbx, rax
    mov rcx, rax
    mov edx, 2                           ; THREAD_PRIORITY_HIGHEST
    call SetThreadPriority
    mov rcx, rbx
    call CloseHandle
    jmp .done
.failed:
    mov dword [sound_device_state], SS_FAILED
.done:
    PROC_END

sound_play:
    PROC_BEGIN 16
    cmp dword [opt_sound], 0
    je .done
    cmp dword [sound_device_state], SS_FAILED
    je .done
    mov r12d, ecx
    movss LV(0), xmm1
    movss LV(4), xmm2
    movss LV(8), xmm3
    call sound_start
    mov ecx, r12d
    movss xmm1, LV(0)
    movss xmm2, LV(4)
    movss xmm3, LV(8)
    call sound_gains
    test eax, eax
    jz .done
    mov ecx, r12d
    mov edx, eax
    mov r8d, 1
    call queue_push
.done:
    PROC_END

sound_play_ui:
    PROC_BEGIN
    cmp dword [opt_sound], 0
    je .done
    cmp dword [sound_device_state], SS_FAILED
    je .done
    cmp ecx, NUM_SOUNDS
    jae .done
    mov r12d, ecx
    mov eax, ecx
    shl eax, 5
    lea rbx, [sfx_table]
    add rbx, rax
    cmp qword [rbx + SR_LAYERS], 0
    je .done
    call sound_start
    movss xmm0, [rbx + SR_VOL]
    mulss xmm0, [f_master]
    mulss xmm0, [f_q15]
    cvttss2si eax, xmm0
    mov edx, eax
    shl edx, 16
    or edx, eax
    mov ecx, r12d
    xor r8d, r8d                         ; the same pitch every time
    call queue_push
.done:
    PROC_END

; ---------------------------------------------------------------- mixer
; take the ring entry at rcx into a voice
voice_start:
    PROC_BEGIN
    mov rsi, rcx
    mov r12d, [rsi + Q_ID]
    mov ecx, r12d
    mov edx, [rsi + Q_TAKE]
    call sfx_get
    cmp edx, 2
    jb .done
    mov r13, rax                         ; samples
    mov r14d, edx                        ; count
    ; the same sound already on MAX_SAME_ID voices: restart the oldest
    lea rbx, [voices]
    xor ecx, ecx                         ; voices of this id
    xor edi, edi                         ; the one furthest along
    xor r8d, r8d                         ; its position
    xor r9d, r9d                         ; a free voice
    mov r10, -1                          ; quietest voice
    mov r11d, 0x7FFFFFFF                 ; its gain
    mov r15d, MAX_VOICES
.scan:
    cmp dword [rbx + V_LEN], 0
    jne .busy
    mov r9, rbx
    jmp .next
.busy:
    movzx eax, word [rbx + V_GL]
    movzx edx, word [rbx + V_GR]
    add eax, edx
    cmp eax, r11d
    jge .not_quieter
    mov r11d, eax
    mov r10, rbx
.not_quieter:
    cmp [rbx + V_ID], r12d
    jne .next
    inc ecx
    mov eax, [rbx + V_POS + 4]
    cmp eax, r8d
    jb .next
    mov r8d, eax
    mov rdi, rbx
.next:
    add rbx, V_SIZE
    dec r15d
    jnz .scan
    cmp ecx, MAX_SAME_ID
    jae .fill                            ; rdi = oldest of this sound
    mov rdi, r9
    test rdi, rdi
    jnz .fill
    ; all busy: take the quietest unless the new one is quieter still
    movzx eax, word [rsi + Q_GAIN]
    movzx edx, word [rsi + Q_GAIN + 2]
    add eax, edx
    cmp eax, r11d
    jl .done
    mov rdi, r10
.fill:
    mov [rdi + V_PTR], r13
    mov qword [rdi + V_POS], 0
    mov [rdi + V_LEN], r14d
    mov eax, [rsi + Q_STEP]
    mov [rdi + V_STEP], eax
    mov [rdi + V_ID], r12d
    mov eax, [rsi + Q_GAIN]
    mov [rdi + V_GL], eax
.done:
    PROC_END

; add r8d frames of every voice into mix_acc
mix_voices:
    PROC_BEGIN
    mov r13d, r8d                        ; frames
    lea r14, [voices]
    mov r15d, MAX_VOICES
.voice:
    cmp dword [r14 + V_LEN], 0
    je .next
    mov rsi, [r14 + V_PTR]
    mov r8, [r14 + V_POS]
    mov r9d, [r14 + V_STEP]
    shl r9, 16                           ; 32.32
    mov r10d, [r14 + V_LEN]
    dec r10d                             ; the last sample starts no pair
    movzx r11d, word [r14 + V_GL]
    movzx r12d, word [r14 + V_GR]
    lea rdi, [mix_acc]
    mov ecx, r13d
.frame:
    mov rax, r8
    shr rax, 32
    cmp eax, r10d
    jae .ended
    movsx edx, word [rsi + rax * 2]
    movsx ebx, word [rsi + rax * 2 + 2]
    sub ebx, edx
    mov eax, r8d
    shr eax, 17                          ; fraction, Q15
    imul ebx, eax
    sar ebx, 15
    add edx, ebx
    mov eax, edx
    imul eax, r11d
    sar eax, 15
    add [rdi], eax
    imul edx, r12d
    sar edx, 15
    add [rdi + 4], edx
    add r8, r9
    add rdi, 8
    dec ecx
    jnz .frame
    mov [r14 + V_POS], r8
    jmp .next
.ended:
    mov dword [r14 + V_LEN], 0
.next:
    add r14, V_SIZE
    dec r15d
    jnz .voice
    PROC_END

; sound_mix(rcx = int16 stereo out, edx = frames)
sound_mix:
    PROC_BEGIN
    mov r14, rcx
    mov r15d, edx
    ; new requests
.drain:
    mov eax, [q_tail]
    cmp eax, [q_head]
    je .drained
    and eax, QUEUE_LEN - 1
    shl eax, 4
    lea rcx, [queue]
    add rcx, rax
    call voice_start
    inc dword [q_tail]
    jmp .drain
.drained:
    cmp dword [opt_sound], 0
    jne .chunk
    call voices_clear
.chunk:
    test r15d, r15d
    jle .done
    mov r12d, r15d
    cmp r12d, MIX_CHUNK
    jbe .sized
    mov r12d, MIX_CHUNK
.sized:
    lea rdi, [mix_acc]
    mov ecx, MIX_CHUNK * 2
    xor eax, eax
    rep stosd
    mov r8d, r12d
    call mix_voices
    ; soft limiter and store
    lea rsi, [mix_acc]
    mov ebx, r12d
    add ebx, ebx                         ; values
    xor edi, edi
.limit:
    mov eax, [rsi + rdi * 4]
    mov r8d, eax
    sar r8d, 31                          ; sign mask
    xor eax, r8d
    sub eax, r8d                         ; magnitude
    cmp eax, KNEE
    jbe .store
    sub eax, KNEE
    mov ecx, eax
    add ecx, CEIL - KNEE
    mov edx, CEIL - KNEE
    mul rdx                              ; rdx:rax = excess * headroom
    div rcx
    add eax, KNEE
.store:
    xor eax, r8d
    sub eax, r8d
    mov [r14 + rdi * 2], ax
    inc edi
    cmp edi, ebx
    jb .limit
    lea r14, [r14 + r12 * 4]
    sub r15d, r12d
    jmp .chunk
.done:
    PROC_END

; silence every voice. leaf: rax rcx
voices_clear:
    lea rax, [voices]
    mov ecx, MAX_VOICES
.voice:
    mov dword [rax + V_LEN], 0
    add rax, V_SIZE
    dec ecx
    jnz .voice
    ret

; drop every voice and request (only while no mixer thread runs: tests)
sound_reset:
    mov eax, [q_head]
    mov [q_tail], eax
    mov dword [sound_last_id], -1
    mov qword [sound_seen], 0
    jmp voices_clear

; eax = requests waiting. leaf
sound_queued:
    mov eax, [q_head]
    sub eax, [q_tail]
    ret

; eax = voices playing. leaf: rax rcx rdx
sound_active_voices:
    xor eax, eax
    lea rcx, [voices]
    mov edx, MAX_VOICES
.voice:
    cmp dword [rcx + V_LEN], 0
    je .next
    inc eax
.next:
    add rcx, V_SIZE
    dec edx
    jnz .voice
    ret

; ---------------------------------------------------------------- device
; open wave device ecx (WAVE_MAPPER for the default); eax = 1 on success,
; otherwise sound_device_state says failed and nothing else happens
sound_open_device:
    PROC_BEGIN
    mov ebx, ecx
    xor ecx, ecx
    xor edx, edx                         ; auto reset
    xor r8d, r8d
    xor r9d, r9d
    call CreateEventA
    mov [wave_event], rax
    test rax, rax
    jz .failed
    lea rcx, [hwo]
    mov edx, ebx
    lea r8, [wave_format]
    mov r9, rax
    mov qword [rsp + 32], 0
    mov qword [rsp + 40], CALLBACK_EVENT
    call waveOutOpen
    test eax, eax
    jnz .close_event
    mov dword [sound_device_state], SS_OPEN
    mov eax, 1
    jmp .done
.close_event:
    mov rcx, [wave_event]
    call CloseHandle
.failed:
    mov dword [sound_device_state], SS_FAILED
    xor eax, eax
.done:
    PROC_END

; mix into header number ecx and hand it to the device
fill_buffer:
    PROC_BEGIN
    imul eax, ecx, HDR_SIZE
    lea rbx, [out_hdr]
    add rbx, rax
    mov rcx, [rbx + HDR_DATA]
    mov edx, OUT_FRAMES
    call sound_mix
    mov rcx, [hwo]
    mov rdx, rbx
    mov r8d, HDR_SIZE
    call waveOutWrite
    PROC_END

; the mixer thread: runs until the window is closed
mixer_thread:
    PROC_BEGIN
    mov ecx, WAVE_MAPPER
    call sound_open_device
    test eax, eax
    jz .exit
    xor r12d, r12d
.prepare:
    imul eax, r12d, HDR_SIZE
    lea rbx, [out_hdr]
    add rbx, rax
    imul eax, r12d, OUT_FRAMES * 4
    lea rcx, [out_data]
    add rcx, rax
    mov [rbx + HDR_DATA], rcx
    mov dword [rbx + HDR_LENGTH], OUT_FRAMES * 4
    mov dword [rbx + HDR_FLAGS], 0
    mov rcx, [hwo]
    mov rdx, rbx
    mov r8d, HDR_SIZE
    call waveOutPrepareHeader
    mov ecx, r12d
    call fill_buffer
    inc r12d
    cmp r12d, OUT_BUFFERS
    jb .prepare
.wait:
    mov rcx, [wave_event]
    mov edx, 50
    call WaitForSingleObject
    cmp dword [quit_flag], 0
    jne .shutdown
    xor r12d, r12d
.refill:
    imul eax, r12d, HDR_SIZE
    lea rbx, [out_hdr]
    test dword [rbx + rax + HDR_FLAGS], WHDR_DONE
    jz .not_done
    mov ecx, r12d
    call fill_buffer
.not_done:
    inc r12d
    cmp r12d, OUT_BUFFERS
    jb .refill
    jmp .wait
.shutdown:
    mov rcx, [hwo]
    call waveOutReset
    xor r12d, r12d
.unprepare:
    imul eax, r12d, HDR_SIZE
    lea rdx, [out_hdr]
    add rdx, rax
    mov rcx, [hwo]
    mov r8d, HDR_SIZE
    call waveOutUnprepareHeader
    inc r12d
    cmp r12d, OUT_BUFFERS
    jb .unprepare
    mov rcx, [hwo]
    call waveOutClose
    mov rcx, [wave_event]
    call CloseHandle
    mov dword [sound_device_state], SS_CLOSED
.exit:
    xor eax, eax
    PROC_END

; ---------------------------------------------------------------- hooks
; fire crackles and lava bubbles: look at some cells around the player every
; tick and let what is found there speak now and then
sound_ambient:
    PROC_BEGIN 16
    cmp dword [opt_sound], 0
    je .done
    roundss xmm0, [player_x], 1
    cvttss2si r12d, xmm0
    add r12d, [world_origin_x]
    roundss xmm0, [player_y], 1
    cvttss2si r13d, xmm0
    roundss xmm0, [player_z], 1
    cvttss2si r14d, xmm0
    add r14d, [world_origin_z]
    mov r15d, AMB_SAMPLES
.sample:
    call snd_random
    mov ebx, eax
    ; x, z in -8..8, y in -4..4
    movzx ecx, bl
    imul ecx, ecx, AMB_RADIUS * 2 + 1
    shr ecx, 8
    lea esi, [r12 + rcx - AMB_RADIUS]    ; x
    movzx ecx, bh
    imul ecx, ecx, AMB_RADIUS * 2 + 1
    shr ecx, 8
    lea edi, [r14 + rcx - AMB_RADIUS]    ; z
    shr ebx, 16
    movzx ecx, bl
    imul ecx, ecx, AMB_RADIUS + 1
    shr ecx, 8
    lea ebp, [r13 + rcx - AMB_RADIUS / 2] ; y
    mov ecx, esi
    mov edx, ebp
    mov r8d, edi
    call get_block
    cmp eax, B_FIRE
    je .fire
    cmp eax, B_LAVA
    je .lava
    cmp eax, B_LAVA_FLOW
    je .lava
.next:
    dec r15d
    jnz .sample
    jmp .done
.fire:
    call snd_random
    xor edx, edx
    mov ecx, 3
    div ecx
    test edx, edx
    jnz .next
    mov ebx, S_FIRE
    jmp .speak
.lava:
    mov ecx, esi
    lea edx, [rbp + 1]
    mov r8d, edi
    call get_block
    test eax, eax                        ; only an open surface bubbles
    jnz .next
    call snd_random
    test eax, 63 << 8
    jnz .next
    mov ebx, S_LAVA_POP
.speak:                                  ; one sound per tick at most
    mov eax, esi
    sub eax, [world_origin_x]
    cvtsi2ss xmm1, eax
    addss xmm1, [f_half]
    cvtsi2ss xmm2, ebp
    addss xmm2, [f_half]
    mov eax, edi
    sub eax, [world_origin_z]
    cvtsi2ss xmm3, eax
    addss xmm3, [f_half]
    mov ecx, ebx
    call sound_play
.done:
    PROC_END

FRAME sound_start                        ; warm the device up in the window
TICK sound_ambient
