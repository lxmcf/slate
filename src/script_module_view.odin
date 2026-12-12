package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants & Metatables
// =============================================================================

@(private)
VIEW_METATABLE :: "slate.View_Handle"

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private = "file")
lua_opt_view_handle :: #force_inline proc(L: ^lua.State, index: i32) -> (View_Handle, i32, bool) {
    return lua_opt_active_handle(L, index, VIEW_METATABLE, View, get_view_handle, get_active_view_handle)
}

// =============================================================================
// Lua Procedures
// =============================================================================

@(private = "file")
lua_view_create :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    identifier := lua_next_string(&cursor)
    position := lua_next_vector2(&cursor, {0.0, 0.0})
    zoom := lua_next_float(&cursor, 1.0)

    handle := view_create(identifier, position, zoom)
    script_push_handle(L, handle, VIEW_METATABLE)

    return 1
}

@(private = "file")
lua_view_get :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, exists := get_view_handle(lua_argument_string(L, 1))
    if !exists {
        return lua_return_nil(L)
    }

    script_push_handle(L, handle, VIEW_METATABLE)

    return 1
}

@(private = "file")
lua_view_get_active :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    script_push_handle(L, get_active_view_handle(), VIEW_METATABLE)

    return 1
}

@(private = "file")
lua_view_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)

    return lua_return_boolean(L, valid && handle.generation > 0)
}

@(private = "file")
lua_view_set_active :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if valid {
        set_active_view(handle)
    }

    return 0
}

@(private = "file")
lua_view_begin :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if valid {
        begin_view(handle)
    }

    return 0
}

@(private = "file")
lua_view_end :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    end_view()

    return 0
}

@(private = "file")
lua_view_set_position :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, start_index)
    position := lua_next_vector2(&cursor)
    instant := lua_next_boolean(&cursor, false)

    view_set_position(handle, position, instant)

    return 0
}

@(private = "file")
lua_view_get_position :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    return lua_return_vector2(L, view_get_position(handle))
}

@(private = "file")
lua_view_set_target :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, start_index)
    target := lua_next_vector2(&cursor)
    instant := lua_next_boolean(&cursor, false)

    view_set_target(handle, target, instant)

    return 0
}

@(private = "file")
lua_view_get_target :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    return lua_return_vector2(L, view_get_target(handle))
}

@(private = "file")
lua_view_set_offset :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if valid {
        cursor := lua_cursor(L, start_index)
        view_set_offset(lua_next_vector2(&cursor), handle)
    }

    return 0
}

@(private = "file")
lua_view_set_zoom :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if valid {
        view_set_zoom(handle, lua_argument_float(L, start_index, 1.0))
    }

    return 0
}

@(private = "file")
lua_view_get_zoom :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_float(L, 1.0)
    }

    return lua_return_float(L, view_get_zoom(handle))
}

@(private = "file")
lua_view_set_rotation :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if valid {
        view_set_rotation(handle, lua_argument_float(L, start_index, 0.0))
    }

    return 0
}

@(private = "file")
lua_view_get_rotation :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_float(L, 0.0)
    }

    return lua_return_float(L, view_get_rotation(handle))
}

@(private = "file")
lua_view_set_smoothing :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if valid {
        view_set_smoothing(handle, lua_argument_float(L, start_index, 0.0))
    }

    return 0
}

@(private = "file")
lua_view_get_smoothing :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_float(L, 0.0)
    }

    return lua_return_float(L, view_get_smoothing(handle))
}

@(private = "file")
lua_view_set_bounds :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if valid {
        cursor := lua_cursor(L, start_index)
        view_set_bounds(lua_next_rectangle(&cursor), handle)
    }

    return 0
}

@(private = "file")
lua_view_get_bounds :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_nil(L)
    }

    bounds, has_bounds := view_get_bounds(handle)
    if !has_bounds {
        return lua_return_nil(L)
    }

    return lua_return_rectangle(L, bounds)
}

@(private = "file")
lua_view_clear_bounds :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if valid {
        view_clear_bounds(handle)
    }

    return 0
}

@(private = "file")
lua_view_add_trauma :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if valid {
        view_add_trauma(handle, lua_argument_float(L, start_index, 0.0))
    }

    return 0
}

@(private = "file")
lua_view_screen_to_world :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    cursor := lua_cursor(L, start_index)
    screen := lua_next_vector2(&cursor)

    return lua_return_vector2(L, view_screen_to_world(screen, handle))
}

