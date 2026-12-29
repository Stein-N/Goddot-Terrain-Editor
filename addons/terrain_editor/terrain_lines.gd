extends RefCounted
## Stores rivers, roads and rows so that they can be changed later.
##
## Rows are walls, fences, hedges, jetties and bridges. They do not change the ground and therefore stand on their own, see
## _change_row(). For rivers and roads:
## When changing one, the line and all lines drawn over it later are taken back in turn and redrawn. Whatever
## has been done to the ground with other brushes since then is preserved.

const Data := preload("terrain_data.gd")
const RiverNetwork := preload("terrain_river_network.gd")
const CENTER := 2048
const CORNER := deg_to_rad(30.0) ## Sharper bends between two connected rows become a corner.
const HIT := 0.35 ## Two parts of a row are this close to each other, see terrain_chain.gd.
## These brush values define a line.
const SETTINGS := {
	TerrainLine.Kind.RIVER: [&"radius", &"depth", &"depth_mode", &"depth_from", &"depth_to", &"variation_amount", &"current", &"shore_walkable", &"sandy_shore"],
	TerrainLine.Kind.ROAD: [&"radius", &"ground", &"road_flatten", &"ends_height", &"irregular", &"irregular_shape", &"hard_edge"],
}
const LAYER_ROW := Data.Layer.OBJECTS | Data.Layer.LINES
const LAYERS_MASK := Data.Layer.HEIGHT | Data.Layer.GROUND | Data.Layer.GRASS | Data.Layer.WATER | Data.Layer.LINES

#region Remembering

static func _target_pos(i: int, n: int) -> int:
	var center := (n - 1) / 2
	return (i / n - center + CENTER) * CENTER * 2 + i % n - center + CENTER


## Position in the arrays of the map, or -1 if it is no longer on it.
static func _from_pos(pos: int, n: int) -> int:
	var center := (n - 1) / 2
	var x := pos % (CENTER * 2) - CENTER + center
	var z := pos / (CENTER * 2) - CENTER + center
	return z * n + x if x >= 0 and z >= 0 and x < n and z < n else -1


## Positions where two arrays differ. "per" is the number of values per position.
static func _differences(old: Variant, create_new: Variant, per: int, region: Rect2i, n: int, out: Dictionary) -> void:
	const PIECE := 32
	if old.size() != n * n * per or create_new.size() != old.size():
		return
	for z in range(region.position.y, region.end.y):
		for dist in range(region.position.x, region.end.x, PIECE):
			var of := z * n + dist
			var until := z * n + mini(dist + PIECE, region.end.x)
			if old.slice(of * per, until * per) == create_new.slice(of * per, until * per):
				continue
			for i in range(of, until):
				for k in per:
					if old[i * per + k] != create_new[i * per + k]:
						out[i] = true
						break


## Records what a stroke changed between "old" and "create_new".
static func remember(kind: TerrainLine.Kind, brush: RefCounted, path: PackedVector2Array, old: TerrainData, create_new: TerrainData, region: Rect2i) -> TerrainLine:
	var l := TerrainLine.new()
	l.kind = kind
	l.dragged = path.duplicate()
	l.points = simplify_line(path)
	for what: StringName in SETTINGS[kind]:
		l.settings[what] = brush.get(what)
	var n := create_new.points()
	region = region.intersection(create_new.everything())
	var spots := {}
	_differences(old.heights, create_new.heights, 1, region, n, spots)
	for i: int in spots:
		l.height_positions.append(_target_pos(i, n))
		l.height_before.append(old.heights[i])
		l.height_after.append(create_new.heights[i])
	spots.clear()
	_differences(old.ground_a, create_new.ground_a, 4, region, n, spots)
	_differences(old.ground_b, create_new.ground_b, 4, region, n, spots)
	if create_new.ground_c:
		_differences(old.ground_c, create_new.ground_c, 4, region, n, spots)
		_differences(old.ground_d, create_new.ground_d, 4, region, n, spots)
	if create_new.ground_e:
		_differences(old.ground_e, create_new.ground_e, 4, region, n, spots)
		_differences(old.ground_f, create_new.ground_f, 4, region, n, spots)
	var per_spot := 24 if create_new.ground_e else (16 if create_new.ground_c else 8)
	for i: int in spots:
		l.ground_positions.append(_target_pos(i, n))
		l.ground_before.append_array(_ground(old, i, per_spot))
		l.ground_after.append_array(_ground(create_new, i, per_spot))
	spots.clear()
	if create_new.road_edge:
		var before := [old.road_ground, old.road_edge]
		if old.road_edge.is_empty(): # This is the first road with a hard edge.
			before = [PackedByteArray(), PackedByteArray()]
			for field: PackedByteArray in before:
				field.resize(n * n)
		_differences(before[0], create_new.road_ground, 1, region, n, spots)
		_differences(before[1], create_new.road_edge, 1, region, n, spots)
		for i: int in spots:
			l.edge_positions.append(_target_pos(i, n))
			l.edge_before.append_array(PackedByteArray([before[0][i], before[1][i]]))
			l.edge_after.append_array(PackedByteArray([create_new.road_ground[i], create_new.road_edge[i]]))
		spots.clear()
	if create_new.water and old.water:
		_differences(old.water, create_new.water, 1, region, n, spots)
		_differences(old.water_target, create_new.water_target, 1, region, n, spots)
		_differences(old.water_kind, create_new.water_kind, 1, region, n, spots)
		if create_new.current_x:
			_differences(old.current_x, create_new.current_x, 1, region, n, spots)
			_differences(old.current_z, create_new.current_z, 1, region, n, spots)
		for i: int in spots:
			l.water_positions.append(_target_pos(i, n))
			for pair: Array in [[old, l.water_before, l.river_before], [create_new, l.water_after, l.river_after]]:
				var d: TerrainData = pair[0]
				pair[1].append_array(PackedFloat32Array([d.water[i], d.water_target[i]]))
				pair[2].append_array(PackedByteArray([d.water_kind[i], d.current_x[i] if d.current_x else 0, d.current_z[i] if d.current_z else 0]))
	l.falls = _only_in(create_new.falls, old.falls)
	l.falls_before_edit = _only_in(old.falls, create_new.falls)
	return l


