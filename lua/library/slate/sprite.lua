---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Sprite Handle Metatable
-- =============================================================================

---Handle to a loaded two-dimensional sprite sheet.
---@class slate.Sprite_Handle : userdata
local Sprite_Handle = {}

---Returns whether the underlying sprite asset is loaded and valid.
---@return boolean is_valid
function Sprite_Handle:is_valid() end

---Draws this sprite sheet frame at a two-dimensional position.
---@param position_x number
---@param position_y number
---@param frame? integer Frame index (default is 0).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function Sprite_Handle:draw(position_x, position_y, frame, scale_x, scale_y, rotation, tint) end

---Draws this sprite sheet frame stretched into a destination rectangle.
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param frame? integer Frame index (default is 0).
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function Sprite_Handle:draw_rect(destination_x, destination_y, destination_width, destination_height, frame, origin_x,
                                 origin_y, rotation, tint)
end

---Draws this sprite sheet frame as a 9-slice scalable panel.
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param frame? integer Frame index (default is 0).
---@param origin_x? number Origin offset X.
---@param origin_y? number Origin offset Y.
---@param rotation? number Rotation in degrees.
---@param tint? slate.Colour Default is white.
function Sprite_Handle:draw_nslice(destination_x, destination_y, destination_width, destination_height, frame, origin_x,
                                   origin_y, rotation, tint)
end

---Draws an animated clip from this sprite sheet at a position.
---@param clip_name string
---@param position_x number
---@param position_y number
---@param time? number Playback timer in seconds (default is -1.0 for engine clock).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function Sprite_Handle:draw_clip(clip_name, position_x, position_y, time, scale_x, scale_y, rotation, tint) end

