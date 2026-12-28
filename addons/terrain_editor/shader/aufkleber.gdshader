shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, world_vertex_coords;
// Aufkleber auf dem Boden als duenne Flaechen, fuer den schnellen Boden-Shader. Siehe terrain_aufkleber.gd.

#include "res://addons/terrain_editor/shader/farbraum.gdshaderinc"

uniform sampler2D bild : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normalbild : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec4 farbe : source_color = vec4(1.0);
uniform float rauheit = 1.0;
uniform float sichtweite = 45.0;
// UV2: x um wie viel das grobe Gitter hoeher liegt, y Abstand vom Aufkleber im Vergleich zu seiner Tiefe.
uniform float grob_von = 45.0; // Hier geht der Boden in sein grobes Gitter ueber, siehe terrain.gdshader.
uniform float grob_ab = 70.0;

void vertex() {
	VERTEX.y += UV2.x * smoothstep(grob_von, grob_ab, distance(VERTEX, CAMERA_POSITION_WORLD));
	// Ein kleines Stueck auf dem Sehstrahl zur Kamera, damit nichts im Boden versinkt. Im Bild bleibt alles an seinem Platz.
	VERTEX = mix(VERTEX, CAMERA_POSITION_WORLD, 0.002);
}

void fragment() {
	vec4 b = texture(bild, UV);
	b = vec4(ins_lineare(b.rgb) * ins_lineare(farbe.rgb), b.a * farbe.a);
	ALBEDO = fuers_bild(b.rgb);
	ALPHA = b.a * COLOR.a * step(abs(UV2.y), 1.0) * (1.0 - smoothstep(0.8, 1.0, length(VERTEX) / sichtweite));
	NORMAL_MAP = texture(normalbild, UV).xyz;
	ROUGHNESS = rauheit;
	SPECULAR = 0.25;
}
