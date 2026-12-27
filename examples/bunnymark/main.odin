package main

import "core:math/rand"

import slate "../../src"


// =============================================================================
// Constants
// =============================================================================

APPLICATION_NAME :: "slate"

BUNNY_SPRITE_RESOURCE_ID :: "bunnymark:bunny"
MAXIMUM_BUNNIES :: 80_000

// NOTE: I believe this is the default for rlgl
MAXIMUM_BATCH_ELEMENTS :: 8192
SPAWN_PER_FRAME :: 100

// =============================================================================
// Types
// =============================================================================

Bunny :: struct {
    position: slate.Vector2,
    speed:    slate.Vector2,
    colour:   slate.Colour,
}

Bunnymark_State :: struct {
    bunnies:      [dynamic]Bunny,
    bunny_sprite: slate.Sprite_Handle,
    paused:       bool,
}

// =============================================================================
// Entry Point
// =============================================================================

main :: proc() {
    callbacks := slate.Callbacks {
        register = register,
        init     = init,
    }

    window_config := slate.DEFAULT_WINDOW_CONFIG
    window_config.flags = {.High_DPI}
    window_config.width = 800
    window_config.height = 450
    window_config.title = "Slate Demo | Bunnymark"
    window_config.target_fps = 0

    slate.atlas_set_filter(.Point)
    slate.run(APPLICATION_NAME, callbacks, window_config)
}

register :: proc() {
    // slate.vfs_mount_directory("modules/bunnymark", "bunnymark")
}

init :: proc() {
    slate.set_target_fps(0)

    slate.register_scene("bunnymark:world", slate.Scene{is_opaque = true, is_blocking = true, create = bunnymark_create, on_step = bunnymark_on_step, on_draw = bunnymark_on_draw, on_draw_gui = bunnymark_on_draw_gui, destroy = bunnymark_destroy})

    slate.scene_push("bunnymark:world")
}

// =============================================================================
// Bunnymark Scene Implementation
// =============================================================================

bunnymark_create :: proc() -> rawptr {
    state := new(Bunnymark_State)
    state.bunnies = make([dynamic]Bunny)
    state.paused = false

    if handle, found := slate.get_sprite_handle(BUNNY_SPRITE_RESOURCE_ID); found {
        state.bunny_sprite = handle
    } else {
        state.bunny_sprite = slate.get_default_sprite_handle()
    }

    return state
}

bunnymark_destroy :: proc() {
    if state, exists := slate.scene_get_user_data(Bunnymark_State); exists {
        delete(state.bunnies)
        free(state)
    }
}

bunnymark_on_step :: proc(delta_time: f32) {
    state, exists := slate.scene_get_user_data(Bunnymark_State)
    if !exists {
        return
    }

    // Toggle pause with 'P'
    if slate.is_key_pressed(.P) {
        state.paused = !state.paused
    }

    // Hold left mouse button to spawn batches of bunnies
    if slate.is_mouse_button_down(.LEFT) {
        mouse_position := slate.get_mouse_position()

        for _ in 0 ..< SPAWN_PER_FRAME {
            if len(state.bunnies) >= MAXIMUM_BUNNIES {
                break
            }

            random_red := u8(rand.int_range(50, 241))
            random_green := u8(rand.int_range(80, 241))
            random_blue := u8(rand.int_range(100, 241))

            bunny := Bunny {
                position = mouse_position,
                speed    = slate.Vector2{rand.float32_range(-250.0, 250.0), rand.float32_range(-250.0, 250.0)},
                colour   = slate.Colour{random_red, random_green, random_blue, 255},
            }

            append(&state.bunnies, bunny)
        }
    }

    if state.paused {
        return
    }

    window_width, window_height := slate.get_window_size()
    origin := slate.sprite_get_origin(state.bunny_sprite)

    TOP_BAR_OFFSET :: 40.0

    // Integrate positions and bounce off screen boundaries
    for &bunny in state.bunnies {
        bunny.position += bunny.speed * delta_time

        if (bunny.position.x + origin.x) > window_width || (bunny.position.x - origin.x) < 0.0 {
            bunny.speed.x *= -1.0
        }

        if (bunny.position.y + origin.y) > window_height || (bunny.position.y - origin.y - TOP_BAR_OFFSET) < 0.0 {
            bunny.speed.y *= -1.0
        }
    }
}

bunnymark_on_draw :: proc(delta_time: f32, alpha: f32) {
    state, exists := slate.scene_get_user_data(Bunnymark_State)
    if !exists {
        return
    }

    slate.clear_window(slate.SLATE)

    // Render all active bunnies
    for bunny in state.bunnies {
        slate.draw_sprite(state.bunny_sprite, bunny.position, tint = bunny.colour)
    }
}

bunnymark_on_draw_gui :: proc() {
    state, exists := slate.scene_get_user_data(Bunnymark_State)
    if !exists {
        return
    }

    window_width, _ := slate.get_window_size()
    default_font := slate.get_default_font_handle()

    TOP_BAR_HEIGHT :: 36.0
    TEXT_SIZE :: 20.0
    TEXT_Y :: 8.0

    // Top banner
    slate.draw_rectangle(slate.Rectangle{0.0, 0.0, window_width, TOP_BAR_HEIGHT}, slate.DARK_SLATE)

    // FPS counter
    fps_buffer: [32]u8
    fps_text := slate.buffer_format_string(&fps_buffer, "FPS: %d", slate.get_fps())
    slate.draw_text(default_font, fps_text, slate.Vector2{8.0, TEXT_Y}, TEXT_SIZE, slate.WHITE)

    // Total bunny count
    count_buffer: [48]u8
    count_text := slate.buffer_format_string(&count_buffer, "bunnies: %d", len(state.bunnies))
    slate.draw_text(default_font, count_text, slate.Vector2{160.0, TEXT_Y}, TEXT_SIZE, slate.WHITE)

    // Batched draw calls estimate
    batch_buffer: [64]u8
    batched_draw_calls := 1 + (len(state.bunnies) / MAXIMUM_BATCH_ELEMENTS)
    batch_text := slate.buffer_format_string(&batch_buffer, "batched draw calls: %d", batched_draw_calls)
    slate.draw_text(default_font, batch_text, slate.Vector2{352.0, TEXT_Y}, TEXT_SIZE, slate.YELLOW)
}
