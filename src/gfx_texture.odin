package slate

import img "core:image"
import _ "core:image/png"
import _ "core:image/qoi"
import "core:math"
import "core:mem"
import "core:path/filepath"
import "core:slice"

import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

import "log"

// =============================================================================
// Constants
// =============================================================================

DEFAULT_TEXTURE_RESOURCE_ID :: ENGINE_NAMESPACE + ":default_texture"

// =============================================================================
// Types & Handles
// =============================================================================

Texture_Filter :: enum {
    Point,
    Bilinear,
    Trilinear,
    Anisotropic_4x,
    Anisotropic_8x,
    Anisotropic_16x,
}

Texture_Wrap :: enum i32 {
    Repeat        = i32(rl.TextureWrap.REPEAT),
    Clamp         = i32(rl.TextureWrap.CLAMP),
    Mirror_Repeat = i32(rl.TextureWrap.MIRROR_REPEAT),
    Mirror_Clamp  = i32(rl.TextureWrap.MIRROR_CLAMP),
}

@(private)
Texture :: struct {
    texture:      rl.Texture2D,
    width:        int,
    height:       int,
    filter:       Texture_Filter,
    wrap:         Texture_Wrap,
    has_mipmaps:  bool,
    owns_texture: bool,
}

Image_Data :: struct {
    width:  int,
    height: int,
    pixels: []u8,
}

Texture_Handle :: Handle(Texture)

// =============================================================================
// State
// =============================================================================

@(private = "file")
_texture_manager: struct {
    is_initialised:   bool,
    registry:         Registry(Texture),
    default_texture:  Texture_Handle,
    batch_texture:    Texture_Handle,
    batch_texture_id: u32,
    is_batching:      bool,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
TEXTURE_SUBSYSTEM :: Subsystem {
    label      = "Textures",
    init       = textures_init,
    register   = textures_register,
    fixed_step = nil,
    step       = nil,
    shutdown   = textures_shutdown,
}

@(private = "file")
textures_init :: proc() -> bool {
    if _texture_manager.is_initialised {
        return true
    }

    registry_init(&_texture_manager.registry, texture_destroy_entry)
    _texture_manager.is_batching = false
    _texture_manager.batch_texture_id = 0
    _texture_manager.is_initialised = true

    _texture_manager.default_texture = texture_create_from_bytes(DEFAULT_TEXTURE_RESOURCE_ID, DEFAULT_SPRITE_BYTES, ".png", .Point, .Clamp, mipmaps = false)

    return true
}

@(private = "file")
textures_register :: proc() {
    register_asset_loader("textures", DEFAULT_JSON_PIPELINE_FORMAT, texture_loader, "Textures")
}

@(private = "file")
textures_shutdown :: proc() {
    if !_texture_manager.is_initialised {
        return
    }

    texture_batch_end()
    registry_destroy(&_texture_manager.registry)
    _texture_manager.is_initialised = false
}

@(private = "file")
texture_destroy_entry :: proc(entry: ^Texture) {
    if entry == nil {
        return
    }

    if entry.owns_texture && rl.IsTextureValid(entry.texture) {
        rl.UnloadTexture(entry.texture)
    }

    entry.texture = {}
}

// =============================================================================
// Public Handle Retrieval & Inspection
// =============================================================================

get_default_texture_handle :: #force_inline proc() -> Texture_Handle {
    return _texture_manager.default_texture
}

get_texture_handle :: #force_inline proc(resource_id: string) -> (Texture_Handle, bool) #optional_ok {
    return registry_get_handle(&_texture_manager.registry, resource_id)
}

texture_is_valid :: #force_inline proc(handle: Texture_Handle) -> bool {
    _, exists := registry_get(&_texture_manager.registry, handle)

    return exists
}

texture_get_size :: #force_inline proc(handle: Texture_Handle) -> (width: f32, height: f32) {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists {
        return f32(entry.width), f32(entry.height)
    }

    return 0.0, 0.0
}

texture_get_dimensions :: #force_inline proc(handle: Texture_Handle) -> (width: int, height: int) {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists {
        return entry.width, entry.height
    }

    return 0, 0
}

texture_get_filter :: #force_inline proc(handle: Texture_Handle) -> Texture_Filter {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists {
        return entry.filter
    }

    return .Point
}

texture_get_wrap :: #force_inline proc(handle: Texture_Handle) -> Texture_Wrap {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists {
        return entry.wrap
    }

    return .Clamp
}

texture_has_mipmaps :: #force_inline proc(handle: Texture_Handle) -> bool {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists {
        return entry.has_mipmaps
    }

    return false
}

@(private)
texture_get_raylib_texture :: #force_inline proc(handle: Texture_Handle) -> (raylib_texture: rl.Texture2D, exists: bool) {
    if entry, found := registry_get(&_texture_manager.registry, handle); found && rl.IsTextureValid(entry.texture) {
        return entry.texture, true
    }

    return {}, false
}

// =============================================================================
// Runtime Creation, Mutation & Unregistration
// =============================================================================

