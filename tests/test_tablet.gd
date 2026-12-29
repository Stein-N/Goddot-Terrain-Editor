extends SceneTree
## Checks the exchange with the web editor on the tablet: package, way back, QR code and server. Stays on this computer.
## Usage: godot --headless --path . --script res://tests/test_tablet.gd

const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const Import := preload("res://addons/terrain_editor/terrain_import.gd")
const Qr := preload("res://addons/terrain_editor/terrain_qr.gd")
const Server := preload("res://addons/terrain_editor/terrain_server.gd")
const Tablet := preload("res://addons/terrain_editor/terrain_tablet.gd")
const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const Updater := preload("res://addons/terrain_editor/updater.gd")
const SIDE := "user://tablet_test.zip"
const SECRET := "0123456789abcdef01"

var _error := 0
var _count := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_qr()
	var t := _build_terrain()
	await process_frame
	var web := _check_way_there(t)
	_check_way_back(t, web)
	_check_broken(t)
	_check_hidden(t)
	_check_examples()
	await _check_server(t)
	await _check_download()
	t.free()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check(good: bool, what: String) -> void:
	_count += 1
	if not good:
		_error += 1
	print("  %s  %s" % ["ok    " if good else "ERROR", what])


## A map with everything the web editor does not know by itself.
func _build_terrain() -> TerrainWorld:
	var d := TerrainData.create_new(64)
	var house := TerrainObjectType.new()
	house.name = "Eigener Turm"
	house.kind = TerrainObjectType.Kind.SINGLE
	house.spacing = 4.5
	house.scenes = [_scene(Vector3(2, 6, 3), Color.RED)]
	var tulips := load("res://example/foliage_tulips.tres") as TerrainFoliageType
	var arrow := load("res://example/decal_arrow.tres") as TerrainDecalType
	var p := Brush.new()
	p.active_tool = Brush.Tool.RAISE
	p.radius = 10.0
	_stroke(p, d, Vector2(3, 4))
	p.active_tool = Brush.Tool.RIVER
	p.radius = 3.0
	p.begin(d, Vector2(-20, -20))
	p.line(PackedVector2Array([Vector2(-20, -20), Vector2(0, -22), Vector2(20, -20)]))
	p.finish()
	d.types = [house]
	d.objects = [PackedFloat32Array(range(TerrainData.STEP_SIZE))]
	d.foliage_types = [tulips]
	var density := PackedByteArray()
	density.resize(d.points() * d.points())
	density.fill(80)
	d.foliage = [density]
	d.decal_types = [arrow]
	d.decal = [PackedFloat32Array(range(TerrainData.DECAL_STEP))]
	var zone := TerrainSpawnZone.new()
	d.zone_types = [zone]
	d.zones.resize(d.points() * d.points())
	d.zones.fill(1)
	var a := TerrainAppearance.new()
	a.meadow = Color(0.2, 0.9, 0.1)
	a.rock_from_angle = 61.0
	a.assign(TerrainData.Ground.DIRT, &"texture_image", _texture_image(Color.ORANGE, 300))
	a.assign(TerrainData.Ground.DIRT, &"size", 3.5)
	for index: int in [TerrainAppearance.IS_FIXED + 2, TerrainAppearance.SLOPE]: # Two slots before the custom ground stay empty.
		var type := TerrainGroundType.new()
		type.name = "Own %d" % index
		type.texture_image = _texture_image(Color.PURPLE, 2048)
		type.size = 1.25
		type.loose = true
		a.set_custom(index, type)
	a.assign(TerrainAppearance.SLOPE_REPLACEMENT + 2, &"texture_image", _texture_image(Color.CYAN, 64))
	var t := TerrainWorld.new()
	t.name = "World"
	t.appearance = a
	t.data = d
	root.add_child(t)
	return t


func _stroke(p: Brush, d: TerrainData, pos: Vector2) -> void:
	p.begin(d, pos)
	for i in 20:
		p.dab(pos, 0.05)
	p.finish()


