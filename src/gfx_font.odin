package slate

import "core:encoding/json"
import "core:math"
import "core:mem"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:unicode/utf8"
import "log"
import rl "vendor:raylib"
import "vendor:raylib/rlgl"

import tt "libs/truetype"

// =============================================================================
// Constants & Defaults
//
// NOTE: Should probably make configurable
// =============================================================================

DEFAULT_FONT_SIZE :: 30

@(private = "file")
DEFAULT_FONT_SPACING :: 2.0

@(private = "file")
DEFAULT_FONT_GLYPHS :: " !\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~"

@(private = "file")
DEFAULT_FONT_RESOURCE_ID :: ENGINE_NAMESPACE + ":default_font"

@(private)
MAX_TAG_ARGUMENTS :: 8

// =============================================================================
// Types & Handles
// =============================================================================

Text_Alignment :: enum {
    Left,
    Centre,
    Right,
}

@(private)
Glyph :: struct {
    value:   rune,
    offset:  Vector2,
    advance: f32,
    bounds:  Rectangle,
    page:    int,
}

@(private)
Font :: struct {
    base_size:     int,
    line_height:   f32,
    spacing:       f32,
    padding:       int,
    glyphs:        []Glyph,
    ascii_map:     [128]int,
    glyph_map:     map[rune]int,
    has_kerning:   bool,
    ascii_kerning: []f32,
    kerning_map:   map[u64]f32,
}

Font_Handle :: Handle(Font)

Rich_Effect_Flag :: enum {
    Wave,
    Shake,
    Rainbow,
}

Rich_Effect_Flags :: bit_set[Rich_Effect_Flag]

@(private = "file")
Rich_Style :: struct {
    font:            ^Font,
    size:            f32,
    colour:          Colour,
    spacing:         f32,
    effects:         Rich_Effect_Flags,
    wave_amplitude:  f32,
    wave_frequency:  f32,
    shake_amplitude: f32,
    rainbow_speed:   f32,
}

Rich_Item_Kind :: enum {
    Glyph,
    Sprite,
}

Rich_Item :: struct {
    kind:            Rich_Item_Kind,
    position:        Vector2,
    size:            Vector2,
    bounds:          Rectangle,
    page:            int,
    colour:          Colour,
    effects:         Rich_Effect_Flags,
    wave_amplitude:  f32,
    wave_frequency:  f32,
    shake_amplitude: f32,
    rainbow_speed:   f32,
    character_index: int,
    sprite_handle:   Sprite_Handle,
    clip_name:       string,
}

Rich_Text_Layout :: struct {
    size:  Vector2,
    items: []Rich_Item,
}

@(private = "file")
Style_Tag_Kind :: enum {
    Base,
    Colour,
    Font,
    Size,
    Scale,
    Wave,
    Shake,
    Rainbow,
    Reset,
    Sprite,
    Unknown,
}

@(private = "file")
Style_Frame :: struct {
    kind:            Style_Tag_Kind,
    colour:          Colour,
    font:            ^Font,
    size:            f32,
    scale:           f32,
    wave_amplitude:  f32,
    wave_frequency:  f32,
    shake_amplitude: f32,
    rainbow_speed:   f32,
}

@(private = "file")
Tag_Argument :: struct {
    key:   string,
    value: string,
}

@(private = "file")
Parsed_Tag :: struct {
    kind:           Style_Tag_Kind,
    parameter:      string,
    arguments:      [MAX_TAG_ARGUMENTS]Tag_Argument,
    argument_count: int,
    is_closing:     bool,
    is_pop_last:    bool,
}

@(private = "file")
Rich_Text_Line_Span :: struct {
    start_item_index: int,
    end_item_index:   int,
}

@(private = "file")
Text_Line :: struct {
    text:  string,
    width: f32,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_font_manager: struct {
    is_initialised:     bool,
    registry:           Registry(Font),
    default_font:       Font_Handle,
    scratch_styles:     [dynamic]Style_Frame,
    scratch_items:      [dynamic]Rich_Item,
    scratch_line_spans: [dynamic]Rich_Text_Line_Span,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
FONT_SUBSYSTEM :: Subsystem {
    label    = "Fonts",
    init     = fonts_init,
    register = fonts_register,
    shutdown = fonts_shutdown,
}

@(private = "file")
fonts_init :: proc() -> bool {
    if _font_manager.is_initialised {
        return true
    }

    registry_init(&_font_manager.registry, font_destroy)
    _font_manager.scratch_styles = make([dynamic]Style_Frame, context.allocator)
    _font_manager.scratch_items = make([dynamic]Rich_Item, context.allocator)
    _font_manager.scratch_line_spans = make([dynamic]Rich_Text_Line_Span, context.allocator)

    queue_default_font()
    _font_manager.is_initialised = true

    return true
}

@(private = "file")
fonts_shutdown :: proc() {
    if !_font_manager.is_initialised {
        return
    }

    delete(_font_manager.scratch_styles)
    delete(_font_manager.scratch_items)
    delete(_font_manager.scratch_line_spans)

    registry_destroy(&_font_manager.registry)
    _font_manager.is_initialised = false
}

@(private = "file")
fonts_register :: proc() {
    register_asset_loader("fonts", DEFAULT_JSON_PIPELINE_FORMAT, font_loader, "Fonts")
}

@(private = "file")
font_destroy :: proc(font: ^Font) {
    if len(font.glyphs) > 0 {
        delete(font.glyphs)
        font.glyphs = nil
    }

    if font.glyph_map != nil {
        delete(font.glyph_map)
        font.glyph_map = nil
    }

    if len(font.ascii_kerning) > 0 {
        delete(font.ascii_kerning)
        font.ascii_kerning = nil
    }

    if font.kerning_map != nil {
        delete(font.kerning_map)
        font.kerning_map = nil
    }
}

// =============================================================================
// Public Handle Retrieval & Inspection
// =============================================================================

get_font_handle :: #force_inline proc(resource_id: string) -> (Font_Handle, bool) #optional_ok {
    return registry_get_handle(&_font_manager.registry, resource_id)
}

get_default_font_handle :: #force_inline proc() -> Font_Handle {
    return _font_manager.default_font
}

font_is_valid :: #force_inline proc(handle: Font_Handle) -> bool {
    _, exists := registry_get(&_font_manager.registry, handle)

    return exists
}

font_get_base_size :: #force_inline proc(handle: Font_Handle) -> int {
    if font, exists := registry_get(&_font_manager.registry, handle); exists {
        return font.base_size
    }

    return 0
}

font_get_line_height :: #force_inline proc(handle: Font_Handle, size: f32 = 0.0) -> f32 {
    if font, exists := registry_get(&_font_manager.registry, handle); exists {
        base_line_height := font.line_height > 0.0 ? font.line_height : f32(font.base_size)
        if size > 0.0 && font.base_size > 0 {
            return base_line_height * (size / f32(font.base_size))
        }

        return base_line_height
    }

    return 0.0
}

font_get_spacing :: #force_inline proc(handle: Font_Handle) -> f32 {
    if font, exists := registry_get(&_font_manager.registry, handle); exists {
        return font.spacing
    }

    return 0.0
}

font_has_glyph :: #force_inline proc(handle: Font_Handle, character: rune) -> bool {
    if font, exists := registry_get(&_font_manager.registry, handle); exists {
        if character >= 0 && character < 128 {
            return font.ascii_map[character] >= 0
        }

        if font.glyph_map != nil {
            _, map_exists := font.glyph_map[character]
            return map_exists
        }
    }

    return false
}

// =============================================================================
// Text Measurement & Drawing
// =============================================================================

measure_text :: #force_inline proc(handle: Font_Handle, text: string, size: f32 = DEFAULT_FONT_SIZE, spacing: f32 = -1.0, maximum_width: f32 = 0.0) -> (width, height: f32) {
    if font, exists := registry_get(&_font_manager.registry, handle); exists {
        return measure_text_impl(font, text, size, spacing, maximum_width)
    }

    return 0.0, 0.0
}

