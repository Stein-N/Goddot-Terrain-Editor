extends CharacterBody3D
## Simple example monster: roams its territory, swims or walks and reports contact.

signal touches(monster: Node3D)

@export var label := "Knubbel"
@export var floats := false
@export var tempo := 1.2
@export var territory := 6.0

var _center := Vector3.ZERO
var _target := Vector3.ZERO
var _pause := 0.0
var _clock_time := randf() * 10.0

@onready var _model: Node3D = $Model


func _ready() -> void:
	_center = global_position # The spawner already sets the position before _ready().
	_target = _center
	$Proximity.body_entered.connect(func(k: Node3D) -> void:
		if k.is_in_group(&"player"):
			touches.emit(self))


func _physics_process(delta: float) -> void:
	_clock_time += delta
	_pause -= delta
	var way := _target - global_position
	way.y = 0.0
	if way.length() < 0.3 or is_on_wall():
		if _pause <= 0.0:
			_target = _center + Vector3(randf_range(-territory, territory), 0, randf_range(-territory, territory))
			_pause = randf_range(2.0, 6.0)
		way = Vector3.ZERO
	var target_value := way.normalized() * tempo
	velocity.x = move_toward(velocity.x, target_value.x, 4.0 * delta)
	velocity.z = move_toward(velocity.z, target_value.z, 4.0 * delta)
	velocity.y = 0.0 if floats else velocity.y - 18.0 * delta
	move_and_slide()
	if way:
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(-way.x, -way.z), 6.0 * delta)
	# Hopping on land, gentle bobbing in the water.
	var running := Vector2(velocity.x, velocity.z).length() / tempo
	_model.position.y = sin(_clock_time * 1.6) * 0.04 if floats else absf(sin(_clock_time * 8.0)) * 0.12 * running
