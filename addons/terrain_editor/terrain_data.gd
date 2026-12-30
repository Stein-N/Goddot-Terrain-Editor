@tool
@icon("icons/terrain.svg")
class_name TerrainData
extends Resource
## A map: heights, grounds, tall grass and placed objects. Saved as its own .res file.
##
## All positions are local coordinates of the terrain node, whose origin is at the center of the map.

enum Ground { MEADOW, DIRT, SAND, ROCK, FOREST_FLOOR, PAVING, ASPHALT, GRAVEL }
enum Layer { HEIGHT = 1, GROUND = 2, GRASS = 4, OBJECTS = 8, WATER = 16, FOLIAGE = 128, COLOR = 256, DECAL = 512, LINES = 1024, EVERYTHING = 1951 }
enum WaterKind { RIVER, LAKE, SEA, POND } ## From POND on it holds more, see pond_kind().
const POND_EDGE_MIN := 0.2 ## Minimum height of the shore above the water of a pond, in meters.
const POND_EDGE_MAX := 2.0
enum MapSide { NORTH, EAST, SOUTH, WEST }

const CUSTOM_FROM := 8 ## The first custom ground of a map.
const CUSTOM_SLOTS := 16 ## This many custom grounds fit on one map, and as many custom curbs. The appearance can offer many more.
const CURB_FROM := TerrainAppearance.CURB_FIXED ## The first custom curb of a map.
const GROUND_NAMES: Array[StringName] = [&"Meadow", &"Dirt", &"Sand", &"Rock", &"Forest floor", &"Paving", &"Asphalt", &"Gravel"]
const CELL := 0.5 ## Distance between height points in meters.
const SIZES: Array[int] = [64, 128, 192, 256]
const NO_WATER := -10000.0
## Everything that is stored for each point: which layers it belongs to, how many values a point has, and whether it continues
## into the new area when the map gets larger. A new field only needs a line here and, if it can be empty, one in _create_for().
const FIELDS := {
	&"heights": [Layer.HEIGHT, 1, true],
	&"ground_a": [Layer.GROUND | Layer.GRASS, 4, true],
	&"ground_b": [Layer.GROUND | Layer.GRASS, 4, true],
	&"ground_c": [Layer.GROUND | Layer.GRASS, 4, true],
	&"ground_d": [Layer.GROUND | Layer.GRASS, 4, true],
	&"ground_e": [Layer.GROUND | Layer.GRASS, 4, true],
	&"ground_f": [Layer.GROUND | Layer.GRASS, 4, true],
	&"slope_kind": [Layer.GROUND | Layer.GRASS, 1, true],
	&"slope_coverage": [Layer.GROUND | Layer.GRASS, 1, true],
	&"road_ground": [Layer.GROUND | Layer.GRASS, 1, true],
	&"road_edge": [Layer.GROUND | Layer.GRASS, 1, true],
	&"road_curb": [Layer.GROUND | Layer.GRASS, 4, true],
	&"grass_shape": [Layer.GROUND | Layer.GRASS, 4, true],
	&"grass_kind": [Layer.GROUND | Layer.GRASS, 1, true],
	&"water": [Layer.WATER, 1, false],
	&"water_target": [Layer.WATER, 1, false],
	&"water_kind": [Layer.WATER, 1, false],
	&"wall_edge": [Layer.WATER, 1, false],
	&"current_x": [Layer.WATER, 1, false],
	&"current_z": [Layer.WATER, 1, false],
	&"tint": [Layer.COLOR, 4, false],
}
## Everything else that strokes change, with its layers. These lists are always stored as a whole, only of foliage a part.
const LISTS := {
	&"ground_slots": Layer.GROUND | Layer.GRASS, &"curb_slots": Layer.GROUND | Layer.GRASS,
	&"grass_types": Layer.GROUND | Layer.GRASS, &"types": Layer.OBJECTS, &"objects": Layer.OBJECTS, &"falls": Layer.WATER, &"decal_types": Layer.DECAL, &"decal": Layer.DECAL,
	&"foliage_types": Layer.FOLIAGE, &"foliage": Layer.FOLIAGE, &"lines": Layer.LINES,
}
const STEP_SIZE := 6 ## Values per object: x, z, rotation, scale, length in m (chains only), random number for the variant.
const REVISION := 3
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
const CURB_STEP := 0.1 ## Curbs are a multiple of this wide, at most CURB_WIDEST.
const CURB_WIDEST := 3.0
const CURB_RISE := 0.05 ## Steps for how much higher than the road they are, at most CURB_HIGHEST. The shader uses the same value.
const CURB_HIGHEST := 0.35
const CURB_RAMP := 0.5 ## The collision climbs a raised curb over this many meters, otherwise characters would get stuck at it.
const CURB_ROUND := 32.0
const EDGE_RANGE := 1.25 ## The distance to a hard edge is known up to this many meters on both sides. The shader uses the same value.
const GRASS_MAX := 255 ## How many models a byte per point can tell apart.

