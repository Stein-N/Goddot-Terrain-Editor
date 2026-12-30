@tool
extends RefCounted
## Splits a scene into meshes and collision shapes so that many copies can be drawn in batches.

const Fade := preload("terrain_fade.gd")

static var _with_lods := {} ## Number of a mesh -> weak reference to its copy with levels. Several maps share it.

var meshes: Array[Mesh] = []
var mesh_layers: Array[Transform3D] = []
var shapes: Array[Shape3D] = []
var shape_layers: Array[Transform3D] = []
var bounds := AABB()
var length_m := 1.0 ## Extent along the longer side.
var view_distance := 0.0
var tiers: Array[Array] = [] ## For each mesh the levels for cross-fading: { threshold, mesh, of, until }. Empty if it is not possible.
var fades := {} ## All materials for it: [original, of, bis] -> ShaderMaterial
var along_x := false ## Is the longer side on X (fence) or Z (hedge)?


func _init(scene: PackedScene) -> void:
	if scene == null or not scene.can_instantiate():
		return
	var root_node := scene.instantiate()
	_collect(root_node, Transform3D.IDENTITY)
	root_node.free()
	along_x = bounds.size.x >= bounds.size.z
	length_m = maxf(maxf(bounds.size.x, bounds.size.z), 0.1)


## Gives LOD levels to all meshes that have none. Only call it where things are drawn, it takes a few ms per model.
func supplement_lods() -> void:
	for i in meshes.size():
		meshes[i] = with_lods(meshes[i])


## Splits all meshes into levels that blend smoothly into each other.
func prepare_fades() -> void:
	for mesh in meshes:
		var out := []
		for level: Dictionary in _levels_of(mesh):
			var part := ArrayMesh.new()
			for i in level.surfaces.size():
				part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, level.surfaces[i])
				part.surface_set_material(i, blend_material(mesh.surface_get_material(i), level.of, level.until))
			out.append({ threshold = level.threshold, mesh = part, of = level.of, until = level.until })
		tiers.append(out)


## The levels of a mesh for cross-fading: { threshold, of, until, surfaces }. Empty if it is not possible. The mesh remembers
## them, the materials differ from map to map.
static func _levels_of(mesh: Mesh) -> Array:
	if mesh.has_meta(&"levels"):
		return mesh.get_meta(&"levels")
	var out := []
	var works: bool = mesh is ArrayMesh and mesh.get_blend_shape_count() == 0
	var fields := []
	var lods := []
	var full_items := []
	for i in mesh.get_surface_count() if works else 0:
		works = works and mesh.surface_get_primitive_type(i) == Mesh.PRIMITIVE_TRIANGLES and Fade.works(mesh.surface_get_material(i))
		fields.append(mesh.surface_get_arrays(i))
		if fields[i][Mesh.ARRAY_INDEX] == null:
			fields[i][Mesh.ARRAY_INDEX] = PackedInt32Array(range(fields[i][Mesh.ARRAY_VERTEX].size()))
		lods.append(lod_tiers(mesh, i))
		full_items.append(fields[i][Mesh.ARRAY_INDEX])
	var thresholds := Fade.choose(lods, full_items) if works else []
	for k in thresholds.size():
		out.append({
			threshold = thresholds[k], of = thresholds[k] * Fade.PIXEL, until = thresholds[k + 1] * Fade.PIXEL if k + 1 < thresholds.size() else 0.0,
			surfaces = range(fields.size()).map(func(i: int) -> Array: return Fade.only_used(fields[i], Fade.corners_at(lods[i], full_items[i], thresholds[k]))),
		})
	if not Engine.is_editor_hint(): # There a model can change at any time.
		mesh.set_meta(&"levels", out)
	return out


func blend_material(template_of: Material, of: float, until: float) -> ShaderMaterial:
	var key := [template_of, of, until]
	if not fades.has(key):
		fades[key] = Fade.build_material(template_of, of, until)
	return fades[key]


func apply_fades(details: float, width: float) -> void:
	for m: ShaderMaterial in fades.values():
		m.set_shader_parameter(&"fade_details", details)
		m.set_shader_parameter(&"fade_width", width)
		m.set_shader_parameter(&"fade_end", view_distance)


