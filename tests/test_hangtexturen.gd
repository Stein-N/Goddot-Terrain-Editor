extends "res://tests/test_terrain.gd"
## Prueft Abhaenge: finden, ganz umtexturieren, bemalen, Standard, eigene, Speichern und was beim Shader ankommt.
## Aufruf: godot --headless --path . --script res://tests/test_hangtexturen.gd


func _laufe() -> void:
	_pruefe_dateien()
	_pruefe_finden()
	_pruefe_setzen()
	_pruefe_wachsen()
	_pruefe_bemalen()
	_pruefe_karte()
	_pruefe_aussehen()
	await _pruefe_shader()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


const Haenge := preload("res://addons/terrain_editor/terrain_haenge.gd")
const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")


## Zwei Plateaus mit steilem Rand, das im Nordwesten groesser und hoeher.
func _landschaft(kante := 64) -> TerrainDaten:
	var d := TerrainDaten.neu(kante)
	for fall: Array in [[Vector2(-15, -15), 9.0, 6.0], [Vector2(16, 14), 5.0, 3.0]]:
		var p := _pinsel(W.PLATEAU, fall[1])
		p.stufe = fall[2]
		_male(p, d, [fall[0]])
	return d


## Gibt dem Abhang an diesem Ort eine Textur.
func _faerbe(d: TerrainDaten, ort: Vector2, art: int) -> Dictionary:
	var h := Haenge.new(d)
	return h.setze(d, h.bei(ort), art)


const RAND_A := Vector2(-15, -5.7) ## Auf dem Rand des grossen Plateaus.
const RAND_B := Vector2(16, 19.3) ## Und auf dem des kleinen.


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


func _pruefe_finden() -> void:
	print("Abhaenge finden")
	var d := _landschaft()
	var h := Haenge.new(d)
	_pruefe(h.liste.size() == 2 and h.liste[0].punkte > h.liste[1].punkte, "Zwei Plateaus haben zwei Abhaenge, der groessere zuerst (%d und %d Punkte)" % [h.liste[0].punkte, h.liste[1].punkte])
	_pruefe(h.bei(RAND_A) == 0 and h.bei(RAND_B) == 1 and h.bei(Vector2(0, 0)) == -1 and h.bei(Vector2(-15, -15)) == -1 and h.bei(Vector2(99, 0)) == -1, "Am Ort zu finden, oben und in der Ebene ist keiner")
	_pruefe(h.gegend(0) == "Nordwesten" and h.gegend(1) == "Südosten" and absf(h.liste[0].hoch - h.liste[0].tief - 6.0) < 1.5, "Mit Himmelsrichtung und Hoehe (%s, %.1f m)" % [h.gegend(0), h.liste[0].hoch - h.liste[0].tief])
	_pruefe(h.bei(h.liste[0].stelle) == 0 and h.bei(h.liste[1].stelle) == 1, "Die gemerkte Stelle liegt darauf")
	var umriss := h.umriss(1)
	_pruefe(umriss.count(1) > 20 and umriss.count(1) < Array(h.nummern).count(2) / 2, "Der Umriss laesst innen frei (%d von %d Punkten)" % [umriss.count(1), Array(h.nummern).count(2)])
	_pruefe(Haenge.new(TerrainDaten.neu(64)).liste.is_empty() and Haenge.new(d, 90.0).liste.is_empty(), "Flaches Land und ausgeschalteter Fels haben keine")
	var p := _pinsel(W.BODEN, 4.0)
	p.boden = B.FELS
	_male(p, d, [Vector2(20, -20)])
	h = Haenge.new(d)
	_pruefe(h.liste.size() == 3 and h.bei(Vector2(20, -20)) >= 0, "Gemalter Fels zaehlt auch")
	var gross := TerrainDaten.neu(256)
	for i in gross.hoehen.size():
		gross.hoehen[i] = 14.0 * sin((i % 513) * 0.05) * cos((i / 513) * 0.06)
	var start := Time.get_ticks_msec()
	h = Haenge.new(gross)
	print("  Groesste Karte mit %d Abhaengen: %d ms" % [h.liste.size(), Time.get_ticks_msec() - start])


