extends "res://tests/test_terrain.gd"
## Checks roads with a hard edge: the distance to the edge is right, nothing gets painted over them anymore, and editing,
## undo, resizing and the way to the tablet keep them.
## Usage: godot --headless --path . --script res://tests/test_hard_edges.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const DRY := TerrainData.NO_WATER


func _run() -> void:
	_check_distance()
	_check_painting()
	_check_heights()
	_check_water()
	_check_plants()
	_check_editing()
	_check_meeting()
	_check_curbs()
	_check_stones()
	await _check_raised()
	_check_close()
	_check_kept()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _road(d: TerrainData, path: Array, hard := true, ground := B.PAVING, radius := 2.0) -> Dictionary:
	var p := _brush(W.ROAD, radius)
	p.ground = ground
	p.hard_edge = hard
	p.begin(d, path[0])
	p.line(PackedVector2Array(path))
	return p.finish()


## Everything about the road itself: its edge, heights and water at the points on it, and all grounds where none beside it plays a part.
func _state(d: TerrainData) -> Array:
	var out := [d.road_ground.duplicate(), d.road_edge.duplicate()]
	for i in d.road_edge.size():
		var inside := TerrainData.edge_distance(d.road_edge[i])
		if inside > 0.0:
			out.append([d.heights[i], d.water[i] if d.water else DRY])
		if inside >= 0.5:
			out.append([d.ground_a.slice(i * 4, i * 4 + 4), d.ground_b.slice(i * 4, i * 4 + 3)])
	return out


## Share of paving at a point, 0 to 1.
func _paving(d: TerrainData, pos: Vector2) -> float:
	return d.ground_b[d._nearest_point(pos) * 4] / 255.0


func _check_distance() -> void:
	print("Edge")
	var d := TerrainData.create_new(64)
	var stroke := _road(d, [Vector2(-20, 0.2), Vector2(20, 0.2)])
	var broad := 0.0
	for x in range(-150, 150):
		var way := 0.0
		while d.inside_hard_road(Vector2(x * 0.1, way)) > 0.0:
			way += 0.005
		broad = maxf(broad, absf(way - 2.2))
	_check(broad < 0.02, "It lies where it should, between the grid points too (%.3f m off)" % broad)
	d.write(stroke.previous)
	_check(d.road_edge.count(0) == d.road_edge.size() and _paving(d, Vector2.ZERO) == 0.0, "Undo")
	d.write(stroke.following)
	_check(d.inside_hard_road(Vector2(0, 0.2)) > 1.2, "Redo")
	d = TerrainData.create_new(64)
	_road(d, [Vector2(-15, -15), Vector2(12, 11)])
	var normal := Vector2(27, 26).normalized().orthogonal()
	broad = 0.0
	for k in range(-60, 60):
		var on_it := Vector2(-1.5, -2.0) + Vector2(27, 26).normalized() * k * 0.13
		on_it += normal * normal.dot(Vector2(-15, -15) - on_it)
		broad = maxf(broad, absf(d.inside_hard_road(on_it + normal * 2.0)))
	_check(broad < 0.03, "Diagonally it is straight as well (%.3f m)" % broad)
	d = TerrainData.create_new(64)
	_road(d, [Vector2(-20, 0), Vector2(20, 0)], false)
	_check(d.road_edge.is_empty(), "A normal road knows nothing about it")


