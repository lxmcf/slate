package slate

import img "core:image"
import "core:strings"
import "log"

// =============================================================================
// Constants
// =============================================================================

DEFAULT_SPRITE_RESOURCE_ID :: ENGINE_NAMESPACE + ":default_sprite"

@(private)
DEFAULT_SPRITE_BYTES :: #load("assets/textures/default_sprite.png")


// =============================================================================
// Types & Handles
// =============================================================================

NSlice_Layout :: enum i32 {
    Nine_Slice             = 0,
    Three_Slice_Vertical   = 1,
    Three_Slice_Horizontal = 2,
}

NSlice_Info :: struct {
    left:   int,
    top:    int,
    right:  int,
    bottom: int,
    layout: NSlice_Layout,
}

Sprite_Frame :: struct {
    bounds: Rectangle,
    origin: Origin,
    page:   int,
}

Animation_Clip :: struct {
    name:        string,
    start_frame: int,
    end_frame:   int,
    fps:         f32,
    loop:        bool,
}

@(private)
Sprite :: struct {
    frames: []Sprite_Frame,
    clips:  map[string]Animation_Clip,
    speed:  f32,
    nslice: Maybe(NSlice_Info),
}

Sprite_Handle :: Handle(Sprite)

// =============================================================================
// State
// =============================================================================

@(private = "file")
_sprite_manager: struct {
    is_initialised: bool,
    registry:       Registry(Sprite),
    default_sprite: Sprite_Handle,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
SPRITE_SUBSYSTEM :: Subsystem {
    label    = "Sprites",
    init     = sprites_init,
    register = sprites_register,
    shutdown = sprites_shutdown,
}

@(private = "file")
sprites_init :: proc() -> bool {
    if _sprite_manager.is_initialised {
        return true
    }

    registry_init(&_sprite_manager.registry, sprite_destroy)
    queue_default_sprite()
    _sprite_manager.is_initialised = true

    return true
}

@(private = "file")
sprites_register :: proc() {
    register_asset_loader("sprites", DEFAULT_JSON_PIPELINE_FORMAT, sprite_loader, "Sprites")
}

@(private = "file")
sprites_shutdown :: proc() {
    if !_sprite_manager.is_initialised {
        return
    }

    registry_destroy(&_sprite_manager.registry)
    _sprite_manager.is_initialised = false
}

@(private = "file")
sprite_destroy :: proc(sprite: ^Sprite) {
    if len(sprite.frames) > 0 {
        delete(sprite.frames)
        sprite.frames = nil
    }

    if sprite.clips != nil {
        for name in sprite.clips {
            delete(name)
        }

        delete(sprite.clips)
        sprite.clips = nil
    }
}

// =============================================================================
// Public Handle Retrieval & Inspection
// =============================================================================

get_sprite_handle :: #force_inline proc(resource_id: string) -> (Sprite_Handle, bool) #optional_ok {
    return registry_get_handle(&_sprite_manager.registry, resource_id)
}

get_default_sprite_handle :: #force_inline proc() -> Sprite_Handle {
    return _sprite_manager.default_sprite
}

sprite_is_valid :: #force_inline proc(handle: Sprite_Handle) -> bool {
    _, exists := registry_get(&_sprite_manager.registry, handle)
    return exists
}

sprite_get_size :: #force_inline proc(handle: Sprite_Handle, frame_index: int = 0) -> (width: f32, height: f32) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        if sprite_frame, valid := resolve_sprite_frame(sprite, frame_index); valid {
            return sprite_frame.bounds.width, sprite_frame.bounds.height
        }
    }

    return 0, 0
}

sprite_get_origin :: #force_inline proc(handle: Sprite_Handle, frame_index: int = 0) -> Vector2 {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        if sprite_frame, valid := resolve_sprite_frame(sprite, frame_index); valid {
            return sprite_frame.origin
        }
    }

    return {0, 0}
}

sprite_get_frame_count :: #force_inline proc(handle: Sprite_Handle) -> int {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        return len(sprite.frames)
    }

    return 0
}

sprite_get_frame :: proc(handle: Sprite_Handle, frame_index: int = 0) -> (Sprite_Frame, bool) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        if sprite_frame, valid := resolve_sprite_frame(sprite, frame_index); valid {
            return sprite_frame^, true
        }
    }

    return {}, false
}

sprite_get_speed :: #force_inline proc(handle: Sprite_Handle) -> f32 {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        return sprite.speed
    }

    return 0
}

