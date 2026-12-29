extends RefCounted
## Three axes at a point, as in Godot's move tool: draw them, hit them and drag along them. Plus three
## rings for rotating something around them.
## Knows neither plugin nor map and can therefore be tested on its own. "pose" is the transform of the map in the world,
## "pos" the point in its coordinates.

const DIRECTIONS: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const NAMES: Array[String] = ["X", "Y", "Z"]
const COLORS: Array[Color] = [Color(0.96, 0.2, 0.32), Color(0.53, 0.84, 0.01), Color(0.16, 0.55, 0.96)]
const BRIGHT := Color(1.0, 0.95, 0.4) ## Axis under the mouse or being dragged.
const LENGTH_M := 85.0 ## On screen in pixels, no matter how far away the camera is.
const BEGINNING := 14.0 ## Up to here the mouse belongs to the point itself.
const SHORTEST := 24.0 ## If an axis points almost at the camera, it cannot be dragged sensibly.


## Tips of the axes on screen, Vector2.INF for any that cannot be grabbed right now.
static func tips(camera: Camera3D, pose: Transform3D, pos: Vector3, with_height: bool, scaling := 1.0) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2.INF, Vector2.INF, Vector2.INF])
	var world := pose * pos
	if camera.is_position_behind(world):
		return out
	var center := camera.unproject_position(world)
	var per_meter := center.distance_to(camera.unproject_position(world + camera.global_basis.x.normalized()))
	if per_meter < 0.0001:
		return out
	for i in 3:
		if i == 1 and not with_height:
			continue
		var end_point := world + (pose.basis * DIRECTIONS[i]).normalized() * LENGTH_M * scaling / per_meter
		if camera.is_position_behind(end_point):
			continue
		var tip := camera.unproject_position(end_point)
		if tip.distance_to(center) >= SHORTEST * scaling:
			out[i] = tip
	return out


## Number of the axis under the mouse, or -1.
static func hit(center: Vector2, ends: PackedVector2Array, mouse: Vector2, scaling := 1.0) -> int:
	var out := -1
	var next := 9.0 * scaling
	for i in ends.size():
		if ends[i] == Vector2.INF:
			continue
		var of := center + (ends[i] - center).normalized() * BEGINNING * scaling
		var dist := mouse.distance_to(Geometry2D.get_closest_point_to_segment(mouse, of, ends[i]))
		if dist < next:
			next = dist
			out = i
	return out


## How many meters of the map lie between the point and the spot on the axis closest to the mouse. NAN if the camera
## looks exactly along the axis.
static func way(camera: Camera3D, pose: Transform3D, pos: Vector3, axis: int, mouse: Vector2) -> float:
	var about := pose.affine_inverse()
	var start := about * camera.project_ray_origin(mouse)
	var look := (about.basis * camera.project_ray_normal(mouse)).normalized()
	var a := DIRECTIONS[axis]
	var slanted := a.dot(look)
	var denominator := 1.0 - slanted * slanted
	if denominator < 0.0005:
		return NAN
	var dist := start - pos
	return (dist.dot(a) - dist.dot(look) * slanted) / denominator


static func render(patch_area: Control, center: Vector2, ends: PackedVector2Array, active: int, scaling := 1.0) -> void:
	var font := patch_area.get_theme_default_font()
	for i in ends.size():
		if ends[i] == Vector2.INF:
			continue
		var toward := (ends[i] - center).normalized()
		var color := BRIGHT if i == active else COLORS[i]
		var neck := ends[i] - toward * 15.0 * scaling
		var of := center + toward * 8.0 * scaling
		# Backed with a dark outline so they stand out equally well from meadow and water.
		patch_area.draw_line(of, neck, Color(0, 0, 0, 0.55), 6.0 * scaling, true)
		patch_area.draw_line(of, neck, color, 3.0 * scaling, true)
		var crosswise := toward.orthogonal() * 6.5 * scaling
		patch_area.draw_colored_polygon(PackedVector2Array([ends[i], neck + crosswise, neck - crosswise]), color)
		var big := int(13 * scaling)
		var slot := ends[i] + toward * 11.0 * scaling + Vector2(-big * 0.32, big * 0.36)
		patch_area.draw_string_outline(font, slot, NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, big, int(4 * scaling), Color(0, 0, 0, 0.7))
		patch_area.draw_string(font, slot, NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, big, color)


