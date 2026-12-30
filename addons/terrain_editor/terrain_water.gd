@tool
extends Node3D
## The water of a map: its surfaces, the waves of the sea and the invisible walls at the shore. Waterfalls are in
## terrain_waterfalls.gd. The nodes in it stand for one block each.

const Sea := preload("terrain_sea.gd")
const Waves := preload("terrain_waves.gd")
const CELL := TerrainData.CELL
const NO_WATER := TerrainData.NO_WATER
const STEP_HEIGHT := 0.45 ## Larger jumps of the water level between two points belong to a waterfall.
const SHADER := preload("shader/water.gdshader")
const WADING := 0.3 ## You can walk into the water up to this depth.
const FACE := 2.5 ## Height of the invisible walls above the water.

var terrain: TerrainWorld
var data: TerrainData:
	get: return terrain.data
var material: ShaderMaterial
var surfaces: Array[MeshInstance3D] = []
var _state := {} ## Block -> fingerprint of everything its water surface was made from.
var _sea: Sea ## Null without sea or without waves.
var _open := Rect2i() ## Something the waves depend on has changed there since then.
var _whole_sea := false ## There is a new shore on an adjacent map, everything has to be measured again.
var _sea_run := {} ## A running measurement: { measurement, region, whole, index }. index is -1 when it goes step by step.
var _sea_blocks := PackedInt32Array() ## Their water surface is still missing.
var _sea_next_door: Array[TerrainWorld] = [] ## Maps whose shore counts as well.
var dampness: ImageTexture
var walls: StaticBody3D ## Invisible walls at the water.


func _init() -> void:
	material = ShaderMaterial.new()
	material.shader = SHADER


func clear() -> void:
	discard_measurement()
	for child in get_children(true):
		remove_child(child)
		child.queue_free()
	surfaces.clear()
	walls = null
	_state.clear()
	_open = Rect2i()
	_whole_sea = false
	_sea_blocks.clear()


## Creates the nodes for this many blocks.
func prepare(amount: int) -> void:
	for i in amount:
		var w := MeshInstance3D.new()
		w.material_override = material
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(w)
		surfaces.append(w)


## After heights or water have changed: builds the surfaces there anew, and the waterfalls if it concerns them.
func refresh(region: Rect2i) -> void:
	var falls := terrain._falls
	var blocks := terrain._blocks_in(region)
	var falls_before := falls.list
	for i in falls.search():
		if i not in blocks:
			blocks.append(i)
	if terrain.sea_later and region != data.everything(): # A whole map has been reloaded, so nothing of the old sea fits any more.
		_open = _open.merge(region) if _open.has_area() else region
		if _sea or data.water_kind.count(TerrainData.WaterKind.SEA): # Then the waves will change the surfaces once more right away.
			for i in blocks:
				if i not in _sea_blocks:
					_sea_blocks.append(i)
			blocks.clear()
	else:
		for i in measure_sea(region):
			if i not in blocks:
				blocks.append(i)
	for i in blocks:
		build(i)
	var pos := Rect2(Vector2(region.position) * CELL - Vector2.ONE * data.size * 0.5, Vector2(region.size) * CELL)
	if falls_before != falls.list or falls.list.any(func(f: Dictionary) -> bool: return pos.grow(falls.reach(f)).has_point(f.center)):
		falls.build()


## The map leaves the tree. What was being measured has to start over when it comes back.
func pause() -> void:
	if _sea_run:
		discard_measurement()
		_whole_sea = true


## "whole": an adjacent map has sent word. Then it must not go back again, otherwise it never stops.
func _remember_sea_blocks(region: Rect2i, whole: bool, has_entry: bool) -> void:
	if not has_entry:
		return
	for i in terrain._blocks_in(region) if whole else _blocks_at_sea(region):
		if i not in _sea_blocks:
			_sea_blocks.append(i)


## Waits for a running measurement to finish; its result no longer counts.
func discard_measurement() -> void:
	if _sea_run and _sea_run.index >= 0:
		WorkerThreadPool.wait_for_task_completion(_sea_run.index)
	_sea_run = {}


