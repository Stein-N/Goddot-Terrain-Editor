extends "res://tests/test_terrain.gd"
## Checks decals on all surfaces and the color tint.
## Usage: godot --headless --fixed-fps 60 --path . --script res://tests/test_details.gd


func _run() -> void:
	_check_tint()
	await _check_patches()
	_check_stick()
	_check_types()
	_check_relief()
	_check_ground_shape()
	_check_fields()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


## Each field in the table survives a stroke, undo and a new size, whether it was empty before or not.
func _check_fields() -> void:
	print("Fields of a map")
	var r := Rect2i(3, 5, 7, 4)
	for what: StringName in TerrainData.FIELDS:
		var d := TerrainData.create_new(64)
		var empty := d.read(r, TerrainData.Layer.EVERYTHING)
		d._create_for(what)
		var field: Variant = d.get(what)
		for i in field.size():
			field[i] = i * 7 % 101 + 1
		d.set(what, field)
		var full := d.snapshot()
		var part := d.read(r, TerrainData.Layer.EVERYTHING)
		d.write(empty)
		var i := (6 * d.points() + 4) * int(TerrainData.FIELDS[what][1])
		var cleared: bool = d.get(what)[i] != full.get(what)[i] and d.get(what)[0] == full.get(what)[0] and d.get(what)[-1] == full.get(what)[-1]
		d.write(part)
		var back: bool = d.get(what) == full.get(what) and d.is_valid()
		d.write(d.in_size(128))
		var larger: bool = d.is_valid() and d.get(what)[((64 + 6) * d.points() + 64 + 4) * int(TerrainData.FIELDS[what][1])] == full.get(what)[i]
		d.write(d.in_size(64))
		_check(cleared and back and larger and (what == &"ground_b" or d.get(what) == full.get(what)), "%s: cleared %s, back %s, larger %s" % [what, cleared, back, larger])


## The collision of the ground is only updated where something changed.
func _check_ground_shape() -> void:
	print("Collision of the ground")
	var t := TerrainWorld.new()
	t.data = TerrainData.create_new(64)
	root.add_child(t)
	var fits := func() -> bool:
		var heights := (t._shape.shape as HeightMapShape3D).map_data
		return heights.size() == t.data.heights.size() and range(heights.size()).all(func(i: int) -> bool: return is_equal_approx(heights[i] * TerrainData.CELL, t.data.heights[i]))
	var p := _brush(W.RAISE, 6.0)
	p.begin(t.data, Vector2(-10, 5))
	p.dab(Vector2(-10, 5), 0.5)
	var stroke := p.finish()
	t.refresh(p.region, p.layers_mask)
	_check(t.data.height_at(Vector2(-10, 5)) > 0.1 and fits.call(), "Follows a stroke")
	t.apply_state(stroke.previous)
	_check(t.data.height_at(Vector2(-10, 5)) == 0.0 and fits.call(), "And undo")
	t.apply_state(stroke.following)
	t.apply_state(t.data.in_size(128))
	_check(fits.call(), "And a new size")
	t.free()


func _point(d: TerrainData, pos: Vector2) -> int:
	return (roundi((pos.y + d.size * 0.5) * 2.0) * d.points() + roundi((pos.x + d.size * 0.5) * 2.0)) * 4


func _check_tint() -> void:
	print("Tint")
	var d := TerrainData.create_new(64)
	var p := _brush(W.TINT, 5.0)
	p.strength = 0.5
	p.tint_color = Color(1.0, 0.5, 0.0)
	var stroke := _paint(p, d, [Vector2.ZERO, Vector2.ZERO, Vector2(1, 0)])
	var i := _point(d, Vector2.ZERO)
	_check(absi(d.tint[i + 3] - 128) <= 1 and absi(d.tint[i] - 128) <= 1 and absi(d.tint[i + 1] - 64) <= 1, "Half strength tints halfway, painting repeatedly does not add up")
	_check(d.tint[_point(d, Vector2(0, 4.5)) + 3] < 40 and d.tint[_point(d, Vector2(0, 7)) + 3] == 0, "Soft edge, nothing outside")
	d.write(stroke.previous)
	_check(d.tint[i + 3] == 0, "Undo")
	d.write(stroke.following)
	p.reverse = true
	_paint(p, d, [Vector2.ZERO])
	_check(d.tint[i + 3] == 0, "Shift takes the color back")
	p.reverse = false
	p.strength = 1.0
	d = TerrainData.create_new(64)
	_paint(p, d, [Vector2.ZERO])
	d.write(d.in_size(128))
	_check(d.is_valid() and d.tint[_point(d, Vector2(-1, 0)) + 3] > 250, "Resizing the map keeps it")
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	_check(t._texture_tint != null and t._texture_tint.get_width() == d.points(), "Is displayed")
	d.tint.fill(0)
	t._load_tint(d.points())
	_check(t._texture_tint == null, "Once everything is erased, it costs nothing any more")
	t.free()


