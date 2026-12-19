package slate

import "core:math"
import "core:math/linalg"
import "core:math/rand"

import rl "vendor:raylib"
import "vendor:raylib/rlgl"

import "log"

// =============================================================================
// Types & Handles
// =============================================================================

Camera_Mode :: enum {
    Custom,
    Free,
    First_Person,
    Orbital,
}

Camera_Projection :: enum {
    Perspective  = 0,
    Orthographic = 1,
}

@(private)
Camera :: struct {
    position:               Vector3,
    target:                 Vector3,
    up:                     Vector3,
    field_of_view_y:        f32,
    near_plane:             f32,
    far_plane:              f32,
    projection:             Camera_Projection,
    mode:                   Camera_Mode,
    move_speed:             f32,
    sprint_multiplier:      f32,
    mouse_sensitivity:      f32,
    smoothing:              f32,
    yaw:                    f32,
    pitch:                  f32,
    orbit_distance:         f32,
    orbit_minimum_distance: f32,
    orbit_maximum_distance: f32,
    desired_position:       Vector3,
    desired_target:         Vector3,
    enable_controls:        bool,
    trauma:                 f32,
    trauma_decay:           f32,
    maximum_shake_offset:   Vector3,
    maximum_shake_rotation: Vector3,
    shake_offset:           Vector3,
    shake_rotation:         Vector3,
}

Camera_Handle :: Handle(Camera)

// =============================================================================
// State
// =============================================================================

@(private = "file")
_camera_manager: struct {
    is_initialised: bool,
    registry:       Registry(Camera),
    active_camera:  Camera_Handle,
    is_rendering:   bool,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
CAMERA_SUBSYSTEM :: Subsystem {
    label      = "Camera",
    init       = camera_subsystem_init,
    pre_step   = nil,
    fixed_step = nil,
    step       = nil,
    post_step  = camera_update,
    shutdown   = camera_shutdown,
}

@(private = "file")
camera_subsystem_init :: proc() -> bool {
    return camera_init()
}

@(private)
camera_init :: proc() -> bool {
    if _camera_manager.is_initialised {
        return true
    }

    registry_init(&_camera_manager.registry)

    default_camera := make_camera_struct(position = {0.0, 5.0, 10.0}, target = {0.0, 0.0, 0.0}, field_of_view_y = 60.0, mode = .Free, projection = .Perspective, orbit_distance = 10.0, orbit_maximum_distance = 100.0)

    camera_hash := register_resource_id(ENGINE_NAMESPACE + ":main_camera")
    _camera_manager.active_camera = registry_register(&_camera_manager.registry, camera_hash, default_camera)

    _camera_manager.is_rendering = false
    _camera_manager.is_initialised = true

    return true
}

@(private = "file")
camera_shutdown :: proc() {
    if !_camera_manager.is_initialised {
        return
    }

    registry_destroy(&_camera_manager.registry)
    _camera_manager.is_rendering = false
    _camera_manager.is_initialised = false
}

// =============================================================================
// Creation & Retrieval
// =============================================================================

camera_create :: proc(resource_id: string, position: Vector3, target: Vector3 = {0.0, 0.0, 0.0}, field_of_view_y: f32 = 60.0, mode: Camera_Mode = .Free, projection: Camera_Projection = .Perspective) -> Camera_Handle {
    new_camera := make_camera_struct(position = position, target = target, field_of_view_y = field_of_view_y, mode = mode, projection = projection, orbit_distance = linalg.length(target - position), orbit_maximum_distance = 150.0)

    camera_hash := register_resource_id(resource_id)
    return registry_register(&_camera_manager.registry, camera_hash, new_camera)
}

@(private = "file")
camera_sync_angles :: proc(camera: ^Camera) {
    direction := camera.desired_target - camera.desired_position
    distance := linalg.length(direction)

    if distance <= 0.0001 {
        camera.yaw = 0.0
        camera.pitch = 0.0

        return
    }

    normalised_direction := linalg.normalize(direction)
    camera.pitch = math.asin(clamp(normalised_direction.y, -1.0, 1.0))
    camera.yaw = math.atan2(normalised_direction.x, -normalised_direction.z)
    camera.orbit_distance = clamp(distance, camera.orbit_minimum_distance, camera.orbit_maximum_distance)
}

get_camera_handle :: proc(resource_id: string) -> (Camera_Handle, bool) #optional_ok {
    return registry_get_handle(&_camera_manager.registry, resource_id)
}

