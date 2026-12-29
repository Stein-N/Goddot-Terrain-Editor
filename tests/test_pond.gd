extends "res://tests/test_terrain.gd"
## Checks the pond: steep walls, dark bed, clear water, continuing to paint, filling in and undo.
## Usage: godot --headless --path . --script res://tests/test_pond.gd

const D := preload("res://addons/terrain_editor/terrain_data.gd")
const FIELDS: Array[StringName] = [&"heights", &"ground_a", &"ground_b", &"water", &"water_target", &"water_kind", &"tint"]


func _run() -> void:
	_check_kind()
	_check_templates()
	_check_painting_on()
	_check_fill_in()
	_check_change_of_tool()
	_check_smooth()
	await _check_patch()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _pond(radius := 6.0, template := 2) -> Brush:
	var p := _brush(W.LAKE, radius)
	p.depth = 1.5
	p.pond = true
	p.pond_clear = Brush.PONDS[template][2]
	p.pond_edge = Brush.PONDS[template][3]
	p.pond_bed = Brush.PONDS[template][4]
	return p


func _deep(d: D, pos: Vector2) -> float:
	var w := d.water_at(pos)
	return w - d.height_at(pos) if w > D.NO_WATER else 0.0


func _tone(d: D, pos: Vector2) -> int:
	return d.tint[d._nearest_point(pos) * 4 + 3] if d.tint else 0


## Steepest spot on a line from the center outwards, in degrees.
func _face(d: D, of: float, until: float) -> float:
	var steep := 0.0
	var x := of
	while x < until:
		steep = maxf(steep, absf(d.height_at(Vector2(x + 0.5, 0)) - d.height_at(Vector2(x, 0))) / 0.5)
		x += 0.5
	return rad_to_deg(atan(steep))


func _check_kind() -> void:
	print("Kind")
	var good := true
	for clear: bool in [false, true]:
		for dm in range(2, 21):
			var kind := D.pond_kind(clear, dm / 10.0)
			good = good and kind < 256 and D.is_pond(kind) and D.is_clear(kind) == clear and is_equal_approx(D.pond_edge(kind), dm / 10.0)
	_check(good, "Clarity and rim fit into one byte and come back intact")
	_check(not D.is_pond(D.WaterKind.SEA) and not D.is_clear(D.WaterKind.LAKE), "River, lake and sea are not ponds")


func _check_templates() -> void:
	print("Presets")
	for i in Brush.PONDS.size():
		var v: Array = Brush.PONDS[i]
		var d := D.create_new(64)
		var empty := d.read(d.everything(), 0xffffff)
		var stroke := _paint(_pond(6.0, i), d, [Vector2.ZERO])
		_check(absf(_deep(d, Vector2.ZERO) - 1.5) < 0.05 and is_equal_approx(d.water_at(Vector2.ZERO), -v[3]), "%s: 1.5 m deep, the water stands %.1f m below the meadow" % [v[0], v[3]])
		_check(_face(d, 3.0, 7.0) > 55.0, "The wall is %d degrees steep and so turns to rock" % _face(d, 3.0, 7.0))
		_check(d.ground_at(Vector2.ZERO) == B.FOREST_FLOOR and d.ground_at(Vector2(7, 0)) == B.MEADOW and (_tone(d, Vector2.ZERO) > 150) == (v[4] == Brush.Bed.MUD) and _tone(d, Vector2(7, 0)) == 0, "The bed is dark, the meadow stays")
		_check(D.is_clear(d.water_kind_at(Vector2.ZERO)) == v[2], "The water is %s" % ("clear" if v[2] else "blue"))
		var afterwards := FIELDS.map(func(f: StringName) -> Variant: return d.get(f).duplicate())
		d.write(stroke.previous)
		_check(d.heights == empty.heights and d.ground_a == empty.ground_a and _deep(d, Vector2.ZERO) == 0.0 and _tone(d, Vector2.ZERO) == 0, "Undo takes everything back")
		d.write(stroke.following)
		_check(FIELDS.map(func(f: StringName) -> Variant: return d.get(f)) == afterwards, "Redo brings everything back")
	var lake := D.create_new(64)
	var p := _brush(W.LAKE, 6.0)
	p.begin(lake, Vector2.ZERO)
	p.dab(Vector2.ZERO)
	p.finish()
	_check(lake.water_kind_at(Vector2.ZERO) == D.WaterKind.LAKE and lake.tint.is_empty() and not p.layers_mask & D.Layer.COLOR, "A lake stays a lake")
	var river := _brush(W.RIVER, 2.0)
	river.pond = true
	river.begin(lake, Vector2(-20, 20))
	river.line(PackedVector2Array([Vector2(-20, 20), Vector2(20, 20)]))
	river.finish()
	_check(lake.water_kind_at(Vector2(0, 20)) == D.WaterKind.RIVER, "A river never becomes a pond")


