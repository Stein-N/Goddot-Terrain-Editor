@tool
@icon("icons/zone.svg")
class_name TerrainSpawnZone
extends Resource
## Which monsters visibly roam a painted zone, and how many.

@export var name := "New zone"
## Color in the editor. The zone is invisible in the game.
@export var color := Color(0.95, 0.35, 0.55)
@export var monster: Array[TerrainSpawnEntry] = []
## At most this many are around the player at the same time. With "from_the_start" the number applies to the whole zone.
@export_range(1, 60) var max_count := 6
## Seconds until a new monster replaces one that was defeated or removed by the game.
@export_range(0.0, 300.0, 1.0, "suffix:s") var respawn_time := 15.0
## When the game starts, all monsters are immediately spread across the whole zone, even in plain sight. They stay no matter how far
## away the player is. Defeated ones are still replaced, but not in front of the player's eyes.
@export var from_the_start := false
@export_group("Distance to player")
@export_range(3.0, 100.0, 1.0, "suffix:m") var min_distance := 14.0
@export_range(5.0, 200.0, 1.0, "suffix:m") var max_distance := 42.0
## Monsters further away disappear again and make room for new ones.
@export_range(10.0, 300.0, 1.0, "suffix:m") var despawn_distance := 60.0