func _check_painting() -> void:
	print("Painting over it")
	var d := TerrainData.create_new(64)
	_road(d, [Vector2(-20, 0), Vector2(20, 0)])
	var before := _state(d)
	for tool: Array in [[W.GROUND, B.DIRT], [W.GROUND, B.PAVING], [W.GROUND, B.SAND]]:
		var p := _brush(tool[0], 3.0)
		p.ground = tool[1]
		_paint(p, d, [Vector2(-5, 2.5), Vector2(0, 2.0), Vector2(5, 1.0)])
	_check(_state(d) == before, "Other grounds do not get onto it")
	_check(d.ground_at(Vector2(0, 3.5)) == B.SAND and d.ground_at(Vector2(0, 2.5)) == B.SAND, "Right beside it they do")
	var share := _paving(d, Vector2(0, 2.0))
	_check(absf(share - 0.5) < 0.02, "Its edge stays exactly where it was (%.2f)" % share)
	var p := _brush(W.ERASER, 4.0)
	p.also_ground = true
	_paint(p, d, [Vector2(0, 0)])
	_check(_state(d) == before and d.ground_at(Vector2(0, 3.5)) == B.MEADOW, "The eraser clears only the ground beside it")
	p = _brush(W.GROUND, 1.0)
	p.ground = B.DIRT
	p.begin(d, Vector2(-12, -6))
	p.angular = true
	p.fill_up(Vector2(-12, -6), Vector2(12, 6))
	p.finish()
	_check(_state(d) == before and d.ground_at(Vector2(0, 5)) == B.DIRT, "A whole area leaves it out too")
	_road(d, [Vector2(6, -15), Vector2(6, 15)], false, B.ASPHALT)
	_check(_state(d) == before and d.ground_at(Vector2(6, 8)) == B.ASPHALT, "A normal road crossing it runs underneath")


func _check_heights() -> void:
	print("Heights")
	for tool: int in [W.RAISE, W.LOWER, W.SMOOTH, W.FLATTEN, W.PLATEAU, W.SLOPE]:
		var d := TerrainData.create_new(64)
		var n := d.points()
		for i in d.heights.size():
			d.heights[i] = sin(i % n * 0.2) * 0.5 + 2.0
		_road(d, [Vector2(-20, 0), Vector2(20, 0)])
		var before := _state(d)
		var old := d.heights.duplicate()
		var p := _brush(tool, 5.0)
		p.step_height = 2.0
		p.fixed_height = 4.0 if tool == W.FLATTEN else NAN
		var stroke := _paint(p, d, [Vector2(-4, 3), Vector2(-2, 2), Vector2(0, 3), Vector2(2, 4), Vector2(4, 3), Vector2(4, 3)])
		var changed := old != d.heights
		_check(_state(d) == before and changed, "%s: the road stays flat, the ground beside it changes" % W.find_key(tool))
		d.write(stroke.previous)
		_check(d.heights == old, "  Undo")
	var d := TerrainData.create_new(64)
	_road(d, [Vector2(-20, 0), Vector2(20, 0)])
	var once := d.duplicate(true) as TerrainData
	for pair: Array in [[once, 1], [d, 12]]:
		var p := _brush(W.FLATTEN, 5.0)
		p.fixed_height = 3.0
		var positions: Array[Vector2] = []
		for i: int in pair[1]:
			positions.append(Vector2(0, 5))
		_paint(p, pair[0], positions)
	_check(once.heights == d.heights, "Beside the road it makes no difference how often the brush passes over")
	_check(d.height_at(Vector2(0, 2.5)) < 1.5 and d.height_at(Vector2(0, 4)) > 2.5, "It rises next to the edge (%.2f, %.2f m)" % [d.height_at(Vector2(0, 2.5)), d.height_at(Vector2(0, 4))])


func _check_water() -> void:
	print("Water")
	for tool: int in [W.LAKE, W.SEA]:
		var d := TerrainData.create_new(64)
		_road(d, [Vector2(-20, 0), Vector2(20, 0)])
		var before := _state(d)
		_paint(_brush(tool, 8.0), d, [Vector2(0, 8), Vector2(0, 6), Vector2(0, 4)])
		_check(_state(d) == before and d.water_at(Vector2(0, 8)) > DRY, "%s: it ends at the road" % W.find_key(tool))
	var d := TerrainData.create_new(64)
	_road(d, [Vector2(-20, 0), Vector2(20, 0)])
	var before := _state(d)
	_drag(_brush(W.RIVER, 2.0), d, Vector2(0, -20), Vector2(0, 20))
	_check(_state(d) == before and d.water_at(Vector2(0, 10)) > DRY and d.water_at(Vector2(0, -10)) > DRY, "A river lies on both sides of it, the road runs across like a dam")
	Lines.change(d, 1, null)
	_check(_state(d) == before and d.water_at(Vector2(0, 10)) == DRY, "Deleting the river leaves the road alone")