## Assigns smoothed banks to the river they lie on. Then they disappear with it when it is moved or deleted,
## instead of being left behind as puddles. Returns the list of lines, unchanged if none is affected.
static func supplement(create_new: TerrainData, old: TerrainData, region: Rect2i) -> Array[TerrainLine]:
	var lines: Array[TerrainLine] = create_new.lines.duplicate()
	var n := create_new.points()
	region = region.intersection(create_new.everything())
	var half := create_new.size * 0.5
	var patch_area := Rect2(Vector2(region.position) * Data.CELL - Vector2.ONE * half, Vector2(region.size) * Data.CELL)
	var near: Array[int] = []
	for k in lines.size():
		if lines[k].kind == TerrainLine.Kind.ROW:
			continue
		var outline := Rect2(lines[k].points[0], Vector2.ZERO)
		for p in lines[k].path_course():
			outline = outline.expand(p)
		if outline.grow(_suffices(lines[k])).intersects(patch_area) and alive(old, lines[k]):
			near.append(k)
	if not near.any(func(k: int) -> bool: return lines[k].kind == TerrainLine.Kind.RIVER):
		return create_new.lines
	# Remembers for each position which line changed it last.
	var owner_id: Array[Dictionary] = [{}, {}, {}]
	for k in near:
		lines[k] = lines[k].duplicate()
		var positions: Array[PackedInt32Array] = [lines[k].height_positions, lines[k].ground_positions, lines[k].water_positions]
		for field in 3:
			for s in positions[field].size():
				owner_id[field][positions[field][s]] = Vector2i(k, s)
	var fields: Array[Dictionary] = [{}, {}, {}]
	_differences(old.heights, create_new.heights, 1, region, n, fields[0])
	for what: Array in [[old.ground_a, create_new.ground_a], [old.ground_b, create_new.ground_b], [old.ground_c, create_new.ground_c], [old.ground_d, create_new.ground_d], [old.ground_e, create_new.ground_e], [old.ground_f, create_new.ground_f]]:
		if what[1]:
			_differences(what[0], what[1], 4, region, n, fields[1])
	for what: Array in [[old.water, create_new.water], [old.water_target, create_new.water_target], [old.water_kind, create_new.water_kind], [old.current_x, create_new.current_x], [old.current_z, create_new.current_z]]:
		if what[1]:
			_differences(what[0], what[1], 1, region, n, fields[2])
	for field in 3:
		for i: int in fields[field]:
			var pos := _target_pos(i, n)
			var whom: Vector2i = owner_id[field].get(pos, Vector2i(-1, -1))
			if whom.x < 0:
				whom.x = _nearest_river(lines, near, Vector2(i % n, i / n) * Data.CELL - Vector2.ONE * half)
				if whom.x < 0:
					continue
			var l := lines[whom.x]
			var s := whom.y
			match field:
				0:
					if s < 0:
						l.height_positions.append(pos)
						l.height_before.append(old.heights[i])
						l.height_after.append(create_new.heights[i])
					else:
						l.height_after[s] += create_new.heights[i] - old.heights[i]
				1:
					var per := l.ground_before.size() / maxi(l.ground_positions.size(), 1)
					if per == 0:
						per = 24 if create_new.ground_e else (16 if create_new.ground_c else 8)
					if s < 0:
						l.ground_positions.append(pos)
						l.ground_before.append_array(_ground(old, i, per))
						l.ground_after.append_array(_ground(create_new, i, per))
					elif l.ground_after.slice(s * per, s * per + per) == _ground(old, i, per):
						var now := _ground(create_new, i, per)
						for c in per:
							l.ground_after[s * per + c] = now[c]
				2:
					var values := PackedFloat32Array([create_new.water[i], create_new.water_target[i]])
					var river := PackedByteArray([create_new.water_kind[i], create_new.current_x[i] if create_new.current_x else 0, create_new.current_z[i] if create_new.current_z else 0])
					if s < 0:
						l.water_positions.append(pos)
						l.water_before.append_array(PackedFloat32Array([old.water[i], old.water_target[i]]))
						l.river_before.append_array(PackedByteArray([old.water_kind[i], old.current_x[i] if old.current_x else 0, old.current_z[i] if old.current_z else 0]))
						l.water_after.append_array(values)
						l.river_after.append_array(river)
					elif absf(old.water[i] - l.water_after[s * 2]) < 0.002 and old.water_kind[i] == l.river_after[s * 3]:
						for c in 2:
							l.water_after[s * 2 + c] = values[c]
						for c in 3:
							l.river_after[s * 3 + c] = river[c]
	return lines


## The river whose bank still includes this place, or -1.
static func _nearest_river(lines: Array[TerrainLine], near: Array[int], p: Vector2) -> int:
	var out := -1
	var next := INF
	for k in near:
		var l := lines[k]
		if l.kind != TerrainLine.Kind.RIVER:
			continue
		var path := l.points
		for s in maxi(path.size() - 1, 1):
			var way := p.distance_to(Geometry2D.get_closest_point_to_segment(p, path[s], path[mini(s + 1, path.size() - 1)])) - _suffices(l)
			if way < minf(next, 0.0):
				next = way
				out = k
	return out


## The shares of all grounds at a position. "per" is 8, with custom ones 16 and from the ninth custom one on 24.
static func _ground(d: TerrainData, i: int, per: int) -> PackedByteArray:
	var out := d.ground_a.slice(i * 4, i * 4 + 4) + d.ground_b.slice(i * 4, i * 4 + 4)
	if per >= 16:
		out += (d.ground_c.slice(i * 4, i * 4 + 4) + d.ground_d.slice(i * 4, i * 4 + 4)) if d.ground_c else PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	if per >= 24:
		out += (d.ground_e.slice(i * 4, i * 4 + 4) + d.ground_f.slice(i * 4, i * 4 + 4)) if d.ground_e else PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	return out


