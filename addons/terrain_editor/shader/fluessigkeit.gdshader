shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_front, shadows_disabled;
// Oberflaeche von TerrainFluessigkeit: Ein Strahl wandert durch den Kasten, bis er auf genug Wasser trifft.

#include "wasser_gemeinsam.gdshaderinc"

uniform sampler3D fuellung : filter_linear, repeat_disable;
uniform sampler2D tiefenbild : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 kasten = vec3(8.0); // Groesse in Metern, Ursprung ist die untere Ecke.
uniform float zelle = 0.15;
uniform float schwelle = 0.22;

varying vec3 lokal;

void vertex() {
	lokal = VERTEX;
}

float dichte(vec3 p) {
	return textureLod(fuellung, p / kasten, 0.0).r;
}

void fragment() {
	mat4 nach_lokal = inverse(MODEL_MATRIX);
	vec3 auge = (nach_lokal * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 blick = normalize(lokal - auge);
	// Eintritt in den Kasten und Austritt an dieser Rueckseite oder am Gelaende davor.
	vec3 a = (vec3(0.0) - auge) / blick;
	vec3 b = (kasten - auge) / blick;
	vec3 vorn = min(a, b);
	float t = max(max(vorn.x, max(vorn.y, vorn.z)), 0.05);
	float ende = distance(lokal, auge);
	vec4 wand = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(tiefenbild, SCREEN_UV).r, 1.0);
	ende = min(ende, length(wand.xyz / wand.w));

	float schritt = zelle * 0.6;
	bool treffer = false;
	for (int i = 0; i < 160 && t < ende; i++) {
		float d = dichte(auge + blick * t);
		if (d > schwelle) {
			treffer = true;
			break;
		}
		t += d > 0.001 ? schritt : schritt * 1.8;
	}
	if (!treffer) {
		discard;
	}
	float vor = t - schritt * 1.8;
	for (int i = 0; i < 6; i++) {
		float m = (vor + t) * 0.5;
		if (dichte(auge + blick * m) > schwelle) t = m; else vor = m;
	}
	vec3 p = auge + blick * t;
	float e = zelle * 0.9;
	vec3 n = normalize(vec3(
			dichte(p - vec3(e, 0.0, 0.0)) - dichte(p + vec3(e, 0.0, 0.0)),
			dichte(p - vec3(0.0, e, 0.0)) - dichte(p + vec3(0.0, e, 0.0)),
			dichte(p - vec3(0.0, 0.0, e)) - dichte(p + vec3(0.0, 0.0, e))) + vec3(0.0, 0.0001, 0.0));
	// Wie viel Wasser liegt dahinter? Duennes ist heller und durchsichtiger.
	float dick = 0.0;
	for (int i = 1; i <= 6; i++) {
		dick += min(dichte(p + blick * zelle * float(i)), 1.0) * zelle;
	}
	vec4 hier = textureLod(fuellung, (p - n * zelle) / kasten, 0.0);
	vec3 farbe = wasserfarbe(dick * 1.7);
	float muster = texture(rauschen, vec2(p.x + p.z, p.y * 0.35 + TIME * 1.6) * 0.35).r;
	// Schnelles und aufgerissenes Wasser schaeumt.
	float menge = smoothstep(3.0, 9.0, hier.g) * 0.6 + (1.0 - smoothstep(0.25, 0.8, hier.r)) * smoothstep(1.0, 4.0, hier.g) * 0.5;
	float schaum = schaumfetzen(muster, clamp(menge, 0.0, 0.95));

	vec4 ort = PROJECTION_MATRIX * VIEW_MATRIX * MODEL_MATRIX * vec4(p, 1.0);
	DEPTH = ort.z / ort.w;
	ALBEDO = mix(farbe, schaumfarbe(muster + 0.1), schaum);
	ALPHA = mix(mix(0.72, 0.96, smoothstep(0.0, 0.4, dick)), 0.98, schaum);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz + (VIEW_MATRIX * vec4(0.0, 0.5, 0.0, 0.0)).xyz);
	ROUGHNESS = mix(0.15, 0.7, schaum);
	SPECULAR = 0.5;
}
