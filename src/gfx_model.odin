package slate

import "core:math"
import "core:path/filepath"
import "core:slice"
import "core:strconv"
import "core:strings"

import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

import "log"

// =============================================================================
// Constants
// =============================================================================

@(private = "file")
DEFAULT_MODEL_ANIMATION_FPS :: 30.0

@(private = "file")
RL_MESH_BUFFER_POSITION :: 0

@(private = "file")
RL_MESH_BUFFER_TEXCOORD :: 1

@(private = "file")
RL_MESH_BUFFER_NORMAL :: 2

@(private = "file")
RL_MESH_BUFFER_COLOUR :: 3

@(private = "file")
RL_MESH_BUFFER_INDICES :: 6

// =============================================================================
// Types & Handles
// =============================================================================

Material_Map :: enum i32 {
    Albedo    = i32(rl.MaterialMapIndex.ALBEDO),
    Metalness = i32(rl.MaterialMapIndex.METALNESS),
    Normal    = i32(rl.MaterialMapIndex.NORMAL),
    Roughness = i32(rl.MaterialMapIndex.ROUGHNESS),
    Occlusion = i32(rl.MaterialMapIndex.OCCLUSION),
    Emission  = i32(rl.MaterialMapIndex.EMISSION),
    Height    = i32(rl.MaterialMapIndex.HEIGHT),
}

@(private = "file")
Applied_Animation_Pose :: struct {
    is_set:       bool,
    is_blended:   bool,
    animation_a:  int,
    frame_a:      f32,
    animation_b:  int,
    frame_b:      f32,
    blend_factor: f32,
}

@(private)
Model_Asset :: struct {
    model:              rl.Model,
    animations:         []rl.ModelAnimation,
    animation_count:    int,
    animation_map:      map[string]int,
    animation_fps:      f32,
    bounds:             Bounding_Box,
    override_textures:  [dynamic]rl.Texture2D,
    shared_texture_ids: [dynamic]u32,
    mesh_capacities:    [dynamic]Mesh_Buffer_Capacity,
    applied_pose:       Applied_Animation_Pose,
}

Model_Handle :: Handle(Model_Asset)

Model_Animator :: struct {
    model_handle:     Model_Handle,
    animation_index:  int,
    time:             f32,
    speed:            f32,
    fps:              f32,
    loop:             bool,
    paused:           bool,
    finished:         bool,
    blend_from_index: int,
    blend_from_time:  f32,
    blend_timer:      f32,
    blend_duration:   f32,
}

Mesh_Data :: struct {
    positions: []Vector3,
    uvs:       []Vector2,
    normals:   []Vector3,
    colours:   []Colour,
    indices:   []u16,
}

