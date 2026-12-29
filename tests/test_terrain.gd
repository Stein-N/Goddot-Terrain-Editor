extends SceneTree
## Checks brushes, undo, collision, objects and saving without the editor.
## Usage: godot --headless --path . --script res://tests/test_terrain.gd

const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const W := Brush.Tool
const B := TerrainData.Ground

var _error := 0
var _count := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_heights()
	_check_smooth()
	_check_borders()
	_check_ground()
	_check_rows()
	_check_size()
	_check_ray()
	await _check_scene()
	await _check_walking()
	_check_save()
	_measure_tempo()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check(good: bool, what: String) -> void:
	_count += 1
	if not good:
		_error += 1
	print("  %s  %s" % ["ok    " if good else "ERROR", what])


func _brush(w: Brush.Tool, radius := 3.0) -> Brush:
	var p := Brush.new()
	p.active_tool = w
	p.radius = radius
	p.strength = 1.0
	return p


func _paint(p: Brush, d: TerrainData, positions: Array[Vector2]) -> Dictionary:
	p.begin(d, positions[0])
	for o in positions:
		p.dab(o)
	return p.finish()


func _drag(p: Brush, d: TerrainData, a: Vector2, b: Vector2) -> Dictionary:
	p.begin(d, a)
	p.line(PackedVector2Array([a, b]))
	return p.finish()


## How uneven the edge of a diagonally drawn plateau is, in meters. Measures where it lies at half height.
func _unrest(d: TerrainData, lengthwise: Vector2) -> float:
	var crosswise := Vector2(-lengthwise.y, lengthwise.x)
	var rim := PackedFloat32Array()
	for i in range(-60, 61):
		var way := 0.0
		while d.height_at(lengthwise * i * 0.13 + crosswise * way) > 1.0:
			way += 0.01
		rim.append(way)
	# Long curves are intended, only short jumps count.
	var sum_total := 0.0
	for i in range(3, rim.size() - 3):
		sum_total = maxf(sum_total, absf(rim[i] - (rim[i - 3] + rim[i + 3]) * 0.5))
	return sum_total


func _check_rim() -> void:
	for angle: float in [0.0, 25.0, 45.0, -45.0, 70.0]:
		var d := TerrainData.create_new(64)
		var lengthwise := Vector2.from_angle(deg_to_rad(angle))
		var crosswise := Vector2(-lengthwise.y, lengthwise.x)
		var p := _brush(W.PLATEAU, 4.0)
		p.begin(d, -lengthwise * 14.0)
		for i in 21:
			p.dab(lengthwise * (i - 10) * 1.4 + crosswise * sin(i * 1.7) * 0.25, 0.03)
		var previous := _unrest(d, lengthwise)
		var stroke := p.finish()
		var following := _unrest(d, lengthwise)
		# At every spot of the edge it must get steeper than 45 degrees (1.0) somewhere, otherwise one could walk up.
		var steep := INF
		for k in range(-60, 61):
			var here := 0.0
			for i in 50:
				var pos := lengthwise * k * 0.13 + crosswise * (2.75 + i * 0.05)
				here = maxf(here, (d.height_at(pos) - d.height_at(pos + crosswise * 0.25)) / 0.25)
			steep = minf(steep, here)
		_check(following < 0.08 and following < previous + 0.001 and steep > 1.25, "Edge at %d degrees: jaggedness from %.2f to %.2f m, everywhere steeper than %.1f" % [angle, previous, following, steep])
		var finished := d.heights.duplicate()
		d.write(stroke.previous)
		var empty := d.heights.count(0.0) == d.heights.size()
		d.write(stroke.following)
		if not empty or d.heights != finished:
			_check(false, "Undo and redo of the smoothed edge")


func _plateau(d: TerrainData, pos: Vector2, radius: float) -> Dictionary:
	var p := _brush(W.PLATEAU, radius)
	p.angular = true
	return _paint(p, d, [pos])


