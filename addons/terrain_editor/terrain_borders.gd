@tool
extends RefCounted
## Matches the borders of neighboring maps to each other: heights, grounds, tint and water.
##
## Unlike TerrainData.connect_side() it only evens out what differs. Where two maps already match,
## nothing changes, so it may run after every stroke without gradually pulling the edge flat.

const Data := preload("terrain_data.gd")
const LAYERS_MASK := Data.Layer.HEIGHT | Data.Layer.GROUND | Data.Layer.GRASS | Data.Layer.WATER | Data.Layer.COLOR
const GROUND_FROM := 8 ## Nobody sees smaller differences, the edge point alone evens those out.
const FIELDS: Array[StringName] = [&"ground_a", &"ground_b", &"tint", &"grass_shape"]
const CUSTOM_FIELDS: Array[StringName] = [&"ground_c", &"ground_d", &"ground_e", &"ground_f"] ## Compared by surface, each map has its own order.

var maps: Array[TerrainData] = []

var _height := PackedFloat32Array() ## How high each map lies in the scene.
var _points: Array[PackedInt32Array] = [] ## For each spot where maps touch: map, grid point, map, grid point, ...
var _foreign := {} ## Surfaces for which one of the maps has no room. They end at the border.
var _partner: Array[Array] = [] ## For each map and side the number in _points for every edge point, or -1. Empty: nobody lies there.


## "positions" are the centers of the maps in the scene.
func _init(maps_: Array[TerrainData], positions: Array[Vector3]) -> void:
	maps = maps_
	var occupied := {} ## Position in the shared grid -> map and grid point of everyone involved.
	for k in maps.size():
		_height.append(positions[k].y)
		var d := maps[k]
		var n := d.points()
		var corner := Vector2i(((Vector2(positions[k].x, positions[k].z) - Vector2.ONE * d.size * 0.5) / Data.CELL).round())
		var already := {}
		for side: Data.MapSide in 4:
			for lengthwise in n:
				var i := d._edge_point(side, lengthwise, 0)
				if already.has(i):
					continue
				already[i] = true
				var spot := corner + Vector2i(i % n, i / n)
				if not occupied.has(spot):
					occupied[spot] = PackedInt32Array()
				occupied[spot].append(k)
				occupied[spot].append(i)
	var number_id: Array[Dictionary] = []
	for k in maps.size():
		number_id.append({})
	for involved: PackedInt32Array in occupied.values():
		if involved.size() < 4:
			continue
		for b in range(0, involved.size(), 2):
			number_id[involved[b]][involved[b + 1]] = _points.size()
		_points.append(involved)
	for k in maps.size():
		var sides := []
		for side: Data.MapSide in 4:
			var here := PackedInt32Array()
			var amount := 0
			for lengthwise in maps[k].points():
				here.append(number_id[k].get(maps[k]._edge_point(side, lengthwise, 0), -1))
				amount += int(here[-1] >= 0)
			sides.append(here if amount > 1 else PackedInt32Array()) # A corner alone belongs to the side next to it.
		_partner.append(sides)


## Does an area touch the edge where another map lies?
func at_edge(map: int, region: Rect2i) -> bool:
	var n := maps[map].points()
	return region.has_area() and ((_partner[map][Data.MapSide.NORTH] and region.position.y <= 0) or (_partner[map][Data.MapSide.WEST] and region.position.x <= 0) \
			or (_partner[map][Data.MapSide.SOUTH] and region.end.y >= n) or (_partner[map][Data.MapSide.EAST] and region.end.x >= n))


## Number of spots where the maps do not match.
func open_items() -> int:
	var amount := 0
	for p in _points.size():
		amount += int(not _fits(p, maps))
	return amount


