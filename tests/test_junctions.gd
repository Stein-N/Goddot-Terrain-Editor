extends "res://tests/test_terrain.gd"
## Checks junctions: roads, walls and rivers that hang on a shared point, move together and can be
## detached again.
## Usage: godot --headless --path . --script res://tests/test_junctions.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const S := TerrainLine.Kind.ROAD
const F := TerrainLine.Kind.RIVER


func _run() -> void:
	_check_attach()
	_check_moving()
	_check_heights_at_junction()
	_check_change()
	_check_many()
	_check_walls()
	_check_rivers()
	_check_mountain_rivers()
	_check_package()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


## Draws a line and attaches its ends where possible, just like the editor.
func _line(d: TerrainData, w: Brush.Tool, positions: Array, more := {}) -> Dictionary:
	var p := Brush.new()
	p.active_tool = w
	p.radius = 1.5
	p.ground = TerrainData.Ground.DIRT
	for what: String in more:
		p.set(what, more[what])
	var path := PackedVector2Array(positions)
	var kind: TerrainLine.Kind = Brush.LINE_KINDS.get(w, TerrainLine.Kind.ROW)
	for end_point in 2:
		var a := Lines.connection_at(d, path[-end_point], kind, p.type)
		if a:
			p.connections[end_point] = a
			path[-end_point] = a.pos
	p.begin(d, path[0])
	p.line(path)
	return p.finish()


func _road(d: TerrainData, positions: Array, more := {}) -> Dictionary:
	return _line(d, Brush.Tool.ROAD, positions, more)


## A main road from left to right with a second one joining in its middle.
func _t_junction(d: TerrainData, more := {}) -> Dictionary:
	_road(d, [Vector2(-24, 0), Vector2(24, 0)], more)
	return _road(d, [Vector2(0.4, 20), Vector2(0.6, 1.0)], more)


func _shifted(l: TerrainLine, point: int, after: Vector2) -> TerrainLine:
	var points := l.points.duplicate()
	points[point] = after
	return Lines.modified(l, points, {})


func _check_attach() -> void:
	print("Attaching")
	var d := TerrainData.create_new(64)
	_road(d, [Vector2(-24, 0), Vector2(24, 0)])
	var main := d.lines[0]
	var alone := d.ground_a.duplicate()
	var stroke := _road(d, [Vector2(0.4, 20), Vector2(0.6, 1.0)])
	var a := d.lines[0]
	var b := d.lines[1]
	_check(a.points.size() == 3 and a.points[1].distance_to(Vector2(0.6, 0)) < 0.01 and b.points[-1] == a.points[1], "A shared point appears in the middle of the road")
	_check(a.node_ref == PackedInt32Array([0, 1, 0]) and b.node_ref == PackedInt32Array([0, 1]), "Both know the junction %s %s" % [a.node_ref, b.node_ref])
	_check(Lines.at_node(d, 1) == PackedInt32Array([0, 1]), "Two lines hang there")
	# In the corner between the two, where two straight edges would leave an acute angle.
	_check(d.ground_at(Vector2(2.5, 2.0)) == TerrainData.Ground.DIRT and d.ground_at(Vector2(4.5, 4.0)) != TerrainData.Ground.DIRT, "The corners are rounded")
	_check(d.ground_at(Vector2(0.6, -2.5)) != TerrainData.Ground.DIRT, "On the opposite side the edge stays straight")
	d.write(stroke.previous)
	_check(d.lines.size() == 1 and d.lines[0] == main and d.ground_a == alone, "Undo removes the point as well")
	d.write(stroke.following)
	_check(d.lines.size() == 2 and d.lines[0].node_ref.size() == 3, "Redo")
	_road(d, [Vector2(-10, -20), Vector2(0.2, -0.6)])
	_check(d.lines[0].points.size() == 3 and Lines.at_node(d, 1).size() == 3, "A third one hits the same point")
	_road(d, [Vector2(24.3, 0.2), Vector2(24, 15)])
	_check(d.lines[0].points.size() == 3 and d.lines[0].node_ref[2] == 2 and d.lines[3].node_ref[0] == 2, "Attaching at an end works too")
	var remote := Lines.connection_at(d, Vector2(-12, 5), S)
	_check(remote.is_empty() and Lines.connection_at(d, Vector2(-12, 0.5), F).is_empty(), "Too far away or another kind: no connection")