func _check_heights() -> void:
	print("Heights")
	var d := TerrainData.create_new(64)
	var empty := d.heights.duplicate()
	var stroke := _paint(_brush(W.RAISE), d, [Vector2(5, 5), Vector2(5, 5)])
	var high := d.height_at(Vector2(5, 5))
	_check(high > 0.3 and d.height_at(Vector2(5, 9)) == 0.0, "Raise lifts only inside the brush circle (%.2f m)" % high)
	var afterwards := d.heights.duplicate()
	d.write(stroke.previous)
	_check(d.heights == empty, "Undo restores the ground exactly")
	d.write(stroke.following)
	_check(d.heights == afterwards, "Redo as well")
	_paint(_brush(W.RAISE), d, [Vector2(-5, -5)])
	d.write(stroke.previous)
	d.write(stroke.following)
	_check(d.heights.size() == empty.size() and d.height_at(Vector2(-5, -5)) > 0.0, "Undo does not touch other places")
	_paint(_brush(W.LOWER), d, [Vector2(20, 20)])
	_check(d.height_at(Vector2(20, 20)) < 0.0, "Lower takes the ground down")

	d = TerrainData.create_new(64)
	_plateau(d, Vector2.ZERO, 6.0)
	_check(is_equal_approx(d.height_at(Vector2(4, 4)), 2.0) and d.height_at(Vector2(7, 0)) == 0.0, "Plateau is exactly one step high with a steep edge")
	_check_rim()
	_plateau(d, Vector2.ZERO, 3.0)
	_check(is_equal_approx(d.height_at(Vector2.ZERO), 4.0) and is_equal_approx(d.height_at(Vector2(5, 0)), 2.0), "Second plateau is one step above it")
	var p := _brush(W.PLATEAU, 3.0)
	_paint(p, d, [Vector2(-12, 0), Vector2(-6, 0), Vector2.ZERO])
	_check(is_equal_approx(d.height_at(Vector2.ZERO), 4.0), "Plateau does not lower higher terrain")

	d = TerrainData.create_new(64)
	_plateau(d, Vector2(10, 0), 6.0)
	_drag(_brush(W.RAMP, 2.0), d, Vector2(-2, 0), Vector2(5, 0))
	_check(absf(d.height_at(Vector2(1.5, 0)) - 1.0) < 0.05, "Ramp rises evenly")
	var steep := 0.0
	for i in range(-6, 24):
		steep = maxf(steep, absf(d.height_at(Vector2(i * 0.5 + 0.5, 0)) - d.height_at(Vector2(i * 0.5, 0))) / 0.5)
	_check(steep < 0.6, "Ramp is walkable (%.0f degrees)" % rad_to_deg(atan(steep)))


## Waves of every length must disappear, including those that exactly match the spacing of the averaged neighbors.
func _check_smooth() -> void:
	for radius: float in [4.0, 6.0, 10.0, 15.0, 20.0]:
		var worst := 0.0
		for points in range(2, 9):
			var d := TerrainData.create_new(128)
			var n := d.points()
			for z in n:
				for x in n:
					d.heights[z * n + x] = sin(TAU * x / points + 0.4) + sin(TAU * z / points + 0.4)
			var previous := _span(d)
			var p := _brush(W.SMOOTH, radius)
			p.begin(d, Vector2.ZERO)
			for i in 30:
				p.dab(Vector2.ZERO)
			worst = maxf(worst, _span(d) / previous)
		# Small brushes average only direct neighbors and take longer for long waves.
		_check(worst < (0.5 if radius < 6.0 else 0.1), "Smoothing with radius %d leaves at most %d %% of a wave" % [radius, roundi(worst * 100.0)])
	# A stuttering editor sends large time steps.
	var d := TerrainData.create_new(64)
	for i in d.heights.size():
		d.heights[i] = i % 2
	var p := _brush(W.SMOOTH, 4.0)
	p.begin(d, Vector2.ZERO)
	for i in 30:
		p.dab(Vector2.ZERO, 0.1)
	var center := d.heights.size() / 2
	_check(absf(d.heights[center] - d.heights[center + 1]) < 0.05, "Smoothing does not build up even with large time steps")


## Height difference around the center of the map.
func _span(d: TerrainData) -> float:
	var center := d.read(Rect2i(Vector2i.ONE * (d.points() / 2 - 4), Vector2i.ONE * 9), TerrainData.Layer.HEIGHT)
	var values := Array(center.heights)
	return values.max() - values.min()


