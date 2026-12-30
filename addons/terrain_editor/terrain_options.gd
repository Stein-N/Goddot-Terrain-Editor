@tool
extends RefCounted
## All settings of the editor and the list of controls for them. The toolbar in Godot (toolbar.gd) and the page in the browser and
## in the app (web/shell.html) only draw what list() returns, and pass on what someone does to act() and take_files(). Whatever
## is added here is available everywhere.
##
## A control is { t, id, … }, see the region "Building blocks". Images are keys for "images", icons are names from icons/.
## view() divides them the way they are laid out everywhere: a narrow rail with the groups of tools, a strip with what is needed all the
## time, a selection of what to paint, and a panel with all other settings.

signal tool_switched
signal changed ## The controls are different now and have to be drawn again.
signal adjusted ## A setting is different, for the preview on the ground.
signal value_set(id: String, value: Variant) ## A slider shows a new value without everything being drawn again.
signal hint_set(id: String, text: String, warns: bool)
signal files_needed(control: Dictionary) ## Something new still needs these files.
signal reported(text: String, error: bool)
## A type or texture is about to change. Whoever listens calls "redo" and keeps "undo". "merge": belongs to the step before it.
signal edited(title: String, redo: Callable, undo: Callable, merge: bool)
## Something only the plugin or the web editor can do: "line", "slope", "new_map", …
signal requested(what: StringName, value: Variant)

const Brush := preload("terrain_brush.gd")
const Tools := preload("terrain_tools.gd")
const BrushShape := preload("terrain_brush_shape.gd")
const Template := preload("terrain_template.gd")
const Import := preload("terrain_import.gd")
const Package := preload("terrain_package.gd")
const Preview := preload("terrain_preview.gd")
const Slopes := preload("terrain_slopes.gd")
const W := Brush.Tool
const K := TerrainObjectType.Category
const Kind := TerrainObjectType.Kind
const POND := -1 ## Lake and pond are one tool with two kinds. In the choice, the pond has this number.
const PATIENCE := 80 ## Milliseconds. New small images take no longer than this at a time.
const THUMB := 64 ## Edge length of the small images of grounds and textures.
const SIDES: Array[String] = ["North (−Z)", "East (+X)", "South (+Z)", "West (−X)"]
const CONTOUR_LINES: Array[float] = [0.0, 0.5, 1.0, 2.0, 5.0]
const STRIP := { place = "strip" } ## Where a control belongs. Without a place it is in the panel.
const PICK := { place = "pick" }
const INCLUDED := "/included"
const OTHERS := "/others" ## Custom types without a set.
## Whoever has chosen one of these does not need the selection anymore.
const CLOSES := ["type", "height_shape", "ground", "surface_kind", "tint_color", "slope_texture_index", "decal", "grass"]

## Tool -> [help, what the reversed tool does]. Without a second text it cannot be reversed.
const HELP := {
	W.SELECTION: ["No brush. You can click and move things in the scene as usual."],
	W.RAISE: ["Raises the ground for as long as you hold.", "Lower"],
	W.LOWER: ["Lowers the ground for as long as you hold.", "Raise"],
	W.SMOOTH: ["Softens hills and edges."],
	W.SHORE: ["Rounds hard corners, spikes and notches on the shores of rivers, lakes and the sea. A large brush rounds more widely; go over it again to soften it further."],
	W.FLATTEN: ["Pulls everything to the height where you start, or to a fixed height. Good for building sites."],
	W.PLATEAU: ["Raises the ground by exactly one step, with a steep edge.", "Step down"],
	W.RAMP: ["Drag from bottom to top and release. Connects two heights with an incline."],
	W.SLOPE: ["", ""], # From SLOPE.
	W.GROUND: ["Paints the selected ground. Steep slopes turn into rock automatically, and you can paint on them too.", "To meadow"],
	W.TINT: ["Makes the ground lighter, darker or colorful while its pattern stays visible.", "Remove"],
	W.SLOPE_TEXTURE: ["Gives an entire slope one texture. Pick the slope in the terrain or from the list, then the texture.\nAdd fine details directly on top with “Paint”."],
	W.ROAD: ["Drag a path and release."],
	W.RIVER: ["Drag the course of a river and release. The water flows to the lower end by itself. Steep drops turn into waterfalls."],
	W.LAKE: ["Paints water and digs the basin along with it. Start inside the water to enlarge it.", "Fill in"],
	W.SEA: ["Paints sea with a shallow sandy beach. All parts of a map have the same water level. Paint over the edge of the map and the sea continues there.", "Fill in"],
	W.WALL: ["Walls and fences. Drag a line or curve and release; they bend along with curves."],
	W.HEDGE: ["Hedges and other custom rows without gaps. Drag a line or curve and release."],
	W.JETTY: ["Drag from the shore onto the water and release. The jetty sits just above the water, and on the ground on land."],
	W.BRIDGE: ["Drag from one bank to the other and release. The bridge spans between both ends."],
	W.TREE: ["Press to show it, drag to move it, release to place it.", "Remove"],
	W.BUSH: ["Press to show it, drag to move it, release to place it.", "Remove"],
	W.PLANT: ["Press to show it, drag to move it, release to place it. Dense meadows are under “Foliage”.", "Remove"],
	W.OBJECT: ["Stones and anything that does not fit elsewhere, such as lanterns. Press to show it, drag to move it, release to place it.", "Remove"],
	W.FOLIAGE: ["Paints dense growth such as flower meadows, short grass or ferns. Select several to mix them.", "Remove"],
	W.GRASS: ["Paints grass that sways in the wind and bends away from the character, from short lawn to tall meadow. Paint over existing grass to change it.", "Remove"],
	W.DECAL: ["Sticks moss, cracks, leaves, tracks and your own images onto ground, rocks, walls and models. Press to place one, drag for a trail.", "Remove"],
	W.ERASER: ["Removes hedges, trees, fences, foliage, decals and grass."],
	W.LINE: ["Pick a river, road, wall, hedge, jetty or bridge and drag its points. Drag on the line to add a new point. The axes move precisely, Y raises and lowers.\nRings and rectangles also get a frame that resizes and moves them."],
	W.CONNECT: ["Joins maps seamlessly. Heights, paths and water are matched at the edge."],
}
const HELP_POND := "Steep rock walls with the texture of your slopes and a dark bed. Start inside a pond to enlarge it."
const HELP_OBJECTS := "Everything in your Godot scene. Drag an object to slide it over the ground; the colored axes move it precisely, the rings rotate it."
const HELP_ROW := "Drag a path and release."
const HELP_OUTLINE := "Drag from one corner to the opposite one and release. The line runs around the edge, the inside stays empty.\nWalls, hedges, roads and rivers can be moved and resized later with “Edit line”."
const HELP_BRUSH := "Spreads them loosely for as long as you hold. Select several to mix them."
## Shape of the slope brush -> [name, help, what the reversed tool does]
const SLOPE := {
	Brush.Slope.LEDGE: ["Ledge", "Draws a level ledge into the slope that you can stand on. It stays at the height where you start.", "Niche"],
	Brush.Slope.BULGE: ["Bulge", "Pushes the slope outward for as long as you hold. Its foot and top edge stay at the same height.", "Push in"],
	Brush.Slope.STEEPEN: ["Steepen", "Turns a gentle slope into a steep wall for as long as you hold. Start in the middle of the slope.", "Soften"],
	Brush.Slope.FISSURE: ["Fissure", "Gives smooth walls ribs and gullies. Level ground stays as it is.", "Soften"],
}
## Tools that place models -> [category, name of a new one].
const MODEL_TOOLS := {
	W.WALL: [K.WALL, "wall"], W.HEDGE: [K.BUSH, "hedge"], W.JETTY: [K.JETTY, "jetty"], W.BRIDGE: [K.BRIDGE, "bridge"],
	W.TREE: [K.TREE, "tree"], W.BUSH: [K.BUSH, "bush"], W.PLANT: [K.PLANT, "plant"], W.OBJECT: [K.OTHER, "object"],
}
const ANOTHER := { K.JETTY: "another jetty", K.BRIDGE: "another bridge", K.WALL: "another wall", K.BUSH: "another hedge" } ## Otherwise another row.
## The files a type consists of: field -> kind of file, see files().
const MEDIA := { &"scenes": "models", &"models": "models", &"images": "images" }
const TIP_HARD := "The road ends exactly at its edge. Off: grass and road blend into each other there.\nBrushes no longer change such a road: neither other grounds nor heights, water, grass or foliage get onto it. Tint and decals still do. To change or remove it, use “Edit line”."
const TIP_IRREGULAR := "Makes the edge vary randomly, like a well-trodden path. At 0 it is smooth and equally wide everywhere."
const TIP_WALKABLE := "On: flatter than 45°, so you can get out of the water again.\nOff: steep shore, but very deep even in narrow water."

#region Settings

var active_tool := W.RAISE
var sizes := {} ## Each tool remembers its diameter and strength.
var strengths := {}
## Those of the chosen tool.
var size: float:
	get: return sizes.get(_sized(), 0.0)
	set(value): sizes[_sized()] = value
var strength: float:
	get: return strengths.get(_sized(), 0.0)
	set(value): strengths[_sized()] = value
var reverse := false ## The other way round, like holding Shift.
var smoothing := false ## Like holding Ctrl.
var straight := false ## Lines: only from start to end, or in steps of 45°.
var angle := false
var equal_sided := false
var ground := 1
var surface_kind := 1
var ground_set := "" ## Which grounds and surfaces the selection shows: a set of the custom types, INCLUDED, OTHERS or empty for all.
var step_height := 2.0
var limited := false
var use_fixed_height := false ## Flatten pulls toward "fixed_height" instead of the height of the first click.
var fixed_height := 0.0
var picks_height := false ## The next click on the terrain picks the height instead of painting.
var height_shape := "": ## Key in "shapes". Empty: round or square brush.
	set(value):
		height_shape = value
		height_shape_image = shapes.get(value)
var height_shape_image: Image
var stamps := true ## One click applies the shape exactly once, otherwise it grows as long as the button is held.
var stamp_height := 6.0
var shape_rotation := 0.0 ## In degrees.
var shape_randomize := false ## Rotates the shape randomly after each stroke.
var only_steepness := false
var steepness_from := 0.0 ## In degrees.
var steepness_to := 30.0
var slope := Brush.Slope.LEDGE
var unrest := 40.0 ## In percent.
var slope_transition := 2.0
var as_patch := false ## Drags out an area instead of painting.
var as_outline := false ## The line tools drag out a ring or rectangle instead of following the pointer.
var as_row := false ## Trees, bushes, flowers and objects as a row instead of one by one.
var as_brush := false ## Or spread loosely with the brush.
var patch_height := 2.0
var patch_edge := 3.0
var angular := false
var grass_model: TerrainGrassType ## Ready-made model instead of drawn blades, null: blades.
var model_density := 5.0 ## Per square meter.
var model_height := 0.5
var model_width := 100.0 ## In percent.
var grass_blades := TerrainData.GRASS_BLADES
var grass_tuft := TerrainData.GRASS_TUFT
var grass_height := TerrainData.GRASS_HEIGHT
var grass_width := TerrainData.GRASS_WIDTH
var type: TerrainObjectType
var spacing := 3.0
var rows := 1
var placed_size := 100.0 ## In percent.
var placed_rotation := 0.0 ## In degrees.
var placed_randomize := true ## Each one gets a slightly different size and rotation.
var placed_model := 0 ## Which model the next one gets, only wrapped to their count when shown.
var scatter_types: Array[TerrainObjectType] = []
var only_suitable := true
var road_flatten := true
var road_irregular := 0.0 ## In percent.
var road_hard := false
var with_curb := false
var curb_kind := 1 ## See TerrainAppearance.curbs().
var curb_set := "" ## Like ground_set.
var _pictures_until := 0
var _pictures_open := false ## There are more to come, see _continue_pictures().
var curb_width: float = TerrainAppearance.CURB_KINDS[0].width
var curb_height := 0.15
var also_ground := false
## Depth per water type: mode, fixed value, range and variation in percent.
var depths := {
	W.RIVER: { mode = 0, depth = 1.5, from = 1.0, to = 3.0, variation_amount = 25.0, walkable = true, current = 1.0 },
	W.LAKE: { mode = 0, depth = 3.0, from = 1.0, to = 8.0, variation_amount = 25.0, walkable = true },
	W.SEA: { mode = 2, depth = 12.0, from = 4.0, to = 20.0, variation_amount = 25.0, walkable = true },
}
var sandy_shore := true
var pond := false ## The lake as a pond, with its own depth.
var pond_clear := true
var pond_edge := 0.6
var pond_bed := Brush.Bed.MUD
var pond_upright := false
var pond_depth := { mode = 0, depth = 1.5, from = 1.0, to = 3.0, variation_amount = 25.0, walkable = false }
var foliage_chosen: Array[TerrainFoliageType] = []
var foliage_active: TerrainFoliageType ## The one whose settings are shown.
var tint_color: Color = Tools.TONES.Dry
var decal_type: TerrainDecalType
var dispersion := 0.0
var side := 0
var transition := 10.0
var holds_borders := false ## After each stroke at the edge, the neighboring maps follow.
var contour_lines := 0.0
var snaps := false ## Edit line and the objects of the scene: in steps.
var finger := false ## Only on a touch screen.
var pressure := true
var show_objects := true
var show_names := true
var object_rotates := false

