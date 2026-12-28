extends "res://tests/test_terrain.gd"
## Prueft Strassen und Mauern, die an einem TerrainVerbinder haengen, und Strassen mit ungenauem Rand. Das Ziehen und
## Rueckgaengigmachen im Editor selbst laesst sich hier nicht pruefen.
## Aufruf: godot --headless --path . --script res://tests/test_verbinder.gd

const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")


func _laufe() -> void:
	_pruefe_lage()
	_pruefe_einrasten()
	_pruefe_nachziehen()
	_pruefe_mauer()
	_pruefe_loesen()
	_pruefe_paket()
	_pruefe_ungenau()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _strasse(d: TerrainDaten, orte: Array, mehr := {}) -> void:
	var p := Pinsel.new()
	p.werkzeug = Pinsel.Werkzeug.STRASSE
	p.radius = 1.5
	p.boden = TerrainDaten.Boden.ERDE
	for was: String in mehr:
		p.set(was, mehr[was])
	p.beginne(d, orte[0])
	p.linie(PackedVector2Array(orte))
	p.beende()


func _lage(ort: Vector2, richtung: Vector2, hoehe := 0.0) -> Dictionary:
	return { ort = ort, richtung = richtung, hoehe = hoehe }


## Eine Strasse, deren Anfang an "Haus/Tuer" haengt.
func _an_tuer(d: TerrainDaten, hoehe := 0.0) -> void:
	var lagen: Array[Dictionary] = [_lage(Vector2(-10, 0), Vector2.DOWN, hoehe), {}]
	var e := Linien.eingerastet(PackedVector2Array([Vector2(-10.6, 0.4), Vector2(-6, 4), Vector2(0, 8), Vector2(8, 9), Vector2(20, 8)]), lagen, false)
	_strasse(d, Array(e.pfad), { verbinder = PackedStringArray(["Haus/Tuer", ""]), richtungen = e.richtungen, enden_hoehe = Vector2(hoehe, INF) })


func _pruefe_lage() -> void:
	print("Lage und Arten")
	var t := Node3D.new()
	t.position = Vector3(100, 5, 0)
	root.add_child(t)
	var v := TerrainVerbinder.new()
	v.position = Vector3(110, 6, 3)
	v.rotation.y = PI / 2.0
	root.add_child(v)
	var lage := v.lage_auf(t)
	_pruefe(lage.ort.is_equal_approx(Vector2(10, 3)) and lage.richtung.is_equal_approx(Vector2(-1, 0)) and is_equal_approx(lage.hoehe, 1.0), "Ort, Richtung und Hoehe zaehlen ab der Karte %s" % lage)
	v.rotation = Vector3(PI / 2.0, 0, 0)
	_pruefe(v.lage_auf(t).richtung == Vector2.ZERO, "Ein senkrechter Pfeil gibt keine Richtung vor")
	_pruefe(v.get_child_count(true) == 0, "Im Spiel gibt es keinen Pfeil")
	var A := TerrainVerbinder.Art
	for fall: Array in [["2b_ziegelmauer", A.MAUER], ["2_zaun", A.MAUER], ["1_hecke", A.HECKE], ["6_steg", A.STEG], ["6a_holzbruecke", A.BRUECKE]]:
		_pruefe(TerrainVerbinder.art_von(_typ(fall[0])) == fall[1], "%s dockt richtig an" % fall[0])
	_pruefe(TerrainVerbinder.art_von(null) == A.STRASSE, "Strasse auch")
	t.free()
	v.free()


func _pruefe_einrasten() -> void:
	print("Einrasten")
	var d := TerrainDaten.neu(64)
	_an_tuer(d, 0.5)
	var l := d.linien[0]
	var pfad := l.verlauf()
	_pruefe(l.punkte[0] == Vector2(-10, 0) and l.haengt(0) and not l.haengt(1), "Der Anfang sitzt genau am Verbinder, das Ende ist frei")
	_pruefe(absf((pfad[2] - pfad[0]).angle_to(Vector2.DOWN)) < 0.25, "Sie laeuft in Pfeilrichtung los")
	_pruefe(absf(d.hoehe_bei(Vector2(-10, 0)) - 0.5) < 0.05 and absf(d.hoehe_bei(Vector2(8, 9))) < 0.02, "Vor der Tuer liegt sie auf deren Hoehe (%.2f), weiter weg auf dem Boden" % d.hoehe_bei(Vector2(-10, 0)))
	var lagen: Array[Dictionary] = [_lage(Vector2(-10, 0), Vector2.UP), {}]
	var gerade := Linien.eingerastet(PackedVector2Array([Vector2(-9, 1), Vector2(10, 5)]), lagen, true)
	_pruefe(gerade.pfad == PackedVector2Array([Vector2(-10, 0), Vector2(10, 5)]), "Eine gerade Linie bleibt gerade")
	var weg := Linien.eingerastet(PackedVector2Array([Vector2(-10, 1), Vector2(-10, 8), Vector2(-10, 20)]), lagen, false)
	_pruefe(weg.richtungen[0] == Vector2.ZERO, "Zeigt der Pfeil nach hinten, macht sie keine Kehre")


