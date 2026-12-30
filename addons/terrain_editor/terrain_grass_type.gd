@tool
@icon("icons/grass.svg")
class_name TerrainGrassType
extends TerrainFoliageType
## A ready-made grass model for the grass brush, e.g. wheat or reeds. Unlike foliage it counts as grass in the game, and
## the brush sets height, width and density for each spot. "Density" here is only the suggestion when it is selected.

const Template := preload("terrain_template.gd")
const CUSTOM_GRASS := "res://terrain_objects/grass"
const BUNDLED_GRASS := "res://addons/terrain_editor/grass"

## Small image for the selection. Empty: An image named like this file or like the first model in the same folder is used.
@export_file("*.png", "*.webp", "*.jpg", "*.jpeg", "*.svg", "*.bmp", "*.tga", "*.exr", "*.hdr", "*.dds", "*.ktx") var preview := ""

var _high := 0.0


func _init() -> void:
	changed.connect(func() -> void: _high = 0.0)


## Natural height of the tallest model or image, in meters.
func custom_height() -> float:
	if _high <= 0.0:
		_high = image_height if images else 0.0
		for scene in models:
			if scene:
				_high = maxf(_high, Template.new(scene).bounds.end.y)
		_high = maxf(_high, 0.05)
	return _high


## If you have customized an included type, your version with the same file name is used.
func valid_revision() -> TerrainFoliageType:
	if resource_path.begins_with(BUNDLED_GRASS):
		var custom_items := CUSTOM_GRASS.path_join(resource_path.get_file())
		if ResourceLoader.exists(custom_items):
			var type := load(custom_items) as TerrainGrassType
			if type:
				return type
	return self


## Whatever is set elsewhere for grass does not appear in the inspector.
func _validate_property(property: Dictionary) -> void:
	if property.name in [&"where", &"on_paths", &"on_sand", &"view_distance", &"shadow", &"scale_min", &"scale_max"]:
		property.usage = PROPERTY_USAGE_NO_EDITOR