func _check_borders() -> void:
	# A hollow on the left, zero in the middle, a bump on the right.
	var d := TerrainData.create_new(64)
	var n := d.points()
	for z in n:
		for x in n:
			d.heights[z * n + x] = signf(x - n / 2) * 2.0 if absi(x - n / 2) > 4 else 0.0
	var start := d.heights.duplicate()
	for lowering: bool in [false, true]:
		d.heights = start.duplicate()
		var p := _brush(W.RAISE, 10.0)
		p.limited = true
		p.reverse = lowering
		p.begin(d, Vector2.ZERO)
		for i in 60:
			p.dab(Vector2.ZERO)
		p.finish()
		var hollow := d.height_at(Vector2(-4, 0))
		var knoll := d.height_at(Vector2(4, 0))
		if lowering:
			_check(is_zero_approx(knoll) and hollow == -2.0, "Only wear down bumps: bump at %.2f, hollow stays at %.2f" % [knoll, hollow])
		else:
			_check(is_zero_approx(hollow) and knoll == 2.0, "Only fill hollows: hollow at %.2f, bump stays at %.2f" % [hollow, knoll])
	d.heights = start.duplicate()
	var p := _brush(W.FLATTEN, 6.0)
	p.fixed_height = 3.5
	var stroke := _paint(p, d, [Vector2(4, 0)])
	_check(is_equal_approx(d.height_at(Vector2(4, 0)), 3.5), "Flatten to a fixed height: %.2f m" % d.height_at(Vector2(4, 0)))
	d.write(stroke.previous)
	_check(d.heights == start, "Undo after flattening to a fixed height")
	p.fixed_height = NAN
	_paint(p, d, [Vector2(8, 0), Vector2(0, 0)])
	_check(is_equal_approx(d.height_at(Vector2.ZERO), 2.0), "Without a fixed height the first click counts")


func _check_ground() -> void:
	print("Ground and roads")
	var d := TerrainData.create_new(64)
	var p := _brush(W.GROUND)
	p.ground = B.SAND
	_paint(p, d, [Vector2.ZERO])
	_check(d.ground_at(Vector2.ZERO) == B.SAND and d.ground_at(Vector2(5, 0)) == B.MEADOW, "Paint sets the ground")
	p.ground = B.ROCK
	_paint(p, d, [Vector2.ZERO])
	_check(d.ground_at(Vector2.ZERO) == B.ROCK and d.ground_a[(64 * 129 + 64) * 4 + 1] == 0, "New ground replaces the old one completely")
	p.reverse = true
	_paint(p, d, [Vector2.ZERO])
	_check(d.ground_at(Vector2.ZERO) == B.MEADOW, "Shift paints meadow")

	_plateau(d, Vector2(10, 10), 6.0)
	_paint(_brush(W.GRASS, 4.0), d, [Vector2(-5, 10)])
	_check(d.grass_at(Vector2(-5, 10)) and not d.grass_at(Vector2(0, 10)), "Tall grass is placed")
	p = _brush(W.ROAD, 1.5)
	p.ground = B.PAVING
	var stroke := _drag(p, d, Vector2(-20, 10), Vector2(12, 10))
	_check(d.ground_at(Vector2(-10, 10)) == B.PAVING and d.ground_at(Vector2(12, 10)) == B.PAVING, "Road is paved all the way")
	_check(d.ground_at(Vector2(-10, 13)) == B.MEADOW, "Next to the road it stays meadow")
	_check(not d.grass_at(Vector2(-5, 10)) and d.grass_at(Vector2(-5, 13)), "Tall grass disappears on the road")
	var steep := 0.0
	for i in range(-40, 24):
		steep = maxf(steep, absf(d.height_at(Vector2(i * 0.5 + 0.5, 10)) - d.height_at(Vector2(i * 0.5, 10))) / 0.5)
	_check(steep < 0.7, "A road across a step becomes a ramp (%.0f degrees)" % rad_to_deg(atan(steep)))
	d.write(stroke.previous)
	_check(d.ground_at(Vector2(-10, 10)) == B.MEADOW and d.grass_at(Vector2(-5, 10)) and d.height_at(Vector2(3.5, 10)) == 0.0, "Undo takes back road, ramp and grass")


func _type(name_: String) -> TerrainObjectType:
	return load("res://addons/terrain_editor/objects/%s.tres" % name_)


func _row(type: TerrainObjectType, spacing: float) -> Brush:
	var p := _brush(W.ROW)
	p.type = type
	p.spacing = spacing
	return p


