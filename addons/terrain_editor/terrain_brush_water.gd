@tool
extends "terrain_brush_base.gd"
## The part of the brushes that makes lakes, sea, ponds, rivers and shores. A layer of its own only to keep the files readable,
## see terrain_brush.gd.

func _paints_pond() -> bool:
	return pond and active_tool == Tool.LAKE


func _kind() -> int:
	if _paints_pond():
		return Data.pond_kind(pond_clear, _shore_high, _upright)
	match active_tool:
		Tool.RIVER: return Data.WaterKind.RIVER
		Tool.SEA: return Data.WaterKind.SEA
	return Data.WaterKind.LAKE


func _embankment() -> float:
	return BEACH if active_tool == Tool.SEA else EMBANKMENT


## The desired depth at a location, fixed or varying depending on the setting.
func target_depth(pos: Vector2) -> float:
	var t := depth
	match depth_mode:
		Depth.FROM_TO:
			# Wide hollows and shallows, about every 25 m.
			_depths_noise.frequency = 0.022
			var n := clampf(_depths_noise.get_noise_2dv(pos) * 1.7 + 0.5, 0.0, 1.0)
			t = lerpf(minf(depth_from, depth_to), maxf(depth_from, depth_to), n * n * (3.0 - 2.0 * n))
		Depth.NATURAL:
			# Smaller bumps, about every 8 m.
			_depths_noise.frequency = 0.07
			t = depth * (1.0 + variation_amount * clampf(_depths_noise.get_noise_2dv(pos) * 1.8, -1.0, 1.0))
	return clampf(t, MIN_DEPTH, MAX_DEPTH[Data.WaterKind.LAKE if _paints_pond() else _kind()])


## How deep it can be at most "way" meters from the shore, measured from shore height.
static func shore_depth(way: float, kind: int, walkable: bool) -> float:
	if Data.is_upright(kind):
		return INF
	if kind == Data.WaterKind.SEA:
		# Shallow beach, after that the bed drops more steeply.
		if way < BEACH:
			return way * 0.3
		return BEACH * 0.3 + (way - BEACH) * (SHORE_INCLINE if walkable else STEEP_BANK)
	return way * (SHORE_INCLINE if walkable else STEEP_BANK)


## A body of water has to be this wide for its middle to reach this depth.
static func required_width(deep: float, kind: int, walkable: bool, shore_high := SHORE) -> float:
	var dist := deep + shore_high
	var steep := SHORE_INCLINE if walkable else STEEP_BANK
	if kind == Data.WaterKind.SEA:
		return 2.0 * (BEACH + maxf(dist - BEACH * 0.3, 0.0) / steep) + 1.5
	if kind == Data.WaterKind.RIVER:
		return 2.0 * dist / (0.9 * steep)
	return 2.0 * dist / steep + 1.5 if not Data.is_upright(kind) else 0.0


func _paint_lake(r: Rect2i, pos: Vector2) -> void:
	layers_mask |= Data.Layer.HEIGHT | Data.Layer.WATER | Data.Layer.GROUND | Data.Layer.GRASS
	var n := _d.points()
	var half := _d.size * 0.5
	var edge := _embankment()
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var e := _remote_distance(x * Data.CELL - half - pos.x, dz)
			var i := z * n + x
			if reverse:
				if _d.wall_edge and _d.wall_edge[i]: # What remains of a pond gets its wall here.
					_d.wall_edge[i] = mini(_d.wall_edge[i], Data.wall_byte(e - radius))
				if e <= radius:
					_fill_in_water(i)
				continue
			# The mask remembers how close the stroke has already come to this point.
			var proximity := radius + edge - e
			if proximity > _mask[i]:
				_mask[i] = proximity
				if e < radius:
					_d.water_target[i] = depth # Preview, _shape_bed() sets the exact value.
				if _d.wall_edge:
					var there := _old.wall_edge[i] if _old.wall_edge and _old.wall_side(i) else 0
					_d.wall_edge[i] = maxi(Data.wall_byte(radius - e), there) if Data.is_upright(_kind()) else there if e >= radius else 0
				_shape_shore(i, e, _target_height, false)


## Rounds corners, tips and notches on the shore. Where water is added, bed and sand form; where it recedes, a flat shore.
func _smooth_shore(r: Rect2i, pos: Vector2) -> void:
	if _old_w.is_empty():
		return
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2(x * Data.CELL - half, z * Data.CELL - half)
			var i := z * n + x
			var f := clampf((1.0 - p.distance_to(pos) / radius) * 2.0, 0.0, 1.0) * strength
			if f <= _mask[i]:
				continue
			_mask[i] = f
			var target := _shore.target(i)
			if target.is_empty():
				continue
			f *= _away_from_falls(p)
			var thrust: float = (target.create_new - target.old) * f
			if absf(thrust) > 0.05:
				_shift_shore(i, target.old, target.old + thrust, target.mirror, target.source)


## At a waterfall everything fits together exactly, so the shore stays as it is there.
func _away_from_falls(p: Vector2) -> float:
	var out := 1.0
	for k in range(0, _old.falls.size(), 4):
		var a := Vector2(_old.falls[k], _old.falls[k + 1])
		var b := Vector2(_old.falls[k + 2], _old.falls[k + 3])
		if p.distance_squared_to((a + b) * 0.5) < 900.0:
			out = minf(out, smoothstep(1.5, 3.5, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))))
	return out


