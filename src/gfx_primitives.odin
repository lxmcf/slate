package slate

import "core:math"
import "core:math/linalg"

import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

// =============================================================================
// Constants
// =============================================================================

@(private = "file")
MAX_SCISSOR_STACK_DEPTH :: 16

@(private = "file")
MAX_BLEND_MODE_STACK_DEPTH :: 16

// =============================================================================
// Types & Enums
// =============================================================================

Blend_Mode :: enum i32 {
    Alpha             = 0,
    Additive          = 1,
    Multiplied        = 2,
    Add_Colours       = 3,
    Subtract_Colours  = 4,
    Alpha_Premultiply = 5,
    Custom            = 6,
    Custom_Separate   = 7,
}

// =============================================================================
// State
// =============================================================================

@(private = "file")
_scissor_stack: [MAX_SCISSOR_STACK_DEPTH]Rectangle

@(private = "file")
_scissor_depth: int

@(private = "file")
_blend_mode_stack: [MAX_BLEND_MODE_STACK_DEPTH]Blend_Mode

@(private = "file")
_blend_mode_depth: int

// =============================================================================
// 2D Points & Pixels
// =============================================================================

draw_pixel_vector :: #force_inline proc(position: Vector2, colour: Colour = WHITE) {
    rl.DrawPixelV(position, colour)
}

draw_pixel_coordinates :: #force_inline proc(x, y: f32, colour: Colour = WHITE) {
    rl.DrawPixel(i32(x), i32(y), colour)
}

draw_pixel :: proc {
    draw_pixel_vector,
    draw_pixel_coordinates,
}

draw_point :: #force_inline proc(position: Vector2, size: f32 = 2.0, colour: Colour = WHITE) {
    if size <= 1.0 {
        rl.DrawPixelV(position, colour)
    } else {
        half_size := size * 0.5

        rl.DrawRectangleRec(Rectangle{position.x - half_size, position.y - half_size, size, size}, colour)
    }
}

// =============================================================================
// 2D Lines & Rays
// =============================================================================

draw_line_vectors :: proc(start_position, end_position: Vector2, thickness: f32 = 1.0, colour: Colour = WHITE) {
    if thickness <= 1.0 && !is_window_high_dpi() {
        rl.DrawLineV(start_position, end_position, colour)
    } else {
        rl.DrawLineEx(start_position, end_position, thickness, colour)
    }
}

draw_line_coordinates :: proc(start_x, start_y, end_x, end_y: f32, thickness: f32 = 1.0, colour: Colour = WHITE) {
    draw_line_vectors(Vector2{start_x, start_y}, Vector2{end_x, end_y}, thickness, colour)
}

draw_line :: proc {
    draw_line_vectors,
    draw_line_coordinates,
}

draw_line_bezier :: proc(start_position, end_position: Vector2, thickness: f32 = 1.0, colour: Colour = WHITE) {
    rl.DrawLineBezier(start_position, end_position, thickness, colour)
}

draw_line_strip :: proc(points: []Vector2, colour: Colour = WHITE) {
    if len(points) < 2 {
        return
    }

    rl.DrawLineStrip(raw_data(points), i32(len(points)), colour)
}

draw_line_dashed :: proc(start_position, end_position: Vector2, dash_length: f32 = 6.0, gap_length: f32 = 4.0, thickness: f32 = 1.0, colour: Colour = WHITE) {
    delta := end_position - start_position
    distance := math.sqrt(delta.x * delta.x + delta.y * delta.y)
    if distance <= 0.001 {
        return
    }

    direction := delta / distance
    step := dash_length + gap_length
    distance_travelled: f32 = 0.0

    for distance_travelled < distance {
        segment_end_distance := min(distance_travelled + dash_length, distance)
        segment_start := start_position + direction * distance_travelled
        segment_end := start_position + direction * segment_end_distance

        draw_line(segment_start, segment_end, thickness, colour)

        distance_travelled += step
    }
}

