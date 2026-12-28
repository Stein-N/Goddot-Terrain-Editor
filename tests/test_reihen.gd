extends "res://tests/test_terrain.gd"
## Prueft Mauern, Hecken, Stege und Bruecken als Linien: aendern, verbinden, loeschen, aus alten Karten erkennen. Dazu
## einzeln gesetzte Baeume und das einstellbare Gras.
## Aufruf: godot --headless --path . --script res://tests/test_reihen.gd

const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")
const Grenzen := preload("res://addons/terrain_editor/terrain_grenzen.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const S := TerrainDaten.SCHRITT


func _laufe() -> void:
	_pruefe_merken()
	_pruefe_aendern()
	_pruefe_verbinden()
	_pruefe_erkennen()
	_pruefe_neben_fluessen()
	_pruefe_baeume()
	_pruefe_gras()
	_pruefe_gras_ueber_grenzen()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _mauer(d: TerrainDaten, orte: Array, name_ := "2b_ziegelmauer", abstand := 1.0) -> Dictionary:
	var p := _reihe(_typ(name_), abstand)
	p.beginne(d, orte[0])
	p.linie(PackedVector2Array(orte))
	return p.beende()


func _lang(_t: TerrainObjektTyp) -> float:
	return 1.0


func _zahl(d: TerrainDaten) -> int:
	return d.objekte.reduce(func(s: int, l: PackedFloat32Array) -> int: return s + l.size() / S, 0)


## Groesster Abstand zwischen dem Ende eines Teils und dem Anfang des naechsten.
func _luecke(teile: PackedFloat32Array) -> float:
	var aus := 0.0
	for i in range(S, teile.size(), S):
		aus = maxf(aus, Linien._enden(teile.slice(i - S, i))[1].distance_to(Linien._enden(teile.slice(i, i + S))[0]))
	return aus


func _pruefe_merken() -> void:
	print("Reihen werden Linien")
	for name_: String in ["1_hecke", "2_zaun", "2b_ziegelmauer", "6_steg", "6a_holzbruecke"]:
		var d := TerrainDaten.neu(64)
		var strich := _mauer(d, [Vector2(-10, 0), Vector2(10, 0)], name_, 2.0 if name_ in ["1_hecke", "2_zaun"] else 1.0)
		var l := d.linien[0] if d.linien else null
		_pruefe(l and l.art == TerrainLinie.Art.REIHE and l.typ == _typ(name_) and l.punkte.size() == 2 and l.objekte == d.objekte[0] and Linien.lebt(d, l), "%s" % _typ(name_).name)
		d.schreibe(strich.vorher)
		_pruefe(d.linien.is_empty() and _zahl(d) == 0, "  Rueckgaengig")
	var d := TerrainDaten.neu(64)
	_mauer(d, [Vector2(3, 3)])
	_pruefe(d.linien.size() == 1 and d.linien[0].punkte.size() == 2 and is_equal_approx(d.linien[0].punkte[0].distance_to(d.linien[0].punkte[1]), 1.0), "Ein einzelnes Teil hat zwei Enden zum Anfassen")
	_ziehe(_reihe(_typ("5_busch"), 1.3), d, Vector2(-10, 10), Vector2(10, 10))
	_pruefe(d.linien.size() == 1, "Einzelne Buesche bilden keine Linie")


func _pruefe_aendern() -> void:
	print("Aendern")
	var d := TerrainDaten.neu(64)
	_mauer(d, [Vector2(-10, 0), Vector2(10, 0)])
	var vorher := d.objekte[0].duplicate()
	var e := Linien.aendere(d, 0, Linien.geaendert(d.linien[0], PackedVector2Array([Vector2(-10, 0), Vector2(0, 8), Vector2(10, 0)]), {}))
	var teile := d.linien[0].objekte
	var oben := 0.0
	for i in range(0, teile.size(), S):
		oben = maxf(oben, teile[i + 1])
	_pruefe(oben > 7.3 and teile == d.objekte[0] and _luecke(teile) < 0.05 and teile.size() > vorher.size(), "Ein neuer Punkt zieht die Mauer mit, ohne Luecke (%.3f m)" % _luecke(teile))
	_pruefe(teile[3] == vorher[3] and teile[5] == vorher[5], "Die Teile behalten ihr Modell")
	d.schreibe(e.vorher)
	_pruefe(d.objekte[0] == vorher and d.linien[0].punkte.size() == 2, "Rueckgaengig")
	d.schreibe(e.nachher)
	_pruefe(d.objekte[0] == teile, "Wiederholen")
	var rund := d.linien[0].verlauf()
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], d.linien[0].punkte, { &"ecken": PackedByteArray([0, 1, 0]) }))
	var eckig := d.linien[0].verlauf()
	_pruefe(rund.size() > 10 and eckig == PackedVector2Array([Vector2(-10, 0), Vector2(0, 8), Vector2(10, 0)]), "Mit einer Ecke laufen beide Seiten gerade")
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], PackedVector2Array([Vector2(-10, 0), Vector2(-5, 4), Vector2(0, 8), Vector2(10, 0)]), {}))
	_pruefe(d.linien[0].ecken == PackedByteArray([0, 0, 1, 0]), "Kommt ein Punkt dazu, bleibt die Ecke an ihrer Stelle")
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], d.linien[0].punkte, { &"typ": _typ("2c_stadtmauer"), &"abstand": 1.0 }))
	_pruefe(d.linien[0].typ == _typ("2c_stadtmauer") and d.objekte[d.typen.find(_typ("2b_ziegelmauer"))].is_empty() and d.objekte[d.typen.find(_typ("2c_stadtmauer"))].size() > 100, "Gegen eine andere Mauer tauschen")
	_mauer(d, [Vector2(-10, -20), Vector2(10, -20)], "2c_stadtmauer")
	var andere := d.linien[1].objekte.duplicate()
	Linien.aendere(d, 0, null)
	_pruefe(d.linien.size() == 1 and d.objekte[d.typen.find(_typ("2c_stadtmauer"))] == andere, "Loeschen nimmt nur ihre eigenen Teile")


