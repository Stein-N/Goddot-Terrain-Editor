extends "res://tests/test_terrain.gd"
## Checks roads and walls attached to a TerrainConnector, and roads with an irregular edge. Dragging and
## undoing in the editor itself cannot be checked here.
## Usage: godot --headless --path . --script res://tests/test_connector.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")


func _run() -> void:
	_check_pose()
	_check_snapping()
	_check_line_update()
	_check_wall()
	_check_detaching()
	_check_package()
	_check_irregular()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _road(d: TerrainData, positions: Array, more := {}) -> void:
	var p := Brush.new()
	p.active_tool = Brush.Tool.ROAD
	p.radius = 1.5
	p.ground = TerrainData.Ground.DIRT
	for what: String in more:
		p.set(what, more[what])
	p.begin(d, positions[0])
	p.line(PackedVector2Array(positions))
	p.finish()


func _pose(pos: Vector2, direction: Vector2, height := 0.0) -> Dictionary:
	return { pos = pos, direction = direction, height = height }


## A road whose start is attached to "Haus/Tuer".
func _at_door(d: TerrainData, height := 0.0) -> void:
	var layers_list: Array[Dictionary] = [_pose(Vector2(-10, 0), Vector2.DOWN, height), {}]
	var e := Lines.snapped_in(PackedVector2Array([Vector2(-10.6, 0.4), Vector2(-6, 4), Vector2(0, 8), Vector2(8, 9), Vector2(20, 8)]), layers_list, false)
	_road(d, Array(e.path), { connector = PackedStringArray(["House/Door", ""]), directions = e.directions, ends_height = Vector2(height, INF) })


func _check_pose() -> void:
	print("Position and kinds")
	var t := Node3D.new()
	t.position = Vector3(100, 5, 0)
	root.add_child(t)
	var v := TerrainConnector.new()
	v.position = Vector3(110, 6, 3)
	v.rotation.y = PI / 2.0
	root.add_child(v)
	var pose := v.pose_on(t)
	_check(pose.pos.is_equal_approx(Vector2(10, 3)) and pose.direction.is_equal_approx(Vector2(-1, 0)) and is_equal_approx(pose.height, 1.0), "Position, direction and height are relative to the map %s" % pose)
	v.rotation = Vector3(PI / 2.0, 0, 0)
	_check(v.pose_on(t).direction == Vector2.ZERO, "A vertical arrow gives no direction")
	_check(v.get_child_count(true) == 0, "There is no arrow in the game")
	var A := TerrainConnector.Kind
	for drop: Array in [["2b_brick_wall", A.WALL], ["2_fence", A.WALL], ["1_hedge", A.HEDGE], ["6_jetty", A.JETTY], ["6a_wooden_bridge", A.BRIDGE]]:
		_check(TerrainConnector.kind_of(_type(drop[0])) == drop[1], "%s docks correctly" % drop[0])
	_check(TerrainConnector.kind_of(null) == A.ROAD, "Road too")
	t.free()
	v.free()


func _check_snapping() -> void:
	print("Snapping")
	var d := TerrainData.create_new(64)
	_at_door(d, 0.5)
	var l := d.lines[0]
	var path := l.path_course()
	_check(l.points[0] == Vector2(-10, 0) and l.has_connector(0) and not l.has_connector(1), "The start sits exactly on the connector, the end is free")
	_check(absf((path[2] - path[0]).angle_to(Vector2.DOWN)) < 0.25, "It sets off in the direction of the arrow")
	_check(absf(d.height_at(Vector2(-10, 0)) - 0.5) < 0.05 and absf(d.height_at(Vector2(8, 9))) < 0.02, "In front of the door it is at the door's height (%.2f), farther away on the ground" % d.height_at(Vector2(-10, 0)))
	var layers_list: Array[Dictionary] = [_pose(Vector2(-10, 0), Vector2.UP), {}]
	var straight := Lines.snapped_in(PackedVector2Array([Vector2(-9, 1), Vector2(10, 5)]), layers_list, true)
	_check(straight.path == PackedVector2Array([Vector2(-10, 0), Vector2(10, 5)]), "A straight line stays straight")
	var way := Lines.snapped_in(PackedVector2Array([Vector2(-10, 1), Vector2(-10, 8), Vector2(-10, 20)]), layers_list, false)
	_check(way.directions[0] == Vector2.ZERO, "If the arrow points backwards, it makes no U-turn")


