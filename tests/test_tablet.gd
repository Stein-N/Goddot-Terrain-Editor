extends SceneTree
## Prueft den Austausch mit dem Web-Editor auf dem Tablet: Paket, Rueckweg, QR-Code und Server. Bleibt auf diesem Rechner.
## Aufruf: godot --headless --path . --script res://tests/test_tablet.gd

const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const Import := preload("res://addons/terrain_editor/terrain_import.gd")
const Qr := preload("res://addons/terrain_editor/terrain_qr.gd")
const Server := preload("res://addons/terrain_editor/terrain_server.gd")
const Tablet := preload("res://addons/terrain_editor/terrain_tablet.gd")
const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Aktualisierung := preload("res://addons/terrain_editor/aktualisierung.gd")
const SEITE := "user://tablet_test.zip"
const GEHEIM := "0123456789abcdef01"

var _fehler := 0
var _anzahl := 0


func _init() -> void:
	_laufe.call_deferred()


func _laufe() -> void:
	_pruefe_qr()
	var t := _baue_terrain()
	await process_frame
	var web := _pruefe_hinweg(t)
	_pruefe_rueckweg(t, web)
	_pruefe_kaputtes(t)
	_pruefe_ausgeblendet(t)
	_pruefe_beispiele()
	await _pruefe_server(t)
	await _pruefe_download()
	t.free()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe(gut: bool, was: String) -> void:
	_anzahl += 1
	if not gut:
		_fehler += 1
	print("  %s  %s" % ["ok    " if gut else "FEHLER", was])


## Eine Karte mit allem, was der Web-Editor nicht von selbst kennt.
func _baue_terrain() -> TerrainWelt:
	var d := TerrainDaten.neu(64)
	var haus := TerrainObjektTyp.new()
	haus.name = "Eigener Turm"
	haus.art = TerrainObjektTyp.Art.EINZELN
	haus.abstand = 4.5
	haus.szenen = [_szene(Vector3(2, 6, 3), Color.RED)]
	var tulpen := load("res://beispiel/foliage_tulpen.tres") as TerrainFoliageTyp
	var pfeil := load("res://beispiel/aufkleber_pfeil.tres") as TerrainAufkleberTyp
	var p := Pinsel.new()
	p.werkzeug = Pinsel.Werkzeug.HOEHER
	p.radius = 10.0
	_strich(p, d, Vector2(3, 4))
	p.werkzeug = Pinsel.Werkzeug.FLUSS
	p.radius = 3.0
	p.beginne(d, Vector2(-20, -20))
	p.linie(PackedVector2Array([Vector2(-20, -20), Vector2(0, -22), Vector2(20, -20)]))
	p.beende()
	d.typen = [haus]
	d.objekte = [PackedFloat32Array(range(TerrainDaten.SCHRITT))]
	d.foliage_typen = [tulpen]
	var dichte := PackedByteArray()
	dichte.resize(d.punkte() * d.punkte())
	dichte.fill(80)
	d.foliage = [dichte]
	d.aufkleber_typen = [pfeil]
	d.aufkleber = [PackedFloat32Array(range(TerrainDaten.AUFKLEBER_SCHRITT))]
	var zone := TerrainSpawnZone.new()
	d.zonen_typen = [zone]
	d.zonen.resize(d.punkte() * d.punkte())
	d.zonen.fill(1)
	var a := TerrainAussehen.new()
	a.wiese = Color(0.2, 0.9, 0.1)
	a.fels_ab_winkel = 61.0
	a.setze(TerrainDaten.Boden.ERDE, &"textur", _textur(Color.ORANGE, 300))
	a.setze(TerrainDaten.Boden.ERDE, &"groesse", 3.5)
	for nr: int in [TerrainAussehen.FEST + 2, TerrainAussehen.HANG]: # Vor dem eigenen Boden bleiben zwei Plaetze leer.
		var typ := TerrainBodenTyp.new()
		typ.name = "Eigen %d" % nr
		typ.textur = _textur(Color.PURPLE, 2048)
		typ.groesse = 1.25
		typ.lose = true
		a.setze_eigenen(nr, typ)
	a.setze(TerrainAussehen.HANG_ERSATZ + 2, &"textur", _textur(Color.CYAN, 64))
	var t := TerrainWelt.new()
	t.name = "Welt"
	t.aussehen = a
	t.daten = d
	root.add_child(t)
	return t


