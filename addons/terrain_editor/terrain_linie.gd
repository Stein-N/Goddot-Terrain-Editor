@tool
@icon("icons/linie.svg")
class_name TerrainLinie
extends Resource
## Ein gezogener Fluss, eine Strasse oder eine Reihe wie Mauer, Hecke, Steg und Bruecke. Merkt sich Verlauf, Einstellungen und was sie am Boden
## veraendert hat, damit man sie spaeter verschieben oder spurlos loeschen kann. Nach dem Anlegen nicht mehr veraendern,
## Rueckgaengig verlaesst sich darauf. Gebraucht wird sie nur im Editor, siehe terrain_linien.gd.

const ANLAUF := 2.0 ## So weit laeuft eine Linie hoechstens gerade von einem Verbinder weg, in Metern.

enum Art { FLUSS, STRASSE, REIHE = 3 } ## Die 2 waren bis Version 1.6 Sprungkanten.

@export_storage var art := Art.FLUSS
## Punkte zum Anfassen, dazwischen laeuft eine weiche Kurve.
@export_storage var punkte := PackedVector2Array()
## Der von Hand gezogene Verlauf. Leer, sobald Punkte verschoben wurden, dann gilt die Kurve.
@export_storage var gezogen := PackedVector2Array()
## Je Punkt, wie viele Meter er ueber (oder unter) dem Boden liegt, auf dem die Linie gezogen wurde. Leer: alle auf dem Boden.
@export_storage var hub := PackedFloat32Array()
## Je Punkt 1, wo die Kurve eine Ecke macht statt rund weiterzulaufen. Leer: keine Ecken.
@export_storage var ecken := PackedByteArray()
## Je Punkt die Nummer seiner Kreuzung, 0 ohne. Punkte verschiedener Linien mit derselben Nummer gehoeren zusammen und
## bewegen sich gemeinsam. Leer: keine Kreuzungen.
@export_storage var knoten := PackedInt32Array()
## Nur bei Reihen: woraus sie besteht und ihre gesetzten Teile, siehe TerrainDaten.SCHRITT.
@export_storage var typ: TerrainObjektTyp
@export_storage var objekte := PackedFloat32Array()
## Woran Anfang und Ende haengen: der Pfad zu einem TerrainVerbinder ab der Wurzel der Szene, leer fuer ein freies Ende.
@export_storage var verbinder := PackedStringArray()
## In welche Richtung die Linie von Anfang und Ende weggeht. Null: wie es sich ergibt.
@export_storage var richtungen := PackedVector2Array()
## Einstellungen des Pinsels, siehe terrain_linien.gd.
@export_storage var einstellungen := {}
## Veraenderte Stellen, relativ zur Kartenmitte. So bleiben sie richtig, wenn die Karte groesser wird.
@export_storage var hoehen_orte := PackedInt32Array()
@export_storage var hoehen_vorher := PackedFloat32Array()
@export_storage var hoehen_nachher := PackedFloat32Array()
@export_storage var boden_orte := PackedInt32Array()
@export_storage var boden_vorher := PackedByteArray() ## Je Stelle boden_a und boden_b, mit eigenen Boeden auch c und d, ab dem neunten auch e und f.
@export_storage var boden_nachher := PackedByteArray()
@export_storage var wasser_orte := PackedInt32Array()
@export_storage var wasser_vorher := PackedFloat32Array() ## Je Stelle Spiegel und gewuenschte Tiefe.
@export_storage var wasser_nachher := PackedFloat32Array()
@export_storage var fluss_vorher := PackedByteArray() ## Je Stelle Art und Stroemung x, z.
@export_storage var fluss_nachher := PackedByteArray()
@export_storage var faelle := PackedFloat32Array()
@export_storage var faelle_vorher := PackedFloat32Array() ## Wasserfaelle, die sie ersetzt hat.


func radius() -> float:
	return einstellungen.get(&"radius", 0.3 if art == Art.REIHE else 1.0)


