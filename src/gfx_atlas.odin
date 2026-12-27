package slate

import img "core:image"
import _ "core:image/png"
import _ "core:image/qoi"
import "core:mem"
import "core:slice"
import rp "libs/rect_pack"
import "log"
import rl "vendor:raylib"

// =============================================================================
// Constants
// =============================================================================

@(private)
DEFAULT_ATLAS_PAGE_SIZE :: 4096

@(private)
ATLAS_PADDING :: 2

@(private)
MAX_ATLAS_PAGES :: 16

// =============================================================================
// Types
// =============================================================================

@(private = "file")
Atlas_Image :: struct {
    width:  int,
    height: int,
    pixels: []u8,
}

@(private = "file")
Atlas_Direct_Target :: struct {
    out_bounds: ^Rectangle,
    out_page:   ^int,
}

@(private = "file")
Atlas_Batch_Target :: struct {
    frames: [dynamic]^Rectangle,
    pages:  [dynamic]^int,
}

@(private = "file")
Atlas_Stage_Target :: union {
    Atlas_Direct_Target,
    Atlas_Batch_Target,
}

@(private = "file")
Atlas_Item :: struct {
    image_hash: Resource_Hash,
    source:     Rectangle,
    target:     Atlas_Stage_Target,
    page:       int,
    packed_x:   int,
    packed_y:   int,
    was_packed: bool,
}

