extends "res://tests/test_terrain.gd"
## Prueft den Teich: steile Waende, dunkler Grund, klares Wasser, Weitermalen, Zuschuetten und Rueckgaengig.
## Aufruf: godot --headless --path . --script res://tests/test_teich.gd

const D := preload("res://addons/terrain_editor/terrain_daten.gd")
const FELDER: Array[StringName] = [&"hoehen", &"boden_a", &"boden_b", &"wasser", &"wasser_soll", &"wasser_art", &"toenung"]


func _laufe() -> void:
	_pruefe_art()
	_pruefe_vorlagen()
	_pruefe_weitermalen()
	_pruefe_zuschuetten()
	_pruefe_wechsel()
	_pruefe_glaetten()
	await _pruefe_flaeche()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _teich(radius := 6.0, vorlage := 2) -> Pinsel:
	var p := _pinsel(W.SEE, radius)
	p.tiefe = 1.5
	p.teich = true
	p.teich_klar = Pinsel.TEICHE[vorlage][2]
	p.teich_rand = Pinsel.TEICHE[vorlage][3]
	p.teich_grund = Pinsel.TEICHE[vorlage][4]
	return p


func _tief(d: D, ort: Vector2) -> float:
	var w := d.wasser_bei(ort)
	return w - d.hoehe_bei(ort) if w > D.KEIN_WASSER else 0.0


func _ton(d: D, ort: Vector2) -> int:
	return d.toenung[d._naechster_punkt(ort) * 4 + 3] if d.toenung else 0


## Steilste Stelle auf einer Linie von der Mitte nach aussen, in Grad.
func _wand(d: D, von: float, bis: float) -> float:
	var steil := 0.0
	var x := von
	while x < bis:
		steil = maxf(steil, absf(d.hoehe_bei(Vector2(x + 0.5, 0)) - d.hoehe_bei(Vector2(x, 0))) / 0.5)
		x += 0.5
	return rad_to_deg(atan(steil))


func _pruefe_art() -> void:
	print("Art")
	var gut := true
	for klar: bool in [false, true]:
		for dm in range(2, 21):
			var art := D.teichart(klar, dm / 10.0)
			gut = gut and art < 256 and D.ist_teich(art) and D.ist_klar(art) == klar and is_equal_approx(D.teich_rand(art), dm / 10.0)
	_pruefe(gut, "Klarheit und Rand passen in ein Byte und kommen heil zurueck")
	_pruefe(not D.ist_teich(D.Wasserart.MEER) and not D.ist_klar(D.Wasserart.SEE), "Fluss, See und Meer sind keine Teiche")


func _pruefe_vorlagen() -> void:
	print("Vorlagen")
	for i in Pinsel.TEICHE.size():
		var v: Array = Pinsel.TEICHE[i]
		var d := D.neu(64)
		var leer := d.lies(d.alles(), 0xffffff)
		var strich := _male(_teich(6.0, i), d, [Vector2.ZERO])
		_pruefe(absf(_tief(d, Vector2.ZERO) - 1.5) < 0.05 and is_equal_approx(d.wasser_bei(Vector2.ZERO), -v[3]), "%s: 1,5 m tief, das Wasser steht %.1f m unter der Wiese" % [v[0], v[3]])
		_pruefe(_wand(d, 3.0, 7.0) > 55.0, "Die Wand ist %d Grad steil und wird damit zu Fels" % _wand(d, 3.0, 7.0))
		_pruefe(d.boden_bei(Vector2.ZERO) == B.WALDBODEN and d.boden_bei(Vector2(7, 0)) == B.WIESE and (_ton(d, Vector2.ZERO) > 150) == (v[4] == Pinsel.Grund.SCHLAMM) and _ton(d, Vector2(7, 0)) == 0, "Der Grund ist dunkel, die Wiese bleibt")
		_pruefe(D.ist_klar(d.wasserart_bei(Vector2.ZERO)) == v[2], "Das Wasser ist %s" % ("klar" if v[2] else "blau"))
		var danach := FELDER.map(func(f: StringName) -> Variant: return d.get(f).duplicate())
		d.schreibe(strich.vorher)
		_pruefe(d.hoehen == leer.hoehen and d.boden_a == leer.boden_a and _tief(d, Vector2.ZERO) == 0.0 and _ton(d, Vector2.ZERO) == 0, "Rueckgaengig nimmt alles zurueck")
		d.schreibe(strich.nachher)
		_pruefe(FELDER.map(func(f: StringName) -> Variant: return d.get(f)) == danach, "Wiederherstellen bringt alles wieder")
	var see := D.neu(64)
	var p := _pinsel(W.SEE, 6.0)
	p.beginne(see, Vector2.ZERO)
	p.tupfe(Vector2.ZERO)
	p.beende()
	_pruefe(see.wasserart_bei(Vector2.ZERO) == D.Wasserart.SEE and see.toenung.is_empty() and not p.ebenen & D.Ebene.FARBE, "Ein See bleibt ein See")
	var fluss := _pinsel(W.FLUSS, 2.0)
	fluss.teich = true
	fluss.beginne(see, Vector2(-20, 20))
	fluss.linie(PackedVector2Array([Vector2(-20, 20), Vector2(20, 20)]))
	fluss.beende()
	_pruefe(see.wasserart_bei(Vector2(0, 20)) == D.Wasserart.FLUSS, "Ein Fluss wird nie zum Teich")


