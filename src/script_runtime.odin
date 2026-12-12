package slate

import "base:runtime"
import "core:fmt"
import "core:mem"
import "core:strconv"
import "core:strings"

import lua "vendor:lua/5.5"

import "debug"
_ :: debug

import "log"

// =============================================================================
// Constants & Configuration
// =============================================================================

@(private = "file")
MAX_CONSECUTIVE_SCRIPT_ERRORS :: #config(MAX_CONSECUTIVE_SCRIPT_ERRORS, 10)

@(private = "file")
CIRCUIT_BREAKER_COOLDOWN_SECONDS :: #config(CIRCUIT_BREAKER_COOLDOWN_SECONDS, 3.0)

// =============================================================================
// Types
// =============================================================================

Script_Reference :: distinct i32

SCRIPT_REFERENCE_NIL :: Script_Reference(0)

@(private = "file")
Lifecycle_Event_Flags :: struct {
    has_pre_step:         bool,
    has_fixed_step:       bool,
    has_step:             bool,
    has_post_step:        bool,
    has_draw:             bool,
    has_draw_gui:         bool,
    pre_step_reference:   Script_Reference,
    fixed_step_reference: Script_Reference,
    step_reference:       Script_Reference,
    post_step_reference:  Script_Reference,
    draw_reference:       Script_Reference,
    draw_gui_reference:   Script_Reference,
}

@(private = "file")
Script_Circuit_Breaker :: struct {
    error_count: int,
    cooldown:    f32,
}

@(private = "file")
Lua_Buffer_Reader_State :: struct {
    data:     [^]u8,
    size:     uint,
    consumed: bool,
}

// =============================================================================
// State
// =============================================================================

when ODIN_DEBUG {
    @(private = "file")
    _lua_tracked_allocator: debug.Tracked_Allocator
}

@(private = "file")
_script_manager: struct {
    is_initialised:            bool,
    lua_state:                 ^lua.State,
    allocator:                 mem.Allocator,
    lua_allocator:             mem.Allocator,
    mod_environments:          map[string]i32,
    enabled_modules:           Script_Modules,
    entry_points:              [dynamic]string,
    events_registry_reference: i32,
    registered_event_hashes:   map[Resource_Hash]bool,
    lifecycle_events:          Lifecycle_Event_Flags,

    // Error deduplication
    last_logged_error:         string,

    // Circuit breakers
    pre_step_breaker:          Script_Circuit_Breaker,
    fixed_breaker:             Script_Circuit_Breaker,
    step_breaker:              Script_Circuit_Breaker,
    post_step_breaker:         Script_Circuit_Breaker,
    draw_breaker:              Script_Circuit_Breaker,
    draw_gui_breaker:          Script_Circuit_Breaker,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
SCRIPT_SUBSYSTEM :: Subsystem {
    label      = "Scripting",
    init       = script_subsystem_init,
    register   = script_subsystem_register,
    pre_step   = nil,
    fixed_step = nil,
    step       = nil,
    post_step  = nil,
    draw       = nil,
    draw_gui   = nil,
    shutdown   = script_subsystem_shutdown,
}

@(private = "file")
script_subsystem_init :: proc() -> bool {
    return script_runtime_init()
}

@(private = "file")
script_subsystem_register :: proc() {
    register_script_loader("scripts", DEFAULT_SCRIPT_PIPELINE_FORMAT, script_loader, "Scripts")
}

@(private = "file")
script_subsystem_shutdown :: proc() {
    script_runtime_shutdown()
}

@(private)
script_runtime_init :: proc(allocator := context.allocator) -> bool {
    if _script_manager.is_initialised {
        return true
    }

    _script_manager.allocator = allocator
    _script_manager.entry_points = make([dynamic]string, allocator)
    _script_manager.mod_environments = make(map[string]i32, 16, allocator)
    _script_manager.registered_event_hashes = make(map[Resource_Hash]bool, 32, allocator)
    _script_manager.enabled_modules = DEFAULT_SCRIPT_MODULES
    _script_manager.lifecycle_events = {}

    // Back Lua state with a dedicated tracked allocator in debug mode, otherwise use the backing allocator directly
    when ODIN_DEBUG {
        _script_manager.lua_allocator = debug.tracking_allocator_init(&_lua_tracked_allocator, label = "Lua Runtime", backing_allocator = allocator, display_unit = .Kilobytes)
    } else {
        _script_manager.lua_allocator = allocator
    }

    L := lua.newstate(lua_custom_allocator, &_script_manager.lua_allocator, lua.L_makeseed(nil))
    if L == nil {
        log.error("Failed to create Lua state")
        return false
    }

    _script_manager.lua_state = L
    _script_manager.is_initialised = true

    lua.L_openlibs(L)

    // Sandboxing: disable filesystem and reflection APIs
    lua.pushnil(L)
    lua.setglobal(L, "io")

    lua.pushnil(L)
    lua.setglobal(L, "debug")

    lua.pushnil(L)
    lua.setglobal(L, "dofile")

    lua.pushnil(L)
    lua.setglobal(L, "loadfile")

    // Sandboxing: restrict package search paths
    lua.getglobal(L, "package")
    if lua.istable(L, -1) {
        lua.pushstring(L, "")
        lua.setfield(L, -2, "path")

        lua.pushstring(L, "")
        lua.setfield(L, -2, "cpath")

        lua.pushnil(L)
        lua.setfield(L, -2, "loadlib")

        lua.getfield(L, -1, "searchers")
        if lua.istable(L, -1) {
            lua.pushnil(L)
            lua.rawseti(L, -2, 4) // Remove all-in-one loader

            lua.pushnil(L)
            lua.rawseti(L, -2, 3) // Remove C loader

            lua.pushnil(L)
            lua.rawseti(L, -2, 2) // Remove host filesystem searcher

            lua.pushcfunction(L, slate_preload_searcher)
            lua.rawseti(L, -2, 1) // Replace searcher 1 with Slate VFS loader
        }
        lua.pop(L, 1)
    }
    lua.pop(L, 1)

    // Sandboxing: strip unsafe operating system procedures
    lua.getglobal(L, "os")
    if lua.istable(L, -1) {
        dangerous_operating_system_functions := [?]cstring{"execute", "remove", "rename", "exit", "tmpname", "getenv", "setlocale"}
        for function_name in dangerous_operating_system_functions {
            lua.pushnil(L)
            lua.setfield(L, -2, function_name)
        }
    }
    lua.pop(L, 1)

    // Standard print hook: route print(...) directly to the engine terminal & log
    lua.pushcfunction(L, proc "c" (L: ^lua.State) -> i32 {
        context = runtime.default_context()
        stack_buffer: [1024]u8
        terminal_log(lua_format_arguments_buffer(L, stack_buffer[:], context.temp_allocator))

        return 0
    })
    lua.setglobal(L, "print")

    // Sandboxing: text-only buffer loader with optional environment table
    lua.pushcfunction(L, proc "c" (L: ^lua.State) -> i32 {
        context = runtime.default_context()
        if lua.type(L, 1) != .STRING {
            lua.pushnil(L)
            lua.pushstring(L, "load() argument must be a string chunk")
            return 2
        }

        chunk_length: uint
        raw_chunk := lua.tolstring(L, 1, &chunk_length)
        chunk_name := lua.type(L, 2) == .STRING ? lua.tostring(L, 2) : "=(load)"

        if lua.type(L, 3) == .STRING {
            mode_string := lua_argument_string(L, 3)
            if !strings.contains(mode_string, "t") {
                lua.pushnil(L)
                lua.pushstring(L, "attempt to load a binary chunk (mode is 't')")
                return 2
            }
        }

        chunk_slice := (raw_chunk != nil && chunk_length > 0) ? (cast([^]u8)raw_chunk)[:chunk_length] : nil
        if lua_load_text_buffer(L, chunk_slice, chunk_name) != lua.OK {
            lua.pushnil(L)
            lua.insert(L, -2)
            return 2
        }

        if lua.gettop(L) >= 4 && !lua.isnoneornil(L, 4) {
            lua.pushvalue(L, 4)
            if lua.setupvalue(L, -2, 1) == nil {
                lua.pop(L, 1)
            }
        }

        return 1
    })
    lua.setglobal(L, "load")

    // Create master event registry table
    lua.newtable(L)
    _script_manager.events_registry_reference = lua.L_ref(L, lua.REGISTRYINDEX)

    return true
}

@(private)
script_runtime_shutdown :: proc() {
    if !_script_manager.is_initialised {
        return
    }

    if len(_script_manager.last_logged_error) > 0 {
        delete(_script_manager.last_logged_error, _script_manager.allocator)
        _script_manager.last_logged_error = ""
    }

    if _script_manager.mod_environments != nil {
        for namespace in _script_manager.mod_environments {
            delete(namespace, _script_manager.allocator)
        }
        delete(_script_manager.mod_environments)
        _script_manager.mod_environments = nil
    }

    if _script_manager.registered_event_hashes != nil {
        delete(_script_manager.registered_event_hashes)
        _script_manager.registered_event_hashes = nil
    }

    if _script_manager.lua_state != nil {
        lua.close(_script_manager.lua_state)
        _script_manager.lua_state = nil
    }

    // Inspect and unload Lua-specific memory statistics and leaks
    when ODIN_DEBUG {
        debug.tracking_allocator_destroy(&_lua_tracked_allocator, display_statistics = true)
    }

    script_shutdown_module_locale()
    script_shutdown_module_font()
    script_shutdown_module_model()
    script_shutdown_module_hash_grid()
    script_shutdown_module_quadtree()

    for entry in _script_manager.entry_points {
        delete(entry, _script_manager.allocator)
    }
    delete(_script_manager.entry_points)
    _script_manager.entry_points = nil

    _script_manager.lifecycle_events = {}
    _script_manager.events_registry_reference = lua.REFNIL
    _script_manager.is_initialised = false
}

// =============================================================================
// Public Module Configuration
// =============================================================================

script_set_enabled_modules :: proc(modules: Script_Modules) {
    _script_manager.enabled_modules = modules
}

script_enable_modules :: proc(modules: Script_Modules) {
    _script_manager.enabled_modules += modules
}

script_disable_modules :: proc(modules: Script_Modules) {
    _script_manager.enabled_modules -= modules
}

script_get_enabled_modules :: #force_inline proc() -> Script_Modules {
    return _script_manager.enabled_modules
}

