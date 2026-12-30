@tool
@icon("icons/terrain.svg")
class_name TerrainWorld
extends Node3D
## Terrain for 3D role-playing games and open worlds. Click it in the editor and paint with the brushes on the left.
##
## Useful in the game: height_at(), is_tall_grass(), ground_at() and the signals for tall grass.

signal tall_grass_entered
signal tall_grass_exited
## Emitted after every meter the player covers in tall grass. Handy for sounds or events.
signal tall_grass_step
## The player has ended up in the water, e.g. by surfing or jumping in.
signal water_entered
signal water_exited
## The player has come closer to water than set under Nearby Water. "pos" is the place where it is closest. Handy for starting a
## sound there.
signal water_range_entered(source: WaterSource, pos: Vector3)
## The player is farther away again.
signal water_range_exited(source: WaterSource)
## The grid size was changed.
signal grid_changed
## The ground shader was changed.
signal ground_shader_changed

enum WaterSource { RIVER, SEA, WATERFALL } ## See water_range_entered and nearest_water().

const Template := preload("terrain_template.gd")
const Water := preload("terrain_water.gd")
const Waterfalls := preload("terrain_waterfalls.gd")
const Objects := preload("terrain_objects.gd")
const Foliage := preload("terrain_foliage.gd")
const Decals := preload("terrain_decals.gd")
const Relief := preload("terrain_relief.gd")
const Waves := preload("terrain_waves.gd")
const Sea := preload("terrain_sea.gd")
const Occluder := preload("terrain_occluder.gd")
const Nearby := preload("terrain_nearby.gd")
const Curbs := preload("terrain_curbs.gd")
const SHADER := preload("shader/terrain.gdshader")
const GRASS_SHADER := preload("shader/grass.gdshader")
## Included textures in the order of TerrainData.Ground, along with their tile size in meters.
const GROUND_TEXTURES: Array[Texture2D] = [preload("grounds/meadow.res"), preload("grounds/dirt.res"), preload("grounds/sand.res"), preload("grounds/rock.res"), preload("grounds/forest_floor.res"), preload("grounds/paving.res"), preload("grounds/asphalt.res"), preload("grounds/gravel.res")]
const GROUND_TILES: Array[float] = [5.0, 4.0, 4.0, TerrainAppearance.SLOPE_TILE, 4.0, 2.4, 4.0, 2.4]
## This is how deep their relief reaches, in meters.
const GROUND_DEPTHS: Array[float] = [0.025, 0.02, 0.022, 0.30, 0.035, 0.04, 0.008, 0.035]
const CUSTOM_DEPTH := 0.03
## The ground shader can have this many slots. The smallest version that is enough for the map is used.
const SLOT_NUMBERS: Array[int] = [8, 10, 12, 16, 24]
const STACK_RIMS: Array[int] = [512, 1024] ## Edge length of the images in a stack, small as long as none of them is larger.
const SLOTS := TerrainAppearance.IS_FIXED + TerrainData.CUSTOM_SLOTS ## All grounds that a map can have.
const ALL_CURBS: PackedByteArray = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31] ## All that a map can have.
const SINGLE := 16 ## The shader binds this many ground textures individually at full resolution.
## Average color of these textures, measured by tools/build_grounds.gd.
const AVERAGE: Array[Color] = [Color(0.47, 0.70, 0.30), Color(0.77, 0.64, 0.47), Color(0.90, 0.82, 0.65), Color(0.54, 0.50, 0.45), Color(0.36, 0.39, 0.21), Color(0.72, 0.67, 0.56), Color(0.43, 0.43, 0.45), Color(0.63, 0.58, 0.49)]
const GRID: Array[int] = [8, 16, 32] ## Selectable edge lengths of a block in meters.
const CELL := TerrainData.CELL
const REMOTE_FROM := 70.0 ## From here on a coarser grid is drawn. By then the fine one has already blended into it.
const REMOTE_FROM_FAST := 35.0 ## The same with the fast ground shader. On phones, many triangles cost more than pixels in the distance.
const APRON := 1.0
const BLADES_PER_MODEL := 7 ## The model of a grass tuft has this many blades.
const NO_WATER := TerrainData.NO_WATER
## The map. Automatically stored as its own file when the scene is saved.
@export var data: TerrainData: set = _set_data
## Colors and textures. Empty means default appearance.
@export var appearance: TerrainAppearance: set = _set_appearance
## The player character. Makes grass bend aside and triggers the signals for tall grass.
@export var player: Node3D: set = _set_player
@export_group("Water")
## Rivers carry the player character along once it stands in them deeper than its knees. It must be a CharacterBody3D for this.
@export var current_pushes := true
## Rings and wakes around the player character and everything with a TerrainFloater.
@export var waves := true
@export_group("Sea", "sea_")
## This is how high the waves on the sea get. They run up the beach and back again. 0 keeps the sea still. Maps that
## border each other need the same three values.
@export_range(0.0, 1.5, 0.05, "suffix:m") var sea_wave_height := 0.35: set = _set_wave_height
## From one wave crest to the next.
@export_range(4.0, 30.0, 0.5, "suffix:m") var sea_wave_spacing := 9.0: set = _set_wave_spacing
## This is how fast they run toward the shore.
@export_range(0.3, 6.0, 0.1, "suffix:m/s") var sea_tempo := 2.2
@export_group("Waterfall")
@export var waterfall_mist := true: set = _set_mist
## How thick the falling water is. 1 matches the depth and current of the river.
@export_range(0.3, 3.0, 0.05, "suffix:×") var waterfall_thickness := 1.0: set = _set_fall_thickness
## Boulders at the edge, sides and foot. They cover the gaps between cliff and water.
@export var waterfall_rocks := true: set = _set_rocks
@export_range(0.4, 2.5, 0.05, "suffix:×") var rocks_size := 1.0: set = _set_rock_size
## Each waterfall rolls its own rocks at random. If you don't like them, try another number.
@export_range(0, 999, 1) var rocks_randomness := 0: set = _set_rock_randomness
## Custom models instead of the built-in boulders. They are randomly mixed, rotated and scaled to fit.
@export var custom_rocks: Array[PackedScene] = []: set = _set_custom_rocks
@export_group("Nearby Water")
## From this far away on, water_range_entered reports a river. 0 switches it off.
@export_range(0.0, 300.0, 1.0, "or_greater", "suffix:m") var river_distance := 25.0
## The same for the shore of the sea.
@export_range(0.0, 300.0, 1.0, "or_greater", "suffix:m") var sea_distance := 60.0
## The same for waterfalls.
@export_range(0.0, 300.0, 1.0, "or_greater", "suffix:m") var waterfall_distance := 40.0
@export_group("Performance")
## Fast draws the ground a bit more simply, without parallax and with at most two grounds per pixel. Phones cannot run the
## full version smoothly. Automatic uses the fast one on Android and iOS, otherwise the full one.
@export_enum("Automatic", "Full", "Fast") var ground_shader := 0: set = _set_ground_shader
## Only with the fast ground shader: the sky's light is calculated once for the ground and not per pixel.
## If the sky changes, for instance over the course of a day, the ground uses the exact calculation again for as long as that lasts.
@export var sky_light_fixed := true: set = _set_sky_light_fixed
## Normal maps on the ground.
@export var relief := true: set = _set_relief
## Spatial depth of stones and joints up close. Needs the relief.
@export var parallax := true: set = _set_parallax
@export_range(3.0, 60.0, 1.0, "suffix:m") var parallax_range := 18.0: set = _set_parallax_range
@export_range(10.0, 300.0, 1.0, "suffix:m") var grass_view_distance := 80.0: set = _set_grass_view_distance
@export var grass_shadow := false: set = _set_grass_shadow
## How long placed models keep their details in the distance. 0.5 simplifies them at half the distance already.
@export_range(0.1, 4.0, 0.05, "suffix:×") var model_details := 1.0: set = _set_model_details
## How softly one level blends into the next, as a fraction of the distance. 0 switches hard and saves some performance.
@export_range(0.0, 0.8, 0.05) var soft_transition := 0.3: set = _set_soft_transition
## Edge length of the grid blocks the terrain is built from. Smaller ones can be hidden more precisely but need
## more draw calls. This changes nothing about the map itself.
@export_enum("8 m:8", "16 m:16", "32 m:32") var grid_size := 32: set = _set_grid_size
## In the game, does not draw what lies completely behind hills and cliffs, including characters and buildings (occlusion culling).
## Worth it on mountainous maps and costs some CPU. Leave off for caves and cellars below the terrain.
@export var hills_occlude := false: set = _set_hills_occlude
@export_group("Collision")
## Stops the player character at the shore. Turn off in the game for surfing.
@export var water_blocks := true: set = _set_water_blocks
@export_flags_3d_physics var collision_layer := 1: set = _set_layer
@export_flags_3d_physics var collision_mask := 1: set = _set_mask

var _material: ShaderMaterial
var _edge_material: ShaderMaterial ## The same ground, but it can also draw hard edges, curbs and walls. Only for the parts from terrain_curbs.gd.
var _shared_material: ShaderMaterial ## The same for the few spots where two different roads come close to each other.
var _grass_material: ShaderMaterial
var _shape_preview: MeshInstance3D ## Editor only, see show_shape().
var _object_preview: Node3D ## Likewise, see show_object().
var _texture_h: ImageTexture
var _texture_a: ImageTexture
var _texture_b: ImageTexture
var _slots := PackedInt32Array(range(8)) ## Slot in the shader -> number of the ground.
var _has_edges := false ## Do blocks have parts of their own because of a hard edge? Stays that way, so that everything also finds its way back.
var _has_raised_curbs := false ## Stays that way, so that everything also finds its way back once the last one is gone.
var _has_walls := false ## The same for ponds with vertical walls.
var _curbs_open := false ## The curbs have changed, but the meshes of the blocks have not yet.
var _curbs_moved := false ## The same for whatever stands on the ground.
var _curbs_shown := PackedByteArray() ## The same for data.curb_slots.
var _surfaces_shown := PackedByteArray() ## data.ground_slots as the shader knows them.
var _custom_groups := 0 ## Bit 0: grounds 8 to 11 are painted, bit 1: 12 to 15 and so on.
var _texture_more: Texture2DArray ## ground_c to ground_f.
var _texture_slope: ImageTexture
var _texture_curb: ImageTexture
var _sent := {} ## What the textures with the grounds hold right now, see _must_send().
var _curb_used := PackedByteArray()
var _slopes_shown := false ## Are there slopes with a texture of their own or painted ones? Otherwise only hard edges need _texture_slope.
var _hard_edges := false ## Are there roads with a hard edge? Then _texture_slope holds them as well.
var _slope_used := PackedByteArray() ## Painted values from data.slope_kind that occur on the map.
var _tiles: Array[MeshInstance3D] = [] ## Per block, first the fine grid, then the coarse one.
var _grass: Array[MultiMeshInstance3D] = []
## For the app on the tablet: all grounds and slope textures are ready from the start, not just those of the map. Otherwise
## the shader would have to be recompiled in the middle of painting as soon as another one is added.
var everything_ready := false
var supply := {} ## Plus models already taken apart: scene -> template. Several maps may share one.
var sea_later := false ## For the editor on the tablet: after a stroke, the waves only follow with catch_up_sea().
var sea_in_background := OS.has_feature("threads") ## Otherwise it goes step by step, for instance in the browser.
var _water := Water.new()
var _falls := Waterfalls.new()
var _nearby := Nearby.new()
var _objects := Objects.new()
var _foliage: Foliage
var _grass_models: Foliage ## Supplies meshes and materials of the grass models, draws nothing itself.
var _decal: Decals
var _occluder: Occluder ## Only in the game and only with hills_occlude.
var _texture_tint: ImageTexture
var remember_hittable := Engine.is_editor_hint() ## Only needed for applying decals, not in the game.
var only_draw := false ## For the editor on the tablet: without collision, movement barriers and decals, which nobody needs there.
var _texture_outline: ImageTexture
var _body: StaticBody3D
var _shape: CollisionShape3D
var _is_ready := false
var _sky_fixed := false ## Is the ground currently calculating with fixed sky light?
var _sky_state := 0 ## Fingerprint of the sky, see _check_sky().
var _sky_rest := 0 ## It was unchanged this many times in a row.
var _sky_clock := 0.0
var _sketch := 3 ## The start takes this many more frames, see _draw_before().
var _type_open := false
var _foliage_open := false
var _grass_open := false
var _in_grass := false
var _in_water := false
var _grass_removed := 0.0
var _last_pos := Vector3.INF

static var _lattice := {} ## Grid size -> fine and coarse grid.
static var _grass_mesh: ArrayMesh
static var _noise: ImageTexture
static var _averages := {}
static var remember_relief := Engine.is_editor_hint() ## Save calculated reliefs in the appearance.
static var _relief_layer_count := {} ## Combination of images -> Texture2DArray
static var _ground_shader := {} ## [slots, with painted slope textures, fast] -> shader
static var _stack := {} ## Combination of ground or slope textures -> Texture2DArray
func _init() -> void:
	_nearby.terrain = self
	for part: Node3D in [_water, _falls, _objects]:
		part.set(&"terrain", self)
		add_child(part, false, INTERNAL_MODE_BACK)