func _scene(bounds: Vector3, color: Color) -> PackedScene:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = bounds
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	m.mesh = mesh
	m.position.y = bounds.y / 2.0
	var s := PackedScene.new()
	s.pack(m)
	m.free()
	return s


func _texture_image(color: Color, rim: int) -> Texture2D:
	var b := Image.create_empty(rim, rim, false, Image.FORMAT_RGB8)
	b.fill(color)
	return ImageTexture.create_from_image(b)


## Names of all fields in which two maps differ.
func _differences(a: TerrainData, b: TerrainData) -> PackedStringArray:
	var out := PackedStringArray()
	for field in Package.FIELDS:
		if a.get(field) != b.get(field):
			out.append(field)
	if a.lines.size() != b.lines.size():
		out.append("lines")
	else:
		for i in a.lines.size():
			if Package._values(a.lines[i], true) != Package._values(b.lines[i], true):
				out.append("line %d" % i)
	return out


func _check_qr() -> void:
	print("QR-Code")
	# Example from the standard: "HELLO WORLD" in version 1-M.
	var k := Qr.correction(PackedByteArray([32, 91, 11, 120, 209, 114, 220, 77, 67, 64, 236, 17, 236, 17, 236, 17]), 10)
	_check(k == PackedByteArray([196, 35, 39, 119, 235, 215, 231, 226, 93, 23]), "Correction words are right")
	for length_m: int in [14, 15, 42, 62, 106]:
		var text := "x".repeat(length_m)
		_check(_read_qr(Qr.fields(text)) == text, "%d characters can be read back" % length_m)
	_check(Qr.fields("x".repeat(107)).is_empty(), "Texts that are too long give no code")


## Reads a QR code back without error correction. The fixed patterns are described here independently of the drawing.
func _read_qr(f: PackedByteArray) -> String:
	var n := roundi(sqrt(f.size()))
	var version := (n - 17) / 4
	var construction: Array = Qr.CONSTRUCTION[version - 1]
	var bits := PackedByteArray()
	var column := n - 1
	while column > 0:
		if column == 6:
			column -= 1
		var up := ((column + 1) & 2) == 0 if n % 4 == 1 else true
		for i in n:
			var y := n - 1 - i if up else i
			for x: int in [column, column - 1]:
				var is_fixed := (x < 9 and y < 9) or (x >= n - 8 and y < 9) or (x < 9 and y >= n - 8) or x == 6 or y == 6
				is_fixed = is_fixed or (version > 1 and absi(x - (n - 7)) <= 2 and absi(y - (n - 7)) <= 2)
				if not is_fixed:
					bits.append(f[y * n + x] ^ int((x + y) % 2 == 0))
		column -= 2
	var words := PackedByteArray()
	for i in int(construction[0]):
		var w := 0
		for b in 8:
			w = w << 1 | bits[i * 8 + b]
		words.append(w)
	var slot: int = construction[0] - construction[1] * construction[2]
	var data := PackedByteArray()
	for block: int in construction[2]:
		for i in slot / int(construction[2]):
			data.append(words[i * int(construction[2]) + block])
	if data[0] >> 4 != 4:
		return ""
	var length_m := (data[0] & 15) << 4 | data[1] >> 4
	var text := PackedByteArray()
	for i in length_m:
		text.append((data[i + 1] & 15) << 4 | data[i + 2] >> 4)
	return text.get_string_from_utf8()


## Package with a single map: its fields are included right alongside.
func _individual(p: Dictionary) -> Dictionary:
	if p.error == "":
		p.merge(p.maps[0])
	return p


func _response(d: TerrainData, map: String, state: String, replaced := false) -> PackedByteArray:
	return Package.pack_response([{ data = d, map = map, state = state, replaced = replaced }] as Array[Dictionary])


func _read(bytes: PackedByteArray, t: TerrainWorld) -> Dictionary:
	return _individual(Package.read_response(bytes, Package.all_types([t.data] as Array[TerrainData])))


