extends Node
## Verfolgt im Spiel, in welchen Gebieten die Figur steht, und blendet deren Musik ineinander.
##
## Es gibt nur einen davon fuer alle Karten. Liegt eine Stadt auf zwei angeschlossenen Karten, gilt sie so als eine,
## und die Musik laeuft ueber die Grenze und sogar ueber einen Szenenwechsel hinweg weiter.

const RAND := 0.75 ## Erst so weit draussen gilt ein Gebiet als verlassen. Sonst flackert es, wenn man auf der Grenze steht.

static var _einziger: Node

var aktiv := {} ## TerrainGebiet -> Karte, auf der es zuletzt gefunden wurde. In der Reihenfolge des Betretens.

var _spieler := {} ## AudioStream -> [AudioStreamPlayer, Anteil 0 bis 1, Lautstaerke in dB]
var _musik: AudioStream
var _blende := 2.0


## Sorgt dafuer, dass es ihn gibt. Jede Karte ruft das im Spiel auf.
static func stelle_bereit(karte: TerrainWelt) -> void:
	if not is_instance_valid(_einziger) or _einziger.is_queued_for_deletion():
		_einziger = new()
		_einziger.name = "TerrainGebiete"
		# Musik soll auch weiterlaufen, waehrend das Spiel in einem Menue pausiert.
		_einziger.process_mode = Node.PROCESS_MODE_ALWAYS
		karte.get_tree().root.add_child.call_deferred(_einziger)


## Die Gebiete, in denen die Figur gerade steht.
static func hier() -> Array[TerrainGebiet]:
	var aus: Array[TerrainGebiet] = []
	if is_instance_valid(_einziger):
		aus.assign(_einziger.aktiv.keys())
	return aus


func _physics_process(_delta: float) -> void:
	var karten := get_tree().get_nodes_in_group(&"terrain_welt")
	if karten.is_empty():
		aktiv.clear()
		_musik = null
		if _spieler.is_empty():
			queue_free()
		return
	_suche(karten)
	if is_inside_tree(): # Ein Signal kann die Szene gewechselt haben.
		_waehle_musik(get_tree().get_nodes_in_group(&"terrain_welt"))


func _suche(karten: Array[Node]) -> void:
	var jetzt := {}
	for karte: TerrainWelt in karten:
		if karte.daten == null or karte.daten.gebiete.is_empty() or not is_instance_valid(karte.spieler) or not karte.spieler.is_inside_tree():
			continue
		var ort := karte._lokal(karte.spieler.global_position)
		var genau := karte.daten.gebiete_bits(ort)
		var nah := genau
		if aktiv:
			for ab: Vector2 in [Vector2(RAND, 0), Vector2(-RAND, 0), Vector2(0, RAND), Vector2(0, -RAND)]:
				nah |= karte.daten.gebiete_bits(ort + ab)
		if nah == 0:
			continue
		for i in karte.daten.gebiete_typen.size():
			var g := karte.daten.gebiete_typen[i]
			if g and (genau & (1 << i) or (nah & (1 << i) and aktiv.has(g))):
				jetzt[g] = karte
	for g: TerrainGebiet in aktiv.keys():
		if jetzt.has(g):
			continue
		var karte: Variant = aktiv[g]
		aktiv.erase(g)
		if is_instance_valid(karte):
			(karte as TerrainWelt).gebiet_verlassen.emit(g)
	for g: TerrainGebiet in jetzt:
		var neu := not aktiv.has(g)
		var karte: Variant = jetzt[g]
		aktiv[g] = karte
		if not neu or not is_instance_valid(karte):
			continue
		(karte as TerrainWelt).gebiet_betreten.emit(g)
		if g.ereignis and is_instance_valid(karte) and not (g.einmalig and TerrainWelt.erledigte_ereignisse.has(g.ereignis)):
			if g.einmalig:
				TerrainWelt.erledigte_ereignisse.append(g.ereignis)
			(karte as TerrainWelt).gebiet_ereignis.emit(g.ereignis, g)


func _waehle_musik(karten: Array[Node]) -> void:
	var bestes: TerrainGebiet
	var karte: TerrainWelt
	for g: TerrainGebiet in aktiv:
		if g.musik and is_instance_valid(aktiv[g]) and aktiv[g].gebiete_musik and (bestes == null or g.rang >= bestes.rang):
			bestes = g
			karte = aktiv[g]
	if bestes:
		_spiele(bestes.musik, bestes.lautstaerke, bestes.ueberblendung, karte.musik_bus)
		return
	# Kein Gebiet mit Musik: die Grundmusik der Karte, auf der die Figur steht, sonst die irgendeiner.
	for k: TerrainWelt in karten:
		if k.gebiete_musik and k.grundmusik and (karte == null or (is_instance_valid(k.spieler) and k.spieler.is_inside_tree() and k.ist_auf_karte(k.spieler.global_position))):
			karte = k
	if karte:
		_spiele(karte.grundmusik, karte.grundmusik_lautstaerke, _blende, karte.musik_bus)
	else:
		_musik = null


func _spiele(musik: AudioStream, db: float, blende: float, bus: StringName) -> void:
	_musik = musik
	_blende = blende
	if not _spieler.has(musik):
		var p := AudioStreamPlayer.new()
		p.stream = musik
		p.volume_db = -80.0
		# Dateien, die nicht als Schleife importiert sind, beginnen von selbst wieder von vorn.
		p.finished.connect(p.play)
		add_child(p)
		p.play()
		_spieler[musik] = [p, 0.0, db]
	_spieler[musik][0].bus = bus
	_spieler[musik][2] = db


func _process(delta: float) -> void:
	for musik: AudioStream in _spieler.keys():
		var s: Array = _spieler[musik]
		var ziel := 1.0 if musik == _musik else 0.0
		s[1] = move_toward(s[1], ziel, delta / _blende) if _blende > 0.0 else ziel
		if s[1] <= 0.0 and ziel == 0.0:
			s[0].queue_free()
			_spieler.erase(musik)
			continue
		# Mit der Wurzel bleibt die Lautstaerke in der Mitte des Wechsels gleich.
		s[0].volume_db = maxf(linear_to_db(sqrt(s[1])) + s[2], -80.0)
