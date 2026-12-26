extends SceneTree
## Zeichnet die mitgelieferten Texturen fuer Abhaenge samt Reliefkarten, alle nahtlos kachelbar.
## Aufruf: godot --headless --path . --script res://tools/haenge_bauen.gd
## Nur ansehen: dahinter -- probe <Ordner>, dann entstehen dort PNGs in halber Groesse und sonst nichts.
##
## Fels besteht hier aus schraegen Bruchflaechen, die sich gegenseitig ueberragen. Fugen gibt es keine, sonst saehe er
## gemauert aus. "Bruchstein" ist die Ausnahme, die zeichnet tools/boeden_bauen.gd.

const ZIEL := "res://addons/terrain_editor/boeden/"
const Relief := preload("res://addons/terrain_editor/terrain_relief.gd")
## Reihenfolge wie TerrainAussehen.HANGARTEN, ohne Bruchstein. Dazu die mittlere Farbe.
const ARTEN := { "bergwand": Color(0.54, 0.50, 0.45), "schichtfels": Color(0.70, 0.53, 0.38), "schiefer": Color(0.33, 0.36, 0.41), "moosfels": Color(0.42, 0.46, 0.33), "kalkfels": Color(0.76, 0.74, 0.69), "erdhang": Color(0.50, 0.38, 0.27), "eiswand": Color(0.66, 0.81, 0.90) }


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var probe := args.size() > 1 and args[0] == "probe"
	var namen := ARTEN.keys()
	var fertig := []
	fertig.resize(namen.size())
	var los := func(i: int) -> void:
		var m := Maler.new(512 if probe else 1024)
		fertig[i] = m.male(namen[i], ARTEN[namen[i]])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(los, namen.size(), -1, true))
	var reliefs := {}
	for i in namen.size():
		var bild: Image = fertig[i][0]
		if probe:
			bild.save_png(args[1].path_join(namen[i] + ".png"))
			continue
		var tiefe: float = TerrainAussehen.HANGARTEN[TerrainAussehen.HANGARTEN.find_custom(func(a: Dictionary) -> bool: return a.datei == namen[i])].tiefe
		var kachel: float = TerrainAussehen.HANG_KACHEL
		reliefs[namen[i]] = Relief.aus_hoehen(fertig[i][1], tiefe / kachel * Relief.N).save_webp_to_buffer(true, 0.9)
		bild.generate_mipmaps()
		var p := PortableCompressedTexture2D.new()
		p.keep_compressed_buffer = true
		p.create_from_image(bild, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.8)
		var pfad: String = ZIEL + ("fels" if i == 0 else "hang_" + namen[i]) + ".res"
		ResourceSaver.save(p, pfad, ResourceSaver.FLAG_COMPRESS)
		print("%-12s %3d KB" % [namen[i], FileAccess.get_size(pfad) / 1024])
	if not probe:
		# Die Bergwand ist zugleich der Boden "Fels", ihr Relief steht bei den Boeden.
		var boeden: Relief = load(ZIEL + "relief.res")
		boeden.bilder[TerrainDaten.Boden.FELS] = reliefs.bergwand
		ResourceSaver.save(boeden, ZIEL + "relief.res", ResourceSaver.FLAG_COMPRESS)
		var waende: Relief = load(ZIEL + "hang_relief.res") if ResourceLoader.exists(ZIEL + "hang_relief.res") else Relief.new()
		waende.bilder.resize(TerrainAussehen.HANGARTEN.size())
		for i in range(1, namen.size()):
			waende.bilder[TerrainAussehen.HANGARTEN.find_custom(func(a: Dictionary) -> bool: return a.datei == namen[i])] = reliefs[namen[i]]
		ResourceSaver.save(waende, ZIEL + "hang_relief.res", ResourceSaver.FLAG_COMPRESS)
		print("Relief %d KB" % (FileAccess.get_size(ZIEL + "hang_relief.res") / 1024))
	print("Haenge fertig")
	quit()


