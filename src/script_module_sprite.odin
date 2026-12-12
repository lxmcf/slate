package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants & Metatables
// =============================================================================

@(private)
SPRITE_METATABLE :: "slate.Sprite_Handle"

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private)
lua_opt_sprite_handle :: #force_inline proc(L: ^lua.State, index: i32) -> (Sprite_Handle, bool) {
    return lua_opt_handle(L, index, SPRITE_METATABLE, Sprite, get_sprite_handle)
}

@(private = "file")
extract_sprite_rect_arguments :: #force_inline proc(L: ^lua.State) -> (destination: Rectangle, frame_index: int, origin: Vector2, rotation: f32, tint: Colour) {
    cursor := lua_cursor(L, 2)
    destination = lua_next_rectangle(&cursor)
    frame_index = lua_next_integer(&cursor, 0)
    origin = lua_next_vector2(&cursor, {0.0, 0.0})
    rotation = lua_next_float(&cursor, 0.0)
    tint = lua_next_colour(&cursor, WHITE)

    return
}

@(private = "file")
extract_sprite_clip_rect_arguments :: #force_inline proc(L: ^lua.State) -> (clip_name: string, destination: Rectangle, time: f32, origin: Vector2, rotation: f32, tint: Colour) {
    cursor := lua_cursor(L, 2)
    clip_name = lua_next_string(&cursor)
    destination = lua_next_rectangle(&cursor)
    time = lua_next_float(&cursor, -1.0)
    origin = lua_next_vector2(&cursor, {0.0, 0.0})
    rotation = lua_next_float(&cursor, 0.0)
    tint = lua_next_colour(&cursor, WHITE)

    return
}

// =============================================================================
// Lua Procedures (Retrieval & Inspection)
// =============================================================================

@(private = "file")
lua_sprite_get :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    resource_identifier := lua_argument_string(L, 1)
    handle, exists := get_sprite_handle(resource_identifier)
    if !exists {
        handle = get_default_sprite_handle()
    }

    script_push_handle(L, handle, SPRITE_METATABLE)

    return 1
}

@(private = "file")
lua_sprite_get_default :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    script_push_handle(L, get_default_sprite_handle(), SPRITE_METATABLE)

    return 1
}

@(private = "file")
lua_sprite_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)

    return lua_return_boolean(L, is_valid && sprite_is_valid(handle))
}

@(private = "file")
lua_sprite_get_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    frame_index := lua_argument_integer(L, 2, 0)
    width, height := sprite_get_size(handle, frame_index)

    return lua_return_vector2(L, {width, height})
}

@(private = "file")
lua_sprite_get_origin :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    frame_index := lua_argument_integer(L, 2, 0)

    return lua_return_vector2(L, sprite_get_origin(handle, frame_index))
}

@(private = "file")
lua_sprite_get_frame_count :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)

    return lua_return_integer(L, is_valid ? sprite_get_frame_count(handle) : 0)
}

@(private = "file")
lua_sprite_get_speed :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)

    return lua_return_float(L, is_valid ? sprite_get_speed(handle) : 0.0)
}

// =============================================================================
// Lua Procedures (Animation Clips)
// =============================================================================

@(private = "file")
lua_sprite_has_clip :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    clip_name := lua_argument_string(L, 2)

    return lua_return_boolean(L, is_valid && sprite_has_clip(handle, clip_name))
}

@(private = "file")
lua_sprite_get_clip :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return lua_return_nil(L)
    }

    clip_name := lua_argument_string(L, 2)
    clip, found := sprite_get_clip(handle, clip_name)
    if !found {
        return lua_return_nil(L)
    }

    lua.newtable(L)
    lua.pushinteger(L, lua.Integer(clip.start_frame))
    lua.setfield(L, -2, "start_frame")

    lua.pushinteger(L, lua.Integer(clip.end_frame))
    lua.setfield(L, -2, "end_frame")

    lua.pushnumber(L, lua.Number(clip.fps))
    lua.setfield(L, -2, "fps")

    lua.pushboolean(L, b32(clip.loop))
    lua.setfield(L, -2, "loop")

    return 1
}

@(private = "file")
lua_sprite_get_clip_duration :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return lua_return_float(L, 0.0)
    }

    clip_name := lua_argument_string(L, 2)

    return lua_return_float(L, sprite_get_clip_duration(handle, clip_name))
}

@(private = "file")
lua_sprite_evaluate_clip :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        lua.pushinteger(L, 0)
        lua.pushboolean(L, true)

        return 2
    }

    clip_name := lua_argument_string(L, 2)
    time := lua_argument_float(L, 3, -1.0)
    frame_index, finished := sprite_evaluate_clip(handle, clip_name, time)

    lua.pushinteger(L, lua.Integer(frame_index))
    lua.pushboolean(L, b32(finished))

    return 2
}

// =============================================================================
// Lua Procedures (Drawing — Static Frames)
// =============================================================================

@(private = "file")
lua_sprite_draw :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    position := lua_next_vector2(&cursor)
    frame_index := lua_next_integer(&cursor, 0)
    scale := lua_next_vector2(&cursor, {1.0, 1.0})
    rotation := lua_next_float(&cursor, 0.0)
    tint := lua_next_colour(&cursor, WHITE)

    draw_sprite(handle, position, frame_index, scale, rotation, tint)

    return 0
}

@(private = "file")
lua_sprite_draw_rect :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return 0
    }

    destination, frame_index, origin, rotation, tint := extract_sprite_rect_arguments(L)
    draw_sprite_rect(handle, destination, frame_index, origin, rotation, tint)

    return 0
}

@(private = "file")
lua_sprite_draw_nslice :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return 0
    }

    destination, frame_index, origin, rotation, tint := extract_sprite_rect_arguments(L)
    draw_nslice(handle, destination, frame_index, origin, rotation, tint)

    return 0
}

