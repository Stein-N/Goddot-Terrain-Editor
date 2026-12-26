@tool
@icon("icons/boden.svg")
class_name TerrainAussehen
extends Resource
## Farben und Texturen der Boeden. Als .tres gespeichert laesst sich ein Aussehen fuer alle Karten teilen.

## Dieses Aussehen legt die Werkzeugleiste an. Neue Karten uebernehmen es.
const GEMEINSAM := "res://terrain_objekte/aussehen.tres"
const FEST := 8 ## So viele Boeden sind eingebaut.
const EIGENE_MAX := 16 ## Eigene Boeden und Strassen zusammen.
const HANG_MAX := 24 ## Eigene Hangtexturen.
## Mitgelieferte Texturen fuer Abhaenge. Die Nummern stehen in den Karten, bitte nur hinten ergaenzen.
## Nummer 0 ist zugleich der Boden "Fels". "tiefe" ist die Tiefe des Reliefs in Metern.
const HANGARTEN: Array[Dictionary] = [
	{ name = "Bergwand", datei = "bergwand", farbe = Color(0.54, 0.50, 0.45), tiefe = 0.30, kachel = HANG_KACHEL },
	{ name = "Schichtfels", datei = "schichtfels", farbe = Color(0.70, 0.53, 0.38), tiefe = 0.30, kachel = HANG_KACHEL },
	{ name = "Schiefer", datei = "schiefer", farbe = Color(0.33, 0.36, 0.41), tiefe = 0.25, kachel = HANG_KACHEL },
	{ name = "Moosfels", datei = "moosfels", farbe = Color(0.42, 0.46, 0.33), tiefe = 0.30, kachel = HANG_KACHEL },
	{ name = "Kalkfels", datei = "kalkfels", farbe = Color(0.76, 0.74, 0.69), tiefe = 0.30, kachel = HANG_KACHEL },
	{ name = "Erdhang", datei = "erdhang", farbe = Color(0.50, 0.38, 0.27), tiefe = 0.18, kachel = HANG_KACHEL },
	{ name = "Eiswand", datei = "eiswand", farbe = Color(0.66, 0.81, 0.90), tiefe = 0.22, kachel = HANG_KACHEL },
	{ name = "Bruchstein", datei = "bruchstein", farbe = Color(0.54, 0.50, 0.45), tiefe = 0.12, kachel = 5.0 },
]
const HANG_KACHEL := 10.0 ## Kantenlaenge ihrer Kacheln in Metern.
const HANG_FEST := 8
## Eigene Hangtexturen werden wie Boeden angesprochen, ihre Nummern beginnen hier.
const HANG := 100
## Und ab hier das, was an den mitgelieferten Hangtexturen ausgetauscht ist. HANG_ERSATZ + 2 gehoert zum Schiefer.
## Die Bergwand hat hier nichts, sie ist der Boden "Fels".
const HANG_ERSATZ := 200

@export_group("Farben")
## Faerben die mitgelieferten Texturen um. Bei eigenen Texturen ohne Wirkung.
@export var wiese := Color(0.47, 0.70, 0.30): set = _setze_wiese
@export var erde := Color(0.77, 0.64, 0.47): set = _setze_erde
@export var sand := Color(0.90, 0.82, 0.65): set = _setze_sand
@export var fels := Color(0.54, 0.50, 0.45): set = _setze_fels
@export var waldboden := Color(0.36, 0.39, 0.21): set = _setze_waldboden
@export var pflaster := Color(0.72, 0.67, 0.56): set = _setze_pflaster
@export var asphalt := Color(0.43, 0.43, 0.45): set = _setze_asphalt
@export var kies := Color(0.63, 0.58, 0.49): set = _setze_kies
@export var hohes_gras := Color(0.30, 0.56, 0.22): set = _setze_hohes_gras
@export var wasser_flach := Color(0.42, 0.78, 0.90): set = _setze_wasser_flach
@export var wasser_tief := Color(0.13, 0.47, 0.80): set = _setze_wasser_tief
## Ab etwa zehn Metern Tiefe.
@export var wasser_tiefsee := Color(0.05, 0.22, 0.50): set = _setze_wasser_tiefsee

