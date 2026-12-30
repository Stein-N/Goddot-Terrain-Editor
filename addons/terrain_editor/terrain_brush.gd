@tool
extends "terrain_brush_water.gd"
## Applies brush strokes to a map. Knows neither the editor nor the scene, so it can be tested on its own.
##
## Sequence: begin() -> dab() any number of times or line() or fill_up() once -> finish().
##
## The file is split into three layers: terrain_brush_base.gd holds settings and state, terrain_brush_water.gd everything with
## water, and this one the rest.


const FULL := "This map already uses 16 custom %s, more do not fit. Paint over one of them completely or remove its roads to make room."


static func is_line(w: Tool) -> bool:
	return w in [Tool.RAMP, Tool.ROAD, Tool.ROW, Tool.RIVER]


## Does the brush keep working while the mouse is held down without moving?
static func acts_continuously(w: Tool, shape := Slope.LEDGE) -> bool:
	return w in [Tool.RAISE, Tool.LOWER, Tool.SMOOTH] or (w == Tool.SLOPE and shape in [Slope.BULGE, Slope.STEEPEN])


## Is a single stamp enough with these settings?
func stamps() -> bool:
	return shape != null and stamp_height > 0.0 and active_tool in [Tool.RAISE, Tool.LOWER]


## Why this stroke cannot paint anything, because the map cannot hold any more surfaces or grass models. Otherwise empty.
func full_message(d: TerrainData) -> String:
	if active_tool in [Tool.GROUND, Tool.ROAD] and not reverse and surface >= 0 and not d.has_room_for(surface):
		return FULL % "surfaces"
	if active_tool == Tool.ROAD and curb_kind > 0 and not d.has_room_for_curb(curb_kind):
		return FULL % "curbs"
	if active_tool != Tool.GRASS or reverse or grass_type == null or d.grass_types.has(grass_type) or d.grass_types.size() < Data.GRASS_MAX:
		return ""
	return "A map cannot hold more than %d grass models." % Data.GRASS_MAX


static func tool_of(kind: TerrainLine.Kind) -> Tool:
	return LINE_KINDS.find_key(kind)


func begin(data: TerrainData, pos: Vector2) -> void:
	_d = data
	_patch_area = Vector2.ZERO
	_dragged = PackedVector2Array()
	kinks = PackedVector2Array()
	_open_net = []
	region = Rect2i()
	object_region = Rect2()
	layers_mask = 0
	var slots_before := [data.ground_slots.duplicate(), data.curb_slots.duplicate()]
	if active_tool in [Tool.GROUND, Tool.ROAD] and surface >= 0: # -1 if there is no room, then the stroke does nothing.
		ground = Data.Ground.MEADOW if reverse and active_tool == Tool.GROUND else data.take_ground(surface)
	if active_tool == Tool.ROAD and curb_kind >= 0:
		curb = data.take_curb(curb_kind)
		ground = -1 if curb < 0 else ground
	if active_tool in [Tool.GROUND, Tool.ROAD] and ground >= 8 and not (reverse and active_tool == Tool.GROUND):
		data.ensure_custom_grounds()
		if ground >= 16:
			data.ensure_more_grounds()
	_free_h = PackedFloat32Array()
	_mask = PackedFloat32Array()
	_mask.resize(data.heights.size())
	_target_height = data.height_at(pos)
	_shape_rim = 0
	if shape and active_tool in [Tool.RAISE, Tool.LOWER]:
		var small := BrushShape.for_radius(shape, radius)
		small.convert(Image.FORMAT_RF)
		_shape_rim = small.get_width()
		_shape_values = small.get_data().to_float32_array()
	if active_tool == Tool.PLATEAU:
		# Exactly one step up or down from the clicked ground.
		_target_height = (roundf(_target_height / step_height) + (-1.0 if reverse else 1.0)) * step_height
	elif active_tool == Tool.FLATTEN and not is_nan(fixed_height):
		_target_height = fixed_height
	elif active_tool == Tool.SLOPE:
		_thrust_x = _mask.duplicate()
		_thrust_z = _mask.duplicate()
		if slope == Slope.LEDGE:
			_mask.fill(-INF) # Remembers here how far inside the outline each point lies.
		_slope_noise.seed = 11
	elif active_tool in [Tool.LAKE, Tool.RIVER, Tool.SEA]:
		if active_tool == Tool.RIVER:
			data.ensure_current()
		data.ensure_water()
		_mask_shore = _mask.duplicate()
		# Starting in the water enlarges the lake at the same height.
		var mirror := data.water_at(pos)
		if mirror == Data.NO_WATER and active_tool == Tool.SEA:
			mirror = data.sea_level()
		_shore_high = SHORE
		if _paints_pond():
			var kind := data.water_kind_at(pos)
			_shore_high = Data.pond_edge(kind if Data.is_pond(kind) else Data.pond_kind(pond_clear, pond_edge))
			_upright = Data.is_upright(kind) if Data.is_pond(kind) else pond_upright
			if _upright and not reverse:
				data.ensure_walls()
			if pond_bed == Bed.MUD and not reverse:
				data.ensure_tint()
		_target_height = mirror if mirror > Data.NO_WATER else _target_height - _shore_high
	elif active_tool == Tool.SHORE:
		if data.water:
			data.ensure_water()
		_mask_shore = _mask.duplicate()
	if active_tool == Tool.TINT:
		data.ensure_tint()
	_old = data.snapshot()
	_old.ground_slots = slots_before[0]
	_old.curb_slots = slots_before[1]
	_old_h = _old.heights
	_old_w = _old.water
	_shore = Shore.new(data, _old_h, _old_w, radius) if active_tool == Tool.SHORE else null
	if active_tool in [Tool.FOLIAGE, Tool.ERASER]:
		_mask_foliage = PackedFloat32Array()
		_mask_foliage.resize(data.heights.size())
	_depths_noise.seed = 5
	_depths_noise.fractal_octaves = 2
	if active_tool == Tool.SCATTER:
		_remember_occupied()


## For a stroke across several maps: the height at which "first_index" started applies. dab() or line() comes afterwards.
func follow(first_index: RefCounted, higher := 0.0) -> void:
	_target_height = first_index._target_height + higher
	_shore_high = first_index._shore_high


## Height and water level at a location, as they were before the stroke.
func before_at(pos: Vector2) -> Vector2:
	return Vector2(_old.height_at(pos), _old.water_at(pos))


## Works at once on the rectangle between two corners or, without "angular", the ellipse inside it. Returns the changed
## area. As with the brush, the height is set by the location passed to begin().
func fill_up(a: Vector2, b: Vector2) -> Rect2i:
	if ground < 0:
		return Rect2i()
	var half := ((b - a) * 0.5).abs()
	if minf(half.x, half.y) < Data.CELL:
		return Rect2i()
	_patch_area = half
	radius = minf(half.x, half.y)
	return dab((a + b) * 0.5, 1.0)


## One brush stamp. "dt" is the duration in seconds, returns the changed area.
func dab(pos: Vector2, dt := 0.033) -> Rect2i:
	if ground < 0:
		return Rect2i()
	var edge := 0.0 if active_tool in [Tool.RAISE, Tool.LOWER, Tool.SMOOTH, Tool.FLATTEN, Tool.SHORE] else 0.5
	if active_tool in [Tool.LAKE, Tool.SEA]:
		edge = _embankment()
	elif active_tool == Tool.SLOPE and slope == Slope.LEDGE:
		edge += _fraying() + slope_transition * 2.0
	var half := _patch_area if _patch_area else Vector2.ONE * radius
	var r := _d.region_between(pos - half, pos + half, edge)
	dab_layers = 0
	if not r.has_area():
		return r
	var so_far := layers_mask
	layers_mask = 0
	_release_roads(r)
	# A very small brush fits between the grid points. So that it still has an effect, the nearest point counts for everything
	# that lies in the grid. Objects and decals are still hit exactly.
	var exact := pos
	if radius < Data.CELL * 0.71:
		pos = pos.snapped(Vector2.ONE * Data.CELL)
	match active_tool:
		Tool.RAISE, Tool.LOWER:
			var high := (active_tool == Tool.RAISE) != reverse
			_raise(r, pos, (1.0 if high else -1.0) * (stamp_height if stamps() or _patch_area else LIFT * strength * dt))
		Tool.SMOOTH when _patch_area:
			# About as often as the brush would pass over it. Very large areas less, otherwise it takes seconds.
			for pass_index in clampi(roundi(strength * 24.0), 1, maxi(1500000 / r.get_area(), 4)):
				_smooth(r, pos, 0.6)
		Tool.SMOOTH:
			_smooth(r, pos, clampf(strength * dt * 20.0, 0.0, 1.0))
		Tool.FLATTEN, Tool.PLATEAU:
			_flatten(r, pos)
		Tool.SLOPE:
			_shape_slope(r, pos, dt)
		Tool.GROUND:
			_paint(r, pos, Data.Ground.MEADOW if reverse else ground, strength)
		Tool.GRASS:
			_paint_grass(r, pos, not reverse)
		Tool.ERASER:
			_paint_grass(r, pos, false)
			if also_ground:
				_paint(r, pos, Data.Ground.MEADOW, 1.0)
			_erase_objects(exact)
			_paint_foliage(r, pos, _d.foliage_types, false)
			_erase_decal(exact)
			if also_ground and _d.tint:
				_tones(r, pos, false)
		Tool.LAKE, Tool.SEA:
			_paint_lake(r, pos)
		Tool.SHORE:
			_smooth_shore(r, pos)
		Tool.TINT:
			_tones(r, pos, not reverse)
		Tool.FOLIAGE:
			_paint_foliage(r, pos, foliage_types, not reverse)
		Tool.SCATTER:
			if reverse:
				_erase_objects(exact, scatter_types)
			else:
				_scatter(exact)
		Tool.PLACE:
			_place(exact)
	_hold_roads(r)
	dab_layers = layers_mask
	layers_mask |= so_far
	_remember(r)
	return r


## Roads with a hard edge keep their height. The brush itself does not notice this: it always continues on the ground as it
## alone has shaped it. That way the transition beside the road is the same no matter how often it passes over.
func _release_roads(r: Rect2i) -> void:
	if _free_h.is_empty():
		return
	var n := _d.points()
	for z in range(r.position.y, r.end.y):
		for i in range(z * n + r.position.x, z * n + r.end.x):
			if _old.road_edge[i]:
				_d.heights[i] = _free_h[i]


