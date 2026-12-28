extends CharacterBody3D
## Einfache Testfigur, laeuft und schwimmt: WASD oder Pfeiltasten bewegen, Umschalt rennt, Leertaste springt, Maus dreht die Kamera.
## Auf Handy und Tablet uebernimmt das touch.gd.

const Touch := preload("res://beispiel/touch.gd")

@export var geh_tempo := 4.0
@export var renn_tempo := 8.0

var _touch := Touch.new()

@onready var arm: SpringArm3D = $Arm
@onready var figur: Node3D = $Figur


func _ready() -> void:
	arm.add_excluded_object(get_rid())
	var ebene := CanvasLayer.new()
	ebene.add_child(_touch)
	add_child(ebene)
	_touch.gewischt.connect(_drehe.bind(0.005))
	if DisplayServer.get_name() != "headless" and not OS.has_feature("mobile"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION: # Godot meldet Beruehrungen zusaetzlich als Maus.
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_drehe(event.relative, 0.003)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _drehe(weg: Vector2, tempo: float) -> void:
	arm.rotation.y -= weg.x * tempo
	arm.rotation.x = clampf(arm.rotation.x - weg.y * tempo, -1.3, 0.1)


func _physics_process(delta: float) -> void:
	var tief := _wassertiefe()
	# Wer Grund unter den Fuessen hat, laeuft: So kommt man am Ufer wieder heraus.
	var schwimmt := tief > (1.3 if is_on_floor() else 1.0)
	if schwimmt:
		# Haelt den Kopf ueber Wasser. Die Stroemung schiebt das Terrain von selbst.
		velocity.y = move_toward(velocity.y, clampf((tief - 1.1) * 4.0, -2.0, 3.0), 30.0 * delta)
	else:
		velocity.y -= 18.0 * delta
	var eingabe := Vector2(
		float(_taste(KEY_D, KEY_RIGHT)) - float(_taste(KEY_A, KEY_LEFT)),
		float(_taste(KEY_S, KEY_DOWN)) - float(_taste(KEY_W, KEY_UP)))
	eingabe = (eingabe + _touch.richtung).limit_length()
	var richtung := Vector3(eingabe.x, 0, eingabe.y).rotated(Vector3.UP, arm.rotation.y)
	var tempo := renn_tempo if Input.is_key_pressed(KEY_SHIFT) or _touch.rennt() else geh_tempo
	if schwimmt:
		tempo *= 0.6
	velocity.x = move_toward(velocity.x, richtung.x * tempo, 30.0 * delta)
	velocity.z = move_toward(velocity.z, richtung.z * tempo, 30.0 * delta)
	if is_on_floor() and (Input.is_key_pressed(KEY_SPACE) or _touch.springt):
		velocity.y = 6.0
	move_and_slide()
	if richtung:
		figur.rotation.y = lerp_angle(figur.rotation.y, atan2(-richtung.x, -richtung.z), 12.0 * delta)


## So weit stehen die Fuesse unter dem Wasserspiegel.
func _wassertiefe() -> float:
	var ort := global_position
	var karte := TerrainWelt.karte_bei(self, ort)
	return karte.wasserhoehe_bei(ort) - ort.y if karte and karte.ist_wasser(ort) else 0.0


func _taste(a: Key, b: Key) -> bool:
	return Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b)
