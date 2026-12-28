extends "res://tests/test_terrain.gd"
## Prueft die Wellen am Meer: Abstand zum Ufer, wie weit das Wasser den Strand hinauflaeuft, Schwimmer und Kartengrenzen. Wie
## es aussieht, laesst sich hier nicht pruefen.
## Aufruf: godot --headless --path . --script res://tests/test_meer.gd

const Meer := preload("res://addons/terrain_editor/terrain_meer.gd")
const Wellen := preload("res://addons/terrain_editor/terrain_wellen.gd")
const M := TerrainDaten.Wasserart.MEER


func _laufe() -> void:
	_pruefe_abstand()
	_pruefe_strand()
	_pruefe_wellen()
	_pruefe_karte()
	_pruefe_zwei_karten()
	_pruefe_nachbarn()
	_pruefe_betrifft()
	_pruefe_gleiche_rechnung()
	await _pruefe_schwimmer()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


## Ein Strand, der nach Sueden ins Meer faellt. Die Uferlinie liegt bei z = ufer.
func _kueste(ufer := 0.0, steil := 0.1) -> TerrainDaten:
	var d := TerrainDaten.neu(64)
	d.stelle_wasser_bereit()
	var n := d.punkte()
	for i in d.hoehen.size():
		var z := (i / n) * 0.5 - 32.0
		d.hoehen[i] = clampf((ufer - z) * steil, -3.0, 2.0)
		if d.hoehen[i] < 0.0:
			d.wasser[i] = 0.0
			d.wasser_soll[i] = 3.0
			d.wasser_art[i] = M
	return d


func _pruefe_abstand() -> void:
	print("Abstand zum Ufer")
	var m := Meer.suche(_kueste(), 0.35)
	for z: float in [3.0, 8.0, 15.0]:
		var werte: Vector4 = m.werte_bei(Vector2(5, z))
		_pruefe(absf(werte.x - z) < 0.8 and werte.w > 0.9 and werte.y == 1.0, "%.0f m draussen: %.2f m, hinaus nach (%.1f, %.1f)" % [z, werte.x, werte.z, werte.w])
	_pruefe(is_equal_approx((m.werte_bei(Vector2(0, 31)) as Vector4).x, Meer.WEIT), "Weit draussen zaehlt das Ufer nicht mehr")
	_pruefe(Meer.suche(TerrainDaten.neu(64), 0.35) == null and Meer.suche(_kueste(), 0.0) == null, "Ohne Meer oder ohne Wellen gibt es nichts zu rechnen")
	var d := _kueste()
	var n := d.punkte()
	for i in d.wasser.size():
		if d.wasser[i] > TerrainDaten.KEIN_WASSER and i % n < 40:
			d.wasser_art[i] = TerrainDaten.Wasserart.FLUSS
	m = Meer.suche(d, 0.35)
	_pruefe((m.werte_bei(Vector2(-11, 10)) as Vector4).y < 0.1 and (m.werte_bei(Vector2(8, 10)) as Vector4).y > 0.95, "Zu einer Flussmuendung hin laufen die Wellen aus")


func _pruefe_strand() -> void:
	print("Strand")
	var d := _kueste()
	var n := d.punkte()
	var m := Meer.suche(d, 0.35)
	var weit := 0
	while m.land_weg[(64 - weit) * n + 60] >= 0.0:
		weit += 1
	_pruefe(weit * 0.5 > 1.5 and weit * 0.5 < Meer.AUFLAUF, "Das Wasser kann %.1f m weit auflaufen" % (weit * 0.5))
	var steil := Meer.suche(_kueste(0.0, 3.0), 0.35)
	var zahl := 0
	for wert in steil.land_weg:
		zahl += int(wert > 0.6)
	_pruefe(zahl == 0, "An einer Steilkueste nicht")
	# Hinter einer Duene liegt ein Loch, tiefer als das Meer.
	for x in range(50, 70):
		d.hoehen[63 * n + x] = 1.5
		d.hoehen[62 * n + x] = 1.5
		for z in range(56, 62):
			d.hoehen[z * n + x] = -0.4
	m = Meer.suche(d, 0.35)
	_pruefe(m.land_weg[60 * n + 60] < 0.0, "Ein Loch hinter einer Duene bleibt trocken")
	var bytes: PackedByteArray = m.feuchte(d)
	_pruefe(bytes[100 * n + 60] == 0 and bytes[10 * n + 60] == 255 and bytes[63 * n + 30] > 0 and bytes[63 * n + 30] < 60, "Der Boden weiss, wo er nass wird")


