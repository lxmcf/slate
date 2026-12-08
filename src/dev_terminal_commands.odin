package slate

import "core:slice"
import "core:strconv"
import "core:strings"

// =============================================================================
// Default Command & Alias Registration
// =============================================================================

@(private)
register_default_commands :: proc() {
    terminal_register_command("help", command_help, "Print available commands or detailed usage for a command", "help [command|alias]")
    terminal_register_command("alias", command_alias, "Create, inspect, or remove command aliases", "alias <list|set|remove|clear|help> [...]")
    terminal_register_command("terminal", command_terminal, "Inspect and configure the developer terminal", "terminal <info|clear|scale|panel|theme|close|help> [...]")
    terminal_register_command("log", command_log, "Configure terminal logging options", "log <status|colour|timestamp|location|echo|indent|help> [value]")
    terminal_register_command("window", command_window, "Inspect and configure the application window", "window <info|size|centre|fullscreen|title|fps|resizable|borderless|frameless|topmost|vsync|close|help> [...]")
    terminal_register_command("vfs", command_vfs, "Navigate and inspect VFS files, domains, and namespaces", "vfs <stats|namespaces|cd|ls|cat|pwd|entries|find|info|help> [...]")
    terminal_register_command("storage", command_storage, "Inspect and manage persistent save storage", "storage <path|list|cat|exists|delete|help> [...]")
    terminal_register_command("mods", command_mods, "Inspect loaded modules and dependencies", "mods <list|all|info|deps|help> [...]")
    terminal_register_command("scene", command_scene, "Inspect and manipulate registered scenes and the scene stack", "scene <list|stack|info|push|pop|replace|clear|unregister|help> [...]")
    terminal_register_command("audio", command_audio, "Inspect and control audio playback, master volume, and groups", "audio <status|master|play|stop|music|group|help> [...]")
    terminal_register_command("locale", command_locale, "Inspect and switch active localisation", "locale <status|list|set|default|get|help> [...]")
    terminal_register_command("view", command_view, "Inspect and manipulate the active 2D view", "view <info|position|target|zoom|rotation|smoothing|shake|dpi|clear_bounds|help> [...]")
    terminal_register_command("camera", command_camera, "Inspect and manipulate the active 3D camera", "camera <info|position|target|speed|smoothing|shake|help> [...]")
}

@(private)
register_default_aliases :: proc() {
    // General shortcuts
    terminal_register_alias("?", "help")
    terminal_register_alias("q", "window close")
    terminal_register_alias("quit", "window close")
    terminal_register_alias("fps", "window fps")

    // Terminal shortcuts
    terminal_register_alias("clear", "terminal clear")
    terminal_register_alias("scale", "terminal scale")
    terminal_register_alias("panel", "terminal panel")
    terminal_register_alias("theme", "terminal theme")

    // VFS shell navigation shortcuts
    terminal_register_alias("cd", "vfs cd")
    terminal_register_alias("ls", "vfs ls")
    terminal_register_alias("cat", "vfs cat")
    terminal_register_alias("pwd", "vfs pwd")
    terminal_register_alias("ns", "vfs namespaces")
}

// =============================================================================
// Help & Alias Commands
// =============================================================================

@(private = "file")
command_help :: proc(arguments: []string) {
    if len(arguments) > 0 {
        command_name_buffer: [64]u8
        command_name := normalise_command_name(arguments[0], &command_name_buffer)

        if command, exists := _terminal_manager.commands[command_name]; exists {
            terminal_log("Command: %s", command_name)
            if len(command.description) > 0 {
                terminal_log("  Description:\t%s", command.description)
            }
            if len(command.usage) > 0 {
                terminal_log("  Usage:\t%s", command.usage)
            }
            return
        }

        if expansion, is_alias := _terminal_manager.aliases[command_name]; is_alias {
            terminal_log("Alias: %s -> '%s'", command_name, expansion)

            target_token_end := 0
            for target_token_end < len(expansion) && expansion[target_token_end] != ' ' && expansion[target_token_end] != '\t' {
                target_token_end += 1
            }

            target_buffer: [64]u8
            target_name := normalise_command_name(expansion[:target_token_end], &target_buffer)
            if target_command, target_exists := _terminal_manager.commands[target_name]; target_exists {
                if len(target_command.description) > 0 {
                    terminal_log("  Target Command:\t%s (%s)", target_name, target_command.description)
                }
                if len(target_command.usage) > 0 {
                    terminal_log("  Target Usage:\t%s", target_command.usage)
                }
            }
            return
        }

        terminal_log("Unknown command '%s'. Type 'help' to view all commands.", arguments[0])
        return
    }

    terminal_log("Available Commands:")

    command_names := make([dynamic]string, 0, len(_terminal_manager.commands), context.temp_allocator)
    for name in _terminal_manager.commands {
        append(&command_names, name)
    }
    slice.sort(command_names[:])

    for name in command_names {
        command := _terminal_manager.commands[name]
        if len(command.description) > 0 {
            terminal_log("  %s\t%s", name, command.description)
        } else {
            terminal_log("  %s", name)
        }
    }

    terminal_log("")
    terminal_log("Lua Evaluation:")
    terminal_log("  Prefix with '=' to evaluate expressions (e.g. '= 10 + 20', '= slate.audio.get_master_volume()')")
    terminal_log("  Prefix with 'lua ' to execute statements (e.g. 'lua player.speed = 250')")
}

@(private = "file")
command_alias :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_alias_list()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        print_alias_command_usage()

    case "list", "ls":
        print_alias_list()

    case "clear":
        terminal_clear_aliases()
        terminal_log("Cleared all terminal aliases")

    case "remove", "rm", "delete":
        if len(arguments) < 2 {
            terminal_log("usage: alias remove <name>")
            return
        }

        if terminal_unregister_alias(arguments[1]) {
            terminal_log("Removed alias '%s'", arguments[1])
        } else {
            terminal_log("alias: '%s' is not defined", arguments[1])
        }

    case "set":
        if len(arguments) < 3 {
            terminal_log("usage: alias set <name> <expansion...>")
            return
        }

        expansion := strings.join(arguments[2:], " ", context.temp_allocator)
        register_alias_with_feedback(arguments[1], expansion)

    case:
        if len(arguments) == 1 {
            alias_buffer: [64]u8
            normalised_name := normalise_command_name(arguments[0], &alias_buffer)

            if expansion, exists := _terminal_manager.aliases[normalised_name]; exists {
                terminal_log("alias %s\t-> %s", normalised_name, expansion)
            } else {
                terminal_log("alias: '%s' is not defined", arguments[0])
            }
            return
        }

        expansion := strings.join(arguments[1:], " ", context.temp_allocator)
        register_alias_with_feedback(arguments[0], expansion)
    }
}

