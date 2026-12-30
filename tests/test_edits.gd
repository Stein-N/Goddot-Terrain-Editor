extends "res://tests/test_web_maps.gd"
## Checks what only existed in Godot before and now also works on the tablet: your own textures and models, settings of types, new
## maps next to the old one, connectors and building sites. Everything goes to Godot and back as over the network.
## Usage: godot --headless --path . --script res://tests/test_edits.gd

const Tablet := preload("res://addons/terrain_editor/terrain_tablet.gd")
const Edits := preload("res://addons/terrain_editor/terrain_edits.gd")
const W := Brush.Tool

var _scene: Node3D
var _tablet: Tablet
var _map: TerrainWorld
var _house: Node3D


func _run() -> void:
	_build_scene()
	_check_grounds()
	_check_types()
	_check_models()
	_check_new_map()
	_check_house()
	_check_restart()
	_check_broken()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


#region Godot and the tablet

## A map and a house with a connector at its door.
func _build_scene() -> void:
	_scene = Node3D.new()
	_scene.name = "Town"
	_map = TerrainWorld.new()
	_map.name = "Map"
	_map.data = TerrainData.create_new(64)
	_scene.add_child(_map)
	_house = MeshInstance3D.new()
	_house.name = "House"
	_house.mesh = BoxMesh.new()
	_house.mesh.size = Vector3(6, 4, 6)
	_house.position = Vector3(-12, 2.5, -12)
	_scene.add_child(_house)
	var door := TerrainConnector.new()
	door.name = "Door"
	door.position = Vector3(0, -2.5, 3)
	_house.add_child(door)
	root.add_child(_scene)
	for n: Node in [_map, _house, door]:
		n.owner = _scene
	_map.add_to_group(&"terrain_world_editor") # Only happens by itself in the editor.
	_tablet = Tablet.new()
	root.add_child(_tablet)
	_tablet._terrain = _map


func _fetch() -> Node:
	var e: Node = load("res://web/web_editor.tscn").instantiate()
	root.add_child(e)
	e._write(e.UNSENT, PackedByteArray())
	e._set_on_ground(e._take_package(_tablet._answer("GET", "/godot/map", PackedByteArray()).content, false))
	return e


## Sends everything the way the page does and returns the text from Godot.
func _send(e: Node) -> String:
	for w: RefCounted in e._worlds:
		w.sent_at = w.strokes
	e._edits.mark_sent()
	e._sent_objects = e._objects.moved_items()
	var a: Dictionary = JSON.parse_string(_tablet._answer("POST", "/godot/map", e._response()).content.get_string_from_utf8())
	e._command("sent", JSON.stringify({ states = a.get("states", {}), renamed = a.get("renamed", {}) }))
	return a.text


func _files(list: Dictionary) -> String:
	return JSON.stringify(list.keys().map(func(n: String) -> Dictionary: return { name = n, data = Marshalls.raw_to_base64(list[n]) }))


func _png(color: Color) -> PackedByteArray:
	var image := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image.save_png_to_buffer()


func _glb(height: float) -> PackedByteArray:
	var node := Node3D.new()
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.mesh.size = Vector3(1, height, 1)
	m.position.y = height * 0.5
	node.add_child(m)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	document.append_from_scene(node, state)
	node.free()
	return document.generate_buffer(state)

#endregion


func _check_grounds() -> void:
	print("Grounds")
	var e := _fetch()
	e._options.choose(W.ROAD)
	e._take_files("new_ground", _files({ "old_planks.png": _png(Color.BROWN) }))
	e._options.act("texture/8/size", 3.5, true)
	e._options.act("texture/8/loose", true)
	e._options.act("with_curb", true)
	e._take_files("new_curb", _files({ "red_stones.png": _png(Color.RED) }))
	var stones := TerrainAppearance.CURB + TerrainAppearance.CURB_FIXED
	e._options.act("texture/%d/relief" % stones, 0.5, true)
	e._options.act("property/x")
	e._options.act("appearance")
	e._options.act("property/meadow", "#ff0000", true)
	_check(e._options.surface_kind == 8 and e._unsent and _map.appearance == null, "A road from an image on the tablet")
	_drag(e, [Vector2(-20, 20), Vector2(0, 22), Vector2(20, 20)])
	var text := _send(e)
	var a := _map.appearance
	_check(text == "The changes are in Godot." and a and a.custom_entry(8) and a.custom_entry(8).name == "Old Planks" and a.custom_entry(8).size == 3.5 and a.custom_entry(8).loose and a.custom_entry(8).texture_image.get_width() == 32, "It arrives with texture and settings: %s" % text)
	_check(a and a.custom_entry(stones) and a.custom_entry(stones).name == "Red Stones" and a.custom_entry(stones).relief == 0.5 and a.custom_entry(stones).texture_image and _map.data.lines[0].settings[&"curb"] == 16 and _map.data.road_curb.has(16), "So does a curb of one's own")
	_check(a and a.meadow == Color.RED and _map.data.lines.size() == 1 and _map.data.lines[0].settings[&"ground"] == 8, "So do the colors and the road made of it")
	_check(not e._unsent and _send(e) != text, "Nothing is sent twice")
	e._command("undo", "")
	e._command("undo", "")
	e._command("undo", "")
	e._options.choose(W.GROUND)
	e._take_files("texture/1/texture_image", _files({ "mud.png": _png(Color.DIM_GRAY) }))
	e._command("undo", "")
	_check(e._terrain.appearance.meadow != Color.RED and e._terrain.appearance.textures[1] == null, "Undo takes back textures and colors")
	e._command("redo", "")
	_send(e)
	_check(a.textures[1] != null and a.textures[1].get_width() == 32 and a.meadow != Color.RED, "Then Godot gets the last state")
	e.free()


