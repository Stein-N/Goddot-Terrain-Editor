@tool
extends EditorPlugin
## Verbindet Maus, Werkzeugleiste und Rueckgaengig mit dem ausgewaehlten TerrainWelt.

const Pinsel := preload("terrain_pinsel.gd")
const Leiste := preload("leiste.gd")
const Pinselform := preload("terrain_pinselform.gd")
const Bauplatz := preload("terrain_bauplatz.gd")
const Linien := preload("terrain_linien.gd")
const Achsen := preload("terrain_achsen.gd")
const Grenzen := preload("terrain_grenzen.gd")
const Haenge := preload("terrain_haenge.gd")
const Tablet := preload("terrain_tablet.gd")
const TabletDialog := preload("terrain_tablet_dialog.gd")
const HUB_MAX := 30.0 ## So weit laesst sich ein Punkt hoechstens ueber oder unter den Boden ziehen.
const RASTE := 0.5 ## Mit Strg springt ein Punkt an den Achsen in Schritten von so vielen Metern.
const OHNE_PINSEL := [Pinsel.Werkzeug.AUSWAHL, Pinsel.Werkzeug.ANSCHLUSS, Pinsel.Werkzeug.LINIE]
const LINIEN_FARBEN := { TerrainLinie.Art.FLUSS: Color(0.45, 0.8, 1.0), TerrainLinie.Art.STRASSE: Color(1.0, 0.85, 0.55), TerrainLinie.Art.REIHE: Color(1.0, 0.55, 0.35) }
const FARBE := Color(1.0, 0.95, 0.4)
const FARBE_WEG := Color(1.0, 0.4, 0.35)
const KREUZUNG := Color(0.45, 1.0, 0.45)
const FARBE_GLATT := Color(0.45, 0.8, 1.0)

var _leiste: Leiste
var _bauplatz: Button ## In der Leiste ueber der 3D-Ansicht, sichtbar, sobald ein Gebaeude markiert ist.
var _tablet: Tablet ## Schickt Karten an den Web-Editor auf dem Tablet und nimmt sie zurueck.
var _tablet_dialog: TabletDialog
var _tablet_knopf: Button
var _terrain: TerrainWelt
var _pinsel := Pinsel.new()
var _malt := false
var _ort := Vector2.INF ## Maus auf dem Gelaende, lokale Koordinaten.
var _zuletzt := Vector2.INF
var _pfad := PackedVector2Array()
var _gerade := false
var _band: MeshInstance3D
var _vorschau: Decal ## Der naechste Aufkleber unter der Maus.
var _letzter_treffer := {}
var _offen_bereich := Rect2i()
var _offen_ebenen := 0
var _naechste_vorschau := 0
var _linien := PackedInt32Array() ## Nummern aller Linien, die es auf der Karte noch gibt.
var _linie_nr := -1 ## Nummer der markierten Linie.
var _punkt := -1 ## Nummer des markierten Punkts.
var _entwurf := PackedVector2Array() ## Verlauf, waehrend ein Punkt gezogen wird.
var _entwurf_hub := PackedFloat32Array() ## Dazu, wie weit jeder Punkt ueber dem Boden liegt.
var _griff := {} ## Seit dem Druecken: { maus, versatz, neu }, an einer Achse { maus, neu, achse, ort, beginn, weg }.
var _achse_unter_maus := -1
var _linie_unter_maus := -1
var _kamera_lage := Transform3D()
var _regelt := false
var _form_textur: ImageTexture ## Verkleinerte Pinselform fuer die Vorschau.
var _form_fuer := [] ## Form und Radius, fuer die sie gilt.
var _maus_kamera: Camera3D ## Kamera der Ansicht, ueber der die Maus steht.
var _start_hoehe := 0.0 ## Hoehe an der Stelle, an der der Strich begann.
var _ecke := Vector2.INF ## Hier wurde angesetzt, waehrend eine Flaeche aufgezogen wird.
var _rasten: Array[TerrainVerbinder] = [null, null] ## Woran Anfang und Ende der gezogenen Linie gerade einrasten.
var _kreuzungen: Array[Dictionary] = [{}, {}] ## Wo Anfang und Ende stattdessen an einer anderen Linie ansetzen: { nr, ort }.
var _bewegt := {} ## Verbinder, die sich seit dem letzten Nachziehen bewegt haben, mit allen Lagen vor einem Schritt.
var _im_schritt := {} ## Verbinder, deren Lage vor dem laufenden Schritt schon in _bewegt steht.
var _pfade := {} ## Nummer jedes Verbinders und sein Pfad. So faellt auf, wenn ein Objekt umbenannt wird.
var _fruehere_pfade := {} ## Pfad vor dem Umbenennen und Nummer, denn beim Rueckgaengigmachen tauchen alte wieder auf.
var _zieht_nach: Timer
var _bewegt_im_bild := 0 ## Bild, in dem sich zuletzt ein Verbinder bewegt hat.
var _schritt_im_bild := 0
var _letzter_schritt := 0 ## Wann zuletzt ein Schritt im Editor fertig wurde.
var _anhang := {} ## Was zuletzt an einen fremden Schritt angehaengt wurde: { liste, nummer, name, schritte }.
var _haenge_stand := [] ## Karte und Boden, fuer die _leiste.haenge gilt.


func _enter_tree() -> void:
	_leiste = Leiste.new()
	_leiste.visible = false
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _leiste)
	_leiste.werkzeug_gewechselt.connect(_werkzeug_gewechselt)
	_leiste.einstellung_geaendert.connect(_zeige_pinsel)
	_leiste.groesse_gewuenscht.connect(_aendere_kartengroesse)
	_leiste.raster_gewuenscht.connect(_aendere_raster)
	_leiste.boden_shader_gewuenscht.connect(_aendere_boden_shader)
	_leiste.hoehenlinien_gewuenscht.connect(func(abstand: float) -> void:
		if is_instance_valid(_terrain):
			_terrain.zeige_hoehenlinien(abstand))
	_leiste.kopie_gewuenscht.connect(_lege_kopie_an)
	_leiste.boden_gewuenscht.connect(_aendere_boden)
	_leiste.eigener_boden_gewuenscht.connect(_setze_eigenen_boden)
	_leiste.modelle_gewuenscht.connect(_tausche_modelle)
	_leiste.typ_gewuenscht.connect(_aendere_eigenes)
	_leiste.hang_gewaehlt.connect(_waehle_hang)
	_leiste.hangtextur_gewuenscht.connect(_setze_hangtextur)
	_leiste.verbinden_gewuenscht.connect(update_overlays)
	_leiste.zone_gewuenscht.connect(_aendere_eigenes)
	_leiste.zone_weg_gewuenscht.connect(_loesche_zone)
	_leiste.gebiet_gewuenscht.connect(_aendere_eigenes)
	_leiste.gebiet_gewaehlt.connect(_zeige_zonen)
	_leiste.foliage_gewuenscht.connect(_aendere_eigenes)
	_leiste.aufkleber_gewuenscht.connect(_aendere_eigenes)
	_leiste.anschluss_gewuenscht.connect(_schliesse_an)
	_leiste.linie_gewuenscht.connect(_stelle_linie_ein)
	_leiste.linie_weg_gewuenscht.connect(func() -> void: _setze_linie(null))
	_leiste.loesen_gewuenscht.connect(func() -> void:
		if _linie_nr >= 0 and _terrain.daten.linien[_linie_nr].knoten_von(_punkt):
			_setze_linie(Linien.geloest(_terrain.daten.linien[_linie_nr], _punkt)))
	get_undo_redo().version_changed.connect(_lies_linien)
	get_undo_redo().version_changed.connect(_lies_haenge)
	_zieht_nach = Timer.new()
	_zieht_nach.one_shot = true
	_zieht_nach.wait_time = 0.2 # Ein Regler im Inspektor meldet jeden Zwischenwert einzeln.
	_zieht_nach.timeout.connect(_ziehe_linien_nach)
	add_child(_zieht_nach)
	TerrainVerbinder.beobachter = _verbinder_bewegt
	get_undo_redo().version_changed.connect(_pruefe_verbinder) # Rueckgaengig und Wiederholen
	get_undo_redo().history_changed.connect(_pruefe_verbinder) # Ein neuer Schritt
	scene_changed.connect(func(_szene: Node) -> void: _lies_pfade.call_deferred())
	_lies_pfade.call_deferred()
	_leiste.neue_karte_gewuenscht.connect(_lege_nachbar_an)
	_leiste.grenzen_gewuenscht.connect(_gleiche_alle_an)
	_bauplatz = Button.new()
	_bauplatz.text = "Boden anpassen"
	_bauplatz.icon = _leiste._symbol("bauplatz")
	_bauplatz.add_theme_constant_override(&"icon_max_width", int(16 * EditorInterface.get_editor_scale()))
	_bauplatz.theme_type_variation = &"FlatButton"
	_bauplatz.tooltip_text = "Ebnet das Terrain unter den markierten Gebäuden und entfernt dort Gras, Blumen, Bäume und Büsche.\nDas Gebäude bleibt, wo es ist. Hecken, Zäune und Mauern bleiben stehen."
	_bauplatz.visible = false
	_bauplatz.pressed.connect(_passe_boden_an)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _bauplatz)
	_baue_tablet()
	EditorInterface.get_selection().selection_changed.connect(_zeige_bauplatz)
	scene_changed.connect(func(_szene: Node) -> void: _zeige_bauplatz())
	scene_saved.connect(func(_datei: String) -> void: _raeume_zonen_auf())
	scene_closed.connect(_szene_geschlossen)
	set_process(false)


func _exit_tree() -> void:
	_lass_los()
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _leiste)
	_leiste.queue_free()
	get_undo_redo().version_changed.disconnect(_lies_linien)
	get_undo_redo().version_changed.disconnect(_lies_haenge)
	get_undo_redo().version_changed.disconnect(_pruefe_verbinder)
	get_undo_redo().history_changed.disconnect(_pruefe_verbinder)
	TerrainVerbinder.beobachter = Callable()
	EditorInterface.get_selection().selection_changed.disconnect(_zeige_bauplatz)
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _bauplatz)
	_bauplatz.queue_free()
	_tablet.zustand_geaendert.disconnect(_zeige_tablet_knopf)
	_tablet.beende()
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _tablet_knopf)
	_tablet_knopf.queue_free()
	_tablet_dialog.queue_free()


func _handles(object: Object) -> bool:
	return object is TerrainWelt


func _edit(object: Object) -> void:
	if object == _terrain:
		return
	_lass_los()
	_terrain = object as TerrainWelt
	_linie_nr = -1
	_lies_linien.call_deferred()
	_leiste.hang_nr = -1
	_lies_haenge.call_deferred()
	if _terrain and _terrain.is_node_ready():
		_leiste.zeige_terrain(_terrain)
		_terrain.zeige_hoehenlinien(_leiste.hoehenlinien)
		_zeige_zonen()


func _make_visible(sichtbar: bool) -> void:
	_leiste.visible = sichtbar
	_zeige_tablet_knopf()
	if sichtbar and is_instance_valid(_terrain):
		_terrain.zeige_hoehenlinien(_leiste.hoehenlinien)
		_zeige_zonen()
	if not sichtbar:
		_lass_los()


## Beendet einen laufenden Strich und raeumt Kreis und Vorschau weg.
func _lass_los() -> void:
	if not is_instance_valid(_terrain):
		_malt = false
		_terrain = null
		return
	if _malt:
		_beende_strich()
	_ort = Vector2.INF
	_raste(null, null)
	_zeige_pinsel()
	_entferne_vorschau()
	_terrain.zeige_hoehenlinien(0.0)
	_terrain.zeige_zonen(false)


## Farbige Flaechen auf dem Boden, passend zum Werkzeug.
func _zeige_zonen() -> void:
	if not is_instance_valid(_terrain) or _terrain.daten == null:
		return
	if _leiste.werkzeug == Pinsel.Werkzeug.GEBIET:
		_terrain.zeige_gebiete(_leiste.gebiet)
	elif _leiste.werkzeug == Pinsel.Werkzeug.HANGTEXTUR:
		_terrain.zeige_umriss(_leiste.haenge.umriss(_leiste.hang_nr) if _leiste.haenge and _leiste.hang_nr >= 0 else PackedByteArray(), FARBE)
	else:
		_terrain.zeige_zonen(_leiste.werkzeug == Pinsel.Werkzeug.ZONE)


func _werkzeug_gewechselt() -> void:
	if _malt:
		_beende_strich()
	_zeige_pinsel()
	_linie_nr = -1
	_griff = {}
	_achse_unter_maus = -1
	_entwurf.clear()
	_raste(null, null)
	_lies_linien()
	_leiste.hang_nr = -1
	_lies_haenge()
	if is_instance_valid(_terrain):
		_zeige_zonen()


#region Eingabe