func _ready() -> void:
	if data == null:
		data = TerrainData.create_new()
		# In the editor, new maps adopt the project's shared appearance.
		if Engine.is_editor_hint() and appearance == null and ResourceLoader.exists(TerrainAppearance.SHARED):
			appearance = load(TerrainAppearance.SHARED)
	add_to_group(&"terrain_world")
	set_process(not Engine.is_editor_hint())
	_is_ready = true
	rebuild()
	_water.check_sea_at_borders.call_deferred()
	_set_player(player)
	set_notify_transform(true)
	if not Engine.is_editor_hint():
		_search_player.call_deferred()


## Without an assigned character, the first node in the group "player" is used.
func _search_player() -> void:
	if player == null and is_inside_tree():
		player = get_tree().get_first_node_in_group(&"player") as Node3D


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _material:
		_set_offset()
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		_save_map()


func _set_offset() -> void:
	var pos := global_position
	set_ground(&"to_map", global_transform.affine_inverse())
	set_ground(&"offset", Vector2(pos.x, pos.z) - Vector2.ONE * data.size * 0.5)


#region Queries for the game

func _local(world: Vector3) -> Vector2:
	var p := to_local(world)
	return Vector2(p.x, p.z)


## Height of the ground at this spot in world coordinates.
func height_at(world: Vector3) -> float:
	var p := _local(world)
	return to_global(Vector3(p.x, data.standing_height(p), p.y)).y


## Is there tall grass at this spot?
func is_tall_grass(world: Vector3) -> bool:
	return data.grass_height_at(_local(world)) >= TerrainData.TALL_GRASS_FROM


## Height of the grass at this spot in meters, 0 without grass.
func grass_height_at(world: Vector3) -> float:
	return data.grass_height_at(_local(world))


## Name of the ground, e.g. for footstep sounds: Meadow, Dirt, Sand, Rock, Forest floor, Paving, Asphalt, Gravel, Water
## or the name of a custom ground.
func ground_at(world: Vector3) -> StringName:
	if is_water(world):
		return &"Water"
	var ground := data.ground_at(_local(world))
	if ground >= TerrainAppearance.IS_FIXED:
		var type := appearance.custom_entry(data.surface_of(ground)) if appearance else null
		return StringName(type.name) if type else &"Meadow"
	return TerrainData.GROUND_NAMES[ground]


## Name of the rock texture at this spot, e.g. Rock face or Slate, even if meadow is currently growing here.
func rock_at(world: Vector3) -> StringName:
	var a := appearance if appearance else TerrainAppearance.new()
	var kind := data.slope_kind_at(_local(world))
	return StringName(a.slope_name(kind if kind >= 0 and kind in a.slopes() else a.default_slope))


## Is there water at this spot?
func is_water(world: Vector3) -> bool:
	return data.water_at(_local(world)) > NO_WATER


## Where the nearest river, the shore of the sea or the nearest waterfall is, INF if it is farther away than set under Nearby Water.
## Handy for letting a sound move along with the player.
func nearest_water(source: WaterSource, world: Vector3) -> Vector3:
	var place := _nearby.nearest(source, _local(world))
	return to_global(place) if place.is_finite() else place


## Kind of water: River, Lake, Sea, Pond or empty on land. Handy for fishing or surfing.
func water_kind_at(world: Vector3) -> StringName:
	var kind := data.water_kind_at(_local(world))
	return [&"River", &"Lake", &"Sea", &"Pond"][mini(kind, TerrainData.WaterKind.POND)] if kind >= 0 else &""


## Water depth in meters, 0 on land. Without the waves of the sea.
func water_depth_at(world: Vector3) -> float:
	return water_height_at(world, false) - height_at(world)


## Height of the water level in world coordinates. Without water, the height of the ground. On the sea it goes up and down with the waves;
## with "with_waves" false it stays calm.
func water_height_at(world: Vector3, with_waves := true) -> float:
	var p := _local(world)
	var h := data.water_at(p)
	if h <= NO_WATER:
		return height_at(world)
	return to_global(Vector3(p.x, h + (sea_wave_at(world) if with_waves else 0.0), p.y)).y


## How far the sea is currently above or below its calm level here, in meters. 0 on rivers, lakes and on land.
func sea_wave_at(world: Vector3) -> float:
	if _water._sea == null or sea_wave_height <= 0.0:
		return 0.0
	var p := _local(world)
	if data.water_kind_at(p) != TerrainData.WaterKind.SEA:
		return 0.0
	var values: Vector4 = _water._sea.values_at(p)
	return Sea.wave(Vector2(world.x, world.z), values.x, _water.sea_beat(), sea_wave_height, sea_wave_spacing) * values.y


## Current in meters per second and world direction, zero on land and in still water. For your own characters:
## velocity += terrain.current_at(pos), or move the position directly with it.
func current_at(world: Vector3) -> Vector3:
	var p := _local(world)
	var h := data.water_at(p)
	if h == NO_WATER:
		return Vector3.ZERO
	var v := data.current_at(p)
	for f in _falls.list:
		v = _falls.current_at(f, p, h, v)
	return global_basis.orthonormalized() * Vector3(v.x, 0, v.y)


## Places a ring wave on the water, e.g. for a fishing hook or a thrown stone. "strength" from 0 to 1.5.
func make_wave(world: Vector3, strength := 0.8) -> void:
	if waves and is_water(world):
		var v := current_at(world)
		Waves.ring(Vector3(world.x, water_height_at(world, false), world.z), strength, Vector2(v.x, v.z))


## Makes a node leave waves in the water. Call every physics step. "bottom" is its lowest point.
func make_trace(who: Node3D, bottom := INF) -> void:
	var pos := who.global_position
	if not waves or not is_water(pos):
		return
	var mirror := water_height_at(pos)
	bottom = minf(bottom, pos.y)
	if bottom > mirror - 0.05 or bottom < mirror - 2.5:
		return # Above the surface or far below it.
	var v := current_at(pos)
	Waves.trace(who.get_instance_id(), Vector3(pos.x, water_height_at(pos, false), pos.z), bottom, Vector2(v.x, v.z))


## The map below this position if there are several in the scene. Otherwise null.
static func map_at(who: Node, world: Vector3) -> TerrainWorld:
	for map: TerrainWorld in who.get_tree().get_nodes_in_group(&"terrain_world"):
		if map.is_on_map(world):
			return map
	return null


func _custom_bodies() -> Array[RID]:
	var out: Array[RID] = []
	for k: StaticBody3D in [_body, _water.walls, _falls.rock_body]:
		if k:
			out.append(k.get_rid())
	return out


func is_on_map(world: Vector3) -> bool:
	return data.is_on_map(_local(world))


func _process(delta: float) -> void:
	Waves.further(delta)
	Waves.apply_settings(_water.material)
	if _water._sea:
		_water.material.set_shader_parameter(&"sea_beat", _water.sea_beat())
		if _water.dampness:
			set_ground(&"sea_beat", _water.sea_beat())
	if Engine.is_editor_hint():
		return
	if sky_light_fixed and _material and not Engine.is_editor_hint() and is_fast():
		_sky_clock -= delta
		if _sky_clock <= 0.0:
			_sky_clock = 0.5
			_check_sky()
	if _sketch > 0:
		_draw_before()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	var pos := player.global_position
	_grass_material.set_shader_parameter(&"player", pos)
	_nearby.check(_local(pos), delta)
	# On bridges or in a jump high above the grass it does not count.
	var inside := is_tall_grass(pos) and absf(pos.y - height_at(pos)) < 1.5
	if inside != _in_grass:
		_in_grass = inside
		_grass_removed = 0.0
		if inside:
			tall_grass_entered.emit()
		else:
			tall_grass_exited.emit()
	elif inside:
		_grass_removed += Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length()
		if _grass_removed >= 1.0:
			_grass_removed = fmod(_grass_removed, 1.0)
			tall_grass_step.emit()
	# On a jetty you stand above the water, not in it.
	# In the sea the calm level counts as well, otherwise you would go in and out with every wave.
	var mirror := maxf(water_height_at(pos), water_height_at(pos, false))
	var wet := is_water(pos) and pos.y < mirror - 0.05
	if wet:
		make_trace(player)
		if current_pushes and player is CharacterBody3D:
			# In shallow water you stand firm; chest-deep, it carries you along completely.
			var hold_on := smoothstep(Water.WADING, 1.2, mirror - pos.y)
			var thrust := current_at(pos) * hold_on * delta
			for attempt in 3: # Slide along shores and stones instead of getting stuck.
				if thrust.length_squared() < 0.0000001:
					break
				var shove := (player as CharacterBody3D).move_and_collide(thrust)
				if shove == null:
					break
				thrust = shove.get_remainder().slide(shove.get_normal())
	if wet != _in_water:
		_in_water = wet
		if wet:
			water_entered.emit()
		else:
			water_exited.emit()
	_last_pos = pos


#endregion

#region Settings

func _set_data(value: TerrainData) -> void:
	data = value
	if _is_ready:
		if data == null:
			data = TerrainData.create_new()
		rebuild()
	update_configuration_warnings()


func _set_appearance(value: TerrainAppearance) -> void:
	if appearance and appearance.changed.is_connected(_refresh_appearance):
		appearance.changed.disconnect(_refresh_appearance)
	appearance = value
	if appearance:
		appearance.changed.connect(_refresh_appearance)
	_refresh_appearance()


func _set_player(value: Node3D) -> void:
	player = value
	set_physics_process(value != null and not Engine.is_editor_hint())


func _set_ground_shader(value: int) -> void:
	ground_shader = value
	_refresh_appearance()
	if _material:
		_apply_far_distance()
		if not Engine.is_editor_hint():
			_decal.rebuild() # With the fast version they are surfaces instead of decals.
	ground_shader_changed.emit()


func _set_sky_light_fixed(value: bool) -> void:
	sky_light_fixed = value
	_sky_state = 0
	if not value and _sky_fixed:
		_sky_fixed = false
		_choose_shader()


func _set_relief(value: bool) -> void:
	relief = value
	_refresh_appearance()


func _set_parallax(value: bool) -> void:
	parallax = value
	_refresh_appearance()


func _set_parallax_range(value: float) -> void:
	parallax_range = value
	_refresh_appearance()


func _set_grass_view_distance(value: float) -> void:
	grass_view_distance = value
	if _grass_material:
		_grass_material.set_shader_parameter(&"view_distance", value)
	if _grass_models:
		_grass_models.apply_view_distance(value)
	for g in _grass:
		for m: GeometryInstance3D in [g] + g.get_children():
			m.visibility_range_end = value + grid_size * 0.75


func _set_grass_shadow(value: bool) -> void:
	grass_shadow = value
	for g in _grass:
		for m: GeometryInstance3D in [g] + g.get_children():
			m.cast_shadow = _shadow(value)


func _set_model_details(value: float) -> void:
	model_details = value
	_apply_fades()


func _set_soft_transition(value: float) -> void:
	var conversion := (value > 0.0) != (soft_transition > 0.0)
	soft_transition = value
	if conversion and _is_ready:
		_build_all_objects()
		_falls.build()
	else:
		_apply_fades()


func _apply_fades() -> void:
	for v: Template in _objects.templates.values():
		v.apply_fades(model_details, soft_transition)
	for m: ShaderMaterial in _falls.rock_fades.values():
		m.set_shader_parameter(&"fade_details", model_details)
		m.set_shader_parameter(&"fade_width", soft_transition)
	for block: Node in _objects.nodes + [_falls]:
		if block:
			for m in block.get_children():
				if m is MeshInstance3D or m is MultiMeshInstance3D:
					m.lod_bias = model_details
					for step_height in m.get_children():
						_limit_step(step_height)


## Attaches the LOD levels as children. The original then only casts the shadow.
## Each level: { of, until, mesh }. "build" turns it into the node.
func _append_steps(original: GeometryInstance3D, tiers: Array, visibility: float, build: Callable) -> void:
	if soft_transition <= 0.0 or tiers.is_empty() or (tiers.size() == 1 and visibility <= 0.0):
		return
	original.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var perimeter := original.get_aabb().size.length() * 0.5
	for s: Dictionary in tiers:
		var step_height: GeometryInstance3D = build.call(s)
		step_height.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		step_height.layers = original.layers
		step_height.lod_bias = 1000.0 # It is already the right level.
		step_height.set_meta(&"step_height", [s.of, s.until, visibility, perimeter])
		_limit_step(step_height)
		original.add_child(step_height)


## Godot measures to the center of the block, the shader to each pixel. So it is drawn as long as any pixel could be visible.
func _limit_step(step_height: GeometryInstance3D) -> void:
	var w: Array = step_height.get_meta(&"step_height")
	step_height.visibility_range_begin = maxf(w[0] * model_details * (1.0 - soft_transition) - w[3], 0.0)
	var end_point := INF
	if w[1] > 0.0:
		end_point = w[1] * model_details
	if w[2] > 0.0:
		end_point = minf(end_point, w[2])
	step_height.visibility_range_end = end_point + w[3] if end_point < INF else 0.0


