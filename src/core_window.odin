package slate

import "log"
import rl "vendor:raylib"

// =============================================================================
// Constants
// =============================================================================

DEFAULT_WINDOW_CONFIG :: Window_Config {
    width      = 1280,
    height     = 800,
    title      = "Slate",
    target_fps = 0,
    icon_path  = "icon.png",
    flags      = {},
}

// =============================================================================
// Types
// =============================================================================

Window_Config :: struct {
    width:      int,
    height:     int,
    title:      string,
    target_fps: int,
    icon_path:  string,
    flags:      Window_Flags,
}

Window_Flag :: enum {
    VSync,
    Fullscreen,
    Resizable,
    Frameless,
    Hidden,
    Minimised,
    Maximised,
    Unfocused,
    Always_On_Top,
    Always_Run,
    Transparent,
    High_DPI,
    Mouse_Passthrough,
    Borderless,
    MSAA_4x,
}

Window_Flags :: bit_set[Window_Flag]

// =============================================================================
// State
// =============================================================================

@(private = "file")
_window_manager: struct {
    config:          Window_Config,
    should_close:    bool,
    delta_time:      f32,
    current_time:    f64,
    previous_width:  i32,
    previous_height: i32,
    is_focused:      bool,
}

// =============================================================================
// Lifecycle
// =============================================================================

@(private)
init_window :: proc(config: Window_Config = DEFAULT_WINDOW_CONFIG) {
    _window_manager.config = config

    rl.SetTraceLogLevel(.NONE)
    rl.SetConfigFlags(to_raylib_config_flags(config.flags))
    rl.InitWindow(i32(config.width), i32(config.height), "")
    rl.SetExitKey(.KEY_NULL)

    set_window_title(config.title)

    icon_image: rl.Image
    if len(config.icon_path) > 0 && platform_file_exists(config.icon_path) {
        icon_path_buffer: [512]u8
        icon_cstring_path := buffer_write_cstring(&icon_path_buffer, config.icon_path)
        icon_image = rl.LoadImage(icon_cstring_path)
    } else {
        log.warnf("Could not find icon '%s', using default", config.icon_path)
        icon_image = rl.GenImageChecked(64, 64, 32, 32, FUCHSIA, BLACK)
    }

    if rl.IsImageValid(icon_image) {
        rl.SetWindowIcon(icon_image)
        rl.UnloadImage(icon_image)
    }

    when ODIN_OS == .JS {
        // requestAnimationFrame paces frames; raylib's frame limiter would sleep
        rl.SetTargetFPS(0)
    } else when true {
    if config.target_fps > 0 {
        rl.SetTargetFPS(i32(config.target_fps))
    } else {
        monitor := rl.GetCurrentMonitor()
        refresh_rate := rl.GetMonitorRefreshRate(monitor)
        rl.SetTargetFPS(refresh_rate > 0 ? refresh_rate : 60)
    }
    }

    _window_manager.previous_width = rl.GetScreenWidth()
    _window_manager.previous_height = rl.GetScreenHeight()
    _window_manager.is_focused = rl.IsWindowFocused()
}

@(private)
window_destroy :: proc() {
    rl.CloseWindow()
}

// =============================================================================
// Frame Execution
// =============================================================================

window_should_close :: proc() -> bool {
    _window_manager.delta_time = rl.GetFrameTime()
    _window_manager.current_time = rl.GetTime()

    when ODIN_OS == .JS {
        // The browser owns the frame loop; raylib's web WindowShouldClose() would
        // try to emscripten_sleep (which needs ASYNCIFY).
        if _window_manager.should_close {
            return true
        }
    } else {
        if rl.WindowShouldClose() || _window_manager.should_close {
            return true
        }
    }

    current_width := rl.GetScreenWidth()
    current_height := rl.GetScreenHeight()
    if current_width != _window_manager.previous_width || current_height != _window_manager.previous_height {
        _window_manager.previous_width = current_width
        _window_manager.previous_height = current_height

        event_emit(EVENT_WINDOW_RESIZED, Vector2{f32(current_width), f32(current_height)})
    }

    currently_focused := rl.IsWindowFocused()
    if currently_focused != _window_manager.is_focused {
        _window_manager.is_focused = currently_focused

        event_emit(EVENT_WINDOW_FOCUSED, currently_focused)
    }

    return false
}

