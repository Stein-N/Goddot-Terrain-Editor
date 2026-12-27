extends "res://tests/test_terrain.gd"
## Prueft Seen, Fluesse, Stege und Sprungkanten.
## Aufruf: godot --headless --fixed-fps 60 --path . --script res://tests/test_wasser.gd

const LEER := TerrainDaten.KEIN_WASSER
const Felsen := preload("res://addons/terrain_editor/terrain_felsen.gd")


func _laufe() -> void:
	_pruefe_see()
	_pruefe_fluss()
	_pruefe_faelle()
	_pruefe_kantenuebergang()
	_pruefe_uebergang()
	_pruefe_fallrand()
	await _pruefe_felsen()
	_pruefe_kante()
	_pruefe_dateien()
	await _pruefe_ufer_begehen()
	await _pruefe_kante_begehen()
	_miss_wasser()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe_see() -> void:
	print("See")
	var d := TerrainDaten.neu(64)
	var strich := _male(_pinsel(W.SEE, 6.0), d, [Vector2.ZERO, Vector2(4, 0)])
	_pruefe(is_equal_approx(d.wasser_bei(Vector2.ZERO), -0.2) and is_equal_approx(d.hoehe_bei(Vector2.ZERO), -1.7), "Wasser steht knapp unter dem Ufer, 1,5 m tief")
	_pruefe(d.wasser_bei(Vector2(-7, 0)) == LEER and d.hoehe_bei(Vector2(-9, 0)) == 0.0, "Ausserhalb bleibt es trocken und eben")
	_pruefe(d.boden_bei(Vector2(-5.8, 0)) == B.SAND, "Rund um den See liegt Sand")
	var hoehen := d.hoehen.duplicate()
	var wasser := d.wasser.duplicate()
	d.schreibe(strich.vorher)
	_pruefe(d.wasser_bei(Vector2.ZERO) == LEER and d.hoehen == TerrainDaten.neu(64).hoehen, "Rueckgaengig laesst See und Becken verschwinden")
	d.schreibe(strich.nachher)
	_pruefe(d.hoehen == hoehen and d.wasser == wasser, "Wiederholen bringt beides zurueck")
	_male(_pinsel(W.SEE, 4.0), d, [Vector2(6, 0), Vector2(14, 0)])
	_pruefe(is_equal_approx(d.wasser_bei(Vector2(14, 0)), -0.2) and d.hoehe_bei(Vector2(6, 0)) < -1.5, "Im Wasser ansetzen vergroessert den See auf gleicher Hoehe")
	var p := _pinsel(W.SEE, 3.0)
	p.umkehren = true
	_male(p, d, [Vector2(14, 0)])
	_pruefe(d.wasser_bei(Vector2(14, 0)) == LEER and d.hoehe_bei(Vector2(14, 0)) >= -0.01 and d.wasser_bei(Vector2.ZERO) > LEER, "Umschalt schuettet nur den Kreis zu")

	d = TerrainDaten.neu(64)
	for i in 6:
		_male(_pinsel(W.HOEHER, 12.0), d, [Vector2(6, 0)])
	_male(_pinsel(W.SEE, 5.0), d, [Vector2.ZERO])
	var offen := 0
	for i in 64:
		var ort := Vector2.from_angle(i * TAU / 64.0) * 5.05
		if d.wasser_bei(ort) > LEER:
			offen += 1
	_pruefe(offen == 0, "Auch am Hang ist der See ringsum vom Ufer eingefasst")


func _pruefe_fluss() -> void:
	print("Fluss")
	var d := TerrainDaten.neu(64)
	_plateau(d, Vector2(-20, 0), 8.0)
	_male(_pinsel(W.SEE, 6.0), d, [Vector2(20, 0)])
	# Von unten nach oben gezogen: die Fliessrichtung darf nicht davon abhaengen.
	_ziehe(_pinsel(W.FLUSS, 2.0), d, Vector2(20, 0), Vector2(-20, 0))
	var bergauf := 0.0
	var trocken := 0
	var letzter := INF
	for i in range(-38, 40):
		var w := d.wasser_bei(Vector2(i * 0.5, 0))
		if w == LEER:
			trocken += 1
		else:
			bergauf = maxf(bergauf, w - letzter)
			letzter = w
	_pruefe(trocken == 0, "Der Fluss ist von der Quelle bis zum See durchgehend nass")
	_pruefe(bergauf < 0.001 and d.wasser_bei(Vector2(-18, 0)) > 1.5, "Er fliesst vom Plateau nur abwaerts (von %.1f m)" % d.wasser_bei(Vector2(-18, 0)))
	_pruefe(is_equal_approx(d.wasser_bei(Vector2(20, 3)), -0.2), "Der Spiegel des Sees bleibt unveraendert")


var _splitter := 0


