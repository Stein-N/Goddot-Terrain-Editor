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
## A monster of a spawn zone has appeared, or disappears because the player is too far away.
signal monster_appeared(monster: Node3D, zone: TerrainSpawnZone)
signal monster_vanished(monster: Node3D, zone: TerrainSpawnZone)
## The player has entered or left a town, a route or another painted area.
## If the player is already inside at the start, the signal comes right in the first physics step.
signal area_entered(area: TerrainArea)
signal area_exited(area: TerrainArea)
## The player has entered an area that has something set under "event".
signal area_event(event: StringName, area: TerrainArea)
## The grid size was changed.
signal grid_changed
## The ground shader was changed.
signal ground_shader_changed

const Template := preload("terrain_template.gd")
const Chain := preload("terrain_chain.gd")
const Spawner := preload("terrain_spawner.gd")
const Foliage := preload("terrain_foliage.gd")
const Decals := preload("terrain_decals.gd")
const Relief := preload("terrain_relief.gd")
const Waves := preload("terrain_waves.gd")
const Sea := preload("terrain_sea.gd")
const Rocks := preload("terrain_rocks.gd")
const Visibility := preload("terrain_visibility.gd")
const Fade := preload("terrain_fade.gd")
const Occluder := preload("terrain_occluder.gd")
const Areas := preload("terrain_areas.gd")
const SHADER := preload("shader/terrain.gdshader")
const GRASS_SHADER := preload("shader/grass.gdshader")
const WATER_SHADER := preload("shader/water.gdshader")
const FALL_SHADER := preload("shader/waterfall.gdshader")
const ROCK_SHADER := preload("shader/rocks.gdshader")
## Included textures in the order of TerrainData.Ground, along with their tile size in meters.
const GROUND_TEXTURES: Array[Texture2D] = [preload("grounds/meadow.res"), preload("grounds/dirt.res"), preload("grounds/sand.res"), preload("grounds/rock.res"), preload("grounds/forest_floor.res"), preload("grounds/paving.res"), preload("grounds/asphalt.res"), preload("grounds/gravel.res")]
const GROUND_TILES: Array[float] = [5.0, 4.0, 4.0, TerrainAppearance.SLOPE_TILE, 4.0, 2.4, 4.0, 2.4]
## This is how deep their relief reaches, in meters.
const GROUND_DEPTHS: Array[float] = [0.025, 0.02, 0.022, 0.30, 0.035, 0.04, 0.008, 0.035]
const CUSTOM_DEPTH := 0.03
## The ground shader can have this many slots. The smallest version that is enough for the map is used.
const SLOT_NUMBERS: Array[int] = [8, 10, 12, 16, 24]
const SINGLE := 16 ## The shader binds this many ground textures individually at full resolution.
## Average color of these textures, measured by tools/build_grounds.gd.
const AVERAGE: Array[Color] = [Color(0.47, 0.70, 0.30), Color(0.77, 0.64, 0.47), Color(0.90, 0.82, 0.65), Color(0.54, 0.50, 0.45), Color(0.36, 0.39, 0.21), Color(0.72, 0.67, 0.56), Color(0.43, 0.43, 0.45), Color(0.63, 0.58, 0.49)]
const GRID: Array[int] = [8, 16, 32] ## Selectable edge lengths of a block in meters.
const CELL := TerrainData.CELL
const SLOPE_PAN := deg_to_rad(28.0) ## Slope plants turn sideways by at most this much.
const REMOTE_FROM := 70.0 ## From here on a coarser grid is drawn. By then the fine one has already blended into it.
const REMOTE_FROM_FAST := 35.0 ## The same with the fast ground shader. On phones, many triangles cost more than pixels in the distance.
const APRON := 1.0
const STEP_HEIGHT := 0.45 ## Larger jumps of the water level between two points belong to a waterfall.
const BLADES_PER_MODEL := 7 ## The model of a grass tuft has this many blades.
const WADING := 0.3 ## You can walk into the water up to this depth.
const FACE := 2.5 ## Height of the invisible walls above the water.
const NO_WATER := TerrainData.NO_WATER
## The water starts to pull this far before the edge and calms down this far behind the impact.
const FALL_LEAD_TIME := 6.0
const SHORE_BEFORE_RIM := 0.8 ## The shore still stands this far before the edge; closer than that it already breaks away with it.
const FALL_OUTFLOW := 5.0
const FALL_TEMPO := 2.2 ## Meters per second at the edge.

## The map. Automatically stored as its own file when the scene is saved.
@export var data: TerrainData: set = _set_data
## Colors and textures. Empty means default appearance.
@export var appearance: TerrainAppearance: set = _set_appearance
## The player character. Makes grass bend aside and triggers the signals for tall grass.
@export var player: Node3D: set = _set_player
## Makes monsters appear from the painted spawn zones. Turn off for cutscenes.
@export var spawn_monsters := true
@export_group("Areas")
## Crossfades the music of the painted areas. Turn off if your game does this itself, or for battles.
@export var area_music := true
## Plays as long as the character is not in an area with its own music.
@export var base_music: AudioStream
@export_range(-60.0, 12.0, 0.5, "suffix:dB") var base_music_volume := 0.0
@export var music_bus := &"Master"
@export_group("Water")
## Rivers carry the player character along once it stands in them deeper than its knees. It must be a CharacterBody3D for this.
@export var current_pushes := true
## Rings and wakes around the player character, monsters and everything with a TerrainFloater.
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
## Custom noise sound as a loop. Empty uses the built-in one.
@export var waterfall_sound: AudioStream
@export_range(-60.0, 12.0, 0.5, "suffix:dB") var waterfall_volume := -8.0
@export var waterfall_bus := &"Master"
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
## Hides every grid block in the game that the camera does not see, including its plants, water and objects.
## With just one camera this hardly improves speed, as Godot draws nothing outside the image anyway.
## If several cameras show the terrain, for instance with a split screen or a minimap, better leave it off.
@export var only_visible := false
## Everything within this distance around the field of view stays, so that shadows of trees and hills beside it do not disappear.
@export_range(0.0, 100.0, 1.0, "suffix:m") var visibility_edge := 16.0
## This camera decides what can be seen. Empty: the currently active one.
@export var visibility_camera: Camera3D
## In the game, does not draw what lies completely behind hills and cliffs, including characters and buildings (occlusion culling).
## Worth it on mountainous maps and costs some CPU. Leave off for caves and cellars below the terrain.
@export var hills_occlude := false: set = _set_hills_occlude
@export_group("Collision")
## Stops the player character at the shore. Turn off in the game for surfing.
@export var water_blocks := true: set = _set_water_blocks
@export_flags_3d_physics var collision_layer := 1: set = _set_layer
@export_flags_3d_physics var collision_mask := 1: set = _set_mask

var _material: ShaderMaterial
var _grass_material: ShaderMaterial
var _water_material: ShaderMaterial
var _fall_material: ShaderMaterial
var _rock_material: ShaderMaterial
var _rock_fades := {} ## [of, bis] -> copy of it for one LOD level.
var _rock_tiers := {} ## Shape -> its LOD levels.
var _rock_body: StaticBody3D
var _shape_preview: MeshInstance3D ## Editor only, see show_shape().
var _object_preview: Node3D ## Likewise, see show_object().
var _texture_h: ImageTexture
var _texture_a: ImageTexture
var _texture_b: ImageTexture
var _texture_c: ImageTexture
var _texture_d: ImageTexture
var _slots := PackedInt32Array(range(8)) ## Slot in the shader -> number of the ground.
var _custom_groups := 0 ## Bit 0: grounds 8 to 11 are painted, bit 1: 12 to 15 and so on.
var _texture_more: Texture2DArray ## ground_e and ground_f.
var _texture_slope: ImageTexture
var _hard_edges := false ## Are there roads with a hard edge? Then _texture_slope holds them as well.
var _slope_used := PackedByteArray() ## Painted values from data.slope_kind that occur on the map.
var _tiles: Array[MeshInstance3D] = [] ## Per block, first the fine grid, then the coarse one.
var _grass: Array[MultiMeshInstance3D] = []
var _objects: Array[Node3D] = []
var _placed := {} ## Block -> what is in _objects. If it stays the same, the node stays too.
var _water: Array[MeshInstance3D] = []
var _water_state := {} ## Block -> fingerprint of everything its water surface was made from.
var _sea: Sea ## Null without sea or without waves.
## For the app on the tablet: all grounds and slope textures are ready from the start, not just those of the map. Otherwise
## the shader would have to be recompiled in the middle of painting as soon as another one is added.
var everything_ready := false
var supply := {} ## Plus models already taken apart: scene -> template. Several maps may share one.
var sea_later := false ## For the editor on the tablet: after a stroke, the waves only follow with catch_up_sea().
var _sea_open := Rect2i() ## Something the waves depend on has changed there since then.
var _whole_sea := false ## There is a new shore on an adjacent map, everything has to be measured again.
var sea_in_background := OS.has_feature("threads") ## Otherwise it goes step by step, for instance in the browser.
var _sea_run := {} ## A running measurement: { measurement, region, whole, index }. index is -1 when it goes step by step.
var _sea_blocks := PackedInt32Array() ## Their water surface is still missing.
var _sea_next_door: Array[TerrainWorld] = [] ## Maps whose shore counts as well.
var _texture_dampness: ImageTexture
var _blocker: StaticBody3D ## Invisible walls at the water.
var _falls: MeshInstance3D
var _fall_list: Array[Dictionary] = [] ## Visible waterfalls, see _search_falls.
var _spawner: Node
var _foliage: Foliage
var _grass_models: Foliage ## Supplies meshes and materials of the grass models, draws nothing itself.
var _decal: Decals
var _visibility: Visibility ## Only in the game.
var _occluder: Occluder ## Only in the game and only with hills_occlude.
var _texture_tint: ImageTexture
var remember_hittable := Engine.is_editor_hint() ## Only needed for applying decals, not in the game.
var only_draw := false ## For the editor on the tablet: without collision, movement barriers and decals, which nobody needs there.
var _hittable := {} ## Block -> placed objects with their transforms, so that the decal brush can find them.
var _texture_zones: ImageTexture
var _area_chosen: TerrainArea ## Lies on top of all others in the editor.
var _area_top := -1 ## Its number, 0 as long as it is not painted anywhere. -1: show no areas at all.
var _area_image := PackedByteArray() ## Per point, the numbers of the two topmost areas.
var _body: StaticBody3D
var _shape: CollisionShape3D
var _templates := {}
var _bendable := {} ## Template and running direction -> Chain.Shape or null.
var _curved := {} ## Segments already bent, so that a new stroke only calculates the new ones.
var _boxes := {}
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

## One-time events that have already triggered. Save them with the save game and set them again when loading.
static var finished_events: Array[StringName] = []

static var _lattice := {} ## Grid size -> fine and coarse grid.
static var _grass_mesh: ArrayMesh
static var _noise: ImageTexture
static var _averages := {}
static var remember_relief := Engine.is_editor_hint() ## Save calculated reliefs in the appearance.
static var _relief_layer_count := {} ## Combination of images -> Texture2DArray
static var _ground_shader := {} ## [slots, with painted slope textures, fast] -> shader
static var _slope_layer_count := {} ## Combination of slope textures -> Texture2DArray
static var _mist_mesh: QuadMesh
static var _drops_of_mesh: SphereMesh
static var _sound: AudioStreamWAV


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
	_check_sea_at_borders.call_deferred()
	_set_player(player)
	set_notify_transform(true)
	if not Engine.is_editor_hint():
		_search_player.call_deferred()
		Areas.make_available(self)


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
	_material.set_shader_parameter(&"to_map", global_transform.affine_inverse())
	_material.set_shader_parameter(&"offset", Vector2(pos.x, pos.z) - Vector2.ONE * data.size * 0.5)


#region Queries for the game

func _local(world: Vector3) -> Vector2:
	var p := to_local(world)
	return Vector2(p.x, p.z)


## Height of the ground at this spot in world coordinates.
func height_at(world: Vector3) -> float:
	var p := _local(world)
	return to_global(Vector3(p.x, data.height_at(p), p.y)).y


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
		var type := appearance.custom_entry(ground) if appearance else null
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
	if _sea == null or sea_wave_height <= 0.0:
		return 0.0
	var p := _local(world)
	if data.water_kind_at(p) != TerrainData.WaterKind.SEA:
		return 0.0
	var values: Vector4 = _sea.values_at(p)
	return Sea.wave(Vector2(world.x, world.z), values.x, _sea_beat(), sea_wave_height, sea_wave_spacing) * values.y


## Current in meters per second and world direction, zero on land and in still water. For your own characters:
## velocity += terrain.current_at(pos), or move the position directly with it.
func current_at(world: Vector3) -> Vector3:
	var p := _local(world)
	var h := data.water_at(p)
	if h == NO_WATER:
		return Vector3.ZERO
	var v := data.current_at(p)
	for f in _fall_list:
		v = _current_at_fall(f, p, h, v)
	return global_basis.orthonormalized() * Vector3(v.x, 0, v.y)


