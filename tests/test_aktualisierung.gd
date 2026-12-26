extends SceneTree
## Prueft den Update-Knopf gegen einen Testserver auf diesem Rechner. Geht nie ins Internet.
## Aufruf: godot --headless --path . --script res://tests/test_aktualisierung.gd

const Aktualisierung := preload("res://addons/terrain_editor/aktualisierung.gd")
const RAUM := "user://update_test"

var _fehler := 0
var _anzahl := 0
var _server := TCPServer.new()
var _offen: Array = []
var _antworten := {} ## Pfad -> [Code, Zusatzkopf, Inhalt]
var _basis := ""
var _a: Aktualisierung


func _init() -> void:
	_laufe.call_deferred()


func _laufe() -> void:
	_server.listen(0, "127.0.0.1")
	_basis = "http://127.0.0.1:%d" % _server.get_local_port()
	process_frame.connect(_bediene)
	Aktualisierung._leere(RAUM)
	_a = Aktualisierung.new()
	_a.api = _basis + "/latest"
	_a.paket_quelle = _basis + "/download/"
	_a.ziel = RAUM + "/projekt/addons/terrain_editor"
	_a.arbeit = RAUM + "/arbeit"
	root.add_child(_a)
	_pruefe_versionen()
	_pruefe_pfade()
	_pruefe_pakete()
	await _pruefe_abfragen()
	await _pruefe_download()
	await _pruefe_webseite()
	_pruefe_installation()
	_a.queue_free()
	await process_frame
	Aktualisierung._leere(RAUM)
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe(gut: bool, was: String) -> void:
	_anzahl += 1
	if not gut:
		_fehler += 1
	print("  %s  %s" % ["ok    " if gut else "FEHLER", was])


#region Testserver

func _bediene() -> void:
	while _server.is_connection_available():
		_offen.append([_server.take_connection(), ""])
	for v: Array in _offen.duplicate():
		var s: StreamPeerTCP = v[0]
		s.poll()
		if s.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_offen.erase(v)
			continue
		if s.get_available_bytes() > 0:
			v[1] += s.get_utf8_string(s.get_available_bytes())
		if not v[1].contains("\r\n\r\n"):
			continue
		var pfad: String = v[1].get_slice(" ", 1)
		var a: Array = _antworten.get(pfad, [404, [], "{}".to_utf8_buffer()])
		var kopf := "HTTP/1.1 %d X\r\nContent-Length: %d\r\nConnection: close\r\n" % [a[0], a[2].size()]
		for z: String in a[1]:
			kopf += z + "\r\n"
		s.put_data((kopf + "\r\n").to_utf8_buffer())
		s.put_data(a[2])
		_offen.erase(v)


func _release(version: String, mehr := {}) -> void:
	var paket := { name = "godot_terrain_editor.zip", browser_download_url = _basis + "/download/godot_terrain_editor.zip" }
	paket.merge(mehr, true)
	_antworten["/latest"] = [200, [], JSON.stringify({ tag_name = version, body = "Neu: alles", assets = [{ name = "Source code" }, paket] }).to_utf8_buffer()]

#endregion

