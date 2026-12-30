@tool
extends RefCounted
## Docks the ends of lines to TerrainConnectors, in Godot and on the tablet, and brings them along when a connector moves.

const Lines := preload("terrain_lines.gd")

var all: Callable ## Returns all connectors.
var path_of: Callable ## Connector -> path by which a line remembers it.
var find: Callable ## The way back: path -> connector, or null.
var held: Array[TerrainConnector] = [null, null] ## What the start and end of the current line snap to.


## Lights up the connectors that hold the current line.
func hold(start: TerrainConnector, end: TerrainConnector) -> void:
	for v in held:
		if is_instance_valid(v) and v != start and v != end:
			v.lamp(false)
	held = [start, end]
	for v in held:
		if v:
			v.lamp(true)


## The nearest suitable connector that has the position within its reach, or null. "type" null stands for a road.
func at(t: TerrainWorld, pos: Vector2, type: TerrainObjectType) -> TerrainConnector:
	var best: TerrainConnector = null
	var next := INF
	if pos == Vector2.INF:
		return null
	for v: TerrainConnector in all.call():
		if not v.connects & TerrainConnector.kind_of(type) or not v.is_visible_in_tree():
			continue
		var here: Vector2 = v.pose_on(t).pos
		var dist := here.distance_to(pos)
		if dist <= v.reach and dist < next and t.data.is_on_map(here):
			next = dist
			best = v
	return best


## Where the end of a finished line is held while it is dragged, Vector2.INF if nowhere. "end" is 0, 1 or -1 for a point in between.
func hold_end(t: TerrainWorld, pos: Vector2, l: TerrainLine, end: int) -> Vector2:
	var v := at(t, pos, l.type) if end >= 0 and l.kind != TerrainLine.Kind.RIVER else null
	hold(v if end == 0 else null, v if end == 1 else null)
	return v.pose_on(t).pos if v else Vector2.INF


## Attaches the held ends of a changed line. Returns whether there are any.
func link_ends(t: TerrainWorld, l: TerrainLine) -> bool:
	for end in 2:
		if held[end]:
			var pose := held[end].pose_on(t)
			Lines.link_up(l, end, path_of.call(held[end]), Lines.matching_direction(l.points, end, pose.direction) if l.points.size() > 2 else Vector2.ZERO, pose.height)
			l.dragged = PackedVector2Array()
	return held[0] != null or held[1] != null


## The next line of a map whose connector has moved on: { index, create_new } or {}. "moved": connector ID -> its earlier poses.
## "stuck" are lines that no longer fit.
func next_slipped(t: TerrainWorld, moved: Dictionary, stuck: Array, later: Dictionary) -> Dictionary:
	for index in t.data.lines.size():
		var l := t.data.lines[index]
		if l in stuck or l.connector.is_empty() or not Lines.alive(t.data, l):
			continue
		var poses: Array[Dictionary] = [{}, {}]
		for end in 2:
			var v: TerrainConnector = find.call(l.connector[end]) if l.has_connector(end) else null
			if v == null or not moved.has(v.get_instance_id()):
				continue
			# Only if it was really attached there before. Something else may have the same name by now.
			var was_attached := (moved[v.get_instance_id()] as Array).any(func(before: Transform3D) -> bool: return l.points[-end].distance_to(TerrainConnector.pose_of(before, t).pos) < 0.5)
			var pose := v.pose_on(t)
			if not was_attached or not Lines.is_slipped(l, end, pose):
				continue
			if t.data.is_on_map(pose.pos):
				poses[end] = pose
			else: # If the object comes back onto the map, this resumes.
				later[v.get_instance_id()] = moved[v.get_instance_id()]
		if poses[0] or poses[1]:
			return { index = index, create_new = Lines.redrawn(l, poses) }
	return {}
