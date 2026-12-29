extends "res://tests/test_terrain.gd"
## Checks editing and deleting rivers and roads afterwards.
## Usage: godot --headless --path . --script res://tests/test_lines.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const Axes := preload("res://addons/terrain_editor/terrain_axes.gd")
const FIELDS: Array[StringName] = [&"heights", &"ground_a", &"ground_b", &"water_kind", &"falls"]


func _run() -> void:
	_check_delete()
	_check_change()
	_check_overlap()
	_check_later_work()
	_check_map()
	_check_axes()
	_check_lift()
	_measure()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


## Hills, a cliff and colorful ground.
func _landscape(size := 64) -> TerrainData:
	var d := TerrainData.create_new(size)
	var n := d.points()
	for i in d.heights.size():
		var x := (i % n) * 0.5 - size * 0.5
		var z := (i / n) * 0.5 - size * 0.5
		d.heights[i] = 0.8 * sin(x * 0.18) + 0.6 * sin(z * 0.23) + (4.0 if x < -10.0 else 0.0)
		d.ground_b[i * 4 + 3] = 255 if z > 5.0 else 0
	_paint(_brush(W.GROUND, 6.0), d, [Vector2(5, 5), Vector2(10, -5)])
	d.ensure_water()
	d.ensure_current()
	return d


func _line(d: TerrainData, w: int, path: Array, more := {}) -> Dictionary:
	var p := _brush(w, 2.5 if w == W.RIVER else 1.5)
	p.ground = B.PAVING
	for what: StringName in more:
		p.set(what, more[what])
	p.begin(d, path[0])
	p.line(Brush.smooth_path(PackedVector2Array(path)) if path.size() > 2 else PackedVector2Array(path))
	return p.finish()


func _copy(d: TerrainData) -> TerrainData:
	return Lines._copy(d)


## First difference between two maps or "". The dry remainder of a river does not count.
func _differs(a: TerrainData, b: TerrainData) -> String:
	for what in FIELDS:
		if a.get(what) != b.get(what):
			return what
	for i in a.water.size():
		if absf(a.water[i] - b.water[i]) > 0.001:
			return "water"
	return ""


const QUEUE := [Vector2(-26, -4), Vector2(-14, 2), Vector2(-4, -6), Vector2(8, 3), Vector2(24, -2)]


func _check_delete() -> void:
	print("Deleting restores the ground")
	for drop: Array in [["River", W.RIVER, {}], ["Road", W.ROAD, {}], ["Road without flattening", W.ROAD, { road_flatten = false }]]:
		var d := _landscape()
		var previous := _copy(d)
		_line(d, drop[1], QUEUE, drop[2])
		var drawn := _copy(d)
		var l := d.lines[0] if d.lines else null
		var e := Lines.change(d, 0, null)
		_check(l and l.points.size() >= 4 and l.points.size() <= 14 and _differs(drawn, previous) != "" and _differs(d, previous) == "" and d.lines.is_empty(), "%s disappears without a trace (%d points to grab) %s" % [drop[0], l.points.size() if l else 0, _differs(d, previous)])
		d.write(e.previous)
		_check(_differs(d, drawn) == "" and d.lines.size() == 1, "  Undo brings it back")
		d.write(e.following)
		_check(_differs(d, previous) == "" and d.lines.is_empty(), "  Redo")


