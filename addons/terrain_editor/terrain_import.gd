@tool
extends RefCounted
## Macht aus den Dateien in res://assets/terrain_editor eigene Typen. Welche Datei was wird, steht dort in
## terrain_assets.cfg. Fuer Dateien ohne Eintrag schlaegt vorschlag() einen vor.
##
## Die cfg wird nie umgeschrieben, nur hinten ergaenzt, damit Kommentare und Reihenfolge bleiben. Jeder Typ liegt unter
## seiner Kennung in res://terrain_objekte. Karten verweisen darauf und nicht auf die Dateien im Asset-Ordner.

const Vorlage := preload("terrain_vorlage.gd")
const Vorschau := preload("terrain_vorschau.gd")
const K := TerrainObjektTyp.Kategorie

const ORDNER := "res://assets/terrain_editor"
const DATEI := "terrain_assets.cfg"
const VORSATZ := "asset_" ## So beginnen die Dateien der Typen, die von hier kommen.
const MODELLE: Array[String] = ["glb", "gltf", "fbx", "blend", "tscn", "scn"]
const BILDER: Array[String] = ["png", "jpg", "jpeg", "webp", "tga", "svg", "bmp", "exr", "hdr"]
const OBJEKTARTEN := { "steg": K.STEG, "bruecke": K.BRUECKE, "mauer": K.MAUER, "baum": K.BAUM, "busch": K.BUSCH, "pflanze": K.PFLANZE, "objekt": K.SONSTIGES }
const IGNORIEREN := "ignorieren"
const MITGELIEFERT := "mitgeliefert"

## Schluessel in der cfg -> [Eigenschaft, Art des Werts]. Eine Liste nach dem Doppelpunkt nennt die erlaubten Woerter in der
## Reihenfolge des Enums.
const OBJEKT := {
	"name": [&"name", "text"], "modelle": [&"szenen", "modelle"], "vorschau": [&"vorschau", "datei"],
	"abstand": [&"abstand", "zahl"], "groesse": [&"skala", "spanne"], "drehen": [&"zufaellig_drehen", "schalter"], "versatz": [&"versatz", "zahl"],
	"reihe": [&"art", "reihe"], "laengsachse": [&"laengsachse", "wahl:automatisch,x,z"], "enden": [&"enden", "wahl:automatisch,gerade,rund"], "senkrecht": [&"senkrecht", "schalter"],
	"standort": [&"standort", "wahl:boden,hang_aufrecht,hang_anliegend"], "schwimmt": [&"schwimmt", "schalter"], "spannt": [&"spannt", "schalter"],
	"woelbung": [&"woelbung", "zahl"], "sichtweite": [&"sichtweite", "zahl"], "kollision": [&"auto_kollision", "schalter"],
}
const FOLIAGE := {
	"name": [&"name", "text"], "modelle": [&"modelle", "modelle"], "bilder": [&"bilder", "bilder"], "dichte": [&"dichte", "zahl"],
	"hoehe": [&"bild_hoehe", "zahl"], "groesse": [&"skala", "spanne"], "farbe": [&"farbe", "farbe"], "farbvariation": [&"farbvariation", "zahl"],
	"wind": [&"wind", "zahl"], "weicht_aus": [&"weicht_aus", "schalter"], "sichtweite": [&"sichtweite", "zahl"], "schatten": [&"schatten", "schalter"],
	"waechst": [&"wo", "wahl:land,unter_wasser"], "auf_wegen": [&"auf_wegen", "schalter"], "auf_sand": [&"auf_sand", "schalter"],
}
const GRAS := {
	"name": [&"name", "text"], "modelle": [&"modelle", "modelle"], "bilder": [&"bilder", "bilder"], "vorschau": [&"vorschau", "datei"], "dichte": [&"dichte", "zahl"],
	"hoehe": [&"bild_hoehe", "zahl"], "farbe": [&"farbe", "farbe"], "farbvariation": [&"farbvariation", "zahl"], "wind": [&"wind", "zahl"], "weicht_aus": [&"weicht_aus", "schalter"],
}
const AUFKLEBER := {
	"name": [&"name", "text"], "bilder": [&"bilder", "bilder"], "normalbilder": [&"normalbilder", "bilder"], "groesse": [&"groesse", "zahl"],
	"schwankt": [&"groesse_schwankt", "zahl"], "deckkraft": [&"deckkraft", "zahl"], "farbe": [&"farbe", "farbe"], "drehen": [&"zufaellig_drehen", "schalter"],
	"folgt_strich": [&"folgt_strich", "schalter"], "abstand": [&"abstand", "zahl"], "nass": [&"nass", "schalter"], "sichtweite": [&"sichtweite", "zahl"],
}
const BODEN := {
	"name": [&"name", "text"], "textur": [&"textur", "bild"], "normalbild": [&"normalbild", "bild"], "hoehenbild": [&"hoehenbild", "bild"],
	"kachel": [&"groesse", "zahl"], "relief": [&"relief", "zahl"], "farbe": [&"farbe", "farbe"], "ausgefranst": [&"lose", "schalter"], "randstein": [&"randstein", "schalter"],
}
const PFLICHT := { "gras": ["modelle", "bilder"], "foliage": ["modelle", "bilder"], "aufkleber": ["bilder"], "boden": ["textur"], "hang": ["textur"] } ## Eines davon genuegt.

