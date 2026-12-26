shader_type spatial;
// Formt ein flaches Gitter nach der Hoehenkarte und mischt acht eingebaute und sechzehn eigene Boeden.

// terrain_welt.gd setzt hier ein, was die Karte wirklich braucht. Jeder Platz mehr kostet auf der ganzen Karte Zeit.
#define PLAETZE 24
#define HANGKARTE 1
// 1: Alle Bodentexturen liegen in "hangtexturen". Browser und manche Tablets erlauben nur 16 Texturen je Shader.
#define STAPEL 0

const float RAND = 0.14; // Haerte der Uebergaenge zwischen zwei Boeden.
const float RAND_FELS = 0.6; // Dasselbe zwischen Fels und dem Boden darunter und darueber.

uniform sampler2D hoehenkarte : filter_nearest, repeat_disable;
uniform sampler2D boden_a : filter_linear, repeat_disable;
uniform sampler2D boden_b : filter_linear, repeat_disable;
#if PLAETZE > 8
uniform sampler2D boden_c : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D boden_d : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2DArray boden_mehr : filter_linear, repeat_disable, hint_default_transparent; // Anteile von 16 bis 23.
uniform bool mit_boden_mehr = false;
#endif
uniform sampler2D toenung : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D rauschen : filter_linear_mipmap_anisotropic, repeat_enable;
#if STAPEL == 0
uniform sampler2D texturen[16] : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform vec3 farben[24] : source_color; // Mittlere Farbe je Boden.
uniform vec3 faktoren[24]; // Zieht die mitgelieferten Texturen auf die eingestellte Farbe.
// Relief: Rot und Gruen sind die Neigung, Blau die Hoehe. Lage -1 heisst glatt.
uniform sampler2DArray relief : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform int relief_lagen[24];
uniform float relief_tiefen[24]; // In Metern.
uniform float relief_staerken[24];
uniform float parallax_weite = 0.0; // 0 schaltet den Parallax-Effekt aus.
// Texturen fuer Abhaenge. Die Karte nennt je Punkt eine Nummer, 0 ist der Standard.
#if HANGKARTE == 1
uniform sampler2D hangkarte : filter_nearest, repeat_disable, hint_default_black;
#endif
uniform sampler2DArray hangtexturen : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
// Welcher eigene Boden auf den Plaetzen ab 8 sitzt. Leere Plaetze gibt es nicht, darum weichen die Nummern ab.
uniform int quellen[24];
uniform int boden_lagen[24]; // Boeden auf Plaetzen ab 16 liegen ebenfalls in "hangtexturen", mit STAPEL alle.
uniform int hang_lagen[33]; // -1 ist der Boden "Fels" aus "texturen", -2 nur Farbe.
uniform vec3 hang_farben[33] : source_color;
uniform float hang_kacheln[33];
uniform int hang_relief_lagen[33];
uniform float hang_relief_tiefen[33];
uniform float hang_relief_staerken[33];
uniform bool mit_textur[24];
uniform float textur_groessen[24];
uniform bool mit_randstein[24];
uniform bool lose[24]; // Ausgefranster statt glatter Rand.
uniform bool vorhanden[24]; // Geloeschte eigene Boeden werden zu Wiese.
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
uniform vec2 pinsel_neigung = vec2(0.0, 90.0); // Nur Boden mit dieser Neigung in Grad wird im Kreis eingefaerbt.

// Abstand der Hoehenlinien im Editor in Metern, 0 blendet sie aus. Jede fuenfte ist kraeftiger.
uniform float hoehenlinien = 0.0;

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
#if STAPEL == 1
	return textureGrad(hangtexturen, vec3(uv, float(max(boden_lagen[i], 0))), dx, dy);
#else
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
		case 15: return textureGrad(texturen[15], uv, dx, dy);
		default: return textureGrad(hangtexturen, vec3(uv, float(max(boden_lagen[i], 0))), dx, dy);
	}
#endif
}

