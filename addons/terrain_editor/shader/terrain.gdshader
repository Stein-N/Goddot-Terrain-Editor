shader_type spatial;
// Formt ein flaches Gitter nach der Hoehenkarte und mischt acht eingebaute und sechzehn eigene Boeden.

// terrain_welt.gd setzt hier ein, was die Karte wirklich braucht. Jeder Platz mehr kostet auf der ganzen Karte Zeit.
#define PLAETZE 24
#define HANGKARTE 1
// 1: Alle Bodentexturen liegen in "hangtexturen". Browser und manche Tablets erlauben nur 16 Texturen je Shader.
#define STAPEL 0
// 1: die schlanke Fassung fuer Handys, siehe unten. Sie braucht STAPEL 1.
#define SCHNELL 0
// 0 laesst Pinselkreis, Zonen und Hoehenlinien weg. Das gilt nur fuer die schlanke Fassung im Spiel.
#define ANZEIGEN 1
// Nur schlanke Fassung: 0, wenn die Karte nirgends eingefaerbt ist.
#define TOENUNG 1
// Nur schlanke Fassung: 1 nimmt das Licht des Himmels aus zwei festen Farben, statt es je Bildpunkt nachzuschlagen.
#define LICHTFEST 0
// 1: Am Meer wird der Strand nass, wo Wellen hinkommen. Nur in der vollen Fassung, die Karte dafuer ist eine Textur mehr.
#define MEER 0
#if SCHNELL == 1 && LICHTFEST == 1
render_mode specular_disabled, diffuse_lambert, ambient_light_disabled;
#elif SCHNELL == 1
render_mode specular_disabled, diffuse_lambert;
#endif
#if SCHNELL == 1
#define FILTER filter_linear_mipmap
#else
#define FILTER filter_linear_mipmap_anisotropic
#endif

const float RAND = 0.14; // Haerte der Uebergaenge zwischen zwei Boeden.
const float RAND_FELS = 0.6; // Dasselbe zwischen Fels und dem Boden darunter und darueber.

#include "res://addons/terrain_editor/shader/farbraum.gdshaderinc"

#if MEER == 1
#include "res://addons/terrain_editor/shader/meer.gdshaderinc"
uniform sampler2D feuchte : filter_linear, repeat_disable, hint_default_white; // Wie hoch eine Welle sein muss, um hier anzukommen.
#endif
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
uniform sampler2D rauschen : FILTER, repeat_enable;
#if STAPEL == 0
uniform sampler2D texturen[16] : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform vec3 farben[24] : source_color; // Mittlere Farbe je Boden.
uniform vec3 faktoren[24]; // Zieht die mitgelieferten Texturen auf die eingestellte Farbe.
// Relief: Rot und Gruen sind die Neigung, Blau die Hoehe. Lage -1 heisst glatt.
uniform sampler2DArray relief : FILTER, repeat_enable, hint_default_black;
uniform int relief_lagen[24];
uniform float relief_tiefen[24]; // In Metern.
uniform float relief_staerken[24];
uniform float parallax_weite = 0.0; // 0 schaltet den Parallax-Effekt aus.
// Texturen fuer Abhaenge. Die Karte nennt je Punkt in Rot eine Nummer, 0 ist der Standard. Gruen sagt, wie dicht dort
// gemalter Boden den Fels bedeckt.
#if HANGKARTE == 1
uniform sampler2D hangkarte : filter_nearest, repeat_disable, hint_default_black;
#endif
uniform sampler2DArray hangtexturen : source_color, FILTER, repeat_enable, hint_default_white;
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
#if SCHNELL == 1
// Dasselbe wie "mit_randstein" fuer die Boeden 1 bis 8, so angeordnet wie in boden_a und boden_b.
uniform vec4 randstein_a = vec4(0.0);
uniform vec4 randstein_b = vec4(0.0);
#endif
#if LICHTFEST == 1
uniform vec3 himmel_oben; // Licht des Himmels auf ebenen Boden und auf senkrechte Waende.
uniform vec3 himmel_seite;
#endif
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
uniform vec2 pinsel_halb = vec2(0.0); // Halbe Kantenlaengen einer Flaeche. 0: Es ist ein Pinsel.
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

