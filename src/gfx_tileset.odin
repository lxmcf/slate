package slate

import "core:encoding/json"
import "core:math"
_ :: math

import "log"

// =============================================================================
// Types & Handles
// =============================================================================

@(private)
Tile :: struct {
    bounds:   Rectangle,
    page:     int,
    is_empty: bool,
}

@(private)
Tileset :: struct {
    tile_width:  int,
    tile_height: int,
    columns:     int,
    rows:        int,
    tile_count:  int,
    tiles:       []Tile,
    is_sliced:   bool,
}

Tileset_Handle :: Handle(Tileset)

// =============================================================================
// State
// =============================================================================

@(private = "file")
_tileset_manager: struct {
    is_initialised: bool,
    registry:       Registry(Tileset),
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
TILESET_SUBSYSTEM :: Subsystem {
    label      = "Tilesets",
    init       = tilesets_init,
    register   = tilesets_register,
    fixed_step = nil,
    step       = nil,
    shutdown   = tilesets_shutdown,
}

@(private = "file")
tilesets_init :: proc() -> bool {
    if _tileset_manager.is_initialised {
        return true
    }

    registry_init(&_tileset_manager.registry, tileset_destroy)
    _tileset_manager.is_initialised = true

    return true
}

@(private = "file")
tilesets_register :: proc() {
    register_asset_loader("tilesets", DEFAULT_JSON_PIPELINE_FORMAT, tileset_loader, "Tilesets")
}

@(private = "file")
tilesets_shutdown :: proc() {
    if !_tileset_manager.is_initialised {
        return
    }

    registry_destroy(&_tileset_manager.registry)

    _tileset_manager.is_initialised = false
}

@(private = "file")
tileset_destroy :: proc(tileset: ^Tileset) {
    if len(tileset.tiles) > 0 {
        delete(tileset.tiles)
        tileset.tiles = nil
    }
}

// =============================================================================
// Public Handle Retrieval & Inspection
// =============================================================================

get_tileset_handle :: #force_inline proc(resource_id: string) -> (Tileset_Handle, bool) #optional_ok {
    return registry_get_handle(&_tileset_manager.registry, resource_id)
}

tileset_is_valid :: #force_inline proc(handle: Tileset_Handle) -> bool {
    _, exists := registry_get(&_tileset_manager.registry, handle)
    return exists
}

tileset_get_tile_size :: proc(handle: Tileset_Handle) -> Vector2 {
    if tileset, exists := registry_get(&_tileset_manager.registry, handle); exists {
        return Vector2{f32(tileset.tile_width), f32(tileset.tile_height)}
    }

    return Vector2{0.0, 0.0}
}

tileset_get_dimensions :: proc(handle: Tileset_Handle) -> (columns: int, rows: int) {
    if tileset, exists := registry_get(&_tileset_manager.registry, handle); exists {
        return tileset.columns, tileset.rows
    }

    return 0, 0
}

tileset_get_tile_count :: proc(handle: Tileset_Handle) -> int {
    if tileset, exists := registry_get(&_tileset_manager.registry, handle); exists {
        return tileset.tile_count
    }

    return 0
}

tileset_is_tile_empty :: proc(handle: Tileset_Handle, tile_index: int) -> bool {
    if tileset, exists := registry_get(&_tileset_manager.registry, handle); exists {
        if tile_index >= 0 && tile_index < len(tileset.tiles) {
            return tileset.tiles[tile_index].is_empty
        }
    }

    return true
}

// =============================================================================
// Coordinate & Index Conversions
// =============================================================================

tileset_coordinate_to_index :: proc(handle: Tileset_Handle, column, row: int) -> int {
    if tileset, exists := registry_get(&_tileset_manager.registry, handle); exists {
        if column < 0 || column >= tileset.columns || row < 0 || row >= tileset.rows {
            return -1
        }

        return row * tileset.columns + column
    }

    return -1
}

tileset_index_to_coordinate :: proc(handle: Tileset_Handle, tile_index: int) -> (column: int, row: int) {
    if tileset, exists := registry_get(&_tileset_manager.registry, handle); exists {
        if tile_index >= 0 && tile_index < tileset.tile_count && tileset.columns > 0 {
            return tile_index % tileset.columns, tile_index / tileset.columns
        }
    }

    return -1, -1
}

// =============================================================================
// Unregistration
// =============================================================================

unregister_tileset_by_handle :: proc(handle: Tileset_Handle) -> bool {
    if !_tileset_manager.is_initialised {
        return false
    }

    return registry_remove(&_tileset_manager.registry, handle)
}

unregister_tileset_by_resource_id :: proc(resource_id: string) -> bool {
    if !_tileset_manager.is_initialised {
        return false
    }

    return registry_remove(&_tileset_manager.registry, resource_hash(resource_id))
}

unregister_tileset :: proc {
    unregister_tileset_by_handle,
    unregister_tileset_by_resource_id,
}

// =============================================================================
// Public Drawing — Single Tile
// =============================================================================