## Matches all borders. "leads" are the maps the others follow, without it they meet in the middle.
## With "before", the state of the maps before the last stroke, only where they still matched back then and "leads"
## has changed several of them. That way a stroke across the border does not tear a gap.
## Returns { map, region, layers_mask, previous, following } for each changed map.
func match_borders(transition: float, leads := PackedInt32Array(), before: Array[TerrainData] = []) -> Array[Dictionary]:
	if maps.any(func(d: TerrainData) -> bool: return not d.grass_shape.is_empty()): # Otherwise "default" would be mixed in as 0.
		for d in maps:
			d.ensure_grass_shape()
	_make_room()
	var targets := {}
	for p in _points.size():
		if _fits(p, maps):
			continue
		if before:
			var painted := 0
			for b in range(0, _points[p].size(), 2):
				painted += int(_points[p][b] in leads)
			if painted < 2 or not _fits(p, before):
				continue
		targets[p] = _target(p, leads)
	var out: Array[Dictionary] = []
	if targets.is_empty():
		return out
	var depth := maxi(ceili(transition / Data.CELL), 2)
	if before.is_empty():
		_smooth_corners(targets, leads, depth)
	for k in maps.size():
		var step_size := _fit_to_ground(k, targets, depth)
		if step_size:
			out.append(step_size)
	return out


## Each map has to know the custom surfaces that arrive at its borders.
func _make_room() -> void:
	_foreign.clear()
	if maps.all(func(d: TerrainData) -> bool: return d.ground_c.is_empty()):
		return
	var arrive := {} ## Map -> surfaces next door.
	for involved in _points:
		var surfaces := {}
		for b in range(0, involved.size(), 2):
			surfaces.merge(maps[involved[b]].surfaces_at(involved[b + 1]))
		if surfaces:
			for b in range(0, involved.size(), 2):
				arrive.get_or_add(involved[b], {}).merge(surfaces)
	for k: int in arrive:
		for surface: int in arrive[k]:
			if maps[k].take_ground(surface) < 0:
				break # Then there is no room for the others either.
		for surface: int in arrive[k]:
			if maps[k].ground_of(surface) < 0:
				_foreign[surface] = true


func _surfaces(d: TerrainData, i: int) -> Dictionary:
	var out := d.surfaces_at(i)
	for surface: int in _foreign:
		out.erase(surface)
	return out


## The values a map should get, field -> four numbers. -1: this one stays as it is.
func _wanted(d: TerrainData, target: Dictionary) -> Dictionary:
	var out := {}
	for field in FIELDS:
		out[field] = PackedInt32Array(Array(target.fields[field]))
	for f in CUSTOM_FIELDS.size():
		var values := PackedInt32Array()
		for c in 4:
			var surface := d.surface_of(Data.CUSTOM_FROM + f * 4 + c)
			values.append(-1 if _foreign.has(surface) else target.surfaces.get(surface, 0))
		out[CUSTOM_FIELDS[f]] = values
	return out


## Matches one side of a map to a neighbor, everywhere and not only where it differs. Returns { region, previous, following }.
static func connect_side(d: TerrainData, side: Data.MapSide, neighbor: TerrainData, transition: float, lengthwise := 0, height := 0.0) -> Dictionary:
	if neighbor.water:
		d.ensure_water()
	var region := d.edge_strip(side, transition)
	var previous := d.read(region, LAYERS_MASK)
	previous.connected = d.connected
	d.connect_side(side, neighbor, transition, lengthwise, height)
	var following := d.read(region, LAYERS_MASK)
	following.connected = d.connected
	return { region = region, previous = previous, following = following }


## A new, even map of the same size that lies on this side of the old one and already matches it there.
static func new_neighbor(old: TerrainData, side: Data.MapSide, transition: float) -> TerrainData:
	var d := TerrainData.create_new(old.size)
	var edge := range(old.points()).map(func(i: int) -> int: return old._edge_point(side, i, 0))
	# Without the bed of lakes and the sea. Otherwise the land would lie so low that their water runs along the whole border.
	var dry := edge.filter(func(p: int) -> bool: return old.water.is_empty() or old.water[p] < old.heights[p])
	var points: Array = dry if dry else edge
	d.heights.fill(points.reduce(func(sum: float, p: int) -> float: return sum + old.heights[p], 0.0) / points.size())
	d.connect_side(TerrainData.opposite(side), old, transition)
	return d


