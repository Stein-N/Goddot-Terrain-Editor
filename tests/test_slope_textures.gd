extends "res://tests/test_terrain.gd"
## Checks slopes: finding, retexturing entirely, painting, default, custom ones, saving and what arrives at the shader.
## Usage: godot --headless --path . --script res://tests/test_slope_textures.gd


func _run() -> void:
	_check_files()
	_check_find()
	_check_placing()
	_check_growing()
	_check_painting()
	_check_map()
	_check_appearance()
	await _check_shader()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


const Slopes := preload("res://addons/terrain_editor/terrain_slopes.gd")
const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")


## Two plateaus with a steep edge, the northwestern one larger and higher.
func _landscape(rim := 64) -> TerrainData:
	var d := TerrainData.create_new(rim)
	for drop: Array in [[Vector2(-15, -15), 9.0, 6.0], [Vector2(16, 14), 5.0, 3.0]]:
		var p := _brush(W.PLATEAU, drop[1])
		p.step_height = drop[2]
		_paint(p, d, [drop[0]])
	return d


## Gives the slope at this place a texture.
func _colorize(d: TerrainData, pos: Vector2, kind: int) -> Dictionary:
	var h := Slopes.new(d)
	return h.assign(d, h.at(pos), kind)


const EDGE_A := Vector2(-15, -5.7) ## On the edge of the large plateau.
const EDGE_B := Vector2(16, 19.3) ## And on that of the small one.


func _check_files() -> void:
	print("Included textures")
	var relief: Resource = load("res://addons/terrain_editor/grounds/slope_relief.res")
	var grounds: Resource = load("res://addons/terrain_editor/grounds/relief.res")
	for kind in TerrainAppearance.SLOPE_KINDS.size():
		var with := TerrainAppearance.SLOPE_KINDS[kind]
		var t: Texture2D = load("res://addons/terrain_editor/grounds/%s.res" % ("rock" if kind == 0 else "slope_" + with.file))
		var image := t.get_image()
		if image.is_compressed():
			image.decompress()
		image = image.duplicate()
		image.clear_mipmaps()
		image.convert(Image.FORMAT_RGB8)
		# Tileable: the jump across the edge also occurs like this in the middle of the image.
		var gray := image.duplicate() as Image
		gray.convert(Image.FORMAT_L8)
		var d := gray.get_data()
		var n := image.get_width()
		var seam := false
		for crosswise: bool in [false, true]:
			var jump := func(s: int) -> int:
				var sum_total := 0
				for i in range(0, n, 4):
					sum_total += absi(d[s * n + i] - d[(s + 1) % n * n + i]) if crosswise else absi(d[i * n + s] - d[i * n + (s + 1) % n])
				return sum_total
			var highest_item := 0
			for s in range(7, n - 7, 6):
				highest_item = maxi(highest_item, jump.call(s))
			seam = seam or jump.call(n - 1) > highest_item * 1.25
		var small := image.duplicate() as Image
		small.resize(8, 8, Image.INTERPOLATE_BILINEAR)
		var average := Vector3.ZERO
		for i in 64:
			var c := small.get_pixel(i % 8, i / 8)
			average += Vector3(c.r, c.g, c.b) / 64.0
		var target_value := Vector3(with.color.r, with.color.g, with.color.b)
		var map: Image = grounds.read(TerrainData.Ground.ROCK) if kind == 0 else relief.read(kind)
		_check(not seam and average.distance_to(target_value) < 0.05 and map != null, "%s: tiles, color is right (%.3f off), with relief" % [with.name, average.distance_to(target_value)])


func _check_find() -> void:
	print("Finding slopes")
	var d := _landscape()
	var h := Slopes.new(d)
	_check(h.list.size() == 2 and h.list[0].points > h.list[1].points, "Two plateaus have two slopes, the larger one first (%d and %d points)" % [h.list[0].points, h.list[1].points])
	_check(h.at(EDGE_A) == 0 and h.at(EDGE_B) == 1 and h.at(Vector2(0, 0)) == -1 and h.at(Vector2(-15, -15)) == -1 and h.at(Vector2(99, 0)) == -1, "Can be found on the spot, there is none on top or on the plain")
	_check(h.vicinity(0) == "Northwest" and h.vicinity(1) == "Southeast" and absf(h.list[0].high - h.list[0].deep - 6.0) < 1.5, "With compass direction and height (%s, %.1f m)" % [h.vicinity(0), h.list[0].high - h.list[0].deep])
	_check(h.at(h.list[0].spot) == 0 and h.at(h.list[1].spot) == 1, "The remembered place lies on it")
	var outline := h.outline(1)
	_check(outline.count(1) > 20 and outline.count(1) < Array(h.number_ids).count(2) / 2, "The outline leaves the inside free (%d of %d points)" % [outline.count(1), Array(h.number_ids).count(2)])
	_check(Slopes.new(TerrainData.create_new(64)).list.is_empty() and Slopes.new(d, 90.0).list.is_empty(), "Flat land and switched-off rock have none")
	var p := _brush(W.GROUND, 4.0)
	p.ground = B.ROCK
	_paint(p, d, [Vector2(20, -20)])
	h = Slopes.new(d)
	_check(h.list.size() == 3 and h.at(Vector2(20, -20)) >= 0, "Painted rock counts too")
	var big := TerrainData.create_new(256)
	for i in big.heights.size():
		big.heights[i] = 14.0 * sin((i % 513) * 0.05) * cos((i / 513) * 0.06)
	var start := Time.get_ticks_msec()
	h = Slopes.new(big)
	print("  Largest map with %d slopes: %d ms" % [h.list.size(), Time.get_ticks_msec() - start])


