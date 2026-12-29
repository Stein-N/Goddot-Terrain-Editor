extends SceneTree
## Draws the shipped decals.
## Usage: godot --headless --path . --script res://tools/build_decals.gd

const TARGET := "res://addons/terrain_editor/decals/"
const N := 256
const Relief := preload("res://addons/terrain_editor/terrain_relief.gd")

## Height in pixels, negative presses in.
const RELIEF := { "1_moss": 5.0, "2_cracks": -5.0, "3_leaves": 4.0, "6_footprints": -4.0 }

var _r := FastNoiseLite.new()
var _z := RandomNumberGenerator.new()


func _init() -> void:
	_r.frequency = 0.02
	_r.fractal_octaves = 4
	_type("1_moss", "Moss", [_stain(1, Color(0.20, 0.32, 0.11), Color(0.36, 0.48, 0.17), 0.92), _stain(2, Color(0.18, 0.30, 0.10), Color(0.33, 0.45, 0.16), 0.92)], 1.2, 0.7)
	_type("2_cracks", "Cracks", [_cracks(3), _cracks(4)], 1.4, 1.4)
	_type("3_leaves", "Leaves", [_leaves(5), _leaves(6)], 1.3, 0.7)
	_type("4_grime", "Grime", [_stain(7, Color(0.24, 0.18, 0.12), Color(0.38, 0.29, 0.19), 0.7), _stain(8, Color(0.22, 0.17, 0.12), Color(0.34, 0.26, 0.18), 0.7)], 1.5, 0.8)
	var puddle := _type("5_puddle", "Puddle", [_puddle(9), _puddle(10)], 1.8, 1.2)
	puddle.wet = true
	ResourceSaver.save(puddle)
	var traces := _type("6_footprints", "Footprints", [_traces()], 0.75, 1.0)
	traces.random_rotation = false
	traces.follows_stroke = true
	traces.size_varies = 0.0
	traces.opacity = 0.7
	ResourceSaver.save(traces)
	print("Decals done")
	quit()


func _type(file: String, name_: String, images: Array[Image], size: float, spacing: float) -> TerrainDecalType:
	var t := TerrainDecalType.new()
	t.name = name_
	t.size = size
	t.spacing = spacing
	var textures: Array[Texture2D] = []
	for i in images.size():
		# As .res instead of PNG: needs no import and stays small.
		var p := PortableCompressedTexture2D.new()
		p.keep_compressed_buffer = true # Otherwise Godot only saves an empty shell.
		p.create_from_image(images[i], PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.85)
		var path := "%s%s_%d.res" % [TARGET, file.substr(2), i + 1]
		ResourceSaver.save(p, path, ResourceSaver.FLAG_COMPRESS)
		if FileAccess.get_size(path) < 1000:
			printerr("ERROR: %s is empty" % path)
		textures.append(load(path))
	t.images = textures
	if RELIEF.has(file):
		var maps: Array[Texture2D] = []
		for i in images.size():
			var h := PackedFloat32Array()
			h.resize(N * N)
			for k in N * N:
				var c := images[i].get_pixel(k % N, k / N)
				h[k] = c.a * (0.6 + c.get_luminance() * 0.8) * RELIEF[file]
			var p := PortableCompressedTexture2D.new()
			p.keep_compressed_buffer = true
			p.create_from_image(Relief.from_heights(h, 1.0), PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.9)
			var path := "%s%s_%d_normal.res" % [TARGET, file.substr(2), i + 1]
			ResourceSaver.save(p, path, ResourceSaver.FLAG_COMPRESS)
			maps.append(load(path))
		t.normal_images = maps
	ResourceSaver.save(t, TARGET + file + ".tres")
	return load(TARGET + file + ".tres")


## Irregular spot with a frayed edge.
func _stain(seed_value: int, dark: Color, bright: Color, coverage: float) -> Image:
	var b := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	_r.seed = seed_value
	for y in N:
		for x in N:
			var p := Vector2(x - N * 0.5, y - N * 0.5) / (N * 0.5)
			var n := _r.get_noise_2d(x, y)
			var fine := _r.get_noise_2d(x * 5.0 + 400.0, y * 5.0)
			var a := smoothstep(0.0, 0.14, 0.72 - p.length() + n * 0.75 + fine * 0.25) * smoothstep(1.0, 0.9, p.length())
			b.set_pixel(x, y, Color(dark.lerp(bright, clampf(0.5 + fine * 1.5 + n * 0.5, 0.0, 1.0)), a * coverage))
	return b


