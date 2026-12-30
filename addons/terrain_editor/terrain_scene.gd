@tool
extends RefCounted
## Everything someone has placed in the scene with the maps themselves: characters, houses, signs. The tablet shows them as
## boxes, the app with their real models if wanted, and they can be moved and rotated there. Their key is the path from the topmost node of the scene.

const MAX_COUNT := 1000
const EDGE := 20.0 ## Something may still stand this far outside the maps, in meters.


## For each object { id, name, pose, box, node_ref }. "pose" is relative to the shared terrain, "box" to the object itself.
static func collect(t: TerrainWorld, maps: Array) -> Array:
	var out := []
	if t.is_inside_tree():
		_search(_root_node(t), t, maps, out)
	return out


## The connectors of the scene, each { path, pose, connects, reach }, see terrain_connector.gd.
static func connectors(t: TerrainWorld) -> Array:
	var out := []
	for v in _root_node(t).find_children("*", "TerrainConnector", true, false) if t.is_inside_tree() else []:
		if v.is_visible_in_tree() and out.size() < MAX_COUNT:
			out.append({ path = String(_root_node(t).get_path_to(v)), pose = pose_of(t, v), connects = v.connects, reach = v.reach })
	return out


## The node for a key. null if it no longer exists or must not be moved.
static func find(t: TerrainWorld, id: String) -> Node3D:
	var root_node := _root_node(t)
	var way := NodePath(id)
	if way.is_absolute() or way.get_subname_count() or id.contains(".."):
		return null
	var n := root_node.get_node_or_null(way) as Node3D
	return n if n and n.owner == root_node and _is_object(n) else null


## How it currently stands, relative to the terrain.
static func pose_of(t: TerrainWorld, n: Node3D) -> Transform3D:
	return t.global_transform.affine_inverse() * n.global_transform


## Are both in the same position? Converting back and forth always loses a few digits.
static func equal(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) < 0.002 and equally_rotated(a.basis, b.basis)


static func equally_rotated(a: Basis, b: Basis) -> bool:
	var exact := 0.001 * maxf(a.x.length(), 0.001)
	return a.x.distance_to(b.x) < exact and a.y.distance_to(b.y) < exact and a.z.distance_to(b.z) < exact


## The same transform, relative to its own parent. If it was not rotated, rotation and size stay exactly as they are.
static func custom_pose(t: TerrainWorld, n: Node3D, pose: Transform3D) -> Transform3D:
	var parents := n.get_parent_node_3d()
	var target := t.global_transform * pose
	var out := parents.global_transform.affine_inverse() * target if parents and not n.top_level else target
	if equally_rotated(pose_of(t, n).basis, pose.basis):
		out.basis = n.transform.basis
	return out


static func _root_node(t: TerrainWorld) -> Node:
	return t.owner if t.owner else t


static func _is_object(n: Node) -> bool:
	return n is Node3D and not n is TerrainWorld and not n is TerrainConnector and (n.scene_file_path != "" or n is GeometryInstance3D or n is CollisionObject3D)


static func _search(node_ref: Node, t: TerrainWorld, maps: Array, out: Array) -> void:
	for child in node_ref.get_children():
		if child.owner != _root_node(t) or out.size() >= MAX_COUNT:
			continue
		if not _is_object(child): # A folder or a map, there can be something inside.
			_search(child, t, maps, out)
			continue
		var n := child as Node3D
		var box := _box(n)
		if not n.is_visible_in_tree() or not box.has_surface():
			continue
		var pos := n.global_transform * box.get_center()
		if maps.any(func(k: TerrainWorld) -> bool: return Rect2(-Vector2.ONE * k.data.size * 0.5, Vector2.ONE * k.data.size).grow(EDGE).has_point(Vector2(k.to_local(pos).x, k.to_local(pos).z))):
			out.append({ id = String(_root_node(t).get_path_to(n)), name = String(n.name), pose = t.global_transform.affine_inverse() * n.global_transform, box = box, node_ref = n })


## Encloses everything visible on an object. Empty if there is nothing to see, as with lights and cameras.
static func _box(n: Node3D) -> AABB:
	var parts: Array[AABB] = []
	var all: Array[Node] = [n]
	all.append_array(n.find_children("*", "GeometryInstance3D", true, false))
	for k in all:
		var g := k as GeometryInstance3D
		if g == null or g is GPUParticles3D or g is CPUParticles3D or g.get_parent() is TerrainConnector or not g.is_visible_in_tree():
			continue
		var here := g.get_aabb()
		if here.size.length() > 0.001:
			parts.append(n.global_transform.affine_inverse() * g.global_transform * here)
	if parts.is_empty():
		return AABB()
	var out := parts[0]
	for b in parts:
		out = out.merge(b)
	out.size = out.size.max(Vector3.ONE * 0.05)
	return out
