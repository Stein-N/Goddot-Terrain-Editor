extends SceneTree
## Draws the shipped ground textures including relief maps, all seamlessly tileable. Rock and the slopes
## come from tools/build_slopes.gd, which has to run once more afterwards.
## Usage: godot --headless --path . --script res://tools/build_grounds.gd

const TARGET := "res://addons/terrain_editor/grounds/"
const N := 512

const Relief := preload("res://addons/terrain_editor/terrain_relief.gd")

var _z := RandomNumberGenerator.new()
var _h := PackedFloat32Array() ## Heights of the texture currently being drawn, 0 to 1.
var _relief := Relief.new()


func _init() -> void:
	_save("meadow", _meadow())
	_save("dirt", _dirt())
	_save("sand", _sand())
	_save_rubble_stone()
	_save("forest_floor", _forest_floor())
	_save("paving", _paving())
	_save("asphalt", _asphalt())
	_save("gravel", _gravel())
	ResourceSaver.save(_relief, TARGET + "relief.res", ResourceSaver.FLAG_COMPRESS)
	print("Relief %d KB" % (FileAccess.get_size(TARGET + "relief.res") / 1024))
	print("Grounds done")
	quit()


## The old rock texture is now one of several for slopes. Its relief is stored with the others.
func _save_rubble_stone() -> void:
	_save("slope_rubble_stone", _rock())
	var path := TARGET + "slope_relief.res"
	var faces: Relief = load(path) if ResourceLoader.exists(path) else Relief.new()
	faces.images.resize(TerrainAppearance.SLOPE_KINDS.size())
	faces.images[TerrainAppearance.SLOPE_KINDS.find_custom(func(a: Dictionary) -> bool: return a.file == "rubble_stone")] = _relief.images[-1]
	ResourceSaver.save(faces, path, ResourceSaver.FLAG_COMPRESS)


func _save(name_: String, image: Image) -> void:
	_save_relief(name_, image)
	image.generate_mipmaps()
	var p := PortableCompressedTexture2D.new()
	p.keep_compressed_buffer = true
	p.create_from_image(image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.86)
	var path := TARGET + name_ + ".res"
	ResourceSaver.save(p, path, ResourceSaver.FLAG_COMPRESS)
	var m := image.duplicate() as Image
	m.clear_mipmaps()
	m.resize(8, 8, Image.INTERPOLATE_BILINEAR)
	var sum_total := Color(0, 0, 0)
	for i in 64:
		sum_total += m.get_pixel(i % 8, i / 8) / 64.0
	print("%-10s %3d KB  average (%.2f, %.2f, %.2f)" % [name_, FileAccess.get_size(path) / 1024, sum_total.r, sum_total.g, sum_total.b])


func _save_relief(name_: String, image: Image) -> void:
	if _h.is_empty(): # Without heights of its own, the brightness counts.
		_h.resize(N * N)
		for i in N * N:
			_h[i] = image.get_pixel(i % N, i / N).get_luminance()
		_h = _soft(_soft(_h))
	var deep := 1e9
	var high := -1e9
	for w in _h:
		deep = minf(deep, w)
		high = maxf(high, w)
	for i in N * N:
		_h[i] = (_h[i] - deep) / maxf(high - deep, 0.001)
	var index: int = _relief.images.size()
	# Depth and tile size in meters give the real steepness.
	var steep := TerrainWorld.GROUND_DEPTHS[index] / TerrainWorld.GROUND_TILES[index] * N
	if name_ == "slope_rubble_stone":
		steep = 0.12 / 5.0 * N
	_relief.images.append(Relief.from_heights(_h, steep).save_webp_to_buffer(true, 0.93))
	_h = PackedFloat32Array()