func _check_plants() -> void:
	print("Plants")
	var d := TerrainData.create_new(64)
	_paint(_brush(W.GRASS, 6.0), d, [Vector2(0, 0)])
	_road(d, [Vector2(-20, 0), Vector2(20, 0)])
	_check(not d.grass_at(Vector2(0, 0)) and d.grass_at(Vector2(0, 4)), "Tall grass disappears under it")
	_paint(_brush(W.GRASS, 6.0), d, [Vector2(0, 0)])
	_check(not d.grass_at(Vector2(0, 1.5)) and d.grass_at(Vector2(0, 4)), "And does not grow on it again")
	var p := _brush(W.FOLIAGE, 6.0)
	p.foliage_types.assign([load("res://addons/terrain_editor/foliage/" + Array(DirAccess.get_files_at("res://addons/terrain_editor/foliage")).filter(func(f: String) -> bool: return f.ends_with(".tres"))[0])])
	_paint(p, d, [Vector2(0, 0)])
	_check(d.foliage[0][d._nearest_point(Vector2(0, 1))] == 0 and d.foliage[0][d._nearest_point(Vector2(0, 4))] > 0, "Neither does foliage")


func _check_editing() -> void:
	print("Editing")
	var d := TerrainData.create_new(64)
	var untouched := [d.heights.duplicate(), d.ground_a.duplicate(), d.ground_b.duplicate()]
	_road(d, [Vector2(-20, 0), Vector2(20, 0)])
	var l := d.lines[0]
	_check(l.settings.get(&"hard_edge") == true and l.edge_positions.size() > 0, "The line remembers it")
	Lines.change(d, 0, Lines.modified(l, PackedVector2Array([Vector2(-20, 0), Vector2(0, 10), Vector2(20, 0)]), {}))
	_check(d.inside_hard_road(Vector2(0, 10)) > 1.0 and d.inside_hard_road(Vector2(0, 0)) < -1.0 and _paving(d, Vector2.ZERO) == 0.0, "Moved, the edge comes along")
	var e := Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"hard_edge": false }))
	_check(d.road_edge.count(0) == d.road_edge.size() and _paving(d, Vector2(0, 10)) == 1.0, "Switched off, it is a normal road")
	d.write(e.previous)
	_check(d.inside_hard_road(Vector2(0, 10)) > 1.0, "Undo")
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"radius": 3.0 }))
	_check(absf(d.inside_hard_road(Vector2(0, 10)) - 1.25) < 0.01 and d.inside_hard_road(Vector2(0, 12.5)) > 0.2, "Wider")
	Lines.change(d, 0, null)
	_check(d.road_edge.count(0) == d.road_edge.size() and [d.heights, d.ground_a, d.ground_b] == untouched, "Deleted without a trace")
	var p := _brush(W.ROAD, 2.0)
	p.ground = B.PAVING
	p.hard_edge = true
	p.outline = TerrainLine.outline(Vector2(-12, -10), Vector2(12, 10), true)
	p.begin(d, p.outline.points[0])
	p.line(p.outline.points)
	p.finish()
	_check(absf(d.inside_hard_road(Vector2(0, 8))) < 0.02 and absf(d.inside_hard_road(Vector2(14, 0))) < 0.02 and d.inside_hard_road(Vector2.ZERO) < -1.0, "As a rectangle too")


func _check_meeting() -> void:
	print("Roads that meet")
	var d := TerrainData.create_new(64)
	_road(d, [Vector2(-20, 0), Vector2(20, 0)])
	var p := _brush(W.ROAD, 2.0)
	p.ground = B.PAVING
	p.hard_edge = true
	p.connections = [{ index = 0, pos = Vector2.ZERO }, {}]
	_drag(p, d, Vector2.ZERO, Vector2(0, 20))
	var closed := true
	for i in range(0, 30):
		closed = closed and d.inside_hard_road(Vector2(0, i * 0.2)) > 0.9
	_check(closed, "Two of the same kind become one, without an edge in between")
	_check(d.inside_hard_road(Vector2(0, -2.5)) < -0.4 and absf(d.inside_hard_road(Vector2(2, 10))) < 0.02, "Their outer edges stay")
	var before := _state(d)
	Lines.change(d, 1, null)
	_check(d.inside_hard_road(Vector2(0, 5)) < -1.0 and absf(d.inside_hard_road(Vector2(0, 2))) < 0.02 and _state(d) != before, "Without the second one the first is whole again")
	_road(d, [Vector2(5, -15), Vector2(5, 15)], true, B.ASPHALT)
	_check(d.ground_at(Vector2(5, 0)) == B.PAVING and d.road_ground[d._nearest_point(Vector2(5, 0))] == B.PAVING and d.road_ground[d._nearest_point(Vector2(5, 8))] == B.ASPHALT, "Where another kind crosses, the one drawn first stays")


