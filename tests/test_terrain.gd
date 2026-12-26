extends SceneTree
## Prueft Pinsel, Rueckgaengig, Kollision, Objekte und Speichern ohne Editor.
## Aufruf: godot --headless --path . --script res://tests/test_terrain.gd

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const W := Pinsel.Werkzeug
const B := TerrainDaten.Boden

var _fehler := 0
var _anzahl := 0


func _init() -> void:
	_laufe.call_deferred()


func _laufe() -> void:
	_pruefe_hoehen()
	_pruefe_glaetten()
	_pruefe_grenzen()
	_pruefe_boden()
	_pruefe_reihen()
	_pruefe_groesse()
	_pruefe_strahl()
	await _pruefe_szene()
	await _pruefe_laufen()
	_pruefe_speichern()
	_miss_tempo()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe(gut: bool, was: String) -> void:
	_anzahl += 1
	if not gut:
		_fehler += 1
	print("  %s  %s" % ["ok    " if gut else "FEHLER", was])


func _pinsel(w: Pinsel.Werkzeug, radius := 3.0) -> Pinsel:
	var p := Pinsel.new()
	p.werkzeug = w
	p.radius = radius
	p.staerke = 1.0
	return p


func _male(p: Pinsel, d: TerrainDaten, orte: Array[Vector2]) -> Dictionary:
	p.beginne(d, orte[0])
	for o in orte:
		p.tupfe(o)
	return p.beende()


func _ziehe(p: Pinsel, d: TerrainDaten, a: Vector2, b: Vector2) -> Dictionary:
	p.beginne(d, a)
	p.linie(PackedVector2Array([a, b]))
	return p.beende()


## Wie unruhig die Kante eines schraeg gezogenen Plateaus verlaeuft, in Metern. Misst, wo sie auf halber Hoehe liegt.
func _unruhe(d: TerrainDaten, laengs: Vector2) -> float:
	var quer := Vector2(-laengs.y, laengs.x)
	var kante := PackedFloat32Array()
	for i in range(-60, 61):
		var weg := 0.0
		while d.hoehe_bei(laengs * i * 0.13 + quer * weg) > 1.0:
			weg += 0.01
		kante.append(weg)
	# Lange Boegen sind gewollt, nur kurze Spruenge zaehlen.
	var summe := 0.0
	for i in range(3, kante.size() - 3):
		summe = maxf(summe, absf(kante[i] - (kante[i - 3] + kante[i + 3]) * 0.5))
	return summe


func _pruefe_kante() -> void:
	for winkel: float in [0.0, 25.0, 45.0, -45.0, 70.0]:
		var d := TerrainDaten.neu(64)
		var laengs := Vector2.from_angle(deg_to_rad(winkel))
		var quer := Vector2(-laengs.y, laengs.x)
		var p := _pinsel(W.PLATEAU, 4.0)
		p.beginne(d, -laengs * 14.0)
		for i in 21:
			p.tupfe(laengs * (i - 10) * 1.4 + quer * sin(i * 1.7) * 0.25, 0.03)
		var vorher := _unruhe(d, laengs)
		var strich := p.beende()
		var nachher := _unruhe(d, laengs)
		# An jeder Stelle der Kante muss es irgendwo steiler als 45 Grad (1.0) werden, sonst koennte man hinauflaufen.
		var steil := INF
		for k in range(-60, 61):
			var hier := 0.0
			for i in 50:
				var ort := laengs * k * 0.13 + quer * (2.75 + i * 0.05)
				hier = maxf(hier, (d.hoehe_bei(ort) - d.hoehe_bei(ort + quer * 0.25)) / 0.25)
			steil = minf(steil, hier)
		_pruefe(nachher < 0.08 and nachher < vorher + 0.001 and steil > 1.25, "Kante in %d Grad: Zacken von %.2f auf %.2f m, ueberall steiler als %.1f" % [winkel, vorher, nachher, steil])
		var fertig := d.hoehen.duplicate()
		d.schreibe(strich.vorher)
		var leer := d.hoehen.count(0.0) == d.hoehen.size()
		d.schreibe(strich.nachher)
		if not leer or d.hoehen != fertig:
			_pruefe(false, "Rueckgaengig und Wiederholen der geglaetteten Kante")


