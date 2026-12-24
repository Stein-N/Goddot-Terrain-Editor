// Fluss, Wasserfall und Becken zeichnen dieselbe Stroemung. Dadurch gibt es keine Naht dazwischen.

uniform vec3 farbe_flach : source_color = vec3(0.42, 0.78, 0.90);
uniform vec3 farbe_tief : source_color = vec3(0.13, 0.47, 0.80);
uniform vec3 farbe_tiefsee : source_color = vec3(0.05, 0.22, 0.50);
uniform sampler2D rauschen : filter_linear_mipmap, repeat_enable;

// Dichter Schaum ist weiss, duenner blaeulich. So bleibt auch in grossen Schaumflaechen Struktur.
vec3 schaumfarbe(float muster) {
	return mix(vec3(0.62, 0.82, 0.93), vec3(0.93, 0.97, 0.98), smoothstep(0.32, 0.60, muster));
}

// Ruhige Wellen im Weltraum. "versatz" ist der Weg, den die Stroemung sie schon getragen hat.
float wellen(vec2 p, vec2 versatz) {
	return texture(rauschen, p * 0.09 + vec2(TIME * 0.012, TIME * 0.009) - versatz).r
			+ texture(rauschen, p * 0.13 - vec2(TIME * 0.010, -TIME * 0.013) - versatz * 1.4).r - 1.0;
}

// "bahn": Meter quer zur Stroemung und Sekunden, die das Wasser bis hierher braucht. Wo es schneller wird,
// liegen die Sekunden weiter auseinander und das Muster zieht sich von selbst zu Straehnen.
float straehnen(vec2 bahn) {
	float t = bahn.y - TIME;
	return texture(rauschen, vec2(bahn.x * 0.15, t * 0.13)).r * 0.55
			+ texture(rauschen, vec2(bahn.x * 0.43 + 0.37, t * 0.21)).r * 0.45;
}

vec3 wasserfarbe(float tiefe) {
	vec3 farbe = mix(farbe_flach, farbe_tief, smoothstep(0.0, 1.4, tiefe));
	return mix(farbe, farbe_tiefsee, smoothstep(2.5, 12.0, tiefe));
}

// Schaum in Fetzen: "menge" von 0 bis 1 sagt, wie viel der Flaeche er bedeckt.
float schaumfetzen(float muster, float menge) {
	float grenze = mix(0.74, 0.26, menge);
	return smoothstep(grenze, grenze + 0.09, muster) * smoothstep(0.0, 0.12, menge);
}

// Ringwellen um Figuren: Ort x, z, Alter in Sekunden, Staerke. Siehe terrain_wellen.gd.
uniform vec4 ringe[64];
uniform float ring_hoehen[64];
uniform vec4 ring_kreis = vec4(0.0); // Mitte, Radius und Anzahl. Ausserhalb rechnet niemand.

// Laesst die Stroemung immer nur kurz am Muster ziehen und blendet dann ueber, sonst zerreisst es mit der Zeit.
float bewegt(vec2 p, vec2 stroemung) {
	if (stroemung == vec2(0.0)) {
		return wellen(p, vec2(0.0));
	}
	float a = fract(TIME * 0.2);
	float b = fract(TIME * 0.2 + 0.5);
	return mix(wellen(p, stroemung * (a - 0.5) * 5.0), wellen(p + 7.3, stroemung * (b - 0.5) * 5.0), abs(a * 2.0 - 1.0));
}

// Summe aller Ringe: xy Neigung, z Hoehe. Sie laufen nach aussen, werden breiter und flacher.
vec3 ringwellen(vec2 p, float spiegel) {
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
