#[compute]
#version 450
// Fluessigkeit aus Teilchen (MLS-MPM): Die Teilchen tragen Masse und Tempo in ein Gitter, dort wirken Druck,
// Schwerkraft und Hindernisse, danach nehmen sie das neue Tempo wieder mit. Alles in Zellen und Sekunden.

layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

struct Teilchen {
	vec4 ort; // w: Restzeit, 0 heisst unbenutzt.
	vec4 tempo; // w: Dichte.
	vec4 c0;
	vec4 c1;
	vec4 c2;
};

struct Quelle {
	vec4 ort; // w: halbe Breite.
	vec4 tempo; // w: Dicke.
	vec4 quer; // w: Teilchen in diesem Schritt.
};

layout(set = 0, binding = 0, std430) restrict buffer Alle { Teilchen teilchen[]; };
layout(set = 0, binding = 1, std430) restrict buffer Gitter { int gitter[]; }; // Masse und Impuls als Festkomma.
layout(set = 0, binding = 2, std430) restrict readonly buffer Boden { float boden[]; };
layout(set = 0, binding = 3, std430) restrict readonly buffer Pegel { float pegel[]; }; // Gemaltes Wasser oder -10000.
layout(set = 0, binding = 4, std430) restrict readonly buffer Quellen { Quelle quelle[8]; };
layout(set = 0, binding = 5, std430) restrict readonly buffer Kugeln { vec4 kugel[16]; }; // Paare aus Ort mit Radius und Tempo.
layout(set = 0, binding = 6, std430) restrict buffer Zaehler { int frei[8]; int lebend; };
layout(set = 0, binding = 7, rgba16f) uniform restrict writeonly image3D bild; // Fuellung, Tempo.
layout(set = 0, binding = 8, std430) restrict writeonly buffer Tropfen { float tropfen[]; }; // Zwoelf Zahlen je Instanz.

layout(push_constant, std430) uniform Werte {
	ivec3 dim;
	int anzahl;
	float dt;
	float zelle;
	int modus;
	int samen;
	int quellen;
	int kugeln;
	float ruhe; // Teilchen je Zelle im Ruhezustand.
	float schall; // Zellen je Sekunde.
	float schwere;
	float zaeh;
	float dauer;
	float tropfen_groesse;
	float zeit; // Dauer aller Schritte dieses Bildes.
	float leer0;
	float leer1;
	float leer2;
} w;

const float FEST = 65536.0;

int nr(ivec3 p) { return ((p.y * w.dim.z + p.z) * w.dim.x + p.x) * 4; }
bool drin(ivec3 p) { return all(greaterThanEqual(p, ivec3(0))) && all(lessThan(p, w.dim)); }

float grund(vec2 p) {
	p = clamp(p, vec2(0.0), vec2(w.dim.xz) - 1.001);
	ivec2 i = ivec2(p);
	vec2 t = p - vec2(i);
	int k = i.y * w.dim.x + i.x;
	return mix(mix(boden[k], boden[k + 1], t.x), mix(boden[k + w.dim.x], boden[k + w.dim.x + 1], t.x), t.y);
}

float spiegel(vec2 p) {
	ivec2 i = clamp(ivec2(p + 0.5), ivec2(0), w.dim.xz - 1);
	return pegel[i.y * w.dim.x + i.x];
}

float zufall(uint n) {
	n = (n ^ 61u) ^ (n >> 16);
	n *= 9u;
	n ^= n >> 4;
	n *= 0x27d4eb2du;
	n ^= n >> 15;
	return float(n) / 4294967295.0;
}

void gewichte(vec3 ort, out ivec3 ecke, out vec3 g[3]) {
	ecke = ivec3(floor(ort)) - 1;
	vec3 d = fract(ort) - 0.5; // Abstand zur Mitte der eigenen Zelle.
	g[0] = 0.5 * (0.5 - d) * (0.5 - d);
	g[1] = 0.75 - d * d;
	g[2] = 0.5 * (0.5 + d) * (0.5 + d);
}

