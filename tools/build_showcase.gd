extends "res://tools/build_example.gd"
## Builds example/schau.tscn: two connected maps in which every tool appears.
## Usage: godot --headless --path . --script res://tools/build_showcase.gd


func _init() -> void:
	_build_everything.call_deferred() # To apply decals, the map has to be in the tree.


func _build_everything() -> void:
	seed(21)
	d = TerrainData.create_new(192)
	_shape_terrain()
	_paint_water()
	_paint_ways()
	_set_plants_and_walls()
	_paint_growth()
	_paint_zones()
	_paint_tint()
	_stick_details()
	_save_map("showcase_map", d)
	var first_item := d
	d = TerrainData.create_new(192)
	_build_neighbors(first_item)
	_save_map("showcase_map_east", d)
	var second_item := d
	d = first_item
	var appearance := _build_appearance()
	_build_scene("showcase", Vector3(30, 0.6, 6), func(root_node: Node, t: TerrainWorld) -> void:
		t.appearance = appearance
		t.water_blocks = false # Swimming is allowed here.
		var flotsam := Node3D.new()
		flotsam.name = "Flotsam"
		flotsam.set_script(load("res://example/flotsam.gd"))
		flotsam.position = Vector3(-70, 11, -69)
		flotsam.same_present = PackedVector3Array([Vector3(-60, 6, -42), Vector3(-55, 1, -20), Vector3(-41, 1, 0), Vector3(-9, 1, 41)])
		_slopes(root_node, flotsam)
		var east := TerrainWorld.new()
		east.name = "TerrainWorldEast"
		east.data = second_item
		east.appearance = appearance
		east.water_blocks = false
		east.position.x = 192.0
		_slopes(root_node, east)
		var surroundings: Environment = root_node.get_node("Surroundings").environment
		surroundings.ssao_enabled = true
		surroundings.ssao_intensity = 1.6
		surroundings.fog_enabled = true
		surroundings.fog_density = 0.0004
		surroundings.fog_light_color = Color(0.74, 0.86, 0.94)
		surroundings.fog_sky_affect = 0.0)
	print("Showcase done")
	quit()


func _save_map(name_: String, map: TerrainData) -> void:
	map.scene = "res://example/showcase.tscn"
	ResourceSaver.save(map, "res://example/%s.res" % name_, ResourceSaver.FLAG_COMPRESS)
	map.take_over_path("res://example/%s.res" % name_)


func _stroke(w: Brush.Tool, diameter: float, positions: Array[Vector2], more := {}) -> void:
	var p := _create_new(w, diameter)
	for what: StringName in more:
		p.set(what, more[what])
	_dab(p, positions)


func _drag(w: Brush.Tool, width: float, path: PackedVector2Array, more := {}) -> void:
	var p := _create_new(w, width)
	for what: StringName in more:
		p.set(what, more[what])
	p.begin(d, path[0])
	p.line(path)
	p.finish()