## Layout of the file. Up to version 1, chains had a factor instead of the length. Up to version 2, maps refer to scripts for
## spawn zones and areas that no longer exist, which saving them once removes.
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
## Which surface of the appearance each custom ground of this map stands for, two bytes each, 0: none yet. Empty: the one with the same
## number, as in all maps from before an appearance could hold more surfaces than a map.
@export_storage var ground_slots := PackedByteArray(): set = _set_ground_slots
## The same for the custom curbs in road_curb.
@export_storage var curb_slots := PackedByteArray()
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
## Curbs of roads, four bytes per point: which one (0 is none) and how high it is, how far inside the road the point lies, how far
## along it and how wide the curb is, see curb_bytes(). Empty as long as there are none.
@export_storage var road_curb := PackedByteArray()
## Vertical walls of ponds: how far inside the wall each point lies, see edge_byte(). 0 is too far outside to matter. Only counts
## where the pond still is, see wall_side(). Empty as long as there are none.
@export_storage var wall_edge := PackedByteArray()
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
	var amount := points() * points()
	for what: StringName in FIELDS:
		var there: int = get(what).size()
		if there != amount * FIELDS[what][1] and (there > 0 or what in [&"heights", &"ground_a", &"ground_b"]):
			return false
	return ground_slots.size() in [0, CUSTOM_SLOTS * 2] and curb_slots.size() in [0, CUSTOM_SLOTS * 2] and types.size() == objects.size() and foliage.size() == foliage_types.size() and decal.size() == decal_types.size() \
			and ground_c.is_empty() == ground_d.is_empty() and ground_e.is_empty() == ground_f.is_empty() and (ground_e.is_empty() or not ground_c.is_empty()) \
			and road_ground.is_empty() == road_edge.is_empty() and (road_curb.is_empty() or not road_edge.is_empty())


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
	_create([&"tint"])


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


## Does a path lie at this grid point? Dirt, rock, paving, asphalt, gravel and custom grounds count, nothing grows there by itself.
func is_path(i: int) -> bool:
	i *= 4
	var share := ground_a[i] + ground_a[i + 2] + ground_b[i] + ground_b[i + 1] + ground_b[i + 2]
	for field: PackedByteArray in [ground_c, ground_d, ground_e, ground_f]:
		if field:
			share += field[i] + field[i + 1] + field[i + 2] + field[i + 3]
	return share > 100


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


## Number of a model for grass_kind, 0 for blades (null). -1 if no more fit.
func grass_index(type: TerrainGrassType) -> int:
	if type == null:
		return 0
	var index := grass_types.find(type)
	if index < 0:
		if grass_types.size() >= GRASS_MAX:
			return -1
		grass_types.append(type)
		index = grass_types.size() - 1
	return index + 1


## The model at a grid point, null for blades.
func grass_type_at(i: int) -> TerrainGrassType:
	var index := grass_kind[i] if grass_kind else 0
	return grass_types[index - 1] if index > 0 and index <= grass_types.size() else null


func ensure_grass_kind() -> void:
	_create([&"grass_kind"])


func ensure_grass_shape() -> void:
	_create([&"grass_shape"])



## Height of the water level or NO_WATER if the ground here is dry.
func water_at(pos: Vector2) -> float:
	if water.is_empty() or not is_on_map(pos):
		return NO_WATER
	var mirror := water[_nearest_point(pos)]
	return mirror if mirror > height_at(pos) else NO_WATER


## Creates the water storage. Only with the first lake, so that dry maps stay small.
func ensure_water() -> void:
	_create([&"water"])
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


