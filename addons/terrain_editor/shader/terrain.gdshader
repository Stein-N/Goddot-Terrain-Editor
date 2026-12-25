shader_type spatial;
// Formt ein flaches Gitter nach der Hoehenkarte und mischt acht eingebaute und acht eigene Boeden.

const float RAND = 0.14; // Haerte der Uebergaenge zwischen zwei Boeden.
const float RAND_FELS = 0.6; // Dasselbe zwischen Fels und dem Boden darunter und darueber.

uniform sampler2D hoehenkarte : filter_nearest, repeat_disable;
uniform sampler2D boden_a : filter_linear, repeat_disable;
uniform sampler2D boden_b : filter_linear, repeat_disable;
uniform sampler2D boden_c : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D boden_d : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D toenung : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D rauschen : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D texturen[16] : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 farben[16] : source_color; // Mittlere Farbe je Boden.
uniform vec3 faktoren[16]; // Zieht die mitgelieferten Texturen auf die eingestellte Farbe.
// Relief: Rot und Gruen sind die Neigung, Blau die Hoehe. Lage -1 heisst glatt.
uniform sampler2DArray relief : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform int relief_lagen[16];
uniform float relief_tiefen[16]; // In Metern.
uniform float relief_staerken[16];
uniform float parallax_weite = 0.0; // 0 schaltet den Parallax-Effekt aus.
uniform bool mit_textur[16];
uniform float textur_groessen[16];
uniform bool mit_randstein[16];
uniform bool lose[16]; // Ausgefranster statt glatter Rand.
uniform bool vorhanden[16]; // Geloeschte eigene Boeden werden zu Wiese.
uniform float zelle = 0.5;
uniform int punkte = 257;
uniform float fels_ab = 0.7; // Kosinus des Winkels, ab dem Fels erscheint.

uniform vec2 versatz; // Lage der Karte in der Welt, damit Muster ueber Kartengrenzen weiterlaufen.

// Spawn-Zonen, nur im Editor sichtbar.
uniform bool zeige_zonen = false;
uniform sampler2D zonenkarte : filter_nearest, repeat_disable, hint_default_transparent;
uniform vec3 zonen_farben[32] : source_color;

// Pinselkreis im Editor: Mitte, Radius, eckig. Radius 0 blendet ihn aus.
uniform vec4 pinsel = vec4(0.0);
uniform vec3 pinsel_farbe : source_color = vec3(1.0);

// Zwischen diesen Entfernungen verformt sich das feine Gitter stufenlos in das grobe.
uniform float grob_von = 45.0;
uniform float grob_ab = 70.0;

// Welt -> Karte. Daraus ergibt sich, welche Kachel gerade dran ist. Eigene Werte je Kachel gaebe Godot nur begrenzt her.
uniform mat4 zur_karte = mat4(1.0);

varying vec2 ort;
varying float hoehe;
varying vec3 steigung;
varying flat float frei; // 1: fertiges Mesh (Sprungkanten), nur einfaerben und nicht verformen. Es hat schwarze Punktfarben.

float lies_hoehe(ivec2 p) {
	return texelFetch(hoehenkarte, clamp(p, ivec2(0), ivec2(punkte - 1)), 0).r;
}

// Hoehe zwischen den Rasterpunkten, ohne Knick an den Dreiecken.
float lies_glatt(vec2 p) {
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	return mix(mix(lies_hoehe(i), lies_hoehe(i + ivec2(1, 0)), f.x), mix(lies_hoehe(i + ivec2(0, 1)), lies_hoehe(i + ivec2(1, 1)), f.x), f.y);
}

// Halbes Gefaelle ueber zwei Zellen, daraus wird die Normale an einem Rasterpunkt.
vec2 lies_gefaelle(ivec2 p) {
	vec2 g = vec2(
			lies_hoehe(p - ivec2(1, 0)) - lies_hoehe(p + ivec2(1, 0)),
			lies_hoehe(p - ivec2(0, 1)) - lies_hoehe(p + ivec2(0, 1)));
	// Am Kartenrand fehlt ein Nachbar, die halbe Strecke zaehlt dort doppelt.
	return g * vec2(p.x == 0 || p.x == punkte - 1 ? 2.0 : 1.0, p.y == 0 || p.y == punkte - 1 ? 2.0 : 1.0);
}

