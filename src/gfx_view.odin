package slate

import "core:math"
import "core:math/rand"
import "core:strings"

import rl "vendor:raylib"

import "log"

// =============================================================================
// Types & Handles
// =============================================================================

View :: struct {
    position:               Vector2,
    offset:                 Vector2,
    target:                 Vector2,
    smoothing:              f32,
    rotation:               f32,
    zoom:                   f32,
    use_dpi_scaling:        bool,
    use_bounds:             bool,
    bounds:                 Rectangle,
    trauma:                 f32,
    trauma_decay:           f32,
    maximum_shake_rotation: f32,
    maximum_shake_offset:   Vector2,
    auto_centre:            bool,
    shake_offset:           Vector2,
    shake_rotation:         f32,
}

View_Handle :: Handle(View)

// =============================================================================
// State
// =============================================================================

@(private = "file")
_view_manager: struct {
    is_initialised:   bool,
    registry:         Registry(View),
    active_view:      View_Handle,
    rendering_view:   View_Handle,
    is_rendering:     bool,
    last_window_size: Vector2,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
VIEW_SUBSYSTEM :: Subsystem {
    label      = "View",
    init       = view_subsystem_init,
    pre_step   = nil,
    fixed_step = nil,
    step       = nil,
    post_step  = view_update,
    shutdown   = view_shutdown,
}

@(private = "file")
view_subsystem_init :: proc() -> bool {
    return view_init()
}

@(private)
view_init :: proc() -> bool {
    if _view_manager.is_initialised {
        return true
    }

    registry_init(&_view_manager.registry)

    window_width, window_height := get_window_size()
    window_size := Vector2{window_width, window_height}

    default_view := make_view_struct({0.0, 0.0}, window_size * 0.5, 1.0)

    view_hash := register_resource_id(ENGINE_NAMESPACE + ":main_view")
    _view_manager.active_view = registry_register(&_view_manager.registry, view_hash, default_view)

    register_resource_id(ENGINE_NAMESPACE + ":main")

    _view_manager.last_window_size = window_size
    _view_manager.is_rendering = false
    _view_manager.is_initialised = true

    return true
}

@(private = "file")
view_shutdown :: proc() {
    if !_view_manager.is_initialised {
        return
    }

    registry_destroy(&_view_manager.registry)
    _view_manager.rendering_view = {}
    _view_manager.is_rendering = false
    _view_manager.is_initialised = false
}

// =============================================================================
// Creation & Retrieval
// =============================================================================

view_create :: proc(resource_id: string, position: Vector2 = {0.0, 0.0}, zoom: f32 = 1.0) -> View_Handle {
    window_width, window_height := get_window_size()
    window_size := Vector2{window_width, window_height}

    new_view := make_view_struct(position, window_size * 0.5, max(0.001, zoom))

    view_hash := register_resource_id(resource_id)
    return registry_register(&_view_manager.registry, view_hash, new_view)
}

get_view_handle :: proc(resource_id: string) -> (View_Handle, bool) #optional_ok {
    if strings.equal_fold(resource_id, ENGINE_NAMESPACE + ":main") {
        return _view_manager.active_view, true
    }

    return registry_get_handle(&_view_manager.registry, resource_id)
}

get_active_view_handle :: #force_inline proc() -> View_Handle {
    return _view_manager.active_view
}

set_active_view :: proc(handle: View_Handle) {
    if _, exists := registry_get(&_view_manager.registry, handle); exists {
        _view_manager.active_view = handle
    }
}

// =============================================================================
// Controls & Mutation
// =============================================================================

view_set_position_by_handle :: proc(handle: View_Handle, position: Vector2, instant: bool = false) {
    if view, exists := registry_get(&_view_manager.registry, handle); exists {
        view.position = position
        if instant || view.smoothing <= 0.0 {
            view.target = position
        }
    }
}

view_set_position_active :: proc(position: Vector2, instant: bool = false) {
    view_set_position_by_handle(_view_manager.active_view, position, instant)
}

view_set_position :: proc {
    view_set_position_by_handle,
    view_set_position_active,
}

view_get_position :: proc(handle: View_Handle = {}) -> Vector2 {
    if view, exists := resolve_view(handle); exists {
        return resolve_clamped_view_position(view)
    }

    return {0.0, 0.0}
}

view_set_target_by_handle :: proc(handle: View_Handle, target: Vector2, instant: bool = false) {
    if view, exists := registry_get(&_view_manager.registry, handle); exists {
        view.target = target
        if instant || view.smoothing <= 0.0 {
            view.position = target
        }
    }
}

view_set_target_active :: proc(target: Vector2, instant: bool = false) {
    view_set_target_by_handle(_view_manager.active_view, target, instant)
}