Atlas_Filter :: enum {
    Point,
    Bilinear,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_atlas_manager: struct {
    is_initialised:  bool,
    page_size:       int,
    filter:          Atlas_Filter,
    pages:           [dynamic]rl.Texture2D,
    page_handles:    [dynamic]Texture_Handle,
    shapes_page:     int,
    shapes_rect:     Rectangle,
    staging_images:  map[Resource_Hash]Atlas_Image,
    staging_batches: map[Resource_Hash]Atlas_Batch_Target,
    staging_items:   [dynamic]Atlas_Item,
    allocator:       mem.Allocator,
}

// =============================================================================
// Lifecycle
// =============================================================================

@(private)
atlas_init :: proc(page_size := DEFAULT_ATLAS_PAGE_SIZE, allocator := context.allocator) {
    if _atlas_manager.is_initialised {
        return
    }

    _atlas_manager.allocator = allocator
    _atlas_manager.page_size = max(page_size, DEFAULT_ATLAS_PAGE_SIZE)
    _atlas_manager.pages = make([dynamic]rl.Texture2D, allocator)
    _atlas_manager.page_handles = make([dynamic]Texture_Handle, allocator)
    _atlas_manager.staging_images = make(map[Resource_Hash]Atlas_Image, 64, allocator)
    _atlas_manager.staging_batches = make(map[Resource_Hash]Atlas_Batch_Target, 16, allocator)
    _atlas_manager.staging_items = make([dynamic]Atlas_Item, allocator)
    _atlas_manager.is_initialised = true

    queue_shapes_pixel()
}

@(private)
atlas_shutdown :: proc() {
    if !_atlas_manager.is_initialised {
        return
    }

    for page in _atlas_manager.pages {
        if rl.IsTextureValid(page) {
            rl.UnloadTexture(page)
        }
    }
    delete(_atlas_manager.pages)
    delete(_atlas_manager.page_handles)

    _atlas_manager.pages = nil
    _atlas_manager.page_handles = nil

    atlas_free_staging()
    _atlas_manager.is_initialised = false
}

// =============================================================================
// Staging API
// =============================================================================

atlas_load_image :: proc(resource_id: string) -> (size: Vector2, hash: Resource_Hash, success: bool) {
    hash = resource_hash(resource_id)
    if image, exists := _atlas_manager.staging_images[hash]; exists {
        return {f32(image.width), f32(image.height)}, hash, true
    }

    raw_bytes, read_success := vfs_read_bytes(resource_id, .Files, context.temp_allocator)
    if !read_success {
        log.errorf("Missing file '%s'", resource_id)

        return {}, 0, false
    }

    options := img.Options{.alpha_add_if_missing}
    decoded, decode_error := img.load_from_bytes(raw_bytes, options)
    defer img.destroy(decoded)

    if decode_error != nil {
        log.errorf("Failed to decode '%s': %v", resource_id, decode_error)

        return {}, 0, false
    }

    pixel_bytes := bytes_from_image(decoded, _atlas_manager.allocator)

    _atlas_manager.staging_images[hash] = Atlas_Image {
        width  = decoded.width,
        height = decoded.height,
        pixels = pixel_bytes,
    }

    return {f32(decoded.width), f32(decoded.height)}, hash, true
}

atlas_add_image_pixels :: proc(hash: Resource_Hash, width, height: int, pixels: []u8) {
    if existing_image, exists := _atlas_manager.staging_images[hash]; exists {
        delete(existing_image.pixels, _atlas_manager.allocator)
        atlas_unstage_image(hash)
    }

    pixel_copy := make([]u8, len(pixels), _atlas_manager.allocator)
    copy(pixel_copy, pixels)

    _atlas_manager.staging_images[hash] = Atlas_Image {
        width  = width,
        height = height,
        pixels = pixel_copy,
    }
}

atlas_stage_rect :: proc(image_hash: Resource_Hash, source: Rectangle, out_bounds: ^Rectangle, out_page: ^int) {
    if source.width <= 0 || source.height <= 0 {
        return
    }

    append(&_atlas_manager.staging_items, Atlas_Item{image_hash = image_hash, source = source, target = Atlas_Direct_Target{out_bounds, out_page}})
}

atlas_stage_batch_frame :: proc(image_hash: Resource_Hash, out_bounds: ^Rectangle, out_page: ^int) {
    if out_bounds == nil || out_page == nil {
        return
    }

    image, exists := _atlas_manager.staging_images[image_hash]
    if !exists || image.width <= 0 || image.height <= 0 {
        return
    }

    if image_hash not_in _atlas_manager.staging_batches {
        _atlas_manager.staging_batches[image_hash] = Atlas_Batch_Target {
            frames = make([dynamic]^Rectangle, _atlas_manager.allocator),
            pages  = make([dynamic]^int, _atlas_manager.allocator),
        }
    }

    batch := &_atlas_manager.staging_batches[image_hash]
    append(&batch.frames, out_bounds)
    append(&batch.pages, out_page)
}

atlas_stage_sheet_frames :: proc(image_hash: Resource_Hash, frames: []^Rectangle, pages: []^int) {
    for index in 0 ..< min(len(frames), len(pages)) {
        atlas_stage_batch_frame(image_hash, frames[index], pages[index])
    }
}

// =============================================================================
// Atlas Page Info
// =============================================================================

atlas_set_filter :: proc(filter: Atlas_Filter) {
    _atlas_manager.filter = filter

    if !_atlas_manager.is_initialised {
        return
    }

    raylib_filter: rl.TextureFilter = (filter == .Point) ? .POINT : .BILINEAR

    for page in _atlas_manager.pages {
        if rl.IsTextureValid(page) {
            rl.SetTextureFilter(page, raylib_filter)
        }
    }
}

atlas_get_filter :: #force_inline proc() -> Atlas_Filter {
    return _atlas_manager.filter
}

@(private)
atlas_get_page_texture :: #force_inline proc(page_index: int) -> (texture: rl.Texture2D, exists: bool) {
    if page_index >= 0 && page_index < len(_atlas_manager.pages) {
        return _atlas_manager.pages[page_index], true
    }

    return {}, false
}

atlas_get_page_count :: #force_inline proc() -> int {
    return len(_atlas_manager.pages)
}

atlas_get_page_size :: #force_inline proc(page_index: int) -> (width: int, height: int) {
    if page_index >= 0 && page_index < len(_atlas_manager.pages) {
        page := _atlas_manager.pages[page_index]
        return int(page.width), int(page.height)
    }

    return 0, 0
}

atlas_get_page_texture_handle :: #force_inline proc(page_index: int) -> (handle: Texture_Handle, exists: bool) #optional_ok {
    if page_index >= 0 && page_index < len(_atlas_manager.page_handles) {
        candidate := _atlas_manager.page_handles[page_index]
        return candidate, texture_is_valid(candidate)
    }

    return {}, false
}

// =============================================================================
// Baking
// =============================================================================

