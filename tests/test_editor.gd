extends "res://tests/test_terrain.gd"
## Drives toolbar and plugin in the real editor: chooses every tool, paints with the mouse and undoes it.
## Both save files of their own, so the editor runs hidden in a throwaway project in user://.
## Usage: godot --headless --path . --script res://tests/test_editor.gd

const Tools := preload("res://addons/terrain_editor/terrain_tools.gd")
const ROOM := "user://test_editor"
const SIZE := 1000.0 ## Pixels of the view, which shows the whole map from above.

var _plugin: EditorPlugin
var _toolbar: Control
var _options: RefCounted ## See terrain_options.gd.
var _terrain: TerrainWorld
var _camera: Camera3D


func _run() -> void:
	if not Engine.is_editor_hint():
		quit(_start_editor())
		return
	await _open_scene()
	await _check_choice()
	await _check_strokes()
	await _check_rules()
	_check_settings()
	await _check_types()
	await _check_lines()
	await _check_river()
	await _check_points()
	await _check_joining()
	await _check_connector()
	await _check_maps()
	await _check_from_tablet()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


#region Throwaway project

func _start_editor() -> int:
	_clear(ROOM)
	_copy("res://addons/terrain_editor", ROOM + "/addons/terrain_editor")
	for file: String in ["test_terrain.gd", "test_editor.gd"]:
		DirAccess.make_dir_recursive_absolute(ROOM + "/tests")
		DirAccess.copy_absolute("res://tests/" + file, ROOM + "/tests/" + file)
	var project := FileAccess.open(ROOM + "/project.godot", FileAccess.WRITE)
	project.store_string("config_version=5\n\n[application]\n\nconfig/name=\"Terrain Editor Test\"\nconfig/features=PackedStringArray(\"4.8\")\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name=\"%s\"\n\n[editor_plugins]\n\nenabled=PackedStringArray(\"res://addons/terrain_editor/plugin.cfg\")\n" % (OS.get_user_data_dir().trim_prefix(OS.get_data_dir() + "/") + "/test_editor/user"))
	project.close()
	var where := ProjectSettings.globalize_path(ROOM)
	OS.execute(OS.get_executable_path(), ["--headless", "--path", where, "--import"])
	var output := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--editor", "--path", where, "--script", "res://tests/test_editor.gd"], output, true)
	var text: String = "\n".join(output)
	var broken := text.contains("SCRIPT ERROR") or not text.contains("checks passed")
	# Godot also reports everything that a hidden editor does not clean up when it is stopped like this.
	var follows := 0
	for line in text.split("\n"):
		follows = 3 if line.contains("SCRIPT ERROR") else follows - 1
		if follows > 0 or line.begins_with("  ok ") or line.begins_with("  ERROR ") or line.begins_with("- ") or line.contains("checks passed"):
			print(line)
	_clear(ROOM)
	return 1 if broken else code


func _copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for file in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from.path_join(file), to.path_join(file))
	for folder in DirAccess.get_directories_at(from):
		_copy(from.path_join(folder), to.path_join(folder))


func _clear(where: String) -> void:
	if not where.begins_with("user://") or not DirAccess.dir_exists_absolute(where):
		return
	var folder := DirAccess.open(where)
	folder.include_hidden = true
	for sub in folder.get_directories():
		_clear(where.path_join(sub))
	for file in folder.get_files():
		DirAccess.remove_absolute(where.path_join(file))
	DirAccess.remove_absolute(where)

#endregion

#region Mouse and map

func _open_scene() -> void:
	while EditorInterface.get_resource_filesystem().is_scanning():
		await process_frame
	var scene := Node3D.new()
	scene.name = "World"
	var terrain := TerrainWorld.new()
	terrain.name = "TerrainWorld"
	scene.add_child(terrain)
	terrain.owner = scene
	var packed := PackedScene.new()
	packed.pack(scene)
	ResourceSaver.save(packed, "res://world.tscn")
	scene.free()
	EditorInterface.open_scene_from_path("res://world.tscn")
	await _wait()
	_plugin = root.find_children("*", "EditorPlugin", true, false).filter(func(p: Node) -> bool: return p.get_script() != null)[0]
	_toolbar = _plugin._toolbar
	_options = _toolbar.options
	_terrain = EditorInterface.get_edited_scene_root().get_node("TerrainWorld")
	EditorInterface.edit_node(_terrain)
	var view := SubViewport.new()
	view.size = Vector2i.ONE * int(SIZE)
	root.add_child(view)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 64.0
	_camera.far = 500.0
	view.add_child(_camera)
	_camera.look_at_from_position(Vector3(0, 200, 0), Vector3.ZERO, Vector3.FORWARD)
	_camera.current = true
	await _wait()