func _pruefe_setzen() -> void:
	print("Ganze Abhaenge")
	var d := _landschaft()
	_pruefe(d.hangart_bei(RAND_A) == -1 and d.hang_art.is_empty(), "Ohne Auswahl gilt der Standard und kostet keinen Speicher")
	var hoehen := d.hoehen.duplicate()
	var h := Haenge.new(d)
	var strich := h.setze(d, h.bei(RAND_A), 2)
	var ringsum := true
	for i in 24:
		ringsum = ringsum and d.hangart_bei(Vector2(-15, -15) + Vector2.from_angle(i * TAU / 24.0) * 9.3) == 2
	_pruefe(ringsum and d.hoehen == hoehen, "Ein Klick gibt dem ganzen Abhang ringsum Schiefer, die Form bleibt")
	_pruefe(d.hangart_bei(RAND_B) == -1 and h.liste[0].art == 2, "Der andere behaelt seine Textur")
	d.schreibe(strich.vorher)
	_pruefe(d.hangart_bei(RAND_A) == -1, "Rueckgaengig")
	d.schreibe(strich.nachher)
	_pruefe(d.hangart_bei(RAND_A) == 2 and Haenge.new(d).liste[0].art == 2, "Wiederholen")
	_pruefe(h.setze(d, 0, 2).is_empty() and h.setze(d, -1, 3).is_empty() and h.setze(d, 7, 3).is_empty(), "Noch einmal dieselbe oder keiner gewaehlt: nichts zu tun")
	h.setze(d, 0, 0)
	_pruefe(d.hangart_bei(RAND_A) == 0, "Auch die Bergwand laesst sich fest waehlen")
	h.setze(d, 0, -1)
	_pruefe(d.hangart_bei(RAND_A) == -1, "Zurueck zum Standard")
	# Aeltere Karten hatten mehrere Texturen auf einem Abhang.
	d.hang_art[d._naechster_punkt(RAND_A)] = 5
	h = Haenge.new(d)
	_pruefe(h.liste[0].gemischt and h.liste[0].art == -1, "Gemischte werden erkannt")
	h.setze(d, 0, 3)
	_pruefe(d.hangart_bei(RAND_A) == 3 and not Haenge.new(d).liste[0].gemischt, "Und beim naechsten Waehlen einheitlich")
	# Linien aendern und zuruecknehmen darf Texturen nicht loeschen.
	var weg := _pinsel(W.STRASSE, 1.5)
	weg.boden = B.PFLASTER
	_ziehe(weg, d, Vector2(-28, -3), Vector2(0, -3))
	var e := Linien.aendere(d, 0, null)
	d.schreibe(e.vorher)
	_pruefe(d.hangart_bei(RAND_A) == 3, "Rueckgaengig bei einer Strasse daneben laesst die Textur stehen")


func _pruefe_wachsen() -> void:
	print("Abhaenge, die groesser werden")
	var d := _landschaft()
	_faerbe(d, RAND_A, 2)
	var p := _pinsel(W.PLATEAU, 7.0)
	p.stufe = 6.0
	p.beginne(d, Vector2(-15, -15))
	p._ziel_hoehe = 6.0
	p.tupfe(Vector2(-4, -15))
	var strich := p.beende()
	_pruefe(Haenge.new(d).bei(Vector2(-4, -7.7)) == 0 and d.hangart_bei(Vector2(-4, -7.7)) == 2 and d.hangart_bei(Vector2(3.3, -15)) == 2, "Der neue Teil bekommt dieselbe Textur")
	_pruefe(d.hangart_bei(RAND_B) == -1, "Der andere Abhang nicht")
	d.schreibe(strich.vorher)
	_pruefe(d.hangart_bei(Vector2(3.3, -15)) == -1 and d.hangart_bei(RAND_A) == 2, "Rueckgaengig nimmt auch das zurueck")


