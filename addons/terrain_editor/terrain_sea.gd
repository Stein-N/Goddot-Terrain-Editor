extends RefCounted
## Everything the waves on the sea need: how far each point is from the shore and how far the water may run up
## the beach. The waves themselves exist twice, here for floating things and in shader/sea.gdshaderinc for the picture.

const Data := preload("terrain_data.gd")
const BROAD := 24 ## Further out the waves no longer follow the shore, in meters.
const RUNOUT := 6.0 ## The furthest that water runs across the beach, see sea.gdshaderinc.
const MOUTH := 12.0 ## Towards rivers and lakes the waves fade out over this many meters.
const LAND := -1.0
const PEAK := 1.2 ## The water runs up the shore by this many times the wave height.

var land_path := PackedFloat32Array() ## For each grid point the distance to the waterline where the water gets to, otherwise LAND.
var land_ridge := PackedFloat32Array() ## The highest ground along this path. Nothing lower lies dry behind it.
var land_mirror := PackedFloat32Array() ## Water level of the sea it comes from.
var land_force := PackedFloat32Array()

var _water := PackedFloat32Array() ## As it was when measured.
var _kind := PackedByteArray() ## Likewise.
var _n := 0
var _half := 0.0
var _m := 0 ## Points per side of the coarse grid, one point per meter.
var _edge := 0 ## How much of it lies on the neighboring maps.
var _spacing := PackedFloat32Array()
var _force := PackedFloat32Array()
var _has_mouth := false ## Otherwise _force is 1 everywhere.

var _step_size := 0 ## How far the measurement has come, see further().
var _source := {} ## What is being measured from: { d, high, next_door, neighbors }. Empty when everything is done.
var _river := PackedFloat32Array() ## Distance to rivers and lakes, only during the measurement.
var _shore := PackedInt32Array() ## The points at the shore, likewise.
var _amount := Vector2i.ZERO ## How many points are sea and how many are other water.


## Null if there is no sea on the map. "next_door" returns (ground, water level, kind) for a place next to the map, empty
## without neighbors. If they lie exactly on the grid, "neighbors" is much faster, each { data, dist }: "dist" is their corner in
## meters from our own. "high" is how far above the water level waves rise.
static func search(d: TerrainData, high: float, next_door := Callable(), neighbors: Array[Dictionary] = []) -> RefCounted:
	var out := begin(d, high, next_door, neighbors)
	while out and out.further():
		pass
	return out if out and out.is_sea() else null


## Like search(), but only the beginning. Then call further() until it returns false, and check with is_sea() whether there
## is any at all. This spreads the measurement over several frames. "d" must not change in the meantime.
static func begin(d: TerrainData, high: float, next_door := Callable(), neighbors: Array[Dictionary] = []) -> RefCounted:
	if d.water.is_empty() or high <= 0.0 or d.water_kind.count(Data.WaterKind.SEA) == 0:
		return null
	var out: RefCounted = load("res://addons/terrain_editor/terrain_sea.gd").new()
	out._n = d.points()
	out._water = d.water.duplicate() # Otherwise it would point to the map and change along with it.
	out._kind = d.water_kind.duplicate()
	out._half = d.size * 0.5
	out._source = { d = d, high = high, next_door = next_door, neighbors = neighbors }
	return out


## The next step of the measurement. Returns whether there is still something to do.
func further() -> bool:
	if _source.is_empty():
		return false
	match _step_size:
		0: _read_maps(_source.d, _source.next_door, _source.neighbors)
		1: _width_of(_spacing, BROAD)
		2: _smooth()
		3: _measure_mouth()
		4: _search_shore(_source.d)
		5: _follow_beach(_source.d, _source.high)
	_step_size += 1
	if _step_size > 5 or not is_sea():
		_source = {}
		_river.clear()
		_shore.clear()
	return not _source.is_empty()


func is_sea() -> bool:
	return _amount.x > 0


#region Fields