view_set_target :: proc {
    view_set_target_by_handle,
    view_set_target_active,
}

view_get_target :: proc(handle: View_Handle = {}) -> Vector2 {
    if view, exists := resolve_view(handle); exists {
        return view.target
    }

    return {0.0, 0.0}
}

view_set_offset :: proc(offset: Vector2, handle: View_Handle = {}) {
    if view, exists := resolve_view(handle); exists {
        view.offset = offset
        view.auto_centre = false
    }
}

view_set_zoom_by_handle :: proc(handle: View_Handle, zoom: f32) {
    if view, exists := registry_get(&_view_manager.registry, handle); exists {
        view.zoom = max(0.001, zoom)
    }
}

view_set_zoom_active :: proc(zoom: f32) {
    view_set_zoom_by_handle(_view_manager.active_view, zoom)
}

view_set_zoom :: proc {
    view_set_zoom_by_handle,
    view_set_zoom_active,
}

view_get_zoom :: proc(handle: View_Handle = {}) -> f32 {
    if view, exists := resolve_view(handle); exists {
        return view.zoom
    }

    return 1.0
}

view_set_dpi_scaling :: proc(enabled: bool, handle: View_Handle = {}) {
    if view, exists := resolve_view(handle); exists {
        view.use_dpi_scaling = enabled
    }
}

view_is_dpi_scaling :: proc(handle: View_Handle = {}) -> bool {
    if view, exists := resolve_view(handle); exists {
        return view.use_dpi_scaling
    }

    return false
}

view_set_rotation_by_handle :: proc(handle: View_Handle, degrees: f32) {
    if view, exists := registry_get(&_view_manager.registry, handle); exists {
        view.rotation = degrees
    }
}

view_set_rotation_active :: proc(degrees: f32) {
    view_set_rotation_by_handle(_view_manager.active_view, degrees)
}

view_set_rotation :: proc {
    view_set_rotation_by_handle,
    view_set_rotation_active,
}

view_get_rotation :: proc(handle: View_Handle = {}) -> f32 {
    if view, exists := resolve_view(handle); exists {
        return view.rotation
    }

    return 0.0
}

view_set_smoothing_by_handle :: proc(handle: View_Handle, smoothing: f32) {
    if view, exists := registry_get(&_view_manager.registry, handle); exists {
        view.smoothing = max(0.0, smoothing)
    }
}

view_set_smoothing_active :: proc(smoothing: f32) {
    view_set_smoothing_by_handle(_view_manager.active_view, smoothing)
}

view_set_smoothing :: proc {
    view_set_smoothing_by_handle,
    view_set_smoothing_active,
}

view_get_smoothing :: proc(handle: View_Handle = {}) -> f32 {
    if view, exists := resolve_view(handle); exists {
        return view.smoothing
    }

    return 0.0
}

view_set_bounds :: proc(bounds: Rectangle, handle: View_Handle = {}) {
    if view, exists := resolve_view(handle); exists {
        view.use_bounds = true
        view.bounds = bounds
    }
}

view_get_bounds :: proc(handle: View_Handle = {}) -> (bounds: Rectangle, has_bounds: bool) {
    if view, exists := resolve_view(handle); exists && view.use_bounds {
        return view.bounds, true
    }

    return {}, false
}

view_clear_bounds :: proc(handle: View_Handle = {}) {
    if view, exists := resolve_view(handle); exists {
        view.use_bounds = false
    }
}

view_add_trauma_by_handle :: proc(handle: View_Handle, amount: f32) {
    if view, exists := registry_get(&_view_manager.registry, handle); exists {
        view.trauma = clamp(view.trauma + amount, 0.0, 1.0)
    }
}

view_add_trauma_active :: proc(amount: f32) {
    view_add_trauma_by_handle(_view_manager.active_view, amount)
}

view_add_trauma :: proc {
    view_add_trauma_by_handle,
    view_add_trauma_active,
}

view_shake :: proc {
    view_add_trauma_by_handle,
    view_add_trauma_active,
}

// =============================================================================
// Unregistration
// =============================================================================

unregister_view_by_handle :: proc(handle: View_Handle) -> bool {
    if !_view_manager.is_initialised {
        return false
    }

    if _view_manager.is_rendering && handle == _view_manager.rendering_view {
        log.warn("Cannot unregister a view while it is actively rendering")
        return false
    }

    main_handle, has_main := registry_get_handle(&_view_manager.registry, resource_hash(ENGINE_NAMESPACE + ":main_view"))
    if has_main && handle == main_handle {
        log.warn("Cannot unregister the default main view")
        return false
    }

    removed := registry_remove(&_view_manager.registry, handle)
    if removed && handle == _view_manager.active_view {
        _view_manager.active_view = has_main ? main_handle : View_Handle{}
    }

    return removed
}

