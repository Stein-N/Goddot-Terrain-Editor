extends "res://tests/test_terrain.gd"
## Checks the area tool: round and square, with all brushes that support it.
## Usage: godot --headless --path . --script res://tests/test_patches.gd

const A := Vector2(-12, -6)
const O := Vector2(8, 4) ## Opposite corner. The center is at (-2, -1), 20 x 10 m in size.
const CENTER := Vector2(-2, -1)


func _run() -> void:
	_check_outline()
	_check_heights()
	_check_paint()
	_check_water()
	_check_border_cases()
	_measure()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _fill_up(p: Brush, d: TerrainData, a := A, b := O) -> Dictionary:
	p.begin(d, a)
	p.fill_up(a, b)
	return p.finish()


func _patch_area(w: Brush.Tool, angular := true) -> Brush:
	var p := _brush(w)
	p.angular = angular
	return p


func _check_outline() -> void:
	print("Outline")
	for angular: bool in [true, false]:
		var d := TerrainData.create_new(64)
		var p := _patch_area(W.GROUND, angular)
		p.ground = B.SAND
		_fill_up(p, d)
		var wrong := 0
		var amount := 0
		for z in range(-40, 41):
			for x in range(-60, 61):
				var pos := Vector2(x, z) * 0.5
				var dist := (pos - CENTER).abs()
				var edge := maxf(dist.x - 10.0, dist.y - 5.0) if angular else ((dist / Vector2(10, 5)).length() - 1.0) * 5.0
				if absf(edge) < 0.8:
					continue # Right at the edge it may be soft.
				var sand := d.ground_at(pos) == B.SAND
				amount += int(sand)
				wrong += int(sand != (edge < 0.0))
		_check(wrong == 0 and amount > 300, "%s: exactly the dragged area, nothing beside it (%d points)" % ["Rectangle" if angular else "Ellipse", amount])
	var toward := TerrainData.create_new(64)
	var back := TerrainData.create_new(64)
	_fill_up(_patch_area(W.GROUND), toward)
	_fill_up(_patch_area(W.GROUND), back, O, A)
	_check(toward.ground_a == back.ground_a and toward.ground_a.count(255) > 100, "No matter which corner it is dragged from")


func _check_heights() -> void:
	print("Heights")
	var d := TerrainData.create_new(64)
	var start := d.heights.duplicate()
	var p := _patch_area(W.RAISE)
	p.stamp_height = 3.0
	p.patch_edge = 2.0
	var stroke := _fill_up(p, d)
	_check(is_equal_approx(d.height_at(CENTER), 3.0) and is_equal_approx(d.height_at(Vector2(5.5, -1)), 3.0) and absf(d.height_at(Vector2(7, -1)) - 1.5) < 0.05 and d.height_at(Vector2(8.5, -1)) == 0.0, "Raise lifts it evenly, only the edge blends out")
	d.write(stroke.previous)
	_check(d.heights == start, "Undo")
	p.patch_edge = 0.0
	p.reverse = true
	_fill_up(p, d)
	_check(is_equal_approx(d.height_at(Vector2(7.5, 3.5)), -3.0) and d.height_at(Vector2(8.5, 0)) == 0.0, "Without an edge a hard border, Shift lowers")
	d.write(stroke.previous)
	d.heights = start.duplicate()
	p = _patch_area(W.LOWER, false)
	p.stamp_height = 2.0
	p.patch_edge = 1.0
	_fill_up(p, d)
	_check(is_equal_approx(d.height_at(CENTER), -2.0) and d.height_at(Vector2(7.5, 3.5)) == 0.0, "With round, the corners stay")

	d.heights = start.duplicate()
	var high := _brush(W.PLATEAU, 3.0)
	high.step_height = 5.0
	_paint(high, d, [CENTER])
	p = _patch_area(W.FLATTEN)
	p.fixed_height = 1.0
	p.patch_edge = 1.0
	_fill_up(p, d)
	_check(is_equal_approx(d.height_at(CENTER), 1.0) and is_equal_approx(d.height_at(Vector2(-10, 2)), 1.0), "Flatten to a fixed height")
	d.heights = start.duplicate()
	p = _patch_area(W.PLATEAU)
	p.step_height = 2.0
	_fill_up(p, d)
	_check(is_equal_approx(d.height_at(CENTER), 2.0) and d.height_at(Vector2(7, 3)) > 1.9 and d.height_at(Vector2(10, 0)) == 0.0, "Plateau with a steep edge")

	for i in d.heights.size():
		d.heights[i] = 0.6 if (i / 129 + i % 129) % 2 else 0.0
	p = _patch_area(W.SMOOTH)
	p.patch_edge = 0.0
	_fill_up(p, d)
	var restless := 0.0
	for x in range(-9, 6):
		restless = maxf(restless, absf(d.height_at(Vector2(x, 0)) - d.height_at(Vector2(x + 0.5, 0))))
	_check(restless < 0.05 and absf(d.height_at(Vector2(20, 0)) - d.height_at(Vector2(20.5, 0))) > 0.5, "Smooth only calms the inside (%.3f m)" % restless)