## Every river speeds up toward the edge; at the foot, the water pushes away from the waterfall.
static func _current_at_fall(f: Dictionary, p: Vector2, mirror: float, v: Vector2) -> Vector2:
	var front_side: Vector2 = f.front_side
	var dist: Vector2 = p - f.center
	var half: float = f.a.distance_to(f.b) * 0.5
	var crosswise := dist.dot(Vector2(front_side.y, -front_side.x))
	var way := dist.dot(front_side)
	if way > -FALL_LEAD_TIME and _before_rim(f, way, mirror):
		var d := maxf(-way, 0.0)
		var proximity := (1.0 - smoothstep(0.5, FALL_LEAD_TIME, d)) * (1.0 - smoothstep(half, half + 1.0, absf(crosswise)))
		return v.lerp(front_side * lerpf(FALL_TEMPO, 0.7, d / FALL_LEAD_TIME), proximity)
	if way < FALL_OUTFLOW + f.broad and _in_basin(f, way, mirror):
		var rest := Vector2(crosswise - clampf(crosswise, -half, half), maxf(way - f.broad, 0.0))
		var proximity := 1.0 - smoothstep(0.0, FALL_OUTFLOW, rest.length())
		var further := (front_side * (rest.y + 0.3) + Vector2(front_side.y, -front_side.x) * rest.x).normalized()
		return v.lerp(further * 1.6, proximity)
	return v


## Does water at this height belong to the river before the edge? That one may drop steeply toward it; "way" counts forward.
static func _before_rim(f: Dictionary, way: float, mirror: float) -> bool:
	return way < 1.0 and mirror > f.top - STEP_HEIGHT and mirror < f.top + STEP_HEIGHT + maxf(-way, 0.0) * 0.5


## And does it belong to the pool at the foot? It can continue steeply from there, too.
static func _in_basin(f: Dictionary, way: float, mirror: float) -> bool:
	return way > -1.0 and mirror < f.bottom + STEP_HEIGHT and mirror > f.bottom - STEP_HEIGHT - maxf(way, 0.0) * 0.5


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


## The spawn zone at this spot or null.
func spawn_zone_at(world: Vector3) -> TerrainSpawnZone:
	var index := data.zone_at(_local(world))
	return data.zone_types[index - 1] if index > 0 and index <= data.zone_types.size() else null


## The most important area at this spot or null: rank counts first, then the one created last.
func area_at(world: Vector3) -> TerrainArea:
	var best_match: TerrainArea
	for g in areas_at(world):
		if best_match == null or g.rank >= best_match.rank:
			best_match = g
	return best_match


## All areas at this spot, since they may overlap.
func areas_at(world: Vector3) -> Array[TerrainArea]:
	var out: Array[TerrainArea] = []
	var bits := data.area_bits(_local(world))
	for i in data.area_types.size() if bits else 0:
		if bits & (1 << i) and data.area_types[i]:
			out.append(data.area_types[i])
	return out


## The areas the player character is currently standing in.
func areas_here() -> Array[TerrainArea]:
	return Areas.here()


## All monsters currently present through spawn zones.
func monster() -> Array[Node3D]:
	return _spawner.all() if _spawner else ([] as Array[Node3D])


## Removes all monsters, e.g. before a battle in its own scene.
func remove_monster() -> void:
	if _spawner:
		_spawner.remove_all()


func _custom_bodies() -> Array[RID]:
	var out: Array[RID] = []
	for k: StaticBody3D in [_body, _blocker, _rock_body]:
		if k:
			out.append(k.get_rid())
	return out


## The camera the game is played through, even if another one is currently showing the image.
func game_camera() -> Camera3D:
	if is_instance_valid(visibility_camera) and visibility_camera.is_inside_tree():
		return visibility_camera
	return get_viewport().get_camera_3d()


## x: grid blocks currently shown, y: all grid blocks of the map.
func visible_grids() -> Vector2i:
	var all := _water.size()
	return Vector2i(_visibility.in_view.count(1) if _visibility and _visibility.in_view else all, all)


func is_on_map(world: Vector3) -> bool:
	return data.is_on_map(_local(world))


func _process(delta: float) -> void:
	Waves.further(delta)
	Waves.apply_settings(_water_material)
	if _sea:
		_water_material.set_shader_parameter(&"sea_beat", _sea_beat())
		if _texture_dampness:
			_material.set_shader_parameter(&"sea_beat", _sea_beat())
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
			var hold_on := smoothstep(WADING, 1.2, mirror - pos.y)
			var thrust := current_at(pos) * hold_on * delta
			for attempt in 3: # Slide along shores and stones instead of getting stuck.
				if thrust.length_squared() < 0.0000001:
					break
				var shove := (player as CharacterBody3D).move_and_collide(thrust)
				if shove == null:
					break
				thrust = shove.get_remainder().slide(shove.get_normal())
	if waves:
		for m in monster():
			if is_instance_valid(m) and m.is_inside_tree():
				make_trace(m, m.global_position.y - 0.1)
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
		_build_falls()
	else:
		_apply_fades()


func _apply_fades() -> void:
	for v: Template in _templates.values():
		v.apply_fades(model_details, soft_transition)
	for m: ShaderMaterial in _rock_fades.values():
		m.set_shader_parameter(&"fade_details", model_details)
		m.set_shader_parameter(&"fade_width", soft_transition)
	for block: Node in _objects + ([_falls] if _falls else []):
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
	if _blocker:
		for shape: CollisionShape3D in _blocker.get_children():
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
	var colors := PackedColorArray()
	var textures: Array = []
	var sizes := PackedFloat32Array()
	var with_texture: Array = []
	var curbs: Array = []
	var loose: Array = []
	var present: Array = []
	var factors := PackedVector3Array()
	_slots = PackedInt32Array(Array(a.grounds()).filter(func(i: int) -> bool: return i < TerrainAppearance.IS_FIXED or everything_ready or _custom_groups & (1 << (i / 4 - 2))))
	for slot in TerrainAppearance.IS_FIXED + TerrainAppearance.CUSTOM_MAX:
		var i := _slots[slot] if slot < _slots.size() else 0
		var there := slot < _slots.size()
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
		present.append(there)
		textures.append(t)
		with_texture.append(t != null)
		colors.append(color)
		factors.append(factor)
		sizes.append(maxf(a.read(i, &"size"), 0.1) if custom_items else (GROUND_TILES[i] if t else 1.0))
		curbs.append(there and a.read(i, &"curb"))
		loose.append(there and a.read(i, &"loose"))
	_material.set_shader_parameter(&"factors", factors)
	var slopes := _apply_slopes(a, textures)
	_apply_relief(a, slopes)
	var sources := _slots.duplicate()
	while sources.size() < TerrainAppearance.IS_FIXED + TerrainAppearance.CUSTOM_MAX:
		sources.append(-1)
	_material.set_shader_parameter(&"sources", sources)
	_choose_shader()
	_material.set_shader_parameter(&"colors", colors)
	if not _stacks():
		_material.set_shader_parameter(&"textures", textures.slice(0, SINGLE))
	_material.set_shader_parameter(&"with_texture", with_texture)
	_material.set_shader_parameter(&"texture_sizes", sizes)
	_material.set_shader_parameter(&"with_curb", curbs)
	var stone := curbs.map(func(on: bool) -> float: return float(on))
	_material.set_shader_parameter(&"curb_a", Vector4(stone[1], stone[2], 0.0, stone[4]))
	_material.set_shader_parameter(&"curb_b", Vector4(stone[5], stone[6], stone[7], 0.0))
	_material.set_shader_parameter(&"loose", loose)
	_material.set_shader_parameter(&"present", present)
	# At 90 degrees the limit is below zero, then rock never appears.
	_material.set_shader_parameter(&"rock_from", cos(deg_to_rad(a.rock_from_angle)) if a.rock_from_angle < 90.0 else -1.0)
	_grass_material.set_shader_parameter(&"color", a.tall_grass)
	for m: ShaderMaterial in [_rock_material] + _rock_fades.values():
		m.set_shader_parameter(&"color", colors[TerrainData.Ground.ROCK] if slopes[0].kind == 0 else slopes[0].color)
		m.set_shader_parameter(&"moss", colors[TerrainData.Ground.MEADOW])
	for material: ShaderMaterial in [_water_material, _fall_material]:
		material.set_shader_parameter(&"color_flat", a.water_flat)
		material.set_shader_parameter(&"color_deep", a.water_deep)
	_water_material.set_shader_parameter(&"color_deep_sea", a.water_deep_sea)


func _choose_shader() -> void:
	var slots := SLOT_NUMBERS[SLOT_NUMBERS.find_custom(func(amount: int) -> bool: return amount >= _slots.size())]
	# On the tablet every new shader stalls the browser. That is why the tinting is included there from the start.
	_material.shader = _get_shader(slots, _texture_slope != null or everything_ready, is_fast(), _texture_tint != null or only_draw, _sky_fixed, _texture_dampness != null, only_draw, _hard_edges or only_draw)


## From where the coarse grid is drawn.
func _remote_from() -> float:
	return REMOTE_FROM_FAST if is_fast() else REMOTE_FROM


func _apply_far_distance() -> void:
	_material.set_shader_parameter(&"coarse_from", _remote_from() * 0.6)
	_material.set_shader_parameter(&"coarse_beyond", _remote_from())
	for i in _tiles.size() / 2:
		_separate_lattice(i)


## It only switches once every point of the block is far enough away to be fully blended already.
func _separate_lattice(i: int) -> void:
	var dist := _remote_from() + _tiles[i * 2].custom_aabb.size.length() * 0.5
	_tiles[i * 2].visibility_range_end = dist
	_tiles[i * 2 + 1].visibility_range_begin = dist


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
				_material.set_shader_parameter(&"sky_top", Vector3.ONE * 0.4)
				_material.set_shader_parameter(&"sky_side", Vector3.ONE * 0.4)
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
	var camera := game_camera()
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
	_material.set_shader_parameter(&"sky_top", top)
	_material.set_shader_parameter(&"sky_side", side)
	return true

#endregion

#region Construction

## Rebuilds the entire display from the map data.
func rebuild() -> void:
	if not data.is_valid():
		push_error("TerrainWorld: The map data is incomplete.")
		return
	_tidy_up()
	_templates.clear()
	_rock_fades.clear()
	_bendable.clear()
	_curved.clear()
	_boxes.clear()
	_convert_revision()
	_forget_old_lines()
	_supplement_blades()
	_use_custom_types()
	if _material == null:
		_material = ShaderMaterial.new()
		if not everything_ready: # There it would be one that nobody needs.
			_material.shader = _get_shader(8, false, is_fast(), true, false, false, only_draw)
		# The ground fills the image. Drawn last, it calculates nothing that lies behind trees and characters.
		# Before it come grass and foliage, also only after the trees.
		_material.render_priority = 2
		_grass_material = ShaderMaterial.new()
		_grass_material.render_priority = 1
		_grass_material.shader = GRASS_SHADER
		_water_material = ShaderMaterial.new()
		_water_material.shader = WATER_SHADER
		_rock_material = ShaderMaterial.new()
		_rock_material.shader = ROCK_SHADER
		_fall_material = ShaderMaterial.new()
		_fall_material.shader = FALL_SHADER
		_fall_material.render_priority = 1 # Draw before the water surface behind it.
	_create_shared()
	if not _lattice.has(grid_size):
		_lattice[grid_size] = [_build_lattice(grid_size, CELL, true), _build_lattice(grid_size, CELL * 2.0)]
	_water_material.set_shader_parameter(&"noise", _noise)
	_fall_material.set_shader_parameter(&"noise", _noise)
	_rock_material.set_shader_parameter(&"noise", _noise)
	_material.set_shader_parameter(&"cell", CELL)
	_material.set_shader_parameter(&"coarse_from", _remote_from() * 0.6)
	_material.set_shader_parameter(&"coarse_beyond", _remote_from())
	_grass_material.set_shader_parameter(&"view_distance", grass_view_distance)
	_material.set_shader_parameter(&"points", data.points())
	_material.set_shader_parameter(&"noise", _noise)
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
		_objects.append(null)
		var w := MeshInstance3D.new()
		w.material_override = _water_material
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(w, false, INTERNAL_MODE_BACK)
		_water.append(w)

	_falls = MeshInstance3D.new()
	_falls.material_override = _fall_material
	_falls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_falls, false, INTERNAL_MODE_BACK)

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
	if not Engine.is_editor_hint():
		_visibility = Visibility.new()
		_visibility.terrain = self
		add_child(_visibility, false, INTERNAL_MODE_BACK)
	if not Engine.is_editor_hint() and data.zone_types:
		_spawner = Spawner.new()
		_spawner.terrain = self
		_spawner.name = "Monster"
		add_child(_spawner, false, INTERNAL_MODE_BACK)


## Older maps: turn the length factor of the chains into real meters.
func _convert_revision() -> void:
	if data.revision >= TerrainData.REVISION:
		return
	for index in data.types.size():
		var type := data.types[index]
		if type == null or type.kind != TerrainObjectType.Kind.CHAIN:
			continue
		var length_m := length_of(type)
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
	_templates.clear()
	_bendable.clear()
	_curved.clear()
	_placed.clear()
	_build_objects(range(_objects.size()))


func _tidy_up() -> void:
	for list: Array in [_tiles, _grass, _objects, _water, [_body, _blocker, _falls, _spawner, _foliage, _grass_models, _decal, _visibility, _occluder]]:
		for node_ref: Node in list:
			if node_ref:
				remove_child(node_ref)
				node_ref.queue_free()
	_tiles.clear()
	_grass.clear()
	_objects.clear()
	_placed.clear()
	_water.clear()
	_water_state.clear()
	_discard_measurement()
	_sea_open = Rect2i()
	_whole_sea = false
	_sea_blocks.clear()
	_spawner = null
	_foliage = null
	_grass_models = null
	_decal = null
	_visibility = null
	_occluder = null
	_hittable.clear()
	_body = null
	_blocker = null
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


## Number of the block the nearest waterfall is in. That way each one stays in one piece.
func _block_at_fall(pos: Vector2) -> int:
	var near := INF
	var center := pos
	for f in _fall_list:
		var spacing := pos.distance_squared_to(f.center)
		if spacing < near:
			near = spacing
			center = f.center
	return _block_at(center)


