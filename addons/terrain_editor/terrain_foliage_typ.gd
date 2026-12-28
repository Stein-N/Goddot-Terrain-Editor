@tool
@icon("icons/foliage.svg")
class_name TerrainFoliageTyp
extends Resource
## Dichter Bewuchs fuer den Foliage-Pinsel, z. B. Blumen, kurzes Gras oder Farn. Aus Modellen, Bildern oder beidem.

enum Wo { LAND, UNTER_WASSER }

const EIGENE := "res://terrain_objekte/foliage"
const MITGELIEFERT := "res://addons/terrain_editor/foliage"

@export var name := "Neuer Bewuchs": set = _setze_name
## Kleine Modelle. Mehrere werden gemischt.
@export var modelle: Array[PackedScene] = []: set = _setze_modelle
## Bilder mit durchsichtigem Hintergrund. Jedes wird zu einer kleinen Pflanze aus gekreuzten Flaechen.
@export var bilder: Array[Texture2D] = []: set = _setze_bilder
## Pflanzen je Quadratmeter bei voller Dichte des Pinsels.
@export_range(0.1, 100.0, 0.1, "or_greater") var dichte := 3.0: set = _setze_dichte
@export_group("Groesse")
## Hoehe von Pflanzen aus Bildern. Modelle behalten ihre eigene Groesse.
@export_range(0.05, 3.0, 0.05, "suffix:m") var bild_hoehe := 0.5: set = _setze_bild_hoehe
@export_range(0.1, 3.0, 0.05) var skala_min := 0.8: set = _setze_skala_min
@export_range(0.1, 3.0, 0.05) var skala_max := 1.2: set = _setze_skala_max
@export_group("Aussehen")
@export var farbe := Color.WHITE: set = _setze_farbe
## Helligkeit von Pflanze zu Pflanze.
@export_range(0.0, 0.5, 0.05) var farbvariation := 0.15: set = _setze_farbvariation
## Staerke im Wind. 0 laesst Modellen ihr eigenes Material.
@export_range(0.0, 1.0, 0.05) var wind := 0.4: set = _setze_wind
## Weicht der Spielfigur aus.
@export var weicht_aus := true: set = _setze_weicht_aus
@export_group("Leistung")
@export_range(10.0, 150.0, 5.0, "suffix:m") var sichtweite := 50.0: set = _setze_sichtweite
@export var schatten := false: set = _setze_schatten
@export_group("Standort")
@export var wo := Wo.LAND: set = _setze_wo
## Waechst auch auf Strassen und Wegen.
@export var auf_wegen := false: set = _setze_auf_wegen
## Waechst auch im Sand, z. B. Duenengras.
@export var auf_sand := false: set = _setze_auf_sand


func ist_leer() -> bool:
	return modelle.is_empty() and bilder.is_empty()


## Hast du einen mitgelieferten Typ angepasst, gilt deine Fassung mit gleichem Dateinamen.
func gueltige_fassung() -> TerrainFoliageTyp:
	if resource_path.begins_with(MITGELIEFERT):
		var eigene := EIGENE.path_join(resource_path.get_file())
		if ResourceLoader.exists(eigene):
			var typ := load(eigene) as TerrainFoliageTyp
			if typ:
				return typ
	return self


func _setze_name(w: String) -> void: name = w; emit_changed()
func _setze_modelle(w: Array[PackedScene]) -> void: modelle = w; emit_changed()
func _setze_bilder(w: Array[Texture2D]) -> void: bilder = w; emit_changed()
func _setze_dichte(w: float) -> void: dichte = w; emit_changed()
func _setze_bild_hoehe(w: float) -> void: bild_hoehe = w; emit_changed()
func _setze_skala_min(w: float) -> void: skala_min = w; emit_changed()
func _setze_skala_max(w: float) -> void: skala_max = w; emit_changed()
func _setze_farbe(w: Color) -> void: farbe = w; emit_changed()
func _setze_farbvariation(w: float) -> void: farbvariation = w; emit_changed()
func _setze_wind(w: float) -> void: wind = w; emit_changed()
func _setze_weicht_aus(w: bool) -> void: weicht_aus = w; emit_changed()
func _setze_sichtweite(w: float) -> void: sichtweite = w; emit_changed()
func _setze_schatten(w: bool) -> void: schatten = w; emit_changed()
func _setze_wo(w: Wo) -> void: wo = w; emit_changed()
func _setze_auf_sand(w: bool) -> void: auf_sand = w; emit_changed()
func _setze_auf_wegen(w: bool) -> void: auf_wegen = w; emit_changed()
