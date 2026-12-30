@tool
@icon("icons/line.svg")
class_name TerrainLine
extends Resource
## A drawn river, a road or a row such as a wall, hedge, jetty or bridge. Remembers its course, settings and what it changed on
## the ground, so that it can later be moved or deleted without a trace. Do not modify it after creation,
## undo relies on that. It is only needed in the editor, see terrain_lines.gd.

const RUNUP := 2.0 ## A line runs straight away from a connector for at most this far, in meters.

enum Kind { RIVER, ROAD, ROW = 3 } ## Up to version 1.6, the 2 was jump ledges.

@export_storage var kind := Kind.RIVER
## Points to grab, a smooth curve runs between them. In a closed line such as a ring the last one lies on the first.
@export_storage var points := PackedVector2Array()
## The course drawn by hand. Empty as soon as points have been moved, then the curve applies.
@export_storage var dragged := PackedVector2Array()
## For each point, how many meters it lies above (or below) the ground the line was drawn on. Empty: all on the ground.
@export_storage var lift := PackedFloat32Array()
## 1 for each point where the curve makes a corner instead of continuing round. Empty: no corners.
@export_storage var corners := PackedByteArray()
## For each point the number of its junction, 0 without one. Points of different lines with the same number belong together and
## move together. Empty: no junctions.
@export_storage var node_ref := PackedInt32Array()
## Only for rows: what it consists of and its placed parts, see TerrainData.STEP_SIZE.
@export_storage var type: TerrainObjectType
@export_storage var objects := PackedFloat32Array()
## What start and end are attached to: the path to a TerrainConnector from the scene root, empty for a free end.
@export_storage var connector := PackedStringArray()
## The direction in which the line leaves its start and end. Zero: whatever results.
@export_storage var directions := PackedVector2Array()
## Brush settings, see terrain_lines.gd.
@export_storage var settings := {}
## Changed positions, relative to the map center. That way they stay correct when the map grows.
@export_storage var height_positions := PackedInt32Array()
@export_storage var height_before := PackedFloat32Array()
@export_storage var height_after := PackedFloat32Array()
@export_storage var ground_positions := PackedInt32Array()
@export_storage var ground_before := PackedByteArray() ## For each position ground_a and ground_b, with custom grounds also c and d, from the ninth on also e and f.
@export_storage var ground_after := PackedByteArray()
@export_storage var edge_positions := PackedInt32Array() ## Only for roads with a hard edge: for each position ground, distance and, with curbs, the four bytes of road_curb.
@export_storage var edge_before := PackedByteArray()
@export_storage var edge_after := PackedByteArray()
@export_storage var water_positions := PackedInt32Array()
@export_storage var water_before := PackedFloat32Array() ## For each position the water level and desired depth.
@export_storage var water_after := PackedFloat32Array()
@export_storage var river_before := PackedByteArray() ## For each position the type and current x, z.
@export_storage var river_after := PackedByteArray()
@export_storage var falls := PackedFloat32Array()
@export_storage var falls_before_edit := PackedFloat32Array() ## Waterfalls that it replaced.


func radius() -> float:
	return settings.get(&"radius", 0.3 if kind == Kind.ROW else 1.0)


## The course as it is drawn.
func path_course() -> PackedVector2Array:
	return dragged if dragged else curve_from(points, corners, directions)


## Does the end lie on the start, as in a ring around a house?
func is_closed() -> bool:
	return closes(points)


static func closes(path: PackedVector2Array) -> bool:
	return path.size() > 3 and path[0].distance_to(path[-1]) < 0.01


## Where a closed line has its corners. Its parts start anew there, so that a hedge meets the corner exactly.
func closed_corners() -> PackedVector2Array:
	var out := PackedVector2Array()
	if is_closed():
		for i in mini(corners.size(), points.size()):
			if corners[i]:
				out.append(points[i])
	return out


## The outline of the rectangle between two corners or, without "angular", of the ellipse inside it: { points, corners }.
static func outline(a: Vector2, b: Vector2, angular: bool) -> Dictionary:
	const ROUND_POINTS := 8 # Few enough to grab them, and the curve still deviates from a true ellipse by less than two percent.
	var center := (a + b) * 0.5
	var half := ((b - a) * 0.5).abs()
	var out := PackedVector2Array()
	var kinks := PackedByteArray()
	if angular:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			out.append(center + half * corner)
	else:
		for i in ROUND_POINTS:
			out.append(center + half * Vector2.from_angle(TAU * i / ROUND_POINTS))
	out.append(out[0])
	if angular:
		kinks.resize(out.size())
		kinks.fill(1)
	return { points = out, corners = kinks }


## Is this large enough to become an outline? Otherwise it was just a click.
static func outline_fits(a: Vector2, b: Vector2) -> bool:
	return minf(absf(a.x - b.x), absf(a.y - b.y)) >= 2.0


## Is this end attached to a connector? 0 is the start, 1 the end.
func has_connector(end_point: int) -> bool:
	return connector.size() == 2 and not connector[end_point].is_empty()


## The course through other points, for example while one is being moved. Corners stay corners.
func course_through(other: PackedVector2Array) -> PackedVector2Array:
	var destination := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	for end_point in directions.size():
		if other[-end_point] == points[-end_point]:
			destination[end_point] = directions[end_point]
	return curve_from(other, corners_for(other), destination)