draw_ray_2d :: proc(origin, direction: Vector2, length: f32 = 100.0, thickness: f32 = 1.0, colour: Colour = WHITE) {
    normalised_direction := linalg.normalize(direction)
    end_position := origin + normalised_direction * length

    draw_line(origin, end_position, thickness, colour)
}

draw_arrow_2d :: proc(start_position, end_position: Vector2, head_size: f32 = 8.0, thickness: f32 = 1.0, colour: Colour = WHITE) {
    draw_line(start_position, end_position, thickness, colour)

    delta := end_position - start_position
    distance := linalg.length(delta)
    if distance <= 0.001 {
        return
    }

    direction := delta / distance
    perpendicular := Vector2{-direction.y, direction.x}

    arrow_left := end_position - direction * head_size + perpendicular * (head_size * 0.5)
    arrow_right := end_position - direction * head_size - perpendicular * (head_size * 0.5)

    draw_triangle(end_position, arrow_left, arrow_right, colour)
}

// =============================================================================
// 2D Rectangles & Squares
// =============================================================================

draw_rectangle_bounds :: #force_inline proc(rectangle: Rectangle, colour: Colour = WHITE) {
    rl.DrawRectangleRec(rectangle, colour)
}

draw_rectangle_vectors :: #force_inline proc(position, size: Vector2, colour: Colour = WHITE) {
    rl.DrawRectangleRec(Rectangle{position.x, position.y, size.x, size.y}, colour)
}

draw_rectangle_coordinates :: #force_inline proc(x, y, width, height: f32, colour: Colour = WHITE) {
    rl.DrawRectangleRec(Rectangle{x, y, width, height}, colour)
}

draw_rectangle :: proc {
    draw_rectangle_bounds,
    draw_rectangle_vectors,
    draw_rectangle_coordinates,
}

draw_rectangle_outline_bounds :: proc(rectangle: Rectangle, thickness: f32 = 1.0, colour: Colour = WHITE) {
    rl.DrawRectangleLinesEx(rectangle, thickness, colour)
}

draw_rectangle_outline_vectors :: proc(position, size: Vector2, thickness: f32 = 1.0, colour: Colour = WHITE) {
    rl.DrawRectangleLinesEx(Rectangle{position.x, position.y, size.x, size.y}, thickness, colour)
}

draw_rectangle_outline_coordinates :: proc(x, y, width, height: f32, thickness: f32 = 1.0, colour: Colour = WHITE) {
    rl.DrawRectangleLinesEx(Rectangle{x, y, width, height}, thickness, colour)
}

draw_rectangle_outline :: proc {
    draw_rectangle_outline_bounds,
    draw_rectangle_outline_vectors,
    draw_rectangle_outline_coordinates,
}

draw_rectangle_rounded :: proc(rectangle: Rectangle, roundness: f32, segments: int = 16, colour: Colour = WHITE) {
    rl.DrawRectangleRounded(rectangle, clamp(roundness, 0.0, 1.0), i32(segments), colour)
}

draw_rectangle_rounded_outline :: proc(rectangle: Rectangle, roundness: f32, segments: int = 16, thickness: f32 = 1.0, colour: Colour = WHITE) {
    rl.DrawRectangleRoundedLinesEx(rectangle, clamp(roundness, 0.0, 1.0), i32(segments), thickness, colour)
}

draw_rectangle_rotated :: proc(rectangle: Rectangle, origin: Vector2 = {0.0, 0.0}, rotation: f32 = 0.0, colour: Colour = WHITE) {
    rl.DrawRectanglePro(rectangle, origin, rotation, colour)
}

draw_rectangle_gradient_vertical :: proc(rectangle: Rectangle, top_colour, bottom_colour: Colour) {
    rl.DrawRectangleGradientV(i32(rectangle.x), i32(rectangle.y), i32(rectangle.width), i32(rectangle.height), top_colour, bottom_colour)
}

draw_rectangle_gradient_horizontal :: proc(rectangle: Rectangle, left_colour, right_colour: Colour) {
    rl.DrawRectangleGradientH(i32(rectangle.x), i32(rectangle.y), i32(rectangle.width), i32(rectangle.height), left_colour, right_colour)
}

