extends "res://tests/test_terrain.gd"
## Checks lakes, rivers and jetties.
## Usage: godot --headless --fixed-fps 60 --path . --script res://tests/test_water.gd

const EMPTY := TerrainData.NO_WATER
const Rocks := preload("res://addons/terrain_editor/terrain_rocks.gd")


func _run() -> void:
	_check_lake()
	_check_river()
	_check_falls()
	_check_transition()
	_check_fall_edge()
	await _check_rocks()
	_check_files()
	await _check_walking_on_shore()
	_measure_water()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check_lake() -> void:
	print("Lake")
	var d := TerrainData.create_new(64)
	var stroke := _paint(_brush(W.LAKE, 6.0), d, [Vector2.ZERO, Vector2(4, 0)])
	_check(is_equal_approx(d.water_at(Vector2.ZERO), -0.2) and is_equal_approx(d.height_at(Vector2.ZERO), -1.7), "Water stands just below the shore, 1.5 m deep")
	_check(d.water_at(Vector2(-7, 0)) == EMPTY and d.height_at(Vector2(-9, 0)) == 0.0, "Outside it stays dry and level")
	_check(d.ground_at(Vector2(-5.8, 0)) == B.SAND, "There is sand all around the lake")
	var heights := d.heights.duplicate()
	var water := d.water.duplicate()
	d.write(stroke.previous)
	_check(d.water_at(Vector2.ZERO) == EMPTY and d.heights == TerrainData.create_new(64).heights, "Undo makes lake and basin disappear")
	d.write(stroke.following)
	_check(d.heights == heights and d.water == water, "Redo brings both back")
	_paint(_brush(W.LAKE, 4.0), d, [Vector2(6, 0), Vector2(14, 0)])
	_check(is_equal_approx(d.water_at(Vector2(14, 0)), -0.2) and d.height_at(Vector2(6, 0)) < -1.5, "Starting in the water enlarges the lake at the same height")
	var p := _brush(W.LAKE, 3.0)
	p.reverse = true
	_paint(p, d, [Vector2(14, 0)])
	_check(d.water_at(Vector2(14, 0)) == EMPTY and d.height_at(Vector2(14, 0)) >= -0.01 and d.water_at(Vector2.ZERO) > EMPTY, "Shift fills in only the circle")

	d = TerrainData.create_new(64)
	for i in 6:
		_paint(_brush(W.RAISE, 12.0), d, [Vector2(6, 0)])
	_paint(_brush(W.LAKE, 5.0), d, [Vector2.ZERO])
	var open := 0
	for i in 64:
		var pos := Vector2.from_angle(i * TAU / 64.0) * 5.05
		if d.water_at(pos) > EMPTY:
			open += 1
	_check(open == 0, "Even on a slope the lake is enclosed by its shore all around")


func _check_river() -> void:
	print("River")
	var d := TerrainData.create_new(64)
	_plateau(d, Vector2(-20, 0), 8.0)
	_paint(_brush(W.LAKE, 6.0), d, [Vector2(20, 0)])
	# Drawn from bottom to top: the flow direction must not depend on it.
	_drag(_brush(W.RIVER, 2.0), d, Vector2(20, 0), Vector2(-20, 0))
	var uphill := 0.0
	var dry := 0
	var last_item := INF
	for i in range(-38, 40):
		var w := d.water_at(Vector2(i * 0.5, 0))
		if w == EMPTY:
			dry += 1
		else:
			uphill = maxf(uphill, w - last_item)
			last_item = w
	_check(dry == 0, "The river is wet all the way from the source to the lake")
	_check(uphill < 0.001 and d.water_at(Vector2(-18, 0)) > 1.5, "From the plateau it only flows downwards (from %.1f m)" % d.water_at(Vector2(-18, 0)))
	_check(is_equal_approx(d.water_at(Vector2(20, 3)), -0.2), "The water level of the lake stays unchanged")


var _splinters := 0


func _visible_falls(d: TerrainData) -> int:
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var mesh := t._falls.mesh
	var tris := mesh.get_faces().size() / 3 if mesh else 0
	# The water surface itself must not be steep anywhere, otherwise splinters stick out next to the fall.
	for patch_area in t._water.surfaces:
		if patch_area.mesh:
			var f := patch_area.mesh.get_faces()
			for i in range(0, f.size(), 3):
				var high := maxf(f[i].y, maxf(f[i + 1].y, f[i + 2].y)) - minf(f[i].y, minf(f[i + 1].y, f[i + 2].y))
				if high > 0.5:
					_splinters += 1
	t.free()
	return tris


