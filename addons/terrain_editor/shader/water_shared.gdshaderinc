// River, waterfall and pool draw the same current. That way there is no seam between them.

#include "color_space.gdshaderinc"

uniform vec3 color_flat : source_color = vec3(0.42, 0.78, 0.90);
uniform vec3 color_deep : source_color = vec3(0.13, 0.47, 0.80);
uniform vec3 color_deep_sea : source_color = vec3(0.05, 0.22, 0.50);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

// Dense foam is white, thin foam bluish. This keeps some structure even in large areas of foam.
vec3 foam_color(float pattern) {
	return mix(vec3(0.62, 0.82, 0.93), vec3(0.93, 0.97, 0.98), smoothstep(0.32, 0.60, pattern));
}

// Calm waves in world space. "offset" is the distance the current has already carried them.
float waves(vec2 p, vec2 offset) {
	return texture(noise, p * 0.09 + vec2(TIME * 0.012, TIME * 0.009) - offset).r
			+ texture(noise, p * 0.13 - vec2(TIME * 0.010, -TIME * 0.013) - offset * 1.4).r - 1.0;
}

// "track": meters across the current and the seconds the water takes to get here. Where it speeds up,
// the seconds are further apart and the pattern draws itself out into strands.
float strands(vec2 track) {
	float t = track.y - TIME;
	return texture(noise, vec2(track.x * 0.15, t * 0.13)).r * 0.55
			+ texture(noise, vec2(track.x * 0.43 + 0.37, t * 0.21)).r * 0.45;
}

vec3 water_color(float depth) {
	vec3 color = mix(to_linear(color_flat), to_linear(color_deep), smoothstep(0.0, 1.4, depth));
	return mix(color, to_linear(color_deep_sea), smoothstep(2.5, 12.0, depth));
}

// Foam in shreds: "quantity" from 0 to 1 says how much of the surface it covers.
float foam_shreds(float pattern, float quantity) {
	float boundary = mix(0.74, 0.26, quantity);
	return smoothstep(boundary, boundary + 0.09, pattern) * smoothstep(0.0, 0.12, quantity);
}