// =============================================================================
// Public Module Registration & Metatables
// =============================================================================

script_register_module :: proc(lua_module: ^Lua_Module) {
    if !_script_manager.is_initialised || lua_module == nil {
        return
    }

    L := _script_manager.lua_state
    push_package_preload(L)

    lua.pushlightuserdata(L, lua_module)
    lua.pushcclosure(L, generic_module_loader, 1)
    lua.setfield(L, -2, lua_module.identifier)

    lua.pop(L, 2)
}

script_register_custom_module :: proc(identifier: cstring, loader: lua.CFunction) {
    if !_script_manager.is_initialised || loader == nil {
        return
    }

    L := _script_manager.lua_state
    push_package_preload(L)

    lua.pushcfunction(L, loader)
    lua.setfield(L, -2, identifier)

    lua.pop(L, 2)
}

script_register_source_module :: proc(module_name: string, source_code: string) {
    if !_script_manager.is_initialised {
        return
    }

    L := _script_manager.lua_state
    push_package_preload(L)

    scratch_buffer: [256]u8
    chunk_name := buffer_format_cstring(&scratch_buffer, "@%s", module_name)

    if lua_load_text_buffer(L, transmute([]u8)source_code, chunk_name) != lua.OK {
        error_message := lua.tostring(L, -1)
        log.errorf("Failed to compile module '%s': %s", module_name, error_message)
        lua.pop(L, 3)
        return
    }

    cstring_name := buffer_write_cstring(&scratch_buffer, module_name)
    lua.setfield(L, -2, cstring_name)
    lua.pop(L, 2)
}

script_register_handle_metatable :: proc(metatable_name: cstring, methods: []Lua_Function, gc_procedure: lua.CFunction = nil) {
    if !_script_manager.is_initialised {
        return
    }

    L := _script_manager.lua_state

    if lua.L_newmetatable(L, metatable_name) == 0 {
        lua.pop(L, 1)
        return
    }

    lua.pushvalue(L, -1)
    lua.setfield(L, -2, "__index")

    lua.pushcfunction(L, proc "c" (L: ^lua.State) -> i32 {
        context = runtime.default_context()
        first_handle := (^Lua_Handle_Payload)(lua.touserdata(L, 1))
        second_handle := (^Lua_Handle_Payload)(lua.touserdata(L, 2))
        is_equal := (first_handle != nil && second_handle != nil && first_handle.index == second_handle.index && first_handle.generation == second_handle.generation)

        lua.pushboolean(L, b32(is_equal))
        return 1
    })
    lua.setfield(L, -2, "__eq")

    lua.pushcfunction(L, proc "c" (L: ^lua.State) -> i32 {
        context = runtime.default_context()
        payload := (^Lua_Handle_Payload)(lua.touserdata(L, 1))

        type_buffer: [64]u8
        type_string := "slate.Handle"
        if lua.L_getmetafield(L, 1, "__name") != i32(lua.Type.NIL) {
            if lua.type(L, -1) == .STRING {
                type_string = buffer_write_string(&type_buffer, lua_argument_string(L, -1))
            }
            lua.pop(L, 1)
        }

        out_buffer: [128]u8
        if payload == nil {
            return lua_return_string(L, buffer_format_string(&out_buffer, "%s(nil)", type_string))
        }
        return lua_return_string(L, buffer_format_string(&out_buffer, "%s(index=%u, generation=%u)", type_string, payload.index, payload.generation))
    })
    lua.setfield(L, -2, "__tostring")

    if gc_procedure != nil {
        lua.pushcfunction(L, gc_procedure)
        lua.setfield(L, -2, "__gc")
    }

    for function_entry in methods {
        lua.pushcfunction(L, function_entry.procedure)
        lua.setfield(L, -2, function_entry.name)
    }

    lua.pop(L, 1)
}

// =============================================================================
// Generic Script References & Method Invocation
// =============================================================================