## Zeichnet eine Textur. Eigenes Objekt je Bild, damit alle gleichzeitig rechnen koennen.
class Maler:
	var n: int
	var h := PackedFloat32Array()
	var z := RandomNumberGenerator.new()

	func _init(kante: int) -> void:
		n = kante
		h.resize(n * n)

	func male(name_: String, mittel: Color) -> Array:
		var farben: PackedVector3Array = call(name_)
		return [_bild(farben, mittel), _klein(h)]

	## Kachelbares Rauschen von 0 bis 1. "je" ist die Zahl der Wellen ueber das ganze Bild.
	func rauschen(saat: int, je: float, oktaven := 4) -> PackedFloat32Array:
		var r := FastNoiseLite.new()
		r.seed = saat
		r.frequency = je / n
		r.fractal_octaves = oktaven
		var bytes := r.get_seamless_image(n, n, false, false, 0.25).get_data()
		var aus := PackedFloat32Array()
		aus.resize(n * n)
		for i in aus.size():
			aus[i] = bytes[i] / 255.0
		return aus

	## Bruchflaechen: Jede Zelle ist eine schraege Ebene, an den Raendern springt die Hoehe. Liefert die Hoehen und den
	## Abstand zum Rand, der dort gegen null geht, wo zwei Flaechen aneinanderstossen, dazu die Helligkeit jeder Flaeche.
	func bruch(je: int, reihen: int, saat: int, neigung: float, warp: Array, weite: float, scherung := 0) -> Array:
		z.seed = saat
		var kerne := PackedVector2Array()
		var ebenen := PackedVector3Array()
		for r in reihen:
			for s in je:
				kerne.append(Vector2(s + 0.5 + z.randf_range(-0.42, 0.42), r + 0.5 + z.randf_range(-0.42, 0.42)))
				ebenen.append(Vector3(z.randf_range(-1, 1) * neigung, z.randf_range(-1, 1) * neigung, z.randf_range(-0.35, 0.35)))
		var a := PackedFloat32Array()
		var b := PackedFloat32Array()
		a.resize(n * n)
		b.resize(n * n)
		var c := PackedFloat32Array()
		c.resize(n * n)
		var wx: PackedFloat32Array = warp[0]
		var wy: PackedFloat32Array = warp[1]
		for y in n:
			for x in n:
				var i := y * n + x
				var px := (x + (wx[i] - 0.5) * weite * n) / n * je
				var py := (y + scherung * x + (wy[i] - 0.5) * weite * n) / n * reihen
				var gx := floori(px)
				var gy := floori(py)
				var erste := 1e9
				var zweite := 1e9
				var hoehe := 0.0
				var hell := 0.0
				for dy in range(-1, 2):
					var zeile := posmod(gy + dy, reihen) * je
					for dx in range(-1, 2):
						var k := zeile + posmod(gx + dx, je)
						var kern := kerne[k]
						var ab_x := px - (gx + dx) - (kern.x - floorf(kern.x))
						var ab_y := py - (gy + dy) - (kern.y - floorf(kern.y))
						var e := ebenen[k]
						# Mit etwas Vorsprung fuer hohe Zellen werden die Flaechen verschieden gross.
						var weg := ab_x * ab_x + ab_y * ab_y - e.z * 0.3
						if weg < erste:
							zweite = erste
							erste = weg
							hoehe = e.z + e.x * ab_x + e.y * ab_y
							hell = (e.x * 0.55 - e.y) / neigung # Licht von links oben.
						elif weg < zweite:
							zweite = weg
				a[i] = hoehe
				b[i] = zweite - erste
				c[i] = hell
		return [a, b, c]

	## Wie hell jede Stelle durch ihre Form wirkt: Simse oben heller, Unterseiten und Vertiefungen dunkler.
	func licht(staerke: float) -> PackedFloat32Array:
		var weich := _weich(_weich(h, maxi(n / 64, 2)), maxi(n / 64, 2))
		var aus := PackedFloat32Array()
		aus.resize(n * n)
		var f := n / 512.0
		for y in n:
			var o := posmod(y - 1, n) * n
			var u := posmod(y + 1, n) * n
			for x in n:
				var i := y * n + x
				var auf := (h[u + x] - h[o + x]) * f
				var quer := (h[y * n + posmod(x + 1, n)] - h[y * n + posmod(x - 1, n)]) * f
				aus[i] = clampf(-auf * 4.5 + quer * 2.0, -0.32, 0.30) * staerke + clampf((h[i] - weich[i]) * 1.5, -0.34, 0.2) * staerke
		return aus

	func _weich(q: PackedFloat32Array, weit: int) -> PackedFloat32Array:
		var t := PackedFloat32Array()
		var aus := PackedFloat32Array()
		t.resize(n * n)
		aus.resize(n * n)
		var teil := 1.0 / (2 * weit + 1)
		for y in n:
			var summe := 0.0
			for k in range(-weit, weit + 1):
				summe += q[y * n + posmod(k, n)]
			for x in n:
				t[y * n + x] = summe * teil
				summe += q[y * n + (x + weit + 1) % n] - q[y * n + posmod(x - weit, n)]
		for x in n:
			var summe := 0.0
			for k in range(-weit, weit + 1):
				summe += t[posmod(k, n) * n + x]
			for y in n:
				aus[y * n + x] = summe * teil
				summe += t[((y + weit + 1) % n) * n + x] - t[posmod(y - weit, n) * n + x]
		return aus

	func _bild(farben: PackedVector3Array, mittel: Color) -> Image:
		# Auf die gewuenschte mittlere Farbe ziehen, damit Faerben und Toenen stimmen.
		var soll := Vector3(mittel.r, mittel.g, mittel.b)
		for durchgang in 2:
			var summe := Vector3.ZERO
			for f in farben:
				summe += f.clampf(0.0, 1.0)
			summe /= farben.size()
			var faktor := soll / summe
			for i in farben.size():
				farben[i] *= faktor
		var bytes := PackedByteArray()
		bytes.resize(n * n * 3)
		for i in n * n:
			var f := farben[i]
			bytes[i * 3] = clampi(int(f.x * 255.0 + 0.5), 0, 255)
			bytes[i * 3 + 1] = clampi(int(f.y * 255.0 + 0.5), 0, 255)
			bytes[i * 3 + 2] = clampi(int(f.z * 255.0 + 0.5), 0, 255)
		return Image.create_from_data(n, n, false, Image.FORMAT_RGB8, bytes)

	## Hoehen von 0 bis 1 in der Groesse der Reliefkarten.
	func _klein(q: PackedFloat32Array) -> PackedFloat32Array:
		var ziel := Relief.N
		var je := n / ziel
		var aus := PackedFloat32Array()
		aus.resize(ziel * ziel)
		var tief := INF
		var hoch := -INF
		for y in ziel:
			for x in ziel:
				var w := 0.0
				for dy in je:
					for dx in je:
						w += q[(y * je + dy) * n + x * je + dx]
				w /= je * je
				aus[y * ziel + x] = w
				tief = minf(tief, w)
				hoch = maxf(hoch, w)
		for i in aus.size():
			aus[i] = (aus[i] - tief) / maxf(hoch - tief, 0.001)
		return aus

	func v(r: float, g: float, b: float) -> Vector3:
		return Vector3(r, g, b)

	#region Arten

	## Grosse schraege Bruchflaechen, darin kleinere. "saat" macht Varianten.
	func _massiv(saat: int, je: int, reihen: int, weite: float, kantig := 0.9) -> Array:
		var warp := [rauschen(saat, 5.0, 4), rauschen(saat + 1, 5.0, 4)]
		var gross := bruch(je, reihen, saat + 2, kantig, warp, weite)
		var mittel := bruch(je * 3, reihen * 2 + 1, saat + 3, kantig + 0.1, warp, weite * 0.8)
		var klein := bruch(je * 6, reihen * 6, saat + 4, 1.0, warp, weite * 0.5)
		var fein := rauschen(saat + 5, 40.0, 3)
		for i in n * n:
			h[i] = gross[0][i] * 0.55 + mittel[0][i] * 0.26 + klein[0][i] * 0.09 + (fein[i] - 0.5) * 0.05
		var flaechen := PackedFloat32Array()
		flaechen.resize(n * n)
		for i in n * n:
			flaechen[i] = gross[2][i] * 0.07 + mittel[2][i] * 0.09 + klein[2][i] * 0.05
		return [gross[1], mittel[1], fein, flaechen]

	func bergwand() -> PackedVector3Array:
		var m := _massiv(100, 4, 2, 0.13, 1.0)
		var hell := licht(0.62)
		var wolken := rauschen(110, 4.0, 5)
		var risse := rauschen(111, 7.0, 2)
		var aus := PackedVector3Array()
		aus.resize(n * n)
		for i in n * n:
			var f := v(0.49, 0.45, 0.40).lerp(v(0.62, 0.575, 0.51), wolken[i]).lerp(v(0.50, 0.51, 0.53), risse[i] * 0.6)
			# Risse nur hier und da, sonst wirkt es gemauert.
			var riss := (1.0 - smoothstep(0.0, 0.05, m[0][i])) * smoothstep(0.42, 0.62, risse[i])
			aus[i] = f * (1.0 + hell[i] + m[3][i] + (m[2][i] - 0.5) * 0.14) * (1.0 - riss * 0.35)
		return aus

	func moosfels() -> PackedVector3Array:
		var m := _massiv(200, 4, 3, 0.13, 1.0)
		var hell := licht(0.62)
		var flecken := rauschen(210, 6.0, 4)
		var fein := rauschen(211, 50.0, 3)
		var aus := PackedVector3Array()
		aus.resize(n * n)
		for i in n * n:
			var stein: Vector3 = v(0.50, 0.47, 0.42) * (1.0 + hell[i] + m[3][i] + (m[2][i] - 0.5) * 0.14)
			# Moos sitzt auf Simsen und in schattigen Winkeln.
			var moos: float = smoothstep(0.46, 0.62, flecken[i] + maxf(hell[i], 0.0) * 0.55)
			var gruen: Vector3 = v(0.24, 0.36, 0.13).lerp(v(0.42, 0.55, 0.22), fein[i]) * (1.0 + hell[i] * 0.5 + m[3][i] * 0.6)
			aus[i] = stein.lerp(gruen, moos * 0.92)
			h[i] += moos * 0.04
		return aus

	## Hohe, schmale Pfeiler mit hellen und dunklen Laufspuren.
	func kalkfels() -> PackedVector3Array:
		var m := _massiv(300, 6, 2, 0.12)
		var hell := licht(0.55)
		var spur := rauschen(310, 3.0, 4)
		var wolken := rauschen(311, 3.0, 4)
		var aus := PackedVector3Array()
		aus.resize(n * n)
		for y in n:
			for x in n:
				var i := y * n + x
				var s := spur[y * n + (x * 6) % n]
				var f := v(0.80, 0.78, 0.73).lerp(v(0.68, 0.64, 0.57), smoothstep(0.45, 0.75, s) * 0.8).lerp(v(0.52, 0.50, 0.47), smoothstep(0.62, 0.80, s * 0.6 + wolken[i] * 0.4) * 0.7)
				aus[i] = f * (1.0 + hell[i] + m[3][i] * 0.6 + (m[2][i] - 0.5) * 0.08)
		return aus

	## Glatte blaue Flaechen mit weissen Spruengen.
	func eiswand() -> PackedVector3Array:
		var warp := [rauschen(400, 4.0, 3), rauschen(401, 4.0, 3)]
		var gross := bruch(5, 3, 402, 0.9, warp, 0.14)
		var klein := bruch(11, 7, 403, 0.9, warp, 0.1)
		var fein := rauschen(404, 5.0, 4)
		for i in n * n:
			h[i] = gross[0][i] * 0.7 + klein[0][i] * 0.16 + fein[i] * 0.06
		var hell := licht(0.7)
		var aus := PackedVector3Array()
		aus.resize(n * n)
		for i in n * n:
			var f := v(0.42, 0.66, 0.82).lerp(v(0.72, 0.87, 0.95), clampf(fein[i] * 0.8 + klein[0][i] * 0.4 + 0.2, 0.0, 1.0))
			var sprung := maxf((1.0 - smoothstep(0.0, 0.035, klein[1][i])) * smoothstep(0.5, 0.65, fein[i]), (1.0 - smoothstep(0.0, 0.05, gross[1][i])) * 0.6)
			aus[i] = (f * (1.0 + hell[i])).lerp(v(0.95, 0.98, 1.0), sprung * 0.65 + clampf(hell[i], 0.0, 0.2) * 1.2)
		return aus

	## Waagerechte Baenke verschiedener Dicke, die unterschiedlich weit vorstehen.
	func schichtfels() -> PackedVector3Array:
		z.seed = 500
		var grenzen: Array[float] = [0.0]
		while grenzen[-1] < 0.93:
			grenzen.append(grenzen[-1] + z.randf_range(0.022, 0.095))
		grenzen[-1] = 1.0
		var vor := []
		var toene := []
		for i in grenzen.size() - 1:
			vor.append(z.randf_range(0.0, 1.0))
			toene.append([v(0.74, 0.56, 0.40), v(0.68, 0.49, 0.35), v(0.79, 0.65, 0.49), v(0.63, 0.45, 0.33), v(0.73, 0.59, 0.45)][z.randi() % 5])
		var warp := [rauschen(501, 3.0, 4), rauschen(502, 3.0, 4)]
		var bloecke := bruch(6, 9, 503, 0.8, warp, 0.08)
		var fein := rauschen(504, 30.0, 4)
		var farben := PackedVector3Array()
		farben.resize(n * n)
		for y in n:
			for x in n:
				var i := y * n + x
				var hoch := fposmod(float(y) / n + (warp[1][i] - 0.5) * 0.10 + (fein[i] - 0.5) * 0.008, 1.0)
				var b := grenzen.bsearch(hoch, false) - 1
				b = clampi(b, 0, vor.size() - 1)
				var im := (hoch - grenzen[b]) / (grenzen[b + 1] - grenzen[b])
				var dick := (grenzen[b + 1] - grenzen[b]) * 12.0
				var rund := smoothstep(0.0, 0.16 / dick, im) * (1.0 - smoothstep(1.0 - 0.10 / dick, 1.0, im))
				h[i] = (0.35 + vor[b] * 0.55) * rund + bloecke[0][i] * 0.22 + (fein[i] - 0.5) * 0.10
				# Duenne Lagen innerhalb jeder Bank.
				var lage := sin((hoch * 90.0 + fein[i] * 1.5) * TAU / 2.0)
				farben[i] = (toene[b] as Vector3) * (1.0 + lage * 0.035 + (fein[i] - 0.5) * 0.16)
		var hell := licht(0.62)
		for i in n * n:
			farben[i] *= 1.0 + hell[i]
		return farben

	## Duenne, schraeg gestellte Platten.
	func schiefer() -> PackedVector3Array:
		var warp := [rauschen(600, 4.0, 4), rauschen(601, 4.0, 4)]
		var platten := bruch(3, 16, 602, 0.7, warp, 0.05, 1)
		var klein := bruch(6, 44, 603, 0.7, warp, 0.04, 1)
		var fein := rauschen(604, 40.0, 3)
		var wolken := rauschen(605, 4.0, 4)
		for i in n * n:
			h[i] = platten[0][i] * 0.55 + klein[0][i] * 0.2 + (fein[i] - 0.5) * 0.04
		var hell := licht(0.85)
		var aus := PackedVector3Array()
		aus.resize(n * n)
		for i in n * n:
			var f := v(0.29, 0.33, 0.39).lerp(v(0.40, 0.42, 0.46), wolken[i]).lerp(v(0.42, 0.36, 0.32), smoothstep(0.62, 0.8, wolken[i]) * 0.6)
			aus[i] = f * (1.0 + hell[i] * 1.1 + (fein[i] - 0.5) * 0.12)
		return aus

	## Lehm mit eingebetteten Steinen und Auswaschungen.
	func erdhang() -> PackedVector3Array:
		var warp := [rauschen(700, 6.0, 4), rauschen(701, 6.0, 4)]
		var steine := bruch(11, 11, 702, 0.5, warp, 0.05)
		var schollen := bruch(5, 6, 703, 0.8, warp, 0.14)
		var rinne := rauschen(704, 3.0, 4)
		var fein := rauschen(705, 40.0, 4)
		var wo := rauschen(706, 6.0, 3)
		var stein := PackedFloat32Array()
		stein.resize(n * n)
		for y in n:
			for x in n:
				var i := y * n + x
				stein[i] = smoothstep(0.16, 0.30, steine[1][i]) * smoothstep(0.60, 0.66, wo[i])
				h[i] = schollen[0][i] * 0.34 + (rinne[y * n + (x * 4) % n] - 0.5) * 0.35 + (fein[i] - 0.5) * 0.12 + stein[i] * 0.22
		var hell := licht(0.85)
		var aus := PackedVector3Array()
		aus.resize(n * n)
		for i in n * n:
			var erde := v(0.42, 0.30, 0.20).lerp(v(0.60, 0.46, 0.32), clampf(rinne[i] * 0.6 + fein[i] * 0.5, 0.0, 1.0))
			aus[i] = erde.lerp(v(0.60, 0.55, 0.48), stein[i] * 0.9) * (1.0 + hell[i])
		return aus

	#endregion
