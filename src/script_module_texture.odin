package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants & Metatables
// =============================================================================

@(private)
TEXTURE_METATABLE :: "slate.Texture_Handle"

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private)
lua_opt_texture_handle :: #force_inline proc(L: ^lua.State, index: i32) -> (Texture_Handle, bool) {
    return lua_opt_handle(L, index, TEXTURE_METATABLE, Texture, get_texture_handle)
}

@(private = "file")
lua_argument_texture_filter :: proc(L: ^lua.State, index: i32, default_filter := Texture_Filter.Point) -> Texture_Filter {
    if lua.type(L, index) == .NUMBER {
        return Texture_Filter(clamp(lua_argument_integer(L, index), 0, 1))
    }

    if lua.type(L, index) == .STRING {
        buffer: [16]u8
        value := lua_argument_string(L, index)
        if len(value) > 0 && len(value) <= len(buffer) {
            switch buffer_write_string_lower(&buffer, value) {
            case "bilinear", "linear":
                return .Bilinear
            case "point", "nearest":
                return .Point
            }
        }
    }

    return default_filter
}

@(private = "file")
lua_argument_texture_wrap :: proc(L: ^lua.State, index: i32, default_wrap := Texture_Wrap.Clamp) -> Texture_Wrap {
    if lua.type(L, index) == .NUMBER {
        return Texture_Wrap(lua_argument_integer(L, index))
    }

    if lua.type(L, index) == .STRING {
        buffer: [24]u8
        value := lua_argument_string(L, index)
        if len(value) > 0 && len(value) <= len(buffer) {
            switch buffer_write_string_lower(&buffer, value) {
            case "repeat", "wrap":
                return .Repeat
            case "clamp":
                return .Clamp
            case "mirror_repeat":
                return .Mirror_Repeat
            case "mirror_clamp":
                return .Mirror_Clamp
            }
        }
    }

    return default_wrap
}

// =============================================================================
// Lua Procedures (Retrieval, Creation & Inspection)
// =============================================================================

@(private = "file")
lua_texture_get :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, exists := get_texture_handle(lua_argument_string(L, 1))
    if !exists {
        return lua_return_nil(L)
    }

    script_push_handle(L, handle, TEXTURE_METATABLE)
    return 1
}

@(private = "file")
lua_texture_create_blank :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    resource_id := lua_next_string(&cursor)
    width := lua_next_integer(&cursor)
    height := lua_next_integer(&cursor)
    colour := lua_next_colour(&cursor, WHITE)
    filter := lua_argument_texture_filter(L, cursor.index, .Point)
    wrap := lua_argument_texture_wrap(L, cursor.index + 1, .Clamp)

    handle := texture_create_blank(resource_id, width, height, colour, filter, wrap)
    script_push_handle(L, handle, TEXTURE_METATABLE)
    return 1
}

@(private = "file")
lua_texture_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)

    return lua_return_boolean(L, valid && texture_is_valid(handle))
}

@(private = "file")
lua_texture_is_packed :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)

    return lua_return_boolean(L, valid && texture_is_packed(handle))
}

@(private = "file")
lua_texture_get_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    width, height := texture_get_size(handle)
    return lua_return_vector2(L, {width, height})
}

@(private = "file")
lua_texture_set_filter :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_texture_handle(L, 1); valid {
        texture_set_filter(handle, lua_argument_texture_filter(L, 2))
    }

    return 0
}

@(private = "file")
lua_texture_set_wrap :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_texture_handle(L, 1); valid {
        texture_set_wrap(handle, lua_argument_texture_wrap(L, 2))
    }

    return 0
}

@(private = "file")
lua_texture_generate_mipmaps :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_texture_handle(L, 1); valid {
        texture_generate_mipmaps(handle)
    }

    return 0
}

// =============================================================================
// Lua Procedures (Drawing)
// =============================================================================

