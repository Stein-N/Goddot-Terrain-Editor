// Recreation of StandardMaterial3D with cross-fading. terrain_fade.gd puts the header lines and the switches in front.

uniform vec4 color : source_color = vec4(1.0);
uniform sampler2D texture_image : source_color, hint_default_white, FILTER, REDO;
uniform float metal = 0.0;
uniform float gloss = 0.5;
uniform float rough_amount = 1.0;
uniform sampler2D metal_texture : hint_default_white, FILTER, REDO;
uniform vec4 metal_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform sampler2D rough_texture : hint_default_white, FILTER, REDO;
uniform vec4 rough_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec3 uv_size = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
#ifdef WITH_NORMALS
uniform sampler2D normals : hint_roughness_normal, FILTER, REDO;
uniform float normals_strength = 1.0;
#endif
#ifdef WITH_GLOW
uniform vec4 glowing : source_color = vec4(0.0);
uniform sampler2D glow_texture : source_color, hint_default_black, FILTER, REDO;
uniform float glow_strength = 1.0;
#endif
#ifdef WITH_AO
uniform sampler2D ao_texture : hint_default_white, FILTER, REDO;
uniform vec4 ao_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float ao_light = 0.0;
#endif
#ifdef WITH_CUTOUT
uniform float crop = 0.5;
#endif

void vertex() {
#ifdef POINT_COLORS_SRGB
	COLOR.rgb = OUTPUT_IS_SRGB ? COLOR.rgb : mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
#endif
	UV = UV * uv_size.xy + uv_offset.xy;
}

void fragment() {
	if (fade_occluded(length(VERTEX), FRAGCOORD.xy)) {
		discard;
	}
	vec4 f = texture(texture_image, UV) * color;
#ifdef WITH_POINT_COLORS
	f *= COLOR;
#endif
#ifdef WITH_CUTOUT
	if (f.a < crop) {
		discard;
	}
#endif
	ALBEDO = f.rgb;
	METALLIC = dot(texture(metal_texture, UV), metal_channel) * metal;
	SPECULAR = gloss;
	ROUGHNESS = dot(texture(rough_texture, UV), rough_channel) * rough_amount;
#ifdef WITH_NORMALS
	NORMAL_MAP = texture(normals, UV).rgb;
	NORMAL_MAP_DEPTH = normals_strength;
#endif
#ifdef WITH_GLOW
	EMISSION = (glowing.rgb + texture(glow_texture, UV).rgb) * glow_strength;
#endif
#ifdef WITH_AO
	AO = dot(texture(ao_texture, UV), ao_channel);
	AO_LIGHT_AFFECT = ao_light;
#endif
}
