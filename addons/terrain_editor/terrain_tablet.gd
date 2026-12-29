@tool
extends Node
## Sends a map and its neighbors to the web editor or the app on the tablet and takes the changes back.
## The server only starts when someone presses the button, and ends with the dialog button or with Godot.

signal status_changed

const Server := preload("terrain_server.gd")
const Package := preload("terrain_package.gd")
const Qr := preload("terrain_qr.gd")
const Store := preload("terrain_store.gd")
const Scene := preload("terrain_scene.gd")

var server := Server.new()
## Takes over maps, each { terrain, previous, following }, and moved objects, each { node_ref, previous, following }. The plugin
## hooks undo in here.
var adopt := func(list: Array[Dictionary], objects: Array[Dictionary]) -> void:
	for e in list:
		e.terrain.apply_state(e.following)
	for o in objects:
		o.node_ref.transform = o.following
## Asks before anything is lost in Godot: text and what happens on Yes.
var ask := func(_text: String, _yes: Callable) -> void: pass
var custom_shapes := func() -> Dictionary: return {} ## Name -> image
var is_open := func(t: TerrainWorld) -> bool: return t.is_inside_tree() ## Only the scene that is currently open can be changed.
var latest := "" ## What happened last, for the dialog.

var _terrain: TerrainWorld
var _group: Array[Dictionary] = [] ## The shared map and its neighbors, each { terrain, pos }.
var _store := Store.new() ## Custom models and images for the app.
var _store_web := _new_store_web()
var _waiting := false ## A confirmation prompt is already open.


func _init() -> void:
	server.answer = _answer
	add_child(server)


## Shares this terrain and starts the server if needed. Empty text means success.
func parts(t: TerrainWorld, file: String, key: String, address := "*") -> String:
	_terrain = t
	_group.clear()
	server.key = key
	var error := "" if server.running() else server.start_up(file, address)
	_report("Waiting for the tablet." if error.is_empty() else error)
	return error


func finish() -> void:
	server.finish()
	_terrain = null
	_group.clear()
	_store = Store.new()
	_store_web = _new_store_web()
	_report("")


## The terrain that is currently shared, or null.
func shared_world() -> TerrainWorld:
	return _terrain if is_instance_valid(_terrain) else null


## The shared map and those connected to it, each { terrain, pos }. "pos" is relative to the shared one.
func group() -> Array[Dictionary]:
	var t := shared_world()
	if t == null or t.data == null:
		return []
	if t.is_inside_tree(): # If another scene is in front in Godot, whatever was last connected applies.
		_group.clear()
		for w in t.coherence(Package.MAX_COUNT):
			_group.append({ terrain = w, pos = w.global_position - t.global_position })
	elif _group.is_empty():
		_group.append({ terrain = t, pos = Vector3.ZERO })
	return _group.filter(func(e: Dictionary) -> bool: return is_instance_valid(e.terrain) and e.terrain.data != null)


func address(ip: String) -> String:
	return "http://%s:%d/#k=%s" % [ip, server.port, server.key]


func _report(text: String) -> void:
	latest = text
	status_changed.emit()


## A browser on the tablet has much less memory than the app.
static func _new_store_web() -> Store:
	var out := Store.new()
	out.rim = 512
	return out


static func _clock() -> String:
	return Time.get_time_string_from_system().left(5)


## Scene and place within it. This lets a map find its way back even after Godot restarts.
static func ident(t: TerrainWorld) -> String:
	var root_node: Node = t.owner if t.owner else t
	return "%s|%s" % [root_node.scene_file_path, root_node.get_path_to(t)]


static func display_name(t: TerrainWorld) -> String:
	var root_node: Node = t.owner if t.owner else t
	var scene := root_node.scene_file_path.get_file().get_basename()
	return "%s – %s" % [scene, t.name] if scene else String(t.name)


func _answer(kind: String, way: String, content: PackedByteArray) -> Dictionary:
	if way == "/godot/app/parts" and kind == "POST":
		return { code = 200, content = _store.fetch(content.get_string_from_ascii().split("\n", false)) }
	var with_models := way.ends_with("/models") # Also those of the objects placed in the scene.
	var for_app := way.begins_with("/godot/app/")
	if not (kind == "GET" and way in ["/godot/map", "/godot/map/models", "/godot/app/map", "/godot/app/map/models"]) and not (kind == "POST" and way == "/godot/map"):
		return { code = 404, content = PackedByteArray() }
	var all := group()
	if all.is_empty():
		return _error("No map is currently shared in Godot. Select the TerrainWorld there and click “Edit on tablet”.")
	if kind == "GET":
		var worlds: Array[Dictionary] = []
		for e in all:
			worlds.append({ terrain = e.terrain, name = display_name(e.terrain), map = ident(e.terrain), pos = e.pos })
		var store: Store = _store if for_app else _store_web if with_models else null
		var objects := Scene.collect(shared_world(), all.map(func(e: Dictionary) -> TerrainWorld: return e.terrain))
		for o: Dictionary in objects:
			if with_models:
				o.model = store.put_node(o.node_ref)
			o.erase("node_ref")
		var package := Package.pack(worlds, custom_shapes.call(), store, objects, not for_app)
		_report("%s: %s sent to the tablet." % [_clock(), "Map" if all.size() == 1 else "%d maps" % all.size()])
		return { code = 200, content = package }
	return _take(all, content)