#region Rotating

const CORNERS := 48 ## A ring has this many segments.
const FLATTEST := 0.12 ## If the camera looks almost along the plane of the ring, it can no longer be grabbed.


## Two directions in the plane of the ring. From the first to the second it rotates forward.
static func _plane(axis: int) -> Array[Vector3]:
	return [DIRECTIONS[(axis + 1) % 3], DIRECTIONS[(axis + 2) % 3]]


## For each axis the ring on screen, empty if it cannot be grabbed right now.
static func rings(camera: Camera3D, pose: Transform3D, pos: Vector3, scaling := 1.0) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	var world := pose * pos
	if camera.is_position_behind(world):
		return out
	var per_meter := camera.unproject_position(world).distance_to(camera.unproject_position(world + camera.global_basis.x.normalized()))
	if per_meter < 0.0001:
		return out
	var broad := LENGTH_M * scaling / per_meter
	var look := (world - camera.global_position).normalized()
	for i in 3:
		if absf(look.dot((pose.basis * DIRECTIONS[i]).normalized())) < FLATTEST:
			continue
		var e := _plane(i)
		for k in CORNERS + 1:
			var w := TAU * k / CORNERS
			var p := world + (pose.basis * (e[0] * cos(w) + e[1] * sin(w))).normalized() * broad
			if camera.is_position_behind(p):
				out[i].clear()
				break
			out[i].append(camera.unproject_position(p))
	return out


## Number of the ring under the mouse, or -1.
static func ring_hit(circles: Array[PackedVector2Array], mouse: Vector2, scaling := 1.0) -> int:
	var out := -1
	var next := 10.0 * scaling
	for i in circles.size():
		for k in range(1, circles[i].size()):
			var dist := mouse.distance_to(Geometry2D.get_closest_point_to_segment(mouse, circles[i][k - 1], circles[i][k]))
			if dist < next:
				next = dist
				out = i
	return out


## The angle around the axis at which the mouse sits on the plane of the ring. NAN if the camera looks along it.
static func angle(camera: Camera3D, pose: Transform3D, pos: Vector3, axis: int, mouse: Vector2) -> float:
	var about := pose.affine_inverse()
	var look := (about.basis * camera.project_ray_normal(mouse)).normalized()
	if absf(look.dot(DIRECTIONS[axis])) < FLATTEST * 0.5:
		return NAN
	var p: Variant = Plane(DIRECTIONS[axis], pos).intersects_ray(about * camera.project_ray_origin(mouse), look)
	if p == null:
		return NAN
	var e := _plane(axis)
	return atan2(((p as Vector3) - pos).dot(e[1]), ((p as Vector3) - pos).dot(e[0]))


static func draw_rings(patch_area: Control, circles: Array[PackedVector2Array], active: int, scaling := 1.0) -> void:
	var font := patch_area.get_theme_default_font()
	for i in circles.size():
		if circles[i].size() < 2:
			continue
		var color := BRIGHT if i == active else COLORS[i]
		patch_area.draw_polyline(circles[i], Color(0, 0, 0, 0.5), 6.5 * scaling, true)
		patch_area.draw_polyline(circles[i], color, 3.5 * scaling, true)
		var big := int(13 * scaling)
		var slot := circles[i][CORNERS / 8] + Vector2(6, -6) * scaling
		patch_area.draw_string_outline(font, slot, NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, big, int(4 * scaling), Color(0, 0, 0, 0.7))
		patch_area.draw_string(font, slot, NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, big, color)

#endregion