script_create_reference :: proc(L: ^lua.State, stack_index: i32) -> Script_Reference {
    if L == nil {
        return SCRIPT_REFERENCE_NIL
    }

    lua.pushvalue(L, stack_index)
    reference := lua.L_ref(L, lua.REGISTRYINDEX)

    return Script_Reference(reference)
}

script_destroy_reference :: proc(reference: ^Script_Reference) {
    if reference == nil || reference^ == SCRIPT_REFERENCE_NIL || _script_manager.lua_state == nil {
        return
    }

    lua.L_unref(_script_manager.lua_state, lua.REGISTRYINDEX, i32(reference^))
    reference^ = SCRIPT_REFERENCE_NIL
}

script_call_method_cstring :: proc(reference: Script_Reference, method_name: cstring, push_arguments: proc(L: ^lua.State, user_data: rawptr) -> i32 = nil, user_data: rawptr = nil, reset_render_on_error: bool = false) -> bool {
    if reference == SCRIPT_REFERENCE_NIL || _script_manager.lua_state == nil {
        return false
    }

    L := _script_manager.lua_state

    lua.rawgeti(L, lua.REGISTRYINDEX, lua.Integer(reference))
    if !lua.istable(L, -1) {
        lua.pop(L, 1)
        return false
    }

    lua.getfield(L, -1, method_name)

    if !lua.isfunction(L, -1) {
        lua.pop(L, 2)
        return false
    }

    lua.pushvalue(L, -2)

    argument_count: i32 = 1
    if push_arguments != nil {
        argument_count += push_arguments(L, user_data)
    }

    call_succeeded := invoke_protected_call(L, argument_count, reset_render_on_error)
    lua.pop(L, 1)

    return call_succeeded
}

script_call_reference :: proc(reference: Script_Reference, push_arguments: proc(L: ^lua.State, user_data: rawptr) -> i32 = nil, user_data: rawptr = nil) -> bool {
    if reference == SCRIPT_REFERENCE_NIL || _script_manager.lua_state == nil {
        return false
    }

    L := _script_manager.lua_state

    lua.rawgeti(L, lua.REGISTRYINDEX, lua.Integer(reference))
    if !lua.isfunction(L, -1) {
        lua.pop(L, 1)
        return false
    }

    argument_count: i32 = 0
    if push_arguments != nil {
        argument_count = push_arguments(L, user_data)
    }

    return invoke_protected_call(L, argument_count)
}

script_call_method :: proc(reference: Script_Reference, method_name: string, push_arguments: proc(L: ^lua.State, user_data: rawptr) -> i32 = nil, user_data: rawptr = nil) -> bool {
    method_buffer: [128]u8
    cstring_method_name := buffer_write_cstring(&method_buffer, method_name)

    return script_call_method_cstring(reference, cstring_method_name, push_arguments, user_data)
}

@(private)
script_push_reference :: proc(L: ^lua.State, reference: Script_Reference) -> bool {
    if L == nil || reference == SCRIPT_REFERENCE_NIL {
        return false
    }

    lua.rawgeti(L, lua.REGISTRYINDEX, lua.Integer(reference))
    return true
}

@(private)
script_pack_arguments :: proc(L: ^lua.State, start_index: i32) -> Script_Reference {
    if L == nil {
        return SCRIPT_REFERENCE_NIL
    }

    top_index := lua.gettop(L)
    if start_index > top_index {
        return SCRIPT_REFERENCE_NIL
    }

    argument_count := top_index - start_index + 1

    lua.newtable(L)
    table_index := lua.gettop(L)

    for offset: i32 = 0; offset < argument_count; offset += 1 {
        lua.pushvalue(L, start_index + offset)
        lua.rawseti(L, table_index, lua.Integer(offset + 1))
    }

    lua.pushinteger(L, lua.Integer(argument_count))
    lua.setfield(L, table_index, "n")

    reference := lua.L_ref(L, lua.REGISTRYINDEX)
    return Script_Reference(reference)
}

@(private)
script_pack_string_arguments :: proc(arguments: []string) -> Script_Reference {
    if len(arguments) == 0 || _script_manager.lua_state == nil {
        return SCRIPT_REFERENCE_NIL
    }

    L := _script_manager.lua_state
    lua.newtable(L)
    table_index := lua.gettop(L)

    for argument, index in arguments {
        if argument == "true" {
            lua.pushboolean(L, b32(true))
        } else if argument == "false" {
            lua.pushboolean(L, b32(false))
        } else if integer_value, is_integer := strconv.parse_int(argument); is_integer {
            lua.pushinteger(L, lua.Integer(integer_value))
        } else if float_value, is_float := strconv.parse_f64(argument); is_float {
            lua.pushnumber(L, lua.Number(float_value))
        } else {
            lua_push_string(L, argument)
        }

        lua.rawseti(L, table_index, lua.Integer(index + 1))
    }

    lua.pushinteger(L, lua.Integer(len(arguments)))
    lua.setfield(L, table_index, "n")

    return Script_Reference(lua.L_ref(L, lua.REGISTRYINDEX))
}

@(private)
script_push_packed_arguments :: proc(L: ^lua.State, arguments_reference: Script_Reference) -> i32 {
    if L == nil || arguments_reference == SCRIPT_REFERENCE_NIL {
        return 0
    }

    lua.rawgeti(L, lua.REGISTRYINDEX, lua.Integer(arguments_reference))
    if !lua.istable(L, -1) {
        lua.pop(L, 1)
        return 0
    }

    table_index := lua.gettop(L)
    lua.getfield(L, table_index, "n")
    argument_count := lua.isinteger(L, -1) ? i32(lua.tointeger(L, -1)) : i32(lua.rawlen(L, table_index))
    lua.pop(L, 1)

    if argument_count <= 0 {
        lua.pop(L, 1)
        return 0
    }

    if !bool(lua.checkstack(L, argument_count + 2)) {
        log.error("Lua stack overflow prevented while unpacking arguments")
        lua.pop(L, 1)
        return 0
    }

    for index: i32 = 1; index <= argument_count; index += 1 {
        lua.rawgeti(L, table_index, lua.Integer(index))
    }

    lua.remove(L, table_index)
    return argument_count
}

@(private)
script_inspect_scene_callbacks :: proc(L: ^lua.State, table_index: i32) -> Scene_Callback_Flags {
    Callback_Entry :: struct {
        name: cstring,
        flag: Scene_Callback_Flag,
    }

    CALLBACK_ENTRIES :: [?]Callback_Entry {
        {"on_enter", .On_Enter},
        {"on_exit", .On_Exit},
        {"on_pause", .On_Pause},
        {"on_resume", .On_Resume},
        {"on_fixed_step", .On_Fixed_Step},
        {"on_step", .On_Step},
        {"on_draw", .On_Draw},
        {"on_draw_gui", .On_Draw_Gui},
        {"destroy", .Destroy},
    }

    flags: Scene_Callback_Flags
    absolute_index := lua.absindex(L, table_index)

    for entry in CALLBACK_ENTRIES {
        lua.getfield(L, absolute_index, entry.name)
        if lua.isfunction(L, -1) {
            flags += {entry.flag}
        }
        lua.pop(L, 1)
    }

    return flags
}