func _forward_3d_gui_input(kamera: Camera3D, event: InputEvent) -> int:
	if _bearbeitet_linien():
		return _bearbeite_linien(kamera, event)
	if not is_instance_valid(_terrain) or not _terrain.is_inside_tree() or _leiste.werkzeug in OHNE_PINSEL:
		return AFTER_GUI_INPUT_PASS
	var taste := event as InputEventKey
	if _leiste.nimmt_hoehe and taste and taste.pressed and taste.keycode == KEY_ESCAPE:
		_leiste.nimmt_hoehe = false
		_leiste.zeige_spaeter()
		return AFTER_GUI_INPUT_STOP
	if _malt and (_ecke != Vector2.INF or _pinsel.werkzeug == Pinsel.Werkzeug.BAUM) and taste and taste.pressed and taste.keycode == KEY_ESCAPE:
		_verwirf_flaeche()
		return AFTER_GUI_INPUT_STOP
	var maus := event as InputEventMouse
	if maus == null:
		return AFTER_GUI_INPUT_PASS
	var klick := event as InputEventMouseButton
	if klick and klick.pressed and klick.ctrl_pressed and klick.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var richtung := 1 if klick.button_index == MOUSE_BUTTON_WHEEL_UP else -1
		if _leiste.werkzeug == Pinsel.Werkzeug.BAUM:
			_leiste.stelle_baum(richtung, klick.shift_pressed)
			_zeige_pinsel()
		elif klick.shift_pressed and _leiste.hat_form():
			_leiste.drehe_form(richtung * 15.0)
		else:
			_leiste.aendere_groesse(richtung)
		return AFTER_GUI_INPUT_STOP
	if _leiste.werkzeug == Pinsel.Werkzeug.AUFKLEBER:
		return _klebe_mit_maus(kamera, maus)
	_finde_ort(kamera, maus.position)
	_maus_kamera = kamera
	if _leiste.werkzeug == Pinsel.Werkzeug.HANGTEXTUR:
		return _waehle_hang_mit_maus(klick)
	if klick and klick.button_index == MOUSE_BUTTON_LEFT:
		if klick.pressed and _ort != Vector2.INF and not _malt:
			if _leiste.nimmt_hoehe:
				_leiste.uebernimm_hoehe(_terrain.daten.hoehe_bei(_ort))
			else:
				_beginne_strich(klick.shift_pressed or _leiste.radiert(), klick.ctrl_pressed and _leiste.kann_glaetten())
		elif not klick.pressed and _malt:
			_fuehre_strich(maus)
			_beende_strich()
		elif _ort == Vector2.INF:
			return AFTER_GUI_INPUT_PASS # Neben die Karte geklickt: normale Auswahl.
		return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion:
		if _malt:
			_fuehre_strich(maus)
		elif _dockt_an() or _leiste.werkzeug == Pinsel.Werkzeug.FLUSS:
			_raste(_verbinder_bei(_ort, _leiste.typ if _leiste.werkzeug != Pinsel.Werkzeug.STRASSE else null) if _dockt_an() else null, null)
			_kreuzungen = [{} if _rasten[0] else _kreuzung_bei(_ort, _leiste.typ), {}]
		_zeige_pinsel(maus.shift_pressed, maus.ctrl_pressed)
		return AFTER_GUI_INPUT_STOP if _malt else AFTER_GUI_INPUT_PASS
	return AFTER_GUI_INPUT_PASS


func _finde_ort(kamera: Camera3D, maus: Vector2) -> void:
	var um := _terrain.global_transform.affine_inverse()
	var start := um * kamera.project_ray_origin(maus)
	var richtung := (um.basis * kamera.project_ray_normal(maus)).normalized()
	var treffer := _pinsel.strahl(start, richtung) if _malt else _terrain.daten.strahl(start, richtung)
	if treffer != Vector3.INF:
		_ort = Vector2(treffer.x, treffer.z)
	elif not _malt:
		_ort = Vector2.INF


func _beginne_strich(umkehren: bool, glaetten := false) -> void:
	if _leiste.werkzeug == Pinsel.Werkzeug.ZONE and _leiste.zone == null and not umkehren:
		_leiste._melde("Lege links erst eine Spawn-Zone an.")
		return
	if _leiste.werkzeug == Pinsel.Werkzeug.GEBIET:
		if _leiste.gebiet == null:
			_leiste._melde("Lege links erst eine Stadt, eine Route oder ein Ereignis an.")
			return
		var da := _terrain.daten.gebiete_typen
		if not da.has(_leiste.gebiet) and not umkehren and da.size() >= TerrainDaten.GEBIETE_MAX:
			_leiste._melde("Mehr als %d Gebiete passen nicht auf eine Karte." % TerrainDaten.GEBIETE_MAX)
			return
	_leiste.stelle_ein(_pinsel, _terrain, glaetten)
	_pinsel.umkehren = umkehren
	_pinsel.beginne(_terrain.daten, _ort)
	_start_hoehe = _terrain.daten.hoehe_bei(_ort)
	_offen_bereich = Rect2i()
	_offen_ebenen = 0
	_naechste_vorschau = 0
	_malt = true
	_zuletzt = _ort
	_pfad = PackedVector2Array([_ort])
	_gerade = false
	_ecke = Vector2.INF
	if _leiste.zieht_flaeche():
		_ecke = _ort
		_zeige_flaeche(umkehren)
	elif _pinsel.werkzeug == Pinsel.Werkzeug.BAUM:
		_zeige_baum(umkehren) # Gesetzt wird beim Loslassen, bis dahin laesst er sich noch verschieben.
	elif Pinsel.ist_linie(_pinsel.werkzeug):
		_zeige_band()
	else:
		_tupfe(PackedVector2Array([_ort]), 0.033)
		_zeige_form(false) # Sonst stuende schon der naechste Stempel auf dem ersten.
		set_process(not _pinsel.stempelt())


func _fuehre_strich(maus: InputEventMouse) -> void:
	if _ecke != Vector2.INF:
		if maus.ctrl_pressed: # Gleich lange Seiten.
			var ab := _ort - _ecke
			var weit := maxf(absf(ab.x), absf(ab.y))
			_ort = _ecke + Vector2(weit if ab.x >= 0.0 else -weit, weit if ab.y >= 0.0 else -weit)
		_zeige_flaeche(_pinsel.umkehren)
		return
	if not Pinsel.ist_linie(_pinsel.werkzeug):
		return
	_gerade = maus.ctrl_pressed or _pinsel.werkzeug == Pinsel.Werkzeug.RAMPE
	if _pfad[-1].distance_to(_ort) > 0.2:
		_pfad.append(_ort)
	if maus.ctrl_pressed and maus.shift_pressed:
		var ab := _ort - _pfad[0]
		_ort = _pfad[0] + Vector2.from_angle(snappedf(ab.angle(), PI / 4.0)) * ab.length()
	_zeige_band()


## Zeigt die Flaeche, die gerade aufgezogen wird.
func _zeige_flaeche(umkehren: bool) -> void:
	var halb := ((_ort - _ecke) * 0.5).abs().max(Vector2.ONE * 0.1)
	_terrain.zeige_pinsel((_ort + _ecke) * 0.5, minf(halb.x, halb.y), _leiste.ist_eckig(), _farbe_fuer(umkehren), _leiste.neigungsbereich(), halb)
	update_overlays()


## Esc bei einer Flaeche oder einem Baum: Bis zum Loslassen ist noch nichts geschehen, also gibt es auch nichts
## zurueckzunehmen.
func _verwirf_flaeche() -> void:
	_malt = false
	_ecke = Vector2.INF
	_pinsel.beende()
	_zeige_pinsel()


func _linie() -> PackedVector2Array:
	var pfad := PackedVector2Array([_pfad[0], _ort]) if _gerade else Pinsel.glaette_pfad(_pfad)
	_pinsel.verbinder = PackedStringArray()
	_pinsel.richtungen = PackedVector2Array()
	_pinsel.enden_hoehe = Linien.FREI
	_pinsel.partner.clear()
	_pinsel.feste_enden = Vector2i.ZERO
	_pinsel.anschluesse = [{}, {}]
	_kreuzungen = [{}, {}]
	if not (_dockt_an() or _pinsel.werkzeug == Pinsel.Werkzeug.FLUSS) or pfad.size() < 2:
		return pfad
	var typ: TerrainObjektTyp = _pinsel.typ if _pinsel.werkzeug == Pinsel.Werkzeug.REIHE else null
	var anfang := _verbinder_bei(_pfad[0], typ) if _dockt_an() else null
	var ende := _verbinder_bei(_ort, typ) if _dockt_an() else null
	if ende == anfang: # Noch nicht weit genug gezogen.
		ende = null
	_raste(anfang, ende)
	_kreuzungen[0] = {} if anfang else _kreuzung_bei(_pfad[0], typ)
	_kreuzungen[1] = {} if ende else _kreuzung_bei(_ort, typ)
	if _kreuzungen[0] and _kreuzungen[1] and _kreuzungen[0].ort.distance_to(_kreuzungen[1].ort) < 1.0:
		_kreuzungen[1] = {}
	_pinsel.anschluesse = _kreuzungen.duplicate()
	if anfang == null and ende == null and _kreuzungen[0].is_empty() and _kreuzungen[1].is_empty():
		return pfad
	var lagen: Array[Dictionary] = [{}, {}]
	_pinsel.verbinder = PackedStringArray(["", ""])
	for i in 2:
		if _rasten[i]:
			lagen[i] = _rasten[i].lage_auf(_terrain)
			_pinsel.verbinder[i] = _pfad_von(_rasten[i])
			_pinsel.enden_hoehe[i] = lagen[i].hoehe
		elif _kreuzungen[i]:
			lagen[i] = { ort = _kreuzungen[i].ort, richtung = Vector2.ZERO }
	if anfang == null and ende == null:
		_pinsel.verbinder = PackedStringArray()
	var e := Linien.eingerastet(pfad, lagen, _gerade)
	_pinsel.richtungen = e.richtungen
	return e.pfad


func _process(delta: float) -> void:
	if _bearbeitet_linien():
		var kamera := EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
		if kamera and not kamera.global_transform.is_equal_approx(_kamera_lage):
			_kamera_lage = kamera.global_transform
			update_overlays()
		return
	if not _malt or not is_instance_valid(_terrain):
		set_process(false)
		return
	var orte := PackedVector2Array()
	var weg := _ort - _zuletzt
	var schritte := ceili(weg.length() / maxf(_pinsel.radius * 0.35, 0.25))
	for i in schritte:
		orte.append(_zuletzt + weg * (i + 1.0) / schritte)
	if orte.is_empty():
		if not Pinsel.wirkt_dauernd(_pinsel.werkzeug, _pinsel.hang):
			if _offen_ebenen:
				_tupfe(orte, 0.0) # Zurueckgestellte Vorschau nachholen.
			return
		orte.append(_ort)
	_zuletzt = _ort
	_tupfe(orte, minf(delta, 0.1))
	update_overlays() # Die Hoehe unter der Maus aendert sich auch, wenn sie still steht.


func _tupfe(orte: PackedVector2Array, dt: float) -> void:
	var bereich := Rect2i()
	var ebenen := 0
	for ort in orte:
		var r := _pinsel.tupfe(ort, dt / orte.size())
		if r.has_area():
			bereich = bereich.merge(r) if bereich.has_area() else r
			ebenen |= _pinsel.tupfer_ebenen
	_offen_bereich = _offen_bereich.merge(bereich) if _offen_bereich.has_area() and bereich.has_area() else (bereich if bereich.has_area() else _offen_bereich)
	_offen_ebenen |= ebenen
	# Dauert die Vorschau laenger (grosse Seen), seltener zeichnen, damit der Pinsel fluessig bleibt.
	var jetzt := Time.get_ticks_usec()
	if jetzt < _naechste_vorschau or _offen_ebenen == 0:
		return
	_terrain.vorschau(_offen_bereich, _offen_ebenen)
	_offen_bereich = Rect2i()
	_offen_ebenen = 0
	var ende := Time.get_ticks_usec()
	_naechste_vorschau = ende + (ende - jetzt) * 2


func _beende_strich() -> void:
	set_process(false)
	if _pinsel.werkzeug == Pinsel.Werkzeug.AUFKLEBER:
		pass # Schon beim Ziehen gesetzt.
	elif _ecke != Vector2.INF:
		_pinsel.fuelle(_ecke, _ort)
		_ecke = Vector2.INF
		_zeige_pinsel()
	elif _pinsel.werkzeug == Pinsel.Werkzeug.BAUM:
		_pinsel.tupfe(_ort)
		if not _pinsel.umkehren:
			_leiste.wuerfle_baum()
		_zeige_pinsel.call_deferred()
	elif Pinsel.ist_linie(_pinsel.werkzeug):
		_pinsel.linie(_linie())
	elif _zuletzt != _ort and not _pinsel.stempelt():
		_pinsel.tupfe(_ort, 0.016)
	_malt = false
	_entferne_band()
	_raste(null, null)
	var strich := _pinsel.beende()
	if strich.is_empty():
		return
	_terrain.aktualisiere(_pinsel.bereich, _pinsel.ebenen)
	if _pinsel.form and _pinsel.werkzeug != Pinsel.Werkzeug.GLAETTEN:
		_leiste.wuerfle_drehung()
	_merke_aktion("Terrain: " + Leiste.INFO.get(_pinsel.werkzeug, Leiste.INFO[_leiste.werkzeug])[0], strich.vorher, strich.nachher, _ziehe_nachbarn_nach(_pinsel.bereich))


