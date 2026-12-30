@tool
extends Control
## The toolbar over the 3D view: a narrow rail with the tools, a strip with what is needed all the time, and what opens above it. Its
## contents come from terrain_options.gd, web/shell.html draws the same in the browser and in the app. This file also takes care of
## what only exists in Godot: file dialogs, saving types, custom assets and updates.

signal copy_requested

const Options := preload("terrain_options.gd")
const Tools := preload("terrain_tools.gd")
const Import := preload("terrain_import.gd")
const Preview := preload("terrain_preview.gd")
const Updater := preload("updater.gd")
## Which files the dialog offers: kind -> [patterns, description].
const FILES := {
	"models": ["*.tscn, *.scn, *.glb, *.gltf", "Scenes and models"],
	"images": ["*.png, *.webp, *.tga, *.svg", "Images"],
	"texture": ["*.png, *.jpg, *.jpeg, *.webp, *.tga, *.bmp, *.tres", "Textures"],
	"shape": ["*.exr, *.png, *.jpg, *.jpeg, *.webp, *.tga, *.bmp, *.hdr", "Images"],
	"map": ["*.res", "Maps"],
}
# The same look as on the tablet, whatever theme the editor has: the bar lies on the map.
const DARK := Color(0.11, 0.125, 0.141, 0.96)
const RIM := Color(1, 1, 1, 0.14)
const QUIET := Color(1, 1, 1, 0.07)
const GREEN := Color("#3d6b2a")
const TEXT := Color("#eef1f3")
const MUTED := Color("#b6c0c6")
const GAP := 8.0
const BUTTON := 40.0 ## Edge length of the buttons in rail and strip.
const ROWS := 4 ## More rows of tiles than this scroll.
const TOP := 44.0 ## Godot's own button for the view is up there.

var options := Options.new()

var _rail: PanelContainer
var _strip: PanelContainer
var _tools: PanelContainer ## The tools of a group, next to the rail.
var _pick: PanelContainer ## What to paint.
var _panel: PanelContainer ## All other settings.
var _menu: PanelContainer ## Map, custom assets and updates.
var _map_box: VBoxContainer
var _help: Label
var _group_buttons := {} ## First tool of a button -> its place in the rail, for the tools next to it.
var _shown := {} ## ID -> what value_set() and hint_set() change.
var _tiles := {} ## ID of a choice with more than ROWS rows -> its ScrollContainer.
var _is_rebuilding := false ## Half-typed numbers no longer count while the controls are rebuilt.
var _is_waiting := false ## They are going to be drawn again at the end of this frame.
var _pictures := {} ## Key from "options.images" or name of an icon -> texture.
var _dialog: EditorFileDialog
var _after_choice: Callable ## Receives the files chosen in the dialog.
var _copy: Button
var _update: Updater
var _import := Import.new()
var _assets: VBoxContainer ## Reports new files and errors from the asset folder, otherwise hidden.
var _assets_open := false
var _assets_time := 0 ## When the cfg was last modified.
var _assets_reported := ["", ""] ## Errors and new files that have already been reported.


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE # Only its parts catch the mouse, everything else belongs to the map.
	options.own = _own_copy
	options.store = _store
	options.save = func(what: Resource, _property: Variant) -> void:
		if not what is TerrainAppearance: # It is saved with the scene.
			save(what)
	options.changed.connect(show_later)
	options.value_set.connect(func(id: String, value: Variant) -> void:
		if _shown.get(id) is Range:
			_shown[id].value = value)
	options.hint_set.connect(func(id: String, text: String, warns: bool) -> void:
		if _shown.get(id) is Label:
			_show_hint(_shown[id], text, warns))
	options.files_needed.connect(choose_files)
	options.reported.connect(_report)