func _set_grid_size(value: int) -> void:
	# Anything can come from code; the next allowed size is used.
	var create_new := GRID[0]
	for r in GRID:
		if absi(r - value) < absi(create_new - value):
			create_new = r
	if create_new == grid_size:
		return
	grid_size = create_new
	if _is_ready:
		rebuild()
	grid_changed.emit()


func _set_hills_occlude(value: bool) -> void:
	hills_occlude = value
	if _is_ready:
		_build_occluder()


func _build_occluder(region := Rect2i()) -> void:
	if Engine.is_editor_hint():
		return
	if not hills_occlude:
		if _occluder:
			remove_child(_occluder)
			_occluder.queue_free()
			_occluder = null
		_toggle_culling()
		return
	if _occluder == null:
		_occluder = Occluder.new()
		add_child(_occluder, false, INTERNAL_MODE_BACK)
	_occluder.build(data, region)
	_toggle_culling()


## Godot only checks occlusion if the viewport asks for it. Without a terrain that needs it, the project setting applies again.
func _toggle_culling(without_me := false) -> void:
	if not is_inside_tree() or Engine.is_editor_hint():
		return
	var image := get_viewport()
	image.use_occlusion_culling = ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false) \
			or get_tree().get_nodes_in_group(&"terrain_world").any(func(t: TerrainWorld) -> bool: return t.hills_occlude and t.get_viewport() == image and not (without_me and t == self))


func _set_water_blocks(value: bool) -> void:
	water_blocks = value
	if _water.walls:
		for shape: CollisionShape3D in _water.walls.get_children():
			shape.set_deferred(&"disabled", not value)


func _set_layer(value: int) -> void:
	collision_layer = value
	_refresh_layers_mask()


func _set_mask(value: int) -> void:
	collision_mask = value
	_refresh_layers_mask()


func _refresh_layers_mask() -> void:
	for k: StaticBody3D in find_children("*", "StaticBody3D", true, false):
		if k.owner == null and k.has_meta(&"terrain_world"):
			k.collision_layer = collision_layer
			k.collision_mask = collision_mask


func _shadow(on: bool) -> GeometryInstance3D.ShadowCastingSetting:
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _refresh_appearance() -> void:
	if _material == null:
		return
	var a := appearance if appearance else TerrainAppearance.new()
	if everything_ready:
		_slope_used = _all_slopes(a)
		_curb_used = ALL_CURBS
	var colors := PackedColorArray()
	var textures: Array = []
	var sizes := PackedFloat32Array()
	var with_texture := PackedInt32Array()
	var loose := PackedInt32Array()
	var slots := PackedInt32Array()
	slots.resize(SLOTS)
	var factors := PackedVector3Array()
	_slots = PackedInt32Array(range(TerrainAppearance.IS_FIXED) + _custom_slots(a))
	for slot in SLOTS:
		var i := data.surface_of(_slots[slot]) if slot < _slots.size() else 0
		var there := slot < TerrainAppearance.IS_FIXED or a.custom_entry(i) != null
		var custom_items: Texture2D = a.read(i, &"texture_image") if there else null
		var t := custom_items if custom_items else (GROUND_TEXTURES[i] if there and i < TerrainAppearance.IS_FIXED else null)
		var color: Color = a.read(i, &"color") if there else Color.WHITE
		var factor := Vector3.ONE
		if custom_items:
			color = _middle_color(t) if data.tint else color
		elif t:
			# The color in the inspector recolors the included texture.
			var actual := AVERAGE[i].srgb_to_linear()
			var target_value := color.srgb_to_linear()
			factor = Vector3(target_value.r / actual.r, target_value.g / actual.g, target_value.b / actual.b)
		if there and slot < _slots.size():
			slots[_slots[slot]] = slot
		textures.append(t)
		with_texture.append(int(t != null))
		colors.append(color)
		factors.append(factor)
		sizes.append(maxf(a.read(i, &"size"), 0.1) if custom_items else (GROUND_TILES[i] if t else 1.0))
		loose.append(int(there and a.read(i, &"loose")))
	set_ground(&"factors", factors)
	var slopes := _apply_slopes(a, textures)
	_apply_relief(a, slopes)
	set_ground(&"slots", slots)
	_choose_shader()
	set_ground(&"colors", colors)
	if not _stacks():
		set_ground(&"textures", textures.slice(0, SINGLE).map(_awake))
	set_ground(&"with_texture", with_texture)
	set_ground(&"texture_sizes", sizes)
	set_ground(&"loose", loose)
	# At 90 degrees the limit is below zero, then rock never appears.
	set_ground(&"rock_from", cos(deg_to_rad(a.rock_from_angle)) if a.rock_from_angle < 90.0 else -1.0)
	_grass_material.set_shader_parameter(&"color", a.tall_grass)
	for m: ShaderMaterial in [_falls.rock_material] + _falls.rock_fades.values():
		m.set_shader_parameter(&"color", colors[TerrainData.Ground.ROCK] if slopes[0].kind == 0 else slopes[0].color)
		m.set_shader_parameter(&"moss", colors[TerrainData.Ground.MEADOW])
	for material: ShaderMaterial in [_water.material, _falls.material]:
		material.set_shader_parameter(&"color_flat", a.water_flat)
		material.set_shader_parameter(&"color_deep", a.water_deep)
	_water.material.set_shader_parameter(&"color_deep_sea", a.water_deep_sea)


## The texture itself instead of its packed form, for the shader that does not read from stacks.
static func _awake(t: Texture2D) -> Texture2D:
	if t == null or not t.has_meta(&"packed"):
		return t
	if not t.has_meta(&"awake"):
		var image := Relief.pixels_of(t)
		if image:
			image.generate_mipmaps()
		t.set_meta(&"awake", ImageTexture.create_from_image(image) if image else null)
	return t.get_meta(&"awake")


## The custom grounds of the map that get a slot in the shader. With everything_ready also free ones, so that another surface does not
## need another shader.
func _custom_slots(a: TerrainAppearance) -> Array:
	var all := range(TerrainAppearance.IS_FIXED, SLOTS)
	var out := all.filter(func(i: int) -> bool: return data.surface_of(i) >= TerrainAppearance.IS_FIXED and a.custom_entry(data.surface_of(i)) != null)
	if not everything_ready:
		return out.filter(func(i: int) -> bool: return _custom_groups & (1 << (i / 4 - 2)))
	for i: int in all:
		if out.size() < a.grounds().size() - TerrainAppearance.IS_FIXED and i not in out:
			out.append(i)
	out.sort()
	return out


func _choose_shader() -> void:
	var slots := SLOT_NUMBERS[SLOT_NUMBERS.find_custom(func(amount: int) -> bool: return amount >= _slots.size())]
	# On the tablet every new shader stalls the browser. That is why the tinting is included there from the start.
	var steps := _has_walls or _has_raised_curbs
	var at_edges := _get_shader(slots, _texture_slope != null or everything_ready, is_fast(), _texture_tint != null or only_draw, _sky_fixed, _water.dampness != null, only_draw, _hard_edges or only_draw, steps or only_draw, not _curb_used.is_empty() or only_draw)
	var shader := at_edges
	var at_shared := at_edges
	if (_hard_edges or steps) and not only_draw and not Engine.is_editor_hint(): # While painting it would only take time to keep them apart.
		shader = _get_shader(slots, _slopes_shown, is_fast(), _texture_tint != null, _sky_fixed, _water.dampness != null, false, false, false)
		at_edges = _get_shader(slots, _texture_slope != null or everything_ready, is_fast(), _texture_tint != null, _sky_fixed, _water.dampness != null, false, _hard_edges, steps, not _curb_used.is_empty(), false)
	for list: Array in [[_material, shader], [_edge_material, at_edges], [_shared_material, at_shared]]:
		if list[0].shader != list[1]:
			list[0].shader = list[1]


## Sets a value of the ground, for the parts at hard edges as well.
func set_ground(what: StringName, value: Variant) -> void:
	for material in [_material, _edge_material, _shared_material]:
		material.set_shader_parameter(what, value)


## From where the coarse grid is drawn.
func _remote_from() -> float:
	return REMOTE_FROM_FAST if is_fast() else REMOTE_FROM


func _apply_far_distance() -> void:
	set_ground(&"coarse_from", _remote_from() * 0.6)
	set_ground(&"coarse_beyond", _remote_from())
	for i in _tiles.size() / 2:
		_separate_lattice(i)


## It only switches once every point of the block is far enough away to be fully blended already.
func _separate_lattice(i: int) -> void:
	var dist := _remote_from() + _tiles[i * 2].custom_aabb.size.length() * 0.5
	var stays_fine := _tiles[i * 2].mesh.has_meta(&"stays_fine")
	_tiles[i * 2].visibility_range_end = 0.0 if stays_fine else dist
	_tiles[i * 2 + 1].visibility_range_begin = dist
	_tiles[i * 2 + 1].visible = not stays_fine


## Measures the light of the sky once it has stayed the same for a while. If it moves, the exact calculation applies again.
func _check_sky() -> void:
	var surroundings := _get_surroundings()
	var state := _sky_features(surroundings)
	if state != _sky_state:
		# At the start it is considered calm. That way the GPU compiles the right shader right away and does not hang shortly after.
		_sky_rest = 1 if _sky_state == 0 else 0
		_sky_state = state
		if _sky_rest == 1 and _measure_sky(surroundings):
			_sky_rest = 2
			_sky_fixed = true
			_choose_shader()
			if _sketch > 0: # Before the first frame the sky is still black. _draw_before() measures again in a moment.
				set_ground(&"sky_top", Vector3.ONE * 0.4)
				set_ground(&"sky_side", Vector3.ONE * 0.4)
		elif _sky_fixed:
			_sky_fixed = false
			_choose_shader()
	elif not _sky_fixed and _sky_rest < 2:
		_sky_rest += 1
		if _sky_rest == 2 and _measure_sky(surroundings):
			_sky_fixed = true
			_choose_shader()


