extends SceneTree
## Creates the shipped example models and object types.
## Usage: godot --headless --path . --script res://tools/build_models.gd
## Slope plants only: append -- hang, bridges only: -- bridges, grass models only: -- grass
## Run tools/build_previews.gd afterwards, otherwise new types have no preview images.

const TARGET := "res://addons/terrain_editor/models/"
const TYPES := "res://addons/terrain_editor/objects/"
const K := TerrainObjectType.Category
const WOOD := Color(0.50, 0.34, 0.24)
const WHITE := Color(0.93, 0.92, 0.88)

var _st: SurfaceTool
var _tiers := {} ## Custom LOD levels: deviation in meters -> arrays.
var _stones: Array[Array] = [] ## All stones of a wall: [center, dimensions, color].
var _noise := FastNoiseLite.new()
var _material := StandardMaterial3D.new()


func _init() -> void:
	_noise.frequency = 1.1
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.95
	_material.metallic_specular = 0.2
	var only_slope := "slope" in OS.get_cmdline_user_args()
	var only_bridges := "bridges" in OS.get_cmdline_user_args()
	var only_grass := "grass" in OS.get_cmdline_user_args()
	if not only_slope and not only_bridges and not only_grass:
		ResourceSaver.save(_material, TARGET + "material.tres")
	_material = load(TARGET + "material.tres")
	if only_grass:
		_build_grass()
		quit()
		return
	if not only_slope:
		_build_bridges()
	if only_bridges:
		print("Bridges done")
		quit()
		return
	_build_slope_plants()
	if only_slope:
		print("Slope plants done")
		quit()
		return

	_begin()
	_hedge_body(Color(0.36, 0.58, 0.26))
	var hedge := _save("hedge", _box_shape(Vector3(2.0, 1.2, 0.86)), Vector3(0, 0.6, 0))

	_begin()
	for x: float in [-0.7, 0.7]:
		_cuboid(Vector3(x, 0.5, 0), Vector3(0.14, 1.0, 0.14), WHITE)
		_cuboid(Vector3(x, 1.02, 0), Vector3(0.19, 0.06, 0.19), WHITE)
	for y: float in [0.38, 0.74]:
		_cuboid(Vector3(0, y, 0), Vector3(2.0, 0.13, 0.07), WHITE.darkened(0.04))
	_step_height(0.03, func() -> void:
		for x: float in [-0.7, 0.7]:
			_cuboid(Vector3(x, 0.525, 0), Vector3(0.15, 1.05, 0.15), WHITE, [0, 2])
		for y: float in [0.38, 0.74]:
			_cuboid(Vector3(0, y, 0), Vector3(2.0, 0.13, 0.07), WHITE.darkened(0.04), [1, 2]))
	var fence := _save("fence", _box_shape(Vector3(2.0, 1.05, 0.16)), Vector3(0, 0.525, 0))

	var leaves: Array[PackedScene] = []
	for v in 2:
		_begin()
		_stem(0.17, 0.12, 1.9)
		var g := Color(0.42, 0.66, 0.31) if v == 0 else Color(0.47, 0.69, 0.33)
		_ball(Vector3(0, 2.75, 0), 1.18, g, v * 10)
		for i in 4:
			var w := i * TAU / 4.0 + v * 0.7
			_ball(Vector3(cos(w) * 0.68, 2.25 + (i % 2) * 0.45, sin(w) * 0.68), 0.72 + (i % 2) * 0.1, g, v * 10 + i + 1)
		leaves.append(_save("broadleaf_tree_%d" % (v + 1), _stem_shape(0.3, 2.4), Vector3(0, 1.2, 0)))

	var needle: Array[PackedScene] = []
	for v in 2:
		_begin()
		_stem(0.16, 0.1, 0.9)
		var high := 4.3 if v == 0 else 3.5
		var wide := 1.15 if v == 0 else 1.25
		for i in 5:
			var t := i / 5.0
			_cone(0.55 + t * (high - 1.2), wide * (1.0 - t * 0.78), high * 0.36 * (1.0 - t * 0.35), Color(0.09, 0.42, 0.33).lerp(Color(0.24, 0.62, 0.44), t * 0.8 + v * 0.1), v * 7 + i)
		needle.append(_save("conifer_%d" % (v + 1), _stem_shape(0.32, 2.4), Vector3(0, 1.2, 0)))

	_begin()
	for i in 3:
		var w := i * TAU / 3.0
		_ball(Vector3(cos(w) * 0.26, 0.36 + i * 0.05, sin(w) * 0.26), 0.44, Color(0.40, 0.62, 0.29), 40 + i)
	var bush := _save("bush", _stem_shape(0.5, 0.9), Vector3(0, 0.45, 0))

	_begin()
	for i in 3:
		_cuboid(Vector3(-0.333 + i / 3.0, 0.02, 0), Vector3(0.30, 0.08, 1.9), WOOD.lightened(0.24 + (i * 2 % 3) * 0.04))
	for z: float in [-0.78, 0.78]:
		_cuboid(Vector3(0, -0.07, z), Vector3(1.0, 0.12, 0.14), WOOD)
		_cuboid(Vector3(0, -0.55, z), Vector3(0.12, 1.2, 0.12), WOOD)
	_step_height(0.06, func() -> void:
		_cuboid(Vector3(0, 0.02, 0), Vector3(1.0, 0.08, 1.9), WOOD.lightened(0.28))
		for z: float in [-0.78, 0.78]:
			_cuboid(Vector3(0, -0.07, z), Vector3(1.0, 0.12, 0.14), WOOD, [2])
			_cuboid(Vector3(0, -0.55, z), Vector3(0.12, 1.2, 0.12), WOOD, [0, 2]))
	var jetty := _save("jetty", _box_shape(Vector3(1.0, 0.2, 1.9)), Vector3(0, -0.04, 0))

	var flowers: Array[PackedScene] = []
	for v in 3:
		_begin()
		for i in 3:
			var w := i * TAU / 3.0 + v
			_flower(Vector3(cos(w) * 0.17, 0, sin(w) * 0.17), 0.27 + i * 0.06, [Color(0.95, 0.45, 0.55), Color(0.97, 0.93, 0.85), Color(0.62, 0.48, 0.92)][v])
		_step_height(0.03, func() -> void:
			for i in 3:
				var w := i * TAU / 3.0 + v
				_flower_remote(Vector3(cos(w) * 0.17, 0, sin(w) * 0.17), 0.27 + i * 0.06, [Color(0.95, 0.45, 0.55), Color(0.97, 0.93, 0.85), Color(0.62, 0.48, 0.92)][v]))
		flowers.append(_save("flower_%d" % (v + 1), null, Vector3.ZERO))
	var stones: Array[PackedScene] = []
	for v in 2:
		_begin()
		_stone(Vector3(0, 0.22 if v == 0 else 0.34, 0), 0.34 if v == 0 else 0.5, 60 + v)
		if v == 0:
			_stone(Vector3(0.36, 0.10, 0.14), 0.18, 63)
		stones.append(_save("stone_%d" % (v + 1), _stem_shape(0.3 if v == 0 else 0.45, 0.6), Vector3(0, 0.2, 0)))
	_build_foliage()
	_build_grass()
	_type("7_flowers", "Flowers", K.PLANT, TerrainObjectType.Kind.SINGLE, flowers, 1.1)
	_type("8_stones", "Stones", K.OTHER, TerrainObjectType.Kind.SINGLE, stones, 3.0)
	_type("6_jetty", "Jetty", K.JETTY, TerrainObjectType.Kind.CHAIN, [jetty], 1.0)
	_wall_type("2a_stone_wall", "Stone wall", [_stone_wall(1), _stone_wall(2)])
	_wall_type("2b_brick_wall", "Brick wall", [_brick_wall()])
	_wall_type("2c_city_wall", "City wall", [_city_wall()])
	_type("1_hedge", "Hedge", K.BUSH, TerrainObjectType.Kind.CHAIN, [hedge])
	_type("2_fence", "Fence", K.WALL, TerrainObjectType.Kind.CHAIN, [fence])
	_type("3_broadleaf_tree", "Broadleaf tree", K.TREE, TerrainObjectType.Kind.SINGLE, leaves, 2.8)
	_type("4_conifer", "Conifer", K.TREE, TerrainObjectType.Kind.SINGLE, needle, 2.4)
	_type("5_bush", "Bush", K.BUSH, TerrainObjectType.Kind.SINGLE, [bush], 1.3)
	print("Models done")
	quit()


