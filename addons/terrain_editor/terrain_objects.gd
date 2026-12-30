@tool
extends Node3D
## Draws the placed objects of a map: trees, walls, hedges, jetties and everything else from data.objects, one node per block.

const Template := preload("terrain_template.gd")
const Chain := preload("terrain_chain.gd")
const Decals := preload("terrain_decals.gd")
const Fade := preload("terrain_fade.gd")
const CELL := TerrainData.CELL
const SLOPE_PAN := deg_to_rad(28.0) ## Slope plants turn sideways by at most this much.

var terrain: TerrainWorld
var data: TerrainData:
	get: return terrain.data
var nodes: Array[Node3D] = []
var _placed := {} ## Block -> what is in "nodes". If it stays the same, the node stays too.
var hittable := {} ## Block -> placed objects with their transforms, so that the decal brush can find them.
var templates := {}
var _bendable := {} ## Template and running direction -> Chain.Shape or null.
var _curved := {} ## Segments already bent, so that a new stroke only calculates the new ones.
var _boxes := {}


func clear() -> void:
	for child in get_children(true):
		remove_child(child)
		child.queue_free()
	nodes.clear()
	hittable.clear()
	_forget()


func _forget() -> void:
	templates.clear()
	_placed.clear()
	_bendable.clear()
	_curved.clear()
	_boxes.clear()


## Makes room for this many blocks.
func prepare(amount: int) -> void:
	nodes.resize(amount)


## Builds everything anew, also what looks the same in the map. For example after a type has changed.
func rebuild() -> void:
	_forget()
	build(range(nodes.size()))


func get_template(scene: PackedScene) -> Template:
	if not templates.has(scene) and terrain.supply.has(scene):
		templates[scene] = terrain.supply[scene]
	if not templates.has(scene):
		templates[scene] = Template.new(scene)
		templates[scene].supplement_lods()
		if terrain.soft_transition > 0.0:
			templates[scene].prepare_fades()
			templates[scene].apply_fades(terrain.model_details, terrain.soft_transition)
		if terrain.everything_ready:
			terrain.supply[scene] = templates[scene]
	return templates[scene]


## Length of a chain segment in meters.
## With several models, the first one counts.
func length_of(type: TerrainObjectType) -> float:
	if type.scenes.is_empty() or type.scenes[0] == null:
		return 1.0
	var bounds := get_template(type.scenes[0]).bounds.size
	return maxf(bounds.x if _follows_x(type, get_template(type.scenes[0])) else bounds.z, 0.1)


func _follows_x(type: TerrainObjectType, template: Template) -> bool:
	return template.along_x if type.long_axis == TerrainObjectType.Axis.AUTOMATIC else type.long_axis == TerrainObjectType.Axis.X


