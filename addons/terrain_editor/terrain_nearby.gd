@tool
extends RefCounted
## Knows how far it is to the nearest river, to the shore of the sea and to the nearest waterfall, and tells when the player
## character comes close enough, see water_range_entered in terrain_world.gd.

const STEP := 4 ## Looking at every fourth point of the grid is enough.
const FIELD := 16.0 ## The places are sorted into squares with this edge length, so that finding the nearest one stays fast.
const PAUSE := 0.2 ## Seconds from one check to the next.
const SLACK := 2.0 ## Only this many meters farther out does it count as left, otherwise the signals would alternate at the border.

var terrain: TerrainWorld
var _places := {} ## TerrainWorld.WaterSource -> square -> PackedVector3Array
var _inside := {} ## The sources that are close right now.
var _open := true
var _clock := 0.0


## The water has changed, so the places are searched again before the next check.
func forget() -> void:
	_open = true


## "pos" is where the player character is, on the map.
func check(pos: Vector2, delta: float) -> void:
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = PAUSE
	for source: TerrainWorld.WaterSource in TerrainWorld.WaterSource.values():
		var was := _inside.has(source)
		var place := nearest(source, pos, SLACK if was else 0.0)
		if place.is_finite() == was:
			continue
		if was:
			_inside.erase(source)
			terrain.water_range_exited.emit(source)
		else:
			_inside[source] = true
			terrain.water_range_entered.emit(source, terrain.to_global(place))


## The place on the map where this water is closest, INF if it is farther away than set in the inspector and "more".
func nearest(source: TerrainWorld.WaterSource, pos: Vector2, more := 0.0) -> Vector3:
	if _open:
		_search()
	var out := Vector3.INF
	var distance := terrain.river_distance
	match source:
		TerrainWorld.WaterSource.SEA: distance = terrain.sea_distance
		TerrainWorld.WaterSource.WATERFALL: distance = terrain.waterfall_distance
	var fields: Dictionary = _places.get(source, {})
	if distance <= 0.0 or fields.is_empty():
		return out
	distance += more
	var closest := distance * distance
	var from := Vector2i(((pos - Vector2.ONE * distance) / FIELD).floor())
	var until := Vector2i(((pos + Vector2.ONE * distance) / FIELD).floor())
	for z in range(from.y, until.y + 1):
		for x in range(from.x, until.x + 1):
			var field := Vector2i(x, z)
			if not fields.has(field) or pos.distance_squared_to(pos.clamp(Vector2(field) * FIELD, Vector2(field + Vector2i.ONE) * FIELD)) > closest:
				continue
			for place: Vector3 in fields[field]:
				var dist := pos.distance_squared_to(Vector2(place.x, place.z))
				if dist <= closest:
					closest = dist
					out = place
	return out


## Collects rivers, the shoreline of the sea and waterfalls.
func _search() -> void:
	_open = false
	_places.clear()
	var d := terrain.data
	if d == null or d.water.is_empty():
		return
	for f in terrain._falls.list:
		_add(TerrainWorld.WaterSource.WATERFALL, Vector3(f.center.x, f.bottom, f.center.y))
	var n := d.points()
	var half := d.size * 0.5
	var w := d.water
	var h := d.heights
	for z in range(0, n, STEP):
		if w.slice(z * n, z * n + n).count(TerrainData.NO_WATER) == n:
			continue
		for x in range(0, n, STEP):
			var i := z * n + x
			if w[i] <= h[i]:
				continue
			var source := TerrainWorld.WaterSource.RIVER if d.water_kind[i] == TerrainData.WaterKind.RIVER else TerrainWorld.WaterSource.SEA
			if source == TerrainWorld.WaterSource.SEA and (d.water_kind[i] != TerrainData.WaterKind.SEA or not (_is_dry(x > 0, i - STEP, w, h) or _is_dry(x < n - 1, i + STEP, w, h) or _is_dry(z > 0, i - STEP * n, w, h) or _is_dry(z < n - 1, i + STEP * n, w, h))):
				continue
			_add(source, Vector3(x * TerrainData.CELL - half, w[i], z * TerrainData.CELL - half))


func _add(source: TerrainWorld.WaterSource, place: Vector3) -> void:
	var fields: Dictionary = _places.get_or_add(source, {})
	var field := Vector2i((Vector2(place.x, place.z) / FIELD).floor())
	if not fields.has(field):
		fields[field] = PackedVector3Array()
	fields[field].append(place)


static func _is_dry(on_map: bool, i: int, w: PackedFloat32Array, h: PackedFloat32Array) -> bool:
	return on_map and w[i] <= h[i]
