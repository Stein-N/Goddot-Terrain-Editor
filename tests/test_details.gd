extends "res://tests/test_terrain.gd"
## Prueft Aufkleber auf allen Oberflaechen und die Farbtoenung.
## Aufruf: godot --headless --fixed-fps 60 --path . --script res://tests/test_details.gd


func _laufe() -> void:
	_pruefe_toenung()
	await _pruefe_flaechen()
	_pruefe_kleben()
	_pruefe_typen()
	_pruefe_relief()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _punkt(d: TerrainDaten, ort: Vector2) -> int:
	return (roundi((ort.y + d.groesse * 0.5) * 2.0) * d.punkte() + roundi((ort.x + d.groesse * 0.5) * 2.0)) * 4


func _pruefe_toenung() -> void:
	print("Toenung")
	var d := TerrainDaten.neu(64)
	var p := _pinsel(W.TOENUNG, 5.0)
	p.staerke = 0.5
	p.toenfarbe = Color(1.0, 0.5, 0.0)
	var strich := _male(p, d, [Vector2.ZERO, Vector2.ZERO, Vector2(1, 0)])
	var i := _punkt(d, Vector2.ZERO)
	_pruefe(absi(d.toenung[i + 3] - 128) <= 1 and absi(d.toenung[i] - 128) <= 1 and absi(d.toenung[i + 1] - 64) <= 1, "Halbe Staerke faerbt halb, mehrfach malen haeuft sich nicht")
	_pruefe(d.toenung[_punkt(d, Vector2(0, 4.5)) + 3] < 40 and d.toenung[_punkt(d, Vector2(0, 7)) + 3] == 0, "Weicher Rand, ausserhalb nichts")
	d.schreibe(strich.vorher)
	_pruefe(d.toenung[i + 3] == 0, "Rueckgaengig")
	d.schreibe(strich.nachher)
	p.umkehren = true
	_male(p, d, [Vector2.ZERO])
	_pruefe(d.toenung[i + 3] == 0, "Umschalt nimmt die Farbe zurueck")
	# Eigenes Bild als Pinselform: links hell, rechts dunkel.
	var bild := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	bild.fill(Color.BLACK)
	bild.fill_rect(Rect2i(0, 0, 16, 32), Color.WHITE)
	p.umkehren = false
	p.staerke = 1.0
	p.form_bild = bild
	d = TerrainDaten.neu(64)
	_male(p, d, [Vector2.ZERO])
	_pruefe(d.toenung[_punkt(d, Vector2(-3, 0)) + 3] > 250 and d.toenung[_punkt(d, Vector2(3, 0)) + 3] == 0, "Eigenes Bild gibt die Pinselform vor")
	d.schreibe(d.in_groesse(128))
	_pruefe(d.ist_gueltig() and d.toenung[_punkt(d, Vector2(-3, 0)) + 3] > 250, "Kartengroesse aendern behaelt sie")
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	_pruefe(t._textur_toenung != null and t._textur_toenung.get_width() == d.punkte(), "Wird angezeigt")
	t.free()


func _welt(d: TerrainDaten) -> TerrainWelt:
	var t := TerrainWelt.new()
	t.merke_treffbar = true
	t.daten = d
	root.add_child(t)
	return t


