package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants & Metatables
// =============================================================================

@(private)
MODEL_METATABLE :: "slate.Model_Handle"

@(private)
MODEL_ANIMATOR_METATABLE :: "slate.Model_Animator_Handle"

// =============================================================================
// Animator State & Lifecycle
// =============================================================================

@(private = "file")
_lua_model_animator_manager: struct {
    is_initialised: bool,
    registry:       Registry(Model_Animator),
    next_id:        u64,
}

@(private)
script_shutdown_module_model :: proc() {
    if !_lua_model_animator_manager.is_initialised {
        return
    }

    registry_destroy(&_lua_model_animator_manager.registry)
    _lua_model_animator_manager.is_initialised = false
}

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private = "file")
lua_opt_model_handle :: #force_inline proc(L: ^lua.State, index: i32) -> (Model_Handle, bool) {
    return lua_opt_handle(L, index, MODEL_METATABLE, Model_Asset, get_model_handle)
}

@(private = "file")
get_animator_instance :: #force_inline proc(L: ^lua.State, index: i32 = 1) -> (^Model_Animator, bool) {
    if !_lua_model_animator_manager.is_initialised {
        return nil, false
    }

    handle, valid := script_to_handle(L, index, MODEL_ANIMATOR_METATABLE, Model_Animator)
    if !valid {
        return nil, false
    }

    return registry_get(&_lua_model_animator_manager.registry, handle)
}

@(private = "file")
resolve_lua_animation_index :: #force_inline proc(L: ^lua.State, model_handle: Model_Handle, index: i32, default_index: int = 0) -> (animation_index: int, valid: bool) {
    if lua.type(L, index) == .STRING {
        return model_get_animation_index(model_handle, lua_argument_string(L, index))
    }

    if lua.type(L, index) == .NUMBER {
        resolved := lua_argument_integer(L, index, default_index)
        return resolved, resolved >= 0 && resolved < model_get_animation_count(model_handle)
    }

    if lua.isnoneornil(L, index) {
        return default_index, default_index >= 0 && default_index < model_get_animation_count(model_handle)
    }

    return -1, false
}

@(private = "file")
lua_argument_material_map :: proc(L: ^lua.State, index: i32, default_map := Material_Map.Albedo) -> Material_Map {
    if lua.type(L, index) == .NUMBER {
        return Material_Map(lua_argument_integer(L, index, int(default_map)))
    }

    if lua.type(L, index) == .STRING {
        name_buffer: [32]u8
        raw_name := lua_argument_string(L, index)
        if len(raw_name) > 0 && len(raw_name) <= len(name_buffer) {
            lower_name := buffer_write_string_lower(&name_buffer, raw_name)
            switch lower_name {
            case "albedo", "diffuse":
                return .Albedo
            case "metalness", "metallic":
                return .Metalness
            case "normal":
                return .Normal
            case "roughness":
                return .Roughness
            case "occlusion", "ao":
                return .Occlusion
            case "emission", "emissive":
                return .Emission
            case "height":
                return .Height
            }
        }
    }

    return default_map
}

@(private = "file")
extract_model_draw_transform_arguments :: #force_inline proc(L: ^lua.State, start_index: i32) -> (position: Vector3, rotation_axis: Vector3, rotation_angle: f32, scale: Vector3, tint: Colour) {
    cursor := lua_cursor(L, start_index)
    position = lua_next_vector3(&cursor)
    rotation_axis = lua_next_vector3(&cursor, {0.0, 1.0, 0.0})
    rotation_angle = lua_next_float(&cursor, 0.0)
    scale = lua_next_vector3(&cursor, {1.0, 1.0, 1.0})
    tint = lua_next_colour(&cursor, WHITE)

    return
}

// =============================================================================
// Lua Procedures — Creation, Retrieval & Inspection
// =============================================================================

@(private = "file")
lua_model_get :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, exists := get_model_handle(lua_argument_string(L, 1))
    if !exists {
        return lua_return_nil(L)
    }

    script_push_handle(L, handle, MODEL_METATABLE)
    return 1
}

