extends "res://tests/test_terrain.gd"
## Checks shapes that are not filled: rings and rectangles made of hedges, walls, roads and rivers. They have to stay closed
## and keep their shape when they are enlarged, reduced, moved or edited point by point.
## Usage: godot --headless --path . --script res://tests/test_outlines.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const Frame := preload("res://addons/terrain_editor/terrain_line_frame.gd")
const S := TerrainData.STEP_SIZE


func _run() -> void:
	_check_shapes()
	_check_rows_around()
	_check_plants()
	_check_roads()
	_check_rivers()
	_check_river_on_slope()
	_check_river_network()
	_check_reshaping()
	_check_points()
	_check_junctions()
	_check_frame()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _outline(p: Brush, d: TerrainData, a: Vector2, b: Vector2, angular := false) -> Dictionary:
	p.outline = TerrainLine.outline(a, b, angular)
	var path := TerrainLine.curve(p.outline.points, p.outline.corners)
	p.begin(d, path[0])
	p.line(path)
	var stroke := p.finish()
	p.outline = {}
	return stroke


## Largest gap between neighboring parts, all the way round.
func _opening(parts: PackedFloat32Array) -> float:
	var out := 0.0
	for i in range(0, parts.size(), S):
		var k := (i + S) % parts.size()
		out = maxf(out, Lines._ends(parts.slice(i, i + S))[1].distance_to(Lines._ends(parts.slice(k, k + S))[0]))
	return out


## How far the curve deviates from the ellipse, as a fraction of its size.
func _deviation(path: PackedVector2Array, center: Vector2, half: Vector2) -> float:
	var out := 0.0
	for p in path:
		out = maxf(out, absf(((p - center) / half).length() - 1.0))
	return out


## Rotation of the current along the course: 1 if it runs with it everywhere, -1 against it.
func _circling(d: TerrainData, l: TerrainLine) -> float:
	var path := Brush.distribute(l.path_course(), 1.0)
	var sum_total := 0.0
	for i in path.size():
		var way := path[(i + 1) % path.size()] - path[i - 1]
		var v := d.current_toward(d._nearest_point(path[i]))
		sum_total += signf(way.dot(v))
	return sum_total / path.size()


func _hill() -> TerrainData:
	var d := TerrainData.create_new(64)
	var n := d.points()
	for z in n:
		for x in n:
			d.heights[z * n + x] = (x * TerrainData.CELL - 32.0) * 0.1
	return d


func _is_wet(d: TerrainData, l: TerrainLine) -> bool:
	return Array(l.path_course()).all(func(p: Vector2) -> bool: return d.water_at(p) > TerrainData.NO_WATER)


func _check_shapes() -> void:
	print("Shapes")
	var o := TerrainLine.outline(Vector2(-10, -6), Vector2(10, 6), false)
	var path := TerrainLine.curve(o.points, o.corners)
	_check(TerrainLine.closes(path) and _deviation(path, Vector2.ZERO, Vector2(10, 6)) < 0.02, "The round one is an even ellipse (%.1f %%)" % (_deviation(path, Vector2.ZERO, Vector2(10, 6)) * 100.0))
	var kink := absf((path[1] - path[0]).angle_to(path[-1] - path[-2]))
	_check(kink < 0.2, "No kink where it closes (%.0f°)" % rad_to_deg(kink))
	o = TerrainLine.outline(Vector2(10, 6), Vector2(-10, -6), true)
	_check(TerrainLine.curve(o.points, o.corners) == PackedVector2Array([Vector2(-10, -6), Vector2(10, -6), Vector2(10, 6), Vector2(-10, 6), Vector2(-10, -6)]), "The rectangle has straight sides, no matter from where it was dragged out")


