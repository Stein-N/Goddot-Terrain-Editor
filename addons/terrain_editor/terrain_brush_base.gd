@tool
extends RefCounted
## What all brushes share: settings, the state during a stroke and the tools for shaping paths and grounds. See terrain_brush.gd.

const Data := preload("terrain_data.gd")
const RiverNetwork := preload("terrain_river_network.gd")
const Slopes := preload("terrain_slopes.gd")
const Lines := preload("terrain_lines.gd")
const BrushShape := preload("terrain_brush_shape.gd")
const Shore := preload("terrain_shore.gd")
const LINE_KINDS := { Tool.RIVER: TerrainLine.Kind.RIVER, Tool.ROAD: TerrainLine.Kind.ROAD }

enum Tool { SELECTION, RAISE, LOWER, SMOOTH, FLATTEN, PLATEAU, RAMP, GROUND, ROAD, ROW, GRASS, ERASER, LAKE, RIVER, SCATTER, CONNECT, FOLIAGE, SEA, DECAL, TINT, LINE, SLOPE, SHORE, SLOPE_TEXTURE, JETTY, BRIDGE, WALL, TREE, BUSH, PLANT, OBJECT, HEDGE, PLACE }
## Instead of the brush, these tools can also work on a whole area at once, see fill_up().
const PATCHES := [Tool.RAISE, Tool.LOWER, Tool.SMOOTH, Tool.FLATTEN, Tool.PLATEAU, Tool.GROUND, Tool.TINT, Tool.GRASS, Tool.FOLIAGE, Tool.SCATTER, Tool.ERASER, Tool.LAKE, Tool.SEA]
## These line tools can also drag out a closed shape, see TerrainLine.outline().
const OUTLINES := [Tool.RIVER, Tool.ROAD, Tool.WALL, Tool.HEDGE, Tool.JETTY, Tool.TREE, Tool.BUSH, Tool.PLANT, Tool.OBJECT]
const CURB_SHARE := 0.6
enum Depth { IS_FIXED, FROM_TO, NATURAL }
enum Bed { FOREST_FLOOR, MUD } ## What a pond is lined with.
enum Slope {
	LEDGE, ## Level ledge at the height of the first click, inverted a niche.
	BULGE, ## Pushes the slope out horizontally, inverted inward.
	STEEPEN, ## Moves foot and top edge closer together, inverted softer.
	FISSURE, ## Ribs and gullies, inverted softer.
}