@(private = "file")
Mesh_Buffer_Capacity :: struct {
    vertex_capacity: int,
    index_capacity:  int,
    has_uvs:         bool,
    has_normals:     bool,
    has_colours:     bool,
    has_indices:     bool,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_model_manager: struct {
    is_initialised: bool,
    registry:       Registry(Model_Asset),
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
MODEL_SUBSYSTEM :: Subsystem {
    label      = "Models",
    init       = models_init,
    register   = models_register,
    fixed_step = nil,
    step       = nil,
    shutdown   = models_shutdown,
}

@(private = "file")
models_init :: proc() -> bool {
    if _model_manager.is_initialised {
        return true
    }

    registry_init(&_model_manager.registry, model_destroy)
    _model_manager.is_initialised = true

    return true
}

@(private = "file")
models_register :: proc() {
    register_asset_loader("models", DEFAULT_JSON_PIPELINE_FORMAT, model_loader, "Models")
}

@(private = "file")
models_shutdown :: proc() {
    if !_model_manager.is_initialised {
        return
    }

    registry_destroy(&_model_manager.registry)
    _model_manager.is_initialised = false
}

@(private = "file")
model_destroy :: proc(model_asset: ^Model_Asset) {
    if model_asset == nil {
        return
    }

    if len(model_asset.animations) > 0 {
        // UnloadModelAnimations frees C memory allocated by Raylib; do not delete() the slice view
        rl.UnloadModelAnimations(raw_data(model_asset.animations), i32(model_asset.animation_count))
        model_asset.animations = nil
        model_asset.animation_count = 0
    }

    if model_asset.animation_map != nil {
        for animation_name in model_asset.animation_map {
            delete(animation_name)
        }
        delete(model_asset.animation_map)
        model_asset.animation_map = nil
    }

    if model_asset.override_textures != nil {
        delete(model_asset.override_textures)
        model_asset.override_textures = nil
    }

    if model_asset.mesh_capacities != nil {
        delete(model_asset.mesh_capacities)
        model_asset.mesh_capacities = nil
    }

    if model_asset.model.meshCount > 0 || model_asset.model.materialCount > 0 {
        // Shaders assigned to models are owned by SHADER_SUBSYSTEM; reset to Raylib's
        // default shader ID so UnloadModel does not double-free shared shader programmes.
        if model_asset.model.materials != nil && model_asset.model.materialCount > 0 {
            default_shader_id := rlgl.GetShaderIdDefault()
            for index in 0 ..< int(model_asset.model.materialCount) {
                material := &model_asset.model.materials[index]
                if material.shader.id != default_shader_id {
                    material.shader.id = default_shader_id
                    material.shader.locs = nil
                }

                if material.maps != nil && len(model_asset.shared_texture_ids) > 0 {
                    for map_index in 0 ..< rl.MAX_MATERIAL_MAPS {
                        assigned_id := material.maps[map_index].texture.id
                        if assigned_id > 0 && slice.contains(model_asset.shared_texture_ids[:], assigned_id) {
                            material.maps[map_index].texture = {}
                        }
                    }
                }
            }
        }

        if model_asset.shared_texture_ids != nil {
            delete(model_asset.shared_texture_ids)
            model_asset.shared_texture_ids = nil
        }

        rl.UnloadModel(model_asset.model)
        model_asset.model = {}
    }
}

// =============================================================================
// Procedural Primitive Creation
// =============================================================================

model_create_from_mesh :: proc(resource_id: string, mesh: rl.Mesh, unlit: bool = false) -> Model_Handle {
    raylib_model := rl.LoadModelFromMesh(mesh)
    if !rl.IsModelValid(raylib_model) {
        log.errorf("Failed to create model from mesh for '%s'", resource_id)
        return {}
    }

    if !unlit {
        if lighting_shader_handle, shader_found := get_shader_handle(DEFAULT_LIGHTING_SHADER_RESOURCE_ID); shader_found {
            if raylib_shader, shader_success := shader_get_raylib_shader(lighting_shader_handle); shader_success {
                apply_shader_to_all_materials(&raylib_model, raylib_shader)
            }
        }
    }

    raylib_bounding_box := rl.GetModelBoundingBox(raylib_model)
    asset := Model_Asset {
        model = raylib_model,
        animation_fps = DEFAULT_MODEL_ANIMATION_FPS,
        bounds = Bounding_Box{minimum = raylib_bounding_box.min, maximum = raylib_bounding_box.max},
    }

    if len(resource_id) > 0 {
        model_hash := register_resource_id(resource_id)
        return registry_register(&_model_manager.registry, model_hash, asset)
    }

    return registry_register_anonymous(&_model_manager.registry, asset)
}

model_create_from_data :: proc(data: Mesh_Data, resource_id: string = "", unlit: bool = false, is_dynamic: bool = false) -> Model_Handle {
    raylib_mesh, capacity, build_success := build_and_upload_raylib_mesh(data, is_dynamic)
    if !build_success {
        return {}
    }

    handle := model_create_from_mesh(resource_id, raylib_mesh, unlit)
    if handle.generation == 0 {
        rl.UnloadMesh(raylib_mesh)
        return {}
    }

    if model_asset, exists := registry_get(&_model_manager.registry, handle); exists {
        append(&model_asset.mesh_capacities, capacity)
    }

    return handle
}

model_update_mesh :: proc(handle: Model_Handle, mesh_index: int, data: Mesh_Data, is_dynamic: bool = true) -> bool {
    model_asset, exists := registry_get(&_model_manager.registry, handle)
    if !exists || mesh_index < 0 || mesh_index >= int(model_asset.model.meshCount) {
        return false
    }

    mesh := &model_asset.model.meshes[mesh_index]
    vertex_count := len(data.positions)
    index_count := len(data.indices)

    if vertex_count == 0 {
        mesh.vertexCount = 0
        mesh.triangleCount = 0
        model_asset.bounds = {}
        return true
    }

    for len(model_asset.mesh_capacities) < int(model_asset.model.meshCount) {
        existing_mesh := &model_asset.model.meshes[len(model_asset.mesh_capacities)]
        existing_index_count := existing_mesh.indices != nil ? int(existing_mesh.triangleCount) * 3 : 0
        append(
            &model_asset.mesh_capacities,
            Mesh_Buffer_Capacity {
                vertex_capacity = int(existing_mesh.vertexCount),
                index_capacity = existing_index_count,
                has_uvs = existing_mesh.texcoords != nil,
                has_normals = existing_mesh.normals != nil,
                has_colours = existing_mesh.colors != nil,
                has_indices = existing_mesh.indices != nil,
            },
        )
    }

    capacity := &model_asset.mesh_capacities[mesh_index]
    has_uvs := len(data.uvs) == vertex_count
    has_normals := len(data.normals) == vertex_count
    has_colours := len(data.colours) == vertex_count
    has_indices := index_count > 0

    can_reuse_buffers :=
        mesh.vaoId > 0 &&
        vertex_count <= capacity.vertex_capacity &&
        index_count <= capacity.index_capacity &&
        has_uvs == capacity.has_uvs &&
        has_normals == capacity.has_normals &&
        has_colours == capacity.has_colours &&
        has_indices == capacity.has_indices

    if can_reuse_buffers {
        mesh.vertexCount = i32(vertex_count)
        mesh.triangleCount = has_indices ? i32(index_count / 3) : i32(vertex_count / 3)

        populate_raylib_mesh_buffers(mesh, data)

        rl.UpdateMeshBuffer(mesh^, RL_MESH_BUFFER_POSITION, raw_data(data.positions), i32(vertex_count * size_of(Vector3)), 0)
        if has_uvs {
            rl.UpdateMeshBuffer(mesh^, RL_MESH_BUFFER_TEXCOORD, raw_data(data.uvs), i32(vertex_count * size_of(Vector2)), 0)
        }
        if has_normals {
            rl.UpdateMeshBuffer(mesh^, RL_MESH_BUFFER_NORMAL, raw_data(data.normals), i32(vertex_count * size_of(Vector3)), 0)
        }
        if has_colours {
            rl.UpdateMeshBuffer(mesh^, RL_MESH_BUFFER_COLOUR, raw_data(data.colours), i32(vertex_count * size_of(Colour)), 0)
        }
        if has_indices && mesh.vboId != nil && mesh.vboId[RL_MESH_BUFFER_INDICES] > 0 {
            rlgl.UpdateVertexBufferElements(mesh.vboId[RL_MESH_BUFFER_INDICES], raw_data(data.indices), i32(index_count * size_of(u16)), 0)
        }
    } else {
        new_mesh, new_capacity, build_success := build_and_upload_raylib_mesh(data, is_dynamic)
        if !build_success {
            return false
        }

        rl.UnloadMesh(mesh^)
        mesh^ = new_mesh
        capacity^ = new_capacity
    }

    raylib_bounding_box := rl.GetModelBoundingBox(model_asset.model)
    model_asset.bounds = Bounding_Box {
        minimum = raylib_bounding_box.min,
        maximum = raylib_bounding_box.max,
    }

    return true
}

model_create_cube :: proc(resource_id: string, width: f32 = 1.0, height: f32 = 1.0, length: f32 = 1.0, unlit: bool = false) -> Model_Handle {
    return model_create_from_mesh(resource_id, rl.GenMeshCube(width, height, length), unlit)
}

model_create_sphere :: proc(resource_id: string, radius: f32 = 0.5, rings: int = 16, slices: int = 16, unlit: bool = false) -> Model_Handle {
    return model_create_from_mesh(resource_id, rl.GenMeshSphere(radius, i32(max(rings, 3)), i32(max(slices, 3))), unlit)
}

model_create_plane :: proc(resource_id: string, width: f32 = 10.0, length: f32 = 10.0, subdivisions_x: int = 1, subdivisions_z: int = 1, unlit: bool = false) -> Model_Handle {
    return model_create_from_mesh(resource_id, rl.GenMeshPlane(width, length, i32(max(subdivisions_x, 1)), i32(max(subdivisions_z, 1))), unlit)
}

model_create_cylinder :: proc(resource_id: string, radius: f32 = 0.5, height: f32 = 2.0, slices: int = 16, unlit: bool = false) -> Model_Handle {
    return model_create_from_mesh(resource_id, rl.GenMeshCylinder(radius, height, i32(max(slices, 3))), unlit)
}

// =============================================================================
// Unregistration
// =============================================================================

unregister_model_by_handle :: proc(handle: Model_Handle) -> bool {
    if !_model_manager.is_initialised {
        return false
    }

    return registry_remove(&_model_manager.registry, handle)
}

unregister_model_by_resource_id :: proc(resource_id: string) -> bool {
    if !_model_manager.is_initialised {
        return false
    }

    return registry_remove(&_model_manager.registry, resource_hash(resource_id))
}

unregister_model :: proc {
    unregister_model_by_handle,
    unregister_model_by_resource_id,
}

// =============================================================================
// Public Handle Retrieval & Inspection
// =============================================================================

get_model_handle :: #force_inline proc(resource_id: string) -> (Model_Handle, bool) #optional_ok {
    return registry_get_handle(&_model_manager.registry, resource_id)
}

model_is_valid :: #force_inline proc(handle: Model_Handle) -> bool {
    _, exists := registry_get(&_model_manager.registry, handle)

    return exists
}

model_get_bounds :: proc(handle: Model_Handle) -> (bounds: Bounding_Box, exists: bool) {
    if model_asset, found := registry_get(&_model_manager.registry, handle); found {
        return model_asset.bounds, true
    }

    return {}, false
}

