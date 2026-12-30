@tool
extends Control
## "Edit line" in Godot and on the tablet: choose rivers, roads and rows, drag, insert and delete their points.
##
## plugin.gd and web_editor.gd pass on the pointer and take care of undo. On the tablet this draws itself, in Godot
## draw_on() draws it over the 3D view.

signal chosen ## Another line or point is selected, or the selected one has changed.
signal changed(result: Dictionary, previous_index: int, action: String) ## Comes from terrain_lines.gd, for undo.
signal reported(text: String)
signal redraw

const Brush := preload("terrain_brush.gd")
const Lines := preload("terrain_lines.gd")
const Docking := preload("terrain_docking.gd")
const Axes := preload("terrain_axes.gd")
const Frame := preload("terrain_line_frame.gd")
const COLORS := { TerrainLine.Kind.RIVER: Color(0.45, 0.8, 1.0), TerrainLine.Kind.ROAD: Color(1.0, 0.85, 0.55), TerrainLine.Kind.ROW: Color(1.0, 0.55, 0.35) }
const COLOR_POINT := Color(1.0, 0.82, 0.3)
const COLOR_JUNCTION := Color(0.45, 1.0, 0.45)
const LIFT_MAX := 30.0 ## How far a point can be dragged above or below the ground at most.
const SNAP := 0.5 ## Snapping moves in steps of this many meters.

var terrain: TerrainWorld
var camera: Camera3D
var scaling := 1.0
var handle_size := 1.0 ## How much larger the handles are than in Godot, for pen and finger.
var reach := 1.0 ## The same for how far beside something still counts as a hit.
var snaps := false
var on := false: set = _set_on
var existing := PackedInt32Array() ## Indices of all lines that are still on the map.
var index := -1 ## The selected line.
var point := -1 ## The selected point on it.
var connects := false ## The next line chosen is attached to the selected one.
var docking: Docking ## For TerrainConnectors.

var _draft := PackedVector2Array() ## The points while something is being dragged.
var _draft_lift := PackedFloat32Array() ## How far each of them lies above the ground.
var _junction := {} ## Where the dragged point snaps to another line: { index, pos }.
## Since the press: { mouse, insert, offset } for a point, "insert" is where a new one belongs or -1. On an axis
## { mouse, insert, axis, pos, from, moved }, on the frame { mouse, insert, handle, rect, height, from, transform }.
var _grip := {}
var _hovered := { line = -1, axis = -1, handle = -1 } ## Under the mouse, only in Godot.


func _set_on(value: bool) -> void:
	on = value
	connects = false
	choose(-1)
	read()


## Collects which lines still exist. After every change to the map.
func read() -> void:
	existing.clear()
	if on and terrain and terrain.data:
		var before := selected() # Indices can shift, but the same line stays selected.
		Lines.arrange_rows(terrain.data, terrain.length_of)
		index = terrain.data.lines.find(before) if before else -1
		for i in terrain.data.lines.size():
			if Lines.alive(terrain.data, terrain.data.lines[i]):
				existing.append(i)
	if not existing.has(index):
		index = -1
	if index < 0 or point >= selected().points.size():
		point = -1
	chosen.emit()
	_redraw()


func selected() -> TerrainLine:
	return terrain.data.lines[index] if index >= 0 and terrain and terrain.data and index < terrain.data.lines.size() else null


func choose(line: int, at_point := -1) -> void:
	connects = false
	index = line
	point = at_point
	_let_go()
	chosen.emit()
	_redraw()


## This many lines are joined at the selected point.
func lines_at_point() -> int:
	return Lines.at_node(terrain.data, selected().junction_of(point)).size() if selected() else 0


func is_dragging() -> bool:
	return not _grip.is_empty()


func _let_go() -> void:
	_grip = {}
	_junction = {}
	_draft.clear()


func _redraw() -> void:
	queue_redraw()
	redraw.emit()


#region Changing

## Replaces the selected line, null deletes it.
func assign(line: TerrainLine, attached := {}) -> void:
	if selected():
		_adopt(Lines.change(terrain.data, index, line, -1, attached), "Edit line" if line else "Delete line")


func apply_settings(settings: Dictionary) -> void:
	if selected():
		assign(Lines.modified(selected(), selected().points, settings))


func delete_point() -> void:
	if point < 0:
		return
	var shorter := Lines.without_point(selected(), point)
	if shorter == null:
		reported.emit("A %s needs %s points. Delete the whole line instead." % (["closed line", "three"] if selected().is_closed() else ["line", "two"]))
		return
	point = -1
	_let_go()
	assign(shorter)


