@tool
extends Node3D
## Shows the decals of a map as Decals and finds the surface under the mouse in the editor.

## Terrain and placed objects are also on this layer. Decals only take effect there,
## otherwise they would also be projected onto characters walking past.
const PLANE := 1 << 19
const ALL_LAYERS := 0xFFFFF
const FLAT_SHADER := preload("shader/decal.gdshader")
const FLAT_STEP := 0.25 ## How finely a surface follows the ground, in meters.

var terrain: TerrainWorld

static var _wet: ImageTexture
static var _finished_items := {} ## Image -> the same with mipmaps.


func rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if terrain.only_draw:
		return
	var d := terrain.data
	var flat_draw := terrain.is_fast() and not Engine.is_editor_hint()
	for index in d.decal_types.size():
		var type := d.decal_types[index]
		if type == null or type.images.is_empty():
			continue
		var l := d.decal[index]
		var patches := {} # Block and image -> [SurfaceTool, transform of the mesh]
		for i in range(0, l.size(), TerrainData.DECAL_STEP):
			var pos := Vector3(l[i], l[i + 1], l[i + 2])
			var normal_vector := Vector3(l[i + 3], l[i + 4], l[i + 5])
			if l[i + 9] > 0.5: # On the ground: follows the terrain, even when it changes.
				var flat_amount := Vector2(pos.x, pos.z)
				pos.y = d.standing_height(flat_amount)
				normal_vector = d.triangle_at(flat_amount)
				if flat_draw:
					var target := Vector2i(terrain._block_at(flat_amount), int(l[i + 8]) % type.images.size())
					if not patches.has(target):
						patches[target] = [SurfaceTool.new(), pos]
						patches[target][0].begin(Mesh.PRIMITIVE_TRIANGLES)
					_lay_quad(patches[target][0], patches[target][1], type, target.y, pos, normal_vector, l[i + 6], l[i + 7])
					continue
			var decal := Decal.new()
			set_up(decal, type, int(l[i + 8]), pos, normal_vector, l[i + 6], l[i + 7], l[i + 10] > 0.5)
			add_child(decal)
		for target: Vector2i in patches:
			_show_patches(patches[target][0], type, target.y, patches[target][1])


## Phones check every nearby decal for every pixel of the ground and show at most eight per grid. With the
## fast ground shader, a decal on the ground therefore becomes a small mesh that follows the terrain.
func _lay_quad(st: SurfaceTool, center: Vector3, type: TerrainDecalType, image_index: int, pos: Vector3, normal_vector: Vector3, rotation: float, size: float) -> void:
	var image := type.images[image_index]
	if image == null:
		return
	var d := terrain.data
	var bounds := _bounds(image, size)
	var about := pose(pos, normal_vector, rotation)
	var level := normal_vector.y > 0.9
	var step_size := FLAT_STEP if level else FLAT_STEP * 0.5
	var deep := bounds.y * 0.5
	var parts := Vector2i((Vector2(bounds.x, bounds.z) / step_size).ceil()).clampi(1, 24)
	var first_item := st.get_meta(&"points", 0) as int
	for z in parts.y + 1:
		for x in parts.x + 1:
			var uv := Vector2(x, z) / Vector2(parts)
			var p := about * Vector3((uv.x - 0.5) * bounds.x, 0.0, (uv.y - 0.5) * bounds.z)
			var dist := 2.0 # Distance from the decal relative to its depth. From 1 on the shader draws nothing.
			if level:
				p.y = _visible_height(Vector2(p.x, p.z)) + d.standing_height(Vector2(p.x, p.z)) - d.height_at(Vector2(p.x, p.z))
				dist = (p - pos).dot(normal_vector) / deep
			else:
				var hit := _strike_ground(p, normal_vector, deep * 2.0)
				if hit < INF:
					p += normal_vector * hit
					dist = hit / deep
			var flat_amount := Vector2(p.x, p.z)
			var n := terrain.data.normal_around(flat_amount, FLAT_STEP)
			# As with the Decal: Whatever stands crosswise to it stays clear.
			st.set_color(Color(1, 1, 1, smoothstep(0.2, 0.5, n.dot(normal_vector))))
			st.set_uv(uv)
			st.set_uv2(Vector2(_coarse_height(flat_amount) - p.y, dist))
			st.set_normal(n)
			st.set_tangent(Plane(about.basis.x.slide(n).normalized(), 1.0))
			st.add_vertex(p - center + n * 0.01)
	for z in parts.y:
		for x in parts.x:
			var a := first_item + z * (parts.x + 1) + x
			for corner: int in [a, a + 1, a + parts.x + 1, a + 1, a + parts.x + 2, a + parts.x + 1]:
				st.add_index(corner)
	st.set_meta(&"points", first_item + (parts.x + 1) * (parts.y + 1))