@(private)
script_instantiate_scene_blueprint :: proc(
    blueprint_reference: Script_Reference,
    is_factory: bool,
    arguments_reference: Script_Reference,
) -> (
    instance_reference: Script_Reference,
    callback_flags: Scene_Callback_Flags,
    is_opaque_override: Maybe(bool),
    is_blocking_override: Maybe(bool),
    success: bool,
) {
    if blueprint_reference == SCRIPT_REFERENCE_NIL || _script_manager.lua_state == nil {
        return SCRIPT_REFERENCE_NIL, {}, nil, nil, false
    }

    L := _script_manager.lua_state
    stack_top_before := lua.gettop(L)
    defer lua.settop(L, stack_top_before)

    if is_factory {
        lua.pushcfunction(L, script_traceback_handler)
        error_handler_index := lua.gettop(L)

        lua.rawgeti(L, lua.REGISTRYINDEX, lua.Integer(blueprint_reference))
        if !lua.isfunction(L, -1) {
            log.error("Registered scene factory is no longer a valid Lua function")
            return SCRIPT_REFERENCE_NIL, {}, nil, nil, false
        }

        argument_count := script_push_packed_arguments(L, arguments_reference)

        if lua.pcall(L, argument_count, 1, error_handler_index) != i32(lua.OK) {
            raw_error := lua.tostring(L, -1)
            error_message := raw_error != nil ? string(raw_error) : "Scene factory execution error"
            script_log_error_once(error_message)
            return SCRIPT_REFERENCE_NIL, {}, nil, nil, false
        }

        if !lua.istable(L, -1) {
            log.error("Scene factory must return a table")
            return SCRIPT_REFERENCE_NIL, {}, nil, nil, false
        }
    } else {
        lua.rawgeti(L, lua.REGISTRYINDEX, lua.Integer(blueprint_reference))
        if !lua.istable(L, -1) {
            log.error("Registered scene blueprint is no longer a valid Lua table")
            return SCRIPT_REFERENCE_NIL, {}, nil, nil, false
        }

        blueprint_index := lua.gettop(L)

        // Create a fresh per-instance table inheriting from the prototype table
        lua.newtable(L)
        lua.newtable(L)
        lua.pushvalue(L, blueprint_index)
        lua.setfield(L, -2, "__index")
        lua.setmetatable(L, -2)
    }

    instance_index := lua.gettop(L)

    lua.getfield(L, instance_index, "is_opaque")
    if lua.type(L, -1) == .BOOLEAN {
        is_opaque_override = bool(lua.toboolean(L, -1))
    }
    lua.pop(L, 1)

    lua.getfield(L, instance_index, "is_blocking")
    if lua.type(L, -1) == .BOOLEAN {
        is_blocking_override = bool(lua.toboolean(L, -1))
    }
    lua.pop(L, 1)

    callback_flags = script_inspect_scene_callbacks(L, instance_index)
    instance_reference = script_create_reference(L, instance_index)

    return instance_reference, callback_flags, is_opaque_override, is_blocking_override, true
}

// =============================================================================
// Public Script Execution & Evaluation
// =============================================================================

script_is_ready :: proc() -> bool {
    return _script_manager.is_initialised && _script_manager.lua_state != nil
}

script_execute :: proc(code: string, chunk_name: string = "repl", allocator := context.temp_allocator) -> (error_message: string, success: bool) {
    if !script_is_ready() {
        return "Script runtime is not initialised.", false
    }

    L := _script_manager.lua_state
    cleaned_code := strings.trim_space(code)
    if len(cleaned_code) == 0 {
        return "", true
    }

    chunk_buffer: [128]u8
    chunk_name_cstring := buffer_format_cstring(&chunk_buffer, "[%s]", chunk_name)

    stack_top_before := lua.gettop(L)

    if lua_load_text_buffer(L, transmute([]u8)cleaned_code, chunk_name_cstring) != lua.OK {
        raw_error := lua.tostring(L, -1)
        raw_error_string := raw_error != nil ? string(raw_error) : "Syntax error"
        formatted_error := format_lua_error(raw_error_string, allocator)
        lua.settop(L, stack_top_before)
        return formatted_error, false
    }

    error_handler_index := lua.gettop(L)
    lua.pushcfunction(L, script_traceback_handler)
    lua.insert(L, error_handler_index)

    if lua.pcall(L, 0, lua.MULTRET, error_handler_index) != i32(lua.OK) {
        clean_error := lua.tostring(L, -1)
        cloned_error := strings.clone(clean_error != nil ? string(clean_error) : "Runtime error", allocator)
        lua.settop(L, stack_top_before)
        return cloned_error, false
    }

    lua.settop(L, stack_top_before)
    return "", true
}

script_eval :: proc(expression: string, allocator := context.temp_allocator) -> (output: string, success: bool) {
    if !script_is_ready() {
        return "Script runtime is not initialised.", false
    }

    L := _script_manager.lua_state
    cleaned_expression := strings.trim_space(expression)
    if len(cleaned_expression) == 0 {
        return "", true
    }

    evaluation_code := fmt.tprintf("return %s", cleaned_expression)
    chunk_name_cstring := cstring("[eval]")
    stack_top_before := lua.gettop(L)

    if lua_load_text_buffer(L, transmute([]u8)evaluation_code, chunk_name_cstring) != lua.OK {
        raw_error := lua.tostring(L, -1)
        raw_error_string := raw_error != nil ? string(raw_error) : "Syntax error"
        formatted_error := format_lua_error(raw_error_string, allocator)
        lua.settop(L, stack_top_before)
        return formatted_error, false
    }

    error_handler_index := lua.gettop(L)
    lua.pushcfunction(L, script_traceback_handler)
    lua.insert(L, error_handler_index)

    if lua.pcall(L, 0, lua.MULTRET, error_handler_index) != i32(lua.OK) {
        raw_error := lua.tostring(L, -1)
        clean_error := strings.clone(raw_error != nil ? string(raw_error) : "Evaluation error", allocator)
        lua.settop(L, stack_top_before)
        return clean_error, false
    }

    lua.remove(L, error_handler_index)

    results_count := lua.gettop(L) - stack_top_before
    if results_count <= 0 {
        lua.settop(L, stack_top_before)
        return "", true
    }

    builder := strings.builder_make(allocator)
    for index: i32 = 1; index <= results_count; index += 1 {
        absolute_index := stack_top_before + index
        string_length: uint
        cstring_result := lua.L_tostring(L, absolute_index, &string_length)

        if cstring_result != nil && string_length > 0 {
            strings.write_string(&builder, string((cast([^]u8)cstring_result)[:string_length]))
        }
        lua.pop(L, 1)

        if index < results_count {
            strings.write_byte(&builder, '\t')
        }
    }

    lua.settop(L, stack_top_before)
    return strings.to_string(builder), true
}

script_register_global_function :: proc(name: string, procedure: lua.CFunction) {
    if !script_is_ready() || procedure == nil {
        return
    }

    L := _script_manager.lua_state
    scratch_buffer: [128]u8
    cstring_name := buffer_write_cstring(&scratch_buffer, name)
    lua.register(L, cstring_name, procedure)
}

