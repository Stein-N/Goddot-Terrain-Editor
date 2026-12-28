shader_type spatial;
// Felsbrocken am Wasserfall: Farbe des Felsbodens, je Stein ein eigener Ton, unten nass, oben etwas Moos.
// INSTANCE_CUSTOM: Hoehe des Beckens, Hoehe der Kante, Ton, Moos.

#include "blende.gdshaderinc"
#include "farbraum.gdshaderinc"

uniform vec3 farbe : source_color = vec3(0.54, 0.50, 0.45);
uniform vec3 moos : source_color = vec3(0.47, 0.70, 0.30);
uniform sampler2D rauschen : filter_linear_mipmap, repeat_enable;

varying vec3 ort;
varying vec3 oben;
varying vec4 art;

void vertex() {
	ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	oben = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	art = INSTANCE_CUSTOM;
}

void fragment() {
	if (blende_verdeckt(length(VERTEX), FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = normalize(oben);
	vec3 s = pow(abs(n), vec3(4.0));
	s /= s.x + s.y + s.z;
	float grob = texture(rauschen, ort.zy * 0.33 + art.z).r * s.x + texture(rauschen, ort.xz * 0.33 + art.z).r * s.y + texture(rauschen, ort.xy * 0.33 + art.z).r * s.z;
	float fein = texture(rauschen, ort.zy * 1.7).r * s.x + texture(rauschen, ort.xz * 1.7).r * s.y + texture(rauschen, ort.xy * 1.7).r * s.z;
	// Mal waermer, mal kuehler, mal heller.
	vec3 c = ins_lineare(farbe) * mix(vec3(1.10, 1.02, 0.92), vec3(0.94, 1.0, 1.08), fract(art.z * 7.3)) * (0.84 + 0.36 * art.z);
	c *= 0.80 + 0.34 * grob + 0.16 * fein;
	c *= 0.86 + 0.20 * clamp(n.y, -1.0, 1.0); // Unterseiten dunkler.
	float bewachsen = smoothstep(0.55, 0.80, n.y + (grob - 0.5) * 0.9) * art.w * smoothstep(0.1, 0.6, ort.y - art.x);
	c = mix(c, ins_lineare(moos) * (0.62 + 0.35 * fein), bewachsen);
	// Spritzwasser: am Becken klatschnass, weiter oben fleckig.
	float nass = max(1.0 - smoothstep(0.1, 0.9, ort.y - art.x + (grob - 0.5) * 0.8), 0.45 * smoothstep(0.45, 0.6, grob));
	c *= 1.0 - 0.32 * nass;
	ALBEDO = fuers_bild(c);
	ROUGHNESS = mix(0.92, 0.38, nass * (1.0 - bewachsen));
	SPECULAR = 0.4;
}
