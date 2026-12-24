@tool
@icon("icons/aufkleber.svg")
class_name TerrainAufkleberTyp
extends Resource
## Ein Motiv fuer den Aufkleber-Pinsel, z. B. Moos, Risse oder Spuren. Mehrere Bilder werden gemischt.

const EIGENE := "res://terrain_objekte/aufkleber"
const MITGELIEFERT := "res://addons/terrain_editor/aufkleber"

@export var name := "Neuer Aufkleber": set = _setze_name
## Bilder mit durchsichtigem Hintergrund.
@export var bilder: Array[Texture2D] = []: set = _setze_bilder
## Normal Maps zu den Bildern, in derselben Reihenfolge. Darf leer bleiben.
@export var normalbilder: Array[Texture2D] = []: set = _setze_normalbilder
## Vorschlag fuer die Groesse, wenn der Typ gewaehlt wird.
@export_range(0.1, 10.0, 0.05, "suffix:m") var groesse := 1.0: set = _setze_groesse
## So stark schwankt die Groesse nach oben und unten.
@export_range(0.0, 0.8, 0.05) var groesse_schwankt := 0.25: set = _setze_schwankung
@export_range(0.05, 1.0, 0.05) var deckkraft := 1.0: set = _setze_deckkraft
@export var farbe := Color.WHITE: set = _setze_farbe
@export_group("Ausrichtung")
@export var zufaellig_drehen := true: set = _setze_drehen
## Dreht sich in Zugrichtung, z. B. Fussspuren. Die Oberkante des Bildes zeigt nach vorn.
@export var folgt_strich := false: set = _setze_folgt
## Abstand beim Ziehen, als Vielfaches der Groesse.
@export_range(0.2, 5.0, 0.05) var abstand := 0.8: set = _setze_abstand
@export_group("Oberflaeche")
## Glaenzt wie nass, z. B. Pfuetzen.
@export var nass := false: set = _setze_nass
@export_range(5.0, 200.0, 5.0, "suffix:m") var sichtweite := 45.0: set = _setze_sichtweite


## Hast du einen mitgelieferten Typ angepasst, gilt deine Fassung mit gleichem Dateinamen.
func gueltige_fassung() -> TerrainAufkleberTyp:
	if resource_path.begins_with(MITGELIEFERT):
		var eigene := EIGENE.path_join(resource_path.get_file())
		if ResourceLoader.exists(eigene):
			var typ := load(eigene) as TerrainAufkleberTyp
			if typ:
				return typ
	return self


func _setze_name(w: String) -> void: name = w; emit_changed()
func _setze_bilder(w: Array[Texture2D]) -> void: bilder = w; emit_changed()
func _setze_normalbilder(w: Array[Texture2D]) -> void: normalbilder = w; emit_changed()
func _setze_groesse(w: float) -> void: groesse = w; emit_changed()
func _setze_schwankung(w: float) -> void: groesse_schwankt = w; emit_changed()
func _setze_deckkraft(w: float) -> void: deckkraft = w; emit_changed()
func _setze_farbe(w: Color) -> void: farbe = w; emit_changed()
func _setze_drehen(w: bool) -> void: zufaellig_drehen = w; emit_changed()
func _setze_folgt(w: bool) -> void: folgt_strich = w; emit_changed()
func _setze_abstand(w: float) -> void: abstand = w; emit_changed()
func _setze_nass(w: bool) -> void: nass = w; emit_changed()
func _setze_sichtweite(w: float) -> void: sichtweite = w; emit_changed()
