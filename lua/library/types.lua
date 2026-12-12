---@meta
---@diagnostic disable: duplicate-set-field, unused-local

-- =============================================================================
-- Core Math & Geometric Types
-- =============================================================================

---Two-dimensional vector.
---Can be specified as `{x = ..., y = ...}` or `{x, y}`.
---@class slate.Vector2
---@field [1]? number
---@field [2]? number
---@field x? number
---@field y? number

---Three-dimensional vector.
---Can be specified as `{x = ..., y = ..., z = ...}` or `{x, y, z}`.
---@class slate.Vector3
---@field [1]? number
---@field [2]? number
---@field [3]? number
---@field x? number
---@field y? number
---@field z? number

---Four-dimensional vector.
---Can be specified as `{x = ..., y = ..., z = ..., w = ...}` or `{x, y, z, w}`.
---@class slate.Vector4
---@field [1]? number
---@field [2]? number
---@field [3]? number
---@field [4]? number
---@field x? number
---@field y? number
---@field z? number
---@field w? number

---Two-dimensional bounding rectangle.
---Can be specified as `{x = ..., y = ..., width = ..., height = ...}`, `{x = ..., y = ..., w = ..., h = ...}`, or `{x, y, width, height}`.
---@class slate.Rectangle
---@field [1]? number
---@field [2]? number
---@field [3]? number
---@field [4]? number
---@field x? number
---@field y? number
---@field width? number
---@field height? number
---@field w? number
---@field h? number

---Four-channel colour table representation (0 to 255 per channel).
---@class slate.Colour_Table
---@field [1]? integer Red channel (0 - 255)
---@field [2]? integer Green channel (0 - 255)
---@field [3]? integer Blue channel (0 - 255)
---@field [4]? integer Alpha channel (0 - 255, default is 255)
---@field r? integer Red channel (0 - 255)
---@field g? integer Green channel (0 - 255)
---@field b? integer Blue channel (0 - 255)
---@field a? integer Alpha channel (0 - 255, default is 255)

---Colour representation as a packed `0xRRGGBBAA` integer (e.g. `0xFF0055FF`), table `{r, g, b, a}` / `{r=..., g=..., b=..., a=...}`, or hex/named colour string (e.g. `"#ff0055"`, `"cornflower_blue"`).
---@alias slate.Colour integer | slate.Colour_Table | string

---Three-dimensional ray with origin position and normalised direction.
---@class slate.Ray
---@field position slate.Vector3
---@field direction slate.Vector3

---Three-dimensional axis-aligned bounding box.
---@class slate.Bounding_Box
---@field minimum slate.Vector3
---@field maximum slate.Vector3

---Sprite animation clip information table.
---@class slate.Clip
---@field start_frame integer
---@field end_frame integer
---@field fps number
---@field loop boolean

---Nine-slice / three-slice border margin metadata for a sprite or texture.
---@class slate.NSlice_Info
---@field left integer
---@field top integer
---@field right integer
---@field bottom integer
---@field layout slate.NSlice_Layout | string | integer

---Module dependency descriptor containing an identifier and semantic version requirement.
---@class slate.Module_Dependency_Info
---@field id string The required module identifier.
---@field version string The semantic version requirement pattern (e.g. ">= 1.2.0").

---Metadata information for an indexed or loaded module.
---@class slate.Module_Info
---@field id string Unique module identifier namespace.
---@field display_name string Human-readable display title.
---@field author string Author or organisation credit.
---@field description string Summary or detailed module description.
---@field version string Semantic version string of the module.
---@field is_loaded boolean Whether the module is actively loaded and mounted.
---@field tags string[] Classification tags associated with this module.
---@field dependencies slate.Module_Dependency_Info[] Required hard dependencies.
---@field soft_dependencies slate.Module_Dependency_Info[] Optional soft dependencies.
---@field icon slate.Texture_Handle Handle to the module's loaded icon texture.

-- =============================================================================
-- Enumerations
-- =============================================================================

---Billboard camera-facing orientation mode.
---@enum slate.Billboard_Mode
slate.Billboard_Mode = {
    Spherical = 0,
    Cylindrical = 1,
}

---Camera projection mode.
---@enum slate.Camera_Projection
slate.Camera_Projection = {
    Perspective = 0,
    Orthographic = 1,
}

---Camera behaviour mode.
---@enum slate.Camera_Mode
slate.Camera_Mode = {
    Custom = 0,
    Free = 1,
    First_Person = 2,
    Orbital = 3,
}

---Canvas viewport scaling mode.
---@enum slate.Canvas_Scale_Mode
slate.Canvas_Scale_Mode = {
    Stretch = 0,
    Letterbox = 1,
    Integer_Scale = 2,
    Centre = 3,
}

---Canvas texture sampling filter.
---@enum slate.Canvas_Filter
slate.Canvas_Filter = {
    Point = 0,
    Bilinear = 1,
}

---Standalone texture sampling filter mode.
---@enum slate.Texture_Filter
slate.Texture_Filter = {
    Point = 0,
    Bilinear = 1,
    Trilinear = 2,
    Anisotropic_4x = 3,
    Anisotropic_8x = 4,
    Anisotropic_16x = 5,
}

---Standalone texture UV wrapping mode.
---@enum slate.Texture_Wrap
slate.Texture_Wrap = {
    Repeat = 0,
    Clamp = 1,
    Mirror_Repeat = 2,
    Mirror_Clamp = 3,
}