@(private)
window_begin :: proc(colour := CORNFLOWER_BLUE) {
    rl.BeginDrawing()
    rl.ClearBackground(colour)
}

@(private)
window_end :: proc() {
    rl.EndDrawing()
    free_all(context.temp_allocator)
}

// =============================================================================
// Window Manipulation
// =============================================================================

set_window_should_close :: proc(should_close := true) {
    _window_manager.should_close = should_close
}

maximise_window :: proc() {
    rl.MaximizeWindow()
}

minimise_window :: proc() {
    rl.MinimizeWindow()
}

set_window_size :: #force_inline proc(#any_int width, height: int) {
    rl.SetWindowSize(i32(width), i32(height))
}

get_window_size :: #force_inline proc() -> (width, height: f32) {
    return f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight())
}

get_window_width :: #force_inline proc() -> f32 {
    return f32(rl.GetScreenWidth())
}

get_window_height :: #force_inline proc() -> f32 {
    return f32(rl.GetScreenHeight())
}

set_window_position :: #force_inline proc(position: Vector2) {
    rl.SetWindowPosition(i32(position.x), i32(position.y))
}

get_window_position :: #force_inline proc() -> Vector2 {
    return rl.GetWindowPosition()
}

centre_window :: proc() {
    monitor := rl.GetCurrentMonitor()
    monitor_position := rl.GetMonitorPosition(monitor)
    monitor_width := f32(rl.GetMonitorWidth(monitor))
    monitor_height := f32(rl.GetMonitorHeight(monitor))

    window_width, window_height := get_window_size()

    // TODO: Move into 'platform'
    when ODIN_OS != .Darwin {
        framebuffer_scale := get_window_framebuffer_scale()
        window_width *= framebuffer_scale.x
        window_height *= framebuffer_scale.y
    }

    set_window_position(monitor_position + {(monitor_width - window_width) * 0.5, (monitor_height - window_height) * 0.5})
}

get_window_render_size :: #force_inline proc() -> (width, height: f32) {
    return f32(rl.GetRenderWidth()), f32(rl.GetRenderHeight())
}

get_window_render_width :: #force_inline proc() -> f32 {
    return f32(rl.GetRenderWidth())
}

get_window_render_height :: #force_inline proc() -> f32 {
    return f32(rl.GetRenderHeight())
}

get_window_logical_size :: proc() -> (width, height: f32) {
    screen_width, screen_height := get_window_size()
    content_scale := get_window_content_scale()

    logical_width := content_scale.x > 0.0 ? screen_width / content_scale.x : screen_width
    logical_height := content_scale.y > 0.0 ? screen_height / content_scale.y : screen_height

    return logical_width, logical_height
}

clear_window :: proc(colour: Colour = CORNFLOWER_BLUE) {
    rl.ClearBackground(colour)
}

// =============================================================================
// Window State & Display Modes
// =============================================================================

set_window_resizable :: proc(value: bool) {
    set_raylib_window_flag(.WINDOW_RESIZABLE, value)
}

is_window_resizable :: proc() -> bool {
    return rl.IsWindowState({.WINDOW_RESIZABLE})
}

set_window_borderless :: proc(value: bool) {
    set_raylib_window_flag(.BORDERLESS_WINDOWED_MODE, value)
}

is_window_borderless :: proc() -> bool {
    return rl.IsWindowState({.BORDERLESS_WINDOWED_MODE})
}

set_window_frameless :: proc(value: bool) {
    set_raylib_window_flag(.WINDOW_UNDECORATED, value)
}

is_window_frameless :: proc() -> bool {
    return rl.IsWindowState({.WINDOW_UNDECORATED})
}

set_window_always_on_top :: proc(value: bool) {
    set_raylib_window_flag(.WINDOW_TOPMOST, value)
}

is_window_always_on_top :: #force_inline proc() -> bool {
    return rl.IsWindowState({.WINDOW_TOPMOST})
}

set_window_vsync :: proc(value: bool) {
    set_raylib_window_flag(.VSYNC_HINT, value)
}

is_window_vsync :: proc() -> bool {
    return rl.IsWindowState({.VSYNC_HINT})
}

toggle_window_fullscreen :: proc() -> bool {
    rl.ToggleFullscreen()
    return rl.IsWindowFullscreen()
}