func _strich(p: Pinsel, d: TerrainDaten, ort: Vector2) -> void:
	p.beginne(d, ort)
	for i in 20:
		p.tupfe(ort, 0.05)
	p.beende()


func _szene(masse: Vector3, farbe: Color) -> PackedScene:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = masse
	var material := StandardMaterial3D.new()
	material.albedo_color = farbe
	mesh.material = material
	m.mesh = mesh
	m.position.y = masse.y / 2.0
	var s := PackedScene.new()
	s.pack(m)
	m.free()
	return s


func _textur(farbe: Color, kante: int) -> Texture2D:
	var b := Image.create_empty(kante, kante, false, Image.FORMAT_RGB8)
	b.fill(farbe)
	return ImageTexture.create_from_image(b)


## Namen aller Felder, in denen sich zwei Karten unterscheiden.
func _unterschiede(a: TerrainDaten, b: TerrainDaten) -> PackedStringArray:
	var aus := PackedStringArray()
	for feld in Paket.FELDER:
		if a.get(feld) != b.get(feld):
			aus.append(feld)
	if a.linien.size() != b.linien.size():
		aus.append("linien")
	else:
		for i in a.linien.size():
			if Paket._werte(a.linien[i], true) != Paket._werte(b.linien[i], true):
				aus.append("linie %d" % i)
	return aus


func _pruefe_qr() -> void:
	print("QR-Code")
	# Beispiel aus der Norm: "HELLO WORLD" in Version 1-M.
	var k := Qr.korrektur(PackedByteArray([32, 91, 11, 120, 209, 114, 220, 77, 67, 64, 236, 17, 236, 17, 236, 17]), 10)
	_pruefe(k == PackedByteArray([196, 35, 39, 119, 235, 215, 231, 226, 93, 23]), "Korrekturwoerter stimmen")
	for laenge: int in [14, 15, 42, 62, 106]:
		var text := "x".repeat(laenge)
		_pruefe(_lies_qr(Qr.felder(text)) == text, "%d Zeichen lassen sich zuruecklesen" % laenge)
	_pruefe(Qr.felder("x".repeat(107)).is_empty(), "Zu lange Texte ergeben keinen Code")


## Liest einen QR-Code ohne Fehlerkorrektur zurueck. Die festen Muster sind hier unabhaengig vom Zeichnen beschrieben.
func _lies_qr(f: PackedByteArray) -> String:
	var n := roundi(sqrt(f.size()))
	var version := (n - 17) / 4
	var bau: Array = Qr.BAU[version - 1]
	var bits := PackedByteArray()
	var spalte := n - 1
	while spalte > 0:
		if spalte == 6:
			spalte -= 1
		var hinauf := ((spalte + 1) & 2) == 0 if n % 4 == 1 else true
		for i in n:
			var y := n - 1 - i if hinauf else i
			for x: int in [spalte, spalte - 1]:
				var fest := (x < 9 and y < 9) or (x >= n - 8 and y < 9) or (x < 9 and y >= n - 8) or x == 6 or y == 6
				fest = fest or (version > 1 and absi(x - (n - 7)) <= 2 and absi(y - (n - 7)) <= 2)
				if not fest:
					bits.append(f[y * n + x] ^ int((x + y) % 2 == 0))
		spalte -= 2
	var woerter := PackedByteArray()
	for i in int(bau[0]):
		var w := 0
		for b in 8:
			w = w << 1 | bits[i * 8 + b]
		woerter.append(w)
	var platz: int = bau[0] - bau[1] * bau[2]
	var daten := PackedByteArray()
	for block: int in bau[2]:
		for i in platz / int(bau[2]):
			daten.append(woerter[i * int(bau[2]) + block])
	if daten[0] >> 4 != 4:
		return ""
	var laenge := (daten[0] & 15) << 4 | daten[1] >> 4
	var text := PackedByteArray()
	for i in laenge:
		text.append((daten[i + 1] & 15) << 4 | daten[i + 2] >> 4)
	return text.get_string_from_utf8()


