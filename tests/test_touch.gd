extends "res://tests/test_terrain.gd"
## Checks the touch controls of the example scene with real touches.
## Usage: godot --headless --path . --script res://tests/test_touch.gd

const Touch := preload("res://example/touch.gd")

var _character: CharacterBody3D
var _touch: Touch


func _run() -> void:
	# Without a window the picture would be 64 x 64. Both sizes must be equal, otherwise Godot converts the finger positions.
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var scene: Node = load("res://example/example.tscn").instantiate()
	root.add_child(scene)
	_character = scene.get_node("Player")
	_touch = _character._touch
	await _wait(60)
	await _check_touch()
	await _check_keys()
	scene.free()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _wait(steps: int) -> void:
	for i in steps:
		await physics_frame


func _type_in(finger: int, pos: Vector2, pressed_down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = pos
	e.pressed = pressed_down
	Input.parse_input_event(e)


func _wipe(finger: int, pos: Vector2, way: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = finger
	e.position = pos
	e.relative = way
	Input.parse_input_event(e)


func _tempo() -> float:
	return Vector2(_character.velocity.x, _character.velocity.z).length()


func _check_touch() -> void:
	print("Touch-Steuerung")
	var arm: SpringArm3D = _character.arm
	var left := Vector2(200, _touch.size.y - 200)
	var right := Vector2(_touch.size.x * 0.7, 200)
	var button := _touch._button_center()
	_check(not _touch.visible and _character.is_on_floor() and _tempo() < 0.01, "Invisible without a touch, the character stands still")

	_type_in(0, left, true)
	_wipe(0, left + Vector2(0, -45), Vector2(0, -45))
	var previous := _character.global_position
	await _wait(30)
	var front_side := -arm.global_basis.z.slide(Vector3.UP).normalized()
	_check(_touch.visible and absf(_tempo() - _character.walk_speed * 0.5) < 0.2, "Pushed halfway it walks slowly: %.2f" % _tempo())
	_check((_character.global_position - previous).slide(Vector3.UP).normalized().dot(front_side) > 0.95, "Pushing up means forward")
	_wipe(0, left + Vector2(0, -300), Vector2(0, -255))
	await _wait(30)
	_check(_tempo() > _character.walk_speed + 1.0, "Pushed to the rim it runs: %.2f" % _tempo())

	var angle := arm.rotation
	_type_in(1, right, true)
	_wipe(1, right + Vector2(100, 0), Vector2(100, 0))
	await _wait(3)
	_check(arm.rotation.y < angle.y - 0.1 and _touch.direction.length() > 0.95, "The second finger turns the camera, the first keeps walking")
	_type_in(1, right, false)
	_type_in(0, left, false)
	await _wait(60)
	_check(_touch.direction == Vector2.ZERO and _tempo() < 0.01, "When released it stops")

	_type_in(2, button, true)
	await _wait(4)
	_check(_character.velocity.y > 1.0, "The button jumps")
	_type_in(2, button, false)
	await _wait(90)
	_check(_character.is_on_floor(), "When released it does not jump again")

	_type_in(0, left, true)
	_wipe(0, left + Vector2(90, 0), Vector2(90, 0))
	await _wait(3)
	_touch.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_touch.direction == Vector2.ZERO, "When switching apps it does not keep walking")
	_type_in(0, left, false)
	await _wait(60)


func _check_keys() -> void:
	print("Keyboard")
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.keycode = KEY_W
	e.pressed = true
	Input.parse_input_event(e)
	await _wait(30)
	_check(absf(_tempo() - _character.walk_speed) < 0.3, "W walks as before: %.2f" % _tempo())
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await _wait(5)
	var maps := get_nodes_in_group(&"terrain_world")
	for fast: bool in [true, false]:
		var h := InputEventKey.new()
		h.keycode = KEY_H
		h.pressed = true
		Input.parse_input_event(h)
		await process_frame # Input only arrives with the next frame.
		await process_frame
		_check(maps.size() >= 2 and maps.all(func(t: TerrainWorld) -> bool: return t.is_fast() == fast), "H sets all maps to %s" % ("fast" if fast else "full"))
