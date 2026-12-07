package slate

import "core:encoding/json"
import "core:math"
import "core:math/linalg"
import "core:math/rand"
import "core:slice"

import rl "vendor:raylib"

import "log"

// =============================================================================
// Constants
// =============================================================================

// TODO: Make configurable
@(private = "file")
MAX_SOUND_VOICES :: 64

// =============================================================================
// Types & Handles
// =============================================================================

@(private)
Sound_Asset :: struct {
    variations:     []rl.Sound,
    group_hash:     Resource_Hash,
    base_volume:    f32,
    base_pitch:     f32,
    pitch_variance: f32,
}

Sound_Handle :: Handle(Sound_Asset)

@(private)
Sound_Voice :: struct {
    id:               u32,
    generation:       u32,
    is_active:        bool,
    is_paused:        bool,
    is_stream_paused: bool,
    alias:            rl.Sound,
    sound_hash:       Resource_Hash,
    group_hash:       Resource_Hash,
    base_volume:      f32,
    base_pitch:       f32,
    user_volume:      f32,
    user_pitch:       f32,
    user_pan:         f32,
    applied_volume:   f32,
    applied_pitch:    f32,
    applied_pan:      f32,
    is_spatial:       bool,
    spatial_3d:       bool,
    position_2d:      Vector2,
    position_3d:      Vector3,
    minimum_distance: f32,
    maximum_distance: f32,
}

Sound_Voice_Handle :: Handle(Sound_Voice)

// =============================================================================
// State
// =============================================================================

@(private = "file")
_sound_manager: struct {
    registry:         Registry(Sound_Asset),
    voices:           [MAX_SOUND_VOICES]Sound_Voice,
    next_steal_index: int,
}

// =============================================================================
// Lifecycle
// =============================================================================

@(private)
sounds_init :: proc() {
    registry_init(&_sound_manager.registry, sound_destroy)
    _sound_manager.next_steal_index = 0

    for index in 0 ..< MAX_SOUND_VOICES {
        _sound_manager.voices[index].id = u32(index)
        _sound_manager.voices[index].generation = 1
    }
}

@(private)
sounds_shutdown :: proc() {
    stop_all_sounds()
    registry_destroy(&_sound_manager.registry)
}

@(private = "file")
sound_destroy :: proc(sound: ^Sound_Asset) {
    if sound == nil {
        return
    }

    for &voice in _sound_manager.voices {
        if voice.is_active {
            for variation in sound.variations {
                if voice.alias.stream.buffer == variation.stream.buffer {
                    release_sound_voice(&voice)
                    break
                }
            }
        }
    }

    for sound_variation in sound.variations {
        rl.UnloadSound(sound_variation)
    }

    delete(sound.variations)
    sound.variations = nil
}

// =============================================================================
// Public Handle Retrieval & Inspection
// =============================================================================

get_sound_handle :: #force_inline proc(resource_id: string) -> (Sound_Handle, bool) #optional_ok {
    return registry_get_handle(&_sound_manager.registry, resource_id)
}

sound_is_valid :: #force_inline proc(handle: Sound_Handle) -> bool {
    _, exists := registry_get(&_sound_manager.registry, handle)

    return exists
}

sound_get_variation_count :: proc(handle: Sound_Handle) -> int {
    if sound, exists := registry_get(&_sound_manager.registry, handle); exists {
        return len(sound.variations)
    }

    return 0
}

sound_get_base_volume :: proc(handle: Sound_Handle) -> f32 {
    if sound, exists := registry_get(&_sound_manager.registry, handle); exists {
        return sound.base_volume
    }

    return 0.0
}

sound_get_base_pitch :: proc(handle: Sound_Handle) -> f32 {
    if sound, exists := registry_get(&_sound_manager.registry, handle); exists {
        return sound.base_pitch
    }

    return 1.0
}

// =============================================================================
// Runtime Creation & Unregistration
// =============================================================================

