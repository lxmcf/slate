package slate

import "base:runtime"
import "core:mem"
import "core:strings"
import "core:unicode/utf8"
import lua "vendor:lua/5.5"

// =============================================================================
// Constants & Metatables
// =============================================================================

@(private)
FONT_METATABLE :: "slate.Font_Handle"

@(private)
RICH_TEXT_LAYOUT_METATABLE :: "slate.Rich_Text_Layout_Handle"

@(private = "file")
Font_Resolution_Mode :: enum {
    Text_First_Or_Font,
    Property_Or_Font,
    Positional_Font_Required,
}

// =============================================================================
// Rich Text Layout State & Lifecycle
// =============================================================================

@(private = "file")
_lua_rich_layout_manager: struct {
    is_initialised: bool,
    allocator:      mem.Allocator,
    registry:       Registry(Rich_Text_Layout),
    next_id:        u64,
}

@(private = "file")
lua_rich_layout_destroy_entry :: proc(entry: ^Rich_Text_Layout) {
    if entry != nil {
        destroy_rich_text_layout(entry, _lua_rich_layout_manager.allocator)
    }
}

@(private)
script_shutdown_module_font :: proc() {
    if !_lua_rich_layout_manager.is_initialised {
        return
    }

    registry_destroy(&_lua_rich_layout_manager.registry)
    _lua_rich_layout_manager.is_initialised = false
}

// =============================================================================
// Implementation Helpers
// =============================================================================

@(private = "file")
resolve_font_and_cursor :: #force_inline proc(L: ^lua.State, mode: Font_Resolution_Mode) -> (handle: Font_Handle, cursor: Lua_Argument_Cursor, valid: bool) {
    if lua.isuserdata(L, 1) {
        resolved_handle, handle_valid := script_to_handle(L, 1, FONT_METATABLE, Font)
        return resolved_handle, lua_cursor(L, 2), handle_valid
    }

    if lua.isnil(L, 1) {
        return get_default_font_handle(), lua_cursor(L, 2), true
    }

    if lua.type(L, 1) == .STRING {
        switch mode {
        case .Positional_Font_Required:
            resolved_handle, exists := get_font_handle(lua_argument_string(L, 1))
            return resolved_handle, lua_cursor(L, 2), exists

        case .Property_Or_Font:
            if resolved_handle, exists := get_font_handle(lua_argument_string(L, 1)); exists {
                return resolved_handle, lua_cursor(L, 2), true
            }

        case .Text_First_Or_Font:
            if lua.gettop(L) >= 2 && lua.type(L, 2) == .STRING {
                if resolved_handle, exists := get_font_handle(lua_argument_string(L, 1)); exists {
                    return resolved_handle, lua_cursor(L, 2), true
                }
            }
        }
    }

    return get_default_font_handle(), lua_cursor(L, 1), true
}

@(private = "file")
lua_next_text_alignment :: #force_inline proc(cursor: ^Lua_Argument_Cursor) -> Text_Alignment {
    L := cursor.state
    index := cursor.index
    cursor.index += 1

    if lua.type(L, index) == .STRING {
        alignment_string := lua_argument_string(L, index)
        if strings.equal_fold(alignment_string, "centre") || strings.equal_fold(alignment_string, "center") {
            return .Centre
        } else if strings.equal_fold(alignment_string, "right") {
            return .Right
        }

        return .Left
    }

    if lua.type(L, index) == .NUMBER {
        return Text_Alignment(lua_argument_integer(L, index, 0))
    }

    return .Left
}

@(private = "file")
extract_draw_text_arguments :: #force_inline proc(cursor: ^Lua_Argument_Cursor, text_buffer: []u8) -> (text: string, position: Vector2, size: f32, tint: Colour, spacing: f32, maximum_width: f32, alignment: Text_Alignment) {
    text = lua_next_text_buffer(cursor, text_buffer)
    position = lua_next_vector2(cursor)
    size = lua_next_float(cursor, DEFAULT_FONT_SIZE)
    tint = lua_next_colour(cursor, WHITE)
    spacing = lua_next_float(cursor, -1.0)
    maximum_width = lua_next_float(cursor, 0.0)
    alignment = lua_next_text_alignment(cursor)

    return
}

