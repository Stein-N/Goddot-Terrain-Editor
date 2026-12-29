@tool
extends RefCounted
## Applies brush strokes to a map. Knows neither the editor nor the scene, so it can be tested on its own.
##
## Sequence: begin() -> dab() any number of times or line() or fill_up() once -> finish().

const Data := preload("terrain_data.gd")
const RiverNetwork := preload("terrain_river_network.gd")
const Slopes := preload("terrain_slopes.gd")
const Lines := preload("terrain_lines.gd")
const BrushShape := preload("terrain_brush_shape.gd")
const Shore := preload("terrain_shore.gd")
const LINE_KINDS := { Tool.RIVER: TerrainLine.Kind.RIVER, Tool.ROAD: TerrainLine.Kind.ROAD }

enum Tool { SELECTION, RAISE, LOWER, SMOOTH, FLATTEN, PLATEAU, RAMP, GROUND, ROAD, ROW, GRASS, ERASER, LAKE, RIVER, SCATTER, ZONE, CONNECT, FOLIAGE, SEA, DECAL, TINT, LINE, SLOPE, AREA, SHORE, SLOPE_TEXTURE, JETTY, BRIDGE, WALL, TREE, BUSH, PLANT, OBJECT }
## Instead of the brush, these tools can also work on a whole area at once, see fill_up().
const PATCHES := [Tool.RAISE, Tool.LOWER, Tool.SMOOTH, Tool.FLATTEN, Tool.PLATEAU, Tool.GROUND, Tool.TINT, Tool.GRASS, Tool.FOLIAGE, Tool.SCATTER, Tool.ERASER, Tool.LAKE, Tool.SEA, Tool.ZONE, Tool.AREA]
## These line tools can also drag out a closed shape, see TerrainLine.outline().
const OUTLINES := [Tool.RIVER, Tool.ROAD, Tool.WALL, Tool.JETTY, Tool.BUSH, Tool.PLANT, Tool.OBJECT]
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
## Ready-made ponds for the toolbars: name, description, clear water, height of the wall, bed. Also in web/huelle.html.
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
var foliage_types: Array[TerrainFoliageType] = []
var tint_color := Color(0.5, 0.42, 0.2)
var shape_image: Image ## Custom brush shape for the tint: bright and opaque colors, dark or transparent does not.
var decal_type: TerrainDecalType
var dispersion := 0.0 ## Decals land up to this far from the mouse, in meters.
var push_button: Callable ## Finds the surface for a ray, see terrain_decals.gd.
var nearest_decal := {} ## Image, rotation and size of the next one, so that the preview is right.
var sandy_shore := true
var lift_points := PackedVector2Array() ## When redrawing a line: its points and how far each lies above the ground.
var lift := PackedFloat32Array()
var scatter_types: Array[TerrainObjectType] = []
var only_suitable := true ## The scatter brush leaves out paths, water and cliffs.
var zone: TerrainSpawnZone
var area: TerrainArea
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
var _old_lines: Array[TerrainLine] = []
var _old_h: PackedFloat32Array
var _old_a: PackedByteArray
var _old_b: PackedByteArray
var _old_c: PackedByteArray
var _old_d: PackedByteArray
var _old_e: PackedByteArray
var _old_f: PackedByteArray
var _old_slope: PackedByteArray
var _old_coverage: PackedByteArray
var _old_road: PackedByteArray ## Ground and distance of the roads with a hard edge, see TerrainData.road_edge.
var _old_edge: PackedByteArray
var _free_h := PackedFloat32Array() ## Heights as the brush alone would shape them, without regard for these roads.
var _old_grass_shape: PackedByteArray
var _old_grass_kind := [PackedByteArray(), [] as Array[TerrainGrassType]] ## grass_kind and grass_types.
var _old_w: PackedFloat32Array
var _old_falls: PackedFloat32Array
var _old_target: PackedFloat32Array
var _old_kind: PackedByteArray
var _old_current: Array[PackedByteArray] = []
var _old_foliage: Array[PackedByteArray] = []
var _old_tint: PackedByteArray
var _old_decal: Array[PackedFloat32Array] = []
var _old_decal_types: Array[TerrainDecalType] = []
var _old_foliage_types: Array[TerrainFoliageType] = []
var _depths_noise := FastNoiseLite.new()
var _edge_noise := FastNoiseLite.new()
var _old_zones: PackedByteArray
var _old_zone_types: Array[TerrainSpawnZone] = []
var _old_areas: PackedInt32Array
var _old_area_types: Array[TerrainArea] = []
var _old_objects := {}
var _mask: PackedFloat32Array
var _mask_shore: PackedFloat32Array
var _shore: Shore ## Where "Smooth shore" pulls the shoreline.
var _thrust_x: PackedFloat32Array ## How far the slope brush has already moved each point, in meters.
var _thrust_z: PackedFloat32Array
var _slope_noise := FastNoiseLite.new()
var _mask_foliage: PackedFloat32Array
var _occupied := {} ## Scatter brush: meter cell -> list of [location, type].
var _target_height := 0.0
var _shore_high := SHORE ## The shore of this stroke stands this high above the water level.
var _shape_values: PackedFloat32Array
var _shape_rim := 0
var _randomness := RandomNumberGenerator.new()


static func is_line(w: Tool) -> bool:
	return w in [Tool.RAMP, Tool.ROAD, Tool.ROW, Tool.RIVER]


## Does the brush keep working while the mouse is held down without moving?
static func acts_continuously(w: Tool, shape := Slope.LEDGE) -> bool:
	return w in [Tool.RAISE, Tool.LOWER, Tool.SMOOTH] or (w == Tool.SLOPE and shape in [Slope.BULGE, Slope.STEEPEN])


## Is a single stamp enough with these settings?
func stamps() -> bool:
	return shape != null and stamp_height > 0.0 and active_tool in [Tool.RAISE, Tool.LOWER]


static func tool_of(kind: TerrainLine.Kind) -> Tool:
	return LINE_KINDS.find_key(kind)


func begin(data: TerrainData, pos: Vector2) -> void:
	_d = data
	_patch_area = Vector2.ZERO
	_dragged = PackedVector2Array()
	kinks = PackedVector2Array()
	_open_net = []
	_old_lines = data.lines.duplicate()
	region = Rect2i()
	object_region = Rect2()
	layers_mask = 0
	if active_tool in [Tool.GROUND, Tool.ROAD] and ground >= 8 and not (reverse and active_tool == Tool.GROUND):
		data.ensure_custom_grounds()
		if ground >= 16:
			data.ensure_more_grounds()
	_old_slope = data.slope_kind.duplicate()
	_old_coverage = data.slope_coverage.duplicate()
	_old_road = data.road_ground.duplicate()
	_old_edge = data.road_edge.duplicate()
	_free_h = PackedFloat32Array()
	_old_grass_shape = data.grass_shape.duplicate()
	_old_grass_kind = [data.grass_kind.duplicate(), data.grass_types.duplicate()]
	_old_c = data.ground_c.duplicate()
	_old_d = data.ground_d.duplicate()
	_old_e = data.ground_e.duplicate()
	_old_f = data.ground_f.duplicate()
	_old_h = data.heights.duplicate()
	_old_a = data.ground_a.duplicate()
	_old_b = data.ground_b.duplicate()
	_old_objects = { types = data.types.duplicate(), objects = data.objects.duplicate() }
	_old_falls = data.falls.duplicate()
	_mask = PackedFloat32Array()
	_mask.resize(data.heights.size())
	_target_height = data.height_at(pos)
	_shape_rim = 0
	if shape and active_tool in [Tool.RAISE, Tool.LOWER]:
		var small := BrushShape.for_radius(shape, radius)
		small.convert(Image.FORMAT_RF)
		_shape_rim = small.get_width()
		_shape_values = small.get_data().to_float32_array()
	if active_tool == Tool.PLATEAU:
		# Exactly one step up or down from the clicked ground.
		_target_height = (roundf(_target_height / step_height) + (-1.0 if reverse else 1.0)) * step_height
	elif active_tool == Tool.FLATTEN and not is_nan(fixed_height):
		_target_height = fixed_height
	elif active_tool == Tool.SLOPE:
		_thrust_x = _mask.duplicate()
		_thrust_z = _mask.duplicate()
		if slope == Slope.LEDGE:
			_mask.fill(-INF) # Remembers here how far inside the outline each point lies.
		_slope_noise.seed = 11
	elif active_tool in [Tool.LAKE, Tool.RIVER, Tool.SEA]:
		if active_tool == Tool.RIVER:
			data.ensure_current()
		data.ensure_water()
		_mask_shore = _mask.duplicate()
		# Starting in the water enlarges the lake at the same height.
		var mirror := data.water_at(pos)
		if mirror == Data.NO_WATER and active_tool == Tool.SEA:
			mirror = data.sea_level()
		_shore_high = SHORE
		if _paints_pond():
			var kind := data.water_kind_at(pos)
			_shore_high = Data.pond_edge(kind if Data.is_pond(kind) else Data.pond_kind(pond_clear, pond_edge))
			if pond_bed == Bed.MUD and not reverse:
				data.ensure_tint()
		_target_height = mirror if mirror > Data.NO_WATER else _target_height - _shore_high
	elif active_tool == Tool.SHORE:
		if data.water:
			data.ensure_water()
		_mask_shore = _mask.duplicate()
	_old_w = data.water.duplicate()
	_shore = Shore.new(data, _old_h, _old_w, radius) if active_tool == Tool.SHORE else null
	_old_target = data.water_target.duplicate()
	_old_kind = data.water_kind.duplicate()
	_old_current = [data.current_x.duplicate(), data.current_z.duplicate()]
	_old_foliage_types = data.foliage_types.duplicate()
	if active_tool == Tool.TINT:
		data.ensure_tint()
	_old_tint = data.tint.duplicate()
	_old_decal = data.decal.duplicate()
	_old_decal_types = data.decal_types.duplicate()
	_old_foliage.clear()
	if active_tool in [Tool.FOLIAGE, Tool.ERASER]:
		for field in data.foliage:
			_old_foliage.append(field.duplicate())
		_mask_foliage = PackedFloat32Array()
		_mask_foliage.resize(data.heights.size())
	_depths_noise.seed = 5
	_depths_noise.fractal_octaves = 2
	if active_tool == Tool.ZONE:
		data.ensure_zones()
	_old_zones = data.zones.duplicate()
	_old_zone_types = data.zone_types.duplicate()
	if active_tool == Tool.AREA:
		data.ensure_areas()
	_old_areas = data.areas.duplicate()
	_old_area_types = data.area_types.duplicate()
	if active_tool == Tool.SCATTER:
		_remember_occupied()


## For a stroke across several maps: the height at which "first_index" started applies. dab() or line() comes afterwards.
func follow(first_index: RefCounted, higher := 0.0) -> void:
	_target_height = first_index._target_height + higher
	_shore_high = first_index._shore_high


## Height and water level at a location, as they were before the stroke.
func before_at(pos: Vector2) -> Vector2:
	var h := _d.heights
	var w := _d.water
	_d.heights = _old_h
	_d.water = _old_w
	var out := Vector2(_d.height_at(pos), _d.water_at(pos))
	_d.heights = h
	_d.water = w
	return out


func _height(pos: Vector2) -> float:
	return surroundings.call(pos).x if surroundings.is_valid() and not _d.is_on_map(pos) else _d.height_at(pos)


func _mirror(pos: Vector2) -> float:
	return surroundings.call(pos).y if surroundings.is_valid() and not _d.is_on_map(pos) else _d.water_at(pos)


## Works at once on the rectangle between two corners or, without "angular", the ellipse inside it. Returns the changed
## area. As with the brush, the height is set by the location passed to begin().
func fill_up(a: Vector2, b: Vector2) -> Rect2i:
	var half := ((b - a) * 0.5).abs()
	if minf(half.x, half.y) < Data.CELL:
		return Rect2i()
	_patch_area = half
	radius = minf(half.x, half.y)
	return dab((a + b) * 0.5, 1.0)


## One brush stamp. "dt" is the duration in seconds, returns the changed area.
func dab(pos: Vector2, dt := 0.033) -> Rect2i:
	var edge := 0.0 if active_tool in [Tool.RAISE, Tool.LOWER, Tool.SMOOTH, Tool.FLATTEN, Tool.SHORE] else 0.5
	if active_tool in [Tool.LAKE, Tool.SEA]:
		edge = _embankment()
	elif active_tool == Tool.SLOPE and slope == Slope.LEDGE:
		edge += _fraying() + slope_transition * 2.0
	var half := _patch_area if _patch_area else Vector2.ONE * radius
	var r := _d.region_between(pos - half, pos + half, edge)
	dab_layers = 0
	if not r.has_area():
		return r
	var so_far := layers_mask
	layers_mask = 0
	_release_roads(r)
	# A very small brush fits between the grid points. So that it still has an effect, the nearest point counts for everything
	# that lies in the grid. Objects and decals are still hit exactly.
	var exact := pos
	if radius < Data.CELL * 0.71:
		pos = pos.snapped(Vector2.ONE * Data.CELL)
	match active_tool:
		Tool.RAISE, Tool.LOWER:
			var high := (active_tool == Tool.RAISE) != reverse
			_raise(r, pos, (1.0 if high else -1.0) * (stamp_height if stamps() or _patch_area else LIFT * strength * dt))
		Tool.SMOOTH when _patch_area:
			# About as often as the brush would pass over it. Very large areas less, otherwise it takes seconds.
			for pass_index in clampi(roundi(strength * 24.0), 1, maxi(1500000 / r.get_area(), 4)):
				_smooth(r, pos, 0.6)
		Tool.SMOOTH:
			_smooth(r, pos, clampf(strength * dt * 20.0, 0.0, 1.0))
		Tool.FLATTEN, Tool.PLATEAU:
			_flatten(r, pos)
		Tool.SLOPE:
			_shape_slope(r, pos, dt)
		Tool.GROUND:
			_paint(r, pos, Data.Ground.MEADOW if reverse else ground, strength)
		Tool.GRASS:
			_paint_grass(r, pos, not reverse)
		Tool.ERASER:
			_paint_grass(r, pos, false)
			if also_ground:
				_paint(r, pos, Data.Ground.MEADOW, 1.0)
			_erase_objects(exact)
			_paint_foliage(r, pos, _d.foliage_types, false)
			_erase_decal(exact)
			if also_ground and _d.tint:
				_tones(r, pos, false)
		Tool.LAKE, Tool.SEA:
			_paint_lake(r, pos)
		Tool.SHORE:
			_smooth_shore(r, pos)
		Tool.TINT:
			_tones(r, pos, not reverse)
		Tool.FOLIAGE:
			_paint_foliage(r, pos, foliage_types, not reverse)
		Tool.SCATTER:
			if reverse:
				_erase_objects(exact, scatter_types)
			else:
				_scatter(exact)
		Tool.TREE:
			_set_tree(exact)
		Tool.ZONE:
			_paint_zone(r, pos)
		Tool.AREA:
			_paint_area(r, pos)
	_hold_roads(r)
	dab_layers = layers_mask
	layers_mask |= so_far
	_remember(r)
	return r


## Roads with a hard edge keep their height. The brush itself does not notice this: it always continues on the ground as it
## alone has shaped it. That way the transition beside the road is the same no matter how often it passes over.
func _release_roads(r: Rect2i) -> void:
	if _free_h.is_empty():
		return
	var n := _d.points()
	for z in range(r.position.y, r.end.y):
		for i in range(z * n + r.position.x, z * n + r.end.x):
			if _old_edge[i]:
				_d.heights[i] = _free_h[i]


func _hold_roads(r: Rect2i) -> void:
	if _old_edge.is_empty() or not r.has_area() or (_free_h.is_empty() and not layers_mask & Data.Layer.HEIGHT):
		return
	if _free_h.is_empty():
		_free_h = _old_h.duplicate()
	var h := _d.heights
	var n := _d.points()
	for z in range(r.position.y, r.end.y):
		for i in range(z * n + r.position.x, z * n + r.end.x):
			if _old_edge[i]:
				_free_h[i] = h[i]
				h[i] = lerpf(h[i], _old_h[i], _protected_height(i))


func _protected_height(i: int) -> float:
	return smoothstep(-Data.EDGE_RANGE, -0.25, Data.edge_distance(_old_edge[i]))