func _check_rows_around() -> void:
	print("Hedges and walls")
	for name_: String in ["1_hedge", "2b_brick_wall"]:
		for angular: bool in [false, true]:
			var d := TerrainData.create_new(64)
			var spacing := 2.0 if name_ == "1_hedge" else 1.0
			var stroke := _outline(_row(_type(name_), spacing), d, Vector2(-9, -7.3), Vector2(9, 7.3), angular)
			var l := d.lines[0] if d.lines else null
			_check(l and l.is_closed() and l.points.size() == (5 if angular else 9) and l.objects == d.objects[0] and Lines.alive(d, l), "%s, %s: one closed line" % [name_, "rectangle" if angular else "ring"])
			_check(_opening(l.objects) < 0.02, "  No gap all the way round (%.3f m)" % _opening(l.objects))
			if angular:
				var hits := 0
				for i in range(0, l.objects.size(), S):
					hits += int(l.points.has(Lines._ends(l.objects.slice(i, i + S))[0].snappedf(0.001)) or Array(l.points).any(func(p: Vector2) -> bool: return p.distance_to(Lines._ends(l.objects.slice(i, i + S))[0]) < 0.01))
				_check(hits == 4, "  A part starts exactly at each corner")
			d.write(stroke.previous)
			_check(d.lines.is_empty() and d.objects.all(func(list: PackedFloat32Array) -> bool: return list.is_empty()), "  Undo")
	var d := TerrainData.create_new(64)
	_drag(_row(_type("1_hedge"), 2.0), d, Vector2(9.4, 0), Vector2(20, 0))
	_outline(_row(_type("1_hedge"), 2.0), d, Vector2(-9, -9), Vector2(9, 9))
	_check(d.lines[1].is_closed() and _deviation(d.lines[1].path_course(), Vector2.ZERO, Vector2(9, 9)) < 0.02, "A hedge next to it does not pull the ring out of shape")
	d = TerrainData.create_new(64)
	_outline(_row(_type("1_hedge"), 2.0), d, Vector2(-20, -9), Vector2(-45, 9))
	_check(d.lines.size() == 1 and d.lines[0].objects.size() > 0, "Over the border of the map only the part on it is created")


func _check_plants() -> void:
	print("Bushes")
	var d := TerrainData.create_new(64)
	_outline(_row(_type("5_bush"), 1.5), d, Vector2(-9, -9), Vector2(9, 9))
	var list := d.objects[0]
	var amount := list.size() / S
	_check(absi(amount - roundi(TAU * 9.0 / 1.5)) <= 1, "Evenly spaced around the ring (%d)" % amount)
	var next := INF
	for i in range(0, list.size(), S):
		for k in range(i + S, list.size(), S):
			next = minf(next, Vector2(list[i], list[i + 1]).distance_to(Vector2(list[k], list[k + 1])))
	_check(next > 0.4, "None stand on top of each other where it closes (%.2f m)" % next)


func _check_roads() -> void:
	print("Roads")
	var d := _hill()
	var before := d.heights.duplicate()
	var p := _brush(W.ROAD, 1.5)
	p.ground = 3
	p.road_flatten = true
	var stroke := _outline(p, d, Vector2(-12, -12), Vector2(12, 12))
	var l := d.lines[0]
	_check(l.is_closed() and Lines.alive(d, l), "A ring road")
	var path := Brush.distribute(l.path_course(), 0.5)
	var step_size := 0.0
	for i in path.size():
		step_size = maxf(step_size, absf(d.height_at(path[i]) - d.height_at(path[i - 1])))
	_check(step_size < 0.09, "No step where it closes (%.2f m)" % step_size)
	_check(is_equal_approx(d.height_at(Vector2.ZERO), 0.0), "The inside stays as it was")
	d.write(stroke.previous)
	_check(d.heights == before, "Undo")


func _check_rivers() -> void:
	print("Rivers on level ground")
	for angular: bool in [false, true]:
		var d := TerrainData.create_new(64)
		var p := _brush(W.RIVER, 2.0)
		var stroke := _outline(p, d, Vector2(-12, -10), Vector2(12, 10), angular)
		var l := d.lines[0] if d.lines else null
		_check(l != null and l.is_closed() and _is_wet(d, l), "%s: water all the way round" % ["Rectangle" if angular else "Ring"])
		_check(d.water_at(Vector2.ZERO) == TerrainData.NO_WATER and d.height_at(Vector2.ZERO) == 0.0, "  The place for the building stays dry and level")
		_check(_circling(d, l) > 0.95, "  It circles without flowing against itself (%.2f)" % _circling(d, l))
		_check(d.falls.is_empty(), "  No waterfall")
		d.write(stroke.previous)
		_check(d.lines.is_empty() and d.water_at(l.points[0]) == TerrainData.NO_WATER, "  Undo")
	var d := TerrainData.create_new(64)
	var p := _brush(W.RIVER, 2.0)
	var path := PackedVector2Array()
	for i in 60:
		path.append(Vector2.from_angle(TAU * i / 60.0) * 12.0)
	path.append(Vector2(12.0, 0.4))
	p.begin(d, path[0])
	p.line(Brush.smooth_path(path))
	p.finish()
	_check(d.lines.size() == 1 and d.lines[0].is_closed() and _is_wet(d, d.lines[0]) and _circling(d, d.lines[0]) > 0.95, "Drawn by hand back to its start, it closes too")
	d = TerrainData.create_new(64)
	p.net_later = true
	_outline(p, d, Vector2(-12, -10), Vector2(12, 10))
	p.net_later = false
	_check(_circling(d, d.lines[0]) > 0.95, "The same if the network is sorted out later")


