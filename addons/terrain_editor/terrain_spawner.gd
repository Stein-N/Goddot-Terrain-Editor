extends Node
## Laesst im Spiel Monster rund um den Spieler erscheinen und raeumt entfernte wieder weg.
## Legt TerrainWelt selbst an, wenn Zonen gemalt sind. Die Monster sind Kinder dieses Nodes.

const TAKT := 0.25
const VERSUCHE := 12
const NICHT_VOR_AUGEN := 25.0 ## Naeher erscheint nichts im Blickfeld der Kamera.

var terrain: TerrainWelt

var _lebende := {} ## Zone -> Array der Monster.
var _pause := {} ## Zone -> Sekunden bis zum naechsten Nachschub.
var _uhr := 0.0


func _physics_process(delta: float) -> void:
	_uhr += delta
	if _uhr < TAKT:
		return
	var vergangen := _uhr
	_uhr = 0.0
	if not terrain.monster_spawnen or not is_instance_valid(terrain.spieler) or not terrain.spieler.is_inside_tree():
		return
	var hier := terrain.spieler.global_position
	for nr in terrain.daten.zonen_typen.size():
		var zone := terrain.daten.zonen_typen[nr]
		if zone == null or zone.monster.is_empty():
			continue
		_raeume_auf(zone, hier)
		_pause[zone] = maxf(_pause.get(zone, 0.0) - vergangen, 0.0)
		if _pause[zone] <= 0.0 and _lebende[zone].size() < zone.hoechstens:
			_versuche(zone, nr + 1, hier)


func alle() -> Array[Node3D]:
	var aus: Array[Node3D] = []
	for liste: Array in _lebende.values():
		for m: Variant in liste:
			if is_instance_valid(m):
				aus.append(m)
	return aus


func entferne_alle() -> void:
	for m in alle():
		m.queue_free()
	_lebende.clear()
	_pause.clear()


func _raeume_auf(zone: TerrainSpawnZone, hier: Vector3) -> void:
	var bleibt := []
	for m: Variant in _lebende.get(zone, []):
		if not is_instance_valid(m) or m.is_queued_for_deletion():
			_pause[zone] = zone.nachschub # Vom Spiel entfernt, z. B. besiegt.
		elif hier.distance_to(m.global_position) > maxf(zone.verschwindet_ab, zone.weitestens + 5.0):
			terrain.monster_verschwunden.emit(m, zone)
			m.queue_free()
		else:
			bleibt.append(m)
	_lebende[zone] = bleibt


func _versuche(zone: TerrainSpawnZone, nummer: int, hier: Vector3) -> void:
	for versuch in VERSUCHE:
		var ort := hier + _ring(zone.naechstens, zone.weitestens)
		if not _in_zone(ort, nummer):
			continue
		var nass := terrain.ist_wasser(ort)
		var eintrag := _waehle(zone, nass)
		if eintrag == null or not _passt(ort, eintrag, nass) or _faellt_auf(ort, hier):
			continue
		var anzahl := randi_range(eintrag.gruppe_min, maxi(eintrag.gruppe_min, eintrag.gruppe_max))
		anzahl = mini(anzahl, zone.hoechstens - _lebende[zone].size())
		_setze(ort, eintrag, zone, nass)
		for i in anzahl - 1:
			for k in 6:
				var daneben := ort + _ring(eintrag.platz * 2.0, eintrag.platz * 2.0 + 2.5)
				if _in_zone(daneben, nummer) and terrain.ist_wasser(daneben) == nass and _passt(daneben, eintrag, nass):
					_setze(daneben, eintrag, zone, nass)
					break
		return


func _ring(innen: float, aussen: float) -> Vector3:
	var weite := sqrt(lerpf(innen * innen, aussen * aussen, randf()))
	return Vector3(weite, 0, 0).rotated(Vector3.UP, randf() * TAU)


func _in_zone(ort: Vector3, nummer: int) -> bool:
	return terrain.daten.zone_bei(terrain._lokal(ort)) == nummer


func _waehle(zone: TerrainSpawnZone, nass: bool) -> TerrainSpawnEintrag:
	var summe := 0.0
	for e in zone.monster:
		if e and e.szene and e.im_wasser == nass:
			summe += e.haeufigkeit
	var wurf := randf() * summe
	for e in zone.monster:
		if e and e.szene and e.im_wasser == nass:
			wurf -= e.haeufigkeit
			if wurf <= 0.0:
				return e
	return null


## Genug Platz, kein Steilhang, nichts im Weg und kein anderes Monster direkt daneben.
func _passt(ort: Vector3, eintrag: TerrainSpawnEintrag, nass: bool) -> bool:
	for m in alle():
		if Vector2(m.global_position.x - ort.x, m.global_position.z - ort.z).length() < eintrag.platz * 2.0:
			return false
	for i in 8:
		var rand := ort + Vector3(eintrag.platz, 0, 0).rotated(Vector3.UP, i * TAU / 8.0)
		if not terrain.ist_auf_karte(rand) or terrain.ist_wasser(rand) != nass:
			return false
	if not nass and terrain.daten.normale_bei(terrain._lokal(ort)).y < 0.8:
		return false
	var frage := PhysicsShapeQueryParameters3D.new()
	var kugel := SphereShape3D.new()
	kugel.radius = clampf(eintrag.platz * 0.8, 0.25, 1.5)
	frage.shape = kugel
	var boden := terrain.wasserhoehe_bei(ort) if nass else terrain.hoehe_bei(ort)
	frage.transform.origin = Vector3(ort.x, boden + kugel.radius + 0.25, ort.z)
	frage.exclude = terrain._eigene_koerper()
	return terrain.get_world_3d().direct_space_state.intersect_shape(frage, 1).is_empty()


func _faellt_auf(ort: Vector3, hier: Vector3) -> bool:
	var kamera := get_viewport().get_camera_3d()
	return kamera != null and hier.distance_to(ort) < NICHT_VOR_AUGEN and kamera.is_position_in_frustum(Vector3(ort.x, terrain.hoehe_bei(ort) + 0.5, ort.z))


func _setze(ort: Vector3, eintrag: TerrainSpawnEintrag, zone: TerrainSpawnZone, nass: bool) -> void:
	var m := eintrag.szene.instantiate() as Node3D
	if m == null:
		push_warning("TerrainWelt: %s ist keine 3D-Szene und kann nicht erscheinen." % eintrag.szene.resource_path)
		_pause[zone] = 5.0
		return
	# Erst Ort und Blick, dann in den Baum: Viele Monster merken sich in _ready() ihr Revier.
	m.position = Vector3(ort.x, terrain.wasserhoehe_bei(ort) if nass else terrain.hoehe_bei(ort) + 0.05, ort.z)
	m.rotation.y = randf() * TAU
	m.set_meta(&"spawn_zone", zone)
	add_child(m)
	_lebende[zone].append(m)
	terrain.monster_erschienen.emit(m, zone)
