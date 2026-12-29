@tool
extends Node3D
## Draws the dense growth. Only builds blocks within view distance and spreads the work over several frames.

const Template := preload("terrain_template.gd")
const SHADER := preload("shader/foliage.gdshader")
const RIM := 16 ## Maximum side length of a block in meters.
const TIME_PER_IMAGE := 4000 ## Microseconds that building may take per frame.

var terrain: TerrainWorld

var _blocks := {} ## Number -> Node3D with the meshes.
var _open := {} ## Numbers that still have to be built.
var _variants := {} ## Type -> Array of { mesh, pose, height }.
var _materials: Array[ShaderMaterial] = []
var _occupied := {} ## Numbers with painted growth.
var _pattern: Node3D ## Only there briefly at the start, see show_pattern().
var _job: Job ## The block currently being created over several frames.

## A half-finished block. With dense growth, one takes longer than a single frame allows.
class Job:
	var index := 0
	var block := Node3D.new()
	var variety := 0 ## Position in foliage_types.
	var text_row := 0 ## Grid row in the block up to which this kind is finished.
	var buffer: Array[PackedFloat32Array] = [] ## For each kind of plant the transforms for the MultiMesh.
	var occupied := PackedInt32Array() ## This many of its values are already written.


## Never larger than a grid tile of the terrain, so that it can be hidden together with it.
func _rim() -> int:
	return mini(RIM, terrain.grid_size)


func _per_side() -> int:
	return terrain.data.size / _rim()


## Discards everything and schedules a rebuild, e.g. after changes to a type.
func rebuild() -> void:
	_discard_job()
	for index: int in _blocks:
		_remove(index)
	_blocks.clear()
	_variants.clear()
	_materials.clear()
	_open.clear()
	_occupied.clear()
	if terrain.data.foliage:
		for index in _per_side() * _per_side():
			_schedule(index)


## Schedules all blocks touched by this area. "immediately" builds them right away, for the preview while painting.
func refresh(region: Rect2i, immediately := false) -> void:
	if terrain.data.foliage.is_empty():
		if _blocks:
			rebuild()
		return
	var per := roundi(_rim() / TerrainData.CELL)
	var latest := _per_side() - 1
	var of := ((region.position - Vector2i.ONE) / per).clampi(0, latest)
	var until := (region.end / per).clampi(0, latest)
	for z in range(of.y, until.y + 1):
		for x in range(of.x, until.x + 1):
			var index := z * (latest + 1) + x
			_schedule(index)
			if immediately and _open.has(index):
				_build(index)


## For grass models that TerrainWorld distributes itself: It only needs meshes and materials from this node.
func forget_models() -> void:
	_variants.clear()
	_materials.clear()


func apply_view_distance(meter: float) -> void:
	for m in _materials:
		m.set_shader_parameter(&"view_distance", meter)


## Builds everything at once, regardless of distance.
func build_everything() -> void:
	if _job:
		_continue_building(_job)
	for index: int in _open.keys():
		_build(index)


func count() -> int:
	var sum_total := 0
	for block: Node3D in _blocks.values():
		for m: MultiMeshInstance3D in block.get_children():
			sum_total += m.multimesh.instance_count
	return sum_total


func _exit_tree() -> void:
	_discard_job()


func _discard_job() -> void:
	if _job:
		_open[_job.index] = true
		_job.block.free()
		_job = null


func _schedule(index: int) -> void:
	if _job and _job.index == index:
		_discard_job()
	if _is_overgrown(index):
		_occupied[index] = true
		_open[index] = true
	else:
		_occupied.erase(index)
		_open.erase(index)
		_remove(index)
		_blocks.erase(index)


func _is_overgrown(index: int) -> bool:
	var n := terrain.data.points()
	var per := roundi(_rim() / TerrainData.CELL)
	var start := Vector2i(index % _per_side(), index / _per_side()) * per
	for field in terrain.data.foliage:
		for z in range(start.y, start.y + per):
			var text_row := field.slice(z * n + start.x, z * n + start.x + per)
			if text_row.count(0) < per:
				return true
	return false


func _center(index: int) -> Vector3:
	var half := terrain.data.size * 0.5
	return Vector3((index % _per_side() + 0.5) * _rim() - half, 0, (index / _per_side() + 0.5) * _rim() - half)


func _process(_delta: float) -> void:
	if terrain == null:
		return
	if is_instance_valid(terrain.player) and terrain.player.is_inside_tree():
		for m in _materials:
			m.set_shader_parameter(&"player", terrain.player.global_position)
	if _occupied.is_empty():
		return
	var camera := terrain.game_camera() if not Engine.is_editor_hint() else null
	if camera == null:
		if _open and Engine.is_editor_hint():
			_work_on(_open.keys())
		return
	var here := to_local(camera.global_position)
	var broad := 0.0
	for t in terrain.data.foliage_types:
		if t:
			broad = maxf(broad, t.view_distance)
	broad += _rim()
	for index: int in _blocks.keys():
		if _spacing(index, here) > broad + _rim() * 2:
			_remove(index)
			_blocks.erase(index)
			_open[index] = true
	if _open.is_empty() and _job == null:
		return
	var near := _open.keys().filter(func(index: int) -> bool: return _spacing(index, here) < broad)
	near.sort_custom(func(a: int, b: int) -> bool: return _spacing(a, here) < _spacing(b, here))
	_work_on(near)


