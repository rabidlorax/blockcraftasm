; Blockcraft ASM - tests of the sounds and the mixer. Owner: P07 SOUND.
; Nothing here opens an audio device: sounds are checked as numbers.
%include "testlib.inc"
%include "audio/sfx.inc"

%define TEST_SEED  12345
%define MIX_N      4410                  ; 0.1 s

section .rdata align=8
f_8000:     dd 8000.0
f_rate:     dd 44100.0

; every S_* id that must sound
all_ids:
    db S_DIG + MAT_STONE, S_DIG + MAT_WOOD, S_DIG + MAT_GRAVEL
    db S_DIG + MAT_GRASS, S_DIG + MAT_CLOTH, S_DIG + MAT_SAND, S_DIG + MAT_GLASS
    db S_STEP + MAT_STONE, S_STEP + MAT_WOOD, S_STEP + MAT_GRAVEL
    db S_STEP + MAT_GRASS, S_STEP + MAT_CLOTH, S_STEP + MAT_SAND, S_STEP + MAT_GLASS
    db S_GLASS_BREAK, S_POP, S_SPLASH, S_SWIM, S_BOW, S_ARROW_HIT, S_FUSE
    db S_EXPLODE, S_FIRE, S_HURT, S_PIG_IDLE, S_PIG_HURT, S_SHEEP_IDLE
    db S_SHEEP_HURT, S_ZOMBIE_IDLE, S_MOB_HURT, S_DOOR, S_CLICK, S_LAVA_POP
    db S_FIZZ, S_FLINT, S_EAT
N_IDS equ $ - all_ids

; id, shortest and longest length in milliseconds, lowest and highest
; brightness (energy of the sample-to-sample difference / energy, x 1000:
; about 20 for 1 kHz, 600 for 6 kHz)
spectrum:
    dw S_EXPLODE,        1200, 2200,    0,   30
    dw S_DIG + MAT_CLOTH, 100,  300,    1,   40
    dw S_DIG + MAT_WOOD,  100,  300,    3,   80
    dw S_DIG + MAT_STONE, 100,  300,  120,  900
    dw S_DIG + MAT_SAND,  100,  350,  500, 1800
    dw S_STEP + MAT_STONE, 50,  200,   30,  500
    dw S_STEP + MAT_WOOD,  50,  200,    1,   30
    dw S_GLASS_BREAK,     300,  800,  550, 3000
    dw S_FUSE,           1000, 2000,  350, 1500
    dw S_FIZZ,            400,  900,  300, 1500
    dw S_CLICK,            15,   80,    5,  120
    dw S_POP,              50,  200,    1,   30
    dw S_SPLASH,          400, 1200,   20,  600
    dw S_PIG_IDLE,        250,  900,    2,   40
    dw S_PIG_HURT,        200,  700,   20,  200
    dw S_SHEEP_IDLE,      500, 1100,   10,  100
    dw S_ZOMBIE_IDLE,     700, 1500,    1,   20
N_SPECTRUM equ ($ - spectrum) / 10

section .bss
alignb 16
mixbuf:     resw MIX_N * 2
saved_cam:  resd 4
hashes:     resq N_IDS
st_len:     resd 1
st_peak:    resd 1
st_clip:    resd 1
st_rms:     resd 1
st_bright:  resd 1                       ; x 1000
st_first:   resd 1
st_last:    resd 1
st_mean:    resd 1
st_hash:    resq 1
mx_peak:    resd 1
mx_left:    resq 1                       ; energy
mx_right:   resq 1

section .text

; measure take edx of sound ecx into st_*; eax = its length (0: none)
sound_stats:
    PROC_BEGIN
    call sfx_get
    mov [st_len], edx
    test edx, edx
    jz .done
    mov rsi, rax
    mov ebx, edx                         ; count
    xor ecx, ecx
    xor edi, edi                         ; peak
    xor r8d, r8d                         ; clipped samples
    xor r9, r9                           ; sum of squares
    xor r10, r10                         ; sum of squared differences
    xor r11, r11                         ; sum
    xor r12d, r12d                       ; previous
    mov r13, 1469598103934665603         ; FNV-1a
    mov r14, 1099511628211
