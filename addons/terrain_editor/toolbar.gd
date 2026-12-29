@tool
extends PanelContainer
## Toolbar to the left of the 3D view. Holds all brush settings.

signal tool_switched
signal setting_changed
signal size_requested(meter: int)
signal grid_requested(meter: int)
signal ground_shader_requested(revision: int)
signal contour_lines_requested(spacing: float)
signal copy_requested
signal ground_requested(ground: int, what: StringName, value: Variant)
signal custom_ground_requested(type: TerrainGroundType, ground: int) ## type null removes the ground.
signal zone_requested(zone: TerrainSpawnZone, what: StringName, value: Variant)
signal zone_removal_requested(zone: Resource) ## Spawn zone or area.
signal area_requested(area: TerrainArea, what: StringName, value: Variant)
signal area_chosen
signal foliage_requested(type: TerrainFoliageType, what: StringName, value: Variant)
signal decal_requested(type: TerrainDecalType, what: StringName, value: Variant)
signal line_requested(settings: Dictionary) ## For the selected line.
signal detach_requested ## The selected point should no longer be attached to the junction.
signal line_removal_requested
signal connection_requested(side: int, file: String, transition: float) ## Without a file, the neighbor in the scene counts.
signal new_map_requested(side: int, transition: float)
signal borders_requested(transition: float) ## Match all connected maps to each other.
signal models_requested(type: TerrainObjectType, scenes: Array[PackedScene])
signal type_requested(type: TerrainObjectType, what: StringName, value: Variant)
signal slope_chosen(index: int) ## Index in "slopes.list", -1: none.
signal slope_texture_requested(kind: int) ## For the chosen slope, -1 is the default.
signal connect_requested ## The next click on a line attaches it to the selected one.

const Brush := preload("terrain_brush.gd")
const BrushShape := preload("terrain_brush_shape.gd")
const Template := preload("terrain_template.gd")
const Import := preload("terrain_import.gd")
const Preview := preload("terrain_preview.gd")
const Slopes := preload("terrain_slopes.gd")
const Updater := preload("updater.gd")
const W := Brush.Tool
const CUSTOM_ITEMS := TerrainObjectType.CUSTOM_ITEMS
const BUNDLED := TerrainObjectType.BUNDLED

const ROW := "\nCtrl: straight line.\nCtrl + Shift: in 45° steps."
const K := TerrainObjectType.Category
## Tools that place something from a category as a row -> [category, text for "new", word for the dialog].
const ROWS := {
	W.JETTY: [K.JETTY, "+ Custom jetty …", "the jetty"],
	W.BRIDGE: [K.BRIDGE, "+ Custom bridge …", "the bridge"],
	W.WALL: [K.WALL, "+ Custom wall …", "the wall"],
	W.TREE: [K.TREE, "+ Custom tree …", "the tree"],
	W.BUSH: [K.BUSH, "+ Custom bush …", "the bush"],
	W.PLANT: [K.PLANT, "+ Custom plant …", "the plant"],
	W.OBJECT: [K.OTHER, "+ Custom object …", "the object"],
}
## Tool -> [name, icon, description, diameter in m, strength in %]. Diameter 0: no slider.
const INFO := {
	W.SELECTION: ["Select", "selection", "No brush. You can click and move things in the scene as usual.", 0, 0],
	W.RAISE: ["Raise", "higher", "Raises the ground for as long as you hold the mouse button.\nShift: lower.\nCtrl: smooth.", 8, 40],
	W.LOWER: ["Lower", "lower", "Lowers the ground for as long as you hold the mouse button.\nShift: raise.\nCtrl: smooth.", 8, 40],
	W.SMOOTH: ["Smooth", "smoothing", "Softens hills and edges.", 8, 50],
	W.FLATTEN: ["Flatten", "flattening", "Pulls everything to the height where you start painting, or to a fixed height. Good for building sites.\nCtrl: smooth.", 8, 100],
	W.PLATEAU: ["Plateau", "plateau", "Raises the ground by exactly one step, with a steep edge. It is smoothed when you release.\nShift: one step down.\nCtrl: smooth.", 8, 0],
	W.RAMP: ["Ramp", "ramp", "Drag from bottom to top and release. Connects two heights with an incline.", 4, 0],
	W.SLOPE: ["Slope", "slope", "", 6, 50],
	W.GROUND: ["Paint", "ground", "Paints the selected ground. Steep slopes turn into rock automatically, and you can paint on them too.\nShift: back to meadow, on slopes back to rock.", 5, 100],
	W.ROAD: ["Road", "road", "Drag a path and release.\nCtrl: straight line.\nCtrl + Shift: in 45° steps.", 3, 0],
	W.SLOPE_TEXTURE: ["Slope texture", "slope_texture", "Gives an entire slope one texture. Click it in the terrain or pick it from the list, then choose the texture.\nAdd fine details directly on top with “Paint” and “Tint”.", 0, 0],
	W.WALL: ["Walls", "wall", "Walls and fences. Drag a line or curve and release; they bend along with curves." + ROW, 0, 0],
	W.JETTY: ["Jetties", "jetty", "Drag from the shore onto the water and release. The jetty sits just above the water, and on the ground on land." + ROW, 0, 0],
	W.BRIDGE: ["Bridges", "bridge", "Drag from one bank to the other and release. The bridge spans between both ends." + ROW, 0, 0],
	W.TREE: ["Trees", "tree", "Places single trees exactly at the mouse. While you hold the mouse button you can still move the tree; releasing places it.\nCtrl + mouse wheel: size. Ctrl + Shift + mouse wheel: rotate.\nShift: remove the nearest tree.\nPaint a forest with “Scatter”.", 0, 0],
	W.BUSH: ["Bushes", "bush", "Click to place one bush, drag for a row. Hedges join without gaps." + ROW, 0, 0],
	W.PLANT: ["Flowers", "plant", "Flowers and small plants. Click to place one, drag for a row. Paint whole meadows with “Foliage”." + ROW, 0, 0],
	W.OBJECT: ["Objects", "item", "Stones and anything that doesn't fit elsewhere, such as lanterns. Click to place one, drag for a row." + ROW, 0, 0],
	W.GRASS: ["Grass", "grass", "Paints grass that sways in the wind and bends away from the character, from short lawn to tall meadow. Paint over existing grass to change it. Your game can check whether someone is standing in tall grass.\nShift: remove.", 4, 0],
	W.ERASER: ["Eraser", "eraser", "Removes hedges, trees, fences, foliage, decals and grass.", 4, 0],
	W.LAKE: ["Lake", "lake", "Paints water and digs the basin along with it. Start inside the water to enlarge it. “Pond” has steep rock walls and a dark bed.\nShift: fill in.\nCtrl: smooth shore.", 10, 0],
	W.RIVER: ["River", "river", "Drag the course of a river and release. The water flows to the lower end by itself. Steep drops turn into waterfalls.\nCtrl: straight line.", 5, 0],
	W.FOLIAGE: ["Foliage", "foliage", "Paints dense growth such as flower meadows, short grass or ferns. Click several to mix them.\nShift: remove the selected ones.", 8, 60],
	W.SEA: ["Sea", "sea", "Paints sea with a shallow sandy beach. All parts of a map have the same water level. Paint over the edge of the map and the sea continues there.\nShift: fill in.\nCtrl: smooth shore.", 30, 0],
	W.SHORE: ["Smooth shore", "shore", "Rounds hard corners, spikes and notches on the shores of rivers, lakes and the sea, for example where a river flows in. A large brush rounds more widely; go over it again to soften it further.", 8, 100],
	W.DECAL: ["Decals", "decal", "Sticks moss, cracks, leaves, tracks and your own images onto ground, rocks, walls and models. Click to place one, drag for a trail.\nShift: remove.", 1.2, 0],
	W.TINT: ["Tint", "tint", "Makes the ground lighter, darker or colorful while its pattern stays visible.\nShift: back to the normal color.", 8, 50],
	W.SCATTER: ["Scatter", "scattering", "Spreads individual larger things such as stones and bushes loosely over the area. Select several to mix them. Types for slopes only grow where it is steep.\nShift: remove the selected ones.", 8, 50],
	W.ZONE: ["Spawn zone", "zone", "Paint where monsters visibly roam. The zone is invisible in the game.\nShift: remove.", 12, 0],
	W.AREA: ["Area", "area", "Marks towns, routes and places for events. Your game is told when the character enters or leaves, and the music can change if you like. Areas may overlap.\nShift: remove the selected one.", 16, 0],
	W.LINE: ["Edit line", "line", "Click a river, road, wall, hedge, jetty or bridge and drag its points. A selected point gets axes: X and Z move it, Y raises and lowers it. Ctrl snaps.\nDrag on the line to add a new point. Delete: remove the point, or the whole line if no point is selected.\nRings and rectangles also get a frame: its corners resize the shape, its sides change only width or depth, and the cross in the middle moves it.\n“Connect” turns two lines of the same kind into one.", 0, 0],
	W.CONNECT: ["Connect maps", "connection", "Joins two maps seamlessly. Heights, paths and water are matched at the edge.", 0, 0],
}
const GROUPS := {
	"": [W.SELECTION, W.ERASER, W.LINE],
	"Terrain": [W.RAISE, W.LOWER, W.SMOOTH, W.FLATTEN, W.PLATEAU, W.RAMP, W.SLOPE],
	"Ground": [W.GROUND, W.SLOPE_TEXTURE, W.ROAD, W.WALL],
	"Water": [W.RIVER, W.LAKE, W.SEA, W.SHORE, W.JETTY, W.BRIDGE],
	"Plants": [W.TREE, W.BUSH, W.PLANT, W.SCATTER, W.FOLIAGE, W.GRASS],
	"Details": [W.DECAL, W.TINT, W.OBJECT],
	"World": [W.AREA, W.ZONE, W.CONNECT],
}
## Shape of the slope brush -> [name, description]
const SLOPE := {
	Brush.Slope.LEDGE: ["Ledge", "Draws a level ledge into the slope that you can stand on. It stays at the height where you start.\nShift: dig a niche into the slope.\nCtrl: smooth."],
	Brush.Slope.BULGE: ["Bulge", "Pushes the slope outward for as long as you hold the mouse button. Its foot and top edge stay at the same height.\nShift: push in.\nCtrl: smooth."],
	Brush.Slope.STEEPEN: ["Steepen", "Turns a gentle slope into a steep wall for as long as you hold the mouse button. Start in the middle of the slope.\nShift: soften.\nCtrl: smooth."],
	Brush.Slope.FISSURE: ["Fissure", "Gives smooth walls ribs and gullies. Level ground stays as it is.\nShift: soften.\nCtrl: smooth."],
}
const ZONES := "res://terrain_objects/zones"
const ZONE_COLORS: Array[Color] = [Color(0.95, 0.35, 0.55), Color(0.35, 0.65, 1.0), Color(1.0, 0.75, 0.2), Color(0.6, 0.4, 0.95), Color(0.2, 0.85, 0.75), Color(1.0, 0.5, 0.2)]
## Kind -> [name, first color, other colors]
const AREA_KINDS := {
	TerrainArea.Kind.TOWN: ["Town", Color(1.0, 0.72, 0.2), Color(0.95, 0.5, 0.25), Color(0.95, 0.85, 0.35)],
	TerrainArea.Kind.ROUTE: ["Route", Color(0.3, 0.65, 1.0), Color(0.25, 0.85, 0.8), Color(0.5, 0.5, 1.0)],
	TerrainArea.Kind.EVENT: ["Event", Color(1.0, 0.35, 0.45), Color(0.85, 0.35, 0.95), Color(1.0, 0.45, 0.75)],
	TerrainArea.Kind.OTHER: ["Other", Color(0.8, 0.8, 0.85), Color(0.6, 0.65, 0.7), Color(0.9, 0.85, 0.75)],
}
const SIDES: Array[String] = ["North (−Z)", "East (+X)", "South (+Z)", "West (−X)"]
const TONES := { "Light": Color(0.80, 0.84, 0.62), "Dark": Color(0.13, 0.20, 0.10), "Dry": Color(0.72, 0.62, 0.30), "Autumn": Color(0.70, 0.40, 0.16), "Moss": Color(0.28, 0.42, 0.14), "Snow": Color(0.93, 0.96, 1.0) }
const CONTOUR_LINES: Array[float] = [0.0, 0.5, 1.0, 2.0, 5.0]
const SURFACES := { 1: "Dirt track", 5: "Paving", 6: "Asphalt", 7: "Gravel", 2: "Sand" }

var active_tool := W.RAISE
var sizes := {} ## Each tool remembers its diameter and strength.
var strengths := {}
var ground := 1
var surface_kind := 1
var step_height := 2.0
var limited := false
var use_fixed_height := false ## Flatten pulls toward "fixed_height" instead of the height of the first click.
var fixed_height := 0.0
var picks_height := false ## The next click on the terrain picks the height instead of painting.
var height_shape := "" ## Key from BrushShape.BUNDLED or path of a custom image. Empty: round or square brush.
var height_shape_image: Image
var stamps := true ## One click applies the shape exactly once, otherwise it grows as long as the button is held.
var stamp_height := 6.0
var shape_rotation := 0.0 ## In degrees.
var shape_randomize := false ## Rotates the shape randomly after each stroke.
var _custom_shapes := {} ## Path -> processed image.
var _slider_rotation: HSlider
var only_steepness := false
var steepness_from := 0.0 ## In degrees.
var steepness_to := 30.0
var contour_lines := 0.0
var slope := Brush.Slope.LEDGE
var slope_texture_index := 0 ## The toolbar shows its settings.
var slopes: Slopes ## The slopes of the map, only for the "Slope texture" tool.
var slope_index := -1 ## The chosen one in "slopes.list".
var as_patch := false ## Drags out an area instead of painting.
var as_outline := false ## The line tools drag out a ring or rectangle instead of following the mouse.
var patch_height := 2.0
var patch_edge := 3.0
var unrest := 40.0 ## In percent.
var slope_transition := 2.0
var angular := false
var zone_erase := false
var line: TerrainLine ## The selected line in the "Edit line" tool.
var line_count := 0
var line_point := -1 ## The selected point on it.
var lines_at_point := 0 ## How many lines are joined there.
var connects := false ## The next click on a line attaches it to the selected one.
var _line_new := {} ## Changed settings that have not been applied yet.
var _line_timer: Timer
var grass_model: TerrainGrassType ## Ready-made model instead of drawn blades, null: blades.
var model_density := 5.0 ## Per square meter.
var model_height := 0.5
var model_width := 100.0 ## In percent.
var _grass_types: Array[TerrainGrassType] = []
var grass_blades := TerrainData.GRASS_BLADES
var grass_tuft := TerrainData.GRASS_TUFT
var grass_height := TerrainData.GRASS_HEIGHT
var grass_width := TerrainData.GRASS_WIDTH
var tree_size := 100.0 ## In percent.
var tree_rotation := 0.0 ## In degrees.
var tree_randomize := true ## Each tree gets a slightly different size and rotation.
var tree_model := 0 ## Which model the next one gets, only wrapped to their count when shown.
var _tree_factor := 1.0
var road_flatten := true
var road_irregular := 0.0 ## In percent.
var road_hard := false
var also_ground := false
## Depth per water type: mode, fixed value, range and variation in percent.
var depths := {
	W.RIVER: { mode = 0, depth = 1.5, of = 1.0, until = 3.0, variation_amount = 25.0, walkable = true, current = 1.0 },
	W.LAKE: { mode = 0, depth = 3.0, of = 1.0, until = 8.0, variation_amount = 25.0, walkable = true },
	W.SEA: { mode = 2, depth = 12.0, of = 4.0, until = 20.0, variation_amount = 25.0, walkable = true },
}
var sandy_shore := true
## The lake as a pond, with its own depth.
var pond := false
var pond_clear := true
var pond_edge := 0.6
var pond_bed := Brush.Bed.MUD
var pond_depth := { mode = 0, depth = 1.5, of = 1.0, until = 3.0, variation_amount = 25.0, walkable = false }
var foliage_chosen: Array[TerrainFoliageType] = []
var foliage_active: TerrainFoliageType ## The one whose settings the toolbar shows.
var type: TerrainObjectType
var _row_type := {} ## Each row tool remembers its type.
var spacing := 3.0
var rows := 1

var scatter_types: Array[TerrainObjectType] = []
var only_suitable := true
var zone: TerrainSpawnZone
var side := 0
var transition := 10.0
var holds_borders := false ## After each stroke at the edge, the neighboring maps follow.

