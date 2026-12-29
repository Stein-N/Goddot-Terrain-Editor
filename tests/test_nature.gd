extends "res://tests/test_terrain.gd"
## Checks water depths, the sea and foliage.
## Usage: godot --headless --fixed-fps 60 --path . --script res://tests/test_nature.gd

const DRY := TerrainData.NO_WATER


func _run() -> void:
	_check_fixed_depth()
	_check_changing_depth()
	_check_afterwards()
	_check_sea()
	_check_foliage()
	await _check_foliage_scene()
	await _check_watertight()
	_measure_nature()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _water(w: Brush.Tool, radius: float, deep: float) -> Brush:
	var p := _brush(w, radius)
	p.depth = deep
	return p


func _deep(d: TerrainData, pos: Vector2) -> float:
	var w := d.water_at(pos)
	return w - d.height_at(pos) if w > DRY else 0.0


func _depths(d: TerrainData, about: Vector2, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for z in range(-int(radius), int(radius) + 1):
		for x in range(-int(radius), int(radius) + 1):
			if Vector2(x, z).length() <= radius:
				out.append(_deep(d, about + Vector2(x, z)))
	out.sort()
	return out


## Steepest spot under water in degrees.
func _steepest(d: TerrainData) -> float:
	var n := d.points()
	var steep := 0.0
	for z in n - 1:
		for x in n - 1:
			var i := z * n + x
			if d.water[i] > d.heights[i] and d.water[i + 1] > d.heights[i + 1] and d.water[i + n] > d.heights[i + n]:
				steep = maxf(steep, Vector2(d.heights[i + 1] - d.heights[i], d.heights[i + n] - d.heights[i]).length() / 0.5)
	return rad_to_deg(atan(steep))


func _check_fixed_depth() -> void:
	print("Fixed depth")
	for drop: Array in [[W.LAKE, 1.0], [W.LAKE, 15.0], [W.RIVER, 1.0], [W.RIVER, 5.0]]:
		var kind := TerrainData.WaterKind.LAKE if drop[0] == W.LAKE else TerrainData.WaterKind.RIVER
		var width := Brush.required_width(drop[1], kind, true)
		var d := TerrainData.create_new(128)
		var p := _water(drop[0], width * 0.5 + 0.5, drop[1])
		if drop[0] == W.LAKE:
			_paint(p, d, [Vector2.ZERO])
		else:
			_drag(p, d, Vector2(-30, 0), Vector2(30, 0))
		var center := _deep(d, Vector2.ZERO)
		_check(absf(center - drop[1]) < 0.15 and _steepest(d) < 45.0, "%s %.0f m deep at %.0f m width, shore %.0f degrees" % ["Lake" if drop[0] == W.LAKE else "River", center, width, _steepest(d)])
	var d := TerrainData.create_new(64)
	var p := _water(W.RIVER, 2.5, 5.0)
	_drag(p, d, Vector2(-20, 0), Vector2(20, 0))
	var flat_amount := _deep(d, Vector2.ZERO)
	d = TerrainData.create_new(64)
	p.shore_walkable = false
	_drag(p, d, Vector2(-20, 0), Vector2(20, 0))
	_check(flat_amount < 2.0 and absf(_deep(d, Vector2.ZERO) - 5.0) < 0.15, "Narrow river: walkable %.1f m, with a steep bank the full %.1f m" % [flat_amount, _deep(d, Vector2.ZERO)])
	d = TerrainData.create_new(64)
	_drag(_water(W.RIVER, 9.0, 12.0), d, Vector2(-20, 0), Vector2(20, 0))
	_check(_deep(d, Vector2.ZERO) <= 5.01, "A river never gets deeper than 5 m (%.1f m)" % _deep(d, Vector2.ZERO))


func _check_changing_depth() -> void:
	print("Varying depth")
	var d := TerrainData.create_new(256)
	var p := _water(W.LAKE, 30.0, 0.0)
	p.depth_mode = Brush.Depth.FROM_TO
	p.depth_from = 2.0
	p.depth_to = 9.0
	_paint(p, d, [Vector2(-50, 0), Vector2(0, 0), Vector2(50, 0)])
	var t := _depths(d, Vector2.ZERO, 17.0)
	t.append_array(_depths(d, Vector2(50, 0), 17.0))
	t.append_array(_depths(d, Vector2(-50, 0), 17.0))
	t.sort()
	_check(t[0] >= 1.99 and t[-1] <= 9.01, "From 2 to 9 m: never below or above (%.1f to %.1f)" % [t[0], t[-1]])
	_check(t[0] < 3.0 and t[-1] > 8.0, "and the range is fully used")
	for percent: float in [0.1, 0.5]:
		d = TerrainData.create_new(256)
		p = _water(W.LAKE, 30.0, 6.0)
		p.depth_mode = Brush.Depth.NATURAL
		p.variation_amount = percent
		_paint(p, d, [Vector2.ZERO])
		t = _depths(d, Vector2.ZERO, 16.0)
		var dist := 6.0 * percent
		_check(t[0] >= 6.0 - dist - 0.01 and t[-1] <= 6.0 + dist + 0.01 and t[-1] - t[0] > dist, "Natural 6 m +/- %.0f %%: %.1f to %.1f m" % [percent * 100, t[0], t[-1]])
	d = TerrainData.create_new(256)
	p = _water(W.LAKE, 30.0, 15.0)
	p.depth_mode = Brush.Depth.NATURAL
	p.variation_amount = 0.5
	_paint(p, d, [Vector2.ZERO])
	t = _depths(d, Vector2.ZERO, 9.0)
	_check(t[-1] <= 15.01, "Even with variation the lake stays at 15 m at most (%.1f)" % t[-1])


func _check_afterwards() -> void:
	print("Changing it later")
	var d := TerrainData.create_new(128)
	_paint(_water(W.LAKE, 8.0, 10.0), d, [Vector2.ZERO])
	var small := _deep(d, Vector2.ZERO)
	var previous := d.heights.duplicate()
	var stroke := _paint(_water(W.LAKE, 16.0, 10.0), d, [Vector2(12, 0)])
	_check(small < 7.0 and _deep(d, Vector2(12, 0)) > 9.8 and _steepest(d) < 45.0, "If the lake gets larger, it also gets deeper (%.1f -> %.1f m, %.0f degrees)" % [small, _deep(d, Vector2(12, 0)), _steepest(d)])
	d.write(stroke.previous)
	_check(d.heights == previous, "Undo restores the old bed exactly too")
	d.write(stroke.following)
	_paint(_water(W.LAKE, 22.0, 2.0), d, [Vector2(8, 0)])
	_check(absf(_deep(d, Vector2(8, 0)) - 2.0) < 0.1, "Painting over it with a different depth changes it")
	# A bed shaped by hand stays when painting continues far away.
	d = TerrainData.create_new(128)
	_paint(_water(W.LAKE, 14.0, 5.0), d, [Vector2(-20, 0)])
	_paint(_brush(W.RAISE, 4.0), d, [Vector2(-22, 0), Vector2(-22, 0), Vector2(-22, 0)])
	var hill := d.height_at(Vector2(-22, 0)) - d.height_at(Vector2(-16, 0))
	_paint(_water(W.LAKE, 10.0, 5.0), d, [Vector2(4, 0)])
	_check(hill > 0.5 and absf(d.height_at(Vector2(-22, 0)) - d.height_at(Vector2(-16, 0)) - hill) < 0.05, "A bed shaped by hand is kept")
	# Filling in must not leave a vertical wall behind.
	d = TerrainData.create_new(128)
	_paint(_water(W.LAKE, 22.0, 12.0), d, [Vector2.ZERO])
	var p := _water(W.LAKE, 10.0, 12.0)
	p.reverse = true
	_paint(p, d, [Vector2(0, 0)])
	_check(_steepest(d) < 45.0, "After filling in, the new shore slopes gently (%.0f degrees)" % _steepest(d))
	# Map without the new fields.
	d = TerrainData.create_new(64)
	_paint(_water(W.LAKE, 8.0, 3.0), d, [Vector2.ZERO])
	d.water_target = PackedFloat32Array()
	d.water_kind = PackedByteArray()
	var old := _deep(d, Vector2.ZERO)
	_paint(_water(W.LAKE, 8.0, 3.0), d, [Vector2(12, 0)])
	_check(d.is_valid() and absf(_deep(d, Vector2.ZERO) - old) < 0.3, "Lakes from older maps keep their depth")


func _check_sea() -> void:
	print("Sea")
	var d := TerrainData.create_new(256)
	var stretch: Array[Vector2] = []
	for i in 9:
		stretch.append(Vector2(-128 + i * 32, 80))
	for i in 9:
		stretch.append(Vector2(128 - i * 32, 115))
	_paint(_water(W.SEA, 30.0, 30.0), d, stretch)
	_check(absf(_deep(d, Vector2(0, 126)) - 30.0) < 0.1, "30 m deep far out, the map edge does not count as shore (%.1f m)" % _deep(d, Vector2(0, 126)))
	_check(_deep(d, Vector2(0, 54)) < 1.5 and _steepest(d) < 45.0, "Shallow beach in front, then walkably steep (%.0f degrees)" % _steepest(d))
	_check(d.ground_at(Vector2(0, 47)) == B.SAND, "With a sandy beach")
	_paint(_brush(W.RAISE, 20.0), d, [Vector2(0, -80), Vector2(0, -80), Vector2(0, -80), Vector2(0, -80)])
	_paint(_water(W.SEA, 15.0, 8.0), d, [Vector2(0, -80)])
	_check(is_equal_approx(d.water_at(Vector2(0, -80)), d.water_at(Vector2(0, 100))), "A second piece of sea has the same water level")
	_drag(_water(W.RIVER, 3.0, 2.0), d, Vector2(40, 0), Vector2(40, 60))
	_check(d.water_kind_at(Vector2(40, 10)) == 0 and d.water_kind_at(Vector2(40, 100)) == 2 and d.water_kind_at(Vector2(60, 0)) == -1, "River and sea are told apart")
	_check(_deep(d, Vector2(40, 58)) > 0.3, "The river flows into the sea without a dam")


func _foliage_type(name_: String) -> TerrainFoliageType:
	return load("res://addons/terrain_editor/foliage/%s.tres" % name_)


func _check_foliage() -> void:
	print("Painting foliage")
	var grass := _foliage_type("1_short_grass")
	var flowers := _foliage_type("2_wildflowers")
	var d := TerrainData.create_new(64)
	var p := _brush(W.FOLIAGE, 5.0)
	p.foliage_types = [grass, flowers] as Array[TerrainFoliageType]
	p.strength = 0.5
	var stroke := _paint(p, d, [Vector2.ZERO, Vector2.ZERO, Vector2(2, 0)])
	var i := 64 * 129 + 64
	_check(d.foliage.size() == 2 and d.foliage[0][i] == 128 and d.foliage[1][i] == 128, "Two types together, painting repeatedly does not pile up")
	p.strength = 1.0
	p.foliage_types = [flowers] as Array[TerrainFoliageType]
	p.reverse = true
	var way := _paint(p, d, [Vector2.ZERO])
	_check(d.foliage[1][i] == 0 and d.foliage[0][i] == 128, "Shift removes only the chosen ones")
	d.write(way.previous)
	_check(d.foliage[1][i] == 128, "Undo")
	var big := d.in_size(128)
	var e := TerrainData.create_new(64)
	e.write(big)
	_check(e.is_valid() and e.foliage[0][128 * 257 + 128] == 128, "Changing the map size keeps it")
	_paint(_brush(W.ERASER, 6.0), d, [Vector2.ZERO])
	_check(d.foliage[0][i] == 0 and d.foliage[1][i] == 0, "The eraser removes all of it")
	d.write(stroke.previous)
	_check(d.foliage.is_empty() and d.is_valid(), "Undone completely, nothing is left")


func _plants(t: TerrainWorld) -> int:
	t._foliage.build_everything()
	return t._foliage.count()


func _check_foliage_scene() -> void:
	print("Showing foliage")
	var type := TerrainFoliageType.new()
	var image := Image.create_empty(32, 64, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(12, 0, 8, 64), Color.GREEN)
	type.images = [ImageTexture.create_from_image(image)] as Array[Texture2D]
	type.density = 4.0
	type.image_height = 0.6
	var d := TerrainData.create_new(64)
	var p := _brush(W.FOLIAGE, 10.0)
	p.angular = true
	p.foliage_types = [type] as Array[TerrainFoliageType]
	_paint(p, d, [Vector2.ZERO])
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var full := _plants(t)
	_check(absf(full / (400.0 * 4.0) - 1.0) < 0.12, "Custom type from an image, density is right (%d instead of 1600)" % full)
	var bounds := t._foliage._get_variants(type)[0].mesh.get_aabb() as AABB
	_check(is_equal_approx(bounds.size.y, 0.6) and is_equal_approx(bounds.size.x, 0.3), "Image keeps its height and aspect ratio")
	var way := _brush(W.ROAD, 2.0)
	way.ground = B.PAVING
	var road := _drag(way, d, Vector2(-20, 0), Vector2(20, 0))
	t.refresh(d.everything(), TerrainData.Layer.EVERYTHING)
	var with_road := _plants(t)
	_check(with_road < full * 0.85, "Nothing grows on the road (%d)" % with_road)
	t.apply_state(road.previous)
	var sand := _brush(W.GROUND, 4.0)
	sand.ground = B.SAND
	var beach := _paint(sand, d, [Vector2.ZERO])
	t.refresh(d.everything(), TerrainData.Layer.EVERYTHING)
	_check(_plants(t) < full * 0.95, "Nor in the sand")
	t.apply_state(beach.previous)
	_check(_plants(t) == full, "Without the road everything is back, in the same places")
	_paint(_water(W.LAKE, 5.0, 2.0), d, [Vector2.ZERO])
	t.refresh(d.everything(), TerrainData.Layer.EVERYTHING)
	var at_lake := _plants(t)
	p.foliage_types = [_foliage_type("5_seagrass")] as Array[TerrainFoliageType]
	_paint(p, d, [Vector2.ZERO])
	t.refresh(d.everything(), TerrainData.Layer.FOLIAGE)
	var with_seagrass := _plants(t) - at_lake
	_check(at_lake < full * 0.85 and with_seagrass > 40 and with_seagrass < 200, "Only seagrass grows in the lake (%d), no land growth" % with_seagrass)
	t.free()

	d = TerrainData.create_new(256)
	p = _brush(W.FOLIAGE, 125.0)
	p.foliage_types = [_foliage_type("4_fern")] as Array[TerrainFoliageType]
	_paint(p, d, [Vector2.ZERO])
	t = TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var k := Camera3D.new()
	root.add_child(k)
	k.position = Vector3(-100, 2, 0)
	k.make_current()
	for i in 240:
		await process_frame
	var over_there := t._foliage._blocks.size()
	_check(over_there > 20 and over_there < 140, "Only blocks within view distance are built (%d of 256)" % over_there)
	k.position = Vector3(100, 2, 0)
	for i in 240:
		await process_frame
	var remote := 0
	for index: int in t._foliage._blocks:
		if t._foliage._center(index).x < -20.0:
			remote += 1
	_check(remote == 0 and t._foliage._blocks.size() > 20, "Farther away they are released again")
	t.queue_free()
	k.queue_free()
	await process_frame


func _measure_nature() -> void:
	print("Speed")
	var d := TerrainData.create_new(256)
	var p := _water(W.SEA, 30.0, 20.0)
	p.begin(d, Vector2(0, 100))
	var start := Time.get_ticks_usec()
	for i in 5:
		p.dab(Vector2(i * 10, 100))
	print("  Sea brush 60 m, per dab:           %.1f ms" % ((Time.get_ticks_usec() - start) / 5000.0))
	start = Time.get_ticks_usec()
	p.finish()
	print("  Laying the sea bed after a stroke: %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	d = TerrainData.create_new(128)
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	p = _brush(W.FOLIAGE, 4.0)
	p.foliage_types = [_foliage_type("1_short_grass"), _foliage_type("2_wildflowers")] as Array[TerrainFoliageType]
	p.begin(d, Vector2.ZERO)
	start = Time.get_ticks_usec()
	for i in 20:
		t.preview(p.dab(Vector2(i, 3)), p.dab_layers)
	print("  Foliage brush 8 m, per dab:        %.1f ms" % ((Time.get_ticks_usec() - start) / 20000.0))
	t.free()


func _check_watertight() -> void:
	print("Very dense foliage")
	var type := _foliage_type("1_short_grass").duplicate() as TerrainFoliageType
	var d := TerrainData.create_new(64)
	d.foliage[d.foliage_index(type)].fill(255)
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	type.density = 60.0
	t._foliage.rebuild()
	t._foliage.build_everything()
	var all := t._foliage.count()
	_check(absf(all / (64.0 * 64.0) - 60.0) < 1.5, "%d plants, %.1f per square meter" % [all, all / 4096.0])
	# In the game the build is spread over several frames. The result must be exactly the same.
	var finished := (t._foliage._blocks[5].get_child(0) as MultiMeshInstance3D).multimesh.buffer
	t._foliage.rebuild()
	var pieces := 0
	t._foliage._begin(5)
	while t._foliage._job:
		t._foliage._continue_building(t._foliage._job, Time.get_ticks_usec() + 100)
		pieces += 1
	_check(pieces > 3 and (t._foliage._blocks[5].get_child(0) as MultiMeshInstance3D).multimesh.buffer == finished, "Built in %d pieces, the result is the same" % pieces)
	t._foliage._begin(6)
	t._foliage._continue_building(t._foliage._job, 0.0)
	t._foliage._schedule(6)
	_check(t._foliage._job == null and t._foliage._open.has(6), "If the ground changes midway, the block starts over")
	t.free()
	await process_frame