@(private = "file")
register_alias_with_feedback :: proc(name: string, expansion: string) {
    name_buffer: [64]u8
    normalised_name := normalise_command_name(name, &name_buffer)

    if normalised_name in _terminal_manager.commands {
        terminal_log("Alias '%s' shadows an existing command", normalised_name)
    }

    if terminal_register_alias(normalised_name, expansion) {
        terminal_log("Aliased '%s' -> '%s'", normalised_name, expansion)
    }
}

@(private = "file")
print_alias_list :: proc() {
    if len(_terminal_manager.aliases) == 0 {
        terminal_log("No aliases defined. Type 'alias help' for usage.")
        return
    }

    alias_names := make([dynamic]string, 0, len(_terminal_manager.aliases), context.temp_allocator)
    for name in _terminal_manager.aliases {
        append(&alias_names, name)
    }
    slice.sort(alias_names[:])

    terminal_log("Defined Aliases (%d):", len(alias_names))
    for name in alias_names {
        terminal_log("  %s\t-> %s", name, _terminal_manager.aliases[name])
    }
}

@(private = "file")
print_alias_command_usage :: proc() {
    terminal_log("Alias Subcommands:")
    terminal_log("  alias [list]\tList all defined command aliases")
    terminal_log("  alias <name>\tInspect an existing alias")
    terminal_log("  alias [set] <name> <command...>\tDefine or override an alias")
    terminal_log("  alias remove <name>\tRemove an existing alias")
    terminal_log("  alias clear\tRemove all aliases")
}

// =============================================================================
// Terminal & Log Commands
// =============================================================================

@(private = "file")
command_terminal :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_terminal_info()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        print_terminal_command_usage()

    case "info", "status":
        print_terminal_info()

    case "clear":
        terminal_clear()

    case "close":
        terminal_set_open(false)

    case "scale":
        handle_terminal_scale_subcommand(arguments[1:])

    case "panel":
        handle_terminal_panel_subcommand(arguments[1:])

    case "theme":
        handle_terminal_theme_subcommand(arguments[1:])

    case:
        terminal_log("Unknown terminal subcommand '%s'", arguments[0])
        print_terminal_command_usage()
    }
}

@(private = "file")
handle_terminal_scale_subcommand :: proc(arguments: []string) {
    if len(arguments) == 0 {
        terminal_log("Terminal UI scale is currently %.2fx", _terminal_manager.scale)
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        terminal_log("Terminal Scale Subcommands:")
        terminal_log("  terminal scale\tShow current terminal UI scale")
        terminal_log("  terminal scale <factor>\tSet scaling factor (0.50 - 3.00)")
        terminal_log("  terminal scale reset\tReset scaling factor to 1.00x")

    case "reset":
        terminal_set_scale(1.0)
        terminal_log("Terminal UI scale reset to 1.00x")

    case:
        if factor, parsed := strconv.parse_f32(arguments[0]); parsed {
            terminal_set_scale(factor)
            terminal_log("Terminal UI scale set to %.2fx", _terminal_manager.scale)
        } else {
            terminal_log("usage: terminal scale <factor|reset|help> (e.g. scale 1.5)")
        }
    }
}

@(private = "file")
handle_terminal_panel_subcommand :: proc(arguments: []string) {
    if len(arguments) == 0 {
        _terminal_manager.show_debug_panel = !_terminal_manager.show_debug_panel
        terminal_log("Debug panel %s", _terminal_manager.show_debug_panel ? "enabled" : "disabled")
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "status":
        terminal_log("Debug panel is currently %s", _terminal_manager.show_debug_panel ? "enabled" : "disabled")

    case:
        if toggled_state, valid := parse_boolean_value(subcommand); valid {
            _terminal_manager.show_debug_panel = toggled_state
            terminal_log("Debug panel %s", _terminal_manager.show_debug_panel ? "enabled" : "disabled")
        } else {
            terminal_log("usage: terminal panel [on|off|status|help]")
        }
    }
}

@(private = "file")
print_terminal_theme_usage :: proc() {
    terminal_log("Theme Subcommands:")
    terminal_log("  terminal theme load <filepath>\tLoad a theme JSON file from the VFS")
    terminal_log("  terminal theme <filepath>\tShorthand for 'terminal theme load <filepath>'")
    terminal_log("  terminal theme reset\tRestore the built-in default terminal theme")
}

@(private = "file")
handle_terminal_theme_subcommand :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_terminal_theme_usage()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        print_terminal_theme_usage()

    case "reset":
        terminal_reset_theme()
        terminal_log("Terminal theme reset to default")

    case "load":
        if len(arguments) < 2 {
            terminal_log("usage: terminal theme load <filepath>")
            return
        }
        load_theme_from_vfs_path(arguments[1])

    case:
        load_theme_from_vfs_path(arguments[0])
    }
}

@(private = "file")
load_theme_from_vfs_path :: proc(raw_path: string) {
    trimmed := strings.trim_space(raw_path)
    if len(trimmed) == 0 {
        terminal_log("usage: terminal theme load <filepath>")
        return
    }

    identifier_buffer: [512]u8
    namespace, path, success, error_message := resolve_vfs_path(_terminal_manager.current_namespace, _terminal_manager.current_path, trimmed)
    if !success {
        terminal_log("theme: %s", error_message)
        return
    }

    full_identifier := buffer_format_string(&identifier_buffer, "%s:%s", namespace, path)
    terminal_load_theme(full_identifier)
}

@(private = "file")
print_terminal_info :: proc() {
    terminal_log("Terminal Status:")
    terminal_log("  UI Scale:\t%.2fx", _terminal_manager.scale)
    terminal_log("  Debug Panel:\t%v", _terminal_manager.show_debug_panel)
    terminal_log("  Logs Buffered:\t%d / %d", _terminal_manager.log_count, TERMINAL_MAX_LOGS)
    terminal_log("  History:\t%d entry(s)", len(_terminal_manager.history))
    terminal_log("  Commands / Aliases:\t%d / %d", len(_terminal_manager.commands), len(_terminal_manager.aliases))
}

