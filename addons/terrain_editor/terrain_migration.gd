@tool
extends RefCounted
## Converts projects from versions that had German names.
##
## Renames the folder terrain_objekte with its contents and the map files, and adjusts everything that refers to the
## add-on: file paths, classes, properties, functions and signals in scenes, resources, maps and scripts, plus
## terrain_assets.cfg. A copy of each touched file is saved first. The old files disappear only after all new ones have
## been checked; if anything goes wrong, everything is put back.

const Names := preload("terrain_migration_names.gd")

const OLD_ROOT := "terrain_objekte"
const NEW_ROOT := "terrain_objects"
const FOLDERS := { "zonen": "zones", "aufkleber": "decals", "gebiete": "areas", "gras": "grass" }
const AREA_FILES := { "stadt": "town", "ereignis": "event", "sonstiges": "other" }
const CONFIG := "assets/terrain_editor/terrain_assets.cfg"
const ADDON := "addons/terrain_editor"
const MAP_SCRIPTS: Array[String] = ["terrain_daten.gd", "terrain_data.gd"]
const KEPT_SCRIPTS: Array[String] = ["terrain_spawn_zone.gd", "terrain_relief.gd"] ## Kept their file name, but not the names inside.
const GROUPS := { "spieler": "player", "terrain_welt": "terrain_world" }
const TEXT_FILES: Array[String] = ["tscn", "tres", "gd", "cs", "gdshader", "gdshaderinc", "cfg", "godot", "json", "import"]
const BINARY_FILES: Array[String] = ["res", "scn"]

## The shipped types, grounds and slope textures: old name -> new name.
const NAMES := {
	"Blumen": "Flowers", "Busch": "Bush", "Efeu": "Ivy", "Farn": "Fern", "Fußspuren": "Footprints", "Gänseblümchen": "Daisies",
	"Hangbusch": "Slope bush", "Hangfarn": "Slope fern", "Hangkiefer": "Slope pine", "Hecke": "Hedge", "Holzbrücke": "Wooden bridge",
	"Horstgras": "Tussock grass", "Krummer Laubbaum": "Crooked broadleaf tree", "Kurzes Gras": "Short grass", "Laub": "Leaves",
	"Laubbaum": "Broadleaf tree", "Moos": "Moss", "Nadelbaum": "Conifer", "Pampasgras": "Pampas grass", "Pfütze": "Puddle",
	"Polsterblumen": "Cushion flowers", "Risse": "Cracks", "Schilf": "Reeds", "Schmutz": "Grime", "Seegras": "Seagrass",
	"Stadtmauer": "City wall", "Steg": "Jetty", "Steinbrücke": "Stone bridge", "Steine": "Stones", "Steinmauer": "Stone wall",
	"Trockengras": "Dry grass", "Weizen": "Wheat", "Wiesengras": "Meadow grass", "Wildblumen": "Wildflowers", "Zaun": "Fence",
	"Ziegelmauer": "Brick wall",
	"Wiese": "Meadow", "Erde": "Dirt", "Sand": "Sand", "Fels": "Rock", "Waldboden": "Forest floor", "Pflaster": "Paving", "Asphalt": "Asphalt", "Kies": "Gravel",
	"Bergwand": "Rock face", "Schichtfels": "Layered rock", "Schiefer": "Slate", "Moosfels": "Mossy rock", "Kalkfels": "Limestone",
	"Erdhang": "Earth bank", "Eiswand": "Ice wall", "Bruchstein": "Rubble stone",
}

## Words in terrain_assets.cfg: the old ones, which the code still uses internally -> the new ones.
const WORDS := {
	"steg": "jetty", "bruecke": "bridge", "mauer": "wall", "baum": "tree", "busch": "bush", "pflanze": "plant", "objekt": "object",
	"gras": "grass", "aufkleber": "decal", "boden": "ground", "hang": "slope",
	"modelle": "models", "bilder": "images", "vorschau": "preview", "abstand": "spacing", "groesse": "size", "drehen": "rotate", "versatz": "offset",
	"reihe": "row", "laengsachse": "long_axis", "enden": "ends", "senkrecht": "vertical", "standort": "location", "schwimmt": "floats",
	"spannt": "spans", "woelbung": "arch", "sichtweite": "view_distance", "kollision": "collision", "dichte": "density", "hoehe": "height",
	"farbe": "color", "farbvariation": "color_variation", "weicht_aus": "bends", "schatten": "shadow", "waechst": "grows",
	"auf_wegen": "on_paths", "auf_sand": "on_sand", "normalbilder": "normal_maps", "schwankt": "varies", "deckkraft": "opacity",
	"folgt_strich": "follows_stroke", "nass": "wet", "textur": "texture", "normalbild": "normal_map", "hoehenbild": "height_map",
	"kachel": "tile", "ausgefranst": "frayed", "randstein": "curb",
	"automatisch": "automatic", "gerade": "straight", "rund": "round", "hang_aufrecht": "slope_upright", "hang_anliegend": "slope_clinging", "unter_wasser": "under_water",
	"ignorieren": "ignore", "dateien": "files", "mitgeliefert": "included", "ausblenden": "hide", "behalten": "keep",
}
const CHOICES: Array[String] = ["laengsachse", "enden", "standort", "waechst"] ## Keys whose value is one of the words above.