var tint_color: Color = TONES.Dry
var shape_image: Image
var shape_name := ""
var decal_type: TerrainDecalType
var dispersion := 0.0
var _decal_types: Array[TerrainDecalType] = []
var _zones: Array[TerrainSpawnZone] = []
var area: TerrainArea
var _areas: Array[TerrainArea] = []
var deleted: Array[Resource] = [] ## Removed from the list, the file is still waiting for the scene to be saved.
var _foliage_types: Array[TerrainFoliageType] = []
var _depths_hint: Label
var _density_hint: Label
var _buttons := {}
var _help: Label
var _heading: Label
var _options: VBoxContainer
var _is_rebuilding := false ## Half-typed numbers no longer count while the options are rebuilt.
var _slider_size: HSlider
var _types_list: ItemList
var _types: Array[TerrainObjectType] = []
var _dialog: EditorFileDialog
var _after_choice: Callable ## Receives the files chosen in the dialog.
var _terrain: TerrainWorld
var _map: OptionButton
var _grid: OptionButton
var _shader: OptionButton
var _copy: Button
var _update: Updater
var _import := Import.new()
var _assets: VBoxContainer ## Reports new files and errors from the asset folder, otherwise hidden.
var _assets_open := false
var _assets_time := 0 ## When the cfg was last modified.
var _assets_reported := ["", ""] ## Errors and new files that have already been reported.


func _init() -> void:
	for w: int in INFO:
		sizes[w] = float(INFO[w][3])
		strengths[w] = float(INFO[w][4])


func _ready() -> void:
	var scaling := EditorInterface.get_editor_scale()
	custom_minimum_size.x = 236 * scaling
	var rolls := ScrollContainer.new()
	rolls.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(rolls)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	rolls.add_child(column)

	_assets = VBoxContainer.new()
	_assets.visible = false
	column.add_child(_assets)

	var group := ButtonGroup.new()
	for name_: String in GROUPS:
		if name_:
			column.add_child(_caption(name_))
		var grid := GridContainer.new()
		grid.columns = 2
		column.add_child(grid)
		for w: int in GROUPS[name_]:
			var k := Button.new()
			k.text = INFO[w][0]
			k.icon = _symbol(INFO[w][1])
			k.add_theme_constant_override(&"icon_max_width", int(20 * scaling))
			k.alignment = HORIZONTAL_ALIGNMENT_LEFT
			k.custom_minimum_size = Vector2(0, 34) * scaling
			k.size_flags_horizontal = SIZE_EXPAND_FILL
			k.toggle_mode = true
			k.button_group = group
			k.tooltip_text = INFO[w][2] if INFO[w][2] else "Draw ledges into a slope, bulge it, steepen it or fissure it."
			k.button_pressed = w == active_tool
			k.pressed.connect(choose.bind(w))
			_highlight_choice(k)
			grid.add_child(k)
			_buttons[w] = k

	column.add_child(HSeparator.new())
	_heading = _caption("")
	column.add_child(_heading)
	_help = Label.new()
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.modulate.a = 0.75
	column.add_child(_help)
	_options = VBoxContainer.new()
	column.add_child(_options)

	column.add_child(HSeparator.new())
	_map = OptionButton.new()
	for g in TerrainData.SIZES:
		_map.add_item("%d × %d m" % [g, g], g)
	_map.item_selected.connect(func(i: int) -> void: size_requested.emit(_map.get_item_id(i)))
	_map.tooltip_text = "Shrinking the map cuts off its edge. Undo brings it back."
	column.add_child(_labeled_row("Map", _map))
	_grid = OptionButton.new()
	for g in TerrainWorld.GRID:
		_grid.add_item("%d × %d m" % [g, g], g)
	_grid.item_selected.connect(func(i: int) -> void: grid_requested.emit(_grid.get_item_id(i)))
	_grid.tooltip_text = "The terrain is built from pieces of this size. Smaller ones can be hidden more precisely in the game but need more draw calls.\nThe map itself does not change."
	column.add_child(_labeled_row("Grid", _grid))
	_shader = OptionButton.new()
	for name_: String in ["Automatic", "Full", "Fast (mobile)"]:
		_shader.add_item(name_)
	_shader.item_selected.connect(ground_shader_requested.emit)
	_shader.tooltip_text = "How the ground is drawn, here and in the game, for all maps in the scene.\nAutomatic: fast on Android and iOS, otherwise full.\nFull: every detail, far too slow on phones.\nFast: a bit simpler, this is how it looks on a phone."
	column.add_child(_labeled_row("Shader", _shader))
	var lines := OptionButton.new()
	for a in CONTOUR_LINES:
		lines.add_item("every %s m" % String.num(a).trim_suffix(".0").replace(".", ",") if a > 0.0 else "off")
	lines.item_selected.connect(func(i: int) -> void:
		contour_lines = CONTOUR_LINES[i]
		contour_lines_requested.emit(contour_lines))
	lines.tooltip_text = "Draws lines of equal height on the ground, every fifth one stronger. Only visible in the editor, not in the game."
	column.add_child(_labeled_row("Contour lines", lines))
	_copy = Button.new()
	_copy.text = "Create own copy"
	_copy.tooltip_text = "This map is also used in another scene. The copy separates the two."
	_copy.pressed.connect(copy_requested.emit)
	column.add_child(_copy)

	var assets := Button.new()
	assets.flat = true
	assets.text = "Custom assets …"
	assets.tooltip_text = "Opens %s.\nIt lists which of your files becomes which type. If it does not exist, it is created with short instructions." % _import.cfg_path()
	assets.pressed.connect(_open_assets)
	column.add_child(assets)

	_update = Updater.new()
	add_child(_update)
	var searching := Button.new()
	searching.flat = true
	searching.text = _update.button_text()
	searching.tooltip_text = "Asks GitHub for a new version. This only happens when you click here."
	searching.pressed.connect(_update.start_up)
	_update.status.connect(func(text: String, busy: bool) -> void:
		searching.text = text
		searching.disabled = busy)
	column.add_child(searching)

	_dialog = EditorFileDialog.new()
	_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_dialog.files_selected.connect(func(paths: PackedStringArray) -> void: _after_choice.call(paths))
	_dialog.file_selected.connect(func(path: String) -> void: _after_choice.call(PackedStringArray([path])))
	add_child(_dialog)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(load_types.bind(true))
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
	load_types()
	_show_options()


func show_terrain(terrain: TerrainWorld) -> void:
	if is_instance_valid(_terrain) and _terrain.grid_changed.is_connected(_show_grid):
		_terrain.grid_changed.disconnect(_show_grid)
		_terrain.ground_shader_changed.disconnect(_show_shader)
	_terrain = terrain
	_terrain.grid_changed.connect(_show_grid)
	_terrain.ground_shader_changed.connect(_show_shader)
	_map.select(_map.get_item_index(terrain.data.size))
	_show_grid()
	_show_shader()
	_copy.visible = terrain.is_shared()
	_show_options()


## The inspector and undo can change the grid size too.
func _show_grid() -> void:
	_grid.select(_grid.get_item_index(_terrain.grid_size))


func _show_shader() -> void:
	_shader.select(_terrain.ground_shader)


## Rebuilds the options as soon as the button being pressed is done.
func show_later() -> void:
	_show_options.call_deferred()


func choose(w: int) -> void:
	active_tool = w as Brush.Tool
	picks_height = false
	connects = false
	if ROWS.has(w):
		_choose_type(_row_type.get(w))
	(_buttons[w] as Button).button_pressed = true
	_show_options()
	tool_switched.emit()


func change_size(direction: int) -> void:
	if sizes[active_tool] > 0.0 and _slider_size:
		var g: float = sizes[active_tool]
		_slider_size.value = g + direction * (maxf(0.05, snappedf(g * 0.12, 0.05)) if active_tool == W.DECAL else maxf(0.5, snappedf(g * 0.12, 0.5)))


func radius() -> float:
	return sizes[active_tool] * 0.5 if sizes[active_tool] > 0.0 else 0.5


## Transfers all settings to the brush. With "smoothing" it smooths, in the size and shape of the chosen tool.
func apply_settings(p: Brush, terrain: TerrainWorld, smoothing := false) -> void:
	p.active_tool = (W.SHORE if active_tool in [W.LAKE, W.SEA] else W.SMOOTH) if smoothing else (W.ROW if ROWS.has(active_tool) and active_tool != W.TREE else active_tool)
	p.radius = radius()
	p.strength = strengths.get(p.active_tool, 0.0) / 100.0
	p.angular = is_angular()
	p.ground = surface_kind if active_tool == W.ROAD else ground
	p.step_height = step_height
	p.limited = limited
	p.shape = height_shape_image if has_shape() else null
	p.shape_rotation = deg_to_rad(shape_rotation)
	p.stamp_height = patch_height if drags_patch() else (stamp_height if stamps else 0.0)
	p.patch_edge = patch_edge
	var region := steepness_range()
	p.steepness_from = region.x
	p.steepness_to = region.y
	p.fixed_height = fixed_height if use_fixed_height else NAN
	p.slope = slope
	p.rock_from = terrain.appearance.rock_from_angle if terrain.appearance else 45.0
	p.unrest = unrest / 100.0
	p.slope_transition = slope_transition
	p.road_flatten = road_flatten
	p.irregular = road_irregular / 100.0
	p.hard_edge = road_hard
	p.grass_blades = grass_blades
	p.grass_tuft = grass_tuft
	p.grass_height = grass_height
	p.grass_width = grass_width
	p.grass_type = grass_model
	if grass_model:
		p.grass_blades = 1.0
		p.grass_tuft = model_density
		p.grass_height = model_height
		p.grass_width = model_width / 10.0
	p.placed_rotation = deg_to_rad(tree_rotation)
	p.placed_scale = tree_scale()
	p.placed_model = tree_model
	p.also_ground = also_ground
	if depths.has(active_tool):
		var t := _depth_now()
		p.depth_mode = t.mode
		p.depth = t.depth
		p.depth_from = t.of
		p.depth_to = t.until
		p.variation_amount = t.variation_amount / 100.0
		p.shore_walkable = t.walkable
		p.current = t.get("current", 1.0)
	p.foliage_types = foliage_chosen
	p.tint_color = tint_color
	p.shape_image = shape_image
	p.decal_type = decal_type
	p.dispersion = dispersion
	p.sandy_shore = sandy_shore
	p.pond = pond and active_tool == W.LAKE
	p.pond_clear = pond_clear
	p.pond_edge = pond_edge
	p.pond_bed = pond_bed
	p.scatter_types = scatter_types
	p.only_suitable = only_suitable
	p.zone = zone
	p.area = area
	p.type = type
	p.rows = rows
	if type:
		p.spacing = terrain.length_of(type) if type.kind == TerrainObjectType.Kind.CHAIN else spacing


func erases() -> bool:
	return active_tool in [W.ZONE, W.AREA] and zone_erase


## Does this tool smooth while Ctrl is held? That applies to all tools that change heights, except lines. Lake and sea
## smooth the shore.
func can_smooth() -> bool:
	return not drags_patch() and active_tool in [W.RAISE, W.LOWER, W.SMOOTH, W.FLATTEN, W.PLATEAU, W.LAKE, W.SEA, W.SLOPE]


## Size of the next tree as a factor.
func tree_scale() -> float:
	return tree_size / 100.0 * (_tree_factor if tree_randomize else 1.0)


## After each tree: the next one looks slightly different.
func randomize_tree() -> void:
	if not tree_randomize or type == null:
		return
	tree_model = randi() % 10000
	_tree_factor = randf_range(type.scale_min, type.scale_max)
	tree_rotation = randi_range(0, 359)
	if _slider_rotation:
		_slider_rotation.value = tree_rotation


## Mouse wheel while placing trees.
func adjust_tree(direction: int, rotates: bool) -> void:
	if rotates and _slider_rotation:
		_slider_rotation.value = fposmod(tree_rotation + direction * 15.0, 360.0)
	elif not rotates and _slider_size:
		_slider_size.value = tree_size + direction * 10.0


func has_corners() -> bool:
	return not has_shape() and active_tool in [W.RAISE, W.LOWER, W.FLATTEN, W.PLATEAU, W.GROUND, W.GRASS, W.ERASER, W.LAKE, W.SEA, W.ZONE, W.AREA, W.FOLIAGE, W.TINT]


func is_angular() -> bool:
	return angular and (has_corners() or drags_patch() or draws_outline())


func can_patch() -> bool:
	return active_tool in Brush.PATCHES and not has_shape()


## Is the tool currently dragging out an area instead of painting?
func drags_patch() -> bool:
	return as_patch and can_patch()


## Is the tool currently dragging out a ring or rectangle that stays empty inside?
func draws_outline() -> bool:
	return as_outline and active_tool in Brush.OUTLINES


## Does the chosen tool shape the ground with an image?
func has_shape() -> bool:
	return height_shape_image != null and active_tool in [W.RAISE, W.LOWER]


## Ground with this steepness in degrees gets painted, from x to y.
func steepness_range() -> Vector2:
	return Vector2(steepness_from, steepness_to) if only_steepness and active_tool in [W.GROUND, W.TINT] else Vector2(0.0, 90.0)


func rotate_shape(degree_value: float) -> void:
	if _slider_rotation:
		_slider_rotation.value = fposmod(shape_rotation + degree_value, 360.0)


func randomize_rotation() -> void:
	if shape_randomize and _slider_rotation:
		_slider_rotation.value = randi_range(0, 359)


## Makes the chosen button clearly visible and leaves the colors of its icon unchanged.
func _highlight_choice(k: Button) -> void:
	var accent := get_theme_color(&"accent_color", &"Editor")
	var scaling := EditorInterface.get_editor_scale()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(accent, 0.32)
	box.border_color = accent
	box.set_border_width_all(maxi(1, int(scaling)))
	box.set_corner_radius_all(int(4 * scaling))
	var normal := k.get_theme_stylebox(&"normal")
	for side in 4:
		box.set_content_margin(side, normal.get_margin(side))
	k.add_theme_stylebox_override(&"pressed", box)
	k.add_theme_stylebox_override(&"hover_pressed", box)
	k.add_theme_color_override(&"icon_pressed_color", Color.WHITE)
	k.add_theme_color_override(&"icon_hover_pressed_color", Color.WHITE)
	k.add_theme_color_override(&"icon_focus_color", Color.WHITE)
	k.add_theme_color_override(&"font_pressed_color", Color.WHITE)
	k.add_theme_color_override(&"font_hover_pressed_color", Color.WHITE)


## Reads the SVG directly. On the very first start the icons have not been imported yet.
func _symbol(name_: String) -> Texture2D:
	var image := Image.new()
	var svg := FileAccess.get_file_as_string("res://addons/terrain_editor/icons/%s.svg" % name_)
	if image.load_svg_from_string(svg, EditorInterface.get_editor_scale()) != OK:
		return null
	return ImageTexture.create_from_image(image)


#region Options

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


func _slider(text: String, of: float, until: float, step_size: float, value: float, unit: String, assign: Callable, curve := false) -> HSlider:
	var box := HBoxContainer.new()
	var s := HSlider.new()
	s.min_value = of
	s.max_value = until
	s.step = step_size
	s.exp_edit = curve
	s.value = value
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	box.add_child(s)
	box.add_child(_number_field(s, value, unit))
	s.value_changed.connect(func(w: float) -> void:
		assign.call(w)
		setting_changed.emit())
	_options.add_child(_labeled_row(text, box))
	return s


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


func _hook(text: String, tap: String, on: bool, assign: Callable) -> void:
	var c := CheckBox.new()
	c.text = text
	c.tooltip_text = tap
	c.button_pressed = on
	c.toggled.connect(func(w: bool) -> void:
		assign.call(w)
		setting_changed.emit())
	_options.add_child(c)


func _ground_choice(names: Dictionary, chosen: int, assign: Callable) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	var group := ButtonGroup.new()
	var scaling := EditorInterface.get_editor_scale()
	for i: int in names:
		var k := Button.new()
		k.text = names[i]
		k.clip_text = true # Long names should not widen the toolbar.
		k.tooltip_text = names[i]
		k.icon = _ground_image(i, int(18 * scaling))
		k.alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.toggle_mode = true
		k.button_group = group
		k.button_pressed = i == chosen
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			assign.call(i)
			_show_options.call_deferred())
		_highlight_choice(k)
		grid.add_child(k)
	_options.add_child(grid)


