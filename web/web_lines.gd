extends Control
## "Edit line" in the browser: tap rivers, roads and rows, drag, insert and delete their points.
## The same handles as in the add-on (plugin.gd), but larger so that pen and finger can hit them.

signal modified(result: Dictionary, previous_index: int) ## Comes from terrain_lines.gd, for undo.
signal chosen
signal reported(text: String)

const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const Axes := preload("res://addons/terrain_editor/terrain_axes.gd")
const Frame := preload("res://addons/terrain_editor/terrain_line_frame.gd")
const COLORS := { TerrainLine.Kind.RIVER: Color(0.45, 0.8, 1.0), TerrainLine.Kind.ROAD: Color(1.0, 0.85, 0.55), TerrainLine.Kind.ROW: Color(1.0, 0.55, 0.35) }
const LIFT_MAX := 30.0
const SNAP := 0.5
const FRAME_SCALE := 1.4 ## The handles of the frame are this much larger than in the add-on.

var terrain: TerrainWorld
var camera: Camera3D
var scaling := 1.0
var snaps := false
var on := false: set = _toggle
var number_ids := PackedInt32Array() ## All lines that still exist on the map.
var index := -1 ## The selected one.
var connects := false ## The next line tapped is attached to the selected one.
var point := -1

var _draft := PackedVector2Array() ## Path while a point is being dragged.
var _draft_lift := PackedFloat32Array()
var _junction := {} ## Where the dragged point snaps to another line: { index, pos }.
var _grip := {} ## { mouse, offset, create_new }, on an axis { mouse, create_new, axis, pos, start_point, way }.


func _toggle(value: bool) -> void:
	on = value
	connects = false
	index = -1
	point = -1
	_grip = {}
	_draft.clear()
	read()


func read() -> void:
	number_ids.clear()
	if on:
		var selected_items := terrain.data.lines[index] if index >= 0 and index < terrain.data.lines.size() else null
		Lines.arrange_rows(terrain.data, terrain.length_of)
		index = terrain.data.lines.find(selected_items) if selected_items else -1
		for i in terrain.data.lines.size():
			if Lines.alive(terrain.data, terrain.data.lines[i]):
				number_ids.append(i)
	if not number_ids.has(index):
		index = -1
	if index < 0 or point >= terrain.data.lines[index].points.size():
		point = -1
	chosen.emit()
	queue_redraw()


func selected() -> TerrainLine:
	return terrain.data.lines[index] if index >= 0 else null


#region Grabbing and dragging

## Returns false if there is nothing there. Then the pointer may move the camera.
func grab(mouse: Vector2) -> bool:
	_grip = {}
	if connects and index >= 0:
		_connect_with(_line_at(mouse)[0])
		return true
	if index >= 0:
		var points := selected().points
		var next := 22.0 * scaling
		var was_hit := -1
		for i in points.size():
			var dist := _on_screen(points[i]).distance_to(mouse)
			if dist < next:
				next = dist
				was_hit = i
		var axis := _axis_at(mouse)
		if axis >= 0 and (was_hit < 0 or (was_hit == point and next > 11.0 * scaling)):
			var pos := _point_in_space(point)
			var start_point := Axes.way(camera, terrain.global_transform, pos, axis, mouse)
			if not is_nan(start_point):
				_grip = { mouse = mouse, create_new = -1, axis = axis, pos = pos, start_point = start_point, way = 0.0 }
				queue_redraw()
				return true
		if was_hit >= 0:
			point = was_hit
			_grip = { mouse = mouse, offset = points[was_hit] - _ground_below(mouse), create_new = -1 }
			chosen.emit()
			queue_redraw()
			return true
		if _grab_frame(mouse):
			return true
	var hit := _line_at(mouse)
	if hit[0] >= 0 and hit[0] == index:
		point = -1
		# A new point is only created here once you drag.
		_grip = { mouse = mouse, offset = (hit[1] as Vector2) - _ground_below(mouse), create_new = _spot_for(hit[1]) }
	else:
		index = hit[0]
		point = -1
		_draft.clear()
	chosen.emit()
	queue_redraw()
	return hit[0] >= 0


