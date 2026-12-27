package slate

import "core:fmt"
import "core:math/linalg"
import "core:mem"
import "core:strings"
import "log"
import rl "vendor:raylib"

// =============================================================================
// Constants & Embedded Assets
// =============================================================================

@(private = "file")
DEFAULT_LIGHTING_SHADER :: #load("assets/shaders/lighting.glsl", string)

@(private = "file")
DEFAULT_BILLBOARD_UNLIT_SHADER :: #load("assets/shaders/billboard_unlit.glsl", string)

@(private = "file")
BUILTIN_BLUR_SHADER :: #load("assets/shaders/blur.glsl", string)

@(private = "file")
BUILTIN_VIGNETTE_SHADER :: #load("assets/shaders/vignette.glsl", string)

@(private = "file")
BUILTIN_COLOUR_GRADE_SHADER :: #load("assets/shaders/colour_grade.glsl", string)

@(private = "file")
BUILTIN_CHROMATIC_ABERRATION_SHADER :: #load("assets/shaders/chromatic_aberration.glsl", string)

@(private = "file")
BUILTIN_CRT_SHADER :: #load("assets/shaders/crt.glsl", string)

@(private = "file")
BUILTIN_PIXELATE_SHADER :: #load("assets/shaders/pixelate.glsl", string)

@(private = "file")
BUILTIN_FLASH_SHADER :: #load("assets/shaders/flash.glsl", string)

@(private = "file")
BUILTIN_OUTLINE_SHADER :: #load("assets/shaders/outline.glsl", string)

@(private = "file")
BUILTIN_WAVE_SHADER :: #load("assets/shaders/wave.glsl", string)

DEFAULT_LIGHTING_SHADER_RESOURCE_ID :: ENGINE_NAMESPACE + ":lighting"
DEFAULT_BILLBOARD_UNLIT_SHADER_RESOURCE_ID :: ENGINE_NAMESPACE + ":billboard_unlit"

SHADER_BLUR_RESOURCE_ID :: ENGINE_NAMESPACE + ":blur"
SHADER_VIGNETTE_RESOURCE_ID :: ENGINE_NAMESPACE + ":vignette"
SHADER_COLOUR_GRADE_RESOURCE_ID :: ENGINE_NAMESPACE + ":colour_grade"
SHADER_CHROMATIC_ABERRATION_RESOURCE_ID :: ENGINE_NAMESPACE + ":chromatic_aberration"
SHADER_CRT_RESOURCE_ID :: ENGINE_NAMESPACE + ":crt"
SHADER_PIXELATE_RESOURCE_ID :: ENGINE_NAMESPACE + ":pixelate"
SHADER_FLASH_RESOURCE_ID :: ENGINE_NAMESPACE + ":flash"
SHADER_OUTLINE_RESOURCE_ID :: ENGINE_NAMESPACE + ":outline"
SHADER_WAVE_RESOURCE_ID :: ENGINE_NAMESPACE + ":wave"

// =============================================================================
// Built-In Shader Option Presets
// =============================================================================

Blur_Options :: struct {
    radius:     f32,
    direction:  Vector2,
    resolution: Vector2,
}

DEFAULT_BLUR_OPTIONS :: Blur_Options {
    radius     = 4.0,
    direction  = {1.0, 1.0},
    resolution = {0.0, 0.0},
}

Vignette_Options :: struct {
    colour:     Colour,
    radius:     f32,
    softness:   f32,
    intensity:  f32,
    resolution: Vector2,
}

DEFAULT_VIGNETTE_OPTIONS :: Vignette_Options {
    colour     = BLACK,
    radius     = 0.55,
    softness   = 0.40,
    intensity  = 0.75,
    resolution = {0.0, 0.0},
}

Colour_Grade_Options :: struct {
    brightness: f32,
    contrast:   f32,
    saturation: f32,
    greyscale:  f32,
    sepia:      f32,
    tint:       Colour,
}

DEFAULT_COLOUR_GRADE_OPTIONS :: Colour_Grade_Options {
    brightness = 0.0,
    contrast   = 1.0,
    saturation = 1.0,
    greyscale  = 0.0,
    sepia      = 0.0,
    tint       = WHITE,
}

Chromatic_Aberration_Options :: struct {
    intensity:  f32,
    falloff:    f32,
    resolution: Vector2,
}

DEFAULT_CHROMATIC_ABERRATION_OPTIONS :: Chromatic_Aberration_Options {
    intensity  = 3.0,
    falloff    = 1.0,
    resolution = {0.0, 0.0},
}

