package slate

import "base:runtime"
import "core:strings"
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
        value := clamp(lua_argument_integer(L, index, int(default_filter)), int(Texture_Filter.Point), int(Texture_Filter.Anisotropic_16x))
        return Texture_Filter(value)
    }

    if lua.type(L, index) == .STRING {
        buffer: [32]u8
        raw_value := lua_argument_string(L, index)
        if len(raw_value) > 0 && len(raw_value) <= len(buffer) {
            return parse_texture_filter(raw_value, &buffer)
        }
    }

    return default_filter
}

@(private = "file")
lua_argument_texture_wrap :: proc(L: ^lua.State, index: i32, default_wrap := Texture_Wrap.Clamp) -> Texture_Wrap {
    if lua.type(L, index) == .NUMBER {
        value := clamp(lua_argument_integer(L, index, int(default_wrap)), int(Texture_Wrap.Repeat), int(Texture_Wrap.Mirror_Clamp))
        return Texture_Wrap(value)
    }

    if lua.type(L, index) == .STRING {
        buffer: [32]u8
        raw_value := lua_argument_string(L, index)
        if len(raw_value) > 0 && len(raw_value) <= len(buffer) {
            return parse_texture_wrap(raw_value, &buffer)
        }
    }

    return default_wrap
}

@(private = "file")
lua_argument_pixel_bytes :: proc(L: ^lua.State, index: i32, allocator := context.temp_allocator) -> ([]u8, bool) {
    absolute_index := lua.absindex(L, index)

    if lua.type(L, absolute_index) == .STRING {
        raw_string := lua_argument_string(L, absolute_index)
        if len(raw_string) == 0 {
            return nil, false
        }

        return transmute([]u8)raw_string, true
    }

    if lua.istable(L, absolute_index) {
        byte_count := int(lua.rawlen(L, absolute_index))
        if byte_count == 0 {
            return nil, false
        }

        pixels := make([]u8, byte_count, allocator)
        for byte_index in 0 ..< byte_count {
            lua.rawgeti(L, absolute_index, lua.Integer(byte_index + 1))
            pixels[byte_index] = u8(clamp(lua.tointeger(L, -1), 0, 255))
            lua.pop(L, 1)
        }

        return pixels, true
    }

    return nil, false
}

@(private = "file")
lua_argument_vector3_slice :: proc(L: ^lua.State, index: i32, allocator := context.temp_allocator) -> []Vector3 {
    absolute_index := lua.absindex(L, index)
    if !lua.istable(L, absolute_index) {
        return nil
    }

    table_length := int(lua.rawlen(L, absolute_index))
    point_count := table_length / 3
    if point_count == 0 {
        return nil
    }

    points := make([]Vector3, point_count, allocator)
    for point_index in 0 ..< point_count {
        base_index := lua.Integer(point_index * 3)
        lua.rawgeti(L, absolute_index, base_index + 1)
        lua.rawgeti(L, absolute_index, base_index + 2)
        lua.rawgeti(L, absolute_index, base_index + 3)
        points[point_index] = Vector3{lua_argument_float(L, -3), lua_argument_float(L, -2), lua_argument_float(L, -1)}
        lua.pop(L, 3)
    }

    return points
}

@(private = "file")
lua_argument_quad_vertices_2d :: #force_inline proc(L: ^lua.State, index: i32) -> ([4]Vector2, bool) {
    points := lua_argument_vector2_slice(L, index, context.temp_allocator)
    if len(points) < 4 {
        return {}, false
    }

    return [4]Vector2{points[0], points[1], points[2], points[3]}, true
}

@(private = "file")
lua_argument_quad_vertices_3d :: #force_inline proc(L: ^lua.State, index: i32) -> ([4]Vector3, bool) {
    points := lua_argument_vector3_slice(L, index, context.temp_allocator)
    if len(points) < 4 {
        return {}, false
    }

    return [4]Vector3{points[0], points[1], points[2], points[3]}, true
}

@(private = "file")
lua_argument_triangle_vertices_3d :: #force_inline proc(L: ^lua.State, index: i32) -> ([3]Vector3, bool) {
    points := lua_argument_vector3_slice(L, index, context.temp_allocator)
    if len(points) < 3 {
        return {}, false
    }

    return [3]Vector3{points[0], points[1], points[2]}, true
}