@(private = "file")
extract_draw_locale_arguments :: #force_inline proc(cursor: ^Lua_Argument_Cursor) -> (text: string, position: Vector2, size: f32, tint: Colour, spacing: f32, maximum_width: f32, alignment: Text_Alignment) {
    locale_key := lua_next_string(cursor)
    text = locale_get(locale_key)
    position = lua_next_vector2(cursor)
    size = lua_next_float(cursor, DEFAULT_FONT_SIZE)
    tint = lua_next_colour(cursor, WHITE)
    spacing = lua_next_float(cursor, -1.0)
    maximum_width = lua_next_float(cursor, 0.0)
    alignment = lua_next_text_alignment(cursor)

    return
}

@(private = "file")
extract_measure_text_arguments :: #force_inline proc(cursor: ^Lua_Argument_Cursor, text_buffer: []u8) -> (text: string, size: f32, spacing: f32, maximum_width: f32) {
    text = lua_next_text_buffer(cursor, text_buffer)
    size = lua_next_float(cursor, DEFAULT_FONT_SIZE)
    spacing = lua_next_float(cursor, -1.0)
    maximum_width = lua_next_float(cursor, 0.0)

    return
}

@(private = "file")
extract_measure_locale_arguments :: #force_inline proc(cursor: ^Lua_Argument_Cursor) -> (text: string, size: f32, spacing: f32, maximum_width: f32) {
    locale_key := lua_next_string(cursor)
    text = locale_get(locale_key)
    size = lua_next_float(cursor, DEFAULT_FONT_SIZE)
    spacing = lua_next_float(cursor, -1.0)
    maximum_width = lua_next_float(cursor, 0.0)

    return
}

@(private = "file")
create_lua_rich_layout :: #force_inline proc(L: ^lua.State, handle: Font_Handle, text: string, cursor: ^Lua_Argument_Cursor) -> i32 {
    if !_lua_rich_layout_manager.is_initialised {
        return lua_return_nil(L)
    }

    size := lua_next_float(cursor, DEFAULT_FONT_SIZE)
    tint := lua_next_colour(cursor, WHITE)
    spacing := lua_next_float(cursor, -1.0)
    maximum_width := lua_next_float(cursor, 0.0)
    alignment := lua_next_text_alignment(cursor)

    layout := rich_text_layout(handle, text, size, tint, spacing, maximum_width, alignment, _lua_rich_layout_manager.allocator)
    _lua_rich_layout_manager.next_id += 1
    layout_handle := registry_register(&_lua_rich_layout_manager.registry, Resource_Hash(_lua_rich_layout_manager.next_id), layout)

    script_push_handle(L, layout_handle, RICH_TEXT_LAYOUT_METATABLE)
    return 1
}

// =============================================================================
// Lua Procedures — Font Retrieval & Drawing
// =============================================================================

@(private = "file")
lua_font_get :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    resource_identifier := lua_argument_string(L, 1)
    handle, exists := get_font_handle(resource_identifier)
    if !exists {
        handle = get_default_font_handle()
    }

    script_push_handle(L, handle, FONT_METATABLE)

    return 1
}

@(private = "file")
lua_font_get_default :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    script_push_handle(L, get_default_font_handle(), FONT_METATABLE)

    return 1
}

@(private = "file")
lua_font_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        handle, valid := script_to_handle(L, 1, FONT_METATABLE, Font)
        return lua_return_boolean(L, valid && font_is_valid(handle))
    }

    if lua.type(L, 1) == .STRING {
        handle, exists := get_font_handle(lua_argument_string(L, 1))
        return lua_return_boolean(L, exists && font_is_valid(handle))
    }

    return lua_return_boolean(L, false)
}

@(private = "file")
lua_font_draw :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Text_First_Or_Font)
    if !valid {
        return 0
    }

    text_buffer: [128]u8
    text, position, size, tint, spacing, maximum_width, alignment := extract_draw_text_arguments(&cursor, text_buffer[:])

    draw_text(handle, text, position, size, tint, spacing, maximum_width, alignment)

    return 0
}

@(private = "file")
lua_font_draw_locale :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Text_First_Or_Font)
    if !valid {
        return 0
    }

    text, position, size, tint, spacing, maximum_width, alignment := extract_draw_locale_arguments(&cursor)
    draw_text(handle, text, position, size, tint, spacing, maximum_width, alignment)

    return 0
}

