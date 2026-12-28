@tool
extends Node
## Schickt eine Karte und ihre Nachbarn an den Web-Editor oder die App auf dem Tablet und nimmt die Aenderungen wieder an.
## Der Server laeuft erst, wenn jemand den Knopf drueckt, und endet mit dem Dialog-Knopf oder mit Godot.

signal zustand_geaendert

const Server := preload("terrain_server.gd")
const Paket := preload("terrain_paket.gd")
const Qr := preload("terrain_qr.gd")
const Lager := preload("terrain_lager.gd")
const Szene := preload("terrain_szene.gd")
const MESSUNG := "res://entwicklung/messung_empfang.gd" ## Gibt es nur im Projekt, in dem das Addon entsteht.

var server := Server.new()
## Uebernimmt Karten, je { terrain, vorher, nachher }, und verschobene Objekte, je { knoten, vorher, nachher }. Das Plugin
## haengt hier Rueckgaengig ein.
var uebernimm := func(liste: Array[Dictionary], objekte: Array[Dictionary]) -> void:
	for e in liste:
		e.terrain.wende_an(e.nachher)
	for o in objekte:
		o.knoten.transform = o.nachher
## Fragt nach, bevor in Godot etwas verloren geht: Text und was bei Ja passiert.
var frage := func(_text: String, _ja: Callable) -> void: pass
var eigene_formen := func() -> Dictionary: return {} ## Name -> Bild
var ist_offen := func(t: TerrainWelt) -> bool: return t.is_inside_tree() ## Nur die gerade offene Szene laesst sich aendern.
var letzte := "" ## Was zuletzt passiert ist, fuer den Dialog.

var _terrain: TerrainWelt
var _gruppe: Array[Dictionary] = [] ## Die freigegebene Karte und ihre Nachbarn, je { terrain, ort }.
var _lager := Lager.new() ## Eigene Modelle und Bilder fuer die App.
var _lager_web := _neues_lager_web()
var _wartet := false ## Es ist schon eine Rueckfrage offen.


func _init() -> void:
	server.beantworte = _beantworte
	add_child(server)


## Gibt dieses Terrain frei und startet bei Bedarf den Server. Leerer Text heisst Erfolg.
func teile(t: TerrainWelt, datei: String, schluessel: String, adresse := "*") -> String:
	_terrain = t
	_gruppe.clear()
	server.schluessel = schluessel
	var fehler := "" if server.laeuft() else server.starte(datei, adresse)
	_melde("Warte auf das Tablet." if fehler.is_empty() else fehler)
	return fehler


func beende() -> void:
	server.beende()
	_terrain = null
	_gruppe.clear()
	_lager = Lager.new()
	_lager_web = _neues_lager_web()
	_melde("")


## Das Terrain, das gerade freigegeben ist, oder null.
func geteilt() -> TerrainWelt:
	return _terrain if is_instance_valid(_terrain) else null


## Die freigegebene Karte und die, die an ihr haengen, je { terrain, ort }. "ort" zaehlt ab der freigegebenen.
func gruppe() -> Array[Dictionary]:
	var t := geteilt()
	if t == null or t.daten == null:
		return []
	if t.is_inside_tree(): # Ist in Godot eine andere Szene vorn, gilt, was zuletzt zusammenhing.
		_gruppe.clear()
		for w in t.zusammenhang(Paket.HOECHSTENS):
			_gruppe.append({ terrain = w, ort = w.global_position - t.global_position })
	elif _gruppe.is_empty():
		_gruppe.append({ terrain = t, ort = Vector3.ZERO })
	return _gruppe.filter(func(e: Dictionary) -> bool: return is_instance_valid(e.terrain) and e.terrain.daten != null)


func adresse(ip: String) -> String:
	return "http://%s:%d/#k=%s" % [ip, server.port, server.schluessel]


func _melde(text: String) -> void:
	letzte = text
	zustand_geaendert.emit()