texture_create_blank :: proc(resource_id: string, width, height: int, colour: Colour = WHITE, filter: Texture_Filter = .Point, wrap: Texture_Wrap = .Clamp) -> Texture_Handle {
    if !_texture_manager.is_initialised || width <= 0 || height <= 0 {
        log.errorf("Invalid dimensions (%dx%d) for texture '%s'", width, height, resource_id)
        return {}
    }

    raylib_image := rl.GenImageColor(i32(width), i32(height), colour)
    if !rl.IsImageValid(raylib_image) {
        log.errorf("Failed to generate blank image for '%s'", resource_id)
        return {}
    }
    defer rl.UnloadImage(raylib_image)

    return register_texture_from_raylib_image(resource_id, &raylib_image, filter, wrap, mipmaps = filter >= .Trilinear)
}

texture_create_from_pixels :: proc(resource_id: string, width, height: int, pixels: []u8, filter: Texture_Filter = .Point, wrap: Texture_Wrap = .Clamp, mipmaps: bool = false) -> Texture_Handle {
    if !_texture_manager.is_initialised || width <= 0 || height <= 0 {
        log.errorf("Invalid dimensions (%dx%d) for texture '%s'", width, height, resource_id)
        return {}
    }

    expected_bytes := width * height * 4
    if len(pixels) < expected_bytes {
        log.errorf("Pixel buffer too small for texture '%s' (%d bytes, expected %d)", resource_id, len(pixels), expected_bytes)
        return {}
    }

    raylib_image := rl.Image {
        data    = raw_data(pixels),
        width   = i32(width),
        height  = i32(height),
        mipmaps = 1,
        format  = .UNCOMPRESSED_R8G8B8A8,
    }

    return register_texture_from_raylib_image(resource_id, &raylib_image, filter, wrap, mipmaps || filter >= .Trilinear)
}

texture_create_from_bytes :: proc(resource_id: string, raw_bytes: []u8, file_extension: string = "", filter: Texture_Filter = .Point, wrap: Texture_Wrap = .Clamp, mipmaps: bool = false) -> Texture_Handle {
    if !_texture_manager.is_initialised || len(raw_bytes) == 0 {
        return {}
    }

    width, height, rgba_pixels, decoded_success := decode_image_bytes_to_rgba(raw_bytes, file_extension, context.temp_allocator)
    if !decoded_success {
        log.errorf("Failed to decode image bytes for texture '%s'", resource_id)
        return {}
    }

    return texture_create_from_pixels(resource_id, width, height, rgba_pixels, filter, wrap, mipmaps)
}

texture_update_pixels :: proc(handle: Texture_Handle, pixels: []u8, region: Maybe(Rectangle) = nil) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    if target_region, has_region := region.?; has_region {
        region_width := int(target_region.width)
        region_height := int(target_region.height)
        if region_width <= 0 || region_height <= 0 || len(pixels) < region_width * region_height * 4 {
            return
        }

        rl.UpdateTextureRec(entry.texture, target_region, raw_data(pixels))
    } else {
        if len(pixels) < entry.width * entry.height * 4 {
            return
        }

        rl.UpdateTexture(entry.texture, raw_data(pixels))
    }

    if entry.has_mipmaps {
        rl.GenTextureMipmaps(&entry.texture)
    }
}

texture_set_filter :: proc(handle: Texture_Handle, filter: Texture_Filter) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    if filter >= .Trilinear && !entry.has_mipmaps {
        rl.GenTextureMipmaps(&entry.texture)
        entry.has_mipmaps = entry.texture.mipmaps > 1
    }

    entry.filter = filter
    rl.SetTextureFilter(entry.texture, to_raylib_texture_filter(filter, entry.has_mipmaps))
}

texture_set_wrap :: proc(handle: Texture_Handle, wrap: Texture_Wrap) {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists && rl.IsTextureValid(entry.texture) {
        entry.wrap = wrap
        rl.SetTextureWrap(entry.texture, rl.TextureWrap(wrap))
    }
}

texture_generate_mipmaps :: proc(handle: Texture_Handle) {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists && rl.IsTextureValid(entry.texture) {
        rl.GenTextureMipmaps(&entry.texture)
        entry.has_mipmaps = entry.texture.mipmaps > 1
        rl.SetTextureFilter(entry.texture, to_raylib_texture_filter(entry.filter, entry.has_mipmaps))
    }
}

unregister_texture_by_handle :: proc(handle: Texture_Handle) -> bool {
    if !_texture_manager.is_initialised {
        return false
    }

    return registry_remove(&_texture_manager.registry, handle)
}

unregister_texture_by_resource_id :: proc(resource_id: string) -> bool {
    if !_texture_manager.is_initialised {
        return false
    }

    return registry_remove(&_texture_manager.registry, resource_hash(resource_id))
}

unregister_texture :: proc {
    unregister_texture_by_handle,
    unregister_texture_by_resource_id,
}

