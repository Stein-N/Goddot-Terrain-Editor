@tool
extends MeshInstance3D
## All waterfalls of a map in one mesh, along with their boulders and spray.

const Template := preload("terrain_template.gd")
const Rocks := preload("terrain_rocks.gd")
const CELL := TerrainData.CELL
const STEP_HEIGHT := preload("terrain_water.gd").STEP_HEIGHT
const NO_WATER := TerrainData.NO_WATER
const SHADER := preload("shader/waterfall.gdshader")
const ROCK_SHADER := preload("shader/rocks.gdshader")
## The water starts to pull this far before the edge and calms down this far behind the impact.
const LEAD_TIME := 6.0
const SHORE_BEFORE_RIM := 0.8 ## The shore still stands this far before the edge; closer than that it already breaks away with it.
const OUTFLOW := 5.0
const TEMPO := 2.2 ## Meters per second at the edge.

static var _mist_mesh: QuadMesh
static var _drops_of_mesh: SphereMesh

var terrain: TerrainWorld
var data: TerrainData:
	get: return terrain.data
var material: ShaderMaterial
var rock_material: ShaderMaterial
var rock_fades := {} ## [of, bis] -> copy of it for one LOD level.
var _rock_tiers := {} ## Shape -> its LOD levels.
var rock_body: StaticBody3D
var list: Array[Dictionary] = [] ## Visible waterfalls, see search().


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = 1 # Draw before the water surface behind it.
	material_override = material
	rock_material = ShaderMaterial.new()
	rock_material.shader = ROCK_SHADER


func clear() -> void:
	for child in get_children(true):
		remove_child(child)
		child.queue_free()
	mesh = null
	list = []
	rock_body = null
	rock_fades.clear()


## Every river speeds up toward the edge; at the foot, the water pushes away from the waterfall.
static func current_at(f: Dictionary, p: Vector2, mirror: float, v: Vector2) -> Vector2:
	var front_side: Vector2 = f.front_side
	var dist: Vector2 = p - f.center
	var half: float = f.a.distance_to(f.b) * 0.5
	var crosswise := dist.dot(Vector2(front_side.y, -front_side.x))
	var way := dist.dot(front_side)
	if way > -LEAD_TIME and _before_rim(f, way, mirror):
		var d := maxf(-way, 0.0)
		var proximity := (1.0 - smoothstep(0.5, LEAD_TIME, d)) * (1.0 - smoothstep(half, half + 1.0, absf(crosswise)))
		return v.lerp(front_side * lerpf(TEMPO, 0.7, d / LEAD_TIME), proximity)
	if way < OUTFLOW + f.broad and _in_basin(f, way, mirror):
		var rest := Vector2(crosswise - clampf(crosswise, -half, half), maxf(way - f.broad, 0.0))
		var proximity := 1.0 - smoothstep(0.0, OUTFLOW, rest.length())
		var further := (front_side * (rest.y + 0.3) + Vector2(front_side.y, -front_side.x) * rest.x).normalized()
		return v.lerp(further * 1.6, proximity)
	return v


## Does water at this height belong to the river before the edge? That one may drop steeply toward it; "way" counts forward.
static func _before_rim(f: Dictionary, way: float, mirror: float) -> bool:
	return way < 1.0 and mirror > f.top - STEP_HEIGHT and mirror < f.top + STEP_HEIGHT + maxf(-way, 0.0) * 0.5


## And does it belong to the pool at the foot? It can continue steeply from there, too.
static func _in_basin(f: Dictionary, way: float, mirror: float) -> bool:
	return way > -1.0 and mirror < f.bottom + STEP_HEIGHT and mirror > f.bottom - STEP_HEIGHT - maxf(way, 0.0) * 0.5


## Number of the block the nearest waterfall is in. That way each one stays in one piece.
func _block_at(pos: Vector2) -> int:
	var near := INF
	var center := pos
	for f in list:
		var spacing := pos.distance_squared_to(f.center)
		if spacing < near:
			near = spacing
			center = f.center
	return terrain._block_at(center)