func _pruefe_verbinden() -> void:
	print("Verbinden")
	var d := TerrainDaten.neu(64)
	_mauer(d, [Vector2(-10, 0), Vector2(0, 0)])
	_mauer(d, [Vector2(0.3, 10), Vector2(0.3, 0.4)])
	var e := Linien.verbinde(d, 0, 1)
	var l := d.linien[0]
	_pruefe(d.linien.size() == 1 and l.punkte.size() == 3 and l.ecken.count(1) == 1 and l.ecken[1] == 1 and _luecke(l.objekte) < 0.05, "Zwei Mauern im Winkel bilden eine Ecke %s" % [l.punkte])
	d.schreibe(e.vorher)
	_pruefe(d.linien.size() == 2, "Rueckgaengig")
	d = TerrainDaten.neu(64)
	_mauer(d, [Vector2(-12, 0), Vector2(-3, 0)], "6a_holzbruecke")
	_mauer(d, [Vector2(12, 0), Vector2(3, 0)], "6b_steinbruecke")
	Linien.verbinde(d, 0, 1)
	l = d.linien[0]
	_pruefe(d.linien.size() == 1 and l.typ == _typ("6a_holzbruecke") and _luecke(l.objekte) < 0.05 and absf(l.objekte.size() / S - 24) <= 1 and d.objekte[d.typen.find(_typ("6b_steinbruecke"))].is_empty(), "Zwei Bruecken mit Luecke werden eine, aus dem Modell der ersten (%d Teile)" % (l.objekte.size() / S))
	_mauer(d, [Vector2(-12, 10), Vector2(12, 10)])
	_pruefe(Linien.verbinde(d, 0, 1).is_empty() and d.linien.size() == 2, "Bruecke und Mauer passen nicht zusammen")


