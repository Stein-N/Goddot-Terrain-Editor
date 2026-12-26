extends "res://tests/test_terrain.gd"
## Prueft Fluesse und Wasserfaelle an gestempelten Bergen: Stufen statt schraeger Wasserflaechen, dichte Ufer, Nachziehen.
## Aufruf: godot --headless --path . --script res://tests/test_bergfluss.gd

const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")
const Pinselform := preload("res://addons/terrain_editor/terrain_pinselform.gd")
const LEER := TerrainDaten.KEIN_WASSER


func _laufe() -> void:
	_pruefe_hangneigung()
	_pruefe_berge()
	_pruefe_loch()
	_pruefe_querhang()
	_pruefe_nachziehen()
	_pruefe_uferboden()
	_pruefe_tuch()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


## Oben eben, dann ein gerader Hang ab x = -20, unten wieder eben.
func _hang(steigung: float, hoch: float) -> TerrainDaten:
	var d := TerrainDaten.neu(64)
	for i in d.hoehen.size():
		d.hoehen[i] = clampf(hoch - ((i % 129) * 0.5 - 12.0) * steigung, 0.0, hoch)
	return d


func _berg(name_: String, hoch: float, drehung := 0.0) -> TerrainDaten:
	var d := TerrainDaten.neu(128)
	var p := _pinsel(W.HOEHER, 50.0)
	p.form = load(Pinselform.ORDNER + name_ + ".res")
	p.stempel_hoehe = hoch
	p.form_drehung = drehung
	p.beginne(d, Vector2.ZERO)
	p.tupfe(Vector2.ZERO)
	p.beende()
	return d


func _lauf(d: TerrainDaten, pfad: Array, radius := 2.5) -> void:
	var p := _pinsel(W.FLUSS, radius)
	var punkte := TerrainLinie.kurve(PackedVector2Array(pfad))
	p.beginne(d, punkte[0])
	p.linie(punkte)
	p.beende()


## Mitte jedes Falls und seine Hoehe.
func _faelle(d: TerrainDaten) -> Array:
	var aus := []
	for i in range(0, d.faelle.size(), 4):
		var a := Vector2(d.faelle[i], d.faelle[i + 1])
		var b := Vector2(d.faelle[i + 2], d.faelle[i + 3])
		var vorn := TerrainDaten.sprungrichtung(a, b)
		aus.append([(a + b) * 0.5, d.wasser_bei((a + b) * 0.5 - vorn * 1.0) - d.wasser_bei((a + b) * 0.5 + vorn * 1.0), vorn])
	return aus


## Geht den Pfad ab: { trocken, bergauf, steil }. "steil" ist das groesste Gefaelle ohne Wasserfall, auf 2 m gemessen.
func _miss(d: TerrainDaten, pfad: PackedVector2Array) -> Dictionary:
	var punkte := Pinsel.verteile(pfad, 0.5)
	var w := PackedFloat32Array()
	var trocken := 0
	var faelle := _faelle(d)
	for p in punkte:
		if d.wasser_bei(p) > LEER:
			w.append(d.wasser_bei(p))
		elif not faelle.any(func(f: Array) -> bool: return p.distance_to(f[0]) < 0.5): # Genau auf der Kante haengt nur der Fall.
			trocken += 1
	if w[0] < w[-1]:
		w.reverse()
	var bergauf := 0.0
	var steil := 0.0
	for i in range(1, w.size()):
		bergauf = maxf(bergauf, w[i] - w[i - 1])
		if i >= 4:
			var sprung := 0.0
			for k in 4:
				sprung = maxf(sprung, w[i - k - 1] - w[i - k])
			if sprung < 0.45:
				steil = maxf(steil, (w[i - 4] - w[i]) / 2.0)
	return { trocken = trocken, bergauf = bergauf, steil = steil }


## Stellen, an denen Wasser ueber trockenem Boden daneben in der Luft steht. Direkt an der Kante eines Falls ist das normal.
func _undicht(d: TerrainDaten) -> int:
	var n := d.punkte()
	var faelle := _faelle(d)
	var aus := 0
	for i in range(n, n * (n - 1)):
		if i % n in [0, n - 1] or d.wasser[i] <= d.hoehen[i]:
			continue
		for k: int in [i - 1, i + 1, i - n, i + n]:
			if d.wasser[k] == LEER and d.hoehen[k] < d.wasser[i] - 0.05:
				var ort := Vector2(k % n, k / n) * 0.5 - Vector2.ONE * d.groesse * 0.5
				if not faelle.any(func(f: Array) -> bool: return absf((ort - f[0]).dot(f[2])) < 2.0 and ort.distance_to(f[0]) < 6.0):
					aus += 1
	return aus


