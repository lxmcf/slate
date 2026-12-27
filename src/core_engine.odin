package slate

import "core:strings"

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

@(private = "file")
_engine_manager: struct {
    application_name: string,
}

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
    JOBS_SUBSYSTEM,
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
engine_init :: proc(application_name: string, window_config: Window_Config) -> bool {
    trimmed_application_name := strings.trim_space(application_name)
    if !is_valid_application_name(trimmed_application_name) {
        log.errorf("Invalid application name '%s'; it must be non-empty and must not contain path separators or reserved characters", application_name)
        return false
    }

    _engine_manager.application_name = strings.clone(trimmed_application_name, context.allocator)

    resolved_window_config := window_config
    if len(resolved_window_config.title) == 0 {
        resolved_window_config.title = _engine_manager.application_name
    }

    init_window(resolved_window_config)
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

        delete(_engine_manager.application_name, context.allocator)
        _engine_manager.application_name = ""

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

    if len(_engine_manager.application_name) > 0 {
        delete(_engine_manager.application_name, context.allocator)
        _engine_manager.application_name = ""
    }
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


get_application_name :: #force_inline proc() -> string {
    return _engine_manager.application_name
}

// =============================================================================
// Execution Entry Point
// =============================================================================

run :: proc(application_name: string, callbacks: Callbacks = DEFAULT_CALLBACKS, window_config: Window_Config = DEFAULT_WINDOW_CONFIG) {
    if !engine_init(application_name, window_config) {
        return
    }
    defer engine_shutdown()

    subsystems_register()
    if callbacks.register != nil {
        callbacks.register()
    }

    engine_load_content()

    event_emit(EVENT_INIT)

    if callbacks.init != nil {
        callbacks.init()
    }

    fixed_accumulator: f32

    for !window_should_close() {
        delta_time := min(get_delta_time(), 0.25)
        fixed_accumulator += delta_time

        subsystems_pre_step(delta_time)
        events_emit_pre_step(delta_time)

        sub_steps := 0
        for fixed_accumulator >= FIXED_DELTA_TIME && sub_steps < MAXIMUM_SUB_STEPS {
            subsystems_fixed_step(FIXED_DELTA_TIME)
            events_emit_fixed_step(FIXED_DELTA_TIME)

            fixed_accumulator -= FIXED_DELTA_TIME
            sub_steps += 1
        }

        if sub_steps >= MAXIMUM_SUB_STEPS && fixed_accumulator >= FIXED_DELTA_TIME {
            fixed_accumulator = 0
        }

        subsystems_step(delta_time)
        events_emit_step(delta_time)

        events_emit_post_step(delta_time)
        subsystems_post_step(delta_time)

        alpha := clamp(fixed_accumulator / FIXED_DELTA_TIME, 0.0, 1.0)

        window_begin()

        events_emit_draw(delta_time, alpha)
        subsystems_draw(delta_time, alpha)

        events_emit_draw_gui()
        subsystems_draw_gui()

        window_end()
    }
}
