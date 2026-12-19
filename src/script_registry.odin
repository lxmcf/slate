package slate

// =============================================================================
// Constants
// =============================================================================

DEFAULT_SCRIPT_MODULES :: Script_Modules{.All}

// =============================================================================
// Types
// =============================================================================

Script_Module :: enum {
    All,
    Log,
    Input,
    Sprite,
    Font,
    View,
    Camera,
    Audio,
    Storage,
    Json,
    Collision,
    Canvas,
    Tileset,
    Texture,
    Window,
    Locale,
    Draw,
    Model,
    Shader,
    Events,
    Billboard,
    VFS,
    Modules,
    Scene,
    Colour,
    Hash_Grid,
    Quadtree,
    Terminal,
}

Script_Modules :: bit_set[Script_Module]

@(private = "file")
Script_Module_Entry :: struct {
    module:   Script_Module,
    register: proc(),
}

// =============================================================================
// Selective Module Dispatch
// =============================================================================

@(private = "file")
SCRIPT_MODULE_ENTRIES := [?]Script_Module_Entry {
    {.Log, script_register_module_log},
    {.Input, script_register_module_input},
    {.Sprite, script_register_module_sprite},
    {.Font, script_register_module_font},
    {.View, script_register_module_view},
    {.Camera, script_register_module_camera},
    {.Collision, script_register_module_collision},
    {.Audio, script_register_module_audio},
    {.Storage, script_register_module_storage},
    {.Json, script_register_module_json},
    {.Canvas, script_register_module_canvas},
    {.Tileset, script_register_module_tileset},
    {.Texture, script_register_module_texture},
    {.Window, script_register_module_window},
    {.Locale, script_register_module_locale},
    {.Draw, script_register_module_draw},
    {.Model, script_register_module_model},
    {.Shader, script_register_module_shader},
    {.Events, script_register_module_events},
    {.Billboard, script_register_module_billboard},
    {.VFS, script_register_module_vfs},
    {.Modules, script_register_module_modules},
    {.Scene, script_register_module_scene},
    {.Colour, script_register_module_colour},
    {.Hash_Grid, script_register_module_hash_grid},
    {.Quadtree, script_register_module_quadtree},
    {.Terminal, script_register_module_terminal},
}

@(private)
script_register_enabled_modules :: proc() {
    enabled := script_get_enabled_modules()
    register_all := .All in enabled

    for entry in SCRIPT_MODULE_ENTRIES {
        if register_all || entry.module in enabled {
            entry.register()
        }
    }
}