float lies_hoehe(ivec2 p) {
	return texelFetch(hoehenkarte, clamp(p, ivec2(0), ivec2(punkte - 1)), 0).r;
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
	ort = VERTEX.xz + round((zur_karte * MODEL_MATRIX[3]).xz + float(punkte - 1) * zelle * 0.5);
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

#if ANZEIGEN == 1
// Zonen, Hoehenlinien und Pinselkreis des Editors.
vec3 male_anzeigen(vec3 farbe, vec3 n, out vec3 leuchten) {
	leuchten = vec3(0.0);
	if (zeige_zonen) {
		// Rot ist die Zone, Gruen eine zweite, die darunter liegt.
		ivec2 zonen = ivec2(round(texelFetch(zonenkarte, clamp(ivec2(round(ort / zelle)), ivec2(0), ivec2(punkte - 1)), 0).rg * 255.0));
		int zone = zonen.r;
		if (zone > 0) {
			float streifen = step(0.5, fract((ort.x + ort.y) * 0.5));
			vec3 ton_zone = zonen.g > 0 && streifen > 0.5 ? ins_lineare(zonen_farben[zonen.g]) : ins_lineare(zonen_farben[zone]);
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
		if (pinsel_halb.x > 0.0) {
			// Dieselbe Rechnung wie _innen() in terrain_pinsel.gd.
			vec2 k = ab / pinsel_halb;
			e = pinsel.w > 0.5 ? max(ab.x - pinsel_halb.x, ab.y - pinsel_halb.y) : length(k) * (length(k) - 1.0) / max(length(k / pinsel_halb), 0.0001);
			e += pinsel.z;
		}
		float dicke = max(fwidth(e) * 1.6, 0.03);
		float ring = 1.0 - smoothstep(dicke * 0.6, dicke, abs(e - pinsel.z));
		float flaeche = 0.16;
		if (pinsel_neigung.x > 0.0 || pinsel_neigung.y < 90.0) {
			float grad = degrees(acos(clamp(n.y, 0.0, 1.0)));
			flaeche = grad >= pinsel_neigung.x && grad <= pinsel_neigung.y ? 0.45 : 0.0;
		}
		farbe = mix(farbe, ins_lineare(pinsel_farbe), e < pinsel.z ? flaeche : 0.0);
		farbe = mix(farbe, ins_lineare(pinsel_farbe), ring);
		leuchten = ins_lineare(pinsel_farbe) * ring * 0.6;
	}
	return farbe;
}
#endif

// Klippen sind nur ein, zwei Zellen breit. Die Neigung kommt deshalb aus den Hoehen rund um diesen Punkt und nicht vom
// einzelnen Dreieck, sonst saehe man dessen Zacken an der Grenze zur Wiese. Zwoelf Hoehen genuegen fuer alle Seiten.
// "saum" ist knapp neben einer Klippe 1, auf der Wiese und mitten im Hang 0.
void miss_hang(vec2 p, out float neigung, out float klippe, out float saum) {
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec2 m0 = vec2(lies_hoehe(i), lies_hoehe(i + ivec2(1, 0)));
	vec2 m1 = vec2(lies_hoehe(i + ivec2(0, 1)), lies_hoehe(i + ivec2(1, 1)));
	vec2 l = vec2(lies_hoehe(i + ivec2(-1, 0)), lies_hoehe(i + ivec2(-1, 1)));
	vec2 r = vec2(lies_hoehe(i + ivec2(2, 0)), lies_hoehe(i + ivec2(2, 1)));
	vec2 o = vec2(lies_hoehe(i + ivec2(0, -1)), lies_hoehe(i + ivec2(1, -1)));
	vec2 u = vec2(lies_hoehe(i + ivec2(0, 2)), lies_hoehe(i + ivec2(1, 2)));
#else
	// Dieselben Hoehen, je vier auf einmal gelesen.
	vec2 ecke = vec2(i) / float(punkte);
	float weiter = 2.0 / float(punkte);
	vec4 lo = textureGather(hoehenkarte, ecke);
	vec4 ro = textureGather(hoehenkarte, ecke + vec2(weiter, 0.0));
	vec4 lu = textureGather(hoehenkarte, ecke + vec2(0.0, weiter));
	vec4 ru = textureGather(hoehenkarte, ecke + vec2(weiter));
	vec2 m0 = vec2(lo.y, ro.x);
	vec2 m1 = vec2(lu.z, ru.w);
	vec2 l = vec2(lo.x, lu.w);
	vec2 r = vec2(ro.y, ru.z);
	vec2 o = vec2(lo.z, ro.w);
	vec2 u = vec2(lu.y, ru.x);
#endif
	float hier = mix(mix(m0.x, m0.y, f.x), mix(m1.x, m1.y, f.x), f.y);
	vec4 rundum = vec4(
			mix(mix(l.x, m0.x, f.x), mix(l.y, m1.x, f.x), f.y), mix(mix(m0.y, r.x, f.x), mix(m1.y, r.y, f.x), f.y),
			mix(mix(o.x, o.y, f.x), mix(m0.x, m0.y, f.x), f.y), mix(mix(m1.x, m1.y, f.x), mix(u.x, u.y, f.x), f.y)) - hier;
	// Knapp neben hohen Klippen zaehlt die steilere Seite: Der Fels greift ueber die Kante und deckt ihre Knicke zu.
	vec2 steilste = max(abs(rundum.xz), abs(rundum.yw)) / zelle;
	vec2 mitte = (rundum.xz - rundum.yw) / (2.0 * zelle);
	klippe = 1.0 / sqrt(1.0 + dot(steilste, steilste));
	neigung = 1.0 / sqrt(1.0 + dot(mitte, mitte));
	saum = smoothstep(0.1, 0.9, length(steilste) - length(mitte));
}

#if HANGKARTE == 1
// Wie dicht gemalter Boden den Fels bedeckt, weich zwischen den Rasterpunkten.
float lies_deckung(vec2 p) {
	ivec2 i = clamp(ivec2(floor(p)), ivec2(0), ivec2(punkte - 2));
	vec2 f = clamp(p - vec2(i), 0.0, 1.0);
	return mix(mix(texelFetch(hangkarte, i, 0).g, texelFetch(hangkarte, i + ivec2(1, 0), 0).g, f.x),
			mix(texelFetch(hangkarte, i + ivec2(0, 1), 0).g, texelFetch(hangkarte, i + ivec2(1, 1), 0).g, f.x), f.y);
}
#endif

// Wie stark Fels von der Seite, von oben und von vorn aufgetragen wird, meist zaehlt nur eine Richtung.
// Die Normale ist zwischen Klippe und Wiese gemittelt, an steilen Stellen zaehlt die Richtung von oben darum weniger.
vec3 fels_seiten(vec3 n) {
	vec3 seiten = pow(abs(normalize(n * vec3(1.0, mix(1.0, 0.45, smoothstep(0.92, 0.75, n.y)), 1.0))), vec3(4.0));
	seiten = max(seiten / (seiten.x + seiten.y + seiten.z) - 0.15, 0.0);
	return seiten / (seiten.x + seiten.y + seiten.z);
}

#if SCHNELL == 0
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
		return ins_lineare(hang_farben[art]);
	}
	return lage < 0 ? ins_lineare(lies_textur(3, uv, dx, dy).rgb) * faktoren[3] : ins_lineare(textureGrad(hangtexturen, vec3(uv, float(lage)), dx, dy).rgb);
}