## No water on these roads either. Only at the end, because lakes and rivers look at their own water while they are created.
func _keep_roads_dry(r: Rect2i) -> void:
	if _old_edge.is_empty() or not layers_mask & Data.Layer.WATER or _d.water.is_empty():
		return
	var n := _d.points()
	r = r.intersection(_d.everything())
	for z in range(r.position.y, r.end.y):
		for i in range(z * n + r.position.x, z * n + r.end.x):
			if _old_edge[i] < 128:
				continue
			_d.water[i] = _old_w[i] if _old_w else Data.NO_WATER
			if _old_target:
				_d.water_target[i] = _old_target[i]
				_d.water_kind[i] = _old_kind[i]
			if _old_current[0]:
				_d.current_x[i] = _old_current[0][i]
				_d.current_z[i] = _old_current[1][i]
			if _old_tint: # The mud of a pond.
				for c in 4:
					_d.tint[i * 4 + c] = _old_tint[i * 4 + c]


## Finds the point under the mouse on the terrain as it was before the stroke.
## Otherwise the brush chases the ground it is currently raising.
func ray(start: Vector3, direction: Vector3) -> Vector3:
	var now := _d.heights
	_d.heights = _old_h
	var hit := _d.ray(start, direction)
	_d.heights = now
	return hit


## Applies a ramp, road or row along a path.
func line(path: PackedVector2Array) -> Rect2i:
	if path.is_empty():
		return Rect2i()
	path = _closed_up(path)
	if outline and outline.corners:
		kinks = outline.points
	_dragged = _on_map(path)
	for end_point in 2:
		if connections[end_point]:
			partner.append_array(Lines.partner_on(_d.lines, connections[end_point].index, connections[end_point].pos))
			fixed_ends[end_point] = 1
	var r := Rect2i()
	match active_tool:
		Tool.RAMP:
			if path.size() > 1:
				var a := path[0]
				var b := path[-1]
				r = _heights_along(PackedVector2Array([a, b]), PackedFloat32Array([_height(a), _height(b)]), radius, 1.0)
		Tool.ROAD:
			r = _road(path)
		Tool.ROW:
			_set_row(path)
		Tool.RIVER:
			r = _river(path)
	_hold_roads(r)
	_keep_roads_dry(r)
	_remember(r)
	return r


## A river that returns to its start becomes a ring. Rows take care of that themselves, see _connect_row().
func _closed_up(path: PackedVector2Array) -> PackedVector2Array:
	if active_tool == Tool.RIVER and path.size() > 3 and path[0].distance_to(path[-1]) < maxf(0.5, radius * 0.5) and not connections[0] and not connections[1]:
		if _length(path) > radius * 8.0:
			path = path.duplicate()
			path[-1] = path[0]
	return path


## A ring or rectangle keeps the points it was dragged out with instead of the finely divided course.
func _apply_outline(l: TerrainLine) -> void:
	if outline and l.is_closed():
		l.points = outline.points.duplicate()
		l.corners = outline.corners.duplicate()
		l.dragged = PackedVector2Array()


## The piece of a line that lies on this map, up to exactly its border.
func _on_map(path: PackedVector2Array) -> PackedVector2Array:
	var of := 0
	while of < path.size() and not _d.is_on_map(path[of]):
		of += 1
	var until := path.size() - 1
	while until > of and not _d.is_on_map(path[until]):
		until -= 1
	var out := path.slice(of, until + 1)
	var map := Rect2(-Vector2.ONE * _d.size * 0.5, Vector2.ONE * _d.size)
	var corners := PackedVector2Array([map.position, Vector2(map.end.x, map.position.y), map.end, Vector2(map.position.x, map.end.y)])
	for side: Array in [[of - 1, of, 0], [until + 1, until, out.size()]]:
		if side[0] < 0 or side[0] >= path.size() or of >= path.size():
			continue
		for i in 4:
			var at: Variant = Geometry2D.segment_intersects_segment(path[side[1]], path[side[0]], corners[i], corners[(i + 1) % 4])
			if at != null:
				out.insert(0 if side[2] == 0 else out.size(), at)
				break
	return out


## Finishes the stroke. Returns { previous, following }, or {} if nothing changed.
func finish() -> Dictionary:
	if layers_mask == 0:
		return {}
	if _open_net:
		_remember(RiverNetwork.arrange(_d, _open_net[0], _open_net[1], radius, _open_net[2]))
		_open_net = []
	if active_tool in [Tool.LAKE, Tool.SEA]:
		_release_roads(region)
		_shape_bed()
		_hold_roads(region)
		_keep_roads_dry(region)
	elif active_tool == Tool.PLATEAU:
		_release_roads(region)
		_smooth_rim()
		_hold_roads(region)
	elif active_tool == Tool.SHORE:
		var lines := Lines.supplement(_d, _previous(), region)
		if lines != _d.lines:
			_d.lines = lines
			layers_mask |= Data.Layer.LINES
	elif LINE_KINDS.has(active_tool):
		_remember_line()
	if layers_mask & Data.Layer.HEIGHT and _d.slope_kind and not LINE_KINDS.has(active_tool):
		_continue_slope_texture()
	var following := _d.read(region, layers_mask)
	var h := _d.heights
	var a := _d.ground_a
	var b := _d.ground_b
	_d.heights = _old_h
	_d.ground_a = _old_a
	_d.ground_b = _old_b
	var w := _d.water
	var c := _d.ground_c
	var d := _d.ground_d
	_d.water = _old_w
	var target_value := _d.water_target
	var kind := _d.water_kind
	_d.water_target = _old_target
	_d.water_kind = _old_kind
	var flows: Array[PackedByteArray] = [_d.current_x, _d.current_z]
	_d.current_x = _old_current[0]
	_d.current_z = _old_current[1]
	var tint := _d.tint
	_d.tint = _old_tint
	var foliage := _d.foliage
	var foliage_types_now := _d.foliage_types
	if layers_mask & Data.Layer.FOLIAGE:
		_d.foliage = _old_foliage
		_d.foliage_types = _old_foliage_types
	var zone_now := _d.zones
	_d.zones = _old_zones
	var area_now := _d.areas
	_d.areas = _old_areas
	var slope_now := _d.slope_kind
	_d.slope_kind = _old_slope
	var coverage_now := _d.slope_coverage
	_d.slope_coverage = _old_coverage
	var road_now := _d.road_ground
	_d.road_ground = _old_road
	var edge_now := _d.road_edge
	_d.road_edge = _old_edge
	var grass_shape_now := _d.grass_shape
	_d.grass_shape = _old_grass_shape
	var grass_kind_now := [_d.grass_kind, _d.grass_types]
	_d.grass_kind = _old_grass_kind[0]
	_d.grass_types = _old_grass_kind[1]
	_d.ground_c = _old_c
	_d.ground_d = _old_d
	var further_items: Array[PackedByteArray] = [_d.ground_e, _d.ground_f]
	_d.ground_e = _old_e
	_d.ground_f = _old_f
	var previous := _d.read(region, layers_mask)
	_d.heights = h
	_d.ground_a = a
	_d.ground_b = b
	_d.water = w
	_d.water_target = target_value
	_d.water_kind = kind
	_d.current_x = flows[0]
	_d.current_z = flows[1]
	_d.tint = tint
	if previous.has("decal"):
		previous.decal = _old_decal
		previous.decal_types = _old_decal_types
	_d.foliage = foliage
	_d.foliage_types = foliage_types_now
	_d.zones = zone_now
	_d.areas = area_now
	if previous.has("areas"):
		previous.area_types = _old_area_types
	if previous.has("zones"):
		previous.zone_types = _old_zone_types
	_d.slope_kind = slope_now
	_d.slope_coverage = coverage_now
	_d.road_ground = road_now
	_d.road_edge = edge_now
	_d.grass_shape = grass_shape_now
	_d.grass_kind = grass_kind_now[0]
	_d.grass_types = grass_kind_now[1]
	_d.ground_c = c
	_d.ground_d = d
	_d.ground_e = further_items[0]
	_d.ground_f = further_items[1]
	if previous.has("falls"):
		previous.falls = _old_falls
	if previous.has("lines"):
		previous.lines = _old_lines
	if previous.has("objects"):
		previous.types = _old_objects.types
		previous.objects = _old_objects.objects
	_d.modified = true
	return { previous = previous, following = following }


## Records what the stroke changed, so that the line can be edited later.
func _remember_line() -> void:
	if _dragged.size() < 2 or not region.has_area():
		return
	var create_new := Lines.remember(LINE_KINDS[active_tool], self, _dragged, _previous(), _d, region)
	create_new.connector = connector.duplicate()
	create_new.directions = directions.duplicate()
	_apply_outline(create_new)
	if create_new.height_positions.is_empty() and create_new.ground_positions.is_empty() and create_new.water_positions.is_empty():
		return
	var lines: Array[TerrainLine] = _d.lines.duplicate()
	_knot(lines, create_new)
	lines.append(create_new)
	_d.lines = lines
	layers_mask |= Data.Layer.LINES


## Enters the junctions where the new line attaches.
func _knot(lines: Array[TerrainLine], create_new: TerrainLine) -> void:
	for end_point in 2:
		if connections[end_point] and create_new.points.size() > 1 and create_new.points[-end_point].distance_to(connections[end_point].pos) < 0.02:
			var number_id := Lines.tie(lines, connections[end_point].index, connections[end_point].pos)
			var node_ref := create_new.node_ref.duplicate()
			node_ref.resize(create_new.points.size())
			if number_id and not node_ref.has(number_id):
				node_ref[-end_point] = number_id
				create_new.node_ref = node_ref


## The map as it was before the stroke, with everything that lines change.
func _previous() -> TerrainData:
	var old := TerrainData.new()
	old.size = _d.size
	old.heights = _old_h
	old.ground_a = _old_a
	old.ground_b = _old_b
	old.ground_c = _old_c
	old.ground_d = _old_d
	old.ground_e = _old_e
	old.ground_f = _old_f
	old.water = _old_w
	old.water_target = _old_target
	old.water_kind = _old_kind
	old.current_x = _old_current[0]
	old.current_z = _old_current[1]
	old.falls = _old_falls
	old.slope_kind = _old_slope
	old.slope_coverage = _old_coverage
	old.road_ground = _old_road
	old.road_edge = _old_edge
	old.grass_shape = _old_grass_shape
	old.grass_kind = _old_grass_kind[0]
	old.grass_types = _old_grass_kind[1]
	old.tint = _old_tint
	return old


func _remember(r: Rect2i) -> void:
	if r.has_area():
		region = region.merge(r) if region.has_area() else r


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


## How strongly the brush acts at a position: 0 at the edge, 1 toward the center. An area acts equally everywhere, only its
## edge fades out.
func _share(dx: float, dz: float) -> float:
	return clampf(_inner(dx, dz) / maxf(patch_edge, Data.CELL), 0.0, 1.0) if _patch_area else 1.0 - _remote_distance(dx, dz) / radius


#region Heights

func _raise(r: Rect2i, pos: Vector2, lift: float) -> void:
	layers_mask |= Data.Layer.HEIGHT
	var h := _d.heights
	var n := _d.points()
	var half := _d.size * 0.5
	var c := cos(shape_rotation)
	var s := sin(shape_rotation)
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var dx := x * Data.CELL - half - pos.x
			var f: float
			if _shape_rim:
				f = BrushShape.read(_shape_values, _shape_rim, (dx * c - dz * s) / radius, (dx * s + dz * c) / radius)
			else:
				f = _share(dx, dz)
				f = f * f * (3.0 - 2.0 * f) if f > 0.0 else 0.0
			if f <= 0.0:
				continue
			var i := z * n + x
			var create_new := h[i] + lift * f
			if limited: # What is already beyond the limit stays as it is.
				create_new = maxf(h[i], minf(create_new, _target_height)) if lift > 0.0 else minf(h[i], maxf(create_new, _target_height))
			h[i] = create_new


func _smooth(r: Rect2i, pos: Vector2, force: float) -> void:
	layers_mask |= Data.Layer.HEIGHT
	var n := _d.points()
	var half := _d.size * 0.5
	# For large brushes, average more distant neighbors, otherwise it takes forever.
	var range_m := maxi(1, int(radius / Data.CELL / 6.0)) if _patch_area == Vector2.ZERO else 2
	force = minf(force, 0.8) # Without its own value at all, spikes build up from point to point.
	var source := _d.heights.duplicate()
	var h := _d.heights
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		var top := maxi(z - range_m, 0) * n
		var bottom := mini(z + range_m, n - 1) * n
		for x in range(r.position.x, r.end.x):
			var f := _share(x * Data.CELL - half - pos.x, dz)
			if f > 0.0:
				var i := z * n + x
				var average := (source[z * n + maxi(x - range_m, 0)] + source[z * n + mini(x + range_m, n - 1)] + source[top + x] + source[bottom + x]) * 0.25
				if range_m > 1:
					# Waves exactly as long as "range_m" are only seen by the direct neighbor.
					var near := (source[z * n + maxi(x - 1, 0)] + source[z * n + mini(x + 1, n - 1)] + source[maxi(z - 1, 0) * n + x] + source[mini(z + 1, n - 1) * n + x]) * 0.25
					average = (average + near) * 0.5
				h[i] = lerpf(h[i], average, force * minf(f * 2.0, 1.0))


func _flatten(r: Rect2i, pos: Vector2) -> void:
	layers_mask |= Data.Layer.HEIGHT
	var h := _d.heights
	var n := _d.points()
	var half := _d.size * 0.5
	var plateau := active_tool == Tool.PLATEAU
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var dx := x * Data.CELL - half - pos.x
			var f: float
			if plateau:
				f = clampf((radius - _remote_distance(dx, dz)) / Data.CELL + 0.5, 0.0, 1.0)
			elif _patch_area:
				f = smoothstep(0.0, 1.0, _share(dx, dz)) * strength
			else:
				f = clampf(_share(dx, dz) * 3.0, 0.0, 1.0) * strength
			var i := z * n + x
			if f <= _mask[i]:
				continue
			_mask[i] = f
			var old := _old_h[i]
			# A plateau only raises or only lowers, higher terrain stays standing.
			if plateau and (old < _target_height if reverse else old > _target_height):
				continue
			h[i] = lerpf(old, _target_height, f)


## While painting, the plateau jumps up within one cell, which gives stairs and spikes diagonally to the grid.
## After release it gets a calm outline and an even, still steep embankment.
func _smooth_rim() -> void:
	var n := _d.points()
	# The outline is averaged over this distance, in cells. Small and square plateaus should keep their shape.
	var soft := minf(RIM_SOFT * (0.4 if angular else 1.0), radius * 0.35) / Data.CELL
	var suffices := ceili(soft * 2.2)
	var weights := PackedFloat32Array()
	for k in range(-suffices, suffices + 1):
		weights.append(exp(-k * k / (2.0 * soft * soft)))
	# All points around the outline.
	var band := {}
	var broad := suffices + ceili(RIM_WIDE / Data.CELL)
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var i := z * n + x
			var f := _mask[i]
			if not ((f > 0.0 and f < 1.0) or (x < n - 1 and _mask[i + 1] != f) or (z < n - 1 and _mask[i + n] != f)):
				continue
			for dz in range(maxi(z - broad, 0), mini(z + broad, n - 1) + 1):
				for dx in range(maxi(x - broad, 0), mini(x + broad, n - 1) + 1):
					band[dz * n + dx] = 0.0
	# Blur, first lengthwise, then across.
	var lengthwise := {}
	for i: int in band:
		var x := i % n
		for k in range(-suffices, suffices + 1):
			var z := i / n + k
			if z < 0 or z >= n or lengthwise.has(z * n + x):
				continue
			var sum_total := 0.0
			var weight := 0.0
			for j in range(maxi(-suffices, -x), mini(suffices, n - 1 - x) + 1):
				sum_total += _mask[z * n + x + j] * weights[j + suffices]
				weight += weights[j + suffices]
			lengthwise[z * n + x] = sum_total / weight
	for i: int in band:
		var sum_total := 0.0
		var weight := 0.0
		for k in range(maxi(-suffices, -(i / n)), mini(suffices, n - 1 - i / n) + 1):
			sum_total += lengthwise[i + k * n] * weights[k + suffices]
			weight += weights[k + suffices]
		band[i] = sum_total / weight
	# The blurred image gives the distance to the outline, and that gives the embankment. At the top the plateau stays as large as painted.
	var total := Rect2i()
	for i: int in band:
		var old := _old_h[i]
		if old < _target_height if reverse else old > _target_height:
			continue
		var g: float = band[i]
		var incline := Vector2(band.get(i + 1, g) - band.get(i - 1, g), band.get(i + n, g) - band.get(i - n, g)).length() / (2.0 * Data.CELL)
		var inner := (g - 0.5) / maxf(incline, 0.0001)
		var wide := clampf(absf(_target_height - old) * 0.5, Data.CELL, RIM_WIDE) # Low steps stay steep.
		var f := clampf((inner - 0.25) / wide + 1.0, 0.0, 1.0)
		_d.heights[i] = lerpf(old, _target_height, f)
		var pos := Vector2i(i % n, i / n)
		total = total.expand(pos).expand(pos + Vector2i.ONE) if total.has_area() else Rect2i(pos, Vector2i.ONE)
	_remember(total)