draw_text :: #force_inline proc(handle: Font_Handle, text: string, position: Vector2, size: f32 = DEFAULT_FONT_SIZE, tint: Colour = WHITE, spacing: f32 = -1.0, maximum_width: f32 = 0.0, alignment: Text_Alignment = .Left) {
    if font, exists := registry_get(&_font_manager.registry, handle); exists {
        draw_text_impl(font, text, position, size, tint, spacing, maximum_width, alignment)
    }
}

// =============================================================================
// Rich Text Measurement, Layout & Rendering
// =============================================================================

measure_rich_text :: #force_inline proc(handle: Font_Handle, text: string, size: f32 = DEFAULT_FONT_SIZE, spacing: f32 = -1.0, maximum_width: f32 = 0.0) -> (width, height: f32) {
    if font, exists := registry_get(&_font_manager.registry, handle); exists {
        return measure_rich_text_impl(font, text, size, spacing, maximum_width)
    }

    return 0.0, 0.0
}

rich_text_layout :: #force_inline proc(
    handle: Font_Handle,
    text: string,
    base_size: f32 = DEFAULT_FONT_SIZE,
    base_colour: Colour = WHITE,
    base_spacing: f32 = -1.0,
    maximum_width: f32 = 0.0,
    alignment: Text_Alignment = .Left,
    allocator := context.temp_allocator,
) -> Rich_Text_Layout {
    if font, exists := registry_get(&_font_manager.registry, handle); exists {
        return rich_text_layout_impl(font, text, base_size, base_colour, base_spacing, maximum_width, alignment, allocator)
    }

    return {}
}

destroy_rich_text_layout :: proc(layout: ^Rich_Text_Layout, allocator := context.allocator) {
    if layout == nil {
        return
    }

    if layout.items != nil {
        for item in layout.items {
            if len(item.clip_name) > 0 {
                delete(item.clip_name, allocator)
            }
        }

        delete(layout.items, allocator)
        layout.items = nil
    }

    layout.size = {0.0, 0.0}
}

draw_rich_text_layout :: proc(layout: Rich_Text_Layout, position: Vector2, tint: Colour = WHITE, time: f32 = -1.0) {
    if len(layout.items) == 0 {
        return
    }

    animation_time := time >= 0.0 ? time : f32(get_time())

    for item in layout.items {
        draw_position := position + item.position
        draw_colour := item.colour

        if tint != WHITE {
            draw_colour.r = u8((u32(draw_colour.r) * u32(tint.r)) / 255)
            draw_colour.g = u8((u32(draw_colour.g) * u32(tint.g)) / 255)
            draw_colour.b = u8((u32(draw_colour.b) * u32(tint.b)) / 255)
            draw_colour.a = u8((u32(draw_colour.a) * u32(tint.a)) / 255)
        }

        if .Wave in item.effects {
            wave_phase := animation_time * item.wave_frequency + f32(item.character_index) * 0.4
            draw_position.y += math.sin(wave_phase) * item.wave_amplitude
        }

        if .Shake in item.effects {
            shake_step := i64(animation_time * 24.0)
            seed_x := u64(item.character_index * 1337) ~ u64(shake_step * 31337)
            seed_y := u64(item.character_index * 7331) ~ u64(shake_step * 31337)

            shake_offset_x := (f32(seed_x % 200) / 100.0 - 1.0) * item.shake_amplitude
            shake_offset_y := (f32(seed_y % 200) / 100.0 - 1.0) * item.shake_amplitude
            draw_position += {shake_offset_x, shake_offset_y}
        }

        if .Rainbow in item.effects {
            rainbow_hue := animation_time * item.rainbow_speed * 120.0 + f32(item.character_index) * 15.0
            draw_colour = colour_from_hsv(rainbow_hue, 0.9, 1.0, draw_colour.a)
        }

        source_bounds := item.bounds
        source_page := item.page

        if item.kind == .Sprite && len(item.clip_name) > 0 && sprite_is_valid(item.sprite_handle) {
            frame_index, _ := sprite_evaluate_clip(item.sprite_handle, item.clip_name, animation_time)
            if frame, frame_found := sprite_get_frame(item.sprite_handle, frame_index); frame_found {
                source_bounds = frame.bounds
                source_page = frame.page
            }
        }

        destination := Rectangle {
            x      = draw_position.x,
            y      = draw_position.y,
            width  = item.size.x,
            height = item.size.y,
        }

        atlas_draw_quad(source_page, source_bounds, destination, {0.0, 0.0}, 0.0, draw_colour)
    }
}

draw_rich_text_by_handle :: proc(handle: Font_Handle, text: string, position: Vector2, size: f32 = DEFAULT_FONT_SIZE, tint: Colour = WHITE, spacing: f32 = -1.0, maximum_width: f32 = 0.0, alignment: Text_Alignment = .Left, time: f32 = -1.0) {
    if font, exists := registry_get(&_font_manager.registry, handle); exists {
        total_size, valid := build_rich_text_scratch(font, text, size, WHITE, spacing, maximum_width, alignment, copy_clip_names = true, clip_allocator = context.temp_allocator)
        if !valid {
            return
        }

        layout := Rich_Text_Layout {
            size  = total_size,
            items = _font_manager.scratch_items[:],
        }
        draw_rich_text_layout(layout, position, tint, time)
    }
}

draw_rich_text :: proc {
    draw_rich_text_by_handle,
    draw_rich_text_layout,
}

// =============================================================================
// Pipeline Asset Loader
// =============================================================================

