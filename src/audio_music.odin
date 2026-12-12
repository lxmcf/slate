package slate

import "core:encoding/json"

import rl "vendor:raylib"

import "log"

// =============================================================================
// Types & Handles
// =============================================================================

@(private)
Music_Asset :: struct {
    stream:       rl.Music,
    audio_buffer: []u8,
    group_hash:   Resource_Hash,
    base_volume:  f32,
    base_pitch:   f32,
    loop:         bool,
}

Music_Handle :: Handle(Music_Asset)

@(private = "file")
Fade_State :: enum {
    None,
    Fade_In,
    Fade_Out,
}

@(private = "file")
Active_Music_Track :: struct {
    hash:              Resource_Hash,
    fade_state:        Fade_State,
    fade_timer:        f32,
    fade_duration:     f32,
    current_volume:    f32,
    fade_start_volume: f32,
    stop_on_fade_out:  bool,
    paused:            bool,
    is_stream_paused:  bool,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_music_manager: struct {
    registry:     Registry(Music_Asset),
    active_music: Active_Music_Track,
    has_active:   bool,
    fading_music: [dynamic]Active_Music_Track,
}

// =============================================================================
// Lifecycle
// =============================================================================

@(private)
music_init :: proc() {
    registry_init(&_music_manager.registry, music_destroy)
    _music_manager.fading_music = make([dynamic]Active_Music_Track)
}

@(private)
music_shutdown :: proc() {
    stop_music(0.0)

    for fading_track in _music_manager.fading_music {
        if music_asset, exists := registry_get(&_music_manager.registry, fading_track.hash); exists {
            rl.StopMusicStream(music_asset.stream)
        }
    }

    delete(_music_manager.fading_music)
    _music_manager.fading_music = nil

    registry_destroy(&_music_manager.registry)
}

@(private = "file")
music_destroy :: proc(music_asset: ^Music_Asset) {
    if music_asset.stream.ctxData != nil {
        rl.StopMusicStream(music_asset.stream)
        rl.UnloadMusicStream(music_asset.stream)
    }

    if len(music_asset.audio_buffer) > 0 {
        delete(music_asset.audio_buffer)
        music_asset.audio_buffer = nil
    }
}

// =============================================================================
// Public Handle Retrieval & Inspection
// =============================================================================

get_music_handle :: #force_inline proc(resource_id: string) -> (Music_Handle, bool) #optional_ok {
    return registry_get_handle(&_music_manager.registry, resource_id)
}

music_is_valid :: #force_inline proc(handle: Music_Handle) -> bool {
    _, exists := registry_get(&_music_manager.registry, handle)

    return exists
}

music_is_playing :: proc() -> bool {
    if !_music_manager.has_active {
        return false
    }

    if music_asset, exists := registry_get(&_music_manager.registry, _music_manager.active_music.hash); exists {
        return rl.IsMusicStreamPlaying(music_asset.stream)
    }

    return false
}

music_get_base_volume :: proc(handle: Music_Handle) -> f32 {
    if music_asset, exists := registry_get(&_music_manager.registry, handle); exists {
        return music_asset.base_volume
    }

    return 0.0
}

music_get_base_pitch :: proc(handle: Music_Handle) -> f32 {
    if music_asset, exists := registry_get(&_music_manager.registry, handle); exists {
        return music_asset.base_pitch
    }

    return 1.0
}

// =============================================================================
// Unregistration
// =============================================================================

unregister_music_by_handle :: proc(handle: Music_Handle) -> bool {
    music_hash, exists := registry_get_hash_by_handle(&_music_manager.registry, handle)
    if !exists {
        return false
    }

    if _music_manager.has_active && _music_manager.active_music.hash == music_hash {
        _music_manager.has_active = false
    }

    #reverse for fading_track, index in _music_manager.fading_music {
        if fading_track.hash == music_hash {
            ordered_remove(&_music_manager.fading_music, index)
        }
    }

    return registry_remove(&_music_manager.registry, handle)
}

