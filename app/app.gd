extends Node
## Der Terrain-Editor als App fuer iPad und iPhone.
##
## Gemalt wird mit web/web_editor.gd, hier aber nativ und mit Metal statt im Browser. Die Bedienung ist dieselbe Seite wie im
## Web, web/huelle.html, durchsichtig ueber dem Bild. Sie weiss auch, ob ein Stift oder ein Finger das Glas beruehrt, das
## sagt Godot auf iOS nicht. Das native Modul in app/ios zeigt sie an und reicht Nachrichten hin und her:
##   starte(html), fuehre_aus(js), nimm() -> Zeilen, scanne(), teile(pfad)
## Am PC tritt tools/app_bruecke_pc.gd an seine Stelle, dort laeuft die Bedienung in einem Browser.

const Verbindung := preload("app_verbindung.gd")
const Web := preload("app_web.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const Vorwaermen := preload("res://web/web_vorwaermen.gd")
const HUELLE := "res://web/huelle.html"
const SYMBOLE := "res://app/symbole.json" ## Alle SVGs des Addons, denn im Export stecken sonst nur kleine Bilder davon.
const EINSTELLUNGEN := "user://app.cfg"

var verbindung := Verbindung.new()
var web := Web.new()
var bruecke: Object
var editor: Node3D

var _namen := true ## Stehen beim Bewegen die Namen ueber den Objekten?
var _arbeitet := false


func _ready() -> void:
	add_child(verbindung)
	verbindung.fortschritt.connect(web.fortschritt)
	web.ruf = func(js: String) -> void: bruecke.fuehre_aus(js)
	web.will_senden.connect(_sende)
	web.will_teilen.connect(_teile)
	var c := ConfigFile.new()
	if c.load(EINSTELLUNGEN) == OK:
		verbindung.stelle_ein(String(c.get_value("godot", "adresse", "")))
		verbindung.mit_modellen = bool(c.get_value("godot", "modelle", false))
		_namen = bool(c.get_value("ansicht", "namen", true))
	if bruecke == null: # Tests setzen ihre eigene ein.
		if ClassDB.class_exists(&"TerrainOberflaeche"):
			bruecke = ClassDB.instantiate(&"TerrainOberflaeche")
		elif ResourceLoader.exists("res://tools/app_bruecke_pc.gd"):
			bruecke = load("res://tools/app_bruecke_pc.gd").new()
	if bruecke == null:
		push_error("Das Modul fuer die Oberflaeche fehlt.")
		return
	bruecke.starte(seite(verbindung.adresse(), not verbindung.letztes().is_empty(), verbindung.mit_modellen, _namen))


func _process(_delta: float) -> void:
	if bruecke == null:
		return
	for zeile in String(bruecke.nimm()).split("\n", false):
		if zeile.begins_with("a|"):
			_befiehl(zeile.get_slice("|", 1), zeile.split("|", true, 2)[-1])
		elif editor:
			web.post.append(zeile)


## Die Seite aus dem Web, hergerichtet fuer die App: ohne Engine, dafuer mit den Symbolen darin.
static func seite(adresse := "", mit_letzter := false, mit_modellen := false, namen := true) -> String:
	var icons := {}
	var svgs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SYMBOLE))
	for name_: String in svgs:
		icons[name_] = "data:image/svg+xml;base64," + Marshalls.utf8_to_base64(svgs[name_])
	var kopf := "<script>window.APP = %s;</script>" % Web.als_js({ icons = icons, adresse = adresse, letzte = mit_letzter, modelle = mit_modellen, namen = namen }).replace("</", "<\\/")
	return FileAccess.get_file_as_string(HUELLE).replace("$GODOT_HEAD_INCLUDE", kopf).replace("<script src=\"$GODOT_URL\"></script>", "") \
			.replace("$GODOT_CONFIG", "{}").replace("$GODOT_THREADS_ENABLED", "false").replace("$GODOT_PROJECT_NAME", "Terrain Editor")


func _rufe(name_: String, werte := []) -> void:
	bruecke.fuehre_aus("terrainApp.%s(%s)" % [name_, ",".join(werte.map(Web.als_js))])


