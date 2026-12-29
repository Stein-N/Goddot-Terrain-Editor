@tool
extends RefCounted
## Rechnet Pinselstriche auf eine Karte. Kennt weder Editor noch Szene und laesst sich darum einzeln testen.
##
## Ablauf: beginne() -> beliebig oft tupfe() oder einmal linie() oder fuelle() -> beende().

const Daten := preload("terrain_daten.gd")
const Flussnetz := preload("terrain_flussnetz.gd")
const Haenge := preload("terrain_haenge.gd")
const Linien := preload("terrain_linien.gd")
const Pinselform := preload("terrain_pinselform.gd")
const Ufer := preload("terrain_ufer.gd")
const LINIEN_ARTEN := { Werkzeug.FLUSS: TerrainLinie.Art.FLUSS, Werkzeug.STRASSE: TerrainLinie.Art.STRASSE }

enum Werkzeug { AUSWAHL, HOEHER, TIEFER, GLAETTEN, EBNEN, PLATEAU, RAMPE, BODEN, STRASSE, REIHE, GRAS, RADIERER, SEE, FLUSS, STREUEN, ZONE, ANSCHLUSS, FOLIAGE, MEER, AUFKLEBER, TOENUNG, LINIE, HANG, GEBIET, UFER, HANGTEXTUR, STEG, BRUECKE, MAUER, BAUM, BUSCH, PFLANZE, OBJEKT }
## Diese Werkzeuge koennen statt mit dem Pinsel auch eine ganze Flaeche auf einmal bearbeiten, siehe fuelle().
const FLAECHEN := [Werkzeug.HOEHER, Werkzeug.TIEFER, Werkzeug.GLAETTEN, Werkzeug.EBNEN, Werkzeug.PLATEAU, Werkzeug.BODEN, Werkzeug.TOENUNG, Werkzeug.GRAS, Werkzeug.FOLIAGE, Werkzeug.STREUEN, Werkzeug.RADIERER, Werkzeug.SEE, Werkzeug.MEER, Werkzeug.ZONE, Werkzeug.GEBIET]
enum Tiefe { FEST, VON_BIS, NATUERLICH }
enum Grund { WALDBODEN, SCHLAMM } ## Womit ein Teich ausgelegt ist.
enum Hang {
	VORSPRUNG, ## Ebene Nase auf der Hoehe des ersten Klicks, umgekehrt eine Nische.
	AUSBEULEN, ## Schiebt den Hang waagerecht heraus, umgekehrt hinein.
	STEILER, ## Rueckt Fuss und Oberkante zusammen, umgekehrt weicher.
	ZERKLUEFTEN, ## Rippen und Rinnen, umgekehrt weicher.
}

const HUB := 8.0 ## Meter je Sekunde bei voller Staerke.
const BOESCHUNG := 2.0 ## Breite des weichen Uebergangs neben Strassen und Ufern in Metern.
const UFER := 0.2 ## So hoch liegt das Ufer ueber dem Wasserspiegel.
const UFER_STEIGUNG := 0.7 ## Bleibt auch ueber Eck unter 45 Grad, damit man aus dem Wasser wieder herauslaufen kann.
const STEILUFER := 2.5
## Fertige Teiche fuer die Leisten: Name, Beschreibung, klares Wasser, Hoehe der Wand, Grund. Auch in web/huelle.html.
const TEICHE := [
	["Blau", "Blaues Wasser bis fast an die Wiese, vom Grund sieht man kaum etwas.", false, 0.2, Grund.WALDBODEN],
	["Wald", "Klares Wasser über Waldboden.", true, 0.6, Grund.WALDBODEN],
	["Schlamm", "Klares Wasser über fast schwarzem Grund.", true, 0.6, Grund.SCHLAMM],
]
const SCHLAMM := Color(0.10, 0.10, 0.08) ## So getoent wird Waldboden zu Schlamm.
const SCHLAMM_DECKT := 0.75
const STRAND := 6.0 ## Breite des Meeresstrands in Metern.
const EINFLUSS := 100 ## So viele Punkte weit wirkt ein neues Ufer auf die Tiefe.
const MAX_TIEFE: Array[float] = [5.0, 15.0, 30.0] ## Je Wasserart, siehe TerrainDaten.Wasserart.
const MIN_TIEFE := 1.0
const WASSERFALL_AB := 0.7 ## Ab dieser Hoehe wird ein steiler Abbruch zum Wasserfall.
const FLUSS_STEIL := 0.5 ## Ab diesem Gefaelle, auf anderthalb Meter gemessen, stuerzt ein Fluss in Stufen hinab. Darunter wird er zur Stromschnelle.
const FLUSS_STEIL_RAND := 0.3 ## So flach duerfen die Auslaeufer eines Steilhangs sein, um noch dazuzugehoeren.
const FALL_LANDUNG := 1.5 ## So weit vor der Kante ist der Fluss mindestens so breit wie der Fall, in Metern.
const BECKEN_LAENGE := 4.0 ## So viel Platz bekommt mindestens jedes Becken zwischen zwei Wasserfaellen, in Metern.
const UFER_HANG := 7.0 ## So breit laeuft das Ufer eines Flusses hoechstens in einen Hang aus.
const UFER_FELS := 0.6 ## Ab dieser Steigung des Hangs ist ein Flussufer aus Fels statt aus Sand.
const KANTE_WEICH := 0.9 ## So weit wird der Umriss eines Plateaus nach dem Absetzen beruhigt.
const KANTE_BREIT := 1.0 ## Breiter wird die Boeschung eines Plateaus nicht.
const HANG_KEHLE := 0.75 ## So weit rundet sich der Winkel zwischen Vorsprung und Wand, waagerecht in Metern.
const HANG_AB := 0.08 ## Flacher gilt der Boden nicht als Hang, dann gibt es kein "heraus".
const HANG_SCHUB := 0.6 ## So weit schiebt ein Strich den Hang hoechstens, als Anteil des Radius. Mehr wuerde ihn falten.
const HANG_STEIL := 3.5 ## Ab dieser Steigung, ueber zwei Zellen gemessen, macht der Pinsel eine Wand nicht mehr steiler.
const HANG_RISSE := 2.5 ## Tiefe der Rinnen beim Zerklueften in Metern.
const HANG_NEIGUNG := 0.8 ## Ab dieser Neigung (Y der Normalen, etwa 37 Grad) wachsen Hangpflanzen, darunter alles andere.
const HANG_BEMALT := 12.0 ## So viele Grad flacher als die Grenze zum Fels zaehlt Boden beim Bemalen schon als Abhang.
const NEIGUNG_WEICH := 2.0 ## So viele Grad vor und hinter der Grenze blendet der Neigungsfilter ueber.

var werkzeug := Werkzeug.HOEHER
var radius := 3.0
var staerke := 0.5
var eckig := false
var umkehren := false
var boden: int = Daten.Boden.ERDE
var stufe := 2.0 ## Hoehe einer Plateau-Stufe in Metern.
var begrenzt := false ## Anheben fuellt nur bis zur Hoehe des ersten Klicks, Absenken traegt nur bis dorthin ab.
var feste_hoehe := NAN ## Auf diese Hoehe zieht Ebnen. NAN: auf die des ersten Klicks.
var form: Image ## Pinselform fuer Hoeher und Tiefer, siehe terrain_pinselform.gd. Ohne ist der Pinsel rund oder eckig.
var form_drehung := 0.0 ## Im Bogenmass.
var stempel_hoehe := 0.0 ## Mit einer Form oder als Flaeche: So hoch wird ein einzelner Abdruck. 0: anheben, solange gedrueckt ist.
var flaechen_rand := 3.0 ## So breit laeuft eine Flaeche beim Formen und Toenen nach innen aus, in Metern.
var neigung_von := 0.0 ## Bemalen und Toenung wirken nur auf Boden mit dieser Neigung, in Grad.
var neigung_bis := 90.0
var hang := Hang.VORSPRUNG
var fels_ab := 45.0 ## Ab dieser Neigung in Grad zeigt der Boden Fels, siehe TerrainAussehen.fels_ab_winkel.
var hang_uebergang := 2.0 ## So breit laeuft ein Vorsprung ringsum in den Hang aus, in Metern. An hohen Waenden bis doppelt so weit.
var unruhe := 0.4 ## Wie unregelmaessig der Umriss eines Vorsprungs wird, 0 bis 1.
var gras_typ: TerrainGrasTyp ## Fertiges Modell, null zeichnet Halme. Mit Modell ist gras_breite seine Breite, 10 sind 100 %.
var gras_halme := Daten.GRAS_HALME ## Halme je Bueschel.
var gras_bueschel := Daten.GRAS_BUESCHEL ## Je Quadratmeter.
var gras_hoehe := Daten.GRAS_HOEHE ## In Metern.
var gras_breite := Daten.GRAS_BREITE ## Eines Halms am Boden, in Zentimetern.
var strasse_ebnen := true
var ungenau := 0.0 ## 0 bis 1: So unregelmaessig sind Rand und Breite einer Strasse.
var ungenau_form := 0 ## Jede Zahl ergibt einen anderen Rand.
var enden_hoehe := Linien.FREI ## Hoehe, auf der eine Strasse beginnt und endet, INF: auf dem Boden, wie er ist.
var verbinder := PackedStringArray() ## Woran Anfang und Ende der naechsten Linie haengen, siehe TerrainLinie.
var richtungen := PackedVector2Array()
var anschluesse: Array[Dictionary] = [{}, {}] ## Wo Anfang und Ende der naechsten Linie an einer anderen ansetzen, siehe Linien.anschluss_bei().
var partner: Array[Dictionary] = [] ## Linien, mit denen sie sich kreuzt, siehe Linien.partner_von().
var feste_enden := Vector2i.ZERO ## Nicht 0: Dieses Ende einer Reihe rastet nicht an anderen ein.
var typ: TerrainObjektTyp
var abstand := 3.0
var reihen := 1
var reihen_vorbild := PackedFloat32Array() ## Beim Neuzeichnen einer Reihe ihre alten Teile. Modell und Groesse bleiben dann gleich.
var setz_drehung := 0.0 ## Drehung, Groesse und Modell des Baums, der gerade von Hand gesetzt wird.
var setz_skala := 1.0
var setz_modell := 0
var tiefe := 1.5 ## Wassertiefe in Metern.
var tiefe_modus := Tiefe.FEST
var tiefe_von := 1.0 ## Fuer VON_BIS: Das Wasser wechselt zwischen flachen und tiefen Stellen.
var tiefe_bis := 5.0
var schwankung := 0.25 ## Fuer NATUERLICH: Anteil von "tiefe" nach oben und unten.
var stroemung := 1.0 ## So schnell fliesst ein neuer Fluss in der Mitte, in Metern je Sekunde.
var ufer_begehbar := true ## Sonst wird das Ufer so steil, wie es die Tiefe verlangt.
var teich := false ## Der See wird ein Teich: steile Waende, kein Sand, dunkler Grund.
var teich_klar := true
var teich_rand := 0.6 ## So hoch steht seine Wand ueber dem Wasser, in Metern. Wer im Teich ansetzt, uebernimmt dessen Rand.
var teich_grund := Grund.SCHLAMM
var foliage_typen: Array[TerrainFoliageTyp] = []
var toenfarbe := Color(0.5, 0.42, 0.2)
var form_bild: Image ## Eigene Pinselform fuer die Toenung: hell und deckend faerbt, dunkel oder durchsichtig nicht.
var aufkleber_typ: TerrainAufkleberTyp
var streuung := 0.0 ## So weit landen Aufkleber neben der Maus, in Metern.
var taster: Callable ## Sucht die Flaeche fuer einen Strahl, siehe terrain_aufkleber.gd.
var naechster_aufkleber := {} ## Bild, Drehung und Groesse des naechsten, damit die Vorschau stimmt.
var sandufer := true
var hub_punkte := PackedVector2Array() ## Beim Neuzeichnen einer Linie: ihre Punkte und wie weit jeder ueber dem Boden liegt.
var hub := PackedFloat32Array()
var streu_typen: Array[TerrainObjektTyp] = []
var nur_passend := true ## Streupinsel spart Wege, Wasser und Klippen aus.
var zone: TerrainSpawnZone
var gebiet: TerrainGebiet
var auch_boden := false ## Radierer entfernt auch Boden und Strassen.
## Laeuft eine Linie auf die Karte nebenan weiter, sagt das hier, wie es dort aussieht: Ort -> Vector2(Hoehe, Wasserspiegel).
var umgebung: Callable

var bereich := Rect2i() ## Alles, was dieser Strich veraendert hat.
var ebenen := 0
var tupfer_ebenen := 0 ## Was allein der letzte Aufruf von tupfe() veraendert hat.
var objekt_bereich := Rect2() ## Gegend veraenderter Objekte in Metern.

var netz_spaeter := false ## Ordnet die Stroemung erst in beende(). Bis dahin laesst sich der neue Fluss schon zeigen.

var _d: TerrainDaten
var _flaeche := Vector2.ZERO ## Halbe Kantenlaengen der Flaeche, die fuelle() gerade bearbeitet. Null: der Pinsel malt.
var _offenes_netz := [] ## Was dafuer noch an Flussnetz.ordne() geht.
var _gezogen := PackedVector2Array() ## Verlauf des letzten Flusses oder der Strasse.
var _alt_linien: Array[TerrainLinie] = []
var _alt_h: PackedFloat32Array
var _alt_a: PackedByteArray
var _alt_b: PackedByteArray
var _alt_c: PackedByteArray
var _alt_d: PackedByteArray
var _alt_e: PackedByteArray
var _alt_f: PackedByteArray
var _alt_hang: PackedByteArray
var _alt_deckung: PackedByteArray
var _alt_grasform: PackedByteArray
var _alt_grasart := [PackedByteArray(), [] as Array[TerrainGrasTyp]] ## gras_art und gras_typen.
var _alt_w: PackedFloat32Array
var _alt_faelle: PackedFloat32Array
var _alt_soll: PackedFloat32Array
var _alt_art: PackedByteArray
var _alt_stroemung: Array[PackedByteArray] = []
var _alt_foliage: Array[PackedByteArray] = []
var _alt_toenung: PackedByteArray
var _alt_aufkleber: Array[PackedFloat32Array] = []
var _alt_aufkleber_typen: Array[TerrainAufkleberTyp] = []
var _alt_foliage_typen: Array[TerrainFoliageTyp] = []
var _tiefen_rauschen := FastNoiseLite.new()
var _rand_rauschen := FastNoiseLite.new()
var _alt_zonen: PackedByteArray
var _alt_zonen_typen: Array[TerrainSpawnZone] = []
var _alt_gebiete: PackedInt32Array
var _alt_gebiete_typen: Array[TerrainGebiet] = []
var _alt_objekte := {}
var _maske: PackedFloat32Array
var _maske_ufer: PackedFloat32Array
var _ufer: Ufer ## Wohin "Ufer glaetten" die Uferlinie zieht.
var _schub_x: PackedFloat32Array ## Wie weit der Abhang-Pinsel jeden Punkt schon verschoben hat, in Metern.
var _schub_z: PackedFloat32Array
var _hang_rauschen := FastNoiseLite.new()
var _maske_foliage: PackedFloat32Array
var _belegt := {} ## Streupinsel: Meterzelle -> Liste aus [Ort, Typ].
var _ziel_hoehe := 0.0
var _uferhoch := UFER ## So hoch steht das Ufer dieses Strichs ueber dem Spiegel.
var _form_werte: PackedFloat32Array
var _form_kante := 0
var _zufall := RandomNumberGenerator.new()


static func ist_linie(w: Werkzeug) -> bool:
	return w in [Werkzeug.RAMPE, Werkzeug.STRASSE, Werkzeug.REIHE, Werkzeug.FLUSS]


## Wirkt der Pinsel weiter, wenn die Maus gedrueckt stillsteht?
static func wirkt_dauernd(w: Werkzeug, form := Hang.VORSPRUNG) -> bool:
	return w in [Werkzeug.HOEHER, Werkzeug.TIEFER, Werkzeug.GLAETTEN] or (w == Werkzeug.HANG and form in [Hang.AUSBEULEN, Hang.STEILER])


## Genuegt bei diesen Einstellungen ein einzelner Abdruck?
func stempelt() -> bool:
	return form != null and stempel_hoehe > 0.0 and werkzeug in [Werkzeug.HOEHER, Werkzeug.TIEFER]


static func werkzeug_von(art: TerrainLinie.Art) -> Werkzeug:
	return LINIEN_ARTEN.find_key(art)