const WATER := { "Wasser": "Water", "Fluss": "River", "See": "Lake", "Meer": "Sea", "Teich": "Pond" }

## Where the instructions at the top of an old terrain_assets.cfg begin and end.
const OLD_HEADER_START := "; Eigene Assets fuer den Terrain Editor."
const OLD_HEADER_END := "; behalten = [\"baum/laubbaum\"]\n"

const LOADABLE := 0x43525352 ## "RSRC", an uncompressed binary resource.
const COMPRESSED := 0x43435352 ## "RSCC", the same in compressed blocks.
const RESERVED_FIELDS := 11
const FLAG_UIDS := 2
const FLAG_SCRIPT_CLASS := 8

var project := "res://"
var backup := "res://.godot/terrain_editor_update/before_english"
var new_header := "" ## Replaces the old instructions in terrain_assets.cfg.
var moves := {} ## Old path -> new path, filled by plan().
var hints := PackedStringArray() ## What run() could not decide by itself.

var _files := PackedStringArray()
var _replacements: Array[PackedStringArray] = [] ## Old and new text of a path, the longest first.
var _declared := {} ## Names that the project's own scripts declare. They are not touched in scripts.
var _scenes := {} ## Path of a scene -> { path of a node in it: its script is one of ours }.


## True as long as the old folder exists. Until it is converted, nothing may be created next to it under the same name.
static func is_pending(where := "res://") -> bool:
	return DirAccess.dir_exists_absolute(where.path_join(OLD_ROOT))


## Collects what has to be renamed. Returns whether there is anything to do.
func plan() -> bool:
	moves.clear()
	_replacements.clear()
	var old_root := project.path_join(OLD_ROOT)
	var taken := {}
	_files = _list(project)
	for file in _files:
		taken[file.to_lower()] = true
	for file in _files:
		if file.get_extension() in ["import", "uid"]:
			continue
		var target := ""
		if file.begins_with(old_root + "/"):
			target = project.path_join(NEW_ROOT).path_join(_translate_path(file.trim_prefix(old_root + "/")))
		elif _is_old_map(file):
			target = file.get_base_dir().path_join(_translate_map(file.get_file()))
		if target.is_empty():
			continue
		var free := target
		var number := 2
		var stem := RegEx.create_from_string("_\\d+$").sub(target.get_basename(), "")
		while taken.has(free.to_lower()):
			free = "%s_%d.%s" % [stem, number, target.get_extension()]
			number += 1
		taken[free.to_lower()] = true
		moves[file] = free
	# Files that Godot keeps next to another one follow it.
	for file in _files:
		if file.get_extension() in ["import", "uid"] and moves.has(file.get_basename()):
			moves[file] = "%s.%s" % [moves[file.get_basename()], file.get_extension()]
	for file: String in moves:
		_replacements.append(PackedStringArray([file, moves[file]]))
	for file: String in Names.PATHS:
		_replacements.append(PackedStringArray(["res://".path_join(ADDON).path_join(file), "res://".path_join(ADDON).path_join(Names.PATHS[file])]))
	for folder: String in FOLDERS:
		_replacements.append(PackedStringArray([old_root.path_join(folder), project.path_join(NEW_ROOT).path_join(FOLDERS[folder])]))
	_replacements.append(PackedStringArray([old_root, project.path_join(NEW_ROOT)]))
	_replacements.sort_custom(func(a: PackedStringArray, b: PackedStringArray) -> bool: return a[0].length() > b[0].length())
	if not moves.is_empty() or is_pending(project):
		return true
	return Array(_files).any(func(file: String) -> bool: return file.get_extension() in ["tscn", "tres"] and _mentions_old_script(FileAccess.get_file_as_string(file))) or _has_old_config()