func _appearance() -> TerrainAppearance:
	return _terrain.appearance if is_instance_valid(_terrain) else null


func _read_ground(i: int, what: StringName) -> Variant:
	var a := _appearance()
	return (a if a else TerrainAppearance.new()).read(i, what)


func _custom_grounds() -> Dictionary:
	var out := {}
	var a := _appearance()
	if a:
		for i in a.grounds():
			if i >= TerrainAppearance.IS_FIXED:
				out[i] = a.custom_entry(i).name
	return out


## Included and custom grounds, without those hidden in the cfg. "used" is always listed.
func _selectable_grounds(bundled: Dictionary, used := -1) -> Dictionary:
	var names := bundled.duplicate()
	names.merge(_custom_grounds())
	var out := {}
	for i: int in Import.selectable("ground", names.keys(), [used]):
		out[i] = names[i]
	return out


## Small preview image: the custom texture or the color of the ground.
func _ground_image(i: int, size: int) -> Texture2D:
	var t: Texture2D = _read_ground(i, &"texture_image")
	if t == null and i < TerrainAppearance.IS_FIXED:
		t = TerrainWorld.GROUND_TEXTURES[i]
	# Copy: in the editor, get_image() can return Godot's own cached image.
	var image: Image = t.get_image().duplicate() if t and t.get_image() else null
	if image and (not image.is_compressed() or image.decompress() == OK):
		image.clear_mipmaps()
		image.convert(Image.FORMAT_RGBA8)
		image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	else:
		image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
		image.fill(_read_ground(i, &"color"))
	return ImageTexture.create_from_image(image)


## Create custom types and adjust the chosen ground.
func _show_ground(i: int) -> void:
	var create_new := Button.new()
	create_new.text = "+ Custom type …"
	var a := _appearance()
	if a and a.free_slot() < 0:
		create_new.disabled = true
		create_new.tooltip_text = "All %d slots are taken." % TerrainAppearance.CUSTOM_MAX
	else:
		create_new.tooltip_text = "Create your own path or ground from a texture, e.g. boardwalk or crushed stone."
	create_new.pressed.connect(func() -> void:
		_choose_texture("Texture for the new type (seamlessly tileable)", _create_ground))
	_options.add_child(create_new)
	_show_ground_settings(i)


## Name, texture, tile and relief of a ground or a custom slope texture.
func _show_ground_settings(i: int, heading := "") -> void:
	var is_custom := i >= TerrainAppearance.IS_FIXED and i < TerrainAppearance.SLOPE_REPLACEMENT # Included ones stay, only their look changes.
	var at_slope := i >= TerrainAppearance.SLOPE
	_options.add_child(_caption(heading if heading else ("Slope: " if at_slope else "Ground: ") + String(_read_ground(i, &"name"))))
	if is_custom:
		var field := LineEdit.new()
		field.text = _read_ground(i, &"name")
		field.tooltip_text = "ground_at() also returns this name in the game."
		var finished := func(_text := "") -> void:
			var text := field.text.strip_edges()
			if text and text != _read_ground(i, &"name"):
				ground_requested.emit(i, &"name", text)
		field.text_submitted.connect(finished)
		field.focus_exited.connect(finished)
		_options.add_child(_labeled_row("Name", field))
	var t: Texture2D = _read_ground(i, &"texture_image")
	var box := HBoxContainer.new()
	var k := Button.new()
	k.text = t.resource_path.get_file() if t else "Replace …"
	k.clip_text = true
	k.size_flags_horizontal = SIZE_EXPAND_FILL
	k.tooltip_text = "Choose another texture. It also applies to everything already painted with it."
	k.pressed.connect(func() -> void:
		_choose_texture("Choose texture (seamlessly tileable)", func(newly_found: Texture2D) -> void:
			var set_of := Import.companions_of(newly_found.resource_path)
			set_of.texture_image = newly_found
			ground_requested.emit(i, &"textursatz", set_of)))
	box.add_child(k)
	if t and not is_custom:
		box.add_child(_small_button("Remove", "Back to the built-in look", func() -> void: ground_requested.emit(i, &"textursatz", { texture_image = null, normal_image = null, height_image = null })))
	_options.add_child(_labeled_row("Texture", box))
	if t:
		var s := _slider("Tile", 0.5, 16.0, 0.1, _read_ground(i, &"size"), "m", func(w: float) -> void: ground_requested.emit(i, &"size", w), true)
		s.tooltip_text = "How many meters one repeat of the texture covers."
		for kind: Array in [["Normal", &"normal_image", "Normal map in OpenGL format, for light and shadow on the surface."], ["Height", &"height_image", "Height map for the parallax effect, bright is up."]]:
			var there: Texture2D = _read_ground(i, kind[1])
			var row := HBoxContainer.new()
			var b := Button.new()
			b.text = there.resource_path.get_file() if there else "automatic"
			b.clip_text = true
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.tooltip_text = kind[2] + "\nAutomatic: calculated from the texture."
			b.pressed.connect(func() -> void:
				_choose_texture("Choose %s" % kind[0], func(newly_found: Texture2D) -> void: ground_requested.emit(i, kind[1], newly_found)))
			row.add_child(b)
			if there:
				row.add_child(_small_button("Remove", "Calculate automatically again", func() -> void: ground_requested.emit(i, kind[1], null)))
			_options.add_child(_labeled_row(kind[0], row))
	if t or not is_custom:
		_slider("Relief", 0.0, 3.0, 0.05, _read_ground(i, &"relief"), "×", func(w: float) -> void: ground_requested.emit(i, &"relief", w)).tooltip_text = "Strength of normal map and parallax. 0 leaves the ground smooth."
	if is_custom and not at_slope:
		_hook("Frayed edge", "On for dirt, gravel or leaves. Off for slabs, wood or asphalt.", _read_ground(i, &"loose"), func(w: bool) -> void: ground_requested.emit(i, &"loose", w))
		_hook("Curb", "Light strip along the edge as on asphalt.", _read_ground(i, &"curb"), func(w: bool) -> void: ground_requested.emit(i, &"curb", w))
	if is_custom:
		_show_origin(_appearance().custom_entry(i))
		var way := Button.new()
		way.text = "Remove type"
		way.tooltip_text = "Already painted spots turn back into %s. Undo brings everything back." % ("the default rock" if at_slope else "Meadow")
		way.pressed.connect(func() -> void: custom_ground_requested.emit(null, i))
		_options.add_child(way)


func _choose_texture(heading: String, afterwards: Callable) -> void:
	_open_dialog(heading, false, "*.png, *.jpg, *.jpeg, *.webp, *.tga, *.bmp, *.tres", "Textures",
		func(paths: PackedStringArray) -> void: _take_texture(paths[0], afterwards))


func _ground_from_texture(texture_image: Texture2D) -> TerrainGroundType:
	var t := TerrainGroundType.new()
	t.name = texture_image.resource_path.get_file().get_basename().capitalize()
	t.texture_image = texture_image
	var set_of := Import.companions_of(texture_image.resource_path)
	t.normal_image = set_of[&"normal_image"]
	t.height_image = set_of[&"height_image"]
	return t


func _create_ground(texture_image: Texture2D) -> void:
	var t := _ground_from_texture(texture_image)
	var a := _appearance()
	var slot := a.free_slot() if a else TerrainAppearance.IS_FIXED
	if active_tool == W.ROAD:
		surface_kind = slot
	else:
		ground = slot
	custom_ground_requested.emit(t, slot)


func _take_texture(path: String, afterwards: Callable) -> void:
	var t := load(path) as Texture2D
	if t == null:
		_report("This file is not a texture: " + path.get_file(), true)
		return
	if _enable_mipmaps(path):
		t = load(path)
	if t.get_width() != t.get_height():
		_report("%s is not square and will be distorted." % path.get_file())
	afterwards.call(t)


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


func _small_button(symbol: String, tap: String, perform: Callable) -> Button:
	var k := Button.new()
	k.icon = get_theme_icon(symbol, &"EditorIcons")
	k.tooltip_text = tap
	k.pressed.connect(perform)
	return k


func _open_dialog(heading: String, several: bool, pattern: String, kind: String, afterwards: Callable) -> void:
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES if several else EditorFileDialog.FILE_MODE_OPEN_FILE
	_dialog.clear_filters()
	_dialog.add_filter(pattern, kind)
	_dialog.title = heading # Only after the mode, which sets a title of its own.
	_after_choice = afterwards
	_dialog.popup_file_dialog()


func _report(text: String, error := false) -> void:
	EditorInterface.get_editor_toaster().push_toast("Terrain: " + text, EditorToaster.SEVERITY_ERROR if error else EditorToaster.SEVERITY_WARNING)


func _show_options() -> void:
	if _options == null:
		return
	_is_rebuilding = true
	for child in _options.get_children():
		_options.remove_child(child)
		child.queue_free()
	_is_rebuilding = false
	_slider_size = null
	_slider_rotation = null
	_types_list = null
	_depths_hint = null
	_heading.text = INFO[active_tool][0]
	_help.text = INFO[active_tool][2]
	if active_tool in Brush.OUTLINES:
		_show_outline_choice()
	match active_tool:
		W.RAISE, W.LOWER:
			_show_shapes()
		W.SLOPE:
			_show_slope()
		W.GROUND:
			var names := {}
			for i in TerrainAppearance.IS_FIXED:
				names[i] = String(TerrainData.GROUND_NAMES[i])
			names = _selectable_grounds(names)
			if not names.has(ground):
				ground = 1 if names.has(1) else names.keys()[0]
			_ground_choice(names, ground, func(i: int) -> void: ground = i)
			_show_ground(ground)
		W.ROAD:
			var names := _selectable_grounds(SURFACES)
			if not names.has(surface_kind):
				surface_kind = 1 if names.has(1) else names.keys()[0]
			_ground_choice(names, surface_kind, func(i: int) -> void: surface_kind = i)
			_show_ground(surface_kind)
		W.SLOPE_TEXTURE:
			_show_slope_textures()
		W.SCATTER:
			_show_scattering()
		W.FOLIAGE:
			_show_foliage()
		W.DECAL:
			_show_decal()
		W.TINT:
			_show_tint()
		W.ZONE:
			_show_zones()
		W.AREA:
			_show_areas()
		W.CONNECT:
			_show_connection()
		W.LINE:
			_show_line()
	if ROWS.has(active_tool):
		_show_types()
	if can_patch():
		_show_shape_choice()
	if sizes[active_tool] > 0.0 and active_tool != W.DECAL and not drags_patch():
		# A single stamp may be larger, applied continuously it would stutter.
		var broad := 100.0 if has_shape() and stamps else (60.0 if active_tool in [W.SEA, W.AREA] else 40.0)
		sizes[active_tool] = minf(sizes[active_tool], broad)
		_slider_size = _slider("Width" if Brush.is_line(active_tool) else "Size", 1.0, broad, 0.5, sizes[active_tool], "m", func(w: float) -> void:
			sizes[active_tool] = w
			_show_depths_hint(), true)
		_slider_size.tooltip_text = "Faster: Ctrl + mouse wheel in the 3D view"
	if active_tool == W.SLOPE and slope == Brush.Slope.LEDGE:
		_slider("Transition", 0.5, 6.0, 0.5, slope_transition, "m", func(w: float) -> void: slope_transition = w).tooltip_text = "How widely the edge runs out into the slope, up to twice as far on high walls. Small looks broken off, large looks like a gentle knoll."
		_slider("Uneven", 0.0, 100.0, 5.0, unrest, "%", func(w: float) -> void: unrest = w).tooltip_text = "0 draws smooth edges. Above that the ledge looks like natural rock."
	elif drags_patch() and active_tool in [W.RAISE, W.LOWER]:
		_slider("Height" if active_tool == W.RAISE else "Depth", 0.1, 40.0, 0.1, patch_height, "m", func(w: float) -> void: patch_height = w, true).tooltip_text = "How much the whole area changes at once."
	elif strengths[active_tool] > 0.0 and not (has_shape() and stamps):
		_slider("Density" if active_tool in [W.SCATTER, W.FOLIAGE] else "Strength", 5.0, 100.0, 5.0, strengths[active_tool], "%", func(w: float) -> void: strengths[active_tool] = w)
	if drags_patch() and active_tool in [W.RAISE, W.LOWER, W.SMOOTH, W.FLATTEN, W.TINT]:
		_slider("Edge", 0.0, 30.0, 0.5, patch_edge, "m", func(w: float) -> void: patch_edge = w).tooltip_text = "How widely the area fades out at its edge. 0 gives a hard edge."
	if has_shape():
		_show_shape_settings()
	if active_tool in [W.GROUND, W.TINT]:
		_show_steepness()
	if active_tool in [W.RAISE, W.LOWER]:
		_hook("Only fill hollows" if active_tool == W.RAISE else "Only wear down bumps",
			"Only raises what is lower than the spot where you start, and never beyond it.\nShift: wear down bumps to this height." if active_tool == W.RAISE
			else "Only lowers what is higher than the spot where you start, and never below it.\nShift: fill hollows up to this height.",
			limited, func(w: bool) -> void: limited = w)
	if active_tool == W.GRASS:
		_show_grass()
	if active_tool == W.FLATTEN:
		_show_fixed_height()
	if active_tool == W.PLATEAU:
		_slider("Step", 0.5, 6.0, 0.5, step_height, "m", func(w: float) -> void: step_height = w)
	if active_tool == W.LAKE:
		_show_pond()
	if depths.has(active_tool):
		_show_depth()
		if not _is_pond():
			_hook("Sandy shore", "Paints a strip of sand around the water.", sandy_shore, func(w: bool) -> void: sandy_shore = w)
	if active_tool == W.ROAD:
		_hook("Hard edge", HARD_EDGE, road_hard, func(w: bool) -> void: road_hard = w)
		_slider("Irregular", 0.0, 100.0, 5.0, road_irregular, "%", func(w: float) -> void: road_irregular = w).tooltip_text = IRREGULAR
		_hook("Flatten ground below", "Smooths the ground under the road. Where it crosses a step, a ramp is created.", road_flatten, func(w: bool) -> void: road_flatten = w)
	if active_tool == W.ERASER:
		_hook("Roads and ground too", "Also resets the ground to meadow and removes tints.", also_ground, func(w: bool) -> void: also_ground = w)


const HARD_EDGE := "The road ends exactly at its edge. Off: grass and road blend into each other there.\nBrushes no longer change such a road: neither other grounds nor heights, water, grass or foliage get onto it. Tint and decals still do. To change or remove it, use “Edit line”."
const IRREGULAR := "Makes the edge vary randomly, like a well-trodden path. At 0 it is smooth and equally wide everywhere."

## Brush or area, round or square.
func _show_shape_choice() -> void:
	_options.add_child(_labeled_row("Tool", _toggle_button([
		["Brush", "Paints for as long as you hold the mouse button.", not as_patch, func() -> void: as_patch = false],
		["Area", "Hold the mouse button to drag out an area and release; the whole area is then done at once.\nCtrl: sides of equal length. Esc cancels.", as_patch, func() -> void: as_patch = true]])))
	if has_corners() or as_patch:
		_options.add_child(_labeled_row("Shape", _toggle_button([
			["Round", "Circle, or an ellipse as an area.", not angular, func() -> void: angular = false],
			["Square", "For straight edges and right angles.", angular, func() -> void: angular = true]])))


## Follow the mouse, or a closed shape that is not filled.
func _show_outline_choice() -> void:
	_options.add_child(_labeled_row("Draw", _toggle_button([
		["Line", "Follows the mouse for as long as you hold the button.", not as_outline, func() -> void: as_outline = false],
		["Outline", "Hold the mouse button to drag out a closed shape and release, for example a hedge or a river around a house. The inside stays empty.\nCtrl: sides of equal length. Esc cancels.\nWalls, hedges, roads and rivers can be moved and resized later with “Edit line”.", as_outline, func() -> void: as_outline = true]])))
	if as_outline:
		_options.add_child(_labeled_row("Shape", _toggle_button([
			["Round", "Circle or ellipse.", not angular, func() -> void: angular = false],
			["Square", "Rectangle with four corners.", angular, func() -> void: angular = true]])))
		_help.text = "Drag from one corner to the opposite one and release. The line runs around the edge, the inside stays empty.\nCtrl: sides of equal length. Esc cancels."