unregister_music_by_resource_id :: proc(resource_id: string) -> bool {
    handle, exists := get_music_handle(resource_id)
    if !exists {
        return false
    }

    return unregister_music_by_handle(handle)
}

unregister_music :: proc {
    unregister_music_by_handle,
    unregister_music_by_resource_id,
}

// =============================================================================
// Public Playback Controls
// =============================================================================

play_music_by_handle :: proc(handle: Music_Handle, fade_in_duration: f32 = 0.0) {
    if music_hash, exists := registry_get_hash_by_handle(&_music_manager.registry, handle); exists {
        play_music_hash_impl(music_hash, fade_in_duration)
    } else {
        log.errorf("Music handle %v is invalid or stale", handle)
    }
}

play_music_by_resource_id :: proc(resource_id: string, fade_in_duration: f32 = 0.0) {
    music_hash := resource_hash(resource_id)
    if _, exists := registry_get(&_music_manager.registry, music_hash); exists {
        play_music_hash_impl(music_hash, fade_in_duration)
    } else {
        log.errorf("Music '%s' not found", resource_id)
    }
}

play_music :: proc {
    play_music_by_handle,
    play_music_by_resource_id,
}

stop_music :: proc(fade_out_duration: f32 = 0.0) {
    if !_music_manager.has_active {
        return
    }

    active_track := &_music_manager.active_music
    music_asset, exists := registry_get(&_music_manager.registry, active_track.hash)
    group_is_paused := exists ? audio_group_is_effective_paused(music_asset.group_hash) : false

    if fade_out_duration <= 0.0 || !exists || active_track.paused || group_is_paused {
        if exists {
            rl.StopMusicStream(music_asset.stream)
        }
        _music_manager.has_active = false
    } else {
        begin_track_fade_out(active_track, fade_out_duration)
    }
}

pause_music :: proc() {
    if !_music_manager.has_active {
        return
    }

    active_track := &_music_manager.active_music
    active_track.paused = true
    active_track.is_stream_paused = true

    if music_asset, exists := registry_get(&_music_manager.registry, active_track.hash); exists {
        rl.PauseMusicStream(music_asset.stream)
    }
}

resume_music :: proc() {
    if !_music_manager.has_active {
        return
    }

    active_track := &_music_manager.active_music
    active_track.paused = false

    if music_asset, exists := registry_get(&_music_manager.registry, active_track.hash); exists {
        if !audio_group_is_effective_paused(music_asset.group_hash) {
            rl.ResumeMusicStream(music_asset.stream)
            active_track.is_stream_paused = false
        }
    }
}

// =============================================================================
// Frame Execution
// =============================================================================

@(private)
music_update :: proc(delta_time: f32) {
    #reverse for &fading_track, index in _music_manager.fading_music {
        music_asset, exists := registry_get(&_music_manager.registry, fading_track.hash)
        if !exists {
            ordered_remove(&_music_manager.fading_music, index)
            continue
        }

        if !sync_and_update_music_track(&fading_track, music_asset, audio_group_is_effective_paused(music_asset.group_hash)) {
            continue
        }

        progress := advance_fade_progress(&fading_track, delta_time)
        fading_track.current_volume = fading_track.fade_start_volume * (1.0 - progress)
        apply_music_track_mix(music_asset, fading_track.current_volume)

        if progress >= 1.0 {
            rl.StopMusicStream(music_asset.stream)
            ordered_remove(&_music_manager.fading_music, index)
        }
    }

    if !_music_manager.has_active {
        return
    }

    active_track := &_music_manager.active_music
    music_asset, exists := registry_get(&_music_manager.registry, active_track.hash)
    if !exists {
        _music_manager.has_active = false
        return
    }

    should_pause := audio_group_is_effective_paused(music_asset.group_hash) || active_track.paused
    if !sync_and_update_music_track(active_track, music_asset, should_pause) {
        return
    }

    if !music_asset.loop && !rl.IsMusicStreamPlaying(music_asset.stream) {
        rl.StopMusicStream(music_asset.stream)
        _music_manager.has_active = false
        return
    }

    switch active_track.fade_state {
    case .Fade_In:
        progress := advance_fade_progress(active_track, delta_time)
        active_track.current_volume = active_track.fade_start_volume + (1.0 - active_track.fade_start_volume) * progress
        if progress >= 1.0 {
            active_track.fade_state = .None
            active_track.current_volume = 1.0
        }

    case .Fade_Out:
        progress := advance_fade_progress(active_track, delta_time)
        active_track.current_volume = active_track.fade_start_volume * (1.0 - progress)

        if progress >= 1.0 && active_track.stop_on_fade_out {
            rl.StopMusicStream(music_asset.stream)
            _music_manager.has_active = false
            return
        }

    case .None:
        active_track.current_volume = 1.0
    }

    apply_music_track_mix(music_asset, active_track.current_volume)
}

