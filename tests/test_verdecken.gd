extends "res://tests/test_terrain.gd"
## Prueft das unsichtbare Hindernis, mit dem Huegel verdecken, was hinter ihnen liegt.
## Aufruf: godot --headless --path . --script res://tests/test_verdecken.gd


func _laufe() -> void:
	_pruefe_hindernis()
	await _pruefe_schalter()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _berge(groesse: int) -> TerrainDaten:
	var d := TerrainDaten.neu(groesse)
	var r := FastNoiseLite.new()
	r.seed = 5
	r.frequency = 0.02
	var n := d.punkte()
	for i in d.hoehen.size():
		d.hoehen[i] = r.get_noise_2d(i % n * 0.5, i / n * 0.5) * 25.0
	# Dazu eine senkrechte Klippe und eine schmale Schlucht, die schwierigsten Faelle.
	var p := _pinsel(W.PLATEAU, 10.0)
	p.stufe = 8.0
	_male(p, d, [Vector2(5, 5)])
	for z in range(0, n):
		d.hoehen[z * n + 41] -= 12.0
	return d


## Wie weit das Hindernis irgendwo ueber den Boden ragt. Negativ: ueberall darunter.
func _ueberstand(d: TerrainDaten, form: ArrayOccluder3D) -> float:
	var e := form.vertices
	var k := form.indices
	var schlimmster := -INF
	for i in range(0, k.size(), 3):
		for a: Vector3 in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.5, 0, 0.5), Vector3(0.34, 0.33, 0.33), Vector3(0.6, 0.2, 0.2), Vector3(0.2, 0.6, 0.2)]:
			var ort := e[k[i]] * a.x + e[k[i + 1]] * a.y + e[k[i + 2]] * a.z
			schlimmster = maxf(schlimmster, ort.y - d.hoehe_bei(Vector2(ort.x, ort.z)))
	return schlimmster


func _pruefe_hindernis() -> void:
	print("Hindernis")
	var d := _berge(128)
	var v := TerrainWelt.Verdecker.new()
	v.baue(d)
	var form := v.occluder as ArrayOccluder3D
	var hoch := _ueberstand(d, form)
	_pruefe(hoch < 0.0, "Ragt nirgends aus dem Boden (%.2f m darunter)" % -hoch)
	var box := AABB(form.vertices[0], Vector3.ZERO)
	for e in form.vertices:
		box = box.expand(e)
	_pruefe(is_equal_approx(box.size.x, 128.0) and is_equal_approx(box.size.z, 128.0) and form.indices.size() / 3 == 64 * 64 * 2, "Reicht ueber die ganze Karte")

	# Nach einem Pinselstrich genuegt der geaenderte Bereich.
	for fall: Array in [[W.TIEFER, Vector2(-20, 14)], [W.HOEHER, Vector2(63, -63)], [W.TIEFER, Vector2(-64, 64)]]:
		var vorher := d.hoehen.duplicate()
		_male(_pinsel(fall[0], 6.0), d, [fall[1], fall[1], fall[1]])
		var n := d.punkte()
		var von := Vector2i(n, n)
		var bis := Vector2i(-1, -1)
		for i in vorher.size():
			if vorher[i] != d.hoehen[i]:
				von = von.min(Vector2i(i % n, i / n))
				bis = bis.max(Vector2i(i % n, i / n))
		v.baue(d, Rect2i(von, bis - von + Vector2i.ONE))
		var ganz := TerrainWelt.Verdecker.new()
		ganz.baue(d)
		_pruefe(v.occluder.vertices == ganz.occluder.vertices and _ueberstand(d, v.occluder) < 0.0, "Strich bei %s: Teilumbau gleicht dem ganzen" % fall[1])
		ganz.free()
	v.baue(TerrainDaten.neu(64))
	_pruefe(v.occluder == null, "Flache Karten brauchen keins")
	v.free()


func _pruefe_schalter() -> void:
	print("Einstellung")
	var projekt: bool = ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false)
	var t := TerrainWelt.new()
	t.daten = _berge(64)
	root.add_child(t)
	_pruefe(t._verdecker == null and root.use_occlusion_culling == projekt, "Ohne die Einstellung aendert sich nichts")
	t.huegel_verdecken = true
	_pruefe(t._verdecker.occluder != null and root.use_occlusion_culling, "Einschalten genuegt, die Projekteinstellung ist nicht noetig")
	var alt: PackedVector3Array = t._verdecker.occluder.vertices
	t.wende_an(_male(_pinsel(W.TIEFER, 8.0), t.daten, [Vector2(3, 3), Vector2(3, 3)]).nachher)
	_pruefe(t._verdecker.occluder.vertices != alt and _ueberstand(t.daten, t._verdecker.occluder) < 0.0, "Folgt Aenderungen am Boden")
	t.baue_neu()
	_pruefe(t._verdecker != null and t._verdecker.occluder != null and t.find_children("*", "OccluderInstance3D", true, false).size() <= 1, "Uebersteht einen Neuaufbau")
	var zweite := TerrainWelt.new()
	zweite.daten = _berge(64)
	zweite.huegel_verdecken = true
	root.add_child(zweite)
	t.huegel_verdecken = false
	_pruefe(t._verdecker == null and root.use_occlusion_culling, "Eine Karte ausschalten laesst die andere in Ruhe")
	root.remove_child(zweite)
	_pruefe(root.use_occlusion_culling == projekt, "Ohne Karte gilt wieder die Projekteinstellung")
	root.add_child(zweite)
	await process_frame
	_pruefe(root.use_occlusion_culling, "Kommt die Karte zurueck, geht es weiter")
	zweite.free()
	t.free()
