extends "res://tests/test_terrain.gd"
## Checks rivers and waterfalls on stamped mountains: steps instead of slanted water surfaces, tight banks, redrawing.
## Usage: godot --headless --path . --script res://tests/test_mountain_river.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const BrushShape := preload("res://addons/terrain_editor/terrain_brush_shape.gd")
const EMPTY := TerrainData.NO_WATER


func _run() -> void:
	_check_slope_steepness()
	_check_mountains()
	_check_gap()
	_check_cross_slope()
	_check_line_update()
	_check_shore_ground()
	_check_cloth()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


## Level at the top, then a straight slope from x = -20, level again at the bottom.
func _slope(incline: float, high: float) -> TerrainData:
	var d := TerrainData.create_new(64)
	for i in d.heights.size():
		d.heights[i] = clampf(high - ((i % 129) * 0.5 - 12.0) * incline, 0.0, high)
	return d


func _mountain(name_: String, high: float, rotation := 0.0) -> TerrainData:
	var d := TerrainData.create_new(128)
	var p := _brush(W.RAISE, 50.0)
	p.shape = load(BrushShape.FOLDER + name_ + ".res")
	p.stamp_height = high
	p.shape_rotation = rotation
	p.begin(d, Vector2.ZERO)
	p.dab(Vector2.ZERO)
	p.finish()
	return d


func _course(d: TerrainData, path: Array, radius := 2.5) -> void:
	var p := _brush(W.RIVER, radius)
	var points := TerrainLine.curve(PackedVector2Array(path))
	p.begin(d, points[0])
	p.line(points)
	p.finish()


## Center of each fall and its height.
func _falls(d: TerrainData) -> Array:
	var out := []
	for i in range(0, d.falls.size(), 4):
		var a := Vector2(d.falls[i], d.falls[i + 1])
		var b := Vector2(d.falls[i + 2], d.falls[i + 3])
		var front_side := TerrainData.right_of(a, b)
		out.append([(a + b) * 0.5, d.water_at((a + b) * 0.5 - front_side * 1.0) - d.water_at((a + b) * 0.5 + front_side * 1.0), front_side])
	return out


## Walks the path: { dry, uphill, steep }. "steep" is the largest gradient without a waterfall, measured over 2 m.
func _measure(d: TerrainData, path: PackedVector2Array) -> Dictionary:
	var points := Brush.distribute(path, 0.5)
	var w := PackedFloat32Array()
	var dry := 0
	var falls := _falls(d)
	for p in points:
		if d.water_at(p) > EMPTY:
			w.append(d.water_at(p))
		elif not falls.any(func(f: Array) -> bool: return p.distance_to(f[0]) < 0.5): # Right on the edge there is only the fall.
			dry += 1
	if w[0] < w[-1]:
		w.reverse()
	var uphill := 0.0
	var steep := 0.0
	for i in range(1, w.size()):
		uphill = maxf(uphill, w[i] - w[i - 1])
		if i >= 4:
			var jump := 0.0
			for k in 4:
				jump = maxf(jump, w[i - k - 1] - w[i - k])
			if jump < 0.45:
				steep = maxf(steep, (w[i - 4] - w[i]) / 2.0)
	return { dry = dry, uphill = uphill, steep = steep }


## Places where water hangs in the air above dry ground next to it. Right at the edge of a fall this is normal.
func _leaky(d: TerrainData) -> int:
	var n := d.points()
	var falls := _falls(d)
	var out := 0
	for i in range(n, n * (n - 1)):
		if i % n in [0, n - 1] or d.water[i] <= d.heights[i]:
			continue
		for k: int in [i - 1, i + 1, i - n, i + n]:
			if d.water[k] == EMPTY and d.heights[k] < d.water[i] - 0.05:
				var pos := Vector2(k % n, k / n) * 0.5 - Vector2.ONE * d.size * 0.5
				if not falls.any(func(f: Array) -> bool: return absf((pos - f[0]).dot(f[2])) < 2.0 and pos.distance_to(f[0]) < 6.0):
					out += 1
	return out