create_sound_from_pcm :: proc(resource_id: string, samples: []u8, sample_rate: int, sample_size: int = 8, channels: int = 1, group_id: string = "", base_volume: f32 = 1.0, base_pitch: f32 = 1.0) -> Sound_Handle {
    if len(samples) == 0 || sample_rate <= 0 || channels <= 0 || (sample_size != 8 && sample_size != 16) {
        return {}
    }

    bytes_per_frame := channels * (sample_size / 8)
    frame_count := len(samples) / bytes_per_frame
    if frame_count <= 0 {
        return {}
    }

    wave := rl.Wave {
        frameCount = u32(frame_count),
        sampleRate = u32(sample_rate),
        sampleSize = u32(sample_size),
        channels   = u32(channels),
        data       = raw_data(samples),
    }

    raylib_sound := rl.LoadSoundFromWave(wave)
    if !rl.IsSoundValid(raylib_sound) {
        log.errorf("Raylib failed to upload PCM sound '%s'", resource_id)
        return {}
    }

    variations := make([]rl.Sound, 1, context.allocator)
    variations[0] = raylib_sound

    group_hash := len(group_id) > 0 ? resource_hash(group_id) : Resource_Hash(0)
    sound_hash := register_resource_id(resource_id)

    asset := Sound_Asset {
        variations     = variations,
        group_hash     = group_hash,
        base_volume    = clamp(base_volume, 0.0, 1.0),
        base_pitch     = max(0.001, base_pitch),
        pitch_variance = 0.0,
    }

    return registry_register(&_sound_manager.registry, sound_hash, asset)
}

unregister_sound_by_handle :: proc(handle: Sound_Handle) -> bool {
    return registry_remove(&_sound_manager.registry, handle)
}

unregister_sound_by_resource_id :: proc(resource_id: string) -> bool {
    return registry_remove(&_sound_manager.registry, resource_hash(resource_id))
}

unregister_sound :: proc {
    unregister_sound_by_handle,
    unregister_sound_by_resource_id,
}

// =============================================================================
// Public Standard Playback
// =============================================================================

play_sound_by_handle :: proc(handle: Sound_Handle, volume: f32 = 1.0, pitch: f32 = 1.0, pan: f32 = 0.0) -> (voice: Sound_Voice_Handle, success: bool) #optional_ok {
    sound, hash, exists := lookup_sound_by_handle(handle)
    if !exists {
        return {}, false
    }

    return play_sound_impl(sound, hash, volume, pitch, pan)
}

play_sound_by_resource_id :: proc(resource_id: string, volume: f32 = 1.0, pitch: f32 = 1.0, pan: f32 = 0.0) -> (voice: Sound_Voice_Handle, success: bool) #optional_ok {
    sound, sound_hash, exists := lookup_sound_by_resource_id(resource_id)
    if !exists {
        return {}, false
    }

    return play_sound_impl(sound, sound_hash, volume, pitch, pan)
}

play_sound :: proc {
    play_sound_by_handle,
    play_sound_by_resource_id,
}

// =============================================================================
// Public Spatial Playback (2D & 3D)
// =============================================================================

calculate_spatial_audio_2d :: proc(sound_position: Vector2, listener_position: Vector2, listener_right: Vector2, minimum_distance: f32, maximum_distance: f32) -> (volume_multiplier: f32, pan: f32, audible: bool) {
    delta := sound_position - listener_position
    distance_squared := delta.x * delta.x + delta.y * delta.y

    if distance_squared >= maximum_distance * maximum_distance {
        return 0.0, 0.0, false
    }

    distance := math.sqrt(distance_squared)
    volume_multiplier = calculate_distance_attenuation(distance, minimum_distance, maximum_distance)

    pan_radius := max(minimum_distance, maximum_distance * 0.5)
    lateral_offset := linalg.dot(delta, listener_right)
    pan = clamp(lateral_offset / pan_radius, -1.0, 1.0)

    return volume_multiplier, pan, volume_multiplier > 0.001
}

