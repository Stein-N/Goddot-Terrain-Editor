extends Control
## Einfache Touch-Steuerung: links laufen, bis zum Rand geschoben rennt die Figur, rechts wischen dreht die Kamera,
## der Knopf rechts unten springt. Erscheint auf Handy und Tablet sofort, sonst bei der ersten Beruehrung.

signal gewischt(weg: Vector2)

const RADIUS := 90.0 ## So weit laesst sich der Joystick schieben.
const KNOPF := 60.0
const ABSTAND := 160.0 ## Mitte von Joystick und Knopf zum Bildrand, laesst Platz fuer Kerben und runde Ecken.

var richtung := Vector2.ZERO ## Wohin der Joystick zeigt, hoechstens 1 lang.
var springt := false

var _lauf_finger := -1
var _sprung_finger := -1
var _blick_finger := -1
var _mitte := Vector2.ZERO ## Hier hat der Finger den Joystick aufgesetzt.


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = OS.has_feature("mobile")
	resized.connect(queue_redraw)


func rennt() -> bool:
	return richtung.length() > 0.95


## Wer die App wechselt, hebt den Finger, ohne dass das Spiel davon erfaehrt.
func _notification(was: int) -> void:
	if was == NOTIFICATION_APPLICATION_FOCUS_OUT or was == NOTIFICATION_APPLICATION_PAUSED:
		for finger: int in [_lauf_finger, _sprung_finger, _blick_finger]:
			_lass_los(finger)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_setze_auf(event.index, event.position)
		else:
			_lass_los(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _lauf_finger:
			richtung = ((event.position - _mitte) / RADIUS).limit_length()
			queue_redraw()
		elif event.index == _blick_finger:
			gewischt.emit(event.relative)


func _setze_auf(finger: int, ort: Vector2) -> void:
	visible = true
	if ort.distance_to(_knopf_mitte()) < KNOPF * 1.3:
		_sprung_finger = finger
		springt = true
	elif ort.x < size.x * 0.4:
		if _lauf_finger < 0:
			_lauf_finger = finger
			_mitte = ort
	elif _blick_finger < 0:
		_blick_finger = finger
	queue_redraw()


func _lass_los(finger: int) -> void:
	if finger < 0:
		return
	if finger == _lauf_finger:
		_lauf_finger = -1
		richtung = Vector2.ZERO
	if finger == _sprung_finger:
		_sprung_finger = -1
		springt = false
	if finger == _blick_finger:
		_blick_finger = -1
	queue_redraw()


func _knopf_mitte() -> Vector2:
	return size - Vector2(ABSTAND, ABSTAND)


func _draw() -> void:
	var mitte := _mitte if _lauf_finger >= 0 else Vector2(ABSTAND, size.y - ABSTAND)
	draw_circle(mitte, RADIUS, Color(0, 0, 0, 0.2))
	draw_arc(mitte, RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.5), 3.0, true)
	draw_circle(mitte + richtung * RADIUS, 36.0, Color(1, 0.85, 0.2, 0.8) if rennt() else Color(1, 1, 1, 0.6))
	var knopf := _knopf_mitte()
	draw_circle(knopf, KNOPF, Color(1, 1, 1, 0.45) if springt else Color(0, 0, 0, 0.2))
	draw_arc(knopf, KNOPF, 0, TAU, 48, Color(1, 1, 1, 0.5), 3.0, true)
	draw_polyline([knopf + Vector2(-22, 10), knopf + Vector2(0, -14), knopf + Vector2(22, 10)], Color(1, 1, 1, 0.9), 6.0, true)