.sample:
    movsx rax, word [rsi + rcx * 2]
    xor r13, rax
    imul r13, r14
    add r11, rax
    mov rdx, rax
    imul rdx, rdx
    add r9, rdx
    mov rdx, rax
    sub rdx, r12
    imul rdx, rdx
    add r10, rdx
    mov r12, rax
    mov rdx, rax
    neg rdx
    cmovs rdx, rax                       ; |sample|
    cmp edx, edi
    cmovg edi, edx
    cmp edx, 32767
    jb .not_clipped
    inc r8d
.not_clipped:
    inc ecx
    cmp ecx, ebx
    jb .sample
    mov [st_peak], edi
    mov [st_clip], r8d
    mov [st_hash], r13
    movsx eax, word [rsi]
    mov [st_first], eax
    movsx eax, word [rsi + rbx * 2 - 2]
    mov [st_last], eax
    mov rax, r11
    cqo
    idiv rbx
    mov [st_mean], eax
    cvtsi2sd xmm0, r9
    cvtsi2sd xmm1, rbx
    divsd xmm0, xmm1
    sqrtsd xmm0, xmm0
    cvtsd2si eax, xmm0
    mov [st_rms], eax
    imul rax, r10, 1000
    xor edx, edx
    test r9, r9
    jz .flat
    div r9
.flat:
    mov [st_bright], eax
.done:
    mov eax, [st_len]
    PROC_END

; ---------------------------------------------------------------- synthesis
TEST test_all_sounds, "sound: every id has clean, non-silent audio"
test_all_sounds:
    PROC_BEGIN 32
    call sfx_init
    ; LV(0) missing, LV(4) bad level, LV(8) bad ends, LV(12) bad length
    xor eax, eax
    mov LV(0), eax
    mov LV(4), eax
    mov LV(8), eax
    mov LV(12), eax
    xor r12d, r12d                       ; index into all_ids
.id:
    lea rax, [all_ids]
    movzx r13d, byte [rax + r12]         ; id
    mov eax, r13d
    shl eax, 5
    lea rcx, [sfx_table]
    mov r15d, [rcx + rax + SR_VARS]
    test r15d, r15d
    jnz .takes
    inc dword LV(0)
    jmp .next_id
.takes:
    xor r14d, r14d                       ; take
.take:
    mov ecx, r13d
    mov edx, r14d
    call sound_stats
    test eax, eax
    jnz .there
    inc dword LV(0)
    jmp .next_take
.there:
    cmp dword [st_peak], 16000
    jl .bad_level
    cmp dword [st_peak], 32000
    jg .bad_level
    cmp dword [st_clip], 0
    jne .bad_level
    cmp dword [st_rms], 800
    jge .level_ok
.bad_level:
    inc dword LV(4)
    mov ecx, r13d
    call t_print_num
.level_ok:
    mov eax, [st_first]
    add eax, 2000
    cmp eax, 4000
    ja .bad_end
    cmp dword [st_last], 0
    jne .bad_end
    mov eax, [st_mean]
    add eax, 100
    cmp eax, 200
    jbe .ends_ok
.bad_end:
    inc dword LV(8)
    mov ecx, r13d
    call t_print_num
.ends_ok:
    cmp dword [st_len], SFX_RATE / 50    ; 20 ms .. 2.5 s
    jl .bad_length
    cmp dword [st_len], SFX_RATE * 5 / 2
    jle .next_take
.bad_length:
    inc dword LV(12)
.next_take:
    cmp r14d, 0
    jne .not_first
    mov rax, [st_hash]
    lea rcx, [hashes]
    mov [rcx + r12 * 8], rax
.not_first:
    inc r14d
    cmp r14d, r15d
    jb .take