// =============================================================================
// Pipeline Ingestion & Module Execution
// =============================================================================

@(private = "file")
get_or_create_mod_environment :: proc(L: ^lua.State, namespace: string) -> i32 {
    if reference, exists := _script_manager.mod_environments[namespace]; exists {
        return reference
    }

    lua.newtable(L)
    lua.newtable(L)
    lua.pushglobaltable(L)
    lua.setfield(L, -2, "__index")
    lua.setmetatable(L, -2)

    reference := lua.L_ref(L, lua.REGISTRYINDEX)
    _script_manager.mod_environments[strings.clone(namespace, _script_manager.allocator)] = reference

    return reference
}

@(private = "file")
script_loader :: proc(files: []VFS_File) {
    L := _script_manager.lua_state
    if L == nil {
        return
    }

    push_package_preload(L)

    scratch_buffer: [512]u8
    code_buffer: [512]u8

    for file in files {
        raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            log.errorf("Failed to read script '%s'", vfs_file_identifier(file))
            continue
        }

        namespace := vfs_file_namespace(file)
        file_name := vfs_file_name(file)
        extension := vfs_file_extension(file)
        chunk_name := buffer_format_cstring(&scratch_buffer, "@%s/%s%s", namespace, file_name, extension)

        if lua_load_text_buffer(L, raw_bytes, chunk_name) != lua.OK {
            log.errorf("Compile error in '%s/%s%s': %s", namespace, file_name, extension, lua.tostring(L, -1))
            lua.pop(L, 1)
            continue
        }

        mod_environment_reference := get_or_create_mod_environment(L, namespace)
        lua.rawgeti(L, lua.REGISTRYINDEX, lua.Integer(mod_environment_reference))
        if lua.setupvalue(L, -2, 1) == nil {
            lua.pop(L, 1)
        }

        dotted_name, _ := strings.replace_all(file_name, "/", ".", context.temp_allocator)
        canonical_identifier := buffer_format_cstring(&scratch_buffer, "%s.%s", namespace, dotted_name)
        lua.setfield(L, -2, canonical_identifier)

        if file_name == "main" {
            entry_string := string(canonical_identifier)
            already_registered := false
            for existing_entry in _script_manager.entry_points {
                if existing_entry == entry_string {
                    already_registered = true
                    break
                }
            }

            if !already_registered {
                append(&_script_manager.entry_points, strings.clone(entry_string, _script_manager.allocator))
            }

            mod_root_identifier := buffer_write_cstring(&scratch_buffer, namespace)
            lua.getfield(L, -1, mod_root_identifier)
            root_already_registered := !lua.isnil(L, -1)
            lua.pop(L, 1)

            if root_already_registered {
                log.warnf("Skipping root require alias '%s' because a module with that name is already registered", namespace)
            } else {
                forwarding_code := buffer_format_string(&code_buffer, "return require('%s.main')", namespace)

                if lua_load_text_buffer(L, transmute([]u8)forwarding_code, mod_root_identifier) == lua.OK {
                    lua.setfield(L, -2, mod_root_identifier)
                } else {
                    lua.pop(L, 1)
                }
            }
        }
    }

    lua.pop(L, 2)
}

@(private)
run_module_scripts :: proc() {
    L := _script_manager.lua_state
    if L == nil {
        return
    }

    script_register_enabled_modules()

    run_entry_point :: proc(L: ^lua.State, entry_identifier: cstring) -> bool {
        push_package_preload(L)
        lua.getfield(L, -1, entry_identifier)
        has_entry := !lua.isnil(L, -1)
        lua.pop(L, 3)

        if !has_entry {
            log.errorf("Entry point '%s' not found in package.preload", entry_identifier)
            return false
        }

        log.infof("Executing entry point '%s'...", entry_identifier)

        lua.pushcfunction(L, script_traceback_handler)
        error_handler_index := lua.gettop(L)

        lua.getglobal(L, "require")
        lua.pushstring(L, entry_identifier)

        if lua.pcall(L, 1, 0, error_handler_index) != i32(lua.OK) {
            log.errorf("Runtime error executing entry point '%s': %s", entry_identifier, lua.tostring(L, -1))
            lua.pop(L, 1)
            lua.remove(L, error_handler_index)
            return false
        }

        lua.remove(L, error_handler_index)
        return true
    }

    scratch_buffer: [512]u8
    for entry in _script_manager.entry_points {
        entry_cstring := buffer_write_cstring(&scratch_buffer, entry)
        run_entry_point(L, entry_cstring)
    }
}

// =============================================================================
// Event Dispatch & Circuit Breakers
// =============================================================================

@(private = "file")
circuit_breaker_is_tripped :: proc(breaker: ^Script_Circuit_Breaker, delta_time: f32, event_name: string, log_on_resume: bool = false) -> bool {
    if breaker.cooldown <= 0.0 {
        return false
    }

    breaker.cooldown -= delta_time
    if log_on_resume && breaker.cooldown <= 0.0 {
        log.infof("Circuit breaker reset; resuming '%s' events.", event_name)
    }

    return true
}

@(private = "file")
circuit_breaker_record :: proc(breaker: ^Script_Circuit_Breaker, had_error: bool, event_name: string) {
    if had_error {
        breaker.error_count += 1
        if breaker.error_count >= MAX_CONSECUTIVE_SCRIPT_ERRORS {
            breaker.cooldown = CIRCUIT_BREAKER_COOLDOWN_SECONDS
            breaker.error_count = 0
            log.errorf("Circuit breaker tripped; '%s' paused for %.1f seconds.", event_name, CIRCUIT_BREAKER_COOLDOWN_SECONDS)
        }
    } else {
        breaker.error_count = 0
    }
}

@(private = "file")
push_f32_argument :: proc(L: ^lua.State, data: rawptr) -> i32 {
    value := (^f32)(data)^
    lua.pushnumber(L, lua.Number(value))
    return 1
}

@(private = "file")
dispatch_listeners_table_on_stack :: proc(
    L: ^lua.State,
    event_name: string,
    push_arguments: proc(L: ^lua.State, user_data: rawptr) -> i32,
    user_data: rawptr,
    expected_argument_count: i32,
    deduplicate_errors: bool,
    stack_items_to_pop: i32,
) -> (
    had_errors: bool,
) {
    listeners_table_index := lua.gettop(L)
    listener_count := int(lua.rawlen(L, listeners_table_index))
    if listener_count == 0 {
        lua.pop(L, stack_items_to_pop)
        return false
    }

    if !bool(lua.checkstack(L, i32(listener_count + int(expected_argument_count) + 8))) {
        action_verb := deduplicate_errors ? "dispatching" : "emitting"
        log.errorf("Lua stack overflow prevented while %s event '%s'", action_verb, event_name)
        lua.pop(L, stack_items_to_pop)
        return true
    }

    for index := 1; index <= listener_count; index += 1 {
        lua.rawgeti(L, listeners_table_index, lua.Integer(index))
    }

    error_handler_index := lua.gettop(L) + 1
    lua.pushcfunction(L, script_traceback_handler)

    any_errors := false

    for index := 0; index < listener_count; index += 1 {
        callback_stack_index := listeners_table_index + 1 + i32(index)

        if !lua.isfunction(L, callback_stack_index) {
            continue
        }

        lua.pushvalue(L, callback_stack_index)

        argument_count: i32 = 0
        if push_arguments != nil {
            argument_count = push_arguments(L, user_data)
        }

        if lua.pcall(L, argument_count, 0, error_handler_index) != i32(lua.OK) {
            any_errors = true
            raw_error_message := lua.tostring(L, -1)

            if deduplicate_errors {
                error_text := raw_error_message != nil ? string(raw_error_message) : "Event dispatch error"
                script_log_error_once(error_text)
            } else {
                error_text := raw_error_message != nil ? string(raw_error_message) : "Event execution error"
                log.errorf("Error in '%s' listener #%d:\n%s", event_name, index + 1, error_text)
            }

            lua.pop(L, 1)
        }
    }

    lua.remove(L, error_handler_index)
    lua.pop(L, i32(listener_count) + stack_items_to_pop)

    return any_errors
}

