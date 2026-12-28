extends "res://tests/test_terrain.gd"
## Prueft Wassertiefen, Meer und Foliage.
## Aufruf: godot --headless --fixed-fps 60 --path . --script res://tests/test_natur.gd

const TROCKEN := TerrainDaten.KEIN_WASSER


func _laufe() -> void:
	_pruefe_feste_tiefe()
	_pruefe_wechselnde_tiefe()
	_pruefe_nachtraeglich()
	_pruefe_meer()
	_pruefe_foliage()
	await _pruefe_foliage_szene()
	await _pruefe_dicht()
	_miss_natur()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _wasser(w: Pinsel.Werkzeug, radius: float, tief: float) -> Pinsel:
	var p := _pinsel(w, radius)
	p.tiefe = tief
	return p


func _tief(d: TerrainDaten, ort: Vector2) -> float:
	var w := d.wasser_bei(ort)
	return w - d.hoehe_bei(ort) if w > TROCKEN else 0.0


func _tiefen(d: TerrainDaten, um: Vector2, radius: float) -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	for z in range(-int(radius), int(radius) + 1):
		for x in range(-int(radius), int(radius) + 1):
			if Vector2(x, z).length() <= radius:
				aus.append(_tief(d, um + Vector2(x, z)))
	aus.sort()
	return aus


## Steilste Stelle unter Wasser in Grad.
func _steilste(d: TerrainDaten) -> float:
	var n := d.punkte()
	var steil := 0.0
	for z in n - 1:
		for x in n - 1:
			var i := z * n + x
			if d.wasser[i] > d.hoehen[i] and d.wasser[i + 1] > d.hoehen[i + 1] and d.wasser[i + n] > d.hoehen[i + n]:
				steil = maxf(steil, Vector2(d.hoehen[i + 1] - d.hoehen[i], d.hoehen[i + n] - d.hoehen[i]).length() / 0.5)
	return rad_to_deg(atan(steil))


func _pruefe_feste_tiefe() -> void:
	print("Feste Tiefe")
	for fall: Array in [[W.SEE, 1.0], [W.SEE, 15.0], [W.FLUSS, 1.0], [W.FLUSS, 5.0]]:
		var art := TerrainDaten.Wasserart.SEE if fall[0] == W.SEE else TerrainDaten.Wasserart.FLUSS
		var breite := Pinsel.noetige_breite(fall[1], art, true)
		var d := TerrainDaten.neu(128)
		var p := _wasser(fall[0], breite * 0.5 + 0.5, fall[1])
		if fall[0] == W.SEE:
			_male(p, d, [Vector2.ZERO])
		else:
			_ziehe(p, d, Vector2(-30, 0), Vector2(30, 0))
		var mitte := _tief(d, Vector2.ZERO)
		_pruefe(absf(mitte - fall[1]) < 0.15 and _steilste(d) < 45.0, "%s %.0f m tief bei %.0f m Breite, Ufer %.0f Grad" % ["See" if fall[0] == W.SEE else "Fluss", mitte, breite, _steilste(d)])
	var d := TerrainDaten.neu(64)
	var p := _wasser(W.FLUSS, 2.5, 5.0)
	_ziehe(p, d, Vector2(-20, 0), Vector2(20, 0))
	var flach := _tief(d, Vector2.ZERO)
	d = TerrainDaten.neu(64)
	p.ufer_begehbar = false
	_ziehe(p, d, Vector2(-20, 0), Vector2(20, 0))
	_pruefe(flach < 2.0 and absf(_tief(d, Vector2.ZERO) - 5.0) < 0.15, "Schmaler Fluss: begehbar %.1f m, mit steilem Ufer volle %.1f m" % [flach, _tief(d, Vector2.ZERO)])
	d = TerrainDaten.neu(64)
	_ziehe(_wasser(W.FLUSS, 9.0, 12.0), d, Vector2(-20, 0), Vector2(20, 0))
	_pruefe(_tief(d, Vector2.ZERO) <= 5.01, "Ein Fluss wird nie tiefer als 5 m (%.1f m)" % _tief(d, Vector2.ZERO))


