extends SceneTree
## Stroemung, Auftrieb und Wellen. Aufruf: godot --headless --fixed-fps 60 --path . --script res://tests/test_stroemung.gd

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Wellen := preload("res://addons/terrain_editor/terrain_wellen.gd")
const W := Pinsel.Werkzeug

var _fehler := 0
var _anzahl := 0


func _init() -> void:
	_teste.call_deferred()


func _teste() -> void:
	_pruefe_daten()
	_pruefe_netz()
	await _pruefe_figur()
	await _pruefe_schwimmer()
	await _pruefe_wellen()
	await _miss_tempo()
	print("\n%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe(gut: bool, was: String) -> void:
	_anzahl += 1
	if not gut:
		_fehler += 1
	print("  %s  %s" % ["ok    " if gut else "FEHLER", was])


func _ziehe(d: TerrainDaten, w: Pinsel.Werkzeug, radius: float, pfad: Array[Vector2], mehr := {}) -> Dictionary:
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
	return p.beende()


## Plateau, Fluss mit Wasserfall und ein See am Ende.
func _neue_karte() -> TerrainDaten:
	var d := TerrainDaten.neu(64)
	_ziehe(d, W.PLATEAU, 14.0, [Vector2(-18, 0)], { eckig = true, stufe = 4.0 })
	_ziehe(d, W.SEE, 7.0, [Vector2(22, 0)], { tiefe = 3.0 })
	_ziehe(d, W.FLUSS, 2.5, [Vector2(-28, 0), Vector2(22, 0)])
	return d


func _neue_welt(d: TerrainDaten) -> TerrainWelt:
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	return t


func _pruefe_daten() -> void:
	print("Stroemung merken")
	var d := TerrainDaten.neu(64)
	var strich := _ziehe(d, W.FLUSS, 3.0, [Vector2(20, 10), Vector2(-20, 10)], { stroemung = 2.0 })
	var mitte := d.stroemung_bei(Vector2(0, 10))
	_pruefe(mitte.distance_to(Vector2(-2, 0)) < 0.1, "Ein ebener Fluss fliesst in Zeichenrichtung (%s)" % mitte)
	_pruefe(d.stroemung_bei(Vector2(0, 12)).length() < 1.5 and d.stroemung_bei(Vector2(0, 12)).x < -0.3, "Am Ufer langsamer als in der Mitte")
	_pruefe(d.stroemung_bei(Vector2(0, 0)) == Vector2.ZERO, "An Land keine Stroemung")
	var nachher := d.gesamt()
	d.schreibe(strich.vorher)
	_pruefe(d.stroemung_an(d._naechster_punkt(Vector2(0, 10))) == Vector2.ZERO, "Rueckgaengig nimmt sie zurueck")
	d.schreibe(strich.nachher)
	_pruefe(d.stroemung_x == nachher.stroemung_x and d.stroemung_z == nachher.stroemung_z, "Wiederholen bringt sie zurueck")
	_ziehe(d, W.FLUSS, 3.0, [Vector2(-20, 10), Vector2(20, 10)], { stroemung = 0.5 })
	_pruefe(d.stroemung_bei(Vector2(0, 10)).distance_to(Vector2(0.5, 0)) < 0.1, "Nachziehen aendert Richtung und Tempo")

	var gross := TerrainDaten.neu(64)
	gross.schreibe(d.in_groesse(128))
	_pruefe(gross.stroemung_bei(Vector2(0, 10)).distance_to(Vector2(0.5, 0)) < 0.1, "Kartengroesse aendern behaelt sie")
	_ziehe(d, W.FLUSS, 3.0, [Vector2(-32, -10), Vector2(32, -10)])
	var nachbar := TerrainDaten.neu(64)
	nachbar.schliesse_an(TerrainDaten.Seite.WEST, d)
	_pruefe(nachbar.stroemung_bei(Vector2(-31.5, -10)).x > 0.7, "Die Nachbarkarte fliesst in gleicher Richtung weiter")
	var pfad := "user://stroemung_test.res"
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	var geladen := ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainDaten
	_pruefe(geladen.stroemung_x == d.stroemung_x, "Speichern und laden")
	DirAccess.remove_absolute(pfad)
	_ziehe(d, W.SEE, 4.0, [Vector2(0, 10)])
	_ziehe(d, W.SEE, 4.0, [Vector2(-10, -10)], { umkehren = true })
	_pruefe(d.stroemung_x[d._naechster_punkt(Vector2(-10, -10))] == 0, "Zuschuetten entfernt sie")

	d = _neue_karte()
	_pruefe(d.stroemung_bei(Vector2(22, 0)) == Vector2.ZERO and d.stroemung_bei(Vector2(10, 0)).x > 0.8, "Im See laeuft sie aus")
	_ziehe(d, W.FLUSS, 2.5, [Vector2(10, 20), Vector2(10, 28)])
	var alt := _neue_karte()
	alt.stroemung_x = PackedByteArray()
	alt.stroemung_z = PackedByteArray()
	var t := _neue_welt(alt)
	_pruefe(t.stroemung_bei(Vector3(-16, 0, 0)) == Vector3.ZERO and t.stroemung_bei(Vector3(-4.5, 0, 0)).x > 1.5, "Aeltere Karten laden, dort zieht es nur am Wasserfall")
	t.daten = _neue_karte()
	t.rotation.y = PI / 2
	_pruefe(t.stroemung_bei(t.to_global(Vector3(-16, 0, 0))).distance_to(Vector3(0, 0, -1)) < 0.1, "Gedrehte Karten liefern die Weltrichtung")
	t.free()


## Stellen, an denen Wasser im Abstand von einem Meter gegeneinander laeuft.
func _gegenstellen(d: TerrainDaten) -> int:
	var n := d.punkte()
	var zahl := 0
	for i in n * n - 2 * n - 2:
		var v := d.stroemung_an(i)
		if v.length() < 0.15 or d.wasser[i] <= d.hoehen[i]:
			continue
		for k: int in [i + 2, i + 2 * n, i + 2 * n + 2, i + 2 * n - 2]:
			var u := d.stroemung_an(k)
			if d.wasser[k] > d.hoehen[k] and absf(d.wasser[k] - d.wasser[i]) < 0.45 and u.length() > 0.15 and u.normalized().dot(v.normalized()) < -0.5:
				zahl += 1
	return zahl


func _pruefe_netz() -> void:
	print("Verbundene Fluesse")
	# Drei Wasserfaelle, ein gemeinsamer Ausgang. Jeder Strich mal hin, mal zurueck gezogen, in zwei Reihenfolgen.
	var falsch := []
	var laengste := 0
	for muster in 12:
		var d := TerrainDaten.neu(64)
		_ziehe(d, W.PLATEAU, 32.0, [Vector2(0, -50)], { eckig = true, stufe = 2.0 })
		var striche := [[Vector2(0, -28), Vector2(0, 24)], [Vector2(-18, -28), Vector2(-18, -8)], [Vector2(18, -28), Vector2(18, -8)],
				[Vector2(-18, -8), Vector2(-14, 3), Vector2(0, 8)], [Vector2(18, -8), Vector2(14, 3), Vector2(0, 8)]]
		if muster % 3 == 2:
			striche = [striche[3], striche[4], striche[1], striche[0], striche[2]]
		for k in striche.size():
			var pfad: Array[Vector2] = []
			pfad.assign(striche[k])
			if (muster * 7) >> k & 1:
				pfad.reverse()
			var zeit := Time.get_ticks_msec()
			_ziehe(d, W.FLUSS, 2.5, pfad)
			laengste = maxi(laengste, Time.get_ticks_msec() - zeit)
		var hinab := [Vector2(0, 16), Vector2(0, -5), Vector2(-18, -9), Vector2(18, -9)].all(func(o: Vector2) -> bool: return d.stroemung_bei(o).y > 0.4)
		if _gegenstellen(d) > 0 or not hinab or d.stroemung_bei(Vector2(-9, 5)).x < 0.3 or d.stroemung_bei(Vector2(9, 5)).x > -0.3:
			falsch.append([muster, _gegenstellen(d)])
	_pruefe(falsch.is_empty(), "Drei Wasserfaelle laufen zusammen, egal wie gezogen wird %s (laengster Strich %d ms)" % [falsch, laengste])

	# Ein Arm, der gegen die Richtung nach aussen gezogen wird, ist eine Gabelung und bleibt es.
	var d := TerrainDaten.neu(64)
	_ziehe(d, W.FLUSS, 2.5, [Vector2(-28, 0), Vector2(28, 0)])
	var strich := _ziehe(d, W.FLUSS, 2.5, [Vector2(0, 0), Vector2(14, 20)])
	_pruefe(d.stroemung_bei(Vector2(8, 11.4)).y > 0.5 and d.stroemung_bei(Vector2(-15, 0)).x > 0.8 and d.stroemung_bei(Vector2(15, 0)).x > 0.8 and _gegenstellen(d) == 0, "Eine Gabelung fliesst in beide Arme")
	_ziehe(d, W.FLUSS, 2.5, [Vector2(-14, -22), Vector2(-10, 0)])
	_pruefe(d.stroemung_bei(Vector2(-12, -11)).y > 0.5 and _gegenstellen(d) == 0, "Ein Zufluss muendet ein")

	# Zwei Fluesse laufen aufeinander zu: Der neue Strich gibt nach, das alte Wasser fliesst durch ihn ab.
	d = TerrainDaten.neu(64)
	_ziehe(d, W.FLUSS, 2.5, [Vector2(-28, 0), Vector2(0, 0)])
	strich = _ziehe(d, W.FLUSS, 2.5, [Vector2(28, 0), Vector2(0, 0)])
	_pruefe(d.stroemung_bei(Vector2(-15, 0)).x > 0.8 and d.stroemung_bei(Vector2(15, 0)).x > 0.8 and _gegenstellen(d) == 0, "Gegeneinander gezogen: Es fliesst durch")
	var fertig := d.gesamt()
	d.schreibe(strich.vorher)
	_pruefe(d.stroemung_bei(Vector2(-15, 0)).x > 0.8 and d.stroemung_bei(Vector2(15, 0)) == Vector2.ZERO, "Rueckgaengig")
	d.schreibe(strich.nachher)
	_pruefe(d.stroemung_x == fertig.stroemung_x and d.stroemung_z == fertig.stroemung_z, "Wiederholen")

	# Der Wasserfall liefert, der See nimmt auf. Das Stueck dazwischen wird falsch herum gezogen.
	d = TerrainDaten.neu(64)
	_ziehe(d, W.PLATEAU, 14.0, [Vector2(-18, 0)], { eckig = true, stufe = 4.0 })
	_ziehe(d, W.SEE, 7.0, [Vector2(22, 0)], { tiefe = 3.0 })
	_ziehe(d, W.FLUSS, 2.5, [Vector2(-28, 0), Vector2(4, 0)])
	_ziehe(d, W.FLUSS, 2.5, [Vector2(22, 0), Vector2(3, 0)])
	_pruefe(d.stroemung_bei(Vector2(9, 0)).x > 0.5 and _gegenstellen(d) == 0, "Vom Wasserfall in den See, auch rueckwaerts gezogen (%s)" % d.stroemung_bei(Vector2(9, 0)))

	# Um eine Insel herum.
	d = TerrainDaten.neu(64)
	_ziehe(d, W.FLUSS, 2.0, [Vector2(-28, 0), Vector2(-10, 0)])
	_ziehe(d, W.FLUSS, 2.0, [Vector2(10, 0), Vector2(28, 0)])
	_ziehe(d, W.FLUSS, 2.0, [Vector2(-10, 0), Vector2(0, -10), Vector2(10, 0)])
	_ziehe(d, W.FLUSS, 2.0, [Vector2(10, 0), Vector2(0, 10), Vector2(-10, 0)])
	_pruefe(d.stroemung_bei(Vector2(0, -8.6)).x > 0.3 and d.stroemung_bei(Vector2(0, 8.6)).x > 0.3 and _gegenstellen(d) == 0, "Um eine Insel fliesst es auf beiden Seiten in gleicher Richtung (%s, %s, %d)" % [d.stroemung_bei(Vector2(0, -8.6)), d.stroemung_bei(Vector2(0, 8.6)), _gegenstellen(d)])


func _neue_figur(ort: Vector3) -> CharacterBody3D:
	var k := CharacterBody3D.new()
	var form := CollisionShape3D.new()
	form.shape = CapsuleShape3D.new()
	form.shape.radius = 0.3
	form.shape.height = 1.6
	form.position.y = 0.8
	k.add_child(form)
	root.add_child(k)
	k.position = ort
	return k


func _pruefe_figur() -> void:
	print("Figuren im Fluss")
	var t := _neue_welt(_neue_karte())
	var k := _neue_figur(Vector3(-20, 2.7, 0))
	t.spieler = k
	for i in 120:
		await physics_frame
	_pruefe(k.position.x > -18.6 and k.position.x < -17.5, "Die Stroemung nimmt die Figur mit (%.1f m in 2 s)" % (k.position.x + 20.0))
	k.position = Vector3(-20, 2.9, 0.8)
	for i in 1800:
		var tief := t.wasserhoehe_bei(k.position) - k.position.y
		k.velocity.y = clampf((tief - 1.1) * 4.0, -2.0, 3.0) if tief > 1.0 else k.velocity.y - 0.3
		k.move_and_slide()
		await physics_frame
	_pruefe(k.position.x > 2.0 and k.position.y < 0.0, "Auch dicht am Ufer treibt sie bis hinter den Wasserfall (x = %.1f)" % k.position.x)
	k.velocity = Vector3.ZERO
	k.position = Vector3(-20, 3.6, 0)
	for i in 60:
		await physics_frame
	_pruefe(absf(k.position.x + 20.0) < 0.01, "Knoecheltief steht sie fest")
	k.position = Vector3(-20, 4.5, 0)
	for i in 60:
		await physics_frame
	_pruefe(absf(k.position.x + 20.0) < 0.01, "Auf einem Steg darueber ebenso")
	k.position = Vector3(-20, 2.7, 0)
	t.stroemung_schiebt = false
	for i in 60:
		await physics_frame
	_pruefe(absf(k.position.x + 20.0) < 0.01, "Laesst sich abschalten")
	_pruefe(TerrainWelt.karte_bei(k, k.position) == t and TerrainWelt.karte_bei(k, Vector3(500, 0, 0)) == null, "Die Karte unter einem Ort finden")
	k.free()
	t.free()


func _pruefe_schwimmer() -> void:
	print("Treibende Dinge")
	var t := _neue_welt(_neue_karte())
	var dinge: Array[RigidBody3D] = []
	for i in 3:
		var k := RigidBody3D.new()
		k.mass = [2.0, 20.0, 200.0][i]
		var form := CollisionShape3D.new()
		form.shape = [SphereShape3D.new(), BoxShape3D.new(), CylinderShape3D.new()][i]
		if i == 0: form.shape.radius = 0.3
		elif i == 1: form.shape.size = Vector3(1.0, 0.3, 1.0)
		else:
			form.shape.radius = 0.3
			form.shape.height = 1.2
		k.add_child(form)
		k.add_child(TerrainSchwimmer.new())
		root.add_child(k)
		k.position = Vector3(-24 + i * 3, 4.5, 0)
		dinge.append(k)
	for i in 300:
		await physics_frame
	_pruefe(dinge.all(func(k: RigidBody3D) -> bool: return absf(k.position.y - 3.8) < 0.25 and k.get_child(1).im_wasser), "Leichtes und Schweres schwimmt oben")
	_pruefe(dinge[1].basis.y.y > 0.97 and absf(dinge[2].basis.y.y) < 0.3, "Das Floss liegt flach, die Tonne legt sich hin")
	_pruefe(dinge.all(func(k: RigidBody3D) -> bool: return k.linear_velocity.x > 0.6), "Alle treiben flussabwaerts")
	for i in 60 * 34:
		await physics_frame
	_pruefe(dinge.all(func(k: RigidBody3D) -> bool: return k.position.x > 3.0 and absf(k.position.y + 0.2) < 0.35), "Sie stuerzen den Wasserfall hinab und tauchen wieder auf %s" % [dinge.map(func(k: RigidBody3D) -> float: return snappedf(k.position.x, 0.1))])
	dinge[0].position = Vector3(0, 3, 20)
	dinge[0].linear_velocity = Vector3.ZERO
	for i in 240:
		await physics_frame
	_pruefe(not dinge[0].get_child(1).im_wasser and dinge[0].position.y < 0.5, "An Land liegt es ganz normal")
	var falsch := TerrainSchwimmer.new()
	_pruefe(falsch._get_configuration_warnings().size() == 1, "Warnung, wenn der Schwimmer falsch haengt")
	falsch.free()
	for k in dinge:
		k.free()
	t.free()


func _pruefe_wellen() -> void:
	print("Wellen")
	Wellen.leere()
	var t := _neue_welt(_neue_karte())
	var zweite := _neue_welt(TerrainDaten.neu(64))
	zweite.position.x = 64
	var k := _neue_figur(Vector3(22, -1.3, 0))
	t.spieler = k
	zweite.spieler = k
	for i in 3:
		await physics_frame
	_pruefe(Wellen._ringe.size() == 1, "Ein Ring beim Hineingehen, auch mit zwei Karten")
	for i in 30:
		await physics_frame
	_pruefe(Wellen._ringe.size() == 1, "Kurzes Stillstehen macht keine weiteren")
	for i in 90:
		k.position.x = 20 + sin(i * 0.05) * 3.0
		k.position.z = cos(i * 0.05) * 3.0 - 3.0
		await physics_frame
	var schnell := Wellen._ringe.size()
	_pruefe(schnell > 10, "Schwimmen zieht ein Kielwasser (%d Ringe)" % schnell)
	var kreis: Vector4 = t._wasser_material.get_shader_parameter(&"ring_kreis")
	_pruefe(kreis.w > 10.0 and zweite._wasser_material.get_shader_parameter(&"ring_kreis") == kreis, "Der Shader beider Karten bekommt sie")
	k.position = Vector3(0, 5, 20)
	for i in 200:
		await physics_frame
	_pruefe(Wellen._ringe.is_empty() and t._wasser_material.get_shader_parameter(&"ring_kreis").w == 0.0, "Danach wird das Wasser wieder glatt")
	for i in 200:
		t.mache_welle(Vector3(22, 0, 0))
	t.mache_welle(Vector3(0, 0, 20))
	_pruefe(Wellen._ringe.size() == Wellen.HOECHSTENS, "Hoechstens %d Ringe, an Land keiner" % Wellen.HOECHSTENS)
	Wellen.leere()
	t.wellen = false
	t.mache_welle(Vector3(22, 0, 0))
	_pruefe(Wellen._ringe.is_empty(), "Wellen lassen sich abschalten")

	# Wer nur treibt, macht kein Kielwasser.
	t.wellen = true
	var ort := Vector3(-20, 3.8, 0)
	var beginn := Wellen.zeit
	while Wellen.zeit - beginn < 1.0: # Eine Sekunde lang, egal wie viele Bilder das sind.
		ort.x = -20.0 + Wellen.zeit - beginn
		Wellen.spur(7, ort, 3.0, Vector2(1, 0))
		await process_frame
	_pruefe(Wellen._ringe.size() <= 1, "Mit der Stroemung treiben macht kein Kielwasser")
	k.free()
	t.free()
	zweite.free()
	Wellen.leere()


func _miss_tempo() -> void:
	print("Tempo")
	var t := _neue_welt(_neue_karte())
	var a := Time.get_ticks_usec()
	for i in 1000:
		t.stroemung_bei(Vector3(-16, 0, 0))
	print("  Stroemung abfragen: %.1f us" % ((Time.get_ticks_usec() - a) / 1000.0))
	var k := RigidBody3D.new()
	var form := CollisionShape3D.new()
	form.shape = BoxShape3D.new()
	k.add_child(form)
	var s := TerrainSchwimmer.new()
	k.add_child(s)
	root.add_child(k)
	k.position = Vector3(-16, 3.8, 0)
	await physics_frame
	a = Time.get_ticks_usec()
	for i in 1000:
		s._physics_process(0.016)
	print("  Ein Schwimmer je Schritt: %.1f us" % ((Time.get_ticks_usec() - a) / 1000.0))
	for i in 64:
		Wellen.ring(Vector3(22, 0, 0), 1.0)
	a = Time.get_ticks_usec()
	for i in 200:
		Wellen._bild = -1
		Wellen.weiter(0.0)
		Wellen.stelle_ein(t._wasser_material)
	print("  64 Ringe je Bild: %.1f us" % ((Time.get_ticks_usec() - a) / 200.0))
	k.free()
	t.free()
	Wellen.leere()
