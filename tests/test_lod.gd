extends "res://tests/test_terrain.gd"
## Checks the LOD levels of all placed models, also in curved rows and at waterfalls.
## Usage: godot --headless --path . --script res://tests/test_lod.gd

const Template := TerrainWorld.Template
const Chain := TerrainWorld.Objects.Chain


func _run() -> void:
	_check_bundled()
	_check_custom()
	_check_arcs()
	_check_setting()
	_check_transition()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _render(numbers: Array) -> String:
	return " > ".join(numbers.map(func(n: int) -> String: return str(n)))


func _check_bundled() -> void:
	print("Included models")
	for file in Array(DirAccess.get_files_at("res://addons/terrain_editor/objects")).filter(func(d: String) -> bool: return d.get_extension() == "tres"):
		var type: TerrainObjectType = load("res://addons/terrain_editor/objects/" + file)
		for scene in type.scenes:
			var v := Template.new(scene)
			var crate := v.bounds
			v.supplement_lods()
			for mesh in v.meshes:
				var fields := mesh.surface_get_arrays(0)
				var full := Template._dent(fields, fields[Mesh.ARRAY_INDEX])
				var tiers := Template.lod_tiers(mesh, 0)
				var numbers := [fields[Mesh.ARRAY_INDEX].size() / 3]
				var good := not tiers.is_empty()
				var latest := 0.0
				for deviation: float in tiers:
					var corners: PackedInt32Array = tiers[deviation]
					var here := Template._dent(fields, corners)
					good = good and corners.size() / 3 < numbers[-1] and deviation > latest
					for axis in 3:
						# Per side at most as much as the level itself states as deviation. That is then below one pixel.
						good = good and absf(here.box.size[axis] - full.box.size[axis]) < maxf(full.box.size[axis] * 0.1, deviation * 2.0)
					latest = deviation
					numbers.append(corners.size() / 3)
				_check(good and numbers[-1] <= numbers[0] * 0.55 and mesh.surface_get_material(0) != null and mesh.get_aabb().size.is_equal_approx(crate.size), "%s: %s triangles, outline stays" % [scene.resource_path.get_file(), _render(numbers)])
	_check(TerrainWorld.Waterfalls.Rocks.shapes().all(func(m: Mesh) -> bool: return not Template.lod_tiers(m, 0).is_empty()), "Rocks at the waterfall have levels")


func _scene(mesh: Mesh) -> PackedScene:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	var p := PackedScene.new()
	p.pack(m)
	m.free()
	return p


func _ball() -> ArrayMesh:
	var k := SphereMesh.new()
	k.radial_segments = 32
	k.rings = 16
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, k.get_mesh_arrays())
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.RED
	mesh.surface_set_material(0, material)
	return mesh


func _check_custom() -> void:
	print("Custom models")
	var mesh := _ball()
	var v := Template.new(_scene(mesh))
	v.supplement_lods()
	_check(not Template.lod_tiers(v.meshes[0], 0).is_empty() and v.meshes[0].surface_get_material(0) == mesh.surface_get_material(0), "A model without levels gets some and keeps its material")
	_check(Template.lod_tiers(mesh, 0).is_empty(), "The original stays unchanged")
	_check(v.meshes[0].surface_get_arrays(0)[Mesh.ARRAY_INDEX] == mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX], "Up close it is the same")
	_check(Template.with_lods(v.meshes[0]) == v.meshes[0], "Existing levels, for example from a .glb, stay")
	var without_corners := ArrayMesh.new()
	var fields := []
	fields.resize(Mesh.ARRAY_MAX)
	fields[Mesh.ARRAY_VERTEX] = mesh.get_faces()
	without_corners.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fields)
	_check(Template.with_lods(without_corners).get_faces().size() == mesh.get_faces().size(), "Meshes without vertex indices cause no problems")
	var twice: Array = [Template.new(load("res://addons/terrain_editor/models/bush.tscn")), Template.new(load("res://addons/terrain_editor/models/bush.tscn"))]
	for one: Template in twice:
		one.supplement_lods()
		one.prepare_fades()
	_check(twice[0].meshes[0] == twice[1].meshes[0] and twice[0].tiers[0].size() == twice[1].tiers[0].size(), "Two maps share a prepared model")
	twice[0].apply_fades(2.0, 0.3)
	twice[1].apply_fades(0.5, 0.3)
	_check(twice[0].fades.values()[0].get_shader_parameter(&"fade_details") == 2.0 and twice[1].fades.values()[0].get_shader_parameter(&"fade_details") == 0.5, "But each map keeps its own level of detail")
	_check(Template.with_lods(BoxMesh.new()) is BoxMesh, "Simple basic shapes stay as they are")
	var lines := ArrayMesh.new()
	fields[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ONE])
	lines.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, fields)
	_check(Template.with_lods(lines) == lines, "So do lines")