func _check_course(d: TerrainData, a: Vector2, b: Vector2, what: String) -> void:
	var uphill := 0.0
	var dry := 0
	var last_item := INF
	var steps := int(a.distance_to(b) / 0.5)
	for i in steps + 1:
		var w := d.water_at(a.lerp(b, i / float(steps)))
		if w == EMPTY:
			dry += 1
		else:
			uphill = maxf(uphill, w - last_item)
			last_item = w
	_check(dry == 0 and uphill < 0.01, "%s: wet all the way, never uphill (dry %d, uphill %.2f)" % [what, dry, uphill])


func _check_falls() -> void:
	print("Waterfalls")
	for height: float in [2.0, 6.0]:
		var d := TerrainData.create_new(64)
		var p := _brush(W.PLATEAU, 9.0)
		p.angular = true
		p.step_height = height
		_paint(p, d, [Vector2(-15, 0)])
		var dry := d.total()
		var stroke := _drag(_brush(W.RIVER, 2.0), d, Vector2(-20, 0), Vector2(20, 0))
		_check_course(d, Vector2(-19, 0), Vector2(19, 0), "Cliff %.0f m" % height)
		_check(d.falls.size() == 4 and _visible_falls(d) > 0, "Cliff %.0f m: exactly one waterfall" % height)
		_check(is_equal_approx(d.water_at(Vector2(-8, 0)), height - 0.2) and is_equal_approx(d.water_at(Vector2(-4, 0)), -0.2), "Cliff %.0f m: the water is level above and below" % height)
		var following := d.total()
		d.write(stroke.previous)
		_check(d.falls.is_empty() and d.heights == dry.heights, "Undo restores the cliff")
		d.write(stroke.following)
		_check(d.falls == following.falls and d.water == following.water, "Redo brings the waterfall back")
		_drag(_brush(W.RIVER, 2.0), d, Vector2(20, 0), Vector2(-20, 0))
		_check(d.falls.size() == 4, "Drawing over it does not double it, not even from bottom to top")
		p = _brush(W.LAKE, 5.0)
		p.reverse = true
		_paint(p, d, [Vector2(-3, 0)])
		_check(_visible_falls(d) == 0, "Filling in makes it disappear")

	_check(_splinters == 0, "No water splinters stick out next to the falls (%d)" % _splinters)
	# Cliff diagonal to the river.
	var d := TerrainData.create_new(64)
	for i in 129:
		for k in 129:
			d.heights[i * 129 + k] = 3.0 if k + i * 0.7 < 110 else 0.0
	_drag(_brush(W.RIVER, 2.5), d, Vector2(-20, 0), Vector2(20, 0))
	_check_course(d, Vector2(-19, 0), Vector2(19, 0), "Diagonal cliff")
	var crosswise := TerrainData.right_of(Vector2(d.falls[0], d.falls[1]), Vector2(d.falls[2], d.falls[3]))
	_check(d.falls.size() == 4 and crosswise.dot(Vector2(1, 0.7).normalized()) > 0.97, "Diagonal cliff: the fall follows its course")

	# Long steep slope, 55 degrees over 8 m, and a gentle hill.
	for drop: Array in [[1.43, "Steep slope", true], [0.4, "Gentle slope", false]]:
		d = TerrainData.create_new(64)
		for i in 129:
			for k in 129:
				d.heights[i * 129 + k] = clampf((8.0 - (k * 0.5 - 32.0 + 4.0)) * drop[0], 0.0, 8.0 * drop[0])
		_drag(_brush(W.RIVER, 2.0), d, Vector2(-20, 0), Vector2(20, 0))
		_check_course(d, Vector2(-19, 0), Vector2(19, 0), drop[1])
		_check((d.falls.size() / 4 >= 2) == drop[2] and (d.falls.is_empty() != drop[2]), "%s: %d Wasserfaelle" % [drop[1], d.falls.size() / 4])


func _check_files() -> void:
	print("Size and saving")
	var d := TerrainData.create_new(64)
	_paint(_brush(W.LAKE, 6.0), d, [Vector2(5, 5)])
	d.write(d.in_size(128))
	_check(d.is_valid() and is_equal_approx(d.water_at(Vector2(5, 5)), -0.2), "Changing the map size keeps water")
	var path := "user://test_water.res"
	ResourceSaver.save(d, path, ResourceSaver.FLAG_COMPRESS)
	var e: TerrainData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(e.water == d.water, "Loads unchanged")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Lets a character walk in one direction and returns its last position.
