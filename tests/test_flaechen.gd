extends "res://tests/test_terrain.gd"
## Prueft das Flaechenwerkzeug: rund und eckig, mit allen Pinseln, die es unterstuetzen.
## Aufruf: godot --headless --path . --script res://tests/test_flaechen.gd

const A := Vector2(-12, -6)
const O := Vector2(8, 4) ## Gegenueberliegende Ecke. Die Mitte liegt bei (-2, -1), 20 x 10 m gross.
const MITTE := Vector2(-2, -1)


func _laufe() -> void:
	_pruefe_umriss()
	_pruefe_hoehen()
	_pruefe_malen()
	_pruefe_wasser()
	_pruefe_grenzfaelle()
	_miss()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _fuelle(p: Pinsel, d: TerrainDaten, a := A, b := O) -> Dictionary:
	p.beginne(d, a)
	p.fuelle(a, b)
	return p.beende()


func _flaeche(w: Pinsel.Werkzeug, eckig := true) -> Pinsel:
	var p := _pinsel(w)
	p.eckig = eckig
	return p


func _pruefe_umriss() -> void:
	print("Umriss")
	for eckig: bool in [true, false]:
		var d := TerrainDaten.neu(64)
		var p := _flaeche(W.BODEN, eckig)
		p.boden = B.SAND
		_fuelle(p, d)
		var falsch := 0
		var zahl := 0
		for z in range(-40, 41):
			for x in range(-60, 61):
				var ort := Vector2(x, z) * 0.5
				var ab := (ort - MITTE).abs()
				var rand := maxf(ab.x - 10.0, ab.y - 5.0) if eckig else ((ab / Vector2(10, 5)).length() - 1.0) * 5.0
				if absf(rand) < 0.8:
					continue # Am Rand selbst darf es weich sein.
				var sand := d.boden_bei(ort) == B.SAND
				zahl += int(sand)
				falsch += int(sand != (rand < 0.0))
		_pruefe(falsch == 0 and zahl > 300, "%s: genau das Aufgezogene, nichts daneben (%d Punkte)" % ["Rechteck" if eckig else "Ellipse", zahl])
	var hin := TerrainDaten.neu(64)
	var zurueck := TerrainDaten.neu(64)
	_fuelle(_flaeche(W.BODEN), hin)
	_fuelle(_flaeche(W.BODEN), zurueck, O, A)
	_pruefe(hin.boden_a == zurueck.boden_a and hin.boden_a.count(255) > 100, "Egal, von welcher Ecke aus gezogen wird")