func _pruefe_erkennen() -> void:
	print("Reihen ohne Linie erkennen")
	var d := TerrainDaten.neu(64)
	_mauer(d, [Vector2(-20, 0), Vector2(20, 0)])
	_mauer(d, [Vector2(-10, 10), Vector2(10, 10)], "1_hecke", 2.0)
	d.linien = [] as Array[TerrainLinie]
	Linien.ordne_reihen(d, _lang)
	_pruefe(d.linien.size() == 2 and d.linien[0].objekte == d.objekte[0] and d.linien[0].punkte.size() == 2, "Karten aus frueheren Versionen: Aus den Teilen entstehen wieder Linien")
	var dieselben := d.linien.duplicate()
	Linien.ordne_reihen(d, _lang)
	_pruefe(d.linien == dieselben, "Noch einmal geordnet aendert sich nichts")
	_male(_pinsel(W.RADIERER, 3.0), d, [Vector2(0, 0)])
	Linien.ordne_reihen(d, _lang)
	var mauern := d.linien.filter(func(l: TerrainLinie) -> bool: return l.typ == _typ("2b_ziegelmauer"))
	_pruefe(mauern.size() == 2 and mauern.all(func(l: TerrainLinie) -> bool: return _luecke(l.objekte) < 0.05) and d.linien[0].typ == _typ("1_hecke"), "Mitten durchradiert werden aus einer Mauer zwei")
	for l: TerrainLinie in mauern:
		Linien.aendere(d, d.linien.find(l), null)
	_pruefe(d.objekte[0].is_empty() and d.linien.size() == 1, "Beide lassen sich loeschen, nichts bleibt stehen")
	var karte: TerrainDaten = load("res://beispiel/schau_karte.res").duplicate()
	var teile := _zahl(karte)
	Linien.ordne_reihen(karte, _lang)
	var reihen := karte.linien.filter(func(l: TerrainLinie) -> bool: return l.art == TerrainLinie.Art.REIHE)
	_pruefe(reihen.size() > 3 and _zahl(karte) == teile, "Schau-Karte: %d Reihen erkannt, kein Teil geht verloren" % reihen.size())
	# Zum Tablet und zurueck.
	var werte := Paket._lies_karte(d)
	var zurueck := Paket._baue_karte(bytes_to_var(var_to_bytes(werte)), Paket.alle_typen([d] as Array[TerrainDaten]))
	_pruefe(zurueck.fehler == "" and zurueck.daten.linien.size() == 1 and zurueck.daten.linien[0].typ == _typ("1_hecke") and zurueck.daten.linien[0].objekte == d.linien[0].objekte, "Auch auf dem Weg zum Tablet bleibt die Linie")


func _pruefe_neben_fluessen() -> void:
	print("Zusammen mit Fluessen")
	var d := TerrainDaten.neu(64)
	var fluss := _pinsel(W.FLUSS, 2.5)
	_ziehe(fluss, d, Vector2(-25, 0), Vector2(25, 0))
	_mauer(d, [Vector2(0, -8), Vector2(0, 8)], "6a_holzbruecke")
	var bruecke := d.objekte[0].duplicate()
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], PackedVector2Array([Vector2(-25, 0), Vector2(0, 4), Vector2(25, 0)]), {}))
	_pruefe(d.linien.size() == 2 and d.objekte[0] == bruecke and Linien.lebt(d, d.linien[1]), "Der Fluss laesst sich verschieben, die Bruecke darueber bleibt")
	_male(_pinsel(W.UFER, 6.0), d, [Vector2(3, 2)])
	_pruefe(d.linien.size() == 2 and d.linien[1].objekte == bruecke, "Auch beim Ufer glaetten")