func _hold_roads(r: Rect2i) -> void:
	if _old.road_edge.is_empty() or not r.has_area() or (_free_h.is_empty() and not layers_mask & Data.Layer.HEIGHT):
		return
	if _free_h.is_empty():
		_free_h = _old_h.duplicate()
	var h := _d.heights
	var n := _d.points()
	for z in range(r.position.y, r.end.y):
		for i in range(z * n + r.position.x, z * n + r.end.x):
			if _old.road_edge[i]:
				_free_h[i] = h[i]
				h[i] = lerpf(h[i], _old_h[i], _protected_height(i))


func _protected_height(i: int) -> float:
	return smoothstep(-Data.EDGE_RANGE, -0.25, Data.edge_distance(_old.road_edge[i]))


## No water on these roads either. Only at the end, because lakes and rivers look at their own water while they are created.
func _keep_roads_dry(r: Rect2i) -> void:
	if _old.road_edge.is_empty() or not layers_mask & Data.Layer.WATER or _d.water.is_empty():
		return
	var n := _d.points()
	r = r.intersection(_d.everything())
	for z in range(r.position.y, r.end.y):
		for i in range(z * n + r.position.x, z * n + r.end.x):
			if _old.road_edge[i] < 128:
				continue
			_d.water[i] = _old_w[i] if _old_w else Data.NO_WATER
			if _old.water_target:
				_d.water_target[i] = _old.water_target[i]
				_d.water_kind[i] = _old.water_kind[i]
			if _old.current_x:
				_d.current_x[i] = _old.current_x[i]
				_d.current_z[i] = _old.current_z[i]
			if _old.tint: # The mud of a pond.
				for c in 4:
					_d.tint[i * 4 + c] = _old.tint[i * 4 + c]


## Finds the point under the mouse on the terrain as it was before the stroke.
## Otherwise the brush chases the ground it is currently raising.
func ray(start: Vector3, direction: Vector3) -> Vector3:
	var now := _d.heights
	_d.heights = _old_h
	var hit := _d.ray(start, direction)
	_d.heights = now
	return hit


## Applies a ramp, road or row along a path.
func line(path: PackedVector2Array) -> Rect2i:
	if ground < 0:
		return Rect2i()
	if path.is_empty():
		return Rect2i()
	path = _closed_up(path)
	if outline and outline.corners:
		kinks = outline.points
	_dragged = _on_map(path)
	for end_point in 2:
		if connections[end_point]:
			partner.append_array(Lines.partner_on(_d.lines, connections[end_point].index, connections[end_point].pos))
			fixed_ends[end_point] = 1
	var r := Rect2i()
	match active_tool:
		Tool.RAMP:
			if path.size() > 1:
				var a := path[0]
				var b := path[-1]
				r = _heights_along(PackedVector2Array([a, b]), PackedFloat32Array([_height(a), _height(b)]), radius, 1.0)
		Tool.ROAD:
			r = _road(path)
		Tool.ROW:
			_set_row(path)
		Tool.RIVER:
			r = _river(path)
	_hold_roads(r)
	_keep_roads_dry(r)
	_remember(r)
	return r


## A river that returns to its start becomes a ring. Rows take care of that themselves, see _connect_row().
func _closed_up(path: PackedVector2Array) -> PackedVector2Array:
	if active_tool == Tool.RIVER and path.size() > 3 and path[0].distance_to(path[-1]) < maxf(0.5, radius * 0.5) and not connections[0] and not connections[1]:
		if _length(path) > radius * 8.0:
			path = path.duplicate()
			path[-1] = path[0]
	return path


## A ring or rectangle keeps the points it was dragged out with instead of the finely divided course.
func _apply_outline(l: TerrainLine) -> void:
	if outline and l.is_closed():
		l.points = outline.points.duplicate()
		l.corners = outline.corners.duplicate()
		l.dragged = PackedVector2Array()


## The piece of a line that lies on this map, up to exactly its border.
func _on_map(path: PackedVector2Array) -> PackedVector2Array:
	var of := 0
	while of < path.size() and not _d.is_on_map(path[of]):
		of += 1
	var until := path.size() - 1
	while until > of and not _d.is_on_map(path[until]):
		until -= 1
	var out := path.slice(of, until + 1)
	var map := Rect2(-Vector2.ONE * _d.size * 0.5, Vector2.ONE * _d.size)
	var corners := PackedVector2Array([map.position, Vector2(map.end.x, map.position.y), map.end, Vector2(map.position.x, map.end.y)])
	for side: Array in [[of - 1, of, 0], [until + 1, until, out.size()]]:
		if side[0] < 0 or side[0] >= path.size() or of >= path.size():
			continue
		for i in 4:
			var at: Variant = Geometry2D.segment_intersects_segment(path[side[1]], path[side[0]], corners[i], corners[(i + 1) % 4])
			if at != null:
				out.insert(0 if side[2] == 0 else out.size(), at)
				break
	return out


## Finishes the stroke. Returns { previous, following }, or {} if nothing changed.
func finish() -> Dictionary:
	if layers_mask == 0:
		return {}
	if _open_net:
		_remember(RiverNetwork.arrange(_d, _open_net[0], _open_net[1], radius, _open_net[2]))
		_open_net = []
	if active_tool in [Tool.LAKE, Tool.SEA]:
		_release_roads(region)
		_shape_bed()
		_hold_roads(region)
		_keep_roads_dry(region)
	elif active_tool == Tool.PLATEAU:
		_release_roads(region)
		_smooth_rim()
		_hold_roads(region)
	elif active_tool == Tool.SHORE:
		var lines := Lines.supplement(_d, _old, region)
		if lines != _d.lines:
			_d.lines = lines
			layers_mask |= Data.Layer.LINES
	elif LINE_KINDS.has(active_tool):
		_remember_line()
	if layers_mask & Data.Layer.HEIGHT and _d.slope_kind and not LINE_KINDS.has(active_tool):
		_continue_slope_texture()
	var following := _d.read(region, layers_mask)
	_d.modified = true
	return { previous = _old.read(region, layers_mask), following = following }


## Records what the stroke changed, so that the line can be edited later.
func _remember_line() -> void:
	if _dragged.size() < 2 or not region.has_area():
		return
	var create_new := Lines.remember(LINE_KINDS[active_tool], self, _dragged, _old, _d, region)
	create_new.connector = connector.duplicate()
	create_new.directions = directions.duplicate()
	_apply_outline(create_new)
	if create_new.height_positions.is_empty() and create_new.ground_positions.is_empty() and create_new.water_positions.is_empty():
		return
	var lines: Array[TerrainLine] = _d.lines.duplicate()
	_knot(lines, create_new)
	lines.append(create_new)
	_d.lines = lines
	layers_mask |= Data.Layer.LINES


## Enters the junctions where the new line attaches.
func _knot(lines: Array[TerrainLine], create_new: TerrainLine) -> void:
	for end_point in 2:
		if connections[end_point] and create_new.points.size() > 1 and create_new.points[-end_point].distance_to(connections[end_point].pos) < 0.02:
			var number_id := Lines.tie(lines, connections[end_point].index, connections[end_point].pos)
			var node_ref := create_new.node_ref.duplicate()
			node_ref.resize(create_new.points.size())
			if number_id and not node_ref.has(number_id):
				node_ref[-end_point] = number_id
				create_new.node_ref = node_ref


## The map as it was before the stroke, with everything that lines change.
func _remember(r: Rect2i) -> void:
	if r.has_area():
		region = region.merge(r) if region.has_area() else r


## How strongly the brush acts at a position: 0 at the edge, 1 toward the center. An area acts equally everywhere, only its
## edge fades out.
func _share(dx: float, dz: float) -> float:
	return clampf(_inner(dx, dz) / maxf(patch_edge, Data.CELL), 0.0, 1.0) if _patch_area else 1.0 - _remote_distance(dx, dz) / radius


#region Heights

func _raise(r: Rect2i, pos: Vector2, lift: float) -> void:
	layers_mask |= Data.Layer.HEIGHT
	var h := _d.heights
	var n := _d.points()
	var half := _d.size * 0.5
	var c := cos(shape_rotation)
	var s := sin(shape_rotation)
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var dx := x * Data.CELL - half - pos.x
			var f: float
			if _shape_rim:
				f = BrushShape.read(_shape_values, _shape_rim, (dx * c - dz * s) / radius, (dx * s + dz * c) / radius)
			else:
				f = _share(dx, dz)
				f = f * f * (3.0 - 2.0 * f) if f > 0.0 else 0.0
			if f <= 0.0:
				continue
			var i := z * n + x
			var create_new := h[i] + lift * f
			if limited: # What is already beyond the limit stays as it is.
				create_new = maxf(h[i], minf(create_new, _target_height)) if lift > 0.0 else minf(h[i], maxf(create_new, _target_height))
			h[i] = create_new


func _smooth(r: Rect2i, pos: Vector2, force: float) -> void:
	layers_mask |= Data.Layer.HEIGHT
	var n := _d.points()
	var half := _d.size * 0.5
	# For large brushes, average more distant neighbors, otherwise it takes forever.
	var range_m := maxi(1, int(radius / Data.CELL / 6.0)) if _patch_area == Vector2.ZERO else 2
	force = minf(force, 0.8) # Without its own value at all, spikes build up from point to point.
	var source := _d.heights.duplicate()
	var h := _d.heights
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		var top := maxi(z - range_m, 0) * n
		var bottom := mini(z + range_m, n - 1) * n
		for x in range(r.position.x, r.end.x):
			var f := _share(x * Data.CELL - half - pos.x, dz)
			if f > 0.0:
				var i := z * n + x
				var average := (source[z * n + maxi(x - range_m, 0)] + source[z * n + mini(x + range_m, n - 1)] + source[top + x] + source[bottom + x]) * 0.25
				if range_m > 1:
					# Waves exactly as long as "range_m" are only seen by the direct neighbor.
					var near := (source[z * n + maxi(x - 1, 0)] + source[z * n + mini(x + 1, n - 1)] + source[maxi(z - 1, 0) * n + x] + source[mini(z + 1, n - 1) * n + x]) * 0.25
					average = (average + near) * 0.5
				h[i] = lerpf(h[i], average, force * minf(f * 2.0, 1.0))