func _show_patches(st: SurfaceTool, type: TerrainDecalType, image_index: int, center: Vector3) -> void:
	if not st.has_meta(&"points"):
		return
	var material := ShaderMaterial.new()
	material.shader = FLAT_SHADER
	material.render_priority = -1 # Below the water.
	material.set_shader_parameter(&"image", _with_mipmaps(type.images[image_index]))
	material.set_shader_parameter(&"normal_image", _with_mipmaps(type.normal_images[image_index]) if image_index < type.normal_images.size() else null)
	material.set_shader_parameter(&"color", Color(type.color, type.color.a * type.opacity))
	material.set_shader_parameter(&"rough_amount", 0.04 if type.wet else 1.0)
	material.set_shader_parameter(&"view_distance", type.view_distance)
	material.set_shader_parameter(&"coarse_from", terrain._remote_from() * 0.6)
	material.set_shader_parameter(&"coarse_beyond", terrain._remote_from())
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = material
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = type.view_distance + terrain.grid_size * 0.75
	m.position = center
	add_child(m)


## Searches from the outside in for where the ground crosses this line, at most "range_m" in front of or behind the point.
## Returns the distance along the normal, or INF.
func _strike_ground(p: Vector3, normal_vector: Vector3, range_m: float) -> float:
	const STEPS := 16
	var before := 0.0
	for k in STEPS + 1:
		var s := range_m * (1.0 - 2.0 * k / STEPS)
		var q := p + normal_vector * s
		var above := q.y - _visible_height(Vector2(q.x, q.z))
		if above <= 0.0:
			if k == 0:
				return INF # Already inside the ground at the outer end.
			return s + 2.0 * range_m / STEPS * above / (above - before)
		before = above
	return INF


## Height of the fine mesh as drawn by terrain.gdshader: four triangles per cell around a point in the center.
func _visible_height(pos: Vector2) -> float:
	var d := terrain.data
	var n := d.points()
	var p := ((pos + Vector2.ONE * d.size * 0.5) / TerrainData.CELL).clamp(Vector2.ZERO, Vector2.ONE * (n - 1))
	var x := mini(int(p.x), n - 2)
	var z := mini(int(p.y), n - 2)
	var i := z * n + x
	var a := d.heights[i]
	var b := d.heights[i + 1]
	var c := d.heights[i + n]
	var e := d.heights[i + n + 1]
	var center := (a + e) * 0.5 if absf(a - e) < absf(b - c) else (b + c) * 0.5
	var f := p - Vector2(x + 0.5, z + 0.5)
	var crosswise := absf(f.x) >= absf(f.y)
	var t := maxf(absf(f.x), absf(f.y)) * 2.0 # 0 at the center, 1 at the edge of the cell.
	if t < 0.0001:
		return center
	var edge := 0.0
	if crosswise:
		edge = lerpf(a, c, f.y / t + 0.5) if f.x < 0.0 else lerpf(b, e, f.y / t + 0.5)
	else:
		edge = lerpf(a, b, f.x / t + 0.5) if f.y < 0.0 else lerpf(c, e, f.x / t + 0.5)
	return lerpf(center, edge, t)


## Height of the coarse mesh the ground shows in the distance: double cells, split from top right to bottom left.
func _coarse_height(pos: Vector2) -> float:
	var d := terrain.data
	var range_m := TerrainData.CELL * 2.0
	var edge := Vector2.ONE * d.size * 0.5
	var p := (pos + edge) / range_m
	var e := p.floor().clamp(Vector2.ZERO, Vector2.ONE * (d.size / range_m - 1.0))
	var f := p - e
	var front_side := f.x + f.y <= 1.0
	var corner := d.height_at((e if front_side else e + Vector2.ONE) * range_m - edge)
	var g := f if front_side else Vector2(1.0 - f.y, 1.0 - f.x)
	var right := d.height_at((e + Vector2.RIGHT) * range_m - edge)
	var bottom := d.height_at((e + Vector2.DOWN) * range_m - edge)
	return corner * (1.0 - g.x - g.y) + right * g.x + bottom * g.y


## Images for decals usually have no mipmaps, for Decals Godot creates them itself. Without them they flicker in the distance.
static func _with_mipmaps(texture_image: Texture2D) -> Texture2D:
	if texture_image == null:
		return null
	if not _finished_items.has(texture_image):
		var image := texture_image.get_image()
		if image == null or image.has_mipmaps():
			return texture_image
		image = image.duplicate()
		if image.is_compressed() and image.decompress() != OK:
			return texture_image
		image.fix_alpha_edges()
		image.generate_mipmaps()
		_finished_items[texture_image] = ImageTexture.create_from_image(image)
	return _finished_items[texture_image]


static func _bounds(image: Texture2D, size: float) -> Vector3:
	var sides := Vector2(image.get_width(), image.get_height())
	sides *= size / maxf(maxf(sides.x, sides.y), 1.0)
	# Deep enough for uneven ground, but not so deep that it reaches through thin walls.
	return Vector3(sides.x, clampf(size * 0.5, 0.3, 1.5), sides.y)