func _plateau(d: TerrainDaten, ort: Vector2, radius: float) -> Dictionary:
	var p := _pinsel(W.PLATEAU, radius)
	p.eckig = true
	return _male(p, d, [ort])


func _pruefe_hoehen() -> void:
	print("Hoehen")
	var d := TerrainDaten.neu(64)
	var leer := d.hoehen.duplicate()
	var strich := _male(_pinsel(W.HOEHER), d, [Vector2(5, 5), Vector2(5, 5)])
	var hoch := d.hoehe_bei(Vector2(5, 5))
	_pruefe(hoch > 0.3 and d.hoehe_bei(Vector2(5, 9)) == 0.0, "Hoeher hebt nur im Pinselkreis an (%.2f m)" % hoch)
	var danach := d.hoehen.duplicate()
	d.schreibe(strich.vorher)
	_pruefe(d.hoehen == leer, "Rueckgaengig stellt den Boden exakt wieder her")
	d.schreibe(strich.nachher)
	_pruefe(d.hoehen == danach, "Wiederholen ebenso")
	_male(_pinsel(W.HOEHER), d, [Vector2(-5, -5)])
	d.schreibe(strich.vorher)
	d.schreibe(strich.nachher)
	_pruefe(d.hoehen.size() == leer.size() and d.hoehe_bei(Vector2(-5, -5)) > 0.0, "Rueckgaengig beruehrt andere Stellen nicht")
	_male(_pinsel(W.TIEFER), d, [Vector2(20, 20)])
	_pruefe(d.hoehe_bei(Vector2(20, 20)) < 0.0, "Tiefer senkt ab")

	d = TerrainDaten.neu(64)
	_plateau(d, Vector2.ZERO, 6.0)
	_pruefe(is_equal_approx(d.hoehe_bei(Vector2(4, 4)), 2.0) and d.hoehe_bei(Vector2(7, 0)) == 0.0, "Plateau ist genau eine Stufe hoch mit steiler Kante")
	_pruefe_kante()
	_plateau(d, Vector2.ZERO, 3.0)
	_pruefe(is_equal_approx(d.hoehe_bei(Vector2.ZERO), 4.0) and is_equal_approx(d.hoehe_bei(Vector2(5, 0)), 2.0), "Zweites Plateau liegt eine Stufe darueber")
	var p := _pinsel(W.PLATEAU, 3.0)
	_male(p, d, [Vector2(-12, 0), Vector2(-6, 0), Vector2.ZERO])
	_pruefe(is_equal_approx(d.hoehe_bei(Vector2.ZERO), 4.0), "Plateau senkt hoeheres Gelaende nicht ab")

	d = TerrainDaten.neu(64)
	_plateau(d, Vector2(10, 0), 6.0)
	_ziehe(_pinsel(W.RAMPE, 2.0), d, Vector2(-2, 0), Vector2(5, 0))
	_pruefe(absf(d.hoehe_bei(Vector2(1.5, 0)) - 1.0) < 0.05, "Rampe steigt gleichmaessig an")
	var steil := 0.0
	for i in range(-6, 24):
		steil = maxf(steil, absf(d.hoehe_bei(Vector2(i * 0.5 + 0.5, 0)) - d.hoehe_bei(Vector2(i * 0.5, 0))) / 0.5)
	_pruefe(steil < 0.6, "Rampe ist begehbar (%.0f Grad)" % rad_to_deg(atan(steil)))


