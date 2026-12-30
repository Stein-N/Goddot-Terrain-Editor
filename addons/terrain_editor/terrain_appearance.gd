@tool
@icon("icons/ground.svg")
class_name TerrainAppearance
extends Resource
## Colors and textures of the grounds. Saved as a .tres, an appearance can be shared by all maps.

## The toolbar creates this appearance. New maps adopt it.
const SHARED := "res://terrain_objects/appearance.tres"
const IS_FIXED := 8 ## This many grounds are built in.
const CUSTOM_MAX := 256 ## Custom grounds and roads together. A map uses at most TerrainData.CUSTOM_SLOTS of them.
const SLOPE_MAX := 24 ## Custom slope textures.
## Included textures for slopes. The numbers are stored in the maps, so please only add at the end.
## Number 0 is also the ground "Rock". "depth" is the depth of the relief in meters.
const SLOPE_KINDS: Array[Dictionary] = [
	{ name = "Rock face", file = "rock_face", color = Color(0.54, 0.50, 0.45), depth = 0.30, tile = SLOPE_TILE },
	{ name = "Layered rock", file = "layered_rock", color = Color(0.70, 0.53, 0.38), depth = 0.30, tile = SLOPE_TILE },
	{ name = "Slate", file = "slate", color = Color(0.33, 0.36, 0.41), depth = 0.25, tile = SLOPE_TILE },
	{ name = "Mossy rock", file = "mossy_rock", color = Color(0.42, 0.46, 0.33), depth = 0.30, tile = SLOPE_TILE },
	{ name = "Limestone", file = "limestone", color = Color(0.76, 0.74, 0.69), depth = 0.30, tile = SLOPE_TILE },
	{ name = "Earth bank", file = "earth_bank", color = Color(0.50, 0.38, 0.27), depth = 0.18, tile = SLOPE_TILE },
	{ name = "Ice wall", file = "ice_wall", color = Color(0.66, 0.81, 0.90), depth = 0.22, tile = SLOPE_TILE },
	{ name = "Rubble stone", file = "rubble_stone", color = Color(0.54, 0.50, 0.45), depth = 0.12, tile = 5.0 },
]
const SLOPE_TILE := 10.0 ## Side length of their tiles in meters.
const SLOPE_FIXED := 8
## Custom slope textures are addressed like grounds, their numbers start here.
const SLOPE := 1000
## And from here on whatever has been replaced in the included slope textures. SLOPE_REPLACEMENT + 2 belongs to Slate.
## Rock face has nothing here, it is the ground "Rock".
const SLOPE_REPLACEMENT := 2000
## Included curbs for roads, number 1 is the first one. The numbers are stored in the maps, so please only add at the end.
## "width" is the usual one in meters. How long a tile is follows from the shape of its texture.
const CURB_KINDS: Array[Dictionary] = [
	{ name = "Concrete", file = "concrete", width = 0.2 },
	{ name = "Granite", file = "granite", width = 0.3 },
	{ name = "Cobbles", file = "cobblestones", width = 0.3 },
	{ name = "Bricks", file = "bricks", width = 0.2 },
	{ name = "Sidewalk", file = "sidewalk", width = 1.5 },
]
const CURB_FIXED := 16 ## The first number of the custom curbs, up to there is room for included ones.
const CURB_MAX := 256 ## A map uses at most TerrainData.CUSTOM_SLOTS of them.
## Curbs are addressed like grounds, CURB + 1 is Concrete.
const CURB := 3000

@export_group("Colors")
## Recolor the included textures. No effect on custom textures.
@export var meadow := Color(0.47, 0.70, 0.30): set = _set_meadow
@export var dirt := Color(0.77, 0.64, 0.47): set = _set_dirt
@export var sand := Color(0.90, 0.82, 0.65): set = _set_sand
@export var rock := Color(0.54, 0.50, 0.45): set = _set_rock
@export var forest_floor := Color(0.36, 0.39, 0.21): set = _set_forest_floor
@export var paving := Color(0.72, 0.67, 0.56): set = _set_paving
@export var asphalt := Color(0.43, 0.43, 0.45): set = _set_asphalt
@export var gravel := Color(0.63, 0.58, 0.49): set = _set_gravel
@export var tall_grass := Color(0.30, 0.56, 0.22): set = _set_tall_grass
@export var water_flat := Color(0.42, 0.78, 0.90): set = _set_water_flat
@export var water_deep := Color(0.13, 0.47, 0.80): set = _set_water_deep
## From a depth of about ten meters.
@export var water_deep_sea := Color(0.05, 0.22, 0.50): set = _set_water_deep_sea