func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tiers.clear()
	_stones.clear()


## Builds a simpler version for the distance. Godot's automatic LOD makes nothing usable out of blocky models.
## It applies as soon as the deviation on screen is smaller than one pixel.
func _step_height(deviation: float, build: Callable) -> void:
	var main := _st
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	build.call()
	_st.index()
	_tiers[deviation] = _st.commit_to_arrays()
	_st = main


## Appends the vertices of the levels at the end. Only their own indices use them.
func _with_tiers() -> ArrayMesh:
	if _tiers.is_empty():
		return _st.commit()
	var fields := _st.commit_to_arrays()
	var lods := {}
	for deviation: float in _tiers:
		var step_height: Array = _tiers[deviation]
		var dist: int = fields[Mesh.ARRAY_VERTEX].size()
		var corners := PackedInt32Array()
		for e: int in step_height[Mesh.ARRAY_INDEX]:
			corners.append(dist + e)
		lods[deviation] = corners
		for what: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR]:
			fields[what] += step_height[what]
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields, [], lods)
	return out


## "more" are additional collision shapes: [box dimensions, center].
func _save(name_: String, shape: Shape3D, center: Vector3, more: Array[Array] = []) -> PackedScene:
	_st.index()
	var mesh := _with_tiers()
	mesh.surface_set_material(0, _material)
	ResourceSaver.save(mesh, TARGET + name_ + ".res", ResourceSaver.FLAG_COMPRESS)
	mesh = load(TARGET + name_ + ".res")
	var k := StaticBody3D.new()
	k.name = name_.to_pascal_case()
	var m := MeshInstance3D.new()
	m.name = "Model"
	m.mesh = mesh
	k.add_child(m)
	m.owner = k
	var f := CollisionShape3D.new()
	f.name = "Shape"
	f.shape = shape
	f.position = center
	k.add_child(f)
	f.owner = k
	if shape == null:
		k.remove_child(f)
		f.free()
	for details in more:
		var g := CollisionShape3D.new()
		g.shape = _box_shape(details[0])
		g.position = details[1]
		k.add_child(g)
		g.name = "Shape%d" % k.get_child_count()
		g.owner = k
	var scene := PackedScene.new()
	scene.pack(k)
	ResourceSaver.save(scene, TARGET + name_ + ".tscn")
	k.free()
	return load(TARGET + name_ + ".tscn")


## Both bridges are one-meter-long pieces along X. The walking surface lies just above the origin.
func _build_bridges() -> void:
	const HALF := 1.15 # How far the railing sits from the middle.
	var railing := func(axes: Array) -> void:
		for z: float in [-HALF, HALF]:
			_cuboid(Vector3(0, 0.98, z), Vector3(1.0, 0.10, 0.14), WOOD.lightened(0.16), axes)
			_cuboid(Vector3(0, 0.55, z), Vector3(1.0, 0.08, 0.07), WOOD.lightened(0.06), axes)
			_cuboid(Vector3(0, 0.40, z), Vector3(0.12, 1.10, 0.12), WOOD, [0, 2])
			_cuboid(Vector3(0, -0.20, z * 0.8), Vector3(1.0, 0.28, 0.18), WOOD.darkened(0.12), axes)
	_begin()
	for i in 4:
		_cuboid(Vector3(-0.375 + i / 4.0, 0.01, 0), Vector3(0.23, 0.08, 2.5), WOOD.lightened(0.22 + (i * 3 % 4) * 0.035))
	railing.call([1, 2])
	_step_height(0.05, func() -> void:
		_cuboid(Vector3(0, 0.01, 0), Vector3(1.0, 0.08, 2.5), WOOD.lightened(0.27), [1, 2])
		railing.call([2]))
	var edge: Array[Array] = []
	for z: float in [-HALF, HALF]:
		edge.append([Vector3(1.0, 1.05, 0.14), Vector3(0, 0.50, z)])
	var wood := _save("bridge_wood", _box_shape(Vector3(1.0, 0.30, 2.5)), Vector3(0, -0.10, 0), edge)

	var randomness := RandomNumberGenerator.new()
	randomness.seed = 31
	_begin()
	var stone := Color(0.63, 0.60, 0.55)
	_cuboid(Vector3(0, -0.36, 0), Vector3(1.0, 0.78, 2.72), stone.darkened(0.38))
	# Slabs on the walking surface, offset in each row.
	for row in 5:
		var joints: Array[float] = []
		joints.assign([0.0] if row % 2 == 0 else [-0.25, 0.25])
		var borders: Array[float] = [-0.5]
		borders.append_array(joints)
		borders.append(0.5)
		for i in borders.size() - 1:
			_cuboid(Vector3((borders[i] + borders[i + 1]) * 0.5, 0.02, -0.88 + row * 0.44), Vector3(borders[i + 1] - borders[i] - 0.03, 0.06, 0.41), stone.lightened(randomness.randf() * 0.14).darkened(randomness.randf() * 0.12))
	for z: float in [-1.26, 1.26]:
		_stones.clear()
		var main := _st # _stone_row() builds around the center. Only what it remembers matters here.
		_st = SurfaceTool.new()
		_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 5:
			var joints: Array[float] = []
			joints.assign([0.0] if i % 2 == 0 else [-0.25, 0.25])
			_stone_row(joints, -0.75 + i * 0.27, 0.27, 0.32, stone, randomness, 0.012, 0.025)
		_stone_row([], 0.60, 0.12, 0.44, stone.lightened(0.10), randomness, 0.0, 0.0)
		_st = main
		for s in _stones:
			_cuboid(s[0] + Vector3(0, 0, z), s[1], s[2])
	_step_height(0.06, func() -> void:
		_cuboid(Vector3(0, -0.36, 0), Vector3(1.0, 0.80, 2.72), stone.darkened(0.05), [1, 2])
		for z: float in [-1.26, 1.26]:
			_cuboid(Vector3(0, -0.07, z), Vector3(1.0, 1.36, 0.32), stone.darkened(0.04), [2])
			_cuboid(Vector3(0, 0.66, z), Vector3(1.0, 0.12, 0.44), stone.lightened(0.08), [1, 2]))
	edge = []
	for z: float in [-1.26, 1.26]:
		edge.append([Vector3(1.0, 1.05, 0.40), Vector3(0, 0.50, z)])
	var stony := _save("bridge_stone", _box_shape(Vector3(1.0, 0.75, 2.5)), Vector3(0, -0.325, 0), edge)
	_type("6a_wooden_bridge", "Wooden bridge", K.BRIDGE, TerrainObjectType.Kind.CHAIN, [wood], 1.0, 0.04)
	_type("6b_stone_bridge", "Stone bridge", K.BRIDGE, TerrainObjectType.Kind.CHAIN, [stony], 1.0, 0.08)