func _wait(frames := 4) -> void:
	for i in frames:
		await process_frame


## A small map with a hill in the middle, so that there is something to smooth, to flatten and a slope.
func _new_map() -> TerrainData:
	var d := TerrainData.create_new(64)
	var n := d.points()
	for z in n:
		for x in n:
			var spacing := Vector2(x - n / 2, z - n / 2).length() * TerrainData.CELL
			d.heights[z * n + x] = 8.0 * (1.0 - smoothstep(2.0, 12.0, spacing))
	_terrain.data = d
	_toolbar.show_terrain(_terrain)
	return d


func _mouse(event: InputEventMouse, pos: Vector2, shift := false, ctrl := false) -> void:
	event.position = _camera.unproject_position(Vector3(pos.x, 0, pos.y))
	event.shift_pressed = shift
	event.ctrl_pressed = ctrl
	_plugin._forward_3d_gui_input(_camera, event)


func _button(pos: Vector2, pressed: bool, shift := false, ctrl := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	_mouse(event, pos, shift, ctrl)


## Presses at the first position, drags along the others and releases.
func _stroke(positions: Array[Vector2], shift := false, ctrl := false) -> void:
	_mouse(InputEventMouseMotion.new(), positions[0], shift, ctrl)
	_button(positions[0], true, shift, ctrl)
	for pos in positions:
		_mouse(InputEventMouseMotion.new(), pos, shift, ctrl)
		if _plugin.is_processing():
			_plugin._process(0.1)
	_button(positions[-1], false, shift, ctrl)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	_plugin._forward_3d_gui_input(_camera, event)


func _history() -> UndoRedo:
	var manager := _plugin.get_undo_redo()
	return manager.get_history_undo_redo(manager.get_object_history_id(_terrain))


## Everything that is painted. Fields that were only created but are still empty do not count.
func _state(d: TerrainData) -> Array:
	var filled := func(field: Variant, empty: Variant) -> Variant: return field if field.count(empty) < field.size() else null
	var out := [d.heights, d.ground_a, d.ground_b, d.lines.size(), filled.call(d.water, TerrainData.NO_WATER), filled.call(d.tint, 0), filled.call(d.slope_kind, 0)]
	for list: Array in [d.objects, d.decal, d.foliage]:
		for field: Variant in list:
			if field.size() and field.count(0) < field.size():
				out.append(field)
	return out.duplicate(true)


func _objects(d: TerrainData) -> int:
	return d.objects.reduce(func(sum: int, list: PackedFloat32Array) -> int: return sum + list.size() / TerrainData.STEP_SIZE, 0)


## The texts of all messages Godot shows at the bottom right.
func _messages() -> String:
	return "\n".join(EditorInterface.get_editor_toaster().find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))

#endregion

