extends "res://tests/test_terrain.gd"
## Checks images as brush shapes, the stamp, the steepness filter and what the preview needs for them.
## Usage: godot --headless --path . --script res://tests/test_shapes.gd

const BrushShape := preload("res://addons/terrain_editor/terrain_brush_shape.gd")


func _run() -> void:
	_check_images()
	_check_preparation()
	_check_stamps()
	_check_rotation()
	_check_steepness()
	_check_small_brush()
	_check_display()
	_measure_tempo()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _values(shape: Image) -> PackedFloat32Array:
	var b := shape.duplicate() as Image
	b.convert(Image.FORMAT_RF)
	return b.get_data().to_float32_array()


## Bright on the left, black on the right. This reveals the rotation.
func _half_shape() -> Image:
	var b := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	b.fill(Color.BLACK)
	b.fill_rect(Rect2i(0, 0, 32, 64), Color.WHITE)
	return BrushShape.from_image(b)


func _check_images() -> void:
	print("Included shapes")
	var good := 0
	for name_: String in BrushShape.BUNDLED:
		var shape := load(BrushShape.FOLDER + name_ + ".res") as Image
		if shape == null or shape.get_size() != Vector2i.ONE * BrushShape.RIM:
			continue
		var w := _values(shape)
		var edge := 0.0
		for i in w.size():
			if Vector2(i % 128 - 63.5, i / 128 - 63.5).length() >= 63.5:
				edge = maxf(edge, w[i])
		if edge < 0.001 and absf(Array(w).max() - 1.0) < 0.01 and Array(w).min() >= 0.0:
			good += 1
	_check(good == BrushShape.BUNDLED.size(), "%d of %d load, reach 1 and end at 0 on the edge" % [good, BrushShape.BUNDLED.size()])
	_check(FileAccess.file_exists(BrushShape.FOLDER + "LICENSE"), "License is included")


func _check_preparation() -> void:
	print("Custom images")
	_check(BrushShape.from_image(null) == null and BrushShape.from_image(Image.new()) == null, "No image, no shape")
	var b := Image.create_empty(16, 16, false, Image.FORMAT_RGB8)
	b.fill(Color.GRAY)
	_check(BrushShape.from_image(b) == null, "A single-color image is rejected")
	b = Image.create_empty(200, 100, false, Image.FORMAT_RGB8)
	b.fill(Color.GRAY)
	_check(BrushShape.from_image(b) == null, "So is a wide one")
	b = Image.create_empty(300, 100, true, Image.FORMAT_RGBA8)
	b.fill(Color.BLACK)
	b.fill_rect(Rect2i(140, 40, 20, 20), Color(0.5, 0.5, 0.5))
	var shape := BrushShape.from_image(b)
	_check(shape != null and shape.get_size() == Vector2i(128, 128) and absf(_values(shape)[64 * 128 + 64] - 1.0) < 0.01, "A wide, dark image becomes square and is stretched to 1")
	b = Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	b.fill(Color(1, 1, 1, 0))
	b.fill_rect(Rect2i(24, 24, 16, 16), Color.WHITE)
	var w := _values(BrushShape.from_image(b))
	_check(w[64 * 128 + 64] > 0.99 and w[64 * 128 + 20] < 0.01, "Transparent parts do not count")
	b.generate_mipmaps()
	b.compress(Image.COMPRESS_S3TC)
	_check(not b.is_compressed() or BrushShape.from_image(b) != null, "Compressed images work too")
	var small := BrushShape.for_radius(shape, 3.0)
	_check(small.get_width() == 13 and shape.get_width() == 128, "A small brush gets a small image, the original stays")
	_check(BrushShape.read(PackedFloat32Array([0, 1, 0, 1]), 2, 0.0, 0.3) == 0.5 and BrushShape.read(PackedFloat32Array([1, 1, 1, 1]), 2, 1.01, 0.0) == 0.0, "Values in between are averaged, outside is 0")


