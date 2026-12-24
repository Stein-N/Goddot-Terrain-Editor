extends SceneTree
## Zeichnet die mitgelieferten Aufkleber.
## Aufruf: godot --headless --path . --script res://tools/aufkleber_bauen.gd

const ZIEL := "res://addons/terrain_editor/aufkleber/"
const N := 256
const Relief := preload("res://addons/terrain_editor/terrain_relief.gd")

## Hoehe in Bildpunkten, negativ drueckt ein.
const RELIEF := { "1_moos": 5.0, "2_risse": -5.0, "3_laub": 4.0, "6_fussspuren": -4.0 }

var _r := FastNoiseLite.new()
var _z := RandomNumberGenerator.new()


func _init() -> void:
	_r.frequency = 0.02
	_r.fractal_octaves = 4
	_typ("1_moos", "Moos", [_fleck(1, Color(0.20, 0.32, 0.11), Color(0.36, 0.48, 0.17), 0.92), _fleck(2, Color(0.18, 0.30, 0.10), Color(0.33, 0.45, 0.16), 0.92)], 1.2, 0.7)
	_typ("2_risse", "Risse", [_risse(3), _risse(4)], 1.4, 1.4)
	_typ("3_laub", "Laub", [_laub(5), _laub(6)], 1.3, 0.7)
	_typ("4_schmutz", "Schmutz", [_fleck(7, Color(0.24, 0.18, 0.12), Color(0.38, 0.29, 0.19), 0.7), _fleck(8, Color(0.22, 0.17, 0.12), Color(0.34, 0.26, 0.18), 0.7)], 1.5, 0.8)
	var pfuetze := _typ("5_pfuetze", "Pfütze", [_pfuetze(9), _pfuetze(10)], 1.8, 1.2)
	pfuetze.nass = true
	ResourceSaver.save(pfuetze)
	var spuren := _typ("6_fussspuren", "Fußspuren", [_spuren()], 0.75, 1.0)
	spuren.zufaellig_drehen = false
	spuren.folgt_strich = true
	spuren.groesse_schwankt = 0.0
	spuren.deckkraft = 0.7
	ResourceSaver.save(spuren)
	print("Aufkleber fertig")
	quit()


func _typ(datei: String, name_: String, bilder: Array[Image], groesse: float, abstand: float) -> TerrainAufkleberTyp:
	var t := TerrainAufkleberTyp.new()
	t.name = name_
	t.groesse = groesse
	t.abstand = abstand
	var texturen: Array[Texture2D] = []
	for i in bilder.size():
		# Als .res statt PNG: braucht keinen Import und bleibt klein.
		var p := PortableCompressedTexture2D.new()
		p.keep_compressed_buffer = true # Sonst speichert Godot nur eine leere Huelle.
		p.create_from_image(bilder[i], PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.85)
		var pfad := "%s%s_%d.res" % [ZIEL, datei.substr(2), i + 1]
		ResourceSaver.save(p, pfad, ResourceSaver.FLAG_COMPRESS)
		if FileAccess.get_size(pfad) < 1000:
			printerr("FEHLER: %s ist leer" % pfad)
		texturen.append(load(pfad))
	t.bilder = texturen
	if RELIEF.has(datei):
		var karten: Array[Texture2D] = []
		for i in bilder.size():
			var h := PackedFloat32Array()
			h.resize(N * N)
			for k in N * N:
				var c := bilder[i].get_pixel(k % N, k / N)
				h[k] = c.a * (0.6 + c.get_luminance() * 0.8) * RELIEF[datei]
			var p := PortableCompressedTexture2D.new()
			p.keep_compressed_buffer = true
			p.create_from_image(Relief.aus_hoehen(h, 1.0), PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.9)
			var pfad := "%s%s_%d_normal.res" % [ZIEL, datei.substr(2), i + 1]
			ResourceSaver.save(p, pfad, ResourceSaver.FLAG_COMPRESS)
			karten.append(load(pfad))
		t.normalbilder = karten
	ResourceSaver.save(t, ZIEL + datei + ".tres")
	return load(ZIEL + datei + ".tres")


## Unregelmaessiger Fleck mit ausgefranstem Rand.
func _fleck(saat: int, dunkel: Color, hell: Color, deckung: float) -> Image:
	var b := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	_r.seed = saat
	for y in N:
		for x in N:
			var p := Vector2(x - N * 0.5, y - N * 0.5) / (N * 0.5)
			var n := _r.get_noise_2d(x, y)
			var fein := _r.get_noise_2d(x * 5.0 + 400.0, y * 5.0)
			var a := smoothstep(0.0, 0.14, 0.72 - p.length() + n * 0.75 + fein * 0.25) * smoothstep(1.0, 0.9, p.length())
			b.set_pixel(x, y, Color(dunkel.lerp(hell, clampf(0.5 + fein * 1.5 + n * 0.5, 0.0, 1.0)), a * deckung))
	return b


