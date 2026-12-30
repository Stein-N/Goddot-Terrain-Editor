extends Node3D
## What is in the scene in Godot itself, such as characters and houses. If the app has loaded the models too, they are visible,
## otherwise there is a gray box. They can be moved with the pen: over the ground by the object itself, precisely by the
## axes, rotated by the rings. Axes and rings always follow the world, not the object.

const Axes := preload("res://addons/terrain_editor/terrain_axes.gd")
const Scene := preload("res://addons/terrain_editor/terrain_scene.gd")
const COLOR := Color(0.62, 0.64, 0.66)
const COLOR_ACTIVE := Color(1.0, 0.85, 0.35)
const EDGE := 20.0 ## How far beyond the maps it may be moved, as in terrain_scene.gd.
const HIGH := 500.0 ## How far up or down.
const GRABS := 0.35 ## This many meters off still counts as a hit, so that narrow things can be grabbed too.
const GRABS_REMOTE := 0.02 ## More from a distance, per meter of distance.
const SNAP := 0.5 ## Meters
const SNAP_ANGLE := deg_to_rad(15.0)

static var _gray: StandardMaterial3D

## Draws axes, rings and the frame over the picture.
class Grips:
	extends Control
	var objects: Node3D
	func _draw() -> void:
		objects.paint(self)

## Returns the ground height at a position in shared coordinates.
var height_at: Callable
var camera: Camera3D
var scaling := 1.0
var grips := Grips.new()

## Per object { id, name, pose, box, previous, node_ref, sign_label }. "previous" is the transform that Godot knows.
var list: Array[Dictionary] = []
var index := -1 ## The selected one.
var connectors := {} ## Path in the scene -> TerrainConnector.
var on := false: set = _toggle ## Is the tool for this selected?
var names := true: set = _set_names ## Should the names be shown above the objects?
var rotates := false: set = _set_rotates
var snaps := false

var _grip := {} ## { kind } and, depending on the kind, what applied when it was grabbed.
var _dist := Transform3D.IDENTITY


func _init() -> void:
	grips.objects = self
	grips.set_anchors_preset(Control.PRESET_FULL_RECT)
	grips.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func material() -> Material:
	if _gray == null:
		_gray = StandardMaterial3D.new()
		_gray.albedo_color = COLOR
		_gray.roughness = 0.9
	return _gray


## "connectors" as in terrain_scene.gd. Those of an object move along with it.
func assign(newly_found: Array, new_connectors := []) -> void:
	connectors.clear()
	for k in get_children():
		k.queue_free()
	list.clear()
	index = -1
	_grip = {}
	for o: Variant in newly_found:
		if not (o is Dictionary and o.get("id") is String and o.get("name") is String and o.get("pose") is Transform3D and o.get("box") is AABB):
			continue
		var node_ref := Node3D.new()
		node_ref.name = String(o.name).validate_node_name()
		add_child(node_ref)
		if o.get("scene") is PackedScene:
			node_ref.add_child(o.scene.instantiate())
		else:
			var m := MeshInstance3D.new()
			m.mesh = BoxMesh.new()
			(m.mesh as BoxMesh).size = o.box.size
			m.material_override = material()
			m.position = o.box.get_center()
			node_ref.add_child(m)
		var sign_label := Label3D.new() # On a large map a character is otherwise just a dot.
		sign_label.text = o.name
		sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign_label.fixed_size = true
		sign_label.no_depth_test = true
		sign_label.pixel_size = 0.0011
		sign_label.font_size = 34
		sign_label.outline_size = 12
		sign_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		add_child(sign_label)
		list.append({ id = o.id, name = o.name, pose = o.pose, box = o.box, previous = o.pose, node_ref = node_ref, sign_label = sign_label, model = o.get("scene") is PackedScene })
		spot(list.size() - 1, o.pose)
	for c: Variant in new_connectors:
		if not (c is Dictionary and c.get("path") is String and c.get("pose") is Transform3D and c.get("connects") is int and c.get("reach") is float):
			continue
		var v := TerrainConnector.new()
		v.connects = c.connects
		v.reach = c.reach
		var i := list.find_custom(func(o: Dictionary) -> bool: return c.path.begins_with(o.id + "/"))
		(list[i].node_ref if i >= 0 else self).add_child(v)
		v.transform = list[i].pose.affine_inverse() * c.pose if i >= 0 else c.pose
		connectors[c.path] = v
	_show_sign_labels()


## All meshes of real models, so that their shaders are already created while loading.
func meshes() -> Array[Mesh]:
	var out: Array[Mesh] = []
	for o in list:
		for m: MeshInstance3D in o.node_ref.find_children("*", "MeshInstance3D", true, false):
			if o.model and not out.has(m.mesh):
				out.append(m.mesh)
	return out


