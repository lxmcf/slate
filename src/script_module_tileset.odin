package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants & Metatables
// =============================================================================

@(private)
TILESET_METATABLE :: "slate.Tileset_Handle"

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private = "file")
lua_opt_tileset_handle :: #force_inline proc(L: ^lua.State, index: i32) -> (Tileset_Handle, bool) {
    return lua_opt_handle(L, index, TILESET_METATABLE, Tileset, get_tileset_handle)
}

// =============================================================================
// Lua Procedures
// =============================================================================

@(private = "file")
lua_tileset_get :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, exists := get_tileset_handle(lua_argument_string(L, 1))
    if !exists {
        return lua_return_nil(L)
    }

    script_push_handle(L, handle, TILESET_METATABLE)

    return 1
}

@(private = "file")
lua_tileset_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_tileset_handle(L, 1)

    return lua_return_boolean(L, valid && tileset_is_valid(handle))
}

@(private = "file")
lua_tileset_draw_tile :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_tileset_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    tile_index := lua_next_integer(&cursor)
    position := lua_next_vector2(&cursor)
    scale := lua_next_vector2(&cursor, {1.0, 1.0})
    rotation := lua_next_float(&cursor, 0.0)
    tint := lua_next_colour(&cursor, WHITE)

    draw_tile(handle, tile_index, position, scale, rotation, tint)

    return 0
}

@(private = "file")
lua_tileset_draw_tile_coordinate :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_tileset_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    column := lua_next_integer(&cursor)
    row := lua_next_integer(&cursor)
    position := lua_next_vector2(&cursor)
    scale := lua_next_vector2(&cursor, {1.0, 1.0})
    rotation := lua_next_float(&cursor, 0.0)
    tint := lua_next_colour(&cursor, WHITE)

    draw_tile(handle, column, row, position, scale, rotation, tint)

    return 0
}

@(private = "file")
lua_tileset_get_tile_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_tileset_handle(L, 1); valid {
        return lua_return_vector2(L, tileset_get_tile_size(handle))
    }

    return lua_return_vector2(L, {0.0, 0.0})
}

@(private = "file")
lua_tileset_get_dimensions :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_tileset_handle(L, 1); valid {
        columns, rows := tileset_get_dimensions(handle)

        lua.pushinteger(L, lua.Integer(columns))
        lua.pushinteger(L, lua.Integer(rows))

        return 2
    }

    lua.pushinteger(L, 0)
    lua.pushinteger(L, 0)

    return 2
}

@(private = "file")
lua_tileset_get_tile_count :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_tileset_handle(L, 1); valid {
        return lua_return_integer(L, tileset_get_tile_count(handle))
    }

    return lua_return_integer(L, 0)
}

@(private = "file")
lua_tileset_is_tile_empty :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_tileset_handle(L, 1); valid {
        return lua_return_boolean(L, tileset_is_tile_empty(handle, lua_argument_integer(L, 2)))
    }

    return lua_return_boolean(L, true)
}

@(private = "file")
lua_tileset_coordinate_to_index :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_tileset_handle(L, 1)
    if !valid {
        return lua_return_integer(L, -1)
    }

    return lua_return_integer(L, tileset_coordinate_to_index(handle, lua_argument_integer(L, 2), lua_argument_integer(L, 3)))
}

@(private = "file")
lua_tileset_index_to_coordinate :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_tileset_handle(L, 1)
    if !valid {
        lua.pushinteger(L, -1)
        lua.pushinteger(L, -1)
        return 2
    }

    column, row := tileset_index_to_coordinate(handle, lua_argument_integer(L, 2))
    lua.pushinteger(L, lua.Integer(column))
    lua.pushinteger(L, lua.Integer(row))

    return 2
}

@(private = "file")
lua_tileset_unregister :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        handle, valid := script_to_handle(L, 1, TILESET_METATABLE, Tileset)
        return lua_return_boolean(L, valid && unregister_tileset(handle))
    }

    if lua.type(L, 1) == .STRING {
        return lua_return_boolean(L, unregister_tileset(lua_argument_string(L, 1)))
    }

    return lua_return_boolean(L, false)
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
TILESET_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_tileset_is_valid},
    {"draw_tile", lua_tileset_draw_tile},
    {"draw_tile_coordinate", lua_tileset_draw_tile_coordinate},
    {"get_tile_size", lua_tileset_get_tile_size},
    {"get_dimensions", lua_tileset_get_dimensions},
    {"get_tile_count", lua_tileset_get_tile_count},
    {"is_tile_empty", lua_tileset_is_tile_empty},
    {"coordinate_to_index", lua_tileset_coordinate_to_index},
    {"index_to_coordinate", lua_tileset_index_to_coordinate},
    {"unregister", lua_tileset_unregister},
}

@(private = "file")
MODULE_TILESET_FUNCTIONS := [?]Lua_Function {
    {"get", lua_tileset_get},
    {"is_valid", lua_tileset_is_valid},
    {"draw_tile", lua_tileset_draw_tile},
    {"draw_tile_coordinate", lua_tileset_draw_tile_coordinate},
    {"get_tile_size", lua_tileset_get_tile_size},
    {"get_dimensions", lua_tileset_get_dimensions},
    {"get_tile_count", lua_tileset_get_tile_count},
    {"is_tile_empty", lua_tileset_is_tile_empty},
    {"coordinate_to_index", lua_tileset_coordinate_to_index},
    {"index_to_coordinate", lua_tileset_index_to_coordinate},
    {"unregister", lua_tileset_unregister},
}

@(private = "file")
module_tileset := Lua_Module{"slate.tileset", MODULE_TILESET_FUNCTIONS[:]}

@(private)
script_register_module_tileset :: proc() {
    script_register_handle_metatable(TILESET_METATABLE, TILESET_HANDLE_METHODS[:])
    script_register_module(&module_tileset)
}
