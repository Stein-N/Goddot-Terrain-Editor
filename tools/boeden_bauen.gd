extends SceneTree
## Zeichnet die mitgelieferten Bodentexturen samt Reliefkarten, alle nahtlos kachelbar. Der Fels und die Abhaenge
## stammen aus tools/haenge_bauen.gd, das danach noch einmal laufen muss.
## Aufruf: godot --headless --path . --script res://tools/boeden_bauen.gd

const ZIEL := "res://addons/terrain_editor/boeden/"
const N := 512

const Relief := preload("res://addons/terrain_editor/terrain_relief.gd")

var _z := RandomNumberGenerator.new()
var _h := PackedFloat32Array() ## Hoehen der gerade gezeichneten Textur, 0 bis 1.
var _relief := Relief.new()


func _init() -> void:
	_speichere("wiese", _wiese())
	_speichere("erde", _erde())
	_speichere("sand", _sand())
	_speichere_bruchstein()
	_speichere("waldboden", _waldboden())
	_speichere("pflaster", _pflaster())
	_speichere("asphalt", _asphalt())
	_speichere("kies", _kies())
	ResourceSaver.save(_relief, ZIEL + "relief.res", ResourceSaver.FLAG_COMPRESS)
	print("Relief %d KB" % (FileAccess.get_size(ZIEL + "relief.res") / 1024))
	print("Boeden fertig")
	quit()


## Die alte Felstextur ist jetzt eine von mehreren fuer Abhaenge. Ihr Relief steht bei den anderen.
func _speichere_bruchstein() -> void:
	_speichere("hang_bruchstein", _fels())
	var pfad := ZIEL + "hang_relief.res"
	var waende: Relief = load(pfad) if ResourceLoader.exists(pfad) else Relief.new()
	waende.bilder.resize(TerrainAussehen.HANGARTEN.size())
	waende.bilder[TerrainAussehen.HANGARTEN.find_custom(func(a: Dictionary) -> bool: return a.datei == "bruchstein")] = _relief.bilder[-1]
	ResourceSaver.save(waende, pfad, ResourceSaver.FLAG_COMPRESS)


func _speichere(name_: String, bild: Image) -> void:
	_speichere_relief(name_, bild)
	bild.generate_mipmaps()
	var p := PortableCompressedTexture2D.new()
	p.keep_compressed_buffer = true
	p.create_from_image(bild, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.86)
	var pfad := ZIEL + name_ + ".res"
	ResourceSaver.save(p, pfad, ResourceSaver.FLAG_COMPRESS)
	var m := bild.duplicate() as Image
	m.clear_mipmaps()
	m.resize(8, 8, Image.INTERPOLATE_BILINEAR)
	var summe := Color(0, 0, 0)
	for i in 64:
		summe += m.get_pixel(i % 8, i / 8) / 64.0
	print("%-10s %3d KB  Mittel (%.2f, %.2f, %.2f)" % [name_, FileAccess.get_size(pfad) / 1024, summe.r, summe.g, summe.b])


func _speichere_relief(name_: String, bild: Image) -> void:
	if _h.is_empty(): # Ohne eigene Hoehen zaehlt die Helligkeit.
		_h.resize(N * N)
		for i in N * N:
			_h[i] = bild.get_pixel(i % N, i / N).get_luminance()
		_h = _weich(_weich(_h))
	var tief := 1e9
	var hoch := -1e9
	for w in _h:
		tief = minf(tief, w)
		hoch = maxf(hoch, w)
	for i in N * N:
		_h[i] = (_h[i] - tief) / maxf(hoch - tief, 0.001)
	var nr: int = _relief.bilder.size()
	# Tiefe und Kachelgroesse in Metern ergeben die echte Steigung.
	var steil := TerrainWelt.BODEN_TIEFEN[nr] / TerrainWelt.BODEN_KACHELN[nr] * N
	if name_ == "hang_bruchstein":
		steil = 0.12 / 5.0 * N
	_relief.bilder.append(Relief.aus_hoehen(_h, steil).save_webp_to_buffer(true, 0.93))
	_h = PackedFloat32Array()


