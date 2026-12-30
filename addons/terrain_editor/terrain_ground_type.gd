@tool
@icon("icons/road.svg")
class_name TerrainGroundType
extends Resource
## A custom ground, road surface or curb, e.g. a boardwalk or crushed stone. Is part of a TerrainAppearance.

@export var name := "New surface": set = _set_name
@export var texture_image: Texture2D: set = _set_texture
## Types with the same set are together in the selection, for example "City". Empty: none.
@export var group := "": set = _set_group
## Normal map in OpenGL format. Empty: The relief is computed from the height map or texture.
@export var normal_image: Texture2D: set = _set_normal_image
## Height map for the parallax effect, bright is up. Empty: The brightness of the texture is used.
@export var height_image: Texture2D: set = _set_height_image
## Strength of normal map and parallax. 0 leaves the ground smooth.
@export_range(0.0, 3.0, 0.05) var relief := 1.0: set = _set_relief
## Side length of a texture tile.
@export_range(0.5, 16.0, 0.1, "suffix:m") var size := 2.0: set = _set_size
## Used when there is no texture.
@export var color := Color(0.6, 0.55, 0.48): set = _set_color
## Frayed edge as with dirt. Off: smooth edge as with paving.
@export var loose := false: set = _set_loose


func _set_name(w: String) -> void: name = w; emit_changed()
func _set_group(w: String) -> void: group = w.strip_edges(); emit_changed()
func _set_texture(w: Texture2D) -> void: texture_image = w; emit_changed()
func _set_normal_image(w: Texture2D) -> void: normal_image = w; emit_changed()
func _set_height_image(w: Texture2D) -> void: height_image = w; emit_changed()
func _set_relief(w: float) -> void: relief = w; emit_changed()
func _set_size(w: float) -> void: size = w; emit_changed()
func _set_color(w: Color) -> void: color = w; emit_changed()
func _set_loose(w: bool) -> void: loose = w; emit_changed()