func _type(file: String, name_: String, category: TerrainObjectType.Category, kind: TerrainObjectType.Kind, scenes: Array[PackedScene], spacing := 3.0, arch := 0.0) -> void:
	var t := TerrainObjectType.new()
	t.name = name_
	t.category = category
	t.kind = kind
	t.scenes = scenes
	t.spacing = spacing
	t.floats = category in [K.JETTY, K.BRIDGE]
	t.spans = category == K.BRIDGE
	t.arch = arch
	if file == "7_flowers":
		t.auto_collision = false # Flowers should not stop anyone.
		t.view_distance = 60.0
		t.scale_min = 0.8
		t.scale_max = 1.25
	elif file == "8_stones":
		t.view_distance = 120.0
		t.scale_min = 0.6
		t.scale_max = 1.4
	if t.floats:
		t.long_axis = TerrainObjectType.Axis.X
	ResourceSaver.save(t, TYPES + file + ".tres")


func _box_shape(mass: Vector3) -> BoxShape3D:
	var f := BoxShape3D.new()
	f.size = mass
	return f


func _stem_shape(radius: float, height: float) -> CylinderShape3D:
	var f := CylinderShape3D.new()
	f.radius = radius
	f.height = height
	return f


func _point(p: Vector3, n: Vector3, color: Color) -> void:
	_st.set_normal(n.normalized())
	_st.set_color(color)
	_st.add_vertex(p)


func _patch_area(a: Vector3, b: Vector3, c: Vector3, n: Array, f: Array) -> void:
	_point(a, n[0], f[0])
	_point(b, n[1], f[1])
	_point(c, n[2], f[2])


func _cuboid(center: Vector3, mass: Vector3, color: Color, axes: Array = [0, 1, 2]) -> void:
	for axis: int in axes:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := n.cross(u)
			var e := func(a: float, b: float) -> Vector3: return center + (n + u * a + v * b) * mass * 0.5
			var bright := color.darkened(0.08 if axis == 1 else 0.0)
			_patch_area(e.call(-1, -1), e.call(-1, 1), e.call(1, 1), [n, n, n], [bright, bright, bright])
			_patch_area(e.call(-1, -1), e.call(1, 1), e.call(1, -1), [n, n, n], [bright, bright, bright])


func _stem(bottom: float, top: float, height: float) -> void:
	for i in 7:
		var a := i * TAU / 7.0
		var b := (i + 1) * TAU / 7.0
		var ra := Vector3(cos(a), 0, sin(a))
		var rb := Vector3(cos(b), 0, sin(b))
		var o := Vector3.UP * height
		var deep := Vector3.DOWN * 0.3
		_patch_area(ra * bottom + deep, o + rb * top, o + ra * top, [ra, rb, ra], [WOOD, WOOD, WOOD])
		_patch_area(ra * bottom + deep, rb * bottom + deep, o + rb * top, [ra, rb, rb], [WOOD, WOOD, WOOD])


## Irregular ball of leaves, darker at the bottom.
func _ball(center: Vector3, radius: float, color: Color, seed_value: int, shape := Vector3(1, 0.9, 1), rings := 7, parts := 11) -> void:
	_noise.seed = seed_value
	var p := func(r: int, t: int) -> Array:
		var w := r * PI / rings
		var d := Vector3(sin(w) * cos(t * TAU / parts), cos(w), sin(w) * sin(t * TAU / parts))
		var x := _noise.get_noise_3dv(d * 2.0)
		return [center + d * radius * (1.0 + x * 0.32) * shape, d, color.darkened(clampf(0.28 - d.y * 0.32, 0.0, 0.5)).lightened(clampf(x * 0.35, 0.0, 0.2))]
	for r in rings:
		for t in parts:
			var a: Array = p.call(r, t)
			var b: Array = p.call(r, (t + 1) % parts)
			var c: Array = p.call(r + 1, (t + 1) % parts)
			var d: Array = p.call(r + 1, t)
			if r > 0:
				_patch_area(a[0], c[0], b[0], [a[1], c[1], b[1]], [a[2], c[2], b[2]])
			if r < rings - 1:
				_patch_area(a[0], d[0], c[0], [a[1], d[1], c[1]], [a[2], d[2], c[2]])


## Walls reach a little into the ground so that no gap remains on slopes.
func _wall_type(file: String, name_: String, scenes: Array[PackedScene]) -> void:
	var t := TerrainObjectType.new()
	t.name = name_
	t.category = K.WALL
	t.kind = TerrainObjectType.Kind.CHAIN
	t.scenes = scenes
	t.long_axis = TerrainObjectType.Axis.X
	t.vertical = true
	ResourceSaver.save(t, TYPES + file + ".tres")


## Fills a row from -0.5 to 0.5 m with stones. "joints" are the places in between.
func _stone_row(joints: Array[float], y: float, high: float, thick: float, color: Color, randomness: RandomNumberGenerator, dispersion: float, joint := 0.018) -> void:
	var borders: Array[float] = [-0.5]
	borders.append_array(joints)
	borders.append(0.5)
	for i in borders.size() - 1:
		# At the ends there is only half a joint, the neighboring piece brings the other half.
		var of := borders[i] + joint * 0.5
		var until := borders[i + 1] - joint * 0.5
		var deep := thick + randomness.randf_range(-dispersion, dispersion)
		# Each stone gets its own shade, sometimes warmer, sometimes cooler.
		var tone := color.lightened(randomness.randf() * 0.16).darkened(randomness.randf() * 0.20)
		tone = tone.lerp([Color(0.62, 0.50, 0.38), Color(0.52, 0.52, 0.54)][randomness.randi() % 2], randomness.randf() * 0.22)
		_stones.append([Vector3((of + until) * 0.5, y + high * 0.5, 0), Vector3(until - of, high - joint, deep), tone])
		_cuboid(_stones[-1][0], _stones[-1][1], tone)


## Average color of a wall seen from the front, between two heights. The joints are visible between the stones.
func _blend_tone(of: float, until: float, joints: Color) -> Color:
	var sum_total := Color(0, 0, 0)
	var rest := until - of
	for s in _stones:
		if s[0].y > of and s[0].y < until:
			var big: float = s[1].x * s[1].y
			sum_total += (s[2] as Color).srgb_to_linear() * big
			rest -= big
	sum_total += joints.srgb_to_linear() * maxf(rest, 0.0)
	return Color(sum_total.r / (until - of), sum_total.g / (until - of), sum_total.b / (until - of)).linear_to_srgb()


## Only front and back of the stones up to this height, the narrow sides in the joints are dropped.
func _stone_fronts(until: float) -> void:
	for s in _stones:
		if s[0].y < until:
			_cuboid(s[0], s[1], s[2], [2])