func _pruefe_flaechen() -> void:
	print("Flaeche unter der Maus")
	var d := TerrainDaten.neu(64)
	_plateau(d, Vector2(-20, 0), 6.0)
	_ziehe(_reihe(_typ("2c_stadtmauer"), 1.0), d, Vector2(0, -8), Vector2(0, 8))
	_ziehe(_reihe(_typ("3_laubbaum"), 3.0), d, Vector2(15, 10), Vector2(15, 10.1))
	var t := _welt(d)
	var a := t._aufkleber
	var b := a.taste_ab(Vector3(8, 10, 0), Vector3.DOWN)
	_pruefe(b.boden and b.normale.is_equal_approx(Vector3.UP) and absf(b.ort.y) < 0.01, "Boden")
	b = a.taste_ab(Vector3(-5, 1.0, 0.1), Vector3.LEFT)
	_pruefe(b.boden and b.normale.x > 0.85 and absf(b.ort.y - 1.0) < 0.05, "Klippe, Flaeche zeigt zur Seite")
	b = a.taste_ab(Vector3(10, 1.5, 0.2), Vector3.LEFT)
	_pruefe(not b.boden and not b.fremd and b.normale.x > 0.95 and absf(b.ort.x - 0.4) < 0.1, "Mauer von rechts")
	b = a.taste_ab(Vector3(-5, 1.5, 0.2), Vector3.RIGHT)
	_pruefe(b.normale.x < -0.95 and absf(b.ort.x + 0.4) < 0.1, "Mauer von links")
	var baum := Vector2(d.objekte[1][0], d.objekte[1][1])
	b = a.taste_ab(Vector3(baum.x, 1.0, baum.y + 6), Vector3.FORWARD)
	_pruefe(not b.boden and b.ort.distance_to(Vector3(baum.x, 1.0, baum.y)) < 0.5, "Baumstamm")
	_pruefe(a.taste_ab(Vector3(0, 5, 0), Vector3.UP).is_empty(), "Himmel trifft nichts")
	var haus := StaticBody3D.new()
	var form := CollisionShape3D.new()
	form.shape = BoxShape3D.new()
	(form.shape as BoxShape3D).size = Vector3(4, 4, 4)
	haus.add_child(form)
	haus.position = Vector3(20, 2, -15)
	root.add_child(haus)
	for i in 3:
		await physics_frame
	b = a.taste_ab(Vector3(20, 2, 0), Vector3.FORWARD)
	_pruefe(b.fremd and b.normale.is_equal_approx(Vector3.BACK) and absf(b.ort.z + 13.0) < 0.05, "Eigenes Modell in der Szene, z. B. ein Haus")
	b = a.taste_ab(Vector3(10, 1.5, 0.2), Vector3.LEFT)
	_pruefe(not b.fremd, "Die eigene Mauer gilt nicht als fremd")
	haus.free()
	t.free()


func _aufkleber_typ(name_: String) -> TerrainAufkleberTyp:
	return load("res://addons/terrain_editor/aufkleber/%s.tres" % name_)


func _kleber(typ: TerrainAufkleberTyp, groesse: float) -> Pinsel:
	var p := _pinsel(W.AUFKLEBER, groesse * 0.5)
	p.aufkleber_typ = typ
	p.wuerfle_aufkleber()
	return p


func _decals(t: TerrainWelt) -> Array:
	return t._aufkleber.get_children().filter(func(k: Node) -> bool: return k is Decal and not k.is_queued_for_deletion())


func _pruefe_kleben() -> void:
	print("Kleben")
	var d := TerrainDaten.neu(64)
	_ziehe(_reihe(_typ("2c_stadtmauer"), 1.0), d, Vector2(0, -8), Vector2(0, 8))
	var t := _welt(d)
	var spur := _aufkleber_typ("6_fussspuren")
	var p := _kleber(spur, 1.0)
	p.beginne(d, Vector2.ZERO)
	for i in 5:
		p.klebe(t._aufkleber.taste_ab(Vector3(10 + i, 5, 10), Vector3.DOWN), Vector3.RIGHT)
	p.klebe(t._aufkleber.taste_ab(Vector3(10.1, 5, 10), Vector3.DOWN), Vector3.RIGHT)
	var strich := p.beende()
	t.aktualisiere(p.bereich, p.ebenen)
	var k := _decals(t)
	_pruefe(k.size() == 5, "Spur aus fuenf Aufklebern, nichts doppelt")
	_pruefe((-k[0].basis.z).dot(Vector3.RIGHT) > 0.99 and k[0].basis.y.dot(Vector3.UP) > 0.99, "Fussspuren zeigen in Laufrichtung")
	_pruefe(k[0].cull_mask == TerrainWelt.Aufkleber.EBENE and t._kacheln[0].layers & TerrainWelt.Aufkleber.EBENE, "Wirkt auf das Gelaende, nicht auf Figuren")
	for i in 4:
		_male(_pinsel(W.HOEHER, 6.0), d, [Vector2(12, 10), Vector2(12, 10)])
	t.aktualisiere(d.alles(), TerrainDaten.Ebene.HOEHE)
	_pruefe(d.hoehe_bei(Vector2(12, 10)) > 1.0 and absf(_decals(t)[2].position.y - d.hoehe_bei(Vector2(12, 10))) < 0.01, "Hebt man den Boden an, geht der Aufkleber mit")

	var moos := _aufkleber_typ("1_moos")
	p = _kleber(moos, 1.0)
	p.naechster_aufkleber.drehung = 0.0
	p.beginne(d, Vector2.ZERO)
	p.klebe(t._aufkleber.taste_ab(Vector3(10, 2, 0.3), Vector3.LEFT))
	p.beende()
	t.aktualisiere(p.bereich, p.ebenen)
	var wand: Decal = _decals(t)[-1]
	_pruefe(wand.basis.y.dot(Vector3.RIGHT) > 0.99 and (-wand.basis.z).dot(Vector3.UP) > 0.99, "An der Mauer steht das Bild aufrecht")
	_pruefe(wand.size.y * 0.5 < 0.8, "und reicht nicht durch sie hindurch")
	_pruefe(d.aufkleber_typen.size() == 2, "Zwei Typen")

	p = _kleber(moos, 0.5)
	p.streuung = 3.0
	p.taster = t._aufkleber.taste_ab
	p.beginne(d, Vector2.ZERO)
	for i in 40:
		p.klebe(t._aufkleber.taste_ab(Vector3(-12, 5, 0), Vector3.DOWN))
	p.beende()
	var l := d.aufkleber[1]
	var weit := 0.0
	for i in range(TerrainDaten.AUFKLEBER_SCHRITT, l.size(), TerrainDaten.AUFKLEBER_SCHRITT):
		weit = maxf(weit, Vector2(l[i] + 12.0, l[i + 2]).length())
	_pruefe(l.size() / TerrainDaten.AUFKLEBER_SCHRITT > 20 and weit > 1.5 and weit <= 3.01, "Streuung verteilt sie im Umkreis (%.1f m)" % weit)

	var vorher := d.aufkleber[0].size()
	p.beginne(d, Vector2.ZERO)
	p.reisse_ab(Vector3(-12, 0, 0), 4.0, moos)
	p.beende()
	_pruefe(d.aufkleber[1].size() == TerrainDaten.AUFKLEBER_SCHRITT and d.aufkleber[0].size() == vorher, "Umschalt entfernt nur den gewaehlten Typ im Umkreis")
	_male(_pinsel(W.RADIERER, 12.0), d, [Vector2(8, 5)])
	_pruefe(d.aufkleber[0].is_empty() and d.aufkleber[1].is_empty(), "Der Radierer entfernt alle")
	d.schreibe(strich.nachher)
	_pruefe(d.aufkleber.size() == 1 and d.aufkleber[0].size() == vorher, "Wiederholen holt die Spur zurueck")
	d.schreibe(strich.vorher)
	_pruefe(d.aufkleber.is_empty() and d.ist_gueltig(), "Rueckgaengig bis zum Anfang")
	t.free()