CRT_Options :: struct {
    curvature:          f32,
    scanline_intensity: f32,
    aberration:         f32,
    vignette_intensity: f32,
    resolution:         Vector2,
}

DEFAULT_CRT_OPTIONS :: CRT_Options {
    curvature          = 0.15,
    scanline_intensity = 0.25,
    aberration         = 1.0,
    vignette_intensity = 0.35,
    resolution         = {0.0, 0.0},
}

Pixelate_Options :: struct {
    pixel_size: f32,
    resolution: Vector2,
}

DEFAULT_PIXELATE_OPTIONS :: Pixelate_Options {
    pixel_size = 4.0,
    resolution = {0.0, 0.0},
}

Flash_Options :: struct {
    colour: Colour,
    amount: f32,
}

DEFAULT_FLASH_OPTIONS :: Flash_Options {
    colour = WHITE,
    amount = 1.0,
}

Outline_Options :: struct {
    colour:          Colour,
    thickness:       f32,
    alpha_threshold: f32,
    resolution:      Vector2,
}

DEFAULT_OUTLINE_OPTIONS :: Outline_Options {
    colour          = WHITE,
    thickness       = 1.0,
    alpha_threshold = 0.1,
    resolution      = {0.0, 0.0},
}

Wave_Options :: struct {
    time:      f32,
    amplitude: Vector2,
    frequency: Vector2,
    speed:     Vector2,
}

DEFAULT_WAVE_OPTIONS :: Wave_Options {
    time      = -1.0,
    amplitude = {0.01, 0.01},
    frequency = {20.0, 20.0},
    speed     = {3.0, 2.5},
}

// =============================================================================
// Types & Handles
// =============================================================================

@(private)
Shader_Asset :: struct {
    shader:            rl.Shader,
    uniform_locations: map[string]i32,
    is_lighting:       bool,
    is_builtin:        bool,
}

Shader_Handle :: Handle(Shader_Asset)

Fog_Mode :: enum i32 {
    Disabled    = 0,
    Linear      = 1,
    Exponential = 2,
}

@(private = "file")
Engine_Lighting_State :: struct {
    sun_direction:  Vector3,
    sun_colour:     Colour,
    ambient_colour: Colour,
}

@(private = "file")
Engine_Fog_State :: struct {
    mode:           Fog_Mode,
    colour:         Colour,
    start_distance: f32,
    end_distance:   f32,
    density:        f32,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_shader_manager: struct {
    is_initialised: bool,
    registry:       Registry(Shader_Asset),
    lighting:       Engine_Lighting_State,
    fog:            Engine_Fog_State,
    is_active:      bool,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
SHADER_SUBSYSTEM :: Subsystem {
    label      = "Shaders",
    init       = shaders_init,
    register   = shaders_register,
    fixed_step = nil,
    step       = nil,
    shutdown   = shaders_shutdown,
}

@(private = "file")
shaders_init :: proc() -> bool {
    if _shader_manager.is_initialised {
        return true
    }

    registry_init(&_shader_manager.registry, shader_destroy)

    _shader_manager.lighting.sun_direction = linalg.normalize(Vector3{-0.6, -0.8, -0.4})
    _shader_manager.lighting.sun_colour = WHITE
    _shader_manager.lighting.ambient_colour = Colour{50, 50, 60, 255}

    register_embedded_shader(DEFAULT_LIGHTING_SHADER_RESOURCE_ID, DEFAULT_LIGHTING_SHADER, is_lighting = true, label = "3D lighting")
    register_embedded_shader(DEFAULT_BILLBOARD_UNLIT_SHADER_RESOURCE_ID, DEFAULT_BILLBOARD_UNLIT_SHADER, is_lighting = false, label = "unlit billboard")

    register_embedded_shader(SHADER_BLUR_RESOURCE_ID, BUILTIN_BLUR_SHADER, is_lighting = false, label = "blur")
    register_embedded_shader(SHADER_VIGNETTE_RESOURCE_ID, BUILTIN_VIGNETTE_SHADER, is_lighting = false, label = "vignette")
    register_embedded_shader(SHADER_COLOUR_GRADE_RESOURCE_ID, BUILTIN_COLOUR_GRADE_SHADER, is_lighting = false, label = "colour grade")
    register_embedded_shader(SHADER_CHROMATIC_ABERRATION_RESOURCE_ID, BUILTIN_CHROMATIC_ABERRATION_SHADER, is_lighting = false, label = "chromatic aberration")
    register_embedded_shader(SHADER_CRT_RESOURCE_ID, BUILTIN_CRT_SHADER, is_lighting = false, label = "CRT")
    register_embedded_shader(SHADER_PIXELATE_RESOURCE_ID, BUILTIN_PIXELATE_SHADER, is_lighting = false, label = "pixelate")
    register_embedded_shader(SHADER_FLASH_RESOURCE_ID, BUILTIN_FLASH_SHADER, is_lighting = false, label = "flash")
    register_embedded_shader(SHADER_OUTLINE_RESOURCE_ID, BUILTIN_OUTLINE_SHADER, is_lighting = false, label = "outline")
    register_embedded_shader(SHADER_WAVE_RESOURCE_ID, BUILTIN_WAVE_SHADER, is_lighting = false, label = "wave")

    _shader_manager.is_active = false
    _shader_manager.is_initialised = true

    return true
}

@(private = "file")
shaders_register :: proc() {
    register_asset_loader("shaders", DEFAULT_JSON_PIPELINE_FORMAT, shader_loader, "Shaders")
}

@(private = "file")
shaders_shutdown :: proc() {
    if !_shader_manager.is_initialised {
        return
    }

    registry_destroy(&_shader_manager.registry)
    _shader_manager.is_active = false
    _shader_manager.is_initialised = false
}

@(private = "file")
shader_destroy :: proc(shader_asset: ^Shader_Asset) {
    if shader_asset == nil {
        return
    }

    for uniform_name in shader_asset.uniform_locations {
        delete(uniform_name)
    }

    delete(shader_asset.uniform_locations)
    shader_asset.uniform_locations = nil

    if shader_asset.shader.id != 0 {
        rl.UnloadShader(shader_asset.shader)
        shader_asset.shader = {}
    }
}

// =============================================================================
// Public Handle Retrieval & Inspection
// =============================================================================

get_shader_handle :: #force_inline proc(resource_id: string) -> (Shader_Handle, bool) #optional_ok {
    return registry_get_handle(&_shader_manager.registry, resource_id)
}

shader_is_valid :: #force_inline proc(handle: Shader_Handle) -> bool {
    _, exists := registry_get(&_shader_manager.registry, handle)

    return exists
}

