extends "res://tests/test_terrain.gd"
## Checks the conversion of projects from version 2.1.0. tests/old_project was written by that version.
## Works on a copy in user://.
## Run: godot --headless --path . --script res://tests/test_migration.gd

const Migration := preload("res://addons/terrain_editor/terrain_migration.gd")
const Names := preload("res://addons/terrain_editor/terrain_migration_names.gd")
const Import := preload("res://addons/terrain_editor/terrain_import.gd")
const ROOM := "user://test_migration"
const PROJECT := ROOM + "/project"
const OLD := PROJECT + "/terrain_objekte"
const NEW := PROJECT + "/terrain_objects"


func _run() -> void:
	_clear(ROOM)
	_check_convert()
	_check_scenes()
	_check_scripts()
	_check_name_taken()
	_check_failure()
	_check_config()
	_clear(ROOM)
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _clear(where: String) -> void:
	if not where.begins_with("user://") or not DirAccess.dir_exists_absolute(where):
		return
	for d in DirAccess.get_directories_at(where):
		_clear(where.path_join(d))
	for f in DirAccess.get_files_at(where):
		DirAccess.remove_absolute(where.path_join(f))
	DirAccess.remove_absolute(where)


func _copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for f in DirAccess.get_files_at(from):
		if f.begins_with("."):
			continue
		var file := FileAccess.open(to.path_join(f), FileAccess.WRITE)
		file.store_buffer(FileAccess.get_file_as_bytes(from.path_join(f)))
	for d in DirAccess.get_directories_at(from):
		_copy(from.path_join(d), to.path_join(d))


func _build_project() -> void:
	_clear(ROOM)
	_copy("res://tests/old_project", PROJECT)


func _new() -> Migration:
	var m := Migration.new()
	m.project = PROJECT
	m.backup = ROOM + "/backup"
	m.new_header = Import.HEAD
	return m


func _convert() -> Migration:
	_build_project()
	var m := _new()
	m.plan()
	var error := m.run()
	_check(error.is_empty(), "Runs without an error %s" % error)
	return m


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _fresh(path: String) -> Resource:
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)


func _hashes(folder: String, inside := "") -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(folder):
		out[inside + f] = FileAccess.get_md5(folder.path_join(f))
	for d in DirAccess.get_directories_at(folder):
		out.merge(_hashes(folder.path_join(d), inside + d + "/"))
	return out