atlas_bake :: proc() {
    for image_hash, batch in _atlas_manager.staging_batches {
        if len(batch.frames) == 0 {
            continue
        }

        image, exists := _atlas_manager.staging_images[image_hash]
        if !exists || image.width <= 0 || image.height <= 0 {
            continue
        }

        append(&_atlas_manager.staging_items, Atlas_Item{image_hash = image_hash, source = Rectangle{0, 0, f32(image.width), f32(image.height)}, target = batch})
    }

    if len(_atlas_manager.staging_items) == 0 {
        return
    }

    pack_rectangles()
    generate_gpu_pages()
    atlas_clear_staging()

    if _atlas_manager.shapes_page < len(_atlas_manager.pages) && _atlas_manager.shapes_rect.width > 0 {
        rl.SetShapesTexture(_atlas_manager.pages[_atlas_manager.shapes_page], _atlas_manager.shapes_rect)
    }

    log.infof("Baked %d page(s) successfully.", len(_atlas_manager.pages))
}

// =============================================================================
// Rendering API
// =============================================================================

atlas_draw_quad :: #force_inline proc(page: int, source: Rectangle, destination: Rectangle, origin: Origin = {0, 0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if page < 0 || page >= len(_atlas_manager.pages) {
        return
    }

    rl.DrawTexturePro(_atlas_manager.pages[page], source, destination, origin, rotation, tint)
}

atlas_draw_nslice :: #force_inline proc(page: int, nslice: NSlice_Info, source: Rectangle, destination: Rectangle, origin: Origin = {0, 0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if page < 0 || page >= len(_atlas_manager.pages) {
        return
    }

    raylib_patch_info := rl.NPatchInfo {
        source = source,
        left   = i32(nslice.left),
        top    = i32(nslice.top),
        right  = i32(nslice.right),
        bottom = i32(nslice.bottom),
        layout = rl.NPatchLayout(nslice.layout),
    }

    rl.DrawTextureNPatch(_atlas_manager.pages[page], raylib_patch_info, destination, origin, rotation, tint)
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
expand_channels_to_rgba :: #force_inline proc($Sample_Type: typeid, samples: []Sample_Type, channels: int, pixel_count: int, rgba_bytes: []u8) {
    if len(samples) < pixel_count * channels {
        return
    }

    to_u8 :: #force_inline proc(value: Sample_Type) -> u8 {
        when Sample_Type == u16 {
            return u8(value >> 8)
        } else {
            return value
        }
    }

    switch channels {
    case 1:
        for pixel_index in 0 ..< pixel_count {
            grey := to_u8(samples[pixel_index])
            destination := pixel_index * 4
            rgba_bytes[destination + 0] = grey
            rgba_bytes[destination + 1] = grey
            rgba_bytes[destination + 2] = grey
            rgba_bytes[destination + 3] = 255
        }

    case 2:
        for pixel_index in 0 ..< pixel_count {
            source := pixel_index * 2
            destination := pixel_index * 4
            grey := to_u8(samples[source + 0])
            rgba_bytes[destination + 0] = grey
            rgba_bytes[destination + 1] = grey
            rgba_bytes[destination + 2] = grey
            rgba_bytes[destination + 3] = to_u8(samples[source + 1])
        }

    case 3:
        for pixel_index in 0 ..< pixel_count {
            source := pixel_index * 3
            destination := pixel_index * 4
            rgba_bytes[destination + 0] = to_u8(samples[source + 0])
            rgba_bytes[destination + 1] = to_u8(samples[source + 1])
            rgba_bytes[destination + 2] = to_u8(samples[source + 2])
            rgba_bytes[destination + 3] = 255
        }

    case 4:
        for pixel_index in 0 ..< pixel_count {
            source := pixel_index * 4
            destination := pixel_index * 4
            rgba_bytes[destination + 0] = to_u8(samples[source + 0])
            rgba_bytes[destination + 1] = to_u8(samples[source + 1])
            rgba_bytes[destination + 2] = to_u8(samples[source + 2])
            rgba_bytes[destination + 3] = to_u8(samples[source + 3])
        }
    }
}