func _flatten(r: Rect2i, pos: Vector2) -> void:
	layers_mask |= Data.Layer.HEIGHT
	var h := _d.heights
	var n := _d.points()
	var half := _d.size * 0.5
	var plateau := active_tool == Tool.PLATEAU
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var dx := x * Data.CELL - half - pos.x
			var f: float
			if plateau:
				f = clampf((radius - _remote_distance(dx, dz)) / Data.CELL + 0.5, 0.0, 1.0)
			elif _patch_area:
				f = smoothstep(0.0, 1.0, _share(dx, dz)) * strength
			else:
				f = clampf(_share(dx, dz) * 3.0, 0.0, 1.0) * strength
			var i := z * n + x
			if f <= _mask[i]:
				continue
			_mask[i] = f
			var old := _old_h[i]
			# A plateau only raises or only lowers, higher terrain stays standing.
			if plateau and (old < _target_height if reverse else old > _target_height):
				continue
			h[i] = lerpf(old, _target_height, f)


## While painting, the plateau jumps up within one cell, which gives stairs and spikes diagonally to the grid.
## After release it gets a calm outline and an even, still steep embankment.
func _smooth_rim() -> void:
	var n := _d.points()
	# The outline is averaged over this distance, in cells. Small and square plateaus should keep their shape.
	var soft := minf(RIM_SOFT * (0.4 if angular else 1.0), radius * 0.35) / Data.CELL
	var suffices := ceili(soft * 2.2)
	var weights := PackedFloat32Array()
	for k in range(-suffices, suffices + 1):
		weights.append(exp(-k * k / (2.0 * soft * soft)))
	# All points around the outline.
	var band := {}
	var broad := suffices + ceili(RIM_WIDE / Data.CELL)
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var i := z * n + x
			var f := _mask[i]
			if not ((f > 0.0 and f < 1.0) or (x < n - 1 and _mask[i + 1] != f) or (z < n - 1 and _mask[i + n] != f)):
				continue
			for dz in range(maxi(z - broad, 0), mini(z + broad, n - 1) + 1):
				for dx in range(maxi(x - broad, 0), mini(x + broad, n - 1) + 1):
					band[dz * n + dx] = 0.0
	# Blur, first lengthwise, then across.
	var lengthwise := {}
	for i: int in band:
		var x := i % n
		for k in range(-suffices, suffices + 1):
			var z := i / n + k
			if z < 0 or z >= n or lengthwise.has(z * n + x):
				continue
			var sum_total := 0.0
			var weight := 0.0
			for j in range(maxi(-suffices, -x), mini(suffices, n - 1 - x) + 1):
				sum_total += _mask[z * n + x + j] * weights[j + suffices]
				weight += weights[j + suffices]
			lengthwise[z * n + x] = sum_total / weight
	for i: int in band:
		var sum_total := 0.0
		var weight := 0.0
		for k in range(maxi(-suffices, -(i / n)), mini(suffices, n - 1 - i / n) + 1):
			sum_total += lengthwise[i + k * n] * weights[k + suffices]
			weight += weights[k + suffices]
		band[i] = sum_total / weight
	# The blurred image gives the distance to the outline, and that gives the embankment. At the top the plateau stays as large as painted.
	var total := Rect2i()
	for i: int in band:
		var old := _old_h[i]
		if old < _target_height if reverse else old > _target_height:
			continue
		var g: float = band[i]
		var incline := Vector2(band.get(i + 1, g) - band.get(i - 1, g), band.get(i + n, g) - band.get(i - n, g)).length() / (2.0 * Data.CELL)
		var inner := (g - 0.5) / maxf(incline, 0.0001)
		var wide := clampf(absf(_target_height - old) * 0.5, Data.CELL, RIM_WIDE) # Low steps stay steep.
		var f := clampf((inner - 0.25) / wide + 1.0, 0.0, 1.0)
		_d.heights[i] = lerpf(old, _target_height, f)
		var pos := Vector2i(i % n, i / n)
		total = total.expand(pos).expand(pos + Vector2i.ONE) if total.has_area() else Rect2i(pos, Vector2i.ONE)
	_remember(total)


func _shape_slope(r: Rect2i, pos: Vector2, dt: float) -> void:
	match slope:
		Slope.LEDGE:
			_draw_protrusion(r, pos)
		Slope.BULGE:
			_bulge_out(r, pos, LIFT * 0.5 * strength * dt * (-1.0 if reverse else 1.0))
		Slope.STEEPEN when not reverse:
			_make_steeper(r, pos, minf(strength * dt * 8.0, 1.0))
		Slope.FISSURE when not reverse:
			_fissure(r, pos)
		_:
			_smooth(r, pos, clampf(strength * dt * 20.0, 0.0, 1.0))


## Level area in the outline of the brush that blends softly into the slope all around. The slope above it stays standing,
## inverted the one below.
func _draw_protrusion(r: Rect2i, pos: Vector2) -> void:
	layers_mask |= Data.Layer.HEIGHT
	var n := _d.points()
	var half := _d.size * 0.5
	var frays := _fraying() * 1.6
	var wide := maxf(slope_transition, Data.CELL)
	_slope_noise.frequency = clampf(0.35 / radius, 0.03, 0.2)
	for z in range(r.position.y, r.end.y):
		var pz := z * Data.CELL - half
		for x in range(r.position.x, r.end.x):
			var px := x * Data.CELL - half
			var inner := radius - _remote_distance(px - pos.x, pz - pos.y) - _slope_noise.get_noise_2d(px, pz) * frays
			var i := z * n + x
			if inner <= _mask[i] or inner <= -wide * 2.0:
				continue
			_mask[i] = inner
			var old := _old_h[i]
			# Soft maximum of slope and area: where the two meet, a cove forms instead of a crease.
			# The steeper the wall, the higher it has to reach to end up equally wide.
			var steep := Vector2(_old_h[z * n + mini(x + 1, n - 1)] - _old_h[z * n + maxi(x - 1, 0)], _old_h[mini(z + 1, n - 1) * n + x] - _old_h[maxi(z - 1, 0) * n + x]).length() / (2.0 * Data.CELL)
			var throat := minf(steep * SLOPE_THROAT, 1.5)
			var round_shape := pow(maxf(throat - absf(old - _target_height), 0.0), 2.0) / (4.0 * throat) if throat > 0.0 else 0.0
			var target := minf(old, _target_height) - round_shape if reverse else maxf(old, _target_height) + round_shape
			# The deeper it goes down, the more room the rounding needs, otherwise it creases on steep walls after all.
			var broad := minf(wide + absf(old - _target_height) * 0.5, wide * 2.0)
			_d.heights[i] = lerpf(old, target, smoothstep(-broad, 0.0, inner))


## The outline of a ledge deviates at most this far from the circle.
func _fraying() -> float:
	return radius * 0.45 * unrest


## Height before the stroke at a position between the grid points.
func _old_height(x: float, z: float) -> float:
	var n := _d.points()
	x = clampf(x, 0.0, n - 1.001)
	z = clampf(z, 0.0, n - 1.001)
	var i := int(z) * n + int(x)
	var fx := x - int(x)
	return lerpf(lerpf(_old_h[i], _old_h[i + 1], fx), lerpf(_old_h[i + n], _old_h[i + n + 1], fx), z - int(z))


## Where it goes downhill overall under the brush, as a direction with length 1. Zero on level ground.
func _downslope(pos: Vector2) -> Vector2:
	const PARTS := 4
	var center := (pos + Vector2.ONE * _d.size * 0.5) / Data.CELL
	var broad := maxf(radius, 1.0) / Data.CELL / PARTS
	var sum_total := Vector2.ZERO
	var weight := 0.0
	for z in range(-PARTS, PARTS + 1):
		for x in range(-PARTS, PARTS + 1):
			sum_total += Vector2(x, z) * _old_height(center.x + x * broad, center.y + z * broad)
			weight += x * x
	var incline := sum_total / (weight * broad * Data.CELL)
	return -incline.normalized() if incline.length() > SLOPE_FROM else Vector2.ZERO


## Moves the slope horizontally. Unlike raising, foot and top edge stay as high as they are.
## Always computed from the state before the stroke, otherwise the slope blurs with every stamp.
func _bulge_out(r: Rect2i, pos: Vector2, broad: float) -> void:
	var down := _downslope(pos)
	if down == Vector2.ZERO:
		return
	layers_mask |= Data.Layer.HEIGHT
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var f := 1.0 - _remote_distance(x * Data.CELL - half - pos.x, dz) / radius
			if f <= 0.0:
				continue
			f = f * f * (3.0 - 2.0 * f)
			var i := z * n + x
			_mask[i] = maxf(_mask[i], f)
			var thrust := (Vector2(_thrust_x[i], _thrust_z[i]) + down * broad * f).limit_length(radius * SLOPE_THRUST * _mask[i])
			_thrust_x[i] = thrust.x
			_thrust_z[i] = thrust.y
			_d.heights[i] = _old_height(x - thrust.x / Data.CELL, z - thrust.y / Data.CELL)


## Pulls everything above the height of the first click up and everything below it down, but never beyond top edge and foot.
## If it went by the center of the brush, every unsteady hand movement would cause a fold.
func _make_steeper(r: Rect2i, pos: Vector2, force: float) -> void:
	layers_mask |= Data.Layer.HEIGHT
	var n := _d.points()
	var half := _d.size * 0.5
	var h := _d.heights
	var foot := INF
	var rim := -INF
	var shares := {}
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var f := 1.0 - _remote_distance(x * Data.CELL - half - pos.x, dz) / radius
			if f > 0.0:
				var i := z * n + x
				shares[i] = f * f * (3.0 - 2.0 * f)
				foot = minf(foot, _old_h[i])
				rim = maxf(rim, _old_h[i])
	var source := h.duplicate()
	for i: int in shares:
		# If the wall is only one cell wide, its foot gets teeth. That is why it stops before that.
		var x := i % n
		var z := i / n
		var incline := Vector2(source[z * n + mini(x + 1, n - 1)] - source[z * n + maxi(x - 1, 0)], source[mini(z + 1, n - 1) * n + x] - source[maxi(z - 1, 0) * n + x]).length() / (2.0 * Data.CELL)
		shares[i] *= 1.0 - smoothstep(SLOPE_STEEP * 0.6, SLOPE_STEEP, incline)
		var create_new: float = h[i] + (h[i] - _target_height) * force * shares[i]
		h[i] = clampf(create_new, minf(foot, h[i]), maxf(rim, h[i]))