func _check_arcs() -> void:
	print("Curved rows")
	for file: String in ["1_hedge", "2_fence", "2a_stone_wall", "2b_brick_wall", "2c_city_wall"]:
		var type := _type(file)
		var d := TerrainData.create_new(64)
		var p := _row(type, 2.0)
		var circle := PackedVector2Array()
		for i in 60:
			circle.append(Vector2.from_angle(i * 0.08) * 9.0)
		p.begin(d, circle[0])
		p.line(circle)
		p.finish()
		var t := TerrainWorld.new()
		t.data = d
		root.add_child(t)
		var arcs := 0
		var good := true
		var smallest := INF
		var numbers := [0, 0]
		for block in t._objects.nodes:
			for m in block.get_children() if block else []:
				if not m is MeshInstance3D:
					continue
				arcs += 1
				var fields: Array = m.mesh.surface_get_arrays(0)
				var tiers := Template.lod_tiers(m.mesh, 0)
				good = good and not tiers.is_empty()
				var full := Template._dent(fields, fields[Mesh.ARRAY_INDEX])
				for deviation: float in tiers:
					smallest = minf(smallest, deviation)
					var here := Template._dent(fields, tiers[deviation])
					# Even when simplified, the row follows the curve.
					good = good and here.box.grow(0.12).encloses(full.box) and full.box.grow(0.12).encloses(here.box)
				numbers[0] += fields[Mesh.ARRAY_INDEX].size() / 3
				numbers[1] += tiers.values()[-1].size() / 3 if tiers else 0
		_check(arcs > 0 and good and numbers[1] < numbers[0] * 0.55, "%s: %s triangles in the curve, course stays" % [type.name, _render(numbers)])
		t.free()
	var straight := Chain.Limb.new()
	straight.b = Vector3(2, 0, 0)
	straight.ta = Vector2.RIGHT
	straight.tb = Vector2.RIGHT
	var round_shape := Chain.Limb.new()
	round_shape.b = Vector3(2, 0, 0)
	round_shape.ta = Vector2.from_angle(-0.4)
	round_shape.tb = Vector2.from_angle(0.4)
	_check(Chain.arch(Chain.frame(straight, 0, 1, 8)) < 0.001 and absf(Chain.arch(Chain.frame(round_shape, 0, 1, 8)) - 0.2) < 0.03, "The tighter the curve, the later it is simplified")


func _check_setting() -> void:
	print("Setting")
	var t := TerrainWorld.new()
	t.model_details = 0.5
	t.data = load("res://example/example_map.res")
	root.add_child(t)
	var parts := func() -> Array:
		var out := []
		for block: Node in t._objects.nodes + [t._falls]:
			if block:
				out.append_array(block.get_children().filter(func(m: Node) -> bool: return (m is MeshInstance3D or m is MultiMeshInstance3D) and not m.is_queued_for_deletion()))
		return out
	_check(parts.call().size() > 20 and parts.call().all(func(m: GeometryInstance3D) -> bool: return m.lod_bias == 0.5), "Applies to all models and rocks (%d parts)" % parts.call().size())
	t.model_details = 2.0
	_check(parts.call().all(func(m: GeometryInstance3D) -> bool: return m.lod_bias == 2.0), "Can be changed in the game")
	t._build_all_objects()
	t._falls.build()
	_check(parts.call().all(func(m: GeometryInstance3D) -> bool: return m.lod_bias == 2.0), "Applies to newly built parts too")
	_check(t._tiles.all(func(m: MeshInstance3D) -> bool: return m.lod_bias == 1.0 and Template.lod_tiers(m.mesh, 0).is_empty()), "The terrain stays as it was")
	t.free()


## All nodes that draw models, with their levels.
func _models(t: TerrainWorld) -> Array:
	var out := []
	for block: Node in t._objects.nodes + [t._falls]:
		if block:
			out.append_array(block.get_children().filter(func(m: Node) -> bool: return (m is MeshInstance3D or m is MultiMeshInstance3D) and not m.is_queued_for_deletion()))
	return out


