extends "res://tests/test_terrain.gd"
## Checks that an appearance can offer more surfaces than a map can hold: each map remembers which ones it uses, also through undo,
## line editing, neighboring maps and the way to the tablet.
## Usage: godot --headless --path . --script res://tests/test_surfaces.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const Borders := preload("res://addons/terrain_editor/terrain_borders.gd")


func _run() -> void:
	_check_slots()
	_check_full()
	_check_undo()
	_check_lines()
	_check_world()
	_check_borders()
	_check_curbs()
	_check_kept()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _road(d: TerrainData, surface: int, z: float, radius := 1.5) -> Dictionary:
	var p := _brush(W.ROAD, radius)
	p.surface = surface
	return _drag(p, d, Vector2(-20, z), Vector2(20, z))


## The surface at a point, as the appearance numbers it.
func _at(d: TerrainData, z: float, x := 0.0) -> int:
	return d.surface_of(d.ground_at(Vector2(x, z)))


func _appearance(amount: int) -> TerrainAppearance:
	var a := TerrainAppearance.new()
	for i in amount:
		var type := TerrainGroundType.new()
		type.name = "Way %d" % i
		var image := Image.create_empty(16, 16, false, Image.FORMAT_RGB8)
		image.fill(Color.from_hsv(i / float(amount), 0.8, 0.8))
		type.texture_image = ImageTexture.create_from_image(image)
		a.set_custom(a.free_slot(), type)
	return a


func _check_slots() -> void:
	print("Slots")
	var d := TerrainData.create_new(64)
	_road(d, 263, 0)
	_road(d, 30, 10)
	_road(d, 263, -10)
	_check(d.ground_at(Vector2(0, 0)) == 8 and d.ground_at(Vector2(0, 10)) == 9 and d.ground_at(Vector2(0, -10)) == 8, "High numbers take the first slots")
	_check(_at(d, 0) == 263 and _at(d, 10) == 30 and d.ground_e.is_empty(), "And the map stays small")
	_road(d, B.PAVING, 20)
	_check(_at(d, 20) == B.PAVING, "Included ones need none")
	d = TerrainData.create_new(64)
	var p := _brush(W.ROAD, 1.5)
	p.ground = 13 # As in a map from an older version.
	_drag(p, d, Vector2(-20, 0), Vector2(20, 0))
	_check(d.ground_slots.is_empty() and _at(d, 0) == 13 and d.ground_of(13) == 13 and d.ground_of(12) == -1, "In older maps the numbers are the same")
	_road(d, 60, 10)
	_check(_at(d, 0) == 13 and _at(d, 10) == 60 and d.ground_at(Vector2(0, 10)) == 8, "They keep what is painted and take new ones")


func _check_full() -> void:
	print("Full")
	var d := TerrainData.create_new(64)
	for i in TerrainData.CUSTOM_SLOTS:
		_road(d, 20 + i, -30 + i * 3.5, 1.0)
	var before := d.snapshot()
	var p := _brush(W.ROAD, 1.0)
	p.surface = 50
	_check(p.full_message(d) != "" and not d.has_room_for(50) and d.has_room_for(20), "The seventeenth does not fit, and it says so")
	_check(_drag(p, d, Vector2(-20, 28), Vector2(20, 28)).is_empty() and d.ground_a == before.ground_a and d.heights == before.heights, "Then the stroke does nothing")
	var last := d.lines.size() - 1
	_check(_at(d, -30) == 20 and _at(d, -30 + 15 * 3.5) == 35, "All sixteen are there")
	Lines.change(d, last, null)
	_check(p.full_message(d) == "" and _road(d, 50, 28, 1.0).size() == 2 and _at(d, 28) == 50 and _at(d, -30) == 20, "Once one is gone, its slot is free again")


func _check_undo() -> void:
	print("Undo")
	var d := TerrainData.create_new(64)
	for i in TerrainData.CUSTOM_SLOTS - 1:
		_road(d, 20 + i, -30 + i * 3.5, 1.0)
	d.lines.clear()
	var paints := _brush(W.GROUND, 3.0)
	paints.surface = 70
	var steps := [_paint(paints, d, [Vector2(0, 26)])]
	_check(_at(d, 26) == 70, "The last slot")
	paints = _brush(W.GROUND, 6.0)
	paints.surface = B.SAND
	steps.append(_paint(paints, d, [Vector2(0, 26)]))
	paints = _brush(W.GROUND, 3.0)
	paints.surface = 71
	steps.append(_paint(paints, d, [Vector2(0, 26)]))
	_check(_at(d, 26) == 71 and d.ground_of(70) < 0, "Painted over, another one takes it")
	for i in [2, 1]:
		d.write(steps[i].previous)
	_check(_at(d, 26) == 70, "Undo also brings back what the slot stood for")
	for i in [1, 2]:
		d.write(steps[i].following)
	_check(_at(d, 26) == 71, "Redo")


