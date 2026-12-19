package slate

import "base:runtime"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants & Metatables
// =============================================================================

@(private)
VOICE_METATABLE :: "slate.Sound_Voice_Handle"

// =============================================================================
// Lua Procedures (Master & Listeners)
// =============================================================================

@(private = "file")
lua_audio_set_master_volume :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_master_volume(lua_argument_float(L, 1, 1.0))

    return 0
}

@(private = "file")
lua_audio_get_master_volume :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_float(L, get_master_volume())
}

@(private = "file")
lua_audio_set_listener_2d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    set_audio_listener_2d(lua_next_vector2(&cursor))

    return 0
}

@(private = "file")
lua_audio_clear_listener_2d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    clear_audio_listener_2d()

    return 0
}

@(private = "file")
lua_audio_set_listener_3d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    set_audio_listener_3d(lua_next_vector3(&cursor))

    return 0
}

@(private = "file")
lua_audio_clear_listener_3d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    clear_audio_listener_3d()

    return 0
}

// =============================================================================
// Lua Procedures (Sound & Music Playback)
// =============================================================================

@(private = "file")
lua_audio_play_sound :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    resource_id := lua_argument_string(L, 1)
    volume := lua_argument_float(L, 2, 1.0)
    pitch := lua_argument_float(L, 3, 1.0)
    pan := lua_argument_float(L, 4, 0.0)
    loop := lua_argument_boolean(L, 5, false)

    voice, success := play_sound(resource_id, volume, pitch, pan, loop)
    if !success {
        return lua_return_nil(L)
    }

    script_push_handle(L, voice, VOICE_METATABLE)

    return 1
}

@(private = "file")
lua_audio_play_sound_2d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    resource_id := lua_next_string(&cursor)
    position := lua_next_vector2(&cursor)
    volume := lua_next_float(&cursor, 1.0)
    pitch := lua_next_float(&cursor, 1.0)
    minimum_distance := lua_next_float(&cursor, 120.0)
    maximum_distance := lua_next_float(&cursor, 900.0)
    loop := lua_next_boolean(&cursor, false)

    voice, success := play_sound_2d(resource_id, position, volume, pitch, minimum_distance, maximum_distance, loop)
    if !success {
        return lua_return_nil(L)
    }

    script_push_handle(L, voice, VOICE_METATABLE)

    return 1
}

@(private = "file")
lua_audio_play_sound_3d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    cursor := lua_cursor(L, 1)
    resource_id := lua_next_string(&cursor)
    position := lua_next_vector3(&cursor)
    volume := lua_next_float(&cursor, 1.0)
    pitch := lua_next_float(&cursor, 1.0)
    minimum_distance := lua_next_float(&cursor, 1.0)
    maximum_distance := lua_next_float(&cursor, 35.0)
    loop := lua_next_boolean(&cursor, false)

    voice, success := play_sound_3d(resource_id, position, volume, pitch, minimum_distance, maximum_distance, loop)
    if !success {
        return lua_return_nil(L)
    }

    script_push_handle(L, voice, VOICE_METATABLE)

    return 1
}

@(private = "file")
lua_audio_stop_sound :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        if voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice); valid {
            stop_sound_voice(voice)
        }
    } else if lua.type(L, 1) == .STRING {
        stop_sound(lua_argument_string(L, 1))
    }

    return 0
}

@(private = "file")
lua_audio_stop_all_sounds :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    stop_all_sounds()

    return 0
}

@(private = "file")
lua_audio_play_music :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    play_music(lua_argument_string(L, 1), lua_argument_float(L, 2, 0.0))

    return 0
}

@(private = "file")
lua_audio_stop_music :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    stop_music(lua_argument_float(L, 1, 0.0))

    return 0
}

@(private = "file")
lua_audio_pause_music :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    pause_music()

    return 0
}

@(private = "file")
lua_audio_resume_music :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    resume_music()

    return 0
}

@(private = "file")
lua_audio_is_music_playing :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, music_is_playing())
}

// =============================================================================
// Lua Procedures (Voice Metatable Controls)
// =============================================================================

@(private = "file")
lua_audio_voice_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice)

    return lua_return_boolean(L, valid && sound_voice_is_valid(voice))
}

@(private = "file")
lua_audio_voice_is_playing :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice)

    return lua_return_boolean(L, valid && sound_voice_is_playing(voice))
}

@(private = "file")
lua_audio_voice_pause :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice); valid {
        pause_sound_voice(voice)
    }

    return 0
}