## Der Verlauf, wie er gezeichnet wird.
func verlauf() -> PackedVector2Array:
	return gezogen if gezogen else kurve_ab(punkte, ecken, richtungen)


## Haengt dieses Ende an einem Verbinder? 0 ist der Anfang, 1 das Ende.
func haengt(ende: int) -> bool:
	return verbinder.size() == 2 and not verbinder[ende].is_empty()


## Der Verlauf durch andere Punkte, zum Beispiel waehrend einer verschoben wird. Ecken bleiben Ecken.
func verlauf_durch(andere: PackedVector2Array) -> PackedVector2Array:
	var wohin := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	for ende in richtungen.size():
		if andere[-ende] == punkte[-ende]:
			wohin[ende] = richtungen[ende]
	return kurve_ab(andere, ecken_fuer(andere), wohin)


## Wie kurve(), aber an den Enden geht es erst ein Stueck in die vorgegebene Richtung.
static func kurve_ab(p: PackedVector2Array, ecken_: PackedByteArray, wohin: PackedVector2Array) -> PackedVector2Array:
	if p.size() < 2 or wohin.size() < 2 or (wohin[0] == Vector2.ZERO and wohin[1] == Vector2.ZERO):
		return kurve(p, ecken_)
	var orte := p.duplicate()
	var knicke := ecken_.duplicate()
	knicke.resize(p.size())
	if wohin[0]:
		orte.insert(1, p[0] + wohin[0] * minf(ANLAUF, p[0].distance_to(p[1]) / 3.0))
		knicke.insert(1, 0)
	if wohin[1]:
		orte.insert(orte.size() - 1, p[-1] + wohin[1] * minf(ANLAUF, p[-1].distance_to(p[-2]) / 3.0))
		knicke.insert(knicke.size() - 1, 0)
	return kurve(orte, knicke)


## Welche Punkte einer geaenderten Liste Ecken sind. Gleich viele: Sie gehoeren der Reihe nach zusammen. Sonst kam einer
## dazu oder fiel weg, und es zaehlt der Ort.
func ecken_fuer(andere: PackedVector2Array) -> PackedByteArray:
	if ecken.is_empty() or andere.size() == punkte.size():
		return ecken.duplicate()
	var aus := PackedByteArray()
	for p in andere:
		var i := punkte.find(p)
		aus.append(ecken[i] if i >= 0 else 0)
	return aus


## Dasselbe fuer die Kreuzungen.
func knoten_fuer(andere: PackedVector2Array) -> PackedInt32Array:
	if knoten.is_empty() or andere.size() == punkte.size():
		return knoten.duplicate()
	var aus := PackedInt32Array()
	for p in andere:
		var i := punkte.find(p)
		aus.append(knoten[i] if i >= 0 else 0)
	return aus


## Nummer der Kreuzung an einem Punkt oder 0.
func knoten_von(punkt: int) -> int:
	return knoten[punkt] if punkt >= 0 and punkt < knoten.size() else 0


## Laesst sich die Hoehe ihrer Punkte verstellen? Eine Strasse, die den Boden nicht ebnet, liegt nur darauf.
func hat_hoehe() -> bool:
	return art == Art.FLUSS or (art == Art.STRASSE and einstellungen.get(&"strasse_ebnen", true))


## Hub eines Punkts.
func hub_von(punkt: int) -> float:
	return hub[punkt] if punkt >= 0 and punkt < hub.size() else 0.0


## Welche Stelle eines Verlaufs zu welchem Punkt gehoert.
static func stellen(pfad: PackedVector2Array, orte: PackedVector2Array) -> PackedInt32Array:
	var aus := PackedInt32Array()
	var ab := 0
	for k in orte.size():
		var bester := ab
		for i in range(ab, pfad.size()):
			if pfad[i].distance_squared_to(orte[k]) < pfad[bester].distance_squared_to(orte[k]):
				bester = i
		if k == orte.size() - 1:
			bester = pfad.size() - 1
		aus.append(bester)
		ab = bester
	return aus


