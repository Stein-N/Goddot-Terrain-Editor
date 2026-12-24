extends "res://tools/beispiel_bauen.gd"
## Baut beispiel/schau.tscn: zwei verbundene Karten, in denen jedes Werkzeug vorkommt.
## Aufruf: godot --headless --path . --script res://tools/schau_bauen.gd


func _init() -> void:
	_baue_alles.call_deferred() # Zum Bekleben muss die Karte im Baum haengen.


func _baue_alles() -> void:
	seed(21)
	d = TerrainDaten.neu(192)
	_forme_gelaende()
	_male_wasser()
	_male_wege()
	_setze_pflanzen_und_mauern()
	_male_bewuchs()
	_male_zonen()
	_male_toenung()
	_klebe_details()
	_speichere_karte("schau_karte", d)
	var erste := d
	d = TerrainDaten.neu(192)
	_baue_nachbarn(erste)
	_speichere_karte("schau_karte_ost", d)
	var zweite := d
	d = erste
	var aussehen := _baue_aussehen()
	_baue_szene("schau", Vector3(30, 0.6, 6), func(wurzel: Node, t: TerrainWelt) -> void:
		t.aussehen = aussehen
		t.wasser_sperrt = false # Hier darf man schwimmen.
		var treibgut := Node3D.new()
		treibgut.name = "Treibgut"
		treibgut.set_script(load("res://beispiel/treibgut.gd"))
		treibgut.position = Vector3(-70, 11, -69)
		treibgut.gleich_da = PackedVector3Array([Vector3(-60, 6, -42), Vector3(-55, 1, -20), Vector3(-41, 1, 0), Vector3(-9, 1, 41)])
		_haenge(wurzel, treibgut)
		var ost := TerrainWelt.new()
		ost.name = "TerrainWeltOst"
		ost.daten = zweite
		ost.aussehen = aussehen
		ost.wasser_sperrt = false
		ost.position.x = 192.0
		_haenge(wurzel, ost)
		var umgebung: Environment = wurzel.get_node("Umgebung").environment
		umgebung.ssao_enabled = true
		umgebung.ssao_intensity = 1.6
		umgebung.fog_enabled = true
		umgebung.fog_density = 0.0004
		umgebung.fog_light_color = Color(0.74, 0.86, 0.94)
		umgebung.fog_sky_affect = 0.0)
	print("Schau fertig")
	quit()


func _speichere_karte(name_: String, karte: TerrainDaten) -> void:
	karte.szene = "res://beispiel/schau.tscn"
	ResourceSaver.save(karte, "res://beispiel/%s.res" % name_, ResourceSaver.FLAG_COMPRESS)
	karte.take_over_path("res://beispiel/%s.res" % name_)


func _strich(w: Pinsel.Werkzeug, durchmesser: float, orte: Array[Vector2], mehr := {}) -> void:
	var p := _neu(w, durchmesser)
	for was: StringName in mehr:
		p.set(was, mehr[was])
	_tupfe(p, orte)


func _ziehe(w: Pinsel.Werkzeug, breite: float, pfad: PackedVector2Array, mehr := {}) -> void:
	var p := _neu(w, breite)
	for was: StringName in mehr:
		p.set(was, mehr[was])
	p.beginne(d, pfad[0])
	p.linie(pfad)
	p.beende()


func _bogen(mitte: Vector2, radius: float, von: float, bis: float) -> PackedVector2Array:
	var aus := PackedVector2Array()
	for i in 41:
		aus.append(mitte + Vector2.from_angle(deg_to_rad(lerpf(von, bis, i / 40.0))) * radius)
	return aus