model_get_mesh_count :: proc(handle: Model_Handle) -> int {
    if model_asset, found := registry_get(&_model_manager.registry, handle); found {
        return int(model_asset.model.meshCount)
    }

    return 0
}

model_get_material_count :: proc(handle: Model_Handle) -> int {
    if model_asset, found := registry_get(&_model_manager.registry, handle); found {
        return int(model_asset.model.materialCount)
    }

    return 0
}

model_get_animation_count :: proc(handle: Model_Handle) -> int {
    if model_asset, found := registry_get(&_model_manager.registry, handle); found {
        return model_asset.animation_count
    }

    return 0
}

model_has_animation :: proc(handle: Model_Handle, animation_name: string) -> bool {
    _, exists := model_get_animation_index(handle, animation_name)

    return exists
}

model_get_animation_index :: proc(handle: Model_Handle, animation_name: string) -> (animation_index: int, exists: bool) {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found || model_asset.animation_map == nil {
        return -1, false
    }

    return resolve_animation_index_by_name(model_asset, animation_name)
}

model_get_animation_name :: proc(handle: Model_Handle, animation_index: int) -> (animation_name: string, exists: bool) {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found || animation_index < 0 || animation_index >= model_asset.animation_count {
        return "", false
    }

    if model_asset.animation_map != nil {
        for name, mapped_index in model_asset.animation_map {
            if mapped_index == animation_index {
                return name, true
            }
        }
    }

    return "", false
}

model_get_animation_keyframe_count :: proc(handle: Model_Handle, animation_index: int) -> int {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found || animation_index < 0 || animation_index >= model_asset.animation_count {
        return 0
    }

    return int(model_asset.animations[animation_index].keyframeCount)
}

model_get_animation_duration_by_index :: proc(handle: Model_Handle, animation_index: int, fps: f32 = 0.0) -> f32 {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found || animation_index < 0 || animation_index >= model_asset.animation_count {
        return 0.0
    }

    return calculate_animation_duration(&model_asset.animations[animation_index], fps > 0.0 ? fps : model_asset.animation_fps)
}

model_get_animation_duration_by_name :: proc(handle: Model_Handle, animation_name: string, fps: f32 = 0.0) -> f32 {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found {
        return 0.0
    }

    animation_index, exists := resolve_animation_index_by_name(model_asset, animation_name)
    if !exists {
        return 0.0
    }

    return calculate_animation_duration(&model_asset.animations[animation_index], fps > 0.0 ? fps : model_asset.animation_fps)
}

model_get_animation_duration :: proc {
    model_get_animation_duration_by_index,
    model_get_animation_duration_by_name,
}

// =============================================================================
// Shader & Material Configuration
// =============================================================================

model_set_shader :: proc(handle: Model_Handle, shader_handle: Shader_Handle) {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found {
        return
    }

    raylib_shader, shader_found := shader_get_raylib_shader(shader_handle)
    if !shader_found {
        return
    }

    apply_shader_to_all_materials(&model_asset.model, raylib_shader)
}

model_set_material_shader :: proc(handle: Model_Handle, material_index: int, shader_handle: Shader_Handle) {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found || material_index < 0 || material_index >= int(model_asset.model.materialCount) {
        return
    }

    raylib_shader, shader_found := shader_get_raylib_shader(shader_handle)
    if !shader_found {
        return
    }

    model_asset.model.materials[material_index].shader = raylib_shader
}

model_set_material_atlas_page :: proc(handle: Model_Handle, material_index: int, page_index: int, map_type: Material_Map = .Albedo) -> bool {
    texture_handle, found := atlas_get_page_texture_handle(page_index)
    if !found {
        return false
    }

    return model_set_material_texture_by_handle(handle, material_index, texture_handle, map_type)
}

model_set_mesh_material :: proc(handle: Model_Handle, mesh_index: int, material_index: int) {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found || mesh_index < 0 || mesh_index >= int(model_asset.model.meshCount) || material_index < 0 || material_index >= int(model_asset.model.materialCount) {
        return
    }

    rl.SetModelMeshMaterial(&model_asset.model, i32(mesh_index), i32(material_index))
}

model_set_material_colour :: proc(handle: Model_Handle, material_index: int, colour: Colour, map_type: Material_Map = .Albedo) {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found || material_index < 0 || material_index >= int(model_asset.model.materialCount) {
        return
    }

    model_asset.model.materials[material_index].maps[rl.MaterialMapIndex(map_type)].color = colour
}

model_set_material_texture_by_handle :: proc(handle: Model_Handle, material_index: int, texture_handle: Texture_Handle, map_type: Material_Map = .Albedo) -> bool {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found || material_index < 0 || material_index >= int(model_asset.model.materialCount) {
        return false
    }

    raylib_texture, texture_found := texture_get_raylib_texture(texture_handle)
    if !texture_found {
        return false
    }

    assign_shared_material_texture(model_asset, material_index, raylib_texture, rl.MaterialMapIndex(map_type))
    return true
}

model_set_material_texture_by_resource_id :: proc(handle: Model_Handle, material_index: int, texture_resource_id: string, map_type: Material_Map = .Albedo) -> bool {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found || material_index < 0 || material_index >= int(model_asset.model.materialCount) {
        return false
    }

    if texture_handle, exists := get_texture_handle(texture_resource_id); exists {
        if raylib_texture, texture_found := texture_get_raylib_texture(texture_handle); texture_found {
            assign_shared_material_texture(model_asset, material_index, raylib_texture, rl.MaterialMapIndex(map_type))
            return true
        }
    }

    return assign_material_texture_from_vfs(model_asset, material_index, texture_resource_id, rl.MaterialMapIndex(map_type))
}

model_set_material_texture :: proc {
    model_set_material_texture_by_handle,
    model_set_material_texture_by_resource_id,
}

// =============================================================================
// Stateless Animation Evaluation & Pose Application
// =============================================================================

model_evaluate_animation_by_index :: proc(handle: Model_Handle, animation_index: int, time: f32 = -1.0, loop: bool = true, fps: f32 = 0.0) -> (frame: f32, finished: bool) {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found || animation_index < 0 || animation_index >= model_asset.animation_count {
        return 0.0, true
    }

    animation_time := time >= 0.0 ? time : f32(get_time())
    effective_fps := fps > 0.0 ? fps : model_asset.animation_fps

    return evaluate_animation_frame(&model_asset.animations[animation_index], animation_time, effective_fps, loop)
}

model_evaluate_animation_by_name :: proc(handle: Model_Handle, animation_name: string, time: f32 = -1.0, loop: bool = true, fps: f32 = 0.0) -> (frame: f32, finished: bool) {
    model_asset, found := registry_get(&_model_manager.registry, handle)
    if !found {
        return 0.0, true
    }

    animation_index, exists := resolve_animation_index_by_name(model_asset, animation_name)
    if !exists {
        return 0.0, true
    }

    animation_time := time >= 0.0 ? time : f32(get_time())
    effective_fps := fps > 0.0 ? fps : model_asset.animation_fps

    return evaluate_animation_frame(&model_asset.animations[animation_index], animation_time, effective_fps, loop)
}

model_evaluate_animation :: proc {
    model_evaluate_animation_by_index,
    model_evaluate_animation_by_name,
}