.next_id:
    inc r12d
    cmp r12d, N_IDS
    jb .id
    xor edx, edx
    cmp dword LV(0), 0
    sete dl
    CHECK "every sound id and take has samples"
    xor edx, edx
    cmp dword LV(4), 0
    sete dl
    CHECK "loud enough (peak 16000..32000, rms >= 800), nothing clips"
    xor edx, edx
    cmp dword LV(8), 0
    sete dl
    CHECK "starts softly, ends at zero, no offset"
    xor edx, edx
    cmp dword LV(12), 0
    sete dl
    CHECK "lengths between 20 ms and 2.5 s"
    ; no two ids sound the same
    xor ebx, ebx                         ; equal pairs
    lea rsi, [hashes]
    xor ecx, ecx
.a:
    lea edx, [rcx + 1]
.b:
    cmp edx, N_IDS
    jae .next_a
    mov rax, [rsi + rcx * 8]
    cmp rax, [rsi + rdx * 8]
    jne .differ
    inc ebx
.differ:
    inc edx
    jmp .b
.next_a:
    inc ecx
    cmp ecx, N_IDS
    jb .a
    xor edx, edx
    test ebx, ebx
    sete dl
    CHECK "no two sounds are the same"
    ; takes of one material differ
    mov ecx, S_DIG + MAT_STONE
    xor edx, edx
    call sound_stats
    mov rbx, [st_hash]
    mov ecx, S_DIG + MAT_STONE
    mov edx, 1
    call sound_stats
    xor edx, edx
    cmp rbx, [st_hash]
    setne dl
    CHECK "the takes of a material sound differ"
    ; ids that are not sounds are empty
    mov ecx, S_DIG + MAT_NONE
    xor edx, edx
    call sfx_get
    mov ebx, edx
    mov ecx, NUM_SOUNDS + 5
    xor edx, edx
    call sfx_get
    or ebx, edx
    xor edx, edx
    test ebx, ebx
    sete dl
    CHECK "unused ids have no audio"
    PROC_END

TEST test_spectrum, "sound: lengths and spectra fit what they are"
test_spectrum:
    PROC_BEGIN 16
    call sfx_init
    xor r12d, r12d                       ; row
    mov dword LV(0), 0                   ; bad rows
.row:
    imul eax, r12d, 10
    lea rsi, [spectrum]
    add rsi, rax
    movzx ecx, word [rsi]
    mov r13d, ecx
    xor edx, edx
    call sound_stats
    imul eax, eax, 10
    xor edx, edx
    mov ecx, SFX_RATE / 100
    div ecx                              ; milliseconds
    movzx ecx, word [rsi + 2]
    cmp eax, ecx
    jl .bad
    movzx ecx, word [rsi + 4]
    cmp eax, ecx
    jg .bad
    movzx ecx, word [rsi + 6]
    cmp [st_bright], ecx
    jl .bad
    movzx ecx, word [rsi + 8]
    cmp [st_bright], ecx
    jle .next
.bad:
    inc dword LV(0)
    mov ecx, r13d                        ; which id, how bright
    call t_print_num
    mov ecx, [st_bright]
    call t_print_num
.next:
    inc r12d
    cmp r12d, N_SPECTRUM
    jb .row
    xor edx, edx
    cmp dword LV(0), 0
    sete dl
    CHECK "explosion low, wood and cloth dull, sand and glass bright, ..."
    PROC_END

; every float in every layer must be 0 or a normal number (an integer typed
; where a float belongs would read as a denormal)
TEST test_recipes, "sound: recipe data is well formed"
test_recipes:
    PROC_BEGIN
    xor r12d, r12d                       ; id
    xor r13d, r13d                       ; bad values
.id:
    mov eax, r12d
    shl eax, 5
    lea rbx, [sfx_table]
    add rbx, rax
    mov rsi, [rbx + SR_LAYERS]
    test rsi, rsi
    jz .next
    mov edi, [rbx + SR_COUNT]
    imul edi, edi, LAYER_SIZE / 4
.value:
    mov eax, [rsi]
    add eax, eax                         ; drop the sign
    jz .ok
    cmp eax, 0x00800000 * 2
    jae .ok
    inc r13d
.ok:
    add rsi, 4
    dec edi
    jnz .value
    cmp dword [rbx + SR_VARS], 1
    jl .wrong
    cmp dword [rbx + SR_VARS], SFX_VARIANTS
    jle .next
.wrong:
    inc r13d