@(private = "file")
lua_model_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)

    return lua_return_boolean(L, valid && model_is_valid(handle))
}

@(private = "file")
lua_model_create_cube :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    resource_id := lua_next_string(&cursor)
    width := lua_next_float(&cursor, 1.0)
    height := lua_next_float(&cursor, 1.0)
    length := lua_next_float(&cursor, 1.0)
    unlit := lua_next_boolean(&cursor, false)

    handle := model_create_cube(resource_id, width, height, length, unlit)
    script_push_handle(L, handle, MODEL_METATABLE)
    return 1
}

@(private = "file")
lua_model_create_sphere :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    resource_id := lua_next_string(&cursor)
    radius := lua_next_float(&cursor, 0.5)
    rings := lua_next_integer(&cursor, 16)
    slices := lua_next_integer(&cursor, 16)
    unlit := lua_next_boolean(&cursor, false)

    handle := model_create_sphere(resource_id, radius, rings, slices, unlit)
    script_push_handle(L, handle, MODEL_METATABLE)
    return 1
}

@(private = "file")
lua_model_create_plane :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    resource_id := lua_next_string(&cursor)
    width := lua_next_float(&cursor, 10.0)
    length := lua_next_float(&cursor, 10.0)
    subdivisions_x := lua_next_integer(&cursor, 1)
    subdivisions_z := lua_next_integer(&cursor, 1)
    unlit := lua_next_boolean(&cursor, false)

    handle := model_create_plane(resource_id, width, length, subdivisions_x, subdivisions_z, unlit)
    script_push_handle(L, handle, MODEL_METATABLE)
    return 1
}

@(private = "file")
lua_model_create_cylinder :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    resource_id := lua_next_string(&cursor)
    radius := lua_next_float(&cursor, 0.5)
    height := lua_next_float(&cursor, 2.0)
    slices := lua_next_integer(&cursor, 16)
    unlit := lua_next_boolean(&cursor, false)

    handle := model_create_cylinder(resource_id, radius, height, slices, unlit)
    script_push_handle(L, handle, MODEL_METATABLE)
    return 1
}

@(private = "file")
lua_model_get_bounds :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return lua_return_nil(L)
    }

    bounds, exists := model_get_bounds(handle)
    if !exists {
        return lua_return_nil(L)
    }

    lua.pushnumber(L, lua.Number(bounds.minimum.x))
    lua.pushnumber(L, lua.Number(bounds.minimum.y))
    lua.pushnumber(L, lua.Number(bounds.minimum.z))
    lua.pushnumber(L, lua.Number(bounds.maximum.x))
    lua.pushnumber(L, lua.Number(bounds.maximum.y))
    lua.pushnumber(L, lua.Number(bounds.maximum.z))

    return 6
}

@(private = "file")
lua_model_get_mesh_count :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)

    return lua_return_integer(L, valid ? model_get_mesh_count(handle) : 0)
}

@(private = "file")
lua_model_get_material_count :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)

    return lua_return_integer(L, valid ? model_get_material_count(handle) : 0)
}

@(private = "file")
lua_model_get_animation_count :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)

    return lua_return_integer(L, valid ? model_get_animation_count(handle) : 0)
}

@(private = "file")
lua_model_has_animation :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return lua_return_boolean(L, false)
    }

    return lua_return_boolean(L, model_has_animation(handle, lua_argument_string(L, 2)))
}

@(private = "file")
lua_model_get_animation_index :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return lua_return_nil(L)
    }

    animation_index, exists := model_get_animation_index(handle, lua_argument_string(L, 2))
    if !exists {
        return lua_return_nil(L)
    }

    return lua_return_integer(L, animation_index)
}

@(private = "file")
lua_model_get_animation_name :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return lua_return_nil(L)
    }

    animation_name, exists := model_get_animation_name(handle, lua_argument_integer(L, 2))
    if !exists {
        return lua_return_nil(L)
    }

    return lua_return_string(L, animation_name)
}