@(private)
bytes_from_image :: proc(image: ^img.Image, allocator: mem.Allocator = context.allocator) -> []u8 {
    if image == nil || len(image.pixels) == 0 || image.width <= 0 || image.height <= 0 {
        return nil
    }

    if image.channels == 4 && image.depth == 8 {
        return slice.clone(image.pixels[:], allocator)
    }

    pixel_count := image.width * image.height
    rgba_bytes := make([]u8, pixel_count * 4, allocator)

    if image.depth == 16 {
        samples := slice.reinterpret([]u16, image.pixels[:])
        expand_channels_to_rgba(u16, samples, image.channels, pixel_count, rgba_bytes)
    } else if image.depth == 8 {
        expand_channels_to_rgba(u8, image.pixels[:], image.channels, pixel_count, rgba_bytes)
    }

    return rgba_bytes
}

@(private = "file")
queue_shapes_pixel :: proc() {
    SHAPES_RESOURCE_ID :: ENGINE_NAMESPACE + ":shape"
    SHAPES_PIXEL_SIZE :: 8

    white_pixels: [SHAPES_PIXEL_SIZE * SHAPES_PIXEL_SIZE * 4]u8
    slice.fill(white_pixels[:], 255)

    hash := resource_hash(SHAPES_RESOURCE_ID)

    atlas_add_image_pixels(hash, SHAPES_PIXEL_SIZE, SHAPES_PIXEL_SIZE, white_pixels[:])
    atlas_stage_rect(hash, Rectangle{0, 0, SHAPES_PIXEL_SIZE, SHAPES_PIXEL_SIZE}, &_atlas_manager.shapes_rect, &_atlas_manager.shapes_page)
}

@(private = "file")
pack_rectangles :: proc() {
    page_dimension := _atlas_manager.page_size

    unpacked := make([dynamic]rp.Rectangle, 0, len(_atlas_manager.staging_items), context.temp_allocator)
    for item, index in _atlas_manager.staging_items {
        append(&unpacked, rp.Rectangle{identifier = index, width = int(item.source.width) + ATLAS_PADDING, height = int(item.source.height) + ATLAS_PADDING})
    }

    nodes := make([]rp.Node, page_dimension, context.temp_allocator)
    current_page := 0

    for len(unpacked) > 0 && current_page < MAX_ATLAS_PAGES {
        packer_context: rp.Context
        rp.init_target(&packer_context, page_dimension, page_dimension, nodes)

        all_packed := rp.pack_rectangles(&packer_context, unpacked[:], context.temp_allocator)

        if all_packed {
            for rectangle in unpacked {
                item := &_atlas_manager.staging_items[rectangle.identifier]
                item.page = current_page
                item.packed_x = rectangle.x
                item.packed_y = rectangle.y
                item.was_packed = true
            }

            clear(&unpacked)
            break
        }

        next_unpacked := make([dynamic]rp.Rectangle, 0, len(unpacked), context.temp_allocator)
        for rectangle in unpacked {
            if rectangle.was_packed {
                item := &_atlas_manager.staging_items[rectangle.identifier]
                item.page = current_page
                item.packed_x = rectangle.x
                item.packed_y = rectangle.y
                item.was_packed = true
            } else {
                append(&next_unpacked, rectangle)
            }
        }

        if len(next_unpacked) == len(unpacked) {
            break
        }

        unpacked = next_unpacked
        current_page += 1
    }

    if len(unpacked) > 0 {
        log.errorf("%d rectangle(s) could not be packed (page size %dx%d, max pages %d)", len(unpacked), page_dimension, page_dimension, MAX_ATLAS_PAGES)
    }
}

