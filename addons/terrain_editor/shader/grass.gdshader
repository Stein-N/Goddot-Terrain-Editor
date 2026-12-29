shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, world_vertex_coords;
// Grass: sways in the wind and bends away from the character. UV2 stretches the blade to its width, INSTANCE_CUSTOM.r says how far.
// INSTANCE_CUSTOM.g is the number of blades, UV.x the number of this blade.

#include "res://addons/terrain_editor/shader/color_space.gdshaderinc"

uniform vec3 color : source_color = vec3(0.20, 0.50, 0.16);
uniform float wind = 0.09;
uniform vec3 player = vec3(0.0, -10000.0, 0.0); // World position
uniform float view_distance = 80.0; // It shrinks away smoothly up to this distance.

varying float tip;
varying float tone;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	tip = UV.y;
	tone = fract(sin(dot(foot.xz, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 world = VERTEX + mat3(MODEL_MATRIX) * vec3(UV2.x, 0.0, UV2.y) * INSTANCE_CUSTOM.r;
	// Short grass sways less far than tall grass.
	float bending = tip * tip * min(length(MODEL_MATRIX[1].xyz), 1.6);
	float wave = sin(TIME * 1.7 + foot.x * 0.45 + foot.z * 0.3) + 0.4 * sin(TIME * 4.1 + tone * 6.28);
	world.xz += vec2(0.9, 0.45) * wave * wind * bending;
	vec3 way = world - player;
	float proximity = (1.0 - smoothstep(0.25, 0.95, length(way.xz))) * step(abs(foot.y - player.y), 1.5);
	world.xz += normalize(way.xz + vec2(0.0001)) * proximity * 0.4 * bending;
	world.y -= proximity * 0.3 * bending;
	float broad = distance(foot, MAIN_CAM_INV_VIEW_MATRIX[3].xyz) / view_distance;
	world = mix(foot, world, 1.0 - smoothstep(0.65 + 0.15 * tone, 0.85 + 0.15 * tone, broad));
	VERTEX = UV.x < INSTANCE_CUSTOM.g ? world : foot; // Surplus blades collapse into a single point.
	NORMAL = vec3(0.0, 1.0, 0.0); // Light it like the ground, otherwise the area looks patchy.
}

void fragment() {
	vec3 f = to_linear(color) * mix(0.8, 1.2, tone);
	ALBEDO = for_image(mix(f * 0.45, f * vec3(1.35, 1.3, 1.0), tip));
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL; // Godot flips the normal on back faces, here it should keep pointing up.
	}
}
