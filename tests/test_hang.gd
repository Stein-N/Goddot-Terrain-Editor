extends "res://tests/test_terrain.gd"
## Prueft den Abhang-Pinsel: Vorsprung, Ausbeulen, Steiler und Zerklueften.
## Aufruf: godot --headless --path . --script res://tests/test_hang.gd

const H := Pinsel.Hang


func _laufe() -> void:
	_pruefe_vorsprung()
	_pruefe_uebergang()
	_pruefe_ausbeulen()
	_pruefe_steiler()
	_pruefe_zerklueften()
	_pruefe_gemeinsames()
	await _pruefe_stehen()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


## Unten eben auf 0, oben eben auf "hoch", dazwischen ein Hang nach +X hinab. Seine Mitte liegt bei x = 0.
func _hang(steigung := 1.0, hoch := 10.0) -> TerrainDaten:
	var d := TerrainDaten.neu(64)
	var n := d.punkte()
	for i in d.hoehen.size():
		d.hoehen[i] = clampf(hoch * 0.5 - (i % n * 0.5 - 32.0) * steigung, 0.0, hoch)
	return d


func _former(form: Pinsel.Hang, radius := 4.0, umkehren := false) -> Pinsel:
	var p := _pinsel(W.HANG, radius)
	p.hang = form
	p.umkehren = umkehren
	return p


func _halte(p: Pinsel, d: TerrainDaten, ort: Vector2, dauer := 1.0) -> Dictionary:
	p.beginne(d, ort)
	for i in roundi(dauer * 30.0):
		p.tupfe(ort)
	return p.beende()


## Steilste Stelle entlang X.
func _steilste(d: TerrainDaten, z := 0.0) -> float:
	var aus := 0.0
	for i in 127:
		aus = maxf(aus, absf(d.hoehe_bei(Vector2(-32 + i * 0.5, z)) - d.hoehe_bei(Vector2(-31.5 + i * 0.5, z))) / 0.5)
	return aus


func _pruefe_vorsprung() -> void:
	print("Vorsprung")
	for unruhe: float in [0.0, 0.4, 1.0]:
		var d := _hang()
		var alt := d.hoehen.duplicate()
		var p := _former(H.VORSPRUNG, 4.0)
		p.unruhe = unruhe
		var orte: Array[Vector2] = []
		for i in 21:
			orte.append(Vector2(sin(i) * 0.3, -8 + i * 0.8)) # Mit zittriger Hand gezogen.
		var strich := _male(p, d, orte)
		var schief := 0.0
		var breit := INF
		for z in range(-7, 8):
			var x := 1.0 # Davor rundet sich die Kehle zur Wand hin.
			while absf(d.hoehe_bei(Vector2(x, z)) - 5.0) < 0.02:
				x += 0.1
			breit = minf(breit, x)
			schief = maxf(schief, absf(d.hoehe_bei(Vector2(1.0, z)) - 5.0))
		_pruefe(schief < 0.01 and breit > 4.0 * (1.0 - 0.45 * unruhe) - 0.5, "Unruhe %.1f: ueberall eben auf der Hoehe des Klicks, mindestens %.1f m breit" % [unruhe, breit])
		var gesenkt := false
		for i in alt.size():
			gesenkt = gesenkt or d.hoehen[i] < alt[i] - 0.001
		_pruefe(not gesenkt and _steilste(d) > 1.2, "Der Hang darueber bleibt stehen, vorn geht es steiler hinab als vorher (%.1f)" % _steilste(d))
		d.schreibe(strich.vorher)
		_pruefe(d.hoehen == alt, "Rueckgaengig")
		d.schreibe(strich.nachher)
		_pruefe(d.hoehen != alt and is_equal_approx(d.hoehe_bei(Vector2(1, 0)), 5.0), "Wiederholen")
	var d := _hang()
	_male(_former(H.VORSPRUNG, 4.0, true), d, [Vector2.ZERO])
	_pruefe(is_equal_approx(d.hoehe_bei(Vector2(-1.5, 0)), 5.0) and is_equal_approx(d.hoehe_bei(Vector2(1.5, 0)), 3.5), "Umschalt graebt eine Nische und laesst den Hang darunter stehen")


## Groesster Winkel zwischen den Normalen zweier Stellen, die 50 cm auseinander liegen.
func _knick(d: TerrainDaten) -> float:
	var aus := 0.0
	for z in range(-24, 25):
		for x in range(-18, 19): # Oberkante und Fuss des Hangs selbst zaehlen nicht mit.
			var p := Vector2(x, z) * 0.5
			for ab: Vector2 in [Vector2(0.5, 0), Vector2(0, 0.5)]:
				aus = maxf(aus, rad_to_deg(d.normale_bei(p).angle_to(d.normale_bei(p + ab))))
	return aus