@(private = "file")
print_terminal_command_usage :: proc() {
    terminal_log("Terminal Subcommands:")
    terminal_log("  terminal [info]\tShow terminal scale, log buffer, and state")
    terminal_log("  terminal clear\tClear console log entries (alias: clear)")
    terminal_log("  terminal scale [factor|reset]\tQuery or set UI scaling (alias: scale)")
    terminal_log("  terminal panel [on|off|status]\tToggle or set debug stats panel (alias: panel)")
    terminal_log("  terminal theme <load|reset|path>\tLoad or reset terminal theme (alias: theme)")
    terminal_log("  terminal close\tClose the terminal overlay")
}

@(private = "file")
command_log :: proc(arguments: []string) {
    configuration := &_terminal_manager.log_config

    if len(arguments) == 0 {
        print_log_status()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        terminal_log("Log Subcommands:")
        terminal_log("  log [status]\tShow current terminal logging configuration")
        terminal_log("  log colour [on|off]\tToggle or set log syntax colouring")
        terminal_log("  log timestamp [on|off]\tToggle or set timestamps")
        terminal_log("  log location [on|off]\tToggle or set source file locations")
        terminal_log("  log echo [on|off]\tToggle or set standard console echoing")
        terminal_log("  log indent [level]\tQuery or set indentation level")

    case "status":
        print_log_status()

    case "colour", "color":
        terminal_set_colour_enabled(resolve_optional_toggle(arguments[1:], configuration.use_colour))
        terminal_log("Terminal log colour %s", configuration.use_colour ? "enabled" : "disabled")

    case "timestamp":
        terminal_set_timestamp_enabled(resolve_optional_toggle(arguments[1:], configuration.show_timestamp))
        terminal_log("Terminal log timestamps %s", configuration.show_timestamp ? "enabled" : "disabled")

    case "location":
        terminal_set_location_enabled(resolve_optional_toggle(arguments[1:], configuration.show_location))
        terminal_log("Terminal log locations %s", configuration.show_location ? "enabled" : "disabled")

    case "echo":
        terminal_set_echo_to_console(resolve_optional_toggle(arguments[1:], configuration.echo_to_console))
        terminal_log("Terminal console echo %s", configuration.echo_to_console ? "enabled" : "disabled")

    case "indent":
        if len(arguments) < 2 {
            terminal_log("Current terminal log indent is %d", configuration.indent)
            return
        }

        if indentation_level, parsed := strconv.parse_int(arguments[1]); parsed {
            terminal_set_indent(indentation_level)
            terminal_log("Terminal log indent set to %d", configuration.indent)
        } else {
            terminal_log("usage: log indent <level>")
        }

    case:
        terminal_log("Unknown log subcommand '%s'", arguments[0])
        terminal_log("usage: log <status|colour|timestamp|location|echo|indent|help> [value]")
    }
}

@(private = "file")
print_log_status :: proc() {
    configuration := &_terminal_manager.log_config
    terminal_log("Terminal Log Configuration:")
    terminal_log("  Colour:\t%v", configuration.use_colour)
    terminal_log("  Timestamp:\t%v", configuration.show_timestamp)
    terminal_log("  Location:\t%v", configuration.show_location)
    terminal_log("  Console Echo:\t%v", configuration.echo_to_console)
    terminal_log("  Indent:\t%d", configuration.indent)
}

// =============================================================================
// Scene Command
// =============================================================================

@(private = "file")
execute_scene_transition_command :: proc(arguments: []string, is_replace: bool) {
    action_name := is_replace ? "replace" : "push"
    if len(arguments) < 1 {
        terminal_log("usage: scene %s <resource_id> [arguments...]", action_name)
        return
    }

    resource_id := arguments[0]
    information, exists := scene_get_info(resource_id)
    if !exists {
        terminal_log("scene: '%s' is not registered", resource_id)
        return
    }

    extra_arguments := arguments[1:]
    if information.is_script && len(extra_arguments) > 0 {
        script_arguments := script_pack_string_arguments(extra_arguments)
        if is_replace {
            scene_replace_resource_id_with_script_arguments(resource_id, script_arguments)
        } else {
            scene_push_resource_id_with_script_arguments(resource_id, script_arguments)
        }
    } else {
        if is_replace {
            scene_replace(resource_id)
        } else {
            scene_push(resource_id)
        }
    }

    if is_replace {
        terminal_log("Queued replace with scene '%s'", resource_id)
    } else {
        terminal_log("Queued push for scene '%s'", resource_id)
    }
}

