; Blockcraft ASM - global state shared between modules. Owner: ARCH (frozen).
; Packages read and write these values but do not add or remove any here;
; a package keeps its own state in its own files and exports it with `global`.
%include "common.inc"

; ---- screen, input
global framebuf, zbuf, keys, pressed, hwnd, quit_flag, captured
global mouse_l, mouse_r, click_l, click_r, click_m, mouse_x, mouse_y, wheel_steps
; ---- player (positions are relative to world_origin_x / world_origin_z)
global player_x, player_y, player_z, vel_x, vel_y, vel_z, yaw, pitch
global on_ground, flying, in_water, in_lava, slot
global p_health, p_air, p_fire, p_hurt, p_invuln, p_fall, p_dead, p_death_ticks
global p_armor_pts, p_swing, p_name
; ---- aiming
global target_valid, target_x, target_y, target_z, target_face
global place_x, place_y, place_z, target_entity
; ---- inventory
global inv_main, inv_armor, inv_craft, inv_craft_out, inv_cursor
; ---- world
global world_seed, world_origin_x, world_origin_z, world_time, tick_count
global sky_darken, spawn_x, spawn_y, spawn_z, world_slot, load_radius
; ---- camera (set every frame by view_setup_camera, read by the renderer)
global cam_x, cam_y, cam_z, cam_yaw, cam_pitch, cam_roll, view_mode
global render_dist, fog_start, fog_end
; ---- options (MENUS owns the screen that edits them and their file)
global opt_render, opt_fancy, opt_bobbing, opt_anaglyph, opt_limit_fps
global opt_difficulty, opt_music, opt_sound, opt_invert, opt_show_fps
global keybind
; ---- HUD and UI
global ui_screen, ui_stack, ui_depth, msg_ptr, msg_timer, name_timer
global show_info, fps_value, cloud_scroll, game_paused

section .data
align 4
p_health:       dd 20
p_air:          dd 300
render_dist:    dd 128.0                ; blocks the ray caster walks at most
fog_start:      dd 76.0
fog_end:        dd 120.0
load_radius:    dd 9                    ; chunks loaded around the player
opt_render:     dd 1                    ; 0 far, 1 normal, 2 short, 3 tiny
opt_fancy:      dd 1
opt_bobbing:    dd 1
opt_limit_fps:  dd 1
opt_difficulty: dd 2                    ; 0 peaceful, 1 easy, 2 normal, 3 hard
opt_music:      dd 1
opt_sound:      dd 1
opt_show_fps:   dd 0
world_slot:     dd 1
; key bindings, indexed by KB_* (see ARCHITECTURE.md): virtual-key codes
keybind:        db 'W', 'A', 'S', 'D', VK_SPACE, 'E', 'Q', 'F', 'T', 0, 0, 0, 0, 0, 0, 0
p_name:         db "Player", 0
                times 32 - 7 db 0

section .bss
alignb 16
framebuf:       resd SCR_W * SCR_H      ; 0x00RRGGBB, top-down
zbuf:           resd SCR_W * SCR_H      ; float distance of each pixel from the eye
keys:           resb 256                ; 1 while held
pressed:        resb 256                ; 1 for the frame it went down

alignb 8
inv_main:       resb INV_MAIN * STACK_SIZE
inv_armor:      resb INV_ARMOR * STACK_SIZE
inv_craft:      resb 4 * STACK_SIZE
inv_craft_out:  resb STACK_SIZE
inv_cursor:     resb STACK_SIZE
world_time:     resq 1                  ; ticks since the world was made
tick_count:     resq 1                  ; ticks since the program started
hwnd:           resq 1
msg_ptr:        resq 1
ui_screen:      resq 1                  ; top screen, 0 = playing
ui_stack:       resq 8
target_entity:  resq 1                  ; entity under the crosshair or 0

player_x:       resd 1                  ; feet position (x, y, z stay together)
player_y:       resd 1
player_z:       resd 1
vel_x:          resd 1                  ; blocks per second
vel_y:          resd 1
vel_z:          resd 1
yaw:            resd 1                  ; 0 looks along +z, positive turns left
pitch:          resd 1                  ; positive looks up
on_ground:      resd 1
flying:         resd 1
in_water:       resd 1
in_lava:        resd 1
slot:           resd 1                  ; selected hotbar slot 0..8
p_fire:         resd 1
p_hurt:         resd 1
p_invuln:       resd 1
p_fall:         resd 1                  ; float
p_dead:         resd 1
p_death_ticks:  resd 1
p_armor_pts:    resd 1
p_swing:        resd 1                  ; float swing progress 0..1 (VIEW)
captured:       resd 1                  ; mouse is grabbed
quit_flag:      resd 1
game_paused:    resd 1
mouse_l:        resd 1
mouse_r:        resd 1
click_l:        resd 1
click_r:        resd 1
click_m:        resd 1
mouse_x:        resd 1                  ; cursor in framebuffer pixels
mouse_y:        resd 1
wheel_steps:    resd 1
target_valid:   resd 1
target_x:       resd 1                  ; absolute block coordinates
target_y:       resd 1
target_z:       resd 1
target_face:    resd 1                  ; 0 -y, 1 +y, 2 -z, 3 +z, 4 -x, 5 +x
place_x:        resd 1
place_y:        resd 1
place_z:        resd 1
world_seed:     resd 1
world_origin_x: resd 1                  ; multiple of 16
world_origin_z: resd 1
sky_darken:     resd 1                  ; 0 day .. 11 night, subtracted from sky light
spawn_x:        resd 1
spawn_y:        resd 1
spawn_z:        resd 1
cam_x:          resd 1                  ; eye, relative to the origin
cam_y:          resd 1
cam_z:          resd 1
cam_yaw:        resd 1
cam_pitch:      resd 1
cam_roll:       resd 1
view_mode:      resd 1                  ; 0 first person, 1 third person
opt_anaglyph:   resd 1
opt_invert:     resd 1
ui_depth:       resd 1
msg_timer:      resd 1
name_timer:     resd 1
show_info:      resd 1
fps_value:      resd 1
cloud_scroll:   resd 1