## Woran ein Vorschlag die Art erkennt: Anfang oder Ende eines Worts im Namen von Ordner oder Datei.
const WOERTER_MODELL := {
	"foliage": ["foliage", "bewuchs"], "gras": ["gras", "graes", "grass", "weizen", "wheat", "getreide", "schilf", "reed", "halm"],
	"bruecke": ["brueck", "bridge"], "steg": ["steg", "pier", "dock", "jetty"],
	"mauer": ["mauer", "wall", "zaun", "zaeun", "fence", "palisade", "gelaender"],
	"busch": ["busch", "buesch", "bush", "hecke", "hedge", "strauch", "straeuch", "shrub"],
	"baum": ["baum", "baeum", "tree", "eiche", "oak", "kiefer", "pine", "tanne", "fir", "birke", "birch", "palme", "palm", "buche", "weide"],
	"pflanze": ["blume", "flower", "farn", "fern", "pflanz", "plant", "ranke", "efeu", "ivy", "pilz", "mushroom"],
	"objekt": ["objekt", "object", "prop", "stein", "rock", "fels", "laterne", "lamp"],
}
const WOERTER_BILD := {
	"aufkleber": ["aufkleber", "decal", "sticker"], "gras": ["gras", "graes", "grass", "weizen", "wheat", "schilf", "reed", "halm"], "foliage": ["foliage", "bewuchs", "blume", "flower", "farn", "fern", "pflanz", "plant"],
	"hang": ["hang", "haeng", "fels", "cliff", "klippe"],
	"boden": ["boden", "boed", "ground", "floor", "strasse", "street", "road", "weg", "wege", "path", "belag", "pflaster", "textur", "texture"],
}

const KOPF := """; Eigene Assets fuer den Terrain Editor.
;
; Jeder Eintrag beginnt mit [art/kennung]. Die Karten merken sich nur die Kennung: Dateien darfst du umbenennen und
; verschieben, solange hier der neue Pfad steht. Die Kennung selbst bitte nicht mehr aendern.
; Arten: steg, bruecke, mauer, baum, busch, pflanze, objekt, gras, foliage, boden, hang, aufkleber
; Pfade zaehlen ab diesem Ordner. * steht fuer beliebige Zeichen im Dateinamen.
; Was hier steht, gilt. Alles, was fehlt, bekommt eine passende Voreinstellung und laesst sich in der Leiste einstellen.
;
; [mauer/burgmauer]
; name = "Burgmauer"
; modelle = ["burg/mauer_a.glb", "burg/mauer_b.glb"]
; vorschau = "burg/mauer.png"
;
; [boden/waldweg]
; textur = "boden/waldweg.png"
; kachel = 2.0
;
; Diese Dateien sollen nie vorgeschlagen werden:
; [ignorieren]
; dateien = ["quellen/*"]
;
; Mitgelieferte Assets aus der Auswahl nehmen, alle mit true oder einzeln nach Art und Name. Karten behalten sie:
; [mitgeliefert]
; ausblenden = ["baum", "gras", "mauer/zaun"]
; behalten = ["baum/laubbaum"]
"""

static var verwaist := {} ## Pfade von Typen, deren Eintrag fehlt. Karten behalten sie, in der Auswahl stehen sie nicht mehr.
## Was [mitgeliefert] ausblendet: Pfade von Typen, dazu "boden/3" und "hang/2" fuer Boeden und Hangtexturen. Karten behalten alles.
static var ausgeblendet := {}

var ordner := ORDNER
var ziel_objekte := TerrainObjektTyp.EIGENE
var ziel_foliage := TerrainFoliageTyp.EIGENE
var ziel_aufkleber := TerrainAufkleberTyp.EIGENE
var ziel_gras := TerrainGrasTyp.EIGENES_GRAS
var ziel_aussehen := TerrainAussehen.GEMEINSAM

var eintraege: Array[Dictionary] = [] ## { art, kennung, werte, zeile }
var fehler := PackedStringArray()
var hinweise := PackedStringArray()
var neue := PackedStringArray() ## Dateien ohne Eintrag, Pfade ab "ordner".
var geaendert := PackedStringArray() ## Eintraege, aus denen gerade ein Typ entstand oder sich einer geaendert hat.
var wartet := false ## Godot hat noch nicht alle Dateien importiert.
var boden_texturen := PackedStringArray() ## Bilder neuer Boeden, sie brauchen Mipmaps.

var _belegt := {} ## Dateien, die in irgendeinem Eintrag stehen.
var _ignoriert := PackedStringArray()
var _mitgeliefert: Array[Dictionary] = [] ## Die Abschnitte [mitgeliefert], meist einer.
var _speichere: Callable


func cfg_pfad() -> String:
	return ordner.path_join(DATEI)


## Liest die cfg, legt Typen an oder bringt sie auf den Stand und sucht neue Dateien. "speichere" ist (Ressource, Ziel) ->
## bool, ein leeres Ziel meint ihren bisherigen Ort.
func laufe(speichere: Callable) -> void:
	_speichere = speichere
	for liste: PackedStringArray in [fehler, hinweise, geaendert, boden_texturen]:
		liste.clear()
	wartet = false
	lies()
	var boeden: Array[Dictionary] = []
	for e in eintraege:
		if e.art in ["boden", "hang"]:
			boeden.append(e)
		else:
			_erstelle(e)
	if boeden:
		_erstelle_boeden(boeden)
	_merke_verwaiste()
	_blende_aus()
	suche_neue()
	var sortiert := Array(fehler)
	sortiert.sort_custom(func(a: String, b: String) -> bool: return _zeile_in(a) < _zeile_in(b))
	fehler = PackedStringArray(sortiert)

