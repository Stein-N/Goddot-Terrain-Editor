shader_type spatial;
// Writes depth so that a waterfall behind or below the surface does not show through.
render_mode blend_mix, depth_draw_always, cull_back;
// Water: light where shallow, dark where deep, foam at the shore. The depth is in UV.x, the gradient in UV2.
// CUSTOM0: xy path and z proximity (0 to 1) to the waterfall downstream, w foam before the edge.
// CUSTOM1: xy path and z proximity to the waterfall plunging in here. CUSTOM2: xy current in m/s, z strength of the
// sea waves, 0 on rivers and lakes, w 1 for the clear water of a pond. On the sea UV.y is the distance to the shore and the normal points diagonally out to sea.

#include "water_shared.gdshaderinc"
#include "sea.gdshaderinc"

varying vec2 pos;
varying vec4 before;
varying vec4 afterwards;
varying vec2 river;
varying float mirror;
varying vec3 sea; // xy slope of the wave, z how strongly it breaks.
varying vec2 beach; // x distance to the shore, y strength of the waves.
varying float clear; // 1: a pond whose bed is visible.

const vec3 POND_COLOR = vec3(0.03, 0.09, 0.075);

// Ripples around characters: position x, z, age in seconds, strength. See terrain_waves.gd.
uniform vec4 rings[64];
uniform float ring_heights[64];
uniform vec4 ring_circle = vec4(0.0); // Center, radius and count. Nothing is calculated outside of it.

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pos = world.xz;
	mirror = world.y;
	river = mat2(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz) * CUSTOM2.xy;
	before = CUSTOM0;
	afterwards = CUSTOM1;
	sea = vec3(0.0);
	beach = vec2(UV.y, CUSTOM2.z);
	clear = CUSTOM2.w;
	if (CUSTOM2.z > 0.0) {
		vec2 beyond = mat2(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz) * NORMAL.xz;
		NORMAL = vec3(0.0, 1.0, 0.0);
		if (sea_height > 0.0) {
			const float S = 0.3;
			float spray;
			float ignored;
			float here = sea_wave(pos, UV.y, spray);
			if (UV.y > 0.0) {
				sea.xy = (sea_wave(pos, UV.y + S, ignored) - here) / S * beyond;
				sea.x += (sea_wave(pos + vec2(S, 0.0), UV.y, ignored) - here) / S;
				sea.y += (sea_wave(pos + vec2(0.0, S), UV.y, ignored) - here) / S;
			}
			sea *= CUSTOM2.z;
			sea.z = spray * CUSTOM2.z;
			VERTEX.y += here * CUSTOM2.z;
			UV.x += here * CUSTOM2.z; // The depth rises along with it, so the waterline moves by itself.
		}
	}
}

// Lets the current pull at the pattern only briefly each time and then cross-fades, otherwise it would tear apart over time.
float moved(vec2 p, vec2 current) {
	if (current == vec2(0.0)) {
		return waves(p, vec2(0.0));
	}
	float a = fract(TIME * 0.2);
	float b = fract(TIME * 0.2 + 0.5);
	return mix(waves(p, current * (a - 0.5) * 5.0), waves(p + 7.3, current * (b - 0.5) * 5.0), abs(a * 2.0 - 1.0));
}

// Rapids: The noise is smeared in the direction of flow, which creates strands that also follow bends.
// The distance per pass stays short: The direction is stored coarsely, over long distances the pattern frays.
float fast_items(vec2 p, vec2 direction, float tempo, float step_height) {
	float sum_total = 0.0;
	for (int phase = 0; phase < 2; phase++) {
		float t = fract(TIME * 1.3 + float(phase) * 0.5);
		vec2 q = p - direction * tempo * (t - 0.5) / 1.3 + vec2(7.3, 3.1) * float(phase);
		float here = 0.0;
		for (int k = 0; k < 9; k++) { // Dense enough, otherwise you see single dots instead of strands.
			here += textureLod(noise, (q + direction * (float(k) - 4.0) * 0.22) * 0.19, step_height).r;
		}
		sum_total += here / 9.0 * (1.0 - abs(t * 2.0 - 1.0));
	}
	return (sum_total - 0.5) * 2.6 + 0.5;
}

// Sum of all ripples: xy slope, z height. They run outwards, getting wider and flatter.
vec3 ring_waves(vec2 p) {
	vec3 sum_total = vec3(0.0);
	if (distance(p, ring_circle.xy) > ring_circle.z) {
		return sum_total;
	}
	for (int i = 0; i < int(ring_circle.w); i++) {
		vec4 r = rings[i];
		vec2 dist = p - r.xy;
		float d = length(dist);
		float wide = 0.18 + r.z * 0.08;
		float x = (d - 0.15 - r.z * 1.15) / wide;
		if (abs(x) > 2.6 || abs(mirror - ring_heights[i]) > 0.4) {
			continue;
		}
		float high = r.w * exp(-x * x * 0.6) * exp(-r.z * 0.9) * (1.0 - smoothstep(2.2, 3.0, r.z)) / sqrt(1.0 + r.z * 1.5);
		sum_total += vec3(dist / max(d, 0.05) * high * -(2.4 * sin(x * 2.4) + 1.2 * x * cos(x * 2.4)), high * cos(x * 2.4));
	}
	return sum_total;
}