#endregion

#region What there is, set from outside

var terrain: TerrainWorld
var types: Array[TerrainObjectType] = []
var foliage_types: Array[TerrainFoliageType] = []
var decal_types: Array[TerrainDecalType] = []
var grass_types: Array[TerrainGrassType] = []
var shapes := {} ## Brush shapes: key -> image. Your own ones are added.
var images := {} ## Everything the controls show: key -> image.
var line: TerrainLine ## The selected line in the "Edit line" tool.
var line_count := 0
var line_point := -1 ## The selected point on it.
var lines_at_point := 0 ## How many lines are joined there.
var connects := false ## The next click on a line attaches it to the selected one.
var slopes: Slopes ## The slopes of the map, only for the "Slope texture" tool.
var slope_index := -1 ## The chosen one in "slopes.list".
var slope_texture_index := 0 ## The one whose settings are shown.
var shader := 0 ## How the ground is drawn in Godot and in the game, see TerrainWorld.ground_shader.
var objects := {} ## What is in the scene in Godot: { names, index, name, moved, models }. Empty: Godot moves them itself.
var on_touch := false ## Runs in the browser or in the app, without keyboard and inspector.

## Returns the version of a type that may be changed. Godot never changes included ones but a copy of them.
var own := func(what: Resource) -> Resource: return what
## Keeps a new type: resource, folder, name. Returns it, or null.
var store := func(what: Resource, _folder: String, _stem: String) -> Resource: return what
## Is called after each change with the type or the appearance and what has changed: the name of a property, or [ground, property].
var save := func(_what: Resource, _property: Variant) -> void: pass
## Returns the appearance of the map for changing it. It creates one if there is none yet.
var get_appearance: Callable
var count_maps: Callable ## How many maps lie next to each other. Without it, those in the scene count.
var has_neighbor: Callable ## Is there one on this side?

#endregion

var open := "" ## What lies open over the map: "tools", "pick", "menu" or nothing.
var panel := false ## Shows all other settings.
var _opened_by_tool := false ## The panel belongs to the tool and closes with it.
var pending: TerrainObjectType ## A new type that still needs its preview image.
var inspected: Resource ## Without an inspector: whose further settings are open.
var _row_type := {} ## Each tool that places models remembers its type.
var _last_tool := {} ## Button (its first tool) -> the tool chosen there last.
var _last_button := {} ## Group -> the button chosen there last.
var _placed_factor := 1.0
var _thumbs := {} ## Texture or color -> small image.
var _out: Array[Dictionary] = [] ## The list that is being built.
var _line_new := {} ## Changed settings of the line that have not been applied yet.
var _line_turn := 0


func _init() -> void:
	for w: int in Tools.TOOLS:
		sizes[w] = Tools.TOOLS[w][2]
		strengths[w] = Tools.TOOLS[w][3]
	sizes[W.SCATTER] = 8.0
	strengths[W.SCATTER] = 50.0
	for key: String in BrushShape.BUNDLED:
		shapes[key] = load(BrushShape.FOLDER + key + ".res") as Image


#region Rules

## Which entry in "sizes" and "strengths" counts.
func _sized() -> int:
	return W.SCATTER if scatters() else active_tool


## The brush spreads trees, bushes, flowers or objects loosely.
func scatters() -> bool:
	return active_tool in Tools.PLACED and as_brush


## Does a press place or remove exactly one object?
func places(removes: bool) -> bool:
	return active_tool in Tools.PLACED and not as_brush and (removes or not (as_row or as_outline))


## Does it drag out an area instead of painting?
func drags_patch() -> bool:
	return as_patch and can_patch()


func can_patch() -> bool:
	return _sized() in Brush.PATCHES and not has_shape()


## Does it drag out a ring or rectangle that stays empty inside?
func draws_outline() -> bool:
	return as_outline and active_tool in Brush.OUTLINES and not scatters()


## Does it draw a line that follows the pointer?
func draws_line() -> bool:
	return active_tool in [W.ROAD, W.RIVER] + Tools.BUILT or (active_tool in Tools.PLACED and not as_brush and not places(reverse))


## Does the tool shape the ground with an image?
func has_shape() -> bool:
	return height_shape_image != null and active_tool in [W.RAISE, W.LOWER]


func is_stamp() -> bool:
	return has_shape() and stamps


func has_corners() -> bool:
	return active_tool in Tools.WITH_CORNERS and not has_shape()


func is_angular() -> bool:
	return angular and (has_corners() or drags_patch() or draws_outline())


func can_smooth() -> bool:
	return active_tool in Tools.WITH_SMOOTHING and not drags_patch()


func is_pond() -> bool:
	return pond and active_tool == W.LAKE


func radius() -> float:
	return clampf(size, 0.1, Tools.STAMP_SIZE) * 0.5 if size > 0.0 else 0.5


## Ground with this steepness in degrees gets painted, from x to y.
func steepness_range() -> Vector2:
	return Vector2(steepness_from, steepness_to) if only_steepness and active_tool in [W.GROUND, W.TINT] else Vector2(0.0, 90.0)


## Smallest and largest size.
func size_range() -> Array:
	var limits := Tools.size_range(_sized())
	return [limits[0], Tools.STAMP_SIZE if is_stamp() else limits[1]]


## Size of the next tree or bush as a factor.
func placed_scale() -> float:
	return placed_size / 100.0 * (_placed_factor if placed_randomize else 1.0)


func appearance() -> TerrainAppearance:
	return terrain.appearance if is_instance_valid(terrain) and terrain.appearance else null


func _water_kind() -> int:
	return { W.RIVER: TerrainData.WaterKind.RIVER, W.LAKE: TerrainData.WaterKind.LAKE, W.SEA: TerrainData.WaterKind.SEA }[active_tool]


func depth_now() -> Dictionary:
	return pond_depth if is_pond() else depths[active_tool]

#endregion

#region Using them

func choose(w: int) -> void:
	active_tool = w as Brush.Tool
	# What was reversed for one tool would be a surprise with the next.
	reverse = false
	smoothing = false
	straight = false
	angle = false
	picks_height = false
	connects = false
	inspected = null
	pending = null
	open = ""
	var first: int = Tools.button_of(w)[0]
	_last_tool[first] = w
	_last_button[_group_of(first)] = first
	# These tools are nothing without their settings.
	var needs := w in [W.LINE, W.CONNECT] or (w == W.SELECTION and not objects.is_empty())
	if needs != panel and (needs or _opened_by_tool):
		panel = needs
		_opened_by_tool = needs
	if MODEL_TOOLS.has(w):
		choose_type(_row_type.get(w))
	tool_switched.emit()
	changed.emit()


## A button that stands for several tools remembers the last one.
func choose_button(first: int) -> void:
	choose(_last_tool.get(first, first))


func choose_type(t: TerrainObjectType) -> void:
	type = t
	if t:
		spacing = t.spacing
	if MODEL_TOOLS.has(active_tool):
		_row_type[active_tool] = t


## Transfers everything to the brush. "smooths": it smooths in the size of the chosen tool.
func apply(p: Brush, on: TerrainWorld, smooths := false) -> void:
	var w := active_tool
	if smooths:
		p.active_tool = W.SHORE if w in [W.LAKE, W.SEA] else W.SMOOTH
	elif places(false):
		p.active_tool = W.PLACE
	else:
		p.active_tool = (W.SCATTER if scatters() else W.ROW if MODEL_TOOLS.has(w) else w) as Brush.Tool
	p.radius = radius()
	p.strength = strengths.get(p.active_tool, 0.0) / 100.0
	p.angular = is_angular()
	p.surface = surface_kind if w == W.ROAD else ground
	p.rock_from = on.appearance.rock_from_angle if on.appearance else 45.0
	p.step_height = step_height
	p.limited = limited
	p.shape = height_shape_image if has_shape() else null
	p.shape_rotation = deg_to_rad(shape_rotation)
	p.stamp_height = patch_height if drags_patch() else (stamp_height if stamps else 0.0)
	p.patch_edge = patch_edge
	var steepness := steepness_range()
	p.steepness_from = steepness.x
	p.steepness_to = steepness.y
	p.fixed_height = fixed_height if use_fixed_height else NAN
	p.slope = slope
	p.unrest = unrest / 100.0
	p.slope_transition = slope_transition
	p.road_flatten = road_flatten
	p.irregular = road_irregular / 100.0
	p.hard_edge = road_hard
	p.curb_kind = curb_kind if with_curb else 0
	p.curb_width = curb_width
	p.curb_height = curb_height
	p.curb_ratio = _curb_ratio(p.curb_kind)
	p.grass_type = grass_model
	p.grass_blades = 1.0 if grass_model else grass_blades
	p.grass_tuft = model_density if grass_model else grass_tuft
	p.grass_height = model_height if grass_model else grass_height
	p.grass_width = model_width / 10.0 if grass_model else grass_width
	p.placed_rotation = deg_to_rad(placed_rotation)
	p.placed_scale = placed_scale()
	p.placed_model = placed_model
	p.also_ground = also_ground
	p.sandy_shore = sandy_shore
	p.pond = is_pond()
	p.pond_clear = pond_clear
	p.pond_edge = pond_edge
	p.pond_bed = pond_bed
	p.pond_upright = pond_upright
	if depths.has(w):
		var t := depth_now()
		p.depth_mode = t.mode
		p.depth = t.depth
		p.depth_from = t.from
		p.depth_to = t.to
		p.variation_amount = t.variation_amount / 100.0
		p.shore_walkable = t.walkable
		p.current = t.get("current", 1.0)
	p.foliage_types = foliage_chosen
	p.scatter_types = scatter_types
	p.only_suitable = only_suitable
	p.tint_color = tint_color
	p.decal_type = decal_type
	p.dispersion = dispersion
	p.type = type
	p.rows = rows
	if type:
		p.spacing = on.length_of(type) if type.kind == Kind.CHAIN else spacing


## Closes whatever lies over the map, as soon as someone paints.
func close() -> void:
	if open:
		open = ""
		changed.emit()


## After each one: the next looks slightly different.
func randomize_placed() -> void:
	if not placed_randomize or type == null:
		return
	placed_model = randi() % 10000
	_placed_factor = randf_range(type.scale_min, type.scale_max)
	placed_rotation = randi_range(0, 359)
	value_set.emit("placed_rotation", placed_rotation)


func randomize_rotation() -> void:
	if shape_randomize:
		shape_rotation = randi_range(0, 359)
		value_set.emit("shape_rotation", shape_rotation)


## With the mouse wheel: makes the brush or the next object larger or smaller.
func change_size(direction: int) -> void:
	if places(false):
		placed_size = clampf(placed_size + direction * 10.0, 20.0, 300.0)
		value_set.emit("placed_size", placed_size)
	elif size > 0.0:
		var step := 0.05 if active_tool == W.DECAL else 0.5
		size = clampf(size + direction * maxf(step, snappedf(size * 0.12, step)), size_range()[0], size_range()[1])
		value_set.emit("size", size)
	adjusted.emit()


## And rotates the next object or the shape.
func change_rotation(direction: int) -> void:
	var what := "placed_rotation" if places(false) else "shape_rotation"
	set(what, fposmod(get(what) + direction * 15.0, 360.0))
	value_set.emit(what, get(what))
	adjusted.emit()


## Takes over a height from the terrain, see "picks_height".
func adopt_height(height: float) -> void:
	picks_height = false
	use_fixed_height = true
	fixed_height = snappedf(height, 0.05)
	changed.emit()

#endregion

#region Types

## Finds all types again. The controls are only drawn again if there is something new: every slider that saves a type
## reports a changed file and would otherwise be torn away from under the mouse.
func load_types() -> void:
	take_types(Package.load_types(TerrainObjectType.BUNDLED, TerrainObjectType.CUSTOM_ITEMS, TerrainObjectType),
			Package.load_types(TerrainFoliageType.BUNDLED, TerrainFoliageType.CUSTOM_ITEMS, TerrainFoliageType),
			Package.load_types(TerrainDecalType.BUNDLED, TerrainDecalType.CUSTOM_ITEMS, TerrainDecalType),
			Package.load_types(TerrainGrassType.BUNDLED_GRASS, TerrainGrassType.CUSTOM_GRASS, TerrainGrassType))


func take_types(new_types: Array, new_foliage: Array, new_decals: Array, new_grass: Array) -> void:
	var before := [types.duplicate(), foliage_types.duplicate(), decal_types.duplicate(), grass_types.duplicate()]
	types.assign(new_types)
	foliage_types.assign(new_foliage)
	decal_types.assign(new_decals)
	grass_types.assign(new_grass)
	_thumbs.clear()
	# Whatever was chosen stays chosen, in the version that applies now.
	for w: int in MODEL_TOOLS:
		var here := _types_for(w)
		var t: TerrainObjectType = _row_type[w].valid_revision() if _row_type.get(w) else null
		_row_type[w] = t if t in here else here[0] if here else null
	if MODEL_TOOLS.has(active_tool) and type != _row_type[active_tool]:
		choose_type(_row_type[active_tool])
	scatter_types.assign(scatter_types.map(func(t: TerrainObjectType) -> TerrainObjectType: return t.valid_revision()).filter(types.has))
	_keep_one()
	foliage_chosen.assign(foliage_chosen.map(func(t: TerrainFoliageType) -> TerrainFoliageType: return t.valid_revision()).filter(foliage_types.has))
	if foliage_chosen.is_empty() and foliage_types:
		foliage_chosen.append(foliage_types[0])
	if not foliage_types.has(foliage_active):
		foliage_active = foliage_chosen[-1] if foliage_chosen else null
	if grass_model:
		grass_model = grass_model.valid_revision() as TerrainGrassType
		if not grass_types.has(grass_model):
			grass_model = null
	if decal_type:
		decal_type = decal_type.valid_revision()
	if not decal_types.has(decal_type):
		_choose_decal(decal_types[0] if decal_types else null)
	if before != [types, foliage_types, decal_types, grass_types]:
		changed.emit()


