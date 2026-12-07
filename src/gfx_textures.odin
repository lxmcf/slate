package slate

import "core:encoding/json"
import img "core:image"
import _ "core:image/png"
import _ "core:image/qoi"
import "core:path/filepath"
import "core:slice"

import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

import "log"

// =============================================================================
// Types & Handles
// =============================================================================

Texture_Filter :: enum {
    Point,
    Bilinear,
}

Texture_Wrap :: enum i32 {
    Repeat        = i32(rl.TextureWrap.REPEAT),
    Clamp         = i32(rl.TextureWrap.CLAMP),
    Mirror_Repeat = i32(rl.TextureWrap.MIRROR_REPEAT),
    Mirror_Clamp  = i32(rl.TextureWrap.MIRROR_CLAMP),
}

@(private)
Texture :: struct {
    is_packed:   bool,
    texture:     rl.Texture2D,
    page:        int,
    bounds:      Rectangle,
    width:       int,
    height:      int,
    filter:      Texture_Filter,
    wrap:        Texture_Wrap,
    has_mipmaps: bool,
}

Texture_Handle :: Handle(Texture)

// =============================================================================
// State
// =============================================================================

@(private = "file")
_texture_manager: struct {
    is_initialised: bool,
    registry:       Registry(Texture),
    batch_texture:  Texture_Handle,
    is_batching:    bool,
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
    _texture_manager.is_initialised = true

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

    if !entry.is_packed && rl.IsTextureValid(entry.texture) {
        rl.UnloadTexture(entry.texture)
        entry.texture = {}
    }
}

// =============================================================================
// Public Handle Retrieval & Inspection
// =============================================================================

get_texture_handle :: #force_inline proc(resource_id: string) -> (Texture_Handle, bool) #optional_ok {
    return registry_get_handle(&_texture_manager.registry, resource_id)
}

texture_is_valid :: #force_inline proc(handle: Texture_Handle) -> bool {
    _, exists := registry_get(&_texture_manager.registry, handle)

    return exists
}

texture_is_packed :: #force_inline proc(handle: Texture_Handle) -> bool {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists {
        return entry.is_packed
    }

    return false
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
        if entry.is_packed {
            return atlas_get_filter() == .Bilinear ? .Bilinear : .Point
        }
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

@(private)
texture_get_raylib_texture :: #force_inline proc(handle: Texture_Handle) -> (raylib_texture: rl.Texture2D, exists: bool) {
    if entry, found := registry_get(&_texture_manager.registry, handle); found && !entry.is_packed && rl.IsTextureValid(entry.texture) {
        return entry.texture, true
    }

    return {}, false
}

@(private)
texture_get_draw_source :: #force_inline proc(handle: Texture_Handle) -> (raylib_texture: rl.Texture2D, source: Rectangle, found: bool) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists {
        return {}, {}, false
    }

    if entry.is_packed {
        page_texture, page_exists := atlas_get_page_texture(entry.page)
        if !page_exists || !rl.IsTextureValid(page_texture) {
            return {}, {}, false
        }

        return page_texture, entry.bounds, true
    }

    if !rl.IsTextureValid(entry.texture) {
        return {}, {}, false
    }

    return entry.texture, Rectangle{0.0, 0.0, f32(entry.width), f32(entry.height)}, true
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

    return register_texture_from_raylib_image(resource_id, &raylib_image, filter, wrap, mipmaps = false)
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

    return register_texture_from_raylib_image(resource_id, &raylib_image, filter, wrap, mipmaps)
}

texture_create_from_bytes :: proc(resource_id: string, raw_bytes: []u8, file_extension: string = "", filter: Texture_Filter = .Point, wrap: Texture_Wrap = .Clamp, mipmaps: bool = false) -> Texture_Handle {
    if !_texture_manager.is_initialised || len(raw_bytes) == 0 {
        return {}
    }

    width, height, rgba_pixels, decoded_ok := decode_image_bytes_to_rgba(raw_bytes, file_extension, context.temp_allocator)
    if !decoded_ok {
        log.errorf("Failed to decode image bytes for texture '%s'", resource_id)
        return {}
    }

    return texture_create_from_pixels(resource_id, width, height, rgba_pixels, filter, wrap, mipmaps)
}

