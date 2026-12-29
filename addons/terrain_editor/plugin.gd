@tool
extends EditorPlugin
## Connects mouse, toolbar and undo with the selected TerrainWorld.

const Brush := preload("terrain_brush.gd")
const Toolbar := preload("toolbar.gd")
const BrushShape := preload("terrain_brush_shape.gd")
const BuildingSite := preload("terrain_building_site.gd")
const Lines := preload("terrain_lines.gd")
const Axes := preload("terrain_axes.gd")
const Frame := preload("terrain_line_frame.gd")
const Borders := preload("terrain_borders.gd")
const Slopes := preload("terrain_slopes.gd")
const Tablet := preload("terrain_tablet.gd")
const TabletDialog := preload("terrain_tablet_dialog.gd")
const Migration := preload("terrain_migration.gd")
const LIFT_MAX := 30.0 ## How far a point can be dragged above or below the ground at most.
const SNAP := 0.5 ## With Ctrl, a point on the axes snaps in steps of this many meters.
const WITHOUT_BRUSH := [Brush.Tool.SELECTION, Brush.Tool.CONNECT, Brush.Tool.LINE]
const LINE_COLORS := { TerrainLine.Kind.RIVER: Color(0.45, 0.8, 1.0), TerrainLine.Kind.ROAD: Color(1.0, 0.85, 0.55), TerrainLine.Kind.ROW: Color(1.0, 0.55, 0.35) }
const COLOR := Color(1.0, 0.95, 0.4)
const COLOR_REMOVE := Color(1.0, 0.4, 0.35)
const JUNCTION := Color(0.45, 1.0, 0.45)
const COLOR_SMOOTH := Color(0.45, 0.8, 1.0)

var _toolbar: Toolbar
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
var _lines := PackedInt32Array() ## Indices of all lines that still exist on the map.
var _line_index := -1 ## Index of the selected line.
var _point := -1 ## Index of the selected point.
var _draft := PackedVector2Array() ## Path while a point is being dragged.
var _draft_lift := PackedFloat32Array() ## Plus how far each point lies above the ground.
var _grip := {} ## Since the press: { mouse, offset, create_new }, on an axis { mouse, create_new, axis, pos, start_point, way }.
var _axis_under_mouse := -1
var _line_under_mouse := -1
var _handle_under_mouse := -1 ## Of the frame around a closed line, see terrain_line_frame.gd.
var _camera_pose := Transform3D()
var _controls_it := false
var _shape_texture: ImageTexture ## Downscaled brush shape for the preview.
var _shape_for := [] ## Shape and radius it applies to.
var _mouse_camera: Camera3D ## Camera of the view the mouse is over.
var _start_height := 0.0 ## Height at the spot where the stroke began.
var _corner := Vector2.INF ## Starting corner while an area is being dragged out.
var _snaps: Array[TerrainConnector] = [null, null] ## What the start and end of the drawn line are currently snapping to.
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
var _slope_state := [] ## Map and ground that _toolbar.slopes applies to.


func _enter_tree() -> void:
	_toolbar = Toolbar.new()
	_toolbar.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # Otherwise the editor translates single words, "Line" for example.
	_toolbar.visible = false
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _toolbar)
	_toolbar.tool_switched.connect(_tool_switched)
	_toolbar.setting_changed.connect(_show_brush)
	_toolbar.size_requested.connect(_change_map_size)
	_toolbar.grid_requested.connect(_change_grid)
	_toolbar.ground_shader_requested.connect(_change_ground_shader)
	_toolbar.contour_lines_requested.connect(func(spacing: float) -> void:
		if is_instance_valid(_terrain):
			_terrain.show_contour_lines(spacing))
	_toolbar.copy_requested.connect(_create_copy)
	_toolbar.ground_requested.connect(_change_ground)
	_toolbar.custom_ground_requested.connect(_set_custom_ground)
	_toolbar.models_requested.connect(_swap_models)
	_toolbar.type_requested.connect(_change_custom)
	_toolbar.slope_chosen.connect(_choose_slope)
	_toolbar.slope_texture_requested.connect(_set_slope_texture)
	_toolbar.connect_requested.connect(update_overlays)
	_toolbar.zone_requested.connect(_change_custom)
	_toolbar.zone_removal_requested.connect(_delete_zone)
	_toolbar.area_requested.connect(_change_custom)
	_toolbar.area_chosen.connect(_show_zones)
	_toolbar.foliage_requested.connect(_change_custom)
	_toolbar.decal_requested.connect(_change_custom)
	_toolbar.connection_requested.connect(_connect_side)
	_toolbar.line_requested.connect(_adjust_line)
	_toolbar.line_removal_requested.connect(func() -> void: _set_line(null))
	_toolbar.detach_requested.connect(func() -> void:
		if _line_index >= 0 and _terrain.data.lines[_line_index].junction_of(_point):
			_set_line(Lines.detached(_terrain.data.lines[_line_index], _point)))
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
	_toolbar.new_map_requested.connect(_create_neighbor)
	_toolbar.borders_requested.connect(_match_all)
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
	scene_saved.connect(func(_file: String) -> void: _tidy_up_zones())
	scene_closed.connect(_scene_closed)
	set_process(false)
	_offer_conversion.call_deferred()


## Projects from versions with German file names are converted once, after asking. Right after an update this is the
## first start of the new version.
func _offer_conversion() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var files := EditorInterface.get_resource_filesystem()
	await get_tree().create_timer(1.0).timeout
	while files.is_scanning():
		await get_tree().create_timer(0.5).timeout
	var migration := Migration.new()
	migration.new_header = Toolbar.Import.HEAD
	if not migration.plan():
		return
	var examples := PackedStringArray()
	for file: String in migration.moves.keys().slice(0, 6):
		examples.append("%s  →  %s" % [file.trim_prefix("res://"), migration.moves[file].trim_prefix("res://")])
	var d := ConfirmationDialog.new()
	d.title = "Goddot Terrain Editor: Convert project"
	d.dialog_text = "This project was made with an older version of the add-on that used German names. Its maps and scenes only work again after it has been converted: %d files are renamed, and scenes, resources, maps and scripts are adjusted to the new names of files, classes, functions and properties.\n\n%s%s\n\nA copy of every touched file is saved in %s first. Godot then restarts without saving open scenes." % [migration.moves.size(), "\n".join(examples), "\n…" if migration.moves.size() > examples.size() else "", migration.backup]
	d.dialog_autowrap = true
	d.get_label().custom_minimum_size.x = 560 * EditorInterface.get_editor_scale()
	d.ok_button_text = "Convert and restart"
	d.cancel_button_text = "Not now"
	d.confirmed.connect(func() -> void:
		d.queue_free()
		_convert.call_deferred())
	d.canceled.connect(d.queue_free)
	EditorInterface.popup_dialog_centered(d)


func _convert() -> void:
	var migration := Migration.new() # Planned anew, files may have changed since the question.
	migration.new_header = Toolbar.Import.HEAD
	migration.plan()
	var error := migration.run()
	if error:
		_show_message("The project was not converted.\n\n" + error)
		return
	for hint in migration.hints:
		push_warning(hint)
	if migration.hints:
		await _show_message("The project was converted. A few places in your scripts need a look, because they use the same names as the add-on did:\n\n" + "\n".join(migration.hints))
	# Without saving: the open scenes still know the old names, or could not be loaded at all.
	EditorInterface.restart_editor(false)


func _show_message(text: String) -> void:
	var d := AcceptDialog.new()
	d.title = "Goddot Terrain Editor"
	d.dialog_text = text
	d.dialog_autowrap = true
	d.get_label().custom_minimum_size.x = 560 * EditorInterface.get_editor_scale()
	EditorInterface.popup_dialog_centered(d)
	await d.visibility_changed
	d.queue_free()


func _exit_tree() -> void:
	_let_go()
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _toolbar)
	_toolbar.queue_free()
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


func _handles(object: Object) -> bool:
	return object is TerrainWorld


func _edit(object: Object) -> void:
	if object == _terrain:
		return
	_let_go()
	_terrain = object as TerrainWorld
	_line_index = -1
	_read_lines.call_deferred()
	_toolbar.slope_index = -1
	_read_slopes.call_deferred()
	if _terrain and _terrain.is_node_ready():
		_toolbar.show_terrain(_terrain)
		_terrain.show_contour_lines(_toolbar.contour_lines)
		_show_zones()


func _make_visible(in_view: bool) -> void:
	_toolbar.visible = in_view
	_show_tablet_button()
	if in_view and is_instance_valid(_terrain):
		_terrain.show_contour_lines(_toolbar.contour_lines)
		_show_zones()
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
	_terrain.show_zones(false)


