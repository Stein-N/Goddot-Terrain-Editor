extends SceneTree
## Checks whether neighboring maps match at their borders: when matching and with strokes across the border.
## Usage: godot --headless --path . --script res://tests/test_borders.gd

const Borders := preload("res://addons/terrain_editor/terrain_borders.gd")
const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const W := Brush.Tool
const S := TerrainData.MapSide

var _error := 0
var _count := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_center()
	_check_guide()
	_check_water()
	_check_offset()
	_check_neighbors()
	_check_new()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check(good: bool, what: String) -> void:
	_count += 1
	if not good:
		_error += 1
	print("  %s  %s" % ["ok    " if good else "ERROR", what])


## Four maps in a square, each with its own hills and its own ground.
func _four() -> Array[TerrainData]:
	var out: Array[TerrainData] = []
	for k in 4:
		var d := TerrainData.create_new(64)
		var n := d.points()
		for i in d.heights.size():
			d.heights[i] = sin((i % n) * 0.09 + k * 2.0) * 1.5 + cos((i / n) * 0.07 + k) * 1.2 + k * 0.8
			if k == 1:
				d.ground_a[i * 4] = 255
			elif k == 2:
				d.ground_a[i * 4 + 1] = 200
		out.append(d)
	return out


func _positions() -> Array[Vector3]:
	return [Vector3.ZERO, Vector3(64, 0, 0), Vector3(0, 0, 64), Vector3(64, 0, 64)]


func _sums_match(d: TerrainData) -> bool:
	for i in d.heights.size():
		var sum_total := d.ground_a[i * 4] + d.ground_a[i * 4 + 1] + d.ground_a[i * 4 + 2] + d.ground_a[i * 4 + 3] + d.ground_b[i * 4] + d.ground_b[i * 4 + 1] + d.ground_b[i * 4 + 2]
		if sum_total > 258:
			return false
	return true


func _check_center() -> void:
	print("Four maps meet in the middle")
	var maps := _four()
	var previous := maps.map(func(d: TerrainData) -> TerrainData: return d.duplicate(true))
	var g := Borders.new(maps, _positions())
	_check(g.open_items() > 400, "Before, nothing matches (%d places)" % g.open_items())
	var start_point := Time.get_ticks_msec()
	var steps := g.match_borders(8.0)
	print("  Duration: %d ms" % (Time.get_ticks_msec() - start_point))
	_check(g.open_items() == 0 and steps.size() == 4, "Afterwards all borders match, including the corner in the middle")
	_check(range(4).all(func(k: int) -> bool: return maps[k].heights[64 * 129 + 64] == previous[k].heights[64 * 129 + 64]), "The map centers stay untouched")
	_check(maps.all(_sums_match), "Nowhere is there more than one whole ground")
	var steepest := 0.0
	for k in 4:
		var d := maps[k]
		for z in 128:
			for x in 128:
				steepest = maxf(steepest, maxf(absf(d.heights[z * 129 + x + 1] - d.heights[z * 129 + x]), absf(d.heights[z * 129 + x + 129] - d.heights[z * 129 + x])))
	_check(steepest < 0.45, "No step appears (at most %.2f m over 0.5 m)" % steepest)
	_check(g.match_borders(8.0).is_empty(), "Matching again changes nothing")
	for s: Dictionary in steps:
		maps[s.map].write(s.previous)
	_check(range(4).all(func(k: int) -> bool: return maps[k].heights == previous[k].heights and maps[k].ground_a == previous[k].ground_a), "Undo restores everything")
	for s: Dictionary in steps:
		maps[s.map].write(s.following)
	_check(g.open_items() == 0, "Redo matches again")


func _check_guide() -> void:
	print("One map sets the standard")
	var maps := _four()
	var g := Borders.new(maps, _positions())
	var old := maps[0].heights.duplicate()
	g.match_borders(8.0, PackedInt32Array([0]))
	_check(g.open_items() == 0 and maps[0].heights == old, "It stays as it is itself")
	# Only a piece at the edge changed: the rest of the border stays.
	var b := maps[1].heights.duplicate()
	var p := Brush.new()
	p.active_tool = W.RAISE
	p.radius = 5.0
	p.begin(maps[0], Vector2(32, 0))
	for i in 10:
		p.dab(Vector2(32, 0), 0.1)
	p.finish()
	_check(g.at_edge(0, p.region) and not g.at_edge(0, Rect2i(20, 20, 9, 9)), "Notices whether a stroke touches the edge")
	_check(not g.at_edge(0, Rect2i(0, 20, 9, 9)), "An edge without neighbors does not count")
	var steps := g.match_borders(8.0, PackedInt32Array([0]))
	_check(steps.size() == 1 and steps[0].map == 1 and steps[0].region.size.y < 30, "Only the piece beside it follows (%s)" % str(steps.map(func(s: Dictionary) -> Rect2i: return s.region)))
	_check(g.open_items() == 0 and maps[1].heights[10 * 129] == b[10 * 129], "Further up the border stays")
	# Without the option, only what already matched before counts, and where both sides were painted.
	var before: Array[TerrainData] = []
	for d in maps:
		before.append(d.duplicate(true))
	maps[0].heights[64 * 129 + 128] += 0.3
	maps[1].heights[64 * 129] += 0.1
	maps[2].heights[60] += 1.0
	g.match_borders(8.0, PackedInt32Array([0, 1]), before)
	_check(is_equal_approx(maps[0].heights[64 * 129 + 128], maps[1].heights[64 * 129]) and g.open_items() == 1, "A stroke across the border tears no gap, the rest stays")


