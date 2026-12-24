@tool
@icon("icons/zone.svg")
class_name TerrainSpawnZone
extends Resource
## Welche Monster in einer gemalten Zone sichtbar umherlaufen und wie viele.

@export var name := "Neue Zone"
## Farbe im Editor. Im Spiel ist die Zone unsichtbar.
@export var farbe := Color(0.95, 0.35, 0.55)
@export var monster: Array[TerrainSpawnEintrag] = []
## So viele sind hoechstens gleichzeitig rund um den Spieler da.
@export_range(1, 60) var hoechstens := 6
## Sekunden, bis fuer ein besiegtes oder vom Spiel entferntes Monster ein neues kommt.
@export_range(0.0, 300.0, 1.0, "suffix:s") var nachschub := 15.0
@export_group("Entfernung zum Spieler")
@export_range(3.0, 100.0, 1.0, "suffix:m") var naechstens := 14.0
@export_range(5.0, 200.0, 1.0, "suffix:m") var weitestens := 42.0
## Weiter entfernte Monster verschwinden wieder und machen Platz fuer neue.
@export_range(10.0, 300.0, 1.0, "suffix:m") var verschwindet_ab := 60.0