## Sets up a Decal the way the decal should look. Also for the preview under the mouse.
static func set_up(decal: Decal, type: TerrainDecalType, image_index: int, pos: Vector3, normal_vector: Vector3, rotation: float, size: float, foreign: bool) -> void:
	var image := type.images[image_index % type.images.size()]
	if image == null:
		return
	decal.texture_albedo = image
	var index := image_index % type.images.size()
	decal.texture_normal = type.normal_images[index] if index < type.normal_images.size() else null
	decal.texture_orm = _wet_patch() if type.wet else null
	decal.modulate = Color(type.color, type.color.a * type.opacity)
	decal.size = _bounds(image, size)
	decal.normal_fade = 0.35 # Does not smear on surfaces standing crosswise.
	decal.upper_fade = 0.05
	decal.lower_fade = 0.05
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = type.view_distance * 0.8
	decal.distance_fade_length = type.view_distance * 0.2
	decal.cull_mask = ALL_LAYERS if foreign else PLANE
	decal.transform = pose(pos, normal_vector, rotation)


## Y points out of the surface, -Z to the top edge of the image: upwards on walls, north on the ground.
static func pose(pos: Vector3, normal_vector: Vector3, rotation: float) -> Transform3D:
	var n := normal_vector.normalized()
	var top := Vector3.UP if absf(n.y) < 0.75 else Vector3.FORWARD
	var z := -(top - n * top.dot(n)).normalized()
	return Transform3D(Basis(n.cross(z), n, z), pos).rotated_local(Vector3.UP, rotation)


## Rotation that makes the top edge of the image point in this direction.
static func rotation_toward(normal_vector: Vector3, direction: Vector3) -> float:
	var b := pose(Vector3.ZERO, normal_vector, 0.0).basis
	return atan2(-direction.dot(b.x), -direction.dot(b.z)) if direction else 0.0


static func _wet_patch() -> Texture2D:
	if _wet == null:
		var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
		image.fill(Color(1.0, 0.04, 0.0, 1.0)) # Occlusion, roughness, metallic.
		_wet = ImageTexture.create_from_image(image)
	return _wet


#region Surface under the mouse

## Finds the nearest surface: terrain, placed objects and other bodies of the scene.
## Everything in local coordinates. Returns { pos, normal_vector, ground, foreign } or {}.
func key_at(start: Vector3, direction: Vector3, range_m := 1000.0) -> Dictionary:
	var best_match := {}
	var next := range_m
	var d := terrain.data
	var p := d.ray(start, direction, range_m)
	if p != Vector3.INF:
		next = start.distance_to(p)
		best_match = { pos = p, normal_vector = d.triangle_at(Vector2(p.x, p.z)), ground = true, foreign = false }
	for groups: Dictionary in terrain._objects.hittable.values():
		for template: TerrainWorld.Template in groups:
			var radius: float = template.bounds.get_center().length() + template.bounds.size.length() * 0.5
			for pose_: Transform3D in groups[template]:
				var dist := pose_.origin - start
				var along := dist.dot(direction)
				var big := radius * maxf(pose_.basis.x.length(), pose_.basis.y.length())
				if along < -big or along - big > next or (dist - direction * along).length_squared() > big * big:
					continue
				for i in template.meshes.size():
					var t := _ray_mesh(template.meshes[i], pose_ * template.mesh_layers[i], start, direction)
					if t and start.distance_to(t.pos) < next:
						next = start.distance_to(t.pos)
						best_match = t
	var foreign := _ray_body(start, direction, next)
	return foreign if foreign else best_match


var _triangles := {} ## Mesh -> TriangleMesh


func _ray_mesh(mesh: Mesh, pose_: Transform3D, start: Vector3, direction: Vector3) -> Dictionary:
	var about := pose_.affine_inverse()
	var of := about * start
	var after := about.basis * direction
	if mesh.get_aabb().grow(0.01).intersects_ray(of, after) == null:
		return {}
	if not _triangles.has(mesh):
		_triangles[mesh] = mesh.generate_triangle_mesh()
	var t: Dictionary = _triangles[mesh].intersect_ray(of, after.normalized()) if _triangles[mesh] else {}
	if t.is_empty():
		return {}
	var normal_vector: Vector3 = (about.basis.transposed() * t.normal).normalized()
	return { pos = pose_ * t.position, normal_vector = -normal_vector if normal_vector.dot(direction) > 0.0 else normal_vector, ground = false, foreign = false }


## Your own models in the scene, such as houses. They need a collision shape.
func _ray_body(start: Vector3, direction: Vector3, range_m: float) -> Dictionary:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space == null:
		return {}
	var except := terrain._custom_bodies()
	for attempt in 8:
		var ask := PhysicsRayQueryParameters3D.create(to_global(start), to_global(start + direction * range_m), 0xFFFFFFFF, except)
		var t := space.intersect_ray(ask)
		if t.is_empty() or start.distance_to(to_local(t.position)) > range_m - 0.01:
			return {}
		if t.collider is Node and (t.collider as Node).has_meta(&"terrain_world"):
			except.append(t.rid) # Collision of a terrain, there are more accurate ways for that.
			continue
		return { pos = to_local(t.position), normal_vector = (global_basis.inverse() * t.normal).normalized(), ground = false, foreign = true }
	return {}

#endregion
