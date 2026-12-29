extends "res://tests/test_terrain.gd"
## Checks the invisible occluder that lets hills hide what lies behind them.
## Usage: godot --headless --path . --script res://tests/test_occlusion.gd


func _run() -> void:
	_check_obstacle()
	await _check_switch()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _mountains(size: int) -> TerrainData:
	var d := TerrainData.create_new(size)
	var r := FastNoiseLite.new()
	r.seed = 5
	r.frequency = 0.02
	var n := d.points()
	for i in d.heights.size():
		d.heights[i] = r.get_noise_2d(i % n * 0.5, i / n * 0.5) * 25.0
	# Plus a vertical cliff and a narrow gorge, the hardest cases.
	var p := _brush(W.PLATEAU, 10.0)
	p.step_height = 8.0
	_paint(p, d, [Vector2(5, 5)])
	for z in range(0, n):
		d.heights[z * n + 41] -= 12.0
	return d


## How far the occluder sticks out above the ground anywhere. Negative: below it everywhere.
func _overhang(d: TerrainData, shape: ArrayOccluder3D) -> float:
	var e := shape.vertices
	var k := shape.indices
	var worst_item := -INF
	for i in range(0, k.size(), 3):
		for a: Vector3 in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.5, 0, 0.5), Vector3(0.34, 0.33, 0.33), Vector3(0.6, 0.2, 0.2), Vector3(0.2, 0.6, 0.2)]:
			var pos := e[k[i]] * a.x + e[k[i + 1]] * a.y + e[k[i + 2]] * a.z
			worst_item = maxf(worst_item, pos.y - d.height_at(Vector2(pos.x, pos.z)))
	return worst_item


func _check_obstacle() -> void:
	print("Occluder")
	var d := _mountains(128)
	var v := TerrainWorld.Occluder.new()
	v.build(d)
	var shape := v.occluder as ArrayOccluder3D
	var high := _overhang(d, shape)
	_check(high < 0.0, "Does not stick out of the ground anywhere (%.2f m below)" % -high)
	var box := AABB(shape.vertices[0], Vector3.ZERO)
	for e in shape.vertices:
		box = box.expand(e)
	_check(is_equal_approx(box.size.x, 128.0) and is_equal_approx(box.size.z, 128.0) and shape.indices.size() / 3 == 64 * 64 * 2, "Covers the whole map")

	# After a brush stroke the changed area is enough.
	for drop: Array in [[W.LOWER, Vector2(-20, 14)], [W.RAISE, Vector2(63, -63)], [W.LOWER, Vector2(-64, 64)]]:
		var previous := d.heights.duplicate()
		_paint(_brush(drop[0], 6.0), d, [drop[1], drop[1], drop[1]])
		var n := d.points()
		var of := Vector2i(n, n)
		var until := Vector2i(-1, -1)
		for i in previous.size():
			if previous[i] != d.heights[i]:
				of = of.min(Vector2i(i % n, i / n))
				until = until.max(Vector2i(i % n, i / n))
		v.build(d, Rect2i(of, until - of + Vector2i.ONE))
		var whole := TerrainWorld.Occluder.new()
		whole.build(d)
		_check(v.occluder.vertices == whole.occluder.vertices and _overhang(d, v.occluder) < 0.0, "Stroke at %s: partial rebuild equals the full one" % drop[1])
		whole.free()
	v.build(TerrainData.create_new(64))
	_check(v.occluder == null, "Flat maps need none")
	v.free()


func _check_switch() -> void:
	print("Setting")
	var project_dir: bool = ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false)
	var t := TerrainWorld.new()
	t.data = _mountains(64)
	root.add_child(t)
	_check(t._occluder == null and root.use_occlusion_culling == project_dir, "Without the setting nothing changes")
	t.hills_occlude = true
	_check(t._occluder.occluder != null and root.use_occlusion_culling, "Switching it on is enough, the project setting is not needed")
	var old: PackedVector3Array = t._occluder.occluder.vertices
	t.apply_state(_paint(_brush(W.LOWER, 8.0), t.data, [Vector2(3, 3), Vector2(3, 3)]).following)
	_check(t._occluder.occluder.vertices != old and _overhang(t.data, t._occluder.occluder) < 0.0, "Follows changes to the ground")
	t.rebuild()
	_check(t._occluder != null and t._occluder.occluder != null and t.find_children("*", "OccluderInstance3D", true, false).size() <= 1, "Survives a full rebuild")
	var second_item := TerrainWorld.new()
	second_item.data = _mountains(64)
	second_item.hills_occlude = true
	root.add_child(second_item)
	t.hills_occlude = false
	_check(t._occluder == null and root.use_occlusion_culling, "Switching one map off leaves the other alone")
	root.remove_child(second_item)
	_check(root.use_occlusion_culling == project_dir, "Without a map the project setting applies again")
	root.add_child(second_item)
	await process_frame
	_check(root.use_occlusion_culling, "When the map comes back, it continues")
	second_item.free()
	t.free()