## The point was "previous" meters inside the water (negative: on land) and should now be "way" meters inside it.
func _shift_shore(i: int, previous: float, way: float, mirror: float, source: int) -> void:
	layers_mask |= Data.Layer.HEIGHT | Data.Layer.WATER | Data.Layer.GROUND | Data.Layer.GRASS
	var was_wet := _old_w[i] > Data.NO_WATER
	if was_wet:
		mirror = _old_w[i]
		source = i
	var kind := _old.water_kind[source]
	var target_value := _old.water_target[source]
	if Data.is_upright(kind) and _old.wall_edge and _old.wall_edge[i]: # At a wall the distance is known exactly.
		var exact := Data.edge_distance(_old.wall_edge[i])
		way += exact - previous
		previous = exact
	var create_new := mirror + _shore_profile(way, kind, target_value)
	if (way > 0.0) == (previous > 0.0):
		# Whatever deviates from the usual embankment, such as a cliff or a steep shore, stays standing away from the shoreline.
		var rest := _old_h[i] - mirror - _shore_profile(previous, kind, target_value)
		create_new += rest * smoothstep(0.0, 1.0, absf(previous)) * smoothstep(0.0, 1.0, absf(way))
	if Data.is_upright(kind):
		_d.ensure_walls()
		_d.wall_edge[i] = Data.wall_byte(way)
	_d.heights[i] = lerpf(_old_h[i], create_new, 1.0 if Data.is_upright(kind) else smoothstep(0.05, 0.2, absf(way - previous)))
	# The water extends under the embankment until the ground is as high as the shore.
	var bank := 0.0 if Data.is_upright(kind) else Data.pond_edge(kind) / STEEP_BANK if Data.is_pond(kind) else SHORE / SHORE_INCLINE
	if way > -bank:
		if not was_wet:
			_d.water[i] = mirror
			_d.water_target[i] = target_value
			_d.water_kind[i] = kind
			if _d.current_x:
				_d.current_x[i] = _old.current_x[source]
				_d.current_z[i] = _old.current_z[source]
		_d.ground_b[i * 4 + 3] = 0
	elif was_wet:
		_d.water[i] = Data.NO_WATER
		_calm(i)
	if Data.is_upright(kind): # Bed and shore meet directly at the wall, nothing blends.
		if way <= 0.0 and was_wet:
			_set_ground(i, Data.Ground.MEADOW, 1.0, _mask_shore)
			_tint_bed(i, 0.0)
		elif way > 0.0 and not was_wet:
			_set_ground(i, Data.Ground.FOREST_FLOOR, 1.0, _mask_shore)
			if _old.tint and _old.tint[source * 4 + 3]:
				_tint_bed(i, MUD_COVERS)
	elif way > previous:
		var n := _d.points()
		var bed := _d.ground_at(Vector2(source % n, source / n) * Data.CELL - Vector2.ONE * _d.size * 0.5)
		if bed != Data.Ground.MEADOW:
			_set_ground(i, bed, clampf(way + bank + 0.9, 0.0, 1.0), _mask_shore)


## Height above the water level, "way" meters from the shore in the water, or negative on land.
static func _shore_profile(way: float, kind: int, target_value: float) -> float:
	if Data.is_upright(kind):
		return Data.pond_edge(kind) if way <= 0.0 else -target_value
	if Data.is_pond(kind):
		return minf(-way * STEEP_BANK, Data.pond_edge(kind)) if way <= 0.0 else -minf(way * STEEP_BANK, target_value)
	if way <= 0.0:
		return minf(-way * SHORE_INCLINE, SHORE)
	return -minf(way * (0.3 if kind == Data.WaterKind.SEA else SHORE_INCLINE), target_value)


func _calm(i: int) -> void:
	if _d.current_x:
		_d.set_current(i, Vector2.ZERO)


## Removes water and raises the bed back to shore height.
func _fill_in_water(i: int) -> void:
	var mirror := _old_w[i]
	if mirror == Data.NO_WATER:
		return
	_d.water[i] = Data.NO_WATER
	_calm(i)
	var was_pond := Data.is_pond(_old.water_kind[i])
	_d.heights[i] = maxf(_old_h[i], mirror + (Data.pond_edge(_old.water_kind[i]) if was_pond else SHORE))
	_set_ground(i, Data.Ground.MEADOW, 1.0, _mask_shore)
	if was_pond:
		_tint_bed(i, 0.0)


## Shapes basin, shore and embankment at a point with distance "e" from the middle of the body of water.
## For lakes and seas this is the preview, _shape_bed() lays down the final bed.
func _shape_shore(i: int, e: float, mirror: float, joins: bool, extra_depth := 0.0) -> void:
	var old := _old_h[i]
	var was_water := _old_w[i] > old
	var kind := _kind()
	var edge := _embankment()
	if e < radius:
		var dist: float
		var bed := _d.water_target[i] + _shore_high
		if kind == Data.WaterKind.RIVER:
			# If the width is not enough, the shore gets steeper, unless it should stay walkable.
			var steep := SHORE_INCLINE
			if not shore_walkable:
				steep = clampf(bed / (radius * 0.75), SHORE_INCLINE, 4.0)
			bed = minf(bed, radius * 0.9 * steep) + extra_depth
			dist = minf((radius - e) * steep, bed)
		else:
			dist = minf(shore_depth(radius - e, kind, shore_walkable and not _paints_pond()), bed)
		var target_value := mirror + _shore_high - dist
		_d.heights[i] = minf(target_value, old) if was_water else target_value
		# A river that flows into a lake takes on its higher water level.
		_d.water[i] = maxf(mirror, _old_w[i]) if joins and was_water else mirror
		if not (joins and was_water):
			_d.water_kind[i] = kind
			if kind != Data.WaterKind.RIVER:
				_calm(i)
		_d.ground_b[i * 4 + 3] = 0
	elif was_water:
		return
	else:
		_d.heights[i] = lerpf(old, mirror + _shore_high, 1.0 - smoothstep(radius, radius + edge, e))
	if sandy_shore and not _paints_pond():
		var beach := edge * 0.75 if kind == Data.WaterKind.SEA else 0.4
		_set_ground(i, _shore_ground(i) if kind == Data.WaterKind.RIVER else Data.Ground.SAND, clampf(radius - e + beach + 0.5, 0.0, 1.0), _mask_shore)