## Buttons side by side, exactly one of which is always pressed: [text, description, chosen, what it does].
func _toggle_button(buttons: Array) -> HBoxContainer:
	var box := HBoxContainer.new()
	var group := ButtonGroup.new()
	for details: Array in buttons:
		var k := Button.new()
		k.text = details[0]
		k.tooltip_text = details[1]
		k.toggle_mode = true
		k.button_group = group
		k.button_pressed = details[2]
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			details[3].call()
			setting_changed.emit()
			show_later())
		_highlight_choice(k)
		box.add_child(k)
	return box


## Brush shape selection for Raise and Lower.
func _show_shapes() -> void:
	if has_shape() and stamps:
		_help.text = "One click %s. The preview shows the result.\nShift: %s.\nCtrl: smooth." % (["places the shape on the ground once", "press it into the ground"] if active_tool == W.RAISE else ["presses the shape into the ground once", "place it on the ground"])
	var scaling := EditorInterface.get_editor_scale()
	var grid := GridContainer.new()
	grid.columns = 6
	var group := ButtonGroup.new()
	for key: String in [""] + BrushShape.BUNDLED.keys() + _custom_shapes.keys():
		var k := Button.new()
		k.icon = _shape_symbol(_read_height_shape(key), int(26 * scaling))
		k.tooltip_text = "Round or square" if key.is_empty() else String(BrushShape.BUNDLED.get(key, key.get_file()))
		k.toggle_mode = true
		k.button_group = group
		k.button_pressed = key == height_shape
		k.pressed.connect(func() -> void: choose_shape(key))
		_highlight_choice(k)
		grid.add_child(k)
	_options.add_child(grid)
	var custom_one := Button.new()
	custom_one.text = "+ Custom image …"
	custom_one.tooltip_text = "Grayscale image as brush shape: white raises the most, black not at all. It fades out toward the edge by itself; of wide images only the center counts.\nEXR images give the finest results, PNG only has 256 height levels."
	custom_one.pressed.connect(func() -> void:
		_open_dialog("Choose image for the brush shape", false, "*.exr, *.png, *.jpg, *.jpeg, *.webp, *.tga, *.bmp, *.hdr", "Images",
			func(paths: PackedStringArray) -> void: take_height_shape(paths[0])))
	_options.add_child(custom_one)


func choose_shape(key: String) -> void:
	height_shape = key
	height_shape_image = _read_height_shape(key)
	setting_changed.emit()
	show_later()


func take_height_shape(path: String) -> void:
	var t := load(path) as Texture2D
	var shape := BrushShape.from_image(t.get_image() if t else null)
	if shape == null:
		_report("%s cannot be used as a brush shape. It needs bright and dark areas." % path.get_file(), true)
		return
	_custom_shapes[path] = shape
	choose_shape(path)


## All custom brush shapes for the tablet: name -> image.
func custom_shapes() -> Dictionary:
	return _custom_shapes


## The page for the tablet: { error, path }. The first time it comes from GitHub.
func load_web_page() -> Dictionary:
	return await _update.load_web_page()


func _read_height_shape(key: String) -> Image:
	if key.is_empty():
		return null
	return _custom_shapes[key] if _custom_shapes.has(key) else load(BrushShape.FOLDER + key + ".res") as Image


## Small relief of the shape lit from the top left, without a shape a soft circle.
func _shape_symbol(shape: Image, rim: int) -> Texture2D:
	var values := PackedFloat32Array()
	if shape:
		var small := shape.duplicate() as Image
		small.resize(rim, rim, Image.INTERPOLATE_TRILINEAR)
		small.clear_mipmaps()
		small.convert(Image.FORMAT_RF)
		values = small.get_data().to_float32_array()
	var image := Image.create_empty(rim, rim, false, Image.FORMAT_RGBA8)
	for y in rim:
		for x in rim:
			var c := Color.WHITE
			if shape:
				var here := values[y * rim + x]
				var light_amount := 2.0 * here - values[y * rim + maxi(x - 1, 0)] - values[maxi(y - 1, 0) * rim + x]
				c = Color.from_hsv(0.0, 0.0, clampf(0.35 + here * 0.5 + light_amount * 1.5, 0.0, 1.0), smoothstep(0.0, 0.12, here))
			else:
				c.a = 1.0 - smoothstep(0.2, 1.0, (Vector2(x, y) * 2.0 / (rim - 1) - Vector2.ONE).length())
			image.set_pixel(x, y, c)
	return ImageTexture.create_from_image(image)


func _show_shape_settings() -> void:
	_hook("As stamp", "One click places the shape exactly once, at the height you set. \nOff: the ground grows for as long as you hold the mouse button.", stamps, func(w: bool) -> void:
		stamps = w
		show_later())
	if stamps:
		var s := _slider("Height" if active_tool == W.RAISE else "Depth", 0.5, 40.0, 0.1, stamp_height, "m", func(w: float) -> void: stamp_height = w, true)
		s.tooltip_text = "How much one click changes at the highest point of the shape."
	_slider_rotation = _slider("Rotation", 0.0, 360.0, 1.0, shape_rotation, "°", func(w: float) -> void: shape_rotation = w)
	_slider_rotation.tooltip_text = "Faster: Ctrl + Shift + mouse wheel in the 3D view"
	_hook("Rotate differently each time", "Rotates the shape randomly after each stroke so that no two mountains look alike.", shape_randomize, func(w: bool) -> void: shape_randomize = w)


## Paint and Tint only on flat or only on steep ground.
func _show_steepness() -> void:
	_hook("Only certain steepness", "Only paints where the ground is as steep as you set. 0° is level, 45° a steep slope.\nWhatever is affected lights up inside the brush circle.", only_steepness, func(w: bool) -> void:
		only_steepness = w
		show_later())
	if not only_steepness:
		return
	# The sliders push each other along so that "From" never exceeds "To".
	var slider: Array[HSlider] = []
	slider.append(_slider("From", 0.0, 90.0, 1.0, steepness_from, "°", func(w: float) -> void:
		steepness_from = w
		if steepness_to < w:
			slider[1].value = w))
	slider.append(_slider("To", 0.0, 90.0, 1.0, steepness_to, "°", func(w: float) -> void:
		steepness_to = w
		if steepness_from > w:
			slider[0].value = w))


func _show_grass() -> void:
	var scaling := EditorInterface.get_editor_scale()
	var list := ItemList.new()
	list.auto_height = true
	list.icon_mode = ItemList.ICON_MODE_TOP
	list.fixed_icon_size = Vector2i.ONE * int(56 * scaling)
	list.fixed_column_width = int(66 * scaling)
	list.add_theme_font_size_override(&"font_size", int(get_theme_font_size(&"main_size", &"EditorFonts") * 0.72))
	list.max_columns = 0
	list.same_column_width = true
	list.max_text_lines = 2
	list.add_item("Blades", _symbol("grass"))
	list.set_item_tooltip(0, "Drawn blades whose number, height and width you set freely.")
	for g in _grass_types:
		var i := list.add_item(g.name, _type_image(g))
		list.set_item_tooltip(i, "%s\nFinished model, about %s m high\n%s" % [g.name, String.num(g.custom_height(), 2).replace(".", ","), g.resource_path])
	list.select(_grass_types.find(grass_model) + 1)
	list.item_selected.connect(func(i: int) -> void: _choose_grass_model(_grass_types[i - 1] if i else null))
	_options.add_child(list)
	var create_new := Button.new()
	create_new.text = "+ Custom grass model …"
	create_new.tooltip_text = "One whole tuft per model, origin at its base, preferably under 200 triangles. Several are mixed.\nIf an image in the same folder has the same name as the model, it becomes the preview image."
	create_new.pressed.connect(func() -> void: _choose_foliage(false, _create_grass))
	_options.add_child(create_new)
	if grass_model:
		_show_grass_model()
		return
	var kinds := HBoxContainer.new()
	for kind: Array in [["Lawn", 24.0, 0.15, 2.0, 8.0], ["Meadow", 16.0, 0.4, 4.0, 5.0], ["Tall", TerrainData.GRASS_BLADES, TerrainData.GRASS_HEIGHT, TerrainData.GRASS_WIDTH, TerrainData.GRASS_TUFT]]:
		var k := Button.new()
		k.text = kind[0]
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.tooltip_text = "Sets the sliders below to match."
		k.pressed.connect(func() -> void:
			grass_blades = kind[1]
			grass_height = kind[2]
			grass_width = kind[3]
			grass_tuft = kind[4]
			show_later())
		kinds.add_child(k)
	_options.add_child(kinds)
	_slider("Density", 1.0, 60.0, 1.0, grass_blades, "blades", func(w: float) -> void: grass_blades = w, true).tooltip_text = "How many blades each tuft has.\nDense grass costs performance, especially on phones."
	_slider("Height", 0.05, 3.0, 0.05, grass_height, "m", func(w: float) -> void: grass_height = w, true).tooltip_text = "From 0.5 m it counts as tall grass in the game and triggers its signals."
	_slider("Width", 0.5, 30.0, 0.5, grass_width, "cm", func(w: float) -> void: grass_width = w, true).tooltip_text = "Width of a blade at the ground. Narrow blades look finer but need more density."
	_slider("Tufts", 0.5, 20.0, 0.5, grass_tuft, "/m²", func(w: float) -> void: grass_tuft = w, true).tooltip_text = "How many tufts stand on one square meter. More closes gaps between them."


## Chooses a model with its own size and the density that suits it.
func _choose_grass_model(g: TerrainGrassType) -> void:
	grass_model = g
	if g:
		model_density = clampf(g.density, 0.5, 20.0)
		model_height = snappedf(clampf(g.custom_height(), 0.05, 3.0), 0.05)
		model_width = 100.0
	show_later()


func _show_grass_model() -> void:
	_slider("Density", 0.5, 20.0, 0.5, model_density, "/m²", func(w: float) -> void: model_density = w, true).tooltip_text = "How many tufts stand on one square meter.\nDense grass costs performance, especially on phones."
	_slider("Height", 0.05, 3.0, 0.05, model_height, "m", func(w: float) -> void: model_height = w, true).tooltip_text = "The model scales as a whole. From 0.5 m it counts as tall grass in the game and triggers its signals."
	_slider("Width", 30.0, 300.0, 5.0, model_width, "%", func(w: float) -> void: model_width = w, true).tooltip_text = "Makes the tufts narrower or wider without changing their height."
	var more := Button.new()
	more.text = "More settings …"
	more.tooltip_text = "Change name, models, color, wind and bending in the inspector."
	more.pressed.connect(func() -> void:
		_make_grass_custom()
		EditorInterface.inspect_object(grass_model, "", true))
	_options.add_child(more)
	_show_origin(grass_model)


## Never change included types in the add-on folder, see _make_custom().
func _make_grass_custom() -> void:
	if not grass_model.resource_path.begins_with(TerrainGrassType.BUNDLED_GRASS):
		return
	var target := TerrainGrassType.CUSTOM_GRASS.path_join(grass_model.resource_path.get_file())
	DirAccess.make_dir_recursive_absolute(TerrainGrassType.CUSTOM_GRASS)
	if save(grass_model.duplicate(), target):
		grass_model = load(target)
		if is_instance_valid(_terrain):
			_terrain.rebuild()
		load_types()


func _create_grass(files: Array) -> void:
	var g := TerrainGrassType.new()
	var stem: String = files[0].resource_path.get_file().get_basename()
	g.name = stem.capitalize()
	g.models.assign(files)
	g.preview = Preview.next_to(files[0].resource_path)
	g.density = 5.0
	DirAccess.make_dir_recursive_absolute(TerrainGrassType.CUSTOM_GRASS)
	var target := "%s/%s.tres" % [TerrainGrassType.CUSTOM_GRASS, stem]
	var index := 2
	while FileAccess.file_exists(target):
		target = "%s/%s_%d.tres" % [TerrainGrassType.CUSTOM_GRASS, stem, index]
		index += 1
	if save(g, target):
		_choose_grass_model(load(target))
		load_types()


func _show_fixed_height() -> void:
	_hook("Fixed height", "Pulls the ground to a set height instead of the one where you start.\nMeasured from the terrain's origin.", use_fixed_height, func(w: bool) -> void:
		use_fixed_height = w
		show_later())
	if use_fixed_height:
		var s := _slider("Height", -30.0, 60.0, 0.05, fixed_height, "m", func(w: float) -> void: fixed_height = w)
		# High mountains and deep lakes are outside the slider range, typing and picking still work.
		s.allow_greater = true
		s.allow_lesser = true
		s.set_value_no_signal(fixed_height)
	var k := Button.new()
	k.text = "Now click in the terrain …" if picks_height else "Pick height"
	k.icon = get_theme_icon(&"ColorPick", &"EditorIcons")
	k.toggle_mode = true
	k.button_pressed = picks_height
	k.tooltip_text = "Then click in the terrain: the height there becomes the fixed height. Esc cancels."
	k.toggled.connect(func(on: bool) -> void:
		picks_height = on
		show_later())
	_options.add_child(k)


## Takes over a height from the terrain, see "picks_height".
func adopt_height(height: float) -> void:
	picks_height = false
	use_fixed_height = true
	fixed_height = snappedf(height, 0.05)
	show_later()


func _show_slope() -> void:
	_help.text = SLOPE[slope][1]
	var grid := GridContainer.new()
	grid.columns = 2
	var group := ButtonGroup.new()
	for shape: int in SLOPE:
		var k := Button.new()
		k.text = SLOPE[shape][0]
		k.tooltip_text = SLOPE[shape][1]
		k.toggle_mode = true
		k.button_group = group
		k.button_pressed = shape == slope
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			slope = shape as Brush.Slope
			setting_changed.emit()
			show_later())
		_highlight_choice(k)
		grid.add_child(k)
	_options.add_child(grid)


## First choose the slope, then its texture.
func _show_slope_textures() -> void:
	var a := _appearance() if _appearance() else TerrainAppearance.new()
	var kinds := a.slopes()
	var default_kind := a.default_slope if a.default_slope in kinds else 0
	var there := slopes.list if slopes else ([] as Array[Dictionary])
	if slope_index >= there.size():
		slope_index = -1
	if slope_index >= 0:
		slope_texture_index = there[slope_index].kind if there[slope_index].kind in kinds else default_kind
	elif slope_texture_index not in kinds:
		slope_texture_index = default_kind
	var choice := OptionButton.new()
	choice.fit_to_longest_item = false
	choice.clip_text = true
	choice.add_item("Please choose …" if there else "No slope on this map", 0)
	for index in there.size():
		var kind: int = there[index].kind if there[index].kind in kinds else default_kind
		choice.add_icon_item(_slope_image(a, kind, int(18 * EditorInterface.get_editor_scale())), "%d · %s · %d m high%s" % [index + 1, slopes.vicinity(index), maxi(roundi(there[index].high - there[index].deep), 1), " · mixed" if there[index].mixed else ""], index + 1)
	choice.select(slope_index + 1)
	choice.disabled = there.is_empty()
	choice.tooltip_text = "The slopes on this map, largest first. The selected one is outlined in the terrain.\nYou can also click in the terrain. Whatever shows as rock counts as a slope."
	choice.item_selected.connect(func(i: int) -> void: slope_chosen.emit(i - 1))
	_options.add_child(_labeled_row("Slope", choice))
	_options.add_child(_caption("Texture for slope %d" % (slope_index + 1) if slope_index >= 0 else "Textures"))
	var grid := GridContainer.new()
	grid.columns = 2
	var group := ButtonGroup.new()
	for kind: int in Import.selectable("slope", Array(kinds), [default_kind, slope_texture_index]):
		var k := Button.new()
		k.text = a.slope_name(kind)
		k.icon = _slope_image(a, kind, int(24 * EditorInterface.get_editor_scale()))
		k.tooltip_text = "Default for all slopes" if kind == default_kind else ""
		k.alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.clip_text = true
		k.toggle_mode = true
		k.button_group = group
		k.button_pressed = kind == slope_texture_index
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			slope_texture_index = kind
			if slope_index >= 0:
				slope_texture_requested.emit(kind)
			show_later())
		_highlight_choice(k)
		grid.add_child(k)
	_options.add_child(grid)
	if slope_index >= 0 and there[slope_index].kind >= 0:
		var back := Button.new()
		back.text = "Back to default"
		back.tooltip_text = "This slope follows the texture for all slopes again."
		back.pressed.connect(func() -> void: slope_texture_requested.emit(-1))
		_options.add_child(back)
	var all := Button.new()
	all.text = "Is default for all slopes" if slope_texture_index == default_kind else "Use as default for all slopes"
	all.disabled = slope_texture_index == default_kind
	all.tooltip_text = "Applies to every slope you have not given its own texture, on all maps with this look."
	all.pressed.connect(func() -> void: ground_requested.emit(TerrainData.Ground.ROCK, &"default_slope", slope_texture_index))
	_options.add_child(all)
	var create_new := Button.new()
	create_new.text = "+ Custom texture …"
	create_new.disabled = a.free_slope() < 0
	create_new.tooltip_text = "All %d slots are taken." % TerrainAppearance.SLOPE_MAX if create_new.disabled else "Your own rock face from a seamlessly tileable texture."
	create_new.pressed.connect(func() -> void: _choose_texture("Texture for slopes (seamlessly tileable)", _create_slope_texture))
	_options.add_child(create_new)
	if slope_texture_index >= TerrainAppearance.SLOPE_FIXED:
		_show_ground_settings(TerrainAppearance.SLOPE + slope_texture_index - TerrainAppearance.SLOPE_FIXED)
	elif slope_texture_index == 0:
		_show_ground_settings(TerrainData.Ground.ROCK, "Slope: " + a.slope_name(0))
	else:
		_show_ground_settings(TerrainAppearance.SLOPE_REPLACEMENT + slope_texture_index)