unregister_view_by_resource_id :: proc(resource_id: string) -> bool {
    if !_view_manager.is_initialised {
        return false
    }

    handle, exists := get_view_handle(resource_id)
    if !exists {
        return false
    }

    return unregister_view_by_handle(handle)
}

unregister_view :: proc {
    unregister_view_by_handle,
    unregister_view_by_resource_id,
}

// =============================================================================
// Update & Frame Execution
// =============================================================================

@(private)
view_update :: proc(delta_time: f32) {
    window_width, window_height := get_window_size()
    window_size := Vector2{window_width, window_height}
    is_window_resized := window_size != _view_manager.last_window_size
    _view_manager.last_window_size = window_size

    for &slot in _view_manager.registry.slots {
        if !slot.occupied {
            continue
        }

        view := &slot.value

        if is_window_resized && view.auto_centre {
            view.offset = window_size * 0.5
        }

        if view.smoothing > 0.0 {
            interpolation_factor := clamp(1.0 - math.exp(-view.smoothing * delta_time), 0.0, 1.0)
            view.position.x = math.lerp(view.position.x, view.target.x, interpolation_factor)
            view.position.y = math.lerp(view.position.y, view.target.y, interpolation_factor)
        } else {
            view.position = view.target
        }

        if view.trauma > 0.0 {
            trauma_factor := view.trauma * view.trauma
            random_shake_x := rand.float32() * 2.0 - 1.0
            random_shake_y := rand.float32() * 2.0 - 1.0
            random_shake_rotation := rand.float32() * 2.0 - 1.0

            view.shake_offset.x = view.maximum_shake_offset.x * trauma_factor * random_shake_x
            view.shake_offset.y = view.maximum_shake_offset.y * trauma_factor * random_shake_y
            view.shake_rotation = view.maximum_shake_rotation * trauma_factor * random_shake_rotation

            view.trauma = max(0.0, view.trauma - view.trauma_decay * delta_time)
        } else {
            view.shake_offset = {0.0, 0.0}
            view.shake_rotation = 0.0
        }
    }
}

view_is_rendering :: #force_inline proc() -> bool {
    return _view_manager.is_rendering
}

begin_view :: proc(handle: View_Handle = {}) {
    active_handle := handle.generation > 0 ? handle : _view_manager.active_view
    if view, exists := registry_get(&_view_manager.registry, active_handle); exists {
        raylib_camera := to_raylib_camera_2d(view)
        _view_manager.rendering_view = active_handle
        _view_manager.is_rendering = true
        rl.BeginMode2D(raylib_camera)
    }
}

end_view :: proc() {
    if !_view_manager.is_rendering {
        return
    }

    rl.EndMode2D()
    _view_manager.rendering_view = {}
    _view_manager.is_rendering = false
}

// =============================================================================
// Coordinate Transformations
// =============================================================================

view_screen_to_world :: proc(screen_position: Vector2, handle: View_Handle = {}) -> Vector2 {
    if view, exists := resolve_view(handle); exists {
        raylib_camera := to_raylib_camera_2d(view)
        scaled_position := canvas_is_rendering() ? screen_position : screen_position * get_window_framebuffer_scale()

        return rl.GetScreenToWorld2D(scaled_position, raylib_camera)
    }

    return screen_position
}

view_world_to_screen :: proc(world_position: Vector2, handle: View_Handle = {}) -> Vector2 {
    if view, exists := resolve_view(handle); exists {
        raylib_camera := to_raylib_camera_2d(view)
        screen_position := rl.GetWorldToScreen2D(world_position, raylib_camera)

        if canvas_is_rendering() {
            return screen_position
        }

        framebuffer_scale := get_window_framebuffer_scale()
        return Vector2{framebuffer_scale.x > 0.0 ? screen_position.x / framebuffer_scale.x : screen_position.x, framebuffer_scale.y > 0.0 ? screen_position.y / framebuffer_scale.y : screen_position.y}
    }

    return world_position
}

view_get_mouse_world_position :: proc(handle: View_Handle = {}) -> Vector2 {
    return view_screen_to_world(get_mouse_position(), handle)
}