func _check_way_there(t: TerrainWorld) -> Dictionary:
	print("From Godot to the tablet")
	var shape := Image.create_empty(16, 16, false, Image.FORMAT_L8)
	shape.fill(Color.WHITE)
	var bytes := Package.pack([{ terrain = t, name = "Probe", map = "map|.", pos = Vector3.ZERO }] as Array[Dictionary], { "res://stamp.png": shape })
	var web := _individual(Package.unpack(bytes))
	_check(web.error == "", "Package can be read (%d KB) %s" % [bytes.size() / 1024, web.error])
	if web.error:
		return web
	_check(_differences(t.data, web.data).is_empty(), "Map arrives unchanged %s" % _differences(t.data, web.data))
	_check(web.data.lines.size() == 1, "The river stays editable as a line")
	_check(web.data.zone_types.is_empty() and web.data.zones.is_empty(), "Spawn zones stay in Godot")
	var house: TerrainObjectType = web.data.types[0]
	_check(house.name == "Eigener Turm" and is_equal_approx(house.spacing, 4.5) and web.types.has(house), "Custom object type is available to choose")
	var box := t._get_template(house.scenes[0])
	_check(box.bounds.size.is_equal_approx(Vector3(2, 6, 3)) and is_zero_approx(box.bounds.position.y), "Custom model becomes a box of its size %s" % box.bounds)
	_check((box.meshes[0].surface_get_material(0) as StandardMaterial3D).albedo_color.is_equal_approx(Color.RED), "The box has the color of the model")
	_check(web.types.size() > 5 and web.types[0].resource_path.begins_with("res://addons/"), "Shipped types are there too")
	var tulips: TerrainFoliageType = web.data.foliage_types[0]
	_check(tulips.images.size() == t.data.foliage_types[0].images.size() and tulips.images[0].get_width() > 8, "Images of custom foliage come along")
	var arrow: TerrainDecalType = web.data.decal_types[0]
	_check(arrow.images[0].get_image().detect_alpha() != Image.ALPHA_NONE and is_equal_approx(arrow.size, t.data.decal_types[0].size), "Custom decals keep image and transparency")
	_check(web.shapes.has("res://stamp.png"), "Custom brush shapes come along")
	var a: TerrainAppearance = web.appearance
	_check(a.meadow.is_equal_approx(Color(0.2, 0.9, 0.1)) and is_equal_approx(a.rock_from_angle, 61.0), "Colors and settings come along")
	_check(_color(a, TerrainData.Ground.DIRT).is_equal_approx(Color.ORANGE) or _near(_color(a, TerrainData.Ground.DIRT), Color.ORANGE), "Custom texture for a built-in ground")
	_check(is_equal_approx(a.read(TerrainData.Ground.DIRT, &"size"), 3.5), "Its tile size is right")
	_check(a.grounds() == t.appearance.grounds() and a.slopes() == t.appearance.slopes(), "Custom grounds and slopes keep their numbers")
	var is_custom := a.custom_entry(TerrainAppearance.IS_FIXED + 2)
	_check(is_custom.name == "Own 10" and is_custom.loose and _near(_color(a, TerrainAppearance.IS_FIXED + 2), Color.PURPLE), "Custom ground with texture")
	_check(is_custom.texture_image.get_width() == Package.GROUND_RIM, "Large textures are scaled down")
	_check(_near(_color(a, TerrainAppearance.SLOPE), Color.PURPLE) and _near(_color(a, TerrainAppearance.SLOPE_REPLACEMENT + 2), Color.CYAN), "Custom slope textures come along")
	return web


func _color(a: TerrainAppearance, index: int) -> Color:
	var t: Texture2D = a.read(index, &"texture_image")
	return t.get_image().get_pixel(5, 5) if t else Color.TRANSPARENT


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.08


