extends "res://tests/test_terrain.gd"
## Checks the "Fit ground" button for buildings.
## Usage: godot --headless --path . --script res://tests/test_building_site.gd

const BuildingSite := preload("res://addons/terrain_editor/terrain_building_site.gd")


func _run() -> void:
	_check_slope()
	_check_shapes()
	_check_several()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


## A slope of 14 degrees, tall grass and foliage everywhere.
func _new_slope() -> TerrainWorld:
	var d := TerrainData.create_new(64)
	for i in d.heights.size():
		d.heights[i] = (i % 129) * 0.125 - 8.0
	for i in d.heights.size():
		d.ground_b[i * 4 + 3] = 255
	var dense := PackedByteArray()
	dense.resize(d.heights.size())
	dense.fill(200)
	d.foliage_types = [TerrainFoliageType.new()] as Array[TerrainFoliageType]
	d.foliage = [dense] as Array[PackedByteArray]
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	return t


func _box(parents: Node3D, size: Vector3, pos: Vector3) -> void:
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	(m.mesh as BoxMesh).size = size
	m.position = pos
	parents.add_child(m)


func _house(t: TerrainWorld, pos: Vector3) -> Node3D:
	var h := Node3D.new()
	h.position = pos
	t.get_parent().add_child(h)
	return h


func _check_slope() -> void:
	print("House on a slope")
	var t := _new_slope()
	var d := t.data
	var tree := _type("3_broadleaf_tree")
	var hedge := _type("1_hedge")
	for type: TerrainObjectType in [tree, hedge]:
		var p := _brush(W.ROW, 1.0)
		p.type = type
		p.spacing = 2.0
		_drag(p, d, Vector2(-12, 1 if type == tree else -1), Vector2(12, 1 if type == tree else -1))
	var trees := d.objects[0].size() / 6
	var hedges := d.objects[1].size() / 6
	var house := _house(t, Vector3(0, 0.4, 0))
	_box(house, Vector3(8, 4, 6), Vector3(0, 1.5, 0)) # The foundation reaches 50 cm below the floor.
	_box(house, Vector3(14, 0.3, 12), Vector3(0, 4, 0)) # The roof has a wide overhang.
	var old := d.total()
	var e := BuildingSite.fit_to_ground(t, [house] as Array[Node3D])
	t.refresh(e.region, e.layers_mask)
	var tilted := 0.0
	for x in range(-4, 5):
		for z in range(-3, 4):
			tilted = maxf(tilted, absf(d.height_at(Vector2(x, z)) - 0.37))
	_check(e.amount == 1 and tilted < 0.001, "Level below the house, 3 cm under the floor (%.4f m uneven)" % tilted)
	var steep := 0.0
	for i in range(1, 60):
		for r: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			steep = maxf(steep, absf(d.height_at(r * i * 0.25) - d.height_at(r * (i + 1) * 0.25)) / 0.25)
	_check(steep < 1.0, "Flatter than 45 degrees all around (%.2f)" % steep)
	_check(d.height_at(Vector2(16, 0)) == old.heights[64 * 129 + 96] and d.height_at(Vector2(0, 14)) == old.heights[92 * 129 + 64], "Further away the slope stays untouched")
	_check(not d.grass_at(Vector2.ZERO) and not d.grass_at(Vector2(4.5, 0)) and d.grass_at(Vector2(6.5, 0)), "Grass only gives way on the site, not under the roof overhang")
	_check(d.foliage[0][64 * 129 + 64] == 0 and d.foliage[0][64 * 129 + 90] == 200, "So does foliage")
	_check(d.objects[0].size() / 6 < trees and d.objects[0].size() > 0 and d.objects[1].size() / 6 == hedges, "Trees give way, the hedge stays (%d of %d trees)" % [d.objects[0].size() / 6, trees])
	_check(house.position == Vector3(0, 0.4, 0), "The house stays where it is")
	t.apply_state(e.previous)
	_check(d.heights == old.heights and d.ground_b == old.ground_b and d.foliage == old.foliage and d.objects == old.objects, "Undo restores everything")
	t.apply_state(e.following)
	_check(absf(d.height_at(Vector2.ZERO) - 0.37) < 0.001 and not d.grass_at(Vector2.ZERO), "Redo")
	var finished := d.heights.duplicate()
	BuildingSite.fit_to_ground(t, [house] as Array[Node3D])
	_check(d.heights == finished, "Pressing again changes nothing more")
	house.free()
	t.free()