func _check_choice() -> void:
	print("- Choosing tools")
	_new_map()
	_check(_toolbar.get_parent().is_class("Node3DEditorViewportContainer"), "The toolbar lies over the 3D view")
	var buttons := 0
	for group: String in Tools.BUTTONS:
		var tools: Array = Tools.BUTTONS[group]
		_options.close()
		_part("_rail").get_child(Tools.BUTTONS.keys().find(group)).pressed.emit()
		await _wait(2)
		_check(_toolbar._tools.visible and _part("_tools").get_child_count() == tools.size(), "%s: the rail shows its tools" % group)
		for i in tools.size():
			buttons += 1
			_options.open = "tools"
			_toolbar.show_controls()
			_part("_tools").get_child(i).pressed.emit()
			await _wait(2)
			_check(_options.active_tool in tools[i] and not _toolbar._tools.visible and not _toolbar._help.text.is_empty(), "  %s can be chosen" % Tools.button_name(tools[i]))
			for w: int in tools[i]:
				if tools[i].size() > 1 and not _options.MODEL_TOOLS.has(w):
					_option(Tools.TOOLS[w][0]).pressed.emit()
					await _wait(2)
					_check(_options.active_tool == w, "    and switched to %s" % Tools.TOOLS[w][0])
	_check(buttons == 19, "There are 19 tools (%d)" % buttons)
	# Everything behind Build and Place is in one selection, the type decides which tool it is.
	for tools: Array in [Tools.BUILT, Tools.PLACED]:
		_options.choose(tools[0])
		for w: int in tools:
			_options.act("open", "pick")
			var t: TerrainObjectType = _options.types.filter(func(x: TerrainObjectType) -> bool: return Tools.tool_of(x) == w)[0]
			_toolbar.show_controls()
			_option(t.name).pressed.emit()
			await _wait(2)
			_check(_options.active_tool == w and _options.type == t and not _toolbar._pick.visible, "%s switches to %s and closes the selection" % [t.name, Tools.TOOLS[w][0]])
	_options.choose_button(W.WALL)
	_check(_options.active_tool == W.BRIDGE, "A button remembers the tool chosen last")
	await _check_rows()
	_options.choose_button(W.WALL)
	for view: Vector2 in [Vector2(1100, 700), Vector2(560, 420)]: # The hidden editor itself is tiny.
		var bad := PackedStringArray()
		for w: int in Tools.TOOLS:
			_options.choose(w)
			_options.panel = true
			_toolbar.show_controls()
			for i in 3: # Texts only know their height once they know their width.
				await process_frame
				_toolbar.size = view
				_toolbar._arrange()
			var parts: Array = [_toolbar._rail, _toolbar._strip, _toolbar._panel].map(func(p: Control) -> Rect2: return p.get_rect())
			if not parts.all(func(r: Rect2) -> bool: return Rect2(Vector2.ZERO, view).encloses(r)) or parts[0].intersects(parts[1]) or parts[0].intersects(parts[2]) or parts[1].intersects(parts[2]):
				bad.append("%s %s" % [Tools.TOOLS[w][0], parts])
		_check(bad.is_empty(), "In a view of %d × %d nothing overlaps or sticks out %s" % [view.x, view.y, bad])
	_options.panel = false
	_options.choose(W.LINE)
	_check(_options.panel, "Edit line opens its settings by itself")
	_options.choose(W.SEA)
	_check(not _options.panel, "  and closes them again")
	await _wait(2)
	_option("Pond").pressed.emit()
	await _wait(2)
	_check(_options.active_tool == W.LAKE and _options.pond and _option("Mud") != null, "Lake & sea: switches to the pond")
	_option("Lake").pressed.emit()
	await _wait(2)
	_check(_options.active_tool == W.LAKE and not _options.pond, "  and back")


## What a part of the toolbar contains.
func _part(name_: String) -> Control:
	return _toolbar._inside(_toolbar.get(name_))


## The button with this text in the toolbar.
func _option(text: String) -> Button:
	for k: Button in _toolbar.find_children("*", "Button", true, false):
		if k.text == text:
			return k
	return null


## What applies to all tools alike.
func _check_rules() -> void:
	print("- Rules")
	for w: int in Tools.PLACED:
		var d := _new_map()
		_options.choose(w)
		_options.placed_randomize = false
		await _wait(1)
		_mouse(InputEventMouseMotion.new(), Vector2(20, 20))
		_check(is_instance_valid(_terrain._object_preview), "%s: there is a preview before the click" % Tools.TOOLS[w][0])
		_stroke([Vector2(-20, 20), Vector2(20, 20)])
		_check(_objects(d) == 1 and Vector2(d.objects[0][0], d.objects[0][1]).distance_to(Vector2(20, 20)) < 0.1, "  one stands exactly where the mouse was released")
		_stroke([Vector2(20.5, 20)], true)
		_check(_objects(d) == 0, "  Shift removes it")
		_options.as_row = true
		_stroke([Vector2(-25, 20), Vector2(0, 20), Vector2(25, 20)])
		var amount := _objects(d)
		_stroke([Vector2(d.objects[0][0], d.objects[0][1])], true)
		_check(amount > 3 and _objects(d) == amount - 1, "  as a row too, there Shift removes one as well")
		_stroke([Vector2(-25, -20), Vector2(0, -10), Vector2(25, -20)], true, true)
		_check(_objects(d) > amount, "  Ctrl + Shift still draws in steps of 45°")
		_options.as_row = false
	var d := _new_map()
	for i in TerrainData.GRASS_MAX:
		d.grass_types.append(TerrainGrassType.new())
	_options.choose(W.GRASS)
	_options.grass_model = _options.grass_types[0]
	_stroke([Vector2(20, 20)])
	_options.grass_model = null
	_check(_messages().contains("%d grass models" % TerrainData.GRASS_MAX) and not d.grass_at(Vector2(20, 20)), "Too many grass models are reported")