func _stone_wall(seed_value: int) -> PackedScene:
	var randomness := RandomNumberGenerator.new()
	randomness.seed = seed_value
	_begin()
	_cuboid(Vector3(0, 0.35, 0), Vector3(1.0, 1.0, 0.30), Color(0.45, 0.38, 0.29))
	var y := -0.15
	for high: float in [0.27, 0.22, 0.24, 0.19]:
		var center := randomness.randf_range(-0.12, 0.12)
		var joints: Array[float] = []
		joints.assign([center] if randomness.randf() < 0.4 else [center - 0.2, center + 0.16])
		_stone_row(joints, y, high, 0.42, Color(0.72, 0.65, 0.53), randomness, 0.035)
		y += high
	_stone_row([randomness.randf_range(-0.1, 0.1)], y, 0.13, 0.52, Color(0.83, 0.77, 0.64), randomness, 0.02)
	var top: float = _stones[-1][0].y
	_step_height(0.1, func() -> void:
		_cuboid(Vector3(0, (y - 0.15) * 0.5, 0), Vector3(1.0, y + 0.15, 0.42), _blend_tone(-0.15, y, Color(0.45, 0.38, 0.29)))
		_cuboid(Vector3(0, top, 0), Vector3(1.0, 0.112, 0.52), _blend_tone(y, y + 0.13, Color(0.45, 0.38, 0.29))))
	return _save("wall_stone_%d" % seed_value, _box_shape(Vector3(1.0, 1.05, 0.46)), Vector3(0, 0.375, 0))


func _brick_wall() -> PackedScene:
	var randomness := RandomNumberGenerator.new()
	randomness.seed = 7
	_begin()
	_cuboid(Vector3(0, 0.70, 0), Vector3(1.0, 1.7, 0.25), Color(0.60, 0.52, 0.44))
	var brick := Color(0.63, 0.29, 0.25)
	for i in 14:
		var joints: Array[float] = []
		joints.assign([-0.25, 0.0, 0.25] if i % 2 == 0 else [-0.375, -0.125, 0.125, 0.375])
		_stone_row(joints, -0.15 + i * 0.118, 0.118, 0.28, brick, randomness, 0.004, 0.016)
	_stone_row([0.0], 1.50, 0.09, 0.40, Color(0.80, 0.74, 0.61), randomness, 0.0)
	var joint := Color(0.60, 0.52, 0.44)
	var ledge := func() -> void: _cuboid(Vector3(0, 1.545, 0), Vector3(1.0, 0.074, 0.40), _blend_tone(1.50, 1.59, joint))
	_step_height(0.02, func() -> void:
		_cuboid(Vector3(0, 0.70, 0), Vector3(1.0, 1.7, 0.25), joint)
		_stone_fronts(1.50)
		ledge.call())
	_step_height(0.08, func() -> void:
		_cuboid(Vector3(0, 0.6775, 0), Vector3(1.0, 1.655, 0.28), _blend_tone(-0.15, 1.502, joint))
		ledge.call())
	return _save("wall_brick", _box_shape(Vector3(1.0, 1.75, 0.32)), Vector3(0, 0.72, 0))


func _city_wall() -> PackedScene:
	var randomness := RandomNumberGenerator.new()
	randomness.seed = 12
	_begin()
	var stone := Color(0.62, 0.60, 0.57)
	_cuboid(Vector3(0, 1.35, 0), Vector3(1.0, 3.5, 0.72), stone.darkened(0.45))
	for i in 7:
		var joints: Array[float] = []
		joints.assign([0.0] if i % 2 == 0 else [-0.25, 0.25])
		_stone_row(joints, -0.4 + i * 0.49, 0.49, 0.80, stone, randomness, 0.015, 0.03)
	_stone_row([], 3.03, 0.16, 0.98, stone.lightened(0.10), randomness, 0.0)
	_cuboid(Vector3(0, 3.47, 0), Vector3(0.56, 0.56, 0.80), stone)
	_cuboid(Vector3(0, 3.78, 0), Vector3(0.64, 0.08, 0.90), stone.lightened(0.12))
	var head := func() -> void:
		_cuboid(Vector3(0, 3.11, 0), Vector3(1.0, 0.13, 0.98), _stones[-1][2])
	_step_height(0.03, func() -> void:
		_cuboid(Vector3(0, 1.35, 0), Vector3(1.0, 3.5, 0.72), stone.darkened(0.45))
		_stone_fronts(3.0)
		head.call()
		_cuboid(Vector3(0, 3.47, 0), Vector3(0.56, 0.56, 0.80), stone, [0, 2])
		_cuboid(Vector3(0, 3.78, 0), Vector3(0.64, 0.08, 0.90), stone.lightened(0.12)))
	_step_height(0.15, func() -> void:
		_cuboid(Vector3(0, 1.33, 0), Vector3(1.0, 3.46, 0.80), _blend_tone(-0.4, 3.03, stone.darkened(0.45)))
		head.call()
		_cuboid(Vector3(0, 3.505, 0), Vector3(0.58, 0.63, 0.82), stone))
	return _save("wall_town", _box_shape(Vector3(1.0, 4.1, 0.84)), Vector3(0, 1.65, 0))


#region Slope plants