func _check_line_update() -> void:
	print("Following")
	var d := TerrainData.create_new(64)
	var empty := d.ground_a.duplicate()
	_at_door(d, 0.5)
	var heights := d.heights.duplicate()
	var ground := d.ground_a.duplicate()
	var l := d.lines[0]
	var free_slot := l.points[-1]
	var create_new := _pose(Vector2(-16, -8), Vector2.RIGHT, 0.3)
	_check(not Lines.is_slipped(l, 0, _pose(Vector2(-10, 0), Vector2.DOWN, 0.5)) and Lines.is_slipped(l, 0, create_new), "Notices whether the connector has moved")
	var layers_list: Array[Dictionary] = [create_new, {}]
	var e := Lines.change(d, 0, Lines.redrawn(l, layers_list))
	var afterwards := d.lines[0]
	_check(afterwards.points[0] == create_new.pos and afterwards.points[-1] == free_slot and afterwards.connector[0] == "House/Door", "The start moves along, the free end stays")
	_check(not Lines.is_slipped(afterwards, 0, create_new), "After that there is nothing left to update")
	_check(d.ground_at(create_new.pos) == TerrainData.Ground.DIRT and d.ground_at(Vector2(-10, 0)) != TerrainData.Ground.DIRT and absf(d.height_at(Vector2(-10, 0))) < 0.02, "The ground comes back at the old position")
	d.write(e.previous)
	_check(d.heights == heights and d.ground_a == ground and d.lines[0] == l, "Undo")
	d.write(e.following)
	_check(d.lines[0].points[0] == create_new.pos, "Redo")
	Lines.change(d, 0, null)
	_check(d.ground_a == empty, "Deleting leaves nothing behind")
	# Both ends are attached, only one moves.
	_road(d, [Vector2(-10, 0), Vector2(0, 0), Vector2(10, 0)], { connector = PackedStringArray(["A", "B"]), directions = PackedVector2Array([Vector2.RIGHT, Vector2.LEFT]), ends_height = Vector2.ZERO })
	layers_list = [{}, _pose(Vector2(14, 6), Vector2.UP)]
	Lines.change(d, 0, Lines.redrawn(d.lines[0], layers_list))
	_check(d.lines[0].points[0] == Vector2(-10, 0) and d.lines[0].points[-1] == Vector2(14, 6) and d.lines[0].has_connector(0) and d.lines[0].has_connector(1), "Between two houses the other end stays attached")


func _check_wall() -> void:
	print("Wall at the gate")
	var d := TerrainData.create_new(64)
	var p := _row(_type("2b_brick_wall"), 1.0)
	p.connector = PackedStringArray(["", "Tor/Left"])
	p.directions = PackedVector2Array([Vector2.ZERO, Vector2.LEFT])
	p.begin(d, Vector2(-20, 5))
	p.line(PackedVector2Array([Vector2(-20, 5), Vector2(-10, 5), Vector2(0, 0)]))
	p.finish()
	var l := d.lines[0] if d.lines else null
	_check(l != null and l.has_connector(1) and l.points[-1].distance_to(Vector2.ZERO) < 0.01, "A wall attaches to the connector too")
	var layers_list: Array[Dictionary] = [{}, _pose(Vector2(6, -4), Vector2.LEFT)]
	Lines.change(d, 0, Lines.redrawn(l, layers_list))
	var parts := d.lines[0].objects
	var last_package: PackedFloat32Array = parts.slice(parts.size() - TerrainData.STEP_SIZE)
	_check(d.lines[0].points[-1] == Vector2(6, -4) and Vector2(last_package[0], last_package[1]).distance_to(Vector2(6, -4)) < 1.2 and d.lines[0].has_connector(1), "And follows")