func _shape_slope(r: Rect2i, pos: Vector2, dt: float) -> void:
	match slope:
		Slope.LEDGE:
			_draw_protrusion(r, pos)
		Slope.BULGE:
			_bulge_out(r, pos, LIFT * 0.5 * strength * dt * (-1.0 if reverse else 1.0))
		Slope.STEEPEN when not reverse:
			_make_steeper(r, pos, minf(strength * dt * 8.0, 1.0))
		Slope.FISSURE when not reverse:
			_fissure(r, pos)
		_:
			_smooth(r, pos, clampf(strength * dt * 20.0, 0.0, 1.0))


## Level area in the outline of the brush that blends softly into the slope all around. The slope above it stays standing,
## inverted the one below.
func _draw_protrusion(r: Rect2i, pos: Vector2) -> void:
	layers_mask |= Data.Layer.HEIGHT
	var n := _d.points()
	var half := _d.size * 0.5
	var frays := _fraying() * 1.6
	var wide := maxf(slope_transition, Data.CELL)
	_slope_noise.frequency = clampf(0.35 / radius, 0.03, 0.2)
	for z in range(r.position.y, r.end.y):
		var pz := z * Data.CELL - half
		for x in range(r.position.x, r.end.x):
			var px := x * Data.CELL - half
			var inner := radius - _remote_distance(px - pos.x, pz - pos.y) - _slope_noise.get_noise_2d(px, pz) * frays
			var i := z * n + x
			if inner <= _mask[i] or inner <= -wide * 2.0:
				continue
			_mask[i] = inner
			var old := _old_h[i]
			# Soft maximum of slope and area: where the two meet, a cove forms instead of a crease.
			# The steeper the wall, the higher it has to reach to end up equally wide.
			var steep := Vector2(_old_h[z * n + mini(x + 1, n - 1)] - _old_h[z * n + maxi(x - 1, 0)], _old_h[mini(z + 1, n - 1) * n + x] - _old_h[maxi(z - 1, 0) * n + x]).length() / (2.0 * Data.CELL)
			var throat := minf(steep * SLOPE_THROAT, 1.5)
			var round_shape := pow(maxf(throat - absf(old - _target_height), 0.0), 2.0) / (4.0 * throat) if throat > 0.0 else 0.0
			var target := minf(old, _target_height) - round_shape if reverse else maxf(old, _target_height) + round_shape
			# The deeper it goes down, the more room the rounding needs, otherwise it creases on steep walls after all.
			var broad := minf(wide + absf(old - _target_height) * 0.5, wide * 2.0)
			_d.heights[i] = lerpf(old, target, smoothstep(-broad, 0.0, inner))


## The outline of a ledge deviates at most this far from the circle.
func _fraying() -> float:
	return radius * 0.45 * unrest


## Height before the stroke at a position between the grid points.
func _old_height(x: float, z: float) -> float:
	var n := _d.points()
	x = clampf(x, 0.0, n - 1.001)
	z = clampf(z, 0.0, n - 1.001)
	var i := int(z) * n + int(x)
	var fx := x - int(x)
	return lerpf(lerpf(_old_h[i], _old_h[i + 1], fx), lerpf(_old_h[i + n], _old_h[i + n + 1], fx), z - int(z))


## Where it goes downhill overall under the brush, as a direction with length 1. Zero on level ground.
func _downslope(pos: Vector2) -> Vector2:
	const PARTS := 4
	var center := (pos + Vector2.ONE * _d.size * 0.5) / Data.CELL
	var broad := maxf(radius, 1.0) / Data.CELL / PARTS
	var sum_total := Vector2.ZERO
	var weight := 0.0
	for z in range(-PARTS, PARTS + 1):
		for x in range(-PARTS, PARTS + 1):
			sum_total += Vector2(x, z) * _old_height(center.x + x * broad, center.y + z * broad)
			weight += x * x
	var incline := sum_total / (weight * broad * Data.CELL)
	return -incline.normalized() if incline.length() > SLOPE_FROM else Vector2.ZERO


## Moves the slope horizontally. Unlike raising, foot and top edge stay as high as they are.
## Always computed from the state before the stroke, otherwise the slope blurs with every stamp.
func _bulge_out(r: Rect2i, pos: Vector2, broad: float) -> void:
	var down := _downslope(pos)
	if down == Vector2.ZERO:
		return
	layers_mask |= Data.Layer.HEIGHT
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var f := 1.0 - _remote_distance(x * Data.CELL - half - pos.x, dz) / radius
			if f <= 0.0:
				continue
			f = f * f * (3.0 - 2.0 * f)
			var i := z * n + x
			_mask[i] = maxf(_mask[i], f)
			var thrust := (Vector2(_thrust_x[i], _thrust_z[i]) + down * broad * f).limit_length(radius * SLOPE_THRUST * _mask[i])
			_thrust_x[i] = thrust.x
			_thrust_z[i] = thrust.y
			_d.heights[i] = _old_height(x - thrust.x / Data.CELL, z - thrust.y / Data.CELL)


## Pulls everything above the height of the first click up and everything below it down, but never beyond top edge and foot.
## If it went by the center of the brush, every unsteady hand movement would cause a fold.
func _make_steeper(r: Rect2i, pos: Vector2, force: float) -> void:
	layers_mask |= Data.Layer.HEIGHT
	var n := _d.points()
	var half := _d.size * 0.5
	var h := _d.heights
	var foot := INF
	var rim := -INF
	var shares := {}
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var f := 1.0 - _remote_distance(x * Data.CELL - half - pos.x, dz) / radius
			if f > 0.0:
				var i := z * n + x
				shares[i] = f * f * (3.0 - 2.0 * f)
				foot = minf(foot, _old_h[i])
				rim = maxf(rim, _old_h[i])
	var source := h.duplicate()
	for i: int in shares:
		# If the wall is only one cell wide, its foot gets teeth. That is why it stops before that.
		var x := i % n
		var z := i / n
		var incline := Vector2(source[z * n + mini(x + 1, n - 1)] - source[z * n + maxi(x - 1, 0)], source[mini(z + 1, n - 1) * n + x] - source[maxi(z - 1, 0) * n + x]).length() / (2.0 * Data.CELL)
		shares[i] *= 1.0 - smoothstep(SLOPE_STEEP * 0.6, SLOPE_STEEP, incline)
		var create_new: float = h[i] + (h[i] - _target_height) * force * shares[i]
		h[i] = clampf(create_new, minf(foot, h[i]), maxf(rim, h[i]))


## Gullies and ribs in the slope. Level ground stays smooth, because here too things are only moved horizontally.
func _fissure(r: Rect2i, pos: Vector2) -> void:
	var down := _downslope(pos)
	if down == Vector2.ZERO:
		return
	layers_mask |= Data.Layer.HEIGHT
	_slope_noise.frequency = 0.09
	var n := _d.points()
	var half := _d.size * 0.5
	var deep := minf(SLOPE_CRACKS, radius * SLOPE_THRUST) * 1.8 # The noise rarely reaches more than 0.55.
	for z in range(r.position.y, r.end.y):
		var pz := z * Data.CELL - half
		for x in range(r.position.x, r.end.x):
			var px := x * Data.CELL - half
			var f := clampf((1.0 - _remote_distance(px - pos.x, pz - pos.y) / radius) * 2.0, 0.0, 1.0) * strength
			var i := z * n + x
			if f <= _mask[i]:
				continue
			_mask[i] = f
			var thrust := down * _slope_noise.get_noise_2d(px, pz) * deep * f / Data.CELL
			_d.heights[i] = _old_height(x - thrust.x, z - thrust.y)


## Pulls the terrain to the heights "target_value" along the path. "edge" is the width of the embankment.
func _heights_along(path: PackedVector2Array, target_value: PackedFloat32Array, half_width: float, edge: float, edges := PackedFloat32Array()) -> Rect2i:
	layers_mask |= Data.Layer.HEIGHT
	var n := _d.points()
	var half := _d.size * 0.5
	var nearest := PackedFloat32Array()
	nearest.resize(n * n)
	nearest.fill(INF)
	var h := _d.heights
	var total := Rect2i()
	# The road this one attaches to keeps its height. Toward its edge there is a soft transition.
	var protection := {}
	for p in partner:
		var piece := _piece_around(p.path, p.pos, half_width * 2.0 + p.radius + 6.0)
		var about := _d.region_around(p.pos, half_width * 2.0 + p.radius + 6.0)
		for z in range(about.position.y, about.end.y):
			for x in range(about.position.x, about.end.x):
				var dist := _distance_to(piece, Vector2(x * Data.CELL - half, z * Data.CELL - half))
				if dist < p.radius:
					protection[z * n + x] = minf(protection.get(z * n + x, 1.0), smoothstep(p.radius * 0.3, p.radius, dist))
	for s in range(1, path.size()):
		var a := path[s - 1]
		var dist := path[s] - a
		var length2 := maxf(dist.length_squared(), 0.000001)
		var r := _d.region_between(a, path[s], half_width + edge)
		if not r.has_area():
			continue
		total = total.merge(r) if total.has_area() else r
		for z in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var p := Vector2(x * Data.CELL - half, z * Data.CELL - half) - a
				var t := clampf(p.dot(dist) / length2, 0.0, 1.0)
				var e := (p - dist * t).length()
				var i := z * n + x
				if e >= nearest[i] or e >= half_width + edge:
					continue
				nearest[i] = e
				var wide := lerpf(edges[s - 1], edges[s], t) if edges else edge
				var f := 1.0 - smoothstep(half_width, half_width + wide, e)
				if protection:
					f *= protection.get(i, 1.0)
				h[i] = lerpf(_old_h[i], lerpf(target_value[s - 1], target_value[s], t), f)
	return total

#endregion

#region Ground

func _filters_steepness() -> bool:
	return active_tool in [Tool.GROUND, Tool.TINT] and (steepness_from > 0.0 or steepness_to < 90.0)


## 1 where the steepness of the ground lies within the set range, soft at its limits.
func _fits_steepness(x: int, z: int) -> float:
	var n := _d.points()
	var left := maxi(x - 1, 0)
	var right := mini(x + 1, n - 1)
	var top := maxi(z - 1, 0)
	var bottom := mini(z + 1, n - 1)
	var gradient := Vector2((_old_h[z * n + right] - _old_h[z * n + left]) / (right - left), (_old_h[bottom * n + x] - _old_h[top * n + x]) / (bottom - top)) / Data.CELL
	var degree_value := rad_to_deg(atan(gradient.length()))
	var f := 1.0
	if steepness_from > 0.0:
		f = smoothstep(steepness_from - STEEPNESS_SOFT, steepness_from + STEEPNESS_SOFT, degree_value)
	if steepness_to < 90.0:
		f *= 1.0 - smoothstep(steepness_to - STEEPNESS_SOFT, steepness_to + STEEPNESS_SOFT, degree_value)
	return f


func _paint(r: Rect2i, pos: Vector2, target: int, force: float) -> void:
	layers_mask |= Data.Layer.GROUND
	var filters := _filters_steepness()
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var f := clampf(radius - _remote_distance(x * Data.CELL - half - pos.x, dz) + 0.5, 0.0, 1.0) * force
			if filters and f > 0.0:
				f *= _fits_steepness(x, z)
			var i := z * n + x
			if f > _mask[i]:
				_set_ground(i, target, f, _mask, _cover_slope(i, x, z, target, f))


## Lets painted ground cover the rock on a slope. Painted rock, Shift and the eraser expose it again.
## Returns how strongly the ground has to be blended for this: what was under the rock before must not show through.
func _cover_slope(i: int, x: int, z: int, target: int, f: float) -> float:
	var old := _old_coverage[i] / 255.0 if _old_coverage else 0.0
	if reverse or active_tool == Tool.ERASER or target == Data.Ground.ROCK:
		if old > 0.0:
			_d.slope_coverage[i] = roundi(old * (1.0 - f) * 255.0)
		return f
	if not _is_slope(x, z):
		return f
	var create_new := 1.0 - (1.0 - old) * (1.0 - f)
	_d.ensure_coverage()
	_d.slope_coverage[i] = roundi(create_new * 255.0)
	return f / create_new


func _is_slope(x: int, z: int) -> bool:
	var n := _d.points()
	var i := z * n + x
	var h := _old_h[i]
	var crosswise := maxf(absf(_old_h[i - 1] - h) if x > 0 else 0.0, absf(_old_h[i + 1] - h) if x < n - 1 else 0.0)
	var lengthwise := maxf(absf(_old_h[i - n] - h) if z > 0 else 0.0, absf(_old_h[i + n] - h) if z < n - 1 else 0.0)
	return rad_to_deg(atan(sqrt(crosswise * crosswise + lengthwise * lengthwise) / Data.CELL)) > rock_from - SLOPE_OVERPAINTED


## Blends a point from the state before the stroke to the target ground. Painting over repeatedly does not add up. "opaque"
## blends more strongly than the mask says, see _cover_slope().
func _set_ground(i: int, target: int, f: float, mask: PackedFloat32Array, opaque := -1.0) -> void:
	if f <= mask[i]:
		return
	mask[i] = f
	var road := clampf(Data.edge_distance(_old_edge[i]) + 0.5, 0.0, 1.0) if _old_edge and _old_edge[i] else 0.0
	if road >= 1.0:
		return # Nothing gets onto a road with a hard edge.
	if opaque >= 0.0:
		f = opaque
	var a := _d.ground_a
	var b := _d.ground_b
	var k := i * 4
	for c in 4:
		a[k + c] = roundi(_old_a[k + c] * (1.0 - f))
		if c < 3:
			b[k + c] = roundi(_old_b[k + c] * (1.0 - f))
	if _old_c:
		var c_ := _d.ground_c
		var d_ := _d.ground_d
		for c in 4:
			c_[k + c] = roundi(_old_c[k + c] * (1.0 - f))
			d_[k + c] = roundi(_old_d[k + c] * (1.0 - f))
		if _old_e:
			var e_ := _d.ground_e
			var f_ := _d.ground_f
			for c in 4:
				e_[k + c] = roundi(_old_e[k + c] * (1.0 - f))
				f_[k + c] = roundi(_old_f[k + c] * (1.0 - f))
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
		_add_ground(k, _old_road[i], road * f)
	if f >= 0.5 and target != Data.Ground.MEADOW and target != Data.Ground.FOREST_FLOOR:
		b[k + 3] = 0 # No tall grass grows on paths, sand and rock.


func _add_ground(k: int, target: int, share: float) -> void:
	if target <= 0:
		return
	var field: PackedByteArray = [_d.ground_a, _d.ground_b, _d.ground_c, _d.ground_d, _d.ground_e, _d.ground_f][target / 4 if target >= 8 else 0 if target < 5 else 1]
	var spot := k + (target % 4 if target >= 8 else target - 1 if target < 5 else target - 5)
	field[spot] = clampi(field[spot] + roundi(255.0 * share), 0, 255)


## Does a road with a hard edge and the same ground already lie here? Then this one runs on into it without an edge.
func _continues(i: int) -> bool:
	return _old_edge and _old_edge[i] >= 128 and _old_road[i] == ground


## Records how far inside a road with a hard edge a point lies. Where two of them meet, they become one.
func _set_edge(i: int, inside: float) -> void:
	var create_new := Data.edge_byte(inside)
	if create_new == 0 or (_old_edge and _old_edge[i] >= 128 and _old_road[i] != ground):
		return
	if create_new > _d.road_edge[i]:
		_d.road_ground[i] = ground
		_d.road_edge[i] = create_new