## The brush always has something to spread.
func _keep_one() -> void:
	if scatter_types.is_empty() and type and type.kind == Kind.SINGLE:
		scatter_types.append(type)


## All types listed under this tool.
func _types_for(w: int) -> Array[TerrainObjectType]:
	return types.filter(func(t: TerrainObjectType) -> bool: return Tools.tool_of(t) == w)


func _choose_decal(t: TerrainDecalType) -> void:
	decal_type = t
	if t:
		sizes[W.DECAL] = t.size


## Chooses a grass model with its own size and the density that suits it, null: blades.
func _choose_grass(g: TerrainGrassType) -> void:
	grass_model = g
	if g:
		model_density = clampf(g.density, 0.5, 20.0)
		model_height = snappedf(clampf(g.custom_height(), 0.05, 3.0), 0.05)
		model_width = 100.0


## The type whose settings the chosen tool shows, or null.
func shown_type() -> Resource:
	match active_tool:
		W.FOLIAGE: return foliage_active
		W.DECAL: return decal_type
		W.GRASS: return grass_model
	return type if MODEL_TOOLS.has(active_tool) else null


## The version of the shown type that may be changed. It takes the place of the original everywhere.
func own_type() -> Resource:
	var before := shown_type()
	var after: Resource = own.call(before)
	if after == before:
		return before
	for list: Array in [types, foliage_types, decal_types, grass_types, foliage_chosen, scatter_types]:
		if list.has(before):
			list[list.find(before)] = after
	match active_tool:
		W.FOLIAGE: foliage_active = after
		W.DECAL: decal_type = after
		W.GRASS: grass_model = after
		_: choose_type(after)
	return after


## Changes a property of the shown type.
func _edit(what: StringName, value: Variant, merge := false) -> void:
	_edit_resource(own_type(), what, value, merge)


func _edit_resource(target: Resource, what: StringName, value: Variant, merge := false) -> void:
	if target == null or target.get(what) == null:
		return
	if target.get(what) is Array: # Keeps the kind of its entries.
		var list: Array = target.get(what).duplicate()
		list.assign(value)
		value = list
	elif typeof(value) != typeof(target.get(what)) and not (what == &"preview" and value is Texture2D):
		value = Color(value) if target.get(what) is Color else type_convert(value, typeof(target.get(what)))
	var before: Variant = target.get(what)
	if what == &"preview" and value is Texture2D: # Without a file in the project, the image itself.
		before = target.get_meta(&"preview_image", null)
		value = Preview.prepare((value as Texture2D).get_image())
	edited.emit("Adjust %s (%s)" % [target.get("name") if target.get("name") else "appearance", what], _set_entry.bind(target, what, value), _set_entry.bind(target, what, before), merge)


func _set_entry(target: Resource, what: StringName, value: Variant) -> void:
	if value is Image or value == null:
		target.set_meta(&"preview_image", value)
	else:
		target.set(what, value)
	if target is TerrainAppearance:
		target.modified = true
	save.call(target, what)
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_COLOR:
		changed.emit()


## Properties of a ground, see TerrainAppearance.read().
func _edit_ground(i: int, what: StringName, value: Variant, merge := false) -> void:
	var a: TerrainAppearance = get_appearance.call()
	if a:
		edited.emit("Adjust %s (%s)" % [a.read(i, &"name"), what], _set_ground.bind(a, i, what, value), _set_ground.bind(a, i, what, a.read(i, what)), merge)


func _set_ground(a: TerrainAppearance, i: int, what: StringName, value: Variant) -> void:
	a.assign(i, what, value)
	for part: StringName in value if what == &"texture_set" else [what]:
		save.call(a, [i, part])
	if typeof(value) != TYPE_FLOAT:
		changed.emit()


## Adds a custom ground or slope texture, null removes it.
func _set_custom_ground(t: TerrainGroundType, i: int) -> void:
	var a: TerrainAppearance = get_appearance.call()
	if a:
		edited.emit("Custom ground" if t else "Remove ground", _set_custom.bind(a, i, t), _set_custom.bind(a, i, a.custom_entry(i)), false)


func _set_custom(a: TerrainAppearance, i: int, t: TerrainGroundType) -> void:
	a.set_custom(i, t)
	save.call(a, [i, &"type"])
	changed.emit()

#endregion

#region Files

## New files for the control with this ID: PackedScene for models, TerrainData for maps, otherwise Texture2D. A preview image may also be
## the path of its file. Where they do not come from the project, "resource_name" holds the name of the file.
func take_files(id: String, files: Array) -> void:
	var part := id.split("/")
	var kind: String = MEDIA.get(StringName(part[1]) if part.size() > 1 else &"", "")
	match part[0]:
		"new_type", "new_slope_type":
			_create_type(files, part[0] == "new_slope_type")
		"new_type_preview":
			if pending:
				_set_preview(pending, files[0])
				_finish_type()
		"new_foliage":
			var good := _check_files(files, part[1], true)
			if good:
				var t := TerrainFoliageType.new()
				t.set(StringName(part[1]), _typed(t.get(StringName(part[1])), good))
				t = _store_type(t, TerrainFoliageType.CUSTOM_ITEMS, good[0])
				if t:
					foliage_active = t
					foliage_chosen.assign([t])
					_add_type(foliage_types, t)
		"new_grass":
			var good := _check_files(files, "models", true)
			if good:
				var t := TerrainGrassType.new()
				t.models.assign(good)
				t.density = 5.0
				t.preview = Preview.next_to(good[0].resource_path)
				t = _store_type(t, TerrainGrassType.CUSTOM_GRASS, good[0])
				if t:
					_choose_grass(t)
					_add_type(grass_types, t)
		"new_decal":
			var good := _check_files(files, "images", true)
			if good:
				var t := TerrainDecalType.new()
				t.images.assign(good)
				t = _store_type(t, TerrainDecalType.CUSTOM_ITEMS, good[0])
				if t:
					_choose_decal(t)
					_add_type(decal_types, t)
		"media": # Replaces one, "media/scenes/0".
			var good := _check_files(files.slice(0, 1), kind, active_tool in [W.FOLIAGE, W.GRASS])
			if good:
				var list: Array = shown_type().get(StringName(part[1])).duplicate()
				list[part[2].to_int()] = good[0]
				_edit(StringName(part[1]), list)
		"media_add":
			var good := _check_files(files, kind, active_tool in [W.FOLIAGE, W.GRASS])
			if good:
				_edit(StringName(part[1]), shown_type().get(StringName(part[1])) + _typed(shown_type().get(StringName(part[1])), good))
		"preview":
			_edit(&"preview", files[0])
		"match_file": requested.emit(&"match_file", files[0])
		"new_ground", "new_slope":
			_create_ground(files[0], part[0] == "new_slope")
		"new_curb":
			var a := appearance()
			var slot := a.free_curb() if a else TerrainAppearance.CURB + TerrainAppearance.CURB_FIXED
			var t := TerrainGroundType.new()
			t.name = _stem(files[0]).capitalize()
			t.group = curb_set if curb_set not in [INCLUDED, OTHERS] else ""
			t.texture_image = files[0]
			curb_kind = slot - TerrainAppearance.CURB
			_set_custom_ground(t, slot)
			if active_tool == W.LINE and line:
				_change_line("curb_kind", curb_kind)
		"texture": # "texture/<ground>/<property>"
			var what := StringName(part[2])
			if part[1].to_int() < TerrainAppearance.CURB:
				_check_square(files[0])
			if what == &"texture_image":
				var texture_set := Import.companions_of(files[0].resource_path) if files[0].resource_path else {}
				texture_set.texture_image = files[0]
				_edit_ground(part[1].to_int(), &"texture_set", texture_set)
			else:
				_edit_ground(part[1].to_int(), what, files[0])
		"shape":
			var shape := BrushShape.from_image(files[0].get_image())
			if shape == null:
				reported.emit("%s cannot be used as a brush shape. It needs bright and dark areas." % name_of(files[0]), true)
				return
			var key: String = files[0].resource_path if files[0].resource_path else "own_%d" % shapes.size()
			shapes[key] = shape
			height_shape = key
			changed.emit()


static func name_of(file: Resource) -> String:
	var path := file.resource_path
	return file.resource_name if path.is_empty() or path.contains("::") or path.begins_with(Package.UNPACKED) else path.get_file()


static func _stem(file: Resource) -> String:
	return name_of(file).get_basename()


## The same kind of array with these entries.
static func _typed(like: Array, entries: Array) -> Array:
	var out := like.duplicate()
	out.assign(entries)
	return out


## Sorts out what is unusable and says what is unusual.
func _check_files(files: Array, kind: String, dense: bool, chain := false, floats := false, at_slope := false) -> Array:
	var out := []
	for file: Resource in files:
		if kind == "models" and file is PackedScene:
			var template := Template.new(file)
			for hint in template.check(chain, floats, at_slope):
				reported.emit("%s %s." % [name_of(file), hint], template.meshes.is_empty())
			if dense and template.triangles() > 500:
				reported.emit("%s has %d triangles. For dense growth, no more than 200 are recommended." % [name_of(file), template.triangles()], false)
			if template.meshes:
				out.append(file)
		elif kind != "models" and file is Texture2D:
			var image: Image = file.get_image().duplicate() if file.get_image() else null
			if image and (not image.is_compressed() or image.decompress() == OK) and image.detect_alpha() == Image.ALPHA_NONE:
				reported.emit("%s has no transparent background and appears as a rectangle." % name_of(file), false)
			out.append(file)
		else:
			reported.emit("%s does not fit here." % name_of(file), true)
	return out


func _check_square(texture: Texture2D) -> void:
	if texture.get_width() != texture.get_height():
		reported.emit("%s is not square and will be distorted." % name_of(texture), false)


## Gives a new type its name and keeps it.
func _store_type(t: Resource, folder: String, file: Resource) -> Resource:
	t.name = _stem(file).capitalize()
	return store.call(t, folder, _stem(file))


func _add_type(list: Array, t: Resource) -> void:
	if not list.has(t):
		list.append(t)
	changed.emit()


## A new object type needs a preview image. If there is none next to the first model, it waits for one.
func _create_type(files: Array, at_slope: bool) -> void:
	var category: TerrainObjectType.Category = MODEL_TOOLS[active_tool][0]
	var built := active_tool in Tools.BUILT
	var scenes: Array[PackedScene] = []
	scenes.assign(_check_files(files.filter(func(f: Resource) -> bool: return f is PackedScene), "models", false, built, category in [K.JETTY, K.BRIDGE], at_slope))
	if scenes.is_empty():
		return
	pending = Import.type_from(scenes, category, not built, at_slope)
	if built:
		pending.kind = Kind.CHAIN
	pending.name = _stem(scenes[0]).capitalize()
	pending.preview = Preview.next_to(scenes[0].resource_path)
	var pictures := files.filter(func(f: Resource) -> bool: return f is Texture2D) # On the tablet both can be chosen at once.
	if pictures:
		_set_preview(pending, pictures[0])
	if pending.preview or pictures:
		_finish_type()
		return
	open = "pick"
	changed.emit()
	for control in list():
		if control.id == "new_type_preview":
			files_needed.emit(control)


static func _set_preview(t: Resource, image: Variant) -> void:
	if image is String:
		t.preview = image
	else:
		t.set_meta(&"preview_image", Preview.prepare(image.get_image()))


func _finish_type() -> void:
	var t: TerrainObjectType = store.call(pending, TerrainObjectType.CUSTOM_ITEMS, _stem(pending.scenes[0]))
	pending = null
	open = ""
	if t == null:
		return
	if not types.has(t):
		types.append(t)
	if as_brush:
		scatter_types.append(t)
	choose_type(t)
	changed.emit()


func _create_ground(texture: Texture2D, at_slope: bool) -> void:
	_check_square(texture)
	var t := TerrainGroundType.new()
	t.name = _stem(texture).capitalize()
	t.group = ground_set if ground_set not in [INCLUDED, OTHERS] and not at_slope else ""
	t.texture_image = texture
	if texture.resource_path:
		var texture_set := Import.companions_of(texture.resource_path)
		t.normal_image = texture_set[&"normal_image"]
		t.height_image = texture_set[&"height_image"]
	var a := appearance()
	if at_slope:
		t.size = 6.0 # Rock faces look better with large tiles.
		var slot := a.free_slope() if a else TerrainAppearance.SLOPE
		slope_texture_index = slot - TerrainAppearance.SLOPE + TerrainAppearance.SLOPE_FIXED
		_set_custom_ground(t, slot)
		if slope_index >= 0:
			requested.emit(&"slope_texture", slope_texture_index)
		return
	var slot := a.free_slot() if a else TerrainAppearance.IS_FIXED
	if active_tool == W.ROAD:
		surface_kind = slot
	else:
		ground = slot
	_set_custom_ground(t, slot)