func _zip(dateien: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(RAUM)
	var pfad := RAUM + "/test.zip"
	var z := ZIPPacker.new()
	z.open(pfad)
	for name_: String in dateien:
		z.start_file(name_)
		z.write_file(dateien[name_] if dateien[name_] is PackedByteArray else str(dateien[name_]).to_utf8_buffer())
		z.close_file()
	z.close()
	return pfad


func _inhalt(version: String, mehr := {}) -> Dictionary:
	var d := {
		"addons/terrain_editor/plugin.cfg": "[plugin]\nname=\"x\"\nversion=\"%s\"\nscript=\"plugin.gd\"\n" % version,
		"addons/terrain_editor/plugin.gd": "@tool\nextends EditorPlugin\n",
		"addons/terrain_editor/unter/neu.txt": "neu " + "x".repeat(4000),
	}
	d.merge(mehr, true)
	return d


func _pruefe_versionen() -> void:
	print("Versionen")
	_pruefe(Aktualisierung.ist_neuer("1.10", "1.9") and not Aktualisierung.ist_neuer("1.9", "1.10"), "1.10 ist neuer als 1.9")
	_pruefe(Aktualisierung.ist_neuer("v2.0.0", "1.99.99") and Aktualisierung.ist_neuer("1.5.1", "1.5") and not Aktualisierung.ist_neuer("1.5.0", "1.5"), "v2.0.0 > 1.99.99, 1.5.1 > 1.5, 1.5.0 = 1.5")
	_pruefe(Aktualisierung.lies_version("v1.2.3") == "1.2.3" and Aktualisierung.lies_version("neu") == "" and Aktualisierung.lies_version("1.2; rm") == "", "Nur echte Versionsnummern zaehlen")


func _pruefe_pfade() -> void:
	print("Pfade")
	var gut := ["addons/", "addons/terrain_editor/", "addons/terrain_editor/plugin.cfg", "addons/terrain_editor/icons/a.svg.import"]
	var schlecht := ["", "/", "project.godot", "terrain_objekte/x.tres", "addons/anderes/x.gd", "addons/terrain_editor", "addons/terrain_editor/../../project.godot", "addons/terrain_editor/..", "addons/terrain_editor/a/../../b", "/addons/terrain_editor/x", "C:/addons/terrain_editor/x", "addons/terrain_editor/C:x", "addons\\terrain_editor\\x", "addons/terrain_editor/..\\..\\x", "addons/terrain_editor//x", "addons/terrain_editor/./x", "addons/terrain_editor/x.gd ", "addons/terrain_editor/x.gd.", "addons/terrain_editor/.. /x", "addons/terrain_editor/NUL.txt", "addons/terrain_editor/com1", "addons/terrain_editor/a\nb", "addons/terrain_editor_boese/x", "ADDONS/terrain_editor/x"]
	_pruefe(gut.all(Aktualisierung.ist_pfad_erlaubt), "Normale Pfade sind erlaubt")
	var durch := schlecht.filter(Aktualisierung.ist_pfad_erlaubt)
	_pruefe(durch.is_empty(), "%d gefaehrliche Pfade werden abgelehnt %s" % [schlecht.size(), durch if durch else ""])


func _pruefe_pakete() -> void:
	print("Pakete")
	var p := Aktualisierung.pruefe_paket(_zip(_inhalt("1.6.0")), "1.6.0")
	_pruefe(p.fehler == "" and p.dateien.size() == 3 and p.dateien["unter/neu.txt"].get_string_from_utf8().begins_with("neu"), "Ein gutes Paket geht durch")
	for fall: Array in [["project.godot", "fremde Datei"], ["addons/terrain_editor/../../boese.gd", "Ausbruch mit .."], ["terrain_objekte/eigenes.tres", "terrain_objekte"], ["addons/terrain_editor/PLUGIN.GD", "doppelte Datei in anderer Schreibweise"]]:
		p = Aktualisierung.pruefe_paket(_zip(_inhalt("1.6.0", { fall[0]: "x" })), "1.6.0")
		_pruefe(p.fehler != "" and not p.has("dateien"), "Abgelehnt: %s" % fall[1])
	_pruefe(Aktualisierung.pruefe_paket(_zip(_inhalt("1.4.0")), "1.6.0").fehler.contains("1.4.0 statt 1.6.0"), "Abgelehnt: falsche Version im Paket")
	var ohne := _inhalt("1.6.0")
	ohne.erase("addons/terrain_editor/plugin.gd")
	_pruefe(Aktualisierung.pruefe_paket(_zip(ohne), "1.6.0").fehler.contains("vollständig"), "Abgelehnt: plugin.gd fehlt")
	var gut := FileAccess.get_file_as_bytes(_zip(_inhalt("1.6.0")))
	var durch := 0
	# An vielen Stellen je ein Byte kippen: Entweder faellt es auf, oder der Inhalt ist trotzdem unveraendert.
	var soll: Dictionary = Aktualisierung.pruefe_paket(_schreibe_zip(gut), "1.6.0").dateien
	Engine.print_error_messages = false
	for i in range(0, gut.size(), 3):
		var kaputt := gut.duplicate()
		kaputt[i] ^= 0x5a
		p = Aktualisierung.pruefe_paket(_schreibe_zip(kaputt), "1.6.0")
		if p.fehler == "" and p.dateien != soll:
			durch += 1
	Engine.print_error_messages = true
	_pruefe(durch == 0, "Kein gekipptes Byte veraendert unbemerkt den Inhalt (%d Stellen)" % (gut.size() / 3))
	_pruefe(Aktualisierung.pruefe_paket(_schreibe_zip(gut.slice(0, gut.size() / 2)), "1.6.0").fehler != "", "Abgelehnt: abgeschnittene Datei")
	_pruefe(Aktualisierung.pruefe_paket(_schreibe_zip("<html>Fehler</html>".to_utf8_buffer()), "1.6.0").fehler != "", "Abgelehnt: gar kein ZIP")


func _schreibe_zip(bytes: PackedByteArray) -> String:
	var pfad := RAUM + "/roh.zip"
	var f := FileAccess.open(pfad, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return pfad


func _pruefe_abfragen() -> void:
	print("Antworten von GitHub")
	_antworten.clear()
	var i := await _a.frage_ab()
	_pruefe(i.fehler.contains("kein veröffentlichtes Release"), "Fehlendes Release: " + i.fehler)
	_antworten["/latest"] = [403, ["X-RateLimit-Remaining: 0", "X-RateLimit-Reset: 1800000000"], "{}".to_utf8_buffer()]
	i = await _a.frage_ab()
	_pruefe(i.fehler.contains("Uhr geht es wieder"), "Anfragelimit: " + i.fehler)
	_antworten["/latest"] = [500, [], PackedByteArray()]
	i = await _a.frage_ab()
	_pruefe(i.fehler.contains("500"), "Serverfehler: " + i.fehler)
	_antworten["/latest"] = [200, [], "kein json".to_utf8_buffer()]
	i = await _a.frage_ab()
	_pruefe(i.fehler.contains("unlesbar"), "Unlesbare Antwort: " + i.fehler)
	_release("v1.6.0", { name = "anderes.zip" })
	i = await _a.frage_ab()
	_pruefe(i.fehler.contains("kein Paket"), "Paket fehlt: " + i.fehler)
	_release("v1.6.0", { browser_download_url = "http://boese.example/godot_terrain_editor.zip" })
	i = await _a.frage_ab()
	_pruefe(i.fehler.contains("unerwarteten Adresse"), "Fremde Adresse: " + i.fehler)
	_release("v1.6.0")
	i = await _a.frage_ab()
	_pruefe(i.fehler == "" and i.version == "1.6.0" and i.notizen == "Neu: alles", "Neues Release wird gelesen")
	var echt := _a.api
	_a.api = "http://127.0.0.1:1/latest"
	i = await _a.frage_ab()
	_pruefe(i.fehler.contains("Internetverbindung"), "Kein Netz: " + i.fehler)
	_a.api = echt


func _pruefe_download() -> void:
	print("Download")
	var bytes := FileAccess.get_file_as_bytes(_zip(_inhalt("1.6.0")))
	_antworten["/download/godot_terrain_editor.zip"] = [200, [], bytes]
	var hasch := FileAccess.get_sha256(RAUM + "/test.zip")
	_release("v1.6.0", { size = bytes.size(), digest = "sha256:" + hasch })
	var l := await _a.lade(await _a.frage_ab())
	_pruefe(l.fehler == "" and FileAccess.get_file_as_bytes(l.pfad) == bytes, "Paket kommt unveraendert an")
	_release("v1.6.0", { size = bytes.size(), digest = "sha256:" + "0".repeat(64) })
	l = await _a.lade(await _a.frage_ab())
	_pruefe(l.fehler.contains("Prüfsumme"), "Falsche Pruefsumme: " + l.fehler)
	_release("v1.6.0", { size = bytes.size() + 5 })
	l = await _a.lade(await _a.frage_ab())
	_pruefe(l.fehler.contains("unvollständig"), "Falsche Groesse: " + l.fehler)
	_antworten.erase("/download/godot_terrain_editor.zip")
	l = await _a.lade(await _a.frage_ab())
	_pruefe(l.fehler.contains("404"), "Paket nicht da: " + l.fehler)


## Die Seite fuer das Tablet muss zur installierten Version passen, nicht zur neuesten.
func _pruefe_webseite() -> void:
	print("Seite fuer das Tablet")
	_lege_alte_version_an()
	_a.webseite = RAUM + "/webseite"
	_a.entwicklung = RAUM + "/gibt_es_nicht"
	var bytes := FileAccess.get_file_as_bytes(_zip({ "index.html": "<h1>Seite</h1>" }))
	var asset := { name = Aktualisierung.WEBPAKET, browser_download_url = _basis + "/download/" + Aktualisierung.WEBPAKET, size = bytes.size(), digest = "sha256:" + FileAccess.get_sha256(RAUM + "/test.zip") }
	var l := await _a.lade_webseite()
	_pruefe(l.fehler != "", "Kein Release zu dieser Version: " + l.fehler)
	_antworten["/tags/v1.5.0"] = [200, [], JSON.stringify({ tag_name = "v1.5.0", assets = [{ name = Aktualisierung.PAKET }, asset] }).to_utf8_buffer()]
	_antworten["/download/" + Aktualisierung.WEBPAKET] = [200, [], "kaputt".to_utf8_buffer()]
	l = await _a.lade_webseite()
	_pruefe(l.fehler != "" and not FileAccess.file_exists(_a.webseite + "/1.5.0.zip"), "Kaputter Download bleibt nicht liegen: " + l.fehler)
	_antworten["/download/" + Aktualisierung.WEBPAKET] = [200, [], bytes]
	_a._schreibe(_a.webseite + "/1.4.0.zip", "alt".to_utf8_buffer())
	l = await _a.lade_webseite()
	_pruefe(l.fehler == "" and FileAccess.get_file_as_bytes(l.pfad) == bytes, "Laedt die Seite zur installierten Version %s" % l.fehler)
	_pruefe(not FileAccess.file_exists(_a.webseite + "/1.4.0.zip"), "Seiten aelterer Versionen sind weg")
	_antworten.erase("/tags/v1.5.0")
	l = await _a.lade_webseite()
	_pruefe(l.fehler == "", "Beim zweiten Mal geht es ohne Netz")
	_antworten.clear()


func _lege_alte_version_an() -> void:
	Aktualisierung._leere(RAUM + "/projekt")
	for datei: Array in [["plugin.cfg", "[plugin]\nversion=\"1.5.0\"\n"], ["plugin.gd", "alt"], ["veraltet.gd", "weg damit"], ["alter_ordner/x.txt", "weg damit"]]:
		_a._schreibe(_a.ziel.path_join(datei[0]), datei[1].to_utf8_buffer())
	_a._schreibe(RAUM + "/projekt/terrain_objekte/eigenes.tres", "meins".to_utf8_buffer())
	_a._schreibe(RAUM + "/projekt/karte.res", "karte".to_utf8_buffer())


func _stand() -> Dictionary:
	var aus := {}
	for datei in Aktualisierung._liste(RAUM + "/projekt"):
		aus[datei] = FileAccess.get_file_as_string(RAUM + "/projekt/" + datei)
	return aus


func _pruefe_installation() -> void:
	print("Installieren")
	_lege_alte_version_an()
	var dateien: Dictionary = Aktualisierung.pruefe_paket(_zip(_inhalt("1.6.0")), "1.6.0").dateien
	_pruefe(_a.version() == "1.5.0" and _a.installiere(dateien) == "" and _a.version() == "1.6.0", "Aus 1.5.0 wird 1.6.0")
	var jetzt := _stand()
	_pruefe(not jetzt.has("addons/terrain_editor/veraltet.gd") and not DirAccess.dir_exists_absolute(_a.ziel + "/alter_ordner"), "Veraltete Dateien und leere Ordner sind weg")
	_pruefe(jetzt["terrain_objekte/eigenes.tres"] == "meins" and jetzt["karte.res"] == "karte", "terrain_objekte und Karten sind unberuehrt")
	_pruefe(FileAccess.get_file_as_string(_a.arbeit + "/sicherung/plugin.gd") == "alt", "Die alte Version liegt in der Sicherung")

	_lege_alte_version_an()
	var vorher := _stand()
	# Ein Ordner mit Inhalt steht einer Datei im Weg, das Schreiben schlaegt mittendrin fehl.
	_a._schreibe(_a.ziel + "/zz_blockiert.gd/x", "x".to_utf8_buffer())
	vorher = _stand()
	var mit_block := dateien.duplicate()
	mit_block["zz_blockiert.gd"] = "neu".to_utf8_buffer()
	var fehler := _a.installiere(mit_block)
	_pruefe(fehler.contains("wiederhergestellt") and _stand() == vorher and _a.version() == "1.5.0", "Bei einem Schreibfehler ist danach alles wie vorher")

	_a.entwicklung = RAUM + "/projekt/karte.res"
	_pruefe(_a.ist_entwicklungsprojekt(), "Entwicklungsprojekt wird erkannt")
	_a.entwicklung = "res://tools/gibt_es_nicht.gd"
	_pruefe(not _a.ist_entwicklungsprojekt(), "Normale Projekte nicht")
	_pruefe(Aktualisierung.REPO == "Stein-N/Goddot-Terrain-Editor", "Die echte Adresse zeigt auf das richtige Repository")
