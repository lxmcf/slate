package slate

import "core:fmt"
import "core:math"
import "core:mem"
import "core:strings"
import "core:time"
import "core:unicode/utf8"

import lua "vendor:lua/5.5"

import "log"

// =============================================================================
// Constants & Configuration
// =============================================================================

@(private = "file")
TERMINAL_MAX_BUFFER :: 256

@(private = "file")
TERMINAL_PADDING :: 6.0

@(private = "file")
TERMINAL_BAR_HEIGHT :: 28.0

@(private = "file")
TERMINAL_FONT_SIZE :: 20.0

// NOTE: Needed in commandsd
@(private)
TERMINAL_MAX_LOGS :: 500

@(private = "file")
TERMINAL_MAX_VISIBLE_LOGS :: 12

@(private = "file")
TERMINAL_TAB_STOP_X :: 240.0

@(private = "file")
TERMINAL_MAX_ALIAS_EXPANSION_DEPTH :: 8

@(private = "file")
TERMINAL_INDENT_SPACES :: "                                                                "

// =============================================================================
// Types
// =============================================================================

Terminal_Theme :: struct {
    panel_background: Colour,
    border:           Colour,
    divider:          Colour,
    prompt:           Colour,
    input_text:       Colour,
    cursor:           Colour,
    timestamp:        Colour,
    location:         Colour,
    scroll_badge:     Colour,
}

DEFAULT_TERMINAL_THEME :: Terminal_Theme {
    panel_background = Colour{0x18, 0x18, 0x18, 175},
    border           = Colour{0x52, 0x49, 0x4e, 50},
    divider          = Colour{0x45, 0x3d, 0x41, 60},
    prompt           = Colour{0xff, 0xdd, 0x33, 255},
    input_text       = Colour{0xe4, 0xe4, 0xef, 255},
    cursor           = Colour{0xff, 0xdd, 0x33, 220},
    timestamp        = Colour{0x88, 0x88, 0x99, 200},
    location         = Colour{0x88, 0x88, 0x99, 180},
    scroll_badge     = Colour{0xff, 0xdd, 0x33, 255},
}

Terminal_Command_Proc :: #type proc(arguments: []string)

@(private)
Terminal_Command :: struct {
    procedure:        Terminal_Command_Proc,
    description:      string,
    usage:            string,
    script_reference: Script_Reference,
}

@(private)
Terminal_Log_Config :: struct {
    use_colour:      bool,
    show_timestamp:  bool,
    show_location:   bool,
    echo_to_console: bool,
    indent:          int,
}

@(private)
Terminal_Log_Entry :: struct {
    timestamp:       string,
    is_command:      bool,
    indent_spaces:   int,
    text:            string,
    location_suffix: string,
    split_index:     int,
    left_width:      f32,
}

// =============================================================================
// State
// =============================================================================