## Gullies and ribs in the slope. Level ground stays smooth, because here too things are only moved horizontally.
func _fissure(r: Rect2i, pos: Vector2) -> void:
	var down := _downslope(pos)
	if down == Vector2.ZERO:
		return
	layers_mask |= Data.Layer.HEIGHT
	_slope_noise.frequency = 0.09
	var n := _d.points()
	var half := _d.size * 0.5
	var deep := minf(SLOPE_CRACKS, radius * SLOPE_THRUST) * 1.8 # The noise rarely reaches more than 0.55.
	for z in range(r.position.y, r.end.y):
		var pz := z * Data.CELL - half
		for x in range(r.position.x, r.end.x):
			var px := x * Data.CELL - half
			var f := clampf((1.0 - _remote_distance(px - pos.x, pz - pos.y) / radius) * 2.0, 0.0, 1.0) * strength
			var i := z * n + x
			if f <= _mask[i]:
				continue
			_mask[i] = f
			var thrust := down * _slope_noise.get_noise_2d(px, pz) * deep * f / Data.CELL
			_d.heights[i] = _old_height(x - thrust.x, z - thrust.y)


## Pulls the terrain to the heights "target_value" along the path. "edge" is the width of the embankment.
func _heights_along(path: PackedVector2Array, target_value: PackedFloat32Array, half_width: float, edge: float, edges := PackedFloat32Array()) -> Rect2i:
	layers_mask |= Data.Layer.HEIGHT
	var n := _d.points()
	var half := _d.size * 0.5
	var nearest := PackedFloat32Array()
	nearest.resize(n * n)
	nearest.fill(INF)
	var h := _d.heights
	var total := Rect2i()
	# The road this one attaches to keeps its height. Toward its edge there is a soft transition.
	var protection := {}
	for p in partner:
		var piece := _piece_around(p.path, p.pos, half_width * 2.0 + p.radius + 6.0)
		var about := _d.region_around(p.pos, half_width * 2.0 + p.radius + 6.0)
		for z in range(about.position.y, about.end.y):
			for x in range(about.position.x, about.end.x):
				var dist := _distance_to(piece, Vector2(x * Data.CELL - half, z * Data.CELL - half))
				if dist < p.radius:
					protection[z * n + x] = minf(protection.get(z * n + x, 1.0), smoothstep(p.radius * 0.3, p.radius, dist))
	for s in range(1, path.size()):
		var a := path[s - 1]
		var dist := path[s] - a
		var length2 := maxf(dist.length_squared(), 0.000001)
		var r := _d.region_between(a, path[s], half_width + edge)
		if not r.has_area():
			continue
		total = total.merge(r) if total.has_area() else r
		for z in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var p := Vector2(x * Data.CELL - half, z * Data.CELL - half) - a
				var t := clampf(p.dot(dist) / length2, 0.0, 1.0)
				var e := (p - dist * t).length()
				var i := z * n + x
				if e >= nearest[i] or e >= half_width + edge:
					continue
				nearest[i] = e
				var wide := lerpf(edges[s - 1], edges[s], t) if edges else edge
				var f := 1.0 - smoothstep(half_width, half_width + wide, e)
				if protection:
					f *= protection.get(i, 1.0)
				h[i] = lerpf(_old_h[i], lerpf(target_value[s - 1], target_value[s], t), f)
	return total

#endregion

#region Ground

func _filters_steepness() -> bool:
	return active_tool in [Tool.GROUND, Tool.TINT] and (steepness_from > 0.0 or steepness_to < 90.0)


## 1 where the steepness of the ground lies within the set range, soft at its limits.
func _fits_steepness(x: int, z: int) -> float:
	var n := _d.points()
	var left := maxi(x - 1, 0)
	var right := mini(x + 1, n - 1)
	var top := maxi(z - 1, 0)
	var bottom := mini(z + 1, n - 1)
	var gradient := Vector2((_old_h[z * n + right] - _old_h[z * n + left]) / (right - left), (_old_h[bottom * n + x] - _old_h[top * n + x]) / (bottom - top)) / Data.CELL
	var degree_value := rad_to_deg(atan(gradient.length()))
	var f := 1.0
	if steepness_from > 0.0:
		f = smoothstep(steepness_from - STEEPNESS_SOFT, steepness_from + STEEPNESS_SOFT, degree_value)
	if steepness_to < 90.0:
		f *= 1.0 - smoothstep(steepness_to - STEEPNESS_SOFT, steepness_to + STEEPNESS_SOFT, degree_value)
	return f


func _paint(r: Rect2i, pos: Vector2, target: int, force: float) -> void:
	layers_mask |= Data.Layer.GROUND
	var filters := _filters_steepness()
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var f := clampf(radius - _remote_distance(x * Data.CELL - half - pos.x, dz) + 0.5, 0.0, 1.0) * force
			if filters and f > 0.0:
				f *= _fits_steepness(x, z)
			var i := z * n + x
			if f > _mask[i]:
				_set_ground(i, target, f, _mask, _cover_slope(i, x, z, target, f))


## Lets painted ground cover the rock on a slope. Painted rock, Shift and the eraser expose it again.
## Returns how strongly the ground has to be blended for this: what was under the rock before must not show through.
func _cover_slope(i: int, x: int, z: int, target: int, f: float) -> float:
	var old := _old.slope_coverage[i] / 255.0 if _old.slope_coverage else 0.0
	if reverse or active_tool == Tool.ERASER or target == Data.Ground.ROCK:
		if old > 0.0:
			_d.slope_coverage[i] = roundi(old * (1.0 - f) * 255.0)
		return f
	if not _is_slope(x, z):
		return f
	var create_new := 1.0 - (1.0 - old) * (1.0 - f)
	_d.ensure_coverage()
	_d.slope_coverage[i] = roundi(create_new * 255.0)
	return f / create_new


func _is_slope(x: int, z: int) -> bool:
	var n := _d.points()
	var i := z * n + x
	var h := _old_h[i]
	var crosswise := maxf(absf(_old_h[i - 1] - h) if x > 0 else 0.0, absf(_old_h[i + 1] - h) if x < n - 1 else 0.0)
	var lengthwise := maxf(absf(_old_h[i - n] - h) if z > 0 else 0.0, absf(_old_h[i + n] - h) if z < n - 1 else 0.0)
	return rad_to_deg(atan(sqrt(crosswise * crosswise + lengthwise * lengthwise) / Data.CELL)) > rock_from - SLOPE_OVERPAINTED


## Does a road with a hard edge and the same ground already lie here? Then this one runs on into it without an edge.
func _continues(i: int) -> bool:
	return _old.road_edge and _old.road_edge[i] >= 128 and _old.road_ground[i] == ground


## Records how far inside a road with a hard edge a point lies. Where two of them meet, they become one.
func _set_edge(i: int, inside: float) -> void:
	var create_new := Data.edge_byte(inside)
	if create_new == 0 or (_old.road_edge and _old.road_edge[i] >= 128 and _old.road_ground[i] != ground):
		return
	if create_new > _d.road_edge[i]:
		_d.road_ground[i] = ground
		_d.road_edge[i] = create_new


## Does a point belong to the curb of this road? Where two roads meet, the one it lies deeper in counts, that way no curb runs
## across the mouth.
func _takes_curb(i: int, inside: float) -> bool:
	var deep := _d.road_curb[i * 4 + 1]
	if Data.curb_depth(inside) <= deep:
		return false
	var old := _old.road_edge[i] if _old.road_edge else 0
	if (old >= 128 and _old.road_ground[i] != ground) or (curb == 0 and not hard_edge and (old == 0 or _old.road_ground[i] != ground)):
		return false
	return deep > 0 or old == 0 or (old < 255 and Data.edge_distance(old) < inside)


## Records where a point lies in this road, so that a curb follows it.
func _set_curb(i: int, inside: float, along: float) -> void:
	var create_new := Data.curb_bytes(curb, inside, along, _curb_wide(), curb_height)
	for c in 4:
		_d.road_curb[i * 4 + c] = create_new[c]


## The same with the curb that is already there.
func _continue_curb(i: int, inside: float, along: float) -> void:
	var there := _d.road_curb.slice(i * 4, i * 4 + 4)
	var create_new := Data.curb_bytes(there[0] & 31, inside, along, ((there[3] >> 3) + 1) * Data.CURB_STEP, (there[0] >> 5) * Data.CURB_RISE)
	for c in 4:
		_d.road_curb[i * 4 + c] = create_new[c]


## The stones are counted around the road, on one side forward and on the other one back. That way they go on in the same direction at
## every junction. In a bend the outside is longer than the inside, so each side is measured along the middle of its own curb.
func _measure_curb(path: PackedVector2Array, closed: bool) -> void:
	var reach := radius - _curb_wide() * 0.5
	var turns := PackedFloat32Array() # At each point of the course, above 0 to the right.
	turns.resize(path.size())
	for k in range(0 if closed else 1, path.size() - 1):
		turns[k] = path[k - 1 if k else -2].direction_to(path[k]).angle_to(path[k].direction_to(path[k + 1]))
	turns[-1] = turns[0]
	var from: Array[PackedFloat32Array] = [PackedFloat32Array([0.0]), PackedFloat32Array([0.0])] # For each side and section where it starts.
	for side in 2:
		var hand := 1.0 - side * 2.0
		for s in range(1, path.size()):
			var inner := tan(maxf(turns[s - 1] * hand, 0.0) * 0.5) + tan(maxf(turns[s] * hand, 0.0) * 0.5)
			from[side].append(from[side][-1] + maxf(path[s - 1].distance_to(path[s]) - reach * inner, 0.0) + reach * maxf(-turns[s] * hand, 0.0))
	var tile := _curb_tile()
	var fit := func(length: float) -> float: return maxf(roundf(length / tile), 1.0) * tile / length if tile and length > 0.0 else 1.0 # A whole number of tiles.
	var around := from[0][-1] + from[1][-1] + TAU * reach
	_curb_course = { path = path, turns = turns, from = from, reach = reach, back = 0.0 if closed else from[0][-1] + from[1][-1] + PI * reach,
			scale = [fit.call(from[0][-1]), fit.call(from[1][-1])] if closed else [fit.call(around), fit.call(around)] }


## How far along the curb a location beside this section of the course lies.
func _curb_way(s: int, pos: Vector2) -> float:
	var c := _curb_course
	var a: Vector2 = c.path[s - 1]
	var length: float = a.distance_to(c.path[s])
	var forward: Vector2 = a.direction_to(c.path[s])
	var side := 0 if forward.cross(pos - a) >= 0.0 else 1
	var hand := 1.0 - side * 2.0
	var outward := Vector2(-forward.y, forward.x) * hand
	var t := (pos - a).dot(forward)
	var off := absf((pos - a).dot(outward))
	var way: float = c.from[side][s - 1]
	if t < 0.0: # Around the outside of a bend or around the end of the road.
		way += c.reach * atan2(t, off)
	else:
		var before := tan(maxf(c.turns[s - 1] * hand, 0.0) * 0.5)
		var after := tan(maxf(c.turns[s] * hand, 0.0) * 0.5)
		way += clampf((t - off * before) / maxf(length - off * (before + after), 0.01), 0.0, 1.0) * maxf(length - c.reach * (before + after), 0.0)
		way += c.reach * atan2(maxf(t - length, 0.0), off)
	return c.scale[side] * (c.back - way if side else way)


