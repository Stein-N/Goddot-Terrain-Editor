extends "res://tests/test_terrain.gd"
## What the fast ground shader does differently in the game: coarser grid, order, decals as surfaces, sky light.


func _run() -> void:
	var t := TerrainWorld.new()
	t.data = TerrainData.create_new(32)
	var type: TerrainDecalType = load("res://addons/terrain_editor/decals/6_footprints.tres")
	t.data.decal_types = [type] as Array[TerrainDecalType]
	# A small hill with one decal on the ground and one on a wall.
	var n := t.data.points()
	for z in n:
		for x in n:
			t.data.heights[z * n + x] = 1.0 + 0.3 * sin(x * 0.4) * cos(z * 0.3)
	t.data.decal = [PackedFloat32Array([
		3.0, 0.0, 2.0, 0.0, 1.0, 0.0, 0.5, 1.5, 0.0, 1.0, 0.0,
		5.0, 1.0, 2.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])] as Array[PackedFloat32Array]
	t.ground_shader = 1
	root.add_child(t)
	await process_frame
	var code := func() -> String: return t._material.shader.code
	var decals := func() -> int: return t._decal.get_children().filter(func(k: Node) -> bool: return k is Decal).size()
	var patches := func() -> Array: return t._decal.get_children().filter(func(k: Node) -> bool: return k is MeshInstance3D)
	_check(decals.call() == 2 and patches.call().is_empty(), "With the full shader all decals are Decals")
	_check(t._material.get_shader_parameter(&"coarse_beyond") == TerrainWorld.REMOTE_FROM, "Full shader: the coarse grid starts late")
	_check(t._material.render_priority > t._grass_material.render_priority and t._grass_material.render_priority > 0, "Ground is drawn after grass and trees")
	t.ground_shader = 2
	_check(decals.call() == 1 and patches.call().size() == 1, "Fast shader: a surface on the ground, a Decal on the wall")
	var m: MeshInstance3D = patches.call()[0]
	var positions: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var dist := 0.0
	for p in positions:
		p += m.position
		dist = maxf(dist, absf(p.y - t._decal._visible_height(Vector2(p.x, p.z))))
	_check(positions.size() > 4 and dist < 0.02, "The surface follows the ground, largest distance %.4f m" % dist)
	var corners: PackedInt32Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var cross_product := (positions[corners[2]] - positions[corners[0]]).cross(positions[corners[1]] - positions[corners[0]])
	_check(cross_product.y > 0.0, "Its front faces up")
	var point := Vector2(2, 3) # Right on a grid point, collision and image agree.
	_check(absf(t._decal._visible_height(point) - t.data.height_at(point)) < 0.001 and absf(t._decal._visible_height(point + Vector2(0.2, 0.0)) - t.data.height_at(point + Vector2(0.2, 0.0))) < 0.001, "Height in the image as in the shader")
	# In the middle of a coarse cell the diagonal from top right to bottom left counts.
	var range_m := TerrainData.CELL * 2.0
	var corner := Vector2(4, 4)
	var center: float = (t.data.height_at(corner + Vector2(range_m, 0)) + t.data.height_at(corner + Vector2(0, range_m))) * 0.5
	_check(absf(t._decal._coarse_height(corner) - t.data.height_at(corner)) < 0.001 and absf(t._decal._coarse_height(corner + Vector2.ONE * range_m * 0.5) - center) < 0.001, "Coarse height as in the shader")
	_check(t._material.get_shader_parameter(&"coarse_beyond") == TerrainWorld.REMOTE_FROM_FAST and t._tiles[0].visibility_range_end == t._tiles[1].visibility_range_begin and t._tiles[0].visibility_range_end < TerrainWorld.REMOTE_FROM, "The coarse grid starts earlier and without a gap")
	_check("#define TINT 0" in code.call(), "Without tint it is dropped in the shader too")
	t.data.ensure_tint()
	t.refresh(t.data.everything(), TerrainData.Layer.COLOR)
	_check("#define TINT 1" in code.call(), "With tint it is back")
	var b: Vector4 = t._material.get_shader_parameter(&"curb_b")
	_check(b.x == 1.0 and b.y == 1.0 and b.z == 0.0 and t._material.get_shader_parameter(&"curb_a") == Vector4.ZERO, "Curbs only on path and road")
	for i in 4:
		await process_frame
	_check(t._sketch == 0, "Pre-drawing at the start is over after three frames")
	var plant := TerrainFoliageType.new()
	plant.images = [ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))] as Array[Texture2D]
	var empty := PackedByteArray()
	empty.resize(n * n)
	var full := empty.duplicate()
	full[5] = 255
	t.data.foliage_types = [plant, plant] as Array[TerrainFoliageType]
	t.data.foliage = [full, empty] as Array[PackedByteArray]
	t._foliage.rebuild()
	t._foliage.show_pattern(true)
	_check(t._foliage._pattern.get_child_count() == 1, "Only what grows on the map is pre-drawn")
	t._foliage.show_pattern(false)
	_check(t._foliage._pattern == null, "Afterwards the samples are gone again")
	_check(not t._sky_fixed, "Without a graphics chip the exact calculation stays")
	# The sky: what stays the same stays the same, every change is noticed.
	var u := Environment.new()
	u.sky = Sky.new()
	u.sky.sky_material = ProceduralSkyMaterial.new()
	var previous := TerrainWorld._sky_features(u)
	_check(previous == TerrainWorld._sky_features(u), "A calm sky keeps its fingerprint")
	(u.sky.sky_material as ProceduralSkyMaterial).sky_top_color = Color.RED
	_check(previous != TerrainWorld._sky_features(u), "A new sky color changes it")
	t._sky_fixed = true
	t._choose_shader()
	_check("#define LIGHTPROOF 1" in code.call(), "Fixed sky light picks the matching variant")
	t.sky_light_fixed = false
	_check("#define LIGHTPROOF 0" in code.call(), "Switched off, the ground calculates exactly again")
	t.ground_shader = 1
	_check(decals.call() == 2 and "#define FAST 0" in code.call(), "Back at the full shader they are Decals again")
	t.free()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)
