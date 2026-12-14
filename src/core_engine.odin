package slate

import "log"

// =============================================================================
// Constants & Configuration
// =============================================================================

@(private)
TICKS_PER_SECOND :: #config(TICKS_PER_SECOND, 60.0)

@(private)
MAXIMUM_SUB_STEPS :: #config(MAXIMUM_SUB_STEPS, 5)

@(private)
FIXED_DELTA_TIME :: 1.0 / TICKS_PER_SECOND

DEFAULT_CALLBACKS :: Callbacks{}

// =============================================================================
// Types
// =============================================================================

Callbacks :: struct {
    register: proc(),
    init:     proc(),
}

Engine_Callbacks :: Callbacks

@(private)
Subsystem :: struct {
    label:      string,
    init:       proc() -> bool,
    register:   proc(),
    pre_step:   proc(delta_time: f32),
    fixed_step: proc(delta_time: f32),
    step:       proc(delta_time: f32),
    post_step:  proc(delta_time: f32),
    draw:       proc(delta_time: f32, alpha: f32),
    draw_gui:   proc(),
    shutdown:   proc(),
}

// =============================================================================
// Subsystem Registry & Dispatch
// =============================================================================

@(private = "file")
ENGINE_SUBSYSTEMS := [?]Subsystem {
    INPUT_SUBSYSTEM,
    STORAGE_SUBSYSTEM,
    LOCALE_SUBSYSTEM,
    SPRITE_SUBSYSTEM,
    FONT_SUBSYSTEM,
    VIEW_SUBSYSTEM,
    CAMERA_SUBSYSTEM,
    AUDIO_SUBSYSTEM,
    CANVAS_SUBSYSTEM,
    TILESET_SUBSYSTEM,
    TEXTURE_SUBSYSTEM,
    SHADER_SUBSYSTEM,
    MODEL_SUBSYSTEM,
    SCRIPT_SUBSYSTEM,
    SCENE_SUBSYSTEM,
    TERMINAL_SUBSYSTEM,
}

@(private = "file")
subsystems_init :: proc() -> bool {
    for system, index in ENGINE_SUBSYSTEMS {
        if system.init != nil && !system.init() {
            log.errorf("Failed to initialise subsystem '%s'", system.label)

            for rollback_index := index - 1; rollback_index >= 0; rollback_index -= 1 {
                if ENGINE_SUBSYSTEMS[rollback_index].shutdown != nil {
                    ENGINE_SUBSYSTEMS[rollback_index].shutdown()
                }
            }

            return false
        }
    }

    return true
}

@(private = "file")
subsystems_register :: proc() {
    for system in ENGINE_SUBSYSTEMS {
        if system.register != nil {
            system.register()
        }
    }
}

@(private = "file")
subsystems_pre_step :: proc(delta_time: f32) {
    for system in ENGINE_SUBSYSTEMS {
        if system.pre_step != nil {
            system.pre_step(delta_time)
        }
    }
}

@(private = "file")
subsystems_step :: proc(delta_time: f32) {
    for system in ENGINE_SUBSYSTEMS {
        if system.step != nil {
            system.step(delta_time)
        }
    }
}

@(private = "file")
subsystems_post_step :: proc(delta_time: f32) {
    for system in ENGINE_SUBSYSTEMS {
        if system.post_step != nil {
            system.post_step(delta_time)
        }
    }
}

@(private = "file")
subsystems_fixed_step :: proc(delta_time: f32) {
    for system in ENGINE_SUBSYSTEMS {
        if system.fixed_step != nil {
            system.fixed_step(delta_time)
        }
    }
}

@(private = "file")
subsystems_draw :: proc(delta_time: f32, alpha: f32) {
    for system in ENGINE_SUBSYSTEMS {
        if system.draw != nil {
            system.draw(delta_time, alpha)
        }
    }
}

@(private = "file")
subsystems_draw_gui :: proc() {
    for system in ENGINE_SUBSYSTEMS {
        if system.draw_gui != nil {
            system.draw_gui()
        }
    }
}

@(private = "file")
subsystems_shutdown :: proc() {
    #reverse for system in ENGINE_SUBSYSTEMS {
        if system.shutdown != nil {
            system.shutdown()
        }
    }

    // Destroy terminal last so other subsystems can log cleanly during shutdown
    terminal_shutdown()
}