func build(blocks: Variant) -> void:
	if _curved.size() > 3000: # During long editing sessions, segments deleted long ago pile up.
		_curved.clear()
	var meant := {}
	var arcs := {}
	for i: int in blocks:
		meant[i] = {}
		arcs[i] = {}
	var half := data.size * 0.5
	var latest := terrain._blocks() - 1
	for index in data.types.size():
		var type := data.types[index]
		if type == null or type.scenes.is_empty():
			continue
		var list := data.objects[index]
		var resting_height := _span(type, list) if type.spans and type.kind == TerrainObjectType.Kind.CHAIN else _resting_height.bind(type.floats)
		var limbs := Chain.connect_to(list, type.vertical, resting_height, false, half - Chain.HIT if type.has_round_ends() else 0.0) if type.kind == TerrainObjectType.Kind.CHAIN else {}
		for i in range(0, list.size(), TerrainData.STEP_SIZE):
			var bx := clampi(int((list[i] + half) / terrain.grid_size), 0, latest)
			var bz := clampi(int((list[i + 1] + half) / terrain.grid_size), 0, latest)
			var block := bz * (latest + 1) + bx
			if not meant.has(block):
				continue
			var pos := Vector2(list[i], list[i + 1])
			if type.kind == TerrainObjectType.Kind.SINGLE:
				_remember_object(meant[block], type, int(list[i + 5]), func(_v: Template) -> Transform3D: return pose_at_slope(pos, list[i + 2], list[i + 3], type.location) if type.at_slope() else pose_single(pos, list[i + 2], list[i + 3]))
				continue
			# If the model is shorter than its space, several fill the length.
			var meter := list[i + 4]
			var parts := maxi(1, roundi(meter / length_of(type)))
			var way := Vector2.from_angle(list[i + 2]) * meter / parts
			# A round end takes its space from the segment; the row stays as long as it was drawn.
			var of := 0.0
			var until := 1.0
			var limb: Chain.Limb = limbs.get(i)
			if limb and limb.round_a:
				of = _remember_cap(arcs[block], type, int(list[i + 5]), limb, false, resting_height)
			if limb and limb.round_b:
				until = 1.0 - _remember_cap(arcs[block], type, int(list[i + 5]) + parts - 1, limb, true, resting_height)
			for k in parts:
				if limb and _remember_arc(arcs[block], type, int(list[i + 5]) + k, limb, lerpf(of, until, k / float(parts)), lerpf(of, until, (k + 1.0) / parts), resting_height):
					continue
				var center := pos + way * (k - (parts - 1) * 0.5)
				_remember_object(meant[block], type, int(list[i + 5]) + k, func(v: Template) -> Transform3D: return _pose_chain(v, type, center, list[i + 2], meter / parts, resting_height))
	for block: int in meant:
		var placed := [meant[block], {}]
		for template: Template in arcs[block]:
			placed[1][template] = arcs[block][template].map(func(b: Dictionary) -> Array: return [b.along_x, b.of, b.until, b.pose, b.cap, b.at_end] + (b.limb as Chain.Limb).values())
		if _placed.get(block) == placed:
			continue
		_placed[block] = placed
		if nodes[block]:
			remove_child(nodes[block])
			nodes[block].queue_free()
			nodes[block] = null
		hittable.erase(block)
		if meant[block] or arcs[block]:
			if terrain.remember_hittable:
				hittable[block] = meant[block].duplicate()
				for template: Template in arcs[block]:
					# For applying decals, the straight segment at the same spot is enough.
					hittable[block][template] = hittable[block].get(template, []) + arcs[block][template].map(func(b: Dictionary) -> Transform3D: return b.pose)
			nodes[block] = _build_object_block(meant[block], arcs[block])
			add_child(nodes[block], false, INTERNAL_MODE_BACK)


func choose_template(type: TerrainObjectType, randomness: int) -> Template:
	var scene := type.scenes[randomness % type.scenes.size()]
	if scene == null:
		return null
	var template := get_template(scene)
	if type.auto_collision and not type.floats and type.location != TerrainObjectType.Location.SLOPE_CLINGING:
		template.supplement_collision(type.kind == TerrainObjectType.Kind.CHAIN)
	if template.view_distance != type.view_distance:
		template.view_distance = type.view_distance
		template.apply_fades(terrain.model_details, terrain.soft_transition)
	return template


## Records a segment that bends between the fractions of and bis. false if the model has to stay straight.
func _remember_arc(groups: Dictionary, type: TerrainObjectType, randomness: int, limb: Chain.Limb, of: float, until: float, resting_height: Callable) -> bool:
	var template := choose_template(type, randomness)
	if template == null:
		return false
	return _append_arc(groups, type, template, limb, of, until, resting_height)


## Records a round end. Returns what fraction of the segment it takes up, 0 if the model cannot be bent.
func _remember_cap(groups: Dictionary, type: TerrainObjectType, randomness: int, limb: Chain.Limb, at_end: bool, resting_height: Callable) -> float:
	var template := choose_template(type, randomness)
	var shape := _bendable_shape(template, _follows_x(type, template)) if template else null
	if shape == null:
		return 0.0
	var meter := maxf(Vector2(limb.a.x, limb.a.z).distance_to(Vector2(limb.b.x, limb.b.z)), 0.01)
	var deep := minf(shape.radius, meter * (0.3 if limb.round_a and limb.round_b else 0.5))
	var share := deep / meter
	_append_arc(groups, type, template, limb, 1.0 - share if at_end else 0.0, 1.0 if at_end else share, resting_height, deep, at_end)
	return share


func _bendable_shape(template: Template, along_x: bool) -> Chain.Shape:
	var key := [template, along_x]
	if not _bendable.has(key):
		_bendable[key] = Chain.prepare_all(template, along_x)
	return _bendable[key]