func _check_river_on_slope() -> void:
	print("Rivers on a slope")
	var d := _hill()
	_outline(_brush(W.RIVER, 2.0), d, Vector2(-14, -14), Vector2(14, 14))
	var l := d.lines[0]
	var path := l.path_course()
	_check(_is_wet(d, l), "Water all the way round")
	var against := 0
	for i in range(3, path.size() - 3):
		var v := d.current_toward(d._nearest_point(path[i]))
		if absf(path[i].x) < 11.0 and v.x >= 0.0:
			against += 1
	_check(against == 0, "On both sides it flows downhill (%d places against)" % against)
	_check(d.water_at(Vector2(13.8, 0)) > d.water_at(Vector2(-13.8, 0)) + 1.0, "It is highest at the top (%.2f and %.2f m)" % [d.water_at(Vector2(13.8, 0)), d.water_at(Vector2(-13.8, 0))])
	d = TerrainData.create_new(64)
	var n := d.points()
	for z in n:
		for x in n:
			d.heights[z * n + x] = 5.0 if x * TerrainData.CELL > 32.0 else 0.0
	_outline(_brush(W.RIVER, 2.0), d, Vector2(-14, -14), Vector2(14, 14))
	_check(d.falls.size() == 8 and _is_wet(d, d.lines[0]), "At a cliff it falls down on both sides (%d falls)" % (d.falls.size() / 4))
	for i in range(0, d.falls.size(), 4):
		var down := TerrainData.right_of(Vector2(d.falls[i], d.falls[i + 1]), Vector2(d.falls[i + 2], d.falls[i + 3]))
		_check(down.x < -0.6, "  Downward %s" % down)
	var stroke := Lines.change(d, 0, null)
	_check(stroke and d.falls.is_empty() and d.heights[n * 20 + 20] == 0.0 and d.water_at(Vector2(13.8, 0)) == TerrainData.NO_WATER, "Deleting removes it without a trace")


func _check_river_network() -> void:
	print("Rivers that join it")
	var d := TerrainData.create_new(96)
	_outline(_brush(W.RIVER, 2.0), d, Vector2(-12, -12), Vector2(12, 12))
	var p := _brush(W.RIVER, 2.0)
	p.connections = [{}, { index = 0, pos = d.lines[0].points[4] }]
	_drag(p, d, Vector2(-40, 0), d.lines[0].points[4])
	_check(d.lines.size() == 2 and d.lines[0].is_closed() and _circling(d, d.lines[0]) > 0.85, "A tributary leaves the ring circling (%.2f)" % _circling(d, d.lines[0]))
	_check(d.current_toward(d._nearest_point(Vector2(-25, 0))).x > 0.1, "It flows toward the ring")
	p = _brush(W.RIVER, 2.0)
	p.connections = [{ index = 0, pos = d.lines[0].points[0] }, {}]
	_drag(p, d, d.lines[0].points[0], Vector2(40, 0))
	_check(d.current_toward(d._nearest_point(Vector2(25, 0))).x > 0.1 and d.current_toward(d._nearest_point(Vector2(-25, 0))).x > 0.1, "With an outflow the water runs through")
	_check(d.current_toward(d._nearest_point(Vector2(0, 12))).x > 0.05 and d.current_toward(d._nearest_point(Vector2(0, -12))).x > 0.05, "  on both sides of the island")


