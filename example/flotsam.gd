extends Node3D
## Gradually throws barrels, crates and balls into the water at the source. A TerrainFloater makes them drift.

@export var all := 8.0 ## Seconds until the next item.
@export var remains := 100.0 ## After that it disappears again.
@export var same_present: PackedVector3Array = [] ## Something already floats here at the start.

var _index := 0


func _ready() -> void:
	for pos in same_present:
		throw(pos)
	var clock := Timer.new()
	clock.wait_time = all
	clock.timeout.connect(func() -> void: throw(global_position))
	add_child(clock)
	clock.start()


func throw(pos: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	var image := MeshInstance3D.new()
	var floater := TerrainFloater.new()
	var material := StandardMaterial3D.new()
	match _index % 3:
		0: # Barrel
			shape.shape = CylinderShape3D.new()
			shape.shape.radius = 0.32
			shape.shape.height = 0.9
			image.mesh = CylinderMesh.new()
			image.mesh.top_radius = 0.32
			image.mesh.bottom_radius = 0.32
			image.mesh.height = 0.9
			material.albedo_color = Color(0.53, 0.36, 0.24)
			floater.immersion = 0.55
		1: # Crate
			shape.shape = BoxShape3D.new()
			shape.shape.size = Vector3(0.8, 0.42, 0.8)
			image.mesh = BoxMesh.new()
			image.mesh.size = shape.shape.size
			material.albedo_color = Color(0.72, 0.55, 0.35)
		2: # Ball
			shape.shape = SphereShape3D.new()
			shape.shape.radius = 0.3
			image.mesh = SphereMesh.new()
			image.mesh.radius = 0.3
			image.mesh.height = 0.6
			material.albedo_color = Color(0.90, 0.30, 0.25)
			floater.immersion = 0.2
	body.mass = 15.0
	image.material_override = material
	for child: Node in [shape, image, floater]:
		body.add_child(child)
	add_child(body)
	body.global_position = pos
	body.rotation.y = _index * 1.3
	_index += 1
	get_tree().create_timer(remains, false).timeout.connect(func() -> void:
		if is_instance_valid(body):
			body.queue_free())
	return body
