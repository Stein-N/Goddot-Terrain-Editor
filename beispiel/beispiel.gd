extends Node3D
## Zeigt, wie ein Spiel die Karte abfragt: Boden unter der Figur und sichtbare Monster aus Spawn-Zonen.

@onready var terrain: TerrainWelt = $TerrainWelt
@onready var spieler: CharacterBody3D = $Spieler
@onready var anzeige: Label = $Oberflaeche/Boden
@onready var meldung: Label = $Oberflaeche/Meldung


func _ready() -> void:
	terrain.sprungkante.connect(spieler.huepfe)
	terrain.monster_erschienen.connect(func(monster: Node3D, _zone: TerrainSpawnZone) -> void: monster.beruehrt.connect(_beruehrt))


func _process(_delta: float) -> void:
	var ort := spieler.global_position
	anzeige.text = "Boden: %s  ·  Monster in der Nähe: %d" % ["hohes Gras" if terrain.ist_hohes_gras(ort) else String(terrain.boden_bei(ort)), terrain.monster().size()]


## Hier wuerde dein Kampf beginnen. Danach verschwindet das Monster, und die Zone sorgt spaeter fuer Nachschub.
func _beruehrt(monster: Node3D) -> void:
	meldung.text = "Kampf gegen %s!" % monster.bezeichnung
	monster.queue_free()
	await get_tree().create_timer(2.0).timeout
	meldung.text = ""