@(private = "file")
bake_font_from_ttf :: proc(font_bytes: []u8, font_size: int, font_spacing: f32, line_height_override: f32, glyphs_to_pack: string, identifier: string) -> (font: Font, rgba_pixels: []u8, used_width: int, used_height: int, success: bool) {
    font_info: tt.Font_Info
    if !tt.init_font(&font_info, font_bytes, 0) {
        log.errorf("Failed to initialise TrueType font for '%s'", identifier)
        return {}, nil, 0, 0, false
    }

    letters := utf8.string_to_runes(glyphs_to_pack, context.temp_allocator)
    glyph_count := len(letters)
    if glyph_count == 0 {
        log.errorf("Font '%s' resolved zero glyphs", identifier)
        return {}, nil, 0, 0, false
    }

    scale := tt.scale_for_pixel_height(&font_info, f32(font_size))
    ascent, descent, line_gap := tt.get_font_vertical_metrics(&font_info)
    ascent_scaled := f32(ascent) * scale
    computed_line_height := f32(ascent - descent + line_gap) * scale

    sheet_dimension := 256
    for (sheet_dimension * sheet_dimension) < glyph_count * (font_size + 6) * (font_size + 6) {
        sheet_dimension *= 2
    }

    packed_characters := make([]tt.Packed_Character, glyph_count, context.temp_allocator)
    range_info := tt.Pack_Range {
        font_size                   = f32(font_size),
        array_of_unicode_codepoints = letters,
        character_data_for_range    = packed_characters,
    }
    ranges := [1]tt.Pack_Range{range_info}

    packed_pixels: []u8
    pack_succeeded := false

    for sheet_dimension <= 4096 {
        packed_pixels = make([]u8, sheet_dimension * sheet_dimension, context.temp_allocator)
        pack_context: tt.Pack_Context

        if tt.pack_begin(&pack_context, packed_pixels, sheet_dimension, sheet_dimension, 0, 1, context.temp_allocator) {
            tt.pack_set_oversampling(&pack_context, 1, 1)
            pack_success := tt.pack_font_ranges(&pack_context, font_bytes, 0, ranges[:])
            tt.pack_end(&pack_context)
            if pack_success {
                pack_succeeded = true
                break
            }
        }

        sheet_dimension *= 2
    }

    if !pack_succeeded {
        log.errorf("Font '%s' exceeds 4096px pack dimension", identifier)
        return {}, nil, 0, 0, false
    }

    maximum_x: u16 = 0
    maximum_y: u16 = 0
    for index in 0 ..< glyph_count {
        character_entry := packed_characters[index]
        if character_entry.x1 > maximum_x { maximum_x = character_entry.x1 }
        if character_entry.y1 > maximum_y { maximum_y = character_entry.y1 }
    }

    used_width = min(int(maximum_x) + 1, sheet_dimension)
    used_height = min(int(maximum_y) + 1, sheet_dimension)
    if maximum_x == 0 || maximum_y == 0 {
        used_width = 1
        used_height = 1
    }

    rgba_pixels = make([]u8, used_width * used_height * 4, context.temp_allocator)
    for y in 0 ..< used_height {
        source_row := y * sheet_dimension
        destination_row := y * used_width * 4

        for x in 0 ..< used_width {
            alpha := packed_pixels[source_row + x]

            if alpha > 0 {
                pixel_index := destination_row + x * 4
                rgba_pixels[pixel_index + 0] = 255
                rgba_pixels[pixel_index + 1] = 255
                rgba_pixels[pixel_index + 2] = 255
                rgba_pixels[pixel_index + 3] = alpha
            }
        }
    }

    font = Font {
        base_size   = font_size,
        line_height = line_height_override > 0.0 ? line_height_override : computed_line_height,
        spacing     = font_spacing,
        glyphs      = make([]Glyph, glyph_count),
    }

    for index in 0 ..< 128 {
        font.ascii_map[index] = -1
    }

    for index in 0 ..< glyph_count {
        character := letters[index]
        packed_character := packed_characters[index]

        font.glyphs[index] = Glyph {
            value   = character,
            offset  = {packed_character.x_offset, packed_character.y_offset + ascent_scaled},
            advance = packed_character.x_advance,
            bounds  = {f32(packed_character.x0), f32(packed_character.y0), f32(packed_character.x1 - packed_character.x0), f32(packed_character.y1 - packed_character.y0)},
            page    = 0,
        }

        if character >= 0 && character < 128 {
            font.ascii_map[character] = index
        } else {
            if font.glyph_map == nil {
                font.glyph_map = make(map[rune]int, 16)
            }
            font.glyph_map[character] = index
        }
    }

    // Bake kerning pairs (O(K) for legacy 'kern' tables, bounded O(N^2) fallback for 'GPOS')
    if font_info.kern != 0 {
        table_length := tt.get_kerning_table_length(&font_info)
        if table_length > 0 {
            kerning_entries := make([]tt.Kerning_Entry, table_length, context.temp_allocator)
            actual_count := tt.get_kerning_table(&font_info, kerning_entries)

            glyph_to_rune := make(map[int]rune, glyph_count, context.temp_allocator)
            for character in letters {
                glyph_index := tt.find_glyph_index(&font_info, character)
                if glyph_index != 0 {
                    glyph_to_rune[glyph_index] = character
                }
            }

            for entry in kerning_entries[:actual_count] {
                if entry.advance == 0 {
                    continue
                }

                first_character, first_exists := glyph_to_rune[entry.first_glyph]
                second_character, second_exists := glyph_to_rune[entry.second_glyph]
                if first_exists && second_exists {
                    add_kerning_pair(&font, first_character, second_character, f32(entry.advance) * scale)
                }
            }
        }
    } else if font_info.gpos != 0 && glyph_count <= 512 {
        glyph_indices := make([]int, glyph_count, context.temp_allocator)
        for character, index in letters {
            glyph_indices[index] = tt.find_glyph_index(&font_info, character)
        }

        for first_index in 0 ..< glyph_count {
            if glyph_indices[first_index] == 0 {
                continue
            }

            for second_index in 0 ..< glyph_count {
                if glyph_indices[second_index] == 0 {
                    continue
                }

                kerning_units := tt.get_glyph_kerning_advance(&font_info, glyph_indices[first_index], glyph_indices[second_index])
                if kerning_units != 0 {
                    add_kerning_pair(&font, letters[first_index], letters[second_index], f32(kerning_units) * scale)
                }
            }
        }
    }

    return font, rgba_pixels, used_width, used_height, true
}

@(private = "file")
font_loader :: proc(files: []VFS_File) {
    Font_Data_JSON :: struct {
        file:        string,
        name:        Maybe(string),
        size:        Maybe(int),
        spacing:     Maybe(f32),
        line_height: Maybe(f32),
        glyphs:      Maybe(string),
        slice:       bool,
    }

    Staged_Font_Entry :: struct {
        handle:      Font_Handle,
        width:       int,
        height:      int,
        rgba_pixels: []u8,
        slice:       bool,
    }

    staged_fonts := make(map[Resource_Hash]Staged_Font_Entry, len(files), context.temp_allocator)
    staged_order := make([dynamic]Resource_Hash, 0, len(files), context.temp_allocator)
    scratch_buffer: [512]u8

    // Pass 1: Decode, bake glyphs, and register fonts while deduplicating overrides
    for file in files {
        metadata_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            log.errorf("Failed to read font descriptor '%s'", vfs_file_identifier(file))
            continue
        }

        descriptor: Font_Data_JSON
        if unmarshal_error := json.unmarshal(metadata_bytes, &descriptor, allocator = context.temp_allocator); unmarshal_error != nil {
            log.errorf("Failed to parse JSON for '%s': %v", vfs_file_identifier(file), unmarshal_error)
            continue
        }

        if len(descriptor.file) == 0 {
            log.errorf("Font definition '%s' must specify a 'file'", vfs_file_identifier(file))
            continue
        }

        font_resource_id, font_found := vfs_resolve_asset_file_id(file, descriptor.file, &scratch_buffer, .Assets)
        if !font_found {
            log.errorf("Font file '%s' not found for '%s'", font_resource_id, vfs_file_identifier(file))
            continue
        }

        font_bytes, font_read_success := vfs_read_bytes(font_resource_id, context.temp_allocator)
        if !font_read_success {
            log.errorf("Failed to read font file '%s' for descriptor '%s'", font_resource_id, vfs_file_identifier(file))
            continue
        }

        font_size := descriptor.size.? or_else DEFAULT_FONT_SIZE
        font_spacing := descriptor.spacing.? or_else DEFAULT_FONT_SPACING
        line_height_override := descriptor.line_height.? or_else 0.0
        glyphs_to_pack := descriptor.glyphs.? or_else DEFAULT_FONT_GLYPHS
        if len(glyphs_to_pack) == 0 {
            log.warnf("Font '%s' specified an empty 'glyphs' string; falling back to default glyphs", vfs_file_identifier(file))
            glyphs_to_pack = DEFAULT_FONT_GLYPHS
        }

        font, rgba_pixels, used_width, used_height, bake_success := bake_font_from_ttf(font_bytes, font_size, font_spacing, line_height_override, glyphs_to_pack, vfs_file_identifier(file))
        if !bake_success {
            continue
        }

        font_identifier := vfs_build_asset_id(file, descriptor.name, &scratch_buffer)
        font_hash := register_resource_id(font_identifier)
        handle := registry_register(&_font_manager.registry, font_hash, font)

        if font_hash not_in staged_fonts {
            append(&staged_order, font_hash)
        }

        staged_fonts[font_hash] = Staged_Font_Entry {
            handle      = handle,
            width       = used_width,
            height      = used_height,
            rgba_pixels = rgba_pixels,
            slice       = descriptor.slice,
        }
    }

    // Pass 2: Stage winning fonts into atlas directly
    for font_hash in staged_order {
        entry := staged_fonts[font_hash]
        stored_font, font_retrieved := registry_get(&_font_manager.registry, entry.handle)
        if !font_retrieved || stored_font == nil {
            continue
        }

        atlas_add_image_pixels(font_hash, entry.width, entry.height, entry.rgba_pixels)

        if entry.slice {
            for &glyph in stored_font.glyphs {
                if glyph.bounds.width <= 0.0 || glyph.bounds.height <= 0.0 {
                    continue
                }

                atlas_stage_rect(font_hash, glyph.bounds, &glyph.bounds, &glyph.page)
            }
        } else {
            for &glyph in stored_font.glyphs {
                atlas_stage_batch_frame(font_hash, &glyph.bounds, &glyph.page)
            }
        }
    }
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
font_scale_factor :: #force_inline proc(font: ^Font, size: f32) -> f32 {
    return size / f32(max(font.base_size, 1))
}

