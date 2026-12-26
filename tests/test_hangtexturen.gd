extends "res://tests/test_terrain.gd"
## Prueft die waehlbaren Texturen fuer Abhaenge: malen, Standard, eigene, Speichern und was beim Shader ankommt.
## Aufruf: godot --headless --path . --script res://tests/test_hangtexturen.gd


func _laufe() -> void:
	_pruefe_dateien()
	_pruefe_malen()
	_pruefe_karte()
	_pruefe_aussehen()
	await _pruefe_shader()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _maler(art: int, radius := 5.0, umkehren := false) -> Pinsel:
	var p := _pinsel(W.HANG, radius)
	p.hang = Pinsel.Hang.TEXTUR
	p.hang_textur = art
	p.umkehren = umkehren
	return p


func _pruefe_dateien() -> void:
	print("Mitgelieferte Texturen")
	var relief: Resource = load("res://addons/terrain_editor/boeden/hang_relief.res")
	var boeden: Resource = load("res://addons/terrain_editor/boeden/relief.res")
	for art in TerrainAussehen.HANGARTEN.size():
		var mit := TerrainAussehen.HANGARTEN[art]
		var t: Texture2D = load("res://addons/terrain_editor/boeden/%s.res" % ("fels" if art == 0 else "hang_" + mit.datei))
		var bild := t.get_image()
		if bild.is_compressed():
			bild.decompress()
		bild = bild.duplicate()
		bild.clear_mipmaps()
		bild.convert(Image.FORMAT_RGB8)
		# Kachelbar: Der Sprung ueber den Rand kommt so auch mitten im Bild vor.
		var grau := bild.duplicate() as Image
		grau.convert(Image.FORMAT_L8)
		var d := grau.get_data()
		var n := bild.get_width()
		var naht := false
		for quer: bool in [false, true]:
			var sprung := func(s: int) -> int:
				var summe := 0
				for i in range(0, n, 4):
					summe += absi(d[s * n + i] - d[(s + 1) % n * n + i]) if quer else absi(d[i * n + s] - d[i * n + (s + 1) % n])
				return summe
			var hoechster := 0
			for s in range(7, n - 7, 6):
				hoechster = maxi(hoechster, sprung.call(s))
			naht = naht or sprung.call(n - 1) > hoechster * 1.25
		var klein := bild.duplicate() as Image
		klein.resize(8, 8, Image.INTERPOLATE_BILINEAR)
		var mittel := Vector3.ZERO
		for i in 64:
			var c := klein.get_pixel(i % 8, i / 8)
			mittel += Vector3(c.r, c.g, c.b) / 64.0
		var soll := Vector3(mit.farbe.r, mit.farbe.g, mit.farbe.b)
		var karte: Image = boeden.lies(TerrainDaten.Boden.FELS) if art == 0 else relief.lies(art)
		_pruefe(not naht and mittel.distance_to(soll) < 0.05 and karte != null, "%s: kachelt, Farbe stimmt (%.3f daneben), mit Relief" % [mit.name, mittel.distance_to(soll)])


func _pruefe_malen() -> void:
	print("Malen")
	var d := TerrainDaten.neu(64)
	_pruefe(d.hangart_bei(Vector2.ZERO) == -1 and d.hang_art.is_empty(), "Ohne Malen gilt der Standard und kostet keinen Speicher")
	var hoehen := d.hoehen.duplicate()
	var strich := _male(_maler(2), d, [Vector2.ZERO])
	_pruefe(d.hangart_bei(Vector2.ZERO) == 2 and d.hangart_bei(Vector2(10, 0)) == -1 and d.hoehen == hoehen, "Schiefer gemalt, die Form bleibt")
	d.schreibe(strich.vorher)
	_pruefe(d.hangart_bei(Vector2.ZERO) == -1, "Rueckgaengig")
	d.schreibe(strich.nachher)
	_pruefe(d.hangart_bei(Vector2.ZERO) == 2, "Wiederholen")
	_male(_maler(0), d, [Vector2(3, 0)])
	_pruefe(d.hangart_bei(Vector2(3, 0)) == 0 and d.hangart_bei(Vector2(-4, 0)) == 2, "Auch die Bergwand laesst sich fest malen")
	_male(_maler(2, 2.0, true), d, [Vector2(-3, 0)])
	_pruefe(d.hangart_bei(Vector2(-3, 0)) == -1, "Umschalt: zurueck zum Standard")
	var p := _pinsel(W.RADIERER, 8.0)
	_male(p, d, [Vector2.ZERO])
	var vorher := d.hangart_bei(Vector2(3, 0))
	p.auch_boden = true
	_male(p, d, [Vector2.ZERO])
	_pruefe(vorher == 0 and d.hangart_bei(Vector2(3, 0)) == -1, "Der Radierer nimmt sie nur mit, wenn er auch den Boden radiert")


