---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Shader Handle Metatable
-- =============================================================================

---Handle to a compiled GPU shader pipeline.
---@class slate.Shader_Handle : userdata
local Shader_Handle = {}

---Returns whether the underlying shader is compiled and valid.
---@return boolean is_valid
function Shader_Handle:is_valid() end

---Begins custom shader rendering passes.
function Shader_Handle:begin_shader() end

---Sets a uniform single float value.
---@param uniform_name string
---@param value number
function Shader_Handle:set_float(uniform_name, value) end

---Sets a uniform two-dimensional vector.
---@param uniform_name string
---@param x number
---@param y number
function Shader_Handle:set_vector2(uniform_name, x, y) end

---Sets a uniform three-dimensional vector.
---@param uniform_name string
---@param x number
---@param y number
---@param z number
function Shader_Handle:set_vector3(uniform_name, x, y, z) end

---Sets a uniform four-dimensional vector.
---@param uniform_name string
---@param x number
---@param y number
---@param z number
---@param w number
function Shader_Handle:set_vector4(uniform_name, x, y, z, w) end

---Sets a uniform colour value.
---@param uniform_name string
---@param colour slate.Colour
function Shader_Handle:set_colour(uniform_name, colour) end

---Sets a uniform integer value.
---@param uniform_name string
---@param value integer
function Shader_Handle:set_integer(uniform_name, value) end

---Binds a standalone texture sampler uniform on this shader.
---@param uniform_name string
---@param texture slate.Texture_Handle | string
function Shader_Handle:set_texture(uniform_name, texture) end

---Updates lighting uniform values for this shader against a camera perspective.
---@param camera? slate.Camera_Handle | string Optional camera handle or identifier (defaults to active camera).
function Shader_Handle:update_lighting(camera) end

---Unregisters and unloads this shader from the shader registry.
---@return boolean removed
function Shader_Handle:unregister() end

-- =============================================================================
-- Slate Shader Subsystem
-- =============================================================================

---Shader pipeline and uniform management module.
---@class slate.shader
slate.shader = {}

---Retrieves a shader handle by resource identifier.
---@param resource_identifier string
---@return slate.Shader_Handle? shader_handle
function slate.shader.get(resource_identifier) end

---Checks if a shader is compiled and valid.
---@param shader slate.Shader_Handle | string
---@return boolean is_valid
function slate.shader.is_valid(shader) end

---Unregisters and unloads a shader from the shader registry.
---@param shader slate.Shader_Handle | string
---@return boolean removed
function slate.shader.unregister(shader) end

---Begins custom shader drawing pass.
---@param shader slate.Shader_Handle | string
function slate.shader.begin_shader(shader) end

---Ends current custom shader drawing pass.
function slate.shader.end_shader() end

---Sets a uniform single float on a shader.
---@param shader slate.Shader_Handle | string
---@param uniform_name string
---@param value number
function slate.shader.set_float(shader, uniform_name, value) end

---Sets a uniform two-dimensional vector on a shader.
---@param shader slate.Shader_Handle | string
---@param uniform_name string
---@param x number
---@param y number
function slate.shader.set_vector2(shader, uniform_name, x, y) end

---Sets a uniform three-dimensional vector on a shader.
---@param shader slate.Shader_Handle | string
---@param uniform_name string
---@param x number
---@param y number
---@param z number
function slate.shader.set_vector3(shader, uniform_name, x, y, z) end

---Sets a uniform four-dimensional vector on a shader.
---@param shader slate.Shader_Handle | string
---@param uniform_name string
---@param x number
---@param y number
---@param z number
---@param w number
function slate.shader.set_vector4(shader, uniform_name, x, y, z, w) end

---Sets a uniform colour value on a shader.
---@param shader slate.Shader_Handle | string
---@param uniform_name string
---@param colour slate.Colour
function slate.shader.set_colour(shader, uniform_name, colour) end

---Sets a uniform integer value on a shader.
---@param shader slate.Shader_Handle | string
---@param uniform_name string
---@param value integer
function slate.shader.set_integer(shader, uniform_name, value) end

---Binds a standalone texture sampler uniform on a shader.
---@param shader slate.Shader_Handle | string
---@param uniform_name string
---@param texture slate.Texture_Handle | string
function slate.shader.set_texture(shader, uniform_name, texture) end

---Configures the directional sun light direction and colour.
---@param direction_x number
---@param direction_y number
---@param direction_z number
---@param colour? slate.Colour Default is white.
function slate.shader.set_sun_light(direction_x, direction_y, direction_z, colour) end

---Configures ambient scene lighting colour.
---@param colour? slate.Colour Default is white.
function slate.shader.set_ambient_light(colour) end

---Configures linear depth fog parameters.
---@param colour? slate.Colour Default is white.
---@param start_distance? number Default is 10.0.
---@param end_distance? number Default is 50.0.
function slate.shader.set_fog_linear(colour, start_distance, end_distance) end

---Configures exponential depth fog parameters.
---@param colour? slate.Colour Default is white.
---@param density? number Default is 0.03.
function slate.shader.set_fog_exponential(colour, density) end

---Disables depth fog calculations in active lighting shaders.
function slate.shader.disable_fog() end

---Updates lighting uniform calculations on a shader for a given camera view.
---@param shader? slate.Shader_Handle | string Optional shader handle or identifier (defaults to `slate:lighting`).
---@param camera? slate.Camera_Handle | string Optional camera handle or identifier (defaults to active camera).
function slate.shader.update_lighting(shader, camera) end

return slate.shader
