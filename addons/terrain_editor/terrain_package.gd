@tool
extends RefCounted
## Packs maps for the web editor and reads back what comes from there.
##
## Up to four connected maps, their appearance and all types are sent out. Custom textures travel along as small images,
## custom models only as a box of their size. The iPad app gets both in full through a store, see
## terrain_store.gd, and remembers them. Only the maps that have changed come back. Which
## type something belongs to is given by a key, usually the file path.
## Only plain numbers, texts and the files from terrain_edits.gd come back, never resources: those could contain scripts that the
## editor would run.

const Preview := preload("terrain_preview.gd")
const Import := preload("terrain_import.gd")
const Store := preload("terrain_store.gd")
const Scene := preload("terrain_scene.gd")
const Edits := preload("terrain_edits.gd")
const PROTOCOL := 14 ## Increase when the layout changes. Web page and add-on must have the same number.
const IDENT := "GTE"
const UNPACKED := "res://package/" ## Textures from a package have a path here that does not exist.
const MAX_COUNT := 4 ## A tablet can still handle this many maps at once.
## Properties of a TerrainWorld that can be set on the tablet, with their values.
const SETTINGS := { &"grid_size": TerrainWorld.GRID, &"ground_shader": [0, 1, 2] }
const MAX_UNPACKED := 256 * 1024 * 1024
const ADDON := "res://addons/terrain_editor/"
const GROUND_RIM := 1024 ## Edge length of ground textures that are sent.
const GROUND_KIND := "image1024" ## Under this name store.put_image() remembers them.
const SMALL_RIM := 64 ## The same for their small image in the selection.
const DECAL_RIM := 512
const FOLIAGE_RIM := 256
const LISTS: Array[StringName] = [&"types", &"foliage_types", &"decal_types", &"grass_types"]
## Everything from TerrainData that the web editor can change, apart from LISTS and lines.
static var FIELDS: Array[StringName] = ([&"revision", &"size", &"connected", &"ground_slots", &"curb_slots", &"objects", &"falls", &"decal", &"foliage"] as Array[StringName]) + Array(TerrainData.FIELDS.keys(), TYPE_STRING_NAME, &"", null)
## Textures and scenes built from checksums. If the app fetches the same map again, they stay the same and nothing
## has to be prepared again.
static var _built := {}

const BOX_COLOR := Color(0.72, 0.68, 0.62)


#region Godot -> Web

## Everything the web editor needs. "worlds" are { terrain, name, map, pos }: "map" is the ID under which it
## comes back, "pos" its place next to the others. "shapes" are custom brush shapes: name -> image.
## With a store it contains only checksums instead of images and boxes, "parts" lists them all with their size.
## "objects" and "connectors" are those from the scene, see terrain_scene.gd. The browser does not keep parts, with "at_piece" they travel inside
## the package.
static func pack(worlds: Array[Dictionary], shapes := {}, store: Store = null, objects := [], at_piece := false, connectors := []) -> PackedByteArray:
	var data: Array[TerrainData] = []
	var maps := []
	var appearance := [] ## Usually they all share the same one, which then travels only once.
	for w in worlds:
		var t: TerrainWorld = w.terrain
		data.append(t.data)
		if not appearance.has(t.appearance):
			appearance.append(t.appearance)
		maps.append({ name = w.name, map = w.map, pos = w.pos, state = state(t.data), grid = t.grid_size, shader = t.ground_shader, content = _read_map(t.data), appearance = appearance.find(t.appearance) })
	var t: TerrainWorld = worlds[0].terrain
	var types := all_types(data)
	var images := {}
	for key: String in shapes:
		images[key] = _pack_image(shapes[key], 128, true)
	var content := {
		protocol = PROTOCOL, maps = maps, objects = objects, connectors = connectors, appearance = appearance.map(_pack_appearance.bind(store)), shapes = images,
		types = _pack_types(types[0], func(type: TerrainObjectType) -> Dictionary: return { boxes = _models(t, type.scenes, store), preview = _pack_image(Preview.image_of(type), 72, true) }),
		foliage_types = _pack_types(types[1], func(type: TerrainFoliageType) -> Dictionary: return { boxes = _models(t, type.models, store), images = _pack_images(type.images, FOLIAGE_RIM, store) }),
		decal_types = _pack_types(types[2], func(type: TerrainDecalType) -> Dictionary: return { images = _pack_images(type.images, DECAL_RIM, store) }),
		grass_types = _pack_types(types[3], func(type: TerrainGrassType) -> Dictionary: return { boxes = _models(t, type.models, store), images = _pack_images(type.images, FOLIAGE_RIM, store), preview = _pack_image(Preview.image_of(type), 72, true) }),
		hidden = PackedStringArray(Import.hidden.keys().filter(func(s: String) -> bool: return not s.contains("://"))), # Grounds and slopes. Types are simply missing.
	}
	if store:
		content.parts = {}
		_collect_parts(content, store, content.parts)
		if at_piece:
			content.contents = {}
			for name_: String in content.parts:
				content.contents[name_] = store.content[name_]
	return _write(content)