func _check_types() -> void:
	print("Settings of types")
	var e := _fetch()
	e._options.choose(W.FOLIAGE)
	var type: TerrainFoliageType = e._options.foliage_active
	var before := type.wind
	e._options.act("edit/wind", 0.95, true)
	e._options.act("inspect")
	_check(e._options.list().any(func(c: Dictionary) -> bool: return c.id == "property/view_distance"), "The tablet shows all properties that the inspector has")
	e._options.act("property/shadow", true)
	_send(e)
	_check(is_equal_approx(type.wind, 0.95) and type.shadow and not e._unsent, "They arrive")
	type.wind = before
	type.shadow = false
	e.free()


func _check_models() -> void:
	print("Your own models")
	var e := _fetch()
	e._options.choose(W.OBJECT)
	e._take_files("new_type", _files({ "stone_lamp.glb": _glb(2.0) }))
	_check(e._options.pending != null and e._options.list().any(func(c: Dictionary) -> bool: return c.id == "new_type_preview"), "A new model waits for its preview image")
	e._take_files("new_type_preview", _files({ "lamp.png": _png(Color.YELLOW) }))
	var lamp: TerrainObjectType = e._options.type
	_check(lamp.name == "Stone Lamp" and e._options.types.has(lamp) and Preview.image_of(lamp) != null, "Then it can be chosen")
	e._take_files("media_add/scenes", _files({ "tall_lamp.glb": _glb(3.0) }))
	e._options.placed_randomize = false
	_drag(e, [Vector2(10, 10)])
	_check(e._terrain.data.types.has(lamp) and lamp.scenes.size() == 2, "And placed")
	var text := _send(e)
	var there := _map.data.types.filter(func(t: TerrainObjectType) -> bool: return t.name == "Stone Lamp")
	_check(there.size() == 1 and there[0] != lamp and there[0].scenes.size() == 2 and _map.data.objects[_map.data.types.find(there[0])].size() == TerrainData.STEP_SIZE, "It stands in Godot with both models: %s" % text)
	var key := Package.key_of(lamp)
	e._options.act("property/spacing", 4.5, true)
	_send(e)
	_check(not key.begins_with(Edits.NEW) and there[0].spacing == 4.5 and there[0].scenes.size() == 2, "Later changes reach the same type")
	_check(not _send(e).contains("does not exist"), "Godot keeps knowing it")
	e.free()


const Preview := preload("res://addons/terrain_editor/terrain_preview.gd")


func _check_new_map() -> void:
	print("New map next to the old one")
	var e := _fetch()
	e._options.choose(W.CONNECT)
	e._options.side = TerrainData.MapSide.EAST
	e._options.act("new_map")
	_check(e._worlds.size() == 2 and e._options._is_taken(TerrainData.MapSide.EAST) and _open(e) == 0, "It appears on the tablet and matches")
	e._command("undo", "")
	_check(e._worlds.size() == 1 and not e._options._is_taken(TerrainData.MapSide.EAST), "Undo removes it")
	e._command("redo", "")
	e._options.choose(W.RAISE)
	_drag(e, [Vector2(30, 0), Vector2(36, 0)])
	e._options.act("grid", 16)
	var text := _send(e)
	var found := _scene.find_children("*", "TerrainWorld", true, false)
	_check(found.size() == 2 and found[1].position == Vector3(64, 0, 0) and found[1].owner == _scene and found[1].data.heights.count(0.0) < found[1].data.heights.size(), "And in Godot, with what was painted there: %s" % text)
	_check(_map.grid_size == 16 and e._worlds[1].map == Tablet.ident(found[1]) and not e._unsent, "The grid size arrives too, and the tablet knows the new name")
	found[1].add_to_group(&"terrain_world_editor")
	_drag(e, [Vector2(31, 10), Vector2(36, 10)])
	_send(e)
	_check(Package.state(found[1].data) == Package.state(e._worlds[1].terrain.data), "Later strokes find it again")
	e.free()


