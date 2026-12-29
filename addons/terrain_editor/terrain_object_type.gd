@tool
@icon("icons/row.svg")
class_name TerrainObjectType
extends Resource
## Describes something that can be drawn as a row or scattered, e.g. jetties, walls or trees.

## The tool under which the type is listed.
enum Category {
	AUTOMATIC, ## Whatever floats is a jetty, other chains are walls, everything else is other objects.
	JETTY,
	BRIDGE,
	WALL, ## Fences too.
	TREE,
	BUSH, ## Hedges too.
	PLANT, ## Flowers, ferns and vines.
	OTHER, ## Stones, lanterns and everything else.
}

enum Kind {
	CHAIN, ## Pieces join together without gaps (hedge, fence, wall).
	SINGLE, ## Single objects with spacing and randomness (trees, bushes).
}

enum Axis {
	AUTOMATIC, ## The longer side of the model.
	X,
	Z,
}

enum Location {
	GROUND, ## Stands upright on the ground.
	SLOPE_UPRIGHT, ## Grows out of the slope and straightens up. +Z of the model points away from the slope.
	SLOPE_CLINGING, ## Clings to the slope like ivy. +Z points out of the surface, +Y up the slope.
}

enum Ends {
	AUTOMATIC, ## Hedges round, everything else straight.
	STRAIGHT,
	ROUND, ## The model wraps around the end in a semicircle.
}

const CUSTOM_ITEMS := "res://terrain_objects"
const BUNDLED := "res://addons/terrain_editor/objects"

@export var name := "New object"
@export var category := Category.AUTOMATIC: set = _set_category
## Small image for the selection, in any format Godot knows. Empty: An image named like this file or
## like the first model in the same folder is used.
@export_file("*.png", "*.webp", "*.jpg", "*.jpeg", "*.svg", "*.bmp", "*.tga", "*.exr", "*.hdr", "*.dds", "*.ktx") var preview := "": set = _set_preview
@export var kind := Kind.SINGLE: set = _set_kind
## One or more scenes. With several, they alternate at random.
@export var scenes: Array[PackedScene] = []: set = _set_scenes
## Spacing in meters. Chains ignore it and use the length of the model.
@export_range(0.5, 20.0, 0.1, "suffix:m") var spacing := 3.0
## Which side of the model follows the line in chains.
@export var long_axis := Axis.AUTOMATIC: set = _set_axis
## What the free ends of a chain look like.
@export var ends := Ends.AUTOMATIC: set = _set_ends
## Stays upright on slopes like a wall instead of tilting with the ground.
@export var vertical := false: set = _set_vertical
## Where single objects grow and how they align. Chains ignore this.
@export var location := Location.GROUND: set = _set_location
## Lies on the water instead of on the bed, e.g. jetties and bridges.
@export var floats := false: set = _set_floats
## Spans from one end to the other like a bridge instead of following ground and water. Only for chains.
@export var spans := false: set = _set_spans
## How far the middle of a bridge rises, as a fraction of its length.
@export_range(0.0, 0.25, 0.01) var arch := 0.0: set = _set_arch
## Leaves out small things such as flowers in the distance. 0 always shows them.
@export_range(0.0, 300.0, 5.0, "suffix:m") var view_distance := 0.0: set = _set_view_distance
## Models without their own collision get a simple shape: chains a box, single objects a trunk.
@export var auto_collision := true
@export_group("Randomness")
@export_range(0.1, 3.0, 0.01) var scale_min := 0.9
@export_range(0.1, 3.0, 0.01) var scale_max := 1.15
@export var random_rotation := true
## How far objects may deviate from the line (as a fraction of the spacing).
@export_range(0.0, 0.5, 0.01) var offset := 0.12


## If you have customized an included type, your version is stored under the same name in CUSTOM_ITEMS and is used everywhere.
func valid_revision() -> TerrainObjectType:
	if resource_path.begins_with(BUNDLED):
		var custom_items := CUSTOM_ITEMS.path_join(resource_path.get_file())
		if ResourceLoader.exists(custom_items):
			var type := load(custom_items) as TerrainObjectType
			if type:
				return type
	return self


## The category it is actually listed under.
func group() -> Category:
	if category != Category.AUTOMATIC:
		return category
	if floats:
		return Category.BRIDGE if spans else Category.JETTY
	return Category.WALL if kind == Kind.CHAIN else Category.OTHER


## Does this type grow on slopes instead of on level ground?
func at_slope() -> bool:
	return kind == Kind.SINGLE and location != Location.GROUND


func has_round_ends() -> bool:
	return kind == Kind.CHAIN and (ends == Ends.ROUND or (ends == Ends.AUTOMATIC and group() == Category.BUSH))


func _set_ends(w: Ends) -> void: ends = w; emit_changed()
func _set_location(w: Location) -> void: location = w; emit_changed()
func _set_kind(w: Kind) -> void: kind = w; emit_changed()
func _set_scenes(w: Array[PackedScene]) -> void: scenes = w; emit_changed()
func _set_axis(w: Axis) -> void: long_axis = w; emit_changed()
func _set_view_distance(w: float) -> void: view_distance = w; emit_changed()
func _set_vertical(w: bool) -> void: vertical = w; emit_changed()
func _set_category(w: Category) -> void: category = w; emit_changed()
func _set_preview(w: String) -> void: preview = w; emit_changed()
func _set_spans(w: bool) -> void: spans = w; emit_changed()
func _set_arch(w: float) -> void: arch = w; emit_changed()
func _set_floats(w: bool) -> void: floats = w; emit_changed()