## Lays down the final bed after a stroke: the farther away the shore, the deeper it may get.
## Older places glide softly into the new shape, a bed shaped by hand keeps its hills.
func _shape_bed() -> void:
	var zone_ := _zone_at_shore()
	var create_new := _shore_distance(_d.water, zone_)
	var old := _shore_distance(_old_w, zone_)
	var n := _d.points()
	var half := Vector2.ONE * _d.size * 0.5
	var edge := _embankment()
	const OFFSET := 0.75 # From the last dry point to the shoreline.
	var modified := region
	var walkable := shore_walkable and not _paints_pond()
	var water := _d.water
	var kinds := _d.water_kind
	var heights := _d.heights
	var wide := zone_.size.x
	var may := PackedByteArray() # Where this stroke has something to do with the shore. Other bodies of water stay as they are.
	may.resize(wide * zone_.size.y)
	for z in range(zone_.position.y, zone_.end.y):
		var of := z * n + zone_.position.x
		if water.slice(of, of + wide).count(Data.NO_WATER) == wide:
			continue
		var k := (z - zone_.position.y) * wide - 1
		for x in range(zone_.position.x, zone_.end.x):
			k += 1
			var i := z * n + x
			var mirror := water[i]
			var kind := kinds[i]
			if mirror == Data.NO_WATER or kind == Data.WaterKind.RIVER:
				continue
			var proximity := _mask[i] - edge
			if proximity > 0.0 or absf(create_new[k] - old[k]) >= 0.01 or _old_w[i] != mirror:
				may[k] = 1
			if proximity > 0.0 and not reverse:
				_d.water_target[i] = target_depth(Vector2(x, z) * Data.CELL - half)
			if proximity > 0.0 and not reverse:
				# Near the shore the smooth brush edge counts, farther out the distance to the nearest land.
				heights[i] = mirror + _shore_high - minf(shore_depth(maxf(create_new[k] - OFFSET, proximity), kind, walkable), _d.water_target[i] + _shore_high)
				_lay_pond_bed(i)
				continue
			if _old_w[i] == Data.NO_WATER or absf(create_new[k] - old[k]) < 0.01:
				continue
			var foreign_pond := Data.is_pond(kind)
			var high := Data.pond_edge(kind) if foreign_pond else SHORE
			var bed := _d.water_target[i] + high
			var shape_new := mirror + high - minf(shore_depth(maxf(create_new[k] - OFFSET, 0.0), kind, shore_walkable and not foreign_pond), bed)
			var shape_old := mirror + high - minf(shore_depth(maxf(old[k] - OFFSET, 0.0), kind, shore_walkable and not foreign_pond), bed)
			if absf(shape_new - shape_old) > 0.001:
				# Small deviations come from the grid and disappear, large ones were shaped by someone.
				var rest := _old_h[i] - shape_old
				if absf(rest) < 0.8:
					rest *= 1.0 - smoothstep(0.0, 2.0, absf(create_new[k] - old[k]))
				heights[i] = shape_new + rest
				modified = modified.expand(Vector2i(x, z)).expand(Vector2i(x + 1, z + 1))
	region = modified
	if walkable:
		_limit_steepness(zone_, may)


## Lines a pond with forest floor under water and tints it almost black for mud. The walls show the rock of the slope by
## themselves. If a pond becomes a lake, the tint disappears.
func _lay_pond_bed(i: int) -> void:
	if not _paints_pond():
		if _old_w[i] > Data.NO_WATER and Data.is_pond(_old.water_kind[i]):
			_tint_bed(i, 0.0)
		return
	var deep := (_d.water[i] - _d.heights[i]) / _d.water_target[i]
	_set_ground(i, Data.Ground.FOREST_FLOOR, smoothstep(0.0, 0.5, deep), _mask_shore)
	_tint_bed(i, smoothstep(0.6, 0.95, deep) * MUD_COVERS if pond_bed == Bed.MUD else 0.0)


func _tint_bed(i: int, covers: float) -> void:
	if _d.tint.is_empty():
		return
	layers_mask |= Data.Layer.COLOR
	for c in 4:
		_d.tint[i * 4 + c] = roundi((MUD[c] if c < 3 else 1.0) * covers * 255.0)


## The area in which a new shore can change something: far enough that everything around is dry, at most INFLUENCE.
func _zone_at_shore() -> Rect2i:
	const PIECE := 8
	var whole := region.grow(INFLUENCE).intersection(_d.everything())
	var r := region.grow(1).intersection(whole)
	while true:
		var before := r
		if _is_wet(Rect2i(r.position.x, r.position.y, r.size.x, 1)): r = r.grow_side(SIDE_TOP, PIECE)
		if _is_wet(Rect2i(r.position.x, r.end.y - 1, r.size.x, 1)): r = r.grow_side(SIDE_BOTTOM, PIECE)
		if _is_wet(Rect2i(r.position.x, r.position.y, 1, r.size.y).intersection(whole)): r = r.grow_side(SIDE_LEFT, PIECE)
		if _is_wet(Rect2i(r.end.x - 1, r.position.y, 1, r.size.y).intersection(whole)): r = r.grow_side(SIDE_RIGHT, PIECE)
		r = r.intersection(whole)
		if r == before:
			break
	return r


## Is there water anywhere here, or was there any before the stroke?
func _is_wet(r: Rect2i) -> bool:
	var n := _d.points()
	for field: PackedFloat32Array in [_d.water, _old_w]:
		for z in range(r.position.y, r.end.y):
			var i := z * n + r.position.x
			if r.size.x == 1:
				if field[i] != Data.NO_WATER:
					return true
			elif field.slice(i, i + r.size.x).count(Data.NO_WATER) != r.size.x:
				return true
	return false


## Fills up the bed where this stroke makes it drop more steeply than walkable: where "may" says so and where a new shore has
## moved closer. What was already steep before was intended that way.
func _limit_steepness(r: Rect2i, may: PackedByteArray) -> void:
	var n := _d.points()
	var b := r.size.x
	var water := _d.water
	var heights := _d.heights
	var kinds := _d.water_kind
	var depths := _walkable_depth(water, heights, r)
	var before := PackedFloat32Array() # Only when it is needed, usually everything is already flat enough.
	var modified := region
	for z in r.size.y:
		var i := (z + r.position.y) * n + r.position.x
		if water.slice(i, i + b).count(Data.NO_WATER) == b:
			continue
		var k := z * b
		for x in b:
			var w := water[i + x]
			if w == Data.NO_WATER:
				continue
			var height := w + SHORE - depths[k + x]
			if height <= heights[i + x] + 0.001 or kinds[i + x] == Data.WaterKind.RIVER:
				continue
			if not may[k + x]:
				if before.is_empty():
					before = _walkable_depth(_old_w, _old_h, r)
				if depths[k + x] > before[k + x] - 0.001:
					continue
			heights[i + x] = height
			var p := Vector2i(x, z) + r.position
			modified = modified.expand(p).expand(p + Vector2i.ONE)
	region = modified


