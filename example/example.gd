extends Node3D
## Shows how a game queries the map: the ground under the character and visible monsters from spawn zones.

@onready var terrain: TerrainWorld = $TerrainWorld
@onready var player: CharacterBody3D = $Player
@onready var display: Label = $Surface/Ground
@onready var message: Label = $Surface/Message
@onready var fps: Label = display.duplicate() ## At the top right, looks like the display on the left.


func _ready() -> void:
	fps.name = "Fps"
	$Surface.add_child(fps)
	fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	if OS.has_feature("mobile"):
		$Surface/Help.text = "Left: move, push to the edge to run · Right: swipe to turn the camera · Button jumps"
	for map: TerrainWorld in get_tree().get_nodes_in_group(&"terrain_world"):
		map.area_entered.connect(_area_entered)
	terrain.monster_appeared.connect(func(monster: Node3D, _zone: TerrainSpawnZone) -> void: monster.touches.connect(_touches))


func _process(_delta: float) -> void:
	fps.text = "%d FPS" % Engine.get_frames_per_second()
	var pos := player.global_position
	var grid := Vector2i.ZERO
	for map: TerrainWorld in get_tree().get_nodes_in_group(&"terrain_world"):
		grid += map.visible_grids()
	display.text = "Ground: %s  ·  Monsters nearby: %d  ·  Grid: %d of %d" % ["tall grass" if terrain.is_tall_grass(pos) else String(terrain.ground_at(pos)), terrain.monster().size(), grid.x, grid.y]
	display.text += "  ·  Shader%s: %s" % ["" if OS.has_feature("mobile") else " (H)", "fast" if terrain.is_fast() else "full"]


## Towns and routes painted with the "Area" tool show their name when entered.
func _area_entered(area: TerrainArea) -> void:
	message.text = area.name
	await get_tree().create_timer(2.0).timeout
	if message.text == area.name:
		message.text = ""


## Your battle would start here. Afterwards the monster disappears, and the zone respawns one later.
func _touches(monster: Node3D) -> void:
	message.text = "Battle against %s!" % monster.label
	monster.queue_free()
	await get_tree().create_timer(2.0).timeout
	message.text = ""