get_active_camera_handle :: #force_inline proc() -> Camera_Handle {
    return _camera_manager.active_camera
}

set_active_camera :: proc(handle: Camera_Handle) {
    if _, exists := registry_get(&_camera_manager.registry, handle); exists {
        _camera_manager.active_camera = handle
    }
}

// =============================================================================
// Direction Vectors
// =============================================================================

camera_set_up_by_handle :: proc(handle: Camera_Handle, up: Vector3) {
    if camera, exists := registry_get(&_camera_manager.registry, handle); exists {
        camera.up = safe_normalise_vector3(up, {0.0, 1.0, 0.0})
    }
}

camera_set_up_active :: proc(up: Vector3) {
    camera_set_up_by_handle(_camera_manager.active_camera, up)
}

camera_set_up :: proc {
    camera_set_up_by_handle,
    camera_set_up_active,
}

camera_get_position :: proc(handle: Camera_Handle = {}) -> Vector3 {
    if camera, exists := resolve_camera(handle); exists {
        return camera.position
    }

    return {0.0, 0.0, 0.0}
}

camera_get_target :: proc(handle: Camera_Handle = {}) -> Vector3 {
    if camera, exists := resolve_camera(handle); exists {
        return camera.target
    }

    return {0.0, 0.0, 0.0}
}

camera_get_right :: proc(handle: Camera_Handle = {}) -> Vector3 {
    if camera, exists := resolve_camera(handle); exists {
        forward_direction := safe_normalise_vector3(camera.target - camera.position, {0.0, 0.0, -1.0})

        return safe_normalise_vector3(linalg.cross(forward_direction, camera.up), {1.0, 0.0, 0.0})
    }

    return {1.0, 0.0, 0.0}
}

camera_get_forward :: proc(handle: Camera_Handle = {}) -> Vector3 {
    if camera, exists := resolve_camera(handle); exists {
        return safe_normalise_vector3(camera.target - camera.position, {0.0, 0.0, -1.0})
    }

    return {0.0, 0.0, -1.0}
}

// =============================================================================
// 3D Trauma & Camera Shake
// =============================================================================

camera_add_trauma_by_handle :: proc(handle: Camera_Handle, amount: f32) {
    if camera, exists := registry_get(&_camera_manager.registry, handle); exists {
        camera.trauma = clamp(camera.trauma + amount, 0.0, 1.0)
    }
}

camera_add_trauma_active :: proc(amount: f32) {
    camera_add_trauma_by_handle(_camera_manager.active_camera, amount)
}

camera_add_trauma :: proc {
    camera_add_trauma_by_handle,
    camera_add_trauma_active,
}

camera_shake :: proc {
    camera_add_trauma_by_handle,
    camera_add_trauma_active,
}

camera_get_trauma :: proc(handle: Camera_Handle = {}) -> f32 {
    if camera, exists := resolve_camera(handle); exists {
        return camera.trauma
    }

    return 0.0
}

camera_set_trauma_decay :: proc(decay: f32, handle: Camera_Handle = {}) {
    if camera, exists := resolve_camera(handle); exists {
        camera.trauma_decay = max(0.0, decay)
    }
}

camera_set_maximum_shake :: proc(offset: Vector3, rotation_degrees: Vector3, handle: Camera_Handle = {}) {
    if camera, exists := resolve_camera(handle); exists {
        camera.maximum_shake_offset = offset
        camera.maximum_shake_rotation = rotation_degrees
    }
}

// =============================================================================
// Per-Frame Update
// =============================================================================