func _world(d: TerrainData) -> TerrainWorld:
	var t := TerrainWorld.new()
	t.remember_hittable = true
	t.data = d
	root.add_child(t)
	return t


func _check_patches() -> void:
	print("Surface under the mouse")
	var d := TerrainData.create_new(64)
	_plateau(d, Vector2(-20, 0), 6.0)
	_drag(_row(_type("2c_city_wall"), 1.0), d, Vector2(0, -8), Vector2(0, 8))
	_drag(_row(_type("3_broadleaf_tree"), 3.0), d, Vector2(15, 10), Vector2(15, 10.1))
	var t := _world(d)
	var a := t._decal
	var b := a.key_at(Vector3(8, 10, 0), Vector3.DOWN)
	_check(b.ground and b.normal_vector.is_equal_approx(Vector3.UP) and absf(b.pos.y) < 0.01, "Ground")
	b = a.key_at(Vector3(-5, 1.0, 0.1), Vector3.LEFT)
	_check(b.ground and b.normal_vector.x > 0.85 and absf(b.pos.y - 1.0) < 0.05, "Cliff, surface faces sideways")
	b = a.key_at(Vector3(10, 1.5, 0.2), Vector3.LEFT)
	_check(not b.ground and not b.foreign and b.normal_vector.x > 0.95 and absf(b.pos.x - 0.4) < 0.1, "Wall from the right")
	b = a.key_at(Vector3(-5, 1.5, 0.2), Vector3.RIGHT)
	_check(b.normal_vector.x < -0.95 and absf(b.pos.x + 0.4) < 0.1, "Wall from the left")
	var tree := Vector2(d.objects[1][0], d.objects[1][1])
	b = a.key_at(Vector3(tree.x, 1.0, tree.y + 6), Vector3.FORWARD)
	_check(not b.ground and b.pos.distance_to(Vector3(tree.x, 1.0, tree.y)) < 0.5, "Tree trunk")
	_check(a.key_at(Vector3(0, 5, 0), Vector3.UP).is_empty(), "The sky hits nothing")
	var house := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(4, 4, 4)
	house.add_child(shape)
	house.position = Vector3(20, 2, -15)
	root.add_child(house)
	for i in 3:
		await physics_frame
	b = a.key_at(Vector3(20, 2, 0), Vector3.FORWARD)
	_check(b.foreign and b.normal_vector.is_equal_approx(Vector3.BACK) and absf(b.pos.z + 13.0) < 0.05, "Custom model in the scene, e.g. a house")
	b = a.key_at(Vector3(10, 1.5, 0.2), Vector3.LEFT)
	_check(not b.foreign, "The terrain's own wall does not count as foreign")
	house.free()
	t.free()


func _decal_type(name_: String) -> TerrainDecalType:
	return load("res://addons/terrain_editor/decals/%s.tres" % name_)


func _sticker(type: TerrainDecalType, size: float) -> Brush:
	var p := _brush(W.DECAL, size * 0.5)
	p.decal_type = type
	p.randomize_decal()
	return p


func _decals(t: TerrainWorld) -> Array:
	return t._decal.get_children().filter(func(k: Node) -> bool: return k is Decal and not k.is_queued_for_deletion())