## The node for a map on this side of the old one, with the same settings. It still has to be added next to it.
static func new_world(old: TerrainWorld, side: Data.MapSide, data: TerrainData) -> TerrainWorld:
	var t := TerrainWorld.new()
	t.name = "TerrainWorld"
	t.data = data
	for what: StringName in [&"appearance", &"player", &"grass_view_distance", &"grass_shadow", &"model_details", &"soft_transition", &"grid_size", &"ground_shader", &"hills_occlude", &"collision_layer", &"collision_mask", &"water_blocks"]:
		t.set(what, old.get(what))
	var way := TerrainData.outside(side)
	t.position = old.position + Vector3(way.x, 0, way.y) * (old.data.size + data.size) * 0.5
	return t


static func _word_text(field: PackedByteArray, i: int) -> int:
	return field.decode_u32(i * 4) if field else 0


func _fits(p: int, of: Array[TerrainData]) -> bool:
	var involved := _points[p]
	var a := of[involved[0]]
	var i := involved[1]
	var high := _height[involved[0]]
	for b in range(2, involved.size(), 2):
		var c := of[involved[b]]
		var j := involved[b + 1]
		var dist := high - _height[involved[b]]
		if absf(a.heights[i] + dist - c.heights[j]) > 0.0005:
			return false
		var here := a.water[i] if a.water else Data.NO_WATER
		var over_there := c.water[j] if c.water else Data.NO_WATER
		if (here > Data.NO_WATER) != (over_there > Data.NO_WATER) or (here > Data.NO_WATER and absf(here + dist - over_there) > 0.0005):
			return false
		if _word_text(a.ground_a, i) != _word_text(c.ground_a, j) or _word_text(a.ground_b, i) != _word_text(c.ground_b, j) or _word_text(a.tint, i) != _word_text(c.tint, j) or not a.grass_values(i).is_equal_approx(c.grass_values(j)) or a.grass_type_at(i) != c.grass_type_at(j) \
				or _surfaces(a, i) != _surfaces(c, j):
			return false
		if (a.slope_kind[i] if a.slope_kind else 0) != (c.slope_kind[j] if c.slope_kind else 0) or (a.slope_coverage[i] if a.slope_coverage else 0) != (c.slope_coverage[j] if c.slope_coverage else 0):
			return false
	return true


## What should be at this spot on all maps. The heights apply in the scene, not within a map.
func _target(p: int, leads: PackedInt32Array) -> Dictionary:
	var involved := _points[p]
	var who := PackedInt32Array()
	for b in range(0, involved.size(), 2):
		if involved[b] in leads:
			who.append(b)
	if who.is_empty():
		who = PackedInt32Array(range(0, involved.size(), 2))
	var out := { height = 0.0, water = Data.NO_WATER, kind = 0, current = Vector2.ZERO, slope = 0, coverage = 0, grass = null, fields = {}, surfaces = {} }
	var mirror := 0.0
	var wet := 0
	for b in who:
		var d := maps[involved[b]]
		var i := involved[b + 1]
		out.height += (d.heights[i] + _height[involved[b]]) / who.size()
		if d.water and d.water[i] > Data.NO_WATER:
			if wet == 0:
				out.kind = d.water_kind[i] if d.water_kind else Data.WaterKind.LAKE
				out.current = d.current_toward(i)
			mirror += d.water[i] + _height[involved[b]]
			wet += 1
		if d.slope_kind and out.slope == 0:
			out.slope = d.slope_kind[i]
		if d.slope_coverage:
			out.coverage = maxi(out.coverage, d.slope_coverage[i])
	if wet:
		out.water = mirror / wet
	for field in FIELDS:
		var sum_total := PackedInt32Array([0, 0, 0, 0])
		for b in who:
			var values: PackedByteArray = maps[involved[b]].get(field)
			if values:
				for c in 4:
					sum_total[c] += values[involved[b + 1] * 4 + c]
		var bytes := PackedByteArray([0, 0, 0, 0])
		for c in 4:
			bytes[c] = roundi(sum_total[c] / float(who.size()))
		out.fields[field] = bytes
	for b in who:
		var surfaces := _surfaces(maps[involved[b]], involved[b + 1])
		for surface: int in surfaces:
			out.surfaces[surface] = out.surfaces.get(surface, 0) + surfaces[surface]
	for surface: int in out.surfaces.keys():
		out.surfaces[surface] = roundi(out.surfaces[surface] / float(who.size()))
		if out.surfaces[surface] == 0:
			out.surfaces.erase(surface)
	if who.size() > 1: # Tall grass is either there completely or not at all.
		out.fields[&"ground_b"][3] = maps[involved[who[0]]].ground_b[involved[who[0] + 1] * 4 + 3]
	# A model and its dimensions cannot be averaged, here one map dictates everything.
	out.grass = maps[involved[who[0]]].grass_type_at(involved[who[0] + 1])
	if out.grass or Array(who).any(func(b: int) -> bool: return maps[involved[b]].grass_type_at(involved[b + 1]) != null):
		out.fields[&"grass_shape"] = Data.as_grass_bytes(maps[involved[who[0]]].grass_values(involved[who[0] + 1]))
	return out


