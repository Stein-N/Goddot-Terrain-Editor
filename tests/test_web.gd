extends SceneTree
## Checks the economical rebuild after a stroke: the editor on the tablet builds only what has changed and must
## still show the same as a freshly built terrain.
## Usage: godot --headless --path . --script res://tests/test_web.gd

const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const DecalImage := preload("res://web/web_decal.gd")
const WebEditor := preload("res://web/web_editor.gd")
const W := Brush.Tool

var _error := 0
var _count := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_object_places()
	await _check_strokes()
	_check_net_later()
	await _check_sea_later()
	await _check_shader()
	await _check_tools()
	await _check_editor()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check(good: bool, what: String) -> void:
	_count += 1
	if not good:
		_error += 1
	print("  %s  %s" % ["ok    " if good else "ERROR", what])


func _world(d: TerrainData) -> TerrainWorld:
	var t := TerrainWorld.new()
	t.remember_hittable = true
	t.only_draw = true
	t.data = d
	root.add_child(t)
	return t


func _decal(t: TerrainWorld) -> Node3D:
	var b := DecalImage.new()
	b.terrain = t
	t.add_child(b)
	b.rebuild()
	return b


## Fingerprint of everything a node draws with its children.
func _imprint(node_ref: Node) -> Array:
	var out := []
	if node_ref is MeshInstance3D or node_ref is MultiMeshInstance3D:
		var mesh: Mesh = node_ref.mesh if node_ref is MeshInstance3D else node_ref.multimesh.mesh if node_ref.multimesh else null
		var part := [node_ref.position, node_ref.multimesh.instance_count if node_ref is MultiMeshInstance3D and node_ref.multimesh else 0]
		for f in mesh.get_surface_count() if mesh else 0:
			part.append(hash(mesh.surface_get_arrays(f)))
		out.append(part)
	if node_ref:
		for child in node_ref.get_children():
			out.append_array(_imprint(child))
	return out


func _image(t: TerrainWorld, b: Node3D) -> Dictionary:
	var groups := []
	for g: Array in b._groups:
		groups.append([g[0].resource_path, g[1], g[2], _imprint(b._groups[g].node_ref)])
	groups.sort_custom(func(x: Array, y: Array) -> bool: return str(x.slice(0, 3)) < str(y.slice(0, 3)))
	return {
		objects = t._objects.nodes.map(_imprint), layers_list = t._objects._placed.values().map(func(g: Array) -> Array: return g[0].values() + g[1].values()),
		falls = _imprint(t._falls), water = t._water.surfaces.map(_imprint), decal = groups }


func _check_object_places() -> void:
	print("Where objects have changed")
	var a := TerrainObjectType.new()
	var b := TerrainObjectType.new()
	var single := PackedFloat32Array([1, 2, 0, 1, 1, 5])
	var two := PackedFloat32Array([30, -8, 0, 1, 1, 5])
	var previous := { types = [a, b], objects = [single + two, single] }
	_check(not WebEditor.where_objects(previous, { types = [b, a], objects = [single, two + single] }).has_area(), "Merely reordering changes nothing")
	var where := WebEditor.where_objects(previous, { types = [a, b], objects = [single, single] })
	_check(where.has_point(Vector2(30, -8)) and where.get_area() < 1.0, "When removed, only its position counts")
	where = WebEditor.where_objects({ types = [], objects = [] }, previous)
	_check(where.has_point(Vector2(1, 2)) and where.has_point(Vector2(30, -8)), "The area covers all new ones")