#region cfg lesen

## Zerlegt die Datei selbst in Eintraege. So macht ein Tippfehler nur einen davon unbrauchbar, und die Meldung kann ihn nennen.
func lies() -> void:
	eintraege.clear()
	_belegt.clear()
	_ignoriert.clear()
	_mitgeliefert.clear()
	if not FileAccess.file_exists(cfg_pfad()):
		return
	var kopf := RegEx.create_from_string("^\\s*\\[([^\\[\\]\"=,]+)\\]\\s*(;.*)?$")
	var zeilen := FileAccess.get_file_as_string(cfg_pfad()).replace("\r\n", "\n").split("\n")
	var stuecke: Array[Dictionary] = []
	for i in zeilen.size():
		var treffer := kopf.search(zeilen[i])
		if treffer:
			stuecke.append({ titel = treffer.get_string(1).strip_edges(), zeile = i + 1, text = PackedStringArray() })
		elif stuecke:
			stuecke[-1].text.append(zeilen[i])
		elif zeilen[i].strip_edges() and not zeilen[i].strip_edges().begins_with(";"):
			fehler.append("Zeile %d: Vor dem ersten Eintrag darf nur ein Kommentar stehen." % (i + 1))
	var da := {}
	for s in stuecke:
		var werte := _lies_werte(s)
		if s.titel == IGNORIEREN:
			var muster: Variant = werte.get("dateien", [])
			_ignoriert.append_array(PackedStringArray(Array(muster).map(func(m: Variant) -> String: return str(m)) if muster is Array or muster is PackedStringArray else [str(muster)]))
			continue
		if s.titel == MITGELIEFERT:
			_mitgeliefert.append({ titel = s.titel, zeile = s.zeile, werte = werte })
			continue
		var teile: PackedStringArray = s.titel.split("/")
		var arten: Array = OBJEKTARTEN.keys() + PFLICHT.keys()
		if teile.size() != 2:
			_fehler(s, "Der Titel muss [art/kennung] heißen, zum Beispiel [mauer/burgmauer].")
			continue
		if not teile[0] in arten:
			_fehler(s, "Die Art „%s“ gibt es nicht.%s" % [teile[0], _meintest_du(teile[0], arten)])
			continue
		if teile[1] != kennung_aus(teile[1]):
			_fehler(s, "Die Kennung darf nur Kleinbuchstaben, Ziffern, - und _ enthalten, zum Beispiel „%s“." % kennung_aus(teile[1]))
			continue
		var wo := "%s/%s" % ["objekt" if OBJEKTARTEN.has(teile[0]) else teile[0], teile[1]]
		if da.has(wo):
			_fehler(s, "Die Kennung „%s“ gibt es schon in Zeile %d." % [teile[1], da[wo]])
			continue
		da[wo] = s.zeile
		eintraege.append({ titel = s.titel, art = teile[0], kennung = teile[1], werte = werte, zeile = s.zeile, kaputt = s.has("kaputt") })


## Die Werte eines Eintrags. Seine Dateien gelten auch dann als vergeben, wenn sonst etwas nicht stimmt.
func _lies_werte(s: Dictionary) -> Dictionary:
	var cfg := ConfigFile.new()
	var aus := {}
	if cfg.parse("[x]\n" + "\n".join(s.text)) != OK:
		s.kaputt = true
		_fehler(s, "Hier stimmt die Schreibweise nicht. Text gehört in Anführungszeichen, Listen in eckige Klammern.")
		# Was davor stand, ist trotzdem gelesen. Es reicht, um die Dateien nicht noch einmal vorzuschlagen.
	for schluessel in cfg.get_section_keys("x") if cfg.has_section("x") else PackedStringArray():
		aus[schluessel] = cfg.get_value("x", schluessel)
	if s.titel == MITGELIEFERT:
		return aus # Dort stehen Namen und keine Dateien.
	for wert: Variant in aus.values():
		for datei: Variant in wert if wert is Array or wert is PackedStringArray else [wert]:
			if datei is String:
				for pfad in _finde(datei, []):
					_belegt[pfad] = true
	return aus


func _fehler(e: Dictionary, text: String) -> void:
	fehler.append("[%s], Zeile %d: %s" % [e.titel, e.zeile, text])


static func _zeile_in(text: String) -> int:
	return text.get_slice("Zeile ", 1).to_int()


static func _meintest_du(wort: String, moeglich: Array) -> String:
	var beste := 0.4
	var aus := ""
	for m: String in moeglich:
		if wort.to_lower().similarity(m) > beste:
			beste = wort.to_lower().similarity(m)
			aus = " Meintest du „%s“?" % m
	return aus


## Alle Dateien zu einem Pfad oder Muster. "endungen" leer laesst jede zu.
func _finde(muster: String, endungen: Array) -> PackedStringArray:
	var aus := PackedStringArray()
	if muster.is_empty():
		return aus
	var voll := muster if muster.contains("://") else ordner.path_join(muster)
	if not voll.get_file().contains("*"):
		if FileAccess.file_exists(voll) or ResourceLoader.exists(voll):
			aus.append(voll)
		return aus
	for datei in DirAccess.get_files_at(voll.get_base_dir()) if DirAccess.dir_exists_absolute(voll.get_base_dir()) else PackedStringArray():
		var endung := datei.get_extension().to_lower()
		if datei.match(voll.get_file()) and (endung in endungen if endungen else endung in MODELLE + BILDER):
			aus.append(voll.get_base_dir().path_join(datei))
	aus.sort()
	return aus

