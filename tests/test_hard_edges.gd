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


func _check_kept() -> void:
	print("Files, sizes and tablet")
	var d := TerrainData.create_new(64)
	_road(d, [Vector2(-20, 0), Vector2(20, 0)])
	d.write(d.in_size(128))
	_check(d.is_valid() and absf(d.inside_hard_road(Vector2(0, 2))) < 0.02 and d.inside_hard_road(Vector2(0, 0)) > 1.0, "A larger map keeps the edge in its place")
	var types := Package.all_types([d] as Array[TerrainData])
	var back := Package.read_response(Package.pack_response([{ map = "k", state = "s", replaced = false, data = d }] as Array[Dictionary]), types)
	_check(back.error == "" and back.maps[0].data.road_edge == d.road_edge and back.maps[0].data.road_ground == d.road_ground and back.maps[0].data.lines[0].edge_after == d.lines[0].edge_after, "The way to the tablet and back")
	d.road_edge.resize(5)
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
	_check(t._material.shader.code.contains("#define HARD 1"), "And is only then able to draw it")
	t.data = TerrainData.create_new(64)
	_check(not t._hard_edges and t._material.shader.code.contains("#define HARD 0"), "Maps without such roads pay nothing for it")
	t.free()
