package slate

import "core:math"
import "core:math/linalg"

// =============================================================================
// Types
// =============================================================================

Ray :: struct {
    position:  Vector3,
    direction: Vector3,
}

Ray_Collision :: struct {
    hit:      bool,
    distance: f32,
    point:    Vector3,
    normal:   Vector3,
}

Collision_Manifold_2D :: struct {
    hit:         bool,
    normal:      Vector2,
    penetration: f32,
}

Bounding_Box :: struct {
    minimum: Vector3,
    maximum: Vector3,
}

Frustum :: struct {
    planes: [6]Vector4, // Normal (xyz) + distance (w); inward-pointing normal
}

// =============================================================================
// General Ray Helpers
// =============================================================================

ray_2d :: #force_inline proc(position: Vector2, direction: Vector2) -> Ray {
    return Ray{position = {position.x, position.y, 0.0}, direction = {direction.x, direction.y, 0.0}}
}

// =============================================================================
// 2D Shape Overlap Checks
// =============================================================================

check_collision_rectangles :: #force_inline proc(rectangle_a, rectangle_b: Rectangle) -> bool {
    return rectangle_a.x < rectangle_b.x + rectangle_b.width && rectangle_a.x + rectangle_a.width > rectangle_b.x && rectangle_a.y < rectangle_b.y + rectangle_b.height && rectangle_a.y + rectangle_a.height > rectangle_b.y
}

check_collision_circles :: #force_inline proc(centre_a: Vector2, radius_a: f32, centre_b: Vector2, radius_b: f32) -> bool {
    distance_vector := centre_a - centre_b
    radius_sum := radius_a + radius_b

    return linalg.vector_length2(distance_vector) <= (radius_sum * radius_sum)
}

check_collision_circle_rectangle :: #force_inline proc(centre: Vector2, radius: f32, rectangle: Rectangle) -> bool {
    closest_x := clamp(centre.x, rectangle.x, rectangle.x + rectangle.width)
    closest_y := clamp(centre.y, rectangle.y, rectangle.y + rectangle.height)

    distance_vector := centre - Vector2{closest_x, closest_y}

    return linalg.vector_length2(distance_vector) <= (radius * radius)
}

check_collision_rectangle_circle :: #force_inline proc(rectangle: Rectangle, centre: Vector2, radius: f32) -> bool {
    return check_collision_circle_rectangle(centre, radius, rectangle)
}

check_collision_2d :: proc {
    check_collision_rectangles,
    check_collision_circles,
    check_collision_circle_rectangle,
    check_collision_rectangle_circle,
}

// =============================================================================
// Point-In-Shape Checks
// =============================================================================

check_point_in_rectangle :: #force_inline proc(point: Vector2, rectangle: Rectangle) -> bool {
    return point.x >= rectangle.x && point.x <= rectangle.x + rectangle.width && point.y >= rectangle.y && point.y <= rectangle.y + rectangle.height
}

check_point_in_circle :: #force_inline proc(point: Vector2, centre: Vector2, radius: f32) -> bool {
    distance_vector := point - centre
    return linalg.vector_length2(distance_vector) <= (radius * radius)
}

check_point_in_triangle :: proc(point: Vector2, vertex_a, vertex_b, vertex_c: Vector2) -> bool {
    cross_product :: #force_inline proc(point_a, point_b, point_c: Vector2) -> f32 {
        return (point_a.x - point_c.x) * (point_b.y - point_c.y) - (point_b.x - point_c.x) * (point_a.y - point_c.y)
    }

    determinant_1 := cross_product(point, vertex_a, vertex_b)
    determinant_2 := cross_product(point, vertex_b, vertex_c)
    determinant_3 := cross_product(point, vertex_c, vertex_a)

    has_negative := (determinant_1 < 0.0) || (determinant_2 < 0.0) || (determinant_3 < 0.0)
    has_positive := (determinant_1 > 0.0) || (determinant_2 > 0.0) || (determinant_3 > 0.0)

    return !(has_negative && has_positive)
}