func _check_strokes() -> void:
	print("- Painting and undoing")
	var across: Array[Vector2] = [Vector2(-9, 0), Vector2(-4, 0), Vector2(4, 1), Vector2(9, 0)]
	var lake: Array[Vector2] = [Vector2(-20, -20), Vector2(-20, -8)]
	var bank: Array[Vector2] = [Vector2(-25, -14), Vector2(-14, -14), Vector2(-14, -8)]
	for w: int in Tools.TOOLS:
		if w in [W.SELECTION, W.SLOPE_TEXTURE, W.LINE, W.CONNECT]:
			continue
		var d := _new_map()
		if w in [W.SHORE, W.ERASER]:
			_options.choose(W.LAKE if w == W.SHORE else W.TREE)
			_options.act("draw", "brush" if w == W.ERASER else "single")
			await _wait(1)
			_stroke(lake if w == W.SHORE else across)
			_options.as_brush = false
		_options.choose(w)
		await _wait(1)
		if w == W.ERASER:
			_options.sizes[W.ERASER] = 12.0 # Trees are strewn by chance, sometimes all of them stand beside a narrow stroke.
		var before := _state(d)
		_stroke(bank if w == W.SHORE else across)
		var after := _state(d)
		_history().undo()
		var undone := _state(d) == before
		_history().redo()
		_check(before != after and undone and _state(d) == after, "%s changes the map, undo and redo work%s" % [Tools.TOOLS[w][0], "" if before != after else " (nothing changed)" if undone else " (undo differs)"])


## What is set in the toolbar has to arrive at the brush.
func _check_settings() -> void:
	print("- Settings")
	var p: RefCounted = _options.Brush.new()
	_options.choose(W.RAISE)
	_options.sizes[W.RAISE] = 12.0
	_options.strengths[W.RAISE] = 30.0
	_options.apply(p, _terrain)
	_check(p.active_tool == W.RAISE and p.radius == 6.0 and is_equal_approx(p.strength, 0.3), "Size and strength")
	_options.apply(p, _terrain, true)
	_check(p.active_tool == W.SMOOTH and p.radius == 6.0, "Ctrl smooths with the same size")
	_options.choose(W.SEA)
	_options.apply(p, _terrain, true)
	_check(p.active_tool == W.SHORE, "At the sea it smooths the shore")
	_options.choose(W.WALL)
	_options.apply(p, _terrain)
	_check(p.active_tool == W.ROW and p.type.group() == TerrainObjectType.Category.WALL, "Walls are placed as a row")
	_options.choose(W.LAKE)
	_options.pond = true
	_options.apply(p, _terrain)
	_check(p.pond and p.depth == _options.pond_depth.depth, "A pond has its own depth")
	_options.act("pond_upright", true)
	_options.apply(p, _terrain)
	_check(p.pond_upright and _options.list().any(func(c: Dictionary) -> bool: return c.id == "pond_upright" and c.on), "  and vertical walls if wanted")
	_options.act("pond_upright", false)
	_options.pond = false


func image_texture(path: String, size: int) -> void:
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color.BROWN)
	image.save_png(path)


func _imported(path: String) -> void:
	for i in 300:
		if ResourceLoader.exists(path) and not EditorInterface.get_resource_filesystem().is_scanning():
			return
		await process_frame


## Included types stay as they are, changes and new types go into the user's own folder.
func _check_sets(a: TerrainAppearance) -> void:
	var choice := func(id: String) -> Array:
		var found: Array = _options.list().filter(func(c: Dictionary) -> bool: return c.id == id)
		return found[0].items.map(func(i: Dictionary) -> String: return i.text) if found else []
	_check(choice.call("ground_set").is_empty(), "Without sets the selection is one list")
	_toolbar.take_paths(PackedStringArray(["res://planks.png"]), "new_ground", "texture")
	_options.act("texture/8/group", "Harbor")
	_check(choice.call("ground_set") == ["All", "Included", "Harbor"] and "Planks" in choice.call("surface_kind") and "Paving" in choice.call("surface_kind"), "A set appears above it")
	_options.act("ground_set", "Harbor")
	_check(choice.call("surface_kind") == ["Planks"] and _options.surface_kind == 8, "Then only its types are listed")
	_toolbar.take_paths(PackedStringArray(["res://planks.png"]), "new_ground", "texture")
	_check(a.custom_entry(9).group == "Harbor" and choice.call("surface_kind").size() == 2, "New ones join it")
	_options.act("ground_set", _options.INCLUDED)
	_check("Planks" not in choice.call("surface_kind") and "Paving" in choice.call("surface_kind") and _options.surface_kind == 9 and _options.view().picked.text == a.custom_entry(9).name and _options.view().picked.image, "The chosen type stays while looking around")
	_history().undo()
	_history().undo()
	_history().undo()
	_check(a.custom_entry(8) == null and choice.call("ground_set").is_empty(), "Without its types the set is gone")
	_options.act("surface_kind", 6)


