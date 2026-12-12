---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Model Animator Handle Metatable
-- =============================================================================

---Handle to an independent per-instance skeletal animation controller for a model asset.
---@class slate.Model_Animator_Handle : userdata
local Model_Animator_Handle = {}

---Returns whether this animator handle is currently valid.
---@return boolean is_valid
function Model_Animator_Handle:is_valid() end

---Destroys this animator handle immediately.
function Model_Animator_Handle:destroy() end

---Starts or transitions to a skeletal animation track by index or clip name.
---@param animation integer | string Zero-based track index or animation clip name.
---@param loop? boolean Whether to loop playback (default is true).
---@param blend_duration? number Crossfade blend duration in seconds (default is 0.0).
---@param restart? boolean Restart playback from frame 0 even if this track is already active (default is false).
function Model_Animator_Handle:play(animation, loop, blend_duration, restart) end

---Stops animation playback and resets playback time to the beginning.
function Model_Animator_Handle:stop() end

---Pauses animation playback at its current time.
function Model_Animator_Handle:pause() end

---Resumes paused animation playback.
function Model_Animator_Handle:resume() end

---Sets the playback speed multiplier (e.g. 1.0 normal, 2.0 double speed).
---@param speed? number Default is 1.0.
function Model_Animator_Handle:set_speed(speed) end

---Sets whether the active animation track should loop.
---@param loop? boolean Default is true.
function Model_Animator_Handle:set_loop(loop) end

---Advances animation timers and crossfade blending by elapsed frame time.
---@param delta_time number Elapsed time in seconds.
function Model_Animator_Handle:update(delta_time) end

---Applies this animator's pose and draws the associated model in three-dimensional space.
---@param position_x number
---@param position_y number
---@param position_z number
---@param rotation_axis_x? number Default is 0.0.
---@param rotation_axis_y? number Default is 1.0.
---@param rotation_axis_z? number Default is 0.0.
---@param rotation_angle? number Angle in degrees (default is 0.0).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param scale_z? number Default is 1.0.
---@param tint? slate.Colour Default is white.
function Model_Animator_Handle:draw(position_x, position_y, position_z, rotation_axis_x, rotation_axis_y, rotation_axis_z,
                                    rotation_angle, scale_x, scale_y, scale_z, tint)
end

---Applies this animator's pose and draws the associated model in wireframe mode.
---@param position_x number
---@param position_y number
---@param position_z number
---@param rotation_axis_x? number Default is 0.0.
---@param rotation_axis_y? number Default is 1.0.
---@param rotation_axis_z? number Default is 0.0.
---@param rotation_angle? number Angle in degrees (default is 0.0).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param scale_z? number Default is 1.0.
---@param tint? slate.Colour Default is white.
function Model_Animator_Handle:draw_wires(position_x, position_y, position_z, rotation_axis_x, rotation_axis_y,
                                          rotation_axis_z, rotation_angle, scale_x, scale_y, scale_z, tint)
end

---Retrieves the evaluated fractional keyframe index for the active animation track.
---@return number frame
function Model_Animator_Handle:get_frame() end

---Retrieves the currently active animation track index (-1 if none).
---@return integer animation_index
function Model_Animator_Handle:get_animation() end

---Returns whether a non-looping animation has reached its final frame.
---@return boolean is_finished
function Model_Animator_Handle:is_finished() end

-- =============================================================================
-- Model Handle Metatable
-- =============================================================================

---Handle to a shared three-dimensional model asset.
---@class slate.Model_Handle : userdata
local Model_Handle = {}

---Returns whether the underlying model asset is valid.
---@return boolean is_valid
function Model_Handle:is_valid() end

---Draws this model in three-dimensional space.
---@param position_x number
---@param position_y number
---@param position_z number
---@param scale? number Default is 1.0.
---@param tint? slate.Colour Default is white.
function Model_Handle:draw(position_x, position_y, position_z, scale, tint) end