func _spacing(index: int, here: Vector3) -> float:
	var m := _center(index)
	return Vector2(m.x - here.x, m.z - here.z).length()


## Continues building these blocks for one frame, one after the other.
func _work_on(number_ids: Array) -> void:
	var end_point := Time.get_ticks_usec() + TIME_PER_IMAGE
	var k := 0
	while Time.get_ticks_usec() < end_point:
		if _job == null:
			if k >= number_ids.size():
				return
			_begin(number_ids[k])
			k += 1
		_continue_building(_job, end_point)


func _remove(index: int) -> void:
	if _blocks.has(index):
		var block: Node3D = _blocks[index]
		remove_child(block)
		block.queue_free()


func _build(index: int) -> void:
	_discard_job()
	_begin(index)
	_continue_building(_job)


func _begin(index: int) -> void:
	_open.erase(index)
	_job = Job.new()
	_job.index = index


## Works until the block is done or "end_point" is reached, a time as returned by Time.get_ticks_usec().
func _continue_building(a: Job, end_point := INF) -> void:
	var per := roundi(_rim() / TerrainData.CELL)
	var types := terrain.data.foliage_types
	while a.variety < types.size():
		var type := types[a.variety]
		var variants := _get_variants(type) if type and not type.is_empty() else []
		if variants:
			if a.text_row == 0:
				a.buffer.clear()
				for v in int(variants[-1].kind) + 1:
					a.buffer.append(PackedFloat32Array())
				a.occupied.resize(a.buffer.size())
				a.occupied.fill(0)
			while a.text_row < per:
				_build_text_line(a, type)
				a.text_row += 1
				if Time.get_ticks_usec() > end_point:
					return
			_show_variety(a, type, variants)
		a.variety += 1
		a.text_row = 0
	_job = null
	_remove(a.index)
	_blocks[a.index] = a.block
	add_child(a.block)
	if terrain._visibility:
		terrain._visibility.supplement(a.block, _center(a.index))


## Places all plants of one kind in one grid row.
func _build_text_line(a: Job, type: TerrainFoliageType) -> void:
	const CELL := TerrainData.CELL
	var d := terrain.data
	var field := d.foliage[a.variety]
	var n := d.points()
	var h := d.heights
	var w := d.water
	var ground_a := d.ground_a
	var ground_b := d.ground_b
	var further_items: Array[PackedByteArray] = []
	for shares: PackedByteArray in [d.ground_c, d.ground_d, d.ground_e, d.ground_f]:
		if shares:
			further_items.append(shares)
	var per := roundi(_rim() / CELL)
	var left := a.index % _per_side() * per
	var z := a.index / _per_side() * per + a.text_row
	var half := d.size * 0.5
	var per_cell := type.density * CELL * CELL / 255.0
	var under_water := type.where == TerrainFoliageType.Wo.UNDER_WATER
	var small := type.scale_min
	var big := type.scale_max
	var kinds := a.buffer.size()
	var randomness := RandomNumberGenerator.new()
	for x in range(left, left + per):
		var i := z * n + x
		if field[i] == 0:
			continue
		var here := h[i]
		if (not w.is_empty() and w[i] > here) != under_water:
			continue
		var right := h[i + 1] - here
		var bottom := h[i + n] - here
		if absf(right) > 0.45 or absf(bottom) > 0.45:
			continue # Nothing grows on cliffs.
		var m := i * 4
		if not under_water:
			if not type.on_sand and ground_a[m + 1] > 110:
				continue
			if not type.on_paths:
				var way := ground_a[m] + ground_a[m + 2] + ground_b[m] + ground_b[m + 1] + ground_b[m + 2] # Dirt, rock, paving, asphalt, gravel.
				for shares in further_items:
					way += shares[m] + shares[m + 1] + shares[m + 2] + shares[m + 3]
				if way > 100:
					continue
		var beside_road := d.road_edge and d.road_edge[i] and not type.on_paths
		# Fixed randomness per point so that nothing jumps while painting.
		randomness.seed = hash(i * 31 + a.variety)
		for plant in int(field[i] * per_cell + randomness.randf()):
			var fx := randomness.randf()
			var fz := randomness.randf()
			if beside_road and d.inside_hard_road(Vector2((x + fx) * CELL - half, (z + fz) * CELL - half)) > -0.05:
				continue
			var angle := randomness.randf() * TAU
			var scaling := randomness.randf_range(small, big)
			var co := cos(angle) * scaling
			var si := sin(angle) * scaling
			var kind := randomness.randi() % kinds
			var b := a.buffer[kind]
			var k := a.occupied[kind]
			if k == b.size():
				b.resize(maxi(k * 2, 1536)) # Any excess is dropped at the end. New values are 0 everywhere.
			b[k] = co
			b[k + 2] = si
			b[k + 3] = (x + fx) * CELL - half
			b[k + 5] = scaling
			b[k + 7] = here + right * fx + bottom * fz - 0.02
			b[k + 8] = -si
			b[k + 10] = co
			b[k + 11] = (z + fz) * CELL - half
			a.occupied[kind] = k + 12


