extends "res://tests/test_terrain.gd"
## Checks the scatter brush, connecting maps, the pool and mist at the waterfall, and the signals near water.
## Usage: godot --headless --fixed-fps 60 --path . --script res://tests/test_world.gd

const S := TerrainData.MapSide


func _run() -> void:
	_check_scattering()
	_check_connection()
	_check_waterfall()
	await _check_nearby()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _positions(d: TerrainData, type: TerrainObjectType) -> PackedVector2Array:
	var out := PackedVector2Array()
	var index := d.types.find(type)
	if index >= 0:
		for i in range(0, d.objects[index].size(), 6):
			out.append(Vector2(d.objects[index][i], d.objects[index][i + 1]))
	return out


func _check_scattering() -> void:
	print("Scatter brush")
	var flowers := _type("7_flowers")
	var stones := _type("8_stones")
	var d := TerrainData.create_new(64)
	var way := _brush(W.ROAD, 1.5)
	way.ground = B.PAVING
	_drag(way, d, Vector2(-20, 0), Vector2(20, 0))
	_paint(_brush(W.LAKE, 4.0), d, [Vector2(0, 14)])
	var p := _brush(W.SCATTER, 6.0)
	p.scatter_types = [flowers, stones] as Array[TerrainObjectType]
	var stretch: Array[Vector2] = []
	for i in 21:
		stretch.append(Vector2(-10 + i, 6))
	var stroke := _paint(p, d, stretch)
	var positions := _positions(d, flowers)
	_check(positions.size() > 25 and _positions(d, stones).size() > 3, "Flowers (%d) and stones (%d) mixed" % [positions.size(), _positions(d, stones).size()])
	var narrows := INF
	var wrong := 0
	for i in positions.size():
		if d.ground_at(positions[i]) == B.PAVING or d.water_at(positions[i]) > TerrainData.NO_WATER:
			wrong += 1
		for k in i:
			narrows = minf(narrows, positions[i].distance_to(positions[k]))
	_check(wrong == 0, "Road and water stay clear")
	_check(narrows > 0.6, "Nothing stands on top of anything else (smallest spacing %.2f m)" % narrows)
	var count := positions.size()
	_paint(p, d, stretch)
	_paint(p, d, stretch)
	_check(_positions(d, flowers).size() < count * 1.5, "Painting over it repeatedly does not overfill (%d -> %d)" % [count, _positions(d, flowers).size()])
	var stones_before := _positions(d, stones).size()
	p.reverse = true
	p.scatter_types = [flowers] as Array[TerrainObjectType]
	_paint(p, d, stretch)
	_check(_positions(d, flowers).size() < count / 4 and _positions(d, stones).size() == stones_before, "Shift removes only the chosen type")
	d.write(stroke.previous)
	_check(_positions(d, flowers).is_empty(), "Undo cleans up")


func _hill(d: TerrainData, seed_value: int) -> void:
	seed(seed_value)
	for i in 60:
		_paint(_brush(W.RAISE, 9.0), d, [Vector2(randf_range(-34, 34), randf_range(-34, 34))])


func _largest_cleft(a: TerrainData, side: S, b: TerrainData) -> float:
	var cleft := 0.0
	for i in a.points():
		cleft = maxf(cleft, absf(a.heights[a._edge_point(side, i, 0)] - b.heights[b._edge_point(TerrainData.opposite(side), i, 0)]))
	return cleft