func beginne(daten: TerrainDaten, ort: Vector2) -> void:
	_d = daten
	_flaeche = Vector2.ZERO
	_gezogen = PackedVector2Array()
	_offenes_netz = []
	_alt_linien = daten.linien.duplicate()
	bereich = Rect2i()
	objekt_bereich = Rect2()
	ebenen = 0
	if werkzeug in [Werkzeug.BODEN, Werkzeug.STRASSE] and boden >= 8 and not (umkehren and werkzeug == Werkzeug.BODEN):
		daten.stelle_eigene_boeden_bereit()
		if boden >= 16:
			daten.stelle_weitere_boeden_bereit()
	_alt_hang = daten.hang_art.duplicate()
	_alt_deckung = daten.hang_deckung.duplicate()
	_alt_grasform = daten.gras_form.duplicate()
	_alt_grasart = [daten.gras_art.duplicate(), daten.gras_typen.duplicate()]
	_alt_c = daten.boden_c.duplicate()
	_alt_d = daten.boden_d.duplicate()
	_alt_e = daten.boden_e.duplicate()
	_alt_f = daten.boden_f.duplicate()
	_alt_h = daten.hoehen.duplicate()
	_alt_a = daten.boden_a.duplicate()
	_alt_b = daten.boden_b.duplicate()
	_alt_objekte = { typen = daten.typen.duplicate(), objekte = daten.objekte.duplicate() }
	_alt_faelle = daten.faelle.duplicate()
	_maske = PackedFloat32Array()
	_maske.resize(daten.hoehen.size())
	_ziel_hoehe = daten.hoehe_bei(ort)
	_form_kante = 0
	if form and werkzeug in [Werkzeug.HOEHER, Werkzeug.TIEFER]:
		var klein := Pinselform.fuer_radius(form, radius)
		klein.convert(Image.FORMAT_RF)
		_form_kante = klein.get_width()
		_form_werte = klein.get_data().to_float32_array()
	if werkzeug == Werkzeug.PLATEAU:
		# Vom angeklickten Boden genau eine Stufe hinauf oder hinab.
		_ziel_hoehe = (roundf(_ziel_hoehe / stufe) + (-1.0 if umkehren else 1.0)) * stufe
	elif werkzeug == Werkzeug.EBNEN and not is_nan(feste_hoehe):
		_ziel_hoehe = feste_hoehe
	elif werkzeug == Werkzeug.HANG:
		_schub_x = _maske.duplicate()
		_schub_z = _maske.duplicate()
		if hang == Hang.VORSPRUNG:
			_maske.fill(-INF) # Merkt sich hier, wie weit jeder Punkt innerhalb des Umrisses liegt.
		_hang_rauschen.seed = 11
	elif werkzeug in [Werkzeug.SEE, Werkzeug.FLUSS, Werkzeug.MEER]:
		if werkzeug == Werkzeug.FLUSS:
			daten.stelle_stroemung_bereit()
		daten.stelle_wasser_bereit()
		_maske_ufer = _maske.duplicate()
		# Wer im Wasser ansetzt, vergroessert den See auf gleicher Hoehe.
		var spiegel := daten.wasser_bei(ort)
		if spiegel == Daten.KEIN_WASSER and werkzeug == Werkzeug.MEER:
			spiegel = daten.meeresspiegel()
		_uferhoch = UFER
		if _malt_teich():
			var art := daten.wasserart_bei(ort)
			_uferhoch = Daten.teich_rand(art if Daten.ist_teich(art) else Daten.teichart(teich_klar, teich_rand))
			if teich_grund == Grund.SCHLAMM and not umkehren:
				daten.stelle_toenung_bereit()
		_ziel_hoehe = spiegel if spiegel > Daten.KEIN_WASSER else _ziel_hoehe - _uferhoch
	elif werkzeug == Werkzeug.UFER:
		if daten.wasser:
			daten.stelle_wasser_bereit()
		_maske_ufer = _maske.duplicate()
	_alt_w = daten.wasser.duplicate()
	_ufer = Ufer.new(daten, _alt_h, _alt_w, radius) if werkzeug == Werkzeug.UFER else null
	_alt_soll = daten.wasser_soll.duplicate()
	_alt_art = daten.wasser_art.duplicate()
	_alt_stroemung = [daten.stroemung_x.duplicate(), daten.stroemung_z.duplicate()]
	_alt_foliage_typen = daten.foliage_typen.duplicate()
	if werkzeug == Werkzeug.TOENUNG:
		daten.stelle_toenung_bereit()
	_alt_toenung = daten.toenung.duplicate()
	_alt_aufkleber = daten.aufkleber.duplicate()
	_alt_aufkleber_typen = daten.aufkleber_typen.duplicate()
	_alt_foliage.clear()
	if werkzeug in [Werkzeug.FOLIAGE, Werkzeug.RADIERER]:
		for feld in daten.foliage:
			_alt_foliage.append(feld.duplicate())
		_maske_foliage = PackedFloat32Array()
		_maske_foliage.resize(daten.hoehen.size())
	_tiefen_rauschen.seed = 5
	_tiefen_rauschen.fractal_octaves = 2
	if werkzeug == Werkzeug.ZONE:
		daten.stelle_zonen_bereit()
	_alt_zonen = daten.zonen.duplicate()
	_alt_zonen_typen = daten.zonen_typen.duplicate()
	if werkzeug == Werkzeug.GEBIET:
		daten.stelle_gebiete_bereit()
	_alt_gebiete = daten.gebiete.duplicate()
	_alt_gebiete_typen = daten.gebiete_typen.duplicate()
	if werkzeug == Werkzeug.STREUEN:
		_merke_belegte()


## Fuer einen Strich ueber mehrere Karten: Es gilt die Hoehe, an der "erster" angesetzt hat. Danach kommt tupfe() oder linie().
func folge(erster: RefCounted, hoeher := 0.0) -> void:
	_ziel_hoehe = erster._ziel_hoehe + hoeher
	_uferhoch = erster._uferhoch


## Hoehe und Wasserspiegel an einem Ort, so wie sie vor dem Strich waren.
func vorher_bei(ort: Vector2) -> Vector2:
	var h := _d.hoehen
	var w := _d.wasser
	_d.hoehen = _alt_h
	_d.wasser = _alt_w
	var aus := Vector2(_d.hoehe_bei(ort), _d.wasser_bei(ort))
	_d.hoehen = h
	_d.wasser = w
	return aus


func _hoehe(ort: Vector2) -> float:
	return umgebung.call(ort).x if umgebung.is_valid() and not _d.ist_auf_karte(ort) else _d.hoehe_bei(ort)


func _spiegel(ort: Vector2) -> float:
	return umgebung.call(ort).y if umgebung.is_valid() and not _d.ist_auf_karte(ort) else _d.wasser_bei(ort)


## Bearbeitet auf einmal das Rechteck zwischen zwei Ecken oder, ohne "eckig", die Ellipse darin. Liefert den veraenderten
## Bereich. Die Hoehe gibt wie beim Pinsel der Ort vor, der an beginne() ging.
func fuelle(a: Vector2, b: Vector2) -> Rect2i:
	var halb := ((b - a) * 0.5).abs()
	if minf(halb.x, halb.y) < Daten.ZELLE:
		return Rect2i()
	_flaeche = halb
	radius = minf(halb.x, halb.y)
	return tupfe((a + b) * 0.5, 1.0)


## Ein Pinselabdruck. "dt" ist die Dauer in Sekunden, liefert den veraenderten Bereich.
func tupfe(ort: Vector2, dt := 0.033) -> Rect2i:
	var rand := 0.0 if werkzeug in [Werkzeug.HOEHER, Werkzeug.TIEFER, Werkzeug.GLAETTEN, Werkzeug.EBNEN, Werkzeug.UFER] else 0.5
	if werkzeug in [Werkzeug.SEE, Werkzeug.MEER]:
		rand = _boeschung()
	elif werkzeug == Werkzeug.HANG and hang == Hang.VORSPRUNG:
		rand += _ausfransung() + hang_uebergang * 2.0
	var halb := _flaeche if _flaeche else Vector2.ONE * radius
	var r := _d.bereich_zwischen(ort - halb, ort + halb, rand)
	tupfer_ebenen = 0
	if not r.has_area():
		return r
	var bisher := ebenen
	ebenen = 0
	# Ein sehr kleiner Pinsel passt zwischen die Rasterpunkte. Damit er trotzdem wirkt, zaehlt fuer alles, was im Raster
	# liegt, der naechste Punkt. Objekte und Aufkleber trifft er weiterhin genau.
	var genau := ort
	if radius < Daten.ZELLE * 0.71:
		ort = ort.snapped(Vector2.ONE * Daten.ZELLE)
	match werkzeug:
		Werkzeug.HOEHER, Werkzeug.TIEFER:
			var hoch := (werkzeug == Werkzeug.HOEHER) != umkehren
			_hebe(r, ort, (1.0 if hoch else -1.0) * (stempel_hoehe if stempelt() or _flaeche else HUB * staerke * dt))
		Werkzeug.GLAETTEN when _flaeche:
			# So oft, wie der Pinsel in etwa darueberginge. Sehr grosse Flaechen weniger, sonst dauert es Sekunden.
			for durchgang in clampi(roundi(staerke * 24.0), 1, maxi(1500000 / r.get_area(), 4)):
				_glaette(r, ort, 0.6)
		Werkzeug.GLAETTEN:
			_glaette(r, ort, clampf(staerke * dt * 20.0, 0.0, 1.0))
		Werkzeug.EBNEN, Werkzeug.PLATEAU:
			_ebne(r, ort)
		Werkzeug.HANG:
			_forme_hang(r, ort, dt)
		Werkzeug.BODEN:
			_male(r, ort, Daten.Boden.WIESE if umkehren else boden, staerke)
		Werkzeug.GRAS:
			_male_gras(r, ort, not umkehren)
		Werkzeug.RADIERER:
			_male_gras(r, ort, false)
			if auch_boden:
				_male(r, ort, Daten.Boden.WIESE, 1.0)
			_radiere_objekte(genau)
			_male_foliage(r, ort, _d.foliage_typen, false)
			_radiere_aufkleber(genau)
			if auch_boden and _d.toenung:
				_toene(r, ort, false)
		Werkzeug.SEE, Werkzeug.MEER:
			_male_see(r, ort)
		Werkzeug.UFER:
			_glaette_ufer(r, ort)
		Werkzeug.TOENUNG:
			_toene(r, ort, not umkehren)
		Werkzeug.FOLIAGE:
			_male_foliage(r, ort, foliage_typen, not umkehren)
		Werkzeug.STREUEN:
			if umkehren:
				_radiere_objekte(genau, streu_typen)
			else:
				_streue(genau)
		Werkzeug.BAUM:
			_setze_baum(genau)
		Werkzeug.ZONE:
			_male_zone(r, ort)
		Werkzeug.GEBIET:
			_male_gebiet(r, ort)
	tupfer_ebenen = ebenen
	ebenen |= bisher
	_merke(r)
	return r


## Sucht den Punkt unter der Maus auf dem Gelaende von vor dem Strich.
## Sonst wandert der Pinsel dem Boden hinterher, den er gerade anhebt.
func strahl(start: Vector3, richtung: Vector3) -> Vector3:
	var jetzt := _d.hoehen
	_d.hoehen = _alt_h
	var treffer := _d.strahl(start, richtung)
	_d.hoehen = jetzt
	return treffer


## Wendet Rampe, Strasse oder Reihe entlang eines Pfades an.
func linie(pfad: PackedVector2Array) -> Rect2i:
	if pfad.is_empty():
		return Rect2i()
	_gezogen = _auf_karte(pfad)
	for ende in 2:
		if anschluesse[ende]:
			partner.append_array(Linien.partner_an(_d.linien, anschluesse[ende].nr, anschluesse[ende].ort))
			feste_enden[ende] = 1
	var r := Rect2i()
	match werkzeug:
		Werkzeug.RAMPE:
			if pfad.size() > 1:
				var a := pfad[0]
				var b := pfad[-1]
				r = _hoehen_entlang(PackedVector2Array([a, b]), PackedFloat32Array([_hoehe(a), _hoehe(b)]), radius, 1.0)
		Werkzeug.STRASSE:
			r = _strasse(pfad)
		Werkzeug.REIHE:
			_setze_reihe(pfad)
		Werkzeug.FLUSS:
			r = _fluss(pfad)
	_merke(r)
	return r


## Das Stueck einer Linie, das auf dieser Karte liegt, bis genau an ihren Rand.
func _auf_karte(pfad: PackedVector2Array) -> PackedVector2Array:
	var von := 0
	while von < pfad.size() and not _d.ist_auf_karte(pfad[von]):
		von += 1
	var bis := pfad.size() - 1
	while bis > von and not _d.ist_auf_karte(pfad[bis]):
		bis -= 1
	var aus := pfad.slice(von, bis + 1)
	var karte := Rect2(-Vector2.ONE * _d.groesse * 0.5, Vector2.ONE * _d.groesse)
	var ecken := PackedVector2Array([karte.position, Vector2(karte.end.x, karte.position.y), karte.end, Vector2(karte.position.x, karte.end.y)])
	for seite: Array in [[von - 1, von, 0], [bis + 1, bis, aus.size()]]:
		if seite[0] < 0 or seite[0] >= pfad.size() or von >= pfad.size():
			continue
		for i in 4:
			var am: Variant = Geometry2D.segment_intersects_segment(pfad[seite[1]], pfad[seite[0]], ecken[i], ecken[(i + 1) % 4])
			if am != null:
				aus.insert(0 if seite[2] == 0 else aus.size(), am)
				break
	return aus


## Schliesst den Strich ab. Liefert { vorher, nachher } oder {} wenn sich nichts geaendert hat.
func beende() -> Dictionary:
	if ebenen == 0:
		return {}
	if _offenes_netz:
		_merke(Flussnetz.ordne(_d, _offenes_netz[0], _offenes_netz[1], radius))
		_offenes_netz = []
	if werkzeug in [Werkzeug.SEE, Werkzeug.MEER]:
		_forme_grund()
	elif werkzeug == Werkzeug.PLATEAU:
		_glaette_kante()
	elif werkzeug == Werkzeug.UFER:
		var linien := Linien.ergaenze(_d, _vorher(), bereich)
		if linien != _d.linien:
			_d.linien = linien
			ebenen |= Daten.Ebene.LINIEN
	elif LINIEN_ARTEN.has(werkzeug):
		_merke_linie()
	if ebenen & Daten.Ebene.HOEHE and _d.hang_art and not LINIEN_ARTEN.has(werkzeug):
		_fuehre_hangtextur_weiter()
	var nachher := _d.lies(bereich, ebenen)
	var h := _d.hoehen
	var a := _d.boden_a
	var b := _d.boden_b
	_d.hoehen = _alt_h
	_d.boden_a = _alt_a
	_d.boden_b = _alt_b
	var w := _d.wasser
	var c := _d.boden_c
	var d := _d.boden_d
	_d.wasser = _alt_w
	var soll := _d.wasser_soll
	var art := _d.wasser_art
	_d.wasser_soll = _alt_soll
	_d.wasser_art = _alt_art
	var fliesst: Array[PackedByteArray] = [_d.stroemung_x, _d.stroemung_z]
	_d.stroemung_x = _alt_stroemung[0]
	_d.stroemung_z = _alt_stroemung[1]
	var toenung := _d.toenung
	_d.toenung = _alt_toenung
	var foliage := _d.foliage
	var foliage_typen_jetzt := _d.foliage_typen
	if ebenen & Daten.Ebene.FOLIAGE:
		_d.foliage = _alt_foliage
		_d.foliage_typen = _alt_foliage_typen
	var zonen_jetzt := _d.zonen
	_d.zonen = _alt_zonen
	var gebiete_jetzt := _d.gebiete
	_d.gebiete = _alt_gebiete
	var hang_jetzt := _d.hang_art
	_d.hang_art = _alt_hang
	var deckung_jetzt := _d.hang_deckung
	_d.hang_deckung = _alt_deckung
	var grasform_jetzt := _d.gras_form
	_d.gras_form = _alt_grasform
	var grasart_jetzt := [_d.gras_art, _d.gras_typen]
	_d.gras_art = _alt_grasart[0]
	_d.gras_typen = _alt_grasart[1]
	_d.boden_c = _alt_c
	_d.boden_d = _alt_d
	var weitere: Array[PackedByteArray] = [_d.boden_e, _d.boden_f]
	_d.boden_e = _alt_e
	_d.boden_f = _alt_f
	var vorher := _d.lies(bereich, ebenen)
	_d.hoehen = h
	_d.boden_a = a
	_d.boden_b = b
	_d.wasser = w
	_d.wasser_soll = soll
	_d.wasser_art = art
	_d.stroemung_x = fliesst[0]
	_d.stroemung_z = fliesst[1]
	_d.toenung = toenung
	if vorher.has("aufkleber"):
		vorher.aufkleber = _alt_aufkleber
		vorher.aufkleber_typen = _alt_aufkleber_typen
	_d.foliage = foliage
	_d.foliage_typen = foliage_typen_jetzt
	_d.zonen = zonen_jetzt
	_d.gebiete = gebiete_jetzt
	if vorher.has("gebiete"):
		vorher.gebiete_typen = _alt_gebiete_typen
	if vorher.has("zonen"):
		vorher.zonen_typen = _alt_zonen_typen
	_d.hang_art = hang_jetzt
	_d.hang_deckung = deckung_jetzt
	_d.gras_form = grasform_jetzt
	_d.gras_art = grasart_jetzt[0]
	_d.gras_typen = grasart_jetzt[1]
	_d.boden_c = c
	_d.boden_d = d
	_d.boden_e = weitere[0]
	_d.boden_f = weitere[1]
	if vorher.has("faelle"):
		vorher.faelle = _alt_faelle
	if vorher.has("linien"):
		vorher.linien = _alt_linien
	if vorher.has("objekte"):
		vorher.typen = _alt_objekte.typen
		vorher.objekte = _alt_objekte.objekte
	_d.geaendert = true
	return { vorher = vorher, nachher = nachher }


## Haelt fest, was der Strich veraendert hat, damit man die Linie spaeter bearbeiten kann.
func _merke_linie() -> void:
	if _gezogen.size() < 2 or not bereich.has_area():
		return
	var neu := Linien.merke(LINIEN_ARTEN[werkzeug], self, _gezogen, _vorher(), _d, bereich)
	neu.verbinder = verbinder.duplicate()
	neu.richtungen = richtungen.duplicate()
	if neu.hoehen_orte.is_empty() and neu.boden_orte.is_empty() and neu.wasser_orte.is_empty():
		return
	var linien: Array[TerrainLinie] = _d.linien.duplicate()
	_verknote(linien, neu)
	linien.append(neu)
	_d.linien = linien
	ebenen |= Daten.Ebene.LINIEN


## Traegt die Kreuzungen ein, an denen die neue Linie ansetzt.
func _verknote(linien: Array[TerrainLinie], neu: TerrainLinie) -> void:
	for ende in 2:
		if anschluesse[ende] and neu.punkte.size() > 1 and neu.punkte[-ende].distance_to(anschluesse[ende].ort) < 0.02:
			var nummer := Linien.knuepfe(linien, anschluesse[ende].nr, anschluesse[ende].ort)
			var knoten := neu.knoten.duplicate()
			knoten.resize(neu.punkte.size())
			if nummer and not knoten.has(nummer):
				knoten[-ende] = nummer
				neu.knoten = knoten


## Die Karte, wie sie vor dem Strich war, mit allem, was Linien veraendern.
func _vorher() -> TerrainDaten:
	var alt := TerrainDaten.new()
	alt.groesse = _d.groesse
	alt.hoehen = _alt_h
	alt.boden_a = _alt_a
	alt.boden_b = _alt_b
	alt.boden_c = _alt_c
	alt.boden_d = _alt_d
	alt.boden_e = _alt_e
	alt.boden_f = _alt_f
	alt.wasser = _alt_w
	alt.wasser_soll = _alt_soll
	alt.wasser_art = _alt_art
	alt.stroemung_x = _alt_stroemung[0]
	alt.stroemung_z = _alt_stroemung[1]
	alt.faelle = _alt_faelle
	alt.hang_art = _alt_hang
	alt.hang_deckung = _alt_deckung
	alt.gras_form = _alt_grasform
	alt.gras_art = _alt_grasart[0]
	alt.gras_typen = _alt_grasart[1]
	alt.toenung = _alt_toenung
	return alt


func _merke(r: Rect2i) -> void:
	if r.has_area():
		bereich = bereich.merge(r) if bereich.has_area() else r


## Abstand eines Rasterpunkts zur Pinselmitte in Metern, rund oder eckig. Bei einer Flaeche so umgerechnet, dass auch dort
## am Rand genau "radius" herauskommt.
func _entfernung(dx: float, dz: float) -> float:
	if _flaeche:
		return radius - _innen(dx, dz)
	return maxf(absf(dx), absf(dz)) if eckig else sqrt(dx * dx + dz * dz)


## Wie weit eine Stelle innerhalb der Flaeche liegt, in Metern vom Rand. Ausserhalb negativ.
func _innen(dx: float, dz: float) -> float:
	if eckig:
		var x := absf(dx) - _flaeche.x
		var z := absf(dz) - _flaeche.y
		return -sqrt(x * x + z * z) if x > 0.0 and z > 0.0 else -maxf(x, z)
	var k := Vector2(dx / _flaeche.x, dz / _flaeche.y)
	var weit := k.length()
	return (1.0 - weit) * weit / (k / _flaeche).length() if weit > 0.001 else radius


