extends Node
@export var farbe := 0
@onready var terrain: TerrainWelt = $"../TerrainWelt"

func _an(gebiet: TerrainGebiet) -> void:
	if gebiet.art == TerrainGebiet.Art.STADT and terrain.boden_bei(Vector3.ZERO) == &"Wiese":
		print(gebiet.lautstaerke, gebiet.farbe)
	terrain.connect("wasser_betreten", _an)
	terrain.gras_sichtweite = 20.0
	add_to_group("spieler")