func _show_variety(a: Job, type: TerrainFoliageType, variants: Array) -> void:
	for kind in a.buffer.size():
		a.buffer[kind].resize(a.occupied[kind])
	for v: Dictionary in variants:
		var data_ := a.buffer[v.kind]
		if data_.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = v.mesh
		mm.instance_count = data_.size() / 12
		mm.buffer = data_
		var display := MultiMeshInstance3D.new()
		display.multimesh = mm
		if v.pose != Transform3D.IDENTITY:
			for i in mm.instance_count:
				mm.set_instance_transform(i, mm.get_instance_transform(i) * v.pose)
		# Before that, every plant has already shrunk away in the shader, so only invisible things disappear here.
		display.visibility_range_end = type.view_distance + _rim() * 0.75
		display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if type.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		a.block.add_child(display)


## Sets up one plant of every painted kind so that its material is compiled during loading, see TerrainWorld._draw_before().
func show_pattern(on: bool) -> void:
	if _pattern:
		_pattern.free()
		_pattern = null
	if not on or _occupied.is_empty():
		return
	_pattern = Node3D.new()
	add_child(_pattern)
	for k in terrain.data.foliage_types.size():
		var type := terrain.data.foliage_types[k]
		if type == null or type.is_empty() or terrain.data.foliage[k].count(0) == terrain.data.foliage[k].size():
			continue
		for v: Dictionary in _get_variants(type):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = v.mesh
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			var display := MultiMeshInstance3D.new()
			display.multimesh = mm
			display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if type.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_pattern.add_child(display)


#region Meshes and materials

## All meshes of a type. "kind" counts the plants, a model can consist of several meshes.
func _get_variants(type: TerrainFoliageType) -> Array:
	if _variants.has(type):
		return _variants[type]
	var out := []
	var kind := 0
	for scene in type.models:
		if scene == null:
			continue
		var v := Template.new(scene)
		if v.meshes.is_empty():
			continue
		for i in v.meshes.size():
			out.append({ kind = kind, mesh = _colorize_model(v.meshes[i], type, maxf(v.bounds.end.y, 0.05)), pose = v.mesh_layers[i] })
		kind += 1
	for image in type.images:
		if image == null:
			continue
		out.append({ kind = kind, mesh = _cross_product(image, type), pose = Transform3D.IDENTITY })
		kind += 1
	_variants[type] = out
	return out


func _new_material(type: TerrainFoliageType, height: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.render_priority = 1 # After the trees, see TerrainWorld.rebuild().
	m.set_shader_parameter(&"color", type.color)
	m.set_shader_parameter(&"height", height)
	m.set_shader_parameter(&"wind", type.wind)
	m.set_shader_parameter(&"variation", type.color_variation)
	m.set_shader_parameter(&"bends_away", type.bends_away)
	m.set_shader_parameter(&"view_distance", terrain.grass_view_distance if type is TerrainGrassType else type.view_distance)
	_materials.append(m)
	return m


## Transfers the color and texture of a model to the wind shader. Custom shaders remain untouched.
func _colorize_model(mesh: Mesh, type: TerrainFoliageType, height: float) -> Mesh:
	if type.wind <= 0.0:
		return mesh
	var copy := mesh.duplicate() as Mesh
	for i in mesh.get_surface_count():
		var old := mesh.surface_get_material(i)
		if old is ShaderMaterial:
			continue
		var create_new := _new_material(type, height)
		var default_kind := old as BaseMaterial3D
		if default_kind:
			create_new.set_shader_parameter(&"color", default_kind.albedo_color * type.color)
			create_new.set_shader_parameter(&"texture_image", default_kind.albedo_texture)
			create_new.set_shader_parameter(&"with_point_colors", default_kind.vertex_color_use_as_albedo)
			create_new.set_shader_parameter(&"point_colors_srgb", default_kind.vertex_color_is_srgb)
			if default_kind.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				create_new.set_shader_parameter(&"crop", default_kind.alpha_scissor_threshold)
		copy.surface_set_material(i, create_new)
	return copy


## Three crossed planes with the image, their bottom on the ground.
func _cross_product(image: Texture2D, type: TerrainFoliageType) -> Mesh:
	var high := type.image_height
	var wide := high * image.get_width() / maxf(image.get_height(), 1.0) * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var crosswise := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3.0) * wide
		var top := Vector3.UP * high
		for p: Array in [[-crosswise, 0, 1], [-crosswise + top, 0, 0], [crosswise + top, 1, 0], [-crosswise, 0, 1], [crosswise + top, 1, 0], [crosswise, 1, 1]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p[1], p[2]))
			st.add_vertex(p[0])
	st.index()
	var m := _new_material(type, high)
	m.set_shader_parameter(&"texture_image", image)
	m.set_shader_parameter(&"crop", 0.5)
	st.set_material(m)
	return st.commit()

#endregion