## Copy of the mesh with simplified levels for the distance. If it already has some, for example from a .glb, it stays as it is.
static func with_lods(mesh: Mesh) -> Mesh:
	var known: WeakRef = _with_lods.get(mesh.get_instance_id())
	if known and known.get_ref():
		return known.get_ref()
	var out := _build_lods(mesh)
	if out != mesh and not Engine.is_editor_hint(): # There a model can change at any time.
		out.set_meta(&"original", mesh) # As long as the copy exists, the number belongs to this mesh.
		_with_lods[mesh.get_instance_id()] = weakref(out)
	return out


static func _build_lods(mesh: Mesh) -> Mesh:
	if not mesh is ArrayMesh or mesh.get_blend_shape_count() > 0:
		return mesh
	for i in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES or mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_BONES:
			return mesh
	var old := ImporterMesh.from_mesh(mesh)
	var create_new := ImporterMesh.new()
	var has_entry := false
	for i in old.get_surface_count():
		if old.get_surface_lod_count(i) > 0:
			return mesh
		var fields := old.get_surface_arrays(i)
		var tiers := _good_tiers(fields)
		has_entry = has_entry or not tiers.is_empty()
		create_new.add_surface(Mesh.PRIMITIVE_TRIANGLES, fields, [], tiers, old.get_surface_material(i), old.get_surface_name(i), old.get_surface_format(i))
	return create_new.get_mesh() if has_entry else mesh


## The LOD levels of a surface: { allowed deviation in meters: corner indices }.
static func lod_tiers(mesh: Mesh, patch_area: int) -> Dictionary:
	var out := {}
	if mesh is ArrayMesh:
		var tiers := ImporterMesh.from_mesh(mesh)
		for i in tiers.get_surface_lod_count(patch_area):
			out[tiers.get_surface_lod_size(patch_area, i)] = tiers.get_surface_lod_indices(patch_area, i)
	return out


## Lets Godot simplify and keeps only what still resembles the model. Otherwise trees lose their trunk,
## fences their posts and walls their stones.
static func _good_tiers(fields: Array) -> Dictionary:
	if fields[Mesh.ARRAY_INDEX] == null:
		fields[Mesh.ARRAY_INDEX] = PackedInt32Array(range(fields[Mesh.ARRAY_VERTEX].size()))
	var tiers := ImporterMesh.new()
	tiers.add_surface(Mesh.PRIMITIVE_TRIANGLES, fields)
	tiers.generate_lods(60.0, 25.0, [])
	var out := {}
	if tiers.get_surface_lod_count(0) == 0 or tiers.get_surface_arrays(0)[Mesh.ARRAY_VERTEX].size() != fields[Mesh.ARRAY_VERTEX].size():
		return out
	var full := _dent(fields, fields[Mesh.ARRAY_INDEX])
	for i in tiers.get_surface_lod_count(0):
		var corners := tiers.get_surface_lod_indices(0, i)
		var here := _dent(fields, corners)
		var outline := true
		for axis in 3:
			outline = outline and here.box.size[axis] >= full.box.size[axis] * 0.92 - 0.001
		if not outline or here.patch_area < full.patch_area * 0.8 or (here.color as Vector3).distance_to(full.color) > 0.05:
			break # Further levels are even coarser.
		# Godot also counts twisted normals as deviation and therefore switches much later than necessary.
		out[maxf(tiers.get_surface_lod_size(0, i) * 0.35, 0.01)] = corners
	return out