.next:
    inc r12d
    cmp r12d, NUM_SOUNDS
    jb .id
    xor edx, edx
    test r13d, r13d
    sete dl
    CHECK "all layer values are floats, takes within limits"
    PROC_END

; ---------------------------------------------------------------- listening
; put the camera at (8, 70, 8) looking along +z; screen right is then -x
listen_here:
    mov dword [cam_x], __float32__(8.0)
    mov dword [cam_y], __float32__(70.0)
    mov dword [cam_z], __float32__(8.0)
    mov dword [cam_yaw], 0
    mov dword [opt_sound], 1
    ret

; eax = gains of sound %1 at the camera + (%2, %3, %4)
%macro GAINS 4
    mov ecx, %1
    mov eax, __float32__(%2)
    movd xmm1, eax
    addss xmm1, [cam_x]
    mov eax, __float32__(%3)
    movd xmm2, eax
    addss xmm2, [cam_y]
    mov eax, __float32__(%4)
    movd xmm3, eax
    addss xmm3, [cam_z]
    call sound_gains
%endmacro

; the same for sound_play
%macro PLAY 4
    mov ecx, %1
    mov eax, __float32__(%2)
    movd xmm1, eax
    addss xmm1, [cam_x]
    mov eax, __float32__(%3)
    movd xmm2, eax
    addss xmm2, [cam_y]
    mov eax, __float32__(%4)
    movd xmm3, eax
    addss xmm3, [cam_z]
    call sound_play
%endmacro

TEST test_attenuation, "sound: distance fades, left and right pan"
test_attenuation:
    PROC_BEGIN
    call sfx_init
    call listen_here
    GAINS S_POP, 0.0, 0.0, 1.0
    mov r12d, eax
    GAINS S_POP, 0.0, 0.0, 8.0
    mov r13d, eax
    GAINS S_POP, 0.0, 0.0, 15.0
    mov r14d, eax
    GAINS S_POP, 0.0, 0.0, 17.0
    mov r15d, eax
    movzx eax, r12w
    movzx ecx, r13w
    movzx edx, r14w
    xor ebx, ebx
    cmp eax, ecx
    jle .fade_done
    cmp ecx, edx
    jle .fade_done
    test edx, edx
    jz .fade_done
    mov ebx, 1
.fade_done:
    mov edx, ebx
    CHECK "quieter with distance"
    xor edx, edx
    test r15d, r15d
    sete dl
    CHECK "silent beyond 16 blocks"
    ; centre: both ears equal
    mov eax, r13d
    shr eax, 16
    movzx ecx, r13w
    xor edx, edx
    cmp eax, ecx
    sete dl
    CHECK "straight ahead is equal in both ears"
    GAINS S_EXPLODE, 0.0, 0.0, 40.0
    mov ebx, eax
    GAINS S_EXPLODE, 0.0, 0.0, 70.0
    xor edx, edx
    test ebx, ebx
    jz .range_done
    test eax, eax
    sete dl
.range_done:
    CHECK "an explosion carries to 64 blocks"
    ; 4 blocks to the right (-x at yaw 0)
    GAINS S_POP, -4.0, 0.0, 0.0
    movzx ecx, ax
    shr eax, 16
    xor edx, edx
    cmp eax, ecx
    seta dl
    CHECK "a sound on the right is louder in the right ear"
    GAINS S_POP, 4.0, 0.0, 0.0
    movzx ecx, ax
    shr eax, 16
    xor edx, edx
    cmp ecx, eax
    seta dl
    CHECK "a sound on the left is louder in the left ear"
    mov dword [cam_yaw], __float32__(3.14159265)
    GAINS S_POP, -4.0, 0.0, 0.0
    movzx ecx, ax
    shr eax, 16
    xor edx, edx
    cmp ecx, eax
    seta dl
    CHECK "turning around swaps the ears"
    GAINS S_DIG + MAT_NONE, 0.0, 0.0, 1.0
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "the silent material is never heard"
    PROC_END