func _new_visibility() -> void:
	if _visibility:
		_visibility.create_new()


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
	if layers_mask & TerrainData.Layer.AREAS:
		_draw_areas(region)
	if layers_mask & TerrainData.Layer.HEIGHT:
		for i in _blocks_in(region):
			_fit_box(i, _height_span(region))
	if layers_mask & TerrainData.Layer.GRASS:
		for i in _blocks_in(region):
			_build_grass(i)
	if layers_mask & TerrainData.Layer.WATER:
		for i in _blocks_in(region):
			_build_water(i)
	if layers_mask & TerrainData.Layer.DECAL:
		_decal.rebuild()
	if layers_mask & TerrainData.Layer.FOLIAGE:
		_foliage.refresh(region, true)
	if layers_mask & TerrainData.Layer.OBJECTS:
		_build_objects(_blocks_in(region, 2) if region.has_area() else range(_objects.size()))
	_new_visibility()


## After a stroke: everything that depends on this region.
func refresh(region: Rect2i, layers_mask: int) -> void:
	_load_textures(layers_mask)
	var e := TerrainData.Layer
	if Engine.is_editor_hint() and layers_mask & (e.OBJECTS | e.FOLIAGE | e.DECAL | e.GRASS):
		_use_custom_types() # A type that has only just been used should also report when it changes.
	if layers_mask & e.AREAS and _area_top >= 0:
		show_areas(_area_chosen)
	if layers_mask & e.HEIGHT:
		if not only_draw:
			_store_ground()
		for i in _blocks_in(region):
			var start := Vector2i(_tile_start(i) / CELL)
			_set_box(i, _height_span(Rect2i(start, Vector2i.ONE * (roundi(grid_size / CELL) + 1))))
		if hills_occlude:
			_build_occluder(region)
	if layers_mask & (e.HEIGHT | e.GRASS | e.GROUND):
		for i in _blocks_in(region):
			_build_grass(i)
	if layers_mask & (e.HEIGHT | e.DECAL) and _decal:
		_decal.rebuild()
	if layers_mask & (e.HEIGHT | e.WATER | e.GROUND | e.FOLIAGE):
		_foliage.refresh(region)
	if layers_mask & (e.HEIGHT | e.WATER):
		var blocks := _blocks_in(region)
		var falls_before := _fall_list
		for i in _search_falls():
			if i not in blocks:
				blocks.append(i)
		if sea_later and region != data.everything(): # A whole map has been reloaded, so nothing of the old sea fits any more.
			_sea_open = _sea_open.merge(region) if _sea_open.has_area() else region
			if _sea or data.water_kind.count(TerrainData.WaterKind.SEA): # Then the waves will change the surfaces once more right away.
				for i in blocks:
					if i not in _sea_blocks:
						_sea_blocks.append(i)
				blocks.clear()
		else:
			for i in _measure_sea(region):
				if i not in blocks:
					blocks.append(i)
		for i in blocks:
			_build_water(i)
		var pos := Rect2(Vector2(region.position) * CELL - Vector2.ONE * data.size * 0.5, Vector2(region.size) * CELL)
		if falls_before != _fall_list or _fall_list.any(func(f: Dictionary) -> bool: return pos.grow(_reach(f)).has_point(f.center)):
			_build_falls()
	if layers_mask & (e.HEIGHT | e.WATER) and _needs_collision():
		_build_blockers()
	if layers_mask & e.OBJECTS:
		_build_objects(range(_objects.size()))
	elif layers_mask & (e.HEIGHT | e.WATER):
		# Objects at the edge reach into the neighboring block, and a bridge depends on its ends, which can be far away.
		var spans := data.types.any(func(type: TerrainObjectType) -> bool: return type != null and type.spans)
		_build_objects(range(_objects.size()) if spans else _blocks_in(region, 8))
	_new_visibility()


## Walls and the collision of objects only exist in the game.
func _needs_collision() -> bool:
	return not Engine.is_editor_hint() and not only_draw


## Passes the heights on to the collision of the ground.
func _store_ground() -> void:
	var shape := _shape.shape as HeightMapShape3D
	var n := data.points()
	var heights := data.heights.duplicate()
	for i in heights.size():
		heights[i] /= CELL
	if shape.map_width != n:
		shape = HeightMapShape3D.new()
		shape.map_width = n
		shape.map_depth = n
		shape.map_data = heights
		_shape.shape = shape
	else:
		shape.map_data = heights


## Shows the spawn zones in color. Editor only.
func show_zones(on: bool) -> void:
	if _material == null:
		return
	_area_top = -1
	_area_image.clear()
	_material.set_shader_parameter(&"show_zones", on)
	if not on:
		_texture_zones = null
		_material.set_shader_parameter(&"zone_map", null)
		return
	var colors := PackedColorArray()
	colors.resize(32)
	for i in mini(data.zone_types.size(), 31):
		if data.zone_types[i]:
			colors[i + 1] = data.zone_types[i].color
	_material.set_shader_parameter(&"zone_colors", colors)
	var n := data.points()
	if data.zones:
		_texture_zones = ImageTexture.create_from_image(_image(data.zones, Image.FORMAT_R8, n))
	else:
		_texture_zones = null
	_material.set_shader_parameter(&"zone_map", _texture_zones)


## Outlines a slope in the editor. "outline" comes from terrain_slopes.gd, empty hides it.
func show_outline(outline: PackedByteArray, color := Color.WHITE) -> void:
	if _material == null:
		return
	show_zones(false)
	if outline.is_empty():
		return
	var colors := PackedColorArray()
	colors.resize(32)
	colors[1] = color
	_texture_zones = ImageTexture.create_from_image(_image(outline, Image.FORMAT_R8, data.points()))
	_material.set_shader_parameter(&"zone_colors", colors)
	_material.set_shader_parameter(&"zone_map", _texture_zones)
	_material.set_shader_parameter(&"show_zones", true)


## Shows the areas in color, the selected one on top. Where two overlap, their colors alternate in stripes.
func show_areas(chosen: TerrainArea) -> void:
	if _material == null:
		return
	show_zones(false)
	_area_chosen = chosen
	_area_top = data.area_types.find(chosen) + 1
	var colors := PackedColorArray()
	colors.resize(32)
	for i in data.area_types.size():
		if data.area_types[i]:
			colors[i + 1] = data.area_types[i].color
	_material.set_shader_parameter(&"zone_colors", colors)
	_material.set_shader_parameter(&"show_zones", true)
	_draw_areas(data.everything())


func _draw_areas(region: Rect2i) -> void:
	if _area_top < 0:
		return
	if _area_top != data.area_types.find(_area_chosen) + 1:
		show_areas(_area_chosen) # A new area only gets its number with the first dab.
		return
	var n := data.points()
	if data.areas.is_empty():
		_texture_zones = null
		_area_image.clear()
		_material.set_shader_parameter(&"zone_map", null)
		return
	if _area_image.size() != n * n * 2:
		_area_image.resize(n * n * 2)
		region = data.everything()
	var top := 1 << (_area_top - 1) if _area_top > 0 else 0
	var remembered := { 0: [0, 0] } # The same bits usually occur many times.
	for z in range(region.position.y, region.end.y):
		for i in range(z * n + region.position.x, z * n + region.end.x):
			var bits := data.areas[i]
			if not remembered.has(bits):
				var number_ids := []
				if bits & top:
					number_ids.append(_area_top)
				for k in range(TerrainData.AREA_MAX, 0, -1):
					if bits & (1 << (k - 1)) and k != _area_top:
						number_ids.append(k)
				number_ids.append(0)
				remembered[bits] = number_ids
			var pair: Array = remembered[bits]
			_area_image[i * 2] = pair[0]
			_area_image[i * 2 + 1] = pair[1] if pair[0] else 0
	var image := _image(_area_image, Image.FORMAT_RG8, n)
	if _texture_zones and _texture_zones.get_format() == Image.FORMAT_RG8 and _texture_zones.get_width() == n:
		_texture_zones.update(image)
	else:
		_texture_zones = ImageTexture.create_from_image(image)
	_material.set_shader_parameter(&"zone_map", _texture_zones)


func _load_textures(layers_mask: int) -> void:
	var n := data.points()
	var e := TerrainData.Layer
	if layers_mask & e.COLOR or _texture_h == null:
		_load_tint(n)
	if layers_mask & e.ZONES and _area_top < 0 and Engine.is_editor_hint() and _material.get_shader_parameter(&"show_zones"):
		show_zones(true)
	if _texture_h == null:
		_texture_h = ImageTexture.create_from_image(_image(data.heights.to_byte_array(), Image.FORMAT_RF, n))
		_texture_a = ImageTexture.create_from_image(_image(data.ground_a, Image.FORMAT_RGBA8, n))
		_texture_b = ImageTexture.create_from_image(_image(data.ground_b, Image.FORMAT_RGBA8, n))
		_material.set_shader_parameter(&"heightmap", _texture_h)
		_material.set_shader_parameter(&"ground_a", _texture_a)
		_material.set_shader_parameter(&"ground_b", _texture_b)
		_texture_c = null
		_texture_more = null
		_texture_slope = null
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
	if data.tint.is_empty():
		_texture_tint = null
	elif first_item or _texture_tint.get_width() != n:
		_texture_tint = ImageTexture.create_from_image(_image(data.tint, Image.FORMAT_RGBA8, n))
	else:
		_texture_tint.update(_image(data.tint, Image.FORMAT_RGBA8, n))
		return
	_material.set_shader_parameter(&"tint", _texture_tint)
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
	var ground_layers := PackedInt32Array()
	for i in grounds.size():
		var t: Texture2D = grounds[i] if i >= SINGLE or _stacks() else null
		if t and not textures.has(t):
			textures.append(t)
		ground_layers.append(textures.find(t) if t else -1)
	_material.set_shader_parameter(&"ground_layers", ground_layers)
	_material.set_shader_parameter(&"slope_layers", PackedInt32Array(details.map(func(e: Dictionary) -> int: return e.pose)))
	_material.set_shader_parameter(&"slope_colors", PackedColorArray(details.map(func(e: Dictionary) -> Color: return e.color)))
	_material.set_shader_parameter(&"slope_tiles", PackedFloat32Array(details.map(func(e: Dictionary) -> float: return e.tile)))
	_material.set_shader_parameter(&"slope_textures", _get_slope_textures(textures))
	return details


## The Compatibility renderer also runs where a shader may only read 16 textures, for instance in the browser and on the iPad.
## Then all ground textures go into one stack that needs only one of these slots. The fast version always reads them this way.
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
static func _get_shader(slots: int, slope_map: bool, fast := false, tint := true, sky_fixed := false, sea := false, displays := false, hard := false) -> Shader:
	hard = hard and slope_map
	displays = displays or not fast or Engine.is_editor_hint()
	sea = sea and not fast and not _few_textures()
	var key := [slots, slope_map, fast, tint or not fast, sky_fixed and fast, sea, displays, hard]
	if not _ground_shader.has(key):
		var s := Shader.new()
		s.code = SHADER.code.replace("#define SLOTS 24", "#define SLOTS %d" % slots).replace("#define SLOPE_MAP 1", "#define SLOPE_MAP %d" % int(slope_map)).replace("#define STACK 0", "#define STACK %d" % int(fast or _few_textures())).replace("#define FAST 0", "#define FAST %d" % int(fast)).replace("#define DISPLAYS 1", "#define DISPLAYS %d" % int(displays)).replace("#define SEA 0", "#define SEA %d" % int(sea)).replace("#define HARD 0", "#define HARD %d" % int(hard))
		if fast:
			s.code = s.code.replace("#define TINT 1", "#define TINT %d" % int(tint)).replace("#define LIGHTPROOF 0", "#define LIGHTPROOF %d" % int(sky_fixed))
		_ground_shader[key] = s
	return _ground_shader[key]


static var _finished_images := {} ## Texture -> image for the stack, only until it is built.

## Converts a ground texture to the format of the stack. The app does this beforehand image by image to show the progress.
static func prepare_image(t: Texture2D) -> void:
	const RIM := 1024
	if _finished_images.has(t):
		return
	var image: Image = t.get_image().duplicate() if t.get_image() else null
	if image == null or (image.is_compressed() and image.decompress() != OK):
		image = Image.create_empty(RIM, RIM, false, Image.FORMAT_RGBA8)
		image.fill(Color(0.5, 0.5, 0.5))
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	if image.get_size() != Vector2i(RIM, RIM):
		image.resize(RIM, RIM, Image.INTERPOLATE_CUBIC)
	image.generate_mipmaps()
	_finished_images[t] = image


## All textures that are in the stack with everything_ready.
static func all_ground_textures(a: TerrainAppearance) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	for i in a.grounds():
		out.append(a.read(i, &"texture_image") if a.read(i, &"texture_image") or i >= TerrainAppearance.IS_FIXED else GROUND_TEXTURES[i])
	for kind in a.slopes():
		if kind >= TerrainAppearance.SLOPE_FIXED:
			out.append(a.read(TerrainAppearance.SLOPE + kind - TerrainAppearance.SLOPE_FIXED, &"texture_image"))
		elif kind > 0:
			var replacement: Texture2D = a.read(TerrainAppearance.SLOPE_REPLACEMENT + kind, &"texture_image")
			out.append(replacement if replacement else load("res://addons/terrain_editor/grounds/slope_%s.res" % TerrainAppearance.SLOPE_KINDS[kind].file))
	return out.filter(func(t: Texture2D) -> bool: return t != null)


## Is this stack already built?
static func has_stack_with(t: Texture2D) -> bool:
	return _slope_layer_count.keys().any(func(list: Array) -> bool: return list.has(t))


