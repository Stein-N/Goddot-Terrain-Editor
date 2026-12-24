shader_type spatial;
// Formt ein flaches Gitter nach der Hoehenkarte und mischt acht eingebaute und acht eigene Boeden.

const float RAND = 0.14; // Haerte der Uebergaenge zwischen zwei Boeden.

uniform sampler2D hoehenkarte : filter_nearest, repeat_disable;
uniform sampler2D boden_a : filter_linear, repeat_disable;
uniform sampler2D boden_b : filter_linear, repeat_disable;
uniform sampler2D boden_c : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D boden_d : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D toenung : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D rauschen : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D texturen[16] : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 farben[16] : source_color;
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

instance uniform vec2 kachel;
instance uniform bool frei = false; // Fertiges Mesh (Sprungkanten): nur einfaerben, nicht verformen.

varying vec2 ort;
varying float hoehe;
varying vec3 steigung;

float lies_hoehe(ivec2 p) {
	return texelFetch(hoehenkarte, clamp(p, ivec2(0), ivec2(punkte - 1)), 0).r;
}

void vertex() {
	ort = VERTEX.xz + kachel;
	if (frei) {
		hoehe = VERTEX.y;
		steigung = NORMAL;
	} else {
		ivec2 p = ivec2(round(ort / zelle));
		hoehe = lies_hoehe(p);
		vec2 gefaelle = vec2(
				lies_hoehe(p - ivec2(1, 0)) - lies_hoehe(p + ivec2(1, 0)),
				lies_hoehe(p - ivec2(0, 1)) - lies_hoehe(p + ivec2(0, 1)));
		// Am Kartenrand fehlt ein Nachbar, die halbe Strecke zaehlt dort doppelt.
		gefaelle *= vec2(p.x == 0 || p.x == punkte - 1 ? 2.0 : 1.0, p.y == 0 || p.y == punkte - 1 ? 2.0 : 1.0);
		NORMAL = normalize(vec3(gefaelle.x, 2.0 * zelle, gefaelle.y));
		steigung = NORMAL;
		VERTEX.y += hoehe; // Der Rand des Gitters haengt mit y < 0 als Schuerze herab.
	}
}

