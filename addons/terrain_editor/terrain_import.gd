@tool
extends RefCounted
## Turns the files in res://assets/terrain_editor into custom types. Which file becomes what is defined there in
## terrain_assets.cfg. For files without an entry, suggestion() suggests one.
##
## The cfg is never rewritten, only appended to, so that comments and order are kept. Each type is stored under
## its ID in res://terrain_objects. Maps refer to that and not to the files in the asset folder.

const Template := preload("terrain_template.gd")
const Preview := preload("terrain_preview.gd")
const Migration := preload("terrain_migration.gd")
const K := TerrainObjectType.Category

const FOLDER := "res://assets/terrain_editor"
const FILE := "terrain_assets.cfg"
const PREFIX := "asset_" ## The file names of types that come from here start like this.
const MODELS: Array[String] = ["glb", "gltf", "fbx", "blend", "tscn", "scn"]
const IMAGES: Array[String] = ["png", "jpg", "jpeg", "webp", "tga", "svg", "bmp", "exr", "hdr"]
const OBJECT_KINDS := { "jetty": K.JETTY, "bridge": K.BRIDGE, "wall": K.WALL, "tree": K.TREE, "bush": K.BUSH, "plant": K.PLANT, "object": K.OTHER }
const IGNORE := "ignore"
const BUNDLED := "included"

## Key in the cfg -> [property, kind of value]. A list after the colon names the allowed words in the
## order of the enum.
const OBJECT := {
	"name": [&"name", "text"], "models": [&"scenes", "models"], "preview": [&"preview", "file"],
	"spacing": [&"spacing", "amount"], "size": [&"scaling", "span"], "rotate": [&"random_rotation", "switch"], "offset": [&"offset", "amount"],
	"row": [&"kind", "row"], "long_axis": [&"long_axis", "choice:automatic,x,z"], "ends": [&"ends", "choice:automatic,straight,round"], "vertical": [&"vertical", "switch"],
	"location": [&"location", "choice:ground,slope_upright,slope_clinging"], "floats": [&"floats", "switch"], "spans": [&"spans", "switch"],
	"arch": [&"arch", "amount"], "view_distance": [&"view_distance", "amount"], "collision": [&"auto_collision", "switch"],
}
const FOLIAGE := {
	"name": [&"name", "text"], "models": [&"models", "models"], "images": [&"images", "images"], "density": [&"density", "amount"],
	"height": [&"image_height", "amount"], "size": [&"scaling", "span"], "color": [&"color", "color"], "color_variation": [&"color_variation", "amount"],
	"wind": [&"wind", "amount"], "bends": [&"bends_away", "switch"], "view_distance": [&"view_distance", "amount"], "shadow": [&"shadow", "switch"],
	"grows": [&"where", "choice:land,under_water"], "on_paths": [&"on_paths", "switch"], "on_sand": [&"on_sand", "switch"],
}
const GRASS := {
	"name": [&"name", "text"], "models": [&"models", "models"], "images": [&"images", "images"], "preview": [&"preview", "file"], "density": [&"density", "amount"],
	"height": [&"image_height", "amount"], "color": [&"color", "color"], "color_variation": [&"color_variation", "amount"], "wind": [&"wind", "amount"], "bends": [&"bends_away", "switch"],
}
const DECAL := {
	"name": [&"name", "text"], "images": [&"images", "images"], "normal_maps": [&"normal_images", "images"], "size": [&"size", "amount"],
	"varies": [&"size_varies", "amount"], "opacity": [&"opacity", "amount"], "color": [&"color", "color"], "rotate": [&"random_rotation", "switch"],
	"follows_stroke": [&"follows_stroke", "switch"], "spacing": [&"spacing", "amount"], "wet": [&"wet", "switch"], "view_distance": [&"view_distance", "amount"],
}
const GROUND := {
	"name": [&"name", "text"], "texture": [&"texture_image", "image"], "normal_map": [&"normal_image", "image"], "height_map": [&"height_image", "image"],
	"tile": [&"size", "amount"], "relief": [&"relief", "amount"], "color": [&"color", "color"], "frayed": [&"loose", "switch"], "curb": [&"curb", "switch"],
}
const MANDATORY := { "grass": ["models", "images"], "foliage": ["models", "images"], "decal": ["images"], "ground": ["texture"], "slope": ["texture"] } ## One of these is enough.