## Draws everything for two frames at the start: what lies outside the view, hidden grid blocks, distant LOD levels and
## every kind of plant. Each material is compiled when first drawn, which takes up to 0.2 s on phones and should
## happen while loading, not when looking around. The nodes themselves stay unchanged.
func _draw_before() -> void:
	_sketch -= 1
	if _sketch < 2 and _sky_fixed and not _measure_sky(_get_surroundings()):
		_sky_fixed = false
		_choose_shader()
	if _sketch == 1 or not _has_graphics_device():
		return
	var everything := _sketch == 2
	if _foliage:
		_foliage.show_pattern(everything)
	for n: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		var rid := n.get_instance()
		RenderingServer.instance_set_extra_visibility_margin(rid, 16384.0 if everything else n.extra_cull_margin)
		RenderingServer.instance_set_visible(rid, everything or n.is_visible_in_tree())
		if everything:
			RenderingServer.instance_geometry_set_visibility_range(rid, 0.0, 0.0, 0.0, 0.0, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
		else:
			RenderingServer.instance_geometry_set_visibility_range(rid, n.visibility_range_begin, n.visibility_range_end, n.visibility_range_begin_margin, n.visibility_range_end_margin, n.visibility_range_fade_mode as int)


func _get_surroundings() -> Environment:
	var camera := get_viewport().get_camera_3d()
	if camera and camera.environment:
		return camera.environment
	var world := get_world_3d()
	return world.environment if world.environment else world.fallback_environment


static func _sky_features(surroundings: Environment) -> int:
	if surroundings == null:
		return 1
	var values := [surroundings.get_rid(), surroundings.background_mode, surroundings.background_color, surroundings.background_energy_multiplier,
			surroundings.ambient_light_source, surroundings.ambient_light_color, surroundings.ambient_light_energy, surroundings.ambient_light_sky_contribution]
	var sky := surroundings.sky.sky_material if surroundings.sky else null
	if sky:
		for e in sky.get_property_list():
			if e.usage & PROPERTY_USAGE_STORAGE:
				var value: Variant = sky.get(e.name)
				values.append(value.get_instance_id() if value is Object else value)
	return hash(values)


## Does Godot draw with Vulkan or similar instead of OpenGL? In the browser even the query for this is missing. If it were
## hard-coded here, this script could not be loaded there at all.
static func _has_graphics_device() -> bool:
	return RenderingServer.has_method(&"get_rendering_device") and RenderingServer.call(&"get_rendering_device") != null


## Determines how brightly and in which color the sky lights level ground and vertical walls. False if that is not possible.
func _measure_sky(surroundings: Environment) -> bool:
	if surroundings == null or not _has_graphics_device():
		return false
	# Other skies depend on the sun or the time.
	var sky := surroundings.sky.sky_material if surroundings.sky else null
	if sky and not (sky is ProceduralSkyMaterial or sky is PanoramaSkyMaterial):
		return false
	# Baked light and reflection probes bring their own ambient light.
	for kind: String in ["ReflectionProbe", "LightmapGI"]:
		if get_tree().root.find_children("*", kind, true, false):
			return false
	var image := RenderingServer.environment_bake_panorama(surroundings.get_rid(), true, Vector2i(32, 16))
	if image == null or image.is_empty():
		return false
	# The top row looks straight up, the two middle ones toward the horizon.
	var top := Vector3.ZERO
	var side := Vector3.ZERO
	for x in 32:
		var o := image.get_pixel(x, 0)
		top += Vector3(o.r, o.g, o.b) / 32.0
		for y: int in [7, 8]:
			var s := image.get_pixel(x, y)
			side += Vector3(s.r, s.g, s.b) / 64.0
	set_ground(&"sky_top", top)
	set_ground(&"sky_side", side)
	return true

#endregion

#region Construction

## Rebuilds the entire display from the map data.
func rebuild() -> void:
	if not data.is_valid():
		push_error("TerrainWorld: The map data is incomplete.")
		return
	_tidy_up()
	_convert_revision()
	_forget_old_lines()
	_supplement_blades()
	_use_custom_types()
	if _material == null:
		_material = ShaderMaterial.new()
		if not everything_ready: # There it would be one that nobody needs.
			_material.shader = _get_shader(8, false, is_fast(), true, false, false, only_draw, false, only_draw)
		# The ground fills the image. Drawn last, it calculates nothing that lies behind trees and characters.
		# Before it come grass and foliage, also only after the trees.
		_material.render_priority = 2
		_edge_material = ShaderMaterial.new()
		_edge_material.render_priority = 2
		_shared_material = ShaderMaterial.new()
		_shared_material.render_priority = 2
		_grass_material = ShaderMaterial.new()
		_grass_material.render_priority = 1
		_grass_material.shader = GRASS_SHADER
	_create_shared()
	if not _lattice.has(grid_size):
		_lattice[grid_size] = [_build_lattice(grid_size, CELL, true), _build_lattice(grid_size, CELL * 2.0)]
	_water.material.set_shader_parameter(&"noise", _noise)
	_falls.material.set_shader_parameter(&"noise", _noise)
	_falls.rock_material.set_shader_parameter(&"noise", _noise)
	set_ground(&"cell", CELL)
	set_ground(&"coarse_from", _remote_from() * 0.6)
	set_ground(&"coarse_beyond", _remote_from())
	_grass_material.set_shader_parameter(&"view_distance", grass_view_distance)
	set_ground(&"points", data.points())
	set_ground(&"noise", _noise)
	_refresh_appearance()

	_texture_h = null
	_load_textures(TerrainData.Layer.EVERYTHING)
	for i in _blocks() * _blocks():
		var tile := _tile_start(i)
		for coarse in 2:
			var m := MeshInstance3D.new()
			m.mesh = _lattice[grid_size][coarse]
			m.material_override = _material
			m.layers |= Decals.PLANE
			m.position = Vector3(tile.x - data.size * 0.5, 0, tile.y - data.size * 0.5)
			add_child(m, false, INTERNAL_MODE_BACK)
			_tiles.append(m)
		var g := MultiMeshInstance3D.new()
		g.material_override = _grass_material
		g.visibility_range_end = grass_view_distance + grid_size * 0.75 # By there it has already shrunk away.
		g.cast_shadow = _shadow(grass_shadow)
		add_child(g, false, INTERNAL_MODE_BACK)
		_grass.append(g)
	_water.prepare(_blocks() * _blocks())
	_objects.prepare(_blocks() * _blocks())
	_body = _new_body()
	_shape = CollisionShape3D.new()
	_shape.shape = HeightMapShape3D.new()
	# The shape has a fixed point spacing of one meter and is scaled uniformly.
	_shape.scale = Vector3.ONE * CELL
	_body.add_child(_shape)
	add_child(_body, false, INTERNAL_MODE_BACK)
	_foliage = Foliage.new()
	_foliage.terrain = self
	add_child(_foliage, false, INTERNAL_MODE_BACK)
	_grass_models = Foliage.new()
	_grass_models.terrain = self
	add_child(_grass_models, false, INTERNAL_MODE_BACK)
	refresh(data.everything(), TerrainData.Layer.EVERYTHING)
	_foliage.rebuild()
	_decal = Decals.new()
	_decal.terrain = self
	add_child(_decal, false, INTERNAL_MODE_BACK)
	_decal.rebuild()
	_set_offset()


## Older maps: turn the length factor of the chains into real meters. All of them are saved anew together with the scene.
func _convert_revision() -> void:
	if data.revision >= TerrainData.REVISION:
		return
	for index in data.types.size() if data.revision < 2 else 0:
		var type := data.types[index]
		if type == null or type.kind != TerrainObjectType.Kind.CHAIN:
			continue
		var length_m := _objects.length_of(type)
		var list := data.objects[index].duplicate()
		for i in range(0, list.size(), TerrainData.STEP_SIZE):
			list[i + 4] *= length_m
		data.objects[index] = list
	data.revision = TerrainData.REVISION
	data.modified = true


## Adds how many blades a tuft has where the map did not know it yet. Otherwise a 0 would be mixed in
## at map borders.
func _supplement_blades() -> void:
	if data.grass_shape.is_empty() or data.grass_shape.count(0) == 0:
		return
	for i in range(3, data.grass_shape.size(), 4):
		if data.grass_shape[i] == 0:
			data.grass_shape[i] = int(TerrainData.GRASS_BLADES)


## Up to version 1.6 there were also jump ledges. Their ground stays as it is; as lines they no longer exist.
func _forget_old_lines() -> void:
	var remains := data.lines.filter(func(l: TerrainLine) -> bool: return l != null and l.kind in TerrainLine.Kind.values() and (l.kind != TerrainLine.Kind.ROW or l.type != null))
	if remains.size() != data.lines.size():
		data.lines.assign(remains)
		data.modified = true


## Swaps included types for your customized ones and watches all of them for changes.
func _use_custom_types() -> void:
	for index in data.types.size():
		var type := data.types[index]
		if type == null:
			continue
		var valid := type.valid_revision()
		if valid != type:
			data.types[index] = valid
			data.modified = true
		if Engine.is_editor_hint() and not valid.changed.is_connected(_type_changed):
			valid.changed.connect(_type_changed)
	for l in data.lines:
		if l.type:
			l.type = l.type.valid_revision()
	for index in data.foliage_types.size():
		var type := data.foliage_types[index]
		if type == null:
			continue
		var valid := type.valid_revision()
		if valid != type:
			data.foliage_types[index] = valid
			data.modified = true
		if Engine.is_editor_hint() and not valid.changed.is_connected(_foliage_changed):
			valid.changed.connect(_foliage_changed)
	for index in data.grass_types.size():
		var type := data.grass_types[index]
		if type == null:
			continue
		var valid := type.valid_revision() as TerrainGrassType
		if valid != type:
			data.grass_types[index] = valid
			data.modified = true
		if Engine.is_editor_hint() and not valid.changed.is_connected(_grass_changed):
			valid.changed.connect(_grass_changed)
	for index in data.decal_types.size():
		var type := data.decal_types[index]
		if type == null:
			continue
		var valid := type.valid_revision()
		if valid != type:
			data.decal_types[index] = valid
			data.modified = true
		if Engine.is_editor_hint() and not valid.changed.is_connected(_decal_changed):
			valid.changed.connect(_decal_changed)


func _type_changed() -> void:
	if is_inside_tree() and not _type_open:
		_type_open = true
		_build_all_objects.call_deferred()


## A grass model looks different than before.
func _grass_changed() -> void:
	if not is_inside_tree() or _grass_models == null or _grass_open:
		return
	_grass_open = true
	(func() -> void:
		_grass_open = false
		if _grass_models:
			_grass_models.forget_models()
			for i in _grass.size():
				_build_grass(i)).call_deferred()


func _decal_changed() -> void:
	if is_inside_tree() and _decal:
		_decal.rebuild()


func _foliage_changed() -> void:
	if is_inside_tree() and _foliage and not _foliage_open:
		_foliage_open = true
		(func() -> void:
			_foliage_open = false
			if _foliage:
				_foliage.rebuild()).call_deferred()


func _build_all_objects() -> void:
	_type_open = false
	_objects.rebuild()


func _tidy_up() -> void:
	for part: Variant in [_water, _falls, _objects]:
		part.clear()
	for list: Array in [_tiles, _grass, [_body, _foliage, _grass_models, _decal, _occluder]]:
		for node_ref: Node in list:
			if node_ref:
				remove_child(node_ref)
				node_ref.queue_free()
	_tiles.clear()
	_grass.clear()
	_foliage = null
	_grass_models = null
	_decal = null
	_occluder = null
	_body = null
	_shape = null


func _new_body() -> StaticBody3D:
	var k := StaticBody3D.new()
	k.set_meta(&"terrain_world", true)
	k.collision_layer = collision_layer
	k.collision_mask = collision_mask
	return k


func _blocks() -> int:
	return data.size / grid_size


func _tile_start(i: int) -> Vector2:
	return Vector2(i % _blocks(), i / _blocks()) * grid_size


## Number of the block at this spot; outside the map, that of the nearest one.
func _block_at(pos: Vector2) -> int:
	var p := Vector2i(((pos + Vector2.ONE * data.size * 0.5) / grid_size).floor()).clampi(0, _blocks() - 1)
	return p.y * _blocks() + p.x


## Numbers of the blocks touched by a range of grid points.
func _blocks_in(region: Rect2i, edge := 0) -> PackedInt32Array:
	var out := PackedInt32Array()
	var per := roundi(grid_size / CELL)
	var latest := _blocks() - 1
	var of := ((region.position - Vector2i.ONE * edge) / per).clampi(0, latest)
	var until := ((region.end - Vector2i.ONE + Vector2i.ONE * edge) / per).clampi(0, latest)
	# Points on the border belong to both neighbors.
	if (region.position.x - edge) % per == 0: of.x = maxi(of.x - 1, 0)
	if (region.position.y - edge) % per == 0: of.y = maxi(of.y - 1, 0)
	for z in range(of.y, until.y + 1):
		for x in range(of.x, until.x + 1):
			out.append(z * (latest + 1) + x)
	return out


## During a stroke: only what is necessary for a smooth preview.
func preview(region: Rect2i, layers_mask: int) -> void:
	if not region.has_area() and not layers_mask & (TerrainData.Layer.OBJECTS | TerrainData.Layer.DECAL):
		return
	_load_textures(layers_mask)
	if layers_mask & TerrainData.Layer.HEIGHT:
		for i in _blocks_in(region):
			_fit_box(i, _height_span(region))
	_build_steps(region, layers_mask)
	if layers_mask & TerrainData.Layer.GRASS:
		for i in _blocks_in(region):
			_build_grass(i)
	if layers_mask & TerrainData.Layer.WATER:
		for i in _blocks_in(region):
			_water.build(i)
	if layers_mask & TerrainData.Layer.DECAL:
		_decal.rebuild()
	if layers_mask & TerrainData.Layer.FOLIAGE:
		_foliage.refresh(region, true)
	if layers_mask & TerrainData.Layer.OBJECTS:
		_objects.build(_blocks_in(region, 2) if region.has_area() else range(_objects.nodes.size()))


## After a stroke: everything that depends on this region.
func refresh(region: Rect2i, layers_mask: int) -> void:
	_load_textures(layers_mask)
	var e := TerrainData.Layer
	var lowers := _curbs_moved and _has_raised_curbs
	_curbs_moved = false
	_build_steps(region, layers_mask)
	if Engine.is_editor_hint() and layers_mask & (e.OBJECTS | e.FOLIAGE | e.DECAL | e.GRASS):
		_use_custom_types() # A type that has only just been used should also report when it changes.
	if (layers_mask & e.HEIGHT or lowers) and not only_draw:
		_store_ground(region)
	if layers_mask & e.HEIGHT:
		for i in _blocks_in(region):
			var start := Vector2i(_tile_start(i) / CELL)
			_set_box(i, _height_span(Rect2i(start, Vector2i.ONE * (roundi(grid_size / CELL) + 1))))
		if hills_occlude:
			_build_occluder(region)
	if layers_mask & (e.HEIGHT | e.GRASS | e.GROUND):
		for i in _blocks_in(region):
			_build_grass(i)
	if (layers_mask & (e.HEIGHT | e.DECAL) or lowers) and _decal:
		_decal.rebuild()
	if layers_mask & (e.HEIGHT | e.WATER | e.GROUND | e.FOLIAGE):
		_foliage.refresh(region)
	if layers_mask & (e.HEIGHT | e.WATER):
		_water.refresh(region)
		_nearby.forget()
	if layers_mask & (e.HEIGHT | e.WATER) and _needs_collision():
		_water.build_blockers()
	if layers_mask & e.OBJECTS:
		_objects.build(range(_objects.nodes.size()))
	elif layers_mask & (e.HEIGHT | e.WATER) or lowers:
		# Objects at the edge reach into the neighboring block, and a bridge depends on its ends, which can be far away.
		var spans := data.types.any(func(type: TerrainObjectType) -> bool: return type != null and type.spans)
		_objects.build(range(_objects.nodes.size()) if spans else _blocks_in(region, 8))


## Blocks with the hard edge of a road or the vertical wall of a pond get their own meshes.
func _build_steps(region: Rect2i, layers_mask: int) -> void:
	_has_walls = _has_walls or not data.wall_edge.is_empty()
	var curbs := layers_mask & TerrainData.Layer.GROUND and _curbs_open and (_hard_edges or _has_edges)
	if not curbs and not (_has_walls and layers_mask & (TerrainData.Layer.HEIGHT | TerrainData.Layer.WATER)):
		return
	_choose_shader()
	if curbs:
		_curbs_open = false
	_has_edges = _has_edges or _hard_edges
	var per := roundi(grid_size / CELL)
	var shared: Array = _lattice[grid_size]
	var lattices := shared.map(func(mesh: ArrayMesh) -> Array: return mesh.get_meta(&"arrays"))
	for i in _blocks_in(region, 2):
		var own := Curbs.build(data, Vector2i(_tile_start(i) / CELL), per, lattices, [_material, _edge_material, _shared_material])
		for coarse in 2:
			_tiles[i * 2 + coarse].mesh = own[coarse] if own else shared[coarse]
			_tiles[i * 2 + coarse].material_override = null if own else _material
		_separate_lattice(i)


## Walls and the collision of objects only exist in the game.
func _needs_collision() -> bool:
	return not Engine.is_editor_hint() and not only_draw


## Passes the heights on to the collision of the ground, after a change only those in this area.
func _store_ground(region: Rect2i) -> void:
	var shape := _shape.shape as HeightMapShape3D
	var n := data.points()
	var fits := shape.map_width == n
	var heights := shape.map_data if fits else data.heights.duplicate()
	var h := data.heights
	region = region if fits else data.everything()
	for z in range(region.position.y, region.end.y):
		for i in range(z * n + region.position.x, z * n + region.end.x):
			heights[i] = h[i] / CELL
	var curbs := data.road_curb
	if _has_raised_curbs and curbs:
		for z in range(region.position.y, region.end.y):
			for i in range(z * n + region.position.x, z * n + region.end.x):
				if curbs[i * 4] >= 32:
					heights[i] -= data.lowered_ramp(i) / CELL
	if not fits:
		shape = HeightMapShape3D.new()
		shape.map_width = n
		shape.map_depth = n
	shape.map_data = heights
	_shape.shape = shape


## Outlines a slope in the editor. "outline" comes from terrain_slopes.gd, empty hides it.
func show_outline(outline: PackedByteArray, color := Color.WHITE) -> void:
	if _material == null:
		return
	_texture_outline = ImageTexture.create_from_image(_image(outline, Image.FORMAT_R8, data.points())) if outline else null
	set_ground(&"outline_map", _texture_outline)
	set_ground(&"outline_color", color)
	set_ground(&"show_outline", _texture_outline != null)


## Has a part of the map changed since it last went to the graphics card? Sending a whole one takes much longer than comparing it.
func _must_send(what: StringName, fields: Array[PackedByteArray]) -> bool:
	if _sent.get(what) == fields:
		return false
	_sent[what] = fields.map(func(field: PackedByteArray) -> PackedByteArray: return field.duplicate()) # Otherwise it would change along with the map.
	return true


func _load_textures(layers_mask: int) -> void:
	var n := data.points()
	var e := TerrainData.Layer
	if layers_mask & e.COLOR or _texture_h == null:
		_load_tint(n)
	if _texture_h == null:
		_sent.clear()
		_texture_h = ImageTexture.create_from_image(_image(data.heights.to_byte_array(), Image.FORMAT_RF, n))
		_texture_a = ImageTexture.create_from_image(_image(data.ground_a, Image.FORMAT_RGBA8, n))
		_texture_b = ImageTexture.create_from_image(_image(data.ground_b, Image.FORMAT_RGBA8, n))
		set_ground(&"heightmap", _texture_h)
		set_ground(&"ground_a", _texture_a)
		set_ground(&"ground_b", _texture_b)
		_texture_more = null
		_texture_slope = null
		_texture_curb = null
		_load_custom_grounds(n)
		_load_slope_kinds(n)
		return
	if layers_mask & e.HEIGHT:
		_texture_h.update(_image(data.heights.to_byte_array(), Image.FORMAT_RF, n))
	if layers_mask & e.GROUND:
		_texture_a.update(_image(data.ground_a, Image.FORMAT_RGBA8, n))
		_texture_b.update(_image(data.ground_b, Image.FORMAT_RGBA8, n))
		_load_custom_grounds(n)
		_load_slope_kinds(n)


func _load_tint(n: int) -> void:
	var first_item := _texture_tint == null
	if data.tint.count(0) == data.tint.size(): # Also once everything has been erased again. Reading it takes time on phones.
		_texture_tint = null
	elif first_item or _texture_tint.get_width() != n:
		_texture_tint = ImageTexture.create_from_image(_image(data.tint, Image.FORMAT_RGBA8, n))
	else:
		_texture_tint.update(_image(data.tint, Image.FORMAT_RGBA8, n))
		return
	set_ground(&"tint", _texture_tint)
	if first_item and _texture_tint:
		_refresh_appearance() # Only now are the average colors of custom textures needed.


## What the shader needs to know about each value in data.slope_kind. Only what the map needs is loaded.
## Grounds from SINGLE on are in the same texture stack, because individually bound textures are scarce. With _stacks(), all of them.
func _apply_slopes(a: TerrainAppearance, grounds: Array) -> Array[Dictionary]:
	var there := a.slopes()
	var default_kind := a.default_slope if a.default_slope in there else 0
	var details: Array[Dictionary] = []
	var textures: Array[Texture2D] = []
	for value in 1 + TerrainAppearance.SLOPE_FIXED + TerrainAppearance.SLOPE_MAX:
		var kind := value - 1 if value > 0 and value - 1 in there else default_kind
		var e := { kind = kind, pose = -1, color = a.rock, tile = 1.0, texture_image = null }
		if kind >= TerrainAppearance.SLOPE_FIXED:
			var type := a.custom_entry(TerrainAppearance.SLOPE + kind - TerrainAppearance.SLOPE_FIXED)
			e.texture_image = type.texture_image
			e.tile = maxf(type.size, 0.1)
			e.color = _middle_color(type.texture_image) if type.texture_image and data.tint else type.color
			e.pose = -2 # Without a texture only the color counts.
		elif kind > 0:
			var with := TerrainAppearance.SLOPE_KINDS[kind]
			var replacement: Texture2D = a.read(TerrainAppearance.SLOPE_REPLACEMENT + kind, &"texture_image")
			e.tile = with.tile
			e.color = with.color
			if replacement:
				e.texture_image = replacement
				e.tile = maxf(a.read(TerrainAppearance.SLOPE_REPLACEMENT + kind, &"size"), 0.1)
				e.color = _middle_color(replacement)
			elif value == 0 or value in _slope_used:
				e.texture_image = load("res://addons/terrain_editor/grounds/slope_%s.res" % with.file)
		if e.texture_image and (value == 0 or value in _slope_used):
			if not textures.has(e.texture_image):
				textures.append(e.texture_image)
			e.pose = textures.find(e.texture_image)
		details.append(e)
	var ground_textures: Array[Texture2D] = []
	if everything_ready: # In a fixed order, so that the stack stays the same when the map gets another surface.
		ground_textures.assign(_textures_of(a, ready_surfaces(a, data)).filter(func(t: Texture2D) -> bool: return t != GROUND_TEXTURES[TerrainData.Ground.ROCK] and t != a.read(TerrainData.Ground.ROCK, &"texture_image")))
		for type in ready_curbs(a, data):
			ground_textures.append(a.read(TerrainAppearance.CURB + type, &"texture_image"))
	var ground_layers := PackedInt32Array()
	for i in grounds.size():
		var t: Texture2D = grounds[i] if i >= SINGLE or _stacks() else null
		var list := textures if i == TerrainData.Ground.ROCK else ground_textures
		if t and not list.has(t):
			list.append(t)
		ground_layers.append(list.find(t) if t else -1)
	var there_curbs := a.curbs()
	var curb_layers := PackedInt32Array()
	var curb_lengths := PackedFloat32Array()
	var curb_reliefs := PackedFloat32Array()
	for kind in ALL_CURBS.size() + 1:
		var type := data.curb_type_of(kind)
		var t: Texture2D = a.read(TerrainAppearance.CURB + type, &"texture_image") if type in there_curbs and kind in _curb_used else null
		if t and not ground_textures.has(t):
			ground_textures.append(t)
		curb_layers.append(ground_textures.find(t) if t else -1)
		curb_lengths.append(t.get_width() / float(t.get_height()) if t else 1.0)
		curb_reliefs.append(a.read(TerrainAppearance.CURB + type, &"relief") if t else 0.0)
	set_ground(&"curb_layers", curb_layers)
	set_ground(&"curb_lengths", curb_lengths)
	set_ground(&"curb_reliefs", curb_reliefs)
	set_ground(&"ground_layers", ground_layers)
	set_ground(&"slope_layers", PackedInt32Array(details.map(func(e: Dictionary) -> int: return e.pose)))
	set_ground(&"slope_colors", PackedColorArray(details.map(func(e: Dictionary) -> Color: return e.color)))
	set_ground(&"slope_tiles", _in_fours(PackedFloat32Array(details.map(func(e: Dictionary) -> float: return e.tile))))
	var stacks := [_get_stack(ground_textures), _get_stack(textures)]
	set_ground(&"ground_textures", stacks[0])
	set_ground(&"slope_textures", stacks[1])
	set_ground(&"tiers", Vector2(_tier(stacks[0]), _tier(stacks[1])))
	return details


## The Compatibility renderer also runs where a shader may only read 16 textures, for instance in the browser and on the iPad.
## Then all ground textures go into two stacks that need only two of these slots. The fast version always reads them this way.
func _stacks() -> bool:
	return is_fast() or _few_textures()


static func _few_textures() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## Is the fast version of the ground shader currently drawing?
func is_fast() -> bool:
	return ground_shader == 2 or ground_shader == 0 and OS.has_feature("mobile")


## The ground shader with this many slots and only what the map needs. Unused slots otherwise cost noticeable
## time: with all 24, the ground takes almost three times as long as with 8.
## "displays" gives the fast version brush circle and contour lines too; in the editor it always has them.
static func _get_shader(slots: int, slope_map: bool, fast := false, tint := true, sky_fixed := false, sea := false, displays := false, hard := false, steps := true, curbs := true, shared := true) -> Shader:
	hard = hard and slope_map
	curbs = curbs or not hard # Without a hard edge it makes no difference, so it needs no shader of its own.
	shared = shared or not hard
	displays = displays or not fast or Engine.is_editor_hint()
	sea = sea and not fast and not _few_textures()
	var key := [slots, slope_map, fast, tint or not fast, sky_fixed and fast, sea, displays, hard, steps, curbs, shared]
	if not _ground_shader.has(key):
		var s := Shader.new()
		s.code = SHADER.code.replace("#define SLOTS 24", "#define SLOTS %d" % slots).replace("#define SLOPE_MAP 1", "#define SLOPE_MAP %d" % int(slope_map)).replace("#define STACK 0", "#define STACK %d" % int(fast or _few_textures())).replace("#define FAST 0", "#define FAST %d" % int(fast)).replace("#define DISPLAYS 1", "#define DISPLAYS %d" % int(displays)).replace("#define SEA 0", "#define SEA %d" % int(sea)).replace("#define HARD 0", "#define HARD %d" % int(hard)).replace("#define STEPS 1", "#define STEPS %d" % int(steps)).replace("#define CURBS 1", "#define CURBS %d" % int(curbs)).replace("#define SHARED 1", "#define SHARED %d" % int(shared))
		if fast:
			s.code = s.code.replace("#define TINT 1", "#define TINT %d" % int(tint)).replace("#define LIGHTPROOF 0", "#define LIGHTPROOF %d" % int(sky_fixed))
		_ground_shader[key] = s
	return _ground_shader[key]


static var _finished_images := {} ## Texture -> image for the stack, only until it is built.

## Converts a ground texture to the format of the stacks. The app does this beforehand image by image to show the progress.
static func prepare_image(t: Texture2D) -> void:
	if _finished_images.has(t):
		return
	var image := Relief.pixels_of(t)
	if image == null:
		image = Image.create_empty(STACK_RIMS[0], STACK_RIMS[0], false, Image.FORMAT_RGBA8)
		image.fill(Color(0.5, 0.5, 0.5))
	image.convert(Image.FORMAT_RGBA8)
	_finished_images[t] = _with_rim(image, STACK_RIMS[int(mini(image.get_width(), image.get_height()) > STACK_RIMS[0])])


static func _with_rim(image: Image, rim: int) -> Image:
	image.clear_mipmaps()
	if image.get_size() != Vector2i(rim, rim):
		image.resize(rim, rim, Image.INTERPOLATE_CUBIC)
	image.generate_mipmaps()
	return image


## The grounds and surfaces that are loaded with everything_ready: the included ones, the first custom ones and those of the map. All
## of them would take up too much memory on a tablet.
static func ready_surfaces(a: TerrainAppearance, d: TerrainData = null) -> PackedInt32Array:
	var out := a.grounds().slice(0, SLOTS)
	for i in a.grounds().slice(SLOTS) if d else PackedInt32Array():
		if d.ground_of(i) >= 0:
			out.append(i)
	return out


## The same for curbs.
static func ready_curbs(a: TerrainAppearance, d: TerrainData = null) -> PackedInt32Array:
	var first := TerrainAppearance.CURB_KINDS.size() + TerrainData.CUSTOM_SLOTS
	var all := a.curbs()
	var out := all.slice(0, first)
	var on_map := range(TerrainData.CURB_FROM, TerrainData.CURB_FROM + TerrainData.CUSTOM_SLOTS).map(d.curb_type_of) if d else []
	for type in all.slice(first):
		if type in on_map:
			out.append(type)
	return out


static func _textures_of(a: TerrainAppearance, surfaces: PackedInt32Array) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	for i in surfaces:
		out.append(a.read(i, &"texture_image") if a.read(i, &"texture_image") or i >= TerrainAppearance.IS_FIXED else GROUND_TEXTURES[i])
	return out.filter(func(t: Texture2D) -> bool: return t != null)


## All textures that are in the stacks with everything_ready.
static func all_ground_textures(a: TerrainAppearance) -> Array[Texture2D]:
	var out := _textures_of(a, ready_surfaces(a))
	for kind in a.slopes():
		if kind >= TerrainAppearance.SLOPE_FIXED:
			out.append(a.read(TerrainAppearance.SLOPE + kind - TerrainAppearance.SLOPE_FIXED, &"texture_image"))
		elif kind > 0:
			var replacement: Texture2D = a.read(TerrainAppearance.SLOPE_REPLACEMENT + kind, &"texture_image")
			out.append(replacement if replacement else load("res://addons/terrain_editor/grounds/slope_%s.res" % TerrainAppearance.SLOPE_KINDS[kind].file))
	for type in ready_curbs(a):
		out.append(a.read(TerrainAppearance.CURB + type, &"texture_image"))
	return out.filter(func(t: Texture2D) -> bool: return t != null)


## Is this stack already built?
static func has_stack_with(t: Texture2D) -> bool:
	return _stack.keys().any(func(list: Array) -> bool: return list.has(t))


## The relief of a custom texture, packed as in the appearance. That way the computer calculates it and not the tablet.
static func pack_relief(a: TerrainAppearance, index: int) -> PackedByteArray:
	if a.relief_data.has(index):
		return a.relief_data[index][1]
	if index >= TerrainAppearance.CURB or a.read(index, &"texture_image") == null or a.read(index, &"relief") <= 0.0:
		return PackedByteArray()
	var image := Relief.from_images(a.read(index, &"texture_image"), a.read(index, &"normal_image"), a.read(index, &"height_image"))
	return _pack_relief(image) if image else PackedByteArray()


static func _pack_relief(image: Image) -> PackedByteArray:
	var small := image.duplicate() as Image
	small.clear_mipmaps()
	small.convert(Image.FORMAT_RGB8)
	return small.save_webp_to_buffer(true, 0.93)


## All images of a stack are the same size, that of the largest one. A small one would only take up more memory in a larger size.
static func _get_stack(textures: Array[Texture2D]) -> Texture2DArray:
	if textures.is_empty():
		return null
	if _stack.has(textures):
		return _stack[textures]
	if _stack.size() > 6: # Don't collect endlessly when trying things out in the editor.
		_stack.clear()
	var rim := STACK_RIMS[0]
	for t in textures:
		prepare_image(t)
		rim = maxi(rim, _finished_images[t].get_width())
	var images: Array[Image] = []
	for t in textures:
		images.append(_finished_images[t] if _finished_images[t].get_width() == rim else _with_rim(_finished_images[t], rim))
		_finished_images.erase(t) # From here on it is in graphics memory.
	var stack := Texture2DArray.new()
	if stack.create_from_images(images) != OK:
		return null
	_stack[textures.duplicate()] = stack
	return stack


static func _tier(stack: Texture2DArray) -> float:
	return log(stack.get_width() if stack else STACK_RIMS[0]) / log(2.0)


## The ground shader packs numbers in fours, see READ() there. Godot leaves out the last four if they are not complete.
static func _in_fours(values: PackedFloat32Array) -> PackedFloat32Array:
	values.resize(ceili(values.size() / 4.0) * 4)
	return values


## Assembles the relief maps: first the eight included ones, then those of custom textures and slopes.
func _apply_relief(a: TerrainAppearance, slopes: Array[Dictionary]) -> void:
	var layers_list := PackedInt32Array()
	var depths := PackedFloat32Array()
	var custom_items := []
	var entry_of := func(i: int) -> Array: return [i, a.read(i, &"texture_image"), a.read(i, &"normal_image"), a.read(i, &"height_image")]
	for i in ready_surfaces(a, data) if everything_ready and relief else PackedInt32Array():
		if a.read(i, &"relief") > 0.0 and a.read(i, &"texture_image"):
			custom_items.append(entry_of.call(i))
	for slot in SLOTS:
		var i := data.surface_of(_slots[slot]) if slot < _slots.size() else 0
		var there := slot < TerrainAppearance.IS_FIXED or a.custom_entry(i) != null
		var texture_image: Texture2D = a.read(i, &"texture_image") if there else null
		var strength: float = a.read(i, &"relief") if there and relief else 0.0
		if strength <= 0.0 or (i >= TerrainAppearance.IS_FIXED and texture_image == null):
			layers_list.append(-1)
			depths.append(0.0)
		elif texture_image:
			var entry: Array = entry_of.call(i)
			if not custom_items.has(entry):
				custom_items.append(entry)
			layers_list.append(TerrainAppearance.IS_FIXED + custom_items.find(entry))
			depths.append(CUSTOM_DEPTH * strength)
		else:
			layers_list.append(i)
			depths.append(GROUND_DEPTHS[i] * strength)
	var slope_layers := PackedInt32Array()
	var slope_depths := PackedFloat32Array()
	var slope_strengths := PackedFloat32Array()
	for e in slopes:
		var pose := -1
		var depth := 0.0
		var strength := 0.0
		if e.kind == 0: # Like the ground "Rock".
			pose = layers_list[TerrainData.Ground.ROCK]
			depth = depths[TerrainData.Ground.ROCK]
			strength = a.read(TerrainData.Ground.ROCK, &"relief") if pose >= 0 else 0.0
		elif relief and e.pose >= 0:
			var index: int = e.kind - TerrainAppearance.SLOPE_FIXED
			var entry_line: Array = ["slope", e.kind]
			strength = 1.0
			depth = CUSTOM_DEPTH
			var slot: int = TerrainAppearance.SLOPE + index if index >= 0 else TerrainAppearance.SLOPE_REPLACEMENT + e.kind
			strength = a.read(slot, &"relief")
			if a.read(slot, &"texture_image"):
				entry_line = [slot, a.read(slot, &"texture_image"), a.read(slot, &"normal_image"), a.read(slot, &"height_image")]
			else:
				depth = TerrainAppearance.SLOPE_KINDS[e.kind].depth
			depth *= strength
			if strength > 0.0:
				if not custom_items.has(entry_line):
					custom_items.append(entry_line)
				pose = TerrainAppearance.IS_FIXED + custom_items.find(entry_line)
		slope_layers.append(pose)
		slope_depths.append(depth)
		slope_strengths.append(strength)
	set_ground(&"slope_relief_layers", slope_layers)
	set_ground(&"slope_relief_depths", _in_fours(slope_depths))
	set_ground(&"slope_relief_strengths", _in_fours(slope_strengths))
	if remember_relief: # Don't keep saving reliefs of removed textures.
		for ground: int in a.relief_data.keys():
			if (ground >= TerrainAppearance.IS_FIXED and a.custom_entry(ground) == null) or a.read(ground, &"texture_image") == null:
				a.relief_data.erase(ground)
				a.modified = true
	var strengths := PackedFloat32Array()
	for i in layers_list.size():
		strengths.append(depths[i] / (CUSTOM_DEPTH if layers_list[i] >= TerrainAppearance.IS_FIXED else GROUND_DEPTHS[mini(i, 7)]) if layers_list[i] >= 0 else 0.0)
	set_ground(&"relief_layers", layers_list)
	set_ground(&"relief_depths", depths)
	set_ground(&"relief_strengths", strengths)
	set_ground(&"parallax_range", parallax_range if parallax and relief else 0.0)
	set_ground(&"relief", _get_relief(custom_items, a) if relief else null)


static func _get_relief(custom_items: Array, a: TerrainAppearance) -> Texture2DArray:
	if _relief_layer_count.has(custom_items):
		return _relief_layer_count[custom_items]
	if _relief_layer_count.size() > 6: # Don't collect endlessly when trying things out in the editor.
		_relief_layer_count.clear()
	var map: Relief = load("res://addons/terrain_editor/grounds/relief.res")
	var images: Array[Image] = []
	for i in TerrainAppearance.IS_FIXED:
		images.append(map.read(i))
	for image: Array in custom_items:
		var finished := (load("res://addons/terrain_editor/grounds/slope_relief.res") as Relief).read(image[1]) if image[0] is String else _relief_from(image, a)
		if finished == null:
			finished = Image.create_empty(Relief.N, Relief.N, true, Image.FORMAT_RGBA8)
			finished.fill(Color(0.5, 0.5, 1.0))
		images.append(finished)
	var layers_mask := Texture2DArray.new()
	if layers_mask.create_from_images(images) != OK:
		return null
	_relief_layer_count[custom_items.duplicate(true)] = layers_mask
	return layers_mask


## Takes the saved relief of a custom texture or calculates it. The editor remembers it in the appearance.
static func _relief_from(image: Array, a: TerrainAppearance) -> Image:
	var ident := ""
	for k in range(1, 4):
		ident += (image[k].resource_path if image[k] else "") + "|"
	var before: int = image[0] - TerrainAppearance.SLOPE + 100 if image[0] < TerrainAppearance.SLOPE_REPLACEMENT else image[0] - TerrainAppearance.SLOPE_REPLACEMENT + 200
	# Slopes used to be counted from 100 and 200. The name of the texture says whether it is really theirs.
	var there: Array = a.relief_data.get(image[0], a.relief_data.get(before, ["", PackedByteArray()]) if image[0] >= TerrainAppearance.SLOPE else ["", PackedByteArray()])
	if ident.length() > 3 and there[0] == ident:
		var finished := Relief.from_bytes(there[1])
		if finished:
			return finished
	var create_new := Relief.from_images(image[1], image[2], image[3])
	if create_new and remember_relief and ident.length() > 3:
		a.relief_data[image[0]] = [ident, _pack_relief(create_new)]
		a.modified = true
	return create_new


## Average color of a texture. The tint compares against it to see where the pattern is lighter or darker.
static func _middle_color(texture_image: Texture2D) -> Color:
	if not _averages.has(texture_image):
		var image := Relief.pixels_of(texture_image)
		if image:
			image.clear_mipmaps()
			image.convert(Image.FORMAT_RGBA8)
			image.resize(8, 8, Image.INTERPOLATE_BILINEAR)
			var sum_total := Color(0, 0, 0)
			for i in 64:
				sum_total += image.get_pixel(i % 8, i / 8) / 64.0
			_averages[texture_image] = Color(sum_total, 1.0)
		else:
			_averages[texture_image] = Color(0.5, 0.5, 0.5)
	return _averages[texture_image]


## The additional textures only exist if custom grounds are painted.
func _load_custom_grounds(n: int) -> void:
	var fields: Array[PackedByteArray] = [data.ground_c, data.ground_d]
	if data.ground_e:
		fields.append_array([data.ground_e, data.ground_f])
	elif data.ground_c.is_empty():
		fields.clear()
	if not _must_send(&"more", fields + ([data.ground_slots] as Array[PackedByteArray])):
		return
	var groups := 0
	for k in fields.size():
		if fields[k].count(0) < fields[k].size():
			groups |= 1 << k
	if groups != _custom_groups or data.ground_slots != _surfaces_shown:
		var other := data.ground_slots != _surfaces_shown
		_custom_groups = groups
		_surfaces_shown = data.ground_slots.duplicate()
		if other or not everything_ready:
			_refresh_appearance() # Textures and shader for the grounds painted now.
	var images: Array[Image] = []
	for field in fields:
		images.append(_image(field, Image.FORMAT_RGBA8, n))
	if images and _texture_more and _texture_more.get_width() == n and _texture_more.get_layers() == images.size():
		for i in images.size():
			_texture_more.update_layer(images[i], i)
		return
	_texture_more = null
	if images:
		_texture_more = Texture2DArray.new()
		_texture_more.create_from_images(images)
	set_ground(&"ground_more", _texture_more)
	set_ground(&"more_layers", images.size())


static func _all_slopes(a: TerrainAppearance) -> PackedByteArray:
	return PackedByteArray(Array(a.slopes()).map(func(kind: int) -> int: return kind + 1))


func _load_slope_kinds(n: int) -> void:
	if not _must_send(&"slopes", [data.slope_kind, data.slope_coverage, data.road_ground, data.road_edge, data.road_curb, data.curb_slots]):
		return
	var used := PackedByteArray()
	for value in range(1, 1 + TerrainAppearance.SLOPE_FIXED + TerrainAppearance.SLOPE_MAX) if data.slope_kind else []:
		if data.slope_kind.has(value):
			used.append(value)
	if everything_ready:
		used = _all_slopes(appearance if appearance else TerrainAppearance.new())
	var covered := data.slope_coverage.count(0) < data.slope_coverage.size()
	var hard := data.road_edge.count(0) < data.road_edge.size()
	var without := _texture_slope == null
	var shown := covered or not used.is_empty()
	if used.is_empty() and not covered and not hard and not everything_ready:
		_texture_slope = null
	else:
		var empty := PackedByteArray()
		empty.resize(n * n)
		var fields: Array[PackedByteArray] = [data.slope_kind if data.slope_kind else empty, data.slope_coverage if covered else empty]
		if hard:
			fields.append_array([data.road_ground, data.road_edge])
		var image := _interlace(fields, n)
		if _texture_slope and _texture_slope.get_width() == n and _texture_slope.get_format() == image.get_format():
			_texture_slope.update(image)
		else:
			_texture_slope = ImageTexture.create_from_image(image)
	set_ground(&"slope_map", _texture_slope)
	var curbs := _load_curbs(n)
	if used != _slope_used or shown != _slopes_shown or without != (_texture_slope == null) or hard != _hard_edges or curbs != _curb_used or data.curb_slots != _curbs_shown:
		_curbs_shown = data.curb_slots.duplicate()
		_slope_used = used
		_slopes_shown = shown
		_curb_used = curbs
		_hard_edges = hard
		_refresh_appearance() # Loads newly used textures and releases others again.


## Returns the numbers of the curbs on the map, as the map counts them.
func _load_curbs(n: int) -> PackedByteArray:
	_curbs_open = true
	_curbs_moved = true
	var used := PackedByteArray()
	if data.road_curb.is_empty():
		_texture_curb = null
	else:
		var image := _image(data.road_curb, Image.FORMAT_RGBA8, n)
		if _texture_curb and _texture_curb.get_width() == n:
			_texture_curb.update(image)
		else:
			_texture_curb = ImageTexture.create_from_image(image)
		image.convert(Image.FORMAT_R8)
		var there := PackedByteArray()
		for i in _blocks() * _blocks(): # Sorting only those with a road is much faster.
			var part := image.get_region(Rect2i(Vector2i(_tile_start(i) / CELL), Vector2i.ONE * (roundi(grid_size / CELL) + 1))).get_data()
			if part.count(0) < part.size():
				there.append_array(part)
		there.sort()
		_has_raised_curbs = _has_raised_curbs or there and there[-1] >= 32
		for kind in ALL_CURBS:
			for high in range(0, 256, 32):
				var at := there.bsearch(kind | high)
				if at < there.size() and there[at] == kind | high:
					used.append(kind)
					break
	set_ground(&"curb_map", _texture_curb)
	set_ground(&"with_curbs", _texture_curb != null)
	return ALL_CURBS if everything_ready else used


## Two or four arrays as the channels of an image. It is rotated because Image can do that much faster than a loop here.
func _interlace(channels: Array[PackedByteArray], n: int) -> Image:
	var rows := PackedByteArray()
	for k in range(channels.size() - 1, -1, -1):
		rows.append_array(channels[k])
	var stripe := Image.create_from_data(n * n, channels.size(), false, Image.FORMAT_R8, rows)
	stripe.rotate_90(CLOCKWISE)
	return _image(stripe.get_data(), Image.FORMAT_RG8 if channels.size() == 2 else Image.FORMAT_RGBA8, n)


func _image(bytes: PackedByteArray, format: Image.Format, n: int) -> Image:
	return Image.create_from_data(n, n, false, format, bytes)


func _height_span(r: Rect2i) -> Vector2:
	var n := data.points()
	var h := data.heights
	var deep := INF
	var high := -INF
	for z in range(r.position.y, r.end.y):
		for i in range(z * n + r.position.x, z * n + r.end.x):
			var w := h[i]
			if w < deep: deep = w
			if w > high: high = w
	return Vector2(deep, high)


func _set_box(i: int, span: Vector2) -> void:
	var box := AABB(Vector3(0, span.x - APRON, 0), Vector3(grid_size, span.y - span.x + APRON + 0.1, grid_size))
	_tiles[i * 2].custom_aabb = box
	_tiles[i * 2 + 1].custom_aabb = box
	_separate_lattice(i)


func _fit_box(i: int, span: Vector2) -> void:
	var box := _tiles[i * 2].custom_aabb
	_set_box(i, Vector2(minf(span.x, box.position.y + APRON), maxf(span.y, box.end.y - 0.1)))

#endregion

#region Tall grass

func _build_grass(block: int) -> void:
	var b := data.ground_b
	var h := data.heights
	var water := data.water
	var n := data.points()
	var per := roundi(grid_size / CELL)
	var start := Vector2i(_tile_start(block) / CELL)
	var half := data.size * 0.5
	var shape := data.grass_shape
	var buffer := PackedFloat32Array()
	var end_point := 0
	var per_point := TerrainData.GRASS_TUFT * CELL * CELL
	var blades := int(TerrainData.GRASS_BLADES)
	var high := 1.0 # Height and width compared to the usual tuft.
	var wide := 1.0
	var edges := data.road_edge
	var kinds := data.grass_kind
	var models := {} ## Number -> { high, amount, buffer }, see _get_grass_model().
	for z in range(start.y, start.y + per):
		for x in range(start.x, start.x + per):
			var i := z * n + x
			if b[i * 4 + 3] < 128 or (water and water[i] > h[i]):
				continue
			var here := h[i]
			var right := h[i + 1] - here
			var bottom := h[i + n] - here
			if absf(right) > 0.5 or absf(bottom) > 0.5:
				continue # Nothing grows on steep slopes.
			if edges and maxi(maxi(edges[i], edges[i + 1]), maxi(edges[i + n], edges[i + n + 1])) > 127:
				continue # Tufts stand up to a cell farther on, here that would already be on a road with a hard edge.
			if shape:
				per_point = shape[i * 4] / TerrainData.GRASS_TIERS.x * CELL * CELL
				high = shape[i * 4 + 1] / TerrainData.GRASS_TIERS.y / TerrainData.GRASS_HEIGHT
				wide = shape[i * 4 + 2] / TerrainData.GRASS_TIERS.z / TerrainData.GRASS_WIDTH
				blades = maxi(shape[i * 4 + 3], 1)
			# Fixed randomness per point, so the grass does not jump while painting.
			var randomness := hash(i)
			if kinds and kinds[i]:
				if not models.has(kinds[i]):
					models[kinds[i]] = _get_grass_model(data.grass_type_at(i))
				var model: Dictionary = models[kinds[i]]
				if model.amount:
					# Height in meters divided by that of the model; the width grows along and can be stretched separately.
					var scaling: float = high * TerrainData.GRASS_HEIGHT / model.high
					_set_grass_models(model, randomness, per_point, Vector2(x * CELL - half, z * CELL - half), Vector3(here, right, bottom), scaling, scaling * wide * TerrainData.GRASS_WIDTH / 10.0)
				continue
			var range_m := 0.6 if per_point <= 1.0 else 1.0
			for k in int(per_point + ((randomness >> 24) & 0xff) / 256.0):
				if k:
					randomness = hash(randomness + k)
				var u := (randomness & 0xff) / 255.0
				var v := ((randomness >> 8) & 0xff) / 255.0
				var w := ((randomness >> 16) & 0xff) / 255.0
				var fx := u * range_m
				var fz := v * range_m
				# The model has BLADES_PER_MODEL blades. For more, several stand rotated inside each other; the surplus of the last one
				# is left out by the shader.
				var rest := blades
				while rest > 0:
					var c := cos(w * TAU) * (0.9 + u * 0.3)
					var s := sin(w * TAU) * (0.9 + u * 0.3)
					if end_point == buffer.size():
						buffer.resize(maxi(end_point * 2, 4096)) # New entries are 0 everywhere.
					buffer[end_point] = c
					buffer[end_point + 2] = s
					buffer[end_point + 3] = x * CELL - half + fx * CELL
					buffer[end_point + 5] = (0.85 + v * 0.35) * high
					buffer[end_point + 7] = here + right * fx + bottom * fz - 0.03
					buffer[end_point + 8] = -s
					buffer[end_point + 10] = c
					buffer[end_point + 11] = z * CELL - half + fz * CELL
					buffer[end_point + 12] = wide
					buffer[end_point + 13] = mini(rest, BLADES_PER_MODEL)
					end_point += 16
					rest -= BLADES_PER_MODEL
					# The next one is rotated and a bit narrower or wider so that no blades coincide.
					w = fposmod(w + 0.382, 1.0)
					u = fposmod(u + 0.618, 1.0)
					v = fposmod(v + 0.414, 1.0)
	buffer.resize(end_point)
	var g := _grass[block]
	for child in g.get_children():
		g.remove_child(child)
		child.queue_free()
	for model: Dictionary in models.values():
		_show_grass_models(g, model)
	if buffer.is_empty():
		g.multimesh = null
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true # Red is the width of the blades, green their number.
	mm.mesh = _grass_mesh
	mm.instance_count = buffer.size() / 16
	mm.buffer = buffer
	g.multimesh = mm


func _get_grass_model(type: TerrainGrassType) -> Dictionary:
	var variants := _grass_models._get_variants(type) if type and not type.is_empty() else []
	var buffer: Array[PackedFloat32Array] = []
	for k in int(variants[-1].kind) + 1 if variants else 0:
		buffer.append(PackedFloat32Array())
	return { high = type.custom_height() if type else 1.0, amount = buffer.size(), buffer = buffer, variants = variants }


## Places the models around a grid point. "ground" is the height here and the difference to the next point.
func _set_grass_models(model: Dictionary, randomness: int, amount: float, pos: Vector2, ground: Vector3, high: float, wide: float) -> void:
	var range_m := 0.6 if amount <= 1.0 else 1.0
	for k in int(amount + ((randomness >> 24) & 0xff) / 256.0):
		if k:
			randomness = hash(randomness + k)
		var u := (randomness & 0xff) / 255.0 * range_m
		var v := ((randomness >> 8) & 0xff) / 255.0 * range_m
		var w := ((randomness >> 16) & 0xff) / 255.0 * TAU
		var big := 0.85 + (randomness & 0x1f) / 31.0 * 0.3
		var c := cos(w) * wide * big
		var s := sin(w) * wide * big
		model.buffer[(randomness >> 5) % model.amount].append_array(PackedFloat32Array([c, 0.0, s, pos.x + u * CELL, 0.0, high * big, 0.0, ground.x + ground.y * u + ground.z * v - 0.02, -s, 0.0, c, pos.y + v * CELL]))


func _show_grass_models(g: MultiMeshInstance3D, model: Dictionary) -> void:
	for v: Dictionary in model.variants:
		var values: PackedFloat32Array = model.buffer[v.kind]
		if values.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = v.mesh
		mm.instance_count = values.size() / 12
		mm.buffer = values
		if v.pose != Transform3D.IDENTITY:
			for i in mm.instance_count:
				mm.set_instance_transform(i, mm.get_instance_transform(i) * v.pose)
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		m.visibility_range_end = g.visibility_range_end
		m.cast_shadow = g.cast_shadow
		g.add_child(m)

#endregion

#region Water

func _set_wave_height(value: float) -> void:
	sea_wave_height = value
	if _is_ready:
		_water.rebuild_sea()


func _set_wave_spacing(value: float) -> void:
	sea_wave_spacing = value
	_water.apply_waves()


func _set_rocks(value: bool) -> void:
	waterfall_rocks = value
	if _is_ready:
		_falls.build()


func _set_rock_size(value: float) -> void:
	rocks_size = value
	if _is_ready:
		_falls.build()


func _set_rock_randomness(value: int) -> void:
	rocks_randomness = value
	if _is_ready:
		_falls.build()


func _set_custom_rocks(value: Array[PackedScene]) -> void:
	custom_rocks = value
	if _is_ready:
		_falls.build()


func _set_fall_thickness(value: float) -> void:
	waterfall_thickness = value
	if _is_ready:
		for i in _falls.search():
			_water.build(i)
		_falls.build()


func _set_mist(value: bool) -> void:
	waterfall_mist = value
	if _is_ready:
		_falls.build()


## Call after adding or removing a bridge while the game is running.
func refresh_blockers() -> void:
	_water.build_blockers()


## Catches up on part of what sea_later has postponed, at most a few milliseconds per call. False when nothing is left to do.
func catch_up_sea() -> bool:
	return _water.catch_up_sea()


## Length of a chain segment in meters.
func length_of(type: TerrainObjectType) -> float:
	return _objects.length_of(type)

#endregion

#region Shared building blocks

static func _create_shared() -> void:
	if _grass_mesh:
		return
	_grass_mesh = _build_grass_tuft()
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.03
	noise.fractal_octaves = 4
	var image := noise.get_seamless_image(256, 256)
	image.generate_mipmaps()
	_noise = ImageTexture.create_from_image(image)


## A flat grid the size of one block with a hanging skirt against cracks.
## With "center" every cell gets a point in the center. The shader places it on the better-fitting diagonal, so
## cliffs run equally smooth in all directions.
static func _build_lattice(rim: int, cell: float, center := false) -> ArrayMesh:
	var n := roundi(rim / cell) + 1
	var points := PackedVector3Array()
	var indices := PackedInt32Array()
	for z in n:
		for x in n:
			points.append(Vector3(x * cell, 0, z * cell))
	for z in n - 1:
		for x in n - 1:
			var i := z * n + x
			if center:
				var m := points.size()
				points.append(Vector3(x + 0.5, 0, z + 0.5) * cell)
				indices.append_array(PackedInt32Array([i, i + 1, m, i + 1, i + n + 1, m, i + n + 1, i + n, m, i + n, i, m]))
			else:
				indices.append_array(PackedInt32Array([i, i + 1, i + n, i + 1, i + n + 1, i + n]))
	# Go around the edge clockwise (seen from above).
	var edge := PackedInt32Array()
	for x in n - 1: edge.append(x)
	for z in n - 1: edge.append(z * n + n - 1)
	for x in range(n - 1, 0, -1): edge.append((n - 1) * n + x)
	for z in range(n - 1, 0, -1): edge.append(z * n)
	var bottom := points.size()
	for i in edge:
		points.append(points[i] + Vector3.DOWN * APRON)
	for k in edge.size():
		var k2 := (k + 1) % edge.size()
		indices.append_array(PackedInt32Array([edge[k], bottom + k, edge[k2], edge[k2], bottom + k, bottom + k2]))
	var fields := []
	fields.resize(Mesh.ARRAY_MAX)
	fields[Mesh.ARRAY_VERTEX] = points
	fields[Mesh.ARRAY_INDEX] = indices
	var changes := PackedVector2Array() # See _lower() in terrain_curbs.gd.
	changes.resize(points.size())
	fields[Mesh.ARRAY_TEX_UV] = changes
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields)
	mesh.set_meta(&"arrays", fields) # For terrain_curbs.gd.
	return mesh