model_apply_animation_by_index :: proc(handle: Model_Handle, animation_index: int, frame: f32) {
    if model_asset, found := registry_get(&_model_manager.registry, handle); found {
        apply_animation_pose_impl(model_asset, animation_index, frame)
    }
}

model_apply_animation_by_name :: proc(handle: Model_Handle, animation_name: string, frame: f32) {
    if model_asset, found := registry_get(&_model_manager.registry, handle); found {
        if animation_index, exists := resolve_animation_index_by_name(model_asset, animation_name); exists {
            apply_animation_pose_impl(model_asset, animation_index, frame)
        }
    }
}

model_apply_animation :: proc {
    model_apply_animation_by_index,
    model_apply_animation_by_name,
}

model_apply_animation_blend_by_index :: proc(handle: Model_Handle, animation_a: int, frame_a: f32, animation_b: int, frame_b: f32, blend_factor: f32) {
    if model_asset, found := registry_get(&_model_manager.registry, handle); found {
        apply_animation_blend_impl(model_asset, animation_a, frame_a, animation_b, frame_b, blend_factor)
    }
}

model_apply_animation_blend_by_name :: proc(handle: Model_Handle, animation_a: string, frame_a: f32, animation_b: string, frame_b: f32, blend_factor: f32) {
    if model_asset, found := registry_get(&_model_manager.registry, handle); found {
        index_a, exists_a := resolve_animation_index_by_name(model_asset, animation_a)
        index_b, exists_b := resolve_animation_index_by_name(model_asset, animation_b)
        if exists_a && exists_b {
            apply_animation_blend_impl(model_asset, index_a, frame_a, index_b, frame_b, blend_factor)
        }
    }
}

model_apply_animation_blend :: proc {
    model_apply_animation_blend_by_index,
    model_apply_animation_blend_by_name,
}

// =============================================================================
// Per-Instance Model Animator (Decoupled Playback State)
// =============================================================================

model_animator_init_by_index :: proc(handle: Model_Handle, animation_index: int = 0, loop: bool = true, speed: f32 = 1.0, fps: f32 = 0.0) -> Model_Animator {
    resolved_index := -1
    if model_asset, found := registry_get(&_model_manager.registry, handle); found && model_asset.animation_count > 0 {
        resolved_index = clamp(animation_index, 0, model_asset.animation_count - 1)
    }

    return Model_Animator{model_handle = handle, animation_index = resolved_index, time = 0.0, speed = speed, fps = fps, loop = loop, paused = false, finished = false, blend_from_index = -1}
}

model_animator_init_by_name :: proc(handle: Model_Handle, animation_name: string, loop: bool = true, speed: f32 = 1.0, fps: f32 = 0.0) -> Model_Animator {
    resolved_index := -1
    if model_asset, found := registry_get(&_model_manager.registry, handle); found {
        if index, exists := resolve_animation_index_by_name(model_asset, animation_name); exists {
            resolved_index = index
        }
    }

    return Model_Animator{model_handle = handle, animation_index = resolved_index, time = 0.0, speed = speed, fps = fps, loop = loop, paused = false, finished = false, blend_from_index = -1}
}

model_animator_init :: proc {
    model_animator_init_by_index,
    model_animator_init_by_name,
}

model_animator_play_by_index :: proc(animator: ^Model_Animator, animation_index: int, loop: bool = true, blend_duration: f32 = 0.0, restart: bool = false) {
    if animator == nil {
        return
    }

    model_asset, found := registry_get(&_model_manager.registry, animator.model_handle)
    if !found || animation_index < 0 || animation_index >= model_asset.animation_count {
        return
    }

    play_animator_index_impl(animator, animation_index, loop, blend_duration, restart)
}

model_animator_play_by_name :: proc(animator: ^Model_Animator, animation_name: string, loop: bool = true, blend_duration: f32 = 0.0, restart: bool = false) {
    if animator == nil {
        return
    }

    model_asset, found := registry_get(&_model_manager.registry, animator.model_handle)
    if !found {
        return
    }

    animation_index, exists := resolve_animation_index_by_name(model_asset, animation_name)
    if !exists {
        return
    }

    play_animator_index_impl(animator, animation_index, loop, blend_duration, restart)
}

model_animator_play :: proc {
    model_animator_play_by_index,
    model_animator_play_by_name,
}

model_animator_stop :: proc(animator: ^Model_Animator) {
    if animator == nil {
        return
    }

    animator.time = 0.0
    animator.paused = true
    animator.finished = false
    animator.blend_from_index = -1
    animator.blend_timer = 0.0
    animator.blend_duration = 0.0
}

model_animator_pause :: proc(animator: ^Model_Animator) {
    if animator != nil {
        animator.paused = true
    }
}

model_animator_resume :: proc(animator: ^Model_Animator) {
    if animator != nil {
        animator.paused = false
    }
}

model_animator_set_speed :: proc(animator: ^Model_Animator, speed: f32) {
    if animator != nil {
        animator.speed = speed
    }
}

model_animator_set_loop :: proc(animator: ^Model_Animator, loop: bool) {
    if animator != nil {
        animator.loop = loop
        if loop {
            animator.finished = false
        }
    }
}

model_animator_update :: proc(animator: ^Model_Animator, delta_time: f32) {
    if animator == nil || animator.paused || delta_time <= 0.0 {
        return
    }

    model_asset, found := registry_get(&_model_manager.registry, animator.model_handle)
    if !found || animator.animation_index < 0 || animator.animation_index >= model_asset.animation_count {
        return
    }

    animator.time = max(0.0, animator.time + delta_time * animator.speed)

    effective_fps := animator.fps > 0.0 ? animator.fps : model_asset.animation_fps
    animation := &model_asset.animations[animator.animation_index]
    _, finished := evaluate_animation_frame(animation, animator.time, effective_fps, animator.loop)
    animator.finished = finished

    if !animator.loop && finished {
        animator.time = calculate_animation_duration(animation, effective_fps)
    }

    if animator.blend_from_index >= 0 && animator.blend_duration > 0.0 {
        animator.blend_from_time = max(0.0, animator.blend_from_time + delta_time * animator.speed)
        animator.blend_timer += delta_time

        if animator.blend_timer >= animator.blend_duration {
            animator.blend_from_index = -1
            animator.blend_duration = 0.0
            animator.blend_timer = 0.0
        }
    }
}

model_animator_get_frame :: proc(animator: ^Model_Animator) -> f32 {
    if animator == nil {
        return 0.0
    }

    model_asset, found := registry_get(&_model_manager.registry, animator.model_handle)
    if !found || animator.animation_index < 0 || animator.animation_index >= model_asset.animation_count {
        return 0.0
    }

    effective_fps := animator.fps > 0.0 ? animator.fps : model_asset.animation_fps
    frame, _ := evaluate_animation_frame(&model_asset.animations[animator.animation_index], animator.time, effective_fps, animator.loop)

    return frame
}

model_animator_get_animation :: proc(animator: ^Model_Animator) -> int {
    return animator != nil ? animator.animation_index : -1
}

model_animator_is_finished :: proc(animator: ^Model_Animator) -> bool {
    return animator != nil ? animator.finished : true
}

