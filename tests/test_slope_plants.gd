extends "res://tests/test_terrain.gd"
## Checks trees and plants on slopes: where they grow, how they align and whether the models fit.
## Usage: godot --headless --path . --script res://tests/test_slope_plants.gd

const SLOPE_TYPES: Array[String] = ["9a_slope_pine", "9b_slope_tree", "9c_slope_bush", "9d_slope_fern", "9e_ivy", "9f_slope_flowers"]
const S := TerrainObjectType.Location


func _run() -> void:
	_check_models()
	_check_scattering()
	_check_direction()
	await _check_world()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _slope(incline: float, direction := Vector2.RIGHT, high := 10.0) -> TerrainData:
	var d := TerrainData.create_new(64)
	var n := d.points()
	for i in d.heights.size():
		d.heights[i] = clampf(high * 0.5 - (Vector2(i % n, i / n) * 0.5 - Vector2.ONE * 32.0).dot(direction) * incline, 0.0, high)
	return d


func _check_models() -> void:
	print("Models")
	for file in SLOPE_TYPES:
		var type := _type(file)
		var good := type.at_slope() and type.scenes.size() > 0
		var hints := PackedStringArray()
		var corners := 0
		for scene in type.scenes:
			var v := TerrainWorld.Template.new(scene)
			hints.append_array(v.check(false, false, true))
			corners = maxi(corners, v.triangles())
			good = good and v.bounds.position.z < (0.0 if type.location == S.SLOPE_UPRIGHT else 0.02) and v.bounds.end.z > 0.1
			good = good and v.shapes.size() == (1 if file in ["9a_slope_pine", "9b_slope_tree"] else 0)
		_check(good and hints.is_empty() and corners < 1600, "%s: meets the spec sheet, at most %d triangles %s" % [type.name, corners, ", ".join(hints)])
	var inverted := Node3D.new()
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.position.z = -1.0
	inverted.add_child(m)
	m.owner = inverted
	var scene := PackedScene.new()
	scene.pack(inverted)
	inverted.free()
	_check(TerrainWorld.Template.new(scene).check(false, false, true).size() == 1, "A model that faces backwards is reported")


func _positions(d: TerrainData, type: TerrainObjectType) -> PackedVector2Array:
	var out := PackedVector2Array()
	var index := d.types.find(type)
	for i in range(0, d.objects[index].size() if index >= 0 else 0, TerrainData.STEP_SIZE):
		out.append(Vector2(d.objects[index][i], d.objects[index][i + 1]))
	return out


func _check_scattering() -> void:
	print("Scattering")
	var fern := _type("9d_slope_fern")
	var bush := _type("5_bush")
	for incline: float in [1.0, 2.0, 8.0]:
		var d := _slope(incline)
		var p := _brush(W.SCATTER, 6.0)
		p.strength = 0.6
		p.scatter_types = [fern, bush] as Array[TerrainObjectType]
		var stretch: Array[Vector2] = []
		for i in 21:
			stretch.append(Vector2(0, -10 + i))
		var stroke := _paint(p, d, stretch)
		var wrong := 0
		var narrows := INF
		var positions := _positions(d, fern)
		var tiers := {}
		for i in positions.size():
			var h := d.height_at(positions[i])
			tiers[int(h / 2.0)] = true
			wrong += int(d.normal_around(positions[i], 0.25).y >= 0.8)
			for k in i:
				narrows = minf(narrows, Vector3(positions[i].x, h, positions[i].y).distance_to(Vector3(positions[k].x, d.height_at(positions[k]), positions[k].y)))
		for pos in _positions(d, bush):
			wrong += int(d.normal_at(pos).y <= 0.8)
		var patch_area := 20.0 * 10.0 * sqrt(1.0 + 1.0 / (incline * incline))
		_check(wrong == 0 and positions.size() > patch_area * 0.12 and tiers.size() >= 5, "Gradient %.0f: %d ferns at all heights of the wall, %d bushes beside it" % [incline, positions.size(), _positions(d, bush).size()])
		_check(narrows > 0.9, "Smallest distance along the wall %.2f m" % narrows)
		p.reverse = true
		p.scatter_types = [fern] as Array[TerrainObjectType]
		var bushes := _positions(d, bush).size()
		_paint(p, d, stretch)
		_check(_positions(d, fern).size() < positions.size() / 4 and _positions(d, bush).size() == bushes, "Shift removes only the remote")
		d.write(stroke.previous)
		_check(_positions(d, fern).is_empty(), "Undo")
	var level := TerrainData.create_new(64)
	var p := _brush(W.SCATTER, 8.0)
	p.scatter_types = [fern] as Array[TerrainObjectType]
	_paint(p, level, [Vector2.ZERO])
	_check(_positions(level, fern).is_empty(), "Nothing grows on level ground")
	p.only_suitable = false
	_paint(p, level, [Vector2.ZERO])
	_check(_positions(level, fern).size() > 5, "Unless the check is switched off")