## Of many tiles only four rows are visible, the rest scrolls.
func _check_rows() -> void:
	var before := _terrain.appearance
	var view: Vector2 = _toolbar.size
	_terrain.appearance = TerrainAppearance.new()
	for i in 40:
		var t := TerrainGroundType.new()
		t.name = "Way %d" % i if i % 5 else "A way with a long name %d" % i
		_terrain.appearance.set_custom(_terrain.appearance.free_slot(), t)
	_options.choose(W.ROAD)
	_options.act("open", "pick")
	for height: float in [900, 420]:
		_toolbar.size = Vector2(1100, height)
		_toolbar.show_controls()
		await _wait(6)
		var tiles: ScrollContainer = _toolbar._tiles.values()[0]
		var next_row: float = tiles.get_child(0).get_child(16).position.y
		_check(tiles.size.y <= next_row and (height < 900 or tiles.size.y > next_row - 10.0), "At most four rows at a time (%d of %d)" % [tiles.size.y, next_row])
		_check(_part("_pick").get_combined_minimum_size().y <= _toolbar._pick.get_child(0).size.y + 1.0, "  and only the tiles scroll")
		tiles.scroll_vertical = 150
		_toolbar.show_controls()
		await _wait(6)
		_check(_toolbar._tiles.values()[0] != tiles and _toolbar._tiles.values()[0].scroll_vertical == 150, "  which stay where they are")
	_options.close()
	_terrain.appearance = before
	_toolbar.size = view


func _check_curbs(a: TerrainAppearance) -> void:
	var ids := func() -> Array: return _options.list().map(func(c: Dictionary) -> String: return c.id)
	var brush := func() -> RefCounted:
		var p: RefCounted = _options.Brush.new()
		_options.apply(p, _terrain)
		return p
	_check("with_curb" in ids.call() and "curb_kind" not in ids.call() and brush.call().curb_kind == 0, "A road has no curb at first")
	_options.act("with_curb", true)
	_options.act("curb_kind", 5)
	_check(brush.call().curb_kind == 5 and _options.curb_width == 1.5 and "curb_width" in ids.call(), "Switched on, there is a choice, and each comes in its usual width")
	_options.act("curb_width", 0.8, true)
	_check(is_equal_approx(brush.call().curb_width, 0.8), "  that can be changed")
	_check("curb_height" in ids.call() and is_equal_approx(brush.call().curb_height, 0.15), "  and stands out from the road")
	_toolbar.take_paths(PackedStringArray(["res://planks.png"]), "new_curb", "texture")
	var slot := TerrainAppearance.CURB + TerrainAppearance.CURB_FIXED
	_check(_options.curb_kind == 16 and a.custom_entry(slot).name == "Planks" and is_equal_approx(_options.curb_width, 0.8), "A curb from a texture")
	var sets := func() -> Array:
		var found: Array = _options.list().filter(func(c: Dictionary) -> bool: return c.id == "curb_set")
		return found[0].items.map(func(i: Dictionary) -> String: return i.text) if found else []
	_check(sets.call().is_empty(), "  without sets at first")
	_options.act("texture/%d/group" % slot, "City")
	_options.act("curb_set", "City")
	_check(sets.call() == ["All", "Included", "City"] and _options.list().filter(func(c: Dictionary) -> bool: return c.id == "curb_kind")[0].items.size() == 1, "  curbs can be in sets as well")
	_options.act("curb_set", "")
	_options.act("texture/%d/relief" % slot, 0.0, true)
	_check(a.custom_entry(slot).relief == 0.0, "  with its own settings")
	_options.act("ground_remove/%d" % slot)
	_check(a.custom_entry(slot) == null and 16 not in a.curbs(), "  and removed")
	_options.act("with_curb", false)