const LIFT := 8.0 ## Meters per second at full strength.
const EMBANKMENT := 2.0 ## Width of the soft transition beside roads and shores in meters.
const SHORE := 0.2 ## The shore lies this high above the water level.
const SHORE_INCLINE := 0.7 ## Stays below 45 degrees even across corners, so that you can walk back out of the water.
const STEEP_BANK := 2.5
## Ready-made ponds for the toolbars: name, description, clear water, height of the wall, bed.
const PONDS := [
	["Blue", "Blue water almost up to the meadow; you can barely see the bed.", false, 0.2, Bed.FOREST_FLOOR],
	["Forest", "Clear water over forest floor.", true, 0.6, Bed.FOREST_FLOOR],
	["Mud", "Clear water over an almost black bed.", true, 0.6, Bed.MUD],
]
const MUD := Color(0.10, 0.10, 0.08) ## Tinted like this, forest floor becomes mud.
const MUD_COVERS := 0.75
const BEACH := 6.0 ## Width of the sea beach in meters.
const INFLUENCE := 100 ## A new shore affects the depth over this many points.
const MAX_DEPTH: Array[float] = [5.0, 15.0, 30.0] ## Per water type, see TerrainData.WaterKind.
const MIN_DEPTH := 1.0
const WATERFALL_FROM := 0.7 ## From this height on, a steep drop becomes a waterfall.
const RIVER_STEEP := 0.5 ## From this gradient on, measured over one and a half meters, a river plunges down in steps. Below that it becomes rapids.
const RIVER_STEEP_EDGE := 0.3 ## The outer ends of a steep slope may be this flat and still belong to it.
const FALL_LANDING := 1.5 ## This far before the edge the river is at least as wide as the fall, in meters.
const BASIN_LENGTH := 4.0 ## Each pool between two waterfalls gets at least this much room, in meters.
const SHORE_SLOPE := 7.0 ## The bank of a river blends into a slope over at most this width.
const SHORE_ROCK := 0.6 ## From this gradient of the slope on, a river bank is made of rock instead of sand.
const RIM_SOFT := 0.9 ## The outline of a plateau is smoothed over this distance after release.
const RIM_WIDE := 1.0 ## The embankment of a plateau does not get wider than this.
const SLOPE_THROAT := 0.75 ## The angle between ledge and wall is rounded over this distance, horizontally in meters.
const SLOPE_FROM := 0.08 ## Any flatter and the ground does not count as a slope, then there is no "outward".
const SLOPE_THRUST := 0.6 ## A stroke pushes the slope at most this far, as a fraction of the radius. More would fold it.
const SLOPE_STEEP := 3.5 ## From this gradient on, measured over two cells, the brush does not make a wall any steeper.
const SLOPE_CRACKS := 2.5 ## Depth of the gullies for Fissure in meters.
const SLOPE_STEEPNESS := 0.8 ## From this steepness on (Y of the normal, about 37 degrees) slope plants grow, below it everything else.
const SLOPE_OVERPAINTED := 12.0 ## When painting, ground this many degrees flatter than the limit for rock already counts as a slope.
const STEEPNESS_SOFT := 2.0 ## The steepness filter blends over this many degrees before and after the limit.

