extends RefCounted
## Sorts out the current of connected rivers. Each stroke only knows its own direction, which on level ground is the one it
## was drawn in. Where it joins other rivers, the water would otherwise flow against itself in places.
##
## The water of a network is split into sections one meter wide. Sources are the feet of waterfalls and river starts,
## outlets are the edge of the next fall, lakes and river ends. This determines where each section flows.

const Data := preload("terrain_data.gd")
const STEP_HEIGHT := 0.45 ## Larger jumps in the water level separate two networks, there is a waterfall there.
const STRAIGHT := 5 ## Length of a step to a neighbor, diagonally it is 7.
const BAND := 10 ## Length of a section, which is one meter.
const GRADIENT := 0.03 ## From here on the gradient decides, not the network.

var _d: TerrainData
var _n: int
var _steps: Array[Vector2i]
var _remembered_items := {} ## Point -> its neighbors in the water.
var _spacing := PackedInt32Array() ## Distance to the root of the network, -1 outside.
var _node_ref := PackedInt32Array() ## Number of the section, -1 outside.
var _cells: Array[PackedInt32Array] = [] ## The points of each section, ordered away from the root.
var _parents: Array[PackedInt32Array] = [] ## Adjacent sections toward the root.
var _children: Array[PackedInt32Array] = [] ## And away from it.
var _width := 0.0 ## Typical width of the rivers in the network.
var _rings: Array[Dictionary] = [] ## Rivers without ends, see Lines.rings().
var _until := PackedInt32Array() ## For each section, how far it continues beyond it, away from the root.


## Sorts out all networks that the points "start" belong to. "ends" are the start and end of the new stroke, "rings"
## the rivers that have none. Returns the changed area.
static func arrange(data: TerrainData, start: PackedInt32Array, ends: PackedVector2Array, radius: float, rings: Array[Dictionary] = []) -> Rect2i:
	var net := new()
	net._rings = rings
	net._d = data
	net._n = data.points()
	for z in [-1, 0, 1]:
		for x in [-1, 0, 1]:
			if x != 0 or z != 0:
				net._steps.append(Vector2i(x, z))
	var out := Rect2i()
	var done := {}
	for i in start:
		if done.has(i) or not net._is_river(i):
			continue
		var list := net._width_of(net._width_of(i)[-1]) # Starting from the outermost point, so that the root is an end.
		for k in list:
			done[k] = true
		var r := net._arrange_net(list, ends, radius)
		if r.has_area():
			out = out.merge(r) if out.has_area() else r
	return out


func _is_river(i: int) -> bool:
	return _d.water[i] > _d.heights[i] and _d.water_kind[i] == Data.WaterKind.RIVER


## Heights and water stay as they are while sorting. So each point is computed only once and looked up afterwards.
func _neighbors(i: int) -> PackedInt32Array:
	var remembered: Variant = _remembered_items.get(i)
	if remembered != null:
		return remembered
	var out := PackedInt32Array()
	var x := i % _n
	var z := i / _n
	var water := _d.water
	var heights := _d.heights
	var here := water[i]
	for s in _steps:
		if x + s.x >= 0 and x + s.x < _n and z + s.y >= 0 and z + s.y < _n:
			var k := i + s.y * _n + s.x
			if water[k] > heights[k] and absf(water[k] - here) < STEP_HEIGHT:
				out.append(k)
	_remembered_items[i] = out
	return out


## All connected river points, ordered by their distance from the start.
func _width_of(start: int) -> PackedInt32Array:
	_spacing.resize(_n * _n)
	_spacing.fill(-1)
	var list := PackedInt32Array()
	var fan := { 0: PackedInt32Array([start]) }
	_spacing[start] = 0
	var broad := 0
	var latest := 0
	while broad <= latest:
		for i: int in fan.get(broad, PackedInt32Array()):
			if _spacing[i] != broad:
				continue # Reached by a shorter way in the meantime.
			list.append(i)
			for k in _neighbors(i):
				var create_new := broad + (STRAIGHT if absi(k - i) in [1, _n] else 7)
				if (_spacing[k] < 0 or create_new < _spacing[k]) and _is_river(k):
					_spacing[k] = create_new
					if not fan.has(create_new):
						fan[create_new] = PackedInt32Array()
					fan[create_new].append(k)
					latest = maxi(latest, create_new)
		fan.erase(broad)
		broad += 1
	return list