## If a slope grows through a stroke, the new part gets its texture. Otherwise the default would suddenly appear there.
func _continue_slope_texture() -> void:
	var n := _d.points()
	var r := region.grow(Slopes.JUMP).intersection(_d.everything())
	var steep := Slopes.steep_items(_d.heights, n, r, rock_from)
	var was_steep := Slopes.steep_items(_old_h, n, r, rock_from)
	var wide := r.size.x
	var open := PackedInt32Array() # Positions in the section from which it continues.
	var k := steep.find(1)
	while k >= 0:
		if _d.slope_kind[(r.position.y + k / wide) * n + r.position.x + k % wide]:
			open.append(k)
		k = steep.find(1, k + 1)
	var create_new := PackedInt32Array()
	var spot := 0
	# First over everything that has just become steep, then another fringe all around as in terrain_slopes.gd.
	for ring in Slopes.FRINGE + 1:
		if ring == 1:
			open = create_new.duplicate()
			spot = 0
		var end_point := open.size()
		while spot < (open.size() if ring == 0 else end_point):
			var i := open[spot]
			spot += 1
			var x := i % wide
			var z := i / wide
			var kind := _d.slope_kind[(r.position.y + z) * n + r.position.x + x]
			for nz in range(maxi(z - 1, 0), mini(z + 1, r.size.y - 1) + 1):
				for nx in range(maxi(x - 1, 0), mini(x + 1, wide - 1) + 1):
					var j := nz * wide + nx
					var target := (r.position.y + nz) * n + r.position.x + nx
					if _d.slope_kind[target] or was_steep[j] or (ring == 0) != (steep[j] == 1):
						continue
					_d.slope_kind[target] = kind
					open.append(j)
					create_new.append(j)
	if create_new:
		_remember(r)
		layers_mask |= Data.Layer.GROUND


func _paint_grass(r: Rect2i, pos: Vector2, on: bool) -> void:
	layers_mask |= Data.Layer.GRASS
	var shape := Data.as_grass_bytes(Vector4(grass_tuft, grass_height, grass_width, grass_blades))
	if on and (_d.grass_shape or shape != Data.as_grass_bytes(Data.DEFAULT_GRASS)):
		_d.ensure_grass_shape()
	else:
		shape.clear()
	var kind := -1
	if on and (grass_type or _d.grass_kind):
		_d.ensure_grass_kind()
		kind = _d.grass_index(grass_type)
		if kind < 0:
			return
	var b := _d.ground_b
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			if _remote_distance(x * Data.CELL - half - pos.x, dz) <= radius:
				if on and _old_edge and Data.edge_distance(_old_edge[z * n + x]) > 0.0:
					continue
				b[(z * n + x) * 4 + 3] = 255 if on else 0
				if kind >= 0:
					_d.grass_kind[z * n + x] = kind
				if shape:
					for c in 4:
						_d.grass_shape[(z * n + x) * 4 + c] = shape[c]


## Brings a road to the height of its connectors at its ends, and at junctions to that of the road already
## there. After a few meters it lies on the ground again.
func _raise_ends(path: PackedVector2Array, target_value: PackedFloat32Array, higher: PackedFloat32Array) -> PackedFloat32Array:
	const MAX_COUNT := 4.0 # More than that would not be a doorstep but a balcony.
	const BROAD := 4.0
	var closed := TerrainLine.closes(path)
	var targets: Array[Array] = []
	for end_point in 2:
		if is_finite(ends_height[end_point]):
			targets.append([0 if end_point == 0 else path.size() - 1, ends_height[end_point], 0.0])
	for p in partner:
		var spot := 0
		for i in path.size():
			if path[i].distance_squared_to(p.pos) < path[spot].distance_squared_to(p.pos):
				spot = i
		targets.append([spot, _height(p.pos), p.radius])
	for target in targets:
		var spot: int = target[0]
		var dist: float = target[1] - target_value[spot] - (higher[spot] if higher else 0.0)
		if (absf(dist) > MAX_COUNT and target[2] == 0.0) or absf(dist) < 0.005:
			continue
		if higher.is_empty():
			higher.resize(path.size())
		var outflow := maxf(BROAD, absf(dist) * 5.0)
		for direction: int in [-1, 1]:
			var way := 0.0
			var k := spot if direction > 0 else spot - 1
			while (k >= 0 and k < path.size()) or closed:
				if closed: # Continues across the seam, but not all the way round.
					if absi(k - spot) >= path.size() / 2:
						break
					way += path[posmod(k, path.size() - 1)].distance_to(path[posmod(k - direction, path.size() - 1)]) if k != spot else 0.0
					higher[posmod(k, path.size() - 1)] += dist * (1.0 - smoothstep(target[2], target[2] + outflow, way))
					k += direction
					continue
				if k != spot:
					way += path[k].distance_to(path[k - direction])
				higher[k] += dist * (1.0 - smoothstep(target[2], target[2] + outflow, way))
				k += direction
		if closed:
			higher[-1] = higher[0]
	return higher


func _road(path: PackedVector2Array) -> Rect2i:
	var r := Rect2i()
	if path.size() == 1:
		path = PackedVector2Array([path[0], path[0] + Vector2(0.01, 0)])
	var more := Lines.swing(radius, irregular)
	if more > 0.0:
		_edge_noise.seed = 11 + irregular_shape
		_edge_noise.frequency = 0.11
		_edge_noise.fractal_octaves = 2
		_edge_noise.fractal_lacunarity = 3.0 # Wide arcs with small jags on top. Stronger ones would come loose as separate patches.
		_edge_noise.fractal_gain = 0.3
	if road_flatten:
		# Smooth heights along the middle: this naturally turns a terrain step into a ramp.
		path = _with_end(distribute(path, 0.5), path[-1])
		var target_value := PackedFloat32Array()
		for p in path:
			target_value.append(_height(p))
		for pass_index in 3:
			target_value = _average_out(target_value, 5, TerrainLine.closes(path))
		# Only after smoothing, otherwise a moved point would pull its neighbors along.
		var higher := _raise_ends(path, target_value, TerrainLine.lift_along(path, lift_points, lift))
		var edges := PackedFloat32Array()
		var widest := EMBANKMENT
		for i in higher.size():
			target_value[i] += higher[i]
			# High embankments and deep cuttings blend out wider.
			edges.append(clampf(EMBANKMENT + (absf(higher[i]) - 0.5) * 1.3, EMBANKMENT, SHORE_SLOPE))
			widest = maxf(widest, edges[-1])
		r = _heights_along(path, target_value, radius + 0.25 + more, widest, edges)
	layers_mask |= Data.Layer.GROUND
	var beside := 0.5
	if hard_edge:
		_d.ensure_road_edges()
		beside = Data.EDGE_RANGE
	for p in partner:
		p.broad = (radius + more + p.radius) * 2.0 + 4.0
		p.piece = _piece_around(p.path, p.pos, p.broad + 2.0)
		var custom_items := _arms(_piece_around(path, p.pos, 6.0), p.pos)
		var other := _arms(p.piece, p.pos)
		p.blocker = Vector2.ZERO
		if custom_items.size() == 1 and other.size() == 2 and other[0].dot(other[1]) < -0.5:
			p.blocker = custom_items[0]
			p.crosswise = (other[1] - other[0]).orthogonal()
			p.crosswise *= signf(p.crosswise.dot(custom_items[0]))
	for p in partner:
		var corner := _round_corners(path, p)
		r = r.merge(corner) if r.has_area() and corner.has_area() else r
	var n := _d.points()
	var half := _d.size * 0.5
	for s in range(1, path.size()):
		var part := _d.region_between(path[s - 1], path[s], radius + beside + more)
		if not part.has_area():
			continue
		r = r.merge(part) if r.has_area() else part
		for z in range(part.position.y, part.end.y):
			for x in range(part.position.x, part.end.x):
				var p := Vector2(x * Data.CELL - half, z * Data.CELL - half)
				var e := p.distance_to(Geometry2D.get_closest_point_to_segment(p, path[s - 1], path[s]))
				if e >= radius + beside + more:
					continue
				if more > 0.0 and e > radius - 0.5 - more:
					e -= more * _edge_offset(p, path, s)
				var f := clampf(radius - e + 0.5, 0.0, 1.0)
				if partner and (f > _mask[z * n + x] or hard_edge):
					var free_slot := _next_to_partner(p)
					f = minf(f, free_slot)
					if hard_edge and free_slot < 1.0 and not _continues(z * n + x):
						e = maxf(e, radius + 0.5 - free_slot)
				if hard_edge:
					_set_edge(z * n + x, radius - e)
				_set_ground(z * n + x, ground, f, _mask)
	return r


## Fills the acute angles where this road meets another one with an arc.
func _round_corners(path: PackedVector2Array, p: Dictionary) -> Rect2i:
	var slim := minf(radius, p.radius)
	var broad: float = maxf(radius, p.radius) * 2.0 + 3.0
	var custom_entry := _piece_around(path, p.pos, broad + 2.0)
	var another := _piece_around(p.path, p.pos, broad + 2.0)
	var arc := clampf(slim * 2.5, 1.5, 6.0)
	var angle: Array[PackedVector2Array] = []
	for u in _arms(custom_entry, p.pos):
		for v in _arms(another, p.pos):
			if absf(u.cross(v)) > 0.15: # Otherwise both continue in the same direction.
				angle.append(PackedVector2Array([u, v]))
	var r := _d.region_around(p.pos, broad)
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var pos := Vector2(x * Data.CELL - half, z * Data.CELL - half)
			var dist: Vector2 = pos - p.pos
			var here := 0.0
			for w in angle: # Only between two arms, not around the outside.
				var big := w[0].cross(w[1])
				if dist.cross(w[1]) / big > 0.0 and w[0].cross(dist) / big > 0.0:
					here = maxf(here, arc * minf(absf(big) * 1.3, 1.0))
			here *= 1.0 - smoothstep(broad * 0.6, broad, dist.length())
			if here < 0.05:
				continue
			var a := _distance_to(custom_entry, pos) - radius
			var b: float = _distance_to(another, pos) - p.radius
			var h := maxf(here - absf(a - b), 0.0) / here
			if h <= 0.0:
				continue
			var outside := minf(a, b) - h * h * here * 0.25
			var free_slot := _next_to_partner(pos)
			if hard_edge:
				_set_edge(z * n + x, minf(-outside, free_slot - 0.5) if free_slot < 1.0 and not _continues(z * n + x) else -outside)
			_set_ground(z * n + x, ground, minf(clampf(0.5 - outside, 0.0, 1.0), free_slot), _mask)
	return r


## The piece of a course around a location on it. The location itself is a point in it.
static func _piece_around(path: PackedVector2Array, pos: Vector2, broad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(1, path.size()):
		var dist := Geometry2D.get_closest_point_to_segment(pos, path[i - 1], path[i]).distance_to(pos)
		if dist < broad:
			if out.is_empty() or out[-1] != path[i - 1]:
				out.append(path[i - 1])
			if dist < 0.02 and not out.has(pos) and path[i] != pos:
				out.append(pos)
			out.append(path[i])
	return out


static func _distance_to(path: PackedVector2Array, pos: Vector2) -> float:
	var out := INF
	for i in range(1, path.size()):
		out = minf(out, Geometry2D.get_closest_point_to_segment(pos, path[i - 1], path[i]).distance_squared_to(pos))
	return sqrt(out)


## Where a course continues from this location: one direction at its end, two in the middle.
static func _arms(path: PackedVector2Array, pos: Vector2) -> PackedVector2Array:
	var spot := 0
	for i in path.size():
		if path[i].distance_squared_to(pos) < path[spot].distance_squared_to(pos):
			spot = i
	var out := PackedVector2Array()
	for step_size: int in [-1, 1]:
		var k := spot
		while k + step_size >= 0 and k + step_size < path.size() and path[k].distance_to(pos) < 2.0:
			k += step_size
		if path[k].distance_to(pos) > 0.6:
			out.append((path[k] - pos).normalized())
	return out


## 0 on a road this one attaches to, 1 beside it. That way the other keeps its surface. This road's own extends under the
## other's edge, so that no grass shows through in between.
func _next_to_partner(pos: Vector2) -> float:
	var f := 1.0
	for p in partner:
		if pos.distance_to(p.pos) < p.broad:
			f = minf(f, clampf(_distance_to(p.piece, pos) - p.radius + 1.0, 0.0, 1.0))
			# If it only joins, it does not stick out on the other side.
			if p.blocker and (pos - p.pos).dot(p.blocker) < 0.0 and (pos - p.pos).dot(p.crosswise) < 0.0:
				f = 0.0
	return f


## How far the edge of an irregular road shifts outward (1) or inward (-1) here. It depends on the location on the map: moving
## a point changes the edge only there. Left and right differ, otherwise only the width would vary.
func _edge_offset(p: Vector2, path: PackedVector2Array, s: int) -> float:
	const SIDE := Vector2(311.0, 173.0)
	var crosswise := (path[s] - path[s - 1]).normalized().cross(p - path[s]) / radius
	var left := _edge_noise.get_noise_2dv(p)
	var right := _edge_noise.get_noise_2dv(p + SIDE)
	var out := clampf(lerpf(left, right, smoothstep(-0.7, 0.7, crosswise)) * 2.2, -1.0, 1.0)
	for end_point in connector.size(): # In front of a door it has its full width.
		if connector[end_point]:
			out *= smoothstep(radius, radius + 4.0, p.distance_to(path[-end_point]))
	for other in partner: # Likewise at junctions.
		out *= smoothstep(other.radius, other.radius + 4.0, p.distance_to(other.pos))
	return out

#endregion

#region Water

func _paints_pond() -> bool:
	return pond and active_tool == Tool.LAKE


func _kind() -> int:
	if _paints_pond():
		return Data.pond_kind(pond_clear, _shore_high)
	match active_tool:
		Tool.RIVER: return Data.WaterKind.RIVER
		Tool.SEA: return Data.WaterKind.SEA
	return Data.WaterKind.LAKE


func _embankment() -> float:
	return BEACH if active_tool == Tool.SEA else EMBANKMENT


## The desired depth at a location, fixed or varying depending on the setting.
func target_depth(pos: Vector2) -> float:
	var t := depth
	match depth_mode:
		Depth.FROM_TO:
			# Wide hollows and shallows, about every 25 m.
			_depths_noise.frequency = 0.022
			var n := clampf(_depths_noise.get_noise_2dv(pos) * 1.7 + 0.5, 0.0, 1.0)
			t = lerpf(minf(depth_from, depth_to), maxf(depth_from, depth_to), n * n * (3.0 - 2.0 * n))
		Depth.NATURAL:
			# Smaller bumps, about every 8 m.
			_depths_noise.frequency = 0.07
			t = depth * (1.0 + variation_amount * clampf(_depths_noise.get_noise_2dv(pos) * 1.8, -1.0, 1.0))
	return clampf(t, MIN_DEPTH, MAX_DEPTH[Data.WaterKind.LAKE if _paints_pond() else _kind()])


## How deep it can be at most "way" meters from the shore, measured from shore height.
static func shore_depth(way: float, kind: int, walkable: bool) -> float:
	if kind == Data.WaterKind.SEA:
		# Shallow beach, after that the bed drops more steeply.
		if way < BEACH:
			return way * 0.3
		return BEACH * 0.3 + (way - BEACH) * (SHORE_INCLINE if walkable else STEEP_BANK)
	return way * (SHORE_INCLINE if walkable else STEEP_BANK)


## A body of water has to be this wide for its middle to reach this depth.
static func required_width(deep: float, kind: int, walkable: bool, shore_high := SHORE) -> float:
	var dist := deep + shore_high
	var steep := SHORE_INCLINE if walkable else STEEP_BANK
	if kind == Data.WaterKind.SEA:
		return 2.0 * (BEACH + maxf(dist - BEACH * 0.3, 0.0) / steep) + 1.5
	if kind == Data.WaterKind.RIVER:
		return 2.0 * dist / (0.9 * steep)
	return 2.0 * dist / steep + 1.5


func _paint_lake(r: Rect2i, pos: Vector2) -> void:
	layers_mask |= Data.Layer.HEIGHT | Data.Layer.WATER | Data.Layer.GROUND | Data.Layer.GRASS
	var n := _d.points()
	var half := _d.size * 0.5
	var edge := _embankment()
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var e := _remote_distance(x * Data.CELL - half - pos.x, dz)
			var i := z * n + x
			if reverse:
				if e <= radius:
					_fill_in_water(i)
				continue
			# The mask remembers how close the stroke has already come to this point.
			var proximity := radius + edge - e
			if proximity > _mask[i]:
				_mask[i] = proximity
				if e < radius:
					_d.water_target[i] = depth # Preview, _shape_bed() sets the exact value.
				_shape_shore(i, e, _target_height, false)


## Rounds corners, tips and notches on the shore. Where water is added, bed and sand form; where it recedes, a flat shore.
func _smooth_shore(r: Rect2i, pos: Vector2) -> void:
	if _old_w.is_empty():
		return
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2(x * Data.CELL - half, z * Data.CELL - half)
			var i := z * n + x
			var f := clampf((1.0 - p.distance_to(pos) / radius) * 2.0, 0.0, 1.0) * strength
			if f <= _mask[i]:
				continue
			_mask[i] = f
			var target := _shore.target(i)
			if target.is_empty():
				continue
			f *= _away_from_falls(p)
			var thrust: float = (target.create_new - target.old) * f
			if absf(thrust) > 0.05:
				_shift_shore(i, target.old, target.old + thrust, target.mirror, target.source)


## At a waterfall everything fits together exactly, so the shore stays as it is there.
func _away_from_falls(p: Vector2) -> float:
	var out := 1.0
	for k in range(0, _old_falls.size(), 4):
		var a := Vector2(_old_falls[k], _old_falls[k + 1])
		var b := Vector2(_old_falls[k + 2], _old_falls[k + 3])
		if p.distance_squared_to((a + b) * 0.5) < 900.0:
			out = minf(out, smoothstep(1.5, 3.5, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))))
	return out


