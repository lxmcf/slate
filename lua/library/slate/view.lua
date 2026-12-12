---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- View Handle Metatable
-- =============================================================================

---Handle to a two-dimensional camera view instance.
---@class slate.View_Handle : userdata
local View_Handle = {}

---Returns whether this view handle is valid.
---@return boolean is_valid
function View_Handle:is_valid() end

---Sets this view as the active two-dimensional camera.
function View_Handle:set_active() end

---Begins two-dimensional rendering with this view.
function View_Handle:begin_view() end

---Sets the world position of this view.
---@param position_x number
---@param position_y number
---@param instant? boolean Default is false.
function View_Handle:set_position(position_x, position_y, instant) end

---Retrieves the current world position of this view.
---@return number position_x, number position_y
function View_Handle:get_position() end

---Sets the target focal position of this view.
---@param target_x number
---@param target_y number
---@param instant? boolean Default is false.
function View_Handle:set_target(target_x, target_y, instant) end

---Retrieves the target focal position of this view.
---@return number target_x, number target_y
function View_Handle:get_target() end

---Sets the viewport screen offset for this view.
---@param offset_x number
---@param offset_y number
function View_Handle:set_offset(offset_x, offset_y) end

---Sets the zoom factor of this view.
---@param zoom? number Default is 1.0.
function View_Handle:set_zoom(zoom) end

---Retrieves the zoom factor of this view.
---@return number zoom
function View_Handle:get_zoom() end

---Enables or disables automatic High-DPI content scaling for this view.
---@param enabled? boolean Default is true.
function View_Handle:set_dpi_scaling(enabled) end

---Returns whether automatic High-DPI content scaling is enabled for this view.
---@return boolean is_enabled
function View_Handle:is_dpi_scaling() end

---Sets the rotation angle of this view in degrees.
---@param rotation? number Default is 0.0.
function View_Handle:set_rotation(rotation) end

---Retrieves the rotation angle of this view in degrees.
---@return number rotation
function View_Handle:get_rotation() end

---Sets the interpolation smoothing factor for target tracking.
---@param smoothing? number Default is 0.0.
function View_Handle:set_smoothing(smoothing) end

---Retrieves the current interpolation smoothing factor.
---@return number smoothing
function View_Handle:get_smoothing() end

---Sets world space clamping boundaries for this view.
---@param position_x number
---@param position_y number
---@param width number
---@param height number
function View_Handle:set_bounds(position_x, position_y, width, height) end

---Retrieves clamping boundaries for this view if configured.
---@return number? bounds_x, number? bounds_y, number? bounds_width, number? bounds_height
function View_Handle:get_bounds() end

---Clears world space clamping boundaries.
function View_Handle:clear_bounds() end

---Adds trauma to trigger screen shake.
---@param trauma? number Default is 0.0.
function View_Handle:add_trauma(trauma) end

---Transforms a screen space position into world space coordinates.
---@param screen_position_x number
---@param screen_position_y number
---@return number world_position_x, number world_position_y
function View_Handle:screen_to_world(screen_position_x, screen_position_y) end

---Transforms a world space position into screen space coordinates.
---@param world_position_x number
---@param world_position_y number
---@return number screen_position_x, number screen_position_y
function View_Handle:world_to_screen(world_position_x, world_position_y) end

---Retrieves current mouse coordinates in world space under this view.
---@return number mouse_world_x, number mouse_world_y
function View_Handle:get_mouse_world() end

---Retrieves the visible world space viewport rectangle.
---@return number bounds_x, number bounds_y, number bounds_width, number bounds_height
function View_Handle:get_viewport_bounds() end

---Unregisters this view from the view registry.
---@return boolean removed
function View_Handle:unregister() end

-- =============================================================================
-- Slate View Subsystem
-- =============================================================================

---Two-dimensional camera view module.
---@class slate.view
slate.view = {}

---Creates a new two-dimensional view camera.
---@param identifier string
---@param position_x? number Default is 0.0.
---@param position_y? number Default is 0.0.
---@param zoom? number Default is 1.0.
---@return slate.View_Handle view_handle
function slate.view.create(identifier, position_x, position_y, zoom) end

---Retrieves a view handle by identifier.
---@param identifier string
---@return slate.View_Handle? view_handle
function slate.view.get(identifier) end

---Retrieves the active two-dimensional view handle.
---@return slate.View_Handle view_handle
function slate.view.get_active() end

---Sets the active two-dimensional view camera.
---@param view slate.View_Handle | string
function slate.view.set_active(view) end

---Returns whether a view handle or resource identifier is valid.
---@param view? slate.View_Handle | string
---@return boolean is_valid
function slate.view.is_valid(view) end

---Unregisters a view from the view registry.
---@param view slate.View_Handle | string
---@return boolean removed
function slate.view.unregister(view) end

