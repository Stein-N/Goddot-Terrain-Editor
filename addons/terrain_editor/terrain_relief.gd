@tool
extends Resource
## Relief maps of the grounds. In each image, red and green hold the inclination (like a normal map) and blue the height.
## Stored as WebP data, so that they can be read without import and without a graphics card.

const N := 512

@export_storage var images: Array[PackedByteArray] = []


func read(number_id: int) -> Image:
	return from_bytes(images[number_id]) if number_id < images.size() else null


static func from_bytes(bytes: PackedByteArray) -> Image:
	var image := Image.new()
	return _finished(image) if image.load_webp_from_buffer(bytes) == OK else null


static func _finished(image: Image) -> Image:
	if image.get_size() != Vector2i(N, N):
		image.resize(N, N, Image.INTERPOLATE_LANCZOS)
	image.convert(Image.FORMAT_RGBA8)
	image.generate_mipmaps()
	return image


## Builds a relief map from custom images. Without a height map the brightness of the texture counts, without a
## normal map the inclination is computed from the height.
static func from_images(texture_image: Texture2D, normal_image: Texture2D, height_image: Texture2D) -> Image:
	var source := _fetch(height_image if height_image else texture_image)
	if source == null:
		return null
	source.convert(Image.FORMAT_L8)
	# Blur slightly, fine grain would otherwise give a scratchy relief.
	source.resize(N / 2, N / 2, Image.INTERPOLATE_LANCZOS)
	source.resize(N, N, Image.INTERPOLATE_CUBIC)
	var bytes := source.get_data()
	var deep := 255
	var high := 0
	for b in bytes:
		deep = mini(deep, b)
		high = maxi(high, b)
	var heights := PackedFloat32Array()
	heights.resize(N * N)
	for i in N * N:
		heights[i] = (bytes[i] - deep) / maxf(high - deep, 1.0)
	var image := from_heights(heights, 4.0)
	var finished_items := _fetch(normal_image)
	if finished_items:
		finished_items.convert(Image.FORMAT_RGBA8)
		var target := image.get_data()
		var n := finished_items.get_data()
		for i in N * N:
			target[i * 3] = n[i * 4]
			target[i * 3 + 1] = n[i * 4 + 1]
		image = Image.create_from_data(N, N, false, Image.FORMAT_RGB8, target)
	return _finished(image)


## The pixels of a texture as an image of its own, null if there are none. On the tablet ground textures stay packed until someone asks
## for them here, see terrain_package.gd.
static func pixels_of(texture_image: Texture2D) -> Image:
	if texture_image and texture_image.has_meta(&"packed"):
		var unpacked := Image.new()
		return unpacked if unpacked.load_webp_from_buffer(texture_image.get_meta(&"packed")) == OK else null
	# Copy: in the editor, get_image() can return Godot's own cached image.
	var image: Image = texture_image.get_image().duplicate() if texture_image and texture_image.get_image() else null
	return image if image and not image.is_empty() and (not image.is_compressed() or image.decompress() == OK) else null


static func _fetch(texture_image: Texture2D) -> Image:
	var image := pixels_of(texture_image)
	if image == null:
		return null
	image.clear_mipmaps()
	image.resize(N, N, Image.INTERPOLATE_LANCZOS)
	return image


## Inclination from heights of 0 to 1. "steep" is the greatest depth in pixels. The edges tile.
static func from_heights(heights: PackedFloat32Array, steep: float) -> Image:
	var n := roundi(sqrt(heights.size()))
	var bytes := PackedByteArray()
	bytes.resize(n * n * 3)
	for y in n:
		var top := posmod(y - 1, n) * n
		var bottom := posmod(y + 1, n) * n
		for x in n:
			var i := y * n + x
			var dx := (heights[y * n + posmod(x - 1, n)] - heights[y * n + posmod(x + 1, n)]) * 0.5 * steep
			var dy := (heights[bottom + x] - heights[top + x]) * 0.5 * steep # Green points up, as is usual in Godot.
			var l := 1.0 / sqrt(dx * dx + dy * dy + 1.0)
			bytes[i * 3] = clampi(roundi((dx * l * 0.5 + 0.5) * 255.0), 0, 255)
			bytes[i * 3 + 1] = clampi(roundi((dy * l * 0.5 + 0.5) * 255.0), 0, 255)
			bytes[i * 3 + 2] = clampi(roundi(heights[i] * 255.0), 0, 255)
	return Image.create_from_data(n, n, false, Image.FORMAT_RGB8, bytes)
