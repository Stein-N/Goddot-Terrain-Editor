extends RefCounted
## The browser only compiles each shader when it needs it for the first time, and halts everything for it. On the iPad
## the picture otherwise freezes for seconds at the first lake, tree or waterfall. So behind the start screen the editor
## draws a small terrain once on which everything appears.
##
## The app compiles its shaders too, but keeps them. There, custom models are added in full detail: each one is
## split into its levels beforehand and drawn once with each of its materials, with a display of how far it has got.

const Brush := preload("res://addons/terrain_editor/terrain_brush.gd")
const DecalImage := preload("web_decal.gd")
const Catalog := preload("web_catalog.gd")
const Objects := preload("web_objects.gd")
const W := Brush.Tool
const IMAGES := 3 ## It stays there for this many frames.
const PER_IMAGE := 12000 ## Microseconds of work, then the display gets a frame.
const REST := 8 ## For this many frames no new shader may be added, then all are finished.
const PATIENCE := 20000 ## Milliseconds. After that, things start even without the rest.

static var _kept := [] ## Materials whose shaders Godot would otherwise forget along with the terrain.


## Converts all ground textures to one format, one after the other.
static func prepare_textures(tree: SceneTree, list: Array[TerrainAppearance], report: Callable) -> void:
	var textures := {}
	for a in list:
		for t in TerrainWorld.all_ground_textures(a if a else TerrainAppearance.new()):
			if not TerrainWorld.has_stack_with(t):
				textures[t] = true
	var there := 0
	for t: Texture2D in textures:
		report.call("Preparing textures", there, textures.size())
		await tree.process_frame
		TerrainWorld.prepare_image(t)
		there += 1
	if textures:
		report.call("Preparing textures", there, textures.size())
		await tree.process_frame


## Splits all models that can be placed and remembers them in terrain.supply. "report" receives text, progress and goal.
static func prepare_models(terrain: TerrainWorld, catalog: Catalog, report: Callable) -> void:
	var scenes := {}
	for type in catalog.objects:
		for scene in type.scenes:
			if scene:
				scenes[scene] = true
	for old: Variant in terrain.supply.keys(): # What no longer exists in Godot.
		if not scenes.has(old):
			terrain.supply.erase(old)
	var there := 0
	var dist := 0
	for scene: PackedScene in scenes:
		if Time.get_ticks_usec() - dist > PER_IMAGE:
			report.call("Preparing models", there, scenes.size())
			await terrain.get_tree().process_frame
			dist = Time.get_ticks_usec()
		terrain._get_template(scene)
		there += 1
	report.call("Preparing models", there, scenes.size())


## Draws every material of all models once, one per frame.
## "further_items" are the models from the scene.
static func _draw_models(terrain: TerrainWorld, camera: Camera3D, report: Callable, further_items: Array[Mesh]) -> void:
	var meshes := {} # One per shader and vertex layout is enough, the rest only differs in values.
	for mesh in further_items: # Each one completely, then its textures are already in graphics memory too.
		meshes[mesh] = mesh
	for template: TerrainWorld.Template in terrain.supply.values():
		var all: Array = template.meshes.duplicate()
		for tiers: Array in template.tiers:
			for s: Dictionary in tiers:
				all.append(s.mesh)
		for mesh: Mesh in all:
			for i in mesh.get_surface_count():
				var m := mesh.surface_get_material(i)
				var with_what: Variant = m.shader if m is ShaderMaterial else m
				meshes[[with_what, mesh.surface_get_format(i) if mesh is ArrayMesh else -1]] = mesh
	var there := 0
	for mesh: Mesh in meshes.values():
		report.call("Building shaders", there, meshes.size())
		var parts: Array[GeometryInstance3D] = []
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		parts.append(MultiMeshInstance3D.new())
		(parts[0] as MultiMeshInstance3D).multimesh = mm
		parts.append(MeshInstance3D.new()) # Curved walls and fences stand there individually.
		(parts[1] as MeshInstance3D).mesh = mesh
		for part in parts:
			part.lod_bias = 1000.0
			camera.add_child(part)
			part.position = Vector3(0, 0, -maxf(mesh.get_aabb().size.length() * 1.5, 1.0) - mesh.get_aabb().get_center().length())
		await camera.get_tree().process_frame
		await camera.get_tree().process_frame
		for part in parts:
			part.queue_free()
		there += 1
	report.call("Building shaders", there, meshes.size())


## Shaders are partly created alongside in their own threads. Waits until no more are added.
static func _wait_for_shader(tree: SceneTree) -> void:
	var amount := func() -> int:
		var sum_total := 0
		for what: RenderingServer.RenderingInfo in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
				RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
			sum_total += RenderingServer.get_rendering_info(what)
		return sum_total
	var end_point := Time.get_ticks_msec() + PATIENCE
	var quiet := 0
	var most_recent: int = amount.call()
	while quiet < REST and Time.get_ticks_msec() < end_point:
		await tree.process_frame
		var now: int = amount.call()
		quiet = quiet + 1 if now == most_recent else 0
		most_recent = now


