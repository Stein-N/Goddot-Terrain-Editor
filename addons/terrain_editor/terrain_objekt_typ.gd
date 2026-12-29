@tool
@icon("icons/reihe.svg")
class_name TerrainObjektTyp
extends Resource
## Beschreibt etwas, das sich als Reihe ziehen oder verstreuen laesst, z. B. Stege, Mauern oder Baeume.

## Unter welchem Werkzeug der Typ steht.
enum Kategorie {
	AUTOMATISCH, ## Was schwimmt, ist ein Steg, andere Ketten sind Mauern, alles Uebrige sonstige Objekte.
	STEG,
	BRUECKE,
	MAUER, ## Auch Zaeune.
	BAUM,
	BUSCH, ## Auch Hecken.
	PFLANZE, ## Blumen, Farne und Ranken.
	SONSTIGES, ## Steine, Laternen und alles andere.
}

enum Art {
	KETTE, ## Teile schliessen lueckenlos aneinander an (Hecke, Zaun, Mauer).
	EINZELN, ## Einzelne Objekte mit Abstand und Zufall (Baeume, Buesche).
}

enum Achse {
	AUTOMATISCH, ## Die laengere Seite des Modells.
	X,
	Z,
}

enum Standort {
	BODEN, ## Steht senkrecht auf dem Boden.
	HANG_AUFRECHT, ## Waechst aus dem Hang und richtet sich auf. +Z des Modells zeigt vom Hang weg.
	HANG_ANLIEGEND, ## Liegt am Hang an wie Efeu. +Z zeigt aus der Flaeche heraus, +Y hangaufwaerts.
}

enum Enden {
	AUTOMATISCH, ## Hecken rund, alles andere gerade.
	GERADE,
	RUND, ## Das Modell legt sich im Halbkreis um das Ende.
}

const EIGENE := "res://terrain_objekte"
const MITGELIEFERT := "res://addons/terrain_editor/objekte"

@export var name := "Neues Objekt"
@export var kategorie := Kategorie.AUTOMATISCH: set = _setze_kategorie
## Kleines Bild fuer die Auswahl, in jedem Format, das Godot kennt. Leer: Es zaehlt ein Bild mit dem Namen dieser Datei oder
## des ersten Modells im selben Ordner.
@export_file("*.png", "*.webp", "*.jpg", "*.jpeg", "*.svg", "*.bmp", "*.tga", "*.exr", "*.hdr", "*.dds", "*.ktx") var vorschau := "": set = _setze_vorschau
@export var art := Art.EINZELN: set = _setze_art
## Eine oder mehrere Szenen. Bei mehreren wird zufaellig gewechselt.
@export var szenen: Array[PackedScene] = []: set = _setze_szenen
## Abstand in Metern. Ketten ignorieren ihn und nutzen die Laenge des Modells.
@export_range(0.5, 20.0, 0.1, "suffix:m") var abstand := 3.0
## Welche Seite des Modells bei Ketten der Linie folgt.
@export var laengsachse := Achse.AUTOMATISCH: set = _setze_achse
## Wie die freien Enden einer Kette aussehen.
@export var enden := Enden.AUTOMATISCH: set = _setze_enden
## Bleibt am Hang senkrecht stehen wie eine Mauer, statt sich mit dem Boden zu neigen.
@export var senkrecht := false: set = _setze_senkrecht
## Wo einzelne Objekte wachsen und wie sie sich ausrichten. Ketten ignorieren das.
@export var standort := Standort.BODEN: set = _setze_standort
## Liegt auf dem Wasser statt auf dem Grund, z. B. Stege und Bruecken.
@export var schwimmt := false: set = _setze_schwimmt
## Spannt sich wie eine Bruecke von einem Ende zum anderen, statt Boden und Wasser zu folgen. Nur fuer Ketten.
@export var spannt := false: set = _setze_spannt
## So weit hebt sich die Mitte einer Bruecke, als Anteil ihrer Laenge.
@export_range(0.0, 0.25, 0.01) var woelbung := 0.0: set = _setze_woelbung
## Kleine Dinge wie Blumen in der Ferne weglassen. 0 zeigt sie immer.
@export_range(0.0, 300.0, 5.0, "suffix:m") var sichtweite := 0.0: set = _setze_sichtweite
## Modelle ohne eigene Kollision bekommen eine einfache Form: Ketten eine Box, Einzelne einen Stamm.
@export var auto_kollision := true
@export_group("Zufall")
@export_range(0.1, 3.0, 0.01) var skala_min := 0.9
@export_range(0.1, 3.0, 0.01) var skala_max := 1.15
@export var zufaellig_drehen := true
## Wie weit Objekte von der Linie abweichen duerfen (Anteil am Abstand).
@export_range(0.0, 0.5, 0.01) var versatz := 0.12


## Hast du einen mitgelieferten Typ angepasst, liegt deine Fassung unter gleichem Namen in EIGENE und gilt ueberall.
func gueltige_fassung() -> TerrainObjektTyp:
	if resource_path.begins_with(MITGELIEFERT):
		var eigene := EIGENE.path_join(resource_path.get_file())
		if ResourceLoader.exists(eigene):
			var typ := load(eigene) as TerrainObjektTyp
			if typ:
				return typ
	return self


## Die Kategorie, unter der er wirklich steht.
func gruppe() -> Kategorie:
	if kategorie != Kategorie.AUTOMATISCH:
		return kategorie
	if schwimmt:
		return Kategorie.BRUECKE if spannt else Kategorie.STEG
	return Kategorie.MAUER if art == Art.KETTE else Kategorie.SONSTIGES


## Waechst dieser Typ an Abhaengen statt auf ebenem Boden?
func am_hang() -> bool:
	return art == Art.EINZELN and standort != Standort.BODEN


func hat_runde_enden() -> bool:
	return art == Art.KETTE and (enden == Enden.RUND or (enden == Enden.AUTOMATISCH and gruppe() == Kategorie.BUSCH))


func _setze_enden(w: Enden) -> void: enden = w; emit_changed()
func _setze_standort(w: Standort) -> void: standort = w; emit_changed()
func _setze_art(w: Art) -> void: art = w; emit_changed()
func _setze_szenen(w: Array[PackedScene]) -> void: szenen = w; emit_changed()
func _setze_achse(w: Achse) -> void: laengsachse = w; emit_changed()
func _setze_sichtweite(w: float) -> void: sichtweite = w; emit_changed()
func _setze_senkrecht(w: bool) -> void: senkrecht = w; emit_changed()
func _setze_kategorie(w: Kategorie) -> void: kategorie = w; emit_changed()
func _setze_vorschau(w: String) -> void: vorschau = w; emit_changed()
func _setze_spannt(w: bool) -> void: spannt = w; emit_changed()
func _setze_woelbung(w: float) -> void: woelbung = w; emit_changed()
func _setze_schwimmt(w: bool) -> void: schwimmt = w; emit_changed()
