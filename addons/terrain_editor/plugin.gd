@tool
extends EditorPlugin
## Connects mouse, toolbar and undo with the selected TerrainWorld.

const Brush := preload("terrain_brush.gd")
const Toolbar := preload("toolbar.gd")
const Options := preload("terrain_options.gd")
const Tools := preload("terrain_tools.gd")
const BrushShape := preload("terrain_brush_shape.gd")
const BuildingSite := preload("terrain_building_site.gd")
const Lines := preload("terrain_lines.gd")
const LineEditor := preload("terrain_line_editor.gd")
const Borders := preload("terrain_borders.gd")
const Cursor := preload("terrain_cursor.gd")
const Tablet := preload("terrain_tablet.gd")
const TabletDialog := preload("terrain_tablet_dialog.gd")

var _toolbar: Toolbar
var _options: Options ## All settings, shown by the toolbar.
var _building_site: Button ## In the bar above the 3D view, visible as soon as a building is selected.
var _tablet: Tablet ## Sends maps to the web editor on the tablet and takes them back.
var _tablet_dialog: TabletDialog
var _tablet_button: Button
var _terrain: TerrainWorld
var _brush := Brush.new()
var _paints := false
var _pos := Vector2.INF ## Mouse on the terrain, local coordinates.
var _most_recent := Vector2.INF
var _path := PackedVector2Array()
var _straight := false
var _band: MeshInstance3D
var _preview: Decal ## The next decal under the mouse.
var _last_hit := {}
var _open_region := Rect2i()
var _open_layers := 0
var _next_preview := 0
var _line_editor := LineEditor.new() ## For the "Edit line" tool.
var _camera_pose := Transform3D()
var _controls_it := false
var _cursor: Cursor
var _mouse_camera: Camera3D ## Camera of the view the mouse is over.
var _start_height := 0.0 ## Height at the spot where the stroke began.
var _corner := Vector2.INF ## Starting corner while an area is being dragged out.
var _docking := LineEditor.Docking.new() ## What the ends of a line are currently snapping to.
var _junctions: Array[Dictionary] = [{}, {}] ## Where start and end attach to another line instead: { index, pos }.
var _moved := {} ## Connectors that have moved since the lines last followed, with all their poses before a step.
var _in_step := {} ## Connectors whose pose before the current step is already in _moved.
var _paths := {} ## Id of each connector and its path. This reveals when an object gets renamed.
var _earlier_paths := {} ## Path before renaming and id, because undoing brings old ones back.
var _update_timer: Timer
var _moved_in_frame := 0 ## Frame in which a connector last moved.
var _step_in_frame := 0
var _last_step := 0 ## When a step in the editor was last completed.
var _attachment := {} ## What was last appended to someone else's step: { list, number_id, name, steps }.


func _enter_tree() -> void:
	_toolbar = Toolbar.new()
	_toolbar.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # Otherwise the editor translates single words, "Line" for example.
	_toolbar.visible = false
	_view_area().add_child(_toolbar)
	_toolbar.copy_requested.connect(_create_copy)
	_options = _toolbar.options
	_cursor = Cursor.new(_options)
	_options.get_appearance = _get_appearance
	_options.tool_switched.connect(_tool_switched)
	_options.adjusted.connect(_show_brush)
	_options.edited.connect(_edit_type)
	_options.requested.connect(_requested)
	_line_editor.scaling = EditorInterface.get_editor_scale()
	_docking.all = _all_connectors
	_docking.path_of = _path_of
	_docking.find = _find_connector
	_line_editor.docking = _docking
	_line_editor.chosen.connect(_show_line_in_toolbar)
	_line_editor.changed.connect(_remember_line)
	_line_editor.reported.connect(_toolbar._report)
	_line_editor.redraw.connect(update_overlays)
	get_undo_redo().version_changed.connect(_read_lines)
	get_undo_redo().version_changed.connect(_read_slopes)
	_update_timer = Timer.new()
	_update_timer.one_shot = true
	_update_timer.wait_time = 0.2 # A slider in the inspector reports every intermediate value separately.
	_update_timer.timeout.connect(_update_lines)
	add_child(_update_timer)
	TerrainConnector.observer = _connector_moved
	get_undo_redo().version_changed.connect(_check_connectors) # Undo and redo
	get_undo_redo().history_changed.connect(_check_connectors) # A new step
	scene_changed.connect(func(_scene: Node) -> void: _read_paths.call_deferred())
	_read_paths.call_deferred()
	_building_site = Button.new()
	_building_site.text = "Fit ground"
	_building_site.icon = _toolbar._symbol("building_site")
	_building_site.add_theme_constant_override(&"icon_max_width", int(16 * EditorInterface.get_editor_scale()))
	_building_site.theme_type_variation = &"FlatButton"
	_building_site.tooltip_text = "Flattens the terrain under the selected buildings and removes grass, flowers, trees and bushes there.\nThe building stays where it is. Hedges, fences and walls remain."
	_building_site.visible = false
	_building_site.pressed.connect(_fit_ground)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _building_site)
	_build_tablet()
	EditorInterface.get_selection().selection_changed.connect(_show_building_site)
	scene_changed.connect(func(_scene: Node) -> void: _show_building_site())
	set_process(false)


func _exit_tree() -> void:
	_let_go()
	_toolbar.queue_free()
	_line_editor.queue_free()
	get_undo_redo().version_changed.disconnect(_read_lines)
	get_undo_redo().version_changed.disconnect(_read_slopes)
	get_undo_redo().version_changed.disconnect(_check_connectors)
	get_undo_redo().history_changed.disconnect(_check_connectors)
	TerrainConnector.observer = Callable()
	EditorInterface.get_selection().selection_changed.disconnect(_show_building_site)
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _building_site)
	_building_site.queue_free()
	_tablet.status_changed.disconnect(_show_tablet_button)
	_tablet.finish()
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _tablet_button)
	_tablet_button.queue_free()
	_tablet_dialog.queue_free()


## What holds the 3D views. There is no official place for something that lies over them.
static func _view_area() -> Control:
	var area: Node = EditorInterface.get_editor_viewport_3d(0)
	while area.get_parent() and not area.is_class("Node3DEditorViewportContainer"):
		area = area.get_parent()
	return area as Control


func _handles(object: Object) -> bool:
	return object is TerrainWorld


func _edit(object: Object) -> void:
	if object == _terrain:
		return
	_let_go()
	_terrain = object as TerrainWorld
	_line_editor.on = false
	_read_lines.call_deferred()
	_options.slope_index = -1
	_read_slopes.call_deferred()
	if _terrain and _terrain.is_node_ready():
		_toolbar.show_terrain(_terrain)
		_terrain.show_contour_lines(_options.contour_lines)
		_show_outline()


func _make_visible(in_view: bool) -> void:
	_toolbar.visible = in_view
	_show_tablet_button()
	if in_view and is_instance_valid(_terrain):
		_terrain.show_contour_lines(_options.contour_lines)
		_show_outline()
	if not in_view:
		_let_go()