func _risse(saat: int) -> Image:
	var tiefe := PackedFloat32Array()
	tiefe.resize(N * N)
	_z.seed = saat
	var linien := []
	for i in 5:
		linien.append([Vector2(N * 0.5, N * 0.5), i * TAU / 5.0 + _z.randf_range(-0.4, 0.4), 3.6, 0])
	while linien:
		var l: Array = linien.pop_back()
		var p: Vector2 = l[0]
		var w: float = l[1]
		var dick: float = l[2]
		while dick > 0.7 and p.distance_to(Vector2.ONE * N * 0.5) < N * 0.48:
			w += _z.randf_range(-0.5, 0.5)
			var q := p + Vector2.from_angle(w) * _z.randf_range(7.0, 15.0)
			_strich(tiefe, p, q, dick)
			p = q
			dick *= 0.93
			if l[3] < 2 and _z.randf() < 0.22:
				linien.append([p, w + (0.9 if _z.randf() < 0.5 else -0.9), dick * 0.75, l[3] + 1])
	var b := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for i in tiefe.size():
		b.set_pixel(i % N, i / N, Color(0.10, 0.09, 0.08, clampf(tiefe[i], 0.0, 1.0) * 0.9))
	return b


func _strich(ziel: PackedFloat32Array, a: Vector2, b: Vector2, dick: float) -> void:
	var r := Rect2(a, Vector2.ZERO).expand(b).grow(dick + 2.0)
	for y in range(maxi(int(r.position.y), 0), mini(int(r.end.y) + 1, N)):
		for x in range(maxi(int(r.position.x), 0), mini(int(r.end.x) + 1, N)):
			var p := Vector2(x, y)
			var e := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			ziel[y * N + x] = maxf(ziel[y * N + x], clampf(dick * 0.5 - e + 0.8, 0.0, 1.0))


func _laub(saat: int) -> Image:
	var b := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	_z.seed = saat
	var farben: Array[Color] = [Color(0.78, 0.36, 0.12), Color(0.85, 0.58, 0.16), Color(0.60, 0.24, 0.12), Color(0.52, 0.38, 0.18), Color(0.80, 0.70, 0.24)]
	for i in 34:
		var mitte := Vector2.ONE * N * 0.5 + Vector2.from_angle(_z.randf() * TAU) * sqrt(_z.randf()) * N * 0.38
		var w := _z.randf() * TAU
		var lang := _z.randf_range(15.0, 24.0)
		var farbe := farben[_z.randi() % farben.size()].lightened(_z.randf() * 0.1)
		for y in range(int(mitte.y - lang), int(mitte.y + lang) + 1):
			for x in range(int(mitte.x - lang), int(mitte.x + lang) + 1):
				if x < 0 or y < 0 or x >= N or y >= N:
					continue
				var p := (Vector2(x, y) - mitte).rotated(w)
				var t := p.x / lang
				var breit := lang * 0.42 * (1.0 - t * t) * (1.0 - t * 0.25)
				var a := clampf(breit - absf(p.y) + 0.5, 0.0, 1.0) if absf(t) < 1.0 else 0.0
				if a > 0.0:
					var f := farbe.darkened(0.35) if absf(p.y) < 0.9 else farbe.darkened(0.12 * (1.0 if p.y > 0.0 else 0.0))
					var alt := b.get_pixel(x, y)
					b.set_pixel(x, y, Color(alt.lerp(f, a) if alt.a > 0.0 else f, maxf(alt.a, a)))
	return b


func _pfuetze(saat: int) -> Image:
	var b := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	_r.seed = saat
	for y in N:
		for x in N:
			var p := Vector2(x - N * 0.5, (y - N * 0.5) * 1.25) / (N * 0.5)
			var rand := 0.72 - p.length() + _r.get_noise_2d(x * 0.55, y * 0.55) * 0.6
			var wasser := smoothstep(0.0, 0.03, rand)
			var feucht := smoothstep(-0.12, 0.0, rand)
			var f := Color(0.17, 0.14, 0.11).lerp(Color(0.24, 0.33, 0.42), wasser)
			b.set_pixel(x, y, Color(f, maxf(wasser * 0.82, feucht * 0.45) * smoothstep(1.0, 0.92, maxf(absf(x - 128.0), absf(y - 128.0)) / 128.0)))
	return b


func _spuren() -> Image:
	var b := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for fuss: Array in [[Vector2(88, 176), -0.06], [Vector2(168, 78), 0.06]]:
		for y in N:
			for x in N:
				var p := (Vector2(x, y) - (fuss[0] as Vector2)).rotated(fuss[1])
				var ballen := 1.0 - Vector2(p.x / 25.0, (p.y + 18.0) / 36.0).length()
				var ferse := 1.0 - Vector2(p.x / 18.0, (p.y - 38.0) / 20.0).length()
				var a := smoothstep(0.0, 0.12, maxf(ballen, ferse))
				if a > 0.0:
					var rille := 0.75 + 0.25 * signf(sin(p.y * 0.55))
					b.set_pixel(x, y, Color(0.20, 0.15, 0.10, a * rille))
	return b