mat3 wirbel(int i) { return mat3(teilchen[i].c0.xyz, teilchen[i].c1.xyz, teilchen[i].c2.xyz); }

void leere(int i) {
	if (i < w.dim.x * w.dim.y * w.dim.z * 4) {
		gitter[i] = 0;
	}
}

void trage_ein(int i) {
	ivec3 ecke;
	vec3 g[3];
	vec3 ort = teilchen[i].ort.xyz;
	gewichte(ort, ecke, g);
	mat3 c = wirbel(i);
	for (int x = 0; x < 3; x++) for (int y = 0; y < 3; y++) for (int z = 0; z < 3; z++) {
		ivec3 p = ecke + ivec3(x, y, z);
		if (!drin(p)) continue;
		float m = g[x].x * g[y].y * g[z].z;
		vec3 v = m * (teilchen[i].tempo.xyz + c * (vec3(p) + 0.5 - ort));
		int k = nr(p);
		atomicAdd(gitter[k], int(m * FEST));
		atomicAdd(gitter[k + 1], int(v.x * FEST / 64.0));
		atomicAdd(gitter[k + 2], int(v.y * FEST / 64.0));
		atomicAdd(gitter[k + 3], int(v.z * FEST / 64.0));
	}
}

void druecke(int i) {
	ivec3 ecke;
	vec3 g[3];
	vec3 ort = teilchen[i].ort.xyz;
	gewichte(ort, ecke, g);
	float dichte = 0.0;
	for (int x = 0; x < 3; x++) for (int y = 0; y < 3; y++) for (int z = 0; z < 3; z++) {
		ivec3 p = ecke + ivec3(x, y, z);
		if (drin(p)) dichte += g[x].x * g[y].y * g[z].z * float(gitter[nr(p)]) / FEST;
	}
	teilchen[i].tempo.w = dichte;
	dichte = max(dichte, 0.05);
	// Wasser laesst sich kaum stauchen, haelt aber auch nur ganz leicht zusammen.
	float q = min(dichte / w.ruhe, 2.5);
	float druck = max(w.ruhe * w.schall * w.schall * 0.5 * (q * q - 1.0), -0.004 * w.ruhe * w.schall * w.schall);
	mat3 c = wirbel(i);
	mat3 kraft = mat3(-druck) + w.zaeh * w.ruhe * (c + transpose(c));
	mat3 schub = -4.0 * w.dt / dichte * kraft;
	for (int x = 0; x < 3; x++) for (int y = 0; y < 3; y++) for (int z = 0; z < 3; z++) {
		ivec3 p = ecke + ivec3(x, y, z);
		if (!drin(p)) continue;
		vec3 v = g[x].x * g[y].y * g[z].z * (schub * (vec3(p) + 0.5 - ort));
		int k = nr(p);
		atomicAdd(gitter[k + 1], int(v.x * FEST / 64.0));
		atomicAdd(gitter[k + 2], int(v.y * FEST / 64.0));
		atomicAdd(gitter[k + 3], int(v.z * FEST / 64.0));
	}
}

ivec3 zelle_von(int i) {
	int y = i / (w.dim.x * w.dim.z);
	i -= y * w.dim.x * w.dim.z;
	return ivec3(i % w.dim.x, y, i / w.dim.x);
}