## Number of the frontmost object on this ray, -1 if none.
func at(start: Vector3, direction: Vector3) -> int:
	var out := -1
	var next := INF
	for i in list.size():
		var back: Transform3D = list[i].pose.affine_inverse()
		var more := maxf(GRABS, start.distance_to(list[i].pose.origin) * GRABS_REMOTE) / maxf(list[i].pose.basis.get_scale().abs()[Vector3.AXIS_X], 0.001)
		var hit: Variant = (list[i].box as AABB).grow(more).intersects_ray(back * start, back.basis * direction)
		if hit != null:
			var broad := start.distance_to(list[i].pose * (hit as Vector3))
			if broad < next:
				next = broad
				out = i
	return out


## The names are only shown with this tool, otherwise they get in the way of painting.
func _toggle(value: bool) -> void:
	on = value
	choose(-1)
	_show_sign_labels()


func _set_names(value: bool) -> void:
	names = value
	_show_sign_labels()


func _show_sign_labels() -> void:
	for o in list:
		o.sign_label.visible = on and names


func _set_rotates(value: bool) -> void:
	rotates = value
	grips.queue_redraw()


func choose(create_new: int) -> void:
	index = create_new
	_grip = {}
	grips.queue_redraw()


#region Grabbing and dragging

## Grabs a handle or an object. Returns false if there is nothing there. Then the pointer may move the camera.
func grab(mouse: Vector2) -> bool:
	_grip = {}
	var start := camera.project_ray_origin(mouse)
	var direction := camera.project_ray_normal(mouse)
	if index >= 0:
		_dist = list[index].pose
		if rotates:
			var ring := Axes.ring_hit(Axes.rings(camera, Transform3D.IDENTITY, _dist.origin, scaling), mouse, scaling * 1.5)
			var start_point := Axes.angle(camera, Transform3D.IDENTITY, _dist.origin, ring, mouse) if ring >= 0 else NAN
			if not is_nan(start_point):
				_grip = { kind = "ring", axis = ring, before = start_point, sum_total = 0.0, value = 0.0 }
		elif not camera.is_position_behind(_dist.origin):
			var axis := Axes.hit(camera.unproject_position(_dist.origin), Axes.tips(camera, Transform3D.IDENTITY, _dist.origin, true, scaling), mouse, scaling * 1.5)
			var start_point := Axes.way(camera, Transform3D.IDENTITY, _dist.origin, axis, mouse) if axis >= 0 else NAN
			if not is_nan(start_point):
				_grip = { kind = "axis", axis = axis, start_point = start_point, value = 0.0 }
		if _grip:
			grips.queue_redraw()
			return true
	choose(at(start, direction))
	if index < 0:
		return false
	_dist = list[index].pose
	if rotates: # The rings are for rotating, the object itself stays put.
		_grip = { kind = "nichts" }
		return true
	var pos := _at_height(start, direction)
	_grip = { kind = "ground", offset = Vector2(_dist.origin.x, _dist.origin.z) - pos if pos != Vector2.INF else Vector2.ZERO,
			above = _dist.origin.y - height_at.call(Vector2(_dist.origin.x, _dist.origin.z)) }
	return true


## Dragging over the ground happens at the height it had when grabbed. The ground under the pointer is often far behind it.
func _at_height(start: Vector3, direction: Vector3) -> Vector2:
	var p: Variant = Plane(Vector3.UP, _dist.origin.y).intersects_ray(start, direction)
	return Vector2(p.x, p.z) if p != null else Vector2.INF


