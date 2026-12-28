@tool
extends RefCounted
## Alles, was jemand selbst in die Szene mit den Karten gestellt hat: Figuren, Haeuser, Schilder. Das Tablet zeigt sie als
## Boxen, die App auf Wunsch mit ihren echten Modellen, und darf sie bewegen und drehen. Ihr Schluessel ist der Weg vom obersten Node der Szene.

const HOECHSTENS := 1000
const RAND := 20.0 ## So weit neben den Karten darf etwas noch stehen, in Metern.


## Je Objekt { id, name, lage, box, knoten }. "lage" zaehlt ab dem freigegebenen Terrain, "box" ab dem Objekt selbst.
static func sammle(t: TerrainWelt, karten: Array) -> Array:
	var aus := []
	if t.is_inside_tree():
		_suche(_wurzel(t), t, karten, aus)
	return aus


## Der Node zu einem Schluessel. null, wenn es ihn nicht mehr gibt oder er nicht verschoben werden darf.
static func finde(t: TerrainWelt, id: String) -> Node3D:
	var wurzel := _wurzel(t)
	var weg := NodePath(id)
	if weg.is_absolute() or weg.get_subname_count() or id.contains(".."):
		return null
	var n := wurzel.get_node_or_null(weg) as Node3D
	return n if n and n.owner == wurzel and _ist_objekt(n) else null


## Wie es gerade steht, gezaehlt ab dem Terrain.
static func lage_von(t: TerrainWelt, n: Node3D) -> Transform3D:
	return t.global_transform.affine_inverse() * n.global_transform


## Stehen beide gleich? Beim Rechnen hin und zurueck gehen immer ein paar Stellen verloren.
static func gleich(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) < 0.002 and gleich_gedreht(a.basis, b.basis)


static func gleich_gedreht(a: Basis, b: Basis) -> bool:
	var genau := 0.001 * maxf(a.x.length(), 0.001)
	return a.x.distance_to(b.x) < genau and a.y.distance_to(b.y) < genau and a.z.distance_to(b.z) < genau


## Dieselbe Lage, gezaehlt ab dem eigenen Elternteil. Wurde nicht gedreht, bleiben Drehung und Groesse genau, wie sie sind.
static func eigene_lage(t: TerrainWelt, n: Node3D, lage: Transform3D) -> Transform3D:
	var eltern := n.get_parent_node_3d()
	var ziel := t.global_transform * lage
	var aus := eltern.global_transform.affine_inverse() * ziel if eltern and not n.top_level else ziel
	if gleich_gedreht(lage_von(t, n).basis, lage.basis):
		aus.basis = n.transform.basis
	return aus


static func _wurzel(t: TerrainWelt) -> Node:
	return t.owner if t.owner else t


static func _ist_objekt(n: Node) -> bool:
	return n is Node3D and not n is TerrainWelt and not n is TerrainVerbinder and (n.scene_file_path != "" or n is GeometryInstance3D or n is CollisionObject3D)


static func _suche(knoten: Node, t: TerrainWelt, karten: Array, aus: Array) -> void:
	for kind in knoten.get_children():
		if kind.owner != _wurzel(t) or aus.size() >= HOECHSTENS:
			continue
		if not _ist_objekt(kind): # Ein Ordner oder eine Karte, darin kann etwas stehen.
			_suche(kind, t, karten, aus)
			continue
		var n := kind as Node3D
		var box := _box(n)
		if not n.is_visible_in_tree() or not box.has_surface():
			continue
		var ort := n.global_transform * box.get_center()
		if karten.any(func(k: TerrainWelt) -> bool: return Rect2(-Vector2.ONE * k.daten.groesse * 0.5, Vector2.ONE * k.daten.groesse).grow(RAND).has_point(Vector2(k.to_local(ort).x, k.to_local(ort).z))):
			aus.append({ id = String(_wurzel(t).get_path_to(n)), name = String(n.name), lage = t.global_transform.affine_inverse() * n.global_transform, box = box, knoten = n })


## Umfasst alles Sichtbare an einem Objekt. Leer, wenn es nichts zu sehen gibt, etwa bei Lampen und Kameras.
static func _box(n: Node3D) -> AABB:
	var teile: Array[AABB] = []
	var alle: Array[Node] = [n]
	alle.append_array(n.find_children("*", "GeometryInstance3D", true, false))
	for k in alle:
		var g := k as GeometryInstance3D
		if g == null or g is GPUParticles3D or g is CPUParticles3D or not g.is_visible_in_tree():
			continue
		var hier := g.get_aabb()
		if hier.size.length() > 0.001:
			teile.append(n.global_transform.affine_inverse() * g.global_transform * hier)
	if teile.is_empty():
		return AABB()
	var aus := teile[0]
	for b in teile:
		aus = aus.merge(b)
	aus.size = aus.size.max(Vector3.ONE * 0.05)
	return aus