## Segments of four values each that occur in "a" but not in "b".
static func _only_in(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var there := {}
	for i in range(0, b.size(), 4):
		there[b.slice(i, i + 4)] = true
	var out := PackedFloat32Array()
	for i in range(0, a.size(), 4):
		if not there.has(a.slice(i, i + 4)):
			out.append_array(a.slice(i, i + 4))
	return out


## As few points as possible whose curve matches the course to within 40 cm.
static func simplify_line(path: PackedVector2Array) -> PackedVector2Array:
	if path.size() < 3:
		return path.duplicate()
	var remains := { 0: true, path.size() - 1: true }
	var open := [[0, path.size() - 1]]
	while open:
		var pair: Array = open.pop_back()
		var broad := 0.3
		var spot := -1
		for i in range(pair[0] + 1, pair[1]):
			var dist := path[i].distance_to(Geometry2D.get_closest_point_to_segment(path[i], path[pair[0]], path[pair[1]]))
			if dist > broad:
				broad = dist
				spot = i
		if spot >= 0:
			remains[spot] = true
			open.append([pair[0], spot])
			open.append([spot, pair[1]])
	var number_ids := remains.keys()
	number_ids.sort()
	# Drop every point the curve does not need. Packed closely together they would be hard to grab anyway.
	var k := 1
	while k < number_ids.size() - 1:
		var part := number_ids.slice(maxi(k - 2, 0), k) + number_ids.slice(k + 1, k + 3)
		var curve := TerrainLine.curve(PackedVector2Array(part.map(func(i: int) -> Vector2: return path[i])))
		var broad := 0.0
		for i in range(number_ids[k - 1], number_ids[k + 1] + 1):
			var next := INF
			for s in range(1, curve.size()):
				next = minf(next, path[i].distance_squared_to(Geometry2D.get_closest_point_to_segment(path[i], curve[s - 1], curve[s])))
			broad = maxf(broad, next)
		var narrow := path[number_ids[k]].distance_to(path[number_ids[k - 1]]) < 1.5
		if broad < (0.8 if narrow else 0.16):
			number_ids.remove_at(k)
		else:
			k += 1
	return PackedVector2Array(number_ids.map(func(i: int) -> Vector2: return path[i]))

#endregion

#region Changing

## Puts another line in place of a line, null deletes it. Returns { previous, following, region, layers_mask } or {} if
## the new one cannot be drawn. "spot" is then the number of the new line. "way" is the number of a second one
## that disappears entirely in the process, see connect_to(). "added" comes from attach_ends(). Lines connected to it at a
## junction move along.
static func change(d: TerrainData, spot: int, create_new: TerrainLine, way := -1, added := {}) -> Dictionary:
	if d.lines[spot].kind == TerrainLine.Kind.ROW:
		return _change_row(d, spot, create_new, way, added)
	var before := _copy(d)
	var lines: Array[TerrainLine] = d.lines.duplicate()
	for k: int in added:
		lines[k] = added[k]
	var newly_found := pulled_along(d, lines, spot, create_new, way)
	var older_item := lines[spot]
	# Everything drawn later over the old or new position, and whatever in turn lies on top of that.
	var start_point := spot if way < 0 else mini(spot, way)
	var layers_list: Array[TerrainLine] = []
	if way >= 0:
		layers_list.append(lines[way])
	for k: int in newly_found:
		start_point = mini(start_point, k)
		layers_list.append(lines[k])
		if newly_found[k]:
			layers_list.append(newly_found[k])
	var affected: Array[int] = [start_point]
	var latest := spot
	for k: int in added: # A line that starts from another one follows it and therefore lies on top.
		latest = maxi(latest, k)
	for k in range(start_point + 1, lines.size()):
		if k == way or newly_found.has(k):
			affected.append(k)
			continue
		if create_new and k > spot and _do_touch(create_new, lines[k], true) and not _do_touch(older_item, lines[k], true):
			latest = maxi(latest, k) # It was only just moved here, so it lies on top.
		if layers_list.any(func(l: TerrainLine) -> bool: return _do_touch(l, lines[k])):
			affected.append(k)
			layers_list.append(lines[k])
	var region := Rect2i()
	var waters := PackedInt32Array()
	for i in range(affected.size() - 1, -1, -1):
		var l := lines[affected[i]]
		region = _unite(region, _take_back(d, l))
		if l.kind == TerrainLine.Kind.RIVER:
			waters.append_array(l.water_positions)
	var finished := {}
	var order := range(lines.size())
	order.erase(spot)
	order.insert(latest, spot)
	order.erase(way)
	var lying: Array[TerrainLine] = []
	for k: int in order:
		if k not in affected:
			lying.append(lines[k])
			continue
		var l: TerrainLine = newly_found.get(k, lines[k])
		if l == null:
			continue
		var r := _render(d, l, lying)
		if r.is_empty():
			if newly_found.has(k):
				_adopt(d, before)
				return {}
			continue # Another line no longer has room here.
		region = _unite(region, r.region)
		finished[k] = r.line
		lying.append(r.line)
	var result: Array[TerrainLine] = []
	for k: int in order:
		if finished.has(k):
			result.append(finished[k])
		elif k not in affected:
			result.append(lines[k])
	d.lines = result
	# Rivers that flowed into the old course may need a new direction.
	var n := d.points()
	var start := {}
	for pos in waters:
		var i := _from_pos(pos, n)
		for k: int in [i, i - 2, i + 2, i - 2 * n, i + 2 * n]:
			if i >= 0 and k >= 0 and k < d.water.size() and d.water[k] > d.heights[k]:
				start[k] = true
	if start:
		region = _unite(region, RiverNetwork.arrange(d, PackedInt32Array(start.keys()), PackedVector2Array(), older_item.radius(), rings(result)))
	region = region.intersection(d.everything())
	d.modified = true
	return { previous = before.read(region, LAYERS_MASK), following = d.read(region, LAYERS_MASK), region = region, layers_mask = LAYERS_MASK, spot = result.find(finished.get(spot)) }


## Turns two lines of the same kind into one. "spot" determines the width and all other settings. Result as in change().
static func connect_to(d: TerrainData, spot: int, other: int) -> Dictionary:
	if spot == other or not go_together(d.lines[spot], d.lines[other]):
		return {}
	return change(d, spot, linked(d.lines[spot], d.lines[other]), other)


## Two rivers, two roads or two rows of the same category, i.e. wall with wall. A closed line has no end to attach to.
static func go_together(a: TerrainLine, b: TerrainLine) -> bool:
	return not a.is_closed() and not b.is_closed() and a.kind == b.kind and (a.kind != TerrainLine.Kind.ROW or a.type.group() == b.type.group())


## The two ends closest to each other: x is 1 if it is the last one of "a", y the same for "b".
static func nearest_ends(a: TerrainLine, b: TerrainLine) -> Vector2i:
	var best := Vector2i(1, 0)
	var next := INF
	for ends: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0)]:
		var dist := a.points[-ends.x].distance_to(b.points[-ends.y])
		if dist < next:
			next = dist
			best = ends
	return best


## The combined course of two lines. The points of both stay where they are. Only where the ends almost meet do two
## become one. It counts as drawn in the direction of "a".
static func linked(a: TerrainLine, b: TerrainLine) -> TerrainLine:
	var ends := nearest_ends(a, b)
	var points := a.points.duplicate()
	var added := b.points.duplicate()
	var lift := _full_lift(a)
	var added_lift := _full_lift(b)
	var corners := a.corners.duplicate()
	corners.resize(points.size())
	var added_corners := b.corners.duplicate()
	added_corners.resize(added.size())
	var node_ref := a.node_ref.duplicate()
	node_ref.resize(points.size())
	var added_nodes := b.node_ref.duplicate()
	added_nodes.resize(added.size())
	if ends.x == 0:
		points.reverse()
		lift.reverse()
		corners.reverse()
		node_ref.reverse()
	if ends.y == 1:
		added.reverse()
		added_lift.reverse()
		added_corners.reverse()
		added_nodes.reverse()
	var seam := points.size() - 1
	var one := node_ref[-1] == 0 or added_nodes[0] == 0 or node_ref[-1] == added_nodes[0] # Two junctions stay two.
	if one and points[-1].distance_to(added[0]) < maxf(a.radius(), 1.5):
		# A junction stays where it is, otherwise the other lines attached to it would shift too.
		points[-1] = points[-1] if node_ref[-1] else added[0] if added_nodes[0] else (points[-1] + added[0]) * 0.5
		node_ref[-1] = maxi(node_ref[-1], added_nodes[0])
		added_nodes.remove_at(0)
		lift[-1] = (lift[-1] + added_lift[0]) * 0.5
		added.remove_at(0)
		added_lift.remove_at(0)
		added_corners.remove_at(0)
	points.append_array(added)
	lift.append_array(added_lift)
	corners.append_array(added_corners)
	node_ref.append_array(added_nodes)
	if a.kind == TerrainLine.Kind.ROW: # Two walls at an angle should form a corner, not an arc.
		for i in range(maxi(seam, 1), mini(seam + 2, points.size() - 1)):
			if absf((points[i] - points[i - 1]).angle_to(points[i + 1] - points[i])) > CORNER:
				corners[i] = 1
	if ends.x == 0:
		points.reverse()
		lift.reverse()
		corners.reverse()
		node_ref.reverse()
	var create_new := modified(a, points, { &"corners": corners, &"node_ref": node_ref }, lift)
	create_new.dragged = PackedVector2Array()
	# The far end of the second one brings along whatever it is attached to.
	link_up(create_new, ends.x, b.connector[1 - ends.y] if b.has_connector(1 - ends.y) else "", b.directions[1 - ends.y] if b.has_connector(1 - ends.y) else Vector2.ZERO,
			(b.settings.get(&"ends_height", FREE_SLOT) as Vector2)[1 - ends.y])
	return create_new