## Ends a running stroke and clears away circle and preview.
func _let_go() -> void:
	if not is_instance_valid(_terrain):
		_paints = false
		_terrain = null
		return
	if _paints:
		_finish_stroke()
	_pos = Vector2.INF
	_snap(null, null)
	_show_brush()
	_remove_preview()
	_terrain.show_contour_lines(0.0)
	_terrain.show_outline(PackedByteArray())


## Outlines the chosen slope.
func _show_outline() -> void:
	if is_instance_valid(_terrain) and _terrain.data:
		_cursor.show_slope(_terrain, true)


func _tool_switched() -> void:
	if _paints:
		_finish_stroke()
	_show_brush()
	_line_editor.on = false
	_snap(null, null)
	_read_lines()
	_options.slope_index = -1
	_read_slopes()
	if is_instance_valid(_terrain):
		_show_outline()


## What the toolbar cannot do itself.
func _requested(what: StringName, value: Variant) -> void:
	if not is_instance_valid(_terrain) or _terrain.data == null:
		return
	match what:
		&"line": _adjust_line(value)
		&"connects":
			_line_editor.connects = value
			update_overlays()
		&"detach": _line_editor.detach()
		&"remove_point": _line_editor.delete_point()
		&"remove_line": _line_editor.assign(null)
		&"slope_index": _choose_slope(value)
		&"slope_texture": _set_slope_texture(value)
		&"new_map": _create_neighbor(_options.side as TerrainData.MapSide, _options.transition)
		&"match_file": _connect_side(value)
		&"match_borders": _match_all(_options.transition)
		&"map_size": _change_map_size(value)
		&"grid": _change_grid(value)
		&"shader": _change_ground_shader(value)
		&"contour_lines": _terrain.show_contour_lines(value)
		&"inspect": EditorInterface.inspect_object(value, "", true)


#region Input

func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_options.close()
	if _edits_lines():
		return _edit_lines(camera, event)
	if not is_instance_valid(_terrain) or not _terrain.is_inside_tree() or _options.active_tool in Cursor.WITHOUT_BRUSH and _options.active_tool != Brush.Tool.DECAL:
		return AFTER_GUI_INPUT_PASS
	var key_event := event as InputEventKey
	if _options.picks_height and key_event and key_event.pressed and key_event.keycode == KEY_ESCAPE:
		_options.picks_height = false
		_toolbar.show_later()
		return AFTER_GUI_INPUT_STOP
	if _paints and (_corner != Vector2.INF or _brush.active_tool == Brush.Tool.PLACE) and key_event and key_event.pressed and key_event.keycode == KEY_ESCAPE:
		_discard_patch()
		return AFTER_GUI_INPUT_STOP
	var mouse := event as InputEventMouse
	if mouse == null:
		return AFTER_GUI_INPUT_PASS
	var click := event as InputEventMouseButton
	if click and click.pressed and click.ctrl_pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var direction := 1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else -1
		if click.shift_pressed and (_options.places(false) or _options.has_shape()):
			_options.change_rotation(direction)
		else:
			_options.change_size(direction)
		return AFTER_GUI_INPUT_STOP
	if _options.active_tool == Brush.Tool.DECAL:
		return _stick_with_mouse(camera, mouse)
	_find_pos(camera, mouse.position)
	_mouse_camera = camera
	if _options.active_tool == Brush.Tool.SLOPE_TEXTURE:
		return _choose_slope_with_mouse(click)
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed and _pos != Vector2.INF and not _paints:
			if _options.picks_height:
				_options.adopt_height(_terrain.data.height_at(_pos))
			else:
				_begin_stroke(_reverses(click), _smooths(click))
		elif not click.pressed and _paints:
			_continue_stroke(mouse)
			_finish_stroke()
		elif _pos == Vector2.INF:
			return AFTER_GUI_INPUT_PASS # Clicked next to the map: normal selection.
		return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion:
		if _paints:
			_continue_stroke(mouse)
		elif not _options.draws_outline() and (_docks_at() or _options.active_tool == Brush.Tool.RIVER):
			_snap(_docking.at(_terrain, _pos, _options.type if _options.active_tool != Brush.Tool.ROAD else null) if _docks_at() else null, null)
			_junctions = [{} if _docking.held[0] else _junction_at(_pos, _options.type), {}]
		_show_brush(_reverses(mouse), _smooths(mouse))
		return AFTER_GUI_INPUT_STOP if _paints else AFTER_GUI_INPUT_PASS
	return AFTER_GUI_INPUT_PASS


## Shift turns every tool around. Only together with Ctrl it means steps of 45° for a row.
func _reverses(mouse: InputEventMouse) -> bool:
	return (mouse.shift_pressed and not (mouse.ctrl_pressed and _options.active_tool in Tools.PLACED)) != _options.reverse


func _smooths(mouse: InputEventMouse) -> bool:
	return (mouse.ctrl_pressed or _options.smoothing) and _options.can_smooth()


func _find_pos(camera: Camera3D, mouse: Vector2) -> void:
	var about := _terrain.global_transform.affine_inverse()
	var start := about * camera.project_ray_origin(mouse)
	var direction := (about.basis * camera.project_ray_normal(mouse)).normalized()
	var hit := _brush.ray(start, direction) if _paints else _terrain.data.ray(start, direction)
	if hit != Vector3.INF:
		_pos = Vector2(hit.x, hit.z)
	elif not _paints:
		_pos = Vector2.INF


func _begin_stroke(reverse: bool, smoothing := false) -> void:
	_options.apply(_brush, _terrain, smoothing)
	_brush.reverse = reverse
	if _options.places(reverse): # Removing also while drawing rows.
		_brush.active_tool = Brush.Tool.PLACE
	var full := _brush.full_message(_terrain.data)
	if full:
		_toolbar._report(full)
		return
	_brush.begin(_terrain.data, _pos)
	_start_height = _terrain.data.height_at(_pos)
	_open_region = Rect2i()
	_open_layers = 0
	_next_preview = 0
	_paints = true
	_most_recent = _pos
	_path = PackedVector2Array([_pos])
	_straight = false
	_corner = Vector2.INF
	if _options.drags_patch():
		_corner = _pos
		_show_patch(reverse)
	elif _brush.active_tool == Brush.Tool.PLACE:
		_cursor.show_placed(_terrain, _pos, reverse) # It is placed on release, until then it can still be moved.
	elif _options.draws_outline():
		_corner = _pos
		_show_band()
	elif Brush.is_line(_brush.active_tool):
		_show_band()
	else:
		_dab(PackedVector2Array([_pos]), 0.033)
		Cursor.hide_shape(_terrain) # Otherwise the next stamp would already sit on top of the first.
		set_process(not _brush.stamps())