## A tuft of seven blades. UV.y runs from the foot (0) to the tip (1).
static func _build_grass_tuft() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var randomness := RandomNumberGenerator.new()
	randomness.seed = 3
	for i in BLADES_PER_MODEL:
		var angle := i * TAU / BLADES_PER_MODEL + randomness.randf() * 0.5
		var outside := Vector3(cos(angle), 0, sin(angle))
		var crosswise := outside.cross(Vector3.UP) * 0.055
		var foot := outside * (0.05 + randomness.randf() * 0.2)
		var high := 0.6 + randomness.randf() * 0.3
		var center := foot + outside * 0.07 + Vector3.UP * high * 0.55
		var tip := foot + outside * (0.2 + randomness.randf() * 0.1) + Vector3.UP * high
		# The width is stored separately; only the shader spreads the blade apart. That way it can be set for each tuft.
		for p: Array in [[foot, 0.0, -1.0], [foot, 0.0, 1.0], [center, 0.55, -0.8], [center, 0.55, -0.8], [foot, 0.0, 1.0], [center, 0.55, 0.8], [center, 0.55, -0.8], [center, 0.55, 0.8], [tip, 1.0, 0.0]]:
			st.set_normal(Vector3.UP)
			# Blades are dropped in this order, in turn instead of from one side.
			st.set_uv(Vector2(i * 3 % BLADES_PER_MODEL + 0.5, p[1]))
			st.set_uv2(Vector2(crosswise.x, crosswise.z) * p[2])
			st.add_vertex(p[0])
	st.index()
	return st.commit()

