shader_type spatial;
// Schreibt Tiefe, damit ein Wasserfall hinter oder unter der Flaeche nicht durchscheint.
render_mode blend_mix, depth_draw_always, cull_back;
// Wasser: flach hell, tief dunkel, Schaum am Ufer. Die Tiefe steckt in UV.x, das Gefaelle in UV2.
// CUSTOM0: xy Bahn und z Naehe (0 bis 1) zum Wasserfall flussabwaerts, w Schaum vor der Kante.
// CUSTOM1: xy Bahn und z Naehe zum Wasserfall, der hier hineinstuerzt. CUSTOM2: xy Stroemung in m/s, z Kraft der
// Meereswellen, 0 auf Fluss und See, w 1 fuer das klare Wasser eines Teichs. Am Meer ist UV.y der Abstand zum Ufer und die Normale zeigt schraeg aufs Meer hinaus.

#include "wasser_gemeinsam.gdshaderinc"
#include "meer.gdshaderinc"

varying vec2 ort;
varying vec4 davor;
varying vec4 danach;
varying vec2 fluss;
varying float spiegel;
varying vec3 meer; // xy Neigung der Welle, z wie stark sie bricht.
varying vec2 strand; // x Abstand zum Ufer, y Kraft der Wellen.
varying float klar; // 1: Teich, dessen Grund man sieht.

const vec3 TEICHFARBE = vec3(0.03, 0.09, 0.075);

// Ringwellen um Figuren: Ort x, z, Alter in Sekunden, Staerke. Siehe terrain_wellen.gd.
uniform vec4 ringe[64];
uniform float ring_hoehen[64];
uniform vec4 ring_kreis = vec4(0.0); // Mitte, Radius und Anzahl. Ausserhalb rechnet niemand.

