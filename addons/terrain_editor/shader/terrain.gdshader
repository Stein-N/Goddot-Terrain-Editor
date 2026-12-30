shader_type spatial;
// Shapes a flat mesh by the height map and blends eight built-in and sixteen custom grounds.

// terrain_world.gd fills in here what the map really needs. Every additional slot costs time across the whole map.
#define SLOTS 24
#define SLOPE_MAP 1
// 1: All ground textures are in "ground_textures", only rock is in "slope_textures". Browsers and some tablets allow only 16 textures per shader.
#define STACK 0
// 1: the lean version for phones, see below. It needs STACK 1.
#define FAST 0
// 0 leaves out the brush circle, outline and contour lines. This only applies to the lean version in the game.
#define DISPLAYS 1
// Lean version only: 0 if the map is not tinted anywhere.
#define TINT 1
// 0 leaves out raised curbs and the vertical walls of ponds. As with HARD, only the meshes from terrain_curbs.gd need it.
#define STEPS 1
// Lean version only: 1 takes the sky light from two fixed colors instead of looking it up for every pixel.
#define LIGHTPROOF 0
// 1: By the sea the beach gets wet where waves reach it. Only in the full version, the map for it is one more texture.
#define SEA 0
// 1: There are roads with a hard edge. "slope_map" then holds them in blue and alpha.
#define HARD 0
// 0 leaves out the curbs of these roads. On phones they take a quarter of the time, even where there are none.
#define CURBS 1
// 0 leaves out what is needed where two different roads with hard edges come close to each other.
#define SHARED 1
#if FAST == 1 && LIGHTPROOF == 1
render_mode specular_disabled, diffuse_lambert, ambient_light_disabled;
#elif FAST == 1
render_mode specular_disabled, diffuse_lambert;
#endif
#if FAST == 1
#define FILTER filter_linear_mipmap
#else
#define FILTER filter_linear_mipmap_anisotropic
#endif

const float EDGE = 0.14; // Hardness of the transitions between two grounds.
const float EDGE_ROCK = 0.6; // The same between rock and the ground below and above it.

#include "res://addons/terrain_editor/shader/color_space.gdshaderinc"

#if SEA == 1
#include "res://addons/terrain_editor/shader/sea.gdshaderinc"
uniform sampler2D dampness : filter_linear, repeat_disable, hint_default_white; // How high a wave has to be to get here.
#endif
uniform sampler2D heightmap : filter_nearest, repeat_disable;
uniform sampler2D ground_a : filter_linear, repeat_disable;
uniform sampler2D ground_b : filter_linear, repeat_disable;
#if SLOTS > 8
uniform sampler2DArray ground_more : filter_linear, repeat_disable, hint_default_transparent; // Shares of 8 to 23, four per layer.
uniform int more_layers = 0;
#endif
uniform sampler2D tint : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D noise : FILTER, repeat_enable;
#if STACK == 0
uniform sampler2D textures[16] : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
// Lists of single numbers are packed, four to a place, and READ() gets one of them. Unpacked each number takes up a whole place. Then the
// lists nearly fill the fast memory of an Adreno 640, and its driver draws all tiles of the ground on top of each other.
#define READ(list, i) list[(i) >> 2][(i) & 3]
uniform vec3 colors[24] : source_color; // Average color of each ground.
uniform vec3 factors[24]; // Shifts the included textures to the color that is set.
// Relief: red and green are the slope, blue the height. Layer -1 means smooth.
uniform sampler2DArray relief : FILTER, repeat_enable, hint_default_black;
uniform ivec4 relief_layers[6];
uniform vec4 relief_depths[6]; // In meters.
uniform vec4 relief_strengths[6];
uniform float parallax_range = 0.0; // 0 turns off the parallax effect.
// Textures for slopes. For each point the map gives a number in red, 0 is the default. Green says how densely
// painted ground covers the rock there.
#if SLOPE_MAP == 1
uniform sampler2D slope_map : filter_nearest, repeat_disable, hint_default_black;
#endif
uniform sampler2DArray slope_textures : source_color, FILTER, repeat_enable, hint_default_white;
uniform sampler2DArray ground_textures : source_color, FILTER, repeat_enable, hint_default_white; // Also holds the curbs.
// Which custom ground sits in the slots from 8 on. There are no empty slots, so the numbers differ.
uniform ivec4 slots[6]; // Number of a ground -> its slot. 0 if it does not exist, deleted custom grounds become meadow.
uniform ivec4 ground_layers[6]; // Only grounds in slots from 16 on are in "ground_textures", with STACK all of them. Rock is in "slope_textures".
uniform ivec4 slope_layers[9]; // -1 is the ground "Rock" from "textures", -2 color only.
uniform vec3 slope_colors[33] : source_color;
uniform vec4 slope_tiles[9];
uniform ivec4 slope_relief_layers[9];
uniform vec4 slope_relief_depths[9];
uniform vec4 slope_relief_strengths[9];
uniform bvec4 with_texture[6];
uniform vec4 texture_sizes[6];
uniform bvec4 loose[6]; // Frayed instead of smooth edge.
#if FAST == 1
uniform vec2 tiers = vec2(9.0, 10.0); // Mipmap levels of the images in "ground_textures" and "slope_textures".
const float RELIEF_TIER = 9.0; // The same for "relief", which is always 512 pixels wide.
#endif
#if LIGHTPROOF == 1
uniform vec3 sky_top; // Sky light on level ground and on vertical walls.
uniform vec3 sky_side;
#endif
uniform float cell = 0.5;
uniform int points = 257;
uniform float rock_from = 0.7; // Cosine of the angle from which rock appears.
#if HARD == 1
uniform bool with_curbs = false;
uniform sampler2D curb_map : filter_nearest, repeat_disable, hint_default_transparent; // See curb_bytes() in terrain_data.gd.
uniform ivec4 curb_layers[8]; // In "ground_textures", -1 without one.
uniform vec4 curb_lengths[8]; // Length of a tile compared to its width.
uniform vec4 curb_reliefs[8]; // How strongly the edges are rounded off.
#endif

uniform vec2 offset; // Position of the map in the world, so that patterns continue across map borders.

// Edge of the chosen slope, only visible in the editor.
uniform bool show_outline = false;
uniform sampler2D outline_map : filter_nearest, repeat_disable, hint_default_transparent;
uniform vec3 outline_color : source_color;

// Brush circle in the editor: center, radius, square. Radius 0 hides it.
uniform vec4 brush = vec4(0.0);
uniform vec2 brush_half_size = vec2(0.0); // Half the side lengths of an area. 0: It is a brush.
uniform vec3 brush_color : source_color = vec3(1.0);
uniform vec2 brush_steepness = vec2(0.0, 90.0); // Only ground with this steepness in degrees is colored inside the circle.

// Spacing of the contour lines in the editor in meters, 0 hides them. Every fifth one is stronger.
uniform float contour_lines = 0.0;

// Between these distances the fine mesh morphs seamlessly into the coarse one.
uniform float coarse_from = 45.0;
uniform float coarse_beyond = 70.0;

// World -> map. This tells which tile is being drawn. Godot offers only a limited number of per-tile values.
uniform mat4 to_map = mat4(1.0);

varying vec2 pos;
#if STEPS == 0
#define ground_pos vec3(pos, -1.0)
#else
varying vec3 ground_pos; // Where the shares of the grounds are read. Only different at the vertical wall of a pond. On it z is how far below its edge, otherwise -1.
#endif
varying float height;
varying vec3 incline;

float read_height(ivec2 p) {
	return texelFetch(heightmap, clamp(p, ivec2(0), ivec2(points - 1)), 0).r;
}

#if HARD == 1 && STEPS == 0
#define cut 0.0
#elif HARD == 1
varying float cut; // What the mesh from terrain_curbs.gd shows here: 1 the ground up to the inside of a raised curb, 2 the road behind it, 3 the step between them. Otherwise 0.
#endif

#if HARD == 1
ivec4 read_curb_point(ivec2 i) {
	return ivec4(round(texelFetch(curb_map, clamp(i, ivec2(0), ivec2(points - 1)), 0) * 255.0));
}
#endif

// Half the gradient across two cells, from which the normal at a grid point is made.
vec2 read_gradient(ivec2 p) {
	vec2 g = vec2(
			read_height(p - ivec2(1, 0)) - read_height(p + ivec2(1, 0)),
			read_height(p - ivec2(0, 1)) - read_height(p + ivec2(0, 1)));
	// At the map edge one neighbor is missing, half the distance counts double there.
	return g * vec2(p.x == 0 || p.x == points - 1 ? 2.0 : 1.0, p.y == 0 || p.y == points - 1 ? 2.0 : 1.0);
}

vec3 read_normal(ivec2 p) {
	vec2 g = read_gradient(p);
	return normalize(vec3(g.x, 2.0 * cell, g.y));
}