// =============================================================================
// Public Drawing (Static, Stateless Pose, & Animated)
// =============================================================================

draw_model_by_handle :: proc(handle: Model_Handle, position: Vector3, scale: f32 = 1.0, tint: Colour = WHITE) {
    if model_asset, exists := registry_get(&_model_manager.registry, handle); exists {
        rl.DrawModel(model_asset.model, position, scale, tint)
    } else {
        log.errorf("Handle %v is invalid or stale", handle)
    }
}

draw_model_by_resource_id :: proc(resource_id: string, position: Vector3, scale: f32 = 1.0, tint: Colour = WHITE) {
    if model_asset, exists := registry_get(&_model_manager.registry, resource_id); exists {
        rl.DrawModel(model_asset.model, position, scale, tint)
    } else {
        log.errorf("'%s' not found", resource_id)
    }
}

draw_model_by_hash :: proc(hash: Resource_Hash, position: Vector3, scale: f32 = 1.0, tint: Colour = WHITE) {
    if model_asset, exists := registry_get(&_model_manager.registry, hash); exists {
        rl.DrawModel(model_asset.model, position, scale, tint)
    }
}

draw_model :: proc {
    draw_model_by_handle,
    draw_model_by_resource_id,
    draw_model_by_hash,
}

draw_model_ex_by_handle :: proc(handle: Model_Handle, position: Vector3, rotation_axis: Vector3 = {0.0, 1.0, 0.0}, rotation_angle: f32 = 0.0, scale: Vector3 = {1.0, 1.0, 1.0}, tint: Colour = WHITE) {
    if model_asset, exists := registry_get(&_model_manager.registry, handle); exists {
        rl.DrawModelEx(model_asset.model, position, rotation_axis, rotation_angle, scale, tint)
    } else {
        log.errorf("Handle %v is invalid or stale", handle)
    }
}

draw_model_ex_by_resource_id :: proc(resource_id: string, position: Vector3, rotation_axis: Vector3 = {0.0, 1.0, 0.0}, rotation_angle: f32 = 0.0, scale: Vector3 = {1.0, 1.0, 1.0}, tint: Colour = WHITE) {
    if model_asset, exists := registry_get(&_model_manager.registry, resource_id); exists {
        rl.DrawModelEx(model_asset.model, position, rotation_axis, rotation_angle, scale, tint)
    } else {
        log.errorf("'%s' not found", resource_id)
    }
}

draw_model_ex_by_hash :: proc(hash: Resource_Hash, position: Vector3, rotation_axis: Vector3 = {0.0, 1.0, 0.0}, rotation_angle: f32 = 0.0, scale: Vector3 = {1.0, 1.0, 1.0}, tint: Colour = WHITE) {
    if model_asset, exists := registry_get(&_model_manager.registry, hash); exists {
        rl.DrawModelEx(model_asset.model, position, rotation_axis, rotation_angle, scale, tint)
    }
}

draw_model_ex :: proc {
    draw_model_ex_by_handle,
    draw_model_ex_by_resource_id,
    draw_model_ex_by_hash,
}

draw_model_wires_by_handle :: proc(handle: Model_Handle, position: Vector3, rotation_axis: Vector3 = {0.0, 1.0, 0.0}, rotation_angle: f32 = 0.0, scale: Vector3 = {1.0, 1.0, 1.0}, tint: Colour = WHITE) {
    if model_asset, exists := registry_get(&_model_manager.registry, handle); exists {
        rl.DrawModelWiresEx(model_asset.model, position, rotation_axis, rotation_angle, scale, tint)
    }
}

draw_model_wires_by_resource_id :: proc(resource_id: string, position: Vector3, rotation_axis: Vector3 = {0.0, 1.0, 0.0}, rotation_angle: f32 = 0.0, scale: Vector3 = {1.0, 1.0, 1.0}, tint: Colour = WHITE) {
    if model_asset, exists := registry_get(&_model_manager.registry, resource_id); exists {
        rl.DrawModelWiresEx(model_asset.model, position, rotation_axis, rotation_angle, scale, tint)
    }
}

draw_model_wires_by_hash :: proc(hash: Resource_Hash, position: Vector3, rotation_axis: Vector3 = {0.0, 1.0, 0.0}, rotation_angle: f32 = 0.0, scale: Vector3 = {1.0, 1.0, 1.0}, tint: Colour = WHITE) {
    if model_asset, exists := registry_get(&_model_manager.registry, hash); exists {
        rl.DrawModelWiresEx(model_asset.model, position, rotation_axis, rotation_angle, scale, tint)
    }
}

draw_model_wires :: proc {
    draw_model_wires_by_handle,
    draw_model_wires_by_resource_id,
    draw_model_wires_by_hash,
}

draw_model_pose_by_index :: proc(
    handle: Model_Handle,
    animation_index: int,
    time: f32 = -1.0,
    position: Vector3 = {0.0, 0.0, 0.0},
    rotation_axis: Vector3 = {0.0, 1.0, 0.0},
    rotation_angle: f32 = 0.0,
    scale: Vector3 = {1.0, 1.0, 1.0},
    tint: Colour = WHITE,
    loop: bool = true,
    fps: f32 = 0.0,
) {
    model_asset, exists := registry_get(&_model_manager.registry, handle)
    if !exists {
        return
    }

    if animation_index >= 0 && animation_index < model_asset.animation_count {
        animation_time := time >= 0.0 ? time : f32(get_time())
        effective_fps := fps > 0.0 ? fps : model_asset.animation_fps
        frame, _ := evaluate_animation_frame(&model_asset.animations[animation_index], animation_time, effective_fps, loop)
        apply_animation_pose_impl(model_asset, animation_index, frame)
    }

    rl.DrawModelEx(model_asset.model, position, rotation_axis, rotation_angle, scale, tint)
}

draw_model_pose_by_name :: proc(
    handle: Model_Handle,
    animation_name: string,
    time: f32 = -1.0,
    position: Vector3 = {0.0, 0.0, 0.0},
    rotation_axis: Vector3 = {0.0, 1.0, 0.0},
    rotation_angle: f32 = 0.0,
    scale: Vector3 = {1.0, 1.0, 1.0},
    tint: Colour = WHITE,
    loop: bool = true,
    fps: f32 = 0.0,
) {
    model_asset, exists := registry_get(&_model_manager.registry, handle)
    if !exists {
        return
    }

    if animation_index, name_exists := resolve_animation_index_by_name(model_asset, animation_name); name_exists {
        animation_time := time >= 0.0 ? time : f32(get_time())
        effective_fps := fps > 0.0 ? fps : model_asset.animation_fps
        frame, _ := evaluate_animation_frame(&model_asset.animations[animation_index], animation_time, effective_fps, loop)
        apply_animation_pose_impl(model_asset, animation_index, frame)
    }

    rl.DrawModelEx(model_asset.model, position, rotation_axis, rotation_angle, scale, tint)
}

draw_model_pose :: proc {
    draw_model_pose_by_index,
    draw_model_pose_by_name,
}

