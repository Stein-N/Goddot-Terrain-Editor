extends CharacterBody3D
## Einfaches Beispielmonster: streift in seinem Revier umher, schwimmt oder laeuft und meldet Beruehrungen.

signal beruehrt(monster: Node3D)

@export var bezeichnung := "Knubbel"
@export var schwimmt := false
@export var tempo := 1.2
@export var revier := 6.0

var _mitte := Vector3.ZERO
var _ziel := Vector3.ZERO
var _pause := 0.0
var _zeit := randf() * 10.0

@onready var _modell: Node3D = $Modell


func _ready() -> void:
	_mitte = global_position # Der Spawner setzt den Ort schon vor _ready().
	_ziel = _mitte
	$Naehe.body_entered.connect(func(k: Node3D) -> void:
		if k.is_in_group(&"spieler"):
			beruehrt.emit(self))


func _physics_process(delta: float) -> void:
	_zeit += delta
	_pause -= delta
	var weg := _ziel - global_position
	weg.y = 0.0
	if weg.length() < 0.3 or is_on_wall():
		if _pause <= 0.0:
			_ziel = _mitte + Vector3(randf_range(-revier, revier), 0, randf_range(-revier, revier))
			_pause = randf_range(2.0, 6.0)
		weg = Vector3.ZERO
	var soll := weg.normalized() * tempo
	velocity.x = move_toward(velocity.x, soll.x, 4.0 * delta)
	velocity.z = move_toward(velocity.z, soll.z, 4.0 * delta)
	velocity.y = 0.0 if schwimmt else velocity.y - 18.0 * delta
	move_and_slide()
	if weg:
		_modell.rotation.y = lerp_angle(_modell.rotation.y, atan2(-weg.x, -weg.z), 6.0 * delta)
	# Huepfen an Land, sanftes Schaukeln im Wasser.
	var laeuft := Vector2(velocity.x, velocity.z).length() / tempo
	_modell.position.y = sin(_zeit * 1.6) * 0.04 if schwimmt else absf(sin(_zeit * 8.0)) * 0.12 * laeuft
