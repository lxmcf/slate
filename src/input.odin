package slate

import "core:mem"
import "core:strings"

import rl "vendor:raylib"

// =============================================================================
// Constants
// =============================================================================

@(private = "file")
MAXIMUM_GAMEPADS :: 4

// =============================================================================
// Types
// =============================================================================

Key :: rl.KeyboardKey
Mouse_Button :: rl.MouseButton
Cursor :: rl.MouseCursor
Gamepad_Button :: rl.GamepadButton
Gamepad_Axis :: rl.GamepadAxis
Gamepad :: i32

@(private)
Input_Binding :: struct {
    type:    Input_Type,
    code:    int,
    scale:   f32,
    gamepad: Gamepad,
}

@(private)
Action_Binding :: struct {
    inputs: [dynamic]Input_Binding,
}

@(private)
Axis_Binding :: struct {
    inputs:       [dynamic]Input_Binding,
    deadzone:     f32,
    gamepad_axis: Maybe(Gamepad_Axis),
    gamepad:      Gamepad,
}

Input_Type :: enum {
    Keyboard,
    Mouse,
    Gamepad_Button,
}

@(private = "file")
Action_Query_Mode :: enum {
    Pressed,
    Down,
    Released,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_input_manager: struct {
    is_initialised:        bool,
    allocator:             mem.Allocator,
    bindings_action:       map[string]Action_Binding,
    bindings_axis:         map[string]Axis_Binding,
    cursor_locked:         bool,
    cursor_visible:        bool,
    active_cursor_visible: bool,
    cursor:                Cursor,
    active_cursor:         Cursor,
    gamepad_connected:     [MAXIMUM_GAMEPADS]bool,
    terminal_listener:     Event_Listener_Handle,
    frame:                 u64,
    terminal_closed_frame: u64,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
INPUT_SUBSYSTEM :: Subsystem {
    label    = "Input",
    init     = input_init,
    pre_step = input_pre_step,
    step     = input_step,
    shutdown = input_shutdown,
}

@(private = "file")
input_init :: proc() -> bool {
    if _input_manager.is_initialised {
        return true
    }

    _input_manager.allocator = context.allocator
    _input_manager.bindings_action = make(map[string]Action_Binding, 16, _input_manager.allocator)
    _input_manager.bindings_axis = make(map[string]Axis_Binding, 16, _input_manager.allocator)
    _input_manager.cursor_visible = true
    _input_manager.active_cursor_visible = true
    _input_manager.cursor = .DEFAULT
    _input_manager.active_cursor = .DEFAULT

    for gamepad_index in 0 ..< MAXIMUM_GAMEPADS {
        _input_manager.gamepad_connected[gamepad_index] = rl.IsGamepadAvailable(Gamepad(gamepad_index))
    }

    _input_manager.terminal_listener = event_on(EVENT_TERMINAL_TOGGLED, on_terminal_toggled)
    _input_manager.is_initialised = true

    return true
}

@(private = "file")
input_pre_step :: proc(delta_time: f32) {
    // Runs before the terminal's pre_step, so a close later this frame is
    // stamped with this frame's number
    _input_manager.frame += 1
}

// True while the terminal is open, and for the rest of the frame it closes
// on. The key that closed it (Escape or the toggle key) is still down this
// frame, so without this it would also reach the game, e.g. Escape opening
// a pause menu, or the backtick being typed into a text box.
@(private = "file")
input_is_blocked :: #force_inline proc() -> bool {
    return terminal_is_open() || (_input_manager.terminal_closed_frame == _input_manager.frame && _input_manager.frame != 0)
}

@(private = "file")
input_step :: proc(delta_time: f32) {
    terminal_open := terminal_is_open()
    target_cursor := terminal_open ? Cursor.DEFAULT : _input_manager.cursor
    target_visible := terminal_open ? true : _input_manager.cursor_visible

    if target_cursor != _input_manager.active_cursor {
        rl.SetMouseCursor(target_cursor)
        _input_manager.active_cursor = target_cursor
    }

    sync_cursor_visibility(target_visible)

    for gamepad_index in 0 ..< MAXIMUM_GAMEPADS {
        connected := rl.IsGamepadAvailable(Gamepad(gamepad_index))
        if connected != _input_manager.gamepad_connected[gamepad_index] {
            _input_manager.gamepad_connected[gamepad_index] = connected

            if connected {
                event_emit(EVENT_GAMEPAD_CONNECTED, gamepad_index)
            } else {
                event_emit(EVENT_GAMEPAD_DISCONNECTED, gamepad_index)
            }
        }
    }
}

@(private = "file")
input_shutdown :: proc() {
    if !_input_manager.is_initialised {
        return
    }

    event_off(_input_manager.terminal_listener)
    _input_manager.terminal_listener = {}

    for key, &action in _input_manager.bindings_action {
        delete(action.inputs)
        delete(key, _input_manager.allocator)
    }
    delete(_input_manager.bindings_action)

    for key, &axis in _input_manager.bindings_axis {
        delete(axis.inputs)
        delete(key, _input_manager.allocator)
    }
    delete(_input_manager.bindings_axis)

    _input_manager.is_initialised = false
}

// =============================================================================
// Clipboard
// =============================================================================

get_clipboard_text :: proc(allocator := context.temp_allocator) -> string {
    clipboard_cstring := rl.GetClipboardText()

    return strings.clone_from_cstring(clipboard_cstring, allocator)
}

set_clipboard_text :: proc(text: string) {
    text_buffer: [1024]u8

    cstring_text := buffer_write_cstring(&text_buffer, text)
    rl.SetClipboardText(cstring_text)
}

has_clipboard_text :: proc() -> bool {
    clipboard_cstring := rl.GetClipboardText()

    return clipboard_cstring != nil && len(clipboard_cstring) > 0
}

// =============================================================================
// Mouse Input
// =============================================================================

is_mouse_button_pressed :: #force_inline proc(button: Mouse_Button) -> bool {
    if input_is_blocked() {
        return false
    }

    return rl.IsMouseButtonPressed(button)
}

