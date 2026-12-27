extends RefCounted
## Eine der Karten im Web-Editor, mit allem, was nur zu ihr gehoert: Terrain, Pinsel, Aufkleber und Linien.
##
## Zeiger und Striche rechnen in gemeinsamen Koordinaten, die Karten selbst in ihren eigenen. lokal() und gemeinsam()
## uebersetzen dazwischen.

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Aufkleberbild := preload("web_aufkleber.gd")
const Linienbild := preload("web_linien.gd")

var terrain: TerrainWelt
var bild: Aufkleberbild
var linien: Linienbild
var pinsel := Pinsel.new()
var ort := Vector3.ZERO ## Mitte der Karte, gezaehlt ab der ersten.
var sichtbar := true

var name := ""
var karte := "" ## Kennung in Godot.
var stand := ""
var ersetzt := false ## Hier wurde eine ganz andere Karte geoeffnet, Godot soll vorher nachfragen.
var ungesendet := false
var striche := 0 ## Zaehlt Aenderungen, damit nach dem Senden klar ist, ob schon wieder etwas dazukam.
var gesendet_bei := 0

var malt := false ## Der laufende Strich hat diese Karte schon erreicht.
var offen := Rect2i() ## Was die Vorschau noch nicht zeigt.
var offen_ebenen := 0


func lokal(p: Vector2) -> Vector2:
	return p - Vector2(ort.x, ort.z)


func gemeinsam(p: Vector2) -> Vector2:
	return p + Vector2(ort.x, ort.z)


func pfad_lokal(pfad: PackedVector2Array) -> PackedVector2Array:
	return Transform2D(0.0, -Vector2(ort.x, ort.z)) * pfad


func pfad_gemeinsam(pfad: PackedVector2Array) -> PackedVector2Array:
	return Transform2D(0.0, Vector2(ort.x, ort.z)) * pfad


func flaeche() -> Rect2:
	return Rect2(gemeinsam(-Vector2.ONE * terrain.daten.groesse * 0.5), Vector2.ONE * terrain.daten.groesse)


func enthaelt(p: Vector2) -> bool:
	return terrain.daten.ist_auf_karte(lokal(p))


func hoehe_bei(p: Vector2) -> float:
	return terrain.daten.hoehe_bei(lokal(p)) + ort.y


func zeige(an: bool) -> void:
	sichtbar = an
	terrain.visible = an
	linien.visible = an


func raeume_ab() -> void:
	linien.queue_free()
	terrain.queue_free() # Die Aufkleber haengen daran.
