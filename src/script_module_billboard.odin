package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Lua Procedures
// =============================================================================

@(private = "file")
lua_billboard_draw :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 2)
    position := lua_next_vector3(&cursor)
    size := lua_next_vector2(&cursor, {0.0, 0.0})

    if texture_handle, is_texture := script_to_handle(L, 1, TEXTURE_METATABLE, Texture); is_texture {
        cursor.index += 1 // Skip frame_index slot for consistent argument order
        origin := lua_next_vector2(&cursor, {0.5, 0.5})
        rotation := lua_next_float(&cursor, 0.0)
        tint := lua_next_colour(&cursor, WHITE)
        mode := Billboard_Mode(lua_next_integer(&cursor, int(Billboard_Mode.Spherical)))
        draw_billboard(texture_handle, position, size, nil, origin, rotation, tint, mode)
        return 0
    }

    if sprite_handle, is_sprite := lua_opt_sprite_handle(L, 1); is_sprite {
        frame_index := lua_next_integer(&cursor, 0)
        origin := lua_next_vector2(&cursor, {0.5, 0.5})
        rotation := lua_next_float(&cursor, 0.0)
        tint := lua_next_colour(&cursor, WHITE)
        mode := Billboard_Mode(lua_next_integer(&cursor, int(Billboard_Mode.Spherical)))
        draw_billboard(sprite_handle, position, size, frame_index, origin, rotation, tint, mode)
        return 0
    }

    if lua.type(L, 1) == .STRING {
        if texture_handle, found := get_texture_handle(lua_argument_string(L, 1)); found {
            cursor.index += 1
            origin := lua_next_vector2(&cursor, {0.5, 0.5})
            rotation := lua_next_float(&cursor, 0.0)
            tint := lua_next_colour(&cursor, WHITE)
            mode := Billboard_Mode(lua_next_integer(&cursor, int(Billboard_Mode.Spherical)))
            draw_billboard(texture_handle, position, size, nil, origin, rotation, tint, mode)
        }
    }

    return 0
}

@(private = "file")
lua_billboard_draw_clip :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    clip_name := lua_next_string(&cursor)
    position := lua_next_vector3(&cursor)
    time := lua_next_float(&cursor, -1.0)
    size := lua_next_vector2(&cursor, {0.0, 0.0})
    origin := lua_next_vector2(&cursor, {0.5, 0.5})
    rotation := lua_next_float(&cursor, 0.0)
    tint := lua_next_colour(&cursor, WHITE)
    mode := Billboard_Mode(lua_next_integer(&cursor, int(Billboard_Mode.Spherical)))

    draw_billboard_clip(handle, clip_name, position, time, size, origin, rotation, tint, mode)

    return 0
}

// =============================================================================
// Function Table & Registration
// =============================================================================

@(private = "file")
MODULE_BILLBOARD_FUNCTIONS := [?]Lua_Function{{"draw", lua_billboard_draw}, {"draw_clip", lua_billboard_draw_clip}}

@(private = "file")
module_billboard := Lua_Module{"slate.billboard", MODULE_BILLBOARD_FUNCTIONS[:]}

@(private)
script_register_module_billboard :: proc() {
    script_register_module(&module_billboard)
}