func _check_strokes() -> void:
	print("Strokes on the showcase map")
	var t := _world((load("res://example/showcase_map.res") as TerrainData).duplicate(true))
	var image := _decal(t)
	await process_frame
	var d := t.data
	_check(t._water.walls == null and t.find_children("*", "CollisionShape3D", true, false).all(func(f: Node) -> bool: return f == t._shape), "There is no collision on the tablet")
	_check(t._decal.get_child_count() == 0 and image._groups.size() > 3, "Decals are there as meshes, not as Decal nodes (%d groups)" % image._groups.size())
	var drop: Vector2 = t._falls.list[0].center
	var sticks_to := Vector2(d.decal[0][0], d.decal[0][2])
	var chain := d.types.filter(func(type: TerrainObjectType) -> bool: return type.kind == TerrainObjectType.Kind.CHAIN)
	for drop_: Array in [
			["Hill at a decal", W.RAISE, [sticks_to], false], ["Hill at the waterfall", W.RAISE, [drop], false],
			["New row", W.ROW, [Vector2(-20, 30), Vector2(-5, 36)], false], ["Row through another", W.ROW, [sticks_to + Vector2(-6, 0), sticks_to + Vector2(6, 2)], false],
			["Removing objects", W.SCATTER, [Vector2(d.objects[0][0], d.objects[0][1])], true], ["River", W.RIVER, [Vector2(-60, -60), Vector2(-40, -50)], false]]:
		var previous := t._objects.nodes.duplicate()
		var p := Brush.new()
		p.active_tool = drop_[1]
		p.radius = 5.0 if drop_[1] != W.RIVER else 2.0
		p.type = chain[0]
		p.reverse = drop_[3]
		p.begin(d, drop_[2][0])
		if Brush.is_line(p.active_tool):
			p.line(PackedVector2Array(drop_[2]))
		else:
			for k in 10:
				p.dab(drop_[2][0], 0.05)
		var stroke := p.finish()
		_check(not stroke.is_empty(), "%s: changes something" % drop_[0])
		if stroke.is_empty():
			continue
		for back in 2:
			if back == 0:
				t.refresh(p.region, p.layers_mask)
				image.refresh(_where_ground(d, stroke.following), WebEditor.where_objects(stroke.previous, stroke.following))
			else:
				t.apply_state(stroke.previous)
				image.refresh(_where_ground(d, stroke.previous), WebEditor.where_objects(stroke.following, stroke.previous))
			var fresh_new := _world(d.duplicate(true))
			var fresh_image := _decal(fresh_new)
			var a := _image(t, image)
			var b := _image(fresh_new, fresh_image)
			var differs := a.keys().filter(func(what: String) -> bool: return a[what] != b[what])
			var remained := range(previous.size()).filter(func(i: int) -> bool: return is_same(previous[i], t._objects.nodes[i])).size()
			_check(differs.is_empty(), "%s%s: as if freshly built, %d of %d blocks were kept %s" % [drop_[0], ", undone" if back else "", remained, previous.size(), differs])
			if back == 0:
				_check(remained >= previous.size() * 0.7, "%s: most of it is kept" % drop_[0])
			fresh_new.free()
	t.free()


func _where_ground(d: TerrainData, status: Dictionary) -> Rect2:
	if not status.has("heights"):
		return Rect2()
	return Rect2(Vector2(status.region.position) * TerrainData.CELL - Vector2.ONE * d.size * 0.5, Vector2(status.region.size) * TerrainData.CELL)


func _river(d: TerrainData, path: PackedVector2Array, later_on: bool) -> void:
	var p := Brush.new()
	p.active_tool = W.RIVER
	p.radius = 2.5
	p.net_later = later_on
	p.begin(d, path[0])
	p.line(path)
	p.finish()


func _check_net_later() -> void:
	print("Showing the river before the river network is sorted")
	var maps: Array[TerrainData] = []
	for later_on: bool in [false, true]:
		var d := TerrainData.create_new(128)
		_river(d, PackedVector2Array([Vector2(-40, 0), Vector2(0, 4), Vector2(40, 0)]), later_on)
		_river(d, PackedVector2Array([Vector2(0, 45), Vector2(4, 20), Vector2(0, 4)]), later_on) # Flows into another, so the network reorders.
		maps.append(d)
	var equal := func(what: StringName) -> bool: return maps[0].get(what) == maps[1].get(what)
	_check([&"heights", &"water", &"ground_a", &"current_x", &"current_z"].all(equal), "In the end the same map is there")