// Wie weit der Fels an dieser Stelle vorsteht, gelesen auf der Wand selbst. Danach richtet sich, wo Gras ihn bedeckt.
float lies_fels_hoehe(int lage, vec3 p, vec3 seiten, vec3 ddx, vec3 ddy) {
	float h = 0.0;
	if (seiten.y > 0.0) {
		h += textureGrad(relief, vec3(p.xz, float(lage)), ddx.xz, ddy.xz).b * seiten.y;
	}
	if (seiten.x > 0.0) {
		h += textureGrad(relief, vec3(p.zy, float(lage)), ddx.zy, ddy.zy).b * seiten.x;
	}
	if (seiten.z > 0.0) {
		h += textureGrad(relief, vec3(p.xy, float(lage)), ddx.xy, ddy.xy).b * seiten.z;
	}
	return h;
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
	float neigung = n.y;
	float klippe = n.y;
	float saum = 0.0;
	if (n.y < 0.985) {
		miss_hang(ort / zelle, neigung, klippe, saum);
	}
	float unruhe = (mittel - 0.5) * 0.12;
	// An den Kanten waechst das Gras ein Stueck in den Fels, und einzelne Steine liegen davor.
	float steil = smoothstep(fels_ab + 0.05, fels_ab - mix(0.05, 0.16, saum), neigung + unruhe);
	steil = max(steil, smoothstep(0.50, mix(0.40, 0.34, saum), klippe + unruhe));
	steil = fels_ab > 0.0 ? max(steil, saum * smoothstep(0.25, 0.75, fein * 0.6 + mittel * 0.4) * 0.45) : 0.0;
	float deckt = 0.0;
#if HANGKARTE == 1
	if (steil > 0.0) {
		deckt = lies_deckung(ort / zelle);
		steil *= 1.0 - deckt;
	}
#endif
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
	vec3 fels_farbe = mix(hang_lagen[fels_a] == -1 ? ins_lineare(farben[3]) : ins_lineare(hang_farben[fels_a]), hang_lagen[fels_b] == -1 ? ins_lineare(farben[3]) : ins_lineare(hang_farben[fels_b]), fels_anteil);

	// Fels wird aus drei Richtungen aufgetragen, damit er an Klippen nicht verzerrt.
	vec3 seiten = fels_seiten(n);
	vec3 ddx = dFdx(vec3(ort.x, hoehe, ort.y));
	vec3 ddy = dFdy(vec3(ort.x, hoehe, ort.y));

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
			hoch[3] = mix(hoch[3], lies_fels_hoehe(hang_relief_lagen[fels_a], vec3(weltort.x, -hoehe, weltort.y) / g, seiten, ddx * vec3(1.0, -1.0, 1.0) / g, ddy * vec3(1.0, -1.0, 1.0) / g), 0.7);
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
		vec3 f = ins_lineare(farben[i]);
		float r = i >= 5 && i <= 6 ? 0.86 : 0.95;
		vec3 grund = ins_lineare(farben[i]);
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
			f = ins_lineare(lies_textur(i, uv_oben, dx / g, dy / g).rgb);
			if (lage >= 0) {
				vec2 o = textureGrad(relief, vec3(uv_oben, float(lage)), dx / g, dy / g).rg * 2.0 - 1.0;
				neigung = vec3(o.x, 0.0, -o.y);
			}
			if (deckt > 0.0 && seiten.y < 0.95) {
				// Auf einen Abhang gemalt: Von oben aufgetragen zoege sich die Textur in Streifen die Wand hinab.
				f *= seiten.y;
				neigung *= seiten.y;
				if (seiten.x > 0.0) {
					f += ins_lineare(lies_textur(i, vec2(weltort.y, -hoehe) / g, ddx.zy * vec2(1.0, -1.0) / g, ddy.zy * vec2(1.0, -1.0) / g).rgb) * seiten.x;
				}
				if (seiten.z > 0.0) {
					f += ins_lineare(lies_textur(i, vec2(weltort.x, -hoehe) / g, ddx.xy * vec2(1.0, -1.0) / g, ddy.xy * vec2(1.0, -1.0) / g).rgb) * seiten.z;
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

	vec3 leuchten;
	farbe = male_anzeigen(farbe, n, leuchten);
	EMISSION = fuers_bild(leuchten);

	// Randsteine sind glatt.
	vec3 gebeult = normalize(n + beule / summe * (1.0 - stein));
#if MEER == 1
	float glatt = 0.0;
	float noetig = texture(feuchte, uv).r * 2.0;
	if (noetig < 1.9 && meer_hoehe > 0.0) {
		// Wo die letzte Welle war, ist der Sand dunkel und trocknet, bis die naechste kommt.
		float t = meer_takt + meer_versatz(weltort);
		float u = t - floor(t);
		float weich = 0.03 + (fein - 0.5) * 0.05;
		float jetzt = 1.0 - smoothstep(-weich, weich, noetig - meer_auflauf(weltort));
		float diese = 1.0 - smoothstep(-weich, weich, noetig - meer_hoehe * MEER_GIPFEL * meer_staerke(floor(t), weltort));
		float letzte = 1.0 - smoothstep(-weich, weich, noetig - meer_hoehe * MEER_GIPFEL * meer_staerke(floor(t) - 1.0, weltort));
		glatt = max(jetzt, max(letzte * mix(0.45, 0.0, u), u < 0.3 ? 0.0 : diese * mix(1.0, 0.45, (u - 0.3) / 0.7)));
		farbe *= mix(1.0, 0.42, glatt);
		gebeult = normalize(mix(gebeult, n, glatt * 0.6));
	}
	rau = mix(rau, 0.42, glatt);
#endif
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * gebeult, 0.0)).xyz);
	ALBEDO = fuers_bild(farbe);
	ROUGHNESS = rau;
	SPECULAR = 0.25;
}