func _check_types() -> void:
	print("- Types")
	_new_map()
	for sort: Array in [[W.WALL, "edit/long_axis", 1], [W.GRASS, "property/color", Color.RED], [W.FOLIAGE, "edit/wind", 0.9], [W.DECAL, "edit/opacity", 0.3]]:
		_options.choose(sort[0])
		if sort[0] == W.GRASS:
			_options.act("grass", 0)
		var file: String = _options.shown_type().resource_path
		var what := StringName(sort[1].get_slice("/", 1))
		var before: Variant = _options.shown_type().get(what)
		_options.act(sort[1], sort[2])
		var own: Resource = _options.shown_type()
		_check(file.begins_with("res://addons/") and own.resource_path.begins_with("res://terrain_objects/") and own.resource_path.get_file() == file.get_file() and load(own.resource_path).get(what) == own.get(what) and own.get(what) != before, "%s: changed in a copy" % own.resource_path.get_file())
		_history().undo()
		_check(own.get(what) == before, "  and undone")
	_options.choose(W.ROAD)
	image_texture("res://planks.png", 16)
	EditorInterface.get_resource_filesystem().scan()
	await _imported("res://planks.png")
	_toolbar.take_paths(PackedStringArray(["res://planks.png"]), "new_ground", "texture")
	var a := _terrain.appearance
	_check(_options.surface_kind == 8 and a.custom_entry(8).name == "Planks", "A road from a texture")
	_options.act("texture/8/size", 4.0, true)
	_options.act("texture/8/loose", true)
	_check(a.custom_entry(8).size == 4.0 and a.custom_entry(8).loose, "  with its own settings")
	_history().undo()
	_history().undo()
	_history().undo()
	_check(a.custom_entry(8) == null, "  and undone")
	await _check_curbs(a)
	_check_sets(a)
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	for w: int in [W.HEDGE, W.BUSH]:
		_options.choose(w)
		DirAccess.copy_absolute("res://addons/terrain_editor/models/bush.tscn", "res://mine_%d.tscn" % w)
		image.save_png("res://mine_%d.png" % w)
		_toolbar.take_paths(PackedStringArray(["res://mine_%d.tscn" % w]), "new_type", "models")
		_check(_options.type.resource_path == "res://terrain_objects/mine_%d.tres" % w and Tools.tool_of(_options.type) == w, "A new type stays under %s" % Tools.TOOLS[w][0])
	await _wait()


func _check_lines() -> void:
	print("- Editing lines")
	var d := _new_map()
	_options.choose(W.ROAD)
	_stroke([Vector2(-20, 20), Vector2(0, 20), Vector2(20, 20)], false, true)
	_check(d.lines.size() == 1, "A road")
	_options.choose(W.LINE)
	await _wait()
	_stroke([Vector2(0, 20)])
	_check(_options.line == d.lines[0], "A click selects it")
	_options.act("line/ground", 5)
	await create_timer(0.6).timeout
	_check(d.ground_at(Vector2(0, 20)) == 5 and d.lines[0].settings[&"ground"] == 5, "It can get another surface")
	_options.act("line/with_curb", true)
	await create_timer(0.6).timeout
	_check(_options.line == d.lines[0] and d.lines[0].settings[&"curb"] == _options.curb_kind and d.road_curb.has(_options.curb_kind | 3 << 5), "An existing road gets a curb")
	_options.act("line/curb_kind", 5)
	await create_timer(0.6).timeout
	_check(d.lines[0].settings[&"curb"] == 5 and d.lines[0].settings[&"curb_width"] == 1.5, "  and another one")
	_check(is_equal_approx(d.lines[0].settings[&"curb_height"], 0.15), "  as high as set")
	d.lines[0].settings.erase(&"curb_ratio") # As in a map from before.
	_options.act("line_new")
	await create_timer(0.3).timeout
	_check(is_equal_approx(d.lines[0].settings.get(&"curb_ratio", 0.0), TerrainAppearance.new().curb_ratio(5)), "  Fit to terrain lets its stones fit at junctions")
	_options.act("line/curb_height", 0.0)
	await create_timer(0.6).timeout
	_check(d.lines[0].settings[&"curb"] == 5 and d.lines[0].settings[&"curb_height"] == 0.0, "  or level")
	_options.act("line/with_curb", false)
	await create_timer(0.6).timeout
	_check(d.lines[0].settings[&"curb"] == 0 and d.road_edge.count(0) == d.road_edge.size(), "  and loses it again")
	var end_point := d.lines[0].points[-1]
	_stroke([end_point, end_point + Vector2(0, -3), end_point + Vector2(0, -6)])
	_check(d.lines[0].points[-1].distance_to(end_point + Vector2(0, -6)) < 0.5, "Its end can be dragged")
	_history().undo()
	_check(d.lines[0].points[-1].distance_to(end_point) < 0.01, "Undo puts it back")
	_key(KEY_ESCAPE)
	_stroke([Vector2(0, 20)])
	_key(KEY_DELETE)
	_check(_plugin._line_editor.existing.is_empty() and _options.line == null, "Delete removes it")
	_check(not _terrain.is_processing(), "Without sea nothing moves in the editor")
	_options.choose(W.SEA)
	_stroke([Vector2(-20, -20), Vector2(-10, -20), Vector2(0, -20)])
	await _wait()
	_check(d.water_kind.has(TerrainData.WaterKind.SEA) and _terrain.is_processing(), "With it the waves run")


