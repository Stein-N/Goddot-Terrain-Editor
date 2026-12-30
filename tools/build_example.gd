extends SceneTree
## Paints the example map with the same brushes the editor uses.
## Usage: godot --headless --path . --script res://tools/build_example.gd

const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const W := Brush.Tool
const B := TerrainData.Ground

var d := TerrainData.create_new(128)


func _init() -> void:
	seed(4)
	# Forest hills at the edge, the valley stays flat.
	for i in 70:
		var w := randf() * TAU
		var pos := Vector2(cos(w) * randf_range(52, 66), sin(w) * randf_range(52, 66))
		_dab(_create_new(W.RAISE, randf_range(16, 26)), [pos, pos])
	for i in 4:
		_dab(_create_new(W.SMOOTH, 40), [Vector2(-50, -50), Vector2(0, -50), Vector2(50, -50), Vector2(50, 0), Vector2(50, 50), Vector2(0, 50), Vector2(-50, 50), Vector2(-50, 0)])

	# Two-level high plateau in the northwest.
	var p := _create_new(W.PLATEAU, 16)
	p.angular = true
	_dab(p, [Vector2(-34, -30), Vector2(-26, -30), Vector2(-18, -30), Vector2(-18, -24)])
	p.radius = 5
	_dab(p, [Vector2(-34, -32), Vector2(-28, -32)])

	# Village square, main road, dirt track up to the high plateau.
	p = _create_new(W.FLATTEN, 26)
	_dab(p, [Vector2(4, -6)])
	_road([Vector2(4, -6), Vector2(20, -7), Vector2(36, -2), Vector2(62, -4)], B.PAVING, 3.0)
	_road([Vector2(-1, 22), Vector2(-20, 18), Vector2(-27, 4), Vector2(-26, -14), Vector2(-24, -24)], B.DIRT, 2.5)
	_road([Vector2(-24, -24), Vector2(-22, -31), Vector2(-28, -32)], B.DIRT, 2.0)
	_road([Vector2(4, 62), Vector2(5, 40), Vector2(-2, 24), Vector2(3, 8), Vector2(4, -6), Vector2(4, -62)], B.ASPHALT, 4.0)
	# Cliff in the northeast, from which the stream drops as a waterfall.
	p = _create_new(W.PLATEAU, 15)
	p.step_height = 4.0
	_dab(p, [Vector2(27, -38), Vector2(34, -36)])

	# Lake in the southeast, a stream from the hills and a jetty for the paved road.
	p = _create_new(W.LAKE, 15)
	_dab(p, [Vector2(28, 24), Vector2(33, 27), Vector2(29, 30)])
	p = _create_new(W.RIVER, 4.5)
	p.depth = 1.0
	p.begin(d, Vector2(29, -37))
	p.line(_round_shape([Vector2(29, -37), Vector2(33, -28), Vector2(35, -20), Vector2(30, -10), Vector2(29, 4), Vector2(33, 13), Vector2(31, 24)]))
	p.finish()
	_row("6_jetty", [Vector2(24.5, -5.7), Vector2(34.5, -2.6)], 1.0)

	p = _create_new(W.GROUND, 13)
	p.ground = B.PAVING
	p.angular = true
	_dab(p, [Vector2(15, -16)])

	# Edge of the forest.
	p = _create_new(W.GROUND, 14)
	p.ground = B.FOREST_FLOOR
	for i in 48:
		var w := i * TAU / 48.0
		var pos := Vector2(cos(w), sin(w)) * 56.0
		if absf(pos.x - 4) > 9 and not (pos.x > 0 and absf(pos.y + 4) < 9):
			_dab(p, [pos])
	_ring("4_conifer", 54.0, 2.9, 4)
	_ring("3_broadleaf_tree", 46.5, 4.2, 1)

	# Hedges around the square, fences along the path, tree-lined avenue on the main road.
	_row("1_hedge", [Vector2(8, -24), Vector2(23, -24)])
	_row("1_hedge", [Vector2(23.3, -24.3), Vector2(23.3, -10)])
	_row("2_fence", [Vector2(-3, 19), Vector2(-19, 15.4), Vector2(-24.3, 5)])
	_row("2_fence", [Vector2(-41, -22.5), Vector2(-29, -22.5)])
	_row("3_broadleaf_tree", [Vector2(10, 42), Vector2(4.5, 26), Vector2(8.5, 9)], 5.0)
	_dab(_create_new(W.ERASER, 20), [Vector2(31, 26), Vector2(35, 30)])
	_dab(_create_new(W.ERASER, 10), [Vector2(30, -37), Vector2(33, -30)])
	_row("5_bush", [Vector2(15, 20), Vector2(19, 36)], 1.8)
	_row("3_broadleaf_tree", [Vector2(-37, -28)])

	# Walls: curved stone wall along the path, brick wall at the square, city wall in front of the forest.
	_wall("2a_stone_wall", _round_shape([Vector2(-31, 12), Vector2(-34, 5), Vector2(-31, -3), Vector2(-33, -11)]))
	_wall("2b_brick_wall", PackedVector2Array([Vector2(8.2, -10), Vector2(8.2, -22.5)]))
	_wall("2c_city_wall", _round_shape([Vector2(-38, 15), Vector2(-36, 23), Vector2(-30, 29), Vector2(-21, 31)]))

	# Tall grass.
	p = _create_new(W.GRASS, 9)
	_dab(p, [Vector2(-12, 32), Vector2(-16, 34), Vector2(-20, 31), Vector2(-24, 34)])
	_dab(p, [Vector2(14, 6), Vector2(19, 7), Vector2(21, 11)])
	p.radius = 3.5
	_dab(p, [Vector2(-16, -34), Vector2(-15, -29)])

	# Flowers and stones on the meadows.
	p = _create_new(W.SCATTER, 26)
	p.strength = 0.45
	p.scatter_types = [load("res://addons/terrain_editor/objects/7_flowers.tres"), load("res://addons/terrain_editor/objects/8_stones.tres")] as Array[TerrainObjectType]
	_dab(p, [Vector2(-14, 12), Vector2(-20, -10), Vector2(18, -30), Vector2(44, -14), Vector2(18, 14), Vector2(12, 34), Vector2(-14, 40)])

	# Dense growth: wildflowers on the meadow, remote under the trees, short grass by the stream.
	_foliage([2, 1], 20, 0.55, [Vector2(-10, 14), Vector2(-20, 14), Vector2(-14, 24)])
	_foliage([1, 3], 16, 0.6, [Vector2(12, 0), Vector2(16, 12), Vector2(12, 22)])
	_foliage([3], 14, 0.6, [Vector2(-12, -14), Vector2(0, -34)])
	for i in 14:
		var w := deg_to_rad(110.0 + i * 10.0)
		_foliage([4], 9, 0.7, [Vector2(cos(w), sin(w)) * 49.0])

	d.scene = "res://example/example.tscn"
	ResourceSaver.save(d, "res://example/example_map.res", ResourceSaver.FLAG_COMPRESS)
	d.take_over_path("res://example/example_map.res")
	_build_scene("example", Vector3(3, 0.5, 6))
	_build_coast()
	print("Examples done")
	quit()