@(private)
normalise_script_event_name :: #force_inline proc(event_name: string, buffer: ^[$N]u8, fallback_allocator := context.temp_allocator) -> string {
    if len(event_name) == 0 {
        return ""
    }

    target_slice := len(event_name) <= N ? buffer[:len(event_name)] : make([]u8, len(event_name), fallback_allocator)
    ascii_to_lower_bytes(target_slice, event_name)

    return string(target_slice)
}

@(private)
script_dispatch_event_impl :: proc(L: ^lua.State, event_name: string, push_arguments: proc(L: ^lua.State, user_data: rawptr) -> i32 = nil, user_data: rawptr = nil, expected_argument_count: i32 = 0, deduplicate_errors: bool = true) -> (had_errors: bool) {
    if L == nil || _script_manager.events_registry_reference == lua.REFNIL || len(event_name) == 0 {
        return false
    }

    event_name_buffer: [128]u8
    normalised_event_name := normalise_script_event_name(event_name, &event_name_buffer)

    if !(resource_hash(normalised_event_name) in _script_manager.registered_event_hashes) {
        return false
    }

    script_push_events_table(L)
    lua_push_string(L, normalised_event_name)
    lua.rawget(L, -2)

    if !lua.istable(L, -1) {
        lua.pop(L, 2)
        return false
    }

    return dispatch_listeners_table_on_stack(L, normalised_event_name, push_arguments, user_data, expected_argument_count, deduplicate_errors, stack_items_to_pop = 2)
}

@(private)
script_dispatch_event_values :: proc(event_name: string, event_hash: Resource_Hash, arguments: []Event_Value) -> bool {
    L := _script_manager.lua_state
    if L == nil || _script_manager.events_registry_reference == lua.REFNIL || len(event_name) == 0 {
        return false
    }

    if !(event_hash in _script_manager.registered_event_hashes) {
        return false
    }

    event_name_buffer: [128]u8
    normalised_event_name := normalise_script_event_name(event_name, &event_name_buffer)

    expected_argument_count: i32 = 0
    for value in arguments {
        #partial switch _ in value {
        case Vector2:
            expected_argument_count += 2
        case Vector3:
            expected_argument_count += 3
        case:
            expected_argument_count += 1
        }
    }

    arguments_copy := arguments

    script_push_events_table(L)
    lua_push_string(L, normalised_event_name)
    lua.rawget(L, -2)

    if !lua.istable(L, -1) {
        lua.pop(L, 2)
        return false
    }

    return dispatch_listeners_table_on_stack(L, normalised_event_name, proc(L: ^lua.State, user_data: rawptr) -> i32 {
            values := (^[]Event_Value)(user_data)^
            pushed_count: i32 = 0

            for value in values {
                switch variant in value {
                case bool:
                    lua.pushboolean(L, b32(variant))
                    pushed_count += 1
                case int:
                    lua.pushinteger(L, lua.Integer(variant))
                    pushed_count += 1
                case f32:
                    lua.pushnumber(L, lua.Number(variant))
                    pushed_count += 1
                case f64:
                    lua.pushnumber(L, lua.Number(variant))
                    pushed_count += 1
                case string:
                    lua_push_string(L, variant)
                    pushed_count += 1
                case Vector2:
                    lua.pushnumber(L, lua.Number(variant.x))
                    lua.pushnumber(L, lua.Number(variant.y))
                    pushed_count += 2
                case Vector3:
                    lua.pushnumber(L, lua.Number(variant.x))
                    lua.pushnumber(L, lua.Number(variant.y))
                    lua.pushnumber(L, lua.Number(variant.z))
                    pushed_count += 3
                case any:
                    lua.pushnil(L)
                    pushed_count += 1
                }
            }

            return pushed_count
        }, &arguments_copy, expected_argument_count, deduplicate_errors = true, stack_items_to_pop = 2)
}

@(private = "file")
script_dispatch_event_by_reference :: #force_inline proc(listeners_reference: Script_Reference, event_name: string, push_arguments: proc(L: ^lua.State, user_data: rawptr) -> i32 = nil, user_data: rawptr = nil, expected_argument_count: i32 = 0) -> bool {
    L := _script_manager.lua_state
    if L == nil || listeners_reference == SCRIPT_REFERENCE_NIL {
        return false
    }

    lua.rawgeti(L, lua.REGISTRYINDEX, lua.Integer(listeners_reference))
    if !lua.istable(L, -1) {
        lua.pop(L, 1)
        return false
    }

    return dispatch_listeners_table_on_stack(L, event_name, push_arguments, user_data, expected_argument_count, deduplicate_errors = true, stack_items_to_pop = 1)
}

@(private)
script_dispatch_pre_step :: proc(delta_time: f32) {
    if !_script_manager.lifecycle_events.has_pre_step {
        return
    }

    if circuit_breaker_is_tripped(&_script_manager.pre_step_breaker, delta_time, EVENT_PRE_STEP) {
        return
    }

    delta_time_value := delta_time
    had_error := script_dispatch_event_by_reference(_script_manager.lifecycle_events.pre_step_reference, EVENT_PRE_STEP, push_f32_argument, &delta_time_value, expected_argument_count = 1)
    circuit_breaker_record(&_script_manager.pre_step_breaker, had_error, EVENT_PRE_STEP)
}

@(private)
script_dispatch_fixed_step :: proc(fixed_delta_time: f32) {
    if !_script_manager.lifecycle_events.has_fixed_step {
        return
    }

    if circuit_breaker_is_tripped(&_script_manager.fixed_breaker, fixed_delta_time, EVENT_FIXED_STEP, log_on_resume = true) {
        return
    }

    fixed_delta_time_value := fixed_delta_time
    had_error := script_dispatch_event_by_reference(_script_manager.lifecycle_events.fixed_step_reference, EVENT_FIXED_STEP, push_f32_argument, &fixed_delta_time_value, expected_argument_count = 1)
    circuit_breaker_record(&_script_manager.fixed_breaker, had_error, EVENT_FIXED_STEP)
}

