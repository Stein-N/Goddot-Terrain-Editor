extends SceneTree
## Checks the web editor with several maps: a stroke across the border must give the same result as on a single
## large map. Also hiding, matching, undo and what goes to Godot.
## Usage: godot --headless --path . --script res://tests/test_web_maps.gd

const Borders := preload("res://addons/terrain_editor/terrain_borders.gd")
const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const DRY := TerrainData.NO_WATER

var _error := 0
var _count := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_as_one()
	_check_controls()
	_check_patch()
	_check_outline()
	_check_slope()
	_check_connecting()
	_check_row_and_tree()
	_check_matching()
	_check_send()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check(good: bool, what: String) -> void:
	_count += 1
	if not good:
		_error += 1
	print("  %s  %s" % ["ok    " if good else "ERROR", what])


func _editor(maps: Array[TerrainData], positions: Array[Vector3]) -> Node:
	var e: Node = load("res://web/web_editor.tscn").instantiate()
	root.add_child(e)
	var list: Array[Dictionary] = []
	for i in maps.size():
		list.append({ name = "scene – Map%d" % i, map = "k%d" % i, state = Package.state(maps[i]), pos = positions[i], data = maps[i], appearance = e._appearance })
	e._set_on_ground(list)
	e._godot = { directory = Package.all_types(maps) }
	return e


## Drags the pen across these positions the way the browser reports it.
func _drag(e: Node, positions: Array) -> void:
	var center := Vector2.ZERO
	for pos: Vector2 in positions:
		center += pos / positions.size()
	e._target = Vector3(center.x, 0, center.y)
	e._steepness = 1.3
	e._spacing = 70.0
	e._place_camera()
	var i := 0
	for pos: Vector2 in positions + [positions[-1]]:
		var image: Vector2 = e._camera.unproject_position(Vector3(pos.x, e._height_at(pos), pos.y)) / root.get_visible_rect().size
		e._take_pointer("down" if i == 0 else "up" if i == positions.size() else "move", 1, "pen", image, 0.5, 0, false, false)
		e._process(0.03)
		i += 1
	e._process(0.03)
	e._process(0.03)


func _hilly(size: int, offset: Vector2) -> TerrainData:
	var d := TerrainData.create_new(size)
	var n := d.points()
	for i in d.heights.size():
		var p := Vector2(i % n, i / n) * TerrainData.CELL - Vector2.ONE * size * 0.5 + offset
		d.heights[i] = sin(p.x * 0.11) * 1.4 + cos(p.y * 0.13 + p.x * 0.05) * 1.1 + 3.0
	return d


## Four maps in a square, cut from one piece.
func _four() -> Node:
	var maps: Array[TerrainData] = []
	var positions: Array[Vector3] = [Vector3.ZERO, Vector3(64, 0, 0), Vector3(0, 0, 64), Vector3(64, 0, 64)]
	for pos in positions:
		maps.append(_hilly(64, Vector2(pos.x, pos.z)))
	return _editor(maps, positions)


func _open(e: Node) -> int:
	e._borders = null
	return e._get_borders().open_items()