## The relief of a custom texture, packed as in the appearance. That way the computer calculates it and not the tablet.
static func pack_relief(a: TerrainAppearance, index: int) -> PackedByteArray:
	if a.relief_data.has(index):
		return a.relief_data[index][1]
	if a.read(index, &"texture_image") == null or a.read(index, &"relief") <= 0.0:
		return PackedByteArray()
	var image := Relief.from_images(a.read(index, &"texture_image"), a.read(index, &"normal_image"), a.read(index, &"height_image"))
	return _pack_relief(image) if image else PackedByteArray()


static func _pack_relief(image: Image) -> PackedByteArray:
	var small := image.duplicate() as Image
	small.clear_mipmaps()
	small.convert(Image.FORMAT_RGB8)
	return small.save_webp_to_buffer(true, 0.93)


static func _get_slope_textures(textures: Array[Texture2D]) -> Texture2DArray:
	if textures.is_empty():
		return null
	if _slope_layer_count.has(textures):
		return _slope_layer_count[textures]
	if _slope_layer_count.size() > 3: # Don't collect endlessly when trying things out in the editor.
		_slope_layer_count.clear()
	var images: Array[Image] = []
	for t in textures:
		prepare_image(t)
		images.append(_finished_images[t])
	_finished_images.clear() # From here on they are in graphics memory.
	var layers_mask := Texture2DArray.new()
	if layers_mask.create_from_images(images) != OK:
		return null
	_slope_layer_count[textures.duplicate()] = layers_mask
	return layers_mask


## Assembles the relief maps: first the eight included ones, then those of custom textures and slopes.
func _apply_relief(a: TerrainAppearance, slopes: Array[Dictionary]) -> void:
	var layers_list := PackedInt32Array()
	var depths := PackedFloat32Array()
	var custom_items := []
	for slot in TerrainAppearance.IS_FIXED + TerrainAppearance.CUSTOM_MAX:
		var i := _slots[slot] if slot < _slots.size() else 0
		var there := slot < _slots.size()
		var texture_image: Texture2D = a.read(i, &"texture_image") if there else null
		var strength: float = a.read(i, &"relief") if there and relief else 0.0
		if strength <= 0.0 or (i >= TerrainAppearance.IS_FIXED and texture_image == null):
			layers_list.append(-1)
			depths.append(0.0)
		elif texture_image:
			layers_list.append(TerrainAppearance.IS_FIXED + custom_items.size())
			depths.append(CUSTOM_DEPTH * strength)
			custom_items.append([i, texture_image, a.read(i, &"normal_image"), a.read(i, &"height_image")])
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
	_material.set_shader_parameter(&"slope_relief_layers", slope_layers)
	_material.set_shader_parameter(&"slope_relief_depths", slope_depths)
	_material.set_shader_parameter(&"slope_relief_strengths", slope_strengths)
	if remember_relief: # Don't keep saving reliefs of removed textures.
		for ground: int in a.relief_data.keys():
			if (ground >= TerrainAppearance.IS_FIXED and a.custom_entry(ground) == null) or a.read(ground, &"texture_image") == null:
				a.relief_data.erase(ground)
				a.modified = true
	var strengths := PackedFloat32Array()
	for i in layers_list.size():
		strengths.append(depths[i] / (CUSTOM_DEPTH if layers_list[i] >= TerrainAppearance.IS_FIXED else GROUND_DEPTHS[mini(i, 7)]) if layers_list[i] >= 0 else 0.0)
	_material.set_shader_parameter(&"relief_layers", layers_list)
	_material.set_shader_parameter(&"relief_depths", depths)
	_material.set_shader_parameter(&"relief_strengths", strengths)
	_material.set_shader_parameter(&"parallax_range", parallax_range if parallax and relief else 0.0)
	_material.set_shader_parameter(&"relief", _get_relief(custom_items, a) if relief else null)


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
	var there: Array = a.relief_data.get(image[0], ["", PackedByteArray()])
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
		var image: Image = texture_image.get_image().duplicate() if texture_image.get_image() else null
		if image and (not image.is_compressed() or image.decompress() == OK):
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
	_load_more_grounds(n)
	var groups := 0
	for k in 4:
		var field: PackedByteArray = [data.ground_c, data.ground_d, data.ground_e, data.ground_f][k]
		if field and field.count(0) < field.size():
			groups |= 1 << k
	if groups != _custom_groups:
		_custom_groups = groups
		if not everything_ready:
			_refresh_appearance() # Textures and shader for the grounds painted now.
	if data.ground_c.is_empty():
		_texture_c = null
		_texture_d = null
	elif _texture_c == null:
		_texture_c = ImageTexture.create_from_image(_image(data.ground_c, Image.FORMAT_RGBA8, n))
		_texture_d = ImageTexture.create_from_image(_image(data.ground_d, Image.FORMAT_RGBA8, n))
	else:
		_texture_c.update(_image(data.ground_c, Image.FORMAT_RGBA8, n))
		_texture_d.update(_image(data.ground_d, Image.FORMAT_RGBA8, n))
		return
	_material.set_shader_parameter(&"ground_c", _texture_c)
	_material.set_shader_parameter(&"ground_d", _texture_d)


func _load_more_grounds(n: int) -> void:
	var was_there := _texture_more != null
	if data.ground_e.is_empty():
		_texture_more = null
	else:
		var images: Array[Image] = [_image(data.ground_e, Image.FORMAT_RGBA8, n), _image(data.ground_f, Image.FORMAT_RGBA8, n)]
		if was_there and _texture_more.get_width() == n:
			for i in 2:
				_texture_more.update_layer(images[i], i)
			return
		_texture_more = Texture2DArray.new()
		_texture_more.create_from_images(images)
	_material.set_shader_parameter(&"ground_more", _texture_more)
	_material.set_shader_parameter(&"with_more_grounds", _texture_more != null)


static func _all_slopes(a: TerrainAppearance) -> PackedByteArray:
	return PackedByteArray(Array(a.slopes()).map(func(kind: int) -> int: return kind + 1))


func _load_slope_kinds(n: int) -> void:
	var used := PackedByteArray()
	for value in range(1, 1 + TerrainAppearance.SLOPE_FIXED + TerrainAppearance.SLOPE_MAX) if data.slope_kind else []:
		if data.slope_kind.has(value):
			used.append(value)
	if everything_ready:
		used = _all_slopes(appearance if appearance else TerrainAppearance.new())
	var covered := data.slope_coverage.count(0) < data.slope_coverage.size()
	var hard := data.road_edge.count(0) < data.road_edge.size()
	var without := _texture_slope == null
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
	_material.set_shader_parameter(&"slope_map", _texture_slope)
	if used != _slope_used or without != (_texture_slope == null) or hard != _hard_edges:
		_slope_used = used
		_hard_edges = hard
		_refresh_appearance() # Loads newly used textures and releases others again.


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

## "whole": an adjacent map has sent word. Then it must not go back again, otherwise it never stops.
func _remember_sea_blocks(region: Rect2i, whole: bool, has_entry: bool) -> void:
	if not has_entry:
		return
	for i in _blocks_in(region) if whole else _blocks_at_sea(region):
		if i not in _sea_blocks:
			_sea_blocks.append(i)


## Waits for a running measurement to finish; its result no longer counts.
func _discard_measurement() -> void:
	if _sea_run and _sea_run.index >= 0:
		WorkerThreadPool.wait_for_task_completion(_sea_run.index)
	_sea_run = {}


## Measures the sea again after a change if it is affected. Returns the blocks whose water surface is no longer correct
## afterwards: a new shoreline also changes the waves farther out.
func _measure_sea(region: Rect2i) -> PackedInt32Array:
	if _sea and not _sea.concerns(data, region.grow(1).intersection(data.everything())):
		return PackedInt32Array()
	return _blocks_at_sea(region) if _check_sea() else PackedInt32Array()


## The blocks whose waves have changed with this region. Also notifies the adjacent maps.
func _blocks_at_sea(region: Rect2i) -> PackedInt32Array:
	var edge := roundi(Sea.BROAD / CELL) + 2
	# When painting at the edge, the waves next door should be right too. Farther in, nothing changes there.
	if (Engine.is_editor_hint() or only_draw) and not data.everything().encloses(region.grow(edge)):
		for t in _sea_next_door:
			if is_instance_valid(t) and t._is_ready and t._sea:
				if t.sea_later:
					t._whole_sea = true
				else:
					t._rebuild_sea()
	return _blocks_in(region, edge)


## Catches up on part of what sea_later has postponed, at most a few milliseconds per call. False when
## nothing is left to do.
func catch_up_sea() -> bool:
	if _sea_run:
		if _sea_run.index >= 0:
			if not WorkerThreadPool.is_task_completed(_sea_run.index):
				return true
			WorkerThreadPool.wait_for_task_completion(_sea_run.index)
		else:
			var until := Time.get_ticks_usec() + 4000
			while _sea_run.measurement.further():
				if Time.get_ticks_usec() > until:
					return true
		var course := _sea_run
		_sea_run = {}
		_remember_sea_blocks(course.region, course.whole, _adopt_sea(course.measurement))
		return true
	if _sea_open.has_area() or _whole_sea:
		var region := data.everything() if _whole_sea else _sea_open
		var whole := _whole_sea
		var required := whole or _sea == null or _sea.concerns(data, region.grow(1).intersection(data.everything()))
		_sea_open = Rect2i()
		_whole_sea = false
		if required:
			# It calculates with copies, because the next stroke may already begin before this is finished.
			var measurement := _prepare_measurement(true)
			if measurement == null:
				_remember_sea_blocks(region, whole, _adopt_sea(null))
				return not _sea_blocks.is_empty()
			_sea_run = { measurement = measurement, region = region, whole = whole, index = -1 }
			if sea_in_background and not measurement._source.next_door.is_valid(): # Adjacent maps can only be queried here.
				_sea_run.index = WorkerThreadPool.add_task(func() -> void:
					while measurement.further():
						pass)
			return true
		return not _sea_blocks.is_empty()
	var end_point := Time.get_ticks_usec() + 4000
	while _sea_blocks and Time.get_ticks_usec() < end_point:
		_build_water(_sea_blocks[-1])
		_sea_blocks.resize(_sea_blocks.size() - 1)
	return not _sea_blocks.is_empty()


## Measures the sea again. Returns whether there is or was one.
func _check_sea() -> bool:
	_discard_measurement() # Otherwise an older state would arrive later.
	var measurement := _prepare_measurement()
	while measurement and measurement.further():
		pass
	return _adopt_sea(measurement)


## Starts a measurement, null without sea. With "copy" the map may change before it is finished.
func _prepare_measurement(copy := false) -> RefCounted:
	_sea_next_door = _maps_next_door() if data.water_kind.count(TerrainData.WaterKind.SEA) else ([] as Array[TerrainWorld])
	var neighbors: Array[Dictionary] = []
	for t in _sea_next_door:
		var dist := global_transform.affine_inverse() * t.global_position + Vector3.ONE * (data.size - t.data.size) * 0.5
		if t.global_basis.is_equal_approx(Basis.IDENTITY) and global_basis.is_equal_approx(Basis.IDENTITY) and is_equal_approx(dist.x, roundf(dist.x)) and is_equal_approx(dist.z, roundf(dist.z)):
			neighbors.append({ data = _for_sea(t.data) if copy else t.data, dist = Vector2i(roundi(dist.x), roundi(dist.z)) })
	var d := _for_sea(data) if copy else data
	if neighbors.size() == _sea_next_door.size():
		return Sea.begin(d, sea_wave_height, Callable(), neighbors)
	# An adjacent map is rotated or shifted. Then every point has to be queried individually.
	return Sea.begin(d, sea_wave_height, _ground_next_door.bind(_sea_next_door))


## A copy with only what the measurement needs.
static func _for_sea(d: TerrainData) -> TerrainData:
	var out := TerrainData.new()
	out.size = d.size
	out.heights = d.heights.duplicate()
	out.water = d.water.duplicate()
	out.water_kind = d.water_kind.duplicate()
	return out


func _adopt_sea(create_new: RefCounted) -> bool:
	var before := _sea
	_sea = create_new if create_new and create_new.is_sea() else null
	var had := _texture_dampness != null
	_texture_dampness = null
	if _sea and not is_fast() and not _few_textures():
		_texture_dampness = ImageTexture.create_from_image(_image(_sea.dampness(data), Image.FORMAT_R8, data.points()))
	_material.set_shader_parameter(&"dampness", _texture_dampness)
	if had != (_texture_dampness != null) and _tiles:
		_choose_shader()
	_apply_waves()
	if Engine.is_editor_hint():
		set_process(_sea != null)
	return _sea != null or before != null


## Maps that are so close that their shore helps determine the waves here.
func _maps_next_door() -> Array[TerrainWorld]:
	var out: Array[TerrainWorld] = []
	if not is_inside_tree():
		return out
	for t: TerrainWorld in get_tree().get_nodes_in_group(&"terrain_world"):
		if t == self or t.data == null or t.get_world_3d() != get_world_3d():
			continue
		var dist := (t.global_position - global_position).abs()
		var target_value := (data.size + t.data.size) * 0.5 + 0.1
		if dist.x < target_value and dist.z < target_value and dist.y < 1.0:
			out.append(t)
	return out


## Ground, water level and kind of water on the adjacent maps; z is -1 where there is none.
func _ground_next_door(pos: Vector2, other: Array[TerrainWorld]) -> Vector3:
	var world := to_global(Vector3(pos.x, 0, pos.y))
	for t in other:
		var p := t._local(world)
		if t.data.is_on_map(p):
			var dist := t.global_position.y - global_position.y
			var mirror := t.data.water_at(p)
			return Vector3(t.data.height_at(p) + dist, mirror + dist if mirror > NO_WATER else NO_WATER, maxi(t.data.water_kind_at(p), 0))
	return Vector3(0, NO_WATER, -1)