## Hub an jeder Stelle eines Verlaufs. Leer, wenn alle Punkte auf dem Boden liegen. Er geht genau durch jeden Punkt und
## dazwischen weich von einem zum naechsten, ohne ueberzuschwingen. So bleibt jeder, wo er ist, wenn man andere bewegt.
## Wo "fest" nicht 0 ist, bleibt der Hub 0.
static func hub_entlang(pfad: PackedVector2Array, orte: PackedVector2Array, hub_: PackedFloat32Array, fest := PackedByteArray()) -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	if pfad.is_empty() or hub_.size() != orte.size() or hub_.count(0.0) == hub_.size():
		return aus
	var ziele := {}
	var wo := stellen(pfad, orte)
	for k in wo.size():
		ziele[wo[k]] = hub_[k]
	for i in fest.size():
		if fest[i]:
			ziele[i] = 0.0
	var weg := PackedFloat32Array([0.0])
	for i in range(1, pfad.size()):
		weg.append(weg[-1] + pfad[i].distance_to(pfad[i - 1]))
	var bei := PackedInt32Array(ziele.keys())
	bei.sort()
	var steigung := PackedFloat32Array([0.0])
	for k in range(1, bei.size() - 1):
		var davor: float = (ziele[bei[k]] - ziele[bei[k - 1]]) / maxf(weg[bei[k]] - weg[bei[k - 1]], 0.001)
		var danach: float = (ziele[bei[k + 1]] - ziele[bei[k]]) / maxf(weg[bei[k + 1]] - weg[bei[k]], 0.001)
		steigung.append(2.0 * davor * danach / (davor + danach) if davor * danach > 0.0 else 0.0)
	steigung.append(0.0)
	aus.resize(pfad.size())
	aus.fill(ziele[bei[-1]])
	for i in bei[0]:
		aus[i] = ziele[bei[0]]
	for k in range(1, bei.size()):
		var laenge := maxf(weg[bei[k]] - weg[bei[k - 1]], 0.001)
		for i in range(bei[k - 1], bei[k]):
			var t := (weg[i] - weg[bei[k - 1]]) / laenge
			var u := 1.0 - t
			aus[i] = ziele[bei[k - 1]] * (1.0 + 2.0 * t) * u * u + ziele[bei[k]] * (3.0 - 2.0 * t) * t * t + laenge * t * u * (steigung[k - 1] * u - steigung[k] * t)
	return aus


## Weiche Kurve durch alle Punkte. Mit zweien ist sie gerade. Die Zeitpunkte nach Abstand verhindern Schlaufen. An Ecken
## faengt sie neu an.
static func kurve(p: PackedVector2Array, ecken_ := PackedByteArray()) -> PackedVector2Array:
	for i in range(1, mini(ecken_.size(), p.size()) - 1):
		if ecken_[i]:
			return kurve(p.slice(0, i + 1)) + kurve(p.slice(i), ecken_.slice(i)).slice(1)
	if p.size() < 3:
		return p.duplicate()
	var aus := PackedVector2Array()
	for i in p.size() - 1:
		var a := p[i]
		var b := p[i + 1]
		var davor := p[i - 1] if i > 0 else a * 2.0 - b
		var danach := p[i + 2] if i + 2 < p.size() else b * 2.0 - a
		var zeit := maxf(sqrt(a.distance_to(b)), 0.01)
		var schritte := maxi(ceili(a.distance_to(b) / 0.5), 1)
		for k in schritte:
			aus.append(a.cubic_interpolate_in_time(b, davor, danach, k / float(schritte), zeit, -maxf(sqrt(davor.distance_to(a)), 0.01), zeit + maxf(sqrt(b.distance_to(danach)), 0.01)))
	aus.append(p[-1])
	return aus
