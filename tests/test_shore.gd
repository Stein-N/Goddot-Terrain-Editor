extends "res://tests/test_terrain.gd"
## Checks the "Smooth shore" brush.
## Usage: godot --headless --path . --script res://tests/test_shore.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const EMPTY := TerrainData.NO_WATER
const FIELDS: Array[StringName] = [&"heights", &"ground_a", &"ground_b", &"water", &"water_kind", &"current_x", &"current_z", &"falls"]


func _run() -> void:
	_check_mouth()
	_check_straight()
	_check_brook()
	_check_lines()
	_check_special_cases()
	_check_foreign_shores()
	_measure()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


## A lake made of three circles, with a river flowing into it from above.
func _lake(with_river := true) -> TerrainData:
	var d := TerrainData.create_new(64)
	for pos: Vector2 in [Vector2(0, 8), Vector2(-9, 13), Vector2(10, 14)]:
		var p := _brush(W.LAKE, 6.0)
		p.begin(d, Vector2(0, 8))
		p.dab(pos)
		p.finish()
	d.ensure_current()
	if with_river:
		_drag(_brush(W.RIVER, 2.5), d, Vector2(1, -20), Vector2(0, 5))
	return d


func _copy(d: TerrainData) -> TerrainData:
	return Lines._copy(d)


func _differs(a: TerrainData, b: TerrainData) -> String:
	for what in FIELDS:
		if a.get(what) != b.get(what):
			return what
	return ""


## Moves the brush along a path.
func _smooth(d: TerrainData, positions: Array, radius := 4.0, strength := 1.0) -> Dictionary:
	var p := _brush(W.SHORE, radius)
	p.strength = strength
	p.begin(d, positions[0])
	p.dab(positions[0])
	for k in range(1, positions.size()):
		for i in range(1, 9):
			p.dab((positions[k - 1] as Vector2).lerp(positions[k], i / 8.0))
	return p.finish()


## How pointed the shore near a position is at most: 0 is straight, 0.5 a needle.
func _pointed(d: TerrainData, center: Vector2, broad := 3.0) -> float:
	var out := 0.0
	for z in range(-20, 21):
		for x in range(-20, 21):
			var p := center + Vector2(x, z) * broad / 20.0
			var wet := d.water_at(p) > EMPTY
			if wet == (d.water_at(p + Vector2(0.15, 0)) > EMPTY) and wet == (d.water_at(p + Vector2(0, 0.15)) > EMPTY):
				continue
			var amount := 0
			for i in 60:
				amount += int(d.water_at(p + Vector2.from_angle(i * TAU / 60.0) * 1.6) > EMPTY)
			out = maxf(out, absf(amount / 60.0 - 0.5))
	return out


## Points where water ends without a shore, that is, hangs in the air.
func _leaks(d: TerrainData) -> int:
	var out := 0
	var n := d.points()
	for z in range(1, n - 1):
		for x in range(1, n - 1):
			var i := z * n + x
			if d.water[i] > d.heights[i]:
				for k: int in [i - 1, i + 1, i - n, i + n]:
					out += int(d.water[k] == EMPTY and d.heights[k] < d.water[i] - 0.01)
	return out


const MOUTH := [Vector2(-7, 8), Vector2(-3, 2), Vector2(3, 2), Vector2(6, 8)]


func _check_mouth() -> void:
	print("Mouth and points")
	var d := _lake()
	var rock := 0
	for i in 400:
		var pos := Vector2(i % 20 - 10, i / 20) * 0.8
		rock += int(d.water_at(pos) > EMPTY and d.ground_at(pos) != B.SAND)
	_check(rock == 0, "The lake bed at the mouth stays sand (%d points of rock)" % rock)
	var previous := _copy(d)
	var tip := Vector2(-6.0, 7.8)
	var stroke := _smooth(d, MOUTH)
	_check(_pointed(previous, tip) > 0.22 and _pointed(d, tip) < _pointed(previous, tip) - 0.08, "The spit of land between two circles becomes blunt (%.2f to %.2f)" % [_pointed(previous, tip), _pointed(d, tip)])
	var corner := Vector2(-2.6, 2.4)
	_check(_pointed(d, corner) < _pointed(previous, corner) - 0.03, "So does the corner at the mouth (%.2f to %.2f)" % [_pointed(previous, corner), _pointed(d, corner)])
	_check(_leaks(d) == 0, "No water hangs in the air anywhere")
	var steep := 0.0
	var n := d.points()
	for i in range(n, d.heights.size() - n):
		if d.heights[i] != previous.heights[i] and i % n < n - 1:
			steep = maxf(steep, maxf(absf(d.heights[i] - d.heights[i + 1]), absf(d.heights[i] - d.heights[i + n])) / 0.5)
	_check(steep < 1.0, "You can get out of the water everywhere (gradient %.2f)" % steep)
	var create_new := 0
	var without_sand := 0
	for i in d.water.size():
		if d.water[i] > d.heights[i] and previous.water[i] == EMPTY:
			create_new += 1
			without_sand += int(d.ground_at(Vector2(i % n, i / n) * 0.5 - Vector2.ONE * 32.0) != B.SAND)
	_check(create_new > 3 and without_sand == 0, "Where water is added there is sand (%d points)" % create_new)
	var following := _copy(d)
	d.write(stroke.previous)
	_check(_differs(d, previous) == "", "Undo %s" % _differs(d, previous))
	d.write(stroke.following)
	_check(_differs(d, following) == "", "Redo %s" % _differs(d, following))
	var weak := _copy(previous)
	_smooth(weak, MOUTH, 4.0, 0.4)
	_check(_pointed(weak, tip) > _pointed(d, tip) + 0.02, "With less strength it stays more angular (%.2f)" % _pointed(weak, tip))
	_smooth(d, MOUTH)
	_check(_pointed(d, tip) <= _pointed(following, tip) + 0.01 and _leaks(d) == 0, "Going over it once more does not make it more angular again (%.2f)" % _pointed(d, tip))