## Ein Browser auf dem Tablet hat viel weniger Speicher als die App.
static func _neues_lager_web() -> Lager:
	var aus := Lager.new()
	aus.kante = 512
	return aus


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
	if weg == "/godot/app/teile" and art == "POST":
		return { code = 200, inhalt = _lager.hole(inhalt.get_string_from_ascii().split("\n", false)) }
	if weg == "/godot/messung" and art == "POST" and ResourceLoader.exists(MESSUNG):
		return load(MESSUNG).nimm(inhalt)
	var mit_modellen := weg.ends_with("/modelle") # Auch die der Objekte, die in der Szene stehen.
	var fuer_app := weg.begins_with("/godot/app/")
	if not (art == "GET" and weg in ["/godot/karte", "/godot/karte/modelle", "/godot/app/karte", "/godot/app/karte/modelle"]) and not (art == "POST" and weg == "/godot/karte"):
		return { code = 404, inhalt = PackedByteArray() }
	var alle := gruppe()
	if alle.is_empty():
		return _fehler("In Godot ist gerade keine Karte freigegeben. Markiere dort die TerrainWelt und klicke auf „Auf dem Tablet bearbeiten“.")
	if art == "GET":
		var welten: Array[Dictionary] = []
		for e in alle:
			welten.append({ terrain = e.terrain, name = anzeigename(e.terrain), karte = kennung(e.terrain), ort = e.ort })
		var lager: Lager = _lager if fuer_app else _lager_web if mit_modellen else null
		var objekte := Szene.sammle(geteilt(), alle.map(func(e: Dictionary) -> TerrainWelt: return e.terrain))
		for o: Dictionary in objekte:
			if mit_modellen:
				o.modell = lager.lege_knoten(o.knoten)
			o.erase("knoten")
		var paket := Paket.packe(welten, eigene_formen.call(), lager, objekte, not fuer_app)
		_melde("%s: %s an das Tablet geschickt." % [_uhr(), "Karte" if alle.size() == 1 else "%d Karten" % alle.size()])
		return { code = 200, inhalt = paket }
	return _nimm(alle, inhalt)


