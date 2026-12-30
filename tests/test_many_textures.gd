extends "res://tests/test_terrain.gd"
## Checks replaced slope textures, relief strengths and the custom grounds and roads from the ninth slot on.
## Usage: godot --headless --path . --script res://tests/test_many_textures.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const A := preload("res://addons/terrain_editor/terrain_appearance.gd")


func _run() -> void:
	_check_replacement()
	_check_slots()
	_check_roads()
	_check_map()
	await _check_scene_textures()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _texture_image(color: Color, rim := 64) -> ImageTexture:
	var image := Image.create_empty(rim, rim, false, Image.FORMAT_RGB8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _ground(name_: String, color := Color.RED) -> TerrainGroundType:
	var type := TerrainGroundType.new()
	type.name = name_
	type.texture_image = _texture_image(color)
	return type


func _check_replacement() -> void:
	print("Replacing shipped slope textures")
	var a := A.new()
	var slate := A.SLOPE_REPLACEMENT + 2
	_check(a.read(slate, &"name") == "Slate" and a.read(slate, &"texture_image") == null and a.read(slate, &"relief") == 1.0 and a.read(slate, &"size") == A.SLOPE_TILE and a.slope_replacement.is_empty(), "Unchanged: name, relief and tile are right, nothing is saved")
	var previous: Variant = a.read(slate, &"texture_set")
	var create_new := _texture_image(Color.GREEN)
	a.assign(slate, &"texture_set", { texture_image = create_new, normal_image = null, height_image = null })
	a.assign(slate, &"relief", 2.0)
	_check(a.read(slate, &"texture_image") == create_new and a.read(slate, &"relief") == 2.0 and a.read(slate, &"name") == "Slate" and a.slopes().size() == 8, "Replaced, but it is still slate")
	_check(a.read(A.SLOPE_REPLACEMENT + 3, &"texture_image") == null and a.read(A.SLOPE_REPLACEMENT + 3, &"relief") == 1.0, "The others are not affected")
	a.assign(slate, &"texture_set", previous)
	_check(a.read(slate, &"texture_image") == null, "Back to the original")
	var path := "user://test_many_appearance.tres"
	ResourceSaver.save(a, path)
	_check((ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainAppearance).read(slate, &"relief") == 2.0, "Saving and loading")
	DirAccess.remove_absolute(path)


func _check_slots() -> void:
	print("Slots")
	var a := A.new()
	for i in 24:
		a.set_custom(a.free_slope(), _ground("Face %d" % i))
	for i in 16:
		a.set_custom(a.free_slot(), _ground("Way %d" % i))
	_check(a.slopes().size() == 32 and a.free_slope() == -1 and a.slope_name(31) == "Face 23", "24 custom slope textures")
	_check(a.grounds().size() == 24 and a.free_slot() == 24 and a.read(23, &"name") == "Way 15", "16 custom roads and grounds, and room for more")
	var d := TerrainData.create_new(64)
	_colorize_rock(d, Vector2.ZERO, 31)
	_check(d.slope_kind_at(Vector2.ZERO) == 31, "Even the last one can be chosen")


## Paints a rock area and gives it a texture.
func _colorize_rock(d: TerrainData, pos: Vector2, kind: int) -> void:
	var p := _brush(W.GROUND, 4.0)
	p.ground = B.ROCK
	_paint(p, d, [pos])
	var h := preload("res://addons/terrain_editor/terrain_slopes.gd").new(d)
	h.assign(d, h.at(pos), kind)


func _road(ground: int, radius := 2.0) -> Brush:
	var p := _brush(W.ROAD, radius)
	p.ground = ground
	return p


func _check_roads() -> void:
	print("Roads and grounds from the ninth slot on")
	for ground: int in [16, 19, 20, 23]:
		var d := TerrainData.create_new(64)
		_drag(_road(B.PAVING), d, Vector2(-20, 0), Vector2(20, 0))
		var stroke := _drag(_road(ground), d, Vector2(0, -20), Vector2(0, 20))
		var good := d.ground_at(Vector2.ZERO) == ground and d.ground_at(Vector2(0, 15)) == ground and d.ground_at(Vector2(10, 0)) == B.PAVING
		d.write(stroke.previous)
		good = good and d.ground_at(Vector2.ZERO) == B.PAVING and d.ground_at(Vector2(0, 15)) == B.MEADOW
		d.write(stroke.following)
		good = good and d.ground_at(Vector2.ZERO) == ground and d.is_valid()
		_drag(_road(9), d, Vector2(-20, 10), Vector2(20, 10))
		_paint(_paint_with(B.SAND), d, [Vector2(0, -12)])
		good = good and d.ground_at(Vector2(0, 10)) == 9 and d.ground_at(Vector2(0, -12)) == B.SAND
		var full := (64 * 129 + 64 - 24 * 129) * 4
		for c in 4:
			good = good and d.ground_e[full + c] == 0 and d.ground_f[full + c] == 0
		_check(good, "Slot %d: draw, undo, cross, paint over" % ground)
	var d := TerrainData.create_new(64)
	_drag(_road(9), d, Vector2(-20, 0), Vector2(20, 0))
	_check(d.ground_e.is_empty() and not d.ground_c.is_empty(), "Using only eight costs no memory for more")
	# Moving it later: the old course becomes meadow again, the junction is right again.
	_drag(_road(21), d, Vector2(0, -20), Vector2(0, 20))
	_drag(_road(17), d, Vector2(-10, -20), Vector2(-10, 20))
	var create_new := Lines.modified(d.lines[1], PackedVector2Array([Vector2(12, -20), Vector2(12, 20)]), {})
	var e := Lines.change(d, 1, create_new)
	_check(not e.is_empty() and d.ground_at(Vector2(0, 12)) == B.MEADOW and d.ground_at(Vector2(12, 12)) == 21 and d.ground_at(Vector2.ZERO) == 9 and d.ground_at(Vector2(-10, 0)) == 17, "Editing the line moves it cleanly")
	d.write(e.previous)
	_check(d.water.is_empty() and d.lines.size() == 3 and d.lines[1].points[0].x == 0.0, "On maps without water, undo also brings back the lines themselves")
	_check(d.ground_at(Vector2(0, 12)) == 21 and d.ground_at(Vector2(12, 12)) == B.MEADOW, "And back")


func _paint_with(ground: int) -> Brush:
	var p := _brush(W.GROUND, 3.0)
	p.ground = ground
	return p


func _check_map() -> void:
	print("Map")
	var d := TerrainData.create_new(64)
	_drag(_road(22), d, Vector2(-32, 0), Vector2(32, 0))
	var path := "user://test_many_map.res"
	ResourceSaver.save(d, path, ResourceSaver.FLAG_COMPRESS)
	var create_new := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainData
	DirAccess.remove_absolute(path)
	_check(create_new.is_valid() and create_new.ground_at(Vector2.ZERO) == 22, "Saving and loading")
	var neighbor := TerrainData.create_new(64)
	neighbor.connect_side(TerrainData.MapSide.WEST, d, 8.0)
	_check(neighbor.is_valid() and neighbor.surface_of(neighbor.ground_at(Vector2(-32, 0))) == 22, "Continues across the border when connecting maps")
	d.write(d.in_size(128))
	_check(d.is_valid() and d.ground_at(Vector2.ZERO) == 22, "Changing the map size keeps it")
	var type: TerrainFoliageType = load("res://addons/terrain_editor/foliage/1_short_grass.tres")
	var p := _brush(W.FOLIAGE, 6.0)
	p.foliage_types = [type] as Array[TerrainFoliageType]
	d = TerrainData.create_new(64)
	_paint(p, d, [Vector2.ZERO])
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	t._foliage.build_everything()
	var without := t._foliage.count()
	_drag(_road(22, 8.0), d, Vector2(-20, 0), Vector2(20, 0))
	t.rebuild()
	t._foliage.build_everything()
	_check(without > 100 and t._foliage.count() == 0, "Growth makes way for these roads too")
	t.free()


func _check_scene_textures() -> void:
	print("In the scene")
	var a := A.new()
	for i in 10:
		a.set_custom(a.free_slot(), _ground("Way %d" % i, Color.from_hsv(i / 10.0, 0.8, 0.8)))
	var t := TerrainWorld.new()
	t.appearance = a
	t.data = TerrainData.create_new(64)
	root.add_child(t)
	var read := func(what: StringName) -> Variant: return t._material.get_shader_parameter(what)
	var places := 0
	for found in RegEx.create_from_string("(?m)^uniform [bi]?vec\\d \\w+\\[(\\d+)\\]").search_all(TerrainWorld.SHADER.code):
		places += found.get_string(1).to_int()
	_check(places > 100 and places < 256 and not RegEx.create_from_string("(?m)^uniform (int|float|bool) \\w+\\[").search(TerrainWorld.SHADER.code), "The lists stay far below the 512 places of an Adreno 640, near that it draws all tiles in one spot (%d)" % places)
	_check(read.call(&"slope_tiles").size() % 4 == 0 and read.call(&"slope_relief_depths").size() % 4 == 0 and read.call(&"slope_relief_strengths").size() % 4 == 0, "Complete groups of four, Godot would leave out the rest")
	_check(read.call(&"slope_textures") == null and read.call(&"textures").size() == 16 and read.call(&"with_texture").size() == 24 and t._slots.size() == 8 and "#define SLOTS 8" in t._material.shader.code, "Unused ones are not loaded, and the shader stays small")
	t.apply_state(_drag(_road(17), t.data, Vector2(-20, 0), Vector2(20, 0)).following)
	_check(t._slots.size() == 10 and read.call(&"slots")[17] == 9 and "#define SLOTS 10" in t._material.shader.code, "Only the group with the painted path gets slots: %s" % [Array(t._slots).slice(8)])
	for i in range(8, 16):
		t.apply_state(_drag(_road(i, 1.0), t.data, Vector2(-30, -28 + i), Vector2(-20, -28 + i)).following)
	_check(t._slots.size() == 18 and "#define SLOTS 24" in t._material.shader.code, "With all ten it grows along")
	_check(read.call(&"more_layers") == 4 and read.call(&"ground_more").get_layers() == 4 and read.call(&"ground_layers")[17] >= 0 and read.call(&"ground_layers")[8] == -1 and t.ground_at(Vector3.ZERO) == &"Way 9", "The tenth custom path is loaded and has the right name")
	_colorize_rock(t.data, Vector2(0, 15), 2)
	t.refresh(t.data.everything(), TerrainData.Layer.GROUND)
	_check(read.call(&"slope_layers")[3] == 0 and read.call(&"slope_textures").get_layers() == 1 and read.call(&"ground_textures").get_layers() == 2, "Paths and slope textures each have their own stack")
	# The relief slider works the same for shipped, replaced and custom ones.
	var depth: float = read.call(&"slope_relief_depths")[3]
	a.assign(A.SLOPE_REPLACEMENT + 2, &"relief", 2.0)
	_check(is_equal_approx(read.call(&"slope_relief_strengths")[3], 2.0) and is_equal_approx(read.call(&"slope_relief_depths")[3], depth * 2.0), "Relief of the slate doubled")
	a.assign(A.SLOPE_REPLACEMENT + 2, &"relief", 0.0)
	_check(read.call(&"slope_relief_layers")[3] == -1, "0 makes it smooth")
	a.assign(A.SLOPE_REPLACEMENT + 2, &"relief", 1.5)
	a.assign(A.SLOPE_REPLACEMENT + 2, &"texture_set", { texture_image = _texture_image(Color.BLUE), normal_image = null, height_image = null })
	_check(read.call(&"slope_relief_layers")[3] >= 8 and is_equal_approx(read.call(&"slope_relief_strengths")[3], 1.5) and t.rock_at(Vector3(0, 0, 15)) == &"Slate", "Also with a replaced texture")
	for ground: int in [5, 9, 17]:
		a.assign(ground, &"relief", 2.5)
	var strengths: PackedFloat32Array = read.call(&"relief_strengths")
	_check(is_equal_approx(strengths[5], 2.5) and is_equal_approx(strengths[9], 2.5) and is_equal_approx(strengths[17], 2.5), "And for roads: shipped, custom, and custom from the ninth slot on")
	# The version for phones reads all grounds from the stack.
	_check("#define FAST 0" in t._material.shader.code, "On the PC the full shader applies by itself")
	t.ground_shader = 2
	var layers_list: PackedInt32Array = read.call(&"ground_layers")
	_check("#define FAST 1" in t._material.shader.code and "#define STACK 1" in t._material.shader.code and Array(layers_list).slice(0, t._slots.size()).all(func(l: int) -> bool: return l >= 0 and l < read.call(&"ground_textures").get_layers()), "Fast puts all ground textures into the stack")
	_check(read.call(&"ground_textures").get_width() == 512 and read.call(&"slope_textures").get_width() == 1024 and read.call(&"tiers") == Vector2(9.0, 10.0), "Small images are not enlarged, only next to larger ones")
	var large := _ground("Large")
	large.texture_image = _texture_image(Color.RED, 1024)
	a.set_custom(8, large)
	_check(read.call(&"ground_textures").get_width() == 1024 and read.call(&"tiers") == Vector2(10.0, 10.0), "With a large one of your own they are")
	_check(t.is_fast() and "#define DISPLAYS 0" in t._material.shader.code, "In the game without the editor overlays")
	t.ground_shader = 0
	_check("#define FAST 0" in t._material.shader.code and read.call(&"ground_layers")[0] == -1, "And back")
	t.free()
	await process_frame