func _check_shapes() -> void:
	print("Footprints")
	var t := _new_slope()
	var d := t.data
	# An L of two wings, rotated by 30 degrees: the inner corner is not part of it.
	var house := _house(t, Vector3(0, 0, 0))
	house.rotation.y = deg_to_rad(30.0)
	_box(house, Vector3(12, 3, 4), Vector3(0, 1.5, 0))
	_box(house, Vector3(4, 3, 12), Vector3(-4, 1.5, 8))
	BuildingSite.fit_to_ground(t, [house] as Array[Node3D])
	var pos := func(x: float, z: float) -> Vector2:
		var p := house.to_global(Vector3(x, 0, z))
		return Vector2(p.x, p.z)
	_check(not d.grass_at(pos.call(5, 0)) and not d.grass_at(pos.call(-4, 12)) and d.grass_at(pos.call(3, 8)), "Rotated L: both wings clear, grass keeps growing in the yard")
	house.free()
	t.free()

	# Four walls without a floor.
	t = _new_slope()
	d = t.data
	house = _house(t, Vector3(0, 0, 0))
	for w: Array in [[Vector3(8, 3, 0.2), Vector3(0, 1.5, 4)], [Vector3(8, 3, 0.2), Vector3(0, 1.5, -4)], [Vector3(0.2, 3, 8), Vector3(4, 1.5, 0)], [Vector3(0.2, 3, 8), Vector3(-4, 1.5, 0)]]:
		_box(house, w[0], w[1])
	BuildingSite.fit_to_ground(t, [house] as Array[Node3D])
	_check(not d.grass_at(Vector2.ZERO) and absf(d.height_at(Vector2(2, 2)) + 0.03) < 0.001, "Four walls without a floor: level and clear inside too")
	house.free()
	t.free()

	# Origin in the middle of the model: then the bottom edge counts.
	t = _new_slope()
	house = _house(t, Vector3(0, 2.5, 0))
	_box(house, Vector3(4, 5, 4), Vector3.ZERO)
	BuildingSite.fit_to_ground(t, [house] as Array[Node3D])
	_check(absf(t.data.height_at(Vector2.ZERO) + 0.03) < 0.001, "If the origin is in the middle, the bottom edge counts")
	house.free()

	# On a moved, rotated terrain.
	t.free()
	t = _new_slope()
	t.position = Vector3(100, 5, -40)
	t.rotation.y = 1.0
	house = _house(t, t.to_global(Vector3(3, 0.5, -6)))
	_box(house, Vector3(4, 3, 4), Vector3(0, 1.5, 0))
	BuildingSite.fit_to_ground(t, [house] as Array[Node3D])
	_check(absf(t.data.height_at(Vector2(3, -6)) - 0.47) < 0.001, "Moved and rotated terrain")
	house.free()

	var high := _house(t, t.to_global(Vector3(0, 20, 0)))
	_box(high, Vector3(4, 3, 4), Vector3(0, 1.5, 0))
	var broad := _house(t, Vector3(900, 0, 0))
	_box(broad, Vector3(4, 3, 4), Vector3.ZERO)
	var empty := _house(t, t.global_position)
	var previous := t.data.heights.duplicate()
	var e := BuildingSite.fit_to_ground(t, [high, broad, empty] as Array[Node3D])
	_check(e.amount == 0 and e.hint.contains("above the ground") and t.data.heights == previous, "Far above the ground, beside it or without a model: nothing happens (%s)" % e.hint)
	high.free()
	broad.free()
	empty.free()
	t.free()


func _check_several() -> void:
	print("Several houses")
	var t := _new_slope()
	var a := _house(t, Vector3(-4, -0.5, 0))
	_box(a, Vector3(5, 3, 5), Vector3(0, 1.5, 0))
	var b := _house(t, Vector3(4, 0.8, 0))
	_box(b, Vector3(5, 3, 5), Vector3(0, 1.5, 0))
	var clock_time := Time.get_ticks_msec()
	var e := BuildingSite.fit_to_ground(t, [a, b] as Array[Node3D])
	clock_time = Time.get_ticks_msec() - clock_time
	var d := t.data
	var level := true
	for x in [-2, 0, 2]:
		for z in [-2, 0, 2]:
			level = level and absf(d.height_at(Vector2(-4 + x, z)) + 0.53) < 0.01 and absf(d.height_at(Vector2(4 + x, z)) - 0.77) < 0.01
	_check(e.amount == 2 and level, "Two close together both stand level at their own height (%d ms)" % clock_time)
	a.free()
	b.free()
	t.free()
