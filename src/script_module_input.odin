package slate

import "base:runtime"
import "core:strings"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants
// =============================================================================

@(private = "file")
MAXIMUM_INPUT_NAME_LENGTH :: 32

// =============================================================================
// Parsing Helpers
// =============================================================================

@(private = "file")
normalise_input_name_to_stack :: proc(name: string, buffer: ^[MAXIMUM_INPUT_NAME_LENGTH]u8) -> (normalised: string, valid: bool) {
    trimmed_name := strings.trim_space(name)
    name_length := len(trimmed_name)

    if name_length == 0 || name_length > MAXIMUM_INPUT_NAME_LENGTH {
        return "", false
    }

    for index in 0 ..< name_length {
        character := trimmed_name[index]
        if character >= 'A' && character <= 'Z' {
            buffer[index] = character + 32
        } else {
            buffer[index] = character
        }
    }

    return string(buffer[:name_length]), true
}

@(private = "file")
string_to_key :: proc(name: string) -> (Key, bool) {
    trimmed_name := strings.trim_space(name)
    name_length := len(trimmed_name)

    if name_length == 0 || name_length > MAXIMUM_INPUT_NAME_LENGTH {
        return .KEY_NULL, false
    }

    // Fast path: Single ASCII characters (letters, digits, symbols)
    if name_length == 1 {
        character := trimmed_name[0]
        switch character {
        case 'a' ..= 'z':
            return Key(character - 'a' + 'A'), true
        case 'A' ..= 'Z', '0' ..= '9':
            return Key(character), true
        case ' ':
            return .SPACE, true
        case ',':
            return .COMMA, true
        case '.':
            return .PERIOD, true
        case '/':
            return .SLASH, true
        case ';':
            return .SEMICOLON, true
        case '=':
            return .EQUAL, true
        case '-':
            return .MINUS, true
        case '[':
            return .LEFT_BRACKET, true
        case ']':
            return .RIGHT_BRACKET, true
        case '\\':
            return .BACKSLASH, true
        case '`':
            return .GRAVE, true
        case '\'':
            return .APOSTROPHE, true
        }
    }

    stack_buffer: [MAXIMUM_INPUT_NAME_LENGTH]u8
    normalised_name, valid := normalise_input_name_to_stack(trimmed_name, &stack_buffer)
    if !valid {
        return .KEY_NULL, false
    }

    switch normalised_name {
    case "space":
        return .SPACE, true
    case "escape", "esc":
        return .ESCAPE, true
    case "enter", "return":
        return .ENTER, true
    case "tab":
        return .TAB, true
    case "backspace":
        return .BACKSPACE, true
    case "insert":
        return .INSERT, true
    case "delete", "del":
        return .DELETE, true
    case "right":
        return .RIGHT, true
    case "left":
        return .LEFT, true
    case "down":
        return .DOWN, true
    case "up":
        return .UP, true
    case "page_up", "pageup":
        return .PAGE_UP, true
    case "page_down", "pagedown":
        return .PAGE_DOWN, true
    case "home":
        return .HOME, true
    case "end":
        return .END, true
    case "caps_lock", "capslock":
        return .CAPS_LOCK, true
    case "scroll_lock":
        return .SCROLL_LOCK, true
    case "num_lock", "numlock":
        return .NUM_LOCK, true
    case "print_screen":
        return .PRINT_SCREEN, true
    case "pause":
        return .PAUSE, true

    // Function keys
    case "f1":
        return .F1, true
    case "f2":
        return .F2, true
    case "f3":
        return .F3, true
    case "f4":
        return .F4, true
    case "f5":
        return .F5, true
    case "f6":
        return .F6, true
    case "f7":
        return .F7, true
    case "f8":
        return .F8, true
    case "f9":
        return .F9, true
    case "f10":
        return .F10, true
    case "f11":
        return .F11, true
    case "f12":
        return .F12, true

    // Modifiers
    case "shift", "left_shift", "lshift":
        return .LEFT_SHIFT, true
    case "right_shift", "rshift":
        return .RIGHT_SHIFT, true
    case "ctrl", "control", "left_control", "lctrl":
        return .LEFT_CONTROL, true
    case "right_control", "rctrl":
        return .RIGHT_CONTROL, true
    case "alt", "left_alt", "lalt":
        return .LEFT_ALT, true
    case "right_alt", "ralt":
        return .RIGHT_ALT, true
    case "super", "left_super", "cmd", "win":
        return .LEFT_SUPER, true
    case "right_super":
        return .RIGHT_SUPER, true
    case "grave", "tilde":
        return .GRAVE, true

    // Numpad / Keypad
    case "kp_0", "numpad_0":
        return .KP_0, true
    case "kp_1", "numpad_1":
        return .KP_1, true
    case "kp_2", "numpad_2":
        return .KP_2, true
    case "kp_3", "numpad_3":
        return .KP_3, true
    case "kp_4", "numpad_4":
        return .KP_4, true
    case "kp_5", "numpad_5":
        return .KP_5, true
    case "kp_6", "numpad_6":
        return .KP_6, true
    case "kp_7", "numpad_7":
        return .KP_7, true
    case "kp_8", "numpad_8":
        return .KP_8, true
    case "kp_9", "numpad_9":
        return .KP_9, true
    case "kp_enter", "numpad_enter":
        return .KP_ENTER, true
    }

    return .KEY_NULL, false
}