## All checksums in the package, plus the images inside the models.
static func _collect_parts(value: Variant, store: Store, parts: Dictionary) -> void:
	if value is String and value.length() == 64 and store.content.has(value) and not parts.has(value):
		parts[value] = store.content[value].size()
		if store.images_in.has(value):
			_collect_parts(store.images_in[value], store, parts)
	elif value is Array:
		for w: Variant in value:
			_collect_parts(w, store, parts)
	elif value is Dictionary:
		for k: Variant in value:
			if value[k] is String or value[k] is Array or value[k] is Dictionary:
				_collect_parts(value[k], store, parts)


## Is this a package of this version?
static func unpackable(bytes: PackedByteArray) -> bool:
	return _read(bytes).error == ""


## Which parts a package needs for the app: checksum -> size.
static func split_into(bytes: PackedByteArray) -> Dictionary:
	var p := _read(bytes)
	return p.get("parts", {}) if not p.error and p.get("parts", {}) is Dictionary else {}


## Short checksum of the map. If it has not changed, nobody continued painting in Godot.
static func state(d: TerrainData) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(_read_map(d)))
	return h.finish().hex_encode().left(24)


## All selectable types plus those that only exist on these maps: for each list in LISTS a directory key -> type.
## With "also_hidden" for the way back: anyone who hides something in the meantime should still get their map back.
static func all_types(maps: Array[TerrainData], also_hidden := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pair: Array in [[TerrainObjectType.BUNDLED, TerrainObjectType.CUSTOM_ITEMS, TerrainObjectType], [TerrainFoliageType.BUNDLED, TerrainFoliageType.CUSTOM_ITEMS, TerrainFoliageType],
			[TerrainDecalType.BUNDLED, TerrainDecalType.CUSTOM_ITEMS, TerrainDecalType], [TerrainGrassType.BUNDLED_GRASS, TerrainGrassType.CUSTOM_GRASS, TerrainGrassType]]:
		var here := {}
		for type: Resource in load_types(pair[0], pair[1], pair[2], also_hidden):
			here[key_of(type)] = type
		for d in maps:
			for type: Resource in d.get(LISTS[out.size()]):
				if type:
					here[key_of(type)] = type
		out.append(here)
	return out


## Included types, customized ones in their place, entirely custom ones after them.
static func load_types(bundled: String, custom_items: String, class_type: Script, also_hidden := false) -> Array:
	var out := []
	for folder: String in [bundled, custom_items]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		# In an export the files have different names, but list_directory still returns the original ones.
		for file in ResourceLoader.list_directory(folder):
			if file.get_extension() != "tres" or not (also_hidden or Import.is_selectable(folder.path_join(file))):
				continue
			var type := load(folder.path_join(file))
			if type == null or not is_instance_of(type, class_type):
				continue
			type = type.valid_revision()
			if not out.has(type):
				out.append(type)
	return out


## On the web, custom types have no file path, so the key is attached as a note. Godot recognizes ones that were never saved
## by their number in memory, which is unique even across several maps.
static func key_of(type: Resource) -> String:
	if type == null:
		return ""
	return type.get_meta(&"key", type.resource_path if type.resource_path else "map:%d" % type.get_instance_id())


static func _read_map(d: TerrainData) -> Dictionary:
	var out := {}
	for field in FIELDS:
		out[field] = d.get(field)
	for list in LISTS:
		var key := PackedStringArray()
		for type: Resource in d.get(list):
			key.append(key_of(type))
		out[list] = key
	out[&"lines"] = d.lines.map(func(l: TerrainLine) -> Dictionary:
		var values := _values(l, true) if l else {}
		if l and l.type:
			values[&"type"] = key_of(l.type) # References travel only as keys here too.
		return values)
	return out


## Simple properties of a resource, i.e. everything except references to others.
static func _values(r: Resource, with_directories := false) -> Dictionary:
	var out := {}
	for p in r.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_STORAGE and p.type not in [TYPE_OBJECT, TYPE_ARRAY] and (p.type != TYPE_DICTIONARY or with_directories):
			out[StringName(p.name)] = r.get(p.name)
	return out


static func _pack_types(types: Dictionary, more: Callable) -> Array:
	var out := []
	for key: String in types:
		var e := { key = key, name = types[key].name }
		if not key.begins_with(ADDON) or key.contains("::"):
			e.values = _values(types[key])
			e.asset = types[key].get_meta(&"asset", {}) # What terrain_assets.cfg determines.
			e.merge(more.call(types[key]))
		out.append(e)
	return out


static func _pack_appearance(source: TerrainAppearance, store: Store = null) -> Dictionary:
	var a := source if source else TerrainAppearance.new()
	var indices := range(TerrainAppearance.IS_FIXED).filter(func(i: int) -> bool: return a.read(i, &"texture_image") != null)
	for dist: Array in [[TerrainAppearance.IS_FIXED, a.custom_items], [TerrainAppearance.SLOPE, a.custom_slopes], [TerrainAppearance.SLOPE_REPLACEMENT, a.slope_replacement], [TerrainAppearance.CURB + TerrainAppearance.CURB_FIXED, a.custom_curbs]]:
		for i in dist[1].size():
			if dist[1][i]:
				indices.append(dist[0] + i)
	var open: Array[Texture2D] = []
	for i: int in indices:
		var t: Texture2D = a.read(i, &"texture_image")
		if t and t not in open and not (store and store.has_packed(t, GROUND_KIND) and store.has_packed(t, "small")):
			open.append(t)
	var packed := _pack_ahead(open)
	var textures := {}
	for i: int in indices:
		textures[i] = _pack_ground(a, i, packed, store)
	return { values = _values(a), grounds = textures }


## Packs ground textures: texture -> [bytes, bytes of the small image]. The processor cores share the work, a few images at a time
## because of the memory.
static func _pack_ahead(textures: Array[Texture2D]) -> Dictionary:
	const AT_ONCE := 16
	var out := {}
	for first in range(0, textures.size(), AT_ONCE):
		var part := textures.slice(first, first + AT_ONCE)
		var images := part.map(TerrainWorld.Relief.pixels_of)
		var results := []
		results.resize(part.size())
		var task := WorkerThreadPool.add_group_task(func(i: int) -> void:
			results[i] = [_pack_image(images[i], GROUND_RIM), _pack_image(Preview.small(images[i], SMALL_RIM), SMALL_RIM)], part.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(task)
		for i in part.size():
			out[part[i]] = results[i]
	return out


## A ground with a custom texture. The finished relief comes along, otherwise the tablet would have to calculate it.
static func _pack_ground(a: TerrainAppearance, index: int, packed: Dictionary, store: Store = null) -> Dictionary:
	var texture_image: Texture2D = a.read(index, &"texture_image")
	var out := { image = "" if store else PackedByteArray() }
	if texture_image:
		out.size = texture_image.get_size() * minf(GROUND_RIM / maxf(texture_image.get_width(), texture_image.get_height()), 1.0)
		var kinds := { image = GROUND_KIND, small = "small" }
		for k in 2:
			var part: String = kinds.keys()[k]
			out[part] = store.once(texture_image, kinds[part], func() -> String: return store.put(packed[texture_image][k])) if store else packed[texture_image][k]
	if texture_image and texture_image.resource_path:
		out.name = texture_image.resource_path.get_file()
	if a.custom_entry(index):
		out.values = _values(a.custom_entry(index))
	if store and (index >= TerrainAppearance.SLOPE or a.relief_data.has(index) or index in TerrainWorld.ready_surfaces(a)): # The app keeps it, so calculating a missing one here is worthwhile.
		var relief: String = store.once(texture_image, "relief%d|%s|%s" % [index, a.read(index, &"normal_image"), a.read(index, &"height_image")], func() -> String: return store.put(TerrainWorld.pack_relief(a, index)))
		if relief:
			out.relief = relief
	elif a.relief_data.has(index):
		out.relief = a.relief_data[index][1]
	return out


static func _pack_images(textures: Array[Texture2D], rim: int, store: Store = null) -> Array:
	if store:
		return textures.map(func(t: Texture2D) -> String: return store.put_image(t, rim))
	return textures.map(func(t: Texture2D) -> PackedByteArray: return _pack_image(t.get_image() if t else null, rim))


static func _pack_image(source: Image, rim: int, lossless := false) -> PackedByteArray:
	if source == null or source.is_empty():
		return PackedByteArray()
	var image := source.duplicate() as Image
	if image.is_compressed() and image.decompress() != OK:
		return PackedByteArray()
	image.clear_mipmaps()
	var alpha := image.detect_alpha() != Image.ALPHA_NONE
	image.convert(Image.FORMAT_RGBA8 if alpha else Image.FORMAT_RGB8)
	var factor := rim / float(maxi(image.get_width(), image.get_height()))
	if factor < 1.0:
		image.resize(maxi(roundi(image.get_width() * factor), 1), maxi(roundi(image.get_height() * factor), 1), Image.INTERPOLATE_LANCZOS)
	return image.save_webp_to_buffer(not lossless, 0.88)


## With a store the checksums of the models, otherwise their boxes.
static func _models(t: TerrainWorld, scenes: Array[PackedScene], store: Store) -> Array:
	if store == null:
		return _boxes(t, scenes)
	var out := []
	for scene in scenes:
		var name_ := store.put_model(scene) if scene else ""
		if name_:
			out.append(name_)
		else:
			out.append_array(_boxes(t, [scene] as Array[PackedScene]))
	return out


## For each model its extent and color.
static func _boxes(t: TerrainWorld, scenes: Array[PackedScene]) -> Array:
	var out := []
	for scene in scenes:
		if scene == null:
			continue
		var template := t._objects.get_template(scene)
		var color := BOX_COLOR
		for mesh: Mesh in template.meshes:
			for i in mesh.get_surface_count():
				var m := mesh.surface_get_material(i) as BaseMaterial3D
				if m and m.albedo_texture == null and color == BOX_COLOR:
					color = Color(m.albedo_color, 1.0)
		out.append([template.bounds, color])
	return out

#endregion

#region Unpack on the web

## Returns { error } or additionally { maps, shapes, types, foliage_types, decal_types, directory, hidden }. Per map
## { name, map, pos, state, grid, shader, data, appearance }. In the app, "part" returns the content for a checksum.
static func unpack(bytes: PackedByteArray, part := Callable()) -> Dictionary:
	var p := _read(bytes)
	if p.error:
		return p
	if not part.is_valid() and p.get("contents") is Dictionary:
		var contents: Dictionary = p.contents
		part = func(name_: String) -> PackedByteArray: return contents.get(name_, PackedByteArray())
	var textures := _built # The same image is often used in many models.
	var texture_image := func(value: Variant) -> Texture2D:
		if not value is String:
			return _texture_of(value)
		if not textures.has(value):
			textures[value] = _texture_of(part.call(value)) if value and part.is_valid() else null
		return textures[value]
	var models := func(list: Array) -> Array[PackedScene]:
		var out: Array[PackedScene] = []
		for e: Variant in list:
			if e is String:
				if not _built.has(e) and part.is_valid():
					_built[e] = Store.build_model(part.call(e), texture_image)
				if _built.get(e):
					out.append(_built[e])
			else:
				out.append_array(_build_boxes([e]))
		return out
	var images := func(list: Array) -> Array[Texture2D]:
		var out: Array[Texture2D] = []
		out.assign(list.map(texture_image))
		return out
	var lists: Array[Dictionary] = [{}, {}, {}, {}]
	for e: Dictionary in p.types:
		lists[0][e.key] = _build_type(e, TerrainObjectType, func(type: TerrainObjectType) -> void:
			type.scenes = models.call(e.boxes)
			var image := _image_from(e.preview)
			if image:
				type.set_meta(&"preview_image", image))
	for e: Dictionary in p.foliage_types:
		lists[1][e.key] = _build_type(e, TerrainFoliageType, func(type: TerrainFoliageType) -> void:
			type.models = models.call(e.boxes)
			type.images = images.call(e.images))
	for e: Dictionary in p.decal_types:
		lists[2][e.key] = _build_type(e, TerrainDecalType, func(type: TerrainDecalType) -> void: type.images = images.call(e.images))
	for e: Dictionary in p.grass_types:
		lists[3][e.key] = _build_type(e, TerrainGrassType, func(type: TerrainGrassType) -> void:
			type.models = models.call(e.boxes)
			type.images = images.call(e.images)
			var image := _image_from(e.preview)
			if image:
				type.set_meta(&"preview_image", image))
	var appearance := []
	for i in p.appearance.size():
		appearance.append(_build_appearance(p.appearance[i], i, part))
	var maps: Array[Dictionary] = []
	for e: Dictionary in p.maps:
		var map := _build_map(e.content, lists)
		if map.error:
			return map
		maps.append({ name = e.name, map = e.map, pos = e.pos, state = e.state, grid = e.grid, shader = e.shader, data = map.data, appearance = appearance[e.appearance] })
	var shapes := {}
	for key: String in p.shapes:
		var image := _image_from(p.shapes[key])
		if image:
			shapes[key] = image
	var out := { error = "", maps = maps, shapes = shapes }
	for i in LISTS.size():
		out[LISTS[i]] = lists[i].values().filter(func(type: Resource) -> bool: return type != null)
	out.directory = lists
	out.hidden = p.get("hidden", PackedStringArray())
	out.objects = p.get("objects", [])
	out.connectors = p.get("connectors", [])
	for o: Variant in out.objects: # With their models only if the app asked for them.
		if o is Dictionary and o.get("model") is String and o.model:
			var built: Array[PackedScene] = models.call([o.model])
			if built:
				o.scene = built[0]
	return out


static func _build_type(e: Dictionary, class_type: Script, more: Callable) -> Resource:
	if not e.has("values"):
		return load(e.key) if ResourceLoader.exists(e.key) else null
	var type: Resource = class_type.new()
	for what: StringName in e.values:
		type.set(what, e.values[what])
	more.call(type)
	type.set_meta(&"key", e.key)
	if e.asset:
		type.set_meta(&"asset", e.asset)
	return type


static func _build_boxes(boxes: Array) -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for b: Array in boxes:
		var bounds: AABB = b[0]
		var root_node := Node3D.new()
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		(m.mesh as BoxMesh).size = bounds.size.max(Vector3.ONE * 0.02)
		m.position = bounds.get_center()
		var material := StandardMaterial3D.new()
		material.albedo_color = b[1]
		material.roughness = 0.9
		(m.mesh as BoxMesh).material = material
		root_node.add_child(m)
		m.owner = root_node
		var scene := PackedScene.new()
		scene.pack(root_node)
		root_node.free()
		out.append(scene)
	return out


static func _image_from(bytes: PackedByteArray) -> Image:
	var image := Image.new()
	return image if bytes and image.load_webp_from_buffer(bytes) == OK else null


static func _texture_of(bytes: PackedByteArray) -> Texture2D:
	var image := _image_from(bytes)
	if image == null:
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## A ground texture that stays packed until something needs its pixels, see pixels_of() in terrain_relief.gd. The ground shader reads its
## own stacks, and with dozens of surfaces the originals would fill the memory of a tablet.
static func _sleeping_texture(e: Dictionary, bytes: PackedByteArray, small: PackedByteArray) -> Texture2D:
	if bytes.is_empty():
		return null
	var t := PlaceholderTexture2D.new()
	t.size = e.get("size", Vector2.ONE * GROUND_RIM)
	t.set_meta(&"packed", bytes)
	var image := _image_from(small)
	if image:
		t.set_meta(&"small", image)
	return t


static func _build_appearance(p: Dictionary, which: int, part: Callable) -> TerrainAppearance:
	var a := TerrainAppearance.new()
	for what: StringName in p.values:
		a.set(what, p.values[what])
	for index: int in p.grounds:
		var e: Dictionary = p.grounds[index]
		# Always a separate one, because the relief is about to be tied to its name.
		var texture_image: Texture2D
		if e.image is String:
			var key := "%s|%d|%d" % [e.image, which, index]
			if not _built.has(key) and e.image and part.is_valid():
				_built[key] = _sleeping_texture(e, part.call(e.image), part.call(e.small) if e.get("small", "") else PackedByteArray())
			texture_image = _built.get(key)
		else:
			texture_image = _sleeping_texture(e, e.image, e.get("small", PackedByteArray()))
		if texture_image:
			texture_image.resource_name = e.get("name", "")
		if e.has("values"):
			var type := TerrainGroundType.new()
			for what: StringName in e.values:
				type.set(what, e.values[what])
			type.texture_image = texture_image
			if index >= TerrainAppearance.SLOPE_REPLACEMENT and index < TerrainAppearance.CURB:
				var list := a.slope_replacement.duplicate()
				list.resize(maxi(list.size(), index - TerrainAppearance.SLOPE_REPLACEMENT + 1))
				list[index - TerrainAppearance.SLOPE_REPLACEMENT] = type
				a.slope_replacement = list
			else:
				a.set_custom(index, type)
		else:
			a.assign(index, &"texture_image", texture_image)
		if texture_image and e.has("relief"):
			# Under this name, terrain_world.gd finds the relief that was sent along.
			texture_image.take_over_path(UNPACKED + "%d/ground_%d" % [which, index])
			a.relief_data[index] = [texture_image.resource_path + "|||", part.call(e.relief) if e.relief is String else e.relief]
	return a

#endregion

#region Web -> Godot

## The changed maps for the way back, each { data, map, state, replaced }. "replaced" means that a completely different
## map was opened on the web. A new map also has "next_to" and "side". "settings" are changed properties of the TerrainWorld. "objects"
## are the moved ones, each { id, previous, pose }, "edits" comes from terrain_edits.gd.
static func pack_response(maps: Array[Dictionary], objects := [], edits := {}) -> PackedByteArray:
	return _write({ protocol = PROTOCOL, objects = objects, edits = edits, maps = maps.map(func(k: Dictionary) -> Dictionary:
		return { map = k.map, state = k.state, replaced = k.replaced, next_to = k.get("next_to", ""), side = k.get("side", 0), settings = k.get("settings", {}), content = _read_map(k.data) }) })


## Reads the way back. "types" is the directory from all_types() or unpack(), types only come from there. New ones are added.
## Returns { error } or additionally { maps, objects, edits }, per map { map, state, replaced, next_to, side, settings, data }.
static func read_response(bytes: PackedByteArray, types: Array[Dictionary]) -> Dictionary:
	var p := _read(bytes)
	if p.error:
		return p
	var broken := { error = "The map arrived damaged." }
	var objects: Variant = p.get("objects", [])
	if not p.get("maps") is Array or not objects is Array or p.maps.size() > MAX_COUNT or objects.size() > Scene.MAX_COUNT or not p.get("edits") is Dictionary:
		return broken
	if p.maps.is_empty() and objects.is_empty() and p.edits.is_empty():
		return broken
	for o: Variant in objects:
		if not (o is Dictionary and o.get("id") is String and o.get("previous") is Transform3D and o.get("pose") is Transform3D and o.previous.is_finite() and o.pose.is_finite() and absf(o.pose.basis.determinant()) > 0.000001):
			return broken
	if p.edits:
		var error := Edits.check(p.edits, types)
		if error:
			return { error = error }
	var maps: Array[Dictionary] = []
	for e: Variant in p.maps:
		if not (e is Dictionary and e.get("map") is String and e.get("state") is String and e.get("replaced") is bool and e.get("next_to") is String and e.get("side") is int and e.side in range(4) and e.get("settings") is Dictionary and e.get("content") is Dictionary):
			return broken
		if maps.any(func(k: Dictionary) -> bool: return k.map == e.map):
			return broken
		if not e.settings.keys().all(func(what: Variant) -> bool: return what in SETTINGS and e.settings[what] in SETTINGS[what]):
			return broken
		var map := _build_map(e.content, types)
		if map.error:
			return map
		maps.append({ map = e.map, state = e.state, replaced = e.replaced, next_to = e.next_to, side = e.side, settings = e.settings, data = map.data })
	return { error = "", maps = maps, objects = objects, edits = p.edits }


## Puts other types in the place of these: type -> its replacement.
static func replace_types(d: TerrainData, replaced: Dictionary) -> void:
	for list in LISTS:
		var types: Array = d.get(list)
		for i in types.size():
			types[i] = replaced.get(types[i], types[i])
	for l in d.lines:
		l.type = replaced.get(l.type, l.type)


static func _build_map(content: Dictionary, types: Array[Dictionary]) -> Dictionary:
	var broken := { error = "The map arrived damaged." }
	var d := TerrainData.new()
	for field in FIELDS:
		var value: Variant = content.get(field)
		if typeof(value) != typeof(d.get(field)):
			return broken
		if value is Array:
			var part := TYPE_PACKED_BYTE_ARRAY if field == &"foliage" else TYPE_PACKED_FLOAT32_ARRAY
			if not (value as Array).all(func(w: Variant) -> bool: return typeof(w) == part):
				return broken
			(d.get(field) as Array).assign(value)
		else:
			d.set(field, value)
	for i in LISTS.size():
		var list: Variant = content.get(LISTS[i])
		if not list is PackedStringArray:
			return broken
		for key: String in list:
			if key and types[i].get(key) == null:
				return { error = "“%s” does not exist here." % key.get_file() }
			(d.get(LISTS[i]) as Array).append(types[i].get(key) if key else null)
	if not content.get(&"lines") is Array:
		return broken
	for values: Variant in content[&"lines"]:
		var l := TerrainLine.new()
		if not values is Dictionary:
			return broken
		for what: Variant in values:
			if what is StringName and what == &"type" and values[what] is String:
				l.type = types[0].get(values[what])
				continue
			if not what is StringName or l.get(what) == null or typeof(l.get(what)) != typeof(values[what]) or what in [&"script", &"resource_path"]:
				return broken
			l.set(what, values[what])
		if not l.kind in TerrainLine.Kind.values() or l.objects.size() % TerrainData.STEP_SIZE:
			return broken
		if l.kind == TerrainLine.Kind.ROW and (l.type == null or l.objects.is_empty() or l.points.size() < 2 or not l.settings.get(&"spacing") is float):
			continue # It is recreated from the placed parts, see terrain_lines.gd.
		d.lines.append(l)
	return { error = "", data = d } if _fits(d) else broken


## Are all lengths correct? Otherwise something would access out of range later while painting.
static func _fits(d: TerrainData) -> bool:
	if d.revision != TerrainData.REVISION or not d.size in TerrainData.SIZES or not d.is_valid():
		return false
	var n := d.points() * d.points()
	for field: Variant in [d.water_target, d.water_kind, d.current_x, d.current_z]:
		if field.size() != n and not field.is_empty():
			return false
	for field in d.foliage:
		if field.size() != n:
			return false
	for list in d.objects:
		if list.size() % TerrainData.STEP_SIZE:
			return false
	for list in d.decal:
		if list.size() % TerrainData.DECAL_STEP:
			return false
	for height in d.heights:
		if not is_finite(height):
			return false
	return d.falls.size() % 4 == 0

#endregion

#region Envelope

static func _write(content: Dictionary) -> PackedByteArray:
	var raw := var_to_bytes(content)
	var out := IDENT.to_ascii_buffer()
	out.append(PROTOCOL)
	out.resize(8)
	out.encode_u32(4, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out


static func _read(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 12 or bytes.slice(0, 3).get_string_from_ascii() != IDENT:
		return { error = "The data is not a map." }
	if bytes[3] != PROTOCOL:
		return { error = "Tablet and add-on have different versions. Reload the page and start it again in Godot; in the app you need an update." }
	var length_m := bytes.decode_u32(4)
	if length_m > MAX_UNPACKED:
		return { error = "The map is unexpectedly large." }
	var raw := bytes.slice(8).decompress(length_m, FileAccess.COMPRESSION_ZSTD)
	var p: Variant = bytes_to_var(raw) if raw.size() == length_m else null
	if not p is Dictionary:
		return { error = "The map arrived incomplete." }
	p.error = ""
	return p

#endregion
