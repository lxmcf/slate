---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Voice Handle Metatable
-- =============================================================================

---Voice handle for controlling an actively playing sound instance.
---@class slate.Sound_Voice_Handle : userdata
local Sound_Voice_Handle = {}

---Returns whether this voice handle is currently active and valid.
---@return boolean is_valid
function Sound_Voice_Handle:is_valid() end

---Returns whether this voice instance is currently playing.
---@return boolean is_playing
function Sound_Voice_Handle:is_playing() end

---Stops this sound voice playback immediately.
function Sound_Voice_Handle:stop() end

---Pauses playback of this sound voice instance.
function Sound_Voice_Handle:pause() end

---Resumes playback of this paused sound voice instance.
function Sound_Voice_Handle:resume() end

---Sets the playback volume of this voice instance.
---@param volume? number Default is 1.0.
function Sound_Voice_Handle:set_volume(volume) end

---Sets the playback pitch modifier of this voice instance.
---@param pitch? number Default is 1.0.
function Sound_Voice_Handle:set_pitch(pitch) end

---Sets the stereo balance panning (-1.0 left to 1.0 right).
---@param pan? number Default is 0.0 centre.
function Sound_Voice_Handle:set_pan(pan) end

---Sets the two-dimensional world position for spatial audio calculation.
---@param position_x number
---@param position_y number
function Sound_Voice_Handle:set_position(position_x, position_y) end

---Sets the three-dimensional world position for spatial audio calculation.
---@param position_x number
---@param position_y number
---@param position_z number
function Sound_Voice_Handle:set_position_3d(position_x, position_y, position_z) end

-- =============================================================================
-- Slate Audio Subsystem
-- =============================================================================

---Audio subsystem module.
---@class slate.audio
slate.audio = {}

---Sets the master audio volume level.
---@param volume? number Volume level from 0.0 to 1.0 (default is 1.0).
function slate.audio.set_master_volume(volume) end

---Retrieves the current master audio volume level.
---@return number volume
function slate.audio.get_master_volume() end

---Sets the two-dimensional spatial audio listener position.
---@param position_x number
---@param position_y number
function slate.audio.set_listener_2d(position_x, position_y) end

---Sets the three-dimensional spatial audio listener position.
---@param position_x number
---@param position_y number
---@param position_z number
function slate.audio.set_listener_3d(position_x, position_y, position_z) end

---Clears the two-dimensional listener position.
function slate.audio.clear_listener_2d() end

---Clears the three-dimensional listener position override.
function slate.audio.clear_listener_3d() end

---Plays a sound resource.
---@param resource_identifier string
---@param volume? number Default is 1.0.
---@param pitch? number Default is 1.0.
---@param pan? number Default is 0.0 (-1.0 left to 1.0 right).
---@return slate.Sound_Voice_Handle? voice_handle
function slate.audio.play_sound(resource_identifier, volume, pitch, pan) end

---Plays a sound resource at a specified two-dimensional spatial position.
---@param resource_identifier string
---@param position_x number
---@param position_y number
---@param volume? number Default is 1.0.
---@param pitch? number Default is 1.0.
---@param minimum_distance? number Default is 120.0.
---@param maximum_distance? number Default is 900.0.
---@return slate.Sound_Voice_Handle? voice_handle
function slate.audio.play_sound_2d(resource_identifier, position_x, position_y, volume, pitch, minimum_distance,
                                   maximum_distance)
end

---Plays a sound resource at a specified three-dimensional spatial position.
---@param resource_identifier string
---@param position_x number
---@param position_y number
---@param position_z number
---@param volume? number Default is 1.0.
---@param pitch? number Default is 1.0.
---@param minimum_distance? number Default is 1.0.
---@param maximum_distance? number Default is 35.0.
---@return slate.Sound_Voice_Handle? voice_handle
function slate.audio.play_sound_3d(resource_identifier, position_x, position_y, position_z, volume, pitch,
                                   minimum_distance, maximum_distance)
end

---Stops a sound by its resource identifier or by its active voice handle.
---@param target string | slate.Sound_Voice_Handle
function slate.audio.stop_sound(target) end

---Stops all currently playing sounds.
function slate.audio.stop_all_sounds() end

---Plays background music with an optional fade-in duration.
---@param resource_identifier string
---@param fade_in_duration? number Duration in seconds (default is 0.0).
function slate.audio.play_music(resource_identifier, fade_in_duration) end

---Stops background music with an optional fade-out duration.
---@param fade_out_duration? number Duration in seconds (default is 0.0).
function slate.audio.stop_music(fade_out_duration) end

---Pauses background music playback.
function slate.audio.pause_music() end

---Resumes paused background music playback.
function slate.audio.resume_music() end

