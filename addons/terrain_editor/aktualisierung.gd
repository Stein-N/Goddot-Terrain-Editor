@tool
extends Node
## Sucht auf Knopfdruck nach einer neuen Version und ersetzt den Addon-Ordner.
##
## Ins Netz geht das Addon nur ueber starte(). Geschrieben wird erst, wenn das ganze Paket geprueft ist,
## und nur in addons/terrain_editor. Eigene Inhalte in terrain_objekte und Karten fasst dieses Skript nie an.

## Neuer Text fuer den Knopf und ob gerade etwas laeuft.
signal zustand(text: String, beschaeftigt: bool)
signal _entschieden(ja: bool)

const REPO := "Stein-N/Goddot-Terrain-Editor"
const PAKET := "godot_terrain_editor.zip"
const WEBPAKET := "godot_terrain_editor_web.zip" ## Die Seite fuer das Tablet. Mit 13 MB ist sie zu gross, um im Addon zu stecken.
const ORDNER := "addons/terrain_editor/"
const KENNUNG := "User-Agent: goddot-terrain-editor-updater"
const MAX_PAKET := 64 * 1024 * 1024
const MAX_ENTPACKT := 256 * 1024 * 1024
const MAX_DATEIEN := 5000

var api := "https://api.github.com/repos/%s/releases/latest" % REPO
var paket_quelle := "https://github.com/%s/releases/download/" % REPO ## Nur von hier werden Pakete geladen.
var ziel := "res://addons/terrain_editor"
var arbeit := "res://.godot/terrain_editor_update" ## Fuer Paket und Sicherung. Godot beachtet .godot nicht.
var webseite := "res://.godot/terrain_editor_web" ## Hier liegt die geladene Seite fuer das Tablet.
var webseite_gebaut := "res://release/" + WEBPAKET ## Im Entwicklungsprojekt baut sie tools/web_bauen.gd.
var entwicklung := "res://tools/release_bauen.gd" ## Gibt es diese Datei, ist es das Entwicklungsprojekt.

var _laeuft := false


#region Ablauf im Editor

func knopf_text() -> String:
	return "Version %s · Update suchen" % version()


func starte() -> void:
	if _laeuft:
		return
	_laeuft = true
	await _ablauf()
	_laeuft = false
	zustand.emit(knopf_text(), false)


func _ablauf() -> void:
	zustand.emit("Suche nach Updates …", true)
	var info := await frage_ab()
	if info.fehler:
		await _zeige(info.fehler)
		return
	if not ist_neuer(info.version, version()):
		await _zeige("Du hast schon die neueste Version (%s)." % version())
		return
	if ist_entwicklungsprojekt():
		await _zeige("Version %s ist verfügbar.\n\nDas hier ist aber das Entwicklungsprojekt des Addons, darum wird nichts überschrieben." % info.version)
		return
	if not await _frage(info):
		return
	if _hat_namenlose_szenen():
		await _zeige("Mindestens eine offene Szene wurde noch nie gespeichert. Speichere sie zuerst, damit beim Neustart nichts verloren geht.")
		return
	zustand.emit("Lade Version %s …" % info.version, true)
	var geladen := await lade(info)
	if geladen.fehler:
		await _zeige(geladen.fehler)
		return
	zustand.emit("Prüfe das Paket …", true)
	await get_tree().process_frame
	var paket := pruefe_paket(geladen.pfad, info.version)
	if paket.fehler:
		await _zeige("Das heruntergeladene Paket ist beschädigt oder ungültig:\n%s\n\nEs wurde nichts verändert." % paket.fehler)
		return
	zustand.emit("Installiere …", true)
	await get_tree().process_frame
	EditorInterface.save_all_scenes() # Schon vorher sichern, falls beim Ersetzen etwas dazwischenkommt.
	var fehler := installiere(paket.dateien)
	if fehler:
		await _zeige(fehler)
		return
	EditorInterface.save_all_scenes()
	EditorInterface.restart_editor(true)


