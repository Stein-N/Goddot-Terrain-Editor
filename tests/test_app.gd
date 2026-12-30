extends SceneTree
## Checks the app for iPad and iPhone on the PC: custom models in full shape, the cache and the way there and back.
## Usage: godot --headless --path . --script res://tests/test_app.gd

const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const Store := preload("res://addons/terrain_editor/terrain_store.gd")
const Template := preload("res://addons/terrain_editor/terrain_template.gd")
const Tablet := preload("res://addons/terrain_editor/terrain_tablet.gd")
const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const AppBuild := preload("res://tools/build_app.gd")
const Storage := preload("res://app/app_storage.gd")

var _error := 0
var _count := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_bundled_items()
	_check_materials()
	_check_package()
	_check_symbols()
	_check_storage()
	await _check_flow()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check(good: bool, what: String) -> void:
	_count += 1
	if not good:
		_error += 1
	print("  %s  %s" % ["ok    " if good else "ERROR", what])


func _texture_image(color: Color, rim := 16) -> ImageTexture:
	var image := Image.create_empty(rim, rim, false, Image.FORMAT_RGB8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _image_from(store: Store) -> Callable:
	return func(name_: String) -> Texture2D: return Package._texture_of(store.content[name_]) if name_ else null


## Does the same shape arrive? What gets compared is what is drawn in the end.
func _equal(a: Template, b: Template) -> bool:
	if a.meshes.size() != b.meshes.size() or not a.bounds.is_equal_approx(b.bounds):
		return false
	for i in a.meshes.size():
		if not a.mesh_layers[i].is_equal_approx(b.mesh_layers[i]) or a.meshes[i].get_surface_count() != b.meshes[i].get_surface_count():
			return false
		for k in a.meshes[i].get_surface_count():
			var x := a.meshes[i].surface_get_arrays(k)
			var y := b.meshes[i].surface_get_arrays(k)
			if x[Mesh.ARRAY_VERTEX].size() != y[Mesh.ARRAY_VERTEX].size() or (x[Mesh.ARRAY_TEX_UV] == null) != (y[Mesh.ARRAY_TEX_UV] == null) or (x[Mesh.ARRAY_COLOR] == null) != (y[Mesh.ARRAY_COLOR] == null):
				return false
			if Template.lod_tiers(a.meshes[i], k).size() != Template.lod_tiers(b.meshes[i], k).size():
				return false
			var m := a.meshes[i].surface_get_material(k)
			var n := b.meshes[i].surface_get_material(k)
			if (m == null) != (n == null) or (m and m.get_class() != n.get_class()):
				return false
			if m is BaseMaterial3D and (m.albedo_color != n.albedo_color or m.vertex_color_use_as_albedo != n.vertex_color_use_as_albedo or m.transparency != n.transparency or m.cull_mode != n.cull_mode or m.roughness != n.roughness):
				return false
	return true


func _check_bundled_items() -> void:
	print("There and back")
	var store := Store.new()
	var bad := PackedStringArray()
	var amount := 0
	for file in ResourceLoader.list_directory("res://addons/terrain_editor/models"):
		if file.get_extension() != "tscn":
			continue
		var scene := load("res://addons/terrain_editor/models/" + file) as PackedScene
		var name_ := store.put_model(scene)
		var create_new := Store.build_model(store.content[name_], _image_from(store)) if name_ else null
		var previous := Template.new(scene)
		previous.supplement_lods()
		amount += 1
		if create_new == null or not _equal(previous, Template.new(create_new)):
			bad.append(file)
	_check(amount > 20 and bad.is_empty(), "All %d included models survive the journey %s" % [amount, ", ".join(bad)])


func _check_materials() -> void:
	print("Materials")
	var store := Store.new()
	var shader := ShaderMaterial.new()
	shader.shader = Shader.new()
	shader.shader.code = "shader_type spatial;\n#include \"res://addons/terrain_editor/shader/color_space.gdshaderinc\"\nuniform vec4 tone : source_color = vec4(1.0);\nuniform sampler2D pattern;\nvoid fragment() { ALBEDO = tone.rgb * texture(pattern, UV).rgb; }\n"
	shader.set_shader_parameter(&"tone", Color.RED)
	shader.set_shader_parameter(&"pattern", _texture_image(Color.WHITE))
	var default_kind := StandardMaterial3D.new()
	default_kind.albedo_texture = _texture_image(Color.BLUE, 2048)
	default_kind.normal_enabled = true
	default_kind.normal_texture = _texture_image(Color(0.5, 0.5, 1.0))
	default_kind.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	default_kind.uv1_scale = Vector3(2, 3, 1)
	var root_node := Node3D.new()
	for m: Material in [shader, default_kind]:
		var part := MeshInstance3D.new()
		part.mesh = BoxMesh.new()
		part.material_override = m
		part.position = Vector3(root_node.get_child_count() * 2.0, 0.5, 0)
		root_node.add_child(part)
		part.owner = root_node
	var script_ := GDScript.new()
	script_.source_code = "extends Node3D\n"
	script_.reload()
	root_node.set_script(script_)
	var scene := PackedScene.new()
	scene.pack(root_node)
	root_node.free()
	var name_ := store.put_model(scene)
	_check(name_.length() == 64 and store.images_in[name_].size() == 3 and store.content.size() == 4, "Model and images are stored separately")
	var node_ref := Store.build_model(store.content[name_], _image_from(store)).instantiate()
	_check(node_ref.get_script() == null, "Scripts stay in Godot")
	var a := (node_ref.get_child(0) as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
	_check(a and a.shader.code == shader.shader.code and a.get_shader_parameter(&"tone") == Color.RED and a.get_shader_parameter(&"pattern") is Texture2D, "Custom shader with values and image")
	var b := (node_ref.get_child(1) as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	_check(b and b.albedo_texture.get_width() == Store.IMAGE_RIM and b.normal_enabled and b.normal_texture and b.transparency == default_kind.transparency and b.uv1_scale == default_kind.uv1_scale, "Standard material with reduced images")
	node_ref.free()
	_check(store.put_model(scene) == name_ and store.content.size() == 4, "Without changes the checksum stays the same")
	_check(Store.build_model("Nonsense, not a model".to_utf8_buffer(), _image_from(store)) == null and Store.build_model(Store.wrap_up([{ pose = 3 }]), _image_from(store)) == null, "Broken data yields no model")
	var parts: Dictionary = bytes_to_var(store.fetch(PackedStringArray([name_, "does not exist"])))
	_check(parts.size() == 1 and Store.sum_total(parts[name_]) == name_, "Only what exists is delivered")


func _check_package() -> void:
	print("Package for the app")
	var tower := TerrainObjectType.new()
	tower.name = "Eigener Turm"
	tower.scenes = [load("res://addons/terrain_editor/models/bush.tscn"), null]
	var flower := TerrainFoliageType.new()
	flower.name = "Eigene Blume"
	flower.images = [_texture_image(Color.YELLOW)]
	var d := TerrainData.create_new(64)
	d.types = [tower]
	d.objects = [PackedFloat32Array(range(TerrainData.STEP_SIZE))]
	d.foliage_types = [flower]
	var density := PackedByteArray()
	density.resize(d.points() * d.points())
	d.foliage = [density]
	var t := TerrainWorld.new()
	t.data = d
	t.appearance = TerrainAppearance.new()
	t.appearance.assign(TerrainData.Ground.DIRT, &"texture_image", _texture_image(Color.ORANGE, 64))
	root.add_child(t)
	var worlds: Array[Dictionary] = [{ terrain = t, name = "Map", map = "a|b", pos = Vector3.ZERO }]
	var store := Store.new()
	var bytes := Package.pack(worlds, {}, store)
	var parts := Package.split_into(bytes)
	_check(parts.size() >= 3 and parts.keys().all(func(k: String) -> bool: return store.content[k].size() == parts[k]), "The package lists all parts with their size (%d)" % parts.size())
	_check(Package.split_into(Package.pack(worlds)).is_empty(), "The browser still gets everything at once")
	var asked := {}
	var p := Package.unpack(bytes, func(name_: String) -> PackedByteArray:
		asked[name_] = true
		return store.content[name_])
	_check(p.error == "" and asked.keys().all(func(k: String) -> bool: return parts.has(k)), "Nothing is needed that was not listed %s" % p.error)
	var create_new: TerrainObjectType = p.maps[0].data.types[0]
	_check(create_new.name == "Eigener Turm" and create_new.scenes.size() == 1 and Template.new(create_new.scenes[0]).triangles() == Template.new(tower.scenes[0]).triangles(), "The real model instead of a box")
	_check(p.maps[0].data.foliage_types[0].images[0] is Texture2D and p.maps[0].appearance.read(TerrainData.Ground.DIRT, &"texture_image") is Texture2D, "Images of growth and ground are there")
	# The browser cannot load anything later, so everything is in the package.
	var web_store := Store.new()
	web_store.rim = 32
	var objects := [{ id = "House", name = "House", pose = Transform3D.IDENTITY, box = AABB(Vector3.ZERO, Vector3.ONE), model = web_store.put_model(tower.scenes[0]) }]
	var at_piece := Package.unpack(Package.pack(worlds, {}, web_store, objects, true))
	_check(at_piece.error == "" and Template.new(at_piece.maps[0].data.types[0].scenes[0]).triangles() == Template.new(tower.scenes[0]).triangles() and at_piece.objects[0].scene is PackedScene, "For the browser, real models travel in the package %s" % at_piece.error)
	_check(at_piece.maps[0].data.foliage_types[0].images[0] is Texture2D and web_store.put_image(_texture_image(Color.RED, 64)) != "" and Package._image_from(web_store.content[web_store.put_image(_texture_image(Color.RED, 64))]).get_width() == 32, "With smaller model textures")
	var response := Package.read_response(Package.pack_response([{ data = p.maps[0].data, map = "a|b", state = "", replaced = false }] as Array[Dictionary]), Package.all_types([d] as Array[TerrainData], true))
	_check(response.error == "" and response.maps[0].data.types[0] == tower, "Only the key comes back, in Godot the original stays %s" % response.error)
	t.free()


## In the test this takes the place of the native module on the iPad.
class Bridge:
	var html := ""
	var js := PackedStringArray()
	var text_lines := PackedStringArray()
	var shared_world := ""
	func start_up(side: String) -> void: html = side
	func execute(create_new: String) -> void: js.append(create_new)
	func scan() -> void: text_lines.append("a|scanned|https://elsewhere.example/")
	func share(path: String) -> void: shared_world = path
	func take() -> String:
		var out := "\n".join(text_lines)
		text_lines.clear()
		return out
	func has(beginning: String) -> bool:
		return Array(js).any(func(z: String) -> bool: return z.begins_with(beginning))


func _check_symbols() -> void:
	print("Icons")
	_check(FileAccess.get_file_as_string("res://app/symbols.json") == AppBuild.symbols(), "app/symbols.json is up to date, otherwise run tools/build_app.gd")


func _check_storage() -> void:
	print("Cache")
	const FOLDER := "user://test_parts"
	for file in DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray():
		DirAccess.remove_absolute(FOLDER.path_join(file))
	var s := Storage.new(FOLDER)
	var single := "single".to_utf8_buffer()
	var two := "two, a bit longer".to_utf8_buffer()
	var name_ := Store.sum_total(single)
	_check(s.missing({ name_: 4 }) == PackedStringArray([name_]) and s.write(name_, single) and s.missing({ name_: 4 }).is_empty() and s.read(name_) == single, "What is already there is not fetched again")
	_check(not s.write(name_, two) and s.read(name_) == single, "Content that does not match the name is rejected")
	_check(not s.write("../../boese", single) and s.missing({ "../../boese": 4 }).is_empty() and s.read("../../boese").is_empty(), "Foreign paths are not a name")
	s.write(Store.sum_total(two), two)
	s.tidy_up({ name_: 4 }, 5)
	_check(s.has(name_) and not s.has(Store.sum_total(two)), "If it gets too much, what is in use stays")
	s.tidy_up({ name_: 4 }, 0)
	_check(s.has(name_), "What is in use always stays")
	DirAccess.remove_absolute(FOLDER.path_join(name_))
	DirAccess.remove_absolute(FOLDER)


## If the app hangs, all pen points arrive at once. The stroke must still follow the curve, not the straight line to the end.
func _check_arc(b: Bridge, e: Node) -> void:
	var big: Vector2 = e.get_viewport().get_visible_rect().size
	var d: TerrainData = e._terrain.data
	var positions := range(41).map(func(i: int) -> Vector2: return Vector2.from_angle(PI + PI * i / 40.0) * 12.0)
	var text_row := func(operation: String, p: Vector2) -> String:
		var s: Vector2 = e._camera.unproject_position(Vector3(p.x, e._height_at(p), p.y)) / big
		return "z|%s|7|pen|%.5f|%.5f|0.8|-1|0|0" % [operation, s.x, s.y]
	b.text_lines.append_array(["o|tool|0|%d" % Brush.Tool.GROUND, "o|size|0|3", "o|strength|0|100", "o|ground|0|2", text_row.call("down", positions[0])])
	await process_frame
	await process_frame
	var previous := d.ground_a.duplicate()
	for p: Vector2 in positions.slice(1):
		b.text_lines.append(text_row.call("move", p))
	b.text_lines.append(text_row.call("up", positions[-1]))
	for i in 3:
		await process_frame
	var differs := func(p: Vector2) -> bool:
		var i := d._nearest_point(p) * 4
		return d.ground_a.slice(i, i + 4) != previous.slice(i, i + 4)
	_check(positions.slice(4).all(differs) and not differs.call(Vector2(0, 0)), "Even after a hang the stroke follows the pen")
	b.text_lines.append("b|undo|")
	await process_frame


## While painting, lake and sea only put color on the ground, the calculation happens on release.
func _check_coating(b: Bridge, e: Node) -> void:
	var big: Vector2 = e.get_viewport().get_visible_rect().size
	var d: TerrainData = e._terrain.data
	var text_row := func(operation: String, p: Vector2) -> String:
		var s: Vector2 = e._camera.unproject_position(Vector3(p.x, e._height_at(p), p.y)) / big
		return "z|%s|7|pen|%.5f|%.5f|0.8|-1|0|0" % [operation, s.x, s.y]
	var steps: int = e._back.size()
	var heights := d.heights.duplicate()
	b.js.clear()
	b.text_lines.append_array(["o|tool|0|%d" % Brush.Tool.LAKE, "o|size|0|6", "o|reverse|0|false", text_row.call("down", Vector2(-12, 0))])
	await process_frame
	await process_frame
	for i in range(1, 25):
		b.text_lines.append(text_row.call("move", Vector2(-12 + i, 4.0 * sin(i / 4.0))))
		await process_frame
	await process_frame
	var pieces := Array(b.js).filter(func(z: String) -> bool: return z.begins_with("terrainWeb.coating(\"M"))
	_check(pieces.size() > 15 and pieces.all(func(z: String) -> bool: return z.ends_with(",false)")) and d.heights == heights and e._painter == 7, "Painting water only adds color, the ground stays (%d pieces)" % pieces.size())
	b.js.clear()
	e._place_camera()
	await process_frame
	await process_frame
	_check(b.has("terrainWeb.trace(\"\"") and Array(b.js).filter(func(z: String) -> bool: return z.begins_with("terrainWeb.coating(")).size() == 1, "When the camera moves, the color is laid again")
	b.js.clear()
	b.text_lines.append(text_row.call("up", Vector2(12, 4.0 * sin(6.0))))
	_check(await _wait(func() -> bool: return e._back.size() == steps + 1) and range(25).all(func(i: int) -> bool: return d.water_at(Vector2(-12 + i, 4.0 * sin(i / 4.0))) > TerrainData.NO_WATER), "After releasing, there is water along the whole path")
	var too_early: bool = b.has("terrainWeb.trace(\"\"") and e._terrain.catch_up_sea()
	_check(await _wait(func() -> bool: return b.has("terrainWeb.trace(\"\"")) and not too_early and e._painter == -1 and e._terrain._water.surfaces.any(func(m: MeshInstance3D) -> bool: return m.mesh != null), "The color only goes once the water is visible")
	b.text_lines.append("b|undo|")
	await process_frame
	await process_frame
	_check(d.heights == heights and d.water.count(TerrainData.NO_WATER) == d.water.size(), "One step undoes the whole lake")
	b.js.clear()
	b.text_lines.append_array(["o|reverse|0|true", text_row.call("down", Vector2(0, 0))])
	await process_frame
	await process_frame
	_check(Array(b.js).any(func(z: String) -> bool: return z.begins_with("terrainWeb.coating(") and z.ends_with(",true)")), "Filling in shows a different color")
	b.text_lines.append_array([text_row.call("up", Vector2(0, 0)), "o|reverse|0|false"])
	for i in 4:
		await process_frame
	while e._back.size() > steps:
		e._command("undo", "")


func _wait(onto: Callable, seconds := 20.0) -> bool:
	var end_point := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end_point:
		if onto.call():
			return true
		await process_frame
	return false


## Everything once: connect, paint, send, fetch again. With the real server, but only on this machine.
func _check_flow() -> void:
	print("App and Godot")
	var t := TerrainWorld.new()
	t.name = "Map"
	t.data = TerrainData.create_new(64)
	var tower := TerrainObjectType.new()
	tower.name = "Tower"
	var model := Node3D.new()
	var part := MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	part.mesh.size = Vector3(1, randf_range(2.0, 9.0), 1) # A new model every time, one the cache does not know yet.
	model.add_child(part)
	part.owner = model
	var scene := PackedScene.new()
	scene.pack(model)
	model.free()
	tower.scenes = [scene]
	t.data.types = [tower]
	t.data.objects = [PackedFloat32Array([0.0, 0.0, 0.0, 1.0, 1.0, 0.0])]
	t.appearance = TerrainAppearance.new()
	var type := TerrainGroundType.new()
	type.name = "CustomAt"
	type.texture_image = _texture_image(Color.PINK, 64)
	t.appearance.set_custom(TerrainAppearance.IS_FIXED, type)
	# A scene as in the editor: map and character under one node, plus things that do not belong on the tablet.
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(t)
	t.owner = world
	var folder := Node3D.new()
	folder.name = "Figuren"
	folder.position = Vector3(1, 0, 0)
	world.add_child(folder)
	folder.owner = world
	var character := CharacterBody3D.new()
	character.name = "Hilbert"
	var body := MeshInstance3D.new()
	body.mesh = BoxMesh.new()
	body.mesh.size = Vector3(1, 2, 1)
	body.position.y = 1.0
	body.material_override = StandardMaterial3D.new()
	body.material_override.albedo_color = Color.CORNFLOWER_BLUE
	character.add_child(body)
	character.rotation.y = 0.5
	character.position = Vector3(5, 0, 4)
	folder.add_child(character)
	character.owner = world
	for k: Node3D in [DirectionalLight3D.new(), Camera3D.new(), CharacterBody3D.new()]:
		world.add_child(k)
		k.owner = world
	var tablet := Tablet.new()
	root.add_child(tablet)
	tablet.server.first_port = 8230
	tablet.parts(t, "", "0123456789abcdef01", "127.0.0.1")
	var app: Node = load("res://app/app.tscn").instantiate()
	var b := Bridge.new()
	app.bridge = b
	app.link.deadline = 0.0 # With --fixed-fps the clock runs out far too fast. _wait() controls how long it takes at most.
	root.add_child(app)
	_check(b.html.contains("window.APP = ") and not b.html.contains("$GODOT") and b.html.contains("data:image/svg+xml;base64,"), "The page comes without an engine and with icons")
	b.scan()
	await process_frame
	await process_frame
	_check(b.has("terrainApp.error(\"This is not a code") and app.editor == null, "A foreign QR code is rejected")
	b.text_lines.append("a|connect_to|http://127.0.0.1:%d/#k=ffffffffffffffffff" % tablet.server.port)
	_check(await _wait(func() -> bool: return b.has("terrainApp.error(\"This code is no longer valid")), "So is an old code")
	b.text_lines.append("a|models|0") # It may have remembered the toggle from earlier.
	b.text_lines.append("a|connect_to|" + tablet.address("127.0.0.1"))
	_check(await _wait(func() -> bool: return b.has("terrainWeb.ready(")), "With the right one the editor starts")
	var displays := Array(b.js).filter(func(z: String) -> bool: return z.begins_with("terrainWeb.progress("))
	var latest := func(text: String) -> String: return displays.filter(func(z: String) -> bool: return z.contains(text)).back()
	var all_parts: int = tablet._store.content.size()
	_check(latest.call("Loading assets").contains("%d,%d," % [all_parts, all_parts]) and latest.call("Preparing models") != null and latest.call("Preparing textures") != null, "The display shows loaded and total assets: " + latest.call("Loading assets"))
	var e: Node = app.editor
	var there: TerrainObjectType = e._terrain.data.types[0]
	_check(is_equal_approx(Template.new(there.scenes[0]).bounds.size.y, part_height(scene)) and tablet._store.content.keys().all(func(k: String) -> bool: return app.link.storage.has(k)), "The custom model is there and stays on the device")
	_check(not app.link.last_package().is_empty(), "So it carries on even without a connection")
	var shader: Shader = e._terrain._material.shader
	b.text_lines.append_array(["o|tool|0|%d" % Brush.Tool.RAISE, "o|size|0|8", "o|strength|0|60", "z|down|7|pen|0.5|0.5|0.8|0|0|0"])
	for i in 15:
		b.text_lines.append("z|move|7|pen|%.3f|0.5|0.8|-1|0|0" % (0.5 + i * 0.004))
		await process_frame
	b.text_lines.append("z|up|7|pen|0.56|0.5|0|0|0|0")
	_check(await _wait(func() -> bool: return e._back.size() == 1) and e._unsent, "The pen paints")
	await _check_arc(b, e)
	await _check_coating(b, e)
	b.text_lines.append("b|sending|")
	_check(await _wait(func() -> bool: return b.has("terrainWeb.sent(")) and t.data.heights == e._terrain.data.heights and t.data.types[0] == tower, "The change arrives in Godot, with the original")
	_check(await _wait(func() -> bool: return not e._unsent), "After that nothing is pending")
	# A ground that was not used anywhere before, and a slope texture. Neither may trigger a recompile.
	var stack: Variant = e._terrain._material.get_shader_parameter(&"ground_textures")
	b.text_lines.append_array(["o|tool|0|%d" % Brush.Tool.GROUND, "o|size|0|6", "o|strength|0|100", "o|ground|0|8", "z|down|7|pen|0.5|0.5|0.8|0|0|0", "z|up|7|pen|0.5|0.5|0|0|0|0"])
	_check(await _wait(func() -> bool: return e._terrain._texture_more != null), "A custom ground can be painted")
	_check(e._terrain._material.shader == shader and e._terrain._material.get_shader_parameter(&"ground_textures") == stack, "Shader and texture stack stay the same")
	b.text_lines.append("b|undo|")
	await _check_objects(b, e, t, character, tablet)
	t.data.heights[10] = 4.0
	b.js.clear()
	b.text_lines.append("a|fetch_map|")
	_check(await _wait(func() -> bool: return b.has("terrainWeb.ready(")) and e._terrain.data.heights[10] == 4.0, "Fetching again replaces the map")
	b.js.clear()
	b.text_lines.append("a|new_loaded|")
	_check(await _wait(func() -> bool: return b.has("terrainWeb.ready(")), "If iOS restarts the interface, it gets everything once more")
	b.text_lines.append("b|export|")
	_check(await _wait(func() -> bool: return b.shared_world != "") and FileAccess.file_exists(b.shared_world), "Exporting gives a file to share")
	var parts: Array = tablet._store.content.keys()
	tablet.finish()
	b.js.clear()
	b.text_lines.append("a|fetch_map|")
	_check(await _wait(func() -> bool: return b.has("terrainApp.error(\"Godot cannot be reached")), "Without Godot there is a notice")
	for name_: String in parts:
		DirAccess.remove_absolute(app.link.storage._path(name_))
	for file: String in ["user://last_package.bin", "user://app.cfg", "user://terrain_map.res"]:
		DirAccess.remove_absolute(file)
	app.free()
	tablet.free()
	world.free()


## A character from the scene: present as a box, movable, and exactly that arrives in Godot.
func _check_objects(b: Bridge, e: Node, t: TerrainWorld, character: Node3D, tablet: Node) -> void:
	print("Objects from the scene")
	var o: Node3D = e._objects
	_check(o.list.size() == 1 and o.list[0].name == "Hilbert" and o.list[0].id == "Figuren/Hilbert", "Only the character is there, without light, camera and empty nodes")
	_check(o.list[0].box.size.is_equal_approx(Vector3(1, 2, 1)) and o.list[0].node_ref.global_position.is_equal_approx(Vector3(6, 0, 4)) and not o.list[0].model, "Its gray box has the same size and position")
	var image := func(p: Vector3) -> Vector2: return e._camera.unproject_position(p) / e.get_viewport().get_visible_rect().size
	var of: Vector2 = image.call(Vector3(6, 1, 4))
	var after: Vector2 = of + image.call(Vector3(12, 0, -6)) - image.call(Vector3(6, 0, 4))
	var rotation := character.global_basis
	b.text_lines.append_array(["o|tool|0|%d" % Brush.Tool.SELECTION, "z|down|7|pen|%.5f|%.5f|0.8|0|0|0" % [of.x, of.y], "z|move|7|pen|%.5f|%.5f|0.8|-1|0|0" % [after.x, after.y], "z|up|7|pen|%.5f|%.5f|0|0|0|0" % [after.x, after.y]])
	_check(await _wait(func() -> bool: return not o.moved_items().is_empty()) and e._unsent and b.has("terrainWeb.controls("), "It can be moved with the pen")
	var target: Vector3 = o.list[0].pose.origin
	_check(o.list[0].sign_label.visible and o.list[0].sign_label.text == "Hilbert", "While moving, its name is shown above it")
	b.text_lines.append_array(["o|show_names|0|false", "a|names|0"])
	_check(await _wait(func() -> bool: return not o.list[0].sign_label.visible) and o.visible, "The names can be hidden, the objects stay")
	b.text_lines.append_array(["o|tool|0|%d" % Brush.Tool.RAISE, "o|tool|0|%d" % Brush.Tool.SELECTION])
	await process_frame
	await process_frame
	var c := ConfigFile.new()
	_check(o.on and not o.list[0].sign_label.visible and c.load("user://app.cfg") == OK and c.get_value("view", "names") == false, "It stays that way, even after a restart")
	b.text_lines.append_array(["o|show_names|0|true", "a|names|1"])
	_check(await _wait(func() -> bool: return o.list[0].sign_label.visible), "And shown again")
	_check(Vector2(target.x - 12, target.z + 6).length() < 1.5 and absf(target.y - e._height_at(Vector2(target.x, target.z))) < 0.01, "It lands under the pen and on the ground (%s)" % target)
	e._command("undo", "")
	_check(o.moved_items().is_empty(), "Undo puts it back")
	e._command("redo", "")
	e._options.act("object", 0)
	_check(e._target.distance_to(target) < 2.0 and e._spacing < 30.0, "Picked from the list, the camera moves there")
	b.js.clear()
	b.text_lines.append("b|sending|")
	_check(await _wait(func() -> bool: return b.has("terrainWeb.sent(")) and character.global_position.distance_to(target) < 0.01 and character.global_basis.is_equal_approx(rotation), "In Godot it is now there too, rotated as before")
	_check(await _wait(func() -> bool: return o.moved_items().is_empty() and not e._unsent), "After that nothing is pending")
	# In the meantime someone moved it in Godot: ask first.
	var questions := []
	tablet.ask = func(text: String, yes: Callable) -> void: questions.append([text, yes])
	character.position.x += 3.0
	var here := character.global_position
	o.spot(0, Transform3D(o.list[0].pose.basis, target + Vector3(1, 0, 0)))
	b.js.clear()
	b.text_lines.append("b|sending|")
	_check(await _wait(func() -> bool: return b.has("terrainWeb.sent(")) and questions.size() == 1 and questions[0][0].contains("Hilbert") and character.global_position == here, "If it is somewhere else in Godot, it asks")
	questions[0][1].call(true)
	_check(character.global_position.distance_to(target + Vector3(1, 0, 0)) < 0.01, "After a yes, the place from the tablet counts")
	await _check_handles(b, e, character, tablet)
	var Scene := load("res://addons/terrain_editor/terrain_scene.gd")
	_check(Scene.find(t, "../" + String(t.name)) == null and Scene.find(t, "/root") == null and Scene.find(t, String(t.name)) == null, "Anything other than objects of the scene cannot be moved")


## Drags with the pen from one place in the image to another.
func _pull(b: Bridge, e: Node, of: Vector2, after: Vector2) -> void:
	var wide: Vector2 = e.get_viewport().get_visible_rect().size
	b.text_lines.append("z|down|7|pen|%.6f|%.6f|0.8|0|0|0" % [of.x / wide.x, of.y / wide.y])
	for i in range(1, 9):
		var p := of.lerp(after, i / 8.0) / wide
		b.text_lines.append("z|move|7|pen|%.6f|%.6f|0.8|-1|0|0" % [p.x, p.y])
		await process_frame # Only the last point per frame counts.
	b.text_lines.append("z|up|7|pen|%.6f|%.6f|0|0|0|0" % [after.x / wide.x, after.y / wide.y])
	for i in 3:
		await process_frame


## Axes and rings: in exactly one direction, around exactly one axis, and both arrive in Godot.
func _check_handles(b: Bridge, e: Node, character: Node3D, tablet: Node) -> void:
	print("Axes and rings")
	var o: Node3D = e._objects
	var Axes := load("res://addons/terrain_editor/terrain_axes.gd")
	b.text_lines.append("a|fetch_map|")
	b.js.clear()
	await _wait(func() -> bool: return b.has("terrainWeb.ready("))
	b.text_lines.append_array(["o|tool|0|%d" % Brush.Tool.SELECTION, "o|object_rotates|0|false", "o|snaps|0|false", "o|object|0|0"])
	await process_frame
	await process_frame
	var straight := PackedStringArray()
	for axis in 3:
		var ahead: Transform3D = o.list[0].pose
		var center: Vector2 = e._camera.unproject_position(ahead.origin)
		var tip: Vector2 = Axes.tips(e._camera, Transform3D.IDENTITY, ahead.origin, true, o.scaling)[axis]
		await _pull(b, e, center.lerp(tip, 0.7), center.lerp(tip, 1.5))
		var way: Vector3 = o.list[0].pose.origin - ahead.origin
		var crosswise: Vector3 = way - Axes.DIRECTIONS[axis] * way[axis]
		if way[axis] > 0.2 and crosswise.length() < 0.001 and o.list[0].pose.basis.is_equal_approx(ahead.basis):
			straight.append("%s %.2f" % [Axes.NAMES[axis], way[axis]])
	_check(straight.size() == 3, "Each axis moves only in its direction (%s)" % ", ".join(straight))
	b.text_lines.append_array(["o|object_rotates|0|true", "o|snaps|0|true"])
	await process_frame
	var rotated := PackedStringArray()
	for axis in 3:
		var ahead: Transform3D = o.list[0].pose
		var ring: PackedVector2Array = Axes.rings(e._camera, Transform3D.IDENTITY, ahead.origin, o.scaling)[axis]
		if ring.is_empty():
			continue
		# A place where no two rings cross.
		var other: Array[PackedVector2Array] = Axes.rings(e._camera, Transform3D.IDENTITY, ahead.origin, o.scaling)
		other[axis] = PackedVector2Array()
		var dist := range(40).filter(func(k: int) -> bool: return Axes.ring_hit(other, ring[k], o.scaling * 1.6) < 0)
		if dist.is_empty():
			print("    Ring %s lies entirely below the others" % Axes.NAMES[axis])
			continue
		await _pull(b, e, ring[dist[0]], ring[dist[0] + 6])
		var target_value: Basis = Basis(Axes.DIRECTIONS[axis], deg_to_rad(45.0)) * ahead.basis
		if o.list[0].pose.basis.is_equal_approx(target_value) and o.list[0].pose.origin.is_equal_approx(ahead.origin):
			rotated.append(Axes.NAMES[axis])
	_check(rotated.size() == 3, "Each ring rotates around its axis, snapped to 45 degrees (%s)" % ", ".join(rotated))
	var pose: Transform3D = o.list[0].pose
	e._command("undo", "")
	_check(not o.list[0].pose.basis.is_equal_approx(pose.basis), "A rotation can be undone too")
	e._command("redo", "")
	b.js.clear()
	b.text_lines.append("b|sending|")
	await _wait(func() -> bool: return b.has("terrainWeb.sent("))
	_check(character.global_transform.is_equal_approx(pose), "Godot gets position, height and rotation")
	_check(await _wait(func() -> bool: return o.moved_items().is_empty()), "After that this is recorded too")
	b.text_lines.append("o|object_ground|0|null")
	await _wait(func() -> bool: return not o.moved_items().is_empty(), 2.0)
	var deep: float = (o.list[0].pose * (o.list[0].box as AABB)).position.y
	_check(absf(deep - e._height_at(Vector2(pose.origin.x, pose.origin.z))) < 0.01, "Placed on the ground, the lowest point touches the ground (%.3f)" % deep)
	b.text_lines.append("o|object_undo|0|null")
	await _wait(func() -> bool: return o.moved_items().is_empty(), 2.0)
	_check(o.list[0].pose.is_equal_approx(pose), "And reset it stands as in Godot again")
	# With the toggle switched on, the model comes along.
	b.text_lines.append_array(["a|models|1", "a|fetch_map|"])
	b.js.clear()
	await _wait(func() -> bool: return b.has("terrainWeb.ready("))
	var m: Array[Mesh] = o.meshes()
	_check(o.list[0].model and m.size() == 1 and m[0].get_aabb().size.is_equal_approx(Vector3(1, 2, 1)) and o.list[0].node_ref.global_transform.is_equal_approx(character.global_transform), "With \"Load all models\" the real model stands there")
	_check(m.size() == 1 and (m[0].surface_get_material(0) as StandardMaterial3D).albedo_color == Color.CORNFLOWER_BLUE, "With its material from the scene")
	b.text_lines.append("a|models|0")


func part_height(scene: PackedScene) -> float:
	return Template.new(scene).bounds.size.y