func _check_lines() -> void:
	print("Lines")
	var d := TerrainData.create_new(64)
	_road(d, 40, 0)
	_road(d, 41, 1)
	_check(d.lines[0].settings.get(&"surface") == null and d.lines[0].settings[&"ground"] == 8, "A line remembers the slot")
	var result := Lines.change(d, 1, Lines.modified(d.lines[1], d.lines[1].points, { &"surface": 65 }))
	_check(_at(d, 1.5) == 65, "It can get another surface")
	d.write(result.previous)
	_check(_at(d, 1.5) == 41, "Undo")
	Lines.change(d, 1, null)
	_check(_at(d, 0) == 40, "What was below comes back")
	_road(d, B.PAVING, 0, 4.0)
	_check(d._is_used(8), "A surface hidden below a line keeps its slot")


func _check_world() -> void:
	print("In the scene")
	var t := TerrainWorld.new()
	t.appearance = _appearance(60)
	t.data = TerrainData.create_new(64)
	root.add_child(t)
	t.apply_state(_road(t.data, 8 + 55, 0).following)
	t.apply_state(_road(t.data, 8 + 3, 10).following)
	_check(t.ground_at(Vector3.ZERO) == &"Way 55" and t.ground_at(Vector3(0, 0, 10)) == &"Way 3", "ground_at() returns the names")
	var read := func(what: StringName) -> Variant: return t._material.get_shader_parameter(what)
	var color: Color = read.call(&"textures")[8].get_image().get_pixel(3, 3)
	_check(t._slots.size() == 10 and color.is_equal_approx(t.appearance.custom_entry(63).texture_image.get_image().get_pixel(3, 3)), "The shader gets the right textures, and only those")
	t.appearance.set_custom(63, null)
	_check(t.ground_at(Vector3.ZERO) == &"Meadow" and t.ground_at(Vector3(0, 0, 10)) == &"Way 3" and Array(t._slots).slice(8) == [9], "A removed one becomes meadow, the others stay")
	t.free()
	# On the tablet textures and shader are ready beforehand, but not all sixty.
	t = TerrainWorld.new()
	t.everything_ready = true
	t.ground_shader = 2
	t.appearance = _appearance(60)
	t.data = TerrainData.create_new(64)
	root.add_child(t)
	var shader := t._material.shader
	var stack: Texture2DArray = t._material.get_shader_parameter(&"ground_textures")
	t.apply_state(_road(t.data, 10, 0).following)
	_check(t._material.shader == shader and t._material.get_shader_parameter(&"ground_textures") == stack and stack.get_layers() < 40, "Tablet: one of the first is ready at once (%d layers)" % stack.get_layers())
	t.apply_state(_road(t.data, 60, 10).following)
	_check(t._material.shader == shader and t._material.get_shader_parameter(&"ground_textures").get_layers() == stack.get_layers() + 1, "One further back is added")
	t.free()


func _check_borders() -> void:
	print("Neighboring maps")
	var maps: Array[TerrainData] = [TerrainData.create_new(64), TerrainData.create_new(64)]
	_road(maps[1], 33, 25) # So that the numbers differ.
	_road(maps[0], 50, 0)
	var p := _brush(W.ROAD, 1.5)
	p.surface = 50
	_drag(p, maps[0], Vector2(0, 0), Vector2(40, 0))
	var b := Borders.new(maps, [Vector3(0, 0, 0), Vector3(64, 0, 0)])
	_check(b.open_items() > 0, "They differ at first")
	b.match_borders(6.0)
	_check(b.open_items() == 0 and _at(maps[0], 0, 32) == 50 and _at(maps[1], 0, -32) == 50 and _at(maps[1], 25) == 33, "The road arrives with the same surface")
	_check(b.match_borders(6.0).is_empty(), "After that nothing changes any more")
	var n := TerrainData.create_new(64)
	_road(n, 21, 20)
	n.connect_side(TerrainData.MapSide.WEST, maps[0], 6.0)
	_check(_at(n, 0, -32) == 50 and _at(n, 20) == 21, "Also when connecting a single side")
	# A full map has no room for it.
	maps = [TerrainData.create_new(64), TerrainData.create_new(64)]
	for i in TerrainData.CUSTOM_SLOTS:
		_road(maps[1], 10 + i, -30 + i * 3.5, 1.0)
	p = _brush(W.ROAD, 1.5)
	p.surface = 50
	_drag(p, maps[0], Vector2(0, 0), Vector2(40, 0))
	b = Borders.new(maps, [Vector3(0, 0, 0), Vector3(64, 0, 0)])
	for i in 4:
		b.match_borders(6.0)
	_check(_at(maps[0], 0, 32) == 50 and maps[0].surfaces_at(maps[0]._nearest_point(Vector2(32, 0))).get(50, 0) > 250 and _at(maps[1], -30) == 10, "Next to a full map it simply ends there, however often they are matched")