texture_update_pixels :: proc(handle: Texture_Handle, pixels: []u8, region: Maybe(Rectangle) = nil) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || entry.is_packed || !rl.IsTextureValid(entry.texture) {
        return
    }

    if target_region, has_region := region.?; has_region {
        region_width := int(target_region.width)
        region_height := int(target_region.height)
        if region_width <= 0 || region_height <= 0 || len(pixels) < region_width * region_height * 4 {
            return
        }

        rl.UpdateTextureRec(entry.texture, target_region, raw_data(pixels))
        return
    }

    if len(pixels) < entry.width * entry.height * 4 {
        return
    }

    rl.UpdateTexture(entry.texture, raw_data(pixels))
}

texture_set_filter :: proc(handle: Texture_Handle, filter: Texture_Filter) {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists && !entry.is_packed && rl.IsTextureValid(entry.texture) {
        entry.filter = filter
        rl.SetTextureFilter(entry.texture, to_raylib_texture_filter(filter, entry.has_mipmaps))
    }
}

texture_set_wrap :: proc(handle: Texture_Handle, wrap: Texture_Wrap) {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists && !entry.is_packed && rl.IsTextureValid(entry.texture) {
        entry.wrap = wrap
        rl.SetTextureWrap(entry.texture, rl.TextureWrap(wrap))
    }
}

texture_generate_mipmaps :: proc(handle: Texture_Handle) {
    if entry, exists := registry_get(&_texture_manager.registry, handle); exists && !entry.is_packed && rl.IsTextureValid(entry.texture) {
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

// =============================================================================
// Public Drawing
// =============================================================================

draw_texture :: #force_inline proc(handle: Texture_Handle, position: Vector2, scale: Vector2 = {1.0, 1.0}, rotation: f32 = 0.0, origin: Origin = {0.0, 0.0}, tint: Colour = WHITE) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists {
        return
    }

    destination := Rectangle{position.x, position.y, f32(entry.width) * scale.x, f32(entry.height) * scale.y}
    scaled_origin := origin * scale

    if entry.is_packed {
        atlas_draw_quad(entry.page, entry.bounds, destination, scaled_origin, rotation, tint)
        return
    }

    source := Rectangle{0.0, 0.0, f32(entry.width), f32(entry.height)}
    rl.DrawTexturePro(entry.texture, source, destination, scaled_origin, rotation, tint)
}

draw_texture_rect :: #force_inline proc(handle: Texture_Handle, destination: Rectangle, source: Maybe(Rectangle) = nil, origin: Origin = {0.0, 0.0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists {
        return
    }

    resolved_source := source.? or_else Rectangle{0.0, 0.0, f32(entry.width), f32(entry.height)}

    if entry.is_packed {
        atlas_source := Rectangle {
            x      = entry.bounds.x + resolved_source.x,
            y      = entry.bounds.y + resolved_source.y,
            width  = resolved_source.width,
            height = resolved_source.height,
        }
        atlas_draw_quad(entry.page, atlas_source, destination, origin, rotation, tint)
        return
    }

    rl.DrawTexturePro(entry.texture, resolved_source, destination, origin, rotation, tint)
}