func _check_way_back(t: TerrainWorld, web: Dictionary) -> void:
	print("From the tablet to Godot")
	var d: TerrainData = web.data
	var p := Brush.new()
	p.active_tool = Brush.Tool.LOWER
	p.radius = 6.0
	_stroke(p, d, Vector2(10, 12))
	var new_type: TerrainObjectType = web.types[0]
	d.types.append(new_type)
	d.objects.append(PackedFloat32Array(range(TerrainData.STEP_SIZE)))
	var a := _read(_response(d, web.map, web.state), t)
	_check(a.error == "" and a.state == Package.state(t.data), "Reply can be read, state matches %s" % a.error)
	if a.error:
		return
	_check(_differences(a.data, d).is_empty(), "All changes arrive")
	_check(a.data.types[0] == t.data.types[0], "The custom model is back in place of the box")
	_check(a.data.types[1].resource_path == new_type.resource_path, "A type newly used on the tablet is found")
	_check(a.data.foliage_types[0] == t.data.foliage_types[0] and a.data.decal_types[0] == t.data.decal_types[0], "Custom foliage and decals are the ones from Godot again")
	Package.supplement_zones(a.data, t.data)
	_check(a.data.zones == t.data.zones and a.data.zone_types == t.data.zone_types, "Spawn zones are back")
	var big := TerrainData.create_new(128)
	Package.supplement_zones(big, t.data)
	_check(big.is_valid() and big.zones.size() == big.points() * big.points() and big.zones.count(1) == t.data.zones.count(1), "With a different map size they move along")


func _check_broken(t: TerrainWorld) -> void:
	print("Broken and foreign data")
	var types := Package.all_types([t.data] as Array[TerrainData])
	var good := _response(t.data, "k", "s")
	_check(Package.read_response(good, types).error == "", "Unchanged it is readable")
	_check(Package.read_response(PackedByteArray(), types).error != "", "Empty")
	_check(Package.read_response(good.slice(0, good.size() / 2), types).error != "", "Cut off")
	var old := good.duplicate()
	old[3] = Package.PROTOCOL + 1
	_check(Package.read_response(old, types).error.contains("different versions"), "Different version")
	var huge := good.duplicate()
	huge.encode_u32(4, 0x7fffffff)
	_check(Package.read_response(huge, types).error != "", "Claims to be huge")
	for drop: Array in [["size", 100], ["size", "128"], ["heights", PackedFloat32Array([1.0])], ["water", PackedFloat32Array([1.0])], ["revision", 99], ["types", PackedStringArray(["res://boese.tres"])],
			["lines", [{ &"script": 1 }]], ["lines", [{ &"kind": 2 }]], ["objects", [PackedByteArray([1])]], ["objects", [PackedFloat32Array([1.0])]], ["falls", PackedFloat32Array([1.0])]]:
		var content := Package._read_map(t.data)
		content[StringName(drop[0])] = drop[1]
		var bytes := Package._write({ protocol = Package.PROTOCOL, maps = [{ map = "k", state = "s", replaced = false, content = content }] })
		_check(Package.read_response(bytes, types).error != "", "Rejected: %s = %s" % [drop[0], str(drop[1]).left(40)])
	var intact := { map = "k", state = "s", replaced = false, content = Package._read_map(t.data) }
	for maps: Variant in [[], "x", [1], [intact, intact], [intact, { map = "l" }]]:
		_check(Package.read_response(Package._write({ protocol = Package.PROTOCOL, maps = maps }), types).error != "", "Rejected: list %s" % str(maps).left(30))


func _check_hidden(t: TerrainWorld) -> void:
	print("Shipped ones hidden")
	var fence := TerrainObjectType.BUNDLED + "/2_fence.tres"
	Import.hidden = { fence: true, "ground/1": true, "slope/2": true }
	var web := Package.unpack(Package.pack([{ terrain = t, name = "Probe", map = "map|.", pos = Vector3.ZERO }] as Array[Dictionary]))
	Import.hidden = {}
	_check(web.hidden == PackedStringArray(["ground/1", "slope/2"]), "Grounds and slopes travel along as a list %s" % web.hidden)
	_check(web.types.size() > 5 and not web.types.any(func(type: TerrainObjectType) -> bool: return type.resource_path == fence), "The fence does not arrive at all")