func _walk_to(start: Vector3, direction: Vector3, beats: int, jumps := false) -> Vector3:
	var k := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.3
	shape.shape.height = 1.6
	shape.position.y = 0.8
	k.add_child(shape)
	k.position = start
	k.floor_snap_length = 0.3
	root.add_child(k)
	_terrain.player = k
	for i in beats:
		await physics_frame
		var y := k.velocity.y - 18.0 / 60.0
		if jumps and k.is_on_floor():
			y = 6.0
		k.velocity = direction * 4.0 + Vector3.UP * y
		k.move_and_slide()
	var end_point := k.position
	_terrain.player = null
	k.queue_free()
	return end_point


var _terrain: TerrainWorld


func _build(d: TerrainData) -> void:
	if _terrain:
		_terrain.queue_free()
	_terrain = TerrainWorld.new()
	_terrain.data = d
	root.add_child(_terrain)
	for i in 6:
		await physics_frame


func _check_walking_on_shore() -> void:
	print("Walking at the water")
	var d := TerrainData.create_new(64)
	_paint(_brush(W.LAKE, 6.0), d, [Vector2.ZERO])
	_drag(_row(_type("6_jetty"), 1.0), d, Vector2(-8, 3), Vector2(8, 3))
	await _build(d)
	var events := { pure = 0, outward = 0 }
	_terrain.water_entered.connect(func() -> void: events.pure += 1)
	_terrain.water_exited.connect(func() -> void: events.outward += 1)
	var e: Vector3 = await _walk_to(Vector3(-12, 0.1, -1), Vector3.RIGHT, 300)
	_check(e.x < -4.0 and e.y > -0.6, "The shore is the end of the way (x = %.1f, y = %.1f)" % [e.x, e.y])
	e = await _walk_to(Vector3(-12, 0.1, -1), Vector3.RIGHT, 300, true)
	_check(Vector2(e.x, e.z).length() > 5.2, "Even with jumping (%.1f m to the middle)" % Vector2(e.x, e.z).length())
	e = await _walk_to(Vector3(0, -1.5, -1), Vector3.LEFT, 200)
	_check(e.x < -7.0 and e.y > -0.1, "You can get out of the water (x = %.1f)" % e.x)
	events.pure = 0
	events.outward = 0
	_check(is_equal_approx(_terrain.length_of(_type("6_jetty")), 1.0), "The jetty follows the long axis that was set")
	e = await _walk_to(Vector3(-12, 0.1, 3), Vector3.RIGHT, 360)
	_check(e.x > 9.0 and events.pure == 0, "The jetty leads across with dry feet (x = %.1f)" % e.x)
	_terrain.water_blocks = false
	e = await _walk_to(Vector3(-12, 0.1, -1), Vector3.RIGHT, 420)
	_check(e.x > 9.0 and events.pure == 1 and events.outward == 1, "Without the barrier you can go through, with signals %s (x = %.1f)" % [events, e.x])
	_check(_terrain.ground_at(Vector3.ZERO) == &"Water" and _terrain.is_water(Vector3.ZERO) and not _terrain.is_water(Vector3(-12, 0, 0)), "Queries recognize water")



func _measure_water() -> void:
	print("Speed (128 m)")
	var d := TerrainData.create_new(128)
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var p := _brush(W.LAKE, 7.5)
	p.begin(d, Vector2.ZERO)
	var start := Time.get_ticks_usec()
	for i in 10:
		t.preview(p.dab(Vector2(i, 0)), p.dab_layers)
	print("  Lake brush 15 m, per dab:     %.1f ms" % ((Time.get_ticks_usec() - start) / 10000.0))
	p.finish()
	_paint(_brush(W.LAKE, 30.0), d, [Vector2.ZERO])
	start = Time.get_ticks_usec()
	t.rebuild()
	print("  Building map with 60 m lake:  %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	t.free()


## Values of a channel (0: before the edge, 1: in the pool) at all water points: [position, lane, time, proximity].
func _current(t: TerrainWorld, channel: int) -> Array:
	var out := []
	for w in t._water.surfaces:
		if w.mesh:
			var fields := (w.mesh as ArrayMesh).surface_get_arrays(0)
			var values: PackedFloat32Array = fields[Mesh.ARRAY_CUSTOM0 + channel]
			for i in fields[Mesh.ARRAY_VERTEX].size():
				out.append([fields[Mesh.ARRAY_VERTEX][i], values[i * 4], values[i * 4 + 1], values[i * 4 + 2]])
	return out


## Heights of the visible water surface at this position.
func _water_surface(t: TerrainWorld, pos: Vector2) -> Array[float]:
	var out: Array[float] = []
	for w in t._water.surfaces:
		if w.mesh == null or not w.mesh.get_aabb().grow(0.1).intersects_segment(Vector3(pos.x, 50, pos.y), Vector3(pos.x, -50, pos.y)):
			continue
		var fields := (w.mesh as ArrayMesh).surface_get_arrays(0)
		var points: PackedVector3Array = fields[Mesh.ARRAY_VERTEX]
		var corners: PackedInt32Array = fields[Mesh.ARRAY_INDEX]
		for i in range(0, corners.size(), 3):
			var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(pos.x, 50, pos.y), Vector3(pos.x, -50, pos.y), points[corners[i]], points[corners[i + 1]], points[corners[i + 2]])
			if hit != null:
				out.append(hit.y)
	return out


