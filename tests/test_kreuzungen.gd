extends "res://tests/test_terrain.gd"
## Prueft Kreuzungen: Strassen, Mauern und Fluesse, die an einem gemeinsamen Punkt haengen, sich zusammen bewegen und wieder
## loesen lassen.
## Aufruf: godot --headless --path . --script res://tests/test_kreuzungen.gd

const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const S := TerrainLinie.Art.STRASSE
const F := TerrainLinie.Art.FLUSS


func _laufe() -> void:
	_pruefe_ansetzen()
	_pruefe_bewegen()
	_pruefe_hoehen_an_kreuzung()
	_pruefe_aendern()
	_pruefe_viele()
	_pruefe_mauern()
	_pruefe_fluesse()
	_pruefe_bergfluesse()
	_pruefe_paket()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


## Zieht eine Linie und haengt ihre Enden an, wo es geht, so wie der Editor.
func _linie(d: TerrainDaten, w: Pinsel.Werkzeug, orte: Array, mehr := {}) -> Dictionary:
	var p := Pinsel.new()
	p.werkzeug = w
	p.radius = 1.5
	p.boden = TerrainDaten.Boden.ERDE
	for was: String in mehr:
		p.set(was, mehr[was])
	var pfad := PackedVector2Array(orte)
	var art: TerrainLinie.Art = Pinsel.LINIEN_ARTEN.get(w, TerrainLinie.Art.REIHE)
	for ende in 2:
		var a := Linien.anschluss_bei(d, pfad[-ende], art, p.typ)
		if a:
			p.anschluesse[ende] = a
			pfad[-ende] = a.ort
	p.beginne(d, pfad[0])
	p.linie(pfad)
	return p.beende()


func _strasse(d: TerrainDaten, orte: Array, mehr := {}) -> Dictionary:
	return _linie(d, Pinsel.Werkzeug.STRASSE, orte, mehr)


## Eine Hauptstrasse von links nach rechts, in deren Mitte eine zweite muendet.
func _t_kreuzung(d: TerrainDaten, mehr := {}) -> Dictionary:
	_strasse(d, [Vector2(-24, 0), Vector2(24, 0)], mehr)
	return _strasse(d, [Vector2(0.4, 20), Vector2(0.6, 1.0)], mehr)


func _verschoben(l: TerrainLinie, punkt: int, nach: Vector2) -> TerrainLinie:
	var punkte := l.punkte.duplicate()
	punkte[punkt] = nach
	return Linien.geaendert(l, punkte, {})


func _pruefe_ansetzen() -> void:
	print("Ansetzen")
	var d := TerrainDaten.neu(64)
	_strasse(d, [Vector2(-24, 0), Vector2(24, 0)])
	var haupt := d.linien[0]
	var allein := d.boden_a.duplicate()
	var strich := _strasse(d, [Vector2(0.4, 20), Vector2(0.6, 1.0)])
	var a := d.linien[0]
	var b := d.linien[1]
	_pruefe(a.punkte.size() == 3 and a.punkte[1].distance_to(Vector2(0.6, 0)) < 0.01 and b.punkte[-1] == a.punkte[1], "Mitten auf der Strasse entsteht ein gemeinsamer Punkt")
	_pruefe(a.knoten == PackedInt32Array([0, 1, 0]) and b.knoten == PackedInt32Array([0, 1]), "Beide kennen die Kreuzung %s %s" % [a.knoten, b.knoten])
	_pruefe(Linien.an_knoten(d, 1) == PackedInt32Array([0, 1]), "Dort haengen zwei Linien")
	# In der Ecke zwischen beiden, wo zwei gerade Raender einen spitzen Winkel liessen.
	_pruefe(d.boden_bei(Vector2(2.5, 2.0)) == TerrainDaten.Boden.ERDE and d.boden_bei(Vector2(4.5, 4.0)) != TerrainDaten.Boden.ERDE, "Die Ecken sind ausgerundet")
	_pruefe(d.boden_bei(Vector2(0.6, -2.5)) != TerrainDaten.Boden.ERDE, "Gegenueber bleibt der Rand gerade")
	d.schreibe(strich.vorher)
	_pruefe(d.linien.size() == 1 and d.linien[0] == haupt and d.boden_a == allein, "Rueckgaengig nimmt auch den Punkt wieder weg")
	d.schreibe(strich.nachher)
	_pruefe(d.linien.size() == 2 and d.linien[0].knoten.size() == 3, "Wiederholen")
	_strasse(d, [Vector2(-10, -20), Vector2(0.2, -0.6)])
	_pruefe(d.linien[0].punkte.size() == 3 and Linien.an_knoten(d, 1).size() == 3, "Eine dritte trifft denselben Punkt")
	_strasse(d, [Vector2(24.3, 0.2), Vector2(24, 15)])
	_pruefe(d.linien[0].punkte.size() == 3 and d.linien[0].knoten[2] == 2 and d.linien[3].knoten[0] == 2, "Auch an einem Ende laesst sich ansetzen")
	var fern := Linien.anschluss_bei(d, Vector2(-12, 5), S)
	_pruefe(fern.is_empty() and Linien.anschluss_bei(d, Vector2(-12, 0.5), F).is_empty(), "Zu weit weg oder eine andere Art: kein Anschluss")


