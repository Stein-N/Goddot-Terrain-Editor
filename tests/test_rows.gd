extends "res://tests/test_terrain.gd"
## Checks walls, hedges, jetties and bridges as lines: editing, connecting, deleting, recognizing them in old maps. Also
## individually placed trees and the adjustable grass.
## Usage: godot --headless --path . --script res://tests/test_rows.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const Borders := preload("res://addons/terrain_editor/terrain_borders.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const S := TerrainData.STEP_SIZE


func _run() -> void:
	_check_remember()
	_check_change()
	_check_connecting()
	_check_recognition()
	_check_beside_rivers()
	_check_trees()
	_check_rules()
	_check_grass()
	_check_grass_across_borders()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _wall(d: TerrainData, positions: Array, name_ := "2b_brick_wall", spacing := 1.0) -> Dictionary:
	var p := _row(_type(name_), spacing)
	p.begin(d, positions[0])
	p.line(PackedVector2Array(positions))
	return p.finish()


func _long(_t: TerrainObjectType) -> float:
	return 1.0


func _amount(d: TerrainData) -> int:
	return d.objects.reduce(func(s: int, l: PackedFloat32Array) -> int: return s + l.size() / S, 0)


## Largest gap between the end of one piece and the start of the next.
func _opening(parts: PackedFloat32Array) -> float:
	var out := 0.0
	for i in range(S, parts.size(), S):
		out = maxf(out, Lines._ends(parts.slice(i - S, i))[1].distance_to(Lines._ends(parts.slice(i, i + S))[0]))
	return out


func _check_remember() -> void:
	print("Rows become lines")
	for name_: String in ["1_hedge", "2_fence", "2b_brick_wall", "6_jetty", "6a_wooden_bridge"]:
		var d := TerrainData.create_new(64)
		var stroke := _wall(d, [Vector2(-10, 0), Vector2(10, 0)], name_, 2.0 if name_ in ["1_hedge", "2_fence"] else 1.0)
		var l := d.lines[0] if d.lines else null
		_check(l and l.kind == TerrainLine.Kind.ROW and l.type == _type(name_) and l.points.size() == 2 and l.objects == d.objects[0] and Lines.alive(d, l), "%s" % _type(name_).name)
		d.write(stroke.previous)
		_check(d.lines.is_empty() and _amount(d) == 0, "  Undo")
	var d := TerrainData.create_new(64)
	_wall(d, [Vector2(3, 3)])
	_check(d.lines.size() == 1 and d.lines[0].points.size() == 2 and is_equal_approx(d.lines[0].points[0].distance_to(d.lines[0].points[1]), 1.0), "A single piece has two ends to grab")
	_drag(_row(_type("5_bush"), 1.3), d, Vector2(-10, 10), Vector2(10, 10))
	_check(d.lines.size() == 1, "Individual bushes do not form a line")


func _check_change() -> void:
	print("Editing")
	var d := TerrainData.create_new(64)
	_wall(d, [Vector2(-10, 0), Vector2(10, 0)])
	var previous := d.objects[0].duplicate()
	var e := Lines.change(d, 0, Lines.modified(d.lines[0], PackedVector2Array([Vector2(-10, 0), Vector2(0, 8), Vector2(10, 0)]), {}))
	var parts := d.lines[0].objects
	var top := 0.0
	for i in range(0, parts.size(), S):
		top = maxf(top, parts[i + 1])
	_check(top > 7.3 and parts == d.objects[0] and _opening(parts) < 0.05 and parts.size() > previous.size(), "A new point pulls the wall along, without a gap (%.3f m)" % _opening(parts))
	_check(parts[3] == previous[3] and parts[5] == previous[5], "The pieces keep their model")
	d.write(e.previous)
	_check(d.objects[0] == previous and d.lines[0].points.size() == 2, "Undo")
	d.write(e.following)
	_check(d.objects[0] == parts, "Redo")
	var round_shape := d.lines[0].path_course()
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"corners": PackedByteArray([0, 1, 0]) }))
	var angular := d.lines[0].path_course()
	_check(round_shape.size() > 10 and angular == PackedVector2Array([Vector2(-10, 0), Vector2(0, 8), Vector2(10, 0)]), "With a corner both sides run straight")
	Lines.change(d, 0, Lines.modified(d.lines[0], PackedVector2Array([Vector2(-10, 0), Vector2(-5, 4), Vector2(0, 8), Vector2(10, 0)]), {}))
	_check(d.lines[0].corners == PackedByteArray([0, 0, 1, 0]), "When a point is added, the corner stays in its place")
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"type": _type("2c_city_wall"), &"spacing": 1.0 }))
	_check(d.lines[0].type == _type("2c_city_wall") and d.objects[d.types.find(_type("2b_brick_wall"))].is_empty() and d.objects[d.types.find(_type("2c_city_wall"))].size() > 100, "Swapping for another wall")
	_wall(d, [Vector2(-10, -20), Vector2(10, -20)], "2c_city_wall")
	var other := d.lines[1].objects.duplicate()
	Lines.change(d, 0, null)
	_check(d.lines.size() == 1 and d.objects[d.types.find(_type("2c_city_wall"))] == other, "Deleting removes only its own pieces")


