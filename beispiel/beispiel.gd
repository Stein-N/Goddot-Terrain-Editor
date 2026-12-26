extends Node3D
## Zeigt, wie ein Spiel die Karte abfragt: Boden unter der Figur und sichtbare Monster aus Spawn-Zonen.

@onready var terrain: TerrainWelt = $TerrainWelt
@onready var spieler: CharacterBody3D = $Spieler
@onready var anzeige: Label = $Oberflaeche/Boden
@onready var meldung: Label = $Oberflaeche/Meldung


func _ready() -> void:
	terrain.sprungkante.connect(spieler.huepfe)
	for karte: TerrainWelt in get_tree().get_nodes_in_group(&"terrain_welt"):
		karte.gebiet_betreten.connect(_gebiet_betreten)
	terrain.monster_erschienen.connect(func(monster: Node3D, _zone: TerrainSpawnZone) -> void: monster.beruehrt.connect(_beruehrt))


func _process(_delta: float) -> void:
	var ort := spieler.global_position
	var raster := Vector2i.ZERO
	for karte: TerrainWelt in get_tree().get_nodes_in_group(&"terrain_welt"):
		raster += karte.sichtbare_raster()
	anzeige.text = "Boden: %s  ·  Monster in der Nähe: %d  ·  Raster: %d von %d" % ["hohes Gras" if terrain.ist_hohes_gras(ort) else String(terrain.boden_bei(ort)), terrain.monster().size(), raster.x, raster.y]


## Staedte und Routen, die mit dem Werkzeug "Gebiet" gemalt sind, blenden beim Betreten ihren Namen ein.
func _gebiet_betreten(gebiet: TerrainGebiet) -> void:
	meldung.text = gebiet.name
	await get_tree().create_timer(2.0).timeout
	if meldung.text == gebiet.name:
		meldung.text = ""


## Hier wuerde dein Kampf beginnen. Danach verschwindet das Monster, und die Zone sorgt spaeter fuer Nachschub.
func _beruehrt(monster: Node3D) -> void:
	meldung.text = "Kampf gegen %s!" % monster.bezeichnung
	monster.queue_free()
	await get_tree().create_timer(2.0).timeout
	meldung.text = ""
