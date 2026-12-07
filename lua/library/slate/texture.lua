---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Texture Handle Metatable
-- =============================================================================

---Handle to a standalone or atlas-packed texture asset.
---@class slate.Texture_Handle : userdata
local Texture_Handle = {}

---Returns whether the underlying texture asset is loaded and valid.
---@return boolean is_valid
function Texture_Handle:is_valid() end

---Returns whether this texture was packed into the engine sprite atlas.
---@return boolean is_packed
function Texture_Handle:is_packed() end

---Retrieves the native pixel dimensions of this texture.
---@return number width, number height
function Texture_Handle:get_size() end

---Sets the sampling filter mode for a standalone texture (no-op for atlas-packed textures).
---@param filter? slate.Texture_Filter | slate.Texture_Filter_Name | integer Default is Point.
function Texture_Handle:set_filter(filter) end

---Sets the UV wrapping mode for a standalone texture (no-op for atlas-packed textures).
---@param wrap? slate.Texture_Wrap | slate.Texture_Wrap_Name | integer Default is Clamp.
function Texture_Handle:set_wrap(wrap) end

---Generates mipmaps for a standalone texture (no-op for atlas-packed textures).
function Texture_Handle:generate_mipmaps() end

---Draws this texture at a two-dimensional position.
---@param position_x number
---@param position_y number
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param origin_x? number Origin pivot X in pixels (default is 0.0).
---@param origin_y? number Origin pivot Y in pixels (default is 0.0).
---@param tint? slate.Colour Default is white.
function Texture_Handle:draw(position_x, position_y, scale_x, scale_y, rotation, origin_x, origin_y, tint) end

---Draws this texture stretched into a destination rectangle, with an optional source sub-rectangle.
---@overload fun(self: slate.Texture_Handle, destination_x: number, destination_y: number, destination_width: number, destination_height: number, source_nil?: nil, origin_x?: number, origin_y?: number, rotation?: number, tint?: slate.Colour)
---@overload fun(self: slate.Texture_Handle, destination_x: number, destination_y: number, destination_width: number, destination_height: number, origin_x?: number, origin_y?: number, rotation?: number, tint?: slate.Colour)
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param source_x? number Source rectangle X in texture pixels.
---@param source_y? number Source rectangle Y in texture pixels.
---@param source_width? number Source rectangle width in texture pixels.
---@param source_height? number Source rectangle height in texture pixels.
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function Texture_Handle:draw_rect(destination_x, destination_y, destination_width, destination_height, source_x, source_y,
                                  source_width, source_height, origin_x, origin_y, rotation, tint)
end