func _pruefe_bewegen() -> void:
	print("Bewegen")
	var d := TerrainDaten.neu(64)
	_t_kreuzung(d)
	_strasse(d, [Vector2(-10, -20), Vector2(0.2, -0.6)])
	var hoehen := d.hoehen.duplicate()
	var boden := d.boden_a.duplicate()
	var linien := d.linien.duplicate()
	var e := Linien.aendere(d, 1, _verschoben(d.linien[1], 1, Vector2(5, 4)))
	_pruefe(d.linien.all(func(l: TerrainLinie) -> bool: return l.punkte[l.knoten.find(1)] == Vector2(5, 4)), "Alle drei gehen mit")
	_pruefe(d.linien[0].punkte[0] == linien[0].punkte[0] and d.linien[0].punkte[-1] == linien[0].punkte[-1] and d.linien[2].punkte[0] == linien[2].punkte[0], "Ihre anderen Punkte bleiben")
	_pruefe(d.boden_bei(Vector2(5, 4)) == TerrainDaten.Boden.ERDE and d.boden_bei(Vector2(0.6, 0)) != TerrainDaten.Boden.ERDE, "Am alten Ort waechst wieder Gras")
	d.schreibe(e.vorher)
	_pruefe(d.hoehen == hoehen and d.boden_a == boden and d.linien == linien, "Ein Rueckgaengig fuer alle")
	d.schreibe(e.nachher)
	e = Linien.aendere(d, 0, _verschoben(d.linien[0], 1, linien[0].punkte[1]))
	_pruefe(d.boden_a == boden, "Zurueckgeschoben sieht alles aus wie zuvor")
	# Eine uebermalte Strasse darf nicht wieder auftauchen.
	var weg := d.linien[2]
	for i in weg.boden_orte.size():
		var stelle := Linien._von_ort(weg.boden_orte[i], d.punkte())
		for c in 4:
			d.boden_a[stelle * 4 + c] = 0
			d.boden_b[stelle * 4 + c] = 0
	if not Linien.lebt(d, d.linien[2]):
		Linien.aendere(d, 1, _verschoben(d.linien[1], 0, Vector2(3, 20)))
		_pruefe(d.boden_bei(Vector2(-7, -14)) != TerrainDaten.Boden.ERDE, "Uebermalte Strassen kommen nicht zurueck")


func _pruefe_hoehen_an_kreuzung() -> void:
	print("Hoehe")
	for fall: Array in [["am Hang", 0.12], ["am Steilhang", 0.3]]:
		var d := TerrainDaten.neu(64)
		var n := d.punkte()
		for i in d.hoehen.size():
			d.hoehen[i] = (i % n) * 0.5 * fall[1] + (i / n) * 0.5 * fall[1] * 0.5
		_strasse(d, [Vector2(-24, 0), Vector2(24, 0)])
		var mitte := d.hoehe_bei(Vector2(0.6, 0))
		_strasse(d, [Vector2(0.6, 20), Vector2(0.6, 1.0)])
		_pruefe(absf(d.hoehe_bei(Vector2(0.6, 0)) - mitte) < 0.01, "%s: Die Hauptstrasse behaelt ihre Hoehe" % fall[0].capitalize())
		var stufe := 0.0
		for k in 60: # Auf der Fahrt von der einen auf die andere.
			var p := Vector2(0.6, k * 0.25)
			stufe = maxf(stufe, absf(d.hoehe_bei(p) - d.hoehe_bei(p + Vector2(0, 0.25))))
		_pruefe(stufe < 0.25, "  Keine Stufe beim Einbiegen (hoechstens %.2f m auf 25 cm)" % stufe)
	var d := TerrainDaten.neu(64)
	_t_kreuzung(d)
	var hub := PackedFloat32Array([0, 1.5])
	Linien.aendere(d, 1, Linien.geaendert(d.linien[1], d.linien[1].punkte, {}, hub))
	_pruefe(is_equal_approx(d.linien[0].hub_von(1), 1.5) and absf(d.hoehe_bei(Vector2(0.6, 0)) - 1.5) < 0.1, "Hebt man die Kreuzung, heben sich beide (%.2f m)" % d.hoehe_bei(Vector2(0.6, 0)))


