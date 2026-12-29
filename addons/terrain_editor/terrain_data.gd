@tool
@icon("icons/terrain.svg")
class_name TerrainData
extends Resource
## A map: heights, grounds, tall grass and placed objects. Saved as its own .res file.
##
## All positions are local coordinates of the terrain node, whose origin is at the center of the map.

enum Ground { MEADOW, DIRT, SAND, ROCK, FOREST_FLOOR, PAVING, ASPHALT, GRAVEL }
enum Layer { HEIGHT = 1, GROUND = 2, GRASS = 4, OBJECTS = 8, WATER = 16, ZONES = 64, FOLIAGE = 128, COLOR = 256, DECAL = 512, LINES = 1024, AREAS = 2048, EVERYTHING = 4063 }
enum WaterKind { RIVER, LAKE, SEA, POND } ## From POND on it holds more, see pond_kind().
const POND_EDGE_MIN := 0.2 ## Minimum height of the shore above the water of a pond, in meters.
const POND_EDGE_MAX := 2.0
enum MapSide { NORTH, EAST, SOUTH, WEST }

const GROUND_NAMES: Array[StringName] = [&"Meadow", &"Dirt", &"Sand", &"Rock", &"Forest floor", &"Paving", &"Asphalt", &"Gravel"]
const CELL := 0.5 ## Distance between height points in meters.
const SIZES: Array[int] = [64, 128, 192, 256]
const NO_WATER := -10000.0
const STEP_SIZE := 6 ## Values per object: x, z, rotation, scale, length in m (chains only), random number for the variant.
const REVISION := 2
const CURRENT_MAX := 6.0 ## Meters per second.
## Values per decal: position, normal, rotation, size, random number for the image, on the ground, on a foreign model.
const DECAL_STEP := 11
const GRASS_TUFT := 4.0 ## Usual number of grass tufts per square meter.
const GRASS_BLADES := 7.0 ## Usual number of blades per tuft.
const GRASS_HEIGHT := 0.75 ## Usual height in meters.
const GRASS_WIDTH := 11.0 ## Usual width of a blade at the ground in centimeters.
const GRASS_TIERS := Vector4(10.0, 80.0, 8.0, 1.0) ## How many steps per unit fit into the bytes of grass_shape.
const DEFAULT_GRASS := Vector4(GRASS_TUFT, GRASS_HEIGHT, GRASS_WIDTH, GRASS_BLADES)
const TALL_GRASS_FROM := 0.5 ## From this height in meters on, grass counts as tall.
const EDGE_RANGE := 1.25 ## The distance to a hard edge is known up to this many meters on both sides. The shader uses the same value.
const AREA_MAX := 31 ## How many bits fit per point.

## Layout of the file. Up to version 1, chains had a factor instead of the length.
@export_storage var revision := 1
@export_storage var size := 128
@export_storage var heights := PackedFloat32Array()
## Shares of dirt, sand, rock, forest floor (one byte each). The remainder up to 255 is meadow.
@export_storage var ground_a := PackedByteArray()
## Shares of paving, asphalt, gravel and, as the fourth byte, whether grass grows here.
@export_storage var ground_b := PackedByteArray()
## What the grass looks like per point: tufts, height, blade width and blades per tuft, see grass_values(). Empty as long as
## the usual grass grows everywhere. Whether any grows is stored in ground_b.
@export_storage var grass_shape := PackedByteArray()
## Which model grows there: 0 is drawn blades, otherwise the index in grass_types plus 1. Empty: blades everywhere.
## For models, grass_shape holds their width instead of the blade width, 10 is 100 %.
@export_storage var grass_kind := PackedByteArray()
@export_storage var grass_types: Array[TerrainGrassType] = []
## Shares of the custom grounds 8 to 11 and 12 to 15. Empty as long as none are painted.
@export_storage var ground_c := PackedByteArray()
@export_storage var ground_d := PackedByteArray()
## The same for 16 to 19 and 20 to 23. Only filled if that many custom grounds are painted, and never without ground_c.
@export_storage var ground_e := PackedByteArray()
@export_storage var ground_f := PackedByteArray()
## Texture of the rock per point: 0 is the default from the appearance, otherwise the index of the slope texture plus 1.
## Only visible where it is steep or rock is painted. Empty as long as nothing is painted.
@export_storage var slope_kind := PackedByteArray()
## How densely painted ground covers the rock of a slope, 0 to 255. Without it, rock always shows there. Empty as long as
## no slope is painted.
@export_storage var slope_coverage := PackedByteArray()
## Roads with a hard edge: the number of their ground per point, 0 without one, and how far inside the edge the point lies,
## see edge_byte(). Empty as long as there are none.
@export_storage var road_ground := PackedByteArray()
@export_storage var road_edge := PackedByteArray()
@export_storage var types: Array[TerrainObjectType] = []
## The placed objects for each type, see STEP_SIZE.
@export_storage var objects: Array[PackedFloat32Array] = []
## Height of the water level per point or NO_WATER. Empty as long as the map has no water.
@export_storage var water := PackedFloat32Array()
## Desired depth per point. It is shallower at the shore, so this is stored separately.
@export_storage var water_target := PackedFloat32Array()
@export_storage var water_kind := PackedByteArray()
## Flow direction and speed per point: 0 is still, otherwise 128 +- 127 for +- CURRENT_MAX. Empty without rivers.
@export_storage var current_x := PackedByteArray()
@export_storage var current_z := PackedByteArray()
## Waterfalls as segments x1, z1, x2, z2 across the river. The water falls to the right, see right_of().
@export_storage var falls := PackedFloat32Array()
## Rivers and roads in the order in which they were drawn. Only for editing, see terrain_lines.gd.
@export_storage var lines: Array[TerrainLine] = []
## Color tint of the ground, RGBA with premultiplied opacity. Empty as long as nothing is tinted.
@export_storage var tint := PackedByteArray()
@export_storage var decal_types: Array[TerrainDecalType] = []
@export_storage var decal: Array[PackedFloat32Array] = []
## Dense growth: the density per point for each type, 0 to 255.
@export_storage var foliage_types: Array[TerrainFoliageType] = []
@export_storage var foliage: Array[PackedByteArray] = []
## Number of the spawn zone per point, 0 is none. Empty as long as none is painted.
@export_storage var zones := PackedByteArray()
## Zone number 1 is at index 0.
@export_storage var zone_types: Array[TerrainSpawnZone] = []
## Towns, routes and events per point as bits, because they may overlap. Empty as long as none are painted.
@export_storage var areas := PackedInt32Array()
## Bit 0 belongs to index 0.
@export_storage var area_types: Array[TerrainArea] = []
## Sides already connected, as bits, so that a second one does not distort the first again.
@export_storage var connected := 0
## Scene the map belongs to. Only used to warn about accidentally shared maps.
@export_storage var scene := ""