func _decompose(list: PackedInt32Array) -> void:
	_node_ref.resize(_n * _n)
	_node_ref.fill(-1)
	_cells.clear()
	_parents.clear()
	_children.clear()
	for start in list:
		if _node_ref[start] >= 0:
			continue
		var index := _cells.size()
		var band := _spacing[start] / BAND
		var cells := PackedInt32Array([start])
		var parents := {}
		_node_ref[start] = index
		var k := 0
		while k < cells.size():
			for j in _neighbors(cells[k]):
				if _spacing[j] < 0:
					continue
				if _spacing[j] / BAND == band and _node_ref[j] < 0:
					_node_ref[j] = index
					cells.append(j)
				elif _spacing[j] / BAND == band - 1:
					parents[_node_ref[j]] = true
			k += 1
		_cells.append(cells)
		_parents.append(PackedInt32Array(parents.keys()))
		_children.append(PackedInt32Array())
		for e: int in parents:
			_children[e].append(index)
	var widths := PackedInt32Array()
	for cells in _cells:
		widths.append(cells.size())
	widths.sort()
	_width = widths[widths.size() / 2] * Data.CELL * Data.CELL / (BAND * 0.1)
	_until.resize(_cells.size())
	for index in range(_cells.size() - 1, -1, -1):
		_until[index] = _spacing[_cells[index][0]] / BAND
		for k in _children[index]:
			_until[index] = maxi(_until[index], _until[k])


## Rivers that continue from here away from the root, longest first. Small bulges in the bank do not count.
func _arms(index: int) -> Array:
	var out := Array(_children[index])
	out.sort_custom(func(p: int, q: int) -> bool: return _until[p] > _until[q])
	return out.filter(func(k: int) -> bool: return k == out[0] or _until[k] - _spacing[_cells[index][0]] / BAND > maxf(_width * 0.8, 2.0))


## Direction away from the root.
func _path_from_root(i: int) -> Vector2:
	var out := Vector2.ZERO
	for k in _neighbors(i):
		if _spacing[k] >= 0:
			out += Vector2(k % _n - i % _n, k / _n - i / _n).normalized() * (_spacing[k] - _spacing[i])
	return out.normalized()


func _pos(i: int) -> Vector2:
	return Vector2(i % _n, i / _n) * Data.CELL - Vector2.ONE * _d.size * 0.5


## Sections in the vicinity, each with the number of steps to it.
func _perimeter(index: int, range_m: int) -> Dictionary:
	var out := { index: 0 }
	var open := [index]
	while open:
		var k: int = open.pop_front()
		if out[k] < range_m:
			for j in _parents[k] + _children[k]:
				if not out.has(j):
					out[j] = out[k] + 1
					open.append(j)
	return out


## Does it currently flow toward this end (> 0) or away from it (< 0)?
func _flows_toward(index: int) -> float:
	var sum_total := 0.0
	var everything := 0.0
	var perimeter := _perimeter(index, 7)
	for k: int in perimeter:
		var toward := 1.0 if k < index or (k == index and index > 0) else -1.0
		for i in _cells[k]:
			var v := _d.current_toward(i)
			sum_total += v.dot(_path_from_root(i)) * toward
			everything += v.length()
	return sum_total / everything if everything > 0.0 else 0.0