## Detaches the selected point from its junction.
func detach() -> void:
	if selected() and selected().junction_of(point):
		assign(Lines.detached(selected(), point))


func _connect_with(other: int) -> void:
	var lines := terrain.data.lines
	if other < 0 or other == index or not Lines.go_together(lines[other], lines[index]):
		reported.emit("Choose another line of the same kind on the same map, for example two rivers or two walls.")
		return
	connects = false
	point = -1
	_adopt(Lines.connect_to(terrain.data, index, other), "Connect lines")


func _adopt(result: Dictionary, action: String) -> void:
	_let_go()
	if result.is_empty():
		reported.emit("The line cannot be drawn this way; it is too short or lies outside the map.")
	else:
		var previous := index
		index = result.spot
		changed.emit(result, previous, action)
	read()

#endregion

#region Pointer

## Returns false if there is nothing there. Then the pointer may move the camera.
func grab(mouse: Vector2) -> bool:
	_grip = {}
	if connects and selected():
		_connect_with(_line_at(mouse)[0])
		return true
	if selected():
		var points := selected().points
		var next := 13.0 * scaling * reach
		var hit := -1
		for i in points.size():
			var spacing := _on_screen(points[i]).distance_to(mouse)
			if spacing < next:
				next = spacing
				hit = i
		var axis := _axis_at(mouse)
		if axis >= 0 and (hit < 0 or (hit == point and next > 8.0 * scaling * handle_size)):
			var pos := _point_in_space(point)
			var from := Axes.way(camera, terrain.global_transform, pos, axis, mouse)
			if not is_nan(from):
				_grip = { mouse = mouse, insert = -1, axis = axis, pos = pos, from = from, moved = 0.0 }
				_redraw()
				return true
		if hit >= 0:
			point = hit
			_grip = { mouse = mouse, insert = -1, offset = points[hit] - _ground_below(mouse) }
			chosen.emit()
			_redraw()
			return true
		if _grab_frame(mouse):
			return true
	var found := _line_at(mouse)
	if found[0] < 0 or found[0] != index:
		choose(found[0])
		return found[0] >= 0
	point = -1
	# A new point is only added here once the user drags.
	_grip = { mouse = mouse, insert = _place_between(found[1]), offset = (found[1] as Vector2) - _ground_below(mouse) }
	chosen.emit()
	_redraw()
	return true


## A handle of the frame around a closed line moves it or makes it larger or smaller.
func _grab_frame(mouse: Vector2) -> bool:
	var frame := _frame()
	var handle := Frame.hit(_handles_on_screen(frame), mouse, scaling * handle_size)
	if handle < 0:
		return false
	var height := _surface(Frame.spot(frame, handle))
	var from := Frame.below(camera, terrain.global_transform, height, mouse)
	if from == Vector2.INF:
		return false
	point = -1 # Otherwise its axes would be in the way.
	_grip = { mouse = mouse, insert = -1, handle = handle, rect = Frame.bounds(selected().path_course()), height = height, from = from, transform = Transform2D.IDENTITY }
	chosen.emit()
	_redraw()
	return true


func drag(mouse: Vector2) -> void:
	if _grip.is_empty():
		return
	if _draft.is_empty():
		if mouse.distance_to(_grip.mouse) < 5.0 * scaling:
			return # Just a click, no drag.
		_draft = selected().points.duplicate()
		_draft_lift.clear()
		for i in _draft.size():
			_draft_lift.append(selected().lift_of(i))
		if _grip.insert >= 0:
			point = _grip.insert
			# It starts at half the height between its neighbors.
			_draft_lift.insert(point, (_draft_lift[point - 1] + _draft_lift[point]) * 0.5)
			_draft.insert(point, Vector2.ZERO)
	if _grip.has("handle"):
		var here := Frame.below(camera, terrain.global_transform, _grip.height, mouse)
		if here != Vector2.INF:
			_grip.transform = Frame.transform(_grip.rect, _grip.handle, here - _grip.from, terrain.data.size, snaps)
			_draft = (_grip.transform as Transform2D) * selected().points
	elif _grip.has("axis"):
		_drag_at_axis(mouse)
	else:
		var pos := _ground_below(mouse)
		if pos != Vector2.INF:
			var half := Vector2.ONE * terrain.data.size * 0.5
			pos += _grip.offset
			_draft[point] = (pos.snapped(Vector2.ONE * SNAP) if snaps else pos).clamp(-half, half)
			_snap_point()
	_redraw()


