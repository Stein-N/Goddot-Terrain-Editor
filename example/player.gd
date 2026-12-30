extends CharacterBody3D
## Simple test character, walks and swims: WASD or arrow keys move, Shift runs, Space jumps, the mouse turns the camera.
## H switches between the full and the fast ground shader.
## On phones and tablets touch.gd takes care of that.

const Touch := preload("res://example/touch.gd")

@export var walk_speed := 4.0
@export var sprint_speed := 8.0

var _touch := Touch.new()

@onready var arm: SpringArm3D = $Arm
@onready var character: Node3D = $Character


func _ready() -> void:
	arm.add_excluded_object(get_rid())
	var plane := CanvasLayer.new()
	plane.add_child(_touch)
	add_child(plane)
	_touch.swiped.connect(_rotate.bind(0.005))
	if DisplayServer.get_name() != "headless" and not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION: # Godot additionally reports touches as mouse input.
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_rotate(event.relative, 0.003)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventKey and event.pressed and event.keycode == KEY_H:
		var maps := get_tree().get_nodes_in_group(&"terrain_world")
		var fast: bool = maps.any(func(map: TerrainWorld) -> bool: return map.is_fast())
		for map: TerrainWorld in maps:
			map.ground_shader = 1 if fast else 2
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _rotate(way: Vector2, tempo: float) -> void:
	arm.rotation.y -= way.x * tempo
	arm.rotation.x = clampf(arm.rotation.x - way.y * tempo, -1.3, 0.1)


func _physics_process(delta: float) -> void:
	var deep := _water_depth()
	# Whoever has ground under their feet walks: that is how you get back out at the shore.
	var floats := deep > (1.3 if is_on_floor() else 1.0)
	if floats:
		# Keeps the head above water. The terrain applies the push of the current by itself.
		velocity.y = move_toward(velocity.y, clampf((deep - 1.1) * 4.0, -2.0, 3.0), 30.0 * delta)
	else:
		velocity.y -= 18.0 * delta
	var input_text := Vector2(
		float(_key_event(KEY_D, KEY_RIGHT)) - float(_key_event(KEY_A, KEY_LEFT)),
		float(_key_event(KEY_S, KEY_DOWN)) - float(_key_event(KEY_W, KEY_UP)))
	input_text = (input_text + _touch.direction).limit_length()
	var direction := Vector3(input_text.x, 0, input_text.y).rotated(Vector3.UP, arm.rotation.y)
	var tempo := sprint_speed if Input.is_key_pressed(KEY_SHIFT) or _touch.sprints() else walk_speed
	if floats:
		tempo *= 0.6
	velocity.x = move_toward(velocity.x, direction.x * tempo, 30.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * tempo, 30.0 * delta)
	if is_on_floor() and (Input.is_key_pressed(KEY_SPACE) or _touch.jumps):
		velocity.y = 6.0
	move_and_slide()
	if direction:
		character.rotation.y = lerp_angle(character.rotation.y, atan2(-direction.x, -direction.z), 12.0 * delta)


## How far the feet are below the water surface.
func _water_depth() -> float:
	var pos := global_position
	var map := TerrainWorld.map_at(self, pos)
	return map.water_height_at(pos) - pos.y if map and map.is_water(pos) else 0.0


func _key_event(a: Key, b: Key) -> bool:
	return Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b)