sprite_has_nslice :: #force_inline proc(handle: Sprite_Handle) -> bool {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        return sprite.nslice != nil
    }

    return false
}

sprite_get_nslice :: #force_inline proc(handle: Sprite_Handle) -> (NSlice_Info, bool) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        if nslice, has_nslice := sprite.nslice.?; has_nslice {
            return nslice, true
        }
    }

    return {}, false
}

sprite_get_uvs :: proc(handle: Sprite_Handle, frame_index: int = 0) -> (uv_bounds: Rectangle, page: int, success: bool) {
    sprite, exists := registry_get(&_sprite_manager.registry, handle)
    if !exists {
        return {}, 0, false
    }

    sprite_frame, valid := resolve_sprite_frame(sprite, frame_index)
    if !valid {
        return {}, 0, false
    }

    page_width, page_height := atlas_get_page_size(sprite_frame.page)
    if page_width <= 0 || page_height <= 0 {
        return {}, 0, false
    }

    inverse_width := 1.0 / f32(page_width)
    inverse_height := 1.0 / f32(page_height)

    uv_bounds = Rectangle {
        x      = sprite_frame.bounds.x * inverse_width,
        y      = sprite_frame.bounds.y * inverse_height,
        width  = sprite_frame.bounds.width * inverse_width,
        height = sprite_frame.bounds.height * inverse_height,
    }

    return uv_bounds, sprite_frame.page, true
}


// =============================================================================
// Animation Clip Inspection & Evaluation
// =============================================================================

sprite_has_clip :: #force_inline proc(handle: Sprite_Handle, clip_name: string) -> bool {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        return clip_name in sprite.clips
    }

    return false
}

sprite_get_clip :: #force_inline proc(handle: Sprite_Handle, clip_name: string) -> (Animation_Clip, bool) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        if clip, exists_in_map := sprite.clips[clip_name]; exists_in_map {
            return clip, true
        }
    }

    return {}, false
}

sprite_get_clip_duration :: proc(handle: Sprite_Handle, clip_name: string) -> f32 {
    sprite, exists := registry_get(&_sprite_manager.registry, handle)
    if !exists || len(sprite.frames) == 0 {
        return 0.0
    }

    if clip, clip_exists := sprite.clips[clip_name]; clip_exists {
        start_frame := clamp(clip.start_frame, 0, len(sprite.frames) - 1)
        end_frame := clamp(clip.end_frame, start_frame, len(sprite.frames) - 1)
        frame_count := (end_frame - start_frame) + 1
        frames_per_second := clip.fps > 0.0 ? clip.fps : (sprite.speed > 0.0 ? sprite.speed : 10.0)

        return f32(frame_count) / frames_per_second
    }

    if sprite.speed > 0.0 {
        return f32(len(sprite.frames)) / sprite.speed
    }

    return 0.0
}

sprite_evaluate_clip :: proc(handle: Sprite_Handle, clip_name: string, time: f32 = -1.0) -> (frame_index: int, finished: bool) {
    sprite, exists := registry_get(&_sprite_manager.registry, handle)
    if !exists {
        return 0, true
    }

    return sprite_evaluate_clip_impl(sprite, clip_name, time)
}

sprite_clip_is_finished :: proc(handle: Sprite_Handle, clip_name: string, time: f32) -> bool {
    _, finished := sprite_evaluate_clip(handle, clip_name, time)

    return finished
}

// =============================================================================
// Public Drawing
// =============================================================================

draw_sprite :: #force_inline proc(handle: Sprite_Handle, position: Vector2, frame_index: int = 0, scale: Vector2 = {1.0, 1.0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        draw_sprite_impl(sprite, position, frame_index, scale, rotation, tint)
    }
}

draw_sprite_rect :: #force_inline proc(handle: Sprite_Handle, destination: Rectangle, frame_index: int = 0, origin: Origin = {0, 0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        draw_sprite_rect_impl(sprite, destination, frame_index, origin, rotation, tint)
    }
}

draw_nslice_with_info :: #force_inline proc(handle: Sprite_Handle, destination: Rectangle, nslice: NSlice_Info, frame_index: int = 0, origin: Origin = {0, 0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        draw_sprite_nslice_impl(sprite, destination, nslice, frame_index, origin, rotation, tint)
    }
}

draw_nslice_auto :: #force_inline proc(handle: Sprite_Handle, destination: Rectangle, frame_index: int = 0, origin: Origin = {0, 0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists {
        if nslice, has_nslice := sprite.nslice.?; has_nslice {
            draw_sprite_nslice_impl(sprite, destination, nslice, frame_index, origin, rotation, tint)
        }
    }
}

