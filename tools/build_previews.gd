extends SceneTree
## Draws the preview images of the shipped types into addons/terrain_editor/objects, one PNG per type with its name.
## Usage without --headless, because this really draws: godot --path . --script res://tools/build_previews.gd
## Only specific ones: append -- 6a_wooden_bridge 1_hecke

const Template := preload("res://addons/terrain_editor/terrain_template.gd")
const RIM := 128
const FOLDER := TerrainObjectType.BUNDLED


func _init() -> void:
	_render.call_deferred()


func _render() -> void:
	var only := OS.get_cmdline_user_args()
	var image := SubViewport.new()
	image.size = Vector2i.ONE * RIM * 4 # Scaled down only at the end, which smooths the edges.
	image.transparent_bg = true
	image.own_world_3d = true
	image.msaa_3d = Viewport.MSAA_4X
	image.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(image)
	var surroundings := WorldEnvironment.new()
	surroundings.environment = Environment.new()
	surroundings.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	surroundings.environment.ambient_light_color = Color(0.72, 0.80, 0.92)
	surroundings.environment.ambient_light_energy = 0.75
	image.add_child(surroundings)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	image.add_child(sun)
	sun.look_at_from_position(Vector3(-2, 5, 3.5), Vector3.ZERO)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	image.add_child(camera)
	var files: Array[String] = []
	for folder: String in [FOLDER, TerrainGrassType.BUNDLED_GRASS]:
		for file in DirAccess.get_files_at(folder):
			files.append(folder.path_join(file))
	for file in files:
		var name_ := file.get_file().get_basename()
		if file.get_extension() != "tres" or (only and name_ not in only):
			continue
		var grass := load(file) as TerrainGrassType
		var type := load(file) as TerrainObjectType
		if grass: # A few tufts side by side, otherwise it would be just one blade.
			type = TerrainObjectType.new()
			type.scenes.assign([grass.models[0], grass.models[-1], grass.models[0]])
		var group := _set_on_ground(type)
		image.add_child(group)
		_align_to(camera, group, type)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var finished := image.get_texture().get_image()
		finished.convert(Image.FORMAT_RGBA8)
		finished = _trim(finished)
		finished.resize(RIM, RIM, Image.INTERPOLATE_LANCZOS)
		finished.save_png(file.get_basename() + ".png")
		print(name_)
		group.free()
	quit()


## A few pieces of a chain in a row, the first model of single items, a group of small ones.
func _set_on_ground(type: TerrainObjectType) -> Node3D:
	var group := Node3D.new()
	var template := Template.new(type.scenes[0])
	var long := maxf(template.bounds.size.x, 0.1)
	var amount := clampi(roundi((4.0 if type.floats else 3.0) / long), 1, 5) if type.kind == TerrainObjectType.Kind.CHAIN else 1
	for i in amount:
		var part := type.scenes[i % type.scenes.size()].instantiate() as Node3D
		group.add_child(part)
		part.position.x = (i - (amount - 1) * 0.5) * long
	if type.kind == TerrainObjectType.Kind.SINGLE and type.scenes.size() > 1 and template.bounds.size.y < 1.2 and not type.at_slope():
		for i in range(1, type.scenes.size()):
			var part := type.scenes[i].instantiate() as Node3D
			group.add_child(part)
			part.position = Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * template.bounds.size.x * 0.9
	return group


func _align_to(camera: Camera3D, group: Node3D, type: TerrainObjectType) -> void:
	var bounds := AABB()
	for m: MeshInstance3D in group.find_children("*", "MeshInstance3D", true, false):
		var box := (m.get_parent() as Node3D).transform * m.transform * m.get_aabb()
		bounds = bounds.merge(box) if bounds.has_surface() else box
	var way := Vector3(0.55, 0.42, 1.0) if type.kind == TerrainObjectType.Kind.SINGLE else Vector3(0.75, 0.55, 1.0)
	if type.location == TerrainObjectType.Location.SLOPE_CLINGING:
		way = Vector3(0.25, 0.1, 1.0)
	camera.look_at_from_position(bounds.get_center() + way.normalized() * 20.0, bounds.get_center())
	camera.size = bounds.size.length() * 1.05


## Cuts away empty edges and leaves some space all around.
func _trim(image: Image) -> Image:
	var r := image.get_used_rect()
	var rim := roundi(maxi(r.size.x, r.size.y) * 1.08)
	var out := Image.create_empty(rim, rim, false, Image.FORMAT_RGBA8)
	out.blit_rect(image, r, (Vector2i.ONE * rim - r.size) / 2)
	return out