void vertex() {
	vec3 welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ort = welt.xz;
	spiegel = welt.y;
	fluss = mat2(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz) * CUSTOM2.xy;
	davor = CUSTOM0;
	danach = CUSTOM1;
	meer = vec3(0.0);
	strand = vec2(UV.y, CUSTOM2.z);
	klar = CUSTOM2.w;
	if (CUSTOM2.z > 0.0) {
		vec2 hinaus = mat2(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz) * NORMAL.xz;
		NORMAL = vec3(0.0, 1.0, 0.0);
		if (meer_hoehe > 0.0) {
			const float S = 0.3;
			float gischt;
			float egal;
			float hier = meer_welle(ort, UV.y, gischt);
			if (UV.y > 0.0) {
				meer.xy = (meer_welle(ort, UV.y + S, egal) - hier) / S * hinaus;
				meer.x += (meer_welle(ort + vec2(S, 0.0), UV.y, egal) - hier) / S;
				meer.y += (meer_welle(ort + vec2(0.0, S), UV.y, egal) - hier) / S;
			}
			meer *= CUSTOM2.z;
			meer.z = gischt * CUSTOM2.z;
			VERTEX.y += hier * CUSTOM2.z;
			UV.x += hier * CUSTOM2.z; // Die Tiefe steigt mit, so wandert die Uferlinie von selbst.
		}
	}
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

// Stromschnellen: Das Rauschen wird in Fliessrichtung verwischt, so entstehen Straehnen, die auch Kurven folgen.
// Der Weg je Durchgang bleibt kurz: Die Richtung ist grob gespeichert, auf langen Wegen franst das Muster aus.
float schnellen(vec2 p, vec2 richtung, float tempo, float stufe) {
	float summe = 0.0;
	for (int phase = 0; phase < 2; phase++) {
		float t = fract(TIME * 1.3 + float(phase) * 0.5);
		vec2 q = p - richtung * tempo * (t - 0.5) / 1.3 + vec2(7.3, 3.1) * float(phase);
		float hier = 0.0;
		for (int k = 0; k < 9; k++) { // Dicht genug, sonst sieht man statt Straehnen einzelne Punkte.
			hier += textureLod(rauschen, (q + richtung * (float(k) - 4.0) * 0.22) * 0.19, stufe).r;
		}
		summe += hier / 9.0 * (1.0 - abs(t * 2.0 - 1.0));
	}
	return (summe - 0.5) * 2.6 + 0.5;
}

// Summe aller Ringe: xy Neigung, z Hoehe. Sie laufen nach aussen, werden breiter und flacher.
vec3 ringwellen(vec2 p) {
	vec3 summe = vec3(0.0);
	if (distance(p, ring_kreis.xy) > ring_kreis.z) {
		return summe;
	}
	for (int i = 0; i < int(ring_kreis.w); i++) {
		vec4 r = ringe[i];
		vec2 ab = p - r.xy;
		float d = length(ab);
		float breit = 0.18 + r.z * 0.08;
		float x = (d - 0.15 - r.z * 1.15) / breit;
		if (abs(x) > 2.6 || abs(spiegel - ring_hoehen[i]) > 0.4) {
			continue;
		}
		float hoch = r.w * exp(-x * x * 0.6) * exp(-r.z * 0.9) * (1.0 - smoothstep(2.2, 3.0, r.z)) / sqrt(1.0 + r.z * 1.5);
		summe += vec3(ab / max(d, 0.05) * hoch * -(2.4 * sin(x * 2.4) + 1.2 * x * cos(x * 2.4)), hoch * cos(x * 2.4));
	}
	return summe;
}

void fragment() {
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
	farbe = mix(farbe, ins_lineare(farbe_flach), nah * 0.45);
	// Je steiler der Fluss, desto mehr schiesst er in Straehnen dahin.
	float wild = smoothstep(0.08, 0.45, gefaelle) * (1.0 - nah);
	float rennt = 0.5;
	float stufe = log2(max(max(length(dFdx(ort)), length(dFdy(ort))) * 0.19 * float(textureSize(rauschen, 0).x), 3.0));
	if (wild > 0.0) {
		vec2 richtung = dot(fluss, fluss) > 0.0004 ? normalize(fluss) : UV2 / gefaelle;
		rennt = schnellen(ort, richtung, 1.4 + gefaelle * 3.0, stufe);
		muster = mix(muster, (rennt - 0.5) * 1.8, wild);
		farbe = mix(farbe, ins_lineare(farbe_flach), wild * smoothstep(0.42, 0.62, rennt) * 0.5);
	}
	farbe *= 1.0 + muster * 0.22;
	float glanz = smoothstep(0.36, 0.44, w) * 0.22 * (1.0 - zug) * (1.0 - nah) * (1.0 - wild);

	// Schaumsaum, der langsam ans Ufer schwappt, und Gischt an steilen Stellen.
	float saum = 0.13 + 0.05 * sin(TIME * 1.1 + ort.x * 0.4 + ort.y * 0.5) + w * 0.12;
	float schaum = 1.0 - smoothstep(saum - 0.03, saum + 0.03, tiefe);
	schaum = max(schaum, schaumfetzen(rennt, wild * 0.5) * 0.85);
	schaum = clamp(schaum + glanz, 0.0, 1.0);
	schaum = max(schaum, schaumfetzen(schlieren, davor.w) * 0.8);
	schaum = max(schaum, schaumfetzen(wallen * 0.7 + (w * 0.5 + 0.5) * 0.3, pow(nah, 2.4) * 0.9));

	if (strand.y > 0.0 && meer_hoehe > 0.0) {
		// Gebrochene Wellen rollen als Schaum an und zerfallen auf dem Strand zu Spitzen, die mit dem Wasser zurueckgehen.
		float flocken = texture(rauschen, ort * 0.16 + vec2(TIME * 0.02, -TIME * 0.015)).r * 0.6 + texture(rauschen, ort * 0.41 - vec2(TIME * 0.03, 0.0)).r * 0.4;
		schaum = max(schaum, schaumfetzen(flocken, clamp(meer.z * 1.15, 0.0, 1.0)));
		float spitzen = (1.0 - smoothstep(0.0, 3.5, strand.x)) * (1.0 - smoothstep(0.02, 0.4, tiefe)) * strand.y;
		schaum = max(schaum, schaumfetzen(flocken, spitzen * 0.75) * 0.9);
		// Duenn ueber dem Sand ist das Wasser fast klar, durch einen steilen Kamm scheint Licht.
		farbe = mix(farbe, ins_lineare(farbe_flach), clamp(length(meer.xy) * 1.4, 0.0, 0.45) * (1.0 - smoothstep(4.0, 16.0, strand.x)));
	}

	vec3 ringe_hier = ring_kreis.w > 0.0 ? ringwellen(ort) : vec3(0.0);
	farbe *= 1.0 + clamp(ringe_hier.z, -0.6, 0.8) * 0.45;
	schaum = max(schaum, smoothstep(0.22, 0.62, ringe_hier.z + w * 0.26) * 0.8);

	farbe = mix(farbe, TEICHFARBE, klar * 0.85);
	schaum *= 1.0 - klar * 0.55;

	ALBEDO = fuers_bild(mix(farbe, mix(schaumfarbe(0.6), schaumfarbe(wallen), nah), schaum));
	float deckt = mix(max(mix(0.55, 0.93, tief), smoothstep(1.0, 4.0, tiefe)), mix(0.18, 0.5, smoothstep(0.0, 2.5, tiefe)), klar);
	ALPHA = mix(deckt, 0.97, max(schaum, max(zug, nah) * tief)) * smoothstep(-0.02, 0.03, tiefe);
	vec3 n = normalize(vec3((w - wx) * 0.6, 1.0, (w - wz) * 0.6));
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), max(max(zug, nah), wild) * 0.7));
	n = normalize(n - vec3(ringe_hier.x, 0.0, ringe_hier.y) * 0.22);
	n = normalize(n - vec3(meer.x, 0.0, meer.y) * 0.9);
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n, 0.0)).xyz, 1.0 - smoothstep(0.1, 0.5, gefaelle)));
	ROUGHNESS = mix(0.12, 0.8, max(schaum, max(zug, nah) * 0.5));
	SPECULAR = 0.5;
}
