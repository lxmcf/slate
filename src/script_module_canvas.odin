package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants & Metatables
// =============================================================================

@(private)
CANVAS_METATABLE :: "slate.Canvas_Handle"

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private = "file")
lua_opt_canvas_handle :: #force_inline proc(L: ^lua.State, index: i32) -> (Canvas_Handle, i32, bool) {
    return lua_opt_active_handle(L, index, CANVAS_METATABLE, Canvas, get_canvas_handle, get_active_canvas_handle)
}

// =============================================================================
// Lua Procedures
// =============================================================================

@(private = "file")
lua_canvas_create :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    identifier := lua_argument_string(L, 1)
    virtual_width := lua_argument_integer(L, 2)
    virtual_height := lua_argument_integer(L, 3)
    scale_mode := Canvas_Scale_Mode(lua_argument_integer(L, 4, int(Canvas_Scale_Mode.Letterbox)))
    filter := Canvas_Filter(lua_argument_integer(L, 5, int(Canvas_Filter.Point)))

    canvas_handle := canvas_create(identifier, virtual_width, virtual_height, scale_mode, filter)
    script_push_handle(L, canvas_handle, CANVAS_METATABLE)

    return 1
}

@(private = "file")
lua_canvas_get :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, exists := get_canvas_handle(lua_argument_string(L, 1))
    if !exists {
        return lua_return_nil(L)
    }

    script_push_handle(L, handle, CANVAS_METATABLE)

    return 1
}

@(private = "file")
lua_canvas_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_canvas_handle(L, 1)

    return lua_return_boolean(L, valid && canvas_is_valid(handle))
}

@(private = "file")
lua_canvas_begin :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_handle(L, 1, CANVAS_METATABLE, Canvas, get_canvas_handle); valid {
        begin_canvas(handle)
    }

    return 0
}

@(private = "file")
lua_canvas_end :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    end_canvas()

    return 0
}

@(private = "file")
lua_canvas_clear :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    clear_canvas(lua_next_colour(&cursor, BLANK))

    return 0
}

@(private = "file")
lua_canvas_draw :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_canvas_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, start_index)
    tint := lua_next_colour(&cursor, WHITE)

    draw_canvas(handle, tint)

    return 0
}

@(private = "file")
lua_canvas_screen_to_virtual :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_canvas_handle(L, 1)
    if !valid {
        lua.pushnumber(L, 0)
        lua.pushnumber(L, 0)
        lua.pushboolean(L, false)
        return 3
    }

    cursor := lua_cursor(L, start_index)
    screen_position := lua_next_vector2(&cursor)
    virtual_position, in_bounds := canvas_screen_to_virtual(screen_position, handle)

    lua.pushnumber(L, lua.Number(virtual_position.x))
    lua.pushnumber(L, lua.Number(virtual_position.y))
    lua.pushboolean(L, b32(in_bounds))

    return 3
}

@(private = "file")
lua_canvas_virtual_to_screen :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_canvas_handle(L, 1)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    cursor := lua_cursor(L, start_index)
    virtual_position := lua_next_vector2(&cursor)

    return lua_return_vector2(L, canvas_virtual_to_screen(virtual_position, handle))
}

@(private = "file")
lua_canvas_get_mouse_virtual :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_canvas_handle(L, 1)
    if !valid {
        lua.pushnumber(L, 0)
        lua.pushnumber(L, 0)
        lua.pushboolean(L, false)
        return 3
    }

    virtual_position, in_bounds := get_mouse_virtual_position(handle)

    lua.pushnumber(L, lua.Number(virtual_position.x))
    lua.pushnumber(L, lua.Number(virtual_position.y))
    lua.pushboolean(L, b32(in_bounds))

    return 3
}

@(private = "file")
lua_canvas_get_dimensions :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_canvas_handle(L, 1)
    if !valid {
        lua.pushinteger(L, 0)
        lua.pushinteger(L, 0)
        return 2
    }

    virtual_width, virtual_height := canvas_get_dimensions(handle)

    lua.pushinteger(L, lua.Integer(virtual_width))
    lua.pushinteger(L, lua.Integer(virtual_height))

    return 2
}

@(private = "file")
lua_canvas_unregister :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        handle, valid := script_to_handle(L, 1, CANVAS_METATABLE, Canvas)
        return lua_return_boolean(L, valid && unregister_canvas(handle))
    }

    if lua.type(L, 1) == .STRING {
        return lua_return_boolean(L, unregister_canvas(lua_argument_string(L, 1)))
    }

    return lua_return_boolean(L, false)
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
CANVAS_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_canvas_is_valid},
    {"begin_canvas", lua_canvas_begin},
    {"draw", lua_canvas_draw},
    {"screen_to_virtual", lua_canvas_screen_to_virtual},
    {"virtual_to_screen", lua_canvas_virtual_to_screen},
    {"get_mouse_virtual", lua_canvas_get_mouse_virtual},
    {"get_dimensions", lua_canvas_get_dimensions},
    {"unregister", lua_canvas_unregister},
}

@(private = "file")
MODULE_CANVAS_FUNCTIONS := [?]Lua_Function {
    {"create", lua_canvas_create},
    {"get", lua_canvas_get},
    {"is_valid", lua_canvas_is_valid},
    {"begin_canvas", lua_canvas_begin},
    {"end_canvas", lua_canvas_end},
    {"clear", lua_canvas_clear},
    {"draw", lua_canvas_draw},
    {"screen_to_virtual", lua_canvas_screen_to_virtual},
    {"virtual_to_screen", lua_canvas_virtual_to_screen},
    {"get_mouse_virtual", lua_canvas_get_mouse_virtual},
    {"get_dimensions", lua_canvas_get_dimensions},
    {"unregister", lua_canvas_unregister},
}

@(private = "file")
module_canvas := Lua_Module{"slate.canvas", MODULE_CANVAS_FUNCTIONS[:]}

@(private)
script_register_module_canvas :: proc() {
    script_register_handle_metatable(CANVAS_METATABLE, CANVAS_HANDLE_METHODS[:])
    script_register_module(&module_canvas)
}