func _continue_stroke(mouse: InputEventMouse) -> void:
	if _corner != Vector2.INF:
		if mouse.ctrl_pressed or _options.equal_sided:
			var dist := _pos - _corner
			var broad := maxf(absf(dist.x), absf(dist.y))
			_pos = _corner + Vector2(broad if dist.x >= 0.0 else -broad, broad if dist.y >= 0.0 else -broad)
		if _options.draws_outline():
			_show_band()
			update_overlays()
		else:
			_show_patch(_brush.reverse)
		return
	if not Brush.is_line(_brush.active_tool):
		return
	_straight = mouse.ctrl_pressed or _options.straight or _options.angle or _brush.active_tool == Brush.Tool.RAMP
	if _path[-1].distance_to(_pos) > 0.2:
		_path.append(_pos)
	if (mouse.ctrl_pressed and mouse.shift_pressed) or _options.angle:
		var dist := _pos - _path[0]
		_pos = _path[0] + Vector2.from_angle(snappedf(dist.angle(), PI / 4.0)) * dist.length()
	_show_band()


## Shows the area currently being dragged out.
func _show_patch(reverse: bool) -> void:
	_cursor.show_brush(_terrain, _pos, reverse, false, _corner)
	update_overlays()


## Esc during an area or while placing: nothing has happened before the release, so there is nothing
## to undo either.
func _discard_patch() -> void:
	_paints = false
	_corner = Vector2.INF
	_remove_band()
	_brush.finish()
	_show_brush()


func _line() -> PackedVector2Array:
	var path := PackedVector2Array([_path[0], _pos]) if _straight else Brush.smooth_path(_path)
	_brush.outline = {}
	_brush.connector = PackedStringArray()
	_brush.directions = PackedVector2Array()
	_brush.ends_height = Lines.FREE_SLOT
	_brush.partner.clear()
	_brush.fixed_ends = Vector2i.ZERO
	_brush.connections = [{}, {}]
	_junctions = [{}, {}]
	if _corner != Vector2.INF: # A closed shape has no ends that could snap to something.
		_brush.outline = TerrainLine.outline(_corner, _pos, _options.is_angular())
		return TerrainLine.curve(_brush.outline.points, _brush.outline.corners)
	if not (_docks_at() or _brush.active_tool == Brush.Tool.RIVER) or path.size() < 2:
		return path
	var type: TerrainObjectType = _brush.type if _brush.active_tool == Brush.Tool.ROW else null
	var beginning := _docking.at(_terrain, _path[0], type) if _docks_at() else null
	var end_point := _docking.at(_terrain, _pos, type) if _docks_at() else null
	if end_point == beginning: # Not dragged far enough yet.
		end_point = null
	_snap(beginning, end_point)
	_junctions[0] = {} if beginning else _junction_at(_path[0], type)
	_junctions[1] = {} if end_point else _junction_at(_pos, type)
	if _junctions[0] and _junctions[1] and _junctions[0].pos.distance_to(_junctions[1].pos) < 1.0:
		_junctions[1] = {}
	_brush.connections = _junctions.duplicate()
	if beginning == null and end_point == null and _junctions[0].is_empty() and _junctions[1].is_empty():
		return path
	var layers_list: Array[Dictionary] = [{}, {}]
	_brush.connector = PackedStringArray(["", ""])
	for i in 2:
		if _docking.held[i]:
			layers_list[i] = _docking.held[i].pose_on(_terrain)
			_brush.connector[i] = _path_of(_docking.held[i])
			_brush.ends_height[i] = layers_list[i].height
		elif _junctions[i]:
			layers_list[i] = { pos = _junctions[i].pos, direction = Vector2.ZERO }
	if beginning == null and end_point == null:
		_brush.connector = PackedStringArray()
	var e := Lines.snapped_in(path, layers_list, _straight)
	_brush.directions = e.directions
	return e.path


func _process(delta: float) -> void:
	if _edits_lines():
		var camera := EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
		if camera and not camera.global_transform.is_equal_approx(_camera_pose):
			_camera_pose = camera.global_transform
			update_overlays()
		return
	if not _paints or not is_instance_valid(_terrain):
		set_process(false)
		return
	var positions := PackedVector2Array()
	var way := _pos - _most_recent
	var steps := ceili(way.length() / maxf(_brush.radius * 0.35, 0.25))
	for i in steps:
		positions.append(_most_recent + way * (i + 1.0) / steps)
	if positions.is_empty():
		if not Brush.acts_continuously(_brush.active_tool, _brush.slope):
			if _open_layers:
				_dab(positions, 0.0) # Catch up on the postponed preview.
			return
		positions.append(_pos)
	_most_recent = _pos
	_dab(positions, minf(delta, 0.1))
	update_overlays() # The height under the mouse also changes while it stands still.


func _dab(positions: PackedVector2Array, dt: float) -> void:
	var region := Rect2i()
	var layers_mask := 0
	for pos in positions:
		var r := _brush.dab(pos, dt / positions.size())
		if r.has_area():
			region = region.merge(r) if region.has_area() else r
			layers_mask |= _brush.dab_layers
	_open_region = _open_region.merge(region) if _open_region.has_area() and region.has_area() else (region if region.has_area() else _open_region)
	_open_layers |= layers_mask
	# If the preview takes longer (large lakes), draw less often so that the brush stays smooth.
	var now := Time.get_ticks_usec()
	if now < _next_preview or _open_layers == 0:
		return
	_terrain.preview(_open_region, _open_layers)
	_open_region = Rect2i()
	_open_layers = 0
	var end_point := Time.get_ticks_usec()
	_next_preview = end_point + (end_point - now) * 2


func _finish_stroke() -> void:
	set_process(false)
	if _brush.active_tool == Brush.Tool.DECAL:
		pass # Already placed while dragging.
	elif _corner != Vector2.INF and _options.draws_outline():
		if TerrainLine.outline_fits(_corner, _pos):
			_brush.line(_line())
		else:
			_toolbar._report("Drag out a larger shape, at least 2 meters on each side.")
		_corner = Vector2.INF
	elif _corner != Vector2.INF:
		_brush.fill_up(_corner, _pos)
		_corner = Vector2.INF
		_show_brush()
	elif _brush.active_tool == Brush.Tool.PLACE:
		_brush.dab(_pos)
		if not _brush.reverse:
			_options.randomize_placed()
		_show_brush.call_deferred()
	elif Brush.is_line(_brush.active_tool):
		_brush.line(_line())
	elif _most_recent != _pos and not _brush.stamps():
		_brush.dab(_pos, 0.016)
	_paints = false
	_remove_band()
	_snap(null, null)
	var stroke := _brush.finish()
	if stroke.is_empty():
		return
	_terrain.refresh(_brush.region, _brush.layers_mask)
	if _brush.shape and _brush.active_tool != Brush.Tool.SMOOTH:
		_options.randomize_rotation()
	var tool := _brush.active_tool if _brush.active_tool in [Brush.Tool.SMOOTH, Brush.Tool.SHORE] else _options.active_tool
	_remember_action("Terrain: " + Tools.TOOLS[tool][0], stroke.previous, stroke.following, _update_neighbors(_brush.region))


