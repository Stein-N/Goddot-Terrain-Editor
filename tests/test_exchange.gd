extends "res://tests/test_terrain.gd"
## Checks custom grounds, replaced textures and models as well as the conversion of old maps.
## Usage: godot --headless --fixed-fps 60 --path . --script res://tests/test_exchange.gd


func _run() -> void:
	_check_custom_grounds()
	_check_model_swap()
	_check_collision()
	_check_walls()
	_check_arcs()
	_check_ends()
	_check_template()
	_check_old_map()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check_custom_grounds() -> void:
	print("Custom grounds")
	var a := TerrainAppearance.new()
	for i in TerrainAppearance.CUSTOM_MAX:
		var type := TerrainGroundType.new()
		type.name = "Way %d" % i
		a.set_custom(a.free_slot(), type)
	_check(a.free_slot() == -1 and a.grounds().size() == 264, "256 custom types fit in")
	var d := TerrainData.create_new(64)
	var t := TerrainWorld.new()
	t.data = d
	t.appearance = a
	root.add_child(t)
	var p := _brush(W.ROAD, 1.5)
	p.ground = 9
	var stroke := _drag(p, d, Vector2(-20, 0), Vector2(20, 0))
	p.ground = 15
	_drag(p, d, Vector2(0, -20), Vector2(0, 20))
	_check(t.ground_at(Vector3(-10, 0, 0)) == &"Way 1" and t.ground_at(Vector3(0, 0, 10)) == &"Way 7", "Roads from custom types, ground_at() returns their name")
	p = _brush(W.GROUND)
	p.ground = B.SAND
	_paint(p, d, [Vector2(0, 10)])
	_check(t.ground_at(Vector3(0, 0, 10)) == &"Sand" and d.ground_d[_point(d, Vector2(0, 10)) + 3] == 0, "Sand replaces the custom ground completely")
	a.set_custom(9, null)
	_check(t.ground_at(Vector3(-10, 0, 0)) == &"Meadow" and a.custom_entry(15).name == "Way 7", "A removed type becomes meadow, the others keep their slots")
	d.write(stroke.previous)
	_check(d.ground_at(Vector2(-10, 0)) == B.MEADOW, "Undo removes the road")
	d.write(d.in_size(128))
	_check(d.is_valid() and d.ground_at(Vector2(0, 15)) == 15, "Resizing the map keeps custom grounds")
	var path := "user://test_appearance.tres"
	a.assign(5, &"texture_image", PlaceholderTexture2D.new())
	a.assign(15, &"loose", true)
	ResourceSaver.save(a, path)
	var b: TerrainAppearance = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(b.read(5, &"texture_image") != null and b.read(15, &"loose") and b.read(15, &"name") == "Way 7" and b.custom_entry(9) == null, "Appearance loads unchanged")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	t.free()


func _point(d: TerrainData, pos: Vector2) -> int:
	return (roundi((pos.y + d.size * 0.5) * 2.0) * d.points() + roundi((pos.x + d.size * 0.5) * 2.0)) * 4


func _box(mass: Vector3) -> PackedScene:
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	(m.mesh as BoxMesh).size = mass
	m.position.y = mass.y * 0.5
	var root_node := Node3D.new()
	root_node.add_child(m)
	m.owner = root_node
	var s := PackedScene.new()
	s.pack(root_node)
	root_node.free()
	return s


## Ends of all parts along X, sorted. Measured on the collision, because without graphics output
## Godot does not know the position of batched meshes. Both come from the same transform.
func _stretches(t: TerrainWorld) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for block in t._objects.nodes:
		if block == null:
			continue
		for k in block.get_children():
			if k is StaticBody3D:
				for owner_id: int in k.get_shape_owners():
					var shape: BoxShape3D = k.shape_owner_get_shape(owner_id, 0)
					var x: float = k.shape_owner_get_transform(owner_id).origin.x
					out.append(Vector2(x - shape.size.x * 0.5, x + shape.size.x * 0.5))
	out.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	return out


func _largest_gap(stretches: Array[Vector2]) -> float:
	var opening := 0.0
	for i in range(1, stretches.size()):
		opening = maxf(opening, absf(stretches[i].x - stretches[i - 1].y))
	return opening