func _arc(center: Vector2, radius: float, of: float, until: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 41:
		out.append(center + Vector2.from_angle(deg_to_rad(lerpf(of, until, i / 40.0))) * radius)
	return out


func _shape_terrain() -> void:
	# Raise and Smooth: hills in the northeast and west.
	for i in 34:
		var pos := Vector2(randf_range(56, 94), randf_range(-94, -52))
		_stroke(W.RAISE, randf_range(18, 30), [pos, pos])
	for i in 14:
		var pos := Vector2(randf_range(-96, -84), randf_range(-20, 40))
		_stroke(W.RAISE, randf_range(14, 22), [pos, pos])
	for i in 3:
		_stroke(W.SMOOTH, 40, [Vector2(60, -88), Vector2(90, -60), Vector2(66, -56), Vector2(-92, 0), Vector2(-90, 34)])
	# Two plateaus on top of each other in the northwest.
	_stroke(W.PLATEAU, 52, [Vector2(-62, -62)], { angular = true, step_height = 5.0 })
	_stroke(W.PLATEAU, 26, [Vector2(-72, -72)], { angular = true, step_height = 5.0 })
	# Lower: a hollow with remote.
	_stroke(W.LOWER, 18, [Vector2(70, 34), Vector2(70, 34), Vector2(72, 35)])
	_stroke(W.FLATTEN, 40, [Vector2(24, -18)])
	_drag(W.RAMP, 6, PackedVector2Array([Vector2(-20, -62), Vector2(-39, -62)]))


func _paint_water() -> void:
	_stroke(W.SEA, 60, [Vector2(-96, 90), Vector2(-50, 94), Vector2(0, 90), Vector2(50, 95), Vector2(96, 90)], { depth = 18.0, depth_mode = Brush.Depth.NATURAL, variation_amount = 0.3 })
	_stroke(W.LAKE, 22, [Vector2(-22, 28), Vector2(-14, 33), Vector2(-20, 36)], { depth = 5.0, depth_mode = Brush.Depth.FROM_TO, depth_from = 2.0, depth_to = 6.0 })
	_drag(W.RIVER, 5, _round_shape([Vector2(-70, -70), Vector2(-66, -52), Vector2(-60, -38), Vector2(-56, -22), Vector2(-46, -6), Vector2(-34, 8), Vector2(-24, 24)]), { depth = 1.5 })
	_drag(W.RIVER, 4.5, _round_shape([Vector2(-14, 36), Vector2(-4, 46), Vector2(2, 56), Vector2(4, 70)]), { depth = 1.2 })


func _paint_ways() -> void:
	# Dirt track from the village over the ramp onto the plateau.
	_road([Vector2(24, -18), Vector2(6, -34), Vector2(-8, -56), Vector2(-20, -62), Vector2(-40, -62), Vector2(-50, -70)], B.DIRT, 3.0)
	_road([Vector2(24, -18), Vector2(0, -12), Vector2(-24, -8), Vector2(-46, -6), Vector2(-68, -2), Vector2(-96, -4)], B.GRAVEL, 3.0)
	_road([Vector2(24, -18), Vector2(50, -14), Vector2(74, -8), Vector2(96, -10)], B.PAVING, 4.0)
	_road([Vector2(-44, 32), Vector2(-52, 40), Vector2(-52, 60)], B.SAND, 2.5)
	_road([Vector2(24, -96), Vector2(23, -60), Vector2(24, -18), Vector2(30, 10), Vector2(26, 34), Vector2(36, 54)], B.ASPHALT, 5.0)
	# Custom surface number 8: boardwalk to the lake.
	_road([Vector2(27, 20), Vector2(12, 22), Vector2(-4, 28)], 8, 2.5)
	_stroke(W.GROUND, 26, [Vector2(24, -18)], { angular = true, ground = B.PAVING })
	_drag(W.ROAD, 5, PackedVector2Array([Vector2(24, -31), Vector2(24, -5)]), { ground = B.ASPHALT, road_flatten = false })
	# Paint: every ground as a patch.
	for i in 9:
		if i > 0:
			_stroke(W.GROUND, 5, [Vector2(44 + (i - 1) % 4 * 6, 8 + (i - 1) / 4 * 6)], { angular = true, ground = i })
	_stroke(W.GROUND, 34, [Vector2(68, -74), Vector2(84, -66)], { ground = B.FOREST_FLOOR })


func _set_plants_and_walls() -> void:
	# City wall in an arc with an opening for the road, brick wall and hedges inside.
	_wall("2c_city_wall", _arc(Vector2(24, -18), 30, 186, 264))
	_wall("2c_city_wall", _arc(Vector2(24, -18), 30, 276, 344))
	_wall("2b_brick_wall", PackedVector2Array([Vector2(10.5, -31.5), Vector2(10.5, -23)]))
	_wall("2b_brick_wall", PackedVector2Array([Vector2(10.5, -31.5), Vector2(20.5, -31.5)]))
	_row("1_hedge", [Vector2(28, -31.5), Vector2(37.5, -31.5)])
	_row("1_hedge", [Vector2(38, -31), Vector2(38, -22)])
	# Hedge garden as a spiral: hedges follow every curve.
	var snail := PackedVector2Array()
	for i in 90:
		snail.append(Vector2(70, -30) + Vector2.from_angle(i * 0.14) * (2.5 + i * 0.085))
	var p := _create_new(W.ROW, 1)
	p.type = load("res://addons/terrain_editor/objects/1_hedge.tres")
	p.spacing = 2.0
	p.begin(d, snail[0])
	p.line(snail)
	p.finish()
	_wall("2a_stone_wall", _round_shape([Vector2(38, 4), Vector2(36, 14), Vector2(38, 24), Vector2(48, 28), Vector2(60, 24)]))
	_row("2_fence", [Vector2(-84, 0), Vector2(-56, 1)])
	_row("2_fence", [Vector2(-56, 1), Vector2(-52, 14), Vector2(-54, 28), Vector2(-66, 32), Vector2(-82, 30)])
	_row("6_jetty", [Vector2(-54, -5), Vector2(-38, -6.8)], 1.0)
	_row("6_jetty", [Vector2(36, 54), Vector2(37, 76)], 1.0)
	_row("6_jetty", [Vector2(-5, 28.5), Vector2(-12, 31)], 1.0)
	# Forest, avenue and orchard.
	_row("4_conifer", [Vector2(50, -90), Vector2(66, -72), Vector2(92, -62)], 3.4, 5)
	_row("3_broadleaf_tree", [Vector2(48, -76), Vector2(64, -58), Vector2(90, -48)], 4.5, 2)
	_row("3_broadleaf_tree", [Vector2(19, -92), Vector2(18.5, -56)], 6.0)
	_row("3_broadleaf_tree", [Vector2(28.5, -92), Vector2(29, -56)], 6.0)
	_row("4_conifer", [Vector2(-92, -20), Vector2(-90, 10), Vector2(-90, 40)], 3.4, 2)
	_row("3_broadleaf_tree", [Vector2(-2, 6), Vector2(14, 8)], 5.0, 2)
	_row("5_bush", [Vector2(-40, 20), Vector2(-38, 34), Vector2(-28, 44)], 1.8)
	_row("3_broadleaf_tree", [Vector2(-56, -56)])
	_row("3_broadleaf_tree", [Vector2(-44, -50)])


func _paint_growth() -> void:
	_stroke(W.GRASS, 13, [Vector2(-28, -26), Vector2(-20, -34), Vector2(-14, -28)])
	_stroke(W.GRASS, 11, [Vector2(-62, 46), Vector2(-72, 44)])
	_foliage([2, 1], 26, 0.6, [Vector2(-70, 12), Vector2(-68, 24)])
	_foliage([2, 1], 24, 0.55, [Vector2(-10, 10), Vector2(8, 4), Vector2(4, 40)])
	_foliage([1, 3], 24, 0.6, [Vector2(48, 40), Vector2(66, 14), Vector2(80, 8)])
	_foliage([4], 16, 0.8, [Vector2(70, 34), Vector2(74, 36)])
	_foliage([4], 26, 0.6, [Vector2(62, -78), Vector2(82, -66)])
	_foliage([5], 26, 0.8, [Vector2(-18, 32), Vector2(-60, 70), Vector2(0, 68), Vector2(60, 72)])
	# Custom foliage type from an image: tulip bed.
	var tulip := TerrainFoliageType.new()
	tulip.name = "Tulips (custom image)"
	tulip.images = [_save_texture("tulip", _paint_tulip(Color(0.93, 0.25, 0.32))), _save_texture("tulip_yellow", _paint_tulip(Color(0.98, 0.78, 0.22)))] as Array[Texture2D]
	tulip.density = 5.0
	tulip.image_height = 0.5
	ResourceSaver.save(tulip, "res://example/foliage_tulips.tres")
	_stroke(W.FOLIAGE, 7, [Vector2(20, -38), Vector2(12, -36)], { foliage_types = [load("res://example/foliage_tulips.tres")] as Array[TerrainFoliageType] })
	_stroke(W.SCATTER, 30, [Vector2(-34, -30), Vector2(-74, -40), Vector2(-60, 30), Vector2(10, 48), Vector2(60, 46), Vector2(80, -24)], {
		strength = 0.35, scatter_types = [load("res://addons/terrain_editor/objects/7_flowers.tres"), load("res://addons/terrain_editor/objects/8_stones.tres")] as Array[TerrainObjectType] })


func _paint_zones() -> void:
	for z: Array in [["meadow", 40, [Vector2(-68, 16), Vector2(-20, 0), Vector2(4, 30), Vector2(60, 36)]], ["lake", 26, [Vector2(-18, 32)]]]:
		var positions: Array[Vector2] = []
		positions.assign(z[2])
		for pos in positions:
			_stroke(W.ZONE, z[1], [pos], { zone = load("res://example/zone_%s.tres" % z[0]) })


func _paint_tint() -> void:
	const TONE := { dry = Color(0.72, 0.62, 0.30), dark = Color(0.13, 0.20, 0.10), autumn = Color(0.70, 0.40, 0.16), snow = Color(0.93, 0.96, 1.0), moss = Color(0.28, 0.42, 0.14) }
	_stroke(W.TINT, 16, [Vector2(-50, 56), Vector2(-20, 54), Vector2(10, 52), Vector2(60, 56)], { tint_color = TONE.dry, strength = 0.6 })
	_stroke(W.TINT, 12, [Vector2(2, 8), Vector2(12, 8)], { tint_color = TONE.autumn, strength = 0.55 })
	_stroke(W.TINT, 26, [Vector2(-76, -80), Vector2(-66, -76)], { tint_color = TONE.snow, strength = 0.85 })
	_stroke(W.TINT, 14, [Vector2(-40, 26), Vector2(-34, 38)], { tint_color = TONE.moss, strength = 0.6 })
	for i in 24: # Dark fringe at the foot of the city wall.
		var w := deg_to_rad(186.0 + i * 158.0 / 23.0)
		if absf(w - deg_to_rad(270.0)) > 0.12:
			_stroke(W.TINT, 5, [Vector2(24, -18) + Vector2.from_angle(w) * 30.0], { tint_color = TONE.dark, strength = 0.5 })


func _stick_details() -> void:
	var t := TerrainWorld.new()
	t.remember_hittable = true
	t.data = d
	root.add_child(t)
	# Moss and cracks on the inside of the city wall, grime on the brick wall.
	for i in 46:
		var w := deg_to_rad(randf_range(188.0, 342.0))
		if absf(w - deg_to_rad(270.0)) < 0.14:
			continue
		var out := Vector3(cos(w), 0, sin(w))
		var high := randf_range(0.2, 1.1) if i % 3 else randf_range(1.2, 2.6)
		_stick(t, "1_moss" if i % 3 else "2_cracks", randf_range(0.8, 1.6), Vector3(24, high, -18) + out * 24.0, out)
	for i in 9:
		_stick(t, "4_grime", randf_range(0.7, 1.2), Vector3(16, randf_range(0.2, 0.7), -30.5 + i * 0.9), Vector3.LEFT)
	_stick(t, "2_cracks", 1.3, Vector3(16, 0.9, -27.5), Vector3.LEFT)
	# Moss on the cliff next to the waterfall.
	for i in 22:
		_stick(t, "1_moss", randf_range(1.4, 2.8), Vector3(randf_range(-72, -46), randf_range(0.6, 4.4), -28), Vector3.FORWARD)
	# Leaves under the orchard, puddles on the road, footprints on the beach.
	for i in 60:
		_stick(t, "3_leaves", randf_range(0.9, 1.6), Vector3(randf_range(-5, 17), 1.2, randf_range(2, 13)), Vector3.DOWN)
	for pos: Vector2 in [Vector2(25, 0), Vector2(29, 6), Vector2(23, -12), Vector2(28.5, 14), Vector2(31, -14), Vector2(27, 30)]:
		_stick(t, "5_puddle", randf_range(1.6, 2.6), Vector3(pos.x, 6, pos.y), Vector3.DOWN)
	var path := Brush.distribute(_round_shape([Vector2(38, 52), Vector2(46, 55), Vector2(56, 54), Vector2(68, 56)]), 0.95)
	for i in range(1, path.size()):
		var way := path[i] - path[i - 1]
		_stick(t, "6_footprints", 0.95, Vector3(path[i].x, 6, path[i].y), Vector3.DOWN, Vector3(way.x, 0, way.y))
	# Custom image: signpost arrows on the brick wall.
	var arrow := TerrainDecalType.new()
	arrow.name = "Arrow (custom image)"
	arrow.images = [_save_texture("arrow", _draw_arrow())] as Array[Texture2D]
	arrow.random_rotation = false
	ResourceSaver.save(arrow, "res://example/decal_arrow.tres")
	_stick(t, "res://example/decal_arrow.tres", 0.9, Vector3(14.5, 0.85, -25), Vector3.FORWARD)
	_stick(t, "res://example/decal_arrow.tres", 2.4, Vector3(24, 6, -8), Vector3.DOWN)
	root.remove_child(t)
	t.free()


func _stick(t: TerrainWorld, type: String, size: float, start: Vector3, direction: Vector3, way := Vector3.ZERO) -> void:
	var p := _create_new(W.DECAL, size)
	p.decal_type = load(type if type.begins_with("res://") else "res://addons/terrain_editor/decals/%s.tres" % type)
	p.begin(d, Vector2.ZERO)
	p.randomize_decal()
	p.nearest_decal.size = size
	p.stick(t._decal.key_at(start, direction, 40.0), way)
	p.finish()


func _draw_arrow() -> Image:
	var image := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var p := Vector2(absf(x - 64.0), y)
			var tip := p.y > 14 and p.y < 64 and p.x < (p.y - 14) * 0.95
			var shaft := p.y >= 60 and p.y < 114 and p.x < 16
			var abrasion := fmod(absf(sin(x * 12.9 + y * 78.2) * 43758.5), 1.0)
			if tip or shaft:
				image.set_pixel(x, y, Color(0.95, 0.93, 0.85, 0.92 if abrasion > 0.12 else 0.35))
	return image


## Second map in the east: first connect it seamlessly, then keep building.
func _build_neighbors(first_item: TerrainData) -> void:
	d.connect_side(TerrainData.MapSide.WEST, first_item, 16.0)
	for i in 30:
		var pos := Vector2(randf_range(-40, 90), randf_range(-94, -50))
		_stroke(W.RAISE, randf_range(18, 32), [pos, pos])
	for i in 3:
		_stroke(W.SMOOTH, 40, [Vector2(-30, -70), Vector2(20, -70), Vector2(80, -70)])
	_stroke(W.SEA, 60, [Vector2(-84, 92), Vector2(-40, 94), Vector2(10, 86), Vector2(60, 92), Vector2(96, 96)], { depth = 24.0, depth_mode = Brush.Depth.NATURAL, variation_amount = 0.3 })
	_road([Vector2(-96, -10), Vector2(-70, -12), Vector2(-30, -2), Vector2(10, -8), Vector2(50, 4), Vector2(96, 0)], B.PAVING, 4.0)
	_row("4_conifer", [Vector2(-70, -60), Vector2(-20, -50), Vector2(40, -54), Vector2(90, -46)], 3.6, 4)
	_wall("2a_stone_wall", _round_shape([Vector2(-66, -7), Vector2(-30, 3), Vector2(8, -3)]))
	_foliage([2, 1], 34, 0.5, [Vector2(-70, 16), Vector2(-30, 24), Vector2(10, 20)])
	_foliage([1, 3], 30, 0.5, [Vector2(-60, -30), Vector2(0, -28), Vector2(50, -24)])
	_stroke(W.SCATTER, 40, [Vector2(-60, 30), Vector2(0, 34), Vector2(60, 30)], {
		strength = 0.35, scatter_types = [load("res://addons/terrain_editor/objects/8_stones.tres"), load("res://addons/terrain_editor/objects/5_bush.tres")] as Array[TerrainObjectType] })
	_stroke(W.ZONE, 40, [Vector2(-60, 24), Vector2(-20, 28)], { zone = load("res://example/zone_meadow.tres") })


func _build_appearance() -> TerrainAppearance:
	var wood := TerrainGroundType.new()
	wood.name = "Boardwalk (custom texture)"
	wood.texture_image = _save_texture("boardwalk", _paint_planks())
	var a := TerrainAppearance.new()
	a.set_custom(8, wood)
	TerrainWorld.remember_relief = true
	TerrainWorld._relief_from([8, wood.texture_image, null, null], a)
	TerrainWorld.remember_relief = false
	ResourceSaver.save(a, "res://example/showcase_appearance.tres")
	return load("res://example/showcase_appearance.tres")


func _save_texture(name_: String, image: Image) -> Texture2D:
	image.generate_mipmaps()
	var path := "res://example/texture_%s.res" % name_
	ResourceSaver.save(ImageTexture.create_from_image(image), path, ResourceSaver.FLAG_COMPRESS)
	return load(path)


func _paint_planks() -> Image:
	var image := Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
	var wood_grain := FastNoiseLite.new()
	wood_grain.frequency = 0.02
	for y in 256:
		var plank := y / 32
		var tone := 0.9 + 0.2 * fmod(plank * 0.37, 1.0)
		for x in 256:
			# Sample in a circle so that the grain repeats seamlessly in x.
			var w := x * TAU / 256.0
			var n := wood_grain.get_noise_3d(cos(w) * 20.0, sin(w) * 20.0, y * 3.0)
			var f := Color(0.60, 0.42, 0.26) * (tone + n * 0.35)
			if y % 32 < 2 or (x + plank * 90) % 256 < 2:
				f = Color(0.24, 0.16, 0.10)
			image.set_pixel(x, y, Color(f, 1.0))
	return image


func _paint_tulip(color: Color) -> Image:
	var image := Image.create_empty(128, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 128:
			var p := Vector2(x - 64, y)
			if y > 80 and absf(p.x) < 4.0:
				image.set_pixel(x, y, Color(0.30, 0.55, 0.22))
			for s: float in [-1.0, 1.0]: # Two leaves.
				var b := Vector2(p.x * s - 8.0 - (256 - y) * 0.16, (y - 200) / 3.4)
				if b.length() < 13.0 and y > 150:
					image.set_pixel(x, y, Color(0.26, 0.50, 0.20).lightened((256 - y) * 0.001))
			var k := Vector2(p.x / 34.0, (y - 58) / 46.0)
			if k.length() < 1.0 and (y > 40 or absf(fmod(absf(p.x) + 11.0, 22.0) - 11.0) < (y - 10) * 0.36):
				image.set_pixel(x, y, color.darkened(0.25 * absf(k.x)).lightened(0.12 * (1.0 - absf(k.y))))
	return image