## Carries out the plan. An empty text means success, otherwise nothing has changed.
func run() -> String:
	var folder := backup
	var number := 2
	while DirAccess.dir_exists_absolute(folder):
		folder = "%s_%d" % [backup, number]
		number += 1
	backup = folder
	hints.clear()
	_collect_declared()
	# First everything is worked out in memory.
	var contents := {} ## New path -> new content.
	var touched := {} ## Old path -> where it is afterwards.
	var binaries := PackedStringArray() ## Old paths of the binary files that change.
	for file in _files:
		var target: String = moves.get(file, file)
		var extension := file.get_extension().to_lower()
		if extension in TEXT_FILES:
			var bytes := FileAccess.get_file_as_bytes(file)
			var old := bytes.get_string_from_utf8()
			if old.to_utf8_buffer() != bytes:
				continue # Not UTF-8. Such a file is only moved, never rewritten.
			var new := _convert_text(file, old)
			if new != old:
				contents[target] = new.to_utf8_buffer()
				touched[file] = target
		elif extension in BINARY_FILES and (_depends_on_old(file) or _uses_kept_script(file)):
			var patched := _patch_binary(FileAccess.get_file_as_bytes(file))
			if patched.is_empty():
				return "%s could not be read. Nothing was changed." % file
			contents[target] = patched
			touched[file] = target
			binaries.append(file)
	for file: String in moves:
		touched[file] = moves[file]
	for file: String in touched:
		if not _copy(file, backup.path_join(file.trim_prefix(project))):
			return "The backup could not be written to %s. Nothing was changed." % backup

	var error := ""
	for file: String in moves:
		var uid := ResourceLoader.get_resource_uid(file)
		if uid != ResourceUID.INVALID_ID and ResourceUID.has_id(uid):
			ResourceUID.set_id(uid, moves[file])
	for file: String in touched:
		var target: String = touched[file]
		if not (_write(target, contents[target]) if contents.has(target) else _copy(file, target)):
			error = "%s could not be written." % target
			break
	if error.is_empty():
		# Everything the maps refer to is in place now, so they can be loaded and saved properly.
		for file in binaries:
			error = _finish_binary(touched[file])
			if error:
				break
	if error.is_empty():
		error = _check(touched, binaries)
	if error:
		_restore(touched)
		return error + " Everything was put back as it was."
	for file: String in moves:
		DirAccess.remove_absolute(file)
	_remove_empty_folders(project.path_join(OLD_ROOT))
	return ""


#region Names

func _translate_path(path: String) -> String:
	var parts := path.split("/")
	if parts.size() > 2:
		parts[0] = FOLDERS.get(parts[0], parts[0])
		return "/".join(parts)
	if path == "aussehen.tres":
		return "appearance.tres"
	var file := parts[-1]
	# Shipped types that were adjusted in the toolbar have the same file name as the original.
	var shipped := (parts[0] if parts.size() == 2 else "objekte").path_join(file)
	if Names.PATHS.has(shipped):
		file = String(Names.PATHS[shipped]).get_file()
	elif parts.size() == 2 and parts[0] == "gebiete":
		var stem := file.get_slice("_", 0)
		if AREA_FILES.has(stem) and RegEx.create_from_string("^[a-z]+_\\d+\\.tres$").search(file):
			file = AREA_FILES[stem] + file.trim_prefix(stem)
	return file if parts.size() == 1 else String(FOLDERS.get(parts[0], parts[0])).path_join(file)


static func _translate_map(file: String) -> String:
	return RegEx.create_from_string("_karte(_\\d+)?\\.res$").sub(file, "_map$1.res")


## Only real maps, not any other file that happens to have such a name.
func _is_old_map(file: String) -> bool:
	return _translate_map(file.get_file()) != file.get_file() and Array(ResourceLoader.get_dependencies(file)).any(func(d: String) -> bool:
		return MAP_SCRIPTS.any(func(script: String) -> bool: return d.contains(ADDON.path_join(script))))


## An entry from [included] such as "baum/laubbaum" or "pflanze/hang*". New ones stay as they are.
static func translate_entry(entry: String) -> String:
	var plain := simplify(entry)
	var kind: String = WORDS.get(plain.get_slice("/", 0), plain.get_slice("/", 0))
	if not plain.contains("/"):
		return kind if WORDS.has(plain) else entry
	var name_ := plain.get_slice("/", 1).replace(" ", "_")
	for old: String in NAMES:
		if simplify(old).replace(" ", "_") == name_:
			return kind + "/" + simplify(NAMES[old]).replace(" ", "_")
	if name_ == "hang*":
		name_ = "slope*"
	return kind + "/" + name_


static func simplify(text: String) -> String:
	return text.strip_edges().to_lower().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")

#endregion

#region Scenes and text resources