## Curb at a point: which one, meters inside the road, meters along it, width. As the shader reads it.
func _curb(d: TerrainData, pos: Vector2) -> Array:
	var i := d._nearest_point(pos) * 4
	var c := d.road_curb
	return [c[i], c[i + 1] / 51.0 - 1.0, (c[i + 2] + (c[i + 3] & 7) * 256) / 64.0, ((c[i + 3] >> 3) + 1) * TerrainData.CURB_STEP]


func _curb_road(d: TerrainData, path: Array, curb: int, width := 0.3, ground := B.PAVING, high := 0.0) -> Dictionary:
	var p := _brush(W.ROAD, 2.0)
	p.curb_height = high
	p.ground = ground
	p.curb = curb
	p.curb_width = width
	p.begin(d, path[0])
	p.line(PackedVector2Array(path))
	return p.finish()


func _check_curbs() -> void:
	print("Curbs")
	var d := TerrainData.create_new(128)
	var stroke := _curb_road(d, [Vector2(-40, 0), Vector2(40, 0)], 2, 1.1)
	var c := _curb(d, Vector2(-30, 1.5))
	_check(c[0] == 2 and absf(c[1] - 0.5) < 0.011 and absf(c[2] - 10.0) < 0.02 and is_equal_approx(c[3], 1.1), "Kind, distance, way along the road and width are stored: %s" % [c])
	_check(absf(_curb(d, Vector2(2, 1.5))[2] - 10.0) < 0.02, "After 32 m the way starts over")
	_check(absf(d.inside_hard_road(Vector2(0, 2))) < 0.02 and d.lines[0].settings[&"hard_edge"] == false, "With a curb the edge is hard by itself")
	_check(absf(_curb(d, Vector2(42, 0))[2] - fmod(80.0 + 1.45 * PI * 0.5, 32.0)) < 0.05 and absf(_curb(d, Vector2(40, 2))[2] - 16.0) < 0.05, "At its end it goes around")
	d.write(stroke.previous)
	_check(d.road_curb.is_empty() or d.road_curb.count(0) == d.road_curb.size(), "Undo")
	d.write(stroke.following)
	_check(_curb(d, Vector2(-30, 1.5)) == c, "Redo")
	_curb_road(d, [Vector2(-10, 0), Vector2(-10, 30)], 0, 0.3, B.DIRT)
	_check(_curb(d, Vector2(-10, 1.5))[0] == 2, "A dirt track that joins does not interrupt it")
	_curb_road(d, [Vector2(0, 0), Vector2(0, 30)], 0)
	_check(_curb(d, Vector2(0, 1.5))[0] == 0 and _curb(d, Vector2(-5, 1.5))[0] == 2, "One with the same surface does")
	var p := _brush(W.ROAD, 2.0)
	p.ground = B.PAVING
	p.hard_edge = true
	p.begin(d, Vector2(20, 0))
	p.line(PackedVector2Array([Vector2(20, 0), Vector2(20, 30)]))
	p.finish()
	_check(_curb(d, Vector2(20, 1.5))[1] > 1.5 and _curb(d, Vector2(10, 1.5))[1] < 0.6, "Where another road with a hard edge joins, it leaves the mouth open")
	var e := Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"curb": 0 }))
	_check(not d.road_curb.has(2) and d.inside_hard_road(Vector2(-20, 0)) < -1.0 and _paving(d, Vector2(-20, 0)) == 1.0, "Switched off, it is a normal road again")
	d.write(e.previous)
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"curb": 4, &"curb_width": 0.2 }))
	_check(_curb(d, Vector2(-30, 1.5))[0] == 4 and is_equal_approx(_curb(d, Vector2(-30, 1.5))[3], 0.2), "An existing road gets another one")
	d = TerrainData.create_new(64)
	_road(d, [Vector2(-20, 0), Vector2(20, 0)])
	d.lines[0].settings.erase(&"curb")
	d.lines[0].settings.erase(&"curb_width")
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"curb": 1, &"curb_width": 0.2 }))
	_check(_curb(d, Vector2(0, 1.5))[0] == 1, "So does one from an older version")
	Lines.change(d, 0, null)
	_check(d.road_curb.count(0) == d.road_curb.size() and d.road_edge.count(0) == d.road_edge.size(), "Deleted without a trace")
	_curb_road(d, [Vector2(-20, 0), Vector2(20, 0)], 16, 3.0)
	_check(is_equal_approx(_curb(d, Vector2(0, 1.5))[3], 1.2), "Even a wide one leaves some of the road free")
	var t := TerrainWorld.new()
	t.data = d
	t.appearance = TerrainAppearance.new()
	root.add_child(t)
	var layer := func(kind: int) -> int: return t._material.get_shader_parameter(&"curb_layers")[kind]
	_check(layer.call(16) == -1 and layer.call(1) == -1, "A curb that no longer exists is not drawn, unused ones are not loaded")
	var type := TerrainGroundType.new()
	type.texture_image = ImageTexture.create_from_image(Image.create_empty(64, 16, false, Image.FORMAT_RGB8))
	t.appearance.set_custom(TerrainAppearance.CURB + 16, type)
	_check(layer.call(16) >= 0 and t._material.get_shader_parameter(&"curb_lengths")[16] == 4.0, "One's own keeps the proportions of its texture")
	_check(t._material.get_shader_parameter(&"curb_map").get_image().get_data() == d.road_curb, "The shader gets the points")
	t.free()