@(private = "file")
font_scaled_line_height :: #force_inline proc(font: ^Font, scale_factor: f32) -> f32 {
    return (font.line_height > 0.0 ? font.line_height : f32(font.base_size)) * scale_factor
}

@(private = "file")
font_scaled_space_advance :: #force_inline proc(font: ^Font, scale_factor: f32) -> f32 {
    space_glyph_index := get_glyph_index(font, ' ')
    space_advance := font.glyphs[space_glyph_index].advance * scale_factor
    if space_advance <= 0.0 {
        space_advance = f32(font.base_size) * 0.5 * scale_factor
    }

    return space_advance
}

@(private = "file")
decode_next_rune :: #force_inline proc(text: string) -> (character: rune, byte_count: int) {
    if text[0] < 0x80 {
        return rune(text[0]), 1
    }

    return utf8.decode_rune(text)
}

@(private = "file")
get_glyph_index :: #force_inline proc(font: ^Font, character: rune) -> int {
    if character >= 0 && character < 128 {
        glyph_index := font.ascii_map[character]
        if glyph_index >= 0 {
            return glyph_index
        }
    } else if font.glyph_map != nil {
        if glyph_index, exists := font.glyph_map[character]; exists {
            return glyph_index
        }
    }

    if font.ascii_map['?'] >= 0 {
        return font.ascii_map['?']
    }

    return 0
}

@(private = "file")
calculate_text_lines :: proc(font: ^Font, text: string, size: f32, spacing: f32 = -1.0, maximum_width: f32 = 0.0, allocator := context.temp_allocator) -> []Text_Line {
    if font == nil || len(font.glyphs) == 0 || len(text) == 0 {
        return nil
    }

    lines := make([dynamic]Text_Line, allocator)
    actual_spacing := spacing >= 0.0 ? spacing : font.spacing
    scale_factor := font_scale_factor(font, size)
    space_advance := font_scaled_space_advance(font, scale_factor)

    remaining_text := text
    for paragraph in strings.split_lines_iterator(&remaining_text) {
        if len(paragraph) == 0 {
            append(&lines, Text_Line{text = "", width = 0.0})
            continue
        }

        current_line_start := 0
        current_line_width: f32 = 0.0
        last_whitespace_index := -1
        width_at_last_whitespace: f32 = 0.0
        previous_character: rune = 0
        has_previous_character := false

        character_index := 0
        for character_index < len(paragraph) {
            character, byte_count := decode_next_rune(paragraph[character_index:])

            if character == '\r' {
                character_index += byte_count
                continue
            }

            kerning := get_kerning_advance(font, previous_character, character) * scale_factor
            spacing_before := has_previous_character ? actual_spacing : 0.0

            glyph_advance: f32 = 0.0
            if character == ' ' {
                glyph_advance = space_advance
                last_whitespace_index = character_index
                width_at_last_whitespace = current_line_width
            } else if character == '\t' {
                glyph_advance = space_advance * 4.0 + actual_spacing * 3.0
                last_whitespace_index = character_index
                width_at_last_whitespace = current_line_width
            } else {
                glyph_index := get_glyph_index(font, character)
                glyph := &font.glyphs[glyph_index]
                glyph_advance = glyph.advance * scale_factor
                if glyph_advance == 0.0 {
                    glyph_advance = glyph.bounds.width * scale_factor
                }
            }

            next_line_width := current_line_width + spacing_before + kerning + glyph_advance

            // Wrap without counting trailing inter-character spacing past the right margin
            if maximum_width > 0.0 && next_line_width > maximum_width && current_line_width > 0.0 {
                if last_whitespace_index > current_line_start {
                    line_slice := paragraph[current_line_start:last_whitespace_index]
                    append(&lines, Text_Line{text = line_slice, width = width_at_last_whitespace})

                    next_start := last_whitespace_index + 1
                    for next_start < len(paragraph) && paragraph[next_start] == ' ' {
                        next_start += 1
                    }

                    current_line_start = next_start
                    character_index = next_start
                } else {
                    line_slice := paragraph[current_line_start:character_index]
                    append(&lines, Text_Line{text = line_slice, width = current_line_width})

                    current_line_start = character_index
                }

                current_line_width = 0.0
                last_whitespace_index = -1
                previous_character = 0
                has_previous_character = false
                continue
            }

            current_line_width = next_line_width
            previous_character = (character == '\t') ? rune(0) : character
            has_previous_character = true
            character_index += byte_count
        }

        if current_line_start <= len(paragraph) {
            line_slice := paragraph[current_line_start:]
            append(&lines, Text_Line{text = line_slice, width = current_line_width})
        }
    }

    return lines[:]
}

@(private = "file")
measure_text_impl :: proc(font: ^Font, text: string, size: f32, spacing: f32 = -1.0, maximum_width: f32 = 0.0) -> (width, height: f32) {
    if font == nil || len(font.glyphs) == 0 || len(text) == 0 {
        return 0.0, 0.0
    }

    scale_factor := font_scale_factor(font, size)
    line_height := font_scaled_line_height(font, scale_factor)

    // Fast path: unwrapped text measurement with zero allocations
    if maximum_width <= 0.0 {
        actual_spacing := spacing >= 0.0 ? spacing : font.spacing
        space_advance := font_scaled_space_advance(font, scale_factor)

        widest_line: f32 = 0.0
        line_count := 0
        remaining_text := text

        for line_text in strings.split_lines_iterator(&remaining_text) {
            line_count += 1
            line_width: f32 = 0.0
            previous_character: rune = 0
            has_previous_character := false
            line_iterator := line_text

            for len(line_iterator) > 0 {
                character, byte_count := decode_next_rune(line_iterator)
                line_iterator = line_iterator[byte_count:]

                if character == '\r' {
                    continue
                }

                kerning := get_kerning_advance(font, previous_character, character) * scale_factor
                spacing_before := has_previous_character ? actual_spacing : 0.0

                glyph_advance: f32 = 0.0
                if character == ' ' {
                    glyph_advance = space_advance
                } else if character == '\t' {
                    glyph_advance = space_advance * 4.0 + actual_spacing * 3.0
                } else {
                    glyph_index := get_glyph_index(font, character)
                    glyph := &font.glyphs[glyph_index]
                    glyph_advance = glyph.advance * scale_factor
                    if glyph_advance == 0.0 {
                        glyph_advance = glyph.bounds.width * scale_factor
                    }
                }

                line_width += spacing_before + kerning + glyph_advance
                previous_character = (character == '\t') ? rune(0) : character
                has_previous_character = true
            }

            if line_width > widest_line {
                widest_line = line_width
            }
        }

        return widest_line, f32(line_count) * line_height
    }

    lines := calculate_text_lines(font, text, size, spacing, maximum_width, context.temp_allocator)
    if len(lines) == 0 {
        return 0.0, 0.0
    }

    return maximum_width, f32(len(lines)) * line_height
}