// =============================================================================
// Pipeline Asset Loader
// =============================================================================

@(private)
music_loader :: proc(files: []VFS_File) {
    Music_JSON :: struct {
        file:   string,
        name:   string,
        group:  string,
        volume: f32,
        pitch:  f32,
        loop:   bool,
    }

    scratch_buffer: [512]u8

    for file in files {
        raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            continue
        }

        data: Music_JSON
        data.volume = 1.0
        data.pitch = 1.0
        data.loop = true

        if unmarshal_error := json.unmarshal(raw_bytes, &data, allocator = context.temp_allocator); unmarshal_error != nil {
            continue
        }

        if len(data.file) == 0 {
            log.errorf("Music definition '%s' must specify a 'file'", vfs_file_identifier(file))
            continue
        }

        audio_resource_id, audio_found := vfs_resolve_asset_file_id(file, data.file, &scratch_buffer, .Assets)
        if !audio_found {
            log.errorf("Music stream '%s' not found for '%s'", audio_resource_id, vfs_file_identifier(file))
            continue
        }

        audio_stream_bytes, audio_read_success := vfs_read_bytes(audio_resource_id, context.allocator)
        if !audio_read_success || len(audio_stream_bytes) == 0 {
            log.errorf("Failed to read music stream '%s' for '%s'", audio_resource_id, vfs_file_identifier(file))
            if audio_stream_bytes != nil {
                delete(audio_stream_bytes)
            }

            continue
        }

        extension_cstring := get_audio_file_extension_cstring(data.file)
        music_stream := rl.LoadMusicStreamFromMemory(extension_cstring, raw_data(audio_stream_bytes), i32(len(audio_stream_bytes)))
        if music_stream.ctxData == nil {
            log.errorf("Raylib failed to decode music stream for '%s'", audio_resource_id)
            delete(audio_stream_bytes)

            continue
        }

        music_identifier := vfs_build_asset_id(file, data.name, &scratch_buffer)
        music_hash := register_resource_id(music_identifier)

        group_hash := Resource_Hash(0)
        if len(data.group) > 0 {
            group_identifier := vfs_resolve_relative_id(file, data.group, &scratch_buffer)
            group_hash = resource_hash(group_identifier)
        }

        music_stream.looping = data.loop

        asset := Music_Asset {
            stream       = music_stream,
            audio_buffer = audio_stream_bytes,
            group_hash   = group_hash,
            base_volume  = data.volume,
            base_pitch   = data.pitch,
            loop         = data.loop,
        }

        registry_register(&_music_manager.registry, music_hash, asset)
    }
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
begin_track_fade_out :: #force_inline proc(track: ^Active_Music_Track, duration: f32) {
    track.fade_state = .Fade_Out
    track.fade_timer = 0.0
    track.fade_duration = duration
    track.fade_start_volume = track.current_volume
    track.stop_on_fade_out = true
}