func _pruefe_nachziehen() -> void:
	print("Nachziehen")
	var d := TerrainDaten.neu(64)
	var leer := d.boden_a.duplicate()
	_an_tuer(d, 0.5)
	var hoehen := d.hoehen.duplicate()
	var boden := d.boden_a.duplicate()
	var l := d.linien[0]
	var frei := l.punkte[-1]
	var neu := _lage(Vector2(-16, -8), Vector2.RIGHT, 0.3)
	_pruefe(not Linien.ist_verrutscht(l, 0, _lage(Vector2(-10, 0), Vector2.DOWN, 0.5)) and Linien.ist_verrutscht(l, 0, neu), "Merkt, ob sich der Verbinder bewegt hat")
	var lagen: Array[Dictionary] = [neu, {}]
	var e := Linien.aendere(d, 0, Linien.nachgezogen(l, lagen))
	var danach := d.linien[0]
	_pruefe(danach.punkte[0] == neu.ort and danach.punkte[-1] == frei and danach.verbinder[0] == "Haus/Tuer", "Der Anfang geht mit, das freie Ende bleibt")
	_pruefe(not Linien.ist_verrutscht(danach, 0, neu), "Danach gibt es nichts mehr nachzuziehen")
	_pruefe(d.boden_bei(neu.ort) == TerrainDaten.Boden.ERDE and d.boden_bei(Vector2(-10, 0)) != TerrainDaten.Boden.ERDE and absf(d.hoehe_bei(Vector2(-10, 0))) < 0.02, "Am alten Ort kommt der Boden zurueck")
	d.schreibe(e.vorher)
	_pruefe(d.hoehen == hoehen and d.boden_a == boden and d.linien[0] == l, "Rueckgaengig")
	d.schreibe(e.nachher)
	_pruefe(d.linien[0].punkte[0] == neu.ort, "Wiederholen")
	Linien.aendere(d, 0, null)
	_pruefe(d.boden_a == leer, "Loeschen hinterlaesst nichts")
	# Beide Enden haengen, nur eines bewegt sich.
	_strasse(d, [Vector2(-10, 0), Vector2(0, 0), Vector2(10, 0)], { verbinder = PackedStringArray(["A", "B"]), richtungen = PackedVector2Array([Vector2.RIGHT, Vector2.LEFT]), enden_hoehe = Vector2.ZERO })
	lagen = [{}, _lage(Vector2(14, 6), Vector2.UP)]
	Linien.aendere(d, 0, Linien.nachgezogen(d.linien[0], lagen))
	_pruefe(d.linien[0].punkte[0] == Vector2(-10, 0) and d.linien[0].punkte[-1] == Vector2(14, 6) and d.linien[0].haengt(0) and d.linien[0].haengt(1), "Zwischen zwei Haeusern bleibt das andere Ende dran")


func _pruefe_mauer() -> void:
	print("Mauer am Tor")
	var d := TerrainDaten.neu(64)
	var p := _reihe(_typ("2b_ziegelmauer"), 1.0)
	p.verbinder = PackedStringArray(["", "Tor/Links"])
	p.richtungen = PackedVector2Array([Vector2.ZERO, Vector2.LEFT])
	p.beginne(d, Vector2(-20, 5))
	p.linie(PackedVector2Array([Vector2(-20, 5), Vector2(-10, 5), Vector2(0, 0)]))
	p.beende()
	var l := d.linien[0] if d.linien else null
	_pruefe(l != null and l.haengt(1) and l.punkte[-1].distance_to(Vector2.ZERO) < 0.01, "Auch eine Mauer haengt am Verbinder")
	var lagen: Array[Dictionary] = [{}, _lage(Vector2(6, -4), Vector2.LEFT)]
	Linien.aendere(d, 0, Linien.nachgezogen(l, lagen))
	var teile := d.linien[0].objekte
	var letztes: PackedFloat32Array = teile.slice(teile.size() - TerrainDaten.SCHRITT)
	_pruefe(d.linien[0].punkte[-1] == Vector2(6, -4) and Vector2(letztes[0], letztes[1]).distance_to(Vector2(6, -4)) < 1.2 and d.linien[0].haengt(1), "Und zieht nach")