void vertex() {
	pos = VERTEX.xz + round((to_map * MODEL_MATRIX[3]).xz + float(points - 1) * cell * 0.5);
	ivec2 p = ivec2(floor(pos / cell + 0.25));
	vec2 gradient;
	if (pos.x / cell - float(p.x) > 0.25) {
		// Center of a cell: It lies on the diagonal with the smaller height difference and splits the cell there.
		float a = read_height(p);
		float b = read_height(p + ivec2(1, 0));
		float c = read_height(p + ivec2(0, 1));
		float d = read_height(p + ivec2(1, 1));
		bool split = abs(a - d) < abs(b - c);
		height = split ? (a + d) * 0.5 : (b + c) * 0.5;
		gradient = vec2(a + c - b - d, a + b - c - d);
	} else {
		height = read_height(p);
		gradient = read_gradient(p);
	}
	vec2 change = UV; // From terrain_curbs.gd: 1 if the whole block stays fine, and how much higher the coarse mesh lies.
#if STEPS == 0
	const bool given = false;
	const vec3 step_normal = vec3(0.0);
#else
	vec3 step_normal = NORMAL;
	bool given = VERTEX.y > 3.5; // From terrain_pond_walls.gd, which brings along height and normal.
	change = VERTEX.y > 0.5 ? UV2.yx : UV;
	ground_pos = vec3(pos, -1.0);
	if (given) {
		height = UV2.x;
		ground_pos = vec3(pos + UV, VERTEX.y > 4.5 ? VERTEX.y - 5.0 : -1.0);
		VERTEX.y = 0.0;
	}
#endif
#if HARD == 1 && STEPS == 1
	cut = 0.0;
	if (VERTEX.y > 0.5) { // From terrain_curbs.gd: The whole part of the height says what it is, the rest how much lower it lies.
		cut = floor(VERTEX.y);
		p = clamp(ivec2(floor(pos / cell)), ivec2(0), ivec2(points - 2));
		vec2 f = pos / cell - vec2(p);
		height = mix(mix(read_height(p), read_height(p + ivec2(1, 0)), f.x), mix(read_height(p + ivec2(0, 1)), read_height(p + ivec2(1, 1)), f.x), f.y) - fract(VERTEX.y);
		gradient = mix(mix(read_gradient(p), read_gradient(p + ivec2(1, 0)), f.x), mix(read_gradient(p + ivec2(0, 1)), read_gradient(p + ivec2(1, 1)), f.x), f.y);
		VERTEX.y = 0.0;
	}
#endif
	NORMAL = given ? step_normal : normalize(vec3(gradient.x, 2.0 * cell, gradient.y));
	// In the shadow pass, too, the distance to the camera counts and not the one to the light.
	vec3 world = (MODEL_MATRIX * vec4(VERTEX.x, VERTEX.y + height, VERTEX.z, 1.0)).xyz;
	float share = smoothstep(coarse_from, coarse_beyond, distance(world, MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
	if (share > 0.0 && change.x < 0.5) {
		// The same surface as in the coarse mesh: double cells, split from top right to bottom left.
		ivec2 e = clamp(ivec2(floor(pos / (2.0 * cell) + 0.01)) * 2, ivec2(0), ivec2(points - 3));
		vec2 f = pos / (2.0 * cell) - vec2(e) * 0.5;
		bool front_side = f.x + f.y <= 1.0;
		ivec2 corner = front_side ? e : e + ivec2(2, 2);
		vec2 g = front_side ? f : 1.0 - f.yx;
		ivec2 right = e + ivec2(2, 0);
		ivec2 bottom = e + ivec2(0, 2);
		vec3 part = vec3(1.0 - g.x - g.y, g.x, g.y);
		height = mix(height, dot(part, vec3(read_height(corner), read_height(right), read_height(bottom))) + change.y, share);
		NORMAL = normalize(mix(NORMAL, mat3(read_normal(corner), read_normal(right), read_normal(bottom)) * part, share));
	}
#if HARD == 1 && STEPS == 1
	if (cut > 2.5) { // The texture of the curb goes on down the step, mirrored.
		NORMAL = step_normal;
		pos += UV;
	}
#endif
	incline = NORMAL;
	VERTEX.y += height; // The rim of the mesh hangs down as a skirt with y < 0.
}

#if DISPLAYS == 1
// Outline, contour lines and brush circle of the editor.
vec3 paint_overlays(vec3 color, vec3 n, out vec3 glowing) {
	glowing = vec3(0.0);
	if (show_outline && texelFetch(outline_map, clamp(ivec2(round(pos / cell)), ivec2(0), ivec2(points - 1)), 0).r > 0.0) {
		color = mix(color, to_linear(outline_color), 0.45 + 0.15 * step(0.5, fract((pos.x + pos.y) * 0.5)));
	}

	if (contour_lines > 0.0) {
		// Offset by 3 cm because flat areas often lie exactly at a round height. Their edge would get jagged otherwise.
		float step_height = (height - 0.03) / contour_lines;
		float wide = fwidth(step_height);
		// There is no line on completely level ground, otherwise a plateau at a round height would be colored entirely.
		if (wide > 0.00002) {
			float thin = 1.0 - smoothstep(0.5, 1.3, abs(fract(step_height + 0.5) - 0.5) / wide);
			float thick = 1.0 - smoothstep(1.0, 2.0, abs(fract(step_height * 0.2 + 0.5) - 0.5) * 5.0 / wide);
			// Where the lines get too close together, only the strong ones remain and then none at all.
			thin *= 0.45 * (1.0 - smoothstep(0.15, 0.4, wide));
			thick *= 0.8 * (1.0 - smoothstep(0.7, 2.0, wide));
			color = mix(color, vec3(0.05, 0.03, 0.02), max(thin, thick));
		}
	}

	if (brush.z > 0.0) {
		vec2 dist = abs(pos - brush.xy);
		float e = brush.w > 0.5 ? max(dist.x, dist.y) : length(dist);
		if (brush_half_size.x > 0.0) {
			// The same calculation as _inner() in terrain_brush.gd.
			vec2 k = dist / brush_half_size;
			e = brush.w > 0.5 ? max(dist.x - brush_half_size.x, dist.y - brush_half_size.y) : length(k) * (length(k) - 1.0) / max(length(k / brush_half_size), 0.0001);
			e += brush.z;
		}
		float thickness = max(fwidth(e) * 1.6, 0.03);
		float ring = 1.0 - smoothstep(thickness * 0.6, thickness, abs(e - brush.z));
		float patch_area = 0.16;
		if (brush_steepness.x > 0.0 || brush_steepness.y < 90.0) {
			float degree_value = degrees(acos(clamp(n.y, 0.0, 1.0)));
			patch_area = degree_value >= brush_steepness.x && degree_value <= brush_steepness.y ? 0.45 : 0.0;
		}
		color = mix(color, to_linear(brush_color), e < brush.z ? patch_area : 0.0);
		color = mix(color, to_linear(brush_color), ring);
		glowing = to_linear(brush_color) * ring * 0.6;
	}
	return color;
}
#endif

// Cliffs are only a cell or two wide. The steepness therefore comes from the heights around this point and not from the
// single triangle, otherwise its jags would show at the border to the meadow. Twelve heights are enough for all sides.
// "fringe" is 1 right next to a cliff, 0 on the meadow and in the middle of the slope.
void measure_slope(vec2 p, out float steepness, out float cliff, out float fringe) {
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec2 m0 = vec2(read_height(i), read_height(i + ivec2(1, 0)));
	vec2 m1 = vec2(read_height(i + ivec2(0, 1)), read_height(i + ivec2(1, 1)));
	vec2 l = vec2(read_height(i + ivec2(-1, 0)), read_height(i + ivec2(-1, 1)));
	vec2 r = vec2(read_height(i + ivec2(2, 0)), read_height(i + ivec2(2, 1)));
	vec2 o = vec2(read_height(i + ivec2(0, -1)), read_height(i + ivec2(1, -1)));
	vec2 u = vec2(read_height(i + ivec2(0, 2)), read_height(i + ivec2(1, 2)));
#else
	// The same heights, read four at a time.
	vec2 corner = vec2(i) / float(points);
	float further = 2.0 / float(points);
	vec4 lo = textureGather(heightmap, corner);
	vec4 ro = textureGather(heightmap, corner + vec2(further, 0.0));
	vec4 lu = textureGather(heightmap, corner + vec2(0.0, further));
	vec4 ru = textureGather(heightmap, corner + vec2(further));
	vec2 m0 = vec2(lo.y, ro.x);
	vec2 m1 = vec2(lu.z, ru.w);
	vec2 l = vec2(lo.x, lu.w);
	vec2 r = vec2(ro.y, ru.z);
	vec2 o = vec2(lo.z, ro.w);
	vec2 u = vec2(lu.y, ru.x);
#endif
	float here = mix(mix(m0.x, m0.y, f.x), mix(m1.x, m1.y, f.x), f.y);
	vec4 surrounding = vec4(
			mix(mix(l.x, m0.x, f.x), mix(l.y, m1.x, f.x), f.y), mix(mix(m0.y, r.x, f.x), mix(m1.y, r.y, f.x), f.y),
			mix(mix(o.x, o.y, f.x), mix(m0.x, m0.y, f.x), f.y), mix(mix(m1.x, m1.y, f.x), mix(u.x, u.y, f.x), f.y)) - here;
	// Right next to high cliffs the steeper side counts: The rock reaches over the edge and covers its creases.
	vec2 steepest = max(abs(surrounding.xz), abs(surrounding.yw)) / cell;
	vec2 center = (surrounding.xz - surrounding.yw) / (2.0 * cell);
	cliff = 1.0 / sqrt(1.0 + dot(steepest, steepest));
	steepness = 1.0 / sqrt(1.0 + dot(center, center));
	fringe = smoothstep(0.1, 0.9, length(steepest) - length(center));
}

#if SLOPE_MAP == 1
// How densely painted ground covers the rock, smooth between the grid points.
float read_coverage(vec2 p) {
	ivec2 i = clamp(ivec2(floor(p)), ivec2(0), ivec2(points - 2));
	vec2 f = clamp(p - vec2(i), 0.0, 1.0);
	return mix(mix(texelFetch(slope_map, i, 0).g, texelFetch(slope_map, i + ivec2(1, 0), 0).g, f.x),
			mix(texelFetch(slope_map, i + ivec2(0, 1), 0).g, texelFetch(slope_map, i + ivec2(1, 1), 0).g, f.x), f.y);
}
#endif

// How densely the meadow or forest floor on the shore grows over the vertical wall of a pond, in tufts of different lengths.
float read_overgrowth(float others, vec2 place) {
	float below = ground_pos.z;
	if (below < 0.0 || below > 0.75) {
		return 0.0;
	}
	// Coarse mipmap levels for soft tufts, and slightly slanted, otherwise they would look like needles.
	place += vec2(0.5, -0.35) * below;
	float tuft = textureLod(noise, place * 0.21, 3.0).r * 0.55 + textureLod(noise, place * 0.6, 2.0).r * 0.45;
	float reach = mix(0.15, 0.75, smoothstep(0.38, 0.64, tuft));
	return clamp(1.0 - others, 0.0, 1.0) * (1.0 - smoothstep(reach * 0.35, reach, below));
}

#if HARD == 1
const float EDGE_RANGE = 1.25; // As in terrain_data.gd.
const float MEETING = 0.1; // Two different roads that share more of the ground than this many meters meet, otherwise there is a gap between them.
const vec4 CORNERS_X = vec4(0.0, 1.0, 0.0, 1.0); // Where the corners of a cell lie.
const vec4 CORNERS_Z = vec4(0.0, 0.0, 1.0, 1.0);

// How the distance to a road changes across a cell, only from the corners that know it. "known" says for which direction there are any.
vec2 read_slant(vec4 dist, vec4 own, out vec2 known) {
	vec2 along_x = own.xz * own.yw;
	vec2 along_z = own.xy * own.zw;
	known = vec2(along_x.x + along_x.y, along_z.x + along_z.y);
	return vec2(dot(dist.yw - dist.xz, along_x), dot(dist.zw - dist.xy, along_z)) / max(known, vec2(1.0));
}

// The distances to a road, also for the corners that belong to another one. Within a cell its edge is straight, so they change by one
// meter per meter. "beyond" is how they change behind the corners of the road, 0 where another one goes on there.
vec4 complete(vec4 dist, vec4 own, vec4 others, vec2 beyond) {
	vec2 known;
	vec2 slant = read_slant(dist, own, known);
	slant = mix(beyond, slant, vec2(greaterThan(known, vec2(0.5))));
	known += abs(sign(beyond));
	vec2 side = sign(vec2(dot(own, CORNERS_X * 2.0 - 1.0), dot(own, CORNERS_Z * 2.0 - 1.0)));
	if (known.x < 0.5) {
		slant.x = side.x * sqrt(max(cell * cell - slant.y * slant.y, 0.0));
	}
	if (known.y < 0.5 && known.x > 0.5) {
		slant.y = side.y * sqrt(max(cell * cell - slant.x * slant.x, 0.0));
	}
	float amount = dot(own, vec4(1.0));
	vec2 middle = vec2(dot(own, CORNERS_X), dot(own, CORNERS_Z)) / amount;
	vec4 plane = dot(dist, own) / amount + slant.x * (CORNERS_X - middle.x) + slant.y * (CORNERS_Z - middle.y);
	return mix(dist, plane, others);
}

// One of the corners that belong to a road, from which the points behind it can be reached.
ivec2 corner_of(vec4 own) {
	return min(ivec2(int(dot(own, CORNERS_X)), int(dot(own, CORNERS_Z))), ivec2(1));
}

vec2 edge_beyond(ivec2 i, vec4 own) {
	ivec2 corner = corner_of(own);
	ivec2 back = corner * 2 - 1;
	vec2 here = texelFetch(slope_map, i + corner, 0).ba;
	vec2 x = texelFetch(slope_map, clamp(i + corner + ivec2(back.x, 0), ivec2(0), ivec2(points - 1)), 0).ba;
	vec2 z = texelFetch(slope_map, clamp(i + corner + ivec2(0, back.y), ivec2(0), ivec2(points - 1)), 0).ba;
	return (vec2(x.y, z.y) - here.y) * 2.0 * EDGE_RANGE * vec2(back) * vec2(equal(vec2(x.x, z.x), vec2(here.x)));
}

// The road with a hard edge at this spot: its slot, or 0 if there is none. "inside" is how many meters the spot lies within
// the edge, "soft" half the width of a pixel across it. Where two different roads meet, the edge stays soft. If there is a gap between
// them, "next" is the slot of the farther one, "next_inside" the same as "inside" for it, and "foreign" is 1 for the corners that belong
// to it.
int read_hard_edge(vec2 p, vec2 dx, vec2 dy, out float inside, out float soft, out int next, out float next_inside, out vec4 foreign) {
	inside = -EDGE_RANGE;
	soft = 0.001;
	next = 0;
	next_inside = -EDGE_RANGE;
	foreign = vec4(0.0);
	ivec2 i = clamp(ivec2(floor(p)), ivec2(0), ivec2(points - 2));
	vec2 a = texelFetch(slope_map, i, 0).ba;
	if (a.x == 0.0) {
		return 0; // Farther away than the diagonal of a cell.
	}
	vec2 b = texelFetch(slope_map, i + ivec2(1, 0), 0).ba;
	vec2 c = texelFetch(slope_map, i + ivec2(0, 1), 0).ba;
	vec2 d = texelFetch(slope_map, i + ivec2(1, 1), 0).ba;
	vec4 grounds = vec4(a.x, b.x, c.x, d.x);
	vec4 dist = (vec4(a.y, b.y, c.y, d.y) - 0.5) * 2.0 * EDGE_RANGE;
	vec2 f = clamp(p - vec2(i), 0.0, 1.0);
	float ground = a.x;
	vec4 own = vec4(equal(grounds, vec4(a.x)));
	vec4 others = (1.0 - own) * vec4(greaterThan(grounds, vec4(0.0)));
#if SHARED == 1
	if (dot(others, vec4(1.0)) > 0.0) {
		// Each corner only knows the road it lies closer to.
		vec4 other_dist = complete(dist, others, own, edge_beyond(i, others));
		dist = complete(dist, own, others, edge_beyond(i, own));
		// A corner that lies in both belongs to the older road. The newer one ends there, as in a junction.
		vec4 shared_ground = step(vec4(0.02), min(dist, other_dist));
		bool ends = dot(others, shared_ground) > 0.0;
		bool other_ends = dot(own, shared_ground) > 0.0;
		if (ends && !other_ends) {
			dist = min(dist, -other_dist);
		} else if (other_ends && !ends) {
			other_dist = min(other_dist, -dist);
		}
		vec4 both = min(dist, other_dist);
		if (max(max(both.x, both.y), max(both.z, both.w)) > MEETING) {
			return 0;
		}
		vec4 g = grounds * others;
		float other_ground = max(max(g.x, g.y), max(g.z, g.w));
		inside = mix(mix(dist.x, dist.y, f.x), mix(dist.z, dist.w, f.x), f.y);
		next_inside = mix(mix(other_dist.x, other_dist.y, f.x), mix(other_dist.z, other_dist.w, f.x), f.y);
		if (next_inside > inside) {
			next_inside = inside;
			dist = other_dist;
			ground = other_ground;
			other_ground = a.x;
			others = own;
		}
		next = READ(slots, int(round(other_ground * 255.0)));
		foreign = others;
	}
#else
	if (dot(others, vec4(1.0)) > 0.0) {
		return 0;
	}
#endif
	inside = mix(mix(dist.x, dist.y, f.x), mix(dist.z, dist.w, f.x), f.y);
	vec2 steepness = vec2(mix(dist.y - dist.x, dist.w - dist.z, f.y), mix(dist.z - dist.x, dist.w - dist.y, f.x)) / cell;
	soft = max(0.5 * (abs(dot(steepness, dx)) + abs(dot(steepness, dy))), 0.001);
	int number = int(round(ground * 255.0));
	return READ(slots, number);
}

// The curb of a road with a hard edge: its color, in "share" how much of the pixel it covers, and which way its edges are tilted.
// The texture runs along the road, its upper edge lies on the outside. "inside", "soft" and "foreign" come from read_hard_edge().
vec3 read_curb(vec2 p, vec2 dx, vec2 dy, float inside, float soft, vec4 foreign, out float share, out vec3 tilted) {
	share = 0.0;
	tilted = vec3(0.0);
	if (!with_curbs || inside < -soft) {
		return vec3(0.0);
	}
	ivec2 i = clamp(ivec2(floor(p)), ivec2(0), ivec2(points - 2));
	vec2 f = clamp(p - vec2(i), 0.0, 1.0);
	// The four corners side by side in vectors: (0, 0), (1, 0), (0, 1), (1, 1). With arrays and loops, browsers on Windows take so long to compile this that they give up.
	ivec4 c0 = read_curb_point(i);
	ivec4 c1 = read_curb_point(i + ivec2(1, 0));
	ivec4 c2 = read_curb_point(i + ivec2(0, 1));
	ivec4 c3 = read_curb_point(i + ivec2(1, 1));
	ivec4 kinds = ivec4(c0.r, c1.r, c2.r, c3.r) & ivec4(31); // Above that is its height.
	ivec4 depths = ivec4(c0.g, c1.g, c2.g, c3.g);
	ivec4 rest = ivec4(c0.a, c1.a, c2.a, c3.a);
	ivec4 ways = ivec4(c0.b, c1.b, c2.b, c3.b) + (rest & ivec4(7)) * 256;
	ivec4 widths = (rest >> ivec4(3)) + 1;
	vec4 weights = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	if (cut > 0.5) { // Up on a raised curb the corners down on the road do not count.
		weights *= vec4(lessThanEqual(depths * 10 - 510, widths * 51));
	}
	weights *= 1.0 - foreign;
	// The curb that most of the corners belong to, and of these the nearest one. Otherwise wide curbs would end in steps at a junction.
	vec4 sums = weights * 0.01 + vec4(
			dot(weights, vec4(equal(kinds, ivec4(kinds.x)))), dot(weights, vec4(equal(kinds, ivec4(kinds.y)))),
			dot(weights, vec4(equal(kinds, ivec4(kinds.z)))), dot(weights, vec4(equal(kinds, ivec4(kinds.w)))));
	float most = max(max(sums.x, sums.y), max(sums.z, sums.w));
	ivec3 nearest = sums.x == most ? ivec3(kinds.x, ways.x, widths.x) : (sums.y == most ? ivec3(kinds.y, ways.y, widths.y)
			: (sums.z == most ? ivec3(kinds.z, ways.z, widths.z) : ivec3(kinds.w, ways.w, widths.w)));
	if (nearest.x == 0 || READ(curb_layers, nearest.x) < 0) {
		return vec3(0.0);
	}
	float width = float(nearest.z) * 0.1;
	// A whole number of tiles until the way starts over.
	float tile = 32.0 / max(round(32.0 / (width * READ(curb_lengths, nearest.x))), 1.0);
	vec4 depth = vec4(depths) / 51.0 - 1.0; // How far inside the road, in meters.
	vec4 along = vec4(((ways - nearest.y + 3072) & ivec4(2047)) - 1024) / 64.0; // How far along it. Relative to that corner, as it starts over.
	along -= tile * round(along / tile) * vec4(greaterThanEqual(abs(along), vec4(1.2)));
	// The others belong to the curb of another road. At a junction it fits if the tiles match.
	vec4 own = vec4(equal(kinds, ivec4(nearest.x))) * vec4(lessThan(abs(along), vec4(1.2))) * (1.0 - foreign);
#if SHARED == 1
	if (dot(foreign, vec4(1.0)) > 0.0) {
		vec4 known = 1.0 - foreign; // As in edge_beyond(), but the depth in the curb, which goes on into a junction.
		ivec2 corner = corner_of(known);
		ivec2 back = corner * 2 - 1;
		vec2 around = vec2(float(read_curb_point(i + corner + ivec2(back.x, 0)).g), float(read_curb_point(i + corner + ivec2(0, back.y)).g));
		vec4 this_one = vec4(equal(ivec4(corner.y * 2 + corner.x), ivec4(0, 1, 2, 3)));
		depth = complete(depth, known, foreign, (around - dot(vec4(depths), this_one)) / 51.0 * vec2(back));
	}
#endif
	along *= own;
	float count = dot(own, vec4(1.0));
	if (count < 3.5) { // There this one goes on at right angles to the edge.
		vec2 direction = vec2(depth.x + depth.y - depth.z - depth.w, depth.y + depth.w - depth.x - depth.z);
		direction *= cell / max(length(direction), 0.001);
		vec4 ahead = vec4(-0.5, 0.5, -0.5, 0.5) * direction.x + vec4(-0.5, -0.5, 0.5, 0.5) * direction.y;
		// Where the way of its own corners starts, and in which direction it is counted.
		vec2 ends = vec2(dot(along, own), dot(ahead, own)) / max(count, 1.0);
		float turned = dot((along - ends.x) * (ahead - ends.y), own) < 0.0 ? -1.0 : 1.0;
		along = mix(ends.x + (ahead - ends.y) * turned, along, own);
	}
	vec2 here = vec2(mix(mix(depth.x, depth.y, f.x), mix(depth.z, depth.w, f.x), f.y), mix(mix(along.x, along.y, f.x), mix(along.z, along.w, f.x), f.y));
	vec2 by_x = mix(vec2(depth.y - depth.x, along.y - along.x), vec2(depth.w - depth.z, along.w - along.z), f.y) / cell;
	vec2 by_z = mix(vec2(depth.z - depth.x, along.z - along.x), vec2(depth.w - depth.y, along.w - along.y), f.x) / cell;
	vec2 here_dx = by_x * dx.x + by_z * dx.y;
	vec2 here_dy = by_x * dy.x + by_z * dy.y;
	float blur = max(0.5 * (abs(here_dx.x) + abs(here_dy.x)), 0.001);
	// At a step the mesh decides where the curb ends. With a second road in the cell, it may be the step of that one.
	if (cut > 0.5 && (dot(foreign, vec4(1.0)) < 0.5 || abs(here.x - width) < 0.06)) {
		here.x = cut > 1.5 && cut < 2.5 ? max(here.x, width + blur) : min(here.x, width - blur);
	}
	share = smoothstep(-soft, soft, inside) * (1.0 - smoothstep(width - blur, width + blur, here.x));
	if (share <= 0.0) {
		return vec3(0.0);
	}
	vec3 uv = vec3((float(nearest.y) / 64.0 + here.y) / tile, clamp(here.x / width, 0.01, 0.99), float(READ(curb_layers, nearest.x)));
	vec2 uv_dx = here_dx.yx / vec2(tile, width);
	vec2 uv_dy = here_dy.yx / vec2(tile, width);
	float edge = min(0.05, width * 0.25);
	float tilt = 1.0 - smoothstep(0.0, edge, here.x) - smoothstep(width - edge, width, here.x);
	vec2 outward = -vec2(by_x.x, by_z.x) / max(length(vec2(by_x.x, by_z.x)), 0.001);
	tilted = vec3(outward.x, 0.0, outward.y) * tilt * READ(curb_reliefs, nearest.x) * clamp(edge / blur * 0.5, 0.0, 1.0);
#if FAST == 1
	// Between the levels for both directions, otherwise the joints would blur early.
	float tier = tiers.x + 0.25 * log2(max(max(dot(uv_dx.x, uv_dx.x), dot(uv_dy.x, uv_dy.x)), 1e-12) * max(max(dot(uv_dx.y, uv_dx.y), dot(uv_dy.y, uv_dy.y)), 1e-12));
	return to_linear(textureLod(ground_textures, uv, tier).rgb);
#else
	return to_linear(textureGrad(ground_textures, uv, uv_dx, uv_dy).rgb);
#endif
}
#endif

// How strongly rock is projected from the side, from above and from the front, usually only one direction counts.
// The normal is averaged between cliff and meadow, so in steep places the direction from above counts less.
vec3 rock_sides(vec3 n) {
	vec3 sides = pow(abs(normalize(n * vec3(1.0, mix(1.0, 0.45, smoothstep(0.92, 0.75, n.y)), 1.0))), vec3(4.0));
	sides = max(sides / (sides.x + sides.y + sides.z) - 0.15, 0.0);
	return sides / (sides.x + sides.y + sides.z);
}

#if FAST == 0
// More different grounds than this never meet at one spot.
#if SLOTS > 14
#define MOST 14
#else
#define MOST (SLOTS + 2)
#endif

vec4 read_texture(int i, vec2 uv, vec2 dx, vec2 dy) {
#if STACK == 1
	vec3 at = vec3(uv, float(max(READ(ground_layers, i), 0)));
	return i == 3 ? textureGrad(slope_textures, at, dx, dy) : textureGrad(ground_textures, at, dx, dy);
#else
	// Texture arrays may only be read with a constant index.
	switch (i) {
		case 0: return textureGrad(textures[0], uv, dx, dy);
		case 1: return textureGrad(textures[1], uv, dx, dy);
		case 2: return textureGrad(textures[2], uv, dx, dy);
		case 3: return textureGrad(textures[3], uv, dx, dy);
		case 4: return textureGrad(textures[4], uv, dx, dy);
		case 5: return textureGrad(textures[5], uv, dx, dy);
		case 6: return textureGrad(textures[6], uv, dx, dy);
		case 7: return textureGrad(textures[7], uv, dx, dy);
		case 8: return textureGrad(textures[8], uv, dx, dy);
		case 9: return textureGrad(textures[9], uv, dx, dy);
		case 10: return textureGrad(textures[10], uv, dx, dy);
		case 11: return textureGrad(textures[11], uv, dx, dy);
		case 12: return textureGrad(textures[12], uv, dx, dy);
		case 13: return textureGrad(textures[13], uv, dx, dy);
		case 14: return textureGrad(textures[14], uv, dx, dy);
		case 15: return textureGrad(textures[15], uv, dx, dy);
		default: return textureGrad(ground_textures, vec3(uv, float(max(READ(ground_layers, i), 0))), dx, dy);
	}
#endif
}

// Searches along the view for the spot where it hits the relief. "way" is the offset at full depth.
vec2 shift_by(int pose, vec2 uv, vec2 way, vec2 dx, vec2 dy) {
	// Enough steps that none is longer than one and a half pixels of the relief map (512 wide), otherwise
	// steep steps get streaks. With shallow
	// relief such as grass or asphalt, and where the effect is already fading out, a few are enough.
	int steps = clamp(int(ceil(length(way) * 512.0 / 1.5)), 3, 14);
	float step_size = 1.0 / float(steps);
	float t = 0.0;
	float deep = 1.0 - textureGrad(relief, vec3(uv, float(pose)), dx, dy).b;
	float before = deep;
	for (int k = 0; k < steps && t < deep; k++) {
		before = deep - t;
		t += step_size;
		deep = 1.0 - textureGrad(relief, vec3(uv - way * t, float(pose)), dx, dy).b;
	}
	float afterwards = t - deep;
	return uv - way * (t - step_size * clamp(afterwards / max(afterwards + before, 0.0001), 0.0, 1.0) * step(0.0001, t));
}

vec3 read_rock(int kind, vec2 uv, vec2 dx, vec2 dy) {
	int pose = READ(slope_layers, kind);
	if (pose == -2) {
		return to_linear(slope_colors[kind]);
	}
	return pose < 0 ? to_linear(read_texture(3, uv, dx, dy).rgb) * factors[3] : to_linear(textureGrad(slope_textures, vec3(uv, float(pose)), dx, dy).rgb);
}

// How far the rock protrudes at this spot, read on the wall itself. This decides where grass covers it.
float read_rock_height(int pose, vec3 p, vec3 sides, vec3 ddx, vec3 ddy) {
	float h = 0.0;
	if (sides.y > 0.0) {
		h += textureGrad(relief, vec3(p.xz, float(pose)), ddx.xz, ddy.xz).b * sides.y;
	}
	if (sides.x > 0.0) {
		h += textureGrad(relief, vec3(p.zy, float(pose)), ddx.zy, ddy.zy).b * sides.x;
	}
	if (sides.z > 0.0) {
		h += textureGrad(relief, vec3(p.xy, float(pose)), ddx.xy, ddy.xy).b * sides.z;
	}
	return h;
}

// Projects a slope texture from three directions so that it does not get distorted on cliffs.
vec3 paint_rock(int kind, vec2 world_place, float high, vec3 sides, vec3 ddx, vec3 ddy, vec3 look, float near, out vec3 steepness) {
	float g = READ(slope_layers, kind) == -1 ? READ(texture_sizes, 3) : READ(slope_tiles, kind);
	int pose = READ(slope_relief_layers, kind);
	vec2 uv_top = world_place / g;
	vec2 uv_x = vec2(world_place.y, -high) / g;
	vec2 uv_z = vec2(world_place.x, -high) / g;
	vec2 top_dx = ddx.xz / g;
	vec2 top_dy = ddy.xz / g;
	vec2 x_dx = ddx.zy * vec2(1.0, -1.0) / g;
	vec2 x_dy = ddy.zy * vec2(1.0, -1.0) / g;
	vec2 z_dx = ddx.xy * vec2(1.0, -1.0) / g;
	vec2 z_dy = ddy.xy * vec2(1.0, -1.0) / g;
	if (pose >= 0 && near > 0.01) {
		// Limit it at shallow viewing angles, otherwise the effect smears.
		float depth = READ(slope_relief_depths, kind) * near / g;
		if (sides.y > 0.5) {
			uv_top = shift_by(pose, uv_top, look.xz / max(abs(look.y), 0.28) * depth, top_dx, top_dy);
		} else if (sides.x > sides.z) {
			uv_x = shift_by(pose, uv_x, vec2(look.z, -look.y) / max(abs(look.x), 0.28) * depth, x_dx, x_dy);
		} else {
			uv_z = shift_by(pose, uv_z, vec2(look.x, -look.y) / max(abs(look.z), 0.28) * depth, z_dx, z_dy);
		}
	}
	vec3 f = vec3(0.0);
	steepness = vec3(0.0);
	// Directions that contribute next to nothing cost nothing either.
	if (sides.y > 0.01) {
		f += read_rock(kind, uv_top, top_dx, top_dy) * sides.y;
		if (pose >= 0) {
			vec2 o = textureGrad(relief, vec3(uv_top, float(pose)), top_dx, top_dy).rg * 2.0 - 1.0;
			steepness += vec3(o.x, 0.0, -o.y) * sides.y;
		}
	}
	if (sides.x > 0.01) {
		f += read_rock(kind, uv_x, x_dx, x_dy) * sides.x;
		if (pose >= 0) {
			vec2 x = textureGrad(relief, vec3(uv_x, float(pose)), x_dx, x_dy).rg * 2.0 - 1.0;
			steepness += vec3(0.0, x.y, x.x) * sides.x;
		}
	}
	if (sides.z > 0.01) {
		f += read_rock(kind, uv_z, z_dx, z_dy) * sides.z;
		if (pose >= 0) {
			vec2 z = textureGrad(relief, vec3(uv_z, float(pose)), z_dx, z_dy).rg * 2.0 - 1.0;
			steepness += vec3(z.x, z.y, 0.0) * sides.z;
		}
	}
	steepness *= READ(slope_relief_strengths, kind);
	return f / (sides.x * step(0.01, sides.x) + sides.y * step(0.01, sides.y) + sides.z * step(0.01, sides.z));
}

#if SLOPE_MAP == 1
// The two most important slope textures around a spot and how strongly the second one shows through.
void choose_rock(vec2 p, float unrest, out int first_item, out int second_item, out float share) {
	ivec2 e = ivec2(floor(p));
	vec2 t = fract(p);
	int kinds[4];
	float weights[4] = float[]((1.0 - t.x) * (1.0 - t.y), t.x * (1.0 - t.y), (1.0 - t.x) * t.y, t.x * t.y);
	for (int k = 0; k < 4; k++) {
		kinds[k] = int(round(texelFetch(slope_map, clamp(e + ivec2(k % 2, k / 2), ivec2(0), ivec2(points - 1)), 0).r * 255.0));
	}
	float a = -1.0;
	float b = 0.0;
	first_item = kinds[0];
	second_item = kinds[0];
	for (int k = 0; k < 4; k++) {
		float sum_total = 0.0;
		for (int j = 0; j < 4; j++) {
			sum_total += kinds[j] == kinds[k] ? weights[j] : 0.0;
		}
		if (kinds[k] == first_item) {
			a = max(a, sum_total);
		} else if (sum_total > a) {
			second_item = first_item;
			b = a;
			first_item = kinds[k];
			a = sum_total;
		} else if (sum_total > b) {
			second_item = kinds[k];
			b = sum_total;
		}
	}
	// The border is frayed. The sign depends on the numbers, otherwise it would jump where the two swap roles.
	share = second_item == first_item ? 0.0 : smoothstep(0.38, 0.62, b / max(a + b, 0.001) + unrest * (first_item < second_item ? 1.0 : -1.0));
}
#endif

void fragment() {
	vec2 uv = (ground_pos.xy / cell + 0.5) / float(points);
	vec2 world_place = pos + offset;
	vec2 pos_dx = dFdx(pos); // Inside branches textures need them, there the graphics card does not know them.
	vec2 pos_dy = dFdy(pos);
	vec4 a = texture(ground_a, uv);
	vec4 b = texture(ground_b, uv);
	vec3 n = normalize(incline);
	float coarse = texture(noise, world_place * 0.013).r;
	float average = texture(noise, world_place * 0.071).r;
	float fine = texture(noise, world_place * 0.37).r;

	// Of all grounds usually only one or two lie here. Everything after this only goes through those, "lying" says how many.
	int grounds[MOST];
	float w[MOST];
	int lying = 0;
	float occupied = dot(a, vec4(1.0)) + dot(b.rgb, vec3(1.0)); // The included grounds always exist.
	float others = occupied - a.a; // Everything but meadow and forest floor.
	for (int i = 1; i < 8 && occupied > 0.0; i++) {
		float share = i < 5 ? a[i - 1] : b[i - 5];
		if (share > 0.0) {
			grounds[lying] = i;
			w[lying] = share;
			lying++;
		}
	}
#if SLOTS > 8
	vec4 custom_items[4];
	float customs = 0.0;
	for (int k = 0; k < 4; k++) {
		custom_items[k] = k < more_layers ? texture(ground_more, vec3(uv, float(k))) : vec4(0.0);
		customs += dot(custom_items[k], vec4(1.0));
	}
	others += customs;
	for (int i = 0; i < more_layers * 4 && customs > 0.0; i++) {
		float share = custom_items[i / 4][i % 4];
		int slot = READ(slots, i + 8);
		if (share > 0.0 && slot > 0 && lying < MOST - 3) {
			grounds[lying] = slot;
			w[lying] = share;
			lying++;
			occupied += share;
		}
	}
#endif
	if (occupied < 1.0) {
		grounds[lying] = 0;
		w[lying] = 1.0 - occupied;
		lying++;
	}
#if HARD == 1
	// At a hard edge the road stops instead of blending. Beside it only the other grounds count, as if it were not there.
	float inside;
	float soft;
	float hard = 0.0;
	float curb = 0.0;
	vec3 curb_color = vec3(0.0);
	vec3 curb_tilted = vec3(0.0);
	int next;
	float next_inside;
	vec4 foreign;
	int road = read_hard_edge(pos / cell, pos_dx, pos_dy, inside, soft, next, next_inside, foreign);
	if (road > 0) {
		float part = clamp(inside + 0.5, 0.0, 1.0);
		float next_part = clamp(next_inside + 0.5, 0.0, 1.0);
		float left = max(1.0 - part - next_part, 0.02);
		float beside = 0.0;
		hard = smoothstep(-soft, soft, inside);
		float same = 0.0;
		for (int k = 0; k < lying; k++) {
			w[k] = max(w[k] - (grounds[k] == road ? part : (grounds[k] == next ? next_part : 0.0)), 0.0) / left;
			beside += w[k];
			same += grounds[k] == road ? w[k] : 0.0;
		}
#if CURBS == 1
		curb_color = read_curb(pos / cell, pos_dx, pos_dy, inside, soft, foreign, curb, curb_tilted);
#endif
		curb *= 1.0 - smoothstep(0.3, 0.6, same / max(beside, 0.01)); // Where the same ground goes on beside it, there is none.
		hard = beside < 0.05 ? 1.0 : hard;
		if (hard >= 1.0) {
			grounds[0] = road;
			w[0] = 1.0;
			lying = 1;
		}
	}
#endif

	// Steep slopes become rock.
	float steepness = n.y;
	float cliff = n.y;
	float fringe = 0.0;
	if (n.y < 0.985 && ground_pos.z < 0.0) { // The wall of a pond is rounded at both ends, there only its own direction counts.
		measure_slope(pos / cell, steepness, cliff, fringe);
	}
	float unrest = (average - 0.5) * 0.12;
	// At the edges the grass grows a little way into the rock, and single stones lie in front of it.
	float steep = smoothstep(rock_from + 0.05, rock_from - mix(0.05, 0.16, fringe), steepness + unrest);
	steep = max(steep, smoothstep(0.50, mix(0.40, 0.34, fringe), cliff + unrest));
	steep = rock_from > 0.0 ? max(steep, fringe * smoothstep(0.25, 0.75, fine * 0.6 + average * 0.4) * 0.45) : 0.0;
	float covers = 0.0;
#if SLOPE_MAP == 1
	if (steep > 0.0) {
		covers = read_coverage(pos / cell);
		steep *= 1.0 - covers;
	}
#endif
	if (ground_pos.z >= 0.0) {
		float grown = read_overgrowth(others, world_place);
		grown = max(grown, step(0.75, ground_pos.z) * smoothstep(0.25, 0.65, n.y + (average + fine - 1.0) * 0.5)); // At the foot the bed runs up the wall a little.
		covers = max(covers, grown);
		steep *= 1.0 - grown;
	}
	float mixes = smoothstep(0.0, 0.25, steep) * smoothstep(1.0, 0.75, steep);
	float stones = steep; // The share of the rock.
	int amount = 0; // How many still show.
	for (int k = 0; k < lying; k++) {
		w[k] *= 1.0 - steep;
		if (grounds[k] == 3) {
			w[k] += steep;
			stones = w[k];
		}
		amount += w[k] > 0.0 ? 1 : 0;
	}
	if (steep > 0.0 && stones == steep) { // There was none among them.
		grounds[lying] = 3;
		w[lying] = steep;
		lying++;
		amount++;
	}

	int rock_a = 0;
	int rock_b = 0;
	float rock_share = 0.0;
#if SLOPE_MAP == 1
	if (stones > 0.0) {
		choose_rock(pos / cell + (vec2(average, textureGrad(noise, world_place.yx * 0.083, pos_dx.yx * 0.083, pos_dy.yx * 0.083).r) - 0.5) * 6.0, (fine - 0.5) * 0.5, rock_a, rock_b, rock_share);
	}
#endif
	vec3 rock_color = mix(READ(slope_layers, rock_a) == -1 ? to_linear(colors[3]) : to_linear(slope_colors[rock_a]), READ(slope_layers, rock_b) == -1 ? to_linear(colors[3]) : to_linear(slope_colors[rock_b]), rock_share);

	// Rock is projected from three directions so that it does not get distorted on cliffs.
	vec3 sides = stones > 0.0 || covers > 0.0 ? rock_sides(n) : vec3(0.0, 1.0, 0.0);
	vec3 ddx = dFdx(vec3(pos.x, height, pos.y));
	vec3 ddy = dFdy(vec3(pos.x, height, pos.y));

	// Only the strongest ground wins, and with loose grounds the edge is frayed.
	float sum_total = 1.0;
	if (amount < 2) { // If there is only one ground, there is nothing to blend. That is true for most pixels.
		for (int k = 0; k < lying; k++) {
			w[k] = w[k] > 0.0 ? 1.0 : 0.0;
		}
	} else {
		float high[MOST];
		float largest_item = 0.0;
		for (int k = 0; k < lying; k++) {
			int i = grounds[k];
			float h = i == 0 ? fine : (i == 1 ? 1.0 - average : (i == 2 || i == 4 ? average : (i == 3 || i == 7 || (i > 7 && READ(loose, i)) ? 1.0 - fine : 0.5)));
			if (i == 3 && w[k] > 0.02 && READ(slope_relief_layers, rock_a) >= 0) {
				float g = READ(slope_layers, rock_a) == -1 ? READ(texture_sizes, 3) : READ(slope_tiles, rock_a);
				h = mix(h, read_rock_height(READ(slope_relief_layers, rock_a), vec3(world_place.x, -height, world_place.y) / g, sides, ddx * vec3(1.0, -1.0, 1.0) / g, ddy * vec3(1.0, -1.0, 1.0) / g), 0.7);
			} else if (w[k] > 0.02 && READ(relief_layers, i) >= 0 && READ(texture_sizes, i) > 0.0) {
				// With a real relief, grass grows out of the gaps before it covers the stones.
				h = mix(h, textureGrad(relief, vec3(world_place / READ(texture_sizes, i), float(READ(relief_layers, i))), ddx.xz / READ(texture_sizes, i), ddy.xz / READ(texture_sizes, i)).b, 0.7);
			}
			high[k] = w[k] > 0.0 ? w[k] + (h - 0.5) * mix(0.35, 0.8, mixes) * min(w[k] * 4.0, 1.0) : 0.0;
			largest_item = max(largest_item, high[k]);
		}
		float edge = mix(EDGE, EDGE_ROCK, mixes);
		sum_total = 0.0;
		for (int k = 0; k < lying; k++) {
			w[k] = w[k] > 0.0 ? max(high[k] - largest_item + edge, 0.0) : 0.0;
			sum_total += w[k];
		}
	}
#if HARD == 1
	if (hard > 0.0 && hard < 1.0) { // The pixels exactly on the edge show some of both, otherwise it would be jagged.
		float share = hard * (1.0 - steep);
		bool found = false;
		for (int k = 0; k < lying; k++) {
			w[k] = w[k] / sum_total * (1.0 - share) + (grounds[k] == road ? share : 0.0);
			found = found || grounds[k] == road;
		}
		if (!found) {
			grounds[lying] = road;
			w[lying] = share;
			lying++;
		}
		sum_total = 1.0;
	}
#endif

	vec3 color = vec3(0.0);
	vec3 base_color = vec3(0.0);
	float rough = 0.0;
	vec2 dx = pos_dx;
	vec2 dy = pos_dy;

	// Direction to the camera in map space.
	vec3 look = transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float remote_distance = length(look);
	look /= max(remote_distance, 0.001);
	float near = parallax_range > 0.0 ? 1.0 - smoothstep(0.6, 1.0, remote_distance / parallax_range) : 0.0;
	vec3 bulge = vec3(0.0);

	for (int k = 0; k < lying; k++) {
		if (w[k] <= 0.0) {
			continue;
		}
		int i = grounds[k];
		vec3 f = to_linear(colors[i]);
		float r = i >= 5 && i <= 6 ? 0.86 : 0.95;
		vec3 bed = to_linear(colors[i]);
		if (i == 3) {
			vec3 steepness;
			f = paint_rock(rock_a, world_place, height, sides, ddx, ddy, look, near, steepness);
#if SLOPE_MAP == 1
			if (rock_share > 0.01) {
				vec3 other;
				f = mix(f, paint_rock(rock_b, world_place, height, sides, ddx, ddy, look, near, other), rock_share);
				steepness = mix(steepness, other, rock_share);
			}
#endif
			bulge += steepness * w[k];
			bed = rock_color;
		} else if (READ(with_texture, i)) {
			float g = READ(texture_sizes, i);
			int pose = READ(relief_layers, i);
			vec2 uv_top = world_place / g;
			if (pose >= 0 && near > 0.01) {
				float depth = READ(relief_depths, i) * near / g;
				// Limit it at shallow viewing angles, otherwise the effect smears.
				uv_top = shift_by(pose, uv_top, look.xz / max(abs(look.y), 0.28) * depth, dx / g, dy / g);
			}
			vec3 steepness = vec3(0.0);
			f = to_linear(read_texture(i, uv_top, dx / g, dy / g).rgb);
			if (pose >= 0) {
				vec2 o = textureGrad(relief, vec3(uv_top, float(pose)), dx / g, dy / g).rg * 2.0 - 1.0;
				steepness = vec3(o.x, 0.0, -o.y);
			}
			if (covers > 0.0 && sides.y < 0.95) {
				// Painted onto a slope: Projected from above, the texture would be drawn down the wall in streaks.
				f *= sides.y;
				steepness *= sides.y;
				if (sides.x > 0.0) {
					f += to_linear(read_texture(i, vec2(world_place.y, -height) / g, ddx.zy * vec2(1.0, -1.0) / g, ddy.zy * vec2(1.0, -1.0) / g).rgb) * sides.x;
				}
				if (sides.z > 0.0) {
					f += to_linear(read_texture(i, vec2(world_place.x, -height) / g, ddx.xy * vec2(1.0, -1.0) / g, ddy.xy * vec2(1.0, -1.0) / g).rgb) * sides.z;
				}
			}
			bulge += steepness * READ(relief_strengths, i) * w[k];
			f *= factors[i];
		} else {
			f *= mix(0.85, 1.14, average) * mix(0.92, 1.07, fine);
		}
		// Large patches of varying brightness so that the tiles do not repeat visibly.
		f *= mix(0.90, 1.09, smoothstep(0.3, 0.7, coarse));
		color += f * w[k];
		base_color += bed * w[k];
		rough += r * w[k];
	}
	color /= sum_total;
	rough /= sum_total;

	bulge /= sum_total;
#if HARD == 1
	curb *= 1.0 - steep;
	color = mix(color, curb_color, curb);
	bulge = mix(bulge, curb_tilted, curb);
#endif

	// Tint: The hue changes, the pattern of the ground stays.
	vec4 tone = texture(tint, uv);
	if (tone.a > 0.004) {
		const vec3 BRIGHT = vec3(0.2126, 0.7152, 0.0722);
		float pattern = clamp(dot(color, BRIGHT) / max(dot(base_color / sum_total, BRIGHT), 0.01), 0.4, 1.7);
		color = mix(color, pow(tone.rgb / tone.a, vec3(2.2)) * pattern, tone.a);
	}

	vec3 glowing;
	color = paint_overlays(color, n, glowing);
	EMISSION = for_image(glowing);

	vec3 bulged = normalize(n + bulge);
#if SEA == 1
	float smooth_surface = 0.0;
	float required = texture(dampness, uv).r * 2.0;
	if (required < 1.9 && sea_height > 0.0) {
		// Where the last wave was, the sand is dark and dries until the next one comes.
		float t = sea_beat + sea_offset(world_place);
		float u = t - floor(t);
		float soft = 0.03 + (fine - 0.5) * 0.05;
		float now = 1.0 - smoothstep(-soft, soft, required - sea_runout(world_place));
		float these = 1.0 - smoothstep(-soft, soft, required - sea_height * SEA_PEAK * sea_strength(floor(t), world_place));
		float latest = 1.0 - smoothstep(-soft, soft, required - sea_height * SEA_PEAK * sea_strength(floor(t) - 1.0, world_place));
		smooth_surface = max(now, max(latest * mix(0.45, 0.0, u), u < 0.3 ? 0.0 : these * mix(1.0, 0.45, (u - 0.3) / 0.7)));
		color *= mix(1.0, 0.42, smooth_surface);
		bulged = normalize(mix(bulged, n, smooth_surface * 0.6));
	}
	rough = mix(rough, 0.42, smooth_surface);
#endif
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * bulged, 0.0)).xyz);
	ALBEDO = for_image(color);
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}