func _check_examples() -> void:
	print("Maps from the example")
	for file: String in ["res://example/example_map.res", "res://example/showcase_map.res"]:
		var t := TerrainWorld.new()
		t.appearance = load("res://example/showcase_appearance.tres")
		t.data = load(file)
		root.add_child(t)
		var bytes := Package.pack([{ terrain = t, name = file, map = file, pos = Vector3.ZERO }] as Array[Dictionary])
		var web := _individual(Package.unpack(bytes))
		var good: bool = web.error == "" and _differences(t.data, web.data).is_empty()
		_check(good, "%s there, %d KB %s" % [file, bytes.size() / 1024, web.error])
		if good:
			var a := _read(_response(web.data, web.map, web.state), t)
			_check(a.error == "" and Package.state(a.data) == Package.state(t.data), "%s back without a difference %s" % [file, a.error])
			_check(a.error == "" and a.data.types == t.data.types and a.data.foliage_types == t.data.foliage_types, "%s has the same types" % file)
		t.free()


#region Server

func _fetch(url: String, head := PackedStringArray(), content := PackedByteArray()) -> Dictionary:
	var h := HTTPRequest.new()
	h.timeout = 0.0 # The test runs in fast motion, a deadline would be over at once.
	root.add_child(h)
	h.request_raw(url, head, HTTPClient.METHOD_POST if content else HTTPClient.METHOD_GET, content)
	var e: Array = await h.request_completed
	h.queue_free()
	return { code = e[1], head = e[2], content = e[3] }