@(private = "file")
lua_font_draw_formatted_impl :: #force_inline proc(L: ^lua.State, from_locale: bool) -> i32 {
    handle, cursor, valid := resolve_font_and_cursor(L, .Positional_Font_Required)
    if !valid {
        return 0
    }

    position := lua_next_vector2(&cursor)
    size := lua_next_float(&cursor, DEFAULT_FONT_SIZE)
    tint := lua_next_colour(&cursor, WHITE)

    spacing: f32 = -1.0
    maximum_width: f32 = 0.0
    alignment := Text_Alignment.Left

    if lua.type(L, cursor.index) == .NUMBER {
        spacing = lua_next_float(&cursor, -1.0)
        if lua.type(L, cursor.index) == .NUMBER {
            maximum_width = lua_next_float(&cursor, 0.0)
            if lua.type(L, cursor.index) == .NUMBER {
                alignment = Text_Alignment(lua_next_integer(&cursor, 0))
            }
        }
    }

    raw_format := lua_next_string(&cursor)
    format_string := from_locale ? locale_get(raw_format) : raw_format

    text_buffer: [1024]u8
    formatted_text := lua_format_pattern_buffer(L, format_string, cursor.index, text_buffer[:], context.temp_allocator)

    draw_text(handle, formatted_text, position, size, tint, spacing, maximum_width, alignment)

    return 0
}

@(private = "file")
lua_font_draw_formatted :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    return lua_font_draw_formatted_impl(L, from_locale = false)
}

@(private = "file")
lua_font_draw_formatted_locale :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    return lua_font_draw_formatted_impl(L, from_locale = true)
}

@(private = "file")
lua_font_draw_rich :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Text_First_Or_Font)
    if !valid {
        return 0
    }

    text_buffer: [128]u8
    text, position, size, tint, spacing, maximum_width, alignment := extract_draw_text_arguments(&cursor, text_buffer[:])
    time := lua_next_float(&cursor, -1.0)

    draw_rich_text(handle, text, position, size, tint, spacing, maximum_width, alignment, time)

    return 0
}

@(private = "file")
lua_font_draw_rich_locale :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Text_First_Or_Font)
    if !valid {
        return 0
    }

    text, position, size, tint, spacing, maximum_width, alignment := extract_draw_locale_arguments(&cursor)
    time := lua_next_float(&cursor, -1.0)

    draw_rich_text(handle, text, position, size, tint, spacing, maximum_width, alignment, time)

    return 0
}

@(private = "file")
lua_font_draw_rich_formatted_impl :: #force_inline proc(L: ^lua.State, from_locale: bool) -> i32 {
    handle, cursor, valid := resolve_font_and_cursor(L, .Positional_Font_Required)
    if !valid {
        return 0
    }

    position := lua_next_vector2(&cursor)
    size := lua_next_float(&cursor, DEFAULT_FONT_SIZE)
    tint := lua_next_colour(&cursor, WHITE)

    time: f32 = -1.0
    if lua.type(L, cursor.index) == .NUMBER {
        time = lua_next_float(&cursor, -1.0)
    }

    raw_format := lua_next_string(&cursor)
    format_string := from_locale ? locale_get(raw_format) : raw_format

    text_buffer: [1024]u8
    formatted_text := lua_format_pattern_buffer(L, format_string, cursor.index, text_buffer[:], context.temp_allocator)

    draw_rich_text(handle, formatted_text, position, size, tint, -1.0, 0.0, .Left, time)

    return 0
}

@(private = "file")
lua_font_draw_rich_formatted :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    return lua_font_draw_rich_formatted_impl(L, from_locale = false)
}

@(private = "file")
lua_font_draw_rich_locale_formatted :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    return lua_font_draw_rich_formatted_impl(L, from_locale = true)
}

@(private = "file")
lua_font_measure :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Text_First_Or_Font)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    text_buffer: [128]u8
    text, size, spacing, maximum_width := extract_measure_text_arguments(&cursor, text_buffer[:])
    width, height := measure_text(handle, text, size, spacing, maximum_width)

    return lua_return_vector2(L, {width, height})
}

@(private = "file")
lua_font_measure_locale :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Text_First_Or_Font)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    text, size, spacing, maximum_width := extract_measure_locale_arguments(&cursor)
    width, height := measure_text(handle, text, size, spacing, maximum_width)

    return lua_return_vector2(L, {width, height})
}

@(private = "file")
lua_font_measure_rich :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Text_First_Or_Font)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    text_buffer: [128]u8
    text, size, spacing, maximum_width := extract_measure_text_arguments(&cursor, text_buffer[:])
    width, height := measure_rich_text(handle, text, size, spacing, maximum_width)

    return lua_return_vector2(L, {width, height})
}

