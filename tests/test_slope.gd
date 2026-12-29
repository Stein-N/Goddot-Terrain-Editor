extends "res://tests/test_terrain.gd"
## Checks the slope brush: ledge, bulge, steepen and fissure.
## Usage: godot --headless --path . --script res://tests/test_slope.gd

const H := Brush.Slope


func _run() -> void:
	_check_protrusion()
	_check_transition()
	_check_bulging()
	_check_steeper()
	_check_fissure()
	_check_shared()
	await _check_standing()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


## Level at 0 at the bottom, level at "high" at the top, in between a slope descending toward +X. Its middle is at x = 0.
func _slope(incline := 1.0, high := 10.0) -> TerrainData:
	var d := TerrainData.create_new(64)
	var n := d.points()
	for i in d.heights.size():
		d.heights[i] = clampf(high * 0.5 - (i % n * 0.5 - 32.0) * incline, 0.0, high)
	return d


func _former(shape: Brush.Slope, radius := 4.0, reverse := false) -> Brush:
	var p := _brush(W.SLOPE, radius)
	p.slope = shape
	p.reverse = reverse
	return p


func _hold(p: Brush, d: TerrainData, pos: Vector2, duration := 1.0) -> Dictionary:
	p.begin(d, pos)
	for i in roundi(duration * 30.0):
		p.dab(pos)
	return p.finish()


## Steepest place along X.
func _steepest(d: TerrainData, z := 0.0) -> float:
	var out := 0.0
	for i in 127:
		out = maxf(out, absf(d.height_at(Vector2(-32 + i * 0.5, z)) - d.height_at(Vector2(-31.5 + i * 0.5, z))) / 0.5)
	return out


func _check_protrusion() -> void:
	print("Ledge")
	for unrest: float in [0.0, 0.4, 1.0]:
		var d := _slope()
		var old := d.heights.duplicate()
		var p := _former(H.LEDGE, 4.0)
		p.unrest = unrest
		var positions: Array[Vector2] = []
		for i in 21:
			positions.append(Vector2(sin(i) * 0.3, -8 + i * 0.8)) # Drawn with a shaky hand.
		var stroke := _paint(p, d, positions)
		var tilted := 0.0
		var wide := INF
		for z in range(-7, 8):
			var x := 1.0 # In front of it the hollow rounds off toward the wall.
			while absf(d.height_at(Vector2(x, z)) - 5.0) < 0.02:
				x += 0.1
			wide = minf(wide, x)
			tilted = maxf(tilted, absf(d.height_at(Vector2(1.0, z)) - 5.0))
		_check(tilted < 0.01 and wide > 4.0 * (1.0 - 0.45 * unrest) - 0.5, "Unevenness %.1f: level everywhere at the height of the click, at least %.1f m wide" % [unrest, wide])
		var lowered := false
		for i in old.size():
			lowered = lowered or d.heights[i] < old[i] - 0.001
		_check(not lowered and _steepest(d) > 1.2, "The slope above stays, at the front it drops more steeply than before (%.1f)" % _steepest(d))
		d.write(stroke.previous)
		_check(d.heights == old, "Undo")
		d.write(stroke.following)
		_check(d.heights != old and is_equal_approx(d.height_at(Vector2(1, 0)), 5.0), "Redo")
	var d := _slope()
	_paint(_former(H.LEDGE, 4.0, true), d, [Vector2.ZERO])
	_check(is_equal_approx(d.height_at(Vector2(-1.5, 0)), 5.0) and is_equal_approx(d.height_at(Vector2(1.5, 0)), 3.5), "Shift digs a niche and leaves the slope below in place")


## Largest angle between the normals of two places that are 50 cm apart.
func _kink(d: TerrainData) -> float:
	var out := 0.0
	for z in range(-24, 25):
		for x in range(-18, 19): # Top edge and foot of the slope itself do not count.
			var p := Vector2(x, z) * 0.5
			for dist: Vector2 in [Vector2(0.5, 0), Vector2(0, 0.5)]:
				out = maxf(out, rad_to_deg(d.normal_at(p).angle_to(d.normal_at(p + dist))))
	return out