check_point_in_polygon :: proc(point: Vector2, polygon_points: []Vector2) -> bool {
    point_count := len(polygon_points)
    if point_count < 3 {
        return false
    }

    is_inside := false
    previous_index := point_count - 1

    for current_index in 0 ..< point_count {
        vertex_current := polygon_points[current_index]
        vertex_previous := polygon_points[previous_index]

        if (vertex_current.y > point.y) != (vertex_previous.y > point.y) {
            intersection_x := (vertex_previous.x - vertex_current.x) * (point.y - vertex_current.y) / (vertex_previous.y - vertex_current.y) + vertex_current.x

            if point.x < intersection_x {
                is_inside = !is_inside
            }
        }

        previous_index = current_index
    }

    return is_inside
}

check_point_collision :: proc {
    check_point_in_rectangle,
    check_point_in_circle,
    check_point_in_triangle,
    check_point_in_polygon,
}

// =============================================================================
// Line Segment Intersections
// =============================================================================

check_collision_lines :: proc(start_a, end_a, start_b, end_b: Vector2) -> (intersection_point: Vector2, hit: bool) {
    direction_a := end_a - start_a
    direction_b := end_b - start_b

    determinant := direction_a.x * direction_b.y - direction_a.y * direction_b.x
    if math.abs(determinant) < 1e-7 {
        return {0.0, 0.0}, false
    }

    difference := start_b - start_a
    parameter_t := (difference.x * direction_b.y - difference.y * direction_b.x) / determinant
    parameter_u := (difference.x * direction_a.y - difference.y * direction_a.x) / determinant

    if parameter_t >= 0.0 && parameter_t <= 1.0 && parameter_u >= 0.0 && parameter_u <= 1.0 {
        intersection_point = start_a + direction_a * parameter_t
        return intersection_point, true
    }

    return {0.0, 0.0}, false
}

// =============================================================================
// Overlap Area & Resolution
// =============================================================================

get_collision_rectangle :: #force_inline proc(rectangle_a, rectangle_b: Rectangle) -> Rectangle {
    left := max(rectangle_a.x, rectangle_b.x)
    right := min(rectangle_a.x + rectangle_a.width, rectangle_b.x + rectangle_b.width)
    top := max(rectangle_a.y, rectangle_b.y)
    bottom := min(rectangle_a.y + rectangle_a.height, rectangle_b.y + rectangle_b.height)

    if left < right && top < bottom {
        return {left, top, right - left, bottom - top}
    }

    return {}
}

get_collision_manifold_rectangles :: proc(dynamic_rectangle, static_rectangle: Rectangle) -> Collision_Manifold_2D {
    overlap := get_collision_rectangle(dynamic_rectangle, static_rectangle)
    if overlap.width <= 0.0 || overlap.height <= 0.0 {
        return {}
    }

    centre_dynamic := Vector2{dynamic_rectangle.x + dynamic_rectangle.width * 0.5, dynamic_rectangle.y + dynamic_rectangle.height * 0.5}
    centre_static := Vector2{static_rectangle.x + static_rectangle.width * 0.5, static_rectangle.y + static_rectangle.height * 0.5}

    manifold := Collision_Manifold_2D {
        hit = true,
    }

    if overlap.width < overlap.height {
        manifold.penetration = overlap.width
        manifold.normal = {centre_dynamic.x < centre_static.x ? -1.0 : 1.0, 0.0}
    } else {
        manifold.penetration = overlap.height
        manifold.normal = {0.0, centre_dynamic.y < centre_static.y ? -1.0 : 1.0}
    }

    return manifold
}

resolve_collision_rectangles :: proc(dynamic_rectangle: ^Rectangle, static_rectangle: Rectangle) -> (normal: Vector2, resolved: bool) {
    manifold := get_collision_manifold_rectangles(dynamic_rectangle^, static_rectangle)
    if !manifold.hit {
        return {0.0, 0.0}, false
    }

    dynamic_rectangle.x += manifold.normal.x * manifold.penetration
    dynamic_rectangle.y += manifold.normal.y * manifold.penetration

    return manifold.normal, true
}

// =============================================================================
// 2D Raycasting
// =============================================================================

