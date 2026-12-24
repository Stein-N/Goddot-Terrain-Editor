shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
// Wasserfall: Straehnen, die nach unten laufen, und Gischt am Fuss.
// UV: Meter quer und Meter abwaerts. COLOR: r Deckkraft am Rand, g Schaum, b 1 auf der Gischtflaeche.

uniform vec3 farbe_flach : source_color = vec3(0.36, 0.74, 0.80);
uniform vec3 farbe_tief : source_color = vec3(0.10, 0.36, 0.66);
uniform sampler2D rauschen : filter_linear_mipmap, repeat_enable;

void fragment() {
	vec3 weiss = vec3(0.93, 0.97, 0.98);
	if (COLOR.b > 0.5) {
		float w = texture(rauschen, UV * 0.16 + vec2(0.0, -TIME * 0.10)).r;
		float v = texture(rauschen, UV * 0.31 + vec2(TIME * 0.05, -TIME * 0.17)).r;
		ALBEDO = weiss;
		ALPHA = smoothstep(0.0, 0.12, COLOR.r - (w + v) * 0.42);
	} else {
		float grob = texture(rauschen, vec2(UV.x * 0.16, UV.y * 0.025 - TIME * 0.16)).r;
		float fein = texture(rauschen, vec2(UV.x * 0.47, UV.y * 0.05 - TIME * 0.27)).r;
		float straehne = smoothstep(0.42, 0.62, grob * 0.55 + fein * 0.45);
		vec3 farbe = mix(farbe_tief, farbe_flach, 0.45 + 0.55 * grob);
		float schaum = clamp(straehne * 0.75 + COLOR.g, 0.0, 1.0);
		ALBEDO = mix(farbe, weiss, schaum);
		ALPHA = mix(0.88, 0.97, schaum) * smoothstep(0.0, 0.10, COLOR.r - fein * 0.35);
	}
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + NORMAL * 0.8);
}