func _pruefe_hoehen() -> void:
	print("Hoehen")
	var d := TerrainDaten.neu(64)
	var start := d.hoehen.duplicate()
	var p := _flaeche(W.HOEHER)
	p.stempel_hoehe = 3.0
	p.flaechen_rand = 2.0
	var strich := _fuelle(p, d)
	_pruefe(is_equal_approx(d.hoehe_bei(MITTE), 3.0) and is_equal_approx(d.hoehe_bei(Vector2(5.5, -1)), 3.0) and absf(d.hoehe_bei(Vector2(7, -1)) - 1.5) < 0.05 and d.hoehe_bei(Vector2(8.5, -1)) == 0.0, "Hoeher hebt sie gleichmaessig, nur der Rand laeuft aus")
	d.schreibe(strich.vorher)
	_pruefe(d.hoehen == start, "Rueckgaengig")
	p.flaechen_rand = 0.0
	p.umkehren = true
	_fuelle(p, d)
	_pruefe(is_equal_approx(d.hoehe_bei(Vector2(7.5, 3.5)), -3.0) and d.hoehe_bei(Vector2(8.5, 0)) == 0.0, "Ohne Rand eine harte Kante, Umschalt senkt ab")
	d.schreibe(strich.vorher)
	d.hoehen = start.duplicate()
	p = _flaeche(W.TIEFER, false)
	p.stempel_hoehe = 2.0
	p.flaechen_rand = 1.0
	_fuelle(p, d)
	_pruefe(is_equal_approx(d.hoehe_bei(MITTE), -2.0) and d.hoehe_bei(Vector2(7.5, 3.5)) == 0.0, "Rund bleiben die Ecken stehen")

	d.hoehen = start.duplicate()
	var hoch := _pinsel(W.PLATEAU, 3.0)
	hoch.stufe = 5.0
	_male(hoch, d, [MITTE])
	p = _flaeche(W.EBNEN)
	p.feste_hoehe = 1.0
	p.flaechen_rand = 1.0
	_fuelle(p, d)
	_pruefe(is_equal_approx(d.hoehe_bei(MITTE), 1.0) and is_equal_approx(d.hoehe_bei(Vector2(-10, 2)), 1.0), "Ebnen auf feste Hoehe")
	d.hoehen = start.duplicate()
	p = _flaeche(W.PLATEAU)
	p.stufe = 2.0
	_fuelle(p, d)
	_pruefe(is_equal_approx(d.hoehe_bei(MITTE), 2.0) and d.hoehe_bei(Vector2(7, 3)) > 1.9 and d.hoehe_bei(Vector2(10, 0)) == 0.0, "Plateau mit steiler Kante")

	for i in d.hoehen.size():
		d.hoehen[i] = 0.6 if (i / 129 + i % 129) % 2 else 0.0
	p = _flaeche(W.GLAETTEN)
	p.flaechen_rand = 0.0
	_fuelle(p, d)
	var unruhig := 0.0
	for x in range(-9, 6):
		unruhig = maxf(unruhig, absf(d.hoehe_bei(Vector2(x, 0)) - d.hoehe_bei(Vector2(x + 0.5, 0))))
	_pruefe(unruhig < 0.05 and absf(d.hoehe_bei(Vector2(20, 0)) - d.hoehe_bei(Vector2(20.5, 0))) > 0.5, "Glaetten beruhigt nur darin (%.3f m)" % unruhig)


func _pruefe_malen() -> void:
	print("Malen und Setzen")
	var d := TerrainDaten.neu(64)
	_fuelle(_flaeche(W.GRAS, false), d)
	_pruefe(d.gras_bei(MITTE) and d.gras_bei(Vector2(7, -1)) and not d.gras_bei(Vector2(7, 3)), "Hohes Gras")
	var p := _flaeche(W.FOLIAGE)
	p.foliage_typen = [load("res://addons/terrain_editor/foliage/1_kurzes_gras.tres")] as Array[TerrainFoliageTyp]
	_fuelle(p, d)
	_pruefe(d.foliage[0][d._naechster_punkt(Vector2(7, 3))] == 255 and d.foliage[0][d._naechster_punkt(Vector2(9, 0))] == 0, "Foliage")
	p = _flaeche(W.TOENUNG)
	p.flaechen_rand = 1.0
	_fuelle(p, d)
	_pruefe(d.toenung[d._naechster_punkt(MITTE) * 4 + 3] == 255 and d.toenung[d._naechster_punkt(Vector2(9, 0)) * 4 + 3] == 0, "Toenung")
	p = _flaeche(W.STREUEN, false)
	p.staerke = 0.5
	p.streu_typen = [_typ("8_steine")] as Array[TerrainObjektTyp]
	_fuelle(p, d, Vector2(-30, -20), Vector2(30, 20))
	var liste := d.objekte[0]
	var draussen := 0
	var enger := 0
	for i in range(0, liste.size(), 6):
		var ort := Vector2(liste[i], liste[i + 1])
		draussen += int((ort / Vector2(30, 20)).length() > 1.0)
		for k in range(0, i, 6):
			enger += int(ort.distance_to(Vector2(liste[k], liste[k + 1])) < 3.0 * lerpf(2.4, 0.7, 0.5) - 0.01)
	_pruefe(liste.size() / 6 > 40 and draussen == 0 and enger == 0, "Streuen fuellt sie mit %d Steinen, alle mit Abstand" % (liste.size() / 6))
	p = _flaeche(W.RADIERER)
	_fuelle(p, d)
	var drin := 0
	for i in range(0, d.objekte[0].size(), 6):
		drin += int(Rect2(A, O - A).has_point(Vector2(d.objekte[0][i], d.objekte[0][i + 1])))
	_pruefe(drin == 0 and d.objekte[0].size() < liste.size() and not d.objekte[0].is_empty() and not d.gras_bei(MITTE) and d.foliage[0][d._naechster_punkt(MITTE)] == 0, "Radieren leert sie, aussen bleibt alles")
	p = _flaeche(W.ZONE)
	p.zone = TerrainSpawnZone.new()
	_fuelle(p, d)
	_pruefe(d.zone_bei(MITTE) == 1 and d.zone_bei(Vector2(10, 0)) == 0, "Spawn-Zone")
	p = _flaeche(W.GEBIET, false)
	p.gebiet = TerrainGebiet.new()
	_fuelle(p, d)
	_pruefe(d.gebiete_bits(MITTE) == 1 and d.gebiete_bits(Vector2(7.5, 3.5)) == 0, "Gebiet")