void bewege_gitter(int i) {
	ivec3 p = zelle_von(i);
	if (!drin(p)) return;
	int k = i * 4;
	if (gitter[k] <= 0) return;
	float m = float(gitter[k]) / FEST;
	vec3 v = vec3(gitter[k + 1], gitter[k + 2], gitter[k + 3]) / FEST * 64.0 / m;
	v.y -= w.schwere * w.dt;
	vec3 ort = vec3(p) + 0.5;
	// Gelaende: hinein geht es nicht, daran entlang schon.
	float h = grund(ort.xz);
	if (ort.y < h + 0.5) {
		vec3 n = normalize(vec3(grund(ort.xz - vec2(1.0, 0.0)) - grund(ort.xz + vec2(1.0, 0.0)), 2.0, grund(ort.xz - vec2(0.0, 1.0)) - grund(ort.xz + vec2(0.0, 1.0))));
		v -= min(dot(v, n), 0.0) * n;
		v *= 0.995;
	}
	// Gemaltes Wasser bremst den Sturz, davon spritzt es zur Seite.
	float s = spiegel(ort.xz);
	if (ort.y < s) {
		// Tiefer drin steht das Wasser: Der Strahl weicht aus und ein Teil springt wieder hoch.
		float hart = clamp((s - ort.y) * 0.5, 0.0, 1.0);
		v.y = mix(v.y, v.y < 0.0 ? -0.14 * v.y : v.y, hart);
		v.xz *= 1.0 - 0.8 * w.dt;
	}
	for (int j = 0; j < w.kugeln; j++) {
		vec4 b = kugel[j * 2];
		vec3 ab = ort - b.xyz;
		float weit = length(ab);
		if (weit < b.w) {
			vec3 n = ab / max(weit, 0.01);
			vec3 r = v - kugel[j * 2 + 1].xyz;
			v -= min(dot(r, n), 0.0) * n;
		}
	}
	float schnell = length(v) * w.dt;
	if (schnell > 0.8) v *= 0.8 / schnell;
	gitter[k + 1] = floatBitsToInt(v.x);
	gitter[k + 2] = floatBitsToInt(v.y);
	gitter[k + 3] = floatBitsToInt(v.z);
}

void bewege(int i) {
	ivec3 ecke;
	vec3 g[3];
	vec3 ort = teilchen[i].ort.xyz;
	gewichte(ort, ecke, g);
	vec3 v = vec3(0.0);
	mat3 c = mat3(0.0);
	for (int x = 0; x < 3; x++) for (int y = 0; y < 3; y++) for (int z = 0; z < 3; z++) {
		ivec3 p = ecke + ivec3(x, y, z);
		if (!drin(p)) continue;
		int k = nr(p);
		if (gitter[k] <= 0) continue;
		vec3 u = g[x].x * g[y].y * g[z].z * vec3(intBitsToFloat(gitter[k + 1]), intBitsToFloat(gitter[k + 2]), intBitsToFloat(gitter[k + 3]));
		vec3 d = vec3(p) + 0.5 - ort;
		v += u;
		c += mat3(u * d.x, u * d.y, u * d.z);
	}
	c *= 4.0;
	ort += v * w.dt;
	float rest = teilchen[i].ort.w - w.dt;
	float h = grund(ort.xz);
	if (ort.y < h + 0.1) {
		ort.y = h + 0.1;
		v.y = max(v.y, 0.0);
	}
	// Im gemalten Wasser geht es nach kurzer Zeit auf.
	if (ort.y < spiegel(ort.xz) + 0.5) {
		rest = min(rest, 0.6) - (ort.y < spiegel(ort.xz) - 2.5 ? w.dt * 3.0 : 0.0);
	}
	if (any(lessThan(ort, vec3(1.5))) || any(greaterThan(ort, vec3(w.dim) - 1.5))) {
		rest = 0.0; // Aus dem Kasten gelaufen.
	}
	teilchen[i].ort = vec4(ort, max(rest, 0.0));
	teilchen[i].tempo.xyz = v;
	teilchen[i].c0.xyz = c[0];
	teilchen[i].c1.xyz = c[1];
	teilchen[i].c2.xyz = c[2];
}