// Sucht entlang des Blicks die Stelle, an der er auf das Relief trifft. "weg" ist der Versatz bei voller Tiefe.
vec2 verschiebe(int lage, vec2 uv, vec2 weg, vec2 dx, vec2 dy) {
	// So viele Schritte, dass keiner mehr als anderthalb Bildpunkte der Reliefkarte (512 breit) weit ist, sonst
	// bekommen steile Stufen Streifen. Bei flachem
	// Relief wie Gras oder Asphalt und dort, wo der Effekt schon ausblendet, genuegen wenige.
	int schritte = clamp(int(ceil(length(weg) * 512.0 / 1.5)), 3, 14);
	float schritt = 1.0 / float(schritte);
	float t = 0.0;
	float tief = 1.0 - textureGrad(relief, vec3(uv, float(lage)), dx, dy).b;
	float davor = tief;
	for (int k = 0; k < schritte && t < tief; k++) {
		davor = tief - t;
		t += schritt;
		tief = 1.0 - textureGrad(relief, vec3(uv - weg * t, float(lage)), dx, dy).b;
	}
	float danach = t - tief;
	return uv - weg * (t - schritt * clamp(danach / max(danach + davor, 0.0001), 0.0, 1.0) * step(0.0001, t));
}

vec3 lies_fels(int art, vec2 uv, vec2 dx, vec2 dy) {
	int lage = hang_lagen[art];
	if (lage == -2) {
		return hang_farben[art];
	}
	return lage < 0 ? lies_textur(3, uv, dx, dy).rgb * faktoren[3] : textureGrad(hangtexturen, vec3(uv, float(lage)), dx, dy).rgb;
}

// Traegt eine Hangtextur aus drei Richtungen auf, damit sie an Klippen nicht verzerrt.
vec3 male_fels(int art, vec2 weltort, float hoch, vec3 seiten, vec3 ddx, vec3 ddy, vec3 blick, float nah, out vec3 neigung) {
	float g = hang_lagen[art] == -1 ? textur_groessen[3] : hang_kacheln[art];
	int lage = hang_relief_lagen[art];
	vec2 uv_oben = weltort / g;
	vec2 uv_x = vec2(weltort.y, -hoch) / g;
	vec2 uv_z = vec2(weltort.x, -hoch) / g;
	vec2 oben_dx = ddx.xz / g;
	vec2 oben_dy = ddy.xz / g;
	vec2 x_dx = ddx.zy * vec2(1.0, -1.0) / g;
	vec2 x_dy = ddy.zy * vec2(1.0, -1.0) / g;
	vec2 z_dx = ddx.xy * vec2(1.0, -1.0) / g;
	vec2 z_dy = ddy.xy * vec2(1.0, -1.0) / g;
	if (lage >= 0 && nah > 0.01) {
		// Bei flachem Blick begrenzen, sonst verschmiert der Effekt.
		float tiefe = hang_relief_tiefen[art] * nah / g;
		if (seiten.y > 0.5) {
			uv_oben = verschiebe(lage, uv_oben, blick.xz / max(abs(blick.y), 0.28) * tiefe, oben_dx, oben_dy);
		} else if (seiten.x > seiten.z) {
			uv_x = verschiebe(lage, uv_x, vec2(blick.z, -blick.y) / max(abs(blick.x), 0.28) * tiefe, x_dx, x_dy);
		} else {
			uv_z = verschiebe(lage, uv_z, vec2(blick.x, -blick.y) / max(abs(blick.z), 0.28) * tiefe, z_dx, z_dy);
		}
	}
	vec3 f = vec3(0.0);
	neigung = vec3(0.0);
	// Richtungen, die kaum etwas beitragen, kosten auch nichts.
	if (seiten.y > 0.01) {
		f += lies_fels(art, uv_oben, oben_dx, oben_dy) * seiten.y;
		if (lage >= 0) {
			vec2 o = textureGrad(relief, vec3(uv_oben, float(lage)), oben_dx, oben_dy).rg * 2.0 - 1.0;
			neigung += vec3(o.x, 0.0, -o.y) * seiten.y;
		}
	}
	if (seiten.x > 0.01) {
		f += lies_fels(art, uv_x, x_dx, x_dy) * seiten.x;
		if (lage >= 0) {
			vec2 x = textureGrad(relief, vec3(uv_x, float(lage)), x_dx, x_dy).rg * 2.0 - 1.0;
			neigung += vec3(0.0, x.y, x.x) * seiten.x;
		}
	}
	if (seiten.z > 0.01) {
		f += lies_fels(art, uv_z, z_dx, z_dy) * seiten.z;
		if (lage >= 0) {
			vec2 z = textureGrad(relief, vec3(uv_z, float(lage)), z_dx, z_dy).rg * 2.0 - 1.0;
			neigung += vec3(z.x, z.y, 0.0) * seiten.z;
		}
	}
	neigung *= hang_relief_staerken[art];
	return f / (seiten.x * step(0.01, seiten.x) + seiten.y * step(0.01, seiten.y) + seiten.z * step(0.01, seiten.z));
}