func _soft(h: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(h.size())
	for y in N:
		var o := posmod(y - 1, N) * N
		var u := posmod(y + 1, N) * N
		var m := y * N
		for x in N:
			var l := posmod(x - 1, N)
			var k := posmod(x + 1, N)
			out[m + x] = (h[m + x] * 4.0 + (h[m + l] + h[m + k] + h[o + x] + h[u + x]) * 2.0 + h[o + l] + h[o + k] + h[u + l] + h[u + k]) / 16.0
	return out


#region Building blocks

## Tileable noise between 0 and 1 as a list of values.
func _noise(seed_value: int, frequency: float, octaves := 4) -> PackedFloat32Array:
	var r := FastNoiseLite.new()
	r.seed = seed_value
	r.frequency = frequency
	r.fractal_octaves = octaves
	var bytes := r.get_seamless_image(N, N, false, false, 0.25).get_data()
	var out := PackedFloat32Array()
	out.resize(N * N)
	for i in out.size():
		out[i] = bytes[i] / 255.0
	return out


func _image(color: Callable) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(N * N * 3)
	for i in N * N:
		var c: Color = color.call(i)
		bytes[i * 3] = clampi(int(c.r * 255.0 + 0.5), 0, 255)
		bytes[i * 3 + 1] = clampi(int(c.g * 255.0 + 0.5), 0, 255)
		bytes[i * 3 + 2] = clampi(int(c.b * 255.0 + 0.5), 0, 255)
	return Image.create_from_data(N, N, false, Image.FORMAT_RGB8, bytes)


func _grain(strength: float) -> float:
	return 1.0 + _z.randf_range(-strength, strength)


func _times(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f)


## Short soft stroke that continues past the edge on the other side.
func _blade(image: Image, pos: Vector2, angle: float, long: float, thick: float, color: Color, coverage: float) -> void:
	var r := Vector2.from_angle(angle)
	for s in int(long):
		var p := pos + r * s
		var wide := thick * (1.0 - s / long)
		for q in range(-ceili(wide), ceili(wide) + 1):
			var e := clampf(wide - absf(q) + 0.5, 0.0, 1.0) * coverage
			if e <= 0.0:
				continue
			var x := posmod(int(p.x - r.y * q), N)
			var y := posmod(int(p.y + r.x * q), N)
			image.set_pixel(x, y, image.get_pixel(x, y).lerp(color, e))


## Irregular small spot, also tileable.
func _blob(image: Image, pos: Vector2, radius: float, color: Color, coverage: float) -> void:
	var bulges := [_z.randf() * TAU, _z.randf() * TAU]
	for y in range(-ceili(radius * 1.4), ceili(radius * 1.4) + 1):
		for x in range(-ceili(radius * 1.4), ceili(radius * 1.4) + 1):
			var w := atan2(y, x)
			var edge := radius * (1.0 + 0.22 * sin(w * 2.0 + bulges[0]) + 0.16 * sin(w * 3.0 + bulges[1]))
			var a := clampf(edge - Vector2(x, y).length() + 0.5, 0.0, 1.0) * coverage
			if a > 0.0:
				var px := posmod(int(pos.x) + x, N)
				var py := posmod(int(pos.y) + y, N)
				image.set_pixel(px, py, image.get_pixel(px, py).lerp(color, a))


func _pos() -> Vector2:
	return Vector2(_z.randf() * N, _z.randf() * N)


## Distance to the nearest and second-nearest core and the number of the nearest, tileable.
func _cells(per: int, seed_value: int, unrest: float, warp: PackedFloat32Array, warp_range: float, higher := 1.0) -> Array:
	_z.seed = seed_value
	var text_lines := int(per * higher)
	var cores := PackedVector2Array()
	for z in text_lines:
		for s in per:
			cores.append(Vector2((s + 0.5 + (0.5 if z % 2 else 0.0) + _z.randf_range(-unrest, unrest)) / per, (z + 0.5 + _z.randf_range(-unrest, unrest)) / text_lines) * N)
	var single := PackedFloat32Array()
	var two := PackedFloat32Array()
	var number_id := PackedInt32Array()
	single.resize(N * N)
	two.resize(N * N)
	number_id.resize(N * N)
	for i in N * N:
		var j := (i + N * 137 + 71) % (N * N)
		var p := Vector2(i % N + (warp[i] - 0.5) * warp_range, i / N + (warp[j] - 0.5) * warp_range)
		var gz := floori(p.y / N * text_lines)
		var gs := floori(p.x / N * per)
		var a := 1e9
		var b := 1e9
		var index := 0
		for dz in range(-1, 2):
			for ds in range(-2, 2):
				var k := posmod(gz + dz, text_lines) * per + posmod(gs + ds, per)
				var dist := cores[k] - p
				dist.x -= roundf(dist.x / N) * N
				dist.y -= roundf(dist.y / N) * N
				var e := dist.length()
				if e < a:
					b = a
					a = e
					index = k
				elif e < b:
					b = e
		single[i] = a
		two[i] = b
		number_id[i] = index
	return [single, two, number_id]

#endregion

#region Grounds

func _meadow() -> Image:
	_z.seed = 1
	var clouds := _noise(11, 0.006, 3)
	var stains := _noise(12, 0.022, 4)
	var dark := Color(0.405, 0.625, 0.255)
	var bright := Color(0.545, 0.770, 0.340)
	var image := _image(func(i: int) -> Color:
		var t := clampf(clouds[i] * 0.65 + stains[i] * 0.45 - 0.05, 0.0, 1.0)
		return _times(dark.lerp(bright, t), _grain(0.022)))
	for i in 5200:
		var brighter := _z.randf() < 0.55
		_blade(image, _pos(), -PI * 0.5 + _z.randf_range(-0.7, 0.7), _z.randf_range(7, 15), _z.randf_range(0.8, 1.5),
			Color(0.62, 0.83, 0.38) if brighter else Color(0.33, 0.55, 0.21), _z.randf_range(0.16, 0.38))
	return image


func _dirt() -> Image:
	_z.seed = 2
	var clouds := _noise(21, 0.008, 4)
	var fine := _noise(22, 0.05, 3)
	var image := _image(func(i: int) -> Color:
		var t := clampf(clouds[i] * 0.7 + fine[i] * 0.3, 0.0, 1.0)
		return _times(Color(0.700, 0.560, 0.390).lerp(Color(0.850, 0.735, 0.555), t), _grain(0.022)))
	for i in 420:
		var c := Color(0.60, 0.48, 0.34) if _z.randf() < 0.6 else Color(0.90, 0.80, 0.64)
		_blob(image, _pos(), _z.randf_range(1.0, 3.2), c, _z.randf_range(0.45, 0.85))
	for i in 46: # Small pebbles with shadows.
		var o := _pos()
		var r := _z.randf_range(3.5, 6.5)
		_blob(image, o + Vector2(1.5, 2.0), r, Color(0.50, 0.39, 0.27), 0.5)
		_blob(image, o, r, Color(0.80, 0.72, 0.60), 0.95)
		_blob(image, o - Vector2(1.2, 1.5), r * 0.5, Color(0.90, 0.84, 0.74), 0.6)
	return image


func _sand() -> Image:
	_z.seed = 3
	var clouds := _noise(31, 0.007, 3)
	var waves := _noise(32, 0.012, 2)
	_h.resize(N * N)
	var image := _image(func(i: int) -> Color:
		var ripple := sin((i / N) * TAU / N * 14.0 + waves[i] * 9.0) * 0.5 + 0.5
		var t := clampf(clouds[i] * 0.6 + ripple * 0.28 + 0.1, 0.0, 1.0)
		_h[i] = ripple * 0.7 + clouds[i] * 0.3
		return _times(Color(0.835, 0.735, 0.555).lerp(Color(0.955, 0.885, 0.730), t), _grain(0.026)))
	for i in 260:
		_blob(image, _pos(), _z.randf_range(0.8, 1.8), Color(0.72, 0.62, 0.47) if _z.randf() < 0.5 else Color(1.0, 0.96, 0.86), 0.6)
	return image


## Chunky rocks with soft joints, matching the wall stones.
func _rock() -> Image:
	var warp := _noise(41, 0.012, 3)
	var z := _cells(4, 42, 0.26, warp, 24.0, 1.5)
	var clouds := _noise(43, 0.018, 5)
	var fine := _noise(44, 0.06, 3)
	_z.seed = 45
	var tones := []
	for i in 64:
		tones.append(Color(0.600, 0.560, 0.500).lerp([Color(0.52, 0.50, 0.48), Color(0.67, 0.61, 0.52), Color(0.56, 0.49, 0.42)][_z.randi() % 3], _z.randf() * 0.8))
	_h.resize(N * N)
	return _image(func(i: int) -> Color:
		var joint: float = z[1][i] - z[0][i]
		var c: Color = tones[z[2][i] % 64]
		_h[i] = smoothstep(1.0, 30.0, joint) * (0.80 + (z[2][i] * 7 % 5) * 0.05) + clouds[i] * 0.16
		c = _times(c, (0.80 + clouds[i] * 0.42) * (0.95 + fine[i] * 0.10) * _grain(0.02))
		c = _times(c, lerpf(0.80, 1.0, smoothstep(6.0, 34.0, joint)))
		return Color(0.335, 0.300, 0.265).lerp(c, smoothstep(3.5, 10.0, joint + (fine[i] - 0.5) * 6.0)))


func _forest_floor() -> Image:
	_z.seed = 5
	var clouds := _noise(51, 0.009, 4)
	var fine := _noise(52, 0.04, 3)
	var image := _image(func(i: int) -> Color:
		var t := clampf(clouds[i] * 1.3 - 0.15, 0.0, 1.0)
		return _times(Color(0.385, 0.320, 0.205).lerp(Color(0.330, 0.470, 0.215), t), (0.88 + fine[i] * 0.24) * _grain(0.03)))
	for i in 1500:
		_blade(image, _pos(), _z.randf() * TAU, _z.randf_range(5, 11), _z.randf_range(0.7, 1.2), Color(0.52, 0.41, 0.25) if _z.randf() < 0.6 else Color(0.24, 0.22, 0.13), _z.randf_range(0.25, 0.55))
	for i in 95: # Leaves on the ground.
		var c: Color = [Color(0.70, 0.45, 0.20), Color(0.60, 0.33, 0.17), Color(0.62, 0.55, 0.26), Color(0.45, 0.56, 0.26)][_z.randi() % 4]
		var o := _pos()
		var w := _z.randf() * TAU
		_blade(image, o, w, _z.randf_range(9, 14), 3.6, c, 0.9)
		_blade(image, o, w + PI, _z.randf_range(5, 8), 3.6, c, 0.9)
	return image


## Running bond of irregularly rounded stones, two wide and four high.
func _paving() -> Image:
	var warp := _noise(61, 0.022, 3)
	var clouds := _noise(62, 0.014, 5)
	var fine := _noise(63, 0.05, 3)
	_z.seed = 64
	var tones := []
	for i in 16:
		tones.append(Color(0.760, 0.700, 0.590).lerp([Color(0.83, 0.77, 0.65), Color(0.68, 0.61, 0.50), Color(0.71, 0.68, 0.62)][_z.randi() % 3], _z.randf_range(0.2, 0.9)))
	var high := N / 4.0
	var wide := N / 2.0
	_h.resize(N * N)
	return _image(func(i: int) -> Color:
		var j := (i + N * 211 + 93) % (N * N)
		var x := i % N + (warp[i] - 0.5) * 13.0
		var y := i / N + (warp[j] - 0.5) * 13.0
		var text_row := floori(y / high)
		x += wide * 0.5 * posmod(text_row, 2)
		var column := floori(x / wide)
		var p := Vector2(x - (column + 0.5) * wide, y - (text_row + 0.5) * high)
		# Distance to the edge of a rounded rectangle, positive inside.
		var q := p.abs() - Vector2(wide, high) * 0.5 + Vector2.ONE * 19.0
		var inner := 14.0 - (Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0))
		var stone := posmod(text_row, 4) * 2 + posmod(column, 2)
		var c: Color = tones[stone]
		_h[i] = smoothstep(-2.0, 10.0, inner) * (0.88 + (stone * 5 % 4) * 0.04) + (clouds[i] - 0.5) * 0.10
		c = _times(c, (0.84 + clouds[i] * 0.32) * (0.96 + fine[i] * 0.08) * _grain(0.022))
		c = _times(c, lerpf(0.82, 1.0, smoothstep(0.0, 11.0, inner)))
		var joint := _times(Color(0.500, 0.425, 0.325), (0.88 + fine[i] * 0.24) * _grain(0.03))
		return joint.lerp(c, smoothstep(-1.2, 1.6, inner)))