func _check_connecting() -> void:
	print("Connecting")
	var d := TerrainData.create_new(64)
	_wall(d, [Vector2(-10, 0), Vector2(0, 0)])
	_wall(d, [Vector2(0.3, 10), Vector2(0.3, 0.4)])
	var e := Lines.connect_to(d, 0, 1)
	var l := d.lines[0]
	_check(d.lines.size() == 1 and l.points.size() == 3 and l.corners.count(1) == 1 and l.corners[1] == 1 and _opening(l.objects) < 0.05, "Two walls at an angle form a corner %s" % [l.points])
	d.write(e.previous)
	_check(d.lines.size() == 2, "Undo")
	d = TerrainData.create_new(64)
	_wall(d, [Vector2(-12, 0), Vector2(-3, 0)], "6a_wooden_bridge")
	_wall(d, [Vector2(12, 0), Vector2(3, 0)], "6b_stone_bridge")
	Lines.connect_to(d, 0, 1)
	l = d.lines[0]
	_check(d.lines.size() == 1 and l.type == _type("6a_wooden_bridge") and _opening(l.objects) < 0.05 and absf(l.objects.size() / S - 24) <= 1 and d.objects[d.types.find(_type("6b_stone_bridge"))].is_empty(), "Two bridges with a gap become one, using the model of the first (%d pieces)" % (l.objects.size() / S))
	_wall(d, [Vector2(-12, 10), Vector2(12, 10)])
	_check(Lines.connect_to(d, 0, 1).is_empty() and d.lines.size() == 2, "Bridge and wall do not go together")


func _check_recognition() -> void:
	print("Recognizing rows without a line")
	var d := TerrainData.create_new(64)
	_wall(d, [Vector2(-20, 0), Vector2(20, 0)])
	_wall(d, [Vector2(-10, 10), Vector2(10, 10)], "1_hedge", 2.0)
	d.lines = [] as Array[TerrainLine]
	Lines.arrange_rows(d, _long)
	_check(d.lines.size() == 2 and d.lines[0].objects == d.objects[0] and d.lines[0].points.size() == 2, "Maps from earlier versions: the pieces turn back into lines")
	var same_items := d.lines.duplicate()
	Lines.arrange_rows(d, _long)
	_check(d.lines == same_items, "Sorting once more changes nothing")
	_paint(_brush(W.ERASER, 3.0), d, [Vector2(0, 0)])
	Lines.arrange_rows(d, _long)
	var walls := d.lines.filter(func(l: TerrainLine) -> bool: return l.type == _type("2b_brick_wall"))
	_check(walls.size() == 2 and walls.all(func(l: TerrainLine) -> bool: return _opening(l.objects) < 0.05) and d.lines[0].type == _type("1_hedge"), "Erasing through the middle turns one wall into two")
	for l: TerrainLine in walls:
		Lines.change(d, d.lines.find(l), null)
	_check(d.objects[0].is_empty() and d.lines.size() == 1, "Both can be deleted, nothing is left standing")
	var map: TerrainData = load("res://example/showcase_map.res").duplicate()
	var parts := _amount(map)
	Lines.arrange_rows(map, _long)
	var rows := map.lines.filter(func(l: TerrainLine) -> bool: return l.kind == TerrainLine.Kind.ROW)
	_check(rows.size() > 3 and _amount(map) == parts, "Showcase map: %d rows recognized, no piece is lost" % rows.size())
	# To the tablet and back.
	var values := Package._read_map(d)
	var back := Package._build_map(bytes_to_var(var_to_bytes(values)), Package.all_types([d] as Array[TerrainData]))
	_check(back.error == "" and back.data.lines.size() == 1 and back.data.lines[0].type == _type("1_hedge") and back.data.lines[0].objects == d.lines[0].objects, "The line also survives the trip to the tablet")


func _check_beside_rivers() -> void:
	print("Together with rivers")
	var d := TerrainData.create_new(64)
	var river := _brush(W.RIVER, 2.5)
	_drag(river, d, Vector2(-25, 0), Vector2(25, 0))
	_wall(d, [Vector2(0, -8), Vector2(0, 8)], "6a_wooden_bridge")
	var bridge := d.objects[0].duplicate()
	Lines.change(d, 0, Lines.modified(d.lines[0], PackedVector2Array([Vector2(-25, 0), Vector2(0, 4), Vector2(25, 0)]), {}))
	_check(d.lines.size() == 2 and d.objects[0] == bridge and Lines.alive(d, d.lines[1]), "The river can be moved, the bridge above it stays")
	_paint(_brush(W.SHORE, 6.0), d, [Vector2(3, 2)])
	_check(d.lines.size() == 2 and d.lines[1].objects == bridge, "Also when smoothing the shore")