calculate_spatial_audio_3d :: proc(sound_position: Vector3, listener_position: Vector3, listener_right: Vector3, minimum_distance: f32, maximum_distance: f32) -> (volume_multiplier: f32, pan: f32, audible: bool) {
    offset := sound_position - listener_position
    distance_squared := offset.x * offset.x + offset.y * offset.y + offset.z * offset.z

    if distance_squared >= maximum_distance * maximum_distance {
        return 0.0, 0.0, false
    }

    distance := math.sqrt(distance_squared)
    volume_multiplier = calculate_distance_attenuation(distance, minimum_distance, maximum_distance)

    if distance > 0.001 {
        sound_direction := offset / distance
        pan = clamp(linalg.dot(sound_direction, listener_right), -1.0, 1.0)
    } else {
        pan = 0.0
    }

    return volume_multiplier, pan, volume_multiplier > 0.001
}

play_sound_2d_by_handle :: proc(handle: Sound_Handle, position: Vector2, volume: f32 = 1.0, pitch: f32 = 1.0, minimum_distance: f32 = 120.0, maximum_distance: f32 = 900.0) -> (voice: Sound_Voice_Handle, success: bool) #optional_ok {
    sound, hash, exists := lookup_sound_by_handle(handle)
    if !exists {
        return {}, false
    }

    return play_sound_2d_impl(sound, hash, position, volume, pitch, minimum_distance, maximum_distance)
}

play_sound_2d_by_resource_id :: proc(resource_id: string, position: Vector2, volume: f32 = 1.0, pitch: f32 = 1.0, minimum_distance: f32 = 120.0, maximum_distance: f32 = 900.0) -> (voice: Sound_Voice_Handle, success: bool) #optional_ok {
    sound, sound_hash, exists := lookup_sound_by_resource_id(resource_id)
    if !exists {
        return {}, false
    }

    return play_sound_2d_impl(sound, sound_hash, position, volume, pitch, minimum_distance, maximum_distance)
}

play_sound_2d :: proc {
    play_sound_2d_by_handle,
    play_sound_2d_by_resource_id,
}

play_sound_3d_by_handle :: proc(handle: Sound_Handle, position: Vector3, volume: f32 = 1.0, pitch: f32 = 1.0, minimum_distance: f32 = 1.0, maximum_distance: f32 = 35.0) -> (voice: Sound_Voice_Handle, success: bool) #optional_ok {
    sound, hash, exists := lookup_sound_by_handle(handle)
    if !exists {
        return {}, false
    }

    return play_sound_3d_impl(sound, hash, position, volume, pitch, minimum_distance, maximum_distance)
}

play_sound_3d_by_resource_id :: proc(resource_id: string, position: Vector3, volume: f32 = 1.0, pitch: f32 = 1.0, minimum_distance: f32 = 1.0, maximum_distance: f32 = 35.0) -> (voice: Sound_Voice_Handle, success: bool) #optional_ok {
    sound, sound_hash, exists := lookup_sound_by_resource_id(resource_id)
    if !exists {
        return {}, false
    }

    return play_sound_3d_impl(sound, sound_hash, position, volume, pitch, minimum_distance, maximum_distance)
}

play_sound_3d :: proc {
    play_sound_3d_by_handle,
    play_sound_3d_by_resource_id,
}

// =============================================================================
// Individual Voice Controls
// =============================================================================

sound_voice_is_valid :: proc(handle: Sound_Voice_Handle) -> bool {
    _, valid := get_voice_from_handle(handle)

    return valid
}

sound_voice_is_playing :: proc(handle: Sound_Voice_Handle) -> bool {
    if voice, exists := get_voice_from_handle(handle); exists {
        return rl.IsSoundPlaying(voice.alias)
    }

    return false
}

stop_sound_voice :: proc(handle: Sound_Voice_Handle) {
    if voice, exists := get_voice_from_handle(handle); exists {
        release_sound_voice(voice)
    }
}

pause_sound_voice :: proc(handle: Sound_Voice_Handle) {
    if voice, exists := get_voice_from_handle(handle); exists {
        voice.is_paused = true
        voice.is_stream_paused = true

        if rl.IsSoundPlaying(voice.alias) {
            rl.PauseSound(voice.alias)
        }
    }
}

