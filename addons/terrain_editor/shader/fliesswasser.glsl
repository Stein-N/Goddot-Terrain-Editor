#[compute]
#version 450
// Flachwasser auf einem Raster: Zwischen Nachbarzellen liegen gedachte Rohre, durch die das Wasser
// vom hoeheren zum tieferen Spiegel stroemt. Modus 0 rechnet die Rohre, Modus 1 die Tiefen und das Bild.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0, std430) restrict readonly buffer Boden { float boden[]; };
layout(set = 0, binding = 1, std430) restrict readonly buffer Hindernis { float hindernis[]; };
layout(set = 0, binding = 2, std430) restrict buffer Fluss { vec4 fluss[]; }; // Nach +x, -x, +z, -z in Kubikmetern je Sekunde.
layout(set = 0, binding = 3, std430) restrict buffer Tiefe { float tiefe[]; };
layout(set = 0, binding = 4, std430) restrict readonly buffer Rand { vec4 rand[]; }; // Gemalter Spiegel (oder -10000), Art und Zufluss in Metern je Sekunde.
layout(set = 0, binding = 5, std430) restrict readonly buffer Quellen { vec4 quelle[16]; }; // Zelle x, z, Radius in Zellen, Meter je Sekunde.
layout(set = 0, binding = 6, rgba32f) uniform restrict writeonly image2D bild; // Spiegel, Tiefe, Stroemung x, z.

layout(push_constant, std430) uniform Werte {
	int n;
	int modus;
	int quellen;
	float zelle;
	float dt;
	float versickern;
	float reibung;
	float leer;
} w;

const float G = 9.81;
const ivec2 WEG[4] = ivec2[](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));

bool drin(ivec2 p) { return all(greaterThanEqual(p, ivec2(0))) && all(lessThan(p, ivec2(w.n))); }
int nr(ivec2 p) { return p.y * w.n + p.x; }
float grund(int i) { return max(boden[i], hindernis[i]); }
bool ist_fest(int i) { return rand[i].x > -9999.0; }

void rohre(ivec2 p, int i) {
	float g = grund(i);
	float h = g + tiefe[i];
	vec4 f = vec4(0.0);
	for (int k = 0; k < 4; k++) {
		ivec2 q = p + WEG[k];
		float gn = g; // Am Rand des Bereichs laeuft es frei ab.
		float hn = g;
		if (drin(q)) {
			int j = nr(q);
			gn = grund(j);
			hn = gn + tiefe[j];
		} else if (ist_fest(i)) {
			continue; // Dahinter geht das gemalte Wasser weiter.
		}
		// Durch das Rohr passt nur, was ueber beiden Gruenden steht.
		float hoch = clamp(max(h, hn) - max(g, gn), 0.0, 4.0);
		f[k] = max(0.0, fluss[i][k] * w.reibung + w.dt * G * w.zelle * hoch * (h - hn) / w.zelle);
		if (hoch <= 0.0) {
			f[k] = 0.0;
		}
	}
	// Mehr als drin ist, kann nicht hinaus.
	float raus = (f.x + f.y + f.z + f.w) * w.dt;
	float da = tiefe[i] * w.zelle * w.zelle;
	fluss[i] = raus > da ? f * (da / max(raus, 0.000001)) : f;
}

void tiefen(ivec2 p, int i) {
	float flaeche = w.zelle * w.zelle;
	vec4 raus = fluss[i];
	float rein[4];
	for (int k = 0; k < 4; k++) {
		ivec2 q = p + WEG[k];
		rein[k] = drin(q) ? fluss[nr(q)][k ^ 1] : 0.0;
	}
	float alt = tiefe[i];
	float neu = alt + w.dt * (rein[0] + rein[1] + rein[2] + rein[3] - raus.x - raus.y - raus.z - raus.w) / flaeche;
	for (int k = 0; k < w.quellen; k++) {
		if (distance(vec2(p), quelle[k].xy) <= quelle[k].z) {
			neu += quelle[k].w * w.dt;
		}
	}
	neu = max(neu - w.versickern * w.dt, 0.0);
	if (ist_fest(i)) {
		float soll = max(rand[i].x - grund(i), 0.0);
		if (rand[i].y == 1.0) {
			// Hier stroemt ein gemalter Fluss herein, auch wenn er sich schon staut. Erst weit ueber dem Ufer nicht mehr.
			neu += rand[i].z * w.dt * (1.0 - smoothstep(1.0, 2.0, neu - soll));
		} else if (rand[i].y == 2.0) {
			neu = min(neu, soll); // Hier fliesst er hinaus.
		} else {
			neu = soll; // Stilles Wasser: Der See dahinter gleicht alles aus.
		}
	}
	tiefe[i] = neu;
}

void male(ivec2 p, int i) {
	float d = tiefe[i];
	float g = grund(i);
	vec2 v = vec2(0.0);
	float spiegel = g + d;
	if (d < 0.004) {
		// Trockene Zellen neben Wasser: Die Flaeche laeuft unter dem Boden aus statt in der Luft zu enden.
		float summe = 0.0;
		float zahl = 0.0;
		for (int k = 0; k < 4; k++) {
			ivec2 q = p + WEG[k];
			if (drin(q) && tiefe[nr(q)] >= 0.004) {
				summe += grund(nr(q)) + tiefe[nr(q)];
				zahl += 1.0;
			}
		}
		spiegel = zahl > 0.0 ? min(summe / zahl, g - 0.02) : g - 0.3;
		d = min(d, 0.0);
	} else {
		vec4 raus = fluss[i];
		float von_links = drin(p + WEG[1]) ? fluss[nr(p + WEG[1])].x : raus.x;
		float von_rechts = drin(p + WEG[0]) ? fluss[nr(p + WEG[0])].y : raus.y;
		float von_oben = drin(p + WEG[3]) ? fluss[nr(p + WEG[3])].z : raus.z;
		float von_unten = drin(p + WEG[2]) ? fluss[nr(p + WEG[2])].w : raus.w;
		v = 0.5 * vec2(von_links - raus.y + raus.x - von_rechts, von_oben - raus.w + raus.z - von_unten) / (w.zelle * max(d, 0.05));
		v *= min(1.0, 6.0 / max(length(v), 0.001));
	}
	imageStore(bild, p, vec4(spiegel, d, v));
}

void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy);
	if (!drin(p)) {
		return;
	}
	int i = nr(p);
	if (w.modus == 0) {
		rohre(p, i);
	} else if (w.modus == 1) {
		tiefen(p, i);
	} else {
		male(p, i);
	}
}
