extends SceneTree
## Erneuert, was die App aus den Symbolen des Addons braucht: app/symbole.json und ihr eigenes Symbol app/icon.png.
## Aufruf: godot --headless --path . --script res://tools/app_bauen.gd

const ICONS := "res://addons/terrain_editor/icons"
const KANTE := 1024


func _init() -> void:
	var datei := FileAccess.open("res://app/symbole.json", FileAccess.WRITE)
	datei.store_string(symbole())
	datei.close()
	_zeichne_symbol()
	quit()


## Name -> SVG, eines je Zeile.
static func symbole() -> String:
	var zeilen := PackedStringArray()
	var dateien := DirAccess.get_files_at(ICONS)
	dateien.sort()
	for name_ in dateien:
		if name_.get_extension() == "svg":
			zeilen.append("%s: %s" % [JSON.stringify(name_.get_basename()), JSON.stringify(FileAccess.get_file_as_string(ICONS.path_join(name_)).strip_edges())])
	return "{\n" + ",\n".join(zeilen) + "\n}\n"


func _zeichne_symbol() -> void:
	var berg := Image.new()
	berg.load_svg_from_string(FileAccess.get_file_as_string(ICONS + "/terrain.svg"), 45.0)
	berg.convert(Image.FORMAT_RGBA8)
	var bild := Image.create_empty(KANTE, KANTE, false, Image.FORMAT_RGBA8)
	for y in KANTE:
		bild.fill_rect(Rect2i(0, y, KANTE, 1), Color("#2f6f9f").lerp(Color("#1c2024"), y / float(KANTE)))
	bild.blend_rect(berg, Rect2i(Vector2i.ZERO, berg.get_size()), (Vector2i.ONE * KANTE - berg.get_size()) / 2)
	bild.convert(Image.FORMAT_RGB8) # Apple nimmt keine durchsichtigen Symbole.
	bild.save_png("res://app/icon.png")