## Where more than two maps meet, the shared point usually lies differently from the borders that converge there.
## They therefore rise or fall smoothly towards it.
func _smooth_corners(targets: Dictionary, leads: PackedInt32Array, depth: int) -> void:
	var finished := {}
	for corner: int in targets.keys():
		if _points[corner].size() < 6:
			continue
		for b in range(0, _points[corner].size(), 2):
			for partner: PackedInt32Array in _partner[_points[corner][b]]:
				var start_point := partner.find(corner)
				if start_point < 0:
					continue
				for sense: int in [-1, 1]:
					for dist in range(1, depth):
						var spot := start_point + dist * sense
						if spot < 0 or spot >= partner.size() or partner[spot] < 0 or _points[partner[spot]].size() != 4:
							break
						var p := partner[spot]
						if finished.has(p):
							continue
						finished[p] = true
						# How high the corner would lie if only these two maps met there.
						var sum_total := 0.0
						var amount := 0
						var both := PackedInt32Array([_points[p][0], _points[p][2]])
						var leading := Array(both).filter(func(k: int) -> bool: return k in leads)
						for c in range(0, _points[corner].size(), 2):
							var k := _points[corner][c]
							if k in (leading if leading else Array(both)):
								sum_total += maps[k].heights[_points[corner][c + 1]] + _height[k]
								amount += 1
						var difference: float = targets[corner].height - sum_total / maxi(amount, 1)
						if amount == 0 or absf(difference) < 0.0005:
							continue
						if not targets.has(p):
							targets[p] = _target(p, leads)
						targets[p].height += difference * (1.0 - smoothstep(0.0, depth, dist))


