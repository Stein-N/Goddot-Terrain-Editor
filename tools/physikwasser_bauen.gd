extends "res://tools/beispiel_bauen.gd"
## Baut beispiel/physikwasser.tscn: fliessendes Wasser mit Schleuse, echte Fluessigkeit am Wasserfall, Springbrunnen.
## Aufruf: godot --headless --path . --script res://tools/physikwasser_bauen.gd


func _init() -> void:
	seed(5)
	d = TerrainDaten.neu(128)
	_ziehe(Pinsel.Werkzeug.PLATEAU, 44, [Vector2(-34, -28)], { eckig = true, stufe = 5.0 })
	_ziehe(Pinsel.Werkzeug.SEE, 20, [Vector2(38, 26), Vector2(44, 32)], { tiefe = 4.0 })
	# Der Fluss: Plateau, Wasserfall, dann durch die Ebene in den See.
	_ziehe(Pinsel.Werkzeug.FLUSS, 5, _rund([Vector2(-50, -36), Vector2(-34, -30), Vector2(-18, -20), Vector2(-4, -8), Vector2(8, 4), Vector2(22, 12), Vector2(38, 26)]), { tiefe = 1.4, stroemung = 1.6 })
	# Zweiter Bach mit eigenem Wasserfall fuer den Vergleich der Stufen.
	_ziehe(Pinsel.Werkzeug.FLUSS, 4, _rund([Vector2(-50, -20), Vector2(-38, -14), Vector2(-32, -2), Vector2(-22, 18), Vector2(-20, 44)]), { tiefe = 1.2 })
	_ziehe(Pinsel.Werkzeug.BODEN, 9, [Vector2(-44, 22), Vector2(-43, 22)], { boden = TerrainDaten.Boden.PFLASTER })
	d.szene = "res://beispiel/physikwasser.tscn"
	ResourceSaver.save(d, "res://beispiel/physikwasser_karte.res", ResourceSaver.FLAG_COMPRESS)
	d.take_over_path("res://beispiel/physikwasser_karte.res")
	_baue_szene("physikwasser", Vector3(4, 0.6, 14), func(wurzel: Node, t: TerrainWelt) -> void:
		t.wasser_sperrt = false
		var fliesst := TerrainFliesswasser.new()
		fliesst.name = "Fliesswasser"
		fliesst.groesse = 32
		fliesst.feinheit = 4
		fliesst.position = Vector3(10, 0, 5)
		_haenge(wurzel, fliesst)
		_haenge_mit(wurzel, _tor())
		var fall := TerrainFluessigkeit.new()
		fall.name = "EchterWasserfall"
		_haenge(wurzel, fall)
		fall.position = _mitte_des_falls(Vector2(-14, -16))
		_haenge_mit(wurzel, _brunnen())
		var gut := Node3D.new()
		gut.name = "Treibgut"
		gut.set_script(load("res://beispiel/treibgut.gd"))
		gut.position = Vector3(-34, 6, -30)
		_haenge(wurzel, gut))
	print("Physikwasser fertig")
	quit()


func _haenge_mit(wurzel: Node, was: Node) -> void:
	_haenge(wurzel, was)
	for kind in was.get_children():
		kind.owner = wurzel


func _ziehe(w: Pinsel.Werkzeug, breite: float, pfad: PackedVector2Array, mehr := {}) -> void:
	var p := _neu(w, breite)
	for was: StringName in mehr:
		p.set(was, mehr[was])
	p.beginne(d, pfad[0])
	if w in [Pinsel.Werkzeug.PLATEAU, Pinsel.Werkzeug.SEE, Pinsel.Werkzeug.BODEN]:
		for ort in pfad:
			p.tupfe(ort)
	else:
		p.linie(pfad)
	p.beende()


## Der gemalte Wasserfall, der "nahe" am naechsten liegt. Der Kasten reicht von ueber der Kante bis ins Becken.
func _mitte_des_falls(nahe: Vector2) -> Vector3:
	var bester := Vector2.INF
	var vorn := Vector2.ZERO
	for i in range(0, d.faelle.size(), 4):
		var a := Vector2(d.faelle[i], d.faelle[i + 1])
		var b := Vector2(d.faelle[i + 2], d.faelle[i + 3])
		if ((a + b) * 0.5).distance_to(nahe) < bester.distance_to(nahe):
			bester = (a + b) * 0.5
			vorn = TerrainDaten.sprungrichtung(a, b)
	return Vector3(bester.x + vorn.x * 2.0, 2.6, bester.y + vorn.y * 2.0)


func _tor() -> AnimatableBody3D:
	var tor := AnimatableBody3D.new()
	tor.name = "Schleuse"
	tor.set_script(load("res://beispiel/schleuse.gd"))
	tor.add_to_group(&"staut", true)
	tor.position = Vector3(12.5, -0.55, 7.2)
	tor.rotation.y = deg_to_rad(-38)
	var form := CollisionShape3D.new()
	form.name = "Form"
	form.shape = BoxShape3D.new()
	form.shape.size = Vector3(0.5, 2.4, 8.5)
	tor.add_child(form)
	var bild := MeshInstance3D.new()
	bild.name = "Bild"
	bild.mesh = BoxMesh.new()
	bild.mesh.size = form.shape.size
	var holz := StandardMaterial3D.new()
	holz.albedo_color = Color(0.53, 0.38, 0.29)
	bild.mesh.material = holz
	tor.add_child(bild)
	return tor


func _brunnen() -> TerrainFluessigkeit:
	var f := TerrainFluessigkeit.new()
	f.name = "Springbrunnen"
	f.groesse = Vector3(7, 5, 7)
	f.zelle = 0.12
	f.teilchen = 30000
	f.dauer = 5.0
	f.ersetzt_wasserfall = false
	f.position = Vector3(-44, 2.2, 22)
	var q := TerrainQuelle.new()
	q.name = "Quelle"
	q.menge = 0.45
	q.radius = 0.35
	q.druck = 7.0
	q.position = Vector3(0, -1.9, 0)
	q.rotation.x = PI / 2.0 # Minus-Z zeigt nach oben.
	f.add_child(q)
	return f