func _check_curbs() -> void:
	print("Curbs")
	var d := TerrainData.create_new(128)
	var road := func(type: int, z: float, on := d) -> Dictionary:
		var p := _brush(W.ROAD, 1.0)
		p.surface = B.PAVING
		p.curb_kind = type
		p.curb_width = 0.2
		return _drag(p, on, Vector2(-20, z), Vector2(20, z))
	var here := func(z: float) -> int: return d.curb_type_of(d.road_curb[d._nearest_point(Vector2(0, z + 0.5)) * 4])
	road.call(3, 0)
	var first: Dictionary = road.call(271, 5)
	_check(here.call(0) == 3 and here.call(5) == 271 and d.road_curb[d._nearest_point(Vector2(0, 5.5)) * 4] == 16, "Included ones keep their number, custom ones take a slot")
	_check(d.lines[1].settings[&"curb"] == 16, "The line remembers it")
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"curb_kind": 100 }))
	_check(here.call(0) == 100 and here.call(5) == 271, "An existing road gets another one")
	d.write(first.previous)
	for i in 15:
		road.call(120 + i, 10 + i * 3)
	var p := _brush(W.ROAD, 1.0)
	p.surface = B.PAVING
	p.curb_kind = 200
	_check(p.full_message(d).contains("curbs") and _drag(p, d, Vector2(-20, -20), Vector2(20, -20)).is_empty(), "The seventeenth does not fit, and it says so")
	var old := TerrainData.create_new(64)
	old.ground_slots = PackedByteArray([77, 0, 30, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	_check(old.is_valid() and old.surface_of(8) == 77 and old.surface_of(10) == 30 and old.surface_of(9) == 0, "Slots with one byte are still read")
	var t := TerrainWorld.new()
	t.appearance = TerrainAppearance.new()
	for i in 90:
		var type := TerrainGroundType.new()
		type.texture_image = ImageTexture.create_from_image(Image.create_empty(16 * (1 + i % 3), 16, false, Image.FORMAT_RGB8))
		t.appearance.set_custom(t.appearance.free_curb(), type)
	t.data = d
	root.add_child(t)
	_check(t._material.get_shader_parameter(&"curb_layers")[16] == -1, "The shader leaves out what no longer exists")
	var other := TerrainData.create_new(64)
	road.call(16 + 80, 0, other)
	t.data = other
	_check(t._material.get_shader_parameter(&"curb_layers")[16] >= 0 and t._material.get_shader_parameter(&"curb_lengths")[16] == 3.0 and t._material.get_shader_parameter(&"ground_textures").get_layers() == 1, "And loads only what the map uses")
	t.free()


func _check_kept() -> void:
	print("Files and tablet")
	var d := TerrainData.create_new(64)
	_road(d, 200, 0)
	var types := Package.all_types([d] as Array[TerrainData])
	var back := Package.read_response(Package.pack_response([{ map = "k", state = "s", replaced = false, data = d }] as Array[Dictionary]), types)
	_check(back.error == "" and back.maps[0].data.ground_slots == d.ground_slots, "The way to the tablet and back")
	d.write(d.in_size(128))
	_check(d.is_valid() and _at(d, 0) == 200, "A new size")
	d.ground_slots.resize(3)
	_check(not d.is_valid(), "A wrong length is noticed")
	var a := _appearance(3)
	a.custom_entry(9).group = " City "
	_check(a.custom_entry(9).group == "City", "Sets have no spaces around their name")
