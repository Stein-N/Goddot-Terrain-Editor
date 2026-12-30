extends Node3D
## Shows how a game queries the map: the ground under the character.

@onready var terrain: TerrainWorld = $TerrainWorld
@onready var player: CharacterBody3D = $Player
@onready var display: Label = $Surface/Ground
@onready var fps: Label = display.duplicate() ## At the top right, looks like the display on the left.


func _ready() -> void:
	fps.name = "Fps"
	$Surface.add_child(fps)
	fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	if OS.has_feature("mobile"):
		$Surface/Help.text = "Left: move, push to the edge to run · Right: swipe to turn the camera · Button jumps"


func _process(_delta: float) -> void:
	fps.text = "%d FPS" % Engine.get_frames_per_second()
	var pos := player.global_position
	display.text = "Ground: %s" % ("tall grass" if terrain.is_tall_grass(pos) else String(terrain.ground_at(pos)))
	display.text += "  ·  Shader%s: %s" % ["" if OS.has_feature("mobile") else " (H)", "fast" if terrain.is_fast() else "full"]