@export_group("Custom textures")
## Order: Meadow, Dirt, Sand, Rock, Forest floor, Paving, Asphalt, Gravel.
## Empty slots use the color and the built-in pattern.
@export var textures: Array[Texture2D] = [null, null, null, null, null, null, null, null]: set = _set_textures
## Side length of a texture tile in meters, in the same order.
@export var texture_sizes := PackedFloat32Array([2, 2, 2, 2, 2, 2, 2, 2]): set = _set_texture_sizes
## Normal maps (OpenGL format) and height maps for the custom textures, in the same order.
@export var normal_images: Array[Texture2D] = [null, null, null, null, null, null, null, null]: set = _set_normal_images
@export var height_images: Array[Texture2D] = [null, null, null, null, null, null, null, null]: set = _set_height_images
## Strength of normal map and parallax for each ground, 0 to 3. Also applies to the included textures.
@export var reliefs := PackedFloat32Array([1, 1, 1, 1, 1, 1, 1, 1]): set = _set_reliefs

@export_group("Custom types")
## Custom roads, paths and grounds. The painted maps depend on the order, please do not rearrange.
@export var custom_items: Array[TerrainGroundType] = []: set = _set_custom_grounds
## Custom curbs for roads. The painted maps depend on the order, please do not rearrange.
@export var custom_curbs: Array[TerrainGroundType] = []: set = _set_custom_curbs

@export_group("Slopes")
## All slopes that have nothing else painted on them get this texture.
@export var default_slope := 0: set = _set_default_slope
## Custom textures for slopes. The painted maps depend on the order, please do not rearrange.
@export var custom_slopes: Array[TerrainGroundType] = []: set = _set_custom_slopes
## Replaced textures and relief strengths of the included ones, in the order of default_slope. Empty slots
## stay as they are. To replace Rock face, change Rock in the grounds above.
@export var slope_replacement: Array[TerrainGroundType] = []: set = _set_slope_replacement
## From this steepness on the ground automatically becomes rock. 90 turns this off.
@export_range(10.0, 90.0, 1.0, "suffix:°") var rock_from_angle := 45.0: set = _set_angle


## Precomputed reliefs of custom textures, so the game does not have to compute them on loading: ground -> [identifier, data].
@export_storage var relief_data := {}

var modified := false ## true as long as changes from the toolbar have not been saved.


## All ground numbers in use: first the eight included ones, then the custom ones.
func grounds() -> PackedInt32Array:
	var out := PackedInt32Array(range(IS_FIXED))
	for i in custom_items.size():
		if custom_items[i] and i < CUSTOM_MAX:
			out.append(IS_FIXED + i)
	return out


func custom_entry(ground: int) -> TerrainGroundType:
	if ground >= CURB:
		var i := ground - CURB - CURB_FIXED
		return custom_curbs[i] if i >= 0 and i < custom_curbs.size() else null
	if ground >= SLOPE_REPLACEMENT:
		return slope_replacement[ground - SLOPE_REPLACEMENT] if ground - SLOPE_REPLACEMENT < slope_replacement.size() else null
	if ground >= SLOPE:
		return custom_slopes[ground - SLOPE] if ground - SLOPE < custom_slopes.size() else null
	return custom_items[ground - IS_FIXED] if ground >= IS_FIXED and ground - IS_FIXED < custom_items.size() else null


func free_slot() -> int:
	for i in CUSTOM_MAX:
		if i >= custom_items.size() or custom_items[i] == null:
			return IS_FIXED + i
	return -1


## All usable slope textures: first the included ones, from SLOPE_FIXED on the custom ones.
func slopes() -> PackedInt32Array:
	var out := PackedInt32Array(range(SLOPE_FIXED))
	for i in mini(custom_slopes.size(), SLOPE_MAX):
		if custom_slopes[i]:
			out.append(SLOPE_FIXED + i)
	return out