## A pond remembers in its kind whether its water is clear, how high the shore stands above it and whether its walls are vertical.
static func pond_kind(clear: bool, edge: float, upright := false) -> int:
	return WaterKind.POND + int(clear) + 2 * roundi((clampf(edge, POND_EDGE_MIN, POND_EDGE_MAX) - POND_EDGE_MIN) * 10.0) + 64 * int(upright)


static func is_pond(kind: int) -> bool:
	return kind >= WaterKind.POND


static func is_clear(kind: int) -> bool:
	return kind >= WaterKind.POND and (kind - WaterKind.POND) & 1 == 1


## Height of the shore above the water of a pond.
static func pond_edge(kind: int) -> float:
	return POND_EDGE_MIN + ((kind - WaterKind.POND & 63) >> 1) * 0.1


static func is_upright(kind: int) -> bool:
	return kind >= WaterKind.POND + 64


## Where a point lies at the vertical wall of a pond: 1 in the basin, -1 on the ground beside it, 0 if there is none.
func wall_side(i: int) -> int:
	if wall_edge.is_empty() or wall_edge[i] == 0:
		return 0
	if wall_edge[i] < 128:
		return -1
	return 1 if water[i] > NO_WATER and is_upright(water_kind[i]) else 0


## Like edge_byte(), but always on the same side as the water, even right at the edge.
static func wall_byte(inside: float) -> int:
	return maxi(edge_byte(inside), 128) if inside > 0.0 else mini(edge_byte(inside), 127)


func ensure_walls() -> void:
	ensure_water()
	_create([&"wall_edge"])


## Creates the storage for the current, only with the first river.
func ensure_current() -> void:
	_create([&"current_x", &"current_z"])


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


#region Custom grounds

## The number of a ground in the appearance, 0 if it stands for none there.
func surface_of(ground: int) -> int:
	return _number_in(ground_slots, ground, CUSTOM_FROM)


## The ground that stands for a surface of the appearance on this map, -1 if there is none yet.
func ground_of(surface: int) -> int:
	return _slot_of(ground_slots, surface, CUSTOM_FROM, _is_used)


## The same, but creates it if necessary. -1 if the map already uses as many others as it can hold.
func take_ground(surface: int) -> int:
	return _take_slot(&"ground_slots", surface, CUSTOM_FROM, _is_used)


## Would take_ground() find a place?
func has_room_for(surface: int) -> bool:
	return _has_slot_for(ground_slots, surface, CUSTOM_FROM, _is_used)


## The same for curbs: the number in the appearance, see TerrainAppearance.curbs().
func curb_type_of(curb: int) -> int:
	return _number_in(curb_slots, curb, CURB_FROM)


func take_curb(type: int) -> int:
	return _take_slot(&"curb_slots", type, CURB_FROM, _is_curb_used)


func has_room_for_curb(type: int) -> bool:
	return _has_slot_for(curb_slots, type, CURB_FROM, _is_curb_used)


static func _number_in(slots: PackedByteArray, here: int, from: int) -> int:
	return slots.decode_u16((here - from) * 2) if here >= from and slots else here


static func _slot_of(slots: PackedByteArray, number: int, from: int, is_used: Callable) -> int:
	if number < from:
		return number
	if slots.is_empty():
		return number if number < from + CUSTOM_SLOTS and is_used.call(number) else -1
	for k in CUSTOM_SLOTS:
		if slots.decode_u16(k * 2) == number:
			return from + k
	return -1


static func _has_slot_for(slots: PackedByteArray, number: int, from: int, is_used: Callable) -> bool:
	return _slot_of(slots, number, from, is_used) >= 0 \
			or range(from, from + CUSTOM_SLOTS).any(func(i: int) -> bool: return _number_in(slots, i, from) == 0 or not is_used.call(i))


func _take_slot(what: StringName, number: int, from: int, is_used: Callable) -> int:
	var slots: PackedByteArray = get(what).duplicate()
	var there := _slot_of(slots, number, from, is_used)
	if there >= 0:
		return there
	if slots.is_empty():
		slots.resize(CUSTOM_SLOTS * 2)
		for k in CUSTOM_SLOTS:
			if is_used.call(from + k):
				slots.encode_u16(k * 2, from + k)
	var all := range(from, from + CUSTOM_SLOTS)
	var free_slot := all.find_custom(func(i: int) -> bool: return _number_in(slots, i, from) == 0)
	if free_slot < 0: # Painted over in the meantime? Then another one can take its place.
		free_slot = all.find_custom(func(i: int) -> bool: return not is_used.call(i))
	if free_slot < 0:
		return -1
	slots.encode_u16(free_slot * 2, number)
	set(what, slots)
	return from + free_slot