; ---------------------------------------------------------------- mixer
; edi = max(edi, |%1|)
%macro PEAK_OF 1
    mov r10, %1
    neg r10
    cmovs r10, %1
    cmp r10d, edi
    cmovg edi, r10d
%endmacro

; mix MIX_N frames into mixbuf and measure them: mx_peak, mx_left, mx_right
mix_some:
    PROC_BEGIN
    lea rcx, [mixbuf]
    mov edx, MIX_N
    call sound_mix
    lea rsi, [mixbuf]
    xor ecx, ecx
    xor edi, edi                         ; peak
    xor r8, r8                           ; left energy
    xor r9, r9                           ; right energy
.frame:
    movsx rax, word [rsi + rcx * 4]
    movsx rdx, word [rsi + rcx * 4 + 2]
    mov r10, rax
    imul r10, r10
    add r8, r10
    mov r10, rdx
    imul r10, r10
    add r9, r10
    PEAK_OF rax
    PEAK_OF rdx
    inc ecx
    cmp ecx, MIX_N
    jb .frame
    mov [mx_peak], edi
    mov [mx_left], r8
    mov [mx_right], r9
    PROC_END

TEST test_mixer, "sound: the mixer plays, pans, limits and mutes"
test_mixer:
    PROC_BEGIN
    call sfx_init
    call listen_here
    call sound_reset
    call mix_some
    xor edx, edx
    cmp dword [mx_peak], 0
    sete dl
    CHECK "silence with nothing to play"
    mov ecx, S_CLICK
    call sound_play_ui
    call sound_queued
    xor edx, edx
    cmp eax, 1
    sete dl
    CHECK "a request waits for the mixer"
    call mix_some
    xor edx, edx
    cmp dword [mx_peak], 3000
    setg dl
    CHECK "the click comes out"
    mov rax, [mx_left]
    xor edx, edx
    cmp rax, [mx_right]
    sete dl
    CHECK "a menu sound is central"
    call mix_some
    call sound_active_voices
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "the voice ends with the sound"
    ; positional, to the right
    call sound_reset
    PLAY S_SPLASH, -5.0, 0.0, 0.0
    call mix_some
    mov rax, [mx_left]
    add rax, rax
    xor edx, edx
    cmp [mx_right], rax
    seta dl
    CHECK "a splash on the right comes mostly from the right"
    ; never more than MAX_SAME_ID of one sound
    call sound_reset
    mov ebx, 10
.same:
    mov ecx, S_CLICK
    call sound_play_ui
    dec ebx
    jnz .same
    lea rcx, [mixbuf]
    mov edx, 16
    call sound_mix
    call sound_active_voices
    xor edx, edx
    cmp eax, MAX_SAME_ID
    sete dl
    CHECK "one sound takes at most 4 voices"
    ; a flood of everything at once: voices and level stay in bounds
    call sound_reset
    mov ebx, 1000
.flood:
    mov eax, ebx
    xor edx, edx
    mov ecx, N_IDS
    div ecx
    lea rax, [all_ids]
    movzx ecx, byte [rax + rdx]
    call sound_play_ui
    dec ebx
    jnz .flood
    call sound_queued
    xor edx, edx
    cmp eax, QUEUE_LEN
    sete dl
    CHECK "a flood of requests fills the ring and no more"
    mov dword [mx_peak], 0
    xor ebx, ebx                         ; highest peak
    mov r12d, 5
.loud:
    call mix_some
    cmp [mx_peak], ebx
    cmovg ebx, [mx_peak]
    dec r12d
    jnz .loud
    xor edx, edx
    cmp ebx, 16000
    jl .loud_done
    cmp ebx, 32767
    setl dl
.loud_done:
    CHECK "many sounds together are loud but never clip"
    call sound_reset
    mov ebx, 30
.many:
    mov eax, ebx
    dec eax
    lea rcx, [all_ids]
    movzx ecx, byte [rcx + rax]
    call sound_play_ui
    dec ebx
    jnz .many
    lea rcx, [mixbuf]
    mov edx, 16
    call sound_mix
    call sound_active_voices
    xor edx, edx
    cmp eax, MAX_VOICES
    sete dl
    CHECK "at most 24 voices"
    ; sound off: nothing is queued and what played stops
    mov dword [opt_sound], 0
    call mix_some
    call sound_active_voices
    xor edx, edx
    test eax, eax
    jnz .off_done
    cmp dword [mx_peak], 0
    sete dl