func _forme_gelaende() -> void:
	# Hoeher und Glaetten: Huegel im Nordosten und Westen.
	for i in 34:
		var ort := Vector2(randf_range(56, 94), randf_range(-94, -52))
		_strich(W.HOEHER, randf_range(18, 30), [ort, ort])
	for i in 14:
		var ort := Vector2(randf_range(-96, -84), randf_range(-20, 40))
		_strich(W.HOEHER, randf_range(14, 22), [ort, ort])
	for i in 3:
		_strich(W.GLAETTEN, 40, [Vector2(60, -88), Vector2(90, -60), Vector2(66, -56), Vector2(-92, 0), Vector2(-90, 34)])
	# Zwei Plateaus uebereinander im Nordwesten.
	_strich(W.PLATEAU, 52, [Vector2(-62, -62)], { eckig = true, stufe = 5.0 })
	_strich(W.PLATEAU, 26, [Vector2(-72, -72)], { eckig = true, stufe = 5.0 })
	# Tiefer: eine Senke mit Farn.
	_strich(W.TIEFER, 18, [Vector2(70, 34), Vector2(70, 34), Vector2(72, 35)])
	_strich(W.EBNEN, 40, [Vector2(24, -18)])
	_ziehe(W.RAMPE, 6, PackedVector2Array([Vector2(-20, -62), Vector2(-39, -62)]))
	for k: Array in [[Vector2(-78, 6), Vector2(-60, 8)], [Vector2(-78, 14), Vector2(-60, 16)], [Vector2(-77, 22), Vector2(-61, 24)]]:
		_ziehe(W.KANTE, 1, PackedVector2Array(k))


func _male_wasser() -> void:
	_strich(W.MEER, 60, [Vector2(-96, 90), Vector2(-50, 94), Vector2(0, 90), Vector2(50, 95), Vector2(96, 90)], { tiefe = 18.0, tiefe_modus = Pinsel.Tiefe.NATUERLICH, schwankung = 0.3 })
	_strich(W.SEE, 22, [Vector2(-22, 28), Vector2(-14, 33), Vector2(-20, 36)], { tiefe = 5.0, tiefe_modus = Pinsel.Tiefe.VON_BIS, tiefe_von = 2.0, tiefe_bis = 6.0 })
	_ziehe(W.FLUSS, 5, _rund([Vector2(-70, -70), Vector2(-66, -52), Vector2(-60, -38), Vector2(-56, -22), Vector2(-46, -6), Vector2(-34, 8), Vector2(-24, 24)]), { tiefe = 1.5 })
	_ziehe(W.FLUSS, 4.5, _rund([Vector2(-14, 36), Vector2(-4, 46), Vector2(2, 56), Vector2(4, 70)]), { tiefe = 1.2 })


func _male_wege() -> void:
	# Feldweg vom Dorf ueber die Rampe auf das Plateau.
	_strasse([Vector2(24, -18), Vector2(6, -34), Vector2(-8, -56), Vector2(-20, -62), Vector2(-40, -62), Vector2(-50, -70)], B.ERDE, 3.0)
	_strasse([Vector2(24, -18), Vector2(0, -12), Vector2(-24, -8), Vector2(-46, -6), Vector2(-68, -2), Vector2(-96, -4)], B.KIES, 3.0)
	_strasse([Vector2(24, -18), Vector2(50, -14), Vector2(74, -8), Vector2(96, -10)], B.PFLASTER, 4.0)
	_strasse([Vector2(-44, 32), Vector2(-52, 40), Vector2(-52, 60)], B.SAND, 2.5)
	_strasse([Vector2(24, -96), Vector2(23, -60), Vector2(24, -18), Vector2(30, 10), Vector2(26, 34), Vector2(36, 54)], B.ASPHALT, 5.0)
	# Eigener Belag Nummer 8: Holzweg zum See.
	_strasse([Vector2(27, 20), Vector2(12, 22), Vector2(-4, 28)], 8, 2.5)
	_strich(W.BODEN, 26, [Vector2(24, -18)], { eckig = true, boden = B.PFLASTER })
	_ziehe(W.STRASSE, 5, PackedVector2Array([Vector2(24, -31), Vector2(24, -5)]), { boden = B.ASPHALT, strasse_ebnen = false })
	# Bemalen: jeder Boden als Feld.
	for i in 9:
		if i > 0:
			_strich(W.BODEN, 5, [Vector2(44 + (i - 1) % 4 * 6, 8 + (i - 1) / 4 * 6)], { eckig = true, boden = i })
	_strich(W.BODEN, 34, [Vector2(68, -74), Vector2(84, -66)], { boden = B.WALDBODEN })