## "neighbors" are maps that changed along with this one, see _update_neighbors().
func _remember_action(name_: String, previous: Dictionary, following: Dictionary, neighbors: Array[Dictionary] = []) -> void:
	var u := get_undo_redo()
	u.create_action(name_, UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(_terrain, &"apply_state", following)
	u.add_undo_method(_terrain, &"apply_state", previous)
	_attach_neighbors(u, neighbors)
	u.commit_action(false)


func _attach_neighbors(u: EditorUndoRedoManager, neighbors: Array[Dictionary]) -> void:
	for s in neighbors:
		u.add_do_method(s.terrain, &"apply_state", s.following)
		u.add_undo_method(s.terrain, &"apply_state", s.previous)


## After a stroke at the edge, matches the maps next to it if the toolbar is set to do so.
func _update_neighbors(region: Rect2i) -> Array[Dictionary]:
	if not _options.holds_borders or not _terrain.is_inside_tree():
		return []
	return _match_all_borders(_terrain, _options.transition, region)


## Returns { terrain, previous, following } per changed map. With "region", "t" sets the reference, and something only happens if
## that region reaches a border.
func _match_all_borders(t: TerrainWorld, transition: float, region := Rect2i()) -> Array[Dictionary]:
	var worlds := t.coherence()
	var out: Array[Dictionary] = []
	if worlds.size() < 2:
		return out
	var maps: Array[TerrainData] = []
	var positions: Array[Vector3] = []
	for w in worlds:
		maps.append(w.data)
		positions.append(w.global_position)
	var borders := Borders.new(maps, positions)
	if region.has_area() and not borders.at_edge(0, region):
		return out
	for s in borders.match_borders(transition, PackedInt32Array([0]) if region.has_area() else PackedInt32Array()):
		worlds[s.map].refresh(s.region, s.layers_mask)
		out.append({ terrain = worlds[s.map], previous = s.previous, following = s.following })
	return out

#endregion

#region Decals

func _stick_with_mouse(camera: Camera3D, mouse: InputEventMouse) -> int:
	var about := _terrain.global_transform.affine_inverse()
	var hit: Dictionary = _terrain._decal.key_at(about * camera.project_ray_origin(mouse.position), (about.basis * camera.project_ray_normal(mouse.position)).normalized())
	var click := mouse as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			if hit.is_empty() or _paints:
				return AFTER_GUI_INPUT_PASS
			if _options.decal_type == null:
				_toolbar._report("First create a decal type on the left.")
				return AFTER_GUI_INPUT_STOP
			_options.apply(_brush, _terrain)
			_brush.reverse = click.shift_pressed
			_brush.push_button = _terrain._decal.key_at
			_brush.begin(_terrain.data, Vector2(hit.pos.x, hit.pos.z))
			_paints = true
			_last_hit = {}
			_stick(hit)
		elif _paints:
			_finish_stroke()
		return AFTER_GUI_INPUT_STOP
	if mouse is InputEventMouseMotion:
		if _paints and hit:
			_stick(hit)
		_show_preview(hit, mouse.shift_pressed)
		return AFTER_GUI_INPUT_STOP if _paints else AFTER_GUI_INPUT_PASS
	return AFTER_GUI_INPUT_PASS


func _stick(hit: Dictionary) -> void:
	var previous := _brush.layers_mask
	_brush.layers_mask = 0
	_last_hit = _brush.trail(hit, _last_hit)
	if _brush.layers_mask:
		_terrain.preview(Rect2i(), _brush.layers_mask)
	_brush.layers_mask |= previous


func _show_preview(hit: Dictionary, removes := false) -> void:
	var type := _options.decal_type
	if hit.is_empty() or type == null or type.images.is_empty():
		_remove_preview()
		return
	if not is_instance_valid(_preview):
		_preview = Decal.new()
		_terrain.add_child(_preview, false, Node.INTERNAL_MODE_BACK)
	if not _paints:
		_options.apply(_brush, _terrain)
	var a := _brush.nearest_decal
	if a.is_empty() or a.get("type") != type or a.get("basis") != _brush.radius:
		_brush.randomize_decal()
		a = _brush.nearest_decal
		a.type = type
		a.basis = _brush.radius
	TerrainWorld.Decals.set_up(_preview, type, a.image, hit.pos, hit.normal_vector, a.rotation, a.size, hit.foreign)
	_preview.modulate = Color(1.0, 0.25, 0.2, 0.7) if removes else Color(_preview.modulate, _preview.modulate.a * 0.75)


func _remove_preview() -> void:
	if is_instance_valid(_preview):
		_preview.queue_free()
	_preview = null

#endregion

#region Display

func _show_brush(reverse := _options.reverse, smooths := _options.smoothing and _options.can_smooth()) -> void:
	if not is_instance_valid(_terrain) or _terrain.data == null:
		return
	update_overlays()
	var w := _options.active_tool
	if _pos != Vector2.INF and _options.has_shape() and not _paints and not smooths:
		_cursor.show_shape(_terrain, _pos, reverse, _terrain.data.height_at(_pos))
	else:
		Cursor.hide_shape(_terrain)
	if w != Brush.Tool.DECAL:
		_remove_preview()
	if _pos != Vector2.INF and (_brush.active_tool == Brush.Tool.PLACE if _paints else _options.places(reverse)):
		_cursor.show_placed(_terrain, _pos, _brush.reverse if _paints else reverse)
		return
	_terrain.show_object(null)
	_cursor.show_brush(_terrain, _pos, _brush.reverse if _paints else reverse, smooths, _corner if _paints else Vector2.INF)


## Height and steepness under the mouse, while shaping also the difference to the spot where the stroke began.
func _height_info() -> String:
	if not is_instance_valid(_terrain) or _terrain.data == null or _pos == Vector2.INF or _options.active_tool in Cursor.WITHOUT_BRUSH:
		return ""
	var here := _terrain.data.height_at(_pos)
	var text := "Height %s m     Steepness %d°" % [("%.2f" % here).replace(".", ","), roundi(_terrain.data.steepness_at(_pos))]
	if _paints and _corner != Vector2.INF:
		var dist := (_pos - _corner).abs()
		text += ("     %s %.1f × %.1f m" % ["Size" if _options.draws_outline() else "Area", dist.x, dist.y]).replace(".", ",")
	elif _paints:
		text += "     since start %s m" % ("%+.2f" % (here - _start_height)).replace(".", ",")
	return text


func _draw_height_info(patch_area: Control) -> void:
	var text := _height_info()
	if text.is_empty() or not is_instance_valid(_mouse_camera) or _mouse_camera != _camera_from(patch_area):
		return
	var scaling := EditorInterface.get_editor_scale()
	var font := patch_area.get_theme_default_font()
	var high := int(14 * scaling)
	var bounds := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, high)
	var corner := Vector2((patch_area.size.x - bounds.x) * 0.5, 14.0 * scaling) # The toolbar is at the bottom.
	patch_area.draw_rect(Rect2(corner - Vector2(10, 5) * scaling, bounds + Vector2(20, 10) * scaling), Color(0.0, 0.0, 0.0, 0.55))
	patch_area.draw_string(font, corner + Vector2(0.0, font.get_ascent(high)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, Color.WHITE)


func _camera_from(patch_area: Control) -> Camera3D:
	for i in 4:
		var view := EditorInterface.get_editor_viewport_3d(i)
		if patch_area.get_parent().is_ancestor_of(view):
			return view.get_camera_3d()
	return null


## Shows the drawn line as a colored band on the ground.
func _show_band() -> void:
	if _band == null:
		_band = MeshInstance3D.new()
		_band.mesh = ImmediateMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = true
		m.albedo_color = Color(Cursor.COLOR, 0.45)
		_band.material_override = m
		_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_terrain.add_child(_band, false, Node.INTERNAL_MODE_BACK)
	var mesh := _band.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var path := _line()
	var length_m := path[0].distance_to(path[-1])
	if path.size() < 2 or (path.size() == 2 and length_m < 0.05):
		return
	var end_point := path[-1]
	path = Brush.distribute(path, 0.5)
	path.append(end_point + Vector2(0.001, 0.0))
	var half := _brush.radius
	if _brush.active_tool == Brush.Tool.ROW:
		half = 0.3
		if _brush.type and _brush.type.kind == TerrainObjectType.Kind.SINGLE:
			half = maxf(0.3, (_brush.rows - 1) * _brush.spacing * 0.5)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in path.size():
		var direction := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		for side: float in [-1.0, 1.0]:
			var p := path[i] + direction.orthogonal() * half * side
			mesh.surface_add_vertex(Vector3(p.x, _terrain.data.height_at(p) + 0.05, p.y))
	mesh.surface_end()


func _remove_band() -> void:
	if is_instance_valid(_band):
		_band.queue_free()
	_band = null

#endregion

#region Textures and models

## The appearance of the map. If it is missing, the project's shared one is used or created.
func _get_appearance() -> TerrainAppearance:
	if _terrain.appearance == null:
		if not ResourceLoader.exists(TerrainAppearance.SHARED) and not _toolbar.save(TerrainAppearance.new(), TerrainAppearance.SHARED):
			return null
		_terrain.appearance = load(TerrainAppearance.SHARED)
	return _terrain.appearance


## Calls a change to a type or a texture and keeps it for undo.
func _edit_type(title: String, redo: Callable, undo: Callable, merge: bool) -> void:
	if not is_instance_valid(_terrain):
		return
	var u := get_undo_redo()
	# The title names type and property: Godot merges steps of the same name that follow each other quickly.
	u.create_action("Terrain: " + title, UndoRedo.MERGE_ENDS if merge else UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(self, &"_call", redo)
	u.add_undo_method(self, &"_call", undo)
	u.commit_action()


func _call(what: Callable) -> void:
	what.call()


## Your own brush shapes for the tablet: key -> image.
func _custom_shapes() -> Dictionary:
	var out := {}
	for key: String in _options.shapes:
		if not BrushShape.BUNDLED.has(key):
			out[key] = _options.shapes[key]
	return out


func _maps_in(scene: Node) -> Array[TerrainWorld]:
	var out: Array[TerrainWorld] = []
	if scene is TerrainWorld and (scene as TerrainWorld).data:
		out.append(scene)
	for n in scene.find_children("*", "Node3D", true, false):
		if n is TerrainWorld and n.data:
			out.append(n)
	return out


#endregion

#region Map connection

## Matches the edge of this map to a map from another scene.
func _connect_side(neighbor: TerrainData) -> void:
	if neighbor == _terrain.data:
		_toolbar._report("This is the same map.", true)
		return
	var result := Borders.connect_side(_terrain.data, _options.side, neighbor, _options.transition)
	_terrain.refresh(result.region, Borders.LAYERS_MASK)
	_remember_action("Terrain: Connect map", result.previous, result.following)


func _match_all(transition: float) -> void:
	if not is_instance_valid(_terrain):
		return
	var steps := _match_all_borders(_terrain, transition)
	if steps.is_empty():
		_toolbar._report("All borders already match.")
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Match borders", UndoRedo.MERGE_DISABLE, _terrain)
	_attach_neighbors(u, steps)
	u.commit_action(false)
	_toolbar._report("%d maps matched." % steps.size())


## Creates a second map right next to this one. This way an open world grows piece by piece.
func _create_neighbor(side: TerrainData.MapSide, transition: float) -> void:
	if not is_instance_valid(_terrain):
		return
	var root_node := _terrain.owner
	if root_node == null:
		_toolbar._report("For this, the TerrainWorld must be placed under another node, e.g. a Node3D.", true)
		return
	var u := get_undo_redo()
	u.create_action("Terrain: New map", UndoRedo.MERGE_DISABLE, _terrain)
	_add_map(u, Borders.new_world(_terrain, side, Borders.new_neighbor(_terrain.data, side, transition)), _terrain)
	u.commit_action()
	_toolbar.show_later()


func _add_map(u: EditorUndoRedoManager, new_map: TerrainWorld, next_to: TerrainWorld) -> void:
	u.add_do_method(next_to.get_parent(), &"add_child", new_map, true)
	u.add_do_property(new_map, &"owner", next_to.owner)
	u.add_do_reference(new_map)
	u.add_undo_method(next_to.get_parent(), &"remove_child", new_map)

#endregion

#region Connectors

## Can the line drawn by the chosen tool dock to a TerrainConnector?
func _docks_at() -> bool:
	var w := _options.active_tool
	if w == Brush.Tool.ROAD:
		return true
	return Options.MODEL_TOOLS.has(w) and _options.type != null and _options.type.kind == TerrainObjectType.Kind.CHAIN


## All connectors of the open scene.
func _all_connectors() -> Array[TerrainConnector]:
	var out: Array[TerrainConnector] = []
	var scene := EditorInterface.get_edited_scene_root()
	if scene and scene.is_inside_tree():
		for v in scene.get_tree().get_nodes_in_group(TerrainConnector.GROUP):
			if v is TerrainConnector and (v == scene or scene.is_ancestor_of(v)):
				out.append(v)
	return out


## Where the line would attach to another one of the same kind, see Lines.connection_at().
func _junction_at(pos: Vector2, type: TerrainObjectType) -> Dictionary:
	if pos == Vector2.INF:
		return {}
	match _options.active_tool:
		Brush.Tool.ROAD: return Lines.connection_at(_terrain.data, pos, TerrainLine.Kind.ROAD)
		Brush.Tool.RIVER: return Lines.connection_at(_terrain.data, pos, TerrainLine.Kind.RIVER)
	return Lines.connection_at(_terrain.data, pos, TerrainLine.Kind.ROW, type)


func _snap(beginning: TerrainConnector, end_point: TerrainConnector) -> void:
	_junctions = [{}, {}]
	_docking.hold(beginning, end_point)


func _path_of(v: TerrainConnector) -> String:
	var path := String(EditorInterface.get_edited_scene_root().get_path_to(v))
	_paths[v.get_instance_id()] = path
	return path


## The connector for a remembered path, or null if it no longer exists.
func _find_connector(path: String) -> TerrainConnector:
	var scene := EditorInterface.get_edited_scene_root()
	var v := scene.get_node_or_null(path) as TerrainConnector
	if v == null and _earlier_paths.has(path):
		v = instance_from_id(_earlier_paths[path]) as TerrainConnector
	return v if v and v.is_inside_tree() and scene.is_ancestor_of(v) else null


func _connector_moved(v: TerrainConnector, before: Transform3D) -> void:
	var number_id := v.get_instance_id()
	if not _in_step.has(number_id):
		_in_step[number_id] = true
		_moved[number_id] = _moved.get(number_id, []) + [before]
	_moved_in_frame = Engine.get_process_frames()


## After every completed step in the editor. There is none while something is still being dragged.
func _check_connectors() -> void:
	_last_step = Time.get_ticks_msec()
	_step_in_frame = Engine.get_process_frames()
	_in_step.clear()
	if _attachment and (_attachment.list as UndoRedo).has_redo():
		_attachment = {} # Undone. A new step in the same place is a different one.
	_read_paths.call_deferred()
	_update_timer.start() # Even without movement, because Godot only reports it one frame later.


## Remembers where the connectors are in the scene tree. If a path has changed, the lines get it too.
func _read_paths() -> void:
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null:
		return
	var create_new := {}
	for v in _all_connectors():
		var number_id := v.get_instance_id()
		var path := String(scene.get_path_to(v))
		if _paths.get(number_id, path) != path:
			create_new[_paths[number_id]] = path
			_earlier_paths[_paths[number_id]] = number_id
		_paths[number_id] = path
	if create_new.is_empty():
		return
	for t in _maps_in(scene):
		for l in t.data.lines:
			for end_point in l.connector.size():
				if create_new.has(l.connector[end_point]):
					l.connector[end_point] = create_new[l.connector[end_point]]
					t.data.modified = true


## Brings the lines back to the connectors that have moved. This belongs to the same step as the move: a single
## Ctrl + Z undoes both.
func _update_lines() -> void:
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null or _moved.is_empty():
		return
	if _paints or _line_editor.is_dragging():
		_update_timer.start()
		return
	if _moved_in_frame > _step_in_frame + 2:
		return # Already dragging again right after the last step. It continues on release.
	var moved := _moved
	_moved = {}
	_in_step.clear()
	# Something can only be appended to this step shortly after the move, so it has to happen before the calculation.
	# The editor's manager cannot do this, so it goes straight to its list.
	var attached_to := Time.get_ticks_msec() - _last_step < 600
	var list: UndoRedo = null
	var number_id := -1 # As long as the step is open, the list does not reveal it.
	var steps := []
	for t in _maps_in(scene):
		if not t.is_inside_tree():
			continue
		var without_space := []
		for attempt in t.data.lines.size() * 2:
			var plan := _docking.next_slipped(t, moved, without_space, _moved)
			if plan.is_empty():
				break
			if attached_to and list == null:
				list = get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(t))
				number_id = list.get_current_action()
				list.create_action(list.get_action_name(number_id), UndoRedo.MERGE_ALL)
			var e := Lines.change(t.data, plan.index, plan.create_new)
			if e.is_empty():
				without_space.append(t.data.lines[plan.index])
				continue
			t.refresh(e.region, e.layers_mask)
			if t == _terrain and _line_editor.index == plan.index:
				_line_editor.index = e.spot
			steps.append([t, e.previous, e.following])
			if _options.holds_borders:
				for s in _match_all_borders(t, _options.transition, e.region):
					steps.append([s.terrain, s.previous, s.following])
		if without_space:
			_toolbar._report("A connected line no longer fits on the map this way and stays where it was.")
	if list:
		# A slider in the inspector often appends to the same step several times. Then the same sequence keeps growing, because
		# going back has to happen in exactly the reverse order.
		if _attachment and _attachment.list == list and _attachment.number_id == number_id and _attachment.name == list.get_action_name(number_id):
			_attachment.steps.append_array(steps)
		else:
			_attachment = { list = list, steps = steps, number_id = number_id, name = list.get_action_name(number_id) }
		list.add_do_method(_apply_steps.bind(_attachment.steps, false))
		list.add_undo_method(_apply_steps.bind(_attachment.steps, true))
		list.commit_action(false)
	elif steps:
		var u := get_undo_redo()
		u.create_action("Terrain: Update lines", UndoRedo.MERGE_DISABLE, steps[0][0])
		u.add_do_method(self, &"_apply_steps", steps, false)
		u.add_undo_method(self, &"_apply_steps", steps, true)
		u.commit_action(false)
	_read_lines()


func _apply_steps(steps: Array, back: bool) -> void:
	for i in steps.size():
		var s: Array = steps[-1 - i if back else i]
		if is_instance_valid(s[0]):
			s[0].apply_state(s[1 if back else 2])


#endregion

#region Edit lines

func _edits_lines() -> bool:
	return _options.active_tool == Brush.Tool.LINE and is_instance_valid(_terrain) and _terrain.is_inside_tree() and _terrain.data != null


func _read_lines() -> void:
	var on := _edits_lines()
	_line_editor.terrain = _terrain if on else null
	if _line_editor.on != on:
		_line_editor.on = on
	elif on:
		_line_editor.read()
	if on:
		set_process(true)


func _show_line_in_toolbar() -> void:
	_options.line = _line_editor.selected()
	_options.line_count = _line_editor.existing.size()
	_options.line_point = _line_editor.point
	_options.lines_at_point = _line_editor.lines_at_point()
	_options.connects = _line_editor.connects
	if _line_editor.on and not _controls_it: # Otherwise the slider would be torn away from under the mouse.
		_toolbar.show_later()


func _edit_lines(camera: Camera3D, event: InputEvent) -> int:
	var key_event := event as InputEventKey
	if key_event and _take_delete_key(key_event):
		return AFTER_GUI_INPUT_STOP
	if key_event and key_event.pressed and key_event.keycode == KEY_ESCAPE and _line_editor.selected():
		_line_editor.choose(_line_editor.index if _line_editor.connects else -1) # The first Esc only ends connecting.
		return AFTER_GUI_INPUT_STOP
	var mouse := event as InputEventMouse
	if mouse == null:
		return AFTER_GUI_INPUT_PASS
	_line_editor.camera = camera
	_line_editor.snaps = mouse.ctrl_pressed or _options.snaps
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_line_editor.grab(click.position)
		else:
			_line_editor.release()
			_snap(null, null)
		return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion:
		if _line_editor.is_dragging():
			_line_editor.drag(mouse.position)
			return AFTER_GUI_INPUT_STOP
		_line_editor.hover(mouse.position)
	return AFTER_GUI_INPUT_PASS


## After a click in the toolbar, Delete does not reach the 3D view. Even then it belongs to the line.
func _shortcut_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event == null or not _edits_lines() or not _toolbar.is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus == null or focus == _toolbar or _toolbar.is_ancestor_of(focus):
		_take_delete_key(key_event)


## Delete removes the selected point or the line. Afterwards the key counts as handled: otherwise the scene tree would get it
## and ask whether to delete the whole terrain. So this also applies if nothing is selected or the key is held.
func _take_delete_key(key_event: InputEventKey) -> bool:
	if not key_event.pressed or not key_event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		return false
	get_viewport().set_input_as_handled()
	if key_event.echo:
		return true
	if _line_editor.selected() == null:
		_toolbar._report("Click a line first, then Delete removes it. To delete the whole terrain, use the scene tree.")
	elif _line_editor.point >= 0:
		_line_editor.delete_point()
	else:
		_line_editor.assign(null)
	return true


func _adjust_line(settings: Dictionary) -> void:
	if not _edits_lines():
		return
	if settings.has(&"type"):
		settings[&"spacing"] = _terrain.length_of(settings[&"type"])
	_controls_it = not (settings.has(&"type") or settings.has(&"corners") or settings.has(&"depth_mode")) # Only sliders would otherwise be torn away.
	_line_editor.apply_settings(settings)
	_controls_it = false


## Shows a result from terrain_lines.gd and makes it undoable.
func _remember_line(result: Dictionary, previous_index: int, action: String) -> void:
	_terrain.refresh(result.region, result.layers_mask)
	# The index can change. Undo selects the same line again.
	var u := get_undo_redo()
	u.create_action("Terrain: " + action, UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(_terrain, &"apply_state", result.following)
	u.add_do_property(_line_editor, &"index", result.spot)
	u.add_undo_method(_terrain, &"apply_state", result.previous)
	u.add_undo_property(_line_editor, &"index", previous_index)
	_attach_neighbors(u, _update_neighbors(result.region))
	u.commit_action(false)


func _forward_3d_draw_over_viewport(canvas: Control) -> void:
	if not _edits_lines():
		_draw_height_info(canvas)
		_draw_junctions(canvas)
		return
	_line_editor.camera = _camera_from(canvas)
	_line_editor.draw_on(canvas)


## Green circle where the drawn line snaps to another one.
func _draw_junctions(canvas: Control) -> void:
	var camera := _camera_from(canvas)
	if camera == null or not is_instance_valid(_terrain) or _terrain.data == null:
		return
	var scaling := EditorInterface.get_editor_scale()
	for junction in _junctions:
		if junction.is_empty():
			continue
		var pos: Vector2 = junction.pos
		var world := _terrain.to_global(Vector3(pos.x, maxf(_terrain.data.height_at(pos), _terrain.data.water_at(pos)) + 0.05, pos.y))
		if not camera.is_position_behind(world):
			canvas.draw_circle(camera.unproject_position(world), 9.0 * scaling, Color(0.1, 0.1, 0.1, 0.7))
			canvas.draw_circle(camera.unproject_position(world), 6.5 * scaling, LineEditor.COLOR_JUNCTION)

#endregion

#region Slopes

## Finds the slopes again as soon as the ground has changed. The chosen one stays chosen as long as it exists.
func _read_slopes() -> void:
	if _options.active_tool != Brush.Tool.SLOPE_TEXTURE or not is_instance_valid(_terrain) or _terrain.data == null:
		return
	_cursor.read_slopes(_terrain)
	_show_outline()
	_toolbar.show_later()


func _choose_slope(index: int) -> void:
	_options.slope_index = index
	_show_outline()
	_toolbar.show_later()


func _choose_slope_with_mouse(click: InputEventMouseButton) -> int:
	_show_brush()
	if click == null or click.button_index != MOUSE_BUTTON_LEFT or _pos == Vector2.INF or _options.slopes == null:
		return AFTER_GUI_INPUT_PASS
	if click.pressed:
		_choose_slope(_options.slopes.at(_pos))
	return AFTER_GUI_INPUT_STOP


func _set_slope_texture(kind: int) -> void:
	var e := _cursor.set_slope_texture(_terrain, kind) if is_instance_valid(_terrain) else {}
	if e.is_empty():
		return
	_remember_action("Terrain: Slope texture", e.previous, e.following, _update_neighbors(e.region))
	_toolbar.show_later()

#endregion

#region Building site

## Everything selected that can be a building: visible 3D scenes that do not contain a terrain themselves.
func _selected_buildings() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node in EditorInterface.get_selection().get_top_selected_nodes():
		var g := node as Node3D
		if g and not g is TerrainWorld and not g is Camera3D and not g is Light3D and _maps_in(g).is_empty():
			out.append(g)
	return out


func _show_building_site() -> void:
	var scene := EditorInterface.get_edited_scene_root()
	_building_site.visible = scene != null and not _selected_buildings().is_empty() and not _maps_in(scene).is_empty()


func _fit_ground() -> void:
	var building := _selected_buildings()
	var finished := []
	var hints := PackedStringArray()
	for t in _maps_in(EditorInterface.get_edited_scene_root()):
		var e := BuildingSite.fit_to_ground(t, building)
		if e.hint and not hints.has(e.hint):
			hints.append(e.hint)
		if e.amount:
			finished.append([t, e])
	for hint in hints:
		_toolbar._report(hint)
	if finished.is_empty():
		if hints.is_empty():
			_toolbar._report("The selection is not on any terrain or has no visible model.")
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Fit ground", UndoRedo.MERGE_DISABLE, finished[0][0])
	for pair: Array in finished:
		(pair[0] as TerrainWorld).refresh(pair[1].region, pair[1].layers_mask)
		u.add_do_method(pair[0], &"apply_state", pair[1].following)
		u.add_undo_method(pair[0], &"apply_state", pair[1].previous)
	u.commit_action(false)

#endregion

#region Map

#region Tablet

func _build_tablet() -> void:
	_tablet = Tablet.new()
	_tablet.adopt = _adopt_from_tablet
	_tablet.ask = _ask_about_tablet
	_tablet.make = _file_from_tablet
	_tablet.own = _toolbar._own_copy
	_tablet.store = _toolbar._store
	_tablet.save = _options.save
	_tablet.custom_shapes = func() -> Dictionary: return _custom_shapes()
	_tablet.is_open = _is_open
	add_child(_tablet)
	_tablet_dialog = TabletDialog.new(_tablet)
	EditorInterface.get_base_control().add_child(_tablet_dialog)
	_tablet_button = Button.new()
	_tablet_button.icon = _toolbar._symbol("tablet")
	_tablet_button.add_theme_constant_override(&"icon_max_width", int(16 * EditorInterface.get_editor_scale()))
	_tablet_button.theme_type_variation = &"FlatButton"
	_tablet_button.pressed.connect(_start_tablet)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _tablet_button)
	_tablet.status_changed.connect(_show_tablet_button)
	_show_tablet_button()


## Only the scene that is currently open can be changed. A stroke in progress is finished first.
func _is_open(t: TerrainWorld) -> bool:
	if _paints:
		_finish_stroke()
	var scene := EditorInterface.get_edited_scene_root()
	return scene != null and t.is_inside_tree() and (scene == t or scene.is_ancestor_of(t))


## While the server is running the button always stays visible, otherwise only when a terrain is selected.
func _show_tablet_button() -> void:
	var on := _tablet.server.running()
	_tablet_button.visible = on or _toolbar.visible
	_tablet_button.text = "Tablet: on" if on else "Edit on tablet"
	_tablet_button.tooltip_text = "The server for the tablet is running. Click to see the QR code, share the selected map or stop the server." if on \
			else "Starts a small server on this computer and shows a QR code. It opens this map in the tablet's browser, together with up to three neighboring maps.\nThe changes come back from there and can be undone with Ctrl + Z."


func _start_tablet() -> void:
	var t := _terrain if is_instance_valid(_terrain) and _terrain.data else _tablet.shared_world()
	if t and (not _tablet.server.running() or t != _tablet.shared_world()):
		if Tablet.ident(t).begins_with("|"):
			_toolbar._report("Save the scene first so that the map can find its way back here from the tablet.", true)
			return
		_tablet_button.disabled = true
		var side: Dictionary = await _toolbar.load_web_page()
		_tablet_button.disabled = false
		if not is_instance_valid(t):
			return
		var error: String = side.error if side.error else _tablet.parts(t, side.path, _tablet_key())
		if error:
			_toolbar._report(error, true)
			return
	if _tablet.server.running():
		_tablet_dialog.open_up()
	else:
		_toolbar._report("First select the TerrainWorld that should go to the tablet.")


## Stays the same per project so that an open page can still send after Godot restarts.
func _tablet_key() -> String:
	const FILE := "res://.godot/terrain_editor_tablet.txt" # .godot belongs only to this computer and does not end up in Git.
	var there := FileAccess.get_file_as_string(FILE) if FileAccess.file_exists(FILE) else ""
	if there.length() != 18 or not there.is_valid_hex_number():
		there = Tablet.Server.new_key()
		var file := FileAccess.open(FILE, FileAccess.WRITE)
		if file:
			file.store_string(there)
	return there


## Everything that arrives at once is a single step.
func _adopt_from_tablet(changes: Dictionary) -> void:
	var u := get_undo_redo()
	u.create_action("Terrain: Changes from tablet", UndoRedo.MERGE_DISABLE, _tablet.shared_world())
	for step: Array in changes.steps:
		u.add_do_method(self, &"_call", step[0])
		u.add_undo_method(self, &"_call", step[1])
	for n: Dictionary in changes.new_maps:
		_add_map(u, n.terrain, n.next_to)
	_attach_neighbors(u, changes.maps)
	for o: Dictionary in changes.objects:
		u.add_do_property(o.node_ref, &"transform", o.following)
		u.add_undo_property(o.node_ref, &"transform", o.previous)
	if is_instance_valid(_terrain):
		u.add_do_method(_toolbar, &"show_terrain", _terrain)
		u.add_undo_method(_toolbar, &"show_terrain", _terrain)
	u.commit_action()


## Puts an image or a model from the tablet into the project. The same one only gets there once.
func _file_from_tablet(f: Dictionary) -> Resource:
	const FOLDER := "res://terrain_objects/from_tablet"
	if Tablet.Package.Edits.file_from(f) == null: # Nothing unreadable gets into the project.
		_toolbar._report("%s from the tablet could not be read." % f.name, true)
		return null
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var stem: String = f.name.get_file().get_basename().validate_filename().left(60)
	var path := ""
	var index := 1
	while path.is_empty() or (FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path) != f.bytes):
		path = "%s/%s%s.%s" % [FOLDER, stem if stem else "file", "_%d" % index if index > 1 else "", f.name.get_extension().to_lower()]
		index += 1
	if not FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null or not file.store_buffer(f.bytes):
			_toolbar._report("%s could not be saved." % path, true)
			return null
		file.close()
		var files := EditorInterface.get_resource_filesystem()
		files.update_file(path)
		files.reimport_files(PackedStringArray([path]))
		if path.get_extension() != "glb":
			_toolbar._enable_mipmaps(path)
	return load(path)