## Where there is land, where sea and where other water.
func _read_maps(d: TerrainData, next_door: Callable, neighbors: Array[Dictionary]) -> void:
	_edge = BROAD if next_door.is_valid() or neighbors else 0
	_m = d.size + 1 + _edge * 2
	var river := PackedFloat32Array()
	_spacing.resize(_m * _m)
	_spacing.fill(INF)
	river.resize(_m * _m)
	river.fill(INF)
	var h := d.heights
	var w := d.water
	var kinds := d.water_kind
	var amount := _read_neighbors(d.size, neighbors, river)
	var sea := amount.x
	var other_item := amount.y
	for z in _m:
		var text_row := z - _edge
		var inside := text_row >= 0 and text_row <= d.size
		var of := text_row * 2 * _n
		var dry := inside and w.slice(of, of + _n).count(Data.NO_WATER) == _n
		for x in _m:
			var column := x - _edge
			var ground: float
			var mirror: float
			var kind: int
			if inside and column >= 0 and column <= d.size:
				if dry:
					_spacing[z * _m + x] = 0.0
					continue
				var i := of + column * 2
				ground = h[i]
				mirror = w[i]
				kind = kinds[i]
			elif neighbors:
				continue
			else:
				var over_there: Vector3 = next_door.call(Vector2(column - _half, text_row - _half))
				if over_there.z < 0.0:
					continue # The world ends here, that is not a shore.
				ground = over_there.x
				mirror = over_there.y
				kind = int(over_there.z)
			if mirror <= ground:
				_spacing[z * _m + x] = 0.0
			elif kind == Data.WaterKind.SEA:
				sea += 1
			else:
				river[z * _m + x] = 0.0
				other_item += 1
	_amount = Vector2i(sea, other_item)
	_river = river


## Towards rivers and lakes the waves fade out.
func _measure_mouth() -> void:
	var river := _river
	_force.resize(_m * _m)
	_force.fill(1.0)
	_has_mouth = _amount.y > 0
	if _has_mouth:
		_width_of(river, MOUTH)
		for i in river.size():
			if river[i] < MOUTH:
				_force[i] = smoothstep(1.5, MOUTH, river[i])


## Fills in the strip on the neighboring maps, row by row instead of point by point. Returns how many points there are sea
## and how many are other water.
func _read_neighbors(size: int, neighbors: Array[Dictionary], river: PackedFloat32Array) -> Vector2i:
	var amount := Vector2i.ZERO
	var finished := PackedByteArray() # Where two touch, the first one counts.
	if neighbors:
		finished.resize(_m * _m)
	for nb in neighbors:
		var d: TerrainData = nb.data
		var n := d.points()
		var h := d.heights
		var w := d.water
		var kinds := d.water_kind
		var dist: Vector2i = nb.dist + Vector2i.ONE * _edge
		for z in range(maxi(dist.y, 0), mini(dist.y + d.size, _m - 1) + 1):
			var inside := z >= _edge and z <= _edge + size
			var of := (z - dist.y) * 2 * n
			var dry := w.is_empty() or w.slice(of, of + n).count(Data.NO_WATER) == n
			for x in range(maxi(dist.x, 0), mini(dist.x + d.size, _m - 1) + 1):
				if inside and x >= _edge and x <= _edge + size:
					continue
				var k := z * _m + x
				if finished[k]:
					continue
				finished[k] = 1
				var i := of + (x - dist.x) * 2
				if dry or w[i] <= h[i]:
					_spacing[k] = 0.0
				elif kinds and kinds[i] == Data.WaterKind.SEA:
					amount.x += 1
				else:
					river[k] = 0.0
					amount.y += 1
	return amount


## Does it have to be measured again after a change in this area? Only where the sea is close. It is not affected by hills inland
## or by lakes and rivers further away.
func concerns(d: TerrainData, region: Rect2i) -> bool:
	if _water.size() != d.water.size():
		return true
	var broad := region.grow(roundi(MOUTH / Data.CELL) + 2).intersection(d.everything())
	# At the edge the sea next door counts too, which cannot be seen from here.
	var near := _edge > 0 and not d.everything().encloses(region.grow(roundi(BROAD / Data.CELL) + 2))
	for z in range(broad.position.y, broad.end.y):
		var of := z * _n + broad.position.x
		var until := z * _n + broad.end.x
		if _kind.slice(of, until).count(Data.WaterKind.SEA) or d.water_kind.slice(of, until).count(Data.WaterKind.SEA):
			near = true
			break
	if not near:
		return false
	for z in range(region.position.y, region.end.y):
		var of := z * _n + region.position.x
		var until := z * _n + region.end.x
		for field: PackedFloat32Array in [_water, d.water]:
			var piece := field.slice(of, until)
			if piece.count(Data.NO_WATER) < piece.size():
				return true
		var beach := land_path.slice(of, until)
		if beach.count(LAND) < beach.size():
			return true
	return false