func _ready() -> void:
	theme = _build_theme()
	_rail = _new_box(VBoxContainer.new())
	_strip = _new_box(HBoxContainer.new())
	_tools = _new_box(VBoxContainer.new())
	_pick = _new_box(VBoxContainer.new())
	_panel = _new_box(VBoxContainer.new())
	_menu = _new_box(VBoxContainer.new())
	resized.connect(_arrange_later)

	var menu := _inside(_menu)
	_assets = VBoxContainer.new()
	_assets.visible = false
	menu.add_child(_assets)
	_map_box = VBoxContainer.new()
	menu.add_child(_map_box)
	_copy = Button.new()
	_copy.text = "Create own copy"
	_copy.tooltip_text = "This map is also used in another scene. The copy separates the two."
	_copy.pressed.connect(copy_requested.emit)
	menu.add_child(_copy)
	var assets := Button.new()
	assets.text = "Custom assets …"
	assets.tooltip_text = "Opens %s.\nIt lists which of your files becomes which type. If it does not exist, it is created with short instructions." % _import.cfg_path()
	assets.pressed.connect(_open_assets)
	menu.add_child(assets)
	_update = Updater.new()
	add_child(_update)
	var searching := Button.new()
	searching.text = _update.button_text()
	searching.tooltip_text = "Asks GitHub for a new version. This only happens when you click here."
	searching.pressed.connect(_update.start_up)
	_update.status.connect(func(text: String, busy: bool) -> void:
		searching.text = text
		searching.disabled = busy)
	menu.add_child(searching)

	_dialog = EditorFileDialog.new()
	_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_dialog.files_selected.connect(func(paths: PackedStringArray) -> void: _after_choice.call(paths))
	_dialog.file_selected.connect(func(path: String) -> void: _after_choice.call(PackedStringArray([path])))
	add_child(_dialog)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(options.load_types)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(_check_assets_later)
	EditorInterface.get_resource_filesystem().resources_reimported.connect(_models_reimported)
	# Godot does not report changes to the cfg reliably, especially not those made by other programs.
	var clock := Timer.new()
	clock.wait_time = 1.5
	clock.autostart = true
	clock.timeout.connect(func() -> void:
		var path := _import.cfg_path()
		if (FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0) != _assets_time:
			_check_assets_later())
	add_child(clock)
	_check_assets_later()
	options.load_types()
	show_controls()


func show_terrain(terrain: TerrainWorld) -> void:
	if is_instance_valid(options.terrain) and options.terrain.grid_changed.is_connected(show_later):
		options.terrain.grid_changed.disconnect(show_later)
		options.terrain.ground_shader_changed.disconnect(show_later)
	options.terrain = terrain
	terrain.grid_changed.connect(show_later) # The inspector and undo can change both too.
	terrain.ground_shader_changed.connect(show_later)
	_copy.visible = terrain.is_shared()
	show_controls()


## Draws the controls again as soon as the button being pressed is done.
func show_later() -> void:
	if not _is_waiting:
		_is_waiting = true
		show_controls.call_deferred()


#region Look

static func _flat(color: Color, radius: float, margin: float, rim := Color.TRANSPARENT) -> StyleBoxFlat:
	var scaling := EditorInterface.get_editor_scale()
	var out := StyleBoxFlat.new()
	out.bg_color = color
	out.set_corner_radius_all(int(radius * scaling))
	out.set_content_margin_all(margin * scaling)
	if rim.a > 0.0:
		out.border_color = rim
		out.set_border_width_all(maxi(1, int(scaling)))
	return out