func _check_house() -> void:
	print("House with a door")
	var e := _fetch()
	e._options.choose(W.ROAD)
	_drag(e, [Vector2(-11, -8.2), Vector2(-4, 0), Vector2(8, -4)])
	var l: TerrainLine = e._terrain.data.lines[-1]
	_check(l.has_connector(0) and l.connector[0] == "House/Door" and l.points[0].distance_to(Vector2(-12, -9)) < 0.05, "A road docks to it")
	e._options.choose(W.SELECTION)
	e._options.act("object", 0)
	var pose: Transform3D = e._objects.list[0].pose
	e._set_object(Transform3D(pose.basis, pose.origin + Vector3(-4, 0, 0)))
	l = e._terrain.data.lines[-1]
	_check(l.points[0].distance_to(Vector2(-16, -9)) < 0.05, "The road follows the house")
	e._command("undo", "")
	_check(e._terrain.data.lines[-1].points[0].distance_to(Vector2(-12, -9)) < 0.05 and e._objects.list[0].pose.is_equal_approx(pose), "One undo takes both back")
	e._command("redo", "")
	e._options.act("fit_ground")
	_check(absf(e._terrain.data.height_at(Vector2(-16, -12)) - 0.47) < 0.1, "The ground fits under it (%.2f m)" % e._terrain.data.height_at(Vector2(-16, -12)))
	var text := _send(e)
	_check(_house.position.x == -16.0 and _map.data.lines[-1].connector[0] == "House/Door" and Package.state(_map.data) == Package.state(e._terrain.data), "All of it arrives: %s" % text)
	e.free()


## The page was closed before anything was sent.
func _check_restart() -> void:
	print("Continuing after a restart")
	var e := _fetch()
	e._options.choose(W.TREE)
	e._take_files("new_type", _files({ "palm.glb": _glb(4.0), "palm.png": _png(Color.GREEN) }))
	e._options.act("placed_randomize", false)
	_drag(e, [Vector2(-5, 15)])
	e._options.choose(W.GROUND)
	e._take_files("new_ground", _files({ "ash.png": _png(Color.BLACK) }))
	e._write(e.UNSENT, e._response())
	var package: PackedByteArray = _tablet._answer("GET", "/godot/map", PackedByteArray()).content
	var later: Node = load("res://web/web_editor.tscn").instantiate()
	root.add_child(later)
	later._set_on_ground(later._take_package(package))
	var palm: Array = later._options.types.filter(func(t: TerrainObjectType) -> bool: return t.name == "Palm")
	_check(palm.size() == 1 and later._terrain.data.types.has(palm[0]) and palm[0].scenes.size() == 1 and later._terrain.appearance.custom_entry(9).name == "Ash", "New types and textures are still there")
	_send(later)
	_check(_map.data.types.any(func(t: TerrainObjectType) -> bool: return t.name == "Palm" and t.scenes.size() == 1) and _map.appearance.custom_entry(9).texture_image != null, "And can be sent")
	e._write(e.UNSENT, PackedByteArray())
	e.free()
	later.free()


func _check_broken() -> void:
	print("Broken and hostile content")
	var types := Package.all_types([_map.data] as Array[TerrainData])
	var key: String = types[0].keys()[0]
	var good := { types = [{ list = 0, key = key, name = "A", values = { &"spacing": 2.0 }, files = {}, preview = null }], grounds = [{ map = "x", changes = [[1, &"size", 2.0]] }] }
	_check(Edits.check(good, types) == "", "Correct content is accepted")
	var script := GDScript.new()
	for bad: Array in [["values", { &"script": script }], ["values", { &"scenes": [PackedScene.new()] }], ["values", { &"spacing": "2" }], ["values", { &"spacing": NAN }], ["values", { &"preview": "res://x.png" }], ["key", "res://evil.tres"], ["list", 7],
			["files", { &"scenes": [{ name = "a.tscn", bytes = PackedByteArray([1]) }] }], ["files", { &"script": [] }], ["files", { &"scenes": ["res://a.scn"] }], ["preview", { name = "a.gd", bytes = PackedByteArray() }]]:
		var content := good.duplicate(true)
		content.types[0][bad[0]] = bad[1]
		_check(Edits.check(content, types) != "", "Rejected: %s %s" % [bad[0], str(bad[1]).left(60)])
	for bad: Array in [[1, &"texture_image", script], [999, &"size", 2.0], [1, &"script", script], [1, &"type", null], [8, &"type", { values = { &"script": script }, files = {} }], [&"custom_items", []], [&"script", script], [1, &"size", INF]]:
		var content := good.duplicate(true)
		content.grounds[0].changes = [bad]
		_check(Edits.check(content, types) != "", "Rejected: %s" % str(bad).left(60))
	_check(Edits.file_from({ name = "a.glb", bytes = _png(Color.RED) }) == null and Edits.file_from({ name = "a.png", bytes = "nonsense, but long enough".to_utf8_buffer() }) == null, "A file with the wrong content is not read")