## How deep each point can lie at most below shore height so that you can get out everywhere. Two passes over the
## grid are enough for this.
func _walkable_depth(water: PackedFloat32Array, heights: PackedFloat32Array, r: Rect2i) -> PackedFloat32Array:
	var n := _d.points()
	var b := r.size.x
	const STRAIGHT := SHORE_INCLINE * 0.5
	const SLANTED := SHORE_INCLINE * 0.7071
	var depths := PackedFloat32Array()
	depths.resize(b * r.size.y)
	var dry := PackedByteArray() # Per row.
	dry.resize(r.size.y)
	var k := 0
	for z in r.size.y:
		var i := (z + r.position.y) * n + r.position.x
		if water.slice(i, i + b).count(Data.NO_WATER) == b:
			dry[z] = 1 # It stays at 0 there.
			k += b
			continue
		for x in b:
			var w := water[i + x]
			var t := 0.0
			if w > Data.NO_WATER:
				t = w + SHORE - heights[i + x]
				if x > 0: t = minf(t, depths[k - 1] + STRAIGHT)
				if z > 0:
					t = minf(t, depths[k - b] + STRAIGHT)
					if x > 0: t = minf(t, depths[k - b - 1] + SLANTED)
					if x < b - 1: t = minf(t, depths[k - b + 1] + SLANTED)
			depths[k] = t
			k += 1
	for z in range(r.size.y - 1, -1, -1):
		if dry[z]:
			k -= b
			continue
		var i := (z + r.position.y) * n + r.position.x
		for x in range(b - 1, -1, -1):
			k -= 1
			if water[i + x] == Data.NO_WATER:
				continue
			var t := depths[k]
			if x < b - 1: t = minf(t, depths[k + 1] + STRAIGHT)
			if z < r.size.y - 1:
				t = minf(t, depths[k + b] + STRAIGHT)
				if x < b - 1: t = minf(t, depths[k + b + 1] + SLANTED)
				if x > 0: t = minf(t, depths[k + b - 1] + SLANTED)
			depths[k] = t
	return depths


## Distance of each point to the nearest dry one in meters. The map border does not count as a shore.
func _shore_distance(water: PackedFloat32Array, r: Rect2i) -> PackedFloat32Array:
	var n := _d.points()
	var b := r.size.x
	var out := PackedFloat32Array()
	out.resize(b * r.size.y)
	const STRAIGHT := 0.5
	const SLANTED := 0.7071
	var k := 0
	var dry := PackedByteArray() # Per row.
	dry.resize(r.size.y)
	for z in r.size.y:
		var i := (z + r.position.y) * n + r.position.x
		if water.slice(i, i + b).count(Data.NO_WATER) == b:
			dry[z] = 1 # It stays at 0 there.
			k += b
			continue
		for x in b:
			if water[i + x] == Data.NO_WATER:
				out[k] = 0.0
			else:
				var w := 1000.0
				if x > 0: w = out[k - 1] + STRAIGHT
				if z > 0:
					w = minf(w, out[k - b] + STRAIGHT)
					if x > 0: w = minf(w, out[k - b - 1] + SLANTED)
					if x < b - 1: w = minf(w, out[k - b + 1] + SLANTED)
				out[k] = w
			k += 1
	for z in range(r.size.y - 1, -1, -1):
		if dry[z]:
			k -= b
			continue
		for x in range(b - 1, -1, -1):
			k -= 1
			var w := out[k]
			if w == 0.0:
				continue
			if x < b - 1: w = minf(w, out[k + 1] + STRAIGHT)
			if z < r.size.y - 1:
				w = minf(w, out[k + b] + STRAIGHT)
				if x < b - 1: w = minf(w, out[k + b + 1] + SLANTED)
				if x > 0: w = minf(w, out[k + b - 1] + SLANTED)
			out[k] = w
	return out


