shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, world_vertex_coords;
// Dichter Bewuchs: wiegt sich ab dem Fuss aufwaerts im Wind und weicht der Spielfigur aus.

#include "res://addons/terrain_editor/shader/farbraum.gdshaderinc"

uniform sampler2D textur : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 farbe : source_color = vec4(1.0);
uniform bool mit_punktfarben = false;
uniform bool punktfarben_srgb = false;
uniform float ausschnitt = 0.0; // Alpha-Grenze, 0 fuer deckende Modelle.
uniform float hoehe = 0.5;
uniform float wind = 0.4;
uniform float variation = 0.15;
uniform bool weicht_aus = true;
uniform vec3 spieler = vec3(0.0, -10000.0, 0.0);
uniform float sichtweite = 50.0; // Bis dahin schrumpft es weich weg.

varying float ton;

void vertex() {
	vec3 fuss = MODEL_MATRIX[3].xyz;
	float gross = length(MODEL_MATRIX[1].xyz) * hoehe;
	float spitze = clamp((VERTEX.y - fuss.y) / max(gross, 0.01), 0.0, 1.0);
	ton = fract(sin(dot(fuss.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float biegung = spitze * spitze;
	float welle = sin(TIME * 1.7 + fuss.x * 0.45 + fuss.z * 0.3) + 0.4 * sin(TIME * 4.1 + ton * 6.28);
	VERTEX.xz += vec2(0.9, 0.45) * welle * wind * 0.25 * gross * biegung;
	if (weicht_aus) {
		vec2 weg = fuss.xz - spieler.xz;
		float naehe = (1.0 - smoothstep(0.2, 0.8, length(weg))) * step(abs(fuss.y - spieler.y), 1.2);
		VERTEX.xz += normalize(weg + vec2(0.0001)) * naehe * gross * 0.7 * biegung;
		VERTEX.y -= naehe * gross * 0.5 * biegung;
	}
	float weit = distance(fuss, MAIN_CAM_INV_VIEW_MATRIX[3].xyz) / sichtweite;
	VERTEX = mix(fuss, VERTEX, 1.0 - smoothstep(0.65 + 0.15 * ton, 0.85 + 0.15 * ton, weit));
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.8)); // Wie der Boden beleuchten, sonst wirkt es fleckig.
}

void fragment() {
	vec4 t = texture(textur, UV) * farbe;
	if (mit_punktfarben) {
		vec3 c = COLOR.rgb;
		t.rgb *= punktfarben_srgb && !OUTPUT_IS_SRGB ? mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))) : c;
	}
	if (t.a < ausschnitt) {
		discard;
	}
	ALBEDO = fuers_bild(ins_lineare(t.rgb) * (1.0 + (ton - 0.5) * 2.0 * variation));
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