@(private = "file")
lua_view_world_to_screen :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    cursor := lua_cursor(L, start_index)
    world := lua_next_vector2(&cursor)

    return lua_return_vector2(L, view_world_to_screen(world, handle))
}

@(private = "file")
lua_view_get_mouse_world :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    return lua_return_vector2(L, view_get_mouse_world_position(handle))
}

@(private = "file")
lua_view_get_viewport_bounds :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_rectangle(L, {})
    }

    return lua_return_rectangle(L, view_get_viewport_bounds(handle))
}

@(private = "file")
lua_view_set_dpi_scaling :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_view_handle(L, 1)
    if valid {
        view_set_dpi_scaling(lua_argument_boolean(L, start_index, true), handle)
    }

    return 0
}

@(private = "file")
lua_view_is_dpi_scaling :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_view_handle(L, 1)
    if !valid {
        return lua_return_boolean(L, false)
    }

    return lua_return_boolean(L, view_is_dpi_scaling(handle))
}

@(private = "file")
lua_view_unregister :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        handle, valid := script_to_handle(L, 1, VIEW_METATABLE, View)
        return lua_return_boolean(L, valid && unregister_view(handle))
    }

    if lua.type(L, 1) == .STRING {
        return lua_return_boolean(L, unregister_view(lua_argument_string(L, 1)))
    }

    return lua_return_boolean(L, false)
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
VIEW_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_view_is_valid},
    {"set_active", lua_view_set_active},
    {"begin_view", lua_view_begin},
    {"set_position", lua_view_set_position},
    {"get_position", lua_view_get_position},
    {"set_target", lua_view_set_target},
    {"get_target", lua_view_get_target},
    {"set_offset", lua_view_set_offset},
    {"set_zoom", lua_view_set_zoom},
    {"get_zoom", lua_view_get_zoom},
    {"set_rotation", lua_view_set_rotation},
    {"get_rotation", lua_view_get_rotation},
    {"set_smoothing", lua_view_set_smoothing},
    {"get_smoothing", lua_view_get_smoothing},
    {"set_bounds", lua_view_set_bounds},
    {"get_bounds", lua_view_get_bounds},
    {"clear_bounds", lua_view_clear_bounds},
    {"add_trauma", lua_view_add_trauma},
    {"screen_to_world", lua_view_screen_to_world},
    {"world_to_screen", lua_view_world_to_screen},
    {"get_mouse_world", lua_view_get_mouse_world},
    {"get_viewport_bounds", lua_view_get_viewport_bounds},
    {"set_dpi_scaling", lua_view_set_dpi_scaling},
    {"is_dpi_scaling", lua_view_is_dpi_scaling},
    {"unregister", lua_view_unregister},
}

@(private = "file")
MODULE_VIEW_FUNCTIONS := [?]Lua_Function {
    {"create", lua_view_create},
    {"get", lua_view_get},
    {"get_active", lua_view_get_active},
    {"set_active", lua_view_set_active},
    {"is_valid", lua_view_is_valid},
    {"begin_view", lua_view_begin},
    {"end_view", lua_view_end},
    {"set_position", lua_view_set_position},
    {"get_position", lua_view_get_position},
    {"set_target", lua_view_set_target},
    {"get_target", lua_view_get_target},
    {"set_offset", lua_view_set_offset},
    {"set_zoom", lua_view_set_zoom},
    {"get_zoom", lua_view_get_zoom},
    {"set_rotation", lua_view_set_rotation},
    {"get_rotation", lua_view_get_rotation},
    {"set_smoothing", lua_view_set_smoothing},
    {"get_smoothing", lua_view_get_smoothing},
    {"set_bounds", lua_view_set_bounds},
    {"get_bounds", lua_view_get_bounds},
    {"clear_bounds", lua_view_clear_bounds},
    {"add_trauma", lua_view_add_trauma},
    {"screen_to_world", lua_view_screen_to_world},
    {"world_to_screen", lua_view_world_to_screen},
    {"get_mouse_world", lua_view_get_mouse_world},
    {"get_viewport_bounds", lua_view_get_viewport_bounds},
    {"set_dpi_scaling", lua_view_set_dpi_scaling},
    {"is_dpi_scaling", lua_view_is_dpi_scaling},
    {"unregister", lua_view_unregister},
}

@(private = "file")
module_view := Lua_Module{"slate.view", MODULE_VIEW_FUNCTIONS[:]}

@(private)
script_register_module_view :: proc() {
    script_register_handle_metatable(VIEW_METATABLE, VIEW_HANDLE_METHODS[:])
    script_register_module(&module_view)
}