func _check_stick() -> void:
	print("Sticking")
	var d := TerrainData.create_new(64)
	_drag(_row(_type("2c_city_wall"), 1.0), d, Vector2(0, -8), Vector2(0, 8))
	var t := _world(d)
	var trace := _decal_type("6_footprints")
	var p := _sticker(trace, 1.0)
	p.begin(d, Vector2.ZERO)
	for i in 5:
		p.stick(t._decal.key_at(Vector3(10 + i, 5, 10), Vector3.DOWN), Vector3.RIGHT)
	p.stick(t._decal.key_at(Vector3(10.1, 5, 10), Vector3.DOWN), Vector3.RIGHT)
	var stroke := p.finish()
	t.refresh(p.region, p.layers_mask)
	var k := _decals(t)
	_check(k.size() == 5, "Trail of five decals, nothing twice")
	_check((-k[0].basis.z).dot(Vector3.RIGHT) > 0.99 and k[0].basis.y.dot(Vector3.UP) > 0.99, "Footprints point in walking direction")
	_check(k[0].cull_mask == TerrainWorld.Decals.PLANE and t._tiles[0].layers & TerrainWorld.Decals.PLANE, "Affects the terrain, not characters")
	for i in 4:
		_paint(_brush(W.RAISE, 6.0), d, [Vector2(12, 10), Vector2(12, 10)])
	t.refresh(d.everything(), TerrainData.Layer.HEIGHT)
	_check(d.height_at(Vector2(12, 10)) > 1.0 and absf(_decals(t)[2].position.y - d.height_at(Vector2(12, 10))) < 0.01, "If the ground is raised, the decal moves with it")

	var moss := _decal_type("1_moss")
	p = _sticker(moss, 1.0)
	p.nearest_decal.rotation = 0.0
	p.begin(d, Vector2.ZERO)
	p.stick(t._decal.key_at(Vector3(10, 2, 0.3), Vector3.LEFT))
	p.finish()
	t.refresh(p.region, p.layers_mask)
	var face: Decal = _decals(t)[-1]
	_check(face.basis.y.dot(Vector3.RIGHT) > 0.99 and (-face.basis.z).dot(Vector3.UP) > 0.99, "On the wall the image is upright")
	_check(face.size.y * 0.5 < 0.8, "and does not reach through it")
	_check(d.decal_types.size() == 2, "Two types")

	p = _sticker(moss, 0.5)
	p.dispersion = 3.0
	p.push_button = t._decal.key_at
	p.begin(d, Vector2.ZERO)
	for i in 40:
		p.stick(t._decal.key_at(Vector3(-12, 5, 0), Vector3.DOWN))
	p.finish()
	var l := d.decal[1]
	var broad := 0.0
	for i in range(TerrainData.DECAL_STEP, l.size(), TerrainData.DECAL_STEP):
		broad = maxf(broad, Vector2(l[i] + 12.0, l[i + 2]).length())
	_check(l.size() / TerrainData.DECAL_STEP > 20 and broad > 1.5 and broad <= 3.01, "Scattering spreads them around (%.1f m)" % broad)

	var previous := d.decal[0].size()
	p.begin(d, Vector2.ZERO)
	p.tear_off(Vector3(-12, 0, 0), 4.0, moss)
	p.finish()
	_check(d.decal[1].size() == TerrainData.DECAL_STEP and d.decal[0].size() == previous, "Shift removes only the selected type nearby")
	_paint(_brush(W.ERASER, 12.0), d, [Vector2(8, 5)])
	_check(d.decal[0].is_empty() and d.decal[1].is_empty(), "The eraser removes all of them")
	d.write(stroke.following)
	_check(d.decal.size() == 1 and d.decal[0].size() == previous, "Redo brings the trail back")
	d.write(stroke.previous)
	_check(d.decal.is_empty() and d.is_valid(), "Undo back to the start")
	t.free()