draw_texture_tiled :: proc(handle: Texture_Handle, destination: Rectangle, source: Maybe(Rectangle) = nil, offset: Vector2 = {0.0, 0.0}, scale: Vector2 = {1.0, 1.0}, rotation: f32 = 0.0, origin: Origin = {0.0, 0.0}, tint: Colour = WHITE) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists || destination.width <= 0.0 || destination.height <= 0.0 || scale.x <= 0.0 || scale.y <= 0.0 {
        return
    }

    resolved_source := source.? or_else Rectangle{0.0, 0.0, f32(entry.width), f32(entry.height)}
    if resolved_source.width <= 0.0 || resolved_source.height <= 0.0 {
        return
    }

    // Fast path: non-rotated, full-texture standalone repeat uses a single UV-wrapped quad
    if !entry.is_packed && rotation == 0.0 && entry.wrap == .Repeat && source == nil {
        texture_width := f32(entry.width)
        texture_height := f32(entry.height)

        u0 := offset.x / texture_width
        v0 := offset.y / texture_height
        u1 := u0 + destination.width / (texture_width * scale.x)
        v1 := v0 + destination.height / (texture_height * scale.y)

        vertices := [4]Vector2{{destination.x, destination.y}, {destination.x, destination.y + destination.height}, {destination.x + destination.width, destination.y + destination.height}, {destination.x + destination.width, destination.y}}
        uvs := [4]Vector2{{u0, v0}, {u0, v1}, {u1, v1}, {u1, v0}}
        draw_texture_quad(handle, vertices, uvs, tint)
        return
    }

    draw_texture_tiled_grid(entry, resolved_source, destination, offset, scale, rotation, origin, tint)
}

draw_texture_nslice :: #force_inline proc(handle: Texture_Handle, destination: Rectangle, nslice: NSlice_Info, source: Maybe(Rectangle) = nil, origin: Origin = {0.0, 0.0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists {
        return
    }

    resolved_source := source.? or_else Rectangle{0.0, 0.0, f32(entry.width), f32(entry.height)}

    if entry.is_packed {
        atlas_source := Rectangle {
            x      = entry.bounds.x + resolved_source.x,
            y      = entry.bounds.y + resolved_source.y,
            width  = resolved_source.width,
            height = resolved_source.height,
        }
        atlas_draw_nslice(entry.page, nslice, atlas_source, destination, origin, rotation, tint)
        return
    }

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
    if !exists {
        return
    }

    texture_id, mapped_uvs, valid := resolve_quad_target(entry, uvs)
    if !valid {
        return
    }

    emit_textured_quad(texture_id, vertices, mapped_uvs, tint)
    rlgl.SetTexture(0)
}

texture_batch_begin :: proc(handle: Texture_Handle) {
    if _texture_manager.is_batching {
        texture_batch_end()
    }

    entry, exists := registry_get(&_texture_manager.registry, handle)
    if !exists {
        return
    }

    texture_id, _, valid := resolve_quad_target(entry, {})
    if !valid {
        return
    }

    _texture_manager.batch_texture = handle
    _texture_manager.is_batching = true
    rlgl.SetTexture(texture_id)
}

texture_batch_quad :: #force_inline proc(vertices: [4]Vector2, uvs: [4]Vector2, tint: Colour = WHITE) {
    if !_texture_manager.is_batching {
        return
    }

    entry, exists := registry_get(&_texture_manager.registry, _texture_manager.batch_texture)
    if !exists {
        return
    }

    texture_id, mapped_uvs, valid := resolve_quad_target(entry, uvs)
    if !valid {
        return
    }

    emit_textured_quad(texture_id, vertices, mapped_uvs, tint)
}

