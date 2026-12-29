extends RefCounted
## Turns the individual links of a hedge, a fence or a wall into one continuous row. Where two
## ends meet, they share direction and cross-section; in between, the model is bent along the curve.

const Template := preload("terrain_template.gd")
const HIT := 0.35 ## Two ends that belong together are this close to each other.
const CORNER := deg_to_rad(30.0) ## A single bend above this stays a corner and is mitered.
const MOST_CORNERS := 40000 ## Larger models stay straight, bending them would take too long.

## A link: from a to b, with direction (ta, tb), miter (ka, kb) and up (oa, ob) at both ends.
class Limb:
	var a: Vector3
	var b: Vector3
	var ta: Vector2
	var tb: Vector2
	var ka := 0.0
	var kb := 0.0
	var oa := Vector3.UP
	var whether := Vector3.UP
	var vertical := false
	var round_a := false ## Does the row end freely here and should it be rounded?
	var round_b := false

	func values() -> Array:
		return [a, b, ta, tb, ka, kb, oa, whether, vertical]

	## How much it bends sideways in total.
	func curvature() -> float:
		return absf(ta.angle_to(tb))


## Finds the neighbors of all links in a list (see TerrainData.STEP_SIZE). Returns { position in the list: link } for
## all that do not simply continue straight. "resting_height" gives the height for a location.
## With "all" the straight ones are included too. Free ends are rounded if in X and Z they are closer than "round_until" to the
## center of the map. At the map border the row may continue on the neighboring map.
static func connect_to(list: PackedFloat32Array, vertical: bool, resting_height: Callable, all := false, round_until := 0.0) -> Dictionary:
	# Two ends per link: 2 * index is the start, 2 * index + 1 the end.
	var positions := PackedVector2Array()
	var outside := PackedVector2Array()
	var fan := {}
	for i in range(0, list.size(), TerrainData.STEP_SIZE):
		var pos := Vector2(list[i], list[i + 1])
		var way := Vector2.from_angle(list[i + 2])
		for side: float in [-1.0, 1.0]:
			positions.append(pos + way * list[i + 4] * 0.5 * side)
			outside.append(way * side)
			var compartment := Vector2i((positions[-1] / HIT).floor())
			if not fan.has(compartment):
				fan[compartment] = PackedInt32Array()
			fan[compartment].append(positions.size() - 1)
	# The best partner is close and continues as straight as possible. It has to be mutual.
	var best_item := PackedInt32Array()
	for e in positions.size():
		var compartment := Vector2i((positions[e] / HIT).floor())
		var chosen := -1
		var note := INF
		for z in [-1, 0, 1]:
			for x in [-1, 0, 1]:
				for k: int in fan.get(compartment + Vector2i(x, z), PackedInt32Array()):
					var broad := positions[e].distance_to(positions[k])
					var kink := absf(outside[e].angle_to(-outside[k]))
					if k / 2 != e / 2 and broad <= HIT and kink < deg_to_rad(130.0) and broad * 4.0 + kink < note:
						note = broad * 4.0 + kink
						chosen = k
		best_item.append(chosen)
	var partner := PackedInt32Array()
	var kinks := PackedFloat32Array() # Signed, in the running direction of the link.
	for e in positions.size():
		var k := best_item[e]
		partner.append(k if k >= 0 and best_item[k] == e else -1)
		kinks.append(0.0 if partner[e] < 0 else outside[k].angle_to(-outside[e]) if e % 2 == 0 else outside[e].angle_to(-outside[k]))
	var out := {}
	for index in positions.size() / 2:
		var a := 2 * index
		var b := a + 1
		var round_shape := [a, b].map(func(e: int) -> bool: return partner[e] < 0 and maxf(absf(positions[e].x), absf(positions[e].y)) < round_until)
		if partner[a] < 0 and partner[b] < 0 and not all and not round_shape.has(true):
			continue
		var g := Limb.new()
		var pos_a := positions[a] if partner[a] < 0 else (positions[a] + positions[partner[a]]) * 0.5
		var pos_b := positions[b] if partner[b] < 0 else (positions[b] + positions[partner[b]]) * 0.5
		var d := outside[b]
		var long := maxf(pos_a.distance_to(pos_b), 0.01)
		g.vertical = vertical
		g.round_a = round_shape[0]
		g.round_b = round_shape[1]
		g.a = Vector3(pos_a.x, resting_height.call(pos_a), pos_a.y)
		g.b = Vector3(pos_b.x, resting_height.call(pos_b), pos_b.y)
		var top := Vector3.UP if vertical else _top(d, (g.b.y - g.a.y) / long)
		g.ta = d
		g.tb = d
		g.oa = top
		g.whether = top
		var soft := [false, false]
		for e: int in [a, b]:
			var p := partner[e]
			if p < 0:
				continue
			var shared := d.rotated(kinks[e] * (-0.5 if e == a else 0.5))
			# If the neighbors bend too, it is a curve. If the bend stands alone, it is a corner.
			var all_around := maxf(absf(kinks[e ^ 1]), absf(kinks[p ^ 1]))
			if absf(kinks[e]) > CORNER and all_around < absf(kinks[e]) * 0.35:
				var k := clampf(tan(kinks[e] * 0.5), -1.5, 1.5) * (1.0 if e == b else -1.0)
				if e == a: g.ka = k
				else: g.kb = k
			else:
				soft[e % 2] = true
				if e == a: g.ta = shared
				else: g.tb = shared
			# On a slope both ends tilt equally.
			if not vertical:
				var q := p / 2 * 2
				var across := _top(outside[q + 1], (resting_height.call(positions[q + 1]) - resting_height.call(positions[q])) / maxf(positions[q].distance_to(positions[q + 1]), 0.01))
				if e == a: g.oa = (top + across).normalized()
				else: g.whether = (top + across).normalized()
		# A free end finishes in an arc.
		if soft[0] and partner[b] < 0:
			g.tb = d.rotated(clampf(g.ta.angle_to(d), -0.45, 0.45))
		if soft[1] and partner[a] < 0:
			g.ta = d.rotated(-clampf(d.angle_to(g.tb), -0.45, 0.45))
		var shifted := maxf(pos_a.distance_to(positions[a]), pos_b.distance_to(positions[b])) > 0.01
		var steepness := maxf(g.oa.distance_to(top), g.whether.distance_to(top))
		if all or round_shape.has(true) or shifted or steepness > 0.02 or absf(g.ka) + absf(g.kb) > 0.01 or absf(g.ta.angle_to(d)) + absf(d.angle_to(g.tb)) > 0.01:
			out[index * TerrainData.STEP_SIZE] = g
	return out


