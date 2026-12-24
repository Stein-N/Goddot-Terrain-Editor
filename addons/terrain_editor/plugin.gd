@tool
extends EditorPlugin
## Verbindet Maus, Werkzeugleiste und Rueckgaengig mit dem ausgewaehlten TerrainWelt.

const Pinsel := preload("terrain_pinsel.gd")
const Leiste := preload("leiste.gd")
const OHNE_PINSEL := [Pinsel.Werkzeug.AUSWAHL, Pinsel.Werkzeug.ANSCHLUSS]
const FARBE := Color(1.0, 0.95, 0.4)
const FARBE_WEG := Color(1.0, 0.4, 0.35)

var _leiste: Leiste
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


func _enter_tree() -> void:
	_leiste = Leiste.new()
	_leiste.visible = false
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _leiste)
	_leiste.werkzeug_gewechselt.connect(_werkzeug_gewechselt)
	_leiste.einstellung_geaendert.connect(_zeige_pinsel)
	_leiste.groesse_gewuenscht.connect(_aendere_kartengroesse)
	_leiste.kopie_gewuenscht.connect(_lege_kopie_an)
	_leiste.boden_gewuenscht.connect(_aendere_boden)
	_leiste.eigener_boden_gewuenscht.connect(_setze_eigenen_boden)
	_leiste.modelle_gewuenscht.connect(_tausche_modelle)
	_leiste.zone_gewuenscht.connect(_aendere_eigenes)
	_leiste.foliage_gewuenscht.connect(_aendere_eigenes)
	_leiste.aufkleber_gewuenscht.connect(_aendere_eigenes)
	_leiste.anschluss_gewuenscht.connect(_schliesse_an)
	_leiste.neue_karte_gewuenscht.connect(_lege_nachbar_an)
	set_process(false)


func _exit_tree() -> void:
	_lass_los()
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _leiste)
	_leiste.queue_free()


func _handles(object: Object) -> bool:
	return object is TerrainWelt


func _edit(object: Object) -> void:
	if object == _terrain:
		return
	_lass_los()
	_terrain = object as TerrainWelt
	if _terrain and _terrain.is_node_ready():
		_leiste.zeige_terrain(_terrain)
		_terrain.zeige_zonen(_leiste.werkzeug == Pinsel.Werkzeug.ZONE)


func _make_visible(sichtbar: bool) -> void:
	_leiste.visible = sichtbar
	if sichtbar and is_instance_valid(_terrain):
		_terrain.zeige_zonen(_leiste.werkzeug == Pinsel.Werkzeug.ZONE)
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
	_zeige_pinsel()
	_entferne_vorschau()
	_terrain.zeige_zonen(false)


func _werkzeug_gewechselt() -> void:
	if _malt:
		_beende_strich()
	_zeige_pinsel()
	if is_instance_valid(_terrain):
		_terrain.zeige_zonen(_leiste.werkzeug == Pinsel.Werkzeug.ZONE)


#region Eingabe