func _pruefe_wechselnde_tiefe() -> void:
	print("Wechselnde Tiefe")
	var d := TerrainDaten.neu(256)
	var p := _wasser(W.SEE, 30.0, 0.0)
	p.tiefe_modus = Pinsel.Tiefe.VON_BIS
	p.tiefe_von = 2.0
	p.tiefe_bis = 9.0
	_male(p, d, [Vector2(-50, 0), Vector2(0, 0), Vector2(50, 0)])
	var t := _tiefen(d, Vector2.ZERO, 17.0)
	t.append_array(_tiefen(d, Vector2(50, 0), 17.0))
	t.append_array(_tiefen(d, Vector2(-50, 0), 17.0))
	t.sort()
	_pruefe(t[0] >= 1.99 and t[-1] <= 9.01, "Von 2 bis 9 m: nie darunter oder darueber (%.1f bis %.1f)" % [t[0], t[-1]])
	_pruefe(t[0] < 3.0 and t[-1] > 8.0, "und der Bereich wird ausgeschoepft")
	for prozent: float in [0.1, 0.5]:
		d = TerrainDaten.neu(256)
		p = _wasser(W.SEE, 30.0, 6.0)
		p.tiefe_modus = Pinsel.Tiefe.NATUERLICH
		p.schwankung = prozent
		_male(p, d, [Vector2.ZERO])
		t = _tiefen(d, Vector2.ZERO, 16.0)
		var ab := 6.0 * prozent
		_pruefe(t[0] >= 6.0 - ab - 0.01 and t[-1] <= 6.0 + ab + 0.01 and t[-1] - t[0] > ab, "Natuerlich 6 m +/- %.0f %%: %.1f bis %.1f m" % [prozent * 100, t[0], t[-1]])
	d = TerrainDaten.neu(256)
	p = _wasser(W.SEE, 30.0, 15.0)
	p.tiefe_modus = Pinsel.Tiefe.NATUERLICH
	p.schwankung = 0.5
	_male(p, d, [Vector2.ZERO])
	t = _tiefen(d, Vector2.ZERO, 9.0)
	_pruefe(t[-1] <= 15.01, "Auch mit Schwankung bleibt der See bei hoechstens 15 m (%.1f)" % t[-1])


func _pruefe_nachtraeglich() -> void:
	print("Nachtraeglich aendern")
	var d := TerrainDaten.neu(128)
	_male(_wasser(W.SEE, 8.0, 10.0), d, [Vector2.ZERO])
	var klein := _tief(d, Vector2.ZERO)
	var vorher := d.hoehen.duplicate()
	var strich := _male(_wasser(W.SEE, 16.0, 10.0), d, [Vector2(12, 0)])
	_pruefe(klein < 7.0 and _tief(d, Vector2(12, 0)) > 9.8 and _steilste(d) < 45.0, "Wird der See groesser, wird er auch tiefer (%.1f -> %.1f m, %.0f Grad)" % [klein, _tief(d, Vector2(12, 0)), _steilste(d)])
	d.schreibe(strich.vorher)
	_pruefe(d.hoehen == vorher, "Rueckgaengig stellt auch den alten Grund exakt her")
	d.schreibe(strich.nachher)
	_male(_wasser(W.SEE, 22.0, 2.0), d, [Vector2(8, 0)])
	_pruefe(absf(_tief(d, Vector2(8, 0)) - 2.0) < 0.1, "Mit anderer Tiefe uebermalen aendert sie")
	# Von Hand geformter Grund bleibt, wenn weit weg weitergemalt wird.
	d = TerrainDaten.neu(128)
	_male(_wasser(W.SEE, 14.0, 5.0), d, [Vector2(-20, 0)])
	_male(_pinsel(W.HOEHER, 4.0), d, [Vector2(-22, 0), Vector2(-22, 0), Vector2(-22, 0)])
	var huegel := d.hoehe_bei(Vector2(-22, 0)) - d.hoehe_bei(Vector2(-16, 0))
	_male(_wasser(W.SEE, 10.0, 5.0), d, [Vector2(4, 0)])
	_pruefe(huegel > 0.5 and absf(d.hoehe_bei(Vector2(-22, 0)) - d.hoehe_bei(Vector2(-16, 0)) - huegel) < 0.05, "Selbst geformter Grund bleibt erhalten")
	# Zuschuetten darf keine senkrechte Wand hinterlassen.
	d = TerrainDaten.neu(128)
	_male(_wasser(W.SEE, 22.0, 12.0), d, [Vector2.ZERO])
	var p := _wasser(W.SEE, 10.0, 12.0)
	p.umkehren = true
	_male(p, d, [Vector2(0, 0)])
	_pruefe(_steilste(d) < 45.0, "Nach dem Zuschuetten flacht das neue Ufer ab (%.0f Grad)" % _steilste(d))
	# Karte ohne die neuen Felder.
	d = TerrainDaten.neu(64)
	_male(_wasser(W.SEE, 8.0, 3.0), d, [Vector2.ZERO])
	d.wasser_soll = PackedFloat32Array()
	d.wasser_art = PackedByteArray()
	var alt := _tief(d, Vector2.ZERO)
	_male(_wasser(W.SEE, 8.0, 3.0), d, [Vector2(12, 0)])
	_pruefe(d.ist_gueltig() and absf(_tief(d, Vector2.ZERO) - alt) < 0.3, "Seen aus aelteren Karten behalten ihre Tiefe")


