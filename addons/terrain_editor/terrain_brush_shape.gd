@tool
extends RefCounted
## Images as brush shapes for Raise and Lower: bright lifts the ground strongly, dark not at all.

const RIM := 128 ## Pixels per side. With one height point every 50 cm, no more is needed.
const FOLDER := "res://addons/terrain_editor/brushes/"
## File -> name. From Terrain3D, see brushes/LICENSE.
const BUNDLED := {
	"hill_1": "Hill with gullies", "hill_2": "Round hill", "cloud": "Gentle knoll", "plates": "Fissured knoll",
	"mountain_1": "Mountain", "mountain_2": "Crater", "mountain_3": "Mountain with shoulder", "mountain_4": "Mountain with foothills",
	"peak_1": "Star-shaped ridges", "peak_2": "Branching ridges", "peak_3": "Rugged peak", "ring": "Ring wall",
	"massif_1": "Mountain massif", "massif_2": "Folded mountains", "massif_3": "Valleys and crests", "massif_4": "Ridge cross",
}


## Turns any image into a brush shape: square, from 0 to 1 and faded out toward the outside,
## so that no step appears at the edge of the brush. "edge_start" is the fraction of the radius from which it fades out.
static func from_image(source: Image, edge_start := 0.8) -> Image:
	if source == null or source.is_empty():
		return null
	var image := source.duplicate() as Image
	if image.is_compressed() and image.decompress() != OK:
		return null
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBAF)
	# Only the center counts. If padded, there would be a wall at the edge of the image.
	var side := mini(image.get_width(), image.get_height())
	if image.get_width() != image.get_height():
		image = image.get_region(Rect2i((image.get_size() - Vector2i.ONE * side) / 2, Vector2i.ONE * side))
	image.resize(RIM, RIM, Image.INTERPOLATE_TRILINEAR)
	var values := PackedFloat32Array()
	var deep := INF
	var high := -INF
	for y in RIM:
		for x in RIM:
			var c := image.get_pixel(x, y)
			var value := c.v * c.a
			values.append(value)
			deep = minf(deep, value)
			high = maxf(high, value)
	if high - deep < 0.01:
		return null # Single color, that does not make a shape.
	var center := (RIM - 1) * 0.5
	for i in values.size():
		var way := Vector2(i % RIM - center, i / RIM - center).length() / center
		values[i] = (values[i] - deep) / (high - deep) * (1.0 - smoothstep(edge_start, 1.0, way))
	var tip: float = Array(values).max()
	if tip < 0.01:
		return null
	for i in values.size():
		values[i] /= tip
	var finished := Image.create_from_data(RIM, RIM, false, Image.FORMAT_RF, values.to_byte_array())
	finished.convert(Image.FORMAT_RH)
	return finished


## Shrinks a shape to as many pixels as the brush covers height points. Otherwise fine ridges would turn into spikes.
static func for_radius(shape: Image, radius: float) -> Image:
	var rim := clampi(ceili(radius * 2.0 / TerrainData.CELL) + 1, 4, RIM)
	var small := shape.duplicate() as Image
	if rim < RIM:
		small.resize(rim, rim, Image.INTERPOLATE_TRILINEAR)
		small.clear_mipmaps()
	return small


## Value of the shape at a position, measured from the brush center in fractions of the radius.
static func read(values: PackedFloat32Array, rim: int, x: float, y: float) -> float:
	x = (x + 1.0) * 0.5 * (rim - 1)
	y = (y + 1.0) * 0.5 * (rim - 1)
	if x < 0.0 or y < 0.0 or x > rim - 1 or y > rim - 1:
		return 0.0
	var ix := mini(int(x), rim - 2)
	var iy := mini(int(y), rim - 2)
	var i := iy * rim + ix
	return lerpf(lerpf(values[i], values[i + 1], x - ix), lerpf(values[i + rim], values[i + rim + 1], x - ix), y - iy)