is_mouse_button_pressed_raw :: #force_inline proc(button: Mouse_Button) -> bool {
    return rl.IsMouseButtonPressed(button)
}

is_mouse_button_down :: #force_inline proc(button: Mouse_Button) -> bool {
    if input_is_blocked() {
        return false
    }

    return rl.IsMouseButtonDown(button)
}

is_mouse_button_down_raw :: #force_inline proc(button: Mouse_Button) -> bool {
    return rl.IsMouseButtonDown(button)
}

is_mouse_button_released :: #force_inline proc(button: Mouse_Button) -> bool {
    if input_is_blocked() {
        return false
    }

    return rl.IsMouseButtonReleased(button)
}

is_mouse_button_released_raw :: #force_inline proc(button: Mouse_Button) -> bool {
    return rl.IsMouseButtonReleased(button)
}

get_mouse_wheel :: #force_inline proc() -> f32 {
    if input_is_blocked() {
        return 0.0
    }

    return rl.GetMouseWheelMove()
}

get_mouse_wheel_raw :: #force_inline proc() -> f32 {
    return rl.GetMouseWheelMove()
}

get_mouse_position :: #force_inline proc() -> Vector2 {
    if input_is_blocked() {
        return {}
    }

    return rl.GetMousePosition()
}

get_mouse_position_raw :: #force_inline proc() -> Vector2 {
    return rl.GetMousePosition()
}

get_mouse_delta :: #force_inline proc() -> Vector2 {
    if input_is_blocked() {
        return {0, 0}
    }

    return rl.GetMouseDelta()
}

// =============================================================================
// Cursor Locking & Manipulation
// =============================================================================

set_mouse_locked :: proc(locked: bool) {
    _input_manager.cursor_locked = locked

    if locked {
        if !terminal_is_open() {
            rl.DisableCursor()
        }
    } else {
        rl.EnableCursor()
    }
}

is_mouse_locked :: #force_inline proc() -> bool {
    if terminal_is_open() {
        return false
    }

    return _input_manager.cursor_locked
}