@(private = "file")
command_scene :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_scene_command_usage()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        print_scene_command_usage()

    case "list", "ls":
        registered_scenes := scene_get_all_info(context.temp_allocator)
        if len(registered_scenes) == 0 {
            terminal_log("No scenes registered.")
            return
        }

        terminal_log("Registered Scenes (%d):", len(registered_scenes))

        for entry in registered_scenes {
            kind_label := format_scene_kind(entry.is_script, entry.is_factory)
            opaque_label := entry.is_opaque ? "opaque" : "translucent"
            blocking_label := entry.is_blocking ? "blocking" : "non-blocking"

            state_label := ""
            if entry.is_active {
                state_label = " [ACTIVE]"
            } else if entry.is_in_stack {
                state_label = " [IN STACK]"
            }

            terminal_log("  %s\t%s | %s, %s%s", entry.resource_id, kind_label, opaque_label, blocking_label, state_label)
        }

    case "stack", "status":
        stack_entries := scene_get_stack_info(context.temp_allocator)
        if len(stack_entries) == 0 {
            terminal_log("Scene stack is empty.")
            return
        }

        terminal_log("Active Scene Stack (depth %d, top to bottom):", len(stack_entries))

        #reverse for entry in stack_entries {
            kind_label := entry.is_script ? "Lua" : "Odin"
            opaque_label := entry.is_opaque ? "opaque" : "translucent"
            blocking_label := entry.is_blocking ? "blocking" : "non-blocking"
            top_marker := entry.is_top ? " (TOP)" : ""

            terminal_log("  [%d] %s%s\t%s | %s, %s", entry.index, entry.name, top_marker, kind_label, opaque_label, blocking_label)
        }

    case "info":
        if len(arguments) < 2 {
            terminal_log("usage: scene info <resource_id>")
            return
        }

        resource_id := arguments[1]
        information, exists := scene_get_info(resource_id)
        if !exists {
            terminal_log("scene: '%s' is not registered", resource_id)
            return
        }

        terminal_log("Scene: %s", information.resource_id)
        terminal_log("  Kind:\t%s", format_scene_kind(information.is_script, information.is_factory))
        terminal_log("  Opaque:\t%v", information.is_opaque)
        terminal_log("  Blocking:\t%v", information.is_blocking)
        terminal_log("  In Stack:\t%v", information.is_in_stack)
        terminal_log("  Active Top:\t%v", information.is_active)

    case "push":
        execute_scene_transition_command(arguments[1:], is_replace = false)

    case "pop":
        if scene_get_count() == 0 {
            terminal_log("scene: scene stack is already empty")
            return
        }

        if len(arguments) > 1 {
            script_arguments := script_pack_string_arguments(arguments[1:])
            scene_pop_with_script_arguments(script_arguments)
        } else {
            scene_pop()
        }

        terminal_log("Queued scene pop")

    case "replace":
        execute_scene_transition_command(arguments[1:], is_replace = true)

    case "clear":
        scene_clear()
        terminal_log("Queued scene stack clear")

    case "unregister":
        if len(arguments) < 2 {
            terminal_log("usage: scene unregister <resource_id>")
            return
        }

        resource_id := arguments[1]
        if unregister_scene(resource_id) {
            terminal_log("Unregistered scene '%s'", resource_id)
        } else {
            terminal_log("scene: '%s' is not registered", resource_id)
        }

    case:
        terminal_log("Unknown scene subcommand '%s'", arguments[0])
        print_scene_command_usage()
    }
}

@(private = "file")
print_scene_command_usage :: proc() {
    active_id, has_active := scene_get_active_id()
    active_label := has_active ? active_id : "(none)"

    terminal_log("Active Scene: %s (stack depth: %d)", active_label, scene_get_count())
    terminal_log("Scene Subcommands:")
    terminal_log("  scene list\tList all registered scenes")
    terminal_log("  scene stack\tShow the active scene stack")
    terminal_log("  scene info <id>\tInspect a registered scene")
    terminal_log("  scene push <id> [arguments...]\tPush a registered scene onto the stack")
    terminal_log("  scene pop [arguments...]\tPop the topmost scene from the stack")
    terminal_log("  scene replace <id> [arguments...]\tReplace the topmost scene")
    terminal_log("  scene clear\tClear all scenes from the stack")
    terminal_log("  scene unregister <id>\tUnregister a scene definition")
}

@(private = "file")
format_scene_kind :: #force_inline proc(is_script: bool, is_factory: bool) -> string {
    if is_script {
        return is_factory ? "Lua Factory" : "Lua Prototype"
    }

    return is_factory ? "Odin Factory" : "Odin"
}

// =============================================================================
// Modules Command
// =============================================================================

@(private = "file")
command_mods :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_loaded_modules()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        print_mods_command_usage()

    case "list", "ls":
        print_loaded_modules()

    case "all":
        all_modules := get_all_modules(context.temp_allocator)
        if len(all_modules) == 0 {
            terminal_log("No external modules found.")
            return
        }

        terminal_log("Indexed Modules (%d):", len(all_modules))
        for entry in all_modules {
            status_label := entry.is_loaded ? "[LOADED]" : "[DISABLED]"
            display_label := len(entry.display_name) > 0 ? entry.display_name : entry.id
            terminal_log("  %s\tv%s | %s %s", entry.id, entry.version, display_label, status_label)
        }

    case "info":
        if len(arguments) < 2 {
            terminal_log("usage: mods info <module_id>")
            return
        }

        information, found := get_module_info(arguments[1], context.temp_allocator)
        if !found {
            terminal_log("mods: '%s' not found", arguments[1])
            return
        }

        terminal_log("Module: %s", information.id)
        terminal_log("  Display Name:\t%s", len(information.display_name) > 0 ? information.display_name : "(none)")
        terminal_log("  Version:\t%s", information.version)
        terminal_log("  Author:\t%s", len(information.author) > 0 ? information.author : "(unknown)")
        terminal_log("  Loaded:\t%v", information.is_loaded)
        if len(information.description) > 0 {
            terminal_log("  Description:\t%s", information.description)
        }
        if len(information.tags) > 0 {
            terminal_log("  Tags:\t%s", strings.join(information.tags, ", ", context.temp_allocator))
        }
        terminal_log("  Dependencies:\t%d hard, %d soft", len(information.dependencies), len(information.soft_dependencies))

    case "deps", "dependencies":
        if len(arguments) < 2 {
            terminal_log("usage: mods deps <module_id>")
            return
        }

        dependencies, soft_dependencies, found := get_module_dependencies(arguments[1], context.temp_allocator)
        if !found {
            terminal_log("mods: '%s' not found", arguments[1])
            return
        }

        if len(dependencies) == 0 && len(soft_dependencies) == 0 {
            terminal_log("Module '%s' has no declared dependencies.", arguments[1])
            return
        }

        terminal_log("Dependencies for '%s':", arguments[1])
        for dependency in dependencies {
            loaded_label := module_is_loaded(dependency.id) ? "loaded" : "missing/disabled"
            terminal_log("  [HARD] %s\t%s (%s)", dependency.id, dependency.version, loaded_label)
        }
        for dependency in soft_dependencies {
            loaded_label := module_is_loaded(dependency.id) ? "loaded" : "not loaded"
            terminal_log("  [SOFT] %s\t%s (%s)", dependency.id, dependency.version, loaded_label)
        }

    case:
        terminal_log("Unknown mods subcommand '%s'", arguments[0])
        print_mods_command_usage()
    }
}

@(private = "file")
print_loaded_modules :: proc() {
    module_identifiers := get_loaded_module_ids(context.temp_allocator)
    if len(module_identifiers) == 0 {
        terminal_log("(no external modules loaded)")
        return
    }

    terminal_log("Loaded Modules (%d):", len(module_identifiers))
    for module_identifier in module_identifiers {
        if information, found := get_module_info(module_identifier, context.temp_allocator); found {
            display_label := len(information.display_name) > 0 ? information.display_name : information.id
            terminal_log("  %s\tv%s | %s", information.id, information.version, display_label)
        } else {
            terminal_log("  %s", module_identifier)
        }
    }
}