---Draws an animated clip stretched into a destination rectangle.
---@param clip_name string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param time? number Playback timer in seconds (default is -1.0 for engine clock).
---@param origin_x? number Origin pivot X (default is 0.0).
---@param origin_y? number Origin pivot Y (default is 0.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function Sprite_Handle:draw_clip_rect(clip_name, destination_x, destination_y, destination_width, destination_height,
                                      time, origin_x, origin_y, rotation, tint)
end

---Draws an animated clip as a 9-slice panel into a destination rectangle.
---@param clip_name string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param time? number Playback timer in seconds (default is -1.0 for engine clock).
---@param origin_x? number Origin pivot X.
---@param origin_y? number Origin pivot Y.
---@param rotation? number Rotation in degrees.
---@param tint? slate.Colour Default is white.
function Sprite_Handle:draw_clip_nslice(clip_name, destination_x, destination_y, destination_width, destination_height,
                                        time, origin_x, origin_y, rotation, tint)
end

---Retrieves the duration of an animation clip in seconds.
---@param clip_name string
---@return number duration
function Sprite_Handle:get_clip_duration(clip_name) end

---Retrieves the native dimensions of a frame in this sprite.
---@param frame? integer Default is 0.
---@return number width, number height
function Sprite_Handle:get_size(frame) end

---Retrieves the pivot origin offset of a frame in this sprite.
---@param frame? integer Default is 0.
---@return number origin_x, number origin_y
function Sprite_Handle:get_origin(frame) end

---Retrieves the total number of animation frames.
---@return integer frame_count
function Sprite_Handle:get_frame_count() end

---Retrieves the default playback speed for this sprite.
---@return number speed
function Sprite_Handle:get_speed() end

---Checks if a named animation clip exists on this sprite.
---@param clip_name string
---@return boolean has_clip
function Sprite_Handle:has_clip(clip_name) end

---Retrieves animation clip metadata by name.
---@param clip_name string
---@return slate.Clip? clip
function Sprite_Handle:get_clip(clip_name) end

---Evaluates which frame index corresponds to an elapsed playback time.
---@param clip_name string
---@param time? number Elapsed playback time in seconds (default is -1.0 for engine clock).
---@return integer frame_index, boolean finished
function Sprite_Handle:evaluate_clip(clip_name, time) end

---Returns whether this sprite has 9-slice / 3-slice metadata configured.
---@return boolean has_nslice
function Sprite_Handle:has_nslice() end

---Retrieves 9-slice / 3-slice margin metadata for this sprite if configured.
---@return slate.NSlice_Info? nslice
function Sprite_Handle:get_nslice() end

---Returns whether a non-looping animation clip has finished at the given elapsed time.
---@param clip_name string
---@param time? number Elapsed playback time in seconds (default is 0.0).
---@return boolean is_finished
function Sprite_Handle:clip_is_finished(clip_name, time) end

---Unregisters this sprite from the sprite registry.
---@return boolean removed
function Sprite_Handle:unregister() end

-- =============================================================================
-- Slate Sprite Subsystem
-- =============================================================================

---Two-dimensional sprite loading and animation module.
---@class slate.sprite
slate.sprite = {}

---Retrieves a sprite handle by resource identifier (falls back to default sprite if missing).
---@param resource_identifier string
---@return slate.Sprite_Handle sprite_handle
function slate.sprite.get(resource_identifier) end

---Retrieves the default fallback sprite handle.
---@return slate.Sprite_Handle sprite_handle
function slate.sprite.get_default() end

---Checks if a sprite handle or resource is valid.
---@param sprite slate.Sprite_Handle | string
---@return boolean is_valid
function slate.sprite.is_valid(sprite) end

---Unregisters a sprite from the sprite registry.
---@param sprite slate.Sprite_Handle | string
---@return boolean removed
function slate.sprite.unregister(sprite) end

---Draws a sprite frame at a two-dimensional position.
---@param sprite slate.Sprite_Handle | string
---@param position_x number
---@param position_y number
---@param frame? integer Frame index (default is 0).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.sprite.draw(sprite, position_x, position_y, frame, scale_x, scale_y, rotation, tint) end

---Draws a sprite frame scaled into a destination rectangle.
---@param sprite slate.Sprite_Handle | string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param frame? integer Frame index (default is 0).
---@param origin_x? number Origin offset X.
---@param origin_y? number Origin offset Y.
---@param rotation? number Rotation in degrees.
---@param tint? slate.Colour Default is white.
function slate.sprite.draw_rect(sprite, destination_x, destination_y, destination_width, destination_height, frame,
                                origin_x, origin_y, rotation, tint)
end

---Draws a sprite frame as a 9-slice panel into a destination rectangle.
---@param sprite slate.Sprite_Handle | string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param frame? integer Frame index.
---@param origin_x? number Origin offset X.
---@param origin_y? number Origin offset Y.
---@param rotation? number Rotation in degrees.
---@param tint? slate.Colour Default is white.
function slate.sprite.draw_nslice(sprite, destination_x, destination_y, destination_width, destination_height, frame,
                                  origin_x, origin_y, rotation, tint)
end

---Draws an animated sprite clip at a two-dimensional position.
---@param sprite slate.Sprite_Handle | string
---@param clip_name string
---@param position_x number
---@param position_y number
---@param time? number Playback timer in seconds (default is -1.0 for engine clock).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.sprite.draw_clip(sprite, clip_name, position_x, position_y, time, scale_x, scale_y, rotation, tint) end

---Draws an animated sprite clip scaled into a destination rectangle.
---@param sprite slate.Sprite_Handle | string
---@param clip_name string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param time? number Playback timer in seconds (default is -1.0 for engine clock).
---@param origin_x? number Origin pivot X.
---@param origin_y? number Origin pivot Y.
---@param rotation? number Rotation in degrees.
---@param tint? slate.Colour Default is white.
function slate.sprite.draw_clip_rect(sprite, clip_name, destination_x, destination_y, destination_width,
                                     destination_height, time, origin_x, origin_y, rotation, tint)
end

---Draws an animated sprite clip as a 9-slice panel into a destination rectangle.
---@param sprite slate.Sprite_Handle | string
---@param clip_name string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param time? number Playback timer in seconds (default is -1.0 for engine clock).
---@param origin_x? number Origin pivot X.
---@param origin_y? number Origin pivot Y.
---@param rotation? number Rotation in degrees.
---@param tint? slate.Colour Default is white.
function slate.sprite.draw_clip_nslice(sprite, clip_name, destination_x, destination_y, destination_width,
                                       destination_height, time, origin_x, origin_y, rotation, tint)
end

---Retrieves the duration of an animation clip in seconds.
---@param sprite slate.Sprite_Handle | string
---@param clip_name string
---@return number duration
function slate.sprite.get_clip_duration(sprite, clip_name) end

---Retrieves the size of a frame on a sprite.
---@param sprite slate.Sprite_Handle | string
---@param frame? integer Frame index (default is 0).
---@return number width, number height
function slate.sprite.get_size(sprite, frame) end

---Retrieves the pivot origin offset of a frame on a sprite.
---@param sprite slate.Sprite_Handle | string
---@param frame? integer Frame index (default is 0).
---@return number origin_x, number origin_y
function slate.sprite.get_origin(sprite, frame) end

---Retrieves the total number of frames in a sprite.
---@param sprite slate.Sprite_Handle | string
---@return integer frame_count
function slate.sprite.get_frame_count(sprite) end

---Retrieves the default playback speed for a sprite.
---@param sprite slate.Sprite_Handle | string
---@return number speed
function slate.sprite.get_speed(sprite) end

---Checks if a named animation clip exists on a sprite.
---@param sprite slate.Sprite_Handle | string
---@param clip_name string
---@return boolean has_clip
function slate.sprite.has_clip(sprite, clip_name) end

---Retrieves animation clip metadata by name.
---@param sprite slate.Sprite_Handle | string
---@param clip_name string
---@return slate.Clip? clip
function slate.sprite.get_clip(sprite, clip_name) end

---Evaluates which frame index corresponds to an elapsed playback time.
---@param sprite slate.Sprite_Handle | string
---@param clip_name string
---@param time? number Elapsed time in seconds (default is -1.0 for engine clock).
---@return integer frame_index, boolean finished
function slate.sprite.evaluate_clip(sprite, clip_name, time) end

---Returns whether a sprite has 9-slice / 3-slice metadata configured.
---@param sprite slate.Sprite_Handle | string
---@return boolean has_nslice
function slate.sprite.has_nslice(sprite) end

---Retrieves 9-slice / 3-slice margin metadata for a sprite if configured.
---@param sprite slate.Sprite_Handle | string
---@return slate.NSlice_Info? nslice
function slate.sprite.get_nslice(sprite) end

---Returns whether a non-looping animation clip has finished at the given elapsed time.
---@param sprite slate.Sprite_Handle | string
---@param clip_name string
---@param time? number Elapsed playback time in seconds (default is 0.0).
---@return boolean is_finished
function slate.sprite.clip_is_finished(sprite, clip_name, time) end

return slate.sprite