## A handle of the frame around a closed line moves it or makes it larger or smaller.
func _grab_frame(mouse: Vector2) -> bool:
	var frame := _frame()
	var handle := Frame.hit(_handles_on_screen(frame), mouse, scaling * FRAME_SCALE)
	if handle < 0:
		return false
	var height := _surface(Frame.spot(frame, handle))
	var start_point := Frame.below(camera, terrain.global_transform, height, mouse)
	if start_point == Vector2.INF:
		return false
	point = -1 # Otherwise its axes would be in the way.
	_grip = { mouse = mouse, create_new = -1, handle = handle, rect = Frame.bounds(selected().path_course()), height = height, start_point = start_point, transform = Transform2D.IDENTITY }
	chosen.emit()
	queue_redraw()
	return true


func _connect_with(other: int) -> void:
	var lines := terrain.data.lines
	if other < 0 or other == index or not Lines.go_together(lines[other], lines[index]):
		reported.emit("Tap another line. Two lines of the same kind on the same map can be connected.")
		return
	connects = false
	point = -1
	_adopt(Lines.connect_to(terrain.data, index, other))


func drag(mouse: Vector2) -> void:
	if _grip.is_empty():
		return
	if _draft.is_empty():
		if mouse.distance_to(_grip.mouse) < 6.0 * scaling:
			return
		_draft = selected().points.duplicate()
		_draft_lift = _lift_per_point()
		if _grip.create_new >= 0:
			point = _grip.create_new
			_draft_lift.insert(point, (_draft_lift[point - 1] + _draft_lift[point]) * 0.5)
			_draft.insert(point, Vector2.ZERO)
	if _grip.has("handle"):
		var here := Frame.below(camera, terrain.global_transform, _grip.height, mouse)
		if here != Vector2.INF:
			_grip.transform = Frame.transform(_grip.rect, _grip.handle, here - _grip.start_point, terrain.data.size, snaps)
			_draft = (_grip.transform as Transform2D) * selected().points
		queue_redraw()
		return
	if _grip.has("axis"):
		_drag_at_axis(mouse)
		return
	var pos := _ground_below(mouse)
	if pos != Vector2.INF:
		var half := terrain.data.size * 0.5
		pos += _grip.offset
		_draft[point] = (pos.snapped(Vector2.ONE * SNAP) if snaps else pos).clamp(Vector2(-half, -half), Vector2(half, half))
		_snap_to()
	queue_redraw()


## Lets the dragged point snap to another line, rivers only with their ends.
func _snap_to() -> void:
	var l := selected()
	_junction = {}
	if Lines.can_attach(l, _draft, point):
		_junction = Lines.connection_at(terrain.data, _draft[point], l.kind, l.type, index, l.nodes_for(_draft)[point] if l.node_ref else 0)
	if _junction:
		_draft[point] = _junction.pos
	Lines.hold_together(l, _draft, _draft_lift, point)


func _drag_at_axis(mouse: Vector2) -> void:
	var way := Axes.way(camera, terrain.global_transform, _grip.pos, _grip.axis, mouse)
	if is_nan(way):
		return
	way -= _grip.start_point
	if snaps:
		way = snappedf(way, SNAP)
	var l := selected()
	var half := terrain.data.size * 0.5
	var create_new := l.points[point]
	match _grip.axis:
		0:
			create_new.x = clampf(create_new.x + way, -half, half)
			way = create_new.x - l.points[point].x
		1:
			_draft_lift[point] = clampf(l.lift_of(point) + way, -LIFT_MAX, LIFT_MAX)
			way = _draft_lift[point] - l.lift_of(point)
		2:
			create_new.y = clampf(create_new.y + way, -half, half)
			way = create_new.y - l.points[point].y
	_draft[point] = create_new
	Lines.hold_together(l, _draft, _draft_lift, point)
	_grip.way = way
	queue_redraw()