## Colored areas on the ground, matching the tool.
func _show_zones() -> void:
	if not is_instance_valid(_terrain) or _terrain.data == null:
		return
	if _toolbar.active_tool == Brush.Tool.AREA:
		_terrain.show_areas(_toolbar.area)
	elif _toolbar.active_tool == Brush.Tool.SLOPE_TEXTURE:
		_terrain.show_outline(_toolbar.slopes.outline(_toolbar.slope_index) if _toolbar.slopes and _toolbar.slope_index >= 0 else PackedByteArray(), COLOR)
	else:
		_terrain.show_zones(_toolbar.active_tool == Brush.Tool.ZONE)


func _tool_switched() -> void:
	if _paints:
		_finish_stroke()
	_show_brush()
	_line_index = -1
	_grip = {}
	_axis_under_mouse = -1
	_draft.clear()
	_snap(null, null)
	_read_lines()
	_toolbar.slope_index = -1
	_read_slopes()
	if is_instance_valid(_terrain):
		_show_zones()


#region Input

func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if _edits_lines():
		return _edit_lines(camera, event)
	if not is_instance_valid(_terrain) or not _terrain.is_inside_tree() or _toolbar.active_tool in WITHOUT_BRUSH:
		return AFTER_GUI_INPUT_PASS
	var key_event := event as InputEventKey
	if _toolbar.picks_height and key_event and key_event.pressed and key_event.keycode == KEY_ESCAPE:
		_toolbar.picks_height = false
		_toolbar.show_later()
		return AFTER_GUI_INPUT_STOP
	if _paints and (_corner != Vector2.INF or _brush.active_tool == Brush.Tool.TREE) and key_event and key_event.pressed and key_event.keycode == KEY_ESCAPE:
		_discard_patch()
		return AFTER_GUI_INPUT_STOP
	var mouse := event as InputEventMouse
	if mouse == null:
		return AFTER_GUI_INPUT_PASS
	var click := event as InputEventMouseButton
	if click and click.pressed and click.ctrl_pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var direction := 1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else -1
		if _toolbar.active_tool == Brush.Tool.TREE:
			_toolbar.adjust_tree(direction, click.shift_pressed)
			_show_brush()
		elif click.shift_pressed and _toolbar.has_shape():
			_toolbar.rotate_shape(direction * 15.0)
		else:
			_toolbar.change_size(direction)
		return AFTER_GUI_INPUT_STOP
	if _toolbar.active_tool == Brush.Tool.DECAL:
		return _stick_with_mouse(camera, mouse)
	_find_pos(camera, mouse.position)
	_mouse_camera = camera
	if _toolbar.active_tool == Brush.Tool.SLOPE_TEXTURE:
		return _choose_slope_with_mouse(click)
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed and _pos != Vector2.INF and not _paints:
			if _toolbar.picks_height:
				_toolbar.adopt_height(_terrain.data.height_at(_pos))
			else:
				_begin_stroke(click.shift_pressed or _toolbar.erases(), click.ctrl_pressed and _toolbar.can_smooth())
		elif not click.pressed and _paints:
			_continue_stroke(mouse)
			_finish_stroke()
		elif _pos == Vector2.INF:
			return AFTER_GUI_INPUT_PASS # Clicked next to the map: normal selection.
		return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion:
		if _paints:
			_continue_stroke(mouse)
		elif not _toolbar.draws_outline() and (_docks_at() or _toolbar.active_tool == Brush.Tool.RIVER):
			_snap(_connector_at(_pos, _toolbar.type if _toolbar.active_tool != Brush.Tool.ROAD else null) if _docks_at() else null, null)
			_junctions = [{} if _snaps[0] else _junction_at(_pos, _toolbar.type), {}]
		_show_brush(mouse.shift_pressed, mouse.ctrl_pressed)
		return AFTER_GUI_INPUT_STOP if _paints else AFTER_GUI_INPUT_PASS
	return AFTER_GUI_INPUT_PASS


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
	if _toolbar.active_tool == Brush.Tool.ZONE and _toolbar.zone == null and not reverse:
		_toolbar._report("First create a spawn zone on the left.")
		return
	if _toolbar.active_tool == Brush.Tool.AREA:
		if _toolbar.area == null:
			_toolbar._report("First create a town, a route or an event on the left.")
			return
		var there := _terrain.data.area_types
		if not there.has(_toolbar.area) and not reverse and there.size() >= TerrainData.AREA_MAX:
			_toolbar._report("A map cannot hold more than %d areas." % TerrainData.AREA_MAX)
			return
	_toolbar.apply_settings(_brush, _terrain, smoothing)
	_brush.reverse = reverse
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
	if _toolbar.drags_patch():
		_corner = _pos
		_show_patch(reverse)
	elif _toolbar.draws_outline():
		_corner = _pos
		_show_band()
	elif _brush.active_tool == Brush.Tool.TREE:
		_show_tree(reverse) # It is placed on release, until then it can still be moved.
	elif Brush.is_line(_brush.active_tool):
		_show_band()
	else:
		_dab(PackedVector2Array([_pos]), 0.033)
		_show_shape(false) # Otherwise the next stamp would already sit on top of the first.
		set_process(not _brush.stamps())


func _continue_stroke(mouse: InputEventMouse) -> void:
	if _corner != Vector2.INF:
		if mouse.ctrl_pressed: # Sides of equal length.
			var dist := _pos - _corner
			var broad := maxf(absf(dist.x), absf(dist.y))
			_pos = _corner + Vector2(broad if dist.x >= 0.0 else -broad, broad if dist.y >= 0.0 else -broad)
		if _toolbar.draws_outline():
			_show_band()
			update_overlays()
		else:
			_show_patch(_brush.reverse)
		return
	if not Brush.is_line(_brush.active_tool):
		return
	_straight = mouse.ctrl_pressed or _brush.active_tool == Brush.Tool.RAMP
	if _path[-1].distance_to(_pos) > 0.2:
		_path.append(_pos)
	if mouse.ctrl_pressed and mouse.shift_pressed:
		var dist := _pos - _path[0]
		_pos = _path[0] + Vector2.from_angle(snappedf(dist.angle(), PI / 4.0)) * dist.length()
	_show_band()


## Shows the area currently being dragged out.
func _show_patch(reverse: bool) -> void:
	var half := ((_pos - _corner) * 0.5).abs().max(Vector2.ONE * 0.1)
	_terrain.show_brush((_pos + _corner) * 0.5, minf(half.x, half.y), _toolbar.is_angular(), _color_for(reverse), _toolbar.steepness_range(), half)
	update_overlays()


## Esc during an area or a tree: nothing has happened before the release, so there is nothing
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
		_brush.outline = TerrainLine.outline(_corner, _pos, _toolbar.is_angular())
		return TerrainLine.curve(_brush.outline.points, _brush.outline.corners)
	if not (_docks_at() or _brush.active_tool == Brush.Tool.RIVER) or path.size() < 2:
		return path
	var type: TerrainObjectType = _brush.type if _brush.active_tool == Brush.Tool.ROW else null
	var beginning := _connector_at(_path[0], type) if _docks_at() else null
	var end_point := _connector_at(_pos, type) if _docks_at() else null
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
		if _snaps[i]:
			layers_list[i] = _snaps[i].pose_on(_terrain)
			_brush.connector[i] = _path_of(_snaps[i])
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
	elif _corner != Vector2.INF and _toolbar.draws_outline():
		if TerrainLine.outline_fits(_corner, _pos):
			_brush.line(_line())
		else:
			_toolbar._report("Drag out a larger shape, at least 2 meters on each side.")
		_corner = Vector2.INF
	elif _corner != Vector2.INF:
		_brush.fill_up(_corner, _pos)
		_corner = Vector2.INF
		_show_brush()
	elif _brush.active_tool == Brush.Tool.TREE:
		_brush.dab(_pos)
		if not _brush.reverse:
			_toolbar.randomize_tree()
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
		_toolbar.randomize_rotation()
	_remember_action("Terrain: " + Toolbar.INFO.get(_brush.active_tool, Toolbar.INFO[_toolbar.active_tool])[0], stroke.previous, stroke.following, _update_neighbors(_brush.region))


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
	if not _toolbar.holds_borders or not _terrain.is_inside_tree():
		return []
	return _match_all_borders(_terrain, _toolbar.transition, region)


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
			if _toolbar.decal_type == null:
				_toolbar._report("First create a decal type on the left.")
				return AFTER_GUI_INPUT_STOP
			_toolbar.apply_settings(_brush, _terrain)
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
	if _brush.reverse:
		_brush.tear_off(hit.pos, _brush.radius + 0.2, _brush.decal_type)
	else:
		var way: Vector3 = hit.pos - _last_hit.pos if _last_hit else Vector3.ZERO
		var range_m := _brush.radius * 2.0 * _brush.decal_type.spacing
		if _brush.dispersion > 0.0:
			range_m = minf(range_m, maxf(_brush.dispersion * 0.3, 0.1)) # Place them closer together so that the area fills up.
		elif _last_hit.is_empty() and _brush.decal_type.follows_stroke:
			_last_hit = hit # The direction is only known once the mouse moves.
			_brush.layers_mask = previous
			return
		if _last_hit.is_empty() or way.length() >= range_m:
			if _brush.stick(hit, way):
				_last_hit = hit
			elif _brush.dispersion > 0.0:
				_last_hit = hit
	if _brush.layers_mask:
		_terrain.preview(Rect2i(), _brush.layers_mask)
	_brush.layers_mask |= previous


