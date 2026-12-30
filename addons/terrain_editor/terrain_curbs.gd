@tool
extends RefCounted
## Everything at the hard edge of a road, with or without a curb, is a mesh of its own. Only this one gets the shader that can draw
## edges and curbs. For phones that makes a big difference, there it would slow down every pixel of the ground.
## Raised curbs: The road behind them lies lower, with a vertical step in between. The grid of the ground is far too coarse for that.
## Cells the step runs through are left out and replaced by parts that end exactly at it. How much lower the road lies is already part of
## the mesh, looking that up for every vertex takes phones too long.

const Walls := preload("terrain_pond_walls.gd")
const CELL := TerrainData.CELL
const GROUND := 1.0 ## Whole part of the height of a vertex, see "cut" in terrain.gdshader. The rest is how much lower it lies.
const ROAD := 2.0
const STEP := 3.0
const NOTHING := Vector2i(1 << 20, -1)
const COARSE_RAMP := 1.5 ## In the coarse mesh the road goes down over this many meters, a step would make the edges of distant roads wavy.
const CORNERS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)] ## Clockwise, seen from above.


## The meshes of the block that starts at this grid point, first the fine one, then the coarse one. Empty if the shared ones are
## enough. "lattices" are the arrays of those, "per" is how many cells a side of the fine one has. "materials" are the one for the
## ground, the one for everything at an edge and the one for cells with two different roads.
static func build(data: TerrainData, start: Vector2i, per: int, lattices: Array, materials: Array) -> Array[ArrayMesh]:
	var curbs := data.road_curb
	var n := data.points()
	var deep := PackedFloat32Array() ## For each point of the block how much lower it lies.
	deep.resize((per + 1) * (per + 1))
	var beside := PackedByteArray() ## 1 where the ground beside a curb is, or the curb itself.
	beside.resize(deep.size())
	beside.fill(1)
	var lowest: Array[Vector2i] = [] ## For each row from where until where points lie lower. Everywhere else there is nothing to do.
	lowest.resize(per + 1)
	lowest.fill(NOTHING)
	var far := PackedFloat32Array() ## Like "deep", but for the points of the coarse mesh.
	far.resize((per / 2 + 1) * (per / 2 + 1))
	for z in per + 1 if curbs else 0:
		var first := (start.y + z) * n + start.x
		var row := curbs.slice(first * 4, (first + per + 1) * 4)
		if row.count(0) == row.size():
			continue
		for x in per + 1:
			if row[x * 4 + 1] == 0: # Too far away from any road.
				continue
			var k := z * (per + 1) + x
			deep[k] = data.lowered(first + x)
			if deep[k]:
				lowest[z] = Vector2i(mini(lowest[z].x, x), x + 1)
				beside[k] = 0
				if z % 2 == 0 and x % 2 == 0:
					far[z / 2 * (per / 2 + 1) + x / 2] = data.lowered_ramp(first + x, COARSE_RAMP)
			else:
				beside[k] = int(data.is_beside_curb(first + x))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedVector2Array() ## Where the color of the step comes from, relative to the vertex.
	var heights := PackedVector2Array() ## How deep the vertex lies in the coarse mesh, for walls of ponds the height. 1 if it stays fine.
	var cells := {} ## Numbers of those that are left out of the shared mesh.
	for z in per:
		var span := _span(lowest, z, z + 1)
		for x in range(maxi(span.x - 1, 0), mini(span.y, per)):
			var k := z * (per + 1) + x
			if not beside[k] | beside[k + 1] | beside[k + per + 1] | beside[k + per + 2] or not (deep[k] or deep[k + 1] or deep[k + per + 1] or deep[k + per + 2]):
				continue
			cells[z * per + x] = true
			_cut_cell(data, start, Vector2i(x, z), per, deep, beside, vertices, normals, colors)
	for v in vertices:
		heights.append(Vector2(-_far_at(far, per, Vector2(v.x, v.z) / CELL), 0.0))
	var walls := Walls.new()
	walls.build(data, start, per, cells)
	cells.merge(walls.cells)
	# In the editors both have the same shader, then there is nothing to gain.
	var edges := _at_edges(data, start, per) if materials[0].shader != materials[1].shader else PackedInt32Array()
	var copied := PackedInt32Array(Array(edges).filter(func(cell: int) -> bool: return not cells.has(cell)))
	var shared := {} ## Cells with two different roads.
	for cell in edges:
		var i := (start.y + cell / per) * n + start.x + cell % per
		var a := data.road_ground[i]
		var others := [data.road_ground[i + 1], data.road_ground[i + n], data.road_ground[i + n + 1]]
		if others.any(func(ground: int) -> bool: return ground and ground != (a if a else others.max())):
			shared[cell] = true
	if cells.is_empty() and copied.is_empty():
		return []
	vertices.append_array(walls.vertices)
	normals.append_array(walls.normals)
	heights.append_array(walls.heights)
	colors.append_array(walls.shifts)
	var skipped := PackedInt32Array() ## First index of whatever is left out, see TerrainWorld._build_lattice().
	for cell in copied:
		skipped.append(cell * 12)
	for cell: int in cells:
		var x := cell % per
		var z := cell / per
		skipped.append(cell * 12)
		# The rim that hangs down, too.
		for side: Array in [[z == 0, x], [x == per - 1, per + z], [z == per - 1, 3 * per - 1 - x], [x == 0, 4 * per - 1 - z]]:
			if side[0]:
				skipped.append(per * per * 12 + side[1] * 6)
	var fine := _lower(lattices[0], data, start, per, deep, lowest, far, not walls.cells.is_empty())
	if walls.cells: # In the coarse mesh a wall would become jagged, so this block stays as fine as it is.
		for k in heights.size():
			heights[k].y = 1.0
	var out: Array[ArrayMesh] = [_split(fine, copied, 12, skipped, per * per * 12, materials, shared, per, vertices, normals, colors, heights)]
	if walls.cells:
		out[0].set_meta(&"stays_fine", true)
	var coarse := {} ## In the coarse mesh four cells are one.
	var coarse_shared := {}
	for list: Array in [[copied, coarse], [cells, coarse], [shared, coarse_shared]]:
		for cell: int in list[0]:
			list[1][cell / per / 2 * (per / 2) + cell % per / 2] = true
	copied = PackedInt32Array(coarse.keys())
	var coarse_one: Array = lattices[1].duplicate()
	if _span(lowest, 0, per) != NOTHING:
		var points: PackedVector3Array = coarse_one[Mesh.ARRAY_VERTEX].duplicate()
		for k in far.size():
			points[k].y -= far[k]
		coarse_one[Mesh.ARRAY_VERTEX] = points
	out.append(_split(coarse_one, copied, 6, PackedInt32Array(coarse.keys().map(func(cell: int) -> int: return cell * 6)), per * per / 4 * 6, materials, coarse_shared, per / 2))
	return out