draw_square :: #force_inline proc(position: Vector2, size: f32, colour: Colour = WHITE) {
    rl.DrawRectangleRec(Rectangle{position.x, position.y, size, size}, colour)
}

draw_square_outline :: #force_inline proc(position: Vector2, size: f32, thickness: f32 = 1.0, colour: Colour = WHITE) {
    rl.DrawRectangleLinesEx(Rectangle{position.x, position.y, size, size}, thickness, colour)
}

// =============================================================================
// Circles & Ellipses
// =============================================================================

draw_circle_vector :: #force_inline proc(centre: Vector2, radius: f32, colour: Colour = WHITE) {
    rl.DrawCircleV(centre, radius, colour)
}

draw_circle_coordinates :: #force_inline proc(x, y, radius: f32, colour: Colour = WHITE) {
    rl.DrawCircleV(Vector2{x, y}, radius, colour)
}

draw_circle :: proc {
    draw_circle_vector,
    draw_circle_coordinates,
}

draw_circle_outline_vector :: proc(centre: Vector2, radius: f32, thickness: f32 = 1.0, colour: Colour = WHITE, segments: int = 0) {
    if thickness <= 1.0 && !is_window_high_dpi() {
        rl.DrawCircleLinesV(centre, radius, colour)
    } else {
        inner_radius := max(0.0, radius - thickness * 0.5)
        outer_radius := radius + thickness * 0.5
        segment_count := segments > 0 ? segments : clamp(int(radius * 0.75) + 12, 16, 48)

        rl.DrawRing(centre, inner_radius, outer_radius, 0.0, 360.0, i32(segment_count), colour)
    }
}

draw_circle_outline_coordinates :: proc(x, y, radius: f32, thickness: f32 = 1.0, colour: Colour = WHITE, segments: int = 0) {
    draw_circle_outline_vector(Vector2{x, y}, radius, thickness, colour, segments)
}

draw_circle_outline :: proc {
    draw_circle_outline_vector,
    draw_circle_outline_coordinates,
}

draw_circle_sector :: proc(centre: Vector2, radius: f32, start_angle, end_angle: f32, segments: int = 36, colour: Colour = WHITE) {
    rl.DrawCircleSector(centre, radius, start_angle, end_angle, i32(segments), colour)
}

draw_circle_sector_outline :: proc(centre: Vector2, radius: f32, start_angle, end_angle: f32, segments: int = 36, colour: Colour = WHITE) {
    rl.DrawCircleSectorLines(centre, radius, start_angle, end_angle, i32(segments), colour)
}

draw_circle_gradient :: proc(centre: Vector2, radius: f32, inner_colour, outer_colour: Colour) {
    rl.DrawCircleGradient(centre, radius, inner_colour, outer_colour)
}

draw_ellipse_vector :: proc(centre: Vector2, radius_horizontal, radius_vertical: f32, colour: Colour = WHITE) {
    rl.DrawEllipse(i32(centre.x), i32(centre.y), radius_horizontal, radius_vertical, colour)
}

draw_ellipse_coordinates :: proc(x, y, radius_horizontal, radius_vertical: f32, colour: Colour = WHITE) {
    rl.DrawEllipse(i32(x), i32(y), radius_horizontal, radius_vertical, colour)
}

draw_ellipse :: proc {
    draw_ellipse_vector,
    draw_ellipse_coordinates,
}

draw_ellipse_outline_vector :: proc(centre: Vector2, radius_horizontal, radius_vertical: f32, colour: Colour = WHITE) {
    rl.DrawEllipseLines(i32(centre.x), i32(centre.y), radius_horizontal, radius_vertical, colour)
}

draw_ellipse_outline_coordinates :: proc(x, y, radius_horizontal, radius_vertical: f32, colour: Colour = WHITE) {
    rl.DrawEllipseLines(i32(x), i32(y), radius_horizontal, radius_vertical, colour)
}

draw_ellipse_outline :: proc {
    draw_ellipse_outline_vector,
    draw_ellipse_outline_coordinates,
}

// =============================================================================
// Rings
// =============================================================================

