@tool
@icon("icons/zone.svg")
class_name TerrainSpawnEintrag
extends Resource
## Ein Monster in einer Spawn-Zone.

## Die Szene des Monsters. Verhalten und Animationen bringt sie selbst mit.
@export var szene: PackedScene
## Wie oft es im Vergleich zu den anderen erscheint. 10 kommt zehnmal so oft wie 1.
@export_range(0.1, 10.0, 0.1) var haeufigkeit := 5.0
## Wie viele zusammen erscheinen.
@export_range(1, 8) var gruppe_min := 1
@export_range(1, 8) var gruppe_max := 1
## Erscheint auf der Wasseroberflaeche statt an Land.
@export var im_wasser := false
## So viel Platz muss ringsum frei sein, bei Wasser so viel Wasser.
@export_range(0.3, 10.0, 0.1, "suffix:m") var platz := 0.7