@(private)
shader_get_uniform_location :: proc(shader_asset: ^Shader_Asset, uniform_name: string) -> i32 {
    if location, exists := shader_asset.uniform_locations[uniform_name]; exists {
        return location
    }

    uniform_name_buffer: [128]u8
    cstring_uniform_name := buffer_write_cstring(&uniform_name_buffer, uniform_name)
    location := rl.GetShaderLocation(shader_asset.shader, cstring_uniform_name)

    shader_asset.uniform_locations[strings.clone(uniform_name)] = location

    return location
}

@(private)
shader_get_raylib_shader :: proc(handle: Shader_Handle) -> (raylib_shader: rl.Shader, exists: bool) {
    if shader_asset, found := registry_get(&_shader_manager.registry, handle); found {
        return shader_asset.shader, true
    }

    return {}, false
}

// =============================================================================
// Rendering Scopes
// =============================================================================

begin_shader :: proc(handle: Shader_Handle) {
    if shader_asset, exists := registry_get(&_shader_manager.registry, handle); exists {
        _shader_manager.is_active = true
        rl.BeginShaderMode(shader_asset.shader)
    }
}

end_shader :: proc() {
    if !_shader_manager.is_active {
        return
    }

    rl.EndShaderMode()
    _shader_manager.is_active = false
}

// =============================================================================
// Built-In Shader Configuration Helpers
// =============================================================================

shader_configure_blur :: proc(options: Blur_Options = DEFAULT_BLUR_OPTIONS, handle: Shader_Handle = {}) {
    target := resolve_builtin_shader_handle(handle, SHADER_BLUR_RESOURCE_ID)
    if !shader_is_valid(target) {
        return
    }

    direction := options.direction
    if direction.x == 0.0 && direction.y == 0.0 {
        direction = {1.0, 1.0}
    }

    shader_set_vector2(target, "resolution", resolve_shader_resolution(options.resolution))
    shader_set_vector2(target, "direction", direction)
    shader_set_float(target, "radius", max(0.0, options.radius))
}