var modified := false ## true as long as changes are not on disk yet.


static func create_new(rim_length := 128) -> TerrainData:
	var d := TerrainData.new()
	d.revision = REVISION
	d.size = rim_length
	var n := d.points()
	d.heights.resize(n * n)
	d.ground_a.resize(n * n * 4)
	d.ground_b.resize(n * n * 4)
	return d


## Height points per edge.
func points() -> int:
	return roundi(size / CELL) + 1


func everything() -> Rect2i:
	return Rect2i(0, 0, points(), points())


func is_valid() -> bool:
	var n := points()
	return heights.size() == n * n and ground_a.size() == n * n * 4 and ground_b.size() == n * n * 4 and types.size() == objects.size() and (water.is_empty() or water.size() == n * n) \
			and (zones.is_empty() or zones.size() == n * n) and (areas.is_empty() or areas.size() == n * n) and foliage.size() == foliage_types.size() \
			and (tint.is_empty() or tint.size() == n * n * 4) and decal.size() == decal_types.size() \
			and ground_c.size() == ground_d.size() and (ground_c.is_empty() or ground_c.size() == n * n * 4) \
			and ground_e.size() == ground_f.size() and (ground_e.is_empty() or ground_e.size() == ground_c.size()) \
			and (slope_kind.is_empty() or slope_kind.size() == n * n) and (slope_coverage.is_empty() or slope_coverage.size() == n * n) \
			and road_ground.size() == road_edge.size() and (road_edge.is_empty() or road_edge.size() == n * n) \
			and (grass_shape.is_empty() or grass_shape.size() == n * n * 4) and (grass_kind.is_empty() or grass_kind.size() == n * n)


func is_on_map(pos: Vector2) -> bool:
	return absf(pos.x) <= size * 0.5 and absf(pos.y) <= size * 0.5


## Points of the grid that a circle with this radius can touch.
func region_around(pos: Vector2, radius: float) -> Rect2i:
	return region_between(pos, pos, radius)


## The same for a segment. Its ends may lie outside the map.
func region_between(a: Vector2, b: Vector2, radius: float) -> Rect2i:
	var center := Vector2.ONE * size * 0.5
	var r := Vector2.ONE * radius
	var of := Vector2i(((a.min(b) + center - r) / CELL).floor())
	return Rect2i(of, Vector2i(((a.max(b) + center + r) / CELL).ceil()) - of + Vector2i.ONE).intersection(everything())


## Steepness of the ground in degrees, 0 is level.
func steepness_at(pos: Vector2) -> float:
	var dx := height_at(pos + Vector2(CELL, 0.0)) - height_at(pos - Vector2(CELL, 0.0))
	var dz := height_at(pos + Vector2(0.0, CELL)) - height_at(pos - Vector2(0.0, CELL))
	return rad_to_deg(atan(Vector2(dx, dz).length() / (2.0 * CELL)))


func height_at(pos: Vector2) -> float:
	var n := points()
	var p := ((pos + Vector2.ONE * size * 0.5) / CELL).clamp(Vector2.ZERO, Vector2.ONE * (n - 1))
	var x := mini(int(p.x), n - 2)
	var z := mini(int(p.y), n - 2)
	var fx := p.x - x
	var fz := p.y - z
	var i := z * n + x
	var top_right := heights[i + 1]
	var bottom_left := heights[i + n]
	# Same division into triangles as mesh and collision.
	if fx + fz <= 1.0:
		var a := heights[i]
		return a + fx * (top_right - a) + fz * (bottom_left - a)
	var b := heights[i + n + 1]
	return b + (1.0 - fx) * (bottom_left - b) + (1.0 - fz) * (top_right - b)


func normal_at(pos: Vector2) -> Vector3:
	return normal_around(pos, CELL)


## Normal from the heights "e" meters around this spot.
func normal_around(pos: Vector2, e: float) -> Vector3:
	return Vector3(
		height_at(pos - Vector2(e, 0)) - height_at(pos + Vector2(e, 0)),
		2.0 * e,
		height_at(pos - Vector2(0, e)) - height_at(pos + Vector2(0, e))).normalized()


## Normal of the triangle exactly at this spot, even at cliffs.
func triangle_at(pos: Vector2) -> Vector3:
	return normal_around(pos, 0.02)


func ensure_tint() -> void:
	if tint.is_empty():
		tint.resize(ground_a.size())


func _nearest_point(pos: Vector2) -> int:
	var n := points()
	var p := Vector2i(((pos + Vector2.ONE * size * 0.5) / CELL).round()).clampi(0, n - 1)
	return p.y * n + p.x


## Number of the ground, see Ground. The custom types start at 8.
func ground_at(pos: Vector2) -> int:
	var i := _nearest_point(pos) * 4
	var shares: Array[int] = [255, ground_a[i], ground_a[i + 1], ground_a[i + 2], ground_a[i + 3], ground_b[i], ground_b[i + 1], ground_b[i + 2]]
	if ground_c:
		for k in 4:
			shares.append(ground_c[i + k])
		for k in 4:
			shares.append(ground_d[i + k])
	if ground_e:
		for k in 4:
			shares.append(ground_e[i + k])
		for k in 4:
			shares.append(ground_f[i + k])
	for k in range(1, shares.size()):
		shares[0] -= shares[k]
	return shares.find(shares.max())