func _river(path: PackedVector2Array) -> Rect2i:
	var closed := TerrainLine.closes(path)
	if path.size() < 2 or (path[0].distance_to(path[-1]) < 0.5 and not closed):
		return Rect2i()
	layers_mask |= Data.Layer.HEIGHT | Data.Layer.WATER | Data.Layer.GROUND | Data.Layer.GRASS
	path = _with_end(distribute(path, 0.5), path[-1])
	var mirror := _levels_along(path)
	var higher := _lift_at_river(path)
	if closed:
		# Start at the highest place, from there the water flows down on both sides.
		mirror[-1] = mirror[0]
		var first_item := Array(mirror).find(Array(mirror).max())
		path = _rotated(path, first_item)
		mirror = _rotated(mirror, first_item)
		higher = _rotated(higher, first_item)
	elif mirror[0] < mirror[-1]: # Always compute downstream, no matter which direction it was drawn in.
		path.reverse()
		mirror.reverse()
		higher.reverse()
	var course := _lay_ring(mirror, higher) if closed else _lay_course(mirror, higher)
	var smooth_surface: PackedFloat32Array = course.mirror
	var stretches: PackedFloat32Array = course.stretches
	var falls: PackedInt32Array = course.falls
	var above := PackedInt32Array() ## For each fall, the path point at its edge and the one at its foot.
	var below := PackedInt32Array()
	var with := PackedInt32Array() ## Falls that drop along the path and those against it, each ordered downstream.
	var against := PackedInt32Array()
	for k in falls.size():
		var down: bool = course.sense[falls[k]] > 0.0
		above.append(falls[k] if down else falls[k] + 1)
		below.append(falls[k] + 1 if down else falls[k])
		if down:
			with.append(k)
		else:
			against.insert(0, k)

	var positions := PackedVector2Array()
	var directions := PackedVector2Array()
	for k in falls.size():
		var f := falls[k]
		positions.append((path[f] + path[f + 1]) * 0.5)
		var river := (path[mini(f + 3, path.size() - 1)] - path[maxi(f - 2, 0)]).normalized()
		directions.append(_fall_direction(positions[-1], river if below[k] > above[k] else -river, stretches[k]))
	# Below high falls the water washes the bed out deeper; on narrow rivers the banks leave no room for that.
	# It does not get wider there.
	var scour := PackedFloat32Array()
	var slanted := PackedFloat32Array() ## 1: the fall is perpendicular to the river. The smaller, the more oblique.
	for k in falls.size():
		var high := smooth_surface[above[k]] - smooth_surface[below[k]]
		var afterwards := k + below[k] - above[k]
		var narrow := afterwards >= 0 and afterwards < falls.size() and absi(falls[afterwards] - falls[k]) < (radius + 3.0) * 4.0
		scour.append(0.0 if narrow else clampf(high * 0.16, 0.2, 1.0))
		slanted.append(maxf(directions[k].dot((path[below[k]] - path[above[k]]).normalized()), 0.6))
	var nearest := _along(path, radius + SHORE_SLOPE + 1.0, _shore_extents(path, smooth_surface) if falls.is_empty() else PackedFloat32Array())
	var tempo := _current_along(path, smooth_surface, course.sense)
	var n := _d.points()
	var half := _d.size * 0.5
	for i: int in nearest.points:
		var spot: float = nearest.stretch[i] - 1 + nearest.share[i]
		# Next to a fall, the cliff decides whether a point lies above or below.
		var p := Vector2((i % n) * Data.CELL - half, (i / n) * Data.CELL - half)
		var e := nearest.spacing[i] as float
		var zone_ := radius + (3.0 if e < radius else SHORE_SLOPE + 1.0)
		var lower := 0.0
		var behind := -1 # The fall just upstream and the one just downstream.
		var ahead := -1
		for group: PackedInt32Array in [with, against]:
			for k in group:
				var way := (p - positions[k]).dot(directions[k])
				if scour[k] > 0.0 and way > 0.0:
					lower = maxf(lower, scour[k] * (1.0 - smoothstep(radius * 0.3, radius, p.distance_to(positions[k] + directions[k] * (radius * 0.7 + 0.5)))))
					# An oblique fall lands partly beside the course. It needs water exactly there, otherwise it falls onto the meadow.
					e = minf(e, (p - positions[k] - directions[k] * minf(way, FALL_LANDING)).length() * slanted[k])
				# In curves some falls are close but belong to a different stretch of the course.
				if p.distance_squared_to(positions[k]) < zone_ * zone_ and absf(nearest.stretch[i] - falls[k]) < zone_ * 3.0:
					var over_there := below[k] if way > 0.0 else above[k]
					spot = maxf(spot, over_there) if over_there > falls[k] else minf(spot, over_there)
					if way > 0.0:
						behind = k
					else:
						ahead = k
						break # Falls farther down no longer concern this point.
		if e >= radius + SHORE_SLOPE:
			continue
		var s := mini(int(spot), smooth_surface.size() - 2)
		var here := lerpf(smooth_surface[s], smooth_surface[s + 1], spot - s)
		# There is no average between above and below, otherwise a spike stays standing far beside the fall.
		var at_fall := falls.find(s)
		if at_fall >= 0:
			here = smooth_surface[below[at_fall] if (p - positions[at_fall]).dot(directions[at_fall]) > 0.0 else above[at_fall]]
		if e >= radius:
			var target := here + SHORE
			if behind >= 0:
				# Beside the fall the cliff may stay standing, a bit farther on the bank of the pool applies.
				var top := smooth_surface[above[behind]]
				var way := (p - positions[behind]).dot(directions[behind])
				target = clampf(_old_h[i], target, maxf(lerpf(top + SHORE, target, smoothstep(0.0, clampf((top - here) * 0.6, 1.5, 5.0), way)), target))
			if ahead >= 0 and _old_h[i] < target:
				# Do not pile anything up in front of the cliff.
				target = lerpf(_old_h[i], target, smoothstep(0.0, 2.0, -(p - positions[ahead]).dot(directions[ahead])))
			_shape_river_bank(i, e, target)
			continue
		_d.water_target[i] = target_depth(p) if _old_w[i] <= _old_h[i] else _old.water_target[i]
		# Fastest in the middle, almost still at the bank.
		var f: int = nearest.stretch[i]
		var v: Vector2 = tempo[f - 1].lerp(tempo[f], nearest.share[i])
		var crosswise := minf(nearest.spacing[i] / radius, 1.0)
		# Beyond its ends it leaves the river it flows into with that river's own current.
		var beyond: bool = not closed and (f == 1 and nearest.share[i] <= 0.0 or f == path.size() - 1 and nearest.share[i] >= 1.0)
		var over_there := _d.current_toward(i) if beyond and _old_w[i] > _old_h[i] else Vector2.ZERO
		if over_there == Vector2.ZERO or absf(over_there.normalized().dot(v.normalized())) > 0.85: # Otherwise this very river is being drawn over again.
			_d.set_current(i, v * (1.0 - 0.8 * crosswise * crosswise))
		_shape_shore(i, e, here, true, lower)
	_forget_falls(path, falls, stretches)
	for k in positions.size():
		_remember_fall(positions[k], directions[k], (path[below[k]] - path[above[k]]).normalized())
	# If it is connected to other rivers, the whole network has to be consistent.
	var walked := PackedInt32Array()
	for i: int in nearest.points:
		if nearest.spacing[i] < Data.CELL:
			walked.append(i)
	var ends := PackedVector2Array([path[0], path[-1]])
	var rings := Lines.rings(already if already != null else _d.lines)
	if closed:
		ends.clear()
		rings.append({ path = path, radius = radius })
	if net_later:
		_open_net = [walked, ends, rings]
		return nearest.region
	var ordered := RiverNetwork.arrange(_d, walked, ends, radius, rings)
	return (nearest.region as Rect2i).merge(ordered) if ordered.has_area() else nearest.region


## How far from the middle the river changes anything at most, per segment. On flat ground that is much less than on a slope,
## and only there does _along() have to search. Uses the highest and lowest point of the surroundings, so never too tight.
func _shore_extents(path: PackedVector2Array, mirror: PackedFloat32Array) -> PackedFloat32Array:
	const PIECE := 8
	var n := _d.points()
	var out := PackedFloat32Array([0.0])
	for of in range(0, path.size() - 1, PIECE):
		var until := mini(of + PIECE, path.size() - 1)
		var r := Rect2i()
		var deep := INF
		var high := -INF
		for k in range(of, until + 1):
			var about := _d.region_around(path[k], radius + SHORE_SLOPE)
			if about.has_area():
				r = r.merge(about) if r.has_area() else about
			deep = minf(deep, mirror[k] + SHORE)
			high = maxf(high, mirror[k] + SHORE)
		var difference := 0.0
		for z in range(r.position.y, r.end.y):
			for i in range(z * n + r.position.x, z * n + r.end.x):
				var h := _old_h[i]
				if h - deep > difference: difference = h - deep
				if high - h > difference: difference = high - h
		for k in range(of, until):
			out.append(radius + _shore_width(difference) + 0.01)
	return out