#if HANGKARTE == 1
// Die zwei wichtigsten Hangtexturen rund um eine Stelle und wie stark die zweite durchkommt.
void waehle_fels(vec2 p, float unruhe, out int erste, out int zweite, out float anteil) {
	ivec2 e = ivec2(floor(p));
	vec2 t = fract(p);
	int arten[4];
	float gewichte[4] = float[]((1.0 - t.x) * (1.0 - t.y), t.x * (1.0 - t.y), (1.0 - t.x) * t.y, t.x * t.y);
	for (int k = 0; k < 4; k++) {
		arten[k] = int(round(texelFetch(hangkarte, clamp(e + ivec2(k % 2, k / 2), ivec2(0), ivec2(punkte - 1)), 0).r * 255.0));
	}
	float a = -1.0;
	float b = 0.0;
	erste = arten[0];
	zweite = arten[0];
	for (int k = 0; k < 4; k++) {
		float summe = 0.0;
		for (int j = 0; j < 4; j++) {
			summe += arten[j] == arten[k] ? gewichte[j] : 0.0;
		}
		if (arten[k] == erste) {
			a = max(a, summe);
		} else if (summe > a) {
			zweite = erste;
			b = a;
			erste = arten[k];
			a = summe;
		} else if (summe > b) {
			zweite = arten[k];
			b = summe;
		}
	}
	// Die Grenze franst aus. Das Vorzeichen haengt an den Nummern, sonst spraenge es dort, wo beide die Rollen tauschen.
	anteil = zweite == erste ? 0.0 : smoothstep(0.38, 0.62, b / max(a + b, 0.001) + unruhe * (erste < zweite ? 1.0 : -1.0));
}
#endif