@(private = "file")
draw_text_line :: #force_inline proc(font: ^Font, text: string, start_x: f32, baseline_y: f32, scale_factor: f32, space_advance: f32, actual_spacing: f32, tint: Colour) {
    cursor_x := start_x
    previous_character: rune = 0
    remaining_text := text

    for len(remaining_text) > 0 {
        character, byte_count := decode_next_rune(remaining_text)
        remaining_text = remaining_text[byte_count:]

        switch character {
        case '\r':
            continue

        case ' ':
            cursor_x += get_kerning_advance(font, previous_character, ' ') * scale_factor + space_advance + actual_spacing
            previous_character = ' '
            continue

        case '\t':
            cursor_x += (space_advance + actual_spacing) * 4.0
            previous_character = 0
            continue
        }

        cursor_x += get_kerning_advance(font, previous_character, character) * scale_factor

        glyph_index := get_glyph_index(font, character)
        glyph := &font.glyphs[glyph_index]

        if glyph.bounds.width > 0.0 && glyph.bounds.height > 0.0 {
            destination := Rectangle {
                x      = cursor_x + (glyph.offset.x - f32(font.padding)) * scale_factor,
                y      = baseline_y + (glyph.offset.y - f32(font.padding)) * scale_factor,
                width  = glyph.bounds.width * scale_factor,
                height = glyph.bounds.height * scale_factor,
            }

            atlas_draw_quad(glyph.page, glyph.bounds, destination, {0.0, 0.0}, 0.0, tint)
        }

        advance := glyph.advance * scale_factor
        if advance == 0.0 {
            advance = glyph.bounds.width * scale_factor
        }

        cursor_x += advance + actual_spacing
        previous_character = character
    }
}

@(private = "file")
draw_text_impl :: proc(font: ^Font, text: string, position: Vector2, size: f32 = DEFAULT_FONT_SIZE, tint: Colour = WHITE, spacing: f32 = -1.0, maximum_width: f32 = 0.0, alignment: Text_Alignment = .Left) {
    if font == nil || len(font.glyphs) == 0 || len(text) == 0 {
        return
    }

    scale_factor := font_scale_factor(font, size)
    line_height := font_scaled_line_height(font, scale_factor)
    actual_spacing := spacing >= 0.0 ? spacing : font.spacing
    space_advance := font_scaled_space_advance(font, scale_factor)

    // Fast path: unwrapped left-aligned rendering without line-slice allocations
    if maximum_width <= 0.0 && alignment == .Left {
        remaining_text := text
        current_baseline_y := position.y

        for line_text in strings.split_lines_iterator(&remaining_text) {
            draw_text_line(font, line_text, position.x, current_baseline_y, scale_factor, space_advance, actual_spacing, tint)
            current_baseline_y += line_height
        }
        return
    }

    lines := calculate_text_lines(font, text, size, spacing, maximum_width, context.temp_allocator)
    if len(lines) == 0 {
        return
    }

    box_width := maximum_width
    if box_width <= 0.0 {
        for line in lines {
            if line.width > box_width {
                box_width = line.width
            }
        }
    }

    current_baseline_y := position.y

    for line in lines {
        line_offset_x: f32 = 0.0
        switch alignment {
        case .Left:
            line_offset_x = 0.0
        case .Centre:
            line_offset_x = (box_width - line.width) * 0.5
        case .Right:
            line_offset_x = box_width - line.width
        }

        draw_text_line(font, line.text, position.x + line_offset_x, current_baseline_y, scale_factor, space_advance, actual_spacing, tint)
        current_baseline_y += line_height
    }
}

// Reads raylib's default font texture back into CPU memory. On WebGL
// (OpenGL ES 2) raylib reads textures back by attaching them to a framebuffer,
// and the font's grey+alpha format can't be attached, so the read comes back
// empty and every glyph is invisible. There it is copied into an RGBA render
// target first, with blending off so the texels come across unchanged.
@(private = "file")
read_default_font_image :: proc(texture: rl.Texture2D) -> rl.Image {
    when ODIN_OS == .JS {
        target := rl.LoadRenderTexture(texture.width, texture.height)
        defer rl.UnloadRenderTexture(target)

        rl.BeginTextureMode(target)
        rl.ClearBackground({0, 0, 0, 0})
        rlgl.DrawRenderBatchActive()
        rlgl.DisableColorBlend()
        rl.DrawTexture(texture, 0, 0, rl.WHITE)
        rlgl.DrawRenderBatchActive()
        rlgl.EnableColorBlend()
        rl.EndTextureMode()

        image := rl.LoadImageFromTexture(target.texture)
        if image.data != nil {
            rl.ImageFlipVertical(&image) // render targets are stored upside down
        }
        return image
    } else {
        return rl.LoadImageFromTexture(texture)
    }
}

@(private = "file")
queue_default_font :: proc() {
    raylib_font := rl.GetFontDefault()
    if raylib_font.glyphCount <= 0 {
        return
    }

    image := read_default_font_image(raylib_font.texture)
    if image.data == nil {
        log.error("Failed to extract default Raylib font image")
        return
    }
    defer rl.UnloadImage(image)

    if image.format != .UNCOMPRESSED_R8G8B8A8 {
        rl.ImageFormat(&image, .UNCOMPRESSED_R8G8B8A8)
    }

    glyph_count := int(raylib_font.glyphCount)
    raylib_glyphs := slice.from_ptr(raylib_font.glyphs, glyph_count)
    raylib_rectangles := slice.from_ptr(raylib_font.recs, glyph_count)

    font := Font {
        base_size   = int(raylib_font.baseSize),
        line_height = f32(raylib_font.baseSize),
        padding     = int(raylib_font.glyphPadding),
        spacing     = DEFAULT_FONT_SPACING,
        glyphs      = make([]Glyph, glyph_count),
    }

    for index in 0 ..< 128 {
        font.ascii_map[index] = -1
    }

    for index in 0 ..< glyph_count {
        glyph_information := raylib_glyphs[index]
        character := rune(glyph_information.value)

        font.glyphs[index] = Glyph {
            value   = character,
            offset  = {f32(glyph_information.offsetX), f32(glyph_information.offsetY)},
            advance = f32(glyph_information.advanceX),
            bounds  = raylib_rectangles[index],
            page    = 0,
        }

        if character >= 0 && character < 128 {
            font.ascii_map[character] = index
        } else {
            if font.glyph_map == nil {
                font.glyph_map = make(map[rune]int, 16)
            }
            font.glyph_map[character] = index
        }
    }

    font_hash := register_resource_id(DEFAULT_FONT_RESOURCE_ID)
    pixels := slice.bytes_from_ptr(image.data, int(image.width * image.height * 4))
    atlas_add_image_pixels(font_hash, int(image.width), int(image.height), pixels)

    _font_manager.default_font = registry_register(&_font_manager.registry, font_hash, font)
    stored_font, found := registry_get(&_font_manager.registry, _font_manager.default_font)

    if found {
        for &glyph in stored_font.glyphs {
            if glyph.bounds.width <= 0.0 || glyph.bounds.height <= 0.0 {
                continue
            }

            atlas_stage_rect(font_hash, glyph.bounds, &glyph.bounds, &glyph.page)
        }
    }
}

@(private = "file")
tag_get_argument :: proc(tag: ^Parsed_Tag, key: string) -> (string, bool) {
    for index in 0 ..< tag.argument_count {
        if strings.equal_fold(tag.arguments[index].key, key) {
            return tag.arguments[index].value, true
        }
    }

    return "", false
}

@(private = "file")
resolve_style_tag_kind :: proc(name_slice: string) -> Style_Tag_Kind {
    tag_name_buffer: [32]u8
    if len(name_slice) > len(tag_name_buffer) {
        return .Unknown
    }

    normalised_name := buffer_write_string_lower(&tag_name_buffer, name_slice)
    switch normalised_name {
    case "colour":
        return .Colour
    case "font":
        return .Font
    case "size":
        return .Size
    case "scale":
        return .Scale
    case "wave":
        return .Wave
    case "shake":
        return .Shake
    case "rainbow":
        return .Rainbow
    case "reset":
        return .Reset
    case "sprite":
        return .Sprite
    }

    return .Unknown
}