func _pruefe_bemalen() -> void:
	print("Feinheiten malen")
	var d := _landschaft()
	_faerbe(d, RAND_A, 2)
	var p := _pinsel(W.BODEN, 1.5)
	p.boden = B.WALDBODEN
	var strich := _male(p, d, [RAND_A])
	var i := d._naechster_punkt(RAND_A)
	_pruefe(d.hang_deckung[i] == 255 and d.boden_bei(RAND_A) == B.WALDBODEN and d.hangart_bei(RAND_A) == 2, "Gemalter Waldboden bedeckt den Fels, seine Textur bleibt")
	_pruefe(d.hang_deckung[d._naechster_punkt(Vector2(-24.3, -15))] == 0, "Sonst zeigt sich weiter Fels")
	d.schreibe(strich.vorher)
	_pruefe(d.hang_deckung.count(0) == d.hang_deckung.size() and d.boden_bei(RAND_A) == B.WIESE, "Rueckgaengig")
	p.staerke = 0.5
	_male(p, d, [RAND_A])
	_pruefe(absi(d.hang_deckung[i] - 128) < 3 and d.boden_a[i * 4 + 3] == 255, "Halbe Staerke deckt halb, darunter kommt keine Wiese durch (%d, %d)" % [d.hang_deckung[i], d.boden_a[i * 4 + 3]])
	p.staerke = 1.0
	p.umkehren = true
	_male(p, d, [RAND_A])
	_pruefe(d.hang_deckung[i] == 0, "Umschalt legt den Fels wieder frei")
	p.umkehren = false
	_male(p, d, [RAND_A])
	p.boden = B.FELS
	_male(p, d, [RAND_A])
	_pruefe(d.hang_deckung[i] == 0, "Fels malen auch")
	p.boden = B.ERDE
	_male(p, d, [Vector2.ZERO])
	_pruefe(d.hang_deckung[d._naechster_punkt(Vector2.ZERO)] == 0, "In der Ebene merkt sich nichts eine Deckung")
	var huegel := _pinsel(W.PLATEAU, 3.0)
	huegel.stufe = 4.0
	_male(huegel, d, [Vector2(1.5, 0)])
	_pruefe(d.hang_deckung[d._naechster_punkt(Vector2(-1.5, 0))] == 0, "Wird bemalter Boden spaeter steil, zeigt er wie bisher Fels")
	_male(_pinsel(W.BODEN, 1.5), d, [RAND_A])
	var weg := _pinsel(W.RADIERER, 3.0)
	_male(weg, d, [RAND_A])
	var davor := d.hang_deckung[i]
	weg.auch_boden = true
	_male(weg, d, [RAND_A])
	_pruefe(davor == 255 and d.hang_deckung[i] == 0 and d.hangart_bei(RAND_A) == 2, "Der Radierer nimmt Gemaltes nur mit dem Boden, die Textur des Abhangs nie")