## Paket mit einer einzigen Karte: ihre Felder stehen gleich mit dabei.
func _einzeln(p: Dictionary) -> Dictionary:
	if p.fehler == "":
		p.merge(p.karten[0])
	return p


func _antwort(d: TerrainDaten, karte: String, stand: String, ersetzt := false) -> PackedByteArray:
	return Paket.packe_antwort([{ daten = d, karte = karte, stand = stand, ersetzt = ersetzt }] as Array[Dictionary])


func _lies(bytes: PackedByteArray, t: TerrainWelt) -> Dictionary:
	return _einzeln(Paket.lies_antwort(bytes, Paket.alle_typen([t.daten] as Array[TerrainDaten])))


func _pruefe_hinweg(t: TerrainWelt) -> Dictionary:
	print("Von Godot zum Tablet")
	var form := Image.create_empty(16, 16, false, Image.FORMAT_L8)
	form.fill(Color.WHITE)
	var bytes := Paket.packe([{ terrain = t, name = "Probe", karte = "karte|.", ort = Vector3.ZERO }] as Array[Dictionary], { "res://stempel.png": form })
	var web := _einzeln(Paket.entpacke(bytes))
	_pruefe(web.fehler == "", "Paket laesst sich lesen (%d KB) %s" % [bytes.size() / 1024, web.fehler])
	if web.fehler:
		return web
	_pruefe(_unterschiede(t.daten, web.daten).is_empty(), "Karte kommt gleich an %s" % _unterschiede(t.daten, web.daten))
	_pruefe(web.daten.linien.size() == 1, "Der Fluss bleibt als Linie bearbeitbar")
	_pruefe(web.daten.zonen_typen.is_empty() and web.daten.zonen.is_empty(), "Spawn-Zonen bleiben in Godot")
	var haus: TerrainObjektTyp = web.daten.typen[0]
	_pruefe(haus.name == "Eigener Turm" and is_equal_approx(haus.abstand, 4.5) and web.typen.has(haus), "Eigener Objekttyp steht zur Auswahl")
	var box := t._hole_vorlage(haus.szenen[0])
	_pruefe(box.masse.size.is_equal_approx(Vector3(2, 6, 3)) and is_zero_approx(box.masse.position.y), "Eigenes Modell wird eine Box in seiner Groesse %s" % box.masse)
	_pruefe((box.meshes[0].surface_get_material(0) as StandardMaterial3D).albedo_color.is_equal_approx(Color.RED), "Die Box hat die Farbe des Modells")
	_pruefe(web.typen.size() > 5 and web.typen[0].resource_path.begins_with("res://addons/"), "Mitgelieferte Typen sind auch dabei")
	var tulpen: TerrainFoliageTyp = web.daten.foliage_typen[0]
	_pruefe(tulpen.bilder.size() == t.daten.foliage_typen[0].bilder.size() and tulpen.bilder[0].get_width() > 8, "Bilder eigener Foliage kommen mit")
	var pfeil: TerrainAufkleberTyp = web.daten.aufkleber_typen[0]
	_pruefe(pfeil.bilder[0].get_image().detect_alpha() != Image.ALPHA_NONE and is_equal_approx(pfeil.groesse, t.daten.aufkleber_typen[0].groesse), "Eigene Aufkleber behalten Bild und Transparenz")
	_pruefe(web.formen.has("res://stempel.png"), "Eigene Pinselformen kommen mit")
	var a: TerrainAussehen = web.aussehen
	_pruefe(a.wiese.is_equal_approx(Color(0.2, 0.9, 0.1)) and is_equal_approx(a.fels_ab_winkel, 61.0), "Farben und Einstellungen kommen mit")
	_pruefe(_farbe(a, TerrainDaten.Boden.ERDE).is_equal_approx(Color.ORANGE) or _nah(_farbe(a, TerrainDaten.Boden.ERDE), Color.ORANGE), "Eigene Textur fuer einen festen Boden")
	_pruefe(is_equal_approx(a.lies(TerrainDaten.Boden.ERDE, &"groesse"), 3.5), "Ihre Kachelgroesse stimmt")
	_pruefe(a.boeden() == t.aussehen.boeden() and a.haenge() == t.aussehen.haenge(), "Eigene Boeden und Haenge behalten ihre Nummern")
	var eigen := a.eigener(TerrainAussehen.FEST + 2)
	_pruefe(eigen.name == "Eigen 10" and eigen.lose and _nah(_farbe(a, TerrainAussehen.FEST + 2), Color.PURPLE), "Eigener Boden mit Textur")
	_pruefe(eigen.textur.get_width() == Paket.BODEN_KANTE, "Grosse Texturen werden verkleinert")
	_pruefe(_nah(_farbe(a, TerrainAussehen.HANG), Color.PURPLE) and _nah(_farbe(a, TerrainAussehen.HANG_ERSATZ + 2), Color.CYAN), "Eigene Hangtexturen kommen mit")
	return web