## The point was "previous" meters inside the water (negative: on land) and should now be "way" meters inside it.
func _shift_shore(i: int, previous: float, way: float, mirror: float, source: int) -> void:
	layers_mask |= Data.Layer.HEIGHT | Data.Layer.WATER | Data.Layer.GROUND | Data.Layer.GRASS
	var was_wet := _old_w[i] > Data.NO_WATER
	if was_wet:
		mirror = _old_w[i]
		source = i
	var kind := _old_kind[source]
	var target_value := _old_target[source]
	var create_new := mirror + _shore_profile(way, kind, target_value)
	if (way > 0.0) == (previous > 0.0):
		# Whatever deviates from the usual embankment, such as a cliff or a steep shore, stays standing away from the shoreline.
		var rest := _old_h[i] - mirror - _shore_profile(previous, kind, target_value)
		create_new += rest * smoothstep(0.0, 1.0, absf(previous)) * smoothstep(0.0, 1.0, absf(way))
	_d.heights[i] = lerpf(_old_h[i], create_new, smoothstep(0.05, 0.2, absf(way - previous)))
	# The water extends under the embankment until the ground is as high as the shore.
	var bank := Data.pond_edge(kind) / STEEP_BANK if Data.is_pond(kind) else SHORE / SHORE_INCLINE
	if way > -bank:
		if not was_wet:
			_d.water[i] = mirror
			_d.water_target[i] = target_value
			_d.water_kind[i] = kind
			if _d.current_x:
				_d.current_x[i] = _old_current[0][source]
				_d.current_z[i] = _old_current[1][source]
		_d.ground_b[i * 4 + 3] = 0
	elif was_wet:
		_d.water[i] = Data.NO_WATER
		_calm(i)
	if way > previous:
		var n := _d.points()
		var bed := _d.ground_at(Vector2(source % n, source / n) * Data.CELL - Vector2.ONE * _d.size * 0.5)
		if bed != Data.Ground.MEADOW:
			_set_ground(i, bed, clampf(way + bank + 0.9, 0.0, 1.0), _mask_shore)


## Height above the water level, "way" meters from the shore in the water, or negative on land.
static func _shore_profile(way: float, kind: int, target_value: float) -> float:
	if Data.is_pond(kind):
		return minf(-way * STEEP_BANK, Data.pond_edge(kind)) if way <= 0.0 else -minf(way * STEEP_BANK, target_value)
	if way <= 0.0:
		return minf(-way * SHORE_INCLINE, SHORE)
	return -minf(way * (0.3 if kind == Data.WaterKind.SEA else SHORE_INCLINE), target_value)


func _calm(i: int) -> void:
	if _d.current_x:
		_d.set_current(i, Vector2.ZERO)


## Removes water and raises the bed back to shore height.
func _fill_in_water(i: int) -> void:
	var mirror := _old_w[i]
	if mirror == Data.NO_WATER:
		return
	_d.water[i] = Data.NO_WATER
	_calm(i)
	var was_pond := Data.is_pond(_old_kind[i])
	_d.heights[i] = maxf(_old_h[i], mirror + (Data.pond_edge(_old_kind[i]) if was_pond else SHORE))
	_set_ground(i, Data.Ground.MEADOW, 1.0, _mask_shore)
	if was_pond:
		_tint_bed(i, 0.0)


## Shapes basin, shore and embankment at a point with distance "e" from the middle of the body of water.
## For lakes and seas this is the preview, _shape_bed() lays down the final bed.
func _shape_shore(i: int, e: float, mirror: float, joins: bool, extra_depth := 0.0) -> void:
	var old := _old_h[i]
	var was_water := _old_w[i] > old
	var kind := _kind()
	var edge := _embankment()
	if e < radius:
		var dist: float
		var bed := _d.water_target[i] + _shore_high
		if kind == Data.WaterKind.RIVER:
			# If the width is not enough, the shore gets steeper, unless it should stay walkable.
			var steep := SHORE_INCLINE
			if not shore_walkable:
				steep = clampf(bed / (radius * 0.75), SHORE_INCLINE, 4.0)
			bed = minf(bed, radius * 0.9 * steep) + extra_depth
			dist = minf((radius - e) * steep, bed)
		else:
			dist = minf(shore_depth(radius - e, kind, shore_walkable and not _paints_pond()), bed)
		var target_value := mirror + _shore_high - dist
		_d.heights[i] = minf(target_value, old) if was_water else target_value
		# A river that flows into a lake takes on its higher water level.
		_d.water[i] = maxf(mirror, _old_w[i]) if joins and was_water else mirror
		if not (joins and was_water):
			_d.water_kind[i] = kind
			if kind != Data.WaterKind.RIVER:
				_calm(i)
		_d.ground_b[i * 4 + 3] = 0
	elif was_water:
		return
	else:
		_d.heights[i] = lerpf(old, mirror + _shore_high, 1.0 - smoothstep(radius, radius + edge, e))
	if sandy_shore and not _paints_pond():
		var beach := edge * 0.75 if kind == Data.WaterKind.SEA else 0.4
		_set_ground(i, _shore_ground(i) if kind == Data.WaterKind.RIVER else Data.Ground.SAND, clampf(radius - e + beach + 0.5, 0.0, 1.0), _mask_shore)


## Lays down the final bed after a stroke: the farther away the shore, the deeper it may get.
## Older places glide softly into the new shape, a bed shaped by hand keeps its hills.
func _shape_bed() -> void:
	var zone_ := _zone_at_shore()
	var create_new := _shore_distance(_d.water, zone_)
	var old := _shore_distance(_old_w, zone_)
	var n := _d.points()
	var half := Vector2.ONE * _d.size * 0.5
	var edge := _embankment()
	const OFFSET := 0.75 # From the last dry point to the shoreline.
	var modified := region
	var walkable := shore_walkable and not _paints_pond()
	var water := _d.water
	var kinds := _d.water_kind
	var heights := _d.heights
	var wide := zone_.size.x
	var may := PackedByteArray() # Where this stroke has something to do with the shore. Other bodies of water stay as they are.
	may.resize(wide * zone_.size.y)
	for z in range(zone_.position.y, zone_.end.y):
		var of := z * n + zone_.position.x
		if water.slice(of, of + wide).count(Data.NO_WATER) == wide:
			continue
		var k := (z - zone_.position.y) * wide - 1
		for x in range(zone_.position.x, zone_.end.x):
			k += 1
			var i := z * n + x
			var mirror := water[i]
			var kind := kinds[i]
			if mirror == Data.NO_WATER or kind == Data.WaterKind.RIVER:
				continue
			var proximity := _mask[i] - edge
			if proximity > 0.0 or absf(create_new[k] - old[k]) >= 0.01 or _old_w[i] != mirror:
				may[k] = 1
			if proximity > 0.0 and not reverse:
				_d.water_target[i] = target_depth(Vector2(x, z) * Data.CELL - half)
			if proximity > 0.0 and not reverse:
				# Near the shore the smooth brush edge counts, farther out the distance to the nearest land.
				heights[i] = mirror + _shore_high - minf(shore_depth(maxf(create_new[k] - OFFSET, proximity), kind, walkable), _d.water_target[i] + _shore_high)
				_lay_pond_bed(i)
				continue
			if _old_w[i] == Data.NO_WATER or absf(create_new[k] - old[k]) < 0.01:
				continue
			var foreign_pond := Data.is_pond(kind)
			var high := Data.pond_edge(kind) if foreign_pond else SHORE
			var bed := _d.water_target[i] + high
			var shape_new := mirror + high - minf(shore_depth(maxf(create_new[k] - OFFSET, 0.0), kind, shore_walkable and not foreign_pond), bed)
			var shape_old := mirror + high - minf(shore_depth(maxf(old[k] - OFFSET, 0.0), kind, shore_walkable and not foreign_pond), bed)
			if absf(shape_new - shape_old) > 0.001:
				# Small deviations come from the grid and disappear, large ones were shaped by someone.
				var rest := _old_h[i] - shape_old
				if absf(rest) < 0.8:
					rest *= 1.0 - smoothstep(0.0, 2.0, absf(create_new[k] - old[k]))
				heights[i] = shape_new + rest
				modified = modified.expand(Vector2i(x, z)).expand(Vector2i(x + 1, z + 1))
	region = modified
	if walkable:
		_limit_steepness(zone_, may)


## Lines a pond with forest floor under water and tints it almost black for mud. The walls show the rock of the slope by
## themselves. If a pond becomes a lake, the tint disappears.
func _lay_pond_bed(i: int) -> void:
	if not _paints_pond():
		if _old_w[i] > Data.NO_WATER and Data.is_pond(_old_kind[i]):
			_tint_bed(i, 0.0)
		return
	var deep := (_d.water[i] - _d.heights[i]) / _d.water_target[i]
	_set_ground(i, Data.Ground.FOREST_FLOOR, smoothstep(0.0, 0.5, deep), _mask_shore)
	_tint_bed(i, smoothstep(0.6, 0.95, deep) * MUD_COVERS if pond_bed == Bed.MUD else 0.0)


func _tint_bed(i: int, covers: float) -> void:
	if _d.tint.is_empty():
		return
	layers_mask |= Data.Layer.COLOR
	for c in 4:
		_d.tint[i * 4 + c] = roundi((MUD[c] if c < 3 else 1.0) * covers * 255.0)


## The area in which a new shore can change something: far enough that everything around is dry, at most INFLUENCE.
func _zone_at_shore() -> Rect2i:
	const PIECE := 8
	var whole := region.grow(INFLUENCE).intersection(_d.everything())
	var r := region.grow(1).intersection(whole)
	while true:
		var before := r
		if _is_wet(Rect2i(r.position.x, r.position.y, r.size.x, 1)): r = r.grow_side(SIDE_TOP, PIECE)
		if _is_wet(Rect2i(r.position.x, r.end.y - 1, r.size.x, 1)): r = r.grow_side(SIDE_BOTTOM, PIECE)
		if _is_wet(Rect2i(r.position.x, r.position.y, 1, r.size.y).intersection(whole)): r = r.grow_side(SIDE_LEFT, PIECE)
		if _is_wet(Rect2i(r.end.x - 1, r.position.y, 1, r.size.y).intersection(whole)): r = r.grow_side(SIDE_RIGHT, PIECE)
		r = r.intersection(whole)
		if r == before:
			break
	return r


## Is there water anywhere here, or was there any before the stroke?
func _is_wet(r: Rect2i) -> bool:
	var n := _d.points()
	for field: PackedFloat32Array in [_d.water, _old_w]:
		for z in range(r.position.y, r.end.y):
			var i := z * n + r.position.x
			if r.size.x == 1:
				if field[i] != Data.NO_WATER:
					return true
			elif field.slice(i, i + r.size.x).count(Data.NO_WATER) != r.size.x:
				return true
	return false


## Fills up the bed where this stroke makes it drop more steeply than walkable: where "may" says so and where a new shore has
## moved closer. What was already steep before was intended that way.
func _limit_steepness(r: Rect2i, may: PackedByteArray) -> void:
	var n := _d.points()
	var b := r.size.x
	var water := _d.water
	var heights := _d.heights
	var kinds := _d.water_kind
	var depths := _walkable_depth(water, heights, r)
	var before := PackedFloat32Array() # Only when it is needed, usually everything is already flat enough.
	var modified := region
	for z in r.size.y:
		var i := (z + r.position.y) * n + r.position.x
		if water.slice(i, i + b).count(Data.NO_WATER) == b:
			continue
		var k := z * b
		for x in b:
			var w := water[i + x]
			if w == Data.NO_WATER:
				continue
			var height := w + SHORE - depths[k + x]
			if height <= heights[i + x] + 0.001 or kinds[i + x] == Data.WaterKind.RIVER:
				continue
			if not may[k + x]:
				if before.is_empty():
					before = _walkable_depth(_old_w, _old_h, r)
				if depths[k + x] > before[k + x] - 0.001:
					continue
			heights[i + x] = height
			var p := Vector2i(x, z) + r.position
			modified = modified.expand(p).expand(p + Vector2i.ONE)
	region = modified


## How deep each point can lie at most below shore height so that you can get out everywhere. Two passes over the
## grid are enough for this.
func _walkable_depth(water: PackedFloat32Array, heights: PackedFloat32Array, r: Rect2i) -> PackedFloat32Array:
	var n := _d.points()
	var b := r.size.x
	const STRAIGHT := SHORE_INCLINE * 0.5
	const SLANTED := SHORE_INCLINE * 0.7071
	var depths := PackedFloat32Array()
	depths.resize(b * r.size.y)
	var dry := PackedByteArray() # Per row.
	dry.resize(r.size.y)
	var k := 0
	for z in r.size.y:
		var i := (z + r.position.y) * n + r.position.x
		if water.slice(i, i + b).count(Data.NO_WATER) == b:
			dry[z] = 1 # It stays at 0 there.
			k += b
			continue
		for x in b:
			var w := water[i + x]
			var t := 0.0
			if w > Data.NO_WATER:
				t = w + SHORE - heights[i + x]
				if x > 0: t = minf(t, depths[k - 1] + STRAIGHT)
				if z > 0:
					t = minf(t, depths[k - b] + STRAIGHT)
					if x > 0: t = minf(t, depths[k - b - 1] + SLANTED)
					if x < b - 1: t = minf(t, depths[k - b + 1] + SLANTED)
			depths[k] = t
			k += 1
	for z in range(r.size.y - 1, -1, -1):
		if dry[z]:
			k -= b
			continue
		var i := (z + r.position.y) * n + r.position.x
		for x in range(b - 1, -1, -1):
			k -= 1
			if water[i + x] == Data.NO_WATER:
				continue
			var t := depths[k]
			if x < b - 1: t = minf(t, depths[k + 1] + STRAIGHT)
			if z < r.size.y - 1:
				t = minf(t, depths[k + b] + STRAIGHT)
				if x < b - 1: t = minf(t, depths[k + b + 1] + SLANTED)
				if x > 0: t = minf(t, depths[k + b - 1] + SLANTED)
			depths[k] = t
	return depths


## Distance of each point to the nearest dry one in meters. The map border does not count as a shore.
func _shore_distance(water: PackedFloat32Array, r: Rect2i) -> PackedFloat32Array:
	var n := _d.points()
	var b := r.size.x
	var out := PackedFloat32Array()
	out.resize(b * r.size.y)
	const STRAIGHT := 0.5
	const SLANTED := 0.7071
	var k := 0
	var dry := PackedByteArray() # Per row.
	dry.resize(r.size.y)
	for z in r.size.y:
		var i := (z + r.position.y) * n + r.position.x
		if water.slice(i, i + b).count(Data.NO_WATER) == b:
			dry[z] = 1 # It stays at 0 there.
			k += b
			continue
		for x in b:
			if water[i + x] == Data.NO_WATER:
				out[k] = 0.0
			else:
				var w := 1000.0
				if x > 0: w = out[k - 1] + STRAIGHT
				if z > 0:
					w = minf(w, out[k - b] + STRAIGHT)
					if x > 0: w = minf(w, out[k - b - 1] + SLANTED)
					if x < b - 1: w = minf(w, out[k - b + 1] + SLANTED)
				out[k] = w
			k += 1
	for z in range(r.size.y - 1, -1, -1):
		if dry[z]:
			k -= b
			continue
		for x in range(b - 1, -1, -1):
			k -= 1
			var w := out[k]
			if w == 0.0:
				continue
			if x < b - 1: w = minf(w, out[k + 1] + STRAIGHT)
			if z < r.size.y - 1:
				w = minf(w, out[k + b] + STRAIGHT)
				if x < b - 1: w = minf(w, out[k + b + 1] + SLANTED)
				if x > 0: w = minf(w, out[k + b - 1] + SLANTED)
			out[k] = w
	return out