func _check_trees() -> void:
	print("Placing by hand")
	var d := TerrainData.create_new(64)
	var p := _brush(W.PLACE, 0.5)
	p.type = _type("3_broadleaf_tree")
	p.placed_rotation = 1.25
	p.placed_scale = 1.7
	p.placed_model = 3
	var stroke := _paint(p, d, [Vector2(4.13, -2.71)])
	var l := d.objects[0]
	_check(l.size() == S and Vector2(l[0], l[1]).is_equal_approx(Vector2(4.13, -2.71)) and is_equal_approx(l[2], 1.25) and is_equal_approx(l[3], 1.7) and l[5] == 3.0, "A tree stands exactly there, with the size and rotation that were set")
	_paint(p, d, [Vector2(5.0, -2.7)])
	_check(d.objects[0].size() == 2 * S, "Two may stand close together")
	_check(Brush.nearest_object(d, Vector2(5.2, -2.7), p.type) == Vector2i(0, S) and Brush.nearest_object(d, Vector2(20, 0), p.type) == Vector2i(-1, -1), "The nearest one is found")
	p.reverse = true
	_paint(p, d, [Vector2(5.4, -2.7)])
	_check(d.objects[0] == l, "Shift removes only this one")
	_drag(_row(_type("8_stones"), 3.0), d, Vector2(-10, 10), Vector2(-10, 10))
	_paint(p, d, [Vector2(-10, 10)])
	_check(d.objects[1].size() == S, "Stones do not count as trees")
	p.type = _type("8_stones")
	_paint(p, d, [Vector2(-10.5, 10)])
	_check(d.objects[1].is_empty() and d.objects[0] == l, "With stones chosen, Shift removes the stone")
	_wall(d, [Vector2(-20, -20), Vector2(-10, -20)], "1_hedge")
	var hedge := d.objects[d.types.find(_type("1_hedge"))].duplicate()
	p.type = _type("5_bush")
	_paint(p, d, [Vector2(-15, -20)])
	_check(hedge.size() > S and d.objects[d.types.find(_type("1_hedge"))] == hedge, "A hedge is not a single bush, it stays")
	d.write(stroke.previous)
	_check(d.objects.is_empty(), "Undo")


func _check_rules() -> void:
	print("Rules")
	var d := TerrainData.create_new(64)
	for ground: int in [TerrainData.Ground.DIRT, TerrainData.Ground.PAVING, 9]:
		var p := _brush(W.GROUND, 3.0)
		p.ground = ground
		_paint(p, d, [Vector2.ZERO])
		p = _brush(W.GRASS, 6.0)
		_paint(p, d, [Vector2.ZERO])
		_check(not d.grass_at(Vector2.ZERO) and d.grass_at(Vector2(4.5, 0)), "Grass leaves out the path with ground %d" % ground)
		p.only_suitable = false
		_paint(p, d, [Vector2.ZERO])
		_check(d.grass_at(Vector2.ZERO), "Unless it may grow everywhere")
	var p := _brush(W.GRASS)
	for i in TerrainData.GRASS_MAX:
		d.grass_types.append(TerrainGrassType.new())
	p.grass_type = d.grass_types[0]
	var known := p.full_message(d)
	p.grass_type = TerrainGrassType.new()
	_check(known.is_empty() and p.full_message(d).contains(str(TerrainData.GRASS_MAX)), "Too many: %s" % p.full_message(d))
	p.reverse = true
	_check(p.full_message(d).is_empty(), "Removing always works")
	d.grass_types.pop_back()
	p.reverse = false
	_check(p.full_message(d).is_empty(), "One more still fits")