## "cap" is the depth of a round end, 0 for an ordinary segment.
func _append_arc(groups: Dictionary, type: TerrainObjectType, template: Template, limb: Chain.Limb, of: float, until: float, resting_height: Callable, cap := 0.0, at_end := false) -> bool:
	var along_x := _follows_x(type, template)
	var shape := _bendable_shape(template, along_x)
	if shape == null:
		return false
	var ends := Chain.frame(limb, of, until, 1)
	var a := Vector2(ends[0].x, ends[0].z)
	var b := Vector2(ends[4].x, ends[4].z)
	if not groups.has(template):
		groups[template] = []
	groups[template].append({ shape = shape, limb = limb, of = of, until = until, along_x = along_x, cap = cap, at_end = at_end,
			pose = _pose_chain(template, type, (a + b) * 0.5, (b - a).angle(), a.distance_to(b), resting_height) })
	return true


func _remember_object(groups: Dictionary, type: TerrainObjectType, randomness: int, pose: Callable) -> void:
	var template := choose_template(type, randomness)
	if template == null:
		return
	if not groups.has(template):
		groups[template] = []
	groups[template].append(pose.call(template))


func pose_single(pos: Vector2, rotation: float, scaling: float) -> Transform3D:
	# Lowest point below the trunk, so that nothing floats on a slope.
	var h := data.standing_height(pos)
	for dist: Vector2 in [Vector2(0.25, 0), Vector2(-0.25, 0), Vector2(0, 0.25), Vector2(0, -0.25)]:
		h = minf(h, data.standing_height(pos + dist))
	return Transform3D(Basis(Vector3.UP, rotation).scaled(Vector3.ONE * scaling), Vector3(pos.x, h, pos.y))


## Rotates a model so that its back is stuck in the slope. On level ground it points anywhere.
func pose_at_slope(pos: Vector2, rotation: float, scaling: float, location: TerrainObjectType.Location) -> Transform3D:
	const LEVEL := 0.97
	var n := data.normal_around(pos, 0.3)
	var upright := location == TerrainObjectType.Location.SLOPE_UPRIGHT
	var front_side := Vector3(n.x, 0, n.z).normalized()
	var pan := wrapf(rotation, -PI, PI) / PI * SLOPE_PAN
	if n.y > LEVEL:
		front_side = Vector3(cos(rotation), 0, sin(rotation))
		pan = 0.0
	if not upright:
		# Up along the surface. On level ground there is no up, then the random direction counts.
		var up := (-front_side - n * n.dot(-front_side)).normalized()
		front_side = n
		var flat_amount := Basis(up.cross(n), up, n)
		return Transform3D(Basis(n, pan * 0.6) * flat_amount.scaled(Vector3.ONE * scaling), Vector3(pos.x, terrain._water.drawn_height(pos), pos.y))
	var pose := Basis(Vector3.UP.cross(front_side), Vector3.UP, front_side)
	return Transform3D(Basis(Vector3.UP, pan) * pose.scaled(Vector3.ONE * scaling), Vector3(pos.x, terrain._water.drawn_height(pos), pos.y))


## What an object rests on: on the ground or just above the water.
func _resting_height(pos: Vector2, floats: bool) -> float:
	var h := data.standing_height(pos)
	return maxf(h, data.water_at(pos) + 0.2) if floats else h


## The support for bridges: each spans from one end to the other, higher in the middle by the arch. If the ground
## in between rises above it, the bridge rests on the ground.
func _span(type: TerrainObjectType, list: PackedFloat32Array) -> Callable:
	var bridges: Array[PackedVector2Array] = []
	for i in range(0, list.size(), TerrainData.STEP_SIZE):
		var pos := Vector2(list[i], list[i + 1])
		var half := Vector2.from_angle(list[i + 2]) * list[i + 4] * 0.5
		var here := PackedVector2Array([pos - half, pos + half])
		# If the segment is attached to existing bridges, they become one together. It can also connect two.
		for k in range(bridges.size() - 1, -1, -1):
			var linked := _append_to(bridges[k], here)
			if linked:
				here = linked
				bridges.remove_at(k)
		bridges.append(here)
	var heights: Array[PackedFloat32Array] = []
	for b in bridges:
		var way := PackedFloat32Array([0.0])
		for k in range(1, b.size()):
			way.append(way[-1] + b[k].distance_to(b[k - 1]))
		var of := _resting_height(b[0], type.floats)
		var until := _resting_height(b[-1], type.floats)
		var high := PackedFloat32Array()
		for k in b.size():
			var t := way[k] / maxf(way[-1], 0.01)
			high.append(maxf(lerpf(of, until, t) + 4.0 * t * (1.0 - t) * way[-1] * type.arch, _resting_height(b[k], type.floats)))
		heights.append(high)
	return func(pos: Vector2) -> float:
		var next := INF
		var out := 0.0
		for index in bridges.size():
			var b := bridges[index]
			for k in range(1, b.size()):
				var at := Geometry2D.get_closest_point_to_segment(pos, b[k - 1], b[k])
				var dist := at.distance_squared_to(pos)
				if dist < next:
					next = dist
					out = lerpf(heights[index][k - 1], heights[index][k], b[k - 1].distance_to(at) / maxf(b[k - 1].distance_to(b[k]), 0.001))
		return out