## From where until where points of these rows lie lower.
static func _span(lowest: Array[Vector2i], from: int, to: int) -> Vector2i:
	var out := NOTHING
	for z in range(maxi(from, 0), mini(to + 1, lowest.size())):
		out = Vector2i(mini(out.x, lowest[z].x), maxi(out.y, lowest[z].y))
	return out


## How much lower the coarse mesh lies at this spot of the block, in cells of the fine one. As in the vertex part of terrain.gdshader.
static func _far_at(far: PackedFloat32Array, per: int, at: Vector2) -> float:
	var e := Vector2i(at / 2.0).clampi(0, per / 2 - 1)
	var f := at / 2.0 - Vector2(e)
	var k := e.y * (per / 2 + 1) + e.x
	var right := far[k + 1]
	var bottom := far[k + per / 2 + 1]
	if f.x + f.y <= 1.0:
		return far[k] * (1.0 - f.x - f.y) + right * f.x + bottom * f.y
	return far[k + per / 2 + 2] * (f.x + f.y - 1.0) + right * (1.0 - f.y) + bottom * (1.0 - f.x)


## The fine lattice with the roads lowered. UV.x is 1 if it stays fine, UV.y how much higher the coarse mesh lies there.
static func _lower(lattice: Array, data: TerrainData, start: Vector2i, per: int, deep: PackedFloat32Array, lowest: Array[Vector2i], far: PackedFloat32Array, stays_fine: bool) -> Array:
	var out := lattice.duplicate()
	var points: PackedVector3Array = out[Mesh.ARRAY_VERTEX].duplicate() # The lattice is shared by all blocks.
	var changes: PackedVector2Array = out[Mesh.ARRAY_TEX_UV].duplicate()
	if stays_fine:
		changes.fill(Vector2(1.0, 0.0))
	var n := per + 1
	var h := data.heights
	var wide := data.points()
	for z in range(0, per + 1, 2): # One cell of the coarse mesh after the other, it is lower up to one of its cells farther out.
		var span := _span(lowest, z - 2, z + 4)
		for x in range(maxi(span.x - 3, 0) / 2 * 2, mini(span.y + 2, per + 1), 2):
			var k := z / 2 * (per / 2 + 1) + x / 2
			if x == per or z == per: # Only the border is left there.
				for j in 2:
					var at := Vector2i(x + int(z == per) * j, z + int(z < per) * j)
					if at.x <= per:
						_lower_point(points, changes, at.y * n + at.x, deep[at.y * n + at.x], _far_at(far, per, at))
				continue
			var a := far[k]
			var b := far[k + 1]
			var c := far[k + per / 2 + 1]
			var d := far[k + per / 2 + 2]
			var there := [a, (a + b) * 0.5, (a + c) * 0.5, (b + c) * 0.5]
			var middle := [(a * 2.0 + b + c) * 0.25, (b * 3.0 + c) * 0.25, (b + c * 3.0) * 0.25, (d * 2.0 + b + c) * 0.25]
			for j in 4:
				var p := (z + j / 2) * n + x + j % 2
				_lower_point(points, changes, p, deep[p], there[j])
				var e := deep[p] + deep[p + n + 1]
				if e != deep[p + 1] + deep[p + n]: # The center lies on the diagonal with the smaller height difference.
					var i := (start.y + z + j / 2) * wide + start.x + x + j % 2
					e = e if absf(h[i] - h[i + wide + 1]) < absf(h[i + 1] - h[i + wide]) else deep[p + 1] + deep[p + n]
				_lower_point(points, changes, n * n + (z + j / 2) * per + x + j % 2, e * 0.5, middle[j])
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_TEX_UV] = changes
	return out