## Fills in the distance from all points with 0, at most "broad".
func _width_of(field: PackedFloat32Array, broad: float) -> void:
	const SLANTED := 1.4142
	for z in _m:
		for x in _m:
			var i := z * _m + x
			var a := field[i]
			if a == 0.0:
				continue
			if x > 0: a = minf(a, field[i - 1] + 1.0)
			if z > 0:
				a = minf(a, field[i - _m] + 1.0)
				if x > 0: a = minf(a, field[i - _m - 1] + SLANTED)
				if x < _m - 1: a = minf(a, field[i - _m + 1] + SLANTED)
			field[i] = a
	for z in range(_m - 1, -1, -1):
		for x in range(_m - 1, -1, -1):
			var i := z * _m + x
			var a := field[i]
			if a == 0.0:
				continue
			if x < _m - 1: a = minf(a, field[i + 1] + 1.0)
			if z < _m - 1:
				a = minf(a, field[i + _m] + 1.0)
				if x < _m - 1: a = minf(a, field[i + _m + 1] + SLANTED)
				if x > 0: a = minf(a, field[i + _m - 1] + SLANTED)
			field[i] = minf(a, broad)


## Rounds off the corners left by measuring in eight directions. The first point in the water lies half a meter from the
## shore on average.
func _smooth() -> void:
	var old := _spacing.duplicate()
	for z in range(1, _m - 1):
		for x in range(1, _m - 1):
			var i := z * _m + x
			if old[i] > 0.0 and old[i] < BROAD:
				_spacing[i] = maxf(old[i] * 0.4 + (old[i - 1] + old[i + 1] + old[i - _m] + old[i + _m]) * 0.15 - 0.5, 0.0)


## Moves from the water across the beach until it is too high or too far away.
func _search_shore(d: TerrainData) -> void:
	land_path.resize(_n * _n)
	land_path.fill(LAND)
	land_ridge.resize(_n * _n)
	land_mirror.resize(_n * _n)
	land_force.resize(_n * _n)
	var h := d.heights
	var w := d.water
	var kinds := d.water_kind
	var create_new := PackedInt32Array()
	for z in _n:
		if w.slice(z * _n, z * _n + _n).count(Data.NO_WATER) == _n:
			continue
		for x in _n:
			var i := z * _n + x
			if w[i] > h[i] and kinds[i] == Data.WaterKind.SEA and ((x > 0 and w[i - 1] <= h[i - 1]) or (x < _n - 1 and w[i + 1] <= h[i + 1]) or (z > 0 and w[i - _n] <= h[i - _n]) or (z < _n - 1 and w[i + _n] <= h[i + _n])):
				create_new.append(i)
				land_mirror[i] = w[i]
				land_ridge[i] = w[i]
				land_force[i] = values_near(x, z).y
	_shore = create_new


func _follow_beach(d: TerrainData, high: float) -> void:
	var h := d.heights
	var w := d.water
	var max_count := high * PEAK + 0.1 # A little more, so that the surface never ends in the sand.
	var create_new := _shore.duplicate()
	while create_new:
		var now := create_new
		create_new = PackedInt32Array()
		for i in now:
			var x := i % _n
			var z := i / _n
			var way := maxf(land_path[i], 0.0)
			for dist: Vector3 in AROUND:
				var kx := x + int(dist.x)
				var kz := z + int(dist.y)
				if kx < 0 or kz < 0 or kx >= _n or kz >= _n:
					continue
				var k := kz * _n + kx
				if w[k] > h[k]:
					continue
				# From the last wet point to the waterline does not count.
				var over_there := way + dist.z * (1.0 if land_path[i] >= 0.0 else 0.5)
				if over_there >= RUNOUT or (land_path[k] >= 0.0 and land_path[k] <= over_there):
					continue
				var ridge := maxf(land_ridge[i], h[k])
				if required(ridge - land_mirror[i], over_there) > max_count:
					continue
				land_path[k] = over_there
				land_ridge[k] = ridge
				land_mirror[k] = land_mirror[i]
				land_force[k] = land_force[i]
				create_new.append(k)


const AROUND: Array[Vector3] = [Vector3(-1, 0, 0.5), Vector3(1, 0, 0.5), Vector3(0, -1, 0.5), Vector3(0, 1, 0.5), Vector3(-1, -1, 0.707), Vector3(1, -1, 0.707), Vector3(-1, 1, 0.707), Vector3(1, 1, 0.707)]

## How high the wave at the shore has to be to still get here. "above" is the height above the water level.
static func required(above: float, way: float) -> float:
	return maxf(above, 0.0) / maxf(1.0 - way / RUNOUT, 0.01)


## At a grid point of the map: distance to the shore, strength of the waves, direction out to sea.
func values_near(x: int, z: int) -> Vector4:
	var gx := minf(x * Data.CELL + _edge, _m - 1.001)
	var gz := minf(z * Data.CELL + _edge, _m - 1.001)
	var i := int(gz) * _m + int(gx)
	if not _has_mouth and _spacing[i] == BROAD and _spacing[i + 1] == BROAD and _spacing[i + _m] == BROAD and _spacing[i + _m + 1] == BROAD: # Far out, every wave runs the same way there.
		return Vector4(BROAD, 1.0, 0.0, 0.0)
	return values_at(Vector2(x, z) * Data.CELL - Vector2.ONE * _half)