@export_group("Eigene Texturen")
## Reihenfolge: Wiese, Erde, Sand, Fels, Waldboden, Pflaster, Asphalt, Kies.
## Leere Plaetze nutzen Farbe und eingebautes Muster.
@export var texturen: Array[Texture2D] = [null, null, null, null, null, null, null, null]: set = _setze_texturen
## Kantenlaenge einer Texturkachel in Metern, in derselben Reihenfolge.
@export var textur_groessen := PackedFloat32Array([2, 2, 2, 2, 2, 2, 2, 2]): set = _setze_textur_groessen
## Normal Maps (OpenGL-Format) und Hoehenkarten zu den eigenen Texturen, in derselben Reihenfolge.
@export var normalbilder: Array[Texture2D] = [null, null, null, null, null, null, null, null]: set = _setze_normalbilder
@export var hoehenbilder: Array[Texture2D] = [null, null, null, null, null, null, null, null]: set = _setze_hoehenbilder
## Staerke von Normal Map und Parallax je Boden, 0 bis 3. Gilt auch fuer die mitgelieferten Texturen.
@export var reliefs := PackedFloat32Array([1, 1, 1, 1, 1, 1, 1, 1]): set = _setze_reliefs
## Heller Rand an Pflaster und Asphalt.
@export var randstein := true: set = _setze_randstein

@export_group("Eigene Typen")
## Eigene Strassen, Wege und Boeden. Die Reihenfolge gehoert zu den gemalten Karten, bitte nicht umsortieren.
@export var eigene: Array[TerrainBodenTyp] = []: set = _setze_eigene

@export_group("Haenge")
## Diese Textur bekommen alle Abhaenge, auf die nichts anderes gemalt ist.
@export var hang_standard := 0: set = _setze_hang_standard
## Eigene Texturen fuer Abhaenge. Die Reihenfolge gehoert zu den gemalten Karten, bitte nicht umsortieren.
@export var eigene_haenge: Array[TerrainBodenTyp] = []: set = _setze_eigene_haenge
## Ausgetauschte Texturen und Reliefstaerken der mitgelieferten, in der Reihenfolge von hang_standard. Leere Plaetze
## bleiben, wie sie sind. Die Bergwand tauschst du oben bei den Boeden als Fels aus.
@export var hang_ersatz: Array[TerrainBodenTyp] = []: set = _setze_hang_ersatz
## Ab dieser Steigung wird der Boden automatisch zu Fels. 90 schaltet das aus.
@export_range(10.0, 90.0, 1.0, "suffix:°") var fels_ab_winkel := 45.0: set = _setze_winkel


## Fertig berechnete Reliefs eigener Texturen, damit das Spiel beim Laden nicht rechnen muss: Boden -> [Kennung, Daten].
@export_storage var reliefdaten := {}

var geaendert := false ## true, solange Aenderungen aus der Werkzeugleiste nicht gespeichert sind.


## Alle belegten Bodennummern: erst die acht mitgelieferten, dann die eigenen.
func boeden() -> PackedInt32Array:
	var aus := PackedInt32Array(range(FEST))
	for i in eigene.size():
		if eigene[i] and i < EIGENE_MAX:
			aus.append(FEST + i)
	return aus


func eigener(boden: int) -> TerrainBodenTyp:
	if boden >= HANG_ERSATZ:
		return hang_ersatz[boden - HANG_ERSATZ] if boden - HANG_ERSATZ < hang_ersatz.size() else null
	if boden >= HANG:
		return eigene_haenge[boden - HANG] if boden - HANG < eigene_haenge.size() else null
	return eigene[boden - FEST] if boden >= FEST and boden - FEST < eigene.size() else null


func freier_platz() -> int:
	for i in EIGENE_MAX:
		if i >= eigene.size() or eigene[i] == null:
			return FEST + i
	return -1