func grass_at(pos: Vector2) -> bool:
	return is_on_map(pos) and ground_b[_nearest_point(pos) * 4 + 3] > 127


## The grass at a grid point: tufts per square meter, height in meters, blade width in centimeters, blades per tuft.
func grass_values(i: int) -> Vector4:
	if grass_shape.is_empty():
		return DEFAULT_GRASS
	return Vector4(grass_shape[i * 4], grass_shape[i * 4 + 1], grass_shape[i * 4 + 2], grass_shape[i * 4 + 3] if grass_shape[i * 4 + 3] else int(GRASS_BLADES)) / GRASS_TIERS


## Height of the grass in meters, 0 without grass.
func grass_height_at(pos: Vector2) -> float:
	return grass_values(_nearest_point(pos)).y if grass_at(pos) else 0.0


static func as_grass_bytes(values: Vector4) -> PackedByteArray:
	var b := (values * GRASS_TIERS).round().clampf(1.0, 255.0)
	return PackedByteArray([int(b.x), int(b.y), int(b.z), int(b.w)])


static func _default_grass_shape(points_: int) -> PackedByteArray:
	var word_list := PackedInt32Array()
	word_list.resize(points_)
	word_list.fill(as_grass_bytes(DEFAULT_GRASS).decode_s32(0))
	return word_list.to_byte_array()


## Number of a model for grass_kind, 0 for blades (null). More than 255 do not fit, then -1.
func grass_index(type: TerrainGrassType) -> int:
	if type == null:
		return 0
	var index := grass_types.find(type)
	if index < 0:
		if grass_types.size() >= 255:
			return -1
		grass_types.append(type)
		index = grass_types.size() - 1
	return index + 1


## The model at a grid point, null for blades.
func grass_type_at(i: int) -> TerrainGrassType:
	var index := grass_kind[i] if grass_kind else 0
	return grass_types[index - 1] if index > 0 and index <= grass_types.size() else null


func ensure_grass_kind() -> void:
	if grass_kind.is_empty():
		grass_kind.resize(heights.size())


func ensure_grass_shape() -> void:
	if grass_shape.is_empty():
		grass_shape = _default_grass_shape(heights.size())



## Height of the water level or NO_WATER if the ground here is dry.
func water_at(pos: Vector2) -> float:
	if water.is_empty() or not is_on_map(pos):
		return NO_WATER
	var mirror := water[_nearest_point(pos)]
	return mirror if mirror > height_at(pos) else NO_WATER


## Creates the water storage. Only with the first lake, so that dry maps stay small.
func ensure_water() -> void:
	if water.is_empty():
		water.resize(heights.size())
		water.fill(NO_WATER)
	if water_target.size() != water.size():
		# New or from an older map: what is already there counts as a lake with its current depth.
		water_target.resize(water.size())
		water_kind.resize(water.size())
		for i in water.size():
			water_target[i] = maxf(water[i] - heights[i], 0.0) if water[i] > NO_WATER else 0.0
			water_kind[i] = WaterKind.LAKE


## Kind of water at this spot, or -1 if it is dry.
func water_kind_at(pos: Vector2) -> int:
	if water_at(pos) == NO_WATER:
		return -1
	return water_kind[_nearest_point(pos)] if water_kind else WaterKind.LAKE


## A pond remembers in its kind whether its water is clear and how high the shore stands above it.
static func pond_kind(clear: bool, edge: float) -> int:
	return WaterKind.POND + int(clear) + 2 * roundi((clampf(edge, POND_EDGE_MIN, POND_EDGE_MAX) - POND_EDGE_MIN) * 10.0)


static func is_pond(kind: int) -> bool:
	return kind >= WaterKind.POND


static func is_clear(kind: int) -> bool:
	return kind >= WaterKind.POND and (kind - WaterKind.POND) & 1 == 1


## Height of the shore above the water of a pond.
static func pond_edge(kind: int) -> float:
	return POND_EDGE_MIN + ((kind - WaterKind.POND) >> 1) * 0.1


## Creates the storage for the current, only with the first river.
func ensure_current() -> void:
	if current_x.size() != heights.size():
		current_x.resize(heights.size())
		current_z.resize(heights.size())


func set_current(i: int, v: Vector2) -> void:
	v = v.limit_length(CURRENT_MAX) / CURRENT_MAX * 127.0
	var still := v.length_squared() < 1.0
	current_x[i] = 0 if still else 128 + roundi(v.x)
	current_z[i] = 0 if still else 128 + roundi(v.y)


func current_toward(i: int) -> Vector2:
	if current_x.is_empty() or current_x[i] == 0:
		return Vector2.ZERO
	return Vector2(current_x[i] - 128, current_z[i] - 128) / 127.0 * CURRENT_MAX


## Current in meters per second, smooth between the points. Zero on land and in lakes.
func current_at(pos: Vector2) -> Vector2:
	if current_x.is_empty() or water_at(pos) == NO_WATER:
		return Vector2.ZERO
	var n := points()
	var p := ((pos + Vector2.ONE * size * 0.5) / CELL).clampf(0.0, n - 1.001)
	var i := int(p.y) * n + int(p.x)
	var t := p - p.floor()
	return current_toward(i).lerp(current_toward(i + 1), t.x).lerp(current_toward(i + n).lerp(current_toward(i + n + 1), t.x), t.y)


## Height of an already existing sea, so that all parts are at the same level.
func sea_level() -> float:
	var i := water_kind.find(WaterKind.SEA)
	while i >= 0:
		if water[i] > NO_WATER:
			return water[i]
		i = water_kind.find(WaterKind.SEA, i + 1)
	return NO_WATER


## Density field of a type, created when needed.
func foliage_index(type: TerrainFoliageType) -> int:
	var index := foliage_types.find(type)
	if index < 0:
		var empty := PackedByteArray()
		empty.resize(heights.size())
		foliage_types.append(type)
		foliage.append(empty)
		index = foliage.size() - 1
	return index


