@tool
extends Node
## Kleiner Webserver fuer den Web-Editor im eigenen Netz. Laeuft nur, solange ihn jemand gestartet hat.
##
## Die Seite selbst darf jeder im Netz laden, sie enthaelt nichts Eigenes. Karten gehen nur mit dem Schluessel aus dem
## QR-Code hin und her. Netz und Dateien laufen in einem eigenen Thread, damit weder Godot noch das Tablet warten muss.
## Anfragen nach der Karte beantwortet der Hauptthread ueber "beantworte".

const Paket := preload("terrain_paket.gd")
const PORT := 8060
const PORTE := 10 ## So viele Ports probiert er durch, falls einer schon belegt ist.
const MAX_KOPF := 16 * 1024
const MAX_INHALT := 64 * 1024 * 1024
const MAX_VERBINDUNGEN := 64
const GEDULD := 30000 ## Millisekunden ohne ein Lebenszeichen.
const ARTEN := { "html": "text/html; charset=utf-8", "js": "text/javascript", "wasm": "application/wasm", "svg": "image/svg+xml", "png": "image/png" }

enum Stand { LIEST, WARTET, SENDET, FERTIG }

class Verbindung:
	var peer: StreamPeerTCP
	var stand := Stand.LIEST
	var ein := PackedByteArray()
	var kopf_ende := -1
	var art := "" ## GET oder POST
	var weg := ""
	var kopf := {}
	var laenge := 0
	var aus: Array[PackedByteArray] = []
	var gesendet := 0
	var zuletzt := 0

var erster_port := PORT
var port := 0
var schluessel := ""
## Bekommt Art, Weg und Inhalt einer Anfrage und liefert { code, inhalt, art }. Laeuft im Hauptthread.
var beantworte: Callable

var _tcp := TCPServer.new()
var _faden: Thread
var _schloss := Mutex.new()
var _ende := false
var _seite := {} ## Weg -> { inhalt, gepackt, art, marke }. Nur der Thread fasst das an.
var _offen: Array[Verbindung] = []
var _wartend: Array[Verbindung] = [] ## Hinter _schloss.


## Startet mit der Webseite aus dieser ZIP-Datei. Leerer Text heisst Erfolg.
func starte(datei: String, adresse := "*") -> String:
	beende()
	for i in PORTE:
		if _tcp.listen(erster_port + i, adresse) == OK:
			port = erster_port + i
			break
	if port == 0:
		return "Es ist kein Port frei. Läuft der Web-Editor schon in einem anderen Godot?"
	_ende = false
	_faden = Thread.new()
	_faden.start(_laufe.bind(datei))
	return ""


func beende() -> void:
	if _faden:
		_schloss.lock()
		_ende = true
		_schloss.unlock()
		_faden.wait_to_finish()
		_faden = null
	_tcp.stop()
	_offen.clear()
	_wartend.clear()
	_seite.clear()
	port = 0


func laeuft() -> bool:
	return _faden != null


func _exit_tree() -> void:
	beende()


static func neuer_schluessel() -> String:
	return Crypto.new().generate_random_bytes(9).hex_encode()


## Adressen, unter denen andere Geraete diesen Rechner erreichen, die wahrscheinlichste zuerst.
static func adressen() -> PackedStringArray:
	var gut := []
	for netz in IP.get_local_interfaces():
		var name_ := (String(netz.friendly) + " " + String(netz.name)).to_lower()
		var virtuell := ["vethernet", "wsl", "virtual", "vmware", "hyper-v", "docker", "vpn", "tailscale", "bridge", "utun"].any(func(w: String) -> bool: return name_.contains(w))
		for a: String in netz.addresses:
			var teile := a.split(".")
			if teile.size() != 4:
				continue
			var rang := 0 if a.begins_with("192.168.") else (1 if teile[0] == "10" or (teile[0] == "172" and teile[1].to_int() in range(16, 32)) else 9)
			if rang < 9:
				gut.append([rang + (5 if virtuell else 0), a])
	gut.sort()
	return PackedStringArray(gut.map(func(e: Array) -> String: return e[1]))


