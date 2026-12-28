// Wellen am Meer. Dieselbe Rechnung steht in terrain_meer.gd, damit Schwimmer genau auf dem Bild liegen. Wer eines aendert,
// aendert beide.

uniform float meer_takt = 0.0; // Wie viele Wellen seit dem Start am Ufer angekommen sind.
uniform float meer_hoehe = 0.0; // 0: Das Meer liegt still.
uniform float meer_laenge = 9.0;

const float MEER_AUFLAUF = 6.0;
const float MEER_GIPFEL = 1.2;

float meer_versatz(vec2 p) {
	return 0.22 * sin(p.x * 0.11 + p.y * 0.07 + 1.3) + 0.16 * sin(p.y * 0.13 - p.x * 0.05) + 0.08 * sin(p.x * 0.31 - p.y * 0.27);
}

float meer_staerke(float nummer, vec2 p) {
	return 0.8 + 0.2 * sin(nummer * 2.4 + p.x * 0.05 + p.y * 0.04);
}

float meer_auflauf(vec2 p) {
	float t = meer_takt + meer_versatz(p);
	float u = t - floor(t);
	float steigt = u < 0.3 ? smoothstep(0.0, 0.3, u) : 1.0 - smoothstep(0.3, 1.0, u);
	return meer_hoehe * mix(-0.3, MEER_GIPFEL * meer_staerke(floor(t), p), steigt);
}

// "gischt": wie stark die Welle hier gerade bricht.
float meer_welle(vec2 p, float d, out float gischt) {
	gischt = 0.0;
	float ufer = meer_auflauf(p);
	if (d <= 0.0) {
		return ufer * max(1.0 + d / MEER_AUFLAUF, 0.0);
	}
	float t = meer_takt + d / meer_laenge + meer_versatz(p);
	float nummer = floor(t + 0.5);
	float c = t - nummer;
	float nah = 1.0 - smoothstep(3.0, 14.0, d);
	c = c < 0.0 ? max(c * (1.0 + nah), -0.5) : c;
	float kamm = pow(0.5 + 0.5 * cos(c * 6.28318530718), mix(1.2, 3.0, nah));
	float stark = meer_staerke(nummer, p);
	float brandung = meer_hoehe * (1.0 - smoothstep(6.0, 22.0, d)) * mix(0.55, 1.0, smoothstep(0.0, 3.5, d)) * (stark * kamm - 0.18);
	float k = 6.28318530718 / (meer_laenge * 1.4);
	float duenung = meer_hoehe * 0.45 * smoothstep(7.0, 22.0, d) * (0.6 * sin((p.x * 0.8 + p.y * 0.6) * k - meer_takt * 6.28318530718 * 0.71) + 0.4 * sin((p.x * -0.35 + p.y * 0.94) * k * 1.37 - meer_takt * 6.28318530718 * 0.83));
	// Der Kamm bricht kurz vor dem Ufer, hinter ihm bleibt noch ein Stueck weit Schaum liegen.
	float schweif = c < 0.0 ? smoothstep(-0.16, -0.02, c) : exp(-c * 9.0);
	gischt = schweif * (1.0 - smoothstep(3.5, 8.0, d)) * smoothstep(0.0, 1.5, d) * stark;
	return mix(ufer, brandung, smoothstep(0.5, 4.0, d)) + duenung;
}