func _check_reshaping() -> void:
	print("Larger and smaller")
	var d := TerrainData.create_new(96)
	_outline(_row(_type("1_hedge"), 2.0), d, Vector2(-8, -6), Vector2(8, 6))
	var small := d.lines[0].objects.size() / S
	var e := Lines.change(d, 0, Lines.reshaped(d.lines[0], Transform2D().scaled(Vector2(2, 2))))
	_check(d.lines[0].is_closed() and _deviation(d.lines[0].path_course(), Vector2.ZERO, Vector2(16, 12)) < 0.02 and _opening(d.lines[0].objects) < 0.02, "Twice the size, still the same ellipse without a gap")
	_check(absi(d.lines[0].objects.size() / S - small * 2) <= 2, "It gets more parts instead of longer ones (%d, %d)" % [small, d.lines[0].objects.size() / S])
	d.write(e.previous)
	_check(d.lines[0].objects.size() / S == small, "Undo")
	d = TerrainData.create_new(96)
	_outline(_row(_type("2b_brick_wall"), 1.0), d, Vector2(-8, -6), Vector2(8, 6), true)
	Lines.change(d, 0, Lines.reshaped(d.lines[0], Transform2D(0.0, Vector2(1.5, 1.0), 0.0, Vector2(3, 0))))
	_check(d.lines[0].points[0] == Vector2(-9, -6) and d.lines[0].points[2] == Vector2(15, 6) and d.lines[0].corners == PackedByteArray([1, 1, 1, 1, 1]) and _opening(d.lines[0].objects) < 0.02, "A rectangle keeps its corners when it gets wider")
	d = TerrainData.create_new(96)
	var ground := d.heights.duplicate()
	_outline(_brush(W.RIVER, 2.0), d, Vector2(-12, -12), Vector2(12, 12))
	Lines.change(d, 0, Lines.reshaped(d.lines[0], Transform2D().scaled(Vector2(2, 2))))
	_check(_is_wet(d, d.lines[0]) and d.water_at(Vector2(0, 12)) == TerrainData.NO_WATER and _circling(d, d.lines[0]) > 0.95, "A river ring grows, its old bed is gone")
	Lines.change(d, 0, Lines.reshaped(d.lines[0], Transform2D().scaled(Vector2(0.5, 0.5))))
	_check(_is_wet(d, d.lines[0]) and d.water_at(Vector2(0, 24)) == TerrainData.NO_WATER, "And shrinks again")
	Lines.change(d, 0, null)
	_check(d.heights == ground, "Deleted, the ground is as before")
	d = TerrainData.create_new(96)
	var p := _row(_type("1_hedge"), 2.0)
	var path := PackedVector2Array()
	for i in 80:
		path.append(Vector2.from_angle(TAU * i / 80.0) * (12.0 + sin(i * TAU / 16.0) * 2.0))
	path.append(path[0])
	p.begin(d, path[0])
	p.line(Brush.smooth_path(path))
	p.finish()
	var drawn := d.lines[0].path_course()
	Lines.change(d, 0, Lines.reshaped(d.lines[0], Transform2D().scaled(Vector2(1.5, 1.5))))
	var same := d.lines[0].is_closed() and d.lines[0].path_course().size() == drawn.size()
	for i in drawn.size():
		same = same and d.lines[0].path_course()[i].distance_to(drawn[i] * 1.5) < 0.01
	_check(same, "A shape drawn by hand keeps every detail")


func _check_points() -> void:
	print("Single points")
	var d := TerrainData.create_new(96)
	_outline(_brush(W.RIVER, 2.0), d, Vector2(-12, -12), Vector2(12, 12))
	for point: int in [0, 8]:
		var points := d.lines[0].points.duplicate()
		points[point] += Vector2(3, 1)
		var lift := Lines._full_lift(d.lines[0])
		lift[point] += 0.5
		var l := Lines.modified(d.lines[0], points, {}, lift)
		_check(l.is_closed() and l.points[0] == points[point] and l.lift_of(0) == lift[point] and l.lift_of(8) == lift[point], "Start and end move together (point %d)" % point)
		var e := Lines.change(d, 0, l)
		_check(e and _is_wet(d, d.lines[0]) and d.lines[0].is_closed(), "  The water stays closed")
	for point: int in [0, 3]:
		var l := Lines.without_point(d.lines[0], point)
		_check(l.is_closed() and l.points.size() == 8 and not l.points.has(d.lines[0].points[point]), "Without point %d it is still closed" % point)
	_outline(_row(_type("2b_brick_wall"), 1.0), d, Vector2(-30, -30), Vector2(-20, -20), true)
	var triangle := Lines.without_point(d.lines[1], 0)
	_check(triangle.is_closed() and triangle.points.size() == 4 and triangle.corners == PackedByteArray([1, 1, 1, 1]), "A rectangle becomes a triangle")
	_check(Lines.without_point(triangle, 1) == null, "Fewer than three points are not possible")
	_check(not Lines.go_together(d.lines[1], d.lines[1]), "A closed line cannot be connected to another one")