static func _top(direction: Vector2, incline: float) -> Vector3:
	return Vector3(-direction.x * incline, 1.0, -direction.y * incline).normalized()


## Position, side and up at n + 1 places on the link between the fractions of and bis.
## The miter is contained in the side. Four values per place: location, side, up, running direction.
static func frame(g: Limb, of: float, until: float, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := Vector2(g.a.x, g.a.z)
	var b := Vector2(g.b.x, g.b.z)
	var long := a.distance_to(b)
	var incline := (g.b.y - g.a.y) / maxf(long, 0.01)
	# With this length an even arc becomes a circle.
	var pull_move := long * (1.0 + pow(g.ta.angle_to(g.tb), 2.0) / 16.0)
	for i in n + 1:
		var t := lerpf(of, until, i / float(n))
		var t2 := t * t
		var t3 := t2 * t
		var pos := a * (2.0 * t3 - 3.0 * t2 + 1.0) + g.ta * pull_move * (t3 - 2.0 * t2 + t) + b * (3.0 * t2 - 2.0 * t3) + g.tb * pull_move * (t3 - t2)
		var way := (a * (6.0 * t2 - 6.0 * t) + g.ta * pull_move * (3.0 * t2 - 4.0 * t + 1.0) + b * (6.0 * t - 6.0 * t2) + g.tb * pull_move * (3.0 * t2 - 2.0 * t)).normalized()
		var front_side := Vector3(way.x, 0, way.y)
		var side := Vector3.UP.cross(front_side)
		var top := Vector3.UP
		if not g.vertical:
			top = _top(way, incline)
			top = (g.oa.lerp(top, t * 2.0) if t < 0.5 else top.lerp(g.whether, t * 2.0 - 1.0)).normalized()
		var miter := g.ka * (1.0 - t * 2.0) if t < 0.5 else g.kb * (t * 2.0 - 1.0)
		var ongoing := (front_side + Vector3.UP * incline if g.vertical else side.cross(top)).normalized()
		out.append(Vector3(pos.x, lerpf(g.a.y, g.b.y, t), pos.y))
		out.append(side + front_side * miter)
		out.append(top)
		out.append(ongoing)
	return out


## The same for a rounded end: n + 1 places in a semicircle around the location at fraction t. "deep" is how far it extends in
## the running direction, "radius" half the width of the model. Goes together with bend() using "half".
static func cap(g: Limb, t: float, at_end: bool, deep: float, radius: float, n: int) -> PackedVector3Array:
	var here := frame(g, t, t, 1)
	var beyond := 1.0 if at_end else -1.0
	var side := here[1] * beyond
	var front_side := here[3] * beyond * deep / radius
	var out := PackedVector3Array()
	for i in n + 1:
		var w := PI * i / n
		out.append(here[0])
		out.append(side * cos(w) + front_side * sin(w))
		out.append(here[2])
		out.append((front_side * cos(w) - side * sin(w)).normalized())
	return out


## How far the curve deviates at most from the straight line between its ends, in meters.
static func arch(spots: PackedVector3Array) -> float:
	var broad := 0.0
	var latest := spots.size() - 4
	for i in range(4, latest, 4):
		broad = maxf(broad, spots[i].distance_to(Geometry3D.get_closest_point_to_segment(spots[i], spots[0], spots[latest])))
	return broad


## A model ready for bending: finely subdivided in the running direction and in coordinates along the row.
class Shape:
	var pieces := 4
	var radius := 0.05 ## Half the width across the row.
	var patches: Array[Dictionary] = [] ## { mesh, patch_area, fields, lengthwise, spot, crosswise, high, normals (lengthwise, high, crosswise), tangents, lods }


## Returns null if the model cannot be bent.
static func prepare_all(template: Template, along_x: bool) -> Shape:
	var shape := Shape.new()
	var axis := 0 if along_x else 2
	var of := template.bounds.position[axis]
	var long := maxf(template.bounds.size[axis], 0.1)
	shape.pieces = clampi(ceili(long / 0.25), 4, 10)
	var amount := 0
	for m in template.meshes.size():
		var mesh := template.meshes[m]
		for f in mesh.get_surface_count():
			if mesh is ArrayMesh and mesh.surface_get_primitive_type(f) != Mesh.PRIMITIVE_TRIANGLES:
				return null
			var fields := mesh.surface_get_arrays(f)
			for what in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_INDEX):
				if fields[what] != null:
					return null # Bones and custom values cannot be subdivided sensibly.
			var pose := template.mesh_layers[m]
			_subdivide(fields, pose, axis, of, long, shape.pieces)
			if pose.basis.determinant() < 0.0: # Mirrored parts would otherwise show their back side.
				var corners: PackedInt32Array = fields[Mesh.ARRAY_INDEX]
				for i in range(0, corners.size(), 3):
					var e := corners[i]
					corners[i] = corners[i + 1]
					corners[i + 1] = e
				fields[Mesh.ARRAY_INDEX] = corners
			var positions: PackedVector3Array = pose * (fields[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			amount += positions.size()
			if amount > MOST_CORNERS:
				return null
			var spot := PackedInt32Array()
			var share := PackedFloat32Array()
			var crosswise := PackedFloat32Array()
			var high := PackedFloat32Array()
			for p in positions:
				var u := clampf((p[axis] - of) / long, 0.0, 1.0) * shape.pieces
				var k := mini(int(u), shape.pieces - 1)
				spot.append(k)
				share.append(u - k)
				crosswise.append(-p.z if along_x else p.x)
				shape.radius = maxf(shape.radius, absf(crosswise[-1]))
				high.append(p.y)
			var rotating := pose.basis.inverse().transposed()
			var part := { mesh = m, patch_area = f, fields = fields, spot = spot, share = share, crosswise = crosswise, high = high, normals = PackedVector3Array(), tangents = PackedVector3Array() }
			if fields[Mesh.ARRAY_NORMAL] != null:
				for v: Vector3 in fields[Mesh.ARRAY_NORMAL]:
					part.normals.append(_along((rotating * v).normalized(), along_x))
			if fields[Mesh.ARRAY_TANGENT] != null:
				var t: PackedFloat32Array = fields[Mesh.ARRAY_TANGENT]
				for i in range(0, t.size(), 4):
					part.tangents.append(_along((pose.basis * Vector3(t[i], t[i + 1], t[i + 2])).normalized(), along_x))
			# New points are appended at the end when subdividing, so the indices of the LOD levels remain valid.
			part.lods = {}
			var tiers := Template.lod_tiers(mesh, f)
			for deviation: float in tiers:
				var step_height: PackedInt32Array = tiers[deviation]
				if pose.basis.determinant() < 0.0:
					step_height.reverse()
				var size := pose.basis.get_scale().abs()
				part.lods[deviation * size[size.max_axis_index()]] = step_height
			shape.patches.append(part)
	return shape


static func _along(v: Vector3, along_x: bool) -> Vector3:
	return Vector3(v.x, v.y, -v.z) if along_x else Vector3(v.z, v.y, v.x)


## Cuts all triangles at the boundaries of the pieces, otherwise long boards would stay straight in the curve.
static func _subdivide(fields: Array, pose: Transform3D, axis: int, of: float, long: float, pieces: int) -> void:
	var positions: PackedVector3Array = fields[Mesh.ARRAY_VERTEX]
	var broad := PackedFloat32Array()
	for p in pose * positions:
		broad.append(p[axis])
	var corners := PackedInt32Array()
	if fields[Mesh.ARRAY_INDEX] != null:
		corners = fields[Mesh.ARRAY_INDEX]
	else:
		corners = PackedInt32Array(range(positions.size()))
	for k in range(1, pieces):
		var slice := of + long * k / pieces
		var create_new := PackedInt32Array()
		var already := {}
		for i in range(0, corners.size(), 3):
			var e := [corners[i], corners[i + 1], corners[i + 2]]
			var layers_list := e.map(func(j: int) -> int: return 0 if absf(broad[j] - slice) < 0.002 else signi(1 if broad[j] > slice else -1))
			if not (layers_list.has(1) and layers_list.has(-1)):
				create_new.append_array(PackedInt32Array(e))
				continue
			# Rotate so that the corner that is alone on its side comes first. Or the one exactly on the cut.
			var alone := 0
			for j in 3:
				if layers_list.has(0):
					if layers_list[j] == 0: alone = j
				elif layers_list[j] != layers_list[(j + 1) % 3] and layers_list[j] != layers_list[(j + 2) % 3]:
					alone = j
			var p: int = e[alone]
			var q: int = e[(alone + 1) % 3]
			var r: int = e[(alone + 2) % 3]
			if layers_list.has(0):
				var m := _split_edge(fields, broad, q, r, slice, already)
				create_new.append_array(PackedInt32Array([p, q, m, p, m, r]))
			else:
				var pq := _split_edge(fields, broad, p, q, slice, already)
				var pr := _split_edge(fields, broad, p, r, slice, already)
				create_new.append_array(PackedInt32Array([p, pq, pr, pq, q, r, pq, r, pr]))
		corners = create_new
	fields[Mesh.ARRAY_INDEX] = corners


static func _split_edge(fields: Array, broad: PackedFloat32Array, a: int, b: int, slice: float, already: Dictionary) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if already.has(key):
		return already[key]
	var t := (slice - broad[a]) / (broad[b] - broad[a])
	for what in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if fields[what] != null:
			var field: Variant = fields[what]
			field.append(field[a].lerp(field[b], t))
			fields[what] = field
	if fields[Mesh.ARRAY_TANGENT] != null:
		var tangents: PackedFloat32Array = fields[Mesh.ARRAY_TANGENT]
		for k in 3:
			tangents.append(lerpf(tangents[a * 4 + k], tangents[b * 4 + k], t))
		tangents.append(tangents[a * 4 + 3])
		fields[Mesh.ARRAY_TANGENT] = tangents
	broad.append(slice)
	already[key] = broad.size() - 1
	return broad.size() - 1


## Bends a surface along the places from frame(). Returns points, normals and tangents. "half" takes only one
## half of the model, the other collapses onto the center line.
static func bend(part: Dictionary, spots: PackedVector3Array, half := false) -> Array:
	var spot: PackedInt32Array = part.spot
	var share: PackedFloat32Array = part.share
	var crosswise: PackedFloat32Array = part.crosswise
	var high: PackedFloat32Array = part.high
	if half:
		crosswise = crosswise.duplicate()
		for i in crosswise.size():
			crosswise[i] = maxf(crosswise[i], 0.0)
	var points := PackedVector3Array()
	points.resize(spot.size())
	for i in spot.size():
		var k := spot[i] * 4
		var t := share[i]
		var of := spots[k] + spots[k + 1] * crosswise[i] + spots[k + 2] * high[i]
		points[i] = of + (spots[k + 4] + spots[k + 5] * crosswise[i] + spots[k + 6] * high[i] - of) * t
	var directions := []
	for what: PackedVector3Array in [part.normals, part.tangents]:
		var rotated := PackedVector3Array()
		rotated.resize(what.size())
		for i in what.size():
			var k := spot[i] * 4
			var v := what[i]
			var of := spots[k + 3] * v.x + spots[k + 2] * v.y + spots[k + 1] * v.z
			rotated[i] = of.lerp(spots[k + 7] * v.x + spots[k + 6] * v.y + spots[k + 5] * v.z, share[i]).normalized()
		directions.append(rotated)
	return [points, directions[0], directions[1]]
