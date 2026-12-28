extends "res://tests/test_linien.gd"
## Prueft, dass sich zwei Fluesse oder Strassen zu einer Linie verbinden lassen.
## Aufruf: godot --headless --path . --script res://tests/test_verbinden.gd


func _laufe() -> void:
	_pruefe_verbinden()
	_pruefe_alte_kanten()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe_verbinden() -> void:
	print("Zwei Linien zu einer machen")
	var links := [Vector2(-28, -8), Vector2(-16, -2), Vector2(-3, -6)]
	var rechts := [Vector2(3, -5), Vector2(14, 2), Vector2(27, -4)]
	for fall: Array in [["Strassen", W.STRASSE, B.PFLASTER], ["Fluesse", W.FLUSS, -1]]:
		for wie: Array in [["hintereinander", links, rechts], ["erste andersherum", [links[2], links[1], links[0]], rechts], ["beide andersherum", [links[2], links[1], links[0]], [rechts[2], rechts[1], rechts[0]]]]:
			var d := _landschaft()
			var leer := _kopie(d)
			_linie(d, fall[1], wie[1])
			_linie(d, fall[1], wie[2])
			var davor := _kopie(d)
			var e := Linien.verbinde(d, 0, 1)
			var da := 0
			var pfad := d.linien[0].verlauf()
			for p in pfad:
				da += int(d.boden_bei(p) == fall[2] if fall[2] >= 0 else d.wasser_bei(p) > TerrainDaten.KEIN_WASSER)
			var enden := [pfad[0].x, pfad[-1].x]
			_pruefe(d.linien.size() == 1 and da == pfad.size() and enden.min() < -27.0 and enden.max() > 26.0 and _naechste_stelle(pfad, wie[1][0]) < _naechste_stelle(pfad, wie[1][2]), "%s, %s: eine Linie ohne Luecke in der Richtung der ersten (%d von %d Stellen)" % [fall[0], wie[0], da, pfad.size()])
			var zusammen := _kopie(d)
			d.schreibe(e.vorher)
			_pruefe(_anders(d, davor) == "" and d.linien.size() == 2, "  Rueckgaengig: wieder zwei %s" % _anders(d, davor))
			d.schreibe(e.nachher)
			_pruefe(_anders(d, zusammen) == "" and d.linien.size() == 1, "  Wiederholen %s" % _anders(d, zusammen))
			Linien.aendere(d, 0, null)
			_pruefe(_anders(d, leer) == "", "  Geloescht bleibt nichts zurueck %s" % _anders(d, leer))
	var d := _landschaft()
	_linie(d, W.STRASSE, links)
	_linie(d, W.STRASSE, [links[2] + Vector2(0.4, 0.2), Vector2(10, 0)], { radius = 3.0, boden = B.KIES })
	var zahl := d.linien[0].punkte.size() + d.linien[1].punkte.size()
	Linien.verbinde(d, 0, 1)
	_pruefe(d.linien[0].punkte.size() == zahl - 1 and d.linien[0].radius() == 1.5 and d.boden_bei(Vector2(8, 0)) == B.PFLASTER, "Treffen sich die Enden schon, wird daraus ein Punkt. Breite und Belag gibt die markierte vor")
	# Die andere liegt darunter, dazwischen eine dritte, die beide kreuzt.
	d = _landschaft()
	_linie(d, W.FLUSS, rechts)
	_linie(d, W.STRASSE, [Vector2(-10, -20), Vector2(-10, 20)])
	_linie(d, W.FLUSS, links)
	var e := Linien.verbinde(d, 2, 0)
	_pruefe(d.linien.size() == 2 and e.stelle >= 0 and d.linien[e.stelle].art == TerrainLinie.Art.FLUSS and d.boden_bei(Vector2(-10, 15)) == B.PFLASTER and d.wasser_bei(Vector2(14, 2)) > TerrainDaten.KEIN_WASSER, "Auch in anderer Reihenfolge, die Strasse dazwischen bleibt")
	_pruefe(Linien.verbinde(d, 0, 1).is_empty() and Linien.verbinde(d, 0, 0).is_empty() and d.linien.size() == 2, "Fluss und Strasse oder eine Linie mit sich selbst: geht nicht, und nichts aendert sich")
	# Gehobene Punkte bleiben gehoben.
	d = TerrainDaten.neu(64)
	_linie(d, W.STRASSE, [Vector2(-24, 0), Vector2(-2, 0)])
	_linie(d, W.STRASSE, [Vector2(24, 0), Vector2(2, 0)])
	Linien.aendere(d, 1, Linien.geaendert(d.linien[1], PackedVector2Array([Vector2(24, 0), Vector2(13, 0), Vector2(2, 0)]), {}, PackedFloat32Array([0, 3, 0])))
	Linien.verbinde(d, 0, 1)
	_pruefe(d.linien.size() == 1 and absf(d.hoehe_bei(Vector2(13, 0)) - 3.0) < 0.4, "Gehobene Punkte behalten ihre Hoehe (%.2f m)" % d.hoehe_bei(Vector2(13, 0)))


func _naechste_stelle(pfad: PackedVector2Array, ort: Vector2) -> int:
	var aus := 0
	for i in pfad.size():
		if pfad[i].distance_to(ort) < pfad[aus].distance_to(ort):
			aus = i
	return aus


## Bis Version 1.6 gab es Sprungkanten mit der Art 2.
func _pruefe_alte_kanten() -> void:
	print("Karten mit Sprungkanten aus Version 1.6")
	var d := _landschaft()
	_linie(d, W.STRASSE, [Vector2(-20, 0), Vector2(0, 0)])
	var alt := TerrainLinie.new()
	alt.set(&"art", 2)
	alt.punkte = PackedVector2Array([Vector2(0, 10), Vector2(10, 10)])
	d.linien.append(alt)
	var hoehen := d.hoehen.duplicate()
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	_pruefe(d.linien.size() == 1 and d.linien[0].art == TerrainLinie.Art.STRASSE and d.hoehen == hoehen, "Die Kante faellt aus der Liste, der Boden bleibt")
	t.free()
	_pruefe((load("res://beispiel/schau_karte.res") as TerrainDaten).ist_gueltig(), "Die gespeicherte Karte mit Kanten laedt")
