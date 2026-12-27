extends Node3D
## Terrain-Editor fuer den Browser. Malt mit demselben Pinsel wie das Addon und gibt die Karte als .res-Datei heraus.
##
## Die Bedienleiste ist HTML und steht in huelle.html. Von dort kommen Zeiger und Befehle, denn nur der Browser weiss,
## ob ein Stift, ein Finger oder eine Maus das Bild beruehrt. Der Stift malt, Finger bewegen die Kamera.
## Spawn-Zonen, Gebiete und Bauplaetze fehlen hier: Sie brauchen Szenen und Dateien aus dem Godot-Projekt.

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Pinselform := preload("res://addons/terrain_editor/terrain_pinselform.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const Katalog := preload("web_katalog.gd")
const Aufkleberbild := preload("web_aufkleber.gd")
const Vorwaermen := preload("web_vorwaermen.gd")
const Linienbild := preload("web_linien.gd")
const W := Pinsel.Werkzeug
const WERKZEUGE := {
	hoeher = W.HOEHER, tiefer = W.TIEFER, glaetten = W.GLAETTEN, ebnen = W.EBNEN, plateau = W.PLATEAU, rampe = W.RAMPE, hang = W.HANG,
	boden = W.BODEN, strasse = W.STRASSE, toenung = W.TOENUNG, aufkleber = W.AUFKLEBER,
	fluss = W.FLUSS, see = W.SEE, meer = W.MEER, ufer = W.UFER,
	reihe = W.REIHE, streuen = W.STREUEN, foliage = W.FOLIAGE, gras = W.GRAS, kante = W.KANTE,
	radierer = W.RADIERER, linie = W.LINIE, anschluss = W.ANSCHLUSS,
}
enum Tut { MALT, ZIEHT_LINIE, STEMPELT, KLEBT, ZIEHT_PUNKT } ## Was der Zeiger tut, der gerade arbeitet.
const FARBE := Color(1.0, 0.95, 0.4)
const FARBE_WEG := Color(1.0, 0.4, 0.35)
const FARBE_GLATT := Color(0.45, 0.8, 1.0)
const SICHERUNG := "user://sicherung.res" ## Liegt im Speicher des Browsers und kommt nach dem Neuladen zurueck.
const UNGESENDET := "user://ungesendet.bin" ## Dasselbe, wenn die Karte aus Godot kommt: der Stand, der dort noch fehlt.
const SCHRITTE := 60 ## So viele Striche lassen sich zuruecknehmen.
const KEIN_REGLER := 0.5 ## Radius fuer Werkzeuge ohne Groesse, wie im Addon.

@onready var _terrain: TerrainWelt = $TerrainWelt
@onready var _kamera: Camera3D = $Kamera

var _web: JavaScriptObject
var _katalog: Katalog
var _bild: Aufkleberbild
var _linien: Linienbild
var _pinsel := Pinsel.new()
var _werkzeug: int = W.HOEHER

## Einstellungen aus der Bedienleiste, siehe E in huelle.html. Der Typ des Startwerts bestimmt, wie gelesen wird.
var _e := {
	groesse = 8.0, staerke = 40.0, glattstaerke = 50.0, eckig = false, umkehren = false, glaetten = false, gerade = false, winkel = false,
	boden = 1, stufe = 2.0, begrenzt = false, form = "", stempelt = true, stempel_hoehe = 6.0, form_drehung = 0.0, form_wuerfelt = false,
	neigung = false, neigung_von = 0.0, neigung_bis = 30.0, hoehe_fest = false, feste_hoehe = 0.0, nimmt_hoehe = false,
	hang = 0, hang_textur = 0, unruhe = 40.0, hang_uebergang = 2.0, strasse_ebnen = true, auch_boden = false,
	tiefe_modus = 0, tiefe = 1.5, tiefe_von = 1.0, tiefe_bis = 3.0, schwankung = 25.0, begehbar = true, stroemung = 1.0, sandufer = true,
	foliage = "0", streuen = "", nur_passend = true, typ = 0, abstand = 3.0, reihen = 1, aufkleber = 0, streuung = 0.0,
	farbe = "#b89e4d", kanten_hoehe = 0.8, seite = 0, uebergang = 10.0,
	finger = false, druck = true, linien = 0.0, rasten = false,
}
var _toenungsform: Image

var _zeiger := {} ## Nummer des Zeigers -> { art, ort, taste, ruht }. "ort" geht von 0 bis 1 ueber das Bild.
var _maler := -1 ## Dieser Zeiger malt gerade.
var _tut := Tut.MALT
var _ort := Vector2.INF
var _zuletzt := Vector2.INF
var _druck := 1.0
var _umgekehrt := false ## Gilt fuer den laufenden Strich.
var _glatt := false
var _start_hoehe := 0.0
var _offen := Rect2i()
var _offen_ebenen := 0
var _naechste_vorschau := 0
var _pfad := PackedVector2Array() ## Verlauf einer Linie, die gerade gezogen wird.
var _gerade := false
var _winkel := false
var _band_neu := false
var _linie_fertig := false ## Losgelassen, gerechnet wird im naechsten Bild. Bis dahin ist die ganze Spur zu sehen.
var _linie_gezeigt := false ## Sie steht schon im Bild, es fehlt nur die Nacharbeit.
var _kleber_offen := {} ## Schritt, dem die Aufkleber erst im naechsten Bild folgen. Auf Mauern dauert das Abtasten.
var _rueckstand := PackedStringArray() ## Nachrichten, die erst danach an der Reihe sind.
var _treffer := {} ## Flaeche unter dem Zeiger beim Bekleben.
var _letzter_treffer := {}
var _form_textur: ImageTexture
var _form_fuer := []

var _zurueck: Array[Dictionary] = []
var _vor: Array[Dictionary] = []

var _ziel := Vector3.ZERO ## Um diesen Punkt dreht sich die Kamera.
var _gier := 0.6
var _neigung := 0.8
var _abstand := 70.0

## Kommt die Karte aus Godot: { name, karte, stand, verzeichnis }, sonst leer.
var _godot := {}
var _ersetzt := false ## Hier wurde eine ganz andere Karte geoeffnet, Godot soll vorher nachfragen.
var _striche := 0 ## Zaehlt Aenderungen, damit nach dem Senden klar ist, ob schon wieder etwas dazukam.
var _gesendet_bei := 0
var _ungesendet := false
var _alte_fassung := PackedByteArray() ## Nicht gesendete Aenderungen, ueber die noch zu entscheiden ist.

var _schaerfe_min := 0.0 ## So grob darf das 3D-Bild werden, 0: nicht mehr anpassen.
var _schaerfe_davor := 0.0 ## Vor der letzten Stufe, 0: keine in der Probe.
var _tempo_davor := 0.0 ## Sekunden je Bild vor ihr.
var _messung := Vector2.ZERO ## Sekunden und Bilder seit der letzten Pruefung.
var _bild_um := 0

var _sichern_in := -1.0
var _melden_in := 0.0


func _enter_tree() -> void:
	# Beides muss stehen, bevor das Terrain sich aufbaut.
	_katalog = Katalog.new()
	var t: TerrainWelt = $TerrainWelt
	t.merke_treffbar = true
	t.nur_zeichnen = true
	if OS.has_feature("web"):
		_web = JavaScriptBridge.get_interface("terrainWeb")
		var paket := String(_web.paket())
		var karte := _nimm_paket(Marshalls.base64_to_raw(paket)) if paket else null
		if karte:
			t.daten = karte
	t.aussehen = _katalog.aussehen


func _ready() -> void:
	if _godot.is_empty() and FileAccess.file_exists(SICHERUNG):
		var alt := _lies_karte(SICHERUNG)
		if alt:
			_terrain.daten = alt
	_bild = Aufkleberbild.new()
	_bild.terrain = _terrain
	add_child(_bild)
	_bild.baue_neu()
	var ebene := CanvasLayer.new()
	add_child(ebene)
	_linien = Linienbild.new()
	_linien.terrain = _terrain
	_linien.kamera = _kamera
	_linien.set_anchors_preset(Control.PRESET_FULL_RECT)
	_linien.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ebene.add_child(_linien)
	_linien.geaendert.connect(_merke_linienschritt)
	_linien.gewaehlt.connect(_melde_linie)
	_linien.gemeldet.connect(_hinweis)
	if OS.has_feature("web"):
		var dichte := float(JavaScriptBridge.eval("window.devicePixelRatio || 1", true))
		_linien.skala = dichte
		# Hochaufgeloeste Tablets muessten sonst bis zu viermal so viele Bildpunkte rechnen.
		get_viewport().scaling_3d_scale = clampf(1.4 / dichte, 0.5, 1.0)
		_schaerfe_min = minf(0.8 / dichte, 1.0)
	_stelle_kamera()
	if _web:
		await Vorwaermen.laufe(_kamera, _katalog)
		_web.bereit(_katalog.als_json(), _godot.get("name", ""))
		if _godot:
			_web.ungesendet(_ungesendet)
			if _alte_fassung:
				_web.frage_fassung()
	_melde_zustand()


func _process(delta: float) -> void:
	if _kleber_offen: # Vor allem anderen, denn die naechste Nachricht kann die Karte schon wieder aendern.
		_bild.aktualisiere(_wo_boden(_kleber_offen.nachher), wo_objekte(_kleber_offen.vorher, _kleber_offen.nachher))
		_kleber_offen = {}
	if _linie_fertig:
		if _linie_gezeigt:
			_beende_strich()
		else:
			_zeige_linie()
	if _web:
		_rueckstand.append_array(String(_web.nimm()).split("\n", false))
		var i := 0
		while i < _rueckstand.size() and not _linie_fertig:
			if not _ist_ueberholt(i):
				_verarbeite(_rueckstand[i])
			i += 1
		_rueckstand = _rueckstand.slice(i)
	if _maler >= 0 and _tut == Tut.MALT:
		_male_weiter(minf(delta, 0.1))
	if _band_neu:
		_band_neu = false
		_zeige_band()
		_zeige_pinsel()
	if _sichern_in > 0.0 and _maler < 0:
		_sichern_in -= delta
		if _sichern_in <= 0.0:
			if _godot.is_empty():
				ResourceSaver.save(_terrain.daten, SICHERUNG, ResourceSaver.FLAG_COMPRESS)
			else:
				_schreibe(UNGESENDET, _antwort())
	_miss_tempo()
	_melden_in -= delta
	if _melden_in <= 0.0:
		_melden_in = 0.2
		_melde_stand()


## Schafft das Geraet keine 45 Bilder je Sekunde, wird das 3D-Bild stufenweise groeber. Bringt das nichts, weil etwa der
## Stromsparmodus bei 30 Bildern bremst, bleibt es scharf.
func _miss_tempo() -> void:
	var jetzt := Time.get_ticks_usec()
	var dauer := (jetzt - _bild_um) / 1000000.0
	_bild_um = jetzt
	if _schaerfe_min <= 0.0 or dauer > 0.15: # Dann wurde gerechnet oder die Seite lag im Hintergrund.
		return
	_messung += Vector2(dauer, 1.0)
	if _messung.x < 1.5:
		return
	var je_bild := _messung.x / _messung.y
	_messung = Vector2.ZERO
	var bild := get_viewport()
	if _schaerfe_davor > 0.0 and je_bild > _tempo_davor * 0.93:
		bild.scaling_3d_scale = _schaerfe_davor
		_schaerfe_min = 0.0
	elif je_bild > 1.0 / 45.0 and bild.scaling_3d_scale > _schaerfe_min + 0.01:
		_schaerfe_davor = bild.scaling_3d_scale
		_tempo_davor = je_bild
		bild.scaling_3d_scale = maxf(_schaerfe_davor * 0.8, _schaerfe_min)
	else:
		_schaerfe_davor = 0.0


#region Nachrichten aus dem Browser

## Ein Stift meldet sich bis zu viermal je Bild. Nur gezogene Linien und Aufkleber brauchen jeden Punkt, sonst zaehlt der letzte.
func _ist_ueberholt(i: int) -> bool:
	if i + 1 >= _rueckstand.size() or not _rueckstand[i].begins_with("z|zieht|"):
		return false
	var nr := _rueckstand[i].get_slice("|", 2)
	if nr.to_int() == _maler and _tut in [Tut.ZIEHT_LINIE, Tut.KLEBT]:
		return false
	return _rueckstand[i + 1].begins_with("z|zieht|%s|" % nr)


func _verarbeite(zeile: String) -> void:
	var t := zeile.split("|")
	match t[0]:
		"z": # Zeiger: Vorgang, Nummer, Art, x, y, Druck, Taste, Umschalt, Strg
			_nimm_zeiger(t[1], t[2].to_int(), t[3], Vector2(t[4].to_float(), t[5].to_float()), t[6].to_float(), t[7].to_int(), t[8] == "1", t[9] == "1")
		"r": # Mausrad
			_zoome(exp(t[1].to_float() * 0.0015))
		"e": # Einstellung
			_stelle_ein(t[1], t[2])
		"b": # Befehl
			_befiehl(t[1], zeile.split("|", true, 2)[2])


func _stelle_ein(was: String, wert: String) -> void:
	if was == "werkzeug":
		_beende_alles()
		_werkzeug = WERKZEUGE.get(wert, W.HOEHER)
		_linien.an = _werkzeug == W.LINIE
		_bild.zeige_vorschau(null, {}, {})
	elif _e.has(was):
		match typeof(_e[was]):
			TYPE_BOOL: _e[was] = wert == "1"
			TYPE_INT: _e[was] = wert.to_int()
			TYPE_FLOAT: _e[was] = wert.to_float()
			_: _e[was] = wert
	match was:
		"linien": _terrain.zeige_hoehenlinien(_e.linien)
		"rasten": _linien.rasten = _e.rasten
		"fertig": _melde_tiefe() # Die Bedienleiste hat alles geschickt, was zusammengehoert.
	_zeige_pinsel()


func _befiehl(was: String, wert: String) -> void:
	_beende_alles()
	match was:
		"zurueck":
			if _zurueck:
				var schritt: Dictionary = _zurueck.pop_back()
				_vor.append(schritt)
				_wende_an(schritt.vorher, schritt.get("linie_vorher", -1))
		"vor":
			if _vor:
				var schritt: Dictionary = _vor.pop_back()
				_zurueck.append(schritt)
				_wende_an(schritt.nachher, schritt.get("linie_nachher", -1))
		"neu":
			_ersetzt = true
			_tausche_karte(TerrainDaten.neu(wert.to_int() if wert.to_int() in TerrainDaten.GROESSEN else 128))
		"groesse":
			_aendere_groesse(wert.to_int())
		"oeffnen":
			var karte := _lies_inhalt(String(_web.geoeffnet()))
			if karte:
				_ersetzt = true
				_tausche_karte(karte)
		"export":
			_exportiere()
		"senden":
			_gesendet_bei = _striche
			_web.an_godot(Marshalls.raw_to_base64(_antwort()))
		"gesendet":
			_ist_gesendet(wert)
		"geholt":
			var karte := _nimm_paket(Marshalls.base64_to_raw(String(_web.paket())), false)
			if karte:
				_terrain.aussehen = _katalog.aussehen
				_web.bereit(_katalog.als_json(), _godot.name)
				_tausche_karte(karte, true)
				_merke_ungesendet(false)
		"alte_fassung":
			_nimm_alte_fassung()
		"kamera":
			_zeige_alles()
		"anschliessen":
			var nachbar := _lies_inhalt(String(_web.geoeffnet()))
			if nachbar:
				_schliesse_an(nachbar)
		"nachbar":
			_beginne_nachbarn()
		"formbild":
			_nimm_formbild(String(_web.geoeffnet()))
		"toenungsform":
			_toenungsform = _lies_bild(String(_web.geoeffnet()))
			if _toenungsform:
				_toenungsform.convert(Image.FORMAT_RGBA8)
				_toenungsform.resize(128, 128, Image.INTERPOLATE_LANCZOS)
			_web.toenungsform(_toenungsform != null)
		"toenungsform_weg":
			_toenungsform = null
			_web.toenungsform(false)
		"linie":
			_stelle_linie_ein(wert)
		"linie_neu":
			_linien.stelle_ein({})
		"linie_weg":
			_linien.setze(null)
		"punkt_weg":
			_linien.loesche_punkt()

#endregion

#region Zeiger

func _nimm_zeiger(vorgang: String, nr: int, art: String, ort: Vector2, druck: float, taste: int, umschalt: bool, strg: bool) -> void:
	match vorgang:
		"ab":
			_setze_an(nr, art, ort, druck, taste, umschalt, strg)
		"zieht":
			if nr == _maler:
				_druck = druck
				_ziehe(ort)
			elif _zeiger.has(nr):
				_bewege_kamera(nr, ort)
			else: # Maus oder Stift schwebt nur.
				_finde_ort(ort)
				_zeige_pinsel(umschalt, strg)
		"auf", "weg":
			if nr == _maler:
				if vorgang == "auf" and _tut != Tut.KLEBT:
					_ziehe(ort)
				if _tut == Tut.ZIEHT_LINIE:
					_linie_fertig = true
				else:
					_beende_strich()
			elif _maler < 0:
				_entferne_band() # Der Browser zeichnet schon, bevor hier feststeht, ob eine Linie daraus wird.
			_zeiger.erase(nr)
			if art == "touch" and _zeiger.is_empty():
				_ort = Vector2.INF
				_treffer = {}
				_zeige_pinsel()


func _setze_an(nr: int, art: String, ort: Vector2, druck: float, taste: int, umschalt: bool, strg: bool) -> void:
	var malt: bool = (art == "pen" or (art == "mouse" and taste == 0) or (art == "touch" and _e.finger)) and _werkzeug != W.ANSCHLUSS
	if art == "touch" and _maler >= 0:
		if _zeiger[_maler].art != "touch":
			_zeiger[nr] = { art = art, ort = ort, taste = taste, ruht = true } # Der Handballen beim Malen mit dem Stift.
			return
		# Ein zweiter Finger meint die Kamera. Der angefangene Strich war ein Versehen.
		_verwirf_strich()
		malt = false
	elif art == "touch" and not _zeiger.is_empty():
		malt = false
	_zeiger[nr] = { art = art, ort = ort, taste = taste, ruht = false }
	if not malt:
		return
	if _maler >= 0:
		_beende_strich()
	_finde_ort(ort)
	if not _beginne(nr, ort, druck, umschalt != _e.umkehren, umschalt, strg):
		return
	for andere: int in _zeiger:
		if andere != nr:
			_zeiger[andere].ruht = true


## Faengt an, was das gewaehlte Werkzeug tut. Liefert false, wenn der Zeiger dort die Kamera bewegen soll.
func _beginne(nr: int, bild: Vector2, druck: float, umkehren: bool, umschalt: bool, strg: bool) -> bool:
	if _werkzeug == W.LINIE:
		if not _linien.greife(_punkt(bild)):
			return false
		_maler = nr
		_tut = Tut.ZIEHT_PUNKT
		return true
	if _werkzeug == W.AUFKLEBER:
		if _treffer.is_empty() or _katalog.aufkleber.is_empty():
			return false
		_stelle_pinsel_ein(false)
		_pinsel.umkehren = umkehren
		_pinsel.taster = _terrain._aufkleber.taste_ab
		_pinsel.beginne(_terrain.daten, Vector2(_treffer.ort.x, _treffer.ort.z))
		_maler = nr
		_tut = Tut.KLEBT
		_umgekehrt = umkehren
		_letzter_treffer = {}
		_klebe()
		return true
	if _ort == Vector2.INF:
		return false
	if _e.nimmt_hoehe:
		_e.nimmt_hoehe = false
		_e.hoehe_fest = true
		_e.feste_hoehe = snappedf(_terrain.daten.hoehe_bei(_ort), 0.05)
		_web.hoehe_genommen(_e.feste_hoehe)
		_zeiger[nr].ruht = true
		return true
	_maler = nr
	_druck = druck
	_umgekehrt = umkehren
	_glatt = _kann_glaetten() and (strg or _e.glaetten)
	_start_hoehe = _terrain.daten.hoehe_bei(_ort)
	if _stempelt() and not _glatt:
		_tut = Tut.STEMPELT # Gesetzt wird beim Loslassen. So laesst sich auch ohne Maus vorher sehen, was entsteht.
		_zeige_pinsel()
		return true
	_stelle_pinsel_ein(_glatt)
	_pinsel.umkehren = umkehren
	_pinsel.beginne(_terrain.daten, _ort)
	_zuletzt = _ort
	_offen = Rect2i()
	_offen_ebenen = 0
	_naechste_vorschau = 0
	if Pinsel.ist_linie(_pinsel.werkzeug):
		_tut = Tut.ZIEHT_LINIE
		_pfad = PackedVector2Array([_ort])
		_gerade = strg or _e.gerade or _e.winkel or _werkzeug == W.RAMPE
		_winkel = _e.winkel or (strg and umschalt)
		_band_neu = true
	else:
		_tut = Tut.MALT
		_tupfe(PackedVector2Array([_ort]), 0.033)
	_zeige_pinsel()
	return true


func _ziehe(bild: Vector2) -> void:
	match _tut:
		Tut.ZIEHT_PUNKT:
			_linien.ziehe(_punkt(bild))
		Tut.KLEBT:
			_finde_ort(bild)
			_klebe()
		Tut.ZIEHT_LINIE:
			_finde_ort(bild)
			if _pfad[-1].distance_to(_ort) > 0.2:
				_pfad.append(_ort)
			if _winkel:
				var ab := _ort - _pfad[0]
				_ort = _pfad[0] + Vector2.from_angle(snappedf(ab.angle(), PI / 4.0)) * ab.length()
			_band_neu = true # Damit wandert auch der Pinselkreis, einmal je Bild.
		_:
			_finde_ort(bild)
			_zeige_pinsel()


func _punkt(bild: Vector2) -> Vector2:
	return bild * get_viewport().get_visible_rect().size


func _strahl(bild: Vector2) -> Array[Vector3]:
	return [_kamera.project_ray_origin(_punkt(bild)), _kamera.project_ray_normal(_punkt(bild))]


func _finde_ort(bild: Vector2) -> void:
	var s := _strahl(bild)
	if _werkzeug == W.AUFKLEBER:
		_treffer = _terrain._aufkleber.taste_ab(s[0], s[1])
		_ort = Vector2(_treffer.ort.x, _treffer.ort.z) if _treffer else Vector2.INF
		return
	# Waehrend eines Strichs zaehlt der Boden von vorher, sonst wandert der Pinsel dem Boden hinterher, den er anhebt.
	var strich := _maler >= 0 and _tut in [Tut.MALT, Tut.ZIEHT_LINIE]
	var treffer := _pinsel.strahl(s[0], s[1]) if strich else _terrain.daten.strahl(s[0], s[1])
	if treffer != Vector3.INF:
		_ort = Vector2(treffer.x, treffer.z)
	elif _maler < 0:
		_ort = Vector2.INF


func _zeige_pinsel(umschalt := false, strg := false) -> void:
	var malt := _maler >= 0
	var weg: bool = _umgekehrt if malt else umschalt != _e.umkehren
	var glatt: bool = _glatt if malt else _kann_glaetten() and (strg or _e.glaetten)
	var frei := _ort != Vector2.INF
	_zeige_form(frei and _stempelform() != null and not glatt and (not malt or _tut == Tut.STEMPELT), weg)
	if _werkzeug == W.AUFKLEBER:
		_zeige_naechsten_aufkleber(weg)
	if not frei or _werkzeug in [W.LINIE, W.ANSCHLUSS, W.AUFKLEBER]:
		_terrain.zeige_pinsel(Vector2.ZERO, 0.0, false, FARBE)
	elif _e.nimmt_hoehe:
		_terrain.zeige_pinsel(_ort, 0.25, false, FARBE)
	else:
		var farbe := FARBE_GLATT if glatt else (FARBE_WEG if weg or _werkzeug == W.RADIERER else FARBE)
		_terrain.zeige_pinsel(_ort, _radius(), _e.eckig and _hat_ecken(), farbe, _neigungsbereich() if not glatt else Vector2(0.0, 90.0))


func _zeige_form(an: bool, umkehren: bool) -> void:
	if not an:
		_terrain.zeige_form(Vector2.ZERO, 0.0, null)
		return
	var fuer := [_stempelform(), _radius()]
	if _form_fuer != fuer:
		_form_fuer = fuer
		_form_textur = ImageTexture.create_from_image(Pinselform.fuer_radius(fuer[0], fuer[1]))
	var hoch := (_werkzeug == W.HOEHER) != umkehren
	_terrain.zeige_form(_ort, _radius(), _form_textur, deg_to_rad(_e.form_drehung), _e.stempel_hoehe if hoch and _e.stempelt else 0.0,
			_terrain.daten.hoehe_bei(_ort) if _e.begrenzt else INF, FARBE if hoch else FARBE_WEG)


func _zeige_naechsten_aufkleber(weg: bool) -> void:
	if _katalog.aufkleber.is_empty() or _treffer.is_empty() or _maler >= 0:
		_bild.zeige_vorschau(null, {}, {})
		return
	_stelle_pinsel_ein(false)
	var a := _pinsel.naechster_aufkleber
	if a.is_empty() or a.get("typ") != _pinsel.aufkleber_typ or a.get("basis") != _pinsel.radius:
		_pinsel.wuerfle_aufkleber()
		a = _pinsel.naechster_aufkleber
		a.typ = _pinsel.aufkleber_typ
		a.basis = _pinsel.radius
	_bild.zeige_vorschau(_pinsel.aufkleber_typ, a, _treffer, weg)

#endregion

#region Einstellungen

func _radius() -> float:
	return clampf(_e.groesse, 0.1, 100.0) * 0.5 if _e.groesse > 0.0 else KEIN_REGLER


func _stempelform() -> Image:
	return _katalog.formen.get(_e.form) if _werkzeug in [W.HOEHER, W.TIEFER] else null


func _stempelt() -> bool:
	return _stempelform() != null and _e.stempelt


func _kann_glaetten() -> bool:
	return _werkzeug in [W.HOEHER, W.TIEFER, W.GLAETTEN, W.EBNEN, W.PLATEAU, W.SEE, W.MEER] or (_werkzeug == W.HANG and _e.hang != Pinsel.Hang.TEXTUR)


func _hat_ecken() -> bool:
	return _stempelform() == null and _werkzeug in [W.HOEHER, W.TIEFER, W.EBNEN, W.PLATEAU, W.BODEN, W.GRAS, W.RADIERER, W.SEE, W.MEER, W.FOLIAGE, W.TOENUNG]


func _neigungsbereich() -> Vector2:
	return Vector2(_e.neigung_von, _e.neigung_bis) if _e.neigung and _werkzeug in [W.BODEN, W.TOENUNG] else Vector2(0.0, 90.0)


## Uebertraegt alle Einstellungen auf den Pinsel, wie stelle_ein() in leiste.gd.
func _stelle_pinsel_ein(glaetten: bool) -> void:
	var p := _pinsel
	p.werkzeug = ((W.UFER if _werkzeug in [W.SEE, W.MEER] else W.GLAETTEN) if glaetten else _werkzeug) as Pinsel.Werkzeug
	p.radius = _radius()
	p.staerke = clampf((1.0 if p.werkzeug == W.UFER and glaetten else (_e.glattstaerke if glaetten else _e.staerke) / 100.0), 0.01, 1.0)
	p.eckig = _e.eckig and _hat_ecken()
	p.boden = _e.boden
	p.stufe = _e.stufe
	p.begrenzt = _e.begrenzt
	p.form = _stempelform()
	p.form_drehung = deg_to_rad(_e.form_drehung)
	p.stempel_hoehe = _e.stempel_hoehe if _e.stempelt else 0.0
	var bereich := _neigungsbereich()
	p.neigung_von = bereich.x
	p.neigung_bis = bereich.y
	p.feste_hoehe = _e.feste_hoehe if _e.hoehe_fest else NAN
	p.hang = _e.hang
	p.hang_textur = _e.hang_textur
	p.unruhe = _e.unruhe / 100.0
	p.hang_uebergang = _e.hang_uebergang
	p.strasse_ebnen = _e.strasse_ebnen
	p.auch_boden = _e.auch_boden
	p.tiefe_modus = _e.tiefe_modus
	p.tiefe = _e.tiefe
	p.tiefe_von = _e.tiefe_von
	p.tiefe_bis = _e.tiefe_bis
	p.schwankung = _e.schwankung / 100.0
	p.ufer_begehbar = _e.begehbar
	p.stroemung = _e.stroemung
	p.sandufer = _e.sandufer
	p.foliage_typen.assign(_gewaehlte(_katalog.foliage, _e.foliage))
	p.streu_typen.assign(_gewaehlte(_katalog.objekte, _e.streuen))
	p.nur_passend = _e.nur_passend
	p.toenfarbe = Color(_e.farbe)
	p.form_bild = _toenungsform
	p.aufkleber_typ = _katalog.aufkleber[clampi(_e.aufkleber, 0, _katalog.aufkleber.size() - 1)] if _katalog.aufkleber else null
	p.streuung = _e.streuung
	p.kanten_hoehe = _e.kanten_hoehe
	p.typ = _katalog.objekte[clampi(_e.typ, 0, _katalog.objekte.size() - 1)] if _katalog.objekte else null
	p.reihen = _e.reihen
	if p.typ:
		p.abstand = _terrain.laenge_von(p.typ) if p.typ.art == TerrainObjektTyp.Art.KETTE else _e.abstand


func _gewaehlte(alle: Array, nummern: String) -> Array:
	var aus := []
	for nr in nummern.split(",", false):
		if nr.to_int() < alle.size():
			aus.append(alle[nr.to_int()])
	return aus


## Sagt, wie breit das Wasser fuer die gewuenschte Tiefe sein muss.
func _melde_tiefe() -> void:
	if _web == null or not _werkzeug in [W.FLUSS, W.SEE, W.MEER]:
		return
	var art: int = { W.FLUSS: TerrainDaten.Wasserart.FLUSS, W.SEE: TerrainDaten.Wasserart.SEE, W.MEER: TerrainDaten.Wasserart.MEER }[_werkzeug]
	var tief: float = maxf(_e.tiefe_von, _e.tiefe_bis) if _e.tiefe_modus == Pinsel.Tiefe.VON_BIS else _e.tiefe
	if _e.tiefe_modus == Pinsel.Tiefe.NATUERLICH:
		tief *= 1.0 + _e.schwankung / 100.0
	tief = minf(tief, Pinsel.MAX_TIEFE[art])
	var breite := Pinsel.noetige_breite(tief, art, _e.begehbar)
	var schmal: bool = _werkzeug == W.FLUSS and _e.groesse < breite
	_web.tiefe("Für %s m Tiefe mindestens %d m breit malen.%s" % [String.num(tief, 1).trim_suffix(".0").replace(".", ","), ceili(breite), " Der Fluss ist gerade schmaler und wird flacher." if schmal else ""], schmal)

#endregion

#region Malen

func _male_weiter(dt: float) -> void:
	var orte := PackedVector2Array()
	var weg := _ort - _zuletzt
	var schritte := ceili(weg.length() / maxf(_pinsel.radius * 0.35, 0.25))
	for i in schritte:
		orte.append(_zuletzt + weg * (i + 1.0) / schritte)
	if orte.is_empty() and Pinsel.wirkt_dauernd(_pinsel.werkzeug, _pinsel.hang):
		orte.append(_ort)
	_zuletzt = _ort
	_tupfe(orte, dt)


func _tupfe(orte: PackedVector2Array, dt: float) -> void:
	if Pinsel.wirkt_dauernd(_pinsel.werkzeug, _pinsel.hang) and _e.druck and _zeiger[_maler].art == "pen":
		_pinsel.staerke = (_e.glattstaerke if _glatt else _e.staerke) / 100.0 * lerpf(0.15, 1.6, _druck)
	for ort in orte:
		var r := _pinsel.tupfe(ort, dt / orte.size())
		if r.has_area():
			_offen = _offen.merge(r) if _offen.has_area() else r
			_offen_ebenen |= _pinsel.tupfer_ebenen
	# Dauert die Vorschau laenger, seltener zeichnen, damit der Pinsel fluessig bleibt.
	var jetzt := Time.get_ticks_usec()
	if jetzt < _naechste_vorschau or _offen_ebenen == 0:
		return
	_terrain.vorschau(_offen, _offen_ebenen)
	if _offen_ebenen & TerrainDaten.Ebene.AUFKLEBER:
		_bild.aktualisiere()
	_offen = Rect2i()
	_offen_ebenen = 0
	var ende := Time.get_ticks_usec()
	_naechste_vorschau = ende + (ende - jetzt) * 2


func _klebe() -> void:
	if _treffer.is_empty():
		return
	var typ := _pinsel.aufkleber_typ
	var vorher := _pinsel.ebenen
	_pinsel.ebenen = 0
	if _umgekehrt:
		_pinsel.reisse_ab(_treffer.ort, _pinsel.radius + 0.2, typ)
	else:
		var weg: Vector3 = _treffer.ort - _letzter_treffer.ort if _letzter_treffer else Vector3.ZERO
		var weite := _pinsel.radius * 2.0 * typ.abstand
		if _pinsel.streuung > 0.0:
			weite = minf(weite, maxf(_pinsel.streuung * 0.3, 0.1)) # Dichter ansetzen, damit die Flaeche sich fuellt.
		elif _letzter_treffer.is_empty() and typ.folgt_strich:
			_letzter_treffer = _treffer # Erst mit der Bewegung steht die Richtung fest.
			_pinsel.ebenen = vorher
			return
		if _letzter_treffer.is_empty() or weg.length() >= weite:
			if _pinsel.klebe(_treffer, weg) or _pinsel.streuung > 0.0:
				_letzter_treffer = _treffer
	if _pinsel.ebenen:
		_bild.aktualisiere()
	_pinsel.ebenen |= vorher


func _beende_alles() -> void:
	if _maler >= 0:
		_beende_strich()


## Zeigt eine losgelassene Linie, so frueh es geht. Rueckgaengig, das Flussnetz und die Umgebung folgen ein Bild spaeter.
func _zeige_linie() -> void:
	_linie_gezeigt = true
	_pinsel.netz_spaeter = true
	_pinsel.linie(_linie())
	_pinsel.netz_spaeter = false
	_terrain.vorschau(_pinsel.bereich, _pinsel.ebenen)
	if not _pinsel.ebenen & TerrainDaten.Ebene.KANTEN: # Kanten fehlen in der Vorschau, sie loesen die Spur gleich selbst ab.
		_entferne_band()


func _beende_strich() -> void:
	_linie_fertig = false
	var gezeigt := _linie_gezeigt
	_linie_gezeigt = false
	match _tut:
		Tut.ZIEHT_PUNKT:
			_maler = -1
			_linien.lege_ab()
			return
		Tut.STEMPELT:
			_maler = -1
			_stelle_pinsel_ein(false)
			_pinsel.umkehren = _umgekehrt
			_pinsel.beginne(_terrain.daten, _ort)
			_pinsel.tupfe(_ort)
		Tut.ZIEHT_LINIE:
			if not gezeigt:
				_pinsel.linie(_linie())
		Tut.MALT:
			if _zuletzt != _ort:
				_male_weiter(0.016)
	_maler = -1
	var strich := _pinsel.beende()
	if strich:
		_terrain.aktualisiere(_pinsel.bereich, _pinsel.ebenen)
		_merke(strich, _pinsel.ebenen)
	_entferne_band() # Erst jetzt ist das Ergebnis an seiner Stelle.
	if _tut == Tut.STEMPELT and _e.form_wuerfelt:
		_e.form_drehung = float(randi_range(0, 359))
		_web.wert("form_drehung", _e.form_drehung)
	_zeige_pinsel()


func _verwirf_strich() -> void:
	_linie_fertig = false
	_maler = -1
	_entferne_band()
	if _tut == Tut.ZIEHT_PUNKT:
		_linien.verwirf()
	elif _tut != Tut.STEMPELT:
		var strich := _pinsel.beende()
		if strich:
			_stelle_her(strich.vorher)


## Nimmt einen fertigen Schritt in die Liste fuer Rueckgaengig auf.
func _merke(schritt: Dictionary, ebenen: int) -> void:
	_zurueck.append(schritt)
	if _zurueck.size() > SCHRITTE:
		_zurueck.pop_front()
	_vor.clear()
	if ebenen & (TerrainDaten.Ebene.HOEHE | TerrainDaten.Ebene.AUFKLEBER | TerrainDaten.Ebene.OBJEKTE):
		_kleber_offen = schritt
	_geaendert()


## Setzt das Terrain auf einen frueheren Zustand und zieht die Aufkleber nach.
func _stelle_her(zustand: Dictionary) -> void:
	var d := _terrain.daten
	var davor := { typen = d.typen.duplicate(), objekte = d.objekte.duplicate() }
	_terrain.wende_an(zustand)
	if zustand.has("groesse"):
		_bild.baue_neu()
	else:
		_bild.aktualisiere(_wo_boden(zustand), wo_objekte(davor, zustand))


## Wo ein Zustand die Hoehen aendert, in Metern.
func _wo_boden(zustand: Dictionary) -> Rect2:
	if not zustand.has("hoehen"):
		return Rect2()
	var r: Rect2i = zustand.bereich
	return Rect2(Vector2(r.position) * TerrainDaten.ZELLE - Vector2.ONE * _terrain.daten.groesse * 0.5, Vector2(r.size) * TerrainDaten.ZELLE)


## Umfasst alle Objekte, die es nur in einem der beiden Zustaende gibt.
static func wo_objekte(a: Dictionary, b: Dictionary) -> Rect2:
	var aus := Rect2()
	if not a.has("objekte") or not b.has("objekte"):
		return aus
	var zahl := {}
	for seite: Array in [[a, b, 1], [b, a, -1]]:
		for nr in seite[0].objekte.size():
			var typ: TerrainObjektTyp = seite[0].typen[nr]
			var l: PackedFloat32Array = seite[0].objekte[nr]
			var dort: int = seite[1].typen.find(typ)
			if dort >= 0 and seite[1].objekte[dort] == l:
				continue
			for i in range(0, l.size(), TerrainDaten.SCHRITT):
				var eines := [typ, l.slice(i, i + TerrainDaten.SCHRITT)]
				zahl[eines] = zahl.get(eines, 0) + seite[2]
	for eines: Array in zahl:
		if zahl[eines] != 0:
			var r := Rect2(eines[1][0], eines[1][1], 0.0, 0.0).grow(0.1)
			aus = aus.merge(r) if aus.has_area() else r
	return aus


func _merke_linienschritt(e: Dictionary, nr_vorher: int) -> void:
	_terrain.aktualisiere(e.bereich, e.ebenen)
	_merke({ vorher = e.vorher, nachher = e.nachher, linie_vorher = nr_vorher, linie_nachher = e.stelle }, e.ebenen)


func _wende_an(zustand: Dictionary, linie: int) -> void:
	_stelle_her(zustand)
	if _linien.an:
		_linien.nr = linie
		_linien.lies()
	if zustand.has("groesse"):
		_terrain.zeige_hoehenlinien(_e.linien)
		_stelle_kamera()
	_geaendert()


func _geaendert() -> void:
	_sichern_in = 0.7
	_striche += 1
	_merke_ungesendet(true)
	_melde_zustand()


## Verlauf der Linie, die gerade gezogen wird.
func _linie() -> PackedVector2Array:
	return PackedVector2Array([_pfad[0], _ort]) if _gerade else Pinsel.glaette_pfad(_pfad)


## Zeigt die gezogene Linie als farbiges Band. Es liegt als eigene Ebene ueber dem Bild und nicht im 3D-Raum: So steht es
## auch dann noch da, wenn Godot nach dem Loslassen rechnet. Die Kamera ruht dabei, darum passt es immer zum Boden.
func _zeige_band() -> void:
	if _web == null or _maler < 0 or _tut != Tut.ZIEHT_LINIE:
		return
	var pfad := _linie()
	if pfad.size() < 2 or (pfad.size() == 2 and pfad[0].distance_to(pfad[-1]) < 0.05):
		return
	pfad = Pinsel._mit_ende(Pinsel.verteile(pfad, maxf(0.5, _abstand * 0.01)), pfad[-1])
	var halb := _pinsel.radius
	if _pinsel.werkzeug == W.REIHE:
		halb = 0.3
		if _pinsel.typ and _pinsel.typ.art == TerrainObjektTyp.Art.EINZELN:
			halb = maxf(0.3, (_pinsel.reihen - 1) * _pinsel.abstand * 0.5)
	elif _pinsel.werkzeug == W.KANTE:
		halb = 0.15
	var formen := PackedStringArray([_als_form(Pinsel._versetze(pfad, halb), Pinsel._versetze(pfad, -halb))])
	if _pinsel.werkzeug == W.KANTE:
		# Pfeile in Sprungrichtung, einer je zwei Meter.
		pfad = Pinsel.verteile(pfad, 0.5)
		for i in range(1, pfad.size(), 4):
			var a := pfad[i - 1]
			var laengs := (pfad[i] - a).normalized()
			var vorn := TerrainDaten.sprungrichtung(a, pfad[i]) * (-1.0 if _pinsel.umkehren else 1.0)
			formen.append(_als_form(PackedVector2Array([a - laengs * 0.45 + vorn * 0.4, a + laengs * 0.45 + vorn * 0.4, a + vorn * 1.4])))
	var bild := get_viewport().get_visible_rect().size
	_web.spur("".join(formen), bild.x, bild.y, "wasser" if _pinsel.werkzeug == W.FLUSS else "")


## Umriss aus Punkten auf dem Boden, "zurueck" laeuft rueckwaerts, als Pfad fuer SVG.
func _als_form(hin: PackedVector2Array, zurueck := PackedVector2Array()) -> String:
	zurueck.reverse()
	var aus := PackedStringArray()
	for p in hin + zurueck:
		var ort := _terrain.to_global(Vector3(p.x, _terrain.daten.hoehe_bei(p) + 0.05, p.y))
		if not _kamera.is_position_behind(ort):
			var auf := _kamera.unproject_position(ort)
			aus.append("%.1f %.1f" % [auf.x, auf.y])
	return "M" + "L".join(aus) + "Z" if aus.size() > 2 else ""


func _entferne_band() -> void:
	_band_neu = false
	if _web:
		_web.spur("", 1.0, 1.0, "")

#endregion

#region Kamera

func _bewege_kamera(nr: int, ort: Vector2) -> void:
	var z: Dictionary = _zeiger[nr]
	var alt: Vector2 = z.ort
	z.ort = ort
	if z.ruht or _maler >= 0:
		return
	var andere := _zeiger.keys().filter(func(k: int) -> bool: return k != nr and not _zeiger[k].ruht)
	var breit := get_viewport().get_visible_rect().size
	if andere.is_empty():
		if z.art == "mouse" and z.taste == 1:
			_schiebe(alt, ort)
		else:
			var weg := (ort - alt) * breit / breit.y
			_gier -= weg.x * 3.5
			_neigung = clampf(_neigung + weg.y * 3.0, 0.12, 1.55)
			_stelle_kamera()
		return
	# Zwei Finger: schieben, spreizen und drehen in einem.
	var fest: Vector2 = _zeiger[andere[0]].ort
	var a := (alt - fest) * breit
	var b := (ort - fest) * breit
	_schiebe((alt + fest) * 0.5, (ort + fest) * 0.5)
	if a.length() > 20.0 and b.length() > 20.0:
		_gier += a.angle_to(b)
		_zoome(a.length() / b.length())


## Verschiebt die Kamera so, dass der Boden unter dem Finger bleibt.
func _schiebe(von: Vector2, nach: Vector2) -> void:
	var ebene := Plane(Vector3.UP, _ziel.y)
	var a := _strahl(von)
	var b := _strahl(nach)
	var p: Variant = ebene.intersects_ray(a[0], a[1])
	var q: Variant = ebene.intersects_ray(b[0], b[1])
	if p == null or q == null:
		return
	_ziel += ((p as Vector3) - (q as Vector3)).limit_length(_abstand * 0.3)
	_stelle_kamera()


func _zoome(faktor: float) -> void:
	_abstand = clampf(_abstand * faktor, 1.5, 400.0)
	if faktor < 1.0: # Beim Naeherkommen auf den Boden zu, sonst kaeme man an Berge nie dicht heran.
		_ziel.y = lerpf(_ziel.y, _terrain.daten.hoehe_bei(Vector2(_ziel.x, _ziel.z)), minf((1.0 - faktor) * 1.5, 1.0))
	_stelle_kamera()


func _zeige_alles() -> void:
	_ziel = Vector3.ZERO
	_gier = 0.6
	_neigung = 0.8
	_abstand = _terrain.daten.groesse * 0.55
	_stelle_kamera()


func _stelle_kamera() -> void:
	var halb := _terrain.daten.groesse * 0.5
	_ziel.x = clampf(_ziel.x, -halb, halb)
	_ziel.z = clampf(_ziel.z, -halb, halb)
	var weg := Vector3(sin(_gier) * cos(_neigung), sin(_neigung), cos(_gier) * cos(_neigung))
	var ort := _ziel + weg * _abstand
	ort.y = maxf(ort.y, _terrain.daten.hoehe_bei(Vector2(ort.x, ort.z)) + minf(1.0, _abstand * 0.25))
	_kamera.look_at_from_position(ort, _ziel, Vector3.UP if _neigung < 1.5 else -Vector3(sin(_gier), 0.0, cos(_gier)))
	_linien.queue_redraw()

#endregion

#region Karte

func _lies_karte(pfad: String) -> TerrainDaten:
	var karte := ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainDaten
	return karte if karte and karte.ist_gueltig() else null


## Liest eine Kartendatei, die der Browser als Base64 geschickt hat.
func _lies_inhalt(inhalt: String) -> TerrainDaten:
	const PFAD := "user://geoeffnet.res"
	var datei := FileAccess.open(PFAD, FileAccess.WRITE)
	datei.store_buffer(Marshalls.base64_to_raw(inhalt))
	datei.close()
	var karte := _lies_karte(PFAD)
	DirAccess.remove_absolute(PFAD)
	if karte == null:
		_hinweis("Diese Datei ist keine lesbare Karte. Enthält sie eigene Modelle oder Texturen aus deinem Projekt, kennt die Webseite sie nicht.")
	return karte


func _lies_bild(inhalt: String) -> Image:
	var bild := Image.new()
	if bild.load_png_from_buffer(Marshalls.base64_to_raw(inhalt)) != OK:
		_hinweis("Dieses Bild lässt sich nicht lesen.")
		return null
	return bild


func _nimm_formbild(inhalt: String) -> void:
	var bild := _lies_bild(inhalt)
	if bild == null:
		return
	var form := Pinselform.aus_bild(bild)
	if form == null:
		_hinweis("Aus diesem Bild wird keine Pinselform. Es braucht helle und dunkle Stellen.")
		return
	var schluessel := "eigen_%d" % (_katalog.formen.size() + 1)
	_katalog.formen[schluessel] = form
	_web.form(JSON.stringify(_katalog.form_als_eintrag(schluessel)))


## "aus_godot" heisst, dass es dort nichts Neues zu senden gibt.
func _tausche_karte(karte: TerrainDaten, aus_godot := false) -> void:
	_zurueck.clear()
	_vor.clear()
	_ort = Vector2.INF
	_terrain.daten = karte
	_terrain.zeige_hoehenlinien(_e.linien)
	_bild.baue_neu()
	_linien.nr = -1
	_linien.lies()
	_zeige_alles()
	if aus_godot:
		_melde_zustand()
	else:
		_geaendert()


func _aendere_groesse(meter: int) -> void:
	if meter == _terrain.daten.groesse or not meter in TerrainDaten.GROESSEN:
		return
	var schritt := { vorher = _terrain.daten.gesamt(), nachher = _terrain.daten.in_groesse(meter) }
	_zurueck.append(schritt)
	_vor.clear()
	_wende_an(schritt.nachher, -1)
	_zeige_alles()


## Gleicht den Rand dieser Karte an die Karte eines Nachbarn an, wie _schliesse_an() in plugin.gd.
func _schliesse_an(nachbar: TerrainDaten) -> void:
	const EBENEN := TerrainDaten.Ebene.HOEHE | TerrainDaten.Ebene.BODEN | TerrainDaten.Ebene.GRAS | TerrainDaten.Ebene.WASSER | TerrainDaten.Ebene.FARBE
	var d := _terrain.daten
	var seite := _e.seite as TerrainDaten.Seite
	if nachbar.wasser:
		d.stelle_wasser_bereit()
	if nachbar.boden_c:
		d.stelle_eigene_boeden_bereit()
	if nachbar.boden_e:
		d.stelle_weitere_boeden_bereit()
	var streifen := d.randstreifen(seite, _e.uebergang)
	var vorher := d.lies(streifen, EBENEN)
	vorher.angeschlossen = d.angeschlossen
	d.schliesse_an(seite, nachbar, _e.uebergang)
	var nachher := d.lies(streifen, EBENEN)
	nachher.angeschlossen = d.angeschlossen
	_terrain.aktualisiere(streifen, EBENEN)
	_merke({ vorher = vorher, nachher = nachher }, EBENEN)


## Faengt die Karte daneben an. Ihr Rand passt schon zu dieser.
func _beginne_nachbarn() -> void:
	var alt := _terrain.daten
	var seite := _e.seite as TerrainDaten.Seite
	var d := TerrainDaten.neu(alt.groesse)
	var summe := 0.0
	for i in alt.punkte():
		summe += alt.hoehen[alt._randpunkt(seite, i, 0)]
	d.hoehen.fill(summe / alt.punkte())
	d.schliesse_an(TerrainDaten.gegenueber(seite), alt, _e.uebergang)
	_ersetzt = true
	_tausche_karte(d)


func _exportiere() -> void:
	const PFAD := "user://export.res"
	var fehler := ResourceSaver.save(_terrain.daten, PFAD, ResourceSaver.FLAG_COMPRESS)
	if fehler != OK:
		_hinweis("Die Karte ließ sich nicht speichern: " + error_string(fehler))
		return
	var inhalt := FileAccess.get_file_as_bytes(PFAD)
	DirAccess.remove_absolute(PFAD)
	_web.exportiert(Marshalls.raw_to_base64(inhalt))

#endregion

#region Austausch mit Godot

## Uebernimmt Typen und Texturen aus Godot und liefert die Karte. "mit_altem" holt dabei zurueck, was hier noch nicht gesendet ist.
func _nimm_paket(bytes: PackedByteArray, mit_altem := true) -> TerrainDaten:
	var paket := Paket.entpacke(bytes)
	if paket.fehler:
		_hinweis(paket.fehler)
		return null
	_katalog.nimm(paket)
	_godot = { name = paket.name, karte = paket.karte, stand = paket.stand, verzeichnis = paket.verzeichnis }
	_ersetzt = false
	var karte: TerrainDaten = paket.daten
	var alt := FileAccess.get_file_as_bytes(UNGESENDET) if mit_altem and FileAccess.file_exists(UNGESENDET) else PackedByteArray()
	if alt:
		var a := Paket.lies_antwort(alt, _godot.verzeichnis)
		if not a.fehler and a.karte == paket.karte:
			if a.stand == paket.stand and not a.ersetzt: # In Godot hat sich nichts getan, also geht es hier einfach weiter.
				karte = a.daten
				_ungesendet = true
			else:
				_alte_fassung = alt
	return karte


func _nimm_alte_fassung() -> void:
	var a := Paket.lies_antwort(_alte_fassung, _godot.verzeichnis)
	_alte_fassung.clear()
	if a.fehler:
		_hinweis(a.fehler)
		return
	_godot.stand = a.stand # So fragt Godot vor dem Ersetzen nach.
	_ersetzt = a.ersetzt
	_tausche_karte(a.daten)


func _antwort() -> PackedByteArray:
	return Paket.packe_antwort(_terrain.daten, _godot.karte, _godot.stand, _ersetzt)


func _ist_gesendet(stand: String) -> void:
	_godot.stand = stand
	_ersetzt = false
	if _striche == _gesendet_bei:
		_merke_ungesendet(false)
	else:
		_sichern_in = 0.1


func _merke_ungesendet(an: bool) -> void:
	if _godot.is_empty():
		return
	if not an:
		_sichern_in = -1.0
		_schreibe(UNGESENDET, PackedByteArray()) # Der Browser merkt sich nur Geschriebenes, kein Loeschen.
	if _ungesendet != an:
		_ungesendet = an
		_web.ungesendet(an)


func _schreibe(pfad: String, inhalt: PackedByteArray) -> void:
	var datei := FileAccess.open(pfad, FileAccess.WRITE)
	if datei:
		datei.store_buffer(inhalt)

#endregion

#region Meldungen an den Browser

func _hinweis(text: String) -> void:
	if _web:
		_web.hinweis(text)


func _melde_zustand() -> void:
	if _web:
		_web.zustand(not _zurueck.is_empty(), not _vor.is_empty(), _terrain.daten.groesse)


func _melde_stand() -> void:
	if _web == null:
		return
	var text := ""
	if _ort != Vector2.INF:
		var hier := _terrain.daten.hoehe_bei(_ort)
		text = "Höhe %s m · Neigung %d°" % [("%.2f" % hier).replace(".", ","), roundi(_terrain.daten.neigung_bei(_ort))]
		if _maler >= 0 and _tut in [Tut.MALT, Tut.ZIEHT_LINIE]:
			text += " · seit Ansatz %s m" % ("%+.2f" % (hier - _start_hoehe)).replace(".", ",")
	_web.stand(Engine.get_frames_per_second(), text)


## Die markierte Linie fuer die Bedienleiste.
func _melde_linie() -> void:
	if _web == null or not _linien.an:
		return
	var l := _linien.markiert()
	var aus := { zahl = _linien.nummern.size(), punkt = _linien.punkt, art = -1 }
	if l:
		aus.art = l.art
		aus.punkte = l.punkte.size()
		for was: StringName in l.einstellungen:
			if typeof(l.einstellungen[was]) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT]:
				aus[String(was)] = l.einstellungen[was]
	_web.linie(JSON.stringify(aus))


## Aenderungen kommen als JSON mit den Namen aus terrain_linien.gd.
func _stelle_linie_ein(wert: String) -> void:
	var neu: Variant = JSON.parse_string(wert)
	var l := _linien.markiert()
	if l == null or not neu is Dictionary:
		return
	var aus := {}
	for was: String in neu:
		if l.einstellungen.has(StringName(was)):
			aus[StringName(was)] = type_convert(neu[was], typeof(l.einstellungen[StringName(was)]))
	if aus:
		_linien.stelle_ein(aus)

#endregion