draw_model_animated :: proc(animator: ^Model_Animator, position: Vector3, rotation_axis: Vector3 = {0.0, 1.0, 0.0}, rotation_angle: f32 = 0.0, scale: Vector3 = {1.0, 1.0, 1.0}, tint: Colour = WHITE) {
    if animator == nil {
        return
    }

    model_asset, exists := registry_get(&_model_manager.registry, animator.model_handle)
    if !exists {
        return
    }

    apply_animator_pose(model_asset, animator)
    rl.DrawModelEx(model_asset.model, position, rotation_axis, rotation_angle, scale, tint)
}

draw_model_animated_wires :: proc(animator: ^Model_Animator, position: Vector3, rotation_axis: Vector3 = {0.0, 1.0, 0.0}, rotation_angle: f32 = 0.0, scale: Vector3 = {1.0, 1.0, 1.0}, tint: Colour = WHITE) {
    if animator == nil {
        return
    }

    model_asset, exists := registry_get(&_model_manager.registry, animator.model_handle)
    if !exists {
        return
    }

    apply_animator_pose(model_asset, animator)
    rl.DrawModelWiresEx(model_asset.model, position, rotation_axis, rotation_angle, scale, tint)
}

// =============================================================================
// Pipeline Asset Loader
// =============================================================================

@(private = "file")
model_loader :: proc(files: []VFS_File) {
    Model_Material_JSON :: struct {
        albedo: string,
        colour: Maybe(string),
    }

    Model_JSON :: struct {
        file:            string,
        name:            Maybe(string),
        animations_file: string,
        animation_fps:   f32,
        scale:           f32,
        rotation:        Maybe(Vector3),
        unlit:           bool,
        shader:          string,
        texture:         string,
        materials:       map[string]Model_Material_JSON,
    }

    model_path_buffer: [512]u8
    animation_path_buffer: [512]u8
    scratch_buffer: [512]u8
    cstring_buffer: [512]u8

    for file in files {
        raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            log.errorf("Failed to read definition '%s'", vfs_file_identifier(file))
            continue
        }

        manifest: Model_JSON
        manifest.scale = 1.0
        manifest.animation_fps = DEFAULT_MODEL_ANIMATION_FPS

        if !vfs_unmarshal_json(raw_bytes, &manifest) {
            log.errorf("Failed to parse JSON for '%s'", vfs_file_identifier(file))
            continue
        }

        if len(manifest.file) == 0 {
            log.errorf("Model definition '%s' must specify a 'file'", vfs_file_identifier(file))
            continue
        }

        model_resource_id, model_found := vfs_resolve_file_id(file, manifest.file, &model_path_buffer, .Files)
        if !model_found {
            log.errorf("Model file '%s' not found for '%s'", model_resource_id, vfs_file_identifier(file))
            continue
        }

        cstring_model_path := buffer_write_cstring(&cstring_buffer, model_resource_id)

        vfs_push_raylib_resource_context(model_resource_id)
        raylib_model := rl.LoadModel(cstring_model_path)
        vfs_pop_raylib_context()

        if !rl.IsModelValid(raylib_model) {
            log.errorf("Failed to load 3D mesh for '%s'", model_resource_id)
            continue
        }

        transform := rl.Matrix(1)
        if rotation_degrees, has_rotation := manifest.rotation.?; has_rotation {
            radians := rotation_degrees * math.RAD_PER_DEG
            transform = rl.MatrixRotateXYZ(radians) * transform
        }
        if manifest.scale != 1.0 && manifest.scale > 0.0 {
            transform = rl.MatrixScale(manifest.scale, manifest.scale, manifest.scale) * transform
        }
        raylib_model.transform = transform

        if len(manifest.shader) > 0 {
            shader_id := vfs_qualify_resource_id(file, manifest.shader, &scratch_buffer)
            if shader_handle, shader_found := get_shader_handle(shader_id); shader_found {
                if raylib_shader, shader_valid := shader_get_raylib_shader(shader_handle); shader_valid {
                    apply_shader_to_all_materials(&raylib_model, raylib_shader)
                }
            } else {
                log.warnf("Shader '%s' not found for model '%s'", shader_id, vfs_file_identifier(file))
            }
        } else if !manifest.unlit {
            if lighting_shader_handle, shader_found := get_shader_handle(DEFAULT_LIGHTING_SHADER_RESOURCE_ID); shader_found {
                if raylib_shader, shader_success := shader_get_raylib_shader(lighting_shader_handle); shader_success {
                    apply_shader_to_all_materials(&raylib_model, raylib_shader)
                }
            }
        }

        // Load skeletal animations if provided or supported by the model file extension
        animations_slice: []rl.ModelAnimation = nil
        loaded_animation_count: i32 = 0
        animation_source := len(manifest.animations_file) > 0 ? manifest.animations_file : manifest.file

        if len(manifest.animations_file) > 0 || model_format_supports_animations(animation_source) {
            animation_resource_id, animation_found := vfs_resolve_file_id(file, animation_source, &animation_path_buffer, .Files)
            if animation_found {
                cstring_animation_path := buffer_write_cstring(&cstring_buffer, animation_resource_id)

                vfs_push_raylib_resource_context(animation_resource_id)
                raw_animations_pointer := rl.LoadModelAnimations(cstring_animation_path, &loaded_animation_count)
                vfs_pop_raylib_context()

                if loaded_animation_count > 0 && raw_animations_pointer != nil {
                    animations_slice = slice.from_ptr(raw_animations_pointer, int(loaded_animation_count))
                }
            } else if len(manifest.animations_file) > 0 {
                log.warnf("Animation file '%s' not found for model '%s'", animation_resource_id, vfs_file_identifier(file))
            }
        }

        animation_map: map[string]int = nil
        if len(animations_slice) > 0 {
            animation_map = make(map[string]int, len(animations_slice))

            for &animation, animation_index in animations_slice {
                name_length := 0
                for name_length < len(animation.name) && animation.name[name_length] != 0 {
                    name_length += 1
                }

                clip_name := strings.trim_space(string(animation.name[:name_length]))
                if len(clip_name) > 0 && clip_name not_in animation_map {
                    animation_map[strings.clone(clip_name)] = animation_index
                }
            }
        }

        raylib_bounding_box := rl.GetModelBoundingBox(raylib_model)
        effective_fps := manifest.animation_fps > 0.0 ? manifest.animation_fps : DEFAULT_MODEL_ANIMATION_FPS

        asset := Model_Asset {
            model = raylib_model,
            animations = animations_slice,
            animation_count = int(loaded_animation_count),
            animation_map = animation_map,
            animation_fps = effective_fps,
            bounds = Bounding_Box{minimum = raylib_bounding_box.min, maximum = raylib_bounding_box.max},
        }

        model_identifier := vfs_build_asset_id(file, manifest.name, &scratch_buffer)
        model_hash := register_resource_id(model_identifier)
        handle := registry_register(&_model_manager.registry, model_hash, asset)

        if stored_asset, stored_ok := registry_get(&_model_manager.registry, handle); stored_ok {
            if len(manifest.texture) > 0 && stored_asset.model.materialCount > 0 {
                if texture_id, texture_found := vfs_resolve_file_id(file, manifest.texture, &scratch_buffer, .Files); texture_found {
                    assign_material_texture_from_vfs(stored_asset, 0, texture_id, .ALBEDO)
                } else {
                    log.errorf("Model texture '%s' not found for '%s'", texture_id, vfs_file_identifier(file))
                }
            }

            for material_key, material_data in manifest.materials {
                material_index, parsed := strconv.parse_int(material_key)
                if !parsed || material_index < 0 || material_index >= int(stored_asset.model.materialCount) {
                    continue
                }

                if len(material_data.albedo) > 0 {
                    if texture_id, texture_found := vfs_resolve_file_id(file, material_data.albedo, &scratch_buffer, .Files); texture_found {
                        assign_material_texture_from_vfs(stored_asset, material_index, texture_id, .ALBEDO)
                    } else {
                        log.errorf("Material %d albedo texture '%s' not found for '%s'", material_index, texture_id, vfs_file_identifier(file))
                    }
                }

                if colour_string, has_colour := material_data.colour.?; has_colour {
                    if parsed_colour, valid_colour := parse_colour(colour_string); valid_colour {
                        stored_asset.model.materials[material_index].maps[rl.MaterialMapIndex.ALBEDO].color = parsed_colour
                    }
                }
            }
        }
    }
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
release_replaced_override_texture :: proc(model_asset: ^Model_Asset, old_texture: rl.Texture2D, new_texture_id: u32) {
    if old_texture.id == 0 || old_texture.id == new_texture_id {
        return
    }

    #reverse for tracked_texture, tracked_index in model_asset.override_textures {
        if tracked_texture.id == old_texture.id {
            rl.UnloadTexture(old_texture)
            unordered_remove(&model_asset.override_textures, tracked_index)
            return
        }
    }

    // If the replaced texture was loaded by rl.LoadModel (not a shared Texture_Handle and not Raylib's default texture), unload it
    if old_texture.id != rlgl.GetTextureIdDefault() && !slice.contains(model_asset.shared_texture_ids[:], old_texture.id) {
        rl.UnloadTexture(old_texture)
    }
}