func _pruefe_meer() -> void:
	print("Meer")
	var d := TerrainDaten.neu(256)
	var strecke: Array[Vector2] = []
	for i in 9:
		strecke.append(Vector2(-128 + i * 32, 80))
	for i in 9:
		strecke.append(Vector2(128 - i * 32, 115))
	_male(_wasser(W.MEER, 30.0, 30.0), d, strecke)
	_pruefe(absf(_tief(d, Vector2(0, 126)) - 30.0) < 0.1, "Weit draussen 30 m tief, der Kartenrand zaehlt nicht als Ufer (%.1f m)" % _tief(d, Vector2(0, 126)))
	_pruefe(_tief(d, Vector2(0, 54)) < 1.5 and _steilste(d) < 45.0, "Vorn flacher Strand, danach begehbar steil (%.0f Grad)" % _steilste(d))
	_pruefe(d.boden_bei(Vector2(0, 47)) == B.SAND, "Mit Sandstrand")
	_male(_pinsel(W.HOEHER, 20.0), d, [Vector2(0, -80), Vector2(0, -80), Vector2(0, -80), Vector2(0, -80)])
	_male(_wasser(W.MEER, 15.0, 8.0), d, [Vector2(0, -80)])
	_pruefe(is_equal_approx(d.wasser_bei(Vector2(0, -80)), d.wasser_bei(Vector2(0, 100))), "Ein zweites Stueck Meer steht gleich hoch")
	_ziehe(_wasser(W.FLUSS, 3.0, 2.0), d, Vector2(40, 0), Vector2(40, 60))
	_pruefe(d.wasserart_bei(Vector2(40, 10)) == 0 and d.wasserart_bei(Vector2(40, 100)) == 2 and d.wasserart_bei(Vector2(60, 0)) == -1, "Fluss und Meer werden unterschieden")
	_pruefe(_tief(d, Vector2(40, 58)) > 0.3, "Der Fluss muendet ohne Damm ins Meer")


func _foliage_typ(name_: String) -> TerrainFoliageTyp:
	return load("res://addons/terrain_editor/foliage/%s.tres" % name_)