func _check_change() -> void:
	print("Editing")
	for drop: Array in [["Snake", 0.22, 2.2, 7], ["Wave", 0.12, 5.0, 7], ["Shaky", 1.7, 0.25, 4]]:
		var path := PackedVector2Array()
		for i in 60:
			path.append(Vector2(i * 0.7 - 20, sin(i * drop[1]) * drop[2]))
		path = Brush.smooth_path(path)
		var grips := Lines.simplify_line(path)
		var curve := TerrainLine.curve(grips)
		var broad := 0.0
		for p in path:
			var near := INF
			for i in range(1, curve.size()):
				near = minf(near, p.distance_to(Geometry2D.get_closest_point_to_segment(p, curve[i - 1], curve[i])))
			broad = maxf(broad, near)
		var narrow := INF
		for i in range(1, grips.size()):
			narrow = minf(narrow, grips[i].distance_to(grips[i - 1]))
		_check(broad < 0.9 and narrow > 1.4 and grips.size() <= drop[3] * 2, "%s: %d handles, curve at most %.2f m off, tightest distance %.1f m" % [drop[0], grips.size(), broad, narrow])
	var d := _landscape()
	var empty := _copy(d)
	_line(d, W.RIVER, QUEUE)
	var drawn := _copy(d)
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, {}))
	_check(_differs(d, drawn) == "", "Redrawn without a change, exactly the same comes out %s" % _differs(d, drawn))
	var points := d.lines[0].points.duplicate()
	var old := points[-1]
	points[-1] = Vector2(22, 20)
	Lines.change(d, 0, Lines.modified(d.lines[0], points, {}))
	_check(d.water_at(Vector2(22, 20)) > TerrainData.NO_WATER and d.water_at(old) == TerrainData.NO_WATER and absf(d.height_at(old) - empty.height_at(old)) < 0.001, "A moved point takes the river along, the old place is meadow again")
	var slim := _width(d, Vector2(22, 20), points)
	Lines.change(d, 0, Lines.modified(d.lines[0], points, { &"radius": 4.0 }))
	_check(_width(d, Vector2(22, 20), points) > slim + 1.5 and d.lines[0].radius() == 4.0, "Changing the width later (%.1f to %.1f m)" % [slim, _width(d, Vector2(22, 20), points)])
	Lines.change(d, 0, null)
	_check(_differs(d, empty) == "", "Even after three changes it can be deleted without a trace %s" % _differs(d, empty))

	_line(d, W.RIVER, [Vector2(0, -20), Vector2(20, -20)])
	var ahead := _copy(d)
	_check(Lines.change(d, 0, Lines.modified(d.lines[0], PackedVector2Array([Vector2(3, 3), Vector2(3.1, 3)]), {})).is_empty() and _differs(d, ahead) == "" and d.lines.size() == 1, "Too short now: everything stays as it was")


func _width(d: TerrainData, pos: Vector2, points: PackedVector2Array) -> float:
	var way := (points[-1] - points[-2]).normalized()
	var crosswise := way.orthogonal()
	var out := 0.0
	for i in range(-80, 81):
		out += 0.1 if d.water_at(pos - way * 3.0 + crosswise * i * 0.1) > TerrainData.NO_WATER else 0.0
	return out


func _check_overlap() -> void:
	print("Overlaps")
	var tributary := [Vector2(6, 26), Vector2(4, 12), Vector2(2, -2)]
	var way := [Vector2(-6, -24), Vector2(-3, 0), Vector2(-6, 24)]
	# Main river, across it a tributary and a road. Without the main river it must look as if it had never been there.
	var d := _landscape()
	_line(d, W.RIVER, QUEUE)
	_line(d, W.RIVER, tributary)
	_line(d, W.ROAD, way)
	var e := Lines.change(d, 0, null)
	var without := _landscape()
	_line(without, W.RIVER, tributary)
	_line(without, W.ROAD, way)
	_check(_differs(d, without) == "" and d.lines.size() == 2, "Main river deleted: tributary and road as if drawn alone %s" % _differs(d, without))
	d.write(e.previous)
	var points := d.lines[0].points.duplicate()
	points[2] += Vector2(0, -8)
	Lines.change(d, 0, Lines.modified(d.lines[0], points, {}))
	_check(d.lines.size() == 3 and d.water_at(Vector2(5, 18)) > TerrainData.NO_WATER and d.ground_at(Vector2(-4, 14)) == B.PAVING, "Main river moved: tributary and road stay")
	# Moved onto a road that was not in the way before: the river is on top, as if freshly drawn.
	d = _landscape()
	_line(d, W.RIVER, [Vector2(-5, -24), Vector2(25, -24)])
	_line(d, W.ROAD, [Vector2(10, -5), Vector2(10, 25)])
	e = Lines.change(d, 0, Lines.modified(d.lines[0], PackedVector2Array([Vector2(-5, 8), Vector2(25, 8)]), {}))
	without = _landscape()
	_line(without, W.ROAD, [Vector2(10, -5), Vector2(10, 25)])
	_line(without, W.RIVER, [Vector2(-5, 8), Vector2(25, 8)])
	_check(_differs(d, without) == "" and e.spot == 1 and d.lines[1].kind == TerrainLine.Kind.RIVER, "A river moved onto a road is on top %s" % _differs(d, without))
	d = _landscape()
	_line(d, W.RIVER, [Vector2(-5, 0), Vector2(25, 0)])
	_line(d, W.ROAD, [Vector2(-5, 6), Vector2(25, 6)])
	e = Lines.change(d, 0, Lines.modified(d.lines[0], PackedVector2Array([Vector2(-5, 0), Vector2(25, 14)]), {}))
	_check(e.spot == 1 and d.water_at(Vector2(8, 6)) > TerrainData.NO_WATER, "Even if the road was already close beside it")
	# Delete the middle one, everything below and above it stays.
	d = _landscape()
	_line(d, W.RIVER, QUEUE)
	_line(d, W.ROAD, way)
	_line(d, W.ROAD, [Vector2(-10, 12), Vector2(8, 12)])
	Lines.change(d, 1, null)
	without = _landscape()
	_line(without, W.RIVER, QUEUE)
	_line(without, W.ROAD, [Vector2(-10, 12), Vector2(8, 12)])
	_check(_differs(d, without) == "", "Road between river and another road deleted %s" % _differs(d, without))
	Lines.change(d, 1, null)
	Lines.change(d, 0, null)
	_check(_differs(d, _landscape()) == "", "Everything deleted one by one: the empty landscape again %s" % _differs(d, _landscape()))