@(private = "file")
lua_model_get_animation_keyframe_count :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return lua_return_integer(L, 0)
    }

    animation_index, index_valid := resolve_lua_animation_index(L, handle, 2)
    if !index_valid {
        return lua_return_integer(L, 0)
    }

    return lua_return_integer(L, model_get_animation_keyframe_count(handle, animation_index))
}

@(private = "file")
lua_model_get_animation_duration :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return lua_return_float(L, 0.0)
    }

    animation_index, index_valid := resolve_lua_animation_index(L, handle, 2)
    if !index_valid {
        return lua_return_float(L, 0.0)
    }

    fps := lua_argument_float(L, 3, 0.0)
    return lua_return_float(L, model_get_animation_duration(handle, animation_index, fps))
}

@(private = "file")
lua_model_unregister :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        handle, valid := script_to_handle(L, 1, MODEL_METATABLE, Model_Asset)
        return lua_return_boolean(L, valid && unregister_model(handle))
    }

    if lua.type(L, 1) == .STRING {
        return lua_return_boolean(L, unregister_model(lua_argument_string(L, 1)))
    }

    return lua_return_boolean(L, false)
}

// =============================================================================
// Lua Procedures — Drawing & Stateless Animation
// =============================================================================

@(private = "file")
lua_model_draw :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    position := lua_next_vector3(&cursor)
    scale := lua_next_float(&cursor, 1.0)
    tint := lua_next_colour(&cursor, WHITE)

    draw_model(handle, position, scale, tint)
    return 0
}

@(private = "file")
lua_model_draw_ex :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return 0
    }

    position, rotation_axis, rotation_angle, scale, tint := extract_model_draw_transform_arguments(L, 2)
    draw_model_ex(handle, position, rotation_axis, rotation_angle, scale, tint)

    return 0
}

@(private = "file")
lua_model_draw_wires :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return 0
    }

    position, rotation_axis, rotation_angle, scale, tint := extract_model_draw_transform_arguments(L, 2)
    draw_model_wires(handle, position, rotation_axis, rotation_angle, scale, tint)

    return 0
}

@(private = "file")
lua_model_draw_pose :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return 0
    }

    animation_index, _ := resolve_lua_animation_index(L, handle, 2)

    cursor := lua_cursor(L, 3)
    position := lua_next_vector3(&cursor)
    time := lua_next_float(&cursor, -1.0)
    rotation_axis := lua_next_vector3(&cursor, {0.0, 1.0, 0.0})
    rotation_angle := lua_next_float(&cursor, 0.0)
    scale := lua_next_vector3(&cursor, {1.0, 1.0, 1.0})
    tint := lua_next_colour(&cursor, WHITE)
    loop := lua_next_boolean(&cursor, true)
    fps := lua_next_float(&cursor, 0.0)

    draw_model_pose(handle, animation_index, time, position, rotation_axis, rotation_angle, scale, tint, loop, fps)
    return 0
}

@(private = "file")
lua_model_evaluate_animation :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        lua.pushnumber(L, 0.0)
        lua.pushboolean(L, true)
        return 2
    }

    animation_index, index_valid := resolve_lua_animation_index(L, handle, 2)
    if !index_valid {
        lua.pushnumber(L, 0.0)
        lua.pushboolean(L, true)
        return 2
    }

    time := lua_argument_float(L, 3, -1.0)
    loop := lua_argument_boolean(L, 4, true)
    fps := lua_argument_float(L, 5, 0.0)

    frame, finished := model_evaluate_animation(handle, animation_index, time, loop, fps)

    lua.pushnumber(L, lua.Number(frame))
    lua.pushboolean(L, b32(finished))
    return 2
}

@(private = "file")
lua_model_apply_animation :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return 0
    }

    animation_index, index_valid := resolve_lua_animation_index(L, handle, 2)
    if !index_valid {
        return 0
    }

    frame := lua_argument_float(L, 3, 0.0)
    model_apply_animation(handle, animation_index, frame)

    return 0
}