func _weich(h: PackedFloat32Array) -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	aus.resize(h.size())
	for y in N:
		var o := posmod(y - 1, N) * N
		var u := posmod(y + 1, N) * N
		var m := y * N
		for x in N:
			var l := posmod(x - 1, N)
			var k := posmod(x + 1, N)
			aus[m + x] = (h[m + x] * 4.0 + (h[m + l] + h[m + k] + h[o + x] + h[u + x]) * 2.0 + h[o + l] + h[o + k] + h[u + l] + h[u + k]) / 16.0
	return aus


#region Bausteine

## Kachelbares Rauschen zwischen 0 und 1 als Werteliste.
func _rauschen(saat: int, frequenz: float, oktaven := 4) -> PackedFloat32Array:
	var r := FastNoiseLite.new()
	r.seed = saat
	r.frequency = frequenz
	r.fractal_octaves = oktaven
	var bytes := r.get_seamless_image(N, N, false, false, 0.25).get_data()
	var aus := PackedFloat32Array()
	aus.resize(N * N)
	for i in aus.size():
		aus[i] = bytes[i] / 255.0
	return aus


func _bild(farbe: Callable) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(N * N * 3)
	for i in N * N:
		var c: Color = farbe.call(i)
		bytes[i * 3] = clampi(int(c.r * 255.0 + 0.5), 0, 255)
		bytes[i * 3 + 1] = clampi(int(c.g * 255.0 + 0.5), 0, 255)
		bytes[i * 3 + 2] = clampi(int(c.b * 255.0 + 0.5), 0, 255)
	return Image.create_from_data(N, N, false, Image.FORMAT_RGB8, bytes)


func _korn(staerke: float) -> float:
	return 1.0 + _z.randf_range(-staerke, staerke)


func _mal(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f)


## Kurzer weicher Strich, der ueber den Rand hinweg auf der anderen Seite weiterlaeuft.
func _halm(bild: Image, ort: Vector2, winkel: float, lang: float, dick: float, farbe: Color, deckung: float) -> void:
	var r := Vector2.from_angle(winkel)
	for s in int(lang):
		var p := ort + r * s
		var breit := dick * (1.0 - s / lang)
		for q in range(-ceili(breit), ceili(breit) + 1):
			var e := clampf(breit - absf(q) + 0.5, 0.0, 1.0) * deckung
			if e <= 0.0:
				continue
			var x := posmod(int(p.x - r.y * q), N)
			var y := posmod(int(p.y + r.x * q), N)
			bild.set_pixel(x, y, bild.get_pixel(x, y).lerp(farbe, e))


## Unregelmaessiger kleiner Fleck, ebenfalls kachelbar.
func _klecks(bild: Image, ort: Vector2, radius: float, farbe: Color, deckung: float) -> void:
	var beulen := [_z.randf() * TAU, _z.randf() * TAU]
	for y in range(-ceili(radius * 1.4), ceili(radius * 1.4) + 1):
		for x in range(-ceili(radius * 1.4), ceili(radius * 1.4) + 1):
			var w := atan2(y, x)
			var rand := radius * (1.0 + 0.22 * sin(w * 2.0 + beulen[0]) + 0.16 * sin(w * 3.0 + beulen[1]))
			var a := clampf(rand - Vector2(x, y).length() + 0.5, 0.0, 1.0) * deckung
			if a > 0.0:
				var px := posmod(int(ort.x) + x, N)
				var py := posmod(int(ort.y) + y, N)
				bild.set_pixel(px, py, bild.get_pixel(px, py).lerp(farbe, a))


func _ort() -> Vector2:
	return Vector2(_z.randf() * N, _z.randf() * N)