@(private)
camera_update :: proc(delta_time: f32) {
    if delta_time <= 0.0 {
        return
    }

    for &slot in _camera_manager.registry.slots {
        if !slot.occupied {
            continue
        }

        camera := &slot.value

        if camera.trauma > 0.0 {
            trauma_factor := camera.trauma * camera.trauma

            random_x := rand.float32() * 2.0 - 1.0
            random_y := rand.float32() * 2.0 - 1.0
            random_z := rand.float32() * 2.0 - 1.0

            random_pitch := rand.float32() * 2.0 - 1.0
            random_yaw := rand.float32() * 2.0 - 1.0
            random_roll := rand.float32() * 2.0 - 1.0

            camera.shake_offset = Vector3{camera.maximum_shake_offset.x * trauma_factor * random_x, camera.maximum_shake_offset.y * trauma_factor * random_y, camera.maximum_shake_offset.z * trauma_factor * random_z}

            degrees_to_radians :: math.RAD_PER_DEG
            camera.shake_rotation = Vector3 {
                camera.maximum_shake_rotation.x * trauma_factor * random_pitch * degrees_to_radians,
                camera.maximum_shake_rotation.y * trauma_factor * random_yaw * degrees_to_radians,
                camera.maximum_shake_rotation.z * trauma_factor * random_roll * degrees_to_radians,
            }

            camera.trauma = max(0.0, camera.trauma - camera.trauma_decay * delta_time)
        } else {
            camera.shake_offset = {0.0, 0.0, 0.0}
            camera.shake_rotation = {0.0, 0.0, 0.0}
        }

        if camera.enable_controls {
            #partial switch camera.mode {
            case .Free:
                update_free_camera(camera, delta_time)

            case .First_Person:
                update_first_person_camera(camera, delta_time)

            case .Orbital:
                update_orbital_camera(camera)

            case .Custom:
            }
        }

        if camera.smoothing > 0.0 {
            interpolation_factor := clamp(1.0 - math.exp(-camera.smoothing * delta_time), 0.0, 1.0)

            camera.position = linalg.lerp(camera.position, camera.desired_position, interpolation_factor)

            if camera.mode == .Free || camera.mode == .First_Person {
                desired_forward := safe_normalise_vector3(camera.desired_target - camera.desired_position, {0.0, 0.0, -1.0})
                current_forward := safe_normalise_vector3(camera.target - camera.position, desired_forward)
                blended_forward := safe_normalise_vector3(linalg.lerp(current_forward, desired_forward, interpolation_factor), desired_forward)

                camera.target = camera.position + blended_forward
            } else {
                camera.target = linalg.lerp(camera.target, camera.desired_target, interpolation_factor)
            }
        } else {
            camera.position = camera.desired_position
            camera.target = camera.desired_target
        }
    }
}

@(private = "file")
update_free_camera :: proc(camera: ^Camera, delta_time: f32) {
    if is_mouse_locked() {
        apply_camera_mouse_look(camera, yaw_sign = 1.0, pitch_sign = -1.0)
    }

    forward := spherical_camera_forward(camera)
    right := linalg.normalize(linalg.cross(forward, Vector3{0.0, 1.0, 0.0}))
    up := linalg.normalize(linalg.cross(right, forward))

    movement_direction := Vector3{0.0, 0.0, 0.0}
    speed := camera.move_speed
    if is_key_down(.LEFT_SHIFT) || is_key_down(.RIGHT_SHIFT) {
        speed *= camera.sprint_multiplier
    }

    if is_key_down(.W) { movement_direction += forward }
    if is_key_down(.S) { movement_direction -= forward }
    if is_key_down(.D) { movement_direction += right }
    if is_key_down(.A) { movement_direction -= right }
    if is_key_down(.SPACE) { movement_direction += up }
    if is_key_down(.LEFT_CONTROL) || is_key_down(.C) { movement_direction -= up }

    if linalg.length(movement_direction) > 0.001 {
        movement_direction = linalg.normalize(movement_direction)
        camera.desired_position += movement_direction * speed * delta_time
    }

    camera.desired_target = camera.desired_position + forward
    camera.up = up
}