func _check_grass() -> void:
	print("Grass")
	var d := TerrainData.create_new(64)
	var p := _brush(W.GRASS, 5.0)
	_paint(p, d, [Vector2(-15, 0)])
	_check(d.grass_shape.is_empty() and d.grass_at(Vector2(-15, 0)) and is_equal_approx(d.grass_height_at(Vector2(-15, 0)), 0.75), "With the usual values it costs no memory")
	p.grass_tuft = 12.0
	p.grass_blades = 17.0
	p.grass_height = 0.2
	p.grass_width = 3.0
	var stroke := _paint(p, d, [Vector2(15, 0)])
	var i := d._nearest_point(Vector2(15, 0))
	_check(d.grass_values(i).is_equal_approx(Vector4(12, 0.2, 3, 17)) and is_equal_approx(d.grass_height_at(Vector2(-15, 0)), 0.75) and d.grass_height_at(Vector2.ZERO) == 0.0, "Short lawn next to tall grass %s" % d.grass_values(i))
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	_check(t.is_tall_grass(Vector3(-15, 0, 0)) and not t.is_tall_grass(Vector3(15, 0, 0)) and is_equal_approx(t.grass_height_at(Vector3(15, 0, 0)), 0.2), "In the game only the tall one counts as tall grass")
	var patch_area := PI * 25.0
	var amount := { true: 0, false: 0 }
	var blades := { true: 0.0, false: 0.0 }
	var high := { true: 0.0, false: 0.0 }
	var wide := { true: 0.0, false: 0.0 }
	for g in t._grass:
		if g.multimesh == null:
			continue
		var b := g.multimesh.buffer
		for k in range(0, b.size(), 16):
			var short := b[k + 3] > 0.0
			blades[short] += b[k + 13]
			amount[short] += int(b[k + 13] == 7.0 if not short else b[k + 13] == 3.0) # 17 blades are two full models and three single ones.
			high[short] = maxf(high[short], b[k + 5] * 0.75)
			wide[short] = b[k + 12] * 11.0
	_check(absf(amount[false] / patch_area - 4.0) < 0.4 and absf(amount[true] / patch_area - 12.0) < 1.0, "%.1f and %.1f tufts per square meter" % [amount[false] / patch_area, amount[true] / patch_area])
	_check(is_equal_approx(blades[false] / amount[false], 7.0) and is_equal_approx(blades[true] / amount[true], 17.0), "Density: %d and %d blades per tuft" % [blades[false] / amount[false], blades[true] / amount[true]])
	_check(high[true] < 0.25 and high[false] > 0.8 and absf(wide[true] - 3.0) < 0.1 and absf(wide[false] - 11.0) < 0.1, "Height and width reach every tuft")
	t.free()
	d.write(stroke.previous)
	_check(not d.grass_at(Vector2(15, 0)) and is_equal_approx(d.grass_height_at(Vector2(-15, 0)), 0.75), "Undo")
	d.write(stroke.following)
	_check(d.grass_values(i).is_equal_approx(Vector4(12, 0.2, 3, 17)), "Redo")
	p.grass_tuft = 4.0
	p.grass_blades = 7.0
	p.grass_height = 0.75
	p.grass_width = 11.0
	_paint(p, d, [Vector2(15, 0)])
	_check(d.grass_values(i).is_equal_approx(Vector4(4, 0.75, 11, 7)), "Painting over it changes what is there")
	p.grass_height = 1.5
	_paint(p, d, [Vector2(15, 0)])
	var way := _brush(W.ROAD, 1.5)
	way.ground = B.PAVING
	_drag(way, d, Vector2(5, 12), Vector2(25, 12))
	var e := Lines.change(d, 0, null)
	d.write(e.previous)
	_check(is_equal_approx(d.grass_height_at(Vector2(15, 0)), 1.5), "Undoing a road next to it leaves it standing")
	d.write(d.in_size(128))
	_check(d.is_valid() and is_equal_approx(d.grass_height_at(Vector2(15, 0)), 1.5) and is_equal_approx(d.grass_values(0).y, 0.75), "Changing the map size keeps it")


func _check_grass_across_borders() -> void:
	print("Grass at map borders")
	# Maps painted before the blade count existed.
	var old := TerrainData.create_new(64)
	old.ensure_grass_shape()
	for i in range(3, old.grass_shape.size(), 4):
		old.grass_shape[i] = 0
	var t := TerrainWorld.new()
	t.data = old
	root.add_child(t)
	_check(old.grass_shape == TerrainData._default_grass_shape(old.heights.size()), "Without a blade count it is seven, as before")
	t.free()
	var a := TerrainData.create_new(64)
	var b := TerrainData.create_new(64)
	var p := _brush(W.GRASS, 6.0)
	p.grass_height = 0.3
	_paint(p, a, [Vector2(30, 0)])
	var g := Borders.new([a, b] as Array[TerrainData], [Vector3.ZERO, Vector3(64, 0, 0)] as Array[Vector3])
	g.match_borders(8.0, PackedInt32Array([0]))
	_check(is_equal_approx(b.grass_height_at(Vector2(-32, 0)), 0.3) and g.open_items() == 0, "Matching takes over the height (%.2f m)" % b.grass_height_at(Vector2(-32, 0)))
	_check(g.match_borders(8.0).is_empty(), "After that there is nothing left to match")
	var c := TerrainData.create_new(64)
	c.connect_side(TerrainData.MapSide.WEST, a, 8.0)
	_check(is_equal_approx(c.grass_height_at(Vector2(-32, 0)), 0.3), "Connecting maps does too")
