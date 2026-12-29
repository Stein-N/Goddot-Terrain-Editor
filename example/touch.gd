extends Control
## Simple touch controls: move on the left, pushed to the edge the character runs; swiping on the right turns the camera,
## the button at the bottom right jumps. Appears immediately on phones and tablets, otherwise on the first touch.

signal swiped(way: Vector2)

const RADIUS := 90.0 ## How far the joystick can be pushed.
const BUTTON := 60.0
const SPACING := 160.0 ## Center of joystick and button to the screen edge, leaves room for notches and rounded corners.

var direction := Vector2.ZERO ## Where the joystick points, at most 1 long.
var jumps := false

var _walk_finger := -1
var _jump_finger := -1
var _look_finger := -1
var _center := Vector2.ZERO ## Where the finger put down the joystick.


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = OS.has_feature("mobile")
	resized.connect(queue_redraw)


func sprints() -> bool:
	return direction.length() > 0.95


## Switching apps lifts the finger without the game noticing.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		for finger: int in [_walk_finger, _jump_finger, _look_finger]:
			_let_go(finger)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_set_on(event.index, event.position)
		else:
			_let_go(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _walk_finger:
			direction = ((event.position - _center) / RADIUS).limit_length()
			queue_redraw()
		elif event.index == _look_finger:
			swiped.emit(event.relative)


func _set_on(finger: int, pos: Vector2) -> void:
	visible = true
	if pos.distance_to(_button_center()) < BUTTON * 1.3:
		_jump_finger = finger
		jumps = true
	elif pos.x < size.x * 0.4:
		if _walk_finger < 0:
			_walk_finger = finger
			_center = pos
	elif _look_finger < 0:
		_look_finger = finger
	queue_redraw()


func _let_go(finger: int) -> void:
	if finger < 0:
		return
	if finger == _walk_finger:
		_walk_finger = -1
		direction = Vector2.ZERO
	if finger == _jump_finger:
		_jump_finger = -1
		jumps = false
	if finger == _look_finger:
		_look_finger = -1
	queue_redraw()


func _button_center() -> Vector2:
	return size - Vector2(SPACING, SPACING)


func _draw() -> void:
	var center := _center if _walk_finger >= 0 else Vector2(SPACING, size.y - SPACING)
	draw_circle(center, RADIUS, Color(0, 0, 0, 0.2))
	draw_arc(center, RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.5), 3.0, true)
	draw_circle(center + direction * RADIUS, 36.0, Color(1, 0.85, 0.2, 0.8) if sprints() else Color(1, 1, 1, 0.6))
	var button := _button_center()
	draw_circle(button, BUTTON, Color(1, 1, 1, 0.45) if jumps else Color(0, 0, 0, 0.2))
	draw_arc(button, BUTTON, 0, TAU, 48, Color(1, 1, 1, 0.5), 3.0, true)
	draw_polyline([button + Vector2(-22, 10), button + Vector2(0, -14), button + Vector2(22, 10)], Color(1, 1, 1, 0.9), 6.0, true)
