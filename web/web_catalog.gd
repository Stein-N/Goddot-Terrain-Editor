extends RefCounted
## Everything that can be selected in the web editor: grounds, slope textures, objects, foliage, decals and brush shapes.
## Custom types from res://terrain_objects are included if they were in the project when the web page was built.

const BrushShape := preload("res://addons/terrain_editor/terrain_brush_shape.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const Preview := preload("res://addons/terrain_editor/terrain_preview.gd")
const IMAGE := 52 ## Edge length of the small preview images.

var objects: Array[TerrainObjectType] = []
var foliage: Array[TerrainFoliageType] = []
var decal: Array[TerrainDecalType] = []
var grass: Array[TerrainGrassType] = []
var shapes := {} ## Key -> image. Custom images are added.
var appearance: TerrainAppearance
var hidden := PackedStringArray() ## "ground/3" and "hang/2", see terrain_import.gd.


func _init() -> void:
	appearance = load(TerrainAppearance.SHARED) as TerrainAppearance if ResourceLoader.exists(TerrainAppearance.SHARED) else null
	objects.assign(Package.load_types(TerrainObjectType.BUNDLED, TerrainObjectType.CUSTOM_ITEMS, TerrainObjectType))
	foliage.assign(Package.load_types(TerrainFoliageType.BUNDLED, TerrainFoliageType.CUSTOM_ITEMS, TerrainFoliageType))
	decal.assign(Package.load_types(TerrainDecalType.BUNDLED, TerrainDecalType.CUSTOM_ITEMS, TerrainDecalType))
	grass.assign(Package.load_types(TerrainGrassType.BUNDLED_GRASS, TerrainGrassType.CUSTOM_GRASS, TerrainGrassType))
	_load_shapes()


func _load_shapes() -> void:
	shapes.clear()
	for key: String in BrushShape.BUNDLED:
		shapes[key] = load(BrushShape.FOLDER + key + ".res") as Image


## Takes over types, appearance and brush shapes from Godot, see terrain_package.gd.
func take(package: Dictionary) -> void:
	appearance = package.maps[0].appearance
	objects.assign(package.types)
	foliage.assign(package.foliage_types)
	decal.assign(package.decal_types)
	grass.assign(package.grass_types)
	hidden = package.hidden
	_load_shapes()
	shapes.merge(package.shapes)


func as_json() -> String:
	var a := appearance if appearance else TerrainAppearance.new()
	var grounds := []
	for i in a.grounds():
		grounds.append({ index = i, name = String(TerrainData.GROUND_NAMES[i]) if i < TerrainAppearance.IS_FIXED else String(a.read(i, &"name")), color = _color(a.read(i, &"color")), image = _small(a.read(i, &"texture_image")), out = hidden.has("ground/%d" % i) })
	var slopes := []
	for i in a.slopes():
		slopes.append({ index = i, name = a.slope_name(i), color = _color(TerrainAppearance.SLOPE_KINDS[i].color if i < TerrainAppearance.SLOPE_FIXED else a.read(TerrainAppearance.SLOPE + i - TerrainAppearance.SLOPE_FIXED, &"color")),
			image = _small(a.read(TerrainAppearance.SLOPE_REPLACEMENT + i if i < TerrainAppearance.SLOPE_FIXED else TerrainAppearance.SLOPE + i - TerrainAppearance.SLOPE_FIXED, &"texture_image")), out = hidden.has("slope/%d" % i) })
	return JSON.stringify({
		grounds = grounds,
		slopes = slopes,
		default_slope = a.default_slope,
		objects = range(objects.size()).map(func(i: int) -> Dictionary:
			return { index = i, name = objects[i].name, group = objects[i].group(), image = _preview(objects[i]), chain = objects[i].kind == TerrainObjectType.Kind.CHAIN, slope = objects[i].at_slope(), spacing = objects[i].spacing, file = objects[i].resource_path.get_file() }),
		foliage = range(foliage.size()).map(func(i: int) -> Dictionary:
			return { index = i, name = foliage[i].name, water = foliage[i].where == TerrainFoliageType.Wo.UNDER_WATER }),
		decal = range(decal.size()).map(func(i: int) -> Dictionary:
			return { index = i, name = decal[i].name, size = decal[i].size, image = _small(decal[i].images[0] if decal[i].images else null) }),
		grass = range(grass.size()).map(func(i: int) -> Dictionary:
			return { index = i, name = grass[i].name, image = _preview(grass[i]), height = snappedf(grass[i].custom_height(), 0.05), density = grass[i].density }),
		shapes = shapes.keys().map(func(k: String) -> Dictionary: return shape_as_entry(k)),
		sizes = TerrainData.SIZES,
	})


func shape_as_entry(key: String) -> Dictionary:
	return { index = key, name = BrushShape.BUNDLED.get(key, "Custom image"), image = _png(_relief(shapes[key])) }


func _preview(type: Resource) -> String:
	var image := Preview.image_of(type)
	if image == null:
		return ""
	image = image.duplicate()
	image.resize(72, 72, Image.INTERPOLATE_LANCZOS)
	return _png(image)


func _color(value: Variant) -> String:
	return "#" + (value as Color).to_html(false) if value is Color else "#888888"


func _small(texture_image: Texture2D) -> String:
	var image := texture_image.get_image() if texture_image else null
	if image == null or image.is_empty():
		return ""
	image = image.duplicate()
	if image.is_compressed() and image.decompress() != OK:
		return ""
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(IMAGE, IMAGE, Image.INTERPOLATE_BILINEAR)
	return _png(image)


## Small relief of a brush shape with light from the top left, as in the add-on's toolbar.
func _relief(shape: Image) -> Image:
	var small := shape.duplicate() as Image
	small.resize(IMAGE, IMAGE, Image.INTERPOLATE_TRILINEAR)
	small.clear_mipmaps()
	small.convert(Image.FORMAT_RF)
	var values := small.get_data().to_float32_array()
	var image := Image.create_empty(IMAGE, IMAGE, false, Image.FORMAT_RGBA8)
	for y in IMAGE:
		for x in IMAGE:
			var here := values[y * IMAGE + x]
			var light_amount := 2.0 * here - values[y * IMAGE + maxi(x - 1, 0)] - values[maxi(y - 1, 0) * IMAGE + x]
			image.set_pixel(x, y, Color.from_hsv(0.0, 0.0, clampf(0.35 + here * 0.5 + light_amount * 1.5, 0.0, 1.0), smoothstep(0.0, 0.12, here)))
	return image


func _png(image: Image) -> String:
	return "data:image/png;base64," + Marshalls.raw_to_base64(image.save_png_to_buffer())
