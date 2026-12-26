extends "res://tests/test_terrain.gd"
## Prueft das nachtraegliche Aendern und Loeschen von Fluessen, Strassen und Sprungkanten.
## Aufruf: godot --headless --path . --script res://tests/test_linien.gd

const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")
const Achsen := preload("res://addons/terrain_editor/terrain_achsen.gd")
const FELDER: Array[StringName] = [&"hoehen", &"boden_a", &"boden_b", &"wasser_art", &"kanten", &"faelle"]


func _laufe() -> void:
	_pruefe_loeschen()
	_pruefe_aendern()
	_pruefe_ueberschneidung()
	_pruefe_spaetere_arbeit()
	_pruefe_karte()
	_pruefe_achsen()
	_pruefe_hub()
	_miss()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


## Huegel, eine Klippe und bunter Boden.
func _landschaft(groesse := 64) -> TerrainDaten:
	var d := TerrainDaten.neu(groesse)
	var n := d.punkte()
	for i in d.hoehen.size():
		var x := (i % n) * 0.5 - groesse * 0.5
		var z := (i / n) * 0.5 - groesse * 0.5
		d.hoehen[i] = 0.8 * sin(x * 0.18) + 0.6 * sin(z * 0.23) + (4.0 if x < -10.0 else 0.0)
		d.boden_b[i * 4 + 3] = 255 if z > 5.0 else 0
	_male(_pinsel(W.BODEN, 6.0), d, [Vector2(5, 5), Vector2(10, -5)])
	d.stelle_wasser_bereit()
	d.stelle_stroemung_bereit()
	return d


func _linie(d: TerrainDaten, w: int, pfad: Array, mehr := {}) -> Dictionary:
	var p := _pinsel(w, 2.5 if w == W.FLUSS else 1.5)
	p.boden = B.PFLASTER
	for was: StringName in mehr:
		p.set(was, mehr[was])
	p.beginne(d, pfad[0])
	p.linie(Pinsel.glaette_pfad(PackedVector2Array(pfad)) if pfad.size() > 2 else PackedVector2Array(pfad))
	return p.beende()


func _kopie(d: TerrainDaten) -> TerrainDaten:
	return Linien._kopie(d)


## Erster Unterschied zweier Karten oder "". Der trockene Rest eines Flusses zaehlt nicht.
func _anders(a: TerrainDaten, b: TerrainDaten) -> String:
	for was in FELDER:
		if a.get(was) != b.get(was):
			return was
	for i in a.wasser.size():
		if absf(a.wasser[i] - b.wasser[i]) > 0.001:
			return "wasser"
	return ""


const SCHLANGE := [Vector2(-26, -4), Vector2(-14, 2), Vector2(-4, -6), Vector2(8, 3), Vector2(24, -2)]


func _pruefe_loeschen() -> void:
	print("Loeschen stellt den Boden wieder her")
	for fall: Array in [["Fluss", W.FLUSS, {}], ["Strasse", W.STRASSE, {}], ["Strasse ohne Ebnen", W.STRASSE, { strasse_ebnen = false }], ["Sprungkante", W.KANTE, { kanten_hoehe = 1.2 }], ["Sprungkante andersherum", W.KANTE, { umkehren = true }]]:
		var d := _landschaft()
		var vorher := _kopie(d)
		_linie(d, fall[1], SCHLANGE, fall[2])
		var gezeichnet := _kopie(d)
		var l := d.linien[0] if d.linien else null
		var e := Linien.aendere(d, 0, null)
		_pruefe(l and l.punkte.size() >= 4 and l.punkte.size() <= 14 and _anders(gezeichnet, vorher) != "" and _anders(d, vorher) == "" and d.linien.is_empty(), "%s verschwindet spurlos (%d Punkte zum Anfassen) %s" % [fall[0], l.punkte.size() if l else 0, _anders(d, vorher)])
		d.schreibe(e.vorher)
		_pruefe(_anders(d, gezeichnet) == "" and d.linien.size() == 1, "  Rueckgaengig bringt sie zurueck")
		d.schreibe(e.nachher)
		_pruefe(_anders(d, vorher) == "" and d.linien.is_empty(), "  Wiederholen")