func _pruefe_kantenuebergang() -> void:
	print("Sprungkanten gehen sauber ins Gelaende ueber")
	for fall: Array in [["eben", 0.8, 0.0], ["eben, hoch", 2.0, 0.0], ["huegelig", 0.8, 1.0], ["huegelig, hoch", 1.5, 1.0]]:
		var d := TerrainDaten.neu(64)
		for i in d.hoehen.size():
			d.hoehen[i] = fall[2] * (0.9 * sin((i % 129) * 0.09) + 0.7 * sin((i / 129) * 0.11))
		var vorher := d.hoehen.duplicate()
		var pfad := PackedVector2Array()
		for i in 40:
			pfad.append(Vector2(-10 + i * 0.5, sin(i * 0.22) * 2.2))
		var p := _pinsel(W.KANTE, 1.0)
		p.kanten_hoehe = fall[1]
		p.beginne(d, pfad[0])
		p.linie(Pinsel.glaette_pfad(pfad))
		p.beende()
		var t := TerrainWelt.new()
		t.daten = d
		root.add_child(t)
		var felder := (t._kanten.mesh as ArrayMesh).surface_get_arrays(0)
		var orte: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
		var ecken: PackedInt32Array = felder[Mesh.ARRAY_INDEX]
		# Zeile 0 bis 4 der acht Zeilen je Schritt bilden die Platte. Dort darf das Gelaende nirgends durchstechen.
		var stiche := 0
		var hoechster := 0.0
		var hinten := 0.0
		for i in range(0, ecken.size(), 3):
			var zeile := (i / 6) % 8
			# Wo der Absatz zu den Enden hin fast verschwindet, taucht die Platte mit Absicht buendig in den Boden.
			var reihe := ecken[i] / 10 * 10
			if zeile > 4 or orte[reihe + 8].y - orte[reihe + 9].y < 0.3 or orte[mini(reihe + 18, orte.size() - 2)].y - orte[mini(reihe + 19, orte.size() - 1)].y < 0.3:
				continue
			for anteil: Vector2 in [Vector2(0.33, 0.33), Vector2(0.1, 0.1), Vector2(0.8, 0.1), Vector2(0.1, 0.8), Vector2(0.45, 0.45)]:
				var a := orte[ecken[i]]
				var o := a + (orte[ecken[i + 1]] - a) * anteil.x + (orte[ecken[i + 2]] - a) * anteil.y
				var ueber := t._gezeichnete_hoehe(Vector2(o.x, o.z)) - o.y
				# Die hinterste Zeile taucht aus dem Boden auf und darf darunter liegen, aber keine Stufe bilden.
				if zeile == 0:
					hinten = maxf(hinten, absf(ueber))
				elif zeile > 1 and ueber > 0.0:
					stiche += 1
					hoechster = maxf(hoechster, ueber)
		var anteil_stiche := stiche / (ecken.size() / 3.0 * 5.0)
		# Keine Knicke im Anstieg: Die Steigung aendert sich von Punkt zu Punkt nur wenig.
		var knick := 0.0
		for i in range(260, 129 * 127):
			var x := i % 129
			if x < 2 or x > 126:
				continue
			var ort := Vector2(x, i / 129) * 0.5 - Vector2.ONE * 32.0
			var nah := INF
			for q in pfad:
				nah = minf(nah, ort.distance_to(q))
			if nah < 1.6 or nah > 12.0:
				continue
			var h := PackedFloat32Array([d.hoehen[i - 1] - vorher[i - 1], d.hoehen[i] - vorher[i], d.hoehen[i + 1] - vorher[i + 1], d.hoehen[i - 129] - vorher[i - 129], d.hoehen[i + 129] - vorher[i + 129]])
			knick = maxf(knick, maxf(absf(h[0] - 2.0 * h[1] + h[2]), absf(h[3] - 2.0 * h[1] + h[4])))
		_pruefe(anteil_stiche < 0.003 and hinten < 0.06 and knick < 0.15 * fall[1], "%s: Durchstiche %.1f %% (%.3f m), hinten %.3f m, groesster Knick %.3f m" % [fall[0], anteil_stiche * 100.0, hoechster, hinten, knick])
		t.free()


## Zahl der Wasserfaelle, die wirklich angezeigt werden.
func _sichtbare_faelle(d: TerrainDaten) -> int:
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var mesh := t._faelle.mesh
	var tris := mesh.get_faces().size() / 3 if mesh else 0
	# Die Wasserflaeche selbst darf nirgends steil sein, sonst ragen Splitter neben dem Fall heraus.
	for flaeche in t._wasser:
		if flaeche.mesh:
			var f := flaeche.mesh.get_faces()
			for i in range(0, f.size(), 3):
				var hoch := maxf(f[i].y, maxf(f[i + 1].y, f[i + 2].y)) - minf(f[i].y, minf(f[i + 1].y, f[i + 2].y))
				if hoch > 0.5:
					_splitter += 1
	t.free()
	return tris


func _pruefe_lauf(d: TerrainDaten, a: Vector2, b: Vector2, was: String) -> void:
	var bergauf := 0.0
	var trocken := 0
	var letzter := INF
	var schritte := int(a.distance_to(b) / 0.5)
	for i in schritte + 1:
		var w := d.wasser_bei(a.lerp(b, i / float(schritte)))
		if w == LEER:
			trocken += 1
		else:
			bergauf = maxf(bergauf, w - letzter)
			letzter = w
	_pruefe(trocken == 0 and bergauf < 0.01, "%s: durchgehend nass, nie bergauf (trocken %d, bergauf %.2f)" % [was, trocken, bergauf])


func _pruefe_faelle() -> void:
	print("Wasserfaelle")
	for hoehe: float in [2.0, 6.0]:
		var d := TerrainDaten.neu(64)
		var p := _pinsel(W.PLATEAU, 9.0)
		p.eckig = true
		p.stufe = hoehe
		_male(p, d, [Vector2(-15, 0)])
		var trocken := d.gesamt()
		var strich := _ziehe(_pinsel(W.FLUSS, 2.0), d, Vector2(-20, 0), Vector2(20, 0))
		_pruefe_lauf(d, Vector2(-19, 0), Vector2(19, 0), "Klippe %.0f m" % hoehe)
		_pruefe(d.faelle.size() == 4 and _sichtbare_faelle(d) > 0, "Klippe %.0f m: genau ein Wasserfall" % hoehe)
		_pruefe(is_equal_approx(d.wasser_bei(Vector2(-8, 0)), hoehe - 0.2) and is_equal_approx(d.wasser_bei(Vector2(-4, 0)), -0.2), "Klippe %.0f m: oben und unten steht das Wasser eben" % hoehe)
		var nachher := d.gesamt()
		d.schreibe(strich.vorher)
		_pruefe(d.faelle.is_empty() and d.hoehen == trocken.hoehen, "Rueckgaengig stellt die Klippe her")
		d.schreibe(strich.nachher)
		_pruefe(d.faelle == nachher.faelle and d.wasser == nachher.wasser, "Wiederholen bringt den Wasserfall zurueck")
		_ziehe(_pinsel(W.FLUSS, 2.0), d, Vector2(20, 0), Vector2(-20, 0))
		_pruefe(d.faelle.size() == 4, "Nachziehen verdoppelt ihn nicht, auch von unten nach oben")
		p = _pinsel(W.SEE, 5.0)
		p.umkehren = true
		_male(p, d, [Vector2(-3, 0)])
		_pruefe(_sichtbare_faelle(d) == 0, "Zuschuetten laesst ihn verschwinden")

	_pruefe(_splitter == 0, "Neben den Faellen ragen keine Wassersplitter heraus (%d)" % _splitter)
	# Klippe schraeg zum Fluss.
	var d := TerrainDaten.neu(64)
	for i in 129:
		for k in 129:
			d.hoehen[i * 129 + k] = 3.0 if k + i * 0.7 < 110 else 0.0
	_ziehe(_pinsel(W.FLUSS, 2.5), d, Vector2(-20, 0), Vector2(20, 0))
	_pruefe_lauf(d, Vector2(-19, 0), Vector2(19, 0), "Schraege Klippe")
	var quer := TerrainDaten.sprungrichtung(Vector2(d.faelle[0], d.faelle[1]), Vector2(d.faelle[2], d.faelle[3]))
	_pruefe(d.faelle.size() == 4 and quer.dot(Vector2(1, 0.7).normalized()) > 0.97, "Schraege Klippe: der Fall folgt ihrem Verlauf")

	# Langer Steilhang, 55 Grad auf 8 m, und ein sanfter Huegel.
	for fall: Array in [[1.43, "Steilhang", true], [0.4, "Sanfter Hang", false]]:
		d = TerrainDaten.neu(64)
		for i in 129:
			for k in 129:
				d.hoehen[i * 129 + k] = clampf((8.0 - (k * 0.5 - 32.0 + 4.0)) * fall[0], 0.0, 8.0 * fall[0])
		_ziehe(_pinsel(W.FLUSS, 2.0), d, Vector2(-20, 0), Vector2(20, 0))
		_pruefe_lauf(d, Vector2(-19, 0), Vector2(19, 0), fall[1])
		_pruefe((d.faelle.size() / 4 >= 2) == fall[2] and (d.faelle.is_empty() != fall[2]), "%s: %d Wasserfaelle" % [fall[1], d.faelle.size() / 4])


