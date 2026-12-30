@tool
@icon("icons/foliage.svg")
class_name TerrainFoliageType
extends Resource
## Dense growth for the foliage brush, e.g. flowers, short grass or ferns. Made from models, images or both.

enum Where { LAND, UNDER_WATER }

const CUSTOM_ITEMS := "res://terrain_objects/foliage"
const BUNDLED := "res://addons/terrain_editor/foliage"

@export var name := "New growth": set = _set_name
## Small models. Several are mixed.
@export var models: Array[PackedScene] = []: set = _set_models
## Images with a transparent background. Each becomes a small plant made of crossed planes.
@export var images: Array[Texture2D] = []: set = _set_images
## Plants per square meter at full brush density.
@export_range(0.1, 100.0, 0.1, "or_greater") var density := 3.0: set = _set_density
@export_group("Size")
## Height of plants made from images. Models keep their own size.
@export_range(0.05, 3.0, 0.05, "suffix:m") var image_height := 0.5: set = _set_image_height
@export_range(0.1, 3.0, 0.05) var scale_min := 0.8: set = _set_scale_min
@export_range(0.1, 3.0, 0.05) var scale_max := 1.2: set = _set_scale_max
@export_group("Appearance")
@export var color := Color.WHITE: set = _set_color
## Brightness variation from plant to plant.
@export_range(0.0, 0.5, 0.05) var color_variation := 0.15: set = _set_color_variation
## Strength in the wind. 0 lets models keep their own material.
@export_range(0.0, 1.0, 0.05) var wind := 0.4: set = _set_wind
## Bends away from the character.
@export var bends_away := true: set = _set_bends_away
@export_group("Performance")
@export_range(10.0, 150.0, 5.0, "suffix:m") var view_distance := 50.0: set = _set_view_distance
@export var shadow := false: set = _set_shadow
@export_group("Location")
@export var where := Where.LAND: set = _set_where_value
## Also grows on roads and paths.
@export var on_paths := false: set = _set_on_paths
## Also grows in sand, e.g. dune grass.
@export var on_sand := false: set = _set_on_sand


func is_empty() -> bool:
	return models.is_empty() and images.is_empty()


## If you have customized an included type, your version with the same file name is used.
func valid_revision() -> TerrainFoliageType:
	if resource_path.begins_with(BUNDLED):
		var custom_items := CUSTOM_ITEMS.path_join(resource_path.get_file())
		if ResourceLoader.exists(custom_items):
			var type := load(custom_items) as TerrainFoliageType
			if type:
				return type
	return self


func _set_name(w: String) -> void: name = w; emit_changed()
func _set_models(w: Array[PackedScene]) -> void: models = w; emit_changed()
func _set_images(w: Array[Texture2D]) -> void: images = w; emit_changed()
func _set_density(w: float) -> void: density = w; emit_changed()
func _set_image_height(w: float) -> void: image_height = w; emit_changed()
func _set_scale_min(w: float) -> void: scale_min = w; emit_changed()
func _set_scale_max(w: float) -> void: scale_max = w; emit_changed()
func _set_color(w: Color) -> void: color = w; emit_changed()
func _set_color_variation(w: float) -> void: color_variation = w; emit_changed()
func _set_wind(w: float) -> void: wind = w; emit_changed()
func _set_bends_away(w: bool) -> void: bends_away = w; emit_changed()
func _set_view_distance(w: float) -> void: view_distance = w; emit_changed()
func _set_shadow(w: bool) -> void: shadow = w; emit_changed()
func _set_where_value(w: Where) -> void: where = w; emit_changed()
func _set_on_sand(w: bool) -> void: on_sand = w; emit_changed()
func _set_on_paths(w: bool) -> void: on_paths = w; emit_changed()
