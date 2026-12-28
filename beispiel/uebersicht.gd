extends Camera3D
## Extra Kamera zum Kontrollieren: schaut von oben auf die Karte, waehrend weiter die Spielkamera entscheidet, was das
## Terrain zeichnet. K schaltet zwischen beiden um, N das Ausblenden aus und an, H zwischen dem vollen und
## dem schnellen Boden-Shader. Die Figur laeuft dabei weiter.

const BLICKWEITE := 160.0 ## So weit wird das Blickfeld eingezeichnet, in Wirklichkeit reicht es weiter.

@export var spielkamera: Camera3D
@export var hoehe := 120.0

var _blickfeld := MeshInstance3D.new()
var _linien := ImmediateMesh.new()


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = true
	_blickfeld.mesh = _linien
	_blickfeld.material_override = material
	_blickfeld.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blickfeld.top_level = true
	_blickfeld.visible = false
	add_child(_blickfeld)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).keycode:
		KEY_K:
			schalte_um()
		KEY_N:
			for karte: TerrainWelt in get_tree().get_nodes_in_group(&"terrain_welt"):
				karte.nur_sichtbares = not karte.nur_sichtbares
		KEY_H:
			var karten := get_tree().get_nodes_in_group(&"terrain_welt")
			var schnell: bool = karten.any(func(karte: TerrainWelt) -> bool: return karte.ist_schnell())
			for karte: TerrainWelt in karten:
				karte.boden_shader = 1 if schnell else 2


func schalte_um() -> void:
	if current:
		spielkamera.make_current()
	else:
		make_current()
	_blickfeld.visible = current


func _process(_delta: float) -> void:
	if not current:
		return
	var ort := spielkamera.global_position
	look_at_from_position(ort + Vector3(0, hoehe, hoehe * 0.4), ort)
	_zeichne_blickfeld()


func _zeichne_blickfeld() -> void:
	var bild := get_viewport().get_visible_rect().size
	var spitze := spielkamera.global_position
	var ecken: Array[Vector3] = []
	for ecke: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)]:
		ecken.append(spielkamera.project_position(bild * ecke, BLICKWEITE))
	_linien.clear_surfaces()
	_linien.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_linien.surface_set_color(Color(1.0, 0.85, 0.2, 0.1))
	for i in 4:
		for p: Vector3 in [spitze, ecken[i], ecken[(i + 1) % 4]]:
			_linien.surface_add_vertex(p)
	_linien.surface_end()
	_linien.surface_begin(Mesh.PRIMITIVE_LINES)
	_linien.surface_set_color(Color(1.0, 0.85, 0.2))
	for i in 4:
		for p: Vector3 in [spitze, ecken[i], ecken[i], ecken[(i + 1) % 4]]:
			_linien.surface_add_vertex(p)
	_linien.surface_end()