func _pruefe_aendern() -> void:
	print("Aendern")
	for fall: Array in [["Schlange", 0.22, 2.2, 7], ["Welle", 0.12, 5.0, 7], ["Zittrig", 1.7, 0.25, 4]]:
		var pfad := PackedVector2Array()
		for i in 60:
			pfad.append(Vector2(i * 0.7 - 20, sin(i * fall[1]) * fall[2]))
		pfad = Pinsel.glaette_pfad(pfad)
		var griffe := Linien.vereinfache(pfad)
		var kurve := TerrainLinie.kurve(griffe)
		var weit := 0.0
		for p in pfad:
			var nah := INF
			for i in range(1, kurve.size()):
				nah = minf(nah, p.distance_to(Geometry2D.get_closest_point_to_segment(p, kurve[i - 1], kurve[i])))
			weit = maxf(weit, nah)
		var eng := INF
		for i in range(1, griffe.size()):
			eng = minf(eng, griffe[i].distance_to(griffe[i - 1]))
		_pruefe(weit < 0.9 and eng > 1.4 and griffe.size() <= fall[3] * 2, "%s: %d Griffe, Kurve hoechstens %.2f m daneben, engster Abstand %.1f m" % [fall[0], griffe.size(), weit, eng])
	var d := _landschaft()
	var leer := _kopie(d)
	_linie(d, W.FLUSS, SCHLANGE)
	var gezeichnet := _kopie(d)
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], d.linien[0].punkte, {}))
	_pruefe(_anders(d, gezeichnet) == "", "Ohne Aenderung neu gezeichnet kommt genau dasselbe heraus %s" % _anders(d, gezeichnet))
	var punkte := d.linien[0].punkte.duplicate()
	var alt := punkte[-1]
	punkte[-1] = Vector2(22, 20)
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], punkte, {}))
	_pruefe(d.wasser_bei(Vector2(22, 20)) > TerrainDaten.KEIN_WASSER and d.wasser_bei(alt) == TerrainDaten.KEIN_WASSER and absf(d.hoehe_bei(alt) - leer.hoehe_bei(alt)) < 0.001, "Ein verschobener Punkt nimmt den Fluss mit, am alten Platz ist wieder Wiese")
	var schmal := _breite(d, Vector2(22, 20), punkte)
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], punkte, { &"radius": 4.0 }))
	_pruefe(_breite(d, Vector2(22, 20), punkte) > schmal + 1.5 and d.linien[0].radius() == 4.0, "Breite nachtraeglich aendern (%.1f auf %.1f m)" % [schmal, _breite(d, Vector2(22, 20), punkte)])
	Linien.aendere(d, 0, null)
	_pruefe(_anders(d, leer) == "", "Auch nach drei Aenderungen loescht sie sich spurlos %s" % _anders(d, leer))

	_linie(d, W.KANTE, [Vector2(0, -20), Vector2(20, -20)])
	var hier := d.hoehe_bei(Vector2(10, -20.6)) - d.hoehe_bei(Vector2(10, -19.4))
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], d.linien[0].punkte, { &"umkehren": true, &"kanten_hoehe": 1.6 }))
	var gedreht := d.hoehe_bei(Vector2(10, -19.4)) - d.hoehe_bei(Vector2(10, -20.6))
	_pruefe(hier > 0.6 and gedreht > 1.3, "Kante umdrehen und erhoehen (%.1f auf %.1f m)" % [hier, gedreht])
	var vor := _kopie(d)
	_pruefe(Linien.aendere(d, 0, Linien.geaendert(d.linien[0], PackedVector2Array([Vector2(3, 3), Vector2(3.1, 3)]), {})).is_empty() and _anders(d, vor) == "" and d.linien.size() == 1, "Zu kurz geworden: Es bleibt alles, wie es war")


func _breite(d: TerrainDaten, ort: Vector2, punkte: PackedVector2Array) -> float:
	var weg := (punkte[-1] - punkte[-2]).normalized()
	var quer := weg.orthogonal()
	var aus := 0.0
	for i in range(-80, 81):
		aus += 0.1 if d.wasser_bei(ort - weg * 3.0 + quer * i * 0.1) > TerrainDaten.KEIN_WASSER else 0.0
	return aus