raycast_rectangle :: proc(ray: Ray, rectangle: Rectangle, maximum_distance: f32 = 10000.0) -> (collision: Ray_Collision, hit: bool) {
    EPSILON_DIRECTION :: 1e-7
    LARGE_VALUE :: 1e7

    ray_position_2d := ray.position.xy
    ray_direction_2d := ray.direction.xy

    inverse_direction_x := 1.0 / ray_direction_2d.x if math.abs(ray_direction_2d.x) > EPSILON_DIRECTION else (ray_direction_2d.x < 0.0 ? -LARGE_VALUE : LARGE_VALUE)
    inverse_direction_y := 1.0 / ray_direction_2d.y if math.abs(ray_direction_2d.y) > EPSILON_DIRECTION else (ray_direction_2d.y < 0.0 ? -LARGE_VALUE : LARGE_VALUE)

    distance_x1 := (rectangle.x - ray_position_2d.x) * inverse_direction_x
    distance_x2 := (rectangle.x + rectangle.width - ray_position_2d.x) * inverse_direction_x
    distance_y1 := (rectangle.y - ray_position_2d.y) * inverse_direction_y
    distance_y2 := (rectangle.y + rectangle.height - ray_position_2d.y) * inverse_direction_y

    near_distance_x := min(distance_x1, distance_x2)
    far_distance_x := max(distance_x1, distance_x2)
    near_distance_y := min(distance_y1, distance_y2)
    far_distance_y := max(distance_y1, distance_y2)

    entry_distance := max(near_distance_x, near_distance_y)
    exit_distance := min(far_distance_x, far_distance_y)

    if entry_distance > exit_distance || exit_distance < 0.0 || entry_distance > maximum_distance {
        return {}, false
    }

    hit_distance: f32
    hit_point: Vector2
    hit_normal: Vector2

    if entry_distance < 0.0 {
        hit_distance = 0.0
        hit_point = ray_position_2d
        direction_length := linalg.length(ray_direction_2d)
        hit_normal = direction_length > EPSILON_DIRECTION ? -linalg.normalize(ray_direction_2d) : Vector2{0.0, -1.0}
    } else {
        hit_distance = entry_distance
        hit_point = ray_position_2d + ray_direction_2d * hit_distance

        if near_distance_x > near_distance_y {
            hit_normal = Vector2{ray_direction_2d.x > 0.0 ? -1.0 : 1.0, 0.0}
        } else {
            hit_normal = Vector2{0.0, ray_direction_2d.y > 0.0 ? -1.0 : 1.0}
        }
    }

    return Ray_Collision{hit = true, distance = hit_distance, point = {hit_point.x, hit_point.y, 0.0}, normal = {hit_normal.x, hit_normal.y, 0.0}}, true
}

raycast_circle :: proc(ray: Ray, centre: Vector2, radius: f32, maximum_distance: f32 = 10000.0) -> (collision: Ray_Collision, hit: bool) {
    return raycast_sphere(ray_2d(ray.position.xy, ray.direction.xy), Vector3{centre.x, centre.y, 0.0}, radius, maximum_distance)
}

raycast_line_segment :: proc(ray: Ray, line_start, line_end: Vector2, maximum_distance: f32 = 10000.0) -> (collision: Ray_Collision, hit: bool) {
    ray_position_2d := ray.position.xy
    ray_direction_2d := ray.direction.xy
    line_direction := line_end - line_start

    determinant := ray_direction_2d.x * line_direction.y - ray_direction_2d.y * line_direction.x
    if math.abs(determinant) < 1e-7 {
        return {}, false
    }

    origin_difference := line_start - ray_position_2d
    parameter_t := (origin_difference.x * line_direction.y - origin_difference.y * line_direction.x) / determinant
    parameter_u := (origin_difference.x * ray_direction_2d.y - origin_difference.y * ray_direction_2d.x) / determinant

    if parameter_t >= 0.0 && parameter_t <= maximum_distance && parameter_u >= 0.0 && parameter_u <= 1.0 {
        hit_point := ray_position_2d + ray_direction_2d * parameter_t
        normal := Vector2{-line_direction.y, line_direction.x}
        normalised_normal := linalg.normalize(normal)

        if linalg.dot(normalised_normal, ray_direction_2d) > 0.0 {
            normalised_normal = -normalised_normal
        }

        return Ray_Collision{hit = true, distance = parameter_t, point = {hit_point.x, hit_point.y, 0.0}, normal = {normalised_normal.x, normalised_normal.y, 0.0}}, true
    }

    return {}, false
}

