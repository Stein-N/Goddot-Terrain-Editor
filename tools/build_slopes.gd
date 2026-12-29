extends SceneTree
## Draws the shipped textures for slopes including relief maps, all seamlessly tileable.
## Usage: godot --headless --path . --script res://tools/build_slopes.gd
## Just to look: append -- probe <folder>, then half-size PNGs are created there and nothing else.
##
## Rock here consists of slanted fracture faces that jut out over one another. There are no joints, otherwise it would look
## like masonry. "Rubble stone" is the exception; tools/build_grounds.gd draws that one.

const TARGET := "res://addons/terrain_editor/grounds/"
const Relief := preload("res://addons/terrain_editor/terrain_relief.gd")
## Order as in TerrainAppearance.SLOPE_KINDS, without rubble stone. Plus the average color.
const KINDS := { "rock_face": Color(0.54, 0.50, 0.45), "layered_rock": Color(0.70, 0.53, 0.38), "slate": Color(0.33, 0.36, 0.41), "mossy_rock": Color(0.42, 0.46, 0.33), "limestone": Color(0.76, 0.74, 0.69), "earth_bank": Color(0.50, 0.38, 0.27), "ice_wall": Color(0.66, 0.81, 0.90) }


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var probe := args.size() > 1 and args[0] == "probe"
	var names := KINDS.keys()
	var finished := []
	finished.resize(names.size())
	var go := func(i: int) -> void:
		var m := Painter.new(512 if probe else 1024)
		finished[i] = m.paint(names[i], KINDS[names[i]])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(go, names.size(), -1, true))
	var reliefs := {}
	for i in names.size():
		var image: Image = finished[i][0]
		if probe:
			image.save_png(args[1].path_join(names[i] + ".png"))
			continue
		var depth: float = TerrainAppearance.SLOPE_KINDS[TerrainAppearance.SLOPE_KINDS.find_custom(func(a: Dictionary) -> bool: return a.file == names[i])].depth
		var tile: float = TerrainAppearance.SLOPE_TILE
		reliefs[names[i]] = Relief.from_heights(finished[i][1], depth / tile * Relief.N).save_webp_to_buffer(true, 0.9)
		image.generate_mipmaps()
		var p := PortableCompressedTexture2D.new()
		p.keep_compressed_buffer = true
		p.create_from_image(image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.8)
		var path: String = TARGET + ("rock" if i == 0 else "slope_" + names[i]) + ".res"
		ResourceSaver.save(p, path, ResourceSaver.FLAG_COMPRESS)
		print("%-12s %3d KB" % [names[i], FileAccess.get_size(path) / 1024])
	if not probe:
		# The rock face is also the "Rock" ground; its relief is stored with the grounds.
		var grounds: Relief = load(TARGET + "relief.res")
		grounds.images[TerrainData.Ground.ROCK] = reliefs.rock_face
		ResourceSaver.save(grounds, TARGET + "relief.res", ResourceSaver.FLAG_COMPRESS)
		var faces: Relief = load(TARGET + "slope_relief.res") if ResourceLoader.exists(TARGET + "slope_relief.res") else Relief.new()
		faces.images.resize(TerrainAppearance.SLOPE_KINDS.size())
		for i in range(1, names.size()):
			faces.images[TerrainAppearance.SLOPE_KINDS.find_custom(func(a: Dictionary) -> bool: return a.file == names[i])] = reliefs[names[i]]
		ResourceSaver.save(faces, TARGET + "slope_relief.res", ResourceSaver.FLAG_COMPRESS)
		print("Relief %d KB" % (FileAccess.get_size(TARGET + "slope_relief.res") / 1024))
	print("Slopes done")
	quit()