## Wellen jeder Laenge muessen verschwinden, auch solche, die genau zum Abstand der gemittelten Nachbarn passen.
func _pruefe_glaetten() -> void:
	for radius: float in [4.0, 6.0, 10.0, 15.0, 20.0]:
		var schlimmste := 0.0
		for punkte in range(2, 9):
			var d := TerrainDaten.neu(128)
			var n := d.punkte()
			for z in n:
				for x in n:
					d.hoehen[z * n + x] = sin(TAU * x / punkte + 0.4) + sin(TAU * z / punkte + 0.4)
			var vorher := _spanne(d)
			var p := _pinsel(W.GLAETTEN, radius)
			p.beginne(d, Vector2.ZERO)
			for i in 30:
				p.tupfe(Vector2.ZERO)
			schlimmste = maxf(schlimmste, _spanne(d) / vorher)
		# Kleine Pinsel mitteln nur direkte Nachbarn und brauchen fuer lange Wellen laenger.
		_pruefe(schlimmste < (0.5 if radius < 6.0 else 0.1), "Glaetten mit Radius %d laesst hoechstens %d %% einer Welle stehen" % [radius, roundi(schlimmste * 100.0)])
	# Ein ruckelnder Editor schickt grosse Zeitschritte.
	var d := TerrainDaten.neu(64)
	for i in d.hoehen.size():
		d.hoehen[i] = i % 2
	var p := _pinsel(W.GLAETTEN, 4.0)
	p.beginne(d, Vector2.ZERO)
	for i in 30:
		p.tupfe(Vector2.ZERO, 0.1)
	var mitte := d.hoehen.size() / 2
	_pruefe(absf(d.hoehen[mitte] - d.hoehen[mitte + 1]) < 0.05, "Glaetten schaukelt sich auch bei grossen Zeitschritten nicht auf")


## Hoehenunterschied rund um die Kartenmitte.
func _spanne(d: TerrainDaten) -> float:
	var mitte := d.lies(Rect2i(Vector2i.ONE * (d.punkte() / 2 - 4), Vector2i.ONE * 9), TerrainDaten.Ebene.HOEHE)
	var werte := Array(mitte.hoehen)
	return werte.max() - werte.min()


func _pruefe_grenzen() -> void:
	# Links eine Senke, in der Mitte Null, rechts eine Kuppe.
	var d := TerrainDaten.neu(64)
	var n := d.punkte()
	for z in n:
		for x in n:
			d.hoehen[z * n + x] = signf(x - n / 2) * 2.0 if absi(x - n / 2) > 4 else 0.0
	var start := d.hoehen.duplicate()
	for absenken: bool in [false, true]:
		d.hoehen = start.duplicate()
		var p := _pinsel(W.HOEHER, 10.0)
		p.begrenzt = true
		p.umkehren = absenken
		p.beginne(d, Vector2.ZERO)
		for i in 60:
			p.tupfe(Vector2.ZERO)
		p.beende()
		var senke := d.hoehe_bei(Vector2(-4, 0))
		var kuppe := d.hoehe_bei(Vector2(4, 0))
		if absenken:
			_pruefe(is_zero_approx(kuppe) and senke == -2.0, "Nur Kuppen abtragen: Kuppe auf %.2f, Senke bleibt bei %.2f" % [kuppe, senke])
		else:
			_pruefe(is_zero_approx(senke) and kuppe == 2.0, "Nur Senken fuellen: Senke auf %.2f, Kuppe bleibt bei %.2f" % [senke, kuppe])
	d.hoehen = start.duplicate()
	var p := _pinsel(W.EBNEN, 6.0)
	p.feste_hoehe = 3.5
	var strich := _male(p, d, [Vector2(4, 0)])
	_pruefe(is_equal_approx(d.hoehe_bei(Vector2(4, 0)), 3.5), "Ebnen auf feste Hoehe: %.2f m" % d.hoehe_bei(Vector2(4, 0)))
	d.schreibe(strich.vorher)
	_pruefe(d.hoehen == start, "Rueckgaengig nach Ebnen auf feste Hoehe")
	p.feste_hoehe = NAN
	_male(p, d, [Vector2(8, 0), Vector2(0, 0)])
	_pruefe(is_equal_approx(d.hoehe_bei(Vector2.ZERO), 2.0), "Ohne feste Hoehe zaehlt der erste Klick")


