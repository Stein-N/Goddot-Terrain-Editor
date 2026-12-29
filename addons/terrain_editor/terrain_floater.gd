@tool
@icon("icons/river.svg")
class_name TerrainFloater
extends Node3D
## Makes a RigidBody3D float and drift with the current: simply attach it as a child.
## It bobs, follows the river, plunges down waterfalls and makes waves.

## How much of it sits in the water: 0.2 floats on top like a ball, 0.8 is almost sunk like a wet log.
@export_range(0.05, 1.0, 0.05) var immersion := 0.45
## How strongly the water slows it down and carries it along.
@export_range(0.2, 8.0, 0.1) var drag_force := 2.0
## Gentle bobbing on calm water, in meters.
@export_range(0.0, 0.3, 0.01) var sway := 0.04
@export var waves := true

var in_water := false ## For querying in the game.

var _box := AABB()
var _clock_time := 0.0 ## Seconds of game time. The computer's clock would keep running during pause and slow motion.


func _ready() -> void:
	set_physics_process(not Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		_take_measure()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED:
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	return [] if get_parent() is RigidBody3D else ["Belongs directly under a RigidBody3D that should float."]


## Size from the body's collision shapes. Call again after rebuilding it in the game.
func _take_measure() -> void:
	_box = AABB()
	var body := get_parent() as RigidBody3D
	if body == null:
		return
	for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
		if shape.shape:
			var b := shape.transform * shape.shape.get_debug_mesh().get_aabb()
			_box = b if _box.size == Vector3.ZERO else _box.merge(b)
	if _box.size == Vector3.ZERO:
		_box = AABB(Vector3.ONE * -0.25, Vector3.ONE * 0.5)


func _physics_process(delta: float) -> void:
	_clock_time += delta
	var body := get_parent() as RigidBody3D
	if body == null or body.freeze:
		return
	var pos := body.global_position
	var map := TerrainWorld.map_at(self, pos)
	in_water = false
	if map == null or not map.is_water(pos):
		body.can_sleep = true
		return
	var mirror := map.water_height_at(pos)
	if pos.y - _box.size.length() * 0.5 > mirror:
		return
	var current := map.current_at(pos)
	var weight := body.mass * 9.8 * body.gravity_scale
	var pose := body.global_transform
	var height := maxf(minf(_box.size.x, minf(_box.size.y, _box.size.z)) * 0.5, 0.05)
	var centroid := pose * body.center_of_mass
	# Eight corners submerge individually, so the body rights itself on its own.
	for i in 8:
		var corner := pose * _box.get_center().lerp(_box.get_endpoint(i), 0.7)
		var wave := sway * sin(_clock_time * 1.7 + corner.x * 0.9 + corner.z * 0.7)
		var share := clampf((mirror + wave - corner.y) / height + 0.5, 0.0, 1.0)
		if share <= 0.0:
			continue
		in_water = true
		var arm := corner - centroid
		var tempo := body.linear_velocity + body.angular_velocity.cross(arm)
		var brake := (current - tempo) * drag_force * body.mass
		brake.y *= 1.5
		body.apply_force((Vector3.UP * weight / immersion + brake) * share / 8.0, corner - pose.origin)
	if in_water:
		body.can_sleep = false
		if body.sleeping:
			body.sleeping = false
		if waves:
			map.make_trace(body, pos.y - height)
