extends Node
## Makes monsters appear around the player in the game and removes distant ones again.
## TerrainWorld creates it itself when zones are painted. The monsters are children of this node.

const BEAT := 0.25
const ATTEMPTS := 12
const NOT_BEFORE_EYES := 25.0 ## Nothing appears closer than this within the camera's field of view.
const NOT_ON_PLAYER := 3.0 ## Even when filling at game start, this much space is left around the player.

var terrain: TerrainWorld

var _living := {} ## Zone -> array of monsters.
var _pause := {} ## Zone -> seconds until the next respawn.
var _clock := 0.0
var _beats := 0
var _filled := {} ## Zones that already have their first monsters, see TerrainSpawnZone.from_the_start.
var _patches := {} ## Zone -> numbers of all painted points.


func _physics_process(delta: float) -> void:
	_clock += delta
	_beats += 1
	# Fill right at the start, but only once houses and trees have arrived in the physics.
	if _clock < BEAT and _beats != 3:
		return
	var elapsed := _clock
	_clock = 0.0
	if not terrain.spawn_monsters:
		return
	var with_player := is_instance_valid(terrain.player) and terrain.player.is_inside_tree()
	var here := terrain.player.global_position if with_player else Vector3.INF
	for index in terrain.data.zone_types.size():
		var zone := terrain.data.zone_types[index]
		if zone == null or zone.monster.is_empty() or not (with_player or zone.from_the_start):
			continue
		_tidy_up(zone, here)
		_pause[zone] = maxf(_pause.get(zone, 0.0) - elapsed, 0.0)
		if zone.from_the_start:
			if not _filled.has(zone):
				_filled[zone] = true
				_fill_up(zone, index + 1, here, zone.max_count * 15, false)
				_report_opening(zone)
			elif _pause[zone] <= 0.0 and _living[zone].size() < zone.max_count:
				_fill_up(zone, index + 1, here, ATTEMPTS, true)
		elif _pause[zone] <= 0.0 and _living[zone].size() < zone.max_count:
			_attempts(zone, index + 1, here)


func all() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for list: Array in _living.values():
		for m: Variant in list:
			if is_instance_valid(m):
				out.append(m)
	return out


func remove_all() -> void:
	for m in all():
		m.queue_free()
	_living.clear()
	_pause.clear()
	_filled.clear()


func _tidy_up(zone: TerrainSpawnZone, here: Vector3) -> void:
	var remains := []
	for m: Variant in _living.get(zone, []):
		if not is_instance_valid(m) or m.is_queued_for_deletion():
			_pause[zone] = zone.respawn_time # Removed by the game, e.g. defeated.
		elif not zone.from_the_start and here.distance_to(m.global_position) > maxf(zone.despawn_distance, zone.max_distance + 5.0):
			terrain.monster_vanished.emit(m, zone)
			m.queue_free()
		else:
			remains.append(m)
	_living[zone] = remains


func _attempts(zone: TerrainSpawnZone, number_id: int, here: Vector3) -> void:
	for attempt in ATTEMPTS:
		var pos := here + _ring(zone.min_distance, zone.max_distance)
		if not _in_zone(pos, number_id):
			continue
		var wet := terrain.is_water(pos)
		var entry_line := _choose(zone, wet)
		if entry_line == null or not _fits(pos, entry_line, wet) or _falls_onto(pos, here):
			continue
		_set_group(pos, entry_line, zone, number_id, wet)
		return


## Places monsters anywhere in the whole zone. "silent" is the respawn during the game: only one, and not in plain sight.
func _fill_up(zone: TerrainSpawnZone, number_id: int, here: Vector3, attempts: int, silent: bool) -> void:
	if not _patches.has(zone):
		var points := PackedInt32Array()
		var i := terrain.data.zones.find(number_id)
		while i >= 0:
			points.append(i)
			i = terrain.data.zones.find(number_id, i + 1)
		_patches[zone] = points
	var patch_area: PackedInt32Array = _patches[zone]
	if patch_area.is_empty():
		return
	for attempt in attempts:
		if _living[zone].size() >= zone.max_count:
			return
		# Of several places, the one farthest from the others. That way they spread out across the zone.
		var pos := _point_in(patch_area)
		var air := _air_around(pos, zone)
		for i in 4:
			var another := _point_in(patch_area)
			if _air_around(another, zone) > air:
				pos = another
				air = _air_around(another, zone)
		if here != Vector3.INF and Vector2(pos.x - here.x, pos.z - here.z).length() < (zone.min_distance if silent else NOT_ON_PLAYER):
			continue
		var wet := terrain.is_water(pos)
		var entry_line := _choose(zone, wet)
		if entry_line == null or not _fits(pos, entry_line, wet) or (silent and here != Vector3.INF and _falls_onto(pos, here)):
			continue
		_set_group(pos, entry_line, zone, number_id, wet)
		if silent:
			return