## Wie stark der Pinsel an einer Stelle wirkt: am Rand 0, zur Mitte hin 1. Eine Flaeche wirkt ueberall gleich, nur ihr Rand
## laeuft aus.
func _anteil(dx: float, dz: float) -> float:
	return clampf(_innen(dx, dz) / maxf(flaechen_rand, Daten.ZELLE), 0.0, 1.0) if _flaeche else 1.0 - _entfernung(dx, dz) / radius


#region Hoehen

func _hebe(r: Rect2i, ort: Vector2, hub: float) -> void:
	ebenen |= Daten.Ebene.HOEHE
	var h := _d.hoehen
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	var c := cos(form_drehung)
	var s := sin(form_drehung)
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			var dx := x * Daten.ZELLE - halb - ort.x
			var f: float
			if _form_kante:
				f = Pinselform.lies(_form_werte, _form_kante, (dx * c - dz * s) / radius, (dx * s + dz * c) / radius)
			else:
				f = _anteil(dx, dz)
				f = f * f * (3.0 - 2.0 * f) if f > 0.0 else 0.0
			if f <= 0.0:
				continue
			var i := z * n + x
			var neu := h[i] + hub * f
			if begrenzt: # Was schon jenseits der Grenze liegt, bleibt, wie es ist.
				neu = maxf(h[i], minf(neu, _ziel_hoehe)) if hub > 0.0 else minf(h[i], maxf(neu, _ziel_hoehe))
			h[i] = neu


func _glaette(r: Rect2i, ort: Vector2, kraft: float) -> void:
	ebenen |= Daten.Ebene.HOEHE
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	# Bei grossen Pinseln weiter entfernte Nachbarn mitteln, sonst dauert es ewig.
	var weite := maxi(1, int(radius / Daten.ZELLE / 6.0)) if _flaeche == Vector2.ZERO else 2
	kraft = minf(kraft, 0.8) # Ganz ohne den eigenen Wert schaukeln sich Zacken von Punkt zu Punkt auf.
	var quelle := _d.hoehen.duplicate()
	var h := _d.hoehen
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		var oben := maxi(z - weite, 0) * n
		var unten := mini(z + weite, n - 1) * n
		for x in range(r.position.x, r.end.x):
			var f := _anteil(x * Daten.ZELLE - halb - ort.x, dz)
			if f > 0.0:
				var i := z * n + x
				var mittel := (quelle[z * n + maxi(x - weite, 0)] + quelle[z * n + mini(x + weite, n - 1)] + quelle[oben + x] + quelle[unten + x]) * 0.25
				if weite > 1:
					# Wellen, die genau so lang sind wie "weite", sieht nur der direkte Nachbar.
					var nah := (quelle[z * n + maxi(x - 1, 0)] + quelle[z * n + mini(x + 1, n - 1)] + quelle[maxi(z - 1, 0) * n + x] + quelle[mini(z + 1, n - 1) * n + x]) * 0.25
					mittel = (mittel + nah) * 0.5
				h[i] = lerpf(h[i], mittel, kraft * minf(f * 2.0, 1.0))


func _ebne(r: Rect2i, ort: Vector2) -> void:
	ebenen |= Daten.Ebene.HOEHE
	var h := _d.hoehen
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	var plateau := werkzeug == Werkzeug.PLATEAU
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			var dx := x * Daten.ZELLE - halb - ort.x
			var f: float
			if plateau:
				f = clampf((radius - _entfernung(dx, dz)) / Daten.ZELLE + 0.5, 0.0, 1.0)
			elif _flaeche:
				f = smoothstep(0.0, 1.0, _anteil(dx, dz)) * staerke
			else:
				f = clampf(_anteil(dx, dz) * 3.0, 0.0, 1.0) * staerke
			var i := z * n + x
			if f <= _maske[i]:
				continue
			_maske[i] = f
			var alt := _alt_h[i]
			# Ein Plateau hebt nur an bzw. senkt nur ab, hoeheres Gelaende bleibt stehen.
			if plateau and (alt < _ziel_hoehe if umkehren else alt > _ziel_hoehe):
				continue
			h[i] = lerpf(alt, _ziel_hoehe, f)


## Beim Malen springt das Plateau auf einer Zelle hoch, schraeg zum Raster gibt das Treppen und Zacken.
## Nach dem Absetzen bekommt es eine ruhige Umrisslinie und eine gleichmaessige, weiterhin steile Boeschung.
func _glaette_kante() -> void:
	var n := _d.punkte()
	# So weit wird der Umriss gemittelt, in Zellen. Kleine und eckige Plateaus sollen ihre Form behalten.
	var weich := minf(KANTE_WEICH * (0.4 if eckig else 1.0), radius * 0.35) / Daten.ZELLE
	var reicht := ceili(weich * 2.2)
	var gewichte := PackedFloat32Array()
	for k in range(-reicht, reicht + 1):
		gewichte.append(exp(-k * k / (2.0 * weich * weich)))
	# Alle Punkte rund um den Umriss.
	var band := {}
	var weit := reicht + ceili(KANTE_BREIT / Daten.ZELLE)
	for z in range(bereich.position.y, bereich.end.y):
		for x in range(bereich.position.x, bereich.end.x):
			var i := z * n + x
			var f := _maske[i]
			if not ((f > 0.0 and f < 1.0) or (x < n - 1 and _maske[i + 1] != f) or (z < n - 1 and _maske[i + n] != f)):
				continue
			for dz in range(maxi(z - weit, 0), mini(z + weit, n - 1) + 1):
				for dx in range(maxi(x - weit, 0), mini(x + weit, n - 1) + 1):
					band[dz * n + dx] = 0.0
	# Weichzeichnen, erst laengs, dann quer.
	var laengs := {}
	for i: int in band:
		var x := i % n
		for k in range(-reicht, reicht + 1):
			var z := i / n + k
			if z < 0 or z >= n or laengs.has(z * n + x):
				continue
			var summe := 0.0
			var gewicht := 0.0
			for j in range(maxi(-reicht, -x), mini(reicht, n - 1 - x) + 1):
				summe += _maske[z * n + x + j] * gewichte[j + reicht]
				gewicht += gewichte[j + reicht]
			laengs[z * n + x] = summe / gewicht
	for i: int in band:
		var summe := 0.0
		var gewicht := 0.0
		for k in range(maxi(-reicht, -(i / n)), mini(reicht, n - 1 - i / n) + 1):
			summe += laengs[i + k * n] * gewichte[k + reicht]
			gewicht += gewichte[k + reicht]
		band[i] = summe / gewicht
	# Aus dem weichen Bild wird der Abstand zum Umriss und daraus die Boeschung. Oben bleibt das Plateau so gross wie gemalt.
	var gesamt := Rect2i()
	for i: int in band:
		var alt := _alt_h[i]
		if alt < _ziel_hoehe if umkehren else alt > _ziel_hoehe:
			continue
		var g: float = band[i]
		var steigung := Vector2(band.get(i + 1, g) - band.get(i - 1, g), band.get(i + n, g) - band.get(i - n, g)).length() / (2.0 * Daten.ZELLE)
		var innen := (g - 0.5) / maxf(steigung, 0.0001)
		var breit := clampf(absf(_ziel_hoehe - alt) * 0.5, Daten.ZELLE, KANTE_BREIT) # Niedrige Stufen bleiben steil.
		var f := clampf((innen - 0.25) / breit + 1.0, 0.0, 1.0)
		_d.hoehen[i] = lerpf(alt, _ziel_hoehe, f)
		var ort := Vector2i(i % n, i / n)
		gesamt = gesamt.expand(ort).expand(ort + Vector2i.ONE) if gesamt.has_area() else Rect2i(ort, Vector2i.ONE)
	_merke(gesamt)


func _forme_hang(r: Rect2i, ort: Vector2, dt: float) -> void:
	match hang:
		Hang.VORSPRUNG:
			_zeichne_vorsprung(r, ort)
		Hang.AUSBEULEN:
			_beule_aus(r, ort, HUB * 0.5 * staerke * dt * (-1.0 if umkehren else 1.0))
		Hang.STEILER when not umkehren:
			_mache_steiler(r, ort, minf(staerke * dt * 8.0, 1.0))
		Hang.ZERKLUEFTEN when not umkehren:
			_zerkluefte(r, ort)
		_:
			_glaette(r, ort, clampf(staerke * dt * 20.0, 0.0, 1.0))


## Ebene Flaeche im Umriss des Pinsels, die ringsum weich in den Hang auslaeuft. Der Hang darueber bleibt stehen,
## umgekehrt der darunter.
func _zeichne_vorsprung(r: Rect2i, ort: Vector2) -> void:
	ebenen |= Daten.Ebene.HOEHE
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	var franst := _ausfransung() * 1.6
	var breit := maxf(hang_uebergang, Daten.ZELLE)
	_hang_rauschen.frequency = clampf(0.35 / radius, 0.03, 0.2)
	for z in range(r.position.y, r.end.y):
		var pz := z * Daten.ZELLE - halb
		for x in range(r.position.x, r.end.x):
			var px := x * Daten.ZELLE - halb
			var innen := radius - _entfernung(px - ort.x, pz - ort.y) - _hang_rauschen.get_noise_2d(px, pz) * franst
			var i := z * n + x
			if innen <= _maske[i] or innen <= -breit * 2.0:
				continue
			_maske[i] = innen
			var alt := _alt_h[i]
			# Weiches Maximum aus Hang und Flaeche: Wo beide sich treffen, entsteht eine Kehle statt eines Knicks.
			# Je steiler die Wand, desto hoeher muss sie reichen, damit sie gleich breit wird.
			var steil := Vector2(_alt_h[z * n + mini(x + 1, n - 1)] - _alt_h[z * n + maxi(x - 1, 0)], _alt_h[mini(z + 1, n - 1) * n + x] - _alt_h[maxi(z - 1, 0) * n + x]).length() / (2.0 * Daten.ZELLE)
			var kehle := minf(steil * HANG_KEHLE, 1.5)
			var rund := pow(maxf(kehle - absf(alt - _ziel_hoehe), 0.0), 2.0) / (4.0 * kehle) if kehle > 0.0 else 0.0
			var ziel := minf(alt, _ziel_hoehe) - rund if umkehren else maxf(alt, _ziel_hoehe) + rund
			# Je tiefer es hinabgeht, desto mehr Platz braucht die Rundung, sonst knickt sie an steilen Waenden doch ab.
			var weit := minf(breit + absf(alt - _ziel_hoehe) * 0.5, breit * 2.0)
			_d.hoehen[i] = lerpf(alt, ziel, smoothstep(-weit, 0.0, innen))


## So weit weicht der Umriss eines Vorsprungs hoechstens vom Kreis ab.
func _ausfransung() -> float:
	return radius * 0.45 * unruhe


## Hoehe vor dem Strich an einer Stelle zwischen den Rasterpunkten.
func _alte_hoehe(x: float, z: float) -> float:
	var n := _d.punkte()
	x = clampf(x, 0.0, n - 1.001)
	z = clampf(z, 0.0, n - 1.001)
	var i := int(z) * n + int(x)
	var fx := x - int(x)
	return lerpf(lerpf(_alt_h[i], _alt_h[i + 1], fx), lerpf(_alt_h[i + n], _alt_h[i + n + 1], fx), z - int(z))


## Wohin es unter dem Pinsel im Ganzen hinabgeht, als Richtung mit Laenge 1. Null auf ebenem Boden.
func _hangabwaerts(ort: Vector2) -> Vector2:
	const TEILE := 4
	var mitte := (ort + Vector2.ONE * _d.groesse * 0.5) / Daten.ZELLE
	var weit := maxf(radius, 1.0) / Daten.ZELLE / TEILE
	var summe := Vector2.ZERO
	var gewicht := 0.0
	for z in range(-TEILE, TEILE + 1):
		for x in range(-TEILE, TEILE + 1):
			summe += Vector2(x, z) * _alte_hoehe(mitte.x + x * weit, mitte.y + z * weit)
			gewicht += x * x
	var steigung := summe / (gewicht * weit * Daten.ZELLE)
	return -steigung.normalized() if steigung.length() > HANG_AB else Vector2.ZERO


## Verschiebt den Hang waagerecht. Anders als beim Anheben bleiben Fuss und Oberkante so hoch, wie sie sind.
## Gerechnet wird immer vom Zustand vor dem Strich aus, sonst verschwimmt der Hang mit jedem Abdruck.
func _beule_aus(r: Rect2i, ort: Vector2, weit: float) -> void:
	var hinab := _hangabwaerts(ort)
	if hinab == Vector2.ZERO:
		return
	ebenen |= Daten.Ebene.HOEHE
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			var f := 1.0 - _entfernung(x * Daten.ZELLE - halb - ort.x, dz) / radius
			if f <= 0.0:
				continue
			f = f * f * (3.0 - 2.0 * f)
			var i := z * n + x
			_maske[i] = maxf(_maske[i], f)
			var schub := (Vector2(_schub_x[i], _schub_z[i]) + hinab * weit * f).limit_length(radius * HANG_SCHUB * _maske[i])
			_schub_x[i] = schub.x
			_schub_z[i] = schub.y
			_d.hoehen[i] = _alte_hoehe(x - schub.x / Daten.ZELLE, z - schub.y / Daten.ZELLE)


## Zieht alles ueber der Hoehe des ersten Klicks hinauf und alles darunter hinab, aber nie ueber Oberkante und Fuss
## hinaus. Ginge es nach der Mitte des Pinsels, wuerfe jede unruhige Handbewegung eine Falte.
func _mache_steiler(r: Rect2i, ort: Vector2, kraft: float) -> void:
	ebenen |= Daten.Ebene.HOEHE
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	var h := _d.hoehen
	var fuss := INF
	var kante := -INF
	var anteile := {}
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			var f := 1.0 - _entfernung(x * Daten.ZELLE - halb - ort.x, dz) / radius
			if f > 0.0:
				var i := z * n + x
				anteile[i] = f * f * (3.0 - 2.0 * f)
				fuss = minf(fuss, _alt_h[i])
				kante = maxf(kante, _alt_h[i])
	var quelle := h.duplicate()
	for i: int in anteile:
		# Ist die Wand nur noch eine Zelle breit, bekommt ihr Fuss Zaehne. Darum hoert es vorher auf.
		var x := i % n
		var z := i / n
		var steigung := Vector2(quelle[z * n + mini(x + 1, n - 1)] - quelle[z * n + maxi(x - 1, 0)], quelle[mini(z + 1, n - 1) * n + x] - quelle[maxi(z - 1, 0) * n + x]).length() / (2.0 * Daten.ZELLE)
		anteile[i] *= 1.0 - smoothstep(HANG_STEIL * 0.6, HANG_STEIL, steigung)
		var neu: float = h[i] + (h[i] - _ziel_hoehe) * kraft * anteile[i]
		h[i] = clampf(neu, minf(fuss, h[i]), maxf(kante, h[i]))


## Rinnen und Rippen im Hang. Ebener Boden bleibt glatt, weil auch hier nur waagerecht verschoben wird.
func _zerkluefte(r: Rect2i, ort: Vector2) -> void:
	var hinab := _hangabwaerts(ort)
	if hinab == Vector2.ZERO:
		return
	ebenen |= Daten.Ebene.HOEHE
	_hang_rauschen.frequency = 0.09
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	var tief := minf(HANG_RISSE, radius * HANG_SCHUB) * 1.8 # Das Rauschen erreicht selten mehr als 0,55.
	for z in range(r.position.y, r.end.y):
		var pz := z * Daten.ZELLE - halb
		for x in range(r.position.x, r.end.x):
			var px := x * Daten.ZELLE - halb
			var f := clampf((1.0 - _entfernung(px - ort.x, pz - ort.y) / radius) * 2.0, 0.0, 1.0) * staerke
			var i := z * n + x
			if f <= _maske[i]:
				continue
			_maske[i] = f
			var schub := hinab * _hang_rauschen.get_noise_2d(px, pz) * tief * f / Daten.ZELLE
			_d.hoehen[i] = _alte_hoehe(x - schub.x, z - schub.y)


## Zieht das Gelaende auf die Hoehen "soll" entlang des Pfades. "rand" ist die Breite der Boeschung.
func _hoehen_entlang(pfad: PackedVector2Array, soll: PackedFloat32Array, halbe_breite: float, rand: float, raender := PackedFloat32Array()) -> Rect2i:
	ebenen |= Daten.Ebene.HOEHE
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	var naechster := PackedFloat32Array()
	naechster.resize(n * n)
	naechster.fill(INF)
	var h := _d.hoehen
	var gesamt := Rect2i()
	# Die Strasse, an der diese ansetzt, behaelt ihre Hoehe. Zu ihrem Rand hin geht es weich ueber.
	var schutz := {}
	for p in partner:
		var stueck := _stueck_um(p.pfad, p.ort, halbe_breite * 2.0 + p.radius + 6.0)
		var um := _d.bereich_um(p.ort, halbe_breite * 2.0 + p.radius + 6.0)
		for z in range(um.position.y, um.end.y):
			for x in range(um.position.x, um.end.x):
				var ab := _abstand_zu(stueck, Vector2(x * Daten.ZELLE - halb, z * Daten.ZELLE - halb))
				if ab < p.radius:
					schutz[z * n + x] = minf(schutz.get(z * n + x, 1.0), smoothstep(p.radius * 0.3, p.radius, ab))
	for s in range(1, pfad.size()):
		var a := pfad[s - 1]
		var ab := pfad[s] - a
		var laenge2 := maxf(ab.length_squared(), 0.000001)
		var r := _d.bereich_zwischen(a, pfad[s], halbe_breite + rand)
		if not r.has_area():
			continue
		gesamt = gesamt.merge(r) if gesamt.has_area() else r
		for z in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var p := Vector2(x * Daten.ZELLE - halb, z * Daten.ZELLE - halb) - a
				var t := clampf(p.dot(ab) / laenge2, 0.0, 1.0)
				var e := (p - ab * t).length()
				var i := z * n + x
				if e >= naechster[i] or e >= halbe_breite + rand:
					continue
				naechster[i] = e
				var breit := lerpf(raender[s - 1], raender[s], t) if raender else rand
				var f := 1.0 - smoothstep(halbe_breite, halbe_breite + breit, e)
				if schutz:
					f *= schutz.get(i, 1.0)
				h[i] = lerpf(_alt_h[i], lerpf(soll[s - 1], soll[s], t), f)
	return gesamt

#endregion

#region Boden

func _filtert_neigung() -> bool:
	return werkzeug in [Werkzeug.BODEN, Werkzeug.TOENUNG] and (neigung_von > 0.0 or neigung_bis < 90.0)


