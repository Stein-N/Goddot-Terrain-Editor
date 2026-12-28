extends Node
## Misst in Entwicklungsfassungen der App, was jedes Bild kostet, und schickt es alle paar Sekunden an Godot am PC. Dort
## landet es in release/messung, anzeigen mit entwicklung/messung_zeigen.gd.
##
## In Releases gibt es diesen Ordner nicht: export_presets.cfg laesst ihn weg, nur von Hand gestartete Laeufe von app.yml
## nehmen ihn mit. Annehmen kann die Daten nur ein Godot, in dessen Projekt messung_empfang.gd liegt.

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const VERPASST := 20.0 ## Ab so vielen Millisekunden hat ein Bild den Takt von 60 je Sekunde verfehlt.
const FENSTER := 1000000 ## Mikrosekunden, ueber die zusammengefasst wird.
const SENDEN := 2.0 ## Sekunden zwischen zwei Paketen.
const GEDULD := 15.0 ## So lange wartet es, wenn Godot nicht zu erreichen war.
const JEDES := 5 ## Nur in jedem fuenften Fenster misst auch der Grafikchip. Das greift ins Zeichnen ein und soll nicht alles verfaelschen.
const HOECHSTENS := 300 ## Zeilen, die ohne Verbindung liegen bleiben. Aeltere fallen weg.

var app: Node
var zeilen: Array[Dictionary] = []
var aus := false ## Dieses Godot will keine Messwerte.

var _anfang := 0 ## Beginn dieses Aufrufs.
var _gerechnet := 0 ## Wann das Zeichnen begann.
var _letztes := 0 ## Ende des vorigen gezeichneten Bilds.
var _teile := {} ## Dauer je Teil in diesem Bild, in Mikrosekunden.
var _bilder: Array[Dictionary] = []
var _zustand := ""
var _fenster_um := 0
var _gemalt_um := -FENSTER * 2
var _gemalt_mit := ""
var _senden_in := SENDEN
var _sendet := false
var _gemeldet := false
var _bild: RID
var _nr := 0
var _mit_grafik := false
var _seit_grafik := 0 ## Bilder seit dem Umschalten. Die Zeiten kommen erst ein paar Bilder spaeter an.


func _ready() -> void:
	process_priority = -1000 # Vor dem Editor, damit seine Rechenzeit ganz hineinfaellt.
	_bild = get_viewport().get_viewport_rid()
	RenderingServer.frame_pre_draw.connect(_beginne_zeichnen)
	RenderingServer.frame_post_draw.connect(_beende_bild)
	TerrainWelt.stoppuhr = _stoppe
	zeilen.append(_geraet())


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_beginne_zeichnen)
	RenderingServer.frame_post_draw.disconnect(_beende_bild)
	RenderingServer.viewport_set_measure_render_time(_bild, false)
	TerrainWelt.stoppuhr = Callable()


func _geraet() -> Dictionary:
	var schirm := DisplayServer.window_get_current_screen()
	return {
		art = "geraet", geraet = OS.get_model_name(), system = "%s %s" % [OS.get_name(), OS.get_version()], kerne = OS.get_processor_count(),
		grafik = RenderingServer.get_video_adapter_name(), api = RenderingServer.get_video_adapter_api_version(), zeichnet = RenderingServer.get_current_rendering_method(),
		schirm = str(DisplayServer.screen_get_size(schirm)), hertz = DisplayServer.screen_get_refresh_rate(schirm), dichte = DisplayServer.screen_get_scale(schirm),
		protokoll = Paket.PROTOKOLL, engine = String(Engine.get_version_info().string),
	}


func _stoppe(was: StringName, dauer: int) -> void:
	_teile[was] = _teile.get(was, 0) + dauer


func _process(delta: float) -> void:
	_anfang = Time.get_ticks_usec()
	_senden_in -= delta
	if _senden_in <= 0.0 and not _sendet and not aus:
		_sende()


func _beginne_zeichnen() -> void:
	_gerechnet = Time.get_ticks_usec()