## Sources and outlets of the network: { node_ref, exists (1 source, -1 outlet, 0 open), is_fixed, lake, create_new, short }.
func _search_ends(strokes: PackedVector2Array, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(0, _d.falls.size(), 4):
		var a := Vector2(_d.falls[i], _d.falls[i + 1])
		var b := Vector2(_d.falls[i + 2], _d.falls[i + 3])
		var front_side := TerrainData.right_of(a, b)
		for side: float in [1.0, -1.0]: # Water arrives at the foot, at the top it leaves the network.
			for range_m: float in [0.8, 1.3, 1.8, 2.3]:
				var pos := (a + b) * 0.5 + front_side * range_m * side
				var here := _d._nearest_point(pos) if _d.is_on_map(pos) else -1
				if here < 0 or _node_ref[here] < 0:
					continue
				var across := _d.water_at((a + b) * 0.5 - front_side * 1.3 * side)
				if across > Data.NO_WATER and (across - _d.water[here]) * side > STEP_HEIGHT:
					out.append({ node_ref = _node_ref[here], exists = side, is_fixed = true, lake = false, create_new = false })
				break
	# Lakes and sea: one mouth per connected edge.
	var edge := {}
	for index in _cells.size():
		for i in _cells[index]:
			for k in _neighbors(i):
				if _d.water_kind[k] != Data.WaterKind.RIVER:
					edge[index] = edge.get(index, 0) + 1
	while edge:
		var group: Array = [edge.keys()[0]]
		var best_item: int = group[0]
		var amount: int = edge[best_item]
		edge.erase(best_item)
		while group:
			for j: int in _perimeter(group.pop_back(), 2):
				if edge.has(j):
					if edge[j] > amount:
						amount = edge[j]
						best_item = j
					edge.erase(j)
					group.append(j)
		out.append({ node_ref = best_item, exists = _sign_of(_flows_toward(best_item)), is_fixed = false, lake = true, create_new = false })
	# Ends on land.
	var tips := { 0: INF } # With the length up to the next mouth.
	var open := [[0, -INF]]
	var seen := {}
	while open:
		var spot: Array = open.pop_back()
		var index: int = spot[0]
		if seen.has(index):
			continue
		seen[index] = true
		var here := _spacing[_cells[index][0]] / BAND
		if _children[index].is_empty() and index > 0:
			tips[index] = here - spot[1]
		var arms := _arms(index)
		if arms.size() > 1:
			tips[0] = minf(tips[0], here)
		for k: int in arms:
			open.append([k, float(here) if arms.size() > 1 else spot[1]])
	for index: int in tips:
		var near := _perimeter(index, ceili(radius + 3.0))
		if out.any(func(e: Dictionary) -> bool: return near.has(e.node_ref)):
			continue
		var pos := _pos(_cells[index][0])
		if _rings.any(func(ring: Dictionary) -> bool: return _is_beside(ring.path, pos, ring.radius + 1.0)):
			continue # Only the place farthest from the root, the river continues there.
		var create_new := false
		for p in strokes:
			create_new = create_new or p.distance_to(pos) < radius + 2.0
		out.append({ node_ref = index, exists = _sign_of(_flows_toward(index)), is_fixed = false, lake = false, create_new = create_new, short = tips[index] < _width * 1.4 })
	return out


static func _is_beside(path: PackedVector2Array, pos: Vector2, range_m: float) -> bool:
	for i in range(1, path.size()):
		if pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, path[i - 1], path[i])) < range_m:
			return true
	return false


static func _sign_of(toward: float) -> float:
	return -1.0 if toward > 0.1 else 1.0 if toward < -0.1 else 0.0