@(private = "file")
parse_bbcode_tag :: proc(raw_tag_content: string) -> (tag: Parsed_Tag, success: bool) {
    content := strings.trim_space(raw_tag_content)
    if len(content) == 0 {
        return {}, false
    }

    if content == "/" {
        return Parsed_Tag{is_closing = true, is_pop_last = true}, true
    }

    if content[0] == '/' {
        tag.is_closing = true
        content = strings.trim_space(content[1:])
    }

    split_index := -1
    first_space_index := strings.index_byte(content, ' ')
    first_equals_index := strings.index_byte(content, '=')

    if first_space_index != -1 && first_equals_index != -1 {
        split_index = min(first_space_index, first_equals_index)
    } else if first_space_index != -1 {
        split_index = first_space_index
    } else {
        split_index = first_equals_index
    }

    name_slice := split_index == -1 ? content : content[:split_index]
    tag.kind = resolve_style_tag_kind(name_slice)

    if split_index == -1 {
        return tag, true
    }

    remainder := content[split_index:]

    if len(remainder) > 0 && remainder[0] == '=' {
        remainder_space_index := strings.index_byte(remainder, ' ')
        if remainder_space_index == -1 {
            tag.parameter = strings.trim(remainder[1:], " \"'")
            return tag, true
        } else {
            tag.parameter = strings.trim(remainder[1:remainder_space_index], " \"'")
            remainder = remainder[remainder_space_index + 1:]
        }
    }

    token_iterator := remainder
    for len(token_iterator) > 0 && tag.argument_count < MAX_TAG_ARGUMENTS {
        token_iterator = strings.trim_space(token_iterator)
        if len(token_iterator) == 0 {
            break
        }

        next_space_index := strings.index_byte(token_iterator, ' ')
        token := next_space_index != -1 ? token_iterator[:next_space_index] : token_iterator
        token_iterator = next_space_index != -1 ? token_iterator[next_space_index + 1:] : ""

        equals_index := strings.index_byte(token, '=')
        if equals_index != -1 {
            tag.arguments[tag.argument_count] = {
                key   = token[:equals_index],
                value = strings.trim(token[equals_index + 1:], " \"'"),
            }
        } else {
            tag.arguments[tag.argument_count] = {
                key   = token,
                value = "",
            }
        }
        tag.argument_count += 1
    }

    return tag, true
}

@(private = "file")
recompute_active_style :: proc(frames: []Style_Frame, initial_style: Rich_Style) -> Rich_Style {
    result := initial_style

    for frame in frames {
        #partial switch frame.kind {
        case .Base:
        case .Colour:
            result.colour = frame.colour
        case .Font:
            result.font = frame.font
        case .Size:
            result.size = frame.size
        case .Scale:
            result.size *= frame.scale
        case .Wave:
            result.effects += {.Wave}
            result.wave_amplitude = frame.wave_amplitude
            result.wave_frequency = frame.wave_frequency
        case .Shake:
            result.effects += {.Shake}
            result.shake_amplitude = frame.shake_amplitude
        case .Rainbow:
            result.effects += {.Rainbow}
            result.rainbow_speed = frame.rainbow_speed
        }
    }

    return result
}

