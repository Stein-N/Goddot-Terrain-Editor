extends "res://tests/test_terrain.gd"
## Prueft, dass im Spiel nur die Raster eingeblendet sind, die die Spielkamera sieht.
## Aufruf: godot --headless --path . --script res://tests/test_sicht.gd

var _k: Camera3D


func _laufe() -> void:
	await _pruefe_ausblenden()
	await _pruefe_rastergroessen()
	await _pruefe_beispiel()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _blicke(ort: Vector3, ziel: Vector3) -> void:
	_k.look_at_from_position(ort, ziel)
	await process_frame
	await process_frame


## Raster, in denen ein Punkt des Bodens im Bild liegt, unabhaengig vom Addon berechnet.
func _im_bild(t: TerrainWelt) -> Dictionary:
	var aus := {}
	var halb := t.daten.groesse * 0.5
	for z in range(1, t.daten.groesse, 2):
		for x in range(1, t.daten.groesse, 2):
			var ort := Vector2(x - halb, z - halb)
			if _k.is_position_in_frustum(t.to_global(Vector3(ort.x, t.daten.hoehe_bei(ort), ort.y))):
				aus[t._block_bei(ort)] = true
	return aus


func _alles_an(t: TerrainWelt) -> bool:
	return (t._kacheln + t._gras + t._wasser + t._objekte + t._foliage._bloecke.values() + t._aufkleber.get_children()).all(func(n: Node3D) -> bool: return n == null or n.visible)