---Draws this texture tiled across a destination rectangle.
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param offset_x? number Tile scroll offset X in pixels (default is 0.0).
---@param offset_y? number Tile scroll offset Y in pixels (default is 0.0).
---@param scale_x? number Tile scale X (default is 1.0).
---@param scale_y? number Tile scale Y (default is 1.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param origin_x? number Origin pivot X (default is 0.0).
---@param origin_y? number Origin pivot Y (default is 0.0).
---@param tint? slate.Colour Default is white.
function Texture_Handle:draw_tiled(destination_x, destination_y, destination_width, destination_height, offset_x,
                                   offset_y,
                                   scale_x, scale_y, rotation, origin_x, origin_y, tint)
end

---Draws this texture as a nine-slice or three-slice scalable panel.
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param left integer Left border margin in pixels.
---@param top integer Top border margin in pixels.
---@param right integer Right border margin in pixels.
---@param bottom integer Bottom border margin in pixels.
---@param layout? slate.NSlice_Layout | integer Default is Nine_Slice (0).
---@param origin_x? number Origin pivot X (default is 0.0).
---@param origin_y? number Origin pivot Y (default is 0.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function Texture_Handle:draw_nslice(destination_x, destination_y, destination_width, destination_height, left, top, right,
                                    bottom, layout, origin_x, origin_y, rotation, tint)
end

-- =============================================================================
-- Slate Texture Subsystem
-- =============================================================================

---Standalone and optionally atlas-packed texture loading and rendering module.
---@class slate.texture
slate.texture = {}

---Retrieves a texture handle by resource identifier.
---@param resource_identifier string
---@return slate.Texture_Handle? texture_handle
function slate.texture.get(resource_identifier) end

---Creates and registers a solid-colour blank standalone texture.
---@param resource_identifier string
---@param width integer
---@param height integer
---@param colour? slate.Colour Default is white.
---@param filter? slate.Texture_Filter | slate.Texture_Filter_Name | integer Default is Point.
---@param wrap? slate.Texture_Wrap | slate.Texture_Wrap_Name | integer Default is Clamp.
---@return slate.Texture_Handle? texture_handle
function slate.texture.create_blank(resource_identifier, width, height, colour, filter, wrap) end

---Checks whether a texture handle or resource identifier is valid.
---@param texture slate.Texture_Handle | string
---@return boolean is_valid
function slate.texture.is_valid(texture) end

---Checks whether a texture handle or resource identifier is packed into the engine atlas.
---@param texture slate.Texture_Handle | string
---@return boolean is_packed
function slate.texture.is_packed(texture) end

---Retrieves the native pixel dimensions of a texture.
---@param texture slate.Texture_Handle | string
---@return number width, number height
function slate.texture.get_size(texture) end

---Sets the sampling filter mode for a standalone texture.
---@param texture slate.Texture_Handle | string
---@param filter? slate.Texture_Filter | slate.Texture_Filter_Name | integer Default is Point.
function slate.texture.set_filter(texture, filter) end

---Sets the UV wrapping mode for a standalone texture.
---@param texture slate.Texture_Handle | string
---@param wrap? slate.Texture_Wrap | slate.Texture_Wrap_Name | integer Default is Clamp.
function slate.texture.set_wrap(texture, wrap) end

---Generates mipmaps for a standalone texture.
---@param texture slate.Texture_Handle | string
function slate.texture.generate_mipmaps(texture) end

---Draws a texture at a two-dimensional position.
---@param texture slate.Texture_Handle | string
---@param position_x number
---@param position_y number
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param origin_x? number Origin pivot X in pixels (default is 0.0).
---@param origin_y? number Origin pivot Y in pixels (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.texture.draw(texture, position_x, position_y, scale_x, scale_y, rotation, origin_x, origin_y, tint) end

---Draws a texture stretched into a destination rectangle, with an optional source sub-rectangle.
---@overload fun(texture: slate.Texture_Handle | string, destination_x: number, destination_y: number, destination_width: number, destination_height: number, source_nil?: nil, origin_x?: number, origin_y?: number, rotation?: number, tint?: slate.Colour)
---@overload fun(texture: slate.Texture_Handle | string, destination_x: number, destination_y: number, destination_width: number, destination_height: number, origin_x?: number, origin_y?: number, rotation?: number, tint?: slate.Colour)
---@param texture slate.Texture_Handle | string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param source_x? number Source rectangle X in texture pixels.
---@param source_y? number Source rectangle Y in texture pixels.
---@param source_width? number Source rectangle width in texture pixels.
---@param source_height? number Source rectangle height in texture pixels.
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.texture.draw_rect(texture, destination_x, destination_y, destination_width, destination_height, source_x,
                                 source_y, source_width, source_height, origin_x, origin_y, rotation, tint)
end

---Draws a texture tiled across a destination rectangle.
---@param texture slate.Texture_Handle | string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param offset_x? number Tile scroll offset X in pixels (default is 0.0).
---@param offset_y? number Tile scroll offset Y in pixels (default is 0.0).
---@param scale_x? number Tile scale X (default is 1.0).
---@param scale_y? number Tile scale Y (default is 1.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param origin_x? number Origin pivot X (default is 0.0).
---@param origin_y? number Origin pivot Y (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.texture.draw_tiled(texture, destination_x, destination_y, destination_width, destination_height, offset_x,
                                  offset_y, scale_x, scale_y, rotation, origin_x, origin_y, tint)
end

---Draws a texture as a nine-slice or three-slice scalable panel.
---@param texture slate.Texture_Handle | string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param left integer Left border margin in pixels.
---@param top integer Top border margin in pixels.
---@param right integer Right border margin in pixels.
---@param bottom integer Bottom border margin in pixels.
---@param layout? slate.NSlice_Layout | integer Default is Nine_Slice (0).
---@param origin_x? number Origin pivot X (default is 0.0).
---@param origin_y? number Origin pivot Y (default is 0.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.texture.draw_nslice(texture, destination_x, destination_y, destination_width, destination_height, left,
                                   top,
                                   right, bottom, layout, origin_x, origin_y, rotation, tint)
end

return slate.texture