@(private)
_terminal_manager: struct {
    is_initialised:    bool,
    is_open:           bool,
    allocator:         mem.Allocator,
    commands:          map[string]Terminal_Command,
    aliases:           map[string]string,
    theme:             Terminal_Theme,
    log_config:        Terminal_Log_Config,
    scale:             f32,
    buffer:            [TERMINAL_MAX_BUFFER]rune,
    buffer_length:     int,
    cursor_position:   int,
    history:           [dynamic]string,
    history_index:     int,
    logs:              [TERMINAL_MAX_LOGS]Terminal_Log_Entry,
    log_head:          int,
    log_count:         int,
    scroll_offset:     int,
    blink_timer:       f32,
    current_namespace: string,
    current_path:      string,
    current_prompt:    string,

    // Debug panel
    show_debug_panel:  bool,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
TERMINAL_SUBSYSTEM :: Subsystem {
    label = "Terminal",
    init = terminal_subsystem_init,
    register = nil,
    pre_step = terminal_step,
    fixed_step = nil,
    step = nil,
    post_step = nil,
    draw = nil,
    draw_gui = proc() {
        terminal_draw()
        debug_panel_draw()
    },
    shutdown = nil,
}

@(private = "file")
terminal_subsystem_init :: proc() -> bool {
    terminal_init()
    return true
}

@(private)
terminal_init :: proc(allocator := context.allocator) {
    if _terminal_manager.is_initialised {
        return
    }

    _terminal_manager.allocator = allocator
    _terminal_manager.commands = make(map[string]Terminal_Command, 32, allocator)
    _terminal_manager.aliases = make(map[string]string, 16, allocator)
    _terminal_manager.theme = DEFAULT_TERMINAL_THEME
    _terminal_manager.log_config = Terminal_Log_Config {
        use_colour      = true,
        show_timestamp  = false,
        show_location   = false,
        echo_to_console = true,
        indent          = 0,
    }
    _terminal_manager.history = make([dynamic]string, allocator)
    _terminal_manager.log_head = 0
    _terminal_manager.log_count = 0
    _terminal_manager.history_index = 0
    _terminal_manager.scroll_offset = 0
    _terminal_manager.is_open = false
    _terminal_manager.scale = 1.0

    _terminal_manager.current_namespace = strings.clone("slate", allocator)
    _terminal_manager.current_path = strings.clone("", allocator)
    _terminal_manager.current_prompt = strings.clone(ENGINE_NAMESPACE + ":/ >", allocator)

    _terminal_manager.is_initialised = true

    register_default_commands()
    register_default_aliases()
}

@(private)
terminal_step :: proc(delta_time: f32) {
    if !_terminal_manager.is_initialised {
        return
    }

    _terminal_manager.blink_timer += delta_time

    if is_key_pressed_raw(.GRAVE) {
        terminal_toggle()
        return
    }

    if !_terminal_manager.is_open {
        return
    }

    if is_key_pressed_raw(.ESCAPE) {
        terminal_set_open(false)
        _terminal_manager.buffer_length = 0
        _terminal_manager.cursor_position = 0
        _terminal_manager.history_index = len(_terminal_manager.history)
        return
    }

    mouse_wheel := get_mouse_wheel_raw()
    if mouse_wheel != 0 {
        _terminal_manager.scroll_offset = clamp(_terminal_manager.scroll_offset + int(mouse_wheel * 2), 0, max(0, _terminal_manager.log_count - TERMINAL_MAX_VISIBLE_LOGS))
    }

    for character := get_char_pressed_raw(); character > 0; character = get_char_pressed_raw() {
        if character == '`' || character == '~' {
            continue
        }

        if _terminal_manager.buffer_length < TERMINAL_MAX_BUFFER - 1 {
            for index := _terminal_manager.buffer_length; index > _terminal_manager.cursor_position; index -= 1 {
                _terminal_manager.buffer[index] = _terminal_manager.buffer[index - 1]
            }
            _terminal_manager.buffer[_terminal_manager.cursor_position] = character
            _terminal_manager.buffer_length += 1
            _terminal_manager.cursor_position += 1
            _terminal_manager.blink_timer = 0
        }
    }

    if is_terminal_key_triggered(.BACKSPACE) && _terminal_manager.cursor_position > 0 {
        for index := _terminal_manager.cursor_position - 1; index < _terminal_manager.buffer_length - 1; index += 1 {
            _terminal_manager.buffer[index] = _terminal_manager.buffer[index + 1]
        }
        _terminal_manager.buffer_length -= 1
        _terminal_manager.cursor_position -= 1
        _terminal_manager.blink_timer = 0
    }

    if is_terminal_key_triggered(.DELETE) && _terminal_manager.cursor_position < _terminal_manager.buffer_length {
        for index := _terminal_manager.cursor_position; index < _terminal_manager.buffer_length - 1; index += 1 {
            _terminal_manager.buffer[index] = _terminal_manager.buffer[index + 1]
        }
        _terminal_manager.buffer_length -= 1
        _terminal_manager.blink_timer = 0
    }

    if is_terminal_key_triggered(.LEFT) && _terminal_manager.cursor_position > 0 {
        _terminal_manager.cursor_position -= 1
        _terminal_manager.blink_timer = 0
    }

    if is_terminal_key_triggered(.RIGHT) && _terminal_manager.cursor_position < _terminal_manager.buffer_length {
        _terminal_manager.cursor_position += 1
        _terminal_manager.blink_timer = 0
    }

    if is_key_pressed_raw(.HOME) {
        _terminal_manager.cursor_position = 0
        _terminal_manager.blink_timer = 0
    }

    if is_key_pressed_raw(.END) {
        _terminal_manager.cursor_position = _terminal_manager.buffer_length
        _terminal_manager.blink_timer = 0
    }

    history_length := len(_terminal_manager.history)
    if is_terminal_key_triggered(.UP) && _terminal_manager.history_index > 0 {
        _terminal_manager.history_index -= 1
        set_terminal_buffer_text(_terminal_manager.history[_terminal_manager.history_index])
    }

    if is_terminal_key_triggered(.DOWN) {
        if _terminal_manager.history_index < history_length - 1 {
            _terminal_manager.history_index += 1
            set_terminal_buffer_text(_terminal_manager.history[_terminal_manager.history_index])
        } else if _terminal_manager.history_index == history_length - 1 {
            _terminal_manager.history_index += 1
            _terminal_manager.buffer_length = 0
            _terminal_manager.cursor_position = 0
        }
    }

    if is_key_pressed_raw(.ENTER) && _terminal_manager.buffer_length > 0 {
        command_buffer: [1024]u8
        raw_command, _ := runes_to_stack_string(_terminal_manager.buffer[:_terminal_manager.buffer_length], &command_buffer)

        if history_length == 0 || _terminal_manager.history[history_length - 1] != raw_command {
            append(&_terminal_manager.history, strings.clone(raw_command, _terminal_manager.allocator))
        }

        prompt_string := _terminal_manager.current_prompt
        log_buffer: [1600]u8
        terminal_emit_log(buffer_format_string(&log_buffer, "%s %s", prompt_string, raw_command), is_command = true)

        dispatch_terminal_input(raw_command)

        _terminal_manager.buffer_length = 0
        _terminal_manager.cursor_position = 0
        _terminal_manager.history_index = len(_terminal_manager.history)
        _terminal_manager.scroll_offset = 0
    }
}

@(private)
terminal_shutdown :: proc() {
    if !_terminal_manager.is_initialised {
        return
    }

    for command_name, &command in _terminal_manager.commands {
        delete(command_name, _terminal_manager.allocator)
        delete(command.description, _terminal_manager.allocator)
        delete(command.usage, _terminal_manager.allocator)
        if command.script_reference != SCRIPT_REFERENCE_NIL {
            script_destroy_reference(&command.script_reference)
        }
    }
    delete(_terminal_manager.commands)

    for alias_name, expansion in _terminal_manager.aliases {
        delete(alias_name, _terminal_manager.allocator)
        delete(expansion, _terminal_manager.allocator)
    }
    delete(_terminal_manager.aliases)

    for command in _terminal_manager.history {
        delete(command, _terminal_manager.allocator)
    }
    delete(_terminal_manager.history)

    for index in 0 ..< _terminal_manager.log_count {
        entry := get_terminal_log_entry(index)
        destroy_terminal_log_entry(entry)
    }

    delete(_terminal_manager.current_namespace, _terminal_manager.allocator)
    delete(_terminal_manager.current_path, _terminal_manager.allocator)
    delete(_terminal_manager.current_prompt, _terminal_manager.allocator)

    _terminal_manager.history = nil
    _terminal_manager.log_head = 0
    _terminal_manager.log_count = 0
    _terminal_manager.is_initialised = false
}

// =============================================================================
// Public Command & Alias Registration API
// =============================================================================

terminal_register_command :: proc(name: string, procedure: Terminal_Command_Proc, description: string = "", usage: string = "") {
    register_command_impl(name, procedure, SCRIPT_REFERENCE_NIL, description, usage, warn_on_override = true)
}

terminal_unregister_command :: proc(name: string) -> bool {
    if !_terminal_manager.is_initialised || len(name) == 0 {
        return false
    }

    command_buffer: [64]u8
    normalised_name := normalise_command_name(name, &command_buffer)

    if _, exists := _terminal_manager.commands[normalised_name]; !exists {
        return false
    }

    stored_key, command := delete_key(&_terminal_manager.commands, normalised_name)
    delete(command.description, _terminal_manager.allocator)
    delete(command.usage, _terminal_manager.allocator)
    if command.script_reference != SCRIPT_REFERENCE_NIL {
        script_destroy_reference(&command.script_reference)
    }
    delete(stored_key, _terminal_manager.allocator)

    return true
}

@(private)
terminal_register_script_command :: proc(name: string, reference: Script_Reference, description: string = "", usage: string = "") {
    register_command_impl(name, nil, reference, description, usage, warn_on_override = false)
}

terminal_register_alias :: proc(name: string, expansion: string) -> bool {
    if !_terminal_manager.is_initialised {
        return false
    }

    trimmed_name := strings.trim_space(name)
    trimmed_expansion := strings.trim_space(expansion)
    if len(trimmed_name) == 0 || len(trimmed_expansion) == 0 {
        return false
    }

    alias_buffer: [64]u8
    normalised_name := normalise_command_name(trimmed_name, &alias_buffer)

    if normalised_name == "alias" {
        terminal_log("Cannot create an alias named 'alias'")
        return false
    }

    if existing_expansion, exists := _terminal_manager.aliases[normalised_name]; exists {
        delete(existing_expansion, _terminal_manager.allocator)
        _terminal_manager.aliases[normalised_name] = strings.clone(trimmed_expansion, _terminal_manager.allocator)
    } else {
        cloned_name := strings.clone(normalised_name, _terminal_manager.allocator)
        _terminal_manager.aliases[cloned_name] = strings.clone(trimmed_expansion, _terminal_manager.allocator)
    }

    return true
}

terminal_unregister_alias :: proc(name: string) -> bool {
    if !_terminal_manager.is_initialised || len(name) == 0 {
        return false
    }

    alias_buffer: [64]u8
    normalised_name := normalise_command_name(name, &alias_buffer)

    if _, exists := _terminal_manager.aliases[normalised_name]; !exists {
        return false
    }

    stored_key, expansion := delete_key(&_terminal_manager.aliases, normalised_name)
    delete(expansion, _terminal_manager.allocator)
    delete(stored_key, _terminal_manager.allocator)

    return true
}

terminal_clear_aliases :: proc() {
    if !_terminal_manager.is_initialised {
        return
    }

    for alias_name, expansion in _terminal_manager.aliases {
        delete(alias_name, _terminal_manager.allocator)
        delete(expansion, _terminal_manager.allocator)
    }
    clear(&_terminal_manager.aliases)
}

// =============================================================================
// Public Inspection & Controls
// =============================================================================

terminal_is_open :: #force_inline proc() -> bool {
    return _terminal_manager.is_open
}