func _ask_about_tablet(text: String, afterwards: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.title = "Changes from tablet"
	d.dialog_text = text
	d.dialog_autowrap = true
	d.get_label().custom_minimum_size.x = 420 * EditorInterface.get_editor_scale()
	d.ok_button_text = "Accept"
	d.cancel_button_text = "Decline"
	d.confirmed.connect(func() -> void:
		afterwards.call(true)
		d.queue_free())
	d.canceled.connect(func() -> void:
		afterwards.call(false)
		d.queue_free())
	_tablet_dialog.hide() # Two windows of this kind do not get along.
	EditorInterface.popup_dialog_centered(d)

#endregion


func _change_map_size(meter: int) -> void:
	if not is_instance_valid(_terrain) or meter == _terrain.data.size:
		return
	var previous := _terrain.data.total()
	var following := _terrain.data.in_size(meter)
	var u := get_undo_redo()
	u.create_action("Terrain: Map size", UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(_terrain, &"apply_state", following)
	u.add_undo_method(_terrain, &"apply_state", previous)
	u.add_do_method(_toolbar, &"show_terrain", _terrain)
	u.add_undo_method(_toolbar, &"show_terrain", _terrain)
	u.commit_action()


func _change_grid(meter: int) -> void:
	if not is_instance_valid(_terrain) or meter == _terrain.grid_size:
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Grid size", UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_property(_terrain, &"grid_size", meter)
	u.add_undo_property(_terrain, &"grid_size", _terrain.grid_size)
	u.commit_action()


## Applies to all maps of the scene, otherwise a change would be visible at their borders.
func _change_ground_shader(revision: int) -> void:
	if not is_instance_valid(_terrain):
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Ground shader", UndoRedo.MERGE_DISABLE, _terrain)
	for map in _maps_in(EditorInterface.get_edited_scene_root()):
		u.add_do_property(map, &"ground_shader", revision)
		u.add_undo_property(map, &"ground_shader", map.ground_shader)
	u.commit_action()


func _create_copy() -> void:
	if not is_instance_valid(_terrain):
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Own copy", UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_property(_terrain, &"data", _terrain.custom_copy())
	u.add_undo_property(_terrain, &"data", _terrain.data)
	u.commit_action()
	_toolbar.show_terrain(_terrain)

#endregion
