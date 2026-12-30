@tool
extends RefCounted
## Changes to types and textures that are made on the tablet: remembers them there, packs them and applies them in Godot.
##
## Only numbers, texts, images and GLB models travel. Finished resources never do: those could contain scripts that the editor would
## run. A file is { name, bytes }.

const Package := preload("terrain_package.gd")
static var CLASSES: Array[Script] = [TerrainObjectType, TerrainFoliageType, TerrainDecalType, TerrainGrassType] ## In the order of Package.LISTS.
const FOLDERS: Array[String] = [TerrainObjectType.CUSTOM_ITEMS, TerrainFoliageType.CUSTOM_ITEMS, TerrainDecalType.CUSTOM_ITEMS, TerrainGrassType.CUSTOM_GRASS]
const FIELDS: Array[StringName] = [&"scenes", &"models", &"images"] ## What a type consists of.
const TEXTURES: Array[StringName] = [&"texture_image", &"normal_image", &"height_image"]
const EXTENSIONS: Array[String] = ["png", "jpg", "jpeg", "webp", "glb"]
const NEW := "new:" ## A type or map that Godot does not know yet starts with this.
const MAX_FILE := 48 * 1024 * 1024

## Type or appearance -> { property or [ground, property]: true }.
var _changed := {}
var _changed_since := {} ## The same, since they were last sent.
var _files := {} ## Type -> { field: what Godot has there }.
var _files_sent := {}


#region On the tablet

## Before the first change to a type.
func keep_files(type: Resource) -> Resource:
	if type and not _files.has(type) and not Package.key_of(type).begins_with(NEW):
		_files[type] = _files_of(type)
	return type


static func _files_of(type: Resource) -> Dictionary:
	var out := {}
	for field in FIELDS:
		if field in type:
			out[field] = type.get(field).duplicate()
	return out


func remember(what: Resource, property: Variant) -> void:
	for list: Dictionary in [_changed, _changed_since]:
		list.get_or_add(what, {})[property] = true


func is_empty() -> bool:
	return _changed.is_empty()


func clear() -> void:
	_changed.clear()
	_changed_since.clear()
	_files.clear()


## Everything that is packed now is on its way.
func mark_sent() -> void:
	_changed_since.clear()
	_files_sent.clear()
	for what: Resource in _changed:
		if not what is TerrainAppearance:
			_files_sent[what] = _files_of(what)


## "map_of" gives a map that uses this appearance.
func pack(map_of: Callable) -> Dictionary:
	var out := { types = [], grounds = [] }
	for what: Resource in _changed:
		if what is TerrainAppearance:
			var list := []
			for property: Variant in _changed[what]:
				var e := _pack_ground(what, property)
				if e:
					list.append(e)
			out.grounds.append({ map = map_of.call(what), changes = list })
			continue
		var is_new := Package.key_of(what).begins_with(NEW)
		var values := Package._values(what)
		var files := {}
		for property: StringName in values.keys():
			if not is_new and not _changed[what].has(property):
				values.erase(property)
		for field in FIELDS:
			if field in what and (is_new or _changed[what].has(field)):
				files[field] = what.get(field).map(func(r: Resource) -> Variant: return _pack_file(r) if r.has_meta(&"bytes") else _files.get(what, {}).get(field, []).find(r))
		values.erase(&"preview") # It names a file in the project.
		out.types.append({ list = CLASSES.find(what.get_script()), key = Package.key_of(what), name = what.name, values = values, files = files,
				preview = _pack_image(what.get_meta(&"preview_image", null)) if is_new or _changed[what].has(&"preview") else null })
	return out


## The other way round after a restart: "content" has been applied and still has to get to Godot. Returns the new types.
func resume(content: Dictionary, types: Array[Dictionary], appearance_of: Callable) -> Array[Resource]:
	var out: Array[Resource] = []
	for e: Dictionary in content.types:
		var type: Resource = types[e.list][e.key]
		type.set_meta(&"key", e.key)
		if e.key.begins_with(NEW):
			out.append(type)
		for property: StringName in e.values.keys() + e.files.keys() + ([&"preview"] if e.preview else []):
			remember(type, property)
	for e: Dictionary in content.grounds:
		for change: Array in e.changes:
			remember(appearance_of.call(e.map), change[0] if change.size() == 2 else [change[0], change[1]])
	return out


static func _pack_file(r: Resource) -> Dictionary:
	return { name = r.resource_name, bytes = r.get_meta(&"bytes") }


static func _pack_image(image: Image) -> Variant:
	return { name = "preview.png", bytes = image.save_png_to_buffer() } if image else null