## For a short time there was only one byte for each of them.
func _set_ground_slots(value: PackedByteArray) -> void:
	ground_slots = value
	if value.size() == CUSTOM_SLOTS:
		ground_slots = PackedByteArray()
		for number in value:
			ground_slots.append_array(PackedByteArray([number, 0]))


## Is a custom ground painted anywhere, or could moving a line bring it back?
func _is_used(ground: int) -> bool:
	var i := ground - CUSTOM_FROM
	var field: PackedByteArray = [ground_c, ground_d, ground_e, ground_f][i / 4]
	if _is_filled(_channel(field, i % 4, 4)) or road_ground.has(ground):
		return true
	return lines.any(func(l: TerrainLine) -> bool:
		if l.kind != TerrainLine.Kind.ROAD and l.kind != TerrainLine.Kind.RIVER:
			return false
		var per := l.ground_before.size() / maxi(l.ground_positions.size(), 1)
		return l.settings.get(&"ground") == ground and l.kind == TerrainLine.Kind.ROAD or i + 8 < per and _is_filled(_channel(l.ground_before, i + 8, per)))


func _is_curb_used(curb: int) -> bool:
	return _has_curb(_channel(road_curb, 0, 4), curb) or lines.any(func(l: TerrainLine) -> bool:
		var per := l.edge_before.size() / maxi(l.edge_positions.size(), 1) # Ground, distance and the four bytes of the curb.
		return l.settings.get(&"curb", 0) == curb or per > 2 and _has_curb(_channel(l.edge_before, 2, per), curb))


## Is this curb among the first bytes of curb_bytes(), no matter how high?
static func _has_curb(bytes: PackedByteArray, curb: int) -> bool:
	return range(0, 256, 32).any(func(high: int) -> bool: return bytes.has(curb | high))


## Every "per"-th value of a field. As an image it takes no loop.
static func _channel(field: PackedByteArray, channel: int, per: int) -> PackedByteArray:
	if field.is_empty():
		return field
	var amount := field.size() / per
	return Image.create_from_data(per, amount, false, Image.FORMAT_R8, field).get_region(Rect2i(channel, 0, 1, amount)).get_data()


static func _is_filled(field: PackedByteArray) -> bool:
	return field.count(0) < field.size()


## The shares of the surfaces of the appearance at a point, only those above 0: number -> 1 to 255.
func surfaces_at(i: int) -> Dictionary:
	var out := {}
	var first := CUSTOM_FROM
	for field: PackedByteArray in [ground_c, ground_d, ground_e, ground_f] if ground_c else []:
		if field and field.decode_u32(i * 4):
			for c in 4:
				if field[i * 4 + c] and surface_of(first + c):
					out[surface_of(first + c)] = field[i * 4 + c]
		first += 4
	return out

#endregion


func ensure_custom_grounds() -> void:
	_create([&"ground_c", &"ground_d"])


## Also the slots from 16 on.
func ensure_more_grounds() -> void:
	_create([&"ground_c", &"ground_d", &"ground_e", &"ground_f"])


func ensure_slope_kinds() -> void:
	_create([&"slope_kind"])


func ensure_coverage() -> void:
	_create([&"slope_coverage"])


func ensure_road_edges() -> void:
	_create([&"road_ground", &"road_edge"])


func ensure_road_curbs() -> void:
	_create([&"road_ground", &"road_edge", &"road_curb"])


## Fields are only created when something needs them, so that simple maps stay small.
func _create(fields: Array[StringName]) -> void:
	for what in fields:
		if get(what).is_empty():
			set(what, _blank(what, heights.size()))


## Creates a field along with those it belongs to.
func _create_for(what: StringName) -> void:
	match what:
		&"ground_c", &"ground_d": ensure_custom_grounds()
		&"ground_e", &"ground_f": ensure_more_grounds()
		&"road_ground", &"road_edge": ensure_road_edges()
		&"road_curb": ensure_road_curbs()
		&"water", &"water_target", &"water_kind": ensure_water()
		&"current_x", &"current_z": ensure_current()
		&"wall_edge": ensure_walls()
		_: _create([what])