@(private = "file")
string_to_mouse_button :: proc(name: string) -> (Mouse_Button, bool) {
    stack_buffer: [MAXIMUM_INPUT_NAME_LENGTH]u8
    normalised_name, valid := normalise_input_name_to_stack(name, &stack_buffer)
    if !valid {
        return .LEFT, false
    }

    switch normalised_name {
    case "left", "mouse_left", "mouse1", "m1":
        return .LEFT, true
    case "right", "mouse_right", "mouse2", "m2":
        return .RIGHT, true
    case "middle", "mouse_middle", "mouse3", "m3":
        return .MIDDLE, true
    case "side", "mouse4", "m4":
        return .SIDE, true
    case "extra", "mouse5", "m5":
        return .EXTRA, true
    case "forward", "mouse6", "m6":
        return .FORWARD, true
    case "back", "mouse7", "m7":
        return .BACK, true
    }

    return .LEFT, false
}

@(private = "file")
string_to_gamepad_button :: proc(name: string) -> (Gamepad_Button, bool) {
    stack_buffer: [MAXIMUM_INPUT_NAME_LENGTH]u8
    normalised_name, valid := normalise_input_name_to_stack(name, &stack_buffer)
    if !valid {
        return .UNKNOWN, false
    }

    switch normalised_name {
    case "dpad_up", "left_face_up":
        return .LEFT_FACE_UP, true
    case "dpad_right", "left_face_right":
        return .LEFT_FACE_RIGHT, true
    case "dpad_down", "left_face_down":
        return .LEFT_FACE_DOWN, true
    case "dpad_left", "left_face_left":
        return .LEFT_FACE_LEFT, true
    case "y", "triangle", "right_face_up":
        return .RIGHT_FACE_UP, true
    case "b", "circle", "right_face_right":
        return .RIGHT_FACE_RIGHT, true
    case "a", "cross", "right_face_down":
        return .RIGHT_FACE_DOWN, true
    case "x", "square", "right_face_left":
        return .RIGHT_FACE_LEFT, true
    case "lb", "l1", "left_shoulder", "left_trigger_1":
        return .LEFT_TRIGGER_1, true
    case "lt", "l2", "left_trigger_2":
        return .LEFT_TRIGGER_2, true
    case "rb", "r1", "right_shoulder", "right_trigger_1":
        return .RIGHT_TRIGGER_1, true
    case "rt", "r2", "right_trigger_2":
        return .RIGHT_TRIGGER_2, true
    case "select", "back", "middle_left":
        return .MIDDLE_LEFT, true
    case "home", "guide", "middle":
        return .MIDDLE, true
    case "start", "menu", "middle_right":
        return .MIDDLE_RIGHT, true
    case "l3", "left_thumb":
        return .LEFT_THUMB, true
    case "r3", "right_thumb":
        return .RIGHT_THUMB, true
    }

    return .UNKNOWN, false
}