## Collects the visible waterfalls. Without water above and below they disappear by themselves.
## Returns the blocks whose water surface moves differently as a result.
func search() -> PackedInt32Array:
	var previous := list
	list = []
	for i in range(0, data.falls.size(), 4):
		var a := Vector2(data.falls[i], data.falls[i + 1])
		var b := Vector2(data.falls[i + 2], data.falls[i + 3])
		var front_side := TerrainData.right_of(a, b)
		var center := (a + b) * 0.5
		var top := terrain._water.mirror_around(center, -front_side)
		var bottom := terrain._water.mirror_around(center, front_side)
		if top == NO_WATER or bottom == NO_WATER or top - bottom < STEP_HEIGHT:
			continue
		# As wide as the water in the river, not as the brush: the embankment takes away part of it.
		var lengthwise := Vector2(front_side.y, -front_side.x)
		var range_m := a.distance_to(b) * 0.5 + 1.0
		var left := _shore_at_rim(center, front_side, -lengthwise, top, range_m)
		var right := _shore_at_rim(center, front_side, lengthwise, top, range_m)
		# On a steep slope there is no shore at the sides. Then it is as wide as the waterfall that feeds it.
		var free_slot := left >= range_m or right >= range_m
		if free_slot:
			var max_count := range_m - 1.0
			for f in list:
				if absf(f.bottom - top) < STEP_HEIGHT and f.center.distance_to(center) < range_m + 4.0:
					max_count = minf(max_count, f.a.distance_to(f.b) * 0.5)
			left = minf(left, max_count)
			right = minf(right, max_count)
		if left + right < 0.4:
			continue
		a = center - lengthwise * left
		b = center + lengthwise * right
		center = (a + b) * 0.5
		# What the river brings goes over the edge: the deeper and faster it is, the thicker and farther it falls.
		var depth := 0.0
		for d: float in [0.8, 1.4, 2.0]:
			depth = maxf(depth, top - data.height_at(center - front_side * d))
		var tempo := maxf(data.current_at(center - front_side * 2.0).length(), 0.5)
		var thick := clampf(depth * 0.85 * pow(tempo, 0.35), 0.25, 2.6) * terrain.waterfall_thickness
		thick = minf(thick, maxf((top - bottom) * 0.45, 0.3)) # Small steps stay flat.
		var broad := 0.85 + minf((top - bottom) * 0.07, 0.45) + thick * 0.8
		# On a steep slope the pool is short. It lands in it and not beyond the next edge.
		var basin := 1.0
		while basin < broad + 0.6 and data.water_at(center + front_side * basin) > bottom - STEP_HEIGHT:
			basin += 0.1
		broad = clampf(basin - 0.6, minf(broad, 1.0), broad)
		list.append({ shore = [_last_shore(center, front_side, -lengthwise, top, (left + right) * 0.5), _last_shore(center, front_side, lengthwise, top, (left + right) * 0.5)], a = a, b = b, front_side = front_side, center = center, top = top, bottom = bottom, thick = thick, broad = broad })
	var out := PackedInt32Array()
	for f in previous + list:
		if f in previous and f in list:
			continue
		for i in terrain._water.surfaces.size():
			if i not in out and _reaches_to(f, i):
				out.append(i)
	return out


## Distance from the center of the waterfall to the bank of the river, measured just before the edge and extended up to it.
func _shore_at_rim(center: Vector2, front_side: Vector2, side: Vector2, mirror: float, range_m: float) -> float:
	var near := _up_to_shore(center - front_side * SHORE_BEFORE_RIM, side, mirror, range_m)
	var remote := _up_to_shore(center - front_side * SHORE_BEFORE_RIM * 2.0, side, mirror, range_m)
	# If the bank right at the edge is even narrower, that applies.
	var rim := minf(_up_to_shore(center - front_side * 0.4, side, mirror, range_m), _up_to_shore(center - front_side * 0.1, side, mirror, range_m))
	return clampf(minf(near + clampf(near - remote, -0.5, 0.5), rim), 0.0, range_m)