terminal_toggle :: proc() {
    terminal_set_open(!_terminal_manager.is_open)
}

terminal_set_open :: proc(open: bool) {
    if !_terminal_manager.is_initialised || _terminal_manager.is_open == open {
        return
    }

    _terminal_manager.is_open = open

    if _terminal_manager.is_open {
        _terminal_manager.scroll_offset = 0
    }

    event_emit(EVENT_TERMINAL_TOGGLED, open)
}

terminal_set_scale :: proc(scale: f32) {
    _terminal_manager.scale = clamp(scale, 0.5, 3.0)
}

terminal_get_scale :: proc() -> f32 {
    return _terminal_manager.scale
}

terminal_clear :: proc() {
    if !_terminal_manager.is_initialised {
        return
    }

    for index in 0 ..< _terminal_manager.log_count {
        entry := get_terminal_log_entry(index)
        destroy_terminal_log_entry(entry)
    }
    _terminal_manager.log_head = 0
    _terminal_manager.log_count = 0
    _terminal_manager.scroll_offset = 0
}

// =============================================================================
// Theme Configuration
// =============================================================================

terminal_set_theme :: proc(theme: Terminal_Theme) {
    _terminal_manager.theme = theme
}

terminal_get_theme :: #force_inline proc() -> Terminal_Theme {
    return _terminal_manager.theme
}