#endregion

#region Building blocks

func _add(control: Dictionary) -> Dictionary:
	_out.append(control)
	return control


func _heading(text: String, more := {}) -> void:
	_add({ t = "heading", id = "", text = text }.merged(more))


## A text that hint_set() can change if it has an ID.
func _hint(text: String, id := "", warns := false) -> void:
	_add({ t = "hint", id = id, text = text, warns = warns })


## "more": curve (small values get more room), free (typed values may lie outside), and for all of them "tip" and "place", see STRIP
## and PICK.
func _slider(id: String, text: String, from: float, to: float, step: float, value: float, unit: String, more := {}) -> void:
	_add({ t = "slider", id = id, text = text, from = from, to = to, step = step, value = value, unit = unit }.merged(more))


func _check(id: String, text: String, on: bool, tip := "", more := {}) -> void:
	_add({ t = "check", id = id, text = text, on = on, tip = tip }.merged(more))


## Buttons side by side of which one is chosen, or any number with "several". An entry is { value, text } and possibly tip, image or
## icon. "small": only images.
func _choice(id: String, text: String, items: Array, value: Variant, more := {}) -> void:
	_add({ t = "choice", id = id, text = text, items = items, value = value }.merged(more))


func _select(id: String, text: String, items: Array, value: Variant, tip := "", more := {}) -> void:
	_add({ t = "select", id = id, text = text, items = items, value = value, tip = tip }.merged(more))


## "more": label (stands in front of it), image, on (it stays pressed), off (cannot be pressed), remove (ID of a small button next to
## it), files (kind of files that take_files() then gets: models, images, texture, shape, preview or map), several, title.
func _button(id: String, text: String, tip := "", more := {}) -> void:
	_add({ t = "button", id = id, text = text, tip = tip }.merged(more))


## Small images are only made once. Returns the key for "images".
func _picture(source: Variant) -> String:
	if source is Color or source is Texture2D:
		if not _thumbs.has(source):
			if source is Texture2D and Time.get_ticks_msec() > _pictures_until:
				_continue_pictures()
				return ""
			_thumbs[source] = _swatch(source) if source is Color else _thumb(source)
		source = _thumbs[source]
	if not source is Image:
		return ""
	var key := str((source as Image).get_instance_id())
	images[key] = source
	return key


## With hundreds of textures the small images take seconds. Then they arrive bit by bit, and until then there is a color.
func _continue_pictures() -> void:
	if _pictures_open:
		return
	_pictures_open = true
	(Engine.get_main_loop() as SceneTree).create_timer(0.05).timeout.connect(func() -> void:
		_pictures_open = false
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): # Drawing the controls again now would swallow the click.
			_continue_pictures()
		else:
			changed.emit())


static func _swatch(color: Color) -> Image:
	var out := Image.create_empty(THUMB, THUMB, false, Image.FORMAT_RGBA8)
	out.fill(color)
	return out


static func _thumb(texture: Texture2D) -> Image:
	if texture.has_meta(&"small"):
		return texture.get_meta(&"small")
	return Preview.small(TerrainWorld.Relief.pixels_of(texture), THUMB)


## Small relief of a brush shape lit from the top left, without a shape a soft circle.
func _relief(key: String) -> String:
	if not _thumbs.has("shape/" + key):
		var values := PackedFloat32Array()
		if key:
			var small := shapes[key].duplicate() as Image
			small.resize(THUMB, THUMB, Image.INTERPOLATE_TRILINEAR)
			small.clear_mipmaps()
			small.convert(Image.FORMAT_RF)
			values = small.get_data().to_float32_array()
		var out := Image.create_empty(THUMB, THUMB, false, Image.FORMAT_RGBA8)
		for y in THUMB:
			for x in THUMB:
				var c := Color.WHITE
				if key:
					var here := values[y * THUMB + x]
					var light := 2.0 * here - values[y * THUMB + maxi(x - 1, 0)] - values[maxi(y - 1, 0) * THUMB + x]
					c = Color.from_hsv(0.0, 0.0, clampf(0.35 + here * 0.5 + light * 1.5, 0.0, 1.0), smoothstep(0.0, 0.12, here))
				else:
					c.a = 1.0 - smoothstep(0.2, 1.0, (Vector2(x, y) * 2.0 / (THUMB - 1) - Vector2.ONE).length())
				out.set_pixel(x, y, c)
		_thumbs["shape/" + key] = out
	return _picture(_thumbs["shape/" + key])


static func number(value: float, digits := 1) -> String:
	return String.num(value, digits).trim_suffix(".0").replace(".", ",")

#endregion

#region The list

func heading() -> String:
	return Tools.button_name(Tools.button_of(active_tool))


func help() -> String:
	if is_pond():
		return HELP_POND
	if active_tool == W.SLOPE:
		return SLOPE[slope][1]
	if active_tool == W.SELECTION and objects:
		return HELP_OBJECTS
	if draws_outline():
		return HELP_OUTLINE
	if is_stamp():
		return "Press to show the result, release to place the shape on the ground once." if active_tool == W.RAISE else "Release to press the shape into the ground once."
	if active_tool in Tools.PLACED and as_brush:
		return HELP_BRUSH
	if active_tool in Tools.PLACED and as_row:
		return HELP_ROW
	return HELP[active_tool][0]


## What the reversed tool does, empty if there is nothing to reverse.
func reversed_text() -> String:
	if active_tool == W.SLOPE:
		return SLOPE[slope][2]
	if limited and active_tool in [W.RAISE, W.LOWER]:
		return "Wear down bumps" if active_tool == W.RAISE else "Fill hollows"
	return HELP[active_tool][1] if HELP[active_tool].size() > 1 else ""


static func _group_of(first: int) -> String:
	for name_: String in Tools.BUTTONS:
		if Tools.BUTTONS[name_].any(func(tools: Array) -> bool: return tools[0] == first):
			return name_
	return ""


## The groups of the rail, each { name, icon, on, first, tools }. "first" and the entries of "tools" are for act("button").
func groups() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var here: int = Tools.button_of(active_tool)[0]
	for name_: String in Tools.BUTTONS:
		var on := _group_of(here) == name_
		var shown: int = here if on else _last_button.get(name_, Tools.BUTTONS[name_][0][0])
		out.append({ name = "%s: %s" % [name_, Tools.button_name(Tools.button_of(shown))], icon = _icon_of(shown), on = on, first = shown,
				tools = Tools.BUTTONS[name_].map(func(tools: Array) -> Dictionary: return { first = tools[0], name = Tools.button_name(tools), icon = _icon_of(tools[0]), on = tools[0] == here,
						tip = HELP[tools[0]][0] if tools.size() == 1 else ", ".join(tools.map(func(w: int) -> String: return Tools.TOOLS[w][0])) }) })
	return out


## A button shows the tool chosen there last.
func _icon_of(first: int) -> String:
	return Tools.TOOLS[_last_tool.get(first, first)][1]


## Everything that is visible, see the top of this file. "picked" is the chosen entry of the selection, or empty.
func view() -> Dictionary:
	var all := list()
	var part := func(place: String) -> Array: return all.filter(func(c: Dictionary) -> bool: return c.get("place", "panel") == place)
	var pick: Array = part.call("pick")
	var picked := {}
	for c: Dictionary in pick:
		if c.t == "choice" and c.id != "ground_set" and not picked:
			var chosen: Array = [c.chosen] if c.has("chosen") else c.items.filter(func(i: Dictionary) -> bool: return i.value in c.value if c.get("several", false) else i.value == c.value)
			if chosen:
				picked = chosen[-1]
	# Kinds first, then the sliders, then what is switched.
	var strip := []
	for kinds: Array in [["choice", "select"], ["slider"], ["check", "button"]]:
		strip.append_array(part.call("strip").filter(func(c: Dictionary) -> bool: return c.t in kinds))
	return { tool = active_tool, groups = groups(), heading = heading(), help = help(), strip = strip, pick = pick, picked = picked,
			panel = part.call("panel"), shows_panel = panel and open in ["", "tools"], open = open, menu = map_list() }


## All controls for the chosen tool.
func list() -> Array[Dictionary]:
	_out = []
	_pictures_until = Time.get_ticks_msec() + PATIENCE
	images.clear()
	_list_pick()
	_list_kinds()
	match active_tool:
		W.CONNECT: _list_connection()
		W.LINE: _list_line()
		W.SELECTION: _list_objects()
	_list_strip()
	_list_patch()
	_list_values()
	_list_type_settings()
	return _out


## What to paint, with everything that adds something new to it.
func _list_pick() -> void:
	if pending:
		_heading("New: " + pending.name, PICK)
		_button("new_type_preview", "Choose preview image …", "Every type needs a small image for the selection.", { files = "preview", title = "Choose preview image for “%s” (required)" % pending.name }.merged(PICK))
		_button("discard_pending", "Cancel", "", PICK)
		return
	match active_tool:
		W.RAISE, W.LOWER:
			_choice("height_shape", "", ([""] + shapes.keys()).map(func(key: String) -> Dictionary: return { value = key, text = "Round or square" if key.is_empty() else String(BrushShape.BUNDLED.get(key, key.get_file())), image = _relief(key) }), height_shape, { small = true }.merged(PICK))
			_button("shape", "+ Custom image …", "Grayscale image as brush shape: white raises the most, black not at all. It fades out toward the edge by itself; of wide images only the center counts.\nEXR images give the finest results, PNG only has 256 height levels.", { files = "shape", title = "Choose image for the brush shape" }.merged(PICK))
		W.GROUND:
			ground = _list_grounds("ground", _names_of_grounds(), ground)
		W.ROAD:
			surface_kind = _list_grounds("surface_kind", Tools.SURFACES, surface_kind)
		W.TINT:
			_choice("tint_color", "", Tools.TONES.keys().map(func(n: String) -> Dictionary: return { value = Tools.TONES[n], text = n, image = _picture(Tools.TONES[n]) })
					+ ([] if Tools.TONES.values().has(tint_color) else [{ value = tint_color, text = "Your own", image = _picture(tint_color) }]), tint_color, PICK)
			_add({ t = "color", id = "tint_color", text = "Color", value = tint_color }.merged(PICK))
		W.SLOPE_TEXTURE:
			_list_slope_textures()
		W.FOLIAGE:
			_choice("foliage", "", range(foliage_types.size()).map(func(i: int) -> Dictionary: return { value = i, text = foliage_types[i].name, icon = "lake" if foliage_types[i].where == TerrainFoliageType.Where.UNDER_WATER else "foliage" }), foliage_chosen.map(foliage_types.find), { several = true }.merged(PICK))
			_button("new_foliage/images", "+ From image …", "Your own plant from an image with a transparent background. Several are mixed.", { files = "images", several = true, title = "Choose images with a transparent background" }.merged(PICK))
			_button("new_foliage/models", "+ From model …", "Your own plant from small 3D models. Several are mixed.", { files = "models", several = true, title = "Choose small plant models" }.merged(PICK))
		W.DECAL:
			_choice("decal", "", range(decal_types.size()).map(func(i: int) -> Dictionary: return { value = i, text = decal_types[i].name, image = _picture(decal_types[i].images[0]) if decal_types[i].images else "" }), decal_types.find(decal_type), PICK)
			_button("new_decal", "+ Custom images …", "New decal from images with a transparent background. Several are mixed.", { files = "images", several = true, title = "Choose images with a transparent background" }.merged(PICK))
		W.GRASS:
			_choice("grass", "", [{ value = -1, text = "Blades", icon = "grass", tip = "Drawn blades whose number, height and width you set freely." }]
					+ range(grass_types.size()).map(func(i: int) -> Dictionary: return _type_entry(i, grass_types[i], "Finished model, about %s m high" % number(grass_types[i].custom_height(), 2))), grass_types.find(grass_model), PICK)
			_button("new_grass", "+ Custom grass model …", "One whole tuft per model, origin at its base, preferably under 200 triangles. Several are mixed.", { files = "models", several = true, title = "Choose grass models" }.merged(PICK))
		_ when MODEL_TOOLS.has(active_tool):
			# Everything behind the same button. The type decides which tool it is.
			var tools := Tools.button_of(active_tool)
			var entries := _object_entries(func(t: TerrainObjectType) -> bool: return Tools.tool_of(t) in tools)
			entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [tools.find(Tools.tool_of(types[a.value])), a.value] < [tools.find(Tools.tool_of(types[b.value])), b.value])
			if scatters():
				_choice("scatter_types", "", entries, scatter_types.map(types.find), { several = true }.merged(PICK))
			else:
				_choice("type", "", entries, types.find(type), PICK)
			const TIP := "Several models are mixed. What they must meet is described in addons/terrain_editor/MODELS.md."
			_button("new_type", "+ Custom %s …" % MODEL_TOOLS[active_tool][1], TIP, { files = "models", several = true, title = "Models for the " + MODEL_TOOLS[active_tool][1] }.merged(PICK))
			if active_tool == W.PLANT:
				_button("new_slope_type", "+ Custom plant for slopes …", "Your own models that grow out of a wall. The model's +Z must point away from the slope.", { files = "models", several = true, title = "Models for slopes" }.merged(PICK))