---Draws this model with full axis-angle rotation and non-uniform scaling.
---@param position_x number
---@param position_y number
---@param position_z number
---@param rotation_axis_x? number Default is 0.0.
---@param rotation_axis_y? number Default is 1.0.
---@param rotation_axis_z? number Default is 0.0.
---@param rotation_angle? number Angle in degrees (default is 0.0).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param scale_z? number Default is 1.0.
---@param tint? slate.Colour Default is white.
function Model_Handle:draw_ex(position_x, position_y, position_z, rotation_axis_x, rotation_axis_y, rotation_axis_z,
                              rotation_angle, scale_x, scale_y, scale_z, tint)
end

---Draws this model in wireframe mode.
---@param position_x number
---@param position_y number
---@param position_z number
---@param rotation_axis_x? number Default is 0.0.
---@param rotation_axis_y? number Default is 1.0.
---@param rotation_axis_z? number Default is 0.0.
---@param rotation_angle? number Angle in degrees (default is 0.0).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param scale_z? number Default is 1.0.
---@param tint? slate.Colour Default is white.
function Model_Handle:draw_wires(position_x, position_y, position_z, rotation_axis_x, rotation_axis_y, rotation_axis_z,
                                 rotation_angle, scale_x, scale_y, scale_z, tint)
end

---Statelessly evaluates an animation pose at a given time and draws this model.
---@param animation integer | string Zero-based track index or animation clip name.
---@param position_x number
---@param position_y number
---@param position_z number
---@param time? number Playback time in seconds (default is -1.0 for engine clock).
---@param rotation_axis_x? number Default is 0.0.
---@param rotation_axis_y? number Default is 1.0.
---@param rotation_axis_z? number Default is 0.0.
---@param rotation_angle? number Angle in degrees (default is 0.0).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param scale_z? number Default is 1.0.
---@param tint? slate.Colour Default is white.
---@param loop? boolean Default is true.
---@param fps? number Optional keyframe rate override (default is model FPS).
function Model_Handle:draw_pose(animation, position_x, position_y, position_z, time, rotation_axis_x, rotation_axis_y,
                                rotation_axis_z, rotation_angle, scale_x, scale_y, scale_z, tint, loop, fps)
end

---Creates an independent per-instance skeletal animator bound to this model asset.
---@param animation? integer | string Initial track index or clip name (default is 0).
---@param loop? boolean Default is true.
---@param speed? number Playback speed multiplier (default is 1.0).
---@param fps? number Optional keyframe rate override (default is model FPS).
---@return slate.Model_Animator_Handle? animator_handle
function Model_Handle:create_animator(animation, loop, speed, fps) end

---Applies a custom shader to this entire model.
---@param shader slate.Shader_Handle | string
function Model_Handle:set_shader(shader) end

---Applies a custom shader to a specific material index on this model.
---@param material_index integer Zero-based index.
---@param shader slate.Shader_Handle | string
function Model_Handle:set_material_shader(material_index, shader) end

---Assigns a material slot index to a specific mesh on this model.
---@param mesh_index integer Zero-based mesh index.
---@param material_index integer Zero-based material index.
function Model_Handle:set_mesh_material(mesh_index, material_index) end

---Sets the tint colour on a specific material map slot of this model.
---@param material_index integer Zero-based material index.
---@param colour slate.Colour
---@param map_type? slate.Material_Map | string | integer Default is Albedo.
function Model_Handle:set_material_colour(material_index, colour, map_type) end

---Assigns a registered texture handle or VFS texture resource to a material map slot on this model.
---@param material_index integer Zero-based material index.
---@param texture slate.Texture_Handle | string Registered texture handle or VFS resource identifier (e.g. `"mymod:wall"` or `"mymod:textures/hero.png"`).
---@param map_type? slate.Material_Map | string | integer Default is Albedo.
---@return boolean success
function Model_Handle:set_material_texture(material_index, texture, map_type) end

---Retrieves minimum and maximum bounding box coordinates.
---@return number? minimum_x, number? minimum_y, number? minimum_z, number? maximum_x, number? maximum_y, number? maximum_z
function Model_Handle:get_bounds() end