terminal_reset_theme :: proc() {
    _terminal_manager.theme = DEFAULT_TERMINAL_THEME
}

terminal_load_theme :: proc(resource_id: string) -> bool {
    Theme_JSON :: struct {
        panel_background: Maybe(string),
        border:           Maybe(string),
        divider:          Maybe(string),
        prompt:           Maybe(string),
        input_text:       Maybe(string),
        cursor:           Maybe(string),
        timestamp:        Maybe(string),
        location:         Maybe(string),
        scroll_badge:     Maybe(string),
    }

    raw_bytes, read_success := vfs_read_bytes(resource_id, .Files, context.temp_allocator)
    if !read_success {
        terminal_log("theme: '%s': No such file", resource_id)
        return false
    }

    data: Theme_JSON
    if !vfs_unmarshal_json(raw_bytes, &data) {
        terminal_log("theme: failed to parse '%s'", resource_id)
        return false
    }

    theme := DEFAULT_TERMINAL_THEME

    apply_theme_colour(&theme.panel_background, data.panel_background, "panel_background")
    apply_theme_colour(&theme.border, data.border, "border")
    apply_theme_colour(&theme.divider, data.divider, "divider")
    apply_theme_colour(&theme.prompt, data.prompt, "prompt")
    apply_theme_colour(&theme.input_text, data.input_text, "input_text")
    apply_theme_colour(&theme.cursor, data.cursor, "cursor")
    apply_theme_colour(&theme.timestamp, data.timestamp, "timestamp")
    apply_theme_colour(&theme.location, data.location, "location")
    apply_theme_colour(&theme.scroll_badge, data.scroll_badge, "scroll_badge")

    terminal_set_theme(theme)
    terminal_log("Loaded terminal theme from '%s'", resource_id)

    return true
}

@(private = "file")
apply_theme_colour :: proc(target: ^Colour, value: Maybe(string), field_name: string) {
    colour_string, has_value := value.?
    if !has_value {
        return
    }

    parsed_colour, parsed := parse_colour(colour_string)
    if !parsed {
        terminal_log("theme: invalid colour '%s' for '%s'", colour_string, field_name)
        return
    }

    target^ = parsed_colour
}

// =============================================================================
// Logging Configuration
// =============================================================================

terminal_set_colour_enabled :: proc(enabled: bool) {
    _terminal_manager.log_config.use_colour = enabled
}

terminal_is_colour_enabled :: #force_inline proc() -> bool {
    return _terminal_manager.log_config.use_colour
}

terminal_set_timestamp_enabled :: proc(enabled: bool) {
    _terminal_manager.log_config.show_timestamp = enabled
}

terminal_is_timestamp_enabled :: #force_inline proc() -> bool {
    return _terminal_manager.log_config.show_timestamp
}

terminal_set_location_enabled :: proc(enabled: bool) {
    _terminal_manager.log_config.show_location = enabled
}

terminal_is_location_enabled :: #force_inline proc() -> bool {
    return _terminal_manager.log_config.show_location
}

terminal_set_echo_to_console :: proc(enabled: bool) {
    _terminal_manager.log_config.echo_to_console = enabled
}

terminal_is_echo_to_console :: #force_inline proc() -> bool {
    return _terminal_manager.log_config.echo_to_console
}

terminal_set_indent :: proc(indentation_level: int) {
    _terminal_manager.log_config.indent = max(0, indentation_level)
}

terminal_get_indent :: #force_inline proc() -> int {
    return _terminal_manager.log_config.indent
}

terminal_reset_indent :: proc() {
    _terminal_manager.log_config.indent = 0
}

terminal_increase_indent :: proc() {
    _terminal_manager.log_config.indent += 1
}

@(deferred_out = terminal_decrease_indent)
terminal_increase_indent_temp :: proc() {
    terminal_increase_indent()
}

