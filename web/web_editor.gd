extends Node3D
## Terrain-Editor fuer den Browser. Malt mit demselben Pinsel wie das Addon und gibt die Karte als .res-Datei heraus.
##
## Die Bedienleiste ist HTML und steht in huelle.html. Von dort kommen Zeiger und Befehle, denn nur der Browser weiss,
## ob ein Stift, ein Finger oder eine Maus das Bild beruehrt. Der Stift malt, Finger bewegen die Kamera.
## Spawn-Zonen, Gebiete und Bauplaetze fehlen hier: Sie brauchen Szenen und Dateien aus dem Godot-Projekt.
##
## Aus Godot kommen bis zu vier zusammenhaengende Karten auf einmal. Ein Strich ueber die Grenze malt auf allen, die er
## erreicht und die gerade sichtbar sind, jede mit ihrem eigenen Pinsel.

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Pinselform := preload("res://addons/terrain_editor/terrain_pinselform.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const Katalog := preload("web_katalog.gd")
const Aufkleberbild := preload("web_aufkleber.gd")
const Vorwaermen := preload("web_vorwaermen.gd")
const Linienbild := preload("web_linien.gd")
const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")
const Welt := preload("web_welt.gd")
const Grenzen := preload("res://addons/terrain_editor/terrain_grenzen.gd")
const Objekte := preload("web_objekte.gd")
const Haenge := preload("res://addons/terrain_editor/terrain_haenge.gd")
const W := Pinsel.Werkzeug
const WERKZEUGE := {
	hoeher = W.HOEHER, tiefer = W.TIEFER, glaetten = W.GLAETTEN, ebnen = W.EBNEN, plateau = W.PLATEAU, rampe = W.RAMPE, hang = W.HANG,
	boden = W.BODEN, strasse = W.STRASSE, toenung = W.TOENUNG, aufkleber = W.AUFKLEBER,
	fluss = W.FLUSS, see = W.SEE, meer = W.MEER, ufer = W.UFER,
	hangtextur = W.HANGTEXTUR, mauer = W.MAUER, steg = W.STEG, bruecke = W.BRUECKE, baum = W.BAUM, busch = W.BUSCH, pflanze = W.PFLANZE, objekt = W.OBJEKT,
	streuen = W.STREUEN, foliage = W.FOLIAGE, gras = W.GRAS,
	radierer = W.RADIERER, linie = W.LINIE, anschluss = W.ANSCHLUSS, verschieben = W.AUSWAHL,
}
const REIHEN := [W.MAUER, W.STEG, W.BRUECKE, W.BUSCH, W.PFLANZE, W.OBJEKT] ## Setzen alle eine Reihe, nur aus anderen Typen.
enum Tut { MALT, ZIEHT_LINIE, STEMPELT, KLEBT, ZIEHT_PUNKT, ZIEHT_FLAECHE, ZIEHT_OBJEKT, ZIEHT_WASSER } ## Was der Zeiger tut, der gerade arbeitet.
const FARBE := Color(1.0, 0.95, 0.4)
const FARBE_WEG := Color(1.0, 0.4, 0.35)
const FARBE_GLATT := Color(0.45, 0.8, 1.0)
const SICHERUNG := "user://sicherung.res" ## Liegt im Speicher des Browsers und kommt nach dem Neuladen zurueck.
const UNGESENDET := "user://ungesendet.bin" ## Dasselbe, wenn die Karte aus Godot kommt: der Stand, der dort noch fehlt.
const BILDER := 60 ## Mehr Bilder je Sekunde zeichnet der Editor nicht, das spart Akku und haelt das Tablet kuehl.
const RUHE: Array[Vector2i] = [Vector2i(60, 10), Vector2i(15, 30)] ## Nach so vielen Sekunden ohne Eingabe nur noch so viele. Die laengste zuerst.
const PINSELWEG := 6.0 ## Naeher beieinander liegende Stiftpunkte fallen beim Malen weg, in Punkten auf dem Bildschirm.
const SCHRITTE := 60 ## So viele Striche lassen sich zuruecknehmen.
const RAND_WEITE := 12.0 ## So weit reicht ein Strich hoechstens ueber den Pinsel hinaus, etwa mit Ufern und Boeschungen.
const KEIN_REGLER := 0.5 ## Radius fuer Werkzeuge ohne Groesse, wie im Addon.

@onready var _kamera: Camera3D = $Kamera

var _web: Object ## Die Oberflaeche: im Browser "terrainWeb" aus huelle.html, in der App app/app_web.gd, sonst null.
var _teile := Callable() ## Nur in der App: liefert eigene Modelle und Bilder zu ihrer Pruefsumme.
var _katalog: Katalog
var _welten: Array[Welt] = []
var _w: Welt ## Die gewaehlte Karte. Auf ihr hat der letzte Strich begonnen, und fuer sie gilt das Menue.
var _unter: Welt ## Die Karte unter dem Zeiger.
var _terrain: TerrainWelt:
	get: return _w.terrain
var _linien: Linienbild:
	get: return _w.linien
var _pinsel: Pinsel:
	get: return _w.pinsel
var _ebene: CanvasLayer
var _skala := 1.0
var _ankunft: Array[Dictionary] = [] ## Karten aus Godot, die noch aufzustellen sind.
var _grenzen: Grenzen ## Zwischen allen sichtbaren Karten, null: erst neu suchen.
var _grenz_welten: Array[Welt] = []
var _werkzeug: int = W.HOEHER

## Einstellungen aus der Bedienleiste, siehe E in huelle.html. Der Typ des Startwerts bestimmt, wie gelesen wird.
var _e := {
	groesse = 8.0, staerke = 40.0, glattstaerke = 50.0, eckig = false, umkehren = false, glaetten = false, gerade = false, winkel = false,
	boden = 1, stufe = 2.0, begrenzt = false, form = "", stempelt = true, stempel_hoehe = 6.0, form_drehung = 0.0, form_wuerfelt = false,
	neigung = false, neigung_von = 0.0, neigung_bis = 30.0, hoehe_fest = false, feste_hoehe = 0.0, nimmt_hoehe = false,
	hang = 0, unruhe = 40.0, hang_uebergang = 2.0, strasse_ebnen = true, strasse_ungenau = 0.0, auch_boden = false,
	tiefe_modus = 0, tiefe = 1.5, tiefe_von = 1.0, tiefe_bis = 3.0, schwankung = 25.0, begehbar = true, stroemung = 1.0, sandufer = true,
	teich = false, teich_klar = true, teich_rand = 0.6, teich_grund = 1,
	foliage = "0", streuen = "", nur_passend = true, typ = 0, abstand = 3.0, reihen = 1, aufkleber = 0, streuung = 0.0,
	farbe = "#b89e4d", seite = 0, uebergang = 10.0, grenzen = false,
	finger = false, druck = true, objekte = true, namen = true, objekt_dreht = false, linien = 0.0, rasten = false,
	gras_modell = -1, modell_dichte = 5.0, modell_hoehe = 0.5, modell_breite = 100.0,
	gras_halme = TerrainDaten.GRAS_HALME, gras_bueschel = TerrainDaten.GRAS_BUESCHEL, gras_hoehe = TerrainDaten.GRAS_HOEHE, gras_breite = TerrainDaten.GRAS_BREITE,
	baum_groesse = 100.0, baum_drehung = 0.0, baum_wuerfelt = true,
	flaeche = false, gleichseitig = false, flaechen_hoehe = 2.0, flaechen_rand = 3.0,
}
var _haenge: Haenge ## Die Abhaenge der gewaehlten Karte, nur beim Werkzeug dafuer.
var _haenge_stand := []
var _hang_nr := -1
var _baum_modell := 0 ## Modell und Groesse des naechsten Baums, siehe _wuerfle_baum().
var _baum_faktor := 1.0
var _toenungsform: Image

var _zeiger := {} ## Nummer des Zeigers -> { art, ort, taste, ruht }. "ort" geht von 0 bis 1 ueber das Bild.
var _maler := -1 ## Dieser Zeiger malt gerade.
var _tut := Tut.MALT
var _ort := Vector2.INF ## Wie alle Orte hier in gemeinsamen Koordinaten, siehe web_welt.gd.
var _strecke := PackedVector2Array() ## Wo der Stift seit _zuletzt war. Haengt der Editor, sind das viele Punkte auf einmal.
var _stift := Vector2.INF ## Wo im Bild er zuletzt gezaehlt hat.
var _zuletzt := Vector2.INF
var _ansatz := Vector2.ZERO ## Dort hat der Strich begonnen.
var _druck := 1.0
var _umgekehrt := false ## Gilt fuer den laufenden Strich.
var _glatt := false
var _start_hoehe := 0.0
var _naechste_vorschau := 0
var _pfad := PackedVector2Array() ## Verlauf einer Linie, die gerade gezogen wird.
var _gerade := false
var _winkel := false
var _band_neu := false
var _ueberzogen := 0 ## So viele Punkte von _pfad liegen beim Malen von See und Meer schon unter dem blauen Ueberzug.
var _farbe_bleibt := false ## Das Becken ist fertig, das Wasser folgt in den naechsten Bildern. So lange bleibt der Ueberzug.
var _linie_fertig := false ## Losgelassen, gerechnet wird im naechsten Bild. Bis dahin ist die ganze Spur zu sehen.
var _linie_gezeigt := false ## Sie steht schon im Bild, es fehlt nur die Nacharbeit.
var _kleber_offen: Array[Dictionary] = [] ## Teile eines Schritts, denen die Aufkleber erst im naechsten Bild folgen. Auf Mauern dauert das Abtasten.
var _rueckstand := PackedStringArray() ## Nachrichten, die erst danach an der Reihe sind.
var _treffer := {} ## Flaeche unter dem Zeiger beim Bekleben, mit ihrer Karte als "welt".
var _letzter_treffer := {}
var _form_textur: ImageTexture
var _form_fuer := []

var _objekte := Objekte.new() ## Was in Godot sonst noch in der Szene steht.
var _gesendete_objekte := []

## Jeder Schritt ist { teile }, je geaenderter Karte { welt, vorher, nachher }. Ein verschobenes Objekt steht als "objekt" dabei.
var _zurueck: Array[Dictionary] = []
var _vor: Array[Dictionary] = []

var _ziel := Vector3.ZERO ## Um diesen Punkt dreht sich die Kamera.
var _gier := 0.6
var _neigung := 0.8
var _abstand := 70.0

var _godot := {} ## Kommen die Karten aus Godot: { verzeichnis }, sonst leer.
var _ungesendet := false
var _laedt := false: ## Es wird noch vorbereitet, siehe web_vorwaermen.gd. Das soll so schnell gehen, wie es kann.
	set(wert):
		_laedt = wert
		RenderingServer.render_loop_enabled = true
		_aktiv_um = Time.get_ticks_usec()
var _aktiv_um := 0 ## Wann zuletzt etwas eingegeben wurde, in Mikrosekunden.
var _grenze := BILDER ## So viele Bilder je Sekunde sind es gerade, siehe RUHE.
var _faellig := 0 ## Wann das naechste Bild gezeichnet wird, in Mikrosekunden.
var _gezeichnet := 0 ## So viele Bilder in dieser Sekunde.
var _sekunde := 0
var _bilder_je_sekunde := 0
var _alte_fassung: Array[Dictionary] = [] ## Nicht gesendete Karten, ueber die noch zu entscheiden ist.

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
	t.meer_spaeter = true
	t.boden_shader = 2 # Der volle ist fuer Tablets zu langsam, und im Browser waehlt das Terrain ihn nicht von selbst ab.
	_w = Welt.new()
	_w.terrain = t
	_welten = [_w]
	if OS.has_feature("web"):
		_web = JavaScriptBridge.get_interface("terrainWeb")
	if _web:
		var paket := String(_web.paket())
		if paket:
			_ankunft = _nimm_paket(Marshalls.base64_to_raw(paket))
	if _ankunft and not t.alles_bereit: # In der App erst, wenn die Modelle vorbereitet sind.
		t.daten = _ankunft[0].daten
	t.aussehen = _katalog.aussehen


func _ready() -> void:
	if _godot.is_empty() and FileAccess.file_exists(SICHERUNG):
		var alt := _lies_karte(SICHERUNG)
		if alt:
			_terrain.daten = alt
	_ebene = CanvasLayer.new()
	add_child(_ebene)
	_objekte.hoehe_bei = _hoehe_bei
	_objekte.kamera = _kamera
	add_child(_objekte)
	_ebene.add_child(_objekte.griffe)
	if _web:
		var dichte := float(JavaScriptBridge.eval("window.devicePixelRatio || 1", true)) if OS.has_feature("web") else DisplayServer.screen_get_scale()
		_skala = dichte
		_objekte.skala = dichte
		# Hochaufgeloeste Tablets muessten sonst bis zu viermal so viele Bildpunkte rechnen.
		get_viewport().scaling_3d_scale = clampf(1.4 / dichte, 0.5, 1.0)
		_schaerfe_min = minf(0.8 / dichte, 1.0)
	if _terrain.alles_bereit:
		_laedt = true
		await Vorwaermen.bereite_modelle_vor(_terrain, _katalog, _melde_fortschritt)
	_stelle_auf(_ankunft)
	_ankunft = []
	if _welten.size() > 1:
		_zeige_alles()
	else:
		_stelle_kamera()
	if _web:
		await Vorwaermen.laufe(_kamera, _katalog, _terrain, _melde_fortschritt, _objekte.meshes())
		_laedt = false
		_web.bereit(_katalog.als_json(), _w.name)
		if _godot:
			_web.ungesendet(_ungesendet)
			if _alte_fassung:
				_web.frage_fassung()
	_melde_zustand()
	_melde_karten()


func _process(delta: float) -> void:
	if _laedt:
		return
	if _kleber_offen: # Vor allem anderen, denn die naechste Nachricht kann die Karte schon wieder aendern.
		for t in _kleber_offen:
			t.welt.bild.aktualisiere(_wo_boden(t.welt, t.nachher), wo_objekte(t.vorher, t.nachher))
		_kleber_offen = []
	if _linie_fertig:
		if _linie_gezeigt:
			_beende_strich()
		else:
			_zeige_linie()
	if _web:
		_rueckstand.append_array(String(_web.nimm()).split("\n", false))
		if _rueckstand or _maler >= 0:
			_aktiv_um = Time.get_ticks_usec()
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
	if _maler < 0 and not _linie_fertig: # Solange gemalt wird, hat der Strich Vorrang.
		var offen := false
		for w in _welten:
			if w.terrain.hole_meer_nach():
				offen = true
				break
		if _farbe_bleibt and not offen:
			_entferne_band()
	if _sichern_in > 0.0 and _maler < 0:
		_sichern_in -= delta
		if _sichern_in <= 0.0:
			if _godot.is_empty():
				ResourceSaver.save(_terrain.daten, SICHERUNG, ResourceSaver.FLAG_COMPRESS)
			else:
				_schreibe(UNGESENDET, _antwort())
	if _ist_bild_faellig(Time.get_ticks_usec()) and _grenze == BILDER:
		_miss_tempo()
	_melden_in -= delta
	if _melden_in <= 0.0:
		_melden_in = 0.2
		_melde_stand()


func _exit_tree() -> void:
	RenderingServer.render_loop_enabled = true


## Schaltet das Zeichnen fuer dieses Bild ein oder aus, so dass im Mittel hoechstens BILDER je Sekunde herauskommen und in
## Ruhe weniger. Engine.max_fps taugt dafuer nicht: Es legt auf dem iPad den Hauptthread schlafen, auf dem auch die Oberflaeche
## laeuft, und Eingaben kaemen erst mit dem naechsten Bild an. So aber wird weiter bei jedem Aufruf nachgesehen.
func _ist_bild_faellig(jetzt: int) -> bool:
	var grenze := BILDER
	for stufe in RUHE:
		if jetzt - _aktiv_um >= stufe.x * 1000000:
			grenze = stufe.y
			break
	if grenze != _grenze:
		if grenze > _grenze: # Aufgewacht, also gleich zeichnen und das Tempo von vorn messen.
			_faellig = 0
			_bild_um = jetzt
			_messung = Vector2.ZERO
		_grenze = grenze
	var takt := 1000000 / grenze
	var ja := jetzt + 4000 >= _faellig # Der Bildschirm trifft den Takt nie ganz genau.
	RenderingServer.render_loop_enabled = ja
	if ja:
		_faellig = maxi(_faellig, jetzt - takt) + takt
		_gezeichnet += 1
	if jetzt - _sekunde >= 1000000:
		_bilder_je_sekunde = roundi(_gezeichnet * 1000000.0 / (jetzt - _sekunde))
		_gezeichnet = 0
		_sekunde = jetzt
	return ja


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

## Ein Stift meldet sich bis zu viermal je Bild, und nach einem Haenger kommt alles auf einmal. Gezogene Linien und Aufkleber
## brauchen jeden Punkt, Pinsel jeden, der ein Stueck weiter ist. Sonst wuerde aus einem Bogen eine Gerade. Bei allem anderen
## zaehlt der letzte.
func _ist_ueberholt(i: int) -> bool:
	if i + 1 >= _rueckstand.size() or not _rueckstand[i].begins_with("z|zieht|"):
		return false
	var nr := _rueckstand[i].get_slice("|", 2)
	if nr.to_int() == _maler and _tut in [Tut.ZIEHT_LINIE, Tut.KLEBT]:
		return false
	if nr.to_int() == _maler and _tut in [Tut.MALT, Tut.ZIEHT_WASSER] and _stift != Vector2.INF:
		var t := _rueckstand[i].split("|")
		if _punkt(Vector2(t[4].to_float(), t[5].to_float())).distance_to(_punkt(_stift)) >= PINSELWEG * _skala:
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
		for w in _welten:
			w.linien.an = _werkzeug == W.LINIE
			w.linien.verbindet = false
			w.bild.zeige_vorschau(null, {}, {})
		_waehle_hang(-1)
		_objekte.an = _werkzeug == W.AUSWAHL
		_melde_objekte()
		if _werkzeug == W.HANGTEXTUR:
			_lies_haenge()
	elif _e.has(was):
		if was == "grenzen" and wert == "1" and not _e.grenzen:
			_gleiche_an()
		match typeof(_e[was]):
			TYPE_BOOL: _e[was] = wert == "1"
			TYPE_INT: _e[was] = wert.to_int()
			TYPE_FLOAT: _e[was] = wert.to_float()
			_: _e[was] = wert
	match was:
		"objekte":
			_objekte.visible = _e.objekte
			_objekte.griffe.queue_redraw()
		"namen":
			_objekte.namen = _e.namen
		"objekt_dreht":
			_objekte.dreht = _e.objekt_dreht
		"linien":
			for w in _welten:
				w.terrain.zeige_hoehenlinien(_e.linien)
		"rasten":
			for w in _welten:
				w.linien.rasten = _e.rasten
			_objekte.rasten = _e.rasten
		"fertig": _melde_tiefe() # Die Bedienleiste hat alles geschickt, was zusammengehoert.
	_zeige_pinsel()


func _befiehl(was: String, wert: String) -> void:
	_beende_alles()
	match was:
		"zurueck":
			if _zurueck:
				var schritt: Dictionary = _zurueck.pop_back()
				_vor.append(schritt)
				_wende_an(schritt, "vorher")
		"vor":
			if _vor:
				var schritt: Dictionary = _vor.pop_back()
				_zurueck.append(schritt)
				_wende_an(schritt, "nachher")
		"neu":
			_tausche_karte(TerrainDaten.neu(wert.to_int() if wert.to_int() in TerrainDaten.GROESSEN else 128))
		"groesse":
			_aendere_groesse(wert.to_int())
		"oeffnen":
			var karte := _lies_inhalt(String(_web.geoeffnet()))
			if karte and _welten.size() > 1 and karte.groesse != _terrain.daten.groesse:
				_hinweis("Neben den anderen Karten passt hier nur eine mit %d × %d m. Diese hat %d × %d m." % [_terrain.daten.groesse, _terrain.daten.groesse, karte.groesse, karte.groesse])
			elif karte:
				_tausche_karte(karte)
		"export":
			_exportiere()
		"senden":
			for w in _welten:
				w.gesendet_bei = w.striche
			_gesendete_objekte = _objekte.bewegte()
			_web.an_godot(Marshalls.raw_to_base64(_antwort()))
		"gesendet":
			_ist_gesendet(wert)
		"geholt":
			var karten := _nimm_paket(Marshalls.base64_to_raw(String(_web.paket())), false)
			if karten:
				_nimm_geholte(karten)
		"objekt": # Aus der Liste gewaehlt: gleich hinsehen.
			_objekte.waehle(clampi(wert.to_int(), -1, _objekte.liste.size() - 1))
			if _objekte.nr >= 0:
				_ziel = _objekte.liste[_objekte.nr].lage * (_objekte.liste[_objekte.nr].box as AABB).get_center()
				_abstand = clampf((_objekte.liste[_objekte.nr].box as AABB).size.length() * 6.0, 8.0, 80.0)
				_stelle_kamera()
			_melde_objekte()
		"objekt_zurueck": # Dorthin, wo es in Godot steht.
			if _objekte.nr >= 0:
				_setze_objekt(_objekte.liste[_objekte.nr].vorher)
		"objekt_boden":
			if _objekte.nr >= 0:
				_setze_objekt(_objekte.auf_dem_boden())
		"alte_fassung":
			_nimm_alte_fassung()
		"kamera":
			_zeige_alles()
		"karte":
			_waehle_welt(_welten[clampi(wert.to_int(), 0, _welten.size() - 1)])
			_zeige_feld(_w.flaeche())
		"karte_sichtbar":
			_schalte_karte(_welten[clampi(wert.get_slice("|", 0).to_int(), 0, _welten.size() - 1)], wert.ends_with("|1"))
		"angleichen":
			_web.angeglichen(_gleiche_an())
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
		"hang":
			_waehle_hang(wert.to_int())
		"hangtextur":
			_setze_hangtextur(wert.to_int())
		"verbinden":
			_linien.verbindet = wert == "1" and _linien.nr >= 0
			_melde_linie()
		"linie_weg":
			_linien.setze(null)
		"loesen":
			_linien.loese()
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
				if _tut in [Tut.ZIEHT_LINIE, Tut.ZIEHT_WASSER]:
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
	if _werkzeug == W.AUSWAHL:
		var da := _objekte.greife(_punkt(bild))
		_melde_objekte()
		if not da:
			return false
		_maler = nr
		_tut = Tut.ZIEHT_OBJEKT
		return true
	if _werkzeug == W.LINIE:
		if not _greife_linie(_punkt(bild)):
			return false
		_maler = nr
		_tut = Tut.ZIEHT_PUNKT
		return true
	if _werkzeug == W.AUFKLEBER:
		if _treffer.is_empty() or _katalog.aufkleber.is_empty():
			return false
		_waehle_welt(_treffer.welt)
		_maler = nr
		_tut = Tut.KLEBT
		_umgekehrt = umkehren
		_glatt = false
		_letzter_treffer = {}
		_klebe()
		return true
	if _ort == Vector2.INF:
		return false
	if _e.nimmt_hoehe:
		_e.nimmt_hoehe = false
		_e.hoehe_fest = true
		_e.feste_hoehe = snappedf(_unter.terrain.daten.hoehe_bei(_unter.lokal(_ort)), 0.05)
		_web.hoehe_genommen(_e.feste_hoehe)
		_zeiger[nr].ruht = true
		return true
	_waehle_welt(_unter)
	if _werkzeug == W.HANGTEXTUR:
		_lies_haenge()
		_waehle_hang(_haenge.bei(_w.lokal(_ort)))
		_zeiger[nr].ruht = true
		return true
	if _farbe_bleibt:
		_entferne_band()
	_maler = nr
	_druck = druck
	_umgekehrt = umkehren
	_glatt = _kann_glaetten() and (strg or _e.glaetten)
	_start_hoehe = _hoehe_bei(_ort)
	_ansatz = _ort
	if (_stempelt() and not _glatt) or _werkzeug == W.BAUM:
		_tut = Tut.STEMPELT # Gesetzt wird beim Loslassen. So laesst sich auch ohne Maus vorher sehen, was entsteht.
		_zeige_pinsel()
		return true
	if _zieht_flaeche():
		_tut = Tut.ZIEHT_FLAECHE # Gefuellt wird erst beim Loslassen.
		_zeige_pinsel()
		return true
	_beginne_auf(_w)
	_zuletzt = _ort
	_strecke.clear()
	_stift = bild
	_naechste_vorschau = 0
	if Pinsel.ist_linie(_pinsel.werkzeug):
		_tut = Tut.ZIEHT_LINIE
		_pfad = PackedVector2Array([_ort])
		_gerade = strg or _e.gerade or _e.winkel or _werkzeug == W.RAMPE
		_winkel = _e.winkel or (strg and umschalt)
		_band_neu = true
	elif _pinsel.werkzeug in [W.SEE, W.MEER]:
		_tut = Tut.ZIEHT_WASSER # Becken, Ufer und Wasser entstehen erst beim Loslassen, bis dahin liegt Farbe auf dem Boden.
		_pfad = PackedVector2Array([_ort])
		_ueberzogen = 0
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
		Tut.ZIEHT_OBJEKT:
			_objekte.ziehe(_punkt(bild), _feld().grow(Objekte.RAND))
		Tut.KLEBT:
			_finde_ort(bild)
			_klebe()
		Tut.ZIEHT_FLAECHE:
			_finde_ort(bild)
			if _e.gleichseitig:
				var ab := _ort - _ansatz
				var weit := maxf(absf(ab.x), absf(ab.y))
				_ort = _ansatz + Vector2(weit if ab.x >= 0.0 else -weit, weit if ab.y >= 0.0 else -weit)
			_zeige_pinsel()
		Tut.ZIEHT_LINIE:
			_finde_ort(bild)
			if _pfad[-1].distance_to(_ort) > 0.2:
				_pfad.append(_ort)
			if _winkel:
				var ab := _ort - _pfad[0]
				_ort = _pfad[0] + Vector2.from_angle(snappedf(ab.angle(), PI / 4.0)) * ab.length()
			_band_neu = true # Damit wandert auch der Pinselkreis, einmal je Bild.
		Tut.ZIEHT_WASSER:
			_finde_ort(bild)
			_stift = bild
			if _pfad[-1].distance_to(_ort) > 0.2:
				_pfad.append(_ort)
			_band_neu = true
		_:
			_finde_ort(bild)
			if _tut == Tut.MALT and _maler >= 0:
				_stift = bild
				_strecke.append(_ort)
			_zeige_pinsel()


func _punkt(bild: Vector2) -> Vector2:
	return bild * get_viewport().get_visible_rect().size


func _strahl(bild: Vector2) -> Array[Vector3]:
	return [_kamera.project_ray_origin(_punkt(bild)), _kamera.project_ray_normal(_punkt(bild))]


func _finde_ort(bild: Vector2) -> void:
	var s := _strahl(bild)
	var klebt := _werkzeug == W.AUFKLEBER
	# Waehrend eines Strichs zaehlt der Boden von vorher, sonst wandert der Pinsel dem Boden hinterher, den er anhebt.
	var strich := _maler >= 0 and _tut in [Tut.MALT, Tut.ZIEHT_LINIE, Tut.ZIEHT_WASSER]
	var naechste := INF
	var hier := Vector2.INF
	if klebt:
		_treffer = {}
	for w in _sichtbare():
		var start := s[0] - w.ort
		var ort: Vector3
		var t := {}
		if klebt:
			t = w.terrain._aufkleber.taste_ab(start, s[1])
			if t.is_empty():
				continue
			ort = t.ort
		else:
			ort = w.pinsel.strahl(start, s[1]) if strich and w.malt else w.terrain.daten.strahl(start, s[1])
			if ort == Vector3.INF:
				continue
		if start.distance_to(ort) < naechste:
			naechste = start.distance_to(ort)
			hier = w.gemeinsam(Vector2(ort.x, ort.z))
			_unter = w
			if klebt:
				_treffer = t
				_treffer.welt = w
	if hier != Vector2.INF or _maler < 0 or klebt:
		_ort = hier


func _zeige_pinsel(umschalt := false, strg := false) -> void:
	var zieht_auf := _maler >= 0 and _tut == Tut.ZIEHT_FLAECHE
	var halb := ((_ort - _ansatz) * 0.5).abs().max(Vector2.ONE * 0.1) if zieht_auf else Vector2.ZERO
	var malt := _maler >= 0
	var weg: bool = _umgekehrt if malt else umschalt != _e.umkehren
	var glatt: bool = _glatt if malt else _kann_glaetten() and (strg or _e.glaetten)
	var frei := _ort != Vector2.INF
	_zeige_form(frei and _stempelform() != null and not glatt and (not malt or _tut == Tut.STEMPELT), weg)
	if _werkzeug == W.AUFKLEBER:
		_zeige_naechsten_aufkleber(weg)
	if _zeige_baum(weg):
		return
	var farbe := FARBE_GLATT if glatt else (FARBE_WEG if weg or _werkzeug == W.RADIERER else FARBE)
	for w in _sichtbare(): # Der Kreis laeuft ueber die Grenze weiter.
		if not frei or _werkzeug in [W.LINIE, W.ANSCHLUSS, W.AUFKLEBER, W.AUSWAHL]:
			w.terrain.zeige_pinsel(Vector2.ZERO, 0.0, false, FARBE)
		elif _e.nimmt_hoehe or _werkzeug == W.HANGTEXTUR:
			w.terrain.zeige_pinsel(w.lokal(_ort), 0.25, false, FARBE)
		elif zieht_auf:
			w.terrain.zeige_pinsel(w.lokal((_ort + _ansatz) * 0.5), minf(halb.x, halb.y), _e.eckig, farbe, _neigungsbereich(), halb)
		elif _zieht_flaeche():
			w.terrain.zeige_pinsel(w.lokal(_ort), 0.25, _e.eckig, farbe)
		else:
			w.terrain.zeige_pinsel(w.lokal(_ort), _radius(), _e.eckig and _hat_ecken(), farbe, _neigungsbereich() if not glatt else Vector2(0.0, 90.0))


## Zeigt den Baum, der als Naechstes gesetzt wird, oder den, der verschwindet. Liefert false bei anderen Werkzeugen.
func _zeige_baum(weg: bool) -> bool:
	var hier := _welt_bei(_ort) if _werkzeug == W.BAUM and _ort != Vector2.INF else null
	for w in _welten:
		if w != hier or weg:
			w.terrain.zeige_objekt(null)
		if hier and w != hier:
			w.terrain.zeige_pinsel(Vector2.ZERO, 0.0, false, FARBE)
	if hier == null:
		return false
	var ort := hier.lokal(_ort)
	if not weg:
		_stelle_pinsel_ein(false, hier.pinsel)
		hier.terrain.zeige_objekt(hier.pinsel.typ, ort, hier.pinsel.setz_drehung, hier.pinsel.setz_skala, _baum_modell)
		hier.terrain.zeige_pinsel(ort, 0.25, false, FARBE)
		return true
	var d := hier.terrain.daten
	var stelle := Pinsel.naechster_baum(d, ort)
	if stelle.x >= 0:
		ort = Vector2(d.objekte[stelle.x][stelle.y], d.objekte[stelle.x][stelle.y + 1])
	hier.terrain.zeige_pinsel(ort, 1.0 if stelle.x >= 0 else 0.25, false, FARBE_WEG)
	return true


func _baum_skala() -> float:
	return _e.baum_groesse / 100.0 * (_baum_faktor if _e.baum_wuerfelt else 1.0)


func _wuerfle_baum(typ: TerrainObjektTyp) -> void:
	if not _e.baum_wuerfelt or typ == null:
		return
	_baum_modell = randi() % 10000
	_baum_faktor = randf_range(typ.skala_min, typ.skala_max)
	_e.baum_drehung = float(randi_range(0, 359))
	if _web:
		_web.wert("baum_drehung", _e.baum_drehung)


func _zeige_form(an: bool, umkehren: bool) -> void:
	if an:
		var fuer := [_stempelform(), _radius()]
		if _form_fuer != fuer:
			_form_fuer = fuer
			_form_textur = ImageTexture.create_from_image(Pinselform.fuer_radius(fuer[0], fuer[1]))
	var hoch := (_werkzeug == W.HOEHER) != umkehren
	for w in _sichtbare():
		if an and w.flaeche().grow(_radius()).has_point(_ort):
			w.terrain.zeige_form(w.lokal(_ort), _radius(), _form_textur, deg_to_rad(_e.form_drehung), _e.stempel_hoehe if hoch and _e.stempelt else 0.0,
					_hoehe_bei(_ort) - w.ort.y if _e.begrenzt else INF, FARBE if hoch else FARBE_WEG)
		else:
			w.terrain.zeige_form(Vector2.ZERO, 0.0, null)


func _zeige_naechsten_aufkleber(weg: bool) -> void:
	var welt: Welt = _treffer.get("welt")
	for w in _welten:
		if w != welt or _katalog.aufkleber.is_empty() or _maler >= 0:
			w.bild.zeige_vorschau(null, {}, {})
	if welt == null or _katalog.aufkleber.is_empty() or _maler >= 0:
		return
	var p := welt.pinsel
	_stelle_pinsel_ein(false, p)
	var a := p.naechster_aufkleber
	if a.is_empty() or a.get("typ") != p.aufkleber_typ or a.get("basis") != p.radius:
		p.wuerfle_aufkleber()
		a = p.naechster_aufkleber
		a.typ = p.aufkleber_typ
		a.basis = p.radius
	welt.bild.zeige_vorschau(p.aufkleber_typ, a, _treffer, weg)

#endregion

#region Einstellungen

func _radius() -> float:
	return clampf(_e.groesse, 0.1, 100.0) * 0.5 if _e.groesse > 0.0 else KEIN_REGLER


func _stempelform() -> Image:
	return _katalog.formen.get(_e.form) if _werkzeug in [W.HOEHER, W.TIEFER] else null


func _stempelt() -> bool:
	return _stempelform() != null and _e.stempelt


func _kann_glaetten() -> bool:
	return not _zieht_flaeche() and _werkzeug in [W.HOEHER, W.TIEFER, W.GLAETTEN, W.EBNEN, W.PLATEAU, W.SEE, W.MEER, W.HANG]


## Zieht das Werkzeug eine Flaeche auf, statt zu malen?
func _zieht_flaeche() -> bool:
	return _e.flaeche and _werkzeug in Pinsel.FLAECHEN and _stempelform() == null


func _hat_ecken() -> bool:
	return _stempelform() == null and _werkzeug in [W.HOEHER, W.TIEFER, W.EBNEN, W.PLATEAU, W.BODEN, W.GRAS, W.RADIERER, W.SEE, W.MEER, W.FOLIAGE, W.TOENUNG]


func _neigungsbereich() -> Vector2:
	return Vector2(_e.neigung_von, _e.neigung_bis) if _e.neigung and _werkzeug in [W.BODEN, W.TOENUNG] else Vector2(0.0, 90.0)


## Uebertraegt alle Einstellungen auf den Pinsel, wie stelle_ein() in leiste.gd.
func _stelle_pinsel_ein(glaetten: bool, p := _pinsel) -> void:
	p.werkzeug = ((W.UFER if _werkzeug in [W.SEE, W.MEER] else W.GLAETTEN) if glaetten else (W.REIHE if _werkzeug in REIHEN else _werkzeug)) as Pinsel.Werkzeug
	p.radius = _radius()
	p.staerke = clampf((1.0 if p.werkzeug == W.UFER and glaetten else (_e.glattstaerke if glaetten else _e.staerke) / 100.0), 0.01, 1.0)
	p.eckig = _e.eckig and (_hat_ecken() or _zieht_flaeche())
	p.boden = _e.boden
	p.stufe = _e.stufe
	p.begrenzt = _e.begrenzt
	p.form = _stempelform()
	p.form_drehung = deg_to_rad(_e.form_drehung)
	p.stempel_hoehe = _e.flaechen_hoehe if _zieht_flaeche() else (_e.stempel_hoehe if _e.stempelt else 0.0)
	p.flaechen_rand = _e.flaechen_rand
	var bereich := _neigungsbereich()
	p.neigung_von = bereich.x
	p.neigung_bis = bereich.y
	p.feste_hoehe = _e.feste_hoehe if _e.hoehe_fest else NAN
	p.hang = _e.hang
	p.fels_ab = _fels_ab()
	p.unruhe = _e.unruhe / 100.0
	p.hang_uebergang = _e.hang_uebergang
	p.strasse_ebnen = _e.strasse_ebnen
	p.ungenau = _e.strasse_ungenau / 100.0
	p.gras_halme = _e.gras_halme
	p.gras_bueschel = _e.gras_bueschel
	p.gras_hoehe = _e.gras_hoehe
	p.gras_breite = _e.gras_breite
	p.gras_typ = _katalog.gras[_e.gras_modell] if _e.gras_modell >= 0 and _e.gras_modell < _katalog.gras.size() else null
	if p.gras_typ:
		p.gras_halme = 1.0
		p.gras_bueschel = _e.modell_dichte
		p.gras_hoehe = _e.modell_hoehe
		p.gras_breite = _e.modell_breite / 10.0
	p.setz_drehung = deg_to_rad(_e.baum_drehung)
	p.setz_skala = _baum_skala()
	p.setz_modell = _baum_modell
	p.auch_boden = _e.auch_boden
	p.tiefe_modus = _e.tiefe_modus
	p.tiefe = _e.tiefe
	p.tiefe_von = _e.tiefe_von
	p.tiefe_bis = _e.tiefe_bis
	p.schwankung = _e.schwankung / 100.0
	p.ufer_begehbar = _e.begehbar
	p.stroemung = _e.stroemung
	p.sandufer = _e.sandufer
	p.teich = _e.teich and _werkzeug == W.SEE
	p.teich_klar = _e.teich_klar
	p.teich_rand = _e.teich_rand
	p.teich_grund = _e.teich_grund
	p.foliage_typen.assign(_gewaehlte(_katalog.foliage, _e.foliage))
	p.streu_typen.assign(_gewaehlte(_katalog.objekte, _e.streuen))
	p.nur_passend = _e.nur_passend
	p.toenfarbe = Color(_e.farbe)
	p.form_bild = _toenungsform
	p.aufkleber_typ = _katalog.aufkleber[clampi(_e.aufkleber, 0, _katalog.aufkleber.size() - 1)] if _katalog.aufkleber else null
	p.streuung = _e.streuung
	p.typ = _katalog.objekte[_e.typ] if _e.typ >= 0 and _e.typ < _katalog.objekte.size() else null # -1: Zu diesem Werkzeug gibt es keinen.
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
	var ist_teich: bool = _e.teich and _werkzeug == W.SEE
	var breite := Pinsel.noetige_breite(tief, art, _e.begehbar and not ist_teich, _e.teich_rand if ist_teich else Pinsel.UFER)
	var schmal: bool = _werkzeug == W.FLUSS and _e.groesse < breite
	_web.tiefe("Für %s m Tiefe mindestens %d m breit malen.%s" % [String.num(tief, 1).trim_suffix(".0").replace(".", ","), ceili(breite), " Der Fluss ist gerade schmaler und wird flacher." if schmal else ""], schmal)

#endregion

#region Malen

func _male_weiter(dt: float) -> void:
	if _strecke.is_empty() or _strecke[-1] != _ort:
		_strecke.append(_ort)
	var orte := _schritte_entlang(_zuletzt, _strecke)
	_strecke.clear()
	if orte.is_empty() and Pinsel.wirkt_dauernd(_pinsel.werkzeug, _pinsel.hang):
		orte.append(_ort)
	_zuletzt = _ort
	_tupfe(orte, dt)


## Wo der Pinsel ansetzt, wenn er von "start" aus diese Strecke abfaehrt: in gleichen Schritten, der letzte genau am Ende.
func _schritte_entlang(start: Vector2, strecke: PackedVector2Array) -> PackedVector2Array:
	var orte := PackedVector2Array()
	var lang := 0.0
	var von := start
	for p in strecke:
		lang += von.distance_to(p)
		von = p
	var schritte := ceili(lang / maxf(_pinsel.radius * 0.35, 0.25))
	var da := 0.0
	von = start
	for p in strecke:
		var stueck := von.distance_to(p)
		while orte.size() < schritte - 1 and lang * (orte.size() + 1.0) / schritte <= da + stueck:
			orte.append(von.lerp(p, (lang * (orte.size() + 1.0) / schritte - da) / stueck))
		da += stueck
		von = p
	if schritte:
		orte.append(strecke[-1])
	return orte


## Malt See oder Meer den ganzen gezogenen Weg entlang.
func _male_wasser() -> void:
	_tupfe_einmal(_pfad[0], 0.033)
	for ort in _schritte_entlang(_pfad[0], _pfad.slice(1)):
		_tupfe_einmal(ort, 0.033)


## Laesst den laufenden Strich auch auf dieser Karte malen. Alle folgen der Hoehe, an der er begonnen hat.
func _beginne_auf(w: Welt) -> void:
	_stelle_pinsel_ein(_glatt, w.pinsel)
	w.pinsel.umkehren = _umgekehrt
	w.pinsel.taster = w.terrain._aufkleber.taste_ab
	w.pinsel.beginne(w.terrain.daten, w.lokal(_ansatz))
	if w != _w:
		w.pinsel.folge(_pinsel, _w.ort.y - w.ort.y)
	elif _werkzeug == W.MEER and _terrain.daten.meeresspiegel() == TerrainDaten.KEIN_WASSER and _terrain.daten.wasser_bei(w.lokal(_ansatz)) == TerrainDaten.KEIN_WASSER:
		for andere in _sichtbare(): # Das Meer nebenan geht hier gleich hoch weiter.
			var spiegel := andere.terrain.daten.meeresspiegel()
			if spiegel > TerrainDaten.KEIN_WASSER:
				w.pinsel._ziel_hoehe = spiegel + andere.ort.y - w.ort.y
	w.offen = Rect2i()
	w.offen_ebenen = 0
	w.malt = true


## Malt mit allen Karten, die der Pinsel an diesem Ort erreicht.
func _tupfe_einmal(ort: Vector2, dt: float) -> void:
	for w in _sichtbare():
		if not w.malt:
			if not w.flaeche().grow(_pinsel.radius + RAND_WEITE).has_point(ort):
				continue
			_beginne_auf(w)
		w.pinsel.staerke = _pinsel.staerke
		var r := w.pinsel.tupfe(w.lokal(ort), dt)
		if r.has_area():
			w.offen = w.offen.merge(r) if w.offen.has_area() else r
			w.offen_ebenen |= w.pinsel.tupfer_ebenen


func _tupfe(orte: PackedVector2Array, dt: float) -> void:
	if Pinsel.wirkt_dauernd(_pinsel.werkzeug, _pinsel.hang) and _e.druck and _zeiger[_maler].art == "pen":
		_pinsel.staerke = (_e.glattstaerke if _glatt else _e.staerke) / 100.0 * lerpf(0.15, 1.6, _druck)
	for ort in orte:
		_tupfe_einmal(ort, dt / orte.size())
	# Dauert die Vorschau laenger, seltener zeichnen, damit der Pinsel fluessig bleibt.
	var jetzt := Time.get_ticks_usec()
	if jetzt < _naechste_vorschau or not _welten.any(func(w: Welt) -> bool: return w.malt and w.offen_ebenen != 0):
		return
	for w in _welten:
		if w.malt and w.offen_ebenen:
			w.terrain.vorschau(w.offen, w.offen_ebenen)
			if w.offen_ebenen & TerrainDaten.Ebene.AUFKLEBER:
				w.bild.aktualisiere()
			w.offen = Rect2i()
			w.offen_ebenen = 0
	var ende := Time.get_ticks_usec()
	_naechste_vorschau = ende + (ende - jetzt) * 2


func _klebe() -> void:
	if _treffer.is_empty():
		return
	var w: Welt = _treffer.welt
	if not w.malt:
		_ansatz = w.gemeinsam(Vector2(_treffer.ort.x, _treffer.ort.z))
		_beginne_auf(w)
	var p := w.pinsel
	var typ := p.aufkleber_typ
	var hier := { ort = _treffer.ort + w.ort }
	var vorher := p.ebenen
	p.ebenen = 0
	if _umgekehrt:
		p.reisse_ab(_treffer.ort, p.radius + 0.2, typ)
	else:
		var weg: Vector3 = hier.ort - _letzter_treffer.ort if _letzter_treffer else Vector3.ZERO
		var weite := p.radius * 2.0 * typ.abstand
		if p.streuung > 0.0:
			weite = minf(weite, maxf(p.streuung * 0.3, 0.1)) # Dichter ansetzen, damit die Flaeche sich fuellt.
		elif _letzter_treffer.is_empty() and typ.folgt_strich:
			_letzter_treffer = hier # Erst mit der Bewegung steht die Richtung fest.
			p.ebenen = vorher
			return
		if _letzter_treffer.is_empty() or weg.length() >= weite:
			if p.klebe(_treffer, weg) or p.streuung > 0.0:
				_letzter_treffer = hier
	if p.ebenen:
		w.bild.aktualisiere()
	p.ebenen |= vorher


func _beende_alles() -> void:
	if _maler >= 0:
		_beende_strich()


## Zeigt eine losgelassene Linie, so frueh es geht. Rueckgaengig, das Flussnetz und die Umgebung folgen ein Bild spaeter.
func _zeige_linie() -> void:
	_linie_gezeigt = true
	if _tut == Tut.ZIEHT_WASSER: # Zu sehen ist es erst nach der Nacharbeit, bis dahin bleibt die Farbe liegen.
		_male_wasser()
		return
	_ziehe_linie(true)
	for w in _welten:
		if w.malt:
			w.terrain.vorschau(w.pinsel.bereich, w.pinsel.ebenen)
	_entferne_band()


## Zeichnet die gezogene Linie auf jede Karte, ueber die sie laeuft. Jede bekommt sie ganz und sieht dabei auch das Gelaende
## der anderen, sonst laege eine Strasse an der Grenze verschieden hoch oder ein Fluss floesse aufeinander zu.
func _ziehe_linie(netz_spaeter := false) -> void:
	var pfad := _linie()
	var um := Rect2(pfad[0], Vector2.ZERO)
	for p in pfad:
		um = um.expand(p)
	var dabei: Array[Welt] = [_w]
	for w in _sichtbare():
		if w != _w and w.flaeche().grow(_pinsel.radius + RAND_WEITE).intersects(um, true):
			_beginne_auf(w)
			dabei.append(w)
	if _pinsel.werkzeug == W.REIHE and _pinsel.typ and _pinsel.typ.art == TerrainObjektTyp.Art.KETTE:
		for w in dabei:
			pfad = w.pfad_gemeinsam(w.pinsel._schliesse_reihe_an(w.pfad_lokal(pfad)))
	for w in dabei:
		w.pinsel.umgebung = _umgebung.bind(w) if dabei.size() > 1 else Callable()
	_verankere(pfad, dabei)
	for w in dabei:
		w.pinsel.netz_spaeter = netz_spaeter
		w.pinsel.linie(w.pfad_lokal(pfad))
		w.pinsel.netz_spaeter = false


## Laesst Anfang und Ende an einer vorhandenen Linie derselben Art einrasten.
func _verankere(pfad: PackedVector2Array, dabei: Array[Welt]) -> void:
	var art: int = { W.FLUSS: TerrainLinie.Art.FLUSS, W.STRASSE: TerrainLinie.Art.STRASSE, W.REIHE: TerrainLinie.Art.REIHE }.get(_pinsel.werkzeug, -1)
	for w in dabei:
		w.pinsel.partner.clear()
		w.pinsel.feste_enden = Vector2i.ZERO
		w.pinsel.anschluesse = [{}, {}]
	if art < 0 or pfad.size() < 2 or (art == TerrainLinie.Art.REIHE and (_pinsel.typ == null or _pinsel.typ.art != TerrainObjektTyp.Art.KETTE)):
		return
	var davor := Vector2.INF
	for ende in 2:
		for w in dabei:
			if not w.enthaelt(pfad[-ende]):
				continue
			var a := Linien.anschluss_bei(w.terrain.daten, w.lokal(pfad[-ende]), art, _pinsel.typ)
			if a and w.gemeinsam(a.ort).distance_to(davor) > 1.0:
				davor = w.gemeinsam(a.ort)
				pfad[-ende] = davor
				w.pinsel.anschluesse[ende] = a
				break


## Hoehe und Wasserspiegel neben einer Karte, wie sie vor dem Strich waren, gesehen von dieser Karte aus.
func _umgebung(ort: Vector2, von: Welt) -> Vector2:
	var p := von.gemeinsam(ort)
	for w in _welten:
		if w.malt and w != von and w.enthaelt(p):
			var hier := w.pinsel.vorher_bei(w.lokal(p))
			var ab := w.ort.y - von.ort.y
			return Vector2(hier.x + ab, hier.y + ab if hier.y > TerrainDaten.KEIN_WASSER else hier.y)
	return Vector2(von.terrain.daten.hoehe_bei(ort), TerrainDaten.KEIN_WASSER)


func _beende_strich() -> void:
	_linie_fertig = false
	var gezeigt := _linie_gezeigt
	_linie_gezeigt = false
	match _tut:
		Tut.ZIEHT_PUNKT:
			_maler = -1
			_linien.lege_ab()
			return
		Tut.ZIEHT_OBJEKT:
			_maler = -1
			var schritt := _objekte.lege_ab()
			if schritt:
				_merke_schritt({ teile = [], objekt = schritt })
				_geaendert([])
			_melde_objekte()
			return
		Tut.STEMPELT:
			_maler = -1
			_ansatz = _ort
			if _werkzeug == W.BAUM: # Nur auf der Karte, auf der er steht.
				_waehle_welt(_welt_bei(_ort))
				_beginne_auf(_w)
				_w.pinsel.tupfe(_w.lokal(_ort))
				if not _umgekehrt:
					_wuerfle_baum(_w.pinsel.typ)
			else:
				_beginne_auf(_w)
				_tupfe_einmal(_ort, 0.033)
		Tut.ZIEHT_LINIE:
			if not gezeigt:
				_ziehe_linie()
		Tut.ZIEHT_WASSER:
			if not gezeigt:
				_male_wasser()
		Tut.ZIEHT_FLAECHE:
			_maler = -1
			_fuelle()
		Tut.MALT:
			if _zuletzt != _ort or _strecke:
				_male_weiter(0.016)
	_maler = -1
	var teile: Array[Dictionary] = []
	var gemalt: Array[Welt] = []
	for w in _welten:
		if not w.malt:
			continue
		w.malt = false
		w.pinsel.umgebung = Callable()
		if not w.pinsel.bereich.has_area() and not w.pinsel.ebenen & (TerrainDaten.Ebene.OBJEKTE | TerrainDaten.Ebene.AUFKLEBER):
			continue
		var strich := w.pinsel.beende()
		if strich.is_empty() or (w != _w and strich.vorher == strich.nachher): # Nebenan nur gestreift.
			continue
		w.terrain.aktualisiere(w.pinsel.bereich, w.pinsel.ebenen)
		teile.append({ welt = w, vorher = strich.vorher, nachher = strich.nachher })
		gemalt.append(w)
	if teile:
		teile.append_array(_schliesse_naehte(gemalt))
		_merke(teile)
	if _tut == Tut.ZIEHT_WASSER and teile:
		_farbe_bleibt = true
	else:
		_entferne_band() # Erst jetzt ist das Ergebnis an seiner Stelle.
	if _tut == Tut.STEMPELT and _werkzeug != W.BAUM and _e.form_wuerfelt:
		_e.form_drehung = float(randi_range(0, 359))
		_web.wert("form_drehung", _e.form_drehung)
	_zeige_pinsel()


## Bearbeitet die aufgezogene Flaeche auf jeder Karte, die sie erreicht.
func _fuelle() -> void:
	var um := Rect2(_ansatz, Vector2.ZERO).expand(_ort)
	_beginne_auf(_w)
	for w in _sichtbare():
		if w != _w and w.flaeche().grow(RAND_WEITE).intersects(um, true):
			_beginne_auf(w)
	for w in _welten:
		if w.malt:
			w.pinsel.fuelle(w.lokal(_ansatz), w.lokal(_ort))


func _verwirf_strich() -> void:
	_linie_fertig = false
	_linie_gezeigt = false
	_maler = -1
	_entferne_band()
	if _tut == Tut.ZIEHT_PUNKT:
		_linien.verwirf()
	elif _tut == Tut.ZIEHT_OBJEKT:
		_objekte.lass_fallen()
	for w in _welten:
		if w.malt:
			w.malt = false
			w.pinsel.umgebung = Callable()
			var strich := w.pinsel.beende()
			if strich:
				_stelle_her(w, strich.vorher)


func _merke_schritt(schritt: Dictionary) -> void:
	_zurueck.append(schritt)
	if _zurueck.size() > SCHRITTE:
		_zurueck.pop_front()
	_vor.clear()


## Nimmt einen fertigen Schritt in die Liste fuer Rueckgaengig auf, je Karte { welt, vorher, nachher }.
func _merke(teile: Array[Dictionary]) -> void:
	_merke_schritt({ teile = teile })
	for t in teile:
		if t.nachher.has("hoehen") or t.nachher.has("aufkleber") or t.nachher.has("objekte"):
			_kleber_offen.append(t)
	_geaendert(_welten_in(teile))


static func _welten_in(teile: Array) -> Array[Welt]:
	var aus: Array[Welt] = []
	for t: Dictionary in teile:
		if not aus.has(t.welt):
			aus.append(t.welt)
	return aus


## Setzt eine Karte auf einen frueheren Zustand und zieht die Aufkleber nach.
func _stelle_her(w: Welt, zustand: Dictionary) -> void:
	var d := w.terrain.daten
	var davor := { typen = d.typen.duplicate(), objekte = d.objekte.duplicate() }
	w.terrain.wende_an(zustand)
	if zustand.has("groesse"):
		w.bild.baue_neu()
		_grenzen = null
	else:
		w.bild.aktualisiere(_wo_boden(w, zustand), wo_objekte(davor, zustand))


## Wo ein Zustand die Hoehen aendert, in Metern.
func _wo_boden(w: Welt, zustand: Dictionary) -> Rect2:
	if not zustand.has("hoehen"):
		return Rect2()
	var r: Rect2i = zustand.bereich
	return Rect2(Vector2(r.position) * TerrainDaten.ZELLE - Vector2.ONE * w.terrain.daten.groesse * 0.5, Vector2(r.size) * TerrainDaten.ZELLE)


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


func _merke_linienschritt(e: Dictionary, nr_vorher: int, w: Welt) -> void:
	w.terrain.aktualisiere(e.bereich, e.ebenen)
	var teile: Array[Dictionary] = [{ welt = w, vorher = e.vorher, nachher = e.nachher, linie_vorher = nr_vorher, linie_nachher = e.stelle }]
	if _e.grenzen and _hole_grenzen().am_rand(_grenz_welten.find(w), e.bereich):
		teile.append_array(_gleiche_grenzen_an([w]))
	_merke(teile)


## Geht einen Schritt zurueck ("vorher") oder wieder vor ("nachher").
func _wende_an(schritt: Dictionary, wohin: String) -> void:
	if schritt.has("objekt"):
		var i := _objekte.finde(schritt.objekt.id)
		if i >= 0:
			_objekte.stelle(i, schritt.objekt[wohin])
			_melde_objekte()
	var teile: Array = schritt.teile.duplicate()
	if wohin == "vorher": # Angeglichen wurde zuletzt, also kommt das zuerst weg.
		teile.reverse()
	for t: Dictionary in teile:
		_stelle_her(t.welt, t[wohin])
		if t[wohin].has("groesse"):
			t.welt.terrain.zeige_hoehenlinien(_e.linien)
			_stelle_kamera()
	for w in _welten_in(teile):
		if w.linien.an:
			w.linien.nr = -1
			for t: Dictionary in teile:
				if t.welt == w and t.has("linie_" + wohin):
					w.linien.nr = t["linie_" + wohin]
			w.linien.lies()
	_geaendert(_welten_in(teile))


func _geaendert(welten: Array[Welt]) -> void:
	_sichern_in = 0.7
	if _werkzeug == W.HANGTEXTUR:
		_lies_haenge()
	for w in welten:
		w.striche += 1
		w.ungesendet = true
	_melde_ungesendet()
	_melde_zustand()


## Verlauf der Linie, die gerade gezogen wird.
func _linie() -> PackedVector2Array:
	return PackedVector2Array([_pfad[0], _ort]) if _gerade else Pinsel.glaette_pfad(_pfad)


## Zeigt die gezogene Linie als farbiges Band. Es liegt als eigene Ebene ueber dem Bild und nicht im 3D-Raum: So steht es
## auch dann noch da, wenn Godot nach dem Loslassen rechnet. Die Kamera ruht dabei, darum passt es immer zum Boden.
func _zeige_band() -> void:
	if _web == null or _maler < 0:
		return
	if _tut == Tut.ZIEHT_WASSER:
		_zeige_ueberzug()
		return
	if _tut != Tut.ZIEHT_LINIE:
		return
	var pfad := _linie()
	if pfad.size() < 2 or (pfad.size() == 2 and pfad[0].distance_to(pfad[-1]) < 0.05):
		return
	pfad = Pinsel._mit_ende(Pinsel.verteile(pfad, maxf(0.5, _abstand * 0.01)), pfad[-1])
	var halb := _pinsel.radius
	if _pinsel.werkzeug == W.REIHE: # Auch Stege, Mauern und Baeume.
		halb = 0.3
		if _pinsel.typ and _pinsel.typ.art == TerrainObjektTyp.Art.EINZELN:
			halb = maxf(0.3, (_pinsel.reihen - 1) * _pinsel.abstand * 0.5)
	var bild := get_viewport().get_visible_rect().size
	_web.spur(_als_form(Pinsel._versetze(pfad, halb), Pinsel._versetze(pfad, -halb)), bild.x, bild.y, "wasser" if _pinsel.werkzeug == W.FLUSS else "")


## Faerbt beim Malen von See und Meer, was der Pinsel ueberstrichen hat, je Aufruf nur das neue Stueck.
func _zeige_ueberzug() -> void:
	var form := ""
	while _ueberzogen < _pfad.size():
		var hier := _pfad[_ueberzogen]
		var davor := _pfad[maxi(_ueberzogen - 1, 0)]
		# Auf langen Stuecken soll die Farbe dem Boden folgen.
		var stuecke := maxi(ceili(davor.distance_to(hier) / 4.0), 1)
		for i in stuecke:
			var um := _pinselrand(davor.lerp(hier, i / float(stuecke)))
			um.append_array(_pinselrand(davor.lerp(hier, (i + 1.0) / stuecke)))
			form += _als_form(Geometry2D.convex_hull(um))
		_ueberzogen += 1
	if form:
		var bild := get_viewport().get_visible_rect().size
		_web.ueberzug(form, bild.x, bild.y, _umgekehrt)


## Der Rand des Pinsels an diesem Ort.
func _pinselrand(ort: Vector2) -> PackedVector2Array:
	var r := _pinsel.radius
	if _pinsel.eckig:
		return [ort + Vector2(-r, -r), ort + Vector2(r, -r), ort + Vector2(r, r), ort + Vector2(-r, r)]
	var aus := PackedVector2Array()
	for i in 20:
		aus.append(ort + Vector2.from_angle(TAU * i / 20.0) * r)
	return aus


## Umriss aus Punkten auf dem Boden, "zurueck" laeuft rueckwaerts, als Pfad fuer SVG.
func _als_form(hin: PackedVector2Array, zurueck := PackedVector2Array()) -> String:
	zurueck.reverse()
	var aus := PackedStringArray()
	for p in hin + zurueck:
		var ort := Vector3(p.x, _hoehe_bei(p) + 0.05, p.y)
		if not _kamera.is_position_behind(ort):
			var auf := _kamera.unproject_position(ort)
			aus.append("%.1f %.1f" % [auf.x, auf.y])
	return "M" + "L".join(aus) + "Z" if aus.size() > 2 else ""


func _entferne_band() -> void:
	_band_neu = false
	_farbe_bleibt = false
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
	_abstand = clampf(_abstand * faktor, 1.5, maxf(400.0, _feld().size[_feld().size.max_axis_index()] * 0.9))
	if faktor < 1.0: # Beim Naeherkommen auf den Boden zu, sonst kaeme man an Berge nie dicht heran.
		_ziel.y = lerpf(_ziel.y, _hoehe_bei(Vector2(_ziel.x, _ziel.z)), minf((1.0 - faktor) * 1.5, 1.0))
	_stelle_kamera()


func _zeige_alles() -> void:
	_zeige_feld(_feld())


func _zeige_feld(feld: Rect2) -> void:
	_ziel = Vector3(feld.get_center().x, 0.0, feld.get_center().y)
	_gier = 0.6
	_neigung = 0.8
	_abstand = maxf(feld.size.x, feld.size.y) * (0.55 if feld == _w.flaeche() else 0.75) # Mehrere sollen alle ins Bild.
	_stelle_kamera()


func _stelle_kamera() -> void:
	if _farbe_bleibt:
		_entferne_band()
	elif _maler >= 0 and _tut == Tut.ZIEHT_WASSER: # Mit dem Mausrad geht das auch beim Malen. Dann liegt die Farbe woanders.
		_entferne_band()
		_ueberzogen = 0
		_band_neu = true
	var feld := _feld()
	_ziel.x = clampf(_ziel.x, feld.position.x, feld.end.x)
	_ziel.z = clampf(_ziel.z, feld.position.y, feld.end.y)
	var weg := Vector3(sin(_gier) * cos(_neigung), sin(_neigung), cos(_gier) * cos(_neigung))
	var ort := _ziel + weg * _abstand
	ort.y = maxf(ort.y, _hoehe_bei(Vector2(ort.x, ort.z)) + minf(1.0, _abstand * 0.25))
	_kamera.look_at_from_position(ort, _ziel, Vector3.UP if _neigung < 1.5 else -Vector3(sin(_gier), 0.0, cos(_gier)))
	for w in _welten:
		w.linien.queue_redraw()
	_objekte.griffe.queue_redraw()

#endregion

#region Mehrere Karten

func _sichtbare() -> Array[Welt]:
	return _welten.filter(func(w: Welt) -> bool: return w.sichtbar)


## Rechteck um alle sichtbaren Karten.
func _feld() -> Rect2:
	var aus := _w.flaeche()
	for w in _sichtbare():
		aus = aus.merge(w.flaeche())
	return aus


func _welt_bei(p: Vector2) -> Welt:
	if _w.enthaelt(p):
		return _w
	for w in _sichtbare():
		if w.enthaelt(p):
			return w
	return null


func _hoehe_bei(p: Vector2) -> float:
	var w := _welt_bei(p)
	return (w if w else _w).hoehe_bei(p)


## Stellt die Karten aus Godot auf. Ohne welche bleibt es bei der einen, die schon da ist.
func _stelle_auf(karten: Array[Dictionary]) -> void:
	_beende_alles()
	_leere_schritte()
	for w: Welt in _welten.slice(maxi(karten.size(), 1)):
		w.raeume_ab()
	_welten = _welten.slice(0, maxi(karten.size(), 1))
	for i in karten.size():
		var k := karten[i]
		if i == _welten.size():
			var neu := Welt.new()
			neu.terrain = TerrainWelt.new()
			for was: StringName in [&"merke_treffbar", &"nur_zeichnen", &"meer_spaeter", &"alles_bereit", &"vorrat", &"boden_shader", &"monster_spawnen", &"gebiete_musik", &"parallax", &"wasser_sperrt"]:
				neu.terrain.set(was, _welten[0].terrain.get(was))
			_welten.append(neu)
		var w := _welten[i]
		w.name = k.name
		w.karte = k.karte
		w.stand = k.stand
		w.ort = k.ort
		w.ersetzt = false
		w.ungesendet = k.get("ungesendet", false)
		if w.terrain.aussehen != k.aussehen:
			w.terrain.aussehen = k.aussehen
		if w.terrain.daten != k.daten:
			w.terrain.daten = k.daten
		w.terrain.position = k.ort
		if not w.terrain.is_inside_tree():
			add_child(w.terrain)
	for w in _welten:
		_statte_aus(w)
		w.zeige(true)
	_grenzen = null
	_unter = null
	_ort = Vector2.INF
	_treffer = {}
	_w = _welten[0]
	_ungesendet = _hat_ungesendetes()


## Gibt einer Karte ihre Aufkleber und Linien.
func _statte_aus(w: Welt) -> void:
	if w.bild == null:
		w.bild = Aufkleberbild.new()
		w.bild.terrain = w.terrain
		w.terrain.add_child(w.bild)
		w.linien = Linienbild.new()
		w.linien.terrain = w.terrain
		w.linien.kamera = _kamera
		w.linien.skala = _skala
		w.linien.set_anchors_preset(Control.PRESET_FULL_RECT)
		w.linien.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ebene.add_child(w.linien)
		w.linien.geaendert.connect(_merke_linienschritt.bind(w))
		w.linien.gewaehlt.connect(_melde_linie)
		w.linien.gemeldet.connect(_hinweis)
	w.bild.baue_neu()
	w.linien.rasten = _e.rasten
	w.linien.nr = -1
	w.linien.an = _werkzeug == W.LINIE
	w.terrain.zeige_hoehenlinien(_e.linien)


func _waehle_welt(w: Welt) -> void:
	if w == null or w == _w:
		return
	_w = w
	if _werkzeug == W.HANGTEXTUR:
		_lies_haenge()
	_melde_zustand()
	_melde_karten()


## Tippt man eine Linie an, wird ihre Karte zur gewaehlten.
func _greife_linie(maus: Vector2) -> bool:
	var reihenfolge: Array[Welt] = [_w]
	for w in _sichtbare():
		if w != _w:
			reihenfolge.append(w)
	for w in reihenfolge:
		if w.linien.greife(maus):
			_waehle_welt(w)
			_melde_linie()
			return true
	return false


## Ausgeblendete Karten zeichnet niemand, sie bleiben auch beim Malen und Angleichen, wie sie sind.
func _schalte_karte(w: Welt, an: bool) -> void:
	var bisher := _sichtbare()
	if w.sichtbar == an or (not an and bisher.size() < 2):
		_melde_karten()
		return
	w.zeige(an)
	_grenzen = null
	_ort = Vector2.INF
	_treffer = {}
	if not an and w == _w:
		_w = _sichtbare()[0]
	if an and _e.grenzen: # Sie richtet sich nach denen, an denen inzwischen gemalt wurde.
		var teile := _gleiche_grenzen_an(bisher)
		if teile:
			_merke(teile)
	_stelle_kamera()
	_melde_linie()
	_melde_zustand()
	_melde_karten()


func _hole_grenzen() -> Grenzen:
	if _grenzen == null:
		_grenz_welten = _sichtbare()
		var karten: Array[TerrainDaten] = []
		var orte: Array[Vector3] = []
		for w in _grenz_welten:
			karten.append(w.terrain.daten)
			orte.append(w.ort)
		_grenzen = Grenzen.new(karten, orte)
	return _grenzen


## Passt die sichtbaren Karten aneinander an und zeigt es. "fuehrt" und "davor" wie in terrain_grenzen.gd.
func _gleiche_grenzen_an(fuehrt: Array[Welt] = [], davor: Array[TerrainDaten] = []) -> Array[Dictionary]:
	var g := _hole_grenzen()
	var nummern := PackedInt32Array()
	for w in fuehrt:
		nummern.append(_grenz_welten.find(w))
	var teile: Array[Dictionary] = []
	for s in g.gleiche_an(_e.uebergang, nummern, davor):
		var w := _grenz_welten[s.karte]
		w.terrain.aktualisiere(s.bereich, s.ebenen)
		teile.append({ welt = w, vorher = s.vorher, nachher = s.nachher })
	return teile


## Der Knopf dafuer. Liefert, wie viele Karten sich geaendert haben.
func _gleiche_an() -> int:
	if _sichtbare().size() < 2:
		return 0
	var teile := _gleiche_grenzen_an()
	if teile:
		_merke(teile)
	return teile.size()


## Nach einem Strich: Mit der Option ziehen alle Nachbarn nach. Ohne sie bleibt nur heil, was der Strich selbst ueber die
## Grenze hinweg veraendert hat. Glaetten etwa rechnet auf jeder Karte mit anderen Nachbarpunkten.
func _schliesse_naehte(gemalt: Array[Welt]) -> Array[Dictionary]:
	if _sichtbare().size() < 2 or (gemalt.size() < 2 and not _e.grenzen):
		return []
	var g := _hole_grenzen()
	if not gemalt.any(func(w: Welt) -> bool: return g.am_rand(_grenz_welten.find(w), w.pinsel.bereich)):
		return []
	var davor: Array[TerrainDaten] = []
	if not _e.grenzen:
		for w in _grenz_welten:
			davor.append(w.pinsel._vorher() if w in gemalt else w.terrain.daten)
	return _gleiche_grenzen_an(gemalt, davor)


func _melde_karten() -> void:
	if _web:
		var liste := []
		for w in _welten:
			# Alle liegen in derselben Szene, darum genuegt hier der Name des Nodes.
			liste.append({ name = w.name.get_slice(" – ", 1) if w.name.contains(" – ") else w.name, groesse = w.terrain.daten.groesse, sichtbar = w.sichtbar, gewaehlt = w == _w })
		_web.karten(JSON.stringify(liste))

#endregion

#region Abhaenge

func _fels_ab() -> float:
	return _terrain.aussehen.fels_ab_winkel if _terrain.aussehen else 45.0


## Sucht die Abhaenge der gewaehlten Karte, sobald sich ihr Boden geaendert hat.
func _lies_haenge() -> void:
	var d := _terrain.daten
	var stand := [d.get_instance_id(), _fels_ab(), hash(d.hoehen), hash(d.boden_a), hash(d.hang_art)]
	if _haenge == null or stand != _haenge_stand:
		var dieselbe: bool = _haenge != null and _haenge_stand[0] == stand[0]
		var war := _haenge.liste[_hang_nr].stelle as Vector2 if dieselbe and _hang_nr >= 0 else Vector2.INF
		_haenge = Haenge.new(d, _fels_ab())
		_haenge_stand = stand
		_hang_nr = _haenge.bei(war) if war != Vector2.INF else -1
	_waehle_hang(_hang_nr)


func _waehle_hang(nr: int) -> void:
	_hang_nr = nr if _werkzeug == W.HANGTEXTUR and _haenge and nr < _haenge.liste.size() else -1
	for w in _welten:
		w.terrain.zeige_umriss(_haenge.umriss(_hang_nr) if w == _w and _hang_nr >= 0 else PackedByteArray(), FARBE)
	if _web and _werkzeug == W.HANGTEXTUR and _haenge:
		_web.haenge(JSON.stringify({ nr = _hang_nr, liste = range(_haenge.liste.size()).map(func(i: int) -> Dictionary:
			var h := _haenge.liste[i]
			return { nr = i, art = h.art, name = "%d · %s · %d m hoch" % [i + 1, _haenge.gegend(i), maxi(roundi(h.hoch - h.tief), 1)] }) }))


func _setze_hangtextur(art: int) -> void:
	if _haenge == null or _werkzeug != W.HANGTEXTUR:
		return
	var e := _haenge.setze(_terrain.daten, _hang_nr, art)
	if e.is_empty():
		return
	_haenge_stand[-1] = hash(_terrain.daten.hang_art)
	_terrain.aktualisiere(e.bereich, e.ebenen)
	var teile: Array[Dictionary] = [{ welt = _w, vorher = e.vorher, nachher = e.nachher }]
	if _e.grenzen and _hole_grenzen().am_rand(_grenz_welten.find(_w), e.bereich):
		teile.append_array(_gleiche_grenzen_an([_w]))
	_merke(teile)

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


func _leere_schritte() -> void:
	_zurueck.clear()
	_vor.clear()
	_kleber_offen = []


## Setzt eine ganz andere Karte an die Stelle der gewaehlten.
func _tausche_karte(karte: TerrainDaten) -> void:
	_leere_schritte()
	_ort = Vector2.INF
	_treffer = {}
	_terrain.daten = karte
	_grenzen = null
	_statte_aus(_w)
	_w.ersetzt = true
	_zeige_alles()
	_geaendert([_w])


func _aendere_groesse(meter: int) -> void:
	if meter == _terrain.daten.groesse or not meter in TerrainDaten.GROESSEN or _welten.size() > 1: # Sonst klaffte eine Luecke.
		return
	var schritt := { teile = [{ welt = _w, vorher = _terrain.daten.gesamt(), nachher = _terrain.daten.in_groesse(meter) }] }
	_zurueck.append(schritt)
	_vor.clear()
	_wende_an(schritt, "nachher")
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
	_merke([{ welt = _w, vorher = vorher, nachher = nachher }] as Array[Dictionary])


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

## Uebernimmt Typen und Texturen aus Godot und liefert die Karten. "mit_altem" holt dabei zurueck, was hier noch nicht
## gesendet ist. Leer heisst, dass das Paket nicht lesbar war.
func _nimm_paket(bytes: PackedByteArray, mit_altem := true) -> Array[Dictionary]:
	var paket := Paket.entpacke(bytes, _teile)
	if paket.fehler:
		_hinweis(paket.fehler)
		return []
	_katalog.nimm(paket)
	_godot = { verzeichnis = paket.verzeichnis }
	_objekte.setze(paket.objekte)
	_alte_fassung.clear()
	var karten: Array[Dictionary] = paket.karten
	if not mit_altem:
		_schreibe(UNGESENDET, PackedByteArray())
		return karten
	var alt := FileAccess.get_file_as_bytes(UNGESENDET) if FileAccess.file_exists(UNGESENDET) else PackedByteArray()
	var a := Paket.lies_antwort(alt, _godot.verzeichnis) if alt else { fehler = "leer" }
	if a.fehler:
		return karten
	for o: Dictionary in a.objekte: # Hat es in Godot niemand bewegt, bleibt es auch hier, wo es war.
		var i := _objekte.finde(o.id)
		if i >= 0 and Objekte.Szene.gleich(_objekte.liste[i].vorher, o.vorher):
			_objekte.stelle(i, o.lage)
	for k: Dictionary in a.karten:
		for neu in karten:
			if neu.karte != k.karte:
				continue
			if k.stand == neu.stand and not k.ersetzt: # In Godot hat sich nichts getan, also geht es hier einfach weiter.
				neu.daten = k.daten
				neu.ungesendet = true
			else:
				_alte_fassung.append(k)
	return karten


## Tauscht alles gegen die frisch geholten Karten. Neue Modelle und Texturen bereitet die App vorher vor.
func _nimm_geholte(karten: Array[Dictionary]) -> void:
	if _terrain.alles_bereit:
		_laedt = true
		var liste: Array[TerrainAussehen] = []
		liste.assign(karten.map(func(k: Dictionary) -> TerrainAussehen: return k.aussehen))
		await Vorwaermen.bereite_texturen_vor(get_tree(), liste, _melde_fortschritt)
		await Vorwaermen.bereite_modelle_vor(_terrain, _katalog, _melde_fortschritt)
	_stelle_auf(karten)
	_zeige_alles()
	if _terrain.alles_bereit or _objekte.meshes():
		_laedt = true
		await Vorwaermen.laufe(_kamera, _katalog, _terrain, _melde_fortschritt, _objekte.meshes())
		_laedt = false
	_web.bereit(_katalog.als_json(), _w.name)
	_melde_zustand()
	_melde_karten()
	_melde_ungesendet()


func _nimm_alte_fassung() -> void:
	var alte := _alte_fassung
	_alte_fassung = []
	for k in alte:
		for w in _welten:
			if w.karte == k.karte:
				_waehle_welt(w)
				_tausche_karte(k.daten)
				w.stand = k.stand # So fragt Godot vor dem Ersetzen nach.
				w.ersetzt = k.ersetzt


## Alles, was Godot noch nicht hat.
func _antwort() -> PackedByteArray:
	var karten: Array[Dictionary] = []
	for w in _welten:
		if w.ungesendet:
			karten.append({ daten = w.terrain.daten, karte = w.karte, stand = w.stand, ersetzt = w.ersetzt })
	return Paket.packe_antwort(karten, _objekte.bewegte())


## "antwort" nennt zu jeder angekommenen Karte ihren neuen Stand in Godot.
func _ist_gesendet(antwort: String) -> void:
	var staende: Variant = JSON.parse_string(antwort)
	if not staende is Dictionary:
		return
	for w in _welten:
		if staende.has(w.karte):
			w.stand = staende[w.karte]
			w.ersetzt = false
			w.ungesendet = w.striche != w.gesendet_bei
	_objekte.bestaetige(_gesendete_objekte)
	_gesendete_objekte = []
	_melde_ungesendet()
	if _ungesendet:
		_sichern_in = 0.1


func _hat_ungesendetes() -> bool:
	return _welten.any(func(w: Welt) -> bool: return w.ungesendet) or not _objekte.bewegte().is_empty()


func _melde_ungesendet() -> void:
	if _godot.is_empty():
		return
	var da := _hat_ungesendetes()
	if not da:
		_sichern_in = -1.0
		_schreibe(UNGESENDET, PackedByteArray()) # Der Browser merkt sich nur Geschriebenes, kein Loeschen.
	_ungesendet = da
	if _web:
		_web.ungesendet(da)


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


## Bringt das gewaehlte Objekt auf einmal in diese Lage.
func _setze_objekt(lage: Transform3D) -> void:
	var schritt := _objekte.schritt_nach(lage, _objekte.liste[_objekte.nr].lage)
	if schritt.is_empty():
		return
	_objekte.stelle(_objekte.nr, lage)
	_merke_schritt({ teile = [], objekt = schritt })
	_geaendert([])
	_melde_objekte()


## Wie weit die Vorbereitung ist. Im Browser ist _web ein JavaScript-Objekt, seine Funktionen lassen sich nicht weiterreichen.
func _melde_fortschritt(text: String, da: int, alles: int) -> void:
	_web.fortschritt(text, da, alles)


## Zahl und Auswahl der Objekte aus Godot fuer die Bedienleiste.
func _melde_objekte() -> void:
	if _web and _werkzeug == W.AUSWAHL:
		_web.objekte(JSON.stringify({ namen = _objekte.liste.map(func(o: Dictionary) -> String: return o.name), nr = _objekte.nr, modelle = _objekte.liste.any(func(o: Dictionary) -> bool: return o.modell), name = _objekte.liste[_objekte.nr].name if _objekte.nr >= 0 else "",
				bewegt = _objekte.nr >= 0 and _objekte.bewegte().any(func(o: Dictionary) -> bool: return o.id == _objekte.liste[_objekte.nr].id) }))


func _melde_stand() -> void:
	if _web == null:
		return
	var text := ""
	if _ort != Vector2.INF:
		var w := _welt_bei(_ort)
		w = w if w else _w
		var hier := w.hoehe_bei(_ort)
		text = "Höhe %s m · Neigung %d°" % [("%.2f" % (hier - w.ort.y)).replace(".", ","), roundi(w.terrain.daten.neigung_bei(w.lokal(_ort)))]
		if _maler >= 0 and _tut in [Tut.MALT, Tut.ZIEHT_LINIE]:
			text += " · seit Ansatz %s m" % ("%+.2f" % (hier - _start_hoehe)).replace(".", ",")
	if _maler >= 0 and _tut == Tut.ZIEHT_FLAECHE:
		var ab := (_ort - _ansatz).abs()
		text += (" · Fläche %.1f × %.1f m" % [ab.x, ab.y]).replace(".", ",")
	if _werkzeug == W.AUSWAHL and _objekte.nr >= 0:
		text = _objekte.beschreibung()
	_web.stand(_bilder_je_sekunde, text)


## Die markierte Linie fuer die Bedienleiste.
func _melde_linie() -> void:
	if _web == null or not _linien.an:
		return
	var l := _linien.markiert()
	var aus := { zahl = _sichtbare().reduce(func(zahl: int, w: Welt) -> int: return zahl + w.linien.nummern.size(), 0), punkt = _linien.punkt, art = -1, verbindet = _linien.verbindet }
	if l:
		aus.art = l.art
		if l.typ:
			aus.typ = _katalog.objekte.find(l.typ)
			aus.gruppe = l.typ.gruppe()
			aus.ecke = _linien.punkt >= 0 and _linien.punkt < l.ecken.size() and l.ecken[_linien.punkt] == 1
			aus.innen = _linien.punkt > 0 and _linien.punkt < l.punkte.size() - 1
		aus.punkte = l.punkte.size()
		aus.kreuzung = _linien.am_punkt()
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
	if l.typ and neu.has("typ") and int(neu.typ) >= 0 and int(neu.typ) < _katalog.objekte.size():
		aus[&"typ"] = _katalog.objekte[int(neu.typ)]
		aus[&"abstand"] = _terrain.laenge_von(aus[&"typ"])
	if l.typ and neu.has("ecke") and _linien.punkt > 0:
		var ecken := l.ecken.duplicate()
		ecken.resize(l.punkte.size())
		ecken[_linien.punkt] = int(neu.ecke)
		aus[&"ecken"] = ecken
	if l.art == TerrainLinie.Art.STRASSE: # Strassen von frueher kennen das noch nicht.
		if neu.has("ungenau"):
			aus[&"ungenau"] = clampf(float(neu.ungenau), 0.0, 1.0)
		if neu.has("ungenau_form"):
			aus[&"ungenau_form"] = int(neu.ungenau_form)
	for was: String in neu:
		if l.einstellungen.has(StringName(was)):
			aus[StringName(was)] = type_convert(neu[was], typeof(l.einstellungen[StringName(was)]))
	if aus:
		_linien.stelle_ein(aus)

#endregion