var active_tool := Tool.RAISE
var radius := 3.0
var strength := 0.5
var angular := false
var reverse := false
var ground: int = Data.Ground.DIRT
var step_height := 2.0 ## Height of a plateau step in meters.
var limited := false ## Raising only fills up to the height of the first click, lowering only wears down to it.
var fixed_height := NAN ## Flatten pulls toward this height. NAN: toward that of the first click.
var shape: Image ## Brush shape for Raise and Lower, see terrain_brush_shape.gd. Without one the brush is round or square.
var shape_rotation := 0.0 ## In radians.
var stamp_height := 0.0 ## With a shape or as an area: a single stamp gets this high. 0: raise for as long as the button is held.
var patch_edge := 3.0 ## When shaping and tinting, an area fades out inward over this width, in meters.
var steepness_from := 0.0 ## Painting and tint only affect ground with this steepness, in degrees.
var steepness_to := 90.0
var slope := Slope.LEDGE
var rock_from := 45.0 ## From this steepness in degrees on, the ground shows rock, see TerrainAppearance.rock_from_angle.
var slope_transition := 2.0 ## A ledge blends into the slope all around over this width, in meters. On high walls up to twice as far.
var unrest := 0.4 ## How irregular the outline of a ledge gets, 0 to 1.
var grass_type: TerrainGrassType ## Ready-made model, null draws blades. With a model, grass_width is its width, 10 is 100 %.
var grass_blades := Data.GRASS_BLADES ## Blades per tuft.
var grass_tuft := Data.GRASS_TUFT ## Per square meter.
var grass_height := Data.GRASS_HEIGHT ## In meters.
var grass_width := Data.GRASS_WIDTH ## Of a blade at the ground, in centimeters.
var road_flatten := true
var irregular := 0.0 ## 0 to 1: how irregular the edge and width of a road are.
var irregular_shape := 0 ## Each number gives a different edge.
var ends_height := Lines.FREE_SLOT ## Height at which a road starts and ends, INF: on the ground as it is.
var connector := PackedStringArray() ## What the start and end of the next line are attached to, see TerrainLine.
var directions := PackedVector2Array()
var connections: Array[Dictionary] = [{}, {}] ## Where the start and end of the next line attach to another one, see Lines.connection_at().
var partner: Array[Dictionary] = [] ## Lines it crosses, see Lines.partner_of().
var fixed_ends := Vector2i.ZERO ## Not 0: this end of a row does not snap to others.
var hard_edge := false ## The road ends exactly at its edge instead of blending with the ground beside it. Brushes leave it alone.
var surface := -1 ## Instead of "ground" the number of a surface of the appearance, see TerrainData.take_ground(). -1: "ground" counts.
var curb := 0 ## Curb along the road, see TerrainAppearance.curbs(). 0: none. With one, the edge is always hard.
var curb_kind := -1 ## Instead of "curb" its number in the appearance, see TerrainData.take_curb(). 0: none, -1: "curb" counts.
var curb_width := 0.2
var curb_ratio := 0.0 ## How long a tile of its texture is compared to its width, so that the stones fit at junctions. 0: unknown.
var curb_height := 0.0 ## The road lies this much lower than its curb. 0: both are level.
var outline := {} ## The next line is a ring or rectangle with these points and corners, see TerrainLine.outline().
var kinks := PackedVector2Array() ## Corners of a closed row, its parts start anew there.
var already: Variant = null ## When redrawing a line: the ones on the map so far. Otherwise those of the map count.
var type: TerrainObjectType
var spacing := 3.0
var rows := 1
var row_model := PackedFloat32Array() ## When redrawing a row, its old parts. Model and size then stay the same.
var placed_rotation := 0.0 ## Rotation, size and model of the tree currently being placed by hand.
var placed_scale := 1.0
var placed_model := 0
var depth := 1.5 ## Water depth in meters.
var depth_mode := Depth.IS_FIXED
var depth_from := 1.0 ## For FROM_TO: the water alternates between shallow and deep spots.
var depth_to := 5.0
var variation_amount := 0.25 ## For NATURAL: fraction of "depth" up and down.
var current := 1.0 ## A new river flows this fast in the middle, in meters per second.
var shore_walkable := true ## Otherwise the shore gets as steep as the depth requires.
var pond := false ## The lake becomes a pond: steep walls, no sand, dark bed.
var pond_clear := true
var pond_edge := 0.6 ## Its wall stands this high above the water, in meters. Starting inside a pond adopts that pond's edge.
var pond_bed := Bed.MUD
var pond_upright := false ## Its walls are vertical. Starting inside a pond adopts what that one has.
var foliage_types: Array[TerrainFoliageType] = []
var tint_color := Color(0.5, 0.42, 0.2)
var decal_type: TerrainDecalType
var dispersion := 0.0 ## Decals land up to this far from the mouse, in meters.
var push_button: Callable ## Finds the surface for a ray, see terrain_decals.gd.
var nearest_decal := {} ## Image, rotation and size of the next one, so that the preview is right.
var sandy_shore := true
var lift_points := PackedVector2Array() ## When redrawing a line: its points and how far each lies above the ground.
var lift := PackedFloat32Array()
var scatter_types: Array[TerrainObjectType] = []
var only_suitable := true ## Scattering leaves out paths, water and cliffs, grass leaves out paths.
var also_ground := false ## The eraser also removes ground and roads.
## If a line continues onto the neighboring map, this tells what it looks like there: location -> Vector2(height, water level).
var surroundings: Callable

var region := Rect2i() ## Everything this stroke has changed.
var layers_mask := 0
var dab_layers := 0 ## What the last call of dab() alone has changed.
var object_region := Rect2() ## Region of changed objects in meters.

var net_later := false ## Sorts out the current only in finish(). Until then the new river can already be shown.