@(private = "file")
print_mods_command_usage :: proc() {
    terminal_log("Mods Subcommands:")
    terminal_log("  mods [list]\tList currently loaded modules")
    terminal_log("  mods all\tList all indexed modules (including disabled)")
    terminal_log("  mods info <id>\tInspect metadata for a module")
    terminal_log("  mods deps <id>\tList hard and soft dependencies for a module")
}

// =============================================================================
// Window Command
// =============================================================================

@(private = "file")
toggle_window_flag :: proc(arguments: []string, label: string, current_value: bool, setter: proc(value: bool)) {
    next_value := resolve_optional_toggle(arguments, current_value)
    setter(next_value)
    terminal_log("Window %s %s", label, next_value ? "enabled" : "disabled")
}

@(private = "file")
command_window :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_window_info()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        print_window_command_usage()

    case "info", "status":
        print_window_info()

    case "size":
        if len(arguments) < 3 {
            terminal_log("usage: window size <width> <height>")
            return
        }

        width, width_parsed := strconv.parse_int(arguments[1])
        height, height_parsed := strconv.parse_int(arguments[2])
        if !width_parsed || !height_parsed || width <= 0 || height <= 0 {
            terminal_log("window: width and height must be positive integers")
            return
        }

        set_window_size(width, height)
        terminal_log("Window size set to %dx%d", width, height)

    case "centre", "center":
        centre_window()
        terminal_log("Window centred on monitor")

    case "fullscreen":
        fullscreen := toggle_window_fullscreen()
        terminal_log("Fullscreen %s", fullscreen ? "enabled" : "disabled")

    case "title":
        if len(arguments) < 2 {
            terminal_log("usage: window title <title...>")
            return
        }

        title := strings.join(arguments[1:], " ", context.temp_allocator)
        set_window_title(title)
        terminal_log("Window title set to '%s'", title)

    case "fps":
        if len(arguments) < 2 {
            terminal_log("Current framerate is %d FPS", get_fps())
            return
        }

        if target_fps, parsed := strconv.parse_int(arguments[1]); parsed {
            set_target_fps(target_fps)
            terminal_log("Target framerate limit set to %d FPS", target_fps)
        } else {
            terminal_log("usage: window fps [target_fps]")
        }

    case "resizable":
        toggle_window_flag(arguments[1:], "resizable", is_window_resizable(), set_window_resizable)

    case "borderless":
        toggle_window_flag(arguments[1:], "borderless", is_window_borderless(), set_window_borderless)

    case "frameless":
        toggle_window_flag(arguments[1:], "frameless", is_window_frameless(), set_window_frameless)

    case "topmost":
        toggle_window_flag(arguments[1:], "always-on-top", is_window_always_on_top(), set_window_always_on_top)

    case "vsync":
        toggle_window_flag(arguments[1:], "vsync", is_window_vsync(), set_window_vsync)

    case "close":
        set_window_should_close(true)

    case:
        terminal_log("Unknown window subcommand '%s'", arguments[0])
        print_window_command_usage()
    }
}

@(private = "file")
print_window_info :: proc() {
    window_width, window_height := get_window_size()
    render_width, render_height := get_window_render_size()
    logical_width, logical_height := get_window_logical_size()
    dpi_scale := get_window_scale_dpi()
    content_scale := get_window_content_scale()

    terminal_log("Window Status:")
    terminal_log("  Screen Size:\t%.0fx%.0f", window_width, window_height)
    terminal_log("  Render Size:\t%.0fx%.0f", render_width, render_height)
    terminal_log("  Logical Size:\t%.0fx%.0f", logical_width, logical_height)
    terminal_log("  DPI / Content:\t(%.2f, %.2f) / (%.2f, %.2f)", dpi_scale.x, dpi_scale.y, content_scale.x, content_scale.y)
    terminal_log("  FPS:\t%d", get_fps())
    terminal_log("  Flags:\tfullscreen=%v, resizable=%v, borderless=%v, frameless=%v, topmost=%v", is_window_fullscreen(), is_window_resizable(), is_window_borderless(), is_window_frameless(), is_window_always_on_top())
}

@(private = "file")
print_window_command_usage :: proc() {
    terminal_log("Window Subcommands:")
    terminal_log("  window [info]\tShow window dimensions, scaling, and flags")
    terminal_log("  window size <width> <height>\tResize the window")
    terminal_log("  window centre\tCentre the window on the active monitor")
    terminal_log("  window fullscreen\tToggle fullscreen mode")
    terminal_log("  window title <text...>\tSet the window title")
    terminal_log("  window fps [target]\tQuery or set target framerate (alias: fps)")
    terminal_log("  window resizable|borderless|frameless|topmost|vsync [on|off]\tToggle or set window flags")
    terminal_log("  window close\tClose the application (alias: quit, q)")
}

// =============================================================================
// Audio Command
// =============================================================================

@(private = "file")
command_audio :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_audio_status()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        print_audio_command_usage()

    case "status", "info":
        print_audio_status()

    case "master":
        if len(arguments) < 2 {
            terminal_log("Master volume is %.2f", get_master_volume())
            return
        }

        if volume, parsed := strconv.parse_f32(arguments[1]); parsed {
            set_master_volume(volume)
            terminal_log("Master volume set to %.2f", get_master_volume())
        } else {
            terminal_log("usage: audio master [volume]")
        }

    case "play":
        if len(arguments) < 2 {
            terminal_log("usage: audio play <sound_id> [volume] [pitch] [pan]")
            return
        }

        sound_id := arguments[1]
        volume: f32 = 1.0
        pitch: f32 = 1.0
        pan: f32 = 0.0

        if len(arguments) >= 3 {
            volume = strconv.parse_f32(arguments[2]) or_else 1.0
        }
        if len(arguments) >= 4 {
            pitch = strconv.parse_f32(arguments[3]) or_else 1.0
        }
        if len(arguments) >= 5 {
            pan = strconv.parse_f32(arguments[4]) or_else 0.0
        }

        if _, success := play_sound(sound_id, volume, pitch, pan); success {
            terminal_log("Playing sound '%s'", sound_id)
        } else {
            terminal_log("audio: failed to play sound '%s'", sound_id)
        }

    case "stop":
        if len(arguments) < 2 || strings.equal_fold(arguments[1], "all") {
            stop_all_sounds()
            terminal_log("Stopped all active sound voices")
        } else {
            stop_sound(arguments[1])
            terminal_log("Stopped voices for sound '%s'", arguments[1])
        }

    case "music":
        handle_audio_music_subcommand(arguments[1:])

    case "group":
        handle_audio_group_subcommand(arguments[1:])

    case:
        terminal_log("Unknown audio subcommand '%s'", arguments[0])
        print_audio_command_usage()
    }
}