@(private = "file")
lua_font_measure_rich_locale :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Text_First_Or_Font)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    text, size, spacing, maximum_width := extract_measure_locale_arguments(&cursor)
    width, height := measure_rich_text(handle, text, size, spacing, maximum_width)

    return lua_return_vector2(L, {width, height})
}

// =============================================================================
// Lua Procedures — Rich Text Layouts
// =============================================================================

@(private = "file")
lua_font_layout_rich :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Text_First_Or_Font)
    if !valid {
        return lua_return_nil(L)
    }

    text_buffer: [256]u8
    text := lua_next_text_buffer(&cursor, text_buffer[:])

    return create_lua_rich_layout(L, handle, text, &cursor)
}

@(private = "file")
lua_font_layout_rich_locale :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Text_First_Or_Font)
    if !valid {
        return lua_return_nil(L)
    }

    text := locale_get(lua_next_string(&cursor))

    return create_lua_rich_layout(L, handle, text, &cursor)
}

@(private = "file")
lua_rich_layout_is_valid :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if !_lua_rich_layout_manager.is_initialised {
        return lua_return_boolean(L, false)
    }

    handle, valid := script_to_handle(L, 1, RICH_TEXT_LAYOUT_METATABLE, Rich_Text_Layout)
    if !valid {
        return lua_return_boolean(L, false)
    }

    _, exists := registry_get(&_lua_rich_layout_manager.registry, handle)
    return lua_return_boolean(L, exists)
}

@(private = "file")
lua_rich_layout_draw :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if !_lua_rich_layout_manager.is_initialised {
        return 0
    }

    handle, valid := script_to_handle(L, 1, RICH_TEXT_LAYOUT_METATABLE, Rich_Text_Layout)
    if !valid {
        return 0
    }

    layout, exists := registry_get(&_lua_rich_layout_manager.registry, handle)
    if !exists {
        return 0
    }

    cursor := lua_cursor(L, 2)
    position := lua_next_vector2(&cursor)
    tint := lua_next_colour(&cursor, WHITE)
    time := lua_next_float(&cursor, -1.0)

    draw_rich_text(layout^, position, tint, time)
    return 0
}

@(private = "file")
lua_rich_layout_get_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if !_lua_rich_layout_manager.is_initialised {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    handle, valid := script_to_handle(L, 1, RICH_TEXT_LAYOUT_METATABLE, Rich_Text_Layout)
    if !valid {
        return lua_return_vector2(L, {0.0, 0.0})
    }

    if layout, exists := registry_get(&_lua_rich_layout_manager.registry, handle); exists {
        return lua_return_vector2(L, layout.size)
    }

    return lua_return_vector2(L, {0.0, 0.0})
}

@(private = "file")
lua_rich_layout_destroy :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if !_lua_rich_layout_manager.is_initialised {
        return 0
    }

    if handle, valid := script_to_handle(L, 1, RICH_TEXT_LAYOUT_METATABLE, Rich_Text_Layout); valid {
        registry_remove(&_lua_rich_layout_manager.registry, handle)
    }

    return 0
}

// =============================================================================
// Lua Procedures — Font Metadata
// =============================================================================

@(private = "file")
lua_font_get_base_size :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := resolve_font_and_cursor(L, .Property_Or_Font)
    if !valid {
        return lua_return_integer(L, 0)
    }

    return lua_return_integer(L, font_get_base_size(handle))
}

@(private = "file")
lua_font_get_line_height :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Property_Or_Font)
    if !valid {
        return lua_return_float(L, 0.0)
    }

    size := lua_next_float(&cursor, 0.0)

    return lua_return_float(L, font_get_line_height(handle, size))
}

@(private = "file")
lua_font_get_spacing :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, _, valid := resolve_font_and_cursor(L, .Property_Or_Font)
    if !valid {
        return lua_return_float(L, 0.0)
    }

    return lua_return_float(L, font_get_spacing(handle))
}

@(private = "file")
lua_font_has_glyph :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    handle, cursor, valid := resolve_font_and_cursor(L, .Property_Or_Font)
    if !valid {
        return lua_return_boolean(L, false)
    }

    if lua.type(L, cursor.index) == .NUMBER {
        codepoint := rune(lua_next_integer(&cursor))
        return lua_return_boolean(L, font_has_glyph(handle, codepoint))
    }

    glyph_text := lua_next_string(&cursor)
    if len(glyph_text) == 0 {
        return lua_return_boolean(L, false)
    }

    character, _ := utf8.decode_rune_in_string(glyph_text)
    return lua_return_boolean(L, font_has_glyph(handle, character))
}