func _farbe(a: TerrainAussehen, nr: int) -> Color:
	var t: Texture2D = a.lies(nr, &"textur")
	return t.get_image().get_pixel(5, 5) if t else Color.TRANSPARENT


func _nah(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.08


func _pruefe_rueckweg(t: TerrainWelt, web: Dictionary) -> void:
	print("Vom Tablet zu Godot")
	var d: TerrainDaten = web.daten
	var p := Pinsel.new()
	p.werkzeug = Pinsel.Werkzeug.TIEFER
	p.radius = 6.0
	_strich(p, d, Vector2(10, 12))
	var neuer_typ: TerrainObjektTyp = web.typen[0]
	d.typen.append(neuer_typ)
	d.objekte.append(PackedFloat32Array(range(TerrainDaten.SCHRITT)))
	var a := _lies(_antwort(d, web.karte, web.stand), t)
	_pruefe(a.fehler == "" and a.stand == Paket.stand(t.daten), "Antwort laesst sich lesen, Stand passt %s" % a.fehler)
	if a.fehler:
		return
	_pruefe(_unterschiede(a.daten, d).is_empty(), "Alle Aenderungen kommen an")
	_pruefe(a.daten.typen[0] == t.daten.typen[0], "Statt der Box steht wieder das eigene Modell da")
	_pruefe(a.daten.typen[1].resource_path == neuer_typ.resource_path, "Auf dem Tablet neu benutzter Typ wird gefunden")
	_pruefe(a.daten.foliage_typen[0] == t.daten.foliage_typen[0] and a.daten.aufkleber_typen[0] == t.daten.aufkleber_typen[0], "Eigene Foliage und Aufkleber sind wieder die aus Godot")
	Paket.ergaenze_zonen(a.daten, t.daten)
	_pruefe(a.daten.zonen == t.daten.zonen and a.daten.zonen_typen == t.daten.zonen_typen, "Spawn-Zonen sind wieder da")
	var gross := TerrainDaten.neu(128)
	Paket.ergaenze_zonen(gross, t.daten)
	_pruefe(gross.ist_gueltig() and gross.zonen.size() == gross.punkte() * gross.punkte() and gross.zonen.count(1) == t.daten.zonen.count(1), "Bei anderer Kartengroesse wandern sie mit")


func _pruefe_kaputtes(t: TerrainWelt) -> void:
	print("Kaputte und fremde Daten")
	var typen := Paket.alle_typen([t.daten] as Array[TerrainDaten])
	var gut := _antwort(t.daten, "k", "s")
	_pruefe(Paket.lies_antwort(gut, typen).fehler == "", "Unveraendert ist sie lesbar")
	_pruefe(Paket.lies_antwort(PackedByteArray(), typen).fehler != "", "Leer")
	_pruefe(Paket.lies_antwort(gut.slice(0, gut.size() / 2), typen).fehler != "", "Abgeschnitten")
	var alt := gut.duplicate()
	alt[3] = Paket.PROTOKOLL + 1
	_pruefe(Paket.lies_antwort(alt, typen).fehler.contains("Versionen"), "Andere Version")
	var riesig := gut.duplicate()
	riesig.encode_u32(4, 0x7fffffff)
	_pruefe(Paket.lies_antwort(riesig, typen).fehler != "", "Behauptet, riesig zu sein")
	for fall: Array in [["groesse", 100], ["groesse", "128"], ["hoehen", PackedFloat32Array([1.0])], ["wasser", PackedFloat32Array([1.0])], ["fassung", 99], ["typen", PackedStringArray(["res://boese.tres"])],
			["linien", [{ &"script": 1 }]], ["linien", [{ &"art": 2 }]], ["objekte", [PackedByteArray([1])]], ["objekte", [PackedFloat32Array([1.0])]], ["faelle", PackedFloat32Array([1.0])]]:
		var inhalt := Paket._lies_karte(t.daten)
		inhalt[StringName(fall[0])] = fall[1]
		var bytes := Paket._schreibe({ protokoll = Paket.PROTOKOLL, karten = [{ karte = "k", stand = "s", ersetzt = false, inhalt = inhalt }] })
		_pruefe(Paket.lies_antwort(bytes, typen).fehler != "", "Abgelehnt: %s = %s" % [fall[0], str(fall[1]).left(40)])
	var heil := { karte = "k", stand = "s", ersetzt = false, inhalt = Paket._lies_karte(t.daten) }
	for karten: Variant in [[], "x", [1], [heil, heil], [heil, { karte = "l" }]]:
		_pruefe(Paket.lies_antwort(Paket._schreibe({ protokoll = Paket.PROTOKOLL, karten = karten }), typen).fehler != "", "Abgelehnt: Liste %s" % str(karten).left(30))


func _pruefe_ausgeblendet(t: TerrainWelt) -> void:
	print("Mitgelieferte ausgeblendet")
	var zaun := TerrainObjektTyp.MITGELIEFERT + "/2_zaun.tres"
	Import.ausgeblendet = { zaun: true, "boden/1": true, "hang/2": true }
	var web := Paket.entpacke(Paket.packe([{ terrain = t, name = "Probe", karte = "karte|.", ort = Vector3.ZERO }] as Array[Dictionary]))
	Import.ausgeblendet = {}
	_pruefe(web.ausgeblendet == PackedStringArray(["boden/1", "hang/2"]), "Boeden und Haenge reisen als Liste mit %s" % web.ausgeblendet)
	_pruefe(web.typen.size() > 5 and not web.typen.any(func(typ: TerrainObjektTyp) -> bool: return typ.resource_path == zaun), "Der Zaun kommt gar nicht erst an")


func _pruefe_beispiele() -> void:
	print("Karten aus dem Beispiel")
	for datei: String in ["beispiel_karte.res", "schau_karte.res"]:
		var t := TerrainWelt.new()
		t.aussehen = load("res://beispiel/schau_aussehen.tres")
		t.daten = load("res://beispiel/" + datei)
		root.add_child(t)
		var bytes := Paket.packe([{ terrain = t, name = datei, karte = datei, ort = Vector3.ZERO }] as Array[Dictionary])
		var web := _einzeln(Paket.entpacke(bytes))
		var gut: bool = web.fehler == "" and _unterschiede(t.daten, web.daten).is_empty()
		_pruefe(gut, "%s hin, %d KB %s" % [datei, bytes.size() / 1024, web.fehler])
		if gut:
			var a := _lies(_antwort(web.daten, web.karte, web.stand), t)
			_pruefe(a.fehler == "" and Paket.stand(a.daten) == Paket.stand(t.daten), "%s zurueck ohne Unterschied %s" % [datei, a.fehler])
			_pruefe(a.fehler == "" and a.daten.typen == t.daten.typen and a.daten.foliage_typen == t.daten.foliage_typen, "%s hat dieselben Typen" % datei)
		t.free()


#region Server

func _hole(url: String, kopf := PackedStringArray(), inhalt := PackedByteArray()) -> Dictionary:
	var h := HTTPRequest.new()
	h.timeout = 0.0 # Der Test laeuft im Zeitraffer, eine Frist waere sofort um.
	root.add_child(h)
	h.request_raw(url, kopf, HTTPClient.METHOD_POST if inhalt else HTTPClient.METHOD_GET, inhalt)
	var e: Array = await h.request_completed
	h.queue_free()
	return { code = e[1], kopf = e[2], inhalt = e[3] }


func _pruefe_server(t: TerrainWelt) -> void:
	print("Server")
	var gross := PackedByteArray()
	gross.resize(3_000_000)
	for i in range(0, gross.size(), 7):
		gross[i] = i % 251
	var zip := ZIPPacker.new()
	zip.open(SEITE)
	for e: Array in [["index.html", "<h1>Hallo</h1>".to_utf8_buffer()], ["index.wasm", gross], ["icons/see.svg", "<svg/>".to_utf8_buffer()]]:
		zip.start_file(e[0])
		zip.write_file(e[1])
		zip.close_file()
	zip.close()
	var tablet := Tablet.new()
	root.add_child(tablet)
	var fragen := []
	tablet.frage = func(text: String, danach: Callable) -> void: fragen.append([text, danach])
	tablet.server.erster_port = 18060 # Nicht dort, wo vielleicht gerade jemand arbeitet.
	_pruefe(tablet.teile(t, SEITE, GEHEIM, "127.0.0.1") == "", "Startet")
	var zweiter := Server.new()
	root.add_child(zweiter)
	zweiter.erster_port = tablet.server.port
	_pruefe(zweiter.starte(SEITE, "127.0.0.1") == "" and zweiter.port > tablet.server.port, "Ein zweites Godot weicht auf den naechsten Port aus")
	zweiter.queue_free()
	var basis := "http://127.0.0.1:%d" % tablet.server.port
	_pruefe(tablet.adresse("1.2.3.4") == "http://1.2.3.4:%d/#k=%s" % [tablet.server.port, GEHEIM], "Adresse enthaelt den Schluessel hinter dem #")
	var a := await _hole(basis + "/")
	_pruefe(a.code == 200 and a.inhalt.get_string_from_utf8() == "<h1>Hallo</h1>", "Liefert die Startseite")
	a = await _hole(basis + "/index.wasm")
	_pruefe(a.code == 200 and a.inhalt == gross, "Liefert grosse Dateien vollstaendig")
	_pruefe((await _hole(basis + "/icons/see.svg")).code == 200, "Liefert Icons")
	_pruefe((await _hole(basis + "/../project.godot")).code == 404 and (await _hole(basis + "/project.godot")).code == 404, "Gibt keine Projektdateien heraus")
	_pruefe((await _hole(basis + "/godot/karte")).code == 403, "Karte nur mit Schluessel")
	_pruefe((await _hole(basis + "/godot/karte", ["X-Schluessel: falsch"])).code == 403, "Falscher Schluessel hilft nicht")
	var mit := PackedStringArray(["X-Schluessel: " + GEHEIM])
	a = await _hole(basis + "/godot/karte", mit)
	var web := _einzeln(Paket.entpacke(a.inhalt))
	_pruefe(a.code == 200 and web.fehler == "" and web.karte == Tablet.kennung(t), "Karte mit Schluessel")
	_pruefe((await _hole(basis + "/godot/karte", [], _antwort(web.daten, web.karte, web.stand))).code == 403, "Senden nur mit Schluessel")

	var vorher := t.daten.gesamt()
	var p := Pinsel.new()
	p.werkzeug = Pinsel.Werkzeug.HOEHER
	p.radius = 5.0
	_strich(p, web.daten, Vector2(-10, 10))
	a = await _hole(basis + "/godot/karte", mit, _antwort(web.daten, web.karte, web.stand))
	var antwort: Dictionary = JSON.parse_string(a.inhalt.get_string_from_utf8())
	_pruefe(a.code == 200 and t.daten.hoehen == web.daten.hoehen and fragen.is_empty(), "Aenderung landet ohne Rueckfrage in Godot")
	_pruefe(t.daten.zonen.count(1) > 0 and t.daten.zonen_typen.size() == 1, "Spawn-Zonen bleiben dabei erhalten")
	_pruefe(antwort.staende == { web.karte: Paket.stand(t.daten) }, "Das Tablet erfaehrt den neuen Stand")
	t.wende_an(vorher)
	_pruefe(Paket.stand(t.daten) == web.stand, "Rueckgaengig stellt alles wieder her")

	_strich(p, t.daten, Vector2(15, -5)) # In Godot weitergemalt.
	var hier := t.daten.hoehen.duplicate()
	a = await _hole(basis + "/godot/karte", mit, _antwort(web.daten, web.karte, web.stand))
	_pruefe(a.code == 200 and fragen.size() == 1 and t.daten.hoehen == hier, "Hat sich Godot geaendert, fragt es erst nach")
	_pruefe((await _hole(basis + "/godot/karte", mit, _antwort(web.daten, web.karte, web.stand))).code == 409, "Solange die Frage offen ist, geht nichts Zweites")
	fragen[0][1].call(false)
	_pruefe(t.daten.hoehen == hier, "Abgelehnt aendert nichts")
	await _hole(basis + "/godot/karte", mit, _antwort(web.daten, web.karte, web.stand))
	fragen[1][1].call(true)
	_pruefe(t.daten.hoehen == web.daten.hoehen, "Angenommen ersetzt die Karte")
	await _hole(basis + "/godot/karte", mit, _antwort(TerrainDaten.neu(64), web.karte, Paket.stand(t.daten), true))
	_pruefe(fragen.size() == 3 and fragen[2][0].contains("andere Karte"), "Eine ganz andere Karte fragt immer nach")
	fragen[2][1].call(false)
	_pruefe((await _hole(basis + "/godot/karte", mit, _antwort(web.daten, "woanders|.", web.stand))).code == 409, "Die Karte einer anderen Szene wird abgelehnt")
	_pruefe((await _hole(basis + "/godot/karte", mit, "Unsinn, kein Paket".to_utf8_buffer())).code == 409, "Unsinn wird abgelehnt")
	var modelle := Paket.entpacke((await _hole(basis + "/godot/karte/modelle", mit)).inhalt)
	_pruefe(modelle.fehler == "" and modelle.karten[0].daten.typen[0].szenen[0] is PackedScene and (await _hole(basis + "/godot/karte/modelle")).code == 403 and (await _hole(basis + "/godot/sonstwas/modelle", mit)).code == 404, "Mit echten Modellen holt es der Browser an einer eigenen Adresse")
	await _pruefe_mehrere(tablet, t, basis + "/godot/karte", mit, fragen)
	tablet.beende()
	_pruefe((await _hole(basis + "/")).code == 0, "Nach dem Beenden antwortet niemand mehr")
	tablet.queue_free()
	DirAccess.remove_absolute(SEITE)


## Zwei Nachbarn mit eigenem Aussehen und eigenen Typen reisen mit.
func _pruefe_mehrere(tablet: Tablet, t: TerrainWelt, url: String, mit: PackedStringArray, fragen: Array) -> void:
	print("Mehrere Karten")
	var welten: Array[TerrainWelt] = [t]
	for ort: Vector3 in [Vector3(64, 2, 0), Vector3(0, 0, 64)]:
		var w := TerrainWelt.new()
		w.name = "Nachbar%d" % welten.size()
		w.aussehen = t.aussehen
		w.daten = TerrainDaten.neu(64)
		w.position = ort
		t.add_child(w)
		w.owner = t
		welten.append(w)
	var baum := TerrainObjektTyp.new()
	baum.name = "Nur nebenan"
	baum.szenen = [_szene(Vector3(1, 2, 1), Color.GREEN)]
	welten[1].daten.typen = [baum]
	welten[1].daten.objekte = [PackedFloat32Array(range(TerrainDaten.SCHRITT))]
	welten[2].aussehen = TerrainAussehen.new()
	welten[2].aussehen.wiese = Color.BLUE
	for w in welten:
		w.add_to_group(&"terrain_welt_editor") # Im Editor geschieht das von selbst.
	fragen.clear()
	var web := Paket.entpacke((await _hole(url, mit)).inhalt)
	_pruefe(web.fehler == "" and web.karten.size() == 3, "Die Nachbarn kommen mit %s" % web.fehler)
	_pruefe(range(3).all(func(i: int) -> bool: return web.karten[i].karte == Tablet.kennung(welten[i]) and web.karten[i].ort.is_equal_approx(welten[i].position)), "Jede steht an ihrem Platz")
	_pruefe(web.karten[0].aussehen == web.karten[1].aussehen and web.karten[2].aussehen.wiese.is_equal_approx(Color.BLUE), "Gleiches Aussehen reist einmal, eigenes bleibt eigen")
	_pruefe(web.karten[0].daten.typen[0].name == "Eigener Turm" and web.karten[1].daten.typen[0].name == "Nur nebenan", "Ungespeicherte Typen zweier Karten werden nicht verwechselt")
	# Der eigene Baum von nebenan laesst sich auch auf die erste Karte setzen.
	web.karten[0].daten.typen.append(web.karten[1].daten.typen[0])
	web.karten[0].daten.objekte.append(PackedFloat32Array(range(TerrainDaten.SCHRITT)))
	web.karten[1].daten.hoehen[500] = 7.0
	var senden: Array[Dictionary] = []
	for i in 2:
		senden.append({ daten = web.karten[i].daten, karte = web.karten[i].karte, stand = web.karten[i].stand, ersetzt = false })
	var alt := [Paket.stand(t.daten), Paket.stand(welten[2].daten)]
	var schritte := []
	var bisher := tablet.uebernimm
	tablet.uebernimm = func(liste: Array[Dictionary], objekte: Array[Dictionary]) -> void:
		schritte.append(liste.size())
		bisher.call(liste, objekte)
	var a := await _hole(url, mit, Paket.packe_antwort(senden))
	_pruefe(a.code == 200 and schritte == [2] and t.daten.typen[-1] == baum and welten[1].daten.hoehen[500] == 7.0, "Beide geaenderten Karten kommen in einem Schritt an %s" % a.inhalt.get_string_from_utf8().left(200))
	_pruefe(Paket.stand(welten[2].daten) == alt[1], "Die dritte bleibt, wie sie ist")
	var staende: Dictionary = JSON.parse_string(a.inhalt.get_string_from_utf8()).staende
	_pruefe(staende == { senden[0].karte: Paket.stand(t.daten), senden[1].karte: Paket.stand(welten[1].daten) }, "Zu jeder kommt der neue Stand zurueck")
	# Eine davon hat sich in Godot geaendert: Nur nach ihr wird gefragt.
	for s in senden:
		s.stand = staende[s.karte]
		s.daten.hoehen[900] = 3.0
	welten[1].daten.hoehen[1] = 5.0
	a = await _hole(url, mit, Paket.packe_antwort(senden))
	_pruefe(fragen.size() == 1 and fragen[0][0].contains("Nachbar1") and not fragen[0][0].contains(String(t.name) + "“"), "Gefragt wird nur nach der, die sich geaendert hat")
	_pruefe(t.daten.hoehen[900] == 3.0 and welten[1].daten.hoehen[900] == 0.0, "Die andere ist schon da")
	fragen[0][1].call(true)
	_pruefe(welten[1].daten.hoehen[900] == 3.0, "Nach dem Ja auch sie")
	senden[1].karte = "gibt es nicht"
	senden[0].daten.hoehen[900] = 9.0
	a = await _hole(url, mit, Paket.packe_antwort(senden))
	_pruefe(a.code == 409 and t.daten.hoehen[900] == 3.0, "Fehlt eine in Godot, kommt keine an")
	tablet.uebernimm = bisher
	for i in [1, 2]:
		welten[i].free()
	_pruefe(tablet.gruppe().size() == 1, "Geloeschte Nachbarn sind nicht mehr dabei")


func _pruefe_download() -> void:
	print("Seite im Entwicklungsprojekt")
	var a := Aktualisierung.new()
	root.add_child(a)
	a.webseite_gebaut = "user://gibt_es_nicht.zip"
	_pruefe((await a.lade_webseite()).fehler != "", "Ohne gebaute Seite gibt es einen Hinweis")
	a.queue_free()

#endregion