func _asphalt() -> Image:
	_z.seed = 7
	var clouds := _noise(71, 0.007, 4)
	var image := _image(func(i: int) -> Color:
		return _times(Color(0.385, 0.390, 0.410).lerp(Color(0.475, 0.475, 0.485), clouds[i]), _grain(0.05)))
	for i in 2600:
		_blob(image, _pos(), _z.randf_range(0.6, 1.5), Color(0.60, 0.60, 0.60) if _z.randf() < 0.5 else Color(0.29, 0.29, 0.31), _z.randf_range(0.3, 0.7))
	return image


func _gravel() -> Image:
	var warp := _noise(81, 0.02, 2)
	var z := _cells(17, 82, 0.34, warp, 8.0)
	var clouds := _noise(83, 0.01, 3)
	_z.seed = 84
	var tones := []
	for i in 289:
		tones.append([Color(0.74, 0.68, 0.58), Color(0.66, 0.62, 0.56), Color(0.80, 0.74, 0.63), Color(0.60, 0.54, 0.46), Color(0.70, 0.62, 0.50)][_z.randi() % 5].lightened(_z.randf() * 0.08))
	_h.resize(N * N)
	return _image(func(i: int) -> Color:
		var joint: float = z[1][i] - z[0][i]
		var c: Color = _times(tones[z[2][i]], 0.92 + clouds[i] * 0.16)
		_h[i] = sqrt(smoothstep(0.0, 17.0, joint)) * (0.75 + (z[2][i] * 11 % 6) * 0.05)
		c = _times(c, lerpf(0.72, 1.06, smoothstep(1.0, 13.0, joint)) * _grain(0.02))
		return Color(0.42, 0.36, 0.28).lerp(c, smoothstep(0.8, 4.0, joint)))

#endregion