## Thorough in the app (terrain.everything_ready), in the browser only the essentials and the models from the scene.
static func run(camera: Camera3D, catalog: Catalog, terrain: TerrainWorld = null, report := Callable(), further_items: Array[Mesh] = []) -> void:
	var thorough := terrain != null and terrain.everything_ready
	if thorough or further_items:
		await _draw_models(terrain, camera, report, further_items)
	var t := TerrainWorld.new()
	if thorough:
		t.everything_ready = true
		t.supply = terrain.supply
	t.only_draw = true
	t.ground_shader = 2
	t.remember_hittable = true
	t.spawn_monsters = false
	t.area_music = false
	t.parallax = false
	t.appearance = catalog.appearance
	t.data = _map(catalog)
	camera.get_parent().add_child(t)
	# Close to the camera, further away many things fade out.
	t.global_position = camera.global_position - camera.global_basis.z * 22.0 - Vector3(0, 3, 0)
	t._foliage.build_everything()
	var image := DecalImage.new()
	image.terrain = t
	t.add_child(image)
	image.rebuild()
	if catalog.shapes:
		t.show_shape(Vector2.ZERO, 4.0, ImageTexture.create_from_image(catalog.shapes.values()[0]), 0.0, 1.0)
	for child in t._falls.get_children():
		if child is GPUParticles3D:
			_kept.append(child.process_material)
		elif child is AudioStreamPlayer3D:
			child.queue_free()
	# The ground has a different shader depending on the textures used.
	var custom_items: bool = catalog.appearance != null and catalog.appearance.grounds().size() > TerrainAppearance.IS_FIXED
	var grounds: Array[Material] = []
	for kind: Array in [[8, true]] + ([[12, false], [12, true]] if custom_items else []):
		var ground := ShaderMaterial.new()
		ground.shader = TerrainWorld._get_shader(kind[0], kind[1], true, true, false, false, true, true)
		grounds.append(ground)
	if thorough:
		grounds.append_array(_app_grounds(terrain))
		grounds.append(Objects.material())
	for material in grounds:
		var m := MeshInstance3D.new()
		m.mesh = t._tiles[1].mesh
		m.material_override = material
		m.position.y = -4.0
		t.add_child(m)
	for i in IMAGES:
		await camera.get_tree().process_frame
	if thorough:
		await _wait_for_shader(camera.get_tree())
	t.queue_free()


## The ground of the map with and without fixed light from the sky. The terrain switches between the two by itself. Plus the
## average colors that it asks for on the first coloring.
static func _app_grounds(terrain: TerrainWorld) -> Array[Material]:
	var out: Array[Material] = []
	var slots := TerrainWorld.SLOT_NUMBERS[TerrainWorld.SLOT_NUMBERS.find_custom(func(amount: int) -> bool: return amount >= terrain._slots.size())]
	for is_fixed: bool in [false, true]:
		var ground: ShaderMaterial = terrain._material.duplicate()
		ground.shader = TerrainWorld._get_shader(slots, true, true, true, is_fixed, false, true, true)
		out.append(ground)
	var a := terrain.appearance if terrain.appearance else TerrainAppearance.new()
	for index in a.grounds():
		if a.read(index, &"texture_image"):
			TerrainWorld._middle_color(a.read(index, &"texture_image"))
	return out


## A ledge over which a river falls, next to it a lake, grass, growth, decals and each object once.
static func _map(catalog: Catalog) -> TerrainData:
	var d := TerrainData.create_new(64)
	var n := d.points()
	for i in d.heights.size():
		d.heights[i] = 3.0 if i % n < n / 2 else 0.0
	var p := Brush.new()
	p.radius = 2.0
	p.active_tool = W.RIVER
	p.begin(d, Vector2(-14, -6))
	p.line(PackedVector2Array([Vector2(-14, -6), Vector2(14, -6)]))
	p.finish()
	for kind: Array in [[W.LAKE, Vector2(12, 4)], [W.GRASS, Vector2(4, 4)]]:
		p.active_tool = kind[0]
		p.radius = 4.0
		p.strength = 1.0
		p.begin(d, kind[1])
		p.dab(kind[1], 0.5)
		p.finish()
	for type in catalog.foliage:
		var field := PackedByteArray()
		field.resize(n * n)
		for z in range(n / 2 - 4, n / 2 + 4):
			for x in range(n / 2 - 4, n / 2 + 4):
				field[z * n + x] = 255
		d.foliage_types.append(type)
		d.foliage.append(field)
	for k in catalog.objects.size():
		var type := catalog.objects[k]
		var pos := Vector2(k % 6 * 3.0 - 8.0, k / 6 * 3.0)
		var list := PackedFloat32Array([pos.x, pos.y, 0.0, 1.0, 1.0, 0.0])
		if type.kind == TerrainObjectType.Kind.CHAIN: # One straight piece and two in a curve, they are drawn differently.
			var kink := Vector2.from_angle(0.4)
			var b := pos + Vector2(0.5, 1.5) + kink * 0.5
			list.append_array(PackedFloat32Array([pos.x, pos.y + 1.5, 0.0, 1.0, 1.0, 0.0, b.x, b.y, 0.4, 1.0, 1.0, 0.0]))
		d.types.append(type)
		d.objects.append(list)
	for type in catalog.decal.slice(0, 1):
		var values := PackedFloat32Array([-3.0, 0.0, 3.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0])
		values.resize(TerrainData.DECAL_STEP)
		d.decal_types.append(type)
		d.decal.append(values)
	return d
