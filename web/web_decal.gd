extends Node3D
## Shows decals in the browser. The Compatibility renderer has no decals, so here each one lies on the surface
## as a small mesh grid. None of this is saved; in Godot the same decals appear as Decals again.

const Decals := preload("res://addons/terrain_editor/terrain_decals.gd")
const PARTS := 6 ## Cells per side on the ground.
const BLOCK := 16.0 ## Edge length of a group in meters.
const NEIGHBORS := 12.0 ## How far around a changed object decals can lie on it, in meters.
const PARTS_OBJECT := 3 ## On walls and trunks every point costs a search.
const CODE := "
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;
uniform sampler2D image : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 color : source_color = vec4(1.0);
uniform float rough = 0.9;
uniform float view_distance = 45.0;
varying float way;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	way = length(v.xyz);
	// TowardThe Camera toward gestaucht remains jeder Point at selben Pos in_dict Image, is_lying aber ahead the Ground.
	POSITION = PROJECTION_MATRIX * vec4(v.xyz * 0.992, 1.0);
}

void fragment() {
	vec4 c = texture(image, UV) * color;
	ALBEDO = c.rgb;
	ALPHA = c.a * (1.0 - smoothstep(view_distance * 0.8, view_distance, way));
	ROUGHNESS = rough;
}
"

var terrain: TerrainWorld

static var _shader: Shader
var _groups := {} ## [type, image, block] -> { values, node_ref }. One mesh per group, so a stroke only rebuilds its surroundings.
var _on_objects := {} ## [type, values of the decal] -> [positions, normals], sampling the objects is expensive.
var _preview: MeshInstance3D
var _materials := {} ## [type, image] -> material


## For a different map: everything from scratch.
func rebuild() -> void:
	for group: Dictionary in _groups.values():
		remove_child(group.node_ref)
		group.node_ref.queue_free()
	_groups.clear()
	_on_objects.clear()
	refresh()


## Only rebuilds groups in which something has changed. "ground" and "objects" say where the terrain has moved
## and where there are different objects now, in meters.
func refresh(ground := Rect2(), objects := Rect2()) -> void:
	var d := terrain.data
	var now := {}
	var stale := {}
	for index in d.decal_types.size():
		var type := d.decal_types[index]
		if type == null or type.images.is_empty():
			continue
		var l := d.decal[index]
		for i in range(0, l.size(), TerrainData.DECAL_STEP):
			var pos := Vector2(l[i], l[i + 2])
			var group := [type, int(l[i + 8]) % type.images.size(), Vector2i((pos / BLOCK).floor())]
			if not now.has(group):
				now[group] = PackedFloat32Array()
			now[group].append_array(l.slice(i, i + TerrainData.DECAL_STEP))
			var is_lying := l[i + 9] > 0.5
			# If the ground rises, the objects on it rise too.
			if (ground.has_area() and ground.grow(l[i + 7] + 1.0 if is_lying else NEIGHBORS).has_point(pos)) or (not is_lying and objects.has_area() and objects.grow(NEIGHBORS).has_point(pos)):
				stale[group] = true
				_on_objects.erase([type, l.slice(i, i + TerrainData.DECAL_STEP)])
	for group: Array in _groups.keys():
		if not now.has(group):
			remove_child(_groups[group].node_ref)
			_groups[group].node_ref.queue_free()
			_groups.erase(group)
	for group: Array in now:
		var l: PackedFloat32Array = now[group]
		if not _groups.has(group):
			var m := MeshInstance3D.new()
			m.material_override = _material(group[0], group[1])
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			_groups[group] = { node_ref = m, values = PackedFloat32Array() }
		elif not stale.has(group) and _groups[group].values == l:
			continue
		var fields := _empty()
		for i in range(0, l.size(), TerrainData.DECAL_STEP):
			_attach_ends(fields, group[0], group[1], Vector3(l[i], l[i + 1], l[i + 2]), Vector3(l[i + 3], l[i + 4], l[i + 5]), l[i + 6], l[i + 7], l[i + 9] > 0.5,
					[group[0], l.slice(i, i + TerrainData.DECAL_STEP)])
		_groups[group].values = l
		_groups[group].node_ref.mesh = _mesh(fields) if fields.number_ids else null