draw_nslice :: proc {
    draw_nslice_with_info,
    draw_nslice_auto,
}

draw_sprite_clip :: #force_inline proc(handle: Sprite_Handle, clip_name: string, position: Vector2, time: f32 = -1.0, scale: Vector2 = {1.0, 1.0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists && len(sprite.frames) > 0 {
        frame_index, _ := sprite_evaluate_clip_impl(sprite, clip_name, time)
        draw_sprite_impl(sprite, position, frame_index, scale, rotation, tint)
    }
}

draw_sprite_clip_rect :: #force_inline proc(handle: Sprite_Handle, clip_name: string, destination: Rectangle, time: f32 = -1.0, origin: Origin = {0, 0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists && len(sprite.frames) > 0 {
        frame_index, _ := sprite_evaluate_clip_impl(sprite, clip_name, time)
        draw_sprite_rect_impl(sprite, destination, frame_index, origin, rotation, tint)
    }
}

draw_nslice_clip_with_info :: #force_inline proc(handle: Sprite_Handle, clip_name: string, destination: Rectangle, nslice: NSlice_Info, time: f32 = -1.0, origin: Origin = {0, 0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists && len(sprite.frames) > 0 {
        frame_index, _ := sprite_evaluate_clip_impl(sprite, clip_name, time)
        draw_sprite_nslice_impl(sprite, destination, nslice, frame_index, origin, rotation, tint)
    }
}

draw_nslice_clip_auto :: #force_inline proc(handle: Sprite_Handle, clip_name: string, destination: Rectangle, time: f32 = -1.0, origin: Origin = {0, 0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if sprite, exists := registry_get(&_sprite_manager.registry, handle); exists && len(sprite.frames) > 0 {
        if nslice, has_nslice := sprite.nslice.?; has_nslice {
            frame_index, _ := sprite_evaluate_clip_impl(sprite, clip_name, time)
            draw_sprite_nslice_impl(sprite, destination, nslice, frame_index, origin, rotation, tint)
        }
    }
}

draw_nslice_clip :: proc {
    draw_nslice_clip_with_info,
    draw_nslice_clip_auto,
}

// =============================================================================
// Unregistration
// =============================================================================

unregister_sprite_by_handle :: proc(handle: Sprite_Handle) -> bool {
    if !_sprite_manager.is_initialised {
        return false
    }

    if handle == _sprite_manager.default_sprite {
        log.warn("Cannot unregister the default sprite")
        return false
    }

    return registry_remove(&_sprite_manager.registry, handle)
}

unregister_sprite_by_resource_id :: proc(resource_id: string) -> bool {
    if !_sprite_manager.is_initialised {
        return false
    }

    handle, exists := get_sprite_handle(resource_id)
    if !exists {
        return false
    }

    return unregister_sprite_by_handle(handle)
}

unregister_sprite :: proc {
    unregister_sprite_by_handle,
    unregister_sprite_by_resource_id,
}

// =============================================================================
// Pipeline Asset Loader
// =============================================================================