## Liefert die Seite fuer das Tablet passend zur Version des Addons: { fehler, pfad }.
func lade_webseite() -> Dictionary:
	if ist_entwicklungsprojekt():
		var ordner := DirAccess.open(ziel.get_base_dir())
		if ordner and ordner.is_link(ziel): # Das Addon ist nur verknuepft, die Seite liegt beim Original.
			webseite_gebaut = ordner.read_link(ziel).get_base_dir().get_base_dir().path_join("release/" + WEBPAKET)
		return { fehler = "" if FileAccess.file_exists(webseite_gebaut) else "Die Seite für das Tablet ist noch nicht gebaut, siehe tools/web_bauen.gd.", pfad = webseite_gebaut }
	var pfad := webseite.path_join("%s.zip" % version())
	if FileAccess.file_exists(pfad):
		return { fehler = "", pfad = pfad }
	if _laeuft:
		return { fehler = "Es läuft gerade schon ein Download." }
	_laeuft = true
	zustand.emit("Lade die Seite für das Tablet …", true)
	var info := await frage_ab(api.trim_suffix("latest") + "tags/v" + version(), WEBPAKET)
	var geladen: Dictionary = info if info.fehler else await lade(info, WEBPAKET)
	_laeuft = false
	zustand.emit(knopf_text(), false)
	if geladen.fehler:
		return { fehler = geladen.fehler }
	var zip := ZIPReader.new()
	if zip.open(geladen.pfad) != OK or not zip.file_exists("index.html"):
		return { fehler = "Die heruntergeladene Seite für das Tablet ist beschädigt. Versuche es noch einmal." }
	zip.close()
	_leere(webseite) # Seiten aelterer Versionen passen nicht mehr.
	DirAccess.make_dir_recursive_absolute(webseite)
	if DirAccess.rename_absolute(geladen.pfad, pfad) != OK:
		return { fehler = "Die Seite für das Tablet konnte nicht gespeichert werden." }
	return { fehler = "", pfad = pfad }


func ist_entwicklungsprojekt() -> bool:
	var ordner := DirAccess.open(ziel.get_base_dir())
	return FileAccess.file_exists(entwicklung) or (ordner != null and ordner.is_link(ziel))


func _hat_namenlose_szenen() -> bool:
	for wurzel in EditorInterface.get_open_scene_roots():
		if wurzel.scene_file_path.is_empty():
			return true
	return false


func _zeige(text: String) -> void:
	var d := AcceptDialog.new()
	d.title = "Goddot Terrain Editor"
	d.dialog_text = text
	d.dialog_autowrap = true
	d.get_label().custom_minimum_size.x = 420 * EditorInterface.get_editor_scale()
	d.ok_button_text = "Schließen"
	await _oeffne(d)


## Zeigt neue Version und Release-Notizen. Die Notizen erscheinen als reiner Text.
func _frage(info: Dictionary) -> bool:
	var skala := EditorInterface.get_editor_scale()
	var d := ConfirmationDialog.new()
	d.title = "Update verfügbar"
	d.ok_button_text = "Aktualisieren und neu starten"
	d.cancel_button_text = "Nicht jetzt"
	var spalte := VBoxContainer.new()
	d.add_child(spalte)
	var kopf := Label.new()
	kopf.text = "Version %s ist da. Du hast %s." % [info.version, version()]
	spalte.add_child(kopf)
	var notizen := TextEdit.new()
	notizen.text = info.notizen if info.notizen else "Zu dieser Version gibt es keine Notizen."
	notizen.editable = false
	notizen.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notizen.custom_minimum_size = Vector2(520, 220) * skala
	notizen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spalte.add_child(notizen)
	var hinweis := Label.new()
	hinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hinweis.custom_minimum_size.x = 520 * skala # Ohne feste Breite wuerde der Dialog riesig hoch.
	hinweis.text = "Ersetzt wird nur addons/terrain_editor, eigene Änderungen in diesem Ordner gehen verloren. Karten und terrain_objekte bleiben unberührt. Offene Szenen werden gespeichert, danach startet Godot neu."
	spalte.add_child(hinweis)
	return await _oeffne(d)


func _oeffne(d: AcceptDialog) -> bool:
	d.confirmed.connect(func() -> void: _entschieden.emit(true))
	d.canceled.connect(func() -> void: _entschieden.emit(false))
	EditorInterface.popup_dialog_centered(d)
	var ja: bool = await _entschieden
	d.queue_free()
	return ja