func _road(a: Vector2, b: Vector2) -> TerrainLine:
	_options.choose(W.ROAD)
	_stroke([a, (a + b) * 0.5, b], false, true)
	return _terrain.data.lines[-1]


## Selects the line at this position.
func _select(at: Vector2) -> void:
	_options.choose(W.LINE)
	await _wait()
	_stroke([at])
	await _wait()


func _check_points() -> void:
	print("- Points, axes, frame")
	var d := _new_map()
	_road(Vector2(-20, 20), Vector2(20, 20))
	await _select(Vector2(-10, 20))
	_stroke([Vector2(-10, 20), Vector2(-10, 17), Vector2(-10, 14)])
	_check(d.lines[0].points.size() == 3 and d.lines[0].points[1].distance_to(Vector2(-10, 14)) < 0.3, "Dragging on the line adds a point")
	_stroke([Vector2(-10, 14)])
	_stroke([Vector2(-7, 14), Vector2(-5, 13), Vector2(-3, 12)])
	_check(d.lines[0].points[1].distance_to(Vector2(-6, 14)) < 0.3, "The X axis only moves it sideways %s" % d.lines[0].points[1])
	_stroke([Vector2(-3, 14), Vector2(-2, 14), Vector2(-1.77, 14)], false, true)
	_check(absf(d.lines[0].points[1].x + 5.0) < 0.05 or absf(d.lines[0].points[1].x + 4.5) < 0.05, "With Ctrl in steps of 50 cm %s" % d.lines[0].points[1])
	_key(KEY_DELETE)
	_check(d.lines[0].points.size() == 2, "Delete removes only the point")
	d = _new_map()
	_options.choose(W.ROAD)
	_options.as_outline = true
	_options.angular = true
	_stroke([Vector2(-26, 14), Vector2(-10, 24), Vector2(-6, 28)])
	_options.as_outline = false
	_options.angular = false
	_check(d.lines[0].is_closed(), "A rectangle")
	await _select(Vector2(-16, 14))
	_stroke([Vector2(-16, 21), Vector2(0, 21), Vector2(4, 18)])
	var bounds := Rect2(d.lines[0].points[0], Vector2.ZERO)
	for p in d.lines[0].points:
		bounds = bounds.expand(p)
	_check(bounds.is_equal_approx(Rect2(-6, 11, 20, 14)), "The cross of its frame moves it %s" % bounds)


func _check_joining() -> void:
	print("- Joining lines")
	var d := _new_map()
	_road(Vector2(-25, 20), Vector2(-8, 20))
	_road(Vector2(0, 20), Vector2(20, 20))
	await _select(Vector2(-16, 20))
	_options.act("connects")
	_stroke([Vector2(10, 20)])
	_check(d.lines.size() == 1 and not _options.connects, "Connecting turns two roads into one")
	d = _new_map()
	_road(Vector2(-25, 20), Vector2(25, 20))
	var side := _road(Vector2(5, -25), Vector2(5, 19))
	_check(side.junction_of(side.points.size() - 1) > 0 and side.points[-1].distance_to(Vector2(5, 20)) < 0.1, "A road drawn up to another one is joined there")
	side = _road(Vector2(-10, -25), Vector2(-10, 5))
	await _select(Vector2(-10, -10))
	_stroke([Vector2(-10, 5), Vector2(-10, 12), Vector2(-10, 19.4)])
	_check(d.lines[-1].junction_of(d.lines[-1].points.size() - 1) > 0, "So is one whose end is dragged there")
	_stroke([Vector2(-10, 20), Vector2(-10, 22), Vector2(-10, 25)])
	var moved := d.lines.filter(func(l: TerrainLine) -> bool: return Array(l.points).any(func(p: Vector2) -> bool: return p.distance_to(Vector2(-10, 25)) < 0.3))
	_check(moved.size() == 2, "The junction moves both")
	_options.act("detach")
	_stroke([Vector2(-10, 25), Vector2(-10, 18), Vector2(-10, 10)])
	moved = d.lines.filter(func(l: TerrainLine) -> bool: return Array(l.points).any(func(p: Vector2) -> bool: return p.distance_to(Vector2(-10, 10)) < 0.3))
	_check(moved.size() == 1, "Detached, only one")


