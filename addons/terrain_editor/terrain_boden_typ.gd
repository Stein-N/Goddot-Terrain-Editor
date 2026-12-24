@tool
@icon("icons/strasse.svg")
class_name TerrainBodenTyp
extends Resource
## Ein eigener Boden oder Strassenbelag, z. B. Holzweg oder Schotter. Liegt in einem TerrainAussehen.

@export var name := "Neuer Belag": set = _setze_name
@export var textur: Texture2D: set = _setze_textur
## Kantenlaenge einer Texturkachel.
@export_range(0.5, 16.0, 0.1, "suffix:m") var groesse := 2.0: set = _setze_groesse
## Wird ohne Textur benutzt.
@export var farbe := Color(0.6, 0.55, 0.48): set = _setze_farbe
## Ausgefranster Rand wie bei Erde. Aus: glatte Kante wie bei Pflaster.
@export var lose := false: set = _setze_lose
@export var randstein := false: set = _setze_randstein


func _setze_name(w: String) -> void: name = w; emit_changed()
func _setze_textur(w: Texture2D) -> void: textur = w; emit_changed()
func _setze_groesse(w: float) -> void: groesse = w; emit_changed()
func _setze_farbe(w: Color) -> void: farbe = w; emit_changed()
func _setze_lose(w: bool) -> void: lose = w; emit_changed()
func _setze_randstein(w: bool) -> void: randstein = w; emit_changed()
