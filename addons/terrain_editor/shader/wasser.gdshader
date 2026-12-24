shader_type spatial;
// Schreibt Tiefe, damit ein Wasserfall hinter oder unter der Flaeche nicht durchscheint.
render_mode blend_mix, depth_draw_always, cull_back;
// Wasser: flach hell, tief dunkel, Schaum am Ufer. Die Tiefe steckt in UV.x, das Gefaelle in UV2.
// CUSTOM0: xy Bahn und z Naehe (0 bis 1) zum Wasserfall flussabwaerts, w Schaum vor der Kante.
// CUSTOM1: xy Bahn und z Naehe zum Wasserfall, der hier hineinstuerzt. CUSTOM2: Stroemung in m/s.

#include "wasser_gemeinsam.gdshaderinc"

varying vec2 ort;
varying vec4 davor;
varying vec4 danach;
varying vec2 fluss;
varying float spiegel;
// Hier rechnet TerrainFliesswasser oder TerrainFluessigkeit, das gemalte Wasser macht Platz: x, z von und bis.
uniform vec4 aussparung[8];
uniform int aussparungen = 0;

void vertex() {
	vec3 welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ort = welt.xz;
	spiegel = welt.y;
	fluss = mat2(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz) * CUSTOM2.xy;
	davor = CUSTOM0;
	danach = CUSTOM1;
}

void fragment() {
	for (int i = 0; i < aussparungen; i++) {
		if (all(greaterThan(ort, aussparung[i].xy)) && all(lessThan(ort, aussparung[i].zw))) {
			discard;
		}
	}
	float tiefe = UV.x;
	float gefaelle = length(UV2);
	// Fluesse ohne gespeicherte Stroemung folgen wenigstens dem Gefaelle.
	vec2 stroemung = dot(fluss, fluss) > 0.0004 ? fluss * 0.09 : gefaelle > 0.004 ? UV2 / gefaelle * clamp(gefaelle * 0.8, 0.04, 0.35) : vec2(0.0);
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

	vec3 ringe_hier = ring_kreis.w > 0.0 ? ringwellen(ort, spiegel) : vec3(0.0);
	farbe *= 1.0 + clamp(ringe_hier.z, -0.6, 0.8) * 0.45;
	schaum = max(schaum, smoothstep(0.22, 0.62, ringe_hier.z + w * 0.26) * 0.8);

	ALBEDO = mix(farbe, mix(schaumfarbe(0.6), schaumfarbe(wallen), nah), schaum);
	ALPHA = mix(max(mix(0.55, 0.93, tief), smoothstep(1.0, 4.0, tiefe)), 0.97, max(schaum, max(zug, nah) * tief)) * smoothstep(-0.02, 0.03, tiefe);
	vec3 n = normalize(vec3((w - wx) * 0.6, 1.0, (w - wz) * 0.6));
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), max(zug, nah) * 0.7));
	n = normalize(n - vec3(ringe_hier.x, 0.0, ringe_hier.y) * 0.22);
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n, 0.0)).xyz, 1.0 - smoothstep(0.1, 0.5, gefaelle)));
	ROUGHNESS = mix(0.12, 0.8, max(schaum, max(zug, nah) * 0.5));
	SPECULAR = 0.5;
}