func _pruefe_uebergang() -> void:
	print("Uebergang")
	for umkehren: bool in [false, true]:
		for steigung: float in [0.7, 1.0, 1.6]:
			var knicke := []
			for breit: float in [0.5, 1.0, 2.0, 4.0]:
				var d := _hang(steigung, 32.0)
				var alt := d.hoehen.duplicate()
				var p := _former(H.VORSPRUNG, 3.0, umkehren)
				p.hang_uebergang = breit
				p.unruhe = 0.4
				var orte: Array[Vector2] = []
				for i in 25:
					orte.append(Vector2(sin(i * 0.4) * 0.3, -3.0 + i * 0.25))
				_male(p, d, orte)
				knicke.append(roundi(_knick(d)))
				if breit != 2.0:
					continue
				# Kein Wulst und keine Spitze: Vom Hang weg geht es nie wieder hinauf, und nirgends ragt etwas heraus.
				var heil := true
				for i in alt.size():
					heil = heil and (d.hoehen[i] <= alt[i] + 0.001 if umkehren else d.hoehen[i] >= alt[i] - 0.001)
					heil = heil and (i % 129 == 0 or d.hoehen[i] <= d.hoehen[i - 1] + 0.001)
				_pruefe(heil, "%s, Steigung %.1f: ohne Spitzen und Wuelste" % ["Nische" if umkehren else "Vorsprung", steigung])
			_pruefe(knicke[2] <= 40 and knicke[3] <= knicke[2] and knicke[2] < knicke[0], "Groesster Knick bei 0,5 / 1 / 2 / 4 m Uebergang: %s Grad" % [knicke])


func _pruefe_ausbeulen() -> void:
	print("Ausbeulen")
	for steigung: float in [0.5, 1.0, 5.0]:
		var d := _hang(steigung, 8.0)
		var vorher := d.duplicate(true) as TerrainDaten
		_halte(_former(H.AUSBEULEN, 5.0), d, Vector2.ZERO)
		# Wo liegt die halbe Hoehe jetzt?
		var x := 0.0
		while d.hoehe_bei(Vector2(x, 0)) > 4.0 and x < 20.0:
			x += 0.02
		_pruefe(x > 1.5 and x < 4.0, "Steigung %.1f: Der Hang steht %.1f m weiter vorn" % [steigung, x])
		var hoch := Array(d.hoehen).max() as float
		var tief := Array(d.hoehen).min() as float
		_pruefe(is_equal_approx(hoch, 8.0) and is_equal_approx(tief, 0.0), "Oberkante und Fuss bleiben gleich hoch")
		_pruefe(is_equal_approx(d.hoehe_bei(Vector2(0, 8)), vorher.hoehe_bei(Vector2(0, 8))), "Neben dem Pinsel aendert sich nichts")
	var d := _hang()
	_halte(_former(H.AUSBEULEN, 5.0, true), d, Vector2.ZERO)
	_pruefe(d.hoehe_bei(Vector2.ZERO) < 3.5, "Umschalt drueckt ihn ein")
	# Lange halten darf den Hang nicht falten: nach aussen geht es immer weiter hinab.
	d = _hang()
	_halte(_former(H.AUSBEULEN, 5.0), d, Vector2.ZERO, 10.0)
	var faltet := false
	for i in 127:
		faltet = faltet or d.hoehe_bei(Vector2(-31.5 + i * 0.5, 0)) > d.hoehe_bei(Vector2(-32 + i * 0.5, 0)) + 0.001
	_pruefe(not faltet, "Auch nach zehn Sekunden ohne Falten")


func _pruefe_steiler() -> void:
	print("Steiler")
	var d := _hang(0.7, 6.0)
	_halte(_former(H.STEILER, 6.0), d, Vector2.ZERO, 2.0)
	_pruefe(_steilste(d) > 2.0 and Array(d.hoehen).max() <= 6.001 and Array(d.hoehen).min() >= -0.001, "Aus Steigung 0,7 wird %.1f, nichts ragt darueber hinaus" % _steilste(d))
	var steil := _steilste(d)
	# Mit zittriger Hand laengs gezogen, darf die Wand trotzdem keine Falten werfen.
	var lang := _hang(0.7, 6.0)
	var orte: Array[Vector2] = []
	for i in 61:
		orte.append(Vector2(sin(i * 1.3) * 0.5, -15 + i * 0.5))
	_male(_former(H.STEILER, 6.0), lang, orte)
	var falte := 0.0
	for x in range(-4, 5):
		for z in range(-20, 21):
			falte = maxf(falte, absf(lang.hoehe_bei(Vector2(x, z * 0.5)) - lang.hoehe_bei(Vector2(x, z * 0.5 + 0.5))))
	_pruefe(falte < 0.35 and _steilste(lang) > 1.8, "Laengs gezogen ohne Falten (%.2f m, Steigung %.1f)" % [falte, _steilste(lang)])
	_halte(_former(H.STEILER, 6.0, true), d, Vector2.ZERO, 2.0)
	_pruefe(_steilste(d) < steil * 0.6, "Umschalt macht wieder weicher (%.1f)" % _steilste(d))