const FREE_SLOT := Vector2(INF, INF) ## Both ends of a road lie on the ground as it is.

## Attaches an end to a connector, or detaches it with an empty path. Only for lines that are not on the map yet.
static func link_up(l: TerrainLine, end_point: int, path: String, direction := Vector2.ZERO, height := INF) -> void:
	if l.connector.size() != 2:
		if path.is_empty():
			return
		l.connector = PackedStringArray(["", ""])
		l.directions = PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	l.connector[end_point] = path
	l.directions[end_point] = direction if path else Vector2.ZERO
	if l.kind == TerrainLine.Kind.ROAD:
		var heights: Vector2 = l.settings.get(&"ends_height", FREE_SLOT)
		heights[end_point] = height if path else INF
		l.settings[&"ends_height"] = heights
	if l.connector[0].is_empty() and l.connector[1].is_empty():
		l.connector = PackedStringArray()
		l.directions = PackedVector2Array()


## Guides a drawn course exactly into the connectors at its ends. "layers_list" as in redrawn(). Returns { path,
## directions }. With "straight" it stays straight, likewise if the arrow points away from the line.
static func snapped_in(path: PackedVector2Array, layers_list: Array[Dictionary], straight: bool) -> Dictionary:
	const FREE_BEYOND := 1.5
	if path.size() < 2 or (layers_list[0].is_empty() and layers_list[1].is_empty()):
		return { path = path, directions = PackedVector2Array() }
	var ends := PackedVector2Array([layers_list[0].pos if layers_list[0] else path[0], layers_list[1].pos if layers_list[1] else path[-1]])
	var positions := PackedVector2Array([ends[0]])
	if not straight:
		# Nobody aims precisely over the last few meters, so the connector sets the way there.
		var way := 0.0
		for i in range(1, path.size() - 1):
			way += path[i].distance_to(path[i - 1])
			var near := (layers_list[0] and path[i].distance_to(ends[0]) < TerrainLine.RUNUP * FREE_BEYOND) or (layers_list[1] and path[i].distance_to(ends[1]) < TerrainLine.RUNUP * FREE_BEYOND)
			if way >= FREE_BEYOND and not near:
				positions.append(path[i])
				way = 0.0
	positions.append(ends[1])
	var destination := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	for end_point in 2:
		if layers_list[end_point] and not straight:
			destination[end_point] = matching_direction(positions, end_point, layers_list[end_point].direction)
	return { path = TerrainLine.curve_from(positions, PackedByteArray(), destination), directions = destination }


## The direction of a connector, or null if the line would otherwise have to make a U-turn.
static func matching_direction(points: PackedVector2Array, end_point: int, direction: Vector2) -> Vector2:
	var toward := points[1] - points[0] if end_point == 0 else points[-2] - points[-1]
	return direction if toward.normalized().dot(direction) > -0.2 else Vector2.ZERO


## The line after its connector has moved to another place. "layers_list" gives the new position for each end as in
## TerrainConnector.pose_on(), or {}. Nearby points move along, less the farther away they are. The other end stays.
static func redrawn(l: TerrainLine, layers_list: Array[Dictionary]) -> TerrainLine:
	var p := l.points
	var way := PackedFloat32Array([0.0])
	for i in range(1, p.size()):
		way.append(way[-1] + p[i].distance_to(p[i - 1]))
	var points := p.duplicate()
	var weight := PackedFloat32Array()
	var dist := PackedVector2Array()
	weight.resize(p.size())
	dist.resize(p.size())
	for end_point in 2:
		if layers_list[end_point].is_empty():
			continue
		var old := p[-end_point]
		var create_new: Vector2 = layers_list[end_point].pos
		var rotation := l.directions[end_point].angle_to(layers_list[end_point].direction) if l.directions[end_point] and layers_list[end_point].direction else 0.0
		var broad := maxf(minf(maxf(12.0, old.distance_to(create_new) * 3.0), way[-1]), 0.01)
		for i in p.size():
			var s := way[i] if end_point == 0 else way[-1] - way[i]
			var g := 1.0 - smoothstep(0.0, broad, s)
			weight[i] += g
			dist[i] += (create_new + (p[i] - old).rotated(rotation) - p[i]) * g
	for i in p.size():
		points[i] += dist[i] / maxf(weight[i], 1.0)
	for end_point in 2:
		if not layers_list[end_point].is_empty():
			points[-end_point] = layers_list[end_point].pos
	var out := modified(l, points, { &"connector": l.connector, &"directions": l.directions })
	out.dragged = PackedVector2Array()
	for end_point in 2:
		if not layers_list[end_point].is_empty():
			# What was drawn straight stays straight.
			link_up(out, end_point, l.connector[end_point], layers_list[end_point].direction if l.directions[end_point] else Vector2.ZERO, layers_list[end_point].height)
	return out


## Does this end still have to follow a connector in this position?
static func is_slipped(l: TerrainLine, end_point: int, pose: Dictionary) -> bool:
	if l.points[-end_point].distance_to(pose.pos) > 0.01 or (l.directions[end_point] and pose.direction and absf(l.directions[end_point].angle_to(pose.direction)) > 0.005):
		return true
	return l.kind == TerrainLine.Kind.ROAD and absf((l.settings.get(&"ends_height", FREE_SLOT) as Vector2)[end_point] - pose.height) > 0.005


static func _full_lift(l: TerrainLine) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in l.points.size():
		out.append(l.lift_of(i))
	return out