func _check_rows() -> void:
	print("Hedges and trees")
	var d := TerrainData.create_new(64)
	var p := _row(_type("1_hedge"), 2.0)
	var stroke := _drag(p, d, Vector2(-10, 0), Vector2(9, 0))
	var list := d.objects[0]
	var opening := 0.0
	for i in range(6, list.size(), 6):
		opening = maxf(opening, list[i] - list[i - 6] - (list[i + 4] + list[i - 2]) * 0.5)
	_check(list.size() / 6 == 10 and opening < 0.01, "A 19 m hedge consists of 10 pieces without a gap")
	_drag(p, d, Vector2(-10, 0), Vector2(9, 0))
	_check(d.objects[0].size() == list.size(), "The same hedge is not placed twice")
	d.write(stroke.previous)
	_check(d.objects.is_empty(), "Undo removes the hedge")
	d.write(stroke.following)

	p = _row(_type("4_conifer"), 2.5)
	p.rows = 3
	_drag(p, d, Vector2(-15, 10), Vector2(15, 10))
	_check(d.objects[1].size() / 6 == 13 + 12 + 13, "Three rows of trees, the middle one staggered")
	var r := _brush(W.ERASER, 4.0)
	var previous := d.objects[1].size()
	stroke = _paint(r, d, [Vector2(0, 10)])
	_check(d.objects[1].size() < previous and d.objects[0].size() == list.size(), "Eraser removes only objects inside the circle")
	d.write(stroke.previous)
	_check(d.objects[1].size() == previous, "Undo brings them back")


func _check_size() -> void:
	print("Map size")
	var d := TerrainData.create_new(64)
	_plateau(d, Vector2(10, -5), 4.0)
	_drag(_row(_type("2_fence"), 2.0), d, Vector2(-30, 0), Vector2(30, 0))
	var previous := d.total()
	var old := d.heights.duplicate()
	d.write(d.in_size(128))
	_check(d.is_valid() and d.size == 128 and is_equal_approx(d.height_at(Vector2(10, -5)), 2.0), "Enlarging keeps the content in its place")
	d.write(previous)
	_check(d.is_valid() and d.size == 64 and d.heights == old, "Undo restores the old size")


func _check_ray() -> void:
	print("Mouse ray")
	var d := TerrainData.create_new(64)
	_plateau(d, Vector2.ZERO, 5.0)
	var t := d.ray(Vector3(0, 20, 0.1), Vector3.DOWN)
	_check(absf(t.y - 2.0) < 0.01, "From above it hits the plateau")
	t = d.ray(Vector3(-30, 1, 0), Vector3.RIGHT)
	_check(absf(t.x + 5.0) < 0.6, "From the side it hits the cliff")
	_check(d.ray(Vector3(0, 20, 0), Vector3.UP) == Vector3.INF, "Into the sky it hits nothing")
	_check(d.ray(Vector3(100, 20, 0), Vector3.DOWN) == Vector3.INF, "Next to the map neither")


func _check_scene() -> void:
	print("Scene and physics")
	var d := TerrainData.create_new(64)
	seed(5)
	for i in 30:
		_paint(_brush(W.RAISE, 5.0), d, [Vector2(randf_range(-25, 25), randf_range(-25, 25))])
	_plateau(d, Vector2(-15, -15), 5.0)
	_drag(_row(_type("1_hedge"), 2.0), d, Vector2(-20, 10), Vector2(20, 10))
	_paint(_brush(W.GRASS, 3.0), d, [Vector2(10, -10)])
	var t := TerrainWorld.new()
	t.data = d
	t.position = Vector3(100, 5, -40)
	root.add_child(t)
	for i in 3:
		await physics_frame
	var space := t.get_world_3d().direct_space_state
	var largest := 0.0
	for i in 400:
		var pos := t.position + Vector3(randf_range(-31, 31), 0, randf_range(-31, 8))
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 50, pos + Vector3.DOWN * 50)
		var hit := space.intersect_ray(q)
		largest = maxf(largest, absf(hit.position.y - t.height_at(pos)) if hit else INF)
	_check(largest < 0.03, "Collision and height_at() agree (max. %.3f m)" % largest)
	var q := PhysicsRayQueryParameters3D.create(t.position + Vector3(0.3, 3, 5), t.position + Vector3(0.3, 0.6 + d.height_at(Vector2(0.3, 10)), 10))
	_check(not space.intersect_ray(q).is_empty(), "The hedge blocks the way")
	_check(t.is_tall_grass(t.position + Vector3(10, 0, -10)), "is_tall_grass() works with world coordinates")

	var events := { pure = 0, outward = 0, step_size = 0 }
	t.tall_grass_entered.connect(func() -> void: events.pure += 1)
	t.tall_grass_exited.connect(func() -> void: events.outward += 1)
	t.tall_grass_step.connect(func() -> void: events.step_size += 1)
	var s := Node3D.new()
	root.add_child(s)
	t.player = s
	for i in 101:
		s.global_position = t.position + Vector3(i * 0.2, 0, -10)
		s.global_position.y = t.height_at(s.global_position)
		await physics_frame
	await physics_frame
	_check(events.pure == 1 and events.outward == 1 and events.step_size in [5, 6], "Signals for tall grass (%s)" % events)
	_check(t.get_child_count(false) == 0, "None of it is saved with the scene")
	t.queue_free()
	s.queue_free()
	await process_frame


