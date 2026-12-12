---@meta
---@diagnostic disable: duplicate-set-field, unused-local, missing-return

-- =============================================================================
-- Camera Handle Metatable
-- =============================================================================

---Handle to a three-dimensional camera instance.
---@class slate.Camera_Handle : userdata
local Camera_Handle = {}

---Returns whether this camera handle is valid.
---@return boolean is_valid
function Camera_Handle:is_valid() end

---Sets this camera as the active camera.
function Camera_Handle:set_active() end

---Begins three-dimensional rendering with this camera.
function Camera_Handle:begin_camera() end

---Sets the world position of this camera.
---@param position_x number
---@param position_y number
---@param position_z number
---@param instant? boolean Default is false.
function Camera_Handle:set_position(position_x, position_y, position_z, instant) end

---Retrieves the world position of this camera.
---@return number position_x, number position_y, number position_z
function Camera_Handle:get_position() end

---Sets the target focal position of this camera.
---@param target_x number
---@param target_y number
---@param target_z number
---@param instant? boolean Default is false.
function Camera_Handle:set_target(target_x, target_y, target_z, instant) end

---Retrieves the target focal position of this camera.
---@return number target_x, number target_y, number target_z
function Camera_Handle:get_target() end

---Retrieves the forward direction of this camera.
---@return number forward_x, number forward_y, number forward_z
function Camera_Handle:get_forward() end

---Retrieves the right direction of this camera.
---@return number right_x, number right_y, number right_z
function Camera_Handle:get_right() end

---Adds trauma to trigger camera shake.
---@param trauma? number Default is 0.0.
function Camera_Handle:add_trauma(trauma) end

---Retrieves the current trauma level of this camera.
---@return number trauma
function Camera_Handle:get_trauma() end

---Sets movement and sprint speeds for this camera.
---@param speed? number Default is 10.0.
---@param sprint? number Default is 2.5.
function Camera_Handle:set_speed(speed, sprint) end

---Sets look sensitivity for this camera.
---@param sensitivity? number Default is 0.0025.
function Camera_Handle:set_sensitivity(sensitivity) end

---Sets interpolation smoothing factor for camera movement.
---@param smoothing? number Default is 0.0 (instant).
function Camera_Handle:set_smoothing(smoothing) end

---Transforms a three-dimensional world coordinate to two-dimensional screen space.
---@param position_x number
---@param position_y number
---@param position_z number
---@return number screen_position_x, number screen_position_y
function Camera_Handle:world_to_screen(position_x, position_y, position_z) end

---Generates a picking ray originating from a screen mouse position.
---@param mouse_position_x number
---@param mouse_position_y number
---@return number? position_x, number? position_y, number? position_z, number? direction_x, number? direction_y, number? direction_z
function Camera_Handle:get_mouse_ray(mouse_position_x, mouse_position_y) end

---Sets the trauma decay rate per second for camera shake.
---@param decay? number Default is 1.4.
function Camera_Handle:set_trauma_decay(decay) end

---Sets the maximum translational offset and angular rotation for camera shake.
---@param offset_x? number Default is 0.4.
---@param offset_y? number Default is 0.4.
---@param offset_z? number Default is 0.2.
---@param rotation_x? number Pitch in degrees (default is 4.0).
---@param rotation_y? number Yaw in degrees (default is 4.0).
---@param rotation_z? number Roll in degrees (default is 2.5).
function Camera_Handle:set_maximum_shake(offset_x, offset_y, offset_z, rotation_x, rotation_y, rotation_z) end

---Unregisters this camera from the camera registry.
---@return boolean removed
function Camera_Handle:unregister() end

-- =============================================================================
-- Slate Camera Subsystem
-- =============================================================================

---Three-dimensional camera module.
---@class slate.camera
slate.camera = {}

---Creates a new camera instance.
---@param identifier string
---@param position_x number
---@param position_y number
---@param position_z number
---@param target_x? number Default is 0.0.
---@param target_y? number Default is 0.0.
---@param target_z? number Default is 0.0.
---@param field_of_view? number Default is 60.0.
---@param mode? slate.Camera_Mode | integer Default is Free.
---@param projection? slate.Camera_Projection | integer Default is Perspective.
---@return slate.Camera_Handle camera_handle
function slate.camera.create(identifier, position_x, position_y, position_z, target_x, target_y, target_z, field_of_view,
                             mode, projection)
end

---Retrieves an existing camera by identifier.
---@param identifier string
---@return slate.Camera_Handle? camera_handle
function slate.camera.get(identifier) end

---Retrieves the currently active camera handle.
---@return slate.Camera_Handle camera_handle
function slate.camera.get_active() end

---Sets the currently active camera.
---@param camera slate.Camera_Handle | string
function slate.camera.set_active(camera) end

---Returns whether a camera handle or resource identifier is valid.
---@param camera? slate.Camera_Handle | string
---@return boolean is_valid
function slate.camera.is_valid(camera) end