func _pruefe_hangneigung() -> void:
	print("Wie steil der Hang ist, entscheidet")
	var hoechste := 0.0
	for fall: Array in [[0.15, 0, 0], [0.4, 0, 0], [0.7, 2, 4], [1.0, 2, 4], [2.5, 1, 2]]:
		var d := _hang(fall[0], 14.0 if fall[0] > 0.5 else 8.0)
		_lauf(d, [Vector2(-28, 0), Vector2(28, 0)])
		var f := _faelle(d)
		var m := _miss(d, PackedVector2Array([Vector2(-27, 0), Vector2(27, 0)]))
		var niedrigster: float = f.map(func(x: Array) -> float: return x[1]).min() if f else 0.0
		_pruefe(f.size() >= fall[1] and f.size() <= fall[2] and m.trocken == 0 and m.bergauf < 0.01 and m.steil < 0.5, "Steigung %.2f: %d Faelle, der niedrigste %.1f m, schraeges Wasser hoechstens %.2f" % [fall[0], f.size(), niedrigster, m.steil])
		if f:
			_pruefe(niedrigster > hoechste, "Je steiler, desto hoeher der einzelne Fall")
			hoechste = niedrigster
			var enger := INF
			for k in range(1, f.size()):
				enger = minf(enger, f[k][0].distance_to(f[k - 1][0]))
			_pruefe(enger >= 3.0, "Dazwischen ist Platz fuer ein Becken")


func _pruefe_berge() -> void:
	print("Gestempelte Berge")
	for name_: String in ["berg_1", "berg_3", "gipfel_2", "massiv_1", "massiv_4", "huegel_2"]:
		var trocken := 0
		var bergauf := 0.0
		var steil := 0.0
		var undicht := 0
		var faelle := 0
		for k in 4:
			var d := _berg(name_, 30.0, k * 0.7)
			var pfad := [Vector2(2, 0), Vector2(16, 6 - k * 3), Vector2(30, 4), Vector2(56, -8 + k * 5)]
			_lauf(d, pfad, 1.5 + k * 0.5)
			var kurve := TerrainLinie.kurve(PackedVector2Array(pfad))
			var m := _miss(d, kurve.slice(3, kurve.size() - 3))
			trocken += m.trocken
			bergauf = maxf(bergauf, m.bergauf)
			steil = maxf(steil, m.steil)
			undicht += _undicht(d)
			faelle += d.faelle.size() / 4
		_pruefe(trocken == 0 and bergauf < 0.01 and faelle > 0, "%s: viermal durchgehend nass und nie bergauf, %d Faelle (trocken %d, bergauf %.2f)" % [name_, faelle, trocken, bergauf])
		_pruefe(steil < 0.62, "%s: keine schraegen Wasserplatten (%.2f)" % [name_, steil])
		_pruefe(undicht == 0, "%s: kein Wasser haengt neben dem Ufer in der Luft (%d)" % [name_, undicht])


func _pruefe_loch() -> void:
	print("Loecher im Boden")
	var d := _hang(0.1, 3.0)
	for i in d.hoehen.size():
		if absf((i % 129) * 0.5 - 32.0 - 2.0) < 0.8:
			d.hoehen[i] -= 2.5
	_lauf(d, [Vector2(-28, 0), Vector2(28, 0)], 2.0)
	_pruefe(d.faelle.is_empty() and absf(d.wasser_bei(Vector2(6, 0))) < 0.4, "Ein schmaler Graben zieht nicht den ganzen Rest hinunter (%.2f m)" % d.wasser_bei(Vector2(6, 0)))





func _pruefe_querhang() -> void:
	print("Fluss quer am Hang entlang")
	var d := TerrainDaten.neu(64)
	for i in d.hoehen.size():
		d.hoehen[i] = clampf(16.0 - (i / 129) * 0.5 * 0.7 + (64.0 - (i % 129) * 0.5) * 0.02, 0.0, 40.0)
	_lauf(d, [Vector2(-28, 0), Vector2(28, 0)])
	_pruefe(_undicht(d) == 0, "Auch zur Talseite hat er ein Ufer")
	var steilste := 0.0
	for x in range(-24, 25):
		for z in range(-22, 22):
			var ort := Vector2(x, z * 0.5)
			if d.wasser_bei(ort) == LEER and absf(ort.y) > 3.0:
				steilste = maxf(steilste, absf(d.hoehe_bei(ort) - d.hoehe_bei(ort + Vector2(0, 0.5))) / 0.5)
	_pruefe(steilste < 1.8, "Damm und Einschnitt laufen in den Hang aus (Steigung hoechstens %.2f, der Hang hat 0.70)" % steilste)
	# An einem langen Hang faellt er in Fliessrichtung, auch wenn der Berg zur Seite abfaellt.
	d = TerrainDaten.neu(64)
	for i in d.hoehen.size():
		d.hoehen[i] = maxf(34.0 - (i % 129) * 0.5 * 0.7 - (i / 129) * 0.5 * 0.5, 0.0)
	_lauf(d, [Vector2(-28, -8), Vector2(20, -8)])
	var f := _faelle(d)
	_pruefe(f.size() > 2 and f.all(func(x: Array) -> bool: return x[2].x > 0.95), "Faelle am Schraeghang stehen quer zum Fluss (%d)" % f.size())