## Draws one texture. A separate object per image so that all can compute at the same time.
class Painter:
	var n: int
	var h := PackedFloat32Array()
	var z := RandomNumberGenerator.new()

	func _init(rim: int) -> void:
		n = rim
		h.resize(n * n)

	func paint(name_: String, average: Color) -> Array:
		var colors: PackedVector3Array = call(name_)
		return [_image(colors, average), _small(h)]

	## Tileable noise from 0 to 1. "per" is the number of waves across the whole image.
	func noise(seed_value: int, per: float, octaves := 4) -> PackedFloat32Array:
		var r := FastNoiseLite.new()
		r.seed = seed_value
		r.frequency = per / n
		r.fractal_octaves = octaves
		var bytes := r.get_seamless_image(n, n, false, false, 0.25).get_data()
		var out := PackedFloat32Array()
		out.resize(n * n)
		for i in out.size():
			out[i] = bytes[i] / 255.0
		return out

	## Fracture faces: each cell is a slanted plane, the height jumps at the edges. Returns the heights and the
	## distance to the edge, which approaches zero where two faces meet, plus the brightness of each face.
	func fraction(per: int, rows: int, seed_value: int, steepness: float, warp: Array, range_m: float, shear := 0) -> Array:
		z.seed = seed_value
		var cores := PackedVector2Array()
		var layers_mask := PackedVector3Array()
		for r in rows:
			for s in per:
				cores.append(Vector2(s + 0.5 + z.randf_range(-0.42, 0.42), r + 0.5 + z.randf_range(-0.42, 0.42)))
				layers_mask.append(Vector3(z.randf_range(-1, 1) * steepness, z.randf_range(-1, 1) * steepness, z.randf_range(-0.35, 0.35)))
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
				var px := (x + (wx[i] - 0.5) * range_m * n) / n * per
				var py := (y + shear * x + (wy[i] - 0.5) * range_m * n) / n * rows
				var gx := floori(px)
				var gy := floori(py)
				var first_item := 1e9
				var second_item := 1e9
				var height := 0.0
				var bright := 0.0
				for dy in range(-1, 2):
					var text_row := posmod(gy + dy, rows) * per
					for dx in range(-1, 2):
						var k := text_row + posmod(gx + dx, per)
						var core := cores[k]
						var from_x := px - (gx + dx) - (core.x - floorf(core.x))
						var from_y := py - (gy + dy) - (core.y - floorf(core.y))
						var e := layers_mask[k]
						# With a bit of a head start for high cells, the faces get different sizes.
						var way := from_x * from_x + from_y * from_y - e.z * 0.3
						if way < first_item:
							second_item = first_item
							first_item = way
							height = e.z + e.x * from_x + e.y * from_y
							bright = (e.x * 0.55 - e.y) / steepness # Light from the top left.
						elif way < second_item:
							second_item = way
				a[i] = height
				b[i] = second_item - first_item
				c[i] = bright
		return [a, b, c]

	## How bright each spot appears due to its shape: tops of ledges brighter, undersides and recesses darker.
	func light_amount(strength: float) -> PackedFloat32Array:
		var soft := _soft(_soft(h, maxi(n / 64, 2)), maxi(n / 64, 2))
		var out := PackedFloat32Array()
		out.resize(n * n)
		var f := n / 512.0
		for y in n:
			var o := posmod(y - 1, n) * n
			var u := posmod(y + 1, n) * n
			for x in n:
				var i := y * n + x
				var onto := (h[u + x] - h[o + x]) * f
				var crosswise := (h[y * n + posmod(x + 1, n)] - h[y * n + posmod(x - 1, n)]) * f
				out[i] = clampf(-onto * 4.5 + crosswise * 2.0, -0.32, 0.30) * strength + clampf((h[i] - soft[i]) * 1.5, -0.34, 0.2) * strength
		return out

	func _soft(q: PackedFloat32Array, broad: int) -> PackedFloat32Array:
		var t := PackedFloat32Array()
		var out := PackedFloat32Array()
		t.resize(n * n)
		out.resize(n * n)
		var part := 1.0 / (2 * broad + 1)
		for y in n:
			var sum_total := 0.0
			for k in range(-broad, broad + 1):
				sum_total += q[y * n + posmod(k, n)]
			for x in n:
				t[y * n + x] = sum_total * part
				sum_total += q[y * n + (x + broad + 1) % n] - q[y * n + posmod(x - broad, n)]
		for x in n:
			var sum_total := 0.0
			for k in range(-broad, broad + 1):
				sum_total += t[posmod(k, n) * n + x]
			for y in n:
				out[y * n + x] = sum_total * part
				sum_total += t[((y + broad + 1) % n) * n + x] - t[posmod(y - broad, n) * n + x]
		return out

	func _image(colors: PackedVector3Array, average: Color) -> Image:
		# Pull towards the desired average color so that coloring and tinting come out right.
		var target_value := Vector3(average.r, average.g, average.b)
		for pass_index in 2:
			var sum_total := Vector3.ZERO
			for f in colors:
				sum_total += f.clampf(0.0, 1.0)
			sum_total /= colors.size()
			var factor := target_value / sum_total
			for i in colors.size():
				colors[i] *= factor
		var bytes := PackedByteArray()
		bytes.resize(n * n * 3)
		for i in n * n:
			var f := colors[i]
			bytes[i * 3] = clampi(int(f.x * 255.0 + 0.5), 0, 255)
			bytes[i * 3 + 1] = clampi(int(f.y * 255.0 + 0.5), 0, 255)
			bytes[i * 3 + 2] = clampi(int(f.z * 255.0 + 0.5), 0, 255)
		return Image.create_from_data(n, n, false, Image.FORMAT_RGB8, bytes)

	## Heights from 0 to 1 at the size of the relief maps.
	func _small(q: PackedFloat32Array) -> PackedFloat32Array:
		var target := Relief.N
		var per := n / target
		var out := PackedFloat32Array()
		out.resize(target * target)
		var deep := INF
		var high := -INF
		for y in target:
			for x in target:
				var w := 0.0
				for dy in per:
					for dx in per:
						w += q[(y * per + dy) * n + x * per + dx]
				w /= per * per
				out[y * target + x] = w
				deep = minf(deep, w)
				high = maxf(high, w)
		for i in out.size():
			out[i] = (out[i] - deep) / maxf(high - deep, 0.001)
		return out

	func v(r: float, g: float, b: float) -> Vector3:
		return Vector3(r, g, b)

	#region Kinds

	## Large slanted fracture faces with smaller ones inside. "seed_value" makes variants.
	func _massif(seed_value: int, per: int, rows: int, range_m: float, edged := 0.9) -> Array:
		var warp := [noise(seed_value, 5.0, 4), noise(seed_value + 1, 5.0, 4)]
		var big := fraction(per, rows, seed_value + 2, edged, warp, range_m)
		var average := fraction(per * 3, rows * 2 + 1, seed_value + 3, edged + 0.1, warp, range_m * 0.8)
		var small := fraction(per * 6, rows * 6, seed_value + 4, 1.0, warp, range_m * 0.5)
		var fine := noise(seed_value + 5, 40.0, 3)
		for i in n * n:
			h[i] = big[0][i] * 0.55 + average[0][i] * 0.26 + small[0][i] * 0.09 + (fine[i] - 0.5) * 0.05
		var patches := PackedFloat32Array()
		patches.resize(n * n)
		for i in n * n:
			patches[i] = big[2][i] * 0.07 + average[2][i] * 0.09 + small[2][i] * 0.05
		return [big[1], average[1], fine, patches]

	func rock_face() -> PackedVector3Array:
		var m := _massif(100, 4, 2, 0.13, 1.0)
		var bright := light_amount(0.62)
		var clouds := noise(110, 4.0, 5)
		var cracks := noise(111, 7.0, 2)
		var out := PackedVector3Array()
		out.resize(n * n)
		for i in n * n:
			var f := v(0.49, 0.45, 0.40).lerp(v(0.62, 0.575, 0.51), clouds[i]).lerp(v(0.50, 0.51, 0.53), cracks[i] * 0.6)
			# Cracks only here and there, otherwise it looks like masonry.
			var crack := (1.0 - smoothstep(0.0, 0.05, m[0][i])) * smoothstep(0.42, 0.62, cracks[i])
			out[i] = f * (1.0 + bright[i] + m[3][i] + (m[2][i] - 0.5) * 0.14) * (1.0 - crack * 0.35)
		return out

	func mossy_rock() -> PackedVector3Array:
		var m := _massif(200, 4, 3, 0.13, 1.0)
		var bright := light_amount(0.62)
		var stains := noise(210, 6.0, 4)
		var fine := noise(211, 50.0, 3)
		var out := PackedVector3Array()
		out.resize(n * n)
		for i in n * n:
			var stone: Vector3 = v(0.50, 0.47, 0.42) * (1.0 + bright[i] + m[3][i] + (m[2][i] - 0.5) * 0.14)
			# Moss sits on ledges and in shady corners.
			var moss: float = smoothstep(0.46, 0.62, stains[i] + maxf(bright[i], 0.0) * 0.55)
			var green: Vector3 = v(0.24, 0.36, 0.13).lerp(v(0.42, 0.55, 0.22), fine[i]) * (1.0 + bright[i] * 0.5 + m[3][i] * 0.6)
			out[i] = stone.lerp(green, moss * 0.92)
			h[i] += moss * 0.04
		return out

	## Tall, narrow pillars with light and dark streaks.
	func limestone() -> PackedVector3Array:
		var m := _massif(300, 6, 2, 0.12)
		var bright := light_amount(0.55)
		var trace := noise(310, 3.0, 4)
		var clouds := noise(311, 3.0, 4)
		var out := PackedVector3Array()
		out.resize(n * n)
		for y in n:
			for x in n:
				var i := y * n + x
				var s := trace[y * n + (x * 6) % n]
				var f := v(0.80, 0.78, 0.73).lerp(v(0.68, 0.64, 0.57), smoothstep(0.45, 0.75, s) * 0.8).lerp(v(0.52, 0.50, 0.47), smoothstep(0.62, 0.80, s * 0.6 + clouds[i] * 0.4) * 0.7)
				out[i] = f * (1.0 + bright[i] + m[3][i] * 0.6 + (m[2][i] - 0.5) * 0.08)
		return out

	## Smooth blue faces with white cracks.
	func ice_wall() -> PackedVector3Array:
		var warp := [noise(400, 4.0, 3), noise(401, 4.0, 3)]
		var big := fraction(5, 3, 402, 0.9, warp, 0.14)
		var small := fraction(11, 7, 403, 0.9, warp, 0.1)
		var fine := noise(404, 5.0, 4)
		for i in n * n:
			h[i] = big[0][i] * 0.7 + small[0][i] * 0.16 + fine[i] * 0.06
		var bright := light_amount(0.7)
		var out := PackedVector3Array()
		out.resize(n * n)
		for i in n * n:
			var f := v(0.42, 0.66, 0.82).lerp(v(0.72, 0.87, 0.95), clampf(fine[i] * 0.8 + small[0][i] * 0.4 + 0.2, 0.0, 1.0))
			var jump := maxf((1.0 - smoothstep(0.0, 0.035, small[1][i])) * smoothstep(0.5, 0.65, fine[i]), (1.0 - smoothstep(0.0, 0.05, big[1][i])) * 0.6)
			out[i] = (f * (1.0 + bright[i])).lerp(v(0.95, 0.98, 1.0), jump * 0.65 + clampf(bright[i], 0.0, 0.2) * 1.2)
		return out

	## Horizontal beds of varying thickness that protrude to different extents.
	func layered_rock() -> PackedVector3Array:
		z.seed = 500
		var borders: Array[float] = [0.0]
		while borders[-1] < 0.93:
			borders.append(borders[-1] + z.randf_range(0.022, 0.095))
		borders[-1] = 1.0
		var ahead := []
		var tones := []
		for i in borders.size() - 1:
			ahead.append(z.randf_range(0.0, 1.0))
			tones.append([v(0.74, 0.56, 0.40), v(0.68, 0.49, 0.35), v(0.79, 0.65, 0.49), v(0.63, 0.45, 0.33), v(0.73, 0.59, 0.45)][z.randi() % 5])
		var warp := [noise(501, 3.0, 4), noise(502, 3.0, 4)]
		var blocks := fraction(6, 9, 503, 0.8, warp, 0.08)
		var fine := noise(504, 30.0, 4)
		var colors := PackedVector3Array()
		colors.resize(n * n)
		for y in n:
			for x in n:
				var i := y * n + x
				var high := fposmod(float(y) / n + (warp[1][i] - 0.5) * 0.10 + (fine[i] - 0.5) * 0.008, 1.0)
				var b := borders.bsearch(high, false) - 1
				b = clampi(b, 0, ahead.size() - 1)
				var in_dict := (high - borders[b]) / (borders[b + 1] - borders[b])
				var thick := (borders[b + 1] - borders[b]) * 12.0
				var round_shape := smoothstep(0.0, 0.16 / thick, in_dict) * (1.0 - smoothstep(1.0 - 0.10 / thick, 1.0, in_dict))
				h[i] = (0.35 + ahead[b] * 0.55) * round_shape + blocks[0][i] * 0.22 + (fine[i] - 0.5) * 0.10
				# Thin layers within each bed.
				var pose := sin((high * 90.0 + fine[i] * 1.5) * TAU / 2.0)
				colors[i] = (tones[b] as Vector3) * (1.0 + pose * 0.035 + (fine[i] - 0.5) * 0.16)
		var bright := light_amount(0.62)
		for i in n * n:
			colors[i] *= 1.0 + bright[i]
		return colors

	## Thin slabs set at an angle.
	func slate() -> PackedVector3Array:
		var warp := [noise(600, 4.0, 4), noise(601, 4.0, 4)]
		var slabs := fraction(3, 16, 602, 0.7, warp, 0.05, 1)
		var small := fraction(6, 44, 603, 0.7, warp, 0.04, 1)
		var fine := noise(604, 40.0, 3)
		var clouds := noise(605, 4.0, 4)
		for i in n * n:
			h[i] = slabs[0][i] * 0.55 + small[0][i] * 0.2 + (fine[i] - 0.5) * 0.04
		var bright := light_amount(0.85)
		var out := PackedVector3Array()
		out.resize(n * n)
		for i in n * n:
			var f := v(0.29, 0.33, 0.39).lerp(v(0.40, 0.42, 0.46), clouds[i]).lerp(v(0.42, 0.36, 0.32), smoothstep(0.62, 0.8, clouds[i]) * 0.6)
			out[i] = f * (1.0 + bright[i] * 1.1 + (fine[i] - 0.5) * 0.12)
		return out

	## Clay with embedded stones and washed-out spots.
	func earth_bank() -> PackedVector3Array:
		var warp := [noise(700, 6.0, 4), noise(701, 6.0, 4)]
		var stones := fraction(11, 11, 702, 0.5, warp, 0.05)
		var plates := fraction(5, 6, 703, 0.8, warp, 0.14)
		var gully := noise(704, 3.0, 4)
		var fine := noise(705, 40.0, 4)
		var where := noise(706, 6.0, 3)
		var stone := PackedFloat32Array()
		stone.resize(n * n)
		for y in n:
			for x in n:
				var i := y * n + x
				stone[i] = smoothstep(0.16, 0.30, stones[1][i]) * smoothstep(0.60, 0.66, where[i])
				h[i] = plates[0][i] * 0.34 + (gully[y * n + (x * 4) % n] - 0.5) * 0.35 + (fine[i] - 0.5) * 0.12 + stone[i] * 0.22
		var bright := light_amount(0.85)
		var out := PackedVector3Array()
		out.resize(n * n)
		for i in n * n:
			var dirt := v(0.42, 0.30, 0.20).lerp(v(0.60, 0.46, 0.32), clampf(gully[i] * 0.6 + fine[i] * 0.5, 0.0, 1.0))
			out[i] = dirt.lerp(v(0.60, 0.55, 0.48), stone[i] * 0.9) * (1.0 + bright[i])
		return out

	#endregion
