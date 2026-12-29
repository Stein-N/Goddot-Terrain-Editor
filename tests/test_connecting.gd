extends "res://tests/test_lines.gd"
## Checks that two rivers or roads can be connected into one line.
## Usage: godot --headless --path . --script res://tests/test_connecting.gd


func _run() -> void:
	_check_connecting()
	_check_old_edges()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check_connecting() -> void:
	print("Turning two lines into one")
	var left := [Vector2(-28, -8), Vector2(-16, -2), Vector2(-3, -6)]
	var right := [Vector2(3, -5), Vector2(14, 2), Vector2(27, -4)]
	for drop: Array in [["Roads", W.ROAD, B.PAVING], ["Rivers", W.RIVER, -1]]:
		for how: Array in [["one after the other", left, right], ["first reversed", [left[2], left[1], left[0]], right], ["both reversed", [left[2], left[1], left[0]], [right[2], right[1], right[0]]]]:
			var d := _landscape()
			var empty := _copy(d)
			_line(d, drop[1], how[1])
			_line(d, drop[1], how[2])
			var before := _copy(d)
			var e := Lines.connect_to(d, 0, 1)
			var there := 0
			var path := d.lines[0].path_course()
			for p in path:
				there += int(d.ground_at(p) == drop[2] if drop[2] >= 0 else d.water_at(p) > TerrainData.NO_WATER)
			var ends := [path[0].x, path[-1].x]
			_check(d.lines.size() == 1 and there == path.size() and ends.min() < -27.0 and ends.max() > 26.0 and _next_spot(path, how[1][0]) < _next_spot(path, how[1][2]), "%s, %s: one line without a gap in the direction of the first (%d of %d spots)" % [drop[0], how[0], there, path.size()])
			var together := _copy(d)
			d.write(e.previous)
			_check(_differs(d, before) == "" and d.lines.size() == 2, "  Undo: two again %s" % _differs(d, before))
			d.write(e.following)
			_check(_differs(d, together) == "" and d.lines.size() == 1, "  Redo %s" % _differs(d, together))
			Lines.change(d, 0, null)
			_check(_differs(d, empty) == "", "  When deleted nothing is left behind %s" % _differs(d, empty))
	var d := _landscape()
	_line(d, W.ROAD, left)
	_line(d, W.ROAD, [left[2] + Vector2(0.4, 0.2), Vector2(10, 0)], { radius = 3.0, ground = B.GRAVEL })
	var amount := d.lines[0].points.size() + d.lines[1].points.size()
	Lines.connect_to(d, 0, 1)
	_check(d.lines[0].points.size() == amount - 1 and d.lines[0].radius() == 1.5 and d.ground_at(Vector2(8, 0)) == B.PAVING, "If the ends already meet, they become one point. The selected line determines width and surface")
	# The other one lies below, with a third in between that crosses both.
	d = _landscape()
	_line(d, W.RIVER, right)
	_line(d, W.ROAD, [Vector2(-10, -20), Vector2(-10, 20)])
	_line(d, W.RIVER, left)
	var e := Lines.connect_to(d, 2, 0)
	_check(d.lines.size() == 2 and e.spot >= 0 and d.lines[e.spot].kind == TerrainLine.Kind.RIVER and d.ground_at(Vector2(-10, 15)) == B.PAVING and d.water_at(Vector2(14, 2)) > TerrainData.NO_WATER, "In a different order too, the road in between stays")
	_check(Lines.connect_to(d, 0, 1).is_empty() and Lines.connect_to(d, 0, 0).is_empty() and d.lines.size() == 2, "River and road, or a line with itself: not possible, and nothing changes")
	# Raised points stay raised.
	d = TerrainData.create_new(64)
	_line(d, W.ROAD, [Vector2(-24, 0), Vector2(-2, 0)])
	_line(d, W.ROAD, [Vector2(24, 0), Vector2(2, 0)])
	Lines.change(d, 1, Lines.modified(d.lines[1], PackedVector2Array([Vector2(24, 0), Vector2(13, 0), Vector2(2, 0)]), {}, PackedFloat32Array([0, 3, 0])))
	Lines.connect_to(d, 0, 1)
	_check(d.lines.size() == 1 and absf(d.height_at(Vector2(13, 0)) - 3.0) < 0.4, "Raised points keep their height (%.2f m)" % d.height_at(Vector2(13, 0)))


func _next_spot(path: PackedVector2Array, pos: Vector2) -> int:
	var out := 0
	for i in path.size():
		if path[i].distance_to(pos) < path[out].distance_to(pos):
			out = i
	return out


## Up to version 1.6 there were jump ledges with kind 2.
func _check_old_edges() -> void:
	print("Maps with jump ledges from version 1.6")
	var d := _landscape()
	_line(d, W.ROAD, [Vector2(-20, 0), Vector2(0, 0)])
	var old := TerrainLine.new()
	old.set(&"kind", 2)
	old.points = PackedVector2Array([Vector2(0, 10), Vector2(10, 10)])
	d.lines.append(old)
	var heights := d.heights.duplicate()
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	_check(d.lines.size() == 1 and d.lines[0].kind == TerrainLine.Kind.ROAD and d.heights == heights, "The ledge drops out of the list, the ground stays")
	t.free()
	_check((load("res://example/showcase_map.res") as TerrainData).is_valid(), "The saved map with ledges loads")