func _check_as_one() -> void:
	print("Two maps against one large one")
	var crosswise: Array = range(9).map(func(i: int) -> Vector2: return Vector2(40.0 + i * 6.0, 4.0 + sin(i) * 3.0))
	for drop: Array in [[Brush.Tool.RAISE, {}], [Brush.Tool.SMOOTH, {}], [Brush.Tool.FLATTEN, {}], [Brush.Tool.RAMP, {}], [Brush.Tool.ROAD, {}], [Brush.Tool.RIVER, {}], [Brush.Tool.LAKE, {}], [Brush.Tool.SLOPE, { slope = 1 }], [Brush.Tool.GROUND, { ground = 3 }], [Brush.Tool.SEA, {}]]:
		var pair: Array[TerrainData] = [_hilly(128, Vector2.ZERO), _hilly(128, Vector2(128, 0))]
		var one: Array[TerrainData] = [_hilly(256, Vector2(64, 0))]
		var two := _editor(pair, [Vector3.ZERO, Vector3(128, 0, 0)])
		var whole := _editor(one, [Vector3.ZERO])
		for e: Node in [two, whole]:
			e._options.choose(drop[0])
			e._options.size = 7.0
			e._options.strength = 80.0
			for what: String in drop[1]:
				e._options.set(what, drop[1][what])
		_drag(two, crosswise)
		_drag(whole, crosswise.map(func(p: Vector2) -> Vector2: return p - Vector2(64, 0)))
		var dist := 0.0
		var wet := 0
		var ground := 0
		for k in 2:
			for z in 257:
				for x in 257:
					var i := z * 257 + x
					var j := (z + 128) * 513 + x + 256 * k
					dist = maxf(dist, absf(pair[k].heights[i] - one[0].heights[j]))
					wet += int(_wet(pair[k], i) != _wet(one[0], j))
					ground = maxi(ground, absi(pair[k].ground_a[i * 4 + 3] - one[0].ground_a[j * 4 + 3]))
		var both: bool = two._back.size() == 1 and two._worlds_in(two._back[0].parts).size() == 2
		_check(both and dist < 0.02 and wet <= 4 and ground <= 2 and _open(two) == 0, "%s: one step, no gap, at most %.3f m different, water at %d points" % [drop[0], dist, wet])
		two.free()
		whole.free()


func _wet(d: TerrainData, i: int) -> bool:
	return not d.water.is_empty() and d.water[i] > DRY


func _states(e: Node) -> Array:
	return e._worlds.map(func(w: RefCounted) -> String: return Package.state(w.terrain.data))


func _check_controls() -> void:
	print("Working with four maps")
	var e := _four()
	_check(_open(e) == 0 and e._field().is_equal_approx(Rect2(-32, -32, 128, 128)), "They lie edge to edge")
	var old := _states(e)
	e._options.choose(Brush.Tool.RAISE)
	e._options.size = 8.0
	_drag(e, [Vector2(32, 32), Vector2(33, 33)])
	var create_new := _states(e)
	_check(range(4).all(func(i: int) -> bool: return old[i] != create_new[i]) and _open(e) == 0 and e._back.size() == 1, "A dab in the middle hits all four")
	e._command("undo", "")
	_check(_states(e) == old, "Undo removes it everywhere")
	e._command("redo", "")
	_check(_states(e) == create_new, "Redo places it everywhere")
	_drag(e, [Vector2(70, 60), Vector2(74, 60)])
	_check(e._w == e._worlds[3] and e._worlds_in(e._back[-1].parts) == [e._worlds[3]], "The map under the pen becomes the chosen one, others stay untouched")

	print("Hiding maps")
	e._command("map_visible", "3|0")
	_check(not e._worlds[3].terrain.visible and e._w != e._worlds[3] and e._field().size == Vector2(128, 128), "One disappears, a different one is now chosen")
	old = _states(e)
	_drag(e, [Vector2(30, 30), Vector2(31, 31)])
	create_new = _states(e)
	_check(old[3] == create_new[3] and old[0] != create_new[0] and old[1] != create_new[1], "A stroke at its corner leaves it alone")
	e._find_pos(e._camera.unproject_position(Vector3(60, 3, 60)) / root.get_visible_rect().size)
	_check(e._pos == Vector2.INF, "There the pen hits nothing anymore")
	for i in 3:
		e._command("map_visible", "%d|0" % i)
	_check(e._visible_items().size() == 1 and e._w == e._visible_items()[0], "The last one always stays")
	for i in 4:
		e._command("map_visible", "%d|1" % i)
	_check(e._visible_items().size() == 4 and _open(e) > 0, "Shown again, the gap becomes visible")
	e.free()

	print("What else crosses the border")
	e = _four()
	e._options.choose(Brush.Tool.ROAD)
	_drag(e, [Vector2(10, 0), Vector2(32, 3), Vector2(55, 0)])
	var lines: Array = e._worlds.map(func(w: RefCounted) -> int: return w.terrain.data.lines.size())
	_check(lines == [1, 1, 0, 0], "Each map keeps its piece of the road as a line")
	e._options.choose(Brush.Tool.LINE)
	var l: TerrainLine = e._worlds[1].terrain.data.lines[0]
	var grip: Vector2 = e._worlds[1].shared(l.points[l.points.size() / 2])
	var before: int = e._back.size()
	_drag(e, [grip, grip, grip])
	_check(e._w == e._worlds[1] and e._lines.index == 0, "Tapping selects the line together with its map")
	_drag(e, [grip, grip + Vector2(0, 3)])
	_check(e._back.size() == before + 1 and e._back[-1].parts[0].world == e._worlds[1], "Dragging changes it")
	e._command("undo", "")
	e._options.choose(Brush.Tool.BUSH)
	e._options.as_row = true
	_drag(e, [Vector2(20, -10), Vector2(44, -10)])
	var amount: Array = e._worlds.map(func(w: RefCounted) -> int: return w.terrain.data.objects.reduce(func(s: int, o: PackedFloat32Array) -> int: return s + o.size() / TerrainData.STEP_SIZE, 0))
	_check(amount[0] > 0 and amount[1] > 0 and amount[2] == 0, "A row stands on both maps (%s)" % [amount])
	e._options.choose(Brush.Tool.DECAL)
	_drag(e, [Vector2(20, 50), Vector2(28, 50), Vector2(36, 50), Vector2(44, 50)])
	var sticker: Array = e._worlds.map(func(w: RefCounted) -> bool: return w.terrain.data.decal.any(func(a: PackedFloat32Array) -> bool: return not a.is_empty()))
	_check(sticker == [false, false, true, true] and e._back[-1].parts.size() == 2, "Decals stick to both")
	e._options.choose(Brush.Tool.RAISE)
	e._options.height_shape = e._options.shapes.keys()[0]
	e._options.stamps = true
	e._options.size = 20.0
	_drag(e, [Vector2(32, 32)])
	_check(e._back[-1].parts.size() == 4 and _open(e) == 0, "A stamp as well")
	e.free()