func _pruefe_karte() -> void:
	print("Karte")
	var d := TerrainDaten.neu(64)
	var p := _pinsel(W.PLATEAU, 6.0)
	p.stufe = 4.0
	_male(p, d, [Vector2(32, 0)])
	const AM_RAND := Vector2(30, 6)
	_faerbe(d, AM_RAND, 4)
	_male(_pinsel(W.BODEN, 2.0), d, [Vector2(32, 6)])
	var pfad := "user://test_hangtexturen.res"
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	var neu := ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainDaten
	DirAccess.remove_absolute(pfad)
	_pruefe(neu.ist_gueltig() and neu.hang_art == d.hang_art and neu.hang_deckung == d.hang_deckung and neu.hang_deckung.count(255) > 3, "Speichern und laden")
	var nachbar := TerrainDaten.neu(64)
	nachbar.schliesse_an(TerrainDaten.Seite.WEST, d, 8.0)
	_pruefe(nachbar.hangart_bei(Vector2(-32, 6)) == 4 and nachbar.hangart_bei(Vector2(0, 0)) == -1 and nachbar.hang_deckung[nachbar._naechster_punkt(Vector2(-32, 6))] == 255, "Laeuft beim Anschliessen ueber die Grenze weiter")
	d.schreibe(d.in_groesse(128))
	_pruefe(d.ist_gueltig() and d.hangart_bei(AM_RAND) == 4 and d.hang_deckung[d._naechster_punkt(Vector2(32, 6))] == 255, "Kartengroesse aendern behaelt sie")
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
	t.daten = _landschaft()
	root.add_child(t)
	const HIER := Vector3(-15, 0, -5.7)
	const DORT := Vector3(16, 0, 19.3)
	var lies := func(was: StringName) -> Variant: return t._material.get_shader_parameter(was)
	_pruefe(lies.call(&"hang_lagen")[0] == -1 and lies.call(&"hangtexturen") == null and "#define HANGKARTE 0" in t._material.shader.code, "Ohne Auswahl wird nichts zusaetzlich geladen")
	_pruefe(t.fels_bei(HIER) == &"Bergwand", "Im Spiel abfragbar")
	t.wende_an(_faerbe(t.daten, RAND_A, 2).nachher)
	var ebenen: Texture2DArray = lies.call(&"hangtexturen")
	_pruefe(lies.call(&"hang_lagen")[3] == 0 and ebenen.get_layers() == 1 and "#define HANGKARTE 1" in t._material.shader.code and t.fels_bei(HIER) == &"Schiefer", "Gewaehlter Schiefer wird nachgeladen, sonst nichts")
	a.hang_standard = 1
	_pruefe(lies.call(&"hang_lagen")[0] >= 0 and lies.call(&"hangtexturen").get_layers() == 2 and t.fels_bei(DORT) == &"Schichtfels" and t.fels_bei(HIER) == &"Schiefer", "Neuer Standard gilt fuer alle Abhaenge ohne eigene Textur")
	_pruefe(lies.call(&"hang_relief_lagen")[0] >= 8 and lies.call(&"hang_relief_lagen")[3] >= 8 and lies.call(&"hang_relief_lagen")[0] != lies.call(&"hang_relief_lagen")[3], "Jede mit eigenem Relief")
	var bild := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	bild.fill(Color(0.8, 0.2, 0.1))
	var typ := TerrainBodenTyp.new()
	typ.name = "Lava"
	typ.textur = ImageTexture.create_from_image(bild)
	typ.groesse = 7.0
	a.setze_eigenen(TerrainAussehen.HANG, typ)
	t.wende_an(_faerbe(t.daten, RAND_B, 8).nachher)
	_pruefe(lies.call(&"hang_lagen")[9] >= 0 and lies.call(&"hang_kacheln")[9] == 7.0 and t.fels_bei(DORT) == &"Lava", "Eigene Textur")
	typ.textur = null
	_pruefe(lies.call(&"hang_lagen")[9] == -2, "Ohne Textur zaehlt ihre Farbe")
	a.setze_eigenen(TerrainAussehen.HANG, null)
	_pruefe(t.fels_bei(DORT) == &"Schichtfels" and lies.call(&"hang_lagen")[9] == lies.call(&"hang_lagen")[0], "Entfernte eigene Textur: wieder der Standard")
	t.wende_an(_male(_pinsel(W.BODEN, 1.5), t.daten, [RAND_A]).nachher)
	var karte := t._verschraenke(t.daten.hang_art, t.daten.hang_deckung, t.daten.punkte())
	var p := Vector2i(((RAND_A + Vector2.ONE * 32.0) * 2.0).round())
	_pruefe(karte.get_format() == Image.FORMAT_RG8 and roundi(karte.get_pixelv(p).r * 255.0) == 3 and karte.get_pixelv(p).g > 0.99, "Textur und Deckung kommen zusammen beim Shader an")
	t.zeige_umriss(Haenge.new(t.daten).umriss(0))
	_pruefe(lies.call(&"zeige_zonen") and lies.call(&"zonenkarte") != null, "Der gewaehlte Abhang wird umrandet")
	t.zeige_umriss(PackedByteArray())
	_pruefe(not lies.call(&"zeige_zonen"), "Und ohne Auswahl nicht mehr")
	var start := Time.get_ticks_usec()
	t.vorschau(t.daten.bereich_um(Vector2.ZERO, 5.0), TerrainDaten.Ebene.BODEN)
	print("  Vorschau eines Abdrucks: %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	t.free()
	await process_frame
