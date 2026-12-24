@tool
@icon("icons/strasse.svg")
class_name TerrainBodenTyp
extends Resource
## Ein eigener Boden oder Strassenbelag, z. B. Holzweg oder Schotter. Liegt in einem TerrainAussehen.

@export var name := "Neuer Belag": set = _setze_name
@export var textur: Texture2D: set = _setze_textur
## Normal Map im OpenGL-Format. Leer: Das Relief wird aus Hoehe oder Textur berechnet.
@export var normalbild: Texture2D: set = _setze_normalbild
## Hoehenkarte fuer den Parallax-Effekt, hell ist oben. Leer: Es zaehlt die Helligkeit der Textur.
@export var hoehenbild: Texture2D: set = _setze_hoehenbild
## Staerke von Normal Map und Parallax. 0 laesst den Boden glatt.
@export_range(0.0, 3.0, 0.05) var relief := 1.0: set = _setze_relief
## Kantenlaenge einer Texturkachel.
@export_range(0.5, 16.0, 0.1, "suffix:m") var groesse := 2.0: set = _setze_groesse
## Wird ohne Textur benutzt.
@export var farbe := Color(0.6, 0.55, 0.48): set = _setze_farbe
## Ausgefranster Rand wie bei Erde. Aus: glatte Kante wie bei Pflaster.
@export var lose := false: set = _setze_lose
@export var randstein := false: set = _setze_randstein


func _setze_name(w: String) -> void: name = w; emit_changed()
func _setze_textur(w: Texture2D) -> void: textur = w; emit_changed()
func _setze_normalbild(w: Texture2D) -> void: normalbild = w; emit_changed()
func _setze_hoehenbild(w: Texture2D) -> void: hoehenbild = w; emit_changed()
func _setze_relief(w: float) -> void: relief = w; emit_changed()
func _setze_groesse(w: float) -> void: groesse = w; emit_changed()
func _setze_farbe(w: Color) -> void: farbe = w; emit_changed()
func _setze_lose(w: bool) -> void: lose = w; emit_changed()
func _setze_randstein(w: bool) -> void: randstein = w; emit_changed()