func _check_patch() -> void:
	print("Areas")
	var e := _four()
	var old := _states(e)
	e._options.choose(Brush.Tool.FLATTEN)
	e._options.as_patch = true
	e._options.angular = true
	e._options.strength = 100.0
	e._options.use_fixed_height = true
	e._options.fixed_height = 5.0
	_drag(e, [Vector2(20, 22), Vector2(30, 30), Vector2(44, 42)])
	var heights: Array = [Vector2(28, 28), Vector2(36, 28), Vector2(28, 36), Vector2(36, 36), Vector2(32, 32)].map(func(p: Vector2) -> float: return e._height_at(p))
	_check(heights.all(func(h: float) -> bool: return is_equal_approx(h, 5.0)) and _open(e) == 0 and e._back.size() == 1 and e._back[0].parts.size() == 4, "An area across four maps has the same height everywhere %s" % [heights])
	e._command("undo", "")
	_check(_states(e) == old, "Undo")
	e._options.choose(Brush.Tool.GROUND)
	e._options.ground = 2
	e._options.equal_sided = true
	_drag(e, [Vector2(-20, -10), Vector2(-15, -8), Vector2(-8, -6)])
	var d: TerrainData = e._worlds[0].terrain.data
	_check(d.ground_at(Vector2(-10, 0)) == 2 and d.ground_at(Vector2(-10, 4)) != 2, "With equal sides it becomes a square")
	var before: int = e._back.size()
	e._options.equal_sided = false
	_drag(e, [Vector2(10, 10)])
	_check(e._back.size() == before and e._painter < 0, "Just tapping does nothing")
	e.free()