## Abstand zum naechsten und zweitnaechsten Kern sowie dessen Nummer, kachelbar.
func _zellen(je: int, saat: int, unruhe: float, warp: PackedFloat32Array, warp_weite: float, hoeher := 1.0) -> Array:
	_z.seed = saat
	var zeilen := int(je * hoeher)
	var kerne := PackedVector2Array()
	for z in zeilen:
		for s in je:
			kerne.append(Vector2((s + 0.5 + (0.5 if z % 2 else 0.0) + _z.randf_range(-unruhe, unruhe)) / je, (z + 0.5 + _z.randf_range(-unruhe, unruhe)) / zeilen) * N)
	var eins := PackedFloat32Array()
	var zwei := PackedFloat32Array()
	var nummer := PackedInt32Array()
	eins.resize(N * N)
	zwei.resize(N * N)
	nummer.resize(N * N)
	for i in N * N:
		var j := (i + N * 137 + 71) % (N * N)
		var p := Vector2(i % N + (warp[i] - 0.5) * warp_weite, i / N + (warp[j] - 0.5) * warp_weite)
		var gz := floori(p.y / N * zeilen)
		var gs := floori(p.x / N * je)
		var a := 1e9
		var b := 1e9
		var nr := 0
		for dz in range(-1, 2):
			for ds in range(-2, 2):
				var k := posmod(gz + dz, zeilen) * je + posmod(gs + ds, je)
				var ab := kerne[k] - p
				ab.x -= roundf(ab.x / N) * N
				ab.y -= roundf(ab.y / N) * N
				var e := ab.length()
				if e < a:
					b = a
					a = e
					nr = k
				elif e < b:
					b = e
		eins[i] = a
		zwei[i] = b
		nummer[i] = nr
	return [eins, zwei, nummer]

#endregion

#region Boeden

func _wiese() -> Image:
	_z.seed = 1
	var wolken := _rauschen(11, 0.006, 3)
	var flecken := _rauschen(12, 0.022, 4)
	var dunkel := Color(0.405, 0.625, 0.255)
	var hell := Color(0.545, 0.770, 0.340)
	var bild := _bild(func(i: int) -> Color:
		var t := clampf(wolken[i] * 0.65 + flecken[i] * 0.45 - 0.05, 0.0, 1.0)
		return _mal(dunkel.lerp(hell, t), _korn(0.022)))
	for i in 5200:
		var heller := _z.randf() < 0.55
		_halm(bild, _ort(), -PI * 0.5 + _z.randf_range(-0.7, 0.7), _z.randf_range(7, 15), _z.randf_range(0.8, 1.5),
			Color(0.62, 0.83, 0.38) if heller else Color(0.33, 0.55, 0.21), _z.randf_range(0.16, 0.38))
	return bild


func _erde() -> Image:
	_z.seed = 2
	var wolken := _rauschen(21, 0.008, 4)
	var fein := _rauschen(22, 0.05, 3)
	var bild := _bild(func(i: int) -> Color:
		var t := clampf(wolken[i] * 0.7 + fein[i] * 0.3, 0.0, 1.0)
		return _mal(Color(0.700, 0.560, 0.390).lerp(Color(0.850, 0.735, 0.555), t), _korn(0.022)))
	for i in 420:
		var c := Color(0.60, 0.48, 0.34) if _z.randf() < 0.6 else Color(0.90, 0.80, 0.64)
		_klecks(bild, _ort(), _z.randf_range(1.0, 3.2), c, _z.randf_range(0.45, 0.85))
	for i in 46: # Kleine Kiesel mit Schatten.
		var o := _ort()
		var r := _z.randf_range(3.5, 6.5)
		_klecks(bild, o + Vector2(1.5, 2.0), r, Color(0.50, 0.39, 0.27), 0.5)
		_klecks(bild, o, r, Color(0.80, 0.72, 0.60), 0.95)
		_klecks(bild, o - Vector2(1.2, 1.5), r * 0.5, Color(0.90, 0.84, 0.74), 0.6)
	return bild