static func _lower_point(points: PackedVector3Array, changes: PackedVector2Array, k: int, deep: float, far: float) -> void:
	if deep or far:
		points[k].y -= deep
		changes[k].y = deep - far


## Numbers of the cells that a hard edge or a curb runs through. Far inside a road there is only its ground, which the simple
## shader draws just the same.
static func _at_edges(data: TerrainData, start: Vector2i, per: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if data.road_edge.is_empty():
		return out
	var n := data.points()
	var fields: Array[PackedByteArray] = [data.ground_a, data.ground_b, data.ground_c, data.ground_d, data.ground_e, data.ground_f]
	var none := PackedByteArray()
	none.resize(per + 1)
	var curbs := data.road_curb
	var above := none ## For each point of the previous row: 0 not at a road, 1 at its edge, 2 far inside.
	for z in per + 1:
		var first := (start.y + z) * n + start.x
		var grounds := data.road_ground.slice(first, first + per + 1)
		var row := none
		if grounds.count(0) < grounds.size():
			row = grounds
			for x in per + 1:
				if row[x]:
					var place := row[x] - 1 if row[x] < 8 else row[x] # Up to 7 the shares start with ground 1, after that with ground 8.
					row[x] = 2 if data.road_edge[first + x] == 255 and fields[place / 4][(first + x) * 4 + place % 4] == 255 and (curbs.is_empty() or curbs[(first + x) * 4] == 0 or data.beyond_curb(first + x) >= 255) else 1 # Half a meter, from afar the curb is blurred.
		if z and (row != none or above != none):
			for x in per:
				var a := row[x]
				if a == 1 or a != row[x + 1] or a != above[x] or a != above[x + 1]:
					out.append((z - 1) * per + x)
		above = row
	return out


## A mesh of the lattice without the skipped indices, and as a second surface these cells and the additional parts. Whatever lies in the
## "shared" cells becomes a third one. "size" is how many indices a cell has, "per" how many cells a side has.
static func _split(lattice: Array, cells: PackedInt32Array, size: int, skipped: PackedInt32Array, rim: int, materials: Array, shared: Dictionary, per: int, vertices := PackedVector3Array(), normals := PackedVector3Array(), colors := PackedVector2Array(), heights := PackedVector2Array()) -> ArrayMesh:
	var all: PackedInt32Array = lattice[Mesh.ARRAY_INDEX]
	var points: PackedVector3Array = lattice[Mesh.ARRAY_VERTEX]
	var changes: PackedVector2Array = lattice[Mesh.ARRAY_TEX_UV]
	var indices := PackedInt32Array()
	var from := 0
	skipped.sort()
	for until in skipped:
		indices.append_array(all.slice(from, until))
		from = until + (size if until < rim else 6)
	indices.append_array(all.slice(from))
	for cell in cells:
		for i in all.slice(cell * size, (cell + 1) * size):
			vertices.append(points[i])
			colors.append(changes[i])
	normals.resize(vertices.size())
	heights.resize(vertices.size())
	var rest := lattice.duplicate()
	rest[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rest)
	mesh.surface_set_material(0, materials[0])
	var triangles: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	if shared:
		var wide := (points[per].x - points[0].x) / per
		for k in range(0, vertices.size(), 3):
			var middle := (vertices[k] + vertices[k + 1] + vertices[k + 2]) / 3.0 / wide
			triangles[int(shared.has(int(middle.z) * per + int(middle.x)))].append_array(PackedInt32Array([k, k + 1, k + 2]))
	for k in 2:
		if shared and triangles[k].is_empty() or k and not shared:
			continue
		var parts := []
		parts.resize(Mesh.ARRAY_MAX)
		parts[Mesh.ARRAY_VERTEX] = vertices
		parts[Mesh.ARRAY_NORMAL] = normals
		parts[Mesh.ARRAY_TEX_UV] = colors
		parts[Mesh.ARRAY_TEX_UV2] = heights
		if shared:
			parts[Mesh.ARRAY_INDEX] = triangles[k]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
		mesh.surface_set_material(mesh.get_surface_count() - 1, materials[k + 1])
	return mesh


## Splits a cell into the ground, the road and the step in between.
static func _cut_cell(data: TerrainData, start: Vector2i, cell: Vector2i, per: int, deep: PackedFloat32Array, beside: PackedByteArray, vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedVector2Array) -> void:
	var n := data.points()
	var ground := PackedVector3Array() # As in the mesh, clockwise.
	var road: Array[PackedVector3Array] = [PackedVector3Array()]
	var crossings: Array[Vector3] = [] # x, z and how deep the step is. By turns onto the road and back to the ground.
	var width := 0.0
	for c in 4:
		var here := cell + CORNERS[c]
		var next := cell + CORNERS[(c + 1) % 4]
		var k := here.y * (per + 1) + here.x
		var k2 := next.y * (per + 1) + next.x
		var i := (start.y + here.y) * n + start.x + here.x
		var pos := Vector2(here) * CELL
		if beside[k]:
			ground.append(Vector3(pos.x, GROUND, pos.y))
		else:
			road[-1].append(Vector3(pos.x, ROAD + deep[k], pos.y))
			width = maxf(width, ((data.road_curb[i * 4 + 3] >> 3) + 1) * TerrainData.CURB_STEP)
		if beside[k] == beside[k2]:
			continue
		var i2 := (start.y + next.y) * n + start.x + next.x
		var a := data.beyond_curb(i)
		var b := data.beyond_curb(i2)
		# The far side of the step is always beyond the curb, no matter what the numbers of another road say.
		var on_road := maxf(b if beside[k] else a, 10.0)
		var on_ground := minf(a if beside[k] else b, -10.0)
		var share := on_road / (on_road - on_ground)
		if data.road_edge[i] and data.road_edge[i2] and data.road_ground[i] != data.road_ground[i2]:
			# Its number is about another road. This one ends after half a meter, which is 255, or where the other one begins.
			var inside := TerrainData.edge_distance(data.road_edge[i if beside[k] else i2])
			share = minf(on_road / 255.0, 1.0 - clampf(inside / CELL, 0.0, 0.9))
		pos = pos.lerp(Vector2(next) * CELL, 1.0 - share if beside[k] else share)
		var high := maxf(deep[k], deep[k2])
		ground.append(Vector3(pos.x, GROUND, pos.y))
		if beside[k] and road[-1]: # Two opposite corners lie on the road: each one is a part of its own.
			road.append(PackedVector3Array())
		road[-1].append(Vector3(pos.x, ROAD + high, pos.y))
		crossings.append(Vector3(pos.x, high, pos.y))
	if road.size() > 1 and not beside[cell.y * (per + 1) + cell.x]: # The first corner belongs to the last part.
		road[-1].append_array(road.pop_front())
	for part: PackedVector3Array in [ground] + road:
		for j in range(2, part.size()):
			for v: Vector3 in [part[0], part[j - 1], part[j]]:
				vertices.append(v)
				normals.append(Vector3.UP)
				colors.append(Vector2.ZERO)
	# A step leads from where the outline leaves the road to where it came onto it.
	var first := 0 if beside[cell.y * (per + 1) + cell.x] else 1
	for j in range(first, crossings.size() + first, 2):
		var onto := crossings[j % crossings.size()]
		var off := crossings[(j + 1) % crossings.size()]
		if maxf(onto.y, off.y) == 0.0:
			continue
		var along := Vector2(onto.x - off.x, onto.z - off.z).normalized()
		var to_road := Vector2(-along.y, along.x)
		var top := -to_road * 0.01
		var bottom := -to_road * minf(maxf(onto.y, off.y) + 0.01, width - 0.02) # A narrow curb is stretched.
		for v: Array in [[off, 0.0], [onto, 0.0], [onto, onto.y], [off, 0.0], [onto, onto.y], [off, off.y]]:
			vertices.append(Vector3(v[0].x, STEP + v[1], v[0].z))
			normals.append(Vector3(to_road.x, 0.0, to_road.y))
			colors.append(bottom if v[1] else top)