---Retrieves the number of meshes contained in this model.
---@return integer mesh_count
function Model_Handle:get_mesh_count() end

---Retrieves the number of material slots contained in this model.
---@return integer material_count
function Model_Handle:get_material_count() end

---Retrieves the count of animation tracks included in this model.
---@return integer animation_count
function Model_Handle:get_animation_count() end

---Checks whether a named skeletal animation clip exists on this model.
---@param animation_name string
---@return boolean has_animation
function Model_Handle:has_animation(animation_name) end

---Retrieves the zero-based track index for a named animation clip.
---@param animation_name string
---@return integer? animation_index
function Model_Handle:get_animation_index(animation_name) end

---Retrieves the clip name for a zero-based animation track index.
---@param animation_index integer
---@return string? animation_name
function Model_Handle:get_animation_name(animation_index) end

---Retrieves the total keyframe count for an animation track or clip name.
---@param animation integer | string
---@return integer keyframe_count
function Model_Handle:get_animation_keyframe_count(animation) end

---Retrieves the duration in seconds of an animation track or clip name.
---@param animation integer | string
---@param fps? number Optional keyframe rate override.
---@return number duration
function Model_Handle:get_animation_duration(animation, fps) end

---Evaluates the fractional keyframe and completion status of an animation at a given elapsed time.
---@param animation integer | string
---@param time? number Playback time in seconds (default is -1.0 for engine clock).
---@param loop? boolean Default is true.
---@param fps? number Optional keyframe rate override.
---@return number frame, boolean finished
function Model_Handle:evaluate_animation(animation, time, loop, fps) end

---Applies a single skeletal animation keyframe pose directly to this model.
---@param animation integer | string
---@param frame? number Fractional keyframe index (default is 0.0).
function Model_Handle:apply_animation(animation, frame) end

---Applies a blended skeletal pose between two animation tracks directly to this model.
---@param animation_a integer | string
---@param frame_a number
---@param animation_b integer | string
---@param frame_b number
---@param blend_factor? number Blend progress from 0.0 (A) to 1.0 (B) (default is 0.5).
function Model_Handle:apply_animation_blend(animation_a, frame_a, animation_b, frame_b, blend_factor) end

---Unregisters and unloads this model from the model registry.
---@return boolean removed
function Model_Handle:unregister() end

-- =============================================================================
-- Slate Model Subsystem
-- =============================================================================

---Three-dimensional model rendering, materials, and skeletal animation module.
---@class slate.model
slate.model = {}

---Retrieves a model handle by resource identifier.
---@param resource_identifier string
---@return slate.Model_Handle? model_handle
function slate.model.get(resource_identifier) end

---Checks if a model handle or resource is loaded and valid.
---@param model slate.Model_Handle | string
---@return boolean is_valid
function slate.model.is_valid(model) end

---Unregisters and unloads a model from the model registry.
---@param model slate.Model_Handle | string
---@return boolean removed
function slate.model.unregister(model) end

---Procedurally creates and registers a cube model asset.
---@param resource_identifier string
---@param width? number Default is 1.0.
---@param height? number Default is 1.0.
---@param length? number Default is 1.0.
---@param unlit? boolean Skip assigning the default 3D lighting shader (default is false).
---@return slate.Model_Handle? model_handle
function slate.model.create_cube(resource_identifier, width, height, length, unlit) end

---Procedurally creates and registers a sphere model asset.
---@param resource_identifier string
---@param radius? number Default is 0.5.
---@param rings? integer Default is 16.
---@param slices? integer Default is 16.
---@param unlit? boolean Skip assigning the default 3D lighting shader (default is false).
---@return slate.Model_Handle? model_handle
function slate.model.create_sphere(resource_identifier, radius, rings, slices, unlit) end

---Procedurally creates and registers a horizontal plane model asset.
---@param resource_identifier string
---@param width? number Default is 10.0.
---@param length? number Default is 10.0.
---@param subdivisions_x? integer Default is 1.
---@param subdivisions_z? integer Default is 1.
---@param unlit? boolean Skip assigning the default 3D lighting shader (default is false).
---@return slate.Model_Handle? model_handle
function slate.model.create_plane(resource_identifier, width, length, subdivisions_x, subdivisions_z, unlit) end