func _check_moving() -> void:
	print("Moving")
	var d := TerrainData.create_new(64)
	_t_junction(d)
	_road(d, [Vector2(-10, -20), Vector2(0.2, -0.6)])
	var heights := d.heights.duplicate()
	var ground := d.ground_a.duplicate()
	var lines := d.lines.duplicate()
	var e := Lines.change(d, 1, _shifted(d.lines[1], 1, Vector2(5, 4)))
	_check(d.lines.all(func(l: TerrainLine) -> bool: return l.points[l.node_ref.find(1)] == Vector2(5, 4)), "All three move along")
	_check(d.lines[0].points[0] == lines[0].points[0] and d.lines[0].points[-1] == lines[0].points[-1] and d.lines[2].points[0] == lines[2].points[0], "Their other points stay")
	_check(d.ground_at(Vector2(5, 4)) == TerrainData.Ground.DIRT and d.ground_at(Vector2(0.6, 0)) != TerrainData.Ground.DIRT, "Grass grows again at the old place")
	d.write(e.previous)
	_check(d.heights == heights and d.ground_a == ground and d.lines == lines, "One undo for all")
	d.write(e.following)
	e = Lines.change(d, 0, _shifted(d.lines[0], 1, lines[0].points[1]))
	_check(d.ground_a == ground, "Moved back, everything looks as before")
	# A road that was painted over must not reappear.
	var way := d.lines[2]
	for i in way.ground_positions.size():
		var spot := Lines._from_pos(way.ground_positions[i], d.points())
		for c in 4:
			d.ground_a[spot * 4 + c] = 0
			d.ground_b[spot * 4 + c] = 0
	if not Lines.alive(d, d.lines[2]):
		Lines.change(d, 1, _shifted(d.lines[1], 0, Vector2(3, 20)))
		_check(d.ground_at(Vector2(-7, -14)) != TerrainData.Ground.DIRT, "Roads that were painted over do not come back")


func _check_heights_at_junction() -> void:
	print("Height")
	for drop: Array in [["on the slope", 0.12], ["on the steep slope", 0.3]]:
		var d := TerrainData.create_new(64)
		var n := d.points()
		for i in d.heights.size():
			d.heights[i] = (i % n) * 0.5 * drop[1] + (i / n) * 0.5 * drop[1] * 0.5
		_road(d, [Vector2(-24, 0), Vector2(24, 0)])
		var center := d.height_at(Vector2(0.6, 0))
		_road(d, [Vector2(0.6, 20), Vector2(0.6, 1.0)])
		_check(absf(d.height_at(Vector2(0.6, 0)) - center) < 0.01, "%s: The main road keeps its height" % drop[0].capitalize())
		var step_height := 0.0
		for k in 60: # On the way from one to the other.
			var p := Vector2(0.6, k * 0.25)
			step_height = maxf(step_height, absf(d.height_at(p) - d.height_at(p + Vector2(0, 0.25))))
		_check(step_height < 0.25, "  No step when turning in (at most %.2f m over 25 cm)" % step_height)
	var d := TerrainData.create_new(64)
	_t_junction(d)
	var lift := PackedFloat32Array([0, 1.5])
	Lines.change(d, 1, Lines.modified(d.lines[1], d.lines[1].points, {}, lift))
	_check(is_equal_approx(d.lines[0].lift_of(1), 1.5) and absf(d.height_at(Vector2(0.6, 0)) - 1.5) < 0.1, "Raising the junction raises both (%.2f m)" % d.height_at(Vector2(0.6, 0)))


func _check_change() -> void:
	print("Dragging, detaching, deleting")
	var d := TerrainData.create_new(64)
	_road(d, [Vector2(-24, 0), Vector2(24, 0)])
	var main := d.ground_a.duplicate()
	_road(d, [Vector2(0, 24), Vector2(0, 10)])
	var free_slot := d.lines[0]
	var create_new := _shifted(d.lines[1], 1, Vector2.ZERO)
	var connection := Lines.connection_at(d, Vector2(0.3, 0.8), S, null, 1)
	create_new.points[1] = connection.pos
	var e := Lines.change(d, 1, create_new, -1, Lines.attach_ends(d, 1, create_new, 1, connection))
	_check(d.lines[0].junction_of(1) == 1 and d.lines[1].junction_of(1) == 1 and e.spot == 1, "An end can be attached later")
	d.write(e.previous)
	_check(d.lines[0] == free_slot, "Undo detaches both")
	d.write(e.following)
	Lines.change(d, 1, Lines.detached(d.lines[1], 1))
	Lines.change(d, 1, _shifted(d.lines[1], 1, Vector2(6, 9)))
	_check(d.lines[0].points[1].distance_to(Vector2(0.3, 0)) < 0.01, "Once detached, the other one no longer moves along")
	Lines.change(d, 1, null)
	_check(d.lines.size() == 1 and d.ground_a == main, "After deleting, the main road stays as it was")
	d = TerrainData.create_new(64)
	_t_junction(d)
	Lines.change(d, 0, null)
	_check(d.lines.size() == 1 and d.ground_at(Vector2(0.5, 10)) == TerrainData.Ground.DIRT and d.ground_at(Vector2(-10, 0)) != TerrainData.Ground.DIRT, "Without the main road the other one is left alone")
	_check(d.ground_at(Vector2(3, 1.6)) != TerrainData.Ground.DIRT, "  and its corners are gone")
	# Insert and delete points, connect.
	d = TerrainData.create_new(64)
	_t_junction(d)
	var points := d.lines[0].points.duplicate()
	points.insert(1, Vector2(-12, 3))
	Lines.change(d, 0, Lines.modified(d.lines[0], points, {}))
	_check(d.lines[0].node_ref == PackedInt32Array([0, 0, 1, 0]), "A new point before it does not shift the junction")
	_road(d, [Vector2(27, 0), Vector2(31, 6)])
	Lines.connect_to(d, 2, 0)
	var whole_items: TerrainLine = d.lines.filter(func(l: TerrainLine) -> bool: return l.points.size() > 2)[0]
	_check(d.lines.size() == 2 and whole_items.node_ref.count(1) == 1 and whole_items.points[whole_items.node_ref.find(1)].distance_to(Vector2(0.6, 0)) < 0.01, "Connecting to a third road keeps the junction")