#endregion

#region Editor

## Shows the brush circle at a local spot. Radius 0 hides it. With "half" it is instead an area with
## these half edge lengths, round or square.
func show_brush(pos: Vector2, radius: float, angular: bool, color: Color, steepness := Vector2(0.0, 90.0), half := Vector2.ZERO) -> void:
	if _material:
		set_ground(&"brush_half_size", half)
		set_ground(&"brush", Vector4(pos.x + data.size * 0.5, pos.y + data.size * 0.5, radius, 1.0 if angular else 0.0))
		set_ground(&"brush_color", color)
		set_ground(&"brush_steepness", steepness)


## Contour lines every so many meters, 0 hides them. Editor only.
func show_contour_lines(spacing: float) -> void:
	if _material:
		set_ground(&"contour_lines", spacing)


## Shows a preview in the editor of what the brush does to the ground with a shape. Without "shape" the preview disappears.
## "shape" must already be scaled down, "lift" is the height of the stamp. 0 or less only colors the ground.
func show_shape(pos: Vector2, radius: float, shape: Texture2D, rotation := 0.0, lift := 0.0, boundary := INF, color := Color.WHITE) -> void:
	if shape == null or _texture_h == null:
		if is_instance_valid(_shape_preview):
			_shape_preview.visible = false
		return
	if not is_instance_valid(_shape_preview):
		_shape_preview = MeshInstance3D.new()
		_shape_preview.mesh = PlaneMesh.new()
		_shape_preview.material_override = ShaderMaterial.new()
		(_shape_preview.material_override as ShaderMaterial).shader = preload("shader/brush_shape.gdshader")
		_shape_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_shape_preview, false, Node.INTERNAL_MODE_BACK)
	_shape_preview.visible = true
	var cells := ceili(radius * 2.0 / CELL) + 2
	var mesh := _shape_preview.mesh as PlaneMesh
	if mesh.subdivide_width != cells - 1:
		mesh.size = Vector2.ONE * cells * CELL
		mesh.subdivide_width = cells - 1
		mesh.subdivide_depth = cells - 1
	var broad := data.size * 0.5
	_shape_preview.custom_aabb = AABB(Vector3(-broad, -10000.0, -broad), Vector3(broad * 2.0, 20000.0, broad * 2.0))
	var m := _shape_preview.material_override as ShaderMaterial
	var values := { heightmap = _texture_h, shape = shape, points = data.points(), cell = CELL, pos = pos + Vector2.ONE * broad, radius = radius, rotation = rotation, lift = lift, boundary = minf(boundary, 1e9), color = color }
	for what: StringName in values:
		m.set_shader_parameter(what, values[what])