// =============================================================================
// Engine Lifecycle
// =============================================================================

@(private)
engine_init :: proc(window_config: Window_Config) -> bool {
    init_window(window_config)
    resource_id_init()
    events_init()
    vfs_init()
    pipeline_init()
    atlas_init()

    if !subsystems_init() {
        log.error("Failed to initialise core subsystems")
        atlas_shutdown()
        pipeline_shutdown()
        vfs_shutdown()
        events_shutdown()
        resource_id_shutdown()
        window_destroy()

        return false
    }

    return true
}

@(private)
engine_shutdown :: proc() {
    event_emit(EVENT_SHUTDOWN)
    modules_shutdown()
    subsystems_shutdown()
    atlas_shutdown()
    pipeline_shutdown()
    vfs_shutdown()
    events_shutdown()
    resource_id_shutdown()
    window_destroy()
}

// =============================================================================
// Content Ingestion
// =============================================================================

@(private)
engine_load_content :: proc() {
    modules_init()
    free_all(context.temp_allocator)

    pipeline_dispatch_domain(.Data)
    free_all(context.temp_allocator)

    pipeline_dispatch_domain(.Assets)

    atlas_bake()
    free_all(context.temp_allocator)

    pipeline_dispatch_domain(.Scripts)
    free_all(context.temp_allocator)

    run_module_scripts()
}

// =============================================================================
// Execution Entry Point
// =============================================================================

// The loop is split into start / frame / stop so platforms that cannot block
// (the web, where the browser owns the frame loop) can drive it themselves.

@(private = "file")
_run_state: struct {
    fixed_accumulator: f32,
    is_running:        bool,
}

engine_start :: proc(callbacks: Callbacks = DEFAULT_CALLBACKS, window_config: Window_Config = DEFAULT_WINDOW_CONFIG) -> bool {
    if !engine_init(window_config) {
        return false
    }

    subsystems_register()
    if callbacks.register != nil {
        callbacks.register()
    }

    engine_load_content()

    event_emit(EVENT_INIT)

    if callbacks.init != nil {
        callbacks.init()
    }

    _run_state.fixed_accumulator = 0
    _run_state.is_running = true
    return true
}

// Runs one frame. Returns false once the window wants to close.
engine_frame :: proc() -> bool {
    if !_run_state.is_running || window_should_close() {
        return false
    }

    delta_time := min(get_delta_time(), 0.25)
    _run_state.fixed_accumulator += delta_time

    subsystems_pre_step(delta_time)
    events_emit_pre_step(delta_time)

    sub_steps := 0
    for _run_state.fixed_accumulator >= FIXED_DELTA_TIME && sub_steps < MAXIMUM_SUB_STEPS {
        subsystems_fixed_step(FIXED_DELTA_TIME)
        events_emit_fixed_step(FIXED_DELTA_TIME)

        _run_state.fixed_accumulator -= FIXED_DELTA_TIME
        sub_steps += 1
    }

    if sub_steps >= MAXIMUM_SUB_STEPS && _run_state.fixed_accumulator >= FIXED_DELTA_TIME {
        _run_state.fixed_accumulator = 0
    }

    subsystems_step(delta_time)
    events_emit_step(delta_time)

    events_emit_post_step(delta_time)
    subsystems_post_step(delta_time)

    alpha := clamp(_run_state.fixed_accumulator / FIXED_DELTA_TIME, 0.0, 1.0)

    window_begin()

    events_emit_draw(delta_time, alpha)
    subsystems_draw(delta_time, alpha)

    events_emit_draw_gui()
    subsystems_draw_gui()

    window_end()
    return true
}

engine_stop :: proc() {
    if !_run_state.is_running {
        return
    }
    _run_state.is_running = false
    engine_shutdown()
}

run :: proc(callbacks: Callbacks = DEFAULT_CALLBACKS, window_config: Window_Config = DEFAULT_WINDOW_CONFIG) {
    if !engine_start(callbacks, window_config) {
        return
    }
    defer engine_stop()

    for engine_frame() {}
}
