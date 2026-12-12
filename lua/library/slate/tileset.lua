---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Tileset Handle Metatable
-- =============================================================================

---Handle to a loaded tileset texture grid.
---@class slate.Tileset_Handle : userdata
local Tileset_Handle = {}

---Returns whether this tileset handle is loaded and valid.
---@return boolean is_valid
function Tileset_Handle:is_valid() end

---Draws a single tile by index.
---@param tile_index integer Linear tile index.
---@param position_x number
---@param position_y number
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function Tileset_Handle:draw_tile(tile_index, position_x, position_y, scale_x, scale_y, rotation, tint) end

---Draws a single tile by column and row coordinates.
---@param column integer Zero-based column index.
---@param row integer Zero-based row index.
---@param position_x number
---@param position_y number
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees.
---@param tint? slate.Colour Default is white.
function Tileset_Handle:draw_tile_coordinate(column, row, position_x, position_y, scale_x, scale_y, rotation, tint) end

---Retrieves dimensions of an individual tile in pixels.
---@return number width, number height
function Tileset_Handle:get_tile_size() end

---Retrieves grid column and row dimensions.
---@return integer columns, integer rows
function Tileset_Handle:get_dimensions() end

---Retrieves the total number of tiles in this tileset.
---@return integer tile_count
function Tileset_Handle:get_tile_count() end

---Checks whether a tile at the specified linear index is empty.
---@param tile_index integer
---@return boolean is_empty
function Tileset_Handle:is_tile_empty(tile_index) end

---Converts column and row coordinates into a linear tile index (-1 if out of bounds).
---@param column integer
---@param row integer
---@return integer tile_index
function Tileset_Handle:coordinate_to_index(column, row) end

---Converts a linear tile index into column and row coordinates (-1, -1 if out of bounds).
---@param tile_index integer
---@return integer column, integer row
function Tileset_Handle:index_to_coordinate(tile_index) end

---Unregisters this tileset from the tileset registry.
---@return boolean removed
function Tileset_Handle:unregister() end

-- =============================================================================
-- Slate Tileset Subsystem
-- =============================================================================

---Tile grid rendering module.
---@class slate.tileset
slate.tileset = {}

---Retrieves a tileset handle by resource identifier.
---@param resource_identifier string
---@return slate.Tileset_Handle? tileset_handle
function slate.tileset.get(resource_identifier) end

---Checks whether a tileset handle or resource identifier is valid.
---@param tileset slate.Tileset_Handle | string
---@return boolean is_valid
function slate.tileset.is_valid(tileset) end

---Unregisters a tileset from the tileset registry.
---@param tileset slate.Tileset_Handle | string
---@return boolean removed
function slate.tileset.unregister(tileset) end

---Draws a tile from a tileset using its linear index.
---@param tileset slate.Tileset_Handle | string
---@param tile_index integer Linear tile index.
---@param position_x number
---@param position_y number
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.tileset.draw_tile(tileset, tile_index, position_x, position_y, scale_x, scale_y, rotation, tint) end

---Draws a tile from a tileset using column and row grid coordinates.
---@param tileset slate.Tileset_Handle | string
---@param column integer Zero-based column coordinate.
---@param row integer Zero-based row coordinate.
---@param position_x number
---@param position_y number
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param rotation? number Rotation in degrees (default is 0.0).
---@param tint? slate.Colour Default is white.
function slate.tileset.draw_tile_coordinate(tileset, column, row, position_x, position_y, scale_x, scale_y, rotation,
                                            tint)
end

---Retrieves dimensions of an individual tile in pixels.
---@param tileset slate.Tileset_Handle | string
---@return number width, number height
function slate.tileset.get_tile_size(tileset) end

---Retrieves the grid column and row dimensions of a tileset.
---@param tileset slate.Tileset_Handle | string
---@return integer columns, integer rows
function slate.tileset.get_dimensions(tileset) end

---Retrieves the total number of tiles in a tileset.
---@param tileset slate.Tileset_Handle | string
---@return integer tile_count
function slate.tileset.get_tile_count(tileset) end

---Checks whether a tile at the specified linear index is empty.
---@param tileset slate.Tileset_Handle | string
---@param tile_index integer
---@return boolean is_empty
function slate.tileset.is_tile_empty(tileset, tile_index) end

---Converts column and row coordinates into a linear tile index (-1 if out of bounds).
---@param tileset slate.Tileset_Handle | string
---@param column integer
---@param row integer
---@return integer tile_index
function slate.tileset.coordinate_to_index(tileset, column, row) end

---Converts a linear tile index into column and row coordinates (-1, -1 if out of bounds).
---@param tileset slate.Tileset_Handle | string
---@param tile_index integer
---@return integer column, integer row
function slate.tileset.index_to_coordinate(tileset, tile_index) end

return slate.tileset