func _check_stamps() -> void:
	print("Stamp")
	var p := _brush(W.RAISE, 15.0)
	p.shape = load(BrushShape.FOLDER + "mountain_1.res")
	p.stamp_height = 12.0
	p.strength = 0.1
	_check(p.stamps(), "A shape with a height is a stamp")
	var d := TerrainData.create_new(64)
	var stroke := _paint(p, d, [Vector2.ZERO])
	var high: float = Array(d.heights).max()
	_check(high > 10.5 and high <= 12.001 and Array(d.heights).min() == 0.0, "One click gets %.1f of 12 m high, whatever the strength" % high)
	var edge := 0.0
	for x in d.points():
		for z in d.points():
			var pos := Vector2(x, z) * 0.5 - Vector2.ONE * 32.0
			if pos.length() >= 14.9:
				edge = maxf(edge, absf(d.heights[z * d.points() + x]))
	_check(edge < 0.05, "No step at the edge (%.3f m)" % edge)
	d.write(stroke.previous)
	_check(Array(d.heights).max() == 0.0, "Undo")
	p.reverse = true
	_paint(p, d, [Vector2.ZERO])
	_check(absf(Array(d.heights).min() + high) < 0.001, "Shift presses it in just as deep")
	d = TerrainData.create_new(64)
	p.reverse = false
	p.limited = true
	_paint(p, d, [Vector2.ZERO])
	_check(Array(d.heights).max() == 0.0, "Only fill hollows applies to shapes too")
	p.limited = false
	p.stamp_height = 0.0
	p.strength = 1.0
	_check(not p.stamps(), "Without a height the shape grows")
	_paint(p, d, [Vector2.ZERO])
	var once: float = Array(d.heights).max()
	_paint(p, d, [Vector2.ZERO, Vector2.ZERO])
	_check(once > 0.0 and absf(Array(d.heights).max() - once * 3.0) < 0.001, "And it keeps growing with every dab")
	d = TerrainData.create_new(64)
	p.active_tool = W.SMOOTH
	p.stamp_height = 5.0
	_check(not p.stamps(), "Other tools never stamp")


func _check_rotation() -> void:
	print("Rotation")
	var p := _brush(W.RAISE, 10.0)
	p.shape = _half_shape()
	p.stamp_height = 4.0
	var heights: Array[String] = []
	for degree_value: float in [0.0, 90.0, 180.0, 270.0]:
		p.shape_rotation = deg_to_rad(degree_value)
		var d := TerrainData.create_new(64)
		_paint(p, d, [Vector2.ZERO])
		var high := ""
		for side: Array in [["left", Vector2(-4, 0)], ["right", Vector2(4, 0)], ["rear", Vector2(0, -4)], ["front_side", Vector2(0, 4)]]:
			if d.height_at(side[1]) > 3.0:
				high += side[0]
		heights.append(high)
	_check(heights == (["left", "front_side", "right", "rear"] as Array[String]), "Quarter turns: %s" % [heights])