func _check_transition() -> void:
	print("Transition")
	for reverse: bool in [false, true]:
		for incline: float in [0.7, 1.0, 1.6]:
			var kinks := []
			for wide: float in [0.5, 1.0, 2.0, 4.0]:
				var d := _slope(incline, 32.0)
				var old := d.heights.duplicate()
				var p := _former(H.LEDGE, 3.0, reverse)
				p.slope_transition = wide
				p.unrest = 0.4
				var positions: Array[Vector2] = []
				for i in 25:
					positions.append(Vector2(sin(i * 0.4) * 0.3, -3.0 + i * 0.25))
				_paint(p, d, positions)
				kinks.append(roundi(_kink(d)))
				if wide != 2.0:
					continue
				# No bulge and no spike: away from the slope it never goes up again, and nothing sticks out anywhere.
				var intact := true
				for i in old.size():
					intact = intact and (d.heights[i] <= old[i] + 0.001 if reverse else d.heights[i] >= old[i] - 0.001)
					intact = intact and (i % 129 == 0 or d.heights[i] <= d.heights[i - 1] + 0.001)
				_check(intact, "%s, gradient %.1f: without spikes and bulges" % ["Niche" if reverse else "Ledge", incline])
			_check(kinks[2] <= 40 and kinks[3] <= kinks[2] and kinks[2] < kinks[0], "Largest kink at 0.5 / 1 / 2 / 4 m transition: %s degrees" % [kinks])


func _check_bulging() -> void:
	print("Bulge")
	for incline: float in [0.5, 1.0, 5.0]:
		var d := _slope(incline, 8.0)
		var previous := d.duplicate(true) as TerrainData
		_hold(_former(H.BULGE, 5.0), d, Vector2.ZERO)
		# Where is half the height now?
		var x := 0.0
		while d.height_at(Vector2(x, 0)) > 4.0 and x < 20.0:
			x += 0.02
		_check(x > 1.5 and x < 4.0, "Gradient %.1f: the slope is %.1f m further forward" % [incline, x])
		var high := Array(d.heights).max() as float
		var deep := Array(d.heights).min() as float
		_check(is_equal_approx(high, 8.0) and is_equal_approx(deep, 0.0), "Top edge and foot keep their height")
		_check(is_equal_approx(d.height_at(Vector2(0, 8)), previous.height_at(Vector2(0, 8))), "Nothing changes beside the brush")
	var d := _slope()
	_hold(_former(H.BULGE, 5.0, true), d, Vector2.ZERO)
	_check(d.height_at(Vector2.ZERO) < 3.5, "Shift dents it")
	# Holding for long must not fold the slope: outwards it always keeps descending.
	d = _slope()
	_hold(_former(H.BULGE, 5.0), d, Vector2.ZERO, 10.0)
	var folds := false
	for i in 127:
		folds = folds or d.height_at(Vector2(-31.5 + i * 0.5, 0)) > d.height_at(Vector2(-32 + i * 0.5, 0)) + 0.001
	_check(not folds, "Even after ten seconds without folds")


func _check_steeper() -> void:
	print("Steepen")
	var d := _slope(0.7, 6.0)
	_hold(_former(H.STEEPEN, 6.0), d, Vector2.ZERO, 2.0)
	_check(_steepest(d) > 2.0 and Array(d.heights).max() <= 6.001 and Array(d.heights).min() >= -0.001, "Gradient 0.7 becomes %.1f, nothing sticks out beyond it" % _steepest(d))
	var steep := _steepest(d)
	# Drawn lengthwise with a shaky hand, the wall must still not form folds.
	var long := _slope(0.7, 6.0)
	var positions: Array[Vector2] = []
	for i in 61:
		positions.append(Vector2(sin(i * 1.3) * 0.5, -15 + i * 0.5))
	_paint(_former(H.STEEPEN, 6.0), long, positions)
	var fold := 0.0
	for x in range(-4, 5):
		for z in range(-20, 21):
			fold = maxf(fold, absf(long.height_at(Vector2(x, z * 0.5)) - long.height_at(Vector2(x, z * 0.5 + 0.5))))
	_check(fold < 0.35 and _steepest(long) > 1.8, "Drawn lengthwise without folds (%.2f m, gradient %.1f)" % [fold, _steepest(long)])
	_hold(_former(H.STEEPEN, 6.0, true), d, Vector2.ZERO, 2.0)
	_check(_steepest(d) < steep * 0.6, "Shift makes it softer again (%.1f)" % _steepest(d))


