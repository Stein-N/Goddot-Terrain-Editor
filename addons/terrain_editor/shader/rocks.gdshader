shader_type spatial;
// Boulders at the waterfall: color of the rock ground, each stone with its own tint, wet at the bottom, some moss on top.
// INSTANCE_CUSTOM: height of the pool, height of the edge, tint, moss.

#include "fade.gdshaderinc"
#include "color_space.gdshaderinc"

uniform vec3 color : source_color = vec3(0.54, 0.50, 0.45);
uniform vec3 moss : source_color = vec3(0.47, 0.70, 0.30);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

varying vec3 pos;
varying vec3 top;
varying vec4 kind;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	top = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	kind = INSTANCE_CUSTOM;
}

void fragment() {
	if (fade_occluded(length(VERTEX), FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = normalize(top);
	vec3 s = pow(abs(n), vec3(4.0));
	s /= s.x + s.y + s.z;
	float coarse = texture(noise, pos.zy * 0.33 + kind.z).r * s.x + texture(noise, pos.xz * 0.33 + kind.z).r * s.y + texture(noise, pos.xy * 0.33 + kind.z).r * s.z;
	float fine = texture(noise, pos.zy * 1.7).r * s.x + texture(noise, pos.xz * 1.7).r * s.y + texture(noise, pos.xy * 1.7).r * s.z;
	// Sometimes warmer, sometimes cooler, sometimes lighter.
	vec3 c = to_linear(color) * mix(vec3(1.10, 1.02, 0.92), vec3(0.94, 1.0, 1.08), fract(kind.z * 7.3)) * (0.84 + 0.36 * kind.z);
	c *= 0.80 + 0.34 * coarse + 0.16 * fine;
	c *= 0.86 + 0.20 * clamp(n.y, -1.0, 1.0); // Undersides darker.
	float overgrown = smoothstep(0.55, 0.80, n.y + (coarse - 0.5) * 0.9) * kind.w * smoothstep(0.1, 0.6, pos.y - kind.x);
	c = mix(c, to_linear(moss) * (0.62 + 0.35 * fine), overgrown);
	// Spray: soaking wet at the pool, patchy further up.
	float wet = max(1.0 - smoothstep(0.1, 0.9, pos.y - kind.x + (coarse - 0.5) * 0.8), 0.45 * smoothstep(0.45, 0.6, coarse));
	c *= 1.0 - 0.32 * wet;
	ALBEDO = for_image(c);
	ROUGHNESS = mix(0.92, 0.38, wet * (1.0 - overgrown));
	SPECULAR = 0.4;
}
