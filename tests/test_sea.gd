extends "res://tests/test_terrain.gd"
## Checks the waves at the sea: distance to the shore, how far the water runs up the beach, floating objects and map borders. How
## it looks cannot be checked here.
## Usage: godot --headless --path . --script res://tests/test_sea.gd

const Sea := preload("res://addons/terrain_editor/terrain_sea.gd")
const Waves := preload("res://addons/terrain_editor/terrain_waves.gd")
const M := TerrainData.WaterKind.SEA


func _run() -> void:
	_check_spacing()
	_check_beach()
	_check_waves()
	_check_map()
	_check_two_maps()
	_check_neighbors()
	_check_concerns()
	_check_same_calculation()
	await _check_floaters()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


## A beach that drops into the sea to the south. The shoreline is at z = shore.
func _coast(shore := 0.0, steep := 0.1) -> TerrainData:
	var d := TerrainData.create_new(64)
	d.ensure_water()
	var n := d.points()
	for i in d.heights.size():
		var z := (i / n) * 0.5 - 32.0
		d.heights[i] = clampf((shore - z) * steep, -3.0, 2.0)
		if d.heights[i] < 0.0:
			d.water[i] = 0.0
			d.water_target[i] = 3.0
			d.water_kind[i] = M
	return d


func _check_spacing() -> void:
	print("Distance to the shore")
	var m := Sea.search(_coast(), 0.35)
	for z: float in [3.0, 8.0, 15.0]:
		var values: Vector4 = m.values_at(Vector2(5, z))
		_check(absf(values.x - z) < 0.8 and values.w > 0.9 and values.y == 1.0, "%.0f m out: %.2f m, outward to (%.1f, %.1f)" % [z, values.x, values.z, values.w])
	_check(is_equal_approx((m.values_at(Vector2(0, 31)) as Vector4).x, Sea.BROAD), "Far out the shore no longer matters")
	_check(Sea.search(TerrainData.create_new(64), 0.35) == null and Sea.search(_coast(), 0.0) == null, "Without sea or without waves there is nothing to calculate")
	var d := _coast()
	var n := d.points()
	for i in d.water.size():
		if d.water[i] > TerrainData.NO_WATER and i % n < 40:
			d.water_kind[i] = TerrainData.WaterKind.RIVER
	m = Sea.search(d, 0.35)
	_check((m.values_at(Vector2(-11, 10)) as Vector4).y < 0.1 and (m.values_at(Vector2(8, 10)) as Vector4).y > 0.95, "Toward a river mouth the waves fade out")


func _check_beach() -> void:
	print("Beach")
	var d := _coast()
	var n := d.points()
	var m := Sea.search(d, 0.35)
	var broad := 0
	while m.land_path[(64 - broad) * n + 60] >= 0.0:
		broad += 1
	_check(broad * 0.5 > 1.5 and broad * 0.5 < Sea.RUNOUT, "The water can run up %.1f m" % (broad * 0.5))
	var steep := Sea.search(_coast(0.0, 3.0), 0.35)
	var amount := 0
	for value in steep.land_path:
		amount += int(value > 0.6)
	_check(amount == 0, "Not on a steep coast")
	# Behind a dune there is a fetch, deeper than the sea.
	for x in range(50, 70):
		d.heights[63 * n + x] = 1.5
		d.heights[62 * n + x] = 1.5
		for z in range(56, 62):
			d.heights[z * n + x] = -0.4
	m = Sea.search(d, 0.35)
	_check(m.land_path[60 * n + 60] < 0.0, "A fetch behind a dune stays dry")
	var bytes: PackedByteArray = m.dampness(d)
	_check(bytes[100 * n + 60] == 0 and bytes[10 * n + 60] == 255 and bytes[63 * n + 30] > 0 and bytes[63 * n + 30] < 60, "The ground knows where it gets wet")


func _check_waves() -> void:
	print("Waves")
	var high := 0.4
	var deep := INF
	var tip := -INF
	var jump := 0.0
	var at_shore := [INF, -INF]
	for t in 400:
		var beat := t * 0.02
		for d: float in [-3.0, 0.0, 2.0, 5.0, 12.0, 24.0]:
			var y := Sea.wave(Vector2(3, 7), d, beat, high, 9.0)
			deep = minf(deep, y)
			tip = maxf(tip, y)
			jump = maxf(jump, absf(Sea.wave(Vector2(3, 7), d, beat + 0.005, high, 9.0) - y))
			jump = maxf(jump, absf(Sea.wave(Vector2(3.02, 7), d + 0.02, beat, high, 9.0) - y))
		at_shore = [minf(at_shore[0], Sea.wave(Vector2(3, 7), 0.0, beat, high, 9.0)), maxf(at_shore[1], Sea.wave(Vector2(3, 7), 0.0, beat, high, 9.0))]
	_check(tip < high * 1.3 and deep > -high, "Between %.2f and %.2f m at a wave height of 0.4 m" % [deep, tip])
	_check(at_shore[1] > high * 0.7 and at_shore[0] < 0.0, "At the shoreline from %.2f to %.2f m" % at_shore)
	_check(jump < 0.05, "The water does not jump anywhere (at most %.3f m)" % jump)
	# The crest approaches the shore.
	var crest := func(beat: float) -> float:
		var best_item := 5.0
		for k in 40:
			var d := 5.0 + k * 0.15
			if Sea.wave(Vector2.ZERO, d, beat, high, 9.0) > Sea.wave(Vector2.ZERO, best_item, beat, high, 9.0):
				best_item = d
		return best_item
	var start_point := 0.0
	while crest.call(start_point) < 9.0 or crest.call(start_point) > 10.5:
		start_point += 0.05
	_check(crest.call(start_point + 0.3) < crest.call(start_point) - 1.5, "The crests run toward the beach")


