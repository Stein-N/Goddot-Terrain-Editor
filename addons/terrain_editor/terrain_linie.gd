@tool
@icon("icons/linie.svg")
class_name TerrainLinie
extends Resource
## Ein gezogener Fluss, eine Strasse oder eine Sprungkante. Merkt sich Verlauf, Einstellungen und was sie am Boden
## veraendert hat, damit man sie spaeter verschieben oder spurlos loeschen kann. Nach dem Anlegen nicht mehr veraendern,
## Rueckgaengig verlaesst sich darauf. Gebraucht wird sie nur im Editor, siehe terrain_linien.gd.

enum Art { FLUSS, STRASSE, KANTE }

@export_storage var art := Art.FLUSS
## Punkte zum Anfassen, dazwischen laeuft eine weiche Kurve.
@export_storage var punkte := PackedVector2Array()
## Der von Hand gezogene Verlauf. Leer, sobald Punkte verschoben wurden, dann gilt die Kurve.
@export_storage var gezogen := PackedVector2Array()
## Je Punkt, wie viele Meter er ueber (oder unter) dem Boden liegt, auf dem die Linie gezogen wurde. Leer: alle auf dem Boden.
@export_storage var hub := PackedFloat32Array()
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
@export_storage var kanten := PackedFloat32Array()
@export_storage var faelle := PackedFloat32Array()
@export_storage var faelle_vorher := PackedFloat32Array() ## Wasserfaelle, die sie ersetzt hat.


func radius() -> float:
	return einstellungen.get(&"radius", 1.0)


## Der Verlauf, wie er gezeichnet wird.
func verlauf() -> PackedVector2Array:
	return gezogen if gezogen else kurve(punkte)


## Laesst sich die Hoehe ihrer Punkte verstellen? Eine Sprungkante hat ueberall dieselbe Hoehe ueber dem Boden, eine Strasse,
## die ihn nicht ebnet, liegt nur darauf.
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


## Weiche Kurve durch alle Punkte. Mit zweien ist sie gerade. Die Zeitpunkte nach Abstand verhindern Schlaufen.
static func kurve(p: PackedVector2Array) -> PackedVector2Array:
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