#region Hauptthread

func _process(_delta: float) -> void:
	if _faden == null:
		return
	_schloss.lock()
	var liste := _wartend.duplicate()
	_wartend.clear()
	_schloss.unlock()
	for v: Verbindung in liste:
		var a: Dictionary = beantworte.call(v.art, v.weg, v.ein) if beantworte.is_valid() else { code = 503, inhalt = PackedByteArray() }
		_schloss.lock()
		_antworte(v, a.code, a.inhalt, a.get("art", "application/octet-stream"))
		_schloss.unlock()

#endregion

#region Thread

func _laufe(datei: String) -> void:
	_lade_seite(datei)
	while true:
		_schloss.lock()
		var schluss := _ende
		while not schluss and _tcp.is_connection_available():
			var v := Verbindung.new()
			v.peer = _tcp.take_connection()
			v.zuletzt = Time.get_ticks_msec()
			if _offen.size() < MAX_VERBINDUNGEN:
				v.peer.set_no_delay(true)
				_offen.append(v)
		var bewegt := false
		for v in _offen:
			bewegt = _bediene(v) or bewegt
		_offen.assign(_offen.filter(func(v: Verbindung) -> bool: return v.peer != null))
		_schloss.unlock()
		if schluss:
			break
		OS.delay_msec(1 if bewegt else 10)
	for v in _offen:
		if v.peer:
			v.peer.disconnect_from_host()


## Die Engine ist 32 MB gross, darum geht alles gepackt hinaus.
func _lade_seite(datei: String) -> void:
	var zip := ZIPReader.new()
	if zip.open(datei) != OK:
		return
	for name_ in zip.get_files():
		if name_.ends_with("/"):
			continue
		var inhalt := zip.read_file(name_)
		var e := { inhalt = inhalt, art = ARTEN.get(name_.get_extension(), "application/octet-stream"), gepackt = false }
		if name_.get_extension() in ["html", "js", "wasm", "svg", "pck"]:
			e.inhalt = inhalt.compress(FileAccess.COMPRESSION_GZIP)
			e.gepackt = true
		var h := HashingContext.new()
		h.start(HashingContext.HASH_MD5)
		h.update(inhalt)
		e.marke = "\"%s\"" % h.finish().hex_encode()
		_seite["/" + name_] = e
		_schloss.lock()
		var schluss := _ende
		_schloss.unlock()
		if schluss:
			break
	zip.close()


## Liefert true, solange sich etwas bewegt.
func _bediene(v: Verbindung) -> bool:
	v.peer.poll()
	var jetzt := Time.get_ticks_msec()
	if v.peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or (v.stand != Stand.WARTET and jetzt - v.zuletzt > GEDULD):
		if v.stand != Stand.WARTET: # Sonst schreibt der Hauptthread noch hinein.
			_schliesse(v)
		return false
	match v.stand:
		Stand.LIEST:
			var da := v.peer.get_available_bytes()
			if da <= 0:
				return false
			v.zuletzt = jetzt
			v.ein.append_array(v.peer.get_partial_data(mini(da, 1 << 20))[1])
			if v.kopf_ende < 0 and not _lies_kopf(v):
				return true
			if v.stand == Stand.LIEST and v.ein.size() - v.kopf_ende >= v.laenge:
				v.ein = v.ein.slice(v.kopf_ende, v.kopf_ende + v.laenge)
				_entscheide(v)
			return true
		Stand.SENDET:
			while v.aus:
				var stueck := v.aus[0].slice(v.gesendet, v.gesendet + (1 << 18))
				var ergebnis := v.peer.put_partial_data(stueck)
				if ergebnis[0] != OK:
					_schliesse(v)
					return false
				if ergebnis[1] == 0:
					return true
				v.zuletzt = jetzt
				v.gesendet += ergebnis[1]
				if v.gesendet >= v.aus[0].size():
					v.aus.pop_front()
					v.gesendet = 0
			v.stand = Stand.FERTIG
			return true
		Stand.FERTIG:
			# Der Browser legt auf, sobald alles da ist. Wer zuerst auflegt, koennte ihm den Rest abschneiden.
			if jetzt - v.zuletzt > 2000:
				_schliesse(v)
	return false


