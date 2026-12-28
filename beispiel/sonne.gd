extends DirectionalLight3D
## Passt die Sonne an das Geraet an.
##
## Auf Handys genuegen zwei Schattenstufen bis 50 m. Jede Stufe zeichnet die ganze Umgebung noch einmal.
##
## Mit OpenGL wird das Licht angeglichen. Darauf weicht Godot auf aelteren Handys von selbst aus. Dort kommt eine Sonne
## mit Schatten erst nach dem Umrechnen fuer den Bildschirm dazu, sonst waere alles viel zu hell.
## Die Werte sind an der Beispielszene so eingestellt, dass sie fast aussieht wie mit Vulkan.

const SCHATTEN_HANDY := 50.0 ## So weit reichen Schatten auf Handys in Metern.
const STAERKE := 0.365
const FARBE := Color(0.98, 0.68, 0.68)
const HIMMEL := 0.8 ## So viel vom Licht des Himmels bleibt.


func _ready() -> void:
	if OS.has_feature("mobile"):
		directional_shadow_mode = SHADOW_PARALLEL_2_SPLITS
		directional_shadow_max_distance = minf(directional_shadow_max_distance, SCHATTEN_HANDY)
	if RenderingServer.get_current_rendering_method() != "gl_compatibility" or not shadow_enabled:
		return
	light_energy *= STAERKE
	light_color *= FARBE
	var umgebung := get_world_3d().environment
	if umgebung:
		umgebung.ambient_light_color = Color.BLACK
		umgebung.ambient_light_sky_contribution = HIMMEL