@(private = "file")
lua_texture_draw :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    position := lua_next_vector2(&cursor)
    scale := lua_next_vector2(&cursor, {1.0, 1.0})
    rotation := lua_next_float(&cursor, 0.0)
    origin := lua_next_vector2(&cursor, {0.0, 0.0})
    tint := lua_next_colour(&cursor, WHITE)

    draw_texture(handle, position, scale, rotation, origin, tint)
    return 0
}

@(private = "file")
lua_texture_draw_rect :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    destination := lua_next_rectangle(&cursor)

    source: Maybe(Rectangle) = nil
    if lua.type(L, cursor.index) == .NUMBER && lua.type(L, cursor.index + 1) == .NUMBER && lua.type(L, cursor.index + 2) == .NUMBER && lua.type(L, cursor.index + 3) == .NUMBER {
        source = lua_next_rectangle(&cursor)
    } else if lua.isnil(L, cursor.index) {
        lua_next_skip(&cursor, 1)
    }

    origin := lua_next_vector2(&cursor, {0.0, 0.0})
    rotation := lua_next_float(&cursor, 0.0)
    tint := lua_next_colour(&cursor, WHITE)

    draw_texture_rect(handle, destination, source, origin, rotation, tint)
    return 0
}

@(private = "file")
lua_texture_draw_tiled :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    destination := lua_next_rectangle(&cursor)
    offset := lua_next_vector2(&cursor, {0.0, 0.0})
    scale := lua_next_vector2(&cursor, {1.0, 1.0})
    rotation := lua_next_float(&cursor, 0.0)
    origin := lua_next_vector2(&cursor, {0.0, 0.0})
    tint := lua_next_colour(&cursor, WHITE)

    draw_texture_tiled(handle, destination, nil, offset, scale, rotation, origin, tint)
    return 0
}

@(private = "file")
lua_texture_draw_nslice :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    destination := lua_next_rectangle(&cursor)
    nslice := NSlice_Info {
        left   = lua_next_integer(&cursor),
        top    = lua_next_integer(&cursor),
        right  = lua_next_integer(&cursor),
        bottom = lua_next_integer(&cursor),
        layout = NSlice_Layout(lua_next_integer(&cursor, int(NSlice_Layout.Nine_Slice))),
    }
    origin := lua_next_vector2(&cursor, {0.0, 0.0})
    rotation := lua_next_float(&cursor, 0.0)
    tint := lua_next_colour(&cursor, WHITE)

    draw_texture_nslice(handle, destination, nslice, nil, origin, rotation, tint)
    return 0
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
TEXTURE_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_texture_is_valid},
    {"is_packed", lua_texture_is_packed},
    {"get_size", lua_texture_get_size},
    {"set_filter", lua_texture_set_filter},
    {"set_wrap", lua_texture_set_wrap},
    {"generate_mipmaps", lua_texture_generate_mipmaps},
    {"draw", lua_texture_draw},
    {"draw_rect", lua_texture_draw_rect},
    {"draw_tiled", lua_texture_draw_tiled},
    {"draw_nslice", lua_texture_draw_nslice},
}

@(private = "file")
MODULE_TEXTURE_FUNCTIONS := [?]Lua_Function {
    {"get", lua_texture_get},
    {"create_blank", lua_texture_create_blank},
    {"is_valid", lua_texture_is_valid},
    {"is_packed", lua_texture_is_packed},
    {"get_size", lua_texture_get_size},
    {"set_filter", lua_texture_set_filter},
    {"set_wrap", lua_texture_set_wrap},
    {"generate_mipmaps", lua_texture_generate_mipmaps},
    {"draw", lua_texture_draw},
    {"draw_rect", lua_texture_draw_rect},
    {"draw_tiled", lua_texture_draw_tiled},
    {"draw_nslice", lua_texture_draw_nslice},
}

@(private = "file")
module_texture := Lua_Module{"slate.texture", MODULE_TEXTURE_FUNCTIONS[:]}

@(private)
script_register_module_texture :: proc() {
    script_register_handle_metatable(TEXTURE_METATABLE, TEXTURE_HANDLE_METHODS[:])
    script_register_module(&module_texture)
}