## Without a source or an outlet the calculation would not add up. Then the end painted last gives way.
func _supplement(ends: Array[Dictionary]) -> bool:
	for wanted: float in [-1.0, 1.0]:
		if ends.any(func(e: Dictionary) -> bool: return e.exists == wanted):
			continue
		var free_slot := ends.filter(func(e: Dictionary) -> bool: return not e.is_fixed)
		if free_slot.is_empty():
			return false
		var is_fixed := ends.filter(func(e: Dictionary) -> bool: return e.is_fixed)
		var value := func(e: Dictionary) -> float:
			var out := (1000.0 if e.exists == 0.0 else 0.0) + (500.0 if e.create_new else 0.0) + (250.0 if e.lake and wanted < 0.0 else 0.0)
			for f: Dictionary in is_fixed: # Otherwise the end farthest from the waterfalls.
				out += absf(_spacing[_cells[f.node_ref][0]] - _spacing[_cells[e.node_ref][0]]) * 0.01
			return out
		free_slot.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return value.call(p) > value.call(q))
		free_slot[0].exists = wanted
	for e in ends:
		if e.exists == 0.0:
			e.exists = -1.0
	return ends.any(func(e: Dictionary) -> bool: return e.exists > 0.0) and ends.any(func(e: Dictionary) -> bool: return e.exists < 0.0)


func _arrange_net(list: PackedInt32Array, strokes: PackedVector2Array, radius: float) -> Rect2i:
	_decompose(list)
	var ends := _search_ends(strokes, radius)
	# A short stub next to a mouth is only an outlet if there is no proper one.
	if ends.any(func(e: Dictionary) -> bool: return e.exists < 0.0 and not e.get("short", false)):
		ends = ends.filter(func(e: Dictionary) -> bool: return e.exists > 0.0 or not e.get("short", false))
	if ends.size() < 2 or not _supplement(ends):
		return Rect2i()
	# From here on the distance from an outlet counts. That way all arms at a mouth flow into the shared river.
	var positions := ends.map(func(e: Dictionary) -> int: return _cells[e.node_ref][0])
	var exit: int = range(ends.size()).filter(func(k: int) -> bool: return ends[k].exists < 0.0)[0]
	_decompose(_width_of(positions[exit]))
	# What the sources supply is distributed among the outlets. Summed up from the outside in, this gives the flow
	# of each section toward the root; if negative, it flows away from it.
	var sources := ends.filter(func(e: Dictionary) -> bool: return e.exists > 0.0).size()
	var throughput := PackedFloat32Array()
	throughput.resize(_cells.size())
	for k in ends.size():
		throughput[_node_ref[positions[k]]] += 1.0 / sources if ends[k].exists > 0.0 else -1.0 / (ends.size() - sources)
	for index in range(_cells.size() - 1, 0, -1):
		for e in _parents[index]:
			throughput[e] += throughput[index] / _parents[index].size()
	# The root has nobody above it, so the direction of the sections next to it applies.
	if _children[0]:
		throughput[0] = throughput[_arms(0)[0]]

	# Within a course, the common direction of its section applies. Around mouths and forks there is none,
	# there the adjacent arms are blended later.
	var mouth := {}
	for index in _cells.size():
		if _arms(index).size() > 1:
			mouth.merge(_perimeter(index, ceili(_width * 0.7)))
	for pos in positions:
		for k: int in _perimeter(_node_ref[pos], 2):
			mouth.erase(k)
	var shared := PackedVector2Array()
	for index in _cells.size():
		var sum_total := Vector2.ZERO
		for i in _cells[index]:
			sum_total += _path_from_root(i) * -signf(throughput[index])
		shared.append(Vector2.ZERO if absf(throughput[index]) < 0.01 else sum_total.normalized())
	# Sources and outlets lie in the middle of the water. Up to the bank behind them, the direction a little way before them applies.
	var range_m := ceili(_width * 0.6) + 1
	for pos in positions:
		var perimeter := _perimeter(_node_ref[pos], range_m)
		var sum_total := Vector2.ZERO
		for k: int in perimeter:
			sum_total += shared[k] if perimeter[k] == range_m else Vector2.ZERO
		if sum_total != Vector2.ZERO:
			for k: int in perimeter:
				if perimeter[k] < range_m and not mouth.has(k):
					shared[k] = sum_total.normalized()
	var create_new := {}
	var open := {}
	var still := {} # Dead ends: here the water almost stands still and does not set a direction at mouths.
	for index in _cells.size():
		for i in _cells[index]:
			var v := _d.current_toward(i)
			if v == Vector2.ZERO or not (shared[index] == Vector2.ZERO or mouth.has(index) or v.dot(shared[index]) < 0.0):
				continue # Already flows the right way.
			if absf(_drops(i, v)) > GRADIENT:
				continue
			if shared[index] == Vector2.ZERO:
				create_new[i] = v * 0.15
				still[i] = true
			elif mouth.has(index):
				open[i] = v.length()
			elif v.dot(shared[index]) < 0.0:
				create_new[i] = -v
	_crossfade_to(open, create_new, still)
	_turn_in_lake(create_new)
	if create_new.is_empty():
		return Rect2i()
	var out := Rect2i()
	for i: int in create_new:
		_d.set_current(i, create_new[i])
		var p := Vector2i(i % _n, i / _n)
		out = out.expand(p).expand(p + Vector2i.ONE) if out.has_area() else Rect2i(p, Vector2i.ONE)
	return out