func ensure_custom_grounds() -> void:
	if ground_c.is_empty():
		ground_c.resize(ground_a.size())
		ground_d.resize(ground_a.size())


## Also the slots from 16 on.
func ensure_more_grounds() -> void:
	ensure_custom_grounds()
	if ground_e.is_empty():
		ground_e.resize(ground_a.size())
		ground_f.resize(ground_a.size())


func ensure_slope_kinds() -> void:
	if slope_kind.is_empty():
		slope_kind.resize(heights.size())


func ensure_coverage() -> void:
	if slope_coverage.is_empty():
		slope_coverage.resize(heights.size())


func ensure_road_edges() -> void:
	if road_edge.is_empty():
		road_ground.resize(heights.size())
		road_edge.resize(heights.size())


## Distance to a hard edge in meters as a byte, positive on the road. 0 is too far away to matter.
static func edge_byte(inside: float) -> int:
	return clampi(roundi((inside / EDGE_RANGE * 0.5 + 0.5) * 255.0), 0, 255)


static func edge_distance(byte: int) -> float:
	return (byte / 255.0 - 0.5) * 2.0 * EDGE_RANGE


## How far inside a road with a hard edge this spot lies, in meters. Negative beside it, -EDGE_RANGE far away from all of them.
func inside_hard_road(pos: Vector2) -> float:
	if road_edge.is_empty() or not is_on_map(pos):
		return -EDGE_RANGE
	var n := points()
	var p := (pos + Vector2.ONE * size * 0.5) / CELL
	var x := mini(int(p.x), n - 2)
	var z := mini(int(p.y), n - 2)
	var i := z * n + x
	var top := lerpf(road_edge[i], road_edge[i + 1], p.x - x)
	return (lerpf(top, lerpf(road_edge[i + n], road_edge[i + n + 1], p.x - x), p.y - z) / 255.0 - 0.5) * 2.0 * EDGE_RANGE


## How strongly brushes have to leave the height of a point alone because of a road with a hard edge: 1 on the road, fading
## out beside it, so that no wall forms at its edge.
func road_protection(i: int) -> float:
	return smoothstep(-EDGE_RANGE, -0.25, edge_distance(road_edge[i])) if road_edge and road_edge[i] else 0.0


## Painted slope texture at this spot, or -1 if the default applies.
func slope_kind_at(pos: Vector2) -> int:
	return slope_kind[_nearest_point(pos)] - 1 if slope_kind else -1


## Number of the spawn zone at this spot, 0 without a zone.
func zone_at(pos: Vector2) -> int:
	return zones[_nearest_point(pos)] if zones and is_on_map(pos) else 0


func ensure_zones() -> void:
	if zones.is_empty():
		zones.resize(heights.size())


## State for write() in which this zone is no longer painted anywhere. The numbers after it move up.
func without_zone(zone: TerrainSpawnZone) -> Dictionary:
	var z := read(everything(), Layer.ZONES)
	var spot := zone_types.find(zone)
	if spot < 0:
		return z
	z.zone_types.remove_at(spot)
	var create_new := PackedByteArray()
	if z.zone_types:
		create_new = zones.duplicate()
		for i in create_new.size():
			if create_new[i] > spot:
				create_new[i] = 0 if create_new[i] == spot + 1 else create_new[i] - 1
	z.zones = create_new
	return z


## All areas at this spot as bits, see area_types.
func area_bits(pos: Vector2) -> int:
	return areas[_nearest_point(pos)] if areas and is_on_map(pos) else 0


func ensure_areas() -> void:
	if areas.is_empty():
		areas.resize(heights.size())


## State for write() in which this area is no longer painted anywhere. The bits after it move up.
func without_area(area: TerrainArea) -> Dictionary:
	var z := read(everything(), Layer.AREAS)
	var spot := area_types.find(area)
	if spot < 0:
		return z
	z.area_types.remove_at(spot)
	var create_new := PackedInt32Array()
	if z.area_types:
		create_new = areas.duplicate()
		var before := (1 << spot) - 1
		for i in create_new.size():
			if create_new[i]:
				create_new[i] = (create_new[i] & before) | ((create_new[i] >> (spot + 1)) << spot)
	z.areas = create_new
	return z


## The direction across a segment, to the right as seen from a to b.
static func right_of(a: Vector2, b: Vector2) -> Vector2:
	var d := (b - a).normalized()
	return Vector2(-d.y, d.x)


## Does a ray (local coordinates) hit the terrain? Returns Vector3.INF if not.
func ray(start: Vector3, direction: Vector3, range_m := 2000.0) -> Vector3:
	var h := size * 0.5
	var of := 0.0
	var until := range_m
	for axis: int in [0, 2]:
		if absf(direction[axis]) < 0.00001:
			if absf(start[axis]) > h:
				return Vector3.INF
			continue
		var t1 := (-h - start[axis]) / direction[axis]
		var t2 := (h - start[axis]) / direction[axis]
		of = maxf(of, minf(t1, t2))
		until = minf(until, maxf(t1, t2))
	var t := of
	var before := of
	while t <= until:
		var p := start + direction * t
		var spacing := p.y - height_at(Vector2(p.x, p.z))
		if spacing <= 0.0:
			if t == of:
				return Vector3.INF # Camera below the terrain or view from the side.
			for k in 12:
				var center := (before + t) * 0.5
				p = start + direction * center
				if p.y > height_at(Vector2(p.x, p.z)):
					before = center
				else:
					t = center
			p = start + direction * t
			p.y = height_at(Vector2(p.x, p.z))
			return p
		before = t
		t += clampf(spacing * 0.25, CELL * 0.5, 8.0)
		if before < until:
			t = minf(t, until) # Otherwise the ray would miss the ground just before the map edge.
	return Vector3.INF


#region Sections for undo