#endregion

#region Werte pruefen

## Uebersetzt die Werte eines Eintrags: { Eigenschaft: Wert }. Leer mit "gut" false, wenn etwas nicht stimmt.
func _uebersetze(e: Dictionary, tabelle: Dictionary, typ: Resource) -> Dictionary:
	var aus := {}
	if e.kaputt:
		return { gut = false }
	var gut := true
	var grenzen := {}
	for p in typ.get_property_list():
		if p.hint == PROPERTY_HINT_RANGE:
			grenzen[p.name] = String(p.hint_string).split(",")
	for schluessel: String in e.werte:
		if not tabelle.has(schluessel):
			_fehler(e, "„%s“ gibt es bei dieser Art nicht.%s" % [schluessel, _meintest_du(schluessel, tabelle.keys())])
			gut = false
			continue
		var wohin: StringName = tabelle[schluessel][0]
		var art: String = tabelle[schluessel][1]
		var wert: Variant = e.werte[schluessel]
		var passt := true
		match art.get_slice(":", 0):
			"text":
				passt = wert is String
				aus[wohin] = wert
			"schalter":
				passt = wert is bool
				aus[wohin] = wert
			"reihe":
				passt = wert is bool
				aus[wohin] = TerrainObjektTyp.Art.KETTE if passt and wert else TerrainObjektTyp.Art.EINZELN
			"zahl":
				passt = wert is float or wert is int
				if passt and grenzen.has(String(wohin)) and not _in_grenzen(float(wert), grenzen[String(wohin)]):
					_fehler(e, "„%s“ muss zwischen %s und %s liegen." % [schluessel, grenzen[String(wohin)][0], grenzen[String(wohin)][1]])
					gut = false
					continue
				aus[wohin] = float(wert) if passt else 0.0
			"spanne":
				passt = wert is Array and wert.size() == 2 and wert.all(func(w: Variant) -> bool: return (w is float or w is int) and w > 0.0)
				if passt:
					aus[&"skala_min"] = float(minf(wert[0], wert[1]))
					aus[&"skala_max"] = float(maxf(wert[0], wert[1]))
			"farbe":
				passt = wert is Color or (wert is String and Color.html_is_valid(wert))
				if passt:
					aus[wohin] = wert if wert is Color else Color.html(wert)
			"wahl":
				var worte := art.get_slice(":", 1).split(",")
				passt = wert is String and wert in worte
				aus[wohin] = worte.find(wert) if passt else 0
				if not passt:
					_fehler(e, "„%s“ kann nur %s sein." % [schluessel, " oder ".join(Array(worte).map(func(w: String) -> String: return "\"%s\"" % w))])
					gut = false
					continue
			"datei":
				passt = wert is String
				var da := _finde(wert, BILDER + ["dds", "ktx"]) if passt else PackedStringArray()
				if passt and da.is_empty():
					_fehler(e, "Die Datei „%s“ gibt es nicht." % wert)
					gut = false
					continue
				aus[wohin] = da[0] if da else ""
			"modelle", "bilder", "bild":
				var liste: Array = [wert] if wert is String else (Array(wert) if wert is Array or wert is PackedStringArray else [])
				passt = not liste.is_empty() and liste.all(func(w: Variant) -> bool: return w is String) and (art != "bild" or liste.size() == 1)
				if passt:
					var geladen: Variant = _lade(e, liste, MODELLE if art == "modelle" else BILDER)
					if geladen == null:
						gut = false
						continue
					aus[wohin] = geladen[0] if art == "bild" else geladen
		if not passt:
			var soll: String = { "text": "ein Text in Anführungszeichen", "schalter": "true oder false", "reihe": "true oder false", "zahl": "eine Zahl", "spanne": "zwei Zahlen, zum Beispiel [0.9, 1.2]", "farbe": "eine Farbe wie \"#8fae5a\"", "datei": "ein Pfad in Anführungszeichen", "bild": "ein Pfad in Anführungszeichen" }.get(art, "eine Liste von Pfaden, zum Beispiel [\"ordner/datei.glb\"]")
			_fehler(e, "„%s“ muss %s sein." % [schluessel, soll])
			gut = false
	var noetig: Array = PFLICHT.get(e.art, ["modelle"])
	if gut and not noetig.any(func(n: String) -> bool: return e.werte.has(n)):
		_fehler(e, "Es fehlt „%s“." % "“ oder „".join(noetig))
		gut = false
	return { gut = gut, werte = aus }


static func _in_grenzen(wert: float, grenze: PackedStringArray) -> bool:
	return wert >= grenze[0].to_float() - 0.0001 and (wert <= grenze[1].to_float() + 0.0001 or grenze.has("or_greater"))


## Laedt Modelle oder Bilder. null, wenn etwas fehlt oder Godot noch nicht so weit ist.
func _lade(e: Dictionary, liste: Array, endungen: Array) -> Variant:
	var szenen: Array[PackedScene] = []
	var bilder: Array[Texture2D] = []
	for muster: String in liste:
		var pfade := _finde(muster, endungen)
		if pfade.is_empty():
			_fehler(e, "Die Datei „%s“ gibt es nicht." % muster if not muster.contains("*") else "Zu „%s“ passt keine Datei." % muster)
			return null
		for pfad in pfade:
			if not ResourceLoader.exists(pfad):
				wartet = true # Godot importiert sie gleich, danach geht es weiter.
				return null
			var r := load(pfad)
			if endungen == MODELLE and r is PackedScene:
				szenen.append(r)
			elif endungen == BILDER and r is Texture2D:
				bilder.append(r)
			else:
				_fehler(e, "„%s“ ist %s." % [pfad.get_file(), "kein 3D-Modell" if endungen == MODELLE else "kein Bild"])
				return null
	return szenen if endungen == MODELLE else bilder