## While loading, the maps do not know each other yet. After that the waves also match across the border.
func _check_sea_at_borders() -> void:
	for t in _maps_next_door() + ([self] as Array[TerrainWorld]):
		if t._sea and t._maps_next_door() != t._sea_next_door:
			t._rebuild_sea()


func _rebuild_sea() -> void:
	if _check_sea():
		for i in _water.size():
			_build_water(i)


## How many waves have reached the shore since the start. All maps count by the same clock.
func _sea_beat() -> float:
	return Waves.clock_time * sea_tempo / sea_wave_spacing


func _apply_waves() -> void:
	for m: ShaderMaterial in [_water_material, _material]:
		if m:
			m.set_shader_parameter(&"sea_height", sea_wave_height if _sea else 0.0)
			m.set_shader_parameter(&"sea_length", sea_wave_spacing)


func _set_wave_height(value: float) -> void:
	sea_wave_height = value
	if _is_ready:
		_rebuild_sea()


func _set_wave_spacing(value: float) -> void:
	sea_wave_spacing = value
	_apply_waves()


## Builds the water surface of a block, only where the water level is above the bed.
func _build_water(block: int) -> void:
	var display := _water[block]
	var w := data.water
	if w.is_empty():
		display.mesh = null
		_water_state.erase(block)
		return
	var h := data.heights
	var n := data.points()
	var per := roundi(grid_size / CELL)
	var start := Vector2i(_tile_start(block) / CELL)
	var half := data.size * 0.5
	var falls := _falls_at(block)
	# A stroke often touches blocks where nothing has changed about the water. Those stay as they are.
	var wet := PackedByteArray() ## Per row, whether water is stored there.
	var state := [falls, _sea.state(start, start + Vector2i.ONE * per) if _sea else []]
	for z in range(start.y - 1, start.y + per + 2):
		var text_row := clampi(z, 0, n - 1) * n
		var of := text_row + maxi(start.x - 1, 0)
		var until := text_row + mini(start.x + per + 2, n)
		var mirror := w.slice(of, until)
		wet.append(int(mirror.count(NO_WATER) < mirror.size()))
		if _sea:
			var beach: PackedFloat32Array = _sea.land_path.slice(of, until)
			if beach.count(Sea.LAND) < beach.size():
				wet[-1] = 1
				state.append_array([beach, _sea.land_ridge.slice(of, until)])
		if wet[-1]:
			state.append_array([z, mirror, data.water_kind.slice(of, until), h.slice(of, until), data.current_x.slice(of, until), data.current_z.slice(of, until)])
	var imprint := hash(state)
	if _water_state.get(block) == imprint:
		return
	_water_state[block] = imprint
	display.mesh = null
	var points := PackedVector3Array()
	var depths := PackedVector2Array()
	var gradient := PackedVector2Array()
	var normals := PackedVector3Array()
	var before := PackedFloat32Array()
	var afterwards := PackedFloat32Array()
	var river := PackedFloat32Array()
	var indices := PackedInt32Array()
	# Fetched once instead of for every point: when painting at the sea, this runs tens of thousands of times per frame.
	var sea := _sea != null
	var land_path := _sea.land_path if sea else PackedFloat32Array()
	var land_ridge := _sea.land_ridge if sea else PackedFloat32Array()
	var land_mirror := _sea.land_mirror if sea else PackedFloat32Array()
	var land_force := _sea.land_force if sea else PackedFloat32Array()
	var kinds := data.water_kind
	const POND := TerrainData.WaterKind.POND
	var with_kind := not kinds.is_empty() # Maps from old versions have none.
	var flows := not data.current_x.is_empty()
	var wide := per + 1
	var number_ids := PackedInt32Array() ## Per grid point of the block, its number in the mesh; -1: none yet.
	number_ids.resize(wide * wide)
	number_ids.fill(-1)
	var supplemented := {} ## Added corners can lie at different heights in neighboring cells and then count separately.
	var corners := PackedInt32Array([0, 0, 0, 0])
	for z in range(start.y, start.y + per):
		if not wet[z - start.y + 1] and not wet[z - start.y + 2]:
			continue
		for x in range(start.x, start.x + per):
			var i := z * n + x
			var at_beach := sea and (land_path[i] >= 0.0 or land_path[i + 1] >= 0.0 or land_path[i + n] >= 0.0 or land_path[i + n + 1] >= 0.0)
			var wa := w[i]
			var wb := w[i + 1]
			var wc := w[i + n]
			var wd := w[i + n + 1]
			if not at_beach and not (wa > h[i] or wb > h[i + 1] or wc > h[i + n] or wd > h[i + n + 1]):
				continue
			# At the edge, add missing corners at the height of their neighbors; the shore covers them.
			var replacement := wa
			if wa != wb or wa != wc or wa != wd:
				if _is_step(wa, wb, wc, wd):
					continue # A waterfall plunges down here, it has its own mesh.
				replacement = maxf(maxf(wa, wb), maxf(wc, wd))
			if at_beach and replacement <= NO_WATER:
				for k: int in [i, i + 1, i + n, i + n + 1]:
					if land_path[k] >= 0.0:
						replacement = maxf(replacement, land_mirror[k])
			var clear := with_kind and (kinds[i] >= POND or kinds[i + 1] >= POND or kinds[i + n] >= POND or kinds[i + n + 1] >= POND)
			if clear: # Dry points can still have the kind of a pond that was filled in.
				clear = [i, i + 1, i + n, i + n + 1].any(func(k: int) -> bool: return w[k] > NO_WATER and TerrainData.is_clear(kinds[k]))
			for e in 4:
				var kx := x + (e & 1)
				var kz := z + (e >> 1)
				var k := kz * n + kx
				var y := w[k]
				var filled := y > NO_WATER
				var way := land_path[k] if sea else Sea.LAND
				var slot := (kz - start.y) * wide + kx - start.x
				var index: int
				if filled or way >= 0.0:
					index = number_ids[slot]
					if index < 0:
						number_ids[slot] = points.size()
						if not filled:
							y = land_mirror[k]
				else:
					y = replacement
					var key := Vector2i(k, roundi(y * 20.0))
					index = supplemented.get(key, -1)
					if index < 0:
						supplemented[key] = points.size()
				if index >= 0:
					corners[e] = index
					continue
				corners[e] = points.size()
				var point := Vector3(kx * CELL - half, y, kz * CELL - half)
				points.append(point)
				var lake := Vector4.ZERO # Distance to the shore, strength, outward direction.
				var depth := y - h[k]
				if way >= 0.0:
					depth = y - maxf(h[k], land_ridge[k])
					lake = Vector4(-way, land_force[k], 0.0, 0.0)
				else:
					# Next to a waterfall no shore covers the added corner: there the water fades out invisibly.
					if not filled:
						depth = minf(depth, -0.15)
					for f in falls:
						depth = minf(depth, _slot_at_fall(f, point))
					if sea and y > h[k] and filled and kinds[k] == TerrainData.WaterKind.SEA:
						lake = _sea.values_near(kx, kz)
					elif at_beach:
						depth = minf(y - h[k], -0.15)
				depths.append(Vector2(depth, lake.x))
				var here := w[k]
				var g := Vector2.ZERO
				if kx > 0 and kx < n - 1:
					var left := w[k - 1]
					var right := w[k + 1]
					if left != right and absf(left - here) < STEP_HEIGHT and absf(right - here) < STEP_HEIGHT:
						g.x = left - right
				if kz > 0 and kz < n - 1:
					var top := w[k - n]
					var bottom := w[k + n]
					if top != bottom and absf(top - here) < STEP_HEIGHT and absf(bottom - here) < STEP_HEIGHT:
						g.y = top - bottom
				gradient.append(g / (2.0 * CELL))
				if lake.y > 0.0:
					normals.append(Vector3(lake.z, sqrt(maxf(1.0 - lake.z * lake.z - lake.w * lake.w, 0.0)), lake.w))
				else:
					normals.append(Vector3(g.x, 2.0 * CELL, g.y).normalized())
				if falls:
					_append_current(before, afterwards, falls, point)
				var v := data.current_toward(k) if flows else Vector2.ZERO
				river.append(v.x)
				river.append(v.y)
				river.append(lake.y)
				river.append(1.0 if clear and (not filled or TerrainData.is_clear(kinds[k])) else 0.0)
			indices.append(corners[0])
			indices.append(corners[1])
			indices.append(corners[2])
			indices.append(corners[1])
			indices.append(corners[3])
			indices.append(corners[2])
	if falls.is_empty(): # Zero everywhere: no waterfall nearby.
		before.resize(points.size() * 4)
		afterwards.resize(points.size() * 4)
	if points.is_empty():
		return
	var fields := []
	fields.resize(Mesh.ARRAY_MAX)
	fields[Mesh.ARRAY_VERTEX] = points
	fields[Mesh.ARRAY_NORMAL] = normals
	fields[Mesh.ARRAY_TEX_UV] = depths
	fields[Mesh.ARRAY_TEX_UV2] = gradient
	fields[Mesh.ARRAY_CUSTOM0] = before
	fields[Mesh.ARRAY_CUSTOM1] = afterwards
	fields[Mesh.ARRAY_CUSTOM2] = river
	fields[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	const FOUR := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields, [], {},
			FOUR << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | FOUR << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT | FOUR << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	display.mesh = mesh
	display.extra_cull_margin = sea_wave_height if _sea else 0.0


## Height of the terrain as you see it: the shader splits each cell along the diagonal with the smaller difference.
func _drawn_height(pos: Vector2) -> float:
	var g := (pos + Vector2.ONE * data.size * 0.5) / CELL
	var n := data.points()
	var e := Vector2i(g.floor()).clampi(0, n - 2)
	var t := (g - Vector2(e)).clampf(0.0, 1.0)
	var i := e.y * n + e.x
	var a := data.heights[i]
	var b := data.heights[i + 1]
	var c := data.heights[i + n]
	var d := data.heights[i + n + 1]
	if absf(a - d) < absf(b - c):
		return a + (b - a) * t.x + (d - b) * t.y if t.x > t.y else a + (d - c) * t.x + (c - a) * t.y
	return a + (b - a) * t.x + (c - a) * t.y if t.x + t.y < 1.0 else d + (c - d) * (1.0 - t.x) + (b - d) * (1.0 - t.y)


## Does the water level jump within a cell?
func _is_step(a: float, b: float, c: float, d: float) -> bool:
	var high := maxf(maxf(a, b), maxf(c, d))
	var deep := high
	for w: float in [a, b, c, d]:
		if w > NO_WATER:
			deep = minf(deep, w)
	return high - deep > STEP_HEIGHT


## Water level near a position, seen from the waterfall. NO_WATER if there is nothing there.
func _mirror_around(pos: Vector2, direction: Vector2) -> float:
	for range_m: float in [0.8, 1.3, 1.8]:
		var w := data.water_at(pos + direction * range_m)
		if w > NO_WATER:
			return w
	return NO_WATER


## Collects the visible waterfalls. Without water above and below they disappear by themselves.
## Returns the blocks whose water surface moves differently as a result.
func _search_falls() -> PackedInt32Array:
	var previous := _fall_list
	_fall_list = []
	for i in range(0, data.falls.size(), 4):
		var a := Vector2(data.falls[i], data.falls[i + 1])
		var b := Vector2(data.falls[i + 2], data.falls[i + 3])
		var front_side := TerrainData.right_of(a, b)
		var center := (a + b) * 0.5
		var top := _mirror_around(center, -front_side)
		var bottom := _mirror_around(center, front_side)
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
			for f in _fall_list:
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
		var thick := clampf(depth * 0.85 * pow(tempo, 0.35), 0.25, 2.6) * waterfall_thickness
		thick = minf(thick, maxf((top - bottom) * 0.45, 0.3)) # Small steps stay flat.
		var broad := 0.85 + minf((top - bottom) * 0.07, 0.45) + thick * 0.8
		# On a steep slope the pool is short. It lands in it and not beyond the next edge.
		var basin := 1.0
		while basin < broad + 0.6 and data.water_at(center + front_side * basin) > bottom - STEP_HEIGHT:
			basin += 0.1
		broad = clampf(basin - 0.6, minf(broad, 1.0), broad)
		_fall_list.append({ shore = [_last_shore(center, front_side, -lengthwise, top, (left + right) * 0.5), _last_shore(center, front_side, lengthwise, top, (left + right) * 0.5)], a = a, b = b, front_side = front_side, center = center, top = top, bottom = bottom, thick = thick, broad = broad })
	var out := PackedInt32Array()
	for f in previous + _fall_list:
		if f in previous and f in _fall_list:
			continue
		for i in _water.size():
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


func _reach(f: Dictionary) -> float:
	return f.a.distance_to(f.b) * 0.5 + maxf(FALL_LEAD_TIME, FALL_OUTFLOW + f.broad) + 1.0


func _reaches_to(f: Dictionary, block: int) -> bool:
	return Rect2(_tile_start(block) - Vector2.ONE * data.size * 0.5, Vector2.ONE * grid_size).grow(_reach(f)).has_point(f.center)


func _falls_at(block: int) -> Array[Dictionary]:
	return _fall_list.filter(func(f: Dictionary) -> bool: return _reaches_to(f, block))


## Seconds the water in the river still needs to reach the edge, negative. It gets faster from 0.7 m/s.
static func _time_before(spacing: float) -> float:
	var incline := (FALL_TEMPO - 0.7) / FALL_LEAD_TIME
	if spacing > FALL_LEAD_TIME:
		return _time_before(FALL_LEAD_TIME) - (spacing - FALL_LEAD_TIME) / 0.7
	return log((FALL_TEMPO - incline * spacing) / FALL_TEMPO) / incline


## Motion of a water point before and behind the waterfalls: for each path crosswise position, time, proximity and foam.
static func _append_current(before: PackedFloat32Array, afterwards: PackedFloat32Array, falls: Array[Dictionary], point: Vector3) -> void:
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
			var proximity := (1.0 - smoothstep(FALL_LEAD_TIME * 0.25, FALL_LEAD_TIME, d)) * side
			if proximity > v[2] or v[1] == 0.0:
				v = PackedFloat32Array([crosswise + f.center.x, _time_before(d), proximity, (1.0 - smoothstep(0.0, 3.0, d)) * 0.45 * side])
		elif _in_basin(f, way, point.y):
			# From the impact the water runs forward and, around the ends, away to the outside.
			var rest := Vector2(crosswise - clampf(crosswise, -half, half), maxf(way - f.broad, 0.0))
			var d := rest.length()
			var arc := atan2(rest.x, rest.y + 0.3) * 1.5
			var proximity := 1.0 - smoothstep(0.3, FALL_OUTFLOW, d)
			if proximity > n[2] or n[1] == 0.0:
				# It slows down: the root stretches the pattern close to the impact and compresses it farther out.
				n = PackedFloat32Array([clampf(crosswise, -half, half) + arc + f.center.y, 0.01 + d / 1.6 + d * d * 0.09, proximity, 0])
	before.append_array(v)
	afterwards.append_array(n)


## Distance of a water point to the border of the waterfall, negative beside it and from the edge on. At the edge no bank holds the river any more; its
## corners would otherwise hang in the air beside the sheet.
static func _slot_at_fall(f: Dictionary, point: Vector3) -> float:
	var dist := Vector2(point.x, point.z) - f.center as Vector2
	var way := dist.dot(f.front_side)
	var crosswise := dist.dot(Vector2(f.front_side.y, -f.front_side.x))
	if way < -f.shore[int(crosswise > 0.0)].y or absf(crosswise) > f.a.distance_to(f.b) * 0.5 + 2.0 or not _before_rim(f, way, point.y):
		return INF
	# The last stretch is carried by the sheet alone; there the surface ends in steps.
	return minf(_shore_at(f, crosswise, way) - absf(crosswise), -0.1 - way)


## Height of the visible water surface before the edge, x forward and crosswise in meters. Beside the water, the nearest
## spot toward the center applies. Calculates with the same triangles and added corners as _build_water.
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
		if _is_step(w[0], w[1], w[2], w[3]) or w.any(func(y: float) -> bool: return not _before_rim(f, x, y)):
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
func _build_falls() -> void:
	_new_visibility()
	_falls.mesh = null
	for child in _falls.get_children():
		_falls.remove_child(child)
		child.queue_free()
	_rock_body = null
	var positions := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bounds := PackedVector2Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var body := PackedFloat32Array()
	var back_side := PackedVector3Array()
	var indices := PackedInt32Array()
	var rear := PackedInt32Array() # Back side, only behind the edge.
	for f in _fall_list:
		var front_side: Vector2 = f.front_side
		var top: float = f.top
		var bottom: float = f.bottom
		var broad: float = f.broad
		var drop := top - bottom
		var width: float = f.a.distance_to(f.b)
		var v3 := Vector3(front_side.x, 0, front_side.y)
		var lengthwise := Vector2(front_side.y, -front_side.x)
		var foot := Transform3D(Basis(Vector3(lengthwise.x, 0, lengthwise.y), Vector3.UP, v3), Vector3(f.center.x, bottom + 0.1, f.center.y) + v3 * broad)
		if waterfall_mist and drop > 1.0:
			_falls.add_child(_new_mist(foot, width, drop))
			_falls.add_child(_new_splash(foot, width, drop))
		if not Engine.is_editor_hint():
			_falls.add_child(_new_sound(foot.origin, width, drop))
		# Longitudinal section: x forward, y height. Flat on the river, softly over the edge, then a trajectory.
		const LIP := 0.55
		var slice := PackedVector2Array()
		# Close below another waterfall, the sheet only begins in front of its foot.
		var runup := 2.2
		for another in _fall_list:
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
				clock_time += p.distance_to(slice[z - 1]) / sqrt(FALL_TEMPO * FALL_TEMPO + 9.0 * (top - (p.y + slice[z - 1].y) * 0.5))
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
				var thinner := sqrt(FALL_TEMPO / sqrt(FALL_TEMPO * FALL_TEMPO + 6.0 * fallen * drop))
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
	if waterfall_rocks:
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
	var mesh := ArrayMesh.new()
	const FOUR := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields, [], {}, FOUR)
	for i in range(3, body.size(), 4):
		body[i] = -1.0
	fields[Mesh.ARRAY_VERTEX] = back_side
	fields[Mesh.ARRAY_CUSTOM0] = body
	fields[Mesh.ARRAY_INDEX] = rear
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields, [], {}, FOUR)
	_falls.mesh = mesh
	_falls.extra_cull_margin = 0.6