@(private = "file")
assign_shared_material_texture :: proc(model_asset: ^Model_Asset, material_index: int, raylib_texture: rl.Texture2D, map_index: rl.MaterialMapIndex) {
    old_texture := model_asset.model.materials[material_index].maps[map_index].texture
    rl.SetMaterialTexture(&model_asset.model.materials[material_index], map_index, raylib_texture)
    release_replaced_override_texture(model_asset, old_texture, raylib_texture.id)

    if !slice.contains(model_asset.shared_texture_ids[:], raylib_texture.id) {
        append(&model_asset.shared_texture_ids, raylib_texture.id)
    }
}

@(private = "file")
model_format_supports_animations :: proc(file_path: string) -> bool {
    extension_buffer: [16]u8
    extension := buffer_write_string_lower(&extension_buffer, filepath.ext(file_path))

    switch extension {
    case ".glb", ".gltf", ".iqm", ".m3d":
        return true
    }

    return false
}

@(private = "file")
apply_shader_to_all_materials :: #force_inline proc(model: ^rl.Model, raylib_shader: rl.Shader) {
    for index in 0 ..< int(model.materialCount) {
        model.materials[index].shader = raylib_shader
    }
}

@(private = "file")
assign_material_texture_from_vfs :: proc(model_asset: ^Model_Asset, material_index: int, texture_resource_id: string, map_index: rl.MaterialMapIndex) -> bool {
    if model_asset == nil || material_index < 0 || material_index >= int(model_asset.model.materialCount) {
        return false
    }

    image_bytes, read_success := vfs_read_bytes(texture_resource_id, .Files, context.temp_allocator)
    if !read_success || len(image_bytes) == 0 {
        log.errorf("Failed to read model texture '%s'", texture_resource_id)
        return false
    }

    extension_buffer: [16]u8
    extension_cstring := buffer_write_cstring_lower(&extension_buffer, filepath.ext(texture_resource_id))
    if len(string(extension_cstring)) == 0 {
        extension_cstring = ".png"
    }

    image := rl.LoadImageFromMemory(extension_cstring, raw_data(image_bytes), i32(len(image_bytes)))
    if !rl.IsImageValid(image) {
        log.errorf("Raylib failed to decode model texture '%s'", texture_resource_id)
        return false
    }
    defer rl.UnloadImage(image)

    texture := rl.LoadTextureFromImage(image)
    if !rl.IsTextureValid(texture) {
        log.errorf("Raylib failed to upload model texture '%s'", texture_resource_id)
        return false
    }

    old_texture := model_asset.model.materials[material_index].maps[map_index].texture
    rl.SetMaterialTexture(&model_asset.model.materials[material_index], map_index, texture)

    release_replaced_override_texture(model_asset, old_texture, texture.id)

    append(&model_asset.override_textures, texture)
    return true
}

@(private = "file")
resolve_animation_index_by_name :: #force_inline proc(model_asset: ^Model_Asset, animation_name: string) -> (animation_index: int, exists: bool) {
    if model_asset == nil || model_asset.animation_map == nil || len(animation_name) == 0 {
        return -1, false
    }

    if direct_index, direct_found := model_asset.animation_map[animation_name]; direct_found {
        return direct_index, true
    }

    for registered_name, registered_index in model_asset.animation_map {
        if strings.equal_fold(registered_name, animation_name) {
            return registered_index, true
        }
    }

    return -1, false
}

@(private = "file")
calculate_animation_duration :: #force_inline proc(animation: ^rl.ModelAnimation, fps: f32) -> f32 {
    if animation == nil || animation.keyframeCount <= 1 {
        return 0.0
    }

    effective_fps := fps > 0.0 ? fps : DEFAULT_MODEL_ANIMATION_FPS
    return f32(animation.keyframeCount - 1) / effective_fps
}

@(private = "file")
evaluate_animation_frame :: #force_inline proc(animation: ^rl.ModelAnimation, time: f32, fps: f32, loop: bool) -> (frame: f32, finished: bool) {
    total_keyframes := animation.keyframeCount
    if total_keyframes <= 1 {
        return 0.0, true
    }

    effective_fps := fps > 0.0 ? fps : DEFAULT_MODEL_ANIMATION_FPS
    raw_frame := max(0.0, time) * effective_fps

    if loop {
        return math.mod(raw_frame, f32(total_keyframes)), false
    }

    last_frame := f32(total_keyframes - 1)
    if raw_frame >= last_frame {
        return last_frame, true
    }

    return raw_frame, false
}

@(private = "file")
apply_animation_pose_impl :: proc(model_asset: ^Model_Asset, animation_index: int, frame: f32) {
    if model_asset == nil || animation_index < 0 || animation_index >= model_asset.animation_count {
        return
    }

    animation := model_asset.animations[animation_index]
    if animation.keyframeCount <= 0 || !rl.IsModelAnimationValid(model_asset.model, animation) {
        return
    }

    target_frame := clamp(frame, 0.0, f32(animation.keyframeCount))
    pose := &model_asset.applied_pose

    if pose.is_set && !pose.is_blended && pose.animation_a == animation_index && abs(pose.frame_a - target_frame) < 0.0001 {
        return
    }

    rl.UpdateModelAnimation(model_asset.model, animation, target_frame)

    pose^ = Applied_Animation_Pose {
        is_set      = true,
        is_blended  = false,
        animation_a = animation_index,
        frame_a     = target_frame,
    }
}