#endregion

#region Typen anlegen

func _ziel_von(e: Dictionary) -> String:
	return ({ "foliage": ziel_foliage, "aufkleber": ziel_aufkleber, "gras": ziel_gras }.get(e.art, ziel_objekte) as String).path_join(VORSATZ + e.kennung + ".tres")


func _erstelle(e: Dictionary) -> void:
	var ziel := _ziel_von(e)
	var typ: Resource = load(ziel) if ResourceLoader.exists(ziel) else null
	var neu := typ == null
	if neu:
		typ = { "foliage": TerrainFoliageTyp, "aufkleber": TerrainAufkleberTyp, "gras": TerrainGrasTyp }.get(e.art, TerrainObjektTyp).new()
	var tabelle: Dictionary = { "foliage": FOLIAGE, "aufkleber": AUFKLEBER, "gras": GRAS }.get(e.art, OBJEKT)
	var gelesen := _uebersetze(e, tabelle, typ)
	if not gelesen.gut:
		return
	var werte: Dictionary = gelesen.werte
	var vorher: Dictionary = typ.get_meta(&"asset", {})
	if OBJEKTARTEN.has(e.art):
		var szenen: Array[PackedScene] = werte[&"szenen"]
		if neu or szenen != typ.szenen:
			for szene in szenen:
				var vorlage := Vorlage.new(szene)
				if vorlage.meshes.is_empty():
					_fehler(e, "„%s“ enthält kein sichtbares Modell." % szene.resource_path.get_file())
					return
				for text in vorlage.pruefe(e.art in ["steg", "bruecke", "mauer"], e.art in ["steg", "bruecke"], werte.get(&"standort", 0) != 0):
					hinweise.append("%s %s." % [szene.resource_path.get_file(), text])
		if neu or vorher.get("art") != e.art:
			# Nur beim ersten Mal. Spaeter bliebe sonst nichts von dem, was in der Leiste eingestellt wurde.
			var muster := typ_aus(szenen, OBJEKTARTEN[e.art], false, werte.get(&"standort", 0) != 0)
			for was: StringName in [&"kategorie", &"art", &"senkrecht", &"schwimmt", &"spannt", &"laengsachse", &"abstand", &"auto_kollision", &"sichtweite", &"standort"]:
				if not werte.has(was):
					werte[was] = muster.get(was)
	if neu and not werte.has(&"name"):
		werte[&"name"] = String(e.kennung).capitalize()
	if not _setze(typ, werte, e) and not neu:
		return
	if neu:
		DirAccess.make_dir_recursive_absolute(ziel.get_base_dir())
	if _speichere.call(typ, ziel if neu else ""):
		geaendert.append(e.titel)
	if (OBJEKTARTEN.has(e.art) or e.art == "gras") and Vorschau.pfad_von(typ).is_empty():
		hinweise.append("[%s] hat noch kein Vorschaubild. Leg eines mit dem Namen des Modells daneben oder trag „vorschau“ ein." % e.titel)


## Setzt nur, was sich unterscheidet. Liefert, ob das etwas war.
static func _setze(typ: Resource, werte: Dictionary, e: Dictionary) -> bool:
	var anders := false
	for was: StringName in werte:
		var jetzt: Variant = typ.get(was)
		if is_equal_approx(jetzt, werte[was]) if jetzt is float else jetzt == werte[was]:
			continue
		typ.set(was, werte[was])
		anders = true
	var schluessel := PackedStringArray(e.werte.keys())
	var marke := { "art": e.art, "kennung": e.kennung, "schluessel": schluessel }
	if typ.get_meta(&"asset", {}) != marke:
		typ.set_meta(&"asset", marke)
		anders = true
	return anders


## Boeden und Hangtexturen liegen im gemeinsamen Aussehen. Ihre Nummer steht in den Karten, darum behaelt jeder seinen Platz.
func _erstelle_boeden(liste: Array[Dictionary]) -> void:
	var neu := not ResourceLoader.exists(ziel_aussehen)
	var a: TerrainAussehen = TerrainAussehen.new() if neu else load(ziel_aussehen)
	var anders := false
	for e in liste:
		var platz := -1
		var reihe := a.eigene if e.art == "boden" else a.eigene_haenge
		var ab := TerrainAussehen.FEST if e.art == "boden" else TerrainAussehen.HANG
		for i in reihe.size():
			if reihe[i] and reihe[i].get_meta(&"asset", {}).get("kennung") == e.kennung:
				platz = ab + i
		var typ := a.eigener(platz) if platz >= 0 else TerrainBodenTyp.new()
		var gelesen := _uebersetze(e, BODEN, typ)
		if not gelesen.gut:
			continue
		var werte: Dictionary = gelesen.werte
		if platz >= 0:
			if _setze(typ, werte, e):
				a.emit_changed()
				anders = true
				geaendert.append(e.titel)
			continue
		platz = a.freier_platz() if e.art == "boden" else a.freier_hang()
		if platz < 0:
			_fehler(e, "Alle %d Plätze sind belegt. Entferne erst einen anderen in der Leiste." % (TerrainAussehen.EIGENE_MAX if e.art == "boden" else TerrainAussehen.HANG_MAX))
			continue
		werte.merge(begleiter_von(werte[&"textur"].resource_path)) # Normal Map und Hoehenkarte neben der Textur.
		werte.merge({ &"name": String(e.kennung).capitalize() })
		if e.art == "hang":
			werte.merge({ &"groesse": 6.0 }) # Felswaende wirken mit grossen Kacheln besser.
		_setze(typ, werte, e)
		a.setze_eigenen(platz, typ)
		boden_texturen.append(typ.textur.resource_path)
		geaendert.append(e.titel)
		anders = true
	if anders:
		if neu:
			DirAccess.make_dir_recursive_absolute(ziel_aussehen.get_base_dir())
		_speichere.call(a, ziel_aussehen if neu else "")