func _pruefe_foliage() -> void:
	print("Foliage malen")
	var gras := _foliage_typ("1_kurzes_gras")
	var blumen := _foliage_typ("2_wildblumen")
	var d := TerrainDaten.neu(64)
	var p := _pinsel(W.FOLIAGE, 5.0)
	p.foliage_typen = [gras, blumen] as Array[TerrainFoliageTyp]
	p.staerke = 0.5
	var strich := _male(p, d, [Vector2.ZERO, Vector2.ZERO, Vector2(2, 0)])
	var i := 64 * 129 + 64
	_pruefe(d.foliage.size() == 2 and d.foliage[0][i] == 128 and d.foliage[1][i] == 128, "Zwei Typen zusammen, mehrfach malen haeuft sich nicht")
	p.staerke = 1.0
	p.foliage_typen = [blumen] as Array[TerrainFoliageTyp]
	p.umkehren = true
	var weg := _male(p, d, [Vector2.ZERO])
	_pruefe(d.foliage[1][i] == 0 and d.foliage[0][i] == 128, "Umschalt entfernt nur gewaehlte")
	d.schreibe(weg.vorher)
	_pruefe(d.foliage[1][i] == 128, "Rueckgaengig")
	var gross := d.in_groesse(128)
	var e := TerrainDaten.neu(64)
	e.schreibe(gross)
	_pruefe(e.ist_gueltig() and e.foliage[0][128 * 257 + 128] == 128, "Kartengroesse aendern behaelt sie")
	_male(_pinsel(W.RADIERER, 6.0), d, [Vector2.ZERO])
	_pruefe(d.foliage[0][i] == 0 and d.foliage[1][i] == 0, "Der Radierer entfernt alle")
	d.schreibe(strich.vorher)
	_pruefe(d.foliage.is_empty() and d.ist_gueltig(), "Ganz zurueck bleibt nichts uebrig")


func _pflanzen(t: TerrainWelt) -> int:
	t._foliage.baue_alles()
	return t._foliage.anzahl()


func _pruefe_foliage_szene() -> void:
	print("Foliage anzeigen")
	var typ := TerrainFoliageTyp.new()
	var bild := Image.create_empty(32, 64, false, Image.FORMAT_RGBA8)
	bild.fill_rect(Rect2i(12, 0, 8, 64), Color.GREEN)
	typ.bilder = [ImageTexture.create_from_image(bild)] as Array[Texture2D]
	typ.dichte = 4.0
	typ.bild_hoehe = 0.6
	var d := TerrainDaten.neu(64)
	var p := _pinsel(W.FOLIAGE, 10.0)
	p.eckig = true
	p.foliage_typen = [typ] as Array[TerrainFoliageTyp]
	_male(p, d, [Vector2.ZERO])
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var voll := _pflanzen(t)
	_pruefe(absf(voll / (400.0 * 4.0) - 1.0) < 0.12, "Eigener Typ aus einem Bild, Dichte stimmt (%d statt 1600)" % voll)
	var masse := t._foliage._hole_varianten(typ)[0].mesh.get_aabb() as AABB
	_pruefe(is_equal_approx(masse.size.y, 0.6) and is_equal_approx(masse.size.x, 0.3), "Bild behaelt Hoehe und Seitenverhaeltnis")
	var weg := _pinsel(W.STRASSE, 2.0)
	weg.boden = B.PFLASTER
	var strasse := _ziehe(weg, d, Vector2(-20, 0), Vector2(20, 0))
	t.aktualisiere(d.alles(), TerrainDaten.Ebene.ALLES)
	var mit_strasse := _pflanzen(t)
	_pruefe(mit_strasse < voll * 0.85, "Auf der Strasse waechst nichts (%d)" % mit_strasse)
	t.wende_an(strasse.vorher)
	var sand := _pinsel(W.BODEN, 4.0)
	sand.boden = B.SAND
	var strand := _male(sand, d, [Vector2.ZERO])
	t.aktualisiere(d.alles(), TerrainDaten.Ebene.ALLES)
	_pruefe(_pflanzen(t) < voll * 0.95, "Im Sand auch nicht")
	t.wende_an(strand.vorher)
	_pruefe(_pflanzen(t) == voll, "Ohne Strasse ist alles wieder da, an denselben Stellen")
	_male(_wasser(W.SEE, 5.0, 2.0), d, [Vector2.ZERO])
	t.aktualisiere(d.alles(), TerrainDaten.Ebene.ALLES)
	var am_see := _pflanzen(t)
	p.foliage_typen = [_foliage_typ("5_seegras")] as Array[TerrainFoliageTyp]
	_male(p, d, [Vector2.ZERO])
	t.aktualisiere(d.alles(), TerrainDaten.Ebene.FOLIAGE)
	var mit_seegras := _pflanzen(t) - am_see
	_pruefe(am_see < voll * 0.85 and mit_seegras > 40 and mit_seegras < 200, "Im See waechst nur Seegras (%d), kein Landbewuchs" % mit_seegras)
	t.free()

	d = TerrainDaten.neu(256)
	p = _pinsel(W.FOLIAGE, 125.0)
	p.foliage_typen = [_foliage_typ("4_farn")] as Array[TerrainFoliageTyp]
	_male(p, d, [Vector2.ZERO])
	t = TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var k := Camera3D.new()
	root.add_child(k)
	k.position = Vector3(-100, 2, 0)
	k.make_current()
	for i in 240:
		await process_frame
	var dort := t._foliage._bloecke.size()
	_pruefe(dort > 20 and dort < 140, "Nur Bloecke in Sichtweite werden gebaut (%d von 256)" % dort)
	k.position = Vector3(100, 2, 0)
	for i in 240:
		await process_frame
	var fern := 0
	for nr: int in t._foliage._bloecke:
		if t._foliage._mitte(nr).x < -20.0:
			fern += 1
	_pruefe(fern == 0 and t._foliage._bloecke.size() > 20, "Weiter weg werden sie wieder freigegeben")
	t.queue_free()
	k.queue_free()
	await process_frame


