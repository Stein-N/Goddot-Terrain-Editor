extends SceneTree
## Current, buoyancy and waves. Usage: godot --headless --fixed-fps 60 --path . --script res://tests/test_current.gd

const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const Waves := preload("res://addons/terrain_editor/terrain_waves.gd")
const W := Brush.Tool

var _error := 0
var _count := 0


func _init() -> void:
	_run_case.call_deferred()


func _run_case() -> void:
	_check_data()
	_check_net()
	await _check_character()
	await _check_floaters()
	await _check_waves()
	await _measure_tempo()
	print("\n%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check(good: bool, what: String) -> void:
	_count += 1
	if not good:
		_error += 1
	print("  %s  %s" % ["ok    " if good else "ERROR", what])


func _drag(d: TerrainData, w: Brush.Tool, radius: float, path: Array[Vector2], more := {}) -> Dictionary:
	var p := Brush.new()
	p.active_tool = w
	p.radius = radius
	for what: StringName in more:
		p.set(what, more[what])
	p.begin(d, path[0])
	if w in [W.PLATEAU, W.LAKE]:
		for pos in path:
			p.dab(pos)
	else:
		p.line(PackedVector2Array(path))
	return p.finish()


## Plateau, river with a waterfall and a lake at the end.
func _new_map() -> TerrainData:
	var d := TerrainData.create_new(64)
	_drag(d, W.PLATEAU, 14.0, [Vector2(-18, 0)], { angular = true, step_height = 4.0 })
	_drag(d, W.LAKE, 7.0, [Vector2(22, 0)], { depth = 3.0 })
	_drag(d, W.RIVER, 2.5, [Vector2(-28, 0), Vector2(22, 0)])
	return d


func _new_world(d: TerrainData) -> TerrainWorld:
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	return t


func _check_data() -> void:
	print("Remembering the current")
	var d := TerrainData.create_new(64)
	var stroke := _drag(d, W.RIVER, 3.0, [Vector2(20, 10), Vector2(-20, 10)], { current = 2.0 })
	var center := d.current_at(Vector2(0, 10))
	_check(center.distance_to(Vector2(-2, 0)) < 0.1, "A level river flows in the drawing direction (%s)" % center)
	_check(d.current_at(Vector2(0, 12)).length() < 1.5 and d.current_at(Vector2(0, 12)).x < -0.3, "Slower at the bank than in the middle")
	_check(d.current_at(Vector2(0, 0)) == Vector2.ZERO, "No current on land")
	var following := d.total()
	d.write(stroke.previous)
	_check(d.current_toward(d._nearest_point(Vector2(0, 10))) == Vector2.ZERO, "Undo takes it back")
	d.write(stroke.following)
	_check(d.current_x == following.current_x and d.current_z == following.current_z, "Redo brings it back")
	_drag(d, W.RIVER, 3.0, [Vector2(-20, 10), Vector2(20, 10)], { current = 0.5 })
	_check(d.current_at(Vector2(0, 10)).distance_to(Vector2(0.5, 0)) < 0.1, "Drawing over it changes direction and speed")

	var big := TerrainData.create_new(64)
	big.write(d.in_size(128))
	_check(big.current_at(Vector2(0, 10)).distance_to(Vector2(0.5, 0)) < 0.1, "Changing the map size keeps it")
	_drag(d, W.RIVER, 3.0, [Vector2(-32, -10), Vector2(32, -10)])
	var neighbor := TerrainData.create_new(64)
	neighbor.connect_side(TerrainData.MapSide.WEST, d)
	_check(neighbor.current_at(Vector2(-31.5, -10)).x > 0.7, "The neighboring map keeps flowing in the same direction")
	var path := "user://current_test.res"
	ResourceSaver.save(d, path, ResourceSaver.FLAG_COMPRESS)
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainData
	_check(loaded.current_x == d.current_x, "Saving and loading")
	DirAccess.remove_absolute(path)
	_drag(d, W.LAKE, 4.0, [Vector2(0, 10)])
	_drag(d, W.LAKE, 4.0, [Vector2(-10, -10)], { reverse = true })
	_check(d.current_x[d._nearest_point(Vector2(-10, -10))] == 0, "Filling in removes it")

	d = _new_map()
	_check(d.current_at(Vector2(22, 0)) == Vector2.ZERO and d.current_at(Vector2(10, 0)).x > 0.8, "It fades out in the lake")
	_drag(d, W.RIVER, 2.5, [Vector2(10, 20), Vector2(10, 28)])
	var old := _new_map()
	old.current_x = PackedByteArray()
	old.current_z = PackedByteArray()
	var t := _new_world(old)
	_check(t.current_at(Vector3(-16, 0, 0)) == Vector3.ZERO and t.current_at(Vector3(-4.5, 0, 0)).x > 1.5, "Older maps load, there it only pulls at the waterfall")
	t.data = _new_map()
	t.rotation.y = PI / 2
	_check(t.current_at(t.to_global(Vector3(-16, 0, 0))).distance_to(Vector3(0, 0, -1)) < 0.1, "Rotated maps return the world direction")
	t.free()


## Spots where water one meter apart runs against each other.
func _counterparts(d: TerrainData) -> int:
	var n := d.points()
	var amount := 0
	for i in n * n - 2 * n - 2:
		var v := d.current_toward(i)
		if v.length() < 0.15 or d.water[i] <= d.heights[i]:
			continue
		for k: int in [i + 2, i + 2 * n, i + 2 * n + 2, i + 2 * n - 2]:
			var u := d.current_toward(k)
			if d.water[k] > d.heights[k] and absf(d.water[k] - d.water[i]) < 0.45 and u.length() > 0.15 and u.normalized().dot(v.normalized()) < -0.5:
				amount += 1
	return amount


func _check_net() -> void:
	print("Connected rivers")
	# Three waterfalls, one shared outlet. Each stroke is drawn sometimes forwards, sometimes backwards, in two orders.
	var wrong := []
	var longest := 0
	for pattern in 12:
		var d := TerrainData.create_new(64)
		_drag(d, W.PLATEAU, 32.0, [Vector2(0, -50)], { angular = true, step_height = 2.0 })
		var strokes := [[Vector2(0, -28), Vector2(0, 24)], [Vector2(-18, -28), Vector2(-18, -8)], [Vector2(18, -28), Vector2(18, -8)],
				[Vector2(-18, -8), Vector2(-14, 3), Vector2(0, 8)], [Vector2(18, -8), Vector2(14, 3), Vector2(0, 8)]]
		if pattern % 3 == 2:
			strokes = [strokes[3], strokes[4], strokes[1], strokes[0], strokes[2]]
		for k in strokes.size():
			var path: Array[Vector2] = []
			path.assign(strokes[k])
			if (pattern * 7) >> k & 1:
				path.reverse()
			var clock_time := Time.get_ticks_msec()
			_drag(d, W.RIVER, 2.5, path)
			longest = maxi(longest, Time.get_ticks_msec() - clock_time)
		var down := [Vector2(0, 16), Vector2(0, -5), Vector2(-18, -9), Vector2(18, -9)].all(func(o: Vector2) -> bool: return d.current_at(o).y > 0.4)
		if _counterparts(d) > 0 or not down or d.current_at(Vector2(-9, 5)).x < 0.3 or d.current_at(Vector2(9, 5)).x > -0.3:
			wrong.append([pattern, _counterparts(d)])
	_check(wrong.is_empty(), "Three waterfalls flow together no matter how they are drawn %s (longest stroke %d ms)" % [wrong, longest])

	# An arm drawn outwards against the direction is a fork and stays one.
	var d := TerrainData.create_new(64)
	_drag(d, W.RIVER, 2.5, [Vector2(-28, 0), Vector2(28, 0)])
	var stroke := _drag(d, W.RIVER, 2.5, [Vector2(0, 0), Vector2(14, 20)])
	_check(d.current_at(Vector2(8, 11.4)).y > 0.5 and d.current_at(Vector2(-15, 0)).x > 0.8 and d.current_at(Vector2(15, 0)).x > 0.8 and _counterparts(d) == 0, "A fork flows into both arms")
	_drag(d, W.RIVER, 2.5, [Vector2(-14, -22), Vector2(-10, 0)])
	_check(d.current_at(Vector2(-12, -11)).y > 0.5 and _counterparts(d) == 0, "A tributary flows in")

	# Two rivers run towards each other: the new stroke gives way, the old water drains through it.
	d = TerrainData.create_new(64)
	_drag(d, W.RIVER, 2.5, [Vector2(-28, 0), Vector2(0, 0)])
	stroke = _drag(d, W.RIVER, 2.5, [Vector2(28, 0), Vector2(0, 0)])
	_check(d.current_at(Vector2(-15, 0)).x > 0.8 and d.current_at(Vector2(15, 0)).x > 0.8 and _counterparts(d) == 0, "Drawn against each other: it flows through")
	var finished := d.total()
	d.write(stroke.previous)
	_check(d.current_at(Vector2(-15, 0)).x > 0.8 and d.current_at(Vector2(15, 0)) == Vector2.ZERO, "Undo")
	d.write(stroke.following)
	_check(d.current_x == finished.current_x and d.current_z == finished.current_z, "Redo")

	# The waterfall supplies, the lake takes in. The piece in between is drawn the wrong way round.
	d = TerrainData.create_new(64)
	_drag(d, W.PLATEAU, 14.0, [Vector2(-18, 0)], { angular = true, step_height = 4.0 })
	_drag(d, W.LAKE, 7.0, [Vector2(22, 0)], { depth = 3.0 })
	_drag(d, W.RIVER, 2.5, [Vector2(-28, 0), Vector2(4, 0)])
	_drag(d, W.RIVER, 2.5, [Vector2(22, 0), Vector2(3, 0)])
	_check(d.current_at(Vector2(9, 0)).x > 0.5 and _counterparts(d) == 0, "From the waterfall into the lake, even when drawn backwards (%s)" % d.current_at(Vector2(9, 0)))

	# Around an island.
	d = TerrainData.create_new(64)
	_drag(d, W.RIVER, 2.0, [Vector2(-28, 0), Vector2(-10, 0)])
	_drag(d, W.RIVER, 2.0, [Vector2(10, 0), Vector2(28, 0)])
	_drag(d, W.RIVER, 2.0, [Vector2(-10, 0), Vector2(0, -10), Vector2(10, 0)])
	_drag(d, W.RIVER, 2.0, [Vector2(10, 0), Vector2(0, 10), Vector2(-10, 0)])
	_check(d.current_at(Vector2(0, -8.6)).x > 0.3 and d.current_at(Vector2(0, 8.6)).x > 0.3 and _counterparts(d) == 0, "Around an island it flows in the same direction on both sides (%s, %s, %d)" % [d.current_at(Vector2(0, -8.6)), d.current_at(Vector2(0, 8.6)), _counterparts(d)])


func _new_character(pos: Vector3) -> CharacterBody3D:
	var k := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.3
	shape.shape.height = 1.6
	shape.position.y = 0.8
	k.add_child(shape)
	root.add_child(k)
	k.position = pos
	return k


func _check_character() -> void:
	print("Characters in the river")
	var t := _new_world(_new_map())
	var k := _new_character(Vector3(-20, 2.7, 0))
	t.player = k
	for i in 120:
		await physics_frame
	_check(k.position.x > -18.6 and k.position.x < -17.5, "The current carries the character along (%.1f m in 2 s)" % (k.position.x + 20.0))
	k.position = Vector3(-20, 2.9, 0.8)
	for i in 1800:
		var deep := t.water_height_at(k.position) - k.position.y
		k.velocity.y = clampf((deep - 1.1) * 4.0, -2.0, 3.0) if deep > 1.0 else k.velocity.y - 0.3
		k.move_and_slide()
		await physics_frame
	_check(k.position.x > 2.0 and k.position.y < 0.0, "Even close to the bank it drifts past the waterfall (x = %.1f)" % k.position.x)
	k.velocity = Vector3.ZERO
	k.position = Vector3(-20, 3.6, 0)
	for i in 60:
		await physics_frame
	_check(absf(k.position.x + 20.0) < 0.01, "Ankle-deep it stands firm")
	k.position = Vector3(-20, 4.5, 0)
	for i in 60:
		await physics_frame
	_check(absf(k.position.x + 20.0) < 0.01, "The same on a jetty above it")
	k.position = Vector3(-20, 2.7, 0)
	t.current_pushes = false
	for i in 60:
		await physics_frame
	_check(absf(k.position.x + 20.0) < 0.01, "Can be switched off")
	_check(TerrainWorld.map_at(k, k.position) == t and TerrainWorld.map_at(k, Vector3(500, 0, 0)) == null, "Finding the map below a position")
	k.free()
	t.free()


func _check_floaters() -> void:
	print("Floating things")
	var t := _new_world(_new_map())
	var things: Array[RigidBody3D] = []
	for i in 3:
		var k := RigidBody3D.new()
		k.mass = [2.0, 20.0, 200.0][i]
		var shape := CollisionShape3D.new()
		shape.shape = [SphereShape3D.new(), BoxShape3D.new(), CylinderShape3D.new()][i]
		if i == 0: shape.shape.radius = 0.3
		elif i == 1: shape.shape.size = Vector3(1.0, 0.3, 1.0)
		else:
			shape.shape.radius = 0.3
			shape.shape.height = 1.2
		k.add_child(shape)
		k.add_child(TerrainFloater.new())
		root.add_child(k)
		k.position = Vector3(-24 + i * 3, 4.5, 0)
		things.append(k)
	for i in 300:
		await physics_frame
	_check(things.all(func(k: RigidBody3D) -> bool: return absf(k.position.y - 3.8) < 0.25 and k.get_child(1).in_water), "Light and heavy things float on top")
	_check(things[1].basis.y.y > 0.97 and absf(things[2].basis.y.y) < 0.3, "The raft lies flat, the barrel tips over")
	_check(things.all(func(k: RigidBody3D) -> bool: return k.linear_velocity.x > 0.6), "All of them drift downstream")
	for i in 60 * 34:
		await physics_frame
	_check(things.all(func(k: RigidBody3D) -> bool: return k.position.x > 3.0 and absf(k.position.y + 0.2) < 0.35), "They plunge down the waterfall and surface again %s" % [things.map(func(k: RigidBody3D) -> float: return snappedf(k.position.x, 0.1))])
	things[0].position = Vector3(0, 3, 20)
	things[0].linear_velocity = Vector3.ZERO
	for i in 240:
		await physics_frame
	_check(not things[0].get_child(1).in_water and things[0].position.y < 0.5, "On land it simply lies there as usual")
	var wrong := TerrainFloater.new()
	_check(wrong._get_configuration_warnings().size() == 1, "Warning when the floater is attached to the wrong node")
	wrong.free()
	for k in things:
		k.free()
	t.free()


func _check_waves() -> void:
	print("Waves")
	Waves.clear_out()
	var t := _new_world(_new_map())
	var second_item := _new_world(TerrainData.create_new(64))
	second_item.position.x = 64
	var k := _new_character(Vector3(22, -1.3, 0))
	t.player = k
	second_item.player = k
	for i in 3:
		await physics_frame
	_check(Waves._rings.size() == 1, "One ring when stepping in, even with two maps")
	for i in 30:
		await physics_frame
	_check(Waves._rings.size() == 1, "Standing still briefly makes no more")
	for i in 90:
		k.position.x = 20 + sin(i * 0.05) * 3.0
		k.position.z = cos(i * 0.05) * 3.0 - 3.0
		await physics_frame
	var fast := Waves._rings.size()
	_check(fast > 10, "Swimming leaves a wake (%d rings)" % fast)
	var circle: Vector4 = t._water_material.get_shader_parameter(&"ring_circle")
	_check(circle.w > 10.0 and second_item._water_material.get_shader_parameter(&"ring_circle") == circle, "The shader of both maps receives them")
	k.position = Vector3(0, 5, 20)
	for i in 200:
		await physics_frame
	_check(Waves._rings.is_empty() and t._water_material.get_shader_parameter(&"ring_circle").w == 0.0, "After that the water becomes smooth again")
	for i in 200:
		t.make_wave(Vector3(22, 0, 0))
	t.make_wave(Vector3(0, 0, 20))
	_check(Waves._rings.size() == Waves.MAX_COUNT, "At most %d rings, none on land" % Waves.MAX_COUNT)
	Waves.clear_out()
	t.waves = false
	t.make_wave(Vector3(22, 0, 0))
	_check(Waves._rings.is_empty(), "Waves can be switched off")

	# Anything that only drifts makes no wake.
	t.waves = true
	var pos := Vector3(-20, 3.8, 0)
	var start_point := Waves.clock_time
	while Waves.clock_time - start_point < 1.0: # For one second, no matter how many frames that is.
		pos.x = -20.0 + Waves.clock_time - start_point
		Waves.trace(7, pos, 3.0, Vector2(1, 0))
		await process_frame
	_check(Waves._rings.size() <= 1, "Drifting with the current makes no wake")
	k.free()
	t.free()
	second_item.free()
	Waves.clear_out()


func _measure_tempo() -> void:
	print("Speed")
	var t := _new_world(_new_map())
	var a := Time.get_ticks_usec()
	for i in 1000:
		t.current_at(Vector3(-16, 0, 0))
	print("  Querying the current: %.1f us" % ((Time.get_ticks_usec() - a) / 1000.0))
	var k := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	k.add_child(shape)
	var s := TerrainFloater.new()
	k.add_child(s)
	root.add_child(k)
	k.position = Vector3(-16, 3.8, 0)
	await physics_frame
	a = Time.get_ticks_usec()
	for i in 1000:
		s._physics_process(0.016)
	print("  One floater per step: %.1f us" % ((Time.get_ticks_usec() - a) / 1000.0))
	for i in 64:
		Waves.ring(Vector3(22, 0, 0), 1.0)
	a = Time.get_ticks_usec()
	for i in 200:
		Waves._image = -1
		Waves.further(0.0)
		Waves.apply_settings(t._water_material)
	print("  64 rings per frame: %.1f us" % ((Time.get_ticks_usec() - a) / 200.0))
	k.free()
	t.free()
	Waves.clear_out()
