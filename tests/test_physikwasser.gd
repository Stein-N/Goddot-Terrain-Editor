extends SceneTree
## Fliessendes Wasser und echte Fluessigkeit. Braucht eine Grafikkarte, ohne --headless starten:
## godot --fixed-fps 60 --path . --script res://tests/test_physikwasser.gd
## Mit --headless oder im Compatibility-Renderer prueft er nur, dass das gemalte Wasser stehen bleibt.

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Rechner := preload("res://addons/terrain_editor/terrain_rechner.gd")
const W := Pinsel.Werkzeug

var _fehler := 0
var _anzahl := 0


func _init() -> void:
	_teste.call_deferred()


func _teste() -> void:
	if Rechner.moeglich():
		await _pruefe_menge()
		await _pruefe_damm()
		await _pruefe_klippe()
		await _pruefe_fluessigkeit()
	else:
		await _pruefe_ohne_grafik()
	print("\n%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe(gut: bool, was: String) -> void:
	_anzahl += 1
	if not gut:
		_fehler += 1
	print("  %s  %s" % ["ok    " if gut else "FEHLER", was])


func _ziehe(d: TerrainDaten, w: Pinsel.Werkzeug, radius: float, pfad: Array[Vector2], mehr := {}) -> void:
	var p := Pinsel.new()
	p.werkzeug = w
	p.radius = radius
	for was: StringName in mehr:
		p.set(was, mehr[was])
	p.beginne(d, pfad[0])
	if w in [W.PLATEAU, W.SEE]:
		for ort in pfad:
			p.tupfe(ort)
	else:
		p.linie(PackedVector2Array(pfad))
	p.beende()


func _neue_welt(d: TerrainDaten) -> TerrainWelt:
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	return t


func _warte(sekunden: float) -> void:
	for i in int(sekunden * 60):
		await process_frame


func _fall_karte() -> TerrainDaten:
	var d := TerrainDaten.neu(64)
	_ziehe(d, W.PLATEAU, 14.0, [Vector2(-18, 0)], { eckig = true, stufe = 4.0 })
	_ziehe(d, W.FLUSS, 2.0, [Vector2(-31, 0), Vector2(31, 0)], { stroemung = 1.5 })
	return d


func _pruefe_ohne_grafik() -> void:
	print("Ohne Grafikkarte")
	var t := _neue_welt(_fall_karte())
	var spiegel := t.wasserhoehe_bei(Vector3(10, 0, 0))
	var f := TerrainFliesswasser.new()
	var g := TerrainFluessigkeit.new()
	t.add_child(f)
	t.add_child(g)
	g.position = Vector3(-2, 2, 0)
	await _warte(0.5)
	_pruefe(not f.ist_aktiv() and not g.ist_aktiv(), "Beide bleiben aus, ohne Fehler")
	_pruefe(t.wasserhoehe_bei(Vector3(10, 0, 0)) == spiegel and t._faelle.mesh != null, "Gemalter Fluss und Wasserfall bleiben")
	f.giesse(Vector3.ZERO, 1.0)
	f.stoppe()
	g.stoppe()
	_pruefe(true, "Aufrufe im Spiel schaden nicht")
	t.free()


func _pruefe_menge() -> void:
	print("Wassermenge")
	var d := TerrainDaten.neu(64)
	for i in d.hoehen.size(): # Eine glatte Schuessel, aus der nichts entkommt.
		var p := Vector2(i % 129 - 64, i / 129 - 64) * 0.5
		d.hoehen[i] = minf(p.length() * 0.3, 4.0)
	var t := _neue_welt(d)
	var f := TerrainFliesswasser.new()
	var q := TerrainQuelle.new()
	q.menge = 3.0
	q.position = Vector3(4, 0, 0)
	f.add_child(q)
	t.add_child(f)
	await _warte(5.0)
	q.an = false
	await _warte(5.0)
	var menge := f.wassermenge()
	_pruefe(absf(menge - 15.0) < 0.6, "5 Sekunden mit 3 m³/s sind 15 m³ (%.2f)" % menge)
	await _warte(5.0)
	_pruefe(absf(f.wassermenge() - menge) < 0.1, "Es geht nichts verloren (%.2f)" % f.wassermenge())
	var s := t.wasserhoehe_bei(Vector3.ZERO)
	_pruefe(absf(t.wasserhoehe_bei(Vector3(1.5, 0, 0)) - s) < 0.03 and absf(t.wasserhoehe_bei(Vector3(0, 0, -1.5)) - s) < 0.03 and s > 0.4, "Es sammelt sich unten und steht eben (%.2f)" % s)
	_pruefe(t.ist_wasser(Vector3.ZERO) and not t.ist_wasser(Vector3(12, 0, 0)) and t.wasserart_bei(Vector3.ZERO) != &"", "Das Terrain kennt das neue Wasser")
	f.giesse(Vector3.ZERO, 5.0, 1.5)
	await _warte(1.0)
	_pruefe(absf(f.wassermenge() - menge - 5.0) < 0.4, "Hineingiessen (%.2f)" % f.wassermenge())

	var k := RigidBody3D.new()
	k.mass = 10.0
	var form := CollisionShape3D.new()
	form.shape = SphereShape3D.new()
	form.shape.radius = 0.3
	k.add_child(form)
	k.add_child(TerrainSchwimmer.new())
	t.add_child(k)
	k.position = Vector3(0, 3, 0)
	await _warte(4.0)
	_pruefe(absf(k.position.y - t.wasserhoehe_bei(k.position)) < 0.3 and k.get_child(1).im_wasser, "Schwimmer schwimmen darauf")
	q.menge = -8.0
	q.position = Vector3.ZERO
	q.radius = 2.0
	q.an = true
	await _warte(8.0)
	_pruefe(f.wassermenge() < 1.0, "Ein Abfluss leert das Becken (%.2f)" % f.wassermenge())
	f.stoppe()
	_pruefe(not t.ist_wasser(Vector3.ZERO) and t._bereiche.is_empty(), "Ausgeschaltet gilt wieder das gemalte Wasser")
	t.free()


func _pruefe_damm() -> void:
	print("Fluss und Damm")
	var d := TerrainDaten.neu(64)
	_ziehe(d, W.FLUSS, 2.5, [Vector2(-32, 0), Vector2(32, 0)], { stroemung = 1.5 })
	var t := _neue_welt(d)
	var f := TerrainFliesswasser.new()
	t.add_child(f)
	await _warte(6.0)
	var spiegel := f.spiegel_bei(Vector3.ZERO)
	_pruefe(absf(spiegel + 0.2) < 0.12 and t.stroemung_bei(Vector3.ZERO).x > 0.3, "Der gemalte Fluss fliesst weiter (Spiegel %.2f, %.1f m/s)" % [spiegel, t.stroemung_bei(Vector3.ZERO).x])
	_pruefe(t._wasser_material.get_shader_parameter(&"aussparungen") == 1, "Das gemalte Wasser macht Platz")
	var damm := StaticBody3D.new()
	damm.add_to_group(&"staut")
	var form := CollisionShape3D.new()
	form.shape = BoxShape3D.new()
	form.shape.size = Vector3(1, 4, 12)
	damm.add_child(form)
	t.add_child(damm)
	damm.position = Vector3(4, -0.8, 0)
	await _warte(10.0)
	var davor := f.spiegel_bei(Vector3(1, 0, 0))
	var dahinter := f.spiegel_bei(Vector3(7, 0, 0))
	_pruefe(davor > spiegel + 0.15 and davor > dahinter + 0.2, "Der Damm staut (%.2f davor, %.2f dahinter)" % [davor, dahinter])
	_pruefe(t.ist_wasser(Vector3(0, 0, 4)), "und der Fluss tritt ueber die Ufer")
	damm.position.y = 6.0
	await _warte(8.0)
	_pruefe(f.spiegel_bei(Vector3(1, 0, 0)) < davor - 0.1, "Geoeffnet laeuft es ab (%.2f)" % f.spiegel_bei(Vector3(1, 0, 0)))
	t.free()


func _pruefe_klippe() -> void:
	print("Ueber die Klippe")
	var t := _neue_welt(_fall_karte())
	var f := TerrainFliesswasser.new()
	f.feinheit = 4
	t.add_child(f)
	await _warte(3.0)
	var mm := f._straenge.multimesh
	_pruefe(t._faelle.mesh == null and mm.visible_instance_count >= 6, "Der Wasserfall besteht aus runden Straengen (%d)" % mm.visible_instance_count)
	_pruefe(f.tiefe_bei(Vector3(-8, 0, 0)) > 0.6, "Der Fluss oben laeuft nicht leer (%.2f m tief)" % f.tiefe_bei(Vector3(-8, 0, 0)))
	var vorher := mm.visible_instance_count
	f.giesse(Vector3(-8, 0, 7), 20.0, 2.0)
	await _warte(1.5)
	_pruefe(mm.visible_instance_count > vorher + 4, "Uebergelaufenes stuerzt auch daneben hinab (%d)" % mm.visible_instance_count)
	f.stoppe()
	_pruefe(t._faelle.mesh != null, "Ausgeschaltet ist der gemalte Wasserfall wieder da")
	t.free()


func _teilchen(f: TerrainFluessigkeit) -> PackedFloat32Array:
	return f._rechner.rd.buffer_get_data(f._puffer[0]).to_float32_array()


func _pruefe_fluessigkeit() -> void:
	print("Fluessigkeit")
	var t := _neue_welt(_fall_karte())
	var f := TerrainFluessigkeit.new()
	t.add_child(f)
	f.position = Vector3(-1.5, 2.4, 0)
	await _warte(3.0)
	_pruefe(f._faelle.size() == 1 and t._faelle.mesh == null, "Ersetzt den gemalten Wasserfall")
	_pruefe(f.lebende > 3000 and f.lebende < f.teilchen, "Es fliesst gleichmaessig nach (%d Teilchen)" % f.lebende)
	var p := _teilchen(f)
	var kaputt := 0
	var unter := 0
	var schnellstes := 0.0
	var unten := INF
	for i in f.teilchen:
		if p[i * 20 + 3] <= 0.0:
			continue
		var ort := Vector3(p[i * 20], p[i * 20 + 1], p[i * 20 + 2]) * f.zelle + f._ecke
		var v := Vector3(p[i * 20 + 4], p[i * 20 + 5], p[i * 20 + 6]) * f.zelle
		if not ort.is_finite() or not v.is_finite():
			kaputt += 1
			continue
		if ort.y < t.hoehe_bei(ort) - f.zelle:
			unter += 1
		unten = minf(unten, ort.y)
		schnellstes = maxf(schnellstes, v.length())
	_pruefe(kaputt == 0 and unter < f.lebende * 0.01, "Kein Teilchen kaputt oder im Boden (%d, %d)" % [kaputt, unter])
	_pruefe(unten < 0.0 and schnellstes > 6.0 and schnellstes < 14.0, "Es faellt bis ins Becken, hoechstens %.1f m/s" % schnellstes)
	var k := CharacterBody3D.new()
	t.add_child(k)
	t.spieler = k
	k.position = Vector3(-2.4, 0.4, 0)
	await _warte(1.0)
	p = _teilchen(f)
	var drin := 0
	for i in f.teilchen:
		if p[i * 20 + 3] > 0.0 and (Vector3(p[i * 20], p[i * 20 + 1], p[i * 20 + 2]) * f.zelle + f._ecke).distance_to(k.position + Vector3.UP * 1.15) < 0.25:
			drin += 1
	_pruefe(drin < 6, "Es fliesst um die Figur herum (%d in ihr)" % drin)
	f.laeuft = false
	var vorher := f._samen
	await _warte(0.3)
	_pruefe(f._samen == vorher, "Laesst sich anhalten")
	f.stoppe()
	_pruefe(t._faelle.mesh != null and not f.ist_aktiv(), "Ausgeschaltet ist der gemalte Wasserfall wieder da")
	f.laeuft = true
	f.starte()
	await _warte(0.5)
	_pruefe(f.ist_aktiv(), "und laesst sich neu starten")
	f.queue_free()

	var b := TerrainFluessigkeit.new()
	b.groesse = Vector3(5, 5, 5)
	b.ersetzt_wasserfall = false
	b.dauer = 3.0
	var q := TerrainQuelle.new()
	q.menge = 0.4
	q.radius = 0.3
	q.druck = 6.0
	q.rotation.x = PI / 2.0
	q.position.y = -1.8
	b.add_child(q)
	t.add_child(b)
	b.position = Vector3(14, 2.2, 14)
	await _warte(1.2)
	p = _teilchen(b)
	var hoch := 0.0
	for i in b.teilchen:
		if p[i * 20 + 3] > 0.0:
			hoch = maxf(hoch, p[i * 20 + 1] * b.zelle + b._ecke.y)
	_pruefe(hoch > 1.2 and hoch < 3.5, "Ein Springbrunnen steigt %.1f m hoch" % hoch)
	t.free()
	await _warte(0.2)