texture_batch_end :: proc() {
    if !_texture_manager.is_batching {
        return
    }

    rlgl.SetTexture(0)
    _texture_manager.batch_texture = {}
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
        packed:  bool,
    }

    Staged_Texture_Entry :: struct {
        identifier: string,
        image_id:   string,
        filter:     Texture_Filter,
        wrap:       Texture_Wrap,
        mipmaps:    bool,
        packed:     bool,
    }

    staged_textures := make(map[Resource_Hash]Staged_Texture_Entry, len(files), context.temp_allocator)
    staged_order := make([dynamic]Resource_Hash, 0, len(files), context.temp_allocator)
    scratch_buffer: [512]u8
    enum_buffer: [32]u8

    // Pass 1: Parse JSON definitions and deduplicate overrides before decoding/uploading
    for file in files {
        raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            log.errorf("Failed to read file '%s'", vfs_file_identifier(file))
            continue
        }

        data: Texture_JSON
        if unmarshal_error := json.unmarshal(raw_bytes, &data, allocator = context.temp_allocator); unmarshal_error != nil {
            log.errorf("Failed to parse JSON for '%s': %v", vfs_file_identifier(file), unmarshal_error)
            continue
        }

        if len(data.file) == 0 {
            log.errorf("Texture definition '%s' must specify a 'file'", vfs_file_identifier(file))
            continue
        }

        image_resource_id, image_found := vfs_resolve_asset_file_id(file, data.file, &scratch_buffer, .Files)
        if !image_found {
            log.errorf("Image '%s' not found in files for texture '%s'", image_resource_id, vfs_file_identifier(file))
            continue
        }

        filter := parse_texture_filter(data.filter, &enum_buffer)
        wrap := parse_texture_wrap(data.wrap, &enum_buffer)

        texture_identifier := vfs_build_asset_id(file, data.name, &scratch_buffer)
        texture_hash := register_resource_id(texture_identifier)
        persisted_identifier, _ := get_resource_id(texture_hash)

        use_packed := data.packed
        if use_packed && (wrap != .Clamp || data.mipmaps) {
            log.warnf("Texture '%s' cannot pack into atlas with wrap=%v or mipmaps=%v; keeping standalone", persisted_identifier, wrap, data.mipmaps)
            use_packed = false
        }

        if texture_hash not_in staged_textures {
            append(&staged_order, texture_hash)
        }

        staged_textures[texture_hash] = Staged_Texture_Entry {
            identifier = persisted_identifier,
            image_id   = image_resource_id,
            filter     = filter,
            wrap       = wrap,
            mipmaps    = data.mipmaps,
            packed     = use_packed,
        }
    }

    // Pass 2: Read winning image files from .Files and either stage into atlas or upload standalone
    for texture_hash in staged_order {
        entry := staged_textures[texture_hash]
        image_bytes, image_read_success := vfs_read_bytes(entry.image_id, .Files, context.temp_allocator)
        if !image_read_success || len(image_bytes) == 0 {
            log.errorf("Failed to read image file '%s' for texture '%s'", entry.image_id, entry.identifier)
            continue
        }

        extension := filepath.ext(entry.image_id)
        if !entry.packed {
            texture_create_from_bytes(entry.identifier, image_bytes, extension, entry.filter, entry.wrap, entry.mipmaps)
            continue
        }

        width, height, rgba_pixels, decoded_ok := decode_image_bytes_to_rgba(image_bytes, extension, context.temp_allocator)
        if !decoded_ok {
            log.errorf("Failed to decode packed texture '%s' from '%s'", entry.identifier, entry.image_id)
            continue
        }

        // Isolate texture staging hash from sprite/font/tileset hashes in gfx_atlas
        staging_hash := resource_hash("slate:__texture_staging__", entry.identifier)
        atlas_add_image_pixels(staging_hash, width, height, rgba_pixels)

        packed_texture := Texture {
            is_packed = true,
            width     = width,
            height    = height,
            bounds    = Rectangle{0.0, 0.0, f32(width), f32(height)},
            filter    = entry.filter,
            wrap      = .Clamp,
        }

        handle := registry_register(&_texture_manager.registry, texture_hash, packed_texture)
        if stored_texture, found := registry_get(&_texture_manager.registry, handle); found {
            atlas_stage_batch_frame(staging_hash, &stored_texture.bounds, &stored_texture.page)
        }
    }
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
decode_image_bytes_to_rgba :: proc(raw_bytes: []u8, file_extension: string, allocator := context.temp_allocator) -> (width: int, height: int, rgba_pixels: []u8, ok: bool) {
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
        return has_mipmaps ? .TRILINEAR : .BILINEAR
    }

    return .POINT
}

@(private = "file")
parse_texture_filter :: proc(value: Maybe(string), buffer: ^[32]u8) -> Texture_Filter {
    raw_value, has_value := value.?
    if !has_value || len(raw_value) == 0 || len(raw_value) > len(buffer) {
        return .Point
    }

    switch buffer_write_string_lower(buffer, raw_value) {
    case "bilinear", "linear":
        return .Bilinear
    case "point", "nearest":
        return .Point
    }

    return .Point
}