func _pruefe_wasser() -> void:
	print("Wasser")
	for eckig: bool in [true, false]:
		var d := TerrainDaten.neu(64)
		var p := _flaeche(W.SEE, eckig)
		p.tiefe = 2.0
		_fuelle(p, d)
		var steil := 0.0
		for i in range(-24, 24):
			steil = maxf(steil, absf(d.hoehe_bei(Vector2(i * 0.5, -1)) - d.hoehe_bei(Vector2(i * 0.5 + 0.5, -1))) / 0.5)
		_pruefe(is_equal_approx(d.wasser_bei(MITTE), -0.2) and absf(d.hoehe_bei(MITTE) + 2.2) < 0.35 and d.wasser_bei(Vector2(10, 0)) == TerrainDaten.KEIN_WASSER and steil < 1.0, "%s See, %.1f m tief, Ufer begehbar" % ["Eckiger" if eckig else "Runder", -0.2 - d.hoehe_bei(MITTE)])
		p.umkehren = true
		_fuelle(p, d, Vector2(-14, -8), Vector2(10, 6))
		_pruefe(d.wasser_bei(MITTE) == TerrainDaten.KEIN_WASSER, "  Umschalt schuettet ihn zu")


func _pruefe_grenzfaelle() -> void:
	print("Grenzfaelle")
	var d := TerrainDaten.neu(64)
	var p := _flaeche(W.BODEN)
	_pruefe(_fuelle(p, d, A, A).is_empty() and _fuelle(p, d, A, A + Vector2(5, 0.2)).is_empty() and d.boden_a.count(0) == d.boden_a.size(), "Nur geklickt oder ein Strich ohne Breite: nichts geschieht")
	var strich := _fuelle(p, d, Vector2(-32, -32), Vector2(32, 32))
	_pruefe(d.boden_bei(Vector2(-32, -32)) == B.ERDE and d.boden_bei(Vector2(32, 32)) == B.ERDE and strich.nachher.bereich == d.alles(), "Die ganze Karte auf einmal")
	_male(_pinsel(W.BODEN, 2.0), d, [Vector2.ZERO])
	p.umkehren = true
	_fuelle(p, d)
	p.eckig = false
	p.radius = 2.0
	p.umkehren = false
	_male(p, d, [Vector2(20, 20), MITTE])
	_pruefe(d.boden_bei(MITTE) == B.ERDE and d.boden_bei(MITTE + Vector2(4, 0)) == B.WIESE, "Danach malt der Pinsel wieder rund und in seiner Groesse")


func _miss() -> void:
	print("Tempo auf der groessten Karte, 200 x 200 m")
	for w: Array in [["Bemalen", W.BODEN], ["Hoeher", W.HOEHER], ["Glaetten", W.GLAETTEN], ["See", W.SEE], ["Streuen", W.STREUEN]]:
		var d := TerrainDaten.neu(256)
		var p := _flaeche(w[1])
		p.stempel_hoehe = 1.0
		p.streu_typen = [_typ("5_busch")] as Array[TerrainObjektTyp]
		var start := Time.get_ticks_msec()
		_fuelle(p, d, Vector2(-100, -100), Vector2(100, 100))
		print("  %s: %d ms" % [w[0], Time.get_ticks_msec() - start])