func _river(path: PackedVector2Array) -> Rect2i:
	var closed := TerrainLine.closes(path)
	if path.size() < 2 or (path[0].distance_to(path[-1]) < 0.5 and not closed):
		return Rect2i()
	layers_mask |= Data.Layer.HEIGHT | Data.Layer.WATER | Data.Layer.GROUND | Data.Layer.GRASS
	path = _with_end(distribute(path, 0.5), path[-1])
	var mirror := _levels_along(path)
	var higher := _lift_at_river(path)
	if closed:
		# Start at the highest place, from there the water flows down on both sides.
		mirror[-1] = mirror[0]
		var first_item := Array(mirror).find(Array(mirror).max())
		path = _rotated(path, first_item)
		mirror = _rotated(mirror, first_item)
		higher = _rotated(higher, first_item)
	elif mirror[0] < mirror[-1]: # Always compute downstream, no matter which direction it was drawn in.
		path.reverse()
		mirror.reverse()
		higher.reverse()
	var course := _lay_ring(mirror, higher) if closed else _lay_course(mirror, higher)
	var smooth_surface: PackedFloat32Array = course.mirror
	var stretches: PackedFloat32Array = course.stretches
	var falls: PackedInt32Array = course.falls
	var above := PackedInt32Array() ## For each fall, the path point at its edge and the one at its foot.
	var below := PackedInt32Array()
	var with := PackedInt32Array() ## Falls that drop along the path and those against it, each ordered downstream.
	var against := PackedInt32Array()
	for k in falls.size():
		var down: bool = course.sense[falls[k]] > 0.0
		above.append(falls[k] if down else falls[k] + 1)
		below.append(falls[k] + 1 if down else falls[k])
		if down:
			with.append(k)
		else:
			against.insert(0, k)

	var positions := PackedVector2Array()
	var directions := PackedVector2Array()
	for k in falls.size():
		var f := falls[k]
		positions.append((path[f] + path[f + 1]) * 0.5)
		var river := (path[mini(f + 3, path.size() - 1)] - path[maxi(f - 2, 0)]).normalized()
		directions.append(_fall_direction(positions[-1], river if below[k] > above[k] else -river, stretches[k]))
	# Below high falls the water washes the bed out deeper; on narrow rivers the banks leave no room for that.
	# It does not get wider there.
	var scour := PackedFloat32Array()
	var slanted := PackedFloat32Array() ## 1: the fall is perpendicular to the river. The smaller, the more oblique.
	for k in falls.size():
		var high := smooth_surface[above[k]] - smooth_surface[below[k]]
		var afterwards := k + below[k] - above[k]
		var narrow := afterwards >= 0 and afterwards < falls.size() and absi(falls[afterwards] - falls[k]) < (radius + 3.0) * 4.0
		scour.append(0.0 if narrow else clampf(high * 0.16, 0.2, 1.0))
		slanted.append(maxf(directions[k].dot((path[below[k]] - path[above[k]]).normalized()), 0.6))
	var nearest := _along(path, radius + SHORE_SLOPE + 1.0, _shore_extents(path, smooth_surface) if falls.is_empty() else PackedFloat32Array())
	var tempo := _current_along(path, smooth_surface, course.sense)
	var n := _d.points()
	var half := _d.size * 0.5
	for i: int in nearest.points:
		var spot: float = nearest.stretch[i] - 1 + nearest.share[i]
		# Next to a fall, the cliff decides whether a point lies above or below.
		var p := Vector2((i % n) * Data.CELL - half, (i / n) * Data.CELL - half)
		var e := nearest.spacing[i] as float
		var zone_ := radius + (3.0 if e < radius else SHORE_SLOPE + 1.0)
		var lower := 0.0
		var behind := -1 # The fall just upstream and the one just downstream.
		var ahead := -1
		for group: PackedInt32Array in [with, against]:
			for k in group:
				var way := (p - positions[k]).dot(directions[k])
				if scour[k] > 0.0 and way > 0.0:
					lower = maxf(lower, scour[k] * (1.0 - smoothstep(radius * 0.3, radius, p.distance_to(positions[k] + directions[k] * (radius * 0.7 + 0.5)))))
					# An oblique fall lands partly beside the course. It needs water exactly there, otherwise it falls onto the meadow.
					e = minf(e, (p - positions[k] - directions[k] * minf(way, FALL_LANDING)).length() * slanted[k])
				# In curves some falls are close but belong to a different stretch of the course.
				if p.distance_squared_to(positions[k]) < zone_ * zone_ and absf(nearest.stretch[i] - falls[k]) < zone_ * 3.0:
					var over_there := below[k] if way > 0.0 else above[k]
					spot = maxf(spot, over_there) if over_there > falls[k] else minf(spot, over_there)
					if way > 0.0:
						behind = k
					else:
						ahead = k
						break # Falls farther down no longer concern this point.
		if e >= radius + SHORE_SLOPE:
			continue
		var s := mini(int(spot), smooth_surface.size() - 2)
		var here := lerpf(smooth_surface[s], smooth_surface[s + 1], spot - s)
		# There is no average between above and below, otherwise a spike stays standing far beside the fall.
		var at_fall := falls.find(s)
		if at_fall >= 0:
			here = smooth_surface[below[at_fall] if (p - positions[at_fall]).dot(directions[at_fall]) > 0.0 else above[at_fall]]
		if e >= radius:
			var target := here + SHORE
			if behind >= 0:
				# Beside the fall the cliff may stay standing, a bit farther on the bank of the pool applies.
				var top := smooth_surface[above[behind]]
				var way := (p - positions[behind]).dot(directions[behind])
				target = clampf(_old_h[i], target, maxf(lerpf(top + SHORE, target, smoothstep(0.0, clampf((top - here) * 0.6, 1.5, 5.0), way)), target))
			if ahead >= 0 and _old_h[i] < target:
				# Do not pile anything up in front of the cliff.
				target = lerpf(_old_h[i], target, smoothstep(0.0, 2.0, -(p - positions[ahead]).dot(directions[ahead])))
			_shape_river_bank(i, e, target)
			continue
		_d.water_target[i] = target_depth(p) if _old_w[i] <= _old_h[i] else _old_target[i]
		# Fastest in the middle, almost still at the bank.
		var f: int = nearest.stretch[i]
		var v: Vector2 = tempo[f - 1].lerp(tempo[f], nearest.share[i])
		var crosswise := minf(nearest.spacing[i] / radius, 1.0)
		# Beyond its ends it leaves the river it flows into with that river's own current.
		var beyond: bool = not closed and (f == 1 and nearest.share[i] <= 0.0 or f == path.size() - 1 and nearest.share[i] >= 1.0)
		var over_there := _d.current_toward(i) if beyond and _old_w[i] > _old_h[i] else Vector2.ZERO
		if over_there == Vector2.ZERO or absf(over_there.normalized().dot(v.normalized())) > 0.85: # Otherwise this very river is being drawn over again.
			_d.set_current(i, v * (1.0 - 0.8 * crosswise * crosswise))
		_shape_shore(i, e, here, true, lower)
	_forget_falls(path, falls, stretches)
	for k in positions.size():
		_remember_fall(positions[k], directions[k], (path[below[k]] - path[above[k]]).normalized())
	# If it is connected to other rivers, the whole network has to be consistent.
	var walked := PackedInt32Array()
	for i: int in nearest.points:
		if nearest.spacing[i] < Data.CELL:
			walked.append(i)
	var ends := PackedVector2Array([path[0], path[-1]])
	var rings := Lines.rings(already if already != null else _d.lines)
	if closed:
		ends.clear()
		rings.append({ path = path, radius = radius })
	if net_later:
		_open_net = [walked, ends, rings]
		return nearest.region
	var ordered := RiverNetwork.arrange(_d, walked, ends, radius, rings)
	return (nearest.region as Rect2i).merge(ordered) if ordered.has_area() else nearest.region


## How far from the middle the river changes anything at most, per segment. On flat ground that is much less than on a slope,
## and only there does _along() have to search. Uses the highest and lowest point of the surroundings, so never too tight.
func _shore_extents(path: PackedVector2Array, mirror: PackedFloat32Array) -> PackedFloat32Array:
	const PIECE := 8
	var n := _d.points()
	var out := PackedFloat32Array([0.0])
	for of in range(0, path.size() - 1, PIECE):
		var until := mini(of + PIECE, path.size() - 1)
		var r := Rect2i()
		var deep := INF
		var high := -INF
		for k in range(of, until + 1):
			var about := _d.region_around(path[k], radius + SHORE_SLOPE)
			if about.has_area():
				r = r.merge(about) if r.has_area() else about
			deep = minf(deep, mirror[k] + SHORE)
			high = maxf(high, mirror[k] + SHORE)
		var difference := 0.0
		for z in range(r.position.y, r.end.y):
			for i in range(z * n + r.position.x, z * n + r.end.x):
				var h := _old_h[i]
				if h - deep > difference: difference = h - deep
				if high - h > difference: difference = high - h
		for k in range(of, until):
			out.append(radius + _shore_width(difference) + 0.01)
	return out


static func _shore_width(difference: float) -> float:
	return clampf(EMBANKMENT + (difference - 1.5) * 0.8, EMBANKMENT, SHORE_SLOPE)


## Brings the terrain beside a river to the height "target". The greater the difference, the wider it blends out, so that
## neither a dam nor a ditch with vertical walls forms on mountain slopes.
func _shape_river_bank(i: int, e: float, target: float) -> void:
	var old := _old_h[i]
	if _old_w[i] > old:
		return
	var wide := _shore_width(absf(old - target))
	if e < radius + wide:
		var create_new := lerpf(old, target, 1.0 - smoothstep(radius, radius + wide, e))
		if create_new < old:
			# Do not take the shore away from other bodies of water, otherwise their water hangs in the air.
			var n := _d.points()
			for k: int in [i - 1, i + 1, i - n, i + n, i - n - 1, i - n + 1, i + n - 1, i + n + 1]:
				if k >= 0 and k < _old_w.size() and _old_w[k] > _old_h[k]:
					create_new = maxf(create_new, minf(old, _old_w[k] + SHORE))
		_d.heights[i] = create_new
	if sandy_shore:
		_set_ground(i, _shore_ground(i), clampf(radius - e + 0.9, 0.0, 1.0), _mask_shore)


## Sand along flat rivers, bare rock where it plunges down a steep slope. The bed of a lake is steep too, but
## not a slope.
func _shore_ground(i: int) -> int:
	if _old_w[i] > _old_h[i]:
		return Data.Ground.SAND
	const BROAD := 3
	var n := _d.points()
	var x := i % n
	var z := i / n
	var left := maxi(x - BROAD, 0)
	var right := mini(x + BROAD, n - 1)
	var before := maxi(z - BROAD, 0)
	var afterwards := mini(z + BROAD, n - 1)
	var incline := Vector2((_old_h[z * n + right] - _old_h[z * n + left]) / (right - left), (_old_h[afterwards * n + x] - _old_h[before * n + x]) / (afterwards - before)) / Data.CELL
	return Data.Ground.ROCK if incline.length() > SHORE_ROCK else Data.Ground.SAND


## Current at each point of the course. Faster on slopes, in lakes and in the sea it fades out after a few meters.
## "sense" is 1 at each point where the water flows along the path, and -1 where it flows against it.
func _current_along(path: PackedVector2Array, mirror: PackedFloat32Array, sense: PackedFloat32Array) -> PackedVector2Array:
	const OUTFLOW := 4.0
	var in_lake := PackedFloat32Array()
	for p in path:
		var kind := -1
		var i := _d._nearest_point(p) if _d.is_on_map(p) else -1
		if i >= 0 and _old_w[i] > _old_h[i]:
			kind = _old_kind[i]
		in_lake.append(0.0 if kind in [-1, Data.WaterKind.RIVER] else INF)
	for k in range(1, path.size()):
		in_lake[k] = minf(in_lake[k], in_lake[k - 1] + path[k].distance_to(path[k - 1]))
	for k in range(path.size() - 2, -1, -1):
		in_lake[k] = minf(in_lake[k], in_lake[k + 1] + path[k].distance_to(path[k + 1]))
	var out := PackedVector2Array()
	var closed := TerrainLine.closes(path)
	for k in path.size():
		var a := posmod(k - 3, path.size() - 1) if closed else maxi(k - 3, 0)
		var b := posmod(k + 3, path.size() - 1) if closed else mini(k + 3, path.size() - 1)
		var way := path[b] - path[a]
		var gradient := clampf((mirror[a] - mirror[b]) * sense[k] / maxf(way.length(), 0.1), 0.0, 0.5)
		out.append(way.normalized() * sense[k] * current * (1.0 + gradient * 3.0) * maxf(1.0 - in_lake[k] / OUTFLOW, 0.0))
	return out