func _befiehl(was: String, wert: String) -> void:
	match was:
		"melde": print("Oberflaeche: " + wert)
		"datei": web.datei = wert
		"scanne": bruecke.scanne()
		"modelle":
			verbindung.mit_modellen = wert == "1"
			_merke_einstellungen()
		"namen":
			_namen = wert == "1"
			_merke_einstellungen()
		"verbinde", "gescannt":
			if not verbindung.stelle_ein(wert):
				_rufe("fehler", ["Das ist kein Code aus dem Terrain Editor. In Godot findest du ihn unter „Auf dem Tablet bearbeiten“."])
				return
			_hole()
		"hole": _hole()
		"letzte": _starte(verbindung.letztes())
		"ohne": _starte(PackedByteArray())
		"neu_geladen": # iOS hat die Oberflaeche neu gestartet, der Editor lief weiter.
			if editor:
				web.bereit(editor._katalog.als_json(), editor._w.name)
				web.ungesendet(editor._ungesendet)
				editor._melde_zustand()
				editor._melde_karten()


## Holt die Karten. Laeuft der Editor schon, tauscht er sie aus.
func _hole() -> void:
	if _arbeitet:
		return
	_arbeitet = true
	var a := await verbindung.hole_karten()
	_arbeitet = false
	if a.fehler:
		_rufe("fehler", [a.fehler])
		return
	_merke_einstellungen()
	_starte(a.inhalt)


func _merke_einstellungen() -> void:
	var c := ConfigFile.new()
	c.set_value("godot", "adresse", verbindung.adresse())
	c.set_value("godot", "modelle", verbindung.mit_modellen)
	c.set_value("ansicht", "namen", _namen)
	c.save(EINSTELLUNGEN)


func _starte(paket: PackedByteArray) -> void:
	web.fortschritt("Packe Assets aus …", 0, 0)
	for i in 4: # Der Text soll schon dastehen, wenn gleich alles steht.
		await get_tree().process_frame
	web.karten_paket = paket
	if editor and paket:
		web.post.append("b|geholt|")
		return
	if editor:
		return
	# Was hier ausgepackt wird, benutzt der Editor gleich wieder. So steht dabei schon eine Anzeige im Bild.
	var liste: Array[TerrainAussehen] = [null]
	var p := Paket.entpacke(paket, verbindung.speicher.lies) if paket else { fehler = "leer" }
	if p.fehler == "":
		liste.assign(p.karten.map(func(k: Dictionary) -> TerrainAussehen: return k.aussehen))
	await Vorwaermen.bereite_texturen_vor(get_tree(), liste, web.fortschritt)
	editor = load("res://web/web_editor.tscn").instantiate()
	editor._web = web
	editor.get_node("TerrainWelt").alles_bereit = true # Lieber jetzt laenger laden als spaeter beim Malen haengen.
	editor._teile = verbindung.speicher.lies
	_stelle_licht_ein()
	add_child(editor)


## Licht und Schatten der Szene sind auf den Browser abgestimmt, der mit OpenGL zeichnet. Mit Metal und Vulkan gelten
## dieselben Werte wie in den Beispielszenen.
func _stelle_licht_ein() -> void:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return
	var sonne: DirectionalLight3D = editor.get_node("Sonne")
	sonne.light_energy = 1.15
	sonne.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var umgebung: Environment = editor.get_node("Umgebung").environment
	umgebung.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	umgebung.ambient_light_energy = 1.0


func _sende(inhalt: PackedByteArray) -> void:
	web._rufe("sendet", [true])
	var a := await verbindung.sende(inhalt)
	if a.fehler:
		web._rufe("sendet", [false])
		web.hinweis(a.fehler)
		return
	web.post.append("b|gesendet|" + JSON.stringify(a.staende))
	web._rufe("gesendet", [a.text])


func _teile(inhalt: PackedByteArray) -> void:
	const PFAD := "user://terrain_karte.res"
	var datei := FileAccess.open(PFAD, FileAccess.WRITE)
	if datei == null or not datei.store_buffer(inhalt):
		web.hinweis("Die Karte ließ sich nicht speichern.")
		return
	datei.close()
	bruecke.teile(ProjectSettings.globalize_path(PFAD))
