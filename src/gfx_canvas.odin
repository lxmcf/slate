package slate

import "core:math"
import "log"
import rl "vendor:raylib"

// =============================================================================
// Types & Handles
// =============================================================================

Canvas_Scale_Mode :: enum {
    Stretch,
    Letterbox,
    Integer_Scale,
    Centre,
}

Canvas_Filter :: enum {
    Point,
    Bilinear,
}

@(private)
Canvas :: struct {
    target:                rl.RenderTexture2D,
    texture_handle:        Texture_Handle,
    virtual_width:         int,
    virtual_height:        int,
    scale_mode:            Canvas_Scale_Mode,
    filter:                Canvas_Filter,
    destination_rectangle: Rectangle,
}

Canvas_Handle :: Handle(Canvas)

// =============================================================================
// State
// =============================================================================

@(private = "file")
_canvas_manager: struct {
    is_initialised: bool,
    registry:       Registry(Canvas),
    active_canvas:  Canvas_Handle,
    is_rendering:   bool,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
CANVAS_SUBSYSTEM :: Subsystem {
    label      = "Canvas",
    init       = canvas_subsystem_init,
    fixed_step = nil,
    step       = nil,
    shutdown   = canvas_shutdown,
}

@(private = "file")
canvas_subsystem_init :: proc() -> bool {
    return canvas_init()
}

@(private)
canvas_init :: proc() -> bool {
    if _canvas_manager.is_initialised {
        return true
    }

    registry_init(&_canvas_manager.registry, canvas_destroy)
    _canvas_manager.is_initialised = true

    return true
}

@(private = "file")
canvas_shutdown :: proc() {
    if !_canvas_manager.is_initialised {
        return
    }

    registry_destroy(&_canvas_manager.registry)
    _canvas_manager.is_initialised = false
}

@(private = "file")
canvas_destroy :: proc(canvas: ^Canvas) {
    if canvas.texture_handle.generation > 0 {
        unregister_texture(canvas.texture_handle)
        canvas.texture_handle = {}
    }

    if rl.IsRenderTextureValid(canvas.target) {
        rl.UnloadRenderTexture(canvas.target)
        canvas.target = {}
    }
}

// =============================================================================
// Creation & Retrieval
// =============================================================================

canvas_create :: proc(resource_id: string, virtual_width, virtual_height: int, scale_mode: Canvas_Scale_Mode = .Letterbox, filter: Canvas_Filter = .Point) -> Canvas_Handle {
    if virtual_width <= 0 || virtual_height <= 0 {
        log.errorf("Invalid virtual dimensions (%dx%d) for '%s'", virtual_width, virtual_height, resource_id)
        return {}
    }

    raylib_render_texture := rl.LoadRenderTexture(i32(virtual_width), i32(virtual_height))
    filter_mode: rl.TextureFilter = (filter == .Point) ? .POINT : .BILINEAR
    rl.SetTextureFilter(raylib_render_texture.texture, filter_mode)

    texture_filter: Texture_Filter = (filter == .Point) ? .Point : .Bilinear
    texture_handle := texture_register_external("", raylib_render_texture.texture, texture_filter, .Clamp, owns_texture = false)

    canvas := Canvas {
        target         = raylib_render_texture,
        texture_handle = texture_handle,
        virtual_width  = virtual_width,
        virtual_height = virtual_height,
        scale_mode     = scale_mode,
        filter         = filter,
    }

    canvas_hash := register_resource_id(resource_id)
    return registry_register(&_canvas_manager.registry, canvas_hash, canvas)
}

get_canvas_handle :: #force_inline proc(resource_id: string) -> (Canvas_Handle, bool) #optional_ok {
    return registry_get_handle(&_canvas_manager.registry, resource_id)
}

get_active_canvas_handle :: #force_inline proc() -> Canvas_Handle {
    return _canvas_manager.active_canvas
}

canvas_is_valid :: #force_inline proc(handle: Canvas_Handle) -> bool {
    _, exists := registry_get(&_canvas_manager.registry, handle)
    return exists
}

canvas_get_dimensions :: proc(handle: Canvas_Handle = {}) -> (virtual_width: int, virtual_height: int) {
    if canvas, exists := resolve_canvas(handle); exists {
        return canvas.virtual_width, canvas.virtual_height
    }

    return 0, 0
}

canvas_get_texture_handle :: proc(handle: Canvas_Handle = {}) -> (texture_handle: Texture_Handle, exists: bool) #optional_ok {
    if canvas, found := resolve_canvas(handle); found && texture_is_valid(canvas.texture_handle) {
        return canvas.texture_handle, true
    }

    return {}, false
}

// =============================================================================
// Rendering Scopes
// =============================================================================

canvas_is_rendering :: #force_inline proc() -> bool {
    return _canvas_manager.is_rendering
}