func _check_paint() -> void:
	print("Painting and placing")
	var d := TerrainData.create_new(64)
	_fill_up(_patch_area(W.GRASS, false), d)
	_check(d.grass_at(CENTER) and d.grass_at(Vector2(7, -1)) and not d.grass_at(Vector2(7, 3)), "Tall grass")
	var p := _patch_area(W.FOLIAGE)
	p.foliage_types = [load("res://addons/terrain_editor/foliage/1_short_grass.tres")] as Array[TerrainFoliageType]
	_fill_up(p, d)
	_check(d.foliage[0][d._nearest_point(Vector2(7, 3))] == 255 and d.foliage[0][d._nearest_point(Vector2(9, 0))] == 0, "Foliage")
	p = _patch_area(W.TINT)
	p.patch_edge = 1.0
	_fill_up(p, d)
	_check(d.tint[d._nearest_point(CENTER) * 4 + 3] == 255 and d.tint[d._nearest_point(Vector2(9, 0)) * 4 + 3] == 0, "Tint")
	p = _patch_area(W.SCATTER, false)
	p.strength = 0.5
	p.scatter_types = [_type("8_stones")] as Array[TerrainObjectType]
	_fill_up(p, d, Vector2(-30, -20), Vector2(30, 20))
	var list := d.objects[0]
	var outside_part := 0
	var narrower := 0
	for i in range(0, list.size(), 6):
		var pos := Vector2(list[i], list[i + 1])
		outside_part += int((pos / Vector2(30, 20)).length() > 1.0)
		for k in range(0, i, 6):
			narrower += int(pos.distance_to(Vector2(list[k], list[k + 1])) < 3.0 * lerpf(2.4, 0.7, 0.5) - 0.01)
	_check(list.size() / 6 > 40 and outside_part == 0 and narrower == 0, "Scatter fills it with %d stones, all spaced apart" % (list.size() / 6))
	p = _patch_area(W.ERASER)
	_fill_up(p, d)
	var inside := 0
	for i in range(0, d.objects[0].size(), 6):
		inside += int(Rect2(A, O - A).has_point(Vector2(d.objects[0][i], d.objects[0][i + 1])))
	_check(inside == 0 and d.objects[0].size() < list.size() and not d.objects[0].is_empty() and not d.grass_at(CENTER) and d.foliage[0][d._nearest_point(CENTER)] == 0, "Erasing empties it, outside everything stays")
	p = _patch_area(W.ZONE)
	p.zone = TerrainSpawnZone.new()
	_fill_up(p, d)
	_check(d.zone_at(CENTER) == 1 and d.zone_at(Vector2(10, 0)) == 0, "Spawn-Zone")
	p = _patch_area(W.AREA, false)
	p.area = TerrainArea.new()
	_fill_up(p, d)
	_check(d.area_bits(CENTER) == 1 and d.area_bits(Vector2(7.5, 3.5)) == 0, "Area")


func _check_water() -> void:
	print("Water")
	for angular: bool in [true, false]:
		var d := TerrainData.create_new(64)
		var p := _patch_area(W.LAKE, angular)
		p.depth = 2.0
		_fill_up(p, d)
		var steep := 0.0
		for i in range(-24, 24):
			steep = maxf(steep, absf(d.height_at(Vector2(i * 0.5, -1)) - d.height_at(Vector2(i * 0.5 + 0.5, -1))) / 0.5)
		_check(is_equal_approx(d.water_at(CENTER), -0.2) and absf(d.height_at(CENTER) + 2.2) < 0.35 and d.water_at(Vector2(10, 0)) == TerrainData.NO_WATER and steep < 1.0, "%s lake, %.1f m deep, shore walkable" % ["Square" if angular else "Round", -0.2 - d.height_at(CENTER)])
		p.reverse = true
		_fill_up(p, d, Vector2(-14, -8), Vector2(10, 6))
		_check(d.water_at(CENTER) == TerrainData.NO_WATER, "  Shift fills it in")


func _check_border_cases() -> void:
	print("Edge cases")
	var d := TerrainData.create_new(64)
	var p := _patch_area(W.GROUND)
	_check(_fill_up(p, d, A, A).is_empty() and _fill_up(p, d, A, A + Vector2(5, 0.2)).is_empty() and d.ground_a.count(0) == d.ground_a.size(), "Just clicked or a line without width: nothing happens")
	var stroke := _fill_up(p, d, Vector2(-32, -32), Vector2(32, 32))
	_check(d.ground_at(Vector2(-32, -32)) == B.DIRT and d.ground_at(Vector2(32, 32)) == B.DIRT and stroke.following.region == d.everything(), "The whole map at once")
	_paint(_brush(W.GROUND, 2.0), d, [Vector2.ZERO])
	p.reverse = true
	_fill_up(p, d)
	p.angular = false
	p.radius = 2.0
	p.reverse = false
	_paint(p, d, [Vector2(20, 20), CENTER])
	_check(d.ground_at(CENTER) == B.DIRT and d.ground_at(CENTER + Vector2(4, 0)) == B.MEADOW, "Afterwards the brush paints round and in its own size again")


func _measure() -> void:
	print("Speed on the largest map, 200 x 200 m")
	for w: Array in [["Paint", W.GROUND], ["Raise", W.RAISE], ["Smooth", W.SMOOTH], ["Lake", W.LAKE], ["Scatter", W.SCATTER]]:
		var d := TerrainData.create_new(256)
		var p := _patch_area(w[1])
		p.stamp_height = 1.0
		p.scatter_types = [_type("5_bush")] as Array[TerrainObjectType]
		var start := Time.get_ticks_msec()
		_fill_up(p, d, Vector2(-100, -100), Vector2(100, 100))
		print("  %s: %d ms" % [w[0], Time.get_ticks_msec() - start])