---Rendering blend mode.
---@enum slate.Blend_Mode
slate.Blend_Mode = {
    Alpha = 0,
    Additive = 1,
    Multiplied = 2,
    Add_Colours = 3,
    Subtract_Colours = 4,
    Alpha_Premultiply = 5,
    Custom = 6,
    Custom_Separate = 7,
}

---Depth fog rendering mode.
---@enum slate.Fog_Mode
slate.Fog_Mode = {
    Disabled = 0,
    Linear = 1,
    Exponential = 2,
}

---Nine-slice and three-slice patch layout mode.
---@enum slate.NSlice_Layout
slate.NSlice_Layout = {
    Nine_Slice = 0,
    Three_Slice_Vertical = 1,
    Three_Slice_Horizontal = 2,
}

---Model material texture/colour map slots.
---@alias slate.Material_Map
---| "albedo" | "diffuse"
---| "metalness" | "metallic"
---| "normal"
---| "roughness"
---| "occlusion" | "ao"
---| "emission" | "emissive"
---| "height"
---| integer

-- =============================================================================
-- Aliases
-- =============================================================================

---Accepted texture filter value (enum, string name, or integer).
---@alias slate.Texture_Filter_Value
---| slate.Texture_Filter
---| "point" | "nearest"
---| "bilinear" | "linear"
---| "trilinear"
---| "anisotropic" | "anisotropic_4x" | "anisotropic_8x" | "anisotropic_16x"
---| integer

---Accepted texture wrap value (enum, string name, or integer).
---@alias slate.Texture_Wrap_Value
---| slate.Texture_Wrap
---| "repeat" | "wrap"
---| "clamp"
---| "mirror_repeat"
---| "mirror_clamp"
---| integer

---Keyboard key identifiers.
---@alias slate.Key
---| "space" | "escape" | "esc" | "enter" | "return" | "tab" | "backspace" | "insert" | "delete" | "del"
---| "right" | "left" | "down" | "up" | "page_up" | "pageup" | "page_down" | "pagedown" | "home" | "end"
---| "caps_lock" | "capslock" | "scroll_lock" | "num_lock" | "numlock" | "print_screen" | "pause"
---| "f1" | "f2" | "f3" | "f4" | "f5" | "f6" | "f7" | "f8" | "f9" | "f10" | "f11" | "f12"
---| "shift" | "left_shift" | "lshift" | "right_shift" | "rshift"
---| "ctrl" | "control" | "left_control" | "lctrl" | "right_control" | "rctrl"
---| "alt" | "left_alt" | "lalt" | "right_alt" | "ralt"
---| "super" | "left_super" | "cmd" | "win" | "right_super" | "grave" | "tilde"
---| "kp_0" | "kp_1" | "kp_2" | "kp_3" | "kp_4" | "kp_5" | "kp_6" | "kp_7" | "kp_8" | "kp_9"
---| "numpad_0" | "numpad_1" | "numpad_2" | "numpad_3" | "numpad_4" | "numpad_5" | "numpad_6" | "numpad_7" | "numpad_8" | "numpad_9"
---| "kp_enter" | "numpad_enter"
---| string
---| integer

---Mouse button identifiers.
---@alias slate.MouseButton
---| "left" | "mouse_left" | "mouse1" | "m1"
---| "right" | "mouse_right" | "mouse2" | "m2"
---| "middle" | "mouse_middle" | "mouse3" | "m3"
---| "side" | "mouse4" | "m4"
---| "extra" | "mouse5" | "m5"
---| "forward" | "mouse6" | "m6"
---| "back" | "mouse7" | "m7"
---| string
---| integer

---Mouse cursor icon identifiers.
---@alias slate.Mouse_Cursor
---| "default"
---| "arrow"
---| "ibeam"
---| "crosshair"
---| "pointing_hand" | "hand"
---| "resize_ew" | "resize_ns" | "resize_nwse" | "resize_nesw" | "resize_all"
---| "not_allowed"
---| string
---| integer

---Gamepad button identifiers.
---@alias slate.Gamepad_Button
---| "dpad_up" | "left_face_up" | "dpad_right" | "left_face_right" | "dpad_down" | "left_face_down" | "dpad_left" | "left_face_left"
---| "y" | "triangle" | "right_face_up" | "b" | "circle" | "right_face_right" | "a" | "cross" | "right_face_down" | "x" | "square" | "right_face_left"
---| "lb" | "l1" | "left_shoulder" | "left_trigger_1" | "lt" | "l2" | "left_trigger_2"
---| "rb" | "r1" | "right_shoulder" | "right_trigger_1" | "rt" | "r2" | "right_trigger_2"
---| "select" | "back" | "middle_left" | "home" | "guide" | "middle" | "start" | "menu" | "middle_right"
---| "l3" | "left_thumb" | "r3" | "right_thumb"
---| string
---| integer

---Gamepad axis identifiers.
---@alias slate.Gamepad_Axis
---| "left_x" | "lx"
---| "left_y" | "ly"
---| "right_x" | "rx"
---| "right_y" | "ry"
---| "left_trigger" | "lt"
---| "right_trigger" | "rt"
---| string
---| integer

---Logging severity levels.
---@alias slate.LogLevel
---| "none"
---| "debug"
---| "info"
---| "mod"
---| "pass"
---| "warn"
---| "warning"
---| "error"
---| "fatal"
---| integer

---Font horizontal text alignment.
---@alias slate.Text_Alignment "left" | "centre" | "center" | "right" | integer