## Measures the sea again after a change if it is affected. Returns the blocks whose water surface is no longer correct
## afterwards: a new shoreline also changes the waves farther out.
func measure_sea(region: Rect2i) -> PackedInt32Array:
	if _sea and not _sea.concerns(data, region.grow(1).intersection(data.everything())):
		return PackedInt32Array()
	return _blocks_at_sea(region) if _check_sea() else PackedInt32Array()


## The blocks whose waves have changed with this region. Also notifies the adjacent maps.
func _blocks_at_sea(region: Rect2i) -> PackedInt32Array:
	var edge := roundi(Sea.BROAD / CELL) + 2
	# When painting at the edge, the waves next door should be right too. Farther in, nothing changes there.
	if (Engine.is_editor_hint() or terrain.only_draw) and not data.everything().encloses(region.grow(edge)):
		for t in _sea_next_door:
			if is_instance_valid(t) and t._is_ready and t._water._sea:
				if t.sea_later:
					t._water._whole_sea = true
				else:
					t._water.rebuild_sea()
	return terrain._blocks_in(region, edge)


## Catches up on part of what sea_later has postponed, at most a few milliseconds per call. False when
## nothing is left to do.
func catch_up_sea() -> bool:
	if _sea_run:
		if _sea_run.index >= 0:
			if not WorkerThreadPool.is_task_completed(_sea_run.index):
				return true
			WorkerThreadPool.wait_for_task_completion(_sea_run.index)
		else:
			var until := Time.get_ticks_usec() + 4000
			while _sea_run.measurement.further():
				if Time.get_ticks_usec() > until:
					return true
		var course := _sea_run
		_sea_run = {}
		_remember_sea_blocks(course.region, course.whole, _adopt_sea(course.measurement))
		return true
	if _open.has_area() or _whole_sea:
		var region := data.everything() if _whole_sea else _open
		var whole := _whole_sea
		var required := whole or _sea == null or _sea.concerns(data, region.grow(1).intersection(data.everything()))
		_open = Rect2i()
		_whole_sea = false
		if required:
			# It calculates with copies, because the next stroke may already begin before this is finished.
			var measurement := _prepare_measurement(true)
			if measurement == null:
				_remember_sea_blocks(region, whole, _adopt_sea(null))
				return not _sea_blocks.is_empty()
			_sea_run = { measurement = measurement, region = region, whole = whole, index = -1 }
			if terrain.sea_in_background and not measurement._source.next_door.is_valid(): # Adjacent maps can only be queried here.
				_sea_run.index = WorkerThreadPool.add_task(func() -> void:
					while measurement.further():
						pass)
			return true
		return not _sea_blocks.is_empty()
	var end_point := Time.get_ticks_usec() + 4000
	while _sea_blocks and Time.get_ticks_usec() < end_point:
		build(_sea_blocks[-1])
		_sea_blocks.resize(_sea_blocks.size() - 1)
	return not _sea_blocks.is_empty()


## Measures the sea again. Returns whether there is or was one.
func _check_sea() -> bool:
	discard_measurement() # Otherwise an older state would arrive later.
	var measurement := _prepare_measurement()
	while measurement and measurement.further():
		pass
	return _adopt_sea(measurement)


## Starts a measurement, null without sea. With "copy" the map may change before it is finished.
func _prepare_measurement(copy := false) -> RefCounted:
	_sea_next_door = _maps_next_door() if data.water_kind.count(TerrainData.WaterKind.SEA) else ([] as Array[TerrainWorld])
	var neighbors: Array[Dictionary] = []
	for t in _sea_next_door:
		var dist := global_transform.affine_inverse() * t.global_position + Vector3.ONE * (data.size - t.data.size) * 0.5
		if t.global_basis.is_equal_approx(Basis.IDENTITY) and global_basis.is_equal_approx(Basis.IDENTITY) and is_equal_approx(dist.x, roundf(dist.x)) and is_equal_approx(dist.z, roundf(dist.z)):
			neighbors.append({ data = _for_sea(t.data) if copy else t.data, dist = Vector2i(roundi(dist.x), roundi(dist.z)) })
	var d := _for_sea(data) if copy else data
	if neighbors.size() == _sea_next_door.size():
		return Sea.begin(d, terrain.sea_wave_height, Callable(), neighbors)
	# An adjacent map is rotated or shifted. Then every point has to be queried individually.
	return Sea.begin(d, terrain.sea_wave_height, _ground_next_door.bind(_sea_next_door))