set_cursor_visible :: proc(visible: bool) {
    _input_manager.cursor_visible = visible

    if terminal_is_open() {
        return
    }

    sync_cursor_visibility(visible)
}

is_cursor_visible :: proc() -> bool {
    return _input_manager.cursor_visible
}

set_mouse_cursor :: proc(cursor: Cursor) {
    _input_manager.cursor = cursor
}

get_mouse_cursor :: proc() -> Cursor {
    return _input_manager.cursor
}

// =============================================================================
// Keyboard Input
// =============================================================================

is_key_pressed :: #force_inline proc(key: Key) -> bool {
    if input_is_blocked() {
        return false
    }

    return rl.IsKeyPressed(key)
}

is_key_pressed_raw :: #force_inline proc(key: Key) -> bool {
    return rl.IsKeyPressed(key)
}

is_key_down :: #force_inline proc(key: Key) -> bool {
    if input_is_blocked() {
        return false
    }

    return rl.IsKeyDown(key)
}

is_key_down_raw :: #force_inline proc(key: Key) -> bool {
    return rl.IsKeyDown(key)
}

is_key_released :: #force_inline proc(key: Key) -> bool {
    if input_is_blocked() {
        return false
    }

    return rl.IsKeyReleased(key)
}

is_key_released_raw :: #force_inline proc(key: Key) -> bool {
    return rl.IsKeyReleased(key)
}

is_key_pressed_repeat :: #force_inline proc(key: Key) -> bool {
    if input_is_blocked() {
        return false
    }

    return rl.IsKeyPressedRepeat(key)
}

is_key_pressed_repeat_raw :: #force_inline proc(key: Key) -> bool {
    return rl.IsKeyPressedRepeat(key)
}

get_char_pressed :: #force_inline proc() -> rune {
    if input_is_blocked() {
        return 0
    }

    return rl.GetCharPressed()
}

get_char_pressed_raw :: #force_inline proc() -> rune {
    return rl.GetCharPressed()
}

// =============================================================================
// Gamepad Input
// =============================================================================

is_gamepad_button_pressed :: #force_inline proc(button: Gamepad_Button, gamepad: Gamepad = 0) -> bool {
    if input_is_blocked() || !rl.IsGamepadAvailable(gamepad) {
        return false
    }

    return rl.IsGamepadButtonPressed(gamepad, button)
}

is_gamepad_button_pressed_raw :: #force_inline proc(button: Gamepad_Button, gamepad: Gamepad = 0) -> bool {
    return rl.IsGamepadButtonPressed(gamepad, button)
}

is_gamepad_button_down :: #force_inline proc(button: Gamepad_Button, gamepad: Gamepad = 0) -> bool {
    if input_is_blocked() || !rl.IsGamepadAvailable(gamepad) {
        return false
    }

    return rl.IsGamepadButtonDown(gamepad, button)
}

is_gamepad_button_down_raw :: #force_inline proc(button: Gamepad_Button, gamepad: Gamepad = 0) -> bool {
    return rl.IsGamepadButtonDown(gamepad, button)
}

is_gamepad_button_released :: #force_inline proc(button: Gamepad_Button, gamepad: Gamepad = 0) -> bool {
    if input_is_blocked() || !rl.IsGamepadAvailable(gamepad) {
        return false
    }

    return rl.IsGamepadButtonReleased(gamepad, button)
}

is_gamepad_button_released_raw :: #force_inline proc(button: Gamepad_Button, gamepad: Gamepad = 0) -> bool {
    return rl.IsGamepadButtonReleased(gamepad, button)
}

get_gamepad_axis :: #force_inline proc(axis: Gamepad_Axis, deadzone: f32 = 0.15, gamepad: Gamepad = 0) -> f32 {
    if input_is_blocked() || !rl.IsGamepadAvailable(gamepad) {
        return 0.0
    }

    value := rl.GetGamepadAxisMovement(gamepad, axis)

    return abs(value) <= deadzone ? 0.0 : clamp(value, -1.0, 1.0)
}

get_gamepad_axis_raw :: #force_inline proc(axis: Gamepad_Axis, gamepad: Gamepad = 0) -> f32 {
    return rl.GetGamepadAxisMovement(gamepad, axis)
}