func _nimm(alle: Array[Dictionary], inhalt: PackedByteArray) -> Dictionary:
	var daten: Array[TerrainDaten] = []
	for e in alle:
		daten.append(e.terrain.daten)
	var a := Paket.lies_antwort(inhalt, Paket.alle_typen(daten, true))
	if a.fehler:
		return _fehler(a.fehler)
	if _wartet:
		return _fehler("In Godot wartet noch eine Rückfrage. Beantworte sie zuerst.")
	# Erst alles pruefen, dann aendern. So kommt nie nur ein Teil an, weil eine Karte fehlt.
	var staende := {}
	var sofort: Array[Dictionary] = []
	var fraglich: Array[Dictionary] = []
	var gruende := PackedStringArray()
	for k: Dictionary in a.karten:
		var wer := alle.filter(func(e: Dictionary) -> bool: return kennung(e.terrain) == k.karte)
		if wer.is_empty():
			return _fehler("In Godot sind gerade andere Karten freigegeben, nämlich „%s“%s. Gib dort wieder die Karten frei, die du hier bearbeitest, und sende noch einmal." % [anzeigename(alle[0].terrain), " und ihre Nachbarn" if alle.size() > 1 else ""])
		var t: TerrainWelt = wer[0].terrain
		if not ist_offen.call(t):
			return _fehler("Die Szene mit „%s“ ist in Godot nicht im Vordergrund. Wechsle dort zu ihr und sende noch einmal." % anzeigename(t))
		Paket.ergaenze_zonen(k.daten, t.daten)
		var stand := Paket.stand(k.daten)
		var hier := Paket.stand(t.daten)
		staende[k.karte] = stand
		if stand == hier:
			continue
		if k.ersetzt:
			gruende.append("Auf dem Tablet wurde eine andere Karte geöffnet oder neu angelegt. Soll sie „%s“ ersetzen?" % anzeigename(t))
		elif k.stand != hier:
			gruende.append("„%s“ wurde in Godot geändert, seit das Tablet sie geladen hat. Soll die Fassung vom Tablet alles ersetzen? Was du inzwischen in Godot gemalt hast, geht dabei verloren." % anzeigename(t))
		(fraglich if k.ersetzt or k.stand != hier else sofort).append({ terrain = t, neu = k.daten })
	if a.objekte and not ist_offen.call(geteilt()):
		return _fehler("Die Szene mit „%s“ ist in Godot nicht im Vordergrund. Wechsle dort zu ihr und sende noch einmal." % anzeigename(geteilt()))
	var verschoben := _lies_objekte(a.objekte)
	if verschoben.anders:
		gruende.append("%s wurde in Godot bewegt, seit das Tablet die Szene geladen hat. Soll die Lage vom Tablet gelten?" % ", ".join(verschoben.anders.map(func(o: Dictionary) -> String: return "„%s“" % o.knoten.name)))
	var fehlt: String = " Nicht mehr gefunden: %s." % ", ".join(verschoben.fehlt) if verschoben.fehlt else ""
	if sofort or verschoben.gleich:
		_wende_an(sofort, verschoben.gleich)
	if fraglich.is_empty() and verschoben.anders.is_empty():
		return _gut(("Die Änderungen sind in Godot." if sofort or verschoben.gleich else "In Godot ist schon alles auf diesem Stand.") + fehlt, staende)
	_wartet = true
	frage.call("\n\n".join(gruende) + " Mit Strg + Z kommst du zurück.", func(ja: bool) -> void:
		_wartet = false
		if ja and geteilt() and ist_offen.call(geteilt()) and fraglich.all(func(e: Dictionary) -> bool: return is_instance_valid(e.terrain) and ist_offen.call(e.terrain)) and verschoben.anders.all(func(o: Dictionary) -> bool: return is_instance_valid(o.knoten)):
			_wende_an(fraglich, verschoben.anders)
		else:
			_melde("%s: Änderungen vom Tablet abgelehnt." % _uhr()))
	return _gut("%sIn Godot wartet eine Rückfrage. Bestätige sie dort, damit deine Fassung übernommen wird.%s" % ["Ein Teil ist schon in Godot. " if sofort or verschoben.gleich else "", fehlt], staende)


## Sortiert bewegte Objekte: "gleich" steht noch, wo das Tablet es gesehen hat, "anders" nicht mehr.
func _lies_objekte(objekte: Array) -> Dictionary:
	var aus := { gleich = [] as Array[Dictionary], anders = [] as Array[Dictionary], fehlt = PackedStringArray() }
	var t := geteilt()
	for o: Dictionary in objekte:
		var n := Szene.finde(t, o.id)
		if n == null:
			aus.fehlt.append(String(o.id).get_file())
			continue
		var hier := Szene.lage_von(t, n)
		if not Szene.gleich(hier, o.lage):
			(aus.gleich if Szene.gleich(hier, o.vorher) else aus.anders).append({ knoten = n, vorher = n.transform, nachher = Szene.eigene_lage(t, n, o.lage) })
	return aus


func _wende_an(liste: Array[Dictionary], objekte: Array[Dictionary]) -> void:
	var schritte: Array[Dictionary] = []
	for e in liste:
		schritte.append({ terrain = e.terrain, vorher = e.terrain.daten.gesamt(), nachher = e.neu.gesamt() })
	uebernimm.call(schritte, objekte)
	_melde("%s: Änderungen vom Tablet übernommen." % _uhr())


static func _fehler(text: String) -> Dictionary:
	return { code = 409, art = "application/json", inhalt = JSON.stringify({ text = text }).to_utf8_buffer() }


## "staende" sagt dem Tablet zu jeder Karte, welcher Stand jetzt in Godot gilt: Kennung -> Stand.
static func _gut(text: String, staende: Dictionary) -> Dictionary:
	return { code = 200, art = "application/json", inhalt = JSON.stringify({ text = text, staende = staende }).to_utf8_buffer() }