func _show_preview(hit: Dictionary, way := false) -> void:
	var type := _toolbar.decal_type
	if hit.is_empty() or type == null or type.images.is_empty():
		_remove_preview()
		return
	if not is_instance_valid(_preview):
		_preview = Decal.new()
		_terrain.add_child(_preview, false, Node.INTERNAL_MODE_BACK)
	if not _paints:
		_toolbar.apply_settings(_brush, _terrain)
	var a := _brush.nearest_decal
	if a.is_empty() or a.get("type") != type or a.get("basis") != _brush.radius:
		_brush.randomize_decal()
		a = _brush.nearest_decal
		a.type = type
		a.basis = _brush.radius
	TerrainWorld.Decals.set_up(_preview, type, a.image, hit.pos, hit.normal_vector, a.rotation, a.size, hit.foreign)
	_preview.modulate = Color(1.0, 0.25, 0.2, 0.7) if way else Color(_preview.modulate, _preview.modulate.a * 0.75)


func _remove_preview() -> void:
	if is_instance_valid(_preview):
		_preview.queue_free()
	_preview = null

#endregion

#region Display

func _show_brush(reverse := false, strg := false) -> void:
	if not is_instance_valid(_terrain) or _terrain.data == null:
		return
	update_overlays()
	var w := _toolbar.active_tool
	_show_shape(_pos != Vector2.INF and _toolbar.has_shape() and not _paints and not strg, reverse)
	if w != Brush.Tool.DECAL:
		_remove_preview()
	if w == Brush.Tool.TREE and _pos != Vector2.INF:
		_show_tree(_brush.reverse if _paints else reverse)
		return
	_terrain.show_object(null)
	if _pos == Vector2.INF or w in WITHOUT_BRUSH or w == Brush.Tool.DECAL:
		_terrain.show_brush(Vector2.ZERO, 0.0, false, COLOR)
		return
	if _toolbar.picks_height or w == Brush.Tool.SLOPE_TEXTURE:
		_terrain.show_brush(_pos, 0.25, false, COLOR)
		return
	if _toolbar.drags_patch():
		if _paints and _corner != Vector2.INF:
			_show_patch(_brush.reverse)
		else: # Only the spot where the first corner would go.
			_terrain.show_brush(_pos, 0.25, _toolbar.is_angular(), _color_for(reverse or _toolbar.erases()))
		return
	if strg and _toolbar.can_smooth():
		_terrain.show_brush(_pos, _toolbar.radius(), _toolbar.angular and _toolbar.has_corners(), COLOR_SMOOTH)
		return
	_terrain.show_brush(_pos, _toolbar.radius(), _toolbar.angular and _toolbar.has_corners(), _color_for(reverse or _toolbar.erases()), _toolbar.steepness_range())


## The next tree at the mouse or, for removing, a red circle around the one that will disappear.
func _show_tree(way: bool) -> void:
	if way:
		_terrain.show_object(null)
		var spot := Brush.nearest_tree(_terrain.data, _pos)
		var pos := _pos
		if spot.x >= 0:
			pos = Vector2(_terrain.data.objects[spot.x][spot.y], _terrain.data.objects[spot.x][spot.y + 1])
		_terrain.show_brush(pos, 1.0 if spot.x >= 0 else 0.25, false, COLOR_REMOVE)
		return
	_terrain.show_brush(_pos, 0.25, false, COLOR)
	_terrain.show_object(_toolbar.type, _pos, deg_to_rad(_toolbar.tree_rotation), _toolbar.tree_scale(), _toolbar.tree_model)


## Red if something disappears, for zones and areas their own color.
func _color_for(way: bool) -> Color:
	if way or _toolbar.active_tool == Brush.Tool.ERASER:
		return COLOR_REMOVE
	if _toolbar.active_tool == Brush.Tool.ZONE and _toolbar.zone:
		return _toolbar.zone.color
	if _toolbar.active_tool == Brush.Tool.AREA and _toolbar.area:
		return _toolbar.area.color
	return COLOR


## Preview of the brush shape: when raising with the stamp as a finished mountain, otherwise as a pattern on the ground.
func _show_shape(on: bool, reverse := false) -> void:
	if not on:
		_terrain.show_shape(Vector2.ZERO, 0.0, null)
		return
	var for_whom := [_toolbar.height_shape_image, _toolbar.radius()]
	if _shape_for != for_whom:
		_shape_for = for_whom
		_shape_texture = ImageTexture.create_from_image(BrushShape.for_radius(for_whom[0], for_whom[1]))
	var high := (_toolbar.active_tool == Brush.Tool.RAISE) != reverse
	_terrain.show_shape(_pos, _toolbar.radius(), _shape_texture, deg_to_rad(_toolbar.shape_rotation), _toolbar.stamp_height if high and _toolbar.stamps else 0.0,
			_terrain.data.height_at(_pos) if _toolbar.limited else INF, COLOR if high else COLOR_REMOVE)


## Height and steepness under the mouse, while shaping also the difference to the spot where the stroke began.
func _height_info() -> String:
	if not is_instance_valid(_terrain) or _terrain.data == null or _pos == Vector2.INF or _toolbar.active_tool in WITHOUT_BRUSH or _toolbar.active_tool == Brush.Tool.DECAL:
		return ""
	var here := _terrain.data.height_at(_pos)
	var text := "Height %s m     Steepness %d°" % [("%.2f" % here).replace(".", ","), roundi(_terrain.data.steepness_at(_pos))]
	if _paints and _corner != Vector2.INF:
		var dist := (_pos - _corner).abs()
		text += ("     %s %.1f × %.1f m" % ["Size" if _toolbar.draws_outline() else "Area", dist.x, dist.y]).replace(".", ",")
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
	var corner := Vector2((patch_area.size.x - bounds.x) * 0.5, patch_area.size.y - bounds.y - 18.0 * scaling)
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
		m.albedo_color = Color(COLOR, 0.45)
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