func _check_many() -> void:
	print("Network")
	var d := TerrainData.create_new(64)
	_road(d, [Vector2(-20, -10), Vector2(20, -10)])
	_road(d, [Vector2(-20, 10), Vector2(20, 10)])
	_road(d, [Vector2(0, -10), Vector2(0, 10)])
	_check(d.lines[2].node_ref == PackedInt32Array([1, 2]), "A road between two others hangs on both")
	_road(d, [Vector2(-10, -10), Vector2(-10, 10)])
	var number_ids := {}
	for l in d.lines:
		for k in l.node_ref:
			number_ids[k] = number_ids.get(k, 0) + 1
	number_ids.erase(0)
	_check(number_ids.size() == 4 and number_ids.values().all(func(z: int) -> bool: return z == 2), "Four junctions, two lines each")
	# Dragging one junction onto another makes them one.
	var create_new := _shifted(d.lines[2], 0, Vector2(-10, -10))
	var connection := Lines.connection_at(d, Vector2(-10, -10), S, null, 2, 1)
	_check(connection.get("index", -1) == 3, "While dragging, only lines that do not move along count")
	create_new.points[0] = connection.pos
	var previous := d.lines.size()
	Lines.change(d, 2, create_new, -1, Lines.attach_ends(d, 2, create_new, 0, connection))
	var one: int = d.lines.filter(func(l: TerrainLine) -> bool: return l.points.has(Vector2(0, 10)) and l.points.size() == 2)[0].node_ref[0]
	_check(d.lines.size() == previous and Lines.at_node(d, one).size() >= 3, "Two junctions become one")


func _check_walls() -> void:
	print("Walls")
	for name_: String in ["2b_brick_wall", "2_fence", "1_hedge", "6_jetty"]:
		var d := TerrainData.create_new(64)
		var more := { type = _type(name_), spacing = 1.0 }
		_line(d, Brush.Tool.ROW, [Vector2(-10, 0), Vector2(10, 0)], more)
		_line(d, Brush.Tool.ROW, [Vector2(3.3, 12), Vector2(3.2, 0.5)], more)
		_line(d, Brush.Tool.ROW, [Vector2(-4, -9), Vector2(3.4, -0.3)], more)
		var parts: PackedFloat32Array = d.objects[0]
		var good := d.lines.size() == 3 and Lines.at_node(d, 1).size() == 3 and d.lines[0].points.size() == 3
		var on := d.lines[0].points[1] if good else Vector2.INF
		for k in [1, 2]:
			if good:
				var o := d.lines[k].objects
				good = Lines._ends(o.slice(o.size() - 6))[1].distance_to(on) < 0.05
		_check(good, "%s: Three meet in one point" % name_)
		var before := parts.duplicate()
		var e := Lines.change(d, 1, _shifted(d.lines[1], 1, Vector2(1, 3)))
		_check(e and d.lines.all(func(l: TerrainLine) -> bool: return l.points[l.node_ref.find(1)] == Vector2(1, 3)), "  and move together")
		d.write(e.previous)
		_check(d.objects[0] == before, "  Undo")


