package slate

import "core:encoding/json"

import "log"

// =============================================================================
// Types & Handles
// =============================================================================

@(private)
Audio_Group :: struct {
    name:             string,
    parent_hash:      Resource_Hash,
    has_parent:       bool,
    volume:           f32,
    pitch:            f32,
    muted:            bool,
    paused:           bool,
    effective_volume: f32,
    effective_pitch:  f32,
    effective_paused: bool,
}

Audio_Group_Handle :: Handle(Audio_Group)

// =============================================================================
// State
// =============================================================================

@(private = "file")
_audio_group_manager: struct {
    registry: Registry(Audio_Group),
}

// =============================================================================
// Lifecycle
// =============================================================================

@(private)
audio_groups_init :: proc() {
    registry_init(&_audio_group_manager.registry)
}

@(private)
audio_groups_shutdown :: proc() {
    registry_destroy(&_audio_group_manager.registry)
}

// =============================================================================
// Public Handle Retrieval & Inspection
// =============================================================================

get_audio_group_handle :: #force_inline proc(resource_id: string) -> (Audio_Group_Handle, bool) #optional_ok {
    return registry_get_handle(&_audio_group_manager.registry, resource_hash(resource_id))
}

audio_group_is_valid :: #force_inline proc(handle: Audio_Group_Handle) -> bool {
    _, exists := registry_get(&_audio_group_manager.registry, handle)

    return exists
}

audio_group_get_volume :: proc(handle: Audio_Group_Handle) -> f32 {
    if group, exists := registry_get(&_audio_group_manager.registry, handle); exists {
        return group.volume
    }

    return 0.0
}

audio_group_get_pitch :: proc(handle: Audio_Group_Handle) -> f32 {
    if group, exists := registry_get(&_audio_group_manager.registry, handle); exists {
        return group.pitch
    }

    return 1.0
}

audio_group_is_muted :: proc(handle: Audio_Group_Handle) -> bool {
    if group, exists := registry_get(&_audio_group_manager.registry, handle); exists {
        return group.muted
    }

    return false
}

audio_group_is_paused :: proc(handle: Audio_Group_Handle) -> bool {
    if group, exists := registry_get(&_audio_group_manager.registry, handle); exists {
        return group.paused
    }

    return false
}

// =============================================================================
// Creation
// =============================================================================

create_audio_group :: proc(name: string, parent_name: string = "", volume: f32 = 1.0) -> Audio_Group_Handle {
    group_hash := resource_hash(name)
    parent_hash := Resource_Hash(0)
    has_parent := false

    if len(parent_name) > 0 {
        candidate_parent_hash := resource_hash(parent_name)
        if candidate_parent_hash != group_hash {
            parent_hash = candidate_parent_hash
            has_parent = true
        } else {
            log.warnf("Audio group '%s' cannot be its own parent", name)
        }
    }

    register_resource_id(name)
    persistent_name, _ := get_resource_id(group_hash)

    clamped_volume := clamp(volume, 0.0, 1.0)
    group := Audio_Group {
        name             = persistent_name,
        parent_hash      = parent_hash,
        has_parent       = has_parent,
        volume           = clamped_volume,
        pitch            = 1.0,
        muted            = false,
        paused           = false,
        effective_volume = clamped_volume,
        effective_pitch  = 1.0,
        effective_paused = false,
    }

    handle := registry_register(&_audio_group_manager.registry, group_hash, group)
    recompute_all_audio_groups()

    return handle
}

// =============================================================================
// Mutation
// =============================================================================

set_audio_group_volume_by_handle :: proc(handle: Audio_Group_Handle, volume: f32) {
    if group, exists := registry_get(&_audio_group_manager.registry, handle); exists {
        set_group_volume_impl(group, volume)
    }
}

set_audio_group_volume_by_resource_id :: proc(resource_id: string, volume: f32) {
    if group, exists := get_audio_group_or_log(resource_id); exists {
        set_group_volume_impl(group, volume)
    }
}

set_audio_group_volume :: proc {
    set_audio_group_volume_by_handle,
    set_audio_group_volume_by_resource_id,
}

set_audio_group_pitch_by_handle :: proc(handle: Audio_Group_Handle, pitch: f32) {
    if group, exists := registry_get(&_audio_group_manager.registry, handle); exists {
        set_group_pitch_impl(group, pitch)
    }
}

set_audio_group_pitch_by_resource_id :: proc(resource_id: string, pitch: f32) {
    if group, exists := get_audio_group_or_log(resource_id); exists {
        set_group_pitch_impl(group, pitch)
    }
}

set_audio_group_pitch :: proc {
    set_audio_group_pitch_by_handle,
    set_audio_group_pitch_by_resource_id,
}

set_audio_group_muted_by_handle :: proc(handle: Audio_Group_Handle, muted: bool) {
    if group, exists := registry_get(&_audio_group_manager.registry, handle); exists {
        set_group_muted_impl(group, muted)
    }
}

set_audio_group_muted_by_resource_id :: proc(resource_id: string, muted: bool) {
    if group, exists := get_audio_group_or_log(resource_id); exists {
        set_group_muted_impl(group, muted)
    }
}

set_audio_group_muted :: proc {
    set_audio_group_muted_by_handle,
    set_audio_group_muted_by_resource_id,
}