## Like curve(), but at the ends it first runs a bit in the given direction.
static func curve_from(p: PackedVector2Array, corners_: PackedByteArray, destination: PackedVector2Array) -> PackedVector2Array:
	if p.size() < 2 or destination.size() < 2 or (destination[0] == Vector2.ZERO and destination[1] == Vector2.ZERO):
		return curve(p, corners_)
	var positions := p.duplicate()
	var kinks := corners_.duplicate()
	kinks.resize(p.size())
	if destination[0]:
		positions.insert(1, p[0] + destination[0] * minf(RUNUP, p[0].distance_to(p[1]) / 3.0))
		kinks.insert(1, 0)
	if destination[1]:
		positions.insert(positions.size() - 1, p[-1] + destination[1] * minf(RUNUP, p[-1].distance_to(p[-2]) / 3.0))
		kinks.insert(kinks.size() - 1, 0)
	return curve(positions, kinks)


## Which points of a changed list are corners. Same count: they match up in order. Otherwise one was
## added or removed, and the location counts.
func corners_for(other: PackedVector2Array) -> PackedByteArray:
	if corners.is_empty() or other.size() == points.size():
		return corners.duplicate()
	var out := PackedByteArray()
	for p in other:
		var i := points.find(p)
		out.append(corners[i] if i >= 0 else 0)
	return out


## The same for the junctions.
func nodes_for(other: PackedVector2Array) -> PackedInt32Array:
	if node_ref.is_empty() or other.size() == points.size():
		return node_ref.duplicate()
	var out := PackedInt32Array()
	for p in other:
		var i := points.find(p)
		out.append(node_ref[i] if i >= 0 else 0)
	return out


## Number of the junction at a point, or 0.
func junction_of(point: int) -> int:
	return node_ref[point] if point >= 0 and point < node_ref.size() else 0


## Can the height of its points be adjusted? A road that does not flatten the ground just lies on top of it.
func has_height() -> bool:
	return kind == Kind.RIVER or (kind == Kind.ROAD and settings.get(&"road_flatten", true))


## Lift of a point.
func lift_of(point: int) -> float:
	return lift[point] if point >= 0 and point < lift.size() else 0.0


## Which position of a course belongs to which point.
static func spots(path: PackedVector2Array, positions: PackedVector2Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var dist := 0
	for k in positions.size():
		var best_item := dist
		for i in range(dist, path.size()):
			if path[i].distance_squared_to(positions[k]) < path[best_item].distance_squared_to(positions[k]):
				best_item = i
		if k == positions.size() - 1:
			best_item = path.size() - 1
		out.append(best_item)
		dist = best_item
	return out


## Lift at every position of a course. Empty if all points lie on the ground. It passes exactly through each point and
## runs smoothly from one to the next in between, without overshooting. So each stays where it is when others are moved.
## Where "is_fixed" is not 0, the lift stays 0.
static func lift_along(path: PackedVector2Array, positions: PackedVector2Array, lift_: PackedFloat32Array, is_fixed := PackedByteArray()) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if path.is_empty() or lift_.size() != positions.size() or lift_.count(0.0) == lift_.size():
		return out
	var targets := {}
	var where := spots(path, positions)
	for k in where.size():
		targets[where[k]] = lift_[k]
	for i in is_fixed.size():
		if is_fixed[i]:
			targets[i] = 0.0
	var way := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		way.append(way[-1] + path[i].distance_to(path[i - 1]))
	var at := PackedInt32Array(targets.keys())
	at.sort()
	var incline := PackedFloat32Array([0.0])
	for k in range(1, at.size() - 1):
		var before: float = (targets[at[k]] - targets[at[k - 1]]) / maxf(way[at[k]] - way[at[k - 1]], 0.001)
		var afterwards: float = (targets[at[k + 1]] - targets[at[k]]) / maxf(way[at[k + 1]] - way[at[k]], 0.001)
		incline.append(2.0 * before * afterwards / (before + afterwards) if before * afterwards > 0.0 else 0.0)
	incline.append(0.0)
	out.resize(path.size())
	out.fill(targets[at[-1]])
	for i in at[0]:
		out[i] = targets[at[0]]
	for k in range(1, at.size()):
		var length_m := maxf(way[at[k]] - way[at[k - 1]], 0.001)
		for i in range(at[k - 1], at[k]):
			var t := (way[i] - way[at[k - 1]]) / length_m
			var u := 1.0 - t
			out[i] = targets[at[k - 1]] * (1.0 + 2.0 * t) * u * u + targets[at[k]] * (3.0 - 2.0 * t) * t * t + length_m * t * u * (incline[k - 1] * u - incline[k] * t)
	return out


## Smooth curve through all points. With two it is straight. Timing them by distance prevents loops. At corners
## it starts anew.
static func curve(p: PackedVector2Array, corners_ := PackedByteArray()) -> PackedVector2Array:
	if p.size() < 3:
		return p.duplicate()
	var closed := closes(p)
	var is_corner := func(i: int) -> bool: return i < corners_.size() and corners_[i] != 0
	var out := PackedVector2Array()
	for i in p.size() - 1:
		var a := p[i]
		var b := p[i + 1]
		# In a closed line the course continues smoothly across the seam.
		var starts: bool = (i == 0 and not closed) or is_corner.call(i)
		var stops: bool = (i == p.size() - 2 and not closed) or is_corner.call(i + 1)
		if starts and stops:
			out.append(a) # Straight from corner to corner.
			continue
		var before := a * 2.0 - b if starts else p[i - 1] if i > 0 else p[-2]
		var afterwards := b * 2.0 - a if stops else p[i + 2] if i + 2 < p.size() else p[1]
		var clock_time := maxf(sqrt(a.distance_to(b)), 0.01)
		var steps := maxi(ceili(a.distance_to(b) / 0.5), 1)
		for k in steps:
			out.append(a.cubic_interpolate_in_time(b, before, afterwards, k / float(steps), clock_time, -maxf(sqrt(before.distance_to(a)), 0.01), clock_time + maxf(sqrt(b.distance_to(afterwards)), 0.01)))
	out.append(p[-1])
	return out