func _sand() -> Image:
	_z.seed = 3
	var wolken := _rauschen(31, 0.007, 3)
	var wellen := _rauschen(32, 0.012, 2)
	_h.resize(N * N)
	var bild := _bild(func(i: int) -> Color:
		var rippel := sin((i / N) * TAU / N * 14.0 + wellen[i] * 9.0) * 0.5 + 0.5
		var t := clampf(wolken[i] * 0.6 + rippel * 0.28 + 0.1, 0.0, 1.0)
		_h[i] = rippel * 0.7 + wolken[i] * 0.3
		return _mal(Color(0.835, 0.735, 0.555).lerp(Color(0.955, 0.885, 0.730), t), _korn(0.026)))
	for i in 260:
		_klecks(bild, _ort(), _z.randf_range(0.8, 1.8), Color(0.72, 0.62, 0.47) if _z.randf() < 0.5 else Color(1.0, 0.96, 0.86), 0.6)
	return bild


## Klobige Felsbrocken mit weichen Fugen, passend zu den Mauersteinen.
func _fels() -> Image:
	var warp := _rauschen(41, 0.012, 3)
	var z := _zellen(4, 42, 0.26, warp, 24.0, 1.5)
	var wolken := _rauschen(43, 0.018, 5)
	var fein := _rauschen(44, 0.06, 3)
	_z.seed = 45
	var toene := []
	for i in 64:
		toene.append(Color(0.600, 0.560, 0.500).lerp([Color(0.52, 0.50, 0.48), Color(0.67, 0.61, 0.52), Color(0.56, 0.49, 0.42)][_z.randi() % 3], _z.randf() * 0.8))
	_h.resize(N * N)
	return _bild(func(i: int) -> Color:
		var fuge: float = z[1][i] - z[0][i]
		var c: Color = toene[z[2][i] % 64]
		_h[i] = smoothstep(1.0, 30.0, fuge) * (0.80 + (z[2][i] * 7 % 5) * 0.05) + wolken[i] * 0.16
		c = _mal(c, (0.80 + wolken[i] * 0.42) * (0.95 + fein[i] * 0.10) * _korn(0.02))
		c = _mal(c, lerpf(0.80, 1.0, smoothstep(6.0, 34.0, fuge)))
		return Color(0.335, 0.300, 0.265).lerp(c, smoothstep(3.5, 10.0, fuge + (fein[i] - 0.5) * 6.0)))


func _waldboden() -> Image:
	_z.seed = 5
	var wolken := _rauschen(51, 0.009, 4)
	var fein := _rauschen(52, 0.04, 3)
	var bild := _bild(func(i: int) -> Color:
		var t := clampf(wolken[i] * 1.3 - 0.15, 0.0, 1.0)
		return _mal(Color(0.385, 0.320, 0.205).lerp(Color(0.330, 0.470, 0.215), t), (0.88 + fein[i] * 0.24) * _korn(0.03)))
	for i in 1500:
		_halm(bild, _ort(), _z.randf() * TAU, _z.randf_range(5, 11), _z.randf_range(0.7, 1.2), Color(0.52, 0.41, 0.25) if _z.randf() < 0.6 else Color(0.24, 0.22, 0.13), _z.randf_range(0.25, 0.55))
	for i in 95: # Liegende Blaetter.
		var c: Color = [Color(0.70, 0.45, 0.20), Color(0.60, 0.33, 0.17), Color(0.62, 0.55, 0.26), Color(0.45, 0.56, 0.26)][_z.randi() % 4]
		var o := _ort()
		var w := _z.randf() * TAU
		_halm(bild, o, w, _z.randf_range(9, 14), 3.6, c, 0.9)
		_halm(bild, o, w + PI, _z.randf_range(5, 8), 3.6, c, 0.9)
	return bild