func _check_slope_steepness() -> void:
	print("The steepness of the slope decides")
	var highest := 0.0
	for drop: Array in [[0.15, 0, 0], [0.4, 0, 0], [0.7, 2, 4], [1.0, 2, 4], [2.5, 1, 2]]:
		var d := _slope(drop[0], 14.0 if drop[0] > 0.5 else 8.0)
		_course(d, [Vector2(-28, 0), Vector2(28, 0)])
		var f := _falls(d)
		var m := _measure(d, PackedVector2Array([Vector2(-27, 0), Vector2(27, 0)]))
		var lowest: float = f.map(func(x: Array) -> float: return x[1]).min() if f else 0.0
		_check(f.size() >= drop[1] and f.size() <= drop[2] and m.dry == 0 and m.uphill < 0.01 and m.steep < 0.5, "Gradient %.2f: %d falls, the lowest %.1f m, slanted water at most %.2f" % [drop[0], f.size(), lowest, m.steep])
		if f:
			_check(lowest > highest, "The steeper, the higher each single fall")
			highest = lowest
			var narrower := INF
			for k in range(1, f.size()):
				narrower = minf(narrower, f[k][0].distance_to(f[k - 1][0]))
			_check(narrower >= 3.0, "There is room for a pool in between")


func _check_mountains() -> void:
	print("Stamped mountains")
	for name_: String in ["mountain_1", "mountain_3", "peak_2", "massif_1", "massif_4", "hill_2"]:
		var dry := 0
		var uphill := 0.0
		var steep := 0.0
		var leaky := 0
		var falls := 0
		for k in 4:
			var d := _mountain(name_, 30.0, k * 0.7)
			var path := [Vector2(2, 0), Vector2(16, 6 - k * 3), Vector2(30, 4), Vector2(56, -8 + k * 5)]
			_course(d, path, 1.5 + k * 0.5)
			var curve := TerrainLine.curve(PackedVector2Array(path))
			var m := _measure(d, curve.slice(3, curve.size() - 3))
			dry += m.dry
			uphill = maxf(uphill, m.uphill)
			steep = maxf(steep, m.steep)
			leaky += _leaky(d)
			falls += d.falls.size() / 4
		_check(dry == 0 and uphill < 0.01 and falls > 0, "%s: wet throughout four times and never uphill, %d falls (dry %d, uphill %.2f)" % [name_, falls, dry, uphill])
		_check(steep < 0.62, "%s: no slanted slabs of water (%.2f)" % [name_, steep])
		_check(leaky == 0, "%s: no water hangs in the air beside the bank (%d)" % [name_, leaky])


func _check_gap() -> void:
	print("Holes in the ground")
	var d := _slope(0.1, 3.0)
	for i in d.heights.size():
		if absf((i % 129) * 0.5 - 32.0 - 2.0) < 0.8:
			d.heights[i] -= 2.5
	_course(d, [Vector2(-28, 0), Vector2(28, 0)], 2.0)
	_check(d.falls.is_empty() and absf(d.water_at(Vector2(6, 0))) < 0.4, "A narrow ditch does not pull down all the rest (%.2f m)" % d.water_at(Vector2(6, 0)))





func _check_cross_slope() -> void:
	print("River across the slope")
	var d := TerrainData.create_new(64)
	for i in d.heights.size():
		d.heights[i] = clampf(16.0 - (i / 129) * 0.5 * 0.7 + (64.0 - (i % 129) * 0.5) * 0.02, 0.0, 40.0)
	_course(d, [Vector2(-28, 0), Vector2(28, 0)])
	_check(_leaky(d) == 0, "It has a bank on the valley side too")
	var steepest := 0.0
	for x in range(-24, 25):
		for z in range(-22, 22):
			var pos := Vector2(x, z * 0.5)
			if d.water_at(pos) == EMPTY and absf(pos.y) > 3.0:
				steepest = maxf(steepest, absf(d.height_at(pos) - d.height_at(pos + Vector2(0, 0.5))) / 0.5)
	_check(steepest < 1.8, "Embankment and cutting blend into the slope (gradient at most %.2f, the slope has 0.70)" % steepest)
	# On a long slope it falls in flow direction, even if the mountain drops off to the side.
	d = TerrainData.create_new(64)
	for i in d.heights.size():
		d.heights[i] = maxf(34.0 - (i % 129) * 0.5 * 0.7 - (i / 129) * 0.5 * 0.5, 0.0)
	_course(d, [Vector2(-28, -8), Vector2(20, -8)])
	var f := _falls(d)
	_check(f.size() > 2 and f.all(func(x: Array) -> bool: return x[2].x > 0.95), "Falls on a side slope are perpendicular to the river (%d)" % f.size())