## Draws all boulders of the waterfalls, in one go per block and shape, and makes them solid in the game.
func _set_chunks() -> void:
	# Per shape: mesh and the transform in which it has a radius of 1.
	var shapes: Array[Array] = []
	for scene in custom_rocks:
		var v := _get_template(scene)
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
	if _needs_collision():
		_rock_body = _new_body()
	for f in _fall_list:
		for b in Rocks.distribute(f, rocks_size, rocks_randomness):
			var moss := clampf((b.tone * 13.7 - floorf(b.tone * 13.7)) * 1.6 - 0.3, 0.0, 1.0)
			var group := Vector2i(_block_at(f.center), b.shape % shapes.size())
			if not groups.has(group):
				groups[group] = []
			groups[group].append([b.pose, Color(f.bottom + global_position.y, f.top + global_position.y, b.tone, moss)])
			if _rock_body:
				var shape := CollisionShape3D.new()
				shape.shape = SphereShape3D.new()
				shape.shape.radius = b.radius * 0.88
				shape.position = b.pose.origin
				_rock_body.add_child(shape)
	if _rock_body:
		_falls.add_child(_rock_body)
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
			m.lod_bias = model_details
			m.multimesh = mm
			if builtin:
				m.material_override = _rock_material
			_falls.add_child(m)
			_append_steps(m, _steps_from_rock(part[0], builtin), 0.0, func(s: Dictionary) -> MultiMeshInstance3D:
				var child := _copy_multimesh(s, mm)
				if builtin:
					child.material_override = s.material
				return child)


## LOD levels of a shape. The built-in rocks have their own shader that can crossfade by itself.
func _steps_from_rock(mesh: Mesh, builtin: bool) -> Array:
	if soft_transition <= 0.0:
		return []
	if not builtin:
		for v: Template in _templates.values():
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
		if not _rock_fades.has(key):
			var m: ShaderMaterial = _rock_material.duplicate()
			for value: Array in [[&"fade_from", s.of], [&"fade_to", s.until], [&"fade_details", model_details], [&"fade_width", soft_transition]]:
				m.set_shader_parameter(value[0], value[1])
			_rock_fades[key] = m
		s.material = _rock_fades[key]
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


func _new_sound(pos: Vector3, width: float, drop: float) -> AudioStreamPlayer3D:
	var sound := AudioStreamPlayer3D.new()
	sound.stream = waterfall_sound if waterfall_sound else _noise_sound()
	sound.position = pos
	sound.bus = waterfall_bus
	# Large waterfalls are louder, can be heard from farther away and sound deeper.
	var momentum := clampf(drop * width / 20.0, 0.1, 2.0)
	sound.volume_db = waterfall_volume + linear_to_db(sqrt(momentum))
	sound.unit_size = 4.0 + momentum * 3.0
	sound.max_distance = 25.0 + momentum * 20.0
	sound.pitch_scale = lerpf(1.25, 0.8, clampf(drop / 8.0, 0.0, 1.0))
	sound.autoplay = true
	return sound


## Three seconds of water noise, calculated once so that the add-on needs no sound file.
static func _noise_sound() -> AudioStreamWAV:
	if _sound:
		return _sound
	const RATE := 22050
	var length_m := RATE * 3
	var fade := RATE / 4
	var randomness := RandomNumberGenerator.new()
	randomness.seed = 11
	var values := PackedFloat32Array()
	values.resize(length_m + fade)
	var deep := 0.0
	var average := 0.0
	for i in values.size():
		var white := randomness.randf_range(-1.0, 1.0)
		deep += (white - deep) * 0.03
		average += (white - average) * 0.25
		values[i] = deep * 2.2 + average * 0.45 + white * 0.05
	var bytes := PackedByteArray()
	bytes.resize(length_m * 2)
	for i in length_m:
		var w := values[i]
		if i < fade: # Crossfade the end into the beginning, then the loop does not click.
			var t := i / float(fade)
			w = w * sqrt(t) + values[length_m + i] * sqrt(1.0 - t)
		bytes.encode_s16(i * 2, int(clampf(w * 0.6, -1.0, 1.0) * 32767.0))
	_sound = AudioStreamWAV.new()
	_sound.format = AudioStreamWAV.FORMAT_16_BITS
	_sound.mix_rate = RATE
	_sound.data = bytes
	_sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_sound.loop_end = length_m
	return _sound


func _set_rocks(value: bool) -> void:
	waterfall_rocks = value
	if _is_ready:
		_build_falls()


func _set_rock_size(value: float) -> void:
	rocks_size = value
	if _is_ready:
		_build_falls()


func _set_rock_randomness(value: int) -> void:
	rocks_randomness = value
	if _is_ready:
		_build_falls()


func _set_custom_rocks(value: Array[PackedScene]) -> void:
	custom_rocks = value
	if _is_ready:
		_build_falls()


func _set_fall_thickness(value: float) -> void:
	waterfall_thickness = value
	if _is_ready:
		for i in _search_falls():
			_build_water(i)
		_build_falls()


func _set_mist(value: bool) -> void:
	waterfall_mist = value
	if _falls:
		_build_falls()


## Invisible walls at the shore. They only block from one side: you can always get out of the water.
func _build_blockers() -> void:
	if _blocker:
		remove_child(_blocker)
		_blocker.queue_free()
	_blocker = null
	if data.water.is_empty():
		return
	var shore := _find_shore()
	_blocker = _new_blocker(_shore_walls(shore, PackedFloat32Array()))
	_set_water_blocks(water_blocks)
	if _blocker:
		_open_bridges(shore)


func _new_blocker(patches: PackedVector3Array) -> StaticBody3D:
	if patches.is_empty():
		return null
	var body := _new_body()
	var shape := CollisionShape3D.new()
	shape.shape = ConcavePolygonShape3D.new()
	(shape.shape as ConcavePolygonShape3D).set_faces(patches)
	body.add_child(shape)
	add_child(body, false, INTERNAL_MODE_BACK)
	return body


## Vertical surface between a and b that only blocks from the "front_side" direction.
func _face(patches: PackedVector3Array, a: Vector2, b: Vector2, bottom: float, top: float, front_side: Vector2) -> void:
	if (b - a).orthogonal().dot(front_side) < 0.0:
		var c := a
		a = b
		b = c
	var a_u := Vector3(a.x, bottom, a.y)
	var a_o := Vector3(a.x, top, a.y)
	var b_u := Vector3(b.x, bottom, b.y)
	var b_o := Vector3(b.x, top, b.y)
	patches.append_array(PackedVector3Array([a_u, b_u, a_o, b_u, b_o, a_o]))


## Traces the line where the water gets deeper than WADING.
## Per segment: start (x, z), end (x, z), direction to the land (x, z), water level.
func _find_shore() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := data.points()
	var h := data.heights
	var w := data.water
	var half := data.size * 0.5
	for z in n - 1:
		for x in n - 1:
			var i := z * n + x
			if w[i] == NO_WATER and w[i + 1] == NO_WATER and w[i + n] == NO_WATER and w[i + n + 1] == NO_WATER:
				continue
			for triangle: Array in [[i, i + 1, i + n], [i + 1, i + n + 1, i + n]]:
				var positions: Array[Vector2] = []
				var deep := Vector2.ZERO
				var flat_amount := Vector2.ZERO
				var mirror := NO_WATER
				for e in 3:
					var a: int = triangle[e]
					var b: int = triangle[(e + 1) % 3]
					var ta := maxf(w[a] - h[a], -1.0) - WADING
					var tb := maxf(w[b] - h[b], -1.0) - WADING
					mirror = maxf(mirror, w[a])
					if (ta > 0.0) != (tb > 0.0):
						var pa := Vector2(a % n, a / n) * CELL - Vector2.ONE * half
						var pb := Vector2(b % n, b / n) * CELL - Vector2.ONE * half
						positions.append(pa.lerp(pb, ta / (ta - tb)))
						deep = pa if ta > 0.0 else pb
						flat_amount = pb if ta > 0.0 else pa
				if positions.size() == 2 and positions[0].distance_squared_to(positions[1]) > 0.0001:
					var crosswise := (positions[1] - positions[0]).orthogonal().normalized()
					if crosswise.dot(flat_amount - deep) < 0.0:
						crosswise = -crosswise
					out.append_array(PackedFloat32Array([positions[0].x, positions[0].y, positions[1].x, positions[1].y, crosswise.x, crosswise.y, mirror]))
	return out


func _shore_walls(shore: PackedFloat32Array, heights: PackedFloat32Array) -> PackedVector3Array:
	var patches := PackedVector3Array()
	for i in shore.size() / 7:
		var k := i * 7
		var top := shore[k + 6] + (heights[i] if heights else FACE)
		_face(patches, Vector2(shore[k], shore[k + 1]), Vector2(shore[k + 2], shore[k + 3]), shore[k + 6] - 1.0, top, Vector2(shore[k + 4], shore[k + 5]))
	return patches


