extends AnimatableBody3D
## Ein Tor im Fluss, das sich abwechselnd schliesst und oeffnet. In der Gruppe "staut" haelt es TerrainFliesswasser auf.

@export var hub := 2.6
@export var zu := 16.0 ## Sekunden, die das Tor geschlossen bleibt.
@export var offen := 9.0

var _zeit := 0.0

@onready var _unten := position.y


func _physics_process(delta: float) -> void:
	_zeit = fmod(_zeit + delta, zu + offen)
	var ziel := _unten if _zeit < zu else _unten + hub
	position.y = move_toward(position.y, ziel, 1.8 * delta)