@(private)
texture_create_icon_from_bytes :: proc(resource_id: string, raw_bytes: []u8, maximum_dimension: int) -> (Texture_Handle, bool) {
    if !_texture_manager.is_initialised || len(raw_bytes) == 0 {
        return _texture_manager.default_texture, false
    }

    width, height, rgba_pixels, decoded_success := decode_image_bytes_to_rgba(raw_bytes, ".png", context.temp_allocator)
    if !decoded_success {
        return _texture_manager.default_texture, false
    }

    if maximum_dimension > 0 && (width > maximum_dimension || height > maximum_dimension) {
        log.warnf("Icon '%s' is %dx%d (max allowed is %dx%d)", resource_id, width, height, maximum_dimension, maximum_dimension)
        return _texture_manager.default_texture, false
    }

    handle := texture_create_from_pixels(resource_id, width, height, rgba_pixels, .Point, .Clamp, mipmaps = false)
    if !texture_is_valid(handle) {
        return _texture_manager.default_texture, false
    }

    return handle, true
}

// =============================================================================
// Public 2D Drawing
// =============================================================================

draw_texture :: #force_inline proc(handle: Texture_Handle, position: Vector2, scale: Vector2 = {1.0, 1.0}, rotation: f32 = 0.0, origin: Origin = {0.0, 0.0}, tint: Colour = WHITE) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    source := Rectangle{0.0, 0.0, f32(entry.width), f32(entry.height)}
    destination := Rectangle{position.x, position.y, f32(entry.width) * scale.x, f32(entry.height) * scale.y}
    scaled_origin := origin * scale

    rl.DrawTexturePro(entry.texture, source, destination, scaled_origin, rotation, tint)
}

draw_texture_rect :: #force_inline proc(handle: Texture_Handle, destination: Rectangle, source: Maybe(Rectangle) = nil, origin: Origin = {0.0, 0.0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    resolved_source := source.? or_else Rectangle{0.0, 0.0, f32(entry.width), f32(entry.height)}
    rl.DrawTexturePro(entry.texture, resolved_source, destination, origin, rotation, tint)
}

draw_texture_tiled :: proc(handle: Texture_Handle, destination: Rectangle, source: Maybe(Rectangle) = nil, offset: Vector2 = {0.0, 0.0}, scale: Vector2 = {1.0, 1.0}, rotation: f32 = 0.0, origin: Origin = {0.0, 0.0}, tint: Colour = WHITE) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) || destination.width <= 0.0 || destination.height <= 0.0 || scale.x <= 0.0 || scale.y <= 0.0 {
        return
    }

    resolved_source := source.? or_else Rectangle{0.0, 0.0, f32(entry.width), f32(entry.height)}
    if resolved_source.width <= 0.0 || resolved_source.height <= 0.0 {
        return
    }

    // Fast path: non-rotated, full-texture repeat uses a single UV-wrapped quad
    if rotation == 0.0 && entry.wrap == .Repeat && source == nil {
        texture_width := f32(entry.width)
        texture_height := f32(entry.height)

        u0 := offset.x / texture_width
        v0 := offset.y / texture_height
        u1 := u0 + destination.width / (texture_width * scale.x)
        v1 := v0 + destination.height / (texture_height * scale.y)

        draw_x := destination.x - origin.x
        draw_y := destination.y - origin.y

        vertices := [4]Vector2{{draw_x, draw_y}, {draw_x, draw_y + destination.height}, {draw_x + destination.width, draw_y + destination.height}, {draw_x + destination.width, draw_y}}
        uvs := [4]Vector2{{u0, v0}, {u0, v1}, {u1, v1}, {u1, v0}}

        emit_textured_quad_2d(entry.texture.id, vertices, uvs, tint)
        rlgl.SetTexture(0)
        return
    }

    draw_texture_tiled_grid(entry, resolved_source, destination, offset, scale, rotation, origin, tint)
}

draw_texture_nslice :: #force_inline proc(handle: Texture_Handle, destination: Rectangle, nslice: NSlice_Info, source: Maybe(Rectangle) = nil, origin: Origin = {0.0, 0.0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    resolved_source := source.? or_else Rectangle{0.0, 0.0, f32(entry.width), f32(entry.height)}

    raylib_patch_info := rl.NPatchInfo {
        source = resolved_source,
        left   = i32(nslice.left),
        top    = i32(nslice.top),
        right  = i32(nslice.right),
        bottom = i32(nslice.bottom),
        layout = rl.NPatchLayout(nslice.layout),
    }

    rl.DrawTextureNPatch(entry.texture, raylib_patch_info, destination, origin, rotation, tint)
}

draw_texture_quad :: #force_inline proc(handle: Texture_Handle, vertices: [4]Vector2, uvs: [4]Vector2, tint: Colour = WHITE) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    emit_textured_quad_2d(entry.texture.id, vertices, uvs, tint)
    rlgl.SetTexture(0)
}

// =============================================================================
// Public 3D Drawing
// =============================================================================

draw_texture_quad_3d :: #force_inline proc(handle: Texture_Handle, vertices: [4]Vector3, uvs: [4]Vector2, tint: Colour = WHITE, normal: Vector3 = {0.0, 1.0, 0.0}) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    emit_textured_quad_3d(entry.texture.id, vertices, uvs, tint, normal)
    rlgl.SetTexture(0)
}