func _pruefe_ueberschneidung() -> void:
	print("Ueberschneidungen")
	var zufluss := [Vector2(6, 26), Vector2(4, 12), Vector2(2, -2)]
	var weg := [Vector2(-6, -24), Vector2(-3, 0), Vector2(-6, 24)]
	# Hauptfluss, darueber Zufluss und Strasse. Ohne den Hauptfluss muss es aussehen, als waere er nie da gewesen.
	var d := _landschaft()
	_linie(d, W.FLUSS, SCHLANGE)
	_linie(d, W.FLUSS, zufluss)
	_linie(d, W.STRASSE, weg)
	var e := Linien.aendere(d, 0, null)
	var ohne := _landschaft()
	_linie(ohne, W.FLUSS, zufluss)
	_linie(ohne, W.STRASSE, weg)
	_pruefe(_anders(d, ohne) == "" and d.linien.size() == 2, "Hauptfluss geloescht: Zufluss und Strasse wie allein gezogen %s" % _anders(d, ohne))
	d.schreibe(e.vorher)
	var punkte := d.linien[0].punkte.duplicate()
	punkte[2] += Vector2(0, -8)
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], punkte, {}))
	_pruefe(d.linien.size() == 3 and d.wasser_bei(Vector2(5, 18)) > TerrainDaten.KEIN_WASSER and d.boden_bei(Vector2(-4, 14)) == B.PFLASTER, "Hauptfluss verschoben: Zufluss und Strasse bleiben")
	# Auf eine Strasse geschoben, die vorher nicht im Weg lag: Der Fluss liegt oben, wie frisch gezogen.
	d = _landschaft()
	_linie(d, W.FLUSS, [Vector2(-5, -24), Vector2(25, -24)])
	_linie(d, W.STRASSE, [Vector2(10, -5), Vector2(10, 25)])
	e = Linien.aendere(d, 0, Linien.geaendert(d.linien[0], PackedVector2Array([Vector2(-5, 8), Vector2(25, 8)]), {}))
	ohne = _landschaft()
	_linie(ohne, W.STRASSE, [Vector2(10, -5), Vector2(10, 25)])
	_linie(ohne, W.FLUSS, [Vector2(-5, 8), Vector2(25, 8)])
	_pruefe(_anders(d, ohne) == "" and e.stelle == 1 and d.linien[1].art == TerrainLinie.Art.FLUSS, "Auf eine Strasse geschobener Fluss liegt oben %s" % _anders(d, ohne))
	d = _landschaft()
	_linie(d, W.FLUSS, [Vector2(-5, 0), Vector2(25, 0)])
	_linie(d, W.STRASSE, [Vector2(-5, 6), Vector2(25, 6)])
	e = Linien.aendere(d, 0, Linien.geaendert(d.linien[0], PackedVector2Array([Vector2(-5, 0), Vector2(25, 14)]), {}))
	_pruefe(e.stelle == 1 and d.wasser_bei(Vector2(8, 6)) > TerrainDaten.KEIN_WASSER, "Auch wenn die Strasse vorher schon dicht daneben lag")
	# Die mittlere loeschen, darunter und darueber bleibt alles.
	d = _landschaft()
	_linie(d, W.FLUSS, SCHLANGE)
	_linie(d, W.STRASSE, weg)
	_linie(d, W.KANTE, [Vector2(-10, 12), Vector2(8, 12)])
	Linien.aendere(d, 1, null)
	ohne = _landschaft()
	_linie(ohne, W.FLUSS, SCHLANGE)
	_linie(ohne, W.KANTE, [Vector2(-10, 12), Vector2(8, 12)])
	_pruefe(_anders(d, ohne) == "", "Strasse zwischen Fluss und Kante geloescht %s" % _anders(d, ohne))
	Linien.aendere(d, 1, null)
	Linien.aendere(d, 0, null)
	_pruefe(_anders(d, _landschaft()) == "", "Nacheinander alles geloescht: wieder die leere Landschaft %s" % _anders(d, _landschaft()))