func _setze_pflanzen_und_mauern() -> void:
	# Stadtmauer im Bogen mit Durchlass fuer die Strasse, innen Ziegelmauer und Hecken.
	_mauer("2c_stadtmauer", _bogen(Vector2(24, -18), 30, 186, 264))
	_mauer("2c_stadtmauer", _bogen(Vector2(24, -18), 30, 276, 344))
	_mauer("2b_ziegelmauer", PackedVector2Array([Vector2(10.5, -31.5), Vector2(10.5, -23)]))
	_mauer("2b_ziegelmauer", PackedVector2Array([Vector2(10.5, -31.5), Vector2(20.5, -31.5)]))
	_reihe("1_hecke", [Vector2(28, -31.5), Vector2(37.5, -31.5)])
	_reihe("1_hecke", [Vector2(38, -31), Vector2(38, -22)])
	# Heckengarten als Schnecke: Hecken folgen jeder Kurve.
	var schnecke := PackedVector2Array()
	for i in 90:
		schnecke.append(Vector2(70, -30) + Vector2.from_angle(i * 0.14) * (2.5 + i * 0.085))
	var p := _neu(W.REIHE, 1)
	p.typ = load("res://addons/terrain_editor/objekte/1_hecke.tres")
	p.abstand = 2.0
	p.beginne(d, schnecke[0])
	p.linie(schnecke)
	p.beende()
	_mauer("2a_steinmauer", _rund([Vector2(38, 4), Vector2(36, 14), Vector2(38, 24), Vector2(48, 28), Vector2(60, 24)]))
	_reihe("2_zaun", [Vector2(-84, 0), Vector2(-56, 1)])
	_reihe("2_zaun", [Vector2(-56, 1), Vector2(-52, 14), Vector2(-54, 28), Vector2(-66, 32), Vector2(-82, 30)])
	_reihe("6_steg", [Vector2(-54, -5), Vector2(-38, -6.8)], 1.0)
	_reihe("6_steg", [Vector2(36, 54), Vector2(37, 76)], 1.0)
	_reihe("6_steg", [Vector2(-5, 28.5), Vector2(-12, 31)], 1.0)
	# Wald, Allee und Obstwiese.
	_reihe("4_nadelbaum", [Vector2(50, -90), Vector2(66, -72), Vector2(92, -62)], 3.4, 5)
	_reihe("3_laubbaum", [Vector2(48, -76), Vector2(64, -58), Vector2(90, -48)], 4.5, 2)
	_reihe("3_laubbaum", [Vector2(19, -92), Vector2(18.5, -56)], 6.0)
	_reihe("3_laubbaum", [Vector2(28.5, -92), Vector2(29, -56)], 6.0)
	_reihe("4_nadelbaum", [Vector2(-92, -20), Vector2(-90, 10), Vector2(-90, 40)], 3.4, 2)
	_reihe("3_laubbaum", [Vector2(-2, 6), Vector2(14, 8)], 5.0, 2)
	_reihe("5_busch", [Vector2(-40, 20), Vector2(-38, 34), Vector2(-28, 44)], 1.8)
	_reihe("3_laubbaum", [Vector2(-56, -56)])
	_reihe("3_laubbaum", [Vector2(-44, -50)])


