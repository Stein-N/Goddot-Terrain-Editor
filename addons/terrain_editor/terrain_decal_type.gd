@tool
@icon("icons/decal.svg")
class_name TerrainDecalType
extends Resource
## A motif for the decal brush, e.g. moss, cracks or tracks. Several images are mixed.

const CUSTOM_ITEMS := "res://terrain_objects/decals"
const BUNDLED := "res://addons/terrain_editor/decals"

@export var name := "New decal": set = _set_name
## Images with a transparent background.
@export var images: Array[Texture2D] = []: set = _set_images
## Normal maps for the images, in the same order. May be left empty.
@export var normal_images: Array[Texture2D] = []: set = _set_normal_images
## Suggested size when the type is selected.
@export_range(0.1, 10.0, 0.05, "suffix:m") var size := 1.0: set = _set_size
## How much the size varies up and down.
@export_range(0.0, 0.8, 0.05) var size_varies := 0.25: set = _set_variation_amount
@export_range(0.05, 1.0, 0.05) var opacity := 1.0: set = _set_opacity
@export var color := Color.WHITE: set = _set_color
@export_group("Orientation")
@export var random_rotation := true: set = _set_rotate
## Turns in the direction of the stroke, e.g. footprints. The top edge of the image points forward.
@export var follows_stroke := false: set = _set_follows
## Spacing while dragging, as a multiple of the size.
@export_range(0.2, 5.0, 0.05) var spacing := 0.8: set = _set_spacing
@export_group("Surface")
## Shines as if wet, e.g. puddles.
@export var wet := false: set = _set_wet
@export_range(5.0, 200.0, 5.0, "suffix:m") var view_distance := 45.0: set = _set_view_distance


## If you have customized an included type, your version with the same file name is used.
func valid_revision() -> TerrainDecalType:
	if resource_path.begins_with(BUNDLED):
		var custom_items := CUSTOM_ITEMS.path_join(resource_path.get_file())
		if ResourceLoader.exists(custom_items):
			var type := load(custom_items) as TerrainDecalType
			if type:
				return type
	return self


func _set_name(w: String) -> void: name = w; emit_changed()
func _set_images(w: Array[Texture2D]) -> void: images = w; emit_changed()
func _set_normal_images(w: Array[Texture2D]) -> void: normal_images = w; emit_changed()
func _set_size(w: float) -> void: size = w; emit_changed()
func _set_variation_amount(w: float) -> void: size_varies = w; emit_changed()
func _set_opacity(w: float) -> void: opacity = w; emit_changed()
func _set_color(w: Color) -> void: color = w; emit_changed()
func _set_rotate(w: bool) -> void: random_rotation = w; emit_changed()
func _set_follows(w: bool) -> void: follows_stroke = w; emit_changed()
func _set_spacing(w: float) -> void: spacing = w; emit_changed()
func _set_wet(w: bool) -> void: wet = w; emit_changed()
func _set_view_distance(w: float) -> void: view_distance = w; emit_changed()