func _check_map() -> void:
	print("Map")
	var t := TerrainWorld.new()
	t.data = _coast()
	root.add_child(t)
	Waves.clock_time = 10.0
	var wet := Vector3(4, 0, 8)
	_check(t.water_height_at(wet, false) == 0.0 and absf(t.sea_wave_at(wet)) > 0.0 and is_equal_approx(t.water_height_at(wet), t.sea_wave_at(wet)), "The water level moves with the waves, on request without them")
	_check(is_equal_approx(t.water_depth_at(wet), 0.8), "The water depth is measured without waves")
	_check(t.sea_wave_at(Vector3(4, 0, -8)) == 0.0, "There are none on land")
	var patch_area := _patch_area(t)
	var heights := _highest_point(t)
	_check(heights > 0.2 and heights < 1.0, "The water surface reaches under the beach, up to %.2f m above the water level" % heights)
	t.sea_wave_height = 0.0
	_check(_patch_area(t) < patch_area and _highest_point(t) < 0.11 and t.sea_wave_at(wet) == 0.0, "Set to 0 everything lies still as before")
	t.sea_wave_height = 1.0
	_check(_highest_point(t) >= heights, "Higher waves run up further")
	# A lake beside it stays calm.
	var p := Brush.new()
	p.active_tool = Brush.Tool.LAKE
	p.radius = 5.0
	p.depth = 1.5
	p.begin(t.data, Vector2(0, -20))
	p.dab(Vector2(0, -20), 0.03)
	p.finish()
	t.refresh(p.region, p.layers_mask)
	_check(t.is_water(Vector3(0, 0, -20)) and t.sea_wave_at(Vector3(0, 0, -20)) == 0.0, "Lakes stay calm")
	t.free()


func _nets(t: TerrainWorld) -> Array:
	return t._water.surfaces.filter(func(m: MeshInstance3D) -> bool: return m.mesh != null).map(func(m: MeshInstance3D) -> Array: return m.mesh.surface_get_arrays(0))


func _patch_area(t: TerrainWorld) -> int:
	return _nets(t).reduce(func(s: int, a: Array) -> int: return s + a[Mesh.ARRAY_INDEX].size(), 0)


## Highest ground that still has a water surface above it.
func _highest_point(t: TerrainWorld) -> float:
	var out := -INF
	for a: Array in _nets(t):
		for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
			out = maxf(out, t.data.height_at(Vector2(p.x, p.z)))
	return out


func _check_two_maps() -> void:
	print("Two maps")
	var scene := Node3D.new()
	root.add_child(scene)
	var maps: Array[TerrainWorld] = []
	for k in 2: # The shore lies entirely on the first one, 4 m before the border.
		var t := TerrainWorld.new()
		t.data = _coast(28.0 - k * 64.0)
		t.position.z = k * 64.0
		scene.add_child(t)
		maps.append(t)
	maps[1]._water.check_sea_at_borders() # Otherwise happens by itself at the end of the frame.
	var broad := 0.0
	for x in range(-30, 31, 3):
		var a: Vector4 = maps[0]._water._sea.values_at(Vector2(x, 32))
		var b: Vector4 = maps[1]._water._sea.values_at(Vector2(x, -32))
		broad = maxf(broad, absf(a.x - b.x) + absf(a.y - b.y))
	_check(maps[0]._water._sea_next_door == [maps[1]] and maps[1]._water._sea_next_door == [maps[0]], "Both know each other")
	_check(broad < 0.35, "At the border the waves agree (%.2f)" % broad)
	scene.free()