## How a suggestion recognizes the kind: start or end of a word in the name of the folder or file.
const WORDS_MODEL := {
	"foliage": ["foliage", "bewuchs"], "grass": ["gras", "graes", "grass", "weizen", "wheat", "getreide", "schilf", "reed", "halm"],
	"bridge": ["brueck", "bridge"], "jetty": ["steg", "pier", "dock", "jetty"],
	"wall": ["mauer", "wall", "zaun", "zaeun", "fence", "palisade", "gelaender"],
	"bush": ["busch", "buesch", "bush", "hecke", "hedge", "strauch", "straeuch", "shrub"],
	"tree": ["baum", "baeum", "tree", "eiche", "oak", "kiefer", "pine", "tanne", "fir", "birke", "birch", "palme", "palm", "buche", "weide"],
	"plant": ["blume", "flower", "farn", "fern", "pflanz", "plant", "ranke", "efeu", "ivy", "pilz", "mushroom"],
	"object": ["objekt", "object", "prop", "stein", "rock", "fels", "laterne", "lamp"],
}
const WORDS_IMAGE := {
	"decal": ["aufkleber", "decal", "sticker"], "grass": ["gras", "graes", "grass", "weizen", "wheat", "schilf", "reed", "halm"], "foliage": ["foliage", "bewuchs", "blume", "flower", "farn", "fern", "pflanz", "plant"],
	"slope": ["hang", "haeng", "fels", "cliff", "klippe"],
	"ground": ["boden", "boed", "ground", "floor", "strasse", "street", "road", "weg", "wege", "path", "belag", "pflaster", "textur", "texture"],
}

const HEAD := """; Custom assets for the Terrain Editor.
;
; Each entry starts with [kind/id]. The maps only remember the id: you may rename and move files as long as the new
; path is entered here. Please do not change the id itself afterwards.
; Kinds: jetty, bridge, wall, tree, bush, plant, object, grass, foliage, ground, slope, decal
; Paths are relative to this folder. * stands for any characters in the file name.
; What is written here applies. Anything missing gets a suitable default and can be set in the toolbar.
;
; [wall/castle_wall]
; name = "Castle wall"
; models = ["castle/wall_a.glb", "castle/wall_b.glb"]
; preview = "castle/wall.png"
;
; [ground/forest_path]
; texture = "ground/forest_path.png"
; tile = 2.0
;
; These files should never be suggested:
; [ignore]
; files = ["sources/*"]
;
; Remove included assets from the selection, all with true or individually by kind and name. Maps keep them:
; [included]
; hide = ["tree", "grass", "wall/fence"]
; keep = ["tree/broadleaf_tree"]
"""

static var orphaned := {} ## Paths of types whose entry is missing. Maps keep them, but they are no longer offered for selection.
## What [included] hides: paths of types, plus "ground/3" and "hang/2" for grounds and slope textures. Maps keep everything.
static var hidden := {}

var folder := FOLDER
var target_objects := TerrainObjectType.CUSTOM_ITEMS
var target_foliage := TerrainFoliageType.CUSTOM_ITEMS
var target_decal := TerrainDecalType.CUSTOM_ITEMS
var target_grass := TerrainGrassType.CUSTOM_GRASS
var target_appearance := TerrainAppearance.SHARED

var entries: Array[Dictionary] = [] ## { kind, ident, values, text_row }
var error := PackedStringArray()
var hints := PackedStringArray()
var newly_found := PackedStringArray() ## Files without an entry, paths relative to "folder".
var modified := PackedStringArray() ## Entries that just created a type or changed one.
var waiting := false ## Godot has not imported all files yet.
var ground_textures := PackedStringArray() ## Images of new grounds, they need mipmaps.

var _occupied := {} ## Files that appear in any entry.
var _ignored_items := PackedStringArray()
var _bundled: Array[Dictionary] = [] ## The [included] sections, usually one.
var _save: Callable


func cfg_path() -> String:
	return folder.path_join(FILE)


## Reads the cfg, creates types or brings them up to date and looks for new files. "save" is (resource, target) ->
## bool, an empty target means its current location.
func run(save: Callable) -> void:
	_save = save
	for list: PackedStringArray in [error, hints, modified, ground_textures]:
		list.clear()
	waiting = false
	read()
	var grounds: Array[Dictionary] = []
	for e in entries:
		if e.kind in ["ground", "slope"]:
			grounds.append(e)
		else:
			_create(e)
	if grounds:
		_create_grounds(grounds)
	_remember_orphans()
	_apply_hidden()
	search_new()
	var sorted := Array(error)
	sorted.sort_custom(func(a: String, b: String) -> bool: return _text_line_in(a) < _text_line_in(b))
	error = PackedStringArray(sorted)

#region Read cfg

## Older files use German words. They mean the same.
static func current(written: String) -> String:
	return Migration.WORDS.get(written, written)