#endregion

#region Netz

## Fragt das neueste Release ab, auf Wunsch ein bestimmtes: { fehler, version, notizen, url, groesse, sha256 }.
func frage_ab(adresse := api, paket := PAKET) -> Dictionary:
	var antwort := await _hole(adresse, "", 1024 * 1024)
	if antwort.fehler:
		return { fehler = antwort.fehler }
	match antwort.code:
		200:
			pass
		404:
			return { fehler = "Es gibt noch kein veröffentlichtes Release." }
		403, 429:
			return { fehler = _limit_text(antwort.kopf) }
		_:
			return { fehler = "GitHub antwortet gerade nicht wie erwartet (Code %d). Versuche es später noch einmal." % antwort.code }
	var leser := JSON.new()
	var daten: Variant = leser.data if leser.parse(antwort.inhalt.get_string_from_utf8()) == OK else null
	if not daten is Dictionary:
		return { fehler = "Die Antwort von GitHub ist unlesbar. Versuche es später noch einmal." }
	var neu := lies_version(str(daten.get("tag_name", "")))
	if neu.is_empty():
		return { fehler = "Das neueste Release hat keine gültige Versionsnummer." }
	var dateien: Variant = daten.get("assets")
	if dateien is Array:
		for datei: Variant in dateien:
			if not datei is Dictionary or datei.get("name") != paket:
				continue
			var url := str(datei.get("browser_download_url", ""))
			if not url.begins_with(paket_quelle) or url.contains(".."):
				return { fehler = "Das Paket liegt an einer unerwarteten Adresse und wird nicht geladen." }
			var pruefsumme := str(datei.get("digest", ""))
			return {
				fehler = "", version = neu, notizen = str(daten.get("body", "") if daten.get("body") else ""), url = url,
				groesse = int(datei.get("size", 0)),
				sha256 = pruefsumme.trim_prefix("sha256:") if pruefsumme.begins_with("sha256:") else "",
			}
	return { fehler = "Version %s enthält kein Paket %s." % [neu, paket] }


## Laedt das Paket in den Arbeitsordner: { fehler, pfad }.
func lade(info: Dictionary, paket := PAKET) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(arbeit)
	var pfad := arbeit.path_join(paket)
	if FileAccess.file_exists(pfad):
		DirAccess.remove_absolute(pfad)
	var antwort := await _hole(info.url, pfad, MAX_PAKET)
	if antwort.fehler:
		return { fehler = antwort.fehler }
	if antwort.code != 200:
		return { fehler = "Das Paket lässt sich nicht herunterladen (Code %d)." % antwort.code }
	var groesse := FileAccess.get_size(pfad) if FileAccess.file_exists(pfad) else 0
	if groesse <= 0 or (info.groesse > 0 and groesse != info.groesse):
		return { fehler = "Der Download ist unvollständig. Es wurde nichts verändert, versuche es noch einmal." }
	if info.sha256 and FileAccess.get_sha256(pfad) != info.sha256:
		return { fehler = "Die Prüfsumme des Downloads stimmt nicht. Es wurde nichts verändert, versuche es noch einmal." }
	return { fehler = "", pfad = pfad }


func _hole(url: String, datei: String, hoechstens: int) -> Dictionary:
	var anfrage := HTTPRequest.new()
	anfrage.timeout = 20.0 if datei.is_empty() else 180.0
	anfrage.body_size_limit = hoechstens
	anfrage.download_file = datei
	add_child(anfrage)
	var antwort := { fehler = "", code = 0, kopf = PackedStringArray(), inhalt = PackedByteArray() }
	if anfrage.request(url, [KENNUNG, "Accept: application/vnd.github+json" if datei.is_empty() else "Accept: application/octet-stream"]) != OK:
		antwort.fehler = "Die Anfrage an GitHub konnte nicht gestartet werden."
	else:
		var ergebnis: Array = await anfrage.request_completed
		antwort.code = ergebnis[1]
		antwort.kopf = ergebnis[2]
		antwort.inhalt = ergebnis[3]
		match ergebnis[0]:
			HTTPRequest.RESULT_SUCCESS:
				pass
			HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
				antwort.fehler = "Die Datei ist unerwartet groß und wird nicht geladen."
			HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN, HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
				antwort.fehler = "Das Paket konnte nicht gespeichert werden. Ist die Festplatte voll oder schreibgeschützt?"
			HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
				antwort.fehler = "Die sichere Verbindung zu GitHub ist fehlgeschlagen. Prüfe Datum und Uhrzeit deines Computers."
			_:
				antwort.fehler = "Keine Verbindung zu GitHub. Prüfe deine Internetverbindung und versuche es noch einmal."
	anfrage.queue_free()
	return antwort