is_gamepad_connected :: #force_inline proc(gamepad: Gamepad = 0) -> bool {
    return rl.IsGamepadAvailable(gamepad)
}

get_gamepad_name :: proc(gamepad: Gamepad = 0, allocator := context.temp_allocator) -> (name: string) {
    cstring_name := rl.GetGamepadName(gamepad)

    return strings.clone_from_cstring(cstring_name, allocator)
}

get_gamepad_axis_count :: #force_inline proc(gamepad: Gamepad = 0) -> int {
    if !rl.IsGamepadAvailable(gamepad) {
        return 0
    }

    return int(rl.GetGamepadAxisCount(gamepad))
}

set_gamepad_vibration :: proc(left_motor, right_motor: f32, duration: f32 = 0.1, gamepad: Gamepad = 0) {
    if !rl.IsGamepadAvailable(gamepad) {
        return
    }

    left := clamp(left_motor, 0.0, 1.0)
    right := clamp(right_motor, 0.0, 1.0)
    actual_duration := max(0.0, duration)

    rl.SetGamepadVibration(gamepad, left, right, actual_duration)
}

stop_gamepad_vibration :: proc(gamepad: Gamepad = 0) {
    if !rl.IsGamepadAvailable(gamepad) {
        return
    }

    rl.SetGamepadVibration(gamepad, 0.0, 0.0, 0.0)
}

// =============================================================================
// Action & Axis Binding API
// =============================================================================

bind_action_key :: proc(name: string, key: Key) {
    binding := get_or_create_action_binding(name)

    append(&binding.inputs, Input_Binding{type = .Keyboard, code = int(key), scale = 1.0})
}

bind_action_mouse_button :: proc(name: string, button: Mouse_Button) {
    binding := get_or_create_action_binding(name)

    append(&binding.inputs, Input_Binding{type = .Mouse, code = int(button), scale = 1.0})
}

bind_action_gamepad_button :: proc(name: string, button: Gamepad_Button, gamepad: Gamepad = 0) {
    binding := get_or_create_action_binding(name)
    append(&binding.inputs, Input_Binding{type = .Gamepad_Button, code = int(button), scale = 1.0, gamepad = gamepad})
}

bind_axis_keys :: proc(name: string, negative: Key, positive: Key) {
    axis := get_or_create_axis_binding(name)

    append(&axis.inputs, Input_Binding{type = .Keyboard, code = int(negative), scale = -1.0})
    append(&axis.inputs, Input_Binding{type = .Keyboard, code = int(positive), scale = 1.0})
}

bind_axis_gamepad :: proc(name: string, gamepad_axis: Gamepad_Axis, deadzone: f32 = 0.15, gamepad: Gamepad = 0) {
    axis := get_or_create_axis_binding(name, deadzone)

    axis.gamepad_axis = gamepad_axis
    axis.gamepad = gamepad
    axis.deadzone = deadzone
}

// =============================================================================
// Action Input Queries
// =============================================================================

is_action_pressed :: #force_inline proc(name: string) -> bool {
    return check_action_state(name, .Pressed)
}

is_action_down :: #force_inline proc(name: string) -> bool {
    return check_action_state(name, .Down)
}

is_action_released :: #force_inline proc(name: string) -> bool {
    return check_action_state(name, .Released)
}