## Splits the file into entries itself. This way a typo only makes one of them unusable, and the message can name it.
func read() -> void:
	entries.clear()
	_occupied.clear()
	_ignored_items.clear()
	_bundled.clear()
	if not FileAccess.file_exists(cfg_path()):
		return
	var head := RegEx.create_from_string("^\\s*\\[([^\\[\\]\"=,]+)\\]\\s*(;.*)?$")
	var text_lines := FileAccess.get_file_as_string(cfg_path()).replace("\r\n", "\n").split("\n")
	var pieces: Array[Dictionary] = []
	for i in text_lines.size():
		var hit := head.search(text_lines[i])
		if hit:
			pieces.append({ heading = hit.get_string(1).strip_edges(), text_row = i + 1, text = PackedStringArray() })
		elif pieces:
			pieces[-1].text.append(text_lines[i])
		elif text_lines[i].strip_edges() and not text_lines[i].strip_edges().begins_with(";"):
			error.append("Line %d: Only a comment may come before the first entry." % (i + 1))
	var there := {}
	for s in pieces:
		var values := _read_values(s)
		if current(s.heading) == IGNORE:
			var pattern: Variant = values.get("files", [])
			_ignored_items.append_array(PackedStringArray(Array(pattern).map(func(m: Variant) -> String: return str(m)) if pattern is Array or pattern is PackedStringArray else [str(pattern)]))
			continue
		if current(s.heading) == BUNDLED:
			_bundled.append({ heading = s.heading, text_row = s.text_row, values = values })
			continue
		var parts: PackedStringArray = s.heading.split("/")
		var kinds: Array = OBJECT_KINDS.keys() + MANDATORY.keys()
		if parts.size() != 2:
			_error(s, "The title must be [kind/id], for example [wall/castle_wall].")
			continue
		parts[0] = current(parts[0])
		if not parts[0] in kinds:
			_error(s, "There is no kind “%s”.%s" % [parts[0], _did_you_mean(parts[0], kinds)])
			continue
		if parts[1] != ident_of(parts[1]):
			_error(s, "The id may only contain lowercase letters, digits, - and _, for example “%s”." % ident_of(parts[1]))
			continue
		var where := "%s/%s" % ["object" if OBJECT_KINDS.has(parts[0]) else parts[0], parts[1]]
		if there.has(where):
			_error(s, "The id “%s” already exists in line %d." % [parts[1], there[where]])
			continue
		there[where] = s.text_row
		entries.append({ heading = s.heading, kind = parts[0], ident = parts[1], values = values, text_row = s.text_row, broken = s.has("broken") })


## The values of an entry. Its files count as taken even if something else is wrong.
func _read_values(s: Dictionary) -> Dictionary:
	var cfg := ConfigFile.new()
	var out := {}
	if cfg.parse("[x]\n" + "\n".join(s.text)) != OK:
		s.broken = true
		_error(s, "There is a syntax error here. Text belongs in quotation marks, lists in square brackets.")
		# What came before it has still been read. That is enough to avoid suggesting the files again.
	for key in cfg.get_section_keys("x") if cfg.has_section("x") else PackedStringArray():
		out[current(key)] = cfg.get_value("x", key)
	if current(s.heading) == BUNDLED:
		return out # These are names, not files.
	for value: Variant in out.values():
		for file: Variant in value if value is Array or value is PackedStringArray else [value]:
			if file is String:
				for path in _find(file, []):
					_occupied[path] = true
	return out


func _error(e: Dictionary, text: String) -> void:
	error.append("[%s], Line %d: %s" % [e.heading, e.text_row, text])


static func _text_line_in(text: String) -> int:
	return text.get_slice("Line ", 1).to_int()


static func _did_you_mean(word_text: String, possible: Array) -> String:
	var best := 0.4
	var out := ""
	for m: String in possible:
		for shape: String in [m, Migration.WORDS.find_key(m) if m in Migration.WORDS.values() else m]:
			if word_text.to_lower().similarity(shape) > best:
				best = word_text.to_lower().similarity(shape)
				out = " Did you mean “%s”?" % m
	return out


## All files for a path or pattern. An empty "extensions" allows any.
func _find(pattern: String, extensions: Array) -> PackedStringArray:
	var out := PackedStringArray()
	if pattern.is_empty():
		return out
	var full := pattern if pattern.contains("://") else folder.path_join(pattern)
	if not full.get_file().contains("*"):
		if FileAccess.file_exists(full) or ResourceLoader.exists(full):
			out.append(full)
		return out
	for file in DirAccess.get_files_at(full.get_base_dir()) if DirAccess.dir_exists_absolute(full.get_base_dir()) else PackedStringArray():
		var extension := file.get_extension().to_lower()
		if file.match(full.get_file()) and (extension in extensions if extensions else extension in MODELS + IMAGES):
			out.append(full.get_base_dir().path_join(file))
	out.sort()
	return out

#endregion

#region Check values