## Second map: sea with a beach, a bay with a steep shore and a river that flows into the sea.
func _build_coast() -> void:
	d = TerrainData.create_new(128)
	seed(8)
	for i in 26:
		var pos := Vector2(randf_range(-60, 60), randf_range(-62, -34))
		_dab(_create_new(W.RAISE, randf_range(14, 24)), [pos, pos])
	for i in 3:
		_dab(_create_new(W.SMOOTH, 40), [Vector2(-50, -46), Vector2(0, -46), Vector2(50, -46)])
	var p := _create_new(W.SEA, 60)
	p.depth_mode = Brush.Depth.NATURAL
	p.depth = 14.0
	p.variation_amount = 0.3
	_dab(p, [Vector2(-64, 42), Vector2(-30, 46), Vector2(0, 52), Vector2(30, 47), Vector2(64, 38), Vector2(64, 64), Vector2(0, 64), Vector2(-64, 64)])
	p = _create_new(W.RIVER, 7)
	p.depth_mode = Brush.Depth.FROM_TO
	p.depth_from = 1.0
	p.depth_to = 2.0
	p.begin(d, Vector2(20, -50))
	p.line(_round_shape([Vector2(20, -50), Vector2(14, -30), Vector2(24, -12), Vector2(18, 4), Vector2(20, 28)]))
	p.finish()
	_road([Vector2(-62, -10), Vector2(-30, -6), Vector2(0, -8), Vector2(62, -12)], B.DIRT, 3.0)
	_row("6_jetty", [Vector2(14, -9), Vector2(28, -9.6)], 1.0)
	_row("6_jetty", [Vector2(-22, 15), Vector2(-22, 30)], 1.0)
	_row("3_broadleaf_tree", [Vector2(-58, -24), Vector2(-20, -28), Vector2(8, -24)], 4.0, 2)
	_row("4_conifer", [Vector2(30, -30), Vector2(60, -26)], 3.0, 3)
	_foliage([1, 2], 24, 0.6, [Vector2(-50, 2), Vector2(-30, 2), Vector2(-8, 0)])
	_foliage([1, 3], 20, 0.6, [Vector2(38, -2), Vector2(54, -2)])
	_foliage([5], 30, 0.7, [Vector2(-50, 32), Vector2(-10, 36), Vector2(40, 32)])
	p = _create_new(W.SCATTER, 24)
	p.strength = 0.4
	p.scatter_types = [load("res://addons/terrain_editor/objects/8_stones.tres")] as Array[TerrainObjectType]
	_dab(p, [Vector2(-40, 8), Vector2(0, 10), Vector2(44, 6)])
	d.scene = "res://example/coast.tscn"
	ResourceSaver.save(d, "res://example/coast_map.res", ResourceSaver.FLAG_COMPRESS)
	d.take_over_path("res://example/coast_map.res")
	_build_scene("coast", Vector3(-10, 0.5, 4))