func _pruefe_loesen() -> void:
	print("Loesen und verbinden")
	var d := TerrainDaten.neu(64)
	_an_tuer(d)
	var l := d.linien[0]
	var punkte := l.punkte.duplicate()
	punkte[-1] += Vector2(0, 4)
	_pruefe(Linien.geaendert(l, punkte, {}).haengt(0), "Das andere Ende zu verschieben loest nichts")
	punkte[0] += Vector2(3, 0)
	var frei := Linien.geaendert(l, punkte, {})
	_pruefe(not frei.haengt(0) and frei.verbinder.is_empty() and frei.einstellungen[&"enden_hoehe"] == Linien.FREI and l.haengt(0), "Wegziehen loest die Linie")
	_strasse(d, [Vector2(30, 8), Vector2(22, 8)], { verbinder = PackedStringArray(["Turm", ""]), richtungen = PackedVector2Array([Vector2.LEFT, Vector2.ZERO]), enden_hoehe = Vector2(0.2, INF) })
	Linien.verbinde(d, 0, 1)
	_pruefe(d.linien.size() == 1 and d.linien[0].verbinder == PackedStringArray(["Haus/Tuer", "Turm"]) and is_equal_approx(d.linien[0].einstellungen[&"enden_hoehe"].y, 0.2), "Beim Verbinden bleiben beide aeusseren Enden dran")


func _pruefe_paket() -> void:
	print("Reise zum Tablet und zurueck")
	var d := TerrainDaten.neu(64)
	_an_tuer(d, 0.5)
	var zurueck := Paket._baue_karte(bytes_to_var(var_to_bytes(Paket._lies_karte(d))), Paket.alle_typen([d] as Array[TerrainDaten]))
	_pruefe(zurueck.fehler == "" and zurueck.daten.linien[0].verbinder == d.linien[0].verbinder and zurueck.daten.linien[0].richtungen == d.linien[0].richtungen and zurueck.daten.linien[0].einstellungen == d.linien[0].einstellungen, "Die Verbindung bleibt erhalten %s" % zurueck.fehler)


## Breite der Strasse an jedem Schnitt quer zu ihr.
func _breiten(d: TerrainDaten) -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	for x in range(-20, 21):
		var zahl := 0
		for z in range(-24, 25):
			zahl += int(d.boden_bei(Vector2(x, z * 0.25)) == TerrainDaten.Boden.ERDE)
		aus.append(zahl * 0.25)
	return aus


func _schwankung(breiten: PackedFloat32Array) -> float:
	var s := breiten.duplicate()
	s.sort()
	return s[-1] - s[0]


func _pruefe_ungenau() -> void:
	print("Ungenaue Strassen")
	var orte := [Vector2(-24, 0), Vector2(0, 0), Vector2(24, 0)]
	var karten := {}
	for wert: float in [0.0, 0.4, 1.0]:
		var d := TerrainDaten.neu(64)
		_strasse(d, orte, { ungenau = wert, radius = 2.0 })
		karten[wert] = d
	var glatt := _breiten(karten[0.0])
	var halb := _breiten(karten[0.4])
	var voll := _breiten(karten[1.0])
	_pruefe(_schwankung(glatt) <= 0.25 and _schwankung(halb) > 0.5 and _schwankung(voll) > _schwankung(halb), "Die Breite schwankt um %.2f, %.2f und %.2f m" % [_schwankung(glatt), _schwankung(halb), _schwankung(voll)])
	var schmal := voll.duplicate()
	schmal.sort()
	_pruefe(schmal[0] > 0.5, "Nirgends reisst sie ab (schmalste Stelle %.2f m)" % schmal[0])
	var d: TerrainDaten = karten[1.0]
	var vorher := d.boden_a.duplicate()
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], d.linien[0].punkte, {}))
	_pruefe(d.boden_a == vorher, "Neu gezeichnet kommt derselbe Rand heraus")
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], d.linien[0].punkte, { &"ungenau_form": 7 }))
	_pruefe(d.boden_a != vorher, "Eine andere Zahl ergibt einen anderen")
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], d.linien[0].punkte, { &"ungenau": 0.0 }))
	_pruefe(d.boden_a == karten[0.0].boden_a, "Auf 0 gestellt ist sie wieder glatt, ohne Reste")
	Linien.aendere(d, 0, null)
	_pruefe(d.boden_a == TerrainDaten.neu(64).boden_a, "Loeschen hinterlaesst nichts")
	# Strassen von frueher kennen den Wert nicht.
	_strasse(d, orte)
	d.linien[0].einstellungen.erase(&"ungenau")
	d.linien[0].einstellungen.erase(&"ungenau_form")
	d.linien[0].einstellungen.erase(&"enden_hoehe")
	vorher = d.boden_a.duplicate()
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], d.linien[0].punkte, {}))
	_pruefe(d.boden_a == vorher, "Alte Strassen bleiben, wie sie sind")
