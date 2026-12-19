package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants & Metatables
// =============================================================================

@(private)
SHADER_METATABLE :: "slate.Shader_Handle"

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private)
lua_opt_shader_handle :: #force_inline proc(L: ^lua.State, index: i32) -> (Shader_Handle, bool) {
    return lua_opt_handle(L, index, SHADER_METATABLE, Shader_Asset, get_shader_handle)
}

// =============================================================================
// Lua Procedures (Shader & Uniforms)
// =============================================================================

@(private = "file")
lua_shader_get :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, exists := get_shader_handle(lua_argument_string(L, 1))
    if !exists {
        return lua_return_nil(L)
    }

    script_push_handle(L, handle, SHADER_METATABLE)
    return 1
}

@(private = "file")
lua_shader_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_shader_handle(L, 1)

    return lua_return_boolean(L, valid && shader_is_valid(handle))
}

@(private = "file")
lua_shader_begin :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_shader_handle(L, 1); valid {
        begin_shader(handle)
    }

    return 0
}

@(private = "file")
lua_shader_end :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    end_shader()

    return 0
}

@(private = "file")
lua_shader_set_float :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_shader_handle(L, 1)
    if valid {
        shader_set_float(handle, lua_argument_string(L, 2), lua_argument_float(L, 3))
    }

    return 0
}

@(private = "file")
lua_shader_set_vector2 :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_shader_handle(L, 1)
    if valid {
        uniform_name := lua_argument_string(L, 2)
        cursor := lua_cursor(L, 3)
        shader_set_vector2(handle, uniform_name, lua_next_vector2(&cursor))
    }

    return 0
}

@(private = "file")
lua_shader_set_vector3 :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_shader_handle(L, 1)
    if valid {
        uniform_name := lua_argument_string(L, 2)
        cursor := lua_cursor(L, 3)
        shader_set_vector3(handle, uniform_name, lua_next_vector3(&cursor))
    }

    return 0
}

@(private = "file")
lua_shader_set_vector4 :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_shader_handle(L, 1)
    if valid {
        uniform_name := lua_argument_string(L, 2)
        cursor := lua_cursor(L, 3)
        shader_set_vector4(handle, uniform_name, lua_next_vector4(&cursor))
    }

    return 0
}

@(private = "file")
lua_shader_set_colour :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_shader_handle(L, 1)
    if valid {
        uniform_name := lua_argument_string(L, 2)
        cursor := lua_cursor(L, 3)
        shader_set_colour(handle, uniform_name, lua_next_colour(&cursor, WHITE))
    }

    return 0
}

@(private = "file")
lua_shader_set_matrix :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_shader_handle(L, 1)
    if !valid || !lua.istable(L, 3) || lua.rawlen(L, 3) < 16 {
        return 0
    }

    uniform_name := lua_argument_string(L, 2)
    values: [16]f32
    for index in 0 ..< 16 {
        lua.rawgeti(L, 3, lua.Integer(index + 1))
        values[index] = lua_argument_float(L, -1, 0.0)
        lua.pop(L, 1)
    }

    matrix_value := Matrix{values[0], values[1], values[2], values[3], values[4], values[5], values[6], values[7], values[8], values[9], values[10], values[11], values[12], values[13], values[14], values[15]}

    shader_set_matrix(handle, uniform_name, matrix_value)
    return 0
}

@(private = "file")
lua_shader_set_float_array :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_shader_handle(L, 1)
    if !valid || !lua.istable(L, 3) {
        return 0
    }

    count := int(lua.rawlen(L, 3))
    if count == 0 {
        return 0
    }

    values := make([]f32, count, context.temp_allocator)
    for index in 0 ..< count {
        lua.rawgeti(L, 3, lua.Integer(index + 1))
        values[index] = lua_argument_float(L, -1, 0.0)
        lua.pop(L, 1)
    }

    shader_set_float_array(handle, lua_argument_string(L, 2), values)
    return 0
}

@(private = "file")
lua_shader_set_integer :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_shader_handle(L, 1)
    if valid {
        shader_set_integer(handle, lua_argument_string(L, 2), i32(lua_argument_integer(L, 3)))
    }

    return 0
}