// =============================================================================
// Grid Collision Queries
// =============================================================================

grid_get_overlapping_cells :: proc(bounds: Rectangle, cell_width, cell_height: int) -> (start_column, start_row, end_column, end_row: int) {
    if cell_width <= 0 || cell_height <= 0 {
        return 0, 0, 0, 0
    }

    cell_width_float := f32(cell_width)
    cell_height_float := f32(cell_height)

    start_column = int(math.floor(bounds.x / cell_width_float))
    start_row = int(math.floor(bounds.y / cell_height_float))
    end_column = int(math.floor((bounds.x + bounds.width) / cell_width_float))
    end_row = int(math.floor((bounds.y + bounds.height) / cell_height_float))

    return start_column, start_row, end_column, end_row
}

@(private = "file")
grid_get_clamped_cell_range :: #force_inline proc(grid: ^Grid($T), bounds: Rectangle, cell_width, cell_height: int) -> (start_column, start_row, end_column, end_row: int, overlaps: bool) {
    start_column, start_row, end_column, end_row = grid_get_overlapping_cells(bounds, cell_width, cell_height)
    if end_column < 0 || start_column >= grid.width || end_row < 0 || start_row >= grid.height {
        return 0, 0, 0, 0, false
    }

    return clamp(start_column, 0, grid.width - 1), clamp(start_row, 0, grid.height - 1), clamp(end_column, 0, grid.width - 1), clamp(end_row, 0, grid.height - 1), true
}

grid_check_collision :: proc(grid: ^Grid($T), bounds: Rectangle, cell_width, cell_height: int, is_solid: proc(tile: T) -> bool) -> bool {
    if grid == nil || is_solid == nil || grid.width <= 0 || grid.height <= 0 || cell_width <= 0 || cell_height <= 0 {
        return false
    }

    start_column, start_row, end_column, end_row, overlaps := grid_get_clamped_cell_range(grid, bounds, cell_width, cell_height)
    if !overlaps {
        return false
    }

    tile_width_float := f32(cell_width)
    tile_height_float := f32(cell_height)

    for row in start_row ..= end_row {
        for column in start_column ..= end_column {
            if is_grid_cell_solid(grid, column, row, is_solid) {
                tile_rectangle := Rectangle{f32(column) * tile_width_float, f32(row) * tile_height_float, tile_width_float, tile_height_float}

                if check_collision_rectangles(bounds, tile_rectangle) {
                    return true
                }
            }
        }
    }

    return false
}

@(private = "file")
is_grid_cell_solid :: #force_inline proc(grid: ^Grid($T), column, row: int, is_solid: proc(tile: T) -> bool) -> bool {
    if tile_pointer, found := grid_get(grid, column, row); found {
        return is_solid(tile_pointer^)
    }

    return false
}

