extends "res://tests/test_terrain.gd"
## Prueft die Kategorien der Reihen, ihre Vorschaubilder, eigene Typen und Bruecken.
## Aufruf: godot --headless --fixed-fps 60 --path . --script res://tests/test_typen.gd

const Vorschau := preload("res://addons/terrain_editor/terrain_vorschau.gd")
const Vorlage := preload("res://addons/terrain_editor/terrain_vorlage.gd")
const K := TerrainObjektTyp.Kategorie
const ORDNER := "user://test_typen"


func _laufe() -> void:
	DirAccess.make_dir_recursive_absolute(ORDNER)
	_pruefe_kategorien()
	_pruefe_vorschau()
	_pruefe_bruecke()
	await _pruefe_begehen()
	for datei in DirAccess.get_files_at(ORDNER):
		DirAccess.remove_absolute(ORDNER.path_join(datei))
	DirAccess.remove_absolute(ORDNER)
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _alle() -> Array:
	return Array(DirAccess.get_files_at(TerrainObjektTyp.MITGELIEFERT)).filter(func(d: String) -> bool: return d.get_extension() == "tres").map(func(d: String) -> TerrainObjektTyp: return load(TerrainObjektTyp.MITGELIEFERT.path_join(d)))


func _pruefe_kategorien() -> void:
	print("Kategorien")
	var alle := _alle()
	var zahl := {}
	for t: TerrainObjektTyp in alle:
		zahl[t.gruppe()] = zahl.get(t.gruppe(), 0) + 1
	_pruefe(alle.size() == 19 and [K.STEG, K.BRUECKE, K.MAUER, K.BAUM, K.BUSCH, K.PFLANZE, K.SONSTIGES].all(func(k: int) -> bool: return zahl.get(k, 0) > 0), "Unter jedem Werkzeug steht mindestens ein mitgelieferter Typ %s" % zahl)
	_pruefe(alle.all(func(t: TerrainObjektTyp) -> bool: return t.kategorie != K.AUTOMATISCH), "Alle haben eine feste Kategorie")
	# Eigene Typen aus frueheren Versionen kennen keine Kategorie und duerfen nicht verschwinden.
	var alt := TerrainObjektTyp.new()
	var einzeln := alt.gruppe()
	alt.art = TerrainObjektTyp.Art.KETTE
	var kette := alt.gruppe()
	alt.schwimmt = true
	_pruefe([einzeln, kette, alt.gruppe()] == [K.SONSTIGES, K.MAUER, K.STEG], "Aeltere eigene Typen finden von selbst ihren Platz")


func _pruefe_vorschau() -> void:
	print("Vorschaubilder")
	var ohne := []
	for t: TerrainObjektTyp in _alle():
		var bild := Vorschau.bild_von(t)
		if bild == null or bild.get_size() != Vector2i.ONE * Vorschau.KANTE or bild.is_invisible():
			ohne.append(t.name)
	_pruefe(ohne.is_empty(), "Jeder mitgelieferte Typ bringt eines mit %s" % [ohne if ohne else ""])
	var quelle := Image.create_empty(80, 40, false, Image.FORMAT_RGBA8)
	quelle.fill(Color.RED)
	var gelesen := []
	for endung: String in ["png", "webp", "jpg", "svg", "bmp", "tga"]:
		var pfad := ORDNER.path_join("bild." + endung)
		match endung:
			"png": quelle.save_png(pfad)
			"webp": quelle.save_webp(pfad)
			"jpg": quelle.save_jpg(pfad)
			"svg", "bmp", "tga":
				var datei := FileAccess.open(pfad, FileAccess.WRITE)
				datei.store_buffer(_als_svg() if endung == "svg" else (_als_bmp() if endung == "bmp" else _als_tga()))
				datei.close()
		var bild := Vorschau.lies(pfad)
		if bild and bild.get_size() == Vector2i(128, 128) and bild.get_pixel(64, 64).r > 0.9 and bild.get_pixel(64, 64).g < 0.1:
			gelesen.append(endung)
	_pruefe(gelesen.size() == 6, "Direkt aus der Datei, ohne Import: %s" % [gelesen])
	_pruefe(Vorschau.lies(ORDNER.path_join("bild.png")).get_pixel(64, 5).a == 0.0, "Breite Bilder bleiben unverzerrt")
	var typ := TerrainObjektTyp.new()
	_pruefe(Vorschau.pfad_von(typ) == "" and Vorschau.bild_von(typ) == null, "Ohne Bild gibt es keines")
	quelle.save_webp(ORDNER.path_join("mein_steg.webp"))
	ResourceSaver.save(typ, ORDNER.path_join("mein_steg.tres"))
	typ = load(ORDNER.path_join("mein_steg.tres"))
	_pruefe(Vorschau.pfad_von(typ).get_file() == "mein_steg.webp", "Ein Bild mit dem Namen des Typs wird gefunden")
	typ.vorschau = ORDNER.path_join("bild.jpg")
	_pruefe(Vorschau.pfad_von(typ).get_file() == "bild.jpg", "Das eingetragene geht vor")
	typ.vorschau = ORDNER.path_join("fehlt.png")
	_pruefe(Vorschau.pfad_von(typ).get_file() == "mein_steg.webp", "Fehlt es, zaehlt wieder das andere")
	var datei := FileAccess.open(ORDNER.path_join("kaputt.png"), FileAccess.WRITE)
	datei.store_string("kein Bild")
	datei.close()
	print("  (Der naechste Fehler zum PNG ist gewollt.)")
	_pruefe(Vorschau.lies(ORDNER.path_join("kaputt.png")) == null, "Kaputte Dateien stoeren nicht")