func _take(all: Array[Dictionary], content: PackedByteArray) -> Dictionary:
	var data: Array[TerrainData] = []
	for e in all:
		data.append(e.terrain.data)
	var a := Package.read_response(content, Package.all_types(data, true))
	if a.error:
		return _error(a.error)
	if _waiting:
		return _error("A question is still waiting in Godot. Answer it first.")
	# Check everything first, then change it. This way it never arrives only partially because a map is missing.
	var states := {}
	var immediately: Array[Dictionary] = []
	var doubtful: Array[Dictionary] = []
	var reasons := PackedStringArray()
	for k: Dictionary in a.maps:
		var who := all.filter(func(e: Dictionary) -> bool: return ident(e.terrain) == k.map)
		if who.is_empty():
			return _error("Other maps are currently shared in Godot, namely “%s”%s. Share the maps you are editing here again and send once more." % [display_name(all[0].terrain), " and its neighbors" if all.size() > 1 else ""])
		var t: TerrainWorld = who[0].terrain
		if not is_open.call(t):
			return _error("The scene with “%s” is not in the foreground in Godot. Switch to it there and send again." % display_name(t))
		Package.supplement_zones(k.data, t.data)
		var state := Package.state(k.data)
		var here := Package.state(t.data)
		states[k.map] = state
		if state == here:
			continue
		if k.replaced:
			reasons.append("A different map was opened or newly created on the tablet. Should it replace “%s”?" % display_name(t))
		elif k.state != here:
			reasons.append("“%s” was changed in Godot since the tablet loaded it. Should the version from the tablet replace everything? Whatever you have painted in Godot since then will be lost." % display_name(t))
		(doubtful if k.replaced or k.state != here else immediately).append({ terrain = t, create_new = k.data })
	if a.objects and not is_open.call(shared_world()):
		return _error("The scene with “%s” is not in the foreground in Godot. Switch to it there and send again." % display_name(shared_world()))
	var shifted := _read_objects(a.objects)
	if shifted.differs:
		reasons.append("%s was moved in Godot since the tablet loaded the scene. Should the position from the tablet apply?" % ", ".join(shifted.differs.map(func(o: Dictionary) -> String: return "“%s”" % o.node_ref.name)))
	var is_missing: String = " No longer found: %s." % ", ".join(shifted.is_missing) if shifted.is_missing else ""
	if immediately or shifted.equal:
		_apply_state(immediately, shifted.equal)
	if doubtful.is_empty() and shifted.differs.is_empty():
		return _good(("The changes are in Godot." if immediately or shifted.equal else "Everything in Godot is already up to date.") + is_missing, states)
	_waiting = true
	ask.call("\n\n".join(reasons) + " You can go back with Ctrl + Z.", func(yes: bool) -> void:
		_waiting = false
		if yes and shared_world() and is_open.call(shared_world()) and doubtful.all(func(e: Dictionary) -> bool: return is_instance_valid(e.terrain) and is_open.call(e.terrain)) and shifted.differs.all(func(o: Dictionary) -> bool: return is_instance_valid(o.node_ref)):
			_apply_state(doubtful, shifted.differs)
		else:
			_report("%s: Changes from the tablet declined." % _clock()))
	return _good("%sA question is waiting in Godot. Confirm it there so that your version is applied.%s" % ["Part of it is already in Godot. " if immediately or shifted.equal else "", is_missing], states)


## Sorts moved objects: "equal" is still where the tablet saw it, "differs" no longer is.
func _read_objects(objects: Array) -> Dictionary:
	var out := { equal = [] as Array[Dictionary], differs = [] as Array[Dictionary], is_missing = PackedStringArray() }
	var t := shared_world()
	for o: Dictionary in objects:
		var n := Scene.find(t, o.id)
		if n == null:
			out.is_missing.append(String(o.id).get_file())
			continue
		var here := Scene.pose_of(t, n)
		if not Scene.equal(here, o.pose):
			(out.equal if Scene.equal(here, o.previous) else out.differs).append({ node_ref = n, previous = n.transform, following = Scene.custom_pose(t, n, o.pose) })
	return out


func _apply_state(list: Array[Dictionary], objects: Array[Dictionary]) -> void:
	var steps: Array[Dictionary] = []
	for e in list:
		steps.append({ terrain = e.terrain, previous = e.terrain.data.total(), following = e.create_new.total() })
	adopt.call(steps, objects)
	_report("%s: Changes from the tablet applied." % _clock())


static func _error(text: String) -> Dictionary:
	return { code = 409, kind = "application/json", content = JSON.stringify({ text = text }).to_utf8_buffer() }


## "states" tells the tablet which state of each map now applies in Godot: ID -> state.
static func _good(text: String, states: Dictionary) -> Dictionary:
	return { code = 200, kind = "application/json", content = JSON.stringify({ text = text, states = states }).to_utf8_buffer() }