func _male_bewuchs() -> void:
	_strich(W.GRAS, 13, [Vector2(-28, -26), Vector2(-20, -34), Vector2(-14, -28)])
	_strich(W.GRAS, 11, [Vector2(-62, 46), Vector2(-72, 44)])
	_foliage([2, 1], 26, 0.6, [Vector2(-70, 12), Vector2(-68, 24)])
	_foliage([2, 1], 24, 0.55, [Vector2(-10, 10), Vector2(8, 4), Vector2(4, 40)])
	_foliage([1, 3], 24, 0.6, [Vector2(48, 40), Vector2(66, 14), Vector2(80, 8)])
	_foliage([4], 16, 0.8, [Vector2(70, 34), Vector2(74, 36)])
	_foliage([4], 26, 0.6, [Vector2(62, -78), Vector2(82, -66)])
	_foliage([5], 26, 0.8, [Vector2(-18, 32), Vector2(-60, 70), Vector2(0, 68), Vector2(60, 72)])
	# Eigener Foliage-Typ aus einem Bild: Tulpenbeet.
	var tulpe := TerrainFoliageTyp.new()
	tulpe.name = "Tulpen (eigenes Bild)"
	tulpe.bilder = [_speichere_textur("tulpe", _male_tulpe(Color(0.93, 0.25, 0.32))), _speichere_textur("tulpe_gelb", _male_tulpe(Color(0.98, 0.78, 0.22)))] as Array[Texture2D]
	tulpe.dichte = 5.0
	tulpe.bild_hoehe = 0.5
	ResourceSaver.save(tulpe, "res://beispiel/foliage_tulpen.tres")
	_strich(W.FOLIAGE, 7, [Vector2(20, -38), Vector2(12, -36)], { foliage_typen = [load("res://beispiel/foliage_tulpen.tres")] as Array[TerrainFoliageTyp] })
	_strich(W.STREUEN, 30, [Vector2(-34, -30), Vector2(-74, -40), Vector2(-60, 30), Vector2(10, 48), Vector2(60, 46), Vector2(80, -24)], {
		staerke = 0.35, streu_typen = [load("res://addons/terrain_editor/objekte/7_blumen.tres"), load("res://addons/terrain_editor/objekte/8_steine.tres")] as Array[TerrainObjektTyp] })


func _male_zonen() -> void:
	for z: Array in [["wiese", 40, [Vector2(-68, 16), Vector2(-20, 0), Vector2(4, 30), Vector2(60, 36)]], ["see", 26, [Vector2(-18, 32)]]]:
		var orte: Array[Vector2] = []
		orte.assign(z[2])
		for ort in orte:
			_strich(W.ZONE, z[1], [ort], { zone = load("res://beispiel/zone_%s.tres" % z[0]) })


func _male_toenung() -> void:
	const TON := { trocken = Color(0.72, 0.62, 0.30), dunkel = Color(0.13, 0.20, 0.10), herbst = Color(0.70, 0.40, 0.16), schnee = Color(0.93, 0.96, 1.0), moos = Color(0.28, 0.42, 0.14) }
	_strich(W.TOENUNG, 16, [Vector2(-50, 56), Vector2(-20, 54), Vector2(10, 52), Vector2(60, 56)], { toenfarbe = TON.trocken, staerke = 0.6 })
	_strich(W.TOENUNG, 12, [Vector2(2, 8), Vector2(12, 8)], { toenfarbe = TON.herbst, staerke = 0.55 })
	_strich(W.TOENUNG, 26, [Vector2(-76, -80), Vector2(-66, -76)], { toenfarbe = TON.schnee, staerke = 0.85 })
	_strich(W.TOENUNG, 14, [Vector2(-40, 26), Vector2(-34, 38)], { toenfarbe = TON.moos, staerke = 0.6 })
	for i in 24: # Dunkler Saum am Fuss der Stadtmauer.
		var w := deg_to_rad(186.0 + i * 158.0 / 23.0)
		if absf(w - deg_to_rad(270.0)) > 0.12:
			_strich(W.TOENUNG, 5, [Vector2(24, -18) + Vector2.from_angle(w) * 30.0], { toenfarbe = TON.dunkel, staerke = 0.5 })