func _als_svg() -> PackedByteArray:
	return "<svg xmlns='http://www.w3.org/2000/svg' width='80' height='40'><rect width='80' height='40' fill='#ff0000'/></svg>".to_utf8_buffer()


## 80 x 40 Bildpunkte in Rot, 24 Bit.
func _als_bmp() -> PackedByteArray:
	var b := PackedByteArray([0x42, 0x4D])
	b.resize(54 + 80 * 40 * 3)
	b.encode_u32(2, b.size())
	b.encode_u32(10, 54)
	b.encode_u32(14, 40)
	b.encode_s32(18, 80)
	b.encode_s32(22, 40)
	b.encode_u16(26, 1)
	b.encode_u16(28, 24)
	for i in 80 * 40:
		b[54 + i * 3 + 2] = 255
	return b


func _als_tga() -> PackedByteArray:
	var b := PackedByteArray([0, 0, 2])
	b.resize(18 + 80 * 40 * 3)
	b.encode_u16(12, 80)
	b.encode_u16(14, 40)
	b[16] = 24
	for i in 80 * 40:
		b[18 + i * 3 + 2] = 255
	return b


## Ein Tal quer durch die Karte, rechts liegt das Ufer hoeher.
func _tal() -> TerrainDaten:
	var d := TerrainDaten.neu(64)
	var n := d.punkte()
	for i in d.hoehen.size():
		var x := (i % n) * 0.5 - 32.0
		d.hoehen[i] = (1.0 if x < 0.0 else 2.0) if absf(x) > 6.0 else -3.0
	return d


## Hoehe der Lauflaeche an jedem Glied, von links nach rechts: [x, Hoehe].
func _laufflaeche(t: TerrainWelt, d: TerrainDaten, typ: TerrainObjektTyp) -> Array:
	var liste := d.objekte[d.typen.find(typ)]
	var auflage := t._spanne(typ, liste)
	var aus := []
	for i in range(0, liste.size(), TerrainDaten.SCHRITT):
		aus.append([liste[i], auflage.call(Vector2(liste[i], liste[i + 1]))])
	aus.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return aus