## What a field holds where nothing has been stored yet, for this many points.
static func _blank(what: StringName, amount: int) -> Variant:
	if what == &"grass_shape":
		return _default_grass_shape(amount)
	var out: Variant = PackedFloat32Array() if what in [&"heights", &"water", &"water_target"] else PackedByteArray()
	out.resize(amount * FIELDS[what][1])
	if what == &"water":
		out.fill(NO_WATER)
	elif what == &"water_kind":
		out.fill(WaterKind.LAKE)
	return out


static func curb_depth(inside: float) -> int:
	return clampi(roundi((inside + 1.0) * 51.0), 0, 255)


## One point of road_curb. "inside" goes from -1 to 4 m, the way along the road starts over after CURB_ROUND meters, and the width
## has steps of CURB_STEP and the height steps of CURB_RISE. terrain.gdshader reads it.
static func curb_bytes(kind: int, inside: float, along: float, width: float, high := 0.0) -> PackedByteArray:
	var way := posmod(roundi(along / CURB_ROUND * 2048.0), 2048)
	return PackedByteArray([kind | clampi(roundi(high / CURB_RISE), 0, 7) << 5 if kind else 0, curb_depth(inside), way & 255, way >> 8 | clampi(roundi(width / CURB_STEP) - 1, 0, 31) << 3])


## How far beyond its curb a grid point lies in a road, in steps of 1/510 m. Without a curb the edge of the road counts. In whole
## numbers, as terrain.gdshader has to come to exactly the same result.
func beyond_curb(i: int) -> int:
	i *= 4
	return road_curb[i + 1] * 10 - 510 - (((road_curb[i + 3] >> 3) + 1) * 51 if road_curb[i] else 0)


## How much lower than the ground beside it a road with a raised curb lies at a grid point, in meters. "heights" does not know about
## it, so the curb can be changed at any time. Only valid if there is a road_curb.
func lowered(i: int) -> float:
	var high := road_curb[i * 4] >> 5
	return high * CURB_RISE if high and road_edge[i] >= 128 and beyond_curb(i) > 0 else 0.0


## The same for the collision: a ramp over this many meters instead of a step.
func lowered_ramp(i: int, ramp := CURB_RAMP) -> float:
	var deep := lowered(i)
	return deep * minf(beyond_curb(i) / (510.0 * ramp), 1.0) if deep else 0.0


## Is there a vertical step between a lowered grid point and this one, which is not? No if another road goes on there.
func is_beside_curb(i: int) -> bool:
	return beyond_curb(i) <= 0 and (road_edge[i] < 128 or road_curb[i * 4] >= 32)


