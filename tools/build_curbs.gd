extends SceneTree
## Draws the textures of the included curbs, see TerrainAppearance.CURB_KINDS. They repeat from left to right, the upper edge lies
## on the outside of the road.
## Usage: godot --headless --path . --script res://tools/build_curbs.gd

const TARGET := "res://addons/terrain_editor/grounds/curb_%s.res"

var _z := RandomNumberGenerator.new()
var _clouds: Image
var _fine: Image


func _init() -> void:
	_begin(1, 640, 128)
	var out := _joints(640, 128, Color(0.40, 0.375, 0.34))
	_stone(out, Rect2(72, 0, 640, 128), Color(0.735, 0.725, 0.70), 5.0, 3.0, 0.02)
	_save("concrete", out)

	_begin(2, 1024, 128)
	out = _joints(1024, 128, Color(0.33, 0.32, 0.31))
	var from := 60.0
	for e: Array in [[330.0, Color(0.60, 0.60, 0.61)], [410.0, Color(0.68, 0.665, 0.65)], [284.0, Color(0.53, 0.535, 0.55)]]:
		_stone(out, Rect2(from, 0, e[0], 128), e[1], 7.0, 4.0, 0.10)
		from += e[0]
	_save("granite", out)

	_begin(3, 512, 128)
	out = _joints(512, 128, Color(0.37, 0.335, 0.29))
	for row in 2:
		from = 30.0 * row
		for k in 8:
			var wide: float = [58.0, 70.0, 62.0, 66.0, 72.0, 56.0, 60.0, 68.0][(k + row * 3) % 8]
			_stone(out, Rect2(from, row * 64, wide, 64), Color(0.62, 0.585, 0.535).lerp([Color(0.70, 0.67, 0.62), Color(0.52, 0.50, 0.49), Color(0.60, 0.53, 0.45)][_z.randi() % 3], _z.randf_range(0.3, 1.0)), 22.0, 4.0, 0.05)
			from += wide
	_save("cobblestones", out)

	_begin(4, 512, 128)
	out = _joints(512, 128, Color(0.66, 0.62, 0.56))
	for k in 11:
		_stone(out, Rect2(k * 512.0 / 11.0, 0, 512.0 / 11.0, 128), Color(0.62, 0.32, 0.24).lerp([Color(0.70, 0.40, 0.29), Color(0.50, 0.25, 0.20), Color(0.66, 0.37, 0.30)][_z.randi() % 3], _z.randf_range(0.2, 1.0)), 5.0, 3.0, 0.05)
	_save("bricks", out)

	_begin(5, 1024, 512)
	out = _joints(1024, 512, Color(0.46, 0.44, 0.41))
	for row in 3:
		for k in 6:
			var bright := _z.randf_range(0.93, 1.05)
			_stone(out, Rect2((k + 0.5 * (row % 2) + 0.2) * 1024.0 / 6.0, row * 150, 1024.0 / 6.0, 150), Color(0.71 * bright, 0.695 * bright, 0.665 * bright), 5.0, 2.0, 0.025)
	for k in 2: # The curb itself, on the side of the road.
		_stone(out, Rect2(k * 512 + 90, 450, 512, 62), Color(0.62, 0.615, 0.605), 5.0, 2.5, 0.05)
	_save("sidewalk", out)
	quit()


func _begin(seed_value: int, wide: int, high: int) -> void:
	_z.seed = seed_value
	var noise := FastNoiseLite.new()
	noise.seed = seed_value * 10
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	_clouds = noise.get_seamless_image(wide, high, false, false, 0.25)
	noise.seed += 1
	noise.frequency = 0.06
	_fine = noise.get_seamless_image(wide, high, false, false, 0.25)


func _joints(wide: int, high: int, color: Color) -> Image:
	var out := Image.create_empty(wide, high, false, Image.FORMAT_RGB8)
	for y in high:
		for x in wide:
			out.set_pixel(x, y, _times(color, (0.85 + _fine.get_pixel(x, y).r * 0.3) * _z.randf_range(0.97, 1.03)))
	return out


## A stone with rounded corners, continued beyond the right edge on the left. "gap" is half the width of the joint in pixels.
func _stone(image: Image, r: Rect2, color: Color, radius: float, gap: float, grain: float) -> void:
	var middle := r.get_center()
	var half := r.size * 0.5 - Vector2.ONE * (gap + radius)
	for y in range(r.position.y, r.end.y):
		for x in range(floori(r.position.x), ceili(r.end.x)):
			var px := posmod(x, image.get_width())
			var q := (Vector2(x + 0.5, y + 0.5) - middle).abs() - half
			var inner := radius - (q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0)) + (_fine.get_pixel(px, y).r - 0.5) * 3.0
			if inner < -0.5:
				continue
			var c := _times(color, (0.86 + _clouds.get_pixel(px, y).r * 0.28) * _z.randf_range(1.0 - grain, 1.0 + grain) * lerpf(0.80, 1.0, smoothstep(0.0, 9.0, inner)))
			image.set_pixel(px, y, image.get_pixel(px, y).lerp(c, smoothstep(-0.5, 1.5, inner)))


static func _times(c: Color, f: float) -> Color:
	return Color(clampf(c.r * f, 0.0, 1.0), clampf(c.g * f, 0.0, 1.0), clampf(c.b * f, 0.0, 1.0))


func _save(name_: String, image: Image) -> void:
	image.generate_mipmaps()
	var p := PortableCompressedTexture2D.new()
	p.keep_compressed_buffer = true
	p.create_from_image(image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.86)
	ResourceSaver.save(p, TARGET % name_, ResourceSaver.FLAG_COMPRESS)
	print("%-14s %3d KB" % [name_, FileAccess.get_size(TARGET % name_) / 1024])