@(private = "file")
string_to_gamepad_axis :: proc(name: string) -> (Gamepad_Axis, bool) {
    stack_buffer: [MAXIMUM_INPUT_NAME_LENGTH]u8
    normalised_name, valid := normalise_input_name_to_stack(name, &stack_buffer)
    if !valid {
        return .LEFT_X, false
    }

    switch normalised_name {
    case "left_x", "lx":
        return .LEFT_X, true
    case "left_y", "ly":
        return .LEFT_Y, true
    case "right_x", "rx":
        return .RIGHT_X, true
    case "right_y", "ry":
        return .RIGHT_Y, true
    case "left_trigger", "lt":
        return .LEFT_TRIGGER, true
    case "right_trigger", "rt":
        return .RIGHT_TRIGGER, true
    }

    return .LEFT_X, false
}

@(private = "file")
string_to_cursor :: proc(name: string) -> (Cursor, bool) {
    stack_buffer: [MAXIMUM_INPUT_NAME_LENGTH]u8
    normalised_name, valid := normalise_input_name_to_stack(name, &stack_buffer)
    if !valid {
        return .DEFAULT, false
    }

    switch normalised_name {
    case "default":
        return .DEFAULT, true
    case "arrow":
        return .ARROW, true
    case "ibeam":
        return .IBEAM, true
    case "crosshair":
        return .CROSSHAIR, true
    case "pointing_hand", "hand":
        return .POINTING_HAND, true
    case "resize_ew":
        return .RESIZE_EW, true
    case "resize_ns":
        return .RESIZE_NS, true
    case "resize_nwse":
        return .RESIZE_NWSE, true
    case "resize_nesw":
        return .RESIZE_NESW, true
    case "resize_all":
        return .RESIZE_ALL, true
    case "not_allowed":
        return .NOT_ALLOWED, true
    }

    return .DEFAULT, false
}

@(private = "file")
lua_argument_cursor :: proc(L: ^lua.State, index: i32, default_cursor := Cursor.DEFAULT) -> Cursor {
    if lua.type(L, index) == .NUMBER {
        return Cursor(clamp(lua_argument_integer(L, index), int(Cursor.DEFAULT), int(Cursor.NOT_ALLOWED)))
    }

    if lua.type(L, index) == .STRING {
        if cursor, parsed := string_to_cursor(lua_argument_string(L, index)); parsed {
            return cursor
        }
    }

    return default_cursor
}

@(private = "file")
lua_input_set_mouse_cursor :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_mouse_cursor(lua_argument_cursor(L, 1))

    return 0
}

@(private = "file")
lua_input_get_mouse_cursor :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_integer(L, int(get_mouse_cursor()))
}

@(private = "file")
lua_input_get_gamepad_axis_count :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    gamepad := Gamepad(lua_argument_integer(L, 1, 0))

    return lua_return_integer(L, get_gamepad_axis_count(gamepad))
}

@(private = "file")
lua_input_bind_action_key :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    action_name := lua_argument_string(L, 1)
    key := lua_argument_key(L, 2)
    if len(action_name) > 0 && key != .KEY_NULL {
        bind_action_key(action_name, key)
    }

    return 0
}

@(private = "file")
lua_input_bind_action_mouse_button :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    action_name := lua_argument_string(L, 1)
    button := lua_argument_mouse_button(L, 2)
    if len(action_name) > 0 {
        bind_action_mouse_button(action_name, button)
    }

    return 0
}

@(private = "file")
lua_input_bind_action_gamepad_button :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    action_name := lua_argument_string(L, 1)
    button := lua_argument_gamepad_button(L, 2)
    gamepad := Gamepad(lua_argument_integer(L, 3, 0))
    if len(action_name) > 0 && button != .UNKNOWN {
        bind_action_gamepad_button(action_name, button, gamepad)
    }

    return 0
}

@(private = "file")
lua_input_bind_action_gamepad_axis :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    action_name := lua_argument_string(L, 1)
    axis := lua_argument_gamepad_axis(L, 2)
    threshold := lua_argument_float(L, 3, 0.5)
    gamepad := Gamepad(lua_argument_integer(L, 4, 0))
    if len(action_name) > 0 {
        bind_action_gamepad_axis(action_name, axis, threshold, gamepad)
    }

    return 0
}

@(private = "file")
lua_input_bind_axis_keys :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    axis_name := lua_argument_string(L, 1)
    negative_key := lua_argument_key(L, 2)
    positive_key := lua_argument_key(L, 3)
    if len(axis_name) > 0 && negative_key != .KEY_NULL && positive_key != .KEY_NULL {
        bind_axis_keys(axis_name, negative_key, positive_key)
    }

    return 0
}