func _beende_bild() -> void:
	var jetzt := Time.get_ticks_usec()
	var e: Node = app.editor
	if e == null or e._laedt or e._grenze < e.BILDER: # In Ruhe zeichnet der Editor absichtlich weniger.
		_schliesse_fenster()
		_letztes = 0
		_teile = {}
		return
	if e._maler >= 0:
		_gemalt_um = jetzt
		_gemalt_mit = String(Pinsel.Werkzeug.find_key(e._werkzeug)).to_lower()
	var zustand := "ruhe"
	if e._maler >= 0:
		zustand = _gemalt_mit
	elif jetzt - _gemalt_um < FENSTER:
		zustand = _gemalt_mit + " danach"
	elif jetzt - e._aktiv_um < 300000:
		zustand = "kamera"
	if zustand != _zustand or jetzt - _fenster_um >= FENSTER:
		_schliesse_fenster()
		_zustand = zustand
		_fenster_um = jetzt
		_nr += 1
		_mit_grafik = _nr % JEDES == 0
		_seit_grafik = 0
		RenderingServer.viewport_set_measure_render_time(_bild, _mit_grafik)
	_seit_grafik += 1
	if _letztes:
		_bilder.append({
			bild = (jetzt - _letztes) / 1000.0, skript = (_gerechnet - _anfang) / 1000.0, zeichnen = (jetzt - _gerechnet) / 1000.0,
			server = RenderingServer.viewport_get_measured_render_time_cpu(_bild) + RenderingServer.get_frame_setup_time_cpu() if _mit_grafik and _seit_grafik > 4 else 0.0,
			grafik = RenderingServer.viewport_get_measured_render_time_gpu(_bild) if _mit_grafik and _seit_grafik > 4 else 0.0, teile = _teile,
		})
	_letztes = jetzt
	_teile = {}


func _schliesse_fenster() -> void:
	if _bilder.is_empty():
		return
	var z := { art = "fenster", um = Time.get_ticks_msec(), zustand = _zustand, bilder = _bilder.size() }
	for was: String in ["bild", "skript", "zeichnen", "server", "grafik"]:
		var werte := _bilder.map(func(b: Dictionary) -> float: return b[was])
		if was in ["server", "grafik"]:
			werte = werte.filter(func(w: float) -> bool: return w > 0.0)
			if werte.is_empty(): # Hier nicht gemessen.
				continue
		werte.sort()
		z[was] = [_rund(werte.reduce(func(s: float, w: float) -> float: return s + w, 0.0) / werte.size()), _rund(werte[int((werte.size() - 1) * 0.95)]), _rund(werte[-1])]
	z.verpasst = _bilder.filter(func(b: Dictionary) -> bool: return b.bild > VERPASST).size()
	var teile := {} # Name -> [Mittel je Bild, laengstes]
	var schlimm := _bilder[0]
	for b in _bilder:
		if b.bild > schlimm.bild:
			schlimm = b
		for was: StringName in b.teile:
			var ms: float = b.teile[was] / 1000.0
			var t: Array = teile.get_or_add(String(was), [0.0, 0.0])
			t[0] += ms / _bilder.size()
			t[1] = maxf(t[1], ms)
	z.teile = _gerundet(teile)
	z.laengstes = { bild = _rund(schlimm.bild), skript = _rund(schlimm.skript), zeichnen = _rund(schlimm.zeichnen), grafik = _rund(schlimm.grafik), teile = _in_ms(schlimm.teile) }
	var rs := RenderingServer
	z.aufrufe = rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	z.dreiecke = rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	z.grafikspeicher = rs.get_rendering_info(rs.RENDERING_INFO_VIDEO_MEM_USED) / 1048576
	z.schaerfe = _rund(get_viewport().scaling_3d_scale)
	z.flaeche = str(get_viewport().get_visible_rect().size)
	var e: Node = app.editor
	if e:
		z.abstand = _rund(e._abstand)
		z.pinsel = _rund(e._pinsel.radius)
	zeilen.append(z)
	if zeilen.size() > HOECHSTENS: # Das Geraet steht am Anfang und bleibt.
		zeilen.remove_at(1 if zeilen[0].art == "geraet" else 0)
	_bilder.clear()


static func _rund(wert: float) -> float:
	return snappedf(wert, 0.01)


static func _gerundet(teile: Dictionary) -> Dictionary:
	for was: String in teile:
		teile[was] = [_rund(teile[was][0]), _rund(teile[was][1])]
	return teile


static func _in_ms(teile: Dictionary) -> Dictionary:
	var neu := {}
	for was: StringName in teile:
		neu[String(was)] = _rund(teile[was] / 1000.0)
	return neu


func _sende() -> void:
	_senden_in = SENDEN
	if zeilen.is_empty() or app.verbindung.basis.is_empty():
		return
	_sendet = true
	var paket := zeilen.duplicate()
	var a: Dictionary = await app.verbindung.sende_messung(JSON.stringify(paket).to_utf8_buffer())
	_sendet = false
	if a.get("unbekannt", false):
		aus = true
		queue_free()
		return
	if a.fehler:
		_senden_in = GEDULD
		return
	zeilen = zeilen.filter(func(z: Dictionary) -> bool: return not paket.any(func(p: Dictionary) -> bool: return is_same(p, z)))
	if not _gemeldet:
		_gemeldet = true
		app.web.hinweis("Entwicklungsfassung: Messwerte gehen an Godot am PC.")
