---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Canvas Handle Metatable
-- =============================================================================

---Handle to an off-screen render texture canvas.
---@class slate.Canvas_Handle : userdata
local Canvas_Handle = {}

---Returns whether this canvas handle is valid.
---@return boolean is_valid
function Canvas_Handle:is_valid() end

---Begins drawing operations onto this canvas.
function Canvas_Handle:begin_canvas() end

---Draws this canvas to the screen.
---@param tint? slate.Colour Default is white.
function Canvas_Handle:draw(tint) end

---Transforms a screen coordinate to canvas virtual space.
---@param screen_position_x number
---@param screen_position_y number
---@return number virtual_position_x, number virtual_position_y, boolean in_bounds
function Canvas_Handle:screen_to_virtual(screen_position_x, screen_position_y) end

---Transforms a virtual coordinate on this canvas to screen space.
---@param virtual_position_x number
---@param virtual_position_y number
---@return number screen_position_x, number screen_position_y
function Canvas_Handle:virtual_to_screen(virtual_position_x, virtual_position_y) end

---Retrieves the mouse position transformed into this canvas's virtual coordinates.
---@return number virtual_position_x, number virtual_position_y, boolean in_bounds
function Canvas_Handle:get_mouse_virtual() end

---Retrieves the native virtual dimensions of this canvas in pixels.
---@return integer virtual_width, integer virtual_height
function Canvas_Handle:get_dimensions() end

---Unregisters and unloads this canvas from the canvas registry.
---@return boolean removed
function Canvas_Handle:unregister() end

-- =============================================================================
-- Slate Canvas Subsystem
-- =============================================================================

---Render target canvas module.
---@class slate.canvas
slate.canvas = {}

---Creates a new off-screen canvas.
---@param identifier string
---@param virtual_width integer
---@param virtual_height integer
---@param scale_mode? slate.Canvas_Scale_Mode | integer Default is Letterbox.
---@param filter? slate.Canvas_Filter | integer Default is Point.
---@return slate.Canvas_Handle? canvas_handle
function slate.canvas.create(identifier, virtual_width, virtual_height, scale_mode, filter) end

---Retrieves an existing canvas handle by identifier.
---@param identifier string
---@return slate.Canvas_Handle? canvas_handle
function slate.canvas.get(identifier) end

---Returns whether a canvas handle or identifier is valid.
---@param canvas? slate.Canvas_Handle | string
---@return boolean is_valid
function slate.canvas.is_valid(canvas) end

---Unregisters and unloads a canvas from the canvas registry.
---@param canvas slate.Canvas_Handle | string
---@return boolean removed
function slate.canvas.unregister(canvas) end

---Begins drawing operations onto the canvas.
---@param canvas slate.Canvas_Handle | string
function slate.canvas.begin_canvas(canvas) end

---Ends drawing operations onto the current canvas.
function slate.canvas.end_canvas() end

---Clears the canvas buffer with a specified colour.
---@param colour? slate.Colour Default is blank.
function slate.canvas.clear(colour) end

---Draws a canvas (or the active canvas if omitted) to the screen with a colour tint.
---@overload fun(tint?: slate.Colour)
---@param canvas slate.Canvas_Handle | string | nil
---@param tint? slate.Colour Default is white.
function slate.canvas.draw(canvas, tint) end

---Transforms a screen space position into virtual canvas coordinates.
---@overload fun(screen_position_x: number, screen_position_y: number): number, number, boolean
---@param canvas slate.Canvas_Handle | string | nil
---@param screen_position_x number
---@param screen_position_y number
---@return number virtual_position_x, number virtual_position_y, boolean in_bounds
function slate.canvas.screen_to_virtual(canvas, screen_position_x, screen_position_y) end

---Transforms a virtual canvas coordinate into screen space.
---@overload fun(virtual_position_x: number, virtual_position_y: number): number, number
---@param canvas slate.Canvas_Handle | string | nil
---@param virtual_position_x number
---@param virtual_position_y number
---@return number screen_position_x, number screen_position_y
function slate.canvas.virtual_to_screen(canvas, virtual_position_x, virtual_position_y) end

---Retrieves the current mouse position in virtual canvas coordinates.
---@param canvas? slate.Canvas_Handle | string
---@return number virtual_position_x, number virtual_position_y, boolean in_bounds
function slate.canvas.get_mouse_virtual(canvas) end

---Retrieves the native virtual dimensions of a canvas in pixels.
---@param canvas? slate.Canvas_Handle | string
---@return integer virtual_width, integer virtual_height
function slate.canvas.get_dimensions(canvas) end

return slate.canvas