## The height you see at this spot. Like height_at(), but roads with a raised curb lie lower and walls of ponds are vertical.
func standing_height(pos: Vector2) -> float:
	var high := height_at(pos)
	if (road_curb.is_empty() and wall_edge.is_empty()) or not is_on_map(pos):
		return high
	var n := points()
	var p := (pos + Vector2.ONE * size * 0.5) / CELL
	var x := mini(int(p.x), n - 2)
	var z := mini(int(p.y), n - 2)
	var i := z * n + x
	if wall_edge:
		var sides := [i, i + 1, i + n, i + n + 1].map(wall_side)
		if 1 in sides and -1 in sides and not 0 in sides:
			var way := 0.0
			var total := Vector2.ZERO # Heights and weights on the ground, then in the basin.
			var weights := Vector2.ZERO
			for k in 4:
				var corner := i + k % 2 + k / 2 * n
				var weight := (p.x - x if k % 2 else 1.0 - p.x + x) * (p.y - z if k / 2 else 1.0 - p.y + z)
				way += edge_distance(wall_edge[corner]) * weight
				total[int(sides[k] == 1)] += heights[corner] * maxf(weight, 0.001)
				weights[int(sides[k] == 1)] += maxf(weight, 0.001)
			return total[int(way > 0.0)] / weights[int(way > 0.0)]
	if road_curb.is_empty():
		return high
	if road_curb[i * 4] | road_curb[i * 4 + 4] | road_curb[(i + n) * 4] | road_curb[(i + n) * 4 + 4] < 32:
		return high
	var deep := Vector4.ZERO
	var beyond := Vector4.ZERO
	var step := false
	for k in 4:
		var corner := i + k % 2 + k / 2 * n
		deep[k] = lowered(corner)
		beyond[k] = beyond_curb(corner)
		step = step or deep[k] == 0.0 and is_beside_curb(corner)
	var share := Vector4((1.0 - p.x + x) * (1.0 - p.y + z), (p.x - x) * (1.0 - p.y + z), (1.0 - p.x + x) * (p.y - z), (p.x - x) * (p.y - z))
	if step:
		return high - (deep[deep.max_axis_index()] if beyond.dot(share) > 0.0 else 0.0)
	return high - deep.dot(share)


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
		var spacing := p.y - standing_height(Vector2(p.x, p.z))
		if spacing <= 0.0:
			if t == of:
				return Vector3.INF # Camera below the terrain or view from the side.
			for k in 12:
				var center := (before + t) * 0.5
				p = start + direction * center
				if p.y > standing_height(Vector2(p.x, p.z)):
					before = center
				else:
					t = center
			p = start + direction * t
			p.y = standing_height(Vector2(p.x, p.z))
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
	for what: StringName in FIELDS:
		if layers_mask & FIELDS[what][0]:
			z[what] = _cut(get(what), region, FIELDS[what][1])
	for what: StringName in LISTS:
		if layers_mask & LISTS[what]:
			z[what] = _copy_of(get(what))
	if z.has("foliage"):
		for k in foliage.size():
			z.foliage[k] = _cut(foliage[k], region, 1)
	return z


func write(z: Dictionary) -> void:
	var region: Rect2i = z.region
	size = z.get("size", size)
	connected = z.get("connected", connected)
	for what: StringName in FIELDS:
		if not z.has(what):
			continue
		var source: Variant = z[what]
		if region == everything():
			set(what, source.duplicate())
		elif source or get(what):
			if source.is_empty(): # When this state was created, the map had no such field yet.
				if what in [&"water_target", &"water_kind"] and z.water:
					continue # From an old version. It was a lake then, see ensure_water().
				source = _blank(what, region.get_area())
			_create_for(what)
			set(what, _with_patch(get(what), source, region, FIELDS[what][1]))
	for what: StringName in LISTS:
		if z.has(what) and what != &"foliage":
			set(what, _copy_of(z[what]))
	if z.has("foliage"):
		foliage.resize(z.foliage.size())
		for k in foliage.size():
			if foliage[k].size() != heights.size():
				foliage[k].resize(heights.size())
			foliage[k] = z.foliage[k].duplicate() if region == everything() else _with_patch(foliage[k], z.foliage[k], region, 1)
	modified = true


## Copy of everything that strokes change. Fields only take up memory again once one of the two changes.
func snapshot() -> TerrainData:
	var out := TerrainData.new()
	out.size = size
	for what: StringName in FIELDS.keys() + LISTS.keys():
		out.set(what, _copy_of(get(what)))
	return out


static func _copy_of(value: Variant) -> Variant:
	var out: Variant = value.duplicate()
	if value is Array and value and typeof(value[0]) >= TYPE_PACKED_BYTE_ARRAY:
		for k in out.size(): # Otherwise both lists would hold the same arrays.
			out[k] = out[k].duplicate()
	return out


## The part of a field that lies in this region, "per" is the number of values per point.
func _cut(source: Variant, r: Rect2i, per: int) -> Variant:
	if r == everything() or source.is_empty():
		return source.duplicate()
	var n := points() * per
	var out: Variant = source.slice(0, 0)
	for y in range(r.position.y, r.end.y):
		out.append_array(source.slice(y * n + r.position.x * per, y * n + r.end.x * per))
	return out


## The field with another content in this region. Whole rows are put together, that is much faster than point by point.
func _with_patch(field: Variant, patch: Variant, r: Rect2i, per: int) -> Variant:
	if not r.has_area():
		return field
	var n := points() * per
	var row := r.size.x * per
	var there := r.position.y * n + r.position.x * per
	var out: Variant = field.slice(0, there)
	for k in r.size.y:
		out.append_array(patch.slice(k * row, (k + 1) * row))
		var next: int = there + n if k < r.size.y - 1 else field.size()
		out.append_array(field.slice(there + row, next))
		there += n
	return out.slice(0) # While growing it reserves up to twice the memory.