func _check_straight() -> void:
	print("Straight shores")
	for until: Vector2 in [Vector2(20, 0), Vector2(18, 7), Vector2(15, 15)]:
		var d := TerrainData.create_new(64)
		_drag(_brush(W.RIVER, 2.5), d, -until, until)
		var previous := _copy(d)
		for i in 3:
			_smooth(d, [-until * 0.6, until * 0.6])
		var broad := 0.0
		var crosswise := until.normalized().orthogonal()
		for i in range(-20, 21):
			for side: float in [-1.0, 1.0]:
				broad = maxf(broad, absf(_shore_at(d, until * i / 40.0, crosswise * side) - _shore_at(previous, until * i / 40.0, crosswise * side)))
		_check(broad < 0.15, "Still in the old place after three strokes (at most %.2f m)" % broad)


func _shore_at(d: TerrainData, of: Vector2, direction: Vector2) -> float:
	var way := 0.0
	while way < 8.0 and d.water_at(of + direction * way) > EMPTY:
		way += 0.02
	return way


func _check_brook() -> void:
	print("Narrow stream")
	var d := _lake(false)
	_drag(_brush(W.RIVER, 1.0), d, Vector2(0, -20), Vector2(0, 5))
	var previous := _copy(d)
	for i in 4:
		_smooth(d, [Vector2(0, -15), Vector2(0, 6)], 6.0)
	var slim := INF
	for i in range(-28, 2):
		var pos := Vector2(0, i * 0.5)
		var now := _shore_at(d, pos, Vector2.LEFT) + _shore_at(d, pos, Vector2.RIGHT)
		slim = minf(slim, now / (_shore_at(previous, pos, Vector2.LEFT) + _shore_at(previous, pos, Vector2.RIGHT)))
	_check(slim > 0.6, "Does not dry out even after four strokes with a large brush (still %.0f %% wide)" % (slim * 100.0))


func _check_lines() -> void:
	print("Editing the line afterwards")
	var d := _lake()
	_smooth(d, MOUTH)
	_check(d.lines.size() == 1 and Lines.alive(d, d.lines[0]), "The river stays a line")
	var smoothed := _copy(d)
	var e := Lines.change(d, 0, null)
	var n := d.points()
	var without := _lake(false)
	var puddles := 0
	for i in d.water.size():
		var pos := Vector2(i % n, i / n) * 0.5 - Vector2.ONE * 32.0
		puddles += int(pos.y < 1.0 and d.water[i] > d.heights[i])
	_check(puddles == 0 and _leaks(d) == 0, "When deleted it leaves no puddles at the bank (%d)" % puddles)
	var dist := 0.0
	for i in d.heights.size():
		if (i / n) * 0.5 - 32.0 < 3.0:
			dist = maxf(dist, absf(d.heights[i] - without.heights[i]))
	_check(dist < 0.01, "and no hollow (%.3f m)" % dist)
	d.write(e.previous)
	_check(_differs(d, smoothed) == "", "Undo brings back the smoothed river %s" % _differs(d, smoothed))
	Lines.change(d, 0, Lines.modified(d.lines[0], PackedVector2Array([Vector2(-14, -20), Vector2(-9, 10)]), {}))
	_check(_leaks(d) == 0 and d.water_at(Vector2(1, -8)) == EMPTY and d.water_at(Vector2(-11.5, -5)) > EMPTY, "When moved it takes everything along")