## The joints of the stones have to stand at right angles to the edge everywhere, and the stones must be about equally long.
func _check_stones() -> void:
	print("Stones along the curb")
	var d := TerrainData.create_new(128)
	var ring := []
	for i in 41:
		ring.append(Vector2(0, -36) + Vector2.from_angle(i * TAU / 40.0) * 9.0)
	var draw := func(path: Array, wide: float, joins := {}) -> void:
		var p := _brush(W.ROAD, wide)
		p.ground = B.ASPHALT
		p.curb = 5
		p.curb_width = 1.5
		p.curb_ratio = TerrainAppearance.new().curb_ratio(5)
		if joins:
			p.partner = [joins] as Array[Dictionary]
		p.begin(d, path[0])
		p.line(PackedVector2Array(path))
		p.finish()
	draw.call([Vector2(-50, 0), Vector2(50, 0)], 5.0)
	draw.call([Vector2(0, 0), Vector2(6, 40)], 4.0, { pos = Vector2.ZERO, path = PackedVector2Array([Vector2(-50, 0), Vector2(50, 0)]), radius = 5.0 })
	draw.call(ring, 4.0)
	var ratio: float = TerrainAppearance.new().curb_ratio(5)
	var tile := 32.0 / maxf(roundf(32.0 / (1.5 * ratio)), 1.0)
	_check(_stretch(d, tile, Rect2(-14, -8, 32, 24)) < 0.45, "Around the corners of a junction (%.2f)" % _stretch(d, tile, Rect2(-14, -8, 32, 24)))
	var widths := range(0, 19).map(func(k: int) -> float: # Across the curb, from the grass to the road, all around one of the corners.
		var direction := Vector2.from_angle(PI + k * PI / 36.0)
		var center := Vector2(10.75, 11.0)
		var from := 0.0
		var until := 0.0
		for j in 300:
			var pos := center + direction * j * 0.05
			from = j * 0.05 if from == 0.0 and d.inside_hard_road(pos) > 0.0 else from
			until = j * 0.05 if until == 0.0 and d.road_curb[d._nearest_point(pos) * 4 + 1] / 51.0 - 1.0 > 1.5 else until
		return until - from)
	_check(widths.max() - widths.min() < 0.6 and absf(widths.reduce(func(a: float, b: float) -> float: return a + b) / widths.size() - 1.5) < 0.15, "And everywhere equally wide (%.2f to %.2f m)" % [widths.min(), widths.max()])
	_check(_stretch(d, tile, Rect2(-56, -6, 12, 12)) < 0.45, "Around the end of a road (%.2f)" % _stretch(d, tile, Rect2(-56, -6, 12, 12)))
	_check(_stretch(d, tile, Rect2(-16, -50, 32, 28)) < 0.45, "In a ring, also where it closes (%.2f)" % _stretch(d, tile, Rect2(-16, -50, 32, 28)))