func _check_painting_on() -> void:
	print("Continuing to paint")
	var d := D.create_new(64)
	_paint(_pond(), d, [Vector2.ZERO])
	var p := _pond()
	p.pond_edge = 1.5
	_paint(p, d, [Vector2.ZERO, Vector2(6, 0)])
	_check(is_equal_approx(d.water_at(Vector2(6, 0)), -0.6) and is_equal_approx(D.pond_edge(d.water_kind_at(Vector2(6, 0))), 0.6) and absf(d.height_at(Vector2(14.5, 0))) < 0.05, "Started inside the pond, water and rim continue at the same height")
	_check(absf(_deep(d, Vector2(5, 0)) - 1.5) < 0.05 and _tone(d, Vector2(5, 0)) > 150, "Where the wall used to be there is now bed")


func _check_fill_in() -> void:
	print("Filling in")
	for tool_pond: bool in [true, false]:
		var d := D.create_new(64)
		_paint(_pond(), d, [Vector2.ZERO])
		var p := _pond(12.0) if tool_pond else _brush(W.LAKE, 12.0)
		p.reverse = true
		_paint(p, d, [Vector2.ZERO])
		var crooked := 0.0
		for h in d.heights:
			crooked = maxf(crooked, absf(h))
		_check(crooked < 0.05 and d.tint.count(0) == d.tint.size() and d.water.count(D.NO_WATER) == d.water.size() and d.ground_at(Vector2.ZERO) == B.MEADOW, "Filled in with %s, neither hollow nor mud remains (%.2f m)" % ["Pond" if tool_pond else "Lake", crooked])


func _check_change_of_tool() -> void:
	print("Painting over it differently")
	var d := D.create_new(64)
	_paint(_pond(6.0, 2), d, [Vector2.ZERO])
	_paint(_pond(7.0, 1), d, [Vector2.ZERO])
	_check(_tone(d, Vector2.ZERO) == 0 and d.ground_at(Vector2.ZERO) == B.FOREST_FLOOR and D.is_clear(d.water_kind_at(Vector2.ZERO)), "Mud becomes forest floor")
	_paint(_pond(7.0, 2), d, [Vector2.ZERO])
	_paint(_brush(W.LAKE, 9.0), d, [Vector2.ZERO])
	_check(_tone(d, Vector2.ZERO) == 0 and d.water_kind_at(Vector2.ZERO) == D.WaterKind.LAKE, "A pond becomes a lake")


func _check_smooth() -> void:
	print("Smooth shore")
	var d := D.create_new(64)
	_paint(_pond(5.0), d, [Vector2(-4, 0), Vector2(4, 0)])
	var previous := d.heights.duplicate()
	_paint(_brush(W.SHORE, 6.0), d, [Vector2(0, -4), Vector2(0, 4)])
	var has_connector := 0
	var n := d.points()
	for z in range(1, n - 1):
		for x in range(1, n - 1):
			var i := z * n + x
			if d.water[i] > d.heights[i]:
				for k: int in [i - 1, i + 1, i - n, i + n]:
					has_connector += int(d.water[k] == D.NO_WATER and d.heights[k] < d.water[i])
	_check(d.heights != previous and has_connector == 0 and D.is_pond(d.water_kind_at(Vector2.ZERO)), "Afterwards no water hangs in the air anywhere (%d)" % has_connector)
	_check(_face(d, 6.0, 10.0) > 55.0 and absf(_deep(d, Vector2.ZERO) - 1.5) < 0.1, "Walls and depth stay (%d degrees, %.2f m)" % [_face(d, 6.0, 10.0), _deep(d, Vector2.ZERO)])


func _check_patch() -> void:
	print("Water surface")
	var t := TerrainWorld.new()
	t.data = D.create_new(64)
	root.add_child(t)
	_paint(_pond(5.0, 2), t.data, [Vector2(-12, 0)])
	_paint(_brush(W.LAKE, 5.0), t.data, [Vector2(12, 0)])
	t.refresh(t.data.everything(), D.Layer.WATER | D.Layer.HEIGHT)
	await process_frame
	_check(_clear(t, -12) == Vector2(1, 1) and _clear(t, 12) == Vector2(0, 0), "The pond is clear up to the edge, the lake is not")
	_check(t.water_kind_at(Vector3(-12, 0, 0)) == &"Pond" and t.water_kind_at(Vector3(12, 0, 0)) == &"Lake", "The game learns that it is a pond")
	var p := _pond(5.0, 1)
	p.pond_clear = false
	_paint(p, t.data, [Vector2(-12, 0)])
	t.refresh(p.region, p.layers_mask)
	await process_frame
	_check(_clear(t, -12) == Vector2(0, 0), "When only the clarity changes, the surface still follows")
	t.free()


## Smallest and largest value for clear water around this spot.
func _clear(t: TerrainWorld, x: float) -> Vector2:
	var out := Vector2(INF, -INF)
	for m: MeshInstance3D in t._water:
		if m.mesh == null:
			continue
		var fields := (m.mesh as ArrayMesh).surface_get_arrays(0)
		var positions: PackedVector3Array = fields[Mesh.ARRAY_VERTEX]
		var values: PackedFloat32Array = fields[Mesh.ARRAY_CUSTOM2]
		for i in positions.size():
			if absf(positions[i].x - x) < 8.0:
				out = Vector2(minf(out.x, values[i * 4 + 3]), maxf(out.y, values[i * 4 + 3]))
	return out
