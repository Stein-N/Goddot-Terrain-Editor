extends "res://tests/test_terrain.gd"
## Prueft ersetzte Hangtexturen, Reliefstaerken und die eigenen Boeden und Strassen ab dem neunten Platz.
## Aufruf: godot --headless --path . --script res://tests/test_viele_texturen.gd

const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")
const A := preload("res://addons/terrain_editor/terrain_aussehen.gd")


func _laufe() -> void:
	_pruefe_ersatz()
	_pruefe_plaetze()
	_pruefe_strassen()
	_pruefe_karte()
	await _pruefe_szene_texturen()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _textur(farbe: Color) -> ImageTexture:
	var bild := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	bild.fill(farbe)
	return ImageTexture.create_from_image(bild)


func _boden(name_: String, farbe := Color.RED) -> TerrainBodenTyp:
	var typ := TerrainBodenTyp.new()
	typ.name = name_
	typ.textur = _textur(farbe)
	return typ


func _pruefe_ersatz() -> void:
	print("Mitgelieferte Hangtexturen ersetzen")
	var a := A.new()
	var schiefer := A.HANG_ERSATZ + 2
	_pruefe(a.lies(schiefer, &"name") == "Schiefer" and a.lies(schiefer, &"textur") == null and a.lies(schiefer, &"relief") == 1.0 and a.lies(schiefer, &"groesse") == A.HANG_KACHEL and a.hang_ersatz.is_empty(), "Unveraendert: Name, Relief und Kachel stimmen, gespeichert wird nichts")
	var vorher: Variant = a.lies(schiefer, &"textursatz")
	var neu := _textur(Color.GREEN)
	a.setze(schiefer, &"textursatz", { textur = neu, normalbild = null, hoehenbild = null })
	a.setze(schiefer, &"relief", 2.0)
	_pruefe(a.lies(schiefer, &"textur") == neu and a.lies(schiefer, &"relief") == 2.0 and a.lies(schiefer, &"name") == "Schiefer" and a.haenge().size() == 8, "Ersetzt, bleibt aber der Schiefer")
	_pruefe(a.lies(A.HANG_ERSATZ + 3, &"textur") == null and a.lies(A.HANG_ERSATZ + 3, &"relief") == 1.0, "Die anderen merken davon nichts")
	a.setze(schiefer, &"textursatz", vorher)
	_pruefe(a.lies(schiefer, &"textur") == null, "Zurueck zum Original")
	var pfad := "user://test_viele_aussehen.tres"
	ResourceSaver.save(a, pfad)
	_pruefe((ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainAussehen).lies(schiefer, &"relief") == 2.0, "Speichern und laden")
	DirAccess.remove_absolute(pfad)


func _pruefe_plaetze() -> void:
	print("Plaetze")
	var a := A.new()
	for i in 24:
		a.setze_eigenen(a.freier_hang(), _boden("Wand %d" % i))
	for i in 16:
		a.setze_eigenen(a.freier_platz(), _boden("Weg %d" % i))
	_pruefe(a.haenge().size() == 32 and a.freier_hang() == -1 and a.hang_name(31) == "Wand 23", "24 eigene Hangtexturen")
	_pruefe(a.boeden().size() == 24 and a.freier_platz() == -1 and a.lies(23, &"name") == "Weg 15", "16 eigene Strassen und Boeden")
	var d := TerrainDaten.neu(64)
	_faerbe_fels(d, Vector2.ZERO, 31)
	_pruefe(d.hangart_bei(Vector2.ZERO) == 31, "Auch die letzte laesst sich waehlen")


## Malt eine Felsflaeche und gibt ihr eine Textur.
func _faerbe_fels(d: TerrainDaten, ort: Vector2, art: int) -> void:
	var p := _pinsel(W.BODEN, 4.0)
	p.boden = B.FELS
	_male(p, d, [ort])
	var h := preload("res://addons/terrain_editor/terrain_haenge.gd").new(d)
	h.setze(d, h.bei(ort), art)


func _strasse(boden: int, radius := 2.0) -> Pinsel:
	var p := _pinsel(W.STRASSE, radius)
	p.boden = boden
	return p