func _check_outline() -> void:
	print("Outlines")
	var e := _editor([TerrainData.create_new(64)] as Array[TerrainData], [Vector3.ZERO] as Array[Vector3])
	var d: TerrainData = e._terrain.data
	e._options.as_outline = true
	e._options.choose(Brush.Tool.RIVER)
	e._options.size = 4.0
	_drag(e, [Vector2(-10, -8), Vector2(0, 0), Vector2(10, 10)])
	_check(d.lines.size() == 1 and d.lines[0].is_closed() and d.lines[0].points.size() == 9 and d.water_at(Vector2(0, -8)) > DRY and d.water_at(Vector2(0, 1)) == DRY, "A river as a ring, dry inside")
	_drag(e, [Vector2(20, 20)])
	_check(d.lines.size() == 1 and e._back.size() == 1 and e._painter < 0, "Just tapping does nothing")
	e._options.choose(Brush.Tool.LINE)
	_drag(e, [d.lines[0].path_course()[9]])
	var lines: Node = e._w.lines
	var ends: PackedVector2Array = lines._handles_on_screen(lines._frame())
	_check(lines.index == 0 and ends.size() == 9, "Tapped, it gets a frame")
	var size: Vector2 = root.get_visible_rect().size
	var pull := func(from: Vector2, to: Vector2) -> void:
		for i in 6:
			e._take_pointer("down" if i == 0 else "up" if i == 5 else "move", 1, "pen", from.lerp(to, minf(i / 4.0, 1.0)) / size, 0.5, 0, false, false)
			e._process(0.03)
	pull.call(ends[2], ends[8].lerp(ends[2], 1.3))
	var bounds: Rect2 = lines.Frame.bounds(d.lines[0].path_course())
	_check(bounds.size.x > 24.0 and absf(bounds.size.x / bounds.size.y - 20.0 / 18.0) < 0.01 and bounds.get_center().distance_to(Vector2(0, 1)) < 0.05, "Its corner makes it larger, in proportion %s" % bounds)
	_check(d.water_at(bounds.get_center() + Vector2(0, bounds.size.y * 0.5)) > DRY and d.water_at(Vector2(0, -6.5)) == DRY, "  The water has moved along")
	e._command("undo", "")
	bounds = lines.Frame.bounds(d.lines[0].path_course())
	_check(absf(bounds.size.x - 20.0) < 0.01, "Undo")
	e.free()
	# Over the border of several maps.
	e = _four()
	e._options.as_outline = true
	e._options.angular = true
	e._options.equal_sided = true
	e._options.choose(Brush.Tool.WALL)
	_drag(e, [Vector2(22, 22), Vector2(30, 26), Vector2(42, 36)])
	var amount := 0
	for w: Variant in e._worlds:
		for list: PackedFloat32Array in w.terrain.data.objects:
			amount += list.size() / TerrainData.STEP_SIZE
	_check(e._back.size() == 1 and e._back[0].parts.size() == 4 and absi(amount - roundi(80.0 / e._terrain.length_of(e._options.type))) <= 4, "A square wall across four maps, each has its part (%d)" % amount)
	e._command("undo", "")
	_check(e._worlds.all(func(w: Variant) -> bool: return w.terrain.data.lines.is_empty()), "Undo on all of them")
	e.free()


func _check_slope() -> void:
	print("Slope texture")
	var maps: Array[TerrainData] = [TerrainData.create_new(64), TerrainData.create_new(64)]
	for d in maps:
		var p: RefCounted = load("res://addons/terrain_editor/terrain_brush.gd").new()
		p.active_tool = p.Tool.PLATEAU
		p.radius = 8.0
		p.step_height = 5.0
		p.begin(d, Vector2.ZERO)
		p.dab(Vector2.ZERO)
		p.finish()
	var e := _editor(maps, [Vector3.ZERO, Vector3(64, 0, 0)])
	e._options.choose(Brush.Tool.SLOPE_TEXTURE)
	_check(e._options.slopes.list.size() == 1 and e._options.slope_index == -1, "When the tool is chosen the slopes are known")
	_drag(e, [Vector2(64, 8.2)])
	_check(e._w == e._worlds[1] and e._options.slope_index == 0 and e._painter < 0, "Tapping selects the slope together with its map")
	e._options.act("slope_texture_index", 2)
	_check(maps[1].slope_kind_at(Vector2(0, 8.2)) == 2 and maps[1].slope_kind_at(Vector2(-8.2, 0)) == 2 and maps[0].slope_kind.is_empty(), "It gets the new texture completely, the other does not")
	e._command("undo", "")
	_check(maps[1].slope_kind_at(Vector2(0, 8.2)) == -1 and e._options.slope_index == 0 and e._options.slopes.list[0].kind == -1, "Undo, it stays selected")
	e._options.choose(Brush.Tool.RAISE)
	_check(e._options.slope_index == -1, "With another tool none is selected anymore")
	e.free()


