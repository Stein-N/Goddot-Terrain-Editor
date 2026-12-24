shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled;
// Oberflaeche von TerrainFliesswasser. "zustand" kommt von fliesswasser.glsl: Spiegel, Tiefe, Stroemung.

#include "wasser_gemeinsam.gdshaderinc"

uniform sampler2D zustand : filter_nearest, repeat_disable;
uniform float zelle = 0.5;
// Hier schlagen Wasserfaelle auf: Ort x, z, Hoehe und Wucht.
uniform vec4 fuss[40];
uniform int fuesse = 0;

varying vec2 ort;
varying float hoch;
varying float tiefe;
varying float steil;
varying float ufer; // Ungefaehre Meter bis zum Ufer.
varying float rand; // Am Rand des Bereichs geht es weich ins gemalte Wasser ueber.
varying vec2 fluss;

void vertex() {
	ivec2 p = ivec2(UV);
	ivec2 letzte = textureSize(zustand, 0) - 1;
	vec4 z = texelFetch(zustand, p, 0);
	vec2 r = texelFetch(zustand, min(p + ivec2(1, 0), letzte), 0).rg;
	vec2 l = texelFetch(zustand, max(p - ivec2(1, 0), ivec2(0)), 0).rg;
	vec2 u = texelFetch(zustand, min(p + ivec2(0, 1), letzte), 0).rg;
	vec2 o = texelFetch(zustand, max(p - ivec2(0, 1), ivec2(0)), 0).rg;
	VERTEX.y = z.r;
	NORMAL = normalize(vec3(l.x - r.x, 2.0 * zelle, o.x - u.x));
	ufer = z.g / max(length(vec2(l.y - r.y, o.y - u.y)) / (2.0 * zelle), 0.02);
	ivec2 innen = min(p, letzte - p);
	rand = clamp(float(min(innen.x, innen.y)) * 0.5, 0.0, 1.0);
	steil = 1.0 - NORMAL.y;
	hoch = z.r;
	tiefe = z.g;
	fluss = z.ba;
	ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// Steile Stuecke uebernehmen die Straenge, siehe wasserstrang.gdshader.
	if (tiefe < 0.002 || steil > 0.5) {
		discard;
	}
	float tempo = length(fluss);
	vec2 zug = fluss * 0.09;
	float w = bewegt(ort, zug);
	float wx = bewegt(ort + vec2(0.35, 0.0), zug);
	float wz = bewegt(ort + vec2(0.0, 0.35), zug);
	float tief = smoothstep(0.0, 1.4, tiefe);
	vec3 farbe = wasserfarbe(tiefe) * (1.0 + w * 0.22);
	// Schaum am Ufer, in schnellem und in stuerzendem Wasser.
	float saum = 0.26 + 0.08 * sin(TIME * 1.1 + ort.x * 0.4 + ort.y * 0.5) + w * 0.2;
	float schaum = (1.0 - smoothstep(saum - 0.10, saum + 0.10, ufer)) * 0.8;
	schaum = max(schaum, smoothstep(0.36, 0.44, w) * 0.22);
	schaum = max(schaum, schaumfetzen(w * 0.5 + 0.5, smoothstep(2.0, 6.0, tempo) * 0.6 + smoothstep(0.15, 0.6, steil) * 0.8));
	float wucht = 0.0;
	vec2 weg = vec2(0.0);
	for (int i = 0; i < fuesse; i++) {
		vec2 ab = ort - fuss[i].xy;
		float s = fuss[i].w * exp(-dot(ab, ab) * 0.42) * step(abs(hoch - fuss[i].z), 1.2);
		weg += ab * s;
		wucht = max(wucht, s);
	}
	if (wucht > 0.02) {
		// Der Schaum laeuft vom Aufprall weg.
		float muster = bewegt(ort * 1.6, normalize(weg + vec2(0.001)) * 0.16) * 0.5 + 0.5;
		schaum = max(schaum, schaumfetzen(muster, min(wucht * 1.05, 0.95)));
	}
	vec3 ringe_hier = ring_kreis.w > 0.0 ? ringwellen(ort, hoch) : vec3(0.0);
	farbe *= 1.0 + clamp(ringe_hier.z, -0.6, 0.8) * 0.45;
	schaum = max(schaum, smoothstep(0.22, 0.62, ringe_hier.z + w * 0.26) * 0.8);

	ALBEDO = mix(farbe, schaumfarbe(0.6), clamp(schaum, 0.0, 1.0));
	ALPHA = mix(max(mix(0.42, 0.93, smoothstep(0.0, 1.0, tiefe)), smoothstep(1.0, 4.0, tiefe)), 0.95, schaum) * smoothstep(0.004, 0.06, tiefe) * rand;
	vec3 n = vec3((w - wx) * 0.6 - ringe_hier.x * 0.22, 0.0, (w - wz) * 0.6 - ringe_hier.y * 0.22);
	NORMAL = normalize((FRONT_FACING ? NORMAL : -NORMAL) + (VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(0.12, 0.8, schaum);
	SPECULAR = 0.5;
}