## Joins two paths if their ends meet. Empty if not.
static func _append_to(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	for apply_to_a: bool in [false, true]:
		for apply_to_b: bool in [false, true]:
			var front_side := a.duplicate()
			var rear := b.duplicate()
			if apply_to_a: front_side.reverse()
			if apply_to_b: rear.reverse()
			if front_side[-1].distance_to(rear[0]) <= Chain.HIT:
				return front_side + rear.slice(1)
	return PackedVector2Array()


func _pose_chain(template: Template, type: TerrainObjectType, pos: Vector2, rotation: float, meter: float, resting_height := Callable()) -> Transform3D:
	if resting_height.is_null():
		resting_height = _resting_height.bind(type.floats)
	var along_x := _follows_x(type, template)
	var length_m := maxf(template.bounds.size.x if along_x else template.bounds.size.z, 0.1)
	var half := Vector2.from_angle(rotation) * meter * 0.5
	var a := pos - half
	var b := pos + half
	var of := Vector3(a.x, resting_height.call(a), a.y)
	var until := Vector3(b.x, resting_height.call(b), b.y)
	var way := until - of
	var stretching := way.length() / length_m
	var d := way.normalized()
	var side := Vector3.UP.cross(d).normalized()
	# Vertical chains are sheared: the bottom edge follows the slope, the joints stay closed.
	var top := Vector3.UP if type.vertical else d.cross(side)
	var basis_ := Basis(d * stretching, top, -side) if along_x else Basis(side, top, d * stretching)
	var center := template.bounds.get_center()
	var compensation := Vector3(center.x, 0, 0) if along_x else Vector3(0, 0, center.z)
	return Transform3D(basis_, (of + until) * 0.5 - basis_ * compensation)


func _build_object_block(groups: Dictionary, arcs := {}) -> Node3D:
	var block := Node3D.new()
	var body: StaticBody3D
	for template: Template in arcs:
		# Round ends are bent much more strongly. Drawn separately, they do not hold up the LOD levels of the row.
		for round_shape: bool in [false, true]:
			var here: Array = arcs[template].filter(func(b: Dictionary) -> bool: return (b.cap > 0.0) == round_shape)
			if here:
				_bend_limbs(block, template, here)
		if not terrain._needs_collision():
			continue
		for f in template.shapes.size():
			if body == null:
				body = terrain._new_body()
				block.add_child(body)
			for arc: Dictionary in arcs[template]:
				_add_curved_shape(body, template, f, arc)
	for template: Template in groups:
		var layers_list: Array = groups[template]
		for m in template.meshes.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = template.meshes[m]
			mm.instance_count = layers_list.size()
			for i in layers_list.size():
				mm.set_instance_transform(i, layers_list[i] * template.mesh_layers[m])
			var display := MultiMeshInstance3D.new()
			display.multimesh = mm
			display.lod_bias = terrain.model_details
			display.layers |= Decals.PLANE
			if template.view_distance > 0.0:
				display.visibility_range_end = template.view_distance
				display.visibility_range_end_margin = 4.0
			block.add_child(display)
			if template.tiers:
				terrain._append_steps(display, template.tiers[m], template.view_distance, copy_multimesh.bind(mm))
		if not terrain._needs_collision():
			continue
		for f in template.shapes.size():
			if body == null:
				body = terrain._new_body()
				block.add_child(body)
			for pose: Transform3D in layers_list:
				_add_shape(body, template.shapes[f], pose * template.shape_layers[f])
	return block


## The same copies at the same spots, but with the mesh of this level.
func copy_multimesh(step_height: Dictionary, template_of: MultiMesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = template_of.use_custom_data
	mm.mesh = step_height.mesh
	mm.instance_count = template_of.instance_count
	var buffer := template_of.buffer
	if buffer:
		mm.buffer = buffer
	else: # Without video output, for instance on a server, there is no buffer.
		for i in template_of.instance_count:
			mm.set_instance_transform(i, template_of.get_instance_transform(i))
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	return m


## Draws all bent segments of a model in one go.
func _bend_limbs(block: Node3D, template: Template, arcs: Array) -> void:
	var shape: Chain.Shape = arcs[0].shape
	var is_missing := []
	for b: Dictionary in arcs:
		b.key = [template, b.along_x, b.of, b.until, b.cap, b.at_end] + (b.limb as Chain.Limb).values()
		if not _curved.has(b.key):
			_curved[b.key] = []
			is_missing.append(b)
	if is_missing:
		# Each segment calculates on its own, which spreads well across all processor cores.
		var finished := []
		finished.resize(is_missing.size())
		var compute := func(i: int) -> void:
			var b: Dictionary = is_missing[i]
			if b.cap > 0.0:
				var round_shape := Chain.cap(b.limb, b.of if b.at_end else b.until, b.at_end, b.cap, shape.radius, shape.pieces)
				finished[i] = [shape.patches.map(func(part: Dictionary) -> Array: return Chain.bend(part, round_shape, true)), b.cap]
				return
			var spots := Chain.frame(b.limb, b.of, b.until, shape.pieces)
			finished[i] = [shape.patches.map(func(part: Dictionary) -> Array: return Chain.bend(part, spots)), Chain.arch(spots)]
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(compute, is_missing.size(), -1, true))
		for i in is_missing.size():
			_curved[is_missing[i].key] = finished[i]
	# In the simple levels every segment is straight. They may only kick in once even that is no longer noticeable.
	var arch := 0.0
	for b: Dictionary in arcs:
		arch = maxf(arch, _curved[b.key][1])
	var mesh := ArrayMesh.new()
	var all_fields := []
	var all_lods := []
	for f in shape.patches.size():
		var part := shape.patches[f]
		var fields := []
		fields.resize(Mesh.ARRAY_MAX)
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var tangents := PackedFloat32Array()
		var corners := PackedInt32Array()
		var template_corners: PackedInt32Array = part.fields[Mesh.ARRAY_INDEX]
		var older_item: Variant = part.fields[Mesh.ARRAY_TANGENT]
		var template_points: int = part.fields[Mesh.ARRAY_VERTEX].size()
		for b: Dictionary in arcs:
			var dist := points.size()
			var curved: Array = _curved[b.key][0][f]
			points.append_array(curved[0])
			normals.append_array(curved[1])
			for i in (curved[2] as PackedVector3Array).size():
				var t: Vector3 = curved[2][i]
				tangents.append_array(PackedFloat32Array([t.x, t.y, t.z, older_item[i * 4 + 3]]))
			for e in template_corners:
				corners.append(dist + e)
			for what: int in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				if part.fields[what] != null:
					if fields[what] == null:
						fields[what] = part.fields[what].duplicate()
					else:
						fields[what].append_array(part.fields[what])
		fields[Mesh.ARRAY_VERTEX] = points
		fields[Mesh.ARRAY_INDEX] = corners
		if normals:
			fields[Mesh.ARRAY_NORMAL] = normals
		if tangents:
			fields[Mesh.ARRAY_TANGENT] = tangents
		var lods := {}
		for deviation: float in part.lods:
			var step_height: PackedInt32Array = part.lods[deviation]
			var all := PackedInt32Array()
			for k in arcs.size():
				var dist := k * template_points
				for e in step_height:
					all.append(dist + e)
			lods[deviation + arch] = all
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields, [], lods)
		all_fields.append(fields)
		all_lods.append(lods)
		mesh.surface_set_material(f, template.meshes[part.mesh].surface_get_material(part.patch_area))
	var display := MeshInstance3D.new()
	display.mesh = mesh
	display.lod_bias = terrain.model_details
	display.layers |= Decals.PLANE
	if template.view_distance > 0.0:
		display.visibility_range_end = template.view_distance
		display.visibility_range_end_margin = 4.0
	block.add_child(display)
	if template.tiers and template.tiers.all(func(l: Array) -> bool: return not l.is_empty()):
		terrain._append_steps(display, _steps_in_arc(template, mesh, all_fields, all_lods), template.view_distance, func(s: Dictionary) -> MeshInstance3D:
			var m := MeshInstance3D.new()
			m.mesh = s.mesh
			return m)