func _pruefe_zerklueften() -> void:
	print("Zerklueften")
	var d := _hang(2.0, 10.0)
	var orte: Array[Vector2] = []
	for i in 21:
		orte.append(Vector2(0, -20 + i * 2))
	var strich := _male(_former(H.ZERKLUEFTEN, 6.0), d, orte)
	var von := INF
	var bis := -INF
	for z in range(-18, 19):
		var x := -8.0
		while d.hoehe_bei(Vector2(x, z)) > 5.0:
			x += 0.05
		von = minf(von, x)
		bis = maxf(bis, x)
	_pruefe(bis - von > 1.5 and bis - von < 7.0, "Die Wand springt %.1f m vor und zurueck" % (bis - von))
	_pruefe(Array(d.hoehen).max() <= 10.001 and Array(d.hoehen).min() >= -0.001, "Ohne Zacken ueber Oberkante oder Fuss")
	var fertig := d.hoehen.duplicate()
	d.schreibe(strich.vorher)
	_male(_former(H.ZERKLUEFTEN, 6.0), d, orte + orte)
	_pruefe(d.hoehen == fertig, "Mehrfach ueber dieselbe Stelle schaukelt sich nicht auf")


func _pruefe_gemeinsames() -> void:
	print("Allgemein")
	for form: int in H.values():
		var eben := TerrainDaten.neu(64)
		_halte(_former(form), eben, Vector2.ZERO, 0.5)
		_pruefe(eben.hoehen.count(0.0) == eben.hoehen.size(), "%s laesst ebenen Boden in Ruhe" % H.keys()[form])
		var rand := _hang()
		_halte(_former(form, 6.0), rand, Vector2(0, -32), 0.5)
		_halte(_former(form, 20.0, true), rand, Vector2(-32, 32), 0.5)
		var heil := rand.ist_gueltig()
		for h in rand.hoehen:
			heil = heil and is_finite(h) and h > -1.0 and h < 11.0
		_pruefe(heil, "%s am Kartenrand" % H.keys()[form])
	_pruefe(Pinsel.wirkt_dauernd(W.HANG, H.AUSBEULEN) and not Pinsel.wirkt_dauernd(W.HANG, H.VORSPRUNG), "Nur Ausbeulen und Steiler wirken im Stillstand weiter")
	for radius: float in [3.0, 10.0]:
		for form: int in H.values():
			var d := TerrainDaten.neu(256)
			for i in d.hoehen.size():
				d.hoehen[i] = i % 513 * 0.3
			var p := _former(form, radius)
			p.beginne(d, Vector2.ZERO)
			var start := Time.get_ticks_usec()
			for i in 5:
				p.tupfe(Vector2(0, i))
			print("  %s %d m, je Abdruck: %.1f ms" % [H.keys()[form], radius * 2, (Time.get_ticks_usec() - start) / 5000.0])


func _pruefe_stehen() -> void:
	print("Im Spiel")
	var t := TerrainWelt.new()
	t.daten = _hang(1.5, 12.0)
	_male(_former(H.VORSPRUNG, 4.0), t.daten, [Vector2(0, -2), Vector2(0, 0), Vector2(0, 2)])
	root.add_child(t)
	var figur := CharacterBody3D.new()
	var form := CollisionShape3D.new()
	form.shape = CapsuleShape3D.new()
	form.position.y = 1.0
	figur.add_child(form)
	root.add_child(figur)
	figur.global_position = Vector3(1.5, 7.0, 0)
	for i in 90:
		await physics_frame
		figur.velocity.y -= 0.3
		figur.move_and_slide()
	_pruefe(figur.is_on_floor() and absf(figur.global_position.y - 6.0) < 0.1 and Vector2(figur.global_position.x - 1.5, figur.global_position.z).length() < 0.1, "Auf dem Vorsprung steht man, ohne zu rutschen")
	figur.free()
	t.free()