func _pruefe_weitermalen() -> void:
	print("Weitermalen")
	var d := D.neu(64)
	_male(_teich(), d, [Vector2.ZERO])
	var p := _teich()
	p.teich_rand = 1.5
	_male(p, d, [Vector2.ZERO, Vector2(6, 0)])
	_pruefe(is_equal_approx(d.wasser_bei(Vector2(6, 0)), -0.6) and is_equal_approx(D.teich_rand(d.wasserart_bei(Vector2(6, 0))), 0.6) and absf(d.hoehe_bei(Vector2(14.5, 0))) < 0.05, "Im Teich angesetzt, gehen Wasser und Rand gleich hoch weiter")
	_pruefe(absf(_tief(d, Vector2(5, 0)) - 1.5) < 0.05 and _ton(d, Vector2(5, 0)) > 150, "Wo vorher die Wand stand, ist jetzt Grund")


func _pruefe_zuschuetten() -> void:
	print("Zuschuetten")
	for werkzeug_teich: bool in [true, false]:
		var d := D.neu(64)
		_male(_teich(), d, [Vector2.ZERO])
		var p := _teich(12.0) if werkzeug_teich else _pinsel(W.SEE, 12.0)
		p.umkehren = true
		_male(p, d, [Vector2.ZERO])
		var krumm := 0.0
		for h in d.hoehen:
			krumm = maxf(krumm, absf(h))
		_pruefe(krumm < 0.05 and d.toenung.count(0) == d.toenung.size() and d.wasser.count(D.KEIN_WASSER) == d.wasser.size() and d.boden_bei(Vector2.ZERO) == B.WIESE, "Mit %s zugeschuettet, bleibt weder Mulde noch Schlamm (%.2f m)" % ["Teich" if werkzeug_teich else "See", krumm])


func _pruefe_wechsel() -> void:
	print("Anders uebermalen")
	var d := D.neu(64)
	_male(_teich(6.0, 2), d, [Vector2.ZERO])
	_male(_teich(7.0, 1), d, [Vector2.ZERO])
	_pruefe(_ton(d, Vector2.ZERO) == 0 and d.boden_bei(Vector2.ZERO) == B.WALDBODEN and D.ist_klar(d.wasserart_bei(Vector2.ZERO)), "Aus Schlamm wird Waldboden")
	_male(_teich(7.0, 2), d, [Vector2.ZERO])
	_male(_pinsel(W.SEE, 9.0), d, [Vector2.ZERO])
	_pruefe(_ton(d, Vector2.ZERO) == 0 and d.wasserart_bei(Vector2.ZERO) == D.Wasserart.SEE, "Aus einem Teich wird ein See")


func _pruefe_glaetten() -> void:
	print("Ufer glaetten")
	var d := D.neu(64)
	_male(_teich(5.0), d, [Vector2(-4, 0), Vector2(4, 0)])
	var vorher := d.hoehen.duplicate()
	_male(_pinsel(W.UFER, 6.0), d, [Vector2(0, -4), Vector2(0, 4)])
	var haengt := 0
	var n := d.punkte()
	for z in range(1, n - 1):
		for x in range(1, n - 1):
			var i := z * n + x
			if d.wasser[i] > d.hoehen[i]:
				for k: int in [i - 1, i + 1, i - n, i + n]:
					haengt += int(d.wasser[k] == D.KEIN_WASSER and d.hoehen[k] < d.wasser[i])
	_pruefe(d.hoehen != vorher and haengt == 0 and D.ist_teich(d.wasserart_bei(Vector2.ZERO)), "Danach haengt nirgends Wasser in der Luft (%d)" % haengt)
	_pruefe(_wand(d, 6.0, 10.0) > 55.0 and absf(_tief(d, Vector2.ZERO) - 1.5) < 0.1, "Waende und Tiefe bleiben (%d Grad, %.2f m)" % [_wand(d, 6.0, 10.0), _tief(d, Vector2.ZERO)])


func _pruefe_flaeche() -> void:
	print("Wasserflaeche")
	var t := TerrainWelt.new()
	t.daten = D.neu(64)
	root.add_child(t)
	_male(_teich(5.0, 2), t.daten, [Vector2(-12, 0)])
	_male(_pinsel(W.SEE, 5.0), t.daten, [Vector2(12, 0)])
	t.aktualisiere(t.daten.alles(), D.Ebene.WASSER | D.Ebene.HOEHE)
	await process_frame
	_pruefe(_klar(t, -12) == Vector2(1, 1) and _klar(t, 12) == Vector2(0, 0), "Der Teich ist bis zum Rand klar, der See nicht")
	_pruefe(t.wasserart_bei(Vector3(-12, 0, 0)) == &"Teich" and t.wasserart_bei(Vector3(12, 0, 0)) == &"See", "Das Spiel erfaehrt, dass es ein Teich ist")
	var p := _teich(5.0, 1)
	p.teich_klar = false
	_male(p, t.daten, [Vector2(-12, 0)])
	t.aktualisiere(p.bereich, p.ebenen)
	await process_frame
	_pruefe(_klar(t, -12) == Vector2(0, 0), "Nur die Klarheit geaendert, folgt die Flaeche trotzdem")
	t.free()


## Kleinster und groesster Wert fuer klares Wasser rund um diese Stelle.
func _klar(t: TerrainWelt, x: float) -> Vector2:
	var aus := Vector2(INF, -INF)
	for m: MeshInstance3D in t._wasser:
		if m.mesh == null:
			continue
		var felder := (m.mesh as ArrayMesh).surface_get_arrays(0)
		var orte: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
		var werte: PackedFloat32Array = felder[Mesh.ARRAY_CUSTOM2]
		for i in orte.size():
			if absf(orte[i].x - x) < 8.0:
				aus = Vector2(minf(aus.x, werte[i * 4 + 3]), maxf(aus.y, werte[i * 4 + 3]))
	return aus