#else

// Fuer Handys: dasselbe Bild mit einem Bruchteil der Arbeit. Hoechstens zwei Boeden je Bildpunkt, eine Hangtextur, kein
// Parallax. Felder wie float w[PLAETZE] meidet dieser Teil ganz: Handys legen sie im
// Hauptspeicher ab, allein das machte den Boden um ein Vielfaches langsamer.

const float RELIEF_VON = 14.0; // In dieser Entfernung in Metern blendet das Relief aus.
const float RELIEF_BIS = 22.0;
const float RELIEF_AB = 0.029; // Flacheres faellt weg: Gras, Erde und Asphalt sehen ohne fast gleich aus, Pflaster nicht.

// Mipmap-Stufe je Bild in "hangtexturen" (1024 Bildpunkte breit), das Relief ist halb so gross und liegt eine darunter.
// Handys lesen mit fertiger Stufe deutlich schneller als mit textureGrad().
float stufe_fuer(vec2 dx, vec2 dy) {
	return 0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 1e-12)) + 10.0;
}

// Merkt sich die beiden staerksten Boeden.
void nimm(int i, float anteil, inout ivec2 nr, inout vec2 w) {
	if (anteil > w.x) {
		nr = ivec2(i, nr.x);
		w = vec2(anteil, w.x);
	} else if (anteil > w.y) {
		nr.y = i;
		w.y = anteil;
	}
}