func _convert_text(file: String, text: String) -> String:
	var extension := file.get_extension().to_lower()
	if extension in ["tscn", "tres"]:
		text = _convert_resource(file, text)
	elif extension in ["gd", "cs"]:
		text = _convert_script(file, text)
	if extension in ["tscn", "tres"]:
		text = _forget_uids(text)
	for pair in _replacements:
		text = _replace_path(text, pair[0], pair[1])
	if file == project.path_join(CONFIG):
		return convert_config(text, new_header)
	if moves.has(file) and extension == "tres" and _is_adjusted_type(file):
		var line := RegEx.create_from_string("(?m)^name = \"(.*)\"\\r?$").search(text)
		if line and NAMES.has(line.get_string(1)):
			text = text.left(line.get_start(1)) + NAMES[line.get_string(1)] + text.substr(line.get_end(1))
	return text


## Godot looks for a file by its UID first and may still remember the old place. Without a UID it takes the path and adds
## the UID again when it saves the next time.
func _forget_uids(text: String) -> String:
	var out := ""
	var from := 0
	for line in RegEx.create_from_string("(?m)^\\[ext_resource [^\\n]*").search_all(text):
		var header := line.get_string()
		if not _is_replaced(_attribute(header, "path")):
			continue
		out += text.substr(from, line.get_start() - from) + RegEx.create_from_string(" uid=\"[^\"]*\"").sub(header, "")
		from = line.get_end()
	return out + text.substr(from)


func _is_replaced(path: String) -> bool:
	return moves.has(path) or Names.PATHS.has(path.trim_prefix("res://" + ADDON + "/"))


static func _mentions_old_script(text: String) -> bool:
	return text.contains(ADDON) and Names.PATHS.keys().any(func(path: String) -> bool: return path.ends_with(".gd") and text.contains(ADDON.path_join(path)))


## Ids of the ext_resources that are scripts of the add-on, under their old or new name.
static func _our_scripts(text: String) -> Dictionary:
	var ids := {}
	for line in RegEx.create_from_string("(?m)^\\[ext_resource [^\\n]*type=\"Script\"[^\\n]*").search_all(text):
		var path := _attribute(line.get_string(), "path").trim_prefix("res://" + ADDON + "/")
		if Names.PATHS.has(path) or path in Names.PATHS.values() or path in KEPT_SCRIPTS:
			ids[_attribute(line.get_string(), "id")] = true
	return ids


static func _attribute(header: String, name_: String) -> String:
	var found := RegEx.create_from_string(" %s=\"([^\"]*)\"" % name_).search(header)
	return found.get_string(1) if found else ""


## Splits the text into sections and renames the stored properties in those that belong to the add-on.
func _convert_resource(file: String, text: String) -> String:
	var ours := _our_scripts(text)
	var out := PackedStringArray()
	var section := PackedStringArray()
	var lines := text.split("\n")
	lines.append("[") # Closes the last section.
	var header := RegEx.create_from_string("^\\[[a-z_]+")
	for i in lines.size():
		if i == lines.size() - 1 or header.search(lines[i]):
			out.append_array(_convert_section(file, text, section, ours))
			section.clear()
		if i < lines.size() - 1:
			section.append(lines[i])
	return "\n".join(out)


func _convert_section(file: String, text: String, section: PackedStringArray, ours: Dictionary) -> PackedStringArray:
	if section.is_empty():
		return section
	var head := section[0]
	if head.begins_with("[gd_resource"):
		var class_name_ := _attribute(head, "script_class")
		section[0] = head.replace("script_class=\"%s\"" % class_name_, "script_class=\"%s\"" % Names.CLASSES.get(class_name_, class_name_))
		return section
	if head.begins_with("[connection"):
		var signal_name := _attribute(head, "signal")
		section[0] = head.replace(" signal=\"%s\"" % signal_name, " signal=\"%s\"" % Names.MEMBERS.get(signal_name, signal_name))
		return section
	if head.begins_with("[node"):
		for group: String in GROUPS:
			head = RegEx.create_from_string("(groups=\\[[^\\]]*)\"%s\"" % group).sub(head, "$1\"%s\"" % GROUPS[group])
		section[0] = head
	var is_ours := false
	var own_script := false
	var script := RegEx.create_from_string("^script = ExtResource\\(\"([^\"]+)\"\\)")
	for line in section:
		var found := script.search(line)
		if found:
			own_script = true
			is_ours = ours.has(found.get_string(1))
	if not own_script and head.begins_with("[node"):
		is_ours = _nodes_of(file, text).get(_node_path(head), false)
	if not is_ours:
		return section
	if head.contains("node_paths="):
		var paths := RegEx.create_from_string("node_paths=PackedStringArray\\(([^)]*)\\)").search(head)
		var names := paths.get_string(1)
		for old: String in Names.PROPERTIES:
			names = names.replace("\"%s\"" % old, "\"%s\"" % Names.PROPERTIES[old])
		section[0] = head.left(paths.get_start(1)) + names + head.substr(paths.get_end(1))
	var property := RegEx.create_from_string("^([a-z_0-9]+) = ")
	var in_settings := false
	var in_mark := false
	for i in range(1, section.size()):
		var line := section[i]
		var found := property.search(line)
		if found:
			var name_ := found.get_string(1)
			in_settings = name_ == "einstellungen"
			in_mark = false
			line = Names.PROPERTIES.get(name_, name_) + line.substr(name_.length())
		elif line.contains(" = ") and line.begins_with("metadata/"):
			in_settings = false
			in_mark = line.begins_with("metadata/asset = ")
		if in_mark:
			line = _convert_mark(line)
		if in_settings:
			for old: String in Names.SETTINGS:
				line = line.replace("\"%s\":" % old, "\"%s\":" % Names.SETTINGS[old])
		section[i] = line
	return section