## Copies the values of a region. "layers_mask" is a combination of Layer values.
func read(region: Rect2i, layers_mask: int) -> Dictionary:
	var z := { region = region }
	if layers_mask & Layer.HEIGHT:
		z.heights = _cut_f(heights, region)
	if layers_mask & (Layer.GROUND | Layer.GRASS):
		z.ground_a = _cut_b(ground_a, region)
		z.ground_b = _cut_b(ground_b, region)
		z.grass_shape = PackedByteArray() if grass_shape.is_empty() else _cut_b(grass_shape, region)
		z.grass_kind = PackedByteArray() if grass_kind.is_empty() else _cut_z(grass_kind, region)
		z.grass_types = grass_types.duplicate()
		z.ground_c = PackedByteArray() if ground_c.is_empty() else _cut_b(ground_c, region)
		z.ground_d = PackedByteArray() if ground_d.is_empty() else _cut_b(ground_d, region)
		z.ground_e = PackedByteArray() if ground_e.is_empty() else _cut_b(ground_e, region)
		z.ground_f = PackedByteArray() if ground_f.is_empty() else _cut_b(ground_f, region)
		z.slope_kind = PackedByteArray() if slope_kind.is_empty() else _cut_z(slope_kind, region)
		z.slope_coverage = PackedByteArray() if slope_coverage.is_empty() else _cut_z(slope_coverage, region)
		z.road_ground = PackedByteArray() if road_ground.is_empty() else _cut_z(road_ground, region)
		z.road_edge = PackedByteArray() if road_edge.is_empty() else _cut_z(road_edge, region)
	if layers_mask & Layer.OBJECTS:
		z.types = types.duplicate()
		z.objects = objects.duplicate()
	if layers_mask & Layer.WATER:
		z.water = PackedFloat32Array() if water.is_empty() else _cut_f(water, region)
		z.falls = falls.duplicate()
		z.water_target = PackedFloat32Array() if water_target.is_empty() else _cut_f(water_target, region)
		z.water_kind = PackedByteArray() if water_kind.is_empty() else _cut_z(water_kind, region)
		z.current_x = PackedByteArray() if current_x.is_empty() else _cut_z(current_x, region)
		z.current_z = PackedByteArray() if current_z.is_empty() else _cut_z(current_z, region)
	if layers_mask & Layer.COLOR:
		z.tint = PackedByteArray() if tint.is_empty() else _cut_b(tint, region)
	if layers_mask & Layer.DECAL:
		z.decal_types = decal_types.duplicate()
		z.decal = decal.duplicate()
	if layers_mask & Layer.FOLIAGE:
		var fields: Array[PackedByteArray] = []
		for field in foliage:
			fields.append(_cut_z(field, region))
		z.foliage_types = foliage_types.duplicate()
		z.foliage = fields
	if layers_mask & Layer.LINES:
		z.lines = lines.duplicate()
	if layers_mask & Layer.ZONES:
		z.zones = PackedByteArray() if zones.is_empty() else _cut_z(zones, region)
		z.zone_types = zone_types.duplicate()
	if layers_mask & Layer.AREAS:
		z.areas = PackedInt32Array() if areas.is_empty() else _cut_i(areas, region)
		z.area_types = area_types.duplicate()
	return z