## Lets a character really walk: up along the road, but not past the cliff and hedge.
func _check_walking() -> void:
	print("Walking")
	var d := TerrainData.create_new(64)
	_plateau(d, Vector2(12, 0), 12.0)
	var p := _brush(W.ROAD, 1.5)
	p.ground = B.DIRT
	_drag(p, d, Vector2(-20, -6), Vector2(12, -6))
	_drag(_row(_type("1_hedge"), 2.0), d, Vector2(-8, 18), Vector2(-8, 28))
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	for drop: Array in [[-6.0, true, "The road leads up onto the plateau"], [6.0, false, "The cliff blocks the way"], [23.0, false, "The hedge blocks the way"]]:
		var k := CharacterBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = CapsuleShape3D.new()
		shape.shape.radius = 0.3
		shape.shape.height = 1.6
		shape.position.y = 0.8
		k.add_child(shape)
		k.position = Vector3(-15, 0.1, drop[0])
		root.add_child(k)
		for i in 360:
			await physics_frame
			k.velocity = Vector3(4.0, k.velocity.y - 0.3, 0)
			k.move_and_slide()
		var target := k.position.x > 5.0 and absf(k.position.y - t.height_at(k.position)) < 0.1
		_check(target == drop[1] and (not drop[1] or k.position.y > 1.9), "%s (x = %.1f, y = %.1f)" % [drop[2], k.position.x, k.position.y])
		k.queue_free()
	t.queue_free()
	await process_frame


func _check_save() -> void:
	print("Saving")
	var d := TerrainData.create_new(128)
	for i in 40:
		_paint(_brush(W.RAISE, 6.0), d, [Vector2(randf_range(-60, 60), randf_range(-60, 60))])
	_drag(_row(_type("3_broadleaf_tree"), 3.0), d, Vector2(-50, 0), Vector2(50, 0))
	var path := "user://test_map.res"
	ResourceSaver.save(d, path, ResourceSaver.FLAG_COMPRESS)
	var e: TerrainData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(e.is_valid() and e.heights == d.heights and e.objects == d.objects and e.types[0].name == "Broadleaf tree", "Map loads unchanged (%d KB)" % (FileAccess.get_file_as_bytes(path).size() / 1024))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _measure_tempo() -> void:
	print("Speed (128 m, 200 trees, 1/4 tall grass)")
	var d := TerrainData.create_new(128)
	_paint(_brush(W.GRASS, 32.0), d, [Vector2(-32, 0)])
	var p := _row(_type("3_broadleaf_tree"), 2.5)
	p.rows = 4
	_drag(p, d, Vector2(-60, 40), Vector2(60, 40))
	var t := TerrainWorld.new()
	t.data = d
	var start := Time.get_ticks_usec()
	root.add_child(t)
	print("  Building the map:         %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	for radius: float in [4.0, 10.0, 20.0]:
		p = _brush(W.RAISE, radius)
		p.begin(d, Vector2(20, 0))
		start = Time.get_ticks_usec()
		for i in 10:
			t.preview(p.dab(Vector2(20, 0)), p.dab_layers)
		print("  Brush %2d m, per dab:      %.1f ms" % [radius * 2, (Time.get_ticks_usec() - start) / 10000.0])
		p.finish()
	start = Time.get_ticks_usec()
	t.refresh(p.region, p.layers_mask)
	print("  Finishing a stroke:       %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	t.free()
