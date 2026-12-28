extends "res://tests/test_terrain.gd"
## Prueft die Touch-Steuerung der Beispielszene mit echten Beruehrungen.
## Aufruf: godot --headless --path . --script res://tests/test_touch.gd

const Touch := preload("res://beispiel/touch.gd")

var _figur: CharacterBody3D
var _touch: Touch


func _laufe() -> void:
	# Ohne Fenster waere das Bild 64 x 64. Beide Groessen muessen gleich sein, sonst rechnet Godot die Finger um.
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var szene: Node = load("res://beispiel/beispiel.tscn").instantiate()
	root.add_child(szene)
	_figur = szene.get_node("Spieler")
	_touch = _figur._touch
	await _warte(60)
	await _pruefe_touch()
	await _pruefe_tasten()
	szene.free()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _warte(schritte: int) -> void:
	for i in schritte:
		await physics_frame


func _tippe(finger: int, ort: Vector2, gedrueckt: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = ort
	e.pressed = gedrueckt
	Input.parse_input_event(e)


func _wische(finger: int, ort: Vector2, weg: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = finger
	e.position = ort
	e.relative = weg
	Input.parse_input_event(e)


func _tempo() -> float:
	return Vector2(_figur.velocity.x, _figur.velocity.z).length()


func _pruefe_touch() -> void:
	print("Touch-Steuerung")
	var arm: SpringArm3D = _figur.arm
	var links := Vector2(200, _touch.size.y - 200)
	var rechts := Vector2(_touch.size.x * 0.7, 200)
	var knopf := _touch._knopf_mitte()
	_pruefe(not _touch.visible and _figur.is_on_floor() and _tempo() < 0.01, "Ohne Beruehrung unsichtbar, die Figur steht")

	_tippe(0, links, true)
	_wische(0, links + Vector2(0, -45), Vector2(0, -45))
	var vorher := _figur.global_position
	await _warte(30)
	var vorn := -arm.global_basis.z.slide(Vector3.UP).normalized()
	_pruefe(_touch.visible and absf(_tempo() - _figur.geh_tempo * 0.5) < 0.2, "Halb geschoben geht sie langsam: %.2f" % _tempo())
	_pruefe((_figur.global_position - vorher).slide(Vector3.UP).normalized().dot(vorn) > 0.95, "Nach oben schieben heisst vorwaerts")
	_wische(0, links + Vector2(0, -300), Vector2(0, -255))
	await _warte(30)
	_pruefe(_tempo() > _figur.geh_tempo + 1.0, "Bis zum Rand geschoben rennt sie: %.2f" % _tempo())

	var winkel := arm.rotation
	_tippe(1, rechts, true)
	_wische(1, rechts + Vector2(100, 0), Vector2(100, 0))
	await _warte(3)
	_pruefe(arm.rotation.y < winkel.y - 0.1 and _touch.richtung.length() > 0.95, "Der zweite Finger dreht die Kamera, der erste laeuft weiter")
	_tippe(1, rechts, false)
	_tippe(0, links, false)
	await _warte(60)
	_pruefe(_touch.richtung == Vector2.ZERO and _tempo() < 0.01, "Losgelassen bleibt sie stehen")

	_tippe(2, knopf, true)
	await _warte(4)
	_pruefe(_figur.velocity.y > 1.0, "Der Knopf springt")
	_tippe(2, knopf, false)
	await _warte(90)
	_pruefe(_figur.is_on_floor(), "Losgelassen springt sie nicht noch einmal")

	_tippe(0, links, true)
	_wische(0, links + Vector2(90, 0), Vector2(90, 0))
	await _warte(3)
	_touch.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_pruefe(_touch.richtung == Vector2.ZERO, "Beim Wechsel der App laeuft sie nicht weiter")
	_tippe(0, links, false)
	await _warte(60)


func _pruefe_tasten() -> void:
	print("Tastatur")
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.keycode = KEY_W
	e.pressed = true
	Input.parse_input_event(e)
	await _warte(30)
	_pruefe(absf(_tempo() - _figur.geh_tempo) < 0.3, "W laeuft wie bisher: %.2f" % _tempo())
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await _warte(5)
	var karten := get_nodes_in_group(&"terrain_welt")
	for schnell: bool in [true, false]:
		var h := InputEventKey.new()
		h.keycode = KEY_H
		h.pressed = true
		Input.parse_input_event(h)
		await process_frame # Eingaben kommen erst mit dem naechsten Bild an.
		await process_frame
		_pruefe(karten.size() == 2 and karten.all(func(t: TerrainWelt) -> bool: return t.ist_schnell() == schnell), "H stellt beide Karten auf %s" % ("schnell" if schnell else "voll"))