terminal_decrease_indent :: proc() {
    _terminal_manager.log_config.indent = max(0, _terminal_manager.log_config.indent - 1)
}

// =============================================================================
// Logging
// =============================================================================

terminal_log :: proc(text: string, arguments: ..any, location := #caller_location) {
    message := len(arguments) > 0 ? fmt.tprintf(text, ..arguments) : text
    terminal_emit_log(message, is_command = false, location = location)
}

// =============================================================================
// Rendering
// =============================================================================

@(private)
terminal_draw :: proc() {
    if !_terminal_manager.is_initialised || !_terminal_manager.is_open {
        return
    }

    screen_width, screen_height := get_window_size()
    font := get_default_font_handle()
    theme := &_terminal_manager.theme
    use_colour := _terminal_manager.log_config.use_colour

    content_scale := get_window_content_scale().y
    scale := _terminal_manager.scale * content_scale
    font_size := TERMINAL_FONT_SIZE * scale
    padding := TERMINAL_PADDING * scale
    bar_height := TERMINAL_BAR_HEIGHT * scale
    line_height := font_size + padding
    gutter_x := padding * 2
    tab_stop_x := TERMINAL_TAB_STOP_X * scale
    border_thickness := max(1.0, content_scale)

    available_log_height := max(0.0, screen_height - bar_height - padding * 2)
    maximum_visible_for_window := line_height > 0.0 ? int(available_log_height / line_height) : 0

    total_logs := _terminal_manager.log_count
    visible_count := min(total_logs, min(TERMINAL_MAX_VISIBLE_LOGS, maximum_visible_for_window))

    logs_height := f32(visible_count) * line_height
    panel_height := logs_height + bar_height + (visible_count > 0 ? padding * 2 : 0)
    panel_y := max(0.0, screen_height - panel_height)

    draw_rectangle(Rectangle{0, panel_y, screen_width, panel_height}, theme.panel_background)
    draw_rectangle(Rectangle{0, panel_y, screen_width, border_thickness}, theme.border)

    if visible_count > 0 {
        maximum_scroll := max(0, total_logs - visible_count)
        clamped_scroll := clamp(_terminal_manager.scroll_offset, 0, maximum_scroll)
        start_index := max(0, total_logs - visible_count - clamped_scroll)
        end_index := min(total_logs, start_index + visible_count)

        for index in start_index ..< end_index {
            entry := get_terminal_log_entry(index)
            row_index := index - start_index
            line_y := panel_y + padding + f32(row_index) * line_height

            message_colour := theme.input_text
            scaled_left_width := entry.left_width * scale
            cursor_x := gutter_x

            if len(entry.timestamp) > 0 {
                timestamp_colour := use_colour ? theme.timestamp : theme.input_text
                draw_text(font, entry.timestamp, Vector2{cursor_x, line_y}, font_size, timestamp_colour)
                timestamp_width, _ := measure_text(font, entry.timestamp, font_size)
                cursor_x += timestamp_width
            }

            if entry.is_command {
                prompt_colour := use_colour ? theme.prompt : theme.input_text
                if entry.split_index != -1 {
                    prompt_part := entry.text[:entry.split_index]
                    command_part := entry.text[entry.split_index + 1:]
                    draw_text(font, prompt_part, Vector2{cursor_x, line_y}, font_size, prompt_colour)
                    draw_text(font, command_part, Vector2{cursor_x + scaled_left_width + 8.0 * scale, line_y}, font_size, message_colour)
                } else {
                    draw_text(font, entry.text, Vector2{cursor_x, line_y}, font_size, message_colour)
                }
            } else {
                if entry.indent_spaces > 0 {
                    spaces := TERMINAL_INDENT_SPACES
                    indent_width, _ := measure_text(font, spaces[:entry.indent_spaces], font_size)
                    cursor_x += indent_width
                }

                message_end_x := cursor_x

                if entry.split_index != -1 {
                    left_column := entry.text[:entry.split_index]
                    right_column := entry.text[entry.split_index + 1:]
                    draw_rich_text(font, left_column, Vector2{cursor_x, line_y}, font_size, message_colour)

                    right_x := max(cursor_x + tab_stop_x, cursor_x + scaled_left_width + 16.0 * scale)
                    draw_rich_text(font, right_column, Vector2{right_x, line_y}, font_size, message_colour)
                    right_column_width, _ := measure_rich_text(font, right_column, font_size)
                    message_end_x = right_x + right_column_width
                } else {
                    draw_rich_text(font, entry.text, Vector2{cursor_x, line_y}, font_size, message_colour)
                    text_width, _ := measure_rich_text(font, entry.text, font_size)
                    message_end_x = cursor_x + text_width
                }

                if len(entry.location_suffix) > 0 {
                    location_colour := use_colour ? theme.location : theme.input_text
                    draw_text(font, entry.location_suffix, Vector2{message_end_x, line_y}, font_size, location_colour)
                }
            }
        }

        if clamped_scroll > 0 {
            badge_buffer: [32]u8
            badge := buffer_format_string(&badge_buffer, "[Scroll +%d]", clamped_scroll)

            badge_width, _ := measure_text(font, badge, font_size)
            badge_colour := use_colour ? theme.scroll_badge : theme.input_text
            draw_text(font, badge, Vector2{screen_width - badge_width - 16 * scale, panel_y + 8 * scale}, font_size, badge_colour)
        }

        divider_y := screen_height - bar_height
        draw_rectangle(Rectangle{0, divider_y, screen_width, border_thickness}, theme.divider)
    }

    input_text_y := screen_height - bar_height + (bar_height - font_size) * 0.5 - scale

    prompt_string := _terminal_manager.current_prompt
    draw_text(font, prompt_string, Vector2{gutter_x, input_text_y}, font_size, theme.prompt)

    prompt_width, _ := measure_text(font, prompt_string, font_size)
    text_x := gutter_x + prompt_width + 8.0 * scale

    input_buffer: [1024]u8
    current_input, cursor_byte_offset := runes_to_stack_string(_terminal_manager.buffer[:_terminal_manager.buffer_length], &input_buffer, _terminal_manager.cursor_position)
    draw_text(font, current_input, Vector2{text_x, input_text_y}, font_size, theme.input_text)

    if math.mod(_terminal_manager.blink_timer, 1.0) < 0.5 {
        cursor_text := current_input[:cursor_byte_offset]
        cursor_offset, _ := measure_text(font, cursor_text, font_size)

        cursor_rectangle := Rectangle {
            x      = text_x + cursor_offset + 1.0,
            y      = input_text_y + 1.0,
            width  = 3.0 * scale,
            height = font_size,
        }
        draw_rectangle(cursor_rectangle, theme.cursor)
    }
}