set_audio_group_paused_by_handle :: proc(handle: Audio_Group_Handle, paused: bool) {
    if group, exists := registry_get(&_audio_group_manager.registry, handle); exists {
        set_group_paused_impl(group, paused)
    }
}

set_audio_group_paused_by_resource_id :: proc(resource_id: string, paused: bool) {
    if group, exists := get_audio_group_or_log(resource_id); exists {
        set_group_paused_impl(group, paused)
    }
}

set_audio_group_paused :: proc {
    set_audio_group_paused_by_handle,
    set_audio_group_paused_by_resource_id,
}

// =============================================================================
// Cascading Hierarchy Queries (Internal)
// =============================================================================

@(private)
audio_group_get_effective_volume :: #force_inline proc(group_hash: Resource_Hash) -> f32 {
    if group, exists := resolve_audio_group_by_hash(group_hash); exists {
        return group.effective_volume
    }

    return 1.0
}

@(private)
audio_group_get_effective_pitch :: #force_inline proc(group_hash: Resource_Hash) -> f32 {
    if group, exists := resolve_audio_group_by_hash(group_hash); exists {
        return group.effective_pitch
    }

    return 1.0
}

@(private)
audio_group_is_effective_paused :: #force_inline proc(group_hash: Resource_Hash) -> bool {
    if group, exists := resolve_audio_group_by_hash(group_hash); exists {
        return group.effective_paused
    }

    return false
}

// =============================================================================
// Pipeline Data Loader
// =============================================================================

@(private)
audio_group_loader :: proc(files: []VFS_File) {
    Audio_Group_JSON :: struct {
        name:   string,
        parent: string,
        volume: f32,
    }

    name_buffer: [512]u8
    parent_buffer: [512]u8

    for file in files {
        raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            continue
        }

        data: Audio_Group_JSON
        data.volume = 1.0

        if unmarshal_error := json.unmarshal(raw_bytes, &data, allocator = context.temp_allocator); unmarshal_error != nil {
            continue
        }

        group_name := vfs_build_asset_id(file, data.name, &name_buffer)
        parent_name := len(data.parent) > 0 ? vfs_resolve_relative_id(file, data.parent, &parent_buffer) : ""

        create_audio_group(group_name, parent_name, data.volume)
    }
}

// =============================================================================
// Unregistration
// =============================================================================

unregister_audio_group_by_handle :: proc(handle: Audio_Group_Handle) -> bool {
    removed := registry_remove(&_audio_group_manager.registry, handle)
    if removed {
        recompute_all_audio_groups()
    }

    return removed
}

unregister_audio_group_by_resource_id :: proc(resource_id: string) -> bool {
    removed := registry_remove(&_audio_group_manager.registry, resource_hash(resource_id))
    if removed {
        recompute_all_audio_groups()
    }

    return removed
}

unregister_audio_group :: proc {
    unregister_audio_group_by_handle,
    unregister_audio_group_by_resource_id,
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
resolve_audio_group_by_hash :: #force_inline proc(group_hash: Resource_Hash) -> (^Audio_Group, bool) {
    if group_hash == 0 {
        return nil, false
    }

    return registry_get(&_audio_group_manager.registry, group_hash)
}

@(private = "file")
get_audio_group_or_log :: #force_inline proc(resource_id: string) -> (^Audio_Group, bool) {
    if group, exists := registry_get(&_audio_group_manager.registry, resource_hash(resource_id)); exists {
        return group, true
    }

    log.errorf("Audio group '%s' not found", resource_id)
    return nil, false
}

@(private = "file")
set_group_volume_impl :: #force_inline proc(group: ^Audio_Group, volume: f32) {
    group.volume = clamp(volume, 0.0, 1.0)
    recompute_all_audio_groups()
}

@(private = "file")
set_group_pitch_impl :: #force_inline proc(group: ^Audio_Group, pitch: f32) {
    group.pitch = max(0.001, pitch)
    recompute_all_audio_groups()
}

@(private = "file")
set_group_muted_impl :: #force_inline proc(group: ^Audio_Group, muted: bool) {
    group.muted = muted
    recompute_all_audio_groups()
}

@(private = "file")
set_group_paused_impl :: #force_inline proc(group: ^Audio_Group, paused: bool) {
    group.paused = paused
    recompute_all_audio_groups()
}

@(private = "file")
recompute_all_audio_groups :: proc() {
    for &slot in _audio_group_manager.registry.slots {
        if !slot.occupied {
            continue
        }

        group := &slot.value
        total_volume := group.muted ? 0.0 : group.volume
        total_pitch := group.pitch
        is_paused := group.paused

        current_parent_hash := group.parent_hash
        has_parent := group.has_parent
        traversal_depth := 0

        for has_parent && traversal_depth < 16 {
            parent_group, exists := registry_get(&_audio_group_manager.registry, current_parent_hash)
            if !exists {
                break
            }

            if parent_group.muted {
                total_volume = 0.0
            }

            total_volume *= parent_group.volume
            total_pitch *= parent_group.pitch

            if parent_group.paused {
                is_paused = true
            }

            current_parent_hash = parent_group.parent_hash
            has_parent = parent_group.has_parent
            traversal_depth += 1
        }

        group.effective_volume = total_volume
        group.effective_pitch = total_pitch
        group.effective_paused = is_paused
    }
}
