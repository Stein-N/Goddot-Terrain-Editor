extends "res://tests/test_terrain.gd"
## Prueft den Knopf "Boden anpassen" fuer Gebaeude.
## Aufruf: godot --headless --path . --script res://tests/test_bauplatz.gd

const Bauplatz := preload("res://addons/terrain_editor/terrain_bauplatz.gd")


func _laufe() -> void:
	_pruefe_hang()
	_pruefe_formen()
	_pruefe_mehrere()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


## Ein Hang mit 14 Grad, ueberall hohes Gras und Foliage.
func _neuer_hang() -> TerrainWelt:
	var d := TerrainDaten.neu(64)
	for i in d.hoehen.size():
		d.hoehen[i] = (i % 129) * 0.125 - 8.0
	for i in d.hoehen.size():
		d.boden_b[i * 4 + 3] = 255
	var dicht := PackedByteArray()
	dicht.resize(d.hoehen.size())
	dicht.fill(200)
	d.foliage_typen = [TerrainFoliageTyp.new()] as Array[TerrainFoliageTyp]
	d.foliage = [dicht] as Array[PackedByteArray]
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	return t


func _kasten(eltern: Node3D, groesse: Vector3, ort: Vector3) -> void:
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	(m.mesh as BoxMesh).size = groesse
	m.position = ort
	eltern.add_child(m)


func _haus(t: TerrainWelt, ort: Vector3) -> Node3D:
	var h := Node3D.new()
	h.position = ort
	t.get_parent().add_child(h)
	return h


func _pruefe_hang() -> void:
	print("Haus am Hang")
	var t := _neuer_hang()
	var d := t.daten
	var baum := _typ("3_laubbaum")
	var hecke := _typ("1_hecke")
	for typ: TerrainObjektTyp in [baum, hecke]:
		var p := _pinsel(W.REIHE, 1.0)
		p.typ = typ
		p.abstand = 2.0
		_ziehe(p, d, Vector2(-12, 1 if typ == baum else -1), Vector2(12, 1 if typ == baum else -1))
	var baeume := d.objekte[0].size() / 6
	var hecken := d.objekte[1].size() / 6
	var haus := _haus(t, Vector3(0, 0.4, 0))
	_kasten(haus, Vector3(8, 4, 6), Vector3(0, 1.5, 0)) # Das Fundament reicht 50 cm unter den Fussboden.
	_kasten(haus, Vector3(14, 0.3, 12), Vector3(0, 4, 0)) # Das Dach steht weit ueber.
	var alt := d.gesamt()
	var e := Bauplatz.passe_an(t, [haus] as Array[Node3D])
	t.aktualisiere(e.bereich, e.ebenen)
	var schief := 0.0
	for x in range(-4, 5):
		for z in range(-3, 4):
			schief = maxf(schief, absf(d.hoehe_bei(Vector2(x, z)) - 0.37))
	_pruefe(e.zahl == 1 and schief < 0.001, "Unter dem Haus eben, 3 cm unter dem Fussboden (%.4f m schief)" % schief)
	var steil := 0.0
	for i in range(1, 60):
		for r: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			steil = maxf(steil, absf(d.hoehe_bei(r * i * 0.25) - d.hoehe_bei(r * (i + 1) * 0.25)) / 0.25)
	_pruefe(steil < 1.0, "Ringsum flacher als 45 Grad (%.2f)" % steil)
	_pruefe(d.hoehe_bei(Vector2(16, 0)) == alt.hoehen[64 * 129 + 96] and d.hoehe_bei(Vector2(0, 14)) == alt.hoehen[92 * 129 + 64], "Weiter weg bleibt der Hang unberuehrt")
	_pruefe(not d.gras_bei(Vector2.ZERO) and not d.gras_bei(Vector2(4.5, 0)) and d.gras_bei(Vector2(6.5, 0)), "Gras weicht nur auf dem Platz, nicht unter dem Dachueberstand")
	_pruefe(d.foliage[0][64 * 129 + 64] == 0 and d.foliage[0][64 * 129 + 90] == 200, "Foliage ebenso")
	_pruefe(d.objekte[0].size() / 6 < baeume and d.objekte[0].size() > 0 and d.objekte[1].size() / 6 == hecken, "Baeume weichen, die Hecke bleibt (%d von %d Baeumen)" % [d.objekte[0].size() / 6, baeume])
	_pruefe(haus.position == Vector3(0, 0.4, 0), "Das Haus bleibt, wo es ist")
	t.wende_an(e.vorher)
	_pruefe(d.hoehen == alt.hoehen and d.boden_b == alt.boden_b and d.foliage == alt.foliage and d.objekte == alt.objekte, "Rueckgaengig stellt alles her")
	t.wende_an(e.nachher)
	_pruefe(absf(d.hoehe_bei(Vector2.ZERO) - 0.37) < 0.001 and not d.gras_bei(Vector2.ZERO), "Wiederholen")
	var fertig := d.hoehen.duplicate()
	Bauplatz.passe_an(t, [haus] as Array[Node3D])
	_pruefe(d.hoehen == fertig, "Noch einmal druecken aendert nichts mehr")
	haus.free()
	t.free()