vec3 lies_normale(ivec2 p) {
	vec2 g = lies_gefaelle(p);
	return normalize(vec3(g.x, 2.0 * zelle, g.y));
}

void vertex() {
	frei = step(COLOR.r, 0.5);
	ort = VERTEX.xz + round((zur_karte * MODEL_MATRIX[3]).xz + float(punkte - 1) * zelle * 0.5);
	if (frei > 0.5) {
		hoehe = VERTEX.y;
		steigung = NORMAL;
	} else {
		ivec2 p = ivec2(floor(ort / zelle + 0.25));
		vec2 gefaelle;
		if (ort.x / zelle - float(p.x) > 0.25) {
			// Mitte einer Zelle: Sie liegt auf der Diagonale mit dem kleineren Hoehenunterschied und teilt die Zelle dort.
			float a = lies_hoehe(p);
			float b = lies_hoehe(p + ivec2(1, 0));
			float c = lies_hoehe(p + ivec2(0, 1));
			float d = lies_hoehe(p + ivec2(1, 1));
			hoehe = abs(a - d) < abs(b - c) ? (a + d) * 0.5 : (b + c) * 0.5;
			gefaelle = vec2(a + c - b - d, a + b - c - d);
		} else {
			hoehe = lies_hoehe(p);
			gefaelle = lies_gefaelle(p);
		}
		NORMAL = normalize(vec3(gefaelle.x, 2.0 * zelle, gefaelle.y));
		// Auch im Schatten zaehlt die Entfernung zur Kamera und nicht zum Licht.
		vec3 welt = (MODEL_MATRIX * vec4(VERTEX.x, hoehe, VERTEX.z, 1.0)).xyz;
		float anteil = smoothstep(grob_von, grob_ab, distance(welt, MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
		if (anteil > 0.0) {
			// Dieselbe Flaeche wie im groben Gitter: doppelte Zellen, geteilt von rechts oben nach links unten.
			ivec2 e = clamp(ivec2(floor(ort / (2.0 * zelle) + 0.01)) * 2, ivec2(0), ivec2(punkte - 3));
			vec2 f = ort / (2.0 * zelle) - vec2(e) * 0.5;
			bool vorn = f.x + f.y <= 1.0;
			ivec2 ecke = vorn ? e : e + ivec2(2, 2);
			vec2 g = vorn ? f : 1.0 - f.yx;
			ivec2 rechts = e + ivec2(2, 0);
			ivec2 unten = e + ivec2(0, 2);
			vec3 teil = vec3(1.0 - g.x - g.y, g.x, g.y);
			hoehe = mix(hoehe, dot(teil, vec3(lies_hoehe(ecke), lies_hoehe(rechts), lies_hoehe(unten))), anteil);
			NORMAL = normalize(mix(NORMAL, mat3(lies_normale(ecke), lies_normale(rechts), lies_normale(unten)) * teil, anteil));
		}
		steigung = NORMAL;
		VERTEX.y += hoehe; // Der Rand des Gitters haengt mit y < 0 als Schuerze herab.
	}
}

vec4 lies_textur(int i, vec2 uv, vec2 dx, vec2 dy) {
	// Texturfelder duerfen nur mit festem Index gelesen werden.
	switch (i) {
		case 0: return textureGrad(texturen[0], uv, dx, dy);
		case 1: return textureGrad(texturen[1], uv, dx, dy);
		case 2: return textureGrad(texturen[2], uv, dx, dy);
		case 3: return textureGrad(texturen[3], uv, dx, dy);
		case 4: return textureGrad(texturen[4], uv, dx, dy);
		case 5: return textureGrad(texturen[5], uv, dx, dy);
		case 6: return textureGrad(texturen[6], uv, dx, dy);
		case 7: return textureGrad(texturen[7], uv, dx, dy);
		case 8: return textureGrad(texturen[8], uv, dx, dy);
		case 9: return textureGrad(texturen[9], uv, dx, dy);
		case 10: return textureGrad(texturen[10], uv, dx, dy);
		case 11: return textureGrad(texturen[11], uv, dx, dy);
		case 12: return textureGrad(texturen[12], uv, dx, dy);
		case 13: return textureGrad(texturen[13], uv, dx, dy);
		case 14: return textureGrad(texturen[14], uv, dx, dy);
		default: return textureGrad(texturen[15], uv, dx, dy);
	}
}

// Sucht entlang des Blicks die Stelle, an der er auf das Relief trifft. "weg" ist der Versatz bei voller Tiefe.
vec2 verschiebe(int lage, vec2 uv, vec2 weg, vec2 dx, vec2 dy) {
	const int SCHRITTE = 14;
	float schritt = 1.0 / float(SCHRITTE);
	float t = 0.0;
	float tief = 1.0 - textureGrad(relief, vec3(uv, float(lage)), dx, dy).b;
	float davor = tief;
	for (int k = 0; k < SCHRITTE && t < tief; k++) {
		davor = tief - t;
		t += schritt;
		tief = 1.0 - textureGrad(relief, vec3(uv - weg * t, float(lage)), dx, dy).b;
	}
	float danach = t - tief;
	return uv - weg * (t - schritt * clamp(danach / max(danach + davor, 0.0001), 0.0, 1.0) * step(0.0001, t));
}

void fragment() {
	vec2 uv = (ort / zelle + 0.5) / float(punkte);
	vec2 weltort = ort + versatz;
	vec4 a = texture(boden_a, uv);
	vec4 b = texture(boden_b, uv);
	vec3 n = normalize(steigung);
	float grob = texture(rauschen, weltort * 0.013).r;
	float mittel = texture(rauschen, weltort * 0.071).r;
	float fein = texture(rauschen, weltort * 0.37).r;

	vec4 c = texture(boden_c, uv);
	vec4 d = texture(boden_d, uv);
	float w[16];
	w[1] = a.r; w[2] = a.g; w[3] = a.b; w[4] = a.a;
	w[5] = b.r; w[6] = b.g; w[7] = b.b;
	w[8] = c.r; w[9] = c.g; w[10] = c.b; w[11] = c.a;
	w[12] = d.r; w[13] = d.g; w[14] = d.b; w[15] = d.a;
	float belegt = 0.0;
	float weg = 0.0;
	for (int i = 1; i < 16; i++) {
		w[i] = vorhanden[i] ? w[i] : 0.0;
		belegt += w[i];
		weg += mit_randstein[i] ? w[i] : 0.0;
	}
	w[0] = max(0.0, 1.0 - belegt);

	// Steile Haenge werden zu Fels.
	// Klippen sind nur ein, zwei Zellen breit. Die Neigung kommt deshalb aus den Hoehen rund um diesen Punkt und nicht
	// vom einzelnen Dreieck, sonst saehe man dessen Zacken an der Grenze zur Wiese.
	float neigung = n.y;
	float klippe = n.y;
	float saum = 0.0; // Knapp neben einer Klippe 1, auf der Wiese und mitten im Hang 0.
	if (frei < 0.5 && n.y < 0.985) {
		vec2 p = ort / zelle;
		float hier = lies_glatt(p);
		vec4 rundum = vec4(lies_glatt(p - vec2(1.0, 0.0)), lies_glatt(p + vec2(1.0, 0.0)), lies_glatt(p - vec2(0.0, 1.0)), lies_glatt(p + vec2(0.0, 1.0))) - hier;
		// Knapp neben hohen Klippen zaehlt die steilere Seite: Der Fels greift ueber die Kante und deckt ihre Knicke zu.
		vec2 steilste = max(abs(rundum.xz), abs(rundum.yw)) / zelle;
		klippe = 1.0 / sqrt(1.0 + dot(steilste, steilste));
		vec2 nah = vec2(lies_glatt(p - vec2(0.6, 0.0)) - lies_glatt(p + vec2(0.6, 0.0)), lies_glatt(p - vec2(0.0, 0.6)) - lies_glatt(p + vec2(0.0, 0.6))) / (1.2 * zelle);
		neigung = 1.0 / sqrt(1.0 + dot(nah, nah));
		saum = smoothstep(0.1, 0.9, length(steilste) - length(nah));
	}
	float unruhe = (mittel - 0.5) * 0.12;
	// An den Kanten waechst das Gras ein Stueck in den Fels, und einzelne Steine liegen davor.
	float steil = smoothstep(fels_ab + 0.05, fels_ab - mix(0.05, 0.16, saum), neigung + unruhe);
	steil = max(steil, smoothstep(0.50, mix(0.40, 0.34, saum), klippe + unruhe));
	steil = fels_ab > 0.0 ? max(steil, saum * smoothstep(0.25, 0.75, fein * 0.6 + mittel * 0.4) * 0.45) : 0.0;
	float mischt = smoothstep(0.0, 0.25, steil) * smoothstep(1.0, 0.75, steil);
	for (int i = 0; i < 16; i++) {
		w[i] *= 1.0 - steil;
	}
	w[3] += steil;

	// Nur der staerkste Boden setzt sich durch, die Kante franst bei losen Boeden aus.
	float hoch[16];
	hoch[0] = fein; hoch[1] = 1.0 - mittel; hoch[2] = mittel; hoch[3] = 1.0 - fein;
	hoch[4] = mittel; hoch[5] = 0.5; hoch[6] = 0.5; hoch[7] = 1.0 - fein;
	for (int i = 8; i < 16; i++) {
		hoch[i] = lose[i] ? 1.0 - fein : 0.5;
	}
	for (int i = 0; i < 16; i++) {
		if (w[i] > 0.02 && relief_lagen[i] >= 0 && textur_groessen[i] > 0.0) {
			// Mit echtem Relief waechst Gras aus den Fugen, bevor es die Steine bedeckt.
			hoch[i] = mix(hoch[i], texture(relief, vec3(weltort / textur_groessen[i], float(relief_lagen[i]))).b, 0.7);
		}
	}
	float groesster = 0.0;
	for (int i = 0; i < 16; i++) {
		hoch[i] = w[i] > 0.0 ? w[i] + (hoch[i] - 0.5) * mix(0.35, 0.8, mischt) * min(w[i] * 4.0, 1.0) : 0.0;
		groesster = max(groesster, hoch[i]);
	}
	float rand = mix(RAND, RAND_FELS, mischt);
	float summe = 0.0;
	for (int i = 0; i < 16; i++) {
		w[i] = w[i] > 0.0 ? max(hoch[i] - groesster + rand, 0.0) : 0.0;
		summe += w[i];
	}

	vec3 farbe = vec3(0.0);
	vec3 grundfarbe = vec3(0.0);
	float rau = 0.0;
	vec2 dx = dFdx(ort);
	vec2 dy = dFdy(ort);
	// Fels wird aus drei Richtungen aufgetragen, damit er an Klippen nicht verzerrt.
	// Die Normale ist zwischen Klippe und Wiese gemittelt, an steilen Stellen zaehlt die Richtung von oben darum weniger.
	vec3 seiten = pow(abs(normalize(n * vec3(1.0, mix(1.0, 0.45, smoothstep(0.92, 0.75, n.y)), 1.0))), vec3(4.0));
	seiten /= seiten.x + seiten.y + seiten.z;
	vec3 ddx = dFdx(vec3(ort.x, hoehe, ort.y));
	vec3 ddy = dFdy(vec3(ort.x, hoehe, ort.y));

	// Blickrichtung zur Kamera im Raum der Karte.
	vec3 blick = transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float entfernung = length(blick);
	blick /= max(entfernung, 0.001);
	float nah = parallax_weite > 0.0 ? 1.0 - smoothstep(0.6, 1.0, entfernung / parallax_weite) : 0.0;
	vec3 beule = vec3(0.0);

	for (int i = 0; i < 16; i++) {
		if (w[i] <= 0.0) {
			continue;
		}
		vec3 f = farben[i];
		float r = i >= 5 && i <= 6 ? 0.86 : 0.95;
		if (mit_textur[i]) {
			float g = textur_groessen[i];
			int lage = relief_lagen[i];
			vec2 uv_oben = weltort / g;
			vec2 uv_x = vec2(weltort.y, -hoehe) / g;
			vec2 uv_z = vec2(weltort.x, -hoehe) / g;
			bool rundum = i == 3 && seiten.y < 0.98;
			if (lage >= 0 && nah > 0.01) {
				float tiefe = relief_tiefen[i] * nah / g;
				// Bei flachem Blick begrenzen, sonst verschmiert der Effekt.
				if (!rundum || seiten.y > 0.5) {
					uv_oben = verschiebe(lage, uv_oben, blick.xz / max(abs(blick.y), 0.28) * tiefe, dx / g, dy / g);
				} else if (seiten.x > seiten.z) {
					uv_x = verschiebe(lage, uv_x, vec2(blick.z, -blick.y) / max(abs(blick.x), 0.28) * tiefe, ddx.zy * vec2(1.0, -1.0) / g, ddy.zy * vec2(1.0, -1.0) / g);
				} else {
					uv_z = verschiebe(lage, uv_z, vec2(blick.x, -blick.y) / max(abs(blick.z), 0.28) * tiefe, ddx.xy * vec2(1.0, -1.0) / g, ddy.xy * vec2(1.0, -1.0) / g);
				}
			}
			vec3 neigung = vec3(0.0);
			if (rundum) {
				f = lies_textur(3, uv_oben, dx / g, dy / g).rgb * seiten.y
						+ lies_textur(3, uv_x, ddx.zy / g, ddy.zy / g).rgb * seiten.x
						+ lies_textur(3, uv_z, ddx.xy / g, ddy.xy / g).rgb * seiten.z;
				if (lage >= 0) {
					vec2 o = textureGrad(relief, vec3(uv_oben, float(lage)), dx / g, dy / g).rg * 2.0 - 1.0;
					vec2 x = textureGrad(relief, vec3(uv_x, float(lage)), ddx.zy / g, ddy.zy / g).rg * 2.0 - 1.0;
					vec2 z = textureGrad(relief, vec3(uv_z, float(lage)), ddx.xy / g, ddy.xy / g).rg * 2.0 - 1.0;
					neigung = vec3(o.x, 0.0, -o.y) * seiten.y + vec3(0.0, x.y, x.x) * seiten.x + vec3(z.x, z.y, 0.0) * seiten.z;
				}
			} else {
				f = lies_textur(i, uv_oben, dx / g, dy / g).rgb;
				if (lage >= 0) {
					vec2 o = textureGrad(relief, vec3(uv_oben, float(lage)), dx / g, dy / g).rg * 2.0 - 1.0;
					neigung = vec3(o.x, 0.0, -o.y);
				}
			}
			beule += neigung * relief_staerken[i] * w[i];
			f *= faktoren[i];
		} else {
			f *= mix(0.85, 1.14, mittel) * mix(0.92, 1.07, fein);
		}
		// Weite Helligkeitsflecken, damit sich die Kacheln nicht sichtbar wiederholen.
		f *= mix(0.90, 1.09, smoothstep(0.3, 0.7, grob));
		farbe += f * w[i];
		grundfarbe += farben[i] * w[i];
		rau += r * w[i];
	}
	farbe /= summe;
	rau /= summe;

	// Randstein, ab Werk an Pflaster und Asphalt.
	float stein = smoothstep(0.49, 0.52, weg) * (1.0 - smoothstep(0.64, 0.67, weg)) * (1.0 - steil);
	farbe = mix(farbe, vec3(0.42, 0.37, 0.29) * mix(0.88, 1.1, fein), stein);

	// Farbtoenung: Der Ton wechselt, das Muster des Bodens bleibt.
	vec4 ton = texture(toenung, uv);
	if (ton.a > 0.004) {
		const vec3 HELL = vec3(0.2126, 0.7152, 0.0722);
		float muster = clamp(dot(farbe, HELL) / max(dot(grundfarbe / summe, HELL), 0.01), 0.4, 1.7);
		farbe = mix(farbe, pow(ton.rgb / ton.a, vec3(2.2)) * muster, ton.a);
	}

	if (zeige_zonen) {
		int zone = int(round(texelFetch(zonenkarte, clamp(ivec2(round(ort / zelle)), ivec2(0), ivec2(punkte - 1)), 0).r * 255.0));
		if (zone > 0) {
			float streifen = step(0.5, fract((ort.x + ort.y) * 0.5));
			farbe = mix(farbe, zonen_farben[zone], 0.45 + 0.15 * streifen);
		}
	}

	if (pinsel.z > 0.0) {
		vec2 ab = abs(ort - pinsel.xy);
		float e = pinsel.w > 0.5 ? max(ab.x, ab.y) : length(ab);
		float dicke = max(fwidth(e) * 1.6, 0.03);
		float ring = 1.0 - smoothstep(dicke * 0.6, dicke, abs(e - pinsel.z));
		farbe = mix(farbe, pinsel_farbe, e < pinsel.z ? 0.16 : 0.0);
		farbe = mix(farbe, pinsel_farbe, ring);
		EMISSION = pinsel_farbe * ring * 0.6;
	}

	// Randsteine sind glatt.
	vec3 gebeult = normalize(n + beule / summe * (1.0 - stein));
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * gebeult, 0.0)).xyz);
	ALBEDO = farbe;
	ROUGHNESS = rau;
	SPECULAR = 0.25;
}