func _change_ground(ground: int, what: StringName, value: Variant) -> void:
	if not is_instance_valid(_terrain):
		return
	var a := _get_appearance()
	if a == null:
		return
	# Dragging a slider creates only one step, and the toolbar does not rebuild itself under the mouse.
	var slider := what in [&"size", &"relief"]
	var u := get_undo_redo()
	# The name states ground and property: Godot merges steps of the same name that follow each other quickly.
	u.create_action("Terrain: Adjust %s (%s)" % [a.read(ground, &"name"), what], UndoRedo.MERGE_ENDS if slider else UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(a, &"assign", ground, what, value)
	u.add_undo_method(a, &"assign", ground, what, a.read(ground, what))
	if not slider:
		_refresh_toolbar(u)
	u.commit_action()


func _set_custom_ground(type: TerrainGroundType, ground: int) -> void:
	if not is_instance_valid(_terrain):
		return
	var a := _get_appearance()
	if a == null:
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Custom ground" if type else "Terrain: Remove ground", UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(a, &"set_custom", ground, type)
	u.add_undo_method(a, &"set_custom", ground, a.custom_entry(ground))
	_refresh_toolbar(u)
	u.commit_action()


func _refresh_toolbar(u: EditorUndoRedoManager) -> void:
	u.add_do_method(_toolbar, &"show_later")
	u.add_undo_method(_toolbar, &"show_later")


func _swap_models(type: TerrainObjectType, scenes: Array[PackedScene]) -> void:
	var u := get_undo_redo()
	u.create_action("Terrain: Models of " + type.name, UndoRedo.MERGE_DISABLE, _terrain)
	for step_size: Array in [[&"add_do_method", scenes], [&"add_undo_method", type.scenes.duplicate()]]:
		u.call(step_size[0], self, &"_set_models", type, step_size[1])
	u.commit_action()


func _set_models(type: TerrainObjectType, scenes: Array[PackedScene]) -> void:
	type.scenes = scenes # Reports the change to all open maps.
	_toolbar.save(type)
	_toolbar.load_types()

#endregion

#region Spawn zones and foliage

## Changes a zone or a foliage type, saves it and makes it undoable.
func _change_custom(what_: Resource, what: StringName, value: Variant) -> void:
	var slider := what in [&"max_count", &"respawn_time", &"density", &"image_height", &"wind", &"opacity", &"arch", &"frequency", &"volume", &"crossfade"]
	var field := &"monster" if what == &"frequency" else what # The frequency is stored in the list of monsters.
	var u := get_undo_redo()
	u.create_action("Terrain: Adjust %s (%s)" % [what_.name, what], UndoRedo.MERGE_ENDS if slider else UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(self, &"_set_custom_entry", what_, field, value)
	u.add_undo_method(self, &"_set_custom_entry", what_, field, what_.get(field))
	if what == &"frequency":
		u.add_undo_method(_toolbar, &"show_later")
	if not slider and what != &"color":
		_refresh_toolbar(u)
	u.commit_action()


func _set_custom_entry(what_: Resource, what: StringName, value: Variant) -> void:
	what_.set(what, value)
	_toolbar.save(what_)
	if what == &"color":
		_show_zones()


## Deletes a zone together with everything painted with it in the open scene.
## Its file only disappears once no saved map needs it anymore. Otherwise the map could no longer be loaded.
func _delete_zone(zone: Resource) -> void:
	if not is_instance_valid(_terrain):
		return
	var scene := EditorInterface.get_edited_scene_root()
	var maps := _maps_with(zone, scene)
	var elsewhere := _other_users(zone, scene)
	if elsewhere and maps.is_empty():
		_toolbar._report("%s is still used by %s. Open it there, delete it and save." % [zone.name, ", ".join(elsewhere)])
		return
	var u := get_undo_redo()
	u.create_action("Terrain: Delete %s" % zone.name, UndoRedo.MERGE_DISABLE, _terrain)
	for t in maps:
		var is_area := zone is TerrainArea
		u.add_do_method(t, &"apply_state", t.data.without_area(zone) if is_area else t.data.without_zone(zone))
		u.add_undo_method(t, &"apply_state", t.data.read(t.data.everything(), TerrainData.Layer.AREAS if is_area else TerrainData.Layer.ZONES))
	if elsewhere.is_empty():
		u.add_do_method(self, &"_take_zone_away", zone)
		u.add_undo_method(self, &"_restore_zone", zone, ResourceLoader.get_resource_uid(zone.resource_path))
	u.commit_action()
	if elsewhere:
		_toolbar._report("%s is removed here but stays in the list. It is still used by %s. Open it there, delete it and save." % [zone.name, ", ".join(elsewhere)])


func _take_zone_away(zone: Resource) -> void:
	_toolbar.deleted.append(zone)
	_toolbar.load_types()
	_tidy_up_zones()


func _restore_zone(zone: Resource, uid: int) -> void:
	_toolbar.deleted.erase(zone)
	var file := zone.resource_path
	if not FileAccess.file_exists(file) and _toolbar.save(zone, file) and uid != ResourceUID.INVALID_ID:
		ResourceSaver.set_uid(file, uid)
		EditorInterface.get_resource_filesystem().update_file(file)
	if zone is TerrainArea:
		_toolbar.area = zone
	else:
		_toolbar.zone = zone
	_toolbar.load_types()


## Moves the files of deleted zones to the trash as soon as nothing saved refers to them anymore.
func _tidy_up_zones() -> void:
	for zone: Resource in _toolbar.deleted.duplicate():
		var file := zone.resource_path
		if not _files_with(file).is_empty():
			continue
		_toolbar.deleted.erase(zone)
		if FileAccess.file_exists(file) and OS.move_to_trash(ProjectSettings.globalize_path(file)) != OK:
			_toolbar._report("%s could not be deleted." % file, true)
		EditorInterface.get_resource_filesystem().update_file(file)


## Closed without saving: the zone still exists on the map and returns to the list.
func _scene_closed(_file: String) -> void:
	if _toolbar.deleted:
		_toolbar.deleted.clear()
		_toolbar.load_types()


func _maps_in(scene: Node) -> Array[TerrainWorld]:
	var out: Array[TerrainWorld] = []
	if scene is TerrainWorld and (scene as TerrainWorld).data:
		out.append(scene)
	for n in scene.find_children("*", "Node3D", true, false):
		if n is TerrainWorld and n.data:
			out.append(n)
	return out


func _maps_with(zone: Resource, scene: Node) -> Array[TerrainWorld]:
	return _maps_in(scene).filter(func(t: TerrainWorld) -> bool: return t.data.area_types.has(zone) if zone is TerrainArea else t.data.zone_types.has(zone))


## Names of all files outside this scene that need the zone, including those in other open scenes.
func _other_users(zone: Resource, scene: Node) -> PackedStringArray:
	var here := [scene.scene_file_path]
	for t in _maps_in(scene):
		here.append(t.data.resource_path)
	var out := PackedStringArray()
	for file in _files_with(zone.resource_path):
		if file not in here:
			out.append(file.get_file())
	for other: Node in EditorInterface.get_open_scene_roots():
		var name_ := other.scene_file_path.get_file() if other.scene_file_path else String(other.name)
		if other != scene and not out.has(name_) and _maps_with(zone, other).any(func(t: TerrainWorld) -> bool: return t.data.resource_path.is_empty() or t.data.resource_path not in here):
			out.append(name_)
	return out


## All saved scenes and resources that need this file.
## Searches the folders directly, because the editor's file system does not know freshly saved maps yet.
func _files_with(wanted: String) -> PackedStringArray:
	var uid := ResourceUID.id_to_text(ResourceLoader.get_resource_uid(wanted))
	var out := PackedStringArray()
	var open: Array[String] = ["res://"]
	while open:
		var folder: String = open.pop_back()
		if FileAccess.file_exists(folder.path_join(".gdignore")):
			continue
		for name_ in DirAccess.get_directories_at(folder):
			if not name_.begins_with("."):
				open.append(folder.path_join(name_))
		for name_ in DirAccess.get_files_at(folder):
			if name_.get_extension() in ["tscn", "scn", "tres", "res"]:
				var file := folder.path_join(name_)
				for needs in ResourceLoader.get_dependencies(file):
					var parts := needs.split("::")
					if wanted in parts or uid in parts:
						out.append(file)
						break
	return out

#endregion

#region Map connection

const EDGE_LAYERS := TerrainData.Layer.HEIGHT | TerrainData.Layer.GROUND | TerrainData.Layer.GRASS | TerrainData.Layer.WATER | TerrainData.Layer.COLOR


func _connect_side(side: TerrainData.MapSide, file: String, transition: float) -> void:
	if not is_instance_valid(_terrain):
		return
	var neighbor: TerrainData
	var lengthwise := 0
	var height := 0.0
	if file:
		neighbor = load(file) as TerrainData
		if neighbor == null or neighbor == _terrain.data:
			_toolbar._report("This is not a neighbor's map: " + file.get_file(), true)
			return
	else:
		var found := _terrain.neighbor_on(side)
		if found.is_empty():
			return
		neighbor = found.terrain.data
		lengthwise = found.lengthwise
		height = found.height
	var d := _terrain.data
	if neighbor.water:
		d.ensure_water()
	if neighbor.ground_c:
		d.ensure_custom_grounds()
	if neighbor.ground_e:
		d.ensure_more_grounds()
	var stripe := d.edge_strip(side, transition)
	var previous := d.read(stripe, EDGE_LAYERS)
	previous.connected = d.connected
	d.connect_side(side, neighbor, transition, lengthwise, height)
	var following := d.read(stripe, EDGE_LAYERS)
	following.connected = d.connected
	_terrain.refresh(stripe, EDGE_LAYERS)
	_remember_action("Terrain: Connect map", previous, following)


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
	var old := _terrain.data
	var d := TerrainData.create_new(old.size)
	var sum_total := 0.0
	for i in old.points():
		sum_total += old.heights[old._edge_point(side, i, 0)]
	d.heights.fill(sum_total / old.points())
	d.connect_side(TerrainData.opposite(side), old, transition)
	var create_new := TerrainWorld.new()
	create_new.name = "TerrainWorld"
	create_new.data = d
	for what: StringName in [&"appearance", &"player", &"grass_view_distance", &"grass_shadow", &"model_details", &"soft_transition", &"grid_size", &"ground_shader", &"only_visible", &"visibility_edge", &"visibility_camera", &"hills_occlude", &"collision_layer", &"collision_mask", &"water_blocks", &"spawn_monsters", &"area_music", &"base_music", &"base_music_volume", &"music_bus"]:
		create_new.set(what, _terrain.get(what))
	var way := TerrainData.outside(side)
	create_new.position = _terrain.position + Vector3(way.x, 0, way.y) * old.size
	var parents := _terrain.get_parent()
	var u := get_undo_redo()
	u.create_action("Terrain: New map", UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(parents, &"add_child", create_new, true)
	u.add_do_property(create_new, &"owner", root_node)
	u.add_do_reference(create_new)
	u.add_undo_method(parents, &"remove_child", create_new)
	u.commit_action()
	_toolbar.show_later()

#endregion

#region Connectors

## Can the line drawn by the chosen tool dock to a TerrainConnector?
func _docks_at() -> bool:
	var w := _toolbar.active_tool
	if w == Brush.Tool.ROAD:
		return true
	return w != Brush.Tool.TREE and Toolbar.ROWS.has(w) and _toolbar.type != null and _toolbar.type.kind == TerrainObjectType.Kind.CHAIN


## All connectors of the open scene.
func _all_connectors() -> Array[TerrainConnector]:
	var out: Array[TerrainConnector] = []
	var scene := EditorInterface.get_edited_scene_root()
	if scene and scene.is_inside_tree():
		for v in scene.get_tree().get_nodes_in_group(TerrainConnector.GROUP):
			if v is TerrainConnector and (v == scene or scene.is_ancestor_of(v)):
				out.append(v)
	return out


## The nearest suitable connector that has the position within its reach, or null. "type" null stands for a road.
func _connector_at(pos: Vector2, type: TerrainObjectType) -> TerrainConnector:
	var best_item: TerrainConnector = null
	var next := INF
	if pos == Vector2.INF:
		return null
	for v in _all_connectors():
		if not v.connects & TerrainConnector.kind_of(type) or not v.is_visible_in_tree():
			continue
		var at: Vector2 = v.pose_on(_terrain).pos
		var dist := at.distance_to(pos)
		if dist <= v.reach and dist < next and _terrain.data.is_on_map(at):
			next = dist
			best_item = v
	return best_item


## Where the line would attach to another one of the same kind, see Lines.connection_at().
func _junction_at(pos: Vector2, type: TerrainObjectType) -> Dictionary:
	if pos == Vector2.INF:
		return {}
	match _toolbar.active_tool:
		Brush.Tool.ROAD: return Lines.connection_at(_terrain.data, pos, TerrainLine.Kind.ROAD)
		Brush.Tool.RIVER: return Lines.connection_at(_terrain.data, pos, TerrainLine.Kind.RIVER)
	return Lines.connection_at(_terrain.data, pos, TerrainLine.Kind.ROW, type)


func _snap(beginning: TerrainConnector, end_point: TerrainConnector) -> void:
	_junctions = [{}, {}]
	for v in _snaps:
		if is_instance_valid(v) and v != beginning and v != end_point:
			v.lamp(false)
	_snaps = [beginning, end_point]
	for v in _snaps:
		if v:
			v.lamp(true)


## Snaps the end that is currently being dragged while editing a line.
func _snap_draft() -> void:
	var l := _terrain.data.lines[_line_index]
	var v: TerrainConnector = null
	if l.kind != TerrainLine.Kind.RIVER and not l.is_closed() and (_point == 0 or _point == _draft.size() - 1):
		v = _connector_at(_draft[_point], l.type)
	if v:
		_draft[_point] = v.pose_on(_terrain).pos
	_snap(v if _point == 0 else null, v if _point > 0 else null)
	if v == null and Lines.can_attach(l, _draft, _point):
		var a := Lines.connection_at(_terrain.data, _draft[_point], l.kind, l.type, _line_index, l.nodes_for(_draft)[_point] if l.node_ref else 0)
		if a:
			_draft[_point] = a.pos
			_junctions[0] = a
	Lines.hold_together(l, _draft, _draft_lift, _point)


## Attaches the ends of a new line to the connectors they snap to.
func _link_ends(l: TerrainLine) -> void:
	for end_point in 2:
		if _snaps[end_point]:
			var pose := _snaps[end_point].pose_on(_terrain)
			Lines.link_up(l, end_point, _path_of(_snaps[end_point]), Lines.matching_direction(l.points, end_point, pose.direction) if l.points.size() > 2 else Vector2.ZERO, pose.height)
			l.dragged = PackedVector2Array()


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
	if _paints or _grip:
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
			var plan := _next_slipped(t, moved, without_space)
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
			if t == _terrain and _line_index == plan.index:
				_line_index = e.spot
			steps.append([t, e.previous, e.following])
			if _toolbar.holds_borders:
				for s in _match_all_borders(t, _toolbar.transition, e.region):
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


## The next line of a map	_read_lines()


## The next line of a map whose connector has moved on: { index, create_new } or {}.
func _next_slipped(t: TerrainWorld, moved: Dictionary, without_space: Array) -> Dictionary:
	for index in t.data.lines.size():
		var l := t.data.lines[index]
		if l in without_space or l.connector.is_empty() or not Lines.alive(t.data, l):
			continue
		var layers_list: Array[Dictionary] = [{}, {}]
		for end_point in 2:
			var v := _find_connector(l.connector[end_point]) if l.has_connector(end_point) else null
			if v == null or not moved.has(v.get_instance_id()):
				continue
			# Only if it was really attached there before. Something else may have the same name by now.
			var hing := (moved[v.get_instance_id()] as Array).any(func(before: Transform3D) -> bool: return l.points[-end_point].distance_to(TerrainConnector.pose_of(before, t).pos) < 0.5)
			var pose := v.pose_on(t)
			if not hing or not Lines.is_slipped(l, end_point, pose):
				continue
			if t.data.is_on_map(pose.pos):
				layers_list[end_point] = pose
			else: # If the object comes back onto the map, this resumes.
				_moved[v.get_instance_id()] = moved[v.get_instance_id()]
		if layers_list[0] or layers_list[1]:
			return { index = index, create_new = Lines.redrawn(l, layers_list) }
	return {}

#endregion

#region Edit lines

func _edits_lines() -> bool:
	return _toolbar.active_tool == Brush.Tool.LINE and is_instance_valid(_terrain) and _terrain.is_inside_tree() and _terrain.data != null


## After every change, collects which lines still exist.
func _read_lines() -> void:
	if not _edits_lines():
		if _lines:
			_lines.clear()
			update_overlays()
		return
	set_process(true)
	_lines.clear()
	# Indices can drop out in the process, but the same line stays selected.
	var selected := _terrain.data.lines[_line_index] if _line_index >= 0 and _line_index < _terrain.data.lines.size() else null
	Lines.arrange_rows(_terrain.data, _terrain.length_of)
	_line_index = _terrain.data.lines.find(selected) if selected else -1
	for i in _terrain.data.lines.size():
		if Lines.alive(_terrain.data, _terrain.data.lines[i]):
			_lines.append(i)
	if not _lines.has(_line_index):
		_line_index = -1
	if _line_index < 0 or _point >= _terrain.data.lines[_line_index].points.size():
		_point = -1
	_show_line_in_toolbar()
	update_overlays()


func _show_line_in_toolbar() -> void:
	_toolbar.line = _terrain.data.lines[_line_index] if _line_index >= 0 else null
	_toolbar.line_count = _lines.size()
	_toolbar.line_point = _point
	_toolbar.lines_at_point = Lines.at_node(_terrain.data, _terrain.data.lines[_line_index].junction_of(_point)).size() if _line_index >= 0 else 0
	if not _controls_it: # Otherwise the slider would be torn away from under the mouse.
		_toolbar.show_later()


func _edit_lines(camera: Camera3D, event: InputEvent) -> int:
	var key_event := event as InputEventKey
	if key_event and _take_delete_key(key_event):
		return AFTER_GUI_INPUT_STOP
	if key_event and key_event.pressed and _toolbar.connects and key_event.keycode == KEY_ESCAPE:
		_toolbar.connects = false
		_toolbar.show_later()
		update_overlays()
		return AFTER_GUI_INPUT_STOP
	if key_event and key_event.pressed and _line_index >= 0 and key_event.keycode == KEY_ESCAPE:
		_choose_line(-1, -1)
		return AFTER_GUI_INPUT_STOP
	var mouse := event as InputEventMouse
	if mouse == null:
		return AFTER_GUI_INPUT_PASS
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed and _toolbar.connects and _line_index >= 0:
			_connect_with(_line_at(camera, click.position)[0])
		elif click.pressed:
			_grab(camera, click.position)
		else:
			_store_bytes()
		return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion:
		if _grip:
			_drag_point(camera, mouse.position, mouse.ctrl_pressed)
			return AFTER_GUI_INPUT_STOP
		var axis := _axis_at(camera, mouse.position)
		var handle := _handle_at(camera, mouse.position) if axis < 0 else -1
		var below: int = _line_at(camera, mouse.position)[0] if axis < 0 and handle < 0 else -1
		if below != _line_under_mouse or axis != _axis_under_mouse or handle != _handle_under_mouse:
			_line_under_mouse = below
			_handle_under_mouse = handle
			_axis_under_mouse = axis
			update_overlays()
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
	if _line_index < 0:
		_toolbar._report("Click a line first, then Delete removes it. To delete the whole terrain, use the scene tree.")
		return true
	var l := _terrain.data.lines[_line_index]
	var shorter := Lines.without_point(l, _point) if _point >= 0 else null
	if shorter:
		_point = -1
		_grip = {}
		_draft.clear()
		_set_line(shorter)
	elif _point < 0:
		_grip = {}
		_draft.clear()
		_set_line(null)
	else:
		_toolbar._report("A closed line needs three points. To delete the whole line, press Esc first, then click it again and press Delete." if l.is_closed() else "A line needs two points. To delete the whole line, press Esc first, then click it again and press Delete.")
	return true


func _grab(camera: Camera3D, mouse: Vector2) -> void:
	_grip = {}
	if _line_index >= 0:
		var points := _terrain.data.lines[_line_index].points
		var next := 13.0 * EditorInterface.get_editor_scale()
		var chosen := -1
		for i in points.size():
			var pos := _on_screen(camera, points[i])
			if pos.distance_to(mouse) < next:
				next = pos.distance_to(mouse)
				chosen = i
		var axis := _axis_at(camera, mouse)
		if axis >= 0 and (chosen < 0 or chosen == _point):
			var pos := _point_in_space(_point)
			var start_point := Axes.way(camera, _terrain.global_transform, pos, axis, mouse)
			if not is_nan(start_point):
				_grip = { mouse = mouse, create_new = -1, axis = axis, pos = pos, start_point = start_point, way = 0.0 }
				update_overlays()
				return
		if chosen >= 0:
			_point = chosen
			_grip = { mouse = mouse, offset = points[chosen] - _ground_below(camera, mouse), create_new = -1 }
			if _toolbar.line_point != _point:
				_show_line_in_toolbar()
			update_overlays()
			return
		var handle := _handle_at(camera, mouse)
		if handle >= 0:
			var rect := Frame.bounds(_terrain.data.lines[_line_index].path_course())
			var height := _surface(Frame.spot(_frame(camera), handle))
			var start_point := Frame.below(camera, _terrain.global_transform, height, mouse)
			if start_point != Vector2.INF:
				_choose_line(_line_index, -1) # Otherwise its axes would be in the way.
				_grip = { mouse = mouse, create_new = -1, handle = handle, rect = rect, height = height, start_point = start_point, transform = Transform2D.IDENTITY }
				return
	var hit := _line_at(camera, mouse)
	if hit[0] >= 0 and hit[0] == _line_index:
		# A new point is only added here once the user drags.
		_point = -1
		_grip = { mouse = mouse, offset = (hit[1] as Vector2) - _ground_below(camera, mouse), create_new = _spot_for(hit[1]) }
		update_overlays()
	else:
		_choose_line(hit[0], -1)


## Attaches another line to the selected one.
func _connect_with(index: int) -> void:
	if index == _line_index or index < 0:
		_toolbar._report("Click the line that should be added. Esc cancels.")
		return
	var lines := _terrain.data.lines
	if not Lines.go_together(lines[index], lines[_line_index]):
		_toolbar._report("Only two lines of the same kind can be connected, for example two rivers or two walls.")
		return
	_toolbar.connects = false
	_point = -1
	_adopt_line(Lines.connect_to(_terrain.data, _line_index, index), "Terrain: Connect lines")


func _choose_line(index: int, point: int) -> void:
	_toolbar.connects = false
	_line_index = index
	_point = point
	_grip = {}
	_draft.clear()
	_show_line_in_toolbar()
	update_overlays()


func _drag_point(camera: Camera3D, mouse: Vector2, snaps := false) -> void:
	if _draft.is_empty():
		if mouse.distance_to(_grip.mouse) < 5.0:
			return # Just a click, no drag.
		_draft = _terrain.data.lines[_line_index].points.duplicate()
		_draft_lift = _lift_per_point()
		if _grip.create_new >= 0:
			_point = _grip.create_new
			# It starts at half the height between its neighbors.
			_draft_lift.insert(_point, (_draft_lift[_point - 1] + _draft_lift[_point]) * 0.5)
			_draft.insert(_point, Vector2.ZERO)
	if _grip.has("handle"):
		_drag_frame(camera, mouse, snaps)
		return
	if _grip.has("axis"):
		_drag_at_axis(camera, mouse, snaps)
		return
	var pos := _ground_below(camera, mouse)
	if pos != Vector2.INF:
		var half := _terrain.data.size * 0.5
		_draft[_point] = (pos + _grip.offset).clamp(Vector2(-half, -half), Vector2(half, half))
		_snap_draft()
	update_overlays()


func _drag_at_axis(camera: Camera3D, mouse: Vector2, snaps: bool) -> void:
	var way := Axes.way(camera, _terrain.global_transform, _grip.pos, _grip.axis, mouse)
	if is_nan(way):
		return
	way -= _grip.start_point
	if snaps:
		way = snappedf(way, SNAP)
	var l := _terrain.data.lines[_line_index]
	var half := _terrain.data.size * 0.5
	var create_new := l.points[_point]
	match _grip.axis:
		0:
			create_new.x = clampf(create_new.x + way, -half, half)
			way = create_new.x - l.points[_point].x
		1:
			_draft_lift[_point] = clampf(l.lift_of(_point) + way, -LIFT_MAX, LIFT_MAX)
			way = _draft_lift[_point] - l.lift_of(_point)
		2:
			create_new.y = clampf(create_new.y + way, -half, half)
			way = create_new.y - l.points[_point].y
	_draft[_point] = create_new
	Lines.hold_together(l, _draft, _draft_lift, _point)
	_grip.way = way
	update_overlays()


## Moves a closed line or makes it larger or smaller, its shape stays.
func _drag_frame(camera: Camera3D, mouse: Vector2, snaps: bool) -> void:
	var here := Frame.below(camera, _terrain.global_transform, _grip.height, mouse)
	if here == Vector2.INF:
		return
	_grip.transform = Frame.transform(_grip.rect, _grip.handle, here - _grip.start_point, _terrain.data.size, snaps)
	_draft = (_grip.transform as Transform2D) * _terrain.data.lines[_line_index].points
	update_overlays()


## The frame around the selected line on the map, or an empty one if the line is not closed.
func _frame(camera: Camera3D) -> Rect2:
	if _line_index < 0 or not _terrain.data.lines[_line_index].is_closed():
		return Rect2()
	var l := _terrain.data.lines[_line_index]
	var rect := Frame.bounds(l.course_through(_draft) if _draft else l.path_course())
	if _grip.has("handle"):
		rect = (_grip.transform as Transform2D) * (_grip.rect as Rect2)
	return Frame.around(camera, _terrain.global_transform, rect, l.radius(), _surface(rect.get_center()), EditorInterface.get_editor_scale())


func _handles_on_screen(camera: Camera3D, frame: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if frame.has_area():
		for i in Frame.HANDLES.size():
			out.append(_on_screen(camera, Frame.spot(frame, i)))
	return out


func _handle_at(camera: Camera3D, mouse: Vector2) -> int:
	return Frame.hit(_handles_on_screen(camera, _frame(camera)), mouse, EditorInterface.get_editor_scale())


func _draw_frame(patch_area: Control, camera: Camera3D, scaling: float) -> void:
	var frame := _frame(camera)
	if not frame.has_area() or (_draft and not _grip.has("handle")): # Not while a single point is being dragged.
		return
	var edges: Array[PackedVector2Array] = []
	for i in 4:
		var edge := PackedVector2Array()
		for p in Brush._with_end(Brush.distribute(PackedVector2Array([Frame.spot(frame, i), Frame.spot(frame, (i + 1) % 4)]), 1.0), Frame.spot(frame, (i + 1) % 4)):
			var pos := _on_screen(camera, p)
			if pos != Vector2.INF:
				edge.append(pos)
		edges.append(edge)
	var ends := _handles_on_screen(camera, frame)
	Frame.render(patch_area, edges, ends, _grip.get("handle", _handle_under_mouse if _grip.is_empty() else -1), scaling)
	if _draft and ends[Frame.CENTER] != Vector2.INF:
		Frame.write(patch_area, ends[Frame.CENTER], Frame.description((_grip.transform as Transform2D) * (_grip.rect as Rect2)), scaling)


func _store_bytes() -> void:
	var higher: bool = _grip.get("axis", -1) == 1
	var whole: Variant = _grip.get("transform")
	_grip = {}
	if _draft.is_empty():
		return
	if whole != null:
		_draft.clear()
		if whole != Transform2D.IDENTITY:
			_set_line(Lines.reshaped(_terrain.data.lines[_line_index], whole))
		update_overlays()
		return
	var points := _draft.duplicate()
	var lift := _draft_lift.duplicate()
	_draft.clear()
	var create_new := Lines.modified(_terrain.data.lines[_line_index], points, {}, lift)
	_link_ends(create_new)
	var added := Lines.attach_ends(_terrain.data, _line_index, create_new, _point, _junctions[0]) if _junctions[0] and _point >= 0 else {}
	_snap(null, null)
	_set_line(create_new, added)
	if higher and _point >= 0 and absf(_terrain.data.lines[_line_index].lift_of(_point) - lift[_point]) > 0.05:
		_toolbar._report("In a lake or another river, that water determines the height. Next to it the point can be moved freely.")


## Lift of all points of the selected line, even if none has been moved yet.
func _lift_per_point() -> PackedFloat32Array:
	var l := _terrain.data.lines[_line_index]
	var out := PackedFloat32Array()
	for i in l.points.size():
		out.append(l.lift_of(i))
	return out


## Where a point of the selected line currently lies, including the new height while dragging.
func _point_in_space(i: int) -> Vector3:
	var pos := _draft[i] if _draft else _terrain.data.lines[_line_index].points[i]
	return Vector3(pos.x, _surface(pos) + (_draft_lift[i] - _terrain.data.lines[_line_index].lift_of(i) if _drags_height() else 0.0), pos.y)


func _drags_height() -> bool:
	return not _draft.is_empty() and _grip.get("axis", -1) == 1


## Axis of the selected point under the mouse, or -1.
func _axis_at(camera: Camera3D, mouse: Vector2) -> int:
	if _line_index < 0 or _point < 0:
		return -1
	var scaling := EditorInterface.get_editor_scale()
	var pos := _point_in_space(_point)
	if camera.is_position_behind(_terrain.to_global(pos)):
		return -1
	return Axes.hit(camera.unproject_position(_terrain.to_global(pos)), Axes.tips(camera, _terrain.global_transform, pos, _terrain.data.lines[_line_index].has_height(), scaling), mouse, scaling)


func _adjust_line(settings: Dictionary) -> void:
	if _line_index < 0 or not _edits_lines():
		return
	if settings.has(&"type"):
		settings[&"spacing"] = _terrain.length_of(settings[&"type"])
	_controls_it = not settings.has(&"type") and not settings.has(&"corners") # Only sliders would otherwise be torn away.
	_set_line(Lines.modified(_terrain.data.lines[_line_index], _terrain.data.lines[_line_index].points, settings))
	_controls_it = false


## Replaces the selected line, null deletes it.
func _set_line(create_new: TerrainLine, added := {}) -> void:
	if _line_index < 0 or not _edits_lines():
		return
	_adopt_line(Lines.change(_terrain.data, _line_index, create_new, -1, added), "Terrain: Edit line" if create_new else "Terrain: Delete line")


## Shows the result from terrain_lines.gd and makes it undoable.
func _adopt_line(e: Dictionary, name_: String) -> void:
	if e.is_empty():
		_toolbar._report("The line cannot be drawn this way; it is too short or lies outside the map.")
		_read_lines()
		return
	_terrain.refresh(e.region, e.layers_mask)
	# The index can change. Undo selects the same line again.
	var u := get_undo_redo()
	u.create_action(name_, UndoRedo.MERGE_DISABLE, _terrain)
	u.add_do_method(_terrain, &"apply_state", e.following)
	u.add_do_property(self, &"_line_index", e.spot)
	u.add_undo_method(_terrain, &"apply_state", e.previous)
	u.add_undo_property(self, &"_line_index", _line_index)
	_attach_neighbors(u, _update_neighbors(e.region))
	_line_index = e.spot
	u.commit_action(false)
	_read_lines()


## Position on the map under the mouse, or Vector2.INF.
func _ground_below(camera: Camera3D, mouse: Vector2) -> Vector2:
	var about := _terrain.global_transform.affine_inverse()
	var start := about * camera.project_ray_origin(mouse)
	var direction := (about.basis * camera.project_ray_normal(mouse)).normalized()
	var hit := _terrain.data.ray(start, direction)
	if hit == Vector3.INF:
		return Vector2.INF
	# Over water the surface counts, otherwise the point jumps sideways at the shore.
	var mirror := _terrain.data.water_at(Vector2(hit.x, hit.z))
	if mirror > hit.y and direction.y < -0.01:
		hit = start + direction * ((mirror - start.y) / direction.y)
	return Vector2(hit.x, hit.z)


## Height of ground or water, slightly above it.
func _surface(pos: Vector2) -> float:
	return maxf(_terrain.data.height_at(pos), _terrain.data.water_at(pos)) + 0.05


func _on_screen(camera: Camera3D, pos: Vector2, higher := 0.0) -> Vector2:
	var world := _terrain.to_global(Vector3(pos.x, _surface(pos) + higher, pos.y))
	return Vector2.INF if camera.is_position_behind(world) else camera.unproject_position(world)


## Nearest line under the mouse: [index or -1, position on the map]. The selected one takes precedence, otherwise the topmost.
func _line_at(camera: Camera3D, mouse: Vector2) -> Array:
	var best := [-1, Vector2.ZERO]
	var next := 10.0 * EditorInterface.get_editor_scale()
	for index in _lines:
		var path := Brush.distribute(_terrain.data.lines[index].path_course(), 1.0)
		path.append(_terrain.data.lines[index].points[-1])
		var before := Vector2.INF
		for i in path.size():
			var here := _on_screen(camera, path[i])
			if before != Vector2.INF and here != Vector2.INF:
				var at := Geometry2D.get_closest_point_to_segment(mouse, before, here)
				var dist := at.distance_to(mouse) - (3.0 if index == _line_index else 0.0)
				if dist <= next:
					next = dist
					best = [index, path[i - 1].lerp(path[i], before.distance_to(at) / maxf(before.distance_to(here), 0.01))]
			before = here
	return best


## Between which points a new one at this position belongs.
func _spot_for(pos: Vector2) -> int:
	var points := _terrain.data.lines[_line_index].points
	var path := _terrain.data.lines[_line_index].path_course()
	# Counted along the path, because in bends it runs beside the straight connection between two points.
	var here := _nearest_in(path, pos, 0)
	var dist := 0
	for i in range(1, points.size()):
		dist = _nearest_in(path, points[i], dist)
		if dist >= here:
			return i
	return points.size() - 1


static func _nearest_in(path: PackedVector2Array, pos: Vector2, of: int) -> int:
	var best_item := of
	for i in range(of, path.size()):
		if path[i].distance_squared_to(pos) < path[best_item].distance_squared_to(pos):
			best_item = i
	return best_item


func _forward_3d_draw_over_viewport(patch_area: Control) -> void:
	if not _edits_lines():
		_draw_height_info(patch_area)
		_draw_junctions(patch_area)
		return
	var camera := _camera_from(patch_area)
	if camera == null:
		return
	var scaling := EditorInterface.get_editor_scale()
	for index in _lines:
		var l := _terrain.data.lines[index]
		var color: Color = LINE_COLORS[l.kind]
		if index != _line_index:
			_draw_course(patch_area, camera, l.path_course(), Color(color, 1.0 if index == _line_under_mouse else 0.65), (4.0 if index == _line_under_mouse else 2.0) * scaling)
	if _line_index < 0:
		return
	if _toolbar.connects and _lines.has(_line_under_mouse) and _line_under_mouse != _line_index and Lines.go_together(_terrain.data.lines[_line_under_mouse], _terrain.data.lines[_line_index]):
		# Show in advance what it will become.
		_draw_course(patch_area, camera, Lines.linked(_terrain.data.lines[_line_index], _terrain.data.lines[_line_under_mouse]).path_course(), Color(0.55, 1.0, 0.5), 6.0 * scaling)
	var l := _terrain.data.lines[_line_index]
	var points := _draft if _draft else l.points
	var path := l.course_through(_draft) if _draft and _draft != l.points else l.path_course()
	if _grip.has("handle"):
		path = (_grip.transform as Transform2D) * l.path_course()
	if _draft and (_snaps[0] or _snaps[1]):
		var planned := Lines.modified(l, _draft, {})
		_link_ends(planned)
		path = planned.path_course()
	if _draft and l.node_ref: # What moves along at a junction.
		var planned := Lines.modified(l, _draft, {}, _draft_lift)
		var with := Lines.pulled_along(_terrain.data, _terrain.data.lines, _line_index, planned)
		for index: int in with:
			if index != _line_index:
				_draw_course(patch_area, camera, with[index].path_course(), Color(1, 1, 1, 0.6), 2.5 * scaling)
	for side: float in [-1.0, 1.0]:
		_draw_course(patch_area, camera, Brush._displace(path, l.radius() * side), Color(LINE_COLORS[l.kind], 0.6), 1.5 * scaling)
	if _drags_height():
		_draw_course(patch_area, camera, path, Color(1, 1, 1, 0.35), 2.0 * scaling)
		_paint_raised(patch_area, camera, path, l, scaling)
	else:
		_draw_course(patch_area, camera, path, Color.WHITE, 3.5 * scaling)
	_draw_frame(patch_area, camera, scaling)
	if _point >= 0:
		_draw_axes(patch_area, camera, l, scaling)
	for i in points.size() - int(l.is_closed()): # There the last one lies on the first.
		var pos := _on_screen(camera, points[i], _point_in_space(i).y - _surface(points[i]))
		if pos != Vector2.INF:
			patch_area.draw_circle(pos, 8.0 * scaling, Color(0.1, 0.1, 0.1, 0.8))
			patch_area.draw_circle(pos, 6.0 * scaling, Color(1.0, 0.82, 0.3) if i == _point or (i == 0 and l.is_closed() and _point == points.size() - 1) else LINE_COLORS[l.kind])
			if points.size() == l.points.size() and l.junction_of(i):
				patch_area.draw_arc(pos, 9.5 * scaling, 0.0, TAU, 24, JUNCTION, 2.0 * scaling, true)
	_draw_junctions(patch_area)


## Green circle where the drawn line snaps to another one.
func _draw_junctions(patch_area: Control) -> void:
	var camera := _camera_from(patch_area)
	if camera == null or not is_instance_valid(_terrain) or _terrain.data == null:
		return
	var scaling := EditorInterface.get_editor_scale()
	for k in _junctions:
		var pos := _on_screen(camera, k.pos) if k else Vector2.INF
		if pos != Vector2.INF:
			patch_area.draw_circle(pos, 9.0 * scaling, Color(0.1, 0.1, 0.1, 0.7))
			patch_area.draw_circle(pos, 6.5 * scaling, JUNCTION)


## Where the line will go when a point is being raised or lowered.
func _paint_raised(patch_area: Control, camera: Camera3D, path: PackedVector2Array, l: TerrainLine, scaling: float) -> void:
	var fine := Brush._with_end(Brush.distribute(path, 0.75), path[-1])
	var higher := TerrainLine.lift_along(fine, _draft, _draft_lift)
	var so_far := TerrainLine.lift_along(fine, _draft, l.lift)
	var before := Vector2.INF
	for i in fine.size():
		var here := _on_screen(camera, fine[i], (higher[i] if higher else 0.0) - (so_far[i] if so_far else 0.0))
		if before != Vector2.INF and here != Vector2.INF:
			patch_area.draw_line(before, here, Color.WHITE, 3.5 * scaling, true)
		before = here


func _draw_axes(patch_area: Control, camera: Camera3D, l: TerrainLine, scaling: float) -> void:
	var pos := _point_in_space(_point)
	var world := _terrain.to_global(pos)
	if camera.is_position_behind(world):
		return
	var center := camera.unproject_position(world)
	var active: int = _grip.get("axis", _axis_under_mouse if _grip.is_empty() else -1)
	Axes.render(patch_area, center, Axes.tips(camera, _terrain.global_transform, pos, l.has_height(), scaling), active, scaling)
	if not _draft or not _grip.has("axis"):
		return
	var value: float = [pos.x, pos.y - 0.05, pos.z][_grip.axis]
	var text := "%s %.2f m  (%+.2f)" % [Axes.NAMES[_grip.axis], value, _grip.way]
	var font := patch_area.get_theme_default_font()
	# Below the axes so that no arrow runs through the number.
	var slot := center + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * scaling)).x * 0.5, (Axes.LENGTH_M + 35.0) * scaling)
	patch_area.draw_string_outline(font, slot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * scaling), int(5 * scaling), Color(0, 0, 0, 0.75))
	patch_area.draw_string(font, slot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * scaling), Color.WHITE)