## A road that starts at a connector follows it, in the same step.
func _check_connector() -> void:
	print("- Connector")
	var d := _new_map()
	var door := TerrainConnector.new()
	door.position = Vector3(-15, 0, 20)
	var scene := EditorInterface.get_edited_scene_root()
	scene.add_child(door)
	door.owner = scene
	await _wait()
	var l := _road(Vector2(-14, 21), Vector2(20, 20))
	_check(l.has_connector(0) and l.points[0].distance_to(Vector2(-15, 20)) < 0.05, "A road snaps to it")
	var undo := _plugin.get_undo_redo()
	undo.create_action("Move door", UndoRedo.MERGE_DISABLE, scene)
	undo.add_do_property(door, &"position", Vector3(-20, 0, 24))
	undo.add_undo_property(door, &"position", door.position)
	undo.commit_action()
	await create_timer(0.5).timeout
	await _wait()
	_check(d.lines[0].points[0].distance_to(Vector2(-20, 24)) < 0.05 and d.lines[0].points[-1].distance_to(Vector2(20, 20)) < 0.05, "It follows when the door moves, its other end stays")
	_history().undo()
	_check(d.lines[0].points[0].distance_to(Vector2(-15, 20)) < 0.05 and door.position.x == -15.0, "One undo takes both back")
	await _select(Vector2(0, 20))
	_stroke([Vector2(-15, 20), Vector2(-15, 23), Vector2(-15, 27)])
	_check(not d.lines[0].has_connector(0), "Dragged away it is free")
	_stroke([Vector2(-15, 27), Vector2(-15, 23), Vector2(-15, 21)])
	_check(d.lines[0].has_connector(0) and d.lines[0].points[0].distance_to(Vector2(-15, 20)) < 0.05, "Dragged back it snaps in again")
	door.free()


## A river can get everything afterwards that can be set while drawing it.
func _check_river() -> void:
	var d := _new_map()
	_options.choose(W.RIVER)
	_stroke([Vector2(-20, 24), Vector2(0, 24), Vector2(20, 24)], false, true)
	_options.choose(W.LINE)
	await _wait()
	_stroke([Vector2(0, 24)])
	await _wait()
	var choice: OptionButton = _part("_panel").find_children("*", "OptionButton", true, false)[0]
	choice.item_selected.emit(Brush.Depth.NATURAL)
	await create_timer(0.6).timeout
	await _wait()
	var varies: Array = _part("_panel").find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == "Varies")
	_check(d.lines[0].settings[&"depth_mode"] == Brush.Depth.NATURAL and varies.size() == 1, "The kind of depth of a river can be changed later")


## Files from the tablet become normal files of the project.
func _check_from_tablet() -> void:
	print("- From the tablet")
	image_texture("res://photo.png", 32)
	var photo := { name = "../photo.png", bytes = FileAccess.get_file_as_bytes("res://photo.png") }
	var image: Resource = _plugin._file_from_tablet(photo)
	_check(image is Texture2D and image.resource_path == "res://terrain_objects/from_tablet/photo.png" and FileAccess.file_exists(image.resource_path + ".import"), "An image is imported")
	_check(_plugin._file_from_tablet(photo).resource_path == image.resource_path, "The same one is not saved twice")
	var node := Node3D.new()
	var part := MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	node.add_child(part)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	document.append_from_scene(node, state)
	node.free()
	var model: Resource = _plugin._file_from_tablet({ name = "box.glb", bytes = document.generate_buffer(state) })
	_check(model is PackedScene and model.resource_path == "res://terrain_objects/from_tablet/box.glb", "So is a model")
	_check(_plugin._file_from_tablet({ name = "evil.glb", bytes = photo.bytes }) == null and not FileAccess.file_exists("res://terrain_objects/from_tablet/evil.glb"), "What cannot be read does not get into the project")
	await _wait()


func _check_maps() -> void:
	print("- Maps")
	var d := _new_map()
	_options.choose(W.CONNECT)
	_options.side = TerrainData.MapSide.EAST
	_options.act("new_map")
	await _wait()
	var worlds: Array = _plugin._maps_in(EditorInterface.get_edited_scene_root())
	_check(worlds.size() == 2 and _terrain.neighbor_on(TerrainData.MapSide.EAST).terrain == worlds[1], "A new map lies next to the old one")
	_options.holds_borders = true
	_options.choose(W.RAISE)
	_stroke([Vector2(30, 0), Vector2(31, 0)])
	var n := d.points()
	_check(d.heights[64 * n + n - 1] > 0.1 and is_equal_approx(d.heights[64 * n + n - 1], worlds[1].data.heights[64 * n]), "Its edge follows a stroke")
	_options.holds_borders = false
	_options.act("map_size", 128)
	_check(_terrain.data.size == 128, "The size changes")
	_history().undo()
	_check(_terrain.data.size == 64, "And back")