@(private = "file")
apply_animation_blend_impl :: proc(model_asset: ^Model_Asset, animation_index_a: int, frame_a: f32, animation_index_b: int, frame_b: f32, blend_factor: f32) {
    if model_asset == nil || animation_index_a < 0 || animation_index_a >= model_asset.animation_count || animation_index_b < 0 || animation_index_b >= model_asset.animation_count {
        return
    }

    clamped_blend := clamp(blend_factor, 0.0, 1.0)
    if clamped_blend <= 0.0001 {
        apply_animation_pose_impl(model_asset, animation_index_a, frame_a)
        return
    }
    if clamped_blend >= 0.9999 {
        apply_animation_pose_impl(model_asset, animation_index_b, frame_b)
        return
    }

    animation_a := model_asset.animations[animation_index_a]
    animation_b := model_asset.animations[animation_index_b]
    if animation_a.keyframeCount <= 0 || animation_b.keyframeCount <= 0 {
        return
    }
    if !rl.IsModelAnimationValid(model_asset.model, animation_a) || !rl.IsModelAnimationValid(model_asset.model, animation_b) {
        return
    }

    target_a := clamp(frame_a, 0.0, f32(animation_a.keyframeCount))
    target_b := clamp(frame_b, 0.0, f32(animation_b.keyframeCount))
    pose := &model_asset.applied_pose

    if pose.is_set && pose.is_blended && pose.animation_a == animation_index_a && pose.animation_b == animation_index_b && abs(pose.frame_a - target_a) < 0.0001 && abs(pose.frame_b - target_b) < 0.0001 && abs(pose.blend_factor - clamped_blend) < 0.0001 {
        return
    }

    rl.UpdateModelAnimationEx(model_asset.model, animation_a, target_a, animation_b, target_b, clamped_blend)

    pose^ = Applied_Animation_Pose {
        is_set       = true,
        is_blended   = true,
        animation_a  = animation_index_a,
        frame_a      = target_a,
        animation_b  = animation_index_b,
        frame_b      = target_b,
        blend_factor = clamped_blend,
    }
}

@(private = "file")
play_animator_index_impl :: proc(animator: ^Model_Animator, target_index: int, loop: bool, blend_duration: f32, restart: bool) {
    if animator.animation_index == target_index && !restart {
        animator.loop = loop
        if loop {
            animator.finished = false
        }
        return
    }

    if blend_duration > 0.0 && animator.animation_index >= 0 {
        animator.blend_from_index = animator.animation_index
        animator.blend_from_time = animator.time
        animator.blend_duration = blend_duration
        animator.blend_timer = 0.0
    } else {
        animator.blend_from_index = -1
        animator.blend_duration = 0.0
        animator.blend_timer = 0.0
    }

    animator.animation_index = target_index
    animator.time = 0.0
    animator.loop = loop
    animator.paused = false
    animator.finished = false
}

@(private = "file")
apply_animator_pose :: proc(model_asset: ^Model_Asset, animator: ^Model_Animator) {
    if animator.animation_index < 0 || animator.animation_index >= model_asset.animation_count {
        return
    }

    effective_fps := animator.fps > 0.0 ? animator.fps : model_asset.animation_fps
    frame_b, _ := evaluate_animation_frame(&model_asset.animations[animator.animation_index], animator.time, effective_fps, animator.loop)

    if animator.blend_from_index >= 0 && animator.blend_from_index < model_asset.animation_count && animator.blend_duration > 0.0 {
        blend_progress := clamp(animator.blend_timer / animator.blend_duration, 0.0, 1.0)
        frame_a, _ := evaluate_animation_frame(&model_asset.animations[animator.blend_from_index], animator.blend_from_time, effective_fps, true)
        apply_animation_blend_impl(model_asset, animator.blend_from_index, frame_a, animator.animation_index, frame_b, blend_progress)
    } else {
        apply_animation_pose_impl(model_asset, animator.animation_index, frame_b)
    }
}

@(private = "file")
populate_raylib_mesh_buffers :: proc(mesh: ^rl.Mesh, data: Mesh_Data) {
    vertex_count := len(data.positions)
    index_count := len(data.indices)

    if vertex_count > 0 && mesh.vertices != nil {
        copy(slice.from_ptr(cast([^]Vector3)mesh.vertices, vertex_count), data.positions)
    }

    if len(data.uvs) == vertex_count && mesh.texcoords != nil {
        copy(slice.from_ptr(cast([^]Vector2)mesh.texcoords, vertex_count), data.uvs)
    }

    if len(data.normals) == vertex_count && mesh.normals != nil {
        copy(slice.from_ptr(cast([^]Vector3)mesh.normals, vertex_count), data.normals)
    }

    if len(data.colours) == vertex_count && mesh.colors != nil {
        copy(slice.from_ptr(cast([^]Colour)mesh.colors, vertex_count), data.colours)
    }

    if index_count > 0 && mesh.indices != nil {
        copy(slice.from_ptr(mesh.indices, index_count), data.indices)
    }
}

@(private = "file")
build_and_upload_raylib_mesh :: proc(data: Mesh_Data, is_dynamic: bool) -> (raylib_mesh: rl.Mesh, capacity: Mesh_Buffer_Capacity, success: bool) {
    vertex_count := len(data.positions)
    if vertex_count == 0 {
        return {}, {}, false
    }

    has_uvs := len(data.uvs) == vertex_count
    has_normals := len(data.normals) == vertex_count
    has_colours := len(data.colours) == vertex_count
    has_indices := len(data.indices) > 0
    index_count := len(data.indices)

    raylib_mesh.vertexCount = i32(vertex_count)
    raylib_mesh.triangleCount = has_indices ? i32(index_count / 3) : i32(vertex_count / 3)

    // Allocate using rl.MemAlloc so rl.UnloadMesh frees via Raylib's matching RL_FREE
    raylib_mesh.vertices = cast([^]f32)rl.MemAlloc(u32(vertex_count * size_of(Vector3)))
    if raylib_mesh.vertices == nil {
        return {}, {}, false
    }

    if has_uvs {
        raylib_mesh.texcoords = cast([^]f32)rl.MemAlloc(u32(vertex_count * size_of(Vector2)))
    }
    if has_normals {
        raylib_mesh.normals = cast([^]f32)rl.MemAlloc(u32(vertex_count * size_of(Vector3)))
    }
    if has_colours {
        raylib_mesh.colors = cast([^]u8)rl.MemAlloc(u32(vertex_count * size_of(Colour)))
    }
    if has_indices {
        raylib_mesh.indices = cast([^]u16)rl.MemAlloc(u32(index_count * size_of(u16)))
    }

    populate_raylib_mesh_buffers(&raylib_mesh, data)
    rl.UploadMesh(&raylib_mesh, is_dynamic)

    capacity = Mesh_Buffer_Capacity {
        vertex_capacity = vertex_count,
        index_capacity  = index_count,
        has_uvs         = has_uvs,
        has_normals     = has_normals,
        has_colours     = has_colours,
        has_indices     = has_indices,
    }

    return raylib_mesh, capacity, true
}