shader_configure_vignette :: proc(options: Vignette_Options = DEFAULT_VIGNETTE_OPTIONS, handle: Shader_Handle = {}) {
    target := resolve_builtin_shader_handle(handle, SHADER_VIGNETTE_RESOURCE_ID)
    if !shader_is_valid(target) {
        return
    }

    shader_set_vector2(target, "resolution", resolve_shader_resolution(options.resolution))
    shader_set_colour(target, "vignetteColour", options.colour)
    shader_set_float(target, "radius", options.radius)
    shader_set_float(target, "softness", max(0.001, options.softness))
    shader_set_float(target, "intensity", clamp(options.intensity, 0.0, 1.0))
}

shader_configure_colour_grade :: proc(options: Colour_Grade_Options = DEFAULT_COLOUR_GRADE_OPTIONS, handle: Shader_Handle = {}) {
    target := resolve_builtin_shader_handle(handle, SHADER_COLOUR_GRADE_RESOURCE_ID)
    if !shader_is_valid(target) {
        return
    }

    shader_set_float(target, "brightness", clamp(options.brightness, -1.0, 1.0))
    shader_set_float(target, "contrast", max(0.0, options.contrast))
    shader_set_float(target, "saturation", max(0.0, options.saturation))
    shader_set_float(target, "greyscale", clamp(options.greyscale, 0.0, 1.0))
    shader_set_float(target, "sepia", clamp(options.sepia, 0.0, 1.0))
    shader_set_colour(target, "gradeTint", options.tint)
}

shader_configure_chromatic_aberration :: proc(options: Chromatic_Aberration_Options = DEFAULT_CHROMATIC_ABERRATION_OPTIONS, handle: Shader_Handle = {}) {
    target := resolve_builtin_shader_handle(handle, SHADER_CHROMATIC_ABERRATION_RESOURCE_ID)
    if !shader_is_valid(target) {
        return
    }

    shader_set_vector2(target, "resolution", resolve_shader_resolution(options.resolution))
    shader_set_float(target, "intensity", options.intensity)
    shader_set_float(target, "falloff", clamp(options.falloff, 0.0, 2.0))
}

shader_configure_crt :: proc(options: CRT_Options = DEFAULT_CRT_OPTIONS, handle: Shader_Handle = {}) {
    target := resolve_builtin_shader_handle(handle, SHADER_CRT_RESOURCE_ID)
    if !shader_is_valid(target) {
        return
    }

    shader_set_vector2(target, "resolution", resolve_shader_resolution(options.resolution))
    shader_set_float(target, "curvature", max(0.0, options.curvature))
    shader_set_float(target, "scanlineIntensity", clamp(options.scanline_intensity, 0.0, 1.0))
    shader_set_float(target, "aberration", max(0.0, options.aberration))
    shader_set_float(target, "vignetteIntensity", clamp(options.vignette_intensity, 0.0, 1.0))
}

shader_configure_pixelate :: proc(options: Pixelate_Options = DEFAULT_PIXELATE_OPTIONS, handle: Shader_Handle = {}) {
    target := resolve_builtin_shader_handle(handle, SHADER_PIXELATE_RESOURCE_ID)
    if !shader_is_valid(target) {
        return
    }

    shader_set_vector2(target, "resolution", resolve_shader_resolution(options.resolution))
    shader_set_float(target, "pixelSize", max(1.0, options.pixel_size))
}

shader_configure_flash :: proc(options: Flash_Options = DEFAULT_FLASH_OPTIONS, handle: Shader_Handle = {}) {
    target := resolve_builtin_shader_handle(handle, SHADER_FLASH_RESOURCE_ID)
    if !shader_is_valid(target) {
        return
    }

    shader_set_colour(target, "flashColour", options.colour)
    shader_set_float(target, "amount", clamp(options.amount, 0.0, 1.0))
}

shader_configure_outline :: proc(options: Outline_Options = DEFAULT_OUTLINE_OPTIONS, handle: Shader_Handle = {}) {
    target := resolve_builtin_shader_handle(handle, SHADER_OUTLINE_RESOURCE_ID)
    if !shader_is_valid(target) {
        return
    }

    shader_set_vector2(target, "resolution", resolve_shader_resolution(options.resolution))
    shader_set_colour(target, "outlineColour", options.colour)
    shader_set_float(target, "thickness", max(0.0, options.thickness))
    shader_set_float(target, "alphaThreshold", clamp(options.alpha_threshold, 0.0, 1.0))
}