@(private = "file")
lua_input_bind_axis_gamepad :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    axis_name := lua_argument_string(L, 1)
    gamepad_axis := lua_argument_gamepad_axis(L, 2)
    deadzone := lua_argument_float(L, 3, 0.15)
    gamepad := Gamepad(lua_argument_integer(L, 4, 0))
    scale := lua_argument_float(L, 5, 1.0)
    if len(axis_name) > 0 {
        bind_axis_gamepad(axis_name, gamepad_axis, deadzone, gamepad, scale)
    }

    return 0
}

@(private = "file")
lua_input_bind_axis_gamepad_buttons :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    axis_name := lua_argument_string(L, 1)
    negative := lua_argument_gamepad_button(L, 2)
    positive := lua_argument_gamepad_button(L, 3)
    gamepad := Gamepad(lua_argument_integer(L, 4, 0))
    if len(axis_name) > 0 && negative != .UNKNOWN && positive != .UNKNOWN {
        bind_axis_gamepad_buttons(axis_name, negative, positive, gamepad)
    }

    return 0
}

@(private = "file")
lua_input_clear_action_bindings :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    clear_action_bindings(lua_argument_string(L, 1))

    return 0
}

@(private = "file")
lua_input_clear_axis_bindings :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    clear_axis_bindings(lua_argument_string(L, 1))

    return 0
}

@(private = "file")
lua_input_clear_all_bindings :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    clear_all_bindings()

    return 0
}

@(private = "file")
lua_input_has_clipboard :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, has_clipboard_text())
}

@(private = "file")
lua_argument_key :: proc(L: ^lua.State, index: i32, default_key := Key.KEY_NULL) -> Key {
    if lua.type(L, index) == .NUMBER {
        return Key(lua_argument_integer(L, index))
    }

    if lua.type(L, index) == .STRING {
        if key, parsed := string_to_key(lua_argument_string(L, index)); parsed {
            return key
        }
    }

    return default_key
}

@(private = "file")
lua_argument_mouse_button :: proc(L: ^lua.State, index: i32, default_button := Mouse_Button.LEFT) -> Mouse_Button {
    if lua.type(L, index) == .NUMBER {
        return Mouse_Button(lua_argument_integer(L, index))
    }

    if lua.type(L, index) == .STRING {
        if button, parsed := string_to_mouse_button(lua_argument_string(L, index)); parsed {
            return button
        }
    }

    return default_button
}

@(private = "file")
lua_argument_gamepad_button :: proc(L: ^lua.State, index: i32, default_button := Gamepad_Button.UNKNOWN) -> Gamepad_Button {
    if lua.type(L, index) == .NUMBER {
        return Gamepad_Button(lua_argument_integer(L, index))
    }

    if lua.type(L, index) == .STRING {
        if button, parsed := string_to_gamepad_button(lua_argument_string(L, index)); parsed {
            return button
        }
    }

    return default_button
}

@(private = "file")
lua_argument_gamepad_axis :: proc(L: ^lua.State, index: i32, default_axis := Gamepad_Axis.LEFT_X) -> Gamepad_Axis {
    if lua.type(L, index) == .NUMBER {
        return Gamepad_Axis(lua_argument_integer(L, index))
    }

    if lua.type(L, index) == .STRING {
        if axis, parsed := string_to_gamepad_axis(lua_argument_string(L, index)); parsed {
            return axis
        }
    }

    return default_axis
}

// =============================================================================
// Lua Procedures (Keyboard & Mouse)
// =============================================================================

@(private = "file")
lua_input_is_key_pressed :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_key_pressed(lua_argument_key(L, 1)))
}

@(private = "file")
lua_input_is_key_down :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_key_down(lua_argument_key(L, 1)))
}

@(private = "file")
lua_input_is_key_released :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_key_released(lua_argument_key(L, 1)))
}

@(private = "file")
lua_input_is_key_pressed_repeat :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_key_pressed_repeat(lua_argument_key(L, 1)))
}

@(private = "file")
lua_input_get_char_pressed :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_integer(L, int(get_char_pressed()))
}

@(private = "file")
lua_input_is_mouse_button_pressed :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_mouse_button_pressed(lua_argument_mouse_button(L, 1)))
}

@(private = "file")
lua_input_is_mouse_button_down :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_mouse_button_down(lua_argument_mouse_button(L, 1)))
}