## 1, wo die Neigung des Bodens im eingestellten Bereich liegt, an seinen Grenzen weich.
func _passt_neigung(x: int, z: int) -> float:
	var n := _d.punkte()
	var links := maxi(x - 1, 0)
	var rechts := mini(x + 1, n - 1)
	var oben := maxi(z - 1, 0)
	var unten := mini(z + 1, n - 1)
	var gefaelle := Vector2((_alt_h[z * n + rechts] - _alt_h[z * n + links]) / (rechts - links), (_alt_h[unten * n + x] - _alt_h[oben * n + x]) / (unten - oben)) / Daten.ZELLE
	var grad := rad_to_deg(atan(gefaelle.length()))
	var f := 1.0
	if neigung_von > 0.0:
		f = smoothstep(neigung_von - NEIGUNG_WEICH, neigung_von + NEIGUNG_WEICH, grad)
	if neigung_bis < 90.0:
		f *= 1.0 - smoothstep(neigung_bis - NEIGUNG_WEICH, neigung_bis + NEIGUNG_WEICH, grad)
	return f


func _male(r: Rect2i, ort: Vector2, ziel: int, kraft: float) -> void:
	ebenen |= Daten.Ebene.BODEN
	var filtert := _filtert_neigung()
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			var f := clampf(radius - _entfernung(x * Daten.ZELLE - halb - ort.x, dz) + 0.5, 0.0, 1.0) * kraft
			if filtert and f > 0.0:
				f *= _passt_neigung(x, z)
			var i := z * n + x
			if f > _maske[i]:
				_setze_boden(i, ziel, f, _maske, _bedecke_hang(i, x, z, ziel, f))


## Laesst gemalten Boden an einem Abhang den Fels bedecken. Gemalter Fels, Umschalt und der Radierer legen ihn wieder frei.
## Liefert, wie stark der Boden dafuer zu mischen ist: Was bisher unter dem Fels lag, darf nicht mit durchscheinen.
func _bedecke_hang(i: int, x: int, z: int, ziel: int, f: float) -> float:
	var alt := _alt_deckung[i] / 255.0 if _alt_deckung else 0.0
	if umkehren or werkzeug == Werkzeug.RADIERER or ziel == Daten.Boden.FELS:
		if alt > 0.0:
			_d.hang_deckung[i] = roundi(alt * (1.0 - f) * 255.0)
		return f
	if not _ist_abhang(x, z):
		return f
	var neu := 1.0 - (1.0 - alt) * (1.0 - f)
	_d.stelle_deckung_bereit()
	_d.hang_deckung[i] = roundi(neu * 255.0)
	return f / neu


func _ist_abhang(x: int, z: int) -> bool:
	var n := _d.punkte()
	var i := z * n + x
	var h := _alt_h[i]
	var quer := maxf(absf(_alt_h[i - 1] - h) if x > 0 else 0.0, absf(_alt_h[i + 1] - h) if x < n - 1 else 0.0)
	var laengs := maxf(absf(_alt_h[i - n] - h) if z > 0 else 0.0, absf(_alt_h[i + n] - h) if z < n - 1 else 0.0)
	return rad_to_deg(atan(sqrt(quer * quer + laengs * laengs) / Daten.ZELLE)) > fels_ab - HANG_BEMALT


## Mischt einen Punkt vom Zustand vor dem Strich zum Zielboden. Mehrfaches Uebermalen haeuft sich nicht auf. "deckend"
## mischt staerker, als die Maske sagt, siehe _bedecke_hang().
func _setze_boden(i: int, ziel: int, f: float, maske: PackedFloat32Array, deckend := -1.0) -> void:
	if f <= maske[i]:
		return
	maske[i] = f
	if deckend >= 0.0:
		f = deckend
	var a := _d.boden_a
	var b := _d.boden_b
	var k := i * 4
	for c in 4:
		a[k + c] = roundi(_alt_a[k + c] * (1.0 - f))
		if c < 3:
			b[k + c] = roundi(_alt_b[k + c] * (1.0 - f))
	if _alt_c:
		var c_ := _d.boden_c
		var d_ := _d.boden_d
		for c in 4:
			c_[k + c] = roundi(_alt_c[k + c] * (1.0 - f))
			d_[k + c] = roundi(_alt_d[k + c] * (1.0 - f))
		if _alt_e:
			var e_ := _d.boden_e
			var f_ := _d.boden_f
			for c in 4:
				e_[k + c] = roundi(_alt_e[k + c] * (1.0 - f))
				f_[k + c] = roundi(_alt_f[k + c] * (1.0 - f))
			if ziel >= 20:
				f_[k + ziel - 20] = mini(255, f_[k + ziel - 20] + roundi(255.0 * f))
			elif ziel >= 16:
				e_[k + ziel - 16] = mini(255, e_[k + ziel - 16] + roundi(255.0 * f))
		if ziel >= 16:
			pass # Schon erledigt.
		elif ziel >= 12:
			d_[k + ziel - 12] = mini(255, d_[k + ziel - 12] + roundi(255.0 * f))
		elif ziel >= 8:
			c_[k + ziel - 8] = mini(255, c_[k + ziel - 8] + roundi(255.0 * f))
	if ziel > 0 and ziel <= 4:
		a[k + ziel - 1] = mini(255, a[k + ziel - 1] + roundi(255.0 * f))
	elif ziel > 4 and ziel < 8:
		b[k + ziel - 5] = mini(255, b[k + ziel - 5] + roundi(255.0 * f))
	if f >= 0.5 and ziel != Daten.Boden.WIESE and ziel != Daten.Boden.WALDBODEN:
		b[k + 3] = 0 # Auf Wegen, Sand und Fels waechst kein hohes Gras.


## Waechst ein Abhang durch einen Strich, bekommt der neue Teil dessen Textur. Sonst stuende dort ploetzlich der Standard.
func _fuehre_hangtextur_weiter() -> void:
	var n := _d.punkte()
	var r := bereich.grow(Haenge.SPRUNG).intersection(_d.alles())
	var steil := Haenge.steile(_d.hoehen, n, r, fels_ab)
	var war_steil := Haenge.steile(_alt_h, n, r, fels_ab)
	var breit := r.size.x
	var offen := PackedInt32Array() # Stellen im Ausschnitt, von denen aus es weitergeht.
	var k := steil.find(1)
	while k >= 0:
		if _d.hang_art[(r.position.y + k / breit) * n + r.position.x + k % breit]:
			offen.append(k)
		k = steil.find(1, k + 1)
	var neu := PackedInt32Array()
	var stelle := 0
	# Erst ueber alles, was gerade steil geworden ist, dann noch ein Saum ringsum wie in terrain_haenge.gd.
	for ring in Haenge.SAUM + 1:
		if ring == 1:
			offen = neu.duplicate()
			stelle = 0
		var ende := offen.size()
		while stelle < (offen.size() if ring == 0 else ende):
			var i := offen[stelle]
			stelle += 1
			var x := i % breit
			var z := i / breit
			var art := _d.hang_art[(r.position.y + z) * n + r.position.x + x]
			for nz in range(maxi(z - 1, 0), mini(z + 1, r.size.y - 1) + 1):
				for nx in range(maxi(x - 1, 0), mini(x + 1, breit - 1) + 1):
					var j := nz * breit + nx
					var ziel := (r.position.y + nz) * n + r.position.x + nx
					if _d.hang_art[ziel] or war_steil[j] or (ring == 0) != (steil[j] == 1):
						continue
					_d.hang_art[ziel] = art
					offen.append(j)
					neu.append(j)
	if neu:
		_merke(r)
		ebenen |= Daten.Ebene.BODEN


func _male_gras(r: Rect2i, ort: Vector2, an: bool) -> void:
	ebenen |= Daten.Ebene.GRAS
	var form := Daten.als_grasbytes(Vector4(gras_bueschel, gras_hoehe, gras_breite, gras_halme))
	if an and (_d.gras_form or form != Daten.als_grasbytes(Daten.UEBLICHES_GRAS)):
		_d.stelle_grasform_bereit()
	else:
		form.clear()
	var art := -1
	if an and (gras_typ or _d.gras_art):
		_d.stelle_grasart_bereit()
		art = _d.gras_nummer(gras_typ)
		if art < 0:
			return
	var b := _d.boden_b
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			if _entfernung(x * Daten.ZELLE - halb - ort.x, dz) <= radius:
				b[(z * n + x) * 4 + 3] = 255 if an else 0
				if art >= 0:
					_d.gras_art[z * n + x] = art
				if form:
					for c in 4:
						_d.gras_form[(z * n + x) * 4 + c] = form[c]


## Fuehrt eine Strasse an ihren Enden auf die Hoehe ihrer Verbinder und an Kreuzungen auf die der Strasse, die dort schon
## liegt. Nach ein paar Metern liegt sie wieder auf dem Boden.
func _hebe_enden(pfad: PackedVector2Array, soll: PackedFloat32Array, hoeher: PackedFloat32Array) -> PackedFloat32Array:
	const HOECHSTENS := 4.0 # Mehr waere keine Tuerschwelle, sondern ein Balkon.
	const WEIT := 4.0
	var ziele: Array[Array] = []
	for ende in 2:
		if is_finite(enden_hoehe[ende]):
			ziele.append([0 if ende == 0 else pfad.size() - 1, enden_hoehe[ende], 0.0])
	for p in partner:
		var stelle := 0
		for i in pfad.size():
			if pfad[i].distance_squared_to(p.ort) < pfad[stelle].distance_squared_to(p.ort):
				stelle = i
		ziele.append([stelle, _hoehe(p.ort), p.radius])
	for ziel in ziele:
		var stelle: int = ziel[0]
		var ab: float = ziel[1] - soll[stelle] - (hoeher[stelle] if hoeher else 0.0)
		if (absf(ab) > HOECHSTENS and ziel[2] == 0.0) or absf(ab) < 0.005:
			continue
		if hoeher.is_empty():
			hoeher.resize(pfad.size())
		var auslauf := maxf(WEIT, absf(ab) * 5.0)
		for richtung: int in [-1, 1]:
			var weg := 0.0
			var k := stelle if richtung > 0 else stelle - 1
			while k >= 0 and k < pfad.size():
				if k != stelle:
					weg += pfad[k].distance_to(pfad[k - richtung])
				hoeher[k] += ab * (1.0 - smoothstep(ziel[2], ziel[2] + auslauf, weg))
				k += richtung
	return hoeher


func _strasse(pfad: PackedVector2Array) -> Rect2i:
	var r := Rect2i()
	if pfad.size() == 1:
		pfad = PackedVector2Array([pfad[0], pfad[0] + Vector2(0.01, 0)])
	var mehr := Linien.ausschlag(radius, ungenau)
	if mehr > 0.0:
		_rand_rauschen.seed = 11 + ungenau_form
		_rand_rauschen.frequency = 0.11
		_rand_rauschen.fractal_octaves = 2
		_rand_rauschen.fractal_lacunarity = 3.0 # Weite Boegen, darauf kleine Zacken. Staerkere loesten sich als Flecken ab.
		_rand_rauschen.fractal_gain = 0.3
	if strasse_ebnen:
		# Hoehen entlang der Mitte glaetten: Aus einer Gelaendestufe wird so von selbst eine Rampe.
		pfad = _mit_ende(verteile(pfad, 0.5), pfad[-1])
		var soll := PackedFloat32Array()
		for p in pfad:
			soll.append(_hoehe(p))
		for durchgang in 3:
			soll = _mittle(soll, 5)
		# Erst nach dem Glaetten, sonst zoege ein verschobener Punkt seine Nachbarn mit.
		var hoeher := _hebe_enden(pfad, soll, TerrainLinie.hub_entlang(pfad, hub_punkte, hub))
		var raender := PackedFloat32Array()
		var breitester := BOESCHUNG
		for i in hoeher.size():
			soll[i] += hoeher[i]
			# Hohe Daemme und tiefe Einschnitte laufen breiter aus.
			raender.append(clampf(BOESCHUNG + (absf(hoeher[i]) - 0.5) * 1.3, BOESCHUNG, UFER_HANG))
			breitester = maxf(breitester, raender[-1])
		r = _hoehen_entlang(pfad, soll, radius + 0.25 + mehr, breitester, raender)
	ebenen |= Daten.Ebene.BODEN
	for p in partner:
		p.weit = (radius + mehr + p.radius) * 2.0 + 4.0
		p.stueck = _stueck_um(p.pfad, p.ort, p.weit + 2.0)
		var eigene := _arme(_stueck_um(pfad, p.ort, 6.0), p.ort)
		var andere := _arme(p.stueck, p.ort)
		p.sperre = Vector2.ZERO
		if eigene.size() == 1 and andere.size() == 2 and andere[0].dot(andere[1]) < -0.5:
			p.sperre = eigene[0]
			p.quer = (andere[1] - andere[0]).orthogonal()
			p.quer *= signf(p.quer.dot(eigene[0]))
	for p in partner:
		var ecke := _runde_ecken(pfad, p)
		r = r.merge(ecke) if r.has_area() and ecke.has_area() else r
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	for s in range(1, pfad.size()):
		var teil := _d.bereich_zwischen(pfad[s - 1], pfad[s], radius + 0.5 + mehr)
		if not teil.has_area():
			continue
		r = r.merge(teil) if r.has_area() else teil
		for z in range(teil.position.y, teil.end.y):
			for x in range(teil.position.x, teil.end.x):
				var p := Vector2(x * Daten.ZELLE - halb, z * Daten.ZELLE - halb)
				var e := p.distance_to(Geometry2D.get_closest_point_to_segment(p, pfad[s - 1], pfad[s]))
				if e >= radius + 0.5 + mehr:
					continue
				if mehr > 0.0 and e > radius - 0.5 - mehr:
					e -= mehr * _randversatz(p, pfad, s)
				var f := clampf(radius - e + 0.5, 0.0, 1.0)
				if partner and f > _maske[z * n + x]:
					f = minf(f, _neben_partner(p))
				_setze_boden(z * n + x, boden, f, _maske)
	return r


## Fuellt die spitzen Winkel, in denen diese Strasse auf eine andere trifft, mit einem Bogen.
func _runde_ecken(pfad: PackedVector2Array, p: Dictionary) -> Rect2i:
	var schmal := minf(radius, p.radius)
	var weit: float = maxf(radius, p.radius) * 2.0 + 3.0
	var eigener := _stueck_um(pfad, p.ort, weit + 2.0)
	var anderer := _stueck_um(p.pfad, p.ort, weit + 2.0)
	var bogen := clampf(schmal * 2.5, 1.5, 6.0)
	var winkel: Array[PackedVector2Array] = []
	for u in _arme(eigener, p.ort):
		for v in _arme(anderer, p.ort):
			if absf(u.cross(v)) > 0.15: # Sonst laufen beide in dieselbe Richtung weiter.
				winkel.append(PackedVector2Array([u, v]))
	var r := _d.bereich_um(p.ort, weit)
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ort := Vector2(x * Daten.ZELLE - halb, z * Daten.ZELLE - halb)
			var ab: Vector2 = ort - p.ort
			var hier := 0.0
			for w in winkel: # Nur zwischen zwei Armen, nicht aussen herum.
				var gross := w[0].cross(w[1])
				if ab.cross(w[1]) / gross > 0.0 and w[0].cross(ab) / gross > 0.0:
					hier = maxf(hier, bogen * minf(absf(gross) * 1.3, 1.0))
			hier *= 1.0 - smoothstep(weit * 0.6, weit, ab.length())
			if hier < 0.05:
				continue
			var a := _abstand_zu(eigener, ort) - radius
			var b: float = _abstand_zu(anderer, ort) - p.radius
			var h := maxf(hier - absf(a - b), 0.0) / hier
			if h <= 0.0:
				continue
			var aussen := minf(a, b) - h * h * hier * 0.25
			_setze_boden(z * n + x, boden, minf(clampf(0.5 - aussen, 0.0, 1.0), _neben_partner(ort)), _maske)
	return r


## Das Stueck eines Verlaufs rund um einen Ort darauf. Der Ort ist darin selbst ein Punkt.
static func _stueck_um(pfad: PackedVector2Array, ort: Vector2, weit: float) -> PackedVector2Array:
	var aus := PackedVector2Array()
	for i in range(1, pfad.size()):
		var ab := Geometry2D.get_closest_point_to_segment(ort, pfad[i - 1], pfad[i]).distance_to(ort)
		if ab < weit:
			if aus.is_empty() or aus[-1] != pfad[i - 1]:
				aus.append(pfad[i - 1])
			if ab < 0.02 and not aus.has(ort) and pfad[i] != ort:
				aus.append(ort)
			aus.append(pfad[i])
	return aus


static func _abstand_zu(pfad: PackedVector2Array, ort: Vector2) -> float:
	var aus := INF
	for i in range(1, pfad.size()):
		aus = minf(aus, Geometry2D.get_closest_point_to_segment(ort, pfad[i - 1], pfad[i]).distance_squared_to(ort))
	return sqrt(aus)


## Wohin ein Verlauf von diesem Ort aus weitergeht: eine Richtung an seinem Ende, zwei in der Mitte.
static func _arme(pfad: PackedVector2Array, ort: Vector2) -> PackedVector2Array:
	var stelle := 0
	for i in pfad.size():
		if pfad[i].distance_squared_to(ort) < pfad[stelle].distance_squared_to(ort):
			stelle = i
	var aus := PackedVector2Array()
	for schritt: int in [-1, 1]:
		var k := stelle
		while k + schritt >= 0 and k + schritt < pfad.size() and pfad[k].distance_to(ort) < 2.0:
			k += schritt
		if pfad[k].distance_to(ort) > 0.6:
			aus.append((pfad[k] - ort).normalized())
	return aus


## 0 auf einer Strasse, an der diese ansetzt, 1 daneben. So behaelt die andere ihren Belag. Der eigene reicht unter ihren
## Rand, damit dazwischen kein Gras durchscheint.
func _neben_partner(ort: Vector2) -> float:
	var f := 1.0
	for p in partner:
		if ort.distance_to(p.ort) < p.weit:
			f = minf(f, clampf(_abstand_zu(p.stueck, ort) - p.radius + 1.0, 0.0, 1.0))
			# Muendet sie nur ein, ragt sie auf der anderen Seite nicht heraus.
			if p.sperre and (ort - p.ort).dot(p.sperre) < 0.0 and (ort - p.ort).dot(p.quer) < 0.0:
				f = 0.0
	return f


## Wie weit der Rand einer ungenauen Strasse hier nach aussen (1) oder innen (-1) rueckt. Es haengt am Ort auf der Karte: Wer
## einen Punkt verschiebt, veraendert den Rand nur dort. Links und rechts sind verschieden, sonst schwankte nur die Breite.
func _randversatz(p: Vector2, pfad: PackedVector2Array, s: int) -> float:
	const SEITE := Vector2(311.0, 173.0)
	var quer := (pfad[s] - pfad[s - 1]).normalized().cross(p - pfad[s]) / radius
	var links := _rand_rauschen.get_noise_2dv(p)
	var rechts := _rand_rauschen.get_noise_2dv(p + SEITE)
	var aus := clampf(lerpf(links, rechts, smoothstep(-0.7, 0.7, quer)) * 2.2, -1.0, 1.0)
	for ende in verbinder.size(): # Vor einer Tuer hat sie ihre volle Breite.
		if verbinder[ende]:
			aus *= smoothstep(radius, radius + 4.0, p.distance_to(pfad[-ende]))
	for andere in partner: # Ebenso an Kreuzungen.
		aus *= smoothstep(andere.radius, andere.radius + 4.0, p.distance_to(andere.ort))
	return aus

