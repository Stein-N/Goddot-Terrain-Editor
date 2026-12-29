@tool
@icon("icons/area.svg")
class_name TerrainArea
extends Resource
## A named area on the map, e.g. a town, a route or a place that triggers an event.
## Areas may overlap. When the character enters or leaves one, TerrainWorld reports it.

enum Kind { TOWN, ROUTE, EVENT, OTHER }

const CUSTOM_ITEMS := "res://terrain_objects/areas"

## Freely selectable, e.g. for the caption shown on entering.
@export var name := "New area"
@export var kind := Kind.TOWN
## Color in the editor. The area is invisible in the game.
@export var color := Color(1.0, 0.75, 0.2)
@export_group("Music")
## Plays while the character is in the area. Empty: The music of an area below is used, otherwise the background music of the map.
@export var music: AudioStream
@export_range(-60.0, 12.0, 0.5, "suffix:dB") var volume := 0.0
## How long the change to this music takes.
@export_range(0.0, 15.0, 0.1, "suffix:s") var crossfade := 2.0
## Where areas overlap, the music with the highest rank plays; if the ranks are equal, that of the area entered last.
@export_range(-10, 10) var rank := 0
@export_group("Event")
## Reported on entering with the signal area_event. Empty: no event.
@export var event := &""
## Only triggers on the first entry, see TerrainWorld.finished_events.
@export var only_once := false
@export_group("")
## Anything else your game wants to know, e.g. { "weather": "rain", "level": 12 }.
@export var properties := {}