func _pruefe_typen() -> void:
	print("Mitgelieferte und eigene Bilder")
	for datei in DirAccess.get_files_at("res://addons/terrain_editor/aufkleber"):
		if datei.get_extension() == "tres":
			var typ: TerrainAufkleberTyp = load("res://addons/terrain_editor/aufkleber/" + datei)
			_pruefe(typ.bilder.size() > 0 and typ.bilder.all(func(b: Texture2D) -> bool: return b != null and b.get_width() == 256), "%s hat %d Bilder" % [typ.name, typ.bilder.size()])
	var bild := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
	bild.fill(Color.RED)
	var eigen := TerrainAufkleberTyp.new()
	eigen.bilder = [ImageTexture.create_from_image(bild)] as Array[Texture2D]
	var decal := Decal.new()
	TerrainWelt.Aufkleber.richte_ein(decal, eigen, 7, Vector3.ZERO, Vector3.UP, 0.0, 2.0, true)
	_pruefe(is_equal_approx(decal.size.x, 2.0) and is_equal_approx(decal.size.z, 1.0), "Eigenes Bild behaelt sein Seitenverhaeltnis")
	_pruefe(decal.cull_mask == TerrainWelt.Aufkleber.ALLE_EBENEN, "Auf fremden Modellen wirkt es ueberall")
	decal.free()
	var d := TerrainDaten.neu(64)
	var p := _kleber(eigen, 1.0)
	p.beginne(d, Vector2.ZERO)
	p.klebe({ ort = Vector3(20, 0, 20), normale = Vector3.UP, boden = true, fremd = false })
	p.beende()
	d.schreibe(d.in_groesse(128))
	var pfad := "user://test_details.res"
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	var e: TerrainDaten = ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE)
	_pruefe(e.ist_gueltig() and e.aufkleber == d.aufkleber and e.aufkleber[0].size() == TerrainDaten.AUFKLEBER_SCHRITT, "Groesse aendern, speichern und laden")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pfad))