func _check_connecting() -> void:
	print("Connecting lines")
	var e := _editor([TerrainData.create_new(64)] as Array[TerrainData], [Vector3.ZERO] as Array[Vector3])
	var d: TerrainData = e._terrain.data
	e._options.choose(Brush.Tool.ROAD)
	e._options.straight = true
	_drag(e, [Vector2(-20, 0), Vector2(-12, 0), Vector2(-4, 0)])
	_drag(e, [Vector2(4, 2), Vector2(12, 2), Vector2(20, 2)])
	e._options.choose(Brush.Tool.LINE)
	_drag(e, [Vector2(-12, 0)])
	e._options.act("connects")
	var ready: bool = d.lines.size() == 2 and e._lines.connects
	_drag(e, [Vector2(12, 2)])
	_check(ready and d.lines.size() == 1 and not e._lines.connects and d.ground_at(Vector2(0, 1)) == 1, "Tapping the second one makes them one")
	e._command("undo", "")
	_check(d.lines.size() == 2, "Undo")
	e.free()


func _check_row_and_tree() -> void:
	print("Editing rows, trees and grass")
	var e := _editor([TerrainData.create_new(64), TerrainData.create_new(64)] as Array[TerrainData], [Vector3.ZERO, Vector3(64, 0, 0)] as Array[Vector3])
	var d: TerrainData = e._terrain.data
	var type_of := func(file: String) -> TerrainObjectType: return e._options.types.filter(func(t: TerrainObjectType) -> bool: return t.resource_path.get_file() == file)[0]
	e._options.choose(Brush.Tool.WALL)
	e._options.type = type_of.call("2b_brick_wall.tres")
	e._options.straight = true
	_drag(e, [Vector2(-20, 0), Vector2(-10, 0), Vector2(0, 0)])
	e._options.choose(Brush.Tool.LINE)
	_drag(e, [Vector2(-10, 0)])
	_drag(e, [Vector2(-10, 0), Vector2(-10, 3), Vector2(-10, 6)])
	_check(d.lines.size() == 1 and d.lines[0].points.size() == 3 and e._lines.point == 1, "A wall can be bent at a new point")
	e._adjust_line({ &"corners": PackedByteArray([0, 1, 0]) })
	_check(d.lines[0].corners == PackedByteArray([0, 1, 0]), "The point becomes a corner")
	e._adjust_line({ &"type": type_of.call("2c_city_wall.tres") })
	_check(d.lines[0].type.name == "City wall" and d.objects[0].is_empty(), "And the wall becomes a city wall")
	e._options.act("remove_line")
	_check(d.objects.all(func(l: PackedFloat32Array) -> bool: return l.is_empty()), "Deleting")
	e._options.choose(Brush.Tool.GRASS)
	e._options.grass_model = e._options.grass_types[2]
	e._options.model_height = 1.1
	_drag(e, [Vector2(-15, 15), Vector2(-14, 15), Vector2(-13, 15)])
	_check(d.grass_type_at(d._nearest_point(Vector2(-14, 15))) == e._options.grass_types[2] and absf(d.grass_height_at(Vector2(-14, 15)) - 1.1) < 0.02, "Painting a grass model")
	e._options.grass_model = null
	e._options.choose(Brush.Tool.ROAD)
	e._options.road_irregular = 60.0
	_drag(e, [Vector2(-24, -14), Vector2(0, -14), Vector2(24, -14)])
	var road: TerrainLine = d.lines[-1] if d.lines else null
	_check(road != null and road.kind == TerrainLine.Kind.ROAD and is_equal_approx(road.settings[&"irregular"], 0.6), "An irregular road")
	e._options.choose(Brush.Tool.LINE)
	_drag(e, [Vector2(4, -14)])
	d.lines[-1].settings.erase(&"irregular") # Like a road from earlier.
	e._adjust_line({ &"irregular": 0.25, &"irregular_shape": 9 })
	_check(is_equal_approx(d.lines[-1].settings[&"irregular"], 0.25) and d.lines[-1].settings[&"irregular_shape"] == 9, "The edge can be adjusted later, even on old roads")
	e._options.act("remove_line")
	# A junction: start on it, move together, detach.
	e._options.choose(Brush.Tool.ROAD)
	e._options.straight = true
	var beforehand := d.lines.size()
	_drag(e, [Vector2(-24, -14), Vector2(24, -14)])
	_drag(e, [Vector2(5, 10), Vector2(5, -4), Vector2(5, -13.4)])
	var main: TerrainLine = d.lines[beforehand]
	_check(d.lines.size() == beforehand + 2 and main.points.size() == 3 and main.junction_of(1) > 0 and d.lines[beforehand + 1].points[-1].distance_to(main.points[1]) < 0.02, "A road starts in the middle of another")
	e._options.choose(Brush.Tool.LINE)
	_drag(e, [Vector2(5, 3)])
	_drag(e, [Vector2(5, -14), Vector2(8, -10), Vector2(10, -8)])
	_check(e._lines.lines_at_point() == 2 and d.lines[beforehand].points[1].distance_to(Vector2(10, -8)) < 0.5 and d.lines[beforehand + 1].points[-1] == d.lines[beforehand].points[1], "Both move together %s" % d.lines[beforehand].points)
	e._options.act("detach")
	var state: PackedVector2Array = d.lines[beforehand].points
	_drag(e, [Vector2(10, -8), Vector2(12, 0), Vector2(14, 4)])
	_check(d.lines[beforehand].points == state and d.lines[beforehand + 1].points[-1].distance_to(state[1]) > 5.0, "Once detached only one moves")
	_drag(e, [Vector2(14, 4), Vector2(18, -8), Vector2(20, -13)])
	_check(e._lines.lines_at_point() == 2, "And attaches itself again")
	e._options.act("remove_line")
	e._options.choose(Brush.Tool.LINE)
	_drag(e, [Vector2(-18, -13.2)])
	e._options.act("remove_line")
	e._options.choose(Brush.Tool.TREE)
	e._options.type = type_of.call("3_broadleaf_tree.tres")
	e._options.placed_randomize = false
	e._options.placed_size = 150.0
	_drag(e, [Vector2(5, 5), Vector2(8, 8), Vector2(12, 9)])
	var spot: int = d.types.find(e._options.type)
	var l := d.objects[spot] if spot >= 0 else PackedFloat32Array()
	_check(l.size() == 6 and Vector2(l[0], l[1]).distance_to(Vector2(12, 9)) < 0.1 and is_equal_approx(l[3], 1.5), "Exactly one tree, where it was released")
	_drag(e, [Vector2(50, 5)])
	_check(d.objects[spot].size() == 6 and e._worlds[1].terrain.data.objects.size() == 1, "On the map next to it as well")
	e._choose_world(e._worlds[0])
	e._options.reverse = true
	_drag(e, [Vector2(12.5, 9)])
	_check(d.objects[spot].is_empty(), "Reversing removes it")
	e._options.reverse = false
	e._options.choose(Brush.Tool.GRASS)
	e._options.size = 6.0
	e._options.grass_height = 0.2
	_drag(e, [Vector2(-15, -15)])
	_check(is_equal_approx(d.grass_height_at(Vector2(-15, -15)), 0.2), "Short grass")
	e.free()


