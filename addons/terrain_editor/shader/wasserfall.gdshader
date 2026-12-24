shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
// Wasserfall als Koerper: Er beginnt als Teil des Flusses, woelbt sich ueber die Kante, zieht sich im Fallen zu
// dicken Straehnen und bauscht sich am Fuss auf. Vorder- und Rueckseite schliessen sich an den Raendern.
// UV: Bahn der Stroemung, siehe wasser_gemeinsam. UV2: Wassertiefe am Fluss und Hoehe ueber dem Becken in Metern.
// COLOR: r Einblenden ueber dem Fluss, g Schaum, b wie weit schon gefallen (0 bis 1), a Abstand zum Rand.
// CUSTOM0: xy Richtung quer zum Fall, z Dicke in Metern, w 1 vorn und -1 hinten.

#include "wasser_gemeinsam.gdshaderinc"

varying vec3 quer;
varying vec3 abwaerts;
varying float dick;
varying float hinten;

// Woelbung an dieser Stelle: breite Wuelste und darauf feinere Straehnen, alles laeuft mit dem Wasser.
float wulst(vec2 bahn) {
	float t = bahn.y - TIME;
	float grob = textureLod(rauschen, vec2(bahn.x * 0.19 + 0.2, t * 0.16), 0.0).r;
	float fein = textureLod(rauschen, vec2(bahn.x * 0.52, t * 0.30 + 0.4), 0.0).r;
	return smoothstep(0.26, 0.76, grob) * 0.78 + smoothstep(0.28, 0.74, fein) * 0.34;
}

void vertex() {
	vec3 q = vec3(CUSTOM0.x, 0.0, CUSTOM0.y);
	hinten = CUSTOM0.w < 0.0 ? 1.0 : 0.0;
	dick = CUSTOM0.z;
	vec2 bahn = UV + vec2(hinten * 11.3, 0.0);
	VERTEX += NORMAL * CUSTOM0.w * dick * (0.25 + 1.9 * wulst(bahn));
	quer = (MODELVIEW_MATRIX * vec4(q, 0.0)).xyz;
	abwaerts = (MODELVIEW_MATRIX * vec4(cross(NORMAL, q), 0.0)).xyz;
	abwaerts *= sign((MODEL_MATRIX * vec4(cross(NORMAL, q), 0.0)).y) * -1.0;
	NORMAL *= CUSTOM0.w;
}

void fragment() {
	vec2 bahn = UV + vec2(hinten * 11.3, 0.0);
	float muster = straehnen(bahn);
	float fall = COLOR.b;
	float tiefe = UV2.x;
	// Neigung der Wuelste fuer Licht und Schatten. Eine Zehntelsekunde ist im Fallen ein gutes Stueck Weg.
	float h = wulst(bahn);
	float hq = wulst(bahn + vec2(0.09, 0.0));
	float ht = wulst(bahn + vec2(0.0, 0.05));
	vec3 n = normalize(NORMAL);
	n = normalize(n - normalize(quer) * (hq - h) * dick * 1.5 / 0.09 - normalize(abwaerts) * (ht - h) * dick * 1.5 / mix(0.12, 0.4, fall));

	// Oben die Farbe des Flusses. Wo der Koerper dick ist, leuchtet er blau, die Kaemme reissen weiss auf.
	vec3 farbe = mix(wasserfarbe(tiefe), mix(farbe_tief, farbe_flach, 0.15 + 0.75 * h), smoothstep(0.0, 0.35, fall));
	farbe *= mix(1.0 + (muster - 0.5) * 0.40, 0.72 + 0.42 * h, smoothstep(0.02, 0.3, fall));
	float schaum = schaumfetzen(muster * 0.6 + h * 0.32, COLOR.g) * mix(0.8, 0.95, fall);
	// Weisser Rand, der oben in den Ufersaum uebergeht, und ein aufgewuehlter Fuss.
	float rand = min(COLOR.a, tiefe / 0.5);
	schaum = max(schaum, (1.0 - smoothstep(0.10, 0.34, rand + (muster - 0.5) * 0.4)) * mix(1.0, 0.6, fall));
	schaum = max(schaum, (1.0 - smoothstep(0.0, 0.7, UV2.y + (muster - 0.5) * 1.8)) * step(0.3, fall));

	// Zum Rand des Umrisses hin schaut man durch mehr Wasser und auf die Kante.
	float streif = pow(1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0), 3.0);
	farbe = mix(farbe, farbe_flach * 1.15, streif * 0.6 * smoothstep(0.02, 0.2, fall));

	ALBEDO = mix(farbe, schaumfarbe(muster + 0.12 * (1.0 - fall)) * mix(1.0, 0.80 + 0.24 * h, smoothstep(0.05, 0.3, fall)), schaum);
	ALPHA = mix(mix(0.97, 0.90, fall), 0.98, schaum) * COLOR.r;
	// Oben schneidet das Ufer ihn zu, im Fallen fransen nur noch die duennen Raender aus.
	ALPHA *= smoothstep(0.0, 0.06, rand - muster * 0.22 * smoothstep(0.0, 0.4, fall));
	ROUGHNESS = mix(0.18, 0.7, schaum);
	SPECULAR = 0.5;
	NORMAL = normalize(n + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.85);
}
