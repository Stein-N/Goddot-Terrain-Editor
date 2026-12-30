extends RefCounted
## Boulders at waterfalls. They hide the gaps between cliff and water. Shape, size and position are
## random for each waterfall but stay the same on every load.

const Template := preload("terrain_template.gd")
const SHAPES := 7

static var _shapes: Array[ArrayMesh] = []


## Angular boulders with a radius of about 1: Random planes cut them to shape, the edges are slightly beveled.
static func shapes() -> Array[ArrayMesh]:
	if _shapes:
		return _shapes
	var seed_value := 100
	while _shapes.size() < SHAPES and seed_value < 2000:
		var randomness := RandomNumberGenerator.new()
		randomness.seed = seed_value
		seed_value += 1
		var layers_mask: Array[Plane] = []
		# So that no boulder extends beyond radius 1.
		for axis: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
			layers_mask.append(Plane((axis + Vector3(randomness.randfn(), randomness.randfn(), randomness.randfn()) * 0.12).normalized(), randomness.randf_range(0.86, 0.98)))
		# First rough sides all around, then a few random fracture faces.
		var sides := randomness.randi_range(5, 7)
		for i in sides:
			var w := (i + randomness.randf_range(-0.25, 0.25)) * TAU / sides
			var n := Vector3(cos(w), randomness.randf_range(-0.15, 0.40), sin(w)).normalized()
			layers_mask.append(Plane(n, randomness.randf_range(0.66, 0.86)))
		for i in 7:
			var n := Vector3(randomness.randfn(), absf(randomness.randfn()) * (1.0 if i < 5 else -1.0), randomness.randfn()).normalized()
			layers_mask.append(Plane(n, randomness.randf_range(0.70, 0.98)))
		var mesh := _cut(layers_mask)
		if mesh:
			_shapes.append(mesh)
	return _shapes


## null if the shape is not properly closed, for example because two corners almost coincide.
static func _cut(layers_mask: Array[Plane]) -> ArrayMesh:
	const CHAMFER := 0.13 ## The faces are pulled back this far from their edges, with a rounded bevel in between.
	var corners: Array[Vector3] = []
	for p in Geometry3D.compute_convex_mesh_points(layers_mask):
		if not corners.any(func(e: Vector3) -> bool: return e.distance_squared_to(p) < 0.0004):
			corners.append(p)
	for i in corners.size():
		for k in i:
			if corners[i].distance_to(corners[k]) < 0.09:
				return null
	# For each plane its polygon, in order around the center.
	var patches: Array[Dictionary] = []
	for e in layers_mask:
		var number_ids: Array[int] = []
		var center := Vector3.ZERO
		for i in corners.size():
			if absf(e.distance_to(corners[i])) < 0.02:
				number_ids.append(i)
				center += corners[i]
		if number_ids.size() < 3:
			continue
		center /= number_ids.size()
		var u := (corners[number_ids[0]] - center).normalized()
		var v := e.normal.cross(u)
		number_ids.sort_custom(func(i: int, k: int) -> bool:
			var a := corners[i] - center
			var b := corners[k] - center
			return atan2(a.dot(v), a.dot(u)) < atan2(b.dot(v), b.dot(u)))
		var inner := {}
		for i in number_ids:
			inner[i] = corners[i].lerp(center, CHAMFER)
		patches.append({ n = e.normal, number_ids = number_ids, inner = inner, center = center })
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangle := func(positions: Array[Vector3], normals: Array[Vector3]) -> void:
		var outside := normals[0] + normals[1] + normals[2]
		var follow := [0, 1, 2] if (positions[1] - positions[0]).cross(positions[2] - positions[0]).dot(outside) < 0.0 else [0, 2, 1]
		for i: int in follow:
			st.set_normal(normals[i])
			st.add_vertex(positions[i])
	var rims := {} # Two corners -> the faces next to them.
	for index in patches.size():
		var f := patches[index]
		var amount: int = f.number_ids.size()
		for k in amount:
			var i: int = f.number_ids[k]
			var j: int = f.number_ids[(k + 1) % amount]
			triangle.call([f.center, f.inner[i], f.inner[j]] as Array[Vector3], [f.n, f.n, f.n] as Array[Vector3])
			var rim := Vector2i(mini(i, j), maxi(i, j))
			if not rims.has(rim):
				rims[rim] = []
			rims[rim].append(index)
	if corners.size() - rims.size() + patches.size() != 2:
		return null
	for rim: Vector2i in rims:
		if rims[rim].size() != 2:
			return null
		var f := patches[rims[rim][0]]
		var g := patches[rims[rim][1]]
		triangle.call([f.inner[rim.x], f.inner[rim.y], g.inner[rim.x]] as Array[Vector3], [f.n, f.n, g.n] as Array[Vector3])
		triangle.call([g.inner[rim.x], f.inner[rim.y], g.inner[rim.y]] as Array[Vector3], [g.n, f.n, g.n] as Array[Vector3])
	# Close the corners.
	for i in corners.size():
		var attached := patches.filter(func(f: Dictionary) -> bool: return f.inner.has(i))
		if attached.size() < 3:
			continue
		var axis := corners[i].normalized()
		var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := axis.cross(u)
		attached.sort_custom(func(f: Dictionary, g: Dictionary) -> bool:
			var a: Vector3 = f.inner[i] - corners[i]
			var b: Vector3 = g.inner[i] - corners[i]
			return atan2(a.dot(v), a.dot(u)) < atan2(b.dot(v), b.dot(u)))
		for k in range(1, attached.size() - 1):
			triangle.call([attached[0].inner[i], attached[k].inner[i], attached[k + 1].inner[i]] as Array[Vector3], [attached[0].n, attached[k].n, attached[k + 1].n] as Array[Vector3])
	st.index()
	return Template.with_lods(st.commit())