## The same for the nearest section.
func _curb_way_beside(pos: Vector2) -> float:
	var path: PackedVector2Array = _curb_course.path
	var nearest := 1
	for s in range(2, path.size()):
		if Geometry2D.get_closest_point_to_segment(pos, path[s - 1], path[s]).distance_squared_to(pos) < Geometry2D.get_closest_point_to_segment(pos, path[nearest - 1], path[nearest]).distance_squared_to(pos):
			nearest = s
	return _curb_way(nearest, pos)


## How long a tile of the curb is, 0 if unknown. The same calculation as in terrain.gdshader.
func _curb_tile() -> float:
	return Data.CURB_ROUND / maxf(roundf(Data.CURB_ROUND / (_curb_wide() * curb_ratio)), 1.0) if curb and curb_ratio > 0.0 else 0.0


## A curb leaves at least 40 % of the road free.
func _curb_wide() -> float:
	return minf(curb_width, radius * CURB_SHARE)


## If a slope grows through a stroke, the new part gets its texture. Otherwise the default would suddenly appear there.
func _continue_slope_texture() -> void:
	var n := _d.points()
	var r := region.grow(Slopes.JUMP).intersection(_d.everything())
	var steep := Slopes.steep_items(_d.heights, n, r, rock_from)
	var was_steep := Slopes.steep_items(_old_h, n, r, rock_from)
	var wide := r.size.x
	var open := PackedInt32Array() # Positions in the section from which it continues.
	var k := steep.find(1)
	while k >= 0:
		if _d.slope_kind[(r.position.y + k / wide) * n + r.position.x + k % wide]:
			open.append(k)
		k = steep.find(1, k + 1)
	var create_new := PackedInt32Array()
	var spot := 0
	# First over everything that has just become steep, then another fringe all around as in terrain_slopes.gd.
	for ring in Slopes.FRINGE + 1:
		if ring == 1:
			open = create_new.duplicate()
			spot = 0
		var end_point := open.size()
		while spot < (open.size() if ring == 0 else end_point):
			var i := open[spot]
			spot += 1
			var x := i % wide
			var z := i / wide
			var kind := _d.slope_kind[(r.position.y + z) * n + r.position.x + x]
			for nz in range(maxi(z - 1, 0), mini(z + 1, r.size.y - 1) + 1):
				for nx in range(maxi(x - 1, 0), mini(x + 1, wide - 1) + 1):
					var j := nz * wide + nx
					var target := (r.position.y + nz) * n + r.position.x + nx
					if _d.slope_kind[target] or was_steep[j] or (ring == 0) != (steep[j] == 1):
						continue
					_d.slope_kind[target] = kind
					open.append(j)
					create_new.append(j)
	if create_new:
		_remember(r)
		layers_mask |= Data.Layer.GROUND


func _paint_grass(r: Rect2i, pos: Vector2, on: bool) -> void:
	layers_mask |= Data.Layer.GRASS
	var shape := Data.as_grass_bytes(Vector4(grass_tuft, grass_height, grass_width, grass_blades))
	if on and (_d.grass_shape or shape != Data.as_grass_bytes(Data.DEFAULT_GRASS)):
		_d.ensure_grass_shape()
	else:
		shape.clear()
	var kind := -1
	if on and (grass_type or _d.grass_kind):
		_d.ensure_grass_kind()
		kind = _d.grass_index(grass_type)
		if kind < 0:
			return
	var b := _d.ground_b
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			if _remote_distance(x * Data.CELL - half - pos.x, dz) <= radius:
				if on and (_old.road_edge and Data.edge_distance(_old.road_edge[z * n + x]) > 0.0 or only_suitable and _d.is_path(z * n + x)):
					continue
				b[(z * n + x) * 4 + 3] = 255 if on else 0
				if kind >= 0:
					_d.grass_kind[z * n + x] = kind
				if shape:
					for c in 4:
						_d.grass_shape[(z * n + x) * 4 + c] = shape[c]


## Brings a road to the height of its connectors at its ends, and at junctions to that of the road already
## there. After a few meters it lies on the ground again.
func _raise_ends(path: PackedVector2Array, target_value: PackedFloat32Array, higher: PackedFloat32Array) -> PackedFloat32Array:
	const MAX_COUNT := 4.0 # More than that would not be a doorstep but a balcony.
	const BROAD := 4.0
	var closed := TerrainLine.closes(path)
	var targets: Array[Array] = []
	for end_point in 2:
		if is_finite(ends_height[end_point]):
			targets.append([0 if end_point == 0 else path.size() - 1, ends_height[end_point], 0.0])
	for p in partner:
		var spot := 0
		for i in path.size():
			if path[i].distance_squared_to(p.pos) < path[spot].distance_squared_to(p.pos):
				spot = i
		targets.append([spot, _height(p.pos), p.radius])
	for target in targets:
		var spot: int = target[0]
		var dist: float = target[1] - target_value[spot] - (higher[spot] if higher else 0.0)
		if (absf(dist) > MAX_COUNT and target[2] == 0.0) or absf(dist) < 0.005:
			continue
		if higher.is_empty():
			higher.resize(path.size())
		var outflow := maxf(BROAD, absf(dist) * 5.0)
		for direction: int in [-1, 1]:
			var way := 0.0
			var k := spot if direction > 0 else spot - 1
			while (k >= 0 and k < path.size()) or closed:
				if closed: # Continues across the seam, but not all the way round.
					if absi(k - spot) >= path.size() / 2:
						break
					way += path[posmod(k, path.size() - 1)].distance_to(path[posmod(k - direction, path.size() - 1)]) if k != spot else 0.0
					higher[posmod(k, path.size() - 1)] += dist * (1.0 - smoothstep(target[2], target[2] + outflow, way))
					k += direction
					continue
				if k != spot:
					way += path[k].distance_to(path[k - direction])
				higher[k] += dist * (1.0 - smoothstep(target[2], target[2] + outflow, way))
				k += direction
		if closed:
			higher[-1] = higher[0]
	return higher


func _road(path: PackedVector2Array) -> Rect2i:
	var r := Rect2i()
	if path.size() == 1:
		path = PackedVector2Array([path[0], path[0] + Vector2(0.01, 0)])
	var more := Lines.swing(radius, irregular)
	if more > 0.0:
		_edge_noise.seed = 11 + irregular_shape
		_edge_noise.frequency = 0.11
		_edge_noise.fractal_octaves = 2
		_edge_noise.fractal_lacunarity = 3.0 # Wide arcs with small jags on top. Stronger ones would come loose as separate patches.
		_edge_noise.fractal_gain = 0.3
	if road_flatten:
		# Smooth heights along the middle: this naturally turns a terrain step into a ramp.
		path = _with_end(distribute(path, 0.5), path[-1])
		var target_value := PackedFloat32Array()
		for p in path:
			target_value.append(_height(p))
		for pass_index in 3:
			target_value = _average_out(target_value, 5, TerrainLine.closes(path))
		# Only after smoothing, otherwise a moved point would pull its neighbors along.
		var higher := _raise_ends(path, target_value, TerrainLine.lift_along(path, lift_points, lift))
		var edges := PackedFloat32Array()
		var widest := EMBANKMENT
		for i in higher.size():
			target_value[i] += higher[i]
			# High embankments and deep cuttings blend out wider.
			edges.append(clampf(EMBANKMENT + (absf(higher[i]) - 0.5) * 1.3, EMBANKMENT, SHORE_SLOPE))
			widest = maxf(widest, edges[-1])
		r = _heights_along(path, target_value, radius + 0.25 + more, widest, edges)
	layers_mask |= Data.Layer.GROUND
	var beside := 0.5
	var hard := hard_edge or curb > 0
	if hard:
		_d.ensure_road_edges()
		beside = Data.EDGE_RANGE
	if curb:
		_d.ensure_road_curbs()
	var closed := TerrainLine.closes(path)
	if curb:
		_measure_curb(path, closed)
	for p in partner:
		p.broad = (radius + more + p.radius) * 2.0 + 4.0
		p.piece = _piece_around(p.path, p.pos, p.broad + 2.0)
		var custom_items := _arms(_piece_around(path, p.pos, 6.0), p.pos)
		var other := _arms(p.piece, p.pos)
		p.blocker = Vector2.ZERO
		if custom_items.size() == 1 and other.size() == 2 and other[0].dot(other[1]) < -0.5:
			p.blocker = custom_items[0]
			p.crosswise = (other[1] - other[0]).orthogonal()
			p.crosswise *= signf(p.crosswise.dot(custom_items[0]))
	for p in partner:
		var corner := _round_corners(path, p)
		r = r.merge(corner) if r.has_area() and corner.has_area() else r
	var n := _d.points()
	var half := _d.size * 0.5
	for s in range(1, path.size()):
		var part := _d.region_between(path[s - 1], path[s], radius + beside + more)
		if not part.has_area():
			continue
		r = r.merge(part) if r.has_area() else part
		for z in range(part.position.y, part.end.y):
			for x in range(part.position.x, part.end.x):
				var p := Vector2(x * Data.CELL - half, z * Data.CELL - half)
				var on_it := Geometry2D.get_closest_point_to_segment(p, path[s - 1], path[s])
				var e := p.distance_to(on_it)
				if e >= radius + beside + more:
					continue
				var dist := e
				if more > 0.0 and e > radius - 0.5 - more:
					e -= more * _edge_offset(p, path, s)
				if _d.road_curb and _takes_curb(z * n + x, radius - e):
					_set_curb(z * n + x, radius - e, _curb_way(s, p) if curb else 0.0)
				var f := clampf(radius - e + 0.5, 0.0, 1.0)
				if partner and (f > _mask[z * n + x] or hard):
					var free_slot := _next_to_partner(p)
					f = minf(f, free_slot)
					if hard and free_slot < 1.0 and not _continues(z * n + x):
						e = maxf(e, radius + 0.5 - free_slot)
				if hard:
					_set_edge(z * n + x, radius - e)
				_set_ground(z * n + x, ground, f, _mask)
	return r