draw_texture_triangle_3d :: #force_inline proc(handle: Texture_Handle, vertices: [3]Vector3, uvs: [3]Vector2, tint: Colour = WHITE, normal: Vector3 = {0.0, 1.0, 0.0}) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    emit_textured_triangle_3d(entry.texture.id, vertices, uvs, tint, normal)
    rlgl.SetTexture(0)
}

draw_texture_polygon_3d :: proc(handle: Texture_Handle, vertices: []Vector3, uvs: []Vector2, tint: Colour = WHITE, normal: Vector3 = {0.0, 1.0, 0.0}) {
    if len(vertices) < 3 || len(uvs) < len(vertices) {
        return
    }

    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    emit_textured_polygon_3d(entry.texture.id, vertices, uvs, tint, normal)
    rlgl.SetTexture(0)
}

draw_texture_cube :: proc(handle: Texture_Handle, position: Vector3, width: f32 = 1.0, height: f32 = 1.0, length: f32 = 1.0, tint: Colour = WHITE, uv_scale: Vector2 = {1.0, 1.0}) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    half_width := width * 0.5
    half_height := height * 0.5
    half_length := length * 0.5

    x0 := position.x - half_width
    x1 := position.x + half_width
    y0 := position.y - half_height
    y1 := position.y + half_height
    z0 := position.z - half_length
    z1 := position.z + half_length

    u1 := uv_scale.x
    v1 := uv_scale.y

    rlgl.SetTexture(entry.texture.id)
    // FIXME: CheckRenderBatchLimit returns bool
    // Changed pending upstream to Odin: https://github.com/odin-lang/Odin/pull/8916
    if rlgl.CheckRenderBatchLimit(24) == 1 {
        rlgl.SetTexture(entry.texture.id)
    }

    rlgl.Begin(rlgl.QUADS)
    rlgl.Color4ub(tint.r, tint.g, tint.b, tint.a)

    // Front face (+Z)
    rlgl.Normal3f(0.0, 0.0, 1.0)
    rlgl.TexCoord2f(0.0, v1); rlgl.Vertex3f(x0, y0, z1)
    rlgl.TexCoord2f(u1, v1); rlgl.Vertex3f(x1, y0, z1)
    rlgl.TexCoord2f(u1, 0.0); rlgl.Vertex3f(x1, y1, z1)
    rlgl.TexCoord2f(0.0, 0.0); rlgl.Vertex3f(x0, y1, z1)

    // Back face (-Z)
    rlgl.Normal3f(0.0, 0.0, -1.0)
    rlgl.TexCoord2f(0.0, v1); rlgl.Vertex3f(x1, y0, z0)
    rlgl.TexCoord2f(u1, v1); rlgl.Vertex3f(x0, y0, z0)
    rlgl.TexCoord2f(u1, 0.0); rlgl.Vertex3f(x0, y1, z0)
    rlgl.TexCoord2f(0.0, 0.0); rlgl.Vertex3f(x1, y1, z0)

    // Top face (+Y)
    rlgl.Normal3f(0.0, 1.0, 0.0)
    rlgl.TexCoord2f(0.0, 0.0); rlgl.Vertex3f(x0, y1, z0)
    rlgl.TexCoord2f(0.0, v1); rlgl.Vertex3f(x0, y1, z1)
    rlgl.TexCoord2f(u1, v1); rlgl.Vertex3f(x1, y1, z1)
    rlgl.TexCoord2f(u1, 0.0); rlgl.Vertex3f(x1, y1, z0)

    // Bottom face (-Y)
    rlgl.Normal3f(0.0, -1.0, 0.0)
    rlgl.TexCoord2f(0.0, 0.0); rlgl.Vertex3f(x0, y0, z1)
    rlgl.TexCoord2f(0.0, v1); rlgl.Vertex3f(x0, y0, z0)
    rlgl.TexCoord2f(u1, v1); rlgl.Vertex3f(x1, y0, z0)
    rlgl.TexCoord2f(u1, 0.0); rlgl.Vertex3f(x1, y0, z1)

    // Right face (+X)
    rlgl.Normal3f(1.0, 0.0, 0.0)
    rlgl.TexCoord2f(0.0, v1); rlgl.Vertex3f(x1, y0, z1)
    rlgl.TexCoord2f(u1, v1); rlgl.Vertex3f(x1, y0, z0)
    rlgl.TexCoord2f(u1, 0.0); rlgl.Vertex3f(x1, y1, z0)
    rlgl.TexCoord2f(0.0, 0.0); rlgl.Vertex3f(x1, y1, z1)

    // Left face (-X)
    rlgl.Normal3f(-1.0, 0.0, 0.0)
    rlgl.TexCoord2f(0.0, v1); rlgl.Vertex3f(x0, y0, z0)
    rlgl.TexCoord2f(u1, v1); rlgl.Vertex3f(x0, y0, z1)
    rlgl.TexCoord2f(u1, 0.0); rlgl.Vertex3f(x0, y1, z1)
    rlgl.TexCoord2f(0.0, 0.0); rlgl.Vertex3f(x0, y1, z0)

    rlgl.End()
    rlgl.SetTexture(0)
}