func _fit_to_ground(k: int, targets: Dictionary, depth: int) -> Dictionary:
	var d := maps[k]
	var n := d.points()
	# For each side, what changes at which edge point: lengthwise -> [height, target, share]. Next to the neighbor it eases out.
	var columns: Array[Dictionary] = [{}, {}, {}, {}]
	var region := Rect2i()
	for side: Data.MapSide in 4:
		var partner: PackedInt32Array = _partner[k][side]
		if partner.is_empty():
			continue
		for lengthwise in n:
			if partner[lengthwise] >= 0:
				var target: Variant = targets.get(partner[lengthwise])
				if target and not _reached(k, d._edge_point(side, lengthwise, 0), target):
					columns[side][lengthwise] = [target.height - _height[k] - d.heights[d._edge_point(side, lengthwise, 0)], target, 1.0]
				continue
			for dist in range(1, depth):
				var next_to := lengthwise - dist if lengthwise >= dist and partner[lengthwise - dist] >= 0 else lengthwise + dist
				if next_to < n and partner[next_to] >= 0:
					var target: Variant = targets.get(partner[next_to])
					if target and not _reached(k, d._edge_point(side, next_to, 0), target):
						columns[side][lengthwise] = [target.height - _height[k] - d.heights[d._edge_point(side, next_to, 0)], target, 1.0 - smoothstep(0.0, depth, dist)]
					break
		if columns[side].is_empty():
			continue
		var of: int = columns[side].keys().min()
		var until: int = columns[side].keys().max()
		for lengthwise: int in [of, until]:
			for t: int in [0, mini(depth, n) - 1]:
				var i := d._edge_point(side, lengthwise, t)
				var here := Rect2i(i % n, i / n, 1, 1)
				region = region.merge(here) if region.has_area() else here
	if not region.has_area():
		return {}

	for target: Dictionary in targets.values():
		if target.water > Data.NO_WATER: d.ensure_water()
		if target.current: d.ensure_current()
		if target.slope: d.ensure_slope_kinds()
		if target.coverage: d.ensure_coverage()
		if target.grass: d.ensure_grass_kind()
		if target.fields[&"tint"].decode_u32(0): d.ensure_tint()
		for surface: int in target.surfaces:
			if d.ground_of(surface) >= Data.CUSTOM_FROM + Data.CUSTOM_SLOTS / 2: d.ensure_more_grounds()
			else: d.ensure_custom_grounds()
	var previous := d.read(region, LAYERS_MASK)
	previous.connected = d.connected
	var fields := {}
	for field in FIELDS + CUSTOM_FIELDS:
		if d.get(field):
			fields[field] = d.get(field)

	for side: Data.MapSide in 4:
		for lengthwise: int in columns[side]:
			var dist: float = columns[side][lengthwise][0]
			var target: Dictionary = columns[side][lengthwise][1]
			var sideways: float = columns[side][lengthwise][2]
			var edge := d._edge_point(side, lengthwise, 0)
			var free_slot: bool = _partner[k][side][lengthwise] < 0
			var wanted := _wanted(d, target)
			var other_ground := _differs(fields, wanted, edge)
			var other_slope: bool = d.slope_kind and d.slope_kind[edge] != target.slope
			var other_coverage: bool = d.slope_coverage and d.slope_coverage[edge] != target.coverage
			if absf(dist) < 0.0005 and not other_ground and not other_slope and not other_coverage:
				continue
			var with_model: bool = d.grass_kind and (target.grass or d.grass_type_at(edge))
			for t in range(0 if free_slot else 1, mini(depth, n)):
				var share := (1.0 - smoothstep(0.0, depth, t)) * sideways * _priority(k, side, lengthwise, t)
				if share <= 0.0:
					continue
				var i := d._edge_point(side, lengthwise, t)
				d.heights[i] += dist * share
				if other_ground:
					var covers := clampf(share * 1.6, 0.0, 1.0)
					for field: StringName in fields:
						var target_value: PackedInt32Array = wanted[field]
						for c in 4:
							if target_value[c] >= 0 and (field != &"ground_b" or c < 3) and not (field == &"grass_shape" and with_model): # Dimensions of models and blades do not mix.
								fields[field][i * 4 + c] = roundi(lerpf(fields[field][i * 4 + c], target_value[c], covers))
				if other_slope and share > 0.5:
					d.slope_kind[i] = target.slope
				if other_coverage:
					d.slope_coverage[i] = roundi(lerpf(d.slope_coverage[i], target.coverage, clampf(share * 1.6, 0.0, 1.0)))
	# The edge points themselves match exactly, even at corners where more than two maps meet.
	for side: Data.MapSide in 4:
		for lengthwise: int in columns[side]:
			if _partner[k][side][lengthwise] < 0:
				continue
			var target: Dictionary = columns[side][lengthwise][1]
			var i := d._edge_point(side, lengthwise, 0)
			d.heights[i] = target.height - _height[k]
			var wanted := _wanted(d, target)
			for field: StringName in fields:
				for c in 4:
					if wanted[field][c] >= 0:
						fields[field][i * 4 + c] = wanted[field][c]
			if d.slope_kind:
				d.slope_kind[i] = target.slope
			if d.slope_coverage:
				d.slope_coverage[i] = target.coverage
			if d.grass_kind:
				d.grass_kind[i] = maxi(d.grass_index(target.grass), 0)
	for field: StringName in fields:
		d.set(field, fields[field])
	if d.water:
		for side: Data.MapSide in 4:
			for lengthwise: int in columns[side]:
				if _partner[k][side][lengthwise] >= 0:
					_route_water(k, side, lengthwise, columns[side][lengthwise][1], mini(depth, n))
	for side in 4:
		if columns[side]:
			d.connected |= 1 << side
	d.modified = true
	var following := d.read(region, LAYERS_MASK)
	following.connected = d.connected
	return { map = k, region = region, layers_mask = LAYERS_MASK, previous = previous, following = following }