## Which kind of it, or how it is drawn: buttons side by side in the strip.
func _list_kinds() -> void:
	var tools := Tools.button_of(active_tool)
	if tools.size() > 1 and not MODEL_TOOLS.has(active_tool):
		var items := []
		for w: int in tools:
			items.append({ value = w, text = Tools.TOOLS[w][0], tip = HELP[w][0] })
			if w == W.LAKE:
				items.append({ value = POND, text = "Pond", tip = HELP_POND }) # Lake and pond are one tool with two kinds.
		_choice("tool", "", items, POND if is_pond() else active_tool, STRIP)
	match active_tool:
		W.SLOPE:
			_choice("slope", "", SLOPE.keys().map(func(k: int) -> Dictionary: return { value = k, text = SLOPE[k][0], tip = SLOPE[k][1] }), slope, STRIP)
		W.GRASS when grass_model == null:
			var names := Tools.GRASS.keys()
			_choice("grass_preset", "", range(names.size()).map(func(i: int) -> Dictionary: return { value = i, text = names[i], tip = "Sets density, height and width of the blades to match." }), names.find_custom(func(n: String) -> bool: return Tools.GRASS[n] == [grass_blades, grass_height, grass_width, grass_tuft]), STRIP)
		W.CONNECT:
			_choice("side", "", range(4).map(func(i: int) -> Dictionary: return { value = i, text = SIDES[i] }), side, STRIP)
	if not active_tool in Brush.OUTLINES:
		return
	var items := []
	if active_tool in Tools.PLACED:
		items = [{ value = "single", text = "Single", tip = "Places exactly one, with a preview." }, { value = "row", text = "Row", tip = "Follows the pointer for as long as you hold." },
				{ value = "brush", text = "Brush", tip = "Paints them freely and loosely, one kind or several mixed." }]
	else:
		items = [{ value = "line", text = "Line", tip = "Follows the pointer for as long as you hold." }]
	items.append({ value = "outline", text = "Outline", tip = "Drag out a closed shape and release, for example a hedge or a river around a house. The inside stays empty." })
	_choice("draw", "", items, "brush" if scatters() else "outline" if as_outline else "line" if not active_tool in Tools.PLACED else "row" if as_row else "single", STRIP)
	if draws_outline():
		_list_corners()


func _list_corners() -> void:
	_choice("angular", "Shape", [{ value = false, text = "Round", tip = "Circle, or an ellipse if you drag it out." }, { value = true, text = "Square", tip = "For straight edges and right angles." }], angular)
	if drags_patch() or draws_outline():
		_check("equal_sided", "Equal sides", equal_sided, _key("A circle or a square.", "Ctrl"))


## Without a keyboard there is no point in naming keys.
func _key(tip: String, key: String) -> String:
	return tip if on_touch else (tip + "\nAlso while you hold " + key + ".").strip_edges()


## Brush or area, round or square.
func _list_patch() -> void:
	if can_patch():
		_choice("as_patch", "Tool", [{ value = false, text = "Brush", tip = "Paints for as long as you hold." }, { value = true, text = "Area", tip = "Drag out an area and release; the whole area is then done at once." }], as_patch)
		if has_corners() or as_patch:
			_list_corners()


## Size, strength and what turns the tool around. Always within reach.
func _list_strip() -> void:
	if size > 0.0 and not drags_patch():
		var limits := size_range()
		size = clampf(size, limits[0], limits[1])
		_slider("size", "Width" if Brush.is_line(active_tool) else "Size", limits[0], limits[1], 0.05 if active_tool == W.DECAL else 0.5 if limits[0] >= 0.5 else 0.1, size, "m", { place = "strip", curve = true, tip = _key("", "Ctrl and turn the mouse wheel") })
	if strength > 0.0 and not is_stamp() and not (active_tool == W.SLOPE and slope == Brush.Slope.LEDGE) and not (drags_patch() and active_tool in [W.RAISE, W.LOWER]):
		_slider("strength", "Density" if scatters() or active_tool == W.FOLIAGE else "Strength", 5.0, 100.0, 5.0, strength, "%", STRIP)
	if reversed_text() and not active_tool in [W.RAISE, W.LOWER]: # Those two are next to each other anyway.
		_check("reverse", reversed_text(), reverse, _key("Turns the tool around.", "Shift"), STRIP)
	if can_smooth() and active_tool != W.SMOOTH:
		_check("smoothing", "Smooth shore" if active_tool in [W.LAKE, W.SEA] else "Smooth", smoothing, _key("Smooths in the size of this tool.", "Ctrl"), STRIP)
	if draws_line() and not draws_outline():
		_check("straight", "Straight", straight, _key("A straight line from start to end.", "Ctrl"), STRIP)
		_check("angle", "45° steps", angle, _key("", "Ctrl and Shift"), STRIP)
	if active_tool == W.LINE and line:
		_button("remove_point", "Delete point", _key("", "Delete"), { place = "strip", off = line_point < 0 })
		_button("remove_line", "Delete line", "Removes all of its pieces." if line.kind == TerrainLine.Kind.ROW else "The ground below returns to how it was before.", STRIP)
		_check("snaps", "Snap (50 cm)", snaps, _key("", "Ctrl"), STRIP)


func _list_values() -> void:
	if scatters():
		_check("only_suitable", "Only where it fits", only_suitable, "Leaves paths and water clear. On slopes from about 37° only the types for slopes grow, all others only on flatter meadow, forest floor and sand.")
	elif MODEL_TOOLS.has(active_tool):
		_list_placing()
	match active_tool:
		W.RAISE, W.LOWER:
			var name_ := "Height" if active_tool == W.RAISE else "Depth"
			if drags_patch():
				_slider("patch_height", name_, 0.1, 40.0, 0.1, patch_height, "m", { curve = true, tip = "How much the whole area changes at once." })
			if has_shape():
				_check("stamps", "As stamp", stamps, "One press places the shape exactly once, at the height you set.\nOff: the ground grows for as long as you hold.")
				if stamps:
					_slider("stamp_height", name_, 0.5, 40.0, 0.1, stamp_height, "m", { curve = true, tip = "How much one press changes at the highest point of the shape." })
				_slider("shape_rotation", "Rotation", 0.0, 360.0, 1.0, shape_rotation, "°", { tip = _key("", "Ctrl and Shift and turn the mouse wheel") })
				_check("shape_randomize", "Rotate differently each time", shape_randomize, "Rotates the shape randomly after each stroke so that no two mountains look alike.")
			_check("limited", "Only fill hollows" if active_tool == W.RAISE else "Only wear down bumps", limited, "Only raises what is lower than the spot where you start, and never beyond it." if active_tool == W.RAISE else "Only lowers what is higher than the spot where you start, and never below it.")
		W.FLATTEN:
			_check("use_fixed_height", "Fixed height", use_fixed_height, "Pulls the ground to a set height instead of the one where you start.\nMeasured from the terrain's origin.")
			if use_fixed_height: # High mountains and deep lakes lie outside the slider, typing and picking still work.
				_slider("fixed_height", "Height", -30.0, 60.0, 0.05, fixed_height, "m", { free = true })
			_button("picks_height", "Now pick a spot in the terrain …" if picks_height else "Pick height", "The height at the next spot you press becomes the fixed height.", { on = picks_height })
		W.PLATEAU:
			_slider("step_height", "Step", 0.5, 6.0, 0.5, step_height, "m", STRIP)
		W.SLOPE when slope == Brush.Slope.LEDGE:
			_slider("slope_transition", "Transition", 0.5, 6.0, 0.5, slope_transition, "m", { tip = "How widely the edge runs out into the slope, up to twice as far on high walls. Small looks broken off, large looks like a gentle knoll." })
			_slider("unrest", "Uneven", 0.0, 100.0, 5.0, unrest, "%", { tip = "0 draws smooth edges. Above that the ledge looks like natural rock." })
		W.GROUND, W.TINT:
			_check("only_steepness", "Only certain steepness", only_steepness, "Only paints where the ground is as steep as you set. 0° is level, 45° a steep slope.\nWhatever is affected lights up inside the brush circle.")
			if only_steepness:
				_slider("steepness_from", "From", 0.0, 90.0, 1.0, steepness_from, "°")
				_slider("steepness_to", "To", 0.0, 90.0, 1.0, steepness_to, "°")
		W.ROAD:
			_list_curb("", curb_kind if with_curb else 0, curb_width, curb_height)
			_check("road_hard", "Hard edge", road_hard or with_curb, TIP_HARD, { off = with_curb })
			_slider("road_irregular", "Irregular", 0.0, 100.0, 5.0, road_irregular, "%", { tip = TIP_IRREGULAR })
			_check("road_flatten", "Flatten ground below", road_flatten, "Smooths the ground under the road. Where it crosses a step, a ramp is created.")
		W.RIVER, W.LAKE, W.SEA:
			_list_water()
		W.GRASS:
			_list_grass()
		W.DECAL:
			if RenderingServer.get_current_rendering_method() == "gl_compatibility" and not on_touch:
				_hint("The Compatibility renderer does not show decals. Use Forward+ or Mobile.", "", true)
			_slider("dispersion", "Scattering", 0.0, 5.0, 0.1, dispersion, "m", { tip = "0 sticks it exactly under the pointer. Above that, the images spread randomly around it." })
		W.ERASER:
			_check("also_ground", "Roads and ground too", also_ground, "Also resets the ground to meadow and removes tints.")
	if drags_patch() and active_tool in [W.RAISE, W.LOWER, W.SMOOTH, W.FLATTEN, W.TINT]:
		_slider("patch_edge", "Edge", 0.0, 30.0, 0.5, patch_edge, "m", { tip = "How widely the area fades out at its edge. 0 gives a hard edge." })


func _list_water() -> void:
	var t := depth_now()
	if is_pond():
		var chosen := Brush.PONDS.find_custom(func(v: Array) -> bool: return pond_clear == v[2] and is_equal_approx(pond_edge, v[3]) and pond_bed == v[4])
		_choice("pond_preset", "Preset", range(Brush.PONDS.size()).map(func(i: int) -> Dictionary: return { value = i, text = Brush.PONDS[i][0], tip = Brush.PONDS[i][1] }), chosen)
		_choice("pond_bed", "Bed", [{ value = Brush.Bed.FOREST_FLOOR, text = "Forest floor", tip = "Dark green with leaves." }, { value = Brush.Bed.MUD, text = "Mud", tip = "Almost black." }], pond_bed)
		_check("pond_upright", "Vertical walls", pond_upright, "On: the walls drop straight down, and it is fully deep right away.\nOff: steep slopes. If you start inside a pond, its walls still apply.")
		_check("pond_clear", "Clear water", pond_clear, "On: you can see the walls and the bed.\nOff: blue water like a lake.")
		_slider("pond_edge", "Rock rim", TerrainData.POND_EDGE_MIN, TerrainData.POND_EDGE_MAX, 0.1, pond_edge, "m", { tip = "How high the wall stands above the water. If you start inside a pond, its rim still applies." })
	_list_depth("depth/", _water_kind(), t, 1.0, STRIP)
	if active_tool == W.RIVER:
		_slider("depth/current", "Current", 0.0, 4.0, 0.1, t.current, "m/s", { tip = "How fast the river flows in the middle. It carries characters and floating things along.\n0 is still water. It flows faster on slopes by itself." })
	if not is_pond():
		_check("depth/walkable", "Shore stays walkable", t.walkable, TIP_WALKABLE)
		_check("sandy_shore", "Sandy shore", sandy_shore, "Paints a strip of sand around the water.")
	var hint := _depth_hint()
	_hint(hint[0], "depth_hint", hint[1])


## Fixed, from – to or natural, for new water and for a finished river. "percent": what the variation has to be multiplied by.
func _list_depth(id: String, kind: int, t: Dictionary, percent: float, main := {}) -> void:
	var deepest: float = Brush.MAX_DEPTH[kind]
	_select(id + "mode", "Depth", [{ value = Brush.Depth.IS_FIXED, text = "Fixed value" }, { value = Brush.Depth.FROM_TO, text = "Variable (from – to)" }, { value = Brush.Depth.NATURAL, text = "Natural variation" }], t.mode,
			"Fixed: equally deep everywhere.\nVariable: alternates between shallow and deep spots.\nNatural: uneven bed around the value you set.")
	if t.mode == Brush.Depth.FROM_TO:
		_slider(id + "from", "From", Brush.MIN_DEPTH, deepest, 0.5, t.from, "m")
		_slider(id + "to", "To", Brush.MIN_DEPTH, deepest, 0.5, t.to, "m")
	else:
		_slider(id + "depth", "Depth" if main else "Meters", Brush.MIN_DEPTH, deepest, 0.5, t.depth, "m", main)
	if t.mode == Brush.Depth.NATURAL:
		_slider(id + "variation_amount", "Varies", 10.0, 50.0, 5.0, t.variation_amount * percent, "%", { tip = "How far the bed deviates up and down, at most to the allowed depth." })