@(private = "file")
debug_panel_draw :: proc() {
    if !_terminal_manager.is_initialised || !_terminal_manager.show_debug_panel {
        return
    }
    text_buffer: [16]u8

    screen_width, _ := get_window_size()
    font := get_default_font_handle()
    theme := &_terminal_manager.theme

    content_scale := get_window_content_scale().y
    scale := _terminal_manager.scale * content_scale
    font_size := TERMINAL_FONT_SIZE * scale
    padding := TERMINAL_PADDING * scale
    bar_height := TERMINAL_BAR_HEIGHT * scale
    gutter := padding * 2
    border_thickness := max(1.0, content_scale)

    fps := buffer_format_string(&text_buffer, "%d", get_fps())

    draw_rectangle(Rectangle{0, 0, screen_width, bar_height}, theme.panel_background)
    draw_rectangle(Rectangle{0, bar_height, screen_width, border_thickness}, theme.border)

    draw_text(font, "FPS:", Vector2{gutter, (bar_height - font_size) * 0.5 - scale}, font_size, theme.prompt)
    draw_text(font, fps, Vector2{gutter + (54 * scale), (bar_height - font_size) * 0.5 - scale}, font_size, theme.input_text)
}

// =============================================================================
// Shell Input Dispatch & Routing
// =============================================================================

@(private = "file")
dispatch_terminal_input :: proc(raw_line: string) {
    clean_line := strings.trim_space(raw_line)
    if len(clean_line) == 0 {
        return
    }

    resolved_line := expand_terminal_aliases(clean_line, context.temp_allocator)
    if len(resolved_line) == 0 {
        return
    }

    // 1. Explicit Lua evaluation prefixes: '=' or 'lua '
    if strings.has_prefix(resolved_line, "=") {
        lua_expression := strings.trim_space(resolved_line[1:])
        evaluate_lua_expression(lua_expression)
        return
    }

    if resolved_line == "lua" || strings.has_prefix(resolved_line, "lua ") {
        lua_code := len(resolved_line) > 3 ? strings.trim_space(resolved_line[4:]) : ""
        execute_lua_statement(lua_code)
        return
    }

    // 2. Shell Command Dispatch
    tokens := parse_shell_tokens(resolved_line, context.temp_allocator)
    if len(tokens) == 0 {
        return
    }

    command_name_buffer: [64]u8
    command_name := normalise_command_name(tokens[0], &command_name_buffer)
    arguments := tokens[1:]

    if command, found := _terminal_manager.commands[command_name]; found {
        if command.procedure != nil {
            command.procedure(arguments)
            return
        }

        if command.script_reference != SCRIPT_REFERENCE_NIL {
            dispatch_script_command(command.script_reference, arguments)
            return
        }
    }

    // 3. Fallback: Attempt Lua statement execution, or output friendly guidance
    if script_is_ready() {
        if _, execute_success := script_execute(resolved_line); execute_success {
            return
        }
    }

    terminal_log("Command '%s' not recognised. Type 'help' for available commands or prefix with '=' for Lua evaluation.", tokens[0])
}