func _pruefe_relief() -> void:
	print("Normal Maps und Parallax")
	const Relief := preload("res://addons/terrain_editor/terrain_relief.gd")
	# Eine einzelne Beule: links davon neigt sich die Flaeche nach links, oben nach oben.
	var n := 64
	var h := PackedFloat32Array()
	h.resize(n * n)
	for i in n * n:
		h[i] = exp(-Vector2(i % n - 32, i / n - 32).length_squared() / 60.0)
	var b := Relief.aus_hoehen(h, 12.0)
	_pruefe(b.get_pixel(24, 32).r < 0.4 and b.get_pixel(40, 32).r > 0.6, "Neigung stimmt links und rechts")
	_pruefe(b.get_pixel(32, 24).g > 0.6 and b.get_pixel(32, 40).g < 0.4, "und oben und unten (OpenGL-Format)")
	_pruefe(b.get_pixel(32, 32).b > 0.99 and absf(b.get_pixel(32, 32).r - 0.5) < 0.02, "Hoehe steht in Blau")
	var karte: Relief = load("res://addons/terrain_editor/boeden/relief.res")
	var gut := 0
	for i in 8:
		var bild := karte.lies(i)
		if bild and bild.get_size() == Vector2i(512, 512) and bild.has_mipmaps():
			gut += 1
	_pruefe(gut == 8, "Alle acht Boeden haben ein Relief")
	var naht := 0.0
	for i in 8:
		var bild := karte.lies(i)
		var rand := 0.0
		var innen := 0.0
		for y in 512:
			rand += absf(bild.get_pixel(511, y).b - bild.get_pixel(0, y).b) / 512.0
			innen += absf(bild.get_pixel(255, y).b - bild.get_pixel(256, y).b) / 512.0
		naht = maxf(naht, rand - innen * 2.0)
	_pruefe(naht < 0.02, "und kachelt ohne Naht (%.3f)" % naht)

	var t := TerrainWelt.new()
	t.daten = TerrainDaten.neu(64)
	var a := TerrainAussehen.new()
	t.aussehen = a
	root.add_child(t)
	var lagen: PackedInt32Array = t._material.get_shader_parameter(&"relief_lagen")
	_pruefe(lagen[5] == 5 and lagen[8] == -1, "Mitgelieferte Boeden nutzen es sofort")
	var bild := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	bild.fill_rect(Rect2i(0, 0, 32, 64), Color.WHITE)
	var typ := TerrainBodenTyp.new()
	typ.textur = ImageTexture.create_from_image(bild)
	a.setze_eigenen(9, typ)
	_pruefe(t._material.get_shader_parameter(&"relief").get_layers() == 8, "Eine eigene Textur wird erst geladen, wenn sie gemalt ist")
	var maler := _pinsel(W.BODEN, 3.0)
	maler.boden = 9
	t.wende_an(_male(maler, t.daten, [Vector2.ZERO]).nachher)
	lagen = t._material.get_shader_parameter(&"relief_lagen")
	var ebenen: Texture2DArray = t._material.get_shader_parameter(&"relief")
	_pruefe(lagen[t._plaetze.find(9)] == 8 and ebenen.get_layers() == 9, "Eine eigene Textur bekommt ihre eigene Lage")
	a.setze(9, &"relief", 0.0)
	a.setze(3, &"relief", 2.0)
	lagen = t._material.get_shader_parameter(&"relief_lagen")
	var tiefen: PackedFloat32Array = t._material.get_shader_parameter(&"relief_tiefen")
	_pruefe(lagen[9] == -1 and is_equal_approx(tiefen[3], TerrainWelt.BODEN_TIEFEN[3] * 2.0), "Staerke je Boden einstellbar, 0 ist glatt")
	t.parallax = false
	_pruefe(t._material.get_shader_parameter(&"parallax_weite") == 0.0 and t._material.get_shader_parameter(&"relief") != null, "Parallax einzeln abschaltbar")
	t.relief = false
	_pruefe(t._material.get_shader_parameter(&"relief_lagen")[5] == -1, "Relief ganz abschaltbar")
	a.setze(5, &"textursatz", { textur = typ.textur, normalbild = typ.textur, hoehenbild = null })
	_pruefe(a.lies(5, &"textur") == typ.textur and a.lies(5, &"normalbild") == typ.textur, "Textur und Normal Map lassen sich zusammen setzen")
	t.free()
	for name_: String in ["1_moos", "2_risse", "3_laub", "6_fussspuren"]:
		if _aufkleber_typ(name_).normalbilder.size() != _aufkleber_typ(name_).bilder.size():
			_pruefe(false, "Normal Maps fuer Aufkleber " + name_)
	_pruefe(_aufkleber_typ("5_pfuetze").normalbilder.is_empty(), "Aufkleber haben Normal Maps, die Pfuetze bleibt glatt")