func _check_water() -> void:
	print("Water and height offset")
	var a := TerrainData.create_new(64)
	var b := TerrainData.create_new(64)
	var p := Brush.new()
	p.active_tool = W.RIVER
	p.radius = 2.5
	p.begin(a, Vector2(0, 0))
	p.line(PackedVector2Array([Vector2(0, 0), Vector2(20, 2), Vector2(32, 2)]))
	p.finish()
	var g := Borders.new([a, b] as Array[TerrainData], [Vector3.ZERO, Vector3(64, 3, 0)] as Array[Vector3])
	g.match_borders(10.0, PackedInt32Array([0]))
	_check(g.open_items() == 0, "River and heights match although the neighboring map is 3 m higher")
	_check(b.water_at(Vector2(-31.5, 2)) > TerrainData.NO_WATER and b.current_at(Vector2(-31.5, 2)).x > 0.2, "It keeps flowing next door")
	_check(b.water_at(Vector2(-31.5, 20)) == TerrainData.NO_WATER and b.water_at(Vector2(0, 2)) == TerrainData.NO_WATER, "But only there")
	var tight := Vector2(32, 2)
	_check(absf(a.water_at(tight) - b.water_at(Vector2(-32, 2)) - 3.0) < 0.001, "The water level is the same")


func _check_offset() -> void:
	print("Offset maps and maps of different sizes")
	var maps: Array[TerrainData] = [TerrainData.create_new(128), TerrainData.create_new(64)]
	maps[1].heights.fill(2.0)
	var g := Borders.new(maps, [Vector3.ZERO, Vector3(96, 0, 10)] as Array[Vector3])
	g.match_borders(8.0, PackedInt32Array([1]))
	var d := maps[0]
	_check(g.open_items() == 0 and is_equal_approx(d.heights[d._edge_point(S.EAST, 150, 0)], 2.0), "The small map matches the large one")
	var edge := range(257).map(func(i: int) -> float: return d.heights[d._edge_point(S.EAST, i, 0)])
	var jump: float = range(256).map(func(i: int) -> float: return absf(edge[i + 1] - edge[i])).max()
	_check(jump < 0.5 and edge[0] == 0.0 and edge[256] == 0.0, "Beside it the edge blends out softly (%.2f m per point)" % jump)


func _check_neighbors() -> void:
	print("Finding connected maps")
	var scene := Node3D.new()
	root.add_child(scene)
	var worlds: Array[TerrainWorld] = []
	for pos: Vector3 in [Vector3.ZERO, Vector3(64, 0, 0), Vector3(128, 0, 0), Vector3(0, 0, 64), Vector3(300, 0, 0), Vector3(-64, 0, 0)]:
		var t := TerrainWorld.new()
		t.data = TerrainData.create_new(64)
		t.position = pos
		t.add_to_group(&"terrain_world_editor") # In the editor this happens by itself.
		scene.add_child(t)
		t.owner = scene
		worlds.append(t)
	var all := worlds[0].coherence()
	_check(all.size() == 5 and not all.has(worlds[4]), "All that touch, but no distant one")
	_check(all[4] == worlds[2] and worlds[0].coherence(4).size() == 4, "The nearest first, limited on request")
	worlds[1].data = worlds[0].data
	_check(worlds[0].coherence().size() == 3, "A map counts only once, even if two nodes show it")
	scene.free()


func _check_new() -> void:
	print("New map next to the sea")
	var coast := load("res://example/coast_map.res") as TerrainData
	var d := Borders.new_neighbor(coast, S.EAST, 10.0)
	var n := d.points()
	_check(d.heights[128 * n + 40] > -0.2 and d.heights[128 * n] == coast.heights[128 * n + n - 1], "Its land lies as high as the land next door, not as deep as the sea (%.2f m)" % d.heights[128 * n + 40])