---Begins two-dimensional rendering with a specified or active view.
---@param view? slate.View_Handle | string
function slate.view.begin_view(view) end

---Ends two-dimensional view rendering.
function slate.view.end_view() end

---Sets view world position.
---@overload fun(position_x: number, position_y: number, instant?: boolean)
---@param view slate.View_Handle | string | nil
---@param position_x number
---@param position_y number
---@param instant? boolean Default is false.
function slate.view.set_position(view, position_x, position_y, instant) end

---Retrieves view world position.
---@param view? slate.View_Handle | string
---@return number position_x, number position_y
function slate.view.get_position(view) end

---Sets view target focal position.
---@overload fun(target_x: number, target_y: number, instant?: boolean)
---@param view slate.View_Handle | string | nil
---@param target_x number
---@param target_y number
---@param instant? boolean Default is false.
function slate.view.set_target(view, target_x, target_y, instant) end

---Retrieves view target position.
---@param view? slate.View_Handle | string
---@return number target_x, number target_y
function slate.view.get_target(view) end

---Sets viewport screen space offset.
---@overload fun(offset_x: number, offset_y: number)
---@param view slate.View_Handle | string | nil
---@param offset_x number
---@param offset_y number
function slate.view.set_offset(view, offset_x, offset_y) end

---Sets view zoom factor.
---@overload fun(zoom?: number)
---@param view slate.View_Handle | string | nil
---@param zoom? number Default is 1.0.
function slate.view.set_zoom(view, zoom) end

---Retrieves view zoom factor.
---@param view? slate.View_Handle | string
---@return number zoom
function slate.view.get_zoom(view) end

---Enables or disables automatic High-DPI content scaling on a view.
---@overload fun(enabled?: boolean)
---@param view slate.View_Handle | string | nil
---@param enabled? boolean Default is true.
function slate.view.set_dpi_scaling(view, enabled) end

---Returns whether automatic High-DPI content scaling is enabled on a view.
---@param view? slate.View_Handle | string
---@return boolean is_enabled
function slate.view.is_dpi_scaling(view) end

---Sets view rotation in degrees.
---@overload fun(rotation?: number)
---@param view slate.View_Handle | string | nil
---@param rotation? number Default is 0.0.
function slate.view.set_rotation(view, rotation) end

---Retrieves view rotation in degrees.
---@param view? slate.View_Handle | string
---@return number rotation
function slate.view.get_rotation(view) end

---Sets tracking smoothing factor.
---@overload fun(smoothing?: number)
---@param view slate.View_Handle | string | nil
---@param smoothing? number Default is 0.0.
function slate.view.set_smoothing(view, smoothing) end

---Retrieves tracking smoothing factor.
---@param view? slate.View_Handle | string
---@return number smoothing
function slate.view.get_smoothing(view) end

---Sets world space clamping boundaries.
---@overload fun(position_x: number, position_y: number, width: number, height: number)
---@param view slate.View_Handle | string | nil
---@param position_x number
---@param position_y number
---@param width number
---@param height number
function slate.view.set_bounds(view, position_x, position_y, width, height) end

---Retrieves world space clamping boundaries.
---@param view? slate.View_Handle | string
---@return number? bounds_x, number? bounds_y, number? bounds_width, number? bounds_height
function slate.view.get_bounds(view) end

---Clears world space clamping boundaries.
---@param view? slate.View_Handle | string
function slate.view.clear_bounds(view) end

---Adds trauma to trigger screen shake.
---@overload fun(trauma?: number)
---@param view slate.View_Handle | string | nil
---@param trauma? number Default is 0.0.
function slate.view.add_trauma(view, trauma) end

---Transforms screen coordinates to world space coordinates.
---@overload fun(screen_position_x: number, screen_position_y: number): number, number
---@param view slate.View_Handle | string | nil
---@param screen_position_x number
---@param screen_position_y number
---@return number world_position_x, number world_position_y
function slate.view.screen_to_world(view, screen_position_x, screen_position_y) end

---Transforms world coordinates to screen space coordinates.
---@overload fun(world_position_x: number, world_position_y: number): number, number
---@param view slate.View_Handle | string | nil
---@param world_position_x number
---@param world_position_y number
---@return number screen_position_x, number screen_position_y
function slate.view.world_to_screen(view, world_position_x, world_position_y) end

---Retrieves mouse coordinates in world space.
---@param view? slate.View_Handle | string
---@return number mouse_world_x, number mouse_world_y
function slate.view.get_mouse_world(view) end

---Retrieves visible world viewport rectangle.
---@param view? slate.View_Handle | string
---@return number bounds_x, number bounds_y, number bounds_width, number bounds_height
function slate.view.get_viewport_bounds(view) end

return slate.view