func _check_model_swap() -> void:
	print("Replacing models")
	var type := TerrainObjectType.new()
	type.kind = TerrainObjectType.Kind.CHAIN
	type.scenes = [_box(Vector3(2, 1, 0.5))] as Array[PackedScene]
	var d := TerrainData.create_new(64)
	_drag(_row(type, 2.0), d, Vector2(-10, 0), Vector2(10, 0))
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	_check(_stretches(t).size() == 10, "Before: 10 parts of 2 m")
	for drop: Array in [[1.0, 20], [0.7, 30], [3.0, 10]]:
		type.scenes = [_box(Vector3(drop[0], 1, 0.3))] as Array[PackedScene]
		t._build_all_objects()
		var s := _stretches(t)
		_check(s.size() == drop[1] and _largest_gap(s) < 0.01 and absf(s[0].x + 10.0) < 0.01, "Model with %.1f m: %d parts, still without gaps (%.3f m)" % [drop[0], s.size(), _largest_gap(s)])
	type.scenes = [_box(Vector3(2, 1, 0.5)), _box(Vector3(2, 2, 0.5))] as Array[PackedScene]
	t._build_all_objects()
	var kinds := {}
	for block in t._objects.nodes:
		if block:
			for m in block.get_children():
				if m is MultiMeshInstance3D:
					kinds[m.multimesh.mesh] = true
	_check(kinds.size() == 2 and _stretches(t).size() == 10, "An added model mixes into the existing row")
	t.free()


func _check_collision() -> void:
	print("Collision without a custom shape")
	var v := TerrainWorld.Template.new(_box(Vector3(2, 1, 0.5)))
	v.supplement_collision(true)
	_check(v.shapes[0] is BoxShape3D and (v.shapes[0] as BoxShape3D).size.is_equal_approx(Vector3(2, 1, 0.5)), "Chains get a box in model size")
	v = TerrainWorld.Template.new(_box(Vector3(3, 5, 3)))
	v.supplement_collision(false)
	_check(v.shapes[0] is CylinderShape3D and (v.shapes[0] as CylinderShape3D).radius <= 0.5, "Single objects get a trunk")
	v = TerrainWorld.Template.new(load("res://addons/terrain_editor/models/hedge.tscn"))
	var previous := v.shapes.duplicate()
	v.supplement_collision(true)
	_check(v.shapes == previous, "Existing collision stays")


func _check_walls() -> void:
	print("Walls")
	for name_: String in ["2a_stone_wall", "2b_brick_wall", "2c_city_wall"]:
		var type := _type(name_)
		var d := TerrainData.create_new(64)
		# A curve across a slope of 25 degrees.
		for i in d.heights.size():
			d.heights[i] = clampf((i % 129) * 0.5 - 24.0, 0.0, 16.0) * 0.47
		var path := PackedVector2Array()
		for i in 41:
			path.append(Vector2.from_angle(PI + i * PI / 40.0) * 12.0)
		var p := _row(type, 1.0)
		p.begin(d, path[0])
		p.line(path)
		p.finish()
		var t := TerrainWorld.new()
		t.data = d
		root.add_child(t)
		var v := t._objects.get_template(type.scenes[0])
		var list := d.objects[0]
		var slit := 0.0
		var tilted := 0.0
		var last_package := Vector3.INF
		for i in range(0, list.size(), 6):
			var pose := t._objects._pose_chain(v, type, Vector2(list[i], list[i + 1]), list[i + 2], list[i + 4])
			tilted = maxf(tilted, pose.basis.y.angle_to(Vector3.UP))
			# Top edge at the start of this part against the end of the previous one.
			var beginning := pose * Vector3(v.bounds.position.x, v.bounds.end.y, 0)
			if last_package != Vector3.INF:
				slit = maxf(slit, beginning.distance_to(last_package))
			last_package = pose * Vector3(v.bounds.end.x, v.bounds.end.y, 0)
		_check(list.size() / 6 >= 37 and slit < 0.03 and tilted < 0.001, "%s: closed and vertical in a curve on a slope (gap %.3f m)" % [type.name, slit])
		var shapes := 0
		for block in t._objects.nodes:
			if block:
				for k in block.get_children():
					if k is StaticBody3D:
						shapes += k.get_shape_owners().size()
		_check(shapes >= list.size() / 6, "%s: every part blocks the way" % type.name)
		t.free()


## Largest distance between the end cross sections of neighboring links, measured on the bent models.
func _joint(t: TerrainWorld, type: TerrainObjectType) -> Array:
	var list := t.data.objects[t.data.types.find(type)]
	var v := t._objects.get_template(type.scenes[0])
	var shape := TerrainWorld.Objects.Chain.prepare_all(v, t._objects._follows_x(type, v))
	var limbs := TerrainWorld.Objects.Chain.connect_to(list, type.vertical, t._objects._resting_height.bind(type.floats), true)
	var ends := []
	for i: int in limbs:
		var spots := TerrainWorld.Objects.Chain.frame(limbs[i], 0.0, 1.0, shape.pieces)
		for k: int in [0, shape.pieces * 4]:
			# Four corners of the cross section.
			var corners := PackedVector3Array()
			for crosswise: float in [-0.4, 0.4]:
				for high: float in [0.0, 1.0]:
					corners.append(spots[k] + spots[k + 1] * crosswise + spots[k + 2] * high)
			ends.append(corners)
	var largest := 0.0
	var free_items := 0
	for e in ends.size():
		var next := INF
		for f in ends.size():
			if e == f:
				continue
			var dist := 0.0
			for corner: Vector3 in ends[e]:
				var near := INF
				for other: Vector3 in ends[f]:
					near = minf(near, corner.distance_to(other))
				dist = maxf(dist, near)
			next = minf(next, dist)
		if next > 0.5:
			free_items += 1
		else:
			largest = maxf(largest, next)
	return [largest, free_items, limbs.size()]