## All point away from the slope with +Z, the origin lies on its surface. Whatever lies behind it is inside the rock.
func _build_slope_plants() -> void:
	var S := TerrainObjectType.Location
	var pines: Array[PackedScene] = []
	for v in 2:
		var s := 1.0 if v == 0 else -1.0
		_begin()
		var stem: Array[Vector3] = []
		stem.assign([Vector3(0, -0.35, -0.6), Vector3(0, -0.05, 0.05), Vector3(0.08 * s, 0.22, 0.6), Vector3(0.22 * s, 0.75, 1.0), Vector3(0.12 * s, 1.45, 1.12), Vector3(-0.1 * s, 2.1, 1.3)])
		if v == 1:
			stem.assign([Vector3(0, -0.3, -0.6), Vector3(0, 0.0, 0.05), Vector3(-0.15, 0.1, 0.75), Vector3(-0.35, 0.4, 1.35), Vector3(-0.3, 0.95, 1.75)])
		_tube(stem, 0.21, 0.07, WOOD)
		_tree_roots(0.2, v)
		var green := Color(0.13, 0.42, 0.28)
		var crowns := [[Vector3(-0.1, 2.3, 1.3), 0.78], [Vector3(0.75, 1.55, 1.35), 0.6], [Vector3(-0.65, 1.3, 1.5), 0.55]] if v == 0 else [[Vector3(-0.3, 1.15, 1.8), 0.72], [Vector3(0.35, 0.75, 1.5), 0.52], [Vector3(-0.95, 0.65, 1.45), 0.45]]
		for i in crowns.size():
			var pos: Vector3 = crowns[i][0]
			if i > 0:
				var branch: Array[Vector3] = []
				branch.assign([stem[-2].lerp(stem[-3], 0.3 * i), pos + Vector3.DOWN * 0.08])
				_tube(branch, 0.07, 0.035, WOOD)
			_ball(pos, crowns[i][1], green.lightened(0.08 * i), 70 + v * 5 + i, Vector3(1.0, 0.42, 0.85))
		pines.append(_save_slope("slope_pine_%d" % (v + 1), stem))
	_slope_type("9a_slope_pine", "Slope pine", pines, 3.2, S.SLOPE_UPRIGHT, 0.0, 0.75, 1.25)

	var trees: Array[PackedScene] = []
	for v in 2:
		var s := 1.0 if v == 0 else -1.0
		_begin()
		var stem: Array[Vector3] = []
		stem.assign([Vector3(0, -0.3, -0.6), Vector3(0, -0.03, 0.05), Vector3(0.1 * s, 0.3, 0.55), Vector3(0.05 * s, 0.95, 0.85 + v * 0.2), Vector3(-0.1 * s, 1.7 - v * 0.4, 1.0 + v * 0.3)])
		_tube(stem, 0.18, 0.09, WOOD.lightened(0.05))
		_tree_roots(0.17, 4 + v)
		var leaves := Color(0.42, 0.66, 0.31) if v == 0 else Color(0.55, 0.70, 0.30)
		var crown: Vector3 = stem[-1] + Vector3(0, 0.45, 0.05)
		_ball(crown, 0.85 - v * 0.1, leaves, 80 + v * 5)
		for i in 3:
			var w := i * TAU / 3.0 + 0.5 * v
			_ball(crown + Vector3(cos(w) * 0.6, -0.25 + (i % 2) * 0.3, sin(w) * 0.45 + 0.1), 0.52 + (i % 2) * 0.08, leaves, 81 + v * 5 + i)
		trees.append(_save_slope("slope_tree_%d" % (v + 1), stem))
	_slope_type("9b_slope_tree", "Crooked broadleaf tree", trees, 3.0, S.SLOPE_UPRIGHT, 0.0, 0.75, 1.25)

	_begin()
	_tree_roots(0.1, 9)
	for i in 4:
		_ball([Vector3(0, 0.22, 0.32), Vector3(0.36, 0.08, 0.24), Vector3(-0.34, 0.02, 0.26), Vector3(0.05, -0.18, 0.3)][i], [0.42, 0.32, 0.34, 0.28][i], Color(0.38, 0.60, 0.27), 90 + i)
	_slope_type("9c_slope_bush", "Slope bush", [_save("slope_bush", null, Vector3.ZERO)], 1.5, S.SLOPE_UPRIGHT, 0.0, 0.7, 1.3)

	_begin()
	var frond := func(parts: int) -> void:
		for i in 9:
			_slope_frond(lerpf(-1.35, 1.35, i / 8.0), 0.75 + 0.16 * (i % 3), 0.95 - 0.35 * (i % 2), Color(0.33, 0.58, 0.22).lightened(0.05 * (i % 3)), parts)
	frond.call(6)
	_step_height(0.03, frond.bind(3))
	var fern := _save("slope_fern", null, Vector3.ZERO)
	_slope_type("9d_slope_fern", "Slope remote", [fern], 1.0, S.SLOPE_UPRIGHT, 90.0, 0.7, 1.3)

	_slope_type("9e_ivy", "Ivy", [_ivy(1, 7, 0.85, 1.7), _ivy(2, 5, 0.6, 3.0)], 1.5, S.SLOPE_CLINGING, 120.0, 0.8, 1.35)

	var cushions: Array[PackedScene] = []
	for v in 2:
		_begin()
		var colorful: Color = [Color(0.93, 0.45, 0.68), Color(0.97, 0.94, 0.86)][v]
		var cushion := func(remote: bool) -> void:
			for i in 3:
				_ball([Vector3(0, 0, 0.0), Vector3(0.24, -0.14, 0.0), Vector3(-0.22, -0.18, 0.0)][i], [0.3, 0.22, 0.24][i], Color(0.36, 0.56, 0.27), 100 + v * 4 + i, Vector3(1.0, 0.85, 0.5), 5 if remote else 7, 8 if remote else 11)
			var randomness := RandomNumberGenerator.new()
			randomness.seed = 30 + v
			for i in 26:
				var w := randomness.randf() * TAU
				var broad := sqrt(randomness.randf())
				var dist := Vector2(cos(w) * broad, sin(w) * broad)
				var n := Vector3(dist.x * 0.6, dist.y * 0.6 + 0.25, 1.0).normalized()
				_rosette(Vector3(dist.x * 0.36, dist.y * 0.27 - 0.08, 0.17 - broad * broad * 0.09), n, 0.05 + randomness.randf() * 0.02, colorful.darkened(randomness.randf() * 0.15), remote)
		cushion.call(false)
		_step_height(0.03, cushion.bind(true))
		cushions.append(_save("slope_flowers_%d" % (v + 1), null, Vector3.ZERO))
	_slope_type("9f_slope_flowers", "Cushion flowers", cushions, 0.9, S.SLOPE_CLINGING, 70.0, 0.75, 1.4)


func _slope_type(file: String, name_: String, scenes: Array[PackedScene], spacing: float, location: TerrainObjectType.Location, visibility: float, small: float, big: float) -> void:
	var t := TerrainObjectType.new()
	t.name = name_
	t.category = K.TREE if "kiefer" in file or "tree" in file else (K.BUSH if "bush" in file else K.PLANT)
	t.kind = TerrainObjectType.Kind.SINGLE
	t.scenes = scenes
	t.spacing = spacing
	t.location = location
	t.view_distance = visibility
	t.auto_collision = false # Trees bring their own shape, plants do not stop anyone.
	t.scale_min = small
	t.scale_max = big
	ResourceSaver.save(t, TYPES + file + ".tres")


## Saves a tree with a capsule on the trunk, from where it leaves the rock up to the crown.
func _save_slope(name_: String, stem: Array[Vector3]) -> PackedScene:
	var way := stem[-1] - stem[1]
	var shape := CapsuleShape3D.new()
	shape.radius = 0.2
	shape.height = way.length()
	var scene := _save(name_, shape, (stem[-1] + stem[1]) * 0.5)
	var k := scene.instantiate()
	(k.get_node("Shape") as Node3D).quaternion = Quaternion(Vector3.UP, way.normalized())
	var create_new := PackedScene.new()
	create_new.pack(k)
	k.free()
	create_new.take_over_path(TARGET + name_ + ".tscn")
	ResourceSaver.save(create_new, TARGET + name_ + ".tscn")
	return load(TARGET + name_ + ".tscn")


## A bent tube along the points that gets thinner.
func _tube(points: Array[Vector3], thick: float, thin: float, color: Color, parts := 6) -> void:
	var rings := []
	for i in points.size():
		var d := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var u := d.cross(Vector3.RIGHT if absf(d.x) < 0.8 else Vector3.UP).normalized()
		var v := u.cross(d)
		var r := lerpf(thick, thin, i / float(points.size() - 1))
		var ring := []
		for k in parts:
			var outside := u * cos(k * TAU / parts) + v * sin(k * TAU / parts)
			ring.append([points[i] + outside * r, outside])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in parts:
			var a: Array = rings[i][k]
			var b: Array = rings[i][(k + 1) % parts]
			var c: Array = rings[i + 1][(k + 1) % parts]
			var d: Array = rings[i + 1][k]
			_patch_area(a[0], c[0], d[0], [a[1], c[1], d[1]], [color, color, color])
			_patch_area(a[0], b[0], c[0], [a[1], b[1], c[1]], [color, color, color])


## Roots that hold on to the rock.
func _tree_roots(thick: float, seed_value: int) -> void:
	for i in 4:
		var w := i * TAU / 4.0 + 0.4 + seed_value * 0.7
		var broad := 0.42 + 0.1 * ((i + seed_value) % 3)
		var way: Array[Vector3] = []
		way.assign([Vector3(0, 0.02, 0.12), Vector3(cos(w) * broad * 0.5, sin(w) * broad * 0.5, 0.05), Vector3(cos(w) * broad, sin(w) * broad, -0.1)])
		_tube(way, thick * 0.55, thick * 0.12, WOOD.darkened(0.1), 5)


## A remote frond that hangs outwards first and then down, visible from both sides.
func _slope_frond(angle: float, length_m: float, onto: float, color: Color, parts := 6) -> void:
	var outside := Vector3(sin(angle), 0, cos(angle) * 0.8 + 0.15).normalized()
	var crosswise := outside.cross(Vector3.UP).normalized()
	var center := func(t: float) -> Vector3: return outside * length_m * t + Vector3.UP * length_m * (onto * t - 1.25 * t * t)
	for i in parts:
		var t := 0.06 + i * 0.9 / parts
		var a: Vector3 = center.call(t)
		var b: Vector3 = center.call(t + 0.94 / parts + 0.033)
		var wide := length_m * 0.25 * (1.0 - t * 0.8)
		var n := crosswise.cross((b - a).normalized())
		n *= signf(n.y) if absf(n.y) > 0.01 else 1.0
		for s: float in [-1.0, 1.0]:
			var corners := [a, b + crosswise * s * wide, b]
			var tones := [color.darkened(0.25), color.lightened(0.12), color]
			_patch_area(corners[0], corners[1], corners[2], [n, n, n], tones)
			_patch_area(corners[0], corners[2], corners[1], [n, n, n], [tones[0], tones[2], tones[1]])