## Outline, surface area and average color of the triangles.
static func _dent(fields: Array, corners: PackedInt32Array) -> Dictionary:
	var positions: PackedVector3Array = fields[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = fields[Mesh.ARRAY_COLOR] if fields[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var box := AABB(positions[corners[0]], Vector3.ZERO)
	var sum_total := 0.0
	var color := Vector3.ZERO
	for i in range(0, corners.size(), 3):
		var a := corners[i]
		var b := corners[i + 1]
		var c := corners[i + 2]
		var big := (positions[b] - positions[a]).cross(positions[c] - positions[a]).length() * 0.5
		sum_total += big
		box = box.expand(positions[a]).expand(positions[b]).expand(positions[c])
		if colors:
			var f := colors[a] + colors[b] + colors[c]
			color += Vector3(f.r, f.g, f.b) * big / 3.0
	return { box = box, patch_area = sum_total, color = color / maxf(sum_total, 0.000001) }


## Gives models without collision a simple shape.
func supplement_collision(chain: bool) -> void:
	if shapes or meshes.is_empty():
		return
	if chain:
		var box := BoxShape3D.new()
		box.size = bounds.size.maxf(0.05)
		shapes.append(box)
		shape_layers.append(Transform3D(Basis.IDENTITY, bounds.get_center()))
	else:
		var stem := CylinderShape3D.new()
		stem.radius = clampf(minf(bounds.size.x, bounds.size.z) * 0.2, 0.1, 0.5)
		stem.height = clampf(bounds.end.y, 0.3, 3.0)
		shapes.append(stem)
		shape_layers.append(Transform3D(Basis.IDENTITY, Vector3.UP * stem.height * 0.5))


func triangles() -> int:
	var sum_total := 0
	for mesh in meshes:
		for i in mesh.get_surface_count():
			var fields := mesh.surface_get_arrays(i)
			var indices: Variant = fields[Mesh.ARRAY_INDEX]
			sum_total += (indices.size() if indices else fields[Mesh.ARRAY_VERTEX].size()) / 3
	return sum_total


## Checks a model against the spec sheet (MODELS.md) and lists anything unusual.
func check(chain: bool, floats: bool, at_slope := false) -> PackedStringArray:
	if meshes.is_empty():
		return ["contains no visible 3D model"]
	var out := PackedStringArray()
	var g := bounds.size
	var largest := maxf(g.x, maxf(g.y, g.z))
	if largest > 30.0 or largest < 0.1:
		out.append("is %s m in size, the scale is probably wrong" % String.num(largest, 2))
	if at_slope:
		if bounds.get_center().z < -0.05:
			out.append("points backwards into the slope, +Z must point away from the slope")
	elif absf(bounds.position.y) > maxf(0.15, g.y * 0.15) and not floats:
		out.append("does not stand on the origin (bottom edge at %s m)" % String.num(bounds.position.y, 2))
	var center := bounds.get_center()
	var crosswise := absf(center.z if g.x >= g.z else center.x) if chain else maxf(absf(center.x), absf(center.z))
	if at_slope:
		crosswise = absf(center.x) # It may stick out towards the front.
	if crosswise > maxf(0.2, minf(g.x, g.z) * 0.3):
		out.append("is %s m away from the origin" % String.num(crosswise, 2))
	if chain and (length_m < 0.5 or length_m > 4.0):
		out.append("is %s m long, 1 to 3 m work well for chains" % String.num(length_m, 1))
	if floats and shapes.is_empty():
		out.append("has no collision, so jetties and bridges cannot be walked on")
	var count := triangles()
	if count > 20000:
		out.append("has %d triangles, which slows things down with many copies" % count)
	return out


func _collect(node_ref: Node, pose: Transform3D) -> void:
	var node := node_ref as Node3D
	if node:
		if not node.visible:
			return
		pose = pose * node.transform
	var model := node_ref as MeshInstance3D
	if model and model.mesh:
		var mesh := model.mesh
		var copy := false
		for i in mesh.get_surface_count():
			var replacement := model.material_override if model.material_override else model.get_surface_override_material(i)
			if replacement:
				if not copy:
					mesh = mesh.duplicate()
					copy = true
				mesh.surface_set_material(i, replacement)
		var box := pose * mesh.get_aabb()
		bounds = box if meshes.is_empty() else bounds.merge(box)
		meshes.append(mesh)
		mesh_layers.append(pose)
	var shape := node_ref as CollisionShape3D
	if shape and shape.shape and not shape.disabled:
		shapes.append(shape.shape)
		shape_layers.append(pose)
	for child in node_ref.get_children():
		_collect(child, pose)