static func _build_theme() -> Theme:
	var t := Theme.new()
	t.set_stylebox(&"panel", &"PanelContainer", _flat(DARK, 12, 4, RIM))
	for kind: StringName in [&"Button", &"OptionButton", &"ColorPickerButton"]:
		t.set_stylebox(&"normal", kind, _flat(QUIET, 8, 6))
		t.set_stylebox(&"hover", kind, _flat(Color(1, 1, 1, 0.15), 8, 6))
		t.set_stylebox(&"pressed", kind, _flat(GREEN, 8, 6))
		t.set_stylebox(&"hover_pressed", kind, _flat(GREEN.lightened(0.12), 8, 6))
		t.set_stylebox(&"disabled", kind, _flat(Color(1, 1, 1, 0.03), 8, 6))
		t.set_stylebox(&"focus", kind, StyleBoxEmpty.new())
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
		t.set_stylebox(state, &"CheckBox", _flat(Color.TRANSPARENT, 0, 4))
	t.set_type_variation(&"RailButton", &"Button")
	t.set_stylebox(&"normal", &"RailButton", _flat(Color.TRANSPARENT, 8, 5))
	t.set_stylebox(&"focus", &"LineEdit", _flat(Color(0, 0, 0, 0.35), 6, 3, Color("#7ac74f")))
	t.set_stylebox(&"normal", &"LineEdit", _flat(Color.TRANSPARENT, 6, 3))
	for kind: StringName in [&"Button", &"OptionButton", &"CheckBox"]:
		for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
			t.set_color(state, kind, TEXT)
		for state: StringName in [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color", &"icon_hover_pressed_color", &"icon_focus_color"]:
			t.set_color(state, kind, Color.WHITE) # The icons are colorful.
		t.set_color(&"font_disabled_color", kind, Color(TEXT, 0.4))
	t.set_color(&"font_color", &"Label", TEXT)
	t.set_color(&"font_color", &"LineEdit", TEXT)
	return t


## A dark panel that scrolls what does not fit.
func _new_box(content: BoxContainer) -> PanelContainer:
	var out := PanelContainer.new()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if content is HBoxContainer else ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if content is HBoxContainer else ScrollContainer.SCROLL_MODE_AUTO
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	content.size_flags_vertical = SIZE_EXPAND_FILL
	content.minimum_size_changed.connect(_arrange_later)
	scroll.add_child(content)
	out.add_child(scroll)
	add_child(out)
	return out


static func _inside(box: PanelContainer) -> BoxContainer:
	return box.get_child(0).get_child(0)


func _symbol(name_: String) -> Texture2D:
	var image := Image.new() # Read directly: on the very first start the icons have not been imported yet.
	var svg := FileAccess.get_file_as_string("res://addons/terrain_editor/icons/%s.svg" % name_)
	return ImageTexture.create_from_image(image) if image.load_svg_from_string(svg, EditorInterface.get_editor_scale()) == OK else null


func _arrange_later() -> void:
	_arrange.call_deferred()


## Gives every part its place. They are only as large as their contents, and never larger than the view.
func _arrange() -> void:
	var scaling := EditorInterface.get_editor_scale()
	var gap := GAP * scaling
	var top := TOP * scaling
	var place := func(box: PanelContainer, width: float, most: Vector2) -> Vector2:
		var inside := _inside(box)
		var wanted := inside.get_combined_minimum_size()
		var bar := 10.0 * scaling if wanted.y > most.y and not inside is HBoxContainer else 0.0
		(box.get_child(0) as Control).custom_minimum_size = Vector2(minf(maxf(wanted.x, width) + bar, most.x), minf(wanted.y, most.y)).max(Vector2.ONE)
		box.size = Vector2.ZERO # Shrinks to its smallest size.
		return box.get_combined_minimum_size()
	var rail: Vector2 = place.call(_rail, 0.0, Vector2(INF, size.y - top - gap * 2.0))
	_rail.position = Vector2(gap, top)
	var left := gap * 2.0 + rail.x
	var strip: Vector2 = place.call(_strip, 0.0, Vector2(maxf(size.x - left - gap * 2.0, 1.0), INF))
	_strip.position = Vector2(left + maxf((size.x - left - gap - strip.x) * 0.5, 0.0), size.y - gap - strip.y)
	var above := _strip.position.y - gap if _strip.visible else size.y - gap
	var most := Vector2(maxf(size.x - left - gap * 2.0, 1.0), maxf(above - top - gap, 1.0))
	for tiles: ScrollContainer in _tiles.values():
		var grid := tiles.get_child(0) as GridContainer
		var rows := range(ROWS).map(func(row: int) -> float:
			return grid.get_children().slice(row * grid.columns, (row + 1) * grid.columns).map(func(k: Control) -> float: return k.get_combined_minimum_size().y).max())
		var height: float = rows.reduce(func(sum: float, row: float) -> float: return sum + row) + grid.get_theme_constant(&"v_separation") * (ROWS - 1)
		if _inside(_pick).is_ancestor_of(tiles): # In a low window fewer rows, instead of scrolling twice.
			var others := _inside(_pick).get_combined_minimum_size().y - tiles.get_combined_minimum_size().y
			height = clampf(most.y - others, rows[0], height)
		tiles.custom_minimum_size.y = height
	var next: Vector2 = place.call(_tools, 150.0 * scaling, most)
	var beside: Control = _group_buttons.get("here")
	_tools.position = Vector2(left, clampf(top + (beside.position.y if is_instance_valid(beside) else 0.0), top, maxf(size.y - gap - next.y, top)))
	next = place.call(_menu, 250.0 * scaling, Vector2(most.x, size.y - top - gap * 2.0))
	_menu.position = Vector2(left, maxf(_rail.position.y + rail.y - next.y, top))
	next = place.call(_pick, 336.0 * scaling, most)
	_pick.position = Vector2(clampf(_strip.position.x, left, maxf(size.x - gap - next.x, left)), above - next.y)
	next = place.call(_panel, 270.0 * scaling, most)
	_panel.position = Vector2(size.x - gap - next.x, above - next.y)

#endregion

#region Controls

func show_controls() -> void:
	_is_waiting = false
	if _rail == null:
		return
	_is_rebuilding = true
	var scrolled := {}
	for id: String in _tiles:
		scrolled[id] = [_tiles[id].get_child(0).get_child_count(), _tiles[id].scroll_vertical]
	_tiles.clear()
	for box: Control in [_inside(_rail), _inside(_strip), _inside(_tools), _inside(_pick), _inside(_panel), _map_box]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_is_rebuilding = false
	_shown.clear()
	options.shader = options.terrain.ground_shader if is_instance_valid(options.terrain) else 0
	var view := options.view()
	_show_rail(view)
	_show_strip(view)
	for c: Dictionary in view.pick:
		_inside(_pick).add_child(_control_for(c, "pick"))
	var head := HBoxContainer.new()
	var title := _caption(view.heading)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	var close := _rail_button(get_theme_icon(&"Close", &"EditorIcons"), "Close the settings", false)
	close.custom_minimum_size *= 0.7
	close.pressed.connect(func() -> void: options.act("panel"))
	head.add_child(close)
	_inside(_panel).add_child(head)
	_help = Label.new()
	_help.text = view.help
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.add_theme_color_override(&"font_color", MUTED)
	_inside(_panel).add_child(_help)
	for c: Dictionary in view.panel:
		_inside(_panel).add_child(_control_for(c, "panel"))
	for c: Dictionary in view.menu:
		_map_box.add_child(_control_for(c, "panel"))
	for id: String in _tiles:
		if scrolled.get(id, [0])[0] == _tiles[id].get_child(0).get_child_count():
			_tiles[id].get_v_scroll_bar().max_value = INF # It only learns its length when it is laid out.
			_tiles[id].scroll_vertical = scrolled[id][1]
	_tools.visible = view.open == "tools"
	_pick.visible = view.open == "pick" and not view.pick.is_empty()
	_menu.visible = view.open == "menu"
	_panel.visible = view.shows_panel
	for key: String in _pictures.keys():
		if key.is_valid_int() and not options.images.has(key): # The others are icons.
			_pictures.erase(key)
	_arrange_later()


func _show_rail(view: Dictionary) -> void:
	var rail := _inside(_rail)
	_group_buttons.clear()
	for g: Dictionary in view.groups:
		var k := _rail_button(_picture_of(g), g.name, g.on)
		k.pressed.connect(func() -> void: options.act("group", g.first))
		k.draw.connect(func() -> void: # Small corner: there is more behind it.
			var e := k.size - Vector2.ONE * 5.0 * EditorInterface.get_editor_scale()
			var s := 5.0 * EditorInterface.get_editor_scale()
			k.draw_colored_polygon(PackedVector2Array([e, e - Vector2(s, 0), e - Vector2(0, s)]), MUTED))
		rail.add_child(k)
		if g.on:
			_group_buttons.here = k
			for tool: Dictionary in g.tools:
				var b := Button.new()
				b.theme_type_variation = &"RailButton"
				b.text = tool.name
				b.icon = _picture_of(tool)
				b.tooltip_text = tool.tip
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.add_theme_constant_override(&"icon_max_width", int(24 * EditorInterface.get_editor_scale()))
				b.custom_minimum_size.y = 36 * EditorInterface.get_editor_scale()
				_press(b, tool.on)
				b.pressed.connect(func() -> void: options.act("button", tool.first))
				_inside(_tools).add_child(b)
	rail.add_child(HSeparator.new())
	var news: bool = _import.newly_found.size() > 0 or _import.error.size() > 0
	var menu := _rail_button(_picture_of({ icon = "menu" }), "Map, custom assets and updates" + ("\nThere are new files or errors." if news else ""), view.open == "menu")
	if news:
		menu.add_theme_stylebox_override(&"normal", _flat(Color("#8a6116"), 8, 5))
	menu.pressed.connect(func() -> void: options.act("open", "menu"))
	rail.add_child(menu)


func _show_strip(view: Dictionary) -> void:
	var strip := _inside(_strip)
	if view.pick:
		var k := _rail_button(_picture_of(view.picked) if view.picked else null, "What to paint: %s" % view.picked.get("text", "please choose"), view.open == "pick")
		k.theme_type_variation = &"Button"
		k.text = "▴"
		k.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		k.custom_minimum_size.x = 60 * EditorInterface.get_editor_scale()
		k.add_theme_constant_override(&"icon_max_width", int(32 * EditorInterface.get_editor_scale()))
		k.pressed.connect(func() -> void: options.act("open", "pick"))
		strip.add_child(k)
	for c: Dictionary in view.strip:
		strip.add_child(_control_for(c, "strip"))
	var more := _rail_button(_picture_of({ icon = "settings" }), "All other settings", view.shows_panel)
	more.theme_type_variation = &"Button"
	more.pressed.connect(func() -> void: options.act("panel"))
	strip.add_child(more)


func _rail_button(icon: Texture2D, tip: String, on: bool) -> Button:
	var k := Button.new()
	k.theme_type_variation = &"RailButton"
	k.icon = icon
	k.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	k.expand_icon = false
	k.tooltip_text = tip
	k.custom_minimum_size = Vector2.ONE * BUTTON * EditorInterface.get_editor_scale()
	k.add_theme_constant_override(&"icon_max_width", int(26 * EditorInterface.get_editor_scale()))
	_press(k, on)
	return k


## Shows a button as chosen. The focus stays in the 3D view, so its keys keep working.
static func _press(k: Button, on: bool) -> void:
	k.toggle_mode = true
	k.button_pressed = on
	k.focus_mode = FOCUS_NONE


## "place": strip, pick or panel.
func _control_for(c: Dictionary, place: String) -> Control:
	var content: Control
	match c.t:
		"heading": content = _caption(c.text)
		"hint":
			content = Label.new()
			content.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_show_hint(content, c.text, c.warns)
		"slider": content = _slider_for(c, place == "strip")
		"check" when place == "strip": content = _button_for(c)
		"check":
			content = CheckBox.new()
			content.text = c.text
			content.button_pressed = c.on
			content.focus_mode = FOCUS_NONE
			content.toggled.connect(func(on: bool) -> void: options.act(c.id, on))
		"choice": content = _choice_for(c, place)
		"select":
			content = OptionButton.new()
			content.fit_to_longest_item = false
			content.clip_text = true
			content.focus_mode = FOCUS_NONE
			if place == "strip":
				content.custom_minimum_size = Vector2(190, BUTTON) * EditorInterface.get_editor_scale()
			for item: Dictionary in c.items:
				content.add_item(item.text)
			content.select(c.items.find_custom(func(item: Dictionary) -> bool: return item.value == c.value))
			content.item_selected.connect(func(i: int) -> void: options.act(c.id, c.items[i].value))
		"button": content = _button_for(c)
		"name":
			content = LineEdit.new()
			content.text = c.value
			content.add_theme_stylebox_override(&"normal", _flat(Color(0, 0, 0, 0.3), 6, 5))
			var finished := func(_text := "") -> void:
				var text: String = content.text.strip_edges()
				if text and text != c.value and not _is_rebuilding:
					options.act(c.id, text)
			content.text_submitted.connect(finished)
			content.focus_exited.connect(finished)
		"color":
			content = ColorPickerButton.new()
			content.color = c.value
			content.edit_alpha = false
			content.custom_minimum_size.y = 28 * EditorInterface.get_editor_scale()
			content.color_changed.connect(func(color: Color) -> void: options.act(c.id, color, true))
	if c.get("tip", ""):
		content.tooltip_text = c.tip
	if c.t in ["button", "check", "select"]:
		content.disabled = c.get("off", false)
	if c.id and not _shown.has(c.id):
		_shown[c.id] = content.get_meta(&"slider") if c.t == "slider" else content
	if place == "strip":
		return content
	var label: String = c.get("label", "") if c.t == "button" else c.text if c.t in ["slider", "choice", "select", "name", "color"] else ""
	if c.has("remove"):
		var row := HBoxContainer.new()
		content.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(content)
		row.add_child(_small_button(c.remove))
		content = row
	if label and c.t == "choice" and place == "pick":
		var titled := VBoxContainer.new()
		titled.add_child(_caption(label))
		titled.add_child(content)
		return titled
	return _labeled_row(label, content) if label else content


func _show_hint(l: Label, text: String, warns: bool) -> void:
	l.text = text
	l.visible = not text.is_empty()
	l.modulate = Color(1.0, 0.8, 0.4) if warns else MUTED


func _picture_of(item: Dictionary) -> Texture2D:
	if item.get("icon", ""):
		if not _pictures.has(item.icon):
			_pictures[item.icon] = _symbol(item.icon)
		return _pictures[item.icon]
	var key: String = item.get("image", "")
	if key and not _pictures.has(key):
		_pictures[key] = ImageTexture.create_from_image(options.images[key])
	return _pictures.get(key)


func _button_for(c: Dictionary) -> Button:
	var k := Button.new()
	k.text = c.text
	k.clip_text = c.has("label") or c.has("remove") # File names can be long.
	k.icon = _picture_of(c)
	k.focus_mode = FOCUS_NONE
	k.add_theme_constant_override(&"icon_max_width", int(20 * EditorInterface.get_editor_scale()))
	if c.has("on"):
		_press(k, c.on)
		if c.id == "reverse":
			k.add_theme_stylebox_override(&"pressed", _flat(Color("#8a3b34"), 8, 6))
			k.add_theme_stylebox_override(&"hover_pressed", _flat(Color("#9c463e"), 8, 6))
		k.toggled.connect(func(on: bool) -> void: options.act(c.id, on))
	elif c.has("files"):
		k.pressed.connect(choose_files.bind(c))
	else:
		k.pressed.connect(func() -> void: options.act(c.id))
	return k


func _small_button(id: String) -> Button:
	var k := Button.new()
	k.icon = get_theme_icon(&"Remove", &"EditorIcons")
	k.tooltip_text = "Remove"
	k.focus_mode = FOCUS_NONE
	k.pressed.connect(func() -> void: options.act(id))
	return k


## Buttons side by side. With images they become tiles.
func _choice_for(c: Dictionary, place: String) -> Container:
	var scaling := EditorInterface.get_editor_scale()
	var small: bool = c.get("small", false)
	var with_image: bool = c.items.any(func(item: Dictionary) -> bool: return item.get("image", "") or item.get("icon", ""))
	var grid := GridContainer.new()
	grid.columns = 7 if small else 4 if with_image and place == "pick" else 3 if with_image else c.items.size() if place == "strip" or c.items.size() < 4 else 4 if place == "pick" else 2
	grid.add_theme_constant_override(&"h_separation", int(3 * scaling))
	grid.add_theme_constant_override(&"v_separation", int(3 * scaling))
	for item: Dictionary in c.items:
		var k := Button.new()
		k.tooltip_text = item.get("tip", "") if item.get("tip", "") else item.text
		_press(k, item.value in c.value if c.get("several", false) else item.value == c.value)
		k.pressed.connect(func() -> void: options.act(c.id, item.value))
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		if with_image:
			k.theme_type_variation = &"RailButton"
			k.icon = _picture_of(item)
			k.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			k.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER if small else VERTICAL_ALIGNMENT_TOP
			k.add_theme_constant_override(&"icon_max_width", int((34 if small else 46) * scaling))
			k.custom_minimum_size = Vector2(44, 44) * scaling if small else Vector2(78, 82) * scaling
			if not small:
				k.text = item.text
				k.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				k.add_theme_font_size_override(&"font_size", int(get_theme_font_size(&"main_size", &"EditorFonts") * 0.78))
				k.add_theme_constant_override(&"line_spacing", 0)
		else:
			k.text = item.text
			if place == "strip":
				k.custom_minimum_size.y = BUTTON * scaling
		grid.add_child(k)
	if not with_image or place == "strip" or c.items.size() <= grid.columns * ROWS:
		return grid
	var tiles := ScrollContainer.new()
	tiles.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.minimum_size_changed.connect(_arrange_later)
	tiles.add_child(grid)
	_tiles[c.id] = tiles
	return tiles


## In the strip the name and the value stand above the slider, which saves width.
func _slider_for(c: Dictionary, narrow: bool) -> BoxContainer:
	var scaling := EditorInterface.get_editor_scale()
	var s := HSlider.new()
	s.min_value = c.from
	s.max_value = c.to
	s.step = c.step
	s.exp_edit = c.get("curve", false) and c.from > 0.0
	s.allow_greater = c.get("free", false)
	s.allow_lesser = c.get("free", false)
	s.value = c.value
	s.tooltip_text = c.get("tip", "")
	s.focus_mode = FOCUS_NONE
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	var field := _number_field(s, c.value, c.unit)
	s.value_changed.connect(func(w: float) -> void: options.act(c.id, w, true))
	var box: BoxContainer
	if narrow:
		box = VBoxContainer.new()
		box.add_theme_constant_override(&"separation", 0)
		box.custom_minimum_size.x = 116 * scaling
		var text := HBoxContainer.new()
		var name_ := Label.new()
		name_.text = c.text
		name_.size_flags_horizontal = SIZE_EXPAND_FILL
		name_.add_theme_color_override(&"font_color", MUTED)
		for part: Control in [name_, field]:
			part.add_theme_font_size_override(&"font_size", int(get_theme_font_size(&"main_size", &"EditorFonts") * 0.8))
			text.add_child(part)
		box.add_child(text)
		box.add_child(s)
	else:
		box = HBoxContainer.new()
		box.add_child(s)
		box.add_child(field)
	box.set_meta(&"slider", s)
	return box


## Shows the value of a slider and also accepts typed input, with comma or point, with or without a unit.
func _number_field(s: HSlider, value: float, unit: String) -> LineEdit:
	var write := func(w: float) -> String:
		return (String.num(w, 2 if s.step < 0.1 else 1).trim_suffix(".0").replace(".", ",") + " " + unit).strip_edges()
	var field := LineEdit.new()
	field.custom_minimum_size.x = 58 * EditorInterface.get_editor_scale()
	field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	field.select_all_on_focus = true
	field.context_menu_enabled = false
	field.tooltip_text = "Type a value from %s to %s.\nEnter applies, Esc cancels." % [write.call(s.min_value), write.call(s.max_value)]
	var state := [write.call(value)] # What the field last contained before someone types.
	field.text = state[0]
	var show := func(w: float) -> void:
		state[0] = write.call(w)
		field.text = state[0]
	s.value_changed.connect(show)
	field.text_submitted.connect(func(_text: String) -> void: field.release_focus())
	field.focus_exited.connect(func() -> void:
		if _is_rebuilding or field.text == state[0]:
			return
		var text := field.text.strip_edges().trim_suffix(unit).strip_edges().replace(",", ".")
		if text.is_valid_float():
			s.value = text.to_float()
			show.call(s.value) # Even if the slider merely clamps or rounds the value.
		else:
			field.text = state[0])
	field.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed(&"ui_cancel"):
			field.text = state[0]
			field.release_focus()
			field.accept_event())
	return field