---Unregisters a camera from the camera registry.
---@param camera slate.Camera_Handle | string
---@return boolean removed
function slate.camera.unregister(camera) end

---Begins three-dimensional rendering using the specified or active camera.
---@param camera? slate.Camera_Handle | string
function slate.camera.begin_camera(camera) end

---Ends three-dimensional rendering.
function slate.camera.end_camera() end

---Sets the position of the camera.
---@overload fun(position_x: number, position_y: number, position_z: number, instant?: boolean)
---@param camera slate.Camera_Handle | string | nil
---@param position_x number
---@param position_y number
---@param position_z number
---@param instant? boolean Default is false.
function slate.camera.set_position(camera, position_x, position_y, position_z, instant) end

---Retrieves the position of the camera.
---@param camera? slate.Camera_Handle | string
---@return number position_x, number position_y, number position_z
function slate.camera.get_position(camera) end

---Sets the target focal point of the camera.
---@overload fun(target_x: number, target_y: number, target_z: number, instant?: boolean)
---@param camera slate.Camera_Handle | string | nil
---@param target_x number
---@param target_y number
---@param target_z number
---@param instant? boolean Default is false.
function slate.camera.set_target(camera, target_x, target_y, target_z, instant) end

---Retrieves the target position of the camera.
---@param camera? slate.Camera_Handle | string
---@return number target_x, number target_y, number target_z
function slate.camera.get_target(camera) end

---Retrieves the forward direction of the camera.
---@param camera? slate.Camera_Handle | string
---@return number forward_x, number forward_y, number forward_z
function slate.camera.get_forward(camera) end

---Retrieves the right direction of the camera.
---@param camera? slate.Camera_Handle | string
---@return number right_x, number right_y, number right_z
function slate.camera.get_right(camera) end

---Adds trauma to trigger camera shake.
---@overload fun(trauma?: number)
---@param camera slate.Camera_Handle | string | nil
---@param trauma? number Default is 0.0.
function slate.camera.add_trauma(camera, trauma) end

---Retrieves the current trauma value of the camera.
---@param camera? slate.Camera_Handle | string
---@return number trauma
function slate.camera.get_trauma(camera) end

---Sets camera movement speed and sprint multiplier.
---@overload fun(speed?: number, sprint?: number)
---@param camera slate.Camera_Handle | string | nil
---@param speed? number Default is 10.0.
---@param sprint? number Default is 2.5.
function slate.camera.set_speed(camera, speed, sprint) end

---Sets camera rotation sensitivity.
---@overload fun(sensitivity?: number)
---@param camera slate.Camera_Handle | string | nil
---@param sensitivity? number Default is 0.0025.
function slate.camera.set_sensitivity(camera, sensitivity) end

---Sets interpolation smoothing factor for camera movement.
---@overload fun(smoothing?: number)
---@param camera slate.Camera_Handle | string | nil
---@param smoothing? number Default is 0.0 (instant).
function slate.camera.set_smoothing(camera, smoothing) end

---Projects three-dimensional world coordinates to two-dimensional screen space.
---@overload fun(position_x: number, position_y: number, position_z: number): number, number
---@param camera slate.Camera_Handle | string | nil
---@param position_x number
---@param position_y number
---@param position_z number
---@return number screen_position_x, number screen_position_y
function slate.camera.world_to_screen(camera, position_x, position_y, position_z) end

---Generates a picking ray originating from a screen mouse position.
---@overload fun(mouse_position_x: number, mouse_position_y: number): number?, number?, number?, number?, number?, number?
---@param camera slate.Camera_Handle | string | nil
---@param mouse_position_x number
---@param mouse_position_y number
---@return number? position_x, number? position_y, number? position_z, number? direction_x, number? direction_y, number? direction_z
function slate.camera.get_mouse_ray(camera, mouse_position_x, mouse_position_y) end

---Sets the trauma decay rate per second for camera shake.
---@overload fun(decay?: number)
---@param camera slate.Camera_Handle | string | nil
---@param decay? number Default is 1.4.
function slate.camera.set_trauma_decay(camera, decay) end

---Sets the maximum translational offset and angular rotation for camera shake.
---@overload fun(offset_x?: number, offset_y?: number, offset_z?: number, rotation_x?: number, rotation_y?: number, rotation_z?: number)
---@param camera slate.Camera_Handle | string | nil
---@param offset_x? number Default is 0.4.
---@param offset_y? number Default is 0.4.
---@param offset_z? number Default is 0.2.
---@param rotation_x? number Pitch in degrees (default is 4.0).
---@param rotation_y? number Yaw in degrees (default is 4.0).
---@param rotation_z? number Roll in degrees (default is 2.5).
function slate.camera.set_maximum_shake(camera, offset_x, offset_y, offset_z, rotation_x, rotation_y, rotation_z) end

return slate.camera