draw_texture_plane :: proc(handle: Texture_Handle, centre: Vector3, size: Vector2 = {10.0, 10.0}, tint: Colour = WHITE, uv_scale: Vector2 = {1.0, 1.0}) {
    half_width := size.x * 0.5
    half_length := size.y * 0.5

    vertices := [4]Vector3 {
        {centre.x - half_width, centre.y, centre.z - half_length},
        {centre.x - half_width, centre.y, centre.z + half_length},
        {centre.x + half_width, centre.y, centre.z + half_length},
        {centre.x + half_width, centre.y, centre.z - half_length},
    }
    uvs := [4]Vector2{{0.0, 0.0}, {0.0, uv_scale.y}, {uv_scale.x, uv_scale.y}, {uv_scale.x, 0.0}}

    draw_texture_quad_3d(handle, vertices, uvs, tint, {0.0, 1.0, 0.0})
}

// =============================================================================
// Texture Batching (2D & 3D)
// =============================================================================

texture_batch_begin :: proc(handle: Texture_Handle) {
    if _texture_manager.is_batching {
        texture_batch_end()
    }

    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || !rl.IsTextureValid(entry.texture) {
        return
    }

    _texture_manager.batch_texture = handle
    _texture_manager.batch_texture_id = entry.texture.id
    _texture_manager.is_batching = true
    rlgl.SetTexture(entry.texture.id)
}

texture_batch_quad :: #force_inline proc(vertices: [4]Vector2, uvs: [4]Vector2, tint: Colour = WHITE) {
    if !_texture_manager.is_batching {
        return
    }

    emit_textured_quad_2d(_texture_manager.batch_texture_id, vertices, uvs, tint)
}

texture_batch_quad_3d :: #force_inline proc(vertices: [4]Vector3, uvs: [4]Vector2, tint: Colour = WHITE, normal: Vector3 = {0.0, 1.0, 0.0}) {
    if !_texture_manager.is_batching {
        return
    }

    emit_textured_quad_3d(_texture_manager.batch_texture_id, vertices, uvs, tint, normal)
}

texture_batch_triangle_3d :: #force_inline proc(vertices: [3]Vector3, uvs: [3]Vector2, tint: Colour = WHITE, normal: Vector3 = {0.0, 1.0, 0.0}) {
    if !_texture_manager.is_batching {
        return
    }

    emit_textured_triangle_3d(_texture_manager.batch_texture_id, vertices, uvs, tint, normal)
}

texture_batch_polygon_3d :: proc(vertices: []Vector3, uvs: []Vector2, tint: Colour = WHITE, normal: Vector3 = {0.0, 1.0, 0.0}) {
    if !_texture_manager.is_batching || len(vertices) < 3 || len(uvs) < len(vertices) {
        return
    }

    emit_textured_polygon_3d(_texture_manager.batch_texture_id, vertices, uvs, tint, normal)
}

texture_batch_end :: proc() {
    if !_texture_manager.is_batching {
        return
    }

    rlgl.SetTexture(0)
    _texture_manager.batch_texture = {}
    _texture_manager.batch_texture_id = 0
    _texture_manager.is_batching = false
}

// =============================================================================
// Pipeline Asset Loader
// =============================================================================

