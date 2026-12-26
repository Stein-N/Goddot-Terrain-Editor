@tool
@icon("icons/gebiet.svg")
class_name TerrainGebiet
extends Resource
## Ein benanntes Gebiet auf der Karte, z. B. eine Stadt, eine Route oder eine Stelle, die ein Ereignis ausloest.
## Gebiete duerfen sich ueberlappen. Betritt oder verlaesst die Spielfigur eines, meldet es das TerrainWelt.

enum Art { STADT, ROUTE, EREIGNIS, SONSTIGES }

const EIGENE := "res://terrain_objekte/gebiete"

## Frei waehlbar, z. B. fuer die Einblendung beim Betreten.
@export var name := "Neues Gebiet"
@export var art := Art.STADT
## Farbe im Editor. Im Spiel ist das Gebiet unsichtbar.
@export var farbe := Color(1.0, 0.75, 0.2)
@export_group("Musik")
## Spielt, solange die Figur im Gebiet ist. Leer: Es zaehlt die Musik eines Gebiets darunter, sonst die Grundmusik der Karte.
@export var musik: AudioStream
@export_range(-60.0, 12.0, 0.5, "suffix:dB") var lautstaerke := 0.0
## So lange dauert der Wechsel zu dieser Musik.
@export_range(0.0, 15.0, 0.1, "suffix:s") var ueberblendung := 2.0
## Ueberlappen sich Gebiete, zaehlt die Musik mit dem hoechsten Rang, bei gleichem Rang die des zuletzt betretenen.
@export_range(-10, 10) var rang := 0
@export_group("Ereignis")
## Wird beim Betreten mit dem Signal gebiet_ereignis gemeldet. Leer: kein Ereignis.
@export var ereignis := &""
## Loest nur beim ersten Betreten aus, siehe TerrainWelt.erledigte_ereignisse.
@export var einmalig := false
@export_group("")
## Alles, was dein Spiel sonst noch wissen will, z. B. { "wetter": "regen", "stufe": 12 }.
@export var eigenschaften := {}