@(private)
script_dispatch_step :: proc(delta_time: f32) {
    if !_script_manager.lifecycle_events.has_step {
        return
    }

    if circuit_breaker_is_tripped(&_script_manager.step_breaker, delta_time, EVENT_STEP) {
        return
    }

    delta_time_value := delta_time
    had_error := script_dispatch_event_by_reference(_script_manager.lifecycle_events.step_reference, EVENT_STEP, push_f32_argument, &delta_time_value, expected_argument_count = 1)
    circuit_breaker_record(&_script_manager.step_breaker, had_error, EVENT_STEP)
}

@(private)
script_dispatch_post_step :: proc(delta_time: f32) {
    if !_script_manager.lifecycle_events.has_post_step {
        return
    }

    if circuit_breaker_is_tripped(&_script_manager.post_step_breaker, delta_time, EVENT_POST_STEP) {
        return
    }

    delta_time_value := delta_time
    had_error := script_dispatch_event_by_reference(_script_manager.lifecycle_events.post_step_reference, EVENT_POST_STEP, push_f32_argument, &delta_time_value, expected_argument_count = 1)
    circuit_breaker_record(&_script_manager.post_step_breaker, had_error, EVENT_POST_STEP)
}

@(private)
script_dispatch_draw :: proc(delta_time: f32, alpha: f32) {
    if !_script_manager.lifecycle_events.has_draw {
        return
    }

    if circuit_breaker_is_tripped(&_script_manager.draw_breaker, delta_time, EVENT_DRAW) {
        return
    }

    Draw_Payload :: struct {
        delta_time: f32,
        alpha:      f32,
    }
    payload_data := Draw_Payload{delta_time, alpha}

    had_error := script_dispatch_event_by_reference(_script_manager.lifecycle_events.draw_reference, EVENT_DRAW, proc(L: ^lua.State, data: rawptr) -> i32 {
            payload_pointer := (^Draw_Payload)(data)
            lua.pushnumber(L, lua.Number(payload_pointer.delta_time))
            lua.pushnumber(L, lua.Number(payload_pointer.alpha))
            return 2
        }, &payload_data, expected_argument_count = 2)

    if had_error {
        reset_render_scopes()
    } else if _script_manager.pre_step_breaker.error_count == 0 &&
       _script_manager.fixed_breaker.error_count == 0 &&
       _script_manager.step_breaker.error_count == 0 &&
       _script_manager.post_step_breaker.error_count == 0 &&
       _script_manager.draw_gui_breaker.error_count == 0 &&
       len(_script_manager.last_logged_error) > 0 {
        delete(_script_manager.last_logged_error, _script_manager.allocator)
        _script_manager.last_logged_error = ""
    }

    circuit_breaker_record(&_script_manager.draw_breaker, had_error, EVENT_DRAW)
}

@(private)
script_dispatch_draw_gui :: proc() {
    if !_script_manager.lifecycle_events.has_draw_gui {
        return
    }

    if circuit_breaker_is_tripped(&_script_manager.draw_gui_breaker, get_delta_time(), EVENT_DRAW_GUI) {
        return
    }

    had_error := script_dispatch_event_by_reference(_script_manager.lifecycle_events.draw_gui_reference, EVENT_DRAW_GUI)
    if had_error {
        reset_render_scopes()
    }

    circuit_breaker_record(&_script_manager.draw_gui_breaker, had_error, EVENT_DRAW_GUI)
}

// =============================================================================
// Private Loaders & Error Formatters
// =============================================================================

@(private = "file")
push_package_preload :: #force_inline proc(L: ^lua.State) {
    lua.getglobal(L, "package")
    lua.getfield(L, -1, "preload")
}

@(private = "file")
invoke_protected_call :: proc(L: ^lua.State, argument_count: i32, reset_render_on_error: bool = false) -> bool {
    error_handler_index := lua.gettop(L) - argument_count
    lua.pushcfunction(L, script_traceback_handler)
    lua.insert(L, error_handler_index)

    call_succeeded := true
    if lua.pcall(L, argument_count, 0, error_handler_index) != i32(lua.OK) {
        call_succeeded = false
        raw_error := lua.tostring(L, -1)
        error_message := raw_error != nil ? string(raw_error) : "Script execution error"
        script_log_error_once(error_message)
        lua.pop(L, 1)

        if reset_render_on_error {
            reset_render_scopes()
        }
    }

    lua.remove(L, error_handler_index)
    return call_succeeded
}

@(private = "file")
lua_buffer_reader :: proc "c" (L: ^lua.State, user_data: rawptr, size: ^uint) -> cstring {
    reader_state := (^Lua_Buffer_Reader_State)(user_data)
    if reader_state.consumed || reader_state.size == 0 || reader_state.data == nil {
        size^ = 0
        return nil
    }

    reader_state.consumed = true
    size^ = reader_state.size

    return cstring(reader_state.data)
}

@(private = "file")
lua_load_text_buffer :: proc(L: ^lua.State, data: []u8, chunk_name: cstring) -> lua.Status {
    reader_state := Lua_Buffer_Reader_State {
        data     = raw_data(data),
        size     = uint(len(data)),
        consumed = false,
    }

    return lua.load(L, lua_buffer_reader, &reader_state, chunk_name, "t")
}

@(private = "file")
slate_preload_searcher :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    module_name := lua.L_checkstring(L, 1)

    push_package_preload(L)

    // 1. Fast path: exact match lookup
    lua.getfield(L, -1, module_name)
    if !lua.isnil(L, -1) {
        lua.remove(L, -2)
        lua.remove(L, -2)
        lua.pushstring(L, module_name)

        return 2
    }
    lua.pop(L, 1)

    // 2. Case-insensitive fallback across package.preload keys
    module_name_string := string(module_name)
    lua.pushnil(L)
    for lua.next(L, -2) != 0 {
        if lua.type(L, -2) == .STRING {
            key_name := lua.tostring(L, -2)
            if key_name != nil && strings.equal_fold(string(key_name), module_name_string) {
                lua.remove(L, -3) // Remove preload
                lua.remove(L, -3) // Remove package
                lua.insert(L, -2) // Order as (loader, canonical_key)

                return 2
            }
        }
        lua.pop(L, 1)
    }

    lua.pop(L, 2)

    lua.pushstring(L, "not registered in VFS or Slate modules")

    return 1
}

@(private = "file")
format_lua_error :: proc(raw_error: string, allocator := context.temp_allocator) -> string {
    trimmed_error := strings.trim_space(raw_error)
    if len(trimmed_error) == 0 {
        return "unknown error"
    }

    source := ""
    line := ""
    message := trimmed_error

    for index := 0; index < len(trimmed_error) - 2; index += 1 {
        if trimmed_error[index] == ':' {
            scan := index + 1
            for scan < len(trimmed_error) && trimmed_error[scan] >= '0' && trimmed_error[scan] <= '9' {
                scan += 1
            }
            if scan > index + 1 && scan < len(trimmed_error) && trimmed_error[scan] == ':' {
                source = strings.trim_space(trimmed_error[:index])
                line = trimmed_error[index + 1:scan]
                message = strings.trim_space(trimmed_error[scan + 1:])
                break
            }
        }
    }

    if strings.has_prefix(source, "[string \"") || source == "[string]" {
        source = "repl"
    } else if strings.has_prefix(source, "[") && strings.ends_with(source, "]") {
        source = source[1:len(source) - 1]
    } else if strings.has_prefix(source, "@") {
        source = source[1:]
    }

    if start_quote := strings.index(message, "module '"); start_quote != -1 {
        remainder := message[start_quote + 8:]
        if end_quote := strings.index_byte(remainder, '\''); end_quote != -1 {
            module_name := remainder[:end_quote]
            message = fmt.tprintf("module '%s' not found", module_name)
        }
    } else if newline_index := strings.index_byte(message, '\n'); newline_index != -1 {
        message = strings.trim_space(message[:newline_index])
    }

    builder := strings.builder_make(allocator)

    if len(source) > 0 {
        strings.write_string(&builder, source)
        if len(line) > 0 {
            strings.write_byte(&builder, ':')
            strings.write_string(&builder, line)
        }
        strings.write_string(&builder, ": ")
    }

    strings.write_string(&builder, message)

    return strings.to_string(builder)
}