## "nachbarn" sind Karten, die sich mit veraendert haben, siehe _ziehe_nachbarn_nach().
func _merke_aktion(name_: String, vorher: Dictionary, nachher: Dictionary, nachbarn: Array[Dictionary] = []) -> void:
	var u := get_undo_redo()
	u.create_action(name_, UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(_terrain, &"wende_an", nachher)
	u.add_undo_method(_terrain, &"wende_an", vorher)
	_haenge_nachbarn_an(u, nachbarn)
	u.commit_action(false)


func _haenge_nachbarn_an(u: EditorUndoRedoManager, nachbarn: Array[Dictionary]) -> void:
	for s in nachbarn:
		u.add_do_method(s.terrain, &"wende_an", s.nachher)
		u.add_undo_method(s.terrain, &"wende_an", s.vorher)


## Passt nach einem Strich am Rand die Karten daneben an, wenn das in der Leiste gewuenscht ist.
func _ziehe_nachbarn_nach(bereich: Rect2i) -> Array[Dictionary]:
	if not _leiste.haelt_grenzen or not _terrain.is_inside_tree():
		return []
	return _gleiche_grenzen_an(_terrain, _leiste.uebergang, bereich)


## Liefert je geaenderter Karte { terrain, vorher, nachher }. Mit "bereich" gibt "t" vor, und es geschieht nur etwas, wenn
## er bis an eine Grenze reicht.
func _gleiche_grenzen_an(t: TerrainWelt, uebergang: float, bereich := Rect2i()) -> Array[Dictionary]:
	var welten := t.zusammenhang()
	var aus: Array[Dictionary] = []
	if welten.size() < 2:
		return aus
	var karten: Array[TerrainDaten] = []
	var orte: Array[Vector3] = []
	for w in welten:
		karten.append(w.daten)
		orte.append(w.global_position)
	var grenzen := Grenzen.new(karten, orte)
	if bereich.has_area() and not grenzen.am_rand(0, bereich):
		return aus
	for s in grenzen.gleiche_an(uebergang, PackedInt32Array([0]) if bereich.has_area() else PackedInt32Array()):
		welten[s.karte].aktualisiere(s.bereich, s.ebenen)
		aus.append({ terrain = welten[s.karte], vorher = s.vorher, nachher = s.nachher })
	return aus

#endregion

#region Aufkleber

func _klebe_mit_maus(kamera: Camera3D, maus: InputEventMouse) -> int:
	var um := _terrain.global_transform.affine_inverse()
	var treffer: Dictionary = _terrain._aufkleber.taste_ab(um * kamera.project_ray_origin(maus.position), (um.basis * kamera.project_ray_normal(maus.position)).normalized())
	var klick := maus as InputEventMouseButton
	if klick and klick.button_index == MOUSE_BUTTON_LEFT:
		if klick.pressed:
			if treffer.is_empty() or _malt:
				return AFTER_GUI_INPUT_PASS
			if _leiste.aufkleber_typ == null:
				_leiste._melde("Lege links erst einen Aufkleber-Typ an.")
				return AFTER_GUI_INPUT_STOP
			_leiste.stelle_ein(_pinsel, _terrain)
			_pinsel.umkehren = klick.shift_pressed
			_pinsel.taster = _terrain._aufkleber.taste_ab
			_pinsel.beginne(_terrain.daten, Vector2(treffer.ort.x, treffer.ort.z))
			_malt = true
			_letzter_treffer = {}
			_klebe(treffer)
		elif _malt:
			_beende_strich()
		return AFTER_GUI_INPUT_STOP
	if maus is InputEventMouseMotion:
		if _malt and treffer:
			_klebe(treffer)
		_zeige_vorschau(treffer, maus.shift_pressed)
		return AFTER_GUI_INPUT_STOP if _malt else AFTER_GUI_INPUT_PASS
	return AFTER_GUI_INPUT_PASS


func _klebe(treffer: Dictionary) -> void:
	var vorher := _pinsel.ebenen
	_pinsel.ebenen = 0
	if _pinsel.umkehren:
		_pinsel.reisse_ab(treffer.ort, _pinsel.radius + 0.2, _pinsel.aufkleber_typ)
	else:
		var weg: Vector3 = treffer.ort - _letzter_treffer.ort if _letzter_treffer else Vector3.ZERO
		var weite := _pinsel.radius * 2.0 * _pinsel.aufkleber_typ.abstand
		if _pinsel.streuung > 0.0:
			weite = minf(weite, maxf(_pinsel.streuung * 0.3, 0.1)) # Dichter ansetzen, damit die Flaeche sich fuellt.
		elif _letzter_treffer.is_empty() and _pinsel.aufkleber_typ.folgt_strich:
			_letzter_treffer = treffer # Erst mit der Bewegung steht die Richtung fest.
			_pinsel.ebenen = vorher
			return
		if _letzter_treffer.is_empty() or weg.length() >= weite:
			if _pinsel.klebe(treffer, weg):
				_letzter_treffer = treffer
			elif _pinsel.streuung > 0.0:
				_letzter_treffer = treffer
	if _pinsel.ebenen:
		_terrain.vorschau(Rect2i(), _pinsel.ebenen)
	_pinsel.ebenen |= vorher


func _zeige_vorschau(treffer: Dictionary, weg := false) -> void:
	var typ := _leiste.aufkleber_typ
	if treffer.is_empty() or typ == null or typ.bilder.is_empty():
		_entferne_vorschau()
		return
	if not is_instance_valid(_vorschau):
		_vorschau = Decal.new()
		_terrain.add_child(_vorschau, false, Node.INTERNAL_MODE_BACK)
	if not _malt:
		_leiste.stelle_ein(_pinsel, _terrain)
	var a := _pinsel.naechster_aufkleber
	if a.is_empty() or a.get("typ") != typ or a.get("basis") != _pinsel.radius:
		_pinsel.wuerfle_aufkleber()
		a = _pinsel.naechster_aufkleber
		a.typ = typ
		a.basis = _pinsel.radius
	TerrainWelt.Aufkleber.richte_ein(_vorschau, typ, a.bild, treffer.ort, treffer.normale, a.drehung, a.groesse, treffer.fremd)
	_vorschau.modulate = Color(1.0, 0.25, 0.2, 0.7) if weg else Color(_vorschau.modulate, _vorschau.modulate.a * 0.75)


func _entferne_vorschau() -> void:
	if is_instance_valid(_vorschau):
		_vorschau.queue_free()
	_vorschau = null

#endregion

#region Anzeige

func _zeige_pinsel(umkehren := false, strg := false) -> void:
	if not is_instance_valid(_terrain) or _terrain.daten == null:
		return
	update_overlays()
	var w := _leiste.werkzeug
	_zeige_form(_ort != Vector2.INF and _leiste.hat_form() and not _malt and not strg, umkehren)
	if w != Pinsel.Werkzeug.AUFKLEBER:
		_entferne_vorschau()
	if w == Pinsel.Werkzeug.BAUM and _ort != Vector2.INF:
		_zeige_baum(_pinsel.umkehren if _malt else umkehren)
		return
	_terrain.zeige_objekt(null)
	if _ort == Vector2.INF or w in OHNE_PINSEL or w == Pinsel.Werkzeug.AUFKLEBER:
		_terrain.zeige_pinsel(Vector2.ZERO, 0.0, false, FARBE)
		return
	if _leiste.nimmt_hoehe or w == Pinsel.Werkzeug.HANGTEXTUR:
		_terrain.zeige_pinsel(_ort, 0.25, false, FARBE)
		return
	if _leiste.zieht_flaeche():
		if _malt and _ecke != Vector2.INF:
			_zeige_flaeche(_pinsel.umkehren)
		else: # Nur die Stelle, an der die erste Ecke hinkaeme.
			_terrain.zeige_pinsel(_ort, 0.25, _leiste.ist_eckig(), _farbe_fuer(umkehren or _leiste.radiert()))
		return
	if strg and _leiste.kann_glaetten():
		_terrain.zeige_pinsel(_ort, _leiste.radius(), _leiste.eckig and _leiste.hat_ecken(), FARBE_GLATT)
		return
	_terrain.zeige_pinsel(_ort, _leiste.radius(), _leiste.eckig and _leiste.hat_ecken(), _farbe_fuer(umkehren or _leiste.radiert()), _leiste.neigungsbereich())


## Der naechste Baum an der Maus oder, zum Entfernen, ein roter Kreis um den, der verschwindet.
func _zeige_baum(weg: bool) -> void:
	if weg:
		_terrain.zeige_objekt(null)
		var stelle := Pinsel.naechster_baum(_terrain.daten, _ort)
		var ort := _ort
		if stelle.x >= 0:
			ort = Vector2(_terrain.daten.objekte[stelle.x][stelle.y], _terrain.daten.objekte[stelle.x][stelle.y + 1])
		_terrain.zeige_pinsel(ort, 1.0 if stelle.x >= 0 else 0.25, false, FARBE_WEG)
		return
	_terrain.zeige_pinsel(_ort, 0.25, false, FARBE)
	_terrain.zeige_objekt(_leiste.typ, _ort, deg_to_rad(_leiste.baum_drehung), _leiste.baum_skala(), _leiste.baum_modell)


## Rot, wenn etwas verschwindet, bei Zonen und Gebieten deren eigene Farbe.
func _farbe_fuer(weg: bool) -> Color:
	if weg or _leiste.werkzeug == Pinsel.Werkzeug.RADIERER:
		return FARBE_WEG
	if _leiste.werkzeug == Pinsel.Werkzeug.ZONE and _leiste.zone:
		return _leiste.zone.farbe
	if _leiste.werkzeug == Pinsel.Werkzeug.GEBIET and _leiste.gebiet:
		return _leiste.gebiet.farbe
	return FARBE


## Vorschau der Pinselform: beim Anheben mit dem Stempel als fertiger Berg, sonst als Muster auf dem Boden.
func _zeige_form(an: bool, umkehren := false) -> void:
	if not an:
		_terrain.zeige_form(Vector2.ZERO, 0.0, null)
		return
	var fuer := [_leiste.hoehenform_bild, _leiste.radius()]
	if _form_fuer != fuer:
		_form_fuer = fuer
		_form_textur = ImageTexture.create_from_image(Pinselform.fuer_radius(fuer[0], fuer[1]))
	var hoch := (_leiste.werkzeug == Pinsel.Werkzeug.HOEHER) != umkehren
	_terrain.zeige_form(_ort, _leiste.radius(), _form_textur, deg_to_rad(_leiste.form_drehung), _leiste.stempel_hoehe if hoch and _leiste.stempelt else 0.0,
			_terrain.daten.hoehe_bei(_ort) if _leiste.begrenzt else INF, FARBE if hoch else FARBE_WEG)


## Hoehe und Neigung unter der Maus, beim Formen auch der Unterschied zur Stelle, an der der Strich begann.
func _hoehenangabe() -> String:
	if not is_instance_valid(_terrain) or _terrain.daten == null or _ort == Vector2.INF or _leiste.werkzeug in OHNE_PINSEL or _leiste.werkzeug == Pinsel.Werkzeug.AUFKLEBER:
		return ""
	var hier := _terrain.daten.hoehe_bei(_ort)
	var text := "Höhe %s m     Neigung %d°" % [("%.2f" % hier).replace(".", ","), roundi(_terrain.daten.neigung_bei(_ort))]
	if _malt and _ecke != Vector2.INF:
		var ab := (_ort - _ecke).abs()
		text += ("     Fläche %.1f × %.1f m" % [ab.x, ab.y]).replace(".", ",")
	elif _malt:
		text += "     seit Ansatz %s m" % ("%+.2f" % (hier - _start_hoehe)).replace(".", ",")
	return text


func _male_hoehenangabe(flaeche: Control) -> void:
	var text := _hoehenangabe()
	if text.is_empty() or not is_instance_valid(_maus_kamera) or _maus_kamera != _kamera_von(flaeche):
		return
	var skala := EditorInterface.get_editor_scale()
	var schrift := flaeche.get_theme_default_font()
	var hoch := int(14 * skala)
	var masse := schrift.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, hoch)
	var ecke := Vector2((flaeche.size.x - masse.x) * 0.5, flaeche.size.y - masse.y - 18.0 * skala)
	flaeche.draw_rect(Rect2(ecke - Vector2(10, 5) * skala, masse + Vector2(20, 10) * skala), Color(0.0, 0.0, 0.0, 0.55))
	flaeche.draw_string(schrift, ecke + Vector2(0.0, schrift.get_ascent(hoch)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, hoch, Color.WHITE)


func _kamera_von(flaeche: Control) -> Camera3D:
	for i in 4:
		var ansicht := EditorInterface.get_editor_viewport_3d(i)
		if flaeche.get_parent().is_ancestor_of(ansicht):
			return ansicht.get_camera_3d()
	return null


## Zeigt die gezogene Linie als farbiges Band auf dem Boden.
func _zeige_band() -> void:
	if _band == null:
		_band = MeshInstance3D.new()
		_band.mesh = ImmediateMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = true
		m.albedo_color = Color(FARBE, 0.45)
		_band.material_override = m
		_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_terrain.add_child(_band, false, Node.INTERNAL_MODE_BACK)
	var mesh := _band.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var pfad := _linie()
	var laenge := pfad[0].distance_to(pfad[-1])
	if pfad.size() < 2 or (pfad.size() == 2 and laenge < 0.05):
		return
	var ende := pfad[-1]
	pfad = Pinsel.verteile(pfad, 0.5)
	pfad.append(ende + Vector2(0.001, 0.0))
	var halb := _pinsel.radius
	if _pinsel.werkzeug == Pinsel.Werkzeug.REIHE:
		halb = 0.3
		if _pinsel.typ and _pinsel.typ.art == TerrainObjektTyp.Art.EINZELN:
			halb = maxf(0.3, (_pinsel.reihen - 1) * _pinsel.abstand * 0.5)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in pfad.size():
		var richtung := (pfad[mini(i + 1, pfad.size() - 1)] - pfad[maxi(i - 1, 0)]).normalized()
		for seite: float in [-1.0, 1.0]:
			var p := pfad[i] + richtung.orthogonal() * halb * seite
			mesh.surface_add_vertex(Vector3(p.x, _terrain.daten.hoehe_bei(p) + 0.05, p.y))
	mesh.surface_end()


func _entferne_band() -> void:
	if is_instance_valid(_band):
		_band.queue_free()
	_band = null

#endregion

#region Texturen und Modelle

## Das Aussehen der Karte. Fehlt es, wird das gemeinsame des Projekts benutzt oder angelegt.
func _hole_aussehen() -> TerrainAussehen:
	if _terrain.aussehen == null:
		if not ResourceLoader.exists(TerrainAussehen.GEMEINSAM) and not _leiste.speichere(TerrainAussehen.new(), TerrainAussehen.GEMEINSAM):
			return null
		_terrain.aussehen = load(TerrainAussehen.GEMEINSAM)
	return _terrain.aussehen


func _aendere_boden(boden: int, was: StringName, wert: Variant) -> void:
	if not is_instance_valid(_terrain):
		return
	var a := _hole_aussehen()
	if a == null:
		return
	# Beim Ziehen am Regler entsteht nur ein Schritt, und die Leiste baut sich nicht unter der Maus neu auf.
	var regler := was in [&"groesse", &"relief"]
	var u := get_undo_redo()
	# Der Name nennt Boden und Eigenschaft: Godot fasst gleichnamige Schritte zusammen, die schnell aufeinander folgen.
	u.create_action("Terrain: %s anpassen (%s)" % [a.lies(boden, &"name"), was], UndoRedo.MERGE_ENDS if regler else UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(a, &"setze", boden, was, wert)
	u.add_undo_method(a, &"setze", boden, was, a.lies(boden, was))
	if not regler:
		_frische_leiste_auf(u)
	u.commit_action()


func _setze_eigenen_boden(typ: TerrainBodenTyp, boden: int) -> void:
	if not is_instance_valid(_terrain):
		return
	var a := _hole_aussehen()
	if a == null:
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Eigener Boden" if typ else "Terrain: Boden entfernen", UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(a, &"setze_eigenen", boden, typ)
	u.add_undo_method(a, &"setze_eigenen", boden, a.eigener(boden))
	_frische_leiste_auf(u)
	u.commit_action()


func _frische_leiste_auf(u: EditorUndoRedoManager) -> void:
	u.add_do_method(_leiste, &"zeige_spaeter")
	u.add_undo_method(_leiste, &"zeige_spaeter")


func _tausche_modelle(typ: TerrainObjektTyp, szenen: Array[PackedScene]) -> void:
	var u := get_undo_redo()
	u.create_action("Terrain: Modelle von " + typ.name, UndoRedo.MERGE_DISABLE, _terrain)
	for schritt: Array in [[&"add_do_method", szenen], [&"add_undo_method", typ.szenen.duplicate()]]:
		u.call(schritt[0], self, &"_setze_modelle", typ, schritt[1])
	u.commit_action()


func _setze_modelle(typ: TerrainObjektTyp, szenen: Array[PackedScene]) -> void:
	typ.szenen = szenen # Meldet die Aenderung an alle offenen Karten.
	_leiste.speichere(typ)
	_leiste.lade_typen()

#endregion

#region Spawn-Zonen und Foliage

## Aendert eine Zone oder einen Foliage-Typ, speichert ihn und macht es rueckgaengig machbar.
func _aendere_eigenes(was_: Resource, was: StringName, wert: Variant) -> void:
	var regler := was in [&"hoechstens", &"nachschub", &"dichte", &"bild_hoehe", &"wind", &"deckkraft", &"woelbung", &"haeufigkeit", &"lautstaerke", &"ueberblendung"]
	var feld := &"monster" if was == &"haeufigkeit" else was # Die Haeufigkeit steckt in der Liste der Monster.
	var u := get_undo_redo()
	u.create_action("Terrain: %s anpassen (%s)" % [was_.name, was], UndoRedo.MERGE_ENDS if regler else UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(self, &"_setze_eigenes", was_, feld, wert)
	u.add_undo_method(self, &"_setze_eigenes", was_, feld, was_.get(feld))
	if was == &"haeufigkeit":
		u.add_undo_method(_leiste, &"zeige_spaeter")
	if not regler and was != &"farbe":
		_frische_leiste_auf(u)
	u.commit_action()


func _setze_eigenes(was_: Resource, was: StringName, wert: Variant) -> void:
	was_.set(was, wert)
	_leiste.speichere(was_)
	if was == &"farbe":
		_zeige_zonen()


## Loescht eine Zone samt allem, was in der offenen Szene damit gemalt ist.
## Ihre Datei verschwindet erst, wenn keine gespeicherte Karte sie mehr braucht. Sonst liesse sich die Karte nicht mehr laden.
func _loesche_zone(zone: Resource) -> void:
	if not is_instance_valid(_terrain):
		return
	var szene := EditorInterface.get_edited_scene_root()
	var karten := _karten_mit(zone, szene)
	var woanders := _andere_nutzer(zone, szene)
	if woanders and karten.is_empty():
		_leiste._melde("%s wird noch benutzt von %s. Dort öffnen, löschen und speichern." % [zone.name, ", ".join(woanders)])
		return
	var u := get_undo_redo()
	u.create_action("Terrain: %s löschen" % zone.name, UndoRedo.MERGE_DISABLE, _terrain)
	for t in karten:
		var ist_gebiet := zone is TerrainGebiet
		u.add_do_method(t, &"wende_an", t.daten.ohne_gebiet(zone) if ist_gebiet else t.daten.ohne_zone(zone))
		u.add_undo_method(t, &"wende_an", t.daten.lies(t.daten.alles(), TerrainDaten.Ebene.GEBIETE if ist_gebiet else TerrainDaten.Ebene.ZONEN))
	if woanders.is_empty():
		u.add_do_method(self, &"_nimm_zone_weg", zone)
		u.add_undo_method(self, &"_hole_zone_zurueck", zone, ResourceLoader.get_resource_uid(zone.resource_path))
	u.commit_action()
	if woanders:
		_leiste._melde("%s ist hier entfernt, bleibt aber in der Liste. Benutzt wird sie noch von %s. Dort öffnen, löschen und speichern." % [zone.name, ", ".join(woanders)])


func _nimm_zone_weg(zone: Resource) -> void:
	_leiste.geloescht.append(zone)
	_leiste.lade_typen()
	_raeume_zonen_auf()


func _hole_zone_zurueck(zone: Resource, uid: int) -> void:
	_leiste.geloescht.erase(zone)
	var datei := zone.resource_path
	if not FileAccess.file_exists(datei) and _leiste.speichere(zone, datei) and uid != ResourceUID.INVALID_ID:
		ResourceSaver.set_uid(datei, uid)
		EditorInterface.get_resource_filesystem().update_file(datei)
	if zone is TerrainGebiet:
		_leiste.gebiet = zone
	else:
		_leiste.zone = zone
	_leiste.lade_typen()


## Legt die Dateien geloeschter Zonen in den Papierkorb, sobald nichts Gespeichertes mehr auf sie zeigt.
func _raeume_zonen_auf() -> void:
	for zone: Resource in _leiste.geloescht.duplicate():
		var datei := zone.resource_path
		if not _dateien_mit(datei).is_empty():
			continue
		_leiste.geloescht.erase(zone)
		if FileAccess.file_exists(datei) and OS.move_to_trash(ProjectSettings.globalize_path(datei)) != OK:
			_leiste._melde("%s konnte nicht gelöscht werden." % datei, true)
		EditorInterface.get_resource_filesystem().update_file(datei)


## Ohne Speichern geschlossen: Die Zone ist auf der Karte noch da und kommt zurueck in die Liste.
func _szene_geschlossen(_datei: String) -> void:
	if _leiste.geloescht:
		_leiste.geloescht.clear()
		_leiste.lade_typen()


func _karten_in(szene: Node) -> Array[TerrainWelt]:
	var aus: Array[TerrainWelt] = []
	if szene is TerrainWelt and (szene as TerrainWelt).daten:
		aus.append(szene)
	for n in szene.find_children("*", "Node3D", true, false):
		if n is TerrainWelt and n.daten:
			aus.append(n)
	return aus


func _karten_mit(zone: Resource, szene: Node) -> Array[TerrainWelt]:
	return _karten_in(szene).filter(func(t: TerrainWelt) -> bool: return t.daten.gebiete_typen.has(zone) if zone is TerrainGebiet else t.daten.zonen_typen.has(zone))


## Namen aller Dateien ausserhalb dieser Szene, die die Zone brauchen, auch in anderen offenen Szenen.
func _andere_nutzer(zone: Resource, szene: Node) -> PackedStringArray:
	var hier := [szene.scene_file_path]
	for t in _karten_in(szene):
		hier.append(t.daten.resource_path)
	var aus := PackedStringArray()
	for datei in _dateien_mit(zone.resource_path):
		if datei not in hier:
			aus.append(datei.get_file())
	for andere: Node in EditorInterface.get_open_scene_roots():
		var name_ := andere.scene_file_path.get_file() if andere.scene_file_path else String(andere.name)
		if andere != szene and not aus.has(name_) and _karten_mit(zone, andere).any(func(t: TerrainWelt) -> bool: return t.daten.resource_path.is_empty() or t.daten.resource_path not in hier):
			aus.append(name_)
	return aus


## Alle gespeicherten Szenen und Ressourcen, die diese Datei brauchen.
## Sucht direkt in den Ordnern, denn eben erst gespeicherte Karten kennt das Dateisystem des Editors noch nicht.
func _dateien_mit(gesucht: String) -> PackedStringArray:
	var uid := ResourceUID.id_to_text(ResourceLoader.get_resource_uid(gesucht))
	var aus := PackedStringArray()
	var offen: Array[String] = ["res://"]
	while offen:
		var ordner: String = offen.pop_back()
		if FileAccess.file_exists(ordner.path_join(".gdignore")):
			continue
		for name_ in DirAccess.get_directories_at(ordner):
			if not name_.begins_with("."):
				offen.append(ordner.path_join(name_))
		for name_ in DirAccess.get_files_at(ordner):
			if name_.get_extension() in ["tscn", "scn", "tres", "res"]:
				var datei := ordner.path_join(name_)
				for braucht in ResourceLoader.get_dependencies(datei):
					var teile := braucht.split("::")
					if gesucht in teile or uid in teile:
						aus.append(datei)
						break
	return aus

#endregion

#region Anschluss

const RAND_EBENEN := TerrainDaten.Ebene.HOEHE | TerrainDaten.Ebene.BODEN | TerrainDaten.Ebene.GRAS | TerrainDaten.Ebene.WASSER | TerrainDaten.Ebene.FARBE


func _schliesse_an(seite: TerrainDaten.Seite, datei: String, uebergang: float) -> void:
	if not is_instance_valid(_terrain):
		return
	var nachbar: TerrainDaten
	var laengs := 0
	var hoehe := 0.0
	if datei:
		nachbar = load(datei) as TerrainDaten
		if nachbar == null or nachbar == _terrain.daten:
			_leiste._melde("Das ist nicht die Karte eines Nachbarn: " + datei.get_file(), true)
			return
	else:
		var gefunden := _terrain.nachbar_an(seite)
		if gefunden.is_empty():
			return
		nachbar = gefunden.terrain.daten
		laengs = gefunden.laengs
		hoehe = gefunden.hoehe
	var d := _terrain.daten
	if nachbar.wasser:
		d.stelle_wasser_bereit()
	if nachbar.boden_c:
		d.stelle_eigene_boeden_bereit()
	if nachbar.boden_e:
		d.stelle_weitere_boeden_bereit()
	var streifen := d.randstreifen(seite, uebergang)
	var vorher := d.lies(streifen, RAND_EBENEN)
	vorher.angeschlossen = d.angeschlossen
	d.schliesse_an(seite, nachbar, uebergang, laengs, hoehe)
	var nachher := d.lies(streifen, RAND_EBENEN)
	nachher.angeschlossen = d.angeschlossen
	_terrain.aktualisiere(streifen, RAND_EBENEN)
	_merke_aktion("Terrain: Karte anschließen", vorher, nachher)


func _gleiche_alle_an(uebergang: float) -> void:
	if not is_instance_valid(_terrain):
		return
	var schritte := _gleiche_grenzen_an(_terrain, uebergang)
	if schritte.is_empty():
		_leiste._melde("Alle Grenzen passen schon zusammen.")
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Grenzen angleichen", UndoRedo.MERGE_DISABLE, _terrain)
	_haenge_nachbarn_an(u, schritte)
	u.commit_action(false)
	_leiste._melde("%d Karten angeglichen." % schritte.size())


## Legt eine zweite Karte direkt daneben an. So waechst eine offene Welt Stueck fuer Stueck.
func _lege_nachbar_an(seite: TerrainDaten.Seite, uebergang: float) -> void:
	if not is_instance_valid(_terrain):
		return
	var wurzel := _terrain.owner
	if wurzel == null:
		_leiste._melde("Dafür muss das TerrainWelt unter einem anderen Node liegen, z. B. einem Node3D.", true)
		return
	var alt := _terrain.daten
	var d := TerrainDaten.neu(alt.groesse)
	var summe := 0.0
	for i in alt.punkte():
		summe += alt.hoehen[alt._randpunkt(seite, i, 0)]
	d.hoehen.fill(summe / alt.punkte())
	d.schliesse_an(TerrainDaten.gegenueber(seite), alt, uebergang)
	var neu := TerrainWelt.new()
	neu.name = "TerrainWelt"
	neu.daten = d
	for was: StringName in [&"aussehen", &"spieler", &"gras_sichtweite", &"gras_schatten", &"modell_details", &"weicher_uebergang", &"raster_groesse", &"boden_shader", &"nur_sichtbares", &"sicht_rand", &"sicht_kamera", &"huegel_verdecken", &"kollision_ebene", &"kollision_maske", &"wasser_sperrt", &"monster_spawnen", &"gebiete_musik", &"grundmusik", &"grundmusik_lautstaerke", &"musik_bus"]:
		neu.set(was, _terrain.get(was))
	var weg := TerrainDaten.aussen(seite)
	neu.position = _terrain.position + Vector3(weg.x, 0, weg.y) * alt.groesse
	var eltern := _terrain.get_parent()
	var u := get_undo_redo()
	u.create_action("Terrain: Neue Karte", UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(eltern, &"add_child", neu, true)
	u.add_do_property(neu, &"owner", wurzel)
	u.add_do_reference(neu)
	u.add_undo_method(eltern, &"remove_child", neu)
	u.commit_action()
	_leiste.zeige_spaeter()

#endregion

#region Verbinder

## Kann die Linie, die das gewaehlte Werkzeug zieht, an einem TerrainVerbinder andocken?
func _dockt_an() -> bool:
	var w := _leiste.werkzeug
	if w == Pinsel.Werkzeug.STRASSE:
		return true
	return w != Pinsel.Werkzeug.BAUM and Leiste.REIHEN.has(w) and _leiste.typ != null and _leiste.typ.art == TerrainObjektTyp.Art.KETTE


## Alle Verbinder der offenen Szene.
func _alle_verbinder() -> Array[TerrainVerbinder]:
	var aus: Array[TerrainVerbinder] = []
	var szene := EditorInterface.get_edited_scene_root()
	if szene and szene.is_inside_tree():
		for v in szene.get_tree().get_nodes_in_group(TerrainVerbinder.GRUPPE):
			if v is TerrainVerbinder and (v == szene or szene.is_ancestor_of(v)):
				aus.append(v)
	return aus


## Der naechste passende Verbinder, in dessen Reichweite der Ort liegt, oder null. "typ" null steht fuer eine Strasse.
func _verbinder_bei(ort: Vector2, typ: TerrainObjektTyp) -> TerrainVerbinder:
	var bester: TerrainVerbinder = null
	var naechste := INF
	if ort == Vector2.INF:
		return null
	for v in _alle_verbinder():
		if not v.verbindet & TerrainVerbinder.art_von(typ) or not v.is_visible_in_tree():
			continue
		var am: Vector2 = v.lage_auf(_terrain).ort
		var ab := am.distance_to(ort)
		if ab <= v.reichweite and ab < naechste and _terrain.daten.ist_auf_karte(am):
			naechste = ab
			bester = v
	return bester


## Wo die Linie an einer anderen derselben Art ansetzen wuerde, siehe Linien.anschluss_bei().
func _kreuzung_bei(ort: Vector2, typ: TerrainObjektTyp) -> Dictionary:
	if ort == Vector2.INF:
		return {}
	match _leiste.werkzeug:
		Pinsel.Werkzeug.STRASSE: return Linien.anschluss_bei(_terrain.daten, ort, TerrainLinie.Art.STRASSE)
		Pinsel.Werkzeug.FLUSS: return Linien.anschluss_bei(_terrain.daten, ort, TerrainLinie.Art.FLUSS)
	return Linien.anschluss_bei(_terrain.daten, ort, TerrainLinie.Art.REIHE, typ)


func _raste(anfang: TerrainVerbinder, ende: TerrainVerbinder) -> void:
	_kreuzungen = [{}, {}]
	for v in _rasten:
		if is_instance_valid(v) and v != anfang and v != ende:
			v.leuchte(false)
	_rasten = [anfang, ende]
	for v in _rasten:
		if v:
			v.leuchte(true)


## Laesst das Ende einrasten, das beim Aendern einer Linie gerade gezogen wird.
func _raste_entwurf_ein() -> void:
	var l := _terrain.daten.linien[_linie_nr]
	var v: TerrainVerbinder = null
	if l.art != TerrainLinie.Art.FLUSS and (_punkt == 0 or _punkt == _entwurf.size() - 1):
		v = _verbinder_bei(_entwurf[_punkt], l.typ)
	if v:
		_entwurf[_punkt] = v.lage_auf(_terrain).ort
	_raste(v if _punkt == 0 else null, v if _punkt > 0 else null)
	# Fluesse nur an ihren Enden: Mitten im Lauf gaebe es zwei Wasserstaende.
	if v == null and (l.art != TerrainLinie.Art.FLUSS or _punkt == 0 or _punkt == _entwurf.size() - 1):
		var a := Linien.anschluss_bei(_terrain.daten, _entwurf[_punkt], l.art, l.typ, _linie_nr, l.knoten_fuer(_entwurf)[_punkt] if l.knoten else 0)
		if a:
			_entwurf[_punkt] = a.ort
			_kreuzungen[0] = a


## Haengt die Enden einer neuen Linie an die Verbinder, an denen sie einrasten.
func _verknuepfe_enden(l: TerrainLinie) -> void:
	for ende in 2:
		if _rasten[ende]:
			var lage := _rasten[ende].lage_auf(_terrain)
			Linien.verknuepfe(l, ende, _pfad_von(_rasten[ende]), Linien.passende_richtung(l.punkte, ende, lage.richtung) if l.punkte.size() > 2 else Vector2.ZERO, lage.hoehe)
			l.gezogen = PackedVector2Array()


func _pfad_von(v: TerrainVerbinder) -> String:
	var pfad := String(EditorInterface.get_edited_scene_root().get_path_to(v))
	_pfade[v.get_instance_id()] = pfad
	return pfad


## Der Verbinder zu einem gemerkten Pfad oder null, wenn es ihn nicht mehr gibt.
func _finde_verbinder(pfad: String) -> TerrainVerbinder:
	var szene := EditorInterface.get_edited_scene_root()
	var v := szene.get_node_or_null(pfad) as TerrainVerbinder
	if v == null and _fruehere_pfade.has(pfad):
		v = instance_from_id(_fruehere_pfade[pfad]) as TerrainVerbinder
	return v if v and v.is_inside_tree() and szene.is_ancestor_of(v) else null


func _verbinder_bewegt(v: TerrainVerbinder, davor: Transform3D) -> void:
	var nummer := v.get_instance_id()
	if not _im_schritt.has(nummer):
		_im_schritt[nummer] = true
		_bewegt[nummer] = _bewegt.get(nummer, []) + [davor]
	_bewegt_im_bild = Engine.get_process_frames()


## Nach jedem fertigen Schritt im Editor. Solange noch gezogen wird, gibt es keinen.
func _pruefe_verbinder() -> void:
	_letzter_schritt = Time.get_ticks_msec()
	_schritt_im_bild = Engine.get_process_frames()
	_im_schritt.clear()
	if _anhang and (_anhang.liste as UndoRedo).has_redo():
		_anhang = {} # Rueckgaengig gemacht. Ein neuer Schritt an derselben Stelle ist ein anderer.
	_lies_pfade.call_deferred()
	_zieht_nach.start() # Auch ohne Bewegung, denn Godot meldet sie erst ein Bild spaeter.


## Merkt sich, wo die Verbinder im Szenenbaum stehen. Hat sich ein Pfad geaendert, bekommen ihn auch die Linien.
func _lies_pfade() -> void:
	var szene := EditorInterface.get_edited_scene_root()
	if szene == null:
		return
	var neu := {}
	for v in _alle_verbinder():
		var nummer := v.get_instance_id()
		var pfad := String(szene.get_path_to(v))
		if _pfade.get(nummer, pfad) != pfad:
			neu[_pfade[nummer]] = pfad
			_fruehere_pfade[_pfade[nummer]] = nummer
		_pfade[nummer] = pfad
	if neu.is_empty():
		return
	for t in _karten_in(szene):
		for l in t.daten.linien:
			for ende in l.verbinder.size():
				if neu.has(l.verbinder[ende]):
					l.verbinder[ende] = neu[l.verbinder[ende]]
					t.daten.geaendert = true


## Fuehrt die Linien wieder an die Verbinder, die sich bewegt haben. Das gehoert zum selben Schritt wie das Bewegen: Ein
## Strg + Z nimmt beides zurueck.
func _ziehe_linien_nach() -> void:
	var szene := EditorInterface.get_edited_scene_root()
	if szene == null or _bewegt.is_empty():
		return
	if _malt or _griff:
		_zieht_nach.start()
		return
	if _bewegt_im_bild > _schritt_im_bild + 2:
		return # Gleich nach dem letzten Schritt wird schon wieder gezogen. Beim Loslassen geht es weiter.
	var bewegt := _bewegt
	_bewegt = {}
	_im_schritt.clear()
	# Nur kurz nach dem Bewegen laesst sich noch etwas an diesen Schritt anhaengen, darum muss das vor dem Rechnen geschehen.
	# Der Verwalter des Editors kann es nicht, es geht direkt an seine Liste.
	var haengt_an := Time.get_ticks_msec() - _letzter_schritt < 600
	var liste: UndoRedo = null
	var nummer := -1 # Solange der Schritt offen ist, verraet die Liste sie nicht.
	var schritte := []
	for t in _karten_in(szene):
		if not t.is_inside_tree():
			continue
		var ohne_platz := []
		for versuch in t.daten.linien.size() * 2:
			var plan := _naechste_verrutschte(t, bewegt, ohne_platz)
			if plan.is_empty():
				break
			if haengt_an and liste == null:
				liste = get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(t))
				nummer = liste.get_current_action()
				liste.create_action(liste.get_action_name(nummer), UndoRedo.MERGE_ALL)
			var e := Linien.aendere(t.daten, plan.nr, plan.neu)
			if e.is_empty():
				ohne_platz.append(t.daten.linien[plan.nr])
				continue
			t.aktualisiere(e.bereich, e.ebenen)
			if t == _terrain and _linie_nr == plan.nr:
				_linie_nr = e.stelle
			schritte.append([t, e.vorher, e.nachher])
			if _leiste.haelt_grenzen:
				for s in _gleiche_grenzen_an(t, _leiste.uebergang, e.bereich):
					schritte.append([s.terrain, s.vorher, s.nachher])
		if ohne_platz:
			_leiste._melde("Eine verbundene Linie passt so nicht mehr auf die Karte und bleibt, wo sie war.")
	if liste:
		# Ein Regler im Inspektor haengt oft mehrmals an denselben Schritt an. Dann waechst dieselbe Reihe weiter, denn
		# zurueck muss es genau in umgekehrter Folge gehen.
		if _anhang and _anhang.liste == liste and _anhang.nummer == nummer and _anhang.name == liste.get_action_name(nummer):
			_anhang.schritte.append_array(schritte)
		else:
			_anhang = { liste = liste, schritte = schritte, nummer = nummer, name = liste.get_action_name(nummer) }
		liste.add_do_method(_wende_schritte_an.bind(_anhang.schritte, false))
		liste.add_undo_method(_wende_schritte_an.bind(_anhang.schritte, true))
		liste.commit_action(false)
	elif schritte:
		var u := get_undo_redo()
		u.create_action("Terrain: Linien nachziehen", UndoRedo.MERGE_DISABLE, schritte[0][0])
		u.add_do_method(self, &"_wende_schritte_an", schritte, false)
		u.add_undo_method(self, &"_wende_schritte_an", schritte, true)
		u.commit_action(false)
	_lies_linien()


func _wende_schritte_an(schritte: Array, zurueck: bool) -> void:
	for i in schritte.size():
		var s: Array = schritte[-1 - i if zurueck else i]
		if is_instance_valid(s[0]):
			s[0].wende_an(s[1 if zurueck else 2])


## Die naechste Linie einer Karte	_lies_linien()


## Die naechste Linie einer Karte, deren Verbinder weitergerueckt ist: { nr, neu } oder {}.
func _naechste_verrutschte(t: TerrainWelt, bewegt: Dictionary, ohne_platz: Array) -> Dictionary:
	for nr in t.daten.linien.size():
		var l := t.daten.linien[nr]
		if l in ohne_platz or l.verbinder.is_empty() or not Linien.lebt(t.daten, l):
			continue
		var lagen: Array[Dictionary] = [{}, {}]
		for ende in 2:
			var v := _finde_verbinder(l.verbinder[ende]) if l.haengt(ende) else null
			if v == null or not bewegt.has(v.get_instance_id()):
				continue
			# Nur wenn sie vorher wirklich dort hing. Unter demselben Namen kann inzwischen etwas anderes stehen.
			var hing := (bewegt[v.get_instance_id()] as Array).any(func(davor: Transform3D) -> bool: return l.punkte[-ende].distance_to(TerrainVerbinder.lage_von(davor, t).ort) < 0.5)
			var lage := v.lage_auf(t)
			if not hing or not Linien.ist_verrutscht(l, ende, lage):
				continue
			if t.daten.ist_auf_karte(lage.ort):
				lagen[ende] = lage
			else: # Kommt das Objekt zurueck auf die Karte, geht es weiter.
				_bewegt[v.get_instance_id()] = bewegt[v.get_instance_id()]
		if lagen[0] or lagen[1]:
			return { nr = nr, neu = Linien.nachgezogen(l, lagen) }
	return {}

#endregion

#region Linien aendern

func _bearbeitet_linien() -> bool:
	return _leiste.werkzeug == Pinsel.Werkzeug.LINIE and is_instance_valid(_terrain) and _terrain.is_inside_tree() and _terrain.daten != null


## Sucht nach jeder Aenderung zusammen, welche Linien es noch gibt.
func _lies_linien() -> void:
	if not _bearbeitet_linien():
		if _linien:
			_linien.clear()
			update_overlays()
		return
	set_process(true)
	_linien.clear()
	# Dabei koennen Nummern wegfallen, markiert bleibt trotzdem dieselbe Linie.
	var markiert := _terrain.daten.linien[_linie_nr] if _linie_nr >= 0 and _linie_nr < _terrain.daten.linien.size() else null
	Linien.ordne_reihen(_terrain.daten, _terrain.laenge_von)
	_linie_nr = _terrain.daten.linien.find(markiert) if markiert else -1
	for i in _terrain.daten.linien.size():
		if Linien.lebt(_terrain.daten, _terrain.daten.linien[i]):
			_linien.append(i)
	if not _linien.has(_linie_nr):
		_linie_nr = -1
	if _linie_nr < 0 or _punkt >= _terrain.daten.linien[_linie_nr].punkte.size():
		_punkt = -1
	_zeige_linie_in_leiste()
	update_overlays()


func _zeige_linie_in_leiste() -> void:
	_leiste.linie = _terrain.daten.linien[_linie_nr] if _linie_nr >= 0 else null
	_leiste.linien_zahl = _linien.size()
	_leiste.linien_punkt = _punkt
	_leiste.linien_am_punkt = Linien.an_knoten(_terrain.daten, _terrain.daten.linien[_linie_nr].knoten_von(_punkt)).size() if _linie_nr >= 0 else 0
	if not _regelt: # Sonst risse der Regler unter der Maus ab.
		_leiste.zeige_spaeter()


func _bearbeite_linien(kamera: Camera3D, event: InputEvent) -> int:
	var taste := event as InputEventKey
	if taste and _nimm_entf(taste):
		return AFTER_GUI_INPUT_STOP
	if taste and taste.pressed and _leiste.verbindet and taste.keycode == KEY_ESCAPE:
		_leiste.verbindet = false
		_leiste.zeige_spaeter()
		update_overlays()
		return AFTER_GUI_INPUT_STOP
	if taste and taste.pressed and _linie_nr >= 0 and taste.keycode == KEY_ESCAPE:
		_waehle_linie(-1, -1)
		return AFTER_GUI_INPUT_STOP
	var maus := event as InputEventMouse
	if maus == null:
		return AFTER_GUI_INPUT_PASS
	var klick := event as InputEventMouseButton
	if klick and klick.button_index == MOUSE_BUTTON_LEFT:
		if klick.pressed and _leiste.verbindet and _linie_nr >= 0:
			_verbinde_mit(_linie_bei(kamera, klick.position)[0])
		elif klick.pressed:
			_greife(kamera, klick.position)
		else:
			_lege_ab()
		return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion:
		if _griff:
			_ziehe_punkt(kamera, maus.position, maus.ctrl_pressed)
			return AFTER_GUI_INPUT_STOP
		var achse := _achse_bei(kamera, maus.position)
		var unter: int = _linie_bei(kamera, maus.position)[0] if achse < 0 else -1
		if unter != _linie_unter_maus or achse != _achse_unter_maus:
			_linie_unter_maus = unter
			_achse_unter_maus = achse
			update_overlays()
	return AFTER_GUI_INPUT_PASS


## Nach einem Klick in die Leiste geht Entf nicht an die 3D-Ansicht. Auch dann gehoert es der Linie.
func _shortcut_input(event: InputEvent) -> void:
	var taste := event as InputEventKey
	if taste == null or not _bearbeitet_linien() or not _leiste.is_visible_in_tree():
		return
	var fokus := get_viewport().gui_get_focus_owner()
	if fokus == null or fokus == _leiste or _leiste.is_ancestor_of(fokus):
		_nimm_entf(taste)


## Entf loescht den markierten Punkt oder die Linie. Danach gilt die Taste als verbraucht: Sonst faende sie der Szenenbaum
## und fragte, ob das ganze Terrain weg soll. Darum auch, wenn nichts markiert ist oder die Taste gehalten wird.
func _nimm_entf(taste: InputEventKey) -> bool:
	if not taste.pressed or not taste.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		return false
	get_viewport().set_input_as_handled()
	if taste.echo:
		return true
	if _linie_nr < 0:
		_leiste._melde("Klicke erst eine Linie an, dann löscht Entf sie. Das ganze Terrain löschst du im Szenenbaum.")
		return true
	var punkte := _terrain.daten.linien[_linie_nr].punkte.duplicate()
	var hub := _hub_je_punkt()
	if _punkt >= 0 and punkte.size() > 2:
		punkte.remove_at(_punkt)
		hub.remove_at(_punkt)
		_punkt = -1
		_griff = {}
		_entwurf.clear()
		_setze_linie(Linien.geaendert(_terrain.daten.linien[_linie_nr], punkte, {}, hub))
	elif _punkt < 0:
		_griff = {}
		_entwurf.clear()
		_setze_linie(null)
	else:
		_leiste._melde("Zwei Punkte braucht eine Linie. Zum Löschen der ganzen Linie erst Esc, dann neu anklicken und Entf.")
	return true


func _greife(kamera: Camera3D, maus: Vector2) -> void:
	_griff = {}
	if _linie_nr >= 0:
		var punkte := _terrain.daten.linien[_linie_nr].punkte
		var naechste := 13.0 * EditorInterface.get_editor_scale()
		var gewaehlt := -1
		for i in punkte.size():
			var ort := _auf_schirm(kamera, punkte[i])
			if ort.distance_to(maus) < naechste:
				naechste = ort.distance_to(maus)
				gewaehlt = i
		var achse := _achse_bei(kamera, maus)
		if achse >= 0 and (gewaehlt < 0 or gewaehlt == _punkt):
			var ort := _punkt_im_raum(_punkt)
			var beginn := Achsen.weg(kamera, _terrain.global_transform, ort, achse, maus)
			if not is_nan(beginn):
				_griff = { maus = maus, neu = -1, achse = achse, ort = ort, beginn = beginn, weg = 0.0 }
				update_overlays()
				return
		if gewaehlt >= 0:
			_punkt = gewaehlt
			_griff = { maus = maus, versatz = punkte[gewaehlt] - _boden_unter(kamera, maus), neu = -1 }
			if _leiste.linien_punkt != _punkt:
				_zeige_linie_in_leiste()
			update_overlays()
			return
	var treffer := _linie_bei(kamera, maus)
	if treffer[0] >= 0 and treffer[0] == _linie_nr:
		# Erst wer zieht, bekommt hier einen neuen Punkt.
		_punkt = -1
		_griff = { maus = maus, versatz = (treffer[1] as Vector2) - _boden_unter(kamera, maus), neu = _stelle_fuer(treffer[1]) }
		update_overlays()
	else:
		_waehle_linie(treffer[0], -1)


## Haengt eine andere Linie an die markierte an.
func _verbinde_mit(nr: int) -> void:
	if nr == _linie_nr or nr < 0:
		_leiste._melde("Klicke die Linie an, die dazukommen soll. Esc bricht ab.")
		return
	var linien := _terrain.daten.linien
	if not Linien.passen_zusammen(linien[nr], linien[_linie_nr]):
		_leiste._melde("Verbinden lassen sich nur zwei Linien derselben Art, zum Beispiel zwei Flüsse oder zwei Mauern.")
		return
	_leiste.verbindet = false
	_punkt = -1
	_uebernimm_linie(Linien.verbinde(_terrain.daten, _linie_nr, nr), "Terrain: Linien verbinden")


func _waehle_linie(nr: int, punkt: int) -> void:
	_leiste.verbindet = false
	_linie_nr = nr
	_punkt = punkt
	_griff = {}
	_entwurf.clear()
	_zeige_linie_in_leiste()
	update_overlays()


func _ziehe_punkt(kamera: Camera3D, maus: Vector2, rasten := false) -> void:
	if _entwurf.is_empty():
		if maus.distance_to(_griff.maus) < 5.0:
			return # Nur ein Klick, kein Ziehen.
		_entwurf = _terrain.daten.linien[_linie_nr].punkte.duplicate()
		_entwurf_hub = _hub_je_punkt()
		if _griff.neu >= 0:
			_punkt = _griff.neu
			# Er setzt auf halber Hoehe zwischen seinen Nachbarn an.
			_entwurf_hub.insert(_punkt, (_entwurf_hub[_punkt - 1] + _entwurf_hub[_punkt]) * 0.5)
			_entwurf.insert(_punkt, Vector2.ZERO)
	if _griff.has("achse"):
		_ziehe_an_achse(kamera, maus, rasten)
		return
	var ort := _boden_unter(kamera, maus)
	if ort != Vector2.INF:
		var halb := _terrain.daten.groesse * 0.5
		_entwurf[_punkt] = (ort + _griff.versatz).clamp(Vector2(-halb, -halb), Vector2(halb, halb))
		_raste_entwurf_ein()
	update_overlays()


func _ziehe_an_achse(kamera: Camera3D, maus: Vector2, rasten: bool) -> void:
	var weg := Achsen.weg(kamera, _terrain.global_transform, _griff.ort, _griff.achse, maus)
	if is_nan(weg):
		return
	weg -= _griff.beginn
	if rasten:
		weg = snappedf(weg, RASTE)
	var l := _terrain.daten.linien[_linie_nr]
	var halb := _terrain.daten.groesse * 0.5
	var neu := l.punkte[_punkt]
	match _griff.achse:
		0:
			neu.x = clampf(neu.x + weg, -halb, halb)
			weg = neu.x - l.punkte[_punkt].x
		1:
			_entwurf_hub[_punkt] = clampf(l.hub_von(_punkt) + weg, -HUB_MAX, HUB_MAX)
			weg = _entwurf_hub[_punkt] - l.hub_von(_punkt)
		2:
			neu.y = clampf(neu.y + weg, -halb, halb)
			weg = neu.y - l.punkte[_punkt].y
	_entwurf[_punkt] = neu
	_griff.weg = weg
	update_overlays()


func _lege_ab() -> void:
	var hoeher: bool = _griff.get("achse", -1) == 1
	_griff = {}
	if _entwurf.is_empty():
		return
	var punkte := _entwurf.duplicate()
	var hub := _entwurf_hub.duplicate()
	_entwurf.clear()
	var neu := Linien.geaendert(_terrain.daten.linien[_linie_nr], punkte, {}, hub)
	_verknuepfe_enden(neu)
	var dazu := Linien.haenge_an(_terrain.daten, _linie_nr, neu, _punkt, _kreuzungen[0]) if _kreuzungen[0] and _punkt >= 0 else {}
	_raste(null, null)
	_setze_linie(neu, dazu)
	if hoeher and _punkt >= 0 and absf(_terrain.daten.linien[_linie_nr].hub_von(_punkt) - hub[_punkt]) > 0.05:
		_leiste._melde("In einem See oder anderen Fluss gibt dessen Wasser die Höhe vor. Daneben lässt sich der Punkt frei bewegen.")


## Hub aller Punkte der markierten Linie, auch wenn noch keiner verschoben wurde.
func _hub_je_punkt() -> PackedFloat32Array:
	var l := _terrain.daten.linien[_linie_nr]
	var aus := PackedFloat32Array()
	for i in l.punkte.size():
		aus.append(l.hub_von(i))
	return aus


## So liegt ein Punkt der markierten Linie gerade, waehrend des Ziehens samt der neuen Hoehe.
func _punkt_im_raum(i: int) -> Vector3:
	var ort := _entwurf[i] if _entwurf else _terrain.daten.linien[_linie_nr].punkte[i]
	return Vector3(ort.x, _oberflaeche(ort) + (_entwurf_hub[i] - _terrain.daten.linien[_linie_nr].hub_von(i) if _zieht_hoehe() else 0.0), ort.y)


func _zieht_hoehe() -> bool:
	return not _entwurf.is_empty() and _griff.get("achse", -1) == 1


## Achse des markierten Punkts unter der Maus oder -1.
func _achse_bei(kamera: Camera3D, maus: Vector2) -> int:
	if _linie_nr < 0 or _punkt < 0:
		return -1
	var skala := EditorInterface.get_editor_scale()
	var ort := _punkt_im_raum(_punkt)
	if kamera.is_position_behind(_terrain.to_global(ort)):
		return -1
	return Achsen.treffer(kamera.unproject_position(_terrain.to_global(ort)), Achsen.spitzen(kamera, _terrain.global_transform, ort, _terrain.daten.linien[_linie_nr].hat_hoehe(), skala), maus, skala)


func _stelle_linie_ein(einstellungen: Dictionary) -> void:
	if _linie_nr < 0 or not _bearbeitet_linien():
		return
	if einstellungen.has(&"typ"):
		einstellungen[&"abstand"] = _terrain.laenge_von(einstellungen[&"typ"])
	_regelt = not einstellungen.has(&"typ") and not einstellungen.has(&"ecken") # Nur Regler rissen sonst ab.
	_setze_linie(Linien.geaendert(_terrain.daten.linien[_linie_nr], _terrain.daten.linien[_linie_nr].punkte, einstellungen))
	_regelt = false


## Ersetzt die markierte Linie, null loescht sie.
func _setze_linie(neu: TerrainLinie, dazu := {}) -> void:
	if _linie_nr < 0 or not _bearbeitet_linien():
		return
	_uebernimm_linie(Linien.aendere(_terrain.daten, _linie_nr, neu, -1, dazu), "Terrain: Linie ändern" if neu else "Terrain: Linie löschen")


## Zeigt das Ergebnis aus terrain_linien.gd und macht es rueckgaengig machbar.
func _uebernimm_linie(e: Dictionary, name_: String) -> void:
	if e.is_empty():
		_leiste._melde("So lässt sich die Linie nicht zeichnen, sie ist zu kurz oder liegt neben der Karte.")
		_lies_linien()
		return
	_terrain.aktualisiere(e.bereich, e.ebenen)
	# Die Nummer kann sich aendern. Rueckgaengig markiert wieder dieselbe Linie.
	var u := get_undo_redo()
	u.create_action(name_, UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(_terrain, &"wende_an", e.nachher)
	u.add_do_property(self, &"_linie_nr", e.stelle)
	u.add_undo_method(_terrain, &"wende_an", e.vorher)
	u.add_undo_property(self, &"_linie_nr", _linie_nr)
	_haenge_nachbarn_an(u, _ziehe_nachbarn_nach(e.bereich))
	_linie_nr = e.stelle
	u.commit_action(false)
	_lies_linien()


## Ort auf der Karte unter der Maus oder Vector2.INF.
func _boden_unter(kamera: Camera3D, maus: Vector2) -> Vector2:
	var um := _terrain.global_transform.affine_inverse()
	var start := um * kamera.project_ray_origin(maus)
	var richtung := (um.basis * kamera.project_ray_normal(maus)).normalized()
	var treffer := _terrain.daten.strahl(start, richtung)
	if treffer == Vector3.INF:
		return Vector2.INF
	# Ueber Wasser zaehlt die Oberflaeche, sonst springt der Punkt am Ufer zur Seite.
	var spiegel := _terrain.daten.wasser_bei(Vector2(treffer.x, treffer.z))
	if spiegel > treffer.y and richtung.y < -0.01:
		treffer = start + richtung * ((spiegel - start.y) / richtung.y)
	return Vector2(treffer.x, treffer.z)


## Hoehe von Boden oder Wasser, knapp darueber.
func _oberflaeche(ort: Vector2) -> float:
	return maxf(_terrain.daten.hoehe_bei(ort), _terrain.daten.wasser_bei(ort)) + 0.05


func _auf_schirm(kamera: Camera3D, ort: Vector2, hoeher := 0.0) -> Vector2:
	var welt := _terrain.to_global(Vector3(ort.x, _oberflaeche(ort) + hoeher, ort.y))
	return Vector2.INF if kamera.is_position_behind(welt) else kamera.unproject_position(welt)


## Naechste Linie unter der Maus: [Nummer oder -1, Ort auf der Karte]. Die markierte hat Vorrang, sonst die oberste.
func _linie_bei(kamera: Camera3D, maus: Vector2) -> Array:
	var beste := [-1, Vector2.ZERO]
	var naechste := 10.0 * EditorInterface.get_editor_scale()
	for nr in _linien:
		var pfad := Pinsel.verteile(_terrain.daten.linien[nr].verlauf(), 1.0)
		pfad.append(_terrain.daten.linien[nr].punkte[-1])
		var davor := Vector2.INF
		for i in pfad.size():
			var hier := _auf_schirm(kamera, pfad[i])
			if davor != Vector2.INF and hier != Vector2.INF:
				var am := Geometry2D.get_closest_point_to_segment(maus, davor, hier)
				var ab := am.distance_to(maus) - (3.0 if nr == _linie_nr else 0.0)
				if ab <= naechste:
					naechste = ab
					beste = [nr, pfad[i - 1].lerp(pfad[i], davor.distance_to(am) / maxf(davor.distance_to(hier), 0.01))]
			davor = hier
	return beste


## Zwischen welche Punkte ein neuer an diesem Ort gehoert.
func _stelle_fuer(ort: Vector2) -> int:
	var punkte := _terrain.daten.linien[_linie_nr].punkte
	var pfad := _terrain.daten.linien[_linie_nr].verlauf()
	# Entlang des Verlaufs gezaehlt, denn der laeuft in Biegungen neben der geraden Verbindung zweier Punkte.
	var hier := _naechster_im(pfad, ort, 0)
	var ab := 0
	for i in range(1, punkte.size()):
		ab = _naechster_im(pfad, punkte[i], ab)
		if ab >= hier:
			return i
	return punkte.size() - 1


static func _naechster_im(pfad: PackedVector2Array, ort: Vector2, von: int) -> int:
	var bester := von
	for i in range(von, pfad.size()):
		if pfad[i].distance_squared_to(ort) < pfad[bester].distance_squared_to(ort):
			bester = i
	return bester


func _forward_3d_draw_over_viewport(flaeche: Control) -> void:
	if not _bearbeitet_linien():
		_male_hoehenangabe(flaeche)
		_male_kreuzungen(flaeche)
		return
	var kamera := _kamera_von(flaeche)
	if kamera == null:
		return
	var skala := EditorInterface.get_editor_scale()
	for nr in _linien:
		var l := _terrain.daten.linien[nr]
		var farbe: Color = LINIEN_FARBEN[l.art]
		if nr != _linie_nr:
			_male_verlauf(flaeche, kamera, l.verlauf(), Color(farbe, 1.0 if nr == _linie_unter_maus else 0.65), (4.0 if nr == _linie_unter_maus else 2.0) * skala)
	if _linie_nr < 0:
		return
	if _leiste.verbindet and _linien.has(_linie_unter_maus) and _linie_unter_maus != _linie_nr and Linien.passen_zusammen(_terrain.daten.linien[_linie_unter_maus], _terrain.daten.linien[_linie_nr]):
		# Vorab zeigen, was daraus wird.
		_male_verlauf(flaeche, kamera, Linien.verbunden(_terrain.daten.linien[_linie_nr], _terrain.daten.linien[_linie_unter_maus]).verlauf(), Color(0.55, 1.0, 0.5), 6.0 * skala)
	var l := _terrain.daten.linien[_linie_nr]
	var punkte := _entwurf if _entwurf else l.punkte
	var pfad := l.verlauf_durch(_entwurf) if _entwurf and _entwurf != l.punkte else l.verlauf()
	if _entwurf and (_rasten[0] or _rasten[1]):
		var geplant := Linien.geaendert(l, _entwurf, {})
		_verknuepfe_enden(geplant)
		pfad = geplant.verlauf()
	if _entwurf and l.knoten: # Was an einer Kreuzung mitgeht.
		var geplant := Linien.geaendert(l, _entwurf, {}, _entwurf_hub)
		var mit := Linien.mitgezogen(_terrain.daten, _terrain.daten.linien, _linie_nr, geplant)
		for nr: int in mit:
			if nr != _linie_nr:
				_male_verlauf(flaeche, kamera, mit[nr].verlauf(), Color(1, 1, 1, 0.6), 2.5 * skala)
	for seite: float in [-1.0, 1.0]:
		_male_verlauf(flaeche, kamera, Pinsel._versetze(pfad, l.radius() * seite), Color(LINIEN_FARBEN[l.art], 0.6), 1.5 * skala)
	if _zieht_hoehe():
		_male_verlauf(flaeche, kamera, pfad, Color(1, 1, 1, 0.35), 2.0 * skala)
		_male_gehoben(flaeche, kamera, pfad, l, skala)
	else:
		_male_verlauf(flaeche, kamera, pfad, Color.WHITE, 3.5 * skala)
	if _punkt >= 0:
		_male_achsen(flaeche, kamera, l, skala)
	for i in punkte.size():
		var ort := _auf_schirm(kamera, punkte[i], _punkt_im_raum(i).y - _oberflaeche(punkte[i]))
		if ort != Vector2.INF:
			flaeche.draw_circle(ort, 8.0 * skala, Color(0.1, 0.1, 0.1, 0.8))
			flaeche.draw_circle(ort, 6.0 * skala, Color(1.0, 0.82, 0.3) if i == _punkt else LINIEN_FARBEN[l.art])
			if punkte.size() == l.punkte.size() and l.knoten_von(i):
				flaeche.draw_arc(ort, 9.5 * skala, 0.0, TAU, 24, KREUZUNG, 2.0 * skala, true)
	_male_kreuzungen(flaeche)


## Gruener Kreis, wo die gezogene Linie an einer anderen einrastet.
func _male_kreuzungen(flaeche: Control) -> void:
	var kamera := _kamera_von(flaeche)
	if kamera == null or not is_instance_valid(_terrain) or _terrain.daten == null:
		return
	var skala := EditorInterface.get_editor_scale()
	for k in _kreuzungen:
		var ort := _auf_schirm(kamera, k.ort) if k else Vector2.INF
		if ort != Vector2.INF:
			flaeche.draw_circle(ort, 9.0 * skala, Color(0.1, 0.1, 0.1, 0.7))
			flaeche.draw_circle(ort, 6.5 * skala, KREUZUNG)


## Wohin die Linie kommt, wenn man einen Punkt gerade hebt oder senkt.
func _male_gehoben(flaeche: Control, kamera: Camera3D, pfad: PackedVector2Array, l: TerrainLinie, skala: float) -> void:
	var fein := Pinsel._mit_ende(Pinsel.verteile(pfad, 0.75), pfad[-1])
	var hoeher := TerrainLinie.hub_entlang(fein, _entwurf, _entwurf_hub)
	var bisher := TerrainLinie.hub_entlang(fein, _entwurf, l.hub)
	var davor := Vector2.INF
	for i in fein.size():
		var hier := _auf_schirm(kamera, fein[i], (hoeher[i] if hoeher else 0.0) - (bisher[i] if bisher else 0.0))
		if davor != Vector2.INF and hier != Vector2.INF:
			flaeche.draw_line(davor, hier, Color.WHITE, 3.5 * skala, true)
		davor = hier


func _male_achsen(flaeche: Control, kamera: Camera3D, l: TerrainLinie, skala: float) -> void:
	var ort := _punkt_im_raum(_punkt)
	var welt := _terrain.to_global(ort)
	if kamera.is_position_behind(welt):
		return
	var mitte := kamera.unproject_position(welt)
	var aktiv: int = _griff.get("achse", _achse_unter_maus if _griff.is_empty() else -1)
	Achsen.zeichne(flaeche, mitte, Achsen.spitzen(kamera, _terrain.global_transform, ort, l.hat_hoehe(), skala), aktiv, skala)
	if not _entwurf or not _griff.has("achse"):
		return
	var wert: float = [ort.x, ort.y - 0.05, ort.z][_griff.achse]
	var text := "%s %.2f m  (%+.2f)" % [Achsen.NAMEN[_griff.achse], wert, _griff.weg]
	var schrift := flaeche.get_theme_default_font()
	# Unter den Achsen, damit kein Pfeil durch die Zahl geht.
	var platz := mitte + Vector2(-schrift.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * skala)).x * 0.5, (Achsen.LAENGE + 35.0) * skala)
	flaeche.draw_string_outline(schrift, platz, text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * skala), int(5 * skala), Color(0, 0, 0, 0.75))
	flaeche.draw_string(schrift, platz, text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * skala), Color.WHITE)


