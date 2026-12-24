shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
// Wasser, das in TerrainFliesswasser ueber eine Klippe stuerzt: je Zelle an der Kante ein runder Strang.
// Nebeneinander verschmelzen sie zu einem Vorhang mit Tiefe. INSTANCE_CUSTOM: Weite, Fallhoehe, Menge, Dicke.

#include "wasser_gemeinsam.gdshaderinc"

uniform float zelle = 0.5;

varying vec2 bahn;
varying float fall;
varying float ueber;
varying float buckel;

void vertex() {
	float weit = INSTANCE_CUSTOM.x;
	float hoch = INSTANCE_CUSTOM.y;
	float menge = INSTANCE_CUSTOM.z;
	float t = UV.y;
	// Erst flach ueber die Kante, dann eine Wurfbahn.
	float vor = mix(-0.25, weit, t);
	float s = clamp(vor / weit, 0.0, 1.0);
	float ab = hoch * s * s;
	float w = UV.x * TAU;
	vec3 achse = normalize(vec3(0.0, -2.0 * hoch * s / weit, 1.0));
	vec3 aussen = vec3(0.0, -achse.z, achse.y) * -1.0;
	vec4 lippe = MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float quer = dot(lippe.xz, normalize(MODEL_MATRIX[0].xz));
	float breit = zelle * 0.95 * mix(0.6, 1.0, menge);
	bahn = vec2(quer + cos(w) * breit, (sqrt(4.0 + 9.0 * ab) - 2.0) / 4.5 + vor * 0.3);
	float b = textureLod(rauschen, vec2(bahn.x * 0.3, (bahn.y - TIME) * 0.22), 0.0).r;
	buckel = smoothstep(0.28, 0.74, b);
	// Halbe Dicke: an der Kante so viel, wie der Fluss tief ist, im Fallen schneller und duenner.
	float voll = INSTANCE_CUSTOM.w * 0.5 * max(sqrt(2.2 / sqrt(4.84 + 6.0 * ab)), 0.62) * mix(0.4, 1.0, menge);
	float dick = voll * mix(1.0, 0.65 + 0.75 * buckel, smoothstep(0.0, 0.4, s));
	VERTEX = vec3(cos(w) * breit, -ab, vor) + aussen * (sin(w) * dick - voll);
	NORMAL = normalize(vec3(cos(w) * dick, 0.0, 0.0) + aussen * sin(w) * breit);
	fall = s;
	ueber = hoch - ab;
	COLOR.a = menge;
}

void fragment() {
	float muster = straehnen(bahn);
	vec3 farbe = mix(farbe_tief, farbe_flach, 0.25 + 0.65 * buckel) * mix(1.0, 0.76 + 0.40 * buckel, fall);
	float schaum = schaumfetzen(muster * 0.6 + buckel * 0.32, mix(0.35, 0.66, fall));
	schaum = max(schaum, (1.0 - smoothstep(0.0, 0.7, ueber + (muster - 0.5) * 1.8)) * step(0.3, fall));
	vec3 n = normalize(NORMAL);
	float streif = pow(1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0), 3.0);
	farbe = mix(farbe, farbe_flach * 1.15, streif * 0.5);
	ALBEDO = mix(farbe, schaumfarbe(muster + 0.1) * (0.82 + 0.22 * buckel), schaum);
	ALPHA = mix(0.93, 0.98, schaum) * smoothstep(0.0, 0.12, UV.y) * smoothstep(0.02, 0.2, COLOR.a);
	ROUGHNESS = mix(0.18, 0.7, schaum);
	SPECULAR = 0.5;
	NORMAL = normalize(n + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.7);
}