@(private = "file")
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
    if mipmaps {
        rl.GenTextureMipmaps(&raylib_texture)
        has_mipmaps = raylib_texture.mipmaps > 1
    }

    rl.SetTextureFilter(raylib_texture, to_raylib_texture_filter(filter, has_mipmaps))
    rl.SetTextureWrap(raylib_texture, rl.TextureWrap(wrap))

    entry := Texture {
        is_packed   = false,
        texture     = raylib_texture,
        width       = int(raylib_texture.width),
        height      = int(raylib_texture.height),
        filter      = filter,
        wrap        = wrap,
        has_mipmaps = has_mipmaps,
    }

    texture_hash := register_resource_id(resource_id)
    return registry_register(&_texture_manager.registry, texture_hash, entry)
}

@(private = "file")
resolve_quad_target :: #force_inline proc(entry: ^Texture, uvs: [4]Vector2) -> (texture_id: u32, mapped_uvs: [4]Vector2, valid: bool) {
    if !entry.is_packed {
        if !rl.IsTextureValid(entry.texture) {
            return 0, {}, false
        }
        return entry.texture.id, uvs, true
    }

    page_texture, page_exists := atlas_get_page_texture(entry.page)
    if !page_exists || !rl.IsTextureValid(page_texture) || page_texture.width <= 0 || page_texture.height <= 0 {
        return 0, {}, false
    }

    page_width := f32(page_texture.width)
    page_height := f32(page_texture.height)
    base_u := entry.bounds.x / page_width
    base_v := entry.bounds.y / page_height
    span_u := entry.bounds.width / page_width
    span_v := entry.bounds.height / page_height

    for index in 0 ..< 4 {
        mapped_uvs[index] = {base_u + uvs[index].x * span_u, base_v + uvs[index].y * span_v}
    }

    return page_texture.id, mapped_uvs, true
}

@(private = "file")
draw_texture_tiled_grid :: proc(entry: ^Texture, source: Rectangle, destination: Rectangle, offset: Vector2, scale: Vector2, rotation: f32, origin: Origin, tint: Colour) {
    wrap_offset_x := offset.x
    for wrap_offset_x < 0.0 { wrap_offset_x += source.width }
    for wrap_offset_x >= source.width { wrap_offset_x -= source.width }

    wrap_offset_y := offset.y
    for wrap_offset_y < 0.0 { wrap_offset_y += source.height }
    for wrap_offset_y >= source.height { wrap_offset_y -= source.height }

    base_x := entry.is_packed ? entry.bounds.x : 0.0
    base_y := entry.is_packed ? entry.bounds.y : 0.0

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
                x      = base_x + source.x + source_offset_x,
                y      = base_y + source.y + source_offset_y,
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

            if entry.is_packed {
                atlas_draw_quad(entry.page, tile_source, tile_destination, tile_origin, rotation, tint)
            } else {
                rl.DrawTexturePro(entry.texture, tile_source, tile_destination, tile_origin, rotation, tint)
            }

            local_x += draw_width
            source_offset_x = 0.0
        }

        local_y += draw_height
        source_offset_y = 0.0
    }
}

@(private = "file")
emit_textured_quad :: #force_inline proc(texture_id: u32, vertices: [4]Vector2, uvs: [4]Vector2, tint: Colour) {
    rlgl.SetTexture(texture_id)
    rlgl.CheckRenderBatchLimit(4)
    rlgl.Begin(rlgl.QUADS)
    rlgl.Color4ub(tint.r, tint.g, tint.b, tint.a)

    for vertex_index in 0 ..< 4 {
        rlgl.TexCoord2f(uvs[vertex_index].x, uvs[vertex_index].y)
        rlgl.Vertex2f(vertices[vertex_index].x, vertices[vertex_index].y)
    }

    rlgl.End()
}