func _check_direction() -> void:
	print("Alignment")
	for incline: float in [0.8, 2.0, 8.0]:
		var good := true
		for k in 8:
			var direction := Vector2.from_angle(k * TAU / 8.0)
			var t := TerrainWorld.new()
			t.data = _slope(incline, direction)
			for rotation: float in [0.0, 1.0, 3.0, 5.0]:
				for location: TerrainObjectType.Location in [S.SLOPE_UPRIGHT, S.SLOPE_CLINGING]:
					var pose := t._objects.pose_at_slope(Vector2.ZERO, rotation, 1.2, location)
					var b := pose.basis.orthonormalized()
					var beyond := Vector3(direction.x, 0, direction.y)
					good = good and pose.basis.determinant() > 0.0 and is_equal_approx(pose.basis.get_scale().x, 1.2) and absf(pose.origin.y - 5.0) < 0.35
					if location == S.SLOPE_UPRIGHT:
						good = good and b.y.is_equal_approx(Vector3.UP) and b.z.dot(beyond) > cos(deg_to_rad(28.5))
						good = good and (rotation != 0.0 or b.z.dot(beyond) > 0.99)
					else:
						good = good and b.z.dot(Vector3(direction.x * incline, 1.0, direction.y * incline).normalized()) > 0.95 and b.y.y > 0.4
			t.free()
		_check(good, "Gradient %.1f in eight directions: the front faces away from the slope" % incline)
	var t := TerrainWorld.new()
	t.data = TerrainData.create_new(64)
	var flat_amount := t._objects.pose_at_slope(Vector2.ZERO, 1.0, 1.0, S.SLOPE_CLINGING).basis
	var stands := t._objects.pose_at_slope(Vector2.ZERO, 1.0, 1.0, S.SLOPE_UPRIGHT).basis
	_check(flat_amount.is_finite() and flat_amount.z.is_equal_approx(Vector3.UP) and stands.is_finite() and stands.y.is_equal_approx(Vector3.UP), "Valid on level ground too")
	t.free()


func _check_world() -> void:
	print("In the scene")
	var d := _slope(3.0)
	d.types.assign([_type("9a_slope_pine")])
	d.objects.assign([PackedFloat32Array([0, 0, 0, 1, 1, 0])])
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	await physics_frame
	await physics_frame
	var space := t.get_world_3d().direct_space_state
	# Aimed horizontally at the trunk, which stands a bit in front of the wall.
	var ask := PhysicsRayQueryParameters3D.create(Vector3(0.75, 6.0, 5), Vector3(0.75, 6.0, -5))
	var hit := space.intersect_ray(ask)
	_check(not hit.is_empty() and absf(hit.position.z) < 0.6, "The trunk has its collision in front of the wall")
	var previous := t._objects.pose_at_slope(Vector2.ZERO, 0.0, 1.0, S.SLOPE_UPRIGHT)
	t.apply_state(_paint(_brush(W.RAISE, 6.0), d, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]).following)
	var block: Node3D = t._objects.nodes.filter(func(o: Node3D) -> bool: return o != null)[0]
	var mm := (block.find_children("*", "MultiMeshInstance3D", true, false)[0] as MultiMeshInstance3D).multimesh
	_check(mm.instance_count == 1 and t._objects.pose_at_slope(Vector2.ZERO, 0.0, 1.0, S.SLOPE_UPRIGHT).origin.y > previous.origin.y + 0.2, "If the slope is reshaped, the tree moves with it")
	t.free()
	var path := "user://test_slope_plants.res"
	ResourceSaver.save(d, path, ResourceSaver.FLAG_COMPRESS)
	var create_new := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainData
	_check(create_new.types[0].location == S.SLOPE_UPRIGHT and create_new.objects == d.objects, "Saving and loading")
	_check(_type("3_broadleaf_tree").location == S.GROUND and not _type("1_hedge").at_slope(), "Existing types still stand on the ground")
	DirAccess.remove_absolute(path)