begin_canvas_by_handle :: proc(handle: Canvas_Handle) {
    if _canvas_manager.is_rendering {
        log.warn("begin_canvas called while already rendering to a canvas")
        return
    }

    canvas, exists := registry_get(&_canvas_manager.registry, handle)
    if !exists {
        log.errorf("Attempted to render to invalid handle %v", handle)
        return
    }

    _canvas_manager.active_canvas = handle
    _canvas_manager.is_rendering = true

    rl.BeginTextureMode(canvas.target)
}

begin_canvas_by_resource_id :: proc(resource_id: string) {
    if handle, exists := get_canvas_handle(resource_id); exists {
        begin_canvas_by_handle(handle)
    } else {
        log.errorf("'%s' not found", resource_id)
    }
}

begin_canvas :: proc {
    begin_canvas_by_handle,
    begin_canvas_by_resource_id,
}

end_canvas :: proc() {
    if !_canvas_manager.is_rendering {
        return
    }

    rl.EndTextureMode()
    _canvas_manager.is_rendering = false
}

clear_canvas :: #force_inline proc(colour: Colour = BLANK) {
    rl.ClearBackground(colour)
}

// =============================================================================
// Unregistration
// =============================================================================

unregister_canvas_by_handle :: proc(handle: Canvas_Handle) -> bool {
    if !_canvas_manager.is_initialised {
        return false
    }

    if _canvas_manager.is_rendering && handle == _canvas_manager.active_canvas {
        log.warn("Cannot unregister a canvas while it is actively rendering")
        return false
    }

    removed := registry_remove(&_canvas_manager.registry, handle)
    if removed && handle == _canvas_manager.active_canvas {
        _canvas_manager.active_canvas = {}
    }

    return removed
}

unregister_canvas_by_resource_id :: proc(resource_id: string) -> bool {
    if !_canvas_manager.is_initialised {
        return false
    }

    handle, exists := get_canvas_handle(resource_id)
    if !exists {
        return false
    }

    return unregister_canvas_by_handle(handle)
}

unregister_canvas :: proc {
    unregister_canvas_by_handle,
    unregister_canvas_by_resource_id,
}

// =============================================================================
// Destination Calculations & Drawing
// =============================================================================

draw_canvas_by_handle :: proc(handle: Canvas_Handle, tint: Colour = WHITE) {
    canvas, exists := registry_get(&_canvas_manager.registry, handle)
    if !exists {
        return
    }

    canvas.destination_rectangle = resolve_canvas_destination(canvas)

    // Raylib RenderTextures are vertically flipped in OpenGL
    source_rectangle := Rectangle {
        x      = 0.0,
        y      = 0.0,
        width  = f32(canvas.target.texture.width),
        height = -f32(canvas.target.texture.height),
    }

    rl.DrawTexturePro(canvas.target.texture, source_rectangle, canvas.destination_rectangle, {0.0, 0.0}, 0.0, tint)
}

draw_canvas_by_resource_id :: proc(resource_id: string, tint: Colour = WHITE) {
    if handle, exists := get_canvas_handle(resource_id); exists {
        draw_canvas_by_handle(handle, tint)
    } else {
        log.errorf("'%s' not found for drawing", resource_id)
    }
}

draw_canvas_by_hash :: proc(canvas_hash: Resource_Hash, tint: Colour = WHITE) {
    if handle, exists := registry_get_handle(&_canvas_manager.registry, canvas_hash); exists {
        draw_canvas_by_handle(handle, tint)
    }
}

draw_canvas :: proc {
    draw_canvas_by_handle,
    draw_canvas_by_resource_id,
    draw_canvas_by_hash,
}

canvas_get_destination_rectangle :: proc(handle: Canvas_Handle = {}) -> Rectangle {
    if canvas, exists := resolve_canvas(handle); exists {
        canvas.destination_rectangle = resolve_canvas_destination(canvas)

        return canvas.destination_rectangle
    }

    return {}
}

