extends Camera3D
## Extra camera for checking: looks at the map from above while the game camera still decides what the
## terrain draws. K switches between the two, N turns culling off and on, H switches between the full and
## the fast ground shader. The character keeps walking meanwhile.

const VIEW_RANGE := 160.0 ## How far the field of view is drawn; in reality it reaches further.

@export var game_camera: Camera3D
@export var height := 120.0

var _field_of_view := MeshInstance3D.new()
var _lines := ImmediateMesh.new()


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = true
	_field_of_view.mesh = _lines
	_field_of_view.material_override = material
	_field_of_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_field_of_view.top_level = true
	_field_of_view.visible = false
	add_child(_field_of_view)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).keycode:
		KEY_K:
			switch_over()
		KEY_N:
			for map: TerrainWorld in get_tree().get_nodes_in_group(&"terrain_world"):
				map.only_visible = not map.only_visible
		KEY_H:
			var maps := get_tree().get_nodes_in_group(&"terrain_world")
			var fast: bool = maps.any(func(map: TerrainWorld) -> bool: return map.is_fast())
			for map: TerrainWorld in maps:
				map.ground_shader = 1 if fast else 2


func switch_over() -> void:
	if current:
		game_camera.make_current()
	else:
		make_current()
	_field_of_view.visible = current


func _process(_delta: float) -> void:
	if not current:
		return
	var pos := game_camera.global_position
	look_at_from_position(pos + Vector3(0, height, height * 0.4), pos)
	_draw_field_of_view()


func _draw_field_of_view() -> void:
	var image := get_viewport().get_visible_rect().size
	var tip := game_camera.global_position
	var corners: Array[Vector3] = []
	for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)]:
		corners.append(game_camera.project_position(image * corner, VIEW_RANGE))
	_lines.clear_surfaces()
	_lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_lines.surface_set_color(Color(1.0, 0.85, 0.2, 0.1))
	for i in 4:
		for p: Vector3 in [tip, corners[i], corners[(i + 1) % 4]]:
			_lines.surface_add_vertex(p)
	_lines.surface_end()
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	_lines.surface_set_color(Color(1.0, 0.85, 0.2))
	for i in 4:
		for p: Vector3 in [tip, corners[i], corners[i], corners[(i + 1) % 4]]:
			_lines.surface_add_vertex(p)
	_lines.surface_end()