func _check_fissure() -> void:
	print("Fissure")
	var d := _slope(2.0, 10.0)
	var positions: Array[Vector2] = []
	for i in 21:
		positions.append(Vector2(0, -20 + i * 2))
	var stroke := _paint(_former(H.FISSURE, 6.0), d, positions)
	var of := INF
	var until := -INF
	for z in range(-18, 19):
		var x := -8.0
		while d.height_at(Vector2(x, z)) > 5.0:
			x += 0.05
		of = minf(of, x)
		until = maxf(until, x)
	_check(until - of > 1.5 and until - of < 7.0, "The wall juts %.1f m in and out" % (until - of))
	_check(Array(d.heights).max() <= 10.001 and Array(d.heights).min() >= -0.001, "Without spikes above the top edge or below the foot")
	var finished := d.heights.duplicate()
	d.write(stroke.previous)
	_paint(_former(H.FISSURE, 6.0), d, positions + positions)
	_check(d.heights == finished, "Repeating over the same place does not build up")


func _check_shared() -> void:
	print("General")
	for shape: int in H.values():
		var level := TerrainData.create_new(64)
		_hold(_former(shape), level, Vector2.ZERO, 0.5)
		_check(level.heights.count(0.0) == level.heights.size(), "%s leaves level ground alone" % H.keys()[shape])
		var edge := _slope()
		_hold(_former(shape, 6.0), edge, Vector2(0, -32), 0.5)
		_hold(_former(shape, 20.0, true), edge, Vector2(-32, 32), 0.5)
		var intact := edge.is_valid()
		for h in edge.heights:
			intact = intact and is_finite(h) and h > -1.0 and h < 11.0
		_check(intact, "%s at the map edge" % H.keys()[shape])
	_check(Brush.acts_continuously(W.SLOPE, H.BULGE) and not Brush.acts_continuously(W.SLOPE, H.LEDGE), "Only Bulge and Steepen keep working while standing still")
	for radius: float in [3.0, 10.0]:
		for shape: int in H.values():
			var d := TerrainData.create_new(256)
			for i in d.heights.size():
				d.heights[i] = i % 513 * 0.3
			var p := _former(shape, radius)
			p.begin(d, Vector2.ZERO)
			var start := Time.get_ticks_usec()
			for i in 5:
				p.dab(Vector2(0, i))
			print("  %s %d m, per dab: %.1f ms" % [H.keys()[shape], radius * 2, (Time.get_ticks_usec() - start) / 5000.0])


func _check_standing() -> void:
	print("In the game")
	var t := TerrainWorld.new()
	t.data = _slope(1.5, 12.0)
	_paint(_former(H.LEDGE, 4.0), t.data, [Vector2(0, -2), Vector2(0, 0), Vector2(0, 2)])
	root.add_child(t)
	var character := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position.y = 1.0
	character.add_child(shape)
	root.add_child(character)
	character.global_position = Vector3(1.5, 7.0, 0)
	for i in 90:
		await physics_frame
		character.velocity.y -= 0.3
		character.move_and_slide()
	_check(character.is_on_floor() and absf(character.global_position.y - 6.0) < 0.1 and Vector2(character.global_position.x - 1.5, character.global_position.z).length() < 0.1, "You can stand on the ledge without sliding")
	character.free()
	t.free()