#endregion

#region Wasser

func _malt_teich() -> bool:
	return teich and werkzeug == Werkzeug.SEE


func _art() -> int:
	if _malt_teich():
		return Daten.teichart(teich_klar, _uferhoch)
	match werkzeug:
		Werkzeug.FLUSS: return Daten.Wasserart.FLUSS
		Werkzeug.MEER: return Daten.Wasserart.MEER
	return Daten.Wasserart.SEE


func _boeschung() -> float:
	return STRAND if werkzeug == Werkzeug.MEER else BOESCHUNG


## Die gewuenschte Tiefe an einem Ort, je nach Einstellung fest oder wechselnd.
func zieltiefe(ort: Vector2) -> float:
	var t := tiefe
	match tiefe_modus:
		Tiefe.VON_BIS:
			# Weite Mulden und Untiefen, etwa alle 25 m.
			_tiefen_rauschen.frequency = 0.022
			var n := clampf(_tiefen_rauschen.get_noise_2dv(ort) * 1.7 + 0.5, 0.0, 1.0)
			t = lerpf(minf(tiefe_von, tiefe_bis), maxf(tiefe_von, tiefe_bis), n * n * (3.0 - 2.0 * n))
		Tiefe.NATUERLICH:
			# Kleinere Unebenheiten, etwa alle 8 m.
			_tiefen_rauschen.frequency = 0.07
			t = tiefe * (1.0 + schwankung * clampf(_tiefen_rauschen.get_noise_2dv(ort) * 1.8, -1.0, 1.0))
	return clampf(t, MIN_TIEFE, MAX_TIEFE[Daten.Wasserart.SEE if _malt_teich() else _art()])


## Wie tief es "weg" Meter vom Ufer entfernt hoechstens sein kann, gemessen ab Uferhoehe.
static func ufertiefe(weg: float, art: int, begehbar: bool) -> float:
	if art == Daten.Wasserart.MEER:
		# Flacher Strand, danach faellt der Grund steiler ab.
		if weg < STRAND:
			return weg * 0.3
		return STRAND * 0.3 + (weg - STRAND) * (UFER_STEIGUNG if begehbar else STEILUFER)
	return weg * (UFER_STEIGUNG if begehbar else STEILUFER)


## So breit muss ein Gewaesser sein, damit die Mitte diese Tiefe erreicht.
static func noetige_breite(tief: float, art: int, begehbar: bool, uferhoch := UFER) -> float:
	var ab := tief + uferhoch
	var steil := UFER_STEIGUNG if begehbar else STEILUFER
	if art == Daten.Wasserart.MEER:
		return 2.0 * (STRAND + maxf(ab - STRAND * 0.3, 0.0) / steil) + 1.5
	if art == Daten.Wasserart.FLUSS:
		return 2.0 * ab / (0.9 * steil)
	return 2.0 * ab / steil + 1.5


func _male_see(r: Rect2i, ort: Vector2) -> void:
	ebenen |= Daten.Ebene.HOEHE | Daten.Ebene.WASSER | Daten.Ebene.BODEN | Daten.Ebene.GRAS
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	var rand := _boeschung()
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			var e := _entfernung(x * Daten.ZELLE - halb - ort.x, dz)
			var i := z * n + x
			if umkehren:
				if e <= radius:
					_schuette_zu(i)
				continue
			# Die Maske merkt sich, wie nah der Strich diesem Punkt schon gekommen ist.
			var naehe := radius + rand - e
			if naehe > _maske[i]:
				_maske[i] = naehe
				if e < radius:
					_d.wasser_soll[i] = tiefe # Vorschau, den genauen Wert setzt _forme_grund().
				_forme_ufer(i, e, _ziel_hoehe, false)


## Rundet Ecken, Spitzen und Kerben am Ufer. Wo Wasser hinzukommt, entstehen Grund und Sand, wo es weicht, ein flaches Ufer.
func _glaette_ufer(r: Rect2i, ort: Vector2) -> void:
	if _alt_w.is_empty():
		return
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2(x * Daten.ZELLE - halb, z * Daten.ZELLE - halb)
			var i := z * n + x
			var f := clampf((1.0 - p.distance_to(ort) / radius) * 2.0, 0.0, 1.0) * staerke
			if f <= _maske[i]:
				continue
			_maske[i] = f
			var ziel := _ufer.ziel(i)
			if ziel.is_empty():
				continue
			f *= _abseits_der_faelle(p)
			var schub: float = (ziel.neu - ziel.alt) * f
			if absf(schub) > 0.05:
				_verschiebe_ufer(i, ziel.alt, ziel.alt + schub, ziel.spiegel, ziel.quelle)


## An einem Wasserfall passt alles genau zusammen, dort bleibt das Ufer, wie es ist.
func _abseits_der_faelle(p: Vector2) -> float:
	var aus := 1.0
	for k in range(0, _alt_faelle.size(), 4):
		var a := Vector2(_alt_faelle[k], _alt_faelle[k + 1])
		var b := Vector2(_alt_faelle[k + 2], _alt_faelle[k + 3])
		if p.distance_squared_to((a + b) * 0.5) < 900.0:
			aus = minf(aus, smoothstep(1.5, 3.5, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))))
	return aus


## Der Punkt lag "vorher" Meter im Wasser (negativ: an Land) und soll nun "weg" Meter darin liegen.
func _verschiebe_ufer(i: int, vorher: float, weg: float, spiegel: float, quelle: int) -> void:
	ebenen |= Daten.Ebene.HOEHE | Daten.Ebene.WASSER | Daten.Ebene.BODEN | Daten.Ebene.GRAS
	var war_nass := _alt_w[i] > Daten.KEIN_WASSER
	if war_nass:
		spiegel = _alt_w[i]
		quelle = i
	var art := _alt_art[quelle]
	var soll := _alt_soll[quelle]
	var neu := spiegel + _uferprofil(weg, art, soll)
	if (weg > 0.0) == (vorher > 0.0):
		# Was von der ueblichen Boeschung abweicht, etwa eine Klippe oder ein steiles Ufer, bleibt abseits der Uferlinie stehen.
		var rest := _alt_h[i] - spiegel - _uferprofil(vorher, art, soll)
		neu += rest * smoothstep(0.0, 1.0, absf(vorher)) * smoothstep(0.0, 1.0, absf(weg))
	_d.hoehen[i] = lerpf(_alt_h[i], neu, smoothstep(0.05, 0.2, absf(weg - vorher)))
	# Das Wasser reicht unter die Boeschung, bis der Boden so hoch ist wie das Ufer.
	var bank := Daten.teich_rand(art) / STEILUFER if Daten.ist_teich(art) else UFER / UFER_STEIGUNG
	if weg > -bank:
		if not war_nass:
			_d.wasser[i] = spiegel
			_d.wasser_soll[i] = soll
			_d.wasser_art[i] = art
			if _d.stroemung_x:
				_d.stroemung_x[i] = _alt_stroemung[0][quelle]
				_d.stroemung_z[i] = _alt_stroemung[1][quelle]
		_d.boden_b[i * 4 + 3] = 0
	elif war_nass:
		_d.wasser[i] = Daten.KEIN_WASSER
		_beruhige(i)
	if weg > vorher:
		var n := _d.punkte()
		var grund := _d.boden_bei(Vector2(quelle % n, quelle / n) * Daten.ZELLE - Vector2.ONE * _d.groesse * 0.5)
		if grund != Daten.Boden.WIESE:
			_setze_boden(i, grund, clampf(weg + bank + 0.9, 0.0, 1.0), _maske_ufer)


## Hoehe ueber dem Spiegel, "weg" Meter vom Ufer entfernt im Wasser oder negativ an Land.
static func _uferprofil(weg: float, art: int, soll: float) -> float:
	if Daten.ist_teich(art):
		return minf(-weg * STEILUFER, Daten.teich_rand(art)) if weg <= 0.0 else -minf(weg * STEILUFER, soll)
	if weg <= 0.0:
		return minf(-weg * UFER_STEIGUNG, UFER)
	return -minf(weg * (0.3 if art == Daten.Wasserart.MEER else UFER_STEIGUNG), soll)


func _beruhige(i: int) -> void:
	if _d.stroemung_x:
		_d.setze_stroemung(i, Vector2.ZERO)


## Entfernt Wasser und hebt den Grund wieder auf Uferhoehe.
func _schuette_zu(i: int) -> void:
	var spiegel := _alt_w[i]
	if spiegel == Daten.KEIN_WASSER:
		return
	_d.wasser[i] = Daten.KEIN_WASSER
	_beruhige(i)
	var war_teich := Daten.ist_teich(_alt_art[i])
	_d.hoehen[i] = maxf(_alt_h[i], spiegel + (Daten.teich_rand(_alt_art[i]) if war_teich else UFER))
	_setze_boden(i, Daten.Boden.WIESE, 1.0, _maske_ufer)
	if war_teich:
		_toene_grund(i, 0.0)


## Formt Becken, Ufer und Boeschung an einem Punkt mit Abstand "e" zur Mitte des Gewaessers.
## Bei Seen und Meeren ist das die Vorschau, den endgueltigen Grund legt _forme_grund().
func _forme_ufer(i: int, e: float, spiegel: float, muendet: bool, extra_tiefe := 0.0) -> void:
	var alt := _alt_h[i]
	var war_wasser := _alt_w[i] > alt
	var art := _art()
	var rand := _boeschung()
	if e < radius:
		var ab: float
		var grund := _d.wasser_soll[i] + _uferhoch
		if art == Daten.Wasserart.FLUSS:
			# Reicht die Breite nicht, wird das Ufer steiler, ausser es soll begehbar bleiben.
			var steil := UFER_STEIGUNG
			if not ufer_begehbar:
				steil = clampf(grund / (radius * 0.75), UFER_STEIGUNG, 4.0)
			grund = minf(grund, radius * 0.9 * steil) + extra_tiefe
			ab = minf((radius - e) * steil, grund)
		else:
			ab = minf(ufertiefe(radius - e, art, ufer_begehbar and not _malt_teich()), grund)
		var soll := spiegel + _uferhoch - ab
		_d.hoehen[i] = minf(soll, alt) if war_wasser else soll
		# Ein Fluss, der in einen See muendet, uebernimmt dessen hoeheren Spiegel.
		_d.wasser[i] = maxf(spiegel, _alt_w[i]) if muendet and war_wasser else spiegel
		if not (muendet and war_wasser):
			_d.wasser_art[i] = art
			if art != Daten.Wasserart.FLUSS:
				_beruhige(i)
		_d.boden_b[i * 4 + 3] = 0
	elif war_wasser:
		return
	else:
		_d.hoehen[i] = lerpf(alt, spiegel + _uferhoch, 1.0 - smoothstep(radius, radius + rand, e))
	if sandufer and not _malt_teich():
		var strand := rand * 0.75 if art == Daten.Wasserart.MEER else 0.4
		_setze_boden(i, _uferboden(i) if art == Daten.Wasserart.FLUSS else Daten.Boden.SAND, clampf(radius - e + strand + 0.5, 0.0, 1.0), _maske_ufer)


## Legt nach einem Strich den endgueltigen Grund: Je weiter das Ufer weg ist, desto tiefer darf es werden.
## Aeltere Stellen gleiten weich in die neue Form, von Hand geformter Grund behaelt seine Huegel.
func _forme_grund() -> void:
	var zone_ := _zone_am_ufer()
	var neu := _uferabstand(_d.wasser, zone_)
	var alt := _uferabstand(_alt_w, zone_)
	var n := _d.punkte()
	var halb := Vector2.ONE * _d.groesse * 0.5
	var rand := _boeschung()
	const VERSATZ := 0.75 # Vom letzten trockenen Punkt bis zur Uferlinie.
	var geaendert := bereich
	var begehbar := ufer_begehbar and not _malt_teich()
	var wasser := _d.wasser
	var arten := _d.wasser_art
	var hoehen := _d.hoehen
	var breit := zone_.size.x
	var darf := PackedByteArray() # Wo dieser Strich etwas mit dem Ufer zu tun hat. Fremde Gewaesser bleiben, wie sie sind.
	darf.resize(breit * zone_.size.y)
	for z in range(zone_.position.y, zone_.end.y):
		var von := z * n + zone_.position.x
		if wasser.slice(von, von + breit).count(Daten.KEIN_WASSER) == breit:
			continue
		var k := (z - zone_.position.y) * breit - 1
		for x in range(zone_.position.x, zone_.end.x):
			k += 1
			var i := z * n + x
			var spiegel := wasser[i]
			var art := arten[i]
			if spiegel == Daten.KEIN_WASSER or art == Daten.Wasserart.FLUSS:
				continue
			var naehe := _maske[i] - rand
			if naehe > 0.0 or absf(neu[k] - alt[k]) >= 0.01 or _alt_w[i] != spiegel:
				darf[k] = 1
			if naehe > 0.0 and not umkehren:
				_d.wasser_soll[i] = zieltiefe(Vector2(x, z) * Daten.ZELLE - halb)
			if naehe > 0.0 and not umkehren:
				# Nahe am Ufer zaehlt der glatte Pinselrand, weiter draussen der Abstand zum naechsten Land.
				hoehen[i] = spiegel + _uferhoch - minf(ufertiefe(maxf(neu[k] - VERSATZ, naehe), art, begehbar), _d.wasser_soll[i] + _uferhoch)
				_lege_teichgrund(i)
				continue
			if _alt_w[i] == Daten.KEIN_WASSER or absf(neu[k] - alt[k]) < 0.01:
				continue
			var fremder_teich := Daten.ist_teich(art)
			var hoch := Daten.teich_rand(art) if fremder_teich else UFER
			var grund := _d.wasser_soll[i] + hoch
			var form_neu := spiegel + hoch - minf(ufertiefe(maxf(neu[k] - VERSATZ, 0.0), art, ufer_begehbar and not fremder_teich), grund)
			var form_alt := spiegel + hoch - minf(ufertiefe(maxf(alt[k] - VERSATZ, 0.0), art, ufer_begehbar and not fremder_teich), grund)
			if absf(form_neu - form_alt) > 0.001:
				# Kleine Abweichungen stammen vom Raster und verschwinden, grosse hat jemand geformt.
				var rest := _alt_h[i] - form_alt
				if absf(rest) < 0.8:
					rest *= 1.0 - smoothstep(0.0, 2.0, absf(neu[k] - alt[k]))
				hoehen[i] = form_neu + rest
				geaendert = geaendert.expand(Vector2i(x, z)).expand(Vector2i(x + 1, z + 1))
	bereich = geaendert
	if begehbar:
		_begrenze_neigung(zone_, darf)


## Legt einen Teich unter Wasser mit Waldboden aus und toent ihn fuer Schlamm fast schwarz. Die Waende zeigen von selbst den
## Fels des Abhangs. Wird aus einem Teich ein See, verschwindet die Toenung.
func _lege_teichgrund(i: int) -> void:
	if not _malt_teich():
		if _alt_w[i] > Daten.KEIN_WASSER and Daten.ist_teich(_alt_art[i]):
			_toene_grund(i, 0.0)
		return
	var tief := (_d.wasser[i] - _d.hoehen[i]) / _d.wasser_soll[i]
	_setze_boden(i, Daten.Boden.WALDBODEN, smoothstep(0.0, 0.5, tief), _maske_ufer)
	_toene_grund(i, smoothstep(0.6, 0.95, tief) * SCHLAMM_DECKT if teich_grund == Grund.SCHLAMM else 0.0)


func _toene_grund(i: int, deckt: float) -> void:
	if _d.toenung.is_empty():
		return
	ebenen |= Daten.Ebene.FARBE
	for c in 4:
		_d.toenung[i * 4 + c] = roundi((SCHLAMM[c] if c < 3 else 1.0) * deckt * 255.0)


## Der Bereich, in dem ein neues Ufer etwas aendern kann: So weit, bis ringsum alles trocken ist, hoechstens EINFLUSS.
func _zone_am_ufer() -> Rect2i:
	const STUECK := 8
	var ganz := bereich.grow(EINFLUSS).intersection(_d.alles())
	var r := bereich.grow(1).intersection(ganz)
	while true:
		var davor := r
		if _ist_nass(Rect2i(r.position.x, r.position.y, r.size.x, 1)): r = r.grow_side(SIDE_TOP, STUECK)
		if _ist_nass(Rect2i(r.position.x, r.end.y - 1, r.size.x, 1)): r = r.grow_side(SIDE_BOTTOM, STUECK)
		if _ist_nass(Rect2i(r.position.x, r.position.y, 1, r.size.y).intersection(ganz)): r = r.grow_side(SIDE_LEFT, STUECK)
		if _ist_nass(Rect2i(r.end.x - 1, r.position.y, 1, r.size.y).intersection(ganz)): r = r.grow_side(SIDE_RIGHT, STUECK)
		r = r.intersection(ganz)
		if r == davor:
			break
	return r


## Ist hier irgendwo Wasser, oder war vor dem Strich welches?
func _ist_nass(r: Rect2i) -> bool:
	var n := _d.punkte()
	for feld: PackedFloat32Array in [_d.wasser, _alt_w]:
		for z in range(r.position.y, r.end.y):
			var i := z * n + r.position.x
			if r.size.x == 1:
				if feld[i] != Daten.KEIN_WASSER:
					return true
			elif feld.slice(i, i + r.size.x).count(Daten.KEIN_WASSER) != r.size.x:
				return true
	return false


## Fuellt den Grund auf, wo er durch diesen Strich steiler als begehbar abfaellt: wo "darf" es sagt und wo ein neues Ufer naeher
## gerueckt ist. Was vorher schon steil war, hat jemand so gewollt.
func _begrenze_neigung(r: Rect2i, darf: PackedByteArray) -> void:
	var n := _d.punkte()
	var b := r.size.x
	var wasser := _d.wasser
	var hoehen := _d.hoehen
	var arten := _d.wasser_art
	var tiefen := _begehbare_tiefe(wasser, hoehen, r)
	var davor := PackedFloat32Array() # Erst wenn es gebraucht wird, meistens ist schon alles flach genug.
	var geaendert := bereich
	for z in r.size.y:
		var i := (z + r.position.y) * n + r.position.x
		if wasser.slice(i, i + b).count(Daten.KEIN_WASSER) == b:
			continue
		var k := z * b
		for x in b:
			var w := wasser[i + x]
			if w == Daten.KEIN_WASSER:
				continue
			var hoehe := w + UFER - tiefen[k + x]
			if hoehe <= hoehen[i + x] + 0.001 or arten[i + x] == Daten.Wasserart.FLUSS:
				continue
			if not darf[k + x]:
				if davor.is_empty():
					davor = _begehbare_tiefe(_alt_w, _alt_h, r)
				if tiefen[k + x] > davor[k + x] - 0.001:
					continue
			hoehen[i + x] = hoehe
			var p := Vector2i(x, z) + r.position
			geaendert = geaendert.expand(p).expand(p + Vector2i.ONE)
	bereich = geaendert