## One change to an appearance: [property, value] or [ground, property, value]. Empty if Godot already has it.
static func _pack_ground(a: TerrainAppearance, property: Variant) -> Array:
	if not property is Array:
		return [property, a.get(property)]
	if property[1] == &"type":
		var t := a.custom_entry(property[0])
		if t == null:
			return [property[0], property[1], null]
		var files := {}
		for what in TEXTURES:
			if t.get(what) and t.get(what).has_meta(&"bytes"):
				files[what] = _pack_file(t.get(what))
		return [property[0], property[1], { values = Package._values(t), files = files }]
	var value: Variant = a.read(property[0], property[1])
	if value is Resource:
		if not value.has_meta(&"bytes"):
			return []
		value = _pack_file(value)
	return [property[0], property[1], value]


## Everything that was last packed has arrived in Godot. "renamed": key here -> key there.
func confirm(renamed: Dictionary) -> void:
	for what: Resource in _changed:
		if not what is TerrainAppearance and renamed.has(Package.key_of(what)):
			what.set_meta(&"key", renamed[Package.key_of(what)])
	_changed = _changed_since.duplicate(true)
	_files.merge(_files_sent, true)

#endregion

#region In Godot, and on the tablet after a restart

## Checks what has arrived. Adds new types to "types", see Package.all_types(). They are still empty. Returns an error or "".
static func check(content: Variant, types: Array[Dictionary]) -> String:
	const BROKEN := "The changes to the types arrived damaged."
	if not content is Dictionary or not content.get("types") is Array or not content.get("grounds") is Array:
		return BROKEN
	for e: Variant in content.types:
		if not e is Dictionary or not e.get("list") is int or not e.list in range(CLASSES.size()) or not e.get("key") is String or not e.get("name") is String or not e.get("values") is Dictionary or not e.get("files") is Dictionary or not (e.get("preview") == null or _is_file(e.preview)):
			return BROKEN
		if e.key.begins_with(NEW):
			types[e.list][e.key] = CLASSES[e.list].new()
			types[e.list][e.key].set_meta(&"key", e.key)
		var type: Resource = types[e.list].get(e.key)
		if type == null:
			return "“%s” does not exist here." % e.key.get_file()
		if not _fits(type, e.values):
			return BROKEN
		for field: Variant in e.files:
			if not field is StringName or not field in FIELDS or not field in type or not e.files[field] is Array or not e.files[field].all(func(f: Variant) -> bool: return f is int or _is_file(f)):
				return BROKEN
	for e: Variant in content.grounds:
		if not e is Dictionary or not e.get("map") is String or not e.get("changes") is Array:
			return BROKEN
		for change: Variant in e.changes:
			if not change is Array or not (change.size() == 2 and change[0] is StringName and _fits(TerrainAppearance.new(), { change[0]: change[1] }) or change.size() == 3 and _is_ground(change)):
				return BROKEN
	return ""


static func _is_file(f: Variant) -> bool:
	return f is Dictionary and f.get("name") is String and f.get("bytes") is PackedByteArray and f.bytes.size() <= MAX_FILE and f.name.get_extension().to_lower() in EXTENSIONS


## Are these properties of the resource with the right kind of value? Only plain ones, no resources and no script.
static func _fits(r: Resource, values: Dictionary) -> bool:
	var there := Package._values(r)
	return values.keys().all(func(what: Variant) -> bool: return there.has(what) and typeof(there[what]) == typeof(values[what]) and what != &"preview" and (not values[what] is float or is_finite(values[what])))


static func _is_ground(change: Array) -> bool:
	var i: Variant = change[0]
	var value: Variant = change[2]
	var is_curb: bool = i is int and i in range(TerrainAppearance.CURB + TerrainAppearance.CURB_FIXED, TerrainAppearance.CURB + TerrainAppearance.CURB_FIXED + TerrainAppearance.CURB_MAX)
	if not i is int or not change[1] is StringName or not (is_curb or i in range(TerrainAppearance.IS_FIXED + TerrainAppearance.CUSTOM_MAX) or i in range(TerrainAppearance.SLOPE, TerrainAppearance.SLOPE + TerrainAppearance.SLOPE_MAX) or i in range(TerrainAppearance.SLOPE_REPLACEMENT, TerrainAppearance.SLOPE_REPLACEMENT + TerrainAppearance.SLOPE_KINDS.size())):
		return false
	match change[1]:
		&"type": return (is_curb or i >= TerrainAppearance.IS_FIXED and i < TerrainAppearance.SLOPE_REPLACEMENT) and (value == null or value is Dictionary and value.get("values") is Dictionary and _fits(TerrainGroundType.new(), value.values) and value.get("files") is Dictionary and value.files.keys().all(func(what: Variant) -> bool: return what in TEXTURES and _is_file(value.files[what])))
		&"texture_image", &"normal_image", &"height_image": return value == null or _is_file(value)
		&"default_slope": return value is int and value in range(TerrainAppearance.SLOPE_FIXED + TerrainAppearance.SLOPE_MAX)
	return _fits(TerrainGroundType.new(), { change[1]: value })