@(private = "file")
lua_shader_set_texture :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    shader_handle, shader_valid := lua_opt_shader_handle(L, 1)
    uniform_name := lua_argument_string(L, 2)
    texture_handle, texture_valid := lua_opt_texture_handle(L, 3)

    if shader_valid && texture_valid {
        shader_set_texture(shader_handle, uniform_name, texture_handle)
    }

    return 0
}

// =============================================================================
// Lua Procedures (Environment Lighting & Fog)
// =============================================================================

@(private = "file")
lua_shader_set_sun_light :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    direction := lua_next_vector3(&cursor)
    colour := lua_next_colour(&cursor, WHITE)

    set_sun_light(direction, colour)
    return 0
}

@(private = "file")
lua_shader_set_ambient_light :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    set_ambient_light(lua_next_colour(&cursor, WHITE))

    return 0
}

@(private = "file")
lua_shader_set_fog_linear :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    colour := lua_next_colour(&cursor, WHITE)
    start_distance := lua_next_float(&cursor, 10.0)
    end_distance := lua_next_float(&cursor, 50.0)

    set_fog_linear(colour, start_distance, end_distance)
    return 0
}

@(private = "file")
lua_shader_set_fog_exponential :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    colour := lua_next_colour(&cursor, WHITE)
    density := lua_next_float(&cursor, 0.03)

    set_fog_exponential(colour, density)
    return 0
}

@(private = "file")
lua_shader_disable_fog :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    disable_fog()

    return 0
}

@(private = "file")
lua_shader_update_lighting :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    shader_handle, _ := lua_opt_shader_handle(L, 1)
    camera_handle, _ := lua_opt_handle(L, 2, CAMERA_METATABLE, Camera, get_camera_handle)

    update_lighting_shader(shader_handle, camera_handle)
    return 0
}

@(private = "file")
lua_shader_unregister :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        handle, valid := script_to_handle(L, 1, SHADER_METATABLE, Shader_Asset)
        return lua_return_boolean(L, valid && unregister_shader(handle))
    }

    if lua.type(L, 1) == .STRING {
        return lua_return_boolean(L, unregister_shader(lua_argument_string(L, 1)))
    }

    return lua_return_boolean(L, false)
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
SHADER_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_shader_is_valid},
    {"begin_shader", lua_shader_begin},
    {"set_float", lua_shader_set_float},
    {"set_vector2", lua_shader_set_vector2},
    {"set_vector3", lua_shader_set_vector3},
    {"set_vector4", lua_shader_set_vector4},
    {"set_colour", lua_shader_set_colour},
    {"set_matrix", lua_shader_set_matrix},
    {"set_float_array", lua_shader_set_float_array},
    {"set_integer", lua_shader_set_integer},
    {"set_texture", lua_shader_set_texture},
    {"update_lighting", lua_shader_update_lighting},
    {"unregister", lua_shader_unregister},
}

@(private = "file")
MODULE_SHADER_FUNCTIONS := [?]Lua_Function {
    {"get", lua_shader_get},
    {"is_valid", lua_shader_is_valid},
    {"begin_shader", lua_shader_begin},
    {"end_shader", lua_shader_end},
    {"set_float", lua_shader_set_float},
    {"set_vector2", lua_shader_set_vector2},
    {"set_vector3", lua_shader_set_vector3},
    {"set_vector4", lua_shader_set_vector4},
    {"set_colour", lua_shader_set_colour},
    {"set_matrix", lua_shader_set_matrix},
    {"set_float_array", lua_shader_set_float_array},
    {"set_integer", lua_shader_set_integer},
    {"set_texture", lua_shader_set_texture},
    {"set_sun_light", lua_shader_set_sun_light},
    {"set_ambient_light", lua_shader_set_ambient_light},
    {"set_fog_linear", lua_shader_set_fog_linear},
    {"set_fog_exponential", lua_shader_set_fog_exponential},
    {"disable_fog", lua_shader_disable_fog},
    {"update_lighting", lua_shader_update_lighting},
    {"unregister", lua_shader_unregister},
}

@(private = "file")
module_shader := Lua_Module{"slate.shader", MODULE_SHADER_FUNCTIONS[:]}

@(private)
script_register_module_shader :: proc() {
    script_register_handle_metatable(SHADER_METATABLE, SHADER_HANDLE_METHODS[:])
    script_register_module(&module_shader)
}
