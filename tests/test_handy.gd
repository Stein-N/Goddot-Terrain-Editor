extends "res://tests/test_terrain.gd"
## Was der schnelle Boden-Shader im Spiel anders macht: groberes Gitter, Reihenfolge, Aufkleber als Flaechen, Himmelslicht.


func _laufe() -> void:
	var t := TerrainWelt.new()
	t.daten = TerrainDaten.neu(32)
	var typ: TerrainAufkleberTyp = load("res://addons/terrain_editor/aufkleber/6_fussspuren.tres")
	t.daten.aufkleber_typen = [typ] as Array[TerrainAufkleberTyp]
	# Ein kleiner Huegel, darauf ein Aufkleber am Boden und einer an einer Wand.
	var n := t.daten.punkte()
	for z in n:
		for x in n:
			t.daten.hoehen[z * n + x] = 1.0 + 0.3 * sin(x * 0.4) * cos(z * 0.3)
	t.daten.aufkleber = [PackedFloat32Array([
		3.0, 0.0, 2.0, 0.0, 1.0, 0.0, 0.5, 1.5, 0.0, 1.0, 0.0,
		5.0, 1.0, 2.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])] as Array[PackedFloat32Array]
	t.boden_shader = 1
	root.add_child(t)
	await process_frame
	var code := func() -> String: return t._material.shader.code
	var decals := func() -> int: return t._aufkleber.get_children().filter(func(k: Node) -> bool: return k is Decal).size()
	var flaechen := func() -> Array: return t._aufkleber.get_children().filter(func(k: Node) -> bool: return k is MeshInstance3D)
	_pruefe(decals.call() == 2 and flaechen.call().is_empty(), "Mit dem vollen Shader sind alle Aufkleber Decals")
	_pruefe(t._material.get_shader_parameter(&"grob_ab") == TerrainWelt.FERN_AB, "Voller Shader: das grobe Gitter beginnt spaet")
	_pruefe(t._material.render_priority > t._gras_material.render_priority and t._gras_material.render_priority > 0, "Boden wird nach Gras und Baeumen gezeichnet")
	t.boden_shader = 2
	_pruefe(decals.call() == 1 and flaechen.call().size() == 1, "Schneller Shader: am Boden eine Flaeche, an der Wand ein Decal")
	var m: MeshInstance3D = flaechen.call()[0]
	var orte: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var ab := 0.0
	for p in orte:
		p += m.position
		ab = maxf(ab, absf(p.y - t._aufkleber._sichtbare_hoehe(Vector2(p.x, p.z))))
	_pruefe(orte.size() > 4 and ab < 0.02, "Die Flaeche folgt dem Boden, groesster Abstand %.4f m" % ab)
	var ecken: PackedInt32Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var kreuz := (orte[ecken[2]] - orte[ecken[0]]).cross(orte[ecken[1]] - orte[ecken[0]])
	_pruefe(kreuz.y > 0.0, "Ihre Vorderseite zeigt nach oben")
	var punkt := Vector2(2, 3) # Genau auf einem Rasterpunkt sind sich Kollision und Bild einig.
	_pruefe(absf(t._aufkleber._sichtbare_hoehe(punkt) - t.daten.hoehe_bei(punkt)) < 0.001 and absf(t._aufkleber._sichtbare_hoehe(punkt + Vector2(0.2, 0.0)) - t.daten.hoehe_bei(punkt + Vector2(0.2, 0.0))) < 0.001, "Hoehe im Bild wie im Shader")
	# In der Mitte einer groben Zelle zaehlt die Diagonale von rechts oben nach links unten.
	var weite := TerrainDaten.ZELLE * 2.0
	var ecke := Vector2(4, 4)
	var mitte: float = (t.daten.hoehe_bei(ecke + Vector2(weite, 0)) + t.daten.hoehe_bei(ecke + Vector2(0, weite))) * 0.5
	_pruefe(absf(t._aufkleber._grobe_hoehe(ecke) - t.daten.hoehe_bei(ecke)) < 0.001 and absf(t._aufkleber._grobe_hoehe(ecke + Vector2.ONE * weite * 0.5) - mitte) < 0.001, "Grobe Hoehe wie im Shader")
	_pruefe(t._material.get_shader_parameter(&"grob_ab") == TerrainWelt.FERN_AB_SCHNELL and t._kacheln[0].visibility_range_end == t._kacheln[1].visibility_range_begin and t._kacheln[0].visibility_range_end < TerrainWelt.FERN_AB, "Das grobe Gitter beginnt frueher und ohne Luecke")
	_pruefe("#define TOENUNG 0" in code.call(), "Ohne Einfaerbung entfaellt sie auch im Shader")
	t.daten.stelle_toenung_bereit()
	t.aktualisiere(t.daten.alles(), TerrainDaten.Ebene.FARBE)
	_pruefe("#define TOENUNG 1" in code.call(), "Mit Einfaerbung ist sie wieder da")
	var b: Vector4 = t._material.get_shader_parameter(&"randstein_b")
	_pruefe(b.x == 1.0 and b.y == 1.0 and b.z == 0.0 and t._material.get_shader_parameter(&"randstein_a") == Vector4.ZERO, "Randsteine nur an Weg und Strasse")
	for i in 4:
		await process_frame
	_pruefe(t._vorzeichnen == 0, "Das Vorzeichnen beim Start ist nach drei Bildern vorbei")
	var pflanze := TerrainFoliageTyp.new()
	pflanze.bilder = [ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))] as Array[Texture2D]
	var leer := PackedByteArray()
	leer.resize(n * n)
	var voll := leer.duplicate()
	voll[5] = 255
	t.daten.foliage_typen = [pflanze, pflanze] as Array[TerrainFoliageTyp]
	t.daten.foliage = [voll, leer] as Array[PackedByteArray]
	t._foliage.baue_neu()
	t._foliage.zeige_muster(true)
	_pruefe(t._foliage._muster.get_child_count() == 1, "Vorgezeichnet wird nur, was auf der Karte waechst")
	t._foliage.zeige_muster(false)
	_pruefe(t._foliage._muster == null, "Danach sind die Muster wieder weg")
	_pruefe(not t._himmel_fest, "Ohne Grafikchip bleibt es bei der genauen Rechnung")
	# Der Himmel: gleich bleibt gleich, jede Aenderung faellt auf.
	var u := Environment.new()
	u.sky = Sky.new()
	u.sky.sky_material = ProceduralSkyMaterial.new()
	var vorher := TerrainWelt._himmel_merkmale(u)
	_pruefe(vorher == TerrainWelt._himmel_merkmale(u), "Ein ruhiger Himmel behaelt seinen Fingerabdruck")
	(u.sky.sky_material as ProceduralSkyMaterial).sky_top_color = Color.RED
	_pruefe(vorher != TerrainWelt._himmel_merkmale(u), "Eine neue Himmelsfarbe aendert ihn")
	t._himmel_fest = true
	t._waehle_shader()
	_pruefe("#define LICHTFEST 1" in code.call(), "Festes Himmelslicht waehlt die passende Fassung")
	t.himmelslicht_fest = false
	_pruefe("#define LICHTFEST 0" in code.call(), "Abgeschaltet rechnet der Boden wieder genau")
	t.boden_shader = 1
	_pruefe(decals.call() == 2 and "#define SCHNELL 0" in code.call(), "Zurueck zum vollen Shader sind es wieder Decals")
	t.free()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)