@(private = "file")
handle_audio_music_subcommand :: proc(arguments: []string) {
    if len(arguments) == 0 {
        terminal_log("Music playing: %v", music_is_playing())
        return
    }

    action_buffer: [32]u8
    action := normalise_command_name(arguments[0], &action_buffer)

    switch action {
    case "status":
        terminal_log("Music playing: %v", music_is_playing())

    case "play":
        if len(arguments) < 2 {
            terminal_log("usage: audio music play <music_id> [fade_in_seconds]")
            return
        }

        fade_duration: f32 = 0.0
        if len(arguments) >= 3 {
            fade_duration = strconv.parse_f32(arguments[2]) or_else 0.0
        }

        play_music(arguments[1], fade_duration)
        terminal_log("Started music '%s' (fade: %.2fs)", arguments[1], fade_duration)

    case "stop":
        fade_duration: f32 = 0.0
        if len(arguments) >= 2 {
            fade_duration = strconv.parse_f32(arguments[1]) or_else 0.0
        }

        stop_music(fade_duration)
        terminal_log("Stopped music (fade: %.2fs)", fade_duration)

    case "pause":
        pause_music()
        terminal_log("Paused music")

    case "resume":
        resume_music()
        terminal_log("Resumed music")

    case:
        terminal_log("usage: audio music <play <id> [fade]|stop [fade]|pause|resume|status>")
    }
}

@(private = "file")
print_audio_group_usage :: proc() {
    terminal_log("usage: audio group <group_id> [info|volume <value>|pitch <value>|mute [on|off]|pause [on|off]]")
}

@(private = "file")
handle_audio_group_subcommand :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_audio_group_usage()
        return
    }

    group_id := arguments[0]
    group_handle, exists := get_audio_group_handle(group_id)
    if !exists {
        terminal_log("audio: group '%s' not found", group_id)
        return
    }

    if len(arguments) == 1 || strings.equal_fold(arguments[1], "info") {
        terminal_log("Audio Group: %s", group_id)
        terminal_log("  Volume:\t%.2f", audio_group_get_volume(group_handle))
        terminal_log("  Pitch:\t%.2f", audio_group_get_pitch(group_handle))
        terminal_log("  Muted:\t%v", audio_group_is_muted(group_handle))
        terminal_log("  Paused:\t%v", audio_group_is_paused(group_handle))
        return
    }

    action_buffer: [32]u8
    action := normalise_command_name(arguments[1], &action_buffer)

    switch action {
    case "volume":
        if len(arguments) < 3 {
            terminal_log("Group '%s' volume: %.2f", group_id, audio_group_get_volume(group_handle))
            return
        }

        if volume, parsed := strconv.parse_f32(arguments[2]); parsed {
            set_audio_group_volume(group_handle, volume)
            terminal_log("Group '%s' volume set to %.2f", group_id, audio_group_get_volume(group_handle))
        } else {
            terminal_log("usage: audio group <id> volume <0.0..1.0>")
        }

    case "pitch":
        if len(arguments) < 3 {
            terminal_log("Group '%s' pitch: %.2f", group_id, audio_group_get_pitch(group_handle))
            return
        }

        if pitch, parsed := strconv.parse_f32(arguments[2]); parsed {
            set_audio_group_pitch(group_handle, pitch)
            terminal_log("Group '%s' pitch set to %.2f", group_id, audio_group_get_pitch(group_handle))
        } else {
            terminal_log("usage: audio group <id> pitch <value>")
        }

    case "mute", "muted":
        muted := resolve_optional_toggle(arguments[2:], audio_group_is_muted(group_handle))
        set_audio_group_muted(group_handle, muted)
        terminal_log("Group '%s' %s", group_id, muted ? "muted" : "unmuted")

    case "pause", "paused":
        paused := resolve_optional_toggle(arguments[2:], audio_group_is_paused(group_handle))
        set_audio_group_paused(group_handle, paused)
        terminal_log("Group '%s' %s", group_id, paused ? "paused" : "resumed")

    case:
        print_audio_group_usage()
    }
}

@(private = "file")
print_audio_status :: proc() {
    terminal_log("Audio Status:")
    terminal_log("  Master Volume:\t%.2f", get_master_volume())
    terminal_log("  Music Playing:\t%v", music_is_playing())
}

@(private = "file")
print_audio_command_usage :: proc() {
    terminal_log("Audio Subcommands:")
    terminal_log("  audio [status]\tShow master volume and music playback state")
    terminal_log("  audio master [0.0..1.0]\tQuery or set master volume")
    terminal_log("  audio play <id> [volume] [pitch] [pan]\tPlay a sound effect")
    terminal_log("  audio stop [id|all]\tStop voices for a sound or all sounds")
    terminal_log("  audio music <play|stop|pause|resume|status>\tControl music playback")
    terminal_log("  audio group <id> <info|volume|pitch|mute|pause>\tInspect or mutate an audio group")
}

// =============================================================================
// Locale Command
// =============================================================================

