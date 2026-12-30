extends RefCounted
## One of the maps in the web editor, with everything that belongs only to it: terrain, brush, decals and lines.
##
## Pointers and strokes calculate in shared coordinates, the maps themselves in their own. local() and shared()
## convert between them.

const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const DecalImage := preload("web_decal.gd")
const LineEditor := preload("res://addons/terrain_editor/terrain_line_editor.gd")

var terrain: TerrainWorld
var image: DecalImage
var lines: LineEditor
var brush := Brush.new()
var pos := Vector3.ZERO ## Center of the map, counted from the first one.
var in_view := true

var name := ""
var map := "" ## Identifier in Godot.
var state := ""
var replaced := false ## An entirely different map was opened here, Godot should ask first.
var unsent := false
## Still missing in Godot: the map it lies next to, and on which side.
var next_to := ""
var side := 0
var settings := {} ## Properties of the TerrainWorld, see Package.SETTINGS.
var settings_in_godot := {}
var strokes := 0 ## Counts changes so that after sending it is clear whether something new has been added.
var sent_at := 0

var paints := false ## The current stroke has already reached this map.
var open := Rect2i() ## What the preview does not show yet.
var open_layers := 0


func local(p: Vector2) -> Vector2:
	return p - Vector2(pos.x, pos.z)


func shared(p: Vector2) -> Vector2:
	return p + Vector2(pos.x, pos.z)


func path_local(path: PackedVector2Array) -> PackedVector2Array:
	return Transform2D(0.0, -Vector2(pos.x, pos.z)) * path


func path_shared(path: PackedVector2Array) -> PackedVector2Array:
	return Transform2D(0.0, Vector2(pos.x, pos.z)) * path


func patch_area() -> Rect2:
	return Rect2(shared(-Vector2.ONE * terrain.data.size * 0.5), Vector2.ONE * terrain.data.size)


func contains(p: Vector2) -> bool:
	return terrain.data.is_on_map(local(p))


func height_at(p: Vector2) -> float:
	return terrain.data.height_at(local(p)) + pos.y


func show(on: bool) -> void:
	in_view = on
	terrain.visible = on
	lines.visible = on


func clean_up() -> void:
	lines.queue_free()
	terrain.queue_free() # The decals depend on it.