func _draw_course(patch_area: Control, camera: Camera3D, path: PackedVector2Array, color: Color, width: float) -> void:
	var piece := PackedVector2Array()
	for p in Brush.distribute(path, 0.75) + PackedVector2Array([path[-1]]):
		var pos := _on_screen(camera, p)
		if pos == Vector2.INF:
			if piece.size() > 1:
				patch_area.draw_polyline(piece, color, width, true)
			piece.clear()
		else:
			piece.append(pos)
	if piece.size() > 1:
		patch_area.draw_polyline(piece, color, width, true)

#endregion

#region Slopes

## Finds the slopes again as soon as the ground has changed. The chosen one stays chosen as long as it exists.
func _read_slopes() -> void:
	if _toolbar.active_tool != Brush.Tool.SLOPE_TEXTURE or not is_instance_valid(_terrain) or _terrain.data == null:
		return
	var d := _terrain.data
	var angle := _terrain.appearance.rock_from_angle if _terrain.appearance else 45.0
	var state := [d.get_instance_id(), angle, hash(d.heights), hash(d.ground_a), hash(d.slope_kind)]
	if _toolbar.slopes == null or state != _slope_state:
		var was_before := _toolbar.slopes.list[_toolbar.slope_index].spot as Vector2 if _toolbar.slopes and _toolbar.slope_index >= 0 else Vector2.INF
		_toolbar.slopes = Slopes.new(d, angle)
		_slope_state = state
		_toolbar.slope_index = _toolbar.slopes.at(was_before) if was_before != Vector2.INF else -1
	_show_zones()
	_toolbar.show_later()


