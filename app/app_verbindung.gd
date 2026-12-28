extends Node
## Spricht mit dem Addon in Godot, ueber denselben Server und Schluessel wie die Webseite.

const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const Speicher := preload("app_speicher.gd")
const KEIN_GODOT := "Godot ist nicht zu erreichen. Läuft es noch, ist der Server dort an und bist du im selben WLAN? Darf die App auf dein lokales Netzwerk zugreifen? Das steht in den Einstellungen des iPads."
const LETZTES := "user://letztes_paket.bin" ## Damit geht es auch ohne Verbindung weiter.
const ANKLOPFEN := 6000 ## Millisekunden. Beim ersten Mal fragt iOS nach dem lokalen Netzwerk.
const JE_ANFRAGE := 12 ## So viele Teile auf einmal, damit die Anzeige oft genug weiterrueckt.

## "mehr" steht hinter den Zahlen. Mit alles = 0 gibt es nur den Text.
signal fortschritt(text: String, da: int, alles: int, mehr: String)

var speicher := Speicher.new()
var basis := ""
var schluessel := ""
var mit_modellen := false ## Auch die Modelle der Objekte, die in der Szene stehen.


## Uebernimmt die Adresse aus dem QR-Code. Liefert false, wenn sie keine ist.
func stelle_ein(adresse: String) -> bool:
	var teile := adresse.strip_edges().split("#k=")
	if teile.size() != 2 or not teile[0].begins_with("http://") or not teile[1].is_valid_hex_number() or teile[0].contains("\n"):
		return false
	basis = teile[0].trim_suffix("/")
	schluessel = teile[1]
	return true


func adresse() -> String:
	return "%s/#k=%s" % [basis, schluessel] if basis else ""


## Holt die Karten und alles Eigene, was hier noch fehlt. Liefert { fehler, inhalt }.
func hole_karten() -> Dictionary:
	fortschritt.emit("Verbinde mit Godot …", 0, 0, "")
	if basis and not await _klopfe_an():
		return { fehler = KEIN_GODOT }
	fortschritt.emit("Godot packt Karte und Assets …", 0, 0, "")
	var a := await _frage(HTTPClient.METHOD_GET, "/godot/app/karte/modelle" if mit_modellen else "/godot/app/karte")
	if a.fehler:
		return a
	var teile := Paket.teile_in(a.inhalt)
	var fehlt := speicher.fehlende(teile)
	var alles := 0
	for name_ in fehlt:
		alles += int(teile[name_])
	var da := 0
	while fehlt:
		fortschritt.emit("Lade Assets", teile.size() - fehlt.size(), teile.size(), "%s von %s MB" % [_mb(da), _mb(alles)])
		var b := await _frage(HTTPClient.METHOD_POST, "/godot/app/teile", "\n".join(fehlt.slice(0, JE_ANFRAGE)).to_ascii_buffer())
		if b.fehler:
			return b
		var stuecke: Variant = bytes_to_var(b.inhalt)
		var neu := 0
		for name_: Variant in stuecke if stuecke is Dictionary else {}:
			if stuecke[name_] is PackedByteArray and speicher.schreibe(name_, stuecke[name_]):
				neu += 1
				da += stuecke[name_].size()
		if neu == 0: # Sonst fragte die App ewig nach demselben.
			return { fehler = "Ein eigenes Modell oder Bild ließ sich nicht laden. Ist noch Platz auf dem Gerät? Hole die Karte sonst noch einmal." }
		fehlt = speicher.fehlende(teile)
	if teile:
		fortschritt.emit("Lade Assets", teile.size(), teile.size(), "%s MB geladen" % _mb(alles) if alles else "alle schon auf dem Gerät")
	speicher.raeume_auf(teile)
	var datei := FileAccess.open(LETZTES, FileAccess.WRITE)
	if datei:
		datei.store_buffer(a.inhalt)
	return a


## Das zuletzt geholte Paket, leer, wenn es keines gibt oder Teile davon fehlen.
func letztes() -> PackedByteArray:
	var bytes := FileAccess.get_file_as_bytes(LETZTES) if FileAccess.file_exists(LETZTES) else PackedByteArray()
	return bytes if bytes and Paket.entpackbar(bytes) and speicher.fehlende(Paket.teile_in(bytes)).is_empty() else PackedByteArray()


## Schickt geaenderte Karten zurueck. Liefert { fehler } oder dazu { text, staende }.
func sende(inhalt: PackedByteArray) -> Dictionary:
	if basis and not await _klopfe_an():
		return { fehler = KEIN_GODOT }
	var a := await _frage(HTTPClient.METHOD_POST, "/godot/karte", inhalt)
	if a.fehler:
		return a
	var antwort: Variant = JSON.parse_string((a.inhalt as PackedByteArray).get_string_from_utf8())
	if not antwort is Dictionary:
		return { fehler = "Die Antwort von Godot war nicht lesbar." }
	return { fehler = "", text = String(antwort.get("text", "")), staende = antwort.get("staende", {}) }


## Schickt Messwerte, nur in Entwicklungsfassungen, siehe entwicklung/app_messung.gd.
func sende_messung(inhalt: PackedByteArray) -> Dictionary:
	return await _frage(HTTPClient.METHOD_POST, "/godot/messung", inhalt)


static func _mb(bytes: int) -> String:
	return ("%.1f" % (bytes / 1048576.0)).replace(".", ",")


## Hoert dort jemand zu? Auf die Antwort selbst wartet die App lange, denn Godot kann gerade beschaeftigt sein. Ist es aus,
## soll sie das aber gleich sagen.
func _klopfe_an() -> bool:
	var ziel := basis.trim_prefix("http://")
	var peer := StreamPeerTCP.new()
	if peer.connect_to_host(ziel.get_slice(":", 0), ziel.get_slice(":", 1).to_int() if ziel.contains(":") else 80) != OK:
		return false
	var ende := Time.get_ticks_msec() + ANKLOPFEN
	while peer.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() < ende:
		await get_tree().process_frame
		peer.poll()
	var da := peer.get_status() == StreamPeerTCP.STATUS_CONNECTED
	peer.disconnect_from_host()
	return da


func _frage(art: HTTPClient.Method, weg: String, inhalt := PackedByteArray()) -> Dictionary:
	if basis.is_empty():
		return { fehler = "Verbinde dich zuerst mit Godot." }
	var anfrage := HTTPRequest.new()
	anfrage.timeout = 60.0
	anfrage.use_threads = true
	anfrage.download_chunk_size = 1 << 18
	add_child(anfrage)
	var kopf := PackedStringArray(["X-Schluessel: " + schluessel, "Accept-Encoding: identity"])
	var fehler := anfrage.request_raw(basis + weg, kopf, art, inhalt)
	var e: Array = await anfrage.request_completed if fehler == OK else [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray()]
	anfrage.queue_free()
	if e[0] != HTTPRequest.RESULT_SUCCESS:
		return { fehler = KEIN_GODOT }
	if e[1] == 403:
		return { fehler = "Dieser Code gilt nicht mehr. Scanne den QR-Code in Godot noch einmal." }
	if e[1] == 404:
		return { fehler = "Das Addon in Godot kennt die App noch nicht. Aktualisiere es.", unbekannt = true }
	if e[1] != 200:
		var a: Variant = JSON.parse_string((e[3] as PackedByteArray).get_string_from_utf8())
		return { fehler = String(a.text) if a is Dictionary and a.get("text") is String else "Godot hat die Anfrage abgelehnt (%d)." % e[1] }
	return { fehler = "", inhalt = e[3] }