func _pruefe_wellen() -> void:
	print("Wellen")
	var hoch := 0.4
	var tief := INF
	var spitze := -INF
	var sprung := 0.0
	var am_ufer := [INF, -INF]
	for t in 400:
		var takt := t * 0.02
		for d: float in [-3.0, 0.0, 2.0, 5.0, 12.0, 24.0]:
			var y := Meer.welle(Vector2(3, 7), d, takt, hoch, 9.0)
			tief = minf(tief, y)
			spitze = maxf(spitze, y)
			sprung = maxf(sprung, absf(Meer.welle(Vector2(3, 7), d, takt + 0.005, hoch, 9.0) - y))
			sprung = maxf(sprung, absf(Meer.welle(Vector2(3.02, 7), d + 0.02, takt, hoch, 9.0) - y))
		am_ufer = [minf(am_ufer[0], Meer.welle(Vector2(3, 7), 0.0, takt, hoch, 9.0)), maxf(am_ufer[1], Meer.welle(Vector2(3, 7), 0.0, takt, hoch, 9.0))]
	_pruefe(spitze < hoch * 1.3 and tief > -hoch, "Zwischen %.2f und %.2f m bei 0,4 m Wellenhoehe" % [tief, spitze])
	_pruefe(am_ufer[1] > hoch * 0.7 and am_ufer[0] < 0.0, "An der Uferlinie von %.2f bis %.2f m" % am_ufer)
	_pruefe(sprung < 0.05, "Nirgends springt das Wasser (hoechstens %.3f m)" % sprung)
	# Der Kamm kommt aufs Ufer zu.
	var kamm := func(takt: float) -> float:
		var bester := 5.0
		for k in 40:
			var d := 5.0 + k * 0.15
			if Meer.welle(Vector2.ZERO, d, takt, hoch, 9.0) > Meer.welle(Vector2.ZERO, bester, takt, hoch, 9.0):
				bester = d
		return bester
	var beginn := 0.0
	while kamm.call(beginn) < 9.0 or kamm.call(beginn) > 10.5:
		beginn += 0.05
	_pruefe(kamm.call(beginn + 0.3) < kamm.call(beginn) - 1.5, "Die Kaemme laufen auf den Strand zu")


func _pruefe_karte() -> void:
	print("Karte")
	var t := TerrainWelt.new()
	t.daten = _kueste()
	root.add_child(t)
	Wellen.zeit = 10.0
	var nass := Vector3(4, 0, 8)
	_pruefe(t.wasserhoehe_bei(nass, false) == 0.0 and absf(t.meereswelle_bei(nass)) > 0.0 and is_equal_approx(t.wasserhoehe_bei(nass), t.meereswelle_bei(nass)), "Der Spiegel geht mit den Wellen, auf Wunsch auch ohne")
	_pruefe(is_equal_approx(t.wassertiefe_bei(nass), 0.8), "Die Wassertiefe zaehlt ohne Wellen")
	_pruefe(t.meereswelle_bei(Vector3(4, 0, -8)) == 0.0, "An Land gibt es keine")
	var flaeche := _flaeche(t)
	var hoehen := _hoechster_punkt(t)
	_pruefe(hoehen > 0.2 and hoehen < 1.0, "Die Wasserflaeche reicht unter den Strand, bis %.2f m ueber dem Spiegel" % hoehen)
	t.meer_wellenhoehe = 0.0
	_pruefe(_flaeche(t) < flaeche and _hoechster_punkt(t) < 0.11 and t.meereswelle_bei(nass) == 0.0, "Auf 0 gestellt liegt alles still wie frueher")
	t.meer_wellenhoehe = 1.0
	_pruefe(_hoechster_punkt(t) >= hoehen, "Hoehere Wellen laufen weiter auf")
	# Ein See daneben bleibt ruhig.
	var p := Pinsel.new()
	p.werkzeug = Pinsel.Werkzeug.SEE
	p.radius = 5.0
	p.tiefe = 1.5
	p.beginne(t.daten, Vector2(0, -20))
	p.tupfe(Vector2(0, -20), 0.03)
	p.beende()
	t.aktualisiere(p.bereich, p.ebenen)
	_pruefe(t.ist_wasser(Vector3(0, 0, -20)) and t.meereswelle_bei(Vector3(0, 0, -20)) == 0.0, "Seen bleiben ruhig")
	t.free()


