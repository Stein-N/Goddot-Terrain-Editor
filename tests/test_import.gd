extends "res://tests/test_terrain.gd"
## Checks the import from the asset folder: reading the cfg, creating and updating types, reporting errors, suggesting new files.
## Works only in user://. The messages and buttons in the toolbar exist only in the editor.
## Usage: godot --headless --path . --script res://tests/test_import.gd

const Import := preload("res://addons/terrain_editor/terrain_import.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const BASIS := "user://test_import"
const MODEL := "res://addons/terrain_editor/models/"
const IMAGE := "res://addons/terrain_editor/objects/8_stones.png"

var _stored := PackedStringArray()


func _run() -> void:
	_tidy(BASIS)
	_check_objects()
	_check_follow_up()
	_check_errors()
	_check_grounds()
	_check_foliage_and_decals()
	_check_english()
	_check_suggestion()
	_check_orphaned()
	_check_hidden()
	_tidy(BASIS)
	Import.orphaned.clear()
	Import.hidden.clear()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _tidy(where: String) -> void:
	if not where.begins_with("user://") or not DirAccess.dir_exists_absolute(where):
		return
	for d in DirAccess.get_directories_at(where):
		_tidy(where.path_join(d))
	for d in DirAccess.get_files_at(where):
		DirAccess.remove_absolute(where.path_join(d))
	DirAccess.remove_absolute(where)


func _save(what: Resource, target: String) -> bool:
	_stored.append(target if target else what.resource_path)
	return ResourceSaver.save(what, target if target else what.resource_path) == OK


## An import in its own folder.
func _create_new(name_: String) -> Import:
	var i := Import.new()
	i.folder = BASIS.path_join(name_).path_join("assets")
	i.target_objects = BASIS.path_join(name_).path_join("objekte")
	i.target_foliage = i.target_objects.path_join("foliage")
	i.target_decal = i.target_objects.path_join("aufkleber")
	i.target_grass = i.target_objects.path_join("gras")
	i.target_appearance = i.target_objects.path_join("aussehen.tres")
	DirAccess.make_dir_recursive_absolute(i.folder)
	return i


func _cfg(i: Import, text: String) -> void:
	var d := FileAccess.open(i.cfg_path(), FileAccess.WRITE)
	d.store_string(text)


func _model(i: Import, destination: String, what := "wall_brick_1.tscn") -> void:
	DirAccess.make_dir_recursive_absolute(i.folder.path_join(destination).get_base_dir())
	DirAccess.copy_absolute(MODEL + what, i.folder.path_join(destination))


func _image(i: Import, destination: String, translucent := false, wide := 32) -> void:
	DirAccess.make_dir_recursive_absolute(i.folder.path_join(destination).get_base_dir())
	var b := Image.create_empty(wide, 32, false, Image.FORMAT_RGBA8)
	b.fill(Color(1, 0, 0, 0 if translucent else 1))
	b.fill_rect(Rect2i(8, 8, 16, 16), Color.GREEN)
	b.save_png(i.folder.path_join(destination))


func _start(i: Import) -> void:
	_stored.clear()
	i.run(_save)


func _check_objects() -> void:
	print("Objects")
	var i := _create_new("objekte")
	_start(i)
	_check(i.error.is_empty() and i.newly_found.is_empty() and _stored.is_empty(), "Without a cfg nothing happens")
	var m := _first_of("wall")
	_model(i, "burg/mauer_a.tscn", m)
	_model(i, "burg/mauer_b.tscn", m)
	_image(i, "burg/mauer.png")
	_model(i, "eiche_1.tscn", _first_of("broadleaf_tree"))
	_model(i, "eiche_2.tscn", _first_of("broadleaf_tree"))
	_cfg(i, """; Kommentar
[mauer/burgmauer]
name = "Alte Mauer"
modelle = ["burg/mauer_a.tscn", "burg/mauer_b.tscn"]
vorschau = "burg/mauer.png"

[baum/eiche] ; mit Muster
modelle = "eiche_*.tscn"
groesse = [1.4, 0.8]
""")
	_start(i)
	var wall := load(i.target_objects + "/asset_burgmauer.tres") as TerrainObjectType
	_check(i.error.is_empty() and wall != null and wall.name == "Alte Mauer" and wall.scenes.size() == 2 and wall.preview.ends_with("mauer.png"), "One wall from two models %s" % i.error)
	_check(wall.group() == TerrainObjectType.Category.WALL and wall.kind == TerrainObjectType.Kind.CHAIN and wall.vertical, "  with the defaults of a wall")
	var oak := load(i.target_objects + "/asset_eiche.tres") as TerrainObjectType
	_check(oak.scenes.size() == 2 and oak.kind == TerrainObjectType.Kind.SINGLE and is_equal_approx(oak.scale_min, 0.8) and is_equal_approx(oak.scale_max, 1.4) and oak.name == "Eiche", "One pattern finds both oaks, the size applies")
	_check(i.modified == PackedStringArray(["mauer/burgmauer", "baum/eiche"]) and i.newly_found.is_empty(), "Everything is assigned")
	_start(i)
	_check(_stored.is_empty() and i.modified.is_empty(), "The next time nothing is rewritten")
	_model(i, "eiche_3.tscn", _first_of("broadleaf_tree"))
	_start(i)
	_check(oak.scenes.size() == 3 and _stored.size() == 1, "A third one matches the pattern and is added by itself")


func _first_of(part: String) -> String:
	for d in DirAccess.get_files_at(MODEL):
		if d.contains(part) and d.get_extension() == "tscn":
			return d
	return ""


func _check_follow_up() -> void:
	print("Updating")
	var i := _create_new("nach")
	_model(i, "a.tscn", _first_of("wall"))
	_model(i, "b.tscn", _first_of("wall"))
	_cfg(i, "[mauer/wall]\nmodelle = [\"a.tscn\"]\nsichtweite = 80\n")
	_start(i)
	var t := load(i.target_objects + "/asset_wall.tres") as TerrainObjectType
	var d := TerrainData.create_new(64) # A map on which it already stands.
	d.types.append(t)
	t.auto_collision = false # Set in the toolbar.
	t.view_distance = 10.0
	_cfg(i, "[mauer/wall]\nname = \"Neu\"\nmodelle = [\"b.tscn\"]\nsichtweite = 80\n")
	_start(i)
	_check(d.types[0].scenes[0].resource_path.ends_with("b.tscn") and d.types[0].name == "Neu", "Maps get the new model")
	_check(not t.auto_collision and t.view_distance == 80.0, "What is in the cfg applies. The rest stays as it was set")
	DirAccess.rename_absolute(i.folder + "/b.tscn", i.folder + "/umbenannt.tscn")
	_cfg(i, "[mauer/wall]\nmodelle = [\"umbenannt.tscn\"]\n")
	_start(i)
	_check(load(i.target_objects + "/asset_wall.tres") == t and t.scenes[0].resource_path.ends_with("umbenannt.tscn"), "A renamed file stays the same type")
	_cfg(i, "[objekt/wall]\nmodelle = [\"umbenannt.tscn\"]\nreihe = false\n")
	_start(i)
	_check(i.error.is_empty() and t.group() == TerrainObjectType.Category.OTHER and t.kind == TerrainObjectType.Kind.SINGLE and not t.vertical, "Another kind converts it")


func _check_errors() -> void:
	print("Errors")
	var i := _create_new("fehler")
	_model(i, "a.tscn", _first_of("wall"))
	_cfg(i, "[mauer/gut]\nmodelle = [\"a.tscn\"]\n")
	_start(i)
	var head := "[mauer/gut]\nmodelle = [\"a.tscn\"]\n"
	for drop: Array in [
		["[mauer/x]\nmodelle = [\"weg.tscn\"]", "weg.tscn", "Missing file"],
		["[mauer/x]\nmodele = [\"a.tscn\"]", "Did you mean “models”", "Typo in the key"],
		["[mauern/x]\nmodelle = [\"a.tscn\"]", "Did you mean “wall”", "Typo in the kind"],
		["[mauer/x]\nmodelle = [\"a.tscn\"", "syntax error", "Forgotten bracket"],
		["[mauer/x]\nmodelle = [\"a.tscn\"]\nabstand = 500", "between 0.5 and 20", "Out of range"],
		["[mauer/x]\nmodelle = [\"a.tscn\"]\nsenkrecht = \"ja\"", "true or false", "Wrong value"],
		["[mauer/x]\nmodelle = [\"a.tscn\"]\nstandort = \"dach\"", "slope_upright", "Unknown word"],
		["[mauer/x]\nname = \"X\"", "“models” is missing", "Without a model"],
		["[baum/gut]\nmodelle = [\"a.tscn\"]", "already exists in line 1", "Duplicate ID"],
		["[mauer/Große Mauer]\nmodelle = [\"a.tscn\"]", "“grosse_mauer”", "Invalid ID"],
		["[mauer]\nmodelle = [\"a.tscn\"]", "[kind/id]", "Without an ID"],
	]:
		_cfg(i, head + drop[0] + "\n")
		_start(i)
		_check(i.error.size() == 1 and i.error[0].contains(drop[1]) and i.error[0].contains("Line 3") and not ResourceLoader.exists(i.target_objects + "/asset_x.tres") and _stored.is_empty() and i.newly_found.is_empty(), "%s: %s" % [drop[2], i.error])
	var t := load(i.target_objects + "/asset_gut.tres") as TerrainObjectType
	_cfg(i, "[mauer/gut]\nmodelle = [\"weg.tscn\"]\n")
	_start(i)
	_check(t.scenes.size() == 1 and i.error.size() == 1 and not Import.orphaned.has(t.resource_path), "On an error the existing type stays")


func _check_grounds() -> void:
	print("Grounds")
	var i := _create_new("grounds")
	var entry_line := "[%s/%s]\ntextur = \"%s\"\n"
	_cfg(i, entry_line % ["ground", "eins", IMAGE] + entry_line % ["ground", "zwei", IMAGE] + "kachel = 3\nausgefranst = true\n" + entry_line % ["slope", "wand", IMAGE])
	_start(i)
	var a := load(i.target_appearance) as TerrainAppearance
	_check(i.error.is_empty() and a.custom_items.size() == 2 and a.custom_items[1].name == "Zwei" and is_equal_approx(a.custom_items[1].size, 3.0) and a.custom_items[1].loose, "Two grounds in the shared appearance %s" % i.error)
	_check(a.custom_slopes.size() == 1 and is_equal_approx(a.custom_slopes[0].size, 6.0) and i.ground_textures.size() == 3, "And one slope texture")
	_cfg(i, entry_line % ["ground", "drei", IMAGE] + entry_line % ["ground", "zwei", IMAGE] + entry_line % ["ground", "eins", IMAGE] + "name = \"Umbenannt\"\n" + entry_line % ["slope", "wand", IMAGE])
	_start(i)
	_check(a.custom_items.map(func(b: TerrainGroundType) -> String: return b.name) == ["Umbenannt", "Zwei", "Drei"], "Reordered, each keeps its slot")
	_start(i)
	_check(_stored.is_empty(), "After that there is nothing left to do")
	var many := ""
	for k in 20:
		many += entry_line % ["ground", "b%d" % k, IMAGE]
	_cfg(i, many)
	_start(i)
	_check(i.error.size() == 7 and i.error[0].contains("16 slots") and a.custom_items.size() == 16, "More than 16 do not fit, and it says so")


func _check_foliage_and_decals() -> void:
	print("Foliage and decals")
	var i := _create_new("rest")
	_cfg(i, "[foliage/farn]\nbilder = [\"%s\"]\ndichte = 250\nhoehe = 0.8\nfarbe = \"#80ff00\"\nwaechst = \"unter_wasser\"\n[aufkleber/farn]\nbilder = [\"%s\"]\ngroesse = 2\nnass = true\n" % [IMAGE, IMAGE]
			+ "[gras/hafer]\nmodelle = [\"%sgrass_wheat_1.tscn\"]\ndichte = 9\nwind = 0.2\n" % MODEL)
	_start(i)
	var g := load(i.target_grass + "/asset_hafer.tres") as TerrainGrassType
	_check(g != null and g.models.size() == 1 and g.density == 9.0 and is_equal_approx(g.wind, 0.2) and g.name == "Hafer", "A grass model")
	var f := load(i.target_foliage + "/asset_farn.tres") as TerrainFoliageType
	var a := load(i.target_decal + "/asset_farn.tres") as TerrainDecalType
	_check(i.error.is_empty() and f.images.size() == 1 and f.density == 250.0 and f.where == TerrainFoliageType.Wo.UNDER_WATER and f.color.is_equal_approx(Color("#80ff00")), "Foliage %s" % i.error)
	_check(a.images.size() == 1 and a.size == 2.0 and a.wet, "A decal may have the same ID")


func _check_english() -> void:
	print("English words")
	var i := _create_new("englisch")
	_model(i, "a.tscn", _first_of("wall"))
	_cfg(i, "[tree/a]\nmodels = [\"a.tscn\"]\nsize = [0.5, 2]\nlocation = \"slope_upright\"\nview_distance = 70\n[foliage/b]\nimages = \"%s\"\ndensity = 9\ngrows = \"under_water\"\n[included]\nhide = [\"tree\", \"wall/fence\", \"plant/slope*\"]\nkeep = \"tree/broadleaf_tree\"\n" % IMAGE)
	_start(i)
	var a := load(i.target_objects + "/asset_a.tres") as TerrainObjectType
	_check(i.error.is_empty() and a.group() == TerrainObjectType.Category.TREE and is_equal_approx(a.scale_max, 2.0) and a.location == TerrainObjectType.Location.SLOPE_UPRIGHT and a.view_distance == 70.0, "A tree with English keys %s" % i.error)
	var b := load(i.target_foliage + "/asset_b.tres") as TerrainFoliageType
	_check(b.density == 9.0 and b.where == TerrainFoliageType.Wo.UNDER_WATER, "Foliage too")
	var english := Import.hidden.duplicate()
	_cfg(i, "[mitgeliefert]\nausblenden = [\"baum\", \"mauer/zaun\", \"pflanze/hang*\"]\nbehalten = \"baum/laubbaum\"\n")
	_start(i)
	_check(english.size() > 0 and english == Import.hidden, "Both hide the same")


func _check_suggestion() -> void:
	print("Suggestions")
	var i := _create_new("vorschlag")
	var m := _first_of("wall")
	_model(i, "Burg/Mauer_a.tscn", m)
	_model(i, "Burg/Mauer_b.tscn", m)
	_image(i, "Burg/Mauer.png")
	_model(i, "bäume/Große Eiche.tscn", _first_of("broadleaf_tree"))
	_model(i, "dinge/kiste7.tscn", m)
	_model(i, "graeser/hafer.tscn", "grass_wheat_1.tscn")
	_image(i, "boden/waldweg_color.png")
	_image(i, "boden/waldweg_normal.png")
	_image(i, "sonst/fleck.png", true)
	_image(i, "sonst/platte.png", false, 64)
	_model(i, "quellen/tief/alt.tscn", m)
	var beginning := "; Meine Notiz\n[ignorieren]\ndateien = [\"quellen/*\"]" # Without a line ending.
	_cfg(i, beginning)
	_start(i)
	_check(i.newly_found.size() == 8 and not i.newly_found.has("Burg/Mauer.png") and not i.newly_found.has("boden/waldweg_normal.png"), "8 files are new, preview image, normal map and ignored files do not count %s" % i.newly_found)
	var heading := i.add_entries()
	var target_value := ["grass/hafer", "wall/mauer", "tree/grosse_eiche", "object/kiste", "ground/waldweg", "decal/fleck", "ground/platte"]
	_check(heading.size() == target_value.size() and target_value.all(func(s: String) -> bool: return heading.has(s)), "Guessed: %s" % ", ".join(heading))
	var text := FileAccess.get_file_as_string(i.cfg_path())
	_check(text.begins_with(beginning + "\n") and text.contains("models = [\"Burg/Mauer_a.tscn\", \"Burg/Mauer_b.tscn\"]") and text.contains("preview = \"Burg/Mauer.png\""), "What was already in the cfg stays untouched")
	_start(i)
	# Godot does not import images in user://, so the grounds wait here.
	_check(i.error.is_empty() and i.newly_found.is_empty() and i.waiting and i.modified.size() == 4, "After that everything is assigned and the models are types %s %s" % [i.error, i.newly_found])
	_check((load(i.target_objects + "/asset_grosse_eiche.tres") as TerrainObjectType).name == "Große Eiche", "Umlauts stay in the name")
	_model(i, "Burg/Mauer_c.tscn", m)
	_start(i)
	_check(i.add_entries() == PackedStringArray(["wall/mauer_2"]), "An ID already taken is not used again")
	var empty := _create_new("leer")
	_check(empty.prepare_all() and FileAccess.get_file_as_string(empty.cfg_path()) == Import.HEAD, "A new cfg starts with the instructions")
	_start(empty)
	_check(empty.error.is_empty() and empty.entries.is_empty(), "  and they do not get in the way when reading")


func _check_orphaned() -> void:
	print("Entry deleted")
	var i := _create_new("weg")
	_model(i, "a.tscn", _first_of("wall"))
	_cfg(i, "[mauer/eins]\nmodelle = [\"a.tscn\"]\n[mauer/zwei]\nmodelle = [\"a.tscn\"]\n")
	_start(i)
	var path := i.target_objects + "/asset_zwei.tres"
	_cfg(i, "[mauer/eins]\nmodelle = [\"a.tscn\"]\n")
	_start(i)
	var list := Package.load_types("res://does_not_exist", i.target_objects, TerrainObjectType)
	_check(ResourceLoader.exists(path) and Import.orphaned.has(path) and list.size() == 1, "The type stays for the maps but is no longer in the selection")
	DirAccess.remove_absolute(i.cfg_path())
	_start(i)
	_check(Import.orphaned.is_empty(), "If the whole cfg is missing, nothing disappears")


func _check_hidden() -> void:
	print("Hiding included types")
	var i := _create_new("aus")
	var all := Import.bundled_assets()
	_check(all.size() == 52 and all.has_all(["tree/broadleaf_tree", "bridge/wooden_bridge", "foliage/daisies", "decal/puddle", "grass/wheat", "ground/meadow", "slope/rock_face"]), "All included ones have their own ID (%d)" % all.size())
	_cfg(i, "[mitgeliefert]\nausblenden = [\"baum\", \"Mauer/Zaun\", \"pflanze/hang*\", \"foliage/Gänseblümchen\", \"boden/erde\"]\nbehalten = \"baum/laubbaum\"\n")
	_start(i)
	var names := _names(TerrainObjectType.BUNDLED, TerrainObjectType)
	_check(i.error.is_empty() and names.has("Broadleaf tree") and names.has("Stone wall") and names.has("Ivy") and not ["Conifer", "Slope pine", "Fence", "Slope remote"].any(names.has), "Kinds, single ones and patterns, with an exception %s" % i.error)
	_check(_names(TerrainFoliageType.BUNDLED, TerrainFoliageType).size() == 4, "Umlauts work too")
	_check(Import.hidden.has(TerrainObjectType.CUSTOM_ITEMS + "/2_fence.tres"), "The customized version disappears with it")
	_check(Import.selectable("ground", [0, 1, 2]) == [0, 2] and Import.selectable("ground", [0, 1, 2], [1]) == [0, 1, 2] and Import.selectable("slope", [0, 1]) == [0, 1], "The ground is missing unless it is in use")
	var fence := load(TerrainObjectType.BUNDLED + "/2_fence.tres") as TerrainObjectType
	var d := TerrainData.create_new(64)
	var none: Array[TerrainData] = []
	_check(not Package.all_types(none)[0].has(fence.resource_path) and Package.all_types(none, true)[0].has(fence.resource_path), "It still comes back from the tablet intact")
	d.types.append(fence)
	_check(Package.all_types([d] as Array[TerrainData])[0].has(fence.resource_path), "Maps keep it")
	_model(i, "a.tscn", _first_of("wall"))
	_cfg(i, "[mitgeliefert]\nausblenden = true\n[mauer/meine]\nmodelle = [\"a.tscn\"]\n")
	_start(i)
	var rest := Package.load_types(TerrainObjectType.BUNDLED, i.target_objects, TerrainObjectType)
	_check(i.error.is_empty() and rest.size() == 1 and rest[0].name == "Meine", "All off, only the custom one is left")
	_check(Import.selectable("ground", [0, 1]) == [0, 1] and Import.selectable("ground", [0, 1, 8]) == [8], "Without a custom ground the included ones stay")
	for drop: Array in [
		["ausblenden = [\"baun\", \"gras\"]", "Did you mean “tree”", "Typo in the kind"],
		["hide = [\"tree/broadleaf_tre\", \"grass\"]", "Did you mean “tree/broadleaf_tree”", "Typo in the name"],
		["ausblende = true\nausblenden = \"gras\"", "Did you mean “hide”", "Typo in the key"],
		["ausblenden = \"gras\"\nbehalten = 3", "must be true or a list", "Wrong value"],
	]:
		_cfg(i, "[mitgeliefert]\n%s\n" % drop[0])
		_start(i)
		_check(i.error.size() == 1 and i.error[0].contains(drop[1]) and i.error[0].contains("Line 1") and Import.hidden.size() == 12, "%s: %s" % [drop[2], i.error])
	_cfg(i, "")
	_start(i)
	_check(Import.hidden.is_empty() and _names(TerrainObjectType.BUNDLED, TerrainObjectType).size() == 19, "Without the entry all are back")


func _names(folder: String, class_type: Script) -> Array:
	return Package.load_types(folder, "res://does_not_exist", class_type).map(func(t: Resource) -> String: return t.name)
