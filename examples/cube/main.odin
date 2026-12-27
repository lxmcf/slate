package main

import slate "../../src"

BLOCK_HALF_SIZE :: f32(0.75)

APPLICATION_NAME :: "slate"

@(private = "file")
state: struct {
    camera:     slate.Camera_Handle,
    grass_top:  slate.Texture_Handle,
    grass_side: slate.Texture_Handle,
    dirt:       slate.Texture_Handle,
}

main :: proc() {
    callbacks := slate.Callbacks {
        init = sample_init,
    }

    window_config := slate.DEFAULT_WINDOW_CONFIG
    window_config.title = "Slate Demo | Cube"
    window_config.flags = {.High_DPI, .MSAA_4x}

    slate.run(APPLICATION_NAME, callbacks, window_config)
}

sample_init :: proc() {
    state.grass_top = slate.get_texture_handle("cube:top")
    state.grass_side = slate.get_texture_handle("cube:side")
    state.dirt = slate.get_texture_handle("cube:bottom")

    state.camera = slate.camera_create("cube:orbit_camera", position = {2.4, 1.8, 2.4}, target = {0.0, 0.0, 0.0}, field_of_view_y = 90.0, mode = .Orbital)
    slate.camera_set_smoothing(12.0, state.camera)
    slate.set_active_camera(state.camera)

    slate.register_scene("cube:main", slate.Scene{is_opaque = true, on_draw = sample_draw, on_draw_gui = sample_draw_gui})
    slate.scene_push("cube:main")
}

sample_draw :: proc(delta_time: f32, alpha: f32) {
    slate.clear_window(slate.Colour{28, 34, 46, 255})

    slate.begin_camera(state.camera)
    defer slate.end_camera()

    draw_grass_block()
}

sample_draw_gui :: proc() {
    font := slate.get_default_font_handle()

    slate.draw_text(font, "Hold RMB to Orbit | Scroll to Zoom", {8, 8}, 20)
}

draw_grass_block :: proc() {
    x0, x1 := -BLOCK_HALF_SIZE, BLOCK_HALF_SIZE
    y0, y1 := -BLOCK_HALF_SIZE, BLOCK_HALF_SIZE
    z0, z1 := -BLOCK_HALF_SIZE, BLOCK_HALF_SIZE

    top_bottom_uvs := [4]slate.Vector2{{0.0, 0.0}, {0.0, 1.0}, {1.0, 1.0}, {1.0, 0.0}}
    side_uvs := [4]slate.Vector2{{0.0, 1.0}, {1.0, 1.0}, {1.0, 0.0}, {0.0, 0.0}}

    // Top (+Y): full grass
    slate.draw_texture_quad_3d(state.grass_top, {{x0, y1, z0}, {x0, y1, z1}, {x1, y1, z1}, {x1, y1, z0}}, top_bottom_uvs, slate.WHITE, {0.0, 1.0, 0.0})

    // Bottom (-Y): dirt
    slate.draw_texture_quad_3d(state.dirt, {{x0, y0, z1}, {x0, y0, z0}, {x1, y0, z0}, {x1, y0, z1}}, top_bottom_uvs, slate.Colour{140, 140, 140, 255}, {0.0, -1.0, 0.0})

    // 4 Sides (+Z, -Z, +X, -X): batched grass side
    slate.texture_batch_begin(state.grass_side)
    slate.texture_batch_quad_3d({{x0, y0, z1}, {x1, y0, z1}, {x1, y1, z1}, {x0, y1, z1}}, side_uvs, slate.Colour{235, 235, 235, 255}, {0.0, 0.0, 1.0})
    slate.texture_batch_quad_3d({{x1, y0, z0}, {x0, y0, z0}, {x0, y1, z0}, {x1, y1, z0}}, side_uvs, slate.Colour{210, 210, 210, 255}, {0.0, 0.0, -1.0})
    slate.texture_batch_quad_3d({{x1, y0, z1}, {x1, y0, z0}, {x1, y1, z0}, {x1, y1, z1}}, side_uvs, slate.Colour{190, 190, 190, 255}, {1.0, 0.0, 0.0})
    slate.texture_batch_quad_3d({{x0, y0, z0}, {x0, y0, z1}, {x0, y1, z1}, {x0, y1, z0}}, side_uvs, slate.Colour{190, 190, 190, 255}, {-1.0, 0.0, 0.0})
    slate.texture_batch_end()
}