## Typen, deren Eintrag jemand geloescht hat. Fehlt die ganze cfg, bleibt alles, das ist eher ein Versehen.
func _merke_verwaiste() -> void:
	verwaist.clear()
	if not FileAccess.file_exists(cfg_pfad()):
		return
	var da := {}
	for e in eintraege:
		da[_ziel_von(e)] = true
	for wo: String in [ziel_objekte, ziel_foliage, ziel_aufkleber, ziel_gras]:
		for datei in DirAccess.get_files_at(wo) if DirAccess.dir_exists_absolute(wo) else PackedStringArray():
			if datei.begins_with(VORSATZ) and datei.get_extension() == "tres" and not da.has(wo.path_join(datei)):
				verwaist[wo.path_join(datei)] = true


## Liest [mitgeliefert]. "behalten" gewinnt immer gegen "ausblenden". Bei einem Fehler gilt der Rest trotzdem.
func _blende_aus() -> void:
	ausgeblendet.clear()
	if _mitgeliefert.is_empty():
		return
	var alle := mitgelieferte()
	for e in _mitgeliefert:
		for schluessel: String in e.werte:
			if schluessel not in ["ausblenden", "behalten"]:
				_fehler(e, "„%s“ gibt es hier nicht.%s" % [schluessel, _meintest_du(schluessel, ["ausblenden", "behalten"])])
	for was: String in ["ausblenden", "behalten"]:
		for e in _mitgeliefert:
			for titel in _waehle_mitgelieferte(e, was, alle):
				for schluessel: String in alle[titel]:
					if was == "ausblenden":
						ausgeblendet[schluessel] = true
					else:
						ausgeblendet.erase(schluessel)


## Die Titel aus mitgelieferte(), die ein Wert meint: true, "baum", "baum/laubbaum", "baum/hang*" oder eine Liste davon.
func _waehle_mitgelieferte(e: Dictionary, was: String, alle: Dictionary) -> Array:
	var wert: Variant = e.werte.get(was, [])
	if wert is bool:
		return alle.keys() if wert else []
	var liste: Array = [wert] if wert is String else (Array(wert) if wert is Array or wert is PackedStringArray else [null])
	if not liste.all(func(w: Variant) -> bool: return w is String):
		_fehler(e, "„%s“ muss true oder eine Liste sein, zum Beispiel [\"baum\", \"mauer/zaun\"]." % was)
		return []
	var arten: Array = OBJEKTARTEN.keys() + PFLICHT.keys()
	var aus := []
	for wunsch: String in liste:
		var muster := _schlicht(wunsch.strip_edges()).replace(" ", "_")
		var treffer := alle.keys().filter(func(titel: String) -> bool: return titel.match(muster + "/*" if muster in arten else muster))
		if treffer.is_empty():
			_fehler(e, "Mitgeliefert ist kein „%s“.%s" % [wunsch, _meintest_du(muster, alle.keys() if muster.contains("/") else arten)])
		aus.append_array(treffer)
	return aus


## Alles, was das Addon mitbringt: "art/name" -> Schluessel fuer "ausgeblendet". Der Name ist der aus der Leiste. Wer einen
## Typ dort anpasst, bekommt eine Fassung in terrain_objekte, sie gehoert dazu.
static func mitgelieferte() -> Dictionary:
	var aus := {}
	for paar: Array in [[TerrainObjektTyp.MITGELIEFERT, TerrainObjektTyp.EIGENE, ""], [TerrainFoliageTyp.MITGELIEFERT, TerrainFoliageTyp.EIGENE, "foliage"],
			[TerrainAufkleberTyp.MITGELIEFERT, TerrainAufkleberTyp.EIGENE, "aufkleber"], [TerrainGrasTyp.MITGELIEFERTES_GRAS, TerrainGrasTyp.EIGENES_GRAS, "gras"]]:
		for datei in ResourceLoader.list_directory(paar[0]):
			var typ := load(String(paar[0]).path_join(datei)) if datei.get_extension() == "tres" else null
			if typ:
				var art: String = paar[2] if paar[2] else OBJEKTARTEN.find_key((typ as TerrainObjektTyp).gruppe())
				aus["%s/%s" % [art, kennung_aus(typ.name)]] = [typ.resource_path, String(paar[1]).path_join(datei)]
	for i in TerrainAussehen.FEST:
		aus["boden/" + kennung_aus(TerrainDaten.BODEN_NAMEN[i])] = ["boden/%d" % i]
	for i in TerrainAussehen.HANG_FEST:
		aus["hang/" + kennung_aus(TerrainAussehen.HANGARTEN[i].name)] = ["hang/%d" % i]
	return aus


## Gehoert dieser Typ in die Auswahl?
static func steht_zur_wahl(pfad: String) -> bool:
	return not verwaist.has(pfad) and not ausgeblendet.has(pfad)


