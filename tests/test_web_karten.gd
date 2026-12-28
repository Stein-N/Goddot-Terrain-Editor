extends SceneTree
## Prueft den Web-Editor mit mehreren Karten: Ein Strich ueber die Grenze muss dasselbe ergeben wie auf einer einzigen
## grossen Karte. Dazu Ausblenden, Angleichen, Rueckgaengig und was nach Godot geht.
## Aufruf: godot --headless --path . --script res://tests/test_web_karten.gd

const Grenzen := preload("res://addons/terrain_editor/terrain_grenzen.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const TROCKEN := TerrainDaten.KEIN_WASSER

var _fehler := 0
var _anzahl := 0


func _init() -> void:
	_laufe.call_deferred()


func _laufe() -> void:
	_pruefe_wie_eine()
	_pruefe_bedienung()
	_pruefe_flaeche()
	_pruefe_hang()
	_pruefe_verbinden()
	_pruefe_reihe_und_baum()
	_pruefe_angleichen()
	_pruefe_senden()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe(gut: bool, was: String) -> void:
	_anzahl += 1
	if not gut:
		_fehler += 1
	print("  %s  %s" % ["ok    " if gut else "FEHLER", was])


func _editor(karten: Array[TerrainDaten], orte: Array[Vector3]) -> Node:
	var e: Node = load("res://web/web_editor.tscn").instantiate()
	root.add_child(e)
	var liste: Array[Dictionary] = []
	for i in karten.size():
		liste.append({ name = "szene – Karte%d" % i, karte = "k%d" % i, stand = Paket.stand(karten[i]), ort = orte[i], daten = karten[i], aussehen = e._katalog.aussehen })
	e._stelle_auf(liste)
	e._godot = { verzeichnis = Paket.alle_typen(karten) }
	return e


## Zieht den Stift ueber diese Orte, so wie es der Browser meldet.
func _ziehe(e: Node, orte: Array) -> void:
	var mitte := Vector2.ZERO
	for ort: Vector2 in orte:
		mitte += ort / orte.size()
	e._ziel = Vector3(mitte.x, 0, mitte.y)
	e._neigung = 1.3
	e._abstand = 70.0
	e._stelle_kamera()
	var i := 0
	for ort: Vector2 in orte + [orte[-1]]:
		var bild: Vector2 = e._kamera.unproject_position(Vector3(ort.x, e._hoehe_bei(ort), ort.y)) / root.get_visible_rect().size
		e._nimm_zeiger("ab" if i == 0 else "auf" if i == orte.size() else "zieht", 1, "pen", bild, 0.5, 0, false, false)
		e._process(0.03)
		i += 1
	e._process(0.03)
	e._process(0.03)


func _huegelig(groesse: int, versatz: Vector2) -> TerrainDaten:
	var d := TerrainDaten.neu(groesse)
	var n := d.punkte()
	for i in d.hoehen.size():
		var p := Vector2(i % n, i / n) * TerrainDaten.ZELLE - Vector2.ONE * groesse * 0.5 + versatz
		d.hoehen[i] = sin(p.x * 0.11) * 1.4 + cos(p.y * 0.13 + p.x * 0.05) * 1.1 + 3.0
	return d


## Vier Karten im Quadrat, aus einem Stueck geschnitten.
func _vier() -> Node:
	var karten: Array[TerrainDaten] = []
	var orte: Array[Vector3] = [Vector3.ZERO, Vector3(64, 0, 0), Vector3(0, 0, 64), Vector3(64, 0, 64)]
	for ort in orte:
		karten.append(_huegelig(64, Vector2(ort.x, ort.z)))
	return _editor(karten, orte)


func _offen(e: Node) -> int:
	e._grenzen = null
	return e._hole_grenzen().offene()


func _pruefe_wie_eine() -> void:
	print("Zwei Karten gegen eine grosse")
	var quer: Array = range(9).map(func(i: int) -> Vector2: return Vector2(40.0 + i * 6.0, 4.0 + sin(i) * 3.0))
	for fall: Array in [["hoeher", {}], ["glaetten", {}], ["ebnen", {}], ["rampe", {}], ["strasse", {}], ["fluss", {}], ["see", {}], ["hang", { hang = 1 }], ["boden", { boden = 3 }], ["meer", {}]]:
		var paar: Array[TerrainDaten] = [_huegelig(128, Vector2.ZERO), _huegelig(128, Vector2(128, 0))]
		var eine: Array[TerrainDaten] = [_huegelig(256, Vector2(64, 0))]
		var zwei := _editor(paar, [Vector3.ZERO, Vector3(128, 0, 0)])
		var ganz := _editor(eine, [Vector3.ZERO])
		for e: Node in [zwei, ganz]:
			e._stelle_ein("werkzeug", fall[0])
			e._e.groesse = 7.0
			e._e.staerke = 80.0
			e._e.merge(fall[1], true)
		_ziehe(zwei, quer)
		_ziehe(ganz, quer.map(func(p: Vector2) -> Vector2: return p - Vector2(64, 0)))
		var ab := 0.0
		var nass := 0
		var boden := 0
		for k in 2:
			for z in 257:
				for x in 257:
					var i := z * 257 + x
					var j := (z + 128) * 513 + x + 256 * k
					ab = maxf(ab, absf(paar[k].hoehen[i] - eine[0].hoehen[j]))
					nass += int(_nass(paar[k], i) != _nass(eine[0], j))
					boden = maxi(boden, absi(paar[k].boden_a[i * 4 + 3] - eine[0].boden_a[j * 4 + 3]))
		var beide: bool = zwei._zurueck.size() == 1 and zwei._welten_in(zwei._zurueck[0].teile).size() == 2
		_pruefe(beide and ab < 0.02 and nass <= 4 and boden <= 2 and _offen(zwei) == 0, "%s: ein Schritt, keine Luecke, hoechstens %.3f m anders, Wasser an %d Punkten" % [fall[0], ab, nass])
		zwei.free()
		ganz.free()


func _nass(d: TerrainDaten, i: int) -> bool:
	return not d.wasser.is_empty() and d.wasser[i] > TROCKEN


func _staende(e: Node) -> Array:
	return e._welten.map(func(w: RefCounted) -> String: return Paket.stand(w.terrain.daten))


func _pruefe_bedienung() -> void:
	print("Vier Karten bedienen")
	var e := _vier()
	_pruefe(_offen(e) == 0 and e._feld().is_equal_approx(Rect2(-32, -32, 128, 128)), "Sie liegen Kante an Kante")
	var alt := _staende(e)
	e._stelle_ein("werkzeug", "hoeher")
	e._e.groesse = 8.0
	_ziehe(e, [Vector2(32, 32), Vector2(33, 33)])
	var neu := _staende(e)
	_pruefe(range(4).all(func(i: int) -> bool: return alt[i] != neu[i]) and _offen(e) == 0 and e._zurueck.size() == 1, "Ein Tupfer in der Mitte trifft alle vier")
	e._befiehl("zurueck", "")
	_pruefe(_staende(e) == alt, "Rueckgaengig nimmt ihn ueberall weg")
	e._befiehl("vor", "")
	_pruefe(_staende(e) == neu, "Wiederholen setzt ihn ueberall")
	_ziehe(e, [Vector2(70, 60), Vector2(74, 60)])
	_pruefe(e._w == e._welten[3] and e._welten_in(e._zurueck[-1].teile) == [e._welten[3]], "Die Karte unter dem Stift wird die gewaehlte, andere bleiben unberuehrt")

	print("Karten ausblenden")
	e._befiehl("karte_sichtbar", "3|0")
	_pruefe(not e._welten[3].terrain.visible and e._w != e._welten[3] and e._feld().size == Vector2(128, 128), "Eine verschwindet, gewaehlt ist jetzt eine andere")
	alt = _staende(e)
	_ziehe(e, [Vector2(30, 30), Vector2(31, 31)])
	neu = _staende(e)
	_pruefe(alt[3] == neu[3] and alt[0] != neu[0] and alt[1] != neu[1], "Ein Strich an ihrer Ecke laesst sie in Ruhe")
	e._finde_ort(e._kamera.unproject_position(Vector3(60, 3, 60)) / root.get_visible_rect().size)
	_pruefe(e._ort == Vector2.INF, "Dort trifft der Stift nichts mehr")
	for i in 3:
		e._befiehl("karte_sichtbar", "%d|0" % i)
	_pruefe(e._sichtbare().size() == 1 and e._w == e._sichtbare()[0], "Die letzte bleibt immer stehen")
	for i in 4:
		e._befiehl("karte_sichtbar", "%d|1" % i)
	_pruefe(e._sichtbare().size() == 4 and _offen(e) > 0, "Wieder eingeblendet zeigt sich die Luecke")
	e.free()

	print("Was sonst noch ueber die Grenze geht")
	e = _vier()
	e._stelle_ein("werkzeug", "strasse")
	_ziehe(e, [Vector2(10, 0), Vector2(32, 3), Vector2(55, 0)])
	var linien: Array = e._welten.map(func(w: RefCounted) -> int: return w.terrain.daten.linien.size())
	_pruefe(linien == [1, 1, 0, 0], "Jede Karte behaelt ihr Stueck der Strasse als Linie")
	e._stelle_ein("werkzeug", "linie")
	var l: TerrainLinie = e._welten[1].terrain.daten.linien[0]
	var griff: Vector2 = e._welten[1].gemeinsam(l.punkte[l.punkte.size() / 2])
	var davor: int = e._zurueck.size()
	_ziehe(e, [griff, griff, griff])
	_pruefe(e._w == e._welten[1] and e._linien.nr == 0, "Antippen waehlt die Linie samt ihrer Karte")
	_ziehe(e, [griff, griff + Vector2(0, 3)])
	_pruefe(e._zurueck.size() == davor + 1 and e._zurueck[-1].teile[0].welt == e._welten[1], "Ziehen aendert sie")
	e._befiehl("zurueck", "")
	e._stelle_ein("werkzeug", "busch")
	_ziehe(e, [Vector2(20, -10), Vector2(44, -10)])
	var zahl: Array = e._welten.map(func(w: RefCounted) -> int: return w.terrain.daten.objekte.reduce(func(s: int, o: PackedFloat32Array) -> int: return s + o.size() / TerrainDaten.SCHRITT, 0))
	_pruefe(zahl[0] > 0 and zahl[1] > 0 and zahl[2] == 0, "Eine Reihe steht auf beiden Karten (%s)" % [zahl])
	e._stelle_ein("werkzeug", "aufkleber")
	_ziehe(e, [Vector2(20, 50), Vector2(28, 50), Vector2(36, 50), Vector2(44, 50)])
	var kleber: Array = e._welten.map(func(w: RefCounted) -> bool: return w.terrain.daten.aufkleber.any(func(a: PackedFloat32Array) -> bool: return not a.is_empty()))
	_pruefe(kleber == [false, false, true, true] and e._zurueck[-1].teile.size() == 2, "Aufkleber kleben auf beiden")
	e._stelle_ein("werkzeug", "hoeher")
	e._e.form = e._katalog.formen.keys()[0]
	e._e.stempelt = true
	e._e.groesse = 20.0
	_ziehe(e, [Vector2(32, 32)])
	_pruefe(e._zurueck[-1].teile.size() == 4 and _offen(e) == 0, "Ein Stempel ebenso")
	e.free()


func _pruefe_flaeche() -> void:
	print("Flaechen")
	var e := _vier()
	var alt := _staende(e)
	e._stelle_ein("werkzeug", "ebnen")
	e._e.flaeche = true
	e._e.eckig = true
	e._e.staerke = 100.0
	e._e.hoehe_fest = true
	e._e.feste_hoehe = 5.0
	_ziehe(e, [Vector2(20, 22), Vector2(30, 30), Vector2(44, 42)])
	var hoehen: Array = [Vector2(28, 28), Vector2(36, 28), Vector2(28, 36), Vector2(36, 36), Vector2(32, 32)].map(func(p: Vector2) -> float: return e._hoehe_bei(p))
	_pruefe(hoehen.all(func(h: float) -> bool: return is_equal_approx(h, 5.0)) and _offen(e) == 0 and e._zurueck.size() == 1 and e._zurueck[0].teile.size() == 4, "Eine Flaeche ueber vier Karten ist ueberall gleich hoch %s" % [hoehen])
	e._befiehl("zurueck", "")
	_pruefe(_staende(e) == alt, "Rueckgaengig")
	e._stelle_ein("werkzeug", "boden")
	e._e.boden = 2
	e._e.gleichseitig = true
	_ziehe(e, [Vector2(-20, -10), Vector2(-15, -8), Vector2(-8, -6)])
	var d: TerrainDaten = e._welten[0].terrain.daten
	_pruefe(d.boden_bei(Vector2(-10, 0)) == 2 and d.boden_bei(Vector2(-10, 4)) != 2, "Mit gleich langen Seiten wird es ein Quadrat")
	var davor: int = e._zurueck.size()
	e._e.gleichseitig = false
	_ziehe(e, [Vector2(10, 10)])
	_pruefe(e._zurueck.size() == davor and e._maler < 0, "Nur angetippt geschieht nichts")
	e.free()


func _pruefe_hang() -> void:
	print("Hangtextur")
	var karten: Array[TerrainDaten] = [TerrainDaten.neu(64), TerrainDaten.neu(64)]
	for d in karten:
		var p: RefCounted = load("res://addons/terrain_editor/terrain_pinsel.gd").new()
		p.werkzeug = p.Werkzeug.PLATEAU
		p.radius = 8.0
		p.stufe = 5.0
		p.beginne(d, Vector2.ZERO)
		p.tupfe(Vector2.ZERO)
		p.beende()
	var e := _editor(karten, [Vector3.ZERO, Vector3(64, 0, 0)])
	e._stelle_ein("werkzeug", "hangtextur")
	_pruefe(e._haenge.liste.size() == 1 and e._hang_nr == -1, "Beim Waehlen des Werkzeugs sind die Abhaenge bekannt")
	_ziehe(e, [Vector2(64, 8.2)])
	_pruefe(e._w == e._welten[1] and e._hang_nr == 0 and e._maler < 0, "Antippen waehlt den Abhang samt seiner Karte")
	e._befiehl("hangtextur", "2")
	_pruefe(karten[1].hangart_bei(Vector2(0, 8.2)) == 2 and karten[1].hangart_bei(Vector2(-8.2, 0)) == 2 and karten[0].hang_art.is_empty(), "Er bekommt ganz die neue Textur, der andere nicht")
	e._befiehl("zurueck", "")
	_pruefe(karten[1].hangart_bei(Vector2(0, 8.2)) == -1 and e._hang_nr == 0 and e._haenge.liste[0].art == -1, "Rueckgaengig, gewaehlt bleibt er")
	e._stelle_ein("werkzeug", "hoeher")
	_pruefe(e._hang_nr == -1, "Mit einem anderen Werkzeug ist keiner mehr gewaehlt")
	e.free()


func _pruefe_verbinden() -> void:
	print("Linien verbinden")
	var e := _editor([TerrainDaten.neu(64)] as Array[TerrainDaten], [Vector3.ZERO] as Array[Vector3])
	var d: TerrainDaten = e._terrain.daten
	e._stelle_ein("werkzeug", "strasse")
	e._e.gerade = true
	_ziehe(e, [Vector2(-20, 0), Vector2(-12, 0), Vector2(-4, 0)])
	_ziehe(e, [Vector2(4, 2), Vector2(12, 2), Vector2(20, 2)])
	e._stelle_ein("werkzeug", "linie")
	_ziehe(e, [Vector2(-12, 0)])
	e._befiehl("verbinden", "1")
	var bereit: bool = d.linien.size() == 2 and e._linien.verbindet
	_ziehe(e, [Vector2(12, 2)])
	_pruefe(bereit and d.linien.size() == 1 and not e._linien.verbindet and d.boden_bei(Vector2(0, 1)) == 1, "Antippen der zweiten macht daraus eine")
	e._befiehl("zurueck", "")
	_pruefe(d.linien.size() == 2, "Rueckgaengig")
	e.free()


func _pruefe_reihe_und_baum() -> void:
	print("Reihen aendern, Baeume und Gras")
	var e := _editor([TerrainDaten.neu(64), TerrainDaten.neu(64)] as Array[TerrainDaten], [Vector3.ZERO, Vector3(64, 0, 0)] as Array[Vector3])
	var d: TerrainDaten = e._terrain.daten
	var nr := func(datei: String) -> int: return e._katalog.objekte.find_custom(func(t: TerrainObjektTyp) -> bool: return t.resource_path.get_file() == datei)
	e._stelle_ein("werkzeug", "mauer")
	e._e.typ = nr.call("2b_ziegelmauer.tres")
	e._e.gerade = true
	_ziehe(e, [Vector2(-20, 0), Vector2(-10, 0), Vector2(0, 0)])
	e._stelle_ein("werkzeug", "linie")
	_ziehe(e, [Vector2(-10, 0)])
	_ziehe(e, [Vector2(-10, 0), Vector2(-10, 3), Vector2(-10, 6)])
	_pruefe(d.linien.size() == 1 and d.linien[0].punkte.size() == 3 and e._linien.punkt == 1, "Eine Mauer laesst sich an einem neuen Punkt verbiegen")
	e._stelle_linie_ein('{"ecke":1}')
	_pruefe(d.linien[0].ecken == PackedByteArray([0, 1, 0]), "Der Punkt wird zur Ecke")
	e._stelle_linie_ein('{"typ":%d}' % nr.call("2c_stadtmauer.tres"))
	_pruefe(d.linien[0].typ.name == "Stadtmauer" and d.objekte[0].is_empty(), "Und die Mauer zur Stadtmauer")
	e._befiehl("linie_weg", "")
	_pruefe(d.objekte.all(func(l: PackedFloat32Array) -> bool: return l.is_empty()), "Loeschen")
	e._stelle_ein("werkzeug", "gras")
	e._e.gras_modell = 2
	e._e.modell_hoehe = 1.1
	_ziehe(e, [Vector2(-15, 15), Vector2(-14, 15), Vector2(-13, 15)])
	_pruefe(d.gras_typ_an(d._naechster_punkt(Vector2(-14, 15))) == e._katalog.gras[2] and absf(d.grashoehe_bei(Vector2(-14, 15)) - 1.1) < 0.02, "Ein Grasmodell malen")
	e._e.gras_modell = -1
	e._stelle_ein("werkzeug", "strasse")
	e._e.strasse_ungenau = 60.0
	_ziehe(e, [Vector2(-24, -14), Vector2(0, -14), Vector2(24, -14)])
	var strasse: TerrainLinie = d.linien[-1] if d.linien else null
	_pruefe(strasse != null and strasse.art == TerrainLinie.Art.STRASSE and is_equal_approx(strasse.einstellungen[&"ungenau"], 0.6), "Eine ungenaue Strasse")
	e._stelle_ein("werkzeug", "linie")
	_ziehe(e, [Vector2(4, -14)])
	d.linien[-1].einstellungen.erase(&"ungenau") # Wie eine Strasse von frueher.
	e._stelle_linie_ein('{"ungenau":0.25,"ungenau_form":9}')
	_pruefe(is_equal_approx(d.linien[-1].einstellungen[&"ungenau"], 0.25) and d.linien[-1].einstellungen[&"ungenau_form"] == 9, "Der Rand laesst sich nachtraeglich einstellen, auch bei alten Strassen")
	e._befiehl("linie_weg", "")
	# Eine Kreuzung: ansetzen, zusammen verschieben, loesen.
	e._stelle_ein("werkzeug", "strasse")
	e._e.gerade = true
	var zuvor := d.linien.size()
	_ziehe(e, [Vector2(-24, -14), Vector2(24, -14)])
	_ziehe(e, [Vector2(5, 10), Vector2(5, -4), Vector2(5, -13.4)])
	var haupt: TerrainLinie = d.linien[zuvor]
	_pruefe(d.linien.size() == zuvor + 2 and haupt.punkte.size() == 3 and haupt.knoten_von(1) > 0 and d.linien[zuvor + 1].punkte[-1].distance_to(haupt.punkte[1]) < 0.02, "Eine Strasse setzt mitten an einer anderen an")
	e._stelle_ein("werkzeug", "linie")
	_ziehe(e, [Vector2(5, 3)])
	_ziehe(e, [Vector2(5, -14), Vector2(8, -10), Vector2(10, -8)])
	_pruefe(e._linien.am_punkt() == 2 and d.linien[zuvor].punkte[1].distance_to(Vector2(10, -8)) < 0.5 and d.linien[zuvor + 1].punkte[-1] == d.linien[zuvor].punkte[1], "Beide gehen zusammen mit %s" % d.linien[zuvor].punkte)
	e._befiehl("loesen", "")
	var stand: PackedVector2Array = d.linien[zuvor].punkte
	_ziehe(e, [Vector2(10, -8), Vector2(12, 0), Vector2(14, 4)])
	_pruefe(d.linien[zuvor].punkte == stand and d.linien[zuvor + 1].punkte[-1].distance_to(stand[1]) > 5.0, "Geloest bewegt sich nur noch eine")
	_ziehe(e, [Vector2(14, 4), Vector2(18, -8), Vector2(20, -13)])
	_pruefe(e._linien.am_punkt() == 2, "Und haengt sich wieder an")
	e._befiehl("linie_weg", "")
	e._stelle_ein("werkzeug", "linie")
	_ziehe(e, [Vector2(-18, -13.2)])
	e._befiehl("linie_weg", "")
	e._stelle_ein("werkzeug", "baum")
	e._e.typ = nr.call("3_laubbaum.tres")
	e._e.baum_wuerfelt = false
	e._e.baum_groesse = 150.0
	_ziehe(e, [Vector2(5, 5), Vector2(8, 8), Vector2(12, 9)])
	var stelle: int = d.typen.find(e._katalog.objekte[e._e.typ])
	var l := d.objekte[stelle] if stelle >= 0 else PackedFloat32Array()
	_pruefe(l.size() == 6 and Vector2(l[0], l[1]).distance_to(Vector2(12, 9)) < 0.1 and is_equal_approx(l[3], 1.5), "Genau ein Baum, dort wo losgelassen wurde")
	_ziehe(e, [Vector2(50, 5)])
	_pruefe(d.objekte[stelle].size() == 6 and e._welten[1].terrain.daten.objekte.size() == 1, "Auf der Karte daneben ebenso")
	e._waehle_welt(e._welten[0])
	e._e.umkehren = true
	_ziehe(e, [Vector2(12.5, 9)])
	_pruefe(d.objekte[stelle].is_empty(), "Umkehren entfernt ihn")
	e._e.umkehren = false
	e._stelle_ein("werkzeug", "gras")
	e._e.groesse = 6.0
	e._e.gras_hoehe = 0.2
	_ziehe(e, [Vector2(-15, -15)])
	_pruefe(is_equal_approx(d.grashoehe_bei(Vector2(-15, -15)), 0.2), "Kurzes Gras")
	e.free()


func _pruefe_angleichen() -> void:
	print("Grenzen angleichen")
	var karten: Array[TerrainDaten] = [TerrainDaten.neu(64), TerrainDaten.neu(64), TerrainDaten.neu(64)]
	karten[1].hoehen.fill(2.0)
	karten[2].hoehen.fill(1.0)
	var e := _editor(karten, [Vector3.ZERO, Vector3(64, 0, 0), Vector3(128, 0, 0)])
	var alt := _staende(e)
	e._schalte_karte(e._welten[2], false)
	e._stelle_ein("grenzen", "0")
	_pruefe(e._zurueck.is_empty() and _offen(e) > 0, "Ausgeschaltet bleibt alles, wie es ist")
	e._stelle_ein("grenzen", "1")
	_pruefe(_offen(e) == 0 and e._zurueck.size() == 1 and _staende(e)[2] == alt[2], "Einschalten gleicht die sichtbaren an")
	e._stelle_ein("grenzen", "1")
	_pruefe(e._zurueck.size() == 1, "Dieselbe Einstellung noch einmal tut nichts")
	e._stelle_ein("werkzeug", "hoeher")
	e._e.groesse = 6.0
	# Weit genug weg, dass der Pinsel selbst nur eine Karte erreicht, der Fluss aber die Grenze.
	_ziehe(e, [Vector2(30, 0), Vector2(30, 1)])
	_pruefe(_offen(e) == 0 and e._zurueck.size() == 2, "Ein Strich am Rand zieht die Nachbarkarte im selben Schritt nach")
	e._befiehl("zurueck", "")
	e._befiehl("zurueck", "")
	_pruefe(_staende(e) == alt, "Rueckgaengig nimmt auch das Angleichen zurueck")
	e._befiehl("vor", "")
	var mitte := _staende(e)
	e._schalte_karte(e._welten[2], true)
	var danach := _staende(e)
	_pruefe(_offen(e) == 0 and danach.slice(0, 2) == mitte.slice(0, 2) and danach[2] != mitte[2], "Wieder eingeblendet richtet sich eine Karte nach den anderen")
	_pruefe(e._gleiche_an() == 0, "Danach gibt es nichts mehr anzugleichen")
	e.free()


func _pruefe_senden() -> void:
	print("Zurueck nach Godot")
	var e := _vier()
	e._stelle_ein("werkzeug", "hoeher")
	_ziehe(e, [Vector2(32, 0), Vector2(33, 0)])
	var a := Paket.lies_antwort(e._antwort(), e._godot.verzeichnis)
	_pruefe(a.fehler == "" and a.karten.map(func(k: Dictionary) -> String: return k.karte) == ["k0", "k1"], "Nur geaenderte Karten gehen zurueck")
	for w: RefCounted in e._welten:
		w.gesendet_bei = w.striche
	_ziehe(e, [Vector2(64, 0), Vector2(65, 0)])
	e._befiehl("gesendet", JSON.stringify({ k0 = "neu0", k1 = "neu1" }))
	_pruefe(e._ungesendet and not e._welten[0].ungesendet and e._welten[1].ungesendet and e._welten[0].stand == "neu0", "Was waehrend des Sendens dazukam, gilt weiter als offen")
	# Neu geladen: Karte 1 geht weiter, wo sie war, Karte 2 hat sich in Godot geaendert.
	e._welten[2].ungesendet = true
	e._schreibe(e.UNGESENDET, e._antwort())
	var welten: Array[Dictionary] = []
	for w: RefCounted in e._welten:
		welten.append({ terrain = w.terrain, name = w.name, karte = w.karte, ort = w.ort })
	var stand: String = e._welten[1].stand
	var bytes := Paket.packe(welten)
	var p := Paket.entpacke(bytes)
	var neu: Node = load("res://web/web_editor.tscn").instantiate()
	root.add_child(neu)
	# Das Paket nennt den Stand von jetzt, gesendet wurde er noch nicht.
	e._welten[1].stand = p.karten[1].stand
	e._welten[2].stand = "inzwischen veraltet"
	e._schreibe(e.UNGESENDET, e._antwort())
	var karten: Array[Dictionary] = neu._nimm_paket(bytes)
	_pruefe(stand == "neu1" and karten.size() == 4 and karten[1].get("ungesendet", false) and neu._alte_fassung.size() == 1 and neu._alte_fassung[0].karte == "k2", "Beim Neuladen geht nur weiter, was in Godot noch gleich ist")
	neu._stelle_auf(karten)
	_pruefe(neu._ungesendet and neu._welten.size() == 4, "Alle vier stehen wieder da")
	for w: RefCounted in neu._welten:
		w.gesendet_bei = w.striche
	neu._befiehl("gesendet", JSON.stringify({ k1 = "x" }))
	_pruefe(FileAccess.get_file_as_bytes(neu.UNGESENDET).is_empty(), "Nach dem Senden fragt nichts mehr nach der alten Fassung")
	neu._nimm_alte_fassung()
	_pruefe(neu._welten[2].ungesendet and neu._welten[2].ersetzt == false and neu._welten[2].stand == e._welten[2].stand, "Die eigene Fassung laesst sich zurueckholen")
	neu._schreibe(neu.UNGESENDET, PackedByteArray())
	neu._stelle_auf([karten[0]] as Array[Dictionary])
	_pruefe(neu._welten.size() == 1 and neu._zurueck.is_empty(), "Aus vier Karten wird wieder eine")
	neu.free()
	e.free()
