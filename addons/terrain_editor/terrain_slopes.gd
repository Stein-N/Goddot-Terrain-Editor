@tool
extends RefCounted
## Finds the slopes of a map: connected areas that show as rock because the ground is steep or
## rock was painted onto it. Each slope consists entirely of one texture.

const Data := preload("terrain_data.gd")
const FRINGE := 5 ## This many points all around still belong to it. There the rock frays into the ground.
const JUMP := 2 ## Across this many points a slope still counts as connected.
const SMALLEST := 12 ## Fewer points are not a slope but a step.
const CLIFF := 1.9 ## From this steepness on just one side, rock shows as well.
const ROCK_FROM := 128 ## This much painted rock, up to 255, counts as a rock surface.

## For each grid point the number of its slope, starting at 1. 0 belongs to none.
var number_ids := PackedInt32Array()
## The slopes, largest first: { spot, points, region, center, deep, high, kind, mixed }. "spot" is a place that
## is certain to lie on it. "kind" is the number of the
## slope texture or -1 for the default, "mixed" means that older maps had several here.
var list: Array[Dictionary] = []

var _n := 0


## "angle" is the steepness in degrees from which rock appears, see TerrainAppearance.rock_from_angle.
func _init(d: TerrainData, angle := 45.0) -> void:
	_n = d.points()
	number_ids.resize(_n * _n)
	var core := steep_items(d.heights, _n, d.everything(), angle)
	for i in core.size():
		if core[i] == 0 and d.ground_a[i * 4 + 2] >= ROCK_FROM:
			core[i] = 1
	var findings: Array[PackedInt32Array] = []
	var already := PackedByteArray()
	already.resize(core.size())
	var start := core.find(1)
	while start >= 0:
		if already[start] == 0:
			var find_result := _collect(core, already, start)
			if find_result.size() >= SMALLEST:
				findings.append(find_result)
		start = core.find(1, start + 1)
	findings.sort_custom(func(a: PackedInt32Array, b: PackedInt32Array) -> bool: return a.size() > b.size())
	for find_result in findings:
		_describe(d, find_result)
	_fringes(findings)


## For each point of the area 1 where the ground is so steep that rock shows there.
static func steep_items(heights: PackedFloat32Array, n: int, r: Rect2i, angle: float) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(r.get_area())
	if angle >= 90.0:
		return out
	# The square of the height differences is compared, which saves a root and a division at every point.
	var center_offset := pow(tan(deg_to_rad(angle - 1.5)) * 2.0 * Data.CELL, 2.0)
	var side_offset := pow(CLIFF * Data.CELL, 2.0)
	var k := 0
	for z in range(r.position.y, r.end.y):
		var top := -n if z > 0 else 0
		var bottom := n if z < n - 1 else 0
		for x in range(r.position.x, r.end.x):
			var i := z * n + x
			var h := heights[i]
			var l := h - heights[i - 1] if x > 0 else 0.0
			var re := heights[i + 1] - h if x < n - 1 else 0.0
			var o := h - heights[i + top]
			var u := heights[i + bottom] - h
			var dx := l + re
			var dz := o + u
			if dx * dx + dz * dz > center_offset or maxf(l * l, re * re) + maxf(o * o, u * u) > side_offset:
				out[k] = 1
			k += 1
	return out


## Number of the slope at a place in "list", or -1.
func at(pos: Vector2) -> int:
	var half := (_n - 1) * Data.CELL * 0.5
	if absf(pos.x) > half or absf(pos.y) > half:
		return -1
	var p := Vector2i(((pos + Vector2.ONE * half) / Data.CELL).round())
	return number_ids[p.y * _n + p.x] - 1


## Gives an entire slope one texture, -1 is the default. Returns { previous, following, region, layers_mask }, or {} if it
## already has it.
func assign(d: TerrainData, index: int, kind: int) -> Dictionary:
	if index < 0 or index >= list.size() or d.points() != _n:
		return {}
	var region: Rect2i = (list[index].region as Rect2i).grow(FRINGE).intersection(d.everything())
	var previous := d.read(region, Data.Layer.GROUND)
	d.ensure_slope_kinds()
	var modified := false
	for z in range(region.position.y, region.end.y):
		for i in range(z * _n + region.position.x, z * _n + region.end.x):
			if number_ids[i] == index + 1 and d.slope_kind[i] != kind + 1:
				d.slope_kind[i] = kind + 1
				modified = true
	if not modified:
		return {}
	list[index].kind = kind
	list[index].mixed = false
	d.modified = true
	return { previous = previous, following = d.read(region, Data.Layer.GROUND), region = region, layers_mask = Data.Layer.GROUND }