grid_resolve_box :: proc(grid: ^Grid($T), bounds: ^Rectangle, cell_width, cell_height: int, is_solid: proc(tile: T) -> bool) -> bool {
    if grid == nil || bounds == nil || is_solid == nil || grid.width <= 0 || grid.height <= 0 || cell_width <= 0 || cell_height <= 0 {
        return false
    }

    tile_width_float := f32(cell_width)
    tile_height_float := f32(cell_height)
    has_collided := false

    // Pass 1: Resolve Horizontal (X) Axis, skipping internal tile edges
    start_column, start_row, end_column, end_row, overlaps := grid_get_clamped_cell_range(grid, bounds^, cell_width, cell_height)
    if !overlaps {
        return false
    }

    for row in start_row ..= end_row {
        for column in start_column ..= end_column {
            if !is_grid_cell_solid(grid, column, row, is_solid) {
                continue
            }

            tile_rectangle := Rectangle{f32(column) * tile_width_float, f32(row) * tile_height_float, tile_width_float, tile_height_float}
            overlap := get_collision_rectangle(bounds^, tile_rectangle)

            if overlap.width > 0.0 && overlap.height > 0.0 && overlap.width < overlap.height {
                centre_dynamic_x := bounds.x + bounds.width * 0.5
                centre_static_x := tile_rectangle.x + tile_rectangle.width * 0.5

                if centre_dynamic_x < centre_static_x {
                    if is_grid_cell_solid(grid, column - 1, row, is_solid) {
                        continue
                    }
                    bounds.x -= overlap.width
                } else {
                    if is_grid_cell_solid(grid, column + 1, row, is_solid) {
                        continue
                    }
                    bounds.x += overlap.width
                }

                has_collided = true
            }
        }
    }

    // Pass 2: Re-query and Resolve Vertical (Y) Axis, skipping internal tile edges
    start_column, start_row, end_column, end_row, overlaps = grid_get_clamped_cell_range(grid, bounds^, cell_width, cell_height)
    if !overlaps {
        return has_collided
    }

    for row in start_row ..= end_row {
        for column in start_column ..= end_column {
            if !is_grid_cell_solid(grid, column, row, is_solid) {
                continue
            }

            tile_rectangle := Rectangle{f32(column) * tile_width_float, f32(row) * tile_height_float, tile_width_float, tile_height_float}
            overlap := get_collision_rectangle(bounds^, tile_rectangle)

            if overlap.width > 0.0 && overlap.height > 0.0 {
                centre_dynamic_y := bounds.y + bounds.height * 0.5
                centre_static_y := tile_rectangle.y + tile_rectangle.height * 0.5

                if centre_dynamic_y < centre_static_y {
                    if is_grid_cell_solid(grid, column, row - 1, is_solid) {
                        continue
                    }
                    bounds.y -= overlap.height
                } else {
                    if is_grid_cell_solid(grid, column, row + 1, is_solid) {
                        continue
                    }
                    bounds.y += overlap.height
                }

                has_collided = true
            }
        }
    }

    return has_collided
}

// =============================================================================
// 3D Volume Overlap Queries
// =============================================================================

check_collision_boxes :: proc(box_a, box_b: Bounding_Box) -> bool {
    return box_a.minimum.x <= box_b.maximum.x && box_a.maximum.x >= box_b.minimum.x && box_a.minimum.y <= box_b.maximum.y && box_a.maximum.y >= box_b.minimum.y && box_a.minimum.z <= box_b.maximum.z && box_a.maximum.z >= box_b.minimum.z
}

check_collision_spheres :: proc(centre_a: Vector3, radius_a: f32, centre_b: Vector3, radius_b: f32) -> bool {
    distance_vector := centre_a - centre_b
    radius_sum := radius_a + radius_b

    return linalg.vector_length2(distance_vector) <= (radius_sum * radius_sum)
}

check_collision_box_sphere :: proc(box: Bounding_Box, centre: Vector3, radius: f32) -> bool {
    closest_x := clamp(centre.x, box.minimum.x, box.maximum.x)
    closest_y := clamp(centre.y, box.minimum.y, box.maximum.y)
    closest_z := clamp(centre.z, box.minimum.z, box.maximum.z)

    distance_vector := centre - Vector3{closest_x, closest_y, closest_z}

    return linalg.vector_length2(distance_vector) <= (radius * radius)
}

check_collision_sphere_box :: #force_inline proc(centre: Vector3, radius: f32, box: Bounding_Box) -> bool {
    return check_collision_box_sphere(box, centre, radius)
}

check_collision_frustum_point :: #force_inline proc(frustum: Frustum, point: Vector3) -> bool {
    for plane in frustum.planes {
        if linalg.dot(plane.xyz, point) + plane.w < 0.0 {
            return false
        }
    }

    return true
}

check_collision_frustum_sphere :: #force_inline proc(frustum: Frustum, centre: Vector3, radius: f32) -> bool {
    for plane in frustum.planes {
        if linalg.dot(plane.xyz, centre) + plane.w < -radius {
            return false
        }
    }

    return true
}

check_collision_frustum_box :: proc(frustum: Frustum, box: Bounding_Box) -> bool {
    for plane in frustum.planes {
        positive_vertex := Vector3 {
            plane.x >= 0.0 ? box.maximum.x : box.minimum.x,
            plane.y >= 0.0 ? box.maximum.y : box.minimum.y,
            plane.z >= 0.0 ? box.maximum.z : box.minimum.z,
        }

        if linalg.dot(plane.xyz, positive_vertex) + plane.w < 0.0 {
            return false
        }
    }

    return true
}