#else

// For phones: the same picture with a fraction of the work. At most two grounds per pixel, one slope texture, no
// parallax. This part avoids arrays such as float w[SLOTS] altogether: Phones put them in
// main memory, and that alone made the ground many times slower.

const float RELIEF_FROM = 14.0; // The relief fades out at this distance in meters.
const float RELIEF_TO = 22.0;
const float RELIEF_BEYOND = 0.029; // Anything shallower is dropped: Grass, dirt and asphalt look almost the same without it, paving does not.

// Mipmap level of an image one pixel wide. On top comes the size of the real one, see "tiers" and RELIEF_TIER.
// Phones read much faster with a precomputed level than with textureGrad().
float tier_for(vec2 dx, vec2 dy) {
	return 0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 1e-12));
}

// Remembers the two strongest grounds.
void take(int i, float share, inout ivec2 index, inout vec2 w) {
	if (share > w.x) {
		index = ivec2(i, index.x);
		w = vec2(share, w.x);
	} else if (share > w.y) {
		index.y = i;
		w.y = share;
	}
}

float unevenness(int i, float average, float fine) {
	if (i >= 8) {
		return READ(loose, i) ? 1.0 - fine : 0.5;
	}
	return i == 0 ? fine : (i == 1 ? 1.0 - average : (i == 2 || i == 4 ? average : (i == 3 || i == 7 ? 1.0 - fine : 0.5)));
}