@(private = "file")
command_locale :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_locale_status()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        print_locale_command_usage()

    case "status", "info":
        print_locale_status()

    case "list", "ls":
        available := get_available_locales(context.temp_allocator)
        if len(available) == 0 {
            terminal_log("No locales loaded.")
            return
        }

        slice.sort(available)
        active_locale := get_locale()
        default_locale := get_default_locale()

        terminal_log("Available Locales (%d):", len(available))
        for code in available {
            markers := ""
            if code == active_locale && code == default_locale {
                markers = "[ACTIVE, DEFAULT]"
            } else if code == active_locale {
                markers = "[ACTIVE]"
            } else if code == default_locale {
                markers = "[DEFAULT]"
            }

            if len(markers) > 0 {
                terminal_log("  %s\t%s", code, markers)
            } else {
                terminal_log("  %s", code)
            }
        }

    case "set":
        if len(arguments) < 2 {
            terminal_log("usage: locale set <locale_code>")
            return
        }

        if set_locale(arguments[1]) {
            terminal_log("Active locale set to '%s'", get_locale())
        } else {
            terminal_log("locale: failed to set locale '%s'", arguments[1])
        }

    case "default":
        if len(arguments) < 2 {
            terminal_log("Default fallback locale: '%s'", get_default_locale())
            return
        }

        set_default_locale(arguments[1])
        terminal_log("Default fallback locale set to '%s'", get_default_locale())

    case "get":
        if len(arguments) < 2 {
            terminal_log("usage: locale get <resource_id>")
            return
        }

        resource_id := arguments[1]
        if locale_exists(resource_id) {
            terminal_log("%s\t= \"%s\"", resource_id, locale_get(resource_id))
        } else {
            terminal_log("locale: key '%s' not found in active or fallback locales", resource_id)
        }

    case:
        terminal_log("Unknown locale subcommand '%s'", arguments[0])
        print_locale_command_usage()
    }
}

@(private = "file")
print_locale_status :: proc() {
    available := get_available_locales(context.temp_allocator)
    terminal_log("Locale Status:")
    terminal_log("  Active:\t%s", get_locale())
    terminal_log("  Fallback:\t%s", get_default_locale())
    terminal_log("  Loaded Count:\t%d", len(available))
}

@(private = "file")
print_locale_command_usage :: proc() {
    terminal_log("Locale Subcommands:")
    terminal_log("  locale [status]\tShow active and fallback locale settings")
    terminal_log("  locale list\tList all loaded locale codes")
    terminal_log("  locale set <code>\tSwitch the active locale")
    terminal_log("  locale default <code>\tSet the fallback locale")
    terminal_log("  locale get <resource_id>\tResolve and display a localisation key")
}

// =============================================================================
// 2D View & 3D Camera Commands
// =============================================================================

@(private = "file")
parse_vector2_with_optional_instant :: proc(arguments: []string, system_label: string, field_label: string, default_instant: bool) -> (vector: Vector2, instant: bool, valid: bool) {
    if len(arguments) < 2 {
        terminal_log("usage: %s %s <x> <y> [instant]", system_label, field_label)
        return {}, false, false
    }

    x, x_parsed := strconv.parse_f32(arguments[0])
    y, y_parsed := strconv.parse_f32(arguments[1])
    if !x_parsed || !y_parsed {
        terminal_log("%s: invalid %s coordinates", system_label, field_label)
        return {}, false, false
    }

    resolved_instant := default_instant
    if len(arguments) >= 3 {
        if parsed_instant, parsed_valid := parse_boolean_value(arguments[2]); parsed_valid {
            resolved_instant = parsed_instant
        }
    }

    return Vector2{x, y}, resolved_instant, true
}

@(private = "file")
parse_vector3_with_optional_instant :: proc(arguments: []string, system_label: string, field_label: string, default_instant: bool) -> (vector: Vector3, instant: bool, valid: bool) {
    if len(arguments) < 3 {
        terminal_log("usage: %s %s <x> <y> <z> [instant]", system_label, field_label)
        return {}, false, false
    }

    x, x_parsed := strconv.parse_f32(arguments[0])
    y, y_parsed := strconv.parse_f32(arguments[1])
    z, z_parsed := strconv.parse_f32(arguments[2])
    if !x_parsed || !y_parsed || !z_parsed {
        terminal_log("%s: invalid %s coordinates", system_label, field_label)
        return {}, false, false
    }

    resolved_instant := default_instant
    if len(arguments) >= 4 {
        if parsed_instant, parsed_valid := parse_boolean_value(arguments[3]); parsed_valid {
            resolved_instant = parsed_instant
        }
    }

    return Vector3{x, y, z}, resolved_instant, true
}

@(private = "file")
command_view :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_view_info()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        print_view_command_usage()

    case "info", "status":
        print_view_info()

    case "position", "pos":
        if position, instant, valid := parse_vector2_with_optional_instant(arguments[1:], "view", "position", default_instant = true); valid {
            view_set_position(position, instant)
            terminal_log("View position set to (%.2f, %.2f)", position.x, position.y)
        }

    case "target":
        if target, instant, valid := parse_vector2_with_optional_instant(arguments[1:], "view", "target", default_instant = false); valid {
            view_set_target(target, instant)
            terminal_log("View target set to (%.2f, %.2f)", target.x, target.y)
        }

    case "zoom":
        if len(arguments) < 2 {
            terminal_log("View zoom: %.2f", view_get_zoom())
            return
        }

        if zoom, parsed := strconv.parse_f32(arguments[1]); parsed {
            view_set_zoom(zoom)
            terminal_log("View zoom set to %.2f", view_get_zoom())
        } else {
            terminal_log("usage: view zoom <value>")
        }

    case "rotation":
        if len(arguments) < 2 {
            terminal_log("View rotation: %.2f deg", view_get_rotation())
            return
        }

        if degrees, parsed := strconv.parse_f32(arguments[1]); parsed {
            view_set_rotation(degrees)
            terminal_log("View rotation set to %.2f deg", view_get_rotation())
        } else {
            terminal_log("usage: view rotation <degrees>")
        }

    case "smoothing":
        if len(arguments) < 2 {
            terminal_log("View smoothing: %.2f", view_get_smoothing())
            return
        }

        if smoothing, parsed := strconv.parse_f32(arguments[1]); parsed {
            view_set_smoothing(smoothing)
            terminal_log("View smoothing set to %.2f", view_get_smoothing())
        } else {
            terminal_log("usage: view smoothing <value>")
        }

    case "shake":
        amount: f32 = 0.5
        if len(arguments) >= 2 {
            amount = strconv.parse_f32(arguments[1]) or_else 0.5
        }
        view_add_trauma(amount)
        terminal_log("Added %.2f trauma to active view", amount)

    case "dpi":
        enabled := resolve_optional_toggle(arguments[1:], view_is_dpi_scaling())
        view_set_dpi_scaling(enabled)
        terminal_log("View DPI scaling %s", enabled ? "enabled" : "disabled")

    case "clear_bounds":
        view_clear_bounds()
        terminal_log("Cleared active view bounds")

    case:
        terminal_log("Unknown view subcommand '%s'", arguments[0])
        print_view_command_usage()
    }
}