func _netze(t: TerrainWelt) -> Array:
	return t._wasser.filter(func(m: MeshInstance3D) -> bool: return m.mesh != null).map(func(m: MeshInstance3D) -> Array: return m.mesh.surface_get_arrays(0))


func _flaeche(t: TerrainWelt) -> int:
	return _netze(t).reduce(func(s: int, a: Array) -> int: return s + a[Mesh.ARRAY_INDEX].size(), 0)


## Hoechster Boden, ueber dem noch Wasserflaeche liegt.
func _hoechster_punkt(t: TerrainWelt) -> float:
	var aus := -INF
	for a: Array in _netze(t):
		for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
			aus = maxf(aus, t.daten.hoehe_bei(Vector2(p.x, p.z)))
	return aus


func _pruefe_zwei_karten() -> void:
	print("Zwei Karten")
	var szene := Node3D.new()
	root.add_child(szene)
	var karten: Array[TerrainWelt] = []
	for k in 2: # Das Ufer liegt ganz auf der ersten, 4 m vor der Grenze.
		var t := TerrainWelt.new()
		t.daten = _kueste(28.0 - k * 64.0)
		t.position.z = k * 64.0
		szene.add_child(t)
		karten.append(t)
	karten[1]._pruefe_meer_an_grenzen() # Geschieht sonst von selbst am Ende des Bildes.
	var weit := 0.0
	for x in range(-30, 31, 3):
		var a: Vector4 = karten[0]._meer.werte_bei(Vector2(x, 32))
		var b: Vector4 = karten[1]._meer.werte_bei(Vector2(x, -32))
		weit = maxf(weit, absf(a.x - b.x) + absf(a.y - b.y))
	_pruefe(karten[0]._meer_nebenan == [karten[1]] and karten[1]._meer_nebenan == [karten[0]], "Beide kennen sich")
	_pruefe(weit < 0.35, "An der Grenze stimmen die Wellen ueberein (%.2f)" % weit)
	szene.free()


## Nachbarn am Stueck gelesen ergeben dasselbe wie Punkt fuer Punkt gefragt, auch bei verschieden grossen Karten.
func _pruefe_nachbarn() -> void:
	print("Nachbarn am Stueck")
	var szene := Node3D.new()
	root.add_child(szene)
	var t := TerrainWelt.new()
	t.daten = _kueste(28.0)
	szene.add_child(t)
	for ort: Vector2 in [Vector2(0, 64), Vector2(64, 0), Vector2(-96, 32)]:
		var nb := TerrainWelt.new()
		nb.daten = TerrainDaten.neu(128) if ort.x < 0.0 else _kueste(28.0 - ort.y)
		if ort.x > 0.0:
			nb.daten.wasser_art.fill(TerrainDaten.Wasserart.SEE)
		nb.position = Vector3(ort.x, 0, ort.y)
		szene.add_child(nb)
	t._pruefe_meer()
	var schnell: RefCounted = t._meer
	var einzeln := Meer.suche(t.daten, t.meer_wellenhoehe, t._boden_nebenan.bind(t._meer_nebenan))
	_pruefe(t._meer_nebenan.size() == 3 and schnell._hat_muendung, "Drei Karten daneben, eine mit einem See")
	_pruefe(schnell._abstand == einzeln._abstand and schnell._kraft == einzeln._kraft and schnell.land_weg == einzeln.land_weg, "Beide Wege messen dasselbe")
	# Nebenher gemessen, waehrend schon weitergemalt wird.
	t.meer_spaeter = true
	for hinten: bool in [false, true]:
		t.meer_im_hintergrund = hinten
		t._meer = null
		t._meer_ganz = true
		t.hole_meer_nach()
		_pruefe(not t._meer_lauf.is_empty() and (t._meer_lauf.nr >= 0) == hinten, "Gemessen wird %s" % ["im Hintergrund" if hinten else "Schritt fuer Schritt"])
		var h := t.daten.hoehen.duplicate()
		t.daten.hoehen.fill(5.0)
		while t._meer_lauf:
			OS.delay_msec(1)
			t.hole_meer_nach()
		t.daten.hoehen = h
		_pruefe(t._meer._abstand == einzeln._abstand and t._meer._kraft == einzeln._kraft and t._meer.land_weg == einzeln.land_weg, "Mit demselben Ergebnis")
	t._meer_ganz = true
	t.hole_meer_nach()
	szene.free()
	_pruefe(true, "Eine Karte darf waehrenddessen verschwinden")