## Last spot before the edge where there is still a bank on this side: x distance from the center, y distance to the
## edge. On a steep slope it breaks away earlier. If there is none anywhere, the river is as wide as the waterfall.
func _last_shore(center: Vector2, front_side: Vector2, side: Vector2, mirror: float, half: float) -> Vector2:
	for k in 9:
		var way := SHORE_BEFORE_RIM + k * 0.2
		var crosswise := _up_to_wet_shore(center - front_side * way, side, mirror, half + 1.0)
		if crosswise < INF:
			return Vector2(minf(crosswise, half + 0.6), way)
	return Vector2(half, SHORE_BEFORE_RIM)


## Like _up_to_shore(), but INF if the water already ends before that: then it is just the next bump in the slope.
func _up_to_wet_shore(of: Vector2, side: Vector2, mirror: float, range_m: float) -> float:
	var crosswise := _up_to_shore(of, side, mirror, range_m)
	return crosswise if crosswise < range_m and data.water_at(of + side * maxf(crosswise - 0.35, 0.0)) > NO_WATER else INF


## Bank line on the stretch after that: distance from the center of the waterfall, continued straight to its border at the
## edge. The ground has already broken away there, but river and sheet still have to meet at the same border.
static func _shore_at(f: Dictionary, crosswise: float, way: float) -> float:
	var shore: Vector2 = f.shore[int(crosswise > 0.0)]
	return lerpf(shore.x, f.a.distance_to(f.b) * 0.5, clampf(way / shore.y + 1.0, 0.0, 1.0))


func _up_to_shore(of: Vector2, side: Vector2, mirror: float, range_m: float) -> float:
	var d := 0.0
	while d < range_m and data.height_at(of + side * d) < mirror:
		d += 0.05
	return minf(d, range_m)


func reach(f: Dictionary) -> float:
	return f.a.distance_to(f.b) * 0.5 + maxf(LEAD_TIME, OUTFLOW + f.broad) + 1.0


func _reaches_to(f: Dictionary, block: int) -> bool:
	return Rect2(terrain._tile_start(block) - Vector2.ONE * data.size * 0.5, Vector2.ONE * terrain.grid_size).grow(reach(f)).has_point(f.center)


func at(block: int) -> Array[Dictionary]:
	return list.filter(func(f: Dictionary) -> bool: return _reaches_to(f, block))


## Seconds the water in the river still needs to reach the edge, negative. It gets faster from 0.7 m/s.
static func _time_before(spacing: float) -> float:
	var incline := (TEMPO - 0.7) / LEAD_TIME
	if spacing > LEAD_TIME:
		return _time_before(LEAD_TIME) - (spacing - LEAD_TIME) / 0.7
	return log((TEMPO - incline * spacing) / TEMPO) / incline


## Motion of a water point before and behind the waterfalls: for each path crosswise position, time, proximity and foam.
static func append_current(before: PackedFloat32Array, afterwards: PackedFloat32Array, falls: Array[Dictionary], point: Vector3) -> void:
	var v := PackedFloat32Array([0, 0, 0, 0])
	var n := PackedFloat32Array([0, 0, 0, 0])
	var pos := Vector2(point.x, point.z)
	for f in falls:
		var front_side: Vector2 = f.front_side
		var lengthwise := Vector2(front_side.y, -front_side.x)
		var half: float = f.a.distance_to(f.b) * 0.5
		var dist: Vector2 = pos - f.center
		var crosswise := dist.dot(lengthwise)
		var way := dist.dot(front_side)
		if _before_rim(f, way, point.y):
			var d := maxf(-way, 0.0)
			var side := 1.0 - smoothstep(half + 0.5, half + 3.0, absf(crosswise))
			var proximity := (1.0 - smoothstep(LEAD_TIME * 0.25, LEAD_TIME, d)) * side
			if proximity > v[2] or v[1] == 0.0:
				v = PackedFloat32Array([crosswise + f.center.x, _time_before(d), proximity, (1.0 - smoothstep(0.0, 3.0, d)) * 0.45 * side])
		elif _in_basin(f, way, point.y):
			# From the impact the water runs forward and, around the ends, away to the outside.
			var rest := Vector2(crosswise - clampf(crosswise, -half, half), maxf(way - f.broad, 0.0))
			var d := rest.length()
			var arc := atan2(rest.x, rest.y + 0.3) * 1.5
			var proximity := 1.0 - smoothstep(0.3, OUTFLOW, d)
			if proximity > n[2] or n[1] == 0.0:
				# It slows down: the root stretches the pattern close to the impact and compresses it farther out.
				n = PackedFloat32Array([clampf(crosswise, -half, half) + arc + f.center.y, 0.01 + d / 1.6 + d * d * 0.09, proximity, 0])
	before.append_array(v)
	afterwards.append_array(n)


