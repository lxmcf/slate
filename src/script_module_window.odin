package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Lua Procedures
// =============================================================================

@(private = "file")
lua_window_get_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    width, height := get_window_size()

    return lua_return_vector2(L, {width, height})
}

@(private = "file")
lua_window_set_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_size(lua_argument_integer(L, 1), lua_argument_integer(L, 2))

    return 0
}

@(private = "file")
lua_window_get_position :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_vector2(L, get_window_position())
}

@(private = "file")
lua_window_set_position :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_position(Vector2{lua_argument_float(L, 1), lua_argument_float(L, 2)})

    return 0
}

@(private = "file")
lua_window_centre :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    centre_window()

    return 0
}

@(private = "file")
lua_window_maximise :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    maximise_window()

    return 0
}

@(private = "file")
lua_window_minimise :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    minimise_window()

    return 0
}

@(private = "file")
lua_window_toggle_fullscreen :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, toggle_window_fullscreen())
}

@(private = "file")
lua_window_is_fullscreen :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_window_fullscreen())
}

@(private = "file")
lua_window_set_title :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_title(lua_argument_string(L, 1))

    return 0
}

@(private = "file")
lua_window_get_scale_dpi :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_vector2(L, get_window_scale_dpi())
}

@(private = "file")
lua_window_set_target_fps :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_target_fps(lua_argument_integer(L, 1, 60))

    return 0
}

@(private = "file")
lua_window_get_fps :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_integer(L, get_fps())
}

@(private = "file")
lua_window_get_delta_time :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_float(L, get_delta_time())
}

@(private = "file")
lua_window_get_time :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_float(L, f32(get_time()))
}

@(private = "file")
lua_window_close :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_should_close(true)

    return 0
}

@(private = "file")
lua_window_get_render_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    width, height := get_window_render_size()

    return lua_return_vector2(L, {width, height})
}

@(private = "file")
lua_window_set_resizable :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_resizable(lua_argument_boolean(L, 1, true))

    return 0
}

@(private = "file")
lua_window_is_resizable :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_window_resizable())
}

@(private = "file")
lua_window_set_borderless :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_borderless(lua_argument_boolean(L, 1, true))

    return 0
}

@(private = "file")
lua_window_is_borderless :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_window_borderless())
}

@(private = "file")
lua_window_set_frameless :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_frameless(lua_argument_boolean(L, 1, true))

    return 0
}

@(private = "file")
lua_window_is_frameless :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_window_frameless())
}

@(private = "file")
lua_window_set_always_on_top :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_always_on_top(lua_argument_boolean(L, 1, true))

    return 0
}

@(private = "file")
lua_window_is_always_on_top :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_window_always_on_top())
}

@(private = "file")
lua_window_set_vsync :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_vsync(lua_argument_boolean(L, 1, true))

    return 0
}

@(private = "file")
lua_window_is_vsync :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_window_vsync())
}

@(private = "file")
lua_window_set_minimum_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_minimum_size(lua_argument_integer(L, 1), lua_argument_integer(L, 2))

    return 0
}

@(private = "file")
lua_window_set_maximum_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_window_maximum_size(lua_argument_integer(L, 1), lua_argument_integer(L, 2))

    return 0
}

@(private = "file")
lua_window_get_logical_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    width, height := get_window_logical_size()

    return lua_return_vector2(L, {width, height})
}

@(private = "file")
lua_window_get_content_scale :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_vector2(L, get_window_content_scale())
}

@(private = "file")
lua_window_get_framebuffer_scale :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_vector2(L, get_window_framebuffer_scale())
}

// =============================================================================
// Function Table & Registration
// =============================================================================

@(private = "file")
MODULE_WINDOW_FUNCTIONS := [?]Lua_Function {
    {"get_size", lua_window_get_size},
    {"set_size", lua_window_set_size},
    {"get_position", lua_window_get_position},
    {"set_position", lua_window_set_position},
    {"centre", lua_window_centre},
    {"maximise", lua_window_maximise},
    {"minimise", lua_window_minimise},
    {"toggle_fullscreen", lua_window_toggle_fullscreen},
    {"is_fullscreen", lua_window_is_fullscreen},
    {"set_title", lua_window_set_title},
    {"get_dpi_scale", lua_window_get_scale_dpi},
    {"set_target_fps", lua_window_set_target_fps},
    {"get_fps", lua_window_get_fps},
    {"get_delta_time", lua_window_get_delta_time},
    {"get_time", lua_window_get_time},
    {"close", lua_window_close},
    {"get_render_size", lua_window_get_render_size},
    {"set_resizable", lua_window_set_resizable},
    {"is_resizable", lua_window_is_resizable},
    {"set_borderless", lua_window_set_borderless},
    {"is_borderless", lua_window_is_borderless},
    {"set_frameless", lua_window_set_frameless},
    {"is_frameless", lua_window_is_frameless},
    {"set_always_on_top", lua_window_set_always_on_top},
    {"is_always_on_top", lua_window_is_always_on_top},
    {"set_vsync", lua_window_set_vsync},
    {"is_vsync", lua_window_is_vsync},
    {"set_minimum_size", lua_window_set_minimum_size},
    {"set_maximum_size", lua_window_set_maximum_size},
    {"get_logical_size", lua_window_get_logical_size},
    {"get_content_scale", lua_window_get_content_scale},
    {"get_framebuffer_scale", lua_window_get_framebuffer_scale},
}

@(private = "file")
module_window := Lua_Module{"slate.window", MODULE_WINDOW_FUNCTIONS[:]}

@(private)
script_register_module_window :: proc() {
    script_register_module(&module_window)
}
