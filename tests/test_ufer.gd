extends "res://tests/test_terrain.gd"
## Prueft den Pinsel "Ufer glaetten".
## Aufruf: godot --headless --path . --script res://tests/test_ufer.gd

const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")
const LEER := TerrainDaten.KEIN_WASSER
const FELDER: Array[StringName] = [&"hoehen", &"boden_a", &"boden_b", &"wasser", &"wasser_art", &"stroemung_x", &"stroemung_z", &"faelle"]


func _laufe() -> void:
	_pruefe_muendung()
	_pruefe_gerade()
	_pruefe_bach()
	_pruefe_linien()
	_pruefe_besonderes()
	_pruefe_fremde_ufer()
	_miss()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


## Ein See aus drei Kreisen, in den von oben ein Fluss muendet.
func _see(mit_fluss := true) -> TerrainDaten:
	var d := TerrainDaten.neu(64)
	for ort: Vector2 in [Vector2(0, 8), Vector2(-9, 13), Vector2(10, 14)]:
		var p := _pinsel(W.SEE, 6.0)
		p.beginne(d, Vector2(0, 8))
		p.tupfe(ort)
		p.beende()
	d.stelle_stroemung_bereit()
	if mit_fluss:
		_ziehe(_pinsel(W.FLUSS, 2.5), d, Vector2(1, -20), Vector2(0, 5))
	return d


func _kopie(d: TerrainDaten) -> TerrainDaten:
	return Linien._kopie(d)


func _anders(a: TerrainDaten, b: TerrainDaten) -> String:
	for was in FELDER:
		if a.get(was) != b.get(was):
			return was
	return ""


## Faehrt mit dem Pinsel eine Strecke ab.
func _glaette(d: TerrainDaten, orte: Array, radius := 4.0, staerke := 1.0) -> Dictionary:
	var p := _pinsel(W.UFER, radius)
	p.staerke = staerke
	p.beginne(d, orte[0])
	p.tupfe(orte[0])
	for k in range(1, orte.size()):
		for i in range(1, 9):
			p.tupfe((orte[k - 1] as Vector2).lerp(orte[k], i / 8.0))
	return p.beende()


## Wie spitz das Ufer in der Naehe eines Ortes hoechstens ist: 0 ist gerade, 0,5 eine Nadel.
func _spitz(d: TerrainDaten, mitte: Vector2, weit := 3.0) -> float:
	var aus := 0.0
	for z in range(-20, 21):
		for x in range(-20, 21):
			var p := mitte + Vector2(x, z) * weit / 20.0
			var nass := d.wasser_bei(p) > LEER
			if nass == (d.wasser_bei(p + Vector2(0.15, 0)) > LEER) and nass == (d.wasser_bei(p + Vector2(0, 0.15)) > LEER):
				continue
			var zahl := 0
			for i in 60:
				zahl += int(d.wasser_bei(p + Vector2.from_angle(i * TAU / 60.0) * 1.6) > LEER)
			aus = maxf(aus, absf(zahl / 60.0 - 0.5))
	return aus


## Punkte, an denen Wasser ohne Ufer endet, also in der Luft haengt.
func _lecks(d: TerrainDaten) -> int:
	var aus := 0
	var n := d.punkte()
	for z in range(1, n - 1):
		for x in range(1, n - 1):
			var i := z * n + x
			if d.wasser[i] > d.hoehen[i]:
				for k: int in [i - 1, i + 1, i - n, i + n]:
					aus += int(d.wasser[k] == LEER and d.hoehen[k] < d.wasser[i] - 0.01)
	return aus


const MUENDUNG := [Vector2(-7, 8), Vector2(-3, 2), Vector2(3, 2), Vector2(6, 8)]