func _check_placing() -> void:
	print("Whole slopes")
	var d := _landscape()
	_check(d.slope_kind_at(EDGE_A) == -1 and d.slope_kind.is_empty(), "Without a selection the default applies and costs no memory")
	var heights := d.heights.duplicate()
	var h := Slopes.new(d)
	var stroke := h.assign(d, h.at(EDGE_A), 2)
	var all_around := true
	for i in 24:
		all_around = all_around and d.slope_kind_at(Vector2(-15, -15) + Vector2.from_angle(i * TAU / 24.0) * 9.3) == 2
	_check(all_around and d.heights == heights, "One click gives the whole slope around it slate, the shape stays")
	_check(d.slope_kind_at(EDGE_B) == -1 and h.list[0].kind == 2, "The other one keeps its texture")
	d.write(stroke.previous)
	_check(d.slope_kind_at(EDGE_A) == -1, "Undo")
	d.write(stroke.following)
	_check(d.slope_kind_at(EDGE_A) == 2 and Slopes.new(d).list[0].kind == 2, "Redo")
	_check(h.assign(d, 0, 2).is_empty() and h.assign(d, -1, 3).is_empty() and h.assign(d, 7, 3).is_empty(), "The same one again or none selected: nothing to do")
	h.assign(d, 0, 0)
	_check(d.slope_kind_at(EDGE_A) == 0, "Rock face can be chosen explicitly too")
	h.assign(d, 0, -1)
	_check(d.slope_kind_at(EDGE_A) == -1, "Back to the default")
	# Older maps had several textures on one slope.
	d.slope_kind[d._nearest_point(EDGE_A)] = 5
	h = Slopes.new(d)
	_check(h.list[0].mixed and h.list[0].kind == -1, "Mixed ones are recognized")
	h.assign(d, 0, 3)
	_check(d.slope_kind_at(EDGE_A) == 3 and not Slopes.new(d).list[0].mixed, "And uniform the next time one is chosen")
	# Changing and undoing lines must not delete textures.
	var way := _brush(W.ROAD, 1.5)
	way.ground = B.PAVING
	_drag(way, d, Vector2(-28, -3), Vector2(0, -3))
	var e := Lines.change(d, 0, null)
	d.write(e.previous)
	_check(d.slope_kind_at(EDGE_A) == 3, "Undo of a road beside it leaves the texture in place")


func _check_growing() -> void:
	print("Slopes that grow")
	var d := _landscape()
	_colorize(d, EDGE_A, 2)
	var p := _brush(W.PLATEAU, 7.0)
	p.step_height = 6.0
	p.begin(d, Vector2(-15, -15))
	p._target_height = 6.0
	p.dab(Vector2(-4, -15))
	var stroke := p.finish()
	_check(Slopes.new(d).at(Vector2(-4, -7.7)) == 0 and d.slope_kind_at(Vector2(-4, -7.7)) == 2 and d.slope_kind_at(Vector2(3.3, -15)) == 2, "The new part gets the same texture")
	_check(d.slope_kind_at(EDGE_B) == -1, "The other slope does not")
	d.write(stroke.previous)
	_check(d.slope_kind_at(Vector2(3.3, -15)) == -1 and d.slope_kind_at(EDGE_A) == 2, "Undo takes that back too")