## On release the sea must not hold up the editor. The waves follow in the frames after and are the same in the end.
func _check_sea_later() -> void:
	print("Waves only after the stroke")
	var pairs := [] # Two maps side by side each: computed immediately once, later once.
	for later_on: bool in [false, true]:
		var pair: Array[TerrainWorld] = []
		for k in 2:
			var t := _world(TerrainData.create_new(64))
			t.position = Vector3(64 * k, 0, 1000 * int(later_on)) # The pairs lie far apart.
			t.sea_later = later_on
			pair.append(t)
		pairs.append(pair)
	await process_frame
	var paint := func(t: TerrainWorld, active_tool: int, of: Vector2, until: Vector2, radius: float) -> void:
		var p := Brush.new()
		p.active_tool = active_tool
		p.radius = radius
		p.strength = 0.6
		p.begin(t.data, of)
		for i in 9:
			t.preview(p.dab(of.lerp(until, i / 8.0), 0.05), p.dab_layers)
		p.finish()
		t.refresh(p.region, p.layers_mask)
	var fetch := func(pair: Array[TerrainWorld]) -> int:
		var calls := 0
		while calls < 500 and pair.any(func(t: TerrainWorld) -> bool: return t.catch_up_sea()):
			calls += 1
			OS.delay_msec(1) # Measured along the way.
		return calls
	var water := func(pair: Array[TerrainWorld]) -> Array:
		return pair.map(func(t: TerrainWorld) -> Array: return t._water.surfaces.map(func(m: MeshInstance3D) -> Array: return _imprint(m).slice(1)))
	for step_size: Array in [
			["New sea", 0, W.SEA, Vector2(-10, 10), Vector2(10, 12), 7.0],
			["Sea at the border", 1, W.SEA, Vector2(-30, 10), Vector2(-15, 12), 6.0],
			["Sea up to the map next to it", 0, W.SEA, Vector2(15, 10), Vector2(30, 12), 6.0],
			["Island near the border", 0, W.RAISE, Vector2(24, 10), Vector2(27, 11), 3.0],
			["Hill on the beach", 0, W.RAISE, Vector2(-14, 2), Vector2(-4, 2), 4.0]]:
		for pair in pairs:
			paint.call(pair[step_size[1]], step_size[2], step_size[3], step_size[4], step_size[5])
		var before: RefCounted = pairs[1][step_size[1]]._water._sea
		var calls: int = fetch.call(pairs[1])
		_check(calls > 0 and calls < 500 and pairs[1][step_size[1]]._water._sea != before and water.call(pairs[0]) == water.call(pairs[1]), "%s: the same waves on both maps in the end" % step_size[0])
	_check(not pairs[1][0].catch_up_sea() and not pairs[1][1].catch_up_sea(), "After that nothing is pending anymore")
	var t: TerrainWorld = pairs[1][0]
	paint.call(t, W.SEA, Vector2(-20, -20), Vector2(-10, -20), 5.0)
	t.data = TerrainData.create_new(32) # A smaller map arrives in the middle of the follow-up work.
	_check(not t.catch_up_sea() and t._water._sea == null, "A new map forgets what was pending from the old one")
	for pair in pairs:
		for w: TerrainWorld in pair:
			w.free()


func _check_shader() -> void:
	print("Fast ground")
	var e: Node = load("res://web/web_editor.tscn").instantiate()
	root.add_child(e)
	await process_frame
	var t: TerrainWorld = e._terrain
	var code := t._material.shader.code
	_check(t.is_fast() and "#define FAST 1" in code, "The editor in the browser uses the fast shader")
	_check("#define DISPLAYS 1" in code, "Brush circle and contour lines stay anyway")
	var shader := t._material.shader
	t.data.ensure_tint()
	t.refresh(t.data.everything(), TerrainData.Layer.COLOR)
	_check(t._material.shader == shader, "On the first coloring the browser has nothing to recompile")
	e.free()