## Puts together the boulders for a waterfall, see search() in terrain_waterfalls.gd.
## For each boulder: shape (number), transform (Transform3D), radius and tint (0 to 1).
static func distribute(f: Dictionary, size: float, seed_value: int) -> Array[Dictionary]:
	var randomness := RandomNumberGenerator.new()
	randomness.seed = hash([snappedf(f.center.x, 0.5), snappedf(f.center.y, 0.5), seed_value])
	var out: Array[Dictionary] = []
	var drop: float = f.top - f.bottom
	var half: float = f.a.distance_to(f.b) * 0.5
	var front_side := Vector3(f.front_side.x, 0, f.front_side.y)
	var crosswise := Vector3(f.front_side.y, 0, -f.front_side.x)
	var origin_point := Vector3(f.center.x, 0, f.center.y)
	# Large falls get large boulders.
	var r := clampf(0.36 + drop * 0.035 + f.thick * 0.30, 0.42, 1.25) * size
	# "high" stretches it: Pillars at the cliff are slender, boulders at the foot wide and flat.
	var assign := func(way: float, sideways: float, height: float, radius: float, high: float) -> void:
		var bounds := Vector3(randomness.randf_range(0.90, 1.25), high * randomness.randf_range(0.85, 1.2), randomness.randf_range(0.90, 1.25)) * radius
		var tilted := 0.28 if high > 1.0 else 0.45
		var turn := Basis.from_euler(Vector3(randomness.randf_range(-tilted, tilted), randomness.randf() * TAU, randomness.randf_range(-tilted, tilted)))
		out.append({ shape = randomness.randi(), radius = radius, tone = randomness.randf(),
			pose = Transform3D(turn * Basis.from_scale(bounds), origin_point + front_side * way + crosswise * sideways + Vector3.UP * height) })
	for side: float in [-1.0, 1.0]:
		# At the edge: a boulder sticking out of the water, often with a smaller one next to it.
		var big := r * randomness.randf_range(0.9, 1.25)
		assign.call(randomness.randf_range(0.05, 0.35), side * (half + big * randomness.randf_range(0.30, 0.55)), f.top - big * randomness.randf_range(0.45, 0.80), big, 1.45)
		if randomness.randf() < 0.65:
			var small := big * randomness.randf_range(0.40, 0.65)
			assign.call(randomness.randf_range(-1.1, -0.5) * size, side * (half + small * randomness.randf_range(0.5, 1.1)), f.top - small * randomness.randf_range(0.2, 0.5), small, 0.9)
		# Down the cliff, irregular in size and offset. Further down one may be missing now and then.
		var y: float = f.top - big * 1.7
		while y > f.bottom + r * 0.7:
			var here := r * randomness.randf_range(0.60, 1.10)
			var lower: float = (f.top - y) / drop
			if lower < 0.45 or randomness.randf() < 0.8:
				# Between the cliff and the water, which falls further and further out towards the bottom.
				var way: float = lerpf(0.25, f.broad * 0.50, sqrt(lower)) + randomness.randf_range(-0.20, 0.20) * r
				assign.call(way, side * (half + here * randomness.randf_range(0.20, 0.70)), y, here, randomness.randf_range(1.2, 1.9))
			y -= here * randomness.randf_range(1.0, 1.7)
		# At the foot a pile of two to four boulders.
		for i in randomness.randi_range(2, 4):
			var here := r * ([1.15, 0.8, 0.55, 0.4][i] as float) * randomness.randf_range(0.85, 1.2)
			var way: float = f.broad + [-0.35, 0.45, -0.9, 1.2][i] * r + randomness.randf_range(-0.2, 0.2)
			assign.call(maxf(way, 0.35), side * (half + here * randomness.randf_range(0.25, 0.7) + (0.5 * r if i == 3 else 0.0)), f.bottom + here * randomness.randf_range(-0.10, 0.25), here, randomness.randf_range(0.7, 1.25))
	# Now and then one lies in the pool in front of the waterfall.
	if randomness.randf() < 0.45 and half > 1.2:
		var here := r * randomness.randf_range(0.35, 0.6)
		assign.call(f.broad + randomness.randf_range(1.0, 2.0), randomness.randf_range(0.5, 0.95) * half * (1.0 if randomness.randf() < 0.5 else -1.0), f.bottom - here * 0.15, here, 0.8)
	return out