---Procedurally creates and registers a cylinder model asset.
---@param resource_identifier string
---@param radius? number Default is 0.5.
---@param height? number Default is 2.0.
---@param slices? integer Default is 16.
---@param unlit? boolean Skip assigning the default 3D lighting shader (default is false).
---@return slate.Model_Handle? model_handle
function slate.model.create_cylinder(resource_identifier, radius, height, slices, unlit) end

---Draws a model in three-dimensional space.
---@param model slate.Model_Handle | string
---@param position_x number
---@param position_y number
---@param position_z number
---@param scale? number Default is 1.0.
---@param tint? slate.Colour Default is white.
function slate.model.draw(model, position_x, position_y, position_z, scale, tint) end

---Draws a model with full axis-angle rotation and non-uniform scaling.
---@param model slate.Model_Handle | string
---@param position_x number
---@param position_y number
---@param position_z number
---@param rotation_axis_x? number Default is 0.0.
---@param rotation_axis_y? number Default is 1.0.
---@param rotation_axis_z? number Default is 0.0.
---@param rotation_angle? number Angle in degrees (default is 0.0).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param scale_z? number Default is 1.0.
---@param tint? slate.Colour Default is white.
function slate.model.draw_ex(model, position_x, position_y, position_z, rotation_axis_x, rotation_axis_y, rotation_axis_z,
                             rotation_angle, scale_x, scale_y, scale_z, tint)
end

---Draws a model in wireframe mode.
---@param model slate.Model_Handle | string
---@param position_x number
---@param position_y number
---@param position_z number
---@param rotation_axis_x? number Default is 0.0.
---@param rotation_axis_y? number Default is 1.0.
---@param rotation_axis_z? number Default is 0.0.
---@param rotation_angle? number
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param scale_z? number Default is 1.0.
---@param tint? slate.Colour
function slate.model.draw_wires(model, position_x, position_y, position_z, rotation_axis_x, rotation_axis_y,
                                rotation_axis_z, rotation_angle, scale_x, scale_y, scale_z, tint)
end

---Statelessly evaluates an animation pose at a given time and draws a model.
---@param model slate.Model_Handle | string
---@param animation integer | string Zero-based track index or animation clip name.
---@param position_x number
---@param position_y number
---@param position_z number
---@param time? number Playback time in seconds (default is -1.0 for engine clock).
---@param rotation_axis_x? number Default is 0.0.
---@param rotation_axis_y? number Default is 1.0.
---@param rotation_axis_z? number Default is 0.0.
---@param rotation_angle? number Angle in degrees (default is 0.0).
---@param scale_x? number Default is 1.0.
---@param scale_y? number Default is 1.0.
---@param scale_z? number Default is 1.0.
---@param tint? slate.Colour Default is white.
---@param loop? boolean Default is true.
---@param fps? number Optional keyframe rate override.
function slate.model.draw_pose(model, animation, position_x, position_y, position_z, time, rotation_axis_x,
                               rotation_axis_y, rotation_axis_z, rotation_angle, scale_x, scale_y, scale_z, tint, loop,
                               fps)
end

---Creates an independent per-instance skeletal animator bound to a model asset.
---@param model slate.Model_Handle | string
---@param animation? integer | string Initial track index or clip name (default is 0).
---@param loop? boolean Default is true.
---@param speed? number Playback speed multiplier (default is 1.0).
---@param fps? number Optional keyframe rate override.
---@return slate.Model_Animator_Handle? animator_handle
function slate.model.create_animator(model, animation, loop, speed, fps) end

---Applies a custom shader to an entire model.
---@param model slate.Model_Handle | string
---@param shader slate.Shader_Handle | string
function slate.model.set_shader(model, shader) end

