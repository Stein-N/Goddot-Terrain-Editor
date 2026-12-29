extends RefCounted
## Works out for the "Smooth shore" brush where the shoreline would run smoothly.
##
## Water counts as 1, land as -1. Averaged over the surroundings, zero lies where corners and notches have become round; on
## straight shores it stays where it was. The mean also yields the distance to this line.
## Everything refers to the map at the start of the stroke, so passing over it several times changes nothing more.

const Data := preload("terrain_data.gd")
const MAX_COUNT := 2.5 ## How far the averaging reaches with large brushes, in meters (one standard deviation).
const TILE := 32
const STEP_HEIGHT := 0.7 ## Bodies of water with a larger height difference do not belong together.
const SHORE := 0.2 ## As in the brush: this is how high the shore lies above the water level.

var _n := 0
var _h: PackedFloat32Array
var _w: PackedFloat32Array
var _soft := 1.0
var _spacings := {} ## Tile -> distance to the shore per point, positive in the water.
var _targets := {}
var _cores := {} ## Width in centimeters -> [steps x, steps z, weights], from the inside out.


func _init(data: TerrainData, heights: PackedFloat32Array, water: PackedFloat32Array, radius: float) -> void:
	_n = data.points()
	_h = heights
	_w = water
	_soft = clampf(radius * 0.4, 0.6, MAX_COUNT)


## For a point { old, create_new, mirror, source }: distance to the previous and to the smooth shore in meters (positive in the water),
## height of the water there and the number of the nearest wet point. Empty if there is no shore nearby.
func target(i: int) -> Dictionary:
	if not _targets.has(i):
		_targets[i] = _compute(i)
	return _targets[i]


func _compute(i: int) -> Dictionary:
	var coarse := _spacing(i % _n, i / _n)
	if absf(coarse) > _soft * 2.5:
		return {}
	# Average narrow streams over a shorter range, otherwise they dry up.
	var range_m := minf(_soft, maxf(_half_width(i, coarse) * 0.8, 0.4))
	var create_new := _average_out(i, range_m)
	if create_new.is_empty():
		return {}
	# Farther from the shore, less precision is enough. Nothing should shift there any more either.
	var old_range := maxf(0.4, absf(coarse) * 0.55)
	var old := _average_out(i, old_range) if old_range < range_m else create_new
	return { old = old.way if old else coarse, create_new = create_new.way, mirror = create_new.mirror, source = create_new.source }


## Half the width of the body of water at this spot. In the water it moves step by step to the middle for this. On land, the
## widest water nearby counts.
func _half_width(i: int, coarse: float) -> float:
	var x := i % _n
	var z := i / _n
	if coarse <= 0.0:
		var out := 0.0
		for ring: float in [0.6, 1.2]:
			for k in 8:
				var dist := Vector2.from_angle(k * TAU / 8.0) * ring * _soft / Data.CELL
				out = maxf(out, _spacing(x + roundi(dist.x), z + roundi(dist.y)))
		return out
	while coarse * 0.8 < _soft:
		var best_item := Vector2i.ZERO
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var over_there := _spacing(x + dx, z + dz)
				if over_there > coarse + 0.01:
					coarse = over_there
					best_item = Vector2i(dx, dz)
		if best_item == Vector2i.ZERO:
			break
		x = clampi(x + best_item.x, 0, _n - 1)
		z = clampi(z + best_item.y, 0, _n - 1)
	return coarse


## Averages around a point and derives the distance to the shore from it.
func _average_out(i: int, range_m: float) -> Dictionary:
	var core := _core(range_m)
	var xe: PackedInt32Array = core[0]
	var ze: PackedInt32Array = core[1]
	var weights: PackedFloat32Array = core[2]
	var x := i % _n
	var z := i / _n
	var sum_total := 0.0
	var total := 0.0
	var mirror := 0.0
	var wet := 0.0
	var source := -1
	for k in xe.size():
		# At the map edge it continues the way it looks there.
		var pos := clampi(z + ze[k], 0, _n - 1) * _n + clampi(x + xe[k], 0, _n - 1)
		var g := weights[k]
		total += g
		var w := _w[pos]
		if w > _h[pos] - SHORE and w > Data.NO_WATER:
			if source < 0:
				source = pos
			if absf(w - _w[source]) < STEP_HEIGHT + range_m * 0.5:
				sum_total += g * minf((w - _h[pos]) / SHORE, 1.0)
				mirror += w * g
				wet += g
				continue
		sum_total -= g
	if source < 0:
		return {}
	# The embankment itself also blurs the shore a little.
	return { way = _reversal(sum_total / total) * sqrt(2.0 * (range_m * range_m + 0.027)), mirror = mirror / wet, source = source }