func _pruefe_ausblenden() -> void:
	print("Nur sichtbare Raster")
	var d := TerrainDaten.neu(128)
	var p := _pinsel(W.PLATEAU, 25.0)
	p.eckig = true
	p.stufe = 5.0
	_male(p, d, [Vector2(-30, 0)])
	_ziehe(_pinsel(W.FLUSS, 2.0), d, Vector2(-50, 0), Vector2(40, 0))
	_ziehe(_pinsel(W.KANTE, 1.0), d, Vector2(10, 40), Vector2(55, 40))
	var baum := _pinsel(W.STREUEN, 8.0)
	baum.streu_typen = [_typ("3_laubbaum")] as Array[TerrainObjektTyp]
	_male(baum, d, [Vector2(-48, -48), Vector2(48, 48)])
	var t := TerrainWelt.new()
	t.daten = d
	_k = Camera3D.new()
	_k.fov = 60.0
	root.add_child(_k)
	root.add_child(t)
	_k.make_current()
	await _blicke(Vector3(0, 8, 0), Vector3(60, 0, 0))
	_pruefe(t.sichtbare_raster() == Vector2i(16, 16) and _alles_an(t) and t._sicht._stuecke.is_empty(), "Ohne die Einstellung bleibt alles, wie es war")

	t.nur_sichtbares = true
	t.sicht_rand = 0.0
	var falsch := 0
	var wenigste := 16
	for i in 24:
		var mitte := Vector3(20, 8, 20).rotated(Vector3.UP, i * 1.7)
		await _blicke(mitte, mitte + Vector3(10, -4, 0).rotated(Vector3.UP, i * TAU / 24.0))
		wenigste = mini(wenigste, t.sichtbare_raster().x)
		for block: int in _im_bild(t):
			if t._sicht.sichtbar[block] == 0:
				falsch += 1
	_pruefe(falsch == 0, "Kein Raster im Blickfeld fehlt (%d in 24 Blickrichtungen)" % falsch)
	_pruefe(wenigste <= 8, "Der Rest ist ausgeblendet (im besten Fall %d von 16 uebrig)" % wenigste)

	# In der Ecke mit dem Ruecken zur Karte: Fast alles ist weg, aber die Kollision bleibt.
	await _blicke(Vector3(60, 8, 60), Vector3(80, 4, 80))
	var weg := t._sicht.sichtbar.count(0)
	var passt := true
	for i in 16:
		for n: Node3D in [t._kacheln[i * 2], t._kacheln[i * 2 + 1], t._gras[i], t._wasser[i], t._objekte[i]]:
			passt = passt and (n == null or n.visible == (t._sicht.sichtbar[i] == 1))
	_pruefe(weg >= 14 and passt, "Boden, Gras, Wasser und Objekte verschwinden gemeinsam (%d Raster)" % weg)
	var am_fall := t._faelle.get_children().filter(func(n: Node) -> bool: return n is VisualInstance3D)
	_pruefe(am_fall.size() >= 3 and am_fall.all(func(n: Node3D) -> bool: return not n.visible), "Felsen und Nebel am Wasserfall auch")
	for i in 3:
		await physics_frame
	var strahl := PhysicsRayQueryParameters3D.create(Vector3(-40, 30, -20), Vector3(-40, -30, -20))
	_pruefe(not t.get_world_3d().direct_space_state.intersect_ray(strahl).is_empty(), "Ausgeblendeter Boden traegt weiter")

	# Die Stuecke zusammen sind genau das alte Mesh.
	for quelle: MeshInstance3D in [t._kanten, t._faelle]:
		var ganz := _dreiecke(quelle.mesh)
		var geteilt := []
		for m: MeshInstance3D in t._sicht._stuecke[quelle].teile.values():
			geteilt.append_array(_dreiecke(m.mesh))
		ganz.sort()
		geteilt.sort()
		_pruefe(ganz.size() > 0 and ganz == geteilt and quelle.layers == 0, "%s vollstaendig aufgeteilt (%d Dreiecke, %d Stuecke)" % ["Sprungkante" if quelle == t._kanten else "Wasserfall", ganz.size(), t._sicht._stuecke[quelle].teile.size()])

	var knapp := t.sichtbare_raster().x
	t.sicht_rand = 40.0
	await _blicke(_k.position, Vector3(80, 4, 80))
	_pruefe(t.sichtbare_raster().x > knapp, "Mehr Rand laesst mehr stehen (%d statt %d)" % [t.sichtbare_raster().x, knapp])

	# Eine zweite Kamera zeigt das Bild, entscheiden darf nur die eingetragene.
	t.sicht_rand = 0.0
	t.sicht_kamera = _k
	await _blicke(_k.position, Vector3(80, 4, 80))
	var zweite := Camera3D.new()
	root.add_child(zweite)
	zweite.look_at_from_position(Vector3(0, 150, 1), Vector3.ZERO)
	zweite.make_current()
	await _blicke(_k.position, Vector3(80, 4, 80))
	_pruefe(root.get_camera_3d() == zweite and t.sichtbare_raster().x == knapp, "Eine Uebersichtskamera aendert nichts daran")
	t.sicht_kamera = null
	await _blicke(_k.position, Vector3(80, 4, 80))
	_pruefe(t.sichtbare_raster().x == 16, "Ohne eingetragene Kamera zaehlt die aktive")
	t.sicht_kamera = _k

	# Umbau im Spiel, verschobene Karte, Abschalten.
	await _blicke(_k.position, Vector3(80, 4, 80))
	t.aktualisiere(d.alles(), TerrainDaten.Ebene.ALLES)
	t.wasserfall_nebel = false
	await _blicke(_k.position, Vector3(80, 4, 80))
	_pruefe(t.sichtbare_raster().x == knapp and t._objekte.all(func(n: Node3D) -> bool: return n == null or n.visible == (t._sicht.sichtbar[t._objekte.find(n)] == 1)), "Neu gebaute Teile richten sich danach")
	t.position = Vector3(300, 0, 0)
	t.rotation.y = 0.6
	await _blicke(Vector3(250, 10, 10), Vector3(300, 0, 0))
	var fehlt := _im_bild(t).keys().filter(func(b: int) -> bool: return t._sicht.sichtbar[b] == 0)
	_pruefe(fehlt.is_empty() and _im_bild(t).size() > 3, "Klappt auch mit verschobener, gedrehter Karte")
	t.nur_sichtbares = false
	await process_frame
	await process_frame
	_pruefe(_alles_an(t) and t._sicht._stuecke.is_empty() and t._kanten.layers != 0 and t._faelle.layers != 0, "Abschalten zeigt wieder alles")
	t.free()
	zweite.free()
	_k.free()


func _zaehle(t: TerrainWelt) -> Array:
	var baeume := 0
	for block in t._objekte:
		if block:
			for m in block.get_children():
				if m is MultiMeshInstance3D:
					baeume += m.multimesh.instance_count
	var gras := 0
	for g in t._gras:
		gras += g.multimesh.instance_count if g.multimesh else 0
	var wasser := 0
	for w in t._wasser:
		wasser += w.mesh.surface_get_array_index_len(0) if w.mesh else 0
	t._foliage.baue_alles()
	return [baeume, gras, wasser, t._foliage.anzahl()]