## Translates the values of an entry: { property: value }. Empty with "good" false if something is wrong.
func _translate(e: Dictionary, table: Dictionary, type: Resource) -> Dictionary:
	var out := {}
	if e.broken:
		return { good = false }
	var good := true
	var borders := {}
	for p in type.get_property_list():
		if p.hint == PROPERTY_HINT_RANGE:
			borders[p.name] = String(p.hint_string).split(",")
	for key: String in e.values:
		if not table.has(key):
			_error(e, "“%s” does not exist for this kind.%s" % [key, _did_you_mean(key, table.keys())])
			good = false
			continue
		var destination: StringName = table[key][0]
		var kind: String = table[key][1]
		var value: Variant = e.values[key]
		var fits := true
		match kind.get_slice(":", 0):
			"text":
				fits = value is String
				out[destination] = value
			"switch":
				fits = value is bool
				out[destination] = value
			"row":
				fits = value is bool
				out[destination] = TerrainObjectType.Kind.CHAIN if fits and value else TerrainObjectType.Kind.SINGLE
			"amount":
				fits = value is float or value is int
				if fits and borders.has(String(destination)) and not _in_borders(float(value), borders[String(destination)]):
					_error(e, "“%s” must be between %s and %s." % [key, borders[String(destination)][0], borders[String(destination)][1]])
					good = false
					continue
				out[destination] = float(value) if fits else 0.0
			"span":
				fits = value is Array and value.size() == 2 and value.all(func(w: Variant) -> bool: return (w is float or w is int) and w > 0.0)
				if fits:
					out[&"scale_min"] = float(minf(value[0], value[1]))
					out[&"scale_max"] = float(maxf(value[0], value[1]))
			"color":
				fits = value is Color or (value is String and Color.html_is_valid(value))
				if fits:
					out[destination] = value if value is Color else Color.html(value)
			"choice":
				var word_list := kind.get_slice(":", 1).split(",")
				fits = value is String and current(value) in word_list
				out[destination] = word_list.find(current(value)) if fits else 0
				if not fits:
					_error(e, "“%s” can only be %s." % [key, " or ".join(Array(word_list).map(func(w: String) -> String: return "\"%s\"" % w))])
					good = false
					continue
			"file":
				fits = value is String
				var there := _find(value, IMAGES + ["dds", "ktx"]) if fits else PackedStringArray()
				if fits and there.is_empty():
					_error(e, "The file “%s” does not exist." % value)
					good = false
					continue
				out[destination] = there[0] if there else ""
			"models", "images", "image":
				var list: Array = [value] if value is String else (Array(value) if value is Array or value is PackedStringArray else [])
				fits = not list.is_empty() and list.all(func(w: Variant) -> bool: return w is String) and (kind != "image" or list.size() == 1)
				if fits:
					var loaded: Variant = _load_up(e, list, MODELS if kind == "models" else IMAGES)
					if loaded == null:
						good = false
						continue
					out[destination] = loaded[0] if kind == "image" else loaded
		if not fits:
			var target_value: String = { "text": "text in quotation marks", "switch": "true or false", "row": "true or false", "amount": "a number", "span": "two numbers, for example [0.9, 1.2]", "color": "a color like \"#8fae5a\"", "file": "a path in quotation marks", "image": "a path in quotation marks" }.get(kind, "a list of paths, for example [\"folder/file.glb\"]")
			_error(e, "“%s” must be %s." % [key, target_value])
			good = false
	var required: Array = MANDATORY.get(e.kind, ["models"])
	if good and not required.any(func(n: String) -> bool: return e.values.has(n)):
		_error(e, "“%s” is missing." % "” or “".join(required))
		good = false
	return { good = good, values = out }


static func _in_borders(value: float, boundary: PackedStringArray) -> bool:
	return value >= boundary[0].to_float() - 0.0001 and (value <= boundary[1].to_float() + 0.0001 or boundary.has("or_greater"))


## Loads models or images. null if something is missing or Godot is not ready yet.
func _load_up(e: Dictionary, list: Array, extensions: Array) -> Variant:
	var scenes: Array[PackedScene] = []
	var images: Array[Texture2D] = []
	for pattern: String in list:
		var paths := _find(pattern, extensions)
		if paths.is_empty():
			_error(e, "The file “%s” does not exist." % pattern if not pattern.contains("*") else "No file matches “%s”." % pattern)
			return null
		for path in paths:
			if not ResourceLoader.exists(path):
				waiting = true # Godot is about to import them, then it continues.
				return null
			var r := load(path)
			if extensions == MODELS and r is PackedScene:
				scenes.append(r)
			elif extensions == IMAGES and r is Texture2D:
				images.append(r)
			else:
				_error(e, "“%s” is %s." % [path.get_file(), "not a 3D model" if extensions == MODELS else "not an image"])
				return null
	return scenes if extensions == MODELS else images