static func _shore_width(difference: float) -> float:
	return clampf(EMBANKMENT + (difference - 1.5) * 0.8, EMBANKMENT, SHORE_SLOPE)


## Brings the terrain beside a river to the height "target". The greater the difference, the wider it blends out, so that
## neither a dam nor a ditch with vertical walls forms on mountain slopes.
func _shape_river_bank(i: int, e: float, target: float) -> void:
	var old := _old_h[i]
	if _old_w[i] > old:
		return
	var wide := _shore_width(absf(old - target))
	if e < radius + wide:
		var create_new := lerpf(old, target, 1.0 - smoothstep(radius, radius + wide, e))
		if create_new < old:
			# Do not take the shore away from other bodies of water, otherwise their water hangs in the air.
			var n := _d.points()
			for k: int in [i - 1, i + 1, i - n, i + n, i - n - 1, i - n + 1, i + n - 1, i + n + 1]:
				if k >= 0 and k < _old_w.size() and _old_w[k] > _old_h[k]:
					create_new = maxf(create_new, minf(old, _old_w[k] + SHORE))
		_d.heights[i] = create_new
	if sandy_shore:
		_set_ground(i, _shore_ground(i), clampf(radius - e + 0.9, 0.0, 1.0), _mask_shore)


## Sand along flat rivers, bare rock where it plunges down a steep slope. The bed of a lake is steep too, but
## not a slope.
func _shore_ground(i: int) -> int:
	if _old_w[i] > _old_h[i]:
		return Data.Ground.SAND
	const BROAD := 3
	var n := _d.points()
	var x := i % n
	var z := i / n
	var left := maxi(x - BROAD, 0)
	var right := mini(x + BROAD, n - 1)
	var before := maxi(z - BROAD, 0)
	var afterwards := mini(z + BROAD, n - 1)
	var incline := Vector2((_old_h[z * n + right] - _old_h[z * n + left]) / (right - left), (_old_h[afterwards * n + x] - _old_h[before * n + x]) / (afterwards - before)) / Data.CELL
	return Data.Ground.ROCK if incline.length() > SHORE_ROCK else Data.Ground.SAND


## Current at each point of the course. Faster on slopes, in lakes and in the sea it fades out after a few meters.
## "sense" is 1 at each point where the water flows along the path, and -1 where it flows against it.
func _current_along(path: PackedVector2Array, mirror: PackedFloat32Array, sense: PackedFloat32Array) -> PackedVector2Array:
	const OUTFLOW := 4.0
	var in_lake := PackedFloat32Array()
	for p in path:
		var kind := -1
		var i := _d._nearest_point(p) if _d.is_on_map(p) else -1
		if i >= 0 and _old_w[i] > _old_h[i]:
			kind = _old.water_kind[i]
		in_lake.append(0.0 if kind in [-1, Data.WaterKind.RIVER] else INF)
	for k in range(1, path.size()):
		in_lake[k] = minf(in_lake[k], in_lake[k - 1] + path[k].distance_to(path[k - 1]))
	for k in range(path.size() - 2, -1, -1):
		in_lake[k] = minf(in_lake[k], in_lake[k + 1] + path[k].distance_to(path[k + 1]))
	var out := PackedVector2Array()
	var closed := TerrainLine.closes(path)
	for k in path.size():
		var a := posmod(k - 3, path.size() - 1) if closed else maxi(k - 3, 0)
		var b := posmod(k + 3, path.size() - 1) if closed else mini(k + 3, path.size() - 1)
		var way := path[b] - path[a]
		var gradient := clampf((mirror[a] - mirror[b]) * sense[k] / maxf(way.length(), 0.1), 0.0, 0.5)
		out.append(way.normalized() * sense[k] * current * (1.0 + gradient * 3.0) * maxf(1.0 - in_lake[k] / OUTFLOW, 0.0))
	return out