func _check_later_work() -> void:
	print("Later work is preserved")
	var d := _landscape()
	_line(d, W.ROAD, [Vector2(-5, -20), Vector2(20, -20)])
	var hill := _brush(W.RAISE, 5.0)
	_paint(hill, d, [Vector2(8, -20), Vector2(8, -20), Vector2(8, -20)])
	_paint(_brush(W.GROUND, 2.0), d, [Vector2(15, -20)])
	Lines.change(d, 0, null)
	var without := _landscape()
	_paint(hill, without, [Vector2(8, -20), Vector2(8, -20), Vector2(8, -20)])
	var dist := 0.0
	for x in range(-10, 25):
		for z in range(-26, -14):
			dist = maxf(dist, absf(d.height_at(Vector2(x, z)) - without.height_at(Vector2(x, z))))
	_check(dist < 0.01 and without.height_at(Vector2(8, -20)) > _landscape().height_at(Vector2(8, -20)) + 0.1, "A hill standing on the road stays (%.3f m deviation)" % dist)
	_check(d.ground_at(Vector2(15, -20)) == B.DIRT and d.ground_at(Vector2(0, -20)) == B.MEADOW, "Places that were painted over keep their new ground")
	d = _landscape()
	_line(d, W.RIVER, [Vector2(0, 15), Vector2(25, 15)])
	_paint(_brush(W.LAKE, 5.0), d, [Vector2(12, 15)])
	Lines.change(d, 0, null)
	_check(d.water_at(Vector2(12, 18.5)) > TerrainData.NO_WATER and d.water_at(Vector2(24, 15)) == TerrainData.NO_WATER, "A lake on the river stays")
	d = _landscape()
	_line(d, W.RIVER, [Vector2(0, -20), Vector2(12, -20)])
	_line(d, W.ROAD, [Vector2(0, 20), Vector2(20, 20)])
	var there := d.lines.map(func(l: TerrainLine) -> bool: return Lines.alive(d, l))
	var to := _brush(W.LAKE, 14.0)
	to.reverse = true
	_paint(to, d, [Vector2(6, -20)])
	var way := _brush(W.GROUND, 14.0)
	way.reverse = true
	_paint(way, d, [Vector2(10, 20)])
	_check(there == [true, true] and d.lines.map(func(l: TerrainLine) -> bool: return Lines.alive(d, l)) == [false, false], "Lines that were filled in or painted over no longer count")


