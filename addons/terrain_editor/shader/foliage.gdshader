shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, world_vertex_coords;
// Dense growth: sways in the wind from the foot upwards and bends away from the character.

#include "res://addons/terrain_editor/shader/color_space.gdshaderinc"

uniform sampler2D texture_image : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 color : source_color = vec4(1.0);
uniform bool with_point_colors = false;
uniform bool point_colors_srgb = false;
uniform float crop = 0.0; // Alpha threshold, 0 for opaque models.
uniform float height = 0.5;
uniform float wind = 0.4;
uniform float variation = 0.15;
uniform bool bends_away = true;
uniform vec3 player = vec3(0.0, -10000.0, 0.0);
uniform float view_distance = 50.0; // It shrinks away smoothly up to this distance.

varying float tone;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float big = length(MODEL_MATRIX[1].xyz) * height;
	float tip = clamp((VERTEX.y - foot.y) / max(big, 0.01), 0.0, 1.0);
	tone = fract(sin(dot(foot.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float bending = tip * tip;
	float wave = sin(TIME * 1.7 + foot.x * 0.45 + foot.z * 0.3) + 0.4 * sin(TIME * 4.1 + tone * 6.28);
	VERTEX.xz += vec2(0.9, 0.45) * wave * wind * 0.25 * big * bending;
	if (bends_away) {
		vec2 way = foot.xz - player.xz;
		float proximity = (1.0 - smoothstep(0.2, 0.8, length(way))) * step(abs(foot.y - player.y), 1.2);
		VERTEX.xz += normalize(way + vec2(0.0001)) * proximity * big * 0.7 * bending;
		VERTEX.y -= proximity * big * 0.5 * bending;
	}
	float broad = distance(foot, MAIN_CAM_INV_VIEW_MATRIX[3].xyz) / view_distance;
	VERTEX = mix(foot, VERTEX, 1.0 - smoothstep(0.65 + 0.15 * tone, 0.85 + 0.15 * tone, broad));
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.8)); // Light it like the ground, otherwise it looks patchy.
}

void fragment() {
	vec4 t = texture(texture_image, UV) * color;
	if (with_point_colors) {
		vec3 c = COLOR.rgb;
		t.rgb *= point_colors_srgb && !OUTPUT_IS_SRGB ? mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))) : c;
	}
	if (t.a < crop) {
		discard;
	}
	ALBEDO = for_image(to_linear(t.rgb) * (1.0 + (tone - 0.5) * 2.0 * variation));
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
