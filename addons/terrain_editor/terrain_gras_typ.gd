@tool
@icon("icons/gras.svg")
class_name TerrainGrasTyp
extends TerrainFoliageTyp
## Ein fertiges Grasmodell fuer den Gras-Pinsel, z. B. Weizen oder Schilf. Anders als Foliage zaehlt es im Spiel als Gras, und
## der Pinsel stellt Hoehe, Breite und Dichte je Stelle ein. "Dichte" ist hier nur der Vorschlag beim Auswaehlen.

const Vorlage := preload("terrain_vorlage.gd")
const EIGENES_GRAS := "res://terrain_objekte/gras"
const MITGELIEFERTES_GRAS := "res://addons/terrain_editor/gras"

## Kleines Bild fuer die Auswahl. Leer: Es zaehlt ein Bild mit dem Namen dieser Datei oder des ersten Modells im selben Ordner.
@export_file("*.png", "*.webp", "*.jpg", "*.jpeg", "*.svg", "*.bmp", "*.tga", "*.exr", "*.hdr", "*.dds", "*.ktx") var vorschau := ""

var _hoch := 0.0


func _init() -> void:
	changed.connect(func() -> void: _hoch = 0.0)


## So hoch ist das groesste Modell oder Bild von sich aus, in Metern.
func eigene_hoehe() -> float:
	if _hoch <= 0.0:
		_hoch = bild_hoehe if bilder else 0.0
		for szene in modelle:
			if szene:
				_hoch = maxf(_hoch, Vorlage.new(szene).masse.end.y)
		_hoch = maxf(_hoch, 0.05)
	return _hoch


## Hast du einen mitgelieferten Typ angepasst, gilt deine Fassung mit gleichem Dateinamen.
func gueltige_fassung() -> TerrainFoliageTyp:
	if resource_path.begins_with(MITGELIEFERTES_GRAS):
		var eigene := EIGENES_GRAS.path_join(resource_path.get_file())
		if ResourceLoader.exists(eigene):
			var typ := load(eigene) as TerrainGrasTyp
			if typ:
				return typ
	return self


## Was fuer Gras woanders eingestellt wird, taucht im Inspektor nicht auf.
func _validate_property(eigenschaft: Dictionary) -> void:
	if eigenschaft.name in [&"wo", &"auf_wegen", &"auf_sand", &"sichtweite", &"schatten", &"skala_min", &"skala_max"]:
		eigenschaft.usage = PROPERTY_USAGE_NO_EDITOR