## How far the lower edge of the waterfalls hangs above the water at most. Below 0 it is submerged.
## Assumes the largest bulge the shader produces there.
func _air_at_foot(t: TerrainWorld) -> float:
	var fields := (t._falls.mesh as ArrayMesh).surface_get_arrays(0)
	var positions: PackedVector3Array = fields[Mesh.ARRAY_VERTEX]
	var tracks: PackedVector2Array = fields[Mesh.ARRAY_TEX_UV]
	var air := -INF
	for i in positions.size():
		# Last row of a fall: after it the time starts over or the mesh ends.
		var j := i
		while j < positions.size() and tracks[j].y == tracks[i].y:
			j += 1
		if j < positions.size() and tracks[j].y > tracks[i].y:
			continue
		var lift: float = fields[Mesh.ARRAY_NORMAL][i].y * fields[Mesh.ARRAY_CUSTOM0][i * 4 + 2] * 2.4
		var mirror := t.data.water_at(Vector2(positions[i].x, positions[i].z))
		air = maxf(air, positions[i].y + lift - maxf(mirror, t.data.height_at(Vector2(positions[i].x, positions[i].z))))
	return air


func _check_transition() -> void:
	print("Transition from river to waterfall")
	var d := TerrainData.create_new(64)
	var p := _brush(W.PLATEAU, 9.0)
	p.angular = true
	p.step_height = 5.0
	_paint(p, d, [Vector2(-15, 0)])
	_drag(_brush(W.RIVER, 2.0), d, Vector2(-23, 0), Vector2(24, 0))
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	_check(t._falls.list.size() == 1, "One visible waterfall")
	var drop: Dictionary = t._falls.list[0]
	var rim: float = drop.center.x

	# As wide as the river: rim of the sheet behind the edge compared with the bank before it.
	var shore := []
	for side: float in [-1.0, 1.0]:
		var z := 0.0
		while d.water_at(Vector2(rim - 1.0, z)) > EMPTY:
			z += 0.02 * side
		shore.append(z)
	var edge := [INF, -INF]
	for o: Vector3 in (t._falls.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if o.x > rim:
			edge = [minf(edge[0], o.z), maxf(edge[1], o.z)]
	_check(absf(edge[0] - shore[0]) < 0.1 and absf(edge[1] - shore[1]) < 0.1, "The fall is as wide as the river (%.2f m, river %.2f m)" % [edge[1] - edge[0], shore[1] - shore[0]])

	# Towards the edge the water pulls harder and harder, far away the river stays calm.
	var pull_move := _current(t, 0).filter(func(w: Array) -> bool: return absf(w[0].z) < 0.3 and w[0].x < rim)
	pull_move.sort_custom(func(a: Array, b: Array) -> bool: return a[0].x < b[0].x)
	var rising := true
	for i in range(1, pull_move.size()):
		rising = rising and pull_move[i][3] >= pull_move[i - 1][3] - 0.001 and pull_move[i][2] >= pull_move[i - 1][2] - 0.001
	_check(rising and pull_move[0][3] == 0.0 and pull_move[-1][3] > 0.99, "Before the edge the water pulls harder and harder")
	var basin := _current(t, 1).filter(func(w: Array) -> bool: return absf(w[0].z) < 0.3 and w[0].x > rim + drop.broad)
	basin.sort_custom(func(a: Array, b: Array) -> bool: return a[0].x < b[0].x)
	_check(basin[0][3] > 0.9 and basin[-1][3] == 0.0, "In the pool it calms down again")

	# On the river, sheet and water surface must share the same lane, otherwise a seam would show.
	var fields := (t._falls.mesh as ArrayMesh).surface_get_arrays(0)
	var positions: PackedVector3Array = fields[Mesh.ARRAY_VERTEX]
	var tracks: PackedVector2Array = fields[Mesh.ARRAY_TEX_UV]
	var seam := 0.0
	var cloth_before := 0
	var latest := {}
	var forward := true
	for i in positions.size():
		if positions[i].x < rim:
			cloth_before += 1
			var v := PackedFloat32Array()
			TerrainWorld.Waterfalls.append_current(v, PackedFloat32Array(), t._falls.list, positions[i])
			seam = maxf(seam, maxf(absf(v[0] - tracks[i].x), absf(v[1] - tracks[i].y)))
	var width := 0
	while tracks[width + 1].y == tracks[0].y:
		width += 1
	for i in range(width + 1, tracks.size()):
		forward = forward and tracks[i].y > tracks[i - width - 1].y
	_check(cloth_before > 10 and seam < 0.001, "River and waterfall share the same current (deviation %.4f)" % seam)
	_check(forward, "It always runs forwards down to the foot")

	# No water hangs in the air next to the edge.
	var has_connector := 0
	for w in t._water.surfaces:
		if w.mesh:
			var f := (w.mesh as ArrayMesh).surface_get_arrays(0)
			for i in f[Mesh.ARRAY_VERTEX].size():
				var o: Vector3 = f[Mesh.ARRAY_VERTEX][i]
				if d.water_at(Vector2(o.x, o.z)) == EMPTY and f[Mesh.ARRAY_TEX_UV][i].x > 0.05:
					has_connector += 1
	_check(has_connector == 0, "No water in the air next to the edge (%d)" % has_connector)

	# The more water the river brings, the thicker it falls.
	var thicknesses: Array[float] = []
	var air: Array[float] = []
	for river: Array in [[1.2, 1.0, 0.8], [2.0, 1.5, 1.0], [4.5, 3.0, 2.0]]:
		var e := TerrainData.create_new(64)
		var q := _brush(W.PLATEAU, 14.0)
		q.angular = true
		q.step_height = 6.0
		_paint(q, e, [Vector2(-18, 0)])
		q = _brush(W.RIVER, river[0])
		q.depth = river[1]
		q.current = river[2]
		_drag(q, e, Vector2(-28, 0), Vector2(28, 0))
		var w := TerrainWorld.new()
		w.data = e
		root.add_child(w)
		var f: Dictionary = w._falls.list[0]
		thicknesses.append(snappedf(f.thick, 0.01))
		# The body is closed and does not reach into the cliff.
		var front_side_: PackedVector3Array = (w._falls.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var rear_: PackedVector3Array = (w._falls.mesh as ArrayMesh).surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
		var thickest := 0.0
		var in_rock := 0
		for i in front_side_.size():
			if front_side_[i].y < f.top - 1.0 and front_side_[i].y > f.bottom + 0.5:
				thickest = maxf(thickest, front_side_[i].distance_to(rear_[i]))
				if rear_[i].y < e.height_at(Vector2(rear_[i].x, rear_[i].z)):
					in_rock += 1
		_check(thickest > f.thick * 0.5 and in_rock == 0, "River %.0f m wide: %.2f m thick waterfall, clear of the rock (%d)" % [river[0] * 2, thickest, in_rock])
		for thickness: float in [0.3, 1.0, 3.0]:
			w.waterfall_thickness = thickness
			w._falls.build()
			air.append(snappedf(_air_at_foot(w), 0.01))
		w.free()
	_check(air.all(func(l: float) -> bool: return l < -0.05 and l > -0.8), "The fall ends just under water, even where the shader lifts it %s" % [air])
	_check(thicknesses[0] < thicknesses[1] and thicknesses[1] < thicknesses[2], "More river gives a thicker fall %s" % [thicknesses])

	# Several falls on a steep slope do not get wider towards the bottom.
	var slope := TerrainData.create_new(64)
	for i in 129:
		for k in 129:
			slope.heights[i * 129 + k] = clampf((8.0 - (k * 0.5 - 28.0)) * 1.43, 0.0, 11.4)
	_drag(_brush(W.RIVER, 2.5), slope, Vector2(-28, 0), Vector2(28, 0))
	var u := TerrainWorld.new()
	u.data = slope
	root.add_child(u)
	var widths := u._falls.list.map(func(f: Dictionary) -> float: return snappedf(f.a.distance_to(f.b), 0.01))
	_check(widths.size() >= 2 and widths.max() - widths[0] < 0.2, "Successive falls stay equally wide %s" % [widths])
	_check(_air_at_foot(u) < 0.0, "On a steep slope each one ends under water too (%.2f m)" % _air_at_foot(u))
	u.free()

	# If the river has a gradient before the edge, the sheet still lies just above the water everywhere.
	for slanted: float in [0.0, 5.0]:
		var e := TerrainData.create_new(64)
		for i in e.heights.size():
			var m := (i % 129) * 0.5 - 32.0
			e.heights[i] = 6.0 if m < -10 else (3.5 - (m + 10) * 0.09 if m < 8 else 0.0)
		_drag(_brush(W.RIVER, 2.5), e, Vector2(-28, -slanted), Vector2(28, slanted))
		var w := TerrainWorld.new()
		w.data = e
		root.add_child(w)
		var f: Dictionary = w._falls.list[1]
		var gradient: float = e.water_at(f.center - f.front_side * 2.0) - f.top
		var spacing := [INF, -INF]
		for o: Vector3 in (w._falls.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var dist := Vector2(o.x, o.z) - f.center as Vector2
			if dist.dot(f.front_side) < -0.8 and dist.dot(f.front_side) > -2.3 and e.water_at(Vector2(o.x, o.z)) > EMPTY:
				for patch_area: float in _water_surface(w, Vector2(o.x, o.z)):
					spacing = [minf(spacing[0], o.y - patch_area), maxf(spacing[1], o.y - patch_area)]
		_check(gradient > 0.04 and spacing[0] > 0.005 and spacing[1] < 0.06, "Second fall with a gradient (%.2f m over 2 m): sheet lies %.3f to %.3f m above the water" % [gradient, spacing[0], spacing[1]])
		w.free()

	# No single spikes remain next to the fall, no matter how diagonally the river arrives.
	var jags := 0
	for steepness: float in [0.0, 0.3, 0.6]:
		var e := TerrainData.create_new(64)
		var q := _brush(W.PLATEAU, 14.0)
		q.angular = true
		q.step_height = 5.0
		_paint(q, e, [Vector2(-18, 0)])
		_drag(_brush(W.RIVER, 2.5), e, Vector2(-28, -9.6 * steepness), Vector2(28, 24 * steepness))
		for i in range(130, 129 * 128 - 1):
			var highest_item := -INF
			for k: int in [-1, 1, -129, 129, -130, -128, 128, 130]:
				highest_item = maxf(highest_item, e.heights[i + k])
			if e.heights[i] > highest_item + 0.3:
				jags += 1
	_check(jags == 0, "No spikes next to the waterfall (%d)" % jags)

	# If the fall goes away, the river before it calms down again too, even outside the brush.
	d.falls = PackedFloat32Array()
	t.refresh(Rect2i(120, 120, 2, 2), TerrainData.Layer.WATER)
	_check(t._falls.mesh == null and _current(t, 0).all(func(w: Array) -> bool: return w[3] == 0.0), "Without the waterfall everything flows calmly again")
	t.free()


## Records where water is visible on the last meters before the edge. Rows in flow direction, 10 cm apart,
## columns across, 5 cm apart.
func _outline(t: TerrainWorld, f: Dictionary, columns: int) -> Array[PackedByteArray]:
	var image: Array[PackedByteArray] = []
	for z in 17:
		image.append(PackedByteArray())
		image[z].resize(columns)
	var lengthwise := Vector2(f.front_side.y, -f.front_side.x)
	var patches: Array[Array] = [[t._falls.mesh, Mesh.ARRAY_TEX_UV2]]
	for w in t._water.surfaces:
		if w.mesh:
			patches.append([w.mesh, Mesh.ARRAY_TEX_UV])
	for patch_area in patches:
		var fields: Array = patch_area[0].surface_get_arrays(0)
		var positions: PackedVector3Array = fields[Mesh.ARRAY_VERTEX]
		var corners: PackedInt32Array = fields[Mesh.ARRAY_INDEX]
		for i in range(0, corners.size(), 3):
			if absf(positions[corners[i]].y - f.top) > 0.6:
				continue
			var p := PackedVector2Array() # x column, y row
			for k in 3:
				var dist := Vector2(positions[corners[i + k]].x, positions[corners[i + k]].z) - f.center as Vector2
				p.append(Vector2(dist.dot(lengthwise) / 0.05 + columns * 0.5, (dist.dot(f.front_side) + 1.4) / 0.1))
			var of := p[0].min(p[1]).min(p[2]).ceil().max(Vector2.ZERO)
			var until := p[0].max(p[1]).max(p[2]).floor().min(Vector2(columns - 1, 16))
			var flat_amount := (p[1] - p[0]).cross(p[2] - p[0])
			if absf(flat_amount) < 0.0001:
				continue
			for z in range(int(of.y), int(until.y) + 1):
				for x in range(int(of.x), int(until.x) + 1):
					var dist := Vector2(x, z) - p[0]
					var s := dist.cross(p[2] - p[0]) / flat_amount
					var r := (p[1] - p[0]).cross(dist) / flat_amount
					if s < -0.001 or r < -0.001 or s + r > 1.001:
						continue
					var o := positions[corners[i]] * (1.0 - s - r) + positions[corners[i + 1]] * s + positions[corners[i + 2]] * r
					var deep: float = fields[patch_area[1]][corners[i]].x * (1.0 - s - r) + fields[patch_area[1]][corners[i + 1]].x * s + fields[patch_area[1]][corners[i + 2]].x * r
					if deep > 0.02 and o.y > t.data.height_at(Vector2(o.x, o.z)) - 0.01:
						image[z][x] = 1
	return image


## At the edge the bank breaks away. Even so, the rim of the water must run through there without gaps and spikes, no
## matter how diagonally river and cliff meet.
func _check_fall_edge() -> void:
	print("Rim of the water before the waterfall")
	# Tilt of the cliff, tilt of the river, radius, height and width of the cliff.
	for drop: Array in [[0.0, 0.0, 2.5, 4.0, 0.0], [0.0, -0.6, 2.5, 4.0, 0.0], [0.5, 0.0, 2.5, 4.0, 0.0], [0.8, 0.0, 3.0, 4.0, 0.0], [-0.5, 0.4, 2.0, 3.0, 0.0], [0.3, -0.3, 3.5, 6.0, 0.0], [-0.8, -0.3, 2.5, 2.0, 0.0], [0.4, 0.3, 2.5, 9.0, 7.0]]:
		var d := TerrainData.create_new(64)
		for i in d.heights.size():
			var way := (i % 129) * 0.5 - 32.0 + ((i / 129) * 0.5 - 32.0) * drop[0] as float
			d.heights[i] = drop[3] * (1.0 - clampf(way / drop[4], 0.0, 1.0)) if drop[4] > 0.0 else drop[3] if way < 0.0 else 0.0
		_drag(_brush(W.RIVER, drop[2]), d, Vector2(-22, -22 * drop[1]), Vector2(22, 22 * drop[1]))
		var t := TerrainWorld.new()
		t.data = d
		root.add_child(t)
		var openings := 0
		var jump := 0.0
		for f in t._falls.list:
			var columns := int((f.a.distance_to(f.b) + 3.0) / 0.05)
			var before := [-1, -1]
			for text_row in _outline(t, f, columns):
				var edges := [text_row.find(1), text_row.rfind(1)]
				openings += edges[1] - edges[0] + 1 - text_row.count(1)
				for s in 2:
					# If the water runs out of the picture sideways, there is no rim there.
					if before[s] > 0 and before[s] < columns - 1 and edges[s] > 0 and edges[s] < columns - 1:
						jump = maxf(jump, absi(edges[s] - before[s]) * 0.05)
				before = edges
		_check(t._falls.list.size() > 0 and openings <= 2 and jump < 0.26, "Cliff %.1f, river %.1f, %d falls: no gaps (%d), largest jump in the rim %.2f m" % [drop[0], drop[1], t._falls.list.size(), openings, jump])
		t.free()


## Poses of all rocks at the waterfall, rounded for comparison.
func _rock_layers(t: TerrainWorld) -> Array:
	var out := []
	for k in t._falls.get_children():
		if k is MultiMeshInstance3D and not k.is_queued_for_deletion():
			for i in k.multimesh.instance_count:
				out.append((k.multimesh.get_instance_transform(i).origin as Vector3).snappedf(0.01))
	out.sort()
	return out


func _check_rocks() -> void:
	print("Rocks at the waterfall")
	var open := 0
	var largest := 0.0
	for mesh in Rocks.shapes():
		# A mesh is watertight if every edge belongs to exactly two triangles.
		var rims := {}
		var f := mesh.get_faces()
		for i in range(0, f.size(), 3):
			for k in 3:
				var a := f[i + k].snappedf(0.001)
				var b := f[i + (k + 1) % 3].snappedf(0.001)
				var rim := [a, b] if a < b else [b, a]
				rims[rim] = rims.get(rim, 0) + 1
		for amount: int in rims.values():
			if amount != 2:
				open += 1
		largest = maxf(largest, mesh.get_aabb().get_longest_axis_size())
	_check(Rocks.shapes().size() == Rocks.SHAPES and open == 0 and largest < 2.4, "%d shapes, all without cracks (%d open edges)" % [Rocks.shapes().size(), open])

	var d := TerrainData.create_new(128)
	var p := _brush(W.PLATEAU, 25.0)
	p.angular = true
	p.step_height = 5.0
	_paint(p, d, [Vector2(-30, 0)])
	_drag(_brush(W.RIVER, 2.0), d, Vector2(-50, -15), Vector2(40, -15))
	_drag(_brush(W.RIVER, 2.0), d, Vector2(-50, 15), Vector2(40, 15))
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var first_item := _rock_layers(t)
	_check(t._falls.list.size() == 2 and first_item.size() >= 16, "Two waterfalls get rocks by themselves (%d)" % first_item.size())
	# Each fall relative to its own center: the patterns must differ.
	var pattern := []
	for f in t._falls.list:
		pattern.append(Rocks.distribute(f, 1.0, 0).map(func(b: Dictionary) -> Vector3: return (b.pose.origin - Vector3(f.center.x, 0, f.center.y)).snappedf(0.05)))
	_check(pattern[0] != pattern[1], "The two look different")
	var second_item := TerrainWorld.new()
	second_item.data = d
	root.add_child(second_item)
	_check(_rock_layers(second_item) == first_item, "After loading they lie the same way")
	second_item.free()
	t.rocks_randomness = 7
	var other := _rock_layers(t)
	_check(other != first_item and other.size() >= 16, "A different number rolls new ones")

	# The gaps at the sides are closed, the middle stays clear.
	var openings := 0
	var in_the_way := 0
	for f in t._falls.list:
		var half: float = f.a.distance_to(f.b) * 0.5
		var chunks := Rocks.distribute(f, 1.0, 7)
		for side: float in [-1.0, 1.0]:
			for height: float in [f.top - 0.3, f.bottom + 0.3]:
				if not chunks.any(func(b: Dictionary) -> bool:
					var crosswise: float = (Vector2(b.pose.origin.x, b.pose.origin.z) - f.center).dot(Vector2(f.front_side.y, -f.front_side.x))
					return signf(crosswise) == side and absf(absf(crosswise) - half) < b.radius and absf(b.pose.origin.y - height) < b.radius * 1.6):
					openings += 1
		for b in chunks:
			var dist: Vector2 = Vector2(b.pose.origin.x, b.pose.origin.z) - f.center
			if absf(dist.dot(Vector2(f.front_side.y, -f.front_side.x))) + b.radius * 0.5 < half * 0.6 and dist.dot(f.front_side) < f.broad + 0.5:
				in_the_way += 1
	_check(openings == 0 and in_the_way == 0, "Edge and foot are covered on both sides, the middle stays clear (%d, %d)" % [openings, in_the_way])

	# In the game they are solid, flotsam still gets through.
	var ray := PhysicsRayQueryParameters3D.new()
	for i in 4:
		await physics_frame
	var chunks: Dictionary = Rocks.distribute(t._falls.list[0], 1.0, 7)[0]
	ray.from = chunks.pose.origin + Vector3.UP * 5.0
	ray.to = chunks.pose.origin
	var hit := t.get_world_3d().direct_space_state.intersect_ray(ray)
	_check(hit and hit.collider == t._falls.rock_body, "You cannot walk through them")
	var things: Array[RigidBody3D] = []
	for i in 6:
		var k := RigidBody3D.new()
		k.mass = 10.0
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		shape.shape.radius = 0.3
		k.add_child(shape)
		k.add_child(TerrainFloater.new())
		t.add_child(k)
		k.position = Vector3(-14.0 - i % 3, 5.2, (-15 if i < 3 else 15) + (i % 3 - 1) * 0.9)
		things.append(k)
	for i in 60 * 25:
		await physics_frame
	var bottom := 0
	var further := 0
	var has_connector := 0
	for k in things:
		bottom += int(k.position.y < 1.0)
		further += int(k.position.x > 0.0)
		# Only a boulder that lies in its way downstream holds it back.
		for f in t._falls.list:
			for b in Rocks.distribute(f, 1.0, 7):
				var dist: Vector3 = b.pose.origin - k.position
				has_connector += int(dist.dot(Vector3(f.front_side.x, 0, f.front_side.y)) > 0.0 and dist.length() < b.radius * 0.88 + 0.35)
	# One may strand on the shallow bank.
	_check(bottom == 6 and further >= 5 and has_connector == 0, "Flotsam does not get stuck on them (%d of 6 at the bottom, %d farther on, %d at rocks)" % [bottom, further, has_connector])
	t.rocks_size = 2.0
	_check(_rock_layers(t) != other, "Size adjustable")
	t.custom_rocks = [load("res://addons/terrain_editor/models/stone_2.tscn")]
	var custom_items := t._falls.get_children().filter(func(k: Node) -> bool: return k is MultiMeshInstance3D and not k.is_queued_for_deletion())
	_check(custom_items.size() >= 1 and custom_items.all(func(k: MultiMeshInstance3D) -> bool: return k.material_override == null and k.multimesh.mesh not in Rocks.shapes()), "Custom models possible")
	t.waterfall_rocks = false
	_check(_rock_layers(t).is_empty() and t._falls.rock_body == null and t._falls.mesh != null, "Can be switched off")
	t.free()