shader_configure_wave :: proc(options: Wave_Options = DEFAULT_WAVE_OPTIONS, handle: Shader_Handle = {}) {
    target := resolve_builtin_shader_handle(handle, SHADER_WAVE_RESOURCE_ID)
    if !shader_is_valid(target) {
        return
    }

    effective_time := options.time >= 0.0 ? options.time : f32(get_time())
    shader_set_float(target, "time", effective_time)
    shader_set_vector2(target, "amplitude", options.amplitude)
    shader_set_vector2(target, "frequency", options.frequency)
    shader_set_vector2(target, "speed", options.speed)
}

// =============================================================================
// Uniform Setters
// =============================================================================

shader_set_float :: proc(handle: Shader_Handle, uniform_name: string, value: f32) {
    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        uniform_value := value
        rl.SetShaderValue(raylib_shader, location, &uniform_value, .FLOAT)
    }
}

shader_set_vector2 :: proc(handle: Shader_Handle, uniform_name: string, value: Vector2) {
    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        uniform_value := value
        rl.SetShaderValue(raylib_shader, location, &uniform_value, .VEC2)
    }
}

shader_set_vector3 :: proc(handle: Shader_Handle, uniform_name: string, value: Vector3) {
    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        uniform_value := value
        rl.SetShaderValue(raylib_shader, location, &uniform_value, .VEC3)
    }
}

shader_set_vector4 :: proc(handle: Shader_Handle, uniform_name: string, value: Vector4) {
    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        uniform_value := value
        rl.SetShaderValue(raylib_shader, location, &uniform_value, .VEC4)
    }
}

shader_set_colour :: proc(handle: Shader_Handle, uniform_name: string, colour: Colour) {
    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        normalised_colour := Vector4{f32(colour.r) / 255.0, f32(colour.g) / 255.0, f32(colour.b) / 255.0, f32(colour.a) / 255.0}
        rl.SetShaderValue(raylib_shader, location, &normalised_colour, .VEC4)
    }
}

shader_set_matrix :: proc(handle: Shader_Handle, uniform_name: string, value: Matrix) {
    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        rl.SetShaderValueMatrix(raylib_shader, location, value)
    }
}

shader_set_integer :: proc(handle: Shader_Handle, uniform_name: string, value: i32) {
    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        integer_value := value
        rl.SetShaderValue(raylib_shader, location, &integer_value, .INT)
    }
}

shader_set_texture :: proc(handle: Shader_Handle, uniform_name: string, texture_handle: Texture_Handle) {
    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        if raylib_texture, texture_found := texture_get_raylib_texture(texture_handle); texture_found {
            rl.SetShaderValueTexture(raylib_shader, location, raylib_texture)
        }
    }
}

shader_set_float_array :: proc(handle: Shader_Handle, uniform_name: string, values: []f32) {
    if len(values) == 0 {
        return
    }

    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        rl.SetShaderValueV(raylib_shader, location, raw_data(values), .FLOAT, i32(len(values)))
    }
}

shader_set_integer_array :: proc(handle: Shader_Handle, uniform_name: string, values: []i32) {
    if len(values) == 0 {
        return
    }

    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        rl.SetShaderValueV(raylib_shader, location, raw_data(values), .INT, i32(len(values)))
    }
}

shader_set_vector2_array :: proc(handle: Shader_Handle, uniform_name: string, values: []Vector2) {
    if len(values) == 0 {
        return
    }

    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        rl.SetShaderValueV(raylib_shader, location, raw_data(values), .VEC2, i32(len(values)))
    }
}

shader_set_vector3_array :: proc(handle: Shader_Handle, uniform_name: string, values: []Vector3) {
    if len(values) == 0 {
        return
    }

    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        rl.SetShaderValueV(raylib_shader, location, raw_data(values), .VEC3, i32(len(values)))
    }
}

shader_set_vector4_array :: proc(handle: Shader_Handle, uniform_name: string, values: []Vector4) {
    if len(values) == 0 {
        return
    }

    if raylib_shader, location, found := resolve_shader_uniform(handle, uniform_name); found {
        rl.SetShaderValueV(raylib_shader, location, raw_data(values), .VEC4, i32(len(values)))
    }
}

// =============================================================================
// Scene Lighting & Fog Management
// =============================================================================