func _check_transition() -> void:
	print("Soft transition")
	const ONLY_SHADOW := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var t := TerrainWorld.new()
	t.data = load("res://example/example_map.res")
	root.add_child(t)
	var all := _models(t)
	_check(all.all(func(m: GeometryInstance3D) -> bool: return m.get_child_count() >= 2 and m.cast_shadow == ONLY_SHADOW), "Every included model fades between its levels (%d parts)" % all.size())
	# Each level starts exactly where the previous one ends, otherwise there would be holes or double images.
	var openings := 0
	var too_early := 0
	var copies := 0
	for m: GeometryInstance3D in all:
		var tiers := m.get_children()
		openings += int(tiers[0].get_meta(&"step_height")[0] != 0.0 or tiers[-1].get_meta(&"step_height")[1] != 0.0)
		for k in tiers.size():
			var w: Array = tiers[k].get_meta(&"step_height")
			openings += int(k > 0 and w[0] != tiers[k - 1].get_meta(&"step_height")[1])
			var material: ShaderMaterial = tiers[k].material_override if tiers[k].material_override else (tiers[k].mesh if tiers[k] is MeshInstance3D else tiers[k].multimesh.mesh).surface_get_material(0)
			openings += int(material.get_shader_parameter(&"fade_from") != w[0] or material.get_shader_parameter(&"fade_to") != w[1])
			# A block may only be dropped once its nearest point has faded out as well.
			too_early += int(w[1] > 0.0 and tiers[k].visibility_range_end < w[1] + w[3] - 0.01) + int(tiers[k].visibility_range_begin > maxf(w[0] * 0.7 - w[3], 0.0) + 0.01)
			if m is MultiMeshInstance3D:
				copies += int(tiers[k].multimesh.instance_count != m.multimesh.instance_count or tiers[k].multimesh.get_instance_transform(0) != m.multimesh.get_instance_transform(0))
	_check(openings == 0, "The levels follow each other without gaps (%d errors)" % openings)
	_check(too_early == 0, "No block disappears before it has faded out (%d)" % too_early)
	_check(copies == 0, "All levels are in the same place")
	t.model_details = 0.5
	var half := all.all(func(m: GeometryInstance3D) -> bool: return m.get_children().all(func(k: GeometryInstance3D) -> bool:
		var w: Array = k.get_meta(&"step_height")
		return w[1] == 0.0 or absf(k.visibility_range_end - (minf(w[1] * 0.5, w[2] if w[2] > 0.0 else INF) + w[3])) < 0.01))
	_check(half and t._objects.templates.values().all(func(v: Template) -> bool: return v.fades.values().all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter(&"fade_details") == 0.5)), "Model Details shifts the transition as well")
	t.soft_transition = 0.0
	_check(_models(t).size() == all.size() and _models(t).all(func(m: GeometryInstance3D) -> bool: return m.get_child_count() == 0 and m.cast_shadow != ONLY_SHADOW), "Can be switched off")
	t.soft_transition = 0.5
	_check(_models(t).all(func(m: GeometryInstance3D) -> bool: return m.get_child_count() >= 2), "And on again")

	# When switching, the fine grid is already aligned everywhere.
	var dist: float = t._material.get_shader_parameter(&"coarse_beyond")
	var good := 0
	for i in t._water.surfaces.size():
		var fine := t._tiles[i * 2]
		good += int(fine.visibility_range_end == t._tiles[i * 2 + 1].visibility_range_begin and fine.visibility_range_end - fine.custom_aabb.size.length() * 0.5 >= dist - 0.01)
	_check(good == t._water.surfaces.size(), "The ground only switches once it has aligned")
	t.free()

	print("Materials")
	const Fade := Template.Fade
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var edge := StandardMaterial3D.new()
	edge.rim_enabled = true
	_check(Fade.works(null) and Fade.works(StandardMaterial3D.new()) and not Fade.works(glass) and not Fade.works(edge) and not Fade.works(ShaderMaterial.new()), "Only what can be reproduced exactly is crossfaded")
	var ball := _ball()
	ball.surface_set_material(0, glass)
	var v := Template.new(_scene(ball))
	v.supplement_lods()
	v.prepare_fades()
	_check(v.tiers[0].is_empty() and not Template.lod_tiers(v.meshes[0], 0).is_empty(), "The rest keeps Godot's LOD")