## Wie tief jeder Punkt unter der Uferhoehe hoechstens liegen kann, damit man ueberall hinauskommt. Zwei Durchgaenge ueber das
## Raster genuegen dafuer.
func _begehbare_tiefe(wasser: PackedFloat32Array, hoehen: PackedFloat32Array, r: Rect2i) -> PackedFloat32Array:
	var n := _d.punkte()
	var b := r.size.x
	const GERADE := UFER_STEIGUNG * 0.5
	const SCHRAEG := UFER_STEIGUNG * 0.7071
	var tiefen := PackedFloat32Array()
	tiefen.resize(b * r.size.y)
	var trocken := PackedByteArray() # Je Zeile.
	trocken.resize(r.size.y)
	var k := 0
	for z in r.size.y:
		var i := (z + r.position.y) * n + r.position.x
		if wasser.slice(i, i + b).count(Daten.KEIN_WASSER) == b:
			trocken[z] = 1 # Dort bleibt es bei 0.
			k += b
			continue
		for x in b:
			var w := wasser[i + x]
			var t := 0.0
			if w > Daten.KEIN_WASSER:
				t = w + UFER - hoehen[i + x]
				if x > 0: t = minf(t, tiefen[k - 1] + GERADE)
				if z > 0:
					t = minf(t, tiefen[k - b] + GERADE)
					if x > 0: t = minf(t, tiefen[k - b - 1] + SCHRAEG)
					if x < b - 1: t = minf(t, tiefen[k - b + 1] + SCHRAEG)
			tiefen[k] = t
			k += 1
	for z in range(r.size.y - 1, -1, -1):
		if trocken[z]:
			k -= b
			continue
		var i := (z + r.position.y) * n + r.position.x
		for x in range(b - 1, -1, -1):
			k -= 1
			if wasser[i + x] == Daten.KEIN_WASSER:
				continue
			var t := tiefen[k]
			if x < b - 1: t = minf(t, tiefen[k + 1] + GERADE)
			if z < r.size.y - 1:
				t = minf(t, tiefen[k + b] + GERADE)
				if x < b - 1: t = minf(t, tiefen[k + b + 1] + SCHRAEG)
				if x > 0: t = minf(t, tiefen[k + b - 1] + SCHRAEG)
			tiefen[k] = t
	return tiefen


## Abstand jedes Punkts zum naechsten trockenen in Metern. Der Kartenrand gilt nicht als Ufer.
func _uferabstand(wasser: PackedFloat32Array, r: Rect2i) -> PackedFloat32Array:
	var n := _d.punkte()
	var b := r.size.x
	var aus := PackedFloat32Array()
	aus.resize(b * r.size.y)
	const GERADE := 0.5
	const SCHRAEG := 0.7071
	var k := 0
	var trocken := PackedByteArray() # Je Zeile.
	trocken.resize(r.size.y)
	for z in r.size.y:
		var i := (z + r.position.y) * n + r.position.x
		if wasser.slice(i, i + b).count(Daten.KEIN_WASSER) == b:
			trocken[z] = 1 # Dort bleibt es bei 0.
			k += b
			continue
		for x in b:
			if wasser[i + x] == Daten.KEIN_WASSER:
				aus[k] = 0.0
			else:
				var w := 1000.0
				if x > 0: w = aus[k - 1] + GERADE
				if z > 0:
					w = minf(w, aus[k - b] + GERADE)
					if x > 0: w = minf(w, aus[k - b - 1] + SCHRAEG)
					if x < b - 1: w = minf(w, aus[k - b + 1] + SCHRAEG)
				aus[k] = w
			k += 1
	for z in range(r.size.y - 1, -1, -1):
		if trocken[z]:
			k -= b
			continue
		for x in range(b - 1, -1, -1):
			k -= 1
			var w := aus[k]
			if w == 0.0:
				continue
			if x < b - 1: w = minf(w, aus[k + 1] + GERADE)
			if z < r.size.y - 1:
				w = minf(w, aus[k + b] + GERADE)
				if x < b - 1: w = minf(w, aus[k + b + 1] + SCHRAEG)
				if x > 0: w = minf(w, aus[k + b - 1] + SCHRAEG)
			aus[k] = w
	return aus


func _fluss(pfad: PackedVector2Array) -> Rect2i:
	if pfad.size() < 2 or pfad[0].distance_to(pfad[-1]) < 0.5:
		return Rect2i()
	ebenen |= Daten.Ebene.HOEHE | Daten.Ebene.WASSER | Daten.Ebene.BODEN | Daten.Ebene.GRAS
	pfad = _mit_ende(verteile(pfad, 0.5), pfad[-1])
	var spiegel := _spiegel_entlang(pfad)
	var hoeher := _hub_am_fluss(pfad)
	# Immer flussabwaerts rechnen, egal in welche Richtung gezogen wurde.
	if spiegel[0] < spiegel[-1]:
		pfad.reverse()
		spiegel.reverse()
		hoeher.reverse()
	var lauf := _lege_lauf(spiegel, hoeher)
	var glatt: PackedFloat32Array = lauf.spiegel
	var strecken: PackedFloat32Array = lauf.strecken
	var faelle: PackedInt32Array = lauf.faelle
	var ueber := PackedInt32Array() ## Je Fall der Pfadpunkt an seiner Kante und der an seinem Fuss.
	var unter := PackedInt32Array()
	var mit := PackedInt32Array() ## Faelle, die mit dem Pfad fallen, und die gegen ihn, je flussabwaerts geordnet.
	var gegen := PackedInt32Array()
	for k in faelle.size():
		var hinab: bool = lauf.sinn[faelle[k]] > 0.0
		ueber.append(faelle[k] if hinab else faelle[k] + 1)
		unter.append(faelle[k] + 1 if hinab else faelle[k])
		if hinab:
			mit.append(k)
		else:
			gegen.insert(0, k)

	var orte := PackedVector2Array()
	var richtungen := PackedVector2Array()
	for k in faelle.size():
		var f := faelle[k]
		orte.append((pfad[f] + pfad[f + 1]) * 0.5)
		var fluss := (pfad[mini(f + 3, pfad.size() - 1)] - pfad[maxi(f - 2, 0)]).normalized()
		richtungen.append(_fallrichtung(orte[-1], fluss if unter[k] > ueber[k] else -fluss, strecken[k]))
	# Unter hohen Faellen spuelt das Wasser das Bett tiefer aus, bei schmalen Fluessen lassen die Ufer dafuer keinen Platz.
	# Breiter wird er dort nicht.
	var auskolkung := PackedFloat32Array()
	var schraeg := PackedFloat32Array() ## 1: Der Fall steht quer zum Fluss. Je kleiner, desto schraeger.
	for k in faelle.size():
		var hoch := glatt[ueber[k]] - glatt[unter[k]]
		var danach := k + unter[k] - ueber[k]
		var eng := danach >= 0 and danach < faelle.size() and absi(faelle[danach] - faelle[k]) < (radius + 3.0) * 4.0
		auskolkung.append(0.0 if eng else clampf(hoch * 0.16, 0.2, 1.0))
		schraeg.append(maxf(richtungen[k].dot((pfad[unter[k]] - pfad[ueber[k]]).normalized()), 0.6))
	var naechster := _entlang(pfad, radius + UFER_HANG + 1.0, _uferweiten(pfad, glatt) if faelle.is_empty() else PackedFloat32Array())
	var tempo := _stroemung_entlang(pfad, glatt, lauf.sinn)
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	for i: int in naechster.punkte:
		var stelle: float = naechster.strecke[i] - 1 + naechster.anteil[i]
		# Neben einem Fall entscheidet die Klippe, ob ein Punkt oben oder unten liegt.
		var p := Vector2((i % n) * Daten.ZELLE - halb, (i / n) * Daten.ZELLE - halb)
		var e := naechster.abstand[i] as float
		var zone_ := radius + (3.0 if e < radius else UFER_HANG + 1.0)
		var tiefer := 0.0
		var hinter := -1 # Der Fall gleich flussaufwaerts und der gleich flussabwaerts.
		var vor := -1
		for gruppe: PackedInt32Array in [mit, gegen]:
			for k in gruppe:
				var weg := (p - orte[k]).dot(richtungen[k])
				if auskolkung[k] > 0.0 and weg > 0.0:
					tiefer = maxf(tiefer, auskolkung[k] * (1.0 - smoothstep(radius * 0.3, radius, p.distance_to(orte[k] + richtungen[k] * (radius * 0.7 + 0.5)))))
					# Ein schraeger Fall landet zum Teil neben dem Lauf. Genau dort braucht er Wasser, sonst faellt er auf die Wiese.
					e = minf(e, (p - orte[k] - richtungen[k] * minf(weg, FALL_LANDUNG)).length() * schraeg[k])
				# In Kurven liegt mancher Fall nah, gehoert aber zu einem anderen Stueck des Laufs.
				if p.distance_squared_to(orte[k]) < zone_ * zone_ and absf(naechster.strecke[i] - faelle[k]) < zone_ * 3.0:
					var dort := unter[k] if weg > 0.0 else ueber[k]
					stelle = maxf(stelle, dort) if dort > faelle[k] else minf(stelle, dort)
					if weg > 0.0:
						hinter = k
					else:
						vor = k
						break # Weiter unten liegende Faelle gehen diesen Punkt nichts mehr an.
		if e >= radius + UFER_HANG:
			continue
		var s := mini(int(stelle), glatt.size() - 2)
		var hier := lerpf(glatt[s], glatt[s + 1], stelle - s)
		# Zwischen oben und unten gibt es keinen Mittelwert, sonst bleibt weit neben dem Fall ein Zacken stehen.
		var am_fall := faelle.find(s)
		if am_fall >= 0:
			hier = glatt[unter[am_fall] if (p - orte[am_fall]).dot(richtungen[am_fall]) > 0.0 else ueber[am_fall]]
		if e >= radius:
			var ziel := hier + UFER
			if hinter >= 0:
				# Neben dem Fall darf die Klippe stehen bleiben, ein Stueck weiter gilt das Ufer des Beckens.
				var oben := glatt[ueber[hinter]]
				var weg := (p - orte[hinter]).dot(richtungen[hinter])
				ziel = clampf(_alt_h[i], ziel, maxf(lerpf(oben + UFER, ziel, smoothstep(0.0, clampf((oben - hier) * 0.6, 1.5, 5.0), weg)), ziel))
			if vor >= 0 and _alt_h[i] < ziel:
				# Vor der Klippe nichts anschuetten.
				ziel = lerpf(_alt_h[i], ziel, smoothstep(0.0, 2.0, -(p - orte[vor]).dot(richtungen[vor])))
			_forme_flussufer(i, e, ziel)
			continue
		_d.wasser_soll[i] = zieltiefe(p) if _alt_w[i] <= _alt_h[i] else _alt_soll[i]
		# In der Mitte am schnellsten, am Ufer fast still.
		var f: int = naechster.strecke[i]
		var v: Vector2 = tempo[f - 1].lerp(tempo[f], naechster.anteil[i])
		var quer := minf(naechster.abstand[i] / radius, 1.0)
		# Ueber seine Enden hinaus laesst er dem Fluss, in den er muendet, dessen Stroemung.
		var hinaus: bool = (f == 1 and naechster.anteil[i] <= 0.0) or (f == pfad.size() - 1 and naechster.anteil[i] >= 1.0)
		var dort := _d.stroemung_an(i) if hinaus and _alt_w[i] > _alt_h[i] else Vector2.ZERO
		if dort == Vector2.ZERO or absf(dort.normalized().dot(v.normalized())) > 0.85: # Sonst wird er selbst nachgezogen.
			_d.setze_stroemung(i, v * (1.0 - 0.8 * quer * quer))
		_forme_ufer(i, e, hier, true, tiefer)
	_vergiss_faelle(pfad, faelle, strecken)
	for k in orte.size():
		_merke_fall(orte[k], richtungen[k], (pfad[unter[k]] - pfad[ueber[k]]).normalized())
	# Haengt er mit anderen Fluessen zusammen, muss das ganze Netz zueinander passen.
	var gelaufen := PackedInt32Array()
	for i: int in naechster.punkte:
		if naechster.abstand[i] < Daten.ZELLE:
			gelaufen.append(i)
	var enden := PackedVector2Array([pfad[0], pfad[-1]])
	if netz_spaeter:
		_offenes_netz = [gelaufen, enden]
		return naechster.bereich
	var geordnet := Flussnetz.ordne(_d, gelaufen, enden, radius)
	return (naechster.bereich as Rect2i).merge(geordnet) if geordnet.has_area() else naechster.bereich


## Wie weit von der Mitte der Fluss je Strecke hoechstens etwas aendert. Auf flachem Grund ist das viel weniger als am Hang,
## und nur dort muss _entlang() suchen. Rechnet mit dem hoechsten und tiefsten Punkt der Umgebung, also nie zu knapp.
func _uferweiten(pfad: PackedVector2Array, spiegel: PackedFloat32Array) -> PackedFloat32Array:
	const STUECK := 8
	var n := _d.punkte()
	var aus := PackedFloat32Array([0.0])
	for von in range(0, pfad.size() - 1, STUECK):
		var bis := mini(von + STUECK, pfad.size() - 1)
		var r := Rect2i()
		var tief := INF
		var hoch := -INF
		for k in range(von, bis + 1):
			var um := _d.bereich_um(pfad[k], radius + UFER_HANG)
			if um.has_area():
				r = r.merge(um) if r.has_area() else um
			tief = minf(tief, spiegel[k] + UFER)
			hoch = maxf(hoch, spiegel[k] + UFER)
		var unterschied := 0.0
		for z in range(r.position.y, r.end.y):
			for i in range(z * n + r.position.x, z * n + r.end.x):
				var h := _alt_h[i]
				if h - tief > unterschied: unterschied = h - tief
				if hoch - h > unterschied: unterschied = hoch - h
		for k in range(von, bis):
			aus.append(radius + _uferbreite(unterschied) + 0.01)
	return aus


static func _uferbreite(unterschied: float) -> float:
	return clampf(BOESCHUNG + (unterschied - 1.5) * 0.8, BOESCHUNG, UFER_HANG)


## Fuehrt das Gelaende neben einem Fluss auf die Hoehe "ziel". Je groesser der Unterschied, desto breiter laeuft es aus, damit
## an Berghaengen weder Damm noch Graben mit senkrechten Waenden entsteht.
func _forme_flussufer(i: int, e: float, ziel: float) -> void:
	var alt := _alt_h[i]
	if _alt_w[i] > alt:
		return
	var breit := _uferbreite(absf(alt - ziel))
	if e < radius + breit:
		var neu := lerpf(alt, ziel, 1.0 - smoothstep(radius, radius + breit, e))
		if neu < alt:
			# Anderen Gewaessern nicht das Ufer wegnehmen, sonst haengt ihr Wasser in der Luft.
			var n := _d.punkte()
			for k: int in [i - 1, i + 1, i - n, i + n, i - n - 1, i - n + 1, i + n - 1, i + n + 1]:
				if k >= 0 and k < _alt_w.size() and _alt_w[k] > _alt_h[k]:
					neu = maxf(neu, minf(alt, _alt_w[k] + UFER))
		_d.hoehen[i] = neu
	if sandufer:
		_setze_boden(i, _uferboden(i), clampf(radius - e + 0.9, 0.0, 1.0), _maske_ufer)


## Sand an flachen Fluessen, blanker Fels, wo er einen Steilhang hinunterstuerzt. Der Grund eines Sees ist auch steil, aber
## kein Hang.
func _uferboden(i: int) -> int:
	if _alt_w[i] > _alt_h[i]:
		return Daten.Boden.SAND
	const WEIT := 3
	var n := _d.punkte()
	var x := i % n
	var z := i / n
	var links := maxi(x - WEIT, 0)
	var rechts := mini(x + WEIT, n - 1)
	var davor := maxi(z - WEIT, 0)
	var danach := mini(z + WEIT, n - 1)
	var steigung := Vector2((_alt_h[z * n + rechts] - _alt_h[z * n + links]) / (rechts - links), (_alt_h[danach * n + x] - _alt_h[davor * n + x]) / (danach - davor)) / Daten.ZELLE
	return Daten.Boden.FELS if steigung.length() > UFER_FELS else Daten.Boden.SAND


## Stroemung an jedem Punkt des Laufs. An Haengen schneller, in Seen und im Meer laeuft sie nach wenigen Metern aus.
## "sinn" ist an jedem Punkt 1, wo das Wasser mit dem Pfad fliesst, und -1, wo gegen ihn.
func _stroemung_entlang(pfad: PackedVector2Array, spiegel: PackedFloat32Array, sinn: PackedFloat32Array) -> PackedVector2Array:
	const AUSLAUF := 4.0
	var im_see := PackedFloat32Array()
	for p in pfad:
		var art := -1
		var i := _d._naechster_punkt(p) if _d.ist_auf_karte(p) else -1
		if i >= 0 and _alt_w[i] > _alt_h[i]:
			art = _alt_art[i]
		im_see.append(0.0 if art in [-1, Daten.Wasserart.FLUSS] else INF)
	for k in range(1, pfad.size()):
		im_see[k] = minf(im_see[k], im_see[k - 1] + pfad[k].distance_to(pfad[k - 1]))
	for k in range(pfad.size() - 2, -1, -1):
		im_see[k] = minf(im_see[k], im_see[k + 1] + pfad[k].distance_to(pfad[k + 1]))
	var aus := PackedVector2Array()
	for k in pfad.size():
		var a := maxi(k - 3, 0)
		var b := mini(k + 3, pfad.size() - 1)
		var weg := pfad[b] - pfad[a]
		var gefaelle := clampf((spiegel[a] - spiegel[b]) * sinn[k] / maxf(weg.length(), 0.1), 0.0, 0.5)
		aus.append(weg.normalized() * sinn[k] * stroemung * (1.0 + gefaelle * 3.0) * maxf(1.0 - im_see[k] / AUSLAUF, 0.0))
	return aus


func _spiegel_entlang(pfad: PackedVector2Array) -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	var nass := PackedByteArray()
	for p in pfad:
		var w := _spiegel(p)
		nass.append(int(w > Daten.KEIN_WASSER))
		aus.append(w if nass[-1] else _hoehe(p) - UFER)
	# Schmale Loecher ueberbrueckt der Fluss. Weil er nie bergauf fliesst, laege er hinter jedem sonst zu tief im Boden.
	const WEIT := 3
	var hoch := PackedFloat32Array()
	for i in range(-WEIT, aus.size() + WEIT):
		var h := -INF
		for k in range(maxi(i - WEIT, 0), mini(i + WEIT, aus.size() - 1) + 1):
			h = maxf(h, aus[k])
		hoch.append(h)
	for i in aus.size():
		if not nass[i]:
			aus[i] = Array(hoch.slice(i, i + 2 * WEIT + 1)).min()
	return aus


