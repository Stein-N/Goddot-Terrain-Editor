extends SceneTree
## Converts the brush images of Terrain3D (MIT license) into brush shapes. They already ship ready-made with the add-on.
## Usage: godot --headless --path . --script res://tools/build_brushes.gd -- <path to addons/terrain_3d/brushes>

const BrushShape := preload("res://addons/terrain_editor/terrain_brush_shape.gd")
## Target -> [source, fraction of the radius from which it fades out]. The massifs fill their image right into the corners.
const IMAGES := {
	"hill_1": ["hill1", 0.85], "hill_2": ["hill2", 0.85], "cloud": ["smoke", 0.85], "plates": ["acrylic1", 0.85],
	"mountain_1": ["mountain1", 0.85], "mountain_2": ["mountain2", 0.85], "mountain_3": ["mountain3", 0.85], "mountain_4": ["mountain4", 0.85],
	"peak_1": ["peak1", 0.85], "peak_2": ["peak2", 0.7], "peak_3": ["peak3", 0.7], "ring": ["ring1", 0.96],
	"massif_1": ["terrain1", 0.35], "massif_2": ["terrain2", 0.6], "massif_3": ["terrain5", 0.35], "massif_4": ["terrain6", 0.35],
}


func _init() -> void:
	var source := "" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(BrushShape.FOLDER)
	for target: String in IMAGES:
		var image := Image.load_from_file(source.path_join(IMAGES[target][0] + ".exr"))
		if image == null:
			printerr("ERROR: %s is missing in %s" % [IMAGES[target][0], source])
			quit(1)
			return
		image.convert(Image.FORMAT_RF) # As in Terrain3D, only the red channel counts.
		var path := BrushShape.FOLDER + target + ".res"
		ResourceSaver.save(BrushShape.from_image(image, IMAGES[target][1]), path, ResourceSaver.FLAG_COMPRESS)
		print("%-10s %3d KB" % [target, FileAccess.get_size(path) / 1024])
	quit()