float unebenheit(int i, float mittel, float fein) {
	if (i >= 8) {
		return lose[i] ? 1.0 - fein : 0.5;
	}
	return i == 0 ? fein : (i == 1 ? 1.0 - mittel : (i == 2 || i == 4 ? mittel : (i == 3 || i == 7 ? 1.0 - fein : 0.5)));
}

// Farbe eines Bodens. "neigung" und "hoch" kommen aus dem Relief, "nah" blendet es aus.
vec3 hole_boden(int i, vec2 weltort, vec2 dx, vec2 dy, float mittel, float fein, float nah, out vec3 neigung, inout float hoch) {
	neigung = vec3(0.0);
	if (!mit_textur[i]) {
		return ins_lineare(farben[i]) * mix(0.85, 1.14, mittel) * mix(0.92, 1.07, fein);
	}
	float g = 1.0 / textur_groessen[i];
	float stufe = stufe_fuer(dx * g, dy * g);
	int lage = relief_lagen[i];
	if (lage >= 0 && nah > 0.0 && relief_tiefen[i] >= RELIEF_AB) {
		vec3 r = textureLod(relief, vec3(weltort * g, float(lage)), stufe - 1.0).rgb;
		neigung = vec3(r.r * 2.0 - 1.0, 0.0, 1.0 - r.g * 2.0) * relief_staerken[i] * nah;
		hoch = mix(hoch, r.b, 0.7 * nah);
	}
	return ins_lineare(textureLod(hangtexturen, vec3(weltort * g, float(max(boden_lagen[i], 0))), stufe).rgb) * faktoren[i];
}