## Distance of a water point to the border of the waterfall, negative beside it and from the edge on. At the edge no bank holds the river any more; its
## corners would otherwise hang in the air beside the sheet.
static func slot_at(f: Dictionary, point: Vector3) -> float:
	var dist := Vector2(point.x, point.z) - f.center as Vector2
	var way := dist.dot(f.front_side)
	var crosswise := dist.dot(Vector2(f.front_side.y, -f.front_side.x))
	if way < -f.shore[int(crosswise > 0.0)].y or absf(crosswise) > f.a.distance_to(f.b) * 0.5 + 2.0 or not _before_rim(f, way, point.y):
		return INF
	# The last stretch is carried by the sheet alone; there the surface ends in steps.
	return minf(_shore_at(f, crosswise, way) - absf(crosswise), -0.1 - way)


## Height of the visible water surface before the edge, x forward and crosswise in meters. Beside the water, the nearest
## spot toward the center applies. Calculates with the same triangles and added corners as build() in terrain_water.gd.
func _level_before_rim(f: Dictionary, crosswise: float, x: float) -> float:
	var lengthwise := Vector2(f.front_side.y, -f.front_side.x)
	var n := data.points()
	for share: float in [1.0, 0.85, 0.7, 0.5, 0.25, 0.0]:
		var pos: Vector2 = (f.center + lengthwise * crosswise * share + f.front_side * x) / CELL + Vector2.ONE * (n - 1) * 0.5
		var corner := Vector2i(pos.floor())
		if not Rect2i(0, 0, n - 1, n - 1).has_point(corner):
			continue
		var i := corner.y * n + corner.x
		var w := [data.water[i], data.water[i + 1], data.water[i + n], data.water[i + n + 1]]
		var replacement: float = w.max()
		w = w.map(func(y: float) -> float: return y if y > NO_WATER else replacement)
		if terrain._water.is_step(w[0], w[1], w[2], w[3]) or w.any(func(y: float) -> bool: return not _before_rim(f, x, y)):
			continue
		var t := pos - Vector2(corner)
		if t.x + t.y <= 1.0:
			return w[0] + (w[1] - w[0]) * t.x + (w[2] - w[0]) * t.y
		return w[3] + (w[2] - w[3]) * (1.0 - t.x) + (w[1] - w[3]) * (1.0 - t.y)
	return f.top


## Height at which a waterfall ends: just below the lowest water level at its foot.
func _diving_depth(f: Dictionary) -> float:
	var lengthwise := Vector2(f.front_side.y, -f.front_side.x)
	var half: float = f.a.distance_to(f.b) * 0.5
	var mirror: float = f.bottom
	for x: float in [f.broad, f.broad + 0.7]:
		for crosswise: float in [-0.9, -0.45, 0.0, 0.45, 0.9]:
			var w := data.water_at(f.center + lengthwise * half * crosswise + f.front_side * x)
			if w > f.bottom - STEP_HEIGHT: # Any lower, the next waterfall begins.
				mirror = minf(mirror, w)
	# The shader pushes the bulges out diagonally upward, the more so the flatter the water hits.
	var slanted: float = (f.broad - 0.55) / (2.0 * (f.top - f.bottom))
	return mirror - 0.2 - 0.82 * minf(f.thick / 0.56, 1.0) * slanted / sqrt(1.0 + slanted * slanted)


