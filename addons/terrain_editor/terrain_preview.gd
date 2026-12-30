@tool
extends RefCounted
## The small images in the type selection. Each type brings its own, the format does not matter.

const EXTENSIONS: Array[String] = ["png", "webp", "jpg", "jpeg", "svg", "bmp", "tga", "exr", "hdr", "dds", "ktx"]
const RIM := 128 ## Nobody needs them larger, more only costs memory.

static var _remembered := {} ## Path -> [modification time, image].


## The image file of a type: the one entered, otherwise one named like the type, its original or the first model.
## Empty if it does not bring one.
static func path_of(type: Resource) -> String:
	if type.preview and _has_entry(type.preview):
		return type.preview
	var positions := PackedStringArray()
	if type.resource_path and not type.resource_path.contains("::"):
		positions.append(type.resource_path)
		positions.append((TerrainGrassType.BUNDLED_GRASS if type is TerrainGrassType else TerrainObjectType.BUNDLED).path_join(type.resource_path.get_file()))
	var scenes: Array[PackedScene] = type.models if type is TerrainGrassType else type.scenes
	if scenes and scenes[0]:
		positions.append(scenes[0].resource_path)
	if type is TerrainGrassType and type.images and type.images[0]:
		return type.images[0].resource_path if type.images[0].resource_path.get_extension() in EXTENSIONS else ""
	for pos in positions:
		var found := next_to(pos)
		if found:
			return found
	return ""


## An image in the same folder with the same name as this file, or "".
static func next_to(file: String) -> String:
	for extension in EXTENSIONS:
		var path := "%s.%s" % [file.get_basename(), extension]
		if file and _has_entry(path):
			return path
	return ""


## The image of a type, at most RIM wide and square. null if it does not bring one or it cannot be read.
static func image_of(type: Resource) -> Image:
	if type.has_meta(&"preview_image"): # On the tablet, where the files of the project do not exist.
		return type.get_meta(&"preview_image")
	var path := path_of(type)
	return read(path) if path else null


static func read(path: String) -> Image:
	var clock_time := FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0
	if not _remembered.has(path) or _remembered[path][0] != clock_time:
		_remembered[path] = [clock_time, prepare(_load_up(path))]
	return _remembered[path][1]


static func _has_entry(path: String) -> bool:
	return FileAccess.file_exists(path) or ResourceLoader.exists(path)


## The file itself first, because Godot has not yet imported an image that was only just put there. In the finished game and with
## rarer formats, only the imported version exists.
static func _load_up(path: String) -> Image:
	var image := Image.new()
	var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	if bytes:
		var error := ERR_UNAVAILABLE
		match path.get_extension().to_lower():
			"png": error = image.load_png_from_buffer(bytes)
			"webp": error = image.load_webp_from_buffer(bytes)
			"jpg", "jpeg": error = image.load_jpg_from_buffer(bytes)
			"svg": error = image.load_svg_from_buffer(bytes, 2.0)
			"bmp": error = image.load_bmp_from_buffer(bytes)
			"tga": error = image.load_tga_from_buffer(bytes)
		if error == OK:
			return image
	var texture_image := load(path) as Texture2D if ResourceLoader.exists(path) else null
	return texture_image.get_image() if texture_image else null


## Square, with a transparent border if the image is not.
static func prepare(source: Image) -> Image:
	if source == null or source.is_empty():
		return null
	var image := source.duplicate() as Image
	if image.is_compressed() and image.decompress() != OK:
		return null
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var big := maxi(image.get_width(), image.get_height())
	var wide := maxi(roundi(image.get_width() * RIM / float(big)), 1)
	var high := maxi(roundi(image.get_height() * RIM / float(big)), 1)
	image.resize(wide, high, Image.INTERPOLATE_LANCZOS)
	var out := Image.create_empty(RIM, RIM, false, Image.FORMAT_RGBA8)
	out.blit_rect(image, Rect2i(0, 0, wide, high), Vector2i((RIM - wide) / 2, (RIM - high) / 2))
	return out


## A small square version of an image for the selection, null without one. Of a strip such as a curb only the beginning.
static func small(source: Image, rim: int) -> Image:
	if source == null:
		return null
	var image := source.duplicate() as Image
	while mini(image.get_width(), image.get_height()) >= rim * 2 and image.get_width() % 2 == 0 and image.get_height() % 2 == 0:
		image.shrink_x2() # Much faster than resizing a large image in one go.
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	if image.get_width() >= image.get_height() * 2:
		image.crop(image.get_height(), image.get_height())
	image.resize(rim, rim, Image.INTERPOLATE_LANCZOS)
	return image