@(private = "file")
sprite_loader :: proc(files: []VFS_File) {
    Sprite_Frame_JSON :: struct {
        bounds: Rectangle,
        origin: Maybe(Vector2),
    }

    Sprite_Clip_JSON :: struct {
        start: int,
        end:   int,
        fps:   Maybe(f32),
        loop:  bool,
    }

    NSlice_JSON :: struct {
        left:   int,
        top:    int,
        right:  int,
        bottom: int,
        layout: string,
    }

    Sprite_JSON :: struct {
        file:       string,
        name:       Maybe(string),
        frames:     []Sprite_Frame_JSON,
        animations: map[string]Sprite_Clip_JSON,
        origin:     Vector2,
        speed:      f32,
        slice:      bool,
        nslice:     Maybe(NSlice_JSON),
    }

    Staged_Sprite_Entry :: struct {
        handle:     Sprite_Handle,
        image_hash: Resource_Hash,
        slice:      bool,
    }

    staged_sprites := make(map[Resource_Hash]Staged_Sprite_Entry, len(files), context.temp_allocator)
    staged_order := make([dynamic]Resource_Hash, 0, len(files), context.temp_allocator)
    scratch_buffer: [512]u8

    // Pass 1: Load and register sprites, deduplicating overrides before staging into atlas
    for file in files {
        raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            log.errorf("Failed to read file '%s'", vfs_file_identifier(file))
            continue
        }

        data: Sprite_JSON
        if !vfs_unmarshal_json(raw_bytes, &data) {
            log.errorf("Failed to parse JSON for '%s'", vfs_file_identifier(file))
            continue
        }

        if len(data.file) == 0 {
            log.errorf("Sprite definition '%s' must specify a 'file'", vfs_file_identifier(file))
            continue
        }

        image_resource_id, image_found := vfs_resolve_asset_file_id(file, data.file, &scratch_buffer, .Assets)
        if !image_found {
            log.errorf("Image '%s' not found for sprite '%s'", image_resource_id, vfs_file_identifier(file))
            continue
        }

        image_size, image_hash, image_loaded := atlas_load_image(image_resource_id)
        if !image_loaded {
            log.errorf("Failed to load image '%s' for sprite '%s'", image_resource_id, vfs_file_identifier(file))
            continue
        }

        nslice_info: Maybe(NSlice_Info) = nil
        if nslice_data, exists := data.nslice.?; exists {
            layout: NSlice_Layout = .Nine_Slice
            lower_layout := buffer_write_string_lower(&scratch_buffer, nslice_data.layout)

            switch lower_layout {
            case "three_patch_vertical", "vertical":
                layout = .Three_Slice_Vertical

            case "three_patch_horizontal", "horizontal":
                layout = .Three_Slice_Horizontal
            }

            nslice_info = NSlice_Info {
                left   = nslice_data.left,
                top    = nslice_data.top,
                right  = nslice_data.right,
                bottom = nslice_data.bottom,
                layout = layout,
            }
        }

        frame_count := max(len(data.frames), 1)
        frames := make([]Sprite_Frame, frame_count)

        if len(data.frames) > 0 {
            for frame_data, index in data.frames {
                frames[index] = Sprite_Frame {
                    bounds = frame_data.bounds,
                    origin = frame_data.origin.? or_else data.origin,
                    page   = 0,
                }
            }
        } else {
            frames[0] = Sprite_Frame {
                bounds = Rectangle{0, 0, image_size.x, image_size.y},
                origin = data.origin,
                page   = 0,
            }
        }

        clips: map[string]Animation_Clip = nil
        if len(data.animations) > 0 {
            clips = make(map[string]Animation_Clip, len(data.animations))

            for clip_name, clip_data in data.animations {
                name_cloned := strings.clone(clip_name)
                clips[name_cloned] = Animation_Clip {
                    name        = name_cloned,
                    start_frame = clip_data.start,
                    end_frame   = clip_data.end,
                    fps         = clip_data.fps.? or_else (data.speed > 0 ? data.speed : 10.0),
                    loop        = clip_data.loop,
                }
            }
        }

        sprite := Sprite {
            frames = frames,
            clips  = clips,
            speed  = data.speed,
            nslice = nslice_info,
        }

        sprite_identifier := vfs_build_asset_id(file, data.name, &scratch_buffer)
        sprite_hash := register_resource_id(sprite_identifier)
        handle := registry_register(&_sprite_manager.registry, sprite_hash, sprite)

        if sprite_hash not_in staged_sprites {
            append(&staged_order, sprite_hash)
        }

        staged_sprites[sprite_hash] = Staged_Sprite_Entry {
            handle     = handle,
            image_hash = image_hash,
            slice      = data.slice,
        }
    }

    // Pass 2: Stage winning sprite frames into atlas directly
    for sprite_hash in staged_order {
        entry := staged_sprites[sprite_hash]
        stored_sprite, found := registry_get(&_sprite_manager.registry, entry.handle)
        if !found || stored_sprite == nil {
            continue
        }

        if entry.slice {
            for &frame in stored_sprite.frames {
                atlas_stage_rect(entry.image_hash, frame.bounds, &frame.bounds, &frame.page)
            }
        } else {
            for &frame in stored_sprite.frames {
                atlas_stage_batch_frame(entry.image_hash, &frame.bounds, &frame.page)
            }
        }
    }
}

