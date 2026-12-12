package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants & Metatables
// =============================================================================

@(private)
CAMERA_METATABLE :: "slate.Camera_Handle"

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private)
lua_opt_camera_handle :: #force_inline proc(L: ^lua.State, index: i32) -> (Camera_Handle, i32, bool) {
    return lua_opt_active_handle(L, index, CAMERA_METATABLE, Camera, get_camera_handle, get_active_camera_handle)
}

// =============================================================================
// Lua Procedures
// =============================================================================

@(private = "file")
lua_camera_create :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    identifier := lua_next_string(&cursor)
    position := lua_next_vector3(&cursor)
    target := lua_next_vector3(&cursor, {0.0, 0.0, 0.0})
    field_of_view := lua_next_float(&cursor, 60.0)
    mode := Camera_Mode(lua_next_integer(&cursor, int(Camera_Mode.Free)))
    projection := Camera_Projection(lua_next_integer(&cursor, int(Camera_Projection.Perspective)))

    handle := camera_create(identifier, position, target, field_of_view, mode, projection)
    script_push_handle(L, handle, CAMERA_METATABLE)

    return 1
}

@(private = "file")
lua_camera_get :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, exists := get_camera_handle(lua_argument_string(L, 1))
    if !exists {
        return lua_return_nil(L)
    }

    script_push_handle(L, handle, CAMERA_METATABLE)

    return 1
}

@(private = "file")
lua_camera_get_active :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    script_push_handle(L, get_active_camera_handle(), CAMERA_METATABLE)

    return 1
}

@(private = "file")
lua_camera_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_camera_handle(L, 1)

    return lua_return_boolean(L, valid && handle.generation > 0)
}

@(private = "file")
lua_camera_set_active :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_camera_handle(L, 1)
    if valid {
        set_active_camera(handle)
    }

    return 0
}

@(private = "file")
lua_camera_begin :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_camera_handle(L, 1)
    if valid {
        begin_camera(handle)
    }

    return 0
}

@(private = "file")
lua_camera_end :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    end_camera()

    return 0
}

@(private = "file")
lua_camera_set_position :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_camera_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, start_index)
    position := lua_next_vector3(&cursor)
    instant := lua_next_boolean(&cursor, false)

    camera_set_position(handle, position, instant)

    return 0
}

@(private = "file")
lua_camera_get_position :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_camera_handle(L, 1)
    if !valid {
        return lua_return_vector3(L, {0.0, 0.0, 0.0})
    }

    return lua_return_vector3(L, camera_get_position(handle))
}

@(private = "file")
lua_camera_set_target :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_camera_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, start_index)
    target := lua_next_vector3(&cursor)
    instant := lua_next_boolean(&cursor, false)

    camera_set_target(handle, target, instant)

    return 0
}

@(private = "file")
lua_camera_get_target :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_camera_handle(L, 1)
    if !valid {
        return lua_return_vector3(L, {0.0, 0.0, 0.0})
    }

    return lua_return_vector3(L, camera_get_target(handle))
}

@(private = "file")
lua_camera_get_forward :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_camera_handle(L, 1)
    if !valid {
        return lua_return_vector3(L, {0.0, 0.0, -1.0})
    }

    return lua_return_vector3(L, camera_get_forward(handle))
}

@(private = "file")
lua_camera_get_right :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_camera_handle(L, 1)
    if !valid {
        return lua_return_vector3(L, {1.0, 0.0, 0.0})
    }

    return lua_return_vector3(L, camera_get_right(handle))
}

@(private = "file")
lua_camera_add_trauma :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_camera_handle(L, 1)
    if valid {
        camera_add_trauma(handle, lua_argument_float(L, start_index, 0.0))
    }

    return 0
}

@(private = "file")
lua_camera_get_trauma :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := lua_opt_camera_handle(L, 1)
    if !valid {
        return lua_return_float(L, 0.0)
    }

    return lua_return_float(L, camera_get_trauma(handle))
}

@(private = "file")
lua_camera_set_speed :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_camera_handle(L, 1)
    if valid {
        speed := lua_argument_float(L, start_index, 10.0)
        sprint := lua_argument_float(L, start_index + 1, 2.5)
        camera_set_speed(speed, sprint, handle)
    }

    return 0
}

@(private = "file")
lua_camera_set_sensitivity :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_camera_handle(L, 1)
    if valid {
        camera_set_sensitivity(lua_argument_float(L, start_index, 0.0025), handle)
    }

    return 0
}

@(private = "file")
lua_camera_set_smoothing :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_camera_handle(L, 1)
    if valid {
        camera_set_smoothing(lua_argument_float(L, start_index, 0.0), handle)
    }

    return 0
}