## Builds the waterfalls: a sheet that already begins on the river, lays itself over the edge and falls freely.
func build() -> void:
	mesh = null
	for child in get_children():
		remove_child(child)
		child.queue_free()
	rock_body = null
	var positions := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bounds := PackedVector2Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var body := PackedFloat32Array()
	var back_side := PackedVector3Array()
	var indices := PackedInt32Array()
	var rear := PackedInt32Array() # Back side, only behind the edge.
	for f in list:
		var front_side: Vector2 = f.front_side
		var top: float = f.top
		var bottom: float = f.bottom
		var broad: float = f.broad
		var drop := top - bottom
		var width: float = f.a.distance_to(f.b)
		var v3 := Vector3(front_side.x, 0, front_side.y)
		var lengthwise := Vector2(front_side.y, -front_side.x)
		var foot := Transform3D(Basis(Vector3(lengthwise.x, 0, lengthwise.y), Vector3.UP, v3), Vector3(f.center.x, bottom + 0.1, f.center.y) + v3 * broad)
		if terrain.waterfall_mist and drop > 1.0:
			add_child(_new_mist(foot, width, drop))
			add_child(_new_splash(foot, width, drop))
		# Longitudinal section: x forward, y height. Flat on the river, softly over the edge, then a trajectory.
		const LIP := 0.55
		var slice := PackedVector2Array()
		# Close below another waterfall, the sheet only begins in front of its foot.
		var runup := 2.2
		for another in list:
			var up := -(another.center - f.center as Vector2).dot(front_side)
			if another != f and up > 0.0 and f.center.distance_to(another.center) < width + 3.0:
				runup = clampf(up - another.broad - 0.2, 0.7, runup)
		for part: float in [1.0, 0.7, 0.4, 0.1]:
			slice.append(Vector2(-runup * part, top + 0.02))
		for x: float in [0.1, 0.35, LIP]:
			slice.append(Vector2(x, top + 0.02 - 0.12 * pow((x + 0.2) / (LIP + 0.2), 2.0)))
		var dist := slice[-1].y
		# The trajectory passes through the surface and ends below it; the water surface cuts it off.
		var end_point := _diving_depth(f)
		var tiers := clampi(ceili((dist - end_point) / 0.28), 8, 40)
		var impact := sqrt((dist - bottom) / (dist - end_point))
		for k in range(1, tiers + 1):
			var t := k / float(tiers)
			slice.append(Vector2(LIP + (broad - LIP) * t / impact, lerpf(dist, end_point, t * t)))
		var parts := clampi(ceili(width / 0.17) + 6, 12, 120)
		var clock_time := 0.0
		for z in slice.size():
			var p := slice[z]
			var fallen := clampf((top - p.y) / drop, 0.0, 1.0)
			if p.x <= 0.0:
				clock_time = _time_before(-p.x)
			else:
				# Faster while falling, but more leisurely than in reality: that way the strands can be followed.
				clock_time += p.distance_to(slice[z - 1]) / sqrt(TEMPO * TEMPO + 9.0 * (top - (p.y + slice[z - 1].y) * 0.5))
			var before := slice[maxi(z - 1, 0)]
			var follow := slice[mini(z + 1, slice.size() - 1)]
			var slope := (follow - before).normalized()
			# On the river the sheet reaches below the embankment, which cuts it to fit.
			var half := width * 0.5 + 0.9 * (1.0 - smoothstep(-1.2, -0.3, p.x))
			# The water reaches up to here on both sides. Behind a narrow bank it may go down again.
			var shore := [0.0, 0.0]
			for s in 2:
				var last_package: Vector2 = f.shore[s]
				shore[s] = _shore_at(f, s - 0.5, p.x)
				if p.x <= -last_package.y:
					var row: Vector2 = f.center + front_side * p.x
					var side := lengthwise * (s * 2 - 1)
					shore[s] = _up_to_wet_shore(row, side, _level_before_rim(f, 0.0, p.x), width * 0.5 + 1.0)
					if shore[s] == INF and data.water_at(row + side * (width * 0.5 + 0.5)) == NO_WATER:
						shore[s] = width * 0.5
			for t in parts + 1:
				# Denser toward the sides so that they become round.
				var share := t / float(parts) * 2.0 - 1.0
				var q := lerpf(share, sin(share * PI * 0.5), 0.8) * half
				var belly := cos(clampf(q / (width * 0.5), -1.0, 1.0) * PI * 0.5) * 0.14 * smoothstep(0.0, 1.0, p.x)
				var pos: Vector2 = f.center + lengthwise * q + front_side * (p.x + belly)
				# If the river has a gradient, the sheet slants with it. Otherwise it would dip under and break off abruptly.
				var mirror := _level_before_rim(f, q, minf(p.x, -0.8)) if p.x < LIP else top
				positions.append(Vector3(pos.x, p.y + (mirror - top) * (1.0 - smoothstep(0.0, LIP, p.x)), pos.y))
				uvs.append(Vector2(q + f.center.x, clock_time))
				# The depth just before the edge also applies behind it, since the ground is gone there. If the bank runs diagonally
				# toward the edge, it moves outward or inward with it, otherwise the sheet would be narrower than the river.
				var last_package: Vector2 = f.shore[int(q > 0.0)]
				var slot: float = shore[int(q > 0.0)]
				var bed: Vector2 = f.center + lengthwise * q * (last_package.x / maxf(slot, 0.1) if p.x > -last_package.y else 1.0) + front_side * minf(p.x, -last_package.y)
				bounds.append(Vector2(lerpf(minf(mirror - data.height_at(bed), slot - absf(q)), 1.0, smoothstep(0.0, LIP, p.x)), maxf(p.y - bottom, 0.0)))
				colors.append(Color(smoothstep(-runup, -runup * 0.4, p.x), lerpf(0.45, 0.62, smoothstep(0.0, 0.6, fallen)) if p.x > 0.0 else (1.0 - smoothstep(0.0, 3.0, -p.x)) * 0.45,
						fallen, clampf((half - absf(q)) / 0.6, 0.0, 1.0)))
				normals.append(v3 * -slope.y + Vector3.UP * slope.x)
				# Cross-section: a flat bulge, round at the sides. Behind the edge it reaches down to the bed of the
				# river; while falling the water gets faster and thus thinner, at the foot it billows out.
				var round_shape := sqrt(maxf(1.0 - pow(absf(q) / half, 4.0), 0.0))
				var thinner := sqrt(TEMPO / sqrt(TEMPO * TEMPO + 6.0 * fallen * drop))
				var thick: float = f.thick * smoothstep(-0.4, LIP, p.x) * maxf(thinner, 0.62) * (1.0 + 0.35 * smoothstep(0.8, 1.0, fallen))
				# The strands only bulge while falling; at the edge the surface stays calm.
				var bead := minf(thick * 0.45, 0.34) * (0.2 + 0.8 * smoothstep(0.0, minf(1.6 / drop, 0.6), fallen)) * round_shape
				# The border only sinks behind the edge, otherwise the water surface would stick out above it before that.
				positions[-1] -= normals[-1] * thick * 0.5 * (1.0 - round_shape) * smoothstep(0.0, LIP, p.x)
				back_side.append(positions[-1] - normals[-1] * thick * round_shape)
				body.append_array(PackedFloat32Array([lengthwise.x, lengthwise.y, bead, 1.0]))
				if z > 0 and t > 0:
					var k := positions.size() - 1
					var d := k - parts - 1
					indices.append_array(PackedInt32Array([d - 1, d, k - 1, d, k, k - 1]))
					if p.x > 0.0:
						rear.append_array(PackedInt32Array([d - 1, k - 1, d, d, k - 1, k]))
	if indices.is_empty():
		return
	if terrain.waterfall_rocks:
		_set_chunks()
	var fields := []
	fields.resize(Mesh.ARRAY_MAX)
	fields[Mesh.ARRAY_VERTEX] = positions
	fields[Mesh.ARRAY_NORMAL] = normals
	fields[Mesh.ARRAY_CUSTOM0] = body
	fields[Mesh.ARRAY_TEX_UV] = uvs
	fields[Mesh.ARRAY_TEX_UV2] = bounds
	fields[Mesh.ARRAY_COLOR] = colors
	fields[Mesh.ARRAY_INDEX] = indices
	var sheet := ArrayMesh.new()
	const FOUR := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields, [], {}, FOUR)
	for i in range(3, body.size(), 4):
		body[i] = -1.0
	fields[Mesh.ARRAY_VERTEX] = back_side
	fields[Mesh.ARRAY_CUSTOM0] = body
	fields[Mesh.ARRAY_INDEX] = rear
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields, [], {}, FOUR)
	mesh = sheet
	extra_cull_margin = 0.6