@(private = "file")
stage_single_frame_image :: proc(resource_id: string, image: ^img.Image) -> Sprite_Handle {
    hash := register_resource_id(resource_id)
    pixel_bytes := bytes_from_image(image, context.temp_allocator)
    atlas_add_image_pixels(hash, image.width, image.height, pixel_bytes)

    frames := make([]Sprite_Frame, 1)
    frames[0] = Sprite_Frame {
        bounds = Rectangle{0, 0, f32(image.width), f32(image.height)},
    }

    handle := registry_register(&_sprite_manager.registry, hash, Sprite{frames = frames})
    if stored, exists := registry_get(&_sprite_manager.registry, handle); exists && len(stored.frames) > 0 {
        atlas_stage_rect(hash, stored.frames[0].bounds, &stored.frames[0].bounds, &stored.frames[0].page)
    }

    return handle
}

@(private = "file")
queue_default_sprite :: proc() {
    options := img.Options{.alpha_add_if_missing}
    image, image_error := img.load_from_bytes(DEFAULT_SPRITE_BYTES, options)
    defer img.destroy(image)

    if image_error != nil {
        log.error("Failed to load default sprite:", image_error)
        return
    }

    _sprite_manager.default_sprite = stage_single_frame_image(DEFAULT_SPRITE_RESOURCE_ID, image)
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
resolve_sprite_frame :: #force_inline proc(sprite: ^Sprite, frame_index: int) -> (^Sprite_Frame, bool) {
    if sprite == nil || len(sprite.frames) == 0 {
        return nil, false
    }

    clamped_index := clamp(frame_index, 0, len(sprite.frames) - 1)
    return &sprite.frames[clamped_index], true
}

@(private = "file")
sprite_evaluate_clip_impl :: proc(sprite: ^Sprite, clip_name: string, time: f32) -> (frame_index: int, finished: bool) {
    if sprite == nil || len(sprite.frames) == 0 {
        return 0, true
    }

    animation_time := time >= 0.0 ? time : f32(get_time())

    clip, has_clip := sprite.clips[clip_name]
    if !has_clip {
        if sprite.speed <= 0.0 || len(sprite.frames) <= 1 {
            return 0, true
        }

        frame_count := len(sprite.frames)
        total_duration := f32(frame_count) / sprite.speed
        current_frame := int(animation_time * sprite.speed)

        return current_frame % frame_count, animation_time >= total_duration
    }

    start_frame := clamp(clip.start_frame, 0, len(sprite.frames) - 1)
    end_frame := clamp(clip.end_frame, start_frame, len(sprite.frames) - 1)
    frame_count := (end_frame - start_frame) + 1

    if frame_count <= 1 {
        return start_frame, true
    }

    frames_per_second := clip.fps > 0.0 ? clip.fps : (sprite.speed > 0.0 ? sprite.speed : 10.0)
    total_duration := f32(frame_count) / frames_per_second
    current_frame_relative := int(animation_time * frames_per_second)

    if clip.loop {
        frame_index = start_frame + (current_frame_relative % frame_count)
        finished = false
    } else {
        if animation_time >= total_duration {
            frame_index = end_frame
            finished = true
        } else {
            frame_index = start_frame + min(current_frame_relative, frame_count - 1)
            finished = false
        }
    }

    return frame_index, finished
}

@(private = "file")
draw_sprite_impl :: #force_inline proc(sprite: ^Sprite, position: Vector2, frame_index: int, scale: Vector2, rotation: f32, tint: Colour) {
    sprite_frame, valid := resolve_sprite_frame(sprite, frame_index)
    if !valid {
        return
    }

    destination := Rectangle {
        x      = position.x,
        y      = position.y,
        width  = sprite_frame.bounds.width * scale.x,
        height = sprite_frame.bounds.height * scale.y,
    }

    scaled_origin := sprite_frame.origin * scale
    atlas_draw_quad(sprite_frame.page, sprite_frame.bounds, destination, scaled_origin, rotation, tint)
}

@(private = "file")
draw_sprite_rect_impl :: #force_inline proc(sprite: ^Sprite, destination: Rectangle, frame_index: int, origin: Origin, rotation: f32, tint: Colour) {
    if sprite_frame, valid := resolve_sprite_frame(sprite, frame_index); valid {
        atlas_draw_quad(sprite_frame.page, sprite_frame.bounds, destination, origin, rotation, tint)
    }
}

@(private = "file")
draw_sprite_nslice_impl :: #force_inline proc(sprite: ^Sprite, destination: Rectangle, nslice: NSlice_Info, frame_index: int, origin: Origin, rotation: f32, tint: Colour) {
    if sprite_frame, valid := resolve_sprite_frame(sprite, frame_index); valid {
        atlas_draw_nslice(sprite_frame.page, nslice, sprite_frame.bounds, destination, origin, rotation, tint)
    }
}