## Alle benutzbaren Hangtexturen: erst die mitgelieferten, ab HANG_FEST die eigenen.
func haenge() -> PackedInt32Array:
	var aus := PackedInt32Array(range(HANG_FEST))
	for i in mini(eigene_haenge.size(), HANG_MAX):
		if eigene_haenge[i]:
			aus.append(HANG_FEST + i)
	return aus


func hang_name(art: int) -> String:
	if art < HANG_FEST:
		return HANGARTEN[art].name
	var typ := eigener(HANG + art - HANG_FEST)
	return typ.name if typ else hang_name(0)


func freier_hang() -> int:
	for i in HANG_MAX:
		if i >= eigene_haenge.size() or eigene_haenge[i] == null:
			return HANG + i
	return -1


## Zeigt im Inspektor die Namen der Hangtexturen statt ihrer Nummern.
func _validate_property(eigenschaft: Dictionary) -> void:
	if eigenschaft.name == &"hang_standard":
		eigenschaft.hint = PROPERTY_HINT_ENUM
		eigenschaft.hint_string = ",".join(Array(haenge()).map(func(art: int) -> String: return "%s:%d" % [hang_name(art).replace(",", " ").replace(":", " "), art]))


## Liest eine Eigenschaft eines Bodens: name, textur, normalbild, hoehenbild, relief, groesse, farbe, lose, randstein.
func lies(boden: int, was: StringName) -> Variant:
	if was == &"hang_standard":
		return hang_standard
	if boden >= HANG_ERSATZ and was != &"textursatz":
		var art := HANGARTEN[boden - HANG_ERSATZ]
		var ersatz := eigener(boden)
		if was == &"name" or (was == &"farbe" and (ersatz == null or ersatz.textur == null)):
			return art[was]
		return ersatz.get(was) if ersatz else { &"relief": 1.0, &"groesse": art.kachel }.get(was)
	if boden >= FEST and was != &"textursatz":
		var typ := eigener(boden)
		return typ.get(was) if typ else null
	match was:
		&"name": return String(TerrainDaten.BODEN_NAMEN[boden])
		&"textur": return texturen[boden] if boden < texturen.size() else null
		&"groesse": return textur_groessen[boden] if boden < textur_groessen.size() else 2.0
		&"farbe": return farben()[boden]
		&"textursatz": return { textur = lies(boden, &"textur"), normalbild = lies(boden, &"normalbild"), hoehenbild = lies(boden, &"hoehenbild") }
		&"normalbild": return normalbilder[boden] if boden < normalbilder.size() else null
		&"hoehenbild": return hoehenbilder[boden] if boden < hoehenbilder.size() else null
		&"relief": return reliefs[boden] if boden < reliefs.size() else 1.0
		&"lose": return boden < 5 or boden == 7
		&"randstein": return randstein and boden in [5, 6]
	return null


func setze(boden: int, was: StringName, wert: Variant) -> void:
	geaendert = true
	if was == &"hang_standard":
		hang_standard = wert
		return
	if was == &"textursatz":
		for teil: StringName in wert:
			setze(boden, teil, wert[teil])
		return
	if boden >= HANG_ERSATZ and eigener(boden) == null:
		var neu := TerrainBodenTyp.new()
		neu.name = HANGARTEN[boden - HANG_ERSATZ].name
		neu.groesse = HANGARTEN[boden - HANG_ERSATZ].kachel
		var liste := hang_ersatz.duplicate()
		if liste.size() <= boden - HANG_ERSATZ:
			liste.resize(boden - HANG_ERSATZ + 1)
		liste[boden - HANG_ERSATZ] = neu
		hang_ersatz = liste
	if boden >= FEST:
		if eigener(boden):
			eigener(boden).set(was, wert)
			emit_changed()
		return
	match was:
		&"textur":
			var liste := texturen.duplicate()
			liste.resize(FEST)
			liste[boden] = wert
			texturen = liste
		&"groesse":
			var liste := textur_groessen.duplicate()
			while liste.size() < FEST:
				liste.append(2.0)
			liste[boden] = wert
			textur_groessen = liste
		&"normalbild", &"hoehenbild":
			var liste := (normalbilder if was == &"normalbild" else hoehenbilder).duplicate()
			liste.resize(FEST)
			liste[boden] = wert
			if was == &"normalbild":
				normalbilder = liste
			else:
				hoehenbilder = liste
		&"relief":
			var liste := reliefs.duplicate()
			while liste.size() < FEST:
				liste.append(1.0)
			liste[boden] = wert
			reliefs = liste
		&"randstein":
			randstein = wert