func _check_convert() -> void:
	print("Files, types and maps")
	_build_project()
	var before := _hashes(PROJECT)
	var m := _new()
	_check(Migration.is_pending(PROJECT) and m.plan() and m.moves.size() == 7, "Finds 7 files to rename (%d)" % m.moves.size())
	var error := m.run()
	_check(error.is_empty(), "Runs without an error %s" % error)
	var after := _hashes(PROJECT)
	_check(after.size() == before.size() and not DirAccess.dir_exists_absolute(OLD), "No file is lost, the old folder is gone")
	_check(["terrain_objects/areas/town_1.tres", "terrain_objects/zones/zone_1.tres", "terrain_objects/appearance.tres", "terrain_objects/2_fence.tres", "terrain_objects/asset_eiche.tres", "welt_map.res", "welt_map_2.res"].all(func(f: String) -> bool: return after.has(f)), "All have their new names")
	_check(after["schatz_karte.res"] == before["schatz_karte.res"], "A file that is not a map stays untouched")
	var map := _fresh(PROJECT + "/welt_map.res") as TerrainData
	_check(map != null and map.is_valid() and map.heights[5] == 3.25 and map.size == 64 and map.scene == PROJECT + "/welt.tscn", "The map still has its content")
	var town := map.area_types[0]
	_check(town.name == "Heimatdorf" and town.kind == TerrainArea.Kind.TOWN and town.volume == -4.0 and town.properties == { "farbe": "rot" } and town.resource_path == NEW + "/areas/town_1.tres", "Its area too, custom properties keep their names")
	var zone := map.zone_types[0]
	_check(zone.name == "Wölfe" and zone.max_count == 7 and zone.min_distance == 11.0 and zone.monster[0].frequency == 3.0 and zone.monster[0].space_needed == 1.5, "And its spawn zone")
	_check(map.types[0].name == "Fence" and map.types[0].view_distance == 42.0 and map.types[0].scenes.size() > 0, "An adjusted shipped type gets its English name")
	var road := map.lines[0]
	_check(road.kind == TerrainLine.Kind.ROAD and road.points.size() == 2 and road.settings == { &"radius": 2.0, &"ground": 5, &"road_flatten": true, &"irregular": 0.25 }, "The road keeps its settings %s" % road.settings)
	_check(FileAccess.open(PROJECT + "/welt_map.res", FileAccess.READ).get_buffer(4).get_string_from_ascii() == "RSCC", "The map stays compressed")
	var oak := _fresh(NEW + "/asset_eiche.tres") as TerrainObjectType
	_check(oak.name == "Moos" and oak.category == TerrainObjectType.Category.TREE and oak.spacing == 2.8 and oak.get_meta(&"asset") == { "kind": "tree", "ident": "eiche", "key": PackedStringArray(["models", "spacing"]) }, "A type from terrain_assets.cfg stays connected to its entry %s" % oak.get_meta(&"asset"))
	var look := _fresh(NEW + "/appearance.tres") as TerrainAppearance
	_check(look.paving.is_equal_approx(Color(0.1, 0.2, 0.3)) and look.custom_items[0].name == "Holzweg" and look.custom_items[0].size == 3.0 and look.custom_items[0].loose and look.custom_items[0].get_meta(&"asset").kind == "ground", "Colors and custom grounds")
	var saved := _hashes(ROOM + "/backup")
	_check(saved.size() == before.size() - 1 and saved.keys().all(func(f: String) -> bool: return saved[f] == before[f]), "The backup holds all touched files (%d)" % saved.size())
	_check(not _new().plan(), "Afterwards there is nothing left to do")
	var stored := {}
	for script: GDScript in [TerrainWorld, TerrainData, TerrainLine, TerrainAppearance, TerrainGroundType, TerrainObjectType, TerrainFoliageType, TerrainGrassType, TerrainDecalType, TerrainArea, TerrainSpawnZone, TerrainSpawnEntry, TerrainConnector, TerrainFloater]:
		for p in script.get_script_property_list():
			if p.usage & PROPERTY_USAGE_STORAGE:
				stored[String(p.name)] = true
	_check(Names.PROPERTIES.values().filter(func(n: String) -> bool: return not stored.has(n)).is_empty(), "Every new property name exists %s" % [Names.PROPERTIES.values().filter(func(n: String) -> bool: return not stored.has(n))])
	_check(Names.PATHS.values().filter(func(f: String) -> bool: return not FileAccess.file_exists("res://addons/terrain_editor/" + f)).is_empty(), "Every new file exists")


func _check_scenes() -> void:
	print("Scenes")
	_convert()
	for file: String in ["/welt.tscn", "/gepackt.scn", "/tag.tscn"]:
		var scene := _fresh(PROJECT + file) as PackedScene
		var root_node := scene.instantiate()
		var world := root_node.get_node("TerrainWelt") as TerrainWorld
		_check(world != null and world.data.heights[5] == 3.25 and world.appearance.resource_path == NEW + "/appearance.tres" and world.sea_wave_height == 0.7 and world.grid_size == 16, "%s: the world has its map and settings" % file)
		root.add_child(root_node)
		_check(world.player == root_node.get_node("Spieler") and world.player.is_in_group(&"player"), "  and its player")
		_check(world.grass_view_distance == (55.0 if file == "/tag.tscn" else 33.0), "  %s" % ("changes in an instanced scene are kept" if file == "/tag.tscn" else "and its view distance"))
		_check((root_node.get_node("Tor") as TerrainConnector).reach == 2.5, "  The connector too")
		root_node.free()
	_check(_text(PROJECT + "/tag.tscn").contains("farbe = 3") and _text(PROJECT + "/tag.tscn").contains("signal=\"area_entered\""), "Properties of the game's own scripts stay, connected signals follow")


func _check_scripts() -> void:
	print("Scripts")
	var m := _convert()
	_check(_text(PROJECT + "/spiel.gd") == "var a = load(\"%s/areas/town_1.tres\")\nvar b = \"%s/zones\"\nvar c = \"%s_alt/x.tres\"\nvar d = \"%s\"\nvar e = a.kopf.hoehe\n" % [NEW, NEW, OLD, NEW], "Paths change, similar names stay")
	var own := _text(PROJECT + "/eigen.gd")
	_check(own == "extends Node\n@export var farbe := 0\n@onready var terrain: TerrainWorld = $\"../TerrainWelt\"\n\nfunc _an(gebiet: TerrainArea) -> void:\n\tif gebiet.kind == TerrainArea.Kind.TOWN and terrain.ground_at(Vector3.ZERO) == &\"Meadow\":\n\t\tprint(gebiet.volume, gebiet.farbe)\n\tterrain.connect(\"water_entered\", _an)\n\tterrain.grass_view_distance = 20.0\n\tadd_to_group(\"player\")\n", "Classes, functions, signals, properties and ground names\n" + own)
	_check(m.hints.size() == 1 and m.hints[0].contains("eigen.gd") and m.hints[0].contains("farbe"), "What the game also uses itself is reported %s" % m.hints)