func _check_line_update() -> void:
	print("Redrawing and fitting")
	var d := _mountain("mountain_2", 30.0)
	var path := [Vector2(2, 0), Vector2(18, 5), Vector2(56, 2)]
	_course(d, path)
	var first_item := _falls(d)
	_course(d, path)
	var second_item := _falls(d)
	var broad := 0.0
	for k in mini(first_item.size(), second_item.size()):
		broad = maxf(broad, first_item[k][0].distance_to(second_item[k][0]))
	_check(first_item.size() == second_item.size() and first_item.size() > 1 and broad < 1.0, "When redrawn, the falls stay where they are (%d and %d, %.2f m)" % [first_item.size(), second_item.size(), broad])

	# First the river, then the mountain on top: it disappears underneath, "Fit to terrain" brings it back.
	d = TerrainData.create_new(128)
	_course(d, [Vector2(4, 0), Vector2(56, 0)])
	var p := _brush(W.RAISE, 40.0)
	p.shape = load(BrushShape.FOLDER + "mountain_1.res")
	p.stamp_height = 20.0
	p.begin(d, Vector2.ZERO)
	p.dab(Vector2.ZERO)
	p.finish()
	var stretch := PackedVector2Array([Vector2(6, 0), Vector2(54, 0)])
	var previous := d.total()
	var buried: int = _measure(d, stretch).dry
	var e := Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, {}))
	var m := _measure(d, stretch)
	_check(buried > 10 and m.dry == 0 and m.uphill < 0.01 and d.falls.size() >= 4, "A buried river then flows down the mountain (%d points dry, then %d, %d falls)" % [buried, m.dry, d.falls.size() / 4])
	d.write(e.previous)
	_check(d.water == previous.water and d.heights == previous.heights and d.falls == previous.falls, "Undo restores the mountain")


func _check_shore_ground() -> void:
	print("Bank ground")
	var d := _slope(1.2, 16.0)
	_course(d, [Vector2(-28, 0), Vector2(28, 0)])
	_check(d.ground_at(Vector2(-26, 2.5)) == TerrainData.Ground.SAND and d.ground_at(Vector2(-14, 2.5)) == TerrainData.Ground.ROCK, "Sand on the flat bank, rock on the steep slope")


func _check_cloth() -> void:
	print("Transition to the waterfall with slanted water")
	# First rapids, then a cliff.
	var d := TerrainData.create_new(64)
	for i in d.heights.size():
		var x := (i % 129) * 0.5 - 32.0
		d.heights[i] = 12.0 if x < -14 else 12.0 - (x + 14.0) * 0.28 if x < 2 else 0.0
	_course(d, [Vector2(-28, 0), Vector2(28, 0)])
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var f: Dictionary = t._falls.list[0]
	var deepest := INF
	var positions: PackedVector3Array = (t._falls.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for o in positions:
		var pos := Vector2(o.x, o.z)
		if (pos - f.center).dot(f.front_side) < -0.8 and d.water_at(pos) > EMPTY and absf(pos.y) < 1.5:
			deepest = minf(deepest, o.y - d.water_at(pos))
	var gradient := d.water_at(f.center - f.front_side * 2.2) - f.top as float
	_check(t._falls.list.size() == 1 and gradient > 0.4 and deepest > -0.12, "The sheet of water does not dip below the river (%.2f m, the river drops %.2f m there)" % [deepest, gradient])
	t.free()
