@tool
@icon("icons/connector.svg")
class_name TerrainConnector
extends Node3D
## Connection point for roads, walls and other lines of the terrain. Add it as a child of a house or gate, the arrow shows
## where the line leads away. In the editor the line snaps in here and follows when the object is moved. In the game it does nothing.

enum Kind { ROAD = 1, WALL = 2, HEDGE = 4, JETTY = 8, BRIDGE = 16, OTHER_ROWS = 32 }

## What may dock here.
@export_flags("Road:1", "Wall and fence:2", "Hedge:4", "Jetty:8", "Bridge:16", "Other rows:32") var connects := Kind.ROAD | Kind.WALL: set = _set_connects
## How close the end of a line has to get to snap in.
@export_range(0.5, 10.0, 0.5, "suffix:m") var reach := 2.0

const COLOR := Color(1.0, 0.85, 0.3)
const COLOR_ACTIVE := Color(0.45, 1.0, 0.45)

const GROUP := &"_terrain_connector"

## Receives every connector that has moved, along with its previous transform. The plugin registers itself here.
static var observer: Callable
static var in_editor := Engine.is_editor_hint() ## Also on the tablet.

var _arrow: MeshInstance3D
var _most_recent: Transform3D


func _enter_tree() -> void:
	if not in_editor:
		return
	add_to_group(GROUP)
	_most_recent = global_transform
	set_notify_transform(true)
	if _arrow == null:
		_arrow = MeshInstance3D.new()
		_arrow.mesh = _build_arrow()
		_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = true
		m.albedo_color = COLOR
		_arrow.material_override = m
		add_child(_arrow, false, INTERNAL_MODE_BACK)


func _notification(what: int) -> void:
	# The notification also arrives when the scene is merely opened.
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_inside_tree() and not global_transform.is_equal_approx(_most_recent):
		var before := _most_recent
		_most_recent = global_transform
		if observer.is_valid():
			observer.call(self, before)


## Colors the arrow while a line snaps in here.
func lamp(on: bool) -> void:
	if _arrow:
		(_arrow.material_override as StandardMaterial3D).albedo_color = COLOR_ACTIVE if on else COLOR


## Which kind a line or a type is here. "type" null stands for a road.
static func kind_of(type: TerrainObjectType) -> Kind:
	if type == null:
		return Kind.ROAD
	match type.group():
		TerrainObjectType.Category.WALL: return Kind.WALL
		TerrainObjectType.Category.BUSH: return Kind.HEDGE
		TerrainObjectType.Category.JETTY: return Kind.JETTY
		TerrainObjectType.Category.BRIDGE: return Kind.BRIDGE
	return Kind.OTHER_ROWS


## Position on a map: { pos, direction, height }. "direction" is null if the arrow is vertical.
func pose_on(terrain: Node3D) -> Dictionary:
	return pose_of(global_transform, terrain)


static func pose_of(pose: Transform3D, terrain: Node3D) -> Dictionary:
	var about := terrain.global_transform.affine_inverse() * pose
	var front_side := Vector2(-about.basis.z.x, -about.basis.z.z)
	return { pos = Vector2(about.origin.x, about.origin.z), direction = front_side.normalized() if front_side.length() > 0.2 * about.basis.z.length() else Vector2.ZERO, height = about.origin.y }


func _set_connects(w: int) -> void:
	connects = w
	update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	return ["Nothing is checked under “Connects”, so nothing docks here."] if connects == 0 else PackedStringArray()


## Flat arrow on the ground, 1.2 m long.
static func _build_arrow() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector2 in [Vector2(-0.12, 0.0), Vector2(0.12, 0.0), Vector2(0.12, -0.7), Vector2(-0.12, 0.0), Vector2(0.12, -0.7), Vector2(-0.12, -0.7), Vector2(-0.35, -0.7), Vector2(0.35, -0.7), Vector2(0.0, -1.2)]:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p.x, 0.05, p.y))
	for i in 12: # Round base exactly at the spot where the line starts.
		for w: float in [-1.0, i * TAU / 12.0, (i + 1) * TAU / 12.0]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(w) * 0.22, 0.05, sin(w) * 0.22) if w >= 0.0 else Vector3(0, 0.05, 0))
	return st.commit()