func write(z: Dictionary) -> void:
	var region: Rect2i = z.region
	if z.has("size"):
		size = z.size
	if z.has("heights"):
		if region == everything():
			heights = (z.heights as PackedFloat32Array).duplicate()
		else:
			_set_f(heights, z.heights, region)
	if z.has("ground_a"):
		if region == everything():
			ground_a = (z.ground_a as PackedByteArray).duplicate()
			ground_b = (z.ground_b as PackedByteArray).duplicate()
			ground_c = (z.ground_c as PackedByteArray).duplicate()
			ground_d = (z.ground_d as PackedByteArray).duplicate()
			ground_e = (z.ground_e as PackedByteArray).duplicate()
			ground_f = (z.ground_f as PackedByteArray).duplicate()
		else:
			_set_b(ground_a, z.ground_a, region)
			_set_b(ground_b, z.ground_b, region)
			if z.ground_c or ground_c:
				ensure_custom_grounds()
				var empty := PackedByteArray()
				empty.resize(z.ground_a.size())
				_set_b(ground_c, z.ground_c if z.ground_c else empty, region)
				_set_b(ground_d, z.ground_d if z.ground_d else empty, region)
				if z.ground_e or ground_e:
					ensure_more_grounds()
					_set_b(ground_e, z.ground_e if z.ground_e else empty, region)
					_set_b(ground_f, z.ground_f if z.ground_f else empty, region)
	if z.has("grass_shape"):
		if region == everything():
			grass_shape = (z.grass_shape as PackedByteArray).duplicate()
		elif z.grass_shape or grass_shape:
			ensure_grass_shape()
			var shape: PackedByteArray = z.grass_shape
			if shape.is_empty(): # Back then the usual grass still grew everywhere.
				shape = _default_grass_shape(region.get_area())
			_set_b(grass_shape, shape, region)
	if z.has("grass_kind"):
		grass_types = (z.grass_types as Array[TerrainGrassType]).duplicate()
		if region == everything():
			grass_kind = (z.grass_kind as PackedByteArray).duplicate()
		elif z.grass_kind or grass_kind:
			ensure_grass_kind()
			var kind: PackedByteArray = z.grass_kind
			if kind.is_empty():
				kind = PackedByteArray()
				kind.resize(region.get_area())
			_set_z(grass_kind, kind, region)
	if z.has("slope_kind"):
		if region == everything():
			slope_kind = (z.slope_kind as PackedByteArray).duplicate()
		elif z.slope_kind or slope_kind:
			ensure_slope_kinds()
			_set_z(slope_kind, z.slope_kind, region)
	if z.has("slope_coverage"):
		if region == everything():
			slope_coverage = (z.slope_coverage as PackedByteArray).duplicate()
		elif z.slope_coverage or slope_coverage:
			ensure_coverage()
			_set_z(slope_coverage, z.slope_coverage, region)
	if z.has("road_edge"):
		if region == everything():
			road_ground = (z.road_ground as PackedByteArray).duplicate()
			road_edge = (z.road_edge as PackedByteArray).duplicate()
		elif z.road_edge or road_edge:
			ensure_road_edges()
			var without := PackedByteArray()
			without.resize(region.get_area())
			_set_z(road_ground, z.road_ground if z.road_ground else without, region)
			_set_z(road_edge, z.road_edge if z.road_edge else without, region)
	if z.has("objects"):
		types = (z.types as Array[TerrainObjectType]).duplicate()
		objects = (z.objects as Array[PackedFloat32Array]).duplicate()
	if z.has("water"):
		if region == everything():
			water = (z.water as PackedFloat32Array).duplicate()
			water_target = (z.water_target as PackedFloat32Array).duplicate()
			water_kind = (z.water_kind as PackedByteArray).duplicate()
		elif z.water or water:
			ensure_water()
			var mirror: PackedFloat32Array = z.water
			if mirror.is_empty(): # When this state was created, the map had no water at all yet.
				mirror = PackedFloat32Array()
				mirror.resize(region.get_area())
				mirror.fill(NO_WATER)
			_set_f(water, mirror, region)
			if z.water_target:
				_set_f(water_target, z.water_target, region)
				_set_z(water_kind, z.water_kind, region)
	if z.has("current_x"):
		if region == everything():
			current_x = (z.current_x as PackedByteArray).duplicate()
			current_z = (z.current_z as PackedByteArray).duplicate()
		elif z.current_x or current_x:
			ensure_current()
			var still := PackedByteArray()
			still.resize(region.get_area())
			_set_z(current_x, z.current_x if z.current_x else still, region)
			_set_z(current_z, z.current_z if z.current_z else still, region)
	if z.has("falls"):
		falls = (z.falls as PackedFloat32Array).duplicate()
	if z.has("connected"):
		connected = z.connected
	if z.has("zones"):
		zone_types = (z.zone_types as Array[TerrainSpawnZone]).duplicate()
		if region == everything():
			zones = (z.zones as PackedByteArray).duplicate()
		else:
			ensure_zones()
			_set_z(zones, z.zones, region)
	if z.has("areas"):
		area_types = (z.area_types as Array[TerrainArea]).duplicate()
		if region == everything():
			areas = (z.areas as PackedInt32Array).duplicate()
		else:
			ensure_areas()
			_set_i(areas, z.areas, region)
	if z.has("tint"):
		if region == everything():
			tint = (z.tint as PackedByteArray).duplicate()
		elif z.tint or tint: # Otherwise nothing was tinted and nothing will be.
			ensure_tint()
			var q: PackedByteArray = z.tint
			if q.is_empty():
				q.resize(region.get_area() * 4)
			_set_b(tint, q, region)
	if z.has("decal"):
		decal_types = (z.decal_types as Array[TerrainDecalType]).duplicate()
		decal = (z.decal as Array[PackedFloat32Array]).duplicate()
	if z.has("foliage"):
		var type_new := z.foliage_types as Array[TerrainFoliageType]
		var fields := z.foliage as Array[PackedByteArray]
		foliage_types = type_new.duplicate()
		foliage.resize(fields.size())
		for k in fields.size():
			if region == everything():
				foliage[k] = fields[k].duplicate()
			else:
				if foliage[k].size() != heights.size():
					foliage[k].resize(heights.size())
				_set_z(foliage[k], fields[k], region)
	if z.has("lines"):
		lines = (z.lines as Array[TerrainLine]).duplicate()
	modified = true


func _cut_f(source: PackedFloat32Array, r: Rect2i) -> PackedFloat32Array:
	if r == everything():
		return source.duplicate()
	var n := points()
	var out := PackedFloat32Array()
	for y in range(r.position.y, r.end.y):
		out.append_array(source.slice(y * n + r.position.x, y * n + r.end.x))
	return out


func _cut_b(source: PackedByteArray, r: Rect2i) -> PackedByteArray:
	if r == everything():
		return source.duplicate()
	var n := points()
	var out := PackedByteArray()
	for y in range(r.position.y, r.end.y):
		out.append_array(source.slice((y * n + r.position.x) * 4, (y * n + r.end.x) * 4))
	return out


func _cut_z(source: PackedByteArray, r: Rect2i) -> PackedByteArray:
	if r == everything():
		return source.duplicate()
	var n := points()
	var out := PackedByteArray()
	for y in range(r.position.y, r.end.y):
		out.append_array(source.slice(y * n + r.position.x, y * n + r.end.x))
	return out


func _cut_i(source: PackedInt32Array, r: Rect2i) -> PackedInt32Array:
	if r == everything():
		return source.duplicate()
	var n := points()
	var out := PackedInt32Array()
	for y in range(r.position.y, r.end.y):
		out.append_array(source.slice(y * n + r.position.x, y * n + r.end.x))
	return out


## Empty sources mean 0 everywhere.
func _set_i(target: PackedInt32Array, q: PackedInt32Array, r: Rect2i) -> void:
	var n := points()
	var k := 0
	for y in range(r.position.y, r.end.y):
		for i in range(y * n + r.position.x, y * n + r.end.x):
			target[i] = q[k] if q else 0
			k += 1


## Empty sources mean 0 everywhere.
func _set_z(target: PackedByteArray, q: PackedByteArray, r: Rect2i) -> void:
	var n := points()
	var k := 0
	for y in range(r.position.y, r.end.y):
		for i in range(y * n + r.position.x, y * n + r.end.x):
			target[i] = q[k] if q else 0
			k += 1


func _set_f(target: PackedFloat32Array, q: PackedFloat32Array, r: Rect2i) -> void:
	var n := points()
	var k := 0
	for y in range(r.position.y, r.end.y):
		for i in range(y * n + r.position.x, y * n + r.end.x):
			target[i] = q[k]
			k += 1


func _set_b(target: PackedByteArray, q: PackedByteArray, r: Rect2i) -> void:
	var n := points()
	var k := 0
	for y in range(r.position.y, r.end.y):
		for i in range((y * n + r.position.x) * 4, (y * n + r.end.x) * 4):
			target[i] = q[k]
			k += 1

#endregion