func _pruefe_rastergroessen() -> void:
	print("Rastergroesse")
	var t := TerrainWelt.new()
	t.daten = load("res://beispiel/beispiel_karte.res")
	_k = Camera3D.new()
	root.add_child(_k)
	root.add_child(t)
	_k.make_current()
	t.sicht_rand = 0.0
	var hoehen := t.daten.hoehen.duplicate()
	var alt := _zaehle(t)
	_pruefe(t.raster_groesse == 32 and t._wasser.size() == 16 and alt.all(func(n: int) -> bool: return n > 0), "Ohne Umstellen bleiben es 32 m")
	var anteile := []
	for r: int in [32, 16, 8]:
		t.raster_groesse = r
		t.nur_sichtbares = true
		_pruefe(t._wasser.size() == (128 / r) ** 2 and _zaehle(t) == alt, "%d m: %d Raster mit gleich viel Baeumen, Gras, Wasser und Bewuchs %s" % [r, t._wasser.size(), str(alt)])
		var fehlt := 0
		var summe := 0.0
		for i in 12:
			var mitte := Vector3(20, 12, 20).rotated(Vector3.UP, i * 1.7)
			await _blicke(mitte, mitte + Vector3(10, -4, 0).rotated(Vector3.UP, i * TAU / 12.0))
			summe += float(t.sichtbare_raster().x) / t.sichtbare_raster().y / 12.0
			for block: int in _im_bild(t):
				fehlt += int(t._sicht.sichtbar[block] == 0)
		anteile.append(summe)
		_pruefe(fehlt == 0, "%d m: im Blickfeld fehlt nichts, im Schnitt %.0f %% eingeblendet" % [r, summe * 100.0])
		# Bewuchs, der spaeter dazukommt, gehoert ganz zu einem Raster.
		_pruefe(t._foliage._kante() <= r, "%d m: Bewuchs passt in ein Raster" % r)
	_pruefe(anteile[2] < anteile[1] and anteile[1] < anteile[0], "Kleinere Raster blenden genauer aus")
	_pruefe(t.daten.hoehen == hoehen, "Die Karte selbst bleibt gleich")
	t.raster_groesse = 13
	_pruefe(t.raster_groesse == 16, "Andere Werte werden zur naechsten erlaubten Groesse")
	t.raster_groesse = 0
	_pruefe(t.raster_groesse == 8, "Auch 0 macht nichts kaputt")
	var p := PackedScene.new()
	p.pack(t)
	var kopie: TerrainWelt = p.instantiate()
	_pruefe(kopie.raster_groesse == 8, "Wird mit der Szene gespeichert")
	kopie.free()
	t.free()
	_k.free()


func _dreiecke(mesh: Mesh) -> Array:
	var aus := []
	for f in mesh.get_surface_count():
		var felder := mesh.surface_get_arrays(f)
		var ecken: PackedInt32Array = felder[Mesh.ARRAY_INDEX]
		for i in range(0, ecken.size(), 3):
			var teil := []
			for k in 3:
				teil.append(felder[Mesh.ARRAY_VERTEX][ecken[i + k]])
				if felder[Mesh.ARRAY_CUSTOM0] != null:
					teil.append(felder[Mesh.ARRAY_CUSTOM0][ecken[i + k] * 4 + 3])
			aus.append(var_to_str(teil))
	return aus


func _pruefe_beispiel() -> void:
	for name_: String in ["beispiel", "kueste", "schau"]:
		print("Szene %s" % name_)
		var szene: Node = load("res://beispiel/%s.tscn" % name_).instantiate()
		root.add_child(szene)
		_k = szene.get_node("Spieler/Arm/Kamera")
		var uebersicht: Camera3D = szene.get_node("Uebersicht")
		for i in 5:
			await process_frame
		var karten: Array = get_nodes_in_group(&"terrain_welt")
		_pruefe(root.get_camera_3d() == _k and karten.all(func(t: TerrainWelt) -> bool: return t.nur_sichtbares and t.spielkamera() == _k), "Beginnt mit der Spielkamera")
		var vorher: Array = karten.map(func(t: TerrainWelt) -> Vector2i: return t.sichtbare_raster())
		_pruefe(vorher.any(func(r: Vector2i) -> bool: return r.x < r.y), "Blendet aus: %s" % str(vorher))
		uebersicht.schalte_um()
		await process_frame
		await process_frame
		_pruefe(root.get_camera_3d() == uebersicht and karten.map(func(t: TerrainWelt) -> Vector2i: return t.sichtbare_raster()) == vorher, "Die Uebersicht zeigt denselben Ausschnitt")
		uebersicht.schalte_um()
		_pruefe(root.get_camera_3d() == _k, "Und zurueck")
		szene.free()