func _klebe_details() -> void:
	var t := TerrainWelt.new()
	t.merke_treffbar = true
	t.daten = d
	root.add_child(t)
	# Moos und Risse an der Innenseite der Stadtmauer, Schmutz an der Ziegelmauer.
	for i in 46:
		var w := deg_to_rad(randf_range(188.0, 342.0))
		if absf(w - deg_to_rad(270.0)) < 0.14:
			continue
		var aus := Vector3(cos(w), 0, sin(w))
		var hoch := randf_range(0.2, 1.1) if i % 3 else randf_range(1.2, 2.6)
		_klebe(t, "1_moos" if i % 3 else "2_risse", randf_range(0.8, 1.6), Vector3(24, hoch, -18) + aus * 24.0, aus)
	for i in 9:
		_klebe(t, "4_schmutz", randf_range(0.7, 1.2), Vector3(16, randf_range(0.2, 0.7), -30.5 + i * 0.9), Vector3.LEFT)
	_klebe(t, "2_risse", 1.3, Vector3(16, 0.9, -27.5), Vector3.LEFT)
	# Moos an der Klippe neben dem Wasserfall.
	for i in 22:
		_klebe(t, "1_moos", randf_range(1.4, 2.8), Vector3(randf_range(-72, -46), randf_range(0.6, 4.4), -28), Vector3.FORWARD)
	# Laub unter der Obstwiese, Pfuetzen auf der Strasse, Spuren am Strand.
	for i in 60:
		_klebe(t, "3_laub", randf_range(0.9, 1.6), Vector3(randf_range(-5, 17), 1.2, randf_range(2, 13)), Vector3.DOWN)
	for ort: Vector2 in [Vector2(25, 0), Vector2(29, 6), Vector2(23, -12), Vector2(28.5, 14), Vector2(31, -14), Vector2(27, 30)]:
		_klebe(t, "5_pfuetze", randf_range(1.6, 2.6), Vector3(ort.x, 6, ort.y), Vector3.DOWN)
	var pfad := Pinsel.verteile(_rund([Vector2(38, 52), Vector2(46, 55), Vector2(56, 54), Vector2(68, 56)]), 0.95)
	for i in range(1, pfad.size()):
		var weg := pfad[i] - pfad[i - 1]
		_klebe(t, "6_fussspuren", 0.95, Vector3(pfad[i].x, 6, pfad[i].y), Vector3.DOWN, Vector3(weg.x, 0, weg.y))
	# Eigenes Bild: Wegweiser-Pfeile auf der Ziegelmauer.
	var pfeil := TerrainAufkleberTyp.new()
	pfeil.name = "Pfeil (eigenes Bild)"
	pfeil.bilder = [_speichere_textur("pfeil", _male_pfeil())] as Array[Texture2D]
	pfeil.zufaellig_drehen = false
	ResourceSaver.save(pfeil, "res://beispiel/aufkleber_pfeil.tres")
	_klebe(t, "res://beispiel/aufkleber_pfeil.tres", 0.9, Vector3(14.5, 0.85, -25), Vector3.FORWARD)
	_klebe(t, "res://beispiel/aufkleber_pfeil.tres", 2.4, Vector3(24, 6, -8), Vector3.DOWN)
	root.remove_child(t)
	t.free()


func _klebe(t: TerrainWelt, typ: String, groesse: float, start: Vector3, richtung: Vector3, weg := Vector3.ZERO) -> void:
	var p := _neu(W.AUFKLEBER, groesse)
	p.aufkleber_typ = load(typ if typ.begins_with("res://") else "res://addons/terrain_editor/aufkleber/%s.tres" % typ)
	p.beginne(d, Vector2.ZERO)
	p.wuerfle_aufkleber()
	p.naechster_aufkleber.groesse = groesse
	p.klebe(t._aufkleber.taste_ab(start, richtung, 40.0), weg)
	p.beende()


func _male_pfeil() -> Image:
	var bild := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var p := Vector2(absf(x - 64.0), y)
			var spitze := p.y > 14 and p.y < 64 and p.x < (p.y - 14) * 0.95
			var schaft := p.y >= 60 and p.y < 114 and p.x < 16
			var abrieb := fmod(absf(sin(x * 12.9 + y * 78.2) * 43758.5), 1.0)
			if spitze or schaft:
				bild.set_pixel(x, y, Color(0.95, 0.93, 0.85, 0.92 if abrieb > 0.12 else 0.35))
	return bild