void fragment() {
	float depth = UV.x;
	float gradient = length(UV2);
	// Rivers without a stored current at least follow the gradient.
	vec2 current = dot(river, river) > 0.0004 ? river * 0.09 : gradient > 0.004 ? UV2 / gradient * clamp(gradient * 0.8, 0.04, 0.35) : vec2(0.0);
	float w = moved(pos, current);
	float wx = moved(pos + vec2(0.35, 0.0), current);
	float wz = moved(pos + vec2(0.0, 0.35), current);
	float deep = smoothstep(0.0, 1.4, depth);

	// Before the edge the waves are pulled in the direction of flow, in the pool they run away from the impact.
	float pull_move = clamp(before.z, 0.0, 1.0);
	float near = clamp(afterwards.z, 0.0, 1.0);
	float streaks = strands(before.xy);
	float billow = strands(afterwards.xy);
	float pattern = mix(w, (streaks - 0.5) * 1.8, pull_move);
	pattern = mix(pattern, (billow - 0.5) * 1.6, near * 0.8);

	vec3 color = water_color(depth);
	color = mix(color, to_linear(color_flat), near * 0.45);
	// The steeper the river, the more it shoots along in strands.
	float wild = smoothstep(0.08, 0.45, gradient) * (1.0 - near);
	float sprints = 0.5;
	float step_height = log2(max(max(length(dFdx(pos)), length(dFdy(pos))) * 0.19 * float(textureSize(noise, 0).x), 3.0));
	if (wild > 0.0) {
		vec2 direction = dot(river, river) > 0.0004 ? normalize(river) : UV2 / gradient;
		sprints = fast_items(pos, direction, 1.4 + gradient * 3.0, step_height);
		pattern = mix(pattern, (sprints - 0.5) * 1.8, wild);
		color = mix(color, to_linear(color_flat), wild * smoothstep(0.42, 0.62, sprints) * 0.5);
	}
	color *= 1.0 + pattern * 0.22;
	float gloss = smoothstep(0.36, 0.44, w) * 0.22 * (1.0 - pull_move) * (1.0 - near) * (1.0 - wild);

	// Fringe of foam that slowly laps at the shore, and spray in steep places.
	float fringe = 0.13 + 0.05 * sin(TIME * 1.1 + pos.x * 0.4 + pos.y * 0.5) + w * 0.12;
	float foam = 1.0 - smoothstep(fringe - 0.03, fringe + 0.03, depth);
	foam = max(foam, foam_shreds(sprints, wild * 0.5) * 0.85);
	foam = clamp(foam + gloss, 0.0, 1.0);
	foam = max(foam, foam_shreds(streaks, before.w) * 0.8);
	foam = max(foam, foam_shreds(billow * 0.7 + (w * 0.5 + 0.5) * 0.3, pow(near, 2.4) * 0.9));

	if (beach.y > 0.0 && sea_height > 0.0) {
		// Broken waves roll in as foam and break up into tips on the beach that recede with the water.
		float flakes = texture(noise, pos * 0.16 + vec2(TIME * 0.02, -TIME * 0.015)).r * 0.6 + texture(noise, pos * 0.41 - vec2(TIME * 0.03, 0.0)).r * 0.4;
		foam = max(foam, foam_shreds(flakes, clamp(sea.z * 1.15, 0.0, 1.0)));
		float tips = (1.0 - smoothstep(0.0, 3.5, beach.x)) * (1.0 - smoothstep(0.02, 0.4, depth)) * beach.y;
		foam = max(foam, foam_shreds(flakes, tips * 0.75) * 0.9);
		// Where it is thin over the sand, the water is almost clear, and light shines through a steep crest.
		color = mix(color, to_linear(color_flat), clamp(length(sea.xy) * 1.4, 0.0, 0.45) * (1.0 - smoothstep(4.0, 16.0, beach.x)));
	}

	vec3 rings_here = ring_circle.w > 0.0 ? ring_waves(pos) : vec3(0.0);
	color *= 1.0 + clamp(rings_here.z, -0.6, 0.8) * 0.45;
	foam = max(foam, smoothstep(0.22, 0.62, rings_here.z + w * 0.26) * 0.8);

	color = mix(color, POND_COLOR, clear * 0.85);
	foam *= 1.0 - clear * 0.55;

	ALBEDO = for_image(mix(color, mix(foam_color(0.6), foam_color(billow), near), foam));
	float covers = mix(max(mix(0.55, 0.93, deep), smoothstep(1.0, 4.0, depth)), mix(0.18, 0.5, smoothstep(0.0, 2.5, depth)), clear);
	ALPHA = mix(covers, 0.97, max(foam, max(pull_move, near) * deep)) * smoothstep(-0.02, 0.03, depth);
	vec3 n = normalize(vec3((w - wx) * 0.6, 1.0, (w - wz) * 0.6));
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), max(max(pull_move, near), wild) * 0.7));
	n = normalize(n - vec3(rings_here.x, 0.0, rings_here.y) * 0.22);
	n = normalize(n - vec3(sea.x, 0.0, sea.y) * 0.9);
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n, 0.0)).xyz, 1.0 - smoothstep(0.1, 0.5, gradient)));
	ROUGHNESS = mix(0.12, 0.8, max(foam, max(pull_move, near) * 0.5));
	SPECULAR = 0.5;
}