## What terrain_assets.cfg remembers in a type: { "art": "mauer", "kennung": "x", "schluessel": [...] }.
static func _convert_mark(line: String) -> String:
	line = line.replace("\"art\":", "\"kind\":").replace("\"kennung\":", "\"ident\":").replace("\"schluessel\":", "\"key\":")
	var word := RegEx.create_from_string("(\"kind\": \"|[\\[(,] ?\")([a-z_]+)(?=\"(?!:))")
	var out := ""
	var from := 0
	for found in word.search_all(line):
		out += line.substr(from, found.get_start(2) - from) + WORDS.get(found.get_string(2), found.get_string(2))
		from = found.get_end(2)
	return out + line.substr(from)


static func _node_path(head: String) -> String:
	var parent := _attribute(head, "parent")
	var name_ := _attribute(head, "name")
	if not head.contains(" parent=\""):
		return "."
	return name_ if parent == "." else parent.path_join(name_)


## Which nodes of a scene have a script of the add-on, including those inside instanced scenes.
func _nodes_of(file: String, text := "") -> Dictionary:
	if _scenes.has(file):
		return _scenes[file]
	var out := {}
	_scenes[file] = out # Also protects against scenes that contain each other.
	if text.is_empty():
		text = FileAccess.get_file_as_string(file) if FileAccess.file_exists(file) else ""
	var ours := _our_scripts(text)
	var paths := {}
	for line in RegEx.create_from_string("(?m)^\\[ext_resource [^\\n]*").search_all(text):
		paths[_attribute(line.get_string(), "id")] = _attribute(line.get_string(), "path")
	var instance := RegEx.create_from_string(" instance=ExtResource\\(\"([^\"]+)\"\\)")
	for part in RegEx.create_from_string("(?m)^(\\[node [^\\n]*)((?:\\n(?!\\[)[^\\n]*)*)").search_all(text):
		var at := _node_path(part.get_string(1))
		var found := instance.search(part.get_string(1))
		if found and String(paths.get(found.get_string(1), "")).get_extension() == "tscn":
			var inner := _nodes_of(paths[found.get_string(1)])
			for path: String in inner:
				out[at if path == "." else (path if at == "." else at.path_join(path))] = inner[path]
		var script := RegEx.create_from_string("\\nscript = ExtResource\\(\"([^\"]+)\"\\)").search(part.get_string(2))
		if script:
			out[at] = ours.has(script.get_string(1))
	return out


## A shipped type that was adjusted in the toolbar: a copy with the same file name.
func _is_adjusted_type(file: String) -> bool:
	var path := file.trim_prefix(project.path_join(OLD_ROOT) + "/")
	return Names.PATHS.has(path if path.contains("/") else "objekte/" + path) and path.get_slice_count("/") < 3


## Replaces a path only where it ends, so that "terrain_objekte_old" stays untouched.
static func _replace_path(text: String, old: String, new: String) -> String:
	var at := text.find(old)
	while at >= 0:
		var end := at + old.length()
		var next := text.substr(end, 1)
		if next.is_empty() or not (next.is_valid_identifier() or next.is_valid_int() or next == "-"):
			text = text.left(at) + new + text.substr(end)
			end = at + new.length()
		at = text.find(old, end)
	return text

#endregion

#region Scripts

func _collect_declared() -> void:
	_declared.clear()
	var declaration := RegEx.create_from_string("(?m)\\b(?:var|func|signal|const|enum|class|class_name|for)\\s+([A-Za-z_]\\w*)")
	for file in _files:
		if file.get_extension() == "gd":
			for found in declaration.search_all(FileAccess.get_file_as_string(file)):
				_declared[found.get_string(1)] = file