## Says in the output why a zone does not fill up. Usually a swimmer is still on land or vice versa.
func _report_opening(zone: TerrainSpawnZone) -> void:
	var there: int = _living[zone].size()
	var patch_area: PackedInt32Array = _patches[zone]
	if there >= zone.max_count or patch_area.is_empty():
		return
	var wet := 0
	for k in 100:
		wet += int(terrain.is_water(_point_in(patch_area)))
	var floats := zone.monster.any(func(e: TerrainSpawnEntry) -> bool: return e and e.in_water)
	var running := zone.monster.any(func(e: TerrainSpawnEntry) -> bool: return e and not e.in_water)
	var bed := "Paint it larger or reduce the count or the required space."
	if wet > 50 and not floats:
		bed = "It lies mostly in water, but all monsters are set to land."
	elif wet < 50 and not running:
		bed = "It lies mostly on land, but all monsters are set to water."
	push_warning("Spawn zone \"%s\": only %d of %d monsters have room. %s" % [zone.name, there, zone.max_count, bed])


func _point_in(patch_area: PackedInt32Array) -> Vector3:
	var i := patch_area[randi() % patch_area.size()]
	var n := terrain.data.points()
	var pos := (Vector2(i % n, i / n) + Vector2(randf() - 0.5, randf() - 0.5)) * TerrainData.CELL - Vector2.ONE * terrain.data.size * 0.5
	return terrain.to_global(Vector3(pos.x, 0.0, pos.y))


## Distance to the nearest monster of the same zone.
func _air_around(pos: Vector3, zone: TerrainSpawnZone) -> float:
	var out := INF
	for m: Variant in _living[zone]:
		if is_instance_valid(m):
			out = minf(out, Vector2(m.global_position.x - pos.x, m.global_position.z - pos.z).length())
	return out


func _set_group(pos: Vector3, entry_line: TerrainSpawnEntry, zone: TerrainSpawnZone, number_id: int, wet: bool) -> void:
	var count := randi_range(entry_line.group_min, maxi(entry_line.group_min, entry_line.group_max))
	count = mini(count, zone.max_count - _living[zone].size())
	_assign(pos, entry_line, zone, wet)
	for i in count - 1:
		for k in 6:
			var beside := pos + _ring(entry_line.space_needed * 2.0, entry_line.space_needed * 2.0 + 2.5)
			if _in_zone(beside, number_id) and terrain.is_water(beside) == wet and _fits(beside, entry_line, wet):
				_assign(beside, entry_line, zone, wet)
				break


func _ring(inner: float, outside: float) -> Vector3:
	var range_m := sqrt(lerpf(inner * inner, outside * outside, randf()))
	return Vector3(range_m, 0, 0).rotated(Vector3.UP, randf() * TAU)


func _in_zone(pos: Vector3, number_id: int) -> bool:
	return terrain.data.zone_at(terrain._local(pos)) == number_id


func _choose(zone: TerrainSpawnZone, wet: bool) -> TerrainSpawnEntry:
	var sum_total := 0.0
	for e in zone.monster:
		if e and e.scene and e.in_water == wet:
			sum_total += e.frequency
	var throw_distance := randf() * sum_total
	for e in zone.monster:
		if e and e.scene and e.in_water == wet:
			throw_distance -= e.frequency
			if throw_distance <= 0.0:
				return e
	return null


## Enough space, no steep slope, nothing in the way and no other monster right next to it.
func _fits(pos: Vector3, entry_line: TerrainSpawnEntry, wet: bool) -> bool:
	for m in all():
		if Vector2(m.global_position.x - pos.x, m.global_position.z - pos.z).length() < entry_line.space_needed * 2.0:
			return false
	for i in 8:
		var edge := pos + Vector3(entry_line.space_needed, 0, 0).rotated(Vector3.UP, i * TAU / 8.0)
		if not terrain.is_on_map(edge) or terrain.is_water(edge) != wet:
			return false
	if not wet and terrain.data.normal_at(terrain._local(pos)).y < 0.8:
		return false
	var ask := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = clampf(entry_line.space_needed * 0.8, 0.25, 1.5)
	ask.shape = ball
	var ground := terrain.water_height_at(pos) if wet else terrain.height_at(pos)
	ask.transform.origin = Vector3(pos.x, ground + ball.radius + 0.25, pos.z)
	ask.exclude = terrain._custom_bodies()
	return terrain.get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty()


func _falls_onto(pos: Vector3, here: Vector3) -> bool:
	var camera := terrain.game_camera()
	return camera != null and here.distance_to(pos) < NOT_BEFORE_EYES and camera.is_position_in_frustum(Vector3(pos.x, terrain.height_at(pos) + 0.5, pos.z))


func _assign(pos: Vector3, entry_line: TerrainSpawnEntry, zone: TerrainSpawnZone, wet: bool) -> void:
	var m := entry_line.scene.instantiate() as Node3D
	if m == null:
		push_warning("TerrainWorld: %s is not a 3D scene and cannot appear." % entry_line.scene.resource_path)
		_pause[zone] = 5.0
		return
	# First position and facing, then into the tree: many monsters remember their territory in _ready().
	m.position = Vector3(pos.x, terrain.water_height_at(pos) if wet else terrain.height_at(pos) + 0.05, pos.z)
	m.rotation.y = randf() * TAU
	m.set_meta(&"spawn_zone", zone)
	add_child(m)
	_living[zone].append(m)
	terrain.monster_appeared.emit(m, zone)