func _pruefe_aendern() -> void:
	print("Ziehen, loesen, loeschen")
	var d := TerrainDaten.neu(64)
	_strasse(d, [Vector2(-24, 0), Vector2(24, 0)])
	var haupt := d.boden_a.duplicate()
	_strasse(d, [Vector2(0, 24), Vector2(0, 10)])
	var frei := d.linien[0]
	var neu := _verschoben(d.linien[1], 1, Vector2.ZERO)
	var anschluss := Linien.anschluss_bei(d, Vector2(0.3, 0.8), S, null, 1)
	neu.punkte[1] = anschluss.ort
	var e := Linien.aendere(d, 1, neu, -1, Linien.haenge_an(d, 1, neu, 1, anschluss))
	_pruefe(d.linien[0].knoten_von(1) == 1 and d.linien[1].knoten_von(1) == 1 and e.stelle == 1, "Ein Ende laesst sich nachtraeglich anhaengen")
	d.schreibe(e.vorher)
	_pruefe(d.linien[0] == frei, "Rueckgaengig loest beide")
	d.schreibe(e.nachher)
	Linien.aendere(d, 1, Linien.geloest(d.linien[1], 1))
	Linien.aendere(d, 1, _verschoben(d.linien[1], 1, Vector2(6, 9)))
	_pruefe(d.linien[0].punkte[1].distance_to(Vector2(0.3, 0)) < 0.01, "Geloest geht die andere nicht mehr mit")
	Linien.aendere(d, 1, null)
	_pruefe(d.linien.size() == 1 and d.boden_a == haupt, "Nach dem Loeschen bleibt die Hauptstrasse, wie sie war")
	d = TerrainDaten.neu(64)
	_t_kreuzung(d)
	Linien.aendere(d, 0, null)
	_pruefe(d.linien.size() == 1 and d.boden_bei(Vector2(0.5, 10)) == TerrainDaten.Boden.ERDE and d.boden_bei(Vector2(-10, 0)) != TerrainDaten.Boden.ERDE, "Ohne Hauptstrasse bleibt die andere allein")
	_pruefe(d.boden_bei(Vector2(3, 1.6)) != TerrainDaten.Boden.ERDE, "  und ihre Ecken sind weg")
	# Punkte einfuegen und loeschen, verbinden.
	d = TerrainDaten.neu(64)
	_t_kreuzung(d)
	var punkte := d.linien[0].punkte.duplicate()
	punkte.insert(1, Vector2(-12, 3))
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], punkte, {}))
	_pruefe(d.linien[0].knoten == PackedInt32Array([0, 0, 1, 0]), "Ein neuer Punkt davor verschiebt die Kreuzung nicht")
	_strasse(d, [Vector2(27, 0), Vector2(31, 6)])
	Linien.verbinde(d, 2, 0)
	var ganze: TerrainLinie = d.linien.filter(func(l: TerrainLinie) -> bool: return l.punkte.size() > 2)[0]
	_pruefe(d.linien.size() == 2 and ganze.knoten.count(1) == 1 and ganze.punkte[ganze.knoten.find(1)].distance_to(Vector2(0.6, 0)) < 0.01, "Verbinden mit einer dritten Strasse behaelt die Kreuzung")