func _pruefe_spaetere_arbeit() -> void:
	print("Spaetere Arbeit bleibt erhalten")
	var d := _landschaft()
	_linie(d, W.STRASSE, [Vector2(-5, -20), Vector2(20, -20)])
	var huegel := _pinsel(W.HOEHER, 5.0)
	_male(huegel, d, [Vector2(8, -20), Vector2(8, -20), Vector2(8, -20)])
	_male(_pinsel(W.BODEN, 2.0), d, [Vector2(15, -20)])
	Linien.aendere(d, 0, null)
	var ohne := _landschaft()
	_male(huegel, ohne, [Vector2(8, -20), Vector2(8, -20), Vector2(8, -20)])
	var ab := 0.0
	for x in range(-10, 25):
		for z in range(-26, -14):
			ab = maxf(ab, absf(d.hoehe_bei(Vector2(x, z)) - ohne.hoehe_bei(Vector2(x, z))))
	_pruefe(ab < 0.01 and ohne.hoehe_bei(Vector2(8, -20)) > _landschaft().hoehe_bei(Vector2(8, -20)) + 0.1, "Ein Huegel, der auf der Strasse steht, bleibt (%.3f m Abweichung)" % ab)
	_pruefe(d.boden_bei(Vector2(15, -20)) == B.ERDE and d.boden_bei(Vector2(0, -20)) == B.WIESE, "Uebermalte Stellen behalten ihren neuen Boden")
	d = _landschaft()
	_linie(d, W.FLUSS, [Vector2(0, 15), Vector2(25, 15)])
	_male(_pinsel(W.SEE, 5.0), d, [Vector2(12, 15)])
	Linien.aendere(d, 0, null)
	_pruefe(d.wasser_bei(Vector2(12, 18.5)) > TerrainDaten.KEIN_WASSER and d.wasser_bei(Vector2(24, 15)) == TerrainDaten.KEIN_WASSER, "Ein See auf dem Fluss bleibt")
	d = _landschaft()
	_linie(d, W.KANTE, [Vector2(0, -20), Vector2(12, -20)])
	_linie(d, W.STRASSE, [Vector2(0, 20), Vector2(20, 20)])
	var da := d.linien.map(func(l: TerrainLinie) -> bool: return Linien.lebt(d, l))
	_male(_pinsel(W.RADIERER, 14.0), d, [Vector2(6, -20)])
	var weg := _pinsel(W.BODEN, 14.0)
	weg.umkehren = true
	_male(weg, d, [Vector2(10, 20)])
	_pruefe(da == [true, true] and d.linien.map(func(l: TerrainLinie) -> bool: return Linien.lebt(d, l)) == [false, false], "Wegradierte Linien gelten nicht mehr")


func _pruefe_achsen() -> void:
	print("Achsen an einem Punkt")
	var kamera := Camera3D.new()
	root.add_child(kamera)
	var schlecht := 0
	var daneben := 0.0
	var laengen := []
	for lage: Transform3D in [Transform3D.IDENTITY, Transform3D(Basis(Vector3.UP, 0.7), Vector3(40, 3, -9)), Transform3D(Basis.from_scale(Vector3.ONE * 2.0), Vector3.ZERO)]:
		for weit: float in [6.0, 60.0]:
			var ort := Vector3(4, 2, -3)
			kamera.look_at_from_position(lage * ort + Vector3(0.6, 0.8, 0.5) * weit, lage * ort)
			var mitte := kamera.unproject_position(lage * ort)
			var enden := Achsen.spitzen(kamera, lage, ort, true)
			for achse in 3:
				laengen.append(mitte.distance_to(enden[achse]))
				if Achsen.treffer(mitte, enden, mitte.lerp(enden[achse], 0.6)) != achse:
					schlecht += 1
				# Greifen, 1,5 m weiter ziehen: Der Punkt muss genau dort ankommen.
				var von := mitte.lerp(enden[achse], 0.5)
				var griff := Achsen.weg(kamera, lage, ort, achse, von)
				var ziel := kamera.unproject_position(lage * (ort + Achsen.RICHTUNGEN[achse] * (griff + 1.5)))
				daneben = maxf(daneben, absf(Achsen.weg(kamera, lage, ort, achse, ziel) - griff - 1.5))
			if Achsen.treffer(mitte, enden, mitte) != -1:
				schlecht += 1
	_pruefe(schlecht == 0 and laengen.min() > 30.0 and laengen.max() < 110.0, "Nah und fern gleich gross und richtig getroffen, auch auf gedrehten Karten (%.0f bis %.0f Pixel)" % [laengen.min(), laengen.max()])
	_pruefe(daneben < 0.01, "Der Punkt folgt der Maus auf der Achse (%.4f m daneben)" % daneben)
	kamera.look_at_from_position(Vector3(4, 30, -3), Vector3(4, 2, -3), Vector3.FORWARD)
	var oben := Achsen.spitzen(kamera, Transform3D.IDENTITY, Vector3(4, 2, -3), true)
	_pruefe(oben[1] == Vector2.INF and oben[0] != Vector2.INF and is_nan(Achsen.weg(kamera, Transform3D.IDENTITY, Vector3(4, 2, -3), 1, kamera.unproject_position(Vector3(4, 2, -3)))), "Genau von oben gibt es keine Y-Achse")
	_pruefe(Achsen.spitzen(kamera, Transform3D.IDENTITY, Vector3(4, 2, 5), false)[1] == Vector2.INF, "Sprungkanten haben keine")
	kamera.free()