func _check_special_cases() -> void:
	print("Special cases")
	var d := TerrainData.create_new(64)
	_check(_smooth(d, [Vector2.ZERO, Vector2(5, 0)]).is_empty() and d.water.is_empty(), "Without water nothing happens")
	d = _lake()
	_check(_smooth(d, [Vector2(-20, -20), Vector2(-15, -20)]).is_empty(), "Nor far away from the shore")
	# At the waterfall everything stays as it is.
	d = TerrainData.create_new(64)
	var p := _brush(W.PLATEAU, 9.0)
	p.angular = true
	p.step_height = 5.0
	_paint(p, d, [Vector2(-15, 0)])
	_drag(_brush(W.RIVER, 2.0), d, Vector2(-20, 0), Vector2(20, 0))
	var previous := _copy(d)
	_smooth(d, [Vector2(-14, 0), Vector2(6, 0)])
	var broad := 0.0
	for i in d.heights.size():
		if absf((i % 129) * 0.5 - 32.0 + 6.0) < 1.5:
			broad = maxf(broad, absf(d.heights[i] - previous.heights[i]))
	_check(broad < 0.01 and d.falls == previous.falls and _leaks(d) == _leaks(previous), "A waterfall stays untouched (%.3f m)" % broad)
	# A lake at the map edge continues openly there.
	d = TerrainData.create_new(64)
	_paint(_brush(W.LAKE, 6.0), d, [Vector2(32, 0)])
	_paint(_brush(W.LAKE, 6.0), d, [Vector2(32, 0), Vector2(32, 9)])
	_smooth(d, [Vector2(27, -4), Vector2(27, 13)])
	var edge := 0
	for z in range(-6, 28):
		edge += int(d.water[(z + 64) * 129 + 128] == EMPTY)
	_check(edge == 0, "At the map edge the lake stays open (%d dry)" % edge)


## A new lake makes only its own shore walkable.
func _check_foreign_shores() -> void:
	print("Other shores")
	for spacing: float in [30.0, 14.0]:
		var d := TerrainData.create_new(128)
		var steep := _brush(W.LAKE, 6.0)
		steep.shore_walkable = false
		steep.depth = 4.0
		_paint(steep, d, [Vector2(-20, 0)])
		var previous := d.heights.duplicate()
		var lake := _brush(W.LAKE, 5.0)
		_paint(lake, d, [Vector2(-20 + spacing, 0), Vector2(-14 + spacing, 0)])
		var n := d.points()
		var foreign := 0
		for i in previous.size():
			foreign += int((i % n) * 0.5 - 64.0 < -26.0 + spacing and i % n < 104 and previous[i] != d.heights[i])
		_check(foreign == 0, "A steep lake %.0f m away stays as it is (%d points different)" % [spacing, foreign])
		_check(lake.region.size.x < 60, "Only its own area is taken back (%s)" % lake.region.size)
	# When a new shore gets closer, the old bed next to it must become flatter too.
	var d := TerrainData.create_new(64)
	var big := _brush(W.LAKE, 12.0)
	big.depth = 3.0
	_paint(big, d, [Vector2.ZERO])
	var way := _brush(W.LAKE, 4.0)
	way.reverse = true
	_paint(way, d, [Vector2(4, 0)])
	var n := d.points()
	var broad := 0.0
	for z in range(1, n - 1):
		for x in range(1, n - 1):
			var i := z * n + x
			if d.water[i] != EMPTY:
				for j: int in [1, n]:
					if d.water[i + j] != EMPTY:
						broad = maxf(broad, absf(d.heights[i] - d.heights[i + j]) / 0.5)
	_check(broad < 0.75, "Where land is added to the lake it stays walkable (gradient %.2f)" % broad)


func _measure() -> void:
	print("Speed (256 m)")
	var d := TerrainData.create_new(256)
	for i in 6:
		_paint(_brush(W.LAKE, 12.0), d, [Vector2(-50 + i * 20, 0)])
	for radius: float in [4.0, 20.0]:
		var p := _brush(W.SHORE, radius)
		var a := Time.get_ticks_usec()
		p.begin(d, Vector2(-60, 12))
		var b := Time.get_ticks_usec()
		var longest_item := 0
		for i in 100:
			var c := Time.get_ticks_usec()
			p.dab(Vector2(-60 + i, 11))
			longest_item = maxi(longest_item, Time.get_ticks_usec() - c)
		var c := Time.get_ticks_usec()
		p.finish()
		print("  %.0f m wide: start %.0f ms, dab %.1f ms (longest %.0f), finish %.0f ms" % [radius * 2.0, (b - a) / 1000.0, (c - b) / 100000.0, longest_item / 1000.0, (Time.get_ticks_usec() - c) / 1000.0])