func _pruefe_boden() -> void:
	print("Boden und Strassen")
	var d := TerrainDaten.neu(64)
	var p := _pinsel(W.BODEN)
	p.boden = B.SAND
	_male(p, d, [Vector2.ZERO])
	_pruefe(d.boden_bei(Vector2.ZERO) == B.SAND and d.boden_bei(Vector2(5, 0)) == B.WIESE, "Bemalen setzt den Boden")
	p.boden = B.FELS
	_male(p, d, [Vector2.ZERO])
	_pruefe(d.boden_bei(Vector2.ZERO) == B.FELS and d.boden_a[(64 * 129 + 64) * 4 + 1] == 0, "Neuer Boden ersetzt den alten vollstaendig")
	p.umkehren = true
	_male(p, d, [Vector2.ZERO])
	_pruefe(d.boden_bei(Vector2.ZERO) == B.WIESE, "Umschalt malt Wiese")

	_plateau(d, Vector2(10, 10), 6.0)
	_male(_pinsel(W.GRAS, 4.0), d, [Vector2(-5, 10)])
	_pruefe(d.gras_bei(Vector2(-5, 10)) and not d.gras_bei(Vector2(0, 10)), "Hohes Gras wird gesetzt")
	p = _pinsel(W.STRASSE, 1.5)
	p.boden = B.PFLASTER
	var strich := _ziehe(p, d, Vector2(-20, 10), Vector2(12, 10))
	_pruefe(d.boden_bei(Vector2(-10, 10)) == B.PFLASTER and d.boden_bei(Vector2(12, 10)) == B.PFLASTER, "Strasse ist durchgehend gepflastert")
	_pruefe(d.boden_bei(Vector2(-10, 13)) == B.WIESE, "Neben der Strasse bleibt Wiese")
	_pruefe(not d.gras_bei(Vector2(-5, 10)) and d.gras_bei(Vector2(-5, 13)), "Auf der Strasse verschwindet hohes Gras")
	var steil := 0.0
	for i in range(-40, 24):
		steil = maxf(steil, absf(d.hoehe_bei(Vector2(i * 0.5 + 0.5, 10)) - d.hoehe_bei(Vector2(i * 0.5, 10))) / 0.5)
	_pruefe(steil < 0.7, "Strasse ueber eine Stufe wird zur Rampe (%.0f Grad)" % rad_to_deg(atan(steil)))
	d.schreibe(strich.vorher)
	_pruefe(d.boden_bei(Vector2(-10, 10)) == B.WIESE and d.gras_bei(Vector2(-5, 10)) and d.hoehe_bei(Vector2(3.5, 10)) == 0.0, "Rueckgaengig nimmt Strasse, Rampe und Gras zurueck")


func _typ(name_: String) -> TerrainObjektTyp:
	return load("res://addons/terrain_editor/objekte/%s.tres" % name_)


func _reihe(typ: TerrainObjektTyp, abstand: float) -> Pinsel:
	var p := _pinsel(W.REIHE)
	p.typ = typ
	p.abstand = abstand
	return p


func _pruefe_reihen() -> void:
	print("Hecken und Baeume")
	var d := TerrainDaten.neu(64)
	var p := _reihe(_typ("1_hecke"), 2.0)
	var strich := _ziehe(p, d, Vector2(-10, 0), Vector2(9, 0))
	var liste := d.objekte[0]
	var luecke := 0.0
	for i in range(6, liste.size(), 6):
		luecke = maxf(luecke, liste[i] - liste[i - 6] - (liste[i + 4] + liste[i - 2]) * 0.5)
	_pruefe(liste.size() / 6 == 10 and luecke < 0.01, "Hecke von 19 m besteht aus 10 Teilen ohne Luecke")
	_ziehe(p, d, Vector2(-10, 0), Vector2(9, 0))
	_pruefe(d.objekte[0].size() == liste.size(), "Dieselbe Hecke wird nicht doppelt gesetzt")
	d.schreibe(strich.vorher)
	_pruefe(d.objekte.is_empty(), "Rueckgaengig entfernt die Hecke")
	d.schreibe(strich.nachher)

	p = _reihe(_typ("4_nadelbaum"), 2.5)
	p.reihen = 3
	_ziehe(p, d, Vector2(-15, 10), Vector2(15, 10))
	_pruefe(d.objekte[1].size() / 6 == 13 + 12 + 13, "Drei Baumreihen, die mittlere auf Luecke")
	var r := _pinsel(W.RADIERER, 4.0)
	var vorher := d.objekte[1].size()
	strich = _male(r, d, [Vector2(0, 10)])
	_pruefe(d.objekte[1].size() < vorher and d.objekte[0].size() == liste.size(), "Radierer entfernt nur Objekte im Kreis")
	d.schreibe(strich.vorher)
	_pruefe(d.objekte[1].size() == vorher, "Rueckgaengig holt sie zurueck")