## By how much the way from one point on the curb to the next differs from the distance between them along the edge, at most. In parts of it.
func _stretch(d: TerrainData, tile: float, area: Rect2) -> float:
	var n := d.points()
	var at := func(i: int) -> Vector2: # How far inside and how far along.
		var c := d.road_curb
		return Vector2(c[i * 4 + 1] / 51.0 - 1.0, (c[i * 4 + 2] + (c[i * 4 + 3] & 7) * 256) / 64.0)
	var worst := 0.0
	var from := Vector2i((area.position + Vector2.ONE * d.size * 0.5) / TerrainData.CELL)
	for z in range(from.y, from.y + int(area.size.y / TerrainData.CELL)):
		for x in range(from.x, from.x + int(area.size.x / TerrainData.CELL)):
			var i := z * n + x
			var here: Vector2 = at.call(i)
			if here.x < 0.0 or here.x > 1.5:
				continue
			var inward := Vector2(at.call(i + 1).x - at.call(i - 1).x, at.call(i + n).x - at.call(i - n).x).normalized()
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var way: float = at.call(i + step.x + step.y * n).y - here.y
				var expected := inward.orthogonal().dot(step) * TerrainData.CELL
				worst = maxf(worst, minf(absf(wrapf(way - expected, -tile * 0.5, tile * 0.5)), absf(wrapf(way + expected, -tile * 0.5, tile * 0.5))) / TerrainData.CELL)
	return worst