## Vines growing down the wall. The origin lies in the upper third.
func _ivy(seed_value: int, vines: int, wide: float, long: float) -> PackedScene:
	# Randomness pulls the vines sideways. Measure first, then build centered.
	_begin()
	_vines(seed_value, vines, wide, long, 0.0, false)
	var center := _st.commit().get_aabb().get_center().x
	_begin()
	_vines(seed_value, vines, wide, long, -center, false)
	_step_height(0.04, _vines.bind(seed_value, vines, wide, long, -center, true))
	return _save("ivy_%d" % seed_value, null, Vector3.ZERO)


## "remote" keeps only every third pair of leaves and makes it larger.
func _vines(seed_value: int, vines: int, wide: float, long: float, offset: float, remote: bool) -> void:
	var randomness := RandomNumberGenerator.new()
	randomness.seed = 50 + seed_value
	var green := Color(0.20, 0.44, 0.19)
	for r in vines:
		var x := lerpf(-wide, wide, (r + 0.5) / vines) * 0.75
		var meter := long * randomness.randf_range(0.6, 1.0) * (1.0 - 0.35 * absf(x) / wide)
		var pos := Vector3(x + offset, long * 0.3 - absf(x) * 0.3, 0.03)
		var way: Array[Vector3] = [pos]
		for i in 5: # A tuft of leaves hides the start of the stem.
			_leaf(pos + Vector3(0, -0.05, 0.06), Vector3(lerpf(-1.0, 1.0, i / 4.0), 0.6, 0), Vector3(0, 0.4, 1.0).normalized(), 0.2, green.lightened(0.05 * i))
		var direction := x * 0.25
		var steps := ceili(meter / 0.11)
		for i in steps:
			direction = clampf(direction + randomness.randf_range(-0.35, 0.35), -0.8, 0.8)
			pos += Vector3(direction * 0.09, -0.105, 0)
			if i % (8 if remote else 4) == 3 or i == steps - 1:
				way.append(pos)
			var small := 1.0 - 0.45 * i / steps
			for side: float in [-1.0, 1.0]:
				var toward := Vector3(side * randomness.randf_range(0.5, 1.2), -randomness.randf_range(0.3, 1.0), 0).normalized()
				var n := Vector3(side * 0.25 + randomness.randf_range(-0.25, 0.25), randomness.randf_range(0.0, 0.5), 1.0).normalized()
				var foot := pos + Vector3(side * 0.02, randomness.randf_range(-0.04, 0.04), randomness.randf_range(0.03, 0.13))
				var big := randomness.randf_range(0.17, 0.25) * small
				var color := green.lightened(randomness.randf() * 0.22).lerp(Color(0.5, 0.62, 0.25), randomness.randf() * 0.25)
				if not remote:
					_leaf(foot, toward, n, big, color)
				elif (steps - 1 - i) % 3 == 0: # The last pair stays, otherwise the vine gets shorter.
					_leaf(foot, toward, n, big * 1.6, color)
		_tube(way, 0.022, 0.01, WOOD.darkened(0.2), 3)


## A pointed leaf with a center fold. "n" points to the viewer.
func _leaf(foot: Vector3, toward: Vector3, n: Vector3, big: float, color: Color) -> void:
	toward = (toward - n * toward.dot(n)).normalized()
	var crosswise := toward.cross(n)
	var tip := foot + toward * big
	var belly := foot + toward * big * 0.35 + n * big * 0.12
	var dark := color.darkened(0.18)
	_patch_area(foot, belly - crosswise * big * 0.45, tip, [n, n, n], [dark, color, color])
	_patch_area(foot, tip, belly + crosswise * big * 0.45, [n, n, n], [dark, color, color])


## Small flower with five petals, facing flat in direction "n".
func _rosette(center: Vector3, n: Vector3, big: float, color: Color, remote := false) -> void:
	var u := n.cross(Vector3.RIGHT).normalized()
	if remote:
		_leaf(center - u * big, u, n, big * 2.0, color.lerp(Color(0.98, 0.80, 0.25), 0.1))
		return
	for i in 5:
		var w := i * TAU / 5.0
		_leaf(center, u.rotated(n, w), n, big, color)
	var yellow := Color(0.98, 0.80, 0.25)
	var v := u.cross(n)
	var high := center + n * big * 0.25
	_patch_area(high - v * big * 0.25 - u * big * 0.15, high + u * big * 0.3, high + v * big * 0.25 - u * big * 0.15, [n, n, n], [yellow, yellow, yellow])

#endregion

func _build_foliage() -> void:
	var green := Color(0.45, 0.70, 0.29)
	_begin()
	for i in 6:
		_blade(i * TAU / 6.0 + 0.3 * (i % 2), 0.05, 0.17 + 0.05 * (i % 3), 0.012, 0.05, green)
	var grass := _save("foliage_grass", null, Vector3.ZERO)
	_foliage("1_short_grass", "Short grass", [grass], 7.0, 0.5, 40.0)

	var wild: Array[PackedScene] = []
	for v in 3:
		_begin()
		_flower(Vector3.ZERO, 0.34 + v * 0.05, [Color(0.93, 0.32, 0.30), Color(0.99, 0.80, 0.25), Color(0.45, 0.50, 0.95)][v])
		for i in 3:
			_blade(i * TAU / 3.0 + v, 0.03, 0.2, 0.012, 0.06, green)
		wild.append(_save("foliage_wildflower_%d" % (v + 1), null, Vector3.ZERO))
	_foliage("2_wildflowers", "Wildflowers", wild, 3.0, 0.45, 55.0)

	_begin()
	_flower(Vector3.ZERO, 0.15, Color(0.98, 0.98, 0.95))
	_flower(Vector3(0.13, 0, 0.05), 0.12, Color(0.98, 0.98, 0.95))
	_foliage("3_daisies", "Daisies", [_save("foliage_daisies", null, Vector3.ZERO)], 2.5, 0.25, 40.0)

	_begin()
	for i in 7:
		_frond(i * TAU / 7.0 + 0.2 * (i % 2), 0.55 + 0.08 * (i % 3), Color(0.33, 0.58, 0.22))
	_foliage("4_fern", "Remote", [_save("foliage_fern", null, Vector3.ZERO)], 0.9, 0.3, 60.0)

	_begin()
	for i in 6:
		_blade(i * TAU / 6.0, 0.08, 0.7 + 0.25 * (i % 3), 0.03, 0.1, Color(0.18, 0.45, 0.30))
	_foliage("5_seagrass", "Seagrass", [_save("foliage_seagrass", null, Vector3.ZERO)], 1.5, 0.9, 40.0, true)