func _cracks(seed_value: int) -> Image:
	var depth := PackedFloat32Array()
	depth.resize(N * N)
	_z.seed = seed_value
	var lines := []
	for i in 5:
		lines.append([Vector2(N * 0.5, N * 0.5), i * TAU / 5.0 + _z.randf_range(-0.4, 0.4), 3.6, 0])
	while lines:
		var l: Array = lines.pop_back()
		var p: Vector2 = l[0]
		var w: float = l[1]
		var thick: float = l[2]
		while thick > 0.7 and p.distance_to(Vector2.ONE * N * 0.5) < N * 0.48:
			w += _z.randf_range(-0.5, 0.5)
			var q := p + Vector2.from_angle(w) * _z.randf_range(7.0, 15.0)
			_stroke(depth, p, q, thick)
			p = q
			thick *= 0.93
			if l[3] < 2 and _z.randf() < 0.22:
				lines.append([p, w + (0.9 if _z.randf() < 0.5 else -0.9), thick * 0.75, l[3] + 1])
	var b := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for i in depth.size():
		b.set_pixel(i % N, i / N, Color(0.10, 0.09, 0.08, clampf(depth[i], 0.0, 1.0) * 0.9))
	return b


func _stroke(target: PackedFloat32Array, a: Vector2, b: Vector2, thick: float) -> void:
	var r := Rect2(a, Vector2.ZERO).expand(b).grow(thick + 2.0)
	for y in range(maxi(int(r.position.y), 0), mini(int(r.end.y) + 1, N)):
		for x in range(maxi(int(r.position.x), 0), mini(int(r.end.x) + 1, N)):
			var p := Vector2(x, y)
			var e := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			target[y * N + x] = maxf(target[y * N + x], clampf(thick * 0.5 - e + 0.8, 0.0, 1.0))


func _leaves(seed_value: int) -> Image:
	var b := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	_z.seed = seed_value
	var colors: Array[Color] = [Color(0.78, 0.36, 0.12), Color(0.85, 0.58, 0.16), Color(0.60, 0.24, 0.12), Color(0.52, 0.38, 0.18), Color(0.80, 0.70, 0.24)]
	for i in 34:
		var center := Vector2.ONE * N * 0.5 + Vector2.from_angle(_z.randf() * TAU) * sqrt(_z.randf()) * N * 0.38
		var w := _z.randf() * TAU
		var long := _z.randf_range(15.0, 24.0)
		var color := colors[_z.randi() % colors.size()].lightened(_z.randf() * 0.1)
		for y in range(int(center.y - long), int(center.y + long) + 1):
			for x in range(int(center.x - long), int(center.x + long) + 1):
				if x < 0 or y < 0 or x >= N or y >= N:
					continue
				var p := (Vector2(x, y) - center).rotated(w)
				var t := p.x / long
				var wide := long * 0.42 * (1.0 - t * t) * (1.0 - t * 0.25)
				var a := clampf(wide - absf(p.y) + 0.5, 0.0, 1.0) if absf(t) < 1.0 else 0.0
				if a > 0.0:
					var f := color.darkened(0.35) if absf(p.y) < 0.9 else color.darkened(0.12 * (1.0 if p.y > 0.0 else 0.0))
					var old := b.get_pixel(x, y)
					b.set_pixel(x, y, Color(old.lerp(f, a) if old.a > 0.0 else f, maxf(old.a, a)))
	return b


func _puddle(seed_value: int) -> Image:
	var b := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	_r.seed = seed_value
	for y in N:
		for x in N:
			var p := Vector2(x - N * 0.5, (y - N * 0.5) * 1.25) / (N * 0.5)
			var edge := 0.72 - p.length() + _r.get_noise_2d(x * 0.55, y * 0.55) * 0.6
			var water := smoothstep(0.0, 0.03, edge)
			var damp := smoothstep(-0.12, 0.0, edge)
			var f := Color(0.17, 0.14, 0.11).lerp(Color(0.24, 0.33, 0.42), water)
			b.set_pixel(x, y, Color(f, maxf(water * 0.82, damp * 0.45) * smoothstep(1.0, 0.92, maxf(absf(x - 128.0), absf(y - 128.0)) / 128.0)))
	return b


func _traces() -> Image:
	var b := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for foot: Array in [[Vector2(88, 176), -0.06], [Vector2(168, 78), 0.06]]:
		for y in N:
			for x in N:
				var p := (Vector2(x, y) - (foot[0] as Vector2)).rotated(foot[1])
				var bale := 1.0 - Vector2(p.x / 25.0, (p.y + 18.0) / 36.0).length()
				var heel := 1.0 - Vector2(p.x / 18.0, (p.y - 38.0) / 20.0).length()
				var a := smoothstep(0.0, 0.12, maxf(bale, heel))
				if a > 0.0:
					var groove := 0.75 + 0.25 * signf(sin(p.y * 0.55))
					b.set_pixel(x, y, Color(0.20, 0.15, 0.10, a * groove))
	return b