void giesse(int i) {
	if (teilchen[i].ort.w > 0.0) {
		atomicAdd(lebend, 1);
		return;
	}
	for (int j = 0; j < w.quellen; j++) {
		if (frei[j] <= 0) continue;
		int nummer = atomicAdd(frei[j], -1);
		if (nummer <= 0) continue;
		uint n = uint(i) * 7u + uint(w.samen) * 1973u;
		vec4 a = quelle[j].ort;
		vec3 v = quelle[j].tempo.xyz;
		// Gleichmaessig verteilt statt zufaellig: Zu dichte Stellen wuerden sofort auseinanderspritzen.
		vec3 fein = fract(vec3(0.8191725, 0.6710436, 0.5497005) * float(nummer) + vec3(zufall(uint(w.samen)), zufall(uint(w.samen) + 77u), 0.0));
		fein.z = (float(nummer) - 0.5) / quelle[j].quer.w;
		vec3 ort = a.xyz + quelle[j].quer.xyz * a.w * (fein.x * 2.0 - 1.0);
		ort.y += quelle[j].tempo.w * fein.y;
		vec3 quer = cross(normalize(quelle[j].quer.xyz), vec3(0.0, 1.0, 0.0));
		// Je Bild schliesst die neue Scheibe genau an die vorige an.
		ort += length(v) > 0.1 ? v * w.zeit * fein.z : quer * a.w * (fein.z * 2.0 - 1.0);
		if (ort.y < grund(ort.xz) + 0.6) return; // Nicht aus der Boeschung spritzen.
		v += (vec3(zufall(n + 3u), zufall(n + 4u), zufall(n + 5u)) - 0.5) * 0.14 * length(v);
		teilchen[i].ort = vec4(ort, w.dauer * (0.8 + 0.4 * zufall(n + 6u)));
		teilchen[i].tempo = vec4(v, w.ruhe);
		teilchen[i].c0 = vec4(0.0);
		teilchen[i].c1 = vec4(0.0);
		teilchen[i].c2 = vec4(0.0);
		return;
	}
}

void male(int i) {
	ivec3 p = zelle_von(i);
	if (!drin(p)) return;
	int k = i * 4;
	float m = float(gitter[k]) / FEST / w.ruhe;
	vec3 v = gitter[k] > 0 ? vec3(intBitsToFloat(gitter[k + 1]), intBitsToFloat(gitter[k + 2]), intBitsToFloat(gitter[k + 3])) : vec3(0.0);
	imageStore(bild, p, vec4(m, length(v) * w.zelle, v.y * w.zelle, 0.0));
}

// Vereinzelte Teilchen sieht man als Tropfen, der Rest steckt in der Oberflaeche.
void male_tropfen(int i) {
	int k = i * 12;
	float r = 0.0;
	if (teilchen[i].ort.w > 0.0) {
		r = w.tropfen_groesse * (1.0 - smoothstep(0.10, 0.32, teilchen[i].tempo.w / w.ruhe)) * smoothstep(0.0, 0.2, teilchen[i].ort.w) * (0.5 + zufall(uint(i)));
	}
	vec3 v = teilchen[i].tempo.xyz * w.zelle;
	float t = length(v);
	vec3 y = t > 0.1 ? v / t : vec3(0.0, 1.0, 0.0);
	vec3 x = normalize(cross(y, abs(y.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 z = cross(x, y);
	y *= 1.0 + min(t * 0.12, 1.0);
	vec3 o = teilchen[i].ort.xyz * w.zelle;
	for (int a = 0; a < 3; a++) {
		tropfen[k + a * 4] = x[a] * r;
		tropfen[k + a * 4 + 1] = y[a] * r;
		tropfen[k + a * 4 + 2] = z[a] * r;
		tropfen[k + a * 4 + 3] = o[a];
	}
}

void main() {
	int i = int(gl_GlobalInvocationID.x);
	if (w.modus == 0) { leere(i); return; }
	if (w.modus == 3) { bewege_gitter(i); return; }
	if (w.modus == 6) { male(i); return; }
	if (w.modus == 8) {
		if (i < 8) frei[i] = i < w.quellen ? int(quelle[i].quer.w) : 0;
		if (i == 8) lebend = 0;
		return;
	}
	if (i >= w.anzahl) return;
	if (w.modus == 5) { giesse(i); return; }
	if (w.modus == 7) { male_tropfen(i); return; }
	if (teilchen[i].ort.w <= 0.0) return;
	if (w.modus == 1) trage_ein(i);
	else if (w.modus == 2) druecke(i);
	else if (w.modus == 4) bewege(i);
}