func _forward_3d_gui_input(kamera: Camera3D, event: InputEvent) -> int:
	if not is_instance_valid(_terrain) or not _terrain.is_inside_tree() or _leiste.werkzeug in OHNE_PINSEL:
		return AFTER_GUI_INPUT_PASS
	var maus := event as InputEventMouse
	if maus == null:
		return AFTER_GUI_INPUT_PASS
	var klick := event as InputEventMouseButton
	if klick and klick.pressed and klick.ctrl_pressed and klick.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_leiste.aendere_groesse(1 if klick.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		return AFTER_GUI_INPUT_STOP
	if _leiste.werkzeug == Pinsel.Werkzeug.AUFKLEBER:
		return _klebe_mit_maus(kamera, maus)
	_finde_ort(kamera, maus.position)
	if klick and klick.button_index == MOUSE_BUTTON_LEFT:
		if klick.pressed and _ort != Vector2.INF and not _malt:
			_beginne_strich(klick.shift_pressed)
		elif not klick.pressed and _malt:
			_fuehre_strich(maus)
			_beende_strich()
		elif _ort == Vector2.INF:
			return AFTER_GUI_INPUT_PASS # Neben die Karte geklickt: normale Auswahl.
		return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion:
		if _malt:
			_fuehre_strich(maus)
		_zeige_pinsel(maus.shift_pressed)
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


func _beginne_strich(umkehren: bool) -> void:
	if _leiste.werkzeug == Pinsel.Werkzeug.ZONE and _leiste.zone == null and not umkehren:
		_leiste._melde("Lege links erst eine Spawn-Zone an.")
		return
	_leiste.stelle_ein(_pinsel, _terrain)
	_pinsel.umkehren = umkehren
	_pinsel.beginne(_terrain.daten, _ort)
	_offen_bereich = Rect2i()
	_offen_ebenen = 0
	_naechste_vorschau = 0
	_malt = true
	_zuletzt = _ort
	_pfad = PackedVector2Array([_ort])
	_gerade = false
	if Pinsel.ist_linie(_pinsel.werkzeug):
		_zeige_band()
	else:
		_tupfe(PackedVector2Array([_ort]), 0.033)
		set_process(true)


func _fuehre_strich(maus: InputEventMouse) -> void:
	if not Pinsel.ist_linie(_pinsel.werkzeug):
		return
	_gerade = maus.ctrl_pressed or _pinsel.werkzeug == Pinsel.Werkzeug.RAMPE
	if _pfad[-1].distance_to(_ort) > 0.2:
		_pfad.append(_ort)
	if maus.ctrl_pressed and maus.shift_pressed:
		var ab := _ort - _pfad[0]
		_ort = _pfad[0] + Vector2.from_angle(snappedf(ab.angle(), PI / 4.0)) * ab.length()
	_zeige_band()


func _linie() -> PackedVector2Array:
	if _gerade:
		return PackedVector2Array([_pfad[0], _ort])
	return Pinsel.glaette_pfad(_pfad)


func _process(delta: float) -> void:
	if not _malt or not is_instance_valid(_terrain):
		set_process(false)
		return
	var orte := PackedVector2Array()
	var weg := _ort - _zuletzt
	var schritte := ceili(weg.length() / maxf(_pinsel.radius * 0.35, 0.25))
	for i in schritte:
		orte.append(_zuletzt + weg * (i + 1.0) / schritte)
	if orte.is_empty():
		if not Pinsel.wirkt_dauernd(_pinsel.werkzeug):
			if _offen_ebenen:
				_tupfe(orte, 0.0) # Zurueckgestellte Vorschau nachholen.
			return
		orte.append(_ort)
	_zuletzt = _ort
	_tupfe(orte, minf(delta, 0.1))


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
	elif Pinsel.ist_linie(_pinsel.werkzeug):
		_pinsel.linie(_linie())
	elif _zuletzt != _ort:
		_pinsel.tupfe(_ort, 0.016)
	_malt = false
	_entferne_band()
	var strich := _pinsel.beende()
	if strich.is_empty():
		return
	_terrain.aktualisiere(_pinsel.bereich, _pinsel.ebenen)
	_merke_aktion("Terrain: " + Leiste.INFO[_pinsel.werkzeug][0], strich.vorher, strich.nachher)


func _merke_aktion(name_: String, vorher: Dictionary, nachher: Dictionary) -> void:
	var u := get_undo_redo()
	u.create_action(name_, UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(_terrain, &"wende_an", nachher)
	u.add_undo_method(_terrain, &"wende_an", vorher)
	u.commit_action(false)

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

func _zeige_pinsel(umkehren := false) -> void:
	if not is_instance_valid(_terrain) or _terrain.daten == null:
		return
	var w := _leiste.werkzeug
	if w != Pinsel.Werkzeug.AUFKLEBER:
		_entferne_vorschau()
	if _ort == Vector2.INF or w in OHNE_PINSEL or w == Pinsel.Werkzeug.AUFKLEBER:
		_terrain.zeige_pinsel(Vector2.ZERO, 0.0, false, FARBE)
		return
	var weg := umkehren or w == Pinsel.Werkzeug.RADIERER
	if w == Pinsel.Werkzeug.ZONE and _leiste.zone and not weg:
		_terrain.zeige_pinsel(_ort, _leiste.radius(), _leiste.eckig, _leiste.zone.farbe)
		return
	_terrain.zeige_pinsel(_ort, _leiste.radius(), _leiste.eckig and _leiste.hat_ecken(), FARBE_WEG if weg else FARBE)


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
	elif _pinsel.werkzeug == Pinsel.Werkzeug.KANTE:
		halb = 0.15
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in pfad.size():
		var richtung := (pfad[mini(i + 1, pfad.size() - 1)] - pfad[maxi(i - 1, 0)]).normalized()
		for seite: float in [-1.0, 1.0]:
			var p := pfad[i] + richtung.orthogonal() * halb * seite
			mesh.surface_add_vertex(Vector3(p.x, _terrain.daten.hoehe_bei(p) + 0.05, p.y))
	mesh.surface_end()
	if _pinsel.werkzeug == Pinsel.Werkzeug.KANTE:
		_zeichne_pfeile(mesh, pfad)


## Pfeile in Sprungrichtung, einer je zwei Meter.
func _zeichne_pfeile(mesh: ImmediateMesh, pfad: PackedVector2Array) -> void:
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, pfad.size(), 4):
		var a := pfad[i - 1]
		var b := pfad[i]
		var laengs := (b - a).normalized()
		var vorn := TerrainDaten.sprungrichtung(a, b) * (-1.0 if _pinsel.umkehren else 1.0)
		for p: Vector2 in [a - laengs * 0.45 + vorn * 0.4, a + laengs * 0.45 + vorn * 0.4, a + vorn * 1.4]:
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
	var regler := was in [&"hoechstens", &"nachschub", &"dichte", &"bild_hoehe", &"wind", &"deckkraft"]
	var u := get_undo_redo()
	u.create_action("Terrain: %s anpassen (%s)" % [was_.name, was], UndoRedo.MERGE_ENDS if regler else UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(self, &"_setze_eigenes", was_, was, wert)
	u.add_undo_method(self, &"_setze_eigenes", was_, was, was_.get(was))
	if not regler and was != &"farbe":
		_frische_leiste_auf(u)
	u.commit_action()


func _setze_eigenes(was_: Resource, was: StringName, wert: Variant) -> void:
	was_.set(was, wert)
	_leiste.speichere(was_)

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
	var streifen := d.randstreifen(seite, uebergang)
	var vorher := d.lies(streifen, RAND_EBENEN)
	vorher.angeschlossen = d.angeschlossen
	d.schliesse_an(seite, nachbar, uebergang, laengs, hoehe)
	var nachher := d.lies(streifen, RAND_EBENEN)
	nachher.angeschlossen = d.angeschlossen
	_terrain.aktualisiere(streifen, RAND_EBENEN)
	_merke_aktion("Terrain: Karte anschließen", vorher, nachher)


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
	for was: StringName in [&"aussehen", &"spieler", &"gras_sichtweite", &"gras_schatten", &"kollision_ebene", &"kollision_maske", &"wasser_sperrt", &"monster_spawnen"]:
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

#region Karte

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