func _male_verlauf(flaeche: Control, kamera: Camera3D, pfad: PackedVector2Array, farbe: Color, breite: float) -> void:
	var stueck := PackedVector2Array()
	for p in Pinsel.verteile(pfad, 0.75) + PackedVector2Array([pfad[-1]]):
		var ort := _auf_schirm(kamera, p)
		if ort == Vector2.INF:
			if stueck.size() > 1:
				flaeche.draw_polyline(stueck, farbe, breite, true)
			stueck.clear()
		else:
			stueck.append(ort)
	if stueck.size() > 1:
		flaeche.draw_polyline(stueck, farbe, breite, true)

#endregion

#region Abhaenge

## Sucht die Abhaenge neu, sobald sich der Boden geaendert hat. Der gewaehlte bleibt gewaehlt, solange es ihn gibt.
func _lies_haenge() -> void:
	if _leiste.werkzeug != Pinsel.Werkzeug.HANGTEXTUR or not is_instance_valid(_terrain) or _terrain.daten == null:
		return
	var d := _terrain.daten
	var winkel := _terrain.aussehen.fels_ab_winkel if _terrain.aussehen else 45.0
	var stand := [d.get_instance_id(), winkel, hash(d.hoehen), hash(d.boden_a), hash(d.hang_art)]
	if _leiste.haenge == null or stand != _haenge_stand:
		var war := _leiste.haenge.liste[_leiste.hang_nr].stelle as Vector2 if _leiste.haenge and _leiste.hang_nr >= 0 else Vector2.INF
		_leiste.haenge = Haenge.new(d, winkel)
		_haenge_stand = stand
		_leiste.hang_nr = _leiste.haenge.bei(war) if war != Vector2.INF else -1
	_zeige_zonen()
	_leiste.zeige_spaeter()