resume_sound_voice :: proc(handle: Sound_Voice_Handle) {
    if voice, exists := get_voice_from_handle(handle); exists {
        voice.is_paused = false

        if !audio_group_is_effective_paused(voice.group_hash) {
            rl.ResumeSound(voice.alias)
            voice.is_stream_paused = false
        }
    }
}

set_sound_voice_volume :: proc(handle: Sound_Voice_Handle, volume: f32) {
    if voice, exists := get_voice_from_handle(handle); exists {
        voice.user_volume = clamp(volume, 0.0, 1.0)
        apply_voice_parameters(voice)
    }
}

set_sound_voice_pitch :: proc(handle: Sound_Voice_Handle, pitch: f32) {
    if voice, exists := get_voice_from_handle(handle); exists {
        voice.user_pitch = max(0.001, pitch)
        apply_voice_parameters(voice)
    }
}

set_sound_voice_pan :: proc(handle: Sound_Voice_Handle, pan: f32) {
    if voice, exists := get_voice_from_handle(handle); exists {
        voice.user_pan = clamp(pan, -1.0, 1.0)
        apply_voice_parameters(voice)
    }
}

set_sound_voice_position_2d :: proc(handle: Sound_Voice_Handle, position: Vector2) {
    if voice, exists := get_voice_from_handle(handle); exists {
        voice.position_2d = position
        voice.is_spatial = true
        voice.spatial_3d = false
        apply_voice_parameters(voice)
    }
}

set_sound_voice_position_3d :: proc(handle: Sound_Voice_Handle, position: Vector3) {
    if voice, exists := get_voice_from_handle(handle); exists {
        voice.position_3d = position
        voice.is_spatial = true
        voice.spatial_3d = true
        apply_voice_parameters(voice)
    }
}

// =============================================================================
// Bulk Sound Controls
// =============================================================================

stop_sound_by_handle :: proc(handle: Sound_Handle) {
    hash, exists := registry_get_hash_by_handle(&_sound_manager.registry, handle)
    if !exists {
        return
    }

    stop_sound_by_hash(hash)
}

stop_sound_by_resource_id :: proc(resource_id: string) {
    stop_sound_by_hash(resource_hash(resource_id))
}

stop_sound :: proc {
    stop_sound_voice,
    stop_sound_by_handle,
    stop_sound_by_resource_id,
}

stop_all_sounds :: proc() {
    for &voice in _sound_manager.voices {
        if voice.is_active {
            release_sound_voice(&voice)
        }
    }
}

// =============================================================================
// Frame Execution
// =============================================================================

@(private)
sounds_update :: proc(delta_time: f32) {
    for &voice in _sound_manager.voices {
        if !voice.is_active {
            continue
        }

        group_paused := audio_group_is_effective_paused(voice.group_hash)
        should_pause := group_paused || voice.is_paused

        if should_pause {
            if !voice.is_stream_paused {
                if rl.IsSoundPlaying(voice.alias) {
                    rl.PauseSound(voice.alias)
                }
                voice.is_stream_paused = true
            }
            continue
        }

        if voice.is_stream_paused {
            rl.ResumeSound(voice.alias)
            voice.is_stream_paused = false
        } else if !rl.IsSoundPlaying(voice.alias) {
            release_sound_voice(&voice)
            continue
        }

        apply_voice_parameters(&voice)
    }
}

// =============================================================================
// Pipeline Asset Loader
// =============================================================================