func _check_name_taken() -> void:
	print("Name already taken")
	_build_project()
	ResourceSaver.save(Gradient.new(), PROJECT + "/welt_map.res")
	var other := FileAccess.get_md5(PROJECT + "/welt_map.res")
	DirAccess.make_dir_recursive_absolute(NEW)
	FileAccess.open(NEW + "/appearance.tres", FileAccess.WRITE).store_string("something else")
	var m := _new()
	m.plan()
	_check(m.run().is_empty() and FileAccess.get_md5(PROJECT + "/welt_map.res") == other and FileAccess.file_exists(PROJECT + "/welt_map_3.res") and _text(NEW + "/appearance.tres") == "something else" and FileAccess.file_exists(NEW + "/appearance_2.tres"), "Existing files are not overwritten")
	_check(_text(PROJECT + "/welt.tscn").contains(m.moves[PROJECT + "/welt_karte.res"]), "The scene knows the name that was free")


func _check_failure() -> void:
	print("Failure halfway")
	_build_project()
	DirAccess.make_dir_recursive_absolute(NEW + "/zones/zone_1.tres") # A folder where the file should go.
	var before := _hashes(PROJECT)
	var m := _new()
	m.plan()
	var error := m.run()
	_check(not error.is_empty() and _hashes(PROJECT) == before, "Everything is back as it was: %s" % error)
	_clear(NEW)
	m = _new()
	m.plan()
	_check(m.run().is_empty() and m.backup.ends_with("backup_2"), "The next attempt works and keeps the first backup")


func _check_config() -> void:
	print("terrain_assets.cfg")
	var old := "[mauer/burg] ; Notiz\nname = \"Mauer\"\nmodelle = [\"mauer/a.glb\",\n\t\"b.glb\"]\nenden = \"gerade\"\nstandort = \"hang_aufrecht\"\n\n; Automatisch eingetragen. Stimmt die Art? Sonst hier ändern.\n[boden/weg]\ntextur = \"weg.png\"\nkachel = 2.0\n[ignorieren]\ndateien = [\"baum/*\"]\n[mitgeliefert]\nausblenden = [\"baum\", \"mauer/zaun\", \"pflanze/hang*\",\n\t\"foliage/Gänseblümchen\"]\nbehalten = \"baum/laubbaum\"\n"
	var new := Migration.convert_config(old)
	_check(new == "[wall/burg] ; Notiz\nname = \"Mauer\"\nmodels = [\"mauer/a.glb\",\n\t\"b.glb\"]\nends = \"straight\"\nlocation = \"slope_upright\"\n\n; Added automatically. Is the kind right? If not, change it here.\n[ground/weg]\ntexture = \"weg.png\"\ntile = 2.0\n[ignore]\nfiles = [\"baum/*\"]\n[included]\nhide = [\"tree\", \"wall/fence\", \"plant/slope*\",\n\t\"foliage/daisies\"]\nkeep = \"tree/broadleaf_tree\"\n", "Words become English, names, ids and paths stay")
	_check(Migration.convert_config(new) == new, "A second time changes nothing")
	var words := Migration.WORDS.values()
	_check(words.all(func(w: String) -> bool: return words.count(w) == 1 and not Migration.WORDS.has(w)), "Every word is unique")
	var shipped := Import.bundled_assets()
	_check(shipped.size() == 52 and Migration.NAMES.values().all(func(n: String) -> bool: return shipped.keys().any(func(k: String) -> bool: return k.ends_with("/" + Import.ident_of(n)))), "Every new name belongs to a shipped asset")
	_convert()
	_check(_text(PROJECT + "/" + Migration.CONFIG) == Import.HEAD + "\n[tree/eiche]\nmodels = \"%s/x.glb\"\n" % NEW, "The instructions are replaced, paths follow")