## Neighbors read in one go give the same as asked point by point, even with maps of different sizes.
func _check_neighbors() -> void:
	print("Neighbors in one go")
	var scene := Node3D.new()
	root.add_child(scene)
	var t := TerrainWorld.new()
	t.data = _coast(28.0)
	scene.add_child(t)
	for pos: Vector2 in [Vector2(0, 64), Vector2(64, 0), Vector2(-96, 32)]:
		var nb := TerrainWorld.new()
		nb.data = TerrainData.create_new(128) if pos.x < 0.0 else _coast(28.0 - pos.y)
		if pos.x > 0.0:
			nb.data.water_kind.fill(TerrainData.WaterKind.LAKE)
		nb.position = Vector3(pos.x, 0, pos.y)
		scene.add_child(nb)
	t._water._check_sea()
	var fast: RefCounted = t._water._sea
	var individual := Sea.search(t.data, t.sea_wave_height, t._water._ground_next_door.bind(t._water._sea_next_door))
	_check(t._water._sea_next_door.size() == 3 and fast._has_mouth, "Three maps next to it, one with a lake")
	_check(fast._spacing == individual._spacing and fast._force == individual._force and fast.land_path == individual.land_path, "Both ways measure the same")
	# Measured on the side while painting already continues.
	t.sea_later = true
	for rear: bool in [false, true]:
		t.sea_in_background = rear
		t._water._sea = null
		t._water._whole_sea = true
		t.catch_up_sea()
		_check(not t._water._sea_run.is_empty() and (t._water._sea_run.index >= 0) == rear, "Measuring runs %s" % ["in the background" if rear else "step by step"])
		var h := t.data.heights.duplicate()
		t.data.heights.fill(5.0)
		while t._water._sea_run:
			OS.delay_msec(1)
			t.catch_up_sea()
		t.data.heights = h
		_check(t._water._sea._spacing == individual._spacing and t._water._sea._force == individual._force and t._water._sea.land_path == individual.land_path, "With the same result")
	t._water._whole_sea = true
	t.catch_up_sea()
	scene.free()
	_check(true, "A map may disappear in the meantime")


func _check_concerns() -> void:
	print("When it is measured again")
	var d := _coast(10.0)
	var m := Sea.search(d, 0.35)
	var n := d.points()
	var land := Rect2i(20, 5, 20, 20)
	_check(not m.concerns(d, land), "A hill inland does not concern the sea")
	for z in range(8, 20):
		for x in range(22, 38):
			d.water[z * n + x] = 0.0
			d.water_kind[z * n + x] = TerrainData.WaterKind.LAKE
	_check(not m.concerns(d, land), "Nor does a lake far away")
	_check(m.concerns(d, Rect2i(20, 80, 10, 10)), "On the beach it does")
	for i in d.water.size():
		if d.water_kind[i] == M and i % n < 60:
			d.water[i] = TerrainData.NO_WATER
			d.water_kind[i] = 0
	_check(m.concerns(d, Rect2i(10, 100, 10, 10)), "A vanished sea is noticed")


## Floating objects are calculated in GDScript, the image in the shader. Both versions must contain the same numbers.
func _check_same_calculation() -> void:
	print("Shader and floating objects")
	var numbers := RegEx.create_from_string("\\d+\\.\\d+")
	var collect := func(text: String, of: String, until: String) -> Array:
		var part := text.get_slice(of, 1).get_slice(until, 0)
		return numbers.search_all(part).map(func(m: RegExMatch) -> float: return m.get_string().to_float())
	var gd := FileAccess.get_file_as_string("res://addons/terrain_editor/terrain_sea.gd")
	var sh := FileAccess.get_file_as_string("res://addons/terrain_editor/shader/sea.gdshaderinc")
	var without := func(z: Array) -> Array: # TAU is written out in the shader.
		return z.filter(func(w: float) -> bool: return w < 6.28 or w > 6.29)
	_check(collect.call(gd, "func _offset", "static func _strength") == collect.call(sh, "float sea_offset", "float sea_strength"), "Offset")
	_check(without.call(collect.call(gd, "var surf :=", "return lerpf(shore")) == without.call(collect.call(sh, "float surf =", "// The crest")), "Surf and swell")
	_check(sh.contains("SEA_PEAK = %.1f" % Sea.PEAK) and sh.contains("SEA_RUNOUT = %.1f" % Sea.RUNOUT), "Run-up")


func _check_floaters() -> void:
	print("Floating objects")
	var t := TerrainWorld.new()
	t.data = _coast(-10.0, 0.3)
	t.sea_wave_height = 0.8
	root.add_child(t)
	var k := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 0.3
	k.add_child(shape)
	k.add_child(TerrainFloater.new())
	k.position = Vector3(0, 0.2, 2)
	root.add_child(k)
	var dist := 0.0
	var deep := INF
	var high := -INF
	for i in 480:
		await physics_frame
		if i > 90:
			dist = maxf(dist, absf(k.position.y - t.water_height_at(k.position)))
			deep = minf(deep, k.position.y)
			high = maxf(high, k.position.y)
	_check(high - deep > 0.35 and dist < 0.45, "It rises and falls by %.2f m and stays at the surface (at most %.2f m off)" % [high - deep, dist])
	k.free()
	t.free()
