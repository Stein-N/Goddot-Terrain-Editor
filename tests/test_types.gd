extends "res://tests/test_terrain.gd"
## Checks the categories of the rows, their preview images, custom types and bridges.
## Usage: godot --headless --fixed-fps 60 --path . --script res://tests/test_types.gd

const Preview := preload("res://addons/terrain_editor/terrain_preview.gd")
const Template := preload("res://addons/terrain_editor/terrain_template.gd")
const K := TerrainObjectType.Category
const FOLDER := "user://test_types"


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_check_categories()
	_check_preview()
	_check_bridge()
	await _check_walking_on()
	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _all() -> Array:
	return Array(DirAccess.get_files_at(TerrainObjectType.BUNDLED)).filter(func(d: String) -> bool: return d.get_extension() == "tres").map(func(d: String) -> TerrainObjectType: return load(TerrainObjectType.BUNDLED.path_join(d)))


func _check_categories() -> void:
	print("Categories")
	var all := _all()
	var amount := {}
	for t: TerrainObjectType in all:
		amount[t.group()] = amount.get(t.group(), 0) + 1
	_check(all.size() == 19 and [K.JETTY, K.BRIDGE, K.WALL, K.TREE, K.BUSH, K.PLANT, K.OTHER].all(func(k: int) -> bool: return amount.get(k, 0) > 0), "Every tool offers at least one shipped type %s" % amount)
	_check(all.all(func(t: TerrainObjectType) -> bool: return t.category != K.AUTOMATIC), "All have a fixed category")
	# Custom types from earlier versions know no category and must not disappear.
	var old := TerrainObjectType.new()
	var individual := old.group()
	old.kind = TerrainObjectType.Kind.CHAIN
	var chain := old.group()
	old.floats = true
	_check([individual, chain, old.group()] == [K.OTHER, K.WALL, K.JETTY], "Older custom types find their place by themselves")


func _check_preview() -> void:
	print("Preview images")
	var without := []
	for t: TerrainObjectType in _all():
		var image := Preview.image_of(t)
		if image == null or image.get_size() != Vector2i.ONE * Preview.RIM or image.is_invisible():
			without.append(t.name)
	_check(without.is_empty(), "Every shipped type brings one along %s" % [without if without else ""])
	var source := Image.create_empty(80, 40, false, Image.FORMAT_RGBA8)
	source.fill(Color.RED)
	var read_values := []
	for extension: String in ["png", "webp", "jpg", "svg", "bmp", "tga"]:
		var path := FOLDER.path_join("image." + extension)
		match extension:
			"png": source.save_png(path)
			"webp": source.save_webp(path)
			"jpg": source.save_jpg(path)
			"svg", "bmp", "tga":
				var file := FileAccess.open(path, FileAccess.WRITE)
				file.store_buffer(_as_svg() if extension == "svg" else (_as_bmp() if extension == "bmp" else _as_tga()))
				file.close()
		var image := Preview.read(path)
		if image and image.get_size() == Vector2i(128, 128) and image.get_pixel(64, 64).r > 0.9 and image.get_pixel(64, 64).g < 0.1:
			read_values.append(extension)
	_check(read_values.size() == 6, "Straight from the file, without import: %s" % [read_values])
	_check(Preview.read(FOLDER.path_join("image.png")).get_pixel(64, 5).a == 0.0, "Wide images stay undistorted")
	var type := TerrainObjectType.new()
	_check(Preview.path_of(type) == "" and Preview.image_of(type) == null, "Without an image there is none")
	source.save_webp(FOLDER.path_join("mein_jetty.webp"))
	ResourceSaver.save(type, FOLDER.path_join("mein_jetty.tres"))
	type = load(FOLDER.path_join("mein_jetty.tres"))
	_check(Preview.path_of(type).get_file() == "mein_jetty.webp", "An image with the name of the type is found")
	type.preview = FOLDER.path_join("image.jpg")
	_check(Preview.path_of(type).get_file() == "image.jpg", "The assigned one takes precedence")
	type.preview = FOLDER.path_join("is_missing.png")
	_check(Preview.path_of(type).get_file() == "mein_jetty.webp", "If it is missing, the other one counts again")
	var file := FileAccess.open(FOLDER.path_join("broken.png"), FileAccess.WRITE)
	file.store_string("not an image")
	file.close()
	print("  (The next PNG error is intended.)")
	_check(Preview.read(FOLDER.path_join("broken.png")) == null, "Broken files do no harm")


func _as_svg() -> PackedByteArray:
	return "<svg xmlns='http://www.w3.org/2000/svg' width='80' height='40'><rect width='80' height='40' fill='#ff0000'/></svg>".to_utf8_buffer()


## 80 x 40 pixels in red, 24 bit.
func _as_bmp() -> PackedByteArray:
	var b := PackedByteArray([0x42, 0x4D])
	b.resize(54 + 80 * 40 * 3)
	b.encode_u32(2, b.size())
	b.encode_u32(10, 54)
	b.encode_u32(14, 40)
	b.encode_s32(18, 80)
	b.encode_s32(22, 40)
	b.encode_u16(26, 1)
	b.encode_u16(28, 24)
	for i in 80 * 40:
		b[54 + i * 3 + 2] = 255
	return b