draw_canvas_rect :: proc(handle: Canvas_Handle, destination: Rectangle, source: Maybe(Rectangle) = nil, origin: Origin = {0.0, 0.0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    canvas, exists := registry_get(&_canvas_manager.registry, handle)
    if !exists || !rl.IsRenderTextureValid(canvas.target) {
        return
    }

    resolved_source := source.? or_else Rectangle{0.0, 0.0, f32(canvas.target.texture.width), f32(canvas.target.texture.height)}
    // RenderTexture textures are vertically inverted in OpenGL
    flipped_source := Rectangle {
        x      = resolved_source.x,
        y      = f32(canvas.target.texture.height) - (resolved_source.y + resolved_source.height),
        width  = resolved_source.width,
        height = -resolved_source.height,
    }

    rl.DrawTexturePro(canvas.target.texture, flipped_source, destination, origin, rotation, tint)
}

canvas_bake_to_texture :: proc(handle: Canvas_Handle, resource_id: string, region: Maybe(Rectangle) = nil, filter: Texture_Filter = .Point, wrap: Texture_Wrap = .Clamp) -> Texture_Handle {
    canvas, exists := resolve_canvas(handle)
    if !exists || !rl.IsRenderTextureValid(canvas.target) {
        return {}
    }

    raylib_image := rl.LoadImageFromTexture(canvas.target.texture)
    if !rl.IsImageValid(raylib_image) {
        log.errorf("Failed to read back pixels from canvas for '%s'", resource_id)
        return {}
    }
    defer rl.UnloadImage(raylib_image)

    rl.ImageFlipVertical(&raylib_image)

    if crop_region, has_region := region.?; has_region {
        rl.ImageCrop(&raylib_image, crop_region)
    }

    if raylib_image.format != .UNCOMPRESSED_R8G8B8A8 {
        rl.ImageFormat(&raylib_image, .UNCOMPRESSED_R8G8B8A8)
    }

    byte_count := int(raylib_image.width) * int(raylib_image.height) * 4
    if byte_count <= 0 || raylib_image.data == nil {
        return {}
    }

    pixels := (cast([^]u8)raylib_image.data)[:byte_count]
    return texture_create_from_pixels(resource_id, int(raylib_image.width), int(raylib_image.height), pixels, filter, wrap, mipmaps = false)
}

// =============================================================================
// Coordinate Transformations
// =============================================================================

canvas_screen_to_virtual :: proc(screen_position: Vector2, handle: Canvas_Handle = {}) -> (virtual_position: Vector2, in_bounds: bool) {
    canvas, exists := resolve_canvas(handle)
    if !exists {
        return {0.0, 0.0}, false
    }

    destination := resolve_canvas_destination(canvas)

    if destination.width <= 0.0 || destination.height <= 0.0 {
        return {0.0, 0.0}, false
    }

    if !check_point_in_rectangle(screen_position, destination) {
        return {0.0, 0.0}, false
    }

    normalised_x := (screen_position.x - destination.x) / destination.width
    normalised_y := (screen_position.y - destination.y) / destination.height

    virtual_position = Vector2{normalised_x * f32(canvas.virtual_width), normalised_y * f32(canvas.virtual_height)}

    return virtual_position, true
}

canvas_virtual_to_screen :: proc(virtual_position: Vector2, handle: Canvas_Handle = {}) -> Vector2 {
    canvas, exists := resolve_canvas(handle)
    if !exists {
        return virtual_position
    }

    destination := resolve_canvas_destination(canvas)

    screen_x := destination.x + (virtual_position.x / f32(canvas.virtual_width)) * destination.width
    screen_y := destination.y + (virtual_position.y / f32(canvas.virtual_height)) * destination.height

    return {screen_x, screen_y}
}

get_mouse_virtual_position :: proc(handle: Canvas_Handle = {}) -> (virtual_position: Vector2, in_bounds: bool) {
    return canvas_screen_to_virtual(get_mouse_position(), handle)
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
resolve_canvas :: #force_inline proc(handle: Canvas_Handle = {}) -> (^Canvas, bool) {
    active_handle := handle.generation > 0 ? handle : _canvas_manager.active_canvas
    return registry_get(&_canvas_manager.registry, active_handle)
}

@(private = "file")
resolve_canvas_destination :: #force_inline proc(canvas: ^Canvas) -> Rectangle {
    window_width, window_height := get_window_size()
    return calculate_canvas_destination(canvas, window_width, window_height)
}

@(private = "file")
calculate_canvas_destination :: proc(canvas: ^Canvas, window_width, window_height: f32) -> Rectangle {
    virtual_width_float := f32(canvas.virtual_width)
    virtual_height_float := f32(canvas.virtual_height)

    switch canvas.scale_mode {
    case .Stretch:
        return {0.0, 0.0, window_width, window_height}

    case .Letterbox:
        scale := min(window_width / virtual_width_float, window_height / virtual_height_float)
        destination_width := virtual_width_float * scale
        destination_height := virtual_height_float * scale

        return {x = (window_width - destination_width) * 0.5, y = (window_height - destination_height) * 0.5, width = destination_width, height = destination_height}

    case .Integer_Scale:
        render_width, render_height := get_window_render_size()
        framebuffer_scale := get_window_framebuffer_scale()

        physical_scale := max(1.0, math.floor(min(render_width / virtual_width_float, render_height / virtual_height_float)))
        destination_width := (virtual_width_float * physical_scale) / framebuffer_scale.x
        destination_height := (virtual_height_float * physical_scale) / framebuffer_scale.y

        return {x = (window_width - destination_width) * 0.5, y = (window_height - destination_height) * 0.5, width = destination_width, height = destination_height}

    case .Centre:
        content_scale := get_window_content_scale()
        destination_width := virtual_width_float * content_scale.x
        destination_height := virtual_height_float * content_scale.y

        return {x = (window_width - destination_width) * 0.5, y = (window_height - destination_height) * 0.5, width = destination_width, height = destination_height}
    }

    return {0.0, 0.0, window_width, window_height}
}