func _check_axes() -> void:
	print("Axes at a point")
	var camera := Camera3D.new()
	root.add_child(camera)
	var bad := 0
	var beside := 0.0
	var lengths := []
	for pose: Transform3D in [Transform3D.IDENTITY, Transform3D(Basis(Vector3.UP, 0.7), Vector3(40, 3, -9)), Transform3D(Basis.from_scale(Vector3.ONE * 2.0), Vector3.ZERO)]:
		for broad: float in [6.0, 60.0]:
			var pos := Vector3(4, 2, -3)
			camera.look_at_from_position(pose * pos + Vector3(0.6, 0.8, 0.5) * broad, pose * pos)
			var center := camera.unproject_position(pose * pos)
			var ends := Axes.tips(camera, pose, pos, true)
			for axis in 3:
				lengths.append(center.distance_to(ends[axis]))
				if Axes.hit(center, ends, center.lerp(ends[axis], 0.6)) != axis:
					bad += 1
				# Grab, drag 1.5 m further: the point must arrive exactly there.
				var of := center.lerp(ends[axis], 0.5)
				var grip := Axes.way(camera, pose, pos, axis, of)
				var target := camera.unproject_position(pose * (pos + Axes.DIRECTIONS[axis] * (grip + 1.5)))
				beside = maxf(beside, absf(Axes.way(camera, pose, pos, axis, target) - grip - 1.5))
			if Axes.hit(center, ends, center) != -1:
				bad += 1
	_check(bad == 0 and lengths.min() > 30.0 and lengths.max() < 110.0, "Same size near and far and hit correctly, even on rotated maps (%.0f to %.0f pixels)" % [lengths.min(), lengths.max()])
	_check(beside < 0.01, "The point follows the mouse on the axis (%.4f m off)" % beside)
	camera.look_at_from_position(Vector3(4, 30, -3), Vector3(4, 2, -3), Vector3.FORWARD)
	var top := Axes.tips(camera, Transform3D.IDENTITY, Vector3(4, 2, -3), true)
	_check(top[1] == Vector2.INF and top[0] != Vector2.INF and is_nan(Axes.way(camera, Transform3D.IDENTITY, Vector3(4, 2, -3), 1, camera.unproject_position(Vector3(4, 2, -3)))), "Exactly from above there is no Y axis")
	_check(Axes.tips(camera, Transform3D.IDENTITY, Vector3(4, 2, 5), false)[1] == Vector2.INF, "Roads that do not flatten the ground have none")
	camera.free()


func _check_lift() -> void:
	print("Raising and lowering points")
	var d := TerrainData.create_new(64)
	var empty := _copy(d)
	_line(d, W.ROAD, [Vector2(-24, 0), Vector2(24, 0)])
	var points := PackedVector2Array([Vector2(-24, 0), Vector2(0, 0), Vector2(24, 0)])
	var e := Lines.change(d, 0, Lines.modified(d.lines[0], points, {}, PackedFloat32Array([0, 3, 0])))
	_check(absf(d.height_at(Vector2.ZERO) - 3.0) < 0.35 and absf(d.height_at(Vector2(-12, 0)) - 1.5) < 0.2 and absf(d.height_at(Vector2(-24, 0))) < 0.05, "A road rises evenly to the point (%.2f, %.2f m)" % [d.height_at(Vector2(-12, 0)), d.height_at(Vector2.ZERO)])
	var raised := _copy(d)
	Lines.change(d, 0, Lines.modified(d.lines[0], points, {}))
	_check(_differs(d, raised) == "" and d.lines[0].lift == PackedFloat32Array([0, 3, 0]), "Drawn once more, nothing builds up %s" % _differs(d, raised))
	Lines.change(d, 0, Lines.modified(d.lines[0], PackedVector2Array([Vector2(-24, 0), Vector2(0, 6), Vector2(24, 0)]), {}))
	_check(d.height_at(Vector2(0, 6)) > 2.6 and absf(d.height_at(Vector2(0, -4))) < 0.01, "Moved sideways it keeps its height")
	var path := "user://lift_test.res"
	ResourceSaver.save(d, path)
	_check((ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainData).lines[0].lift == d.lines[0].lift, "Saving and loading")
	DirAccess.remove_absolute(path)
	Lines.change(d, 0, null)
	_check(_differs(d, empty) == "", "When deleted, the embankment disappears too %s" % _differs(d, empty))
	d.write(e.previous)
	_check(absf(d.height_at(Vector2.ZERO)) < 0.01 and d.lines[0].lift.is_empty(), "Undo")

	# River: the raised start becomes the source, even against the direction in which it was drawn.
	d = _copy(empty)
	_line(d, W.RIVER, [Vector2(-24, 0), Vector2(24, 0)])
	Lines.change(d, 0, Lines.modified(d.lines[0], points, {}, PackedFloat32Array([0, 0, 4])))
	_check(d.water_at(Vector2(22, 0)) > 3.0 and absf(d.water_at(Vector2(-20, 0)) + 0.2) < 0.05 and d.current_at(Vector2(-10, 0)).x < -0.3, "A raised end becomes the source, the water flows away from there")
	Lines.change(d, 0, Lines.modified(d.lines[0], points, {}, PackedFloat32Array([0, -1.5, 0])))
	_check(d.water_at(Vector2.ZERO) < -1.2, "When lowered, the river lies deeper (%.2f m)" % d.water_at(Vector2.ZERO))
	Lines.change(d, 0, Lines.modified(d.lines[0], points, {}, PackedFloat32Array([2, 5, 0])))
	_check(absf(d.water_at(Vector2.ZERO) - 4.8) < 0.05 and absf(d.water_at(Vector2(-24, 0)) - 1.8) < 0.05 and absf(d.water_at(Vector2(24, 0)) + 0.2) < 0.05
			and d.current_at(Vector2(-12, 0)).x < -0.3 and d.current_at(Vector2(12, 0)).x > 0.3, "A raised point becomes the source, the water flows to both sides")
	_check_independent()
	_check_hollow()
	# Lowered into a lake, the lake's water level stays.
	d = _copy(empty)
	_paint(_brush(W.LAKE, 8.0), d, [Vector2(20, 0)])
	_line(d, W.RIVER, [Vector2(-24, 0), Vector2(20, 0)])
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, {}, PackedFloat32Array([0, -3])))
	_check(absf(d.water_at(Vector2(20, 4)) + 0.2) < 0.01 and absf(d.water_at(Vector2(8, 0)) + 0.2) < 0.05 and d.lines[0].lift == PackedFloat32Array([0, 0]), "In the lake its water sets the height")
	var three := PackedVector2Array([Vector2(-24, 0), Vector2(-4, 0), Vector2(20, 0)])
	Lines.change(d, 0, Lines.modified(d.lines[0], three, {}, PackedFloat32Array([0, -2, 0])))
	_check(absf(d.water_at(Vector2(20, 4)) + 0.2) < 0.01 and absf(d.water_at(Vector2(-4, 0)) + 2.2) < 0.05, "Beside it, it can still be lowered (%.2f m)" % d.water_at(Vector2(-4, 0)))