func _pruefe_hub() -> void:
	print("Punkte heben und senken")
	var d := TerrainDaten.neu(64)
	var leer := _kopie(d)
	_linie(d, W.STRASSE, [Vector2(-24, 0), Vector2(24, 0)])
	var punkte := PackedVector2Array([Vector2(-24, 0), Vector2(0, 0), Vector2(24, 0)])
	var e := Linien.aendere(d, 0, Linien.geaendert(d.linien[0], punkte, {}, PackedFloat32Array([0, 3, 0])))
	_pruefe(absf(d.hoehe_bei(Vector2.ZERO) - 3.0) < 0.35 and absf(d.hoehe_bei(Vector2(-12, 0)) - 1.5) < 0.2 and absf(d.hoehe_bei(Vector2(-24, 0))) < 0.05, "Eine Strasse steigt gleichmaessig zum Punkt an (%.2f, %.2f m)" % [d.hoehe_bei(Vector2(-12, 0)), d.hoehe_bei(Vector2.ZERO)])
	var gehoben := _kopie(d)
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], punkte, {}))
	_pruefe(_anders(d, gehoben) == "" and d.linien[0].hub == PackedFloat32Array([0, 3, 0]), "Noch einmal gezeichnet haeuft sich nichts auf %s" % _anders(d, gehoben))
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], PackedVector2Array([Vector2(-24, 0), Vector2(0, 6), Vector2(24, 0)]), {}))
	_pruefe(d.hoehe_bei(Vector2(0, 6)) > 2.6 and absf(d.hoehe_bei(Vector2(0, -4))) < 0.01, "Zur Seite verschoben behaelt er seine Hoehe")
	var pfad := "user://hub_test.res"
	ResourceSaver.save(d, pfad)
	_pruefe((ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainDaten).linien[0].hub == d.linien[0].hub, "Speichern und laden")
	DirAccess.remove_absolute(pfad)
	Linien.aendere(d, 0, null)
	_pruefe(_anders(d, leer) == "", "Geloescht verschwindet auch der Damm %s" % _anders(d, leer))
	d.schreibe(e.vorher)
	_pruefe(absf(d.hoehe_bei(Vector2.ZERO)) < 0.01 and d.linien[0].hub.is_empty(), "Rueckgaengig")

	# Fluss: Der gehobene Anfang wird zur Quelle, auch gegen die Richtung, in der gezogen wurde.
	d = _kopie(leer)
	_linie(d, W.FLUSS, [Vector2(-24, 0), Vector2(24, 0)])
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], punkte, {}, PackedFloat32Array([0, 0, 4])))
	_pruefe(d.wasser_bei(Vector2(22, 0)) > 3.0 and absf(d.wasser_bei(Vector2(-20, 0)) + 0.2) < 0.05 and d.stroemung_bei(Vector2(-10, 0)).x < -0.3, "Ein gehobenes Ende wird zur Quelle, das Wasser fliesst von dort weg")
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], punkte, {}, PackedFloat32Array([0, -1.5, 0])))
	_pruefe(d.wasser_bei(Vector2.ZERO) < -1.2, "Gesenkt liegt der Fluss tiefer (%.2f m)" % d.wasser_bei(Vector2.ZERO))
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], punkte, {}, PackedFloat32Array([2, 5, 0])))
	_pruefe(absf(d.wasser_bei(Vector2.ZERO) - 4.8) < 0.05 and absf(d.wasser_bei(Vector2(-24, 0)) - 1.8) < 0.05 and absf(d.wasser_bei(Vector2(24, 0)) + 0.2) < 0.05
			and d.stroemung_bei(Vector2(-12, 0)).x < -0.3 and d.stroemung_bei(Vector2(12, 0)).x > 0.3, "Ein gehobener Punkt wird zur Quelle, das Wasser fliesst nach beiden Seiten")
	_pruefe_unabhaengig()
	_pruefe_senke()
	# In einen See gesenkt bleibt dessen Spiegel stehen.
	d = _kopie(leer)
	_male(_pinsel(W.SEE, 8.0), d, [Vector2(20, 0)])
	_linie(d, W.FLUSS, [Vector2(-24, 0), Vector2(20, 0)])
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], d.linien[0].punkte, {}, PackedFloat32Array([0, -3])))
	_pruefe(absf(d.wasser_bei(Vector2(20, 4)) + 0.2) < 0.01 and absf(d.wasser_bei(Vector2(8, 0)) + 0.2) < 0.05 and d.linien[0].hub == PackedFloat32Array([0, 0]), "Im See gibt dessen Wasser die Hoehe vor")
	var drei := PackedVector2Array([Vector2(-24, 0), Vector2(-4, 0), Vector2(20, 0)])
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], drei, {}, PackedFloat32Array([0, -2, 0])))
	_pruefe(absf(d.wasser_bei(Vector2(20, 4)) + 0.2) < 0.01 and absf(d.wasser_bei(Vector2(-4, 0)) + 2.2) < 0.05, "Daneben laesst er sich trotzdem senken (%.2f m)" % d.wasser_bei(Vector2(-4, 0)))