## A line with a different course or different settings. Without "lift" each point keeps its height above the ground.
## The settings may also include "corners", "type", "node_ref", "connector" and "directions". Without the last two,
## an end detaches from its connector as soon as it lies elsewhere.
static func modified(l: TerrainLine, points: PackedVector2Array, settings: Dictionary, lift := PackedFloat32Array()) -> TerrainLine:
	var create_new := TerrainLine.new()
	create_new.kind = l.kind
	create_new.points = points.duplicate()
	create_new.lift = lift.duplicate() if lift else l.lift.duplicate()
	if create_new.lift.size() != points.size():
		create_new.lift = PackedFloat32Array()
	create_new.dragged = l.dragged.duplicate() if points == l.points else PackedVector2Array()
	create_new.settings = l.settings.merged(settings, true)
	create_new.settings.erase(&"corners")
	create_new.settings.erase(&"type")
	create_new.type = settings.get(&"type", l.type)
	create_new.corners = settings.get(&"corners", l.corners_for(points))
	if settings.has(&"corners"):
		create_new.dragged = PackedVector2Array()
	create_new.settings.erase(&"node_ref")
	create_new.node_ref = settings.get(&"node_ref", l.nodes_for(points))
	if create_new.node_ref.count(0) == create_new.node_ref.size():
		create_new.node_ref = PackedInt32Array()
	create_new.settings.erase(&"connector")
	create_new.settings.erase(&"directions")
	create_new.connector = (settings.get(&"connector", l.connector) as PackedStringArray).duplicate()
	create_new.directions = (settings.get(&"directions", l.directions) as PackedVector2Array).duplicate()
	if not settings.has(&"connector"):
		for end_point in 2:
			if create_new.has_connector(end_point) and not points[-end_point].is_equal_approx(l.points[-end_point]):
				link_up(create_new, end_point, "")
	if l.is_closed():
		_close_seam(create_new, l)
	if create_new.corners.count(0) == create_new.corners.size():
		create_new.corners = PackedByteArray()
	return create_new


## In a closed line the first and the last point are the same. If only one of them has changed since "older_item", the other follows.
static func _close_seam(l: TerrainLine, older_item: TerrainLine) -> void:
	var last := l.points.size() - 1
	var at_end := l.points[0] == older_item.points[0] and l.points[-1] != older_item.points[-1]
	l.points[0 if at_end else last] = l.points[-1 if at_end else 0]
	if l.lift:
		var end_lifted := is_equal_approx(l.lift[0], older_item.lift_of(0)) and not is_equal_approx(l.lift[-1], older_item.lift_of(older_item.points.size() - 1))
		l.lift[0 if end_lifted else last] = l.lift[-1 if end_lifted else 0]
	if l.corners.size() == l.points.size():
		var end_bent := l.corners[0] == (older_item.corners[0] if older_item.corners else 0) and l.corners[-1] != l.corners[0]
		l.corners[0 if end_bent else last] = l.corners[-1 if end_bent else 0]
	if l.node_ref:
		var end_tied := l.node_ref[0] == older_item.junction_of(0) and l.node_ref[-1] != l.node_ref[0]
		l.node_ref[0 if end_tied else last] = l.node_ref[-1 if end_tied else 0]


## Can this point attach to something else? With rivers only the ends can: in the middle of the course there would be two water
## levels. A ring has none.
static func can_attach(l: TerrainLine, points: PackedVector2Array, point: int) -> bool:
	return l.kind != TerrainLine.Kind.RIVER or (not l.is_closed() and (point == 0 or point == points.size() - 1))


## While a point is being dragged: the start and end of a closed line move together. Changes the lists passed in.
static func hold_together(l: TerrainLine, points: PackedVector2Array, lift: PackedFloat32Array, point: int) -> void:
	if l.is_closed() and (point == 0 or point == points.size() - 1):
		var other := points.size() - 1 if point == 0 else 0
		points[other] = points[point]
		lift[other] = lift[point]


## The line without one of its points, or null if too few would remain. A closed line stays closed.
static func without_point(l: TerrainLine, point: int) -> TerrainLine:
	var closed := l.is_closed()
	if l.points.size() <= (4 if closed else 2):
		return null
	var points := l.points.duplicate()
	var lift := _full_lift(l)
	var corners := l.corners.duplicate()
	corners.resize(points.size())
	var node_ref := l.node_ref.duplicate()
	node_ref.resize(points.size())
	var at_seam := closed and (point == 0 or point == points.size() - 1)
	if at_seam:
		point = 0
	points.remove_at(point)
	lift.remove_at(point)
	corners.remove_at(point)
	node_ref.remove_at(point)
	if at_seam: # The next point becomes the start and thereby also the end.
		points[-1] = points[0]
		lift[-1] = lift[0]
		corners[-1] = corners[0]
		node_ref[-1] = node_ref[0]
	return modified(l, points, { &"corners": corners, &"node_ref": node_ref }, lift)


## The line with a course that was moved, enlarged or reduced as a whole. "transform" says where each position goes. Points
## keep their role, and what was drawn by hand keeps its exact shape.
static func reshaped(l: TerrainLine, transform: Transform2D) -> TerrainLine:
	var out := modified(l, transform * l.points, {})
	out.dragged = transform * l.dragged
	return out


## "before" are the lines already on the map. At junctions it follows them.
static func _render(d: TerrainData, l: TerrainLine, before: Array[TerrainLine]) -> Dictionary:
	var brush: RefCounted = load("res://addons/terrain_editor/terrain_brush.gd").new()
	brush.active_tool = brush.tool_of(l.kind)
	for what: StringName in l.settings:
		brush.set(what, l.settings[what])
	var path := l.path_course()
	var amount := d.lines.size()
	brush.lift_points = l.points
	brush.lift = l.lift.duplicate()
	brush.partner = partner_of(l, before)
	brush.already = before
	brush.begin(d, path[0])
	brush.line(path)
	if brush.finish().is_empty() or d.lines.size() == amount:
		return {}
	var create_new := d.lines[-1]
	d.lines = d.lines.slice(0, amount)
	# The points stay as they were placed.
	create_new.points = l.points
	create_new.dragged = l.dragged
	create_new.lift = brush.lift
	create_new.connector = l.connector
	create_new.directions = l.directions
	create_new.node_ref = l.node_ref
	return { line = create_new, region = brush.region }


