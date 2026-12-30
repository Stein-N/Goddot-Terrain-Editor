@tool
extends RefCounted
## Vertical walls of ponds. As with a raised curb, see terrain_curbs.gd, the cells a wall runs through are replaced by parts that end
## exactly at it. Here the heights themselves differ on both sides, so these parts and their neighbors bring height and normal along:
## otherwise the ground beside the wall would count as steep and become rock.

const CELL := TerrainData.CELL
const GIVEN := 4.0 ## Instead of the height of a vertex: The real one is in UV2, see terrain.gdshader.
const WALL := 5.0 ## The same for the wall itself. On top comes how far down the wall the vertex lies, for the grass growing over it.
const ROUND := 0.25 ## The upper edge is rounded with this radius in meters. For that the wall stands this far inside the basin.
const FOOT := 0.7 ## At the bottom it runs out into the bed with this radius.
const ROUND_STEPS := 4
const CORNERS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)] ## Clockwise, seen from above.

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var heights := PackedVector2Array()
var shifts := PackedVector2Array() ## Where the ground of a vertex is read, relative to it. Otherwise the bed would show on the shore and vice versa.
var cells := {} ## Numbers of the cells it replaces.

var _data: TerrainData
var _start: Vector2i
var _n := 0
var _points := {} ## What _vertex() has already returned, each point belongs to up to four cells.


## For the block that starts at this grid point. "per" is how many cells a side has, "taken" are cells that others have already replaced.
func build(data: TerrainData, start: Vector2i, per: int, taken: Dictionary) -> void:
	if data.wall_edge.is_empty():
		return
	_data = data
	_start = start
	_n = data.points()
	var marked := {} # Points next to the wall, on both sides.
	var farthest := TerrainData.edge_byte(CELL * 1.5) # The next point is one cell away.
	var edges := data.wall_edge
	for z in range(maxi(start.y - 1, 0), mini(start.y + per + 1, _n - 1) + 1):
		var from := z * _n + maxi(start.x - 1, 0)
		var row := edges.slice(from, z * _n + mini(start.x + per + 1, _n - 1) + 1)
		if row.count(0) == row.size():
			continue
		for k in row.size():
			if row[k] < 128 or row[k] > farthest:
				continue
			var i := from + k
			var x := i % _n
			if data.wall_side(i) != 1:
				continue
			for other: int in [i - 1 if x > 0 else -1, i + 1 if x < _n - 1 else -1, i - _n, i + _n if z < _n - 1 else -1]:
				if other >= 0 and edges[other] > 0 and edges[other] < 128:
					marked[i] = true
					marked[other] = true
	for i: int in marked:
		var at := Vector2i(i % _n, i / _n) - start
		for corner in CORNERS:
			var cell := at - corner
			if cell.x >= 0 and cell.y >= 0 and cell.x < per and cell.y < per and not taken.has(cell.y * per + cell.x) and not cells.has(cell.y * per + cell.x):
				cells[cell.y * per + cell.x] = true
				_add_cell(cell)


func _add_cell(cell: Vector2i) -> void:
	var sides := CORNERS.map(func(corner: Vector2i) -> int: return _data.wall_side(_index(cell + corner)))
	if 1 in sides and -1 in sides and not 0 in sides:
		_cut_cell(cell, sides)
		return
	var h := CORNERS.map(func(corner: Vector2i) -> float: return _height(_index(cell + corner)))
	var split := absf(h[0] - h[2]) < absf(h[1] - h[3]) # As in terrain.gdshader.
	var middle := [Vector2(cell) * CELL + Vector2.ONE * CELL * 0.5, (h[0] + h[2] if split else h[1] + h[3]) * 0.5, Vector3(h[0] + h[3] - h[1] - h[2], 2.0 * CELL, h[0] + h[1] - h[2] - h[3]).normalized(), Vector2.ZERO]
	var around := CORNERS.map(func(corner: Vector2i) -> Array: return _vertex(cell + corner))
	for c in 4:
		_add([around[c], around[(c + 1) % 4], middle])