## A copy with only what the measurement needs.
static func _for_sea(d: TerrainData) -> TerrainData:
	var out := TerrainData.new()
	out.size = d.size
	out.heights = d.heights.duplicate()
	out.water = d.water.duplicate()
	out.water_kind = d.water_kind.duplicate()
	return out


func _adopt_sea(create_new: RefCounted) -> bool:
	var before := _sea
	_sea = create_new if create_new and create_new.is_sea() else null
	var had := dampness != null
	dampness = null
	if _sea and not terrain.is_fast() and not terrain._few_textures():
		dampness = ImageTexture.create_from_image(terrain._image(_sea.dampness(data), Image.FORMAT_R8, data.points()))
	terrain.set_ground(&"dampness", dampness)
	if had != (dampness != null) and terrain._tiles:
		terrain._choose_shader()
	apply_waves()
	if Engine.is_editor_hint():
		terrain.set_process(_sea != null)
	return _sea != null or before != null


## Maps that are so close that their shore helps determine the waves here.
func _maps_next_door() -> Array[TerrainWorld]:
	var out: Array[TerrainWorld] = []
	if not is_inside_tree():
		return out
	for t: TerrainWorld in get_tree().get_nodes_in_group(&"terrain_world"):
		if t == terrain or t.data == null or t.get_world_3d() != get_world_3d():
			continue
		var dist := (t.global_position - global_position).abs()
		var target_value := (data.size + t.data.size) * 0.5 + 0.1
		if dist.x < target_value and dist.z < target_value and dist.y < 1.0:
			out.append(t)
	return out


## Ground, water level and kind of water on the adjacent maps; z is -1 where there is none.
func _ground_next_door(pos: Vector2, other: Array[TerrainWorld]) -> Vector3:
	var world := to_global(Vector3(pos.x, 0, pos.y))
	for t in other:
		var p := t._local(world)
		if t.data.is_on_map(p):
			var dist := t.global_position.y - global_position.y
			var mirror := t.data.water_at(p)
			return Vector3(t.data.height_at(p) + dist, mirror + dist if mirror > NO_WATER else NO_WATER, maxi(t.data.water_kind_at(p), 0))
	return Vector3(0, NO_WATER, -1)


## While loading, the maps do not know each other yet. After that the waves also match across the border.
func check_sea_at_borders() -> void:
	for t: Variant in _maps_next_door() + ([terrain] as Array[TerrainWorld]): # With a type, Godot 4.8 keeps terrain_world.gd in memory twice, 15 MB.
		if t._water._sea and t._water._maps_next_door() != t._water._sea_next_door:
			t._water.rebuild_sea()


func rebuild_sea() -> void:
	if _check_sea():
		for i in surfaces.size():
			build(i)


## How many waves have reached the shore since the start. All maps count by the same clock.
func sea_beat() -> float:
	return Waves.clock_time * terrain.sea_tempo / terrain.sea_wave_spacing


func apply_waves() -> void:
	for m: ShaderMaterial in [material, terrain._material, terrain._edge_material, terrain._shared_material]:
		if m:
			m.set_shader_parameter(&"sea_height", terrain.sea_wave_height if _sea else 0.0)
			m.set_shader_parameter(&"sea_length", terrain.sea_wave_spacing)