@(private = "file")
lua_model_apply_animation_blend :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return 0
    }

    index_a, valid_a := resolve_lua_animation_index(L, handle, 2)
    frame_a := lua_argument_float(L, 3, 0.0)
    index_b, valid_b := resolve_lua_animation_index(L, handle, 4)
    frame_b := lua_argument_float(L, 5, 0.0)
    blend_factor := lua_argument_float(L, 6, 0.5)

    if valid_a && valid_b {
        model_apply_animation_blend(handle, index_a, frame_a, index_b, frame_b, blend_factor)
    }

    return 0
}

// =============================================================================
// Lua Procedures — Shaders & Materials
// =============================================================================

@(private = "file")
lua_model_set_shader :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    model_handle, model_valid := lua_opt_model_handle(L, 1)
    shader_handle, shader_valid := lua_opt_shader_handle(L, 2)

    if model_valid && shader_valid {
        model_set_shader(model_handle, shader_handle)
    }

    return 0
}

@(private = "file")
lua_model_set_material_shader :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    model_handle, model_valid := lua_opt_model_handle(L, 1)
    material_index := lua_argument_integer(L, 2)
    shader_handle, shader_valid := lua_opt_shader_handle(L, 3)

    if model_valid && shader_valid {
        model_set_material_shader(model_handle, material_index, shader_handle)
    }

    return 0
}

@(private = "file")
lua_model_set_mesh_material :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    model_handle, model_valid := lua_opt_model_handle(L, 1)
    if model_valid {
        mesh_index := lua_argument_integer(L, 2)
        material_index := lua_argument_integer(L, 3)
        model_set_mesh_material(model_handle, mesh_index, material_index)
    }

    return 0
}

@(private = "file")
lua_model_set_material_colour :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    model_handle, model_valid := lua_opt_model_handle(L, 1)
    if model_valid {
        material_index := lua_argument_integer(L, 2)
        colour := lua_argument_colour(L, 3, WHITE)
        map_type := lua_argument_material_map(L, 4, .Albedo)
        model_set_material_colour(model_handle, material_index, colour, map_type)
    }

    return 0
}

@(private = "file")
lua_model_set_material_texture :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    model_handle, model_valid := lua_opt_model_handle(L, 1)
    if !model_valid {
        return lua_return_boolean(L, false)
    }

    material_index := lua_argument_integer(L, 2)
    map_type := lua_argument_material_map(L, 4, .Albedo)

    if lua.isuserdata(L, 3) {
        if texture_handle, texture_valid := script_to_handle(L, 3, TEXTURE_METATABLE, Texture); texture_valid {
            return lua_return_boolean(L, model_set_material_texture(model_handle, material_index, texture_handle, map_type))
        }
        return lua_return_boolean(L, false)
    }

    texture_resource_id := lua_argument_string(L, 3)
    return lua_return_boolean(L, model_set_material_texture(model_handle, material_index, texture_resource_id, map_type))
}

// =============================================================================
// Lua Procedures — Per-Instance Model Animators
// =============================================================================

@(private = "file")
lua_model_create_animator :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if !_lua_model_animator_manager.is_initialised {
        return lua_return_nil(L)
    }

    model_handle, valid := lua_opt_model_handle(L, 1)
    if !valid {
        return lua_return_nil(L)
    }

    loop := lua_argument_boolean(L, 3, true)
    speed := lua_argument_float(L, 4, 1.0)
    fps := lua_argument_float(L, 5, 0.0)

    animator: Model_Animator
    if lua.type(L, 2) == .STRING {
        animator = model_animator_init(model_handle, lua_argument_string(L, 2), loop, speed, fps)
    } else {
        animator = model_animator_init(model_handle, lua_argument_integer(L, 2, 0), loop, speed, fps)
    }

    _lua_model_animator_manager.next_id += 1
    animator_handle := registry_register(&_lua_model_animator_manager.registry, Resource_Hash(_lua_model_animator_manager.next_id), animator)

    script_push_handle(L, animator_handle, MODEL_ANIMATOR_METATABLE)
    return 1
}