func _pruefe_muendung() -> void:
	print("Muendung und Spitzen")
	var d := _see()
	var fels := 0
	for i in 400:
		var ort := Vector2(i % 20 - 10, i / 20) * 0.8
		fels += int(d.wasser_bei(ort) > LEER and d.boden_bei(ort) != B.SAND)
	_pruefe(fels == 0, "Der Grund des Sees bleibt an der Muendung aus Sand (%d Punkte Fels)" % fels)
	var vorher := _kopie(d)
	var spitze := Vector2(-6.0, 7.8)
	var strich := _glaette(d, MUENDUNG)
	_pruefe(_spitz(vorher, spitze) > 0.22 and _spitz(d, spitze) < _spitz(vorher, spitze) - 0.08, "Die Landspitze zwischen zwei Kreisen wird stumpf (%.2f auf %.2f)" % [_spitz(vorher, spitze), _spitz(d, spitze)])
	var ecke := Vector2(-2.6, 2.4)
	_pruefe(_spitz(d, ecke) < _spitz(vorher, ecke) - 0.03, "Die Ecke an der Muendung auch (%.2f auf %.2f)" % [_spitz(vorher, ecke), _spitz(d, ecke)])
	_pruefe(_lecks(d) == 0, "Nirgends haengt Wasser in der Luft")
	var steil := 0.0
	var n := d.punkte()
	for i in range(n, d.hoehen.size() - n):
		if d.hoehen[i] != vorher.hoehen[i] and i % n < n - 1:
			steil = maxf(steil, maxf(absf(d.hoehen[i] - d.hoehen[i + 1]), absf(d.hoehen[i] - d.hoehen[i + n])) / 0.5)
	_pruefe(steil < 1.0, "Man kommt ueberall wieder aus dem Wasser (Steigung %.2f)" % steil)
	var neu := 0
	var ohne_sand := 0
	for i in d.wasser.size():
		if d.wasser[i] > d.hoehen[i] and vorher.wasser[i] == LEER:
			neu += 1
			ohne_sand += int(d.boden_bei(Vector2(i % n, i / n) * 0.5 - Vector2.ONE * 32.0) != B.SAND)
	_pruefe(neu > 3 and ohne_sand == 0, "Wo Wasser hinzukommt, liegt Sand (%d Punkte)" % neu)
	var nachher := _kopie(d)
	d.schreibe(strich.vorher)
	_pruefe(_anders(d, vorher) == "", "Rueckgaengig %s" % _anders(d, vorher))
	d.schreibe(strich.nachher)
	_pruefe(_anders(d, nachher) == "", "Wiederholen %s" % _anders(d, nachher))
	var schwach := _kopie(vorher)
	_glaette(schwach, MUENDUNG, 4.0, 0.4)
	_pruefe(_spitz(schwach, spitze) > _spitz(d, spitze) + 0.02, "Mit weniger Staerke bleibt es kantiger (%.2f)" % _spitz(schwach, spitze))
	_glaette(d, MUENDUNG)
	_pruefe(_spitz(d, spitze) <= _spitz(nachher, spitze) + 0.01 and _lecks(d) == 0, "Noch einmal darueber macht es nicht wieder kantiger (%.2f)" % _spitz(d, spitze))


func _pruefe_gerade() -> void:
	print("Gerade Ufer")
	for bis: Vector2 in [Vector2(20, 0), Vector2(18, 7), Vector2(15, 15)]:
		var d := TerrainDaten.neu(64)
		_ziehe(_pinsel(W.FLUSS, 2.5), d, -bis, bis)
		var vorher := _kopie(d)
		for i in 3:
			_glaette(d, [-bis * 0.6, bis * 0.6])
		var weit := 0.0
		var quer := bis.normalized().orthogonal()
		for i in range(-20, 21):
			for seite: float in [-1.0, 1.0]:
				weit = maxf(weit, absf(_ufer_bei(d, bis * i / 40.0, quer * seite) - _ufer_bei(vorher, bis * i / 40.0, quer * seite)))
		_pruefe(weit < 0.15, "Nach drei Strichen noch am alten Platz (hoechstens %.2f m)" % weit)


func _ufer_bei(d: TerrainDaten, von: Vector2, richtung: Vector2) -> float:
	var weg := 0.0
	while weg < 8.0 and d.wasser_bei(von + richtung * weg) > LEER:
		weg += 0.02
	return weg


