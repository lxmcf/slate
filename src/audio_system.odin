package slate

import "core:math"
import "core:path/slashpath"
import "log"
import rl "vendor:raylib"

// =============================================================================
// State
// =============================================================================

@(private = "file")
_audio_manager: struct {
    is_initialised:              bool,
    master_volume:               f32,
    custom_listener_2d:          Vector2,
    has_custom_listener_2d:      bool,
    custom_listener_position_3d: Vector3,
    has_custom_listener_3d:      bool,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
AUDIO_SUBSYSTEM :: Subsystem {
    label      = "Audio",
    init       = audio_subsystem_init,
    register   = audio_subsystem_register,
    pre_step   = nil,
    fixed_step = nil,
    step       = nil,
    post_step  = audio_subsystem_step,
    shutdown   = audio_subsystem_shutdown,
}

@(private = "file")
audio_subsystem_init :: proc() -> bool {
    if _audio_manager.is_initialised {
        return true
    }

    rl.InitAudioDevice()
    if !rl.IsAudioDeviceReady() {
        log.error("Failed to initialise Raylib audio device")

        return false
    }

    _audio_manager.master_volume = 1.0
    rl.SetMasterVolume(1.0)

    audio_groups_init()
    sounds_init()
    music_init()

    _audio_manager.is_initialised = true
    log.infof("Audio device initialised successfully")

    return true
}

@(private = "file")
audio_subsystem_register :: proc() {
    register_data_loader("audio_groups", DEFAULT_JSON_PIPELINE_FORMAT, audio_group_loader, "Audio Groups")
    register_asset_loader("sounds", DEFAULT_JSON_PIPELINE_FORMAT, sound_loader, "Sounds")
    register_asset_loader("music", DEFAULT_JSON_PIPELINE_FORMAT, music_loader, "Music")
}

@(private = "file")
audio_subsystem_step :: proc(delta_time: f32) {
    if !_audio_manager.is_initialised {
        return
    }

    sounds_update(delta_time)
    music_update(delta_time)
}

@(private = "file")
audio_subsystem_shutdown :: proc() {
    if !_audio_manager.is_initialised {
        return
    }

    music_shutdown()
    sounds_shutdown()
    audio_groups_shutdown()

    rl.CloseAudioDevice()
    _audio_manager.is_initialised = false
}

// =============================================================================
// Master Audio Volume Controls
// =============================================================================

set_master_volume :: proc(volume: f32) {
    clamped_volume := clamp(volume, 0.0, 1.0)
    _audio_manager.master_volume = clamped_volume

    if _audio_manager.is_initialised {
        rl.SetMasterVolume(clamped_volume)
    }
}

get_master_volume :: proc() -> f32 {
    if _audio_manager.is_initialised {
        return rl.GetMasterVolume()
    }

    return _audio_manager.master_volume
}

// =============================================================================
// Spatial Audio Listeners (2D & 3D)
// =============================================================================

set_audio_listener_2d :: proc(position: Vector2) {
    _audio_manager.custom_listener_2d = position
    _audio_manager.has_custom_listener_2d = true
}

clear_audio_listener_2d :: proc() {
    _audio_manager.has_custom_listener_2d = false
}

set_audio_listener_3d :: proc(position: Vector3) {
    _audio_manager.custom_listener_position_3d = position
    _audio_manager.has_custom_listener_3d = true
}

clear_audio_listener_3d :: proc() {
    _audio_manager.has_custom_listener_3d = false
}

@(private)
get_active_audio_listener_2d :: proc() -> (listener_position: Vector2, listener_right: Vector2) {
    if _audio_manager.has_custom_listener_2d {
        return _audio_manager.custom_listener_2d, Vector2{1.0, 0.0}
    }

    view_position := view_get_position()
    view_rotation := view_get_rotation()

    if view_rotation != 0.0 {
        radians := view_rotation * math.RAD_PER_DEG

        return view_position, Vector2{math.cos(radians), math.sin(radians)}
    }

    return view_position, Vector2{1.0, 0.0}
}

@(private)
get_active_audio_listener_3d :: proc() -> (listener_position: Vector3, listener_right: Vector3) {
    if _audio_manager.has_custom_listener_3d {
        return _audio_manager.custom_listener_position_3d, Vector3{1.0, 0.0, 0.0}
    }

    return camera_get_position(), camera_get_right()
}

// =============================================================================
// Internal Helpers
// =============================================================================

@(private)
get_audio_file_extension_cstring :: proc(file_path: string) -> cstring {
    extension_buffer: [16]u8
    extension := buffer_write_string_lower(&extension_buffer, slashpath.ext(file_path))

    switch extension {
    case ".wav":
        return ".wav"
    case ".ogg":
        return ".ogg"
    case ".mp3":
        return ".mp3"
    case ".qoa":
        return ".qoa"
    case ".flac":
        return ".flac"
    case ".xm":
        return ".xm"
    case ".mod":
        return ".mod"
    }

    return ".wav"
}
