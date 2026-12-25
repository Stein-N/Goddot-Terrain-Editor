shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, world_vertex_coords;
// Hohes Gras: wiegt sich im Wind und weicht der Spielfigur aus.

uniform vec3 farbe : source_color = vec3(0.20, 0.50, 0.16);
uniform float wind = 0.09;
uniform vec3 spieler = vec3(0.0, -10000.0, 0.0); // Weltposition
uniform float sichtweite = 80.0; // Bis dahin schrumpft es weich weg.

varying float spitze;
varying float ton;

void vertex() {
	vec3 fuss = MODEL_MATRIX[3].xyz;
	spitze = UV.y;
	ton = fract(sin(dot(fuss.xz, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 welt = VERTEX;
	float biegung = spitze * spitze;
	float welle = sin(TIME * 1.7 + fuss.x * 0.45 + fuss.z * 0.3) + 0.4 * sin(TIME * 4.1 + ton * 6.28);
	welt.xz += vec2(0.9, 0.45) * welle * wind * biegung;
	vec3 weg = welt - spieler;
	float naehe = (1.0 - smoothstep(0.25, 0.95, length(weg.xz))) * step(abs(fuss.y - spieler.y), 1.5);
	welt.xz += normalize(weg.xz + vec2(0.0001)) * naehe * 0.4 * biegung;
	welt.y -= naehe * 0.3 * biegung;
	float weit = distance(fuss, MAIN_CAM_INV_VIEW_MATRIX[3].xyz) / sichtweite;
	welt = mix(fuss, welt, 1.0 - smoothstep(0.65 + 0.15 * ton, 0.85 + 0.15 * ton, weit));
	VERTEX = welt;
	NORMAL = vec3(0.0, 1.0, 0.0); // Wie der Boden beleuchten, sonst wirkt die Flaeche fleckig.
}

void fragment() {
	vec3 f = farbe * mix(0.8, 1.2, ton);
	ALBEDO = mix(f * 0.45, f * vec3(1.35, 1.3, 1.0), spitze);
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL; // Godot dreht die Normale auf Rueckseiten um, hier soll sie oben bleiben.
	}
}
