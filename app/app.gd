extends Node
## The terrain editor as an app for iPad and iPhone.
##
## Painting is done with web/web_editor.gd, but here natively and with Metal instead of in the browser. The interface is the same page as on
## the web, web/shell.html, transparent on top of the picture. It also knows whether a pen or a finger touches the glass, which
## Godot does not tell on iOS. The native module in app/ios displays it and passes messages back and forth:
##   start_up(html), execute(js), take() -> lines, scan(), share(path)
## On a PC, tools/app_bridge_pc.gd takes its place; there the interface runs in a browser.

const Link := preload("app_connection.gd")
const Web := preload("app_web.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const WarmUp := preload("res://web/web_warm_up.gd")
const SHELL := "res://web/shell.html"
const SYMBOLS := "res://app/symbols.json" ## All SVGs of the add-on, because an export otherwise only contains small images of them.
const SETTINGS := "user://app.cfg"

var link := Link.new()
var web := Web.new()
var bridge: Object
var editor: Node3D

var _names := true ## Are the names shown above the objects while moving them?
var _working := false


func _ready() -> void:
	add_child(link)
	link.progress.connect(web.progress)
	web.invocation = func(js: String) -> void: bridge.execute(js)
	web.wants_send.connect(_send)
	web.wants_share.connect(_share)
	var c := ConfigFile.new()
	if c.load(SETTINGS) == OK:
		link.apply_settings(String(c.get_value("godot", "address", "")))
		link.with_models = bool(c.get_value("godot", "models", false))
		_names = bool(c.get_value("view", "names", true))
	if bridge == null: # Tests put in their own.
		if ClassDB.class_exists(&"TerrainSurface"):
			bridge = ClassDB.instantiate(&"TerrainSurface")
		elif ResourceLoader.exists("res://tools/app_bridge_pc.gd"):
			bridge = load("res://tools/app_bridge_pc.gd").new()
	if bridge == null:
		push_error("The interface module is missing.")
		return
	bridge.start_up(side(link.address(), not link.last_package().is_empty(), link.with_models, _names))


func _process(_delta: float) -> void:
	if bridge == null:
		return
	for text_row in String(bridge.take()).split("\n", false):
		if text_row.begins_with("a|"):
			_command(text_row.get_slice("|", 1), text_row.split("|", true, 2)[-1])
		elif editor:
			web.post.append(text_row)


## The page from the web, prepared for the app: without the engine, but with the icons inside.
static func side(address := "", with_last := false, with_models := false, names := true) -> String:
	var icons := {}
	var svgs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SYMBOLS))
	for name_: String in svgs:
		icons[name_] = "data:image/svg+xml;base64," + Marshalls.utf8_to_base64(svgs[name_])
	var head := "<script>window.APP = %s;</script>" % Web.as_js({ icons = icons, address = address, latest = with_last, models = with_models, names = names }).replace("</", "<\\/")
	return FileAccess.get_file_as_string(SHELL).replace("$GODOT_HEAD_INCLUDE", head).replace("<script src=\"$GODOT_URL\"></script>", "") \
			.replace("$GODOT_CONFIG", "{}").replace("$GODOT_THREADS_ENABLED", "false").replace("$GODOT_PROJECT_NAME", "Terrain Editor")


func _invoke(name_: String, values := []) -> void:
	bridge.execute("terrainApp.%s(%s)" % [name_, ",".join(values.map(Web.as_js))])


func _command(what: String, value: String) -> void:
	match what:
		"report": print("Surface: " + value)
		"file": web.file = value
		"scan": bridge.scan()
		"models":
			link.with_models = value == "1"
			_remember_settings()
		"names":
			_names = value == "1"
			_remember_settings()
		"connect_to", "scanned":
			if not link.apply_settings(value):
				_invoke("error", ["This is not a code from the Terrain Editor. In Godot you find it under “Edit on tablet”."])
				return
			_fetch()
		"fetch_map": _fetch()
		"latest": _start_up(link.last_package())
		"without": _start_up(PackedByteArray())
		"new_loaded": # iOS restarted the interface while the editor kept running.
			if editor:
				editor.start_page()
				web.unsent(editor._unsent)
				editor._report_status()
				editor._report_maps()


## Fetches the maps. If the editor is already running, it swaps them.
func _fetch() -> void:
	if _working:
		return
	_working = true
	var a := await link.get_maps()
	_working = false
	if a.error:
		_invoke("error", [a.error])
		return
	_remember_settings()
	_start_up(a.content)


func _remember_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("godot", "address", link.address())
	c.set_value("godot", "models", link.with_models)
	c.set_value("view", "names", _names)
	c.save(SETTINGS)


func _start_up(package: PackedByteArray) -> void:
	web.progress("Unpacking assets …", 0, 0)
	for i in 4: # The text should already be visible when everything is about to freeze.
		await get_tree().process_frame
	web.map_package = package
	if editor and package:
		web.post.append("b|fetched_data|")
		return
	if editor:
		return
	# What is unpacked here is used by the editor right afterwards. This way a progress display is already on screen meanwhile.
	var list: Array[TerrainAppearance] = [null]
	var p := Package.unpack(package, link.storage.read) if package else { error = "empty" }
	if p.error == "":
		list.assign(p.maps.map(func(k: Dictionary) -> TerrainAppearance: return k.appearance))
	await WarmUp.prepare_textures(get_tree(), list, web.progress)
	editor = load("res://web/web_editor.tscn").instantiate()
	editor._web = web
	editor.get_node("TerrainWorld").everything_ready = true # Better to load longer now than to stutter later while painting.
	editor._parts = link.storage.read
	_apply_light()
	add_child(editor)


## Light and shadows of the scene are tuned for the browser, which draws with OpenGL. With Metal and Vulkan the
## same values apply as in the example scenes.
func _apply_light() -> void:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return
	var sun: DirectionalLight3D = editor.get_node("Sun")
	sun.light_energy = 1.15
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var surroundings: Environment = editor.get_node("Surroundings").environment
	surroundings.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	surroundings.ambient_light_energy = 1.0


func _send(content: PackedByteArray) -> void:
	web._invoke("is_sending", [true])
	var a := await link.send(content)
	if a.error:
		web._invoke("is_sending", [false])
		web.hint(a.error)
		return
	web.post.append("b|sent|" + JSON.stringify({ states = a.states, renamed = a.renamed }))
	web._invoke("sent", [a.text])


func _share(content: PackedByteArray) -> void:
	const PATH := "user://terrain_map.res"
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null or not file.store_buffer(content):
		web.hint("The map could not be saved.")
		return
	file.close()
	bridge.share(ProjectSettings.globalize_path(PATH))