@(private = "file")
texture_loader :: proc(files: []VFS_File) {
    Texture_JSON :: struct {
        file:    string,
        name:    Maybe(string),
        filter:  Maybe(string),
        wrap:    Maybe(string),
        mipmaps: bool,
    }

    Staged_Texture_Entry :: struct {
        identifier: string,
        image_id:   string,
        filter:     Texture_Filter,
        wrap:       Texture_Wrap,
        mipmaps:    bool,
    }

    staged_textures := make(map[Resource_Hash]Staged_Texture_Entry, len(files), context.temp_allocator)
    staged_order := make([dynamic]Resource_Hash, 0, len(files), context.temp_allocator)
    image_buffer: [512]u8
    identifier_buffer: [512]u8
    enum_buffer: [32]u8

    // Pass 1: Parse JSON definitions and deduplicate overrides before decoding/uploading
    for file in files {
        raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            log.errorf("Failed to read file '%s'", vfs_file_identifier(file))
            continue
        }

        data: Texture_JSON
        if !vfs_unmarshal_json(raw_bytes, &data) {
            log.errorf("Failed to parse JSON for '%s'", vfs_file_identifier(file))
            continue
        }

        if len(data.file) == 0 {
            log.errorf("Texture definition '%s' must specify a 'file'", vfs_file_identifier(file))
            continue
        }

        image_resource_id, image_found := vfs_resolve_file_id(file, data.file, &image_buffer, .Files)
        if !image_found {
            log.errorf("Image '%s' not found for texture '%s'", image_resource_id, vfs_file_identifier(file))
            continue
        }

        filter := parse_texture_filter(data.filter, &enum_buffer)
        wrap := parse_texture_wrap(data.wrap, &enum_buffer)
        use_mipmaps := data.mipmaps || filter >= .Trilinear

        texture_identifier := vfs_build_asset_id(file, data.name, &identifier_buffer)
        texture_hash := register_resource_id(texture_identifier)
        persisted_identifier, _ := get_resource_id(texture_hash)
        persisted_image_hash := register_resource_id(image_resource_id)
        persisted_image_id, _ := get_resource_id(persisted_image_hash)

        if texture_hash not_in staged_textures {
            append(&staged_order, texture_hash)
        }

        staged_textures[texture_hash] = Staged_Texture_Entry {
            identifier = persisted_identifier,
            image_id   = persisted_image_id,
            filter     = filter,
            wrap       = wrap,
            mipmaps    = use_mipmaps,
        }
    }

    // Pass 2: Read winning image files and upload standalone textures
    for texture_hash in staged_order {
        entry := staged_textures[texture_hash]
        image_bytes, image_read_success := vfs_read_bytes(entry.image_id, .Files, context.temp_allocator)
        if !image_read_success || len(image_bytes) == 0 {
            log.errorf("Failed to read image file '%s' for texture '%s'", entry.image_id, entry.identifier)
            continue
        }

        extension := filepath.ext(entry.image_id)
        texture_create_from_bytes(entry.identifier, image_bytes, extension, entry.filter, entry.wrap, entry.mipmaps)
    }
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
decode_image_bytes_to_rgba :: proc(raw_bytes: []u8, file_extension: string, allocator := context.temp_allocator) -> (width: int, height: int, rgba_pixels: []u8, success: bool) {
    options := img.Options{.alpha_add_if_missing}
    decoded, decode_error := img.load_from_bytes(raw_bytes, options)
    if decode_error == nil {
        defer img.destroy(decoded)
        pixels := bytes_from_image(decoded, allocator)
        if len(pixels) > 0 {
            return decoded.width, decoded.height, pixels, true
        }
    }

    if len(file_extension) > 0 {
        extension_buffer: [16]u8
        extension_cstring := buffer_write_cstring_lower(&extension_buffer, file_extension)
        raylib_image := rl.LoadImageFromMemory(extension_cstring, raw_data(raw_bytes), i32(len(raw_bytes)))
        if rl.IsImageValid(raylib_image) {
            defer rl.UnloadImage(raylib_image)
            if raylib_image.format != .UNCOMPRESSED_R8G8B8A8 {
                rl.ImageFormat(&raylib_image, .UNCOMPRESSED_R8G8B8A8)
            }

            byte_count := int(raylib_image.width) * int(raylib_image.height) * 4
            if byte_count > 0 && raylib_image.data != nil {
                copied := slice.clone(slice.bytes_from_ptr(raylib_image.data, byte_count), allocator)
                return int(raylib_image.width), int(raylib_image.height), copied, true
            }
        }
    }

    return 0, 0, nil, false
}

@(private = "file")
to_raylib_texture_filter :: #force_inline proc(filter: Texture_Filter, has_mipmaps: bool) -> rl.TextureFilter {
    switch filter {
    case .Point:
        return .POINT
    case .Bilinear:
        return .BILINEAR
    case .Trilinear:
        return has_mipmaps ? .TRILINEAR : .BILINEAR
    case .Anisotropic_4x:
        return .ANISOTROPIC_4X
    case .Anisotropic_8x:
        return .ANISOTROPIC_8X
    case .Anisotropic_16x:
        return .ANISOTROPIC_16X
    }

    return .POINT
}

@(private)
parse_texture_filter :: proc(value: Maybe(string), buffer: ^[32]u8) -> Texture_Filter {
    raw_value, has_value := value.?
    if !has_value || len(raw_value) == 0 || len(raw_value) > len(buffer) {
        return .Point
    }

    switch buffer_write_string_lower(buffer, raw_value) {
    case "anisotropic_16x":
        return .Anisotropic_16x
    case "anisotropic_8x":
        return .Anisotropic_8x
    case "anisotropic_4x", "anisotropic":
        return .Anisotropic_4x
    case "trilinear":
        return .Trilinear
    case "bilinear", "linear":
        return .Bilinear
    case "point", "nearest":
        return .Point
    }

    return .Point
}

@(private)
parse_texture_wrap :: proc(value: Maybe(string), buffer: ^[32]u8) -> Texture_Wrap {
    raw_value, has_value := value.?
    if !has_value || len(raw_value) == 0 || len(raw_value) > len(buffer) {
        return .Clamp
    }

    switch buffer_write_string_lower(buffer, raw_value) {
    case "repeat", "wrap":
        return .Repeat
    case "clamp":
        return .Clamp
    case "mirror_repeat":
        return .Mirror_Repeat
    case "mirror_clamp":
        return .Mirror_Clamp
    }

    return .Clamp
}