func slope_name(kind: int) -> String:
	if kind < SLOPE_FIXED:
		return SLOPE_KINDS[kind].name
	var type := custom_entry(SLOPE + kind - SLOPE_FIXED)
	return type.name if type else slope_name(0)


func free_slope() -> int:
	for i in SLOPE_MAX:
		if i >= custom_slopes.size() or custom_slopes[i] == null:
			return SLOPE + i
	return -1


## The numbers of all usable curbs, first the included ones.
func curbs() -> PackedInt32Array:
	var out := PackedInt32Array(range(1, CURB_KINDS.size() + 1))
	for i in mini(custom_curbs.size(), CURB_MAX):
		if custom_curbs[i]:
			out.append(CURB_FIXED + i)
	return out


## How long a tile of a curb is compared to its width.
func curb_ratio(kind: int) -> float:
	var t: Texture2D = read(CURB + kind, &"texture_image") if kind in curbs() else null
	return t.get_width() / float(t.get_height()) if t else 0.0


func free_curb() -> int:
	for i in CURB_MAX:
		if i >= custom_curbs.size() or custom_curbs[i] == null:
			return CURB + CURB_FIXED + i
	return -1


## Shows the names of the slope textures in the inspector instead of their numbers.
func _validate_property(property: Dictionary) -> void:
	if property.name == &"default_slope":
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(Array(slopes()).map(func(kind: int) -> String: return "%s:%d" % [slope_name(kind).replace(",", " ").replace(":", " "), kind]))


## Reads a property of a ground: name, texture_image, normal_image, height_image, relief, size, color, loose.
func read(ground: int, what: StringName) -> Variant:
	if what == &"default_slope":
		return default_slope
	if ground > CURB and ground <= CURB + CURB_KINDS.size():
		var included := CURB_KINDS[ground - CURB - 1]
		return load("res://addons/terrain_editor/grounds/curb_%s.res" % included.file) if what == &"texture_image" else { &"relief": 1.0 }.get(what, included.get(what))
	if ground >= SLOPE_REPLACEMENT and ground < CURB and what != &"texture_set":
		var kind := SLOPE_KINDS[ground - SLOPE_REPLACEMENT]
		var replacement := custom_entry(ground)
		if what == &"name" or (what == &"color" and (replacement == null or replacement.texture_image == null)):
			return kind[what]
		return replacement.get(what) if replacement else { &"relief": 1.0, &"size": kind.tile }.get(what)
	if ground >= IS_FIXED and what != &"texture_set":
		var type := custom_entry(ground)
		return type.get(what) if type else null
	match what:
		&"name": return String(TerrainData.GROUND_NAMES[ground])
		&"texture_image": return textures[ground] if ground < textures.size() else null
		&"size": return texture_sizes[ground] if ground < texture_sizes.size() else 2.0
		&"color": return colors()[ground]
		&"texture_set": return { texture_image = read(ground, &"texture_image"), normal_image = read(ground, &"normal_image"), height_image = read(ground, &"height_image") }
		&"normal_image": return normal_images[ground] if ground < normal_images.size() else null
		&"height_image": return height_images[ground] if ground < height_images.size() else null
		&"relief": return reliefs[ground] if ground < reliefs.size() else 1.0
		&"loose": return ground < 5 or ground == 7
	return null