@(private)
sound_loader :: proc(files: []VFS_File) {
    Sound_JSON :: struct {
        file:           string,
        variations:     []string,
        name:           string,
        group:          string,
        volume:         f32,
        pitch:          f32,
        pitch_variance: f32,
    }

    scratch_buffer: [512]u8

    for file in files {
        raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            continue
        }

        data: Sound_JSON
        data.volume = 1.0
        data.pitch = 1.0

        if unmarshal_error := json.unmarshal(raw_bytes, &data, allocator = context.temp_allocator); unmarshal_error != nil {
            continue
        }

        single_file_buffer := [1]string{data.file}
        target_relative_files: []string

        if len(data.variations) > 0 {
            target_relative_files = data.variations
        } else if len(data.file) > 0 {
            target_relative_files = single_file_buffer[:]
        } else {
            log.errorf("Sound definition '%s' must specify either 'file' or 'variations'", vfs_file_identifier(file))
            continue
        }

        loaded_sounds := make([dynamic]rl.Sound, context.temp_allocator)

        for relative_audio_path in target_relative_files {
            sound_resource_id, sound_found := vfs_resolve_asset_file_id(file, relative_audio_path, &scratch_buffer, .Assets)
            if !sound_found {
                log.errorf("Sound data '%s' not found for '%s'", sound_resource_id, vfs_file_identifier(file))
                continue
            }

            audio_bytes, audio_read_success := vfs_read_bytes(sound_resource_id, context.temp_allocator)
            if !audio_read_success {
                log.errorf("Failed to read sound data '%s' for '%s'", sound_resource_id, vfs_file_identifier(file))
                continue
            }

            extension_cstring := get_audio_file_extension_cstring(relative_audio_path)
            wave := rl.LoadWaveFromMemory(extension_cstring, raw_data(audio_bytes), i32(len(audio_bytes)))
            if wave.data == nil {
                log.errorf("Raylib failed to decode wave for '%s'", sound_resource_id)
                continue
            }
            defer rl.UnloadWave(wave)

            raylib_sound := rl.LoadSoundFromWave(wave)
            if !rl.IsSoundValid(raylib_sound) {
                log.errorf("Raylib failed to upload sound buffer for '%s'", sound_resource_id)
                continue
            }

            append(&loaded_sounds, raylib_sound)
        }

        if len(loaded_sounds) == 0 {
            continue
        }

        sound_identifier := vfs_build_asset_id(file, data.name, &scratch_buffer)
        sound_hash := register_resource_id(sound_identifier)

        group_hash := Resource_Hash(0)
        if len(data.group) > 0 {
            group_identifier := vfs_resolve_relative_id(file, data.group, &scratch_buffer)
            group_hash = resource_hash(group_identifier)
        }

        variations_slice := slice.clone(loaded_sounds[:], context.allocator)

        asset := Sound_Asset {
            variations     = variations_slice,
            group_hash     = group_hash,
            base_volume    = data.volume,
            base_pitch     = data.pitch,
            pitch_variance = data.pitch_variance,
        }

        registry_register(&_sound_manager.registry, sound_hash, asset)
    }
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
calculate_distance_attenuation :: #force_inline proc(distance, minimum_distance, maximum_distance: f32) -> f32 {
    if distance <= minimum_distance {
        return 1.0
    }

    interpolation_progress := clamp((distance - minimum_distance) / max(0.001, maximum_distance - minimum_distance), 0.0, 1.0)
    remaining_factor := 1.0 - interpolation_progress
    return remaining_factor * remaining_factor
}

@(private = "file")
lookup_sound_by_handle :: #force_inline proc(handle: Sound_Handle) -> (^Sound_Asset, Resource_Hash, bool) {
    if sound, exists := registry_get(&_sound_manager.registry, handle); exists {
        hash, _ := registry_get_hash_by_handle(&_sound_manager.registry, handle)
        return sound, hash, true
    }

    log.errorf("Sound handle %v is invalid or stale", handle)
    return nil, 0, false
}

@(private = "file")
lookup_sound_by_resource_id :: #force_inline proc(resource_id: string) -> (^Sound_Asset, Resource_Hash, bool) {
    sound_hash := resource_hash(resource_id)
    if sound, exists := registry_get(&_sound_manager.registry, sound_hash); exists {
        return sound, sound_hash, true
    }

    log.errorf("Sound '%s' not found", resource_id)
    return nil, 0, false
}

@(private = "file")
play_sound_2d_impl :: #force_inline proc(sound: ^Sound_Asset, sound_hash: Resource_Hash, position: Vector2, volume, pitch, minimum_distance, maximum_distance: f32) -> (Sound_Voice_Handle, bool) {
    listener_position, listener_right := get_active_audio_listener_2d()
    volume_multiplier, pan, audible := calculate_spatial_audio_2d(position, listener_position, listener_right, minimum_distance, maximum_distance)

    if !audible {
        return {}, false
    }

    return play_sound_impl(sound, sound_hash, volume, pitch, pan, true, false, position, {}, minimum_distance, maximum_distance, volume_multiplier)
}