func _kante_von(d: TerrainDaten, a: Vector2, b: Vector2, umgekehrt := false) -> Dictionary:
	var p := _pinsel(W.KANTE)
	p.umkehren = umgekehrt
	return _ziehe(p, d, a, b)


func _pruefe_kante() -> void:
	print("Sprungkante")
	var d := TerrainDaten.neu(64)
	var strich := _kante_von(d, Vector2(-8, 0), Vector2(8, 0))
	_pruefe(d.hoehe_bei(Vector2(0, -0.5)) > 0.72 and absf(d.hoehe_bei(Vector2(0, 0.5))) < 0.01, "Der Boden faellt an der Linie 0,8 m ab")
	_pruefe(d.hoehe_bei(Vector2(0, -2)) < 0.8 and d.hoehe_bei(Vector2(0, -5)) < 0.1 and d.hoehe_bei(Vector2(0, -8)) < 0.001, "Dahinter steigt er sanft an")
	d.schreibe(strich.vorher)
	_pruefe(d.kanten.is_empty() and d.hoehe_bei(Vector2.ZERO) == 0.0, "Rueckgaengig entfernt Kante und Anstieg")
	_kante_von(d, Vector2(-8, 0), Vector2(8, 0), true)
	_pruefe(absf(d.hoehe_bei(Vector2(0, -0.5))) < 0.01 and d.hoehe_bei(Vector2(0, 1)) > 0.6, "Umschalt dreht die Richtung um")
	strich = _male(_pinsel(W.RADIERER, 3.0), d, [Vector2.ZERO])
	_pruefe(d.kanten.size() / 4 < 16 and d.kanten.size() > 0, "Der Radierer entfernt nur das Stueck im Kreis")
	d.schreibe(strich.vorher)
	_pruefe(d.kanten.size() / 4 == 16, "Rueckgaengig holt es zurueck")


func _pruefe_dateien() -> void:
	print("Groesse und Speichern")
	var d := TerrainDaten.neu(64)
	_male(_pinsel(W.SEE, 6.0), d, [Vector2(5, 5)])
	_kante_von(d, Vector2(-20, -10), Vector2(-8, -10))
	d.schreibe(d.in_groesse(128))
	_pruefe(d.ist_gueltig() and is_equal_approx(d.wasser_bei(Vector2(5, 5)), -0.2) and d.kanten.size() == 48, "Kartengroesse aendern behaelt Wasser und Kanten")
	var pfad := "user://test_wasser.res"
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	var e: TerrainDaten = ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE)
	_pruefe(e.wasser == d.wasser and e.kanten == d.kanten, "Laedt unveraendert")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pfad))


## Laesst eine Figur in eine Richtung laufen und liefert ihre letzte Position.
func _gehe(start: Vector3, richtung: Vector3, takte: int, springt := false) -> Vector3:
	var k := CharacterBody3D.new()
	var form := CollisionShape3D.new()
	form.shape = CapsuleShape3D.new()
	form.shape.radius = 0.3
	form.shape.height = 1.6
	form.position.y = 0.8
	k.add_child(form)
	k.position = start
	k.floor_snap_length = 0.3
	root.add_child(k)
	_terrain.spieler = k
	for i in takte:
		await physics_frame
		var y := k.velocity.y - 18.0 / 60.0
		if springt and k.is_on_floor():
			y = 6.0
		k.velocity = richtung * 4.0 + Vector3.UP * y
		k.move_and_slide()
	var ende := k.position
	_terrain.spieler = null
	k.queue_free()
	return ende


var _terrain: TerrainWelt


func _baue(d: TerrainDaten) -> void:
	if _terrain:
		_terrain.queue_free()
	_terrain = TerrainWelt.new()
	_terrain.daten = d
	root.add_child(_terrain)
	for i in 6:
		await physics_frame