func _levels_along(path: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var wet := PackedByteArray()
	for p in path:
		var w := _mirror(p)
		wet.append(int(w > Data.NO_WATER))
		out.append(w if wet[-1] else _height(p) - SHORE)
	# The river bridges narrow holes. Since it never flows uphill, it would otherwise lie too deep in the ground behind each one.
	const BROAD := 3
	var high := PackedFloat32Array()
	for i in range(-BROAD, out.size() + BROAD):
		var h := -INF
		for k in range(maxi(i - BROAD, 0), mini(i + BROAD, out.size() - 1) + 1):
			h = maxf(h, out[k])
		high.append(h)
	for i in out.size():
		if not wet[i]:
			out[i] = Array(high.slice(i, i + 2 * BROAD + 1)).min()
	return out


## How far the course lies above or below the terrain at each position because the user moved points in height.
## Other bodies of water keep their water level. Points inside them have no height of their own, it is forgotten.
func _lift_at_river(path: PackedVector2Array) -> PackedFloat32Array:
	if lift.size() != lift_points.size() or lift.count(0.0) == lift.size():
		return PackedFloat32Array()
	var wet := PackedByteArray()
	for p in path:
		wet.append(int(_d.water_at(p) > Data.NO_WATER))
	var where := TerrainLine.spots(path, lift_points)
	for k in lift.size():
		if wet[where[k]]:
			lift[k] = 0.0
	return TerrainLine.lift_along(path, lift_points, lift, wet)


## Turns the terrain under the path into the water level: { mirror, falls, stretches, sense }. For the falls see
## _find_falls(), for "sense" _current_along().
## By itself a river only flows downhill. If the user has raised or lowered points, each lies exactly there, and the
## water runs down from each high one to both sides.
func _lay_course(mirror: PackedFloat32Array, higher: PackedFloat32Array) -> Dictionary:
	var stretches := PackedFloat32Array()
	var falls := _find_falls(mirror, stretches)
	# Smooth between the falls, the falls themselves stay sharp.
	var smooth_surface := PackedFloat32Array()
	var of := 0
	for f in falls + PackedInt32Array([mirror.size() - 1]):
		var part := mirror.slice(of, f + 1)
		for pass_index in 3:
			part = _average_out(part, 4)
		smooth_surface.append_array(part)
		of = f + 1
	# Water never flows uphill.
	for i in range(1, smooth_surface.size()):
		smooth_surface[i] = minf(smooth_surface[i], smooth_surface[i - 1])
	var sense := PackedFloat32Array()
	sense.resize(smooth_surface.size())
	sense.fill(1.0)
	return _raise_course({ mirror = smooth_surface, falls = falls, stretches = stretches, sense = sense }, higher)


## The same for a river that forms a ring and starts at its highest place. It flows down to the lowest one in two arms. On
## level ground the water circles in the direction the ring runs.
func _lay_ring(mirror: PackedFloat32Array, higher: PackedFloat32Array) -> Dictionary:
	const LEVEL := 0.35 ## With less difference in height the water lies still at one level.
	var smooth_surface := mirror.duplicate()
	for pass_index in 3:
		smooth_surface = _average_out(smooth_surface, 4, true)
	var sorted := Array(smooth_surface)
	var out := { mirror = smooth_surface, falls = PackedInt32Array(), stretches = PackedFloat32Array(), sense = PackedFloat32Array() }
	if sorted.max() - sorted.min() < LEVEL:
		out.mirror.fill(sorted.min())
		out.sense.resize(mirror.size())
		out.sense.fill(1.0)
		return _raise_course(out, higher)
	var deep := Array(mirror).find(Array(mirror).min())
	var one := _lay_course(mirror.slice(0, deep + 1), PackedFloat32Array())
	var back := mirror.slice(deep)
	back.reverse()
	var other := _lay_course(back, PackedFloat32Array())
	for what: String in ["mirror", "falls", "stretches", "sense"]:
		other[what].reverse()
	out.mirror = one.mirror + other.mirror.slice(1)
	out.falls = one.falls
	for f: int in other.falls:
		out.falls.append(mirror.size() - 2 - f)
	out.stretches = one.stretches + other.stretches
	other.sense.fill(-1.0)
	out.sense = one.sense + other.sense.slice(1)
	return _raise_course(out, higher)


## Adds the heights of the user to a course, see _lay_course().
func _raise_course(course: Dictionary, higher: PackedFloat32Array) -> Dictionary:
	if higher.is_empty():
		return course
	var smooth_surface: PackedFloat32Array = course.mirror
	var falls: PackedInt32Array = course.falls
	var stretches: PackedFloat32Array = course.stretches
	var sense: PackedFloat32Array = course.sense
	# The user's heights are only added now. That way none changes anything at the position of another.
	for i in higher.size():
		smooth_surface[i] += higher[i]
	var new_falls := PackedInt32Array()
	var new_stretches := PackedFloat32Array()
	for s in _decompose_course(smooth_surface):
		var part := smooth_surface.slice(s.x, s.y + 1)
		if s.z < 0:
			part.reverse()
		var lengths := PackedFloat32Array()
		var here := _find_falls(part, lengths)
		if s.z < 0:
			part.reverse()
			here.reverse()
			lengths.reverse()
		for k in here.size():
			var f := s.x + here[k] if s.z > 0 else s.y - here[k] - 1
			var already := falls.find(f)
			new_falls.append(f)
			new_stretches.append(stretches[already] if already >= 0 and s.z > 0 else lengths[k])
		for i in part.size():
			smooth_surface[s.x + i] = part[i]
		for i in range(s.x, s.y + 1):
			sense[i] = s.z
	return { mirror = smooth_surface, falls = new_falls, stretches = new_stretches, sense = sense }


## Splits the course at its high and low points. Per piece: from, to and 1 if it goes downhill, otherwise -1.
static func _decompose_course(mirror: PackedFloat32Array) -> Array[Vector3i]:
	const NOTICEABLE := 0.05 ## Smaller humps do not change the direction.
	var out: Array[Vector3i] = []
	var start_point := 0
	var direction := 0
	var high := 0
	var deep := 0
	for i in mirror.size():
		if mirror[i] > mirror[high]: high = i
		if mirror[i] < mirror[deep]: deep = i
		var create_new := 1 if mirror[high] - mirror[i] > NOTICEABLE else -1 if mirror[i] - mirror[deep] > NOTICEABLE else 0
		if create_new == 0:
			continue
		if create_new != direction:
			if direction != 0:
				out.append(Vector3i(start_point, high if create_new == 1 else deep, direction))
				start_point = out[-1].y
			direction = create_new
		# From here on, only what goes against the direction counts.
		high = i
		deep = i
	out.append(Vector3i(start_point, mirror.size() - 1, -1 if direction == -1 else 1))
	return out


## Finds places where it goes down too steeply for a river. Returns the numbers of the path points before each fall,
## "stretches" additionally receives the length in meters of the slope it overcomes.
## A steep slope becomes a staircase: "mirror" lies in steps there, the pools cut into the slope. How high each
## fall is depends on the terrain, the steeper, the fewer and higher.
func _find_falls(mirror: PackedFloat32Array, stretches: PackedFloat32Array) -> PackedInt32Array:
	var n := mirror.size()
	for i in range(1, n):
		mirror[i] = minf(mirror[i], mirror[i - 1])
	var steep := func(i: int, dist: float) -> bool:
		var here := mirror[i] - mirror[i + 1]
		var a := maxi(i - 1, 0)
		var b := mini(i + 2, n - 1)
		return here >= 0.5 or (here > 0.1 and (mirror[a] - mirror[b]) / ((b - a) * 0.5) > dist)
	var slopes: Array[Vector2i] = []
	var i := 0
	while i < n - 1:
		if not steep.call(i, RIVER_STEEP):
			i += 1
			continue
		var of := i
		var earlier := slopes[-1].y if slopes else 0
		while of > earlier and steep.call(of - 1, RIVER_STEEP_EDGE):
			of -= 1
		i += 1
		while i < n - 1 and steep.call(i, RIVER_STEEP_EDGE):
			i += 1
		if mirror[of] - mirror[i] < WATERFALL_FROM:
			continue
		# A terrace without room for a pool belongs to the same slope.
		if slopes and (of - earlier) * 0.5 < maxf(BASIN_LENGTH, radius * 1.6) * 0.6:
			slopes[-1].y = i
		else:
			slopes.append(Vector2i(of, i))
	var out := PackedInt32Array()
	for h in slopes:
		var top := mirror[h.x]
		var bottom := mirror[h.y]
		var length_m := (h.y - h.x) * 0.5
		# The flatter the slope, the longer the pools. Otherwise lots of small steps would line up there.
		var slot := maxf(BASIN_LENGTH * lerpf(1.7, 1.0, smoothstep(RIVER_STEEP, 1.4, (top - bottom) / length_m)), radius * 1.6)
		var count := clampi(int(length_m / slot + 0.15), 1, maxi(int((top - bottom) / 1.2), 1))
		var beat := (h.y - h.x) / float(count)
		var rims := PackedInt32Array()
		var heights := PackedFloat32Array([top])
		for k in count:
			# The pool lies as high as the slope just before the next edge, so rather inside the mountain than in front of it.
			var afterwards := bottom if k == count - 1 else mirror[h.x + roundi(beat * (k + 1.0))]
			if heights[-1] - afterwards >= WATERFALL_FROM:
				# Slightly offset, so that even slopes do not get stairs that look built.
				var offset := sin((h.x + k) * 12.9898) * 0.1 if count > 1 else 0.0
				rims.append(h.x + int(beat * (k + 0.25 + offset)))
				heights.append(afterwards)
			elif k == count - 1:
				heights[-1] = bottom # Too low for a fall of its own, the last one reaches to here.
		var tier_ := 0
		for j in range(h.x, h.y + 1):
			if tier_ < rims.size() and j > rims[tier_]:
				tier_ += 1
			mirror[j] = heights[tier_]
		out.append_array(rims)
		for k in rims.size():
			stretches.append(length_m / rims.size())
	return out


## Direction in which a fall plunges: at a cliff perpendicular to it, even if the river arrives at an angle. On a longer
## slope it digs itself in and falls in the direction of flow.
func _fall_direction(pos: Vector2, river: Vector2, stretch: float) -> Vector2:
	if stretch > 2.5:
		return river
	var gradient := Vector2.ZERO
	for i in 12:
		var dist := Vector2.from_angle(i * TAU / 12.0) * 1.5
		gradient -= dist * _height(pos + dist)
	var crosswise := gradient.normalized()
	if crosswise.dot(river) < 0.75:
		crosswise = (crosswise + river * 1.5).normalized()
	return crosswise if crosswise.dot(river) > 0.0 else river


## When a river is drawn over again, its new falls take the place of the old ones.
func _forget_falls(path: PackedVector2Array, falls: PackedInt32Array, stretches: PackedFloat32Array) -> void:
	var remains := PackedFloat32Array()
	for i in range(0, _d.falls.size(), 4):
		var center := Vector2(_d.falls[i] + _d.falls[i + 2], _d.falls[i + 1] + _d.falls[i + 3]) * 0.5
		var replaced := false
		for k in falls.size():
			var broad := ceili(stretches[k] / 0.5) + 2
			for j in range(maxi(falls[k] - broad, 0), mini(falls[k] + broad, path.size() - 1) + 1):
				replaced = replaced or center.distance_to(path[j]) < minf(radius, 1.5)
		if not replaced:
			remains.append_array(_d.falls.slice(i, i + 4))
	_d.falls = remains


func _remember_fall(pos: Vector2, direction: Vector2, river: Vector2) -> void:
	if not _d.is_on_map(pos):
		return # It belongs to the neighboring map.
	var width := (radius + 0.1) / maxf(direction.dot(river), 0.6)
	# From left to right such that right_of() points downstream.
	var lengthwise := Vector2(direction.y, -direction.x)
	var a := pos - lengthwise * width
	var b := pos + lengthwise * width
	_d.falls = _d.falls + PackedFloat32Array([a.x, a.y, b.x, b.y])


## Finds the nearest segment for all points within "range_m" meters around the path.
func _along(path: PackedVector2Array, range_m: float, ranges := PackedFloat32Array()) -> Dictionary:
	var reached := range_m ## The points are ordered by this, regardless of how narrow the search is.
	if ranges: # Each segment has its own range, the largest of them sets the search area.
		var sorted := ranges.duplicate()
		sorted.sort()
		range_m = minf(range_m, sorted[-1])
	var n := _d.points()
	var half := _d.size * 0.5
	var spacings := PackedFloat32Array()
	spacings.resize(n * n)
	spacings.fill(INF)
	var stretch := PackedInt32Array()
	stretch.resize(n * n)
	var share := PackedFloat64Array()
	share.resize(n * n)
	var total := Rect2i()
	var longest := 0.001
	var squares := PackedFloat64Array([0.0])
	var at_first: Array[PackedInt32Array] = [] ## For each segment, the points it is the first to reach. That way they stay ordered along the path.
	at_first.resize(path.size())
	for s in range(1, path.size()):
		var r := _d.region_between(path[s - 1], path[s], range_m)
		squares.append(maxf((path[s] - path[s - 1]).length_squared(), 0.000001))
		longest = maxf(longest, path[s].distance_to(path[s - 1]))
		if r.has_area():
			total = total.merge(r) if total.has_area() else r
	for z in range(total.position.y, total.end.y):
		var before := 0
		for x in range(total.position.x, total.end.x):
			var pos := Vector2(x * Data.CELL - half, z * Data.CELL - half)
			var i := z * n + x
			# The nearest segment is usually right next to that of the neighboring point. It cannot be farther away than that one.
			var boundary := range_m
			if before == 0 and z > total.position.y:
				before = stretch[i - n]
			if before:
				var toward := path[before] - path[before - 1]
				var of := pos - path[before - 1]
				boundary = minf(boundary, (of - toward * clampf(of.dot(toward) / squares[before], 0.0, 1.0)).length())
			var near := range_m
			var first_item := 0
			var s := 1
			while s < squares.size():
				var a := path[s - 1]
				var dist := path[s] - a
				var p := pos - a
				var t := clampf(p.dot(dist) / squares[s], 0.0, 1.0)
				var e := (p - dist * t).length()
				if first_item == 0 and e < reached:
					first_item = s
				if e < near:
					near = e
					spacings[i] = e
					stretch[i] = s
					share[i] = t
				# With each segment the path gets closer by at most its length. All those up to that point cannot win.
				s += 1 + int(maxf(e - (minf(near, boundary) if first_item else reached) - 0.001, 0.0) / longest)
			before = stretch[i]
			if before == 0:
				continue
			if ranges and near >= ranges[before]:
				spacings[i] = INF
			else:
				at_first[first_item].append(i)
	var points := PackedInt32Array()
	for list in at_first:
		points.append_array(list)
	return { region = total, points = points, spacing = spacings, stretch = stretch, share = share }

#endregion

#region Objects

func _set_row(path: PackedVector2Array) -> void:
	if type == null or type.scenes.is_empty():
		return
	var create_new := PackedFloat32Array()
	var chain := type.kind == TerrainObjectType.Kind.CHAIN
	if chain:
		path = _connect_row(path)
	var length_m := _length(path)
	if chain:
		if length_m < spacing * 0.5:
			_item(create_new, path[0], 0.0, spacing)
		else:
			for side in _sides(path):
				# Round up: the parts are compressed at most, never stretched apart.
				var way := _length(side)
				var points := distribute(side, way / maxf(ceilf(way / spacing - 0.05), 1.0))
				for s in range(1, points.size()):
					var dist := points[s] - points[s - 1]
					_item(create_new, (points[s] + points[s - 1]) * 0.5, dist.angle(), dist.length())
	elif TerrainLine.closes(path):
		for row in rows:
			_plant_ring(create_new, _displace(path, (row - (rows - 1) * 0.5) * spacing), 0.5 if row % 2 == 1 else 0.0)
	else:
		for row in rows:
			var line_ := _displace(path, (row - (rows - 1) * 0.5) * spacing)
			var points := distribute(line_, spacing)
			if row % 2 == 1 and points.size() > 1:
				# Every second row is staggered, which looks denser and more natural.
				for s in points.size() - 1:
					points[s] = (points[s] + points[s + 1]) * 0.5
				points.remove_at(points.size() - 1)
			for p in points:
				_plant(create_new, p)
	if create_new:
		_attach_ends(type, create_new)
	if create_new and chain:
		var lines: Array[TerrainLine] = _d.lines.duplicate()
		lines.append(Lines.remember_row(type, spacing, _on_map(path) if length_m >= spacing * 0.5 else PackedVector2Array(), create_new))
		lines[-1].connector = connector.duplicate()
		lines[-1].directions = directions.duplicate()
		var newly_found: TerrainLine = lines.pop_back()
		_apply_outline(newly_found)
		_knot(lines, newly_found)
		lines.append(newly_found)
		_d.lines = lines
		layers_mask |= Data.Layer.LINES


## Places a single plant or object roughly here.
func _plant(create_new: PackedFloat32Array, pos: Vector2) -> void:
	var dist := Vector2.from_angle(_randomness.randf() * TAU) * _randomness.randf() * type.offset * spacing
	_item(create_new, pos + dist, _randomness.randf() * TAU if type.random_rotation else 0.0, 1.0)


## Plants all the way round, evenly spaced across the seam. "offset" shifts everything by this fraction of the spacing.
func _plant_ring(create_new: PackedFloat32Array, path: PackedVector2Array, offset: float) -> void:
	var length_m := _length(path)
	var amount := maxi(roundi(length_m / spacing), 1)
	var way := 0.0
	var k := 0
	for s in range(1, path.size()):
		var piece := path[s].distance_to(path[s - 1])
		while k < amount and (k + offset) * length_m / amount < way + piece:
			_plant(create_new, path[s - 1].lerp(path[s], ((k + offset) * length_m / amount - way) / piece))
			k += 1
		way += piece


## The pieces of a row between its corners. Without corners it is a single one.
func _sides(path: PackedVector2Array) -> Array[PackedVector2Array]:
	if kinks.is_empty() or not TerrainLine.closes(path):
		return [path]
	var at := PackedInt32Array()
	for i in path.size() - 1:
		for p in kinks:
			if p.distance_to(path[i]) < 0.01:
				at.append(i)
				break
	if at.is_empty():
		return [path]
	path = _rotated(path, at[0]) # Otherwise the seam would divide a side.
	var out: Array[PackedVector2Array] = []
	for k in at.size():
		var until := at[k + 1] - at[0] if k + 1 < at.size() else path.size() - 1
		out.append(path.slice(at[k] - at[0], until + 1))
	return out


## Starting or stopping near the end of a row extends it. If the stroke meets itself, it closes.
func _connect_row(path: PackedVector2Array) -> PackedVector2Array:
	if TerrainLine.closes(path):
		return path # A ring has no ends.
	path = path.duplicate()
	var range_m := clampf(spacing * 0.6, 0.4, 1.2)
	var index := _d.types.find(type)
	var list := _d.objects[index] if index >= 0 else PackedFloat32Array()
	for spot: int in [0, path.size() - 1]:
		if (connector.size() == 2 and connector[int(spot > 0)]) or fixed_ends[int(spot > 0)]:
			continue # This end is already attached to a connector or a junction.
		var next_item := range_m
		var here := path[spot]
		for i in range(0, list.size(), Data.STEP_SIZE):
			var half := Vector2.from_angle(list[i + 2]) * list[i + 4] * 0.5
			for end_point: Vector2 in [Vector2(list[i], list[i + 1]) - half, Vector2(list[i], list[i + 1]) + half]:
				if end_point.distance_to(here) < next_item:
					next_item = end_point.distance_to(here)
					path[spot] = end_point
	var length_m := 0.0
	for s in range(1, path.size()):
		length_m += path[s - 1].distance_to(path[s])
	if length_m > spacing * 3.0 and connector.is_empty() and fixed_ends == Vector2i.ZERO and path[0].distance_to(path[-1]) < range_m:
		path[-1] = path[0]
	return path


func _attach_ends(what: TerrainObjectType, create_new: PackedFloat32Array) -> void:
	var index := _d.types.find(what)
	if index < 0:
		_d.types.append(what)
		_d.objects.append(PackedFloat32Array())
		index = _d.types.size() - 1
	var list := _d.objects[index].duplicate()
	list.append_array(create_new)
	_d.objects[index] = list
	layers_mask |= Data.Layer.OBJECTS


func _item(create_new: PackedFloat32Array, pos: Vector2, rotation: float, lengthwise: float) -> void:
	if not _d.is_on_map(pos):
		return
	# Do not place twice on the same spot.
	var index := _d.types.find(type)
	if index >= 0:
		var free_slot := spacing * (0.4 if fixed_ends == Vector2i.ZERO else 0.1) # At a junction, parts stand close together.
		var list := _d.objects[index]
		for i in range(0, list.size(), Data.STEP_SIZE):
			if absf(list[i] - pos.x) < free_slot and absf(list[i + 1] - pos.y) < free_slot:
				return
	var size := _randomness.randf_range(type.scale_min, type.scale_max)
	var model := _randomness.randi() % 10000 # Only reduced to the number of models when displayed.
	if create_new.size() < row_model.size():
		size = row_model[create_new.size() + 3]
		model = int(row_model[create_new.size() + 5])
	create_new.append_array(PackedFloat32Array([pos.x, pos.y, rotation, size, lengthwise, model]))
	_remember_object(pos)


const TREE_GRIP := 2.0 ## You still hit a tree this far beside its trunk, in meters.

## Places a tree exactly here or, inverted, removes the nearest one.
func _set_tree(pos: Vector2) -> void:
	if reverse:
		var spot := nearest_tree(_d, pos)
		if spot.x >= 0:
			var list := _d.objects[spot.x]
			_remember_object(Vector2(list[spot.y], list[spot.y + 1]))
			_d.objects[spot.x] = list.slice(0, spot.y) + list.slice(spot.y + Data.STEP_SIZE)
			layers_mask |= Data.Layer.OBJECTS
	elif type and type.scenes and _d.is_on_map(pos):
		_attach_ends(type, PackedFloat32Array([pos.x, pos.y, placed_rotation, placed_scale, 1.0, placed_model]))
		_remember_object(pos)


## The nearest tree within reach: number of the type and position in its list, (-1, -1) without a hit.
static func nearest_tree(d: TerrainData, pos: Vector2) -> Vector2i:
	var out := Vector2i(-1, -1)
	var next := TREE_GRIP
	for index in d.types.size():
		if d.types[index] == null or d.types[index].group() != TerrainObjectType.Category.TREE:
			continue
		for i in range(0, d.objects[index].size(), Data.STEP_SIZE):
			var dist := Vector2(d.objects[index][i], d.objects[index][i + 1]).distance_to(pos)
			if dist < next:
				next = dist
				out = Vector2i(index, i)
	return out


func _remember_object(pos: Vector2) -> void:
	var r := Rect2(pos, Vector2.ZERO).grow(0.1)
	object_region = object_region.merge(r) if object_region.has_area() else r


## Without "only" all types in the circle disappear.
func _erase_objects(pos: Vector2, only: Array[TerrainObjectType] = []) -> void:
	for index in _d.objects.size():
		if only and not only.has(_d.types[index]):
			continue
		var list := _d.objects[index]
		var remains := PackedFloat32Array()
		for i in range(0, list.size(), Data.STEP_SIZE):
			if _remote_distance(list[i] - pos.x, list[i + 1] - pos.y) > radius:
				remains.append_array(list.slice(i, i + Data.STEP_SIZE))
			else:
				_remember_object(Vector2(list[i], list[i + 1]))
		if remains.size() != list.size():
			_d.objects[index] = remains
			layers_mask |= Data.Layer.OBJECTS

#endregion

#region Scattering and zones

func _cell(pos: Vector2) -> Vector2i:
	return Vector2i(pos.floor())


func _remember_occupied() -> void:
	_occupied.clear()
	for index in _d.objects.size():
		var list := _d.objects[index]
		for i in range(0, list.size(), Data.STEP_SIZE):
			_occupy(Vector2(list[i], list[i + 1]), _d.types[index])


func _occupy(pos: Vector2, what: TerrainObjectType) -> void:
	var z := _cell(pos)
	if not _occupied.has(z):
		_occupied[z] = []
	_occupied[z].append([pos, what])


## Scatters the chosen types with a minimum spacing. Painting over the same spot repeatedly only fills gaps.
func _scatter(pos: Vector2) -> void:
	var create_new := {}
	for t in scatter_types:
		if t == null or t.scenes.is_empty():
			continue
		var at_slope := t.at_slope()
		var split := scatter_types.reduce(func(amount: int, s: TerrainObjectType) -> int: return amount + int(s != null and s.at_slope() == at_slope), 0)
		var air := t.spacing * lerpf(2.4, 0.7, strength) * sqrt(split)
		var attempts := clampi(ceili(PI * radius * radius / (air * air) / 2.0), 1, 60)
		if _patch_area: # The brush passes many times, the area only once.
			attempts = clampi(ceili(4.0 * _patch_area.x * _patch_area.y / (air * air) * 6.0), 1, 40000)
		if at_slope:
			attempts *= 4 # Seen from above a wall is narrow, most throws miss it.
		for attempt in attempts:
			var dist := Vector2.from_angle(_randomness.randf() * TAU) * sqrt(_randomness.randf()) * radius
			if _patch_area:
				dist = Vector2(_randomness.randf_range(-1.0, 1.0), _randomness.randf_range(-1.0, 1.0)) * _patch_area
				if _inner(dist.x, dist.y) < 0.0:
					continue
			var p := pos + dist
			if not _d.is_on_map(p) or not _is_free(p, t, air) or (only_suitable and not (_sticks_here(p) if at_slope else _grows_here(p))):
				continue
			_occupy(p, t)
			if not create_new.has(t):
				create_new[t] = PackedFloat32Array()
			create_new[t].append_array(PackedFloat32Array([
				p.x, p.y, _randomness.randf() * TAU if t.random_rotation else 0.0,
				_randomness.randf_range(t.scale_min, t.scale_max), 1.0, _randomness.randi() % 10000]))
			_remember_object(p)
	for t: TerrainObjectType in create_new:
		_attach_ends(t, create_new[t])


func _is_free(pos: Vector2, what: TerrainObjectType, air: float) -> bool:
	var broad := ceili(air)
	var center := _cell(pos)
	# On a wall many things lie above one another, so there the distance in space counts.
	var steep := what.at_slope()
	var high := _d.height_at(pos) if steep else 0.0
	for z in range(center.y - broad, center.y + broad + 1):
		for x in range(center.x - broad, center.x + broad + 1):
			for entry_line: Array in _occupied.get(Vector2i(x, z), []):
				var required := air if entry_line[1] == what else minf(air * 0.5, 0.8)
				var dist := pos.distance_squared_to(entry_line[0])
				if dist < required * required and steep:
					dist += pow(_d.height_at(entry_line[0]) - high, 2.0)
				if dist < required * required:
					return false
	return true


func _grows_here(pos: Vector2) -> bool:
	return _d.inside_hard_road(pos) < 0.0 and _d.water_at(pos) == Data.NO_WATER and _d.normal_at(pos).y > SLOPE_STEEPNESS \
			and _d.ground_at(pos) in [Data.Ground.MEADOW, Data.Ground.FOREST_FLOOR, Data.Ground.SAND]


## Is it steep enough for a slope plant exactly here? Roads stay clear even on a slope.
func _sticks_here(pos: Vector2) -> bool:
	return _d.inside_hard_road(pos) < 0.0 and _d.water_at(pos) == Data.NO_WATER and _d.normal_around(pos, 0.25).y < SLOPE_STEEPNESS \
			and _d.ground_at(pos) not in [Data.Ground.PAVING, Data.Ground.ASPHALT, Data.Ground.GRAVEL]


## Colors the ground. Stored with premultiplied opacity, so soft edges stay clean.
func _tones(r: Rect2i, pos: Vector2, on: bool) -> void:
	layers_mask |= Data.Layer.COLOR
	var n := _d.points()
	var half := _d.size * 0.5
	var target := PackedFloat32Array([0, 0, 0, 0])
	if on:
		target = PackedFloat32Array([tint_color.r * strength * 255.0, tint_color.g * strength * 255.0, tint_color.b * strength * 255.0, strength * 255.0])
	var t := _d.tint
	var filters := _filters_steepness()
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var dx := x * Data.CELL - half - pos.x
			var f: float
			if shape_image and on:
				f = _read_shape(dx, dz)
			elif _patch_area:
				f = smoothstep(0.0, 1.0, _share(dx, dz))
			else:
				f = 1.0 - smoothstep(0.45, 1.0, _remote_distance(dx, dz) / radius)
			if filters and f > 0.0:
				f *= _fits_steepness(x, z)
			var i := z * n + x
			if f <= _mask[i]:
				continue
			_mask[i] = f
			var k := i * 4
			for c in 4:
				t[k + c] = roundi(lerpf(_old_tint[k + c], target[c], f))


func _read_shape(dx: float, dz: float) -> float:
	var half := _patch_area if _patch_area else Vector2.ONE * radius
	var u := (dx / half.x + 1.0) * 0.5
	var v := (dz / half.y + 1.0) * 0.5
	if u < 0.0 or v < 0.0 or u >= 1.0 or v >= 1.0:
		return 0.0
	var c := shape_image.get_pixel(int(u * shape_image.get_width()), int(v * shape_image.get_height()))
	return c.get_luminance() * c.a


#region Decals

## Randomly picks image, rotation and size for the next decal.
func randomize_decal() -> void:
	var t := decal_type
	nearest_decal = {
		image = _randomness.randi() % 10000,
		rotation = _randomness.randf() * TAU if t and t.random_rotation and not t.follows_stroke else 0.0,
		size = radius * 2.0 * (1.0 + _randomness.randf_range(-1.0, 1.0) * (t.size_varies if t else 0.0)),
	}


## Sticks a decal onto the hit surface. "hit" comes from push_button, "direction" is the direction of the drag.
func stick(hit: Dictionary, direction := Vector3.ZERO) -> bool:
	if decal_type == null or decal_type.images.is_empty() or hit.is_empty():
		return false
	if dispersion > 0.0 and push_button:
		# Look at the surface from outside, a bit beside the mouse.
		var b := Basis(Quaternion(Vector3.UP, hit.normal_vector)) if hit.normal_vector.y > -0.999 else Basis(Vector3.RIGHT, PI)
		var w := _randomness.randf() * TAU
		var dist := b * Vector3(cos(w), 0, sin(w)) * sqrt(_randomness.randf()) * dispersion
		hit = push_button.call(hit.pos + dist + hit.normal_vector * 1.5, -hit.normal_vector, 4.0)
		if hit.is_empty():
			return false
	if not _d.is_on_map(Vector2(hit.pos.x, hit.pos.z)):
		return false
	if nearest_decal.is_empty():
		randomize_decal()
	var a := nearest_decal
	var index := _d.decal_types.find(decal_type)
	if index < 0:
		_d.decal_types.append(decal_type)
		_d.decal.append(PackedFloat32Array())
		index = _d.decal_types.size() - 1
	var air: float = a.size * decal_type.spacing * 0.9
	var list := _d.decal[index].duplicate()
	for i in range(0, list.size(), Data.DECAL_STEP):
		if hit.pos.distance_squared_to(Vector3(list[i], list[i + 1], list[i + 2])) < air * air * (0.15 if dispersion > 0.0 else 1.0):
			return false
	var rotation: float = a.rotation
	if decal_type.follows_stroke and direction:
		rotation = preload("terrain_decals.gd").rotation_toward(hit.normal_vector, direction)
	list.append_array(PackedFloat32Array([
		hit.pos.x, hit.pos.y, hit.pos.z, hit.normal_vector.x, hit.normal_vector.y, hit.normal_vector.z,
		rotation, a.size, a.image, float(hit.ground), float(hit.foreign)]))
	_d.decal[index] = list
	layers_mask |= Data.Layer.DECAL
	randomize_decal()
	return true


## Removes decals around a point. Without "only" all types.
func tear_off(pos: Vector3, range_m: float, only: TerrainDecalType = null) -> void:
	_keep_decal(func(p: Vector3) -> bool: return p.distance_to(pos) > range_m, only)


func _erase_decal(pos: Vector2) -> void:
	_keep_decal(func(p: Vector3) -> bool: return _remote_distance(p.x - pos.x, p.z - pos.y) > radius, null)


func _keep_decal(remains: Callable, only: TerrainDecalType) -> void:
	for index in _d.decal.size():
		if only and _d.decal_types[index] != only:
			continue
		var list := _d.decal[index]
		var create_new := PackedFloat32Array()
		for i in range(0, list.size(), Data.DECAL_STEP):
			if remains.call(Vector3(list[i], list[i + 1], list[i + 2])):
				create_new.append_array(list.slice(i, i + Data.DECAL_STEP))
		if create_new.size() != list.size():
			_d.decal[index] = create_new
			layers_mask |= Data.Layer.DECAL

#endregion


## Paints dense growth. "strength" is the density, painting over repeatedly does not add up.
func _paint_foliage(r: Rect2i, pos: Vector2, types_: Array[TerrainFoliageType], on: bool) -> void:
	if types_.is_empty() or (not on and _d.foliage.is_empty()):
		return
	var n := _d.points()
	var half := _d.size * 0.5
	var fields: Array[PackedByteArray] = []
	var previous: Array[PackedByteArray] = []
	for t in types_:
		if t == null or (not on and not _d.foliage_types.has(t)):
			continue
		var index := _d.foliage_index(t)
		fields.append(_d.foliage[index])
		if index >= _old_foliage.size():
			previous.append(PackedByteArray())
		else:
			previous.append(_old_foliage[index])
	if fields.is_empty():
		return
	layers_mask |= Data.Layer.FOLIAGE
	var target := strength * 255.0 if on else 0.0
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			var f := clampf(radius - _remote_distance(x * Data.CELL - half - pos.x, dz) + 0.5, 0.0, 1.0)
			var i := z * n + x
			if f <= _mask_foliage[i] or (on and _old_edge and Data.edge_distance(_old_edge[i]) > 0.0):
				continue
			_mask_foliage[i] = f
			for k in fields.size():
				fields[k][i] = roundi(lerpf(previous[k][i] if previous[k] else 0, target, f))


func _paint_zone(r: Rect2i, pos: Vector2) -> void:
	var number_id := 0
	if not reverse:
		if zone == null:
			return
		number_id = _d.zone_types.find(zone) + 1
		if number_id == 0:
			if _d.zone_types.size() >= 31:
				return
			_d.zone_types.append(zone)
			number_id = _d.zone_types.size()
	layers_mask |= Data.Layer.ZONES
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			if _remote_distance(x * Data.CELL - half - pos.x, dz) <= radius:
				_d.zones[z * n + x] = number_id


## Paints or removes only the chosen area. Others at the same place stay.
func _paint_area(r: Rect2i, pos: Vector2) -> void:
	if area == null:
		return
	var spot := _d.area_types.find(area)
	if spot < 0:
		if reverse or _d.area_types.size() >= Data.AREA_MAX:
			return
		_d.area_types.append(area)
		spot = _d.area_types.size() - 1
	layers_mask |= Data.Layer.AREAS
	var bit := 1 << spot
	var n := _d.points()
	var half := _d.size * 0.5
	for z in range(r.position.y, r.end.y):
		var dz := z * Data.CELL - half - pos.y
		for x in range(r.position.x, r.end.x):
			if _remote_distance(x * Data.CELL - half - pos.x, dz) <= radius:
				var i := z * n + x
				_d.areas[i] = _d.areas[i] & ~bit if reverse else _d.areas[i] | bit

#endregion

#region Paths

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


## Takes the jitter out of a line drawn by hand. Start and end stay.
static func smooth_path(path: PackedVector2Array) -> PackedVector2Array:
	if path.size() < 3:
		return path.duplicate()
	var end_point := path[-1]
	var p := distribute(path, 0.5)
	if p[-1].distance_to(end_point) > 0.05:
		p.append(end_point)
	for pass_index in 6:
		var q := p.duplicate()
		for i in range(1, p.size() - 1):
			q[i] = (p[i - 1] + p[i] * 2.0 + p[i + 1]) * 0.25
		p = q
	return p


static func _with_end(path: PackedVector2Array, end_point: Vector2) -> PackedVector2Array:
	if path.size() < 2 or path[-1].distance_to(end_point) > 0.05:
		path.append(end_point)
	elif path.size() > 3 and path[0] == end_point:
		path[-1] = end_point # Keeps a ring closed.
	return path


static func _length(path: PackedVector2Array) -> float:
	var out := 0.0
	for i in range(1, path.size()):
		out += path[i].distance_to(path[i - 1])
	return out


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


static func _displace(path: PackedVector2Array, side: float) -> PackedVector2Array:
	if absf(side) < 0.001:
		return path.duplicate()
	if path.size() < 2:
		return PackedVector2Array([path[0] + Vector2(0, side)])
	var out := PackedVector2Array()
	var closed := TerrainLine.closes(path)
	for i in path.size():
		var before := path[-2] if closed and i == 0 else path[maxi(i - 1, 0)]
		var afterwards := path[1] if closed and i == path.size() - 1 else path[mini(i + 1, path.size() - 1)]
		var direction := (afterwards - before).normalized()
		out.append(path[i] + direction.orthogonal() * side)
	return out

#endregion