func _check_connection() -> void:
	print("Connecting maps")
	var town := TerrainData.create_new(64)
	_hill(town, 1)
	var way := _brush(W.ROAD, 2.0)
	way.ground = B.PAVING
	_drag(way, town, Vector2(5, 0), Vector2(5, -32))
	_drag(_brush(W.RIVER, 2.0), town, Vector2(-15, 0), Vector2(-15, -32))
	for side: S in [S.NORTH, S.EAST, S.SOUTH, S.WEST]:
		var route := TerrainData.create_new(64)
		_hill(route, 2)
		var previous := route.heights.duplicate()
		var before := _largest_cleft(route, side, town)
		route.connect_side(side, town, 8.0)
		_check(before > 0.3 and _largest_cleft(route, side, town) < 0.0001, "%s: edge fits exactly (offset before %.1f m)" % [S.keys()[side], before])
		var center := 64 * 129 + 64
		_check(route.heights[center] == previous[center], "%s: the center of the map stays untouched" % S.keys()[side])
	var route := TerrainData.create_new(64)
	route.connect_side(S.SOUTH, town, 8.0)
	_check(route.ground_at(Vector2(5, 31.5)) == B.PAVING and route.ground_at(Vector2(5, 20)) == B.MEADOW, "The road continues on the neighboring map")
	_check(route.water_at(Vector2(-15, 32)) > TerrainData.NO_WATER, "So does the river")
	var kink := 0.0
	for i in 129:
		var here := route.heights[route._edge_point(S.SOUTH, i, 1)] - route.heights[route._edge_point(S.SOUTH, i, 0)]
		var over_there := town.heights[town._edge_point(S.NORTH, i, 0)] - town.heights[town._edge_point(S.NORTH, i, 1)]
		kink = maxf(kink, absf(here - over_there))
	_check(kink < 0.25, "No visible kink at the border (%.2f m over 0.5 m)" % kink)
	# The second side must not distort the first again.
	var east := TerrainData.create_new(64)
	_hill(east, 3)
	route.connect_side(S.EAST, east, 8.0)
	var cleft := 0.0
	for i in 128:
		cleft = maxf(cleft, absf(route.heights[route._edge_point(S.SOUTH, i, 0)] - town.heights[town._edge_point(S.NORTH, i, 0)]))
	_check(cleft < 0.0001, "A second connection preserves the first")
	# Maps of different sizes, height offset.
	var big := TerrainData.create_new(128)
	big.connect_side(S.NORTH, town, 8.0, 0, 1.5)
	var i_big := big._edge_point(S.NORTH, 128 + 20, 0)
	var i_small := town._edge_point(S.SOUTH, 64 + 20, 0)
	_check(is_equal_approx(big.heights[i_big], town.heights[i_small] + 1.5) and big.heights[0] == 0.0, "Smaller neighbors sit centered, height offset is respected")

	var a := TerrainWorld.new()
	var b := TerrainWorld.new()
	a.data = TerrainData.create_new(64)
	b.data = TerrainData.create_new(64)
	b.position = Vector3(64, 2, 8)
	for t: TerrainWorld in [a, b]:
		root.add_child(t)
		t.add_to_group(&"terrain_world_editor")
	var n := a.neighbor_on(S.EAST)
	_check(n.get("terrain") == b and n.lengthwise == 16 and is_equal_approx(n.height, 2.0) and a.neighbor_on(S.WEST).is_empty(), "Neighbor in the scene is recognized")
	a.free()
	b.free()


func _check_waterfall() -> void:
	print("Waterfall")
	var d := TerrainData.create_new(64)
	var p := _brush(W.PLATEAU, 9.0)
	p.angular = true
	p.step_height = 5.0
	_paint(p, d, [Vector2(-15, 0)])
	_drag(_brush(W.RIVER, 2.0), d, Vector2(-20, 0), Vector2(20, 0))
	var width := func(x: float) -> int:
		var points := 0
		for i in range(-20, 21):
			points += int(d.water_at(Vector2(x, i * 0.5)) > TerrainData.NO_WATER)
		return points
	_check(range(-5, 6).all(func(x: int) -> bool: return width.call(x) == width.call(12.0)), "At the foot the river is as wide as everywhere (%d and %d points)" % [width.call(-3.5), width.call(12.0)])
	var wide := TerrainData.create_new(64)
	_paint(p, wide, [Vector2(-15, 0)])
	_drag(_brush(W.RIVER, 5.0), wide, Vector2(-20, 0), Vector2(20, 0))
	_check(wide.height_at(Vector2(-2.5, 0)) < wide.height_at(Vector2(12, 0)) - 0.2, "A wider one is deeper there")
	# Diagonal to the cliff: the fall lands in the water across its full width, then the river is at once as wide as usual.
	var crosswise := TerrainData.create_new(64)
	for z: float in [-14, 0, 14]:
		_paint(p, crosswise, [Vector2(-15, z)])
	var of := Vector2(-20, -9)
	var until := Vector2(20, 11)
	_drag(_brush(W.RIVER, 2.5), crosswise, of, until)
	var a := Vector2(crosswise.falls[0], crosswise.falls[1])
	var b := Vector2(crosswise.falls[2], crosswise.falls[3])
	var dry := 0
	for i in range(1, 10):
		for way: float in [0.8, 1.3, 1.8]:
			dry += int(crosswise.water_at(a.lerp(b, i * 0.1) + TerrainData.right_of(a, b) * way) == TerrainData.NO_WATER)
	var beside := 0
	var course := (until - of).normalized()
	for i in range(8, 30):
		for side: float in [-3.2, 3.2]:
			beside += int(crosswise.water_at((a + b) * 0.5 + course * i * 0.5 + course.orthogonal() * side) > TerrainData.NO_WATER)
	_check(dry == 0 and beside == 0, "Diagonal to the cliff nothing falls on the meadow (%d dry, %d too wide)" % [dry, beside])
	_check(d.height_at(Vector2(-10, 5)) == 5.0, "The cliff next to it stays")
	# Round cliff: no single rock spikes may appear in front of it.
	var round_shape := TerrainData.create_new(64)
	p = _brush(W.PLATEAU, 8.0)
	p.step_height = 4.0
	_paint(p, round_shape, [Vector2(-12, 0)])
	var previous := round_shape.heights.duplicate()
	_drag(_brush(W.RIVER, 2.0), round_shape, Vector2(-16, 0), Vector2(20, 0))
	var tips := 0
	for i in round_shape.heights.size():
		var pos := Vector2(i % 129, i / 129) * 0.5 - Vector2.ONE * 32.0
		if absf(pos.y) > 2.5 and round_shape.heights[i] > previous[i] + 1.0:
			tips += 1
	_check(tips == 0, "Next to the fall no ground in front of the cliff is raised (%d points)" % tips)
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	_check(t._falls.get_children().any(func(k: Node) -> bool: return k is GPUParticles3D), "There is mist at the foot")
	var foot := t.nearest_water(TerrainWorld.WaterSource.WATERFALL, t.to_global(Vector3(0, 0, 0)))
	_check(t._falls.list.size() == 1 and foot.distance_to(Vector3(t._falls.list[0].center.x, t._falls.list[0].bottom, t._falls.list[0].center.y)) < 0.01, "The game finds the waterfall")
	t.waterfall_mist = false
	_check(t._falls.get_children().filter(func(k: Node) -> bool: return k is GPUParticles3D and not k.is_queued_for_deletion()).is_empty(), "Mist can be switched off")
	t.free()