func _pruefe_bruecke() -> void:
	print("Bruecken")
	var d := _tal()
	var typ := (_typ("6a_holzbruecke")).duplicate() as TerrainObjektTyp
	typ.woelbung = 0.0
	_ziehe(_reihe(typ, 1.0), d, Vector2(-8, 0), Vector2(8, 0))
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var lauf := _laufflaeche(t, d, typ)
	var daneben := 0.0
	for p: Array in lauf:
		daneben = maxf(daneben, absf(p[1] - maxf(lerpf(1.0, 2.0, (p[0] + 8.0) / 16.0), d.hoehe_bei(Vector2(p[0], 0)))))
	_pruefe(lauf.size() == 16 and daneben < 0.1, "Sie spannt sich gerade von einem Ufer zum anderen (%.3f m daneben)" % daneben)
	var steg := TerrainDaten.neu(64)
	steg.hoehen = d.hoehen.duplicate()
	_ziehe(_reihe(_typ("6_steg"), 1.0), steg, Vector2(-8, 0), Vector2(8, 0))
	_pruefe(t._auflage(Vector2.ZERO, true) < -2.9, "Ein Steg folgte dagegen dem Tal")
	typ.woelbung = 0.1
	lauf = _laufflaeche(t, d, typ)
	_pruefe(absf(lauf[7][1] - 1.5 - 1.6) < 0.1, "Mit Woelbung liegt die Mitte hoeher (%.2f m)" % lauf[7][1])
	typ.woelbung = 0.0
	# Von der anderen Seite angebaut und in der Mitte verbunden ist es eine einzige.
	d.objekte = [] as Array[PackedFloat32Array]
	d.typen = [] as Array[TerrainObjektTyp]
	for paar: Array in [[Vector2(-8, 0), Vector2(-3, 0)], [Vector2(8, 0), Vector2(3, 0)], [Vector2(-3, 0), Vector2(3, 0)]]:
		_ziehe(_reihe(typ, 1.0), d, paar[0], paar[1])
	lauf = _laufflaeche(t, d, typ)
	daneben = 0.0
	for p: Array in lauf:
		if absf(p[0]) < 5.0:
			daneben = maxf(daneben, absf(p[1] - lerpf(1.0, 2.0, (p[0] + 8.0) / 16.0)))
	_pruefe(daneben < 0.02, "In drei Stuecken gebaut bleibt sie eine Bruecke (%.3f m daneben)" % daneben)
	# Zwei Bruecken auf einer Karte stoeren sich nicht.
	_ziehe(_reihe(typ, 1.0), d, Vector2(-8, 20), Vector2(-8.0, 28))
	var auflage := t._spanne(typ, d.objekte[0])
	_pruefe(absf(auflage.call(Vector2(-8, 24)) - 1.0) < 0.01 and absf(auflage.call(Vector2.ZERO) - 1.5) < 0.02, "Jede richtet sich nur nach ihren eigenen Enden")
	# Wird ein Ufer angehoben, geht die ganze Bruecke mit, auch in weit entfernten Rastern.
	var alles := t._gesetzt.duplicate()
	t._baue_alle_objekte()
	alles = t._gesetzt.duplicate()
	var hoch := _pinsel(W.EBNEN, 5.0)
	hoch.feste_hoehe = 6.0
	var strich := _male(hoch, d, [Vector2(11, 0)])
	t.aktualisiere(strich.nachher.bereich, TerrainDaten.Ebene.HOEHE)
	var links := t._block_bei(Vector2(-4, 0))
	_pruefe(t._gesetzt[links] != alles[links] and _laufflaeche(t, d, typ)[-1][1] > 2.5, "Ein angehobenes Ufer nimmt sie mit")
	t.free()


func _pruefe_begehen() -> void:
	print("Ueber eine Bruecke laufen")
	for name_: String in ["6a_holzbruecke", "6b_steinbruecke"]:
		var d := _tal()
		_ziehe(_reihe(_typ(name_), 1.0), d, Vector2(-8, 0), Vector2(8, 0))
		var t := TerrainWelt.new()
		t.daten = d
		root.add_child(t)
		var k := CharacterBody3D.new()
		var form := CollisionShape3D.new()
		form.shape = CapsuleShape3D.new()
		form.shape.radius = 0.3
		form.shape.height = 1.6
		form.position.y = 0.8
		k.add_child(form)
		k.position = Vector3(-12, 1.2, 0)
		k.floor_snap_length = 0.3
		root.add_child(k)
		var tiefste := INF
		for i in 400:
			await physics_frame
			k.velocity = Vector3(4.0, k.velocity.y - 18.0 / 60.0, 1.0 if i % 120 < 60 else -1.0) # Leicht schraeg, das Gelaender haelt auf.
			k.move_and_slide()
			tiefste = minf(tiefste, k.position.y)
		_pruefe(k.position.x > 9.0 and tiefste > 0.8, "%s: trocken hinueber (x = %.1f, tiefster Punkt %.2f m)" % [_typ(name_).name, k.position.x, tiefste])
		k.free()
		t.free()