func _pruefe_groesse() -> void:
	print("Kartengroesse")
	var d := TerrainDaten.neu(64)
	_plateau(d, Vector2(10, -5), 4.0)
	_ziehe(_reihe(_typ("2_zaun"), 2.0), d, Vector2(-30, 0), Vector2(30, 0))
	var vorher := d.gesamt()
	var alt := d.hoehen.duplicate()
	d.schreibe(d.in_groesse(128))
	_pruefe(d.ist_gueltig() and d.groesse == 128 and is_equal_approx(d.hoehe_bei(Vector2(10, -5)), 2.0), "Vergroessern behaelt den Inhalt an seinem Platz")
	d.schreibe(vorher)
	_pruefe(d.ist_gueltig() and d.groesse == 64 and d.hoehen == alt, "Rueckgaengig stellt die alte Groesse her")


func _pruefe_strahl() -> void:
	print("Mausstrahl")
	var d := TerrainDaten.neu(64)
	_plateau(d, Vector2.ZERO, 5.0)
	var t := d.strahl(Vector3(0, 20, 0.1), Vector3.DOWN)
	_pruefe(absf(t.y - 2.0) < 0.01, "Von oben trifft er das Plateau")
	t = d.strahl(Vector3(-30, 1, 0), Vector3.RIGHT)
	_pruefe(absf(t.x + 5.0) < 0.6, "Von der Seite trifft er die Klippe")
	_pruefe(d.strahl(Vector3(0, 20, 0), Vector3.UP) == Vector3.INF, "In den Himmel trifft er nichts")
	_pruefe(d.strahl(Vector3(100, 20, 0), Vector3.DOWN) == Vector3.INF, "Neben der Karte ebenso")


func _pruefe_szene() -> void:
	print("Szene und Physik")
	var d := TerrainDaten.neu(64)
	seed(5)
	for i in 30:
		_male(_pinsel(W.HOEHER, 5.0), d, [Vector2(randf_range(-25, 25), randf_range(-25, 25))])
	_plateau(d, Vector2(-15, -15), 5.0)
	_ziehe(_reihe(_typ("1_hecke"), 2.0), d, Vector2(-20, 10), Vector2(20, 10))
	_male(_pinsel(W.GRAS, 3.0), d, [Vector2(10, -10)])
	var t := TerrainWelt.new()
	t.daten = d
	t.position = Vector3(100, 5, -40)
	root.add_child(t)
	for i in 3:
		await physics_frame
	var raum := t.get_world_3d().direct_space_state
	var groesste := 0.0
	for i in 400:
		var ort := t.position + Vector3(randf_range(-31, 31), 0, randf_range(-31, 8))
		var q := PhysicsRayQueryParameters3D.create(ort + Vector3.UP * 50, ort + Vector3.DOWN * 50)
		var treffer := raum.intersect_ray(q)
		groesste = maxf(groesste, absf(treffer.position.y - t.hoehe_bei(ort)) if treffer else INF)
	_pruefe(groesste < 0.03, "Kollision und hoehe_bei() stimmen ueberein (max. %.3f m)" % groesste)
	var q := PhysicsRayQueryParameters3D.create(t.position + Vector3(0.3, 3, 5), t.position + Vector3(0.3, 0.6 + d.hoehe_bei(Vector2(0.3, 10)), 10))
	_pruefe(not raum.intersect_ray(q).is_empty(), "Die Hecke haelt auf")
	_pruefe(t.ist_hohes_gras(t.position + Vector3(10, 0, -10)), "ist_hohes_gras() rechnet mit Weltkoordinaten")

	var ereignisse := { rein = 0, raus = 0, schritt = 0 }
	t.hohes_gras_betreten.connect(func() -> void: ereignisse.rein += 1)
	t.hohes_gras_verlassen.connect(func() -> void: ereignisse.raus += 1)
	t.hohes_gras_schritt.connect(func() -> void: ereignisse.schritt += 1)
	var s := Node3D.new()
	root.add_child(s)
	t.spieler = s
	for i in 101:
		s.global_position = t.position + Vector3(i * 0.2, 0, -10)
		s.global_position.y = t.hoehe_bei(s.global_position)
		await physics_frame
	await physics_frame
	_pruefe(ereignisse.rein == 1 and ereignisse.raus == 1 and ereignisse.schritt in [5, 6], "Signale fuer hohes Gras (%s)" % ereignisse)
	_pruefe(t.get_child_count(false) == 0, "Nichts davon wird in der Szene mitgespeichert")
	t.queue_free()
	s.queue_free()
	await process_frame