## Inverse of the error function, after Winitzki.
static func _reversal(u: float) -> float:
	u = clampf(u, -0.999, 0.999)
	var l := log(1.0 - u * u)
	var a := 4.3307 + l * 0.5
	return signf(u) * sqrt(sqrt(a * a - l / 0.147) - a)


func _core(range_m: float) -> Array:
	var key := roundi(range_m * 100.0)
	if not _cores.has(key):
		var list := []
		var r := ceili(range_m * 2.5 / Data.CELL)
		for z in range(-r, r + 1):
			for x in range(-r, r + 1):
				var q := (x * x + z * z) * Data.CELL * Data.CELL
				if q <= r * r * Data.CELL * Data.CELL:
					list.append([q, x, z])
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var core := [PackedInt32Array(), PackedInt32Array(), PackedFloat32Array()]
		for e: Array in list:
			core[0].append(e[1])
			core[1].append(e[2])
			core[2].append(exp(-e[0] / (2.0 * range_m * range_m)))
		_cores[key] = core
	return _cores[key]


func _spacing(x: int, z: int) -> float:
	x = clampi(x, 0, _n - 1)
	z = clampi(z, 0, _n - 1)
	var tile := Vector2i(x / TILE, z / TILE)
	if not _spacings.has(tile):
		_spacings[tile] = _measure_tile(tile)
	return _spacings[tile][(z % TILE) * TILE + x % TILE]


## Approximate distance to the shore, positive in the water.
func _measure_tile(tile: Vector2i) -> PackedFloat32Array:
	const STRAIGHT := Data.CELL
	const SLANTED := Data.CELL * 1.4142
	var edge := ceili(MAX_COUNT * 2.5 / Data.CELL) + 1
	var b := TILE + 2 * edge
	var corner := tile * TILE - Vector2i.ONE * edge
	var wet := PackedByteArray()
	for z in b:
		for x in b:
			var i := clampi(corner.y + z, 0, _n - 1) * _n + clampi(corner.x + x, 0, _n - 1)
			wet.append(int(_w[i] > _h[i]))
	var way := PackedFloat32Array()
	if wet.count(wet[0]) == wet.size(): # No shore far and wide.
		way.resize(TILE * TILE)
		way.fill(1000.0 if wet[0] else -1000.0)
		return way
	way.resize(b * b)
	way.fill(1000.0)
	# Back and forth across the grid. Between a wet and a dry point, the shore lies in the middle.
	for direction: int in [1, -1]:
		for k_ in b * b:
			var k := k_ if direction == 1 else b * b - 1 - k_
			var x := k % b
			var z := k / b
			for step_size: Vector3 in [Vector3(-1, 0, STRAIGHT), Vector3(0, -1, STRAIGHT), Vector3(-1, -1, SLANTED), Vector3(1, -1, SLANTED)]:
				var nx := x + int(step_size.x) * direction
				var nz := z + int(step_size.y) * direction
				if nx < 0 or nz < 0 or nx >= b or nz >= b:
					continue
				var m := nz * b + nx
				if wet[m] != wet[k]:
					way[k] = minf(way[k], step_size.z * 0.5)
					way[m] = minf(way[m], step_size.z * 0.5)
				else:
					way[k] = minf(way[k], way[m] + step_size.z)
	var out := PackedFloat32Array()
	for z in TILE:
		for x in TILE:
			var k := (z + edge) * b + x + edge
			out.append(way[k] if wet[k] else -way[k])
	return out