func _slope_image(a: TerrainAppearance, kind: int, size: int) -> Texture2D:
	if kind == 0:
		return _ground_image(TerrainData.Ground.ROCK, size)
	if kind >= TerrainAppearance.SLOPE_FIXED:
		return _ground_image(TerrainAppearance.SLOPE + kind - TerrainAppearance.SLOPE_FIXED, size)
	if a.read(TerrainAppearance.SLOPE_REPLACEMENT + kind, &"texture_image"):
		return _ground_image(TerrainAppearance.SLOPE_REPLACEMENT + kind, size)
	return _preview_image(load("res://addons/terrain_editor/grounds/slope_%s.res" % TerrainAppearance.SLOPE_KINDS[kind].file), size)


func _create_slope_texture(texture_image: Texture2D) -> void:
	var a := _appearance()
	var slot := a.free_slope() if a else TerrainAppearance.SLOPE
	var t := _ground_from_texture(texture_image)
	t.size = 6.0 # Rock faces look better with large tiles.
	slope_texture_index = slot - TerrainAppearance.SLOPE + TerrainAppearance.SLOPE_FIXED
	custom_ground_requested.emit(t, slot)
	if slope_index >= 0:
		slope_texture_requested.emit(slope_texture_index)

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
	if Import.Migration.is_pending():
		return # Otherwise the types would be created a second time in the new folder.
	var path := _import.cfg_path()
	_assets_time = FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0
	var before := [Import.orphaned.duplicate(), Import.hidden.duplicate()]
	_import.run(save)
	if _import.modified or before != [Import.orphaned, Import.hidden]:
		load_types()
		show_later()
		if is_instance_valid(_terrain):
			_terrain._type_changed()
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
	for t: Resource in _types + _foliage_types + _grass_types:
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


## For a type from the cfg, says what is defined there. That always wins over the toolbar.
func _show_origin(t: Resource) -> void:
	var mark: Dictionary = t.get_meta(&"asset", {}) if t else {}
	if mark.is_empty():
		return
	var text_row := Label.new()
	text_row.text = "From %s: %s" % [Import.FILE, ", ".join(mark.key)]
	text_row.tooltip_text = "[%s/%s]\nThe cfg determines these values, changes here will not last. Everything else can be set here." % [mark.kind, mark.ident]
	text_row.mouse_filter = Control.MOUSE_FILTER_STOP
	text_row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_row.modulate.a = 0.75
	_options.add_child(text_row)

#endregion

#region Object types

## Finds included and custom object types. Customized ones replace the original in its place.
## With only_new, the options are only rebuilt if types were really added or are missing. Every slider
## that saves a type reports a changed file and would otherwise be torn away from under the mouse.
func load_types(only_new := false) -> void:
	var previous := [_types.duplicate(), _zones.duplicate(), _areas.duplicate()]
	_types.clear()
	for file in _tres_files(BUNDLED):
		var t := load(BUNDLED.path_join(file)) as TerrainObjectType
		if t:
			_types.append(t.valid_revision())
	for file in _tres_files(CUSTOM_ITEMS):
		var t := load(CUSTOM_ITEMS.path_join(file)) as TerrainObjectType
		if t and not _types.has(t):
			_types.append(t)
	for w: int in ROWS:
		var so_far := (_row_type.get(w) as TerrainObjectType).valid_revision() if _row_type.get(w) else null
		var suitable_items := _type_for(w)
		_row_type[w] = so_far if so_far in suitable_items else (suitable_items[0] if suitable_items else null)
	if ROWS.has(active_tool) and type != _row_type[active_tool]:
		_choose_type(_row_type[active_tool])
	for i in scatter_types.size():
		scatter_types[i] = scatter_types[i].valid_revision()
	scatter_types.assign(scatter_types.filter(func(t: TerrainObjectType) -> bool: return _types.has(t)))
	if scatter_types.is_empty():
		scatter_types.assign(_types.filter(func(t: TerrainObjectType) -> bool: return t.resource_path.get_file() in ["7_flowers.tres", "8_stones.tres"]))
	_zones.clear()
	for file in _tres_files(ZONES):
		var z := load(ZONES.path_join(file)) as TerrainSpawnZone
		if z and not deleted.has(z):
			_zones.append(z)
	if not _zones.has(zone):
		zone = _zones[0] if _zones else null
	_areas.clear()
	for file in _tres_files(TerrainArea.CUSTOM_ITEMS):
		var g := load(TerrainArea.CUSTOM_ITEMS.path_join(file)) as TerrainArea
		if g and not deleted.has(g):
			_areas.append(g)
	if not _areas.has(area):
		area = _areas[0] if _areas else null
	var existing_item := _foliage_types.duplicate()
	_foliage_types.clear()
	for file in _tres_files(TerrainFoliageType.BUNDLED):
		var f := load(TerrainFoliageType.BUNDLED.path_join(file)) as TerrainFoliageType
		if f:
			_foliage_types.append(f.valid_revision())
	for file in _tres_files(TerrainFoliageType.CUSTOM_ITEMS):
		var f := load(TerrainFoliageType.CUSTOM_ITEMS.path_join(file)) as TerrainFoliageType
		if f and not _foliage_types.has(f):
			_foliage_types.append(f)
	foliage_chosen.assign(foliage_chosen.filter(func(f: TerrainFoliageType) -> bool: return _foliage_types.has(f)))
	if foliage_chosen.is_empty() and _foliage_types:
		foliage_chosen.append(_foliage_types[0])
	if not _foliage_types.has(foliage_active):
		foliage_active = foliage_chosen[-1] if foliage_chosen else null
	var existing_grass := _grass_types.duplicate()
	_grass_types.clear()
	for file in _tres_files(TerrainGrassType.BUNDLED_GRASS):
		var g := load(TerrainGrassType.BUNDLED_GRASS.path_join(file)) as TerrainGrassType
		if g:
			_grass_types.append(g.valid_revision())
	for file in _tres_files(TerrainGrassType.CUSTOM_GRASS):
		var g := load(TerrainGrassType.CUSTOM_GRASS.path_join(file)) as TerrainGrassType
		if g and not _grass_types.has(g):
			_grass_types.append(g)
	if grass_model and not _grass_types.has(grass_model):
		grass_model = null
	var existing := _decal_types.duplicate()
	_decal_types.clear()
	for file in _tres_files(TerrainDecalType.BUNDLED):
		var a := load(TerrainDecalType.BUNDLED.path_join(file)) as TerrainDecalType
		if a:
			_decal_types.append(a.valid_revision())
	for file in _tres_files(TerrainDecalType.CUSTOM_ITEMS):
		var a := load(TerrainDecalType.CUSTOM_ITEMS.path_join(file)) as TerrainDecalType
		if a and not _decal_types.has(a):
			_decal_types.append(a)
	if not _decal_types.has(decal_type):
		_choose_decal(_decal_types[0] if _decal_types else null)
	if ((ROWS.has(active_tool) or active_tool == W.SCATTER) and (not only_new or previous[0] != _types)) or (active_tool == W.ZONE and (not only_new or previous[1] != _zones)) \
			or (active_tool == W.AREA and (not only_new or previous[2] != _areas)) \
			or (active_tool == W.GRASS and existing_grass != _grass_types) or (active_tool == W.FOLIAGE and existing_item != _foliage_types) or (active_tool == W.DECAL and existing != _decal_types):
		_show_options()


func _tres_files(folder: String) -> Array:
	return Array(DirAccess.get_files_at(folder)).filter(func(d: String) -> bool: return d.get_extension() == "tres" and Import.is_selectable(folder.path_join(d))) if DirAccess.dir_exists_absolute(folder) else []


func _choose_type(t: TerrainObjectType) -> void:
	type = t
	if t:
		spacing = t.spacing
	if ROWS.has(active_tool):
		_row_type[active_tool] = t


## All types listed under this tool.
func _type_for(w: int) -> Array[TerrainObjectType]:
	return _types.filter(func(t: TerrainObjectType) -> bool: return t.group() == ROWS[w][0])


## The preview image of a type. If it is missing, a question mark is shown.
func _type_image(t: Resource) -> Texture2D:
	var image := Preview.image_of(t)
	return ImageTexture.create_from_image(image) if image else _symbol("no_image")


## Selection with preview images. On each click, "chosen" receives the type and whether it is now on.
func _type_list(types: Array[TerrainObjectType], on: Array, several: bool, chosen: Callable) -> ItemList:
	var scaling := EditorInterface.get_editor_scale()
	var list := ItemList.new()
	list.auto_height = true
	list.icon_mode = ItemList.ICON_MODE_TOP
	list.fixed_icon_size = Vector2i.ONE * int(56 * scaling)
	list.fixed_column_width = int(66 * scaling)
	list.add_theme_font_size_override(&"font_size", int(get_theme_font_size(&"main_size", &"EditorFonts") * 0.72)) # Otherwise longer names wrap in the middle of a word.
	list.max_columns = 0
	list.same_column_width = true
	list.max_text_lines = 2
	list.select_mode = ItemList.SELECT_TOGGLE if several else ItemList.SELECT_SINGLE
	for t in types:
		var i := list.add_item(t.name, _type_image(t))
		list.set_item_tooltip(i, "%s\n%s\n%s%s" % [t.name, "Joins without gaps" if t.kind == TerrainObjectType.Kind.CHAIN else ("Single, grows on slopes" if t.at_slope() else "Single, spacing about %s m" % String.num(t.spacing, 1).replace(".", ",")),
				t.resource_path, "" if Preview.path_of(t) else "\nThe preview image is still missing."])
		if t in on:
			list.select(i, not several)
	if several:
		list.multi_selected.connect(func(i: int, is_on: bool) -> void: chosen.call(types[i], is_on))
	else:
		list.item_selected.connect(func(i: int) -> void: chosen.call(types[i], true))
	return list


func _show_types() -> void:
	var list := _type_list(_type_for(active_tool), [type], false, func(t: TerrainObjectType, _on: bool) -> void:
		_choose_type(t)
		setting_changed.emit()
		_show_options.call_deferred())
	_types_list = list
	_options.add_child(list)
	var details: Array = ROWS[active_tool]
	var create_new := Button.new()
	create_new.text = details[1]
	create_new.tooltip_text = "First choose the models, then a preview image. If an image in the same folder has the same name as the model, it is used automatically.\nWhat the models must meet is described in addons/terrain_editor/MODELS.md."
	create_new.pressed.connect(func() -> void: _choose_models("Models for %s (several are mixed)" % details[2], true, func(paths: PackedStringArray) -> void: _create_type(paths, details[0])))
	_options.add_child(create_new)
	if type == null:
		return
	if active_tool == W.TREE:
		_show_tree()
	elif type.kind == TerrainObjectType.Kind.SINGLE:
		_slider("Spacing", 0.5, 15.0, 0.1, spacing, "m", func(w: float) -> void: spacing = w)
		_slider("Rows", 1, 5, 1, rows, "×", func(w: float) -> void: rows = int(w))
	else:
		var axis := OptionButton.new()
		for name_: String in ["Longer side", "X", "Z"]:
			axis.add_item(name_)
		axis.select(type.long_axis)
		axis.tooltip_text = "Which side of the model follows the line. If the pieces lie crosswise, change it here."
		axis.item_selected.connect(func(i: int) -> void: _change_type(&"long_axis", i))
		_options.add_child(_labeled_row("Lengthwise", axis))
	if type.spans:
		_slider("Arch", 0.0, 25.0, 1.0, type.arch * 100.0, "%", func(w: float) -> void: _change_type(&"arch", w / 100.0)).tooltip_text = "How far the middle rises, relative to the length of the bridge. 0 is straight."
	_show_preview()
	_show_models()


func _show_tree() -> void:
	_slider_size = _slider("Size", 20.0, 300.0, 5.0, tree_size, "%", func(w: float) -> void: tree_size = w, true)
	_slider_size.tooltip_text = "Faster: Ctrl + mouse wheel in the 3D view"
	_slider_rotation = _slider("Rotation", 0.0, 360.0, 1.0, tree_rotation, "°", func(w: float) -> void: tree_rotation = w)
	_slider_rotation.tooltip_text = "Faster: Ctrl + Shift + mouse wheel in the 3D view"
	_hook("Vary each one", "Rotates each tree randomly, makes it slightly larger or smaller and switches models. Off: all are placed exactly as set.", tree_randomize, func(w: bool) -> void:
		tree_randomize = w
		randomize_tree()
		show_later())
	if tree_randomize or type.scenes.size() < 2:
		return
	var model := OptionButton.new()
	model.fit_to_longest_item = false
	model.clip_text = true
	for scene in type.scenes:
		model.add_item(scene.resource_path.get_file().get_basename().capitalize() if scene else "(missing)")
	model.select(tree_model % type.scenes.size())
	model.item_selected.connect(func(i: int) -> void:
		tree_model = i
		setting_changed.emit())
	_options.add_child(_labeled_row("Model", model))


## The preview image of the chosen type, for replacing it.
func _show_preview() -> void:
	var path := Preview.path_of(type)
	var k := Button.new()
	k.text = path.get_file() if path else "Missing, please choose …"
	k.icon = _type_image(type)
	k.add_theme_constant_override(&"icon_max_width", int(24 * EditorInterface.get_editor_scale()))
	k.clip_text = true
	k.alignment = HORIZONTAL_ALIGNMENT_LEFT
	k.tooltip_text = "Change the preview image for the selection, in any image format.\n" + path
	k.pressed.connect(func() -> void: _choose_preview("Choose preview image for %s" % type.name, func(create_new: String) -> void: _change_type(&"preview", create_new)))
	_options.add_child(_labeled_row("Preview", k))


func _choose_preview(heading: String, afterwards: Callable) -> void:
	_open_dialog(heading, false, ", ".join(Preview.EXTENSIONS.map(func(e: String) -> String: return "*." + e)), "Images", func(paths: PackedStringArray) -> void:
		if Preview.read(paths[0]) == null:
			_report("%s could not be read as an image." % paths[0].get_file(), true)
			return
		afterwards.call(paths[0]))


func _change_type(what: StringName, value: Variant) -> void:
	_make_custom()
	type_requested.emit(type, what, value)


## The models of the chosen type with buttons to replace and remove them.
func _show_models() -> void:
	_options.add_child(_caption("Models: " + type.name))
	for i in type.scenes.size():
		var scene := type.scenes[i]
		var text_row := HBoxContainer.new()
		var k := Button.new()
		k.text = scene.resource_path.get_file() if scene else "(missing)"
		k.clip_text = true
		k.alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.icon = get_theme_icon(&"Load", &"EditorIcons")
		k.tooltip_text = "Replace with another model. Objects already placed change too.\n" + (scene.resource_path if scene else "")
		k.pressed.connect(func() -> void: _choose_models("Replace model", false, func(paths: PackedStringArray) -> void: _replace_model(i, paths[0])))
		text_row.add_child(k)
		if type.scenes.size() > 1:
			text_row.add_child(_small_button("Remove", "Stop using this model", func() -> void:
				var rest := type.scenes.duplicate()
				rest.remove_at(i)
				_change_models(rest)))
		_options.add_child(text_row)
	var added := Button.new()
	added.text = "+ Add model …"
	added.tooltip_text = "More variants. They are mixed randomly, also in objects already placed."
	added.pressed.connect(func() -> void: _choose_models("Add models", true, _add_models))
	_options.add_child(added)
	var original := _original()
	if original and original.scenes != type.scenes:
		var back := Button.new()
		back.text = "Restore original"
		back.pressed.connect(func() -> void: _change_models(original.scenes.duplicate()))
		_options.add_child(back)
	var more := Button.new()
	more.text = "More settings …"
	more.tooltip_text = "Change name, chain or single, randomness and collision in the inspector."
	more.pressed.connect(func() -> void:
		_make_custom()
		EditorInterface.inspect_object(type, "", true))
	_options.add_child(more)
	_show_origin(type)