func store_bytes() -> void:
	var higher: bool = _grip.get("axis", -1) == 1
	var whole: Variant = _grip.get("transform")
	_grip = {}
	if _draft.is_empty():
		return
	if whole != null:
		_draft.clear()
		if whole != Transform2D.IDENTITY:
			assign(Lines.reshaped(selected(), whole))
		queue_redraw()
		return
	var points := _draft.duplicate()
	var lift := _draft_lift.duplicate()
	_draft.clear()
	var create_new := Lines.modified(selected(), points, {}, lift)
	var added := Lines.attach_ends(terrain.data, index, create_new, point, _junction) if _junction and point >= 0 else {}
	_junction = {}
	assign(create_new, added)
	if higher and point >= 0 and absf(selected().lift_of(point) - lift[point]) > 0.05:
		reported.emit("In a lake or another river, that water determines the height. Next to it the point can be moved freely.")


## A second finger means the camera, the point stays where it was.
func discard() -> void:
	_grip = {}
	_junction = {}
	_draft.clear()
	read()


func delete_point() -> void:
	if point < 0:
		return
	var shorter := Lines.without_point(selected(), point)
	if shorter == null:
		reported.emit("A %s Delete the whole line instead." % ("closed line needs three points." if selected().is_closed() else "line needs two points."))
		return
	point = -1
	assign(shorter)


func apply_settings(settings: Dictionary) -> void:
	if index >= 0:
		assign(Lines.modified(selected(), selected().points, settings))


## This many lines are joined at the selected point.
func at_point() -> int:
	return Lines.at_node(terrain.data, selected().junction_of(point)).size() if index >= 0 else 0


## Detaches the selected point from its junction.
func detach() -> void:
	if index >= 0 and selected().junction_of(point):
		assign(Lines.detached(selected(), point))


## Replaces the selected line, null deletes it.
func assign(create_new: TerrainLine, added := {}) -> void:
	if index < 0:
		return
	_adopt(Lines.change(terrain.data, index, create_new, -1, added))


func _adopt(e: Dictionary) -> void:
	if e.is_empty():
		reported.emit("The line cannot be drawn this way; it is too short or lies outside the map.")
		read()
		return
	var previous := index
	index = e.spot
	modified.emit(e, previous)
	read()

#endregion

#region Positions

func _lift_per_point() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in selected().points.size():
		out.append(selected().lift_of(i))
	return out


func _drags_height() -> bool:
	return not _draft.is_empty() and _grip.get("axis", -1) == 1


## The frame around the selected line on the map, or an empty one if the line is not closed.
func _frame() -> Rect2:
	if index < 0 or not selected().is_closed():
		return Rect2()
	var rect := Frame.bounds(selected().path_course())
	if _grip.has("handle"):
		rect = (_grip.transform as Transform2D) * (_grip.rect as Rect2)
	return Frame.around(camera, terrain.global_transform, rect, selected().radius(), _surface(rect.get_center()), scaling * FRAME_SCALE)