func _choose_slope(index: int) -> void:
	_toolbar.slope_index = index
	_show_zones()
	_toolbar.show_later()


func _choose_slope_with_mouse(click: InputEventMouseButton) -> int:
	_show_brush()
	if click == null or click.button_index != MOUSE_BUTTON_LEFT or _pos == Vector2.INF or _toolbar.slopes == null:
		return AFTER_GUI_INPUT_PASS
	if click.pressed:
		_choose_slope(_toolbar.slopes.at(_pos))
	return AFTER_GUI_INPUT_STOP


func _set_slope_texture(kind: int) -> void:
	if not is_instance_valid(_terrain) or _toolbar.slopes == null:
		return
	var e := _toolbar.slopes.assign(_terrain.data, _toolbar.slope_index, kind)
	if e.is_empty():
		return
	_slope_state[-1] = hash(_terrain.data.slope_kind) # The slopes themselves are still the same.
	_terrain.refresh(e.region, e.layers_mask)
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
	_tablet.custom_shapes = func() -> Dictionary: return _toolbar.custom_shapes()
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


## Several maps and moved objects at once are a single step.
func _adopt_from_tablet(list: Array[Dictionary], objects: Array[Dictionary]) -> void:
	var u := get_undo_redo()
	u.create_action("Terrain: Changes from tablet", UndoRedo.MERGE_DISABLE, list[0].terrain if list else objects[0].node_ref)
	_attach_neighbors(u, list)
	for o in objects:
		u.add_do_property(o.node_ref, &"transform", o.following)
		u.add_undo_property(o.node_ref, &"transform", o.previous)
	if list.any(func(e: Dictionary) -> bool: return e.terrain == _terrain):
		u.add_do_method(_toolbar, &"show_terrain", _terrain)
		u.add_undo_method(_toolbar, &"show_terrain", _terrain)
	u.commit_action()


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