#endregion

#region Create types

func _target_of(e: Dictionary) -> String:
	return ({ "foliage": target_foliage, "decal": target_decal, "grass": target_grass }.get(e.kind, target_objects) as String).path_join(PREFIX + e.ident + ".tres")


func _create(e: Dictionary) -> void:
	var target := _target_of(e)
	var type: Resource = load(target) if ResourceLoader.exists(target) else null
	var create_new := type == null
	if create_new:
		type = { "foliage": TerrainFoliageType, "decal": TerrainDecalType, "grass": TerrainGrassType }.get(e.kind, TerrainObjectType).new()
	var table: Dictionary = { "foliage": FOLIAGE, "decal": DECAL, "grass": GRASS }.get(e.kind, OBJECT)
	var read_values := _translate(e, table, type)
	if not read_values.good:
		return
	var values: Dictionary = read_values.values
	var previous: Dictionary = type.get_meta(&"asset", {})
	if OBJECT_KINDS.has(e.kind):
		var scenes: Array[PackedScene] = values[&"scenes"]
		if create_new or scenes != type.scenes:
			for scene in scenes:
				var template := Template.new(scene)
				if template.meshes.is_empty():
					_error(e, "“%s” contains no visible model." % scene.resource_path.get_file())
					return
				for text in template.check(e.kind in ["jetty", "bridge", "wall"], e.kind in ["jetty", "bridge"], values.get(&"location", 0) != 0):
					hints.append("%s %s." % [scene.resource_path.get_file(), text])
		if create_new or previous.get("kind") != e.kind:
			# Only the first time. Otherwise nothing set in the toolbar would survive later on.
			var pattern := type_from(scenes, OBJECT_KINDS[e.kind], false, values.get(&"location", 0) != 0)
			for what: StringName in [&"category", &"kind", &"vertical", &"floats", &"spans", &"long_axis", &"spacing", &"auto_collision", &"view_distance", &"location"]:
				if not values.has(what):
					values[what] = pattern.get(what)
	if create_new and not values.has(&"name"):
		values[&"name"] = String(e.ident).capitalize()
	if not _assign(type, values, e) and not create_new:
		return
	if create_new:
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	if _save.call(type, target if create_new else ""):
		modified.append(e.heading)
	if (OBJECT_KINDS.has(e.kind) or e.kind == "grass") and Preview.path_of(type).is_empty():
		hints.append("[%s] has no preview image yet. Place one with the model's name next to it or enter “preview”." % e.heading)


## Only sets what differs. Returns whether there was anything.
static func _assign(type: Resource, values: Dictionary, e: Dictionary) -> bool:
	var differs := false
	for what: StringName in values:
		var now: Variant = type.get(what)
		if is_equal_approx(now, values[what]) if now is float else now == values[what]:
			continue
		type.set(what, values[what])
		differs = true
	var key := PackedStringArray(e.values.keys())
	var mark := { "kind": e.kind, "ident": e.ident, "key": key }
	if type.get_meta(&"asset", {}) != mark:
		type.set_meta(&"asset", mark)
		differs = true
	return differs


## Grounds and slope textures live in the shared appearance. Their number is stored in the maps, so each keeps its slot.
func _create_grounds(list: Array[Dictionary]) -> void:
	var create_new := not ResourceLoader.exists(target_appearance)
	var a: TerrainAppearance = TerrainAppearance.new() if create_new else load(target_appearance)
	var differs := false
	for e in list:
		var slot := -1
		var row := a.custom_items if e.kind == "ground" else a.custom_slopes
		var dist := TerrainAppearance.IS_FIXED if e.kind == "ground" else TerrainAppearance.SLOPE
		for i in row.size():
			if row[i] and row[i].get_meta(&"asset", {}).get("ident") == e.ident:
				slot = dist + i
		var type := a.custom_entry(slot) if slot >= 0 else TerrainGroundType.new()
		var read_values := _translate(e, GROUND, type)
		if not read_values.good:
			continue
		var values: Dictionary = read_values.values
		if slot >= 0:
			if _assign(type, values, e):
				a.emit_changed()
				differs = true
				modified.append(e.heading)
			continue
		slot = a.free_slot() if e.kind == "ground" else a.free_slope()
		if slot < 0:
			_error(e, "All %d slots are taken. First remove another one in the toolbar." % (TerrainAppearance.CUSTOM_MAX if e.kind == "ground" else TerrainAppearance.SLOPE_MAX))
			continue
		values.merge(companions_of(values[&"texture_image"].resource_path)) # Normal map and height map next to the texture.
		values.merge({ &"name": String(e.ident).capitalize() })
		if e.kind == "slope":
			values.merge({ &"size": 6.0 }) # Rock faces look better with large tiles.
		_assign(type, values, e)
		a.set_custom(slot, type)
		ground_textures.append(type.texture_image.resource_path)
		modified.append(e.heading)
		differs = true
	if differs:
		if create_new:
			DirAccess.make_dir_recursive_absolute(target_appearance.get_base_dir())
		_save.call(a, target_appearance if create_new else "")