func _foliage(number_ids: Array[int], diameter: float, density: float, positions: Array[Vector2]) -> void:
	const NAMES := ["", "1_short_grass", "2_wildflowers", "3_daisies", "4_fern", "5_seagrass"]
	var p := _create_new(W.FOLIAGE, diameter)
	p.strength = density
	for index in number_ids:
		p.foliage_types.append(load("res://addons/terrain_editor/foliage/%s.tres" % NAMES[index]))
	_dab(p, positions)


func _create_new(w: Brush.Tool, diameter: float) -> Brush:
	var p := Brush.new()
	p.active_tool = w
	p.radius = diameter * 0.5
	p.strength = 1.0
	return p


func _dab(p: Brush, positions: Array[Vector2]) -> void:
	p.begin(d, positions[0])
	p.dab(positions[0], 0.1)
	for i in range(1, positions.size()):
		for k in 4:
			p.dab(positions[i - 1].lerp(positions[i], (k + 1) / 4.0), 0.025)
	p.finish()


func _road(path: Array[Vector2], ground: int, width: float) -> void:
	var p := _create_new(W.ROAD, width)
	p.ground = ground
	p.begin(d, path[0])
	p.line(_round_shape(path))
	p.finish()


func _row(type: String, path: Array[Vector2], spacing := 2.0, rows := 1) -> void:
	var p := _create_new(W.ROW, 1)
	p.type = load("res://addons/terrain_editor/objects/%s.tres" % type)
	p.spacing = spacing
	p.rows = rows
	p.begin(d, path[0])
	p.line(PackedVector2Array(path))
	p.finish()


func _wall(type: String, path: PackedVector2Array) -> void:
	var p := _create_new(W.ROW, 1)
	p.type = load("res://addons/terrain_editor/objects/%s.tres" % type)
	p.spacing = 1.0
	p.begin(d, path[0])
	p.line(path)
	p.finish()


## Ring of trees with gaps where roads leave the map.
func _ring(type: String, radius: float, spacing: float, rows: int) -> void:
	for part: Array in [[8.0, 78.0], [98.0, 262.0], [280.0, 350.0]]:
		var path: Array[Vector2] = []
		var w: float = part[0]
		while w <= part[1]:
			path.append(Vector2.from_angle(deg_to_rad(w)) * radius)
			w += 4.0
		_row(type, path, spacing, rows)


