shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, world_vertex_coords;
// Decals on the ground as thin surfaces, for the fast ground shader. See terrain_decals.gd.

#include "res://addons/terrain_editor/shader/color_space.gdshaderinc"

uniform sampler2D image : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_image : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec4 color : source_color = vec4(1.0);
uniform float rough_amount = 1.0;
uniform float view_distance = 45.0;
// UV2: x how much higher the coarse mesh lies, y distance from the decal relative to its depth.
uniform float coarse_from = 45.0; // Here the ground blends into its coarse mesh, see terrain.gdshader.
uniform float coarse_beyond = 70.0;

void vertex() {
	VERTEX.y += UV2.x * smoothstep(coarse_from, coarse_beyond, distance(VERTEX, CAMERA_POSITION_WORLD));
	// A little way along the view ray towards the camera so nothing sinks into the ground. On screen everything stays in place.
	VERTEX = mix(VERTEX, CAMERA_POSITION_WORLD, 0.002);
}

void fragment() {
	vec4 b = texture(image, UV);
	b = vec4(to_linear(b.rgb) * to_linear(color.rgb), b.a * color.a);
	ALBEDO = for_image(b.rgb);
	ALPHA = b.a * COLOR.a * step(abs(UV2.y), 1.0) * (1.0 - smoothstep(0.8, 1.0, length(VERTEX) / view_distance));
	NORMAL_MAP = texture(normal_image, UV).xyz;
	ROUGHNESS = rough_amount;
	SPECULAR = 0.25;
}