## Draws all boulders of the waterfalls, in one go per block and shape, and makes them solid in the game.
func _set_chunks() -> void:
	# Per shape: mesh and the transform in which it has a radius of 1.
	var shapes: Array[Array] = []
	for scene in terrain.custom_rocks:
		var v := terrain._objects.get_template(scene)
		if v.meshes:
			var small := Transform3D(Basis.from_scale(Vector3.ONE * 2.0 / maxf(v.length_m, v.bounds.size.y)), Vector3.ZERO)
			var parts := []
			for i in v.meshes.size():
				parts.append([v.meshes[i], small * Transform3D(Basis(), -v.bounds.get_center()) * v.mesh_layers[i]])
			shapes.append(parts)
	var builtin := shapes.is_empty()
	if builtin:
		for mesh in Rocks.shapes():
			shapes.append([[mesh, Transform3D.IDENTITY]])
	var groups := {} # Block and shape -> boulders
	if terrain._needs_collision():
		rock_body = terrain._new_body()
	for f in list:
		for b in Rocks.distribute(f, terrain.rocks_size, terrain.rocks_randomness):
			var moss := clampf((b.tone * 13.7 - floorf(b.tone * 13.7)) * 1.6 - 0.3, 0.0, 1.0)
			var group := Vector2i(terrain._block_at(f.center), b.shape % shapes.size())
			if not groups.has(group):
				groups[group] = []
			groups[group].append([b.pose, Color(f.bottom + global_position.y, f.top + global_position.y, b.tone, moss)])
			if rock_body:
				var shape := CollisionShape3D.new()
				shape.shape = SphereShape3D.new()
				shape.shape.radius = b.radius * 0.88
				shape.position = b.pose.origin
				rock_body.add_child(shape)
	if rock_body:
		add_child(rock_body)
	for group: Vector2i in groups:
		var chunks: Array = groups[group]
		for part: Array in shapes[group.y]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = part[0]
			mm.instance_count = chunks.size()
			for k in chunks.size():
				mm.set_instance_transform(k, chunks[k][0] * part[1])
				mm.set_instance_custom_data(k, chunks[k][1])
			var m := MultiMeshInstance3D.new()
			m.set_meta(&"block", group.x)
			m.lod_bias = terrain.model_details
			m.multimesh = mm
			if builtin:
				m.material_override = rock_material
			add_child(m)
			terrain._append_steps(m, _steps_from_rock(part[0], builtin), 0.0, func(s: Dictionary) -> MultiMeshInstance3D:
				var child := terrain._objects.copy_multimesh(s, mm)
				if builtin:
					child.material_override = s.material
				return child)