view_get_viewport_bounds :: proc(handle: View_Handle = {}) -> Rectangle {
    target_width, target_height := get_window_render_size()
    if canvas_is_rendering() {
        virtual_width, virtual_height := canvas_get_dimensions()
        if virtual_width > 0 && virtual_height > 0 {
            target_width = f32(virtual_width)
            target_height = f32(virtual_height)
        }
    }

    viewport_size := Vector2{target_width, target_height}

    fallback_handle := _view_manager.is_rendering ? _view_manager.rendering_view : _view_manager.active_view
    active_handle := handle.generation > 0 ? handle : fallback_handle
    if view, exists := registry_get(&_view_manager.registry, active_handle); exists {
        raylib_camera := to_raylib_camera_2d(view)

        point_0 := rl.GetScreenToWorld2D({0.0, 0.0}, raylib_camera)
        point_1 := rl.GetScreenToWorld2D({viewport_size.x, 0.0}, raylib_camera)
        point_2 := rl.GetScreenToWorld2D(viewport_size, raylib_camera)
        point_3 := rl.GetScreenToWorld2D({0.0, viewport_size.y}, raylib_camera)

        minimum_x := min(point_0.x, min(point_1.x, min(point_2.x, point_3.x)))
        maximum_x := max(point_0.x, max(point_1.x, max(point_2.x, point_3.x)))
        minimum_y := min(point_0.y, min(point_1.y, min(point_2.y, point_3.y)))
        maximum_y := max(point_0.y, max(point_1.y, max(point_2.y, point_3.y)))

        return Rectangle{minimum_x, minimum_y, maximum_x - minimum_x, maximum_y - minimum_y}
    }

    return {}
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
resolve_view :: #force_inline proc(handle: View_Handle = {}) -> (^View, bool) {
    active_handle := handle.generation > 0 ? handle : _view_manager.active_view
    return registry_get(&_view_manager.registry, active_handle)
}

@(private = "file")
make_view_struct :: #force_inline proc(position: Vector2, offset: Vector2, zoom: f32) -> View {
    return View {
        position = position,
        target = position,
        offset = offset,
        zoom = zoom,
        use_dpi_scaling = true,
        smoothing = 0.0,
        trauma_decay = 1.4,
        maximum_shake_rotation = 4.0,
        maximum_shake_offset = {12.0, 12.0},
        auto_centre = true,
        shake_offset = {0.0, 0.0},
        shake_rotation = 0.0,
    }
}

@(private = "file")
resolve_clamped_view_position :: #force_inline proc(view: ^View) -> Vector2 {
    if !view.use_bounds {
        return view.position
    }

    viewport_size: Vector2
    effective_logical_zoom := view.zoom

    if canvas_is_rendering() {
        virtual_width, virtual_height := canvas_get_dimensions()
        viewport_size = Vector2{f32(virtual_width), f32(virtual_height)}
    } else {
        window_width, window_height := get_window_size()
        viewport_size = Vector2{window_width, window_height}

        if view.use_dpi_scaling {
            effective_logical_zoom *= get_window_content_scale().y
        }
    }

    if viewport_size.x <= 0.0 || viewport_size.y <= 0.0 || effective_logical_zoom <= 0.0 {
        return view.position
    }

    half_view_width := (viewport_size.x * 0.5) / effective_logical_zoom
    half_view_height := (viewport_size.y * 0.5) / effective_logical_zoom

    minimum_x := view.bounds.x + half_view_width
    maximum_x := (view.bounds.x + view.bounds.width) - half_view_width
    minimum_y := view.bounds.y + half_view_height
    maximum_y := (view.bounds.y + view.bounds.height) - half_view_height

    clamped_position := view.position

    if minimum_x <= maximum_x {
        clamped_position.x = clamp(clamped_position.x, minimum_x, maximum_x)
    } else {
        clamped_position.x = view.bounds.x + view.bounds.width * 0.5
    }

    if minimum_y <= maximum_y {
        clamped_position.y = clamp(clamped_position.y, minimum_y, maximum_y)
    } else {
        clamped_position.y = view.bounds.y + view.bounds.height * 0.5
    }

    return clamped_position
}

@(private = "file")
to_raylib_camera_2d :: #force_inline proc(view: ^View) -> rl.Camera2D {
    target_position := resolve_clamped_view_position(view)

    if canvas_is_rendering() {
        offset := view.offset
        if view.auto_centre {
            virtual_width, virtual_height := canvas_get_dimensions()
            if virtual_width > 0 && virtual_height > 0 {
                offset = Vector2{f32(virtual_width) * 0.5, f32(virtual_height) * 0.5}
            }
        }

        return rl.Camera2D{offset = offset + view.shake_offset, target = target_position, rotation = view.rotation + view.shake_rotation, zoom = view.zoom}
    }

    framebuffer_scale := get_window_framebuffer_scale()
    content_scale := view.use_dpi_scaling ? get_window_content_scale() : Vector2{1.0, 1.0}

    return rl.Camera2D{offset = (view.offset + view.shake_offset * content_scale) * framebuffer_scale, target = target_position, rotation = view.rotation + view.shake_rotation, zoom = view.zoom * content_scale.y * framebuffer_scale.y}
}