func _round_shape(path: Array[Vector2]) -> PackedVector2Array:
	var k := Curve2D.new()
	for i in path.size():
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]) / 6.0
		k.add_point(path[i], -tangent, tangent)
	return k.get_baked_points()


func _build_scene(file: String, start: Vector3, more := Callable()) -> void:
	var root_node := Node3D.new()
	root_node.name = file.capitalize()
	root_node.set_script(load("res://example/example.gd"))
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	_slopes(root_node, sun)
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.30, 0.55, 0.88)
	sky.sky_horizon_color = Color(0.74, 0.86, 0.94)
	sky.ground_horizon_color = Color(0.74, 0.86, 0.94)
	sky.ground_bottom_color = Color(0.60, 0.74, 0.84)
	var surroundings := Environment.new()
	surroundings.background_mode = Environment.BG_SKY
	surroundings.sky = Sky.new()
	surroundings.sky.sky_material = sky
	surroundings.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	surroundings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.name = "Surroundings"
	world.environment = surroundings
	_slopes(root_node, world)

	var t := TerrainWorld.new()
	t.name = "TerrainWorld"
	t.data = d
	_slopes(root_node, t)

	var s := CharacterBody3D.new()
	s.name = "Player"
	s.set_script(load("res://example/player.gd"))
	s.position = start
	s.floor_max_angle = deg_to_rad(45)
	s.floor_snap_length = 0.4
	s.add_to_group(&"player", true)
	_slopes(root_node, s)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.3
	shape.shape.height = 1.6
	shape.position.y = 0.8
	_slopes(s, shape)
	var character := Node3D.new()
	character.name = "Character"
	_slopes(s, character)
	_part(character, "Body", CapsuleMesh.new(), Vector3(0, 0.65, 0), Vector3(0.6, 0.65, 0.6), Color(0.85, 0.22, 0.20))
	_part(character, "Head", SphereMesh.new(), Vector3(0, 1.42, 0), Vector3(0.46, 0.46, 0.46), Color(0.95, 0.78, 0.62))
	_part(character, "Muetze", CylinderMesh.new(), Vector3(0, 1.6, -0.06), Vector3(0.46, 0.07, 0.6), Color(0.85, 0.22, 0.20))
	var arm := SpringArm3D.new()
	arm.name = "Arm"
	arm.position.y = 1.4
	arm.rotation_degrees.x = -28
	arm.spring_length = 7.0
	_slopes(s, arm)
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 60
	_slopes(arm, camera)
	t.player = s
	if more:
		more.call(root_node, t)
	var plane := CanvasLayer.new()
	plane.name = "Surface"
	_slopes(root_node, plane)
	var help := _text(plane, "Help", "WASD move · Shift run · Space jump · H shader · Esc release mouse", 18, Control.PRESET_TOP_LEFT)
	help.position = Vector2(16, 12)
	var ground := _text(plane, "Ground", "Ground: Meadow", 18, Control.PRESET_TOP_LEFT)
	ground.position = Vector2(16, 40)
	var scene := PackedScene.new()
	scene.pack(root_node)
	ResourceSaver.save(scene, "res://example/%s.tscn" % file)
	root_node.free()


func _slopes(parents: Node, child: Node) -> void:
	parents.add_child(child)
	child.owner = parents if parents.owner == null else parents.owner


func _part(parents: Node, name_: String, mesh: PrimitiveMesh, pos: Vector3, mass: Vector3, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var m := MeshInstance3D.new()
	m.name = name_
	m.mesh = mesh
	m.position = pos
	m.scale = mass
	_slopes(parents, m)


func _text(parents: Node, name_: String, text: String, size: int, pose: Control.LayoutPreset) -> Label:
	var l := Label.new()
	l.name = name_
	l.text = text
	l.set_anchors_preset(pose)
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_constant_override(&"outline_size", 6)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.7))
	_slopes(parents, l)
	return l