@(private = "file")
update_first_person_camera :: proc(camera: ^Camera, delta_time: f32) {
    if is_mouse_locked() {
        apply_camera_mouse_look(camera, yaw_sign = 1.0, pitch_sign = -1.0)
    }

    forward := spherical_camera_forward(camera)
    planar_forward := linalg.normalize(Vector3{forward.x, 0.0, forward.z})
    right := linalg.normalize(linalg.cross(forward, Vector3{0.0, 1.0, 0.0}))

    movement_direction := Vector3{0.0, 0.0, 0.0}
    speed := camera.move_speed

    if is_key_down(.LEFT_SHIFT) || is_key_down(.RIGHT_SHIFT) {
        speed *= camera.sprint_multiplier
    }

    if is_key_down(.W) { movement_direction += planar_forward }
    if is_key_down(.S) { movement_direction -= planar_forward }
    if is_key_down(.D) { movement_direction += right }
    if is_key_down(.A) { movement_direction -= right }

    if linalg.length(movement_direction) > 0.001 {
        movement_direction = linalg.normalize(movement_direction)
        camera.desired_position += movement_direction * speed * delta_time
    }

    camera.desired_target = camera.desired_position + forward
    camera.up = {0.0, 1.0, 0.0}
}

@(private = "file")
update_orbital_camera :: proc(camera: ^Camera) {
    mouse_wheel_move := get_mouse_wheel()
    if mouse_wheel_move != 0.0 {
        camera.orbit_distance = clamp(camera.orbit_distance - mouse_wheel_move * 2.0, camera.orbit_minimum_distance, camera.orbit_maximum_distance)
    }

    if is_mouse_button_down(.RIGHT) || is_mouse_locked() {
        apply_camera_mouse_look(camera, yaw_sign = 1.0, pitch_sign = -1.0)
    }

    forward := spherical_camera_forward(camera)
    camera.desired_position = camera.desired_target - forward * camera.orbit_distance
    camera.up = {0.0, 1.0, 0.0}
}

// =============================================================================
// Rendering Scope
// =============================================================================

@(private = "file")
to_raylib_camera :: proc(camera: ^Camera) -> rl.Camera3D {
    position := camera.position
    target := camera.target
    up := camera.up

    if camera.trauma > 0.0 || linalg.length2(camera.shake_offset) > 0.0 || linalg.length2(camera.shake_rotation) > 0.0 {
        forward := target - position
        distance := linalg.length(forward)

        if distance > 0.0001 {
            forward = forward / distance
            right := linalg.normalize(linalg.cross(forward, up))
            local_up := linalg.normalize(linalg.cross(right, forward))

            shaken_position := position + (right * camera.shake_offset.x + local_up * camera.shake_offset.y + forward * camera.shake_offset.z)

            pitch_rotation := camera.shake_rotation.x
            yaw_rotation := camera.shake_rotation.y
            roll_rotation := camera.shake_rotation.z

            shaken_forward := linalg.normalize(forward + right * math.tan(yaw_rotation) + local_up * math.tan(pitch_rotation))

            cos_roll := math.cos(roll_rotation)
            sin_roll := math.sin(roll_rotation)
            shaken_up := linalg.normalize(local_up * cos_roll + right * sin_roll)

            return rl.Camera3D{position = shaken_position, target = shaken_position + shaken_forward * distance, up = shaken_up, fovy = camera.field_of_view_y, projection = rl.CameraProjection(camera.projection)}
        }
    }

    return rl.Camera3D{position = position, target = target, up = up, fovy = camera.field_of_view_y, projection = rl.CameraProjection(camera.projection)}
}

@(private)
camera_get_raylib_camera :: proc(handle: Camera_Handle = {}) -> (raylib_camera: rl.Camera3D, exists: bool) {
    if camera, found := resolve_camera(handle); found {
        return to_raylib_camera(camera), true
    }

    return {}, false
}

begin_camera :: proc(handle: Camera_Handle = {}) {
    if camera, exists := resolve_camera(handle); exists {
        rlgl.SetClipPlanes(f64(camera.near_plane), f64(camera.far_plane))
        raylib_camera := to_raylib_camera(camera)
        _camera_manager.is_rendering = true
        rl.BeginMode3D(raylib_camera)
    }
}

end_camera :: proc() {
    if !_camera_manager.is_rendering {
        return
    }

    rl.EndMode3D()
    _camera_manager.is_rendering = false
}

// =============================================================================
// Unregistration
// =============================================================================