func _pruefe_ufer_begehen() -> void:
	print("Am Wasser laufen")
	var d := TerrainDaten.neu(64)
	_male(_pinsel(W.SEE, 6.0), d, [Vector2.ZERO])
	_ziehe(_reihe(_typ("6_steg"), 1.0), d, Vector2(-8, 3), Vector2(8, 3))
	await _baue(d)
	var ereignisse := { rein = 0, raus = 0 }
	_terrain.wasser_betreten.connect(func() -> void: ereignisse.rein += 1)
	_terrain.wasser_verlassen.connect(func() -> void: ereignisse.raus += 1)
	var e: Vector3 = await _gehe(Vector3(-12, 0.1, -1), Vector3.RIGHT, 300)
	_pruefe(e.x < -4.0 and e.y > -0.6, "Am Ufer ist Schluss (x = %.1f, y = %.1f)" % [e.x, e.y])
	e = await _gehe(Vector3(-12, 0.1, -1), Vector3.RIGHT, 300, true)
	_pruefe(Vector2(e.x, e.z).length() > 5.2, "Auch mit Springen (%.1f m bis zur Mitte)" % Vector2(e.x, e.z).length())
	e = await _gehe(Vector3(0, -1.5, -1), Vector3.LEFT, 200)
	_pruefe(e.x < -7.0 and e.y > -0.1, "Aus dem Wasser kommt man heraus (x = %.1f)" % e.x)
	ereignisse.rein = 0
	ereignisse.raus = 0
	_pruefe(is_equal_approx(_terrain.laenge_von(_typ("6_steg")), 1.0), "Der Steg folgt der eingestellten Laengsachse")
	e = await _gehe(Vector3(-12, 0.1, 3), Vector3.RIGHT, 360)
	_pruefe(e.x > 9.0 and ereignisse.rein == 0, "Ueber den Steg kommt man trocken hinueber (x = %.1f)" % e.x)
	_terrain.wasser_sperrt = false
	e = await _gehe(Vector3(-12, 0.1, -1), Vector3.RIGHT, 420)
	_pruefe(e.x > 9.0 and ereignisse.rein == 1 and ereignisse.raus == 1, "Ohne Sperre geht es hindurch, mit Signalen %s (x = %.1f)" % [ereignisse, e.x])
	_pruefe(_terrain.boden_bei(Vector3.ZERO) == &"Wasser" and _terrain.ist_wasser(Vector3.ZERO) and not _terrain.ist_wasser(Vector3(-12, 0, 0)), "Abfragen erkennen Wasser")


func _pruefe_kante_begehen() -> void:
	print("Ueber Sprungkanten laufen")
	var d := TerrainDaten.neu(64)
	_kante_von(d, Vector2(-10, 0), Vector2(10, 0))
	_ziehe(_pinsel(W.KANTE), d, Vector2(-20, -20), Vector2(-12, -12))
	await _baue(d)
	var richtungen: Array[Vector3] = []
	_terrain.sprungkante.connect(func(r: Vector3) -> void: richtungen.append(r))
	var e: Vector3 = await _gehe(Vector3(0, 0.1, -8), Vector3.BACK, 240)
	_pruefe(e.z > 5.0 and richtungen.size() == 1 and richtungen[0].is_equal_approx(Vector3.BACK), "Hinunter geht es, das Signal kommt einmal (z = %.1f)" % e.z)
	e = await _gehe(Vector3(0, 0.1, 8), Vector3.FORWARD, 240)
	_pruefe(e.z > 0.4, "Hinauf nicht (z = %.1f)" % e.z)
	e = await _gehe(Vector3(0, 0.1, 8), Vector3.FORWARD, 300, true)
	_pruefe(e.z > 0.4 and richtungen.size() == 1, "Auch nicht mit Springen (z = %.1f)" % e.z)
	var quer := Vector3(1, 0, -1).normalized()
	e = await _gehe(Vector3(-20, 0.1, -12), quer, 240, true)
	_pruefe((e - Vector3(-16, 0, -16)).dot(quer) < 0.0, "Schraege Kanten halten ebenso auf")
	_male(_pinsel(W.EBNEN, 14.0), d, [Vector2(0, 6), Vector2(0, -2)])
	_terrain.aktualisiere(d.alles(), TerrainDaten.Ebene.HOEHE)
	e = await _gehe(Vector3(0, 0.1, 8), Vector3.FORWARD, 240)
	_pruefe(e.z < -5.0, "Eingeebnet bleibt keine unsichtbare Wand zurueck (z = %.1f)" % e.z)