func _check_arcs() -> void:
	print("Rows stay connected in curves")
	for name_: String in ["1_hedge", "2_fence", "2b_brick_wall", "2c_city_wall", "6_jetty"]:
		var type := _type(name_)
		for slope: float in [0.0, 0.35]:
			var d := TerrainData.create_new(64)
			for i in d.heights.size():
				d.heights[i] = clampf((i % 129) * 0.5 - 24.0, 0.0, 16.0) * slope
			var t := TerrainWorld.new()
			t.data = d
			root.add_child(t)
			var arc := PackedVector2Array()
			for i in 25:
				arc.append(Vector2.from_angle(PI - i * PI / 24.0) * 3.0)
			# A tight curve, a corner and a stroke that just misses the end, once drawn backwards.
			for path: PackedVector2Array in [arc, PackedVector2Array([Vector2(-3, -8), Vector2(-3, 0)]), PackedVector2Array([Vector2(3.1, -0.2), Vector2(3, -8)]), PackedVector2Array([Vector2(3, -8), Vector2(12, -8)])]:
				var p := _row(type, t.length_of(type))
				p.begin(d, path[0])
				p.line(path)
				p.finish()
			var f := _joint(t, type)
			_check(f[0] < 0.005 and f[1] <= 2, "%s%s: largest gap %.4f m, %d free ends" % [type.name, " on a slope" if slope else "", f[0], f[1]])
			t.free()
	# A right angle from two strokes stays angular, a straight row stays batched as before.
	var type := _type("1_hedge")
	var d := TerrainData.create_new(64)
	_drag(_row(type, 2.0), d, Vector2(-10, 0), Vector2(0, 0))
	var straight := TerrainWorld.Objects.Chain.connect_to(d.objects[0], false, func(_o: Vector2) -> float: return 0.0)
	_drag(_row(type, 2.0), d, Vector2(0, 0), Vector2(0, 10))
	var corner := TerrainWorld.Objects.Chain.connect_to(d.objects[0], false, func(_o: Vector2) -> float: return 0.0)
	_check(straight.is_empty() and corner.size() == 2 and corner.values().all(func(g: TerrainWorld.Objects.Chain.Limb) -> bool: return g.curvature() < 0.001 and absf(absf(g.ka) + absf(g.kb) - 1.0) < 0.01), "A right angle is mitered")
	# A circle closes.
	d = TerrainData.create_new(64)
	var circle := PackedVector2Array()
	for i in 40:
		circle.append(Vector2.from_angle(i * TAU / 40.0) * 6.0)
	var p := _row(type, 2.0)
	p.begin(d, circle[0])
	p.line(circle)
	p.finish()
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var f := _joint(t, type)
	_check(f[0] < 0.005 and f[1] == 0, "A circle closes (gap %.4f m, %d free ends)" % [f[0], f[1]])
	# All corners of the bent collision lie where the model is, too.
	var broad := 0.0
	var boxes := 0
	for block in t._objects.nodes:
		if block:
			for k in block.get_children():
				if k is StaticBody3D:
					for who in k.get_shape_owners():
						boxes += 1
						broad = maxf(broad, absf(Vector2(k.shape_owner_get_transform(who).origin.x, k.shape_owner_get_transform(who).origin.z).length() - 6.0))
	_check(boxes > d.objects[0].size() / 6 and broad < 0.12, "The collision follows the curve (%d boxes, at most %.2f m off)" % [boxes, broad])
	t.free()