func assign(ground: int, what: StringName, value: Variant) -> void:
	modified = true
	if what == &"default_slope":
		default_slope = value
		return
	if what == &"texture_set":
		for part: StringName in value:
			assign(ground, part, value[part])
		return
	if ground >= SLOPE_REPLACEMENT and ground < CURB and custom_entry(ground) == null:
		var create_new := TerrainGroundType.new()
		create_new.name = SLOPE_KINDS[ground - SLOPE_REPLACEMENT].name
		create_new.size = SLOPE_KINDS[ground - SLOPE_REPLACEMENT].tile
		var list := slope_replacement.duplicate()
		if list.size() <= ground - SLOPE_REPLACEMENT:
			list.resize(ground - SLOPE_REPLACEMENT + 1)
		list[ground - SLOPE_REPLACEMENT] = create_new
		slope_replacement = list
	if ground >= IS_FIXED:
		if custom_entry(ground):
			custom_entry(ground).set(what, value)
			emit_changed()
		return
	match what:
		&"texture_image":
			var list := textures.duplicate()
			list.resize(IS_FIXED)
			list[ground] = value
			textures = list
		&"size":
			var list := texture_sizes.duplicate()
			while list.size() < IS_FIXED:
				list.append(2.0)
			list[ground] = value
			texture_sizes = list
		&"normal_image", &"height_image":
			var list := (normal_images if what == &"normal_image" else height_images).duplicate()
			list.resize(IS_FIXED)
			list[ground] = value
			if what == &"normal_image":
				normal_images = list
			else:
				height_images = list
		&"relief":
			var list := reliefs.duplicate()
			while list.size() < IS_FIXED:
				list.append(1.0)
			list[ground] = value
			reliefs = list


## Fills a custom slot, or frees it with null. Other slots do not shift.
func set_custom(ground: int, type: TerrainGroundType) -> void:
	modified = true
	var field := &"custom_curbs" if ground >= CURB else &"custom_slopes" if ground >= SLOPE else &"custom_items"
	var slot := ground - (CURB + CURB_FIXED if ground >= CURB else SLOPE if ground >= SLOPE else IS_FIXED)
	var list: Array[TerrainGroundType] = get(field).duplicate()
	if list.size() <= slot:
		list.resize(slot + 1)
	list[slot] = type
	set(field, list)


func colors() -> PackedColorArray:
	return PackedColorArray([meadow, dirt, sand, rock, forest_floor, paving, asphalt, gravel])


func _set_meadow(w: Color) -> void: meadow = w; emit_changed()
func _set_dirt(w: Color) -> void: dirt = w; emit_changed()
func _set_sand(w: Color) -> void: sand = w; emit_changed()
func _set_rock(w: Color) -> void: rock = w; emit_changed()
func _set_forest_floor(w: Color) -> void: forest_floor = w; emit_changed()
func _set_paving(w: Color) -> void: paving = w; emit_changed()
func _set_asphalt(w: Color) -> void: asphalt = w; emit_changed()
func _set_gravel(w: Color) -> void: gravel = w; emit_changed()
func _set_tall_grass(w: Color) -> void: tall_grass = w; emit_changed()
func _set_water_flat(w: Color) -> void: water_flat = w; emit_changed()
func _set_water_deep_sea(w: Color) -> void: water_deep_sea = w; emit_changed()
func _set_water_deep(w: Color) -> void: water_deep = w; emit_changed()
func _set_textures(w: Array[Texture2D]) -> void: textures = w; emit_changed()
func _set_normal_images(w: Array[Texture2D]) -> void: normal_images = w; emit_changed()
func _set_height_images(w: Array[Texture2D]) -> void: height_images = w; emit_changed()
func _set_reliefs(w: PackedFloat32Array) -> void: reliefs = w; emit_changed()
func _set_texture_sizes(w: PackedFloat32Array) -> void: texture_sizes = w; emit_changed()
func _set_default_slope(w: int) -> void: default_slope = w; emit_changed()
func _set_custom_grounds(w: Array[TerrainGroundType]) -> void:
	_observe(custom_items, w)
	custom_items = w
	emit_changed()


func _set_custom_curbs(w: Array[TerrainGroundType]) -> void:
	_observe(custom_curbs, w)
	custom_curbs = w
	emit_changed()


func _set_custom_slopes(w: Array[TerrainGroundType]) -> void:
	_observe(custom_slopes, w)
	custom_slopes = w
	notify_property_list_changed()
	emit_changed()


func _set_slope_replacement(w: Array[TerrainGroundType]) -> void:
	_observe(slope_replacement, w)
	slope_replacement = w
	emit_changed()


func _observe(older_item: Array[TerrainGroundType], newly_found: Array[TerrainGroundType]) -> void:
	for type in older_item:
		if type and type.changed.is_connected(emit_changed):
			type.changed.disconnect(emit_changed)
	for type in newly_found:
		if type and not type.changed.is_connected(emit_changed):
			type.changed.connect(emit_changed)


func _set_angle(w: float) -> void: rock_from_angle = w; emit_changed()