## How wide the water has to be for the desired depth: [text, too narrow].
func _depth_hint() -> Array:
	var t := depth_now()
	if is_pond() and pond_upright:
		return ["With vertical walls it is this deep right from the edge.", false]
	var deep: float = maxf(t.from, t.to) if t.mode == Brush.Depth.FROM_TO else t.depth
	if t.mode == Brush.Depth.NATURAL:
		deep = minf(deep * (1.0 + t.variation_amount / 100.0), Brush.MAX_DEPTH[_water_kind()])
	var width := Brush.required_width(deep, _water_kind(), t.walkable, pond_edge if is_pond() else Brush.SHORE)
	var narrow: bool = active_tool == W.RIVER and size < width
	return ["For a depth of %s m, paint at least %d m wide.%s" % [number(deep), ceili(width), " The river is narrower right now and becomes shallower." if narrow else ""], narrow]


func _list_grass() -> void:
	if grass_model:
		_slider("model_density", "Density", 0.5, 20.0, 0.5, model_density, "/m²", { curve = true, tip = "How many tufts stand on one square meter.\nDense grass costs performance, especially on phones." })
		_slider("model_height", "Height", 0.05, 3.0, 0.05, model_height, "m", { place = "strip", curve = true, tip = "The model scales as a whole. From 0.5 m it counts as tall grass in the game and triggers its signals." })
		_slider("model_width", "Width", 30.0, 300.0, 5.0, model_width, "%", { curve = true, tip = "Makes the tufts narrower or wider without changing their height." })
	else:
		_slider("grass_blades", "Density", 1.0, 60.0, 1.0, grass_blades, "blades", { curve = true, tip = "How many blades each tuft has.\nDense grass costs performance, especially on phones." })
		_slider("grass_height", "Height", 0.05, 3.0, 0.05, grass_height, "m", { place = "strip", curve = true, tip = "From 0.5 m it counts as tall grass in the game and triggers its signals." })
		_slider("grass_width", "Width", 0.5, 30.0, 0.5, grass_width, "cm", { curve = true, tip = "Width of a blade at the ground. Narrow blades look finer but need more density." })
		_slider("grass_tuft", "Tufts", 0.5, 20.0, 0.5, grass_tuft, "/m²", { curve = true, tip = "How many tufts stand on one square meter. More closes gaps between them." })
	_check("only_suitable", "Only where it fits", only_suitable, "Leaves paths clear: dirt, rock, paving, asphalt, gravel and your own grounds.")


#region Models and other types

func _type_entry(i: int, t: Resource, about: String) -> Dictionary:
	var image := _picture(Preview.image_of(t))
	var out := { value = i, text = t.name, tip = "%s\n%s\n%s%s" % [t.name, about, t.resource_path, "" if image else "\nThe preview image is still missing."] }
	out.merge({ image = image } if image else { icon = "no_image" })
	return out


func _object_entries(which: Callable) -> Array:
	return range(types.size()).filter(func(i: int) -> bool: return which.call(types[i])).map(func(i: int) -> Dictionary:
		var t := types[i]
		return _type_entry(i, t, "Joins without gaps" if t.kind == Kind.CHAIN else "Single, grows on slopes" if t.at_slope() else "Single, spacing about %s m" % number(t.spacing)))


## How a single one or a row turns out.
func _list_placing() -> void:
	if type == null or scatters():
		return
	if places(false):
		_slider("placed_size", "Size", 20.0, 300.0, 5.0, placed_size, "%", { place = "strip", curve = true, tip = _key("", "Ctrl and turn the mouse wheel") })
		_slider("placed_rotation", "Rotation", 0.0, 360.0, 1.0, placed_rotation, "°", { place = "strip", tip = _key("", "Ctrl and Shift and turn the mouse wheel") })
		_check("placed_randomize", "Vary each one", placed_randomize, "Rotates each one randomly, makes it slightly larger or smaller and switches models. Off: all are placed exactly as set.")
		if not placed_randomize and type.scenes.size() > 1:
			_select("placed_model", "Model", range(type.scenes.size()).map(func(i: int) -> Dictionary: return { value = i, text = _stem(type.scenes[i]).capitalize() if type.scenes[i] and name_of(type.scenes[i]) else "Model %d" % (i + 1) }), placed_model % type.scenes.size())
	elif type.kind == Kind.SINGLE:
		_slider("spacing", "Spacing", 0.5, 15.0, 0.1, spacing, "m", STRIP)
		_slider("rows", "Rows", 1.0, 5.0, 1.0, rows, "×")


## The settings of the shown type. They apply everywhere it is used.
func _list_type_settings() -> void:
	match active_tool:
		W.GROUND: _list_ground(ground)
		W.ROAD: _list_ground(surface_kind)
		W.SLOPE_TEXTURE when slope_texture_index >= TerrainAppearance.SLOPE_FIXED: _list_ground(TerrainAppearance.SLOPE + slope_texture_index - TerrainAppearance.SLOPE_FIXED)
		W.SLOPE_TEXTURE when slope_texture_index > 0: _list_ground(TerrainAppearance.SLOPE_REPLACEMENT + slope_texture_index)
		W.SLOPE_TEXTURE: _list_ground(TerrainData.Ground.ROCK, "Slope: " + String(TerrainAppearance.SLOPE_KINDS[0].name))
	var t := shown_type()
	if t == null:
		return
	_heading("Type: " + t.name)
	if t is TerrainFoliageType and not t is TerrainGrassType:
		_slider("edit/density", "Per m²", 0.1, 100.0, 0.1, t.density, "", { curve = true, free = true, tip = "Plants per square meter at full brush density. You can type values beyond the slider.\nVery dense growth costs performance, especially on phones. A shorter view distance makes up for it." })
		_hint(_density_hint(), "density_hint", true)
		if t.images:
			_slider("edit/image_height", "Height", 0.05, 3.0, 0.05, t.image_height, "m")
		_slider("edit/wind", "Wind", 0.0, 1.0, 0.05, t.wind, "")
	elif t is TerrainDecalType:
		_slider("edit/opacity", "Opacity", 0.05, 1.0, 0.05, t.opacity, "")
	elif t is TerrainObjectType:
		if t.kind == Kind.CHAIN:
			_select("edit/long_axis", "Lengthwise", [{ value = 0, text = "Longer side" }, { value = 1, text = "X" }, { value = 2, text = "Z" }], t.long_axis, "Which side of the model follows the line. If the pieces lie crosswise, change it here.")
		if t.spans:
			_slider("edit/arch", "Arch", 0.0, 0.25, 0.01, t.arch, "", { tip = "How far the middle rises, relative to the length of the bridge. 0 is straight." })
	if &"preview" in t:
		var image := _picture(Preview.image_of(t))
		_button("preview", Preview.path_of(t).get_file() if Preview.path_of(t) else "Replace …" if image else "Missing, please choose …", "Change the image for the selection, in any image format.", { label = "Preview", files = "preview", title = "Choose preview image for " + t.name }.merged({ image = image } if image else { icon = "no_image" }))
	for field: StringName in MEDIA:
		if not field in t or (t is TerrainObjectType and field != &"scenes"):
			continue
		var entries: Array = t.get(field)
		for i in entries.size():
			_button("media/%s/%d" % [field, i], name_of(entries[i]) if entries[i] and name_of(entries[i]) else "Model %d" % (i + 1) if MEDIA[field] == "models" else "Image %d" % (i + 1), "Replace it. What is already on the map changes too.",
					{ files = MEDIA[field], title = "Replace", image = _picture(entries[i]) if entries[i] is Texture2D else "" }.merged({ remove = "media_remove/%s/%d" % [field, i] } if _media_count(t) > 1 else {}))
		_button("media_add/" + field, "+ Add %s …" % MEDIA[field].trim_suffix("s"), "More variants. They are mixed randomly, also in what is already on the map.", { files = MEDIA[field], several = true, title = "Add " + MEDIA[field] })
	if t is TerrainObjectType and _original(t) and _original(t).scenes != t.scenes:
		_button("restore", "Restore original")
	_list_inspected(t, "Change everything else about this type, such as name, size, color and view distance.")
	var mark: Dictionary = t.get_meta(&"asset", {})
	if mark:
		_hint("From %s: %s. The file determines these values, changes here will not last." % [Import.FILE, ", ".join(mark.key)])


static func _media_count(t: Resource) -> int:
	return MEDIA.keys().reduce(func(sum: int, field: StringName) -> int: return sum + (t.get(field).size() if field in t else 0), 0)


static func _original(t: TerrainObjectType) -> TerrainObjectType:
	var path := TerrainObjectType.BUNDLED.path_join(t.resource_path.get_file())
	return load(path) as TerrainObjectType if t.resource_path != path and ResourceLoader.exists(path) else null


## Says how many plants can stand around the camera if there are many.
func _density_hint() -> String:
	var t := foliage_active
	var around := t.density * PI * t.view_distance * t.view_distance
	return "Up to %d,000 plants within view distance. For phones, reduce the view distance or paint more thinly." % roundi(around / 1000.0) if around > 100000.0 else ""


## In Godot the inspector shows everything else, on the tablet a list of all exported properties.
func _list_inspected(target: Resource, tip: String) -> void:
	_button("inspect", "More settings …", tip, { on = inspected == target } if on_touch else {})
	if inspected == target and target:
		_list_properties(target)


func _list_properties(target: Resource) -> void:
	for p in target.get_property_list():
		if p.usage & PROPERTY_USAGE_GROUP and p.name and p.name != "Resource":
			_heading(p.name)
		if not p.usage & PROPERTY_USAGE_EDITOR or not p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var id: String = "property/" + p.name
		var text: String = p.name.capitalize()
		var value: Variant = target.get(p.name)
		var parts: PackedStringArray = p.hint_string.split(",")
		match p.type:
			TYPE_BOOL: _check(id, text, value)
			TYPE_STRING when p.hint != PROPERTY_HINT_FILE: _add({ t = "name", id = id, text = text, value = value })
			TYPE_COLOR: _add({ t = "color", id = id, text = text, value = value })
			TYPE_INT when p.hint == PROPERTY_HINT_ENUM: _select(id, text, range(parts.size()).map(func(i: int) -> Dictionary: return { value = parts[i].get_slice(":", 1).to_int() if ":" in parts[i] else i, text = parts[i].get_slice(":", 0) }), value)
			TYPE_FLOAT when p.hint == PROPERTY_HINT_RANGE:
				var unit := Array(parts).filter(func(s: String) -> bool: return s.begins_with("suffix:"))
				_slider(id, text, parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), value, unit[0].trim_prefix("suffix:") if unit else "", { free = "or_greater" in parts })
	# Lists such as images have their own buttons.

#endregion

#region Grounds and slopes

func _read_ground(i: int, what: StringName) -> Variant:
	var a := appearance()
	return (a if a else TerrainAppearance.new()).read(i, what)


static func _names_of_grounds() -> Dictionary:
	var out := {}
	for i in TerrainAppearance.IS_FIXED:
		out[i] = String(TerrainData.GROUND_NAMES[i])
	return out


## Numbers and names of the included and custom grounds, without those hidden in the cfg. "used" is always listed.
func _ground_names(bundled: Dictionary, used := -1) -> Dictionary:
	var names := bundled.duplicate()
	var a := appearance()
	for i in a.grounds() if a else PackedInt32Array():
		if i >= TerrainAppearance.IS_FIXED:
			names[i] = a.custom_entry(i).name
	var out := {}
	for i: int in Import.selectable("ground", names.keys(), [used]):
		out[i] = names[i]
	return out


func _set_of(i: int) -> String:
	if i < TerrainAppearance.IS_FIXED or i >= TerrainAppearance.CURB and i < TerrainAppearance.CURB + TerrainAppearance.CURB_FIXED:
		return INCLUDED
	return _read_ground(i, &"group") if _read_ground(i, &"group") else OTHERS


## The grounds or curbs of the chosen set. Above them the sets, as soon as there are any. "which" is the variable with the chosen set,
## "from" is added to the numbers to address them in the appearance.
func _choose_by_set(which: StringName, id: String, names: Dictionary, chosen: int, more := {}, from := 0) -> void:
	var sets := {}
	for i: int in names:
		sets[_set_of(from + i)] = true
	var own := sets.keys().filter(func(s: String) -> bool: return s not in [INCLUDED, OTHERS])
	if own.is_empty() or get(which) not in sets:
		set(which, "")
	if own:
		own.sort()
		var items := [{ value = "", text = "All" }]
		for s: String in [INCLUDED] + own + [OTHERS]:
			if sets.has(s):
				items.append({ value = s, text = { INCLUDED: "Included", OTHERS: "Others" }.get(s, s) })
		_choice(String(which), "", items, get(which), more)
	var shown := names.keys().filter(func(i: int) -> bool: return get(which) in ["", _set_of(from + i)])
	var entry := func(i: int) -> Dictionary: return { value = i, text = names.get(i, "Removed"), image = _ground_picture(from + i) }
	var chosen_entry: Dictionary = entry.call(chosen) # It may be in another set. First, because its image is always visible.
	_choice(id, "", shown.map(entry), chosen, { chosen = chosen_entry }.merged(more))


## The custom texture or the color of the ground.
func _ground_picture(i: int) -> String:
	var t: Texture2D = _read_ground(i, &"texture_image")
	if t == null and i < TerrainAppearance.IS_FIXED:
		t = TerrainWorld.GROUND_TEXTURES[i]
	var out := _picture(t)
	return out if out else _picture(_read_ground(i, &"color"))