## Splits a cell into the ground, the basin and the wall in between.
func _cut_cell(cell: Vector2i, sides: Array) -> void:
	var ground := []
	var basin := [[]]
	var crossings := [] # Position, height of the ground and of the basin. By turns into the basin and back out.
	for c in 4:
		var here := cell + CORNERS[c]
		var next := cell + CORNERS[(c + 1) % 4]
		if sides[c] == 1:
			basin[-1].append(_vertex(here))
		else:
			ground.append(_vertex(here))
		if sides[c] == sides[(c + 1) % 4]:
			continue
		var a := TerrainData.edge_distance(_data.wall_edge[_index(here)])
		var b := TerrainData.edge_distance(_data.wall_edge[_index(next)])
		var pos := Vector2(here).lerp(Vector2(next), clampf(a / (a - b), 0.02, 0.98)) * CELL
		var up := _beside(next if sides[c] == 1 else here, pos)
		var down := _beside(here if sides[c] == 1 else next, pos)
		ground.append(up)
		if sides[c] != 1 and basin[-1]: # Two opposite corners lie in the basin: each one is a part of its own.
			basin.append([])
		basin[-1].append(down)
		var inward := _inward(_index(here)).lerp(_inward(_index(next)), pos.distance_to(Vector2(here) * CELL) / CELL)
		if inward.length() < 0.1: # At a tip.
			inward = Vector2(next - here) * (1.0 if sides[c] != 1 else -1.0)
		crossings.append([pos, up[1], down[1], up[3], inward.normalized(), down[3]])
	if basin.size() > 1 and sides[0] == 1: # The first corner belongs to the last part.
		basin[-1].append_array(basin.pop_front())
	for part: Array in [ground] + basin:
		for j in range(2, part.size()):
			_add([part[0], part[j - 1], part[j]])
	var first := 1 if sides[0] == 1 else 0
	for j in range(first, crossings.size() + first, 2):
		var onto: Array = crossings[j % crossings.size()]
		var off: Array = crossings[(j + 1) % crossings.size()]
		var turned: bool = off[1] + onto[1] < off[2] + onto[2] # The bed was raised above the ground: then the wall faces the other way.
		var profile_a := _profile(onto if turned else off)
		var profile_b := _profile(off if turned else onto)
		for k in range(1, profile_a.size()):
			for v: Array in [profile_a[k - 1], profile_b[k - 1], profile_b[k], profile_a[k - 1], profile_b[k], profile_a[k]]:
				_add([v], WALL + v[4])


## The wall at a crossing from top to bottom: a quarter circle, straight down, and another one onto the bed. Points as in _vertex(),
## then how far down the wall they lie.
func _profile(crossing: Array) -> Array:
	var out := []
	var deep: float = crossing[1] - crossing[2]
	var rounding := clampf(deep * 0.4, 0.0, ROUND)
	var foot := clampf(deep * 0.35, 0.0, FOOT)
	var inward: Vector2 = crossing[4]
	var front_side := inward if deep >= 0.0 else -inward
	var straight := maxf(deep - rounding - foot, 0.0)
	for k in ROUND_STEPS + 1:
		var angle := k * PI * 0.5 / ROUND_STEPS
		var dist := inward * rounding * sin(angle)
		out.append([crossing[0] + dist, crossing[1] - rounding * (1.0 - cos(angle)), Vector3(front_side.x * sin(angle), cos(angle), front_side.y * sin(angle)), crossing[3] - dist, rounding * angle])
	for k in ROUND_STEPS + 1:
		var angle := k * PI * 0.5 / ROUND_STEPS
		var dist := inward * (rounding + foot * (1.0 - cos(angle)))
		var sunk := 0.03 if k == ROUND_STEPS else 0.0 # The bed is not quite even, so it ends just below it.
		out.append([crossing[0] + dist, crossing[2] + foot * (1.0 - sin(angle)) - sunk, Vector3(front_side.x * cos(angle), sin(angle), front_side.y * cos(angle)), crossing[5] - dist, rounding * PI * 0.5 + straight + foot * angle])
	return out


## The direction into the basin at a point next to the wall.## The direction into the basin at a point next to the wall.
func _inward(i: int) -> Vector2:
	var x := i % _n
	var z := i / _n
	var edges := _data.wall_edge
	return Vector2(edges[i + 1 if x < _n - 1 else i] - edges[i - 1 if x > 0 else i], edges[i + _n if z < _n - 1 else i] - edges[i - _n if z > 0 else i])


func _add(points: Array, what := GIVEN) -> void:
	for v: Array in points:
		vertices.append(Vector3(v[0].x, what, v[0].y))
		normals.append(v[2])
		heights.append(Vector2(v[1], 0.0))
		shifts.append(v[3])


func _index(point: Vector2i) -> int:
	return (_start.y + point.y) * _n + _start.x + point.x


func _height(i: int) -> float:
	return _data.heights[i] - (_data.lowered(i) if _data.road_curb else 0.0)


## A point of the grid: position, height, normal and shift.
func _vertex(point: Vector2i) -> Array:
	if not _points.has(point):
		_points[point] = _beside(point, Vector2(point) * CELL)
	return _points[point]


## The same for a location beside it, as if the ground went on there the way it lies at the point.
func _beside(point: Vector2i, pos: Vector2) -> Array:
	var i := _index(point)
	var slope := Vector2(_slope(i, i % _n, 1), _slope(i, i / _n, _n))
	var dist := pos - Vector2(point) * CELL
	return [pos, _height(i) + slope.dot(dist), Vector3(-slope.x, 1.0, -slope.y).normalized(), -dist]


## How steeply the ground rises at a point in one direction. What lies beyond a wall does not count.
func _slope(i: int, spot: int, step: int) -> float:
	var side := _data.wall_side(i)
	var here := _height(i)
	var before := here
	var after := here
	var wide := 0.0
	if spot > 0 and _data.wall_side(i - step) * side != -1:
		before = _height(i - step)
		wide += CELL
	if spot < _n - 1 and _data.wall_side(i + step) * side != -1:
		after = _height(i + step)
		wide += CELL
	return (after - before) / wide if wide > 0.0 else 0.0
