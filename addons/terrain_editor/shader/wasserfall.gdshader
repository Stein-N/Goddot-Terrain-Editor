shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
// Wasserfall als Koerper: Er beginnt als Teil des Flusses, woelbt sich ueber die Kante, zieht sich im Fallen zu
// dicken Straehnen, bauscht sich am Fuss auf und taucht unter die Oberflaeche des Beckens. Vorder- und Rueckseite schliessen sich an den Raendern.
// UV: Bahn der Stroemung, siehe wasser_gemeinsam. UV2: Wassertiefe am Fluss und Hoehe ueber dem Becken in Metern.
// COLOR: r Einblenden ueber dem Fluss, g Schaum, b wie weit schon gefallen (0 bis 1), a Abstand zum Rand.
// CUSTOM0: xy Richtung quer zum Fall, z Dicke in Metern, w 1 vorn und -1 hinten.

#include "wasser_gemeinsam.gdshaderinc"

uniform sampler2D tiefenbild : hint_depth_texture, filter_nearest, repeat_disable;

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
	abwaerts = (MODELVIEW_MATRIX * vec4(cross(q, NORMAL), 0.0)).xyz; // Mit dem Wasser, auch wo es noch waagerecht fliesst.
	NORMAL *= CUSTOM0.w;
}

// Drei Lagen desselben Musters: eine faellt gerade, zwei ziehen dabei leicht nach links und rechts. So wiederholt
// sich nichts und die Straehnen verschmelzen und trennen sich staendig. Wie die Farbstufen und Schaumraender
// angeregt durch den "Waterfall shader" von BluePhoenix1 (CC0), godotshaders.com.
float lagen(vec2 bahn) {
	float t = bahn.y - TIME;
	float a = texture(rauschen, vec2(bahn.x * 0.34 + 0.46, t * 0.19)).r;
	float b = texture(rauschen, vec2(bahn.x * 0.34 + TIME * 0.022 + 0.24, t * 0.21 + 0.41)).r;
	float c = texture(rauschen, vec2(bahn.x * 0.34 - TIME * 0.022 - 0.81, t * 0.17 + 0.13)).r;
	return ((a + b + c) / 3.0 - 0.5) * 1.75 + 0.5; // Das Mitteln macht flau, hier kommt der Kontrast zurueck.
}

// Klare Stufe mit glatter Kante, egal wie weit die Kamera weg ist.
float stufe(float wert, float grenze) {
	float weich = max(fwidth(wert), 0.004);
	return smoothstep(grenze - weich, grenze + weich, wert);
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

	// Oben noch Fluss mit seinen Schaumfetzen.
	vec3 farbe_oben = wasserfarbe(tiefe) * (1.0 + (muster - 0.5) * 0.40);
	float schaum_oben = schaumfetzen(muster * 0.6 + h * 0.32, COLOR.g) * 0.8;
	float ufer = min(COLOR.a, tiefe / 0.5);
	schaum_oben = max(schaum_oben, 1.0 - smoothstep(0.10, 0.34, ufer + (muster - 0.5) * 0.4));

	// Im Fallen: Zum Muster kommt an allen Raendern etwas dazu. Was ueber die Grenze steigt, wird Schaum.
	float hoch = max(UV2.y, 0.0);
	float gefallen = hoch / max(1.0 - fall, 0.02) * fall;
	float wert = lagen(bahn) * 0.72 + h * 0.20 + 0.07 * fall; // Unten ist mehr Luft im Wasser.
	float kante = gefallen / 0.14;
	wert += 0.13 * kante * exp(1.0 - kante); // Schaumkamm direkt hinter der Kante.
	float fuss = clamp(1.0 - hoch / 1.5, 0.0, 1.0);
	wert += 0.34 * fuss * fuss; // Zacken, die vom Aufprall hochgreifen.
	float seite = 1.0 - COLOR.a;
	wert += 0.16 * seite * seite;
	// Steine, Figuren und Treibgut im Wasser bekommen einen Schaumsaum: Dort liegt gleich hinter der Flaeche etwas.
	float roh = texture(tiefenbild, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	roh = roh * 2.0 - 1.0;
#endif
	vec4 dahinter = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, roh, 1.0);
	float luft = VERTEX.z - dahinter.z / dahinter.w;
	wert += 0.30 * (1.0 - smoothstep(0.0, 0.45, luft)) * smoothstep(0.02, 0.10, fall);

	// Wenige klare Farbstufen statt eines weichen Verlaufs, nach unten heller.
	vec3 farbe = mix(ins_lineare(farbe_tief), ins_lineare(farbe_flach), 0.12 + 0.42 * fall);
	farbe = mix(farbe, ins_lineare(farbe_flach), 0.34 * stufe(wert, 0.50) + 0.34 * stufe(wert, 0.575));
	farbe *= 0.82 + 0.30 * h; // Die Wuelste werfen weiter Schatten.
	float schaum = stufe(wert, 0.645);

	float im_fall = smoothstep(0.0, 0.10, fall);
	farbe = mix(farbe_oben, farbe, im_fall);
	schaum = mix(schaum_oben, schaum, im_fall);

	// Zum Rand des Umrisses hin schaut man durch mehr Wasser und auf die Kante.
	float streif = pow(1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0), 3.0);
	farbe = mix(farbe, ins_lineare(farbe_flach) * 1.15, streif * 0.6 * im_fall);

	vec3 weiss = mix(schaumfarbe(muster + 0.12), vec3(0.93, 0.97, 0.98) * (0.84 + 0.18 * h), im_fall);
	ALBEDO = fuers_bild(mix(farbe, weiss, schaum));
	// So dickes Wasser ist kaum durchsichtig. Oben schneidet das Ufer den Koerper zu, unten die Wasserflaeche: Sie
	// schreibt Tiefe und wird vorher gezeichnet.
	ALPHA = mix(0.97, 1.0, im_fall) * COLOR.r * mix(smoothstep(0.0, 0.06, ufer), 1.0, im_fall);
	ROUGHNESS = mix(0.18, 0.7, schaum);
	SPECULAR = 0.5;
	NORMAL = normalize(n + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.85);
}