@(private = "file")
lua_argument_quad_uvs :: #force_inline proc(L: ^lua.State, index: i32) -> [4]Vector2 {
    points := lua_argument_vector2_slice(L, index, context.temp_allocator)
    if len(points) < 4 {
        return [4]Vector2{{0.0, 0.0}, {0.0, 1.0}, {1.0, 1.0}, {1.0, 0.0}}
    }

    return [4]Vector2{points[0], points[1], points[2], points[3]}
}

@(private = "file")
lua_argument_triangle_uvs :: #force_inline proc(L: ^lua.State, index: i32) -> [3]Vector2 {
    points := lua_argument_vector2_slice(L, index, context.temp_allocator)
    if len(points) < 3 {
        return [3]Vector2{{0.0, 0.0}, {0.0, 1.0}, {1.0, 1.0}}
    }

    return [3]Vector2{points[0], points[1], points[2]}
}

@(private = "file")
lua_argument_optional_rectangle :: #force_inline proc(L: ^lua.State, index: i32) -> (rectangle: Maybe(Rectangle), next_index: i32) {
    absolute_index := lua.absindex(L, index)
    if lua.istable(L, absolute_index) {
        lua.rawgeti(L, absolute_index, 1)
        lua.rawgeti(L, absolute_index, 2)
        lua.rawgeti(L, absolute_index, 3)
        lua.rawgeti(L, absolute_index, 4)
        parsed := Rectangle{lua_argument_float(L, -4), lua_argument_float(L, -3), lua_argument_float(L, -2), lua_argument_float(L, -1)}
        lua.pop(L, 4)
        return parsed, index + 1
    }

    return nil, index + 1
}

@(private = "file")
lua_argument_nslice_info :: proc(L: ^lua.State, index: i32) -> (NSlice_Info, bool) {
    absolute_index := lua.absindex(L, index)
    if !lua.istable(L, absolute_index) {
        return {}, false
    }

    result := NSlice_Info {
        layout = .Nine_Slice,
    }

    lua.getfield(L, absolute_index, "left")
    result.left = lua_argument_integer(L, -1, 0)
    lua.pop(L, 1)

    lua.getfield(L, absolute_index, "top")
    result.top = lua_argument_integer(L, -1, 0)
    lua.pop(L, 1)

    lua.getfield(L, absolute_index, "right")
    result.right = lua_argument_integer(L, -1, 0)
    lua.pop(L, 1)

    lua.getfield(L, absolute_index, "bottom")
    result.bottom = lua_argument_integer(L, -1, 0)
    lua.pop(L, 1)

    lua.getfield(L, absolute_index, "layout")
    if lua.type(L, -1) == .NUMBER {
        result.layout = NSlice_Layout(lua_argument_integer(L, -1, 0))
    } else if lua.type(L, -1) == .STRING {
        layout_string := lua_argument_string(L, -1)
        if strings.equal_fold(layout_string, "three_patch_vertical") || strings.equal_fold(layout_string, "vertical") {
            result.layout = .Three_Slice_Vertical
        } else if strings.equal_fold(layout_string, "three_patch_horizontal") || strings.equal_fold(layout_string, "horizontal") {
            result.layout = .Three_Slice_Horizontal
        }
    }
    lua.pop(L, 1)

    return result, true
}

// =============================================================================
// Lua Procedures — Retrieval, Creation & Mutation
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
lua_texture_get_default :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    script_push_handle(L, get_default_texture_handle(), TEXTURE_METATABLE)

    return 1
}

@(private = "file")
lua_texture_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)

    return lua_return_boolean(L, valid && texture_is_valid(handle))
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
lua_texture_get_dimensions :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        lua.pushinteger(L, 0)
        lua.pushinteger(L, 0)
        return 2
    }

    width, height := texture_get_dimensions(handle)
    lua.pushinteger(L, lua.Integer(width))
    lua.pushinteger(L, lua.Integer(height))
    return 2
}

@(private = "file")
lua_texture_get_filter :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)

    return lua_return_integer(L, valid ? int(texture_get_filter(handle)) : 0)
}

@(private = "file")
lua_texture_get_wrap :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)

    return lua_return_integer(L, valid ? int(texture_get_wrap(handle)) : int(Texture_Wrap.Clamp))
}

