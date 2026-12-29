extends SceneTree
## Renews what the app needs from the add-on's icons: app/symbols.json and its own icon app/icon.png.
## Usage: godot --headless --path . --script res://tools/build_app.gd

const ICONS := "res://addons/terrain_editor/icons"
const RIM := 1024


func _init() -> void:
	var file := FileAccess.open("res://app/symbols.json", FileAccess.WRITE)
	file.store_string(symbols())
	file.close()
	_draw_symbol()
	quit()


## Name -> SVG, one per line.
static func symbols() -> String:
	var text_lines := PackedStringArray()
	var files := DirAccess.get_files_at(ICONS)
	files.sort()
	for name_ in files:
		if name_.get_extension() == "svg":
			text_lines.append("%s: %s" % [JSON.stringify(name_.get_basename()), JSON.stringify(FileAccess.get_file_as_string(ICONS.path_join(name_)).strip_edges())])
	return "{\n" + ",\n".join(text_lines) + "\n}\n"


func _draw_symbol() -> void:
	var mountain := Image.new()
	mountain.load_svg_from_string(FileAccess.get_file_as_string(ICONS + "/terrain.svg"), 45.0)
	mountain.convert(Image.FORMAT_RGBA8)
	var image := Image.create_empty(RIM, RIM, false, Image.FORMAT_RGBA8)
	for y in RIM:
		image.fill_rect(Rect2i(0, y, RIM, 1), Color("#2f6f9f").lerp(Color("#1c2024"), y / float(RIM)))
	image.blend_rect(mountain, Rect2i(Vector2i.ZERO, mountain.get_size()), (Vector2i.ONE * RIM - mountain.get_size()) / 2)
	image.convert(Image.FORMAT_RGB8) # Apple does not accept transparent icons.
	image.save_png("res://app/icon.png")