## Every point can be raised and lowered without another one moving along.
func _check_independent() -> void:
	var positions := PackedVector2Array([Vector2(-28, 0), Vector2(-14, 5), Vector2(0, 0), Vector2(9, -4), Vector2(28, 0)])
	for w: int in [W.ROAD, W.RIVER]:
		var hill := TerrainData.create_new(64)
		for i in hill.heights.size():
			hill.heights[i] = 4.0 - (i % hill.points()) * 0.02 + sin((i % hill.points()) * 0.15) * 0.4
		_line(hill, w, Array(positions))
		Lines.change(hill, 0, Lines.modified(hill.lines[0], positions, {}))
		var height := func(d: TerrainData, pos: Vector2) -> float: return d.water_at(pos) if w == W.RIVER else d.height_at(pos)
		var other := 0.0
		var custom_entry := 0.0
		for broad: float in [-5.0, -1.0, 3.0]:
			for k in positions.size():
				var d := _copy(hill)
				var lift := PackedFloat32Array([0, 1, 0, 0, 0]) if k != 1 else PackedFloat32Array([0, 0, 0, 1, 0])
				Lines.change(d, 0, Lines.modified(d.lines[0], positions, {}, lift))
				var before := Array(positions).map(func(o: Vector2) -> float: return height.call(d, o))
				lift[k] = broad
				Lines.change(d, 0, Lines.modified(d.lines[0], positions, {}, lift))
				for j in positions.size():
					var way: float = height.call(d, positions[j]) - before[j]
					if j == k:
						custom_entry = maxf(custom_entry, absf(way - broad))
					else:
						other = maxf(other, absf(way))
		_check(other < 0.1 and custom_entry < 0.1, "%s: Every point moves on its own (others at most %.2f m, itself accurate to %.2f m)" % ["River" if w == W.RIVER else "Road", other, custom_entry])