@(private = "file")
expand_terminal_aliases :: proc(line: string, allocator := context.temp_allocator) -> string {
    current_line := strings.trim_space(line)
    if len(current_line) == 0 || len(_terminal_manager.aliases) == 0 {
        return current_line
    }

    visited_aliases := make(map[string]bool, 8, context.temp_allocator)
    command_name_buffer: [64]u8

    for _ in 0 ..< TERMINAL_MAX_ALIAS_EXPANSION_DEPTH {
        if strings.has_prefix(current_line, "=") || current_line == "lua" || strings.has_prefix(current_line, "lua ") {
            break
        }

        if current_line[0] == '"' || current_line[0] == '\'' {
            break
        }

        first_token_end := 0
        for first_token_end < len(current_line) && current_line[first_token_end] != ' ' && current_line[first_token_end] != '\t' {
            first_token_end += 1
        }

        first_token := current_line[:first_token_end]
        normalised_name := normalise_command_name(first_token, &command_name_buffer)

        if normalised_name in visited_aliases {
            break
        }

        expansion, is_alias := _terminal_manager.aliases[normalised_name]
        if !is_alias {
            break
        }

        visited_aliases[normalised_name] = true
        remainder := strings.trim_left(current_line[first_token_end:], " \t")

        if len(remainder) > 0 {
            current_line = strings.trim_space(fmt.tprintf("%s %s", expansion, remainder))
        } else {
            current_line = strings.trim_space(expansion)
        }
    }

    if current_line == line {
        return line
    }

    return strings.clone(current_line, allocator)
}

@(private)
normalise_command_name :: #force_inline proc(name: string, buffer: ^[$N]u8, fallback_allocator := context.temp_allocator) -> string {
    if len(name) > N {
        return strings.to_lower(name, fallback_allocator)
    }

    ascii_to_lower_bytes(buffer[:len(name)], name)

    return string(buffer[:len(name)])
}

@(private = "file")
evaluate_lua_expression :: proc(expression: string) {
    if !script_is_ready() {
        terminal_log("Script runtime is not initialised.")
        return
    }

    output, _ := script_eval(expression, context.temp_allocator)
    if len(output) > 0 {
        terminal_log(output)
    }
}

@(private = "file")
execute_lua_statement :: proc(code: string) {
    if !script_is_ready() {
        terminal_log("Script runtime is not initialised.")
        return
    }

    if error_message, execute_success := script_execute(code); !execute_success {
        terminal_log(error_message)
    }
}

@(private = "file")
dispatch_script_command :: proc(reference: Script_Reference, arguments: []string) {
    arguments_copy := arguments

    script_call_reference(reference, proc(L: ^lua.State, user_data: rawptr) -> i32 {
            arguments_pointer := (^[]string)(user_data)^
            lua.newtable(L)
            for argument, index in arguments_pointer {
                lua_push_string(L, argument)
                lua.rawseti(L, -2, lua.Integer(index + 1))
            }
            return 1
        }, &arguments_copy)
}

@(private = "file")
parse_shell_tokens :: proc(line: string, allocator := context.temp_allocator) -> []string {
    tokens := make([dynamic]string, allocator)
    trimmed := strings.trim_space(line)
    total_length := len(trimmed)
    index := 0

    for index < total_length {
        for index < total_length && (trimmed[index] == ' ' || trimmed[index] == '\t') {
            index += 1
        }
        if index >= total_length {
            break
        }

        quote_character := trimmed[index]
        if quote_character == '"' || quote_character == '\'' {
            index += 1
            token_start := index

            for index < total_length && trimmed[index] != quote_character {
                if trimmed[index] == '\\' && index + 1 < total_length {
                    index += 2
                } else {
                    index += 1
                }
            }

            token_end := index
            if index < total_length && trimmed[index] == quote_character {
                index += 1
            }

            raw_token := trimmed[token_start:token_end]
            clean_token, _ := strings.replace_all(raw_token, "\\\"", "\"", allocator)
            clean_token, _ = strings.replace_all(clean_token, "\\'", "'", allocator)
            append(&tokens, clean_token)
        } else {
            token_start := index
            for index < total_length && trimmed[index] != ' ' && trimmed[index] != '\t' {
                index += 1
            }
            append(&tokens, trimmed[token_start:index])
        }
    }

    return tokens[:]
}

// =============================================================================
// Private Helpers
// =============================================================================

@(private = "file")
is_terminal_key_triggered :: #force_inline proc(key: Key) -> bool {
    return is_key_pressed_raw(key) || is_key_pressed_repeat_raw(key)
}

@(private = "file")
register_command_impl :: proc(name: string, procedure: Terminal_Command_Proc, script_reference: Script_Reference, description: string, usage: string, warn_on_override: bool) {
    if !_terminal_manager.is_initialised || len(name) == 0 {
        return
    }

    command_buffer: [64]u8
    normalised_name := normalise_command_name(name, &command_buffer)

    map_key := normalised_name
    if existing_command, exists := _terminal_manager.commands[normalised_name]; exists {
        if warn_on_override {
            terminal_log("Command '%s' already registered, overriding!", normalised_name)
        }

        delete(existing_command.description, _terminal_manager.allocator)
        delete(existing_command.usage, _terminal_manager.allocator)

        if existing_command.script_reference != SCRIPT_REFERENCE_NIL {
            script_destroy_reference(&existing_command.script_reference)
        }
    } else {
        map_key = strings.clone(normalised_name, _terminal_manager.allocator)
    }

    _terminal_manager.commands[map_key] = Terminal_Command {
        procedure        = procedure,
        description      = strings.clone(description, _terminal_manager.allocator),
        usage            = strings.clone(usage, _terminal_manager.allocator),
        script_reference = script_reference,
    }
}