@(private = "file")
lua_model_animator_destroy :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if !_lua_model_animator_manager.is_initialised {
        return 0
    }

    if handle, valid := script_to_handle(L, 1, MODEL_ANIMATOR_METATABLE, Model_Animator); valid {
        registry_remove(&_lua_model_animator_manager.registry, handle)
    }

    return 0
}

@(private = "file")
lua_model_animator_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    _, exists := get_animator_instance(L, 1)

    return lua_return_boolean(L, exists)
}

@(private = "file")
lua_model_animator_play :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    animator, exists := get_animator_instance(L, 1)
    if !exists {
        return 0
    }

    loop := lua_argument_boolean(L, 3, true)
    blend_duration := lua_argument_float(L, 4, 0.0)
    restart := lua_argument_boolean(L, 5, false)

    if lua.type(L, 2) == .STRING {
        model_animator_play(animator, lua_argument_string(L, 2), loop, blend_duration, restart)
    } else {
        model_animator_play(animator, lua_argument_integer(L, 2, 0), loop, blend_duration, restart)
    }

    return 0
}

@(private = "file")
lua_model_animator_stop :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if animator, exists := get_animator_instance(L, 1); exists {
        model_animator_stop(animator)
    }

    return 0
}

@(private = "file")
lua_model_animator_pause :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if animator, exists := get_animator_instance(L, 1); exists {
        model_animator_pause(animator)
    }

    return 0
}

@(private = "file")
lua_model_animator_resume :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if animator, exists := get_animator_instance(L, 1); exists {
        model_animator_resume(animator)
    }

    return 0
}

@(private = "file")
lua_model_animator_set_speed :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if animator, exists := get_animator_instance(L, 1); exists {
        model_animator_set_speed(animator, lua_argument_float(L, 2, 1.0))
    }

    return 0
}

@(private = "file")
lua_model_animator_set_loop :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if animator, exists := get_animator_instance(L, 1); exists {
        model_animator_set_loop(animator, lua_argument_boolean(L, 2, true))
    }

    return 0
}

@(private = "file")
lua_model_animator_update :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if animator, exists := get_animator_instance(L, 1); exists {
        model_animator_update(animator, lua_argument_float(L, 2, 0.0))
    }

    return 0
}

@(private = "file")
lua_model_animator_draw :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    animator, exists := get_animator_instance(L, 1)
    if !exists {
        return 0
    }

    position, rotation_axis, rotation_angle, scale, tint := extract_model_draw_transform_arguments(L, 2)
    draw_model_animated(animator, position, rotation_axis, rotation_angle, scale, tint)

    return 0
}

@(private = "file")
lua_model_animator_draw_wires :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    animator, exists := get_animator_instance(L, 1)
    if !exists {
        return 0
    }

    position, rotation_axis, rotation_angle, scale, tint := extract_model_draw_transform_arguments(L, 2)
    draw_model_animated_wires(animator, position, rotation_axis, rotation_angle, scale, tint)

    return 0
}

@(private = "file")
lua_model_animator_get_frame :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    animator, exists := get_animator_instance(L, 1)

    return lua_return_float(L, exists ? model_animator_get_frame(animator) : 0.0)
}

@(private = "file")
lua_model_animator_get_animation :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    animator, exists := get_animator_instance(L, 1)

    return lua_return_integer(L, exists ? model_animator_get_animation(animator) : -1)
}

