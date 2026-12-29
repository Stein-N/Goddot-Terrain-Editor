// Waves on the sea. The same calculation is in terrain_sea.gd so that floating things match the picture exactly. If you change
// one, change both.

uniform float sea_beat = 0.0; // How many waves have reached the shore since the start.
uniform float sea_height = 0.0; // 0: The sea lies still.
uniform float sea_length = 9.0;

const float SEA_RUNOUT = 6.0;
const float SEA_PEAK = 1.2;

float sea_offset(vec2 p) {
	return 0.22 * sin(p.x * 0.11 + p.y * 0.07 + 1.3) + 0.16 * sin(p.y * 0.13 - p.x * 0.05) + 0.08 * sin(p.x * 0.31 - p.y * 0.27);
}

float sea_strength(float number_id, vec2 p) {
	return 0.8 + 0.2 * sin(number_id * 2.4 + p.x * 0.05 + p.y * 0.04);
}

float sea_runout(vec2 p) {
	float t = sea_beat + sea_offset(p);
	float u = t - floor(t);
	float rises = u < 0.3 ? smoothstep(0.0, 0.3, u) : 1.0 - smoothstep(0.3, 1.0, u);
	return sea_height * mix(-0.3, SEA_PEAK * sea_strength(floor(t), p), rises);
}

// "spray": how strongly the wave is breaking here right now.
float sea_wave(vec2 p, float d, out float spray) {
	spray = 0.0;
	float shore = sea_runout(p);
	if (d <= 0.0) {
		return shore * max(1.0 + d / SEA_RUNOUT, 0.0);
	}
	float t = sea_beat + d / sea_length + sea_offset(p);
	float number_id = floor(t + 0.5);
	float c = t - number_id;
	float near = 1.0 - smoothstep(3.0, 14.0, d);
	c = c < 0.0 ? max(c * (1.0 + near), -0.5) : c;
	float crest = pow(0.5 + 0.5 * cos(c * 6.28318530718), mix(1.2, 3.0, near));
	float strong = sea_strength(number_id, p);
	float surf = sea_height * (1.0 - smoothstep(6.0, 22.0, d)) * mix(0.55, 1.0, smoothstep(0.0, 3.5, d)) * (strong * crest - 0.18);
	float k = 6.28318530718 / (sea_length * 1.4);
	float swell = sea_height * 0.45 * smoothstep(7.0, 22.0, d) * (0.6 * sin((p.x * 0.8 + p.y * 0.6) * k - sea_beat * 6.28318530718 * 0.71) + 0.4 * sin((p.x * -0.35 + p.y * 0.94) * k * 1.37 - sea_beat * 6.28318530718 * 0.83));
	// The crest breaks just before the shore, and foam lingers for a stretch behind it.
	float trail = c < 0.0 ? smoothstep(-0.16, -0.02, c) : exp(-c * 9.0);
	spray = trail * (1.0 - smoothstep(3.5, 8.0, d)) * smoothstep(0.0, 1.5, d) * strong;
	return mix(shore, surf, smoothstep(0.5, 4.0, d)) + swell;
}