@(private = "file")
terminal_emit_log :: proc(message: string, is_command: bool = false, location := #caller_location) {
    if !_terminal_manager.is_initialised {
        return
    }

    configuration := &_terminal_manager.log_config
    default_font := get_default_font_handle()
    split_index := -1
    left_width: f32 = 0.0

    if is_command {
        if greater_than_index := strings.index(message, " > "); greater_than_index != -1 {
            split_index = greater_than_index + 2
            left_width, _ = measure_text(default_font, message[:split_index], TERMINAL_FONT_SIZE)
        }
    } else {
        if tab_index := strings.index_byte(message, '\t'); tab_index != -1 {
            split_index = tab_index
            left_width, _ = measure_rich_text(default_font, message[:split_index], TERMINAL_FONT_SIZE)
        }
    }

    timestamp_text := ""
    if !is_command && configuration.show_timestamp {
        hour, minute, second := time.clock_from_time(time.now())
        timestamp_buffer: [16]u8
        formatted_timestamp := buffer_format_string(&timestamp_buffer, "[%02d:%02d:%02d] ", hour, minute, second)
        timestamp_text = strings.clone(formatted_timestamp, _terminal_manager.allocator)
    }

    location_text := ""
    if !is_command && configuration.show_location && location.file_path != "" {
        location_buffer: [256]u8
        location_text = strings.clone(buffer_format_string(&location_buffer, " (%s:%d)", location.file_path, location.line), _terminal_manager.allocator)
    }

    indentation_space_count := 0
    if !is_command {
        indentation_space_count = min(configuration.indent * 2, len(TERMINAL_INDENT_SPACES))
    }

    entry := Terminal_Log_Entry {
        timestamp       = timestamp_text,
        is_command      = is_command,
        indent_spaces   = indentation_space_count,
        text            = strings.clone(message, _terminal_manager.allocator),
        location_suffix = location_text,
        split_index     = split_index,
        left_width      = left_width,
    }

    if _terminal_manager.log_count < TERMINAL_MAX_LOGS {
        entry_index := (_terminal_manager.log_head + _terminal_manager.log_count) % TERMINAL_MAX_LOGS
        _terminal_manager.logs[entry_index] = entry
        _terminal_manager.log_count += 1
    } else {
        oldest := &_terminal_manager.logs[_terminal_manager.log_head]
        destroy_terminal_log_entry(oldest)
        oldest^ = entry
        _terminal_manager.log_head = (_terminal_manager.log_head + 1) % TERMINAL_MAX_LOGS
    }

    if !is_command && configuration.echo_to_console {
        log.println(.Info, message, location = location)
    }
}

@(private = "file")
destroy_terminal_log_entry :: proc(entry: ^Terminal_Log_Entry) {
    if len(entry.timestamp) > 0 {
        delete(entry.timestamp, _terminal_manager.allocator)
        entry.timestamp = ""
    }

    if len(entry.text) > 0 {
        delete(entry.text, _terminal_manager.allocator)
        entry.text = ""
    }

    if len(entry.location_suffix) > 0 {
        delete(entry.location_suffix, _terminal_manager.allocator)
        entry.location_suffix = ""
    }
}

@(private = "file")
get_terminal_log_entry :: #force_inline proc(index: int) -> ^Terminal_Log_Entry {
    actual_index := (_terminal_manager.log_head + index) % TERMINAL_MAX_LOGS
    return &_terminal_manager.logs[actual_index]
}

@(private = "file")
set_terminal_buffer_text :: proc(text: string) {
    runes := utf8.string_to_runes(text, context.temp_allocator)
    length := min(len(runes), TERMINAL_MAX_BUFFER - 1)
    copy(_terminal_manager.buffer[:], runes[:length])
    _terminal_manager.buffer_length = length
    _terminal_manager.cursor_position = length
}

@(private = "file")
runes_to_stack_string :: proc(runes: []rune, buffer: ^[1024]u8, cursor_rune_index: int = -1) -> (text: string, cursor_byte_offset: int) {
    offset := 0
    cursor_byte_offset = -1

    for single_rune, rune_index in runes {
        if rune_index == cursor_rune_index {
            cursor_byte_offset = offset
        }

        encoded_bytes, byte_width := utf8.encode_rune(single_rune)
        if offset + byte_width > len(buffer) {
            break
        }
        copy(buffer[offset:], encoded_bytes[:byte_width])
        offset += byte_width
    }

    if cursor_byte_offset == -1 {
        cursor_byte_offset = offset
    }

    return string(buffer[:offset]), cursor_byte_offset
}