draw_ring :: proc(centre: Vector2, inner_radius, outer_radius: f32, start_angle: f32 = 0.0, end_angle: f32 = 360.0, segments: int = 36, colour: Colour = WHITE) {
    rl.DrawRing(centre, inner_radius, outer_radius, start_angle, end_angle, i32(segments), colour)
}

draw_ring_outline :: proc(centre: Vector2, inner_radius, outer_radius: f32, start_angle: f32 = 0.0, end_angle: f32 = 360.0, segments: int = 36, colour: Colour = WHITE) {
    rl.DrawRingLines(centre, inner_radius, outer_radius, start_angle, end_angle, i32(segments), colour)
}

// =============================================================================
// Triangles
// =============================================================================

draw_triangle :: proc(vertex_a, vertex_b, vertex_c: Vector2, colour: Colour = WHITE) {
    rl.DrawTriangle(vertex_a, vertex_b, vertex_c, colour)
}

draw_triangle_outline :: proc(vertex_a, vertex_b, vertex_c: Vector2, thickness: f32 = 1.0, colour: Colour = WHITE) {
    if thickness <= 1.0 && !is_window_high_dpi() {
        rl.DrawTriangleLines(vertex_a, vertex_b, vertex_c, colour)
    } else {
        draw_line(vertex_a, vertex_b, thickness, colour)
        draw_line(vertex_b, vertex_c, thickness, colour)
        draw_line(vertex_c, vertex_a, thickness, colour)
    }
}

draw_triangle_fan :: proc(points: []Vector2, colour: Colour = WHITE) {
    if len(points) < 3 {
        return
    }

    rl.DrawTriangleFan(raw_data(points), i32(len(points)), colour)
}

draw_triangle_strip :: proc(points: []Vector2, colour: Colour = WHITE) {
    if len(points) < 3 {
        return
    }

    rl.DrawTriangleStrip(raw_data(points), i32(len(points)), colour)
}

// =============================================================================
// Polygons
// =============================================================================

draw_polygon_regular :: proc(centre: Vector2, sides: int, radius: f32, rotation: f32 = 0.0, colour: Colour = WHITE) {
    if sides < 3 {
        return
    }

    rl.DrawPoly(centre, i32(sides), radius, rotation, colour)
}

draw_polygon_regular_outline :: proc(centre: Vector2, sides: int, radius: f32, rotation: f32 = 0.0, thickness: f32 = 1.0, colour: Colour = WHITE) {
    if sides < 3 {
        return
    }

    if thickness <= 1.0 && !is_window_high_dpi() {
        rl.DrawPolyLines(centre, i32(sides), radius, rotation, colour)
    } else {
        rl.DrawPolyLinesEx(centre, i32(sides), radius, rotation, thickness, colour)
    }
}

draw_polygon :: proc(points: []Vector2, colour: Colour = WHITE) {
    if len(points) < 3 {
        return
    }

    rl.DrawTriangleFan(raw_data(points), i32(len(points)), colour)
}

draw_polygon_outline :: proc(points: []Vector2, thickness: f32 = 1.0, closed: bool = true, colour: Colour = WHITE) {
    point_count := len(points)
    if point_count < 2 {
        return
    }

    for index in 0 ..< point_count - 1 {
        draw_line(points[index], points[index + 1], thickness, colour)
    }

    if closed && point_count >= 3 {
        draw_line(points[point_count - 1], points[0], thickness, colour)
    }
}

// =============================================================================
// 3D Primitives & Wireframes
// =============================================================================

draw_point_3d :: proc(position: Vector3, colour: Colour = WHITE) {
    rl.DrawPoint3D(position, colour)
}

draw_line_3d :: proc(start_position, end_position: Vector3, colour: Colour = WHITE) {
    rl.DrawLine3D(start_position, end_position, colour)
}

draw_cube :: proc(position: Vector3, width, height, length: f32, colour: Colour = WHITE) {
    rl.DrawCube(position, width, height, length, colour)
}