@(private = "file")
extrude_atlas_padding :: proc(page_pixels: []u8, page_width: int, page_height: int, destination_x: int, destination_y: int, item_width: int, item_height: int, padding_per_side: int) {
    if destination_x < 0 || destination_y < 0 || padding_per_side <= 0 {
        return
    }

    clamped_width := min(item_width, page_width - destination_x)
    clamped_height := min(item_height, page_height - destination_y)
    if clamped_width <= 0 || clamped_height <= 0 {
        return
    }

    destination_stride := page_width * 4

    read_pixel :: #force_inline proc(pixels: []u8, stride: int, x: int, y: int) -> [4]u8 {
        offset := y * stride + x * 4
        return {pixels[offset + 0], pixels[offset + 1], pixels[offset + 2], pixels[offset + 3]}
    }

    write_pixel :: #force_inline proc(pixels: []u8, stride: int, page_width: int, page_height: int, x: int, y: int, colour: [4]u8) {
        if x < 0 || x >= page_width || y < 0 || y >= page_height {
            return
        }

        offset := y * stride + x * 4
        pixels[offset + 0] = colour[0]
        pixels[offset + 1] = colour[1]
        pixels[offset + 2] = colour[2]
        pixels[offset + 3] = colour[3]
    }

    // Left and right edges
    for row in 0 ..< clamped_height {
        pixel_y := destination_y + row
        left_colour := read_pixel(page_pixels, destination_stride, destination_x, pixel_y)
        right_colour := read_pixel(page_pixels, destination_stride, destination_x + clamped_width - 1, pixel_y)

        for offset in 1 ..= padding_per_side {
            write_pixel(page_pixels, destination_stride, page_width, page_height, destination_x - offset, pixel_y, left_colour)
            write_pixel(page_pixels, destination_stride, page_width, page_height, destination_x + clamped_width - 1 + offset, pixel_y, right_colour)
        }
    }

    // Top and bottom edges (including extruded corners)
    start_x := destination_x - padding_per_side
    end_x := destination_x + clamped_width + padding_per_side

    for pixel_x in start_x ..< end_x {
        clamped_x := clamp(pixel_x, destination_x, destination_x + clamped_width - 1)
        top_colour := read_pixel(page_pixels, destination_stride, clamped_x, destination_y)
        bottom_colour := read_pixel(page_pixels, destination_stride, clamped_x, destination_y + clamped_height - 1)

        for offset in 1 ..= padding_per_side {
            write_pixel(page_pixels, destination_stride, page_width, page_height, pixel_x, destination_y - offset, top_colour)
            write_pixel(page_pixels, destination_stride, page_width, page_height, pixel_x, destination_y + clamped_height - 1 + offset, bottom_colour)
        }
    }
}

@(private = "file")
generate_gpu_pages :: proc() {
    SHAPES_PIXEL_INSET :: 2

    total_pages := 0

    for item in _atlas_manager.staging_items {
        if item.was_packed && item.page >= total_pages {
            total_pages = item.page + 1
        }
    }

    if total_pages == 0 {
        return
    }

    half_padding := ATLAS_PADDING / 2
    shapes_packed_this_pass := false
    identifier_buffer: [64]u8

    for page_index in 0 ..< total_pages {
        max_width, max_height: int

        for item in _atlas_manager.staging_items {
            if item.was_packed && item.page == page_index {
                right := item.packed_x + int(item.source.width) + ATLAS_PADDING
                bottom := item.packed_y + int(item.source.height) + ATLAS_PADDING

                if right > max_width {
                    max_width = right
                }
                if bottom > max_height {
                    max_height = bottom
                }
            }
        }

        if max_width == 0 || max_height == 0 {
            continue
        }

        page_width := (max_width + 3) & ~int(3)
        page_height := max_height

        page_pixels := make([]u8, page_width * page_height * 4)
        defer delete(page_pixels)

        last_hash := Resource_Hash(max(u64))
        source_image: Atlas_Image
        actual_page := len(_atlas_manager.pages)

        for &item in _atlas_manager.staging_items {
            if !item.was_packed || item.page != page_index {
                continue
            }

            if item.image_hash != last_hash {
                last_hash = item.image_hash
                source_image = _atlas_manager.staging_images[last_hash]
            }

            padded_x := item.packed_x + half_padding
            padded_y := item.packed_y + half_padding

            fast_blit_pixels(page_pixels, page_width, source_image.pixels, source_image.width, item.source, padded_x, padded_y)
            extrude_atlas_padding(page_pixels, page_width, page_height, padded_x, padded_y, int(item.source.width), int(item.source.height), half_padding)

            packed_bounds := Rectangle {
                x      = f32(padded_x),
                y      = f32(padded_y),
                width  = item.source.width,
                height = item.source.height,
            }

            switch target in item.target {
            case Atlas_Direct_Target:
                if target.out_bounds != nil {
                    target.out_bounds^ = packed_bounds
                    if target.out_bounds == &_atlas_manager.shapes_rect {
                        shapes_packed_this_pass = true
                    }
                }

                if target.out_page != nil {
                    target.out_page^ = actual_page
                }

            case Atlas_Batch_Target:
                for bounds in target.frames {
                    if bounds != nil {
                        bounds.x += f32(padded_x)
                        bounds.y += f32(padded_y)
                    }
                }

                for page in target.pages {
                    if page != nil {
                        page^ = actual_page
                    }
                }
            }
        }

        raylib_page_image := rl.Image {
            data    = raw_data(page_pixels),
            width   = i32(page_width),
            height  = i32(page_height),
            mipmaps = 1,
            format  = .UNCOMPRESSED_R8G8B8A8,
        }

        baked_texture := rl.LoadTextureFromImage(raylib_page_image)
        raylib_filter: rl.TextureFilter = (_atlas_manager.filter == .Point) ? .POINT : .BILINEAR
        rl.SetTextureFilter(baked_texture, raylib_filter)

        append(&_atlas_manager.pages, baked_texture)

        texture_filter: Texture_Filter = (_atlas_manager.filter == .Point) ? .Point : .Bilinear
        page_resource_id := buffer_format_string(&identifier_buffer, ENGINE_NAMESPACE + ":atlas_page_%d", actual_page)
        page_handle := texture_register_external(page_resource_id, baked_texture, texture_filter, .Clamp, owns_texture = false)
        append(&_atlas_manager.page_handles, page_handle)
    }

    if shapes_packed_this_pass {
        _atlas_manager.shapes_rect = Rectangle {
            x      = _atlas_manager.shapes_rect.x + SHAPES_PIXEL_INSET,
            y      = _atlas_manager.shapes_rect.y + SHAPES_PIXEL_INSET,
            width  = _atlas_manager.shapes_rect.width - (SHAPES_PIXEL_INSET * 2),
            height = _atlas_manager.shapes_rect.height - (SHAPES_PIXEL_INSET * 2),
        }
    }
}