// Color of a ground. "steepness" and "high" come from the relief, "near" fades it out.
vec3 get_ground(int i, vec2 world_place, vec2 dx, vec2 dy, float average, float fine, float near, out vec3 steepness, inout float high) {
	steepness = vec3(0.0);
	if (!READ(with_texture, i)) {
		return to_linear(colors[i]) * mix(0.85, 1.14, average) * mix(0.92, 1.07, fine);
	}
	float g = 1.0 / READ(texture_sizes, i);
	float step_height = tier_for(dx * g, dy * g);
	int pose = READ(relief_layers, i);
	if (pose >= 0 && near > 0.0 && READ(relief_depths, i) >= RELIEF_BEYOND) {
		vec3 r = textureLod(relief, vec3(world_place * g, float(pose)), step_height + RELIEF_TIER).rgb;
		steepness = vec3(r.r * 2.0 - 1.0, 0.0, 1.0 - r.g * 2.0) * READ(relief_strengths, i) * near;
		high = mix(high, r.b, 0.7 * near);
	}
	return to_linear(textureLod(ground_textures, vec3(world_place * g, float(max(READ(ground_layers, i), 0))), step_height + tiers.x).rgb) * factors[i];
}

// Rock from the directions that really count here, usually it is only one.
vec3 get_rock(int kind, vec3 p, vec3 ddx, vec3 ddy, vec3 n, float near, out vec3 steepness, inout float high) {
	int pose = READ(slope_layers, kind);
	int depth = near > 0.0 ? READ(slope_relief_layers, kind) : -1;
	float g = 1.0 / (pose == -1 ? READ(texture_sizes, 3) : READ(slope_tiles, kind));
	float plane = float(pose == -1 ? max(READ(ground_layers, 3), 0) : max(pose, 0));
	vec3 sides = rock_sides(n);
	vec3 f = vec3(0.0);
	float b = 0.0;
	steepness = vec3(0.0);
	p *= g;
	ddx *= g;
	ddy *= g;
	if (sides.y > 0.0) {
		float step_height = tier_for(ddx.xz, ddy.xz);
		f += to_linear(textureLod(slope_textures, vec3(p.xz, plane), step_height + tiers.y).rgb) * sides.y;
		if (depth >= 0) {
			vec3 r = textureLod(relief, vec3(p.xz, float(depth)), step_height + RELIEF_TIER).rgb;
			steepness += vec3(r.r * 2.0 - 1.0, 0.0, 1.0 - r.g * 2.0) * sides.y;
			b += r.b * sides.y;
		}
	}
	if (sides.x > 0.0) {
		float step_height = tier_for(ddx.zy, ddy.zy);
		f += to_linear(textureLod(slope_textures, vec3(p.zy, plane), step_height + tiers.y).rgb) * sides.x;
		if (depth >= 0) {
			vec3 r = textureLod(relief, vec3(p.zy, float(depth)), step_height + RELIEF_TIER).rgb;
			steepness += vec3(0.0, r.g * 2.0 - 1.0, r.r * 2.0 - 1.0) * sides.x;
			b += r.b * sides.x;
		}
	}
	if (sides.z > 0.0) {
		float step_height = tier_for(ddx.xy, ddy.xy);
		f += to_linear(textureLod(slope_textures, vec3(p.xy, plane), step_height + tiers.y).rgb) * sides.z;
		if (depth >= 0) {
			vec3 r = textureLod(relief, vec3(p.xy, float(depth)), step_height + RELIEF_TIER).rgb;
			steepness += vec3(r.r * 2.0 - 1.0, r.g * 2.0 - 1.0, 0.0) * sides.z;
			b += r.b * sides.z;
		}
	}
	if (depth >= 0) {
		steepness *= READ(slope_relief_strengths, kind) * near;
		high = mix(high, b, 0.7 * near);
	}
	return pose == -2 ? to_linear(slope_colors[kind]) : f * (pose == -1 ? factors[3] : vec3(1.0));
}