func _check_raised() -> void:
	print("Raised curbs")
	var d := TerrainData.create_new(64)
	_curb_road(d, [Vector2(-20, 0), Vector2(20, 1)], 2, 0.3, B.PAVING, 0.15)
	_check(d.heights.count(0.0) == d.heights.size() and d.road_curb.has(2 | 3 << 5) and d._is_curb_used(2) and not d._is_curb_used(3), "The ground keeps its height, only the curb knows how high it is")
	var here := func(way: float) -> float: # Across the road, from its middle.
		return snappedf(d.standing_height(Vector2(0, 0.5) + Vector2(-1, 40).normalized() * way), 0.001)
	_check([0.0, 1.0, 1.6, -1.6].map(here) == [-0.15, -0.15, -0.15, -0.15] and [1.8, -1.9, 2.5].map(here) == [0.0, 0.0, 0.0], "The road lies lower, the curb as high as the ground beside it")
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var own := t._tiles.filter(func(m: MeshInstance3D) -> bool: return m.mesh.get_surface_count() > 1)
	_check(own.size() == 8 and own.all(func(m: MeshInstance3D) -> bool: return m.material_override == null and m.mesh.surface_get_material(0) == t._material and m.mesh.surface_get_material(1) == t._edge_material), "Only blocks with a road get their own meshes, a fine and a coarse one (%d)" % own.size())
	_check(["HARD", "STEPS", "CURBS"].all(func(what: String) -> bool: return "#define %s 1" % what in t._edge_material.shader.code) and "#define HARD 0" in t._material.shader.code and "#define STEPS 0" in t._material.shader.code, "Only their parts at the edge know how to draw edges, curbs and steps")
	_check(t._edge_material.get_shader_parameter(&"heightmap") == t._material.get_shader_parameter(&"heightmap") and t._edge_material.get_shader_parameter(&"points") == d.points(), "Otherwise both know the same")
	_check(is_equal_approx(_lowest(t), -0.15) and _merges(t), "The road is lowered in the mesh, and in the distance the fine one turns into the coarse one")
	var sizes := _areas(t)
	var steps: float = sizes[1]
	_check(sizes[0], "Without gaps or overlaps")
	_check(absf(steps - 0.15 * (2.0 * Vector2(40, 1).length() + TAU * 1.7)) < 0.15, "The step runs once around the road (%.2f m²)" % steps)
	await _walk(t)

	_curb_road(d, [Vector2(0, 0.5), Vector2(0, 20)], 0)
	t.refresh(d.everything(), TerrainData.Layer.GROUND)
	var mouth := range(0, 60).map(func(k: int) -> float: return d.standing_height(Vector2(0, k * 0.05)))
	var jump := range(1, 60).map(func(k: int) -> float: return absf(mouth[k] - mouth[k - 1])).max() as float
	_check(is_equal_approx(mouth[0], -0.15) and mouth[-1] == 0.0 and jump < 0.03, "Where a road without one joins, a ramp leads up to it instead of a step (%.3f m)" % jump)
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"curb_height": 0.0 }))
	t.refresh(d.everything(), TerrainData.Layer.GROUND)
	_check(d.lines[0].settings[&"curb"] == 2 and is_equal_approx(d.standing_height(Vector2(-6, 0.3)), 0.0) and _lowest(t) == 0.0 \
			and Array((t._shape.shape as HeightMapShape3D).map_data).max() == 0.0 and Array((t._shape.shape as HeightMapShape3D).map_data).min() == 0.0, "With a height of 0 everything is level again")
	for field: PackedByteArray in [d.road_ground, d.road_edge, d.road_curb]:
		field.fill(0)
	t.refresh(d.everything(), TerrainData.Layer.GROUND)
	_check(t._tiles.all(func(m: MeshInstance3D) -> bool: return m.mesh.get_surface_count() == 1 and m.material_override == t._material), "Without the road all blocks share their mesh again")
	t.free()


func _check_close() -> void:
	print("Two roads close to each other")
	var d := TerrainData.create_new(64)
	_curb_road(d, [Vector2(-20, 0), Vector2(20, 0)], 2, 0.3, B.PAVING, 0.15)
	_curb_road(d, [Vector2(-20, 4.6), Vector2(20, 3.6)], 1, 0.2, B.ASPHALT, 0.15) # First there is a gap, then they overlap.
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var with_both := t._tiles.filter(func(m: MeshInstance3D) -> bool: return range(m.mesh.get_surface_count()).any(func(k: int) -> bool: return m.mesh.surface_get_material(k) == t._shared_material))
	_check(with_both.size() == 4 and "#define SHARED 1" in t._shared_material.shader.code and "#define SHARED 0" in t._edge_material.shader.code, "Only the cells in between know both of them (%d)" % with_both.size())
	_check(_areas(t)[0], "Without gaps or overlaps")
	t.free()


## Whether the meshes cover their blocks exactly once, and how large all steps are together.
func _areas(t: TerrainWorld) -> Array:
	var good := true
	var steps := 0.0
	for m in t._tiles:
		var area := 0.0
		for s in m.mesh.get_surface_count():
			var fields := m.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = fields[Mesh.ARRAY_VERTEX]
			var order: PackedInt32Array = fields[Mesh.ARRAY_INDEX] if fields[Mesh.ARRAY_INDEX] else PackedInt32Array(range(points.size()))
			for k in range(0, order.size(), 3):
				var a := points[order[k]]
				var b := points[order[k + 1]] - a
				var c := points[order[k + 2]] - a
				area += Vector2(b.x, b.z).cross(Vector2(c.x, c.z)) * 0.5
				if a.y >= 3.0:
					steps += b.cross(c).length() * 0.5
		good = good and absf(area / (t.grid_size * t.grid_size) - 1.0) < 0.0001
	return [good, steps]


## The lowest point of all blocks, without the rim that hangs down.
func _lowest(t: TerrainWorld) -> float:
	var out := 0.0
	for m in t._tiles:
		for y in Array(m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]).map(func(v: Vector3) -> float: return v.y):
			out = minf(out, y) if y > -0.9 else out
	return out