func _waehle_hang(nr: int) -> void:
	_leiste.hang_nr = nr
	_zeige_zonen()
	_leiste.zeige_spaeter()


func _waehle_hang_mit_maus(klick: InputEventMouseButton) -> int:
	_zeige_pinsel()
	if klick == null or klick.button_index != MOUSE_BUTTON_LEFT or _ort == Vector2.INF or _leiste.haenge == null:
		return AFTER_GUI_INPUT_PASS
	if klick.pressed:
		_waehle_hang(_leiste.haenge.bei(_ort))
	return AFTER_GUI_INPUT_STOP


func _setze_hangtextur(art: int) -> void:
	if not is_instance_valid(_terrain) or _leiste.haenge == null:
		return
	var e := _leiste.haenge.setze(_terrain.daten, _leiste.hang_nr, art)
	if e.is_empty():
		return
	_haenge_stand[-1] = hash(_terrain.daten.hang_art) # Die Abhaenge selbst sind noch dieselben.
	_terrain.aktualisiere(e.bereich, e.ebenen)
	_merke_aktion("Terrain: Hangtextur", e.vorher, e.nachher, _ziehe_nachbarn_nach(e.bereich))
	_leiste.zeige_spaeter()

#endregion

#region Bauplatz

## Alles Markierte, was ein Gebaeude sein kann: sichtbare 3D-Szenen, die nicht selbst ein Terrain enthalten.
func _markierte_gebaeude() -> Array[Node3D]:
	var aus: Array[Node3D] = []
	for node in EditorInterface.get_selection().get_top_selected_nodes():
		var g := node as Node3D
		if g and not g is TerrainWelt and not g is Camera3D and not g is Light3D and _karten_in(g).is_empty():
			aus.append(g)
	return aus