func _pruefe_viele() -> void:
	print("Netz")
	var d := TerrainDaten.neu(64)
	_strasse(d, [Vector2(-20, -10), Vector2(20, -10)])
	_strasse(d, [Vector2(-20, 10), Vector2(20, 10)])
	_strasse(d, [Vector2(0, -10), Vector2(0, 10)])
	_pruefe(d.linien[2].knoten == PackedInt32Array([1, 2]), "Eine Strasse zwischen zwei anderen haengt an beiden")
	_strasse(d, [Vector2(-10, -10), Vector2(-10, 10)])
	var nummern := {}
	for l in d.linien:
		for k in l.knoten:
			nummern[k] = nummern.get(k, 0) + 1
	nummern.erase(0)
	_pruefe(nummern.size() == 4 and nummern.values().all(func(z: int) -> bool: return z == 2), "Vier Kreuzungen, je zwei Linien")
	# Eine Kreuzung auf eine andere ziehen macht eine daraus.
	var neu := _verschoben(d.linien[2], 0, Vector2(-10, -10))
	var anschluss := Linien.anschluss_bei(d, Vector2(-10, -10), S, null, 2, 1)
	_pruefe(anschluss.get("nr", -1) == 3, "Beim Ziehen zaehlen nur Linien, die nicht selbst mitgehen")
	neu.punkte[0] = anschluss.ort
	var vorher := d.linien.size()
	Linien.aendere(d, 2, neu, -1, Linien.haenge_an(d, 2, neu, 0, anschluss))
	var eine: int = d.linien.filter(func(l: TerrainLinie) -> bool: return l.punkte.has(Vector2(0, 10)) and l.punkte.size() == 2)[0].knoten[0]
	_pruefe(d.linien.size() == vorher and Linien.an_knoten(d, eine).size() >= 3, "Zwei Kreuzungen werden zu einer")


func _pruefe_mauern() -> void:
	print("Mauern")
	for name_: String in ["2b_ziegelmauer", "2_zaun", "1_hecke", "6_steg"]:
		var d := TerrainDaten.neu(64)
		var mehr := { typ = _typ(name_), abstand = 1.0 }
		_linie(d, Pinsel.Werkzeug.REIHE, [Vector2(-10, 0), Vector2(10, 0)], mehr)
		_linie(d, Pinsel.Werkzeug.REIHE, [Vector2(3.3, 12), Vector2(3.2, 0.5)], mehr)
		_linie(d, Pinsel.Werkzeug.REIHE, [Vector2(-4, -9), Vector2(3.4, -0.3)], mehr)
		var teile: PackedFloat32Array = d.objekte[0]
		var gut := d.linien.size() == 3 and Linien.an_knoten(d, 1).size() == 3 and d.linien[0].punkte.size() == 3
		var an := d.linien[0].punkte[1] if gut else Vector2.INF
		for k in [1, 2]:
			if gut:
				var o := d.linien[k].objekte
				gut = Linien._enden(o.slice(o.size() - 6))[1].distance_to(an) < 0.05
		_pruefe(gut, "%s: Drei treffen sich in einem Punkt" % name_)
		var davor := teile.duplicate()
		var e := Linien.aendere(d, 1, _verschoben(d.linien[1], 1, Vector2(1, 3)))
		_pruefe(e and d.linien.all(func(l: TerrainLinie) -> bool: return l.punkte[l.knoten.find(1)] == Vector2(1, 3)), "  und bewegen sich zusammen")
		d.schreibe(e.vorher)
		_pruefe(d.objekte[0] == davor, "  Rueckgaengig")


func _pruefe_fluesse() -> void:
	print("Fluesse")
	var FL := Pinsel.Werkzeug.FLUSS
	for fall: Array in [["Muendung", [Vector2(-6, 22), Vector2(0, 1)]], ["Teilung", [Vector2(0, 1), Vector2(16, 20)]]]:
		var d := TerrainDaten.neu(64)
		var n := d.punkte()
		for i in d.hoehen.size(): # Faellt nach rechts leicht ab.
			d.hoehen[i] = 4.0 - (i % n) * 0.5 * 0.04
		_linie(d, FL, [Vector2(-28, 0), Vector2(28, 0)], { tiefe = 1.0, stroemung = 1.5 })
		_linie(d, FL, fall[1], { tiefe = 1.0, stroemung = 1.5 })
		_pruefe(d.linien.size() == 2 and Linien.an_knoten(d, 1).size() == 2, "%s: Beide haengen zusammen" % fall[0])
		_pruefe_wasser(d, fall[1])
		var knoten := d.linien[1].knoten.find(1)
		var e := Linien.aendere(d, 1, _verschoben(d.linien[1], knoten, Vector2(4, 5)))
		_pruefe(e and d.linien.all(func(l: TerrainLinie) -> bool: return l.punkte[l.knoten.find(1)] == Vector2(4, 5)) and d.wasser_bei(Vector2(4, 5)) > TerrainDaten.KEIN_WASSER, "  Sie bewegen sich zusammen")
		var orte: Array = Array(d.linien[1].punkte)
		_pruefe_wasser(d, orte)
	# Ein Arm, der sich abteilt und weiter unten wieder dazustoesst.
	var d := TerrainDaten.neu(64)
	var n := d.punkte()
	for i in d.hoehen.size():
		d.hoehen[i] = 4.0 - (i % n) * 0.5 * 0.04
	_linie(d, FL, [Vector2(-28, 0), Vector2(28, 0)], { tiefe = 1.0, stroemung = 1.5 })
	_linie(d, FL, [Vector2(-14, 0), Vector2(-4, 12), Vector2(6, 12), Vector2(15, 0)], { tiefe = 1.0, stroemung = 1.5 })
	_pruefe(d.linien[1].knoten_von(0) == 1 and d.linien[1].knoten_von(d.linien[1].punkte.size() - 1) == 2, "Insel: Der Arm haengt an beiden Enden")
	_pruefe_wasser(d, [Vector2(-14, 0), Vector2(-4, 12), Vector2(6, 12), Vector2(15, 0)])
	var s := d.stroemung_an(d._naechster_punkt(Vector2(1, 12)))
	_pruefe(s.x > 0.2, "  Beide Arme fliessen in dieselbe Richtung (%s)" % s)