## Makes the wall end below jetties and bridges, otherwise you could not get across.
func _open_bridges(shore: PackedFloat32Array) -> void:
	var blocker := _blocker
	for i in 3: # Jetties and bridges must have arrived in the physics first.
		await get_tree().physics_frame
		if not is_inside_tree() or blocker != _blocker:
			return
	var space := get_world_3d().direct_space_state
	var heights := PackedFloat32Array()
	heights.resize(shore.size() / 7)
	heights.fill(FACE)
	var open := false
	var except: Array[RID] = [_blocker.get_rid(), _body.get_rid()]
	if _rock_body:
		except.append(_rock_body.get_rid())
	if player is CollisionObject3D:
		except.append((player as CollisionObject3D).get_rid())
	for i in heights.size():
		var k := i * 7
		var pos := Vector3((shore[k] + shore[k + 2]) * 0.5, shore[k + 6], (shore[k + 1] + shore[k + 3]) * 0.5)
		var ray := PhysicsRayQueryParameters3D.create(to_global(pos + Vector3.UP * (FACE + 0.1)), to_global(pos), collision_mask | collision_layer, except)
		var hit := space.intersect_ray(ray)
		if hit:
			heights[i] = maxf(to_local(hit.position).y - pos.y - 0.12, -0.5)
			open = true
	if open:
		var shape := _blocker.get_child(0) as CollisionShape3D
		(shape.shape as ConcavePolygonShape3D).set_faces(_shore_walls(shore, heights))


## Call after adding or removing a bridge while the game is running.
func refresh_blockers() -> void:
	_build_blockers()

#endregion

#region Hedges, fences, trees

func _get_template(scene: PackedScene) -> Template:
	if not _templates.has(scene) and supply.has(scene):
		_templates[scene] = supply[scene]
	if not _templates.has(scene):
		_templates[scene] = Template.new(scene)
		_templates[scene].supplement_lods()
		if soft_transition > 0.0:
			_templates[scene].prepare_fades()
			_templates[scene].apply_fades(model_details, soft_transition)
		if everything_ready:
			supply[scene] = _templates[scene]
	return _templates[scene]


## Length of a chain segment in meters.
## With several models, the first one counts.
func length_of(type: TerrainObjectType) -> float:
	if type.scenes.is_empty() or type.scenes[0] == null:
		return 1.0
	var bounds := _get_template(type.scenes[0]).bounds.size
	return maxf(bounds.x if _follows_x(type, _get_template(type.scenes[0])) else bounds.z, 0.1)


func _follows_x(type: TerrainObjectType, template: Template) -> bool:
	return template.along_x if type.long_axis == TerrainObjectType.Axis.AUTOMATIC else type.long_axis == TerrainObjectType.Axis.X


func _build_objects(blocks: Variant) -> void:
	_new_visibility()
	if _curved.size() > 3000: # During long editing sessions, segments deleted long ago pile up.
		_curved.clear()
	var meant := {}
	var arcs := {}
	for i: int in blocks:
		meant[i] = {}
		arcs[i] = {}
	var half := data.size * 0.5
	var latest := _blocks() - 1
	for index in data.types.size():
		var type := data.types[index]
		if type == null or type.scenes.is_empty():
			continue
		var list := data.objects[index]
		var resting_height := _span(type, list) if type.spans and type.kind == TerrainObjectType.Kind.CHAIN else _resting_height.bind(type.floats)
		var limbs := Chain.connect_to(list, type.vertical, resting_height, false, half - Chain.HIT if type.has_round_ends() else 0.0) if type.kind == TerrainObjectType.Kind.CHAIN else {}
		for i in range(0, list.size(), TerrainData.STEP_SIZE):
			var bx := clampi(int((list[i] + half) / grid_size), 0, latest)
			var bz := clampi(int((list[i + 1] + half) / grid_size), 0, latest)
			var block := bz * (latest + 1) + bx
			if not meant.has(block):
				continue
			var pos := Vector2(list[i], list[i + 1])
			if type.kind == TerrainObjectType.Kind.SINGLE:
				_remember_object(meant[block], type, int(list[i + 5]), func(_v: Template) -> Transform3D: return _pose_at_slope(pos, list[i + 2], list[i + 3], type.location) if type.at_slope() else _pose_single(pos, list[i + 2], list[i + 3]))
				continue
			# If the model is shorter than its space, several fill the length.
			var meter := list[i + 4]
			var parts := maxi(1, roundi(meter / length_of(type)))
			var way := Vector2.from_angle(list[i + 2]) * meter / parts
			# A round end takes its space from the segment; the row stays as long as it was drawn.
			var of := 0.0
			var until := 1.0
			var limb: Chain.Limb = limbs.get(i)
			if limb and limb.round_a:
				of = _remember_cap(arcs[block], type, int(list[i + 5]), limb, false, resting_height)
			if limb and limb.round_b:
				until = 1.0 - _remember_cap(arcs[block], type, int(list[i + 5]) + parts - 1, limb, true, resting_height)
			for k in parts:
				if limb and _remember_arc(arcs[block], type, int(list[i + 5]) + k, limb, lerpf(of, until, k / float(parts)), lerpf(of, until, (k + 1.0) / parts), resting_height):
					continue
				var center := pos + way * (k - (parts - 1) * 0.5)
				_remember_object(meant[block], type, int(list[i + 5]) + k, func(v: Template) -> Transform3D: return _pose_chain(v, type, center, list[i + 2], meter / parts, resting_height))
	for block: int in meant:
		var placed := [meant[block], {}]
		for template: Template in arcs[block]:
			placed[1][template] = arcs[block][template].map(func(b: Dictionary) -> Array: return [b.along_x, b.of, b.until, b.pose, b.cap, b.at_end] + (b.limb as Chain.Limb).values())
		if _placed.get(block) == placed:
			continue
		_placed[block] = placed
		if _objects[block]:
			remove_child(_objects[block])
			_objects[block].queue_free()
			_objects[block] = null
		_hittable.erase(block)
		if meant[block] or arcs[block]:
			if remember_hittable:
				_hittable[block] = meant[block].duplicate()
				for template: Template in arcs[block]:
					# For applying decals, the straight segment at the same spot is enough.
					_hittable[block][template] = _hittable[block].get(template, []) + arcs[block][template].map(func(b: Dictionary) -> Transform3D: return b.pose)
			_objects[block] = _build_object_block(meant[block], arcs[block])
			add_child(_objects[block], false, INTERNAL_MODE_BACK)


func _choose_template(type: TerrainObjectType, randomness: int) -> Template:
	var scene := type.scenes[randomness % type.scenes.size()]
	if scene == null:
		return null
	var template := _get_template(scene)
	if type.auto_collision and not type.floats and type.location != TerrainObjectType.Location.SLOPE_CLINGING:
		template.supplement_collision(type.kind == TerrainObjectType.Kind.CHAIN)
	if template.view_distance != type.view_distance:
		template.view_distance = type.view_distance
		template.apply_fades(model_details, soft_transition)
	return template


## Records a segment that bends between the fractions of and bis. false if the model has to stay straight.
func _remember_arc(groups: Dictionary, type: TerrainObjectType, randomness: int, limb: Chain.Limb, of: float, until: float, resting_height: Callable) -> bool:
	var template := _choose_template(type, randomness)
	if template == null:
		return false
	return _append_arc(groups, type, template, limb, of, until, resting_height)


## Records a round end. Returns what fraction of the segment it takes up, 0 if the model cannot be bent.
func _remember_cap(groups: Dictionary, type: TerrainObjectType, randomness: int, limb: Chain.Limb, at_end: bool, resting_height: Callable) -> float:
	var template := _choose_template(type, randomness)
	var shape := _bendable_shape(template, _follows_x(type, template)) if template else null
	if shape == null:
		return 0.0
	var meter := maxf(Vector2(limb.a.x, limb.a.z).distance_to(Vector2(limb.b.x, limb.b.z)), 0.01)
	var deep := minf(shape.radius, meter * (0.3 if limb.round_a and limb.round_b else 0.5))
	var share := deep / meter
	_append_arc(groups, type, template, limb, 1.0 - share if at_end else 0.0, 1.0 if at_end else share, resting_height, deep, at_end)
	return share


func _bendable_shape(template: Template, along_x: bool) -> Chain.Shape:
	var key := [template, along_x]
	if not _bendable.has(key):
		_bendable[key] = Chain.prepare_all(template, along_x)
	return _bendable[key]


## "cap" is the depth of a round end, 0 for an ordinary segment.
func _append_arc(groups: Dictionary, type: TerrainObjectType, template: Template, limb: Chain.Limb, of: float, until: float, resting_height: Callable, cap := 0.0, at_end := false) -> bool:
	var along_x := _follows_x(type, template)
	var shape := _bendable_shape(template, along_x)
	if shape == null:
		return false
	var ends := Chain.frame(limb, of, until, 1)
	var a := Vector2(ends[0].x, ends[0].z)
	var b := Vector2(ends[4].x, ends[4].z)
	if not groups.has(template):
		groups[template] = []
	groups[template].append({ shape = shape, limb = limb, of = of, until = until, along_x = along_x, cap = cap, at_end = at_end,
			pose = _pose_chain(template, type, (a + b) * 0.5, (b - a).angle(), a.distance_to(b), resting_height) })
	return true


func _remember_object(groups: Dictionary, type: TerrainObjectType, randomness: int, pose: Callable) -> void:
	var template := _choose_template(type, randomness)
	if template == null:
		return
	if not groups.has(template):
		groups[template] = []
	groups[template].append(pose.call(template))


func _pose_single(pos: Vector2, rotation: float, scaling: float) -> Transform3D:
	# Lowest point below the trunk, so that nothing floats on a slope.
	var h := data.height_at(pos)
	for dist: Vector2 in [Vector2(0.25, 0), Vector2(-0.25, 0), Vector2(0, 0.25), Vector2(0, -0.25)]:
		h = minf(h, data.height_at(pos + dist))
	return Transform3D(Basis(Vector3.UP, rotation).scaled(Vector3.ONE * scaling), Vector3(pos.x, h, pos.y))


## Rotates a model so that its back is stuck in the slope. On level ground it points anywhere.
func _pose_at_slope(pos: Vector2, rotation: float, scaling: float, location: TerrainObjectType.Location) -> Transform3D:
	const LEVEL := 0.97
	var n := data.normal_around(pos, 0.3)
	var upright := location == TerrainObjectType.Location.SLOPE_UPRIGHT
	var front_side := Vector3(n.x, 0, n.z).normalized()
	var pan := wrapf(rotation, -PI, PI) / PI * SLOPE_PAN
	if n.y > LEVEL:
		front_side = Vector3(cos(rotation), 0, sin(rotation))
		pan = 0.0
	if not upright:
		# Up along the surface. On level ground there is no up, then the random direction counts.
		var up := (-front_side - n * n.dot(-front_side)).normalized()
		front_side = n
		var flat_amount := Basis(up.cross(n), up, n)
		return Transform3D(Basis(n, pan * 0.6) * flat_amount.scaled(Vector3.ONE * scaling), Vector3(pos.x, _drawn_height(pos), pos.y))
	var pose := Basis(Vector3.UP.cross(front_side), Vector3.UP, front_side)
	return Transform3D(Basis(Vector3.UP, pan) * pose.scaled(Vector3.ONE * scaling), Vector3(pos.x, _drawn_height(pos), pos.y))


## What an object rests on: on the ground or just above the water.
func _resting_height(pos: Vector2, floats: bool) -> float:
	var h := data.height_at(pos)
	return maxf(h, data.water_at(pos) + 0.2) if floats else h


## The support for bridges: each spans from one end to the other, higher in the middle by the arch. If the ground
## in between rises above it, the bridge rests on the ground.
func _span(type: TerrainObjectType, list: PackedFloat32Array) -> Callable:
	var bridges: Array[PackedVector2Array] = []
	for i in range(0, list.size(), TerrainData.STEP_SIZE):
		var pos := Vector2(list[i], list[i + 1])
		var half := Vector2.from_angle(list[i + 2]) * list[i + 4] * 0.5
		var here := PackedVector2Array([pos - half, pos + half])
		# If the segment is attached to existing bridges, they become one together. It can also connect two.
		for k in range(bridges.size() - 1, -1, -1):
			var linked := _append_to(bridges[k], here)
			if linked:
				here = linked
				bridges.remove_at(k)
		bridges.append(here)
	var heights: Array[PackedFloat32Array] = []
	for b in bridges:
		var way := PackedFloat32Array([0.0])
		for k in range(1, b.size()):
			way.append(way[-1] + b[k].distance_to(b[k - 1]))
		var of := _resting_height(b[0], type.floats)
		var until := _resting_height(b[-1], type.floats)
		var high := PackedFloat32Array()
		for k in b.size():
			var t := way[k] / maxf(way[-1], 0.01)
			high.append(maxf(lerpf(of, until, t) + 4.0 * t * (1.0 - t) * way[-1] * type.arch, _resting_height(b[k], type.floats)))
		heights.append(high)
	return func(pos: Vector2) -> float:
		var next := INF
		var out := 0.0
		for index in bridges.size():
			var b := bridges[index]
			for k in range(1, b.size()):
				var at := Geometry2D.get_closest_point_to_segment(pos, b[k - 1], b[k])
				var dist := at.distance_squared_to(pos)
				if dist < next:
					next = dist
					out = lerpf(heights[index][k - 1], heights[index][k], b[k - 1].distance_to(at) / maxf(b[k - 1].distance_to(b[k]), 0.001))
		return out


