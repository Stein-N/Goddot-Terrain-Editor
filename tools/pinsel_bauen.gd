extends SceneTree
## Rechnet die Pinselbilder von Terrain3D (MIT-Lizenz) in Pinselformen um. Sie liegen dem Addon schon fertig bei.
## Aufruf: godot --headless --path . --script res://tools/pinsel_bauen.gd -- <Pfad zu addons/terrain_3d/brushes>

const Pinselform := preload("res://addons/terrain_editor/terrain_pinselform.gd")
## Ziel -> [Quelle, Anteil des Radius, ab dem es ausblendet]. Die Massive fuellen ihr Bild bis zur Ecke.
const BILDER := {
	"huegel_1": ["hill1", 0.85], "huegel_2": ["hill2", 0.85], "wolke": ["smoke", 0.85], "schollen": ["acrylic1", 0.85],
	"berg_1": ["mountain1", 0.85], "berg_2": ["mountain2", 0.85], "berg_3": ["mountain3", 0.85], "berg_4": ["mountain4", 0.85],
	"gipfel_1": ["peak1", 0.85], "gipfel_2": ["peak2", 0.7], "gipfel_3": ["peak3", 0.7], "ring": ["ring1", 0.96],
	"massiv_1": ["terrain1", 0.35], "massiv_2": ["terrain2", 0.6], "massiv_3": ["terrain5", 0.35], "massiv_4": ["terrain6", 0.35],
}


func _init() -> void:
	var quelle := "" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(Pinselform.ORDNER)
	for ziel: String in BILDER:
		var bild := Image.load_from_file(quelle.path_join(BILDER[ziel][0] + ".exr"))
		if bild == null:
			printerr("FEHLER: %s fehlt in %s" % [BILDER[ziel][0], quelle])
			quit(1)
			return
		bild.convert(Image.FORMAT_RF) # Zaehlt wie in Terrain3D nur der rote Kanal.
		var pfad := Pinselform.ORDNER + ziel + ".res"
		ResourceSaver.save(Pinselform.aus_bild(bild, BILDER[ziel][1]), pfad, ResourceSaver.FLAG_COMPRESS)
		print("%-10s %3d KB" % [ziel, FileAccess.get_size(pfad) / 1024])
	quit()
