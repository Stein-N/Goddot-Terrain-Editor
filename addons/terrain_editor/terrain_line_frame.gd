extends RefCounted
## The frame around a closed line such as a ring or rectangle, with handles that move it and make it larger or smaller as a
## whole. The corners keep the proportions, the sides change only the width or the depth, the center moves it.
## Knows neither plugin nor map, like terrain_axes.gd. "pose" is the transform of the map in the world.

const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
## Direction of each handle from the center: four corners, four sides and the center itself.
const HANDLES: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2.ZERO]
const CENTER := 8
const GAP := 26.0 ## The frame keeps this many pixels away from the line, so that its points stay easy to grab.
const COLOR := Color(1.0, 1.0, 1.0)
const BRIGHT := Color(1.0, 0.95, 0.4) ## Handle under the mouse or being dragged.
const SMALLEST := 1.5 ## Half the width of the smallest possible shape, in meters.
const SNAP := 0.5


static func bounds(path: PackedVector2Array) -> Rect2:
	var out := Rect2(path[0], Vector2.ZERO)
	for p in path:
		out = out.expand(p)
	return out


## The frame drawn around these bounds. "radius" is half the width of the line, "height" that of the ground in the middle.
static func around(camera: Camera3D, pose: Transform3D, rect: Rect2, radius: float, height: float, scaling := 1.0) -> Rect2:
	var center := rect.get_center()
	var world := pose * Vector3(center.x, height, center.y)
	if camera.is_position_behind(world):
		return rect.grow(radius)
	var per_meter := camera.unproject_position(world).distance_to(camera.unproject_position(world + camera.global_basis.x.normalized()))
	return rect.grow(radius + GAP * scaling / maxf(per_meter, 0.01))


## Where a handle lies on the map.
static func spot(frame: Rect2, handle: int) -> Vector2:
	return frame.get_center() + frame.size * 0.5 * HANDLES[handle]


## Number of the handle at this position on screen, or -1. "ends" are the handles on screen, Vector2.INF if invisible.
static func hit(ends: PackedVector2Array, mouse: Vector2, scaling := 1.0) -> int:
	var out := -1
	var next := 12.0 * scaling
	for i in ends.size():
		var dist := ends[i].distance_to(mouse) if ends[i] != Vector2.INF else INF
		if dist < next:
			next = dist
			out = i
	return out


## Position under the mouse at this height. Unlike the ground it also exists beside the map. Vector2.INF if the camera looks
## past it.
static func below(camera: Camera3D, pose: Transform3D, height: float, mouse: Vector2) -> Vector2:
	var about := pose.affine_inverse()
	var p: Variant = Plane(Vector3.UP, height).intersects_ray(about * camera.project_ray_origin(mouse), (about.basis * camera.project_ray_normal(mouse)).normalized())
	return Vector2.INF if p == null else Vector2((p as Vector3).x, (p as Vector3).z)


## What happens to a shape with these bounds when a handle is dragged by "way". It stays on a map of this size. With "snaps" its
## size or its movement changes in steps.
static func transform(rect: Rect2, handle: int, way: Vector2, map_size: float, snaps := false) -> Transform2D:
	var center := rect.get_center()
	var half := (rect.size * 0.5).max(Vector2.ONE * 0.01)
	var edge := Vector2.ONE * map_size * 0.5
	if handle == CENTER:
		if snaps:
			way = way.snapped(Vector2.ONE * SNAP)
		# What already reaches beyond the border may stay there, but does not get farther out.
		var low := (-edge - rect.position).min(Vector2.ZERO)
		var high := (edge - rect.end).max(Vector2.ZERO)
		return Transform2D(0.0, way.clamp(low, high))
	var side := HANDLES[handle]
	var smallest := half.min(Vector2.ONE * SMALLEST)
	var largest := half.max(edge - center.abs())
	var factor := Vector2.ONE
	if side.x != 0.0 and side.y != 0.0:
		var diagonal := half * side
		var one := 1.0 + way.dot(diagonal) / diagonal.length_squared()
		if snaps:
			one = snappedf(half.x * 2.0 * one, SNAP) / (half.x * 2.0)
		one = clampf(one, maxf(smallest.x / half.x, smallest.y / half.y), minf(largest.x / half.x, largest.y / half.y))
		factor = Vector2(one, one)
	else:
		var axis := 0 if side.x != 0.0 else 1
		var create_new := half[axis] + way[axis] * side[axis]
		if snaps:
			create_new = snappedf(create_new * 2.0, SNAP) * 0.5
		factor[axis] = clampf(create_new, smallest[axis], largest[axis]) / half[axis]
	return Transform2D(0.0, factor, 0.0, center - center * factor)


static func description(rect: Rect2) -> String:
	return "%.1f × %.1f m" % [rect.size.x, rect.size.y]


## "outline" are the edges of the frame on screen, "ends" the handles.
static func render(patch_area: Control, outline: Array[PackedVector2Array], ends: PackedVector2Array, active: int, scaling := 1.0) -> void:
	for edge in outline:
		if edge.size() > 1:
			patch_area.draw_polyline(edge, Color(0, 0, 0, 0.4), 3.0 * scaling, true)
			patch_area.draw_polyline(edge, Color(COLOR, 0.75), 1.5 * scaling, true)
	for i in ends.size():
		if ends[i] == Vector2.INF:
			continue
		var color := BRIGHT if i == active else COLOR
		if i == CENTER:
			for direction: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
				var tip := ends[i] + direction * 13.0 * scaling
				var crosswise := direction.orthogonal() * 4.5 * scaling
				patch_area.draw_line(ends[i], tip, Color(0, 0, 0, 0.6), 6.0 * scaling, true)
				patch_area.draw_line(ends[i], tip - direction * 4.0 * scaling, color, 2.5 * scaling, true)
				patch_area.draw_colored_polygon(PackedVector2Array([tip, tip - direction * 6.0 * scaling + crosswise, tip - direction * 6.0 * scaling - crosswise]), color)
			continue
		var half := (6.0 if i < 4 else 5.0) * scaling
		patch_area.draw_rect(Rect2(ends[i], Vector2.ZERO).grow(half + 2.0 * scaling), Color(0.1, 0.1, 0.1, 0.8))
		patch_area.draw_rect(Rect2(ends[i], Vector2.ZERO).grow(half), color)


## The size next to the center while the shape is being changed.
static func write(patch_area: Control, pos: Vector2, text: String, scaling := 1.0) -> void:
	var font := patch_area.get_theme_default_font()
	var high := int(15 * scaling)
	var slot := pos + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, high).x * 0.5, 36.0 * scaling)
	patch_area.draw_string_outline(font, slot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, int(5 * scaling), Color(0, 0, 0, 0.75))
	patch_area.draw_string(font, slot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, Color.WHITE)