## Laesst eine Figur wirklich laufen: ueber die Strasse hinauf, an Klippe und Hecke nicht vorbei.
func _pruefe_laufen() -> void:
	print("Laufen")
	var d := TerrainDaten.neu(64)
	_plateau(d, Vector2(12, 0), 12.0)
	var p := _pinsel(W.STRASSE, 1.5)
	p.boden = B.ERDE
	_ziehe(p, d, Vector2(-20, -6), Vector2(12, -6))
	_ziehe(_reihe(_typ("1_hecke"), 2.0), d, Vector2(-8, 18), Vector2(-8, 28))
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	for fall: Array in [[-6.0, true, "Ueber die Strasse kommt man auf das Plateau"], [6.0, false, "Die Klippe haelt auf"], [23.0, false, "Die Hecke haelt auf"]]:
		var k := CharacterBody3D.new()
		var form := CollisionShape3D.new()
		form.shape = CapsuleShape3D.new()
		form.shape.radius = 0.3
		form.shape.height = 1.6
		form.position.y = 0.8
		k.add_child(form)
		k.position = Vector3(-15, 0.1, fall[0])
		root.add_child(k)
		for i in 360:
			await physics_frame
			k.velocity = Vector3(4.0, k.velocity.y - 0.3, 0)
			k.move_and_slide()
		var ziel := k.position.x > 5.0 and absf(k.position.y - t.hoehe_bei(k.position)) < 0.1
		_pruefe(ziel == fall[1] and (not fall[1] or k.position.y > 1.9), "%s (x = %.1f, y = %.1f)" % [fall[2], k.position.x, k.position.y])
		k.queue_free()
	t.queue_free()
	await process_frame


func _pruefe_speichern() -> void:
	print("Speichern")
	var d := TerrainDaten.neu(128)
	for i in 40:
		_male(_pinsel(W.HOEHER, 6.0), d, [Vector2(randf_range(-60, 60), randf_range(-60, 60))])
	_ziehe(_reihe(_typ("3_laubbaum"), 3.0), d, Vector2(-50, 0), Vector2(50, 0))
	var pfad := "user://test_karte.res"
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	var e: TerrainDaten = ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE)
	_pruefe(e.ist_gueltig() and e.hoehen == d.hoehen and e.objekte == d.objekte and e.typen[0].name == "Laubbaum", "Karte laedt unveraendert (%d KB)" % (FileAccess.get_file_as_bytes(pfad).size() / 1024))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pfad))


func _miss_tempo() -> void:
	print("Tempo (128 m, 200 Baeume, 1/4 hohes Gras)")
	var d := TerrainDaten.neu(128)
	_male(_pinsel(W.GRAS, 32.0), d, [Vector2(-32, 0)])
	var p := _reihe(_typ("3_laubbaum"), 2.5)
	p.reihen = 4
	_ziehe(p, d, Vector2(-60, 40), Vector2(60, 40))
	var t := TerrainWelt.new()
	t.daten = d
	var start := Time.get_ticks_usec()
	root.add_child(t)
	print("  Karte aufbauen:           %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	for radius: float in [4.0, 10.0, 20.0]:
		p = _pinsel(W.HOEHER, radius)
		p.beginne(d, Vector2(20, 0))
		start = Time.get_ticks_usec()
		for i in 10:
			t.vorschau(p.tupfe(Vector2(20, 0)), p.tupfer_ebenen)
		print("  Pinsel %2d m, je Abdruck:  %.1f ms" % [radius * 2, (Time.get_ticks_usec() - start) / 10000.0])
		p.beende()
	start = Time.get_ticks_usec()
	t.aktualisiere(p.bereich, p.ebenen)
	print("  Abschluss eines Strichs:  %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	t.free()