@(private = "file")
lua_input_is_mouse_button_released :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_mouse_button_released(lua_argument_mouse_button(L, 1)))
}

@(private = "file")
lua_input_get_mouse_position :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_vector2(L, get_mouse_position())
}

@(private = "file")
lua_input_get_mouse_delta :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_vector2(L, get_mouse_delta())
}

@(private = "file")
lua_input_get_mouse_wheel :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_float(L, get_mouse_wheel())
}

@(private = "file")
lua_input_set_mouse_locked :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_mouse_locked(lua_argument_boolean(L, 1))

    return 0
}

@(private = "file")
lua_input_is_mouse_locked :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_mouse_locked())
}

@(private = "file")
lua_input_set_cursor_visible :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_cursor_visible(lua_argument_boolean(L, 1))

    return 0
}

@(private = "file")
lua_input_is_cursor_visible :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_cursor_visible())
}

// =============================================================================
// Lua Procedures (Gamepad)
// =============================================================================

@(private = "file")
lua_input_is_gamepad_connected :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    gamepad := Gamepad(lua_argument_integer(L, 1, 0))

    return lua_return_boolean(L, is_gamepad_connected(gamepad))
}

@(private = "file")
lua_input_get_gamepad_name :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    gamepad := Gamepad(lua_argument_integer(L, 1, 0))

    return lua_return_string(L, get_gamepad_name(gamepad, context.temp_allocator))
}

@(private = "file")
lua_input_is_gamepad_button_pressed :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    button := lua_argument_gamepad_button(L, 1)
    gamepad := Gamepad(lua_argument_integer(L, 2, 0))

    return lua_return_boolean(L, is_gamepad_button_pressed(button, gamepad))
}

@(private = "file")
lua_input_is_gamepad_button_down :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    button := lua_argument_gamepad_button(L, 1)
    gamepad := Gamepad(lua_argument_integer(L, 2, 0))

    return lua_return_boolean(L, is_gamepad_button_down(button, gamepad))
}

@(private = "file")
lua_input_is_gamepad_button_released :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    button := lua_argument_gamepad_button(L, 1)
    gamepad := Gamepad(lua_argument_integer(L, 2, 0))

    return lua_return_boolean(L, is_gamepad_button_released(button, gamepad))
}

@(private = "file")
lua_input_get_gamepad_axis :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    axis := lua_argument_gamepad_axis(L, 1)
    deadzone := lua_argument_float(L, 2, 0.15)
    gamepad := Gamepad(lua_argument_integer(L, 3, 0))

    return lua_return_float(L, get_gamepad_axis(axis, deadzone, gamepad))
}

@(private = "file")
lua_input_get_gamepad_trigger :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    axis := lua_argument_gamepad_axis(L, 1, .LEFT_TRIGGER)
    deadzone := lua_argument_float(L, 2, 0.05)
    gamepad := Gamepad(lua_argument_integer(L, 3, 0))

    return lua_return_float(L, get_gamepad_trigger(axis, deadzone, gamepad))
}

@(private = "file")
lua_input_get_gamepad_stick :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    axis_x := lua_argument_gamepad_axis(L, 1, .LEFT_X)
    axis_y := lua_argument_gamepad_axis(L, 2, .LEFT_Y)
    deadzone := lua_argument_float(L, 3, 0.15)
    gamepad := Gamepad(lua_argument_integer(L, 4, 0))

    return lua_return_vector2(L, get_gamepad_stick(axis_x, axis_y, deadzone, gamepad))
}

@(private = "file")
lua_input_set_gamepad_vibration :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    left_motor := lua_argument_float(L, 1, 0.0)
    right_motor := lua_argument_float(L, 2, 0.0)
    duration := lua_argument_float(L, 3, 0.1)
    gamepad := Gamepad(lua_argument_integer(L, 4, 0))

    set_gamepad_vibration(left_motor, right_motor, duration, gamepad)
    return 0
}

@(private = "file")
lua_input_stop_gamepad_vibration :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    gamepad := Gamepad(lua_argument_integer(L, 1, 0))

    stop_gamepad_vibration(gamepad)
    return 0
}

// =============================================================================
// Lua Procedures (Actions & Clipboard)
// =============================================================================

@(private = "file")
lua_input_is_action_pressed :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_action_pressed(lua_argument_string(L, 1)))
}

@(private = "file")
lua_input_is_action_down :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_action_down(lua_argument_string(L, 1)))
}