check_collision_3d :: proc {
    check_collision_boxes,
    check_collision_spheres,
    check_collision_box_sphere,
    check_collision_sphere_box,
    check_collision_frustum_point,
    check_collision_frustum_sphere,
    check_collision_frustum_box,
}

check_collision :: proc {
    check_collision_rectangles,
    check_collision_circles,
    check_collision_circle_rectangle,
    check_collision_rectangle_circle,
    check_collision_boxes,
    check_collision_spheres,
    check_collision_box_sphere,
    check_collision_sphere_box,
    check_collision_frustum_point,
    check_collision_frustum_sphere,
    check_collision_frustum_box,
}

get_world_bounding_box :: proc(local_box: Bounding_Box, position: Vector3, scale: Vector3 = {1.0, 1.0, 1.0}) -> Bounding_Box {
    return Bounding_Box {
        minimum = {position.x + local_box.minimum.x * scale.x, position.y + local_box.minimum.y * scale.y, position.z + local_box.minimum.z * scale.z},
        maximum = {position.x + local_box.maximum.x * scale.x, position.y + local_box.maximum.y * scale.y, position.z + local_box.maximum.z * scale.z},
    }
}

is_in_draw_distance :: #force_inline proc(object_position: Vector3, camera_position: Vector3, maximum_distance: f32) -> bool {
    delta := object_position - camera_position

    return (delta.x * delta.x + delta.y * delta.y + delta.z * delta.z) <= (maximum_distance * maximum_distance)
}

// =============================================================================
// 3D Raycasting
// =============================================================================

raycast_box :: proc(ray: Ray, box: Bounding_Box, maximum_distance: f32 = 10000.0) -> (collision: Ray_Collision, hit: bool) {
    EPSILON_DIRECTION :: 1e-7
    LARGE_VALUE :: 1e7

    inverse_direction := Vector3 {
        1.0 / ray.direction.x if math.abs(ray.direction.x) > EPSILON_DIRECTION else (ray.direction.x < 0.0 ? -LARGE_VALUE : LARGE_VALUE),
        1.0 / ray.direction.y if math.abs(ray.direction.y) > EPSILON_DIRECTION else (ray.direction.y < 0.0 ? -LARGE_VALUE : LARGE_VALUE),
        1.0 / ray.direction.z if math.abs(ray.direction.z) > EPSILON_DIRECTION else (ray.direction.z < 0.0 ? -LARGE_VALUE : LARGE_VALUE),
    }

    distance_x1 := (box.minimum.x - ray.position.x) * inverse_direction.x
    distance_x2 := (box.maximum.x - ray.position.x) * inverse_direction.x
    distance_y1 := (box.minimum.y - ray.position.y) * inverse_direction.y
    distance_y2 := (box.maximum.y - ray.position.y) * inverse_direction.y
    distance_z1 := (box.minimum.z - ray.position.z) * inverse_direction.z
    distance_z2 := (box.maximum.z - ray.position.z) * inverse_direction.z

    near_distance_x := min(distance_x1, distance_x2)
    far_distance_x := max(distance_x1, distance_x2)
    near_distance_y := min(distance_y1, distance_y2)
    far_distance_y := max(distance_y1, distance_y2)
    near_distance_z := min(distance_z1, distance_z2)
    far_distance_z := max(distance_z1, distance_z2)

    entry_distance := max(near_distance_x, max(near_distance_y, near_distance_z))
    exit_distance := min(far_distance_x, min(far_distance_y, far_distance_z))

    if entry_distance > exit_distance || exit_distance < 0.0 || entry_distance > maximum_distance {
        return {}, false
    }

    hit_distance: f32
    hit_point: Vector3
    hit_normal: Vector3

    if entry_distance < 0.0 {
        hit_distance = 0.0
        hit_point = ray.position
        direction_length := linalg.length(ray.direction)
        hit_normal = direction_length > EPSILON_DIRECTION ? -linalg.normalize(ray.direction) : Vector3{0.0, -1.0, 0.0}
    } else {
        hit_distance = entry_distance
        hit_point = ray.position + ray.direction * hit_distance

        if near_distance_x > near_distance_y && near_distance_x > near_distance_z {
            hit_normal = Vector3{ray.direction.x > 0.0 ? -1.0 : 1.0, 0.0, 0.0}
        } else if near_distance_y > near_distance_z {
            hit_normal = Vector3{0.0, ray.direction.y > 0.0 ? -1.0 : 1.0, 0.0}
        } else {
            hit_normal = Vector3{0.0, 0.0, ray.direction.z > 0.0 ? -1.0 : 1.0}
        }
    }

    return Ray_Collision{hit = true, distance = hit_distance, point = hit_point, normal = hit_normal}, true
}