func values_at(pos: Vector2) -> Vector4:
	var g := (pos + Vector2.ONE * (_half + _edge)).clampf(0.0, _m - 1.001)
	var x := int(g.x)
	var z := int(g.y)
	var tx := g.x - x
	var tz := g.y - z
	var i := z * _m + x
	var a := _spacing[i]
	var b := _spacing[i + 1]
	var c := _spacing[i + _m]
	var e := _spacing[i + _m + 1]
	var beyond := Vector2(lerpf(b - a, e - c, tz), lerpf(c - a, e - b, tx)).limit_length()
	return Vector4(lerpf(lerpf(a, b, tx), lerpf(c, e, tx), tz), lerpf(lerpf(_force[i], _force[i + 1], tx), lerpf(_force[i + _m], _force[i + _m + 1], tx), tz), beyond.x, beyond.y)


## Everything the water surface in a piece of the map depends on.
func state(of: Vector2i, until: Vector2i) -> Array:
	var out := []
	var a := of / 2 + Vector2i.ONE * _edge
	var b := (until + Vector2i.ONE) / 2 + Vector2i.ONE * (_edge + 2)
	for z in range(a.y, mini(b.y, _m)):
		out.append(_spacing.slice(z * _m + a.x, z * _m + mini(b.x, _m)))
		out.append(_force.slice(z * _m + a.x, z * _m + mini(b.x, _m)))
	return out


## For the ground: for each grid point, how high a wave has to be to make it wet. 255 means 2 m or never.
func dampness(d: TerrainData) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(_n * _n)
	out.fill(255)
	for i in out.size():
		if land_path[i] >= 0.0:
			out[i] = mini(roundi(required(land_ridge[i] - land_mirror[i], land_path[i]) * 127.5), 255)
		elif d.water[i] > d.heights[i] and d.water_kind[i] == Data.WaterKind.SEA:
			out[i] = 0
	return out

#endregion

#region Waves

# From here on line by line the same as in shader/sea.gdshaderinc. If you change one, change both.

static func _offset(p: Vector2) -> float:
	return 0.22 * sin(p.x * 0.11 + p.y * 0.07 + 1.3) + 0.16 * sin(p.y * 0.13 - p.x * 0.05) + 0.08 * sin(p.x * 0.31 - p.y * 0.27)


static func _strength(number_id: float, p: Vector2) -> float:
	return 0.8 + 0.2 * sin(number_id * 2.4 + p.x * 0.05 + p.y * 0.04)


## Water level at the waterline: runs up quickly and back slowly.
static func runout(p: Vector2, beat: float, high: float) -> float:
	var t := beat + _offset(p)
	var u := t - floorf(t)
	var rises := smoothstep(0.0, 0.3, u) if u < 0.3 else 1.0 - smoothstep(0.3, 1.0, u)
	return high * lerpf(-0.3, PEAK * _strength(floorf(t), p), rises)


## How far the sea stands above (or below) its level at this place in the world. "beat" counts the waves, "d" is the
## distance to the shore, negative on land.
static func wave(p: Vector2, d: float, beat: float, high: float, length_m: float) -> float:
	var shore := runout(p, beat, high)
	if d <= 0.0:
		return shore * maxf(1.0 + d / RUNOUT, 0.0)
	var t := beat + d / length_m + _offset(p)
	var number_id := floorf(t + 0.5)
	var c := t - number_id
	var near := 1.0 - smoothstep(3.0, 14.0, d)
	c = maxf(c * (1.0 + near), -0.5) if c < 0.0 else c
	var crest := pow(0.5 + 0.5 * cos(c * TAU), lerpf(1.2, 3.0, near))
	var surf := high * (1.0 - smoothstep(6.0, 22.0, d)) * lerpf(0.55, 1.0, smoothstep(0.0, 3.5, d)) * (_strength(number_id, p) * crest - 0.18)
	var k := TAU / (length_m * 1.4)
	var swell := high * 0.45 * smoothstep(7.0, 22.0, d) * (0.6 * sin((p.x * 0.8 + p.y * 0.6) * k - beat * TAU * 0.71) + 0.4 * sin((p.x * -0.35 + p.y * 0.94) * k * 1.37 - beat * TAU * 0.83))
	return lerpf(shore, surf, smoothstep(0.5, 4.0, d)) + swell

#endregion