---Returns whether music is currently playing.
---@return boolean is_playing
function slate.audio.is_music_playing() end

---Sets the volume level for a designated audio channel group.
---@param group_name string
---@param volume? number Default is 1.0.
function slate.audio.set_group_volume(group_name, volume) end

---Sets the playback pitch for a designated audio channel group.
---@param group_name string
---@param pitch? number Default is 1.0.
function slate.audio.set_group_pitch(group_name, pitch) end

---Sets whether an audio group is muted.
---@param group_name string
---@param muted? boolean Default is false.
function slate.audio.set_group_muted(group_name, muted) end

---Sets whether an audio group is paused.
---@param group_name string
---@param paused? boolean Default is false.
function slate.audio.set_group_paused(group_name, paused) end

---Checks whether a specific voice handle is active and valid.
---@param voice_handle slate.Sound_Voice_Handle
---@return boolean is_valid
function slate.audio.is_voice_valid(voice_handle) end

---Checks whether a specific voice handle is currently playing.
---@param voice_handle slate.Sound_Voice_Handle
---@return boolean is_playing
function slate.audio.is_voice_playing(voice_handle) end

---Pauses playback for a specific voice handle.
---@param voice_handle slate.Sound_Voice_Handle
function slate.audio.pause_voice(voice_handle) end

---Resumes paused playback for a specific voice handle.
---@param voice_handle slate.Sound_Voice_Handle
function slate.audio.resume_voice(voice_handle) end

---Sets volume for a specific voice handle.
---@param voice_handle slate.Sound_Voice_Handle
---@param volume? number Default is 1.0.
function slate.audio.set_voice_volume(voice_handle, volume) end

---Sets pitch for a specific voice handle.
---@param voice_handle slate.Sound_Voice_Handle
---@param pitch? number Default is 1.0.
function slate.audio.set_voice_pitch(voice_handle, pitch) end

---Sets pan for a specific voice handle (-1.0 left to 1.0 right).
---@param voice_handle slate.Sound_Voice_Handle
---@param pan? number Default is 0.0.
function slate.audio.set_voice_pan(voice_handle, pan) end

---Sets the two-dimensional spatial position for a specific voice handle.
---@param voice_handle slate.Sound_Voice_Handle
---@param position_x number
---@param position_y number
function slate.audio.set_voice_position(voice_handle, position_x, position_y) end

---Sets the three-dimensional spatial position for an active voice handle.
---@param voice_handle slate.Sound_Voice_Handle
---@param position_x number
---@param position_y number
---@param position_z number
function slate.audio.set_voice_position_3d(voice_handle, position_x, position_y, position_z) end

---Checks whether an audio group resource identifier is registered and valid.
---@param group_name string
---@return boolean is_valid
function slate.audio.is_group_valid(group_name) end

---Retrieves the local volume level for a designated audio channel group.
---@param group_name string
---@return number volume
function slate.audio.get_group_volume(group_name) end

---Retrieves the local playback pitch for a designated audio channel group.
---@param group_name string
---@return number pitch
function slate.audio.get_group_pitch(group_name) end

---Returns whether an audio group is currently muted.
---@param group_name string
---@return boolean is_muted
function slate.audio.is_group_muted(group_name) end

---Returns whether an audio group is currently paused.
---@param group_name string
---@return boolean is_paused
function slate.audio.is_group_paused(group_name) end

---Retrieves the number of sound variations registered for a sound resource.
---@param resource_identifier string
---@return integer variation_count
function slate.audio.get_sound_variation_count(resource_identifier) end

---Retrieves the base volume configured for a sound resource.
---@param resource_identifier string
---@return number base_volume
function slate.audio.get_sound_base_volume(resource_identifier) end

---Retrieves the base pitch configured for a sound resource.
---@param resource_identifier string
---@return number base_pitch
function slate.audio.get_sound_base_pitch(resource_identifier) end

---Retrieves the base volume configured for a music resource.
---@param resource_identifier string
---@return number base_volume
function slate.audio.get_music_base_volume(resource_identifier) end

---Retrieves the base pitch configured for a music resource.
---@param resource_identifier string
---@return number base_pitch
function slate.audio.get_music_base_pitch(resource_identifier) end

---Unregisters and unloads a sound resource from the sound registry.
---@param resource_identifier string
---@return boolean removed
function slate.audio.unregister_sound(resource_identifier) end

---Unregisters and unloads a music resource from the music registry.
---@param resource_identifier string
---@return boolean removed
function slate.audio.unregister_music(resource_identifier) end

---Unregisters an audio group from the audio group registry.
---@param group_name string
---@return boolean removed
function slate.audio.unregister_group(group_name) end

return slate.audio