void fragment() {
	vec2 uv = (ort / zelle + 0.5) / float(punkte);
	vec2 weltort = ort + versatz;
	vec4 a = texture(boden_a, uv);
	vec4 b = texture(boden_b, uv);
	vec3 n = normalize(steigung);
	float grob = texture(rauschen, weltort * 0.013).r;
	float mittel = texture(rauschen, weltort * 0.071).r;
	float fein = texture(rauschen, weltort * 0.37).r;

	float w[PLAETZE];
	w[1] = a.r; w[2] = a.g; w[3] = a.b; w[4] = a.a;
	w[5] = b.r; w[6] = b.g; w[7] = b.b;
#if PLAETZE > 8
	vec4 eigene[4];
	eigene[0] = texture(boden_c, uv);
	eigene[1] = texture(boden_d, uv);
	eigene[2] = mit_boden_mehr ? texture(boden_mehr, vec3(uv, 0.0)) : vec4(0.0);
	eigene[3] = mit_boden_mehr ? texture(boden_mehr, vec3(uv, 1.0)) : vec4(0.0);
	for (int i = 8; i < PLAETZE; i++) {
		int nr = quellen[i] - 8;
		w[i] = nr < 0 ? 0.0 : eigene[nr / 4][nr % 4];
	}
#endif
	float belegt = 0.0;
	float weg = 0.0;
	for (int i = 1; i < PLAETZE; i++) {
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
	for (int i = 0; i < PLAETZE; i++) {
		w[i] *= 1.0 - steil;
	}
	w[3] += steil;

	int fels_a = 0;
	int fels_b = 0;
	float fels_anteil = 0.0;
#if HANGKARTE == 1
	if (w[3] > 0.0) {
		waehle_fels(ort / zelle + (vec2(mittel, texture(rauschen, weltort.yx * 0.083).r) - 0.5) * 6.0, (fein - 0.5) * 0.5, fels_a, fels_b, fels_anteil);
	}
#endif
	vec3 fels_farbe = mix(hang_lagen[fels_a] == -1 ? farben[3] : hang_farben[fels_a], hang_lagen[fels_b] == -1 ? farben[3] : hang_farben[fels_b], fels_anteil);

	// Nur der staerkste Boden setzt sich durch, die Kante franst bei losen Boeden aus.
	int liegen = 0;
	for (int i = 0; i < PLAETZE; i++) {
		liegen += w[i] > 0.0 ? 1 : 0;
	}
	float hoch[PLAETZE];
	hoch[0] = fein; hoch[1] = 1.0 - mittel; hoch[2] = mittel; hoch[3] = 1.0 - fein;
	hoch[4] = mittel; hoch[5] = 0.5; hoch[6] = 0.5; hoch[7] = 1.0 - fein;
	for (int i = 8; i < PLAETZE; i++) {
		hoch[i] = lose[i] ? 1.0 - fein : 0.5;
	}
	for (int i = 0; i < PLAETZE; i++) {
		if (liegen < 2) {
			break; // Liegt nur ein Boden, gibt es nichts zu mischen. Das gilt fuer die meisten Bildpunkte.
		}
		if (i == 3 && w[3] > 0.02 && hang_relief_lagen[fels_a] >= 0) {
			float g = hang_lagen[fels_a] == -1 ? textur_groessen[3] : hang_kacheln[fels_a];
			hoch[3] = mix(hoch[3], texture(relief, vec3(weltort / g, float(hang_relief_lagen[fels_a]))).b, 0.7);
		} else if (w[i] > 0.02 && relief_lagen[i] >= 0 && textur_groessen[i] > 0.0) {
			// Mit echtem Relief waechst Gras aus den Fugen, bevor es die Steine bedeckt.
			hoch[i] = mix(hoch[i], texture(relief, vec3(weltort / textur_groessen[i], float(relief_lagen[i]))).b, 0.7);
		}
	}
	float groesster = 0.0;
	for (int i = 0; i < PLAETZE; i++) {
		hoch[i] = w[i] > 0.0 ? w[i] + (hoch[i] - 0.5) * mix(0.35, 0.8, mischt) * min(w[i] * 4.0, 1.0) : 0.0;
		groesster = max(groesster, hoch[i]);
	}
	float rand = mix(RAND, RAND_FELS, mischt);
	float summe = 0.0;
	for (int i = 0; i < PLAETZE; i++) {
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

	for (int i = 0; i < PLAETZE; i++) {
		if (w[i] <= 0.0) {
			continue;
		}
		vec3 f = farben[i];
		float r = i >= 5 && i <= 6 ? 0.86 : 0.95;
		vec3 grund = farben[i];
		if (i == 3) {
			vec3 neigung;
			f = male_fels(fels_a, weltort, hoehe, seiten, ddx, ddy, blick, nah, neigung);
#if HANGKARTE == 1
			if (fels_anteil > 0.01) {
				vec3 andere;
				f = mix(f, male_fels(fels_b, weltort, hoehe, seiten, ddx, ddy, blick, nah, andere), fels_anteil);
				neigung = mix(neigung, andere, fels_anteil);
			}
#endif
			beule += neigung * w[3];
			grund = fels_farbe;
		} else if (mit_textur[i]) {
			float g = textur_groessen[i];
			int lage = relief_lagen[i];
			vec2 uv_oben = weltort / g;
			if (lage >= 0 && nah > 0.01) {
				float tiefe = relief_tiefen[i] * nah / g;
				// Bei flachem Blick begrenzen, sonst verschmiert der Effekt.
				uv_oben = verschiebe(lage, uv_oben, blick.xz / max(abs(blick.y), 0.28) * tiefe, dx / g, dy / g);
			}
			vec3 neigung = vec3(0.0);
			f = lies_textur(i, uv_oben, dx / g, dy / g).rgb;
			if (lage >= 0) {
				vec2 o = textureGrad(relief, vec3(uv_oben, float(lage)), dx / g, dy / g).rg * 2.0 - 1.0;
				neigung = vec3(o.x, 0.0, -o.y);
			}
			beule += neigung * relief_staerken[i] * w[i];
			f *= faktoren[i];
		} else {
			f *= mix(0.85, 1.14, mittel) * mix(0.92, 1.07, fein);
		}
		// Weite Helligkeitsflecken, damit sich die Kacheln nicht sichtbar wiederholen.
		f *= mix(0.90, 1.09, smoothstep(0.3, 0.7, grob));
		farbe += f * w[i];
		grundfarbe += grund * w[i];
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
		// Rot ist die Zone, Gruen eine zweite, die darunter liegt.
		ivec2 zonen = ivec2(round(texelFetch(zonenkarte, clamp(ivec2(round(ort / zelle)), ivec2(0), ivec2(punkte - 1)), 0).rg * 255.0));
		int zone = zonen.r;
		if (zone > 0) {
			float streifen = step(0.5, fract((ort.x + ort.y) * 0.5));
			vec3 ton_zone = zonen.g > 0 && streifen > 0.5 ? zonen_farben[zonen.g] : zonen_farben[zone];
			farbe = mix(farbe, ton_zone, 0.45 + 0.15 * streifen);
		}
	}

	if (hoehenlinien > 0.0) {
		// 3 cm versetzt, denn Ebenen liegen oft genau auf einer runden Hoehe. Ihr Rand bekaeme sonst Zacken.
		float stufe = (hoehe - 0.03) / hoehenlinien;
		float breit = fwidth(stufe);
		// Auf ganz ebenem Boden gibt es keine Linie, sonst waere ein Plateau auf glatter Hoehe komplett eingefaerbt.
		if (breit > 0.00002) {
			float duenn = 1.0 - smoothstep(0.5, 1.3, abs(fract(stufe + 0.5) - 0.5) / breit);
			float dick = 1.0 - smoothstep(1.0, 2.0, abs(fract(stufe * 0.2 + 0.5) - 0.5) * 5.0 / breit);
			// Wo die Linien zu eng liegen, bleiben nur die kraeftigen und dann gar keine.
			duenn *= 0.45 * (1.0 - smoothstep(0.15, 0.4, breit));
			dick *= 0.8 * (1.0 - smoothstep(0.7, 2.0, breit));
			farbe = mix(farbe, vec3(0.05, 0.03, 0.02), max(duenn, dick));
		}
	}

	if (pinsel.z > 0.0) {
		vec2 ab = abs(ort - pinsel.xy);
		float e = pinsel.w > 0.5 ? max(ab.x, ab.y) : length(ab);
		float dicke = max(fwidth(e) * 1.6, 0.03);
		float ring = 1.0 - smoothstep(dicke * 0.6, dicke, abs(e - pinsel.z));
		float flaeche = 0.16;
		if (pinsel_neigung.x > 0.0 || pinsel_neigung.y < 90.0) {
			float grad = degrees(acos(clamp(n.y, 0.0, 1.0)));
			flaeche = grad >= pinsel_neigung.x && grad <= pinsel_neigung.y ? 0.45 : 0.0;
		}
		farbe = mix(farbe, pinsel_farbe, e < pinsel.z ? flaeche : 0.0);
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