## Classes, functions, signals and properties of the add-on in the scripts of a game. Names that the game declares itself
## are left alone, because there is no way to tell which of the two is meant.
func _convert_script(file: String, text: String) -> String:
	var uses := RegEx.create_from_string("\\bTerrain[A-Z]\\w*|(?i)terrain\\w*\\s*[.=:]").search(text) != null
	for old: String in Names.CLASSES:
		if not text.contains(old) or _declared.has(old):
			continue
		# Constants after the class: TerrainGebiet.Art.STADT
		var chain := RegEx.create_from_string("\\b%s((?:\\.[A-Za-z_]\\w*)*)" % old)
		var out := ""
		var from := 0
		for found in chain.search_all(text):
			var parts := found.get_string(1).split(".")
			for i in parts.size():
				parts[i] = Names.CONSTANTS.get(parts[i], Names.MEMBERS.get(parts[i], parts[i]))
			# A node may still have the old name in the scene.
			var is_node := found.get_start() > 0 and text[found.get_start() - 1] in ["$", "/", "%", "\"", "'"]
			out += text.substr(from, found.get_start() - from) + (found.get_string() if is_node else Names.CLASSES[old] + ".".join(parts))
			from = found.get_end()
		text = out + text.substr(from)
	var skipped := PackedStringArray()
	for table: Dictionary in ([Names.MEMBERS, Names.PROPERTIES] if uses else [Names.MEMBERS]):
		for old: String in table:
			if not text.contains(old):
				continue
			var pattern := RegEx.create_from_string("(\\.\\s*|&?[\"'])%s(?=[\"']|\\b(?!\\s*:=|/))" % old)
			if pattern.search(text) == null:
				continue
			if _declared.has(old):
				skipped.append(old)
				continue
			var out := ""
			var from := 0
			for found in pattern.search_all(text):
				var quoted := found.get_string(1).right(1) in ["\"", "'"]
				if quoted and (table == Names.PROPERTIES or text.substr(found.get_end(), 1) != found.get_string(1).right(1)):
					continue # A property name in quotation marks could mean anything.
				out += text.substr(from, found.get_end(1) - from) + table[old]
				from = found.get_end()
			text = out + text.substr(from)
	if uses and skipped:
		hints.append("%s: please check %s yourself, your own scripts use the same names." % [file, ", ".join(skipped)])
	for group: String in GROUPS:
		text = RegEx.create_from_string("(group\\w*\\(\\s*&?[\"'])%s(?=[\"'])" % group).sub(text, "$1" + GROUPS[group], true)
	if RegEx.create_from_string("\\b(ground_at|rock_at|water_kind_at|map_at)\\b").search(text):
		for old: String in NAMES:
			text = RegEx.create_from_string("(&?\")%s(?=\")" % old).sub(text, "$1" + NAMES[old], true)
		for old: String in WATER:
			text = RegEx.create_from_string("(&?\")%s(?=\")" % old).sub(text, "$1" + WATER[old], true)
	return text

#endregion

#region Binary resources