## Types whose entry someone deleted. If the whole cfg is missing, everything stays, that is more likely an accident.
func _remember_orphans() -> void:
	orphaned.clear()
	if not FileAccess.file_exists(cfg_path()):
		return
	var there := {}
	for e in entries:
		there[_target_of(e)] = true
	for where: String in [target_objects, target_foliage, target_decal, target_grass]:
		for file in DirAccess.get_files_at(where) if DirAccess.dir_exists_absolute(where) else PackedStringArray():
			if file.begins_with(PREFIX) and file.get_extension() == "tres" and not there.has(where.path_join(file)):
				orphaned[where.path_join(file)] = true


## Reads [included]. "keep" always wins over "hide". If there is an error, the rest still applies.
func _apply_hidden() -> void:
	hidden.clear()
	if _bundled.is_empty():
		return
	var all := bundled_assets()
	for e in _bundled:
		for key: String in e.values:
			if key not in ["hide", "keep"]:
				_error(e, "“%s” does not exist here.%s" % [key, _did_you_mean(key, ["hide", "keep"])])
	for what: String in ["hide", "keep"]:
		for e in _bundled:
			for heading in _choose_bundled(e, what, all):
				for key: String in all[heading]:
					if what == "hide":
						hidden[key] = true
					else:
						hidden.erase(key)


## The titles from bundled_assets() that a value refers to: true, "tree", "tree/broadleaf_tree", "tree/slope*" or a list of these.
func _choose_bundled(e: Dictionary, what: String, all: Dictionary) -> Array:
	var value: Variant = e.values.get(what, [])
	if value is bool:
		return all.keys() if value else []
	var list: Array = [value] if value is String else (Array(value) if value is Array or value is PackedStringArray else [null])
	if not list.all(func(w: Variant) -> bool: return w is String):
		_error(e, "“%s” must be true or a list, for example [\"tree\", \"wall/fence\"]." % what)
		return []
	var kinds: Array = OBJECT_KINDS.keys() + MANDATORY.keys()
	var out := []
	for wish: String in list:
		var pattern := _plain_text(Migration.translate_entry(wish).strip_edges()).replace(" ", "_")
		var hit := all.keys().filter(func(heading: String) -> bool: return heading.match(pattern + "/*" if pattern in kinds else pattern))
		if hit.is_empty():
			_error(e, "The add-on includes no “%s”.%s" % [wish, _did_you_mean(pattern, all.keys() if pattern.contains("/") else kinds)])
		out.append_array(hit)
	return out


## Everything the add-on ships with: "kind/name" -> key for "hidden". The name is the one from the toolbar. Customizing a
## type there creates a version in terrain_objects, which belongs to it.
static func bundled_assets() -> Dictionary:
	var out := {}
	for pair: Array in [[TerrainObjectType.BUNDLED, TerrainObjectType.CUSTOM_ITEMS, ""], [TerrainFoliageType.BUNDLED, TerrainFoliageType.CUSTOM_ITEMS, "foliage"],
			[TerrainDecalType.BUNDLED, TerrainDecalType.CUSTOM_ITEMS, "decal"], [TerrainGrassType.BUNDLED_GRASS, TerrainGrassType.CUSTOM_GRASS, "grass"]]:
		for file in ResourceLoader.list_directory(pair[0]):
			var type := load(String(pair[0]).path_join(file)) if file.get_extension() == "tres" else null
			if type:
				var kind: String = pair[2] if pair[2] else OBJECT_KINDS.find_key((type as TerrainObjectType).group())
				out["%s/%s" % [kind, ident_of(type.name)]] = [type.resource_path, String(pair[1]).path_join(file)]
	for i in TerrainAppearance.IS_FIXED:
		out["ground/" + ident_of(TerrainData.GROUND_NAMES[i])] = ["ground/%d" % i]
	for i in TerrainAppearance.SLOPE_FIXED:
		out["slope/" + ident_of(TerrainAppearance.SLOPE_KINDS[i].name)] = ["slope/%d" % i]
	return out


## Should this type be offered for selection?
static func is_selectable(path: String) -> bool:
	return not orphaned.has(path) and not hidden.has(path)