@(private = "file")
lua_audio_voice_resume :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice); valid {
        resume_sound_voice(voice)
    }

    return 0
}

@(private = "file")
lua_audio_voice_set_volume :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice); valid {
        set_sound_voice_volume(voice, lua_argument_float(L, 2, 1.0))
    }

    return 0
}

@(private = "file")
lua_audio_voice_set_pitch :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice); valid {
        set_sound_voice_pitch(voice, lua_argument_float(L, 2, 1.0))
    }

    return 0
}

@(private = "file")
lua_audio_voice_set_pan :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice); valid {
        set_sound_voice_pan(voice, lua_argument_float(L, 2, 0.0))
    }

    return 0
}

@(private = "file")
lua_audio_voice_set_looping :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice); valid {
        set_sound_voice_looping(voice, lua_argument_boolean(L, 2, true))
    }

    return 0
}

@(private = "file")
lua_audio_voice_is_looping :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice)

    return lua_return_boolean(L, valid && sound_voice_is_looping(voice))
}

@(private = "file")
lua_audio_voice_set_position_2d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice); valid {
        cursor := lua_cursor(L, 2)
        set_sound_voice_position_2d(voice, lua_next_vector2(&cursor))
    }

    return 0
}

@(private = "file")
lua_audio_voice_set_position_3d :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if voice, valid := script_to_handle(L, 1, VOICE_METATABLE, Sound_Voice); valid {
        cursor := lua_cursor(L, 2)
        set_sound_voice_position_3d(voice, lua_next_vector3(&cursor))
    }

    return 0
}

// =============================================================================
// Lua Procedures (Audio Groups)
// =============================================================================

@(private = "file")
lua_audio_set_group_volume :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_audio_group_volume(lua_argument_string(L, 1), lua_argument_float(L, 2, 1.0))

    return 0
}

@(private = "file")
lua_audio_set_group_pitch :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_audio_group_pitch(lua_argument_string(L, 1), lua_argument_float(L, 2, 1.0))

    return 0
}

@(private = "file")
lua_audio_set_group_muted :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_audio_group_muted(lua_argument_string(L, 1), lua_argument_boolean(L, 2, false))

    return 0
}

@(private = "file")
lua_audio_set_group_paused :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_audio_group_paused(lua_argument_string(L, 1), lua_argument_boolean(L, 2, false))

    return 0
}

@(private = "file")
lua_audio_is_group_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    _, exists := get_audio_group_handle(lua_argument_string(L, 1))

    return lua_return_boolean(L, exists)
}

@(private = "file")
lua_audio_get_group_volume :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, exists := get_audio_group_handle(lua_argument_string(L, 1)); exists {
        return lua_return_float(L, audio_group_get_volume(handle))
    }

    return lua_return_float(L, 0.0)
}

@(private = "file")
lua_audio_get_group_pitch :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, exists := get_audio_group_handle(lua_argument_string(L, 1)); exists {
        return lua_return_float(L, audio_group_get_pitch(handle))
    }

    return lua_return_float(L, 1.0)
}

@(private = "file")
lua_audio_is_group_muted :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, exists := get_audio_group_handle(lua_argument_string(L, 1)); exists {
        return lua_return_boolean(L, audio_group_is_muted(handle))
    }

    return lua_return_boolean(L, false)
}

@(private = "file")
lua_audio_is_group_paused :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, exists := get_audio_group_handle(lua_argument_string(L, 1)); exists {
        return lua_return_boolean(L, audio_group_is_paused(handle))
    }

    return lua_return_boolean(L, false)
}

@(private = "file")
lua_audio_get_sound_variation_count :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, exists := get_sound_handle(lua_argument_string(L, 1)); exists {
        return lua_return_integer(L, sound_get_variation_count(handle))
    }

    return lua_return_integer(L, 0)
}

@(private = "file")
lua_audio_get_sound_base_volume :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, exists := get_sound_handle(lua_argument_string(L, 1)); exists {
        return lua_return_float(L, sound_get_base_volume(handle))
    }

    return lua_return_float(L, 0.0)
}

@(private = "file")
lua_audio_get_sound_base_pitch :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, exists := get_sound_handle(lua_argument_string(L, 1)); exists {
        return lua_return_float(L, sound_get_base_pitch(handle))
    }

    return lua_return_float(L, 1.0)
}

@(private = "file")
lua_audio_get_music_base_volume :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, exists := get_music_handle(lua_argument_string(L, 1)); exists {
        return lua_return_float(L, music_get_base_volume(handle))
    }

    return lua_return_float(L, 0.0)
}