## Rounds off the corners between this road and another one.
func _round_corners(path: PackedVector2Array, p: Dictionary) -> Rect2i:
	var arc := clampf(minf(radius, p.radius) * 2.5, 1.5, 6.0)
	var broad: float = (radius + p.radius + arc) * 2.0
	var here := _piece_around(path, p.pos, broad)
	var there := _piece_around(p.path, p.pos, broad)
	var out := Rect2i()
	for u in _arms(here, p.pos):
		for v in _arms(there, p.pos):
			var corner := _corner(here, there, p, u, v, arc) if absf(u.cross(v)) > 0.15 else {} # Otherwise both continue in the same direction.
			if corner and corner.center.distance_to(p.pos) < broad:
				var r := _fill_corner(corner, p.pos, here, there)
				out = out.merge(r) if out.has_area() else r
	return out


## The circle that touches both roads in the angle between the directions "u" and "v": its center, its radius, in which direction it
## touches this road and how far it turns until it touches the other one. Empty if there is none.
func _corner(here: PackedVector2Array, there: PackedVector2Array, p: Dictionary, u: Vector2, v: Vector2, arc: float) -> Dictionary:
	var half := absf(u.angle_to(v)) * 0.5
	var widest := maxf(radius, p.radius)
	var rounding := minf(arc * minf(absf(u.cross(v)) * 1.3, 1.0), widest * 2.0 + 3.0 - widest / tan(half)) * tan(half)
	rounding = maxf(rounding, widest * 0.4) # At an acute angle it stays small so as not to reach far out, but never becomes a spike.
	var center: Vector2 = p.pos + (u + v).normalized() * (rounding + widest) / sin(half)
	for k in 20: # Roads can bend, so it is moved until it fits.
		var a := center - _nearest_on(here, center)
		var b := center - _nearest_on(there, center)
		var gap := Vector2(radius + rounding - a.length(), p.radius + rounding - b.length())
		if gap.length() < 0.005:
			return { center = center, rounding = rounding, from = -a.normalized(), turn = a.angle_to(b) }
		a = a.normalized()
		b = b.normalized()
		var big := a.cross(b)
		if absf(big) < 0.05:
			break
		center += Vector2(gap.x * b.y - gap.y * a.y, gap.y * a.x - gap.x * b.x) / big
	return {}


func _fill_corner(corner: Dictionary, crossing: Vector2, here: PackedVector2Array, there: PackedVector2Array) -> Rect2i:
	var center: Vector2 = corner.center
	var rounding: float = corner.rounding
	var turn: float = corner.turn
	var stones := _stones_around(corner) if _d.road_curb else {}
	var area := Rect2(center, Vector2.ZERO).expand(crossing).expand(center + corner.from * rounding).expand(center + corner.from.rotated(turn) * rounding)
	var r := _d.region_between(area.position, area.end, 1.0)
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var pos := Vector2(x * Data.CELL - half, z * Data.CELL - half)
			var outside := rounding - pos.distance_to(center)
			var angle: float = corner.from.angle_to(pos - center) * signf(turn)
			if angle < 0.0 or angle > absf(turn) or outside > Data.EDGE_RANGE:
				continue
			if [here, there].any(func(road: PackedVector2Array) -> bool:
				var middle := _nearest_on(road, pos)
				return (pos - middle).dot(center - middle) < 0.0): # On the other half of the road, where another edge is closer.
				continue
			var free_slot := _next_to_partner(pos)
			if stones and _takes_curb(z * n + x, -outside):
				var share := angle / absf(turn)
				if share > 0.5 and _d.road_curb[(z * n + x) * 4] and stones.differs: # Each of two different curbs goes on to the middle of the corner.
					_continue_curb(z * n + x, -outside, stones.until - stones.other * stones.length * (1.0 - share))
				else:
					_set_curb(z * n + x, -outside, stones.from + (stones.own * stones.length + stones.stretch) * share)
			if hard_edge or curb:
				_set_edge(z * n + x, minf(-outside, free_slot - 0.5) if free_slot < 1.0 and not _continues(z * n + x) else -outside)
			_set_ground(z * n + x, ground, minf(clampf(0.5 - outside, 0.0, 1.0), free_slot), _mask)
	return r


## How the stones of a curb go around a corner: how long the way along the middle of the curb is, where they are at this road and at the
## other one, and in which direction they are counted there.
func _stones_around(corner: Dictionary) -> Dictionary:
	var middle: float = corner.rounding + _curb_wide() * 0.5
	var start: Vector2 = corner.center + corner.from * middle
	var end_point: Vector2 = corner.center + corner.from.rotated(corner.turn) * middle
	var ahead: Vector2 = corner.from.orthogonal() * -signf(corner.turn)
	var out := { length = middle * absf(corner.turn), from = 0.0, own = 1.0, until = 0.0, other = 1.0, stretch = 0.0, differs = false }
	if curb:
		out.from = _curb_way_beside(start)
		out.own = signf(out.from - _curb_way_beside(start - ahead))
	var there := _d._nearest_point(end_point)
	var until := _curb_way_at(end_point)
	var further := _curb_way_at(end_point + ahead.rotated(corner.turn))
	if is_nan(until) or is_nan(further) or _d.road_ground[there] != ground: # Another surface keeps its own edge.
		return out
	out.until = until
	out.other = signf(wrapf(further - out.until, -Data.CURB_ROUND * 0.5, Data.CURB_ROUND * 0.5))
	var own := Data.curb_bytes(curb, 0.0, 0.0, _curb_wide(), curb_height)
	out.differs = _d.road_curb[there * 4] != own[0] or _d.road_curb[there * 4 + 3] >> 3 != own[3] >> 3
	var tile := _curb_tile()
	if tile and not out.differs: # Stretched a little, so that a whole number of tiles fits in between.
		out.stretch = wrapf(out.until - out.from - out.own * out.length, -tile * 0.5, tile * 0.5)
	return out


## How far along its road the curb at this location lies, NAN without one.
func _curb_way_at(pos: Vector2) -> float:
	var g := (pos + Vector2.ONE * _d.size * 0.5) / Data.CELL
	var n := _d.points()
	var e := Vector2i(g.floor())
	if e.x < 0 or e.y < 0 or e.x > n - 2 or e.y > n - 2:
		return NAN
	var c := _d.road_curb
	var first := (e.y * n + e.x) * 4
	var out := 0.0
	var before := 0.0
	for k in 4:
		var i := first + (k % 2 + k / 2 * n) * 4
		if c[i] == 0 or c[i] != c[first]:
			return NAN
		var way := (c[i + 2] + (c[i + 3] & 7) * 256) / 64.0
		before = way if k == 0 else before
		var share := Vector2(g.x - e.x if k % 2 else 1.0 - g.x + e.x, g.y - e.y if k / 2 else 1.0 - g.y + e.y)
		out += wrapf(way - before, -Data.CURB_ROUND * 0.5, Data.CURB_ROUND * 0.5) * share.x * share.y
	return before + out