func _check_painting() -> void:
	print("Painting details")
	var d := _landscape()
	_colorize(d, EDGE_A, 2)
	var p := _brush(W.GROUND, 1.5)
	p.ground = B.FOREST_FLOOR
	var stroke := _paint(p, d, [EDGE_A])
	var i := d._nearest_point(EDGE_A)
	_check(d.slope_coverage[i] == 255 and d.ground_at(EDGE_A) == B.FOREST_FLOOR and d.slope_kind_at(EDGE_A) == 2, "Painted forest floor covers the rock, its texture stays")
	_check(d.slope_coverage[d._nearest_point(Vector2(-24.3, -15))] == 0, "Elsewhere rock still shows")
	d.write(stroke.previous)
	_check(d.slope_coverage.count(0) == d.slope_coverage.size() and d.ground_at(EDGE_A) == B.MEADOW, "Undo")
	p.strength = 0.5
	_paint(p, d, [EDGE_A])
	_check(absi(d.slope_coverage[i] - 128) < 3 and d.ground_a[i * 4 + 3] == 255, "Half strength covers halfway, no meadow shows through below (%d, %d)" % [d.slope_coverage[i], d.ground_a[i * 4 + 3]])
	p.strength = 1.0
	p.reverse = true
	_paint(p, d, [EDGE_A])
	_check(d.slope_coverage[i] == 0, "Shift uncovers the rock again")
	p.reverse = false
	_paint(p, d, [EDGE_A])
	p.ground = B.ROCK
	_paint(p, d, [EDGE_A])
	_check(d.slope_coverage[i] == 0, "So does painting rock")
	p.ground = B.DIRT
	_paint(p, d, [Vector2.ZERO])
	_check(d.slope_coverage[d._nearest_point(Vector2.ZERO)] == 0, "On the plain nothing remembers a coverage")
	var hill := _brush(W.PLATEAU, 3.0)
	hill.step_height = 4.0
	_paint(hill, d, [Vector2(1.5, 0)])
	_check(d.slope_coverage[d._nearest_point(Vector2(-1.5, 0))] == 0, "If painted ground becomes steep later, it shows rock as before")
	_paint(_brush(W.GROUND, 1.5), d, [EDGE_A])
	var way := _brush(W.ERASER, 3.0)
	_paint(way, d, [EDGE_A])
	var before := d.slope_coverage[i]
	way.also_ground = true
	_paint(way, d, [EDGE_A])
	_check(before == 255 and d.slope_coverage[i] == 0 and d.slope_kind_at(EDGE_A) == 2, "The eraser removes painted parts only with the ground, never the texture of the slope")


func _check_map() -> void:
	print("Map")
	var d := TerrainData.create_new(64)
	var p := _brush(W.PLATEAU, 6.0)
	p.step_height = 4.0
	_paint(p, d, [Vector2(32, 0)])
	const AT_EDGE := Vector2(30, 6)
	_colorize(d, AT_EDGE, 4)
	_paint(_brush(W.GROUND, 2.0), d, [Vector2(32, 6)])
	var path := "user://test_slope_textures.res"
	ResourceSaver.save(d, path, ResourceSaver.FLAG_COMPRESS)
	var create_new := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainData
	DirAccess.remove_absolute(path)
	_check(create_new.is_valid() and create_new.slope_kind == d.slope_kind and create_new.slope_coverage == d.slope_coverage and create_new.slope_coverage.count(255) > 3, "Saving and loading")
	var neighbor := TerrainData.create_new(64)
	neighbor.connect_side(TerrainData.MapSide.WEST, d, 8.0)
	_check(neighbor.slope_kind_at(Vector2(-32, 6)) == 4 and neighbor.slope_kind_at(Vector2(0, 0)) == -1 and neighbor.slope_coverage[neighbor._nearest_point(Vector2(-32, 6))] == 255, "Continues across the border when connecting")
	d.write(d.in_size(128))
	_check(d.is_valid() and d.slope_kind_at(AT_EDGE) == 4 and d.slope_coverage[d._nearest_point(Vector2(32, 6))] == 255, "Resizing the map keeps it")
	_check((load("res://example/example_map.res") as TerrainData).is_valid(), "Maps from version 1.0.0 still load")


func _check_appearance() -> void:
	print("Appearance")
	var a := TerrainAppearance.new()
	_check(a.default_slope == 0 and a.slopes().size() == 8 and a.slope_name(0) == "Rock face", "The factory default is Rock face")
	var type := TerrainGroundType.new()
	type.name = "Lava"
	a.set_custom(TerrainAppearance.SLOPE + 1, type)
	_check(a.slopes() == PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7, 9]) and a.slope_name(9) == "Lava" and a.free_slope() == TerrainAppearance.SLOPE and a.custom_items.is_empty(), "Custom ones have their own slots, the grounds stay untouched")
	var reported := [0]
	a.changed.connect(func() -> void: reported[0] += 1)
	a.assign(TerrainAppearance.SLOPE + 1, &"size", 7.0)
	a.assign(TerrainData.Ground.ROCK, &"default_slope", 9)
	_check(type.size == 7.0 and a.read(TerrainData.Ground.ROCK, &"default_slope") == 9 and reported[0] >= 2, "Changes arrive")
	a.set_custom(TerrainAppearance.SLOPE + 1, null)
	_check(a.slopes().size() == 8 and a.slope_name(9) == "Rock face", "Removed")