var _d: TerrainData
var _patch_area := Vector2.ZERO ## Half the side lengths of the area fill_up() is currently working on. Zero: the brush is painting.
var _open_net := [] ## What still has to go to RiverNetwork.arrange() for this.
var _dragged := PackedVector2Array() ## Course of the last river or road.
var _old: TerrainData ## The map before the stroke.
var _old_h: PackedFloat32Array ## Its heights and water. They are read for every point, so they are also here.
var _old_w: PackedFloat32Array
var _free_h := PackedFloat32Array() ## Heights as the brush alone would shape them, without regard for roads with a hard edge.
var _curb_course := {} ## How long the curb of this road is on both sides, see _measure_curb().
var _depths_noise := FastNoiseLite.new()
var _edge_noise := FastNoiseLite.new()
var _mask: PackedFloat32Array
var _mask_shore: PackedFloat32Array
var _shore: Shore ## Where "Smooth shore" pulls the shoreline.
var _thrust_x: PackedFloat32Array ## How far the slope brush has already moved each point, in meters.
var _thrust_z: PackedFloat32Array
var _slope_noise := FastNoiseLite.new()
var _mask_foliage: PackedFloat32Array
var _occupied := {} ## Scatter brush: meter cell -> list of [location, type].
var _target_height := 0.0
var _upright := false ## See pond_upright, as it applies to this stroke.
var _shore_high := SHORE ## The shore of this stroke stands this high above the water level.
var _shape_values: PackedFloat32Array
var _shape_rim := 0
var _randomness := RandomNumberGenerator.new()
const GRIP := 2.0 ## You still hit a tree or bush this far beside its middle, in meters.


func _height(pos: Vector2) -> float:
	return surroundings.call(pos).x if surroundings.is_valid() and not _d.is_on_map(pos) else _d.height_at(pos)


func _mirror(pos: Vector2) -> float:
	return surroundings.call(pos).y if surroundings.is_valid() and not _d.is_on_map(pos) else _d.water_at(pos)


## Distance of a grid point from the brush center in meters, round or square. For an area, converted so that there too
## exactly "radius" results at the edge.
func _remote_distance(dx: float, dz: float) -> float:
	if _patch_area:
		return radius - _inner(dx, dz)
	return maxf(absf(dx), absf(dz)) if angular else sqrt(dx * dx + dz * dz)


## How far inside the area a position lies, in meters from the edge. Negative outside.
func _inner(dx: float, dz: float) -> float:
	if angular:
		var x := absf(dx) - _patch_area.x
		var z := absf(dz) - _patch_area.y
		return -sqrt(x * x + z * z) if x > 0.0 and z > 0.0 else -maxf(x, z)
	var k := Vector2(dx / _patch_area.x, dz / _patch_area.y)
	var broad := k.length()
	return (1.0 - broad) * broad / (k / _patch_area).length() if broad > 0.001 else radius


## Blends a point from the state before the stroke to the target ground. Painting over repeatedly does not add up. "opaque"
## blends more strongly than the mask says, see _cover_slope().
func _set_ground(i: int, target: int, f: float, mask: PackedFloat32Array, opaque := -1.0) -> void:
	if f <= mask[i]:
		return
	mask[i] = f
	var road := clampf(Data.edge_distance(_old.road_edge[i]) + 0.5, 0.0, 1.0) if _old.road_edge and _old.road_edge[i] else 0.0
	if road >= 1.0:
		return # Nothing gets onto a road with a hard edge.
	if opaque >= 0.0:
		f = opaque
	if road > 0.0 and (hard_edge or curb) and target == _old.road_ground[i]: # Together they do not cover more than the farther one of them.
		f = maxf(f - road, 0.0) / (1.0 - road)
	var a := _d.ground_a
	var b := _d.ground_b
	var k := i * 4
	for c in 4:
		a[k + c] = roundi(_old.ground_a[k + c] * (1.0 - f))
		if c < 3:
			b[k + c] = roundi(_old.ground_b[k + c] * (1.0 - f))
	if _old.ground_c:
		var c_ := _d.ground_c
		var d_ := _d.ground_d
		for c in 4:
			c_[k + c] = roundi(_old.ground_c[k + c] * (1.0 - f))
			d_[k + c] = roundi(_old.ground_d[k + c] * (1.0 - f))
		if _old.ground_e:
			var e_ := _d.ground_e
			var f_ := _d.ground_f
			for c in 4:
				e_[k + c] = roundi(_old.ground_e[k + c] * (1.0 - f))
				f_[k + c] = roundi(_old.ground_f[k + c] * (1.0 - f))
			if target >= 20:
				f_[k + target - 20] = mini(255, f_[k + target - 20] + roundi(255.0 * f))
			elif target >= 16:
				e_[k + target - 16] = mini(255, e_[k + target - 16] + roundi(255.0 * f))
		if target >= 16:
			pass # Already done.
		elif target >= 12:
			d_[k + target - 12] = mini(255, d_[k + target - 12] + roundi(255.0 * f))
		elif target >= 8:
			c_[k + target - 8] = mini(255, c_[k + target - 8] + roundi(255.0 * f))
	if target > 0 and target <= 4:
		a[k + target - 1] = mini(255, a[k + target - 1] + roundi(255.0 * f))
	elif target > 4 and target < 8:
		b[k + target - 5] = mini(255, b[k + target - 5] + roundi(255.0 * f))
	if road > 0.0: # At its edge the point keeps the share of the road, only what lies beside it changes.
		_add_ground(k, target, -road * f)
		_add_ground(k, _old.road_ground[i], road * f)
	if f >= 0.5 and target != Data.Ground.MEADOW and target != Data.Ground.FOREST_FLOOR:
		b[k + 3] = 0 # No tall grass grows on paths, sand and rock.