## Returns the chosen one, another if it no longer exists.
func _list_grounds(id: String, bundled: Dictionary, chosen: int) -> int:
	var names := _ground_names(bundled)
	if not names.has(chosen):
		chosen = 1 if names.has(1) else names.keys()[0]
	_choose_by_set(&"ground_set", id, names, chosen, PICK)
	var full := appearance() != null and appearance().free_slot() < 0
	_button("new_ground", "+ Custom type …", "All %d slots are taken." % TerrainAppearance.CUSTOM_MAX if full else "Create your own path or ground from a texture, e.g. boardwalk or crushed stone. It joins the set shown here.\n%d of them are possible, each map can mix up to %d." % [TerrainAppearance.CUSTOM_MAX, TerrainData.CUSTOM_SLOTS], { off = full, files = "texture", title = "Texture for the new type (seamlessly tileable)" }.merged(PICK))
	return chosen


## Name, texture, tile and relief of a ground or a custom slope texture.
func _list_ground(i: int, name_ := "") -> void:
	var at_curb := i >= TerrainAppearance.CURB
	var is_custom := at_curb or i >= TerrainAppearance.IS_FIXED and i < TerrainAppearance.SLOPE_REPLACEMENT # Included ones stay, only their look changes.
	var at_slope := i >= TerrainAppearance.SLOPE and not at_curb
	var id := "texture/%d/" % i
	_heading(name_ if name_ else ("Curb: " if at_curb else "Slope: " if at_slope else "Ground: ") + String(_read_ground(i, &"name")))
	if is_custom:
		_add({ t = "name", id = id + "name", text = "Name", value = _read_ground(i, &"name"), tip = "ground_at() also returns this name in the game." })
	if is_custom and not at_slope:
		_add({ t = "name", id = id + "group", text = "Set", value = _read_ground(i, &"group"), tip = "Types with the same set are together in the selection, for example “City”. Leave it empty for none." })
	var t: Texture2D = _read_ground(i, &"texture_image")
	_button(id + "texture_image", _texture_name(t, "Replace …"), "Choose another texture. It also applies to everything already painted with it.", { label = "Texture", files = "texture", title = "Choose texture (seamlessly tileable)" }.merged({ remove = "texture_remove/%d/texture_set" % i } if t and not is_custom else {}))
	if t and not at_curb:
		_slider(id + "size", "Tile", 0.5, 16.0, 0.1, _read_ground(i, &"size"), "m", { curve = true, tip = "How many meters one repeat of the texture covers." })
		for kind: Array in [["Normal", "normal_image", "Normal map in OpenGL format, for light and shadow on the surface."], ["Height", "height_image", "Height map for the parallax effect, bright is up."]]:
			var there: Texture2D = _read_ground(i, StringName(kind[1]))
			_button(id + kind[1], _texture_name(there, "automatic"), kind[2] + "\nAutomatic: calculated from the texture.", { label = kind[0], files = "texture", title = "Choose " + kind[0] }.merged({ remove = "texture_remove/%d/%s" % [i, kind[1]] } if there else {}))
	if t or not is_custom:
		_slider(id + "relief", "Relief", 0.0, 3.0, 0.05, _read_ground(i, &"relief"), "×", { tip = "How strongly the edges of the curb are rounded off. 0 is flat, for example for a painted line." if at_curb else "Strength of normal map and parallax. 0 leaves the ground smooth." })
	if is_custom and not at_slope and not at_curb:
		_check(id + "loose", "Frayed edge", _read_ground(i, &"loose"), "On for dirt, gravel or leaves. Off for slabs, wood or asphalt.")
	if is_custom:
		var mark: Dictionary = appearance().custom_entry(i).get_meta(&"asset", {})
		if mark:
			_hint("From %s: %s. The file determines these values, changes here will not last." % [Import.FILE, ", ".join(mark.key)])
		_button("ground_remove/%d" % i, "Remove type", "Roads with it lose their curb. Undo brings everything back." if at_curb else "Already painted spots turn back into %s. Undo brings everything back." % ("the default rock" if at_slope else "Meadow"))


static func _texture_name(t: Texture2D, without: String) -> String:
	return (name_of(t) if name_of(t) else "Custom image") if t else without


## First choose the slope, then its texture.
func _list_slope_textures() -> void:
	var a := appearance() if appearance() else TerrainAppearance.new()
	var kinds := a.slopes()
	var default_kind := a.default_slope if a.default_slope in kinds else 0
	var there := slopes.list if slopes else ([] as Array[Dictionary])
	if slope_index >= there.size():
		slope_index = -1
	if slope_index >= 0:
		slope_texture_index = there[slope_index].kind if there[slope_index].kind in kinds else default_kind
	elif slope_texture_index not in kinds:
		slope_texture_index = default_kind
	var entries := [{ value = -1, text = "Please choose …" if there else "No slope on this map" }]
	for i in there.size():
		entries.append({ value = i, text = "%d · %s · %d m high%s" % [i + 1, slopes.vicinity(i), maxi(roundi(there[i].high - there[i].deep), 1), " · mixed" if there[i].mixed else ""] })
	_select("slope_index", "Slope", entries, slope_index, "The slopes on this map, largest first. The selected one is outlined in the terrain.\nYou can also press on it in the terrain. Whatever shows as rock counts as a slope.", { place = "strip", off = there.is_empty() })
	_heading("Texture for slope %d" % (slope_index + 1) if slope_index >= 0 else "Textures", PICK)
	_choice("slope_texture_index", "", Import.selectable("slope", Array(kinds), [default_kind, slope_texture_index]).map(func(kind: int) -> Dictionary:
		return { value = kind, text = a.slope_name(kind), image = _slope_picture(a, kind), tip = "Default for all slopes" if kind == default_kind else "" }), slope_texture_index, PICK)
	if slope_index >= 0 and there[slope_index].kind >= 0:
		_button("slope_back", "Back to default", "This slope follows the texture for all slopes again.")
	_button("default_slope", "Is default for all slopes" if slope_texture_index == default_kind else "Use as default for all slopes", "Applies to every slope you have not given its own texture, on all maps with this look.", { off = slope_texture_index == default_kind })
	var full := a.free_slope() < 0
	_button("new_slope", "+ Custom texture …", "All %d slots are taken." % TerrainAppearance.SLOPE_MAX if full else "Your own rock face from a seamlessly tileable texture.", { off = full, files = "texture", title = "Texture for slopes (seamlessly tileable)" }.merged(PICK))


func _slope_picture(a: TerrainAppearance, kind: int) -> String:
	if kind == 0:
		return _ground_picture(TerrainData.Ground.ROCK)
	if kind >= TerrainAppearance.SLOPE_FIXED:
		return _ground_picture(TerrainAppearance.SLOPE + kind - TerrainAppearance.SLOPE_FIXED)
	if a.read(TerrainAppearance.SLOPE_REPLACEMENT + kind, &"texture_image"):
		return _ground_picture(TerrainAppearance.SLOPE_REPLACEMENT + kind)
	return _picture(load("res://addons/terrain_editor/grounds/slope_%s.res" % TerrainAppearance.SLOPE_KINDS[kind].file))

#endregion

#region Lines, maps and objects

func _list_line() -> void:
	if line == null:
		_hint("Pick one of the colored lines." if line_count else "There are none on this map yet. Rivers and roads from maps made before version 1.3 cannot be changed afterwards.")
		return
	var e := line.settings
	if line.kind == TerrainLine.Kind.ROW:
		_heading(line.type.name)
		_choice("line/type", "", _object_entries(func(t: TerrainObjectType) -> bool: return t.kind == Kind.CHAIN and t.group() == line.type.group()), types.find(line.type))
		var inner := line_point >= 0 and (line.is_closed() or (line_point > 0 and line_point < line.points.size() - 1))
		_check("line/corner", "Point is a corner", inner and line_point < line.corners.size() and line.corners[line_point] == 1, "The row bends sharply here instead of curving on." if inner else "First select a point." if line.is_closed() else "First select a point in the middle of the line.", { off = not inner })
		_list_line_ends(ANOTHER.get(line.type.group(), "another row"))
		return
	_heading("River" if line.kind == TerrainLine.Kind.RIVER else "Road")
	var limits := Tools.size_range(W.RIVER if line.kind == TerrainLine.Kind.RIVER else W.ROAD)
	_slider("line/width", "Width", limits[0], limits[1], 0.5 if limits[0] >= 0.5 else 0.1, line.radius() * 2.0, "m", { curve = true })
	if line.kind == TerrainLine.Kind.RIVER:
		_list_depth("line/depth_", TerrainData.WaterKind.RIVER, { mode = e[&"depth_mode"], from = e[&"depth_from"], to = e[&"depth_to"], depth = e[&"depth"], variation_amount = e[&"variation_amount"] }, 100.0)
		_slider("line/current", "Current", 0.0, 4.0, 0.1, e[&"current"], "m/s")
		_check("line/shore_walkable", "Shore stays walkable", e[&"shore_walkable"], TIP_WALKABLE)
		_check("line/sandy_shore", "Sandy shore", e[&"sandy_shore"], "A strip of sand around the water. On steep slopes it becomes rock.")
	else:
		var on_it := terrain.data.surface_of(e[&"ground"])
		_choose_by_set(&"ground_set", "line/ground", _ground_names(Tools.SURFACES, on_it), on_it)
		var curb := terrain.data.curb_type_of(e.get(&"curb", 0)) # Older roads do not know these yet.
		_list_curb("line/", curb, e.get(&"curb_width", curb_width), e.get(&"curb_height", 0.0))
		_check("line/hard_edge", "Hard edge", e.get(&"hard_edge", false) or curb > 0, TIP_HARD, { off = curb > 0 })
		_slider("line/irregular", "Irregular", 0.0, 100.0, 5.0, e.get(&"irregular", 0.0) * 100.0, "%", { tip = TIP_IRREGULAR })
		_button("line/irregular_shape", "Different edge", "Rolls a new irregular edge.")
		_check("line/road_flatten", "Flatten ground below", e[&"road_flatten"], "Smooths the ground under the road.")
	_button("line_new", "Fit to terrain", "Draws the line along the same path again, for example after you stamped a mountain there.")
	_list_line_ends("another river" if line.kind == TerrainLine.Kind.RIVER else "another road")


## Switch, choice and size of the curb of a road. 0: it has none.
func _list_curb(id: String, kind: int, width: float, high: float) -> void:
	_check(id + "with_curb", "Curb", kind > 0, "A border of stones along the road. With one, the road always has a hard edge.")
	if kind == 0:
		return
	_slider(id + "curb_width", "Curb width", TerrainData.CURB_STEP, TerrainData.CURB_WIDEST, TerrainData.CURB_STEP, width, "m", { curve = true, tip = "The stones grow along with it. For a sidewalk, take 1 m or more.\nBoth sides together cover at most 60 % of the road." })
	_slider(id + "curb_height", "Curb height", 0.0, TerrainData.CURB_HIGHEST, TerrainData.CURB_RISE, high, "m", { tip = "The road lies this much lower. In the game a ramp leads up to the curb, so nobody gets stuck at it.\n0 is level, for example for a painted line." })
	var a := appearance() if appearance() else TerrainAppearance.new()
	var names := {}
	for i in a.curbs():
		names[i] = a.read(TerrainAppearance.CURB + i, &"name")
	_choose_by_set(&"curb_set", id + "curb_kind", names, kind, {}, TerrainAppearance.CURB)
	_button("new_curb", "+ Custom curb …", "All %d slots are taken." % TerrainAppearance.CURB_MAX if a.free_curb() < 0 else "Create your own curb from a texture. It runs along the road, its upper edge lies on the outside.\nIt keeps its proportions: 1024 × 256 pixels are four times as long as the curb is wide.\nIt joins the set shown here.", { off = a.free_curb() < 0, files = "texture", title = "Texture for the curb (tileable from left to right)" })
	var slot := TerrainAppearance.CURB + kind
	if a.custom_entry(slot):
		_list_ground(slot)


## Included curbs come in their own width, custom ones keep the current one.
static func _usual_width(kind: int, now: float) -> float:
	return TerrainAppearance.CURB_KINDS[kind - 1].width if kind <= TerrainAppearance.CURB_KINDS.size() else now


## Junctions, connectors and joining, for all kinds of lines.
func _list_line_ends(another: String) -> void:
	if lines_at_point > 1:
		_button("detach", "Detach from junction", "%d lines meet here and move together. After this, this one can be dragged away on its own." % lines_at_point)
	for end in 2:
		if line.has_connector(end):
			var path := line.connector[end]
			_hint("%s is attached to “%s” and follows it. Drag the point away to detach it." % [["The start", "The end"][end], path.get_slice("/", maxi(path.get_slice_count("/") - 2, 0))])
	if not line.is_closed(): # Otherwise it has no end that another one could be joined to.
		_button("connects", "Now pick the other line …" if connects else "Connect to %s …" % another, "Turns two lines into one. The two ends closest to each other are joined, and a gap between them is filled.\nThe selected line determines model, width and all other settings.", { on = connects })


func _map_count() -> int:
	if count_maps.is_valid():
		return count_maps.call()
	return terrain.coherence(2).size() if is_instance_valid(terrain) and terrain.is_inside_tree() else 1