## Is what should go here already at this edge point?
func _reached(k: int, i: int, target: Dictionary) -> bool:
	var d := maps[k]
	var mirror := d.water[i] if d.water else Data.NO_WATER
	if absf(d.heights[i] + _height[k] - target.height) > 0.0001 or (mirror > Data.NO_WATER) != (target.water > Data.NO_WATER) \
			or (mirror > Data.NO_WATER and absf(mirror + _height[k] - target.water) > 0.0001) or (d.slope_kind[i] if d.slope_kind else 0) != target.slope \
			or (d.slope_coverage[i] if d.slope_coverage else 0) != target.coverage:
		return false
	return _surfaces(d, i) == target.surfaces and FIELDS.all(func(field: StringName) -> bool: return _word_text(d.get(field), i) == target.fields[field].decode_u32(0))


static func _differs(fields: Dictionary, wanted: Dictionary, i: int) -> bool:
	for field: StringName in fields:
		for c in 4:
			if wanted[field][c] >= 0 and absi(fields[field][i * 4 + c] - wanted[field][c]) > GROUND_FROM and (field != &"ground_b" or c < 3):
				return true
	return false


## In the corners several sides share a point. The closer it is to one of them, the more that one counts. Points on the
## border to another map belong entirely to that border, otherwise that map would no longer match.
func _priority(k: int, side: Data.MapSide, lengthwise: int, t: int) -> float:
	var n := maps[k].points()
	var sum_total := 1.0 / maxf(t, 0.5)
	var here := sum_total
	var beginning := Data.MapSide.WEST if side in [Data.MapSide.NORTH, Data.MapSide.SOUTH] else Data.MapSide.NORTH
	var spot := t if side in [Data.MapSide.NORTH, Data.MapSide.WEST] else n - 1 - t
	for other: Array in [[beginning, lengthwise, spot], [Data.opposite(beginning), n - 1 - lengthwise, spot], [Data.opposite(side), n - 1 - t, lengthwise]]:
		var partner: PackedInt32Array = _partner[k][other[0]]
		if partner.is_empty() or partner[other[2]] < 0:
			continue
		if other[1] == 0:
			return 0.0
		sum_total += 1.0 / other[1]
	return here / sum_total


## Sets the edge point to the water of the target and carries it into the map as far as the terrain lies below it.
func _route_water(k: int, side: Data.MapSide, lengthwise: int, target: Dictionary, depth: int) -> void:
	var d := maps[k]
	var edge := d._edge_point(side, lengthwise, 0)
	var old := d.water[edge]
	if target.water <= Data.NO_WATER:
		if old > Data.NO_WATER:
			d.water[edge] = Data.NO_WATER
			if d.current_x:
				d.set_current(edge, Vector2.ZERO)
		return
	var mirror: float = target.water - _height[k]
	var was_wet := old > Data.NO_WATER
	for t in depth:
		var i := d._edge_point(side, lengthwise, t)
		if t > 0 and _priority(k, side, lengthwise, t) <= 0.0:
			break
		if was_wet:
			if d.water[i] <= Data.NO_WATER:
				break
			d.water[i] += (mirror - old) * (1.0 - smoothstep(0.0, depth, t))
		else:
			if t > 0 and (d.water[i] > Data.NO_WATER or d.heights[i] >= mirror):
				break
			d.water[i] = mirror
			d.water_kind[i] = target.kind
			if d.current_x:
				d.set_current(i, target.current)
		d.water_target[i] = maxf(d.water[i] - d.heights[i], 0.0)
	d.water[edge] = mirror