## Joins two paths if their ends meet. Empty if not.
static func _append_to(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	for apply_to_a: bool in [false, true]:
		for apply_to_b: bool in [false, true]:
			var front_side := a.duplicate()
			var rear := b.duplicate()
			if apply_to_a: front_side.reverse()
			if apply_to_b: rear.reverse()
			if front_side[-1].distance_to(rear[0]) <= Chain.HIT:
				return front_side + rear.slice(1)
	return PackedVector2Array()


func _pose_chain(template: Template, type: TerrainObjectType, pos: Vector2, rotation: float, meter: float, resting_height := Callable()) -> Transform3D:
	if resting_height.is_null():
		resting_height = _resting_height.bind(type.floats)
	var along_x := _follows_x(type, template)
	var length_m := maxf(template.bounds.size.x if along_x else template.bounds.size.z, 0.1)
	var half := Vector2.from_angle(rotation) * meter * 0.5
	var a := pos - half
	var b := pos + half
	var of := Vector3(a.x, resting_height.call(a), a.y)
	var until := Vector3(b.x, resting_height.call(b), b.y)
	var way := until - of
	var stretching := way.length() / length_m
	var d := way.normalized()
	var side := Vector3.UP.cross(d).normalized()
	# Vertical chains are sheared: the bottom edge follows the slope, the joints stay closed.
	var top := Vector3.UP if type.vertical else d.cross(side)
	var basis_ := Basis(d * stretching, top, -side) if along_x else Basis(side, top, d * stretching)
	var center := template.bounds.get_center()
	var compensation := Vector3(center.x, 0, 0) if along_x else Vector3(0, 0, center.z)
	return Transform3D(basis_, (of + until) * 0.5 - basis_ * compensation)


func _build_object_block(groups: Dictionary, arcs := {}) -> Node3D:
	var block := Node3D.new()
	var body: StaticBody3D
	for template: Template in arcs:
		# Round ends are bent much more strongly. Drawn separately, they do not hold up the LOD levels of the row.
		for round_shape: bool in [false, true]:
			var here: Array = arcs[template].filter(func(b: Dictionary) -> bool: return (b.cap > 0.0) == round_shape)
			if here:
				_bend_limbs(block, template, here)
		if not _needs_collision():
			continue
		for f in template.shapes.size():
			if body == null:
				body = _new_body()
				block.add_child(body)
			for arc: Dictionary in arcs[template]:
				_add_curved_shape(body, template, f, arc)
	for template: Template in groups:
		var layers_list: Array = groups[template]
		for m in template.meshes.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = template.meshes[m]
			mm.instance_count = layers_list.size()
			for i in layers_list.size():
				mm.set_instance_transform(i, layers_list[i] * template.mesh_layers[m])
			var display := MultiMeshInstance3D.new()
			display.multimesh = mm
			display.lod_bias = model_details
			display.layers |= Decals.PLANE
			if template.view_distance > 0.0:
				display.visibility_range_end = template.view_distance
				display.visibility_range_end_margin = 4.0
			block.add_child(display)
			if template.tiers:
				_append_steps(display, template.tiers[m], template.view_distance, _copy_multimesh.bind(mm))
		if not _needs_collision():
			continue
		for f in template.shapes.size():
			if body == null:
				body = _new_body()
				block.add_child(body)
			for pose: Transform3D in layers_list:
				_add_shape(body, template.shapes[f], pose * template.shape_layers[f])
	return block


## The same copies at the same spots, but with the mesh of this level.
func _copy_multimesh(step_height: Dictionary, template_of: MultiMesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = template_of.use_custom_data
	mm.mesh = step_height.mesh
	mm.instance_count = template_of.instance_count
	var buffer := template_of.buffer
	if buffer:
		mm.buffer = buffer
	else: # Without video output, for instance on a server, there is no buffer.
		for i in template_of.instance_count:
			mm.set_instance_transform(i, template_of.get_instance_transform(i))
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	return m


## Draws all bent segments of a model in one go.
func _bend_limbs(block: Node3D, template: Template, arcs: Array) -> void:
	var shape: Chain.Shape = arcs[0].shape
	var is_missing := []
	for b: Dictionary in arcs:
		b.key = [template, b.along_x, b.of, b.until, b.cap, b.at_end] + (b.limb as Chain.Limb).values()
		if not _curved.has(b.key):
			_curved[b.key] = []
			is_missing.append(b)
	if is_missing:
		# Each segment calculates on its own, which spreads well across all processor cores.
		var finished := []
		finished.resize(is_missing.size())
		var compute := func(i: int) -> void:
			var b: Dictionary = is_missing[i]
			if b.cap > 0.0:
				var round_shape := Chain.cap(b.limb, b.of if b.at_end else b.until, b.at_end, b.cap, shape.radius, shape.pieces)
				finished[i] = [shape.patches.map(func(part: Dictionary) -> Array: return Chain.bend(part, round_shape, true)), b.cap]
				return
			var spots := Chain.frame(b.limb, b.of, b.until, shape.pieces)
			finished[i] = [shape.patches.map(func(part: Dictionary) -> Array: return Chain.bend(part, spots)), Chain.arch(spots)]
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(compute, is_missing.size(), -1, true))
		for i in is_missing.size():
			_curved[is_missing[i].key] = finished[i]
	# In the simple levels every segment is straight. They may only kick in once even that is no longer noticeable.
	var arch := 0.0
	for b: Dictionary in arcs:
		arch = maxf(arch, _curved[b.key][1])
	var mesh := ArrayMesh.new()
	var all_fields := []
	var all_lods := []
	for f in shape.patches.size():
		var part := shape.patches[f]
		var fields := []
		fields.resize(Mesh.ARRAY_MAX)
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var tangents := PackedFloat32Array()
		var corners := PackedInt32Array()
		var template_corners: PackedInt32Array = part.fields[Mesh.ARRAY_INDEX]
		var older_item: Variant = part.fields[Mesh.ARRAY_TANGENT]
		var template_points: int = part.fields[Mesh.ARRAY_VERTEX].size()
		for b: Dictionary in arcs:
			var dist := points.size()
			var curved: Array = _curved[b.key][0][f]
			points.append_array(curved[0])
			normals.append_array(curved[1])
			for i in (curved[2] as PackedVector3Array).size():
				var t: Vector3 = curved[2][i]
				tangents.append_array(PackedFloat32Array([t.x, t.y, t.z, older_item[i * 4 + 3]]))
			for e in template_corners:
				corners.append(dist + e)
			for what: int in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				if part.fields[what] != null:
					if fields[what] == null:
						fields[what] = part.fields[what].duplicate()
					else:
						fields[what].append_array(part.fields[what])
		fields[Mesh.ARRAY_VERTEX] = points
		fields[Mesh.ARRAY_INDEX] = corners
		if normals:
			fields[Mesh.ARRAY_NORMAL] = normals
		if tangents:
			fields[Mesh.ARRAY_TANGENT] = tangents
		var lods := {}
		for deviation: float in part.lods:
			var step_height: PackedInt32Array = part.lods[deviation]
			var all := PackedInt32Array()
			for k in arcs.size():
				var dist := k * template_points
				for e in step_height:
					all.append(dist + e)
			lods[deviation + arch] = all
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields, [], lods)
		all_fields.append(fields)
		all_lods.append(lods)
		mesh.surface_set_material(f, template.meshes[part.mesh].surface_get_material(part.patch_area))
	var display := MeshInstance3D.new()
	display.mesh = mesh
	display.lod_bias = model_details
	display.layers |= Decals.PLANE
	if template.view_distance > 0.0:
		display.visibility_range_end = template.view_distance
		display.visibility_range_end_margin = 4.0
	block.add_child(display)
	if template.tiers and template.tiers.all(func(l: Array) -> bool: return not l.is_empty()):
		_append_steps(display, _steps_in_arc(template, mesh, all_fields, all_lods), template.view_distance, func(s: Dictionary) -> MeshInstance3D:
			var m := MeshInstance3D.new()
			m.mesh = s.mesh
			return m)


func _steps_in_arc(template: Template, mesh: ArrayMesh, fields: Array, lods: Array) -> Array:
	var full_items := fields.map(func(f: Array) -> PackedInt32Array: return f[Mesh.ARRAY_INDEX])
	var thresholds := Fade.choose(lods, full_items)
	var out := []
	# Rounded so that many bends share the same materials.
	var broad := func(k: int) -> float: return ceilf(thresholds[k] * Fade.PIXEL / 4.0) * 4.0 if k < thresholds.size() else 0.0
	for k in thresholds.size():
		var part := ArrayMesh.new()
		for i in fields.size():
			var f: Array = fields[i].duplicate()
			f[Mesh.ARRAY_INDEX] = Fade.corners_at(lods[i], full_items[i], thresholds[k])
			part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f)
			part.surface_set_material(i, template.blend_material(mesh.surface_get_material(i), broad.call(k), broad.call(k + 1)))
		out.append({ mesh = part, of = broad.call(k), until = broad.call(k + 1) })
	template.apply_fades(model_details, soft_transition)
	return out


## Boxes follow the curve in short pieces. Other shapes cannot be bent and stay straight.
func _add_curved_shape(body: StaticBody3D, template: Template, f: int, arc: Dictionary) -> void:
	var box := template.shapes[f] as BoxShape3D
	var pose := template.shape_layers[f]
	if arc.cap > 0.0:
		if f == 0: # A cylinder rounds off the end for the character too.
			var bounds := AABB(pose.origin - box.size * 0.5, box.size) if box and pose.basis.is_equal_approx(Basis.IDENTITY) else template.bounds
			var cylinder := CylinderShape3D.new()
			cylinder.radius = minf(arc.cap, (bounds.size.z if arc.along_x else bounds.size.x) * 0.5)
			cylinder.height = bounds.size.y
			var r := Chain.frame(arc.limb, arc.of if arc.at_end else arc.until, arc.of if arc.at_end else arc.until, 1)
			_add_shape(body, cylinder, Transform3D(Basis.IDENTITY, r[0] + Vector3.UP * bounds.get_center().y))
		return
	var curvature: float = (arc.limb as Chain.Limb).curvature() * (arc.until - arc.of)
	if box == null or curvature < 0.15 or not pose.basis.is_equal_approx(Basis.IDENTITY):
		_add_shape(body, template.shapes[f], arc.pose * pose)
		return
	var axis := 0 if arc.along_x else 2
	var beginning := template.bounds.position[axis]
	var long := maxf(template.bounds.size[axis], 0.1)
	var pieces := clampi(ceili(curvature / 0.2), 2, 5)
	for k in pieces:
		var of: float = (pose.origin[axis] + box.size[axis] * (k / float(pieces) - 0.5) - beginning) / long
		var until: float = of + box.size[axis] / pieces / long
		var r := Chain.frame(arc.limb, lerpf(arc.of, arc.until, of), lerpf(arc.of, arc.until, until), 2)
		var front_side := (r[8] - r[0]).normalized()
		var side := Vector3.UP.cross(front_side).normalized()
		var top: Vector3 = Vector3.UP if (arc.limb as Chain.Limb).vertical else front_side.cross(side)
		var big := box.size
		big[axis] = r[0].distance_to(r[8]) + 0.04
		var piece := BoxShape3D.new()
		piece.size = big
		var crosswise := -pose.origin.z if arc.along_x else pose.origin.x
		_add_shape(body, piece, Transform3D(Basis(front_side, top, -side) if arc.along_x else Basis(side, top, front_side), r[4] + side * crosswise + top * pose.origin.y))


func _add_shape(body: StaticBody3D, shape: Shape3D, pose: Transform3D) -> void:
	var scaling := pose.basis.get_scale()
	var box := shape as BoxShape3D
	if box:
		# Physics does not like non-uniformly scaled shapes, so adjust the box itself.
		var mass := (box.size * scaling).snappedf(0.01)
		if not _boxes.has(mass):
			var create_new := BoxShape3D.new()
			create_new.size = mass
			_boxes[mass] = create_new
		shape = _boxes[mass]
		pose.basis = pose.basis.orthonormalized()
	elif not is_equal_approx(scaling.x, scaling.y) or not is_equal_approx(scaling.y, scaling.z):
		pose.basis = pose.basis.orthonormalized()
	var owner_id := body.create_shape_owner(body)
	body.shape_owner_set_transform(owner_id, pose)
	body.shape_owner_add_shape(owner_id, shape)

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
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields)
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
		_material.set_shader_parameter(&"brush_half_size", half)
		_material.set_shader_parameter(&"brush", Vector4(pos.x + data.size * 0.5, pos.y + data.size * 0.5, radius, 1.0 if angular else 0.0))
		_material.set_shader_parameter(&"brush_color", color)
		_material.set_shader_parameter(&"brush_steepness", steepness)


## Contour lines every so many meters, 0 hides them. Editor only.
func show_contour_lines(spacing: float) -> void:
	if _material:
		_material.set_shader_parameter(&"contour_lines", spacing)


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
	var template := _choose_template(type, randomness) if type and type.scenes else null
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
	_object_preview.transform = _pose_at_slope(pos, rotation, scaling, type.location) if type.at_slope() else _pose_single(pos, rotation, scaling)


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
	if status.has("zones"): layers_mask |= TerrainData.Layer.ZONES
	if status.has("areas"): layers_mask |= TerrainData.Layer.AREAS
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
	if _sea_run:
		_discard_measurement()
		_whole_sea = true
	if hills_occlude:
		_toggle_culling(true)


func _enter_tree() -> void:
	if _is_ready and not Engine.is_editor_hint():
		Areas.make_available(self)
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