func _pruefe_baeume() -> void:
	print("Baeume von Hand")
	var d := TerrainDaten.neu(64)
	var p := _pinsel(W.BAUM, 0.5)
	p.typ = _typ("3_laubbaum")
	p.setz_drehung = 1.25
	p.setz_skala = 1.7
	p.setz_modell = 3
	var strich := _male(p, d, [Vector2(4.13, -2.71)])
	var l := d.objekte[0]
	_pruefe(l.size() == S and Vector2(l[0], l[1]).is_equal_approx(Vector2(4.13, -2.71)) and is_equal_approx(l[2], 1.25) and is_equal_approx(l[3], 1.7) and l[5] == 3.0, "Ein Baum steht genau dort, so gross und so gedreht wie eingestellt")
	_male(p, d, [Vector2(5.0, -2.7)])
	_pruefe(d.objekte[0].size() == 2 * S, "Zwei duerfen dicht beieinander stehen")
	_pruefe(Pinsel.naechster_baum(d, Vector2(5.2, -2.7)) == Vector2i(0, S) and Pinsel.naechster_baum(d, Vector2(20, 0)) == Vector2i(-1, -1), "Der naechste wird gefunden")
	p.umkehren = true
	_male(p, d, [Vector2(5.4, -2.7)])
	_pruefe(d.objekte[0] == l, "Umschalt nimmt nur diesen einen weg")
	_ziehe(_reihe(_typ("8_steine"), 3.0), d, Vector2(-10, 10), Vector2(-10, 10))
	_male(p, d, [Vector2(-10, 10)])
	_pruefe(d.objekte[1].size() == S, "Steine zaehlen nicht als Baeume")
	d.schreibe(strich.vorher)
	_pruefe(d.objekte.is_empty(), "Rueckgaengig")


func _pruefe_gras() -> void:
	print("Gras")
	var d := TerrainDaten.neu(64)
	var p := _pinsel(W.GRAS, 5.0)
	_male(p, d, [Vector2(-15, 0)])
	_pruefe(d.gras_form.is_empty() and d.gras_bei(Vector2(-15, 0)) and is_equal_approx(d.grashoehe_bei(Vector2(-15, 0)), 0.75), "Mit den ueblichen Werten kostet es keinen Speicher")
	p.gras_bueschel = 12.0
	p.gras_halme = 17.0
	p.gras_hoehe = 0.2
	p.gras_breite = 3.0
	var strich := _male(p, d, [Vector2(15, 0)])
	var i := d._naechster_punkt(Vector2(15, 0))
	_pruefe(d.gras_werte(i).is_equal_approx(Vector4(12, 0.2, 3, 17)) and is_equal_approx(d.grashoehe_bei(Vector2(-15, 0)), 0.75) and d.grashoehe_bei(Vector2.ZERO) == 0.0, "Kurzer Rasen neben hohem Gras %s" % d.gras_werte(i))
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	_pruefe(t.ist_hohes_gras(Vector3(-15, 0, 0)) and not t.ist_hohes_gras(Vector3(15, 0, 0)) and is_equal_approx(t.grashoehe_bei(Vector3(15, 0, 0)), 0.2), "Im Spiel gilt nur das hohe als hohes Gras")
	var flaeche := PI * 25.0
	var zahl := { true: 0, false: 0 }
	var halme := { true: 0.0, false: 0.0 }
	var hoch := { true: 0.0, false: 0.0 }
	var breit := { true: 0.0, false: 0.0 }
	for g in t._gras:
		if g.multimesh == null:
			continue
		var b := g.multimesh.buffer
		for k in range(0, b.size(), 16):
			var kurz := b[k + 3] > 0.0
			halme[kurz] += b[k + 13]
			zahl[kurz] += int(b[k + 13] == 7.0 if not kurz else b[k + 13] == 3.0) # 17 Halme sind zwei volle Modelle und drei einzelne.
			hoch[kurz] = maxf(hoch[kurz], b[k + 5] * 0.75)
			breit[kurz] = b[k + 12] * 11.0
	_pruefe(absf(zahl[false] / flaeche - 4.0) < 0.4 and absf(zahl[true] / flaeche - 12.0) < 1.0, "%.1f und %.1f Bueschel je Quadratmeter" % [zahl[false] / flaeche, zahl[true] / flaeche])
	_pruefe(is_equal_approx(halme[false] / zahl[false], 7.0) and is_equal_approx(halme[true] / zahl[true], 17.0), "Dichte: %d und %d Halme je Bueschel" % [halme[false] / zahl[false], halme[true] / zahl[true]])
	_pruefe(hoch[true] < 0.25 and hoch[false] > 0.8 and absf(breit[true] - 3.0) < 0.1 and absf(breit[false] - 11.0) < 0.1, "Hoehe und Breite kommen an jedem Bueschel an")
	t.free()
	d.schreibe(strich.vorher)
	_pruefe(not d.gras_bei(Vector2(15, 0)) and is_equal_approx(d.grashoehe_bei(Vector2(-15, 0)), 0.75), "Rueckgaengig")
	d.schreibe(strich.nachher)
	_pruefe(d.gras_werte(i).is_equal_approx(Vector4(12, 0.2, 3, 17)), "Wiederholen")
	p.gras_bueschel = 4.0
	p.gras_halme = 7.0
	p.gras_hoehe = 0.75
	p.gras_breite = 11.0
	_male(p, d, [Vector2(15, 0)])
	_pruefe(d.gras_werte(i).is_equal_approx(Vector4(4, 0.75, 11, 7)), "Darueberzumalen aendert vorhandenes")
	p.gras_hoehe = 1.5
	_male(p, d, [Vector2(15, 0)])
	var weg := _pinsel(W.STRASSE, 1.5)
	weg.boden = B.PFLASTER
	_ziehe(weg, d, Vector2(5, 12), Vector2(25, 12))
	var e := Linien.aendere(d, 0, null)
	d.schreibe(e.vorher)
	_pruefe(is_equal_approx(d.grashoehe_bei(Vector2(15, 0)), 1.5), "Rueckgaengig an einer Strasse daneben laesst es stehen")
	d.schreibe(d.in_groesse(128))
	_pruefe(d.ist_gueltig() and is_equal_approx(d.grashoehe_bei(Vector2(15, 0)), 1.5) and is_equal_approx(d.gras_werte(0).y, 0.75), "Kartengroesse aendern behaelt es")