// Fels aus den Richtungen, die hier wirklich zaehlen, meist ist es nur eine.
vec3 hole_fels(int art, vec3 p, vec3 ddx, vec3 ddy, vec3 n, float nah, out vec3 neigung, inout float hoch) {
	int lage = hang_lagen[art];
	int tiefe = nah > 0.0 ? hang_relief_lagen[art] : -1;
	float g = 1.0 / (lage == -1 ? textur_groessen[3] : hang_kacheln[art]);
	float ebene = float(lage == -1 ? max(boden_lagen[3], 0) : max(lage, 0));
	vec3 seiten = fels_seiten(n);
	vec3 f = vec3(0.0);
	float b = 0.0;
	neigung = vec3(0.0);
	p *= g;
	ddx *= g;
	ddy *= g;
	if (seiten.y > 0.0) {
		float stufe = stufe_fuer(ddx.xz, ddy.xz);
		f += ins_lineare(textureLod(hangtexturen, vec3(p.xz, ebene), stufe).rgb) * seiten.y;
		if (tiefe >= 0) {
			vec3 r = textureLod(relief, vec3(p.xz, float(tiefe)), stufe - 1.0).rgb;
			neigung += vec3(r.r * 2.0 - 1.0, 0.0, 1.0 - r.g * 2.0) * seiten.y;
			b += r.b * seiten.y;
		}
	}
	if (seiten.x > 0.0) {
		float stufe = stufe_fuer(ddx.zy, ddy.zy);
		f += ins_lineare(textureLod(hangtexturen, vec3(p.zy, ebene), stufe).rgb) * seiten.x;
		if (tiefe >= 0) {
			vec3 r = textureLod(relief, vec3(p.zy, float(tiefe)), stufe - 1.0).rgb;
			neigung += vec3(0.0, r.g * 2.0 - 1.0, r.r * 2.0 - 1.0) * seiten.x;
			b += r.b * seiten.x;
		}
	}
	if (seiten.z > 0.0) {
		float stufe = stufe_fuer(ddx.xy, ddy.xy);
		f += ins_lineare(textureLod(hangtexturen, vec3(p.xy, ebene), stufe).rgb) * seiten.z;
		if (tiefe >= 0) {
			vec3 r = textureLod(relief, vec3(p.xy, float(tiefe)), stufe - 1.0).rgb;
			neigung += vec3(r.r * 2.0 - 1.0, r.g * 2.0 - 1.0, 0.0) * seiten.z;
			b += r.b * seiten.z;
		}
	}
	if (tiefe >= 0) {
		neigung *= hang_relief_staerken[art] * nah;
		hoch = mix(hoch, b, 0.7 * nah);
	}
	return lage == -2 ? ins_lineare(hang_farben[art]) : f * (lage == -1 ? faktoren[3] : vec3(1.0));
}

