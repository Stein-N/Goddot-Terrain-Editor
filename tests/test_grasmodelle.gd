extends "res://tests/test_terrain.gd"
## Prueft fertige Grasmodelle fuer den Gras-Pinsel: malen, zurueck, zeichnen, Kartengrenzen, Tablet und die mitgelieferten.
## Aufruf: godot --headless --path . --script res://tests/test_grasmodelle.gd

const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")
const Grenzen := preload("res://addons/terrain_editor/terrain_grenzen.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const Vorschau := preload("res://addons/terrain_editor/terrain_vorschau.gd")
const Vorlage := preload("res://addons/terrain_editor/terrain_vorlage.gd")

var _weizen: TerrainGrasTyp
var _schilf: TerrainGrasTyp


func _laufe() -> void:
	_weizen = load(TerrainGrasTyp.MITGELIEFERTES_GRAS + "/3_weizen.tres")
	_schilf = load(TerrainGrasTyp.MITGELIEFERTES_GRAS + "/4_schilf.tres")
	_pruefe_mitgelieferte()
	_pruefe_malen()
	_pruefe_zeichnen()
	_pruefe_karte()
	_pruefe_grenzen_gras()
	_pruefe_paket()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _gras(d: TerrainDaten, ort: Vector2, typ: TerrainGrasTyp, hoch := 0.75, dichte := 4.0, prozent := 100.0, radius := 3.0, weg := false) -> Dictionary:
	var p := Pinsel.new()
	p.werkzeug = Pinsel.Werkzeug.GRAS
	p.radius = radius
	p.umkehren = weg
	p.gras_typ = typ
	if typ:
		p.gras_halme = 1.0
		p.gras_hoehe = hoch
		p.gras_bueschel = dichte
		p.gras_breite = prozent / 10.0
	p.beginne(d, ort)
	p.tupfe(ort, 0.03)
	return p.beende()


func _typ_bei(d: TerrainDaten, ort: Vector2) -> TerrainGrasTyp:
	return d.gras_typ_an(d._naechster_punkt(ort)) if d.gras_bei(ort) else null


func _pruefe_mitgelieferte() -> void:
	print("Mitgelieferte Modelle")
	var alle := Paket.lade_typen(TerrainGrasTyp.MITGELIEFERTES_GRAS, "res://gibt_es_nicht", TerrainGrasTyp)
	_pruefe(alle.size() == 6, "%d Stueck: %s" % [alle.size(), ", ".join(alle.map(func(g: TerrainGrasTyp) -> String: return g.name))])
	for g: TerrainGrasTyp in alle:
		var dreiecke := 0
		var tief := 0.0
		for szene in g.modelle:
			var v := Vorlage.new(szene)
			dreiecke = maxi(dreiecke, v.dreiecke())
			tief = maxf(tief, absf(v.masse.position.y))
		var bild := Vorschau.bild_von(g)
		_pruefe(dreiecke > 0 and dreiecke <= 200 and tief < 0.02 and g.eigene_hoehe() > 0.2 and bild != null, "%s: %d Dreiecke, %.2f m hoch, mit Vorschaubild" % [g.name, dreiecke, g.eigene_hoehe()])


func _pruefe_malen() -> void:
	print("Malen")
	var d := TerrainDaten.neu(64)
	_gras(d, Vector2(-20, 0), null)
	_pruefe(d.gras_art.is_empty() and d.gras_typen.is_empty(), "Halme allein kosten keinen Speicher")
	var strich := _gras(d, Vector2(-10, 0), _weizen, 0.95, 8.0)
	_gras(d, Vector2(0, 0), _schilf, 1.8, 3.0, 150.0)
	_pruefe(_typ_bei(d, Vector2(-20, 0)) == null and _typ_bei(d, Vector2(-10, 0)) == _weizen and _typ_bei(d, Vector2(0, 0)) == _schilf, "Halme, Weizen und Schilf nebeneinander")
	_pruefe(d.gras_bei(Vector2(-20, 0)) and is_equal_approx(d.grashoehe_bei(Vector2(-20, 0)), 0.75) and absf(d.grashoehe_bei(Vector2(0, 0)) - 1.8) < 0.02, "Jedes behaelt seine Hoehe")
	var art := d.gras_art.duplicate()
	var letzter := _gras(d, Vector2(-10, 0), _schilf, 1.2, 3.0)
	_pruefe(_typ_bei(d, Vector2(-10, 0)) == _schilf, "Darueber malen tauscht das Modell")
	d.schreibe(letzter.vorher)
	_pruefe(d.gras_art == art and _typ_bei(d, Vector2(-10, 0)) == _weizen, "Rueckgaengig")
	d.schreibe(letzter.nachher)
	_pruefe(_typ_bei(d, Vector2(-10, 0)) == _schilf, "Wiederholen")
	_gras(d, Vector2(-10, 0), null)
	_pruefe(_typ_bei(d, Vector2(-10, 0)) == null and d.gras_bei(Vector2(-10, 0)), "Halme ersetzen ein Modell")
	_gras(d, Vector2(0, 0), _schilf, 1.0, 3.0, 100.0, 5.0, true)
	_pruefe(not d.gras_bei(Vector2(0, 0)), "Entfernen")
	d = TerrainDaten.neu(64)
	strich = _gras(d, Vector2(-10, 0), _weizen)
	d.schreibe(strich.vorher)
	_pruefe(d.gras_typen.is_empty() and not d.gras_bei(Vector2(-10, 0)), "Der erste Strich laesst sich ganz zuruecknehmen")


func _bueschel(t: TerrainWelt) -> Array[Transform3D]:
	var aus: Array[Transform3D] = []
	for g in t._gras:
		for m: MultiMeshInstance3D in g.get_children():
			if m.is_queued_for_deletion():
				continue
			var b := m.multimesh.buffer
			for k in range(0, b.size(), 12):
				aus.append(Transform3D(Basis(Vector3(b[k], b[k + 4], b[k + 8]), Vector3(b[k + 1], b[k + 5], b[k + 9]), Vector3(b[k + 2], b[k + 6], b[k + 10])), Vector3(b[k + 3], b[k + 7], b[k + 11])))
	return aus


func _pruefe_zeichnen() -> void:
	print("Zeichnen")
	var d := TerrainDaten.neu(64)
	var strich := _gras(d, Vector2(5, 5), _weizen, 2.0 * _weizen.eigene_hoehe(), 6.0, 50.0, 4.0)
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var alle := _bueschel(t)
	var flaeche := 0
	for i in d.hoehen.size():
		flaeche += int(d.boden_b[i * 4 + 3] > 127)
	var je_meter := alle.size() / (flaeche * 0.25)
	_pruefe(absf(je_meter - 6.0) < 0.6, "%.1f Bueschel je Quadratmeter" % je_meter)
	var hoch := 0.0
	var breit := 0.0
	var weit := 0.0
	for a in alle:
		hoch += a.basis.y.length() / alle.size()
		breit += a.basis.x.length() / alle.size()
		weit = maxf(weit, Vector2(a.origin.x - 5, a.origin.z - 5).length())
	_pruefe(absf(hoch - 2.0) < 0.06 and absf(breit - 1.0) < 0.05, "Doppelt so hoch, halb so breit im Verhaeltnis (%.2f, %.2f)" % [hoch, breit])
	_pruefe(weit < 5.0 and t._gras.all(func(g: MultiMeshInstance3D) -> bool: return g.multimesh == null), "Nur dort, wo gemalt wurde, und ohne Halme dazwischen")
	_pruefe(t.ist_hohes_gras(Vector3(5, 0, 5)) and absf(t.grashoehe_bei(Vector3(5, 0, 5)) - 2.0 * _weizen.eigene_hoehe()) < 0.02, "Im Spiel zaehlt es als hohes Gras")
	t.gras_sichtweite = 30.0
	var fern := true
	for g in t._gras:
		for m: MultiMeshInstance3D in g.get_children():
			fern = fern and is_equal_approx(m.visibility_range_end, 30.0 + t.raster_groesse * 0.75)
	_pruefe(fern, "Die Sichtweite des Grases gilt auch hier")
	t.wende_an(strich.vorher)
	_pruefe(_bueschel(t).is_empty(), "Nach dem Zuruecknehmen ist es weg")
	t.free()


func _pruefe_karte() -> void:
	print("Karte")
	var d := TerrainDaten.neu(64)
	_gras(d, Vector2(-10, 0), _weizen, 0.95)
	# Eine Strasse daneben ziehen, aendern und zuruecknehmen darf das Gras nicht anruehren.
	var p := Pinsel.new()
	p.werkzeug = Pinsel.Werkzeug.STRASSE
	p.radius = 1.5
	p.boden = TerrainDaten.Boden.ERDE
	p.beginne(d, Vector2(-10, 8))
	p.linie(PackedVector2Array([Vector2(-20, 8), Vector2(20, 8)]))
	p.beende()
	var e := Linien.aendere(d, 0, Linien.geaendert(d.linien[0], PackedVector2Array([Vector2(-20, 12), Vector2(20, 12)]), {}))
	d.schreibe(e.vorher)
	_pruefe(_typ_bei(d, Vector2(-10, 0)) == _weizen and d.gras_typen.size() == 1, "Linien und ihr Rueckgaengig lassen das Modell stehen")
	d.schreibe(d.in_groesse(128))
	_pruefe(d.groesse == 128 and _typ_bei(d, Vector2(-10, 0)) == _weizen, "Eine groessere Karte behaelt es an seinem Platz")
	var datei := "user://test_gras.res"
	ResourceSaver.save(d, datei)
	var neu := ResourceLoader.load(datei, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainDaten
	_pruefe(neu.ist_gueltig() and _typ_bei(neu, Vector2(-10, 0)) == _weizen, "Speichern und laden")
	DirAccess.remove_absolute(datei)


func _pruefe_grenzen_gras() -> void:
	print("Kartengrenzen")
	var a := TerrainDaten.neu(64)
	var b := TerrainDaten.neu(64)
	_gras(b, Vector2(-30, 5), null) # Anderes Modell zuerst, damit die Nummern verschieden sind.
	_gras(b, Vector2(0, 0), _schilf, 1.5)
	_gras(a, Vector2(31, 0), _weizen, 0.95, 6.0, 100.0, 4.0)
	var g := Grenzen.new([a, b] as Array[TerrainDaten], [Vector3.ZERO, Vector3(64, 0, 0)] as Array[Vector3])
	g.gleiche_an(8.0, PackedInt32Array([0]))
	_pruefe(g.offene() == 0 and _typ_bei(b, Vector2(-32, 0)) == _weizen and absf(b.grashoehe_bei(Vector2(-32, 0)) - 0.95) < 0.02, "Am Rand steht auf beiden dasselbe Modell")
	_pruefe(_typ_bei(b, Vector2(0, 0)) == _schilf, "Weiter drin bleibt das andere")
	var c := TerrainDaten.neu(64)
	c.schliesse_an(TerrainDaten.Seite.WEST, a, 8.0)
	_pruefe(_typ_bei(c, Vector2(-32, 0)) == _weizen and absf(c.grashoehe_bei(Vector2(-31, 0)) - 0.95) < 0.02, "Auch beim Anschliessen einer neuen Karte")


func _pruefe_paket() -> void:
	print("Reise zum Tablet und zurueck")
	var d := TerrainDaten.neu(64)
	_gras(d, Vector2(-10, 0), _weizen)
	var eigen := TerrainGrasTyp.new()
	eigen.name = "Eigenes"
	eigen.modelle.assign([load("res://addons/terrain_editor/modelle/gras_trocken_1.tscn")])
	_gras(d, Vector2(10, 0), eigen, 0.6)
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var p := Paket.entpacke(Paket.packe([{ terrain = t, name = "a", karte = "k", ort = Vector3.ZERO }] as Array[Dictionary]))
	var dort: TerrainDaten = p.karten[0].daten if p.fehler == "" else null
	_pruefe(dort != null and _typ_bei(dort, Vector2(-10, 0)) == _weizen and _typ_bei(dort, Vector2(10, 0)).name == "Eigenes" and p.gras_typen.size() == 7, "Mitgelieferte und eigene kommen an %s" % p.fehler)
	var zurueck := Paket._baue_karte(bytes_to_var(var_to_bytes(Paket._lies_karte(dort))), Paket.alle_typen([d] as Array[TerrainDaten]))
	_pruefe(zurueck.fehler == "" and _typ_bei(zurueck.daten, Vector2(10, 0)) == eigen and zurueck.daten.gras_art == d.gras_art, "Und wieder zurueck")
	t.free()