func _pruefe_gras_ueber_grenzen() -> void:
	print("Gras an Kartengrenzen")
	# Karten, die gemalt wurden, bevor es die Halmzahl gab.
	var alt := TerrainDaten.neu(64)
	alt.stelle_grasform_bereit()
	for i in range(3, alt.gras_form.size(), 4):
		alt.gras_form[i] = 0
	var t := TerrainWelt.new()
	t.daten = alt
	root.add_child(t)
	_pruefe(alt.gras_form == TerrainDaten._uebliche_grasform(alt.hoehen.size()), "Fehlt die Halmzahl, sind es wie bisher sieben")
	t.free()
	var a := TerrainDaten.neu(64)
	var b := TerrainDaten.neu(64)
	var p := _pinsel(W.GRAS, 6.0)
	p.gras_hoehe = 0.3
	_male(p, a, [Vector2(30, 0)])
	var g := Grenzen.new([a, b] as Array[TerrainDaten], [Vector3.ZERO, Vector3(64, 0, 0)] as Array[Vector3])
	g.gleiche_an(8.0, PackedInt32Array([0]))
	_pruefe(is_equal_approx(b.grashoehe_bei(Vector2(-32, 0)), 0.3) and g.offene() == 0, "Angleichen uebernimmt die Hoehe (%.2f m)" % b.grashoehe_bei(Vector2(-32, 0)))
	_pruefe(g.gleiche_an(8.0).is_empty(), "Danach gibt es nichts mehr anzugleichen")
	var c := TerrainDaten.neu(64)
	c.schliesse_an(TerrainDaten.Seite.WEST, a, 8.0)
	_pruefe(is_equal_approx(c.grashoehe_bei(Vector2(-32, 0)), 0.3), "Anschliessen auch")
