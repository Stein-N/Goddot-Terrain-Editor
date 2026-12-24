extends Node3D
## Wirft an der Quelle nach und nach Faesser, Kisten und Baelle ins Wasser. Ein TerrainSchwimmer laesst sie treiben.

@export var alle := 8.0 ## Sekunden bis zum naechsten Stueck.
@export var bleibt := 100.0 ## Danach verschwindet es wieder.
@export var gleich_da: PackedVector3Array = [] ## Hier schwimmt schon zu Beginn etwas.

var _nr := 0


func _ready() -> void:
	for ort in gleich_da:
		wirf(ort)
	var uhr := Timer.new()
	uhr.wait_time = alle
	uhr.timeout.connect(func() -> void: wirf(global_position))
	add_child(uhr)
	uhr.start()


func wirf(ort: Vector3) -> RigidBody3D:
	var koerper := RigidBody3D.new()
	var form := CollisionShape3D.new()
	var bild := MeshInstance3D.new()
	var schwimmer := TerrainSchwimmer.new()
	var material := StandardMaterial3D.new()
	match _nr % 3:
		0: # Fass
			form.shape = CylinderShape3D.new()
			form.shape.radius = 0.32
			form.shape.height = 0.9
			bild.mesh = CylinderMesh.new()
			bild.mesh.top_radius = 0.32
			bild.mesh.bottom_radius = 0.32
			bild.mesh.height = 0.9
			material.albedo_color = Color(0.53, 0.36, 0.24)
			schwimmer.eintauchen = 0.55
		1: # Kiste
			form.shape = BoxShape3D.new()
			form.shape.size = Vector3(0.8, 0.42, 0.8)
			bild.mesh = BoxMesh.new()
			bild.mesh.size = form.shape.size
			material.albedo_color = Color(0.72, 0.55, 0.35)
		2: # Ball
			form.shape = SphereShape3D.new()
			form.shape.radius = 0.3
			bild.mesh = SphereMesh.new()
			bild.mesh.radius = 0.3
			bild.mesh.height = 0.6
			material.albedo_color = Color(0.90, 0.30, 0.25)
			schwimmer.eintauchen = 0.2
	koerper.mass = 15.0
	bild.material_override = material
	for kind: Node in [form, bild, schwimmer]:
		koerper.add_child(kind)
	add_child(koerper)
	koerper.global_position = ort
	koerper.rotation.y = _nr * 1.3
	_nr += 1
	get_tree().create_timer(bleibt, false).timeout.connect(func() -> void:
		if is_instance_valid(koerper):
			koerper.queue_free())
	return koerper
