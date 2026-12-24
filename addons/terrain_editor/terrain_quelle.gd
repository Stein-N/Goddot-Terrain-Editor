@tool
@icon("icons/see.svg")
class_name TerrainQuelle
extends Node3D
## Quelle oder Abfluss fuer TerrainFliesswasser und TerrainFluessigkeit. Als Kind anhaengen und hinschieben.

## Kubikmeter je Sekunde. Ein Bach hat etwa 0,5, ein kleiner Fluss 3. Negativ ist es ein Abfluss.
@export_range(-20.0, 20.0, 0.1, "suffix:m³/s") var menge := 1.0
@export_range(0.3, 8.0, 0.1, "suffix:m") var radius := 1.0
@export var an := true
## Nur fuer TerrainFluessigkeit: So schnell schiesst das Wasser nach vorn (Minus-Z des Nodes) heraus.
@export_range(0.0, 12.0, 0.1, "suffix:m/s") var druck := 0.0