func _check_matching() -> void:
	print("Matching borders")
	var maps: Array[TerrainData] = [TerrainData.create_new(64), TerrainData.create_new(64), TerrainData.create_new(64)]
	maps[1].heights.fill(2.0)
	maps[2].heights.fill(1.0)
	var e := _editor(maps, [Vector3.ZERO, Vector3(64, 0, 0), Vector3(128, 0, 0)])
	var old := _states(e)
	e._toggle_map(e._worlds[2], false)
	e._options.act("holds_borders", false)
	_check(e._back.is_empty() and _open(e) > 0, "Switched off, everything stays as it is")
	e._options.act("holds_borders", true)
	_check(_open(e) == 0 and e._back.size() == 1 and _states(e)[2] == old[2], "Switching on matches the visible ones")
	e._options.act("holds_borders", true)
	_check(e._back.size() == 1, "The same setting once more does nothing")
	e._options.choose(Brush.Tool.RAISE)
	e._options.size = 6.0
	# Far enough away that the brush itself reaches only one map, but the river reaches the border.
	_drag(e, [Vector2(30, 0), Vector2(30, 1)])
	_check(_open(e) == 0 and e._back.size() == 2, "A stroke at the edge updates the neighboring map in the same step")
	e._command("undo", "")
	e._command("undo", "")
	_check(_states(e) == old, "Undo takes back the matching too")
	e._command("redo", "")
	var center := _states(e)
	e._toggle_map(e._worlds[2], true)
	var afterwards := _states(e)
	_check(_open(e) == 0 and afterwards.slice(0, 2) == center.slice(0, 2) and afterwards[2] != center[2], "Shown again, a map follows the others")
	_check(e._match_borders() == 0, "After that there is nothing left to match")
	e.free()