func _pruefe_betrifft() -> void:
	print("Wann neu gemessen wird")
	var d := _kueste(10.0)
	var m := Meer.suche(d, 0.35)
	var n := d.punkte()
	var land := Rect2i(20, 5, 20, 20)
	_pruefe(not m.betrifft(d, land), "Ein Huegel im Land geht das Meer nichts an")
	for z in range(8, 20):
		for x in range(22, 38):
			d.wasser[z * n + x] = 0.0
			d.wasser_art[z * n + x] = TerrainDaten.Wasserart.SEE
	_pruefe(not m.betrifft(d, land), "Ein See weit weg auch nicht")
	_pruefe(m.betrifft(d, Rect2i(20, 80, 10, 10)), "Am Strand schon")
	for i in d.wasser.size():
		if d.wasser_art[i] == M and i % n < 60:
			d.wasser[i] = TerrainDaten.KEIN_WASSER
			d.wasser_art[i] = 0
	_pruefe(m.betrifft(d, Rect2i(10, 100, 10, 10)), "Verschwundenes Meer wird bemerkt")


## Schwimmer rechnen in GDScript, das Bild im Shader. Beide Fassungen muessen dieselben Zahlen enthalten.
func _pruefe_gleiche_rechnung() -> void:
	print("Shader und Schwimmer")
	var zahlen := RegEx.create_from_string("\\d+\\.\\d+")
	var sammle := func(text: String, von: String, bis: String) -> Array:
		var teil := text.get_slice(von, 1).get_slice(bis, 0)
		return zahlen.search_all(teil).map(func(m: RegExMatch) -> float: return m.get_string().to_float())
	var gd := FileAccess.get_file_as_string("res://addons/terrain_editor/terrain_meer.gd")
	var sh := FileAccess.get_file_as_string("res://addons/terrain_editor/shader/meer.gdshaderinc")
	var ohne := func(z: Array) -> Array: # TAU steht im Shader ausgeschrieben.
		return z.filter(func(w: float) -> bool: return w < 6.28 or w > 6.29)
	_pruefe(sammle.call(gd, "func _versatz", "static func _staerke") == sammle.call(sh, "float meer_versatz", "float meer_staerke"), "Versatz")
	_pruefe(ohne.call(sammle.call(gd, "var brandung :=", "return lerpf(ufer")) == ohne.call(sammle.call(sh, "float brandung =", "// Der Kamm")), "Brandung und Duenung")
	_pruefe(sh.contains("MEER_GIPFEL = %.1f" % Meer.GIPFEL) and sh.contains("MEER_AUFLAUF = %.1f" % Meer.AUFLAUF), "Auflauf")


func _pruefe_schwimmer() -> void:
	print("Schwimmer")
	var t := TerrainWelt.new()
	t.daten = _kueste(-10.0, 0.3)
	t.meer_wellenhoehe = 0.8
	root.add_child(t)
	var k := RigidBody3D.new()
	var form := CollisionShape3D.new()
	form.shape = SphereShape3D.new()
	form.shape.radius = 0.3
	k.add_child(form)
	k.add_child(TerrainSchwimmer.new())
	k.position = Vector3(0, 0.2, 2)
	root.add_child(k)
	var ab := 0.0
	var tief := INF
	var hoch := -INF
	for i in 480:
		await physics_frame
		if i > 90:
			ab = maxf(ab, absf(k.position.y - t.wasserhoehe_bei(k.position)))
			tief = minf(tief, k.position.y)
			hoch = maxf(hoch, k.position.y)
	_pruefe(hoch - tief > 0.35 and ab < 0.45, "Er steigt und faellt um %.2f m und bleibt an der Oberflaeche (hoechstens %.2f m daneben)" % [hoch - tief, ab])
	k.free()
	t.free()