## Nummern von Boeden ("boden") oder Hangtexturen ("hang") ohne die ausgeblendeten. "immer" bleibt, zum Beispiel was gerade
## benutzt ist. Ganz leer wird die Auswahl nie, ohne Boden laesst sich nicht malen.
static func waehlbar(art: String, nummern: Array, immer: Array = []) -> Array:
	var aus := nummern.filter(func(i: int) -> bool: return i in immer or not ausgeblendet.has("%s/%d" % [art, i]))
	return aus if aus else nummern


## Die passenden Einstellungen fuer neue Modelle einer Kategorie, siehe MODELLE.md.
static func typ_aus(szenen: Array[PackedScene], kategorie: TerrainObjektTyp.Kategorie, zum_streuen := false, am_hang := false) -> TerrainObjektTyp:
	var t := TerrainObjektTyp.new()
	var breite := 0.5
	var ketten := 0
	for szene in szenen:
		var vorlage := Vorlage.new(szene)
		breite = maxf(breite, vorlage.laenge)
		if vorlage.laenge > minf(vorlage.masse.size.x, vorlage.masse.size.z) * 1.5:
			ketten += 1
	t.kategorie = kategorie
	t.szenen = szenen
	if am_hang:
		t.standort = TerrainObjektTyp.Standort.HANG_AUFRECHT
	var kette := kategorie in [K.STEG, K.BRUECKE, K.MAUER] or (kategorie in [K.BUSCH, K.SONSTIGES] and ketten == szenen.size())
	if kette and not zum_streuen:
		t.art = TerrainObjektTyp.Art.KETTE
		t.senkrecht = kategorie == K.MAUER
		if kategorie in [K.STEG, K.BRUECKE]:
			t.schwimmt = true
			t.spannt = kategorie == K.BRUECKE
			# Ihre Teile sind meist breiter als lang.
			var masse := Vorlage.new(szenen[0]).masse.size
			if maxf(masse.x, masse.z) < 4.0:
				t.laengsachse = TerrainObjektTyp.Achse.X if masse.x < masse.z else TerrainObjektTyp.Achse.Z
	else:
		t.abstand = snappedf(breite * 0.9, 0.1)
	if kategorie == K.PFLANZE:
		t.auto_kollision = false
		t.sichtweite = 90.0 if am_hang else 60.0
	return t


const FARBENDUNGEN: Array[String] = ["_basecolor", "_albedo", "_diffuse", "_color", "_diff", "_col"]
const BEGLEITER := { &"normalbild": ["_normal", "_normal_gl", "_nor_gl", "_nor", "_nrm"], &"hoehenbild": ["_height", "_disp", "_displacement", "_bump"] }

## Sucht neben "stein_color.jpg" nach "stein_normal.jpg" und "stein_height.jpg".
static func begleiter_von(pfad: String) -> Dictionary:
	var satz := { &"normalbild": null, &"hoehenbild": null }
	var stamm := _ohne_farbendung(pfad.get_file().get_basename())
	for datei in ResourceLoader.list_directory(pfad.get_base_dir()):
		for was: StringName in BEGLEITER:
			for endung: String in BEGLEITER[was]:
				if satz[was] == null and datei.get_basename().nocasecmp_to(stamm + endung) == 0:
					satz[was] = load(pfad.get_base_dir().path_join(datei)) as Texture2D
	return satz


static func _ohne_farbendung(stamm: String) -> String:
	for endung in FARBENDUNGEN:
		if stamm.to_lower().ends_with(endung):
			return stamm.left(-endung.length())
	return stamm

#endregion

#region Neue Dateien

func suche_neue() -> void:
	neue.clear()
	var modelle := PackedStringArray()
	var bilder := PackedStringArray()
	_sammle(ordner, modelle, bilder)
	if Array(modelle + bilder).all(func(p: String) -> bool: return _belegt.has(p)):
		return
	# Was ein Modell selbst mitbringt, gehoert ihm: seine Texturen und bei Szenen das Modell darin.
	var gehoert := {}
	for pfad in modelle:
		for d in ResourceLoader.get_dependencies(pfad) if ResourceLoader.exists(pfad) else PackedStringArray():
			gehoert[d.get_slice("::", d.get_slice_count("::") - 1)] = true
		for endung in BILDER:
			for stamm in [pfad.get_basename(), pfad.get_base_dir().path_join(_ohne_nummer(pfad.get_file().get_basename()))]:
				gehoert["%s.%s" % [stamm, endung]] = true # Vorschaubilder
	for pfad in bilder:
		var stamm := pfad.get_basename().to_lower()
		for liste: Array in BEGLEITER.values():
			if liste.any(func(endung: String) -> bool: return stamm.ends_with(endung)):
				gehoert[pfad] = true
	for pfad in modelle + bilder:
		var kurz := pfad.trim_prefix(ordner + "/")
		if not _belegt.has(pfad) and not gehoert.has(pfad) and not Array(_ignoriert).any(func(muster: String) -> bool: return kurz.match(muster)):
			neue.append(kurz)


func _sammle(wo: String, modelle: PackedStringArray, bilder: PackedStringArray) -> void:
	if not DirAccess.dir_exists_absolute(wo) or FileAccess.file_exists(wo.path_join(".gdignore")):
		return
	for datei in DirAccess.get_files_at(wo):
		var endung := datei.get_extension().to_lower()
		if endung in MODELLE:
			modelle.append(wo.path_join(datei))
		elif endung in BILDER:
			bilder.append(wo.path_join(datei))
	for unter in DirAccess.get_directories_at(wo):
		if not unter.begins_with("."):
			_sammle(wo.path_join(unter), modelle, bilder)


