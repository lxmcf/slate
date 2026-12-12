---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Texture Handle Metatable
-- =============================================================================

---Handle to a standalone GPU texture asset.
---@class slate.Texture_Handle : userdata
local Texture_Handle = {}

---Returns whether this texture handle is loaded and valid.
---@return boolean is_valid
function Texture_Handle:is_valid() end

---Retrieves the dimensions of this texture in pixels.
---@return number width, number height
function Texture_Handle:get_size() end

---Retrieves the integer dimensions of this texture in pixels.
---@return integer width, integer height
function Texture_Handle:get_dimensions() end

---Retrieves the active sampling filter mode for this texture.
---@return slate.Texture_Filter | integer filter
function Texture_Handle:get_filter() end

---Retrieves the active UV wrapping mode for this texture.
---@return slate.Texture_Wrap | integer wrap
function Texture_Handle:get_wrap() end

---Returns whether GPU mipmaps have been generated for this texture.
---@return boolean has_mipmaps
function Texture_Handle:has_mipmaps() end

---Uploads new RGBA8 pixel data to this texture or a sub-rectangle of it.
---@overload fun(self: slate.Texture_Handle, pixels: string | integer[])
---@overload fun(self: slate.Texture_Handle, pixels: string | integer[], region: number[])
---@param pixels string | integer[] Raw RGBA8 byte string or array of byte values (0 to 255).
---@param x? number Sub-rectangle X coordinate in pixels.
---@param y? number Sub-rectangle Y coordinate in pixels.
---@param width? number Sub-rectangle width in pixels.
---@param height? number Sub-rectangle height in pixels.
function Texture_Handle:update_pixels(pixels, x, y, width, height) end

---Sets the sampling filter mode for this texture (auto-generates mipmaps for trilinear/anisotropic modes if needed).
---@param filter? slate.Texture_Filter_Value Default is Point.
function Texture_Handle:set_filter(filter) end

---Sets the UV coordinate wrapping mode for this texture.
---@param wrap? slate.Texture_Wrap_Value Default is Clamp.
function Texture_Handle:set_wrap(wrap) end

---Generates GPU mipmaps for this texture.
function Texture_Handle:generate_mipmaps() end

---Unregisters and unloads this texture from the texture registry.
---@return boolean removed
function Texture_Handle:unregister() end

---Draws this texture at a two-dimensional position.
---@param position_x number
---@param position_y number
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param tint? slate.Colour Default is white.
function Texture_Handle:draw(position_x, position_y, scale_x, scale_y, rotation, origin_x, origin_y, tint) end

---Draws this texture (or an optional source rectangle) into a destination rectangle.
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param source? number[] Optional source rectangle `{x, y, width, height}` or `nil` for full texture.
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function Texture_Handle:draw_rect(destination_x, destination_y, destination_width, destination_height, source, origin_x,
                                  origin_y, rotation, tint)
end