func _check_frame() -> void:
	print("Frame with handles")
	var rect := Rect2(-6, -4, 16, 8) # Center (2, 0).
	var t := Frame.transform(rect, 2, Vector2(8, 4), 128.0)
	_check((t * rect).is_equal_approx(Rect2(-14, -8, 32, 16)), "A corner keeps the proportions and the center %s" % (t * rect))
	t = Frame.transform(rect, 0, Vector2(8, 4) * 0.5, 128.0)
	_check((t * rect).is_equal_approx(Rect2(-2, -2, 8, 4)), "Inward it gets smaller")
	t = Frame.transform(rect, 5, Vector2(3, 7), 128.0)
	_check((t * rect).is_equal_approx(Rect2(-9, -4, 22, 8)), "A side changes only the width")
	t = Frame.transform(rect, 4, Vector2(3, -2), 128.0)
	_check((t * rect).is_equal_approx(Rect2(-6, -6, 16, 12)), "Or only the depth")
	t = Frame.transform(rect, Frame.CENTER, Vector2(3.1, -2.2), 128.0, true)
	_check((t * rect).is_equal_approx(Rect2(-3, -6, 16, 8)), "The center moves it, with Ctrl in steps")
	t = Frame.transform(rect, 2, Vector2(500, 500), 64.0)
	_check((t * rect).end.x < 32.01 and (t * rect).end.x > 31.9 and is_equal_approx((t * rect).size.x, (t * rect).size.y * 2.0), "It stops at the border of the map")
	t = Frame.transform(rect, Frame.CENTER, Vector2(-500, 0), 64.0)
	_check(is_equal_approx((t * rect).position.x, -32.0), "Also when moving")
	t = Frame.transform(rect, 2, Vector2(-500, -500), 64.0)
	_check(is_equal_approx((t * rect).size.y, 3.0) and is_equal_approx((t * rect).size.x, 6.0), "It never turns inside out")
	_check(Frame.hit(PackedVector2Array([Vector2(0, 0), Vector2(50, 0), Vector2.INF]), Vector2(45, 3)) == 1 and Frame.hit(PackedVector2Array([Vector2(0, 0)]), Vector2(30, 0)) == -1, "Handles are hit on screen")


func _check_junctions() -> void:
	print("Junctions")
	var d := TerrainData.create_new(96)
	var p := _brush(W.ROAD, 1.5)
	p.ground = 3
	_outline(p, d, Vector2(-12, -12), Vector2(12, 12))
	for spot: int in [0, 3]:
		p.partner.clear()
		p.fixed_ends = Vector2i.ZERO
		p.connections = [{ index = 0, pos = d.lines[0].points[spot] }, {}]
		_drag(p, d, d.lines[0].points[spot], d.lines[0].points[spot] * 2.5)
	_check(d.lines.size() == 3 and d.lines[0].is_closed() and d.lines[0].junction_of(0) > 0 and d.lines[0].junction_of(0) == d.lines[0].junction_of(8) and d.lines[0].junction_of(3) > 0, "Two roads join the ring")
	Lines.change(d, 0, Lines.reshaped(d.lines[0], Transform2D().scaled(Vector2(1.5, 1.5))))
	var ring: TerrainLine = d.lines.filter(func(l: TerrainLine) -> bool: return l.is_closed())[0]
	_check(d.lines.all(func(l: TerrainLine) -> bool: return l == ring or l.points[0] == ring.points[0] or l.points[0] == ring.points[3]), "They follow when it gets larger")
	_check(is_equal_approx(ring.points[0].x, 18.0), "  The ring has the new size")