@(private = "file")
lua_audio_get_music_base_pitch :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if handle, exists := get_music_handle(lua_argument_string(L, 1)); exists {
        return lua_return_float(L, music_get_base_pitch(handle))
    }

    return lua_return_float(L, 1.0)
}

@(private = "file")
lua_audio_unregister_sound :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, unregister_sound(lua_argument_string(L, 1)))
}

@(private = "file")
lua_audio_unregister_music :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, unregister_music(lua_argument_string(L, 1)))
}

@(private = "file")
lua_audio_unregister_group :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, unregister_audio_group(lua_argument_string(L, 1)))
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
VOICE_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_audio_voice_is_valid},
    {"is_playing", lua_audio_voice_is_playing},
    {"stop", lua_audio_stop_sound},
    {"pause", lua_audio_voice_pause},
    {"resume", lua_audio_voice_resume},
    {"set_volume", lua_audio_voice_set_volume},
    {"set_pitch", lua_audio_voice_set_pitch},
    {"set_pan", lua_audio_voice_set_pan},
    {"set_looping", lua_audio_voice_set_looping},
    {"is_looping", lua_audio_voice_is_looping},
    {"set_position", lua_audio_voice_set_position_2d},
    {"set_position_3d", lua_audio_voice_set_position_3d},
}

@(private = "file")
MODULE_AUDIO_FUNCTIONS := [?]Lua_Function {
    {"set_master_volume", lua_audio_set_master_volume},
    {"get_master_volume", lua_audio_get_master_volume},
    {"set_listener_2d", lua_audio_set_listener_2d},
    {"clear_listener_2d", lua_audio_clear_listener_2d},
    {"set_listener_3d", lua_audio_set_listener_3d},
    {"clear_listener_3d", lua_audio_clear_listener_3d},
    {"play_sound", lua_audio_play_sound},
    {"play_sound_2d", lua_audio_play_sound_2d},
    {"play_sound_3d", lua_audio_play_sound_3d},
    {"stop_sound", lua_audio_stop_sound},
    {"stop_all_sounds", lua_audio_stop_all_sounds},
    {"play_music", lua_audio_play_music},
    {"stop_music", lua_audio_stop_music},
    {"pause_music", lua_audio_pause_music},
    {"resume_music", lua_audio_resume_music},
    {"is_music_playing", lua_audio_is_music_playing},
    {"set_group_volume", lua_audio_set_group_volume},
    {"set_group_pitch", lua_audio_set_group_pitch},
    {"set_group_muted", lua_audio_set_group_muted},
    {"set_group_paused", lua_audio_set_group_paused},
    {"is_voice_valid", lua_audio_voice_is_valid},
    {"is_voice_playing", lua_audio_voice_is_playing},
    {"pause_voice", lua_audio_voice_pause},
    {"resume_voice", lua_audio_voice_resume},
    {"set_voice_volume", lua_audio_voice_set_volume},
    {"set_voice_pitch", lua_audio_voice_set_pitch},
    {"set_voice_pan", lua_audio_voice_set_pan},
    {"set_voice_looping", lua_audio_voice_set_looping},
    {"is_voice_looping", lua_audio_voice_is_looping},
    {"set_voice_position", lua_audio_voice_set_position_2d},
    {"set_voice_position_3d", lua_audio_voice_set_position_3d},
    {"is_group_valid", lua_audio_is_group_valid},
    {"get_group_volume", lua_audio_get_group_volume},
    {"get_group_pitch", lua_audio_get_group_pitch},
    {"is_group_muted", lua_audio_is_group_muted},
    {"is_group_paused", lua_audio_is_group_paused},
    {"get_sound_variation_count", lua_audio_get_sound_variation_count},
    {"get_sound_base_volume", lua_audio_get_sound_base_volume},
    {"get_sound_base_pitch", lua_audio_get_sound_base_pitch},
    {"get_music_base_volume", lua_audio_get_music_base_volume},
    {"get_music_base_pitch", lua_audio_get_music_base_pitch},
    {"unregister_sound", lua_audio_unregister_sound},
    {"unregister_music", lua_audio_unregister_music},
    {"unregister_group", lua_audio_unregister_group},
}

@(private = "file")
module_audio := Lua_Module{"slate.audio", MODULE_AUDIO_FUNCTIONS[:]}

@(private)
script_register_module_audio :: proc() {
    script_register_handle_metatable(VOICE_METATABLE, VOICE_HANDLE_METHODS[:])
    script_register_module(&module_audio)
}
