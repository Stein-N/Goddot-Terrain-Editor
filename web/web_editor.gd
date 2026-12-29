extends Node3D
## Terrain editor for the browser. Paints with the same brush as the add-on and hands out the map as a .res file.
##
## The toolbar is HTML and lives in huelle.html. Pointers and commands come from there, because only the browser knows
## whether a pen, a finger or a mouse touches the picture. The pen paints, fingers move the camera.
## Spawn zones, areas and building sites are missing here: they need scenes and files from the Godot project.
##
## Up to four connected maps come from Godot at once. A stroke across the border paints on all maps that it
## reaches and that are currently visible, each with its own brush.

const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const BrushShape := preload("res://addons/terrain_editor/terrain_brush_shape.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const Catalog := preload("web_catalog.gd")
const DecalImage := preload("web_decal.gd")
const WarmUp := preload("web_warm_up.gd")
const LineImage := preload("web_lines.gd")
const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const World := preload("web_world.gd")
const Borders := preload("res://addons/terrain_editor/terrain_borders.gd")
const Objects := preload("web_objects.gd")
const Slopes := preload("res://addons/terrain_editor/terrain_slopes.gd")
const W := Brush.Tool
const TOOLS := {
	higher = W.RAISE, lower = W.LOWER, smoothing = W.SMOOTH, flattening = W.FLATTEN, plateau = W.PLATEAU, ramp = W.RAMP, slope = W.SLOPE,
	ground = W.GROUND, road = W.ROAD, tint = W.TINT, decal = W.DECAL,
	river = W.RIVER, lake = W.LAKE, sea = W.SEA, shore = W.SHORE,
	slope_texture = W.SLOPE_TEXTURE, wall = W.WALL, jetty = W.JETTY, bridge = W.BRIDGE, tree = W.TREE, bush = W.BUSH, plant = W.PLANT, item = W.OBJECT,
	scattering = W.SCATTER, foliage = W.FOLIAGE, grass = W.GRASS,
	eraser = W.ERASER, line = W.LINE, connection = W.CONNECT, shifting = W.SELECTION,
}
const ROWS := [W.WALL, W.JETTY, W.BRIDGE, W.BUSH, W.PLANT, W.OBJECT] ## All of them place a row, just from different types.
enum Tut { PAINTS, DRAGS_LINE, STAMPS, STICKS_TO, DRAGS_POINT, DRAGS_PATCH, DRAGS_OBJECT, DRAGS_WATER } ## What the currently active pointer is doing.
const COLOR := Color(1.0, 0.95, 0.4)
const COLOR_REMOVE := Color(1.0, 0.4, 0.35)
const COLOR_SMOOTH := Color(0.45, 0.8, 1.0)
const SAFE_COPY := "user://safe_copy.res" ## Lives in the browser's storage and comes back after reloading.
const UNSENT := "user://unsent.bin" ## The same if the map comes from Godot: the state that is still missing there.
const IMAGES := 60 ## The editor draws no more frames per second than this, which saves battery and keeps the tablet cool.
const REST: Array[Vector2i] = [Vector2i(60, 10), Vector2i(15, 30)] ## After this many seconds without input, only this many. The longest first.
const BRUSH_PATH := 6.0 ## Pen points closer together than this are dropped while painting, in points on the screen.
const STEPS := 60 ## This many strokes can be undone.
const EDGE_RANGE := 12.0 ## How far a stroke reaches beyond the brush at most, for example with shores and embankments.
const NO_SLIDER := 0.5 ## Radius for tools without a size, as in the add-on.

@onready var _camera: Camera3D = $Camera

var _web: Object ## The interface: "terrainWeb" from huelle.html in the browser, app/app_web.gd in the app, otherwise null.
var _parts := Callable() ## Only in the app: returns custom models and images for their checksum.
var _catalog: Catalog
var _worlds: Array[World] = []
var _w: World ## The selected map. The last stroke began on it, and the menu applies to it.
var _below: World ## The map under the pointer.
var _terrain: TerrainWorld:
	get: return _w.terrain
var _lines: LineImage:
	get: return _w.lines
var _brush: Brush:
	get: return _w.brush
var _plane: CanvasLayer
var _scaling := 1.0
var _arrival: Array[Dictionary] = [] ## Maps from Godot that still have to be set up.
var _borders: Borders ## Between all visible maps, null: search again first.
var _border_worlds: Array[World] = []
var _active_tool: int = W.RAISE

## Settings from the toolbar, see E in huelle.html. The type of the initial value determines how it is read.
var _e := {
	size = 8.0, strength = 40.0, smoothing_strength = 50.0, angular = false, reverse = false, smoothing = false, straight = false, angle = false,
	ground = 1, step_height = 2.0, limited = false, shape = "", stamps = true, stamp_height = 6.0, shape_rotation = 0.0, shape_randomize = false,
	steepness = false, steepness_from = 0.0, steepness_to = 30.0, use_fixed_height = false, fixed_height = 0.0, picks_height = false,
	slope = 0, unrest = 40.0, slope_transition = 2.0, road_flatten = true, road_irregular = 0.0, road_hard = false, also_ground = false,
	depth_mode = 0, depth = 1.5, depth_from = 1.0, depth_to = 3.0, variation_amount = 25.0, walkable = true, current = 1.0, sandy_shore = true,
	pond = false, pond_clear = true, pond_edge = 0.6, pond_bed = 1,
	foliage = "0", scattering = "", only_suitable = true, type = 0, spacing = 3.0, rows = 1, decal = 0, dispersion = 0.0,
	color = "#b89e4d", side = 0, transition = 10.0, borders = false,
	finger = false, pressure = true, objects = true, names = true, object_rotates = false, lines = 0.0, snaps = false,
	grass_model = -1, model_density = 5.0, model_height = 0.5, model_width = 100.0,
	grass_blades = TerrainData.GRASS_BLADES, grass_tuft = TerrainData.GRASS_TUFT, grass_height = TerrainData.GRASS_HEIGHT, grass_width = TerrainData.GRASS_WIDTH,
	tree_size = 100.0, tree_rotation = 0.0, tree_randomize = true,
	patch_area = false, outline = false, equal_sided = false, patch_height = 2.0, patch_edge = 3.0,
}
var _slopes: Slopes ## The slopes of the selected map, only with the tool for them.
var _slope_state := []
var _slope_index := -1
var _tree_model := 0 ## Model and size of the next tree, see _randomize_tree().
var _tree_factor := 1.0
var _tint_shape: Image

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
var _shape_texture: ImageTexture
var _shape_for := []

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
	_catalog = Catalog.new()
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
	t.appearance = _catalog.appearance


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
		await WarmUp.prepare_models(_terrain, _catalog, _report_progress)
	_set_on_ground(_arrival)
	_arrival = []
	if _worlds.size() > 1:
		_show_everything()
	else:
		_place_camera()
	if _web:
		await WarmUp.run(_camera, _catalog, _terrain, _report_progress, _objects.meshes())
		_is_loading = false
		_web.ready(_catalog.as_json(), _w.name)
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
		"e": # Setting
			_apply_settings(t[1], t[2])
		"b": # Command
			_command(t[1], text_row.split("|", true, 2)[2])


func _apply_settings(what: String, value: String) -> void:
	if what == "active_tool":
		_finish_everything()
		_active_tool = TOOLS.get(value, W.RAISE)
		for w in _worlds:
			w.lines.on = _active_tool == W.LINE
			w.lines.connects = false
			w.image.show_preview(null, {}, {})
		_choose_slope(-1)
		_objects.on = _active_tool == W.SELECTION
		_report_objects()
		if _active_tool == W.SLOPE_TEXTURE:
			_read_slopes()
	elif _e.has(what):
		if what == "borders" and value == "1" and not _e.borders:
			_match_borders()
		match typeof(_e[what]):
			TYPE_BOOL: _e[what] = value == "1"
			TYPE_INT: _e[what] = value.to_int()
			TYPE_FLOAT: _e[what] = value.to_float()
			_: _e[what] = value
	match what:
		"objects":
			_objects.visible = _e.objects
			_objects.grips.queue_redraw()
		"names":
			_objects.names = _e.names
		"object_rotates":
			_objects.rotates = _e.object_rotates
		"lines":
			for w in _worlds:
				w.terrain.show_contour_lines(_e.lines)
		"snaps":
			for w in _worlds:
				w.lines.snaps = _e.snaps
			_objects.snaps = _e.snaps
		"finished": _report_depth() # The toolbar has sent everything that belongs together.
	_show_brush()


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
			var map := _read_content(String(_web.opened()))
			if map and _worlds.size() > 1 and map.size != _terrain.data.size:
				_hint("Only a map of %d × %d m fits here next to the others. This one is %d × %d m." % [_terrain.data.size, _terrain.data.size, map.size, map.size])
			elif map:
				_swap_map(map)
		"export":
			_export()
		"sending":
			for w in _worlds:
				w.sent_at = w.strokes
			_sent_objects = _objects.moved_items()
			_web.at_godot(Marshalls.raw_to_base64(_response()))
		"sent":
			_is_sent(value)
		"fetched_data":
			var maps := _take_package(Marshalls.base64_to_raw(String(_web.package())), false)
			if maps:
				_take_fetched(maps)
		"item": # Selected from the list: look at it right away.
			_objects.choose(clampi(value.to_int(), -1, _objects.list.size() - 1))
			if _objects.index >= 0:
				_target = _objects.list[_objects.index].pose * (_objects.list[_objects.index].box as AABB).get_center()
				_spacing = clampf((_objects.list[_objects.index].box as AABB).size.length() * 6.0, 8.0, 80.0)
				_place_camera()
			_report_objects()
		"object_undo": # To where it is in Godot.
			if _objects.index >= 0:
				_set_object(_objects.list[_objects.index].previous)
		"object_ground":
			if _objects.index >= 0:
				_set_object(_objects.on_ground())
		"old_revision":
			_take_old_revision()
		"camera":
			_show_everything()
		"map":
			_choose_world(_worlds[clampi(value.to_int(), 0, _worlds.size() - 1)])
			_show_field(_w.patch_area())
		"map_visible":
			_toggle_map(_worlds[clampi(value.get_slice("|", 0).to_int(), 0, _worlds.size() - 1)], value.ends_with("|1"))
		"matching":
			_web.matched(_match_borders())
		"attach_map":
			var neighbor := _read_content(String(_web.opened()))
			if neighbor:
				_connect_side(neighbor)
		"neighbor":
			_begin_neighbors()
		"shape_image":
			_take_shape_image(String(_web.opened()))
		"tint_shape":
			_tint_shape = _read_image(String(_web.opened()))
			if _tint_shape:
				_tint_shape.convert(Image.FORMAT_RGBA8)
				_tint_shape.resize(128, 128, Image.INTERPOLATE_LANCZOS)
			_web.tint_shape(_tint_shape != null)
		"remove_tint_shape":
			_tint_shape = null
			_web.tint_shape(false)
		"line":
			_adjust_line(value)
		"line_new":
			_lines.apply_settings({})
		"slope":
			_choose_slope(value.to_int())
		"slope_texture":
			_set_slope_texture(value.to_int())
		"connecting":
			_lines.connects = value == "1" and _lines.index >= 0
			_report_line()
		"remove_line":
			_lines.assign(null)
		"detaching":
			_lines.detach()
		"remove_point":
			_lines.delete_point()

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
		"up", "way":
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
	var paints: bool = (kind == "pen" or (kind == "mouse" and key_event == 0) or (kind == "touch" and _e.finger)) and _active_tool != W.CONNECT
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
	if not _begin(index, pos, pressure, shift != _e.reverse, shift, strg):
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
		if _hit.is_empty() or _catalog.decal.is_empty():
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
	if _e.picks_height:
		_e.picks_height = false
		_e.use_fixed_height = true
		_e.fixed_height = snappedf(_below.terrain.data.height_at(_below.local(_pos)), 0.05)
		_web.height_picked(_e.fixed_height)
		_pointer[index].rests = true
		return true
	_choose_world(_below)
	if _active_tool == W.SLOPE_TEXTURE:
		_read_slopes()
		_choose_slope(_slopes.at(_w.local(_pos)))
		_pointer[index].rests = true
		return true
	if _color_remains:
		_remove_band()
	_painter = index
	_pressure = pressure
	_reversed = reverse
	_smooth_surface = _can_smooth() and (strg or _e.smoothing)
	_start_height = _height_at(_pos)
	_starting = _pos
	if (_stamps() and not _smooth_surface) or _active_tool == W.TREE:
		_tut = Tut.STAMPS # Placing happens on release. That way you can see beforehand what will be created even without a mouse.
		_show_brush()
		return true
	if _drags_patch():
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
		_straight = strg or _e.straight or _e.angle or _active_tool == W.RAMP
		_angle = _e.angle or (strg and shift)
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
		Tut.DRAGS_LINE when _draws_outline():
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
	if _e.equal_sided:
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
	var drags_open := _painter >= 0 and _tut == Tut.DRAGS_PATCH
	var half := ((_pos - _starting) * 0.5).abs().max(Vector2.ONE * 0.1) if drags_open else Vector2.ZERO
	var paints := _painter >= 0
	var way: bool = _reversed if paints else shift != _e.reverse
	var smooth_surface: bool = _smooth_surface if paints else _can_smooth() and (strg or _e.smoothing)
	var free_slot := _pos != Vector2.INF
	_show_shape(free_slot and _stamp_shape() != null and not smooth_surface and (not paints or _tut == Tut.STAMPS), way)
	if _active_tool == W.DECAL:
		_show_nearest_decal(way)
	if _show_tree(way):
		return
	var color := COLOR_SMOOTH if smooth_surface else (COLOR_REMOVE if way or _active_tool == W.ERASER else COLOR)
	for w in _visible_items(): # The circle continues across the border.
		if not free_slot or _active_tool in [W.LINE, W.CONNECT, W.DECAL, W.SELECTION]:
			w.terrain.show_brush(Vector2.ZERO, 0.0, false, COLOR)
		elif _e.picks_height or _active_tool == W.SLOPE_TEXTURE:
			w.terrain.show_brush(w.local(_pos), 0.25, false, COLOR)
		elif drags_open:
			w.terrain.show_brush(w.local((_pos + _starting) * 0.5), minf(half.x, half.y), _e.angular, color, _steepness_range(), half)
		elif _drags_patch():
			w.terrain.show_brush(w.local(_pos), 0.25, _e.angular, color)
		else:
			w.terrain.show_brush(w.local(_pos), _radius(), _e.angular and _has_corners(), color, _steepness_range() if not smooth_surface else Vector2(0.0, 90.0))


## Shows the tree that will be placed next, or the one that disappears. Returns false for other tools.
func _show_tree(way: bool) -> bool:
	var here := _world_at(_pos) if _active_tool == W.TREE and _pos != Vector2.INF else null
	for w in _worlds:
		if w != here or way:
			w.terrain.show_object(null)
		if here and w != here:
			w.terrain.show_brush(Vector2.ZERO, 0.0, false, COLOR)
	if here == null:
		return false
	var pos := here.local(_pos)
	if not way:
		_apply_to_brush(false, here.brush)
		here.terrain.show_object(here.brush.type, pos, here.brush.placed_rotation, here.brush.placed_scale, _tree_model)
		here.terrain.show_brush(pos, 0.25, false, COLOR)
		return true
	var d := here.terrain.data
	var spot := Brush.nearest_tree(d, pos)
	if spot.x >= 0:
		pos = Vector2(d.objects[spot.x][spot.y], d.objects[spot.x][spot.y + 1])
	here.terrain.show_brush(pos, 1.0 if spot.x >= 0 else 0.25, false, COLOR_REMOVE)
	return true


func _tree_scale() -> float:
	return _e.tree_size / 100.0 * (_tree_factor if _e.tree_randomize else 1.0)


func _randomize_tree(type: TerrainObjectType) -> void:
	if not _e.tree_randomize or type == null:
		return
	_tree_model = randi() % 10000
	_tree_factor = randf_range(type.scale_min, type.scale_max)
	_e.tree_rotation = float(randi_range(0, 359))
	if _web:
		_web.value("tree_rotation", _e.tree_rotation)


func _show_shape(on: bool, reverse: bool) -> void:
	if on:
		var for_whom := [_stamp_shape(), _radius()]
		if _shape_for != for_whom:
			_shape_for = for_whom
			_shape_texture = ImageTexture.create_from_image(BrushShape.for_radius(for_whom[0], for_whom[1]))
	var high := (_active_tool == W.RAISE) != reverse
	for w in _visible_items():
		if on and w.patch_area().grow(_radius()).has_point(_pos):
			w.terrain.show_shape(w.local(_pos), _radius(), _shape_texture, deg_to_rad(_e.shape_rotation), _e.stamp_height if high and _e.stamps else 0.0,
					_height_at(_pos) - w.pos.y if _e.limited else INF, COLOR if high else COLOR_REMOVE)
		else:
			w.terrain.show_shape(Vector2.ZERO, 0.0, null)


func _show_nearest_decal(way: bool) -> void:
	var world: World = _hit.get("world")
	for w in _worlds:
		if w != world or _catalog.decal.is_empty() or _painter >= 0:
			w.image.show_preview(null, {}, {})
	if world == null or _catalog.decal.is_empty() or _painter >= 0:
		return
	var p := world.brush
	_apply_to_brush(false, p)
	var a := p.nearest_decal
	if a.is_empty() or a.get("type") != p.decal_type or a.get("basis") != p.radius:
		p.randomize_decal()
		a = p.nearest_decal
		a.type = p.decal_type
		a.basis = p.radius
	world.image.show_preview(p.decal_type, a, _hit, way)

#endregion

#region Settings

func _radius() -> float:
	return clampf(_e.size, 0.1, 100.0) * 0.5 if _e.size > 0.0 else NO_SLIDER


func _stamp_shape() -> Image:
	return _catalog.shapes.get(_e.shape) if _active_tool in [W.RAISE, W.LOWER] else null


func _stamps() -> bool:
	return _stamp_shape() != null and _e.stamps


func _can_smooth() -> bool:
	return not _drags_patch() and _active_tool in [W.RAISE, W.LOWER, W.SMOOTH, W.FLATTEN, W.PLATEAU, W.LAKE, W.SEA, W.SLOPE]


## Does the tool drag out an area instead of painting?
func _drags_patch() -> bool:
	return _e.patch_area and _active_tool in Brush.PATCHES and _stamp_shape() == null


## Does the line tool drag out a ring or rectangle that stays empty inside?
func _draws_outline() -> bool:
	return _e.outline and _active_tool in Brush.OUTLINES


func _has_corners() -> bool:
	return _stamp_shape() == null and _active_tool in [W.RAISE, W.LOWER, W.FLATTEN, W.PLATEAU, W.GROUND, W.GRASS, W.ERASER, W.LAKE, W.SEA, W.FOLIAGE, W.TINT]


func _steepness_range() -> Vector2:
	return Vector2(_e.steepness_from, _e.steepness_to) if _e.steepness and _active_tool in [W.GROUND, W.TINT] else Vector2(0.0, 90.0)


## Transfers all settings to the brush, like apply_settings() in leiste.gd.
func _apply_to_brush(smoothing: bool, p := _brush) -> void:
	p.active_tool = ((W.SHORE if _active_tool in [W.LAKE, W.SEA] else W.SMOOTH) if smoothing else (W.ROW if _active_tool in ROWS else _active_tool)) as Brush.Tool
	p.radius = _radius()
	p.strength = clampf((1.0 if p.active_tool == W.SHORE and smoothing else (_e.smoothing_strength if smoothing else _e.strength) / 100.0), 0.01, 1.0)
	p.angular = _e.angular and (_has_corners() or _drags_patch())
	p.ground = _e.ground
	p.step_height = _e.step_height
	p.limited = _e.limited
	p.shape = _stamp_shape()
	p.shape_rotation = deg_to_rad(_e.shape_rotation)
	p.stamp_height = _e.patch_height if _drags_patch() else (_e.stamp_height if _e.stamps else 0.0)
	p.patch_edge = _e.patch_edge
	var region := _steepness_range()
	p.steepness_from = region.x
	p.steepness_to = region.y
	p.fixed_height = _e.fixed_height if _e.use_fixed_height else NAN
	p.slope = _e.slope
	p.rock_from = _rock_from()
	p.unrest = _e.unrest / 100.0
	p.slope_transition = _e.slope_transition
	p.road_flatten = _e.road_flatten
	p.irregular = _e.road_irregular / 100.0
	p.hard_edge = _e.road_hard
	p.grass_blades = _e.grass_blades
	p.grass_tuft = _e.grass_tuft
	p.grass_height = _e.grass_height
	p.grass_width = _e.grass_width
	p.grass_type = _catalog.grass[_e.grass_model] if _e.grass_model >= 0 and _e.grass_model < _catalog.grass.size() else null
	if p.grass_type:
		p.grass_blades = 1.0
		p.grass_tuft = _e.model_density
		p.grass_height = _e.model_height
		p.grass_width = _e.model_width / 10.0
	p.placed_rotation = deg_to_rad(_e.tree_rotation)
	p.placed_scale = _tree_scale()
	p.placed_model = _tree_model
	p.also_ground = _e.also_ground
	p.depth_mode = _e.depth_mode
	p.depth = _e.depth
	p.depth_from = _e.depth_from
	p.depth_to = _e.depth_to
	p.variation_amount = _e.variation_amount / 100.0
	p.shore_walkable = _e.walkable
	p.current = _e.current
	p.sandy_shore = _e.sandy_shore
	p.pond = _e.pond and _active_tool == W.LAKE
	p.pond_clear = _e.pond_clear
	p.pond_edge = _e.pond_edge
	p.pond_bed = _e.pond_bed
	p.foliage_types.assign(_chosen_items(_catalog.foliage, _e.foliage))
	p.scatter_types.assign(_chosen_items(_catalog.objects, _e.scattering))
	p.only_suitable = _e.only_suitable
	p.tint_color = Color(_e.color)
	p.shape_image = _tint_shape
	p.decal_type = _catalog.decal[clampi(_e.decal, 0, _catalog.decal.size() - 1)] if _catalog.decal else null
	p.dispersion = _e.dispersion
	p.type = _catalog.objects[_e.type] if _e.type >= 0 and _e.type < _catalog.objects.size() else null # -1: there is none for this tool.
	p.rows = _e.rows
	if p.type:
		p.spacing = _terrain.length_of(p.type) if p.type.kind == TerrainObjectType.Kind.CHAIN else _e.spacing


func _chosen_items(all: Array, number_ids: String) -> Array:
	var out := []
	for index in number_ids.split(",", false):
		if index.to_int() < all.size():
			out.append(all[index.to_int()])
	return out


## Says how wide the water must be for the desired depth.
func _report_depth() -> void:
	if _web == null or not _active_tool in [W.RIVER, W.LAKE, W.SEA]:
		return
	var kind: int = { W.RIVER: TerrainData.WaterKind.RIVER, W.LAKE: TerrainData.WaterKind.LAKE, W.SEA: TerrainData.WaterKind.SEA }[_active_tool]
	var deep: float = maxf(_e.depth_from, _e.depth_to) if _e.depth_mode == Brush.Depth.FROM_TO else _e.depth
	if _e.depth_mode == Brush.Depth.NATURAL:
		deep *= 1.0 + _e.variation_amount / 100.0
	deep = minf(deep, Brush.MAX_DEPTH[kind])
	var is_pond: bool = _e.pond and _active_tool == W.LAKE
	var width := Brush.required_width(deep, kind, _e.walkable and not is_pond, _e.pond_edge if is_pond else Brush.SHORE)
	var slim: bool = _active_tool == W.RIVER and _e.size < width
	_web.depth("For a depth of %s m, paint at least %d m wide.%s" % [String.num(deep, 1).trim_suffix(".0").replace(".", ","), ceili(width), " The river is narrower right now and becomes shallower." if slim else ""], slim)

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
	_apply_to_brush(_smooth_surface, w.brush)
	w.brush.reverse = _reversed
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
	if Brush.acts_continuously(_brush.active_tool, _brush.slope) and _e.pressure and _pointer[_painter].kind == "pen":
		_brush.strength = (_e.smoothing_strength if _smooth_surface else _e.strength) / 100.0 * lerpf(0.15, 1.6, _pressure)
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
	var type := p.decal_type
	var here := { pos = _hit.pos + w.pos }
	var previous := p.layers_mask
	p.layers_mask = 0
	if _reversed:
		p.tear_off(_hit.pos, p.radius + 0.2, type)
	else:
		var way: Vector3 = here.pos - _last_hit.pos if _last_hit else Vector3.ZERO
		var range_m := p.radius * 2.0 * type.spacing
		if p.dispersion > 0.0:
			range_m = minf(range_m, maxf(p.dispersion * 0.3, 0.1)) # Apply more densely so that the area fills up.
		elif _last_hit.is_empty() and type.follows_stroke:
			_last_hit = here # The direction is only known once it moves.
			p.layers_mask = previous
			return
		if _last_hit.is_empty() or way.length() >= range_m:
			if p.stick(_hit, way) or p.dispersion > 0.0:
				_last_hit = here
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
	if _draws_outline() and not TerrainLine.outline_fits(_starting, _pos):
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
	_anchor(path, included)
	for w in included:
		w.brush.net_later = net_later
		w.brush.outline = TerrainLine.outline(w.local(_starting), w.local(_pos), _e.angular) if _draws_outline() else {}
		w.brush.line(w.path_local(path))
		w.brush.net_later = false


## Snaps start and end to an existing line of the same kind.
func _anchor(path: PackedVector2Array, included: Array[World]) -> void:
	var kind: int = { W.RIVER: TerrainLine.Kind.RIVER, W.ROAD: TerrainLine.Kind.ROAD, W.ROW: TerrainLine.Kind.ROW }.get(_brush.active_tool, -1)
	for w in included:
		w.brush.partner.clear()
		w.brush.fixed_ends = Vector2i.ZERO
		w.brush.connections = [{}, {}]
	if _draws_outline() or kind < 0 or path.size() < 2 or (kind == TerrainLine.Kind.ROW and (_brush.type == null or _brush.type.kind != TerrainObjectType.Kind.CHAIN)):
		return
	var before := Vector2.INF
	for end_point in 2:
		for w in included:
			if not w.contains(path[-end_point]):
				continue
			var a := Lines.connection_at(w.terrain.data, w.local(path[-end_point]), kind, _brush.type)
			if a and w.shared(a.pos).distance_to(before) > 1.0:
				before = w.shared(a.pos)
				path[-end_point] = before
				w.brush.connections[end_point] = a
				break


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
	var shown := _line_shown
	_line_shown = false
	match _tut:
		Tut.DRAGS_POINT:
			_painter = -1
			_lines.store_bytes()
			return
		Tut.DRAGS_OBJECT:
			_painter = -1
			var step_size := _objects.store_bytes()
			if step_size:
				_remember_step({ parts = [], item = step_size })
				_modified([])
			_report_objects()
			return
		Tut.STAMPS:
			_painter = -1
			_starting = _pos
			if _active_tool == W.TREE: # Only on the map it is on.
				_choose_world(_world_at(_pos))
				_begin_on(_w)
				_w.brush.dab(_w.local(_pos))
				if not _reversed:
					_randomize_tree(_w.brush.type)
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
	if _tut == Tut.STAMPS and _active_tool != W.TREE and _e.shape_randomize:
		_e.shape_rotation = float(randi_range(0, 359))
		_web.value("shape_rotation", _e.shape_rotation)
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
func _remember(parts: Array[Dictionary]) -> void:
	_remember_step({ parts = parts })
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


func _remember_line_step(e: Dictionary, previous_index: int, w: World) -> void:
	w.terrain.refresh(e.region, e.layers_mask)
	var parts: Array[Dictionary] = [{ world = w, previous = e.previous, following = e.following, line_previous = previous_index, line_following = e.spot }]
	if _e.borders and _get_borders().at_edge(_border_worlds.find(w), e.region):
		parts.append_array(_match_all_borders([w]))
	_remember(parts)


## Goes back one step ("previous") or forward again ("following").
func _apply_state(step_size: Dictionary, destination: String) -> void:
	if step_size.has("item"):
		var i := _objects.find(step_size.item.id)
		if i >= 0:
			_objects.spot(i, step_size.item[destination])
			_report_objects()
	var parts: Array = step_size.parts.duplicate()
	if destination == "previous": # Matching happened last, so it is removed first.
		parts.reverse()
	for t: Dictionary in parts:
		_restore_all(t.world, t[destination])
		if t[destination].has("size"):
			t.world.terrain.show_contour_lines(_e.lines)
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
	if _draws_outline():
		var shape := TerrainLine.outline(_starting, _pos, _e.angular)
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
			for what: StringName in [&"remember_hittable", &"only_draw", &"sea_later", &"everything_ready", &"supply", &"ground_shader", &"spawn_monsters", &"area_music", &"parallax", &"water_blocks"]:
				create_new.terrain.set(what, _worlds[0].terrain.get(what))
			_worlds.append(create_new)
		var w := _worlds[i]
		w.name = k.name
		w.map = k.map
		w.state = k.state
		w.pos = k.pos
		w.replaced = false
		w.unsent = k.get("unsent", false)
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


## Gives a map its decals and lines.
func _equip(w: World) -> void:
	if w.image == null:
		w.image = DecalImage.new()
		w.image.terrain = w.terrain
		w.terrain.add_child(w.image)
		w.lines = LineImage.new()
		w.lines.terrain = w.terrain
		w.lines.camera = _camera
		w.lines.scaling = _scaling
		w.lines.set_anchors_preset(Control.PRESET_FULL_RECT)
		w.lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plane.add_child(w.lines)
		w.lines.modified.connect(_remember_line_step.bind(w))
		w.lines.chosen.connect(_report_line)
		w.lines.reported.connect(_hint)
	w.image.rebuild()
	w.lines.snaps = _e.snaps
	w.lines.index = -1
	w.lines.on = _active_tool == W.LINE
	w.terrain.show_contour_lines(_e.lines)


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
	if on and _e.borders: # It adapts to those that have been painted on in the meantime.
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
	for s in g.match_borders(_e.transition, number_ids, before):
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
	if _visible_items().size() < 2 or (painted.size() < 2 and not _e.borders):
		return []
	var g := _get_borders()
	if not painted.any(func(w: World) -> bool: return g.at_edge(_border_worlds.find(w), w.brush.region)):
		return []
	var before: Array[TerrainData] = []
	if not _e.borders:
		for w in _border_worlds:
			before.append(w.brush._previous() if w in painted else w.terrain.data)
	return _match_all_borders(painted, before)


func _report_maps() -> void:
	if _web:
		var list := []
		for w in _worlds:
			# All are in the same scene, so the name of the node is enough here.
			list.append({ name = w.name.get_slice(" – ", 1) if w.name.contains(" – ") else w.name, size = w.terrain.data.size, in_view = w.in_view, chosen = w == _w })
		_web.maps(JSON.stringify(list))

#endregion

#region Slopes

func _rock_from() -> float:
	return _terrain.appearance.rock_from_angle if _terrain.appearance else 45.0


## Finds the slopes of the selected map as soon as its ground has changed.
func _read_slopes() -> void:
	var d := _terrain.data
	var state := [d.get_instance_id(), _rock_from(), hash(d.heights), hash(d.ground_a), hash(d.slope_kind)]
	if _slopes == null or state != _slope_state:
		var same: bool = _slopes != null and _slope_state[0] == state[0]
		var was_before := _slopes.list[_slope_index].spot as Vector2 if same and _slope_index >= 0 else Vector2.INF
		_slopes = Slopes.new(d, _rock_from())
		_slope_state = state
		_slope_index = _slopes.at(was_before) if was_before != Vector2.INF else -1
	_choose_slope(_slope_index)


func _choose_slope(index: int) -> void:
	_slope_index = index if _active_tool == W.SLOPE_TEXTURE and _slopes and index < _slopes.list.size() else -1
	for w in _worlds:
		w.terrain.show_outline(_slopes.outline(_slope_index) if w == _w and _slope_index >= 0 else PackedByteArray(), COLOR)
	if _web and _active_tool == W.SLOPE_TEXTURE and _slopes:
		_web.slopes(JSON.stringify({ index = _slope_index, list = range(_slopes.list.size()).map(func(i: int) -> Dictionary:
			var h := _slopes.list[i]
			return { index = i, kind = h.kind, name = "%d · %s · %d m high" % [i + 1, _slopes.vicinity(i), maxi(roundi(h.high - h.deep), 1)] }) }))


func _set_slope_texture(kind: int) -> void:
	if _slopes == null or _active_tool != W.SLOPE_TEXTURE:
		return
	var e := _slopes.assign(_terrain.data, _slope_index, kind)
	if e.is_empty():
		return
	_slope_state[-1] = hash(_terrain.data.slope_kind)
	_terrain.refresh(e.region, e.layers_mask)
	var parts: Array[Dictionary] = [{ world = _w, previous = e.previous, following = e.following }]
	if _e.borders and _get_borders().at_edge(_border_worlds.find(_w), e.region):
		parts.append_array(_match_all_borders([_w]))
	_remember(parts)

#endregion

#region Map

func _read_map(path: String) -> TerrainData:
	var map := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainData
	return map if map and map.is_valid() else null


## Reads a map file that the browser has sent as Base64.
func _read_content(content: String) -> TerrainData:
	const PATH := "user://opened.res"
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_buffer(Marshalls.base64_to_raw(content))
	file.close()
	var map := _read_map(PATH)
	DirAccess.remove_absolute(PATH)
	if map == null:
		_hint("This file is not a readable map. If it contains your own models or textures from your project, the website does not know them.")
	return map


func _read_image(content: String) -> Image:
	var image := Image.new()
	if image.load_png_from_buffer(Marshalls.base64_to_raw(content)) != OK:
		_hint("This image cannot be read.")
		return null
	return image


func _take_shape_image(content: String) -> void:
	var image := _read_image(content)
	if image == null:
		return
	var shape := BrushShape.from_image(image)
	if shape == null:
		_hint("This image does not work as a brush shape. It needs bright and dark areas.")
		return
	var key := "own_%d" % (_catalog.shapes.size() + 1)
	_catalog.shapes[key] = shape
	_web.shape(JSON.stringify(_catalog.shape_as_entry(key)))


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
	const LAYERS_MASK := TerrainData.Layer.HEIGHT | TerrainData.Layer.GROUND | TerrainData.Layer.GRASS | TerrainData.Layer.WATER | TerrainData.Layer.COLOR
	var d := _terrain.data
	var side := _e.side as TerrainData.MapSide
	if neighbor.water:
		d.ensure_water()
	if neighbor.ground_c:
		d.ensure_custom_grounds()
	if neighbor.ground_e:
		d.ensure_more_grounds()
	var stripe := d.edge_strip(side, _e.transition)
	var previous := d.read(stripe, LAYERS_MASK)
	previous.connected = d.connected
	d.connect_side(side, neighbor, _e.transition)
	var following := d.read(stripe, LAYERS_MASK)
	following.connected = d.connected
	_terrain.refresh(stripe, LAYERS_MASK)
	_remember([{ world = _w, previous = previous, following = following }] as Array[Dictionary])


## Starts the map next to it. Its edge already matches this one.
func _begin_neighbors() -> void:
	var old := _terrain.data
	var side := _e.side as TerrainData.MapSide
	var d := TerrainData.create_new(old.size)
	var sum_total := 0.0
	for i in old.points():
		sum_total += old.heights[old._edge_point(side, i, 0)]
	d.heights.fill(sum_total / old.points())
	d.connect_side(TerrainData.opposite(side), old, _e.transition)
	_swap_map(d)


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
	_catalog.take(package)
	_godot = { directory = package.directory }
	_objects.assign(package.objects)
	_old_revision.clear()
	var maps: Array[Dictionary] = package.maps
	if not with_old:
		_write(UNSENT, PackedByteArray())
		return maps
	var old := FileAccess.get_file_as_bytes(UNSENT) if FileAccess.file_exists(UNSENT) else PackedByteArray()
	var a := Package.read_response(old, _godot.directory) if old else { error = "empty" }
	if a.error:
		return maps
	for o: Dictionary in a.objects: # If nobody has moved it in Godot, it also stays where it was here.
		var i := _objects.find(o.id)
		if i >= 0 and Objects.Scene.equal(_objects.list[i].previous, o.previous):
			_objects.spot(i, o.pose)
	for k: Dictionary in a.maps:
		for create_new in maps:
			if create_new.map != k.map:
				continue
			if k.state == create_new.state and not k.replaced: # Nothing has happened in Godot, so things simply continue here.
				create_new.data = k.data
				create_new.unsent = true
			else:
				_old_revision.append(k)
	return maps


## Swaps everything for the freshly fetched maps. The app prepares new models and textures beforehand.
func _take_fetched(maps: Array[Dictionary]) -> void:
	if _terrain.everything_ready:
		_is_loading = true
		var list: Array[TerrainAppearance] = []
		list.assign(maps.map(func(k: Dictionary) -> TerrainAppearance: return k.appearance))
		await WarmUp.prepare_textures(get_tree(), list, _report_progress)
		await WarmUp.prepare_models(_terrain, _catalog, _report_progress)
	_set_on_ground(maps)
	_show_everything()
	if _terrain.everything_ready or _objects.meshes():
		_is_loading = true
		await WarmUp.run(_camera, _catalog, _terrain, _report_progress, _objects.meshes())
		_is_loading = false
	_web.ready(_catalog.as_json(), _w.name)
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
		if w.unsent:
			maps.append({ data = w.terrain.data, map = w.map, state = w.state, replaced = w.replaced })
	return Package.pack_response(maps, _objects.moved_items())


## "response" gives the new state in Godot for each map that has arrived.
func _is_sent(response: String) -> void:
	var states: Variant = JSON.parse_string(response)
	if not states is Dictionary:
		return
	for w in _worlds:
		if states.has(w.map):
			w.state = states[w.map]
			w.replaced = false
			w.unsent = w.strokes != w.sent_at
	_objects.confirm(_sent_objects)
	_sent_objects = []
	_report_unsent()
	if _unsent:
		_back_up_in = 0.1


func _has_unsent() -> bool:
	return _worlds.any(func(w: World) -> bool: return w.unsent) or not _objects.moved_items().is_empty()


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


func _write(path: String, content: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_buffer(content)

#endregion

#region Messages to the browser

func _hint(text: String) -> void:
	if _web:
		_web.hint(text)


func _report_status() -> void:
	if _web:
		_web.status(not _back.is_empty(), not _ahead.is_empty(), _terrain.data.size)


## Brings the selected object into this transform all at once.
func _set_object(pose: Transform3D) -> void:
	var step_size := _objects.step_after(pose, _objects.list[_objects.index].pose)
	if step_size.is_empty():
		return
	_objects.spot(_objects.index, pose)
	_remember_step({ parts = [], item = step_size })
	_modified([])
	_report_objects()


## How far the preparation has got. In the browser _web is a JavaScript object, its functions cannot be passed on.
func _report_progress(text: String, there: int, everything: int) -> void:
	_web.progress(text, there, everything)


## Number and selection of the objects from Godot for the toolbar.
func _report_objects() -> void:
	if _web and _active_tool == W.SELECTION:
		_web.objects(JSON.stringify({ names = _objects.list.map(func(o: Dictionary) -> String: return o.name), index = _objects.index, models = _objects.list.any(func(o: Dictionary) -> bool: return o.model), name = _objects.list[_objects.index].name if _objects.index >= 0 else "",
				moved = _objects.index >= 0 and _objects.moved_items().any(func(o: Dictionary) -> bool: return o.id == _objects.list[_objects.index].id) }))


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
	if _painter >= 0 and (_tut == Tut.DRAGS_PATCH or (_tut == Tut.DRAGS_LINE and _draws_outline())):
		var dist := (_pos - _starting).abs()
		text += (" · %s %.1f × %.1f m" % ["Area" if _tut == Tut.DRAGS_PATCH else "Size", dist.x, dist.y]).replace(".", ",")
	if _active_tool == W.SELECTION and _objects.index >= 0:
		text = _objects.description()
	_web.state(_frames_per_second, text)


## The selected line for the toolbar.
func _report_line() -> void:
	if _web == null or not _lines.on:
		return
	var l := _lines.selected()
	var out := { amount = _visible_items().reduce(func(amount: int, w: World) -> int: return amount + w.lines.number_ids.size(), 0), point = _lines.point, kind = -1, connects = _lines.connects }
	if l:
		out.kind = l.kind
		if l.type:
			out.type = _catalog.objects.find(l.type)
			out.group = l.type.group()
			out.corner = _lines.point >= 0 and _lines.point < l.corners.size() and l.corners[_lines.point] == 1
			out.inner = _lines.point >= 0 and (l.is_closed() or (_lines.point > 0 and _lines.point < l.points.size() - 1))
		out.closed = l.is_closed()
		out.points = l.points.size()
		out.junction = _lines.at_point()
		for what: StringName in l.settings:
			if typeof(l.settings[what]) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT]:
				out[String(what)] = l.settings[what]
	_web.line(JSON.stringify(out))


## Changes arrive as JSON with the names from terrain_lines.gd.
func _adjust_line(value: String) -> void:
	var create_new: Variant = JSON.parse_string(value)
	var l := _lines.selected()
	if l == null or not create_new is Dictionary:
		return
	var out := {}
	if l.type and create_new.has("type") and int(create_new.type) >= 0 and int(create_new.type) < _catalog.objects.size():
		out[&"type"] = _catalog.objects[int(create_new.type)]
		out[&"spacing"] = _terrain.length_of(out[&"type"])
	if l.type and create_new.has("corner") and (_lines.point > 0 or (_lines.point == 0 and l.is_closed())):
		var corners := l.corners.duplicate()
		corners.resize(l.points.size())
		corners[_lines.point] = int(create_new.corner)
		out[&"corners"] = corners
	if l.kind == TerrainLine.Kind.ROAD: # Older roads do not know this yet.
		if create_new.has("irregular"):
			out[&"irregular"] = clampf(float(create_new.irregular), 0.0, 1.0)
		if create_new.has("hard_edge"):
			out[&"hard_edge"] = bool(create_new.hard_edge)
		if create_new.has("irregular_shape"):
			out[&"irregular_shape"] = int(create_new.irregular_shape)
	for what: String in create_new:
		if l.settings.has(StringName(what)):
			out[StringName(what)] = type_convert(create_new[what], typeof(l.settings[StringName(what)]))
	if out:
		_lines.apply_settings(out)

#endregion