@(private = "file")
lua_texture_has_mipmaps :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)

    return lua_return_boolean(L, valid && texture_has_mipmaps(handle))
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
lua_texture_create_from_pixels :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    resource_id := lua_next_string(&cursor)
    width := lua_next_integer(&cursor)
    height := lua_next_integer(&cursor)
    pixels, pixels_valid := lua_argument_pixel_bytes(L, cursor.index)
    if !pixels_valid {
        return lua_return_nil(L)
    }

    filter := lua_argument_texture_filter(L, cursor.index + 1, .Point)
    wrap := lua_argument_texture_wrap(L, cursor.index + 2, .Clamp)
    mipmaps := lua_argument_boolean(L, cursor.index + 3, false)

    handle := texture_create_from_pixels(resource_id, width, height, pixels, filter, wrap, mipmaps)
    script_push_handle(L, handle, TEXTURE_METATABLE)
    return 1
}

@(private = "file")
lua_texture_create_from_bytes :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    resource_id := lua_argument_string(L, 1)
    raw_bytes, bytes_valid := lua_argument_pixel_bytes(L, 2)
    if !bytes_valid {
        return lua_return_nil(L)
    }

    file_extension := lua_argument_string(L, 3, "")
    filter := lua_argument_texture_filter(L, 4, .Point)
    wrap := lua_argument_texture_wrap(L, 5, .Clamp)
    mipmaps := lua_argument_boolean(L, 6, false)

    handle := texture_create_from_bytes(resource_id, raw_bytes, file_extension, filter, wrap, mipmaps)
    script_push_handle(L, handle, TEXTURE_METATABLE)
    return 1
}

@(private = "file")
lua_texture_update_pixels :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    pixels, pixels_valid := lua_argument_pixel_bytes(L, 2)
    if !pixels_valid {
        return 0
    }

    region: Maybe(Rectangle) = nil
    if lua.gettop(L) >= 6 {
        cursor := lua_cursor(L, 3)
        region = lua_next_rectangle(&cursor)
    } else if lua.istable(L, 3) {
        region, _ = lua_argument_optional_rectangle(L, 3)
    }

    texture_update_pixels(handle, pixels, region)
    return 0
}

@(private = "file")
lua_texture_set_filter :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_texture_handle(L, 1); valid {
        texture_set_filter(handle, lua_argument_texture_filter(L, 2, .Point))
    }

    return 0
}

@(private = "file")
lua_texture_set_wrap :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_texture_handle(L, 1); valid {
        texture_set_wrap(handle, lua_argument_texture_wrap(L, 2, .Clamp))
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

@(private = "file")
lua_texture_unregister :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        handle, valid := script_to_handle(L, 1, TEXTURE_METATABLE, Texture)
        return lua_return_boolean(L, valid && unregister_texture(handle))
    }

    if lua.type(L, 1) == .STRING {
        return lua_return_boolean(L, unregister_texture(lua_argument_string(L, 1)))
    }

    return lua_return_boolean(L, false)
}

// =============================================================================
// Lua Procedures — 2D Drawing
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
    source, next_index := lua_argument_optional_rectangle(L, cursor.index)
    cursor.index = next_index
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
    source, next_index := lua_argument_optional_rectangle(L, cursor.index)
    cursor.index = next_index
    offset := lua_next_vector2(&cursor, {0.0, 0.0})
    scale := lua_next_vector2(&cursor, {1.0, 1.0})
    rotation := lua_next_float(&cursor, 0.0)
    origin := lua_next_vector2(&cursor, {0.0, 0.0})
    tint := lua_next_colour(&cursor, WHITE)

    draw_texture_tiled(handle, destination, source, offset, scale, rotation, origin, tint)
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
    nslice, nslice_valid := lua_argument_nslice_info(L, cursor.index)
    if !nslice_valid {
        return 0
    }
    cursor.index += 1

    source, next_index := lua_argument_optional_rectangle(L, cursor.index)
    cursor.index = next_index
    origin := lua_next_vector2(&cursor, {0.0, 0.0})
    rotation := lua_next_float(&cursor, 0.0)
    tint := lua_next_colour(&cursor, WHITE)

    draw_texture_nslice(handle, destination, nslice, source, origin, rotation, tint)
    return 0
}

@(private = "file")
lua_texture_draw_quad :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    vertices, vertices_valid := lua_argument_quad_vertices_2d(L, 2)
    if !vertices_valid {
        return 0
    }

    uvs := lua_argument_quad_uvs(L, 3)
    tint := lua_argument_colour(L, 4, WHITE)

    draw_texture_quad(handle, vertices, uvs, tint)
    return 0
}