func _check_shader() -> void:
	print("In the scene")
	var a := TerrainAppearance.new()
	var t := TerrainWorld.new()
	t.appearance = a
	t.data = _landscape()
	root.add_child(t)
	const HERE := Vector3(-15, 0, -5.7)
	const OVER_THERE := Vector3(16, 0, 19.3)
	var read := func(what: StringName) -> Variant: return t._material.get_shader_parameter(what)
	_check(read.call(&"slope_layers")[0] == -1 and read.call(&"slope_textures") == null and "#define SLOPE_MAP 0" in t._material.shader.code, "Without a selection nothing extra is loaded")
	_check(t.rock_at(HERE) == &"Rock face", "Can be queried in the game")
	t.apply_state(_colorize(t.data, EDGE_A, 2).following)
	var layers_mask: Texture2DArray = read.call(&"slope_textures")
	_check(read.call(&"slope_layers")[3] == 0 and layers_mask.get_layers() == 1 and "#define SLOPE_MAP 1" in t._material.shader.code and t.rock_at(HERE) == &"Slate", "Selected slate is loaded on demand, nothing else")
	var spot := 7 * t.data.points() + 5
	var must_send := func() -> bool: return t._must_send(&"slopes", [t.data.slope_kind, t.data.slope_coverage, t.data.road_ground, t.data.road_edge, t.data.road_curb, t.data.curb_slots])
	_check(not must_send.call(), "What has not changed is not sent again")
	for kind: int in [3, 1]: # A brush changes the fields of the map itself, twice in a row.
		t.data.slope_kind[spot] = kind
		_check(must_send.call() and not must_send.call(), "A change in the middle of a stroke is")
	t.data.slope_kind[spot] = 0
	t.refresh(Rect2i(5, 7, 1, 1), TerrainData.Layer.GROUND)
	a.default_slope = 1
	_check(read.call(&"slope_layers")[0] >= 0 and read.call(&"slope_textures").get_layers() == 2 and t.rock_at(OVER_THERE) == &"Layered rock" and t.rock_at(HERE) == &"Slate", "A new default applies to all slopes without their own texture")
	_check(read.call(&"slope_relief_layers")[0] >= 8 and read.call(&"slope_relief_layers")[3] >= 8 and read.call(&"slope_relief_layers")[0] != read.call(&"slope_relief_layers")[3], "Each with its own relief")
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	image.fill(Color(0.8, 0.2, 0.1))
	var type := TerrainGroundType.new()
	type.name = "Lava"
	type.texture_image = ImageTexture.create_from_image(image)
	type.size = 7.0
	a.set_custom(TerrainAppearance.SLOPE, type)
	t.apply_state(_colorize(t.data, EDGE_B, 8).following)
	_check(read.call(&"slope_layers")[9] >= 0 and read.call(&"slope_tiles")[9] == 7.0 and t.rock_at(OVER_THERE) == &"Lava", "Custom texture")
	type.texture_image = null
	_check(read.call(&"slope_layers")[9] == -2, "Without a texture its color counts")
	a.set_custom(TerrainAppearance.SLOPE, null)
	_check(t.rock_at(OVER_THERE) == &"Layered rock" and read.call(&"slope_layers")[9] == read.call(&"slope_layers")[0], "Removed custom texture: the default again")
	t.apply_state(_paint(_brush(W.GROUND, 1.5), t.data, [EDGE_A]).following)
	var map := t._interlace([t.data.slope_kind, t.data.slope_coverage], t.data.points())
	var p := Vector2i(((EDGE_A + Vector2.ONE * 32.0) * 2.0).round())
	_check(map.get_format() == Image.FORMAT_RG8 and roundi(map.get_pixelv(p).r * 255.0) == 3 and map.get_pixelv(p).g > 0.99, "Texture and coverage arrive at the shader together")
	t.show_outline(Slopes.new(t.data).outline(0))
	_check(read.call(&"show_outline") and read.call(&"outline_map") != null, "The selected slope is outlined")
	t.show_outline(PackedByteArray())
	_check(not read.call(&"show_outline"), "And no longer without a selection")
	var start := Time.get_ticks_usec()
	t.preview(t.data.region_around(Vector2.ZERO, 5.0), TerrainData.Layer.GROUND)
	print("  Preview of a dab: %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	t.free()
	await process_frame