## Ready-made models for the grass brush. Each one is a whole tuft.
func _build_grass() -> void:
	var green := Color(0.40, 0.62, 0.26)
	var straw := Color(0.80, 0.67, 0.38)
	var randomness := RandomNumberGenerator.new()
	randomness.seed = 4

	var tussock: Array[PackedScene] = []
	for v in 2:
		_begin()
		for i in 18:
			_grass_leaf(i * 2.4 + v, randomness.randf_range(0.0, 0.13), randomness.randf_range(0.26, 0.48), 0.024, randomness.randf_range(0.08, 0.30), green.lerp(Color(0.52, 0.66, 0.28), randomness.randf()))
		tussock.append(_save("grass_tussock_%d" % (v + 1), null, Vector3.ZERO))
	_grass("1_tussock_grass", "Tussock grass", tussock, 7.0, 0.45)

	var meadow: Array[PackedScene] = []
	for v in 2:
		_begin()
		for i in 12:
			_grass_leaf(i * 2.4 + v, randomness.randf_range(0.0, 0.15), randomness.randf_range(0.22, 0.42), 0.020, randomness.randf_range(0.06, 0.22), green.lightened(0.12 * randomness.randf()))
		for i in 5:
			_panicle(i * TAU / 5.0 + v, 0.09, randomness.randf_range(0.48, 0.68), 0.09, 0.020, Color(0.52, 0.64, 0.30), Color(0.80, 0.69, 0.48), 0.19)
		meadow.append(_save("grass_meadow_%d" % (v + 1), null, Vector3.ZERO))
	_grass("2_meadow_grass", "Meadow grass", meadow, 6.0, 0.5)

	var wheat: Array[PackedScene] = []
	for v in 2:
		_begin()
		for i in 8:
			_panicle(i * 2.4 + v, 0.02 + i * 0.022, randomness.randf_range(0.78, 0.96), 0.08, 0.024, straw, Color(0.94, 0.77, 0.38), 0.17)
		for i in 6:
			_grass_leaf(i * TAU / 6.0 + v, 0.08, randomness.randf_range(0.35, 0.6), 0.018, 0.2, straw.lerp(green, 0.2))
		wheat.append(_save("grass_wheat_%d" % (v + 1), null, Vector3.ZERO))
	_grass("3_wheat", "Wheat", wheat, 7.0, 0.4)

	var reeds: Array[PackedScene] = []
	for v in 2:
		_begin()
		for i in 13:
			_grass_leaf(i * 2.4 + v, randomness.randf_range(0.02, 0.22), randomness.randf_range(1.0, 1.7), 0.034, randomness.randf_range(0.10, 0.55), Color(0.38, 0.58, 0.29).lerp(Color(0.60, 0.68, 0.38), randomness.randf()))
		for i in 3:
			_panicle(i * TAU / 3.0 + v * 0.7, 0.12, randomness.randf_range(1.45, 1.85), 0.06, 0.032, Color(0.52, 0.62, 0.32), Color(0.47, 0.30, 0.17), 0.26, true)
		reeds.append(_save("grass_reeds_%d" % (v + 1), null, Vector3.ZERO))
	_grass("4_reeds", "Reeds", reeds, 3.0, 0.35)

	_begin()
	for i in 30:
		_grass_leaf(i * 2.4, randomness.randf_range(0.0, 0.16), randomness.randf_range(0.55, 1.0), 0.020, randomness.randf_range(0.30, 0.80), Color(0.52, 0.62, 0.36).lerp(straw, randomness.randf() * 0.5))
	for i in 6:
		_panicle(i * TAU / 6.0, 0.06, randomness.randf_range(1.3, 1.7), 0.26, 0.070, straw, Color(0.96, 0.91, 0.79), 0.55)
	_grass("5_pampas_grass", "Pampas grass", [_save("grass_pampas", null, Vector3.ZERO)], 1.0, 0.4)

	var dry: Array[PackedScene] = []
	for v in 2:
		_begin()
		for i in 16:
			_grass_leaf(i * 2.4 + v, randomness.randf_range(0.0, 0.13), randomness.randf_range(0.28, 0.55), 0.019, randomness.randf_range(0.08, 0.30), straw.lightened(0.08).lerp(Color(0.72, 0.60, 0.36), randomness.randf()))
		dry.append(_save("grass_dry_%d" % (v + 1), null, Vector3.ZERO))
	_grass("6_dry_grass", "Dry grass", dry, 7.0, 0.5)
	print("Grass done")


func _grass(file: String, name_: String, models: Array[PackedScene], density: float, wind: float) -> void:
	var g := TerrainGrassType.new()
	g.name = name_
	g.models = models
	g.density = density
	g.wind = wind
	DirAccess.make_dir_recursive_absolute(TerrainGrassType.BUNDLED_GRASS)
	ResourceSaver.save(g, "%s/%s.tres" % [TerrainGrassType.BUNDLED_GRASS, file])


## A blade that bends outwards and tapers to a point.
func _grass_leaf(angle: float, spacing: float, height: float, width: float, steepness: float, color: Color) -> void:
	var outside := Vector3(cos(angle), 0, sin(angle))
	var crosswise := outside.cross(Vector3.UP)
	var up := Vector3.UP
	var n := [up, up, up]
	var pos := func(t: float) -> Vector3: return outside * (spacing + steepness * t * t) + up * height * (t * 1.15 - t * t * 0.15 * (1.0 + steepness / height))
	var bottom := color.darkened(0.28)
	var center := color
	var a: Vector3 = pos.call(0.0)
	var b: Vector3 = pos.call(0.55)
	_patch_area(a - crosswise * width, b - crosswise * width * 0.75, a + crosswise * width, n, [bottom, center, bottom])
	_patch_area(a + crosswise * width, b - crosswise * width * 0.75, b + crosswise * width * 0.75, n, [bottom, center, center])
	_patch_area(b - crosswise * width * 0.75, pos.call(1.0), b + crosswise * width * 0.75, n, [center, color.lightened(0.18), center])


## A stem with an ear, cattail or plume at the tip, made of two crossed faces.
func _panicle(angle: float, spacing: float, height: float, steepness: float, thick: float, stalk: Color, color: Color, long: float, roller := false) -> void:
	var outside := Vector3(cos(angle), 0, sin(angle))
	var up := Vector3.UP
	var n := [up, up, up]
	var foot := outside * spacing
	var neck := foot + outside * steepness * 0.6 + up * (height - long)
	var tip := foot + outside * steepness + up * height
	for k in 2:
		var crosswise := outside.rotated(up, PI * 0.25 + k * PI * 0.5)
		_patch_area(foot - crosswise * 0.011, neck, foot + crosswise * 0.011, n, [stalk.darkened(0.25), stalk, stalk.darkened(0.25)])
		# Quickly thick at the bottom, pointed at the top. A cattail is equally thick almost everywhere.
		var b := neck.lerp(tip, 0.12 if roller else 0.28)
		var c := neck.lerp(tip, 0.88 if roller else 0.62)
		var top := thick * (1.0 if roller else 0.72)
		_patch_area(neck, b - crosswise * thick, b + crosswise * thick, n, [color.darkened(0.2), color.darkened(0.08), color.darkened(0.08)])
		_patch_area(b - crosswise * thick, c - crosswise * top, b + crosswise * thick, n, [color.darkened(0.08), color, color.darkened(0.08)])
		_patch_area(b + crosswise * thick, c - crosswise * top, c + crosswise * top, n, [color.darkened(0.08), color, color])
		_patch_area(c - crosswise * top, tip, c + crosswise * top, n, [color, color.lightened(0.15), color])


func _foliage(file: String, name_: String, models: Array[PackedScene], density: float, wind: float, visibility: float, under_water := false) -> void:
	var f := TerrainFoliageType.new()
	f.name = name_
	f.models = models
	f.density = density
	f.wind = wind
	f.view_distance = visibility
	if under_water:
		f.where = TerrainFoliageType.Where.UNDER_WATER
	ResourceSaver.save(f, "res://addons/terrain_editor/foliage/%s.tres" % file)