func _check_server(t: TerrainWorld) -> void:
	print("Server")
	var big := PackedByteArray()
	big.resize(3_000_000)
	for i in range(0, big.size(), 7):
		big[i] = i % 251
	var zip := ZIPPacker.new()
	zip.open(SIDE)
	for e: Array in [["index.html", "<h1>Hallo</h1>".to_utf8_buffer()], ["index.wasm", big], ["icons/lake.svg", "<svg/>".to_utf8_buffer()]]:
		zip.start_file(e[0])
		zip.write_file(e[1])
		zip.close_file()
	zip.close()
	var tablet := Tablet.new()
	root.add_child(tablet)
	var questions := []
	tablet.ask = func(text: String, afterwards: Callable) -> void: questions.append([text, afterwards])
	tablet.server.first_port = 18060 # Not where someone may be working right now.
	_check(tablet.parts(t, SIDE, SECRET, "127.0.0.1") == "", "Starts")
	var second_index := Server.new()
	root.add_child(second_index)
	second_index.first_port = tablet.server.port
	_check(second_index.start_up(SIDE, "127.0.0.1") == "" and second_index.port > tablet.server.port, "A second Godot switches to the next port")
	second_index.queue_free()
	var basis := "http://127.0.0.1:%d" % tablet.server.port
	_check(tablet.address("1.2.3.4") == "http://1.2.3.4:%d/#k=%s" % [tablet.server.port, SECRET], "Address contains the key after the #")
	var a := await _fetch(basis + "/")
	_check(a.code == 200 and a.content.get_string_from_utf8() == "<h1>Hallo</h1>", "Serves the start page")
	a = await _fetch(basis + "/index.wasm")
	_check(a.code == 200 and a.content == big, "Serves large files completely")
	_check((await _fetch(basis + "/icons/lake.svg")).code == 200, "Serves icons")
	_check((await _fetch(basis + "/../project.godot")).code == 404 and (await _fetch(basis + "/project.godot")).code == 404, "Gives out no project files")
	_check((await _fetch(basis + "/godot/map")).code == 403, "Map only with key")
	_check((await _fetch(basis + "/godot/map", ["X-Schluessel: wrong"])).code == 403, "A wrong key does not help")
	var with := PackedStringArray(["X-Key: " + SECRET])
	a = await _fetch(basis + "/godot/map", with)
	var web := _individual(Package.unpack(a.content))
	_check(a.code == 200 and web.error == "" and web.map == Tablet.ident(t), "Map with key")
	_check((await _fetch(basis + "/godot/map", [], _response(web.data, web.map, web.state))).code == 403, "Sending only with key")

	var previous := t.data.total()
	var p := Brush.new()
	p.active_tool = Brush.Tool.RAISE
	p.radius = 5.0
	_stroke(p, web.data, Vector2(-10, 10))
	a = await _fetch(basis + "/godot/map", with, _response(web.data, web.map, web.state))
	var response: Dictionary = JSON.parse_string(a.content.get_string_from_utf8())
	_check(a.code == 200 and t.data.heights == web.data.heights and questions.is_empty(), "Change lands in Godot without asking")
	_check(t.data.zones.count(1) > 0 and t.data.zone_types.size() == 1, "Spawn zones are kept")
	_check(response.states == { web.map: Package.state(t.data) }, "The tablet learns the new state")
	t.apply_state(previous)
	_check(Package.state(t.data) == web.state, "Undo restores everything")

	_stroke(p, t.data, Vector2(15, -5)) # Painting continued in Godot.
	var here := t.data.heights.duplicate()
	a = await _fetch(basis + "/godot/map", with, _response(web.data, web.map, web.state))
	_check(a.code == 200 and questions.size() == 1 and t.data.heights == here, "If Godot has changed, it asks first")
	_check((await _fetch(basis + "/godot/map", with, _response(web.data, web.map, web.state))).code == 409, "While the question is open, nothing else gets through")
	questions[0][1].call(false)
	_check(t.data.heights == here, "Declining changes nothing")
	await _fetch(basis + "/godot/map", with, _response(web.data, web.map, web.state))
	questions[1][1].call(true)
	_check(t.data.heights == web.data.heights, "Accepting replaces the map")
	await _fetch(basis + "/godot/map", with, _response(TerrainData.create_new(64), web.map, Package.state(t.data), true))
	_check(questions.size() == 3 and questions[2][0].contains("different map"), "A completely different map always asks")
	questions[2][1].call(false)
	_check((await _fetch(basis + "/godot/map", with, _response(web.data, "elsewhere|.", web.state))).code == 409, "The map of another scene is rejected")
	_check((await _fetch(basis + "/godot/map", with, "Nonsense, not a package".to_utf8_buffer())).code == 409, "Nonsense is rejected")
	var models := Package.unpack((await _fetch(basis + "/godot/map/models", with)).content)
	_check(models.error == "" and models.maps[0].data.types[0].scenes[0] is PackedScene and (await _fetch(basis + "/godot/map/models")).code == 403 and (await _fetch(basis + "/godot/sonstwas/models", with)).code == 404, "With real models the browser fetches it from a separate address")
	await _check_several(tablet, t, basis + "/godot/map", with, questions)
	tablet.finish()
	_check((await _fetch(basis + "/")).code == 0, "After stopping, nobody answers anymore")
	tablet.queue_free()
	DirAccess.remove_absolute(SIDE)


