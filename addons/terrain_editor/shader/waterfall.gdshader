shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
// Waterfall as a solid body: It starts as part of the river, arches over the edge, gathers into thick strands
// as it falls, billows at the foot and dives below the surface of the pool. Front and back close up at the edges.
// UV: path of the current, see water_shared. UV2: water depth at the river and height above the pool in meters.
// COLOR: r fade-in over the river, g foam, b how far it has fallen (0 to 1), a distance to the edge.
// CUSTOM0: xy direction across the fall, z thickness in meters, w 1 at the front and -1 at the back.

#include "water_shared.gdshaderinc"

uniform sampler2D depth_image : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 crosswise;
varying vec3 downward;
varying float thick;
varying float rear;

// Bulge at this spot: broad ridges with finer strands on top, all of it moving with the water.
float bead(vec2 track) {
	float t = track.y - TIME;
	float coarse = textureLod(noise, vec2(track.x * 0.19 + 0.2, t * 0.16), 0.0).r;
	float fine = textureLod(noise, vec2(track.x * 0.52, t * 0.30 + 0.4), 0.0).r;
	return smoothstep(0.26, 0.76, coarse) * 0.78 + smoothstep(0.28, 0.74, fine) * 0.34;
}

void vertex() {
	vec3 q = vec3(CUSTOM0.x, 0.0, CUSTOM0.y);
	rear = CUSTOM0.w < 0.0 ? 1.0 : 0.0;
	thick = CUSTOM0.z;
	vec2 track = UV + vec2(rear * 11.3, 0.0);
	VERTEX += NORMAL * CUSTOM0.w * thick * (0.25 + 1.9 * bead(track));
	crosswise = (MODELVIEW_MATRIX * vec4(q, 0.0)).xyz;
	downward = (MODELVIEW_MATRIX * vec4(cross(q, NORMAL), 0.0)).xyz; // With the water, even where it still flows horizontally.
	NORMAL *= CUSTOM0.w;
}

// Three layers of the same pattern: one falls straight, two drift slightly to the left and right as they fall. That way
// nothing repeats, and the strands constantly merge and separate. Like the color steps and foam edges,
// inspired by the "Waterfall shader" by BluePhoenix1 (CC0), godotshaders.com.
float layers_list(vec2 track) {
	float t = track.y - TIME;
	float a = texture(noise, vec2(track.x * 0.34 + 0.46, t * 0.19)).r;
	float b = texture(noise, vec2(track.x * 0.34 + TIME * 0.022 + 0.24, t * 0.21 + 0.41)).r;
	float c = texture(noise, vec2(track.x * 0.34 - TIME * 0.022 - 0.81, t * 0.17 + 0.13)).r;
	return ((a + b + c) / 3.0 - 0.5) * 1.75 + 0.5; // Averaging makes it dull, this brings the contrast back.
}

// Clear step with a smooth edge, no matter how far away the camera is.
float step_height(float value, float boundary) {
	float soft = max(fwidth(value), 0.004);
	return smoothstep(boundary - soft, boundary + soft, value);
}

void fragment() {
	vec2 track = UV + vec2(rear * 11.3, 0.0);
	float pattern = strands(track);
	float drop = COLOR.b;
	float depth = UV2.x;
	// Slope of the ridges for light and shadow. A tenth of a second is quite some distance when falling.
	float h = bead(track);
	float hq = bead(track + vec2(0.09, 0.0));
	float ht = bead(track + vec2(0.0, 0.05));
	vec3 n = normalize(NORMAL);
	n = normalize(n - normalize(crosswise) * (hq - h) * thick * 1.5 / 0.09 - normalize(downward) * (ht - h) * thick * 1.5 / mix(0.12, 0.4, drop));

	// At the top still river, with its shreds of foam.
	vec3 color_top = water_color(depth) * (1.0 + (pattern - 0.5) * 0.40);
	float foam_top = foam_shreds(pattern * 0.6 + h * 0.32, COLOR.g) * 0.8;
	float shore = min(COLOR.a, depth / 0.5);
	foam_top = max(foam_top, 1.0 - smoothstep(0.10, 0.34, shore + (pattern - 0.5) * 0.4));

	// While falling: Something is added to the pattern at all edges. Whatever rises above the threshold becomes foam.
	float high = max(UV2.y, 0.0);
	float fallen = high / max(1.0 - drop, 0.02) * drop;
	float value = layers_list(track) * 0.72 + h * 0.20 + 0.07 * drop; // There is more air in the water at the bottom.
	float rim = fallen / 0.14;
	value += 0.13 * rim * exp(1.0 - rim); // Foam crest right behind the edge.
	float foot = clamp(1.0 - high / 1.5, 0.0, 1.0);
	value += 0.34 * foot * foot; // Jags reaching up from the impact.
	float side = 1.0 - COLOR.a;
	value += 0.16 * side * side;
	// Stones, characters and flotsam in the water get a fringe of foam: There, something lies right behind the surface.
	float raw = texture(depth_image, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	raw = raw * 2.0 - 1.0;
#endif
	vec4 behind_it = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float air = VERTEX.z - behind_it.z / behind_it.w;
	value += 0.30 * (1.0 - smoothstep(0.0, 0.45, air)) * smoothstep(0.02, 0.10, drop);

	// A few clear color steps instead of a soft gradient, lighter towards the bottom.
	vec3 color = mix(to_linear(color_deep), to_linear(color_flat), 0.12 + 0.42 * drop);
	color = mix(color, to_linear(color_flat), 0.34 * step_height(value, 0.50) + 0.34 * step_height(value, 0.575));
	color *= 0.82 + 0.30 * h; // The ridges still cast shadows.
	float foam = step_height(value, 0.645);

	float in_fall = smoothstep(0.0, 0.10, drop);
	color = mix(color_top, color, in_fall);
	foam = mix(foam_top, foam, in_fall);

	// Towards the edge of the outline you look through more water and onto the edge.
	float strip = pow(1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0), 3.0);
	color = mix(color, to_linear(color_flat) * 1.15, strip * 0.6 * in_fall);

	vec3 white = mix(foam_color(pattern + 0.12), vec3(0.93, 0.97, 0.98) * (0.84 + 0.18 * h), in_fall);
	ALBEDO = for_image(mix(color, white, foam));
	// Water this thick is hardly transparent. At the top the shore trims the body, at the bottom the water surface: It
	// writes depth and is drawn first.
	ALPHA = mix(0.97, 1.0, in_fall) * COLOR.r * mix(smoothstep(0.0, 0.06, shore), 1.0, in_fall);
	ROUGHNESS = mix(0.18, 0.7, foam);
	SPECULAR = 0.5;
	NORMAL = normalize(n + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.85);
}