func _pruefe_karte() -> void:
	print("Karte")
	var d := TerrainDaten.neu(64)
	_male(_maler(4), d, [Vector2(30, 0)])
	var pfad := "user://test_hangtexturen.res"
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	var neu := ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainDaten
	DirAccess.remove_absolute(pfad)
	_pruefe(neu.ist_gueltig() and neu.hang_art == d.hang_art, "Speichern und laden")
	var nachbar := TerrainDaten.neu(64)
	nachbar.schliesse_an(TerrainDaten.Seite.WEST, d, 8.0)
	_pruefe(nachbar.hangart_bei(Vector2(-32, 0)) == 4 and nachbar.hangart_bei(Vector2(0, 0)) == -1, "Laeuft beim Anschliessen ueber die Grenze weiter")
	d.schreibe(d.in_groesse(128))
	_pruefe(d.ist_gueltig() and d.hangart_bei(Vector2(30, 0)) == 4, "Kartengroesse aendern behaelt sie")
	_pruefe((load("res://beispiel/beispiel_karte.res") as TerrainDaten).ist_gueltig(), "Karten aus Version 1.0.0 laden weiter")


func _pruefe_aussehen() -> void:
	print("Aussehen")
	var a := TerrainAussehen.new()
	_pruefe(a.hang_standard == 0 and a.haenge().size() == 8 and a.hang_name(0) == "Bergwand", "Ab Werk ist es die Bergwand")
	var typ := TerrainBodenTyp.new()
	typ.name = "Lava"
	a.setze_eigenen(TerrainAussehen.HANG + 1, typ)
	_pruefe(a.haenge() == PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7, 9]) and a.hang_name(9) == "Lava" and a.freier_hang() == TerrainAussehen.HANG and a.eigene.is_empty(), "Eigene haben eigene Plaetze, die Boeden bleiben unberuehrt")
	var gemeldet := [0]
	a.changed.connect(func() -> void: gemeldet[0] += 1)
	a.setze(TerrainAussehen.HANG + 1, &"groesse", 7.0)
	a.setze(TerrainDaten.Boden.FELS, &"hang_standard", 9)
	_pruefe(typ.groesse == 7.0 and a.lies(TerrainDaten.Boden.FELS, &"hang_standard") == 9 and gemeldet[0] >= 2, "Aenderungen kommen an")
	a.setze_eigenen(TerrainAussehen.HANG + 1, null)
	_pruefe(a.haenge().size() == 8 and a.hang_name(9) == "Bergwand", "Entfernt")


func _pruefe_shader() -> void:
	print("In der Szene")
	var a := TerrainAussehen.new()
	var t := TerrainWelt.new()
	t.aussehen = a
	t.daten = TerrainDaten.neu(64)
	root.add_child(t)
	var lies := func(was: StringName) -> Variant: return t._material.get_shader_parameter(was)
	_pruefe(lies.call(&"hang_lagen")[0] == -1 and lies.call(&"hangtexturen") == null and "#define HANGKARTE 0" in t._material.shader.code, "Ohne Auswahl wird nichts zusaetzlich geladen")
	_pruefe(t.fels_bei(Vector3.ZERO) == &"Bergwand", "Im Spiel abfragbar")
	t.wende_an(_male(_maler(2), t.daten, [Vector2.ZERO]).nachher)
	var ebenen: Texture2DArray = lies.call(&"hangtexturen")
	_pruefe(lies.call(&"hang_lagen")[3] == 0 and ebenen.get_layers() == 1 and "#define HANGKARTE 1" in t._material.shader.code and t.fels_bei(Vector3.ZERO) == &"Schiefer", "Gemalter Schiefer wird nachgeladen, sonst nichts")
	a.hang_standard = 1
	_pruefe(lies.call(&"hang_lagen")[0] >= 0 and lies.call(&"hangtexturen").get_layers() == 2 and t.fels_bei(Vector3(20, 0, 20)) == &"Schichtfels" and t.fels_bei(Vector3.ZERO) == &"Schiefer", "Neuer Standard gilt ueberall, wo nichts gemalt ist")
	_pruefe(lies.call(&"hang_relief_lagen")[0] >= 8 and lies.call(&"hang_relief_lagen")[3] >= 8 and lies.call(&"hang_relief_lagen")[0] != lies.call(&"hang_relief_lagen")[3], "Jede mit eigenem Relief")
	var bild := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	bild.fill(Color(0.8, 0.2, 0.1))
	var typ := TerrainBodenTyp.new()
	typ.name = "Lava"
	typ.textur = ImageTexture.create_from_image(bild)
	typ.groesse = 7.0
	a.setze_eigenen(TerrainAussehen.HANG, typ)
	t.wende_an(_male(_maler(8), t.daten, [Vector2(10, 0)]).nachher)
	_pruefe(lies.call(&"hang_lagen")[9] >= 0 and lies.call(&"hang_kacheln")[9] == 7.0 and t.fels_bei(Vector3(10, 0, 0)) == &"Lava", "Eigene Textur")
	typ.textur = null
	_pruefe(lies.call(&"hang_lagen")[9] == -2, "Ohne Textur zaehlt ihre Farbe")
	a.setze_eigenen(TerrainAussehen.HANG, null)
	_pruefe(t.fels_bei(Vector3(10, 0, 0)) == &"Schichtfels" and lies.call(&"hang_lagen")[9] == lies.call(&"hang_lagen")[0], "Entfernte eigene Textur: wieder der Standard")
	var start := Time.get_ticks_usec()
	t.vorschau(t.daten.bereich_um(Vector2.ZERO, 5.0), TerrainDaten.Ebene.BODEN)
	print("  Vorschau eines Abdrucks: %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	t.free()
	await process_frame