## Numbers of grounds ("ground") or slope textures ("slope") without the hidden ones. "always" stays, for example what is currently
## in use. The selection never becomes completely empty, painting is impossible without a ground.
static func selectable(kind: String, number_ids: Array, always: Array = []) -> Array:
	var out := number_ids.filter(func(i: int) -> bool: return i in always or not hidden.has("%s/%d" % [kind, i]))
	return out if out else number_ids


## The suitable settings for new models of a category, see MODELS.md.
static func type_from(scenes: Array[PackedScene], category: TerrainObjectType.Category, for_scatter := false, at_slope := false) -> TerrainObjectType:
	var t := TerrainObjectType.new()
	var width := 0.5
	var chains := 0
	for scene in scenes:
		var template := Template.new(scene)
		width = maxf(width, template.length_m)
		if template.length_m > minf(template.bounds.size.x, template.bounds.size.z) * 1.5:
			chains += 1
	t.category = category
	t.scenes = scenes
	if at_slope:
		t.location = TerrainObjectType.Location.SLOPE_UPRIGHT
	var chain := category in [K.JETTY, K.BRIDGE, K.WALL] or (category in [K.BUSH, K.OTHER] and chains == scenes.size())
	if chain and not for_scatter:
		t.kind = TerrainObjectType.Kind.CHAIN
		t.vertical = category == K.WALL
		if category in [K.JETTY, K.BRIDGE]:
			t.floats = true
			t.spans = category == K.BRIDGE
			# Their parts are usually wider than long.
			var bounds := Template.new(scenes[0]).bounds.size
			if maxf(bounds.x, bounds.z) < 4.0:
				t.long_axis = TerrainObjectType.Axis.X if bounds.x < bounds.z else TerrainObjectType.Axis.Z
	else:
		t.spacing = snappedf(width * 0.9, 0.1)
	if category == K.PLANT:
		t.auto_collision = false
		t.view_distance = 90.0 if at_slope else 60.0
	return t


const COLOR_SUFFIXES: Array[String] = ["_basecolor", "_albedo", "_diffuse", "_color", "_diff", "_col"]
const COMPANIONS := { &"normal_image": ["_normal", "_normal_gl", "_nor_gl", "_nor", "_nrm"], &"height_image": ["_height", "_disp", "_displacement", "_bump"] }

## Looks for "stone_normal.jpg" and "stone_height.jpg" next to "stone_color.jpg".
static func companions_of(path: String) -> Dictionary:
	var set_of := { &"normal_image": null, &"height_image": null }
	var stem := _without_color_suffix(path.get_file().get_basename())
	for file in ResourceLoader.list_directory(path.get_base_dir()):
		for what: StringName in COMPANIONS:
			for extension: String in COMPANIONS[what]:
				if set_of[what] == null and file.get_basename().nocasecmp_to(stem + extension) == 0:
					set_of[what] = load(path.get_base_dir().path_join(file)) as Texture2D
	return set_of


static func _without_color_suffix(stem: String) -> String:
	for extension in COLOR_SUFFIXES:
		if stem.to_lower().ends_with(extension):
			return stem.left(-extension.length())
	return stem

#endregion

#region New files

func search_new() -> void:
	newly_found.clear()
	var models := PackedStringArray()
	var images := PackedStringArray()
	_collect(folder, models, images)
	if Array(models + images).all(func(p: String) -> bool: return _occupied.has(p)):
		return
	# What a model brings along belongs to it: its textures and, for scenes, the model inside.
	var belongs := {}
	for path in models:
		for d in ResourceLoader.get_dependencies(path) if ResourceLoader.exists(path) else PackedStringArray():
			belongs[d.get_slice("::", d.get_slice_count("::") - 1)] = true
		for extension in IMAGES:
			for stem in [path.get_basename(), path.get_base_dir().path_join(_without_number(path.get_file().get_basename()))]:
				belongs["%s.%s" % [stem, extension]] = true # Preview images
	for path in images:
		var stem := path.get_basename().to_lower()
		for list: Array in COMPANIONS.values():
			if list.any(func(extension: String) -> bool: return stem.ends_with(extension)):
				belongs[path] = true
	for path in models + images:
		var short := path.trim_prefix(folder + "/")
		if not _occupied.has(path) and not belongs.has(path) and not Array(_ignored_items).any(func(pattern: String) -> bool: return short.match(pattern)):
			newly_found.append(short)


func _collect(where: String, models: PackedStringArray, images: PackedStringArray) -> void:
	if not DirAccess.dir_exists_absolute(where) or FileAccess.file_exists(where.path_join(".gdignore")):
		return
	for file in DirAccess.get_files_at(where):
		var extension := file.get_extension().to_lower()
		if extension in MODELS:
			models.append(where.path_join(file))
		elif extension in IMAGES:
			images.append(where.path_join(file))
	for below in DirAccess.get_directories_at(where):
		if not below.begins_with("."):
			_collect(where.path_join(below), models, images)