---Draws this texture tiled across a destination rectangle with optional scrolling offset and scaling.
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param source? number[] Optional source rectangle `{x, y, width, height}` or `nil` for full texture.
---@param offset_x? number Horizontal tile scroll offset in pixels (default is 0.0).
---@param offset_y? number Vertical tile scroll offset in pixels (default is 0.0).
---@param scale_x? number Horizontal tile scale (default is 1.0).
---@param scale_y? number Vertical tile scale (default is 1.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param tint? slate.Colour Default is white.
function Texture_Handle:draw_tiled(destination_x, destination_y, destination_width, destination_height, source, offset_x,
                                   offset_y, scale_x, scale_y, rotation, origin_x, origin_y, tint)
end

---Draws this texture as a 9-slice or 3-slice scalable panel into a destination rectangle.
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param nslice slate.NSlice_Info
---@param source? number[] Optional source rectangle `{x, y, width, height}` or `nil` for full texture.
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function Texture_Handle:draw_nslice(destination_x, destination_y, destination_width, destination_height, nslice, source,
                                    origin_x, origin_y, rotation, tint)
end

---Draws a two-dimensional textured quad from flat vertex and UV arrays `{x1, y1, x2, y2, x3, y3, x4, y4}`.
---@param vertices number[] Flat array of 8 numbers (4 two-dimensional vertices).
---@param uvs? number[] Flat array of 8 numbers (4 UV coordinates, defaults to unit quad).
---@param tint? slate.Colour Default is white.
function Texture_Handle:draw_quad(vertices, uvs, tint) end

---Draws a three-dimensional textured quad from flat vertex `{x1, y1, z1, ...}` and UV `{u1, v1, ...}` arrays.
---@param vertices number[] Flat array of 12 numbers (4 three-dimensional vertices).
---@param uvs? number[] Flat array of 8 numbers (4 UV coordinates, defaults to unit quad).
---@param tint? slate.Colour Default is white.
---@param normal_x? number Default is 0.0.
---@param normal_y? number Default is 1.0.
---@param normal_z? number Default is 0.0.
function Texture_Handle:draw_quad_3d(vertices, uvs, tint, normal_x, normal_y, normal_z) end

---Draws a three-dimensional textured triangle from flat vertex `{x1, y1, z1, ...}` and UV `{u1, v1, ...}` arrays.
---@param vertices number[] Flat array of 9 numbers (3 three-dimensional vertices).
---@param uvs? number[] Flat array of 6 numbers (3 UV coordinates, defaults to unit triangle).
---@param tint? slate.Colour Default is white.
---@param normal_x? number Default is 0.0.
---@param normal_y? number Default is 1.0.
---@param normal_z? number Default is 0.0.
function Texture_Handle:draw_triangle_3d(vertices, uvs, tint, normal_x, normal_y, normal_z) end

---Draws a convex three-dimensional textured polygon from flat vertex `{x1, y1, z1, ...}` and UV `{u1, v1, ...}` arrays.
---@param vertices number[] Flat array of 3 * N numbers (at least 3 three-dimensional vertices).
---@param uvs number[] Flat array of 2 * N numbers (matching UV coordinates per vertex).
---@param tint? slate.Colour Default is white.
---@param normal_x? number Default is 0.0.
---@param normal_y? number Default is 1.0.
---@param normal_z? number Default is 0.0.
function Texture_Handle:draw_polygon_3d(vertices, uvs, tint, normal_x, normal_y, normal_z) end

---Draws a textured three-dimensional cube centred at a position.
---@param position_x number
---@param position_y number
---@param position_z number
---@param width? number Default is 1.0.
---@param height? number Default is 1.0.
---@param length? number Default is 1.0.
---@param tint? slate.Colour Default is white.
---@param uv_scale_x? number Default is 1.0.
---@param uv_scale_y? number Default is 1.0.
function Texture_Handle:draw_cube(position_x, position_y, position_z, width, height, length, tint, uv_scale_x,
                                  uv_scale_y)
end

---Draws a horizontal textured three-dimensional plane centred at a position.
---@param centre_x number
---@param centre_y number
---@param centre_z number
---@param size_x? number Default is 10.0.
---@param size_y? number Default is 10.0.
---@param tint? slate.Colour Default is white.
---@param uv_scale_x? number Default is 1.0.
---@param uv_scale_y? number Default is 1.0.
function Texture_Handle:draw_plane(centre_x, centre_y, centre_z, size_x, size_y, tint, uv_scale_x, uv_scale_y) end

---Begins a batched textured draw sequence bound to this texture.
function Texture_Handle:batch_begin() end

-- =============================================================================
-- Slate Texture Subsystem
-- =============================================================================

---Standalone GPU texture loading, runtime creation, and 2D/3D rendering module.
---@class slate.texture
slate.texture = {}

---Retrieves a texture handle by resource identifier.
---@param resource_identifier string
---@return slate.Texture_Handle? texture_handle
function slate.texture.get(resource_identifier) end

---Retrieves the default fallback texture handle.
---@return slate.Texture_Handle texture_handle
function slate.texture.get_default() end

---Checks whether a texture handle or resource identifier is loaded and valid.
---@param texture slate.Texture_Handle | string
---@return boolean is_valid
function slate.texture.is_valid(texture) end

---Retrieves the dimensions of a texture in pixels.
---@param texture slate.Texture_Handle | string
---@return number width, number height
function slate.texture.get_size(texture) end

---Retrieves the integer dimensions of a texture in pixels.
---@param texture slate.Texture_Handle | string
---@return integer width, integer height
function slate.texture.get_dimensions(texture) end

---Retrieves the active sampling filter mode for a texture.
---@param texture slate.Texture_Handle | string
---@return slate.Texture_Filter | integer filter
function slate.texture.get_filter(texture) end

---Retrieves the active UV wrapping mode for a texture.
---@param texture slate.Texture_Handle | string
---@return slate.Texture_Wrap | integer wrap
function slate.texture.get_wrap(texture) end

---Returns whether GPU mipmaps have been generated for a texture.
---@param texture slate.Texture_Handle | string
---@return boolean has_mipmaps
function slate.texture.has_mipmaps(texture) end

---Creates and registers a solid-colour blank texture at runtime.
---@param resource_identifier string
---@param width integer
---@param height integer
---@param colour? slate.Colour Default is white.
---@param filter? slate.Texture_Filter_Value Default is Point.
---@param wrap? slate.Texture_Wrap_Value Default is Clamp.
---@return slate.Texture_Handle? texture_handle
function slate.texture.create_blank(resource_identifier, width, height, colour, filter, wrap) end

---Creates and registers a texture from raw RGBA8 pixel bytes.
---@param resource_identifier string
---@param width integer
---@param height integer
---@param pixels string | integer[] Raw RGBA8 byte string or array of byte values (0 to 255).
---@param filter? slate.Texture_Filter_Value Default is Point.
---@param wrap? slate.Texture_Wrap_Value Default is Clamp.
---@param mipmaps? boolean Default is false.
---@return slate.Texture_Handle? texture_handle
function slate.texture.create_from_pixels(resource_identifier, width, height, pixels, filter, wrap, mipmaps) end

---Creates and registers a texture by decoding encoded image bytes (PNG, QOI, etc.).
---@param resource_identifier string
---@param raw_bytes string | integer[] Encoded image byte string or byte array.
---@param file_extension? string Optional extension hint (e.g. `".png"`, `".tga"`).
---@param filter? slate.Texture_Filter_Value Default is Point.
---@param wrap? slate.Texture_Wrap_Value Default is Clamp.
---@param mipmaps? boolean Default is false.
---@return slate.Texture_Handle? texture_handle
function slate.texture.create_from_bytes(resource_identifier, raw_bytes, file_extension, filter, wrap, mipmaps) end

---Uploads new RGBA8 pixel data to a texture or a sub-rectangle of it.
---@overload fun(texture: slate.Texture_Handle | string, pixels: string | integer[])
---@overload fun(texture: slate.Texture_Handle | string, pixels: string | integer[], region: number[])
---@param texture slate.Texture_Handle | string
---@param pixels string | integer[] Raw RGBA8 byte string or array of byte values (0 to 255).
---@param x? number Sub-rectangle X coordinate in pixels.
---@param y? number Sub-rectangle Y coordinate in pixels.
---@param width? number Sub-rectangle width in pixels.
---@param height? number Sub-rectangle height in pixels.
function slate.texture.update_pixels(texture, pixels, x, y, width, height) end

---Sets the sampling filter mode for a texture.
---@param texture slate.Texture_Handle | string
---@param filter? slate.Texture_Filter_Value Default is Point.
function slate.texture.set_filter(texture, filter) end

---Sets the UV coordinate wrapping mode for a texture.
---@param texture slate.Texture_Handle | string
---@param wrap? slate.Texture_Wrap_Value Default is Clamp.
function slate.texture.set_wrap(texture, wrap) end

---Generates GPU mipmaps for a texture.
---@param texture slate.Texture_Handle | string
function slate.texture.generate_mipmaps(texture) end

---Unregisters and unloads a texture from the texture registry.
---@param texture slate.Texture_Handle | string
---@return boolean removed
function slate.texture.unregister(texture) end

---Draws a texture at a two-dimensional position.
---@param texture slate.Texture_Handle | string
---@param position_x number
---@param position_y number
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.texture.draw(texture, position_x, position_y, scale_x, scale_y, rotation, origin_x, origin_y, tint) end

---Draws a texture (or an optional source rectangle) into a destination rectangle.
---@param texture slate.Texture_Handle | string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param source? number[] Optional source rectangle `{x, y, width, height}` or `nil` for full texture.
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.texture.draw_rect(texture, destination_x, destination_y, destination_width, destination_height, source,
                                 origin_x, origin_y, rotation, tint)
end

---Draws a texture tiled across a destination rectangle with optional scrolling offset and scaling.
---@param texture slate.Texture_Handle | string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param source? number[] Optional source rectangle `{x, y, width, height}` or `nil` for full texture.
---@param offset_x? number Horizontal tile scroll offset in pixels (default is 0.0).
---@param offset_y? number Vertical tile scroll offset in pixels (default is 0.0).
---@param scale_x? number Horizontal tile scale (default is 1.0).
---@param scale_y? number Vertical tile scale (default is 1.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.texture.draw_tiled(texture, destination_x, destination_y, destination_width, destination_height, source,
                                  offset_x, offset_y, scale_x, scale_y, rotation, origin_x, origin_y, tint)
end

---Draws a texture as a 9-slice or 3-slice scalable panel into a destination rectangle.
---@param texture slate.Texture_Handle | string
---@param destination_x number
---@param destination_y number
---@param destination_width number
---@param destination_height number
---@param nslice slate.NSlice_Info
---@param source? number[] Optional source rectangle `{x, y, width, height}` or `nil` for full texture.
---@param origin_x? number Origin offset X (default is 0.0).
---@param origin_y? number Origin offset Y (default is 0.0).
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.texture.draw_nslice(texture, destination_x, destination_y, destination_width, destination_height, nslice,
                                   source, origin_x, origin_y, rotation, tint)
end

---Draws a two-dimensional textured quad from flat vertex and UV arrays `{x1, y1, x2, y2, x3, y3, x4, y4}`.
---@param texture slate.Texture_Handle | string
---@param vertices number[] Flat array of 8 numbers (4 two-dimensional vertices).
---@param uvs? number[] Flat array of 8 numbers (4 UV coordinates, defaults to unit quad).
---@param tint? slate.Colour Default is white.
function slate.texture.draw_quad(texture, vertices, uvs, tint) end

---Draws a three-dimensional textured quad from flat vertex `{x1, y1, z1, ...}` and UV `{u1, v1, ...}` arrays.
---@param texture slate.Texture_Handle | string
---@param vertices number[] Flat array of 12 numbers (4 three-dimensional vertices).
---@param uvs? number[] Flat array of 8 numbers (4 UV coordinates, defaults to unit quad).
---@param tint? slate.Colour Default is white.
---@param normal_x? number Default is 0.0.
---@param normal_y? number Default is 1.0.
---@param normal_z? number Default is 0.0.
function slate.texture.draw_quad_3d(texture, vertices, uvs, tint, normal_x, normal_y, normal_z) end

---Draws a three-dimensional textured triangle from flat vertex `{x1, y1, z1, ...}` and UV `{u1, v1, ...}` arrays.
---@param texture slate.Texture_Handle | string
---@param vertices number[] Flat array of 9 numbers (3 three-dimensional vertices).
---@param uvs? number[] Flat array of 6 numbers (3 UV coordinates, defaults to unit triangle).
---@param tint? slate.Colour Default is white.
---@param normal_x? number Default is 0.0.
---@param normal_y? number Default is 1.0.
---@param normal_z? number Default is 0.0.
function slate.texture.draw_triangle_3d(texture, vertices, uvs, tint, normal_x, normal_y, normal_z) end

---Draws a convex three-dimensional textured polygon from flat vertex `{x1, y1, z1, ...}` and UV `{u1, v1, ...}` arrays.
---@param texture slate.Texture_Handle | string
---@param vertices number[] Flat array of 3 * N numbers (at least 3 three-dimensional vertices).
---@param uvs number[] Flat array of 2 * N numbers (matching UV coordinates per vertex).
---@param tint? slate.Colour Default is white.
---@param normal_x? number Default is 0.0.
---@param normal_y? number Default is 1.0.
---@param normal_z? number Default is 0.0.
function slate.texture.draw_polygon_3d(texture, vertices, uvs, tint, normal_x, normal_y, normal_z) end

---Draws a textured three-dimensional cube centred at a position.
---@param texture slate.Texture_Handle | string
---@param position_x number
---@param position_y number
---@param position_z number
---@param width? number Default is 1.0.
---@param height? number Default is 1.0.
---@param length? number Default is 1.0.
---@param tint? slate.Colour Default is white.
---@param uv_scale_x? number Default is 1.0.
---@param uv_scale_y? number Default is 1.0.
function slate.texture.draw_cube(texture, position_x, position_y, position_z, width, height, length, tint, uv_scale_x,
                                 uv_scale_y)
end

---Draws a horizontal textured three-dimensional plane centred at a position.
---@param texture slate.Texture_Handle | string
---@param centre_x number
---@param centre_y number
---@param centre_z number
---@param size_x? number Default is 10.0.
---@param size_y? number Default is 10.0.
---@param tint? slate.Colour Default is white.
---@param uv_scale_x? number Default is 1.0.
---@param uv_scale_y? number Default is 1.0.
function slate.texture.draw_plane(texture, centre_x, centre_y, centre_z, size_x, size_y, tint, uv_scale_x, uv_scale_y) end

---Begins a batched textured draw sequence bound to a texture.
---@param texture slate.Texture_Handle | string
function slate.texture.batch_begin(texture) end

---Emits a two-dimensional quad inside an active texture batch.
---@param vertices number[] Flat array of 8 numbers (4 two-dimensional vertices).
---@param uvs? number[] Flat array of 8 numbers (4 UV coordinates, defaults to unit quad).
---@param tint? slate.Colour Default is white.
function slate.texture.batch_quad(vertices, uvs, tint) end

---Emits a three-dimensional quad inside an active texture batch.
---@param vertices number[] Flat array of 12 numbers (4 three-dimensional vertices).
---@param uvs? number[] Flat array of 8 numbers (4 UV coordinates, defaults to unit quad).
---@param tint? slate.Colour Default is white.
---@param normal_x? number Default is 0.0.
---@param normal_y? number Default is 1.0.
---@param normal_z? number Default is 0.0.
function slate.texture.batch_quad_3d(vertices, uvs, tint, normal_x, normal_y, normal_z) end

---Emits a three-dimensional triangle inside an active texture batch.
---@param vertices number[] Flat array of 9 numbers (3 three-dimensional vertices).
---@param uvs? number[] Flat array of 6 numbers (3 UV coordinates, defaults to unit triangle).
---@param tint? slate.Colour Default is white.
---@param normal_x? number Default is 0.0.
---@param normal_y? number Default is 1.0.
---@param normal_z? number Default is 0.0.
function slate.texture.batch_triangle_3d(vertices, uvs, tint, normal_x, normal_y, normal_z) end

---Emits a convex three-dimensional polygon inside an active texture batch.
---@param vertices number[] Flat array of 3 * N numbers (at least 3 three-dimensional vertices).
---@param uvs number[] Flat array of 2 * N numbers (matching UV coordinates per vertex).
---@param tint? slate.Colour Default is white.
---@param normal_x? number Default is 0.0.
---@param normal_y? number Default is 1.0.
---@param normal_z? number Default is 0.0.
function slate.texture.batch_polygon_3d(vertices, uvs, tint, normal_x, normal_y, normal_z) end

---Ends the current texture batch and resets the bound texture state.
function slate.texture.batch_end() end

return slate.texture