## Wie weit der Lauf an jeder Stelle ueber oder unter dem Gelaende liegt, weil der Nutzer Punkte in der Hoehe verschoben hat.
## Andere Gewaesser behalten ihren Spiegel. Punkte darin haben keine eigene Hoehe, sie wird vergessen.
func _hub_am_fluss(pfad: PackedVector2Array) -> PackedFloat32Array:
	if hub.size() != hub_punkte.size() or hub.count(0.0) == hub.size():
		return PackedFloat32Array()
	var nass := PackedByteArray()
	for p in pfad:
		nass.append(int(_d.wasser_bei(p) > Daten.KEIN_WASSER))
	var wo := TerrainLinie.stellen(pfad, hub_punkte)
	for k in hub.size():
		if nass[wo[k]]:
			hub[k] = 0.0
	return TerrainLinie.hub_entlang(pfad, hub_punkte, hub, nass)


## Macht aus dem Gelaende unter dem Pfad den Wasserspiegel: { spiegel, faelle, strecken, sinn }. Zu den Faellen siehe
## _finde_faelle(), zu "sinn" _stroemung_entlang().
## Von selbst fliesst ein Fluss nur abwaerts. Hat der Nutzer Punkte gehoben oder gesenkt, liegt jeder genau dort, und das
## Wasser laeuft von jedem hohen nach beiden Seiten hinunter.
func _lege_lauf(spiegel: PackedFloat32Array, hoeher: PackedFloat32Array) -> Dictionary:
	var strecken := PackedFloat32Array()
	var faelle := _finde_faelle(spiegel, strecken)
	# Zwischen den Faellen glaetten, die Faelle selbst bleiben scharf.
	var glatt := PackedFloat32Array()
	var von := 0
	for f in faelle + PackedInt32Array([spiegel.size() - 1]):
		var teil := spiegel.slice(von, f + 1)
		for durchgang in 3:
			teil = _mittle(teil, 4)
		glatt.append_array(teil)
		von = f + 1
	# Wasser fliesst nie bergauf.
	for i in range(1, glatt.size()):
		glatt[i] = minf(glatt[i], glatt[i - 1])
	var sinn := PackedFloat32Array()
	sinn.resize(glatt.size())
	sinn.fill(1.0)
	if hoeher.is_empty():
		return { spiegel = glatt, faelle = faelle, strecken = strecken, sinn = sinn }

	# Die Hoehen des Nutzers kommen erst jetzt dazu. So aendert keine etwas an der Stelle einer anderen.
	for i in hoeher.size():
		glatt[i] += hoeher[i]
	var neue_faelle := PackedInt32Array()
	var neue_strecken := PackedFloat32Array()
	for s in _zerlege_lauf(glatt):
		var teil := glatt.slice(s.x, s.y + 1)
		if s.z < 0:
			teil.reverse()
		var laengen := PackedFloat32Array()
		var hier := _finde_faelle(teil, laengen)
		if s.z < 0:
			teil.reverse()
			hier.reverse()
			laengen.reverse()
		for k in hier.size():
			var f := s.x + hier[k] if s.z > 0 else s.y - hier[k] - 1
			var schon := faelle.find(f)
			neue_faelle.append(f)
			neue_strecken.append(strecken[schon] if schon >= 0 and s.z > 0 else laengen[k])
		for i in teil.size():
			glatt[s.x + i] = teil[i]
		for i in range(s.x, s.y + 1):
			sinn[i] = s.z
	return { spiegel = glatt, faelle = neue_faelle, strecken = neue_strecken, sinn = sinn }


## Teilt den Lauf an seinen Hoch- und Tiefpunkten. Je Stueck: von, bis und 1, wenn es hinuntergeht, sonst -1.
static func _zerlege_lauf(spiegel: PackedFloat32Array) -> Array[Vector3i]:
	const MERKLICH := 0.05 ## Kleinere Buckel wechseln die Richtung nicht.
	var aus: Array[Vector3i] = []
	var beginn := 0
	var richtung := 0
	var hoch := 0
	var tief := 0
	for i in spiegel.size():
		if spiegel[i] > spiegel[hoch]: hoch = i
		if spiegel[i] < spiegel[tief]: tief = i
		var neu := 1 if spiegel[hoch] - spiegel[i] > MERKLICH else -1 if spiegel[i] - spiegel[tief] > MERKLICH else 0
		if neu == 0:
			continue
		if neu != richtung:
			if richtung != 0:
				aus.append(Vector3i(beginn, hoch if neu == 1 else tief, richtung))
				beginn = aus[-1].y
			richtung = neu
		# Ab hier zaehlt nur noch, was gegen die Richtung geht.
		hoch = i
		tief = i
	aus.append(Vector3i(beginn, spiegel.size() - 1, -1 if richtung == -1 else 1))
	return aus


## Findet Stellen, an denen es zu steil fuer einen Fluss hinuntergeht. Liefert die Nummern der Pfadpunkte vor jedem Fall,
## "strecken" bekommt dazu die Laenge des Hangs in Metern, den er ueberwindet.
## Ein Steilhang wird zur Treppe: "spiegel" liegt dort in Stufen, die Becken schneiden sich in den Hang ein. Wie hoch jeder
## Fall ist, gibt das Gelaende vor, je steiler, desto weniger und hoehere.
func _finde_faelle(spiegel: PackedFloat32Array, strecken: PackedFloat32Array) -> PackedInt32Array:
	var n := spiegel.size()
	for i in range(1, n):
		spiegel[i] = minf(spiegel[i], spiegel[i - 1])
	var steil := func(i: int, ab: float) -> bool:
		var hier := spiegel[i] - spiegel[i + 1]
		var a := maxi(i - 1, 0)
		var b := mini(i + 2, n - 1)
		return hier >= 0.5 or (hier > 0.1 and (spiegel[a] - spiegel[b]) / ((b - a) * 0.5) > ab)
	var haenge: Array[Vector2i] = []
	var i := 0
	while i < n - 1:
		if not steil.call(i, FLUSS_STEIL):
			i += 1
			continue
		var von := i
		var frueher := haenge[-1].y if haenge else 0
		while von > frueher and steil.call(von - 1, FLUSS_STEIL_RAND):
			von -= 1
		i += 1
		while i < n - 1 and steil.call(i, FLUSS_STEIL_RAND):
			i += 1
		if spiegel[von] - spiegel[i] < WASSERFALL_AB:
			continue
		# Ein Absatz ohne Platz fuer ein Becken gehoert zum selben Hang.
		if haenge and (von - frueher) * 0.5 < maxf(BECKEN_LAENGE, radius * 1.6) * 0.6:
			haenge[-1].y = i
		else:
			haenge.append(Vector2i(von, i))
	var aus := PackedInt32Array()
	for h in haenge:
		var oben := spiegel[h.x]
		var unten := spiegel[h.y]
		var laenge := (h.y - h.x) * 0.5
		# Je flacher der Hang, desto laenger die Becken. Sonst reihen sich dort lauter kleine Stufen.
		var platz := maxf(BECKEN_LAENGE * lerpf(1.7, 1.0, smoothstep(FLUSS_STEIL, 1.4, (oben - unten) / laenge)), radius * 1.6)
		var anzahl := clampi(int(laenge / platz + 0.15), 1, maxi(int((oben - unten) / 1.2), 1))
		var takt := (h.y - h.x) / float(anzahl)
		var kanten := PackedInt32Array()
		var hoehen := PackedFloat32Array([oben])
		for k in anzahl:
			# Das Becken liegt so hoch wie der Hang kurz vor der naechsten Kante, also eher im Berg als davor.
			var danach := unten if k == anzahl - 1 else spiegel[h.x + roundi(takt * (k + 1.0))]
			if hoehen[-1] - danach >= WASSERFALL_AB:
				# Ein wenig versetzt, damit an gleichmaessigen Haengen keine Treppe wie gebaut entsteht.
				var versatz := sin((h.x + k) * 12.9898) * 0.1 if anzahl > 1 else 0.0
				kanten.append(h.x + int(takt * (k + 0.25 + versatz)))
				hoehen.append(danach)
			elif k == anzahl - 1:
				hoehen[-1] = unten # Zu niedrig fuer einen eigenen Fall, der letzte reicht bis hier.
		var stufe_ := 0
		for j in range(h.x, h.y + 1):
			if stufe_ < kanten.size() and j > kanten[stufe_]:
				stufe_ += 1
			spiegel[j] = hoehen[stufe_]
		aus.append_array(kanten)
		for k in kanten.size():
			strecken.append(laenge / kanten.size())
	return aus


## Richtung, in die ein Fall stuerzt: an einer Klippe quer zu ihr, auch wenn der Fluss schraeg ankommt. An einem laengeren
## Hang graebt er sich ein und faellt in Fliessrichtung.
func _fallrichtung(ort: Vector2, fluss: Vector2, strecke: float) -> Vector2:
	if strecke > 2.5:
		return fluss
	var gefaelle := Vector2.ZERO
	for i in 12:
		var ab := Vector2.from_angle(i * TAU / 12.0) * 1.5
		gefaelle -= ab * _hoehe(ort + ab)
	var quer := gefaelle.normalized()
	if quer.dot(fluss) < 0.75:
		quer = (quer + fluss * 1.5).normalized()
	return quer if quer.dot(fluss) > 0.0 else fluss


## Wird ein Fluss nachgezogen, treten seine neuen Faelle an die Stelle der alten.
func _vergiss_faelle(pfad: PackedVector2Array, faelle: PackedInt32Array, strecken: PackedFloat32Array) -> void:
	var bleibt := PackedFloat32Array()
	for i in range(0, _d.faelle.size(), 4):
		var mitte := Vector2(_d.faelle[i] + _d.faelle[i + 2], _d.faelle[i + 1] + _d.faelle[i + 3]) * 0.5
		var ersetzt := false
		for k in faelle.size():
			var weit := ceili(strecken[k] / 0.5) + 2
			for j in range(maxi(faelle[k] - weit, 0), mini(faelle[k] + weit, pfad.size() - 1) + 1):
				ersetzt = ersetzt or mitte.distance_to(pfad[j]) < minf(radius, 1.5)
		if not ersetzt:
			bleibt.append_array(_d.faelle.slice(i, i + 4))
	_d.faelle = bleibt


func _merke_fall(ort: Vector2, richtung: Vector2, fluss: Vector2) -> void:
	if not _d.ist_auf_karte(ort):
		return # Er gehoert der Karte nebenan.
	var breite := (radius + 0.1) / maxf(richtung.dot(fluss), 0.6)
	# Von links nach rechts so, dass rechts_von() flussabwaerts zeigt.
	var laengs := Vector2(richtung.y, -richtung.x)
	var a := ort - laengs * breite
	var b := ort + laengs * breite
	_d.faelle = _d.faelle + PackedFloat32Array([a.x, a.y, b.x, b.y])


## Sucht zu allen Punkten in "weite" Metern um den Pfad die naechste Strecke.
func _entlang(pfad: PackedVector2Array, weite: float, weiten := PackedFloat32Array()) -> Dictionary:
	var erreicht := weite ## Danach ordnen sich die Punkte, unabhaengig davon, wie eng gesucht wird.
	if weiten: # Je Strecke eine eigene Weite, die groesste davon gibt den Suchbereich vor.
		var sortiert := weiten.duplicate()
		sortiert.sort()
		weite = minf(weite, sortiert[-1])
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	var abstaende := PackedFloat32Array()
	abstaende.resize(n * n)
	abstaende.fill(INF)
	var strecke := PackedInt32Array()
	strecke.resize(n * n)
	var anteil := PackedFloat64Array()
	anteil.resize(n * n)
	var gesamt := Rect2i()
	var laengste := 0.001
	var quadrate := PackedFloat64Array([0.0])
	var zuerst: Array[PackedInt32Array] = [] ## Je Strecke die Punkte, die sie als erste erreicht. So bleiben sie entlang des Pfades geordnet.
	zuerst.resize(pfad.size())
	for s in range(1, pfad.size()):
		var r := _d.bereich_zwischen(pfad[s - 1], pfad[s], weite)
		quadrate.append(maxf((pfad[s] - pfad[s - 1]).length_squared(), 0.000001))
		laengste = maxf(laengste, pfad[s].distance_to(pfad[s - 1]))
		if r.has_area():
			gesamt = gesamt.merge(r) if gesamt.has_area() else r
	for z in range(gesamt.position.y, gesamt.end.y):
		var davor := 0
		for x in range(gesamt.position.x, gesamt.end.x):
			var ort := Vector2(x * Daten.ZELLE - halb, z * Daten.ZELLE - halb)
			var i := z * n + x
			# Beim Nachbarn liegt die naechste Strecke meist gleich nebenan. Weiter weg als dort kann sie nicht sein.
			var grenze := weite
			if davor == 0 and z > gesamt.position.y:
				davor = strecke[i - n]
			if davor:
				var hin := pfad[davor] - pfad[davor - 1]
				var von := ort - pfad[davor - 1]
				grenze = minf(grenze, (von - hin * clampf(von.dot(hin) / quadrate[davor], 0.0, 1.0)).length())
			var nah := weite
			var erste := 0
			var s := 1
			while s < quadrate.size():
				var a := pfad[s - 1]
				var ab := pfad[s] - a
				var p := ort - a
				var t := clampf(p.dot(ab) / quadrate[s], 0.0, 1.0)
				var e := (p - ab * t).length()
				if erste == 0 and e < erreicht:
					erste = s
				if e < nah:
					nah = e
					abstaende[i] = e
					strecke[i] = s
					anteil[i] = t
				# Je Strecke kommt der Pfad hoechstens um ihre Laenge naeher. Alle bis dahin koennen nicht gewinnen.
				s += 1 + int(maxf(e - (minf(nah, grenze) if erste else erreicht) - 0.001, 0.0) / laengste)
			davor = strecke[i]
			if davor == 0:
				continue
			if weiten and nah >= weiten[davor]:
				abstaende[i] = INF
			else:
				zuerst[erste].append(i)
	var punkte := PackedInt32Array()
	for liste in zuerst:
		punkte.append_array(liste)
	return { bereich = gesamt, punkte = punkte, abstand = abstaende, strecke = strecke, anteil = anteil }

#endregion

#region Objekte

func _setze_reihe(pfad: PackedVector2Array) -> void:
	if typ == null or typ.szenen.is_empty():
		return
	var neu := PackedFloat32Array()
	var kette := typ.art == TerrainObjektTyp.Art.KETTE
	if kette:
		pfad = _schliesse_reihe_an(pfad)
	var laenge := 0.0
	for s in range(1, pfad.size()):
		laenge += pfad[s - 1].distance_to(pfad[s])
	if kette:
		if laenge < abstand * 0.5:
			_objekt(neu, pfad[0], 0.0, abstand)
		else:
			# Aufrunden: Die Teile werden hoechstens gestaucht, nie auseinandergezogen.
			var punkte := verteile(pfad, laenge / ceilf(laenge / abstand - 0.05))
			for s in range(1, punkte.size()):
				var ab := punkte[s] - punkte[s - 1]
				_objekt(neu, (punkte[s] + punkte[s - 1]) * 0.5, ab.angle(), ab.length())
	else:
		for reihe in reihen:
			var linie_ := _versetze(pfad, (reihe - (reihen - 1) * 0.5) * abstand)
			var punkte := verteile(linie_, abstand)
			if reihe % 2 == 1 and punkte.size() > 1:
				# Jede zweite Reihe auf Luecke, wirkt dichter und natuerlicher.
				for s in punkte.size() - 1:
					punkte[s] = (punkte[s] + punkte[s + 1]) * 0.5
				punkte.remove_at(punkte.size() - 1)
			for p in punkte:
				var ab := Vector2.from_angle(_zufall.randf() * TAU) * _zufall.randf() * typ.versatz * abstand
				_objekt(neu, p + ab, _zufall.randf() * TAU if typ.zufaellig_drehen else 0.0, 1.0)
	if neu:
		_haenge_an(typ, neu)
	if neu and kette:
		var linien: Array[TerrainLinie] = _d.linien.duplicate()
		linien.append(Linien.merke_reihe(typ, abstand, _auf_karte(pfad) if laenge >= abstand * 0.5 else PackedVector2Array(), neu))
		linien[-1].verbinder = verbinder.duplicate()
		linien[-1].richtungen = richtungen.duplicate()
		var neue: TerrainLinie = linien.pop_back()
		_verknote(linien, neue)
		linien.append(neue)
		_d.linien = linien
		ebenen |= Daten.Ebene.LINIEN


## Wer nah am Ende einer Reihe ansetzt oder aufhoert, baut sie weiter. Trifft der Strich sich selbst, schliesst er sich.
func _schliesse_reihe_an(pfad: PackedVector2Array) -> PackedVector2Array:
	pfad = pfad.duplicate()
	var weite := clampf(abstand * 0.6, 0.4, 1.2)
	var nr := _d.typen.find(typ)
	var liste := _d.objekte[nr] if nr >= 0 else PackedFloat32Array()
	for stelle: int in [0, pfad.size() - 1]:
		if (verbinder.size() == 2 and verbinder[int(stelle > 0)]) or feste_enden[int(stelle > 0)]:
			continue # Dieses Ende haengt schon an einem Verbinder oder einer Kreuzung.
		var naechstes := weite
		var hier := pfad[stelle]
		for i in range(0, liste.size(), Daten.SCHRITT):
			var halb := Vector2.from_angle(liste[i + 2]) * liste[i + 4] * 0.5
			for ende: Vector2 in [Vector2(liste[i], liste[i + 1]) - halb, Vector2(liste[i], liste[i + 1]) + halb]:
				if ende.distance_to(hier) < naechstes:
					naechstes = ende.distance_to(hier)
					pfad[stelle] = ende
	var laenge := 0.0
	for s in range(1, pfad.size()):
		laenge += pfad[s - 1].distance_to(pfad[s])
	if laenge > abstand * 3.0 and verbinder.is_empty() and feste_enden == Vector2i.ZERO and pfad[0].distance_to(pfad[-1]) < weite:
		pfad[-1] = pfad[0]
	return pfad


func _haenge_an(was: TerrainObjektTyp, neu: PackedFloat32Array) -> void:
	var nr := _d.typen.find(was)
	if nr < 0:
		_d.typen.append(was)
		_d.objekte.append(PackedFloat32Array())
		nr = _d.typen.size() - 1
	var liste := _d.objekte[nr].duplicate()
	liste.append_array(neu)
	_d.objekte[nr] = liste
	ebenen |= Daten.Ebene.OBJEKTE


func _objekt(neu: PackedFloat32Array, ort: Vector2, drehung: float, laengs: float) -> void:
	if not _d.ist_auf_karte(ort):
		return
	# Nicht doppelt auf dieselbe Stelle setzen.
	var nr := _d.typen.find(typ)
	if nr >= 0:
		var frei := abstand * (0.4 if feste_enden == Vector2i.ZERO else 0.1) # An einer Kreuzung stehen Teile dicht beieinander.
		var liste := _d.objekte[nr]
		for i in range(0, liste.size(), Daten.SCHRITT):
			if absf(liste[i] - ort.x) < frei and absf(liste[i + 1] - ort.y) < frei:
				return
	var groesse := _zufall.randf_range(typ.skala_min, typ.skala_max)
	var modell := _zufall.randi() % 10000 # Erst beim Anzeigen auf die Zahl der Modelle gekuerzt.
	if neu.size() < reihen_vorbild.size():
		groesse = reihen_vorbild[neu.size() + 3]
		modell = int(reihen_vorbild[neu.size() + 5])
	neu.append_array(PackedFloat32Array([ort.x, ort.y, drehung, groesse, laengs, modell]))
	_merke_objekt(ort)