func _limit_text(kopf: PackedStringArray) -> String:
	for zeile in kopf:
		if zeile.to_lower().begins_with("x-ratelimit-reset:"):
			var wann := zeile.get_slice(":", 1).strip_edges().to_int()
			if wann > 0:
				var uhr := Time.get_datetime_dict_from_unix_time(wann + Time.get_time_zone_from_system().bias * 60)
				return "GitHub nimmt gerade keine weiteren Anfragen an. Ab %02d:%02d Uhr geht es wieder." % [uhr.hour, uhr.minute]
	return "GitHub nimmt gerade keine weiteren Anfragen an. Versuche es in einer Stunde noch einmal."

#endregion

#region Versionen

func version() -> String:
	var cfg := ConfigFile.new()
	return str(cfg.get_value("plugin", "version", "?")) if cfg.load(ziel.path_join("plugin.cfg")) == OK else "?"


## Macht aus "v1.10.0" die Version "1.10.0". Leer, wenn es keine ist.
static func lies_version(text: String) -> String:
	var muster := RegEx.create_from_string("^v?(\\d{1,6}(?:\\.\\d{1,6}){0,3})$")
	var treffer := muster.search(text.strip_edges())
	return treffer.get_string(1) if treffer else ""


## Vergleicht Zahl fuer Zahl: 1.10 ist neuer als 1.9.
static func ist_neuer(neu: String, alt: String) -> bool:
	var a := lies_version(neu).split(".")
	var b := lies_version(alt).split(".")
	for i in maxi(a.size(), b.size()):
		var x := a[i].to_int() if i < a.size() else 0
		var y := b[i].to_int() if i < b.size() else 0
		if x != y:
			return x > y
	return false

#endregion

#region Paket pruefen

## Prueft ein Paket komplett im Speicher: { fehler, dateien }. "dateien" sind Pfade im Addon-Ordner mit ihrem Inhalt.
## Installiert wird genau dieser gepruefte Inhalt, die ZIP-Datei wird danach nicht noch einmal gelesen.
static func pruefe_paket(pfad: String, erwartet: String) -> Dictionary:
	var verzeichnis := _lies_verzeichnis(pfad)
	if verzeichnis.fehler:
		return { fehler = verzeichnis.fehler }
	var zip := ZIPReader.new()
	if zip.open(pfad) != OK:
		return { fehler = "Die ZIP-Datei lässt sich nicht öffnen." }
	var dateien := {}
	var gesehen := {}
	for eintrag: Dictionary in verzeichnis.eintraege:
		var name_: String = eintrag.name
		if not ist_pfad_erlaubt(name_):
			zip.close()
			return { fehler = "Unerlaubter Pfad im Paket: %s" % name_.left(120).c_escape() }
		if name_.ends_with("/"):
			continue
		if gesehen.has(name_.to_lower()):
			zip.close()
			return { fehler = "Doppelte Datei im Paket: %s" % name_ }
		gesehen[name_.to_lower()] = true
		var inhalt := zip.read_file(name_)
		if inhalt.size() != eintrag.groesse or _crc32(inhalt) != eintrag.crc:
			zip.close()
			return { fehler = "Beschädigte Datei im Paket: %s" % name_ }
		dateien[name_.trim_prefix(ORDNER)] = inhalt
	zip.close()
	if not dateien.has("plugin.cfg") or not dateien.has("plugin.gd"):
		return { fehler = "Das Paket enthält das Addon nicht vollständig." }
	var cfg := ConfigFile.new()
	if cfg.parse(dateien["plugin.cfg"].get_string_from_utf8()) != OK:
		return { fehler = "Die plugin.cfg im Paket ist unlesbar." }
	var drin := lies_version(str(cfg.get_value("plugin", "version", "")))
	if drin.is_empty() or ist_neuer(drin, erwartet) or ist_neuer(erwartet, drin):
		return { fehler = "Das Paket enthält Version %s statt %s." % [drin if drin else "?", erwartet] }
	return { fehler = "", dateien = dateien }