func _check_nearby() -> void:
	print("Signals near water")
	var d := TerrainData.create_new(256)
	_drag(_brush(W.RIVER, 3.0), d, Vector2(-100, -60), Vector2(100, -60))
	_paint(_brush(W.LAKE, 6.0), d, [Vector2(-60, 0)])
	_paint(_brush(W.SEA, 40.0), d, [Vector2(60, 90)])
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var who := Node3D.new()
	root.add_child(who)
	t.player = who
	var reported := []
	t.water_range_entered.connect(func(source: TerrainWorld.WaterSource, pos: Vector3) -> void: reported.append([source, pos]))
	t.water_range_exited.connect(func(source: TerrainWorld.WaterSource) -> void: reported.append([source]))
	var go := func(pos: Vector2) -> Array: # What is reported on the way there.
		reported.clear()
		who.position = Vector3(pos.x, 0, pos.y)
		for i in 20:
			await physics_frame
		return reported.duplicate()
	_check((await go.call(Vector2(-60, 8))).is_empty(), "Too far away nothing is reported, not even at a lake")
	var here: Array = await go.call(Vector2(20, -40))
	_check(here.size() == 1 and here[0][0] == TerrainWorld.WaterSource.RIVER and absf(here[0][1].x - 20.0) < 2.1 and here[0][1].z < -55.0, "Close to a river there is a signal with the nearest place")
	_check((await go.call(Vector2(70, -45))).is_empty() and absf(t.nearest_water(TerrainWorld.WaterSource.RIVER, who.position).x - 70.0) < 2.1, "  once, and the place can be asked for on the way")
	_check((await go.call(Vector2(70, -57.0 + t.river_distance + 1.0))).is_empty(), "At the border the signals do not alternate")
	_check(await go.call(Vector2(70, -57.0 + t.river_distance + 4.0)) == [[TerrainWorld.WaterSource.RIVER]], "Farther away it is reported as left")
	here = await go.call(Vector2(60, 10))
	_check(here.size() == 1 and here[0][0] == TerrainWorld.WaterSource.SEA and absf(Vector2(here[0][1].x, here[0][1].z).distance_to(Vector2(60, 90)) - 40.0) < 4.0, "So is the shore of the sea")
	t.sea_distance = 12.0
	_check(await go.call(Vector2(60, 10)) == [[TerrainWorld.WaterSource.SEA]] and t.nearest_water(TerrainWorld.WaterSource.SEA, who.position) == Vector3.INF, "Another distance applies right away")
	t.sea_distance = 0.0
	_check((await go.call(Vector2(60, 50))).is_empty(), "  and 0 switches it off")
	await go.call(Vector2(20, -57))
	d.water.fill(TerrainData.NO_WATER)
	t.refresh(d.everything(), TerrainData.Layer.WATER)
	_check(await go.call(Vector2(20, -57)) == [[TerrainWorld.WaterSource.RIVER]], "Without water it is gone")
	who.free()
	t.free()