func _pruefe_strassen() -> void:
	print("Strassen und Boeden ab dem neunten Platz")
	for boden: int in [16, 19, 20, 23]:
		var d := TerrainDaten.neu(64)
		_ziehe(_strasse(B.PFLASTER), d, Vector2(-20, 0), Vector2(20, 0))
		var strich := _ziehe(_strasse(boden), d, Vector2(0, -20), Vector2(0, 20))
		var gut := d.boden_bei(Vector2.ZERO) == boden and d.boden_bei(Vector2(0, 15)) == boden and d.boden_bei(Vector2(10, 0)) == B.PFLASTER
		d.schreibe(strich.vorher)
		gut = gut and d.boden_bei(Vector2.ZERO) == B.PFLASTER and d.boden_bei(Vector2(0, 15)) == B.WIESE
		d.schreibe(strich.nachher)
		gut = gut and d.boden_bei(Vector2.ZERO) == boden and d.ist_gueltig()
		_ziehe(_strasse(9), d, Vector2(-20, 10), Vector2(20, 10))
		_male(_male_mit(B.SAND), d, [Vector2(0, -12)])
		gut = gut and d.boden_bei(Vector2(0, 10)) == 9 and d.boden_bei(Vector2(0, -12)) == B.SAND
		var voll := (64 * 129 + 64 - 24 * 129) * 4
		for c in 4:
			gut = gut and d.boden_e[voll + c] == 0 and d.boden_f[voll + c] == 0
		_pruefe(gut, "Platz %d: ziehen, rueckgaengig, kreuzen, uebermalen" % boden)
	var d := TerrainDaten.neu(64)
	_ziehe(_strasse(9), d, Vector2(-20, 0), Vector2(20, 0))
	_pruefe(d.boden_e.is_empty() and not d.boden_c.is_empty(), "Wer nur acht benutzt, zahlt keinen Speicher fuer mehr")
	# Nachtraeglich verschieben: Der alte Verlauf wird wieder Wiese, die Kreuzung wieder richtig.
	_ziehe(_strasse(21), d, Vector2(0, -20), Vector2(0, 20))
	_ziehe(_strasse(17), d, Vector2(-10, -20), Vector2(-10, 20))
	var neu := Linien.geaendert(d.linien[1], PackedVector2Array([Vector2(12, -20), Vector2(12, 20)]), {})
	var e := Linien.aendere(d, 1, neu)
	_pruefe(not e.is_empty() and d.boden_bei(Vector2(0, 12)) == B.WIESE and d.boden_bei(Vector2(12, 12)) == 21 and d.boden_bei(Vector2.ZERO) == 9 and d.boden_bei(Vector2(-10, 0)) == 17, "Linie aendern verschiebt sie sauber")
	d.schreibe(e.vorher)
	_pruefe(d.wasser.is_empty() and d.linien.size() == 3 and d.linien[1].punkte[0].x == 0.0, "Rueckgaengig holt auf Karten ohne Wasser auch die Linien selbst zurueck")
	_pruefe(d.boden_bei(Vector2(0, 12)) == 21 and d.boden_bei(Vector2(12, 12)) == B.WIESE, "Und zurueck")


func _male_mit(boden: int) -> Pinsel:
	var p := _pinsel(W.BODEN, 3.0)
	p.boden = boden
	return p


func _pruefe_karte() -> void:
	print("Karte")
	var d := TerrainDaten.neu(64)
	_ziehe(_strasse(22), d, Vector2(-32, 0), Vector2(32, 0))
	var pfad := "user://test_viele_karte.res"
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	var neu := ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainDaten
	DirAccess.remove_absolute(pfad)
	_pruefe(neu.ist_gueltig() and neu.boden_bei(Vector2.ZERO) == 22, "Speichern und laden")
	var nachbar := TerrainDaten.neu(64)
	nachbar.schliesse_an(TerrainDaten.Seite.WEST, d, 8.0)
	_pruefe(nachbar.ist_gueltig() and nachbar.boden_bei(Vector2(-32, 0)) == 22, "Laeuft beim Anschliessen ueber die Grenze weiter")
	d.schreibe(d.in_groesse(128))
	_pruefe(d.ist_gueltig() and d.boden_bei(Vector2.ZERO) == 22, "Kartengroesse aendern behaelt sie")
	var typ: TerrainFoliageTyp = load("res://addons/terrain_editor/foliage/1_kurzes_gras.tres")
	var p := _pinsel(W.FOLIAGE, 6.0)
	p.foliage_typen = [typ] as Array[TerrainFoliageTyp]
	d = TerrainDaten.neu(64)
	_male(p, d, [Vector2.ZERO])
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	t._foliage.baue_alles()
	var ohne := t._foliage.anzahl()
	_ziehe(_strasse(22, 8.0), d, Vector2(-20, 0), Vector2(20, 0))
	t.baue_neu()
	t._foliage.baue_alles()
	_pruefe(ohne > 100 and t._foliage.anzahl() == 0, "Bewuchs weicht auch diesen Strassen")
	t.free()