@(private = "file")
lua_input_is_action_released :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_boolean(L, is_action_released(lua_argument_string(L, 1)))
}

@(private = "file")
lua_input_get_action_axis :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_float(L, get_action_axis(lua_argument_string(L, 1)))
}

@(private = "file")
lua_input_get_last_input_device :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    device := get_last_input_device()

    return lua_return_string(L, device == .Gamepad ? "gamepad" : "keyboard_mouse")
}

@(private = "file")
lua_input_get_clipboard :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()

    return lua_return_string(L, get_clipboard_text(context.temp_allocator))
}

@(private = "file")
lua_input_set_clipboard :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    set_clipboard_text(lua_argument_string(L, 1))

    return 0
}

// =============================================================================
// Function Table & Registration
// =============================================================================

@(private = "file")
MODULE_INPUT_FUNCTIONS := [?]Lua_Function {
    {"is_key_pressed", lua_input_is_key_pressed},
    {"is_key_down", lua_input_is_key_down},
    {"is_key_released", lua_input_is_key_released},
    {"is_key_pressed_repeat", lua_input_is_key_pressed_repeat},
    {"get_char_pressed", lua_input_get_char_pressed},
    {"is_mouse_button_pressed", lua_input_is_mouse_button_pressed},
    {"is_mouse_button_down", lua_input_is_mouse_button_down},
    {"is_mouse_button_released", lua_input_is_mouse_button_released},
    {"get_mouse_position", lua_input_get_mouse_position},
    {"get_mouse_delta", lua_input_get_mouse_delta},
    {"get_mouse_wheel", lua_input_get_mouse_wheel},
    {"set_mouse_locked", lua_input_set_mouse_locked},
    {"is_mouse_locked", lua_input_is_mouse_locked},
    {"set_cursor_visible", lua_input_set_cursor_visible},
    {"is_cursor_visible", lua_input_is_cursor_visible},
    {"is_gamepad_connected", lua_input_is_gamepad_connected},
    {"get_gamepad_name", lua_input_get_gamepad_name},
    {"is_gamepad_button_pressed", lua_input_is_gamepad_button_pressed},
    {"is_gamepad_button_down", lua_input_is_gamepad_button_down},
    {"is_gamepad_button_released", lua_input_is_gamepad_button_released},
    {"get_gamepad_axis", lua_input_get_gamepad_axis},
    {"get_gamepad_trigger", lua_input_get_gamepad_trigger},
    {"get_gamepad_stick", lua_input_get_gamepad_stick},
    {"set_gamepad_vibration", lua_input_set_gamepad_vibration},
    {"stop_gamepad_vibration", lua_input_stop_gamepad_vibration},
    {"is_action_pressed", lua_input_is_action_pressed},
    {"is_action_down", lua_input_is_action_down},
    {"is_action_released", lua_input_is_action_released},
    {"get_action_axis", lua_input_get_action_axis},
    {"get_last_input_device", lua_input_get_last_input_device},
    {"get_clipboard", lua_input_get_clipboard},
    {"set_clipboard", lua_input_set_clipboard},
    {"set_mouse_cursor", lua_input_set_mouse_cursor},
    {"get_mouse_cursor", lua_input_get_mouse_cursor},
    {"get_gamepad_axis_count", lua_input_get_gamepad_axis_count},
    {"bind_action_key", lua_input_bind_action_key},
    {"bind_action_mouse_button", lua_input_bind_action_mouse_button},
    {"bind_action_gamepad_button", lua_input_bind_action_gamepad_button},
    {"bind_action_gamepad_axis", lua_input_bind_action_gamepad_axis},
    {"bind_axis_keys", lua_input_bind_axis_keys},
    {"bind_axis_gamepad", lua_input_bind_axis_gamepad},
    {"bind_axis_gamepad_buttons", lua_input_bind_axis_gamepad_buttons},
    {"clear_action_bindings", lua_input_clear_action_bindings},
    {"clear_axis_bindings", lua_input_clear_axis_bindings},
    {"clear_all_bindings", lua_input_clear_all_bindings},
    {"has_clipboard", lua_input_has_clipboard},
}

@(private = "file")
module_input := Lua_Module{"slate.input", MODULE_INPUT_FUNCTIONS[:]}

@(private)
script_register_module_input :: proc() {
    script_register_module(&module_input)
}
