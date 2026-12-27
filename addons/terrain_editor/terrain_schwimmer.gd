@tool
@icon("icons/fluss.svg")
class_name TerrainSchwimmer
extends Node3D
## Laesst ein RigidBody3D schwimmen und mit der Stroemung treiben: einfach als Kind anhaengen.
## Es schaukelt, folgt dem Fluss, stuerzt Wasserfaelle hinab und macht Wellen.

## Wie viel im Wasser liegt: 0,2 schwimmt obenauf wie ein Ball, 0,8 fast versunken wie ein nasser Stamm.
@export_range(0.05, 1.0, 0.05) var eintauchen := 0.45
## Wie stark das Wasser bremst und mitnimmt.
@export_range(0.2, 8.0, 0.1) var widerstand := 2.0
## Sanftes Schaukeln auf ruhigem Wasser, in Metern.
@export_range(0.0, 0.3, 0.01) var schaukeln := 0.04
@export var wellen := true

var im_wasser := false ## Zum Abfragen im Spiel.

var _box := AABB()
var _zeit := 0.0 ## Sekunden Spielzeit. Die Uhr des Rechners liefe in Pause und Zeitlupe weiter.


func _ready() -> void:
	set_physics_process(not Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		_messe()


func _notification(was: int) -> void:
	if was == NOTIFICATION_PARENTED:
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	return [] if get_parent() is RigidBody3D else ["Gehört direkt unter ein RigidBody3D, das schwimmen soll."]


## Groesse aus den Kollisionsformen des Koerpers. Nach einem Umbau im Spiel erneut aufrufen.
func _messe() -> void:
	_box = AABB()
	var koerper := get_parent() as RigidBody3D
	if koerper == null:
		return
	for form: CollisionShape3D in koerper.find_children("*", "CollisionShape3D", true, false):
		if form.shape:
			var b := form.transform * form.shape.get_debug_mesh().get_aabb()
			_box = b if _box.size == Vector3.ZERO else _box.merge(b)
	if _box.size == Vector3.ZERO:
		_box = AABB(Vector3.ONE * -0.25, Vector3.ONE * 0.5)


func _physics_process(delta: float) -> void:
	_zeit += delta
	var koerper := get_parent() as RigidBody3D
	if koerper == null or koerper.freeze:
		return
	var ort := koerper.global_position
	var karte := TerrainWelt.karte_bei(self, ort)
	im_wasser = false
	if karte == null or not karte.ist_wasser(ort):
		koerper.can_sleep = true
		return
	var spiegel := karte.wasserhoehe_bei(ort)
	if ort.y - _box.size.length() * 0.5 > spiegel:
		return
	var stroemung := karte.stroemung_bei(ort)
	var gewicht := koerper.mass * 9.8 * koerper.gravity_scale
	var lage := koerper.global_transform
	var hoehe := maxf(minf(_box.size.x, minf(_box.size.y, _box.size.z)) * 0.5, 0.05)
	var schwerpunkt := lage * koerper.center_of_mass
	# Acht Ecken tauchen einzeln ein, dadurch richtet sich der Koerper von selbst auf.
	for i in 8:
		var ecke := lage * _box.get_center().lerp(_box.get_endpoint(i), 0.7)
		var welle := schaukeln * sin(_zeit * 1.7 + ecke.x * 0.9 + ecke.z * 0.7)
		var anteil := clampf((spiegel + welle - ecke.y) / hoehe + 0.5, 0.0, 1.0)
		if anteil <= 0.0:
			continue
		im_wasser = true
		var arm := ecke - schwerpunkt
		var tempo := koerper.linear_velocity + koerper.angular_velocity.cross(arm)
		var bremse := (stroemung - tempo) * widerstand * koerper.mass
		bremse.y *= 1.5
		koerper.apply_force((Vector3.UP * gewicht / eintauchen + bremse) * anteil / 8.0, ecke - lage.origin)
	if im_wasser:
		koerper.can_sleep = false
		if koerper.sleeping:
			koerper.sleeping = false
		if wellen:
			karte.mache_spur(koerper, ort.y - hoehe)