// =============================================================================
// Lua Procedures (Drawing — Animated Clips)
// =============================================================================

@(private = "file")
lua_sprite_draw_clip :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    clip_name := lua_next_string(&cursor)
    position := lua_next_vector2(&cursor)
    time := lua_next_float(&cursor, -1.0)
    scale := lua_next_vector2(&cursor, {1.0, 1.0})
    rotation := lua_next_float(&cursor, 0.0)
    tint := lua_next_colour(&cursor, WHITE)

    draw_sprite_clip(handle, clip_name, position, time, scale, rotation, tint)

    return 0
}

@(private = "file")
lua_sprite_draw_clip_rect :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return 0
    }

    clip_name, destination, time, origin, rotation, tint := extract_sprite_clip_rect_arguments(L)
    draw_sprite_clip_rect(handle, clip_name, destination, time, origin, rotation, tint)

    return 0
}

@(private = "file")
lua_sprite_draw_clip_nslice :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return 0
    }

    clip_name, destination, time, origin, rotation, tint := extract_sprite_clip_rect_arguments(L)
    draw_nslice_clip(handle, clip_name, destination, time, origin, rotation, tint)

    return 0
}

@(private = "file")
lua_sprite_has_nslice :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)

    return lua_return_boolean(L, is_valid && sprite_has_nslice(handle))
}

@(private = "file")
lua_sprite_get_nslice :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return lua_return_nil(L)
    }

    nslice, has_nslice := sprite_get_nslice(handle)
    if !has_nslice {
        return lua_return_nil(L)
    }

    lua.newtable(L)
    lua.pushinteger(L, lua.Integer(nslice.left))
    lua.setfield(L, -2, "left")
    lua.pushinteger(L, lua.Integer(nslice.top))
    lua.setfield(L, -2, "top")
    lua.pushinteger(L, lua.Integer(nslice.right))
    lua.setfield(L, -2, "right")
    lua.pushinteger(L, lua.Integer(nslice.bottom))
    lua.setfield(L, -2, "bottom")
    lua.pushinteger(L, lua.Integer(nslice.layout))
    lua.setfield(L, -2, "layout")

    return 1
}

@(private = "file")
lua_sprite_clip_is_finished :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, is_valid := lua_opt_sprite_handle(L, 1)
    if !is_valid {
        return lua_return_boolean(L, true)
    }

    clip_name := lua_argument_string(L, 2)
    time := lua_argument_float(L, 3, 0.0)

    return lua_return_boolean(L, sprite_clip_is_finished(handle, clip_name, time))
}

@(private = "file")
lua_sprite_unregister :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        handle, valid := script_to_handle(L, 1, SPRITE_METATABLE, Sprite)
        return lua_return_boolean(L, valid && unregister_sprite(handle))
    }

    if lua.type(L, 1) == .STRING {
        return lua_return_boolean(L, unregister_sprite(lua_argument_string(L, 1)))
    }

    return lua_return_boolean(L, false)
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
SPRITE_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_sprite_is_valid},
    {"draw", lua_sprite_draw},
    {"draw_rect", lua_sprite_draw_rect},
    {"draw_nslice", lua_sprite_draw_nslice},
    {"draw_clip", lua_sprite_draw_clip},
    {"draw_clip_rect", lua_sprite_draw_clip_rect},
    {"draw_clip_nslice", lua_sprite_draw_clip_nslice},
    {"get_size", lua_sprite_get_size},
    {"get_origin", lua_sprite_get_origin},
    {"get_frame_count", lua_sprite_get_frame_count},
    {"get_speed", lua_sprite_get_speed},
    {"has_clip", lua_sprite_has_clip},
    {"get_clip", lua_sprite_get_clip},
    {"get_clip_duration", lua_sprite_get_clip_duration},
    {"evaluate_clip", lua_sprite_evaluate_clip},
    {"has_nslice", lua_sprite_has_nslice},
    {"get_nslice", lua_sprite_get_nslice},
    {"clip_is_finished", lua_sprite_clip_is_finished},
    {"unregister", lua_sprite_unregister},
}

@(private = "file")
MODULE_SPRITE_FUNCTIONS := [?]Lua_Function {
    {"get", lua_sprite_get},
    {"get_default", lua_sprite_get_default},
    {"is_valid", lua_sprite_is_valid},
    {"draw", lua_sprite_draw},
    {"draw_rect", lua_sprite_draw_rect},
    {"draw_nslice", lua_sprite_draw_nslice},
    {"draw_clip", lua_sprite_draw_clip},
    {"draw_clip_rect", lua_sprite_draw_clip_rect},
    {"draw_clip_nslice", lua_sprite_draw_clip_nslice},
    {"get_size", lua_sprite_get_size},
    {"get_origin", lua_sprite_get_origin},
    {"get_frame_count", lua_sprite_get_frame_count},
    {"get_speed", lua_sprite_get_speed},
    {"has_clip", lua_sprite_has_clip},
    {"get_clip", lua_sprite_get_clip},
    {"get_clip_duration", lua_sprite_get_clip_duration},
    {"evaluate_clip", lua_sprite_evaluate_clip},
    {"has_nslice", lua_sprite_has_nslice},
    {"get_nslice", lua_sprite_get_nslice},
    {"clip_is_finished", lua_sprite_clip_is_finished},
    {"unregister", lua_sprite_unregister},
}

@(private = "file")
module_sprite := Lua_Module{"slate.sprite", MODULE_SPRITE_FUNCTIONS[:]}

@(private)
script_register_module_sprite :: proc() {
    script_register_handle_metatable(SPRITE_METATABLE, SPRITE_HANDLE_METHODS[:])
    script_register_module(&module_sprite)
}