## Belegt einen eigenen Platz oder gibt ihn mit null frei. Andere Plaetze verrutschen dabei nicht.
func setze_eigenen(boden: int, typ: TerrainBodenTyp) -> void:
	geaendert = true
	var am_hang := boden >= HANG
	var platz := boden - (HANG if am_hang else FEST)
	var liste := (eigene_haenge if am_hang else eigene).duplicate()
	if liste.size() <= platz:
		liste.resize(platz + 1)
	liste[platz] = typ
	if am_hang:
		eigene_haenge = liste
	else:
		eigene = liste


func farben() -> PackedColorArray:
	return PackedColorArray([wiese, erde, sand, fels, waldboden, pflaster, asphalt, kies])


func _setze_wiese(w: Color) -> void: wiese = w; emit_changed()
func _setze_erde(w: Color) -> void: erde = w; emit_changed()
func _setze_sand(w: Color) -> void: sand = w; emit_changed()
func _setze_fels(w: Color) -> void: fels = w; emit_changed()
func _setze_waldboden(w: Color) -> void: waldboden = w; emit_changed()
func _setze_pflaster(w: Color) -> void: pflaster = w; emit_changed()
func _setze_asphalt(w: Color) -> void: asphalt = w; emit_changed()
func _setze_kies(w: Color) -> void: kies = w; emit_changed()
func _setze_hohes_gras(w: Color) -> void: hohes_gras = w; emit_changed()
func _setze_wasser_flach(w: Color) -> void: wasser_flach = w; emit_changed()
func _setze_wasser_tiefsee(w: Color) -> void: wasser_tiefsee = w; emit_changed()
func _setze_wasser_tief(w: Color) -> void: wasser_tief = w; emit_changed()
func _setze_texturen(w: Array[Texture2D]) -> void: texturen = w; emit_changed()
func _setze_normalbilder(w: Array[Texture2D]) -> void: normalbilder = w; emit_changed()
func _setze_hoehenbilder(w: Array[Texture2D]) -> void: hoehenbilder = w; emit_changed()
func _setze_reliefs(w: PackedFloat32Array) -> void: reliefs = w; emit_changed()
func _setze_textur_groessen(w: PackedFloat32Array) -> void: textur_groessen = w; emit_changed()
func _setze_hang_standard(w: int) -> void: hang_standard = w; emit_changed()
func _setze_eigene(w: Array[TerrainBodenTyp]) -> void:
	_beobachte(eigene, w)
	eigene = w
	emit_changed()


func _setze_eigene_haenge(w: Array[TerrainBodenTyp]) -> void:
	_beobachte(eigene_haenge, w)
	eigene_haenge = w
	notify_property_list_changed()
	emit_changed()


func _setze_hang_ersatz(w: Array[TerrainBodenTyp]) -> void:
	_beobachte(hang_ersatz, w)
	hang_ersatz = w
	emit_changed()


func _beobachte(alte: Array[TerrainBodenTyp], neue: Array[TerrainBodenTyp]) -> void:
	for typ in alte:
		if typ and typ.changed.is_connected(emit_changed):
			typ.changed.disconnect(emit_changed)
	for typ in neue:
		if typ and not typ.changed.is_connected(emit_changed):
			typ.changed.connect(emit_changed)


func _setze_randstein(w: bool) -> void: randstein = w; emit_changed()
func _setze_winkel(w: float) -> void: fels_ab_winkel = w; emit_changed()