float zufall(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Versetzte Steine. x: 1 auf dem Stein, 0 in der Fuge; y: Helligkeit des Steins.
vec2 steine(vec2 p, vec2 mass, float fuge) {
	p /= mass;
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 stein = floor(p);
	vec2 rand = (0.5 - abs(fract(p) - 0.5)) * mass;
	float weich = max(fwidth(p.x) * mass.x, 0.004);
	float auf = smoothstep(fuge - weich, fuge + weich, min(rand.x, rand.y));
	// In der Ferne zum Mittelwert ueberblenden, sonst flimmert es.
	float fern = smoothstep(0.05, 0.25, weich);
	return vec2(mix(auf, 0.8, fern), mix(zufall(stein), 0.5, fern));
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
	float steil = smoothstep(fels_ab + 0.05, fels_ab - 0.05, n.y + (mittel - 0.5) * 0.12);
	// Klippen sind nur eine Zelle breit. Dort zaehlt die echte Neigung der Flaeche, sonst ragen Zacken hinein.
	vec3 stelle = vec3(ort.x, hoehe, ort.y);
	float flaeche = abs(normalize(cross(dFdx(stelle), dFdy(stelle))).y);
	steil = fels_ab > 0.0 ? max(steil, smoothstep(0.55, 0.45, flaeche)) : 0.0;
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
	float groesster = 0.0;
	for (int i = 0; i < 16; i++) {
		hoch[i] = w[i] > 0.0 ? w[i] + (hoch[i] - 0.5) * 0.35 * min(w[i] * 4.0, 1.0) : 0.0;
		groesster = max(groesster, hoch[i]);
	}
	float summe = 0.0;
	for (int i = 0; i < 16; i++) {
		w[i] = w[i] > 0.0 ? max(hoch[i] - groesster + RAND, 0.0) : 0.0;
		summe += w[i];
	}

	vec3 farbe = vec3(0.0);
	vec3 grundfarbe = vec3(0.0);
	float rau = 0.0;
	vec2 dx = dFdx(ort);
	vec2 dy = dFdy(ort);
	vec2 pflaster = steine(weltort, vec2(0.56, 0.28), 0.014);
	// Fels von der Seite betrachten, damit das Muster an Klippen nicht verzerrt.
	float schichten = texture(rauschen, vec2((weltort.x + weltort.y) * 0.05, hoehe * 0.22)).r;
	// Von oben gesehen gibt es keine Schichten, nur Flecken.
	schichten = mix(schichten, texture(rauschen, weltort * 0.09).r, smoothstep(0.75, 0.95, n.y));
	float brocken = texture(rauschen, vec2((weltort.x - weltort.y) * 0.19, hoehe * 0.31)).r;

	for (int i = 0; i < 16; i++) {
		if (w[i] <= 0.0) {
			continue;
		}
		vec3 f = farben[i];
		float r = 0.95;
		if (i == 0) {
			f *= mix(0.82, 1.14, smoothstep(0.3, 0.7, grob)) * mix(0.88, 1.10, fein);
			f = mix(f, f * vec3(1.18, 1.06, 0.75), smoothstep(0.55, 0.75, mittel) * 0.5);
		} else if (i == 1) {
			f *= mix(0.80, 1.16, mittel) * mix(0.90, 1.08, fein);
		} else if (i == 2) {
			f *= mix(0.94, 1.05, mittel) * mix(0.96, 1.04, fein);
		} else if (i == 3) {
			f *= mix(0.62, 1.22, smoothstep(0.25, 0.75, schichten)) * mix(0.82, 1.14, brocken);
		} else if (i == 4) {
			f *= mix(0.75, 1.2, mittel) * mix(0.8, 1.15, fein);
		} else if (i == 5) {
			f *= mix(0.86, 1.10, pflaster.y) * mix(0.55, 1.0, pflaster.x) * mix(0.95, 1.05, fein);
			r = 0.85;
		} else if (i == 6) {
			f *= mix(0.92, 1.08, fein) * mix(0.94, 1.06, mittel);
			r = 0.88;
		} else if (i == 7) {
			f *= mix(0.68, 1.28, smoothstep(0.35, 0.65, fein));
		}
		if (mit_textur[i]) {
			vec2 tuv = weltort / textur_groessen[i];
			vec2 tx = dx / textur_groessen[i];
			vec2 ty = dy / textur_groessen[i];
			// Texturfelder duerfen nur mit festem Index gelesen werden.
			vec3 t = vec3(1.0);
			switch (i) {
				case 0: t = textureGrad(texturen[0], tuv, tx, ty).rgb; break;
				case 1: t = textureGrad(texturen[1], tuv, tx, ty).rgb; break;
				case 2: t = textureGrad(texturen[2], tuv, tx, ty).rgb; break;
				case 3: t = textureGrad(texturen[3], tuv, tx, ty).rgb; break;
				case 4: t = textureGrad(texturen[4], tuv, tx, ty).rgb; break;
				case 5: t = textureGrad(texturen[5], tuv, tx, ty).rgb; break;
				case 6: t = textureGrad(texturen[6], tuv, tx, ty).rgb; break;
				case 7: t = textureGrad(texturen[7], tuv, tx, ty).rgb; break;
				case 8: t = textureGrad(texturen[8], tuv, tx, ty).rgb; break;
				case 9: t = textureGrad(texturen[9], tuv, tx, ty).rgb; break;
				case 10: t = textureGrad(texturen[10], tuv, tx, ty).rgb; break;
				case 11: t = textureGrad(texturen[11], tuv, tx, ty).rgb; break;
				case 12: t = textureGrad(texturen[12], tuv, tx, ty).rgb; break;
				case 13: t = textureGrad(texturen[13], tuv, tx, ty).rgb; break;
				case 14: t = textureGrad(texturen[14], tuv, tx, ty).rgb; break;
				default: t = textureGrad(texturen[15], tuv, tx, ty).rgb; break;
			}
			f = t;
		}
		farbe += f * w[i];
		grundfarbe += farben[i] * w[i];
		rau += r * w[i];
	}
	farbe /= summe;
	rau /= summe;

	// Randstein, ab Werk an Pflaster und Asphalt.
	float stein = smoothstep(0.49, 0.52, weg) * (1.0 - smoothstep(0.64, 0.67, weg)) * (1.0 - steil);
	farbe = mix(farbe, vec3(0.34, 0.33, 0.30) * mix(0.85, 1.1, fein), stein);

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

	ALBEDO = farbe;
	ROUGHNESS = rau;
	SPECULAR = 0.25;
}