func _steps_in_arc(template: Template, mesh: ArrayMesh, fields: Array, lods: Array) -> Array:
	var full_items := fields.map(func(f: Array) -> PackedInt32Array: return f[Mesh.ARRAY_INDEX])
	var thresholds := Fade.choose(lods, full_items)
	var out := []
	# Rounded so that many bends share the same materials.
	var broad := func(k: int) -> float: return ceilf(thresholds[k] * Fade.PIXEL / 4.0) * 4.0 if k < thresholds.size() else 0.0
	for k in thresholds.size():
		var part := ArrayMesh.new()
		for i in fields.size():
			var f: Array = fields[i].duplicate()
			f[Mesh.ARRAY_INDEX] = Fade.corners_at(lods[i], full_items[i], thresholds[k])
			part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f)
			part.surface_set_material(i, template.blend_material(mesh.surface_get_material(i), broad.call(k), broad.call(k + 1)))
		out.append({ mesh = part, of = broad.call(k), until = broad.call(k + 1) })
	template.apply_fades(terrain.model_details, terrain.soft_transition)
	return out


## Boxes follow the curve in short pieces. Other shapes cannot be bent and stay straight.
func _add_curved_shape(body: StaticBody3D, template: Template, f: int, arc: Dictionary) -> void:
	var box := template.shapes[f] as BoxShape3D
	var pose := template.shape_layers[f]
	if arc.cap > 0.0:
		if f == 0: # A cylinder rounds off the end for the character too.
			var bounds := AABB(pose.origin - box.size * 0.5, box.size) if box and pose.basis.is_equal_approx(Basis.IDENTITY) else template.bounds
			var cylinder := CylinderShape3D.new()
			cylinder.radius = minf(arc.cap, (bounds.size.z if arc.along_x else bounds.size.x) * 0.5)
			cylinder.height = bounds.size.y
			var r := Chain.frame(arc.limb, arc.of if arc.at_end else arc.until, arc.of if arc.at_end else arc.until, 1)
			_add_shape(body, cylinder, Transform3D(Basis.IDENTITY, r[0] + Vector3.UP * bounds.get_center().y))
		return
	var curvature: float = (arc.limb as Chain.Limb).curvature() * (arc.until - arc.of)
	if box == null or curvature < 0.15 or not pose.basis.is_equal_approx(Basis.IDENTITY):
		_add_shape(body, template.shapes[f], arc.pose * pose)
		return
	var axis := 0 if arc.along_x else 2
	var beginning := template.bounds.position[axis]
	var long := maxf(template.bounds.size[axis], 0.1)
	var pieces := clampi(ceili(curvature / 0.2), 2, 5)
	for k in pieces:
		var of: float = (pose.origin[axis] + box.size[axis] * (k / float(pieces) - 0.5) - beginning) / long
		var until: float = of + box.size[axis] / pieces / long
		var r := Chain.frame(arc.limb, lerpf(arc.of, arc.until, of), lerpf(arc.of, arc.until, until), 2)
		var front_side := (r[8] - r[0]).normalized()
		var side := Vector3.UP.cross(front_side).normalized()
		var top: Vector3 = Vector3.UP if (arc.limb as Chain.Limb).vertical else front_side.cross(side)
		var big := box.size
		big[axis] = r[0].distance_to(r[8]) + 0.04
		var piece := BoxShape3D.new()
		piece.size = big
		var crosswise := -pose.origin.z if arc.along_x else pose.origin.x
		_add_shape(body, piece, Transform3D(Basis(front_side, top, -side) if arc.along_x else Basis(side, top, front_side), r[4] + side * crosswise + top * pose.origin.y))


func _add_shape(body: StaticBody3D, shape: Shape3D, pose: Transform3D) -> void:
	var scaling := pose.basis.get_scale()
	var box := shape as BoxShape3D
	if box:
		# Physics does not like non-uniformly scaled shapes, so adjust the box itself.
		var mass := (box.size * scaling).snappedf(0.01)
		if not _boxes.has(mass):
			var create_new := BoxShape3D.new()
			create_new.size = mass
			_boxes[mass] = create_new
		shape = _boxes[mass]
		pose.basis = pose.basis.orthonormalized()
	elif not is_equal_approx(scaling.x, scaling.y) or not is_equal_approx(scaling.y, scaling.z):
		pose.basis = pose.basis.orthonormalized()
	var owner_id := body.create_shape_owner(body)
	body.shape_owner_set_transform(owner_id, pose)
	body.shape_owner_add_shape(owner_id, shape)