void fragment() {
	vec2 uv = (ground_pos.xy / cell + 0.5) / float(points);
	vec2 world_place = pos + offset;
	vec3 n = normalize(incline);
	float coarse = texture(noise, world_place * 0.013).r;
	float average = texture(noise, world_place * 0.071).r;
	float fine = texture(noise, world_place * 0.37).r;
	vec3 pose = vec3(pos.x, height, pos.y);
	vec3 ddx = dFdx(pose);
	vec3 ddy = dFdy(pose);

	vec4 a = texture(ground_a, uv);
	vec4 b = texture(ground_b, uv);
	ivec2 index = ivec2(0);
	vec2 w = vec2(0.0);
	float occupied = dot(a, vec4(1.0)) + dot(b.rgb, vec3(1.0)); // The eight included grounds always exist.
	float others = occupied - a.a; // Everything but meadow and forest floor.
#if HARD == 1
	// As in the full version: Beside a hard edge only the other grounds count.
	float inside;
	float soft;
	float hard = 0.0;
	float part = 0.0;
	float curb = 0.0;
	vec3 curb_color = vec3(0.0);
	vec3 curb_tilted = vec3(0.0);
	int next;
	float next_inside;
	vec4 foreign;
	float next_part = 0.0;
	int road = read_hard_edge(pos / cell, ddx.xz, ddy.xz, inside, soft, next, next_inside, foreign);
	if (road > 0) {
		part = clamp(inside + 0.5, 0.0, 1.0);
		next_part = clamp(next_inside + 0.5, 0.0, 1.0);
		hard = smoothstep(-soft, soft, inside);
	}
	float left = max(1.0 - part - next_part, 0.02);
#define BESIDE(four, numbers) (max((four) - part * vec4(equal(numbers, ivec4(road))) - next_part * vec4(equal(numbers, ivec4(next))), 0.0) / left)
#else
	const float left = 1.0;
#define BESIDE(four, numbers) (four)
#endif
	a = BESIDE(a, ivec4(1, 2, 3, 4));
	b = BESIDE(b, ivec4(5, 6, 7, -1));
	take(1, a.r, index, w);
	take(2, a.g, index, w);
	take(4, a.a, index, w);
	take(5, b.r, index, w);
	take(6, b.g, index, w);
	take(7, b.b, index, w);
	float stones = a.b;
#if SLOTS > 8
	// Layer by layer: Phones become much slower when they have to keep all the shares at the same time.
	for (int k = 0; k < more_layers; k++) {
		vec4 four = textureLod(ground_more, vec3(uv, float(k)), 0.0);
		float there = dot(four, vec4(1.0));
		if (there > 0.0) {
			others += there;
			four *= vec4(greaterThan(slots[k + 2], ivec4(0)));
			occupied += dot(four, vec4(1.0));
			four = BESIDE(four, slots[k + 2]);
			take(k * 4 + 8, four.r, index, w);
			take(k * 4 + 9, four.g, index, w);
			take(k * 4 + 10, four.b, index, w);
			take(k * 4 + 11, four.a, index, w);
		}
	}
#endif
	take(0, max(0.0, 1.0 - occupied) / left, index, w);
	index = ivec2(READ(slots, index.x), READ(slots, index.y));

	// Steep slopes become rock.
	float steepness = n.y;
	float cliff = n.y;
	float fringe = 0.0;
	if (n.y < 0.985 && ground_pos.z < 0.0) { // The wall of a pond is rounded at both ends, there only its own direction counts.
		measure_slope(pos / cell, steepness, cliff, fringe);
	}
	float unrest = (average - 0.5) * 0.12;
	float steep = smoothstep(rock_from + 0.05, rock_from - mix(0.05, 0.16, fringe), steepness + unrest);
	steep = max(steep, smoothstep(0.50, mix(0.40, 0.34, fringe), cliff + unrest));
	steep = rock_from > 0.0 ? max(steep, fringe * smoothstep(0.25, 0.75, fine * 0.6 + average * 0.4) * 0.45) : 0.0;
	float covers = 0.0;
#if SLOPE_MAP == 1
	if (steep > 0.0) {
		covers = read_coverage(pos / cell);
		steep *= 1.0 - covers;
	}
#endif
	if (ground_pos.z >= 0.0) {
		float grown = read_overgrowth(others, world_place);
		grown = max(grown, step(0.75, ground_pos.z) * smoothstep(0.25, 0.65, n.y + (average + fine - 1.0) * 0.5)); // At the foot the bed runs up the wall a little.
		covers = max(covers, grown);
		steep *= 1.0 - grown;
	}
	float mixes = smoothstep(0.0, 0.25, steep) * smoothstep(1.0, 0.75, steep);

	float rest = 1.0 - steep;
#if HARD == 1
	if (road > 0) {
#if CURBS == 1
		curb_color = read_curb(pos / cell, ddx.xz, ddy.xz, inside, soft, foreign, curb, curb_tilted);
#endif
		curb *= index.x == road ? 1.0 - smoothstep(0.3, 0.6, w.x) : 1.0; // Where the same ground goes on beside it, there is none.
		hard = max(w.x, stones) < 0.05 ? 1.0 : hard;
		if (hard >= 1.0) {
			index = ivec2(road);
			w = vec2(1.0, 0.0);
			stones = 0.0;
		}
	}
#endif
	w *= rest;
	// Rock also counts where only the steepness brings it out.
	float rock = stones * rest + steep;
	if (rock > w.x) {
		index = ivec2(3, index.x);
		w = vec2(rock, w.x);
	} else if (rock > w.y) {
		index.y = 3;
		w.y = rock;
	}

	float edge = mix(EDGE, EDGE_ROCK, mixes);
	vec2 lift = mix(0.35, 0.8, mixes) * min(w * 4.0, 1.0);
	// If the second ground cannot show through here at all, it is not even read.
	bool two = w.y > 0.0 && w.y + lift.y * 0.5 + edge > w.x - lift.x * 0.5;
#if HARD == 1
	bool on_edge = hard > 0.0 && hard < 1.0 && steep < 0.5;
	if (on_edge) {
		index.y = road;
		two = true;
	}
#endif
	float near = 1.0 - smoothstep(RELIEF_FROM, RELIEF_TO, length(VERTEX));
	vec2 high = vec2(unevenness(index.x, average, fine), unevenness(index.y, average, fine));

	vec3 rock_color = vec3(0.0);
	vec3 rock_bed = vec3(0.0);
	vec3 rock_bulge = vec3(0.0);
	float rock_high = 1.0 - fine;
	if (index.x == 3 || (two && index.y == 3)) {
		int kind = 0;
#if SLOPE_MAP == 1
		// The noise frays the border between two slope textures.
		vec2 p = pos / cell + (vec2(average, fine) - 0.5) * 4.0;
		kind = int(round(texelFetch(slope_map, clamp(ivec2(round(p)), ivec2(0), ivec2(points - 1)), 0).r * 255.0));
#endif
		rock_color = get_rock(kind, vec3(world_place.x, -height, world_place.y), ddx * vec3(1.0, -1.0, 1.0), ddy * vec3(1.0, -1.0, 1.0), n, near, rock_bulge, rock_high);
		rock_bed = READ(slope_layers, kind) == -1 ? to_linear(colors[3]) : to_linear(slope_colors[kind]);
	}
	// Ground painted onto a slope lies on the wall, not projected from above, otherwise its texture would be drawn down it in streaks.
	vec2 flat_amount = world_place;
	vec2 flat_dx = ddx.xz;
	vec2 flat_dy = ddy.xz;
	if (covers > 0.0) {
		vec3 sides = rock_sides(n);
		if (max(sides.x, sides.z) > sides.y) {
			bool from_x = sides.x > sides.z;
			flat_amount = vec2(from_x ? world_place.y : world_place.x, -height);
			flat_dx = vec2(from_x ? ddx.z : ddx.x, -ddx.y);
			flat_dy = vec2(from_x ? ddy.z : ddy.x, -ddy.y);
		}
	}
	vec3 color = rock_color;
	vec3 bed = rock_bed;
	vec3 bulge = rock_bulge;
	if (index.x == 3) {
		high.x = rock_high;
	} else {
		color = get_ground(index.x, flat_amount, flat_dx, flat_dy, average, fine, near, bulge, high.x);
		bed = to_linear(colors[index.x]);
	}
	if (two) {
		vec3 color_b = rock_color;
		vec3 bed_b = rock_bed;
		vec3 bulge_b = rock_bulge;
		if (index.y == 3) {
			high.y = rock_high;
		} else {
			color_b = get_ground(index.y, flat_amount, flat_dx, flat_dy, average, fine, near, bulge_b, high.y);
			bed_b = to_linear(colors[index.y]);
		}
		vec2 h = w + (high - 0.5) * lift;
		h = max(h - max(h.x, h.y) + edge, 0.0);
		float share = h.y / (h.x + h.y);
#if HARD == 1
		share = on_edge ? hard : share;
#endif
		color = mix(color, color_b, share);
		bed = mix(bed, bed_b, share);
		bulge = mix(bulge, bulge_b, share);
	}
	color *= mix(0.90, 1.09, smoothstep(0.3, 0.7, coarse));

#if HARD == 1
	curb *= rest;
	color = mix(color, curb_color, curb);
	bulge = mix(bulge, curb_tilted, curb);
#endif
#if TINT == 1
	vec4 tone = texture(tint, uv);
	if (tone.a > 0.004) {
		const vec3 BRIGHT = vec3(0.2126, 0.7152, 0.0722);
		float pattern = clamp(dot(color, BRIGHT) / max(dot(bed, BRIGHT), 0.01), 0.4, 1.7);
		color = mix(color, pow(tone.rgb / tone.a, vec3(2.2)) * pattern, tone.a);
	}
#endif
#if DISPLAYS == 1
	vec3 glowing;
	color = paint_overlays(color, n, glowing);
	EMISSION = for_image(glowing);
#endif
	vec3 bulged = mat3(MODEL_MATRIX) * normalize(n + bulge);
#if LIGHTPROOF == 1
	// 0.018 is the faint sheen of the sky that Godot otherwise adds to fully rough surfaces by itself.
	EMISSION = (color + 0.018) * mix(sky_side, sky_top, clamp(bulged.y, 0.0, 1.0));
#endif
	NORMAL = normalize((VIEW_MATRIX * vec4(bulged, 0.0)).xyz);
	ALBEDO = for_image(color);
	ROUGHNESS = 1.0;
}
#endif