func _zeige_bauplatz() -> void:
	var szene := EditorInterface.get_edited_scene_root()
	_bauplatz.visible = szene != null and not _markierte_gebaeude().is_empty() and not _karten_in(szene).is_empty()


func _passe_boden_an() -> void:
	var gebaeude := _markierte_gebaeude()
	var fertig := []
	var hinweise := PackedStringArray()
	for t in _karten_in(EditorInterface.get_edited_scene_root()):
		var e := Bauplatz.passe_an(t, gebaeude)
		if e.hinweis and not hinweise.has(e.hinweis):
			hinweise.append(e.hinweis)
		if e.zahl:
			fertig.append([t, e])
	for hinweis in hinweise:
		_leiste._melde(hinweis)
	if fertig.is_empty():
		if hinweise.is_empty():
			_leiste._melde("Das Markierte steht auf keinem Terrain oder hat kein sichtbares Modell.")
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Boden anpassen", UndoRedo.MERGE_DISABLE, fertig[0][0])
	for paar: Array in fertig:
		(paar[0] as TerrainWelt).aktualisiere(paar[1].bereich, paar[1].ebenen)
		u.add_do_method(paar[0], &"wende_an", paar[1].nachher)
		u.add_undo_method(paar[0], &"wende_an", paar[1].vorher)
	u.commit_action(false)