func _original() -> TerrainObjectType:
	var path := BUNDLED.path_join(type.resource_path.get_file())
	return load(path) as TerrainObjectType if type.resource_path != path and ResourceLoader.exists(path) else null


func _choose_models(heading: String, several: bool, afterwards: Callable) -> void:
	_open_dialog(heading, several, "*.tscn, *.scn, *.glb, *.gltf", "Scenes and models", afterwards)


#region Decals and tint

func _choose_decal(t: TerrainDecalType) -> void:
	decal_type = t
	if t:
		sizes[W.DECAL] = t.size


func _show_decal() -> void:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		var warning := Label.new()
		warning.text = "The Compatibility renderer does not show decals. Use Forward+ or Mobile."
		warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warning.modulate = Color(1.0, 0.8, 0.4)
		_options.add_child(warning)
	var list := ItemList.new()
	list.auto_height = true
	list.fixed_icon_size = Vector2i.ONE * int(24 * EditorInterface.get_editor_scale())
	for t in _decal_types:
		var i := list.add_item(t.name, _preview_image(t.images[0], 48) if t.images and t.images[0] else null)
		if t == decal_type:
			list.select(i)
	list.item_selected.connect(func(i: int) -> void:
		_choose_decal(_decal_types[i])
		setting_changed.emit()
		show_later())
	_options.add_child(list)
	var create_new := Button.new()
	create_new.text = "+ Custom images …"
	create_new.tooltip_text = "New type from images with a transparent background. Several are mixed."
	create_new.pressed.connect(func() -> void: _choose_foliage(true, _create_decal))
	_options.add_child(create_new)
	if decal_type == null:
		return
	_slider_size = _slider("Size", 0.1, 10.0, 0.05, sizes[W.DECAL], "m", func(w: float) -> void: sizes[W.DECAL] = w, true)
	_slider_size.tooltip_text = "Faster: Ctrl + mouse wheel in the 3D view"
	_slider("Scattering", 0.0, 5.0, 0.1, dispersion, "m", func(w: float) -> void: dispersion = w).tooltip_text = "0 sticks it exactly under the mouse. Above that, the images spread randomly around it."
	_options.add_child(_caption("Type: " + decal_type.name))
	_slider("Opacity", 0.05, 1.0, 0.05, decal_type.opacity, "", func(w: float) -> void: _change_decal(&"opacity", w))
	for i in decal_type.images.size():
		var image := decal_type.images[i]
		var text_row := HBoxContainer.new()
		var k := Button.new()
		k.text = image.resource_path.get_file() if image else "(missing)"
		k.icon = _preview_image(image, 32) if image else null
		k.clip_text = true
		k.alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.tooltip_text = "Replace with your own image. Decals already placed change too."
		k.pressed.connect(func() -> void: _choose_foliage(true, func(files: Array) -> void:
			var newly_found: Array = decal_type.images.duplicate()
			newly_found[i] = files[0]
			_change_decal(&"images", newly_found), false))
		text_row.add_child(k)
		if decal_type.images.size() > 1:
			text_row.add_child(_small_button("Remove", "Stop using this image", func() -> void:
				var rest: Array = decal_type.images.duplicate()
				rest.remove_at(i)
				_change_decal(&"images", rest)))
		_options.add_child(text_row)
	var added := Button.new()
	added.text = "+ Add image …"
	added.pressed.connect(func() -> void: _choose_foliage(true, func(files: Array) -> void:
		var more_: Array = decal_type.images.duplicate()
		more_.append_array(files)
		_change_decal(&"images", more_)))
	_options.add_child(added)
	var more := Button.new()
	more.text = "More settings …"
	more.tooltip_text = "Change color, rotation, drag direction, wet gloss, spacing and view distance in the inspector."
	more.pressed.connect(func() -> void:
		_make_decal_custom()
		EditorInterface.inspect_object(decal_type, "", true))
	_options.add_child(more)
	_show_origin(decal_type)


func _change_decal(what: StringName, value: Variant) -> void:
	_make_decal_custom()
	decal_requested.emit(decal_type, what, value)


func _make_decal_custom() -> void:
	var old := decal_type
	if not old.resource_path.begins_with(TerrainDecalType.BUNDLED):
		return
	var target := TerrainDecalType.CUSTOM_ITEMS.path_join(old.resource_path.get_file())
	DirAccess.make_dir_recursive_absolute(TerrainDecalType.CUSTOM_ITEMS)
	if not save(old.duplicate(), target):
		return
	decal_type = load(target)
	_decal_types[_decal_types.find(old)] = decal_type
	if is_instance_valid(_terrain):
		_terrain.rebuild()


func _create_decal(files: Array) -> void:
	var t := TerrainDecalType.new()
	var stem: String = files[0].resource_path.get_file().get_basename()
	t.name = stem.capitalize()
	t.images.assign(files)
	DirAccess.make_dir_recursive_absolute(TerrainDecalType.CUSTOM_ITEMS)
	var target := "%s/%s.tres" % [TerrainDecalType.CUSTOM_ITEMS, stem]
	var index := 2
	while FileAccess.file_exists(target):
		target = "%s/%s_%d.tres" % [TerrainDecalType.CUSTOM_ITEMS, stem, index]
		index += 1
	if save(t, target):
		_choose_decal(load(target))
		load_types()


func _preview_image(texture_image: Texture2D, size: int) -> Texture2D:
	var image: Image = texture_image.get_image().duplicate() if texture_image.get_image() else null
	if image == null or (image.is_compressed() and image.decompress() != OK):
		return null
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


func _show_tint() -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	for name_: String in TONES:
		var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		image.fill(TONES[name_])
		var k := Button.new()
		k.text = name_
		k.icon = ImageTexture.create_from_image(image)
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			tint_color = TONES[name_]
			show_later())
		grid.add_child(k)
	_options.add_child(grid)
	var choice := ColorPickerButton.new()
	choice.color = tint_color
	choice.edit_alpha = false
	choice.custom_minimum_size.y = 28 * EditorInterface.get_editor_scale()
	choice.color_changed.connect(func(c: Color) -> void: tint_color = c)
	_options.add_child(_labeled_row("Color", choice))
	var box := HBoxContainer.new()
	var shape := Button.new()
	shape.text = shape_name if shape_image else "Custom image …"
	shape.clip_text = true
	shape.size_flags_horizontal = SIZE_EXPAND_FILL
	shape.tooltip_text = "Custom brush shape: bright, opaque parts of the image add color, dark or transparent ones do not."
	shape.pressed.connect(func() -> void:
		_open_dialog("Choose image for the brush shape", false, "*.png, *.jpg, *.jpeg, *.webp, *.tga, *.bmp, *.svg", "Images",
			func(paths: PackedStringArray) -> void: _take_shape(paths[0])))
	box.add_child(shape)
	if shape_image:
		box.add_child(_small_button("Remove", "Back to the soft circle", func() -> void:
			shape_image = null
			show_later()))
	_options.add_child(_labeled_row("Shape", box))


func _take_shape(path: String) -> void:
	var t := load(path) as Texture2D
	var image: Image = t.get_image().duplicate() if t and t.get_image() else null
	if image == null or (image.is_compressed() and image.decompress() != OK):
		_report("%s cannot be used as a brush shape." % path.get_file(), true)
		return
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	# The ground only stores a color every 50 cm, the shape needs no more resolution than that.
	image.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	shape_image = image
	shape_name = path.get_file()
	show_later()

#endregion

#region Water depth

func _water_kind() -> int:
	return { W.RIVER: TerrainData.WaterKind.RIVER, W.LAKE: TerrainData.WaterKind.LAKE, W.SEA: TerrainData.WaterKind.SEA }[active_tool]


func _is_pond() -> bool:
	return pond and active_tool == W.LAKE


func _depth_now() -> Dictionary:
	return pond_depth if _is_pond() else depths[active_tool]


## Lake or pond, plus ready-made presets and what defines a pond.
func _show_pond() -> void:
	_options.add_child(_labeled_row("Kind", _toggle_button([
		["Lake", "Flat shore, with sand if you like.", not pond, func() -> void: pond = false],
		["Pond", "Steep walls with the texture of your slopes and a dark bed.", pond, func() -> void: pond = true]])))
	if not pond:
		return
	var templates := []
	for v: Array in Brush.PONDS:
		templates.append([v[0], v[1], pond_clear == v[2] and is_equal_approx(pond_edge, v[3]) and pond_bed == v[4], func() -> void:
			pond_clear = v[2]
			pond_edge = v[3]
			pond_bed = v[4]])
	_options.add_child(_labeled_row("Preset", _toggle_button(templates)))
	_options.add_child(_labeled_row("Bed", _toggle_button([
		["Forest floor", "Dark green with leaves.", pond_bed == Brush.Bed.FOREST_FLOOR, func() -> void: pond_bed = Brush.Bed.FOREST_FLOOR],
		["Mud", "Almost black.", pond_bed == Brush.Bed.MUD, func() -> void: pond_bed = Brush.Bed.MUD]])))
	_hook("Clear water", "On: you can see the walls and the bed.\nOff: blue water like a lake.", pond_clear, func(w: bool) -> void:
		pond_clear = w
		show_later())
	_slider("Rock rim", TerrainData.POND_EDGE_MIN, TerrainData.POND_EDGE_MAX, 0.1, pond_edge, "m", func(w: float) -> void:
		pond_edge = w
		_show_depths_hint()).tooltip_text = "How high the wall stands above the water. If you start inside a pond, its rim still applies."


func _show_depth() -> void:
	var t := _depth_now()
	var max_count: float = Brush.MAX_DEPTH[_water_kind()]
	var choice := OptionButton.new()
	choice.add_item("Fixed value")
	choice.add_item("Variable (from – to)")
	choice.add_item("Natural variation")
	choice.select(t.mode)
	choice.tooltip_text = "Fixed: equally deep everywhere.\nVariable: alternates between shallow and deep spots.\nNatural: uneven bed around the value you set."
	choice.item_selected.connect(func(i: int) -> void:
		t.mode = i
		show_later())
	_options.add_child(_labeled_row("Depth", choice))
	var assign := func(what: StringName) -> Callable:
		return func(w: float) -> void:
			t[what] = w
			_show_depths_hint()
	if t.mode == Brush.Depth.FROM_TO:
		_slider("From", Brush.MIN_DEPTH, max_count, 0.5, t.of, "m", assign.call(&"of"))
		_slider("To", Brush.MIN_DEPTH, max_count, 0.5, t.until, "m", assign.call(&"until"))
	else:
		_slider("meters", Brush.MIN_DEPTH, max_count, 0.5, t.depth, "m", assign.call(&"depth"))
	if t.mode == Brush.Depth.NATURAL:
		_slider("Varies", 10, 50, 5, t.variation_amount, "%", assign.call(&"variation_amount")).tooltip_text = "How far the bed deviates up and down, at most to the allowed depth."
	if active_tool == W.RIVER:
		_slider("Current", 0.0, 4.0, 0.1, t.get("current", 1.0), "m/s", assign.call(&"current")).tooltip_text = "How fast the river flows in the middle. It carries characters and floating things along.\n0 is still water. It flows faster on slopes by itself.\nDrag along an existing river again to change it."
	if not _is_pond():
		_hook("Shore stays walkable", "On: flatter than 45°, so you can get out of the water again.\nOff: steep shore, but very deep even in narrow water.", t.walkable, func(w: bool) -> void:
			t.walkable = w
			_show_depths_hint())
	_depths_hint = Label.new()
	_depths_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_options.add_child(_depths_hint)
	_show_depths_hint()


## Says how wide the water has to be for the desired depth.
func _show_depths_hint() -> void:
	if not is_instance_valid(_depths_hint) or not depths.has(active_tool):
		return
	var t := _depth_now()
	var max_count: float = Brush.MAX_DEPTH[_water_kind()]
	var deep: float = maxf(t.of, t.until) if t.mode == Brush.Depth.FROM_TO else t.depth
	if t.mode == Brush.Depth.NATURAL:
		deep = minf(deep * (1.0 + t.variation_amount / 100.0), max_count)
	var width := Brush.required_width(deep, _water_kind(), t.walkable, pond_edge if _is_pond() else Brush.SHORE)
	_depths_hint.text = "For a depth of %s m, paint at least %d m wide." % [String.num(deep, 1).trim_suffix(".0").replace(".", ","), ceili(width)]
	var too_narrow: bool = active_tool == W.RIVER and sizes[active_tool] < width
	if too_narrow:
		_depths_hint.text += " The river is narrower right now and becomes shallower."
	_depths_hint.modulate = Color(1.0, 0.8, 0.4) if too_narrow else Color(1, 1, 1, 0.75)

#endregion

#region Foliage

func _show_foliage() -> void:
	var list := ItemList.new()
	list.auto_height = true
	list.select_mode = ItemList.SELECT_TOGGLE
	list.fixed_icon_size = Vector2i.ONE * int(18 * EditorInterface.get_editor_scale())
	list.tooltip_text = "Click to select or deselect. All selected ones are painted together."
	for f in _foliage_types:
		var i := list.add_item(f.name, _symbol("lake" if f.where == TerrainFoliageType.Wo.UNDER_WATER else "foliage"))
		if foliage_chosen.has(f):
			list.select(i, false)
	list.multi_selected.connect(func(i: int, on: bool) -> void:
		if on:
			foliage_chosen.append(_foliage_types[i])
			foliage_active = _foliage_types[i]
		else:
			foliage_chosen.erase(_foliage_types[i])
			if foliage_active == _foliage_types[i]:
				foliage_active = foliage_chosen[-1] if foliage_chosen else null
		show_later())
	_options.add_child(list)
	var create_new := HBoxContainer.new()
	for kind: Array in [["+ Image …", "Your own plant from an image with a transparent background.", true], ["+ Model …", "Your own plant from small 3D models.", false]]:
		var k := Button.new()
		k.text = kind[0]
		k.tooltip_text = "New type: " + kind[1] + " Several are mixed."
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void: _choose_foliage(kind[2], func(files: Array) -> void: _create_foliage(files, kind[2])))
		create_new.add_child(k)
	_options.add_child(create_new)
	if foliage_active == null:
		return
	_options.add_child(_caption("Type: " + foliage_active.name))
	var density := _slider("Per m²", 0.1, 100.0, 0.1, foliage_active.density, "", func(w: float) -> void:
		_change_foliage(&"density", w)
		_show_density_hint(), true)
	density.tooltip_text = "Plants per square meter at full brush density. You can type values beyond the slider.\nVery dense growth costs performance, especially on phones. A shorter view distance makes up for it."
	density.allow_greater = true
	density.set_value_no_signal(foliage_active.density)
	_density_hint = Label.new()
	_density_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_density_hint.modulate = Color(1.0, 0.8, 0.4)
	_options.add_child(_density_hint)
	_show_density_hint()
	if foliage_active.images:
		_slider("Height", 0.05, 3.0, 0.05, foliage_active.image_height, "m", func(w: float) -> void: _change_foliage(&"image_height", w))
	_slider("Wind", 0.0, 1.0, 0.05, foliage_active.wind, "", func(w: float) -> void: _change_foliage(&"wind", w))
	for kind: Array in [[&"models", foliage_active.models, false], [&"images", foliage_active.images, true]]:
		var source: Array = kind[1]
		for i in source.size():
			var text_row := HBoxContainer.new()
			var k := Button.new()
			k.text = source[i].resource_path.get_file() if source[i] else "(missing)"
			k.clip_text = true
			k.alignment = HORIZONTAL_ALIGNMENT_LEFT
			k.size_flags_horizontal = SIZE_EXPAND_FILL
			k.icon = get_theme_icon(&"Load", &"EditorIcons")
			k.tooltip_text = "Replace. What is already painted changes too."
			k.pressed.connect(func() -> void: _choose_foliage(kind[2], func(files: Array) -> void:
				var list_new: Array = foliage_active.get(kind[0]).duplicate()
				list_new[i] = files[0]
				_change_foliage(kind[0], list_new), false))
			text_row.add_child(k)
			if foliage_active.models.size() + foliage_active.images.size() > 1:
				text_row.add_child(_small_button("Remove", "Stop using this", func() -> void:
					var rest: Array = foliage_active.get(kind[0]).duplicate()
					rest.remove_at(i)
					_change_foliage(kind[0], rest)))
			_options.add_child(text_row)
	var added := HBoxContainer.new()
	for kind: Array in [["+ Add image …", &"images", true], ["+ Add model …", &"models", false]]:
		var k := Button.new()
		k.text = kind[0]
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void: _choose_foliage(kind[2], func(files: Array) -> void:
			var more_: Array = foliage_active.get(kind[1]).duplicate()
			more_.append_array(files)
			_change_foliage(kind[1], more_)))
		added.add_child(k)
	_options.add_child(added)
	var more := Button.new()
	more.text = "More settings …"
	more.tooltip_text = "Change name, size, color, shadow, view distance and location in the inspector."
	more.pressed.connect(func() -> void:
		_make_foliage_custom()
		EditorInterface.inspect_object(foliage_active, "", true))
	_options.add_child(more)
	_show_origin(foliage_active)