#endregion


## Returns the map in a new size as a state for write(). The center stays where it is.
func in_size(new_size: int) -> Dictionary:
	var d := TerrainData.create_new(new_size)
	var n := d.points()
	var offset := (n - points()) / 2
	for what: StringName in FIELDS:
		d.set(what, _resized(get(what), n, FIELDS[what][1], FIELDS[what][2], _blank(what, 1)))
	for z in n if offset > 0 else 0: # No tall grass in the new area.
		for x in n:
			if mini(x, z) < offset or maxi(x, z) >= n - offset:
				d.ground_b[(z * n + x) * 4 + 3] = 0
	d.ground_slots = ground_slots
	d.curb_slots = curb_slots
	d.grass_types = grass_types
	d.types = types
	d.falls = d._stretches_on_map(falls)
	d.decal_types = decal_types
	d.foliage_types = foliage_types
	var still := PackedByteArray([0])
	for field in foliage:
		d.foliage.append(_resized(field, n, 1, false, still))
	var new_objects: Array[PackedFloat32Array] = []
	for list in objects:
		var remains := PackedFloat32Array()
		for i in range(0, list.size(), STEP_SIZE):
			if d.is_on_map(Vector2(list[i], list[i + 1])):
				remains.append_array(list.slice(i, i + STEP_SIZE))
		new_objects.append(remains)
	d.objects = new_objects
	var new_decals: Array[PackedFloat32Array] = []
	for list in decal:
		var remains := PackedFloat32Array()
		for i in range(0, list.size(), DECAL_STEP):
			if d.is_on_map(Vector2(list[i], list[i + 2])):
				remains.append_array(list.slice(i, i + DECAL_STEP))
		new_decals.append(remains)
	d.decal = new_decals
	var out := d.total()
	out.erase(&"lines") # Their points do not depend on the size.
	return out


## A field for a map with "n" points per edge around the same center. New areas continue the edge values so that no ledge
## appears, or hold "blank".
func _resized(source: Variant, n: int, per: int, continues: bool, blank: Variant) -> Variant:
	if source.is_empty():
		return source.duplicate()
	var old := points()
	var offset := (n - old) / 2
	var out: Variant = source.slice(0, 0)
	for y in n:
		var from := clampi(y - offset, 0, old - 1) * old * per
		var row: Variant = source.slice(from, from + old * per)
		if offset > 0:
			var left: Variant = _repeated(row.slice(0, per) if continues else blank, offset)
			var right: Variant = _repeated(row.slice(-per) if continues else blank, offset)
			if not continues and (y < offset or y >= n - offset):
				row = _repeated(blank, old)
			left.append_array(row)
			left.append_array(right)
			row = left
		out.append_array(row.slice(maxi(-offset, 0) * per, (maxi(-offset, 0) + n) * per))
	return out.slice(0) # While growing it reserves up to twice the memory.


static func _repeated(point: Variant, amount: int) -> Variant:
	var out: Variant = point.duplicate()
	while out.size() < point.size() * amount:
		out.append_array(out)
	return out.slice(0, point.size() * amount)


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
	var surfaces := {} # Next door the same number may stand for something else.
	for l in over_there:
		surfaces.merge(neighbor.surfaces_at(neighbor._edge_point(across, l, 0)))
	for surface: int in surfaces:
		if take_ground(surface) >= CUSTOM_FROM + CUSTOM_SLOTS / 2:
			ensure_more_grounds()
		else:
			ensure_custom_grounds()
	var beside_it := PackedInt32Array()
	beside_it.resize(CUSTOM_SLOTS)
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
		if ground_c:
			var shares := neighbor.surfaces_at(j)
			for c in CUSTOM_SLOTS:
				beside_it[c] = shares.get(surface_of(CUSTOM_FROM + c), 0)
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
					ground_c[k + c] = roundi(lerpf(ground_c[k + c], beside_it[c], opaque))
					ground_d[k + c] = roundi(lerpf(ground_d[k + c], beside_it[4 + c], opaque))
				if ground_e:
					ground_e[k + c] = roundi(lerpf(ground_e[k + c], beside_it[8 + c], opaque))
					ground_f[k + c] = roundi(lerpf(ground_f[k + c], beside_it[12 + c], opaque))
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