## LOD levels of a shape. The built-in rocks have their own shader that can crossfade by itself.
func _steps_from_rock(mesh: Mesh, builtin: bool) -> Array:
	if terrain.soft_transition <= 0.0:
		return []
	if not builtin:
		for v: Template in terrain._objects.templates.values():
			var index := v.meshes.find(mesh)
			if index >= 0 and v.tiers:
				return v.tiers[index]
		return []
	if not _rock_tiers.has(mesh):
		var v := Template.new(null)
		v.meshes = [mesh]
		v.prepare_fades()
		_rock_tiers[mesh] = v.tiers[0]
	for s: Dictionary in _rock_tiers[mesh]:
		var key := [s.of, s.until]
		if not rock_fades.has(key):
			var m: ShaderMaterial = rock_material.duplicate()
			for value: Array in [[&"fade_from", s.of], [&"fade_to", s.until], [&"fade_details", terrain.model_details], [&"fade_width", terrain.soft_transition]]:
				m.set_shader_parameter(value[0], value[1])
			rock_fades[key] = m
		s.material = rock_fades[key]
	return _rock_tiers[mesh]


## Drops that splash up at the impact and fall back.
func _new_splash(pose: Transform3D, width: float, drop: float) -> GPUParticles3D:
	if _drops_of_mesh == null:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.albedo_color = Color(0.93, 0.97, 0.98)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA # Draw only after the water.
		material.render_priority = 3
		_drops_of_mesh = SphereMesh.new()
		_drops_of_mesh.radius = 0.05
		_drops_of_mesh.height = 0.1
		_drops_of_mesh.radial_segments = 6
		_drops_of_mesh.rings = 3
		_drops_of_mesh.material = material
	var momentum := sqrt(minf(drop, 10.0))
	var flow := ParticleProcessMaterial.new()
	flow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	flow.emission_box_extents = Vector3(width * 0.45, 0.02, 0.15)
	flow.direction = Vector3(0, 1, 0.45)
	flow.spread = 28.0
	flow.initial_velocity_min = 0.6 * momentum
	flow.initial_velocity_max = 1.35 * momentum
	flow.gravity = Vector3(0, -7.0, 0)
	flow.scale_min = 0.4
	flow.scale_max = 1.1
	var drops_of := GPUParticles3D.new()
	drops_of.transform = pose
	drops_of.amount = clampi(roundi(width * 5.0), 10, 80)
	drops_of.lifetime = 0.8
	drops_of.randomness = 0.6
	drops_of.process_material = flow
	drops_of.draw_pass_1 = _drops_of_mesh
	drops_of.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops_of.visibility_aabb = AABB(Vector3(-width, -1, -2), Vector3(width * 2.0, 5, 7))
	drops_of.visibility_range_end = 50.0
	drops_of.visibility_range_end_margin = 10.0
	drops_of.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return drops_of


