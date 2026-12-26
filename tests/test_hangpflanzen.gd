extends "res://tests/test_terrain.gd"
## Prueft Baeume und Pflanzen an Abhaengen: wo sie wachsen, wie sie sich ausrichten und ob die Modelle passen.
## Aufruf: godot --headless --path . --script res://tests/test_hangpflanzen.gd

const HANGTYPEN: Array[String] = ["9a_hangkiefer", "9b_hangbaum", "9c_hangbusch", "9d_hangfarn", "9e_efeu", "9f_hangblumen"]
const S := TerrainObjektTyp.Standort


func _laufe() -> void:
	_pruefe_modelle()
	_pruefe_streuen()
	_pruefe_richtung()
	await _pruefe_welt()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _hang(steigung: float, richtung := Vector2.RIGHT, hoch := 10.0) -> TerrainDaten:
	var d := TerrainDaten.neu(64)
	var n := d.punkte()
	for i in d.hoehen.size():
		d.hoehen[i] = clampf(hoch * 0.5 - (Vector2(i % n, i / n) * 0.5 - Vector2.ONE * 32.0).dot(richtung) * steigung, 0.0, hoch)
	return d


func _pruefe_modelle() -> void:
	print("Modelle")
	for datei in HANGTYPEN:
		var typ := _typ(datei)
		var gut := typ.am_hang() and typ.szenen.size() > 0
		var hinweise := PackedStringArray()
		var ecken := 0
		for szene in typ.szenen:
			var v := TerrainWelt.Vorlage.new(szene)
			hinweise.append_array(v.pruefe(false, false, true))
			ecken = maxi(ecken, v.dreiecke())
			gut = gut and v.masse.position.z < (0.0 if typ.standort == S.HANG_AUFRECHT else 0.02) and v.masse.end.z > 0.1
			gut = gut and v.formen.size() == (1 if datei in ["9a_hangkiefer", "9b_hangbaum"] else 0)
		_pruefe(gut and hinweise.is_empty() and ecken < 1600, "%s: erfuellt das Spec-Sheet, hoechstens %d Dreiecke %s" % [typ.name, ecken, ", ".join(hinweise)])
	var verkehrt := Node3D.new()
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.position.z = -1.0
	verkehrt.add_child(m)
	m.owner = verkehrt
	var szene := PackedScene.new()
	szene.pack(verkehrt)
	verkehrt.free()
	_pruefe(TerrainWelt.Vorlage.new(szene).pruefe(false, false, true).size() == 1, "Ein Modell, das nach hinten zeigt, wird gemeldet")


func _orte(d: TerrainDaten, typ: TerrainObjektTyp) -> PackedVector2Array:
	var aus := PackedVector2Array()
	var nr := d.typen.find(typ)
	for i in range(0, d.objekte[nr].size() if nr >= 0 else 0, TerrainDaten.SCHRITT):
		aus.append(Vector2(d.objekte[nr][i], d.objekte[nr][i + 1]))
	return aus


func _pruefe_streuen() -> void:
	print("Streuen")
	var farn := _typ("9d_hangfarn")
	var busch := _typ("5_busch")
	for steigung: float in [1.0, 2.0, 8.0]:
		var d := _hang(steigung)
		var p := _pinsel(W.STREUEN, 6.0)
		p.staerke = 0.6
		p.streu_typen = [farn, busch] as Array[TerrainObjektTyp]
		var strecke: Array[Vector2] = []
		for i in 21:
			strecke.append(Vector2(0, -10 + i))
		var strich := _male(p, d, strecke)
		var falsch := 0
		var enge := INF
		var orte := _orte(d, farn)
		var stufen := {}
		for i in orte.size():
			var h := d.hoehe_bei(orte[i])
			stufen[int(h / 2.0)] = true
			falsch += int(d.normale_um(orte[i], 0.25).y >= 0.8)
			for k in i:
				enge = minf(enge, Vector3(orte[i].x, h, orte[i].y).distance_to(Vector3(orte[k].x, d.hoehe_bei(orte[k]), orte[k].y)))
		for ort in _orte(d, busch):
			falsch += int(d.normale_bei(ort).y <= 0.8)
		var flaeche := 20.0 * 10.0 * sqrt(1.0 + 1.0 / (steigung * steigung))
		_pruefe(falsch == 0 and orte.size() > flaeche * 0.12 and stufen.size() >= 5, "Steigung %.0f: %d Farne auf allen Hoehen der Wand, %d Buesche daneben" % [steigung, orte.size(), _orte(d, busch).size()])
		_pruefe(enge > 0.9, "Kleinster Abstand entlang der Wand %.2f m" % enge)
		p.umkehren = true
		p.streu_typen = [farn] as Array[TerrainObjektTyp]
		var buesche := _orte(d, busch).size()
		_male(p, d, strecke)
		_pruefe(_orte(d, farn).size() < orte.size() / 4 and _orte(d, busch).size() == buesche, "Umschalt entfernt nur den Farn")
		d.schreibe(strich.vorher)
		_pruefe(_orte(d, farn).is_empty(), "Rueckgaengig")
	var eben := TerrainDaten.neu(64)
	var p := _pinsel(W.STREUEN, 8.0)
	p.streu_typen = [farn] as Array[TerrainObjektTyp]
	_male(p, eben, [Vector2.ZERO])
	_pruefe(_orte(eben, farn).is_empty(), "Auf ebenem Boden waechst nichts")
	p.nur_passend = false
	_male(p, eben, [Vector2.ZERO])
	_pruefe(_orte(eben, farn).size() > 5, "Ausser man schaltet die Pruefung aus")