// =============================================================================
// Lua Procedures — 3D Drawing & Batching
// =============================================================================

@(private = "file")
lua_texture_draw_quad_3d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    vertices, vertices_valid := lua_argument_quad_vertices_3d(L, 2)
    if !vertices_valid {
        return 0
    }

    uvs := lua_argument_quad_uvs(L, 3)
    cursor := lua_cursor(L, 4)
    tint := lua_next_colour(&cursor, WHITE)
    normal := lua_next_vector3(&cursor, {0.0, 1.0, 0.0})

    draw_texture_quad_3d(handle, vertices, uvs, tint, normal)
    return 0
}

@(private = "file")
lua_texture_draw_triangle_3d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    vertices, vertices_valid := lua_argument_triangle_vertices_3d(L, 2)
    if !vertices_valid {
        return 0
    }

    uvs := lua_argument_triangle_uvs(L, 3)
    cursor := lua_cursor(L, 4)
    tint := lua_next_colour(&cursor, WHITE)
    normal := lua_next_vector3(&cursor, {0.0, 1.0, 0.0})

    draw_texture_triangle_3d(handle, vertices, uvs, tint, normal)
    return 0
}

@(private = "file")
lua_texture_draw_polygon_3d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    vertices := lua_argument_vector3_slice(L, 2, context.temp_allocator)
    uvs := lua_argument_vector2_slice(L, 3, context.temp_allocator)
    if len(vertices) < 3 || len(uvs) < len(vertices) {
        return 0
    }

    cursor := lua_cursor(L, 4)
    tint := lua_next_colour(&cursor, WHITE)
    normal := lua_next_vector3(&cursor, {0.0, 1.0, 0.0})

    draw_texture_polygon_3d(handle, vertices, uvs, tint, normal)
    return 0
}

@(private = "file")
lua_texture_draw_cube :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    position := lua_next_vector3(&cursor)
    width := lua_next_float(&cursor, 1.0)
    height := lua_next_float(&cursor, 1.0)
    length := lua_next_float(&cursor, 1.0)
    tint := lua_next_colour(&cursor, WHITE)
    uv_scale := lua_next_vector2(&cursor, {1.0, 1.0})

    draw_texture_cube(handle, position, width, height, length, tint, uv_scale)
    return 0
}

@(private = "file")
lua_texture_draw_plane :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, valid := lua_opt_texture_handle(L, 1)
    if !valid {
        return 0
    }

    cursor := lua_cursor(L, 2)
    centre := lua_next_vector3(&cursor)
    size := lua_next_vector2(&cursor, {10.0, 10.0})
    tint := lua_next_colour(&cursor, WHITE)
    uv_scale := lua_next_vector2(&cursor, {1.0, 1.0})

    draw_texture_plane(handle, centre, size, tint, uv_scale)
    return 0
}

@(private = "file")
lua_texture_batch_begin :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, valid := lua_opt_texture_handle(L, 1); valid {
        texture_batch_begin(handle)
    }

    return 0
}

@(private = "file")
lua_texture_batch_quad :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    vertices, vertices_valid := lua_argument_quad_vertices_2d(L, 1)
    if !vertices_valid {
        return 0
    }

    uvs := lua_argument_quad_uvs(L, 2)
    tint := lua_argument_colour(L, 3, WHITE)

    texture_batch_quad(vertices, uvs, tint)
    return 0
}

@(private = "file")
lua_texture_batch_quad_3d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    vertices, vertices_valid := lua_argument_quad_vertices_3d(L, 1)
    if !vertices_valid {
        return 0
    }

    uvs := lua_argument_quad_uvs(L, 2)
    cursor := lua_cursor(L, 3)
    tint := lua_next_colour(&cursor, WHITE)
    normal := lua_next_vector3(&cursor, {0.0, 1.0, 0.0})

    texture_batch_quad_3d(vertices, uvs, tint, normal)
    return 0
}

@(private = "file")
lua_texture_batch_triangle_3d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    vertices, vertices_valid := lua_argument_triangle_vertices_3d(L, 1)
    if !vertices_valid {
        return 0
    }

    uvs := lua_argument_triangle_uvs(L, 2)
    cursor := lua_cursor(L, 3)
    tint := lua_next_colour(&cursor, WHITE)
    normal := lua_next_vector3(&cursor, {0.0, 1.0, 0.0})

    texture_batch_triangle_3d(vertices, uvs, tint, normal)
    return 0
}