func _as_tga() -> PackedByteArray:
	var b := PackedByteArray([0, 0, 2])
	b.resize(18 + 80 * 40 * 3)
	b.encode_u16(12, 80)
	b.encode_u16(14, 40)
	b[16] = 24
	for i in 80 * 40:
		b[18 + i * 3 + 2] = 255
	return b


## A valley across the map, the bank on the right is higher.
func _valley() -> TerrainData:
	var d := TerrainData.create_new(64)
	var n := d.points()
	for i in d.heights.size():
		var x := (i % n) * 0.5 - 32.0
		d.heights[i] = (1.0 if x < 0.0 else 2.0) if absf(x) > 6.0 else -3.0
	return d


## Height of the walking surface at each segment, from left to right: [x, height].
func _walk_surface(t: TerrainWorld, d: TerrainData, type: TerrainObjectType) -> Array:
	var list := d.objects[d.types.find(type)]
	var resting_height := t._objects._span(type, list)
	var out := []
	for i in range(0, list.size(), TerrainData.STEP_SIZE):
		out.append([list[i], resting_height.call(Vector2(list[i], list[i + 1]))])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


func _check_bridge() -> void:
	print("Bridges")
	var d := _valley()
	var type := (_type("6a_wooden_bridge")).duplicate() as TerrainObjectType
	type.arch = 0.0
	_drag(_row(type, 1.0), d, Vector2(-8, 0), Vector2(8, 0))
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var course := _walk_surface(t, d, type)
	var beside := 0.0
	for p: Array in course:
		beside = maxf(beside, absf(p[1] - maxf(lerpf(1.0, 2.0, (p[0] + 8.0) / 16.0), d.height_at(Vector2(p[0], 0)))))
	_check(course.size() == 16 and beside < 0.1, "It spans straight from one bank to the other (%.3f m off)" % beside)
	var jetty := TerrainData.create_new(64)
	jetty.heights = d.heights.duplicate()
	_drag(_row(_type("6_jetty"), 1.0), jetty, Vector2(-8, 0), Vector2(8, 0))
	_check(t._objects._resting_height(Vector2.ZERO, true) < -2.9, "A jetty, in contrast, would follow the valley")
	type.arch = 0.1
	course = _walk_surface(t, d, type)
	_check(absf(course[7][1] - 1.5 - 1.6) < 0.1, "With an arch the middle is higher (%.2f m)" % course[7][1])
	type.arch = 0.0
	# Built on from the other side and connected in the middle, it is a single one.
	d.objects = [] as Array[PackedFloat32Array]
	d.types = [] as Array[TerrainObjectType]
	for pair: Array in [[Vector2(-8, 0), Vector2(-3, 0)], [Vector2(8, 0), Vector2(3, 0)], [Vector2(-3, 0), Vector2(3, 0)]]:
		_drag(_row(type, 1.0), d, pair[0], pair[1])
	course = _walk_surface(t, d, type)
	beside = 0.0
	for p: Array in course:
		if absf(p[0]) < 5.0:
			beside = maxf(beside, absf(p[1] - lerpf(1.0, 2.0, (p[0] + 8.0) / 16.0)))
	_check(beside < 0.02, "Built in three pieces it stays one bridge (%.3f m off)" % beside)
	# Two bridges on one map do not disturb each other.
	_drag(_row(type, 1.0), d, Vector2(-8, 20), Vector2(-8.0, 28))
	var resting_height := t._objects._span(type, d.objects[0])
	_check(absf(resting_height.call(Vector2(-8, 24)) - 1.0) < 0.01 and absf(resting_height.call(Vector2.ZERO) - 1.5) < 0.02, "Each follows only its own ends")
	# When one bank is raised, the whole bridge moves along, even in grid cells far away.
	var everything := t._objects._placed.duplicate()
	t._build_all_objects()
	everything = t._objects._placed.duplicate()
	var high := _brush(W.FLATTEN, 5.0)
	high.fixed_height = 6.0
	var stroke := _paint(high, d, [Vector2(11, 0)])
	t.refresh(stroke.following.region, TerrainData.Layer.HEIGHT)
	var left := t._block_at(Vector2(-4, 0))
	_check(t._objects._placed[left] != everything[left] and _walk_surface(t, d, type)[-1][1] > 2.5, "A raised bank takes it along")
	t.free()


func _check_walking_on() -> void:
	print("Walking across a bridge")
	for name_: String in ["6a_wooden_bridge", "6b_stone_bridge"]:
		var d := _valley()
		_drag(_row(_type(name_), 1.0), d, Vector2(-8, 0), Vector2(8, 0))
		var t := TerrainWorld.new()
		t.data = d
		root.add_child(t)
		var k := CharacterBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = CapsuleShape3D.new()
		shape.shape.radius = 0.3
		shape.shape.height = 1.6
		shape.position.y = 0.8
		k.add_child(shape)
		k.position = Vector3(-12, 1.2, 0)
		k.floor_snap_length = 0.3
		root.add_child(k)
		var deepest := INF
		for i in 400:
			await physics_frame
			k.velocity = Vector3(4.0, k.velocity.y - 18.0 / 60.0, 1.0 if i % 120 < 60 else -1.0) # Slightly diagonal, the railing stops the character.
			k.move_and_slide()
			deepest = minf(deepest, k.position.y)
		_check(k.position.x > 9.0 and deepest > 0.8, "%s: across with dry feet (x = %.1f, lowest point %.2f m)" % [_type(name_).name, k.position.x, deepest])
		k.free()
		t.free()
