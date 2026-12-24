shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Wasser: flach hell, tief dunkel, Schaum am Ufer. Die Tiefe steckt in UV.x, das Gefaelle in UV2.

uniform vec3 farbe_flach : source_color = vec3(0.36, 0.74, 0.80);
uniform vec3 farbe_tief : source_color = vec3(0.10, 0.36, 0.66);
uniform vec3 farbe_tiefsee : source_color = vec3(0.03, 0.15, 0.38);
uniform sampler2D rauschen : filter_linear_mipmap, repeat_enable;

varying vec2 ort;

void vertex() {
	ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float wellen(vec2 p, vec2 stroemung) {
	return texture(rauschen, p * 0.09 + vec2(TIME * 0.012, TIME * 0.009) - stroemung * TIME).r
			+ texture(rauschen, p * 0.13 - vec2(TIME * 0.010, -TIME * 0.013) - stroemung * TIME * 1.4).r - 1.0;
}

void fragment() {
	float tiefe = UV.x;
	float gefaelle = length(UV2);
	vec2 stroemung = gefaelle > 0.004 ? UV2 / gefaelle * clamp(gefaelle * 0.8, 0.04, 0.35) : vec2(0.0);
	float w = wellen(ort, stroemung);
	float wx = wellen(ort + vec2(0.35, 0.0), stroemung);
	float wz = wellen(ort + vec2(0.0, 0.35), stroemung);

	float tief = smoothstep(0.0, 1.4, tiefe);
	vec3 farbe = mix(farbe_flach, farbe_tief, tief);
	farbe = mix(farbe, farbe_tiefsee, smoothstep(2.5, 12.0, tiefe));
	farbe *= 1.0 + w * 0.22;
	float glanz = smoothstep(0.36, 0.44, w) * 0.22;

	// Schaumsaum, der langsam ans Ufer schwappt, und Gischt an steilen Stellen.
	float saum = 0.13 + 0.05 * sin(TIME * 1.1 + ort.x * 0.4 + ort.y * 0.5) + w * 0.12;
	float schaum = 1.0 - smoothstep(saum - 0.03, saum + 0.03, tiefe);
	schaum = max(schaum, smoothstep(0.35, 0.9, gefaelle + w * 0.5) * 0.85);
	schaum = clamp(schaum + glanz, 0.0, 1.0);

	ALBEDO = mix(farbe, vec3(0.93, 0.97, 0.98), schaum);
	ALPHA = mix(max(mix(0.55, 0.93, tief), smoothstep(1.0, 4.0, tiefe)), 0.95, schaum) * smoothstep(-0.02, 0.03, tiefe);
	vec3 n = normalize(vec3((w - wx) * 0.6, 1.0, (w - wz) * 0.6));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n, 0.0)).xyz, 1.0 - smoothstep(0.1, 0.5, gefaelle)));
	ROUGHNESS = mix(0.12, 0.8, schaum);
	SPECULAR = 0.5;
}
