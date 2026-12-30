extends Node3D
## Terrain editor for the browser. Paints with the same brush as the add-on and hands out the map as a .res file.
##
## The toolbar is HTML and lives in shell.html. Pointers and commands come from there, because only the browser knows
## whether a pen, a finger or a mouse touches the picture. The pen paints, fingers move the camera.
##
## Up to four connected maps come from Godot at once. A stroke across the border paints on all maps that it
## reaches and that are currently visible, each with its own brush.

const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const Cursor := preload("res://addons/terrain_editor/terrain_cursor.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const Options := preload("res://addons/terrain_editor/terrain_options.gd")
const Edits := preload("res://addons/terrain_editor/terrain_edits.gd")
const BuildingSite := preload("res://addons/terrain_editor/terrain_building_site.gd")
const DecalImage := preload("web_decal.gd")
const WarmUp := preload("web_warm_up.gd")
const LineEditor := preload("res://addons/terrain_editor/terrain_line_editor.gd")
const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const World := preload("web_world.gd")
const Borders := preload("res://addons/terrain_editor/terrain_borders.gd")
const Objects := preload("web_objects.gd")
const Tools := preload("res://addons/terrain_editor/terrain_tools.gd")
const W := Brush.Tool
enum Tut { PAINTS, DRAGS_LINE, STAMPS, STICKS_TO, DRAGS_POINT, DRAGS_PATCH, DRAGS_OBJECT, DRAGS_WATER } ## What the currently active pointer is doing.
const SAFE_COPY := "user://safe_copy.res" ## Lives in the browser's storage and comes back after reloading.
const UNSENT := "user://unsent.bin" ## The same if the map comes from Godot: the state that is still missing there.
const IMAGES := 60 ## The editor draws no more frames per second than this, which saves battery and keeps the tablet cool.
const REST: Array[Vector2i] = [Vector2i(60, 10), Vector2i(15, 30)] ## After this many seconds without input, only this many. The longest first.
const BRUSH_PATH := 6.0 ## Pen points closer together than this are dropped while painting, in points on the screen.
const STEPS := 60 ## This many strokes can be undone.
const EDGE_RANGE := 12.0 ## How far a stroke reaches beyond the brush at most, for example with shores and embankments.

@onready var _camera: Camera3D = $Camera

var _web: Object ## The interface: "terrainWeb" from shell.html in the browser, app/app_web.gd in the app, otherwise null.
var _parts := Callable() ## Only in the app: returns custom models and images for their checksum.
var _options := Options.new() ## All settings and the controls for them, the same as in Godot.
var _cursor := Cursor.new(_options)
var _edits := Edits.new() ## Changed types and textures.
var _appearance: TerrainAppearance
var _worlds: Array[World] = []
var _w: World: ## The selected map. The last stroke began on it, and the menu applies to it.
	set(value):
		_w = value
		_options.terrain = value.terrain
		_options.shader = value.settings.get(&"ground_shader", 0)
		_controls_old = true
var _below: World ## The map under the pointer.
var _terrain: TerrainWorld:
	get: return _w.terrain
var _lines: LineEditor:
	get: return _w.lines
var _brush: Brush:
	get: return _w.brush
var _plane: CanvasLayer
var _scaling := 1.0
var _arrival: Array[Dictionary] = [] ## Maps from Godot that still have to be set up.
var _borders: Borders ## Between all visible maps, null: search again first.
var _border_worlds: Array[World] = []
var _active_tool: int:
	get: return _options.active_tool
var _controls_old := false ## The page still shows the previous controls.
var _page_ready := false
var _pictures_sent := {} ## The page has these images already.
var _docking := LineEditor.Docking.new()

var _pointer := {} ## Number of the pointer -> { kind, pos, key_event, rests }. "pos" goes from 0 to 1 across the picture.
var _painter := -1 ## This pointer is painting right now.
var _tut := Tut.PAINTS
var _pos := Vector2.INF ## Like all positions here in shared coordinates, see web_world.gd.
var _stretch := PackedVector2Array() ## Where the pen has been since _most_recent. If the editor stalls, that is many points at once.
var _pen := Vector2.INF ## Where in the picture it last counted.
var _most_recent := Vector2.INF
var _starting := Vector2.ZERO ## Where the stroke began.
var _pressure := 1.0
var _reversed := false ## Applies to the current stroke.
var _smooth_surface := false
var _start_height := 0.0
var _next_preview := 0
var _path := PackedVector2Array() ## Path of a line that is currently being drawn.
var _straight := false
var _angle := false
var _band_new := false
var _coated := 0 ## This many points of _path are already under the blue overlay while painting lake and sea.
var _color_remains := false ## The basin is finished, the water follows in the next frames. The overlay stays until then.
var _line_finished := false ## Released, the calculation happens in the next frame. Until then the whole trail is visible.
var _line_shown := false ## It is already on screen, only the finishing work is missing.
var _sticker_open: Array[Dictionary] = [] ## Parts of a step whose decals only follow in the next frame. On walls the sampling takes time.
var _backlog := PackedStringArray() ## Messages whose turn only comes afterwards.
var _hit := {} ## Surface under the pointer while applying decals, with its map as "world".
var _last_hit := {}

var _objects := Objects.new() ## What else is in the scene in Godot.
var _sent_objects := []

## Each step is { parts }, per changed map { world, previous, following }. A moved object is included as "item".
var _back: Array[Dictionary] = []
var _ahead: Array[Dictionary] = []

var _target := Vector3.ZERO ## The camera orbits this point.
var _yaw := 0.6
var _steepness := 0.8
var _spacing := 70.0

var _godot := {} ## If the maps come from Godot: { directory }, otherwise empty.
var _unsent := false
var _is_loading := false: ## Preparation is still running, see web_warm_up.gd. It should go as fast as it can.
	set(value):
		_is_loading = value
		RenderingServer.render_loop_enabled = true
		_active_around = Time.get_ticks_usec()
var _active_around := 0 ## When something was last entered, in microseconds.
var _boundary := IMAGES ## How many frames per second there are right now, see REST.
var _due := 0 ## When the next frame is drawn, in microseconds.
var _drawn := 0 ## This many frames in this second.
var _second := 0
var _frames_per_second := 0
var _old_revision: Array[Dictionary] = [] ## Unsent maps that still need a decision.

var _sharpness_min := 0.0 ## How coarse the 3D picture may get, 0: stop adjusting.
var _sharpness_before := 0.0 ## Before the last step, 0: none being tried out.
var _tempo_before := 0.0 ## Seconds per frame before it.
var _measurement := Vector2.ZERO ## Seconds and frames since the last check.
var _image_around := 0

var _back_up_in := -1.0
var _report_in := 0.0


func _enter_tree() -> void:
	# Both must be set before the terrain builds itself.
	TerrainConnector.in_editor = true
	_connect_options()
	var t: TerrainWorld = $TerrainWorld
	t.remember_hittable = true
	t.only_draw = true
	t.sea_later = true
	t.ground_shader = 2 # The full one is too slow for tablets, and in the browser the terrain does not switch it off by itself.
	_w = World.new()
	_w.terrain = t
	_worlds = [_w]
	if OS.has_feature("web"):
		_web = JavaScriptBridge.get_interface("terrainWeb")
	if _web:
		var package := String(_web.package())
		if package:
			_arrival = _take_package(Marshalls.base64_to_raw(package))
	if _arrival and not t.everything_ready: # In the app only once the models are prepared.
		t.data = _arrival[0].data
	t.appearance = _appearance


func _ready() -> void:
	if _godot.is_empty() and FileAccess.file_exists(SAFE_COPY):
		var old := _read_map(SAFE_COPY)
		if old:
			_terrain.data = old
	_plane = CanvasLayer.new()
	add_child(_plane)
	_objects.height_at = _height_at
	_objects.camera = _camera
	add_child(_objects)
	_plane.add_child(_objects.grips)
	if _web:
		var density := float(JavaScriptBridge.eval("window.devicePixelRatio || 1", true)) if OS.has_feature("web") else DisplayServer.screen_get_scale()
		_scaling = density
		_objects.scaling = density
		# High-resolution tablets would otherwise have to compute up to four times as many pixels.
		get_viewport().scaling_3d_scale = clampf(1.4 / density, 0.5, 1.0)
		_sharpness_min = minf(0.8 / density, 1.0)
	if _terrain.everything_ready:
		_is_loading = true
		await WarmUp.prepare_models(_terrain, _options, _report_progress)
	_set_on_ground(_arrival)
	_arrival = []
	if _worlds.size() > 1:
		_show_everything()
	else:
		_place_camera()
	if _web:
		await WarmUp.run(_camera, _options, _terrain, _report_progress, _objects.meshes())
		_is_loading = false
		start_page()
		if _godot:
			_web.unsent(_unsent)
			if _old_revision:
				_web.ask_revision()
	_report_status()
	_report_maps()


func _process(delta: float) -> void:
	if _is_loading:
		return
	if _sticker_open: # Before everything else, because the next message may already change the map again.
		for t in _sticker_open:
			t.world.image.refresh(_where_ground(t.world, t.following), where_objects(t.previous, t.following))
		_sticker_open = []
	if _line_finished:
		if _line_shown:
			_finish_stroke()
		else:
			_show_line()
	if _web:
		_backlog.append_array(String(_web.take()).split("\n", false))
		if _backlog or _painter >= 0:
			_active_around = Time.get_ticks_usec()
		var i := 0
		while i < _backlog.size() and not _line_finished:
			if not _is_outdated(i):
				_handle_messages(_backlog[i])
			i += 1
		_backlog = _backlog.slice(i)
	if _controls_old and _page_ready:
		_show_controls()
	if _painter >= 0 and _tut == Tut.PAINTS:
		_paint_further(minf(delta, 0.1))
	if _band_new:
		_band_new = false
		_show_band()
		_show_brush()
	if _painter < 0 and not _line_finished: # While painting, the stroke has priority.
		var open := false
		for w in _worlds:
			if w.terrain.catch_up_sea():
				open = true
				break
		if _color_remains and not open:
			_remove_band()
	if _back_up_in > 0.0 and _painter < 0:
		_back_up_in -= delta
		if _back_up_in <= 0.0:
			if _godot.is_empty():
				ResourceSaver.save(_terrain.data, SAFE_COPY, ResourceSaver.FLAG_COMPRESS)
			else:
				_write(UNSENT, _response())
	if _is_image_due(Time.get_ticks_usec()) and _boundary == IMAGES:
		_measure_tempo()
	_report_in -= delta
	if _report_in <= 0.0:
		_report_in = 0.2
		_report_state()


func _exit_tree() -> void:
	RenderingServer.render_loop_enabled = true


## Turns drawing on or off for this frame so that on average at most IMAGES per second come out, and fewer when
## idle. Engine.max_fps is no good for this: on the iPad it puts the main thread to sleep, which the interface also
## runs on, and input would only arrive with the next frame. This way, input is still checked on every call.
func _is_image_due(now: int) -> bool:
	var boundary := IMAGES
	for step_height in REST:
		if now - _active_around >= step_height.x * 1000000:
			boundary = step_height.y
			break
	if boundary != _boundary:
		if boundary > _boundary: # Woken up, so draw immediately and measure the speed from scratch.
			_due = 0
			_image_around = now
			_measurement = Vector2.ZERO
		_boundary = boundary
	var beat := 1000000 / boundary
	var yes := now + 4000 >= _due # The screen never hits the beat exactly.
	RenderingServer.render_loop_enabled = yes
	if yes:
		_due = maxi(_due, now - beat) + beat
		_drawn += 1
	if now - _second >= 1000000:
		_frames_per_second = roundi(_drawn * 1000000.0 / (now - _second))
		_drawn = 0
		_second = now
	return yes


## If the device cannot manage 45 frames per second, the 3D picture gets coarser step by step. If that does not help, for example
## because low power mode limits it to 30 frames, it stays sharp.
func _measure_tempo() -> void:
	var now := Time.get_ticks_usec()
	var duration := (now - _image_around) / 1000000.0
	_image_around = now
	if _sharpness_min <= 0.0 or duration > 0.15: # In that case something was being calculated or the page was in the background.
		return
	_measurement += Vector2(duration, 1.0)
	if _measurement.x < 1.5:
		return
	var per_image := _measurement.x / _measurement.y
	_measurement = Vector2.ZERO
	var image := get_viewport()
	if _sharpness_before > 0.0 and per_image > _tempo_before * 0.93:
		image.scaling_3d_scale = _sharpness_before
		_sharpness_min = 0.0
	elif per_image > 1.0 / 45.0 and image.scaling_3d_scale > _sharpness_min + 0.01:
		_sharpness_before = image.scaling_3d_scale
		_tempo_before = per_image
		image.scaling_3d_scale = maxf(_sharpness_before * 0.8, _sharpness_min)
	else:
		_sharpness_before = 0.0


#region Messages from the browser

## A pen reports up to four times per frame, and after a stall everything comes at once. Drawn lines and decals
## need every point, brushes every one that is a bit further along. Otherwise an arc would turn into a straight line. For everything
## else the last one counts.
func _is_outdated(i: int) -> bool:
	if i + 1 >= _backlog.size() or not _backlog[i].begins_with("z|move|"):
		return false
	var index := _backlog[i].get_slice("|", 2)
	if index.to_int() == _painter and _tut in [Tut.DRAGS_LINE, Tut.STICKS_TO]:
		return false
	if index.to_int() == _painter and _tut in [Tut.PAINTS, Tut.DRAGS_WATER] and _pen != Vector2.INF:
		var t := _backlog[i].split("|")
		if _point(Vector2(t[4].to_float(), t[5].to_float())).distance_to(_point(_pen)) >= BRUSH_PATH * _scaling:
			return false
	return _backlog[i + 1].begins_with("z|move|%s|" % index)


func _handle_messages(text_row: String) -> void:
	var t := text_row.split("|")
	match t[0]:
		"z": # Pointer: action, number, kind, x, y, pressure, button, Shift, Ctrl
			_take_pointer(t[1], t[2].to_int(), t[3], Vector2(t[4].to_float(), t[5].to_float()), t[6].to_float(), t[7].to_int(), t[8] == "1", t[9] == "1")
		"r": # Mouse wheel
			_zoom_in(exp(t[1].to_float() * 0.0015))
		"o": # Control: ID, 1 as long as it is being dragged and then 2, value as JSON
			if t[2] == "2":
				_controls_old = true
				return
			if t[2] == "0":
				_finish_everything()
			_options.act(t[1], JSON.parse_string(text_row.split("|", true, 3)[3]), t[2] == "1")
		"f": # Files for a control
			_take_files(t[1], String(_web.opened()))
		"b": # Command
			_command(t[1], text_row.split("|", true, 2)[2])


func _connect_options() -> void:
	_options.on_touch = true
	_options.own = _edits.keep_files
	_options.store = func(type: Resource, _folder: String, _stem: String) -> Resource:
		type.set_meta(&"key", Edits.NEW + "%08x%08x" % [randi(), randi()])
		_edits.remember(type, &"name")
		_modified([])
		return type
	_options.save = _edits.remember
	_options.get_appearance = func() -> TerrainAppearance:
		if _terrain.appearance == null:
			_appearance = TerrainAppearance.new()
			for w in _worlds:
				if w.terrain.appearance == null:
					w.terrain.appearance = _appearance
		return _terrain.appearance
	_options.count_maps = func() -> int: return _visible_items().size()
	_options.has_neighbor = func(side: int) -> bool: return _world_beside(side) != null
	_options.changed.connect(func() -> void: _controls_old = true)
	_options.tool_switched.connect(_tool_switched)
	_options.adjusted.connect(_show_brush)
	_options.value_set.connect(func(id: String, value: Variant) -> void:
		if _web:
			_web.value(id, value))
	_options.hint_set.connect(func(id: String, text: String, warns: bool) -> void:
		if _web:
			_web.hint_text(id, text, warns))
	_options.reported.connect(func(text: String, error: bool) -> void:
		if error:
			_hint(text)
		else:
			_notice(text))
	_options.edited.connect(_edit_type)
	_options.requested.connect(_requested)
	_options.load_types()
	if ResourceLoader.exists(TerrainAppearance.SHARED):
		_appearance = load(TerrainAppearance.SHARED) as TerrainAppearance
	_docking.all = func() -> Array: return _objects.connectors.values()
	_docking.path_of = func(v: TerrainConnector) -> String: return _objects.connectors.find_key(v)
	_docking.find = func(path: String) -> TerrainConnector: return _objects.connectors.get(path)


func _tool_switched() -> void:
	_finish_everything()
	for w in _worlds:
		w.lines.on = _active_tool == W.LINE
		w.lines.connects = false
		w.image.show_preview(null, {}, {})
	_choose_slope(-1)
	_objects.on = _active_tool == W.SELECTION
	_report_objects()
	if _active_tool == W.SLOPE_TEXTURE:
		_read_slopes()
	_show_brush()


## Tells a page that has just loaded everything it needs.
func start_page() -> void:
	_page_ready = true
	_pictures_sent.clear()
	_web.ready(_w.name)
	_report_objects()
	_controls_old = true


## Sends the page everything it shows. Images only travel once.
func _show_controls() -> void:
	_controls_old = false
	var view: Dictionary = _as_plain(_options.view())
	var pictures := {}
	for key: String in _options.images:
		if not _pictures_sent.has(key):
			_pictures_sent[key] = true
			var image := _options.images[key].duplicate() as Image
			if image.get_width() > 72:
				image.resize(72, 72, Image.INTERPOLATE_LANCZOS)
			pictures[key] = "data:image/png;base64," + Marshalls.raw_to_base64(image.save_png_to_buffer())
	view.merge({ pictures = pictures, draws = _options.draws_line() or _active_tool == W.RAMP, straight = _options.straight or _active_tool == W.RAMP, hides_ink = _options.angle or _options.draws_outline() })
	_web.controls(JSON.stringify(view))


## JSON does not know colors.
static func _as_plain(value: Variant) -> Variant:
	if value is Color:
		return "#" + value.to_html(false)
	if value is Array:
		return value.map(_as_plain)
	if value is Dictionary:
		var out := {}
		for key: String in value:
			out[key] = _as_plain(value[key])
		return out
	return value


## Files from the device as JSON, each { name, data } with Base64.
func _take_files(id: String, content: String) -> void:
	_finish_everything()
	var list: Variant = JSON.parse_string(content)
	var files := []
	for f: Variant in list if list is Array else []:
		var name_ := String(f.name).get_file()
		var bytes := Marshalls.base64_to_raw(f.data)
		if bytes.size() > Edits.MAX_FILE:
			_hint("%s is too large. At most %d MB fit." % [name_, Edits.MAX_FILE / 1048576])
			continue
		var file: Resource = _read_content(bytes) if name_.get_extension() == "res" else Edits.file_from({ name = name_, bytes = bytes })
		if file:
			files.append(file)
		elif name_.get_extension() != "res":
			_hint("%s cannot be read. Models have to be GLB files." % name_)
	if files:
		_options.take_files(id, files)


## Calls a change to a type or a texture and remembers it as a step.
func _edit_type(title: String, redo: Callable, undo: Callable, merge: bool) -> void:
	redo.call()
	if merge and _back and _back[-1].get("title", "") == title:
		_back[-1].edit[0] = redo
		_ahead.clear()
	else:
		_remember_step({ parts = [], edit = [redo, undo], title = title })
	_after_edit()


func _after_edit() -> void:
	for w in _worlds:
		w.image.rebuild() # The decals do not notice it themselves.
	_modified([])


## What the controls cannot do themselves.
func _requested(what: StringName, value: Variant) -> void:
	match what:
		&"line": _adjust_line(value)
		&"connects":
			_lines.connects = value and _lines.index >= 0
			_report_line()
		&"detach": _lines.detach()
		&"remove_point": _lines.delete_point()
		&"remove_line": _lines.assign(null)
		&"slope_index": _choose_slope(value)
		&"slope_texture": _set_slope_texture(value)
		&"new_map": _begin_neighbor()
		&"match_file": _connect_side(value)
		&"match_borders":
			var amount := _match_borders()
			_notice("%d maps matched." % amount if amount else "All visible borders already match.")
		&"holds_borders":
			if value:
				_match_borders()
		&"map_size": _change_size(int(value))
		&"grid": _change_settings([_w], &"grid_size", int(value))
		&"shader": _change_settings(_worlds.duplicate(), &"ground_shader", int(value))
		&"contour_lines":
			for w in _worlds:
				w.terrain.show_contour_lines(value)
		&"snaps":
			for w in _worlds:
				w.lines.snaps = value
			_objects.snaps = value
		&"show_objects":
			_objects.visible = value
			_objects.grips.queue_redraw()
		&"show_names": _objects.names = value
		&"object_rotates": _objects.rotates = value
		&"object_models": _web.ask_models()
		&"object": # Selected from the list: look at it right away.
			_objects.choose(clampi(int(value), -1, _objects.list.size() - 1))
			if _objects.index >= 0:
				_target = _objects.list[_objects.index].pose * (_objects.list[_objects.index].box as AABB).get_center()
				_spacing = clampf((_objects.list[_objects.index].box as AABB).size.length() * 6.0, 8.0, 80.0)
				_place_camera()
			_report_objects()
		_ when _objects.index >= 0:
			match what:
				&"object_undo": _set_object(_objects.list[_objects.index].previous) # To where it is in Godot.
				&"object_ground": _set_object(_objects.on_ground())
				&"fit_ground": _fit_ground()


func _command(what: String, value: String) -> void:
	_finish_everything()
	match what:
		"undo":
			if _back:
				var step_size: Dictionary = _back.pop_back()
				_ahead.append(step_size)
				_apply_state(step_size, "previous")
		"redo":
			if _ahead:
				var step_size: Dictionary = _ahead.pop_back()
				_back.append(step_size)
				_apply_state(step_size, "following")
		"new_map":
			_swap_map(TerrainData.create_new(value.to_int() if value.to_int() in TerrainData.SIZES else 128))
		"size":
			_change_size(value.to_int())
		"open_file":
			var map := _read_content(Marshalls.base64_to_raw(String(_web.opened())))
			if map and _worlds.size() > 1 and map.size != _terrain.data.size:
				_hint("Only a map of %d × %d m fits here next to the others. This one is %d × %d m." % [_terrain.data.size, _terrain.data.size, map.size, map.size])
			elif map:
				_swap_map(map)
		"export":
			_export()
		"sending":
			for w in _worlds:
				w.sent_at = w.strokes
			_edits.mark_sent()
			_sent_objects = _objects.moved_items()
			_web.at_godot(Marshalls.raw_to_base64(_response()))
		"sent":
			_is_sent(value)
		"fetched_data":
			var maps := _take_package(Marshalls.base64_to_raw(String(_web.package())), false)
			if maps:
				_take_fetched(maps)
		"old_revision":
			_take_old_revision()
		"camera":
			_show_everything()
		"map":
			_choose_world(_worlds[clampi(value.to_int(), 0, _worlds.size() - 1)])
			_show_field(_w.patch_area())
		"map_visible":
			_toggle_map(_worlds[clampi(value.get_slice("|", 0).to_int(), 0, _worlds.size() - 1)], value.ends_with("|1"))

#endregion

#region Pointer

func _take_pointer(operation: String, index: int, kind: String, pos: Vector2, pressure: float, key_event: int, shift: bool, strg: bool) -> void:
	match operation:
		"down":
			_set_at_start(index, kind, pos, pressure, key_event, shift, strg)
		"move":
			if index == _painter:
				_pressure = pressure
				_drag(pos)
			elif _pointer.has(index):
				_move_camera(index, pos)
			else: # Mouse or pen is only hovering.
				_find_pos(pos)
				_show_brush(shift, strg)
		"up", "cancel":
			if index == _painter:
				if operation == "up" and _tut != Tut.STICKS_TO:
					_drag(pos)
				if _tut in [Tut.DRAGS_LINE, Tut.DRAGS_WATER]:
					_line_finished = true
				else:
					_finish_stroke()
			elif _painter < 0:
				_remove_band() # The browser already draws before it is clear here whether this will become a line.
			_pointer.erase(index)
			if kind == "touch" and _pointer.is_empty():
				_pos = Vector2.INF
				_hit = {}
				_show_brush()


func _set_at_start(index: int, kind: String, pos: Vector2, pressure: float, key_event: int, shift: bool, strg: bool) -> void:
	_options.close()
	var paints: bool = (kind == "pen" or (kind == "mouse" and key_event == 0) or (kind == "touch" and _options.finger)) and _active_tool != W.CONNECT
	if kind == "touch" and _painter >= 0:
		if _pointer[_painter].kind != "touch":
			_pointer[index] = { kind = kind, pos = pos, key_event = key_event, rests = true } # The palm of the hand while painting with the pen.
			return
		# A second finger means the camera. The stroke that was started was a mistake.
		_discard_stroke()
		paints = false
	elif kind == "touch" and not _pointer.is_empty():
		paints = false
	_pointer[index] = { kind = kind, pos = pos, key_event = key_event, rests = false }
	if not paints:
		return
	if _painter >= 0:
		_finish_stroke()
	_find_pos(pos)
	if not _begin(index, pos, pressure, shift != _options.reverse, shift, strg):
		return
	for other: int in _pointer:
		if other != index:
			_pointer[other].rests = true


## Starts whatever the selected tool does. Returns false if the pointer should move the camera there.
func _begin(index: int, image: Vector2, pressure: float, reverse: bool, shift: bool, strg: bool) -> bool:
	if _active_tool == W.SELECTION:
		var there := _objects.grab(_point(image))
		_report_objects()
		if not there:
			return false
		_painter = index
		_tut = Tut.DRAGS_OBJECT
		return true
	if _active_tool == W.LINE:
		if not _grab_line(_point(image)):
			return false
		_painter = index
		_tut = Tut.DRAGS_POINT
		return true
	if _active_tool == W.DECAL:
		if _hit.is_empty() or _options.decal_type == null:
			return false
		_choose_world(_hit.world)
		_painter = index
		_tut = Tut.STICKS_TO
		_reversed = reverse
		_smooth_surface = false
		_last_hit = {}
		_stick()
		return true
	if _pos == Vector2.INF:
		return false
	if _options.picks_height:
		_options.adopt_height(_below.terrain.data.height_at(_below.local(_pos)))
		_pointer[index].rests = true
		return true
	_choose_world(_below)
	if _active_tool == W.SLOPE_TEXTURE:
		_read_slopes()
		_choose_slope(_options.slopes.at(_w.local(_pos)))
		_pointer[index].rests = true
		return true
	if _color_remains:
		_remove_band()
	_painter = index
	_pressure = pressure
	_reversed = reverse and not (shift and strg and _active_tool in Tools.PLACED) # Together they mean steps of 45°.
	_smooth_surface = _options.can_smooth() and (strg or _options.smoothing)
	_start_height = _height_at(_pos)
	_starting = _pos
	if (_options.is_stamp() and not _smooth_surface) or _options.places(_reversed):
		_tut = Tut.STAMPS # Placing happens on release. That way you can see beforehand what will be created even without a mouse.
		_show_brush()
		return true
	if _options.drags_patch():
		_tut = Tut.DRAGS_PATCH # Filling only happens on release.
		_show_brush()
		return true
	_begin_on(_w)
	_most_recent = _pos
	_stretch.clear()
	_pen = image
	_next_preview = 0
	if Brush.is_line(_brush.active_tool):
		_tut = Tut.DRAGS_LINE
		_path = PackedVector2Array([_pos])
		_straight = strg or _options.straight or _options.angle or _active_tool == W.RAMP
		_angle = _options.angle or (strg and shift)
		_band_new = true
	elif _brush.active_tool in [W.LAKE, W.SEA]:
		_tut = Tut.DRAGS_WATER # Basin, shore and water are only created on release, until then there is color on the ground.
		_path = PackedVector2Array([_pos])
		_coated = 0
		_band_new = true
	else:
		_tut = Tut.PAINTS
		_dab(PackedVector2Array([_pos]), 0.033)
	_show_brush()
	return true


func _drag(image: Vector2) -> void:
	match _tut:
		Tut.DRAGS_POINT:
			_lines.drag(_point(image))
		Tut.DRAGS_OBJECT:
			_objects.drag(_point(image), _field().grow(Objects.EDGE))
		Tut.STICKS_TO:
			_find_pos(image)
			_stick()
		Tut.DRAGS_PATCH:
			_find_pos(image)
			_make_equal_sided()
			_show_brush()
		Tut.DRAGS_LINE when _options.draws_outline():
			_find_pos(image)
			_make_equal_sided()
			_band_new = true
		Tut.DRAGS_LINE:
			_find_pos(image)
			if _path[-1].distance_to(_pos) > 0.2:
				_path.append(_pos)
			if _angle:
				var dist := _pos - _path[0]
				_pos = _path[0] + Vector2.from_angle(snappedf(dist.angle(), PI / 4.0)) * dist.length()
			_band_new = true # This also moves the brush circle, once per frame.
		Tut.DRAGS_WATER:
			_find_pos(image)
			_pen = image
			if _path[-1].distance_to(_pos) > 0.2:
				_path.append(_pos)
			_band_new = true
		_:
			_find_pos(image)
			if _tut == Tut.PAINTS and _painter >= 0:
				_pen = image
				_stretch.append(_pos)
			_show_brush()


func _make_equal_sided() -> void:
	if _options.equal_sided:
		var dist := _pos - _starting
		var broad := maxf(absf(dist.x), absf(dist.y))
		_pos = _starting + Vector2(broad if dist.x >= 0.0 else -broad, broad if dist.y >= 0.0 else -broad)


func _point(image: Vector2) -> Vector2:
	return image * get_viewport().get_visible_rect().size


func _ray(image: Vector2) -> Array[Vector3]:
	return [_camera.project_ray_origin(_point(image)), _camera.project_ray_normal(_point(image))]


func _find_pos(image: Vector2) -> void:
	var s := _ray(image)
	var sticks_to := _active_tool == W.DECAL
	# During a stroke the ground from before counts, otherwise the brush chases the ground it is raising.
	var stroke := _painter >= 0 and _tut in [Tut.PAINTS, Tut.DRAGS_LINE, Tut.DRAGS_WATER]
	var next := INF
	var here := Vector2.INF
	if sticks_to:
		_hit = {}
	for w in _visible_items():
		var start := s[0] - w.pos
		var pos: Vector3
		var t := {}
		if sticks_to:
			t = w.terrain._decal.key_at(start, s[1])
			if t.is_empty():
				continue
			pos = t.pos
		else:
			pos = w.brush.ray(start, s[1]) if stroke and w.paints else w.terrain.data.ray(start, s[1])
			if pos == Vector3.INF:
				continue
		if start.distance_to(pos) < next:
			next = start.distance_to(pos)
			here = w.shared(Vector2(pos.x, pos.z))
			_below = w
			if sticks_to:
				_hit = t
				_hit.world = w
	if here != Vector2.INF or _painter < 0 or sticks_to:
		_pos = here


func _show_brush(shift := false, strg := false) -> void:
	var paints := _painter >= 0
	var removes: bool = _reversed if paints else shift != _options.reverse
	var smooths: bool = _smooth_surface if paints else _options.can_smooth() and (strg or _options.smoothing)
	var corner := _starting if paints and _tut == Tut.DRAGS_PATCH else Vector2.INF
	var shows_shape: bool = _pos != Vector2.INF and _options.has_shape() and not smooths and (not paints or _tut == Tut.STAMPS)
	for w in _visible_items(): # The shape continues across the border.
		if shows_shape and w.patch_area().grow(_options.radius()).has_point(_pos):
			_cursor.show_shape(w.terrain, w.local(_pos), removes, _height_at(_pos) - w.pos.y)
		else:
			Cursor.hide_shape(w.terrain)
	if _active_tool == W.DECAL:
		_show_nearest_decal(removes)
	if _show_placed(removes):
		return
	for w in _visible_items(): # So does the circle.
		_cursor.show_brush(w.terrain, w.local(_pos), removes, smooths, w.local(corner))


## Shows what will be placed next, or what disappears. Returns false for other tools.
func _show_placed(removes: bool) -> bool:
	var here := _world_at(_pos) if _options.places(removes) and _pos != Vector2.INF else null
	for w in _worlds:
		if w != here or removes:
			w.terrain.show_object(null)
		if here and w != here:
			Cursor.hide(w.terrain)
	if here == null:
		return false
	_cursor.show_placed(here.terrain, here.local(_pos), removes)
	return true


func _show_nearest_decal(removes: bool) -> void:
	var world: World = _hit.get("world")
	for w in _worlds:
		if w != world or _options.decal_type == null or _painter >= 0:
			w.image.show_preview(null, {}, {})
	if world == null or _options.decal_type == null or _painter >= 0:
		return
	var p := world.brush
	_options.apply(p, _terrain, false)
	var a := p.nearest_decal
	if a.is_empty() or a.get("type") != p.decal_type or a.get("basis") != p.radius:
		p.randomize_decal()
		a = p.nearest_decal
		a.type = p.decal_type
		a.basis = p.radius
	world.image.show_preview(p.decal_type, a, _hit, removes)

#endregion

#region Painting

func _paint_further(dt: float) -> void:
	if _stretch.is_empty() or _stretch[-1] != _pos:
		_stretch.append(_pos)
	var positions := _steps_along(_most_recent, _stretch)
	_stretch.clear()
	if positions.is_empty() and Brush.acts_continuously(_brush.active_tool, _brush.slope):
		positions.append(_pos)
	_most_recent = _pos
	_dab(positions, dt)


## Where the brush is applied when it travels this distance from "start": in equal steps, the last one exactly at the end.
func _steps_along(start: Vector2, stretch: PackedVector2Array) -> PackedVector2Array:
	var positions := PackedVector2Array()
	var long := 0.0
	var of := start
	for p in stretch:
		long += of.distance_to(p)
		of = p
	var steps := ceili(long / maxf(_brush.radius * 0.35, 0.25))
	var there := 0.0
	of = start
	for p in stretch:
		var piece := of.distance_to(p)
		while positions.size() < steps - 1 and long * (positions.size() + 1.0) / steps <= there + piece:
			positions.append(of.lerp(p, (long * (positions.size() + 1.0) / steps - there) / piece))
		there += piece
		of = p
	if steps:
		positions.append(stretch[-1])
	return positions


## Paints lake or sea along the entire drawn path.
func _paint_water() -> void:
	_dab_once(_path[0], 0.033)
	for pos in _steps_along(_path[0], _path.slice(1)):
		_dab_once(pos, 0.033)


## Lets the current stroke paint on this map too. All follow the height at which it began.
func _begin_on(w: World) -> void:
	_options.apply(w.brush, _terrain, _smooth_surface)
	w.brush.reverse = _reversed
	if _options.places(_reversed): # Also while drawing rows.
		w.brush.active_tool = W.PLACE
	var full := w.brush.full_message(w.terrain.data)
	if full:
		_hint(full)
	w.brush.push_button = w.terrain._decal.key_at
	w.brush.begin(w.terrain.data, w.local(_starting))
	if w != _w:
		w.brush.follow(_brush, _w.pos.y - w.pos.y)
	elif _active_tool == W.SEA and _terrain.data.sea_level() == TerrainData.NO_WATER and _terrain.data.water_at(w.local(_starting)) == TerrainData.NO_WATER:
		for other in _visible_items(): # The sea next door continues here at the same height.
			var mirror := other.terrain.data.sea_level()
			if mirror > TerrainData.NO_WATER:
				w.brush._target_height = mirror + other.pos.y - w.pos.y
	w.open = Rect2i()
	w.open_layers = 0
	w.paints = true


## Paints with all maps that the brush reaches at this position.
func _dab_once(pos: Vector2, dt: float) -> void:
	for w in _visible_items():
		if not w.paints:
			if not w.patch_area().grow(_brush.radius + EDGE_RANGE).has_point(pos):
				continue
			_begin_on(w)
		w.brush.strength = _brush.strength
		var r := w.brush.dab(w.local(pos), dt)
		if r.has_area():
			w.open = w.open.merge(r) if w.open.has_area() else r
			w.open_layers |= w.brush.dab_layers


func _dab(positions: PackedVector2Array, dt: float) -> void:
	if Brush.acts_continuously(_brush.active_tool, _brush.slope) and _options.pressure and _pointer[_painter].kind == "pen":
		_brush.strength = _options.strengths.get(_brush.active_tool, 0.0) / 100.0 * lerpf(0.15, 1.6, _pressure)
	for pos in positions:
		_dab_once(pos, dt / positions.size())
	# If the preview takes longer, draw less often so that the brush stays smooth.
	var now := Time.get_ticks_usec()
	if now < _next_preview or not _worlds.any(func(w: World) -> bool: return w.paints and w.open_layers != 0):
		return
	for w in _worlds:
		if w.paints and w.open_layers:
			w.terrain.preview(w.open, w.open_layers)
			if w.open_layers & TerrainData.Layer.DECAL:
				w.image.refresh()
			w.open = Rect2i()
			w.open_layers = 0
	var end_point := Time.get_ticks_usec()
	_next_preview = end_point + (end_point - now) * 2


func _stick() -> void:
	if _hit.is_empty():
		return
	var w: World = _hit.world
	if not w.paints:
		_starting = w.shared(Vector2(_hit.pos.x, _hit.pos.z))
		_begin_on(w)
	var p := w.brush
	var previous := p.layers_mask
	p.layers_mask = 0
	var last := p.trail(_hit, { pos = _last_hit.pos - w.pos } if _last_hit else {})
	_last_hit = { pos = last.pos + w.pos } if last else {}
	if p.layers_mask:
		w.image.refresh()
	p.layers_mask |= previous


func _finish_everything() -> void:
	if _painter >= 0:
		_finish_stroke()


## Shows a released line as early as possible. Undo, the river network and the surroundings follow one frame later.
func _show_line() -> void:
	_line_shown = true
	if _tut == Tut.DRAGS_WATER: # It is only visible after the finishing work, until then the color stays in place.
		_paint_water()
		return
	_drag_line(true)
	for w in _worlds:
		if w.paints:
			w.terrain.preview(w.brush.region, w.brush.layers_mask)
	_remove_band()


## Draws the dragged line on every map it crosses. Each gets all of it and also sees the terrain
## of the others, otherwise a road would lie at different heights at the border or rivers would flow towards each other.
func _drag_line(net_later := false) -> void:
	if _options.draws_outline() and not TerrainLine.outline_fits(_starting, _pos):
		_hint("Drag out a larger shape, at least 2 meters on each side.")
		return
	var path := _line()
	var about := Rect2(path[0], Vector2.ZERO)
	for p in path:
		about = about.expand(p)
	var included: Array[World] = [_w]
	for w in _visible_items():
		if w != _w and w.patch_area().grow(_brush.radius + EDGE_RANGE).intersects(about, true):
			_begin_on(w)
			included.append(w)
	if _brush.active_tool == W.ROW and _brush.type and _brush.type.kind == TerrainObjectType.Kind.CHAIN:
		for w in included:
			path = w.path_shared(w.brush._connect_row(w.path_local(path)))
	for w in included:
		w.brush.surroundings = _surroundings.bind(w) if included.size() > 1 else Callable()
	path = _anchor(path, included)
	for w in included:
		w.brush.net_later = net_later
		w.brush.outline = TerrainLine.outline(w.local(_starting), w.local(_pos), _options.angular) if _options.draws_outline() else {}
		w.brush.line(w.path_local(path))
		w.brush.net_later = false


## Docks start and end to a connector or to an existing line of the same kind. Returns the course that leads there.
func _anchor(path: PackedVector2Array, included: Array[World]) -> PackedVector2Array:
	var kind: int = { W.RIVER: TerrainLine.Kind.RIVER, W.ROAD: TerrainLine.Kind.ROAD, W.ROW: TerrainLine.Kind.ROW }.get(_brush.active_tool, -1)
	for w in included:
		w.brush.partner.clear()
		w.brush.fixed_ends = Vector2i.ZERO
		w.brush.connections = [{}, {}]
		w.brush.connector = PackedStringArray()
		w.brush.directions = PackedVector2Array()
		w.brush.ends_height = Lines.FREE_SLOT
	if kind < 0 or path.size() < 2 or not _docks():
		return path
	var held := _connectors_at(path[0], path[-1])
	var before := Vector2.INF
	for end_point in 2:
		for w in included:
			if held[end_point] or not w.contains(path[-end_point]):
				continue
			var a := Lines.connection_at(w.terrain.data, w.local(path[-end_point]), kind, _brush.type)
			if a and w.shared(a.pos).distance_to(before) > 1.0:
				before = w.shared(a.pos)
				path[-end_point] = before
				w.brush.connections[end_point] = a
				break
	if held[0] == null and held[1] == null:
		return path
	var ends: Array[Dictionary] = [{}, {}]
	for i in 2:
		if held[i]: # All maps count from the first one, so its terrain gives shared coordinates.
			ends[i] = held[i].pose_on(self)
	var course := Lines.snapped_in(path, ends, _straight)
	for w in included:
		w.brush.connector = PackedStringArray(held.map(func(v: TerrainConnector) -> String: return _docking.path_of.call(v) if v else ""))
		w.brush.directions = course.directions
		w.brush.ends_height = Vector2(ends[0].height - w.pos.y if ends[0] else INF, ends[1].height - w.pos.y if ends[1] else INF)
	return course.path


## Can the line being drawn dock to something?
func _docks() -> bool:
	return not _options.draws_outline() and (_active_tool in [W.RIVER, W.ROAD] or (_brush.type != null and _brush.type.kind == TerrainObjectType.Kind.CHAIN))


## The connectors for the start and end of the line being drawn, each null if there is none.
func _connectors_at(start: Vector2, end: Vector2) -> Array:
	var out := [null, null]
	if _active_tool == W.RIVER or not _docks():
		return out
	for i in 2:
		var pos := end if i else start
		var w := _world_at(pos)
		var v: TerrainConnector = _docking.at(w.terrain, w.local(pos), null if _active_tool == W.ROAD else _brush.type) if w else null
		out[i] = v if v != out[0] else null
	return out


## Height and water level next to a map as they were before the stroke, seen from this map.
func _surroundings(pos: Vector2, of: World) -> Vector2:
	var p := of.shared(pos)
	for w in _worlds:
		if w.paints and w != of and w.contains(p):
			var here := w.brush.before_at(w.local(p))
			var dist := w.pos.y - of.pos.y
			return Vector2(here.x + dist, here.y + dist if here.y > TerrainData.NO_WATER else here.y)
	return Vector2(of.terrain.data.height_at(pos), TerrainData.NO_WATER)


func _finish_stroke() -> void:
	_line_finished = false
	_docking.hold(null, null)
	var shown := _line_shown
	_line_shown = false
	match _tut:
		Tut.DRAGS_POINT:
			_painter = -1
			_lines.release()
			return
		Tut.DRAGS_OBJECT:
			_painter = -1
			var step_size := _objects.release()
			if step_size:
				_remember_move(step_size)
			_report_objects()
			return
		Tut.STAMPS:
			_painter = -1
			_starting = _pos
			if _options.places(_reversed): # Only on the map it is on.
				_choose_world(_world_at(_pos))
				_begin_on(_w)
				_w.brush.dab(_w.local(_pos))
				if not _reversed:
					_options.randomize_placed()
			else:
				_begin_on(_w)
				_dab_once(_pos, 0.033)
		Tut.DRAGS_LINE:
			if not shown:
				_drag_line()
		Tut.DRAGS_WATER:
			if not shown:
				_paint_water()
		Tut.DRAGS_PATCH:
			_painter = -1
			_fill_up()
		Tut.PAINTS:
			if _most_recent != _pos or _stretch:
				_paint_further(0.016)
	_painter = -1
	var parts: Array[Dictionary] = []
	var painted: Array[World] = []
	for w in _worlds:
		if not w.paints:
			continue
		w.paints = false
		w.brush.surroundings = Callable()
		if not w.brush.region.has_area() and not w.brush.layers_mask & (TerrainData.Layer.OBJECTS | TerrainData.Layer.DECAL):
			continue
		var stroke := w.brush.finish()
		if stroke.is_empty() or (w != _w and stroke.previous == stroke.following): # Only brushed next door.
			continue
		w.terrain.refresh(w.brush.region, w.brush.layers_mask)
		parts.append({ world = w, previous = stroke.previous, following = stroke.following })
		painted.append(w)
	if parts:
		parts.append_array(_close_seams(painted))
		_remember(parts)
	if _tut == Tut.DRAGS_WATER and parts:
		_color_remains = true
	else:
		_remove_band() # Only now is the result in place.
	if _tut == Tut.STAMPS and not _active_tool in Tools.PLACED:
		_options.randomize_rotation()
	_show_brush()


## Processes the dragged-out area on every map it reaches.
func _fill_up() -> void:
	var about := Rect2(_starting, Vector2.ZERO).expand(_pos)
	_begin_on(_w)
	for w in _visible_items():
		if w != _w and w.patch_area().grow(EDGE_RANGE).intersects(about, true):
			_begin_on(w)
	for w in _worlds:
		if w.paints:
			w.brush.fill_up(w.local(_starting), w.local(_pos))


func _discard_stroke() -> void:
	_line_finished = false
	_line_shown = false
	_painter = -1
	_remove_band()
	if _tut == Tut.DRAGS_POINT:
		_lines.discard()
	elif _tut == Tut.DRAGS_OBJECT:
		_objects.let_drop()
	for w in _worlds:
		if w.paints:
			w.paints = false
			w.brush.surroundings = Callable()
			var stroke := w.brush.finish()
			if stroke:
				_restore_all(w, stroke.previous)


func _remember_step(step_size: Dictionary) -> void:
	_back.append(step_size)
	if _back.size() > STEPS:
		_back.pop_front()
	_ahead.clear()


## Adds a finished step to the undo list, per map { world, previous, following }.
func _remember(parts: Array[Dictionary], item := {}) -> void:
	_remember_step({ parts = parts, item = item } if item else { parts = parts })
	for t in parts:
		if t.following.has("heights") or t.following.has("decal") or t.following.has("objects"):
			_sticker_open.append(t)
	_modified(_worlds_in(parts))


static func _worlds_in(parts: Array) -> Array[World]:
	var out: Array[World] = []
	for t: Dictionary in parts:
		if not out.has(t.world):
			out.append(t.world)
	return out


## Sets a map to an earlier state and updates the decals accordingly.
func _restore_all(w: World, status: Dictionary) -> void:
	var d := w.terrain.data
	var before := { types = d.types.duplicate(), objects = d.objects.duplicate() }
	w.terrain.apply_state(status)
	if status.has("size"):
		w.image.rebuild()
		_borders = null
	else:
		w.image.refresh(_where_ground(w, status), where_objects(before, status))


## Where a state changes the heights, in meters.
func _where_ground(w: World, status: Dictionary) -> Rect2:
	if not status.has("heights"):
		return Rect2()
	var r: Rect2i = status.region
	return Rect2(Vector2(r.position) * TerrainData.CELL - Vector2.ONE * w.terrain.data.size * 0.5, Vector2(r.size) * TerrainData.CELL)


## Encloses all objects that exist in only one of the two states.
static func where_objects(a: Dictionary, b: Dictionary) -> Rect2:
	var out := Rect2()
	if not a.has("objects") or not b.has("objects"):
		return out
	var amount := {}
	for side: Array in [[a, b, 1], [b, a, -1]]:
		for index in side[0].objects.size():
			var type: TerrainObjectType = side[0].types[index]
			var l: PackedFloat32Array = side[0].objects[index]
			var over_there: int = side[1].types.find(type)
			if over_there >= 0 and side[1].objects[over_there] == l:
				continue
			for i in range(0, l.size(), TerrainData.STEP_SIZE):
				var one_of := [type, l.slice(i, i + TerrainData.STEP_SIZE)]
				amount[one_of] = amount.get(one_of, 0) + side[2]
	for one_of: Array in amount:
		if amount[one_of] != 0:
			var r := Rect2(one_of[1][0], one_of[1][1], 0.0, 0.0).grow(0.1)
			out = out.merge(r) if out.has_area() else r
	return out


func _remember_line_step(e: Dictionary, previous_index: int, _action: String, w: World) -> void:
	w.terrain.refresh(e.region, e.layers_mask)
	var parts: Array[Dictionary] = [{ world = w, previous = e.previous, following = e.following, line_previous = previous_index, line_following = e.spot }]
	if _options.holds_borders and _get_borders().at_edge(_border_worlds.find(w), e.region):
		parts.append_array(_match_all_borders([w]))
	_remember(parts)


## Goes back one step ("previous") or forward again ("following").
func _apply_state(step_size: Dictionary, destination: String) -> void:
	if step_size.has("item"):
		var i := _objects.find(step_size.item.id)
		if i >= 0:
			_objects.spot(i, step_size.item[destination])
			_report_objects()
	if step_size.has("edit"):
		step_size.edit[0 if destination == "following" else 1].call()
		_after_edit()
		_controls_old = true
	var parts: Array = step_size.parts.duplicate()
	if destination == "previous": # Matching happened last, so it is removed first.
		parts.reverse()
	for t: Dictionary in parts:
		_restore_all(t.world, t[destination])
		if t[destination].has("size"):
			t.world.terrain.show_contour_lines(_options.contour_lines)
			_place_camera()
	for w in _worlds_in(parts):
		if w.lines.on:
			w.lines.index = -1
			for t: Dictionary in parts:
				if t.world == w and t.has("line_" + destination):
					w.lines.index = t["line_" + destination]
			w.lines.read()
	_modified(_worlds_in(parts))


func _modified(worlds: Array[World]) -> void:
	_back_up_in = 0.7
	if _active_tool == W.SLOPE_TEXTURE:
		_read_slopes()
	for w in worlds:
		w.strokes += 1
		w.unsent = true
	_report_unsent()
	_report_status()


## Path of the line that is currently being drawn.
func _line() -> PackedVector2Array:
	if _options.draws_outline():
		var shape := TerrainLine.outline(_starting, _pos, _options.angular)
		return TerrainLine.curve(shape.points, shape.corners)
	return PackedVector2Array([_path[0], _pos]) if _straight else Brush.smooth_path(_path)


## Shows the drawn line as a colored band. It lies as its own layer over the picture and not in 3D space: that way it is
## still there while Godot is calculating after the release. The camera is at rest meanwhile, so it always fits the ground.
func _show_band() -> void:
	if _web == null or _painter < 0:
		return
	if _tut == Tut.DRAGS_WATER:
		_show_coating()
		return
	if _tut != Tut.DRAGS_LINE:
		return
	var path := _line()
	if path.size() < 2 or (path.size() == 2 and path[0].distance_to(path[-1]) < 0.05):
		return
	var held := _connectors_at(path[0], path[-1])
	_docking.hold(held[0], held[1])
	path = Brush._with_end(Brush.distribute(path, maxf(0.5, _spacing * 0.01)), path[-1])
	var half := _brush.radius
	if _brush.active_tool == W.ROW: # Also jetties, walls and trees.
		half = 0.3
		if _brush.type and _brush.type.kind == TerrainObjectType.Kind.SINGLE:
			half = maxf(0.3, (_brush.rows - 1) * _brush.spacing * 0.5)
	var image := get_viewport().get_visible_rect().size
	_web.trace(_as_shape(Brush._displace(path, half), Brush._displace(path, -half)), image.x, image.y, "water" if _brush.active_tool == W.RIVER else "")


## While painting lake and sea, colors what the brush has passed over, only the new piece per call.
func _show_coating() -> void:
	var shape := ""
	while _coated < _path.size():
		var here := _path[_coated]
		var before := _path[maxi(_coated - 1, 0)]
		# On long pieces the color should follow the ground.
		var pieces := maxi(ceili(before.distance_to(here) / 4.0), 1)
		for i in pieces:
			var about := _brush_edge(before.lerp(here, i / float(pieces)))
			about.append_array(_brush_edge(before.lerp(here, (i + 1.0) / pieces)))
			shape += _as_shape(Geometry2D.convex_hull(about))
		_coated += 1
	if shape:
		var image := get_viewport().get_visible_rect().size
		_web.coating(shape, image.x, image.y, _reversed)


## The edge of the brush at this position.
func _brush_edge(pos: Vector2) -> PackedVector2Array:
	var r := _brush.radius
	if _brush.angular:
		return [pos + Vector2(-r, -r), pos + Vector2(r, -r), pos + Vector2(r, r), pos + Vector2(-r, r)]
	var out := PackedVector2Array()
	for i in 20:
		out.append(pos + Vector2.from_angle(TAU * i / 20.0) * r)
	return out


## Outline from points on the ground, "back" runs backwards, as a path for SVG.
func _as_shape(toward: PackedVector2Array, back := PackedVector2Array()) -> String:
	back.reverse()
	var out := PackedStringArray()
	for p in toward + back:
		var pos := Vector3(p.x, _height_at(p) + 0.05, p.y)
		if not _camera.is_position_behind(pos):
			var onto := _camera.unproject_position(pos)
			out.append("%.1f %.1f" % [onto.x, onto.y])
	return "M" + "L".join(out) + "Z" if out.size() > 2 else ""


func _remove_band() -> void:
	_band_new = false
	_color_remains = false
	if _web:
		_web.trace("", 1.0, 1.0, "")

#endregion

#region Camera

func _move_camera(index: int, pos: Vector2) -> void:
	var z: Dictionary = _pointer[index]
	var old: Vector2 = z.pos
	z.pos = pos
	if z.rests or _painter >= 0:
		return
	var other := _pointer.keys().filter(func(k: int) -> bool: return k != index and not _pointer[k].rests)
	var wide := get_viewport().get_visible_rect().size
	if other.is_empty():
		if z.kind == "mouse" and z.key_event == 1:
			_push(old, pos)
		else:
			var way := (pos - old) * wide / wide.y
			_yaw -= way.x * 3.5
			_steepness = clampf(_steepness + way.y * 3.0, 0.12, 1.55)
			_place_camera()
		return
	# Two fingers: pan, pinch and rotate in one.
	var is_fixed: Vector2 = _pointer[other[0]].pos
	var a := (old - is_fixed) * wide
	var b := (pos - is_fixed) * wide
	_push((old + is_fixed) * 0.5, (pos + is_fixed) * 0.5)
	if a.length() > 20.0 and b.length() > 20.0:
		_yaw += a.angle_to(b)
		_zoom_in(a.length() / b.length())


## Moves the camera so that the ground stays under the finger.
func _push(of: Vector2, after: Vector2) -> void:
	var plane := Plane(Vector3.UP, _target.y)
	var a := _ray(of)
	var b := _ray(after)
	var p: Variant = plane.intersects_ray(a[0], a[1])
	var q: Variant = plane.intersects_ray(b[0], b[1])
	if p == null or q == null:
		return
	_target += ((p as Vector3) - (q as Vector3)).limit_length(_spacing * 0.3)
	_place_camera()


func _zoom_in(factor: float) -> void:
	_spacing = clampf(_spacing * factor, 1.5, maxf(400.0, _field().size[_field().size.max_axis_index()] * 0.9))
	if factor < 1.0: # Move towards the ground when zooming in, otherwise you could never get close to mountains.
		_target.y = lerpf(_target.y, _height_at(Vector2(_target.x, _target.z)), minf((1.0 - factor) * 1.5, 1.0))
	_place_camera()


func _show_everything() -> void:
	_show_field(_field())


func _show_field(field: Rect2) -> void:
	_target = Vector3(field.get_center().x, 0.0, field.get_center().y)
	_yaw = 0.6
	_steepness = 0.8
	_spacing = maxf(field.size.x, field.size.y) * (0.55 if field == _w.patch_area() else 0.75) # Several should all fit into the picture.
	_place_camera()


func _place_camera() -> void:
	if _color_remains:
		_remove_band()
	elif _painter >= 0 and _tut == Tut.DRAGS_WATER: # With the mouse wheel this also works while painting. Then the color is somewhere else.
		_remove_band()
		_coated = 0
		_band_new = true
	var field := _field()
	_target.x = clampf(_target.x, field.position.x, field.end.x)
	_target.z = clampf(_target.z, field.position.y, field.end.y)
	var way := Vector3(sin(_yaw) * cos(_steepness), sin(_steepness), cos(_yaw) * cos(_steepness))
	var pos := _target + way * _spacing
	pos.y = maxf(pos.y, _height_at(Vector2(pos.x, pos.z)) + minf(1.0, _spacing * 0.25))
	_camera.look_at_from_position(pos, _target, Vector3.UP if _steepness < 1.5 else -Vector3(sin(_yaw), 0.0, cos(_yaw)))
	for w in _worlds:
		w.lines.queue_redraw()
	_objects.grips.queue_redraw()

#endregion

#region Multiple maps

func _visible_items() -> Array[World]:
	return _worlds.filter(func(w: World) -> bool: return w.in_view)


## Rectangle around all visible maps.
func _field() -> Rect2:
	var out := _w.patch_area()
	for w in _visible_items():
		out = out.merge(w.patch_area())
	return out


func _world_at(p: Vector2) -> World:
	if _w.contains(p):
		return _w
	for w in _visible_items():
		if w.contains(p):
			return w
	return null


func _height_at(p: Vector2) -> float:
	var w := _world_at(p)
	return (w if w else _w).height_at(p)


## Sets up the maps from Godot. Without any, it stays with the one that is already there.
func _set_on_ground(maps: Array[Dictionary]) -> void:
	_finish_everything()
	_clear_out_steps()
	for w: World in _worlds.slice(maxi(maps.size(), 1)):
		w.clean_up()
	_worlds = _worlds.slice(0, maxi(maps.size(), 1))
	for i in maps.size():
		var k := maps[i]
		if i == _worlds.size():
			var create_new := World.new()
			create_new.terrain = TerrainWorld.new()
			_prepare_terrain(create_new.terrain)
			_worlds.append(create_new)
		var w := _worlds[i]
		w.name = k.name
		w.map = k.map
		w.state = k.state
		w.pos = k.pos
		w.replaced = false
		w.unsent = k.get("unsent", false)
		w.next_to = k.get("next_to", "")
		w.side = k.get("side", 0)
		w.settings_in_godot = { &"grid_size": k.get("grid", 32), &"ground_shader": k.get("shader", 0) }
		w.settings = w.settings_in_godot.merged(k.get("settings", {}), true)
		w.terrain.grid_size = w.settings.grid_size
		if w.terrain.appearance != k.appearance:
			w.terrain.appearance = k.appearance
		if w.terrain.data != k.data:
			w.terrain.data = k.data
		w.terrain.position = k.pos
		if not w.terrain.is_inside_tree():
			add_child(w.terrain)
	for w in _worlds:
		_equip(w)
		w.show(true)
	_borders = null
	_below = null
	_pos = Vector2.INF
	_hit = {}
	_w = _worlds[0]
	_unsent = _has_unsent()


func _prepare_terrain(t: TerrainWorld) -> void:
	for what: StringName in [&"remember_hittable", &"only_draw", &"sea_later", &"everything_ready", &"supply", &"ground_shader", &"parallax", &"water_blocks"]:
		t.set(what, _worlds[0].terrain.get(what))


## Changes something that only Godot and the game notice.
func _change_settings(worlds: Array, what: StringName, value: int) -> void:
	var before := worlds.map(func(w: World) -> int: return w.settings.get(what, 0))
	var assign := func(values: Array) -> void:
		for i in worlds.size():
			var w: World = worlds[i]
			w.settings[what] = values[i]
			w.terrain.grid_size = w.settings.get(&"grid_size", w.terrain.grid_size)
		_options.shader = _w.settings.get(&"ground_shader", 0)
	var after := []
	after.resize(worlds.size())
	after.fill(value)
	assign.call(after)
	_remember_step({ parts = [], edit = [assign.bind(after), assign.bind(before)] })
	_modified([])


## Gives a map its decals and lines.
func _equip(w: World) -> void:
	if w.image == null:
		w.image = DecalImage.new()
		w.image.terrain = w.terrain
		w.terrain.add_child(w.image)
		w.lines = LineEditor.new()
		w.lines.handle_size = 1.4
		w.lines.reach = 1.8
		w.lines.terrain = w.terrain
		w.lines.camera = _camera
		w.lines.scaling = _scaling
		w.lines.set_anchors_preset(Control.PRESET_FULL_RECT)
		w.lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plane.add_child(w.lines)
		w.lines.changed.connect(_remember_line_step.bind(w))
		w.lines.chosen.connect(_report_line)
		w.lines.reported.connect(_hint)
	w.image.rebuild()
	w.lines.docking = _docking
	w.lines.snaps = _options.snaps
	w.lines.index = -1
	w.lines.on = _active_tool == W.LINE
	w.terrain.show_contour_lines(_options.contour_lines)


func _choose_world(w: World) -> void:
	if w == null or w == _w:
		return
	_w = w
	if _active_tool == W.SLOPE_TEXTURE:
		_read_slopes()
	_report_status()
	_report_maps()


## Tapping a line makes its map the selected one.
func _grab_line(mouse: Vector2) -> bool:
	var order: Array[World] = [_w]
	for w in _visible_items():
		if w != _w:
			order.append(w)
	for w in order:
		if w.lines.grab(mouse):
			_choose_world(w)
			_report_line()
			return true
	return false


## Nobody draws hidden maps; they also stay as they are when painting and matching.
func _toggle_map(w: World, on: bool) -> void:
	var so_far := _visible_items()
	if w.in_view == on or (not on and so_far.size() < 2):
		_report_maps()
		return
	w.show(on)
	_borders = null
	_pos = Vector2.INF
	_hit = {}
	if not on and w == _w:
		_w = _visible_items()[0]
	if on and _options.holds_borders: # It adapts to those that have been painted on in the meantime.
		var parts := _match_all_borders(so_far)
		if parts:
			_remember(parts)
	_place_camera()
	_report_line()
	_report_status()
	_report_maps()


func _get_borders() -> Borders:
	if _borders == null:
		_border_worlds = _visible_items()
		var maps: Array[TerrainData] = []
		var positions: Array[Vector3] = []
		for w in _border_worlds:
			maps.append(w.terrain.data)
			positions.append(w.pos)
		_borders = Borders.new(maps, positions)
	return _borders


## Matches the visible maps to each other and shows it. "leads" and "before" as in terrain_borders.gd.
func _match_all_borders(leads: Array[World] = [], before: Array[TerrainData] = []) -> Array[Dictionary]:
	var g := _get_borders()
	var number_ids := PackedInt32Array()
	for w in leads:
		number_ids.append(_border_worlds.find(w))
	var parts: Array[Dictionary] = []
	for s in g.match_borders(_options.transition, number_ids, before):
		var w := _border_worlds[s.map]
		w.terrain.refresh(s.region, s.layers_mask)
		parts.append({ world = w, previous = s.previous, following = s.following })
	return parts


## The button for it. Returns how many maps have changed.
func _match_borders() -> int:
	if _visible_items().size() < 2:
		return 0
	var parts := _match_all_borders()
	if parts:
		_remember(parts)
	return parts.size()


## After a stroke: with the option, all neighbors follow. Without it, only what the stroke itself has changed across the
## border stays intact. Smoothing, for example, calculates with different neighboring points on each map.
func _close_seams(painted: Array[World]) -> Array[Dictionary]:
	if _visible_items().size() < 2 or (painted.size() < 2 and not _options.holds_borders):
		return []
	var g := _get_borders()
	if not painted.any(func(w: World) -> bool: return g.at_edge(_border_worlds.find(w), w.brush.region)):
		return []
	var before: Array[TerrainData] = []
	if not _options.holds_borders:
		for w in _border_worlds:
			before.append(w.brush._old if w in painted else w.terrain.data)
	return _match_all_borders(painted, before)


func _report_maps() -> void:
	if _web:
		var list := []
		for w in _worlds:
			# All are in the same scene, so the name of the node is enough here.
			list.append({ name = w.name.get_slice(" – ", 1) if w.name.contains(" – ") else w.name, size = w.terrain.data.size, in_view = w.in_view, chosen = w == _w })
		_web.maps(JSON.stringify(list))
	_controls_old = true

#endregion

#region Slopes

## Finds the slopes of the selected map as soon as its ground has changed.
func _read_slopes() -> void:
	_cursor.read_slopes(_terrain)
	_choose_slope(_options.slope_index)


func _choose_slope(index: int) -> void:
	_options.slope_index = index if _active_tool == W.SLOPE_TEXTURE and _options.slopes and index < _options.slopes.list.size() else -1
	for w in _worlds:
		_cursor.show_slope(w.terrain, w == _w)
	_controls_old = true


func _set_slope_texture(kind: int) -> void:
	var e := _cursor.set_slope_texture(_terrain, kind)
	if e.is_empty():
		return
	var parts: Array[Dictionary] = [{ world = _w, previous = e.previous, following = e.following }]
	if _options.holds_borders and _get_borders().at_edge(_border_worlds.find(_w), e.region):
		parts.append_array(_match_all_borders([_w]))
	_remember(parts)

#endregion

#region Map

func _read_map(path: String) -> TerrainData:
	var map := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainData
	return map if map and map.is_valid() else null


## Reads a map file from the device.
func _read_content(content: PackedByteArray) -> TerrainData:
	const PATH := "user://opened.res"
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_buffer(content)
	file.close()
	var map := _read_map(PATH)
	DirAccess.remove_absolute(PATH)
	if map == null:
		_hint("This file is not a readable map. If it contains your own models or textures from your project, the website does not know them.")
	return map


func _clear_out_steps() -> void:
	_back.clear()
	_ahead.clear()
	_sticker_open = []


## Puts an entirely different map in place of the selected one.
func _swap_map(map: TerrainData) -> void:
	_clear_out_steps()
	_pos = Vector2.INF
	_hit = {}
	_terrain.data = map
	_borders = null
	_equip(_w)
	_w.replaced = true
	_show_everything()
	_modified([_w])


func _change_size(meter: int) -> void:
	if meter == _terrain.data.size or not meter in TerrainData.SIZES or _worlds.size() > 1: # Otherwise there would be a gap.
		return
	var step_size := { parts = [{ world = _w, previous = _terrain.data.total(), following = _terrain.data.in_size(meter) }] }
	_back.append(step_size)
	_ahead.clear()
	_apply_state(step_size, "following")
	_show_everything()


## Matches the edge of this map to a neighbor's map, like _connect_side() in plugin.gd.
func _connect_side(neighbor: TerrainData) -> void:
	var result := Borders.connect_side(_terrain.data, _options.side, neighbor, _options.transition)
	_terrain.refresh(result.region, Borders.LAYERS_MASK)
	_remember([{ world = _w, previous = result.previous, following = result.following }] as Array[Dictionary])


## The visible map on this side of the selected one, or null.
func _world_beside(side: int) -> World:
	var way := TerrainData.outside(side as TerrainData.MapSide)
	return _world_at(_w.shared(Vector2(way) * (_terrain.data.size * 0.5 + 1.0)))


## Adds a map on this side. Its edge already matches this one.
func _begin_neighbor() -> void:
	if _worlds.size() >= Package.MAX_COUNT:
		_hint("The tablet can handle at most %d maps at once." % Package.MAX_COUNT)
		return
	var way := TerrainData.outside(_options.side as TerrainData.MapSide)
	var w := World.new()
	w.terrain = TerrainWorld.new()
	_prepare_terrain(w.terrain)
	w.terrain.appearance = _terrain.appearance
	w.terrain.data = Borders.new_neighbor(_terrain.data, _options.side as TerrainData.MapSide, _options.transition)
	w.pos = _w.pos + Vector3(way.x, 0, way.y) * _terrain.data.size
	w.terrain.position = w.pos
	w.name = "New map %d" % (_worlds.size() + 1)
	w.map = Edits.NEW + "%08x%08x" % [randi(), randi()]
	w.next_to = _w.map
	w.side = _options.side
	w.settings = _w.settings.duplicate()
	w.settings_in_godot = w.settings.duplicate()
	add_child(w.terrain)
	_equip(w)
	var show := func(on: bool) -> void:
		if on:
			_worlds.append(w)
		else:
			if _w == w:
				_w = _worlds[0]
			_worlds.erase(w)
		w.show(on)
		w.unsent = on
		_borders = null
		_below = null
		_pos = Vector2.INF
		_show_everything()
		_report_maps()
	show.call(true)
	_remember_step({ parts = [], edit = [show.bind(true), show.bind(false)] })
	_modified([w])

func _export() -> void:
	const PATH := "user://export.res"
	var error := ResourceSaver.save(_terrain.data, PATH, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		_hint("The map could not be saved: " + error_string(error))
		return
	var content := FileAccess.get_file_as_bytes(PATH)
	DirAccess.remove_absolute(PATH)
	_web.exported(Marshalls.raw_to_base64(content))

#endregion

#region Exchange with Godot

## Takes over types and textures from Godot and returns the maps. "with_old" also brings back what has not yet been
## sent from here. Empty means that the package was not readable.
func _take_package(bytes: PackedByteArray, with_old := true) -> Array[Dictionary]:
	var package := Package.unpack(bytes, _parts)
	if package.error:
		_hint(package.error)
		return []
	_options.take_types(package.types, package.foliage_types, package.decal_types, package.grass_types)
	for key: String in package.shapes:
		_options.shapes[key] = package.shapes[key]
	Package.Import.hidden.clear()
	for key: String in package.hidden:
		Package.Import.hidden[key] = true
	_appearance = package.maps[0].appearance
	_edits.clear()
	_godot = { directory = package.directory }
	_objects.assign(package.objects, package.connectors)
	_old_revision.clear()
	var maps: Array[Dictionary] = package.maps
	if not with_old:
		_write(UNSENT, PackedByteArray())
		return maps
	var old := FileAccess.get_file_as_bytes(UNSENT) if FileAccess.file_exists(UNSENT) else PackedByteArray()
	var a := Package.read_response(old, _godot.directory) if old else { error = "empty" }
	if a.error:
		return maps
	if a.edits:
		_resume_edits(a.edits, maps)
	for o: Dictionary in a.objects: # If nobody has moved it in Godot, it also stays where it was here.
		var i := _objects.find(o.id)
		if i >= 0 and Objects.Scene.equal(_objects.list[i].previous, o.previous):
			_objects.spot(i, o.pose)
	for k: Dictionary in a.maps:
		if k.next_to: # Godot does not know it yet.
			var beside := maps.filter(func(m: Dictionary) -> bool: return m.map == k.next_to)
			if beside and maps.size() < Package.MAX_COUNT:
				var way := TerrainData.outside(k.side)
				k.merge({ name = "New map %d" % (maps.size() + 1), pos = beside[0].pos + Vector3(way.x, 0, way.y) * (beside[0].data.size + k.data.size) * 0.5, appearance = beside[0].appearance, grid = beside[0].grid, shader = beside[0].shader, unsent = true })
				maps.append(k)
			continue
		for create_new in maps:
			if create_new.map != k.map:
				continue
			if k.state == create_new.state and not k.replaced: # Nothing has happened in Godot, so things simply continue here.
				create_new.data = k.data
				create_new.settings = k.settings
				create_new.unsent = true
			else:
				_old_revision.append(k)
	return maps


## Applies the changes to types and textures that Godot did not get before the page was closed.
func _resume_edits(content: Dictionary, maps: Array[Dictionary]) -> void:
	var appearance_of := func(map: String) -> TerrainAppearance:
		for k in maps:
			if k.map == map or k == maps[-1]:
				if k.appearance == null:
					k.appearance = TerrainAppearance.new()
				return k.appearance
		return null
	var e := Edits.prepare(content, _godot.directory, Edits.file_from, _edits.keep_files, func(type: Resource, _folder: String, _stem: String) -> Resource: return type, func(_what: Resource, _property: Variant) -> void: pass, appearance_of)
	for step: Array in e.steps:
		step[0].call()
	var lists := [_options.types, _options.foliage_types, _options.decal_types, _options.grass_types]
	for type in _edits.resume(content, _godot.directory, appearance_of):
		lists[Edits.CLASSES.find(type.get_script())].append(type)
	_appearance = maps[0].appearance


## Swaps everything for the freshly fetched maps. The app prepares new models and textures beforehand.
func _take_fetched(maps: Array[Dictionary]) -> void:
	if _terrain.everything_ready:
		_is_loading = true
		var list: Array[TerrainAppearance] = []
		list.assign(maps.map(func(k: Dictionary) -> TerrainAppearance: return k.appearance))
		await WarmUp.prepare_textures(get_tree(), list, _report_progress)
		await WarmUp.prepare_models(_terrain, _options, _report_progress)
	_set_on_ground(maps)
	_show_everything()
	if _terrain.everything_ready or _objects.meshes():
		_is_loading = true
		await WarmUp.run(_camera, _options, _terrain, _report_progress, _objects.meshes())
		_is_loading = false
	start_page()
	_report_status()
	_report_maps()
	_report_unsent()


func _take_old_revision() -> void:
	var older_item := _old_revision
	_old_revision = []
	for k in older_item:
		for w in _worlds:
			if w.map == k.map:
				_choose_world(w)
				_swap_map(k.data)
				w.state = k.state # This way Godot asks before replacing.
				w.replaced = k.replaced


## Everything Godot does not have yet.
func _response() -> PackedByteArray:
	var maps: Array[Dictionary] = []
	for w in _worlds:
		if w.unsent or w.settings != w.settings_in_godot:
			maps.append({ data = w.terrain.data, map = w.map, state = w.state, replaced = w.replaced, next_to = w.next_to, side = w.side, settings = w.settings if w.settings != w.settings_in_godot else {} })
	return Package.pack_response(maps, _objects.moved_items(), {} if _edits.is_empty() else _edits.pack(func(a: TerrainAppearance) -> String:
		var using := _worlds.filter(func(w: World) -> bool: return w.terrain.appearance == a)
		return using[0].map if using else ""))


## "response" gives the new state in Godot for each map that has arrived, and the keys that new types and maps have there.
func _is_sent(response: String) -> void:
	var r: Variant = JSON.parse_string(response)
	if not r is Dictionary or not r.get("states") is Dictionary or not r.get("renamed") is Dictionary:
		return
	for w in _worlds:
		if r.renamed.has(w.map):
			w.map = r.renamed[w.map]
			w.next_to = ""
		if r.states.has(w.map):
			w.state = r.states[w.map]
			w.replaced = false
			w.settings_in_godot = w.settings.duplicate()
			w.unsent = w.strokes != w.sent_at
	_edits.confirm(r.renamed)
	_objects.confirm(_sent_objects)
	_sent_objects = []
	_report_unsent()
	if _unsent:
		_back_up_in = 0.1


func _has_unsent() -> bool:
	return not _edits.is_empty() or _worlds.any(func(w: World) -> bool: return w.unsent or w.settings != w.settings_in_godot) or not _objects.moved_items().is_empty()


func _report_unsent() -> void:
	if _godot.is_empty():
		return
	var there := _has_unsent()
	if not there:
		_back_up_in = -1.0
		_write(UNSENT, PackedByteArray()) # The browser only remembers what was written, not deletions.
	_unsent = there
	if _web:
		_web.unsent(there)


## The browser would not store an empty file and keep the previous content instead. A single byte counts as nothing.
func _write(path: String, content: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_buffer(content if content else PackedByteArray([0]))

#endregion

#region Messages to the browser

func _hint(text: String) -> void:
	if _web:
		_web.hint(text)


## A short text that disappears again by itself.
func _notice(text: String) -> void:
	if _web:
		_web.notice(text)


func _report_status() -> void:
	if _web:
		_web.status(not _back.is_empty(), not _ahead.is_empty())
	_controls_old = true


## Brings the selected object into this transform all at once.
func _set_object(pose: Transform3D) -> void:
	var step_size := _objects.step_after(pose, _objects.list[_objects.index].pose)
	if step_size.is_empty():
		return
	_objects.spot(_objects.index, pose)
	_remember_move(step_size)
	_report_objects()


## The step for a moved object. Lines that dock to one of its connectors come along, as in Godot.
func _remember_move(item: Dictionary) -> void:
	var node_ref: Node3D = _objects.list[_objects.find(item.id)].node_ref
	var moved := {}
	for v: TerrainConnector in _objects.connectors.values():
		if v.get_parent() == node_ref:
			moved[v.get_instance_id()] = [global_transform * (item.previous as Transform3D) * v.transform]
	var parts: Array[Dictionary] = []
	for w in _visible_items() if moved else [] as Array[World]:
		var stuck := []
		for attempt in w.terrain.data.lines.size() * 2:
			var plan := _docking.next_slipped(w.terrain, moved, stuck, {})
			if plan.is_empty():
				break
			var e := Lines.change(w.terrain.data, plan.index, plan.create_new)
			if e.is_empty():
				stuck.append(w.terrain.data.lines[plan.index])
				continue
			w.terrain.refresh(e.region, e.layers_mask)
			parts.append({ world = w, previous = e.previous, following = e.following })
		if stuck:
			_notice("A connected line no longer fits on the map this way and stays where it was.")
	_remember(parts, item)


## Brings the ground to the height of the selected object, as in Godot.
func _fit_ground() -> void:
	var building: Array[Node3D] = [_objects.list[_objects.index].node_ref]
	var parts: Array[Dictionary] = []
	var hint := ""
	for w in _visible_items():
		var e := BuildingSite.fit_to_ground(w.terrain, building)
		hint = e.hint if e.hint else hint
		if e.amount:
			w.terrain.refresh(e.region, e.layers_mask)
			parts.append({ world = w, previous = e.previous, following = e.following })
	if hint:
		_notice(hint)
	elif parts.is_empty():
		_notice("It is not on any map or is hidden.")
	if parts:
		_remember(parts)


## How far the preparation has got. In the browser _web is a JavaScript object, its functions cannot be passed on.
func _report_progress(text: String, there: int, everything: int) -> void:
	_web.progress(text, there, everything)


## Number and selection of the objects from Godot for the controls.
func _report_objects() -> void:
	_options.objects = { names = _objects.list.map(func(o: Dictionary) -> String: return o.name), index = _objects.index, models = _objects.list.any(func(o: Dictionary) -> bool: return o.model),
			moved = _objects.index >= 0 and _objects.moved_items().any(func(o: Dictionary) -> bool: return o.id == _objects.list[_objects.index].id) }
	_controls_old = true


func _report_state() -> void:
	if _web == null:
		return
	var text := ""
	if _pos != Vector2.INF:
		var w := _world_at(_pos)
		w = w if w else _w
		var here := w.height_at(_pos)
		text = "Height %s m · Steepness %d°" % [("%.2f" % (here - w.pos.y)).replace(".", ","), roundi(w.terrain.data.steepness_at(w.local(_pos)))]
		if _painter >= 0 and _tut in [Tut.PAINTS, Tut.DRAGS_LINE]:
			text += " · since start %s m" % ("%+.2f" % (here - _start_height)).replace(".", ",")
	if _painter >= 0 and (_tut == Tut.DRAGS_PATCH or (_tut == Tut.DRAGS_LINE and _options.draws_outline())):
		var dist := (_pos - _starting).abs()
		text += (" · %s %.1f × %.1f m" % ["Area" if _tut == Tut.DRAGS_PATCH else "Size", dist.x, dist.y]).replace(".", ",")
	if _active_tool == W.SELECTION and _objects.index >= 0:
		text = _objects.description()
	_web.state(_frames_per_second, text)


## The selected line for the controls.
func _report_line() -> void:
	if not _lines.on:
		return
	_options.line = _lines.selected()
	_options.line_count = _visible_items().reduce(func(amount: int, w: World) -> int: return amount + w.lines.existing.size(), 0)
	_options.line_point = _lines.point
	_options.lines_at_point = _lines.lines_at_point()
	_options.connects = _lines.connects
	_controls_old = true


func _adjust_line(settings: Dictionary) -> void:
	if settings.has(&"type"):
		settings[&"spacing"] = _terrain.length_of(settings[&"type"])
	_lines.apply_settings(settings)

#endregion