update_lighting_shader :: proc(handle: Shader_Handle = {}, camera_handle: Camera_Handle = {}) {
    active_handle := handle.generation > 0 ? handle : (get_shader_handle(DEFAULT_LIGHTING_SHADER_RESOURCE_ID) or_else {})
    shader_asset, exists := registry_get(&_shader_manager.registry, active_handle)
    if !exists {
        return
    }

    camera_position := camera_get_position(camera_handle)
    view_position_location := shader_asset.shader.locs[rl.ShaderLocationIndex.VECTOR_VIEW]
    if view_position_location != -1 {
        rl.SetShaderValue(shader_asset.shader, view_position_location, &camera_position, .VEC3)
    }

    shader_set_vector3(active_handle, "sunDir", _shader_manager.lighting.sun_direction)
    shader_set_colour(active_handle, "sunColour", _shader_manager.lighting.sun_colour)
    shader_set_colour(active_handle, "ambient", _shader_manager.lighting.ambient_colour)

    shader_set_integer(active_handle, "fogMode", i32(_shader_manager.fog.mode))
    shader_set_colour(active_handle, "fogColour", _shader_manager.fog.colour)
    shader_set_float(active_handle, "fogStart", _shader_manager.fog.start_distance)
    shader_set_float(active_handle, "fogEnd", _shader_manager.fog.end_distance)
    shader_set_float(active_handle, "fogDensity", _shader_manager.fog.density)
}

set_sun_light :: proc(direction: Vector3, colour: Colour = WHITE) {
    _shader_manager.lighting.sun_direction = linalg.normalize(direction)
    _shader_manager.lighting.sun_colour = colour
}

set_ambient_light :: proc(colour: Colour) {
    _shader_manager.lighting.ambient_colour = colour
}

set_fog_linear :: proc(colour: Colour, start_distance, end_distance: f32) {
    _shader_manager.fog.mode = .Linear
    _shader_manager.fog.colour = colour
    _shader_manager.fog.start_distance = start_distance
    _shader_manager.fog.end_distance = end_distance
}

set_fog_exponential :: proc(colour: Colour, density: f32 = 0.03) {
    _shader_manager.fog.mode = .Exponential
    _shader_manager.fog.colour = colour
    _shader_manager.fog.density = density
}

disable_fog :: proc() {
    _shader_manager.fog.mode = .Disabled
}

// =============================================================================
// Pipeline Asset Loader
// =============================================================================

@(private = "file")
load_shader_stage_source :: proc(file: VFS_File, stage_path: string, stage_label: string, scratch_buffer: ^[512]u8) -> (source: cstring, ok: bool) {
    if len(stage_path) == 0 {
        return nil, true
    }

    resolved_path, path_found := vfs_resolve_file_id(file, stage_path, scratch_buffer, .Files)
    if !path_found {
        log.errorf("'%s' referenced missing %s shader '%s'", vfs_file_identifier(file), stage_label, resolved_path)
        return nil, false
    }

    code, read_success := vfs_read_text(resolved_path, .Files, context.temp_allocator)
    if !read_success {
        log.errorf("'%s' failed to read %s shader '%s'", vfs_file_identifier(file), stage_label, resolved_path)
        return nil, false
    }

    return strings.clone_to_cstring(code, context.temp_allocator), true
}

@(private = "file")
shader_loader :: proc(files: []VFS_File) {
    Shader_Stages_JSON :: struct {
        vertex:   string,
        fragment: string,
    }

    Shader_Manifest_JSON :: struct {
        name:        string,
        file:        string,
        stages:      Shader_Stages_JSON,
        is_lighting: bool,
    }

    scratch_buffer: [512]u8

    for file in files {
        metadata_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            log.errorf("Failed to read definition '%s'", vfs_file_identifier(file))

            continue
        }

        manifest: Shader_Manifest_JSON
        if !vfs_unmarshal_json(metadata_bytes, &manifest) {
            log.errorf("Unmarshal failed for '%s'", vfs_file_identifier(file))

            continue
        }

        raylib_shader: rl.Shader
        compile_success := false

        if len(manifest.stages.vertex) > 0 || len(manifest.stages.fragment) > 0 {
            cstring_vertex_source, vertex_ok := load_shader_stage_source(file, manifest.stages.vertex, "vertex", &scratch_buffer)
            cstring_fragment_source, fragment_ok := load_shader_stage_source(file, manifest.stages.fragment, "fragment", &scratch_buffer)

            if !vertex_ok || !fragment_ok || (cstring_vertex_source == nil && cstring_fragment_source == nil) {
                log.errorf("'%s' failed to read required vertex or fragment source", vfs_file_identifier(file))
                continue
            }

            raylib_shader = rl.LoadShaderFromMemory(cstring_vertex_source, cstring_fragment_source)
            compile_success = (raylib_shader.id != 0)

            if compile_success {
                remap_shader_attributes(&raylib_shader, manifest.is_lighting)
            }
        } else if len(manifest.file) > 0 {
            combined_path, path_found := vfs_resolve_file_id(file, manifest.file, &scratch_buffer, .Files)
            if !path_found {
                log.errorf("'%s' referenced missing GLSL file '%s'", vfs_file_identifier(file), combined_path)
                continue
            }

            combined_source, combined_read_success := vfs_read_text(combined_path, .Files, context.temp_allocator)
            if !combined_read_success {
                log.errorf("'%s' failed to read GLSL file '%s'", vfs_file_identifier(file), combined_path)
                continue
            }

            raylib_shader, compile_success = compile_combined_shader(combined_source, manifest.is_lighting)
        } else {
            log.errorf("'%s' must specify either 'file' or 'stages'", vfs_file_identifier(file))
            continue
        }

        if !compile_success {
            log.errorf("Failed to compile shader '%s'", vfs_file_identifier(file))
            continue
        }

        shader_identifier := vfs_build_asset_id(file, manifest.name, &scratch_buffer)
        shader_hash := register_resource_id(shader_identifier)
        asset := Shader_Asset {
            shader            = raylib_shader,
            uniform_locations = make(map[string]i32),
            is_lighting       = manifest.is_lighting,
            is_builtin        = false,
        }

        registry_register(&_shader_manager.registry, shader_hash, asset)
    }
}