## Shows a preview of how a single object stands at this spot. Without "type" it disappears.
func show_object(type: TerrainObjectType, pos := Vector2.ZERO, rotation := 0.0, scaling := 1.0, randomness := 0) -> void:
	var template := _objects.choose_template(type, randomness) if type and type.scenes else null
	if is_instance_valid(_object_preview) and (template == null or _object_preview.get_meta(&"template") != template):
		_object_preview.queue_free()
		_object_preview = null
	if template == null:
		return
	if not is_instance_valid(_object_preview):
		_object_preview = Node3D.new()
		_object_preview.set_meta(&"template", template)
		for i in template.meshes.size():
			var m := MeshInstance3D.new()
			m.mesh = template.meshes[i]
			m.transform = template.mesh_layers[i]
			m.transparency = 0.35
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_object_preview.add_child(m)
		add_child(_object_preview, false, Node.INTERNAL_MODE_BACK)
	_object_preview.transform = _objects.pose_at_slope(pos, rotation, scaling, type.location) if type.at_slope() else _objects.pose_single(pos, rotation, scaling)


## Restores a section (undo and redo).
func apply_state(status: Dictionary) -> void:
	data.write(status)
	if status.has("size"):
		rebuild()
		return
	var layers_mask := 0
	if status.has("heights"): layers_mask |= TerrainData.Layer.HEIGHT
	if status.has("ground_a"): layers_mask |= TerrainData.Layer.GROUND | TerrainData.Layer.GRASS
	if status.has("objects"):
		layers_mask |= TerrainData.Layer.OBJECTS
		_use_custom_types()
	if status.has("water"): layers_mask |= TerrainData.Layer.WATER
	if status.has("tint"): layers_mask |= TerrainData.Layer.COLOR
	if status.has("decal"):
		layers_mask |= TerrainData.Layer.DECAL
		_use_custom_types()
	if status.has("foliage"):
		layers_mask |= TerrainData.Layer.FOLIAGE
		_use_custom_types()
	refresh(status.region, layers_mask)