@(private = "file")
lua_texture_batch_polygon_3d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    vertices := lua_argument_vector3_slice(L, 1, context.temp_allocator)
    uvs := lua_argument_vector2_slice(L, 2, context.temp_allocator)
    if len(vertices) < 3 || len(uvs) < len(vertices) {
        return 0
    }

    cursor := lua_cursor(L, 3)
    tint := lua_next_colour(&cursor, WHITE)
    normal := lua_next_vector3(&cursor, {0.0, 1.0, 0.0})

    texture_batch_polygon_3d(vertices, uvs, tint, normal)
    return 0
}

@(private = "file")
lua_texture_batch_end :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    texture_batch_end()

    return 0
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
TEXTURE_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_texture_is_valid},
    {"get_size", lua_texture_get_size},
    {"get_dimensions", lua_texture_get_dimensions},
    {"get_filter", lua_texture_get_filter},
    {"get_wrap", lua_texture_get_wrap},
    {"has_mipmaps", lua_texture_has_mipmaps},
    {"update_pixels", lua_texture_update_pixels},
    {"set_filter", lua_texture_set_filter},
    {"set_wrap", lua_texture_set_wrap},
    {"generate_mipmaps", lua_texture_generate_mipmaps},
    {"unregister", lua_texture_unregister},
    {"draw", lua_texture_draw},
    {"draw_rect", lua_texture_draw_rect},
    {"draw_tiled", lua_texture_draw_tiled},
    {"draw_nslice", lua_texture_draw_nslice},
    {"draw_quad", lua_texture_draw_quad},
    {"draw_quad_3d", lua_texture_draw_quad_3d},
    {"draw_triangle_3d", lua_texture_draw_triangle_3d},
    {"draw_polygon_3d", lua_texture_draw_polygon_3d},
    {"draw_cube", lua_texture_draw_cube},
    {"draw_plane", lua_texture_draw_plane},
    {"batch_begin", lua_texture_batch_begin},
}

@(private = "file")
MODULE_TEXTURE_FUNCTIONS := [?]Lua_Function {
    {"get", lua_texture_get},
    {"get_default", lua_texture_get_default},
    {"is_valid", lua_texture_is_valid},
    {"get_size", lua_texture_get_size},
    {"get_dimensions", lua_texture_get_dimensions},
    {"get_filter", lua_texture_get_filter},
    {"get_wrap", lua_texture_get_wrap},
    {"has_mipmaps", lua_texture_has_mipmaps},
    {"create_blank", lua_texture_create_blank},
    {"create_from_pixels", lua_texture_create_from_pixels},
    {"create_from_bytes", lua_texture_create_from_bytes},
    {"update_pixels", lua_texture_update_pixels},
    {"set_filter", lua_texture_set_filter},
    {"set_wrap", lua_texture_set_wrap},
    {"generate_mipmaps", lua_texture_generate_mipmaps},
    {"unregister", lua_texture_unregister},
    {"draw", lua_texture_draw},
    {"draw_rect", lua_texture_draw_rect},
    {"draw_tiled", lua_texture_draw_tiled},
    {"draw_nslice", lua_texture_draw_nslice},
    {"draw_quad", lua_texture_draw_quad},
    {"draw_quad_3d", lua_texture_draw_quad_3d},
    {"draw_triangle_3d", lua_texture_draw_triangle_3d},
    {"draw_polygon_3d", lua_texture_draw_polygon_3d},
    {"draw_cube", lua_texture_draw_cube},
    {"draw_plane", lua_texture_draw_plane},
    {"batch_begin", lua_texture_batch_begin},
    {"batch_quad", lua_texture_batch_quad},
    {"batch_quad_3d", lua_texture_batch_quad_3d},
    {"batch_triangle_3d", lua_texture_batch_triangle_3d},
    {"batch_polygon_3d", lua_texture_batch_polygon_3d},
    {"batch_end", lua_texture_batch_end},
}

@(private = "file")
module_texture := Lua_Module{"slate.texture", MODULE_TEXTURE_FUNCTIONS[:]}

@(private)
script_register_module_texture :: proc() {
    script_register_handle_metatable(TEXTURE_METATABLE, TEXTURE_HANDLE_METHODS[:])
    script_register_module(&module_texture)
}