## Jeder Punkt laesst sich heben und senken, ohne dass sich ein anderer mitbewegt.
func _pruefe_unabhaengig() -> void:
	var orte := PackedVector2Array([Vector2(-28, 0), Vector2(-14, 5), Vector2(0, 0), Vector2(9, -4), Vector2(28, 0)])
	for w: int in [W.STRASSE, W.FLUSS]:
		var huegel := TerrainDaten.neu(64)
		for i in huegel.hoehen.size():
			huegel.hoehen[i] = 4.0 - (i % huegel.punkte()) * 0.02 + sin((i % huegel.punkte()) * 0.15) * 0.4
		_linie(huegel, w, Array(orte))
		Linien.aendere(huegel, 0, Linien.geaendert(huegel.linien[0], orte, {}))
		var hoehe := func(d: TerrainDaten, ort: Vector2) -> float: return d.wasser_bei(ort) if w == W.FLUSS else d.hoehe_bei(ort)
		var andere := 0.0
		var eigener := 0.0
		for weit: float in [-5.0, -1.0, 3.0]:
			for k in orte.size():
				var d := _kopie(huegel)
				var hub := PackedFloat32Array([0, 1, 0, 0, 0]) if k != 1 else PackedFloat32Array([0, 0, 0, 1, 0])
				Linien.aendere(d, 0, Linien.geaendert(d.linien[0], orte, {}, hub))
				var davor := Array(orte).map(func(o: Vector2) -> float: return hoehe.call(d, o))
				hub[k] = weit
				Linien.aendere(d, 0, Linien.geaendert(d.linien[0], orte, {}, hub))
				for j in orte.size():
					var weg: float = hoehe.call(d, orte[j]) - davor[j]
					if j == k:
						eigener = maxf(eigener, absf(weg - weit))
					else:
						andere = maxf(andere, absf(weg))
		_pruefe(andere < 0.1 and eigener < 0.1, "%s: Jeder Punkt bewegt sich fuer sich (andere hoechstens %.2f m, er selbst auf %.2f m genau)" % ["Fluss" if w == W.FLUSS else "Strasse", andere, eigener])