// =============================================================================
// Multi-Stage GLSL Parsing & Compilation
// =============================================================================

@(private = "file")
Shader_Source_Line :: struct {
    line_number: int,
    text:        string,
}

@(private = "file")
parse_combined_shader :: proc(source: string, allocator := context.temp_allocator) -> (vertex_source: string, fragment_source: string, success: bool) {
    Shader_Stage :: enum {
        None,
        Vertex,
        Fragment,
    }

    vertex_lines := make([dynamic]Shader_Source_Line, allocator)
    fragment_lines := make([dynamic]Shader_Source_Line, allocator)

    shared_version_directive := ""
    current_stage := Shader_Stage.None

    source_iterator := source
    line_counter := 0

    for raw_line in strings.split_lines_iterator(&source_iterator) {
        line_counter += 1
        trimmed_line := strings.trim_space(raw_line)

        if strings.has_prefix(trimmed_line, "#version") && current_stage == .None {
            shared_version_directive = trimmed_line
            continue
        }

        if strings.has_prefix(trimmed_line, "#shader") {
            directive_target := strings.trim_space(trimmed_line[7:])
            if strings.equal_fold(directive_target, "vertex") || strings.equal_fold(directive_target, "vert") {
                current_stage = .Vertex
            } else if strings.equal_fold(directive_target, "fragment") || strings.equal_fold(directive_target, "frag") {
                current_stage = .Fragment
            }
            continue
        }

        switch current_stage {
        case .Vertex:
            append(&vertex_lines, Shader_Source_Line{line_number = line_counter, text = raw_line})

        case .Fragment:
            append(&fragment_lines, Shader_Source_Line{line_number = line_counter, text = raw_line})

        case .None:
        }
    }

    if len(vertex_lines) == 0 && len(fragment_lines) == 0 {
        return "", "", false
    }

    build_stage_source :: proc(lines: []Shader_Source_Line, fallback_version: string, allocator: mem.Allocator) -> string {
        if len(lines) == 0 {
            return ""
        }

        builder := strings.builder_make(allocator)
        version_line := fallback_version
        version_index := -1

        for line_item, index in lines {
            trimmed := strings.trim_space(line_item.text)
            if strings.has_prefix(trimmed, "#version") {
                version_line = trimmed
                version_index = index
                break
            }
        }

        if len(version_line) > 0 {
            strings.write_string(&builder, version_line)
            strings.write_byte(&builder, '\n')
        }

        first_code_line := 1
        if version_index != -1 && version_index + 1 < len(lines) {
            first_code_line = lines[version_index + 1].line_number
        } else if len(lines) > 0 {
            first_code_line = lines[0].line_number
        }

        fmt.sbprintf(&builder, "#line %d\n", first_code_line)

        for line_item, index in lines {
            if index == version_index {
                continue
            }
            strings.write_string(&builder, line_item.text)
            strings.write_byte(&builder, '\n')
        }

        return strings.to_string(builder)
    }

    vertex_source = build_stage_source(vertex_lines[:], shared_version_directive, allocator)
    fragment_source = build_stage_source(fragment_lines[:], shared_version_directive, allocator)

    return vertex_source, fragment_source, true
}