// =============================================================================
// Package-Private Event Helpers
// =============================================================================

@(private)
script_push_events_table :: #force_inline proc(L: ^lua.State) {
    lua.rawgeti(L, lua.REGISTRYINDEX, lua.Integer(_script_manager.events_registry_reference))
}

@(private = "file")
clear_lifecycle_event_references :: proc(L: ^lua.State) {
    references := [?]^Script_Reference {
        &_script_manager.lifecycle_events.pre_step_reference,
        &_script_manager.lifecycle_events.fixed_step_reference,
        &_script_manager.lifecycle_events.step_reference,
        &_script_manager.lifecycle_events.post_step_reference,
        &_script_manager.lifecycle_events.draw_reference,
        &_script_manager.lifecycle_events.draw_gui_reference,
    }

    for reference in references {
        if reference^ != SCRIPT_REFERENCE_NIL && L != nil {
            lua.L_unref(L, lua.REGISTRYINDEX, i32(reference^))
        }
        reference^ = SCRIPT_REFERENCE_NIL
    }
}

@(private)
script_refresh_lifecycle_event_flags :: proc(L: ^lua.State) {
    clear_lifecycle_event_references(L)
    clear(&_script_manager.registered_event_hashes)

    if _script_manager.events_registry_reference == lua.REFNIL {
        _script_manager.lifecycle_events = {}
        return
    }

    acquire_listener_reference :: proc(L: ^lua.State, table_index: i32, event_name: cstring) -> (reference: Script_Reference, has_listeners: bool) {
        lua.getfield(L, table_index, event_name)
        if lua.istable(L, -1) && lua.rawlen(L, -1) > 0 {
            reference = Script_Reference(lua.L_ref(L, lua.REGISTRYINDEX))
            return reference, true
        }

        lua.pop(L, 1)
        return SCRIPT_REFERENCE_NIL, false
    }

    script_push_events_table(L)
    table_index := lua.gettop(L)

    lua.pushnil(L)
    for lua.next(L, table_index) != 0 {
        if lua.type(L, -2) == .STRING && lua.istable(L, -1) && lua.rawlen(L, -1) > 0 {
            event_key := lua_argument_string(L, -2)
            _script_manager.registered_event_hashes[resource_hash(event_key)] = true
        }
        lua.pop(L, 1)
    }

    pre_step_reference, has_pre_step := acquire_listener_reference(L, table_index, EVENT_PRE_STEP)
    fixed_step_reference, has_fixed_step := acquire_listener_reference(L, table_index, EVENT_FIXED_STEP)
    step_reference, has_step := acquire_listener_reference(L, table_index, EVENT_STEP)
    post_step_reference, has_post_step := acquire_listener_reference(L, table_index, EVENT_POST_STEP)
    draw_reference, has_draw := acquire_listener_reference(L, table_index, EVENT_DRAW)
    draw_gui_reference, has_draw_gui := acquire_listener_reference(L, table_index, EVENT_DRAW_GUI)

    _script_manager.lifecycle_events = Lifecycle_Event_Flags {
        has_pre_step         = has_pre_step,
        has_fixed_step       = has_fixed_step,
        has_step             = has_step,
        has_post_step        = has_post_step,
        has_draw             = has_draw,
        has_draw_gui         = has_draw_gui,
        pre_step_reference   = pre_step_reference,
        fixed_step_reference = fixed_step_reference,
        step_reference       = step_reference,
        post_step_reference  = post_step_reference,
        draw_reference       = draw_reference,
        draw_gui_reference   = draw_gui_reference,
    }

    lua.pop(L, 1)
}

@(private)
script_traceback_handler :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    raw_error_cstring := lua.tostring(L, 1)
    raw_error := raw_error_cstring != nil ? string(raw_error_cstring) : "(non-string error)"

    clean_message := format_lua_error(raw_error, context.temp_allocator)
    lua_push_string(L, clean_message)

    return 1
}

@(private)
reset_render_scopes :: proc() {
    texture_batch_end()
    end_view()
    end_camera()
    end_canvas()
    end_shader()
    reset_scissor_stack()
    reset_blend_mode_stack()
}

@(private)
script_reset_events_table :: proc(L: ^lua.State) {
    clear_lifecycle_event_references(L)
    clear(&_script_manager.registered_event_hashes)

    if _script_manager.events_registry_reference != lua.REFNIL {
        lua.L_unref(L, lua.REGISTRYINDEX, _script_manager.events_registry_reference)
    }

    lua.newtable(L)
    _script_manager.events_registry_reference = lua.L_ref(L, lua.REGISTRYINDEX)
    _script_manager.lifecycle_events = {}
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private)
script_log_error_once :: proc(error_message: string) {
    if strings.equal_fold(error_message, _script_manager.last_logged_error) {
        return
    }

    delete(_script_manager.last_logged_error, _script_manager.allocator)
    _script_manager.last_logged_error = strings.clone(error_message, _script_manager.allocator)

    log.error(error_message)
}

@(private = "file")
generic_module_loader :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    module_pointer := (^Lua_Module)(lua.touserdata(L, lua.REGISTRYINDEX - 1))
    if module_pointer == nil {
        return 0
    }

    lua.newtable(L)
    for function_entry in module_pointer.functions {
        lua.pushcfunction(L, function_entry.procedure)
        lua.setfield(L, -2, function_entry.name)
    }

    return 1
}

@(private = "file")
lua_custom_allocator :: proc "c" (user_data: rawptr, pointer: rawptr, old_size, new_size: uint) -> rawptr {
    context = runtime.default_context()
    target_allocator := (^mem.Allocator)(user_data)^

    if new_size == 0 {
        if pointer != nil {
            mem.free_with_size(pointer, int(old_size), target_allocator)
        }
        return nil
    }

    if pointer == nil {
        allocated_memory, allocation_error := mem.alloc(int(new_size), alignment = mem.DEFAULT_ALIGNMENT, allocator = target_allocator)
        if allocation_error != nil {
            return nil
        }
        return allocated_memory
    }

    resized_memory, resize_error := mem.resize(pointer, int(old_size), int(new_size), alignment = mem.DEFAULT_ALIGNMENT, allocator = target_allocator)
    if resize_error != nil {
        return nil
    }
    return resized_memory
}