func _levels_along(path: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var wet := PackedByteArray()
	for p in path:
		var w := _mirror(p)
		wet.append(int(w > Data.NO_WATER))
		out.append(w if wet[-1] else _height(p) - SHORE)
	# The river bridges narrow holes. Since it never flows uphill, it would otherwise lie too deep in the ground behind each one.
	const BROAD := 3
	var high := PackedFloat32Array()
	for i in range(-BROAD, out.size() + BROAD):
		var h := -INF
		for k in range(maxi(i - BROAD, 0), mini(i + BROAD, out.size() - 1) + 1):
			h = maxf(h, out[k])
		high.append(h)
	for i in out.size():
		if not wet[i]:
			out[i] = Array(high.slice(i, i + 2 * BROAD + 1)).min()
	return out


## How far the course lies above or below the terrain at each position because the user moved points in height.
## Other bodies of water keep their water level. Points inside them have no height of their own, it is forgotten.
func _lift_at_river(path: PackedVector2Array) -> PackedFloat32Array:
	if lift.size() != lift_points.size() or lift.count(0.0) == lift.size():
		return PackedFloat32Array()
	var wet := PackedByteArray()
	for p in path:
		wet.append(int(_d.water_at(p) > Data.NO_WATER))
	var where := TerrainLine.spots(path, lift_points)
	for k in lift.size():
		if wet[where[k]]:
			lift[k] = 0.0
	return TerrainLine.lift_along(path, lift_points, lift, wet)


## Turns the terrain under the path into the water level: { mirror, falls, stretches, sense }. For the falls see
## _find_falls(), for "sense" _current_along().
## By itself a river only flows downhill. If the user has raised or lowered points, each lies exactly there, and the
## water runs down from each high one to both sides.
func _lay_course(mirror: PackedFloat32Array, higher: PackedFloat32Array) -> Dictionary:
	var stretches := PackedFloat32Array()
	var falls := _find_falls(mirror, stretches)
	# Smooth between the falls, the falls themselves stay sharp.
	var smooth_surface := PackedFloat32Array()
	var of := 0
	for f in falls + PackedInt32Array([mirror.size() - 1]):
		var part := mirror.slice(of, f + 1)
		for pass_index in 3:
			part = _average_out(part, 4)
		smooth_surface.append_array(part)
		of = f + 1
	# Water never flows uphill.
	for i in range(1, smooth_surface.size()):
		smooth_surface[i] = minf(smooth_surface[i], smooth_surface[i - 1])
	var sense := PackedFloat32Array()
	sense.resize(smooth_surface.size())
	sense.fill(1.0)
	return _raise_course({ mirror = smooth_surface, falls = falls, stretches = stretches, sense = sense }, higher)


## The same for a river that forms a ring and starts at its highest place. It flows down to the lowest one in two arms. On
## level ground the water circles in the direction the ring runs.
func _lay_ring(mirror: PackedFloat32Array, higher: PackedFloat32Array) -> Dictionary:
	const LEVEL := 0.35 ## With less difference in height the water lies still at one level.
	var smooth_surface := mirror.duplicate()
	for pass_index in 3:
		smooth_surface = _average_out(smooth_surface, 4, true)
	var sorted := Array(smooth_surface)
	var out := { mirror = smooth_surface, falls = PackedInt32Array(), stretches = PackedFloat32Array(), sense = PackedFloat32Array() }
	if sorted.max() - sorted.min() < LEVEL:
		out.mirror.fill(sorted.min())
		out.sense.resize(mirror.size())
		out.sense.fill(1.0)
		return _raise_course(out, higher)
	var deep := Array(mirror).find(Array(mirror).min())
	var one := _lay_course(mirror.slice(0, deep + 1), PackedFloat32Array())
	var back := mirror.slice(deep)
	back.reverse()
	var other := _lay_course(back, PackedFloat32Array())
	for what: String in ["mirror", "falls", "stretches", "sense"]:
		other[what].reverse()
	out.mirror = one.mirror + other.mirror.slice(1)
	out.falls = one.falls
	for f: int in other.falls:
		out.falls.append(mirror.size() - 2 - f)
	out.stretches = one.stretches + other.stretches
	other.sense.fill(-1.0)
	out.sense = one.sense + other.sense.slice(1)
	return _raise_course(out, higher)


## Adds the heights of the user to a course, see _lay_course().
func _raise_course(course: Dictionary, higher: PackedFloat32Array) -> Dictionary:
	if higher.is_empty():
		return course
	var smooth_surface: PackedFloat32Array = course.mirror
	var falls: PackedInt32Array = course.falls
	var stretches: PackedFloat32Array = course.stretches
	var sense: PackedFloat32Array = course.sense
	# The user's heights are only added now. That way none changes anything at the position of another.
	for i in higher.size():
		smooth_surface[i] += higher[i]
	var new_falls := PackedInt32Array()
	var new_stretches := PackedFloat32Array()
	for s in _decompose_course(smooth_surface):
		var part := smooth_surface.slice(s.x, s.y + 1)
		if s.z < 0:
			part.reverse()
		var lengths := PackedFloat32Array()
		var here := _find_falls(part, lengths)
		if s.z < 0:
			part.reverse()
			here.reverse()
			lengths.reverse()
		for k in here.size():
			var f := s.x + here[k] if s.z > 0 else s.y - here[k] - 1
			var already := falls.find(f)
			new_falls.append(f)
			new_stretches.append(stretches[already] if already >= 0 and s.z > 0 else lengths[k])
		for i in part.size():
			smooth_surface[s.x + i] = part[i]
		for i in range(s.x, s.y + 1):
			sense[i] = s.z
	return { mirror = smooth_surface, falls = new_falls, stretches = new_stretches, sense = sense }


## Splits the course at its high and low points. Per piece: from, to and 1 if it goes downhill, otherwise -1.
static func _decompose_course(mirror: PackedFloat32Array) -> Array[Vector3i]:
	const NOTICEABLE := 0.05 ## Smaller humps do not change the direction.
	var out: Array[Vector3i] = []
	var start_point := 0
	var direction := 0
	var high := 0
	var deep := 0
	for i in mirror.size():
		if mirror[i] > mirror[high]: high = i
		if mirror[i] < mirror[deep]: deep = i
		var create_new := 1 if mirror[high] - mirror[i] > NOTICEABLE else -1 if mirror[i] - mirror[deep] > NOTICEABLE else 0
		if create_new == 0:
			continue
		if create_new != direction:
			if direction != 0:
				out.append(Vector3i(start_point, high if create_new == 1 else deep, direction))
				start_point = out[-1].y
			direction = create_new
		# From here on, only what goes against the direction counts.
		high = i
		deep = i
	out.append(Vector3i(start_point, mirror.size() - 1, -1 if direction == -1 else 1))
	return out


## Finds places where it goes down too steeply for a river. Returns the numbers of the path points before each fall,
## "stretches" additionally receives the length in meters of the slope it overcomes.
## A steep slope becomes a staircase: "mirror" lies in steps there, the pools cut into the slope. How high each
## fall is depends on the terrain, the steeper, the fewer and higher.
func _find_falls(mirror: PackedFloat32Array, stretches: PackedFloat32Array) -> PackedInt32Array:
	var n := mirror.size()
	for i in range(1, n):
		mirror[i] = minf(mirror[i], mirror[i - 1])
	var steep := func(i: int, dist: float) -> bool:
		var here := mirror[i] - mirror[i + 1]
		var a := maxi(i - 1, 0)
		var b := mini(i + 2, n - 1)
		return here >= 0.5 or (here > 0.1 and (mirror[a] - mirror[b]) / ((b - a) * 0.5) > dist)
	var slopes: Array[Vector2i] = []
	var i := 0
	while i < n - 1:
		if not steep.call(i, RIVER_STEEP):
			i += 1
			continue
		var of := i
		var earlier := slopes[-1].y if slopes else 0
		while of > earlier and steep.call(of - 1, RIVER_STEEP_EDGE):
			of -= 1
		i += 1
		while i < n - 1 and steep.call(i, RIVER_STEEP_EDGE):
			i += 1
		if mirror[of] - mirror[i] < WATERFALL_FROM:
			continue
		# A terrace without room for a pool belongs to the same slope.
		if slopes and (of - earlier) * 0.5 < maxf(BASIN_LENGTH, radius * 1.6) * 0.6:
			slopes[-1].y = i
		else:
			slopes.append(Vector2i(of, i))
	var out := PackedInt32Array()
	for h in slopes:
		var top := mirror[h.x]
		var bottom := mirror[h.y]
		var length_m := (h.y - h.x) * 0.5
		# The flatter the slope, the longer the pools. Otherwise lots of small steps would line up there.
		var slot := maxf(BASIN_LENGTH * lerpf(1.7, 1.0, smoothstep(RIVER_STEEP, 1.4, (top - bottom) / length_m)), radius * 1.6)
		var count := clampi(int(length_m / slot + 0.15), 1, maxi(int((top - bottom) / 1.2), 1))
		var beat := (h.y - h.x) / float(count)
		var rims := PackedInt32Array()
		var heights := PackedFloat32Array([top])
		for k in count:
			# The pool lies as high as the slope just before the next edge, so rather inside the mountain than in front of it.
			var afterwards := bottom if k == count - 1 else mirror[h.x + roundi(beat * (k + 1.0))]
			if heights[-1] - afterwards >= WATERFALL_FROM:
				# Slightly offset, so that even slopes do not get stairs that look built.
				var offset := sin((h.x + k) * 12.9898) * 0.1 if count > 1 else 0.0
				rims.append(h.x + int(beat * (k + 0.25 + offset)))
				heights.append(afterwards)
			elif k == count - 1:
				heights[-1] = bottom # Too low for a fall of its own, the last one reaches to here.
		var tier_ := 0
		for j in range(h.x, h.y + 1):
			if tier_ < rims.size() and j > rims[tier_]:
				tier_ += 1
			mirror[j] = heights[tier_]
		out.append_array(rims)
		for k in rims.size():
			stretches.append(length_m / rims.size())
	return out


## Direction in which a fall plunges: at a cliff perpendicular to it, even if the river arrives at an angle. On a longer
## slope it digs itself in and falls in the direction of flow.
func _fall_direction(pos: Vector2, river: Vector2, stretch: float) -> Vector2:
	if stretch > 2.5:
		return river
	var gradient := Vector2.ZERO
	for i in 12:
		var dist := Vector2.from_angle(i * TAU / 12.0) * 1.5
		gradient -= dist * _height(pos + dist)
	var crosswise := gradient.normalized()
	if crosswise.dot(river) < 0.75:
		crosswise = (crosswise + river * 1.5).normalized()
	return crosswise if crosswise.dot(river) > 0.0 else river


## When a river is drawn over again, its new falls take the place of the old ones.
func _forget_falls(path: PackedVector2Array, falls: PackedInt32Array, stretches: PackedFloat32Array) -> void:
	var remains := PackedFloat32Array()
	for i in range(0, _d.falls.size(), 4):
		var center := Vector2(_d.falls[i] + _d.falls[i + 2], _d.falls[i + 1] + _d.falls[i + 3]) * 0.5
		var replaced := false
		for k in falls.size():
			var broad := ceili(stretches[k] / 0.5) + 2
			for j in range(maxi(falls[k] - broad, 0), mini(falls[k] + broad, path.size() - 1) + 1):
				replaced = replaced or center.distance_to(path[j]) < minf(radius, 1.5)
		if not replaced:
			remains.append_array(_d.falls.slice(i, i + 4))
	_d.falls = remains


func _remember_fall(pos: Vector2, direction: Vector2, river: Vector2) -> void:
	if not _d.is_on_map(pos):
		return # It belongs to the neighboring map.
	var width := (radius + 0.1) / maxf(direction.dot(river), 0.6)
	# From left to right such that right_of() points downstream.
	var lengthwise := Vector2(direction.y, -direction.x)
	var a := pos - lengthwise * width
	var b := pos + lengthwise * width
	_d.falls = _d.falls + PackedFloat32Array([a.x, a.y, b.x, b.y])


## Finds the nearest segment for all points within "range_m" meters around the path.
func _along(path: PackedVector2Array, range_m: float, ranges := PackedFloat32Array()) -> Dictionary:
	var reached := range_m ## The points are ordered by this, regardless of how narrow the search is.
	if ranges: # Each segment has its own range, the largest of them sets the search area.
		var sorted := ranges.duplicate()
		sorted.sort()
		range_m = minf(range_m, sorted[-1])
	var n := _d.points()
	var half := _d.size * 0.5
	var spacings := PackedFloat32Array()
	spacings.resize(n * n)
	spacings.fill(INF)
	var stretch := PackedInt32Array()
	stretch.resize(n * n)
	var share := PackedFloat64Array()
	share.resize(n * n)
	var total := Rect2i()
	var longest := 0.001
	var squares := PackedFloat64Array([0.0])
	var at_first: Array[PackedInt32Array] = [] ## For each segment, the points it is the first to reach. That way they stay ordered along the path.
	at_first.resize(path.size())
	for s in range(1, path.size()):
		var r := _d.region_between(path[s - 1], path[s], range_m)
		squares.append(maxf((path[s] - path[s - 1]).length_squared(), 0.000001))
		longest = maxf(longest, path[s].distance_to(path[s - 1]))
		if r.has_area():
			total = total.merge(r) if total.has_area() else r
	for z in range(total.position.y, total.end.y):
		var before := 0
		for x in range(total.position.x, total.end.x):
			var pos := Vector2(x * Data.CELL - half, z * Data.CELL - half)
			var i := z * n + x
			# The nearest segment is usually right next to that of the neighboring point. It cannot be farther away than that one.
			var boundary := range_m
			if before == 0 and z > total.position.y:
				before = stretch[i - n]
			if before:
				var toward := path[before] - path[before - 1]
				var of := pos - path[before - 1]
				boundary = minf(boundary, (of - toward * clampf(of.dot(toward) / squares[before], 0.0, 1.0)).length())
			var near := range_m
			var first_item := 0
			var s := 1
			while s < squares.size():
				var a := path[s - 1]
				var dist := path[s] - a
				var p := pos - a
				var t := clampf(p.dot(dist) / squares[s], 0.0, 1.0)
				var e := (p - dist * t).length()
				if first_item == 0 and e < reached:
					first_item = s
				if e < near:
					near = e
					spacings[i] = e
					stretch[i] = s
					share[i] = t
				# With each segment the path gets closer by at most its length. All those up to that point cannot win.
				s += 1 + int(maxf(e - (minf(near, boundary) if first_item else reached) - 0.001, 0.0) / longest)
			before = stretch[i]
			if before == 0:
				continue
			if ranges and near >= ranges[before]:
				spacings[i] = INF
			else:
				at_first[first_item].append(i)
	var points := PackedInt32Array()
	for list in at_first:
		points.append_array(list)
	return { region = total, points = points, spacing = spacings, stretch = stretch, share = share }