## The page only draws what terrain_options.gd lists, so it has to know every kind of control and every icon.
func _check_tools() -> void:
	print("Tools")
	const Tools := preload("res://addons/terrain_editor/terrain_tools.gd")
	var page := FileAccess.get_file_as_string("res://web/shell.html")
	var e: Node = load("res://web/web_editor.tscn").instantiate()
	e._web = Page.new()
	root.add_child(e)
	while e._is_loading or e._web.controls_json.is_empty():
		await process_frame
	var o: RefCounted = e._options
	var unknown := {}
	var pictures: Dictionary = e._web.pictures
	for w: int in Tools.TOOLS:
		for change: Array in [[], ["draw", "row"], ["draw", "outline"], ["draw", "brush"], ["draw", "single"], ["as_patch", true], ["panel", null], ["open", "pick"]]:
			o.choose(w)
			if change:
				o.act(change[0], change[1])
			e._process(0.016)
			var shown: Dictionary = JSON.parse_string(e._web.controls_json)
			for c: Dictionary in shown.strip + shown.pick + shown.panel + shown.menu + shown.groups + shown.groups[0].tools:
				if c.has("t") and not RegEx.create_from_string("\\n\\t%s(,|:|\\()" % c.t).search(page):
					unknown[c.t] = true
				for item: Dictionary in c.get("items", []) + [c]:
					if item.get("icon", "") and not FileAccess.file_exists("res://addons/terrain_editor/icons/%s.svg" % item.icon) or item.get("image", "") and not pictures.has(item.image):
						unknown[str(c.get("id", c.get("name"))) + " " + str(item.get("text"))] = true
			o.as_patch = false
	_check(unknown.is_empty() and pictures.size() > 50, "The page knows every control and has %d images %s" % [pictures.size(), unknown.keys()])
	var d: TerrainData = e._terrain.data
	var tap := func(x: float) -> void:
		for operation: String in ["down", "up"]:
			e._handle_messages("z|%s|7|pen|%.3f|0.6|0.5|0|0|0" % [operation, x])
			e._process(0.016)
	for w: int in Tools.PLACED:
		o.choose(w)
		tap.call(0.5)
		var placed: int = d.objects[-1].size() / TerrainData.STEP_SIZE
		e._handle_messages("o|reverse|0|true")
		tap.call(0.5)
		_check(placed == 1 and d.objects[-1].is_empty(), "%s: a tap places one, reversed it removes it" % Tools.TOOLS[w][0])
	o.choose(W.TREE)
	e._handle_messages("o|draw|0|\"brush\"")
	e._handle_messages("o|only_suitable|0|false")
	e._handle_messages("o|strength|1|100")
	_check(o.scatter_types == [o.type] and o.scatters(), "The brush takes over the chosen tree")
	for x in 12:
		e._handle_messages("z|%s|7|pen|%.3f|0.6|0.5|0|0|0" % ["down" if x == 0 else "move", 0.4 + x * 0.02])
		e._process(0.05)
	e._handle_messages("z|up|7|pen|0.62|0.6|0.5|0|0|0")
	e._process(0.016)
	var sown: int = d.objects[d.types.find(o.type)].size() / TerrainData.STEP_SIZE
	_check(sown > 3, "And spreads it freely (%d)" % sown)
	e._command("undo", "")
	_check(not d.types.has(o.type) or d.objects[d.types.find(o.type)].is_empty(), "One undo takes all of them back")
	e.free()


## Takes the place of the page.
class Page:
	extends "res://app/app_web.gd"
	var controls_json := ""
	func _init() -> void: invocation = func(_js: String) -> void: pass
	var pictures := {}
	func controls(json: String) -> void:
		controls_json = json
		pictures.merge(JSON.parse_string(json).pictures)