## Rewrites the names and paths at the beginning of a binary resource. The new classes can then load it. Empty on failure.
func _patch_binary(bytes: PackedByteArray) -> PackedByteArray:
	if bytes.size() < 16:
		return PackedByteArray()
	var ahead := 0
	if bytes.decode_u32(0) == COMPRESSED:
		# The compressed content does not contain the first four bytes, and its offsets do not count them.
		ahead = 4
		bytes = "RSRC".to_ascii_buffer() + _unpack(bytes)
	if bytes.size() < 100 or bytes.decode_u32(0) != LOADABLE or bytes.decode_u32(4) != 0:
		return PackedByteArray() # Damaged or written on a big-endian machine.
	var at := 24
	var out := bytes.slice(0, at)
	var place := [at]
	var read_text := func() -> String:
		var length := bytes.decode_u32(place[0])
		var text := bytes.slice(place[0] + 4, place[0] + 4 + length).get_string_from_utf8()
		place[0] += 4 + length
		return text
	var write_text := func(text: String) -> void:
		var content := text.to_utf8_buffer()
		content.append(0)
		var size := PackedByteArray([0, 0, 0, 0])
		size.encode_u32(0, content.size())
		out.append_array(size)
		out.append_array(content)
	var keep := func(count: int) -> int:
		var from: int = place[0]
		out.append_array(bytes.slice(from, from + count))
		place[0] += count
		return bytes.decode_u32(from) if count >= 4 else 0
	write_text.call(read_text.call()) # Type
	var metadata_at := out.size()
	var metadata := bytes.decode_u64(place[0])
	keep.call(8)
	var flags: int = keep.call(4)
	keep.call(8) # UID
	if flags & FLAG_SCRIPT_CLASS:
		var class_name_: String = read_text.call()
		write_text.call(Names.CLASSES.get(class_name_, class_name_))
	keep.call(RESERVED_FIELDS * 4)
	for i: int in keep.call(4):
		var name_: String = read_text.call()
		write_text.call(Names.PROPERTIES.get(name_, name_))
	for i: int in keep.call(4):
		write_text.call(read_text.call()) # Type
		var path: String = read_text.call()
		var replaced := _is_replaced(path)
		for pair in _replacements:
			path = _replace_path(path, pair[0], pair[1])
		write_text.call(path)
		if flags & FLAG_UIDS:
			keep.call(8)
			if replaced:
				out.encode_s64(out.size() - 8, ResourceUID.INVALID_ID)
	var offsets := PackedInt64Array()
	for i: int in keep.call(4):
		write_text.call(read_text.call())
		offsets.append(out.size())
		keep.call(8)
	# Everything after this has moved by the same distance.
	var distance: int = out.size() - place[0] + ahead
	for offset in offsets:
		out.encode_u64(offset, out.decode_u64(offset) + distance)
	if metadata:
		out.encode_u64(metadata_at, metadata + distance)
	out.append_array(bytes.slice(place[0]))
	return out


## Godot's compressed files: magic, method, block size, total size, the size of each block, the blocks.
static func _unpack(bytes: PackedByteArray) -> PackedByteArray:
	var method := bytes.decode_u32(4)
	var block := bytes.decode_u32(8)
	var total := bytes.decode_u32(12)
	if method != FileAccess.COMPRESSION_ZSTD or block == 0:
		return PackedByteArray()
	var count := total / block + 1
	var from := 16 + count * 4
	var out := PackedByteArray()
	for i in count:
		var size := bytes.decode_u32(16 + i * 4)
		var expected := block if i < count - 1 else total % block
		if expected:
			out.append_array(bytes.slice(from, from + size).decompress(expected, method))
		from += size
	return out if out.size() == total else PackedByteArray()


## Loads a patched file, renames the keys inside its dictionaries and saves it the way Godot does.
func _finish_binary(path: String) -> String:
	var uid := ResourceLoader.get_resource_uid(path)
	var resource := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if resource == null:
		return "%s could not be read after the conversion." % path
	if resource is PackedScene:
		var bundle: Dictionary = resource.get(&"_bundled")
		var names: PackedStringArray = bundle.get("names", PackedStringArray())
		for i in names.size():
			names[i] = Names.PROPERTIES.get(names[i], GROUPS.get(names[i], names[i]))
		bundle.names = names
		resource.set(&"_bundled", bundle)
	else:
		_rename_keys(resource, {})
	if ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS) != OK:
		return "%s could not be written." % path
	if uid != ResourceUID.INVALID_ID:
		ResourceSaver.set_uid(path, uid)
	return ""


static func _rename_keys(value: Variant, seen: Dictionary) -> void:
	if value is Resource:
		if seen.has(value) or (value.resource_path and not value.resource_path.contains("::") and not seen.is_empty()):
			return
		seen[value] = true
		if value is TerrainLine:
			var settings := {}
			for key: Variant in value.settings:
				settings[StringName(Names.SETTINGS.get(String(key), String(key)))] = value.settings[key]
			value.settings = settings
			return
		for property: Dictionary in value.get_property_list():
			if property.usage & PROPERTY_USAGE_STORAGE and property.type in [TYPE_OBJECT, TYPE_ARRAY]:
				_rename_keys(value.get(property.name), seen)
	elif value is Array:
		for entry: Variant in value:
			if entry is Resource:
				_rename_keys(entry, seen)

#endregion

#region terrain_assets.cfg