## The river plunges into a deep hollow from both sides, even against the direction in which it was drawn.
func _check_hollow() -> void:
	var positions := PackedVector2Array([Vector2(-28, 0), Vector2(-9, 0), Vector2(0, 0), Vector2(9, 0), Vector2(28, 0)])
	var d := TerrainData.create_new(64)
	_line(d, W.RIVER, Array(positions))
	Lines.change(d, 0, Lines.modified(d.lines[0], positions, {}, PackedFloat32Array([0, 0, -7, 0, 0])))
	var into := 0
	var wrong := 0
	for i in range(0, d.falls.size(), 4):
		var a := Vector2(d.falls[i], d.falls[i + 1])
		var b := Vector2(d.falls[i + 2], d.falls[i + 3])
		var front_side := TerrainData.right_of(a, b)
		var center := (a + b) * 0.5
		if d.water_at(center - front_side) - d.water_at(center + front_side) > 0.5 and front_side.x * center.x < 0.0:
			into += 1
		else:
			wrong += 1
	var dry := 0
	var uphill := 0.0
	for x in range(-27, 27):
		dry += int(d.water_at(Vector2(x, 0)) <= d.height_at(Vector2(x, 0)))
		var rises := d.water_at(Vector2(x + 1, 0)) - d.water_at(Vector2(x, 0))
		uphill = maxf(uphill, rises if x < 0 else -rises)
	_check(into >= 2 and wrong == 0 and dry == 0 and uphill < 0.01, "Waterfalls drop into a hollow from both sides (%d right, %d wrong, %d dry, uphill %.2f)" % [into, wrong, dry, uphill])
	_check(d.current_at(Vector2(-14, 0)).x > 0.3 and d.current_at(Vector2(14, 0)).x < -0.3, "And the water flows in from both sides (%.2f, %.2f)" % [d.current_at(Vector2(-14, 0)).x, d.current_at(Vector2(14, 0)).x])
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	_check(t._fall_list.size() == into and t._falls.mesh != null, "All are visible (%d of %d)" % [t._fall_list.size(), into])
	t.free()


func _check_map() -> void:
	print("Map")
	var d := _landscape()
	_line(d, W.RIVER, QUEUE)
	_line(d, W.ROAD, [Vector2(0, 20), Vector2(20, 20)])
	var path := "user://test_lines.res"
	ResourceSaver.save(d, path, ResourceSaver.FLAG_COMPRESS)
	var big := FileAccess.get_file_as_bytes(path).size()
	var e: TerrainData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	Lines.change(e, 0, null)
	Lines.change(e, 0, null)
	_check(_differs(e, _landscape()) == "", "Still editable after saving and loading %s" % _differs(e, _landscape()))
	d.lines = [] as Array[TerrainLine]
	ResourceSaver.save(d, path, ResourceSaver.FLAG_COMPRESS)
	print("  File size: %d KB with, %d KB without lines" % [big / 1024, FileAccess.get_file_as_bytes(path).size() / 1024])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	d = _landscape()
	_line(d, W.RIVER, QUEUE)
	d.write(d.in_size(128))
	Lines.change(d, 0, null)
	var target_value := _landscape()
	target_value.write(target_value.in_size(128))
	_check(_differs(d, target_value) == "" and d.is_valid(), "On the enlarged map too %s" % _differs(d, target_value))
	d = _landscape(128)
	_line(d, W.RIVER, [Vector2(-60, 0), Vector2(60, 0)])
	d.write(d.in_size(64))
	Lines.change(d, 0, null)
	_check(d.is_valid() and d.water_at(Vector2.ZERO) == TerrainData.NO_WATER and d.lines.is_empty(), "On the reduced map the visible part can be deleted")


func _measure() -> void:
	print("Speed (256 m)")
	var d := _landscape(256)
	var clock_time := Time.get_ticks_msec()
	_line(d, W.RIVER, [Vector2(-110, -100), Vector2(-30, 20), Vector2(40, -20), Vector2(110, 90)])
	print("  Drawing a river of 260 m: %d ms" % (Time.get_ticks_msec() - clock_time))
	_line(d, W.ROAD, [Vector2(-100, 60), Vector2(0, 0), Vector2(100, -60)])
	var points := d.lines[0].points.duplicate()
	points[1] += Vector2(4, 4)
	clock_time = Time.get_ticks_msec()
	Lines.change(d, 0, Lines.modified(d.lines[0], points, {}))
	clock_time = Time.get_ticks_msec() - clock_time
	print("  Moving one point, with a crossing road: %d ms" % clock_time)
