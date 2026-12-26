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