## Fills the points "open" (with their previous speed) from the surrounding current: first from the edge inward, then smoothed.
func _crossfade_to(open: Dictionary, create_new: Dictionary, still: Dictionary) -> void:
	var finished := {}
	var rest := open.keys()
	while rest:
		var layer := {}
		var remains := []
		for i: int in rest:
			var sum_total := Vector2.ZERO
			for k in _neighbors(i):
				if finished.has(k):
					sum_total += finished[k]
				elif not open.has(k) and not still.has(k):
					sum_total += create_new.get(k, _d.current_toward(k))
			if sum_total.length() > 0.01:
				layer[i] = sum_total.normalized()
			else:
				remains.append(i)
		if layer.is_empty():
			break
		finished.merge(layer)
		rest = remains
	for pass_index in 14:
		var smooth_surface := {}
		for i: int in finished:
			var sum_total: Vector2 = finished[i]
			var amount := 1
			for k in _neighbors(i):
				if finished.has(k):
					sum_total += finished[k]
				elif open.has(k) or still.has(k) or not _is_river(k):
					continue
				else:
					sum_total += (create_new.get(k, _d.current_toward(k)) as Vector2).normalized()
				amount += 1
			smooth_surface[i] = sum_total / amount
		finished = smooth_surface
	for i: int in finished:
		# Where arms meet it gets a bit calmer, but never completely still.
		create_new[i] = (finished[i] as Vector2).normalized() * open[i] * clampf((finished[i] as Vector2).length() * 1.2, 0.3, 1.0)


## In lakes, the current of a river fades out over a few more meters. If the river turns, the current has to follow.
func _turn_in_lake(create_new: Dictionary) -> void:
	var edge := []
	for i: int in create_new:
		if (create_new[i] as Vector2).dot(_d.current_toward(i)) < 0.0:
			edge.append(i)
	while edge:
		for k in _neighbors(edge.pop_back()):
			if not create_new.has(k) and _spacing[k] < 0 and not _is_river(k) and _d.current_toward(k) != Vector2.ZERO:
				create_new[k] = -_d.current_toward(k)
				edge.append(k)


## Gradient of the water level in this direction.
func _drops(i: int, v: Vector2) -> float:
	var way := v.normalized() * 1.5
	var front_side := _d.water_at(_pos(i) + way) - _d.water[i]
	var rear := _d.water_at(_pos(i) - way) - _d.water[i]
	# If the level jumps on both sides, it is not a waterfall but a steep course.
	if absf(front_side) > STEP_HEIGHT and absf(rear) > STEP_HEIGHT and absf(front_side) < 10.0 and absf(rear) < 10.0 and front_side * rear < 0.0:
		return (rear - front_side) / 3.0
	return ((rear if absf(rear) <= STEP_HEIGHT else 0.0) - (front_side if absf(front_side) <= STEP_HEIGHT else 0.0)) / 3.0
