extends "res://tests/test_terrain.gd"
## Checks that in the game only the grid cells seen by the game camera are shown.
## Usage: godot --headless --path . --script res://tests/test_visibility.gd

var _k: Camera3D


func _run() -> void:
	await _check_hiding()
	await _check_grid_sizes()
	await _check_example()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _looks(pos: Vector3, target: Vector3) -> void:
	_k.look_at_from_position(pos, target)
	await process_frame
	await process_frame


## Grid cells in which a point of the ground is in view, computed independently of the add-on.
func _in_image(t: TerrainWorld) -> Dictionary:
	var out := {}
	var half := t.data.size * 0.5
	for z in range(1, t.data.size, 2):
		for x in range(1, t.data.size, 2):
			var pos := Vector2(x - half, z - half)
			if _k.is_position_in_frustum(t.to_global(Vector3(pos.x, t.data.height_at(pos), pos.y))):
				out[t._block_at(pos)] = true
	return out


func _match_everything(t: TerrainWorld) -> bool:
	return (t._tiles + t._grass + t._water + t._objects + t._foliage._blocks.values() + t._decal.get_children()).all(func(n: Node3D) -> bool: return n == null or n.visible)


func _check_hiding() -> void:
	print("Only visible grid cells")
	var d := TerrainData.create_new(128)
	var p := _brush(W.PLATEAU, 25.0)
	p.angular = true
	p.step_height = 5.0
	_paint(p, d, [Vector2(-30, 0)])
	_drag(_brush(W.RIVER, 2.0), d, Vector2(-50, 0), Vector2(40, 0))
	var tree := _brush(W.SCATTER, 8.0)
	tree.scatter_types = [_type("3_broadleaf_tree")] as Array[TerrainObjectType]
	_paint(tree, d, [Vector2(-48, -48), Vector2(48, 48)])
	var t := TerrainWorld.new()
	t.data = d
	_k = Camera3D.new()
	_k.fov = 60.0
	root.add_child(_k)
	root.add_child(t)
	_k.make_current()
	await _looks(Vector3(0, 8, 0), Vector3(60, 0, 0))
	_check(t.visible_grids() == Vector2i(16, 16) and _match_everything(t) and t._visibility._pieces.is_empty(), "Without the setting everything stays as it was")

	t.only_visible = true
	t.visibility_edge = 0.0
	var wrong := 0
	var fewest := 16
	for i in 24:
		var center := Vector3(20, 8, 20).rotated(Vector3.UP, i * 1.7)
		await _looks(center, center + Vector3(10, -4, 0).rotated(Vector3.UP, i * TAU / 24.0))
		fewest = mini(fewest, t.visible_grids().x)
		for block: int in _in_image(t):
			if t._visibility.in_view[block] == 0:
				wrong += 1
	_check(wrong == 0, "No grid cell in view is missing (%d in 24 viewing directions)" % wrong)
	_check(fewest <= 8, "The rest is hidden (at best %d of 16 left)" % fewest)

	# In the corner with the back to the map: almost everything is gone, but the collision stays.
	await _looks(Vector3(60, 8, 60), Vector3(80, 4, 80))
	var way := t._visibility.in_view.count(0)
	var fits := true
	for i in 16:
		for n: Node3D in [t._tiles[i * 2], t._tiles[i * 2 + 1], t._grass[i], t._water[i], t._objects[i]]:
			fits = fits and (n == null or n.visible == (t._visibility.in_view[i] == 1))
	_check(way >= 14 and fits, "Ground, grass, water and objects disappear together (%d grid cells)" % way)
	var at_fall := t._falls.get_children().filter(func(n: Node) -> bool: return n is VisualInstance3D)
	_check(at_fall.size() >= 3 and at_fall.all(func(n: Node3D) -> bool: return not n.visible), "Rocks and mist at the waterfall too")
	for i in 3:
		await physics_frame
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-40, 30, -20), Vector3(-40, -30, -20))
	_check(not t.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "Hidden ground still carries weight")

	# The pieces together are exactly the old mesh.
	for source: MeshInstance3D in [t._falls]:
		var whole := _triangles(source.mesh)
		var shared_world := []
		for m: MeshInstance3D in t._visibility._pieces[source].parts.values():
			shared_world.append_array(_triangles(m.mesh))
		whole.sort()
		shared_world.sort()
		_check(whole.size() > 0 and whole == shared_world and source.layers == 0, "Waterfall split completely (%d triangles, %d pieces)" % [whole.size(), t._visibility._pieces[source].parts.size()])

	var tight := t.visible_grids().x
	t.visibility_edge = 40.0
	await _looks(_k.position, Vector3(80, 4, 80))
	_check(t.visible_grids().x > tight, "A larger margin keeps more visible (%d instead of %d)" % [t.visible_grids().x, tight])

	# A second camera shows the picture, but only the assigned one may decide.
	t.visibility_edge = 0.0
	t.visibility_camera = _k
	await _looks(_k.position, Vector3(80, 4, 80))
	var second_item := Camera3D.new()
	root.add_child(second_item)
	second_item.look_at_from_position(Vector3(0, 150, 1), Vector3.ZERO)
	second_item.make_current()
	await _looks(_k.position, Vector3(80, 4, 80))
	_check(root.get_camera_3d() == second_item and t.visible_grids().x == tight, "An overview camera does not change that")
	t.visibility_camera = null
	await _looks(_k.position, Vector3(80, 4, 80))
	_check(t.visible_grids().x == 16, "Without an assigned camera the active one counts")
	t.visibility_camera = _k

	# Rebuilding in the game, moved map, switching off.
	await _looks(_k.position, Vector3(80, 4, 80))
	t.refresh(d.everything(), TerrainData.Layer.EVERYTHING)
	t.waterfall_mist = false
	await _looks(_k.position, Vector3(80, 4, 80))
	_check(t.visible_grids().x == tight and t._objects.all(func(n: Node3D) -> bool: return n == null or n.visible == (t._visibility.in_view[t._objects.find(n)] == 1)), "Newly built parts follow it")
	t.position = Vector3(300, 0, 0)
	t.rotation.y = 0.6
	await _looks(Vector3(250, 10, 10), Vector3(300, 0, 0))
	var is_missing := _in_image(t).keys().filter(func(b: int) -> bool: return t._visibility.in_view[b] == 0)
	_check(is_missing.is_empty() and _in_image(t).size() > 3, "Also works with a moved, rotated map")
	t.only_visible = false
	await process_frame
	await process_frame
	_check(_match_everything(t) and t._visibility._pieces.is_empty() and t._falls.layers != 0, "Switching off shows everything again")
	t.free()
	second_item.free()
	_k.free()