.off_done:
    CHECK "sound off silences the voices"
    mov ecx, S_CLICK
    call sound_play_ui
    PLAY S_POP, 0.0, 0.0, 1.0
    call sound_queued
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "sound off queues nothing"
    mov dword [opt_sound], 1
    call sound_reset
    PROC_END

TEST test_device, "sound: no window, no device; a missing device is quiet"
test_device:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world                         ; frames run, with their hooks
    call listen_here
    call sound_reset
    mov ecx, S_CLICK
    call sound_play_ui
    PLAY S_POP, 0.0, 0.0, 1.0
    mov ecx, 10
    call t_run
    xor edx, edx
    cmp dword [sound_thread_started], 0
    jne .closed_done
    cmp dword [sound_device_state], 0
    sete dl
.closed_done:
    CHECK "without a game window no audio device is touched"
    ; a device number that does not exist: the open call fails, nothing opens
    mov ecx, 9999
    call sound_open_device
    xor edx, edx
    test eax, eax
    jnz .failed_done
    cmp dword [sound_device_state], 2
    sete dl
.failed_done:
    CHECK "opening a missing device fails quietly"
    call sound_reset
    mov ecx, S_CLICK
    call sound_play_ui
    PLAY S_POP, 0.0, 0.0, 1.0
    call sound_queued
    xor edx, edx
    test eax, eax
    sete dl
    CHECK "with no device, requests are dropped"
    mov dword [sound_device_state], 0
    PROC_END

TEST test_ambient, "sound: fire crackles and lava pops near the player"
test_ambient:
    PROC_BEGIN
    mov ecx, TEST_SEED
    mov edx, 2
    call t_world
    ; an empty box around the player, then a few fire blocks in it
    cvttss2si r12d, [player_x]
    add r12d, [world_origin_x]
    mov r13d, 100                        ; y
    cvttss2si r14d, [player_z]
    add r14d, [world_origin_z]
    mov dword [player_y], __float32__(100.0)
    mov ecx, B_FIRE
    call fill_around
    call listen_ambient
    xor edx, edx
    cmp eax, S_FIRE
    sete dl
    CHECK "fire nearby is heard"
    mov ecx, B_LAVA
    call fill_around
    call listen_ambient
    xor edx, edx
    cmp eax, S_LAVA_POP
    sete dl
    CHECK "an open lava surface nearby pops"
    mov ecx, B_AIR
    call fill_around
    call listen_ambient
    xor edx, edx
    cmp eax, -1
    sete dl
    CHECK "nothing without fire or lava"
    call sound_reset
    PROC_END

; fill the 17 x 9 x 17 box around the player with air, and block ecx on its
; middle layer. r12d, r13d, r14d = player block
fill_around:
    PROC_BEGIN
    mov ebp, ecx
    mov esi, -4                          ; dy
.y:
    mov edi, -8                          ; dz
.z:
    mov ebx, -8                          ; dx
.x:
    xor r9d, r9d
    test esi, esi
    jnz .set
    mov r9d, ebp
.set:
    lea ecx, [r12 + rbx]
    lea edx, [r13 + rsi]
    lea r8d, [r14 + rdi]
    call world_set_raw
    inc ebx
    cmp ebx, 8
    jle .x
    inc edi
    cmp edi, 8
    jle .z
    inc esi
    cmp esi, 4
    jle .y
    PROC_END

; run the ambient tick 50 times; eax = id of the last sound asked for or -1
listen_ambient:
    PROC_BEGIN
    call sound_reset
    mov eax, [player_x]
    mov [cam_x], eax
    mov eax, [player_y]
    mov [cam_y], eax
    mov eax, [player_z]
    mov [cam_z], eax
    mov dword [opt_sound], 1
    mov ebx, 50
.tick:
    call sound_ambient
    dec ebx
    jnz .tick
    mov eax, [sound_last_id]
    PROC_END