## Reverts what the line changed. If a position has been worked on since then, that work stays.
static func _take_back(d: TerrainData, l: TerrainLine) -> Rect2i:
	var n := d.points()
	var region := Rect2i()
	var h := d.heights
	for k in l.height_positions.size():
		var i := _from_pos(l.height_positions[k], n)
		if i < 0:
			continue
		h[i] = l.height_before[k] if absf(h[i] - l.height_after[k]) < 0.002 else h[i] - (l.height_after[k] - l.height_before[k])
		region = _extend(region, i, n)
	d.heights = h
	var per := l.ground_before.size() / maxi(l.ground_positions.size(), 1)
	for k in l.ground_positions.size():
		var i := _from_pos(l.ground_positions[k], n)
		if i < 0:
			continue
		if per >= 16:
			d.ensure_custom_grounds()
		if per >= 24:
			d.ensure_more_grounds()
		if _ground(d, i, per) == l.ground_after.slice(k * per, k * per + per):
			for c in 4:
				d.ground_a[i * 4 + c] = l.ground_before[k * per + c]
				d.ground_b[i * 4 + c] = l.ground_before[k * per + 4 + c]
				if per >= 16:
					d.ground_c[i * 4 + c] = l.ground_before[k * per + 8 + c]
					d.ground_d[i * 4 + c] = l.ground_before[k * per + 12 + c]
				if per >= 24:
					d.ground_e[i * 4 + c] = l.ground_before[k * per + 16 + c]
					d.ground_f[i * 4 + c] = l.ground_before[k * per + 20 + c]
		region = _extend(region, i, n)
	if l.edge_positions:
		d.ensure_road_edges()
	for k in l.edge_positions.size():
		var i := _from_pos(l.edge_positions[k], n)
		if i < 0:
			continue
		if d.road_ground[i] == l.edge_after[k * 2] and d.road_edge[i] == l.edge_after[k * 2 + 1]:
			d.road_ground[i] = l.edge_before[k * 2]
			d.road_edge[i] = l.edge_before[k * 2 + 1]
		region = _extend(region, i, n)
	if l.water_positions:
		d.ensure_water()
		d.ensure_current()
	for k in l.water_positions.size():
		var i := _from_pos(l.water_positions[k], n)
		if i < 0:
			continue
		# Filled in or painted over as a lake: then the position no longer belongs to this line.
		if absf(d.water[i] - l.water_after[k * 2]) < 0.002 and d.water_kind[i] == l.river_after[k * 3]:
			d.water[i] = l.water_before[k * 2]
			d.water_target[i] = l.water_before[k * 2 + 1]
			d.water_kind[i] = l.river_before[k * 3]
			d.current_x[i] = l.river_before[k * 3 + 1]
			d.current_z[i] = l.river_before[k * 3 + 2]
		region = _extend(region, i, n)
	if l.falls or l.falls_before_edit:
		d.falls = _only_in(d.falls, l.falls) + _only_in(l.falls_before_edit, d.falls)
	return region


static func _extend(r: Rect2i, i: int, n: int) -> Rect2i:
	var p := Vector2i(i % n, i / n)
	return r.expand(p).expand(p + Vector2i.ONE) if r.has_area() else Rect2i(p, Vector2i.ONE)


static func _unite(a: Rect2i, b: Rect2i) -> Rect2i:
	return a.merge(b) if a.has_area() and b.has_area() else a if a.has_area() else b


## A line changes the ground up to this far beside its course.
static func _suffices(l: TerrainLine) -> float:
	if l.kind == TerrainLine.Kind.RIVER:
		return l.radius() + 8.0
	return l.radius() + swing(l.radius(), l.settings.get(&"irregular", 0.0)) + (5.0 if l.lift.count(0.0) == l.lift.size() else 10.0)


## The edge of an irregular road deviates at most this far outward or inward.
static func swing(radius: float, irregular: float) -> float:
	return minf(radius * 0.7, 2.5) * irregular


## The course in few pieces. The points of a ring lie too far apart for that, between them it bulges outward.
static func _coarse(l: TerrainLine) -> PackedVector2Array:
	if not l.is_closed():
		return l.points
	var path := l.path_course()
	var out := PackedVector2Array()
	for i in range(0, path.size() - 1, 6):
		out.append(path[i])
	out.append(path[-1])
	return out


