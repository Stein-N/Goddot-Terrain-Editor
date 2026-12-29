shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
// Previews in the editor what a stamp will do to the ground. The mesh lies exactly on the height points of the map.

uniform sampler2D heightmap : filter_nearest, repeat_disable;
uniform sampler2D shape : filter_linear, repeat_disable;
uniform int points = 257;
uniform float cell = 0.5;
uniform vec2 pos; // Center of the brush, measured from the corner of the map.
uniform float radius = 3.0;
uniform float rotation = 0.0;
uniform float lift = 0.0; // 0 or less only colors the ground.
uniform float boundary = 1e9;
uniform vec3 color : source_color = vec3(1.0);

varying float value;

void vertex() {
	ivec2 p = clamp(ivec2(round((pos + VERTEX.xz) / cell)), ivec2(0), ivec2(points - 1));
	vec2 dist = (vec2(p) * cell - pos) / radius;
	dist = vec2(dist.x * cos(rotation) - dist.y * sin(rotation), dist.x * sin(rotation) + dist.y * cos(rotation));
	float rim = float(textureSize(shape, 0).x);
	bool inner = max(abs(dist.x), abs(dist.y)) <= 1.0;
	value = inner ? textureLod(shape, ((dist + 1.0) * 0.5 * (rim - 1.0) + 0.5) / rim, 0.0).r : 0.0;
	float height = texelFetch(heightmap, p, 0).r;
	if (lift > 0.0) {
		height = max(height, min(height + lift * value, boundary));
	}
	VERTEX = vec3(float(p.x) * cell, height + 0.04, float(p.y) * cell) - vec3(1.0, 0.0, 1.0) * float(points - 1) * cell * 0.5;
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	float light_amount = 0.45 + 0.55 * abs(dot(n, normalize((VIEW_MATRIX * vec4(0.5, 0.8, 0.3, 0.0)).xyz)));
	ALBEDO = color * (lift > 0.0 ? light_amount : 1.0);
	ALPHA = lift > 0.0 ? smoothstep(0.0, 0.06, value) * 0.72 : value * 0.6;
}