---Applies a custom shader to a specific material index on a model.
---@param model slate.Model_Handle | string
---@param material_index integer
---@param shader slate.Shader_Handle | string
function slate.model.set_material_shader(model, material_index, shader) end

---Assigns a material slot index to a specific mesh on a model.
---@param model slate.Model_Handle | string
---@param mesh_index integer
---@param material_index integer
function slate.model.set_mesh_material(model, mesh_index, material_index) end

---Sets the tint colour on a specific material map slot of a model.
---@param model slate.Model_Handle | string
---@param material_index integer
---@param colour slate.Colour
---@param map_type? slate.Material_Map | string | integer Default is Albedo.
function slate.model.set_material_colour(model, material_index, colour, map_type) end

---Assigns a registered texture handle or VFS texture resource to a material map slot on a model.
---@param model slate.Model_Handle | string
---@param material_index integer
---@param texture slate.Texture_Handle | string Registered texture handle or VFS resource identifier (e.g. `"mymod:wall"` or `"mymod:textures/hero.png"`).
---@param map_type? slate.Material_Map | string | integer Default is Albedo.
---@return boolean success
function slate.model.set_material_texture(model, material_index, texture, map_type) end

---Retrieves minimum and maximum bounding box coordinates for a model.
---@param model slate.Model_Handle | string
---@return number? minimum_x, number? minimum_y, number? minimum_z, number? maximum_x, number? maximum_y, number? maximum_z
function slate.model.get_bounds(model) end

---Retrieves the number of meshes contained in a model.
---@param model slate.Model_Handle | string
---@return integer mesh_count
function slate.model.get_mesh_count(model) end

---Retrieves the number of material slots contained in a model.
---@param model slate.Model_Handle | string
---@return integer material_count
function slate.model.get_material_count(model) end

---Retrieves the count of animation tracks included in a model.
---@param model slate.Model_Handle | string
---@return integer animation_count
function slate.model.get_animation_count(model) end

---Checks whether a named skeletal animation clip exists on a model.
---@param model slate.Model_Handle | string
---@param animation_name string
---@return boolean has_animation
function slate.model.has_animation(model, animation_name) end

---Retrieves the zero-based track index for a named animation clip.
---@param model slate.Model_Handle | string
---@param animation_name string
---@return integer? animation_index
function slate.model.get_animation_index(model, animation_name) end

---Retrieves the clip name for a zero-based animation track index.
---@param model slate.Model_Handle | string
---@param animation_index integer
---@return string? animation_name
function slate.model.get_animation_name(model, animation_index) end

---Retrieves the total keyframe count for an animation track or clip name.
---@param model slate.Model_Handle | string
---@param animation integer | string
---@return integer keyframe_count
function slate.model.get_animation_keyframe_count(model, animation) end

---Retrieves the duration in seconds of an animation track or clip name.
---@param model slate.Model_Handle | string
---@param animation integer | string
---@param fps? number Optional keyframe rate override.
---@return number duration
function slate.model.get_animation_duration(model, animation, fps) end

---Evaluates the fractional keyframe and completion status of an animation at a given elapsed time.
---@param model slate.Model_Handle | string
---@param animation integer | string
---@param time? number Playback time in seconds (default is -1.0 for engine clock).
---@param loop? boolean Default is true.
---@param fps? number Optional keyframe rate override.
---@return number frame, boolean finished
function slate.model.evaluate_animation(model, animation, time, loop, fps) end

---Applies a single skeletal animation keyframe pose directly to a model.
---@param model slate.Model_Handle | string
---@param animation integer | string
---@param frame? number Fractional keyframe index (default is 0.0).
function slate.model.apply_animation(model, animation, frame) end

---Applies a blended skeletal pose between two animation tracks directly to a model.
---@param model slate.Model_Handle | string
---@param animation_a integer | string
---@param frame_a number
---@param animation_b integer | string
---@param frame_b number
---@param blend_factor? number Blend progress from 0.0 (A) to 1.0 (B) (default is 0.5).
function slate.model.apply_animation_blend(model, animation_a, frame_a, animation_b, frame_b, blend_factor) end

return slate.model
