@tool
extends Node
## Schickt eine Karte an den Web-Editor auf dem Tablet und nimmt die Aenderungen wieder an.
## Der Server laeuft erst, wenn jemand den Knopf drueckt, und endet mit dem Dialog-Knopf oder mit Godot.

signal zustand_geaendert

const Server := preload("terrain_server.gd")
const Paket := preload("terrain_paket.gd")
const Qr := preload("terrain_qr.gd")

var server := Server.new()
## Uebernimmt eine Karte: Terrain, Zustand vorher, Zustand nachher. Das Plugin haengt hier Rueckgaengig ein.
var uebernimm := func(t: TerrainWelt, _vorher: Dictionary, nachher: Dictionary) -> void: t.wende_an(nachher)
## Fragt nach, bevor in Godot etwas verloren geht: Text und was bei Ja passiert.
var frage := func(_text: String, _ja: Callable) -> void: pass
var eigene_formen := func() -> Dictionary: return {} ## Name -> Bild
var ist_offen := func(t: TerrainWelt) -> bool: return t.is_inside_tree() ## Nur die gerade offene Szene laesst sich aendern.
var letzte := "" ## Was zuletzt passiert ist, fuer den Dialog.

var _terrain: TerrainWelt
var _wartet := false ## Es ist schon eine Rueckfrage offen.


func _init() -> void:
	server.beantworte = _beantworte
	add_child(server)


## Gibt dieses Terrain frei und startet bei Bedarf den Server. Leerer Text heisst Erfolg.
func teile(t: TerrainWelt, datei: String, schluessel: String, adresse := "*") -> String:
	_terrain = t
	server.schluessel = schluessel
	var fehler := "" if server.laeuft() else server.starte(datei, adresse)
	_melde("Warte auf das Tablet." if fehler.is_empty() else fehler)
	return fehler


func beende() -> void:
	server.beende()
	_terrain = null
	_melde("")


## Das Terrain, das gerade freigegeben ist, oder null.
func geteilt() -> TerrainWelt:
	return _terrain if is_instance_valid(_terrain) else null


func adresse(ip: String) -> String:
	return "http://%s:%d/#k=%s" % [ip, server.port, server.schluessel]


func _melde(text: String) -> void:
	letzte = text
	zustand_geaendert.emit()


static func _uhr() -> String:
	return Time.get_time_string_from_system().left(5)


## Szene und Platz darin. Damit findet eine Karte auch nach einem Neustart von Godot zurueck.
static func kennung(t: TerrainWelt) -> String:
	var wurzel: Node = t.owner if t.owner else t
	return "%s|%s" % [wurzel.scene_file_path, wurzel.get_path_to(t)]


static func anzeigename(t: TerrainWelt) -> String:
	var wurzel: Node = t.owner if t.owner else t
	var szene := wurzel.scene_file_path.get_file().get_basename()
	return "%s – %s" % [szene, t.name] if szene else String(t.name)


func _beantworte(art: String, weg: String, inhalt: PackedByteArray) -> Dictionary:
	if weg != "/godot/karte" or not art in ["GET", "POST"]:
		return { code = 404, inhalt = PackedByteArray() }
	var t := geteilt()
	if t == null or t.daten == null:
		return _fehler("In Godot ist gerade keine Karte freigegeben. Markiere dort die TerrainWelt und klicke auf „Auf dem Tablet bearbeiten“.")
	if art == "GET":
		var paket := Paket.packe(t, anzeigename(t), kennung(t), eigene_formen.call())
		_melde("%s: Karte an das Tablet geschickt." % _uhr())
		return { code = 200, inhalt = paket }
	return _nimm(t, inhalt)


func _nimm(t: TerrainWelt, inhalt: PackedByteArray) -> Dictionary:
	var a := Paket.lies_antwort(inhalt, Paket.alle_typen(t.daten))
	if a.fehler:
		return _fehler(a.fehler)
	if a.karte != kennung(t):
		return _fehler("In Godot ist gerade eine andere Karte freigegeben, nämlich „%s“. Gib dort wieder die Karte frei, die du hier bearbeitest, und sende noch einmal." % anzeigename(t))
	if not ist_offen.call(t):
		return _fehler("Die Szene mit „%s“ ist in Godot nicht im Vordergrund. Wechsle dort zu ihr und sende noch einmal." % anzeigename(t))
	if _wartet:
		return _fehler("In Godot wartet noch eine Rückfrage. Beantworte sie zuerst.")
	var neu: TerrainDaten = a.daten
	Paket.ergaenze_zonen(neu, t.daten)
	var stand := Paket.stand(neu)
	var hier := Paket.stand(t.daten)
	if stand == hier:
		return _gut("In Godot ist schon alles auf diesem Stand.", stand)
	var grund := ""
	if a.ersetzt:
		grund = "Auf dem Tablet wurde eine andere Karte geöffnet oder neu angelegt. Soll sie „%s“ ersetzen?" % anzeigename(t)
	elif a.stand != hier:
		grund = "„%s“ wurde in Godot geändert, seit das Tablet sie geladen hat. Soll die Fassung vom Tablet alles ersetzen? Was du inzwischen in Godot gemalt hast, geht dabei verloren." % anzeigename(t)
	if grund.is_empty():
		_wende_an(t, neu)
		return _gut("Die Änderungen sind in Godot.", stand)
	_wartet = true
	frage.call(grund + " Mit Strg + Z kommst du zurück.", func(ja: bool) -> void:
		_wartet = false
		if ja and is_instance_valid(t) and ist_offen.call(t):
			_wende_an(t, neu)
		else:
			_melde("%s: Änderungen vom Tablet abgelehnt." % _uhr()))
	return _gut("In Godot wartet eine Rückfrage. Bestätige sie dort, damit deine Fassung übernommen wird.", stand)


func _wende_an(t: TerrainWelt, neu: TerrainDaten) -> void:
	uebernimm.call(t, t.daten.gesamt(), neu.gesamt())
	_melde("%s: Änderungen vom Tablet übernommen." % _uhr())


static func _fehler(text: String) -> Dictionary:
	return { code = 409, art = "application/json", inhalt = JSON.stringify({ text = text }).to_utf8_buffer() }


static func _gut(text: String, stand: String) -> Dictionary:
	return { code = 200, art = "application/json", inhalt = JSON.stringify({ text = text, stand = stand }).to_utf8_buffer() }