## Lets the dragged point snap to a connector or another line.
func _snap_point() -> void:
	var l := selected()
	_junction = {}
	var end := -1
	if not l.is_closed() and (point == 0 or point == _draft.size() - 1):
		end = int(point > 0)
	var held: Vector2 = docking.hold_end(terrain, _draft[point], l, end) if docking else Vector2.INF
	if held != Vector2.INF:
		_draft[point] = held
	elif Lines.can_attach(l, _draft, point):
		_junction = Lines.connection_at(terrain.data, _draft[point], l.kind, l.type, index, l.nodes_for(_draft)[point] if l.node_ref else 0)
		if _junction:
			_draft[point] = _junction.pos
	Lines.hold_together(l, _draft, _draft_lift, point)


func _drag_at_axis(mouse: Vector2) -> void:
	var distance := Axes.way(camera, terrain.global_transform, _grip.pos, _grip.axis, mouse)
	if is_nan(distance):
		return
	distance -= _grip.from
	if snaps:
		distance = snappedf(distance, SNAP)
	var l := selected()
	var half := terrain.data.size * 0.5
	var pos := l.points[point]
	match _grip.axis:
		0:
			pos.x = clampf(pos.x + distance, -half, half)
			distance = pos.x - l.points[point].x
		1:
			_draft_lift[point] = clampf(l.lift_of(point) + distance, -LIFT_MAX, LIFT_MAX)
			distance = _draft_lift[point] - l.lift_of(point)
		2:
			pos.y = clampf(pos.y + distance, -half, half)
			distance = pos.y - l.points[point].y
	_draft[point] = pos
	Lines.hold_together(l, _draft, _draft_lift, point)
	_grip.moved = distance


func release() -> void:
	var lifted := _drags_height()
	var transform_: Variant = _grip.get("transform")
	var points := _draft.duplicate()
	var lift := _draft_lift.duplicate()
	var junction := _junction
	_let_go()
	if points.is_empty():
		return
	if transform_ != null:
		if transform_ != Transform2D.IDENTITY:
			assign(Lines.reshaped(selected(), transform_))
		_redraw()
		return
	var line := Lines.modified(selected(), points, {}, lift)
	if docking:
		docking.link_ends(terrain, line)
	assign(line, Lines.attach_ends(terrain.data, index, line, point, junction) if junction and point >= 0 else {})
	if lifted and point >= 0 and absf(selected().lift_of(point) - lift[point]) > 0.05:
		reported.emit("In a lake or another river, that water determines the height. Next to it the point can be moved freely.")


## Forgets what is being dragged, for example because a second finger moves the camera.
func discard() -> void:
	_let_go()
	read()


## Highlights what the mouse is over.
func hover(mouse: Vector2) -> void:
	var axis := _axis_at(mouse)
	var handle := Frame.hit(_handles_on_screen(_frame()), mouse, scaling * handle_size) if axis < 0 else -1
	var now := { line = _line_at(mouse)[0] if axis < 0 and handle < 0 else -1, axis = axis, handle = handle }
	if now != _hovered:
		_hovered = now
		_redraw()

#endregion

#region Positions

func _drags_height() -> bool:
	return not _draft.is_empty() and _grip.get("axis", -1) == 1


## The frame around the selected line on the map, or an empty one if the line is not closed.
func _frame() -> Rect2:
	if selected() == null or not selected().is_closed():
		return Rect2()
	var rect := Frame.bounds(selected().path_course())
	if _grip.has("handle"):
		rect = (_grip.transform as Transform2D) * (_grip.rect as Rect2)
	return Frame.around(camera, terrain.global_transform, rect, selected().radius(), _surface(rect.get_center()), scaling * handle_size)