func _miss_wasser() -> void:
	print("Tempo (128 m)")
	var d := TerrainDaten.neu(128)
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var p := _pinsel(W.SEE, 7.5)
	p.beginne(d, Vector2.ZERO)
	var start := Time.get_ticks_usec()
	for i in 10:
		t.vorschau(p.tupfe(Vector2(i, 0)), p.tupfer_ebenen)
	print("  See-Pinsel 15 m, je Abdruck:  %.1f ms" % ((Time.get_ticks_usec() - start) / 10000.0))
	p.beende()
	_male(_pinsel(W.SEE, 30.0), d, [Vector2.ZERO])
	start = Time.get_ticks_usec()
	t.baue_neu()
	print("  Karte mit 60-m-See aufbauen:  %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	t.free()


## Werte eines Kanals (0: vor der Kante, 1: im Becken) an allen Wasserpunkten: [Ort, Bahn, Zeit, Naehe].
func _stroemung(t: TerrainWelt, kanal: int) -> Array:
	var aus := []
	for w in t._wasser:
		if w.mesh:
			var felder := (w.mesh as ArrayMesh).surface_get_arrays(0)
			var werte: PackedFloat32Array = felder[Mesh.ARRAY_CUSTOM0 + kanal]
			for i in felder[Mesh.ARRAY_VERTEX].size():
				aus.append([felder[Mesh.ARRAY_VERTEX][i], werte[i * 4], werte[i * 4 + 1], werte[i * 4 + 2]])
	return aus


## Hoehen der sichtbaren Wasserflaeche an diesem Ort.
func _wasserflaeche(t: TerrainWelt, ort: Vector2) -> Array[float]:
	var aus: Array[float] = []
	for w in t._wasser:
		if w.mesh == null or not w.mesh.get_aabb().grow(0.1).intersects_segment(Vector3(ort.x, 50, ort.y), Vector3(ort.x, -50, ort.y)):
			continue
		var felder := (w.mesh as ArrayMesh).surface_get_arrays(0)
		var punkte: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
		var ecken: PackedInt32Array = felder[Mesh.ARRAY_INDEX]
		for i in range(0, ecken.size(), 3):
			var treffer: Variant = Geometry3D.segment_intersects_triangle(Vector3(ort.x, 50, ort.y), Vector3(ort.x, -50, ort.y), punkte[ecken[i]], punkte[ecken[i + 1]], punkte[ecken[i + 2]])
			if treffer != null:
				aus.append(treffer.y)
	return aus


## Wie weit die Unterkante der Wasserfaelle hoechstens ueber dem Wasser haengt. Unter 0 ist sie eingetaucht.
## Rechnet mit der groessten Woelbung, die der Shader dort erzeugt.
func _luft_am_fuss(t: TerrainWelt) -> float:
	var felder := (t._faelle.mesh as ArrayMesh).surface_get_arrays(0)
	var orte: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
	var bahnen: PackedVector2Array = felder[Mesh.ARRAY_TEX_UV]
	var luft := -INF
	for i in orte.size():
		# Letzte Reihe eines Falls: Danach faengt die Zeit von vorn an oder das Mesh ist zu Ende.
		var j := i
		while j < orte.size() and bahnen[j].y == bahnen[i].y:
			j += 1
		if j < orte.size() and bahnen[j].y > bahnen[i].y:
			continue
		var hub: float = felder[Mesh.ARRAY_NORMAL][i].y * felder[Mesh.ARRAY_CUSTOM0][i * 4 + 2] * 2.4
		var spiegel := t.daten.wasser_bei(Vector2(orte[i].x, orte[i].z))
		luft = maxf(luft, orte[i].y + hub - maxf(spiegel, t.daten.hoehe_bei(Vector2(orte[i].x, orte[i].z))))
	return luft


func _pruefe_uebergang() -> void:
	print("Uebergang vom Fluss zum Wasserfall")
	var d := TerrainDaten.neu(64)
	var p := _pinsel(W.PLATEAU, 9.0)
	p.eckig = true
	p.stufe = 5.0
	_male(p, d, [Vector2(-15, 0)])
	_ziehe(_pinsel(W.FLUSS, 2.0), d, Vector2(-23, 0), Vector2(24, 0))
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	_pruefe(t._fall_liste.size() == 1, "Ein sichtbarer Wasserfall")
	var fall: Dictionary = t._fall_liste[0]
	var kante: float = fall.mitte.x

	# So breit wie der Fluss: Rand des Tuchs hinter der Kante gegen das Ufer davor.
	var ufer := []
	for seite: float in [-1.0, 1.0]:
		var z := 0.0
		while d.wasser_bei(Vector2(kante - 1.0, z)) > LEER:
			z += 0.02 * seite
		ufer.append(z)
	var rand := [INF, -INF]
	for o: Vector3 in (t._faelle.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if o.x > kante:
			rand = [minf(rand[0], o.z), maxf(rand[1], o.z)]
	_pruefe(absf(rand[0] - ufer[0]) < 0.1 and absf(rand[1] - ufer[1]) < 0.1, "Der Fall ist so breit wie der Fluss (%.2f m, Fluss %.2f m)" % [rand[1] - rand[0], ufer[1] - ufer[0]])

	# Zum Rand hin zieht das Wasser immer staerker, weit weg bleibt der Fluss ruhig.
	var zug := _stroemung(t, 0).filter(func(w: Array) -> bool: return absf(w[0].z) < 0.3 and w[0].x < kante)
	zug.sort_custom(func(a: Array, b: Array) -> bool: return a[0].x < b[0].x)
	var steigend := true
	for i in range(1, zug.size()):
		steigend = steigend and zug[i][3] >= zug[i - 1][3] - 0.001 and zug[i][2] >= zug[i - 1][2] - 0.001
	_pruefe(steigend and zug[0][3] == 0.0 and zug[-1][3] > 0.99, "Vor der Kante zieht das Wasser immer staerker an")
	var becken := _stroemung(t, 1).filter(func(w: Array) -> bool: return absf(w[0].z) < 0.3 and w[0].x > kante + fall.weit)
	becken.sort_custom(func(a: Array, b: Array) -> bool: return a[0].x < b[0].x)
	_pruefe(becken[0][3] > 0.9 and becken[-1][3] == 0.0, "Im Becken beruhigt es sich wieder")

	# Auf dem Fluss muessen Tuch und Wasserflaeche dieselbe Bahn haben, sonst saehe man eine Naht.
	var felder := (t._faelle.mesh as ArrayMesh).surface_get_arrays(0)
	var orte: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
	var bahnen: PackedVector2Array = felder[Mesh.ARRAY_TEX_UV]
	var naht := 0.0
	var tuch_vor := 0
	var letzte := {}
	var vorwaerts := true
	for i in orte.size():
		if orte[i].x < kante:
			tuch_vor += 1
			var v := PackedFloat32Array()
			TerrainWelt._fuege_stroemung_an(v, PackedFloat32Array(), t._fall_liste, orte[i])
			naht = maxf(naht, maxf(absf(v[0] - bahnen[i].x), absf(v[1] - bahnen[i].y)))
	var breite := 0
	while bahnen[breite + 1].y == bahnen[0].y:
		breite += 1
	for i in range(breite + 1, bahnen.size()):
		vorwaerts = vorwaerts and bahnen[i].y > bahnen[i - breite - 1].y
	_pruefe(tuch_vor > 10 and naht < 0.001, "Fluss und Wasserfall teilen dieselbe Stroemung (Abweichung %.4f)" % naht)
	_pruefe(vorwaerts, "Sie laeuft bis zum Fuss immer vorwaerts")

	# Neben der Kante haengt kein Wasser in der Luft.
	var haengt := 0
	for w in t._wasser:
		if w.mesh:
			var f := (w.mesh as ArrayMesh).surface_get_arrays(0)
			for i in f[Mesh.ARRAY_VERTEX].size():
				var o: Vector3 = f[Mesh.ARRAY_VERTEX][i]
				if d.wasser_bei(Vector2(o.x, o.z)) == LEER and f[Mesh.ARRAY_TEX_UV][i].x > 0.05:
					haengt += 1
	_pruefe(haengt == 0, "Kein Wasser neben der Kante in der Luft (%d)" % haengt)

	# Je mehr Wasser der Fluss bringt, desto dicker faellt es.
	var dicken: Array[float] = []
	var luft: Array[float] = []
	for fluss: Array in [[1.2, 1.0, 0.8], [2.0, 1.5, 1.0], [4.5, 3.0, 2.0]]:
		var e := TerrainDaten.neu(64)
		var q := _pinsel(W.PLATEAU, 14.0)
		q.eckig = true
		q.stufe = 6.0
		_male(q, e, [Vector2(-18, 0)])
		q = _pinsel(W.FLUSS, fluss[0])
		q.tiefe = fluss[1]
		q.stroemung = fluss[2]
		_ziehe(q, e, Vector2(-28, 0), Vector2(28, 0))
		var w := TerrainWelt.new()
		w.daten = e
		root.add_child(w)
		var f: Dictionary = w._fall_liste[0]
		dicken.append(snappedf(f.dick, 0.01))
		# Der Koerper ist geschlossen und reicht nicht in die Klippe.
		var vorn_: PackedVector3Array = (w._faelle.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var hinten_: PackedVector3Array = (w._faelle.mesh as ArrayMesh).surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
		var dickste := 0.0
		var im_fels := 0
		for i in vorn_.size():
			if vorn_[i].y < f.oben - 1.0 and vorn_[i].y > f.unten + 0.5:
				dickste = maxf(dickste, vorn_[i].distance_to(hinten_[i]))
				if hinten_[i].y < e.hoehe_bei(Vector2(hinten_[i].x, hinten_[i].z)):
					im_fels += 1
		_pruefe(dickste > f.dick * 0.5 and im_fels == 0, "Fluss %.0f m breit: %.2f m dicker Wasserfall, frei vor dem Fels (%d)" % [fluss[0] * 2, dickste, im_fels])
		for dicke: float in [0.3, 1.0, 3.0]:
			w.wasserfall_dicke = dicke
			w._baue_faelle()
			luft.append(snappedf(_luft_am_fuss(w), 0.01))
		w.free()
	_pruefe(luft.all(func(l: float) -> bool: return l < -0.05 and l > -0.8), "Der Fall endet knapp unter Wasser, auch wo ihn der Shader hebt %s" % [luft])
	_pruefe(dicken[0] < dicken[1] and dicken[1] < dicken[2], "Mehr Fluss gibt einen dickeren Fall %s" % [dicken])

	# Mehrere Faelle am Steilhang werden nach unten nicht breiter.
	var hang := TerrainDaten.neu(64)
	for i in 129:
		for k in 129:
			hang.hoehen[i * 129 + k] = clampf((8.0 - (k * 0.5 - 28.0)) * 1.43, 0.0, 11.4)
	_ziehe(_pinsel(W.FLUSS, 2.5), hang, Vector2(-28, 0), Vector2(28, 0))
	var u := TerrainWelt.new()
	u.daten = hang
	root.add_child(u)
	var breiten := u._fall_liste.map(func(f: Dictionary) -> float: return snappedf(f.a.distance_to(f.b), 0.01))
	_pruefe(breiten.size() >= 2 and breiten.max() - breiten[0] < 0.2, "Faelle hintereinander bleiben gleich breit %s" % [breiten])
	_pruefe(_luft_am_fuss(u) < 0.0, "Auch am Steilhang endet jeder unter Wasser (%.2f m)" % _luft_am_fuss(u))
	u.free()

	# Hat der Fluss vor der Kante Gefaelle, liegt das Tuch trotzdem ueberall knapp auf dem Wasser.
	for schraeg: float in [0.0, 5.0]:
		var e := TerrainDaten.neu(64)
		for i in e.hoehen.size():
			var m := (i % 129) * 0.5 - 32.0
			e.hoehen[i] = 6.0 if m < -10 else (3.5 - (m + 10) * 0.09 if m < 8 else 0.0)
		_ziehe(_pinsel(W.FLUSS, 2.5), e, Vector2(-28, -schraeg), Vector2(28, schraeg))
		var w := TerrainWelt.new()
		w.daten = e
		root.add_child(w)
		var f: Dictionary = w._fall_liste[1]
		var gefaelle: float = e.wasser_bei(f.mitte - f.vorn * 2.0) - f.oben
		var abstand := [INF, -INF]
		for o: Vector3 in (w._faelle.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var ab := Vector2(o.x, o.z) - f.mitte as Vector2
			if ab.dot(f.vorn) < -0.8 and ab.dot(f.vorn) > -2.3 and e.wasser_bei(Vector2(o.x, o.z)) > LEER:
				for flaeche: float in _wasserflaeche(w, Vector2(o.x, o.z)):
					abstand = [minf(abstand[0], o.y - flaeche), maxf(abstand[1], o.y - flaeche)]
		_pruefe(gefaelle > 0.04 and abstand[0] > 0.005 and abstand[1] < 0.06, "Zweiter Fall bei Gefaelle (%.2f m auf 2 m): Tuch liegt %.3f bis %.3f m ueber dem Wasser" % [gefaelle, abstand[0], abstand[1]])
		w.free()

	# Neben dem Fall bleiben keine einzelnen Zacken stehen, egal wie schraeg der Fluss ankommt.
	var zacken := 0
	for neigung: float in [0.0, 0.3, 0.6]:
		var e := TerrainDaten.neu(64)
		var q := _pinsel(W.PLATEAU, 14.0)
		q.eckig = true
		q.stufe = 5.0
		_male(q, e, [Vector2(-18, 0)])
		_ziehe(_pinsel(W.FLUSS, 2.5), e, Vector2(-28, -9.6 * neigung), Vector2(28, 24 * neigung))
		for i in range(130, 129 * 128 - 1):
			var hoechster := -INF
			for k: int in [-1, 1, -129, 129, -130, -128, 128, 130]:
				hoechster = maxf(hoechster, e.hoehen[i + k])
			if e.hoehen[i] > hoechster + 0.3:
				zacken += 1
	_pruefe(zacken == 0, "Keine Zacken neben dem Wasserfall (%d)" % zacken)

	# Faellt der Fall weg, wird auch der Fluss davor wieder ruhig, selbst ausserhalb des Pinsels.
	d.faelle = PackedFloat32Array()
	t.aktualisiere(Rect2i(120, 120, 2, 2), TerrainDaten.Ebene.WASSER)
	_pruefe(t._faelle.mesh == null and _stroemung(t, 0).all(func(w: Array) -> bool: return w[3] == 0.0), "Ohne Wasserfall fliesst alles wieder ruhig")
	t.free()


## Traegt ein, wo auf den letzten Metern vor der Kante Wasser zu sehen ist. Zeilen in Fliessrichtung, 10 cm auseinander,
## Spalten quer, 5 cm auseinander.
func _umriss(t: TerrainWelt, f: Dictionary, spalten: int) -> Array[PackedByteArray]:
	var bild: Array[PackedByteArray] = []
	for z in 17:
		bild.append(PackedByteArray())
		bild[z].resize(spalten)
	var laengs := Vector2(f.vorn.y, -f.vorn.x)
	var flaechen: Array[Array] = [[t._faelle.mesh, Mesh.ARRAY_TEX_UV2]]
	for w in t._wasser:
		if w.mesh:
			flaechen.append([w.mesh, Mesh.ARRAY_TEX_UV])
	for flaeche in flaechen:
		var felder: Array = flaeche[0].surface_get_arrays(0)
		var orte: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
		var ecken: PackedInt32Array = felder[Mesh.ARRAY_INDEX]
		for i in range(0, ecken.size(), 3):
			if absf(orte[ecken[i]].y - f.oben) > 0.6:
				continue
			var p := PackedVector2Array() # x Spalte, y Zeile
			for k in 3:
				var ab := Vector2(orte[ecken[i + k]].x, orte[ecken[i + k]].z) - f.mitte as Vector2
				p.append(Vector2(ab.dot(laengs) / 0.05 + spalten * 0.5, (ab.dot(f.vorn) + 1.4) / 0.1))
			var von := p[0].min(p[1]).min(p[2]).ceil().max(Vector2.ZERO)
			var bis := p[0].max(p[1]).max(p[2]).floor().min(Vector2(spalten - 1, 16))
			var flach := (p[1] - p[0]).cross(p[2] - p[0])
			if absf(flach) < 0.0001:
				continue
			for z in range(int(von.y), int(bis.y) + 1):
				for x in range(int(von.x), int(bis.x) + 1):
					var ab := Vector2(x, z) - p[0]
					var s := ab.cross(p[2] - p[0]) / flach
					var r := (p[1] - p[0]).cross(ab) / flach
					if s < -0.001 or r < -0.001 or s + r > 1.001:
						continue
					var o := orte[ecken[i]] * (1.0 - s - r) + orte[ecken[i + 1]] * s + orte[ecken[i + 2]] * r
					var tief: float = felder[flaeche[1]][ecken[i]].x * (1.0 - s - r) + felder[flaeche[1]][ecken[i + 1]].x * s + felder[flaeche[1]][ecken[i + 2]].x * r
					if tief > 0.02 and o.y > t.daten.hoehe_bei(Vector2(o.x, o.z)) - 0.01:
						bild[z][x] = 1
	return bild


## An der Kante bricht das Ufer weg. Trotzdem muss der Rand des Wassers dort ohne Luecken und Zacken durchlaufen, egal
## wie schraeg Fluss und Klippe zueinander stehen.
func _pruefe_fallrand() -> void:
	print("Rand des Wassers vor dem Wasserfall")
	# Neigung der Klippe, Neigung des Flusses, Radius, Hoehe und Breite der Klippe.
	for fall: Array in [[0.0, 0.0, 2.5, 4.0, 0.0], [0.0, -0.6, 2.5, 4.0, 0.0], [0.5, 0.0, 2.5, 4.0, 0.0], [0.8, 0.0, 3.0, 4.0, 0.0], [-0.5, 0.4, 2.0, 3.0, 0.0], [0.3, -0.3, 3.5, 6.0, 0.0], [-0.8, -0.3, 2.5, 2.0, 0.0], [0.4, 0.3, 2.5, 9.0, 7.0]]:
		var d := TerrainDaten.neu(64)
		for i in d.hoehen.size():
			var weg := (i % 129) * 0.5 - 32.0 + ((i / 129) * 0.5 - 32.0) * fall[0] as float
			d.hoehen[i] = fall[3] * (1.0 - clampf(weg / fall[4], 0.0, 1.0)) if fall[4] > 0.0 else fall[3] if weg < 0.0 else 0.0
		_ziehe(_pinsel(W.FLUSS, fall[2]), d, Vector2(-22, -22 * fall[1]), Vector2(22, 22 * fall[1]))
		var t := TerrainWelt.new()
		t.daten = d
		root.add_child(t)
		var luecken := 0
		var sprung := 0.0
		for f in t._fall_liste:
			var spalten := int((f.a.distance_to(f.b) + 3.0) / 0.05)
			var davor := [-1, -1]
			for zeile in _umriss(t, f, spalten):
				var raender := [zeile.find(1), zeile.rfind(1)]
				luecken += raender[1] - raender[0] + 1 - zeile.count(1)
				for s in 2:
					# Laeuft das Wasser seitlich aus dem Bild, gibt es dort keinen Rand.
					if davor[s] > 0 and davor[s] < spalten - 1 and raender[s] > 0 and raender[s] < spalten - 1:
						sprung = maxf(sprung, absi(raender[s] - davor[s]) * 0.05)
				davor = raender
		_pruefe(t._fall_liste.size() > 0 and luecken <= 2 and sprung < 0.26, "Klippe %.1f, Fluss %.1f, %d Faelle: keine Luecken (%d), groesster Sprung im Rand %.2f m" % [fall[0], fall[1], t._fall_liste.size(), luecken, sprung])
		t.free()


## Lagen aller Felsen am Wasserfall, zum Vergleichen gerundet.
func _felslagen(t: TerrainWelt) -> Array:
	var aus := []
	for k in t._faelle.get_children():
		if k is MultiMeshInstance3D and not k.is_queued_for_deletion():
			for i in k.multimesh.instance_count:
				aus.append((k.multimesh.get_instance_transform(i).origin as Vector3).snappedf(0.01))
	aus.sort()
	return aus


func _pruefe_felsen() -> void:
	print("Felsen am Wasserfall")
	var offen := 0
	var groesste := 0.0
	for mesh in Felsen.formen():
		# Dicht ist ein Mesh, wenn jede Kante genau zwei Dreiecken gehoert.
		var kanten := {}
		var f := mesh.get_faces()
		for i in range(0, f.size(), 3):
			for k in 3:
				var a := f[i + k].snappedf(0.001)
				var b := f[i + (k + 1) % 3].snappedf(0.001)
				var kante := [a, b] if a < b else [b, a]
				kanten[kante] = kanten.get(kante, 0) + 1
		for zahl: int in kanten.values():
			if zahl != 2:
				offen += 1
		groesste = maxf(groesste, mesh.get_aabb().get_longest_axis_size())
	_pruefe(Felsen.formen().size() == Felsen.FORMEN and offen == 0 and groesste < 2.4, "%d Formen, alle ohne Risse (%d offene Kanten)" % [Felsen.formen().size(), offen])

	var d := TerrainDaten.neu(128)
	var p := _pinsel(W.PLATEAU, 25.0)
	p.eckig = true
	p.stufe = 5.0
	_male(p, d, [Vector2(-30, 0)])
	_ziehe(_pinsel(W.FLUSS, 2.0), d, Vector2(-50, -15), Vector2(40, -15))
	_ziehe(_pinsel(W.FLUSS, 2.0), d, Vector2(-50, 15), Vector2(40, 15))
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var erste := _felslagen(t)
	_pruefe(t._fall_liste.size() == 2 and erste.size() >= 16, "Zwei Wasserfaelle bekommen von selbst Felsen (%d)" % erste.size())
	# Jeder Fall auf seine eigene Mitte bezogen: Die Muster muessen sich unterscheiden.
	var muster := []
	for f in t._fall_liste:
		muster.append(Felsen.verteile(f, 1.0, 0).map(func(b: Dictionary) -> Vector3: return (b.lage.origin - Vector3(f.mitte.x, 0, f.mitte.y)).snappedf(0.05)))
	_pruefe(muster[0] != muster[1], "Beide sehen verschieden aus")
	var zweite := TerrainWelt.new()
	zweite.daten = d
	root.add_child(zweite)
	_pruefe(_felslagen(zweite) == erste, "Nach dem Laden liegen sie genauso")
	zweite.free()
	t.felsen_zufall = 7
	var andere := _felslagen(t)
	_pruefe(andere != erste and andere.size() >= 16, "Eine andere Zahl wuerfelt neu")

	# Die Luecken seitlich sind zu, die Mitte bleibt frei.
	var luecken := 0
	var im_weg := 0
	for f in t._fall_liste:
		var halb: float = f.a.distance_to(f.b) * 0.5
		var brocken := Felsen.verteile(f, 1.0, 7)
		for seite: float in [-1.0, 1.0]:
			for hoehe: float in [f.oben - 0.3, f.unten + 0.3]:
				if not brocken.any(func(b: Dictionary) -> bool:
					var quer: float = (Vector2(b.lage.origin.x, b.lage.origin.z) - f.mitte).dot(Vector2(f.vorn.y, -f.vorn.x))
					return signf(quer) == seite and absf(absf(quer) - halb) < b.radius and absf(b.lage.origin.y - hoehe) < b.radius * 1.6):
					luecken += 1
		for b in brocken:
			var ab: Vector2 = Vector2(b.lage.origin.x, b.lage.origin.z) - f.mitte
			if absf(ab.dot(Vector2(f.vorn.y, -f.vorn.x))) + b.radius * 0.5 < halb * 0.6 and ab.dot(f.vorn) < f.weit + 0.5:
				im_weg += 1
	_pruefe(luecken == 0 and im_weg == 0, "Kante und Fuss sind auf beiden Seiten verdeckt, die Mitte bleibt frei (%d, %d)" % [luecken, im_weg])

	# Im Spiel sind sie fest, Treibgut kommt trotzdem durch.
	var strahl := PhysicsRayQueryParameters3D.new()
	for i in 4:
		await physics_frame
	var brocken: Dictionary = Felsen.verteile(t._fall_liste[0], 1.0, 7)[0]
	strahl.from = brocken.lage.origin + Vector3.UP * 5.0
	strahl.to = brocken.lage.origin
	var treffer := t.get_world_3d().direct_space_state.intersect_ray(strahl)
	_pruefe(treffer and treffer.collider == t._fels_koerper, "Man kann nicht hindurchlaufen")
	var dinge: Array[RigidBody3D] = []
	for i in 6:
		var k := RigidBody3D.new()
		k.mass = 10.0
		var form := CollisionShape3D.new()
		form.shape = SphereShape3D.new()
		form.shape.radius = 0.3
		k.add_child(form)
		k.add_child(TerrainSchwimmer.new())
		t.add_child(k)
		k.position = Vector3(-14.0 - i % 3, 5.2, (-15 if i < 3 else 15) + (i % 3 - 1) * 0.9)
		dinge.append(k)
	for i in 60 * 25:
		await physics_frame
	var unten := 0
	var weiter := 0
	var haengt := 0
	for k in dinge:
		unten += int(k.position.y < 1.0)
		weiter += int(k.position.x > 0.0)
		# Festgehalten wird es nur von einem Brocken, der ihm flussabwaerts im Weg liegt.
		for f in t._fall_liste:
			for b in Felsen.verteile(f, 1.0, 7):
				var ab: Vector3 = b.lage.origin - k.position
				haengt += int(ab.dot(Vector3(f.vorn.x, 0, f.vorn.y)) > 0.0 and ab.length() < b.radius * 0.88 + 0.35)
	# Eines darf am flachen Ufer stranden.
	_pruefe(unten == 6 and weiter >= 5 and haengt == 0, "Treibgut bleibt nicht an ihnen haengen (%d von 6 unten, %d weiter, %d an Felsen)" % [unten, weiter, haengt])
	t.felsen_groesse = 2.0
	_pruefe(_felslagen(t) != andere, "Groesse einstellbar")
	t.eigene_felsen = [load("res://addons/terrain_editor/modelle/stein_2.tscn")]
	var eigene := t._faelle.get_children().filter(func(k: Node) -> bool: return k is MultiMeshInstance3D and not k.is_queued_for_deletion())
	_pruefe(eigene.size() >= 1 and eigene.all(func(k: MultiMeshInstance3D) -> bool: return k.material_override == null and k.multimesh.mesh not in Felsen.formen()), "Eigene Modelle moeglich")
	t.wasserfall_felsen = false
	_pruefe(_felslagen(t).is_empty() and t._fels_koerper == null and t._faelle.mesh != null, "Abschaltbar")
	t.free()