is_window_fullscreen :: #force_inline proc() -> bool {
    return rl.IsWindowFullscreen()
}

set_window_minimum_size :: #force_inline proc(#any_int width, height: int) {
    rl.SetWindowMinSize(i32(width), i32(height))
}

set_window_maximum_size :: #force_inline proc(#any_int width, height: int) {
    rl.SetWindowMaxSize(i32(width), i32(height))
}

is_window_high_dpi :: #force_inline proc() -> bool {
    return rl.IsWindowState({.WINDOW_HIGHDPI})
}

get_window_scale_dpi :: #force_inline proc() -> Vector2 {
    return rl.GetWindowScaleDPI()
}

set_window_title :: proc(title: string) {
    title_stack_buffer: [512]u8

    when ODIN_DEBUG {
        formatted_title := buffer_format_cstring(&title_stack_buffer, "%s | DEBUG", title)
        rl.SetWindowTitle(formatted_title)
    } else {
        formatted_title := buffer_write_cstring(&title_stack_buffer, title)
        rl.SetWindowTitle(formatted_title)
    }
}

get_window_native_handle :: #force_inline proc() -> rawptr {
    return rl.GetWindowHandle()
}

get_window_framebuffer_scale :: proc() -> Vector2 {
    screen_width, screen_height := get_window_size()
    render_width, render_height := get_window_render_size()

    if screen_width <= 0.0 || screen_height <= 0.0 {
        return {1.0, 1.0}
    }

    return Vector2{render_width / screen_width, render_height / screen_height}
}

get_window_content_scale :: proc() -> Vector2 {
    dpi_scale := get_window_scale_dpi()
    framebuffer_scale := get_window_framebuffer_scale()

    return Vector2{framebuffer_scale.x > 0.0 ? dpi_scale.x / framebuffer_scale.x : 1.0, framebuffer_scale.y > 0.0 ? dpi_scale.y / framebuffer_scale.y : 1.0}
}

// =============================================================================
// Timing & Metrics
// =============================================================================

set_target_fps :: #force_inline proc(#any_int frames_per_second: int) {
    when ODIN_OS != .JS {
        rl.SetTargetFPS(i32(frames_per_second))
    }
}

get_fps :: #force_inline proc() -> int {
    return int(rl.GetFPS())
}

get_delta_time :: #force_inline proc() -> f32 {
    return _window_manager.delta_time
}

get_time :: #force_inline proc() -> f64 {
    return _window_manager.current_time
}

// =============================================================================
// Private Helpers
// =============================================================================

@(private = "file")
set_raylib_window_flag :: #force_inline proc(flag: rl.ConfigFlag, enabled: bool) {
    if enabled {
        rl.SetWindowState({flag})
    } else {
        rl.ClearWindowState({flag})
    }
}

@(private = "file")
to_raylib_config_flags :: proc(flags: Window_Flags) -> rl.ConfigFlags {
    Flag_Mapping :: struct {
        engine_flag: Window_Flag,
        raylib_flag: rl.ConfigFlag,
    }

    FLAG_MAPPINGS :: [?]Flag_Mapping {
        {.VSync, .VSYNC_HINT},
        {.Fullscreen, .FULLSCREEN_MODE},
        {.Resizable, .WINDOW_RESIZABLE},
        {.Frameless, .WINDOW_UNDECORATED},
        {.Hidden, .WINDOW_HIDDEN},
        {.Minimised, .WINDOW_MINIMIZED},
        {.Maximised, .WINDOW_MAXIMIZED},
        {.Unfocused, .WINDOW_UNFOCUSED},
        {.Always_On_Top, .WINDOW_TOPMOST},
        {.Always_Run, .WINDOW_ALWAYS_RUN},
        {.Transparent, .WINDOW_TRANSPARENT},
        {.High_DPI, .WINDOW_HIGHDPI},
        {.Mouse_Passthrough, .WINDOW_MOUSE_PASSTHROUGH},
        {.Borderless, .BORDERLESS_WINDOWED_MODE},
        {.MSAA_4x, .MSAA_4X_HINT},
    }

    raylib_flags: rl.ConfigFlags
    for mapping in FLAG_MAPPINGS {
        if mapping.engine_flag in flags {
            raylib_flags += {mapping.raylib_flag}
        }
    }

    return raylib_flags
}