func _pruefe_szene_texturen() -> void:
	print("In der Szene")
	var a := A.new()
	for i in 10:
		a.setze_eigenen(a.freier_platz(), _boden("Weg %d" % i, Color.from_hsv(i / 10.0, 0.8, 0.8)))
	var t := TerrainWelt.new()
	t.aussehen = a
	t.daten = TerrainDaten.neu(64)
	root.add_child(t)
	var lies := func(was: StringName) -> Variant: return t._material.get_shader_parameter(was)
	_pruefe(lies.call(&"hangtexturen") == null and lies.call(&"texturen").size() == 16 and lies.call(&"mit_textur").size() == 24 and t._plaetze.size() == 8 and "#define PLAETZE 8" in t._material.shader.code, "Unbenutzte werden nicht geladen, und der Shader bleibt klein")
	t.wende_an(_ziehe(_strasse(17), t.daten, Vector2(-20, 0), Vector2(20, 0)).nachher)
	_pruefe(t._plaetze.size() == 10 and lies.call(&"quellen")[9] == 17 and "#define PLAETZE 10" in t._material.shader.code, "Nur die Gruppe mit dem gemalten Weg bekommt Plaetze: %s" % [Array(t._plaetze).slice(8)])
	for i in range(8, 16):
		t.wende_an(_ziehe(_strasse(i, 1.0), t.daten, Vector2(-30, -28 + i), Vector2(-20, -28 + i)).nachher)
	_pruefe(t._plaetze.size() == 18 and "#define PLAETZE 24" in t._material.shader.code, "Mit allen zehn waechst er mit")
	_pruefe(lies.call(&"mit_boden_mehr") and lies.call(&"boden_lagen")[17] >= 0 and lies.call(&"boden_lagen")[8] == -1 and t.boden_bei(Vector3.ZERO) == &"Weg 9", "Der zehnte eigene Weg wird geladen und heisst richtig")
	_faerbe_fels(t.daten, Vector2(0, 15), 2)
	t.aktualisiere(t.daten.alles(), TerrainDaten.Ebene.BODEN)
	var stapel: Texture2DArray = lies.call(&"hangtexturen")
	_pruefe(lies.call(&"hang_lagen")[3] >= 0 and lies.call(&"hang_lagen")[3] not in [lies.call(&"boden_lagen")[16], lies.call(&"boden_lagen")[17]] and stapel.get_layers() == 3, "Wege und Hangtexturen teilen sich den Stapel, ohne sich zu verwechseln")
	# Der Reliefregler wirkt bei mitgelieferten, ersetzten und eigenen gleichermassen.
	var tiefe: float = lies.call(&"hang_relief_tiefen")[3]
	a.setze(A.HANG_ERSATZ + 2, &"relief", 2.0)
	_pruefe(is_equal_approx(lies.call(&"hang_relief_staerken")[3], 2.0) and is_equal_approx(lies.call(&"hang_relief_tiefen")[3], tiefe * 2.0), "Relief des Schiefers verdoppelt")
	a.setze(A.HANG_ERSATZ + 2, &"relief", 0.0)
	_pruefe(lies.call(&"hang_relief_lagen")[3] == -1, "0 macht ihn glatt")
	a.setze(A.HANG_ERSATZ + 2, &"relief", 1.5)
	a.setze(A.HANG_ERSATZ + 2, &"textursatz", { textur = _textur(Color.BLUE), normalbild = null, hoehenbild = null })
	_pruefe(lies.call(&"hang_relief_lagen")[3] >= 8 and is_equal_approx(lies.call(&"hang_relief_staerken")[3], 1.5) and t.fels_bei(Vector3(0, 0, 15)) == &"Schiefer", "Auch mit ausgetauschter Textur")
	for boden: int in [5, 9, 17]:
		a.setze(boden, &"relief", 2.5)
	var staerken: PackedFloat32Array = lies.call(&"relief_staerken")
	_pruefe(is_equal_approx(staerken[5], 2.5) and is_equal_approx(staerken[9], 2.5) and is_equal_approx(staerken[17], 2.5), "Und bei Strassen: mitgeliefert, eigene und eigene ab dem neunten Platz")
	# Die Fassung fuer Handys liest alle Boeden aus dem Stapel.
	_pruefe("#define SCHNELL 0" in t._material.shader.code, "Am PC gilt von selbst der volle Shader")
	t.boden_shader = 2
	var lagen: PackedInt32Array = lies.call(&"boden_lagen")
	_pruefe("#define SCHNELL 1" in t._material.shader.code and "#define STAPEL 1" in t._material.shader.code and Array(lagen).slice(0, t._plaetze.size()).all(func(l: int) -> bool: return l >= 0 and l < lies.call(&"hangtexturen").get_layers()), "Schnell legt alle Bodentexturen in den Stapel")
	_pruefe(t.ist_schnell() and "#define ANZEIGEN 0" in t._material.shader.code, "Im Spiel ohne die Anzeigen des Editors")
	t.boden_shader = 0
	_pruefe("#define SCHNELL 0" in t._material.shader.code and lies.call(&"boden_lagen")[0] == -1, "Und zurueck")
	t.free()
	await process_frame