## Turns the German words of a terrain_assets.cfg into the English ones. Ids, names and paths stay.
static func convert_config(text: String, header := "") -> String:
	text = text.replace("\r\n", "\n")
	var start := text.find(OLD_HEADER_START)
	var end := text.find(OLD_HEADER_END)
	var lead := ""
	if header and start >= 0 and end > start:
		lead = text.left(start) + header
		text = text.substr(end + OLD_HEADER_END.length())
	var title := RegEx.create_from_string("^(\\s*\\[\\s*)([^\\[\\]\"=,/]+?)(\\s*(?:/[^\\[\\]\"=,]*)?\\].*)$")
	var pair := RegEx.create_from_string("^(\\s*)([a-z_]+)(\\s*=\\s*)(.*)$")
	var quoted := RegEx.create_from_string("\"([^\"]*)\"")
	var section := ""
	var lines := text.split("\n")
	for i in lines.size():
		var line := lines[i]
		if line == "; Automatisch eingetragen. Stimmt die Art? Sonst hier ändern.":
			lines[i] = "; Added automatically. Is the kind right? If not, change it here."
			continue
		if line == "; vorschau = \"fehlt noch.png\"":
			lines[i] = "; preview = \"still missing.png\""
			continue
		if line.strip_edges().begins_with(";"):
			continue
		var found := title.search(line)
		if found:
			section = WORDS.get(found.get_string(2), found.get_string(2))
			lines[i] = found.get_string(1) + section + found.get_string(3)
			continue
		var key := ""
		var before := ""
		var value := line
		found = pair.search(line)
		if found:
			key = found.get_string(2)
			before = found.get_string(1) + WORDS.get(key, key) + found.get_string(3)
			value = found.get_string(4)
		if section == "included":
			var out := ""
			var from := 0
			for word in quoted.search_all(value):
				out += value.substr(from, word.get_start(1) - from) + translate_entry(word.get_string(1))
				from = word.get_end(1)
			value = out + value.substr(from)
		elif key in CHOICES:
			var word := quoted.search(value)
			if word:
				value = value.left(word.get_start(1)) + WORDS.get(word.get_string(1), word.get_string(1)) + value.substr(word.get_end(1))
		lines[i] = before + value
	return lead + "\n".join(lines)


func _has_old_config() -> bool:
	var path := project.path_join(CONFIG)
	return FileAccess.file_exists(path) and FileAccess.get_file_as_string(path).contains(OLD_HEADER_START)


#endregion

#region Files

## All files of the project except hidden folders, ignored ones and the add-on itself.
func _list(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(folder)
	if dir == null:
		return out
	var inside := (folder + "/").begins_with(project.path_join(OLD_ROOT) + "/")
	dir.include_hidden = inside
	if not inside and folder != project and FileAccess.file_exists(folder.path_join(".gdignore")):
		return out
	for file in dir.get_files():
		out.append(folder.path_join(file))
	for sub in dir.get_directories():
		var path := folder.path_join(sub)
		if (inside or not sub.begins_with(".")) and path != project.path_join(ADDON) and not dir.is_link(sub):
			out.append_array(_list(path))
	return out


func _depends_on_old(file: String) -> bool:
	for dependency in ResourceLoader.get_dependencies(file):
		for part in dependency.split("::"):
			if _is_replaced(part):
				return true
	return false


func _uses_kept_script(file: String) -> bool:
	return Array(ResourceLoader.get_dependencies(file)).any(func(d: String) -> bool: return KEPT_SCRIPTS.any(func(script: String) -> bool: return d.contains(ADDON.path_join(script))))


## Reads everything back before the old files are deleted.
func _check(touched: Dictionary, binaries: PackedStringArray) -> String:
	for file: String in touched:
		var target: String = touched[file]
		if not FileAccess.file_exists(target) or (FileAccess.get_size(target) == 0 and FileAccess.get_size(file) > 0):
			return "%s is missing or empty." % target
	for file in binaries:
		if _depends_on_old(touched[file]) or ResourceLoader.load(touched[file], "", ResourceLoader.CACHE_MODE_IGNORE) == null:
			return "%s still refers to old files or cannot be read." % touched[file]
	return ""


func _restore(touched: Dictionary) -> void:
	for file: String in touched:
		if touched[file] != file and FileAccess.file_exists(touched[file]):
			DirAccess.remove_absolute(touched[file])
	for file: String in touched:
		_copy(backup.path_join(file.trim_prefix(project)), file)
	for file: String in moves:
		var uid := ResourceLoader.get_resource_uid(file)
		if uid != ResourceUID.INVALID_ID and ResourceUID.has_id(uid):
			ResourceUID.set_id(uid, file)
	_remove_empty_folders(project.path_join(NEW_ROOT))


static func _copy(from: String, to: String) -> bool:
	return _write(to, FileAccess.get_file_as_bytes(from)) if FileAccess.file_exists(from) else false


static func _write(path: String, content: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(content)
	var good := file.get_error() == OK
	file.close()
	return good and FileAccess.get_file_as_bytes(path) == content


static func _remove_empty_folders(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for sub in DirAccess.get_directories_at(folder):
		_remove_empty_folders(folder.path_join(sub))
	DirAccess.remove_absolute(folder) # Fails for folders that still contain something, which is intended.

#endregion