## Laeuferverband aus unregelmaessig runden Steinen, zwei breit und vier hoch.
func _pflaster() -> Image:
	var warp := _rauschen(61, 0.022, 3)
	var wolken := _rauschen(62, 0.014, 5)
	var fein := _rauschen(63, 0.05, 3)
	_z.seed = 64
	var toene := []
	for i in 16:
		toene.append(Color(0.760, 0.700, 0.590).lerp([Color(0.83, 0.77, 0.65), Color(0.68, 0.61, 0.50), Color(0.71, 0.68, 0.62)][_z.randi() % 3], _z.randf_range(0.2, 0.9)))
	var hoch := N / 4.0
	var breit := N / 2.0
	_h.resize(N * N)
	return _bild(func(i: int) -> Color:
		var j := (i + N * 211 + 93) % (N * N)
		var x := i % N + (warp[i] - 0.5) * 13.0
		var y := i / N + (warp[j] - 0.5) * 13.0
		var zeile := floori(y / hoch)
		x += breit * 0.5 * posmod(zeile, 2)
		var spalte := floori(x / breit)
		var p := Vector2(x - (spalte + 0.5) * breit, y - (zeile + 0.5) * hoch)
		# Abstand zur Kante eines abgerundeten Rechtecks, innen positiv.
		var q := p.abs() - Vector2(breit, hoch) * 0.5 + Vector2.ONE * 19.0
		var innen := 14.0 - (Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0))
		var stein := posmod(zeile, 4) * 2 + posmod(spalte, 2)
		var c: Color = toene[stein]
		_h[i] = smoothstep(-2.0, 10.0, innen) * (0.88 + (stein * 5 % 4) * 0.04) + (wolken[i] - 0.5) * 0.10
		c = _mal(c, (0.84 + wolken[i] * 0.32) * (0.96 + fein[i] * 0.08) * _korn(0.022))
		c = _mal(c, lerpf(0.82, 1.0, smoothstep(0.0, 11.0, innen)))
		var fuge := _mal(Color(0.500, 0.425, 0.325), (0.88 + fein[i] * 0.24) * _korn(0.03))
		return fuge.lerp(c, smoothstep(-1.2, 1.6, innen)))


func _asphalt() -> Image:
	_z.seed = 7
	var wolken := _rauschen(71, 0.007, 4)
	var bild := _bild(func(i: int) -> Color:
		return _mal(Color(0.385, 0.390, 0.410).lerp(Color(0.475, 0.475, 0.485), wolken[i]), _korn(0.05)))
	for i in 2600:
		_klecks(bild, _ort(), _z.randf_range(0.6, 1.5), Color(0.60, 0.60, 0.60) if _z.randf() < 0.5 else Color(0.29, 0.29, 0.31), _z.randf_range(0.3, 0.7))
	return bild


func _kies() -> Image:
	var warp := _rauschen(81, 0.02, 2)
	var z := _zellen(17, 82, 0.34, warp, 8.0)
	var wolken := _rauschen(83, 0.01, 3)
	_z.seed = 84
	var toene := []
	for i in 289:
		toene.append([Color(0.74, 0.68, 0.58), Color(0.66, 0.62, 0.56), Color(0.80, 0.74, 0.63), Color(0.60, 0.54, 0.46), Color(0.70, 0.62, 0.50)][_z.randi() % 5].lightened(_z.randf() * 0.08))
	_h.resize(N * N)
	return _bild(func(i: int) -> Color:
		var fuge: float = z[1][i] - z[0][i]
		var c: Color = _mal(toene[z[2][i]], 0.92 + wolken[i] * 0.16)
		_h[i] = sqrt(smoothstep(0.0, 17.0, fuge)) * (0.75 + (z[2][i] * 11 % 6) * 0.05)
		c = _mal(c, lerpf(0.72, 1.06, smoothstep(1.0, 13.0, fuge)) * _korn(0.02))
		return Color(0.42, 0.36, 0.28).lerp(c, smoothstep(0.8, 4.0, fuge)))

#endregion