@(private = "file")
print_view_info :: proc() {
    position := view_get_position()
    target := view_get_target()
    bounds, has_bounds := view_get_bounds()

    terminal_log("Active 2D View:")
    terminal_log("  Position:\t(%.2f, %.2f)", position.x, position.y)
    terminal_log("  Target:\t(%.2f, %.2f)", target.x, target.y)
    terminal_log("  Zoom:\t%.2f", view_get_zoom())
    terminal_log("  Rotation:\t%.2f deg", view_get_rotation())
    terminal_log("  Smoothing:\t%.2f", view_get_smoothing())
    terminal_log("  DPI Scaling:\t%v", view_is_dpi_scaling())
    if has_bounds {
        terminal_log("  Bounds:\t(%.1f, %.1f, %.1fx%.1f)", bounds.x, bounds.y, bounds.width, bounds.height)
    } else {
        terminal_log("  Bounds:\t(none)")
    }
}

@(private = "file")
print_view_command_usage :: proc() {
    terminal_log("View Subcommands:")
    terminal_log("  view [info]\tShow active 2D view state")
    terminal_log("  view position <x> <y> [instant]\tSet active view position")
    terminal_log("  view target <x> <y> [instant]\tSet active view target")
    terminal_log("  view zoom <value>\tSet zoom level")
    terminal_log("  view rotation <degrees>\tSet rotation in degrees")
    terminal_log("  view smoothing <value>\tSet exponential smoothing factor")
    terminal_log("  view shake [trauma]\tAdd camera shake trauma (0.0..1.0)")
    terminal_log("  view dpi [on|off]\tToggle or set DPI scaling")
    terminal_log("  view clear_bounds\tClear view clamping bounds")
}

@(private = "file")
command_camera :: proc(arguments: []string) {
    if len(arguments) == 0 {
        print_camera_info()
        return
    }

    subcommand_buffer: [32]u8
    subcommand := normalise_command_name(arguments[0], &subcommand_buffer)

    switch subcommand {
    case "help":
        print_camera_command_usage()

    case "info", "status":
        print_camera_info()

    case "position", "pos":
        if position, instant, valid := parse_vector3_with_optional_instant(arguments[1:], "camera", "position", default_instant = true); valid {
            camera_set_position(position, instant)
            terminal_log("Camera position set to (%.2f, %.2f, %.2f)", position.x, position.y, position.z)
        }

    case "target":
        if target, instant, valid := parse_vector3_with_optional_instant(arguments[1:], "camera", "target", default_instant = false); valid {
            camera_set_target(target, instant)
            terminal_log("Camera target set to (%.2f, %.2f, %.2f)", target.x, target.y, target.z)
        }

    case "speed":
        if len(arguments) < 2 {
            terminal_log("usage: camera speed <move_speed> [sprint_multiplier]")
            return
        }

        move_speed, speed_parsed := strconv.parse_f32(arguments[1])
        if !speed_parsed {
            terminal_log("camera: invalid move speed")
            return
        }

        sprint_multiplier: f32 = 2.5
        if len(arguments) >= 3 {
            sprint_multiplier = strconv.parse_f32(arguments[2]) or_else 2.5
        }

        camera_set_speed(move_speed, sprint_multiplier)
        terminal_log("Camera speed set to %.2f (sprint: %.2fx)", move_speed, sprint_multiplier)

    case "smoothing":
        if len(arguments) < 2 {
            terminal_log("usage: camera smoothing <value>")
            return
        }

        if smoothing, parsed := strconv.parse_f32(arguments[1]); parsed {
            camera_set_smoothing(smoothing)
            terminal_log("Camera smoothing set to %.2f", smoothing)
        } else {
            terminal_log("camera: invalid smoothing value")
        }

    case "shake":
        amount: f32 = 0.5
        if len(arguments) >= 2 {
            amount = strconv.parse_f32(arguments[1]) or_else 0.5
        }
        camera_add_trauma(amount)
        terminal_log("Added %.2f trauma to active camera", amount)

    case:
        terminal_log("Unknown camera subcommand '%s'", arguments[0])
        print_camera_command_usage()
    }
}

@(private = "file")
print_camera_info :: proc() {
    position := camera_get_position()
    target := camera_get_target()
    forward := camera_get_forward()

    terminal_log("Active 3D Camera:")
    terminal_log("  Position:\t(%.2f, %.2f, %.2f)", position.x, position.y, position.z)
    terminal_log("  Target:\t(%.2f, %.2f, %.2f)", target.x, target.y, target.z)
    terminal_log("  Forward:\t(%.2f, %.2f, %.2f)", forward.x, forward.y, forward.z)
    terminal_log("  Trauma:\t%.2f", camera_get_trauma())
}

@(private = "file")
print_camera_command_usage :: proc() {
    terminal_log("Camera Subcommands:")
    terminal_log("  camera [info]\tShow active 3D camera state")
    terminal_log("  camera position <x> <y> <z> [instant]\tSet active camera position")
    terminal_log("  camera target <x> <y> <z> [instant]\tSet active camera target")
    terminal_log("  camera speed <move> [sprint]\tSet movement speed and sprint multiplier")
    terminal_log("  camera smoothing <value>\tSet exponential smoothing factor")
    terminal_log("  camera shake [trauma]\tAdd trauma shake (0.0..1.0)")
}

// =============================================================================
// Shared Command Parsing Helpers
// =============================================================================

@(private = "file")
parse_boolean_value :: proc(value: string) -> (result: bool, valid: bool) {
    buffer: [16]u8
    normalised := normalise_command_name(strings.trim_space(value), &buffer)

    switch normalised {
    case "on", "true", "1", "yes":
        return true, true
    case "off", "false", "0", "no":
        return false, true
    }

    return false, false
}

@(private = "file")
resolve_optional_toggle :: proc(arguments: []string, current_value: bool) -> bool {
    if len(arguments) == 0 {
        return !current_value
    }

    if parsed, valid := parse_boolean_value(arguments[0]); valid {
        return parsed
    }

    return !current_value
}