@(private = "file")
compile_combined_shader :: proc(source: string, is_lighting: bool = false) -> (shader: rl.Shader, success: bool) {
    vertex_source, fragment_source, parse_success := parse_combined_shader(source, context.temp_allocator)
    if !parse_success {
        log.error("Missing '#shader vertex' or '#shader fragment' directives")
        return {}, false
    }

    cstring_vertex_source := len(vertex_source) > 0 ? strings.clone_to_cstring(vertex_source, context.temp_allocator) : nil
    cstring_fragment_source := len(fragment_source) > 0 ? strings.clone_to_cstring(fragment_source, context.temp_allocator) : nil

    raylib_shader := rl.LoadShaderFromMemory(cstring_vertex_source, cstring_fragment_source)
    if raylib_shader.id == 0 {
        return {}, false
    }

    remap_shader_attributes(&raylib_shader, is_lighting)
    return raylib_shader, true
}

// =============================================================================
// Unregistration
// =============================================================================

unregister_shader_by_handle :: proc(handle: Shader_Handle) -> bool {
    if !_shader_manager.is_initialised {
        return false
    }

    shader_asset, exists := registry_get(&_shader_manager.registry, handle)
    if !exists {
        return false
    }

    if shader_asset.is_builtin {
        log.warn("Cannot unregister built-in engine shader")
        return false
    }

    return registry_remove(&_shader_manager.registry, handle)
}

unregister_shader_by_resource_id :: proc(resource_id: string) -> bool {
    if !_shader_manager.is_initialised {
        return false
    }

    handle, exists := get_shader_handle(resource_id)
    if !exists {
        return false
    }

    return unregister_shader_by_handle(handle)
}

unregister_shader :: proc {
    unregister_shader_by_handle,
    unregister_shader_by_resource_id,
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
resolve_builtin_shader_handle :: #force_inline proc(handle: Shader_Handle, resource_id: string) -> Shader_Handle {
    if handle.generation > 0 {
        return handle
    }

    return get_shader_handle(resource_id) or_else {}
}

@(private = "file")
resolve_shader_resolution :: #force_inline proc(requested: Vector2) -> Vector2 {
    if requested.x > 0.0 && requested.y > 0.0 {
        return requested
    }

    if canvas_is_rendering() {
        virtual_width, virtual_height := canvas_get_dimensions()
        if virtual_width > 0 && virtual_height > 0 {
            return Vector2{f32(virtual_width), f32(virtual_height)}
        }
    }

    render_width, render_height := get_window_render_size()
    return Vector2{max(render_width, 1.0), max(render_height, 1.0)}
}

@(private = "file")
resolve_shader_uniform :: #force_inline proc(handle: Shader_Handle, uniform_name: string) -> (raylib_shader: rl.Shader, location: i32, found: bool) {
    shader_asset, exists := registry_get(&_shader_manager.registry, handle)
    if !exists {
        return {}, -1, false
    }

    location = shader_get_uniform_location(shader_asset, uniform_name)
    if location == -1 {
        return {}, -1, false
    }

    return shader_asset.shader, location, true
}

@(private = "file")
register_embedded_shader :: proc(resource_id: string, source: string, is_lighting: bool, label: string) {
    raylib_shader, compile_success := compile_combined_shader(source, is_lighting = is_lighting)
    if !compile_success {
        log.errorf("Failed to compile default embedded %s shader", label)
        return
    }

    shader_asset := Shader_Asset {
        shader            = raylib_shader,
        uniform_locations = make(map[string]i32),
        is_lighting       = is_lighting,
        is_builtin        = true,
    }

    shader_hash := register_resource_id(resource_id)
    registry_register(&_shader_manager.registry, shader_hash, shader_asset)
}

@(private = "file")
remap_shader_attributes :: proc(shader: ^rl.Shader, is_lighting: bool) {
    vertex_colour_location := rl.GetShaderLocationAttrib(shader^, "vertexColour")
    if vertex_colour_location != -1 {
        shader.locs[rl.ShaderLocationIndex.VERTEX_COLOR] = vertex_colour_location
    }

    if is_lighting {
        shader.locs[rl.ShaderLocationIndex.VECTOR_VIEW] = rl.GetShaderLocation(shader^, "viewPos")
        shader.locs[rl.ShaderLocationIndex.MATRIX_MODEL] = rl.GetShaderLocation(shader^, "matModel")
        shader.locs[rl.ShaderLocationIndex.MATRIX_NORMAL] = rl.GetShaderLocation(shader^, "matNormal")
    }
}
