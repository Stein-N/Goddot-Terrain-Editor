shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
// Zeigt im Editor vorab, was ein Stempel aus dem Boden macht. Das Gitter liegt genau auf den Hoehenpunkten der Karte.

uniform sampler2D hoehenkarte : filter_nearest, repeat_disable;
uniform sampler2D form : filter_linear, repeat_disable;
uniform int punkte = 257;
uniform float zelle = 0.5;
uniform vec2 ort; // Mitte des Pinsels, gemessen von der Kartenecke.
uniform float radius = 3.0;
uniform float drehung = 0.0;
uniform float hub = 0.0; // 0 oder weniger faerbt nur den Boden ein.
uniform float grenze = 1e9;
uniform vec3 farbe : source_color = vec3(1.0);

varying float wert;

void vertex() {
	ivec2 p = clamp(ivec2(round((ort + VERTEX.xz) / zelle)), ivec2(0), ivec2(punkte - 1));
	vec2 ab = (vec2(p) * zelle - ort) / radius;
	ab = vec2(ab.x * cos(drehung) - ab.y * sin(drehung), ab.x * sin(drehung) + ab.y * cos(drehung));
	float kante = float(textureSize(form, 0).x);
	bool innen = max(abs(ab.x), abs(ab.y)) <= 1.0;
	wert = innen ? textureLod(form, ((ab + 1.0) * 0.5 * (kante - 1.0) + 0.5) / kante, 0.0).r : 0.0;
	float hoehe = texelFetch(hoehenkarte, p, 0).r;
	if (hub > 0.0) {
		hoehe = max(hoehe, min(hoehe + hub * wert, grenze));
	}
	VERTEX = vec3(float(p.x) * zelle, hoehe + 0.04, float(p.y) * zelle) - vec3(1.0, 0.0, 1.0) * float(punkte - 1) * zelle * 0.5;
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	float licht = 0.45 + 0.55 * abs(dot(n, normalize((VIEW_MATRIX * vec4(0.5, 0.8, 0.3, 0.0)).xyz)));
	ALBEDO = farbe * (hub > 0.0 ? licht : 1.0);
	ALPHA = hub > 0.0 ? smoothstep(0.0, 0.06, wert) * 0.72 : wert * 0.6;
}