## Returns the map in a new size as a state for write(). The center stays where it is.
func in_size(new_size: int) -> Dictionary:
	var d := TerrainData.create_new(new_size)
	var n_old := points()
	var n_new := d.points()
	var offset := (n_new - n_old) / 2
	var h := d.heights
	var a := d.ground_a
	var b := d.ground_b
	if water:
		d.ensure_water()
	if current_x:
		d.ensure_current()
	var w := d.water
	if ground_c:
		d.ensure_custom_grounds()
	var new_foliage: Array[PackedByteArray] = []
	for field in foliage:
		var empty := PackedByteArray()
		empty.resize(n_new * n_new)
		new_foliage.append(empty)
	if tint:
		d.ensure_tint()
	var new_tint := d.tint
	if zones:
		d.ensure_zones()
	var new_zones := d.zones
	if areas:
		d.ensure_areas()
	var new_areas := d.areas
	if ground_e:
		d.ensure_more_grounds()
	if slope_kind:
		d.ensure_slope_kinds()
	if slope_coverage:
		d.ensure_coverage()
	if road_edge:
		d.ensure_road_edges()
	if grass_shape:
		d.ensure_grass_shape()
	if grass_kind:
		d.ensure_grass_kind()
	var custom_c := d.ground_c
	var custom_d := d.ground_d
	for y in n_new:
		var y_old := clampi(y - offset, 0, n_old - 1)
		for x in n_new:
			# New areas continue the edge values so that no ledge appears.
			var i := y_old * n_old + clampi(x - offset, 0, n_old - 1)
			var k := y * n_new + x
			h[k] = heights[i]
			if grass_kind:
				d.grass_kind[k] = grass_kind[i]
			if slope_kind:
				d.slope_kind[k] = slope_kind[i]
			if slope_coverage:
				d.slope_coverage[k] = slope_coverage[i]
			if road_edge:
				d.road_ground[k] = road_ground[i]
				d.road_edge[k] = road_edge[i]
			var inner := y - offset == y_old and x - offset >= 0 and x - offset < n_old
			for c in 4:
				a[k * 4 + c] = ground_a[i * 4 + c]
				if c < 3 or inner:
					b[k * 4 + c] = ground_b[i * 4 + c]
				if grass_shape:
					d.grass_shape[k * 4 + c] = grass_shape[i * 4 + c]
				if ground_c:
					custom_c[k * 4 + c] = ground_c[i * 4 + c]
					custom_d[k * 4 + c] = ground_d[i * 4 + c]
				if ground_e:
					d.ground_e[k * 4 + c] = ground_e[i * 4 + c]
					d.ground_f[k * 4 + c] = ground_f[i * 4 + c]
			if inner and water:
				w[k] = water[i]
				if water_target:
					d.water_target[k] = water_target[i]
					d.water_kind[k] = water_kind[i]
			if inner and current_x:
				d.current_x[k] = current_x[i]
				d.current_z[k] = current_z[i]
			if inner:
				for f in foliage.size():
					new_foliage[f][k] = foliage[f][i]
			if inner and tint:
				for c in 4:
					new_tint[k * 4 + c] = tint[i * 4 + c]
			if inner and zones:
				new_zones[k] = zones[i]
			if inner and areas:
				new_areas[k] = areas[i]
	var new_objects: Array[PackedFloat32Array] = []
	for list in objects:
		var remains := PackedFloat32Array()
		for i in range(0, list.size(), STEP_SIZE):
			if d.is_on_map(Vector2(list[i], list[i + 1])):
				remains.append_array(list.slice(i, i + STEP_SIZE))
		new_objects.append(remains)
	var new_decals: Array[PackedFloat32Array] = []
	for list in decal:
		var remains := PackedFloat32Array()
		for i in range(0, list.size(), DECAL_STEP):
			if d.is_on_map(Vector2(list[i], list[i + 2])):
				remains.append_array(list.slice(i, i + DECAL_STEP))
		new_decals.append(remains)
	return {
		region = d.everything(), size = new_size, heights = h, ground_a = a, ground_b = b,
		types = types.duplicate(), objects = new_objects, water = w, falls = d._stretches_on_map(falls), ground_c = custom_c, ground_d = custom_d, ground_e = d.ground_e, ground_f = d.ground_f, slope_kind = d.slope_kind, slope_coverage = d.slope_coverage, grass_shape = d.grass_shape,
		road_ground = d.road_ground, road_edge = d.road_edge,
		grass_kind = d.grass_kind, grass_types = grass_types.duplicate(),
		zones = new_zones, zone_types = zone_types.duplicate(), connected = 0,
		areas = new_areas, area_types = area_types.duplicate(),
		water_target = d.water_target, water_kind = d.water_kind, current_x = d.current_x, current_z = d.current_z,
		tint = new_tint, decal_types = decal_types.duplicate(), decal = new_decals,
		foliage = new_foliage, foliage_types = foliage_types.duplicate(),
	}