func _is_taken(on_side: int) -> bool:
	if has_neighbor.is_valid():
		return has_neighbor.call(on_side)
	return is_instance_valid(terrain) and terrain.is_inside_tree() and not terrain.neighbor_on(on_side as TerrainData.MapSide).is_empty()


func _list_connection() -> void:
	if _map_count() > 1:
		_heading("Maps next to each other")
		_list_borders()
	_heading("Another map: " + SIDES[side])
	if _map_count() < 2:
		_slider("transition", "Transition", 2.0, 30.0, 1.0, transition, "m", { tip = "How far into the map the matching reaches." })
	if _is_taken(side):
		_hint("There already is a map on this side.")
		return
	_button("new_map", "+ New map here", "Creates a second map next to it, with a matching edge.")
	_button("match_file", "Match to a map file …", "For maps in separate scenes, e.g. a town and its surroundings. Choose the neighbor's map file (…_map.res).", { files = "map", title = "Choose the neighbor's map" })


func _list_borders() -> void:
	_button("match_borders", "Match all borders", "Matches all connected maps to each other, meeting in the middle. Only places where they differ are changed.")
	_check("holds_borders", "Match automatically", holds_borders, "When you paint at the edge of a map, the map next to it follows by itself.")
	_slider("transition", "Transition", 2.0, 30.0, 1.0, transition, "m", { tip = "How far into the map the matching reaches." })


func _list_objects() -> void:
	if not objects:
		return
	if objects.names.is_empty():
		_hint("This scene contains nothing but the maps. Add something in Godot and get the map again.")
		return
	_check("show_objects", "Show objects", show_objects)
	_check("show_names", "Show names", show_names)
	if not objects.models:
		_button("object_models", "Real models instead of boxes …")
	_choice("object", "", range(objects.names.size()).map(func(i: int) -> Dictionary: return { value = i, text = objects.names[i] }), objects.index)
	if objects.index < 0:
		return
	_heading(objects.names[objects.index])
	_choice("object_rotates", "", [{ value = false, text = "Move" }, { value = true, text = "Rotate" }], object_rotates)
	_check("snaps", "Snap (50 cm, 15°)", snaps)
	_button("object_ground", "Place on the ground")
	_button("fit_ground", "Fit ground", "Flattens the terrain under it and removes grass, flowers, trees and bushes there. The building stays where it is. Hedges, fences and walls remain."
			+ ("" if objects.models else "\nWithout its real model, its whole box counts as footprint."))
	_button("object_undo", "Back to how it is in Godot", "", { off = not objects.moved })


## What does not belong to a tool but to the map and the view.
func map_list() -> Array[Dictionary]:
	_out = []
	if not is_instance_valid(terrain) or terrain.data == null:
		return _out
	_select("map_size", "Map", TerrainData.SIZES.map(func(g: int) -> Dictionary: return { value = g, text = "%d × %d m" % [g, g] }), terrain.data.size, "Shrinking the map cuts off its edge. Undo brings it back.", { off = on_touch and _map_count() > 1 })
	_select("grid", "Grid", TerrainWorld.GRID.map(func(g: int) -> Dictionary: return { value = g, text = "%d × %d m" % [g, g] }), terrain.grid_size, "The terrain is built from pieces of this size. Smaller ones can be left out more precisely in the game but need more draw calls.\nThe map itself does not change.")
	_select("shader", "Shader", ["Automatic", "Full", "Fast (mobile)"].map(func(n: String) -> Dictionary: return { value = ["Automatic", "Full", "Fast (mobile)"].find(n), text = n }), shader, "How the ground is drawn in Godot and in the game, for all maps in the scene.\nAutomatic: fast on Android and iOS, otherwise full.\nFull: every detail, far too slow on phones.\nFast: a bit simpler, this is how it looks on a phone.")
	_select("contour_lines", "Contour lines", CONTOUR_LINES.map(func(a: float) -> Dictionary: return { value = a, text = "every %s m" % number(a) if a > 0.0 else "off" }), contour_lines, "Draws lines of equal height on the ground, every fifth one stronger. Only visible in the editor, not in the game.")
	if on_touch:
		_check("finger", "Finger paints", finger)
		_check("pressure", "Pen pressure controls strength", pressure)
	_button("appearance", "Colors and steepness …", "The colors of ground, grass and water, and from which steepness the ground turns into rock.", { on = inspected is TerrainAppearance } if on_touch else {})
	if inspected is TerrainAppearance:
		_list_properties(inspected)
	return _out

#endregion

#endregion

#region What someone does

## "value" is what the control returns: a number, whether it is on, or the value of the chosen entry. "slides": a slider or a color
## that is still being dragged, so it must not disappear.
func act(id: String, value: Variant = null, slides := false) -> void:
	var part := id.split("/")
	match part[0]:
		"button":
			choose_button(int(value))
			return
		"group": # The rail: shows what is in the group, and chooses the tool used there last.
			var closes: bool = open == "tools" and Tools.button_of(active_tool)[0] == int(value)
			if Tools.button_of(active_tool)[0] != int(value):
				choose_button(int(value))
			open = "" if closes else "tools"
			changed.emit()
			return
		"open":
			open = "" if open == value else String(value)
			changed.emit()
			return
		"panel":
			panel = not panel or open not in ["", "tools"]
			_opened_by_tool = false
			open = ""
			changed.emit()
			return
		"tool":
			pond = int(value) == POND
			choose(W.LAKE if pond else int(value))
			return
		"draw":
			as_outline = value == "outline"
			if active_tool in Tools.PLACED:
				as_row = value == "row"
				as_brush = value == "brush"
				if as_brush and type and not scatter_types.has(type):
					scatter_types.assign([type])
		"type": _choose_any(types[int(value)])
		"scatter_types":
			var chosen := _toggled(scatter_types, types, value)
			if chosen: # Something always has to be spread.
				scatter_types.assign(chosen)
				if chosen.has(types[int(value)]):
					_choose_any(types[int(value)])
		"foliage":
			var before := foliage_chosen.duplicate()
			foliage_chosen.assign(_toggled(foliage_chosen, foliage_types, value))
			var added := foliage_chosen.filter(func(t: TerrainFoliageType) -> bool: return not before.has(t))
			if added:
				foliage_active = added[-1]
			elif not foliage_chosen.has(foliage_active):
				foliage_active = foliage_chosen[-1] if foliage_chosen else null
		"decal": _choose_decal(decal_types[int(value)])
		"grass": _choose_grass(grass_types[int(value)] if int(value) >= 0 else null)
		"grass_preset":
			var preset: Array = Tools.GRASS.values()[int(value)]
			grass_blades = preset[0]
			grass_height = preset[1]
			grass_width = preset[2]
			grass_tuft = preset[3]
		"pond_preset":
			var preset: Array = Brush.PONDS[int(value)]
			pond_clear = preset[2]
			pond_edge = preset[3]
			pond_bed = preset[4]
		"depth": depth_now()[StringName(part[1])] = type_convert(value, typeof(depth_now()[StringName(part[1])]))
		"picks_height": picks_height = not picks_height
		"line":
			_change_line(part[1], value)
			return # Shown again as soon as the line has changed.
		"line_new": _redraw_line({})
		"connects":
			connects = not connects
			requested.emit(&"connects", connects)
		"edit": _edit(StringName(part[1]), value, slides)
		"media_remove":
			var rest: Array = shown_type().get(StringName(part[1])).duplicate()
			rest.remove_at(part[2].to_int())
			_edit(StringName(part[1]), rest)
		"restore": _edit(&"scenes", _original(shown_type()).scenes)
		"property":
			_edit_resource(own_type() if not inspected is TerrainAppearance else get_appearance.call(), StringName(part[1]), value, slides)
			if inspected and not inspected is TerrainAppearance:
				inspected = shown_type()
		"inspect":
			if on_touch:
				inspected = null if inspected else shown_type()
			else:
				requested.emit(&"inspect", own_type())
		"appearance":
			if on_touch:
				inspected = null if inspected is TerrainAppearance else get_appearance.call()
			else:
				requested.emit(&"inspect", get_appearance.call())
		"discard_pending": pending = null
		"texture": _edit_ground(part[1].to_int(), StringName(part[2]), value, slides)
		"texture_remove": _edit_ground(part[1].to_int(), StringName(part[2]), { texture_image = null, normal_image = null, height_image = null } if part[2] == "texture_set" else null)
		"ground_remove": _set_custom_ground(null, part[1].to_int())
		"slope_texture_index":
			slope_texture_index = int(value)
			if slope_index >= 0:
				requested.emit(&"slope_texture", slope_texture_index)
		"slope_back": requested.emit(&"slope_texture", -1)
		"default_slope": _edit_ground(TerrainData.Ground.ROCK, &"default_slope", slope_texture_index)
		_ when id in self and typeof(get(id)) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_COLOR]:
			set(id, Color(value) if get(id) is Color else type_convert(value, typeof(get(id))))
			_after_setting(id)
		_: requested.emit(StringName(id), value)
	if active_tool == W.FOLIAGE and foliage_active:
		hint_set.emit("density_hint", _density_hint(), true)
	if depths.has(active_tool):
		var hint := _depth_hint()
		hint_set.emit("depth_hint", hint[0], hint[1])
	if id in CLOSES and not slides:
		open = ""
	adjusted.emit()
	if not slides:
		changed.emit()


## Settings that others depend on.
func _after_setting(id: String) -> void:
	match id:
		"steepness_from" when steepness_to < steepness_from: # They push each other along so that "From" never exceeds "To".
			steepness_to = steepness_from
			value_set.emit("steepness_to", steepness_to)
		"steepness_to" when steepness_from > steepness_to:
			steepness_from = steepness_to
			value_set.emit("steepness_from", steepness_from)
		"curb_kind": curb_width = _usual_width(curb_kind, curb_width)
		"reverse" when reverse: smoothing = false
		"smoothing" when smoothing: reverse = false
		"straight" when straight: angle = false
		"angle" when angle: straight = false
		"placed_randomize": randomize_placed()
		"holds_borders", "contour_lines", "shader", "snaps", "slope_index", "show_objects", "show_names", "object_rotates": requested.emit(StringName(id), get(id))


## A type may belong to another tool behind the same button.
func _choose_any(t: TerrainObjectType) -> void:
	var before := open
	if Tools.tool_of(t) != active_tool:
		choose(Tools.tool_of(t))
	choose_type(t)
	open = before


static func _toggled(chosen: Array, all: Array, i: Variant) -> Array:
	var t: Resource = all[int(i)]
	return chosen.filter(func(c: Resource) -> bool: return c != t) if chosen.has(t) else chosen + [t]


## Collects briefly so that not every intermediate value of a slider redraws the whole river.
func _change_line(what: String, value: Variant) -> void:
	match what:
		"width": _line_new[&"radius"] = float(value) * 0.5
		"type": _line_new[&"type"] = types[int(value)]
		"corner":
			var corners := line.corners.duplicate()
			corners.resize(line.points.size())
			corners[line_point] = int(value)
			_line_new[&"corners"] = corners
		"irregular": _line_new[&"irregular"] = float(value) / 100.0
		"ground":
			if not terrain.data.has_room_for(int(value)):
				reported.emit(Brush.FULL % "surfaces", true)
				return
			_line_new[&"surface"] = int(value)
		"with_curb", "curb_kind" when what == "curb_kind" or value:
			var kind := int(value) if what == "curb_kind" else curb_kind
			if not terrain.data.has_room_for_curb(kind):
				reported.emit(Brush.FULL % "curbs", true)
				return
			var width: float = line.settings.get(&"curb_width", curb_width)
			var high: float = line.settings.get(&"curb_height", 0.0) if line.settings.get(&"curb", 0) else curb_height
			_line_new.merge({ &"curb_kind": kind, &"curb_width": _usual_width(kind, width) if what == "curb_kind" else width, &"curb_height": high }, true)
		"with_curb": _line_new[&"curb_kind"] = 0
		"hard_edge": _line_new[&"hard_edge"] = bool(value)
		"curb_width", "curb_height": _line_new[StringName(what)] = float(value)
		"irregular_shape":
			if line.settings.get(&"irregular", 0.0) <= 0.0:
				reported.emit("First set “Irregular” above 0.", false)
				return
			_line_new[&"irregular_shape"] = randi() % 100000
		"depth_variation_amount": _line_new[&"variation_amount"] = float(value) / 100.0
		"depth_depth": _line_new[&"depth"] = float(value)
		_: _line_new[StringName(what)] = type_convert(value, typeof(line.settings[StringName(what)]))
	_line_turn += 1
	var turn := _line_turn
	(Engine.get_main_loop() as SceneTree).create_timer(0.35).timeout.connect(func() -> void:
		if turn != _line_turn:
			return
		var settings := _line_new
		_line_new = {}
		if line:
			_redraw_line(settings))


func _redraw_line(settings: Dictionary) -> void:
	if line.kind == TerrainLine.Kind.ROAD: # The texture may have changed in the meantime.
		settings[&"curb_ratio"] = _curb_ratio(settings.get(&"curb_kind", terrain.data.curb_type_of(line.settings.get(&"curb", 0))))
	requested.emit(&"line", settings)


func _curb_ratio(kind: int) -> float:
	return (appearance() if appearance() else TerrainAppearance.new()).curb_ratio(kind) if kind else 0.0

#endregion