## Erlaubt sind nur einfache Pfade unter addons/terrain_editor/.
static func ist_pfad_erlaubt(name_: String) -> bool:
	if name_ in ["addons/", ORDNER]:
		return true
	if not name_.begins_with(ORDNER) or name_.length() > 240:
		return false
	for i in name_.length():
		if name_.unicode_at(i) < 32 or name_[i] in ["\\", ":", "*", "?", "\"", "<", ">", "|"]:
			return false
	for teil in name_.trim_suffix("/").split("/"):
		# Windows schneidet Punkte und Leerzeichen am Ende ab und kennt reservierte Namen.
		if teil.is_empty() or teil.ends_with(".") or teil.ends_with(" ") or teil.begins_with(" "):
			return false
		var stamm := teil.get_slice(".", 0).to_upper()
		if stamm in ["CON", "PRN", "AUX", "NUL"] or (stamm.length() == 4 and stamm.left(3) in ["COM", "LPT"] and stamm[3].is_valid_int()):
			return false
	return true


## Liest das Inhaltsverzeichnis am Ende der ZIP-Datei selbst, um Namen und Pruefsummen unverfaelscht zu sehen.
static func _lies_verzeichnis(pfad: String) -> Dictionary:
	var kaputt := { fehler = "Die ZIP-Datei ist beschädigt." }
	var b := FileAccess.get_file_as_bytes(pfad)
	if b.size() < 22 or b.size() > MAX_PAKET:
		return kaputt
	var ende := -1
	for i in range(b.size() - 22, maxi(b.size() - 65558, -1), -1):
		if b[i] == 0x50 and b.decode_u32(i) == 0x06054b50:
			ende = i
			break
	if ende < 0:
		return kaputt
	var anzahl := b.decode_u16(ende + 10)
	var hier := b.decode_u32(ende + 16)
	if anzahl == 0 or anzahl > MAX_DATEIEN or hier >= ende:
		return kaputt
	var eintraege: Array[Dictionary] = []
	var summe := 0
	for k in anzahl:
		if hier + 46 > ende or b.decode_u32(hier) != 0x02014b50:
			return kaputt
		var laenge := b.decode_u16(hier + 28)
		var weiter := hier + 46 + laenge + b.decode_u16(hier + 30) + b.decode_u16(hier + 32)
		if weiter > ende or b.decode_u16(hier + 8) & 1:
			return kaputt # Abgeschnitten oder verschluesselt.
		# Jede Datei nennt ihren Namen zweimal. Pruefsummen decken ihn nicht ab, darum beide vergleichen.
		var kopf := b.decode_u32(hier + 42)
		if kopf + 30 + laenge > ende or b.decode_u32(kopf) != 0x04034b50 or b.decode_u16(kopf + 26) != laenge \
				or b.slice(kopf + 30, kopf + 30 + laenge) != b.slice(hier + 46, hier + 46 + laenge):
			return kaputt
		var groesse := b.decode_u32(hier + 24)
		summe += groesse
		if summe > MAX_ENTPACKT:
			return { fehler = "Das Paket ist entpackt unerwartet groß." }
		eintraege.append({
			name = b.slice(hier + 46, hier + 46 + laenge).get_string_from_utf8(),
			groesse = groesse, crc = b.decode_u32(hier + 16),
		})
		hier = weiter
	return { fehler = "", eintraege = eintraege }


static func _crc32(daten: PackedByteArray) -> int:
	var tafel := PackedInt64Array()
	tafel.resize(256)
	for i in 256:
		var w := i
		for k in 8:
			w = (w >> 1) ^ 0xEDB88320 if w & 1 else w >> 1
		tafel[i] = w
	var crc := 0xFFFFFFFF
	for byte in daten:
		crc = tafel[(crc ^ byte) & 0xFF] ^ (crc >> 8)
	return crc ^ 0xFFFFFFFF