const BAUM_GRIFF := 2.0 ## So weit neben dem Stamm trifft man einen Baum noch, in Metern.

## Setzt genau hier einen Baum oder nimmt umgekehrt den naechsten weg.
func _setze_baum(ort: Vector2) -> void:
	if umkehren:
		var stelle := naechster_baum(_d, ort)
		if stelle.x >= 0:
			var liste := _d.objekte[stelle.x]
			_merke_objekt(Vector2(liste[stelle.y], liste[stelle.y + 1]))
			_d.objekte[stelle.x] = liste.slice(0, stelle.y) + liste.slice(stelle.y + Daten.SCHRITT)
			ebenen |= Daten.Ebene.OBJEKTE
	elif typ and typ.szenen and _d.ist_auf_karte(ort):
		_haenge_an(typ, PackedFloat32Array([ort.x, ort.y, setz_drehung, setz_skala, 1.0, setz_modell]))
		_merke_objekt(ort)


## Der naechste Baum in Reichweite: Nummer des Typs und Stelle in seiner Liste, (-1, -1) ohne Treffer.
static func naechster_baum(d: TerrainDaten, ort: Vector2) -> Vector2i:
	var aus := Vector2i(-1, -1)
	var naechste := BAUM_GRIFF
	for nr in d.typen.size():
		if d.typen[nr] == null or d.typen[nr].gruppe() != TerrainObjektTyp.Kategorie.BAUM:
			continue
		for i in range(0, d.objekte[nr].size(), Daten.SCHRITT):
			var ab := Vector2(d.objekte[nr][i], d.objekte[nr][i + 1]).distance_to(ort)
			if ab < naechste:
				naechste = ab
				aus = Vector2i(nr, i)
	return aus


func _merke_objekt(ort: Vector2) -> void:
	var r := Rect2(ort, Vector2.ZERO).grow(0.1)
	objekt_bereich = objekt_bereich.merge(r) if objekt_bereich.has_area() else r


## Ohne "nur" verschwinden alle Typen im Kreis.
func _radiere_objekte(ort: Vector2, nur: Array[TerrainObjektTyp] = []) -> void:
	for nr in _d.objekte.size():
		if nur and not nur.has(_d.typen[nr]):
			continue
		var liste := _d.objekte[nr]
		var bleibt := PackedFloat32Array()
		for i in range(0, liste.size(), Daten.SCHRITT):
			if _entfernung(liste[i] - ort.x, liste[i + 1] - ort.y) > radius:
				bleibt.append_array(liste.slice(i, i + Daten.SCHRITT))
			else:
				_merke_objekt(Vector2(liste[i], liste[i + 1]))
		if bleibt.size() != liste.size():
			_d.objekte[nr] = bleibt
			ebenen |= Daten.Ebene.OBJEKTE

#endregion

#region Streuen und Zonen

func _zelle(ort: Vector2) -> Vector2i:
	return Vector2i(ort.floor())


func _merke_belegte() -> void:
	_belegt.clear()
	for nr in _d.objekte.size():
		var liste := _d.objekte[nr]
		for i in range(0, liste.size(), Daten.SCHRITT):
			_belege(Vector2(liste[i], liste[i + 1]), _d.typen[nr])


func _belege(ort: Vector2, was: TerrainObjektTyp) -> void:
	var z := _zelle(ort)
	if not _belegt.has(z):
		_belegt[z] = []
	_belegt[z].append([ort, was])


## Verstreut die gewaehlten Typen mit Mindestabstand. Mehrfach ueber dieselbe Stelle zu malen fuellt nur Luecken.
func _streue(ort: Vector2) -> void:
	var neu := {}
	for t in streu_typen:
		if t == null or t.szenen.is_empty():
			continue
		var am_hang := t.am_hang()
		var teilen := streu_typen.reduce(func(zahl: int, s: TerrainObjektTyp) -> int: return zahl + int(s != null and s.am_hang() == am_hang), 0)
		var luft := t.abstand * lerpf(2.4, 0.7, staerke) * sqrt(teilen)
		var versuche := clampi(ceili(PI * radius * radius / (luft * luft) / 2.0), 1, 60)
		if _flaeche: # Der Pinsel kommt viele Male vorbei, die Flaeche nur einmal.
			versuche = clampi(ceili(4.0 * _flaeche.x * _flaeche.y / (luft * luft) * 6.0), 1, 40000)
		if am_hang:
			versuche *= 4 # Von oben gesehen ist eine Wand schmal, die meisten Wuerfe gehen daneben.
		for versuch in versuche:
			var ab := Vector2.from_angle(_zufall.randf() * TAU) * sqrt(_zufall.randf()) * radius
			if _flaeche:
				ab = Vector2(_zufall.randf_range(-1.0, 1.0), _zufall.randf_range(-1.0, 1.0)) * _flaeche
				if _innen(ab.x, ab.y) < 0.0:
					continue
			var p := ort + ab
			if not _d.ist_auf_karte(p) or not _ist_frei(p, t, luft) or (nur_passend and not (_haftet_hier(p) if am_hang else _waechst_hier(p))):
				continue
			_belege(p, t)
			if not neu.has(t):
				neu[t] = PackedFloat32Array()
			neu[t].append_array(PackedFloat32Array([
				p.x, p.y, _zufall.randf() * TAU if t.zufaellig_drehen else 0.0,
				_zufall.randf_range(t.skala_min, t.skala_max), 1.0, _zufall.randi() % 10000]))
			_merke_objekt(p)
	for t: TerrainObjektTyp in neu:
		_haenge_an(t, neu[t])


func _ist_frei(ort: Vector2, was: TerrainObjektTyp, luft: float) -> bool:
	var weit := ceili(luft)
	var mitte := _zelle(ort)
	# An einer Wand liegt vieles uebereinander, dort zaehlt der Abstand im Raum.
	var steil := was.am_hang()
	var hoch := _d.hoehe_bei(ort) if steil else 0.0
	for z in range(mitte.y - weit, mitte.y + weit + 1):
		for x in range(mitte.x - weit, mitte.x + weit + 1):
			for eintrag: Array in _belegt.get(Vector2i(x, z), []):
				var noetig := luft if eintrag[1] == was else minf(luft * 0.5, 0.8)
				var ab := ort.distance_squared_to(eintrag[0])
				if ab < noetig * noetig and steil:
					ab += pow(_d.hoehe_bei(eintrag[0]) - hoch, 2.0)
				if ab < noetig * noetig:
					return false
	return true


func _waechst_hier(ort: Vector2) -> bool:
	return _d.wasser_bei(ort) == Daten.KEIN_WASSER and _d.normale_bei(ort).y > HANG_NEIGUNG \
			and _d.boden_bei(ort) in [Daten.Boden.WIESE, Daten.Boden.WALDBODEN, Daten.Boden.SAND]


## Ist es genau hier steil genug fuer eine Hangpflanze? Strassen bleiben auch am Hang frei.
func _haftet_hier(ort: Vector2) -> bool:
	return _d.wasser_bei(ort) == Daten.KEIN_WASSER and _d.normale_um(ort, 0.25).y < HANG_NEIGUNG \
			and _d.boden_bei(ort) not in [Daten.Boden.PFLASTER, Daten.Boden.ASPHALT, Daten.Boden.KIES]


## Faerbt den Boden. Gespeichert wird mit vormultiplizierter Deckkraft, dann bleiben weiche Raender sauber.
func _toene(r: Rect2i, ort: Vector2, an: bool) -> void:
	ebenen |= Daten.Ebene.FARBE
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	var ziel := PackedFloat32Array([0, 0, 0, 0])
	if an:
		ziel = PackedFloat32Array([toenfarbe.r * staerke * 255.0, toenfarbe.g * staerke * 255.0, toenfarbe.b * staerke * 255.0, staerke * 255.0])
	var t := _d.toenung
	var filtert := _filtert_neigung()
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			var dx := x * Daten.ZELLE - halb - ort.x
			var f: float
			if form_bild and an:
				f = _lies_form(dx, dz)
			elif _flaeche:
				f = smoothstep(0.0, 1.0, _anteil(dx, dz))
			else:
				f = 1.0 - smoothstep(0.45, 1.0, _entfernung(dx, dz) / radius)
			if filtert and f > 0.0:
				f *= _passt_neigung(x, z)
			var i := z * n + x
			if f <= _maske[i]:
				continue
			_maske[i] = f
			var k := i * 4
			for c in 4:
				t[k + c] = roundi(lerpf(_alt_toenung[k + c], ziel[c], f))


func _lies_form(dx: float, dz: float) -> float:
	var halb := _flaeche if _flaeche else Vector2.ONE * radius
	var u := (dx / halb.x + 1.0) * 0.5
	var v := (dz / halb.y + 1.0) * 0.5
	if u < 0.0 or v < 0.0 or u >= 1.0 or v >= 1.0:
		return 0.0
	var c := form_bild.get_pixel(int(u * form_bild.get_width()), int(v * form_bild.get_height()))
	return c.get_luminance() * c.a


#region Aufkleber

## Wuerfelt Bild, Drehung und Groesse fuer den naechsten Aufkleber.
func wuerfle_aufkleber() -> void:
	var t := aufkleber_typ
	naechster_aufkleber = {
		bild = _zufall.randi() % 10000,
		drehung = _zufall.randf() * TAU if t and t.zufaellig_drehen and not t.folgt_strich else 0.0,
		groesse = radius * 2.0 * (1.0 + _zufall.randf_range(-1.0, 1.0) * (t.groesse_schwankt if t else 0.0)),
	}


## Klebt einen Aufkleber auf die getroffene Flaeche. "treffer" kommt von taster, "richtung" ist die Zugrichtung.
func klebe(treffer: Dictionary, richtung := Vector3.ZERO) -> bool:
	if aufkleber_typ == null or aufkleber_typ.bilder.is_empty() or treffer.is_empty():
		return false
	if streuung > 0.0 and taster:
		# Ein Stueck neben der Maus von aussen auf die Flaeche schauen.
		var b := Basis(Quaternion(Vector3.UP, treffer.normale)) if treffer.normale.y > -0.999 else Basis(Vector3.RIGHT, PI)
		var w := _zufall.randf() * TAU
		var ab := b * Vector3(cos(w), 0, sin(w)) * sqrt(_zufall.randf()) * streuung
		treffer = taster.call(treffer.ort + ab + treffer.normale * 1.5, -treffer.normale, 4.0)
		if treffer.is_empty():
			return false
	if not _d.ist_auf_karte(Vector2(treffer.ort.x, treffer.ort.z)):
		return false
	if naechster_aufkleber.is_empty():
		wuerfle_aufkleber()
	var a := naechster_aufkleber
	var nr := _d.aufkleber_typen.find(aufkleber_typ)
	if nr < 0:
		_d.aufkleber_typen.append(aufkleber_typ)
		_d.aufkleber.append(PackedFloat32Array())
		nr = _d.aufkleber_typen.size() - 1
	var luft: float = a.groesse * aufkleber_typ.abstand * 0.9
	var liste := _d.aufkleber[nr].duplicate()
	for i in range(0, liste.size(), Daten.AUFKLEBER_SCHRITT):
		if treffer.ort.distance_squared_to(Vector3(liste[i], liste[i + 1], liste[i + 2])) < luft * luft * (0.15 if streuung > 0.0 else 1.0):
			return false
	var drehung: float = a.drehung
	if aufkleber_typ.folgt_strich and richtung:
		drehung = preload("terrain_aufkleber.gd").drehung_nach(treffer.normale, richtung)
	liste.append_array(PackedFloat32Array([
		treffer.ort.x, treffer.ort.y, treffer.ort.z, treffer.normale.x, treffer.normale.y, treffer.normale.z,
		drehung, a.groesse, a.bild, float(treffer.boden), float(treffer.fremd)]))
	_d.aufkleber[nr] = liste
	ebenen |= Daten.Ebene.AUFKLEBER
	wuerfle_aufkleber()
	return true


## Entfernt Aufkleber rund um einen Punkt. Ohne "nur" alle Typen.
func reisse_ab(ort: Vector3, weite: float, nur: TerrainAufkleberTyp = null) -> void:
	_behalte_aufkleber(func(p: Vector3) -> bool: return p.distance_to(ort) > weite, nur)


func _radiere_aufkleber(ort: Vector2) -> void:
	_behalte_aufkleber(func(p: Vector3) -> bool: return _entfernung(p.x - ort.x, p.z - ort.y) > radius, null)


func _behalte_aufkleber(bleibt: Callable, nur: TerrainAufkleberTyp) -> void:
	for nr in _d.aufkleber.size():
		if nur and _d.aufkleber_typen[nr] != nur:
			continue
		var liste := _d.aufkleber[nr]
		var neu := PackedFloat32Array()
		for i in range(0, liste.size(), Daten.AUFKLEBER_SCHRITT):
			if bleibt.call(Vector3(liste[i], liste[i + 1], liste[i + 2])):
				neu.append_array(liste.slice(i, i + Daten.AUFKLEBER_SCHRITT))
		if neu.size() != liste.size():
			_d.aufkleber[nr] = neu
			ebenen |= Daten.Ebene.AUFKLEBER

#endregion


## Malt dichten Bewuchs. "staerke" ist die Dichte, mehrfaches Uebermalen haeuft sich nicht auf.
func _male_foliage(r: Rect2i, ort: Vector2, typen_: Array[TerrainFoliageTyp], an: bool) -> void:
	if typen_.is_empty() or (not an and _d.foliage.is_empty()):
		return
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	var felder: Array[PackedByteArray] = []
	var vorher: Array[PackedByteArray] = []
	for t in typen_:
		if t == null or (not an and not _d.foliage_typen.has(t)):
			continue
		var nr := _d.foliage_nummer(t)
		felder.append(_d.foliage[nr])
		if nr >= _alt_foliage.size():
			vorher.append(PackedByteArray())
		else:
			vorher.append(_alt_foliage[nr])
	if felder.is_empty():
		return
	ebenen |= Daten.Ebene.FOLIAGE
	var ziel := staerke * 255.0 if an else 0.0
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			var f := clampf(radius - _entfernung(x * Daten.ZELLE - halb - ort.x, dz) + 0.5, 0.0, 1.0)
			var i := z * n + x
			if f <= _maske_foliage[i]:
				continue
			_maske_foliage[i] = f
			for k in felder.size():
				felder[k][i] = roundi(lerpf(vorher[k][i] if vorher[k] else 0, ziel, f))


func _male_zone(r: Rect2i, ort: Vector2) -> void:
	var nummer := 0
	if not umkehren:
		if zone == null:
			return
		nummer = _d.zonen_typen.find(zone) + 1
		if nummer == 0:
			if _d.zonen_typen.size() >= 31:
				return
			_d.zonen_typen.append(zone)
			nummer = _d.zonen_typen.size()
	ebenen |= Daten.Ebene.ZONEN
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			if _entfernung(x * Daten.ZELLE - halb - ort.x, dz) <= radius:
				_d.zonen[z * n + x] = nummer


## Malt oder entfernt nur das gewaehlte Gebiet. Andere an derselben Stelle bleiben.
func _male_gebiet(r: Rect2i, ort: Vector2) -> void:
	if gebiet == null:
		return
	var stelle := _d.gebiete_typen.find(gebiet)
	if stelle < 0:
		if umkehren or _d.gebiete_typen.size() >= Daten.GEBIETE_MAX:
			return
		_d.gebiete_typen.append(gebiet)
		stelle = _d.gebiete_typen.size() - 1
	ebenen |= Daten.Ebene.GEBIETE
	var bit := 1 << stelle
	var n := _d.punkte()
	var halb := _d.groesse * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Daten.ZELLE - halb - ort.y
		for x in range(r.position.x, r.end.x):
			if _entfernung(x * Daten.ZELLE - halb - ort.x, dz) <= radius:
				var i := z * n + x
				_d.gebiete[i] = _d.gebiete[i] & ~bit if umkehren else _d.gebiete[i] | bit

#endregion

#region Pfade

## Verteilt Punkte gleichmaessig auf dem Pfad, Anfang inklusive, Ende wenn der Abstand aufgeht.
static func verteile(pfad: PackedVector2Array, weite: float) -> PackedVector2Array:
	if pfad.size() < 2:
		return pfad.duplicate()
	var aus := PackedVector2Array([pfad[0]])
	var offen := weite
	for s in range(1, pfad.size()):
		var a := pfad[s - 1]
		var laenge := a.distance_to(pfad[s])
		var weg := 0.0
		while laenge - weg >= offen - 0.001:
			weg += offen
			aus.append(a.lerp(pfad[s], minf(weg / maxf(laenge, 0.0001), 1.0)))
			offen = weite
		offen -= laenge - weg
	return aus


## Nimmt einer von Hand gezogenen Linie das Zittern. Anfang und Ende bleiben.
static func glaette_pfad(pfad: PackedVector2Array) -> PackedVector2Array:
	if pfad.size() < 3:
		return pfad.duplicate()
	var ende := pfad[-1]
	var p := verteile(pfad, 0.5)
	if p[-1].distance_to(ende) > 0.05:
		p.append(ende)
	for durchgang in 6:
		var q := p.duplicate()
		for i in range(1, p.size() - 1):
			q[i] = (p[i - 1] + p[i] * 2.0 + p[i + 1]) * 0.25
		p = q
	return p


static func _mit_ende(pfad: PackedVector2Array, ende: Vector2) -> PackedVector2Array:
	if pfad.size() < 2 or pfad[-1].distance_to(ende) > 0.05:
		pfad.append(ende)
	return pfad


static func _mittle(werte: PackedFloat32Array, weite: int) -> PackedFloat32Array:
	var aus := werte.duplicate()
	for i in range(1, werte.size() - 1):
		# Zum Ende hin schmaler werden, damit Anfang und Ende ihre Hoehe behalten.
		var w := mini(weite, mini(i, werte.size() - 1 - i))
		var summe := 0.0
		for k in range(i - w, i + w + 1):
			summe += werte[k]
		aus[i] = summe / (2 * w + 1)
	return aus


static func _versetze(pfad: PackedVector2Array, seite: float) -> PackedVector2Array:
	if absf(seite) < 0.001:
		return pfad.duplicate()
	if pfad.size() < 2:
		return PackedVector2Array([pfad[0] + Vector2(0, seite)])
	var aus := PackedVector2Array()
	for i in pfad.size():
		var richtung := (pfad[mini(i + 1, pfad.size() - 1)] - pfad[maxi(i - 1, 0)]).normalized()
		aus.append(pfad[i] + richtung.orthogonal() * seite)
	return aus

#endregion