## Two neighbors with their own appearance and their own types travel along.
func _check_several(tablet: Tablet, t: TerrainWorld, url: String, with: PackedStringArray, questions: Array) -> void:
	print("Several maps")
	var worlds: Array[TerrainWorld] = [t]
	for pos: Vector3 in [Vector3(64, 2, 0), Vector3(0, 0, 64)]:
		var w := TerrainWorld.new()
		w.name = "Neighbor%d" % worlds.size()
		w.appearance = t.appearance
		w.data = TerrainData.create_new(64)
		w.position = pos
		t.add_child(w)
		w.owner = t
		worlds.append(w)
	var tree := TerrainObjectType.new()
	tree.name = "Nur next_door"
	tree.scenes = [_scene(Vector3(1, 2, 1), Color.GREEN)]
	worlds[1].data.types = [tree]
	worlds[1].data.objects = [PackedFloat32Array(range(TerrainData.STEP_SIZE))]
	worlds[2].appearance = TerrainAppearance.new()
	worlds[2].appearance.meadow = Color.BLUE
	for w in worlds:
		w.add_to_group(&"terrain_world_editor") # In the editor this happens by itself.
	questions.clear()
	var web := Package.unpack((await _fetch(url, with)).content)
	_check(web.error == "" and web.maps.size() == 3, "The neighbors come along %s" % web.error)
	_check(range(3).all(func(i: int) -> bool: return web.maps[i].map == Tablet.ident(worlds[i]) and web.maps[i].pos.is_equal_approx(worlds[i].position)), "Each one is in its place")
	_check(web.maps[0].appearance == web.maps[1].appearance and web.maps[2].appearance.meadow.is_equal_approx(Color.BLUE), "The same appearance travels once, a custom one stays its own")
	_check(web.maps[0].data.types[0].name == "Eigener Turm" and web.maps[1].data.types[0].name == "Nur next_door", "Unsaved types of two maps are not mixed up")
	# The custom tree from next door can also be placed on the first map.
	web.maps[0].data.types.append(web.maps[1].data.types[0])
	web.maps[0].data.objects.append(PackedFloat32Array(range(TerrainData.STEP_SIZE)))
	web.maps[1].data.heights[500] = 7.0
	var sending: Array[Dictionary] = []
	for i in 2:
		sending.append({ data = web.maps[i].data, map = web.maps[i].map, state = web.maps[i].state, replaced = false })
	var old := [Package.state(t.data), Package.state(worlds[2].data)]
	var steps := []
	var so_far := tablet.adopt
	tablet.adopt = func(list: Array[Dictionary], objects: Array[Dictionary]) -> void:
		steps.append(list.size())
		so_far.call(list, objects)
	var a := await _fetch(url, with, Package.pack_response(sending))
	_check(a.code == 200 and steps == [2] and t.data.types[-1] == tree and worlds[1].data.heights[500] == 7.0, "Both changed maps arrive in one step %s" % a.content.get_string_from_utf8().left(200))
	_check(Package.state(worlds[2].data) == old[1], "The third stays as it is")
	var states: Dictionary = JSON.parse_string(a.content.get_string_from_utf8()).states
	_check(states == { sending[0].map: Package.state(t.data), sending[1].map: Package.state(worlds[1].data) }, "The new state comes back for each one")
	# One of them has changed in Godot: only that one is asked about.
	for s in sending:
		s.state = states[s.map]
		s.data.heights[900] = 3.0
	worlds[1].data.heights[1] = 5.0
	a = await _fetch(url, with, Package.pack_response(sending))
	_check(questions.size() == 1 and questions[0][0].contains("Neighbor1") and not questions[0][0].contains(String(t.name) + "“"), "Only the one that has changed is asked about")
	_check(t.data.heights[900] == 3.0 and worlds[1].data.heights[900] == 0.0, "The other is already there")
	questions[0][1].call(true)
	_check(worlds[1].data.heights[900] == 3.0, "After the yes, so is this one")
	sending[1].map = "does not exist"
	sending[0].data.heights[900] = 9.0
	a = await _fetch(url, with, Package.pack_response(sending))
	_check(a.code == 409 and t.data.heights[900] == 3.0, "If one is missing in Godot, none arrives")
	tablet.adopt = so_far
	for i in [1, 2]:
		worlds[i].free()
	_check(tablet.group().size() == 1, "Deleted neighbors are no longer included")


func _check_download() -> void:
	print("Page in the development project")
	var a := Updater.new()
	root.add_child(a)
	a.web_page_built = "user://does_not_exist.zip"
	_check((await a.load_web_page()).error != "", "Without a built page there is a hint")
	a.queue_free()

#endregion
