extends "res://tests/test_terrain.gd"
## Checks the scatter brush, spawn zones, connecting maps, and the pool, mist and sound at the waterfall.
## Usage: godot --headless --fixed-fps 60 --path . --script res://tests/test_world.gd

const S := TerrainData.MapSide


func _run() -> void:
	_check_scattering()
	_check_zones()
	_check_connection()
	_check_waterfall()
	await _check_spawner()
	await _check_filled_zone()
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


func _simple_scene() -> PackedScene:
	var n := CharacterBody3D.new()
	var f := CollisionShape3D.new()
	f.shape = SphereShape3D.new()
	f.position.y = 0.5
	n.add_child(f)
	f.owner = n
	var s := PackedScene.new()
	s.pack(n)
	n.free()
	return s


func _new_zone(max_count: int, water := false) -> TerrainSpawnZone:
	var z := TerrainSpawnZone.new()
	z.max_count = max_count
	z.respawn_time = 3.0
	z.min_distance = 5.0
	z.max_distance = 25.0
	z.despawn_distance = 40.0
	var e := TerrainSpawnEntry.new()
	e.scene = _simple_scene()
	e.in_water = water
	e.space_needed = 1.5 if water else 0.7
	z.monster = [e] as Array[TerrainSpawnEntry]
	return z


func _check_zones() -> void:
	print("Painting spawn zones")
	var d := TerrainData.create_new(64)
	var p := _brush(W.ZONE, 8.0)
	p.zone = _new_zone(3)
	var stroke := _paint(p, d, [Vector2(-10, 0)])
	p.zone = _new_zone(4)
	_paint(p, d, [Vector2(10, 0)])
	_check(d.zone_at(Vector2(-10, 0)) == 1 and d.zone_at(Vector2(10, 0)) == 2 and d.zone_at(Vector2(0, 20)) == 0, "Two zones side by side")
	d.write(d.in_size(128))
	_check(d.is_valid() and d.zone_at(Vector2(10, 0)) == 2, "Changing the map size keeps them")
	d = TerrainData.create_new(64)
	p.zone = _new_zone(3)
	stroke = _paint(p, d, [Vector2(-10, 0)])
	d.write(stroke.previous)
	_check(d.zone_at(Vector2(-10, 0)) == 0 and d.zone_types.is_empty(), "Undo")
	d.write(stroke.following)
	_check(d.zone_at(Vector2(-10, 0)) == 1, "Redo")
	var first_item := p.zone
	for i in 2:
		p.zone = _new_zone(4 + i)
		_paint(p, d, [Vector2(-10 + 20 * (i + 1), 0)])
	var previous := d.read(d.everything(), TerrainData.Layer.ZONES)
	var center := d.zone_types[1]
	var latest := d.zone_types[2]
	d.write(d.without_zone(center))
	_check(d.is_valid() and not d.zone_types.has(center) and d.zone_at(Vector2(10, 0)) == 0, "Deleted zone is gone from the map")
	_check(d.zone_types[d.zone_at(Vector2(-10, 0)) - 1] == first_item and d.zone_types[d.zone_at(Vector2(30, 0)) - 1] == latest, "The other zones stay where they are")
	d.write(previous)
	_check(d.zone_types[d.zone_at(Vector2(10, 0)) - 1] == center and d.zone_types[d.zone_at(Vector2(30, 0)) - 1] == latest, "Undo deleting")
	for z in d.zone_types.duplicate():
		d.write(d.without_zone(z))
	_check(d.is_valid() and d.zones.is_empty() and d.zone_types.is_empty(), "After the last zone nothing is left")


func _check_spawner() -> void:
	print("Monsters appear")
	seed(9)
	var d := TerrainData.create_new(128)
	_paint(_brush(W.LAKE, 10.0), d, [Vector2(30, 0)])
	var zone := _new_zone(6)
	zone.monster.append(_new_zone(1, true).monster[0])
	var p := _brush(W.ZONE, 22.0)
	p.zone = zone
	_paint(p, d, [Vector2(0, 0), Vector2(24, 0)])
	var t := TerrainWorld.new()
	t.data = d
	t.position = Vector3(200, 3, 50)
	root.add_child(t)
	var s := Node3D.new()
	s.add_to_group(&"player")
	root.add_child(s)
	s.global_position = t.position + Vector3(15, 0, 0)
	t.player = s
	var positions: Array[Vector3] = []
	var way := [0]
	t.monster_appeared.connect(func(m: Node3D, z: TerrainSpawnZone) -> void:
		positions.append(m.global_position)
		if z != zone:
			_error += 1)
	t.monster_vanished.connect(func(_m: Node3D, _z: TerrainSpawnZone) -> void: way[0] += 1)
	for i in 360:
		await physics_frame
	_check(t.monster().size() == 6, "There are exactly as many as set (%d)" % t.monster().size())
	var wrong := 0
	var wet := 0
	for o in positions:
		if t.spawn_zone_at(o) != zone or o.distance_to(s.global_position) < 4.9:
			wrong += 1
		if t.is_water(o):
			wet += 1
			if absf(o.y - t.water_height_at(o)) > 0.01:
				wrong += 1
		elif absf(o.y - t.height_at(o)) > 0.1:
			wrong += 1
	_check(wrong == 0, "All in the zone, at a distance from the player and on the ground or water")
	_check(wet > 0 and wet < positions.size(), "Swimmers in the lake (%d), the others on land (%d)" % [wet, positions.size() - wet])
	t.monster()[0].queue_free()
	for i in 90:
		await physics_frame
	_check(t.monster().size() == 5, "After removal there is no immediate replacement")
	for i in 180:
		await physics_frame
	_check(t.monster().size() == 6, "but there is after the time that was set")
	s.global_position = t.position + Vector3(-60, 0, -60)
	for i in 60:
		await physics_frame
	_check(t.monster().is_empty() and way[0] == 6, "Far away from the player they disappear")
	s.global_position = t.position + Vector3(10, 0, 0)
	t.spawn_monsters = false
	for i in 60:
		await physics_frame
	_check(t.monster().is_empty(), "spawn_monsters turns everything off")
	t.queue_free()
	s.queue_free()
	await process_frame