func _pruefe_bach() -> void:
	print("Schmaler Bach")
	var d := _see(false)
	_ziehe(_pinsel(W.FLUSS, 1.0), d, Vector2(0, -20), Vector2(0, 5))
	var vorher := _kopie(d)
	for i in 4:
		_glaette(d, [Vector2(0, -15), Vector2(0, 6)], 6.0)
	var schmal := INF
	for i in range(-28, 2):
		var ort := Vector2(0, i * 0.5)
		var jetzt := _ufer_bei(d, ort, Vector2.LEFT) + _ufer_bei(d, ort, Vector2.RIGHT)
		schmal = minf(schmal, jetzt / (_ufer_bei(vorher, ort, Vector2.LEFT) + _ufer_bei(vorher, ort, Vector2.RIGHT)))
	_pruefe(schmal > 0.6, "Trocknet auch nach vier Strichen mit grossem Pinsel nicht aus (noch %.0f %% breit)" % (schmal * 100.0))


func _pruefe_linien() -> void:
	print("Linie aendern danach")
	var d := _see()
	_glaette(d, MUENDUNG)
	_pruefe(d.linien.size() == 1 and Linien.lebt(d, d.linien[0]), "Der Fluss bleibt eine Linie")
	var geglaettet := _kopie(d)
	var e := Linien.aendere(d, 0, null)
	var n := d.punkte()
	var ohne := _see(false)
	var pfuetzen := 0
	for i in d.wasser.size():
		var ort := Vector2(i % n, i / n) * 0.5 - Vector2.ONE * 32.0
		pfuetzen += int(ort.y < 1.0 and d.wasser[i] > d.hoehen[i])
	_pruefe(pfuetzen == 0 and _lecks(d) == 0, "Geloescht laesst er am Ufer keine Pfuetzen zurueck (%d)" % pfuetzen)
	var ab := 0.0
	for i in d.hoehen.size():
		if (i / n) * 0.5 - 32.0 < 3.0:
			ab = maxf(ab, absf(d.hoehen[i] - ohne.hoehen[i]))
	_pruefe(ab < 0.01, "und keine Mulde (%.3f m)" % ab)
	d.schreibe(e.vorher)
	_pruefe(_anders(d, geglaettet) == "", "Rueckgaengig bringt den geglaetteten Fluss zurueck %s" % _anders(d, geglaettet))
	Linien.aendere(d, 0, Linien.geaendert(d.linien[0], PackedVector2Array([Vector2(-14, -20), Vector2(-9, 10)]), {}))
	_pruefe(_lecks(d) == 0 and d.wasser_bei(Vector2(1, -8)) == LEER and d.wasser_bei(Vector2(-11.5, -5)) > LEER, "Verschoben nimmt er alles mit")


func _pruefe_besonderes() -> void:
	print("Besonderes")
	var d := TerrainDaten.neu(64)
	_pruefe(_glaette(d, [Vector2.ZERO, Vector2(5, 0)]).is_empty() and d.wasser.is_empty(), "Ohne Wasser passiert nichts")
	d = _see()
	_pruefe(_glaette(d, [Vector2(-20, -20), Vector2(-15, -20)]).is_empty(), "Weit weg vom Ufer auch nicht")
	# Am Wasserfall bleibt alles, wie es ist.
	d = TerrainDaten.neu(64)
	var p := _pinsel(W.PLATEAU, 9.0)
	p.eckig = true
	p.stufe = 5.0
	_male(p, d, [Vector2(-15, 0)])
	_ziehe(_pinsel(W.FLUSS, 2.0), d, Vector2(-20, 0), Vector2(20, 0))
	var vorher := _kopie(d)
	_glaette(d, [Vector2(-14, 0), Vector2(6, 0)])
	var weit := 0.0
	for i in d.hoehen.size():
		if absf((i % 129) * 0.5 - 32.0 + 6.0) < 1.5:
			weit = maxf(weit, absf(d.hoehen[i] - vorher.hoehen[i]))
	_pruefe(weit < 0.01 and d.faelle == vorher.faelle and _lecks(d) == _lecks(vorher), "Ein Wasserfall bleibt unberuehrt (%.3f m)" % weit)
	# Ein See am Kartenrand laeuft dort offen weiter.
	d = TerrainDaten.neu(64)
	_male(_pinsel(W.SEE, 6.0), d, [Vector2(32, 0)])
	_male(_pinsel(W.SEE, 6.0), d, [Vector2(32, 0), Vector2(32, 9)])
	_glaette(d, [Vector2(27, -4), Vector2(27, 13)])
	var rand := 0
	for z in range(-6, 28):
		rand += int(d.wasser[(z + 64) * 129 + 128] == LEER)
	_pruefe(rand == 0, "Am Kartenrand bleibt der See offen (%d trocken)" % rand)