@(private = "file")
build_rich_text_scratch :: proc(
    base_font: ^Font,
    text: string,
    base_size: f32,
    base_colour: Colour,
    base_spacing: f32 = -1.0,
    maximum_width: f32 = 0.0,
    alignment: Text_Alignment = .Left,
    copy_clip_names: bool = false,
    clip_allocator: mem.Allocator = context.temp_allocator,
) -> (
    total_size: Vector2,
    valid: bool,
) {
    if base_font == nil || len(base_font.glyphs) == 0 || len(text) == 0 {
        return {}, false
    }

    actual_spacing := base_spacing >= 0.0 ? base_spacing : base_font.spacing

    initial_style := Rich_Style {
        font            = base_font,
        size            = base_size,
        colour          = base_colour,
        spacing         = actual_spacing,
        effects         = {},
        wave_amplitude  = 3.0,
        wave_frequency  = 4.0,
        shake_amplitude = 2.0,
        rainbow_speed   = 2.0,
    }

    clear(&_font_manager.scratch_styles)
    clear(&_font_manager.scratch_items)
    clear(&_font_manager.scratch_line_spans)

    append(&_font_manager.scratch_styles, Style_Frame{kind = .Base})
    active_style := initial_style

    cursor_position := Vector2{0.0, 0.0}
    maximum_width_encountered: f32 = 0.0
    current_line_maximum_height: f32 = 0.0
    character_counter := 0
    previous_character: rune = 0

    record_line_spans := alignment != .Left
    line_start_item_index := 0
    word_start_item_index := 0
    word_start_cursor_x: f32 = 0.0
    is_at_word_boundary := true

    text_iterator := text
    for len(text_iterator) > 0 {
        is_escaped := false

        if len(text_iterator) >= 2 && ((text_iterator[0] == '\\' && text_iterator[1] == '[') || (text_iterator[0] == '[' && text_iterator[1] == '[')) {
            is_escaped = true
            text_iterator = text_iterator[1:]
        }

        if !is_escaped && text_iterator[0] == '[' {
            close_bracket_index := strings.index_byte(text_iterator, ']')
            if close_bracket_index != -1 {
                raw_tag_content := text_iterator[1:close_bracket_index]
                tag, tag_parsed := parse_bbcode_tag(raw_tag_content)

                if tag_parsed {
                    if tag.is_closing {
                        text_iterator = text_iterator[close_bracket_index + 1:]
                        previous_font := active_style.font

                        if tag.is_pop_last {
                            if len(_font_manager.scratch_styles) > 1 {
                                pop(&_font_manager.scratch_styles)
                                active_style = recompute_active_style(_font_manager.scratch_styles[:], initial_style)
                            }
                        } else {
                            #reverse for frame, index in _font_manager.scratch_styles {
                                if index == 0 {
                                    continue
                                }
                                if frame.kind == tag.kind {
                                    ordered_remove(&_font_manager.scratch_styles, index)
                                    active_style = recompute_active_style(_font_manager.scratch_styles[:], initial_style)
                                    break
                                }
                            }
                        }

                        if active_style.font != previous_font {
                            previous_character = 0
                        }
                        continue
                    }

                    if tag.kind == .Reset {
                        text_iterator = text_iterator[close_bracket_index + 1:]
                        previous_font := active_style.font

                        for len(_font_manager.scratch_styles) > 1 {
                            pop(&_font_manager.scratch_styles)
                        }
                        active_style = initial_style

                        if active_style.font != previous_font {
                            previous_character = 0
                        }
                        continue
                    }

                    new_frame := Style_Frame {
                        kind = tag.kind,
                    }
                    tag_handled := true

                    switch tag.kind {
                    case .Colour:
                        colour_string, has_colour := tag_get_argument(&tag, "value")
                        if len(tag.parameter) > 0 {
                            colour_string = tag.parameter
                            has_colour = true
                        }
                        parsed_colour := active_style.colour
                        if has_colour {
                            parsed_colour, _ = parse_colour(colour_string, active_style.colour)
                        }
                        new_frame.colour = parsed_colour

                    case .Font:
                        font_identifier, has_font_identifier := tag_get_argument(&tag, "id")
                        if len(tag.parameter) > 0 {
                            font_identifier = tag.parameter
                            has_font_identifier = true
                        }
                        selected_font := active_style.font
                        if has_font_identifier {
                            if font_pointer, font_found := registry_get(&_font_manager.registry, font_identifier); font_found && len(font_pointer.glyphs) > 0 {
                                selected_font = font_pointer
                            }
                        }
                        new_frame.font = selected_font

                    case .Size:
                        size_string, has_size := tag_get_argument(&tag, "value")
                        if len(tag.parameter) > 0 {
                            size_string = tag.parameter
                            has_size = true
                        }
                        selected_size := active_style.size
                        if has_size {
                            if parsed_size, size_valid := strconv.parse_f32(size_string); size_valid && parsed_size > 0.0 {
                                selected_size = parsed_size
                            }
                        }
                        new_frame.size = selected_size

                    case .Scale:
                        scale_string, has_scale := tag_get_argument(&tag, "value")
                        if len(tag.parameter) > 0 {
                            scale_string = tag.parameter
                            has_scale = true
                        }
                        selected_scale: f32 = 1.0
                        if has_scale {
                            if parsed_scale, scale_valid := strconv.parse_f32(scale_string); scale_valid && parsed_scale > 0.0 {
                                selected_scale = parsed_scale
                            }
                        }
                        new_frame.scale = selected_scale

                    case .Wave:
                        new_frame.wave_amplitude = active_style.wave_amplitude
                        new_frame.wave_frequency = active_style.wave_frequency
                        if amplitude_string, has_amplitude := tag_get_argument(&tag, "amp"); has_amplitude {
                            new_frame.wave_amplitude = strconv.parse_f32(amplitude_string) or_else new_frame.wave_amplitude
                        } else if magnitude_string, has_magnitude := tag_get_argument(&tag, "mag"); has_magnitude {
                            new_frame.wave_amplitude = strconv.parse_f32(magnitude_string) or_else new_frame.wave_amplitude
                        }
                        if frequency_string, has_frequency := tag_get_argument(&tag, "freq"); has_frequency {
                            new_frame.wave_frequency = strconv.parse_f32(frequency_string) or_else new_frame.wave_frequency
                        }

                    case .Shake:
                        new_frame.shake_amplitude = active_style.shake_amplitude
                        if amplitude_string, has_amplitude := tag_get_argument(&tag, "amp"); has_amplitude {
                            new_frame.shake_amplitude = strconv.parse_f32(amplitude_string) or_else new_frame.shake_amplitude
                        }

                    case .Rainbow:
                        new_frame.rainbow_speed = active_style.rainbow_speed
                        if speed_string, has_speed := tag_get_argument(&tag, "speed"); has_speed {
                            new_frame.rainbow_speed = strconv.parse_f32(speed_string) or_else new_frame.rainbow_speed
                        }

                    case .Sprite:
                        sprite_identifier, has_sprite_identifier := tag_get_argument(&tag, "id")
                        if len(tag.parameter) > 0 {
                            sprite_identifier = tag.parameter
                            has_sprite_identifier = true
                        }

                        if has_sprite_identifier {
                            if sprite_handle, sprite_found := get_sprite_handle(sprite_identifier); sprite_found {
                                frame_index := 0
                                clip_name, has_clip_name := tag_get_argument(&tag, "clip")

                                if has_clip_name {
                                    frame_index, _ = sprite_evaluate_clip(sprite_handle, clip_name, -1.0)
                                } else if frame_string, has_frame_index := tag_get_argument(&tag, "frame"); has_frame_index {
                                    frame_index = strconv.parse_int(frame_string) or_else 0
                                }

                                if frame, frame_found := sprite_get_frame(sprite_handle, frame_index); frame_found {
                                    resolved_clip_name := ""
                                    if copy_clip_names && has_clip_name {
                                        resolved_clip_name = strings.clone(clip_name, clip_allocator)
                                    }

                                    scale_factor := font_scale_factor(active_style.font, active_style.size)
                                    line_height := font_scaled_line_height(active_style.font, scale_factor)

                                    sprite_height := line_height
                                    sprite_width := (frame.bounds.height > 0.0) ? (frame.bounds.width / frame.bounds.height) * sprite_height : sprite_height

                                    if current_line_maximum_height < line_height {
                                        current_line_maximum_height = line_height
                                    }

                                    if is_at_word_boundary {
                                        word_start_item_index = len(_font_manager.scratch_items)
                                        word_start_cursor_x = cursor_position.x
                                        is_at_word_boundary = false
                                    }

                                    sprite_origin_x := cursor_position.x

                                    append(
                                        &_font_manager.scratch_items,
                                        Rich_Item {
                                            kind = .Sprite,
                                            position = {sprite_origin_x, cursor_position.y + (line_height - sprite_height) * 0.5},
                                            size = {sprite_width, sprite_height},
                                            bounds = frame.bounds,
                                            page = frame.page,
                                            colour = active_style.colour,
                                            effects = active_style.effects,
                                            wave_amplitude = active_style.wave_amplitude,
                                            wave_frequency = active_style.wave_frequency,
                                            shake_amplitude = active_style.shake_amplitude,
                                            rainbow_speed = active_style.rainbow_speed,
                                            character_index = character_counter,
                                            sprite_handle = sprite_handle,
                                            clip_name = resolved_clip_name,
                                        },
                                    )

                                    visual_end_x := sprite_origin_x + sprite_width
                                    if visual_end_x > maximum_width_encountered {
                                        maximum_width_encountered = visual_end_x
                                    }

                                    character_counter += 1
                                    cursor_position.x = visual_end_x + active_style.spacing
                                    previous_character = 0

                                    if maximum_width > 0.0 && visual_end_x > maximum_width {
                                        wrap_rich_text_line(
                                            &_font_manager.scratch_items,
                                            &_font_manager.scratch_line_spans,
                                            record_line_spans,
                                            &line_start_item_index,
                                            &word_start_item_index,
                                            &word_start_cursor_x,
                                            sprite_origin_x,
                                            true,
                                            &cursor_position,
                                            &current_line_maximum_height,
                                            line_height,
                                        )
                                    }

                                    text_iterator = text_iterator[close_bracket_index + 1:]
                                    continue
                                }
                            }
                        }
                        tag_handled = false

                    case .Base, .Reset, .Unknown:
                        tag_handled = false
                    }

                    if tag_handled {
                        text_iterator = text_iterator[close_bracket_index + 1:]
                        previous_font := active_style.font
                        append(&_font_manager.scratch_styles, new_frame)
                        active_style = recompute_active_style(_font_manager.scratch_styles[:], initial_style)
                        if active_style.font != previous_font {
                            previous_character = 0
                        }
                        continue
                    }
                }
            }
        }

        character, byte_count := decode_next_rune(text_iterator)
        text_iterator = text_iterator[byte_count:]

        scale_factor := font_scale_factor(active_style.font, active_style.size)
        line_height := font_scaled_line_height(active_style.font, scale_factor)

        if current_line_maximum_height < line_height {
            current_line_maximum_height = line_height
        }

        switch character {
        case '\n':
            if cursor_position.x > maximum_width_encountered {
                maximum_width_encountered = cursor_position.x
            }

            effective_line_height := current_line_maximum_height > 0.0 ? current_line_maximum_height : line_height
            if record_line_spans {
                append(&_font_manager.scratch_line_spans, Rich_Text_Line_Span{start_item_index = line_start_item_index, end_item_index = len(_font_manager.scratch_items)})
            }

            cursor_position.y += effective_line_height
            cursor_position.x = 0.0
            current_line_maximum_height = 0.0
            line_start_item_index = len(_font_manager.scratch_items)
            word_start_item_index = len(_font_manager.scratch_items)
            word_start_cursor_x = 0.0
            is_at_word_boundary = true
            previous_character = 0
            continue

        case '\r':
            continue

        case '\t':
            space_advance := font_scaled_space_advance(active_style.font, scale_factor)
            cursor_position.x += (space_advance + active_style.spacing) * 4.0
            is_at_word_boundary = true
            previous_character = 0
            continue

        case ' ':
            space_advance := font_scaled_space_advance(active_style.font, scale_factor)
            kerning := get_kerning_advance(active_style.font, previous_character, ' ') * scale_factor
            cursor_position.x += kerning + space_advance + active_style.spacing
            is_at_word_boundary = true
            previous_character = ' '
            continue
        }

        if is_at_word_boundary {
            word_start_item_index = len(_font_manager.scratch_items)
            word_start_cursor_x = cursor_position.x
            is_at_word_boundary = false
        }

        kerning := get_kerning_advance(active_style.font, previous_character, character) * scale_factor
        cursor_position.x += kerning
        glyph_origin_x := cursor_position.x

        glyph_index := get_glyph_index(active_style.font, character)
        glyph := &active_style.font.glyphs[glyph_index]

        item_was_appended := false
        if glyph.bounds.width > 0.0 && glyph.bounds.height > 0.0 {
            item_position := Vector2{cursor_position.x + (glyph.offset.x - f32(active_style.font.padding)) * scale_factor, cursor_position.y + (glyph.offset.y - f32(active_style.font.padding)) * scale_factor}
            item_size := Vector2{glyph.bounds.width * scale_factor, glyph.bounds.height * scale_factor}

            append(
                &_font_manager.scratch_items,
                Rich_Item {
                    kind = .Glyph,
                    position = item_position,
                    size = item_size,
                    bounds = glyph.bounds,
                    page = glyph.page,
                    colour = active_style.colour,
                    effects = active_style.effects,
                    wave_amplitude = active_style.wave_amplitude,
                    wave_frequency = active_style.wave_frequency,
                    shake_amplitude = active_style.shake_amplitude,
                    rainbow_speed = active_style.rainbow_speed,
                    character_index = character_counter,
                },
            )
            item_was_appended = true
        }

        advance := glyph.advance * scale_factor
        if advance == 0.0 {
            advance = glyph.bounds.width * scale_factor
        }

        visual_end_x := cursor_position.x + advance
        if visual_end_x > maximum_width_encountered {
            maximum_width_encountered = visual_end_x
        }

        cursor_position.x = visual_end_x + active_style.spacing
        character_counter += 1
        previous_character = character

        if maximum_width > 0.0 && visual_end_x > maximum_width {
            wrap_rich_text_line(
                &_font_manager.scratch_items,
                &_font_manager.scratch_line_spans,
                record_line_spans,
                &line_start_item_index,
                &word_start_item_index,
                &word_start_cursor_x,
                glyph_origin_x,
                item_was_appended,
                &cursor_position,
                &current_line_maximum_height,
                line_height,
            )
        }
    }

    if record_line_spans && (line_start_item_index < len(_font_manager.scratch_items) || len(_font_manager.scratch_line_spans) == 0) {
        append(&_font_manager.scratch_line_spans, Rich_Text_Line_Span{start_item_index = line_start_item_index, end_item_index = len(_font_manager.scratch_items)})
    }

    container_width := maximum_width > 0.0 ? maximum_width : maximum_width_encountered

    if alignment != .Left && len(_font_manager.scratch_items) > 0 {
        for line_span in _font_manager.scratch_line_spans {
            if line_span.end_item_index <= line_span.start_item_index {
                continue
            }

            first_item_x := _font_manager.scratch_items[line_span.start_item_index].position.x
            last_item := &_font_manager.scratch_items[line_span.end_item_index - 1]
            line_right_x := last_item.position.x + last_item.size.x
            line_width := line_right_x - first_item_x

            horizontal_offset: f32 = 0.0
            switch alignment {
            case .Left:
                horizontal_offset = 0.0
            case .Centre:
                horizontal_offset = (container_width - line_width) * 0.5 - first_item_x
            case .Right:
                horizontal_offset = (container_width - line_width) - first_item_x
            }

            if horizontal_offset != 0.0 {
                for item_index in line_span.start_item_index ..< line_span.end_item_index {
                    _font_manager.scratch_items[item_index].position.x += horizontal_offset
                }
            }
        }
    }

    final_scale_factor := font_scale_factor(active_style.font, active_style.size)
    fallback_line_height := font_scaled_line_height(active_style.font, final_scale_factor)

    total_height: f32
    if current_line_maximum_height > 0.0 {
        total_height = cursor_position.y + current_line_maximum_height
    } else if cursor_position.y > 0.0 {
        total_height = cursor_position.y
    } else {
        total_height = fallback_line_height
    }

    return {container_width, total_height}, true
}