func _miss_natur() -> void:
	print("Tempo")
	var d := TerrainDaten.neu(256)
	var p := _wasser(W.MEER, 30.0, 20.0)
	p.beginne(d, Vector2(0, 100))
	var start := Time.get_ticks_usec()
	for i in 5:
		p.tupfe(Vector2(i * 10, 100))
	print("  Meer-Pinsel 60 m, je Abdruck:       %.1f ms" % ((Time.get_ticks_usec() - start) / 5000.0))
	start = Time.get_ticks_usec()
	p.beende()
	print("  Meeresgrund nach dem Strich legen:  %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	d = TerrainDaten.neu(128)
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	p = _pinsel(W.FOLIAGE, 4.0)
	p.foliage_typen = [_foliage_typ("1_kurzes_gras"), _foliage_typ("2_wildblumen")] as Array[TerrainFoliageTyp]
	p.beginne(d, Vector2.ZERO)
	start = Time.get_ticks_usec()
	for i in 20:
		t.vorschau(p.tupfe(Vector2(i, 3)), p.tupfer_ebenen)
	print("  Foliage-Pinsel 8 m, je Abdruck:     %.1f ms" % ((Time.get_ticks_usec() - start) / 20000.0))
	t.free()


func _pruefe_dicht() -> void:
	print("Sehr dichtes Foliage")
	var typ := _foliage_typ("1_kurzes_gras").duplicate() as TerrainFoliageTyp
	var d := TerrainDaten.neu(64)
	d.foliage[d.foliage_nummer(typ)].fill(255)
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	typ.dichte = 60.0
	t._foliage.baue_neu()
	t._foliage.baue_alles()
	var alle := t._foliage.anzahl()
	_pruefe(absf(alle / (64.0 * 64.0) - 60.0) < 1.5, "%d Pflanzen, %.1f je Quadratmeter" % [alle, alle / 4096.0])
	# Im Spiel verteilt sich der Aufbau auf mehrere Bilder. Dabei muss genau dasselbe herauskommen.
	var fertig := (t._foliage._bloecke[5].get_child(0) as MultiMeshInstance3D).multimesh.buffer
	t._foliage.baue_neu()
	var stuecke := 0
	t._foliage._beginne(5)
	while t._foliage._auftrag:
		t._foliage._baue_weiter(t._foliage._auftrag, Time.get_ticks_usec() + 100)
		stuecke += 1
	_pruefe(stuecke > 3 and (t._foliage._bloecke[5].get_child(0) as MultiMeshInstance3D).multimesh.buffer == fertig, "In %d Stuecken gebaut kommt dasselbe heraus" % stuecke)
	t._foliage._beginne(6)
	t._foliage._baue_weiter(t._foliage._auftrag, 0.0)
	t._foliage._plane(6)
	_pruefe(t._foliage._auftrag == null and t._foliage._offen.has(6), "Aendert sich der Boden mittendrin, faengt der Block von vorn an")
	t.free()
	await process_frame