func _check_detaching() -> void:
	print("Detaching and connecting")
	var d := TerrainData.create_new(64)
	_at_door(d)
	var l := d.lines[0]
	var points := l.points.duplicate()
	points[-1] += Vector2(0, 4)
	_check(Lines.modified(l, points, {}).has_connector(0), "Moving the other end detaches nothing")
	points[0] += Vector2(3, 0)
	var free_slot := Lines.modified(l, points, {})
	_check(not free_slot.has_connector(0) and free_slot.connector.is_empty() and free_slot.settings[&"ends_height"] == Lines.FREE_SLOT and l.has_connector(0), "Pulling it away detaches the line")
	_road(d, [Vector2(30, 8), Vector2(22, 8)], { connector = PackedStringArray(["Tower", ""]), directions = PackedVector2Array([Vector2.LEFT, Vector2.ZERO]), ends_height = Vector2(0.2, INF) })
	Lines.connect_to(d, 0, 1)
	_check(d.lines.size() == 1 and d.lines[0].connector == PackedStringArray(["House/Door", "Tower"]) and is_equal_approx(d.lines[0].settings[&"ends_height"].y, 0.2), "When connecting, both outer ends stay attached")


func _check_package() -> void:
	print("Trip to the tablet and back")
	var d := TerrainData.create_new(64)
	_at_door(d, 0.5)
	var back := Package._build_map(bytes_to_var(var_to_bytes(Package._read_map(d))), Package.all_types([d] as Array[TerrainData]))
	_check(back.error == "" and back.data.lines[0].connector == d.lines[0].connector and back.data.lines[0].directions == d.lines[0].directions and back.data.lines[0].settings == d.lines[0].settings, "The connection is kept %s" % back.error)


## Width of the road at each section across it.
func _widths(d: TerrainData) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for x in range(-20, 21):
		var amount := 0
		for z in range(-24, 25):
			amount += int(d.ground_at(Vector2(x, z * 0.25)) == TerrainData.Ground.DIRT)
		out.append(amount * 0.25)
	return out


func _variation_amount(widths: PackedFloat32Array) -> float:
	var s := widths.duplicate()
	s.sort()
	return s[-1] - s[0]


func _check_irregular() -> void:
	print("Irregular roads")
	var positions := [Vector2(-24, 0), Vector2(0, 0), Vector2(24, 0)]
	var maps := {}
	for value: float in [0.0, 0.4, 1.0]:
		var d := TerrainData.create_new(64)
		_road(d, positions, { irregular = value, radius = 2.0 })
		maps[value] = d
	var smooth_surface := _widths(maps[0.0])
	var half := _widths(maps[0.4])
	var full := _widths(maps[1.0])
	_check(_variation_amount(smooth_surface) <= 0.25 and _variation_amount(half) > 0.5 and _variation_amount(full) > _variation_amount(half), "The width varies by %.2f, %.2f and %.2f m" % [_variation_amount(smooth_surface), _variation_amount(half), _variation_amount(full)])
	var slim := full.duplicate()
	slim.sort()
	_check(slim[0] > 0.5, "It never breaks off (narrowest spot %.2f m)" % slim[0])
	var d: TerrainData = maps[1.0]
	var previous := d.ground_a.duplicate()
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, {}))
	_check(d.ground_a == previous, "Drawn again, the same edge comes out")
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"irregular_shape": 7 }))
	_check(d.ground_a != previous, "A different number gives a different one")
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, { &"irregular": 0.0 }))
	_check(d.ground_a == maps[0.0].ground_a, "Set to 0 it is smooth again, without remains")
	Lines.change(d, 0, null)
	_check(d.ground_a == TerrainData.create_new(64).ground_a, "Deleting leaves nothing behind")
	# Roads from earlier do not know the value.
	_road(d, positions)
	d.lines[0].settings.erase(&"irregular")
	d.lines[0].settings.erase(&"irregular_shape")
	d.lines[0].settings.erase(&"ends_height")
	previous = d.ground_a.duplicate()
	Lines.change(d, 0, Lines.modified(d.lines[0], d.lines[0].points, {}))
	_check(d.ground_a == previous, "Old roads stay as they are")