## Turns the checked content into steps [redo, undo] that still have to be called. "make" turns a file into a resource, "own" and
## "store" are the ones from terrain_options.gd, "appearance_of" returns the appearance of a map. Returns { steps, replaced }:
## "replaced" are types that another resource has taken the place of, "renamed" the same as keys.
static func prepare(content: Dictionary, types: Array[Dictionary], make: Callable, own: Callable, store: Callable, save: Callable, appearance_of: Callable) -> Dictionary:
	var out := { steps = [], replaced = {}, renamed = {} }
	for e: Dictionary in content.types:
		var before: Resource = types[e.list][e.key]
		var is_new: bool = e.key.begins_with(NEW)
		var type: Resource = before if is_new else own.call(before)
		var after := {}
		for what: StringName in e.values:
			after[what] = e.values[what]
		for field: StringName in e.files:
			var list: Array = type.get(field).duplicate()
			list.assign(e.files[field].map(func(f: Variant) -> Resource: return make.call(f) if f is Dictionary else before.get(field)[f] if f >= 0 and f < before.get(field).size() else null).filter(func(r: Resource) -> bool: return r != null))
			after[field] = list
		if e.preview:
			var image: Resource = make.call({ name = "%s_preview.png" % e.name.validate_filename(), bytes = e.preview.bytes })
			if image and image.resource_path:
				after[&"preview"] = image.resource_path
			elif image:
				type.set_meta(&"preview_image", (image as Texture2D).get_image())
		if is_new:
			type.remove_meta(&"key")
			_set_all(type, after)
			type = store.call(type, FOLDERS[e.list], Package.Import.ident_of(e.name))
		else:
			var here := {}
			for what: StringName in after:
				here[what] = type.get(what)
			var assign := func(values: Dictionary) -> void:
				_set_all(type, values)
				save.call(type, &"")
			out.steps.append([assign.bind(after), assign.bind(here)])
		if type and type != before:
			out.replaced[before] = type
		if type and Package.key_of(type) != e.key:
			out.renamed[e.key] = Package.key_of(type)
	for e: Dictionary in content.grounds:
		var a: TerrainAppearance = appearance_of.call(e.map)
		if a == null:
			continue
		for change: Array in e.changes:
			if change.size() == 2:
				out.steps.append([_set_appearance.bind(a, change[0], change[1]), _set_appearance.bind(a, change[0], a.get(change[0]))])
			elif change[1] != &"type":
				var value: Variant = make.call(change[2]) if change[2] is Dictionary else change[2]
				out.steps.append([a.assign.bind(change[0], change[1], value), a.assign.bind(change[0], change[1], a.read(change[0], change[1]))])
			else:
				var t: TerrainGroundType = null
				if change[2]:
					t = TerrainGroundType.new()
					var old := a.custom_entry(change[0])
					for what in TEXTURES:
						t.set(what, make.call(change[2].files[what]) if change[2].files.has(what) else old.get(what) if old else null)
					_set_all(t, change[2].values)
				out.steps.append([a.set_custom.bind(change[0], t), a.set_custom.bind(change[0], a.custom_entry(change[0]))])
	return out


static func _set_all(r: Resource, values: Dictionary) -> void:
	for what: StringName in values:
		r.set(what, values[what])


static func _set_appearance(a: TerrainAppearance, what: StringName, value: Variant) -> void:
	a.set(what, value)
	a.modified = true


## Builds a file without saving it. null if it cannot be read.
static func file_from(f: Dictionary) -> Resource:
	var out: Resource
	if f.name.get_extension().to_lower() == "glb":
		out = _model_from(f.bytes)
	else:
		var image := image_from(f.bytes)
		if image:
			image.generate_mipmaps()
			out = ImageTexture.create_from_image(image)
	if out:
		out.resource_name = f.name
		out.set_meta(&"bytes", f.bytes)
	return out


## The first bytes tell which format it really is.
static func image_from(bytes: PackedByteArray) -> Image:
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	if bytes.size() > 12:
		if bytes[0] == 0x89:
			error = image.load_png_from_buffer(bytes)
		elif bytes[0] == 0xFF:
			error = image.load_jpg_from_buffer(bytes)
		elif bytes.slice(0, 4).get_string_from_ascii() == "RIFF":
			error = image.load_webp_from_buffer(bytes)
	return image if error == OK and not image.is_empty() else null


static func _model_from(bytes: PackedByteArray) -> PackedScene:
	if bytes.size() < 12 or bytes.slice(0, 4).get_string_from_ascii() != "glTF":
		return null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_buffer(bytes, "", state) != OK:
		return null
	var root_node := document.generate_scene(state)
	if root_node == null:
		return null
	for n in root_node.find_children("*", "", true, false):
		n.owner = root_node
	var out := PackedScene.new()
	var error := out.pack(root_node)
	root_node.free()
	return out if error == OK else null

#endregion