raycast_sphere :: proc(ray: Ray, centre: Vector3, radius: f32, maximum_distance: f32 = 10000.0) -> (collision: Ray_Collision, hit: bool) {
    origin_to_centre := ray.position - centre
    direction_dot_direction := linalg.dot(ray.direction, ray.direction)
    if direction_dot_direction <= 1e-7 {
        return {}, false
    }

    projection := linalg.dot(origin_to_centre, ray.direction)
    hypotenuse_squared := linalg.dot(origin_to_centre, origin_to_centre) - (radius * radius)

    if hypotenuse_squared > 0.0 && projection > 0.0 {
        return {}, false
    }

    discriminant := (projection * projection) - (direction_dot_direction * hypotenuse_squared)
    if discriminant < 0.0 {
        return {}, false
    }

    entry_distance := (-projection - math.sqrt(discriminant)) / direction_dot_direction
    if entry_distance > maximum_distance {
        return {}, false
    }

    hit_distance: f32
    hit_point: Vector3
    hit_normal: Vector3

    if entry_distance < 0.0 {
        hit_distance = 0.0
        hit_point = ray.position
        hit_normal = -linalg.normalize(ray.direction)
    } else {
        hit_distance = entry_distance
        hit_point = ray.position + ray.direction * hit_distance
        normal_offset := hit_point - centre
        hit_normal = linalg.length2(normal_offset) > 1e-12 ? linalg.normalize(normal_offset) : -linalg.normalize(ray.direction)
    }

    return Ray_Collision{hit = true, distance = hit_distance, point = hit_point, normal = hit_normal}, true
}

raycast_triangle :: proc(ray: Ray, vertex_a, vertex_b, vertex_c: Vector3, maximum_distance: f32 = 10000.0) -> (collision: Ray_Collision, hit: bool) {
    EPSILON :: 1e-7

    edge_1 := vertex_b - vertex_a
    edge_2 := vertex_c - vertex_a

    cross_direction_edge_2 := linalg.cross(ray.direction, edge_2)
    determinant := linalg.dot(edge_1, cross_direction_edge_2)

    if math.abs(determinant) < EPSILON {
        return {}, false
    }

    inverse_determinant := 1.0 / determinant
    origin_to_vertex_a := ray.position - vertex_a

    barycentric_u := inverse_determinant * linalg.dot(origin_to_vertex_a, cross_direction_edge_2)
    if barycentric_u < 0.0 || barycentric_u > 1.0 {
        return {}, false
    }

    cross_origin_edge_1 := linalg.cross(origin_to_vertex_a, edge_1)
    barycentric_v := inverse_determinant * linalg.dot(ray.direction, cross_origin_edge_1)
    if barycentric_v < 0.0 || (barycentric_u + barycentric_v) > 1.0 {
        return {}, false
    }

    hit_distance := inverse_determinant * linalg.dot(edge_2, cross_origin_edge_1)
    if hit_distance < EPSILON || hit_distance > maximum_distance {
        return {}, false
    }

    hit_point := ray.position + ray.direction * hit_distance
    normal := linalg.cross(edge_1, edge_2)
    normalised_normal := linalg.normalize(normal)

    if linalg.dot(normalised_normal, ray.direction) > 0.0 {
        normalised_normal = -normalised_normal
    }

    return Ray_Collision{hit = true, distance = hit_distance, point = hit_point, normal = normalised_normal}, true
}

raycast :: proc {
    raycast_rectangle,
    raycast_circle,
    raycast_line_segment,
    raycast_box,
    raycast_sphere,
    raycast_triangle,
}