## Zweite Karte im Osten: erst nahtlos anschliessen, dann weiterbauen.
func _baue_nachbarn(erste: TerrainDaten) -> void:
	d.schliesse_an(TerrainDaten.Seite.WEST, erste, 16.0)
	for i in 30:
		var ort := Vector2(randf_range(-40, 90), randf_range(-94, -50))
		_strich(W.HOEHER, randf_range(18, 32), [ort, ort])
	for i in 3:
		_strich(W.GLAETTEN, 40, [Vector2(-30, -70), Vector2(20, -70), Vector2(80, -70)])
	_strich(W.MEER, 60, [Vector2(-84, 92), Vector2(-40, 94), Vector2(10, 86), Vector2(60, 92), Vector2(96, 96)], { tiefe = 24.0, tiefe_modus = Pinsel.Tiefe.NATUERLICH, schwankung = 0.3 })
	_strasse([Vector2(-96, -10), Vector2(-70, -12), Vector2(-30, -2), Vector2(10, -8), Vector2(50, 4), Vector2(96, 0)], B.PFLASTER, 4.0)
	_reihe("4_nadelbaum", [Vector2(-70, -60), Vector2(-20, -50), Vector2(40, -54), Vector2(90, -46)], 3.6, 4)
	_mauer("2a_steinmauer", _rund([Vector2(-66, -7), Vector2(-30, 3), Vector2(8, -3)]))
	_foliage([2, 1], 34, 0.5, [Vector2(-70, 16), Vector2(-30, 24), Vector2(10, 20)])
	_foliage([1, 3], 30, 0.5, [Vector2(-60, -30), Vector2(0, -28), Vector2(50, -24)])
	_strich(W.STREUEN, 40, [Vector2(-60, 30), Vector2(0, 34), Vector2(60, 30)], {
		staerke = 0.35, streu_typen = [load("res://addons/terrain_editor/objekte/8_steine.tres"), load("res://addons/terrain_editor/objekte/5_busch.tres")] as Array[TerrainObjektTyp] })
	_strich(W.ZONE, 40, [Vector2(-60, 24), Vector2(-20, 28)], { zone = load("res://beispiel/zone_wiese.tres") })


func _baue_aussehen() -> TerrainAussehen:
	var holz := TerrainBodenTyp.new()
	holz.name = "Holzweg (eigene Textur)"
	holz.textur = _speichere_textur("holzweg", _male_bretter())
	var a := TerrainAussehen.new()
	a.setze_eigenen(8, holz)
	TerrainWelt.merke_relief = true
	TerrainWelt._relief_von([8, holz.textur, null, null], a)
	TerrainWelt.merke_relief = false
	ResourceSaver.save(a, "res://beispiel/schau_aussehen.tres")
	return load("res://beispiel/schau_aussehen.tres")


func _speichere_textur(name_: String, bild: Image) -> Texture2D:
	bild.generate_mipmaps()
	var pfad := "res://beispiel/textur_%s.res" % name_
	ResourceSaver.save(ImageTexture.create_from_image(bild), pfad, ResourceSaver.FLAG_COMPRESS)
	return load(pfad)


func _male_bretter() -> Image:
	var bild := Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
	var maserung := FastNoiseLite.new()
	maserung.frequency = 0.02
	for y in 256:
		var brett := y / 32
		var ton := 0.9 + 0.2 * fmod(brett * 0.37, 1.0)
		for x in 256:
			# Kreisfoermig abtasten, damit sich die Maserung in x nahtlos wiederholt.
			var w := x * TAU / 256.0
			var n := maserung.get_noise_3d(cos(w) * 20.0, sin(w) * 20.0, y * 3.0)
			var f := Color(0.60, 0.42, 0.26) * (ton + n * 0.35)
			if y % 32 < 2 or (x + brett * 90) % 256 < 2:
				f = Color(0.24, 0.16, 0.10)
			bild.set_pixel(x, y, Color(f, 1.0))
	return bild


func _male_tulpe(farbe: Color) -> Image:
	var bild := Image.create_empty(128, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 128:
			var p := Vector2(x - 64, y)
			if y > 80 and absf(p.x) < 4.0:
				bild.set_pixel(x, y, Color(0.30, 0.55, 0.22))
			for s: float in [-1.0, 1.0]: # Zwei Blaetter.
				var b := Vector2(p.x * s - 8.0 - (256 - y) * 0.16, (y - 200) / 3.4)
				if b.length() < 13.0 and y > 150:
					bild.set_pixel(x, y, Color(0.26, 0.50, 0.20).lightened((256 - y) * 0.001))
			var k := Vector2(p.x / 34.0, (y - 58) / 46.0)
			if k.length() < 1.0 and (y > 40 or absf(fmod(absf(p.x) + 11.0, 22.0) - 11.0) < (y - 10) * 0.36):
				bild.set_pixel(x, y, farbe.darkened(0.25 * absf(k.x)).lightened(0.12 * (1.0 - absf(k.y))))
	return bild