@(private = "file")
play_sound_3d_impl :: #force_inline proc(sound: ^Sound_Asset, sound_hash: Resource_Hash, position: Vector3, volume, pitch, minimum_distance, maximum_distance: f32) -> (Sound_Voice_Handle, bool) {
    listener_position, listener_right := get_active_audio_listener_3d()
    volume_multiplier, pan, audible := calculate_spatial_audio_3d(position, listener_position, listener_right, minimum_distance, maximum_distance)

    if !audible {
        return {}, false
    }

    return play_sound_impl(sound, sound_hash, volume, pitch, pan, true, true, {}, position, minimum_distance, maximum_distance, volume_multiplier)
}

@(private = "file")
stop_sound_by_hash :: proc(sound_hash: Resource_Hash) {
    for &voice in _sound_manager.voices {
        if voice.is_active && voice.sound_hash == sound_hash {
            release_sound_voice(&voice)
        }
    }
}

@(private = "file")
apply_voice_parameters :: proc(voice: ^Sound_Voice) {
    group_volume := audio_group_get_effective_volume(voice.group_hash)
    group_pitch := audio_group_get_effective_pitch(voice.group_hash)

    volume_multiplier: f32 = 1.0
    target_pan := voice.user_pan

    if voice.is_spatial {
        if voice.spatial_3d {
            listener_position, listener_right := get_active_audio_listener_3d()
            volume_multiplier, target_pan, _ = calculate_spatial_audio_3d(voice.position_3d, listener_position, listener_right, voice.minimum_distance, voice.maximum_distance)
        } else {
            listener_position, listener_right := get_active_audio_listener_2d()
            volume_multiplier, target_pan, _ = calculate_spatial_audio_2d(voice.position_2d, listener_position, listener_right, voice.minimum_distance, voice.maximum_distance)
        }
    }

    effective_volume := clamp(voice.base_volume * group_volume * voice.user_volume * volume_multiplier, 0.0, 1.0)
    effective_pitch := max(0.001, voice.base_pitch * group_pitch * voice.user_pitch)
    effective_pan := clamp(target_pan, -1.0, 1.0)

    if effective_volume != voice.applied_volume {
        rl.SetSoundVolume(voice.alias, effective_volume)
        voice.applied_volume = effective_volume
    }

    if effective_pitch != voice.applied_pitch {
        rl.SetSoundPitch(voice.alias, effective_pitch)
        voice.applied_pitch = effective_pitch
    }

    if effective_pan != voice.applied_pan {
        rl.SetSoundPan(voice.alias, effective_pan)
        voice.applied_pan = effective_pan
    }
}

@(private = "file")
activate_voice_slot :: #force_inline proc(voice: ^Sound_Voice) -> ^Sound_Voice {
    voice.is_active = true
    voice.generation += 1

    if voice.generation == 0 {
        voice.generation = 1
    }

    return voice
}

@(private = "file")
acquire_sound_voice :: proc() -> ^Sound_Voice {
    for &voice in _sound_manager.voices {
        if !voice.is_active {
            return activate_voice_slot(&voice)
        }
    }

    for &voice in _sound_manager.voices {
        if !voice.is_paused && !voice.is_stream_paused && !rl.IsSoundPlaying(voice.alias) {
            release_sound_voice(&voice)
            return activate_voice_slot(&voice)
        }
    }

    steal_index := _sound_manager.next_steal_index % MAX_SOUND_VOICES
    _sound_manager.next_steal_index = (steal_index + 1) % MAX_SOUND_VOICES

    stolen_voice := &_sound_manager.voices[steal_index]
    release_sound_voice(stolen_voice)

    return activate_voice_slot(stolen_voice)
}

