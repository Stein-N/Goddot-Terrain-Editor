@tool
extends RefCounted
## Custom models and images for the iPad app and, if wanted, for the browser. Each part is named after the checksum of its content. That way the app only asks
## for parts it does not have yet, and a changed model gets a new name by itself.
##
## Models travel as plain numbers and text: meshes, transforms and materials. Scripts, animations and collisions stay in
## Godot, nobody needs them for drawing.

const Template := preload("terrain_template.gd")
const ADDON := "res://addons/terrain_editor/"
const IMAGE_RIM := 1024 ## Side length of model textures that are sent.
const MAX_UNPACKED := 256 * 1024 * 1024
const MAX_RESPONSE := 2 * 1024 * 1024 ## More does not fit into one response, the app then asks again.

var content := {} ## Checksum -> bytes
var rim := IMAGE_RIM ## Model textures may get this large.
var images_in := {} ## Checksum of a model -> those of its images

var _images: Array[String] = [] ## Those of the model currently being processed.
var _remembered := {} ## Resource -> [marker of its version, result]


func put(bytes: PackedByteArray) -> String:
	if bytes.is_empty():
		return ""
	var name_ := sum_total(bytes)
	content[name_] = bytes
	return name_


static func sum_total(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()


## Packs a resource only once as long as its file does not change.
func once(r: Resource, kind: String, pack: Callable) -> Variant:
	return once_from([r], kind, pack)


## Does once() already have this one?
func has_packed(r: Resource, kind: String) -> bool:
	var at_time := _revision(r)
	return at_time >= 0 and _remembered.get("%s|%d" % [kind, r.get_instance_id()], [[]])[0] == [at_time]


## The same for something made from several resources.
func once_from(list: Array, kind: String, pack: Callable) -> Variant:
	var key := kind
	var revision := []
	for r: Resource in list:
		var at_time := _revision(r)
		if at_time < 0: # Without its own file, a change would otherwise go unnoticed.
			return pack.call()
		key += "|%d" % r.get_instance_id()
		revision.append(at_time)
	if not _remembered.has(key) or _remembered[key][0] != revision:
		_remembered[key] = [revision, pack.call()]
	return _remembered[key][1]


## When the file of a resource last changed, -1 without one. Whatever is inside an imported file, such as a
## .glb, only changes with it. In a scene, however, it can also be edited without being saved.
static func _revision(r: Resource) -> int:
	if r == null or r.resource_path.is_empty():
		return -1
	var file := r.resource_path.get_slice("::", 0)
	if r.resource_path.contains("::") and not FileAccess.file_exists(file + ".import"):
		return -1
	return FileAccess.get_modified_time(file) if FileAccess.file_exists(file) else -1


## As many of the requested parts as fit into one response, at least one.
func fetch(names: PackedStringArray) -> PackedByteArray:
	var out := {}
	var big := 0
	for name_ in names:
		if not content.has(name_):
			continue
		var bytes: PackedByteArray = content[name_]
		if out and big + bytes.size() > MAX_RESPONSE:
			break
		out[name_] = bytes
		big += bytes.size()
	return var_to_bytes(out)


#region Packing

## Stores the model with its images. Empty if the scene contains nothing visible.
func put_model(scene: PackedScene) -> String:
	return once(scene, "model", func() -> String:
		var template := Template.new(scene)
		if template.meshes.is_empty():
			return ""
		_images = []
		template.supplement_lods() # Takes longer on the tablet than here.
		var parts := []
		for i in template.meshes.size():
			var mesh := template.meshes[i]
			var materials := range(mesh.get_surface_count()).map(func(k: int) -> Material: return mesh.surface_get_material(k))
			parts.append({ pose = template.mesh_layers[i], patches = _pack_patches(mesh, materials) })
		var name_ := put(wrap_up(parts))
		images_in[name_] = _images
		return name_)


func _pack_patches(mesh: Mesh, materials: Array) -> Array:
	var out := []
	for k in mesh.get_surface_count():
		# PrimitiveMesh does not have surface_get_primitive_type(), it always consists of triangles.
		var kind: int = mesh.surface_get_primitive_type(k) if mesh is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
		out.append({ kind = kind, fields = _only_visible(mesh.surface_get_arrays(k)), lods = Template.lod_tiers(mesh, k), material = _pack_material(materials[k]) })
	return out


## Stores an object from the scene exactly as it currently stands, with all changes made to it. Empty if it has no meshes.
func put_node(n: Node3D) -> String:
	var parts := []
	var images: Array[String] = []
	_collect_nodes(n, Transform3D.IDENTITY, parts, images)
	if parts.is_empty():
		return ""
	var name_ := put(wrap_up(parts))
	images_in[name_] = images
	return name_


func _collect_nodes(n: Node, pose: Transform3D, parts: Array, images: Array[String]) -> void:
	if n is Node3D and not n.visible:
		return
	var mesh: Mesh = null
	var slot := pose
	var materials := []
	var bent_over := false
	if n is MeshInstance3D and n.mesh:
		mesh = n.mesh
		materials = range(mesh.get_surface_count()).map(func(k: int) -> Material: return n.get_active_material(k))
		if n.skin and n.get_skin_reference() and DisplayServer.get_name() != "headless": # Characters in the pose they are standing in.
			var posture: ArrayMesh = n.bake_mesh_from_current_skeleton_pose()
			if posture and posture.get_surface_count() == mesh.get_surface_count():
				mesh = posture
				bent_over = true
	elif n is CSGShape3D and n.is_root_shape() and n.get_meshes().size() == 2:
		slot = pose * (n.get_meshes()[0] as Transform3D)
		mesh = n.get_meshes()[1]
		materials = range(mesh.get_surface_count()).map(func(k: int) -> Material: return mesh.surface_get_material(k))
	if mesh and mesh.get_surface_count():
		var pack := func() -> Array:
			_images = []
			return [_pack_patches(Template.with_lods(mesh), materials), _images]
		var finished: Array = pack.call() if bent_over else once_from([mesh] + materials.filter(func(m: Material) -> bool: return m != null), "patches", pack)
		parts.append({ pose = slot, patches = finished[0] })
		images.append_array(finished[1])
	if n is CSGShape3D: # Whatever hangs below it is already included.
		return
	for child in n.get_children():
		if child is Node3D and not child.top_level:
			_collect_nodes(child, pose * child.transform, parts, images)
		elif not child is Node3D:
			_collect_nodes(child, pose, parts, images)


## Bones do not move anything here.
static func _only_visible(fields: Array) -> Array:
	fields[Mesh.ARRAY_BONES] = null
	fields[Mesh.ARRAY_WEIGHTS] = null
	return fields


func _pack_material(m: Material) -> Dictionary:
	if m is ShaderMaterial and m.shader:
		var values := {}
		var images := {}
		for u in m.shader.get_shader_uniform_list():
			var value: Variant = m.get_shader_parameter(u.name)
			if value is Texture2D:
				images[u.name] = put_image(value)
				_images.append(images[u.name])
			elif value != null and not _has_object(value):
				values[u.name] = value
		return { kind = "shader", code = detach_includes(m.shader.code), values = values, images = images, rank = m.render_priority }
	if m is BaseMaterial3D:
		var fresh_new: Object = ClassDB.instantiate(m.get_class())
		var values := {}
		var images := {}
		for p in m.get_property_list():
			if not p.usage & PROPERTY_USAGE_STORAGE or String(p.name).begins_with("resource_") or p.name in ["script", "next_pass"]:
				continue
			var value: Variant = m.get(p.name)
			if value is Texture2D:
				images[p.name] = put_image(value)
				_images.append(images[p.name])
			elif value != null and not _has_object(value) and value != fresh_new.get(p.name):
				values[p.name] = value
		return { kind = m.get_class(), values = values, images = images }
	return {}


static func _has_object(value: Variant) -> bool:
	return value is Object or value is Callable or value is Signal or value is RID or (value is Array and value.any(_has_object)) or value is Dictionary


func put_image(t: Texture2D, max_count := 0) -> String:
	var big := max_count if max_count else rim
	return once(t, "image%d" % big, func() -> String:
		return put(load(ADDON + "terrain_package.gd")._pack_image(t.get_image() if t else null, big)))


## Custom .gdshaderinc files do not exist in the app, so their text is inserted in place. It knows those of the add-on.
static func detach_includes(code: String, depth := 0) -> String:
	var search := RegEx.create_from_string("(?m)^[ \\t]*#include[ \\t]+\"([^\"]+)\"[^\\n]*$")
	var out := ""
	var until := 0
	for find_result in search.search_all(code):
		out += code.substr(until, find_result.get_start() - until)
		until = find_result.get_end()
		var path := find_result.get_string(1)
		var file := load(path) as ShaderInclude if not path.begins_with(ADDON) and depth < 8 and ResourceLoader.exists(path) else null
		out += detach_includes(file.code, depth + 1) if file else find_result.get_string()
	return out + code.substr(until)


static func wrap_up(value: Variant) -> PackedByteArray:
	var raw := var_to_bytes(value)
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out

#endregion

#region Unpacking

static func unpack_all(bytes: PackedByteArray) -> Variant:
	if bytes.size() < 8 or bytes.decode_u32(0) > MAX_UNPACKED:
		return null
	var raw := bytes.slice(4).decompress(bytes.decode_u32(0), FileAccess.COMPRESSION_ZSTD)
	return bytes_to_var(raw) if raw.size() == bytes.decode_u32(0) else null


## Turns a model back into a scene. "image" returns the texture for a checksum. null if something is wrong.
static func build_model(bytes: PackedByteArray, image: Callable) -> PackedScene:
	var parts: Variant = unpack_all(bytes)
	if not parts is Array or parts.is_empty():
		return null
	var root_node := Node3D.new()
	for part: Variant in parts:
		var mesh := _build_mesh(part, image)
		if mesh == null:
			root_node.free()
			return null
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.transform = part.pose
		root_node.add_child(m)
		m.owner = root_node
	var scene := PackedScene.new()
	scene.pack(root_node)
	root_node.free()
	return scene


static func _build_mesh(part: Variant, image: Callable) -> Mesh:
	if not (part is Dictionary and part.get("pose") is Transform3D and part.get("patches") is Array):
		return null
	var create_new := ImporterMesh.new()
	for f: Variant in part.patches:
		if not (f is Dictionary and f.get("fields") is Array and f.fields.size() == Mesh.ARRAY_MAX and f.fields[Mesh.ARRAY_VERTEX] is PackedVector3Array and f.get("lods") is Dictionary and f.get("material") is Dictionary):
			return null
		var format := 0 # Custom arrays need their format, otherwise the mesh does not accept them.
		for i in 4:
			var field: Variant = f.fields[Mesh.ARRAY_CUSTOM0 + i]
			if field != null:
				var per: int = field.size() / maxi(f.fields[Mesh.ARRAY_VERTEX].size(), 1)
				var kind: int = Mesh.ARRAY_CUSTOM_RGBA8_UNORM if field is PackedByteArray else [Mesh.ARRAY_CUSTOM_R_FLOAT, Mesh.ARRAY_CUSTOM_RG_FLOAT, Mesh.ARRAY_CUSTOM_RGB_FLOAT, Mesh.ARRAY_CUSTOM_RGBA_FLOAT][clampi(per, 1, 4) - 1]
				format |= kind << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + i * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
		create_new.add_surface(int(f.kind) as Mesh.PrimitiveType, f.fields, [], f.lods, _build_material(f.material, image), "", format)
	return create_new.get_mesh()


static func _build_material(e: Dictionary, image: Callable) -> Material:
	var m: Material
	match e.get("kind", ""):
		"shader":
			m = ShaderMaterial.new()
			m.shader = Shader.new()
			m.shader.code = String(e.code)
			m.render_priority = int(e.rank)
			for what: String in e.values:
				m.set_shader_parameter(what, e.values[what])
			for what: String in e.images:
				m.set_shader_parameter(what, image.call(e.images[what]))
			return m
		"StandardMaterial3D": m = StandardMaterial3D.new()
		"ORMMaterial3D": m = ORMMaterial3D.new()
		_: return null
	for what: String in e.values:
		m.set(what, e.values[what])
	for what: String in e.images:
		m.set(what, image.call(e.images[what]))
	return m

#endregion