## In eine tiefe Senke stuerzt der Fluss von beiden Seiten, auch gegen die Richtung, in der er gezogen wurde.
func _pruefe_senke() -> void:
	var orte := PackedVector2Array([Vector2(-28, 0), Vector2(-9, 0), Vector2(0, 0), Vector2(9, 0), Vector2(28, 0)])
	var d := TerrainDaten.neu(64)
	_linie(d, W.FLUSS, Array(orte))
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], orte, {}, PackedFloat32Array([0, 0, -7, 0, 0])))
	var hinein := 0
	var falsch := 0
	for i in range(0, d.faelle.size(), 4):
		var a := Vector2(d.faelle[i], d.faelle[i + 1])
		var b := Vector2(d.faelle[i + 2], d.faelle[i + 3])
		var vorn := TerrainDaten.sprungrichtung(a, b)
		var mitte := (a + b) * 0.5
		if d.wasser_bei(mitte - vorn) - d.wasser_bei(mitte + vorn) > 0.5 and vorn.x * mitte.x < 0.0:
			hinein += 1
		else:
			falsch += 1
	var trocken := 0
	var bergauf := 0.0
	for x in range(-27, 27):
		trocken += int(d.wasser_bei(Vector2(x, 0)) <= d.hoehe_bei(Vector2(x, 0)))
		var steigt := d.wasser_bei(Vector2(x + 1, 0)) - d.wasser_bei(Vector2(x, 0))
		bergauf = maxf(bergauf, steigt if x < 0 else -steigt)
	_pruefe(hinein >= 2 and falsch == 0 and trocken == 0 and bergauf < 0.01, "In eine Senke fallen von beiden Seiten Wasserfaelle (%d richtig, %d falsch, %d trocken, bergauf %.2f)" % [hinein, falsch, trocken, bergauf])
	_pruefe(d.stroemung_bei(Vector2(-14, 0)).x > 0.3 and d.stroemung_bei(Vector2(14, 0)).x < -0.3, "Und das Wasser fliesst von beiden Seiten hinein (%.2f, %.2f)" % [d.stroemung_bei(Vector2(-14, 0)).x, d.stroemung_bei(Vector2(14, 0)).x])
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	_pruefe(t._fall_liste.size() == hinein and t._faelle.mesh != null, "Alle sind zu sehen (%d von %d)" % [t._fall_liste.size(), hinein])
	t.free()


func _pruefe_karte() -> void:
	print("Karte")
	var d := _landschaft()
	_linie(d, W.FLUSS, SCHLANGE)
	_linie(d, W.STRASSE, [Vector2(0, 20), Vector2(20, 20)])
	var pfad := "user://test_linien.res"
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	var gross := FileAccess.get_file_as_bytes(pfad).size()
	var e: TerrainDaten = ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE)
	Linien.aendere(e, 0, null)
	Linien.aendere(e, 0, null)
	_pruefe(_anders(e, _landschaft()) == "", "Nach Speichern und Laden noch aenderbar %s" % _anders(e, _landschaft()))
	d.linien = [] as Array[TerrainLinie]
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	print("  Dateigroesse: %d KB mit, %d KB ohne Linien" % [gross / 1024, FileAccess.get_file_as_bytes(pfad).size() / 1024])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pfad))
	d = _landschaft()
	_linie(d, W.FLUSS, SCHLANGE)
	d.schreibe(d.in_groesse(128))
	Linien.aendere(d, 0, null)
	var soll := _landschaft()
	soll.schreibe(soll.in_groesse(128))
	_pruefe(_anders(d, soll) == "" and d.ist_gueltig(), "Auch auf der vergroesserten Karte %s" % _anders(d, soll))
	d = _landschaft(128)
	_linie(d, W.FLUSS, [Vector2(-60, 0), Vector2(60, 0)])
	d.schreibe(d.in_groesse(64))
	Linien.aendere(d, 0, null)
	_pruefe(d.ist_gueltig() and d.wasser_bei(Vector2.ZERO) == TerrainDaten.KEIN_WASSER and d.linien.is_empty(), "Auf der verkleinerten Karte loescht sich der sichtbare Teil")


func _miss() -> void:
	print("Tempo (256 m)")
	var d := _landschaft(256)
	var zeit := Time.get_ticks_msec()
	_linie(d, W.FLUSS, [Vector2(-110, -100), Vector2(-30, 20), Vector2(40, -20), Vector2(110, 90)])
	print("  Fluss von 260 m ziehen: %d ms" % (Time.get_ticks_msec() - zeit))
	_linie(d, W.STRASSE, [Vector2(-100, 60), Vector2(0, 0), Vector2(100, -60)])
	var punkte := d.linien[0].punkte.duplicate()
	punkte[1] += Vector2(4, 4)
	zeit = Time.get_ticks_msec()
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], punkte, {}))
	zeit = Time.get_ticks_msec() - zeit
	print("  Einen Punkt verschieben, mit kreuzender Strasse: %d ms" % zeit)