func _caption(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override(&"font", get_theme_font(&"bold", &"EditorFonts"))
	return l


func _labeled_row(text: String, content: Control) -> HBoxContainer:
	var z := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 62 * EditorInterface.get_editor_scale()
	z.add_child(l)
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	z.add_child(content)
	return z

#endregion

#region Files

func choose_files(c: Dictionary) -> void:
	var pattern: Array = FILES.get(c.files, [", ".join(Preview.EXTENSIONS.map(func(e: String) -> String: return "*." + e)), "Images"])
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES if c.get("several", false) else EditorFileDialog.FILE_MODE_OPEN_FILE
	_dialog.clear_filters()
	_dialog.add_filter(pattern[0], pattern[1])
	_dialog.title = c.title # Only after the mode, which sets a title of its own.
	_after_choice = take_paths.bind(c.id, c.files)
	_dialog.popup_file_dialog.call_deferred() # The one before may only just be closing.


## Loads the chosen files and passes them on.
func take_paths(paths: PackedStringArray, id: String, kind: String) -> void:
	var files := []
	for path in paths:
		if kind == "preview": # Any format, even if Godot has not imported it.
			if Preview.read(path):
				files.append(path)
			else:
				_report("%s could not be read as an image." % path.get_file(), true)
			continue
		var file := load(path)
		if kind in ["images", "texture"] and file is Texture2D and _enable_mipmaps(path):
			file = load(path)
		if (file is PackedScene if kind == "models" else file is TerrainData if kind == "map" else file is Texture2D):
			files.append(file)
		else:
			_report("%s does not fit here." % path.get_file(), true)
	if files:
		options.take_files(id, files)


## Without mipmaps, grounds flicker in the distance. By default Godot imports images without them.
func _enable_mipmaps(path: String, immediately := true) -> bool:
	var file := ConfigFile.new()
	if file.load(path + ".import") != OK or not file.has_section_key("params", "mipmaps/generate") or file.get_value("params", "mipmaps/generate"):
		return false
	file.set_value("params", "mipmaps/generate", true)
	if file.save(path + ".import") != OK:
		return false
	if immediately:
		EditorInterface.get_resource_filesystem().reimport_files(PackedStringArray([path]))
	return true


## Never change included types in the add-on folder, otherwise they are lost with the next update. Returns a copy in the
## user's own folder that replaces the original everywhere, or the type itself if it already lies there.
func _own_copy(original: Resource) -> Resource:
	for folder: Array in [[TerrainObjectType.BUNDLED, TerrainObjectType.CUSTOM_ITEMS], [TerrainFoliageType.BUNDLED, TerrainFoliageType.CUSTOM_ITEMS], [TerrainDecalType.BUNDLED, TerrainDecalType.CUSTOM_ITEMS], [TerrainGrassType.BUNDLED_GRASS, TerrainGrassType.CUSTOM_GRASS]]:
		if not original.resource_path.begins_with(folder[0]):
			continue
		var target: String = folder[1].path_join(original.resource_path.get_file())
		DirAccess.make_dir_recursive_absolute(folder[1])
		if not save(original.duplicate(), target):
			return original
		var copy := load(target)
		if is_instance_valid(options.terrain):
			options.terrain.rebuild()
		return copy
	return original


## Saves a new type under a name that is not taken yet.
func _store(what: Resource, folder: String, stem: String) -> Resource:
	DirAccess.make_dir_recursive_absolute(folder)
	var path := "%s/%s.tres" % [folder, stem]
	var index := 2
	while FileAccess.file_exists(path):
		path = "%s/%s_%d.tres" % [folder, stem, index]
		index += 1
	return load(path) if save(what, path) else null


## Saves a type or an appearance.
func save(what: Resource, target := "") -> bool:
	DirAccess.make_dir_recursive_absolute(TerrainObjectType.CUSTOM_ITEMS)
	var path := target if target else what.resource_path
	if ResourceSaver.save(what, path) != OK:
		_report("%s could not be saved." % path, true)
		return false
	if target:
		EditorInterface.get_resource_filesystem().update_file(target)
	return true


## The page for the tablet: { error, path }. The first time it comes from GitHub.
func load_web_page() -> Dictionary:
	return await _update.load_web_page()


func _report(text: String, error := false) -> void:
	EditorInterface.get_editor_toaster().push_toast("Terrain: " + text, EditorToaster.SEVERITY_ERROR if error else EditorToaster.SEVERITY_WARNING)

#endregion

#region Custom assets

func _check_assets_later() -> void:
	if not _assets_open:
		_assets_open = true
		_check_assets.call_deferred()


## Brings the types in line with the cfg and shows what came up.
func _check_assets() -> void:
	_assets_open = false
	if EditorInterface.get_resource_filesystem().is_scanning():
		return # Godot will notify again afterwards.
	var path := _import.cfg_path()
	_assets_time = FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0
	var before := [Import.orphaned.duplicate(), Import.hidden.duplicate()]
	_import.run(save)
	if _import.modified or before != [Import.orphaned, Import.hidden]:
		options.load_types()
		show_later()
		if is_instance_valid(options.terrain):
			options.terrain._type_changed()
	if _import.ground_textures:
		# Do not reimport here: in the middle of a deferred call this crashes Godot. When scanning
		# the project, it sees the changed setting and takes care of it in its own time.
		var switched_over := false
		for texture_image in _import.ground_textures:
			switched_over = _enable_mipmaps(texture_image, false) or switched_over
		if switched_over:
			EditorInterface.get_resource_filesystem().scan.call_deferred()
	for text in _import.hints if _import.modified else PackedStringArray():
		_report(text)
	var error := "\n".join(_import.error)
	if error and error != _assets_reported[0]:
		_report("%s: %s" % [Import.FILE, _import.error[0]] + (" And %d more." % (_import.error.size() - 1) if _import.error.size() > 1 else ""), true)
	var newly_found := "\n".join(_import.newly_found)
	if newly_found and newly_found != _assets_reported[1]:
		_report("%s in %s. Add them on the left in the toolbar." % [_file_count(_import.newly_found.size()), _import.folder])
	_assets_reported = [error, newly_found]
	_show_assets()
	show_later() # The rail says that there is something new.


static func _file_count(amount: int) -> String:
	return "One new file" if amount == 1 else "%d new files" % amount


func _show_assets() -> void:
	for child in _assets.get_children():
		_assets.remove_child(child)
		child.queue_free()
	_assets.visible = _import.newly_found.size() > 0 or _import.error.size() > 0
	if not _assets.visible:
		return
	_assets.add_child(_caption("Custom assets"))
	if _import.newly_found:
		var create_new := Button.new()
		create_new.text = "Add %s" % _file_count(_import.newly_found.size())
		create_new.icon = get_theme_icon(&"Add", &"EditorIcons")
		create_new.tooltip_text = "Writes matching entries to %s. The add-on guesses the kind from folder and file name; you can change it there.\n\n%s" % [Import.FILE, "\n".join(_import.newly_found.slice(0, 20)) + ("\n…" if _import.newly_found.size() > 20 else "")]
		create_new.pressed.connect(_add_asset_entries)
		_assets.add_child(create_new)
	for text in _import.error.slice(0, 3):
		var text_row := Label.new()
		text_row.text = text
		text_row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_row.add_theme_color_override(&"font_color", get_theme_color(&"error_color", &"Editor"))
		_assets.add_child(text_row)
	if _import.error:
		var onto := Button.new()
		onto.text = "Open %s" % Import.FILE
		if _import.error.size() > 3:
			onto.text += " (%d errors)" % _import.error.size()
		onto.tooltip_text = "\n".join(_import.error)
		onto.pressed.connect(_open_assets)
		_assets.add_child(onto)
	_assets.add_child(HSeparator.new())


func _add_asset_entries() -> void:
	var heading := _import.add_entries()
	if heading.is_empty():
		_report("%s could not be written." % _import.cfg_path(), true)
		return
	_report("Added: %s. If a kind is wrong, change it in %s." % [", ".join(heading), Import.FILE])
	_check_assets_later()


func _open_assets() -> void:
	if not _import.prepare_all():
		_report("%s could not be created." % _import.cfg_path(), true)
		return
	OS.shell_open(ProjectSettings.globalize_path(_import.cfg_path()))
	EditorInterface.get_resource_filesystem().scan()


## Replaced models should also be refreshed on the maps that are open.
func _models_reimported(paths: PackedStringArray) -> void:
	for t: Resource in options.types + options.foliage_types + options.grass_types:
		var field := &"scenes" if t is TerrainObjectType else &"models"
		var scenes: Array[PackedScene] = t.get(field).duplicate()
		var affected := false
		for i in scenes.size():
			if scenes[i] and paths.has(scenes[i].resource_path):
				# Godot keeps the old version in memory as long as a type uses it.
				scenes[i] = ResourceLoader.load(scenes[i].resource_path, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP)
				affected = true
		if affected:
			t.set(field, scenes) # Reports the change to all open maps.

#endregion