func _pruefe_richtung() -> void:
	print("Ausrichtung")
	for steigung: float in [0.8, 2.0, 8.0]:
		var gut := true
		for k in 8:
			var richtung := Vector2.from_angle(k * TAU / 8.0)
			var t := TerrainWelt.new()
			t.daten = _hang(steigung, richtung)
			for drehung: float in [0.0, 1.0, 3.0, 5.0]:
				for standort: TerrainObjektTyp.Standort in [S.HANG_AUFRECHT, S.HANG_ANLIEGEND]:
					var lage := t._lage_am_hang(Vector2.ZERO, drehung, 1.2, standort)
					var b := lage.basis.orthonormalized()
					var hinaus := Vector3(richtung.x, 0, richtung.y)
					gut = gut and lage.basis.determinant() > 0.0 and is_equal_approx(lage.basis.get_scale().x, 1.2) and absf(lage.origin.y - 5.0) < 0.35
					if standort == S.HANG_AUFRECHT:
						gut = gut and b.y.is_equal_approx(Vector3.UP) and b.z.dot(hinaus) > cos(deg_to_rad(28.5))
						gut = gut and (drehung != 0.0 or b.z.dot(hinaus) > 0.99)
					else:
						gut = gut and b.z.dot(Vector3(richtung.x * steigung, 1.0, richtung.y * steigung).normalized()) > 0.95 and b.y.y > 0.4
			t.free()
		_pruefe(gut, "Steigung %.1f in acht Richtungen: Vorderseite zeigt vom Hang weg" % steigung)
	var t := TerrainWelt.new()
	t.daten = TerrainDaten.neu(64)
	var flach := t._lage_am_hang(Vector2.ZERO, 1.0, 1.0, S.HANG_ANLIEGEND).basis
	var steht := t._lage_am_hang(Vector2.ZERO, 1.0, 1.0, S.HANG_AUFRECHT).basis
	_pruefe(flach.is_finite() and flach.z.is_equal_approx(Vector3.UP) and steht.is_finite() and steht.y.is_equal_approx(Vector3.UP), "Auch auf ebenem Boden gueltig")
	t.free()


func _pruefe_welt() -> void:
	print("In der Szene")
	var d := _hang(3.0)
	d.typen.assign([_typ("9a_hangkiefer")])
	d.objekte.assign([PackedFloat32Array([0, 0, 0, 1, 1, 0])])
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	await physics_frame
	await physics_frame
	var raum := t.get_world_3d().direct_space_state
	# Waagerecht auf den Stamm gezielt, der ein Stueck vor der Wand steht.
	var frage := PhysicsRayQueryParameters3D.create(Vector3(0.75, 6.0, 5), Vector3(0.75, 6.0, -5))
	var treffer := raum.intersect_ray(frage)
	_pruefe(not treffer.is_empty() and absf(treffer.position.z) < 0.6, "Der Stamm hat seine Kollision vor der Wand")
	var vorher := t._lage_am_hang(Vector2.ZERO, 0.0, 1.0, S.HANG_AUFRECHT)
	t.wende_an(_male(_pinsel(W.HOEHER, 6.0), d, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]).nachher)
	var block: Node3D = t._objekte.filter(func(o: Node3D) -> bool: return o != null)[0]
	var mm := (block.find_children("*", "MultiMeshInstance3D", true, false)[0] as MultiMeshInstance3D).multimesh
	_pruefe(mm.instance_count == 1 and t._lage_am_hang(Vector2.ZERO, 0.0, 1.0, S.HANG_AUFRECHT).origin.y > vorher.origin.y + 0.2, "Formt man den Hang um, geht der Baum mit")
	t.free()
	var pfad := "user://test_hangpflanzen.res"
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	var neu := ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainDaten
	_pruefe(neu.typen[0].standort == S.HANG_AUFRECHT and neu.objekte == d.objekte, "Speichern und laden")
	_pruefe(_typ("3_laubbaum").standort == S.BODEN and not _typ("1_hecke").am_hang(), "Bisherige Typen stehen weiter auf dem Boden")
	DirAccess.remove_absolute(pfad)