func _stretches_on_map(stretches: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in range(0, stretches.size(), 4):
		if is_on_map(Vector2(stretches[i], stretches[i + 1])) and is_on_map(Vector2(stretches[i + 2], stretches[i + 3])):
			out.append_array(stretches.slice(i, i + 4))
	return out


## Entire content as a state for write().
func total() -> Dictionary:
	var z := read(everything(), Layer.EVERYTHING)
	z.size = size
	z.connected = connected
	return z


#region Connecting to neighboring maps

## Direction pointing out of the map.
static func outside(side: MapSide) -> Vector2i:
	return [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][side]


static func opposite(side: MapSide) -> MapSide:
	return ((side + 2) % 4) as MapSide


## Index of the grid point "lengthwise" points along a side and "deep" points into the map.
func _edge_point(side: MapSide, lengthwise: int, deep: int) -> int:
	var n := points()
	match side:
		MapSide.NORTH: return deep * n + lengthwise
		MapSide.SOUTH: return (n - 1 - deep) * n + lengthwise
		MapSide.WEST: return lengthwise * n + deep
	return lengthwise * n + n - 1 - deep


## The strip that a connection with this transition changes.
func edge_strip(side: MapSide, transition: float) -> Rect2i:
	var n := points()
	var t := clampi(ceili(transition / CELL) + 1, 2, n)
	match side:
		MapSide.NORTH: return Rect2i(0, 0, n, t)
		MapSide.SOUTH: return Rect2i(0, n - t, n, t)
		MapSide.WEST: return Rect2i(0, 0, t, n)
	return Rect2i(n - t, 0, t, n)


## Matches a side to the opposite edge of the neighbor: heights, grounds, roads, grass and water.
## "lengthwise_offset" is the number of grid points the neighbor is shifted along the edge, "heights_offset" is in meters.
func connect_side(side: MapSide, neighbor: TerrainData, transition := 8.0, lengthwise_offset := 0, heights_offset := 0.0) -> void:
	var n := points()
	var over_there := neighbor.points()
	var depth := mini(ceili(transition / CELL), n - 1)
	var across := opposite(side)
	if neighbor.water:
		ensure_water()
	if neighbor.current_x:
		ensure_current()
	if neighbor.ground_c:
		ensure_custom_grounds()
	if neighbor.ground_e:
		ensure_more_grounds()
	if neighbor.tint:
		ensure_tint()
	if neighbor.slope_kind:
		ensure_slope_kinds()
	if neighbor.slope_coverage:
		ensure_coverage()
	if neighbor.grass_shape:
		ensure_grass_shape()
	if neighbor.grass_kind:
		ensure_grass_kind()
	for lengthwise in n:
		var l := lengthwise - (n - 1) / 2 + (over_there - 1) / 2 - lengthwise_offset
		var beside := maxi(maxi(-l, l - over_there + 1), 0) # Points beyond the neighbor fade out softly.
		if beside > depth:
			continue
		var j := neighbor._edge_point(across, clampi(l, 0, over_there - 1), 0)
		var inner := neighbor._edge_point(across, clampi(l, 0, over_there - 1), 1)
		var rim := neighbor.heights[j] + heights_offset
		# Continue the neighbor's slope briefly, otherwise a kink appears.
		var steepness := clampf((neighbor.heights[j] - neighbor.heights[inner]) / CELL, -1.0, 1.0)
		var mirror := neighbor.water[j] if neighbor.water else NO_WATER
		var sideways := 1.0 - smoothstep(0.0, float(depth), float(beside))
		for t in depth:
			var i := _edge_point(side, lengthwise, t)
			var share := (1.0 - smoothstep(0.0, float(depth), float(t))) * sideways * _protection(side, lengthwise, t)
			if share <= 0.0:
				continue
			var d := t * CELL
			heights[i] = lerpf(heights[i], rim + steepness * d * exp(-d * 0.5), share)
			var k := i * 4
			var m := j * 4
			var opaque := clampf(share * 1.6, 0.0, 1.0)
			for c in 4:
				ground_a[k + c] = roundi(lerpf(ground_a[k + c], neighbor.ground_a[m + c], opaque))
				if c < 3:
					ground_b[k + c] = roundi(lerpf(ground_b[k + c], neighbor.ground_b[m + c], opaque))
				if ground_c:
					ground_c[k + c] = roundi(lerpf(ground_c[k + c], neighbor.ground_c[m + c] if neighbor.ground_c else 0, opaque))
					ground_d[k + c] = roundi(lerpf(ground_d[k + c], neighbor.ground_d[m + c] if neighbor.ground_d else 0, opaque))
				if ground_e:
					ground_e[k + c] = roundi(lerpf(ground_e[k + c], neighbor.ground_e[m + c] if neighbor.ground_e else 0, opaque))
					ground_f[k + c] = roundi(lerpf(ground_f[k + c], neighbor.ground_f[m + c] if neighbor.ground_f else 0, opaque))
			if tint:
				for c in 4:
					tint[k + c] = roundi(lerpf(tint[k + c], neighbor.tint[m + c] if neighbor.tint else 0, opaque))
			if slope_coverage:
				slope_coverage[i] = roundi(lerpf(slope_coverage[i], neighbor.slope_coverage[j] if neighbor.slope_coverage else 0, opaque))
			if grass_shape:
				var shape := as_grass_bytes(grass_values(i).lerp(neighbor.grass_values(j), opaque))
				for c in 4:
					grass_shape[k + c] = shape[c]
			if share > 0.5:
				ground_b[k + 3] = neighbor.ground_b[m + 3]
				if grass_kind and neighbor.ground_b[m + 3] > 127: # With its shape, otherwise a distorted model would stand there.
					grass_kind[i] = maxi(grass_index(neighbor.grass_type_at(j)), 0)
					if grass_shape:
						var whole := as_grass_bytes(neighbor.grass_values(j))
						for c in 4:
							grass_shape[k + c] = whole[c]
				if slope_kind:
					slope_kind[i] = neighbor.slope_kind[j] if neighbor.slope_kind else 0
			if water and share > 0.3:
				if mirror > NO_WATER:
					water[i] = mirror + heights_offset
					water_target[i] = maxf(water[i] - heights[i], 0.0)
					water_kind[i] = neighbor.water_kind[j] if neighbor.water_kind else WaterKind.LAKE
					# What already flows keeps its direction. New water continues to flow as it does next door.
					if current_x and current_toward(i) == Vector2.ZERO:
						set_current(i, neighbor.current_toward(j))
				elif share > 0.6:
					water[i] = NO_WATER
	connected |= 1 << side
	modified = true


## Keeps edges fixed that are already connected to other neighbors. At the own edge it is always 1.
func _protection(side: MapSide, lengthwise: int, t: int) -> float:
	if t == 0:
		return 1.0
	var beginning := MapSide.WEST if side in [MapSide.NORTH, MapSide.SOUTH] else MapSide.NORTH
	var protection := 1.0
	if connected & (1 << beginning):
		protection *= lengthwise / float(lengthwise + t)
	if connected & (1 << opposite(beginning)):
		var rest := points() - 1 - lengthwise
		protection *= rest / float(rest + t)
	if connected & (1 << opposite(side)):
		var rest := points() - 1 - t
		protection *= rest / float(rest + t)
	return protection

#endregion
