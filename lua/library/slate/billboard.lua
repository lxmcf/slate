---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Slate Billboard Subsystem
-- =============================================================================

---Three-dimensional camera-facing sprite and texture billboard rendering module.
---@class slate.billboard
slate.billboard = {}

---Draws a sprite frame or standalone texture as a three-dimensional camera-facing billboard.
---@param target slate.Sprite_Handle | slate.Texture_Handle | string
---@param position_x number
---@param position_y number
---@param position_z number
---@param size_x? number Default is 0.0 (auto-scaled from image dimensions).
---@param size_y? number Default is 0.0 (auto-scaled from image dimensions).
---@param frame? integer Sprite frame index (default is 0; ignored for texture handles).
---@param origin_x? number Origin pivot X (default is 0.5 centre).
---@param origin_y? number Origin pivot Y (default is 0.5 centre).
---@param rotation? number Rotation angle in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
---@param mode? slate.Billboard_Mode | integer Default is Spherical (0).
function slate.billboard.draw(target, position_x, position_y, position_z, size_x, size_y, frame, origin_x, origin_y,
                              rotation, tint, mode)
end

---Draws an animated sprite clip as a three-dimensional camera-facing billboard.
---@param sprite slate.Sprite_Handle | string
---@param clip_name string
---@param position_x number
---@param position_y number
---@param position_z number
---@param time? number Playback timer in seconds (default is -1.0 for engine clock).
---@param size_x? number Default is 0.0 (auto-scaled from sprite dimensions).
---@param size_y? number Default is 0.0 (auto-scaled from sprite dimensions).
---@param origin_x? number Origin pivot X (default is 0.5 centre).
---@param origin_y? number Origin pivot Y (default is 0.5 centre).
---@param rotation? number Rotation angle in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
---@param mode? slate.Billboard_Mode | integer Default is Spherical (0).
function slate.billboard.draw_clip(sprite, clip_name, position_x, position_y, position_z, time, size_x, size_y, origin_x,
                                   origin_y, rotation, tint, mode)
end

return slate.billboard