## The terrain of the same scene that adjoins this side: { terrain, lengthwise, height } or {}.
func neighbor_on(side: TerrainData.MapSide) -> Dictionary:
	var all := neighbors_on(side)
	return all[0] if all else {}


## Several small maps can lie side by side along a large one.
func neighbors_on(side: TerrainData.MapSide) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var way := TerrainData.outside(side)
	for other_item: Node in get_tree().get_nodes_in_group(&"terrain_world_editor"):
		var t := other_item as TerrainWorld
		if t == self or t == null or t.data == null or not (t.owner == owner or t.owner == self or t == owner):
			continue
		var dist := t.global_position - global_position
		var crosswise := dist.x * way.x + dist.z * way.y
		var lengthwise := dist.x if way.x == 0 else dist.z
		var target_value := (data.size + t.data.size) * 0.5
		if absf(crosswise - target_value) < 0.1 and absf(lengthwise) < target_value - 1.0:
			out.append({ terrain = t, lengthwise = roundi(lengthwise / CELL), height = dist.y })
	return out


## This map and all that are connected to it, nearest first. 0: as many as there are.
func coherence(max_count := 0) -> Array[TerrainWorld]:
	var out: Array[TerrainWorld] = [self]
	var i := 0
	while i < out.size():
		for side: TerrainData.MapSide in 4:
			for n in out[i].neighbors_on(side):
				var t: TerrainWorld = n.terrain
				# If two use the same map, they would overwrite each other. Rotated ones have no common grid.
				if out.any(func(there: TerrainWorld) -> bool: return there == t or there.data == t.data) or not t.global_basis.is_equal_approx(Basis.IDENTITY) or not global_basis.is_equal_approx(Basis.IDENTITY):
					continue
				if max_count and out.size() >= max_count:
					return out
				out.append(t)
		i += 1
	return out


func _save_map() -> void:
	if data == null or not Engine.is_editor_hint():
		return
	if appearance and appearance.modified and appearance.resource_path.get_extension() == "tres":
		if ResourceSaver.save(appearance) == OK:
			appearance.modified = false
	var root_node := owner if owner else self
	var scene := root_node.scene_file_path
	var create_new := data.resource_path.is_empty() or data.resource_path.contains("::")
	if not create_new and not data.modified:
		return
	var path := data.resource_path
	if create_new:
		var stem := scene.get_basename() if scene else "res://" + String(root_node.name).to_snake_case()
		path = stem + "_map.res"
		var index := 2
		while FileAccess.file_exists(path) or ResourceLoader.exists(path):
			path = "%s_map_%d.res" % [stem, index]
			index += 1
	if data.scene.is_empty():
		data.scene = scene
	var error := ResourceSaver.save(data, path, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		push_error("TerrainWorld: The map could not be saved (%s): %s" % [path, error_string(error)])
		return
	data.take_over_path(path)
	data.modified = false


## Separates the map from other scenes. The next save creates its own file.
func custom_copy() -> TerrainData:
	var copy := TerrainData.new()
	copy.revision = data.revision
	copy.connected = data.connected
	copy.write(data.total())
	return copy


func is_shared() -> bool:
	if data == null or not is_inside_tree():
		return false
	var root_node := owner if owner else self
	if data.scene and root_node.scene_file_path and data.scene != root_node.scene_file_path and FileAccess.file_exists(data.scene):
		return true
	for other_item: Node in get_tree().get_nodes_in_group(&"terrain_world_editor"):
		if other_item != self and other_item.owner == owner and (other_item as TerrainWorld).data == data:
			return true
	return false


func _exit_tree() -> void:
	_water.pause()
	if hills_occlude:
		_toggle_culling(true)


func _enter_tree() -> void:
	if _is_ready and hills_occlude:
		_toggle_culling()
	if Engine.is_editor_hint():
		add_to_group(&"terrain_world_editor")
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	if is_shared():
		return ["This map is also used elsewhere. Changes will affect it there too. Click “Create own copy” on the left in the toolbar."]
	return []

#endregion