func _check_filled_zone() -> void:
	print("Zone filled from the start")
	seed(4)
	var d := TerrainData.create_new(128)
	# One large zone around the player and a small one far away.
	var near := _new_zone(20)
	var remote := _new_zone(5)
	for z: TerrainSpawnZone in [near, remote]:
		z.from_the_start = true
		var p := _brush(W.ZONE, 18.0 if z == near else 5.0)
		p.zone = z
		_paint(p, d, [Vector2.ZERO if z == near else Vector2(52, 52)])
	var t := TerrainWorld.new()
	t.data = d
	t.position = Vector3(30, 2, -20)
	root.add_child(t)
	var s := Node3D.new()
	root.add_child(s)
	s.global_position = t.position
	t.player = s
	for i in 6:
		await physics_frame
	var in_zone := func(z: TerrainSpawnZone) -> Array: return t.monster().filter(func(m: Node3D) -> bool: return m.get_meta(&"spawn_zone") == z)
	_check(in_zone.call(near).size() == 20 and in_zone.call(remote).size() == 5, "After a tenth of a second both are full (%d and %d)" % [in_zone.call(near).size(), in_zone.call(remote).size()])
	var wrong := 0
	var quarter := {}
	for m: Node3D in t.monster():
		if t.spawn_zone_at(m.global_position) != m.get_meta(&"spawn_zone") or m.global_position.distance_to(s.global_position) < 2.9:
			wrong += 1
		if m.get_meta(&"spawn_zone") == near:
			quarter[Vector2i(int(m.global_position.x > t.position.x), int(m.global_position.z > t.position.z))] = true
	_check(wrong == 0 and quarter.size() == 4, "All in their zone, spread over the whole area and none on top of the player")
	s.global_position = t.position + Vector3(-500, 0, 0)
	for i in 60:
		await physics_frame
	_check(t.monster().size() == 25, "They stay even when the player is far away")
	s.global_position = t.position
	for m: Node3D in in_zone.call(near).slice(0, 2):
		m.queue_free()
	for i in 60:
		await physics_frame
	_check(in_zone.call(near).size() == 18, "Defeated ones are not replaced immediately")
	var newly_found: Array[Node3D] = []
	t.monster_appeared.connect(func(m: Node3D, _z: TerrainSpawnZone) -> void: newly_found.append(m))
	for i in 240:
		await physics_frame
	_check(in_zone.call(near).size() == 20 and newly_found.size() == 2 and newly_found.all(func(m: Node3D) -> bool: return m.global_position.distance_to(s.global_position) >= near.min_distance - 0.1), "Then new ones come, at a distance from the player")
	t.remove_monster()
	t.spawn_monsters = false
	for i in 40:
		await physics_frame
	var empty := t.monster().is_empty()
	t.spawn_monsters = true
	for i in 20:
		await physics_frame
	_check(empty and t.monster().size() == 25, "After remove_monster() the zone refills as soon as it is allowed again")
	t.free()
	s.free()

	# Without a player, and with more monsters than fit in.
	d = TerrainData.create_new(64)
	var narrow := _new_zone(40)
	narrow.from_the_start = true
	var p := _brush(W.ZONE, 2.5)
	p.zone = narrow
	_paint(p, d, [Vector2.ZERO])
	t = TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var clock_time := Time.get_ticks_msec()
	for i in 6:
		await physics_frame
	_check(t.monster().size() > 4 and t.monster().size() < 40, "Filled without a player, and only as many as there is room for (%d, %d ms)" % [t.monster().size(), Time.get_ticks_msec() - clock_time])
	t.free()
	await process_frame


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
	var sound: AudioStreamPlayer3D
	var mist: GPUParticles3D
	for k in t._falls.get_children():
		if k is AudioStreamPlayer3D: sound = k
		if k is GPUParticles3D: mist = k
	_check(sound != null and mist != null and sound.position.distance_to(mist.position) < 0.5, "Sound and mist sit at the foot")
	var w := sound.stream as AudioStreamWAV
	var jump := absi(w.data.decode_s16(0) - w.data.decode_s16(w.data.size() - 2))
	var tip := 0
	for i in range(0, w.data.size(), 2):
		tip = maxi(tip, absi(w.data.decode_s16(i)))
	_check(w.loop_mode == AudioStreamWAV.LOOP_FORWARD and tip > 4000 and tip < 32767 and jump < tip, "The noise is a loop without clipping (peak %d)" % tip)
	t.waterfall_mist = false
	_check(t._falls.get_children().filter(func(k: Node) -> bool: return k is GPUParticles3D and not k.is_queued_for_deletion()).is_empty(), "Mist can be switched off")
	t.free()