draw_cube_wires :: proc(position: Vector3, width, height, length: f32, colour: Colour = WHITE) {
    rl.DrawCubeWires(position, width, height, length, colour)
}

draw_sphere :: proc(centre: Vector3, radius: f32, colour: Colour = WHITE) {
    rl.DrawSphere(centre, radius, colour)
}

draw_sphere_wires :: proc(centre: Vector3, radius: f32, rings: int = 16, slices: int = 16, colour: Colour = WHITE) {
    rl.DrawSphereWires(centre, radius, i32(rings), i32(slices), colour)
}

draw_cylinder :: proc(position: Vector3, radius_top, radius_bottom, height: f32, slices: int = 16, colour: Colour = WHITE) {
    rl.DrawCylinder(position, radius_top, radius_bottom, height, i32(slices), colour)
}

draw_cylinder_wires :: proc(position: Vector3, radius_top, radius_bottom, height: f32, slices: int = 16, colour: Colour = WHITE) {
    rl.DrawCylinderWires(position, radius_top, radius_bottom, height, i32(slices), colour)
}

draw_capsule :: proc(start_position, end_position: Vector3, radius: f32, slices: int = 16, rings: int = 8, colour: Colour = WHITE) {
    rl.DrawCapsule(start_position, end_position, radius, i32(slices), i32(rings), colour)
}

draw_capsule_wires :: proc(start_position, end_position: Vector3, radius: f32, slices: int = 16, rings: int = 8, colour: Colour = WHITE) {
    rl.DrawCapsuleWires(start_position, end_position, radius, i32(slices), i32(rings), colour)
}

draw_plane :: proc(centre: Vector3, size: Vector2, colour: Colour = WHITE) {
    rl.DrawPlane(centre, size, colour)
}

draw_grid_3d :: proc(slices: int = 10, spacing: f32 = 1.0) {
    rl.DrawGrid(i32(slices), spacing)
}

draw_ray :: proc(ray: Ray, colour: Colour = WHITE) {
    raylib_ray := rl.Ray {
        position  = ray.position,
        direction = ray.direction,
    }

    rl.DrawRay(raylib_ray, colour)
}

draw_bounding_box :: proc(box: Bounding_Box, colour: Colour = WHITE) {
    raylib_box := rl.BoundingBox {
        min = box.minimum,
        max = box.maximum,
    }

    rl.DrawBoundingBox(raylib_box, colour)
}

draw_arrow_3d :: proc(start_position, end_position: Vector3, head_size: f32 = 0.25, colour: Colour = WHITE) {
    delta := end_position - start_position
    distance := linalg.length(delta)
    if distance <= 0.001 {
        return
    }

    direction := delta / distance
    cone_length := min(head_size, distance)
    cone_base := end_position - direction * cone_length

    draw_line_3d(start_position, cone_base, colour)

    rl.DrawCylinderEx(cone_base, end_position, head_size * 0.5, 0.0, 16, colour)
}

// =============================================================================
// Debug & Visual Helpers
// =============================================================================

draw_crosshair :: proc(centre: Vector2, size: f32 = 8.0, thickness: f32 = 1.0, colour: Colour = WHITE) {
    half_size := size * 0.5

    draw_line(Vector2{centre.x - half_size, centre.y}, Vector2{centre.x + half_size, centre.y}, thickness, colour)
    draw_line(Vector2{centre.x, centre.y - half_size}, Vector2{centre.x, centre.y + half_size}, thickness, colour)
}

draw_bounds :: proc(bounds: Rectangle, thickness: f32 = 1.0, colour: Colour = RED) {
    rl.DrawRectangleLinesEx(bounds, thickness, colour)
}

// =============================================================================
// Scissor & Blend Modes (High-DPI & Canvas Aware)
// =============================================================================