func _check_types() -> void:
	print("Included and custom images")
	for file in DirAccess.get_files_at("res://addons/terrain_editor/decals"):
		if file.get_extension() == "tres":
			var type: TerrainDecalType = load("res://addons/terrain_editor/decals/" + file)
			_check(type.images.size() > 0 and type.images.all(func(b: Texture2D) -> bool: return b != null and b.get_width() == 256), "%s has %d images" % [type.name, type.images.size()])
	var image := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	var is_custom := TerrainDecalType.new()
	is_custom.images = [ImageTexture.create_from_image(image)] as Array[Texture2D]
	var decal := Decal.new()
	TerrainWorld.Decals.set_up(decal, is_custom, 7, Vector3.ZERO, Vector3.UP, 0.0, 2.0, true)
	_check(is_equal_approx(decal.size.x, 2.0) and is_equal_approx(decal.size.z, 1.0), "A custom image keeps its aspect ratio")
	_check(decal.cull_mask == TerrainWorld.Decals.ALL_LAYERS, "On foreign models it works everywhere")
	decal.free()
	var d := TerrainData.create_new(64)
	var p := _sticker(is_custom, 1.0)
	p.begin(d, Vector2.ZERO)
	p.stick({ pos = Vector3(20, 0, 20), normal_vector = Vector3.UP, ground = true, foreign = false })
	p.finish()
	d.write(d.in_size(128))
	var path := "user://test_details.res"
	ResourceSaver.save(d, path, ResourceSaver.FLAG_COMPRESS)
	var e: TerrainData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(e.is_valid() and e.decal == d.decal and e.decal[0].size() == TerrainData.DECAL_STEP, "Resizing, saving and loading")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check_relief() -> void:
	print("Normal maps and parallax")
	const Relief := preload("res://addons/terrain_editor/terrain_relief.gd")
	# A single bump: left of it the surface tilts to the left, above it upwards.
	var n := 64
	var h := PackedFloat32Array()
	h.resize(n * n)
	for i in n * n:
		h[i] = exp(-Vector2(i % n - 32, i / n - 32).length_squared() / 60.0)
	var b := Relief.from_heights(h, 12.0)
	_check(b.get_pixel(24, 32).r < 0.4 and b.get_pixel(40, 32).r > 0.6, "Tilt is correct left and right")
	_check(b.get_pixel(32, 24).g > 0.6 and b.get_pixel(32, 40).g < 0.4, "and top and bottom (OpenGL format)")
	_check(b.get_pixel(32, 32).b > 0.99 and absf(b.get_pixel(32, 32).r - 0.5) < 0.02, "Height is stored in blue")
	var map: Relief = load("res://addons/terrain_editor/grounds/relief.res")
	var good := 0
	for i in 8:
		var image := map.read(i)
		if image and image.get_size() == Vector2i(512, 512) and image.has_mipmaps():
			good += 1
	_check(good == 8, "All eight grounds have a relief")
	var seam := 0.0
	for i in 8:
		var image := map.read(i)
		var edge := 0.0
		var inner := 0.0
		for y in 512:
			edge += absf(image.get_pixel(511, y).b - image.get_pixel(0, y).b) / 512.0
			inner += absf(image.get_pixel(255, y).b - image.get_pixel(256, y).b) / 512.0
		seam = maxf(seam, edge - inner * 2.0)
	_check(seam < 0.02, "and tile without a seam (%.3f)" % seam)

	var t := TerrainWorld.new()
	t.data = TerrainData.create_new(64)
	var a := TerrainAppearance.new()
	t.appearance = a
	root.add_child(t)
	var layers_list: PackedInt32Array = t._material.get_shader_parameter(&"relief_layers")
	_check(layers_list[5] == 5 and layers_list[8] == -1, "Included grounds use it right away")
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	image.fill_rect(Rect2i(0, 0, 32, 64), Color.WHITE)
	var type := TerrainGroundType.new()
	type.texture_image = ImageTexture.create_from_image(image)
	a.set_custom(9, type)
	_check(t._material.get_shader_parameter(&"relief").get_layers() == 8, "A custom texture is only loaded once it is painted")
	var painter := _brush(W.GROUND, 3.0)
	painter.ground = 9
	t.apply_state(_paint(painter, t.data, [Vector2.ZERO]).following)
	layers_list = t._material.get_shader_parameter(&"relief_layers")
	var layers_mask: Texture2DArray = t._material.get_shader_parameter(&"relief")
	_check(layers_list[t._slots.find(9)] == 8 and layers_mask.get_layers() == 9, "A custom texture gets its own layer")
	a.assign(9, &"relief", 0.0)
	a.assign(3, &"relief", 2.0)
	layers_list = t._material.get_shader_parameter(&"relief_layers")
	var depths: PackedFloat32Array = t._material.get_shader_parameter(&"relief_depths")
	_check(layers_list[9] == -1 and is_equal_approx(depths[3], TerrainWorld.GROUND_DEPTHS[3] * 2.0), "Strength adjustable per ground, 0 is smooth")
	t.parallax = false
	_check(t._material.get_shader_parameter(&"parallax_range") == 0.0 and t._material.get_shader_parameter(&"relief") != null, "Parallax can be switched off separately")
	t.relief = false
	_check(t._material.get_shader_parameter(&"relief_layers")[5] == -1, "Relief can be switched off entirely")
	a.assign(5, &"texture_set", { texture_image = type.texture_image, normal_image = type.texture_image, height_image = null })
	_check(a.read(5, &"texture_image") == type.texture_image and a.read(5, &"normal_image") == type.texture_image, "Texture and normal map can be set together")
	t.free()
	for name_: String in ["1_moss", "2_cracks", "3_leaves", "6_footprints"]:
		if _decal_type(name_).normal_images.size() != _decal_type(name_).images.size():
			_check(false, "Normal maps for decal " + name_)
	_check(_decal_type("5_puddle").normal_images.is_empty(), "Decals have normal maps, the puddle stays smooth")