unregister_camera_by_handle :: proc(handle: Camera_Handle) -> bool {
    if !_camera_manager.is_initialised {
        return false
    }

    if _camera_manager.is_rendering {
        log.warn("Cannot unregister a camera while a 3D camera pass is active")
        return false
    }

    main_handle, has_main := registry_get_handle(&_camera_manager.registry, resource_hash(ENGINE_NAMESPACE + ":main_camera"))
    if has_main && handle == main_handle {
        log.warn("Cannot unregister the default main camera")
        return false
    }

    removed := registry_remove(&_camera_manager.registry, handle)
    if removed && handle == _camera_manager.active_camera {
        _camera_manager.active_camera = has_main ? main_handle : Camera_Handle{}
    }

    return removed
}

unregister_camera_by_resource_id :: proc(resource_id: string) -> bool {
    if !_camera_manager.is_initialised {
        return false
    }

    handle, exists := get_camera_handle(resource_id)
    if !exists {
        return false
    }

    return unregister_camera_by_handle(handle)
}

unregister_camera :: proc {
    unregister_camera_by_handle,
    unregister_camera_by_resource_id,
}

// =============================================================================
// Raycasting & Coordinate Transformations
// =============================================================================

camera_get_mouse_ray :: proc(mouse_position: Vector2, handle: Camera_Handle = {}) -> Ray {
    if raylib_camera, exists := camera_get_raylib_camera(handle); exists {
        raylib_ray := rl.GetScreenToWorldRay(mouse_position, raylib_camera)

        return {raylib_ray.position, raylib_ray.direction}
    }

    return {}
}

camera_world_to_screen :: proc(world_position: Vector3, handle: Camera_Handle = {}) -> Vector2 {
    if raylib_camera, exists := camera_get_raylib_camera(handle); exists {
        return rl.GetWorldToScreen(world_position, raylib_camera)
    }

    return {0.0, 0.0}
}

// =============================================================================
// Fast Accessors
// =============================================================================

camera_set_position_by_handle :: proc(handle: Camera_Handle, position: Vector3, instant: bool = false) {
    if camera, exists := registry_get(&_camera_manager.registry, handle); exists {
        camera.desired_position = position
        if instant || camera.smoothing <= 0.0 {
            camera.position = position
        }

        camera_sync_angles(camera)
    }
}

camera_set_position_active :: proc(position: Vector3, instant: bool = false) {
    camera_set_position_by_handle(_camera_manager.active_camera, position, instant)
}

camera_set_position :: proc {
    camera_set_position_by_handle,
    camera_set_position_active,
}

camera_set_target_by_handle :: proc(handle: Camera_Handle, target: Vector3, instant: bool = false) {
    if camera, exists := registry_get(&_camera_manager.registry, handle); exists {
        camera.desired_target = target
        if instant || camera.smoothing <= 0.0 {
            camera.target = target
        }

        camera_sync_angles(camera)
    }
}

camera_set_target_active :: proc(target: Vector3, instant: bool = false) {
    camera_set_target_by_handle(_camera_manager.active_camera, target, instant)
}

camera_set_target :: proc {
    camera_set_target_by_handle,
    camera_set_target_active,
}

camera_set_speed :: proc(move_speed: f32, sprint_multiplier: f32 = 2.5, handle: Camera_Handle = {}) {
    if camera, exists := resolve_camera(handle); exists {
        camera.move_speed = max(0.0, move_speed)
        camera.sprint_multiplier = max(1.0, sprint_multiplier)
    }
}

camera_set_sensitivity :: proc(sensitivity: f32, handle: Camera_Handle = {}) {
    if camera, exists := resolve_camera(handle); exists {
        camera.mouse_sensitivity = max(0.0001, sensitivity)
    }
}

camera_set_smoothing :: proc(smoothing: f32, handle: Camera_Handle = {}) {
    if camera, exists := resolve_camera(handle); exists {
        camera.smoothing = max(0.0, smoothing)
    }
}

camera_set_fov_by_handle :: proc(handle: Camera_Handle, field_of_view_y: f32) {
    if camera, exists := registry_get(&_camera_manager.registry, handle); exists {
        camera.field_of_view_y = clamp(field_of_view_y, 10.0, 160.0)
    }
}

