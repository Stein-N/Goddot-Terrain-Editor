@tool
extends Node3D
## Hides all grid blocks in the game that the game camera does not see: ground, grass, water, objects, foliage, decals
## and waterfalls. Otherwise Godot only skips them in the image of this one camera; for shadows and every
## other camera it still draws them. Collision, sound and monsters keep running.

var terrain: TerrainWorld
var in_view := PackedByteArray() ## 1 or 0 per block. Empty as long as nothing is hidden.

var _parts: Array[Array] = [] ## Per block, all nodes that belong to it.
var _boxes: Array[AABB] = [] ## Empty means: collect again.
var _look: Array[Plane] = []
var _pieces := {} ## _falls -> { mesh, parts }. All waterfalls are one mesh for the whole map.


func _init() -> void:
	process_priority = 1000 # Only once character and camera have moved.


## After every change to the map: nodes and sizes are no longer valid.
func create_new() -> void:
	_boxes.clear()


## Takes in a part built later without collecting everything again.
func supplement(part: Node3D, pos: Vector3) -> void:
	if _boxes.is_empty():
		return
	var i := terrain._block_at(Vector2(pos.x, pos.z))
	_parts[i] = _parts[i].filter(is_instance_valid)
	_parts[i].append(part)
	_boxes[i] = _shell(part, _boxes[i])
	part.visible = in_view[i] == 1


func _process(_delta: float) -> void:
	var camera := terrain.game_camera() if terrain.only_visible else null
	if camera == null:
		_show_everything()
		return
	var everything := _boxes.is_empty()
	if everything:
		_collect()
	var local := terrain.global_transform.affine_inverse()
	var look: Array[Plane] = []
	for plane in camera.get_frustum():
		plane = local * plane
		plane.d += terrain.visibility_edge # The planes point outward.
		look.append(plane)
	if look == _look and not everything:
		return
	_look = look
	for i in _boxes.size():
		var on := int(_in_view(_boxes[i]))
		if everything or on != in_view[i]:
			in_view[i] = on
			for part: Variant in _parts[i]:
				if is_instance_valid(part):
					part.visible = on == 1


func _in_view(box: AABB) -> bool:
	var center := box.get_center()
	var half := box.size * 0.5
	for plane in _look:
		if plane.distance_to(center) > plane.normal.abs().dot(half):
			return false
	return true


func _show_everything() -> void:
	if in_view.is_empty():
		return
	in_view.clear()
	for list in _parts:
		for part: Variant in list:
			if is_instance_valid(part):
				part.visible = true
	_parts.clear()
	_boxes.clear()
	for source: MeshInstance3D in _pieces.keys():
		_discard_pieces(source)


func _collect() -> void:
	var t := terrain
	_parts.clear()
	for i in t._water.size():
		_parts.append([t._tiles[i * 2], t._tiles[i * 2 + 1], t._grass[i], t._water[i]])
		if t._objects[i]:
			_parts[i].append(t._objects[i])
	for index: int in t._foliage._blocks:
		var pos: Vector3 = t._foliage._center(index)
		_parts[t._block_at(Vector2(pos.x, pos.z))].append(t._foliage._blocks[index])
	for decal: Node3D in t._decal.get_children():
		_parts[t._block_at(Vector2(decal.position.x, decal.position.z))].append(decal)
	_decompose(t._falls, t._block_at_fall)
	for child in t._falls.get_children():
		if child is VisualInstance3D:
			_parts[child.get_meta(&"block") if child.has_meta(&"block") else t._block_at(Vector2(child.position.x, child.position.z))].append(child)
	_boxes.clear()
	for i in _parts.size():
		# The grid itself is flat, only the shader raises it. Its height is in custom_aabb.
		var tile: MeshInstance3D = _parts[i][0]
		var box := tile.transform * tile.custom_aabb
		for k in range(2, _parts[i].size()):
			box = _shell(_parts[i][k], box)
		_boxes.append(box)
	in_view.resize(_parts.size())


## Enlarges the box by everything visible in this part, such as treetops reaching into the neighboring block.
func _shell(part: Node3D, box: AABB) -> AABB:
	if part is VisualInstance3D:
		var custom_items := (part as VisualInstance3D).get_aabb()
		if custom_items.has_surface():
			box = box.merge(part.transform * custom_items)
	for child in part.get_children(): # Grass too: its models hang below the blades.
		if child is VisualInstance3D and child.get_aabb().has_surface():
			box = box.merge(part.transform * child.transform * child.get_aabb())
	return box


## Splits the large mesh among the blocks. The original stays for collision and queries but is not drawn.
func _decompose(source: MeshInstance3D, block_to: Callable) -> void:
	if _pieces.has(source) and _pieces[source].mesh != source.mesh:
		_discard_pieces(source)
	if source.mesh == null:
		return
	if not _pieces.has(source):
		var meshes := {}
		for f in source.mesh.get_surface_count():
			_split_patch(source.mesh, f, block_to, meshes)
		var parts := {}
		for block: int in meshes:
			var m := MeshInstance3D.new()
			m.mesh = meshes[block]
			for what: StringName in [&"material_override", &"layers", &"cast_shadow", &"extra_cull_margin"]:
				m.set(what, source.get(what))
			add_child(m)
			parts[block] = m
		_pieces[source] = { mesh = source.mesh, parts = parts, layers_mask = source.layers }
		source.layers = 0
	for block: int in _pieces[source].parts:
		_parts[block].append(_pieces[source].parts[block])


func _discard_pieces(source: MeshInstance3D) -> void:
	source.layers = _pieces[source].layers_mask
	for m: Node in _pieces[source].parts.values():
		remove_child(m)
		m.queue_free()
	_pieces.erase(source)


## Sorts the triangles of a surface by block and appends them to the blocks' meshes.
static func _split_patch(mesh: ArrayMesh, patch_area: int, block_to: Callable, meshes: Dictionary) -> void:
	var fields := mesh.surface_get_arrays(patch_area)
	var positions: PackedVector3Array = fields[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = fields[Mesh.ARRAY_INDEX]
	var number_ids := {} # Block -> { old number: new number }
	var new_corners := {}
	for i in range(0, corners.size(), 3):
		var center := (positions[corners[i]] + positions[corners[i + 1]] + positions[corners[i + 2]]) / 3.0
		var block: int = block_to.call(Vector2(center.x, center.z))
		if not number_ids.has(block):
			number_ids[block] = {}
			new_corners[block] = PackedInt32Array()
		var known: Dictionary = number_ids[block]
		for k in 3:
			var old := corners[i + k]
			if not known.has(old):
				known[old] = known.size()
			new_corners[block].append(known[old])
	var format := 0
	for spot: int in [Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT]:
		format |= mesh.surface_get_format(patch_area) & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << spot)
	for block: int in number_ids:
		var older_item: Array = number_ids[block].keys()
		var part := []
		part.resize(Mesh.ARRAY_MAX)
		for what in Mesh.ARRAY_INDEX:
			if fields[what] == null:
				continue
			var per := int(fields[what].size() / positions.size())
			var values: Variant = fields[what].duplicate()
			values.resize(older_item.size() * per)
			for n in older_item.size():
				for k in per:
					values[n * per + k] = fields[what][older_item[n] * per + k]
			part[what] = values
		part[Mesh.ARRAY_INDEX] = new_corners[block]
		if not meshes.has(block):
			meshes[block] = ArrayMesh.new()
		meshes[block].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part, [], {}, format)
