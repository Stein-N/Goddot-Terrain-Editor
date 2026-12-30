@tool
extends RefCounted
## What a map shows under the pointer, the same in Godot, in the browser and in the app: the brush circle, the shape of the brush,
## the object to be placed and the outline of the chosen slope. All positions are local to the map.

const Brush := preload("terrain_brush.gd")
const BrushShape := preload("terrain_brush_shape.gd")
const Options := preload("terrain_options.gd")
const Slopes := preload("terrain_slopes.gd")
const W := Brush.Tool
const WITHOUT_BRUSH := [W.SELECTION, W.CONNECT, W.LINE, W.DECAL] ## They show something else.
const COLOR := Color(1.0, 0.95, 0.4)
const COLOR_REMOVE := Color(1.0, 0.4, 0.35)
const COLOR_SMOOTH := Color(0.45, 0.8, 1.0)
const DOT := 0.25 ## Radius where only the spot counts.

var _options: Options
var _shape: ImageTexture ## The brush shape in the size of the brush.
var _shape_for := [] ## Image and radius it applies to.
var _slopes_for := [] ## Map and ground that the slopes in the options apply to.


func _init(options: Options) -> void:
	_options = options


static func hide(t: TerrainWorld) -> void:
	t.show_brush(Vector2.ZERO, 0.0, false, COLOR)


## The brush circle. "corner" is where an area that is being dragged out began, otherwise Vector2.INF.
func show_brush(t: TerrainWorld, pos: Vector2, removes: bool, smooths: bool, corner := Vector2.INF) -> void:
	var color := COLOR_SMOOTH if smooths else COLOR_REMOVE if removes or _options.active_tool == W.ERASER else COLOR
	if pos == Vector2.INF or _options.active_tool in WITHOUT_BRUSH:
		hide(t)
	elif _options.picks_height or _options.active_tool == W.SLOPE_TEXTURE:
		t.show_brush(pos, DOT, false, COLOR)
	elif not _options.drags_patch():
		t.show_brush(pos, _options.radius(), _options.is_angular(), color, _options.steepness_range() if not smooths else Vector2(0.0, 90.0))
	elif corner == Vector2.INF: # Only the spot where the first corner would go.
		t.show_brush(pos, DOT, _options.is_angular(), color)
	else:
		var half := ((pos - corner) * 0.5).abs().max(Vector2.ONE * 0.1)
		t.show_brush((pos + corner) * 0.5, minf(half.x, half.y), _options.is_angular(), color, _options.steepness_range(), half)


## The next tree or bush or, for removing, a red circle around the one that will disappear.
func show_placed(t: TerrainWorld, pos: Vector2, removes: bool) -> void:
	if not removes:
		t.show_object(_options.type, pos, deg_to_rad(_options.placed_rotation), _options.placed_scale(), _options.placed_model)
		t.show_brush(pos, DOT, false, COLOR)
		return
	t.show_object(null)
	var spot := Brush.nearest_object(t.data, pos, _options.type)
	if spot.x >= 0:
		pos = Vector2(t.data.objects[spot.x][spot.y], t.data.objects[spot.x][spot.y + 1])
	t.show_brush(pos, 1.0 if spot.x >= 0 else DOT, false, COLOR_REMOVE)


## Preview of the brush shape: when raising with the stamp as a finished mountain, otherwise as a pattern on the ground. "height" is
## that of the ground under the pointer.
func show_shape(t: TerrainWorld, pos: Vector2, removes: bool, height: float) -> void:
	var for_whom := [_options.height_shape_image, _options.radius()]
	if _shape_for != for_whom:
		_shape_for = for_whom
		_shape = ImageTexture.create_from_image(BrushShape.for_radius(for_whom[0], for_whom[1]))
	var high := (_options.active_tool == W.RAISE) != removes
	t.show_shape(pos, _options.radius(), _shape, deg_to_rad(_options.shape_rotation), _options.stamp_height if high and _options.stamps else 0.0,
			height if _options.limited else INF, COLOR if high else COLOR_REMOVE)


static func hide_shape(t: TerrainWorld) -> void:
	t.show_shape(Vector2.ZERO, 0.0, null)


## Finds the slopes again as soon as the ground has changed. The chosen one stays chosen as long as it exists.
func read_slopes(t: TerrainWorld) -> void:
	var d := t.data
	var angle := t.appearance.rock_from_angle if t.appearance else 45.0
	var state := [d.get_instance_id(), angle, hash(d.heights), hash(d.ground_a), hash(d.slope_kind)]
	if _options.slopes and state == _slopes_for:
		return
	var same: bool = _options.slopes != null and _slopes_for[0] == state[0]
	var was_before: Vector2 = _options.slopes.list[_options.slope_index].spot if same and _options.slope_index >= 0 else Vector2.INF
	_options.slopes = Slopes.new(d, angle)
	_options.slope_index = _options.slopes.at(was_before) if was_before != Vector2.INF else -1
	_slopes_for = state


func show_slope(t: TerrainWorld, on: bool) -> void:
	on = on and _options.active_tool == W.SLOPE_TEXTURE and _options.slopes != null and _options.slope_index >= 0
	t.show_outline(_options.slopes.outline(_options.slope_index) if on else PackedByteArray(), COLOR)


## Gives the chosen slope a texture and shows it. Returns the step for undo, empty if nothing changed.
func set_slope_texture(t: TerrainWorld, kind: int) -> Dictionary:
	if _options.slopes == null or _options.active_tool != W.SLOPE_TEXTURE:
		return {}
	var step := _options.slopes.assign(t.data, _options.slope_index, kind)
	if step:
		_slopes_for[-1] = hash(t.data.slope_kind) # The slopes themselves are still the same.
		t.refresh(step.region, step.layers_mask)
	return step