## Says how many plants can stand around the camera if there are many.
func _show_density_hint() -> void:
	var surrounding := foliage_active.density * PI * foliage_active.view_distance * foliage_active.view_distance
	_density_hint.visible = surrounding > 100000.0
	_density_hint.text = "Up to %d,000 plants within view distance. For phones, reduce the view distance or paint more thinly." % roundi(surrounding / 1000.0)


func _change_foliage(what: StringName, value: Variant) -> void:
	_make_foliage_custom()
	foliage_requested.emit(foliage_active, what, value)


## Included types stay untouched, the change goes into a copy in the user's own folder.
func _make_foliage_custom() -> void:
	var old := foliage_active
	if not old.resource_path.begins_with(TerrainFoliageType.BUNDLED):
		return
	var target := TerrainFoliageType.CUSTOM_ITEMS.path_join(old.resource_path.get_file())
	DirAccess.make_dir_recursive_absolute(TerrainFoliageType.CUSTOM_ITEMS)
	if not save(old.duplicate(), target):
		return
	foliage_active = load(target)
	for list: Array in [_foliage_types, foliage_chosen]:
		if list.has(old):
			list[list.find(old)] = foliage_active
	if is_instance_valid(_terrain):
		_terrain.rebuild()


func _choose_foliage(image: bool, afterwards: Callable, several := true) -> void:
	var finished := func(paths: PackedStringArray) -> void:
		var files := []
		for path in paths:
			var r := load(path)
			if image and r is Texture2D:
				if _enable_mipmaps(path):
					r = load(path)
				var content: Image = r.get_image().duplicate() if r.get_image() else null
				if content and (not content.is_compressed() or content.decompress() == OK) and content.detect_alpha() == Image.ALPHA_NONE:
					_report("%s has no transparent background and appears as a rectangle." % path.get_file())
				files.append(r)
			elif not image and r is PackedScene:
				var template := Template.new(r)
				for hint in template.check(false, false):
					_report("%s %s." % [path.get_file(), hint], template.meshes.is_empty())
				if template.triangles() > 500:
					_report("%s has %d triangles. For dense growth, no more than 200 are recommended." % [path.get_file(), template.triangles()])
				if template.meshes:
					files.append(r)
			else:
				_report("%s does not fit here." % path.get_file(), true)
		if files:
			afterwards.call(files)
	if image:
		_open_dialog("Choose images with a transparent background", several, "*.png, *.webp, *.tga, *.svg", "Images", finished)
	else:
		_open_dialog("Choose small plant models", several, "*.tscn, *.scn, *.glb, *.gltf", "Scenes and models", finished)


func _create_foliage(files: Array, image: bool) -> void:
	var f := TerrainFoliageType.new()
	var stem: String = files[0].resource_path.get_file().get_basename()
	f.name = stem.capitalize()
	if image:
		f.images.assign(files)
	else:
		f.models.assign(files)
	DirAccess.make_dir_recursive_absolute(TerrainFoliageType.CUSTOM_ITEMS)
	var target := "%s/%s.tres" % [TerrainFoliageType.CUSTOM_ITEMS, stem]
	var index := 2
	while FileAccess.file_exists(target):
		target = "%s/%s_%d.tres" % [TerrainFoliageType.CUSTOM_ITEMS, stem, index]
		index += 1
	if save(f, target):
		foliage_active = load(target)
		foliage_chosen = [foliage_active] as Array[TerrainFoliageType]
		load_types()

#endregion


## Selection for the scatter brush, several possible.
func _show_scattering() -> void:
	for at_slope: bool in [false, true]:
		if at_slope:
			_options.add_child(_caption("For slopes"))
		var suitable_items := _types.filter(func(t: TerrainObjectType) -> bool: return t.kind == TerrainObjectType.Kind.SINGLE and t.at_slope() == at_slope)
		var list := _type_list(suitable_items, scatter_types, true, func(t: TerrainObjectType, on: bool) -> void:
			scatter_types.erase(t)
			if on:
				scatter_types.append(t)
			setting_changed.emit())
		list.tooltip_text = "Click to select or deselect. All selected ones are mixed."
		_options.add_child(list)
	var create_new := Button.new()
	create_new.text = "+ Custom type …"
	create_new.tooltip_text = "Your own models for scattering, e.g. mushrooms, shells or tree stumps. Several are mixed."
	create_new.pressed.connect(func() -> void: _choose_models("Models for scattering", true, func(paths: PackedStringArray) -> void: _create_type(paths, K.OTHER, true)))
	_options.add_child(create_new)
	var hanging := Button.new()
	hanging.text = "+ Custom type for slopes …"
	hanging.tooltip_text = "Your own models that grow out of a wall. The model's +Z must point away from the slope.\nFor clinging plants such as ivy, then change the location under “Flowers” in “More settings …”."
	hanging.pressed.connect(func() -> void: _choose_models("Models for slopes", true, func(paths: PackedStringArray) -> void: _create_type(paths, K.PLANT, true, true)))
	_options.add_child(hanging)
	_hook("Only where it fits", "Leaves paths and water clear. On slopes from about 37° only the types for slopes grow, all others only on flatter meadow, forest floor and sand.", only_suitable, func(w: bool) -> void: only_suitable = w)


#region Spawn zones

## Toggle between painting and erasing.
func _show_paint_or_erase(symbol: String, tap_paint: String, tap_erase: String) -> void:
	var choice := HBoxContainer.new()
	var group := ButtonGroup.new()
	for way: bool in [false, true]:
		var k := Button.new()
		k.text = "Erase" if way else "Paint"
		k.icon = _symbol("eraser" if way else symbol)
		k.add_theme_constant_override(&"icon_max_width", int(18 * EditorInterface.get_editor_scale()))
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.toggle_mode = true
		k.button_group = group
		k.button_pressed = way == zone_erase
		k.tooltip_text = tap_erase if way else tap_paint
		k.pressed.connect(func() -> void:
			zone_erase = way
			setting_changed.emit())
		_highlight_choice(k)
		choice.add_child(k)
	_options.add_child(choice)


## List with color, name and trash can. "choose_" receives the clicked entry.
func _show_zone_list(entries: Array, chosen: Resource, tap_remove: String, choose_: Callable) -> void:
	if entries.is_empty():
		return
	var list := Tree.new()
	list.hide_root = true
	list.scroll_vertical_enabled = false
	list.scroll_horizontal_enabled = false
	list.allow_search = false
	_options.add_child(list)
	var root_node := list.create_item()
	for z: Resource in entries:
		var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		image.fill(z.color)
		var entry_line := list.create_item(root_node)
		entry_line.set_text(0, z.name)
		entry_line.set_icon(0, ImageTexture.create_from_image(image))
		entry_line.set_metadata(0, z)
		entry_line.add_button(0, get_theme_icon(&"Remove", &"EditorIcons"), -1, false, tap_remove)
		if z == chosen:
			entry_line.select(0)
	list.item_selected.connect(func() -> void:
		choose_.call(list.get_selected().get_metadata(0))
		zone_erase = false
		_show_options.call_deferred())
	# Only after the click, because deleting rebuilds the list.
	list.button_clicked.connect(func(entry_line: TreeItem, _column: int, _id: int, _mouse: int) -> void:
		zone_removal_requested.emit.call_deferred(entry_line.get_metadata(0)))


func _show_zones() -> void:
	_show_paint_or_erase("zone", "Paints the selected zone.", "Removes any zone under the brush. Also works with Shift while painting.")
	_show_zone_list(_zones, zone, "Delete the zone, including everything painted with it.\nUndo brings it back.", func(z: TerrainSpawnZone) -> void: zone = z)
	var create_new := Button.new()
	create_new.text = "+ New zone …"
	create_new.tooltip_text = "Choose the scenes of the monsters that should live here."
	create_new.pressed.connect(func() -> void: _choose_monster("Monsters for the new zone", _create_zone))
	_options.add_child(create_new)
	if zone == null:
		return
	_options.add_child(_caption("Zone: " + zone.name))
	var field := LineEdit.new()
	field.text = zone.name
	var meant := zone
	var finished := func(_text := "") -> void:
		var text := field.text.strip_edges()
		if text and text != meant.name:
			zone_requested.emit(meant, &"name", text)
	field.text_submitted.connect(finished)
	field.focus_exited.connect(finished)
	_options.add_child(_labeled_row("Name", field))
	for i in zone.monster.size():
		_show_monster(i)
	var added := Button.new()
	added.text = "+ Add monster …"
	added.pressed.connect(func() -> void: _choose_monster("Add monsters", func(paths: PackedStringArray) -> void:
		var list := meant.monster.duplicate()
		list.append_array(_load_monster(paths))
		zone_requested.emit(meant, &"monster", list)))
	_options.add_child(added)
	_slider("Count", 1, 40, 1, zone.max_count, "", func(w: float) -> void: zone_requested.emit(meant, &"max_count", int(w))).tooltip_text = "The maximum number present around the player at the same time."
	_slider("Respawn", 0, 120, 1, zone.respawn_time, "s", func(w: float) -> void: zone_requested.emit(meant, &"respawn_time", w)).tooltip_text = "Waiting time until a new monster replaces one that was defeated or removed by the game."
	_hook("Filled from the start", "At game start the full number is already spread over the whole zone, even right in front of the character.\nThe monsters stay no matter how far away the character is. Defeated ones are still replaced, but not before the character's eyes.", zone.from_the_start,
			func(w: bool) -> void: zone_requested.emit(meant, &"from_the_start", w))
	var more := Button.new()
	more.text = "More settings …"
	more.tooltip_text = "Change color, distances, group size and required space in the inspector."
	more.pressed.connect(func() -> void: EditorInterface.inspect_object(meant, "", true))
	_options.add_child(more)


func _show_monster(i: int) -> void:
	var z := zone
	var e := z.monster[i]
	if e == null:
		return
	var text_row := HBoxContainer.new()
	var l := Label.new()
	l.text = (e.scene.resource_path.get_file().get_basename().capitalize() if e.scene else "(missing)") + (" ~" if e.in_water else "")
	l.tooltip_text = "Appears on the water" if e.in_water else "Appears on land"
	l.mouse_filter = MOUSE_FILTER_PASS
	l.clip_text = true
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	text_row.add_child(l)
	var frequent := SpinBox.new()
	frequent.min_value = 0.5
	frequent.max_value = 10.0
	frequent.step = 0.5
	frequent.value = e.frequency
	frequent.tooltip_text = "Frequency: 10 appears ten times as often as 1."
	frequent.value_changed.connect(func(w: float) -> void: _change_monster(z, i, &"frequency", w))
	text_row.add_child(frequent)
	var water := _small_button("Node3D", "On land or on the water", func() -> void:
		_change_monster(z, i, &"in_water", not e.in_water)
		show_later())
	water.icon = _symbol("lake" if e.in_water else "higher")
	water.add_theme_constant_override(&"icon_max_width", int(16 * EditorInterface.get_editor_scale()))
	text_row.add_child(water)
	text_row.add_child(_small_button("Remove", "Remove from the zone", func() -> void:
		var list := z.monster.duplicate()
		list.remove_at(i)
		zone_requested.emit(z, &"monster", list)))
	_options.add_child(text_row)


## Replaces the entry with a changed copy so that undo works.
func _change_monster(z: TerrainSpawnZone, i: int, what: StringName, value: Variant) -> void:
	var list := z.monster.duplicate()
	list[i] = list[i].duplicate()
	list[i].set(what, value)
	if what == &"in_water" and value:
		list[i].space_needed = maxf(list[i].space_needed, 2.0)
	zone_requested.emit(z, &"frequency" if what == &"frequency" else &"monster", list)


func _choose_monster(heading: String, afterwards: Callable) -> void:
	_open_dialog(heading, true, "*.tscn, *.scn, *.glb, *.gltf", "Monster scenes", afterwards)


func _load_monster(paths: PackedStringArray) -> Array[TerrainSpawnEntry]:
	var out: Array[TerrainSpawnEntry] = []
	for path in paths:
		var scene := load(path) as PackedScene
		if scene == null or not ClassDB.is_parent_class(scene.get_state().get_node_type(0) if scene.get_state().get_node_type(0) else &"Node3D", &"Node3D"):
			_report("%s is not a 3D scene." % path.get_file(), true)
			continue
		var e := TerrainSpawnEntry.new()
		e.scene = scene
		out.append(e)
	return out


func _create_zone(paths: PackedStringArray) -> void:
	var z := TerrainSpawnZone.new()
	z.monster = _load_monster(paths)
	if z.monster.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ZONES)
	var index := 1
	# Deleted zones live on for undo and keep their path.
	while FileAccess.file_exists("%s/zone_%d.tres" % [ZONES, index]) or ResourceLoader.has_cached("%s/zone_%d.tres" % [ZONES, index]):
		index += 1
	z.name = "Zone %d" % index
	z.color = ZONE_COLORS[(index - 1) % ZONE_COLORS.size()]
	var target := "%s/zone_%d.tres" % [ZONES, index]
	if save(z, target):
		zone = load(target)
		zone_erase = false
		load_types()

#endregion

#region Areas

func _show_areas() -> void:
	_show_paint_or_erase("area", "Paints the selected area.", "Removes the selected area under the brush, others stay. Also works with Shift while painting.")
	_show_zone_list(_areas, area, "Delete the area, including everything painted with it.\nUndo brings it back.", func(g: TerrainArea) -> void:
		area = g
		area_chosen.emit())
	var create_new := HBoxContainer.new()
	for kind: int in [TerrainArea.Kind.TOWN, TerrainArea.Kind.ROUTE, TerrainArea.Kind.EVENT]:
		var k := Button.new()
		k.text = "+ " + AREA_KINDS[kind][0]
		k.tooltip_text = ["Place with a name and its own music.", "Path or landscape between places.", "Spot that triggers an event when entered. It may lie in the middle of a town."][kind]
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void: _create_area(kind as TerrainArea.Kind))
		create_new.add_child(k)
	_options.add_child(create_new)
	if area == null:
		return
	var g := area
	_options.add_child(_caption("Area: " + g.name))
	_options.add_child(_labeled_row("Name", _text_field(g.name, "Your game receives this name, for example to show it on screen.", func(text: String) -> void:
		if text:
			area_requested.emit(g, &"name", text))))
	var color := ColorPickerButton.new()
	color.color = g.color
	color.edit_alpha = false
	color.custom_minimum_size.y = 28 * EditorInterface.get_editor_scale()
	color.popup_closed.connect(func() -> void:
		if color.color != g.color:
			area_requested.emit(g, &"color", color.color)
			show_later())
	_options.add_child(_labeled_row("Color", color))
	var box := HBoxContainer.new()
	var music := Button.new()
	music.text = g.music.resource_path.get_file() if g.music else "Choose …"
	music.clip_text = true
	music.size_flags_horizontal = SIZE_EXPAND_FILL
	music.tooltip_text = "Plays while the character is in the area. Empty: the music of an area underneath applies, otherwise the map's base music."
	music.pressed.connect(func() -> void:
		_open_dialog("Choose music", false, "*.ogg, *.mp3, *.wav, *.tres, *.res", "Music", func(paths: PackedStringArray) -> void:
			var sound := load(paths[0]) as AudioStream
			if sound:
				area_requested.emit(g, &"music", sound)
			else:
				_report("%s is not a music file." % paths[0].get_file(), true)))
	box.add_child(music)
	if g.music:
		box.add_child(_small_button("Remove", "No music of its own", func() -> void: area_requested.emit(g, &"music", null)))
	_options.add_child(_labeled_row("Music", box))
	if g.music:
		_slider("Volume", -40.0, 12.0, 0.5, g.volume, "dB", func(w: float) -> void: area_requested.emit(g, &"volume", w))
		_slider("Fade", 0.0, 10.0, 0.1, g.crossfade, "s", func(w: float) -> void: area_requested.emit(g, &"crossfade", w)).tooltip_text = "How long the change to this music takes."
	_options.add_child(_labeled_row("Event", _text_field(String(g.event), "The signal area_event reports this keyword on entering, e.g. “guard_speaks”. Empty: no event.", func(text: String) -> void: area_requested.emit(g, &"event", StringName(text)))))
	if g.event:
		_hook("Only the first time", "Triggers only once per save game. To keep it that way after loading, save TerrainWorld.finished_events as well.", g.only_once, func(w: bool) -> void: area_requested.emit(g, &"only_once", w))
	var more := Button.new()
	more.text = "More settings …"
	more.tooltip_text = "Change kind, rank when overlapping and custom properties in the inspector."
	more.pressed.connect(func() -> void: EditorInterface.inspect_object(g, "", true))
	_options.add_child(more)