## The outline of a slope as an image for the map: 1 on the edge, otherwise 0. Inside, its texture stays visible.
func outline(index: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(number_ids.size())
	if index < 0 or index >= list.size():
		return out
	var r: Rect2i = (list[index].region as Rect2i).grow(FRINGE).intersection(Rect2i(0, 0, _n, _n))
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := z * _n + x
			if number_ids[i] != index + 1:
				continue
			if x == 0 or z == 0 or x == _n - 1 or z == _n - 1 or number_ids[i - 1] != index + 1 or number_ids[i + 1] != index + 1 or number_ids[i - _n] != index + 1 or number_ids[i + _n] != index + 1:
				out[i] = 1
	return out


## Where on the map it lies, e.g. "Northeast". North is -Z.
func vicinity(index: int) -> String:
	var way: Vector2 = list[index].center / ((_n - 1) * Data.CELL)
	var out := "North" if way.y < -0.15 else ("South" if way.y > 0.15 else "")
	if absf(way.x) > 0.15:
		var side := "East" if way.x > 0.0 else "West"
		out = out.trim_suffix("en") + side.to_lower() if out else side
	return out if out else "Center"


func _collect(core: PackedByteArray, already: PackedByteArray, start: int) -> PackedInt32Array:
	var find_result := PackedInt32Array([start])
	already[start] = 1
	var k := 0
	while k < find_result.size():
		var i := find_result[k]
		k += 1
		var x := i % _n
		var z := i / _n
		for nz in range(maxi(z - JUMP, 0), mini(z + JUMP, _n - 1) + 1):
			for j in range(nz * _n + maxi(x - JUMP, 0), nz * _n + mini(x + JUMP, _n - 1) + 1):
				if already[j] == 0 and core[j]:
					already[j] = 1
					find_result.append(j)
	return find_result


func _describe(d: TerrainData, find_result: PackedInt32Array) -> void:
	var r := Rect2i(find_result[0] % _n, find_result[0] / _n, 1, 1)
	var deep := INF
	var high := -INF
	var sum_total := Vector2.ZERO
	var amount := {}
	for i in find_result:
		var p := Vector2i(i % _n, i / _n)
		r = r.expand(p).expand(p + Vector2i.ONE)
		sum_total += Vector2(p)
		deep = minf(deep, d.heights[i])
		high = maxf(high, d.heights[i])
		var kind := d.slope_kind[i] if d.slope_kind else 0
		amount[kind] = amount.get(kind, 0) + 1
	var most_frequent := 0
	for kind: int in amount:
		if amount[kind] > amount.get(most_frequent, 0):
			most_frequent = kind
	var center := sum_total / find_result.size() * Data.CELL - Vector2.ONE * (_n - 1) * Data.CELL * 0.5
	var spot := Vector2(find_result[find_result.size() / 2] % _n, find_result[find_result.size() / 2] / _n) * Data.CELL - Vector2.ONE * (_n - 1) * Data.CELL * 0.5
	list.append({ spot = spot, points = find_result.size(), region = r, center = center, deep = deep, high = high, kind = most_frequent - 1, mixed = amount.size() > 1 })


## Assigns the numbers and lets each slope grow by the fringe. Where two meet, each gets the points closer to it.
func _fringes(findings: Array[PackedInt32Array]) -> void:
	var edge := PackedInt32Array()
	for index in findings.size():
		for i in findings[index]:
			number_ids[i] = index + 1
		edge.append_array(findings[index])
	for ring in FRINGE:
		var create_new := PackedInt32Array()
		for i in edge:
			var x := i % _n
			var index := number_ids[i]
			for j: int in [i - 1 if x > 0 else -1, i + 1 if x < _n - 1 else -1, i - _n, i + _n]:
				if j >= 0 and j < number_ids.size() and number_ids[j] == 0:
					number_ids[j] = index
					create_new.append(j)
		edge = create_new
