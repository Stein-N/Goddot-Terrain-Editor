// Fluss, Wasserfall und Becken zeichnen dieselbe Stroemung. Dadurch gibt es keine Naht dazwischen.

#include "farbraum.gdshaderinc"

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
	vec3 farbe = mix(ins_lineare(farbe_flach), ins_lineare(farbe_tief), smoothstep(0.0, 1.4, tiefe));
	return mix(farbe, ins_lineare(farbe_tiefsee), smoothstep(2.5, 12.0, tiefe));
}

// Schaum in Fetzen: "menge" von 0 bis 1 sagt, wie viel der Flaeche er bedeckt.
float schaumfetzen(float muster, float menge) {
	float grenze = mix(0.74, 0.26, menge);
	return smoothstep(grenze, grenze + 0.09, muster) * smoothstep(0.0, 0.12, menge);
}