@(private = "file")
register_texture_from_raylib_image :: proc(resource_id: string, raylib_image: ^rl.Image, filter: Texture_Filter, wrap: Texture_Wrap, mipmaps: bool) -> Texture_Handle {
    raylib_texture := rl.LoadTextureFromImage(raylib_image^)
    if !rl.IsTextureValid(raylib_texture) {
        log.errorf("Raylib failed to upload texture '%s'", resource_id)
        return {}
    }

    has_mipmaps := false
    if mipmaps || filter >= .Trilinear {
        rl.GenTextureMipmaps(&raylib_texture)
        has_mipmaps = raylib_texture.mipmaps > 1
    }

    rl.SetTextureFilter(raylib_texture, to_raylib_texture_filter(filter, has_mipmaps))
    rl.SetTextureWrap(raylib_texture, rl.TextureWrap(wrap))

    entry := Texture {
        texture      = raylib_texture,
        width        = int(raylib_texture.width),
        height       = int(raylib_texture.height),
        filter       = filter,
        wrap         = wrap,
        has_mipmaps  = has_mipmaps,
        owns_texture = true,
    }

    texture_hash := register_resource_id(resource_id)
    return registry_register(&_texture_manager.registry, texture_hash, entry)
}

@(private = "file")
draw_texture_tiled_grid :: proc(entry: ^Texture, source: Rectangle, destination: Rectangle, offset: Vector2, scale: Vector2, rotation: f32, origin: Origin, tint: Colour) {
    wrap_offset_x := math.mod(math.mod(offset.x, source.width) + source.width, source.width)
    wrap_offset_y := math.mod(math.mod(offset.y, source.height) + source.height, source.height)

    local_y: f32 = 0.0
    source_offset_y := wrap_offset_y

    for local_y < destination.height {
        remaining_height := destination.height - local_y
        available_source_height := source.height - source_offset_y
        draw_height := min(remaining_height, available_source_height * scale.y)
        draw_source_height := draw_height / scale.y

        local_x: f32 = 0.0
        source_offset_x := wrap_offset_x

        for local_x < destination.width {
            remaining_width := destination.width - local_x
            available_source_width := source.width - source_offset_x
            draw_width := min(remaining_width, available_source_width * scale.x)
            draw_source_width := draw_width / scale.x

            tile_source := Rectangle {
                x      = source.x + source_offset_x,
                y      = source.y + source_offset_y,
                width  = draw_source_width,
                height = draw_source_height,
            }
            tile_destination := Rectangle {
                x      = destination.x,
                y      = destination.y,
                width  = draw_width,
                height = draw_height,
            }
            tile_origin := Origin{origin.x - local_x, origin.y - local_y}

            rl.DrawTexturePro(entry.texture, tile_source, tile_destination, tile_origin, rotation, tint)

            local_x += draw_width
            source_offset_x = 0.0
        }

        local_y += draw_height
        source_offset_y = 0.0
    }
}

@(private = "file")
emit_textured_quad_2d :: #force_inline proc(texture_id: u32, vertices: [4]Vector2, uvs: [4]Vector2, tint: Colour) {
    rlgl.SetTexture(texture_id)
    // FIXME: CheckRenderBatchLimit returns bool
    // Changed pending upstream to Odin: https://github.com/odin-lang/Odin/pull/8916
    if rlgl.CheckRenderBatchLimit(4) == 1 {
        rlgl.SetTexture(texture_id)
    }

    rlgl.Begin(rlgl.QUADS)
    rlgl.Color4ub(tint.r, tint.g, tint.b, tint.a)

    for vertex_index in 0 ..< 4 {
        rlgl.TexCoord2f(uvs[vertex_index].x, uvs[vertex_index].y)
        rlgl.Vertex2f(vertices[vertex_index].x, vertices[vertex_index].y)
    }

    rlgl.End()
}

@(private = "file")
emit_textured_quad_3d :: #force_inline proc(texture_id: u32, vertices: [4]Vector3, uvs: [4]Vector2, tint: Colour, normal: Vector3) {
    rlgl.SetTexture(texture_id)
    // FIXME: CheckRenderBatchLimit returns bool
    // Changed pending upstream to Odin: https://github.com/odin-lang/Odin/pull/8916
    if rlgl.CheckRenderBatchLimit(4) == 1 {
        rlgl.SetTexture(texture_id)
    }

    rlgl.Begin(rlgl.QUADS)
    rlgl.Color4ub(tint.r, tint.g, tint.b, tint.a)
    rlgl.Normal3f(normal.x, normal.y, normal.z)

    for vertex_index in 0 ..< 4 {
        rlgl.TexCoord2f(uvs[vertex_index].x, uvs[vertex_index].y)
        rlgl.Vertex3f(vertices[vertex_index].x, vertices[vertex_index].y, vertices[vertex_index].z)
    }

    rlgl.End()
}