func _check_editor() -> void:
	print("Operation")
	var e: Node = load("res://web/web_editor.tscn").instantiate()
	root.add_child(e)
	await process_frame
	e._options.choose(W.RIVER)
	var pen := func(operation: String, x: float) -> String: return "z|%s|7|pen|%.3f|0.6|0.5|0|0|0" % [operation, x]
	e._backlog = PackedStringArray([pen.call("down", 0.4), pen.call("move", 0.45), pen.call("move", 0.5), pen.call("move", 0.55)])
	_check(e._is_outdated(1) and not e._is_outdated(3) and not e._is_outdated(0), "Of a hovering pen only the last point counts")
	e._handle_messages(e._backlog[0])
	_check(e._painter == 7 and not e._is_outdated(1), "A line gets every point")
	for i in [1, 2, 3]:
		e._handle_messages(e._backlog[i])
	e._backlog.clear()
	e._handle_messages(pen.call("up", 0.6))
	var d: TerrainData = e._terrain.data
	_check(e._line_finished and d.water.count(TerrainData.NO_WATER) == d.water.size(), "On release the trace appears first")
	e._process(0.016)
	_check(d.water.count(TerrainData.NO_WATER) < d.water.size() and e._terrain._water.surfaces.any(func(m: MeshInstance3D) -> bool: return m.mesh != null) and e._back.is_empty(), "The water in the next frame")
	e._process(0.016)
	_check(e._back.size() == 1 and e._painter == -1 and not e._line_finished, "Then the follow-up work")
	e._command("undo", "")
	_check(d.water.count(TerrainData.NO_WATER) == d.water.size() and e._terrain._water.surfaces.all(func(m: MeshInstance3D) -> bool: return m.mesh == null), "Undo removes it completely")
	var image := root.get_viewport()
	for drop: Array in [["Too slow: the picture gets coarser", 0.04, 0.02, true], ["If that does not help, it stays sharp", 0.04, 0.04, false]]:
		image.scaling_3d_scale = 0.7
		e._sharpness_min = 0.4
		e._sharpness_before = 0.0
		e._measurement = Vector2.ZERO
		for duration: float in [drop[1], drop[2]]:
			for i in ceili(1.6 / duration):
				e._image_around = Time.get_ticks_usec() - int(duration * 1000000.0)
				e._measure_tempo()
		_check((image.scaling_3d_scale < 0.69) == drop[3], "%s (%.2f)" % [drop[0], image.scaling_3d_scale])
	image.scaling_3d_scale = 1.0
	var tally := func(dist: int, beat: float) -> float: # Slightly inaccurate, like a real screen.
		var drawn := 0
		for i in roundi(beat * 4.0):
			drawn += int(e._is_image_due(dist + roundi(i * 1000000.0 / beat) + (i * 7919) % 1500))
		return drawn / 4.0
	const START := 5000000
	for drop: Array in [[60.0, 0, 60], [120.0, 0, 60], [40.0, 0, 40], [60.0, 10, 60], [60.0, 16, 30], [120.0, 55, 30], [60.0, 61, 10], [120.0, 600, 10]]:
		e._active_around = START
		e._due = 0
		var per_second: float = tally.call(START + int(drop[1]) * 1000000, drop[0])
		_check(absf(per_second - drop[2]) < 0.8, "No input for %d s, screen at %.0f Hz: %.1f frames per second" % [drop[1], drop[0], per_second])
	e._active_around = START + 700000000
	_check(e._is_image_due(START + 700000001), "The next input is drawn immediately")
	RenderingServer.render_loop_enabled = false
	e._is_loading = true
	_check(RenderingServer.render_loop_enabled, "While loading the editor draws every frame")
	e._is_loading = false
	RenderingServer.render_loop_enabled = false
	e.free()
	_check(RenderingServer.render_loop_enabled, "And also when the editor is gone")