#endregion

#region Installieren

## Ersetzt den Addon-Ordner durch die geprueften Dateien. Leerer Text heisst Erfolg.
## Schlaegt etwas fehl, kommt die alte Version aus der Sicherung zurueck.
func installiere(dateien: Dictionary) -> String:
	var alt := _liste(ziel)
	var sicherung := arbeit.path_join("sicherung")
	_leere(sicherung)
	for datei in alt:
		if not _schreibe(sicherung.path_join(datei), FileAccess.get_file_as_bytes(ziel.path_join(datei))):
			return "Die alte Version konnte nicht gesichert werden. Es wurde nichts verändert."
	var gelungen := true
	var reihenfolge := dateien.keys()
	# Die Versionsnummer zuletzt, damit ein abgebrochenes Update nicht als fertig gilt.
	reihenfolge.erase("plugin.cfg")
	reihenfolge.append("plugin.cfg")
	for datei: String in reihenfolge:
		if not _schreibe(ziel.path_join(datei), dateien[datei]):
			gelungen = false
			break
	if gelungen:
		for datei in alt:
			if not dateien.has(datei) and DirAccess.remove_absolute(ziel.path_join(datei)) != OK:
				gelungen = false
				break
	if gelungen:
		_entferne_leere_ordner(ziel)
		return ""
	if _stelle_wieder_her(alt, sicherung):
		return "Das Update konnte nicht geschrieben werden, die alte Version ist wiederhergestellt. Prüfe, ob der Ordner addons/terrain_editor schreibgeschützt oder in einem anderen Programm geöffnet ist."
	return "Das Update ist fehlgeschlagen, und die alte Version ließ sich nicht vollständig wiederherstellen. Schließe Godot und kopiere den Inhalt von\n%s\nnach addons/terrain_editor." % ProjectSettings.globalize_path(sicherung)


func _stelle_wieder_her(alt: PackedStringArray, sicherung: String) -> bool:
	var gut := true
	for datei in _liste(ziel):
		if not alt.has(datei):
			gut = DirAccess.remove_absolute(ziel.path_join(datei)) == OK and gut
	for datei in alt:
		var inhalt := FileAccess.get_file_as_bytes(sicherung.path_join(datei))
		if FileAccess.get_file_as_bytes(ziel.path_join(datei)) != inhalt or not FileAccess.file_exists(ziel.path_join(datei)):
			gut = _schreibe(ziel.path_join(datei), inhalt) and gut
	_entferne_leere_ordner(ziel)
	return gut


## Schreibt eine Datei und liest sie zur Kontrolle zurueck.
func _schreibe(pfad: String, inhalt: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(pfad.get_base_dir()) != OK:
		return false
	var datei := FileAccess.open(pfad, FileAccess.WRITE)
	if datei == null:
		return false
	datei.store_buffer(inhalt)
	var gut := datei.get_error() == OK
	datei.close()
	return gut and FileAccess.file_exists(pfad) and FileAccess.get_file_as_bytes(pfad) == inhalt


## Alle Dateien eines Ordners mit relativem Pfad. Verknuepfungen werden nicht verfolgt.
static func _liste(ordner: String, darin := "") -> PackedStringArray:
	var aus := PackedStringArray()
	var hier := DirAccess.open(ordner.path_join(darin))
	if hier == null:
		return aus
	hier.include_hidden = true
	for datei in hier.get_files():
		aus.append(darin.path_join(datei))
	for unter in hier.get_directories():
		if not hier.is_link(unter):
			aus.append_array(_liste(ordner, darin.path_join(unter)))
	return aus


static func _entferne_leere_ordner(ordner: String) -> void:
	for unter in DirAccess.get_directories_at(ordner):
		var pfad := ordner.path_join(unter)
		_entferne_leere_ordner(pfad)
		if DirAccess.get_files_at(pfad).is_empty() and DirAccess.get_directories_at(pfad).is_empty():
			DirAccess.remove_absolute(pfad)


static func _leere(ordner: String) -> void:
	for datei in _liste(ordner):
		DirAccess.remove_absolute(ordner.path_join(datei))
	if DirAccess.dir_exists_absolute(ordner):
		_entferne_leere_ordner(ordner)

#endregion