## The piece of a course around a location on it. The location itself is a point in it.
static func _piece_around(path: PackedVector2Array, pos: Vector2, broad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(1, path.size()):
		var dist := Geometry2D.get_closest_point_to_segment(pos, path[i - 1], path[i]).distance_to(pos)
		if dist < broad:
			if out.is_empty() or out[-1] != path[i - 1]:
				out.append(path[i - 1])
			if dist < 0.02 and not out.has(pos) and path[i] != pos:
				out.append(pos)
			out.append(path[i])
	return out


static func _distance_to(path: PackedVector2Array, pos: Vector2) -> float:
	return _nearest_on(path, pos).distance_to(pos)


static func _nearest_on(path: PackedVector2Array, pos: Vector2) -> Vector2:
	var out := Vector2.INF
	for i in range(1, path.size()):
		var here := Geometry2D.get_closest_point_to_segment(pos, path[i - 1], path[i])
		out = here if here.distance_squared_to(pos) < out.distance_squared_to(pos) else out
	return out


## Where a course continues from this location## Where a course continues from this location: one direction at its end## Where a course continues from this location: one direction at its end, two in the middle.
static func _arms(path: PackedVector2Array, pos: Vector2) -> PackedVector2Array:
	var spot := 0
	for i in path.size():
		if path[i].distance_squared_to(pos) < path[spot].distance_squared_to(pos):
			spot = i
	var out := PackedVector2Array()
	for step_size: int in [-1, 1]:
		var k := spot
		while k + step_size >= 0 and k + step_size < path.size() and path[k].distance_to(pos) < 2.0:
			k += step_size
		if path[k].distance_to(pos) > 0.6:
			out.append((path[k] - pos).normalized())
	return out


## 0 on a road this one attaches to, 1 beside it. That way the other keeps its surface. This road's own extends under the
## other's edge, so that no grass shows through in between.
func _next_to_partner(pos: Vector2) -> float:
	var f := 1.0
	for p in partner:
		if pos.distance_to(p.pos) < p.broad:
			f = minf(f, clampf(_distance_to(p.piece, pos) - p.radius + 1.0, 0.0, 1.0))
			# If it only joins, it does not stick out on the other side.
			if p.blocker and (pos - p.pos).dot(p.blocker) < 0.0 and (pos - p.pos).dot(p.crosswise) < 0.0:
				f = 0.0
	return f


## How far the edge of an irregular road shifts outward (1) or inward (-1) here. It depends on the location on the map: moving
## a point changes the edge only there. Left and right differ, otherwise only the width would vary.
func _edge_offset(p: Vector2, path: PackedVector2Array, s: int) -> float:
	const SIDE := Vector2(311.0, 173.0)
	var crosswise := (path[s] - path[s - 1]).normalized().cross(p - path[s]) / radius
	var left := _edge_noise.get_noise_2dv(p)
	var right := _edge_noise.get_noise_2dv(p + SIDE)
	var out := clampf(lerpf(left, right, smoothstep(-0.7, 0.7, crosswise)) * 2.2, -1.0, 1.0)
	for end_point in connector.size(): # In front of a door it has its full width.
		if connector[end_point]:
			out *= smoothstep(radius, radius + 4.0, p.distance_to(path[-end_point]))
	for other in partner: # Likewise at junctions.
		out *= smoothstep(other.radius, other.radius + 4.0, p.distance_to(other.pos))
	return out

#endregion

#region Objects

func _set_row(path: PackedVector2Array) -> void:
	if type == null or type.scenes.is_empty():
		return
	var create_new := PackedFloat32Array()
	var chain := type.kind == TerrainObjectType.Kind.CHAIN
	if chain:
		path = _connect_row(path)
	var length_m := _length(path)
	if chain:
		if length_m < spacing * 0.5:
			_item(create_new, path[0], 0.0, spacing)
		else:
			for side in _sides(path):
				# Round up: the parts are compressed at most, never stretched apart.
				var way := _length(side)
				var points := distribute(side, way / maxf(ceilf(way / spacing - 0.05), 1.0))
				for s in range(1, points.size()):
					var dist := points[s] - points[s - 1]
					_item(create_new, (points[s] + points[s - 1]) * 0.5, dist.angle(), dist.length())
	elif TerrainLine.closes(path):
		for row in rows:
			_plant_ring(create_new, _displace(path, (row - (rows - 1) * 0.5) * spacing), 0.5 if row % 2 == 1 else 0.0)
	else:
		for row in rows:
			var line_ := _displace(path, (row - (rows - 1) * 0.5) * spacing)
			var points := distribute(line_, spacing)
			if row % 2 == 1 and points.size() > 1:
				# Every second row is staggered, which looks denser and more natural.
				for s in points.size() - 1:
					points[s] = (points[s] + points[s + 1]) * 0.5
				points.remove_at(points.size() - 1)
			for p in points:
				_plant(create_new, p)
	if create_new:
		_attach_ends(type, create_new)
	if create_new and chain:
		var lines: Array[TerrainLine] = _d.lines.duplicate()
		lines.append(Lines.remember_row(type, spacing, _on_map(path) if length_m >= spacing * 0.5 else PackedVector2Array(), create_new))
		lines[-1].connector = connector.duplicate()
		lines[-1].directions = directions.duplicate()
		var newly_found: TerrainLine = lines.pop_back()
		_apply_outline(newly_found)
		_knot(lines, newly_found)
		lines.append(newly_found)
		_d.lines = lines
		layers_mask |= Data.Layer.LINES


## Places a single plant or object roughly here.
func _plant(create_new: PackedFloat32Array, pos: Vector2) -> void:
	var dist := Vector2.from_angle(_randomness.randf() * TAU) * _randomness.randf() * type.offset * spacing
	_item(create_new, pos + dist, _randomness.randf() * TAU if type.random_rotation else 0.0, 1.0)


## Plants all the way round, evenly spaced across the seam. "offset" shifts everything by this fraction of the spacing.
func _plant_ring(create_new: PackedFloat32Array, path: PackedVector2Array, offset: float) -> void:
	var length_m := _length(path)
	var amount := maxi(roundi(length_m / spacing), 1)
	var way := 0.0
	var k := 0
	for s in range(1, path.size()):
		var piece := path[s].distance_to(path[s - 1])
		while k < amount and (k + offset) * length_m / amount < way + piece:
			_plant(create_new, path[s - 1].lerp(path[s], ((k + offset) * length_m / amount - way) / piece))
			k += 1
		way += piece


## The pieces of a row between its corners. Without corners it is a single one.
func _sides(path: PackedVector2Array) -> Array[PackedVector2Array]:
	if kinks.is_empty() or not TerrainLine.closes(path):
		return [path]
	var at := PackedInt32Array()
	for i in path.size() - 1:
		for p in kinks:
			if p.distance_to(path[i]) < 0.01:
				at.append(i)
				break
	if at.is_empty():
		return [path]
	path = _rotated(path, at[0]) # Otherwise the seam would divide a side.
	var out: Array[PackedVector2Array] = []
	for k in at.size():
		var until := at[k + 1] - at[0] if k + 1 < at.size() else path.size() - 1
		out.append(path.slice(at[k] - at[0], until + 1))
	return out


## Starting or stopping near the end of a row extends it. If the stroke meets itself, it closes.
func _connect_row(path: PackedVector2Array) -> PackedVector2Array:
	if TerrainLine.closes(path):
		return path # A ring has no ends.
	path = path.duplicate()
	var range_m := clampf(spacing * 0.6, 0.4, 1.2)
	var index := _d.types.find(type)
	var list := _d.objects[index] if index >= 0 else PackedFloat32Array()
	for spot: int in [0, path.size() - 1]:
		if (connector.size() == 2 and connector[int(spot > 0)]) or fixed_ends[int(spot > 0)]:
			continue # This end is already attached to a connector or a junction.
		var next_item := range_m
		var here := path[spot]
		for i in range(0, list.size(), Data.STEP_SIZE):
			var half := Vector2.from_angle(list[i + 2]) * list[i + 4] * 0.5
			for end_point: Vector2 in [Vector2(list[i], list[i + 1]) - half, Vector2(list[i], list[i + 1]) + half]:
				if end_point.distance_to(here) < next_item:
					next_item = end_point.distance_to(here)
					path[spot] = end_point
	var length_m := 0.0
	for s in range(1, path.size()):
		length_m += path[s - 1].distance_to(path[s])
	if length_m > spacing * 3.0 and connector.is_empty() and fixed_ends == Vector2i.ZERO and path[0].distance_to(path[-1]) < range_m:
		path[-1] = path[0]
	return path


func _attach_ends(what: TerrainObjectType, create_new: PackedFloat32Array) -> void:
	var index := _d.types.find(what)
	if index < 0:
		_d.types.append(what)
		_d.objects.append(PackedFloat32Array())
		index = _d.types.size() - 1
	var list := _d.objects[index].duplicate()
	list.append_array(create_new)
	_d.objects[index] = list
	layers_mask |= Data.Layer.OBJECTS


func _item(create_new: PackedFloat32Array, pos: Vector2, rotation: float, lengthwise: float) -> void:
	if not _d.is_on_map(pos):
		return
	# Do not place twice on the same spot.
	var index := _d.types.find(type)
	if index >= 0:
		var free_slot := spacing * (0.4 if fixed_ends == Vector2i.ZERO else 0.1) # At a junction, parts stand close together.
		var list := _d.objects[index]
		for i in range(0, list.size(), Data.STEP_SIZE):
			if absf(list[i] - pos.x) < free_slot and absf(list[i + 1] - pos.y) < free_slot:
				return
	var size := _randomness.randf_range(type.scale_min, type.scale_max)
	var model := _randomness.randi() % 10000 # Only reduced to the number of models when displayed.
	if create_new.size() < row_model.size():
		size = row_model[create_new.size() + 3]
		model = int(row_model[create_new.size() + 5])
	create_new.append_array(PackedFloat32Array([pos.x, pos.y, rotation, size, lengthwise, model]))
	_remember_object(pos)


## Places a single object exactly here or, inverted, removes the nearest one of its kind.
func _place(pos: Vector2) -> void:
	if reverse:
		var spot := nearest_object(_d, pos, type)
		if spot.x >= 0:
			var list := _d.objects[spot.x]
			_remember_object(Vector2(list[spot.y], list[spot.y + 1]))
			_d.objects[spot.x] = list.slice(0, spot.y) + list.slice(spot.y + Data.STEP_SIZE)
			layers_mask |= Data.Layer.OBJECTS
	elif type and type.scenes and _d.is_on_map(pos):
		_attach_ends(type, PackedFloat32Array([pos.x, pos.y, placed_rotation, placed_scale, 1.0, placed_model]))
		_remember_object(pos)


## The nearest single object within reach from the same category as "like": number of the type and position in its list,
## (-1, -1) without a hit.
static func nearest_object(d: TerrainData, pos: Vector2, like: TerrainObjectType) -> Vector2i:
	var out := Vector2i(-1, -1)
	var next := GRIP
	for index in d.types.size():
		var here := d.types[index]
		if like == null or here == null or here.kind != TerrainObjectType.Kind.SINGLE or here.group() != like.group():
			continue
		for i in range(0, d.objects[index].size(), Data.STEP_SIZE):
			var dist := Vector2(d.objects[index][i], d.objects[index][i + 1]).distance_to(pos)
			if dist < next:
				next = dist
				out = Vector2i(index, i)
	return out


func _remember_object(pos: Vector2) -> void:
	var r := Rect2(pos, Vector2.ZERO).grow(0.1)
	object_region = object_region.merge(r) if object_region.has_area() else r


## Without "only" all types in the circle disappear.
func _erase_objects(pos: Vector2, only: Array[TerrainObjectType] = []) -> void:
	for index in _d.objects.size():
		if only and not only.has(_d.types[index]):
			continue
		var list := _d.objects[index]
		var remains := PackedFloat32Array()
		for i in range(0, list.size(), Data.STEP_SIZE):
			if _remote_distance(list[i] - pos.x, list[i + 1] - pos.y) > radius:
				remains.append_array(list.slice(i, i + Data.STEP_SIZE))
			else:
				_remember_object(Vector2(list[i], list[i + 1]))
		if remains.size() != list.size():
			_d.objects[index] = remains
			layers_mask |= Data.Layer.OBJECTS

#endregion

#region Scattering

func _cell(pos: Vector2) -> Vector2i:
	return Vector2i(pos.floor())


func _remember_occupied() -> void:
	_occupied.clear()
	for index in _d.objects.size():
		var list := _d.objects[index]
		for i in range(0, list.size(), Data.STEP_SIZE):
			_occupy(Vector2(list[i], list[i + 1]), _d.types[index])


func _occupy(pos: Vector2, what: TerrainObjectType) -> void:
	var z := _cell(pos)
	if not _occupied.has(z):
		_occupied[z] = []
	_occupied[z].append([pos, what])


## Scatters the chosen types with a minimum spacing. Painting over the same spot repeatedly only fills gaps.
func _scatter(pos: Vector2) -> void:
	var create_new := {}
	for t in scatter_types:
		if t == null or t.scenes.is_empty():
			continue
		var at_slope := t.at_slope()
		var split := scatter_types.reduce(func(amount: int, s: TerrainObjectType) -> int: return amount + int(s != null and s.at_slope() == at_slope), 0)
		var air := t.spacing * lerpf(2.4, 0.7, strength) * sqrt(split)
		var attempts := clampi(ceili(PI * radius * radius / (air * air) / 2.0), 1, 60)
		if _patch_area: # The brush passes many times, the area only once.
			attempts = clampi(ceili(4.0 * _patch_area.x * _patch_area.y / (air * air) * 6.0), 1, 40000)
		if at_slope:
			attempts *= 4 # Seen from above a wall is narrow, most throws miss it.
		for attempt in attempts:
			var dist := Vector2.from_angle(_randomness.randf() * TAU) * sqrt(_randomness.randf()) * radius
			if _patch_area:
				dist = Vector2(_randomness.randf_range(-1.0, 1.0), _randomness.randf_range(-1.0, 1.0)) * _patch_area
				if _inner(dist.x, dist.y) < 0.0:
					continue
			var p := pos + dist
			if not _d.is_on_map(p) or not _is_free(p, t, air) or (only_suitable and not (_sticks_here(p) if at_slope else _grows_here(p))):
				continue
			_occupy(p, t)
			if not create_new.has(t):
				create_new[t] = PackedFloat32Array()
			create_new[t].append_array(PackedFloat32Array([
				p.x, p.y, _randomness.randf() * TAU if t.random_rotation else 0.0,
				_randomness.randf_range(t.scale_min, t.scale_max), 1.0, _randomness.randi() % 10000]))
			_remember_object(p)
	for t: TerrainObjectType in create_new:
		_attach_ends(t, create_new[t])


func _is_free(pos: Vector2, what: TerrainObjectType, air: float) -> bool:
	var broad := ceili(air)
	var center := _cell(pos)
	# On a wall many things lie above one another, so there the distance in space counts.
	var steep := what.at_slope()
	var high := _d.height_at(pos) if steep else 0.0
	for z in range(center.y - broad, center.y + broad + 1):
		for x in range(center.x - broad, center.x + broad + 1):
			for entry_line: Array in _occupied.get(Vector2i(x, z), []):
				var required := air if entry_line[1] == what else minf(air * 0.5, 0.8)
				var dist := pos.distance_squared_to(entry_line[0])
				if dist < required * required and steep:
					dist += pow(_d.height_at(entry_line[0]) - high, 2.0)
				if dist < required * required:
					return false
	return true


func _grows_here(pos: Vector2) -> bool:
	return _d.inside_hard_road(pos) < 0.0 and _d.water_at(pos) == Data.NO_WATER and _d.normal_at(pos).y > SLOPE_STEEPNESS \
			and _d.ground_at(pos) in [Data.Ground.MEADOW, Data.Ground.FOREST_FLOOR, Data.Ground.SAND]


## Is it steep enough for a slope plant exactly here? Roads stay clear even on a slope.
func _sticks_here(pos: Vector2) -> bool:
	return _d.inside_hard_road(pos) < 0.0 and _d.water_at(pos) == Data.NO_WATER and _d.normal_around(pos, 0.25).y < SLOPE_STEEPNESS \
			and _d.ground_at(pos) not in [Data.Ground.PAVING, Data.Ground.ASPHALT, Data.Ground.GRAVEL]


## Colors the ground. Stored with premultiplied opacity, so soft edges stay clean.
func _tones(r: Rect2i, pos: Vector2, on: bool) -> void:
	layers_mask |= Data.Layer.COLOR
	var n := _d.points()
	var half := _d.size * 0.5
	var target := PackedFloat32Array([0, 0, 0, 0])
	if on:
		target = PackedFloat32Array([tint_color.r * strength * 255.0, tint_color.g * strength * 255.0, tint_color.b * strength * 255.0, strength * 255.0])
	var t := _d.tint
	var filters := _filters_steepness()
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var dx := x * Data.CELL - half - pos.x
			var f: float
			if _patch_area:
				f = smoothstep(0.0, 1.0, _share(dx, dz))
			else:
				f = 1.0 - smoothstep(0.45, 1.0, _remote_distance(dx, dz) / radius)
			if filters and f > 0.0:
				f *= _fits_steepness(x, z)
			var i := z * n + x
			if f <= _mask[i]:
				continue
			_mask[i] = f
			var k := i * 4
			for c in 4:
				t[k + c] = roundi(lerpf(_old.tint[k + c], target[c], f))


#region Decals

## Randomly picks image, rotation and size for the next decal.
func randomize_decal() -> void:
	var t := decal_type
	nearest_decal = {
		image = _randomness.randi() % 10000,
		rotation = _randomness.randf() * TAU if t and t.random_rotation and not t.follows_stroke else 0.0,
		size = radius * 2.0 * (1.0 + _randomness.randf_range(-1.0, 1.0) * (t.size_varies if t else 0.0)),
	}


## Sticks a decal onto the hit surface. "hit" comes from push_button, "direction" is the direction of the drag.
func stick(hit: Dictionary, direction := Vector3.ZERO) -> bool:
	if decal_type == null or decal_type.images.is_empty() or hit.is_empty():
		return false
	if dispersion > 0.0 and push_button:
		# Look at the surface from outside, a bit beside the mouse.
		var b := Basis(Quaternion(Vector3.UP, hit.normal_vector)) if hit.normal_vector.y > -0.999 else Basis(Vector3.RIGHT, PI)
		var w := _randomness.randf() * TAU
		var dist := b * Vector3(cos(w), 0, sin(w)) * sqrt(_randomness.randf()) * dispersion
		hit = push_button.call(hit.pos + dist + hit.normal_vector * 1.5, -hit.normal_vector, 4.0)
		if hit.is_empty():
			return false
	if not _d.is_on_map(Vector2(hit.pos.x, hit.pos.z)):
		return false
	if nearest_decal.is_empty():
		randomize_decal()
	var a := nearest_decal
	var index := _d.decal_types.find(decal_type)
	if index < 0:
		_d.decal_types.append(decal_type)
		_d.decal.append(PackedFloat32Array())
		index = _d.decal_types.size() - 1
	var air: float = a.size * decal_type.spacing * 0.9
	var list := _d.decal[index].duplicate()
	for i in range(0, list.size(), Data.DECAL_STEP):
		if hit.pos.distance_squared_to(Vector3(list[i], list[i + 1], list[i + 2])) < air * air * (0.15 if dispersion > 0.0 else 1.0):
			return false
	var rotation: float = a.rotation
	if decal_type.follows_stroke and direction:
		rotation = preload("terrain_decals.gd").rotation_toward(hit.normal_vector, direction)
	list.append_array(PackedFloat32Array([
		hit.pos.x, hit.pos.y, hit.pos.z, hit.normal_vector.x, hit.normal_vector.y, hit.normal_vector.z,
		rotation, a.size, a.image, float(hit.ground), float(hit.foreign)]))
	_d.decal[index] = list
	layers_mask |= Data.Layer.DECAL
	randomize_decal()
	return true


## Removes decals around a point. Without "only" all types.
## Sticks or removes decals where the pointer has moved to. "last" is where the previous one went, empty at the beginning.
## Returns where the next one is measured from.
func trail(hit: Dictionary, last: Dictionary) -> Dictionary:
	if reverse:
		tear_off(hit.pos, radius + 0.2, decal_type)
		return last
	var way: Vector3 = hit.pos - last.pos if last else Vector3.ZERO
	var gap := radius * 2.0 * decal_type.spacing
	if dispersion > 0.0:
		gap = minf(gap, maxf(dispersion * 0.3, 0.1)) # Closer together, so that the area fills up.
	elif last.is_empty() and decal_type.follows_stroke:
		return hit # The direction is only known once the pointer moves.
	if last and way.length() < gap:
		return last
	return hit if stick(hit, way) or dispersion > 0.0 else last


func tear_off(pos: Vector3, range_m: float, only: TerrainDecalType = null) -> void:
	_keep_decal(func(p: Vector3) -> bool: return p.distance_to(pos) > range_m, only)


func _erase_decal(pos: Vector2) -> void:
	_keep_decal(func(p: Vector3) -> bool: return _remote_distance(p.x - pos.x, p.z - pos.y) > radius, null)


func _keep_decal(remains: Callable, only: TerrainDecalType) -> void:
	for index in _d.decal.size():
		if only and _d.decal_types[index] != only:
			continue
		var list := _d.decal[index]
		var create_new := PackedFloat32Array()
		for i in range(0, list.size(), Data.DECAL_STEP):
			if remains.call(Vector3(list[i], list[i + 1], list[i + 2])):
				create_new.append_array(list.slice(i, i + Data.DECAL_STEP))
		if create_new.size() != list.size():
			_d.decal[index] = create_new
			layers_mask |= Data.Layer.DECAL

#endregion


## Paints dense growth. "strength" is the density, painting over repeatedly does not add up.
func _paint_foliage(r: Rect2i, pos: Vector2, types_: Array[TerrainFoliageType], on: bool) -> void:
	if types_.is_empty() or (not on and _d.foliage.is_empty()):
		return
	var n := _d.points()
	var half := _d.size * 0.5
	var fields: Array[PackedByteArray] = []
	var previous: Array[PackedByteArray] = []
	for t in types_:
		if t == null or (not on and not _d.foliage_types.has(t)):
			continue
		var index := _d.foliage_index(t)
		fields.append(_d.foliage[index])
		if index >= _old.foliage.size():
			previous.append(PackedByteArray())
		else:
			previous.append(_old.foliage[index])
	if fields.is_empty():
		return
	layers_mask |= Data.Layer.FOLIAGE
	var target := strength * 255.0 if on else 0.0
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var f := clampf(radius - _remote_distance(x * Data.CELL - half - pos.x, dz) + 0.5, 0.0, 1.0)
			var i := z * n + x
			if f <= _mask_foliage[i] or (on and _old.road_edge and Data.edge_distance(_old.road_edge[i]) > 0.0):
				continue
			_mask_foliage[i] = f
			for k in fields.size():
				fields[k][i] = roundi(lerpf(previous[k][i] if previous[k] else 0, target, f))


#endregion

#region Paths

## Takes the jitter out of a line drawn by hand. Start and end stay.
static func smooth_path(path: PackedVector2Array) -> PackedVector2Array:
	if path.size() < 3:
		return path.duplicate()
	var end_point := path[-1]
	var p := distribute(path, 0.5)
	if p[-1].distance_to(end_point) > 0.05:
		p.append(end_point)
	for pass_index in 6:
		var q := p.duplicate()
		for i in range(1, p.size() - 1):
			q[i] = (p[i - 1] + p[i] * 2.0 + p[i + 1]) * 0.25
		p = q
	return p


static func _length(path: PackedVector2Array) -> float:
	var out := 0.0
	for i in range(1, path.size()):
		out += path[i].distance_to(path[i - 1])
	return out


static func _displace(path: PackedVector2Array, side: float) -> PackedVector2Array:
	if absf(side) < 0.001:
		return path.duplicate()
	if path.size() < 2:
		return PackedVector2Array([path[0] + Vector2(0, side)])
	var out := PackedVector2Array()
	var closed := TerrainLine.closes(path)
	for i in path.size():
		var before := path[-2] if closed and i == 0 else path[maxi(i - 1, 0)]
		var afterwards := path[1] if closed and i == path.size() - 1 else path[mini(i + 1, path.size() - 1)]
		var direction := (afterwards - before).normalized()
		out.append(path[i] + direction.orthogonal() * side)
	return out

#endregion