## The next decal under the mouse. Without "hit" it disappears.
func show_preview(type: TerrainDecalType, a: Dictionary, hit: Dictionary, way := false) -> void:
	if hit.is_empty() or type == null or type.images.is_empty():
		if _preview:
			_preview.visible = false
		return
	if _preview == null:
		_preview = MeshInstance3D.new()
		_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_preview)
	var which: int = a.image % type.images.size()
	var fields := _empty()
	_attach_ends(fields, type, which, hit.pos, hit.normal_vector, a.rotation, a.size, hit.ground)
	_preview.mesh = _mesh(fields)
	var m := _material(type, which).duplicate() as ShaderMaterial
	m.set_shader_parameter(&"color", Color(1.0, 0.25, 0.2, 0.7) if way else Color(type.color, type.color.a * type.opacity * 0.75))
	_preview.material_override = m
	_preview.visible = true


func _empty() -> Dictionary:
	return { positions = PackedVector3Array(), normals = PackedVector3Array(), uv = PackedVector2Array(), number_ids = PackedInt32Array() }


func _mesh(fields: Dictionary) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = fields.positions
	a[Mesh.ARRAY_NORMAL] = fields.normals
	a[Mesh.ARRAY_TEX_UV] = fields.uv
	a[Mesh.ARRAY_INDEX] = fields.number_ids
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh


func _material(type: TerrainDecalType, which: int) -> ShaderMaterial:
	var key := [type, which]
	if not _materials.has(key):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = CODE
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter(&"image", type.images[which])
		m.set_shader_parameter(&"color", Color(type.color, type.color.a * type.opacity))
		m.set_shader_parameter(&"rough", 0.05 if type.wet else 0.9)
		m.set_shader_parameter(&"view_distance", type.view_distance)
		_materials[key] = m
	return _materials[key]


func _attach_ends(fields: Dictionary, type: TerrainDecalType, which: int, pos: Vector3, normal_vector: Vector3, rotation: float, size: float, ground: bool, key := []) -> void:
	var image := type.images[which]
	if image == null:
		return
	var sides := Vector2(image.get_width(), image.get_height())
	sides *= size / maxf(maxf(sides.x, sides.y), 1.0)
	var d := terrain.data
	if ground: # Follows the terrain, even when it changes.
		var flat_amount := Vector2(pos.x, pos.z)
		pos.y = d.standing_height(flat_amount)
		normal_vector = d.triangle_at(flat_amount)
	var pose := Decals.pose(pos, normal_vector, rotation)
	var parts := PARTS if ground else PARTS_OBJECT
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	if not ground and _on_objects.has(key):
		positions = _on_objects[key][0]
		normals = _on_objects[key][1]
	else:
		for z in parts + 1:
			for x in parts + 1:
				var p := pose * Vector3((x / float(parts) - 0.5) * sides.x, 0.0, (z / float(parts) - 0.5) * sides.y)
				var n := normal_vector
				if ground and normal_vector.y > 0.35:
					p.y = d.standing_height(Vector2(p.x, p.z))
					n = d.normal_at(Vector2(p.x, p.z))
				else:
					var t: Dictionary = terrain._decal.key_at(p + normal_vector * 0.6, -normal_vector, 1.3)
					if t:
						p = t.pos
						n = t.normal_vector
				positions.append(p + normal_vector * 0.008)
				normals.append(n)
		if not ground and key:
			_on_objects[key] = [positions, normals]
	var dist: int = fields.positions.size()
	fields.positions.append_array(positions)
	fields.normals.append_array(normals)
	for z in parts + 1:
		for x in parts + 1:
			fields.uv.append(Vector2(x, z) / parts)
	for z in parts:
		for x in parts:
			var i := dist + z * (parts + 1) + x
			fields.number_ids.append_array(PackedInt32Array([i, i + 1, i + parts + 1, i + 1, i + parts + 2, i + parts + 1]))