func _check_send() -> void:
	print("Back to Godot")
	var e := _four()
	e._options.choose(Brush.Tool.RAISE)
	_drag(e, [Vector2(32, 0), Vector2(33, 0)])
	var a := Package.read_response(e._response(), e._godot.directory)
	_check(a.error == "" and a.maps.map(func(k: Dictionary) -> String: return k.map) == ["k0", "k1"], "Only changed maps go back")
	for w: RefCounted in e._worlds:
		w.sent_at = w.strokes
	_drag(e, [Vector2(64, 0), Vector2(65, 0)])
	e._command("sent", JSON.stringify({ states = { k0 = "fresh0", k1 = "fresh1" }, renamed = {} }))
	_check(e._unsent and not e._worlds[0].unsent and e._worlds[1].unsent and e._worlds[0].state == "fresh0", "What was added while sending still counts as pending")
	# Reloaded: map 1 continues where it was, map 2 has changed in Godot.
	e._worlds[2].unsent = true
	e._write(e.UNSENT, e._response())
	var worlds: Array[Dictionary] = []
	for w: RefCounted in e._worlds:
		worlds.append({ terrain = w.terrain, name = w.name, map = w.map, pos = w.pos })
	var state: String = e._worlds[1].state
	var bytes := Package.pack(worlds)
	var p := Package.unpack(bytes)
	var create_new: Node = load("res://web/web_editor.tscn").instantiate()
	root.add_child(create_new)
	# The package names the current state, which has not been sent yet.
	e._worlds[1].state = p.maps[1].state
	e._worlds[2].state = "outdated by now"
	e._write(e.UNSENT, e._response())
	var maps: Array[Dictionary] = create_new._take_package(bytes)
	_check(state == "fresh1" and maps.size() == 4 and maps[1].get("unsent", false) and create_new._old_revision.size() == 1 and create_new._old_revision[0].map == "k2", "On reload only what is still the same in Godot continues")
	create_new._set_on_ground(maps)
	_check(create_new._unsent and create_new._worlds.size() == 4, "All four are there again")
	for w: RefCounted in create_new._worlds:
		w.sent_at = w.strokes
	create_new._command("sent", JSON.stringify({ states = { k1 = "x" }, renamed = {} }))
	_check(FileAccess.get_file_as_bytes(create_new.UNSENT).size() == 1, "After sending nothing asks about the old version anymore")
	create_new._take_old_revision()
	_check(create_new._worlds[2].unsent and create_new._worlds[2].replaced == false and create_new._worlds[2].state == e._worlds[2].state, "Your own version can be brought back")
	create_new._write(create_new.UNSENT, PackedByteArray())
	create_new._set_on_ground([maps[0]] as Array[Dictionary])
	_check(create_new._worlds.size() == 1 and create_new._back.is_empty(), "Four maps become one again")
	create_new.free()
	e.free()