get_action_axis :: #force_inline proc(axis_name: string) -> f32 {
    if input_is_blocked() {
        return 0.0
    }

    axis, exists := _input_manager.bindings_axis[axis_name]
    if !exists {
        return 0.0
    }

    value: f32 = 0.0

    for input in axis.inputs {
        #partial switch input.type {
        case .Keyboard:
            if rl.IsKeyDown(Key(input.code)) {
                value += input.scale
            }

        case .Gamepad_Button:
            if rl.IsGamepadAvailable(input.gamepad) && rl.IsGamepadButtonDown(input.gamepad, Gamepad_Button(input.code)) {
                value += input.scale
            }
        }
    }

    if gamepad_axis, has_axis := axis.gamepad_axis.?; has_axis && rl.IsGamepadAvailable(axis.gamepad) {
        gamepad_value := rl.GetGamepadAxisMovement(axis.gamepad, gamepad_axis)

        if abs(gamepad_value) > axis.deadzone {
            value += gamepad_value
        }
    }

    return clamp(value, -1.0, 1.0)
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
check_action_state :: #force_inline proc(name: string, $mode: Action_Query_Mode) -> bool {
    if input_is_blocked() {
        return false
    }

    action, exists := &_input_manager.bindings_action[name]
    if !exists {
        return false
    }

    for input in action.inputs {
        switch input.type {
        case .Keyboard:
            when mode == .Pressed {
                if rl.IsKeyPressed(Key(input.code)) { return true }
            } else when mode == .Down {
                if rl.IsKeyDown(Key(input.code)) { return true }
            } else {
                if rl.IsKeyReleased(Key(input.code)) { return true }
            }

        case .Mouse:
            when mode == .Pressed {
                if rl.IsMouseButtonPressed(Mouse_Button(input.code)) { return true }
            } else when mode == .Down {
                if rl.IsMouseButtonDown(Mouse_Button(input.code)) { return true }
            } else {
                if rl.IsMouseButtonReleased(Mouse_Button(input.code)) { return true }
            }

        case .Gamepad_Button:
            if !rl.IsGamepadAvailable(input.gamepad) {
                continue
            }

            when mode == .Pressed {
                if rl.IsGamepadButtonPressed(input.gamepad, Gamepad_Button(input.code)) { return true }
            } else when mode == .Down {
                if rl.IsGamepadButtonDown(input.gamepad, Gamepad_Button(input.code)) { return true }
            } else {
                if rl.IsGamepadButtonReleased(input.gamepad, Gamepad_Button(input.code)) { return true }
            }
        }
    }

    return false
}

@(private = "file")
sync_cursor_visibility :: #force_inline proc(visible: bool) {
    if visible != _input_manager.active_cursor_visible {
        if visible {
            rl.ShowCursor()
        } else {
            rl.HideCursor()
        }

        _input_manager.active_cursor_visible = visible
    }
}

@(private = "file")
get_or_create_action_binding :: proc(name: string) -> ^Action_Binding {
    binding, exists := &_input_manager.bindings_action[name]

    if !exists {
        cloned_name := strings.clone(name, _input_manager.allocator)
        _input_manager.bindings_action[cloned_name] = Action_Binding {
            inputs = make([dynamic]Input_Binding, _input_manager.allocator),
        }

        binding = &_input_manager.bindings_action[cloned_name]
    }

    return binding
}

@(private = "file")
get_or_create_axis_binding :: proc(name: string, deadzone: f32 = 0.15) -> ^Axis_Binding {
    axis, exists := &_input_manager.bindings_axis[name]

    if !exists {
        cloned_name := strings.clone(name, _input_manager.allocator)
        _input_manager.bindings_axis[cloned_name] = Axis_Binding {
            inputs       = make([dynamic]Input_Binding, _input_manager.allocator),
            deadzone     = deadzone,
            gamepad_axis = nil,
            gamepad      = 0,
        }

        axis = &_input_manager.bindings_axis[cloned_name]
    }

    return axis
}

@(private = "file")
on_terminal_toggled :: proc(arguments: []Event_Value, user_data: rawptr) {
    terminal_open := event_argument_bool(arguments, 0, false)
    if !terminal_open {
        _input_manager.terminal_closed_frame = _input_manager.frame
    }
    input_set_terminal_cursor_override(terminal_open)
}

@(private = "file")
input_set_terminal_cursor_override :: proc(terminal_open: bool) {
    if !_input_manager.is_initialised {
        return
    }

    if terminal_open {
        if _input_manager.cursor_locked {
            rl.EnableCursor()
        }
        sync_cursor_visibility(true)
    } else {
        if _input_manager.cursor_locked {
            rl.DisableCursor()
        }
        if !_input_manager.cursor_visible {
            sync_cursor_visibility(false)
        }
    }
}