@(private = "file")
lua_camera_world_to_screen :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_camera_handle(L, 1)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    cursor := lua_cursor(L, start_index)
    position := lua_next_vector3(&cursor)

    return lua_return_vector2(L, camera_world_to_screen(position, handle))
}

@(private = "file")
lua_camera_get_mouse_ray :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_camera_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, start_index)
    mouse_position := lua_next_vector2(&cursor)

    ray := camera_get_mouse_ray(mouse_position, handle)

    lua.pushnumber(L, lua.Number(ray.position.x))
    lua.pushnumber(L, lua.Number(ray.position.y))
    lua.pushnumber(L, lua.Number(ray.position.z))
    lua.pushnumber(L, lua.Number(ray.direction.x))
    lua.pushnumber(L, lua.Number(ray.direction.y))
    lua.pushnumber(L, lua.Number(ray.direction.z))

    return 6
}

@(private = "file")
lua_camera_set_trauma_decay :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_camera_handle(L, 1)
    if valid {
        camera_set_trauma_decay(lua_argument_float(L, start_index, 1.4), handle)
    }

    return 0
}

@(private = "file")
lua_camera_set_maximum_shake :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, start_index, valid := lua_opt_camera_handle(L, 1)
    if valid {
        cursor := lua_cursor(L, start_index)
        offset := lua_next_vector3(&cursor, {0.4, 0.4, 0.2})
        rotation_degrees := lua_next_vector3(&cursor, {4.0, 4.0, 2.5})
        camera_set_maximum_shake(offset, rotation_degrees, handle)
    }

    return 0
}

@(private = "file")
lua_camera_unregister :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        handle, valid := script_to_handle(L, 1, CAMERA_METATABLE, Camera)
        return lua_return_boolean(L, valid && unregister_camera(handle))
    }

    if lua.type(L, 1) == .STRING {
        return lua_return_boolean(L, unregister_camera(lua_argument_string(L, 1)))
    }

    return lua_return_boolean(L, false)
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
CAMERA_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_camera_is_valid},
    {"set_active", lua_camera_set_active},
    {"begin_camera", lua_camera_begin},
    {"set_position", lua_camera_set_position},
    {"get_position", lua_camera_get_position},
    {"set_target", lua_camera_set_target},
    {"get_target", lua_camera_get_target},
    {"get_forward", lua_camera_get_forward},
    {"get_right", lua_camera_get_right},
    {"add_trauma", lua_camera_add_trauma},
    {"get_trauma", lua_camera_get_trauma},
    {"set_speed", lua_camera_set_speed},
    {"set_sensitivity", lua_camera_set_sensitivity},
    {"set_smoothing", lua_camera_set_smoothing},
    {"world_to_screen", lua_camera_world_to_screen},
    {"get_mouse_ray", lua_camera_get_mouse_ray},
    {"set_trauma_decay", lua_camera_set_trauma_decay},
    {"set_maximum_shake", lua_camera_set_maximum_shake},
    {"unregister", lua_camera_unregister},
}

@(private = "file")
MODULE_CAMERA_FUNCTIONS := [?]Lua_Function {
    {"create", lua_camera_create},
    {"get", lua_camera_get},
    {"get_active", lua_camera_get_active},
    {"set_active", lua_camera_set_active},
    {"is_valid", lua_camera_is_valid},
    {"begin_camera", lua_camera_begin},
    {"end_camera", lua_camera_end},
    {"set_position", lua_camera_set_position},
    {"get_position", lua_camera_get_position},
    {"set_target", lua_camera_set_target},
    {"get_target", lua_camera_get_target},
    {"get_forward", lua_camera_get_forward},
    {"get_right", lua_camera_get_right},
    {"add_trauma", lua_camera_add_trauma},
    {"get_trauma", lua_camera_get_trauma},
    {"set_speed", lua_camera_set_speed},
    {"set_sensitivity", lua_camera_set_sensitivity},
    {"set_smoothing", lua_camera_set_smoothing},
    {"world_to_screen", lua_camera_world_to_screen},
    {"get_mouse_ray", lua_camera_get_mouse_ray},
    {"set_trauma_decay", lua_camera_set_trauma_decay},
    {"set_maximum_shake", lua_camera_set_maximum_shake},
    {"unregister", lua_camera_unregister},
}

@(private = "file")
module_camera := Lua_Module{"slate.camera", MODULE_CAMERA_FUNCTIONS[:]}

@(private)
script_register_module_camera :: proc() {
    script_register_handle_metatable(CAMERA_METATABLE, CAMERA_HANDLE_METHODS[:])
    script_register_module(&module_camera)
}