@(private = "file")
lua_model_animator_is_finished :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    animator, exists := get_animator_instance(L, 1)

    return lua_return_boolean(L, exists ? model_animator_is_finished(animator) : true)
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
MODEL_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_model_is_valid},
    {"draw", lua_model_draw},
    {"draw_ex", lua_model_draw_ex},
    {"draw_wires", lua_model_draw_wires},
    {"draw_pose", lua_model_draw_pose},
    {"create_animator", lua_model_create_animator},
    {"set_shader", lua_model_set_shader},
    {"set_material_shader", lua_model_set_material_shader},
    {"set_mesh_material", lua_model_set_mesh_material},
    {"set_material_colour", lua_model_set_material_colour},
    {"set_material_texture", lua_model_set_material_texture},
    {"get_bounds", lua_model_get_bounds},
    {"get_mesh_count", lua_model_get_mesh_count},
    {"get_material_count", lua_model_get_material_count},
    {"get_animation_count", lua_model_get_animation_count},
    {"has_animation", lua_model_has_animation},
    {"get_animation_index", lua_model_get_animation_index},
    {"get_animation_name", lua_model_get_animation_name},
    {"get_animation_keyframe_count", lua_model_get_animation_keyframe_count},
    {"get_animation_duration", lua_model_get_animation_duration},
    {"evaluate_animation", lua_model_evaluate_animation},
    {"apply_animation", lua_model_apply_animation},
    {"apply_animation_blend", lua_model_apply_animation_blend},
}

@(private = "file")
MODEL_ANIMATOR_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_model_animator_is_valid},
    {"destroy", lua_model_animator_destroy},
    {"play", lua_model_animator_play},
    {"stop", lua_model_animator_stop},
    {"pause", lua_model_animator_pause},
    {"resume", lua_model_animator_resume},
    {"set_speed", lua_model_animator_set_speed},
    {"set_loop", lua_model_animator_set_loop},
    {"update", lua_model_animator_update},
    {"draw", lua_model_animator_draw},
    {"draw_wires", lua_model_animator_draw_wires},
    {"get_frame", lua_model_animator_get_frame},
    {"get_animation", lua_model_animator_get_animation},
    {"is_finished", lua_model_animator_is_finished},
    {"unregister", lua_model_unregister},
}

@(private = "file")
MODULE_MODEL_FUNCTIONS := [?]Lua_Function {
    {"get", lua_model_get},
    {"is_valid", lua_model_is_valid},
    {"create_cube", lua_model_create_cube},
    {"create_sphere", lua_model_create_sphere},
    {"create_plane", lua_model_create_plane},
    {"create_cylinder", lua_model_create_cylinder},
    {"draw", lua_model_draw},
    {"draw_ex", lua_model_draw_ex},
    {"draw_wires", lua_model_draw_wires},
    {"draw_pose", lua_model_draw_pose},
    {"create_animator", lua_model_create_animator},
    {"set_shader", lua_model_set_shader},
    {"set_material_shader", lua_model_set_material_shader},
    {"set_mesh_material", lua_model_set_mesh_material},
    {"set_material_colour", lua_model_set_material_colour},
    {"set_material_texture", lua_model_set_material_texture},
    {"get_bounds", lua_model_get_bounds},
    {"get_mesh_count", lua_model_get_mesh_count},
    {"get_material_count", lua_model_get_material_count},
    {"get_animation_count", lua_model_get_animation_count},
    {"has_animation", lua_model_has_animation},
    {"get_animation_index", lua_model_get_animation_index},
    {"get_animation_name", lua_model_get_animation_name},
    {"get_animation_keyframe_count", lua_model_get_animation_keyframe_count},
    {"get_animation_duration", lua_model_get_animation_duration},
    {"evaluate_animation", lua_model_evaluate_animation},
    {"apply_animation", lua_model_apply_animation},
    {"apply_animation_blend", lua_model_apply_animation_blend},
    {"unregister", lua_model_unregister},
}

@(private = "file")
module_model := Lua_Module{"slate.model", MODULE_MODEL_FUNCTIONS[:]}

@(private)
script_register_module_model :: proc() {
    if !_lua_model_animator_manager.is_initialised {
        registry_init(&_lua_model_animator_manager.registry)
        _lua_model_animator_manager.next_id = 0
        _lua_model_animator_manager.is_initialised = true
    }

    script_register_handle_metatable(MODEL_METATABLE, MODEL_HANDLE_METHODS[:])
    script_register_handle_metatable(MODEL_ANIMATOR_METATABLE, MODEL_ANIMATOR_HANDLE_METHODS[:], lua_model_animator_destroy)
    script_register_module(&module_model)
}