func _tally(t: TerrainWorld) -> Array:
	var trees := 0
	for block in t._objects:
		if block:
			for m in block.get_children():
				if m is MultiMeshInstance3D:
					trees += m.multimesh.instance_count
	var grass := 0
	for g in t._grass:
		grass += g.multimesh.instance_count if g.multimesh else 0
	var water := 0
	for w in t._water:
		water += w.mesh.surface_get_array_index_len(0) if w.mesh else 0
	t._foliage.build_everything()
	return [trees, grass, water, t._foliage.count()]


func _check_grid_sizes() -> void:
	print("Grid cell size")
	var t := TerrainWorld.new()
	t.data = load("res://example/example_map.res")
	_k = Camera3D.new()
	root.add_child(_k)
	root.add_child(t)
	_k.make_current()
	t.visibility_edge = 0.0
	var heights := t.data.heights.duplicate()
	var old := _tally(t)
	_check(t.grid_size == 32 and t._water.size() == 16 and old.all(func(n: int) -> bool: return n > 0), "Without changing it, it stays at 32 m")
	var shares := []
	for r: int in [32, 16, 8]:
		t.grid_size = r
		t.only_visible = true
		_check(t._water.size() == (128 / r) ** 2 and _tally(t) == old, "%d m: %d grid cells with the same amount of trees, grass, water and growth %s" % [r, t._water.size(), str(old)])
		var is_missing := 0
		var sum_total := 0.0
		for i in 12:
			var center := Vector3(20, 12, 20).rotated(Vector3.UP, i * 1.7)
			await _looks(center, center + Vector3(10, -4, 0).rotated(Vector3.UP, i * TAU / 12.0))
			sum_total += float(t.visible_grids().x) / t.visible_grids().y / 12.0
			for block: int in _in_image(t):
				is_missing += int(t._visibility.in_view[block] == 0)
		shares.append(sum_total)
		_check(is_missing == 0, "%d m: nothing in view is missing, on average %.0f %% shown" % [r, sum_total * 100.0])
		# Growth that is added later belongs entirely to one grid cell.
		_check(t._foliage._rim() <= r, "%d m: growth fits into one grid cell" % r)
	_check(shares[2] < shares[1] and shares[1] < shares[0], "Smaller grid cells hide more precisely")
	_check(t.data.heights == heights, "The map itself stays the same")
	t.grid_size = 13
	_check(t.grid_size == 16, "Other values become the nearest allowed size")
	t.grid_size = 0
	_check(t.grid_size == 8, "Even 0 breaks nothing")
	var p := PackedScene.new()
	p.pack(t)
	var copy: TerrainWorld = p.instantiate()
	_check(copy.grid_size == 8, "Is saved with the scene")
	copy.free()
	t.free()
	_k.free()


func _triangles(mesh: Mesh) -> Array:
	var out := []
	for f in mesh.get_surface_count():
		var fields := mesh.surface_get_arrays(f)
		var corners: PackedInt32Array = fields[Mesh.ARRAY_INDEX]
		for i in range(0, corners.size(), 3):
			var part := []
			for k in 3:
				part.append(fields[Mesh.ARRAY_VERTEX][corners[i + k]])
				if fields[Mesh.ARRAY_CUSTOM0] != null:
					part.append(fields[Mesh.ARRAY_CUSTOM0][corners[i + k] * 4 + 3])
			out.append(var_to_str(part))
	return out


func _check_example() -> void:
	for name_: String in ["example", "coast", "showcase"]:
		print("Scene %s" % name_)
		var scene: Node = load("res://example/%s.tscn" % name_).instantiate()
		root.add_child(scene)
		_k = scene.get_node("Player/Arm/Camera")
		var overview: Camera3D = scene.get_node("Overview")
		for i in 5:
			await process_frame
		var maps: Array = get_nodes_in_group(&"terrain_world")
		_check(root.get_camera_3d() == _k and maps.all(func(t: TerrainWorld) -> bool: return t.only_visible and t.game_camera() == _k), "Starts with the game camera")
		var previous: Array = maps.map(func(t: TerrainWorld) -> Vector2i: return t.visible_grids())
		_check(previous.any(func(r: Vector2i) -> bool: return r.x < r.y), "Hides: %s" % str(previous))
		overview.switch_over()
		await process_frame
		await process_frame
		_check(root.get_camera_3d() == overview and maps.map(func(t: TerrainWorld) -> Vector2i: return t.visible_grids()) == previous, "The overview shows the same section")
		overview.switch_over()
		_check(root.get_camera_3d() == _k, "And back")
		scene.free()