## Does the fine mesh lie as high as the coarse one at their common points once it has turned into it?
func _merges(t: TerrainWorld) -> bool:
	var per := roundi(t.grid_size / TerrainData.CELL)
	for i in t._tiles.size() / 2:
		var fine := t._tiles[i * 2].mesh.surface_get_arrays(0)
		var coarse := t._tiles[i * 2 + 1].mesh.surface_get_arrays(0)
		for z in per / 2 + 1:
			for x in per / 2 + 1:
				var k := z * 2 * (per + 1) + x * 2
				if absf(fine[Mesh.ARRAY_VERTEX][k].y + fine[Mesh.ARRAY_TEX_UV][k].y - coarse[Mesh.ARRAY_VERTEX][z * (per / 2 + 1) + x].y) > 0.0001:
					return false
	return true


## A character walks straight across the road and back up on the other side.
func _walk(t: TerrainWorld) -> void:
	var who := CharacterBody3D.new()
	var body := CollisionShape3D.new()
	body.shape = CapsuleShape3D.new()
	body.position.y = 1.0
	who.add_child(body)
	who.position = Vector3(3, 0.1, -5)
	root.add_child(who)
	var deepest := 0.0
	var steepest := 0.0
	for k in 240:
		who.velocity = Vector3(0, who.velocity.y - 0.3, 3.0)
		who.move_and_slide()
		await physics_frame
		deepest = minf(deepest, who.position.y)
		steepest = maxf(steepest, who.get_floor_angle() if who.is_on_floor() else 0.0)
	_check(who.position.z > 5.0 and absf(who.position.y) < 0.03 and absf(deepest + 0.15) < 0.03, "A character walks down onto the road and up again (%.2f m, %.0f°)" % [deepest, rad_to_deg(steepest)])
	who.free()


func _check_kept() -> void:
	print("Files, sizes and tablet")
	var d := TerrainData.create_new(64)
	_curb_road(d, [Vector2(-20, 0), Vector2(20, 0)], 3)
	var c := _curb(d, Vector2(3, 1.5))
	d.write(d.in_size(128))
	_check(d.is_valid() and absf(d.inside_hard_road(Vector2(0, 2))) < 0.02 and d.inside_hard_road(Vector2(0, 0)) > 1.0, "A larger map keeps the edge in its place")
	_check(c[0] == 3 and _curb(d, Vector2(3, 1.5)) == c, "And the curb")
	var types := Package.all_types([d] as Array[TerrainData])
	var back := Package.read_response(Package.pack_response([{ map = "k", state = "s", replaced = false, data = d }] as Array[Dictionary]), types)
	_check(back.error == "" and back.maps[0].data.road_edge == d.road_edge and back.maps[0].data.road_ground == d.road_ground and back.maps[0].data.road_curb == d.road_curb and back.maps[0].data.lines[0].edge_after == d.lines[0].edge_after, "The way to the tablet and back")
	d.road_curb.resize(5)
	_check(not d.is_valid(), "A wrong length is noticed")
	d = TerrainData.create_new(64)
	_road(d, [Vector2(-20, 0), Vector2(20, 0)])
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var image: Image = t._texture_slope.get_image()
	var i := d._nearest_point(Vector2(3, 2))
	var color := image.get_pixel(i % d.points(), i / d.points())
	_check(t._hard_edges and image.get_format() == Image.FORMAT_RGBA8 and color.b8 == B.PAVING and color.a8 == d.road_edge[i], "The shader gets ground and distance")
	_check(t._edge_material.shader.code.contains("#define HARD 1") and t._edge_material.shader.code.contains("#define CURBS 0") and t._material.shader.code.contains("#define SLOPE_MAP 0"), "And is only then able to draw it, without a curb that is not there")
	t.data = TerrainData.create_new(64)
	_check(not t._hard_edges and t._edge_material.shader == t._material.shader and t._material.shader.code.contains("#define HARD 0") and t._material.shader.code.contains("#define STEPS 0"), "Maps without such roads pay nothing for it")
	t.free()