func _schliesse(v: Verbindung) -> void:
	v.peer.disconnect_from_host()
	v.peer = null


## Liefert false, solange der Kopf nicht vollstaendig ist oder die Anfrage schon beantwortet wurde.
func _lies_kopf(v: Verbindung) -> bool:
	var text := v.ein.slice(0, MAX_KOPF).get_string_from_ascii()
	var ende := text.find("\r\n\r\n")
	if ende < 0:
		if v.ein.size() >= MAX_KOPF:
			_antworte(v, 431)
		return false
	v.kopf_ende = ende + 4
	var zeilen := text.left(ende).split("\r\n")
	var erste := zeilen[0].split(" ")
	if erste.size() != 3:
		_antworte(v, 400)
		return false
	v.art = erste[0]
	v.weg = erste[1].get_slice("?", 0).uri_decode()
	for i in range(1, zeilen.size()):
		v.kopf[zeilen[i].get_slice(":", 0).strip_edges().to_lower()] = zeilen[i].substr(zeilen[i].find(":") + 1).strip_edges()
	v.laenge = maxi(String(v.kopf.get("content-length", "0")).to_int(), 0)
	if v.laenge > MAX_INHALT:
		_antworte(v, 413)
		return false
	if v.laenge > 1 << 16 and not _darf(v): # Fremde sollen hier nichts Grosses abladen.
		_antworte(v, 403)
		return false
	return true


func _darf(v: Verbindung) -> bool:
	return schluessel != "" and v.kopf.get("x-schluessel", "") == schluessel


func _entscheide(v: Verbindung) -> void:
	if v.weg.begins_with("/godot/"):
		if not _darf(v):
			_antworte(v, 403)
			return
		v.stand = Stand.WARTET
		_wartend.append(v)
	elif v.art == "POST" and v.weg == "/meldung": # Fehlermeldungen aus dem Browser, dort gibt es auf dem Tablet keine Konsole.
		var text := v.ein.slice(0, 1500).get_string_from_utf8()
		if _darf(v) and (text.begins_with("Fehler") or text.contains("ERROR") or text.begins_with("Start:")):
			print("Web-Editor: " + text.c_escape())
		_antworte(v, 204)
	elif v.art != "GET":
		_antworte(v, 405)
	else:
		var e: Dictionary = _seite.get("/index.html" if v.weg == "/" else v.weg, {})
		if e.is_empty():
			_antworte(v, 404)
		elif v.kopf.get("if-none-match", "") == e.marke:
			_antworte(v, 304, PackedByteArray(), e.art, "ETag: %s\r\n" % e.marke)
		else:
			_antworte(v, 200, e.inhalt, e.art, "ETag: %s\r\nCache-Control: no-cache\r\n%s" % [e.marke, "Content-Encoding: gzip\r\n" if e.gepackt else ""])


func _antworte(v: Verbindung, code: int, inhalt := PackedByteArray(), art := "text/plain", mehr := "Cache-Control: no-store\r\n") -> void:
	var text: String = { 200: "OK", 204: "No Content", 304: "Not Modified", 403: "Forbidden", 404: "Not Found" }.get(code, "Fehler")
	v.aus = [("HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n%s\r\n" % [code, text, art, inhalt.size(), mehr]).to_ascii_buffer()]
	if inhalt:
		v.aus.append(inhalt)
	v.gesendet = 0
	v.zuletzt = Time.get_ticks_msec()
	v.stand = Stand.SENDET

#endregion