## A tapering blade that leans outwards.
func _blade(angle: float, spacing: float, height: float, width: float, steepness: float, color: Color) -> void:
	var outside := Vector3(cos(angle), 0, sin(angle))
	var crosswise := outside.cross(Vector3.UP) * width
	var foot := outside * spacing
	var up := Vector3.UP
	_patch_area(foot - crosswise, foot + outside * steepness + up * height, foot + crosswise, [up, up, up], [color.darkened(0.35), color.lightened(0.12), color.darkened(0.35)])


func _frond(angle: float, length_m: float, color: Color) -> void:
	var outside := Vector3(cos(angle), 0, sin(angle))
	var crosswise := outside.cross(Vector3.UP)
	var up := Vector3.UP
	var center := func(t: float) -> Vector3: return outside * length_m * t + up * length_m * (t * 1.1 - t * t * 0.75)
	for i in 5:
		var t := 0.12 + i * 0.17
		var a: Vector3 = center.call(t)
		var b: Vector3 = center.call(t + 0.2)
		var w := length_m * 0.26 * (1.0 - t * 0.8)
		for s: float in [-1.0, 1.0]:
			_patch_area(a, b + crosswise * s * w, b, [up, up, up], [color.darkened(0.25), color.lightened(0.12), color])


func _flower(foot: Vector3, height: float, color: Color) -> void:
	var green := Color(0.30, 0.52, 0.20)
	var head := foot + Vector3(foot.x * 0.25, height, foot.z * 0.25)
	for q: Vector3 in [Vector3(0.012, 0, 0), Vector3(0, 0, 0.012)]:
		for s: float in [1.0, -1.0]:
			_patch_area(foot - q * s, head, foot + q * s, [Vector3.UP, Vector3.UP, Vector3.UP], [green, green, green])
	for i in 5:
		var w := i * TAU / 5.0
		var outside := Vector3(cos(w), 0.25, sin(w)) * 0.11
		var crosswise := Vector3(-sin(w), 0, cos(w)) * 0.055
		for s: float in [1.0, -1.0]:
			_patch_area(head, head + outside - crosswise * s, head + outside + crosswise * s, [Vector3.UP, Vector3.UP, Vector3.UP], [color.darkened(0.15), color, color])
	var yellow := Color(0.98, 0.80, 0.25)
	for i in 5:
		var a := Vector3(cos(i * TAU / 5.0), 0.3, sin(i * TAU / 5.0)) * 0.034
		var b := Vector3(cos((i + 1) * TAU / 5.0), 0.3, sin((i + 1) * TAU / 5.0)) * 0.034
		_patch_area(head + a, head + b, head + Vector3.UP * 0.03, [Vector3.UP, Vector3.UP, Vector3.UP], [yellow, yellow, yellow])


## Stem and flower as one face each, visible from both sides.
func _flower_remote(foot: Vector3, height: float, color: Color) -> void:
	var green := Color(0.30, 0.52, 0.20)
	var head := foot + Vector3(foot.x * 0.25, height, foot.z * 0.25)
	var up := [Vector3.UP, Vector3.UP, Vector3.UP]
	var colorful := color.darkened(0.05)
	for s: float in [1.0, -1.0]:
		var q := Vector3(0.010, 0, 0.007) * s
		_patch_area(foot - q, head, foot + q, up, [green, green, green])
		var corner := func(k: int) -> Vector3: return head + Vector3(cos(k * TAU / 5.0 * s), 0.25, sin(k * TAU / 5.0 * s)) * 0.115 # Same area as the five petals.
		for k: int in [1, 2, 3]:
			_patch_area(corner.call(0), corner.call(k), corner.call(k + 1), up, [colorful, colorful, colorful])


func _stone(center: Vector3, radius: float, seed_value: int) -> void:
	_ball(center, radius, Color(0.62, 0.59, 0.54), seed_value)


func _cone(bottom: float, radius: float, height: float, color: Color, seed_value: int) -> void:
	var parts := 12
	for i in parts:
		var edge := func(k: int) -> Vector3:
			var w := (k + seed_value * 0.37) * TAU / parts
			var r := radius * (1.0 if k % 2 == 0 else 0.8)
			return Vector3(cos(w) * r, bottom - (0.1 if k % 2 == 0 else 0.0), sin(w) * r)
		var a: Vector3 = edge.call(i)
		var b: Vector3 = edge.call((i + 1) % parts)
		var s := Vector3.UP * (bottom + height)
		var na := Vector3(a.x, radius * 0.6, a.z)
		var nb := Vector3(b.x, radius * 0.6, b.z)
		_patch_area(a, b, s, [na, nb, na + nb], [color.darkened(0.18), color.darkened(0.18), color.lightened(0.10)])
		var m := Vector3.UP * (bottom + 0.15)
		var u := Vector3.DOWN
		var dark := color.darkened(0.45)
		_patch_area(a, m, b, [u, u, u], [dark, dark, dark])


## Two meters of hedge along X. The noise repeats so that pieces connect seamlessly.
func _hedge_body(color: Color) -> void:
	_noise.seed = 21
	var profile: Array[Vector2] = []
	for i in 17:
		var w := lerpf(-0.12, PI + 0.12, i / 16.0)
		# Rounded rectangle as a superellipse.
		var c := cos(w)
		var s := sin(w)
		var r := pow(pow(absf(c), 5.0) + pow(absf(s), 5.0), -0.2)
		profile.append(Vector2(c * r * 0.43, maxf(s * r, 0.0) * 1.16 + 0.0))
	var lengthwise := 20
	var p := func(i: int, k: int) -> Array:
		var x := -1.0 + 2.0 * i / lengthwise
		var q := profile[k]
		var w := x * PI
		var n := _noise.get_noise_3d(cos(w) * 1.5 + q.x * 1.5, sin(w) * 1.5, q.y * 4.0 + q.x * 3.0) * 1.3
		var outside := Vector3(0, q.y - 0.55, q.x * 1.5).normalized()
		var pos := Vector3(x, q.y, q.x) + outside * n * (0.15 if q.y > 0.05 else 0.04)
		var bright := color.darkened(clampf(0.42 - q.y * 0.42, 0.0, 0.45)).lightened(clampf(n * 0.22, 0.0, 0.12)).darkened(clampf(-n * 0.6, 0.0, 0.25))
		return [pos, outside, bright]
	for i in lengthwise:
		for k in profile.size() - 1:
			var a: Array = p.call(i, k)
			var b: Array = p.call(i + 1, k)
			var c: Array = p.call(i + 1, k + 1)
			var d: Array = p.call(i, k + 1)
			_patch_area(a[0], c[0], b[0], [a[1], c[1], b[1]], [a[2], c[2], b[2]])
			_patch_area(a[0], d[0], c[0], [a[1], d[1], c[1]], [a[2], d[2], c[2]])
	for end_point: int in [0, lengthwise]:
		var n := Vector3.LEFT if end_point == 0 else Vector3.RIGHT
		var m := Vector3(n.x, 0.5, 0)
		var f := color.darkened(0.2)
		for k in profile.size() - 1:
			var a: Array = p.call(end_point, k)
			var b: Array = p.call(end_point, k + 1)
			if end_point == 0:
				_patch_area(m, b[0], a[0], [n, n, n], [f, b[2], a[2]])
			else:
				_patch_area(m, a[0], b[0], [n, n, n], [f, a[2], b[2]])
