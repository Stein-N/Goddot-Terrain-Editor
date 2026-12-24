shader_type spatial;
// Schreibt Tiefe, damit ein Wasserfall hinter oder unter der Flaeche nicht durchscheint.
render_mode blend_mix, depth_draw_always, cull_back;
// Wasser: flach hell, tief dunkel, Schaum am Ufer. Die Tiefe steckt in UV.x, das Gefaelle in UV2.
// CUSTOM0: xy Bahn und z Naehe (0 bis 1) zum Wasserfall flussabwaerts, w Schaum vor der Kante.
// CUSTOM1: xy Bahn und z Naehe zum Wasserfall, der hier hineinstuerzt.

#include "wasser_gemeinsam.gdshaderinc"

varying vec2 ort;
varying vec4 davor;
varying vec4 danach;

void vertex() {
	ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	davor = CUSTOM0;
	danach = CUSTOM1;
}

// Laesst die Stroemung immer nur kurz am Muster ziehen und blendet dann ueber, sonst zerreisst es mit der Zeit.
float bewegt(vec2 p, vec2 stroemung) {
	if (stroemung == vec2(0.0)) {
		return wellen(p, vec2(0.0));
	}
	float a = fract(TIME * 0.2);
	float b = fract(TIME * 0.2 + 0.5);
	return mix(wellen(p, stroemung * (a - 0.5) * 5.0), wellen(p + 7.3, stroemung * (b - 0.5) * 5.0), abs(a * 2.0 - 1.0));
}

void fragment() {
	float tiefe = UV.x;
	float gefaelle = length(UV2);
	vec2 stroemung = gefaelle > 0.004 ? UV2 / gefaelle * clamp(gefaelle * 0.8, 0.04, 0.35) : vec2(0.0);
	float w = bewegt(ort, stroemung);
	float wx = bewegt(ort + vec2(0.35, 0.0), stroemung);
	float wz = bewegt(ort + vec2(0.0, 0.35), stroemung);
	float tief = smoothstep(0.0, 1.4, tiefe);

	// Vor der Kante zieht es die Wellen in Fliessrichtung, im Becken laufen sie vom Aufprall weg.
	float zug = clamp(davor.z, 0.0, 1.0);
	float nah = clamp(danach.z, 0.0, 1.0);
	float schlieren = straehnen(davor.xy);
	float wallen = straehnen(danach.xy);
	float muster = mix(w, (schlieren - 0.5) * 1.8, zug);
	muster = mix(muster, (wallen - 0.5) * 1.6, nah * 0.8);

	vec3 farbe = wasserfarbe(tiefe);
	farbe = mix(farbe, farbe_flach, nah * 0.45);
	farbe *= 1.0 + muster * 0.22;
	float glanz = smoothstep(0.36, 0.44, w) * 0.22 * (1.0 - zug) * (1.0 - nah);

	// Schaumsaum, der langsam ans Ufer schwappt, und Gischt an steilen Stellen.
	float saum = 0.13 + 0.05 * sin(TIME * 1.1 + ort.x * 0.4 + ort.y * 0.5) + w * 0.12;
	float schaum = 1.0 - smoothstep(saum - 0.03, saum + 0.03, tiefe);
	schaum = max(schaum, smoothstep(0.35, 0.9, gefaelle + w * 0.5) * 0.85);
	schaum = clamp(schaum + glanz, 0.0, 1.0);
	schaum = max(schaum, schaumfetzen(schlieren, davor.w) * 0.8);
	schaum = max(schaum, schaumfetzen(wallen * 0.7 + (w * 0.5 + 0.5) * 0.3, pow(nah, 2.4) * 0.9));

	ALBEDO = mix(farbe, mix(schaumfarbe(0.6), schaumfarbe(wallen), nah), schaum);
	ALPHA = mix(max(mix(0.55, 0.93, tief), smoothstep(1.0, 4.0, tiefe)), 0.97, max(schaum, max(zug, nah) * tief)) * smoothstep(-0.02, 0.03, tiefe);
	vec3 n = normalize(vec3((w - wx) * 0.6, 1.0, (w - wz) * 0.6));
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), max(zug, nah) * 0.7));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n, 0.0)).xyz, 1.0 - smoothstep(0.1, 0.5, gefaelle)));
	ROUGHNESS = mix(0.12, 0.8, max(schaum, max(zug, nah) * 0.5));
	SPECULAR = 0.5;
}