func _add_ground(k: int, target: int, share: float) -> void:
	if target <= 0:
		return
	var field: PackedByteArray = [_d.ground_a, _d.ground_b, _d.ground_c, _d.ground_d, _d.ground_e, _d.ground_f][target / 4 if target >= 8 else 0 if target < 5 else 1]
	var spot := k + (target % 4 if target >= 8 else target - 1 if target < 5 else target - 5)
	field[spot] = clampi(field[spot] + roundi(255.0 * share), 0, 255)


## Distributes points evenly along the path, start included, end if the spacing works out.
static func distribute(path: PackedVector2Array, range_m: float) -> PackedVector2Array:
	if path.size() < 2:
		return path.duplicate()
	var out := PackedVector2Array([path[0]])
	var open := range_m
	for s in range(1, path.size()):
		var a := path[s - 1]
		var length_m := a.distance_to(path[s])
		var way := 0.0
		while length_m - way >= open - 0.001:
			way += open
			out.append(a.lerp(path[s], minf(way / maxf(length_m, 0.0001), 1.0)))
			open = range_m
		open -= length_m - way
	return out


static func _with_end(path: PackedVector2Array, end_point: Vector2) -> PackedVector2Array:
	if path.size() < 2 or path[-1].distance_to(end_point) > 0.05:
		path.append(end_point)
	elif path.size() > 3 and path[0] == end_point:
		path[-1] = end_point # Keeps a ring closed.
	return path


## A closed course or the values along it, starting at a different place. The last entry repeats the first.
static func _rotated(values: Variant, first_item: int) -> Variant:
	if values.is_empty() or first_item <= 0 or first_item >= values.size() - 1:
		return values
	return values.slice(first_item, values.size() - 1) + values.slice(0, first_item + 1)


## With "closed" the last value is the first one again and the average continues across the seam.
static func _average_out(values: PackedFloat32Array, range_m: int, closed := false) -> PackedFloat32Array:
	var out := values.duplicate()
	if closed and values.size() > 2 * range_m + 1:
		var amount := values.size() - 1
		for i in amount:
			var around := 0.0
			for k in range(i - range_m, i + range_m + 1):
				around += values[posmod(k, amount)]
			out[i] = around / (2 * range_m + 1)
		out[-1] = out[0]
		return out
	for i in range(1, values.size() - 1):
		# Narrows toward the end, so that start and end keep their height.
		var w := mini(range_m, mini(i, values.size() - 1 - i))
		var sum_total := 0.0
		for k in range(i - w, i + w + 1):
			sum_total += values[k]
		out[i] = sum_total / (2 * w + 1)
	return out