func _handles_on_screen(frame: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if frame.has_area():
		for i in Frame.HANDLES.size():
			out.append(_on_screen(Frame.spot(frame, i)))
	return out


func _point_in_space(i: int) -> Vector3:
	var pos := _draft[i] if _draft else selected().points[i]
	return Vector3(pos.x, _surface(pos) + (_draft_lift[i] - selected().lift_of(i) if _drags_height() else 0.0), pos.y)


func _axis_at(mouse: Vector2) -> int:
	if index < 0 or point < 0:
		return -1
	var pos := _point_in_space(point)
	if camera.is_position_behind(terrain.to_global(pos)):
		return -1
	# Drawn with "scaling", hit a little more generously.
	return Axes.hit(camera.unproject_position(terrain.to_global(pos)), Axes.tips(camera, terrain.global_transform, pos, selected().has_height(), scaling), mouse, scaling * 1.8)


## Position on the map under the pointer or Vector2.INF.
func _ground_below(mouse: Vector2) -> Vector2:
	var about := terrain.global_transform.affine_inverse()
	var start := about * camera.project_ray_origin(mouse)
	var direction := (about.basis * camera.project_ray_normal(mouse)).normalized()
	var hit := terrain.data.ray(start, direction)
	if hit == Vector3.INF:
		return Vector2.INF
	# Over water the surface counts, otherwise the point jumps sideways at the shore.
	var mirror := terrain.data.water_at(Vector2(hit.x, hit.z))
	if mirror > hit.y and direction.y < -0.01:
		hit = start + direction * ((mirror - start.y) / direction.y)
	return Vector2(hit.x, hit.z)


func _surface(pos: Vector2) -> float:
	return maxf(terrain.data.height_at(pos), terrain.data.water_at(pos)) + 0.05


func _on_screen(pos: Vector2, higher := 0.0) -> Vector2:
	var world := terrain.to_global(Vector3(pos.x, _surface(pos) + higher, pos.y))
	return Vector2.INF if camera.is_position_behind(world) else camera.unproject_position(world)


## Nearest line under the pointer: [number or -1, position on the map]. The selected one has priority, otherwise the topmost.
func _line_at(mouse: Vector2) -> Array:
	var best := [-1, Vector2.ZERO]
	var next := 20.0 * scaling
	for i in number_ids:
		var path := Brush.distribute(terrain.data.lines[i].path_course(), 1.0)
		path.append(terrain.data.lines[i].points[-1])
		var before := Vector2.INF
		for k in path.size():
			var here := _on_screen(path[k])
			if before != Vector2.INF and here != Vector2.INF:
				var at := Geometry2D.get_closest_point_to_segment(mouse, before, here)
				var dist := at.distance_to(mouse) - (6.0 * scaling if i == index else 0.0)
				if dist <= next:
					next = dist
					best = [i, path[k - 1].lerp(path[k], before.distance_to(at) / maxf(before.distance_to(here), 0.01))]
			before = here
	return best


## Between which points a new one at this position belongs.
func _spot_for(pos: Vector2) -> int:
	var points := selected().points
	var path := selected().path_course()
	var here := _nearest_in(path, pos, 0)
	var dist := 0
	for i in range(1, points.size()):
		dist = _nearest_in(path, points[i], dist)
		if dist >= here:
			return i
	return points.size() - 1


static func _nearest_in(path: PackedVector2Array, pos: Vector2, of: int) -> int:
	var best_item := of
	for i in range(of, path.size()):
		if path[i].distance_squared_to(pos) < path[best_item].distance_squared_to(pos):
			best_item = i
	return best_item

#endregion

#region Drawing

func _draw() -> void:
	if not on:
		return
	for i in number_ids:
		if i != index:
			_draw_course(terrain.data.lines[i].path_course(), Color(COLORS[terrain.data.lines[i].kind], 0.85), 3.0 * scaling)
	if index < 0:
		return
	var l := selected()
	var points := _draft if _draft else l.points
	var path := l.course_through(_draft) if _draft and _draft != l.points else l.path_course()
	if _grip.has("handle"):
		path = (_grip.transform as Transform2D) * l.path_course()
	if _draft and l.node_ref: # What moves along at a junction.
		var with := Lines.pulled_along(terrain.data, terrain.data.lines, index, Lines.modified(l, _draft, {}, _draft_lift))
		for k: int in with:
			if k != index:
				_draw_course(with[k].path_course(), Color(1, 1, 1, 0.6), 2.5 * scaling)
	for side: float in [-1.0, 1.0]:
		_draw_course(Brush._displace(path, l.radius() * side), Color(COLORS[l.kind], 0.6), 1.5 * scaling)
	_draw_course(path, Color(1, 1, 1, 0.35 if _drags_height() else 1.0), 3.5 * scaling)
	if _drags_height():
		_paint_raised(path, l)
	_draw_frame()
	if point >= 0:
		_draw_axes(l)
	for i in points.size() - int(l.is_closed()): # There the last one lies on the first.
		var pos := _on_screen(points[i], _point_in_space(i).y - _surface(points[i]))
		if pos != Vector2.INF:
			draw_circle(pos, 11.0 * scaling, Color(0.1, 0.1, 0.1, 0.8))
			draw_circle(pos, 8.5 * scaling, Color(1.0, 0.82, 0.3) if i == point or (i == 0 and l.is_closed() and point == points.size() - 1) else COLORS[l.kind])
			if (_junction and i == point) or (points.size() == l.points.size() and l.junction_of(i)):
				draw_arc(pos, 13.0 * scaling, 0.0, TAU, 24, Color(0.45, 1.0, 0.45), 3.0 * scaling, true)


func _draw_frame() -> void:
	var frame := _frame()
	if not frame.has_area() or (_draft and not _grip.has("handle")): # Not while a single point is being dragged.
		return
	var edges: Array[PackedVector2Array] = []
	for i in 4:
		var edge := PackedVector2Array()
		for p in Brush._with_end(Brush.distribute(PackedVector2Array([Frame.spot(frame, i), Frame.spot(frame, (i + 1) % 4)]), 1.0), Frame.spot(frame, (i + 1) % 4)):
			var pos := _on_screen(p)
			if pos != Vector2.INF:
				edge.append(pos)
		edges.append(edge)
	var ends := _handles_on_screen(frame)
	Frame.render(self, edges, ends, _grip.get("handle", -1), scaling * FRAME_SCALE)
	if _draft and ends[Frame.CENTER] != Vector2.INF:
		Frame.write(self, ends[Frame.CENTER], Frame.description((_grip.transform as Transform2D) * (_grip.rect as Rect2)), scaling * FRAME_SCALE)


func _paint_raised(path: PackedVector2Array, l: TerrainLine) -> void:
	var fine := Brush._with_end(Brush.distribute(path, 0.75), path[-1])
	var higher := TerrainLine.lift_along(fine, _draft, _draft_lift)
	var so_far := TerrainLine.lift_along(fine, _draft, l.lift)
	var before := Vector2.INF
	for i in fine.size():
		var here := _on_screen(fine[i], (higher[i] if higher else 0.0) - (so_far[i] if so_far else 0.0))
		if before != Vector2.INF and here != Vector2.INF:
			draw_line(before, here, Color.WHITE, 3.5 * scaling, true)
		before = here


func _draw_axes(l: TerrainLine) -> void:
	var pos := _point_in_space(point)
	var world := terrain.to_global(pos)
	if camera.is_position_behind(world):
		return
	var center := camera.unproject_position(world)
	Axes.render(self, center, Axes.tips(camera, terrain.global_transform, pos, l.has_height(), scaling), _grip.get("axis", -1), scaling)
	if _draft.is_empty() or not _grip.has("axis"):
		return
	var value: float = [pos.x, pos.y - 0.05, pos.z][_grip.axis]
	var text := ("%s %.2f m  (%+.2f)" % [Axes.NAMES[_grip.axis], value, _grip.way]).replace(".", ",")
	var font := get_theme_default_font()
	var high := int(16 * scaling)
	var slot := center + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, high).x * 0.5, (Axes.LENGTH_M + 35.0) * scaling)
	draw_string_outline(font, slot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, int(5 * scaling), Color(0, 0, 0, 0.75))
	draw_string(font, slot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, Color.WHITE)


func _draw_course(path: PackedVector2Array, color: Color, width: float) -> void:
	if path.is_empty():
		return
	var piece := PackedVector2Array()
	for p in Brush.distribute(path, 0.75) + PackedVector2Array([path[-1]]):
		var pos := _on_screen(p)
		if pos != Vector2.INF:
			piece.append(pos)
			continue
		if piece.size() > 1:
			draw_polyline(piece, color, width, true)
		piece.clear()
	if piece.size() > 1:
		draw_polyline(piece, color, width, true)

#endregion