camera_set_fov_active :: proc(field_of_view_y: f32) {
    camera_set_fov_by_handle(_camera_manager.active_camera, field_of_view_y)
}

camera_set_fov :: proc {
    camera_set_fov_by_handle,
    camera_set_fov_active,
}

camera_get_fov :: proc(handle: Camera_Handle = {}) -> f32 {
    if camera, exists := resolve_camera(handle); exists {
        return camera.field_of_view_y
    }

    return 60.0
}

camera_set_mode_by_handle :: proc(handle: Camera_Handle, mode: Camera_Mode) {
    if camera, exists := registry_get(&_camera_manager.registry, handle); exists {
        camera.mode = mode
        camera_sync_angles(camera)
    }
}

camera_set_mode_active :: proc(mode: Camera_Mode) {
    camera_set_mode_by_handle(_camera_manager.active_camera, mode)
}

camera_set_mode :: proc {
    camera_set_mode_by_handle,
    camera_set_mode_active,
}

camera_get_mode :: proc(handle: Camera_Handle = {}) -> Camera_Mode {
    if camera, exists := resolve_camera(handle); exists {
        return camera.mode
    }

    return .Custom
}

camera_set_controls_enabled_by_handle :: proc(handle: Camera_Handle, enabled: bool) {
    if camera, exists := registry_get(&_camera_manager.registry, handle); exists {
        camera.enable_controls = enabled
    }
}

camera_set_controls_enabled_active :: proc(enabled: bool) {
    camera_set_controls_enabled_by_handle(_camera_manager.active_camera, enabled)
}

camera_set_controls_enabled :: proc {
    camera_set_controls_enabled_by_handle,
    camera_set_controls_enabled_active,
}

camera_is_controls_enabled :: proc(handle: Camera_Handle = {}) -> bool {
    if camera, exists := resolve_camera(handle); exists {
        return camera.enable_controls
    }

    return false
}

camera_set_clip_planes_by_handle :: proc(handle: Camera_Handle, near_plane: f32, far_plane: f32) {
    if camera, exists := registry_get(&_camera_manager.registry, handle); exists {
        clamped_near := max(0.001, near_plane)
        camera.near_plane = clamped_near
        camera.far_plane = max(clamped_near + 0.1, far_plane)
    }
}

camera_set_clip_planes_active :: proc(near_plane: f32, far_plane: f32) {
    camera_set_clip_planes_by_handle(_camera_manager.active_camera, near_plane, far_plane)
}

camera_set_clip_planes :: proc {
    camera_set_clip_planes_by_handle,
    camera_set_clip_planes_active,
}

camera_get_clip_planes :: proc(handle: Camera_Handle = {}) -> (near_plane: f32, far_plane: f32) {
    if camera, exists := resolve_camera(handle); exists {
        return camera.near_plane, camera.far_plane
    }

    return 0.05, 1000.0
}

@(private = "file")
make_plane :: #force_inline proc(normal: Vector3, point_on_plane: Vector3) -> Vector4 {
    unit_normal := linalg.normalize(normal)
    return Vector4{unit_normal.x, unit_normal.y, unit_normal.z, -linalg.dot(unit_normal, point_on_plane)}
}