## Spray mist rising at the foot of the waterfall.
func _new_mist(pose: Transform3D, width: float, drop: float) -> GPUParticles3D:
	if _mist_mesh == null:
		var path_course := GradientTexture2D.new()
		path_course.width = 64
		path_course.height = 64
		path_course.fill = GradientTexture2D.FILL_RADIAL
		path_course.fill_from = Vector2(0.5, 0.5)
		path_course.fill_to = Vector2(0.5, 0.0)
		path_course.gradient = Gradient.new()
		path_course.gradient.set_color(0, Color.WHITE)
		path_course.gradient.set_color(1, Color(1, 1, 1, 0))
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.vertex_color_use_as_albedo = true
		material.albedo_texture = path_course
		material.render_priority = 2
		_mist_mesh = QuadMesh.new()
		_mist_mesh.size = Vector2.ONE * 2.2
		_mist_mesh.center_offset.y = 0.95 # Stands on the water, otherwise the surface cuts it off in a straight line.
		_mist_mesh.material = material
	var flow := ParticleProcessMaterial.new()
	flow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	flow.emission_box_extents = Vector3(width * 0.45, 0.1, 0.35)
	flow.direction = Vector3(0, 1, 0.7)
	flow.spread = 35.0
	flow.initial_velocity_min = 0.3
	flow.initial_velocity_max = 0.9 + minf(drop, 8.0) * 0.1
	flow.gravity = Vector3(0, -0.15, 0)
	flow.damping_min = 0.2
	flow.damping_max = 0.4
	flow.scale_min = 0.6
	flow.scale_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color(0.96, 0.99, 1.0, 0.42))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	flow.color_ramp = ramp
	var mist := GPUParticles3D.new()
	mist.transform = pose
	mist.amount = clampi(roundi(width * (2.0 + minf(drop, 8.0) * 0.5)), 8, 64)
	mist.lifetime = 2.6
	mist.preprocess = 2.6
	mist.process_material = flow
	mist.draw_pass_1 = _mist_mesh
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.visibility_aabb = AABB(Vector3(-width, -1, -2), Vector3(width * 2.0, 5, 7))
	mist.visibility_range_end = 90.0
	mist.visibility_range_end_margin = 20.0
	mist.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return mist