@(private = "file")
lua_font_unregister :: proc "c" (L: ^lua.State) -> i32 {
    context = runtime.default_context()
    if lua.isuserdata(L, 1) {
        handle, valid := script_to_handle(L, 1, FONT_METATABLE, Font)
        return lua_return_boolean(L, valid && unregister_font(handle))
    }

    if lua.type(L, 1) == .STRING {
        return lua_return_boolean(L, unregister_font(lua_argument_string(L, 1)))
    }

    return lua_return_boolean(L, false)
}

// =============================================================================
// Function Tables & Registration
// =============================================================================

@(private = "file")
FONT_HANDLE_METHODS := [?]Lua_Function {
    {"is_valid", lua_font_is_valid},
    {"draw", lua_font_draw},
    {"draw_locale", lua_font_draw_locale},
    {"draw_formatted", lua_font_draw_formatted},
    {"draw_formatted_locale", lua_font_draw_formatted_locale},
    {"draw_rich", lua_font_draw_rich},
    {"draw_rich_locale", lua_font_draw_rich_locale},
    {"draw_rich_formatted", lua_font_draw_rich_formatted},
    {"draw_rich_locale_formatted", lua_font_draw_rich_locale_formatted},
    {"layout_rich", lua_font_layout_rich},
    {"layout_rich_locale", lua_font_layout_rich_locale},
    {"measure", lua_font_measure},
    {"measure_locale", lua_font_measure_locale},
    {"measure_rich", lua_font_measure_rich},
    {"measure_rich_locale", lua_font_measure_rich_locale},
    {"get_base_size", lua_font_get_base_size},
    {"get_line_height", lua_font_get_line_height},
    {"get_spacing", lua_font_get_spacing},
    {"has_glyph", lua_font_has_glyph},
    {"unregister", lua_font_unregister},
}

@(private = "file")
RICH_LAYOUT_HANDLE_METHODS := [?]Lua_Function{{"is_valid", lua_rich_layout_is_valid}, {"draw", lua_rich_layout_draw}, {"get_size", lua_rich_layout_get_size}, {"destroy", lua_rich_layout_destroy}}

@(private = "file")
MODULE_FONT_FUNCTIONS := [?]Lua_Function {
    {"get", lua_font_get},
    {"get_default", lua_font_get_default},
    {"is_valid", lua_font_is_valid},
    {"draw", lua_font_draw},
    {"draw_locale", lua_font_draw_locale},
    {"draw_formatted", lua_font_draw_formatted},
    {"draw_formatted_locale", lua_font_draw_formatted_locale},
    {"draw_rich", lua_font_draw_rich},
    {"draw_rich_locale", lua_font_draw_rich_locale},
    {"draw_rich_formatted", lua_font_draw_rich_formatted},
    {"draw_rich_locale_formatted", lua_font_draw_rich_locale_formatted},
    {"layout_rich", lua_font_layout_rich},
    {"layout_rich_locale", lua_font_layout_rich_locale},
    {"measure", lua_font_measure},
    {"measure_locale", lua_font_measure_locale},
    {"measure_rich", lua_font_measure_rich},
    {"measure_rich_locale", lua_font_measure_rich_locale},
    {"get_base_size", lua_font_get_base_size},
    {"get_line_height", lua_font_get_line_height},
    {"get_spacing", lua_font_get_spacing},
    {"has_glyph", lua_font_has_glyph},
    {"unregister", lua_font_unregister},
}

@(private = "file")
module_font := Lua_Module{"slate.font", MODULE_FONT_FUNCTIONS[:]}

@(private)
script_register_module_font :: proc() {
    if !_lua_rich_layout_manager.is_initialised {
        _lua_rich_layout_manager.allocator = context.allocator
        registry_init(&_lua_rich_layout_manager.registry, lua_rich_layout_destroy_entry)
        _lua_rich_layout_manager.next_id = 0
        _lua_rich_layout_manager.is_initialised = true
    }

    script_register_handle_metatable(FONT_METATABLE, FONT_HANDLE_METHODS[:])
    script_register_handle_metatable(RICH_TEXT_LAYOUT_METATABLE, RICH_LAYOUT_HANDLE_METHODS[:], lua_rich_layout_destroy)
    script_register_module(&module_font)
}