## Am Berg fallen beide ueber Stufen. Trocken fallen darf keiner, und bergauf fliesst nichts.
func _pruefe_bergfluesse() -> void:
	print("Fluesse am Berg")
	for fall: Array in [["Muendung", [Vector2(-22, 16), Vector2(-8, 10), Vector2(4, 0.5)]], ["Teilung", [Vector2(-6, 0.5), Vector2(6, 9), Vector2(20, 14)]]]:
		var d := TerrainDaten.neu(64)
		var n := d.punkte()
		for i in d.hoehen.size():
			d.hoehen[i] = 14.0 - (i % n) * 0.5 * 0.22
		var mehr := { tiefe = 1.0, stroemung = 1.5 }
		_linie(d, Pinsel.Werkzeug.FLUSS, [Vector2(-28, 0), Vector2(28, 0)], mehr)
		_linie(d, Pinsel.Werkzeug.FLUSS, fall[1], mehr)
		for runde in 2:
			var trocken := 0
			var hinauf := 0.0
			for l in d.linien:
				var davor := NAN
				for p in Pinsel.verteile(l.verlauf(), 0.5):
					var w := d.wasser_bei(p)
					trocken += int(w <= TerrainDaten.KEIN_WASSER)
					if not is_nan(davor):
						hinauf = maxf(hinauf, w - davor)
					davor = w
			_pruefe(d.linien.size() == 2 and trocken == 0 and hinauf < 0.12, "%s%s: ueberall Wasser, nirgends bergauf (trocken %d, %.2f m)" % [fall[0], ", verschoben" if runde else "", trocken, hinauf])
			if runde == 0:
				var stelle := d.linien[1].knoten.find(1)
				Linien.aendere(d, 1, _verschoben(d.linien[1], stelle, d.linien[1].punkte[stelle] + Vector2(1, 3)))


## Entlang des Laufs steht ueberall Wasser, ohne Stufe.
func _pruefe_wasser(d: TerrainDaten, orte: Array) -> void:
	var trocken := 0
	var stufe := 0.0
	var davor := NAN
	for p in Pinsel.verteile(TerrainLinie.kurve(PackedVector2Array(orte)), 0.5):
		var w := d.wasser_bei(p)
		if w <= TerrainDaten.KEIN_WASSER:
			trocken += 1
			continue
		if not is_nan(davor):
			stufe = maxf(stufe, absf(w - davor))
		davor = w
	_pruefe(trocken == 0 and stufe < 0.12, "  Durchgehend Wasser ohne Stufe (trocken %d, Stufe %.2f m)" % [trocken, stufe])


func _pruefe_paket() -> void:
	print("Reise zum Tablet und zurueck")
	var d := TerrainDaten.neu(64)
	_t_kreuzung(d)
	var zurueck := Paket._baue_karte(bytes_to_var(var_to_bytes(Paket._lies_karte(d))), Paket.alle_typen([d] as Array[TerrainDaten]))
	_pruefe(zurueck.fehler == "" and zurueck.daten.linien[0].knoten == d.linien[0].knoten and zurueck.daten.linien[1].knoten == d.linien[1].knoten, "Die Kreuzung bleibt erhalten")