func _pruefe_formen() -> void:
	print("Grundflaechen")
	var t := _neuer_hang()
	var d := t.daten
	# Ein L aus zwei Fluegeln, um 30 Grad gedreht: Die Innenecke gehoert nicht dazu.
	var haus := _haus(t, Vector3(0, 0, 0))
	haus.rotation.y = deg_to_rad(30.0)
	_kasten(haus, Vector3(12, 3, 4), Vector3(0, 1.5, 0))
	_kasten(haus, Vector3(4, 3, 12), Vector3(-4, 1.5, 8))
	Bauplatz.passe_an(t, [haus] as Array[Node3D])
	var ort := func(x: float, z: float) -> Vector2:
		var p := haus.to_global(Vector3(x, 0, z))
		return Vector2(p.x, p.z)
	_pruefe(not d.gras_bei(ort.call(5, 0)) and not d.gras_bei(ort.call(-4, 12)) and d.gras_bei(ort.call(3, 8)), "Gedrehtes L: beide Fluegel frei, im Hof waechst weiter Gras")
	haus.free()
	t.free()

	# Vier Waende ohne Fussboden.
	t = _neuer_hang()
	d = t.daten
	haus = _haus(t, Vector3(0, 0, 0))
	for w: Array in [[Vector3(8, 3, 0.2), Vector3(0, 1.5, 4)], [Vector3(8, 3, 0.2), Vector3(0, 1.5, -4)], [Vector3(0.2, 3, 8), Vector3(4, 1.5, 0)], [Vector3(0.2, 3, 8), Vector3(-4, 1.5, 0)]]:
		_kasten(haus, w[0], w[1])
	Bauplatz.passe_an(t, [haus] as Array[Node3D])
	_pruefe(not d.gras_bei(Vector2.ZERO) and absf(d.hoehe_bei(Vector2(2, 2)) + 0.03) < 0.001, "Vier Waende ohne Fussboden: Auch innen ist es eben und frei")
	haus.free()
	t.free()

	# Ursprung in der Mitte des Modells: Dann zaehlt die Unterkante.
	t = _neuer_hang()
	haus = _haus(t, Vector3(0, 2.5, 0))
	_kasten(haus, Vector3(4, 5, 4), Vector3.ZERO)
	Bauplatz.passe_an(t, [haus] as Array[Node3D])
	_pruefe(absf(t.daten.hoehe_bei(Vector2.ZERO) + 0.03) < 0.001, "Liegt der Ursprung in der Mitte, zaehlt die Unterkante")
	haus.free()

	# Auf einem verschobenen, gedrehten Terrain.
	t.free()
	t = _neuer_hang()
	t.position = Vector3(100, 5, -40)
	t.rotation.y = 1.0
	haus = _haus(t, t.to_global(Vector3(3, 0.5, -6)))
	_kasten(haus, Vector3(4, 3, 4), Vector3(0, 1.5, 0))
	Bauplatz.passe_an(t, [haus] as Array[Node3D])
	_pruefe(absf(t.daten.hoehe_bei(Vector2(3, -6)) - 0.47) < 0.001, "Verschobenes und gedrehtes Terrain")
	haus.free()

	var hoch := _haus(t, t.to_global(Vector3(0, 20, 0)))
	_kasten(hoch, Vector3(4, 3, 4), Vector3(0, 1.5, 0))
	var weit := _haus(t, Vector3(900, 0, 0))
	_kasten(weit, Vector3(4, 3, 4), Vector3.ZERO)
	var leer := _haus(t, t.global_position)
	var vorher := t.daten.hoehen.duplicate()
	var e := Bauplatz.passe_an(t, [hoch, weit, leer] as Array[Node3D])
	_pruefe(e.zahl == 0 and e.hinweis.contains("über dem Boden") and t.daten.hoehen == vorher, "Weit ueber dem Boden, daneben oder ohne Modell: nichts passiert (%s)" % e.hinweis)
	hoch.free()
	weit.free()
	leer.free()
	t.free()


func _pruefe_mehrere() -> void:
	print("Mehrere Haeuser")
	var t := _neuer_hang()
	var a := _haus(t, Vector3(-4, -0.5, 0))
	_kasten(a, Vector3(5, 3, 5), Vector3(0, 1.5, 0))
	var b := _haus(t, Vector3(4, 0.8, 0))
	_kasten(b, Vector3(5, 3, 5), Vector3(0, 1.5, 0))
	var zeit := Time.get_ticks_msec()
	var e := Bauplatz.passe_an(t, [a, b] as Array[Node3D])
	zeit = Time.get_ticks_msec() - zeit
	var d := t.daten
	var eben := true
	for x in [-2, 0, 2]:
		for z in [-2, 0, 2]:
			eben = eben and absf(d.hoehe_bei(Vector2(-4 + x, z)) + 0.53) < 0.01 and absf(d.hoehe_bei(Vector2(4 + x, z)) - 0.77) < 0.01
	_pruefe(e.zahl == 2 and eben, "Zwei dicht nebeneinander stehen beide eben auf eigener Hoehe (%d ms)" % zeit)
	a.free()
	b.free()
	t.free()