#endregion

#region Karte

#region Tablet

func _baue_tablet() -> void:
	_tablet = Tablet.new()
	_tablet.uebernimm = _uebernimm_vom_tablet
	_tablet.frage = _frage_wegen_tablet
	_tablet.eigene_formen = func() -> Dictionary: return _leiste.eigene_formen()
	_tablet.ist_offen = _ist_offen
	add_child(_tablet)
	_tablet_dialog = TabletDialog.new(_tablet)
	EditorInterface.get_base_control().add_child(_tablet_dialog)
	_tablet_knopf = Button.new()
	_tablet_knopf.icon = _leiste._symbol("tablet")
	_tablet_knopf.add_theme_constant_override(&"icon_max_width", int(16 * EditorInterface.get_editor_scale()))
	_tablet_knopf.theme_type_variation = &"FlatButton"
	_tablet_knopf.pressed.connect(_starte_tablet)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _tablet_knopf)
	_tablet.zustand_geaendert.connect(_zeige_tablet_knopf)
	_zeige_tablet_knopf()


## Aendern laesst sich nur die Szene, die gerade offen ist. Ein angefangener Strich wird vorher fertig.
func _ist_offen(t: TerrainWelt) -> bool:
	if _malt:
		_beende_strich()
	var szene := EditorInterface.get_edited_scene_root()
	return szene != null and t.is_inside_tree() and (szene == t or szene.is_ancestor_of(t))


