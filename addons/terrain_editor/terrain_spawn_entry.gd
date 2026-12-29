@tool
@icon("icons/zone.svg")
class_name TerrainSpawnEntry
extends Resource
## A monster in a spawn zone.

## The scene of the monster. It brings its own behavior and animations.
@export var scene: PackedScene
## How often it appears compared to the others. 10 appears ten times as often as 1.
@export_range(0.1, 10.0, 0.1) var frequency := 5.0
## How many appear together.
@export_range(1, 8) var group_min := 1
@export_range(1, 8) var group_max := 1
## Appears on the water surface instead of on land.
@export var in_water := false
## How much space must be clear all around; for water, how much water.
@export_range(0.3, 10.0, 0.1, "suffix:m") var space_needed := 0.7