@(private = "file")
rich_text_layout_impl :: proc(base_font: ^Font, text: string, base_size: f32, base_colour: Colour, base_spacing: f32 = -1.0, maximum_width: f32 = 0.0, alignment: Text_Alignment = .Left, allocator := context.temp_allocator) -> Rich_Text_Layout {
    total_size, valid := build_rich_text_scratch(base_font, text, base_size, base_colour, base_spacing, maximum_width, alignment, copy_clip_names = true, clip_allocator = allocator)
    if !valid {
        return {}
    }

    items_slice := slice.clone(_font_manager.scratch_items[:], allocator)

    return Rich_Text_Layout{size = total_size, items = items_slice}
}

@(private = "file")
measure_rich_text_impl :: proc(base_font: ^Font, text: string, base_size: f32 = DEFAULT_FONT_SIZE, base_spacing: f32 = -1.0, maximum_width: f32 = 0.0) -> (width, height: f32) {
    total_size, _ := build_rich_text_scratch(base_font, text, base_size, WHITE, base_spacing, maximum_width, .Left, copy_clip_names = false)
    return total_size.x, total_size.y
}

@(private = "file")
wrap_rich_text_line :: proc(
    items: ^[dynamic]Rich_Item,
    line_spans: ^[dynamic]Rich_Text_Line_Span,
    record_line_spans: bool,
    line_start_item_index: ^int,
    word_start_item_index: ^int,
    word_start_cursor_x: ^f32,
    item_origin_x: f32,
    item_was_appended: bool,
    cursor_position: ^Vector2,
    current_line_maximum_height: ^f32,
    line_height: f32,
) -> bool {
    break_item_index := -1
    horizontal_shift: f32 = 0.0

    if word_start_item_index^ > line_start_item_index^ {
        break_item_index = word_start_item_index^
        horizontal_shift = word_start_cursor_x^
    } else if item_was_appended {
        last_item_index := len(items) - 1
        if last_item_index > line_start_item_index^ && item_origin_x > 0.0 {
            break_item_index = last_item_index
            horizontal_shift = item_origin_x
        }
    }

    if break_item_index == -1 {
        return false
    }

    effective_line_height := current_line_maximum_height^ > 0.0 ? current_line_maximum_height^ : line_height

    if record_line_spans {
        append(line_spans, Rich_Text_Line_Span{start_item_index = line_start_item_index^, end_item_index = break_item_index})
    }

    for item_index in break_item_index ..< len(items) {
        items[item_index].position.x -= horizontal_shift
        items[item_index].position.y += effective_line_height
    }

    cursor_position.x -= horizontal_shift
    cursor_position.y += effective_line_height

    line_start_item_index^ = break_item_index
    word_start_item_index^ = break_item_index
    word_start_cursor_x^ = 0.0
    current_line_maximum_height^ = line_height

    return true
}

@(private = "file")
add_kerning_pair :: proc(font: ^Font, first_character, second_character: rune, advance: f32) {
    if advance == 0.0 {
        return
    }

    font.has_kerning = true

    if first_character >= 0 && first_character < 128 && second_character >= 0 && second_character < 128 {
        if len(font.ascii_kerning) == 0 {
            font.ascii_kerning = make([]f32, 128 * 128)
        }

        font.ascii_kerning[int(first_character) * 128 + int(second_character)] = advance
        return
    }

    if font.kerning_map == nil {
        font.kerning_map = make(map[u64]f32, 32)
    }

    pair_key := (u64(u32(first_character)) << 32) | u64(u32(second_character))
    font.kerning_map[pair_key] = advance
}

@(private = "file")
get_kerning_advance :: #force_inline proc(font: ^Font, first_character, second_character: rune) -> f32 {
    if !font.has_kerning || first_character == 0 {
        return 0.0
    }

    if first_character >= 0 && first_character < 128 && second_character >= 0 && second_character < 128 {
        if len(font.ascii_kerning) > 0 {
            return font.ascii_kerning[int(first_character) * 128 + int(second_character)]
        }

        return 0.0
    }

    if font.kerning_map == nil {
        return 0.0
    }

    pair_key := (u64(u32(first_character)) << 32) | u64(u32(second_character))
    return font.kerning_map[pair_key] or_else 0.0
}