@(private = "file")
emit_textured_triangle_3d :: #force_inline proc(texture_id: u32, vertices: [3]Vector3, uvs: [3]Vector2, tint: Colour, normal: Vector3) {
    rlgl.SetTexture(texture_id)
    // FIXME: CheckRenderBatchLimit returns bool
    // Changed pending upstream to Odin: https://github.com/odin-lang/Odin/pull/8916
    if rlgl.CheckRenderBatchLimit(3) == 1 {
        rlgl.SetTexture(texture_id)
    }

    rlgl.Begin(rlgl.TRIANGLES)
    rlgl.Color4ub(tint.r, tint.g, tint.b, tint.a)
    rlgl.Normal3f(normal.x, normal.y, normal.z)

    for vertex_index in 0 ..< 3 {
        rlgl.TexCoord2f(uvs[vertex_index].x, uvs[vertex_index].y)
        rlgl.Vertex3f(vertices[vertex_index].x, vertices[vertex_index].y, vertices[vertex_index].z)
    }

    rlgl.End()
}

@(private = "file")
emit_textured_polygon_3d :: proc(texture_id: u32, vertices: []Vector3, uvs: []Vector2, tint: Colour, normal: Vector3) {
    triangle_count := len(vertices) - 2
    vertex_count := i32(triangle_count * 3)

    rlgl.SetTexture(texture_id)
    // FIXME: CheckRenderBatchLimit returns bool
    // Changed pending upstream to Odin: https://github.com/odin-lang/Odin/pull/8916
    if rlgl.CheckRenderBatchLimit(vertex_count) == 1 {
        rlgl.SetTexture(texture_id)
    }

    rlgl.Begin(rlgl.TRIANGLES)
    rlgl.Color4ub(tint.r, tint.g, tint.b, tint.a)
    rlgl.Normal3f(normal.x, normal.y, normal.z)

    anchor_vertex := vertices[0]
    anchor_uv := uvs[0]

    for index in 1 ..< len(vertices) - 1 {
        vertex_b := vertices[index]
        uv_b := uvs[index]
        vertex_c := vertices[index + 1]
        uv_c := uvs[index + 1]

        rlgl.TexCoord2f(anchor_uv.x, anchor_uv.y)
        rlgl.Vertex3f(anchor_vertex.x, anchor_vertex.y, anchor_vertex.z)

        rlgl.TexCoord2f(uv_b.x, uv_b.y)
        rlgl.Vertex3f(vertex_b.x, vertex_b.y, vertex_b.z)

        rlgl.TexCoord2f(uv_c.x, uv_c.y)
        rlgl.Vertex3f(vertex_c.x, vertex_c.y, vertex_c.z)
    }

    rlgl.End()
}

@(private)
texture_register_external :: proc(resource_id: string, raylib_texture: rl.Texture2D, filter: Texture_Filter, wrap: Texture_Wrap, owns_texture: bool = false) -> Texture_Handle {
    if !_texture_manager.is_initialised || !rl.IsTextureValid(raylib_texture) {
        return {}
    }

    entry := Texture {
        texture      = raylib_texture,
        width        = int(raylib_texture.width),
        height       = int(raylib_texture.height),
        filter       = filter,
        wrap         = wrap,
        has_mipmaps  = raylib_texture.mipmaps > 1,
        owns_texture = owns_texture,
    }

    if len(resource_id) > 0 {
        texture_hash := register_resource_id(resource_id)
        return registry_register(&_texture_manager.registry, texture_hash, entry)
    }

    return registry_register_anonymous(&_texture_manager.registry, entry)
}

// TODO: Move to own module
image_load_from_bytes :: proc(raw_bytes: []u8, file_extension: string = "", allocator: mem.Allocator = context.temp_allocator) -> (image: Image_Data, success: bool) {
    if len(raw_bytes) == 0 {
        return {}, false
    }

    width, height, rgba_pixels, decoded_success := decode_image_bytes_to_rgba(raw_bytes, file_extension, allocator)
    if !decoded_success {
        return {}, false
    }

    return Image_Data{width = width, height = height, pixels = rgba_pixels}, true
}

image_load_from_vfs :: proc(resource_id: string, allocator: mem.Allocator = context.temp_allocator) -> (image: Image_Data, success: bool) {
    raw_bytes, read_success := vfs_read_bytes(resource_id, context.temp_allocator)
    if !read_success || len(raw_bytes) == 0 {
        return {}, false
    }

    return image_load_from_bytes(raw_bytes, filepath.ext(resource_id), allocator)
}

image_get_pixel :: #force_inline proc(image: Image_Data, x, y: int) -> Colour {
    if x < 0 || x >= image.width || y < 0 || y >= image.height {
        return BLANK
    }

    offset := (y * image.width + x) * 4
    if offset + 3 >= len(image.pixels) {
        return BLANK
    }

    return Colour{image.pixels[offset + 0], image.pixels[offset + 1], image.pixels[offset + 2], image.pixels[offset + 3]}
}

image_destroy :: proc(image: ^Image_Data, allocator: mem.Allocator = context.temp_allocator) {
    if image == nil {
        return
    }

    if image.pixels != nil {
        delete(image.pixels, allocator)
        image.pixels = nil
    }

    image.width = 0
    image.height = 0
}