draw_tile_by_index :: proc(handle: Tileset_Handle, tile_index: int, position: Vector2, scale: Vector2 = {1.0, 1.0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if tileset, exists := registry_get(&_tileset_manager.registry, handle); exists {
        draw_tile_impl(tileset, tile_index, position, scale, rotation, tint)
    } else {
        log.errorf("Handle %v is invalid or stale", handle)
    }
}

draw_tile_coordinate :: proc(handle: Tileset_Handle, column, row: int, position: Vector2, scale: Vector2 = {1.0, 1.0}, rotation: f32 = 0.0, tint: Colour = WHITE) {
    if tileset, exists := registry_get(&_tileset_manager.registry, handle); exists {
        if column >= 0 && column < tileset.columns && row >= 0 && row < tileset.rows {
            tile_index := row * tileset.columns + column
            draw_tile_impl(tileset, tile_index, position, scale, rotation, tint)
        }
    } else {
        log.errorf("Handle %v is invalid or stale", handle)
    }
}

draw_tile :: proc {
    draw_tile_by_index,
    draw_tile_coordinate,
}

// =============================================================================
// Public Drawing — Grid Maps
// =============================================================================

draw_tile_grid :: proc(handle: Tileset_Handle, grid: ^Grid($T), position: Vector2 = {0.0, 0.0}, scale: Vector2 = {1.0, 1.0}, tint: Colour = WHITE, empty_tile: int = -1) {
    tileset, exists := registry_get(&_tileset_manager.registry, handle)
    if !exists {
        log.errorf("Handle %v is invalid or stale", handle)
        return
    }

    if grid == nil || grid.width <= 0 || grid.height <= 0 || len(grid.data) == 0 {
        return
    }

    scaled_tile_width := f32(tileset.tile_width) * scale.x
    scaled_tile_height := f32(tileset.tile_height) * scale.y

    if scaled_tile_width <= 0.0 || scaled_tile_height <= 0.0 {
        return
    }

    viewport: Rectangle
    if view_is_rendering() {
        viewport = view_get_viewport_bounds()
    }

    if viewport.width <= 0.0 || viewport.height <= 0.0 {
        if canvas_is_rendering() {
            virtual_width, virtual_height := canvas_get_dimensions()
            viewport = Rectangle{0.0, 0.0, f32(virtual_width), f32(virtual_height)}
        } else {
            window_width, window_height := get_window_size()
            viewport = Rectangle{0.0, 0.0, window_width, window_height}
        }
    }

    relative_left := viewport.x - position.x
    relative_top := viewport.y - position.y
    relative_right := relative_left + viewport.width
    relative_bottom := relative_top + viewport.height

    start_column := max(0, int(math.floor(relative_left / scaled_tile_width)))
    end_column := min(grid.width, int(math.ceil(relative_right / scaled_tile_width)) + 1)
    start_row := max(0, int(math.floor(relative_top / scaled_tile_height)))
    end_row := min(grid.height, int(math.ceil(relative_bottom / scaled_tile_height)) + 1)

    if start_column >= end_column || start_row >= end_row {
        return
    }

    total_elements := len(grid.data)

    for row in start_row ..< end_row {
        row_offset := row * grid.width
        tile_y := position.y + f32(row) * scaled_tile_height

        for column in start_column ..< end_column {
            element_index := row_offset + column
            if element_index >= total_elements {
                continue
            }

            tile_identifier := int(grid.data[element_index])
            if tile_identifier == empty_tile || tile_identifier < 0 || tile_identifier >= len(tileset.tiles) {
                continue
            }

            tile := &tileset.tiles[tile_identifier]
            if tile.is_empty || tile.bounds.width <= 0.0 || tile.bounds.height <= 0.0 {
                continue
            }

            tile_x := position.x + f32(column) * scaled_tile_width

            destination := Rectangle {
                x      = tile_x,
                y      = tile_y,
                width  = tile.bounds.width * scale.x,
                height = tile.bounds.height * scale.y,
            }

            atlas_draw_quad(tile.page, tile.bounds, destination, {0.0, 0.0}, 0.0, tint)
        }
    }
}

// =============================================================================
// Pipeline Asset Loader
// =============================================================================

@(private = "file")
tileset_loader :: proc(files: []VFS_File) {
    Tileset_JSON :: struct {
        file:        string,
        name:        Maybe(string),
        tile_width:  int,
        tile_height: int,
        columns:     Maybe(int),
        rows:        Maybe(int),
        spacing:     Maybe(int),
        spacing_x:   Maybe(int),
        spacing_y:   Maybe(int),
        margin:      Maybe(int),
        margin_x:    Maybe(int),
        margin_y:    Maybe(int),
        slice:       bool,
    }

    Staged_Tileset_Entry :: struct {
        handle:     Tileset_Handle,
        image_hash: Resource_Hash,
        slice:      bool,
    }

    staged_tilesets := make(map[Resource_Hash]Staged_Tileset_Entry, len(files), context.temp_allocator)
    staged_order := make([dynamic]Resource_Hash, 0, len(files), context.temp_allocator)
    scratch_buffer: [512]u8

    // Pass 1: Load and register tilesets, deduplicating overrides before staging into atlas
    for file in files {
        raw_bytes, read_success := vfs_read_bytes(file, context.temp_allocator)
        if !read_success {
            log.errorf("Failed to read file '%s'", vfs_file_identifier(file))
            continue
        }

        data: Tileset_JSON
        if unmarshal_error := json.unmarshal(raw_bytes, &data, allocator = context.temp_allocator); unmarshal_error != nil {
            log.errorf("Failed to parse JSON for '%s': %v", vfs_file_identifier(file), unmarshal_error)
            continue
        }

        if data.tile_width <= 0 || data.tile_height <= 0 {
            log.errorf("Invalid tile dimensions (%dx%d) in '%s'", data.tile_width, data.tile_height, vfs_file_identifier(file))
            continue
        }

        if len(data.file) == 0 {
            log.errorf("Tileset definition '%s' must specify a 'file'", vfs_file_identifier(file))
            continue
        }

        image_resource_id, image_found := vfs_resolve_asset_file_id(file, data.file, &scratch_buffer, .Assets)
        if !image_found {
            log.errorf("Image '%s' not found for tileset '%s'", image_resource_id, vfs_file_identifier(file))
            continue
        }

        image_size, image_hash, image_loaded := atlas_load_image(image_resource_id)
        if !image_loaded {
            log.errorf("Failed to load image '%s' for tileset '%s'", image_resource_id, vfs_file_identifier(file))
            continue
        }

        spacing_horizontal := data.spacing_x.? or_else (data.spacing.? or_else 0)
        spacing_vertical := data.spacing_y.? or_else (data.spacing.? or_else 0)
        margin_horizontal := data.margin_x.? or_else (data.margin.? or_else 0)
        margin_vertical := data.margin_y.? or_else (data.margin.? or_else 0)

        step_x := data.tile_width + spacing_horizontal
        step_y := data.tile_height + spacing_vertical

        computed_columns := step_x > 0 ? (int(image_size.x) - (margin_horizontal * 2) + spacing_horizontal) / step_x : 1
        computed_rows := step_y > 0 ? (int(image_size.y) - (margin_vertical * 2) + spacing_vertical) / step_y : 1

        columns := max(data.columns.? or_else computed_columns, 1)
        rows := max(data.rows.? or_else computed_rows, 1)
        total_tiles := columns * rows

        tiles := make([]Tile, total_tiles)

        for row in 0 ..< rows {
            for column in 0 ..< columns {
                tile_index := row * columns + column
                source_x := f32(margin_horizontal + column * step_x)
                source_y := f32(margin_vertical + row * step_y)

                tiles[tile_index] = Tile {
                    bounds = Rectangle{x = source_x, y = source_y, width = f32(data.tile_width), height = f32(data.tile_height)},
                    page = 0,
                    is_empty = false,
                }
            }
        }

        tileset := Tileset {
            tile_width  = data.tile_width,
            tile_height = data.tile_height,
            columns     = columns,
            rows        = rows,
            tile_count  = total_tiles,
            tiles       = tiles,
            is_sliced   = data.slice,
        }

        tileset_identifier := vfs_build_asset_id(file, data.name, &scratch_buffer)
        tileset_hash := register_resource_id(tileset_identifier)
        handle := registry_register(&_tileset_manager.registry, tileset_hash, tileset)

        if tileset_hash not_in staged_tilesets {
            append(&staged_order, tileset_hash)
        }

        staged_tilesets[tileset_hash] = Staged_Tileset_Entry {
            handle     = handle,
            image_hash = image_hash,
            slice      = data.slice,
        }
    }

    // Pass 2: Stage winning tilesets into atlas directly
    for tileset_hash in staged_order {
        entry := staged_tilesets[tileset_hash]
        stored_tileset, get_success := registry_get(&_tileset_manager.registry, entry.handle)
        if !get_success || stored_tileset == nil {
            continue
        }

        if entry.slice {
            for &tile in stored_tileset.tiles {
                atlas_stage_rect(entry.image_hash, tile.bounds, &tile.bounds, &tile.page)
            }
        } else {
            for &tile in stored_tileset.tiles {
                atlas_stage_batch_frame(entry.image_hash, &tile.bounds, &tile.page)
            }
        }
    }
}

// =============================================================================
// Private Implementation Helpers
// =============================================================================

@(private = "file")
draw_tile_impl :: #force_inline proc(tileset: ^Tileset, tile_index: int, position: Vector2, scale: Vector2, rotation: f32, tint: Colour) {
    if tileset == nil || tile_index < 0 || tile_index >= len(tileset.tiles) {
        return
    }

    tile := &tileset.tiles[tile_index]
    if tile.is_empty || tile.bounds.width <= 0.0 || tile.bounds.height <= 0.0 {
        return
    }

    destination := Rectangle {
        x      = position.x,
        y      = position.y,
        width  = tile.bounds.width * scale.x,
        height = tile.bounds.height * scale.y,
    }

    atlas_draw_quad(tile.page, tile.bounds, destination, {0.0, 0.0}, rotation, tint)
}