camera_get_frustum :: proc(handle: Camera_Handle = {}) -> Frustum {
    camera, exists := resolve_camera(handle)
    if !exists {
        return {}
    }

    raylib_camera := to_raylib_camera(camera)
    position := raylib_camera.position
    forward := safe_normalise_vector3(raylib_camera.target - position, {0.0, 0.0, -1.0})
    right := safe_normalise_vector3(linalg.cross(forward, raylib_camera.up), {1.0, 0.0, 0.0})
    up := linalg.normalize(linalg.cross(right, forward))

    viewport_width, viewport_height := get_window_render_size()
    if canvas_is_rendering() {
        virtual_width, virtual_height := canvas_get_dimensions()
        if virtual_width > 0 && virtual_height > 0 {
            viewport_width = f32(virtual_width)
            viewport_height = f32(virtual_height)
        }
    }

    aspect_ratio := viewport_height > 0.0 ? (viewport_width / viewport_height) : (16.0 / 9.0)
    near_plane := camera.near_plane
    far_plane := camera.far_plane

    frustum: Frustum
    frustum.planes[0] = make_plane(forward, position + forward * near_plane)
    frustum.planes[1] = make_plane(-forward, position + forward * far_plane)

    if camera.projection == .Perspective {
        half_vertical := math.tan(camera.field_of_view_y * 0.5 * math.RAD_PER_DEG)
        half_horizontal := half_vertical * aspect_ratio

        frustum.planes[2] = make_plane(linalg.cross(forward - right * half_horizontal, up), position)
        frustum.planes[3] = make_plane(linalg.cross(up, forward + right * half_horizontal), position)
        frustum.planes[4] = make_plane(linalg.cross(right, forward - up * half_vertical), position)
        frustum.planes[5] = make_plane(linalg.cross(forward + up * half_vertical, right), position)
    } else {
        half_height := camera.field_of_view_y * 0.5
        half_width := half_height * aspect_ratio

        frustum.planes[2] = make_plane(right, position - right * half_width)
        frustum.planes[3] = make_plane(-right, position + right * half_width)
        frustum.planes[4] = make_plane(up, position - up * half_height)
        frustum.planes[5] = make_plane(-up, position + up * half_height)
    }

    return frustum
}

// =============================================================================
// Private Helpers
// =============================================================================

@(private = "file")
resolve_camera :: #force_inline proc(handle: Camera_Handle = {}) -> (^Camera, bool) {
    active_handle := handle.generation > 0 ? handle : _camera_manager.active_camera
    return registry_get(&_camera_manager.registry, active_handle)
}

@(private = "file")
make_camera_struct :: proc(position: Vector3, target: Vector3, field_of_view_y: f32, mode: Camera_Mode, projection: Camera_Projection, orbit_distance: f32, orbit_maximum_distance: f32) -> Camera {
    camera := Camera {
        position               = position,
        target                 = target,
        desired_position       = position,
        desired_target         = target,
        up                     = {0.0, 1.0, 0.0},
        field_of_view_y        = field_of_view_y,
        near_plane             = 0.05,
        far_plane              = 1000.0,
        projection             = projection,
        mode                   = mode,
        move_speed             = 10.0,
        sprint_multiplier      = 2.5,
        mouse_sensitivity      = 0.0025,
        smoothing              = 0.0,
        orbit_distance         = orbit_distance,
        orbit_minimum_distance = 1.0,
        orbit_maximum_distance = orbit_maximum_distance,
        enable_controls        = true,
        trauma                 = 0.0,
        trauma_decay           = 1.4,
        maximum_shake_offset   = {0.4, 0.4, 0.2},
        maximum_shake_rotation = {4.0, 4.0, 2.5},
        shake_offset           = {0.0, 0.0, 0.0},
        shake_rotation         = {0.0, 0.0, 0.0},
    }

    camera_sync_angles(&camera)
    return camera
}

@(private = "file")
apply_camera_mouse_look :: #force_inline proc(camera: ^Camera, yaw_sign: f32, pitch_sign: f32) {
    PITCH_LIMIT :: 89.0 * math.RAD_PER_DEG

    mouse_delta := get_mouse_delta()
    camera.yaw += mouse_delta.x * camera.mouse_sensitivity * yaw_sign
    camera.pitch = clamp(camera.pitch + mouse_delta.y * camera.mouse_sensitivity * pitch_sign, -PITCH_LIMIT, PITCH_LIMIT)
}

@(private = "file")
spherical_camera_forward :: #force_inline proc(camera: ^Camera) -> Vector3 {
    return linalg.normalize(Vector3{math.cos(camera.pitch) * math.sin(camera.yaw), math.sin(camera.pitch), -math.cos(camera.pitch) * math.cos(camera.yaw)})
}

@(private = "file")
safe_normalise_vector3 :: #force_inline proc(vector: Vector3, fallback: Vector3) -> Vector3 {
    length := linalg.length(vector)
    if length > 0.0001 {
        return vector / length
    }

    return fallback
}