## Ein neuer See macht nur sein eigenes Ufer begehbar.
func _pruefe_fremde_ufer() -> void:
	print("Fremde Ufer")
	for abstand: float in [30.0, 14.0]:
		var d := TerrainDaten.neu(128)
		var steil := _pinsel(W.SEE, 6.0)
		steil.ufer_begehbar = false
		steil.tiefe = 4.0
		_male(steil, d, [Vector2(-20, 0)])
		var vorher := d.hoehen.duplicate()
		var see := _pinsel(W.SEE, 5.0)
		_male(see, d, [Vector2(-20 + abstand, 0), Vector2(-14 + abstand, 0)])
		var n := d.punkte()
		var fremd := 0
		for i in vorher.size():
			fremd += int((i % n) * 0.5 - 64.0 < -26.0 + abstand and i % n < 104 and vorher[i] != d.hoehen[i])
		_pruefe(fremd == 0, "Ein steiler See %.0f m daneben bleibt, wie er ist (%d Punkte anders)" % [abstand, fremd])
		_pruefe(see.bereich.size.x < 60, "Zurueckgenommen wird nur der eigene Bereich (%s)" % see.bereich.size)
	# Kommt ein neues Ufer naeher, muss auch der alte Grund daneben flacher werden.
	var d := TerrainDaten.neu(64)
	var gross := _pinsel(W.SEE, 12.0)
	gross.tiefe = 3.0
	_male(gross, d, [Vector2.ZERO])
	var weg := _pinsel(W.SEE, 4.0)
	weg.umkehren = true
	_male(weg, d, [Vector2(4, 0)])
	var n := d.punkte()
	var weit := 0.0
	for z in range(1, n - 1):
		for x in range(1, n - 1):
			var i := z * n + x
			if d.wasser[i] != LEER:
				for j: int in [1, n]:
					if d.wasser[i + j] != LEER:
						weit = maxf(weit, absf(d.hoehen[i] - d.hoehen[i + j]) / 0.5)
	_pruefe(weit < 0.75, "Wo Land in den See kommt, bleibt er begehbar (Steigung %.2f)" % weit)


func _miss() -> void:
	print("Tempo (256 m)")
	var d := TerrainDaten.neu(256)
	for i in 6:
		_male(_pinsel(W.SEE, 12.0), d, [Vector2(-50 + i * 20, 0)])
	for radius: float in [4.0, 20.0]:
		var p := _pinsel(W.UFER, radius)
		var a := Time.get_ticks_usec()
		p.beginne(d, Vector2(-60, 12))
		var b := Time.get_ticks_usec()
		var laengster := 0
		for i in 100:
			var c := Time.get_ticks_usec()
			p.tupfe(Vector2(-60 + i, 11))
			laengster = maxi(laengster, Time.get_ticks_usec() - c)
		var c := Time.get_ticks_usec()
		p.beende()
		print("  %.0f m breit: ansetzen %.0f ms, Tupfer %.1f ms (laengster %.0f), absetzen %.0f ms" % [radius * 2.0, (b - a) / 1000.0, (c - b) / 100000.0, laengster / 1000.0, (Time.get_ticks_usec() - c) / 1000.0])