## The closed ones among these rivers: { path, radius }. Their water circles or flows down on both sides, they have no ends.
static func rings(lines: Array[TerrainLine]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l in lines:
		if l.kind == TerrainLine.Kind.RIVER and l.is_closed():
			out.append({ path = l.path_course(), radius = l.radius() })
	return out


## With "covering" they must actually overlap, otherwise it is enough for the embankments to meet.
static func _do_touch(a: TerrainLine, b: TerrainLine, covering := false) -> bool:
	if a.kind == TerrainLine.Kind.ROW or b.kind == TerrainLine.Kind.ROW:
		return false # It lies on the ground without changing it.
	var broad := a.radius() + b.radius() + swing(a.radius(), a.settings.get(&"irregular", 0.0)) + swing(b.radius(), b.settings.get(&"irregular", 0.0)) if covering else _suffices(a) + _suffices(b)
	var p := _coarse(a)
	var q := _coarse(b)
	for i in maxi(p.size() - 1, 1):
		for k in maxi(q.size() - 1, 1):
			var next := Geometry2D.get_closest_points_between_segments(p[i], p[mini(i + 1, p.size() - 1)], q[k], q[mini(k + 1, q.size() - 1)])
			if next[0].distance_to(next[1]) < broad:
				return true
	return false


const FIELDS: Array[StringName] = [&"heights", &"ground_a", &"ground_b", &"ground_c", &"ground_d", &"ground_e", &"ground_f", &"slope_kind", &"slope_coverage", &"road_ground", &"road_edge", &"grass_shape", &"grass_kind", &"grass_types", &"water", &"water_target", &"water_kind", &"current_x", &"current_z", &"falls", &"lines"]

static func _copy(d: TerrainData) -> TerrainData:
	var k := TerrainData.new()
	k.size = d.size
	for what in FIELDS:
		k.set(what, d.get(what).duplicate())
	return k


static func _adopt(d: TerrainData, of: TerrainData) -> void:
	for what in FIELDS:
		d.set(what, of.get(what))


## Does it still exist? Filled-in rivers and painted-over roads no longer count.
static func alive(d: TerrainData, l: TerrainLine) -> bool:
	if l.kind == TerrainLine.Kind.ROW:
		var index := d.types.find(l.type)
		return index >= 0 and _find_part(d.objects[index], l.objects.slice(0, Data.STEP_SIZE)) >= 0
	var path := l.path_course()
	var there := 0
	for p in path:
		if l.kind == TerrainLine.Kind.RIVER:
			there += int(d.water_at(p) > Data.NO_WATER)
		else:
			there += int(d.ground_at(p) == l.settings[&"ground"])
	return there * 4 >= path.size()

#endregion

#region Junctions

## The numbers of all lines attached to a junction.
static func at_node(d: TerrainData, number_id: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if number_id:
		for k in d.lines.size():
			if d.lines[k].node_ref.has(number_id) and alive(d, d.lines[k]):
				out.append(k)
	return out


## Where a line of this kind can attach to another one: { index, pos } or {}. Existing points take precedence. "except" is
## the line currently being moved, "node_ref" the junction that moves with it.
static func connection_at(d: TerrainData, pos: Vector2, kind: TerrainLine.Kind, type: TerrainObjectType = null, except := -1, node_ref := 0) -> Dictionary:
	var out := {}
	var next := INF
	for k in d.lines.size():
		var l := d.lines[k]
		if k == except or l.kind != kind or l.points.size() < 2 or (node_ref and l.node_ref.has(node_ref)):
			continue
		if kind == TerrainLine.Kind.ROW and (type == null or l.type.group() != type.group()):
			continue
		var broad := maxf(l.radius(), 0.6) + 0.4
		var outline := Rect2(l.points[0], Vector2.ZERO)
		for p in l.points:
			outline = outline.expand(p)
		if not outline.grow(broad + outline.size.length() * 0.5).has_point(pos):
			continue
		var path := l.path_course()
		var at := path[0]
		for s in range(1, path.size()):
			var here := Geometry2D.get_closest_point_to_segment(pos, path[s - 1], path[s])
			if here.distance_squared_to(pos) < at.distance_squared_to(pos):
				at = here
		var dist := at.distance_to(pos)
		if dist > broad or dist >= next or not d.is_on_map(at) or not alive(d, l):
			continue
		next = dist
		var grip := maxf(1.0, l.radius() * 0.6)
		for p in l.points:
			if p.distance_to(at) < grip:
				grip = p.distance_to(at)
				out = { index = k, pos = p }
		if grip == maxf(1.0, l.radius() * 0.6):
			out = { index = k, pos = at }
	return out


## Turns a place on a line into a junction and returns its number. "lines" then contains a copy of the line with
## this point, its course stays exactly as it was. With "number_id" it gets that one, as does everything already attached there.
static func tie(lines: Array[TerrainLine], index: int, pos: Vector2, number_id := 0) -> int:
	var l := lines[index].duplicate() as TerrainLine
	var spot := -1
	for i in l.points.size():
		if l.points[i].distance_to(pos) < 0.02:
			spot = i
	var node_ref := l.node_ref.duplicate()
	node_ref.resize(l.points.size())
	if spot < 0:
		var path := l.path_course()
		var fine: PackedVector2Array = PackedVector2Array([path[0]])
		for s in range(1, path.size()): # Add the place to the course as a point of its own, otherwise spots() would only find the nearest one.
			if spot < 0 and Geometry2D.get_closest_point_to_segment(pos, path[s - 1], path[s]).distance_to(pos) < 0.02:
				spot = fine.size()
				fine.append(pos)
			fine.append(path[s])
		if spot < 0:
			return 0
		var higher := TerrainLine.lift_along(fine, l.points, l.lift)
		var where := TerrainLine.spots(fine, l.points)
		var on_path := spot
		spot = 1
		while spot < where.size() - 1 and where[spot] <= on_path:
			spot += 1
		var points := l.points.duplicate()
		points.insert(spot, pos)
		node_ref.insert(spot, 0)
		if l.corners:
			var corners := l.corners.duplicate()
			corners.insert(spot, 0)
			l.corners = corners
		if l.lift:
			var lift := l.lift.duplicate()
			lift.insert(spot, higher[on_path] if higher else 0.0)
			l.lift = lift
		l.dragged = fine
		l.points = points
	var so_far := node_ref[spot]
	if number_id == 0:
		number_id = so_far
	if number_id == 0:
		number_id = 1
		for other in lines:
			for value in other.node_ref:
				number_id = maxi(number_id, value + 1)
	node_ref[spot] = number_id
	if l.is_closed() and (spot == 0 or spot == node_ref.size() - 1):
		node_ref[0] = number_id
		node_ref[-1] = number_id
	l.node_ref = node_ref
	lines[index] = l
	if so_far and so_far != number_id:
		for k in lines.size():
			var i := lines[k].node_ref.find(so_far)
			if i >= 0:
				lines[k] = lines[k].duplicate()
				var their := lines[k].node_ref.duplicate()
				their[i] = number_id
				lines[k].node_ref = their
	return number_id


## Attaches a point of a changed line to another one, "connection" comes from connection_at(). Returns what change()
## needs as "added".
static func attach_ends(d: TerrainData, spot: int, create_new: TerrainLine, point: int, connection: Dictionary) -> Dictionary:
	var lines: Array[TerrainLine] = d.lines.duplicate()
	var node_ref := create_new.node_ref.duplicate()
	node_ref.resize(create_new.points.size())
	var number_id := tie(lines, connection.index, connection.pos, node_ref[point])
	if number_id == 0 or (node_ref.has(number_id) and node_ref[point] != number_id):
		return {} # The same junction twice would result in a loop.
	node_ref[point] = number_id
	var at_seam := create_new.is_closed() and (point == 0 or point == node_ref.size() - 1)
	if at_seam:
		node_ref[0] = number_id
		node_ref[-1] = number_id
	create_new.node_ref = node_ref
	if create_new.lift: # The height is now set by the other one.
		var lift := create_new.lift.duplicate()
		lift[point] = 0.0
		if at_seam:
			lift[0] = 0.0
			lift[-1] = 0.0
		create_new.lift = lift
	var out := {}
	for k in lines.size():
		if k != spot and lines[k] != d.lines[k]:
			out[k] = lines[k]
	return out


## The same line without the junction at this point.
static func detached(l: TerrainLine, point: int) -> TerrainLine:
	var node_ref := l.node_ref.duplicate()
	node_ref[point] = 0
	return modified(l, l.points, { &"node_ref": node_ref })


## All lines that change along with this one: { number: new line }. At each junction the others follow.
static func pulled_along(d: TerrainData, lines: Array[TerrainLine], spot: int, create_new: TerrainLine, way := -1) -> Dictionary:
	var out := { spot: create_new }
	if create_new == null:
		return out
	var older_item := lines[spot]
	for i in create_new.node_ref.size():
		var number_id := create_new.node_ref[i]
		if number_id == 0 or create_new.node_ref.find(number_id) < i: # The end of a closed line is its start once more.
			continue
		var before := older_item.node_ref.find(number_id)
		var raised := create_new.lift_of(i) - older_item.lift_of(before) if before >= 0 else 0.0
		for k in lines.size():
			if k == spot or k == way or not lines[k].node_ref.has(number_id):
				continue
			var l: TerrainLine = out.get(k, lines[k])
			var m := l.node_ref.find(number_id)
			if (l.points[m] == create_new.points[i] and is_zero_approx(raised)) or not alive(d, lines[k]):
				continue
			var points := l.points.duplicate()
			points[m] = create_new.points[i]
			var lift := _full_lift(l)
			lift[m] += raised
			out[k] = modified(l, points, {}, lift)
	return out


## The same for a new line that attaches to another one at this place.
static func partner_on(lines: Array[TerrainLine], index: int, pos: Vector2) -> Array[Dictionary]:
	var number_id := 0
	for i in lines[index].points.size():
		if lines[index].points[i].distance_to(pos) < 0.02:
			number_id = lines[index].junction_of(i)
	var out: Array[Dictionary] = []
	for k in lines.size():
		if k == index or (number_id and lines[k].node_ref.has(number_id)):
			out.append({ pos = pos, path = lines[k].path_course(), radius = lines[k].radius() })
	return out


## The lines from "before" that share a junction with this one: { pos, path, radius } for the brush.
static func partner_of(l: TerrainLine, before: Array[TerrainLine]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in l.node_ref.size():
		if l.node_ref[i] == 0 or l.node_ref.find(l.node_ref[i]) < i:
			continue
		for other in before:
			if other.node_ref.has(l.node_ref[i]):
				out.append({ pos = l.points[i], path = other.path_course(), radius = other.radius() })
	return out

#endregion

#region Rows

## Brings the lines of the rows up to date with the placed parts. For rows without a line, e.g. from older maps, one is
## created. If the eraser has split one, each remainder becomes its own. "length_of" gives the length of a part.
static func arrange_rows(d: TerrainData, length_of: Callable) -> void:
	var open: Array[Dictionary] = [] # For each type, the parts that do not belong to any line yet.
	for index in d.types.size():
		var parts := {}
		if d.types[index] and d.types[index].kind == TerrainObjectType.Kind.CHAIN:
			for i in range(0, d.objects[index].size(), Data.STEP_SIZE):
				parts[d.objects[index].slice(i, i + Data.STEP_SIZE)] = true
		open.append(parts)
	var lines: Array[TerrainLine] = []
	for l in d.lines:
		if l.kind != TerrainLine.Kind.ROW:
			lines.append(l)
			continue
		var index := d.types.find(l.type)
		var custom_items := []
		for i in range(0, l.objects.size(), Data.STEP_SIZE):
			custom_items.append(l.objects.slice(i, i + Data.STEP_SIZE))
		if index >= 0 and custom_items and custom_items.all(func(part: PackedFloat32Array) -> bool: return open[index].has(part)):
			for part: PackedFloat32Array in custom_items:
				open[index].erase(part)
			lines.append(l)
	for index in d.types.size():
		var row := PackedFloat32Array()
		for part: PackedFloat32Array in open[index]:
			if row and _ends(row.slice(-Data.STEP_SIZE))[1].distance_to(_ends(part)[0]) > HIT:
				lines.append(_from_parts(d.types[index], row, length_of))
				row = PackedFloat32Array()
			row.append_array(part)
		if row:
			lines.append(_from_parts(d.types[index], row, length_of))
	if lines != d.lines:
		d.lines = lines


static func _from_parts(type: TerrainObjectType, parts: PackedFloat32Array, length_of: Callable) -> TerrainLine:
	var path := PackedVector2Array()
	for i in range(0, parts.size(), Data.STEP_SIZE):
		var ends := _ends(parts.slice(i, i + Data.STEP_SIZE))
		if path.is_empty():
			path.append(ends[0])
		path.append(ends[1])
	return remember_row(type, length_of.call(type), path, parts)


## Start and end of a part.
static func _ends(part: PackedFloat32Array) -> PackedVector2Array:
	var half := Vector2.from_angle(part[2]) * part[4] * 0.5
	return PackedVector2Array([Vector2(part[0], part[1]) - half, Vector2(part[0], part[1]) + half])


static func remember_row(type: TerrainObjectType, spacing: float, path: PackedVector2Array, parts: PackedFloat32Array) -> TerrainLine:
	var l := TerrainLine.new()
	l.kind = TerrainLine.Kind.ROW
	l.type = type
	l.objects = parts.duplicate()
	l.dragged = path if path.size() > 1 else _ends(parts.slice(0, Data.STEP_SIZE)) # A click places a single part.
	l.points = simplify_line(l.dragged)
	l.settings = { &"spacing": spacing }
	return l


## Position of a part in a list, or -1.
static func _find_part(list: PackedFloat32Array, part: PackedFloat32Array) -> int:
	for i in range(0, list.size(), Data.STEP_SIZE):
		if list[i] == part[0] and list[i + 1] == part[1] and list.slice(i, i + Data.STEP_SIZE) == part:
			return i
	return -1


## Like change(), for rows: the old parts disappear, new ones are created along the new course.
static func _change_row(d: TerrainData, spot: int, create_new: TerrainLine, way: int, added: Dictionary) -> Dictionary:
	var before := d.read(Rect2i(), LAYER_ROW)
	var lines: Array[TerrainLine] = d.lines.duplicate()
	for k: int in added:
		lines[k] = added[k]
	var newly_found := pulled_along(d, lines, spot, create_new, way)
	var region := Rect2i()
	for k: int in newly_found.keys() + ([way] if way >= 0 else []):
		_take_parts_away(d, lines[k])
		region = _unite(region, _region_from(d, lines[k]))
	var finished := {}
	for k: int in newly_found:
		if newly_found[k] == null:
			continue
		var l := _build_row(d, newly_found[k], lines[k].objects)
		if l == null:
			d.write(before)
			return {}
		finished[k] = l
		region = _unite(region, _region_from(d, l))
	var result: Array[TerrainLine] = []
	for k in lines.size():
		if finished.has(k):
			result.append(finished[k])
		elif k != way and k != spot:
			result.append(lines[k])
	d.lines = result
	d.modified = true
	before.region = region
	return { previous = before, following = d.read(region, LAYER_ROW), region = region, layers_mask = LAYER_ROW, spot = result.find(finished.get(spot)) }


## Places the parts of a row anew. "template_of" are the previous ones, so that sizes and models stay. Returns the finished
## line, or null if nothing could be placed. d.lines is empty afterwards.
static func _build_row(d: TerrainData, create_new: TerrainLine, template_of: PackedFloat32Array) -> TerrainLine:
	var brush: RefCounted = load("res://addons/terrain_editor/terrain_brush.gd").new()
	brush.active_tool = brush.Tool.ROW
	brush.type = create_new.type
	brush.spacing = create_new.settings[&"spacing"]
	brush.row_model = template_of
	brush.connector = create_new.connector
	brush.directions = create_new.directions
	brush.fixed_ends = Vector2i(create_new.junction_of(0), create_new.junction_of(create_new.points.size() - 1))
	var path := create_new.path_course()
	d.lines = [] as Array[TerrainLine]
	brush.begin(d, path[0])
	brush.kinks = create_new.closed_corners()
	brush.line(path)
	brush.finish()
	if d.lines.is_empty():
		return null
	var finished := d.lines[0]
	# The points stay as they were placed. Only ends that snapped to another row move along.
	var ends := [finished.dragged[0], finished.dragged[-1]]
	finished.points = create_new.points.duplicate()
	finished.corners = create_new.corners
	finished.node_ref = create_new.node_ref
	finished.lift = create_new.lift
	if create_new.dragged.is_empty():
		if not create_new.is_closed():
			finished.points[0] = ends[0]
			finished.points[-1] = ends[1]
		finished.dragged = PackedVector2Array()
	return finished


static func _take_parts_away(d: TerrainData, l: TerrainLine) -> void:
	var index := d.types.find(l.type)
	if index < 0:
		return
	var way := {}
	for i in range(0, l.objects.size(), Data.STEP_SIZE):
		way[l.objects.slice(i, i + Data.STEP_SIZE)] = true
	var remains := PackedFloat32Array()
	for i in range(0, d.objects[index].size(), Data.STEP_SIZE):
		var part := d.objects[index].slice(i, i + Data.STEP_SIZE)
		if not way.has(part):
			remains.append_array(part)
	d.objects[index] = remains


static func _region_from(d: TerrainData, l: TerrainLine) -> Rect2i:
	var r := Rect2i()
	for p in l.path_course():
		r = _unite(r, d.region_around(p, 1.0))
	return r

#endregion