void fragment() {
	vec2 uv = (ort / zelle + 0.5) / float(punkte);
	vec2 weltort = ort + versatz;
	vec3 n = normalize(steigung);
	float grob = texture(rauschen, weltort * 0.013).r;
	float mittel = texture(rauschen, weltort * 0.071).r;
	float fein = texture(rauschen, weltort * 0.37).r;
	vec3 lage = vec3(ort.x, hoehe, ort.y);
	vec3 ddx = dFdx(lage);
	vec3 ddy = dFdy(lage);

	// Steile Haenge werden zu Fels.
	float neigung = n.y;
	float klippe = n.y;
	float saum = 0.0;
	if (n.y < 0.985) {
		miss_hang(ort / zelle, neigung, klippe, saum);
	}
	float unruhe = (mittel - 0.5) * 0.12;
	float steil = smoothstep(fels_ab + 0.05, fels_ab - mix(0.05, 0.16, saum), neigung + unruhe);
	steil = max(steil, smoothstep(0.50, mix(0.40, 0.34, saum), klippe + unruhe));
	steil = fels_ab > 0.0 ? max(steil, saum * smoothstep(0.25, 0.75, fein * 0.6 + mittel * 0.4) * 0.45) : 0.0;
	float deckt = 0.0;
#if HANGKARTE == 1
	if (steil > 0.0) {
		deckt = lies_deckung(ort / zelle);
		steil *= 1.0 - deckt;
	}
#endif
	float mischt = smoothstep(0.0, 0.25, steil) * smoothstep(1.0, 0.75, steil);

	vec4 a = texture(boden_a, uv);
	vec4 b = texture(boden_b, uv);
	ivec2 nr = ivec2(0);
	vec2 w = vec2(0.0);
	float belegt = dot(a, vec4(1.0)) + dot(b.rgb, vec3(1.0)); // Die acht mitgelieferten Boeden gibt es immer.
	float weg = dot(a, randstein_a) + dot(b, randstein_b);
	float rest = 1.0 - steil;
	nimm(1, a.r, nr, w);
	nimm(2, a.g, nr, w);
	nimm(4, a.a, nr, w);
	nimm(5, b.r, nr, w);
	nimm(6, b.g, nr, w);
	nimm(7, b.b, nr, w);
#if PLAETZE > 8
	vec4 c = texture(boden_c, uv);
	vec4 d = texture(boden_d, uv);
	vec4 e = mit_boden_mehr ? texture(boden_mehr, vec3(uv, 0.0)) : vec4(0.0);
	vec4 f = mit_boden_mehr ? texture(boden_mehr, vec3(uv, 1.0)) : vec4(0.0);
	// Meist liegt hier keiner von ihnen, dann lohnt es nicht, sie einzeln durchzugehen.
	bool weitere = dot(c + d + e + f, vec4(1.0)) > 0.0;
	for (int i = 8; i < PLAETZE && weitere; i++) {
		int k = quellen[i] - 8;
		if (k >= 0 && vorhanden[i]) {
			vec4 vier = k < 4 ? c : (k < 8 ? d : (k < 12 ? e : f));
			float anteil = dot(vier, vec4(equal(ivec4(k % 4), ivec4(0, 1, 2, 3))));
			belegt += anteil;
			weg += mit_randstein[i] ? anteil : 0.0;
			nimm(i, anteil, nr, w);
		}
	}
#endif
	nimm(0, max(0.0, 1.0 - belegt), nr, w);
	w *= rest;
	// Fels zaehlt auch, wo ihn nur die Neigung hervorbringt.
	float fels = a.b * rest + steil;
	if (fels > w.x) {
		nr = ivec2(3, nr.x);
		w = vec2(fels, w.x);
	} else if (fels > w.y) {
		nr.y = 3;
		w.y = fels;
	}

	float rand = mix(RAND, RAND_FELS, mischt);
	vec2 hub = mix(0.35, 0.8, mischt) * min(w * 4.0, 1.0);
	// Kommt der zweite Boden hier auf keinen Fall durch, wird er gar nicht erst gelesen.
	bool zwei = w.y > 0.0 && w.y + hub.y * 0.5 + rand > w.x - hub.x * 0.5;
	float nah = 1.0 - smoothstep(RELIEF_VON, RELIEF_BIS, length(VERTEX));
	vec2 hoch = vec2(unebenheit(nr.x, mittel, fein), unebenheit(nr.y, mittel, fein));

	vec3 fels_farbe = vec3(0.0);
	vec3 fels_grund = vec3(0.0);
	vec3 fels_beule = vec3(0.0);
	float fels_hoch = 1.0 - fein;
	if (nr.x == 3 || (zwei && nr.y == 3)) {
		int art = 0;
#if HANGKARTE == 1
		// Das Rauschen franst die Grenze zwischen zwei Hangtexturen aus.
		vec2 p = ort / zelle + (vec2(mittel, fein) - 0.5) * 4.0;
		art = int(round(texelFetch(hangkarte, clamp(ivec2(round(p)), ivec2(0), ivec2(punkte - 1)), 0).r * 255.0));
#endif
		fels_farbe = hole_fels(art, vec3(weltort.x, -hoehe, weltort.y), ddx * vec3(1.0, -1.0, 1.0), ddy * vec3(1.0, -1.0, 1.0), n, nah, fels_beule, fels_hoch);
		fels_grund = hang_lagen[art] == -1 ? ins_lineare(farben[3]) : ins_lineare(hang_farben[art]);
	}
	// Auf einen Abhang gemalter Boden liegt auf der Wand, nicht von oben, sonst zoege sich seine Textur in Streifen hinab.
	vec2 flach = weltort;
	vec2 flach_dx = ddx.xz;
	vec2 flach_dy = ddy.xz;
	if (deckt > 0.0) {
		vec3 seiten = fels_seiten(n);
		if (max(seiten.x, seiten.z) > seiten.y) {
			bool von_x = seiten.x > seiten.z;
			flach = vec2(von_x ? weltort.y : weltort.x, -hoehe);
			flach_dx = vec2(von_x ? ddx.z : ddx.x, -ddx.y);
			flach_dy = vec2(von_x ? ddy.z : ddy.x, -ddy.y);
		}
	}
	vec3 farbe = fels_farbe;
	vec3 grund = fels_grund;
	vec3 beule = fels_beule;
	if (nr.x == 3) {
		hoch.x = fels_hoch;
	} else {
		farbe = hole_boden(nr.x, flach, flach_dx, flach_dy, mittel, fein, nah, beule, hoch.x);
		grund = ins_lineare(farben[nr.x]);
	}
	if (zwei) {
		vec3 farbe_b = fels_farbe;
		vec3 grund_b = fels_grund;
		vec3 beule_b = fels_beule;
		if (nr.y == 3) {
			hoch.y = fels_hoch;
		} else {
			farbe_b = hole_boden(nr.y, flach, flach_dx, flach_dy, mittel, fein, nah, beule_b, hoch.y);
			grund_b = ins_lineare(farben[nr.y]);
		}
		vec2 h = w + (hoch - 0.5) * hub;
		h = max(h - max(h.x, h.y) + rand, 0.0);
		float anteil = h.y / (h.x + h.y);
		farbe = mix(farbe, farbe_b, anteil);
		grund = mix(grund, grund_b, anteil);
		beule = mix(beule, beule_b, anteil);
	}
	farbe *= mix(0.90, 1.09, smoothstep(0.3, 0.7, grob));

	float stein = smoothstep(0.49, 0.52, weg) * (1.0 - smoothstep(0.64, 0.67, weg)) * rest;
	farbe = mix(farbe, vec3(0.42, 0.37, 0.29) * mix(0.88, 1.1, fein), stein);
#if TOENUNG == 1
	vec4 ton = texture(toenung, uv);
	if (ton.a > 0.004) {
		const vec3 HELL = vec3(0.2126, 0.7152, 0.0722);
		float muster = clamp(dot(farbe, HELL) / max(dot(grund, HELL), 0.01), 0.4, 1.7);
		farbe = mix(farbe, pow(ton.rgb / ton.a, vec3(2.2)) * muster, ton.a);
	}
#endif
#if ANZEIGEN == 1
	vec3 leuchten;
	farbe = male_anzeigen(farbe, n, leuchten);
	EMISSION = fuers_bild(leuchten);
#endif
	vec3 gebeult = mat3(MODEL_MATRIX) * normalize(n + beule * (1.0 - stein));
#if LICHTFEST == 1
	// 0.018 ist der schwache Glanz des Himmels, den Godot auf ganz rauen Flaechen sonst selbst dazurechnet.
	EMISSION = (farbe + 0.018) * mix(himmel_seite, himmel_oben, clamp(gebeult.y, 0.0, 1.0));
#endif
	NORMAL = normalize((VIEW_MATRIX * vec4(gebeult, 0.0)).xyz);
	ALBEDO = fuers_bild(farbe);
	ROUGHNESS = 1.0;
}
#endif