func _check_steepness() -> void:
	print("Steepness filter")
	# Level on the left, a slope of 45 degrees on the right.
	var d := TerrainData.create_new(64)
	for z in d.points():
		for x in d.points():
			d.heights[z * d.points() + x] = maxf(0.0, x * 0.5 - 32.0)
	_check(d.steepness_at(Vector2(-10, 0)) < 0.01 and absf(d.steepness_at(Vector2(10, 0)) - 45.0) < 0.1, "Steepness is measured in degrees")
	var level := (64 * d.points() + 64 - 8) * 4
	var steep := (64 * d.points() + 64 + 8) * 4
	for flat_amount: bool in [true, false]:
		for w: int in [W.GROUND, W.TINT]:
			var k := TerrainData.create_new(64)
			k.heights = d.heights.duplicate()
			var p := _brush(w, 8.0)
			p.strength = 1.0
			p.ground = 1
			p.steepness_from = 0.0 if flat_amount else 30.0
			p.steepness_to = 30.0 if flat_amount else 90.0
			_paint(p, k, [Vector2.ZERO])
			var field := k.ground_a if w == W.GROUND else k.tint
			var spot := 0 if w == W.GROUND else 3
			var here := field[(level if flat_amount else steep) + spot]
			var over_there := field[(steep if flat_amount else level) + spot]
			_check(here > 200 and over_there == 0, "%s only on %s (%d and %d)" % ["Paint" if w == W.GROUND else "Tint", "flat ground" if flat_amount else "the slope", here, over_there])
	var p := _brush(W.RAISE, 8.0)
	p.steepness_from = 80.0
	var previous := d.height_at(Vector2.ZERO)
	_paint(p, d, [Vector2.ZERO])
	_check(d.height_at(Vector2.ZERO) > previous, "Other tools ignore the filter")


## The grid points are 50 cm apart. A brush of 10 cm must have an effect everywhere, even in the middle of a cell.
func _check_small_brush() -> void:
	print("Small brush")
	var W := Brush.Tool
	var names := { W.RAISE: "Raise", W.FLATTEN: "Flatten", W.PLATEAU: "Plateau", W.GROUND: "Paint", W.GRASS: "Tall grass", W.TINT: "Tint" }
	for w: int in names:
		var good := 0
		var positions := [Vector2(3.25, 4.25), Vector2(3.1, 4.4), Vector2(3.0, 4.0), Vector2(-7.74, 1.26)]
		for pos: Vector2 in positions:
			var d := TerrainData.create_new(64)
			var p := Brush.new()
			p.active_tool = w
			p.radius = 0.05
			p.strength = 1.0
			p.fixed_height = 3.0
			p.begin(d, pos)
			p.dab(pos, 0.1)
			var stroke := p.finish()
			if stroke and stroke.previous != stroke.following:
				good += 1
		_check(good == positions.size(), "%s with 10 cm has an effect at %d of %d places" % [names[w], good, positions.size()])
	var d := TerrainData.create_new(64)
	var p := Brush.new()
	p.active_tool = W.RAISE
	p.radius = 0.05
	p.begin(d, Vector2(3.2, 4.2))
	p.dab(Vector2(3.2, 4.2), 0.1)
	p.finish()
	var points := 0
	for h in d.heights:
		points += int(h > 0.0)
	_check(points == 1, "It raises exactly one grid point (%d)" % points)


func _check_display() -> void:
	print("Display in the editor")
	var t := TerrainWorld.new()
	t.data = TerrainData.create_new(64)
	root.add_child(t)
	var shape := ImageTexture.create_from_image(BrushShape.for_radius(load(BrushShape.FOLDER + "mountain_1.res"), 10.0))
	t.show_shape(Vector2(3, 4), 10.0, shape, 0.0, 5.0)
	_check(t._shape_preview.visible and t._shape_preview.owner == null and not t._shape_preview in t.get_children(), "The preview appears and does not end up in the scene")
	t.show_shape(Vector2.ZERO, 0.0, null)
	_check(not t._shape_preview.visible, "And disappears again")
	t.show_contour_lines(2.0)
	_check(t._material.get_shader_parameter(&"contour_lines") == 2.0, "Contour lines arrive at the shader")
	t.free()


func _measure_tempo() -> void:
	print("Speed")
	for size: float in [40.0, 100.0]:
		var d := TerrainData.create_new(128)
		var p := _brush(W.RAISE, size * 0.5)
		p.shape = load(BrushShape.FOLDER + "mountain_1.res")
		p.stamp_height = 5.0
		p.begin(d, Vector2.ZERO)
		var start := Time.get_ticks_usec()
		p.dab(Vector2.ZERO)
		print("  Dab %d m: %.1f ms" % [size, (Time.get_ticks_usec() - start) / 1000.0])