@(private = "file")
advance_fade_progress :: #force_inline proc(track: ^Active_Music_Track, delta_time: f32) -> f32 {
    track.fade_timer += delta_time
    return clamp(track.fade_timer / max(track.fade_duration, 0.001), 0.0, 1.0)
}

@(private = "file")
apply_music_track_mix :: #force_inline proc(music_asset: ^Music_Asset, track_volume: f32) {
    effective_volume := track_volume * music_asset.base_volume * audio_group_get_effective_volume(music_asset.group_hash)
    effective_pitch := music_asset.base_pitch * audio_group_get_effective_pitch(music_asset.group_hash)

    rl.SetMusicVolume(music_asset.stream, effective_volume)
    rl.SetMusicPitch(music_asset.stream, effective_pitch)
}

@(private = "file")
sync_and_update_music_track :: #force_inline proc(track: ^Active_Music_Track, music_asset: ^Music_Asset, should_pause: bool) -> bool {
    if should_pause {
        if !track.is_stream_paused {
            if rl.IsMusicStreamPlaying(music_asset.stream) {
                rl.PauseMusicStream(music_asset.stream)
            }
            track.is_stream_paused = true
        }
        return false
    }

    if track.is_stream_paused {
        rl.ResumeMusicStream(music_asset.stream)
        track.is_stream_paused = false
    }

    rl.UpdateMusicStream(music_asset.stream)
    return true
}

@(private = "file")
play_music_hash_impl :: proc(music_hash: Resource_Hash, fade_in_duration: f32) {
    new_asset, exists := registry_get(&_music_manager.registry, music_hash)
    if !exists {
        return
    }

    #reverse for fading_track, index in _music_manager.fading_music {
        if fading_track.hash == music_hash {
            rl.StopMusicStream(new_asset.stream)
            ordered_remove(&_music_manager.fading_music, index)
        }
    }

    if _music_manager.has_active {
        current_active := &_music_manager.active_music

        if current_active.hash == music_hash {
            current_active.stop_on_fade_out = false
            current_active.paused = false

            if fade_in_duration > 0.0 {
                current_active.fade_state = .Fade_In
                current_active.fade_timer = 0.0
                current_active.fade_duration = fade_in_duration
                current_active.fade_start_volume = current_active.current_volume
            } else {
                current_active.fade_state = .None
                current_active.current_volume = 1.0
            }

            if !rl.IsMusicStreamPlaying(new_asset.stream) && !audio_group_is_effective_paused(new_asset.group_hash) {
                rl.ResumeMusicStream(new_asset.stream)
                current_active.is_stream_paused = false
            }

            return
        }

        if fade_in_duration > 0.0 && !current_active.paused {
            old_track := current_active^
            begin_track_fade_out(&old_track, fade_in_duration)
            append(&_music_manager.fading_music, old_track)
        } else {
            if old_asset, old_exists := registry_get(&_music_manager.registry, current_active.hash); old_exists {
                rl.StopMusicStream(old_asset.stream)
            }
        }
    }

    rl.PlayMusicStream(new_asset.stream)

    group_is_paused := audio_group_is_effective_paused(new_asset.group_hash)
    if group_is_paused {
        rl.PauseMusicStream(new_asset.stream)
    }

    initial_volume: f32 = (fade_in_duration > 0.0) ? 0.0 : 1.0
    _music_manager.active_music = Active_Music_Track {
        hash              = music_hash,
        fade_state        = (fade_in_duration > 0.0) ? .Fade_In : .None,
        fade_timer        = 0.0,
        fade_duration     = fade_in_duration,
        current_volume    = initial_volume,
        fade_start_volume = 0.0,
        stop_on_fade_out  = false,
        paused            = false,
        is_stream_paused  = group_is_paused,
    }
    _music_manager.has_active = true

    apply_music_track_mix(new_asset, initial_volume)
}