func drag(mouse: Vector2, field: Rect2) -> void:
	var create_new := _dist
	match _grip.get("kind", ""):
		"ground":
			var pos := _at_height(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
			if pos == Vector2.INF: # Above the horizon.
				return
			pos += _grip.offset
			if snaps:
				pos = pos.snappedf(SNAP)
			pos = pos.clamp(field.position, field.end)
			create_new.origin = Vector3(pos.x, height_at.call(pos) + _grip.above, pos.y)
		"axis":
			var way := Axes.way(camera, Transform3D.IDENTITY, _dist.origin, _grip.axis, mouse)
			if is_nan(way):
				return
			_grip.value = snappedf(way - _grip.start_point, SNAP) if snaps else way - _grip.start_point
			create_new.origin += Axes.DIRECTIONS[_grip.axis] * _grip.value
			create_new.origin = create_new.origin.clamp(Vector3(field.position.x, -HIGH, field.position.y), Vector3(field.end.x, HIGH, field.end.y))
		"ring":
			var here := Axes.angle(camera, Transform3D.IDENTITY, _dist.origin, _grip.axis, mouse)
			if is_nan(here):
				return
			_grip.sum_total += wrapf(here - _grip.before, -PI, PI) # This way it can also go around several times.
			_grip.before = here
			_grip.value = snappedf(_grip.sum_total, SNAP_ANGLE) if snaps else _grip.sum_total
			create_new.basis = Basis(Axes.DIRECTIONS[_grip.axis], _grip.value) * _dist.basis
		_:
			return
	spot(index, create_new)


## Cancels dragging.
func let_drop() -> void:
	if _grip:
		spot(index, _dist)
	_grip = {}
	grips.queue_redraw()


## The step for undo, empty if nothing has moved.
func release() -> Dictionary:
	_grip = {}
	grips.queue_redraw()
	return step_after(list[index].pose, _dist)


func step_after(following: Transform3D, previous: Transform3D) -> Dictionary:
	return {} if Scene.equal(previous, following) else { id = list[index].id, previous = previous, following = following }


## The transform of the selected one when its lowest point is on the ground.
func on_ground() -> Transform3D:
	var create_new: Transform3D = list[index].pose
	create_new.origin.y += height_at.call(Vector2(create_new.origin.x, create_new.origin.z)) - (create_new * (list[index].box as AABB)).position.y
	return create_new

#endregion


func spot(i: int, pose: Transform3D) -> void:
	var o := list[i]
	o.pose = pose
	o.node_ref.transform = pose
	var outline := pose * (o.box as AABB)
	o.sign_label.position = Vector3(outline.get_center().x, outline.end.y + 0.2, outline.get_center().z)
	grips.queue_redraw()


func find(id: String) -> int:
	return list.find_custom(func(o: Dictionary) -> bool: return o.id == id)


## Everything Godot does not know yet, each { id, previous, pose }.
func moved_items() -> Array:
	return list.filter(func(o: Dictionary) -> bool: return not Scene.equal(o.previous, o.pose)) \
			.map(func(o: Dictionary) -> Dictionary: return { id = o.id, previous = o.previous, pose = o.pose })


## This is how it is in Godot now.
func confirm(sent_items: Array) -> void:
	for g: Dictionary in sent_items:
		var i := find(g.id)
		if i >= 0:
			list[i].previous = g.pose


## For the status line: where it is and how it is rotated, along or around X, Y and Z respectively.
func description() -> String:
	if index < 0:
		return ""
	var pos: Vector3 = list[index].pose.origin
	var degree_value: Vector3 = (list[index].pose.basis as Basis).orthonormalized().get_euler() * 180.0 / PI
	return ("%.2f / %.2f / %.2f m · %d° / %d° / %d°" % [pos.x, pos.y, pos.z, roundi(degree_value.x), roundi(degree_value.y), roundi(degree_value.z)]).replace(".", ",")


func paint(patch_area: Control) -> void:
	if not on or not visible or index < 0 or camera == null:
		return
	var o := list[index]
	_draw_frame(patch_area, o)
	var pos: Vector3 = o.pose.origin
	if camera.is_position_behind(pos):
		return
	var center := camera.unproject_position(pos)
	var active: int = _grip.get("axis", -1)
	if rotates:
		Axes.draw_rings(patch_area, Axes.rings(camera, Transform3D.IDENTITY, pos, scaling), active, scaling)
	else:
		Axes.render(patch_area, center, Axes.tips(camera, Transform3D.IDENTITY, pos, true, scaling), active, scaling)
	if active < 0:
		return
	var text: String = ("%s %+.2f m" % [Axes.NAMES[active], _grip.value] if _grip.kind == "axis" else "%s %+d°" % [Axes.NAMES[active], roundi(rad_to_deg(_grip.value))]).replace(".", ",")
	var font := patch_area.get_theme_default_font()
	var high := int(16 * scaling)
	var slot := center + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, high).x * 0.5, (Axes.LENGTH_M + 35.0) * scaling)
	patch_area.draw_string_outline(font, slot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, int(5 * scaling), Color(0, 0, 0, 0.75))
	patch_area.draw_string(font, slot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, Color.WHITE)


## The twelve edges of the box around the selected object.
func _draw_frame(patch_area: Control, o: Dictionary) -> void:
	for i in 8:
		for bit: int in [1, 2, 4]:
			if i & bit:
				continue
			var a: Vector3 = o.pose * _corner(o.box, i)
			var b: Vector3 = o.pose * _corner(o.box, i | bit)
			if not camera.is_position_behind(a) and not camera.is_position_behind(b):
				patch_area.draw_line(camera.unproject_position(a), camera.unproject_position(b), COLOR_ACTIVE, 2.0 * scaling, true)


static func _corner(box: AABB, i: int) -> Vector3:
	return box.position + box.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