@(private = "file")
apply_scissor_rectangle :: proc(rectangle: Rectangle) {
    rlgl.DrawRenderBatchActive()
    rlgl.EnableScissorTest()

    scale := Vector2{1.0, 1.0}
    target_height: f32

    if canvas_is_rendering() {
        _, virtual_height := canvas_get_dimensions()
        target_height = f32(virtual_height)
    } else {
        scale = get_window_framebuffer_scale()
        _, target_height = get_window_render_size()
    }

    x := i32(math.round(rectangle.x * scale.x))
    y := i32(math.round(rectangle.y * scale.y))
    width := i32(max(0.0, math.round(rectangle.width * scale.x)))
    height := i32(max(0.0, math.round(rectangle.height * scale.y)))

    flipped_y := i32(target_height) - (y + height)
    rlgl.Scissor(x, flipped_y, width, height)
}

begin_scissor_rectangle :: proc(rectangle: Rectangle) {
    if _scissor_depth >= MAX_SCISSOR_STACK_DEPTH {
        return
    }

    clipped_rectangle := rectangle
    if _scissor_depth > 0 {
        parent_rectangle := _scissor_stack[_scissor_depth - 1]
        clipped_rectangle = get_collision_rectangle(parent_rectangle, rectangle)
    }

    _scissor_stack[_scissor_depth] = clipped_rectangle
    _scissor_depth += 1

    apply_scissor_rectangle(clipped_rectangle)
}

begin_scissor_coordinates :: proc(x, y, width, height: f32) {
    begin_scissor_rectangle(Rectangle{x, y, width, height})
}

begin_scissor :: proc {
    begin_scissor_rectangle,
    begin_scissor_coordinates,
}

end_scissor :: proc() {
    if _scissor_depth <= 0 {
        return
    }

    _scissor_depth -= 1

    if _scissor_depth == 0 {
        rl.EndScissorMode()
    } else {
        apply_scissor_rectangle(_scissor_stack[_scissor_depth - 1])
    }
}

begin_blend_mode :: proc(mode: Blend_Mode) {
    if _blend_mode_depth >= MAX_BLEND_MODE_STACK_DEPTH {
        return
    }

    _blend_mode_stack[_blend_mode_depth] = mode
    _blend_mode_depth += 1

    rl.BeginBlendMode(rl.BlendMode(mode))
}

end_blend_mode :: proc() {
    if _blend_mode_depth <= 0 {
        return
    }

    _blend_mode_depth -= 1

    if _blend_mode_depth == 0 {
        rl.EndBlendMode()
    } else {
        rl.BeginBlendMode(rl.BlendMode(_blend_mode_stack[_blend_mode_depth - 1]))
    }
}

set_depth_test_enabled :: #force_inline proc(enabled: bool) {
    rlgl.DrawRenderBatchActive()

    if enabled {
        rlgl.EnableDepthTest()
    } else {
        rlgl.DisableDepthTest()
    }
}

set_depth_write_enabled :: #force_inline proc(enabled: bool) {
    rlgl.DrawRenderBatchActive()

    if enabled {
        rlgl.EnableDepthMask()
    } else {
        rlgl.DisableDepthMask()
    }
}

set_backface_culling_enabled :: #force_inline proc(enabled: bool) {
    rlgl.DrawRenderBatchActive()

    if enabled {
        rlgl.EnableBackfaceCulling()
    } else {
        rlgl.DisableBackfaceCulling()
    }
}

set_wireframe_enabled :: #force_inline proc(enabled: bool) {
    rlgl.DrawRenderBatchActive()

    if enabled {
        rlgl.EnableWireMode()
    } else {
        rlgl.DisableWireMode()
    }
}

// FIXEME: Function not defined
// Changed pushed upstream to Odin: https://github.com/odin-lang/Odin/pull/8916
// clear_depth_buffer :: #force_inline proc() {
//     rlgl.DrawRenderBatchActive()
//     rlgl.ColorMask(false, false, false, false)
//     rlgl.ClearScreenBuffers()
//     rlgl.ColorMask(true, true, true, true)
// }

@(private)
reset_scissor_stack :: proc() {
    if _scissor_depth > 0 {
        rl.EndScissorMode()
        _scissor_depth = 0
    }
}

@(private)
reset_blend_mode_stack :: proc() {
    if _blend_mode_depth > 0 {
        rl.EndBlendMode()
        _blend_mode_depth = 0
    }
}