@(private = "file")
atlas_clear_staging :: proc() {
    for _, image in _atlas_manager.staging_images {
        delete(image.pixels, _atlas_manager.allocator)
    }

    for _, &batch in _atlas_manager.staging_batches {
        delete(batch.frames)
        delete(batch.pages)
    }

    clear(&_atlas_manager.staging_images)
    clear(&_atlas_manager.staging_batches)
    clear(&_atlas_manager.staging_items)
}

@(private = "file")
atlas_free_staging :: proc() {
    atlas_clear_staging()

    delete(_atlas_manager.staging_images)
    delete(_atlas_manager.staging_batches)
    delete(_atlas_manager.staging_items)

    _atlas_manager.staging_images = nil
    _atlas_manager.staging_batches = nil
    _atlas_manager.staging_items = nil
}

@(private = "file")
fast_blit_pixels :: #force_inline proc(destination: []u8, destination_width: int, source: []u8, source_width: int, source_rectangle: Rectangle, destination_x, destination_y: int) {
    source_x := int(source_rectangle.x)
    source_y := int(source_rectangle.y)
    width := int(source_rectangle.width)
    height := int(source_rectangle.height)

    source_height := (source_width > 0) ? (len(source) / (source_width * 4)) : 0

    if source_x < 0 {
        width += source_x
        source_x = 0
    }

    if source_y < 0 {
        height += source_y
        source_y = 0
    }

    if source_x + width > source_width {
        width = max(0, source_width - source_x)
    }

    if source_y + height > source_height {
        height = max(0, source_height - source_y)
    }

    if width <= 0 || height <= 0 {
        return
    }

    destination_stride := destination_width * 4
    source_stride := source_width * 4
    row_bytes := width * 4

    for row in 0 ..< height {
        source_offset := (source_y + row) * source_stride + source_x * 4
        destination_offset := (destination_y + row) * destination_stride + destination_x * 4

        if source_offset + row_bytes <= len(source) && destination_offset + row_bytes <= len(destination) {
            copy(destination[destination_offset:][:row_bytes], source[source_offset:][:row_bytes])
        }
    }
}

@(private = "file")
atlas_unstage_image :: proc(image_hash: Resource_Hash) {
    if batch, exists := &_atlas_manager.staging_batches[image_hash]; exists {
        delete(batch.frames)
        delete(batch.pages)
        delete_key(&_atlas_manager.staging_batches, image_hash)
    }

    #reverse for &item, index in _atlas_manager.staging_items {
        if item.image_hash == image_hash {
            ordered_remove(&_atlas_manager.staging_items, index)
        }
    }
}