func _check_rivers() -> void:
	print("Rivers")
	var FL := Brush.Tool.RIVER
	for drop: Array in [["Mouth", [Vector2(-6, 22), Vector2(0, 1)]], ["Fork", [Vector2(0, 1), Vector2(16, 20)]]]:
		var d := TerrainData.create_new(64)
		var n := d.points()
		for i in d.heights.size(): # Drops slightly to the right.
			d.heights[i] = 4.0 - (i % n) * 0.5 * 0.04
		_line(d, FL, [Vector2(-28, 0), Vector2(28, 0)], { depth = 1.0, current = 1.5 })
		_line(d, FL, drop[1], { depth = 1.0, current = 1.5 })
		_check(d.lines.size() == 2 and Lines.at_node(d, 1).size() == 2, "%s: Both are connected" % drop[0])
		_check_water(d, drop[1])
		var node_ref := d.lines[1].node_ref.find(1)
		var e := Lines.change(d, 1, _shifted(d.lines[1], node_ref, Vector2(4, 5)))
		_check(e and d.lines.all(func(l: TerrainLine) -> bool: return l.points[l.node_ref.find(1)] == Vector2(4, 5)) and d.water_at(Vector2(4, 5)) > TerrainData.NO_WATER, "  They move together")
		var positions: Array = Array(d.lines[1].points)
		_check_water(d, positions)
	# An arm that splits off and rejoins further down.
	var d := TerrainData.create_new(64)
	var n := d.points()
	for i in d.heights.size():
		d.heights[i] = 4.0 - (i % n) * 0.5 * 0.04
	_line(d, FL, [Vector2(-28, 0), Vector2(28, 0)], { depth = 1.0, current = 1.5 })
	_line(d, FL, [Vector2(-14, 0), Vector2(-4, 12), Vector2(6, 12), Vector2(15, 0)], { depth = 1.0, current = 1.5 })
	_check(d.lines[1].junction_of(0) == 1 and d.lines[1].junction_of(d.lines[1].points.size() - 1) == 2, "Island: The arm is attached at both ends")
	_check_water(d, [Vector2(-14, 0), Vector2(-4, 12), Vector2(6, 12), Vector2(15, 0)])
	var s := d.current_toward(d._nearest_point(Vector2(1, 12)))
	_check(s.x > 0.2, "  Both arms flow in the same direction (%s)" % s)


## On the mountain both fall over steps. Neither may run dry, and nothing flows uphill.
func _check_mountain_rivers() -> void:
	print("Rivers on the mountain")
	for drop: Array in [["Mouth", [Vector2(-22, 16), Vector2(-8, 10), Vector2(4, 0.5)]], ["Fork", [Vector2(-6, 0.5), Vector2(6, 9), Vector2(20, 14)]]]:
		var d := TerrainData.create_new(64)
		var n := d.points()
		for i in d.heights.size():
			d.heights[i] = 14.0 - (i % n) * 0.5 * 0.22
		var more := { depth = 1.0, current = 1.5 }
		_line(d, Brush.Tool.RIVER, [Vector2(-28, 0), Vector2(28, 0)], more)
		_line(d, Brush.Tool.RIVER, drop[1], more)
		for rounding in 2:
			var dry := 0
			var up := 0.0
			for l in d.lines:
				var before := NAN
				for p in Brush.distribute(l.path_course(), 0.5):
					var w := d.water_at(p)
					dry += int(w <= TerrainData.NO_WATER)
					if not is_nan(before):
						up = maxf(up, w - before)
					before = w
			_check(d.lines.size() == 2 and dry == 0 and up < 0.12, "%s%s: water everywhere, uphill nowhere (dry %d, %.2f m)" % [drop[0], ", shifted" if rounding else "", dry, up])
			if rounding == 0:
				var spot := d.lines[1].node_ref.find(1)
				Lines.change(d, 1, _shifted(d.lines[1], spot, d.lines[1].points[spot] + Vector2(1, 3)))


## There is water everywhere along the course, without a step.
func _check_water(d: TerrainData, positions: Array) -> void:
	var dry := 0
	var step_height := 0.0
	var before := NAN
	for p in Brush.distribute(TerrainLine.curve(PackedVector2Array(positions)), 0.5):
		var w := d.water_at(p)
		if w <= TerrainData.NO_WATER:
			dry += 1
			continue
		if not is_nan(before):
			step_height = maxf(step_height, absf(w - before))
		before = w
	_check(dry == 0 and step_height < 0.12, "  Continuous water without a step (dry %d, step %.2f m)" % [dry, step_height])


func _check_package() -> void:
	print("Journey to the tablet and back")
	var d := TerrainData.create_new(64)
	_t_junction(d)
	var back := Package._build_map(bytes_to_var(var_to_bytes(Package._read_map(d))), Package.all_types([d] as Array[TerrainData]))
	_check(back.error == "" and back.data.lines[0].node_ref == d.lines[0].node_ref and back.data.lines[1].node_ref == d.lines[1].node_ref, "The junction is preserved")