func _handles_on_screen(frame: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if frame.has_area():
		for i in Frame.HANDLES.size():
			out.append(_on_screen(Frame.spot(frame, i)))
	return out


## Where a point of the selected line currently lies, including the new height while dragging.
func _point_in_space(i: int) -> Vector3:
	var pos := _draft[i] if _draft else selected().points[i]
	return Vector3(pos.x, _surface(pos) + (_draft_lift[i] - selected().lift_of(i) if _drags_height() else 0.0), pos.y)


## Axis of the selected point under the pointer, or -1.
func _axis_at(mouse: Vector2) -> int:
	if selected() == null or point < 0:
		return -1
	var pos := _point_in_space(point)
	if camera.is_position_behind(terrain.to_global(pos)):
		return -1
	return Axes.hit(camera.unproject_position(terrain.to_global(pos)), Axes.tips(camera, terrain.global_transform, pos, selected().has_height(), scaling), mouse, scaling * reach)


## Position on the map under the pointer, or Vector2.INF.
func _ground_below(mouse: Vector2) -> Vector2:
	var to_map := terrain.global_transform.affine_inverse()
	var from := to_map * camera.project_ray_origin(mouse)
	var direction := (to_map.basis * camera.project_ray_normal(mouse)).normalized()
	var hit := terrain.data.ray(from, direction)
	if hit == Vector3.INF:
		return Vector2.INF
	# Over water the surface counts, otherwise the point jumps sideways at the shore.
	var level := terrain.data.water_at(Vector2(hit.x, hit.z))
	if level > hit.y and direction.y < -0.01:
		hit = from + direction * ((level - from.y) / direction.y)
	return Vector2(hit.x, hit.z)


## Height of ground or water, slightly above it.
func _surface(pos: Vector2) -> float:
	return maxf(terrain.data.height_at(pos), terrain.data.water_at(pos)) + 0.05


func _on_screen(pos: Vector2, higher := 0.0) -> Vector2:
	var world := terrain.to_global(Vector3(pos.x, _surface(pos) + higher, pos.y))
	return Vector2.INF if camera.is_position_behind(world) else camera.unproject_position(world)


## Nearest line under the pointer: [index or -1, position on the map]. The selected one takes precedence, otherwise the topmost.
func _line_at(mouse: Vector2) -> Array:
	var best := [-1, Vector2.ZERO]
	var next := 10.0 * scaling * reach
	for i in existing:
		var path := Brush.distribute(terrain.data.lines[i].path_course(), 1.0)
		path.append(terrain.data.lines[i].points[-1])
		var before := Vector2.INF
		for k in path.size():
			var here := _on_screen(path[k])
			if before != Vector2.INF and here != Vector2.INF:
				var at := Geometry2D.get_closest_point_to_segment(mouse, before, here)
				var spacing := at.distance_to(mouse) - (3.0 * scaling * reach if i == index else 0.0)
				if spacing <= next:
					next = spacing
					best = [i, path[k - 1].lerp(path[k], before.distance_to(at) / maxf(before.distance_to(here), 0.01))]
			before = here
	return best


## Between which points a new one at this position belongs.
func _place_between(pos: Vector2) -> int:
	var points := selected().points
	var path := selected().path_course()
	# Counted along the path, because in bends it runs beside the straight connection between two points.
	var here := _nearest_in(path, pos, 0)
	var reached := 0
	for i in range(1, points.size()):
		reached = _nearest_in(path, points[i], reached)
		if reached >= here:
			return i
	return points.size() - 1


static func _nearest_in(path: PackedVector2Array, pos: Vector2, from: int) -> int:
	var best := from
	for i in range(from, path.size()):
		if path[i].distance_squared_to(pos) < path[best].distance_squared_to(pos):
			best = i
	return best

#endregion

#region Drawing

func _draw() -> void:
	draw_on(self)


func draw_on(canvas: Control) -> void:
	if not on or camera == null:
		return
	for i in existing:
		if i != index and i < terrain.data.lines.size():
			var hovered: bool = i == _hovered.line
			_draw_course(canvas, terrain.data.lines[i].path_course(), Color(COLORS[terrain.data.lines[i].kind], 1.0 if hovered else 0.75), (4.0 if hovered else 2.0) * handle_size)
	var l := selected()
	if l == null:
		return
	if connects and _hovered.line in existing and _hovered.line != index and Lines.go_together(terrain.data.lines[_hovered.line], l):
		# Show in advance what it will become.
		_draw_course(canvas, Lines.linked(l, terrain.data.lines[_hovered.line]).path_course(), Color(0.55, 1.0, 0.5), 6.0)
	var points := _draft if _draft else l.points
	var path := l.course_through(_draft) if _draft and _draft != l.points else l.path_course()
	if _grip.has("handle"):
		path = (_grip.transform as Transform2D) * l.path_course()
	elif _draft and docking:
		var planned := Lines.modified(l, _draft, {})
		if docking.link_ends(terrain, planned):
			path = planned.path_course()
	if _draft and l.node_ref: # What moves along at a junction.
		var with := Lines.pulled_along(terrain.data, terrain.data.lines, index, Lines.modified(l, _draft, {}, _draft_lift))
		for k: int in with:
			if k != index:
				_draw_course(canvas, with[k].path_course(), Color(1, 1, 1, 0.6), 2.5)
	for side: float in [-1.0, 1.0]:
		_draw_course(canvas, Brush._displace(path, l.radius() * side), Color(COLORS[l.kind], 0.6), 1.5)
	if _drags_height():
		_draw_course(canvas, path, Color(1, 1, 1, 0.35), 2.0)
		_draw_raised(canvas, path, l)
	else:
		_draw_course(canvas, path, Color.WHITE, 3.5)
	_draw_frame(canvas)
	if point >= 0:
		_draw_axes(canvas, l)
	var size_ := scaling * handle_size
	for i in points.size() - int(l.is_closed()): # There the last one lies on the first.
		var pos := _on_screen(points[i], _point_in_space(i).y - _surface(points[i]))
		if pos == Vector2.INF:
			continue
		var is_chosen := i == point or (i == 0 and l.is_closed() and point == points.size() - 1)
		canvas.draw_circle(pos, 8.0 * size_, Color(0.1, 0.1, 0.1, 0.8))
		canvas.draw_circle(pos, 6.0 * size_, COLOR_POINT if is_chosen else COLORS[l.kind])
		if (_junction and i == point) or (points.size() == l.points.size() and l.junction_of(i)):
			canvas.draw_arc(pos, 9.5 * size_, 0.0, TAU, 24, COLOR_JUNCTION, 2.0 * size_, true)


func _draw_frame(canvas: Control) -> void:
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
	var handles := _handles_on_screen(frame)
	Frame.render(canvas, edges, handles, _grip.get("handle", _hovered.handle if _grip.is_empty() else -1), scaling * handle_size)
	if _draft and handles[Frame.CENTER] != Vector2.INF:
		Frame.write(canvas, handles[Frame.CENTER], Frame.description((_grip.transform as Transform2D) * (_grip.rect as Rect2)), scaling * handle_size)


## Where the line will go when a point is being raised or lowered.
func _draw_raised(canvas: Control, path: PackedVector2Array, l: TerrainLine) -> void:
	var fine := Brush._with_end(Brush.distribute(path, 0.75), path[-1])
	var planned := TerrainLine.lift_along(fine, _draft, _draft_lift)
	var current := TerrainLine.lift_along(fine, _draft, l.lift)
	var before := Vector2.INF
	for i in fine.size():
		var here := _on_screen(fine[i], (planned[i] if planned else 0.0) - (current[i] if current else 0.0))
		if before != Vector2.INF and here != Vector2.INF:
			canvas.draw_line(before, here, Color.WHITE, 3.5 * scaling, true)
		before = here


func _draw_axes(canvas: Control, l: TerrainLine) -> void:
	var pos := _point_in_space(point)
	var world := terrain.to_global(pos)
	if camera.is_position_behind(world):
		return
	var center := camera.unproject_position(world)
	Axes.render(canvas, center, Axes.tips(camera, terrain.global_transform, pos, l.has_height(), scaling), _grip.get("axis", _hovered.axis if _grip.is_empty() else -1), scaling)
	if _draft.is_empty() or not _grip.has("axis"):
		return
	var value: float = [pos.x, pos.y - 0.05, pos.z][_grip.axis]
	var text := ("%s %.2f m  (%+.2f)" % [Axes.NAMES[_grip.axis], value, _grip.moved]).replace(".", ",")
	var font := canvas.get_theme_default_font()
	var font_size := int(15 * scaling)
	# Below the axes so that no arrow runs through the number.
	var at := center + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * 0.5, (Axes.LENGTH_M + 35.0) * scaling)
	canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, int(5 * scaling), Color(0, 0, 0, 0.75))
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)


func _draw_course(canvas: Control, path: PackedVector2Array, color: Color, width: float) -> void:
	if path.is_empty():
		return
	var piece := PackedVector2Array()
	for p in Brush.distribute(path, 0.75) + PackedVector2Array([path[-1]]):
		var pos := _on_screen(p)
		if pos != Vector2.INF:
			piece.append(pos)
			continue
		if piece.size() > 1:
			canvas.draw_polyline(piece, color, width * scaling, true)
		piece.clear()
	if piece.size() > 1:
		canvas.draw_polyline(piece, color, width * scaling, true)

#endregion