func _check_template() -> void:
	print("Model check")
	for file in Array(DirAccess.get_files_at("res://addons/terrain_editor/objects")).filter(func(d: String) -> bool: return d.get_extension() == "tres"):
		var type: TerrainObjectType = load("res://addons/terrain_editor/objects/" + file)
		var hints := PackedStringArray()
		for scene in type.scenes:
			hints.append_array(TerrainWorld.Template.new(scene).check(type.kind == TerrainObjectType.Kind.CHAIN, type.floats, type.at_slope()))
		_check(hints.is_empty(), "%s meets the spec sheet %s" % [type.name, hints if hints else ""])
	_check(TerrainWorld.Template.new(_box(Vector3(200, 100, 50))).check(true, false).size() >= 2, "Wrong scale is reported")
	var empty := PackedScene.new()
	var n := Node3D.new()
	empty.pack(n)
	n.free()
	_check(TerrainWorld.Template.new(empty).check(true, false)[0].contains("no visible"), "Empty scene is reported")


func _check_old_map() -> void:
	print("Map from version 1.0")
	var d := TerrainData.create_new(64)
	_drag(_row(_type("2_fence"), 2.0), d, Vector2(-9, 0), Vector2(10, 0))
	var target_value := d.objects[0].duplicate()
	# This is how it was stored up to format 1: factor instead of meters.
	d.revision = 1
	for i in range(0, d.objects[0].size(), 6):
		d.objects[0][i + 4] /= 2.0
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var equal := true
	for i in target_value.size():
		equal = equal and absf(target_value[i] - d.objects[0][i]) < 0.001
	_check(equal and d.revision == TerrainData.REVISION, "Fences are converted on loading")
	t.rebuild()
	_check(absf(d.objects[0][4] - target_value[4]) < 0.001, "and only once")
	t.free()


## Builds a straight row along X and returns [terrain, meshes of the round ends].
func _build_row(type: TerrainObjectType, of: float, until: float) -> Array:
	var d := TerrainData.create_new(64)
	_drag(_row(type, 2.0), d, Vector2(of, 0), Vector2(until, 0))
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var ends := []
	for key: Array in t._objects._curved:
		if key[4] > 0.0:
			ends.append(t._objects._curved[key][0][0])
	return [t, ends]


func _check_ends() -> void:
	print("Free ends")
	var hedge := _type("1_hedge")
	var a := _build_row(hedge, -8.0, 8.0)
	var t: TerrainWorld = a[0]
	var positions := PackedVector3Array()
	for e: Array in a[1]:
		positions.append_array(e[0])
	var broad := Vector2(INF, -INF)
	var angular := 0.0
	for p in positions:
		broad = Vector2(minf(broad.x, p.x), maxf(broad.y, p.x))
		if absf(p.x) > 7.9:
			angular = maxf(angular, absf(p.z))
	_check(a[1].size() == 2 and absf(broad.x + 8.0) < 0.1 and absf(broad.y - 8.0) < 0.1, "A hedge has two round ends and stays as long as drawn (%.2f to %.2f)" % [broad.x, broad.y])
	_check(angular < 0.3, "At the very end it is narrow instead of cut off flat (%.2f m)" % angular)
	var corners: PackedInt32Array = (t._objects._bendable.values()[0] as TerrainWorld.Objects.Chain.Shape).patches[0].fields[Mesh.ARRAY_INDEX]
	var wrong := 0
	for e: Array in a[1]:
		for i in range(0, corners.size(), 3):
			var p: Vector3 = e[0][corners[i]]
			var n := (e[0][corners[i + 2]] - p).cross(e[0][corners[i + 1]] - p) as Vector3
			var smooth_surface: Vector3 = e[1][corners[i]] + e[1][corners[i + 1]] + e[1][corners[i + 2]]
			wrong += int(n.length() > 0.001 and n.normalized().dot(smooth_surface.normalized()) < -0.5)
	_check(wrong == 0, "All triangles face outwards (%d wrong)" % wrong)
	var cylinder := 0
	for k in t.find_children("*", "StaticBody3D", true, false):
		for owner_id in (k as StaticBody3D).get_shape_owners():
			cylinder += int((k as StaticBody3D).shape_owner_get_shape(owner_id, 0) is CylinderShape3D)
	_check(cylinder == 2, "The collision is round there too")
	t.free()
	var straight := hedge.duplicate() as TerrainObjectType
	straight.ends = TerrainObjectType.Ends.STRAIGHT
	var round_wall := _type("2b_brick_wall").duplicate() as TerrainObjectType
	round_wall.ends = TerrainObjectType.Ends.ROUND
	for drop: Array in [[straight, 8.0, 0, "On request the ends stay straight"], [_type("2b_brick_wall"), 8.0, 0, "Walls end straight"], [round_wall, 8.0, 2, "unless you change the setting"],
			[hedge, 32.0, 1, "At the map edge it stays open, it can continue next door"], [hedge, -7.0, 2, "Even a single short piece is round"]]:
		var b := _build_row(drop[0], -8.0, drop[1])
		_check(b[1].size() == drop[2], drop[3] + " (%d)" % b[1].size())
		b[0].free()