## Input field that only takes effect on Enter or when leaving it, and only if something changed.
func _text_field(text: String, tap: String, assign: Callable) -> LineEdit:
	var field := LineEdit.new()
	field.text = text
	field.tooltip_text = tap
	var state := [text]
	var finished := func(_text := "") -> void:
		var create_new := field.text.strip_edges()
		if create_new != state[0]:
			state[0] = create_new
			assign.call(create_new)
	field.text_submitted.connect(finished)
	field.focus_exited.connect(finished)
	return field


func _create_area(kind: TerrainArea.Kind) -> void:
	var details: Array = AREA_KINDS[kind]
	var stem := "%s/%s" % [TerrainArea.CUSTOM_ITEMS, String(details[0]).to_lower()]
	DirAccess.make_dir_recursive_absolute(TerrainArea.CUSTOM_ITEMS)
	var index := 1
	# Deleted areas live on for undo and keep their path.
	while FileAccess.file_exists("%s_%d.tres" % [stem, index]) or ResourceLoader.has_cached("%s_%d.tres" % [stem, index]):
		index += 1
	var g := TerrainArea.new()
	g.kind = kind
	g.name = "%s %d" % [details[0], index]
	g.color = details[1 + (index - 1) % 3]
	if kind == TerrainArea.Kind.EVENT:
		g.event = StringName("event_%d" % index)
	var target := "%s_%d.tres" % [stem, index]
	if save(g, target):
		area = load(target)
		zone_erase = false
		load_types()
		area_chosen.emit()

#endregion

#region Lines

func _show_line() -> void:
	_line_new = {}
	var text := Label.new()
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if line == null:
		text.text = "Click one of the colored lines." if line_count else "There are none on this map yet. Rivers and roads from maps made before version 1.3 cannot be changed afterwards."
		_options.add_child(text)
		return
	var e := line.settings
	if line.kind == TerrainLine.Kind.ROW:
		_show_row_line()
		_show_line_buttons(ROW_NAMES[line.type.group()])
		return
	_options.add_child(_caption(["River", "Road"][line.kind]))
	_slider("Width", 1.0, 40.0, 0.5, line.radius() * 2.0, "m", func(w: float) -> void: _change_line(&"radius", w * 0.5), true)
	match line.kind:
		TerrainLine.Kind.RIVER:
			var max_count: float = Brush.MAX_DEPTH[TerrainData.WaterKind.RIVER]
			if e[&"depth_mode"] == Brush.Depth.FROM_TO:
				_slider("From", Brush.MIN_DEPTH, max_count, 0.5, e[&"depth_from"], "m", func(w: float) -> void: _change_line(&"depth_from", w))
				_slider("To", Brush.MIN_DEPTH, max_count, 0.5, e[&"depth_to"], "m", func(w: float) -> void: _change_line(&"depth_to", w))
			else:
				_slider("Depth", Brush.MIN_DEPTH, max_count, 0.5, e[&"depth"], "m", func(w: float) -> void: _change_line(&"depth", w))
			_slider("Current", 0.0, 4.0, 0.1, e[&"current"], "m/s", func(w: float) -> void: _change_line(&"current", w))
			_hook("Shore stays walkable", "On: flatter than 45°. Off: steep shore, very deep even when narrow.", e[&"shore_walkable"], func(w: bool) -> void: _change_line(&"shore_walkable", w))
			_hook("Sandy shore", "A strip of sand around the water. On steep slopes it becomes rock.", e[&"sandy_shore"], func(w: bool) -> void: _change_line(&"sandy_shore", w))
		TerrainLine.Kind.ROAD:
			_ground_choice(_selectable_grounds(SURFACES, e[&"ground"]), e[&"ground"], func(i: int) -> void: _change_line(&"ground", i))
			_hook("Hard edge", HARD_EDGE, e.get(&"hard_edge", false), func(w: bool) -> void: _change_line(&"hard_edge", w))
			var irregular: float = e.get(&"irregular", 0.0)
			_slider("Irregular", 0.0, 100.0, 5.0, irregular * 100.0, "%", func(w: float) -> void: _change_line(&"irregular", w / 100.0)).tooltip_text = IRREGULAR
			var differs := Button.new()
			differs.text = "Different edge"
			differs.icon = get_theme_icon(&"RandomNumberGenerator", &"EditorIcons")
			differs.tooltip_text = "Rolls a new irregular edge."
			differs.pressed.connect(func() -> void:
				if line and line.settings.get(&"irregular", 0.0) > 0.0:
					_change_line(&"irregular_shape", randi() % 100000)
				else:
					_report("First set “Irregular” above 0."))
			_options.add_child(differs)
			_hook("Flatten ground below", "Smooths the ground under the road.", e[&"road_flatten"], func(w: bool) -> void: _change_line(&"road_flatten", w))
	var create_new := Button.new()
	create_new.text = "Fit to terrain"
	create_new.icon = get_theme_icon(&"Reload", &"EditorIcons")
	create_new.tooltip_text = "Draws the line along the same path again, for example after you stamped a mountain there."
	create_new.pressed.connect(func() -> void: line_requested.emit({}))
	_options.add_child(create_new)
	_show_line_buttons(["another river", "another road"][line.kind])


const ROW_NAMES := { K.JETTY: "another jetty", K.BRIDGE: "another bridge", K.WALL: "another wall", K.BUSH: "another hedge", K.TREE: "another row", K.PLANT: "another row", K.OTHER: "another row" }

## What a wall, hedge, bridge or jetty is made of and where it has corners.
func _show_row_line() -> void:
	_options.add_child(_caption(line.type.name))
	var suitable_items := _types.filter(func(t: TerrainObjectType) -> bool: return t.kind == TerrainObjectType.Kind.CHAIN and t.group() == line.type.group())
	var list := _type_list(suitable_items, [line.type], false, func(t: TerrainObjectType, _on: bool) -> void: _change_line(&"type", t))
	list.tooltip_text = "Swaps the entire row for another one."
	_options.add_child(list)
	var inner := line_point >= 0 and (line.is_closed() or (line_point > 0 and line_point < line.points.size() - 1))
	_hook("Point is a corner", "The row bends sharply here instead of curving on.", inner and line_point < line.corners.size() and line.corners[line_point] == 1, func(on: bool) -> void:
		var corners := line.corners.duplicate()
		corners.resize(line.points.size())
		corners[line_point] = int(on)
		_change_line(&"corners", corners))
	var hook := _options.get_child(-1) as CheckBox
	hook.disabled = not inner
	if not inner:
		hook.tooltip_text = "First select a point." if line.is_closed() else "First select a point in the middle of the line."


## Connect and delete, for all kinds of lines.
func _show_line_buttons(another: String) -> void:
	if lines_at_point > 1:
		var go := Button.new()
		go.text = "Detach from junction"
		go.icon = get_theme_icon(&"Unlinked", &"EditorIcons")
		go.tooltip_text = "%d lines meet here and move together. After this, this one can be dragged away on its own." % lines_at_point
		go.pressed.connect(func() -> void: detach_requested.emit())
		_options.add_child(go)
	for end_point in 2:
		if line.has_connector(end_point):
			var on := Label.new()
			var path := line.connector[end_point]
			on.text = "%s is attached to “%s”." % [["The start", "The end"][end_point], path.get_slice("/", maxi(path.get_slice_count("/") - 2, 0))]
			on.tooltip_text = "%s\nIf you move the object, the line follows. Drag the point away to detach it." % path
			on.mouse_filter = Control.MOUSE_FILTER_STOP
			on.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_options.add_child(on)
	if line.is_closed(): # It has no end that another one could be joined to.
		_show_delete_button()
		return
	var added := Button.new()
	added.text = "Now click the other line …" if connects else "Connect to %s …" % another
	added.icon = _symbol("connecting")
	added.add_theme_constant_override(&"icon_max_width", int(16 * EditorInterface.get_editor_scale()))
	added.toggle_mode = true
	added.button_pressed = connects
	added.tooltip_text = "Turns two lines into one. The two ends closest to each other are joined, and a gap between them is filled.\nThe selected line determines model, width and all other settings. Esc cancels."
	added.toggled.connect(func(on: bool) -> void:
		connects = on
		connect_requested.emit()
		show_later())
	_options.add_child(added)
	_show_delete_button()


func _show_delete_button() -> void:
	var way := Button.new()
	way.text = "Delete line"
	way.icon = get_theme_icon(&"Remove", &"EditorIcons")
	way.tooltip_text = "Removes all of its pieces." if line.kind == TerrainLine.Kind.ROW else "The ground below returns to how it was before."
	way.pressed.connect(func() -> void: line_removal_requested.emit())
	_options.add_child(way)


## Collects briefly so that not every intermediate slider value redraws the whole river.
func _change_line(what: StringName, value: Variant) -> void:
	_line_new[what] = value
	if _line_timer == null:
		_line_timer = Timer.new()
		_line_timer.one_shot = true
		_line_timer.timeout.connect(func() -> void:
			var create_new := _line_new
			_line_new = {}
			if create_new and line:
				line_requested.emit(create_new))
		add_child(_line_timer)
	_line_timer.start(0.35)

#endregion

#region Map connection

func _show_connection() -> void:
	var group := ButtonGroup.new()
	var grid := GridContainer.new()
	grid.columns = 2
	for i in 4:
		var k := Button.new()
		k.text = SIDES[i]
		k.toggle_mode = true
		k.button_group = group
		k.button_pressed = i == side
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			side = i
			show_later())
		_highlight_choice(k)
		grid.add_child(k)
	_options.add_child(grid)
	_slider("Transition", 2.0, 30.0, 1.0, transition, "m", func(w: float) -> void: transition = w).tooltip_text = "How far into the map the matching reaches."
	if not is_instance_valid(_terrain) or not _terrain.is_inside_tree():
		return
	if _terrain.coherence(2).size() > 1:
		var all := Button.new()
		all.text = "Match all borders"
		all.tooltip_text = "Matches all maps connected here to each other, meeting in the middle. Only places where they differ are changed."
		all.pressed.connect(func() -> void: borders_requested.emit(transition))
		_options.add_child(all)
		_hook("Match automatically", "When you paint at the edge of a map, the map next to it follows by itself. Ctrl + Z undoes both together.", holds_borders,
				func(on: bool) -> void: holds_borders = on)
	var neighbor := _terrain.neighbor_on(side as TerrainData.MapSide)
	var go := Button.new()
	if neighbor:
		go.text = "Match to %s" % neighbor.terrain.name
		go.tooltip_text = "Only adjusts the edge of this map. Simply repeat after changes to the neighbor."
		go.pressed.connect(func() -> void: connection_requested.emit(side, "", transition))
		_options.add_child(go)
		return
	go.text = "+ New map here"
	go.tooltip_text = "Creates a second map next to it in this scene, with a matching edge."
	go.pressed.connect(func() -> void: new_map_requested.emit(side, transition))
	_options.add_child(go)
	var file := Button.new()
	file.text = "Match to another scene …"
	file.tooltip_text = "For maps in separate scenes, e.g. a town and its surroundings. Choose the neighbor's map file (…_map.res)."
	file.pressed.connect(func() -> void:
		_open_dialog("Choose the neighbor's map", false, "*.res", "Maps", func(paths: PackedStringArray) -> void: connection_requested.emit(side, paths[0], transition)))
	_options.add_child(file)

#endregion


## Loads models, sorts out unusable ones and reports anything unusual.
func _load_models(paths: PackedStringArray, chain: bool, floats: bool, at_slope := false) -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for path in paths:
		var scene := load(path) as PackedScene
		if scene == null:
			_report(path.get_file() + " could not be loaded as a scene.", true)
			continue
		var template := Template.new(scene)
		for hint in template.check(chain, floats, at_slope):
			_report("%s %s." % [path.get_file(), hint], template.meshes.is_empty())
		if template.meshes:
			out.append(scene)
	return out


func _replace_model(i: int, path: String) -> void:
	var create_new := _load_models([path], type.kind == TerrainObjectType.Kind.CHAIN, type.floats, type.at_slope())
	if create_new:
		var list := type.scenes.duplicate()
		list[i] = create_new[0]
		_change_models(list)


func _add_models(paths: PackedStringArray) -> void:
	var create_new := _load_models(paths, type.kind == TerrainObjectType.Kind.CHAIN, type.floats, type.at_slope())
	if create_new:
		var list := type.scenes.duplicate()
		list.append_array(create_new)
		_change_models(list)


func _change_models(scenes: Array[PackedScene]) -> void:
	_make_custom()
	models_requested.emit(type, scenes)


## Never change included types in the add-on folder, otherwise they are lost with the next update.
func _make_custom() -> void:
	if not type.resource_path.begins_with(BUNDLED):
		return
	var copy := type.duplicate() as TerrainObjectType
	var target := CUSTOM_ITEMS.path_join(type.resource_path.get_file())
	if save(copy, target):
		_choose_type(load(target))
		if is_instance_valid(_terrain):
			_terrain.rebuild()
		load_types()


## Saves an object type or an appearance in the folder for custom content.
func save(what: Resource, target := "") -> bool:
	DirAccess.make_dir_recursive_absolute(CUSTOM_ITEMS)
	var path := target if target else what.resource_path
	if ResourceSaver.save(what, path) != OK:
		_report("%s could not be saved." % path, true)
		return false
	if target:
		EditorInterface.get_resource_filesystem().update_file(target)
	return true


## A type needs a preview image. If there is none next to the first model, a second dialog asks for it.
func _create_type(paths: PackedStringArray, category: TerrainObjectType.Category, for_scatter := false, at_slope := false) -> void:
	var scenes := _load_models(paths, category in [K.JETTY, K.BRIDGE, K.WALL], category in [K.JETTY, K.BRIDGE], at_slope)
	if scenes.is_empty():
		return
	var t := Import.type_from(scenes, category, for_scatter, at_slope)
	t.name = paths[0].get_file().get_basename().capitalize()
	if Preview.next_to(paths[0]):
		t.preview = Preview.next_to(paths[0])
		_create_type_file(t, paths[0], for_scatter)
		return
	# The next dialog only opens once the one for the models is fully closed.
	(func() -> void:
		_report("Every type needs a preview image. Choose one for “%s”, otherwise it will not be created." % t.name)
		_choose_preview("Choose preview image for “%s” (required)" % t.name, func(image: String) -> void:
			t.preview = image
			_create_type_file(t, paths[0], for_scatter))).call_deferred()


func _create_type_file(t: TerrainObjectType, model: String, for_scatter: bool) -> void:
	var stem := CUSTOM_ITEMS.path_join(model.get_file().get_basename())
	var target := stem + ".tres"
	var index := 2
	while FileAccess.file_exists(target):
		target = "%s_%d.tres" % [stem, index]
		index += 1
	if save(t, target):
		if for_scatter:
			scatter_types.append(load(target))
		else:
			_choose_type(load(target))
		load_types()

#endregion