## "oak_1" and "oak_b" are variants of "oak".
static func _without_number(stem: String) -> String:
	var short := RegEx.create_from_string("([_\\- ]?\\d+|[_\\- ][a-zA-Z])$").sub(stem, "")
	return short if short else stem


static func ident_of(text: String) -> String:
	var out := _plain_text(text)
	return RegEx.create_from_string("[^a-z0-9_\\-]+").sub(out, "_", true).trim_prefix("_").trim_suffix("_")


static func _plain_text(text: String) -> String:
	return Migration.simplify(text)


## Guesses an entry for each new file: { text, heading }. Variants of a model go into one together.
func suggestion() -> Dictionary:
	var groups := {}
	for file in newly_found:
		var model := file.get_extension().to_lower() in MODELS
		var key := [model, file.get_base_dir(), _without_number(file.get_file().get_basename()) if model else file]
		if not groups.has(key):
			groups[key] = PackedStringArray()
		groups[key].append(file)
	var assigned := {}
	for e in entries:
		assigned[e.ident] = true
	var text := ""
	var heading := PackedStringArray()
	for key: Array in groups:
		var files: PackedStringArray = groups[key]
		var stem := String(key[2]).get_file() if key[0] else _without_color_suffix(files[0].get_file().get_basename())
		var kind := _rate(files[0], key[0])
		var ident := ident_of(stem)
		if ident.is_empty():
			ident = "asset"
		var free_slot := ident
		var index := 2
		while assigned.has(free_slot):
			free_slot = "%s_%d" % [ident, index]
			index += 1
		assigned[free_slot] = true
		heading.append("%s/%s" % [kind, free_slot])
		text += "\n; Added automatically. Is the kind right? If not, change it here.\n[%s/%s]\nname = %s\n" % [kind, free_slot, var_to_str(stem.replace("_", " ").replace("-", " ").capitalize())]
		var list := "[%s]" % ", ".join(Array(files).map(func(d: String) -> String: return var_to_str(d)))
		if key[0]:
			text += "models = %s\n" % list
			if OBJECT_KINDS.has(kind) or kind == "grass":
				var image := Preview.next_to(folder.path_join(files[0]))
				if image.is_empty():
					image = Preview.next_to(folder.path_join(files[0]).get_base_dir().path_join(stem + ".x"))
				text += "preview = %s\n" % var_to_str(image.trim_prefix(folder + "/")) if image else "; preview = \"still missing.png\"\n"
		elif kind in ["ground", "slope"]:
			text += "texture = %s\ntile = %s\n" % [var_to_str(files[0]), "6.0" if kind == "slope" else "2.0"]
		else:
			text += "images = %s\n" % list
	return { text = text, heading = heading }


## The kind based on the words in the path, nearest folder first, then the file name.
func _rate(file: String, model: bool) -> String:
	var parts := file.get_base_dir().split("/", false)
	parts.reverse()
	parts.append(file.get_file().get_basename())
	var words := WORDS_MODEL if model else WORDS_IMAGE
	var separator := RegEx.create_from_string("[a-z]+")
	for part in parts:
		for word_text in separator.search_all(_plain_text(part)).map(func(m: RegExMatch) -> String: return m.get_string()):
			for kind: String in words:
				if words[kind].any(func(w: String) -> bool: return word_text.begins_with(w) or word_text.ends_with(w)):
					return kind
	if model:
		return "object"
	# A transparent image lies on top of something, an opaque one is more likely a ground.
	var image := Preview._load_up(folder.path_join(file))
	if image and image.is_compressed():
		image.decompress()
	return "decal" if image and not image.is_empty() and image.detect_alpha() != Image.ALPHA_NONE and image.get_pixel(0, 0).a < 0.5 else "ground"


## Appends the suggestions to the cfg and returns their titles. Empty on error.
func add_entries() -> PackedStringArray:
	var v := suggestion()
	return v.heading if v.heading and _attach_ends(v.text) else PackedStringArray()


## Creates the folder and the cfg with short instructions if they do not exist yet.
func prepare_all() -> bool:
	return FileAccess.file_exists(cfg_path()) or _attach_ends("")


func _attach_ends(text: String) -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	var so_far := HEAD
	if FileAccess.file_exists(cfg_path()):
		var old := FileAccess.open(cfg_path(), FileAccess.READ)
		if old == null:
			return false # Better to do nothing than overwrite a locked file.
		so_far = old.get_as_text()
		old.close()
	if so_far and not so_far.ends_with("\n"):
		so_far += "\n"
	var file := FileAccess.open(cfg_path(), FileAccess.WRITE)
	if file == null:
		return false
	return file.store_string(so_far + text)

#endregion