@(private = "file")
release_sound_voice :: proc(voice: ^Sound_Voice) {
    if !voice.is_active {
        return
    }

    if rl.IsSoundValid(voice.alias) {
        if rl.IsSoundPlaying(voice.alias) {
            rl.StopSound(voice.alias)
        }

        rl.UnloadSoundAlias(voice.alias)

        voice.alias = {}
    }

    voice.is_active = false
    voice.is_paused = false
    voice.is_stream_paused = false
    voice.is_spatial = false
    voice.sound_hash = 0
    voice.group_hash = 0
}

@(private = "file")
get_voice_from_handle :: #force_inline proc(handle: Sound_Voice_Handle) -> (^Sound_Voice, bool) {
    if handle.generation == 0 || int(handle.index) >= MAX_SOUND_VOICES {
        return nil, false
    }

    voice := &_sound_manager.voices[handle.index]
    if !voice.is_active || voice.generation != handle.generation {
        return nil, false
    }

    return voice, true
}

@(private = "file")
play_sound_impl :: proc(
    sound: ^Sound_Asset,
    sound_hash: Resource_Hash,
    volume, pitch, pan: f32,
    is_spatial: bool = false,
    spatial_3d: bool = false,
    position_2d: Vector2 = {},
    position_3d: Vector3 = {},
    minimum_distance: f32 = 0.0,
    maximum_distance: f32 = 0.0,
    spatial_volume_multiplier: f32 = 1.0,
) -> (
    handle: Sound_Voice_Handle,
    success: bool,
) {
    if sound == nil || len(sound.variations) == 0 {
        return {}, false
    }

    if audio_group_is_effective_paused(sound.group_hash) {
        return {}, false
    }

    variation_index := 0
    if len(sound.variations) > 1 {
        variation_index = int(rand.uint32() % u32(len(sound.variations)))
    }
    source_sound := sound.variations[variation_index]

    clamped_user_volume := clamp(volume, 0.0, 1.0)
    clamped_user_pan := clamp(pan, -1.0, 1.0)
    clamped_user_pitch := max(0.001, pitch)

    group_volume := audio_group_get_effective_volume(sound.group_hash)
    effective_volume := clamp(sound.base_volume * group_volume * clamped_user_volume * spatial_volume_multiplier, 0.0, 1.0)
    if effective_volume <= 0.0 {
        return {}, false
    }

    group_pitch := audio_group_get_effective_pitch(sound.group_hash)
    pitch_offset: f32 = 0.0
    if sound.pitch_variance > 0.0 {
        pitch_offset = rand.float32_range(-sound.pitch_variance, sound.pitch_variance)
    }

    base_pitch := max(0.001, sound.base_pitch * (1.0 + pitch_offset))
    effective_pitch := max(0.001, base_pitch * group_pitch * clamped_user_pitch)

    voice := acquire_sound_voice()
    if voice == nil {
        return {}, false
    }

    voice.alias = rl.LoadSoundAlias(source_sound)
    if !rl.IsSoundValid(voice.alias) {
        voice.is_active = false

        return {}, false
    }

    voice.sound_hash = sound_hash
    voice.group_hash = sound.group_hash
    voice.base_volume = sound.base_volume
    voice.base_pitch = base_pitch
    voice.user_volume = clamped_user_volume
    voice.user_pitch = clamped_user_pitch
    voice.user_pan = clamped_user_pan
    voice.applied_volume = effective_volume
    voice.applied_pitch = effective_pitch
    voice.applied_pan = clamped_user_pan
    voice.is_spatial = is_spatial
    voice.spatial_3d = spatial_3d
    voice.position_2d = position_2d
    voice.position_3d = position_3d
    voice.minimum_distance = minimum_distance
    voice.maximum_distance = maximum_distance
    voice.is_paused = false
    voice.is_stream_paused = false

    rl.SetSoundVolume(voice.alias, effective_volume)
    rl.SetSoundPitch(voice.alias, effective_pitch)
    rl.SetSoundPan(voice.alias, clamped_user_pan)
    rl.PlaySound(voice.alias)

    return Sound_Voice_Handle{index = voice.id, generation = voice.generation}, true
}