## "eiche_1" und "eiche_b" sind Varianten von "eiche".
static func _ohne_nummer(stamm: String) -> String:
	var kurz := RegEx.create_from_string("([_\\- ]?\\d+|[_\\- ][a-zA-Z])$").sub(stamm, "")
	return kurz if kurz else stamm


static func kennung_aus(text: String) -> String:
	var aus := _schlicht(text)
	return RegEx.create_from_string("[^a-z0-9_\\-]+").sub(aus, "_", true).trim_prefix("_").trim_suffix("_")


static func _schlicht(text: String) -> String:
	return text.to_lower().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")


## Raet fuer jede neue Datei einen Eintrag: { text, titel }. Varianten eines Modells kommen zusammen in einen.
func vorschlag() -> Dictionary:
	var gruppen := {}
	for datei in neue:
		var modell := datei.get_extension().to_lower() in MODELLE
		var schluessel := [modell, datei.get_base_dir(), _ohne_nummer(datei.get_file().get_basename()) if modell else datei]
		if not gruppen.has(schluessel):
			gruppen[schluessel] = PackedStringArray()
		gruppen[schluessel].append(datei)
	var vergeben := {}
	for e in eintraege:
		vergeben[e.kennung] = true
	var text := ""
	var titel := PackedStringArray()
	for schluessel: Array in gruppen:
		var dateien: PackedStringArray = gruppen[schluessel]
		var stamm := String(schluessel[2]).get_file() if schluessel[0] else _ohne_farbendung(dateien[0].get_file().get_basename())
		var art := _rate(dateien[0], schluessel[0])
		var kennung := kennung_aus(stamm)
		if kennung.is_empty():
			kennung = "asset"
		var frei := kennung
		var nr := 2
		while vergeben.has(frei):
			frei = "%s_%d" % [kennung, nr]
			nr += 1
		vergeben[frei] = true
		titel.append("%s/%s" % [art, frei])
		text += "\n; Automatisch eingetragen. Stimmt die Art? Sonst hier ändern.\n[%s/%s]\nname = %s\n" % [art, frei, var_to_str(stamm.replace("_", " ").replace("-", " ").capitalize())]
		var liste := "[%s]" % ", ".join(Array(dateien).map(func(d: String) -> String: return var_to_str(d)))
		if schluessel[0]:
			text += "modelle = %s\n" % liste
			if OBJEKTARTEN.has(art) or art == "gras":
				var bild := Vorschau.neben(ordner.path_join(dateien[0]))
				if bild.is_empty():
					bild = Vorschau.neben(ordner.path_join(dateien[0]).get_base_dir().path_join(stamm + ".x"))
				text += "vorschau = %s\n" % var_to_str(bild.trim_prefix(ordner + "/")) if bild else "; vorschau = \"fehlt noch.png\"\n"
		elif art in ["boden", "hang"]:
			text += "textur = %s\nkachel = %s\n" % [var_to_str(dateien[0]), "6.0" if art == "hang" else "2.0"]
		else:
			text += "bilder = %s\n" % liste
	return { text = text, titel = titel }


## Die Art nach den Woertern im Pfad, der naechste Ordner zuerst, dann der Dateiname.
func _rate(datei: String, modell: bool) -> String:
	var teile := datei.get_base_dir().split("/", false)
	teile.reverse()
	teile.append(datei.get_file().get_basename())
	var woerter := WOERTER_MODELL if modell else WOERTER_BILD
	var trenner := RegEx.create_from_string("[a-z]+")
	for teil in teile:
		for wort in trenner.search_all(_schlicht(teil)).map(func(m: RegExMatch) -> String: return m.get_string()):
			for art: String in woerter:
				if woerter[art].any(func(w: String) -> bool: return wort.begins_with(w) or wort.ends_with(w)):
					return art
	if modell:
		return "objekt"
	# Ein durchsichtiges Bild liegt auf etwas, ein volles ist eher ein Boden.
	var bild := Vorschau._lade(ordner.path_join(datei))
	if bild and bild.is_compressed():
		bild.decompress()
	return "aufkleber" if bild and not bild.is_empty() and bild.detect_alpha() != Image.ALPHA_NONE and bild.get_pixel(0, 0).a < 0.5 else "boden"


## Haengt die Vorschlaege an die cfg an und liefert ihre Titel. Leer bei einem Fehler.
func trage_ein() -> PackedStringArray:
	var v := vorschlag()
	return v.titel if v.titel and _haenge_an(v.text) else PackedStringArray()


## Legt Ordner und cfg mit einer kurzen Anleitung an, wenn es sie noch nicht gibt.
func bereite_vor() -> bool:
	return FileAccess.file_exists(cfg_pfad()) or _haenge_an("")


func _haenge_an(text: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ordner)
	var bisher := KOPF
	if FileAccess.file_exists(cfg_pfad()):
		var alt := FileAccess.open(cfg_pfad(), FileAccess.READ)
		if alt == null:
			return false # Lieber nichts tun, als eine gesperrte Datei zu ueberschreiben.
		bisher = alt.get_as_text()
		alt.close()
	if bisher and not bisher.ends_with("\n"):
		bisher += "\n"
	var datei := FileAccess.open(cfg_pfad(), FileAccess.WRITE)
	if datei == null:
		return false
	return datei.store_string(bisher + text)

#endregion