func _pruefe_nachziehen() -> void:
	print("Nachziehen und anpassen")
	var d := _berg("berg_2", 30.0)
	var pfad := [Vector2(2, 0), Vector2(18, 5), Vector2(56, 2)]
	_lauf(d, pfad)
	var erste := _faelle(d)
	_lauf(d, pfad)
	var zweite := _faelle(d)
	var weit := 0.0
	for k in mini(erste.size(), zweite.size()):
		weit = maxf(weit, erste[k][0].distance_to(zweite[k][0]))
	_pruefe(erste.size() == zweite.size() and erste.size() > 1 and weit < 1.0, "Nachgezogen bleiben die Faelle, wo sie sind (%d und %d, %.2f m)" % [erste.size(), zweite.size(), weit])

	# Erst der Fluss, dann der Berg darauf: Er verschwindet darunter, "An Gelaende anpassen" holt ihn zurueck.
	d = TerrainDaten.neu(128)
	_lauf(d, [Vector2(4, 0), Vector2(56, 0)])
	var p := _pinsel(W.HOEHER, 40.0)
	p.form = load(Pinselform.ORDNER + "berg_1.res")
	p.stempel_hoehe = 20.0
	p.beginne(d, Vector2.ZERO)
	p.tupfe(Vector2.ZERO)
	p.beende()
	var strecke := PackedVector2Array([Vector2(6, 0), Vector2(54, 0)])
	var vorher := d.gesamt()
	var verschuettet: int = _miss(d, strecke).trocken
	var e := Linien.aendere(d, 0, Linien.geaendert(d.linien[0], d.linien[0].punkte, {}))
	var m := _miss(d, strecke)
	_pruefe(verschuettet > 10 and m.trocken == 0 and m.bergauf < 0.01 and d.faelle.size() >= 4, "Ein verschuetteter Fluss fliesst danach den Berg hinunter (%d Punkte trocken, dann %d, %d Faelle)" % [verschuettet, m.trocken, d.faelle.size() / 4])
	d.schreibe(e.vorher)
	_pruefe(d.wasser == vorher.wasser and d.hoehen == vorher.hoehen and d.faelle == vorher.faelle, "Rueckgaengig stellt den Berg wieder her")


func _pruefe_uferboden() -> void:
	print("Uferboden")
	var d := _hang(1.2, 16.0)
	_lauf(d, [Vector2(-28, 0), Vector2(28, 0)])
	_pruefe(d.boden_bei(Vector2(-26, 2.5)) == TerrainDaten.Boden.SAND and d.boden_bei(Vector2(-14, 2.5)) == TerrainDaten.Boden.FELS, "Sand am flachen Ufer, Fels am Steilhang")


func _pruefe_tuch() -> void:
	print("Uebergang zum Wasserfall bei schraegem Wasser")
	# Erst eine Stromschnelle, dann eine Klippe.
	var d := TerrainDaten.neu(64)
	for i in d.hoehen.size():
		var x := (i % 129) * 0.5 - 32.0
		d.hoehen[i] = 12.0 if x < -14 else 12.0 - (x + 14.0) * 0.28 if x < 2 else 0.0
	_lauf(d, [Vector2(-28, 0), Vector2(28, 0)])
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var f: Dictionary = t._fall_liste[0]
	var tiefste := INF
	var orte: PackedVector3Array = (t._faelle.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for o in orte:
		var ort := Vector2(o.x, o.z)
		if (ort - f.mitte).dot(f.vorn) < -0.8 and d.wasser_bei(ort) > LEER and absf(ort.y) < 1.5:
			tiefste = minf(tiefste, o.y - d.wasser_bei(ort))
	var gefaelle := d.wasser_bei(f.mitte - f.vorn * 2.2) - f.oben as float
	_pruefe(t._fall_liste.size() == 1 and gefaelle > 0.4 and tiefste > -0.12, "Das Tuch taucht nicht unter den Fluss (%.2f m, der Fluss faellt dort %.2f m)" % [tiefste, gefaelle])
	t.free()