## Laeuft der Server, bleibt der Knopf immer sichtbar, sonst nur bei markiertem Terrain.
func _zeige_tablet_knopf() -> void:
	var an := _tablet.server.laeuft()
	_tablet_knopf.visible = an or _leiste.visible
	_tablet_knopf.text = "Tablet: an" if an else "Auf dem Tablet bearbeiten"
	_tablet_knopf.tooltip_text = "Der Server für das Tablet läuft. Klicke, um den QR-Code zu sehen, die markierte Karte freizugeben oder den Server zu beenden." if an \
			else "Startet auf diesem Computer einen kleinen Server und zeigt einen QR-Code. Damit öffnet sich diese Karte im Browser des Tablets, zusammen mit bis zu drei Nachbarkarten.\nDie Änderungen kommen von dort zurück und lassen sich mit Strg + Z rückgängig machen."


func _starte_tablet() -> void:
	var t := _terrain if is_instance_valid(_terrain) and _terrain.daten else _tablet.geteilt()
	if t and (not _tablet.server.laeuft() or t != _tablet.geteilt()):
		if Tablet.kennung(t).begins_with("|"):
			_leiste._melde("Speichere die Szene zuerst, damit die Karte vom Tablet wieder hierher findet.", true)
			return
		_tablet_knopf.disabled = true
		var seite: Dictionary = await _leiste.lade_webseite()
		_tablet_knopf.disabled = false
		if not is_instance_valid(t):
			return
		var fehler: String = seite.fehler if seite.fehler else _tablet.teile(t, seite.pfad, _tablet_schluessel())
		if fehler:
			_leiste._melde(fehler, true)
			return
	if _tablet.server.laeuft():
		_tablet_dialog.oeffne()
	else:
		_leiste._melde("Markiere zuerst die TerrainWelt, die auf das Tablet soll.")


## Bleibt je Projekt gleich, damit eine offene Seite auch nach einem Neustart von Godot noch senden kann.
func _tablet_schluessel() -> String:
	const DATEI := "res://.godot/terrain_editor_tablet.txt" # .godot gehoert nur zu diesem Rechner und landet nicht im Git.
	var da := FileAccess.get_file_as_string(DATEI) if FileAccess.file_exists(DATEI) else ""
	if da.length() != 18 or not da.is_valid_hex_number():
		da = Tablet.Server.neuer_schluessel()
		var datei := FileAccess.open(DATEI, FileAccess.WRITE)
		if datei:
			datei.store_string(da)
	return da


## Mehrere Karten und verschobene Objekte zugleich sind ein einziger Schritt.
func _uebernimm_vom_tablet(liste: Array[Dictionary], objekte: Array[Dictionary]) -> void:
	var u := get_undo_redo()
	u.create_action("Terrain: Änderungen vom Tablet", UndoRedo.MERGE_DISABLE, liste[0].terrain if liste else objekte[0].knoten)
	_haenge_nachbarn_an(u, liste)
	for o in objekte:
		u.add_do_property(o.knoten, &"transform", o.nachher)
		u.add_undo_property(o.knoten, &"transform", o.vorher)
	if liste.any(func(e: Dictionary) -> bool: return e.terrain == _terrain):
		u.add_do_method(_leiste, &"zeige_terrain", _terrain)
		u.add_undo_method(_leiste, &"zeige_terrain", _terrain)
	u.commit_action()


func _frage_wegen_tablet(text: String, danach: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.title = "Änderungen vom Tablet"
	d.dialog_text = text
	d.dialog_autowrap = true
	d.get_label().custom_minimum_size.x = 420 * EditorInterface.get_editor_scale()
	d.ok_button_text = "Übernehmen"
	d.cancel_button_text = "Ablehnen"
	d.confirmed.connect(func() -> void:
		danach.call(true)
		d.queue_free())
	d.canceled.connect(func() -> void:
		danach.call(false)
		d.queue_free())
	_tablet_dialog.hide() # Zwei Fenster dieser Art vertragen sich nicht.
	EditorInterface.popup_dialog_centered(d)

#endregion


func _aendere_kartengroesse(meter: int) -> void:
	if not is_instance_valid(_terrain) or meter == _terrain.daten.groesse:
		return
	var vorher := _terrain.daten.gesamt()
	var nachher := _terrain.daten.in_groesse(meter)
	var u := get_undo_redo()
	u.create_action("Terrain: Kartengröße", UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(_terrain, &"wende_an", nachher)
	u.add_undo_method(_terrain, &"wende_an", vorher)
	u.add_do_method(_leiste, &"zeige_terrain", _terrain)
	u.add_undo_method(_leiste, &"zeige_terrain", _terrain)
	u.commit_action()


func _aendere_raster(meter: int) -> void:
	if not is_instance_valid(_terrain) or meter == _terrain.raster_groesse:
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Rastergröße", UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_property(_terrain, &"raster_groesse", meter)
	u.add_undo_property(_terrain, &"raster_groesse", _terrain.raster_groesse)
	u.commit_action()


## Gilt fuer alle Karten der Szene, sonst saehe man an ihren Grenzen einen Wechsel.
func _aendere_boden_shader(fassung: int) -> void:
	if not is_instance_valid(_terrain):
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Boden-Shader", UndoRedo.MERGE_DISABLE, _terrain)
	for karte in _karten_in(EditorInterface.get_edited_scene_root()):
		u.add_do_property(karte, &"boden_shader", fassung)
		u.add_undo_property(karte, &"boden_shader", karte.boden_shader)
	u.commit_action()


func _lege_kopie_an() -> void:
	if not is_instance_valid(_terrain):
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Eigene Kopie", UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_property(_terrain, &"daten", _terrain.eigene_kopie())
	u.add_undo_property(_terrain, &"daten", _terrain.daten)
	u.commit_action()
	_leiste.zeige_terrain(_terrain)

#endregion