## Builds the water surface of a block, only where the water level is above the bed.
func build(block: int) -> void:
	var display := surfaces[block]
	var w := data.water
	if w.is_empty():
		display.mesh = null
		_state.erase(block)
		return
	var h := data.heights
	var n := data.points()
	var per := roundi(terrain.grid_size / CELL)
	var start := Vector2i(terrain._tile_start(block) / CELL)
	var half := data.size * 0.5
	var falls := terrain._falls.at(block)
	# A stroke often touches blocks where nothing has changed about the water. Those stay as they are.
	var wet := PackedByteArray() ## Per row, whether water is stored there.
	var state := [falls, _sea.state(start, start + Vector2i.ONE * per) if _sea else []]
	for z in range(start.y - 1, start.y + per + 2):
		var text_row := clampi(z, 0, n - 1) * n
		var of := text_row + maxi(start.x - 1, 0)
		var until := text_row + mini(start.x + per + 2, n)
		var mirror := w.slice(of, until)
		wet.append(int(mirror.count(NO_WATER) < mirror.size()))
		if _sea:
			var beach: PackedFloat32Array = _sea.land_path.slice(of, until)
			if beach.count(Sea.LAND) < beach.size():
				wet[-1] = 1
				state.append_array([beach, _sea.land_ridge.slice(of, until)])
		if wet[-1]:
			state.append_array([z, mirror, data.water_kind.slice(of, until), h.slice(of, until), data.current_x.slice(of, until), data.current_z.slice(of, until)])
	var imprint := hash(state)
	if _state.get(block) == imprint:
		return
	_state[block] = imprint
	display.mesh = null
	var points := PackedVector3Array()
	var depths := PackedVector2Array()
	var gradient := PackedVector2Array()
	var normals := PackedVector3Array()
	var before := PackedFloat32Array()
	var afterwards := PackedFloat32Array()
	var river := PackedFloat32Array()
	var indices := PackedInt32Array()
	# Fetched once instead of for every point: when painting at the sea, this runs tens of thousands of times per frame.
	var sea := _sea != null
	var land_path := _sea.land_path if sea else PackedFloat32Array()
	var land_ridge := _sea.land_ridge if sea else PackedFloat32Array()
	var land_mirror := _sea.land_mirror if sea else PackedFloat32Array()
	var land_force := _sea.land_force if sea else PackedFloat32Array()
	var kinds := data.water_kind
	const POND := TerrainData.WaterKind.POND
	var with_kind := not kinds.is_empty() # Maps from old versions have none.
	var flows := not data.current_x.is_empty()
	var walls := not data.wall_edge.is_empty()
	var wide := per + 1
	var number_ids := PackedInt32Array() ## Per grid point of the block, its number in the mesh; -1: none yet.
	number_ids.resize(wide * wide)
	number_ids.fill(-1)
	var supplemented := {} ## Added corners can lie at different heights in neighboring cells and then count separately.
	var corners := PackedInt32Array([0, 0, 0, 0])
	for z in range(start.y, start.y + per):
		if not wet[z - start.y + 1] and not wet[z - start.y + 2]:
			continue
		for x in range(start.x, start.x + per):
			var i := z * n + x
			var at_beach := sea and (land_path[i] >= 0.0 or land_path[i + 1] >= 0.0 or land_path[i + n] >= 0.0 or land_path[i + n + 1] >= 0.0)
			var wa := w[i]
			var wb := w[i + 1]
			var wc := w[i + n]
			var wd := w[i + n + 1]
			if not at_beach and not (wa > h[i] or wb > h[i + 1] or wc > h[i + n] or wd > h[i + n + 1]):
				continue
			# At the edge, add missing corners at the height of their neighbors; the shore covers them.
			var replacement := wa
			if wa != wb or wa != wc or wa != wd:
				if is_step(wa, wb, wc, wd):
					continue # A waterfall plunges down here, it has its own mesh.
				replacement = maxf(maxf(wa, wb), maxf(wc, wd))
			if at_beach and replacement <= NO_WATER:
				for k: int in [i, i + 1, i + n, i + n + 1]:
					if land_path[k] >= 0.0:
						replacement = maxf(replacement, land_mirror[k])
			var clear := with_kind and (kinds[i] >= POND or kinds[i + 1] >= POND or kinds[i + n] >= POND or kinds[i + n + 1] >= POND)
			if clear: # Dry points can still have the kind of a pond that was filled in.
				clear = [i, i + 1, i + n, i + n + 1].any(func(k: int) -> bool: return w[k] > NO_WATER and TerrainData.is_clear(kinds[k]))
			for e in 4:
				var kx := x + (e & 1)
				var kz := z + (e >> 1)
				var k := kz * n + kx
				var y := w[k]
				var filled := y > NO_WATER
				var way := land_path[k] if sea else Sea.LAND
				var slot := (kz - start.y) * wide + kx - start.x
				var index: int
				if filled or way >= 0.0:
					index = number_ids[slot]
					if index < 0:
						number_ids[slot] = points.size()
						if not filled:
							y = land_mirror[k]
				else:
					y = replacement
					var key := Vector2i(k, roundi(y * 20.0))
					index = supplemented.get(key, -1)
					if index < 0:
						supplemented[key] = points.size()
				if index >= 0:
					corners[e] = index
					continue
				corners[e] = points.size()
				var point := Vector3(kx * CELL - half, y, kz * CELL - half)
				points.append(point)
				var lake := Vector4.ZERO # Distance to the shore, strength, outward direction.
				var depth := y - h[k]
				if way >= 0.0:
					depth = y - maxf(h[k], land_ridge[k])
					lake = Vector4(-way, land_force[k], 0.0, 0.0)
				else:
					# Next to a waterfall no shore covers the added corner: there the water fades out invisibly.
					if not filled:
						depth = minf(depth, -0.15)
						if walls and data.wall_side(k) == -1: # It stays deep up to a vertical wall.
							for wet_corner: int in [i, i + 1, i + n, i + n + 1]:
								if data.wall_side(wet_corner) == 1:
									depth = maxf(depth, y - h[wet_corner])
					for f in falls:
						depth = minf(depth, terrain._falls.slot_at(f, point))
					if sea and y > h[k] and filled and kinds[k] == TerrainData.WaterKind.SEA:
						lake = _sea.values_near(kx, kz)
					elif at_beach:
						depth = minf(y - h[k], -0.15)
				depths.append(Vector2(depth, lake.x))
				var here := w[k]
				var g := Vector2.ZERO
				if kx > 0 and kx < n - 1:
					var left := w[k - 1]
					var right := w[k + 1]
					if left != right and absf(left - here) < STEP_HEIGHT and absf(right - here) < STEP_HEIGHT:
						g.x = left - right
				if kz > 0 and kz < n - 1:
					var top := w[k - n]
					var bottom := w[k + n]
					if top != bottom and absf(top - here) < STEP_HEIGHT and absf(bottom - here) < STEP_HEIGHT:
						g.y = top - bottom
				gradient.append(g / (2.0 * CELL))
				if lake.y > 0.0:
					normals.append(Vector3(lake.z, sqrt(maxf(1.0 - lake.z * lake.z - lake.w * lake.w, 0.0)), lake.w))
				else:
					normals.append(Vector3(g.x, 2.0 * CELL, g.y).normalized())
				if falls:
					terrain._falls.append_current(before, afterwards, falls, point)
				var v := data.current_toward(k) if flows else Vector2.ZERO
				river.append(v.x)
				river.append(v.y)
				river.append(lake.y)
				river.append(1.0 if clear and (not filled or TerrainData.is_clear(kinds[k])) else 0.0)
			indices.append(corners[0])
			indices.append(corners[1])
			indices.append(corners[2])
			indices.append(corners[1])
			indices.append(corners[3])
			indices.append(corners[2])
	if falls.is_empty(): # Zero everywhere: no waterfall nearby.
		before.resize(points.size() * 4)
		afterwards.resize(points.size() * 4)
	if points.is_empty():
		return
	var fields := []
	fields.resize(Mesh.ARRAY_MAX)
	fields[Mesh.ARRAY_VERTEX] = points
	fields[Mesh.ARRAY_NORMAL] = normals
	fields[Mesh.ARRAY_TEX_UV] = depths
	fields[Mesh.ARRAY_TEX_UV2] = gradient
	fields[Mesh.ARRAY_CUSTOM0] = before
	fields[Mesh.ARRAY_CUSTOM1] = afterwards
	fields[Mesh.ARRAY_CUSTOM2] = river
	fields[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	const FOUR := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields, [], {},
			FOUR << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | FOUR << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT | FOUR << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	display.mesh = mesh
	display.extra_cull_margin = terrain.sea_wave_height if _sea else 0.0


## Height of the terrain as you see it: the shader splits each cell along the diagonal with the smaller difference.
func drawn_height(pos: Vector2) -> float:
	var g := (pos + Vector2.ONE * data.size * 0.5) / CELL
	var n := data.points()
	var e := Vector2i(g.floor()).clampi(0, n - 2)
	var t := (g - Vector2(e)).clampf(0.0, 1.0)
	var i := e.y * n + e.x
	var a := data.heights[i]
	var b := data.heights[i + 1]
	var c := data.heights[i + n]
	var d := data.heights[i + n + 1]
	if absf(a - d) < absf(b - c):
		return a + (b - a) * t.x + (d - b) * t.y if t.x > t.y else a + (d - c) * t.x + (c - a) * t.y
	return a + (b - a) * t.x + (c - a) * t.y if t.x + t.y < 1.0 else d + (c - d) * (1.0 - t.x) + (b - d) * (1.0 - t.y)


## Does the water level jump within a cell?
func is_step(a: float, b: float, c: float, d: float) -> bool:
	var high := maxf(maxf(a, b), maxf(c, d))
	var deep := high
	for w: float in [a, b, c, d]:
		if w > NO_WATER:
			deep = minf(deep, w)
	return high - deep > STEP_HEIGHT


## Water level near a position, seen from the waterfall. NO_WATER if there is nothing there.
func mirror_around(pos: Vector2, direction: Vector2) -> float:
	for range_m: float in [0.8, 1.3, 1.8]:
		var w := data.water_at(pos + direction * range_m)
		if w > NO_WATER:
			return w
	return NO_WATER


## Invisible walls at the shore. They only block from one side: you can always get out of the water.
func build_blockers() -> void:
	if walls:
		remove_child(walls)
		walls.queue_free()
	walls = null
	if data.water.is_empty():
		return
	var shore := _find_shore()
	walls = _new_blocker(_shore_walls(shore, PackedFloat32Array()))
	terrain._set_water_blocks(terrain.water_blocks)
	if walls:
		_open_bridges(shore)


func _new_blocker(patches: PackedVector3Array) -> StaticBody3D:
	if patches.is_empty():
		return null
	var body := terrain._new_body()
	var shape := CollisionShape3D.new()
	shape.shape = ConcavePolygonShape3D.new()
	(shape.shape as ConcavePolygonShape3D).set_faces(patches)
	body.add_child(shape)
	add_child(body, false, INTERNAL_MODE_BACK)
	return body


## Vertical surface between a and b that only blocks from the "front_side" direction.
func _face(patches: PackedVector3Array, a: Vector2, b: Vector2, bottom: float, top: float, front_side: Vector2) -> void:
	if (b - a).orthogonal().dot(front_side) < 0.0:
		var c := a
		a = b
		b = c
	var a_u := Vector3(a.x, bottom, a.y)
	var a_o := Vector3(a.x, top, a.y)
	var b_u := Vector3(b.x, bottom, b.y)
	var b_o := Vector3(b.x, top, b.y)
	patches.append_array(PackedVector3Array([a_u, b_u, a_o, b_u, b_o, a_o]))


## Traces the line where the water gets deeper than WADING.
## Per segment: start (x, z), end (x, z), direction to the land (x, z), water level.
func _find_shore() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := data.points()
	var h := data.heights
	var w := data.water
	var half := data.size * 0.5
	for z in n - 1:
		if w.slice(z * n, (z + 2) * n).count(NO_WATER) == 2 * n:
			continue
		for x in n - 1:
			var i := z * n + x
			if w[i] == NO_WATER and w[i + 1] == NO_WATER and w[i + n] == NO_WATER and w[i + n + 1] == NO_WATER:
				continue
			for triangle: Array in [[i, i + 1, i + n], [i + 1, i + n + 1, i + n]]:
				var positions: Array[Vector2] = []
				var deep := Vector2.ZERO
				var flat_amount := Vector2.ZERO
				var mirror := NO_WATER
				for e in 3:
					var a: int = triangle[e]
					var b: int = triangle[(e + 1) % 3]
					var ta := maxf(w[a] - h[a], -1.0) - WADING
					var tb := maxf(w[b] - h[b], -1.0) - WADING
					mirror = maxf(mirror, w[a])
					if (ta > 0.0) != (tb > 0.0):
						var pa := Vector2(a % n, a / n) * CELL - Vector2.ONE * half
						var pb := Vector2(b % n, b / n) * CELL - Vector2.ONE * half
						positions.append(pa.lerp(pb, ta / (ta - tb)))
						deep = pa if ta > 0.0 else pb
						flat_amount = pb if ta > 0.0 else pa
				if positions.size() == 2 and positions[0].distance_squared_to(positions[1]) > 0.0001:
					var crosswise := (positions[1] - positions[0]).orthogonal().normalized()
					if crosswise.dot(flat_amount - deep) < 0.0:
						crosswise = -crosswise
					out.append_array(PackedFloat32Array([positions[0].x, positions[0].y, positions[1].x, positions[1].y, crosswise.x, crosswise.y, mirror]))
	return out


func _shore_walls(shore: PackedFloat32Array, heights: PackedFloat32Array) -> PackedVector3Array:
	var patches := PackedVector3Array()
	for i in shore.size() / 7:
		var k := i * 7
		var top := shore[k + 6] + (heights[i] if heights else FACE)
		_face(patches, Vector2(shore[k], shore[k + 1]), Vector2(shore[k + 2], shore[k + 3]), shore[k + 6] - 1.0, top, Vector2(shore[k + 4], shore[k + 5]))
	return patches


## Makes the wall end below jetties and bridges, otherwise you could not get across.
func _open_bridges(shore: PackedFloat32Array) -> void:
	var blocker := walls
	for i in 3: # Jetties and bridges must have arrived in the physics first.
		await get_tree().physics_frame
		if not is_inside_tree() or blocker != walls:
			return
	var space := get_world_3d().direct_space_state
	var heights := PackedFloat32Array()
	heights.resize(shore.size() / 7)
	heights.fill(FACE)
	var open := false
	var except: Array[RID] = [walls.get_rid(), terrain._body.get_rid()]
	if terrain._falls.rock_body:
		except.append(terrain._falls.rock_body.get_rid())
	if terrain.player is CollisionObject3D:
		except.append((terrain.player as CollisionObject3D).get_rid())
	for i in heights.size():
		var k := i * 7
		var pos := Vector3((shore[k] + shore[k + 2]) * 0.5, shore[k + 6], (shore[k + 1] + shore[k + 3]) * 0.5)
		var ray := PhysicsRayQueryParameters3D.create(to_global(pos + Vector3.UP * (FACE + 0.1)), to_global(pos), terrain.collision_mask | terrain.collision_layer, except)
		var hit := space.intersect_ray(ray)
		if hit:
			heights[i] = maxf(to_local(hit.position).y - pos.y - 0.12, -0.5)
			open = true
	if open:
		var shape := walls.get_child(0) as CollisionShape3D
		(shape.shape as ConcavePolygonShape3D).set_faces(_shore_walls(shore, heights))
