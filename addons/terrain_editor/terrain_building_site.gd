extends RefCounted
## Makes a level building site under buildings: The ground is brought to their height and eases out all around, while grass, flowers
## and trees on the footprint disappear. The building itself stays where it is.

const Data := preload("terrain_data.gd")
const EDGE := 0.75 ## The ground stays level and clear this far around the walls.
const BOTTOM := 0.8 ## Only what lies this low belongs to the footprint. Roof overhangs do not count.
const MAX_COUNT := 6.0 ## If a building floats above or sinks into the ground by more than this, something is wrong.
const LOWER := 0.03 ## This puts the ground just below the floor instead of flickering with it.

## Footprint of a building on the grid of the map.
class Slot:
	var height := 0.0
	var region := Rect2i()
	var broad := PackedFloat32Array() ## Distance of each point to the footprint in meters.
	var embankment := 0.0

	func spacing(x: int, z: int) -> float:
		if not region.has_point(Vector2i(x, z)):
			return INF
		return broad[(z - region.position.y) * region.size.x + x - region.position.x]


## Flattens the ground under all buildings standing on this terrain. Returns { previous, following, region, layers_mask, amount, hint },
## "amount" is 0 if there was nothing to do here.
static func fit_to_ground(terrain: TerrainWorld, building: Array[Node3D]) -> Dictionary:
	var d := terrain.data
	var slots: Array[Slot] = []
	var hints := PackedStringArray()
	for g in building:
		var slot := _base_patch(terrain, g)
		if slot == null:
			continue
		var dist := _distance_to_ground(d, slot)
		if absf(dist) > MAX_COUNT:
			hints.append("%s is %d m %s the ground and was skipped. Place it on the ground first." % [g.name, roundi(absf(dist)), "above" if dist > 0.0 else "below"])
			continue
		slots.append(slot)
	if slots.is_empty():
		return { amount = 0, hint = " ".join(hints) }
	var region := Rect2i()
	for p in slots:
		var r := p.region.intersection(d.everything())
		region = region.merge(r) if region.has_area() else r
	var layers_mask := Data.Layer.HEIGHT | Data.Layer.GRASS | Data.Layer.OBJECTS | Data.Layer.FOLIAGE
	var previous := d.read(region, layers_mask)
	var n := d.points()
	var heights := d.heights.duplicate()
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			# Between two houses the ground blends from one to the other.
			var force := 0.0
			var sum_total := 0.0
			var weights := 0.0
			var nearest := INF
			for p in slots:
				var e := p.spacing(x, z)
				if e >= EDGE + p.embankment:
					continue
				nearest = minf(nearest, e)
				var outside_part := maxf(e - EDGE, 0.0)
				var weight := 1.0 / (outside_part * outside_part + 0.0001)
				sum_total += (p.height - LOWER) * weight
				weights += weight
				force = maxf(force, 1.0 - smoothstep(0.0, p.embankment, outside_part))
			force *= 1.0 - d.road_protection(z * n + x)
			if weights == 0.0:
				continue
			var i := z * n + x
			heights[i] = lerpf(heights[i], sum_total / weights, force)
			if nearest <= EDGE:
				d.ground_b[i * 4 + 3] = 0
				for k in d.foliage.size():
					if d.foliage[k].size() == n * n:
						d.foliage[k][i] = 0
	d.heights = heights
	_clear_objects(d, slots)
	d.modified = true
	return { amount = slots.size(), hint = " ".join(hints), region = region, layers_mask = layers_mask, previous = previous, following = d.read(region, layers_mask) }


## Single trees, bushes and stones on the site. Hedges, fences and walls stay, they often touch the house on purpose.
static func _clear_objects(d: TerrainData, slots: Array[Slot]) -> void:
	for index in d.types.size():
		if d.types[index] == null or d.types[index].kind != TerrainObjectType.Kind.SINGLE:
			continue
		var list := d.objects[index]
		var remains := PackedFloat32Array()
		for i in range(0, list.size(), Data.STEP_SIZE):
			var pos := (Vector2(list[i], list[i + 1]) + Vector2.ONE * d.size * 0.5) / Data.CELL
			if not slots.any(func(p: Slot) -> bool: return p.spacing(roundi(pos.x), roundi(pos.y)) <= EDGE):
				remains.append_array(list.slice(i, i + Data.STEP_SIZE))
		if remains.size() != list.size():
			d.objects[index] = remains


## Average distance to the current ground, positive means it floats. If the site is already level, the embankment is skipped so that
## pressing repeatedly does not wear the surrounding ground down further and further.
static func _distance_to_ground(d: TerrainData, p: Slot) -> float:
	var sum_total := 0.0
	var amount := 0
	var largest_item := 0.0
	for z in range(p.region.position.y, p.region.end.y):
		for x in range(p.region.position.x, p.region.end.x):
			if x >= 0 and z >= 0 and x < d.points() and z < d.points() and p.spacing(x, z) <= EDGE:
				var dist := p.height - d.heights[z * d.points() + x]
				sum_total += dist
				largest_item = maxf(largest_item, absf(dist - LOWER))
				amount += 1
	if largest_item < 0.02:
		p.embankment = 0.001
	return sum_total / amount if amount else INF


static func _base_patch(terrain: TerrainWorld, building: Node3D) -> Slot:
	var about := terrain.global_transform.affine_inverse()
	var patches: Array[PackedVector3Array] = []
	var box := AABB()
	for part: Node in [building] + building.find_children("*", "GeometryInstance3D", true, false):
		var shape := part as GeometryInstance3D
		if shape == null or not shape.is_visible_in_tree() or shape is GPUParticles3D or shape is CPUParticles3D or shape is Label3D or shape.get_parent() is TerrainConnector:
			continue
		var f := _triangles(shape)
		if f.is_empty():
			continue
		f = (about * shape.global_transform) * f
		for p in f:
			if box.size == Vector3.ZERO and patches.is_empty():
				box.position = p
				break
		patches.append(f)
		for p in f:
			box = box.expand(p)
	if patches.is_empty():
		return null
	# Usually the origin is at floor height and the foundation reaches deeper. Otherwise the bottom edge counts.
	var slot := Slot.new()
	var origin_point := (about * building.global_position).y
	var bottom := box.position.y
	slot.height = origin_point if origin_point >= bottom and origin_point <= bottom + minf(box.size.y * 0.35, 2.0) else bottom
	var d := terrain.data
	var borders := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
	if not borders.intersects(Rect2(-Vector2.ONE * d.size * 0.5, Vector2.ONE * d.size)):
		return null
	# The embankment has to reach this far so that you can still walk up it.
	var dist := 0.0
	for x in 5:
		for z in 5:
			var pos := borders.position + borders.size * Vector2(x, z) * 0.25
			if d.is_on_map(pos):
				dist = maxf(dist, absf(d.height_at(pos) - slot.height))
	slot.embankment = clampf(dist * 2.5, 1.5, 12.0)
	var half := Vector2.ONE * d.size * 0.5
	var range_m := EDGE + slot.embankment + Data.CELL
	var of := Vector2i(((borders.position + half) / Data.CELL - Vector2.ONE * range_m / Data.CELL).floor())
	var until := Vector2i(((borders.end + half) / Data.CELL + Vector2.ONE * range_m / Data.CELL).ceil())
	slot.region = Rect2i(of, until - of + Vector2i.ONE)
	if slot.region.get_area() > 4000000:
		return null
	_measure_spacing(slot, patches, half)
	return slot


## All triangles in local coordinates, three points each.
static func _triangles(shape: GeometryInstance3D) -> PackedVector3Array:
	if shape is MeshInstance3D:
		return (shape as MeshInstance3D).mesh.get_faces() if (shape as MeshInstance3D).mesh else PackedVector3Array()
	if shape is CSGShape3D:
		var meshes := (shape as CSGShape3D).get_meshes() # Only the topmost shape of a group returns anything.
		return (meshes[1] as Mesh).get_faces() if meshes.size() > 1 and meshes[1] else PackedVector3Array()
	var k := shape.get_aabb()
	if k.size == Vector3.ZERO:
		return PackedVector3Array()
	var a := k.position
	var b := a + Vector3(k.size.x, 0, 0)
	var c := a + Vector3(k.size.x, 0, k.size.z)
	var e := a + Vector3(0, 0, k.size.z)
	return PackedVector3Array([a, b, c, a, c, e])


static func _measure_spacing(slot: Slot, patches: Array[PackedVector3Array], half: Vector2) -> void:
	var r := slot.region
	var b := r.size.x
	var occupied := PackedByteArray()
	occupied.resize(r.get_area())
	var boundary := slot.height + BOTTOM
	for f in patches:
		for i in range(0, f.size(), 3):
			if minf(f[i].y, minf(f[i + 1].y, f[i + 2].y)) > boundary:
				continue
			var p := PackedVector2Array()
			for k in 3:
				p.append((Vector2(f[i + k].x, f[i + k].z) + half) / Data.CELL - Vector2(r.position))
			var small := p[0].min(p[1]).min(p[2])
			var big := p[0].max(p[1]).max(p[2])
			for z in range(maxi(floori(small.y - 0.5), 0), mini(ceili(big.y + 0.5), r.size.y - 1) + 1):
				for x in range(maxi(floori(small.x - 0.5), 0), mini(ceili(big.x + 0.5), b - 1) + 1):
					if occupied[z * b + x]:
						continue
					# Seen from above, walls are only lines, so being close to a side counts too.
					var pos := Vector2(x, z)
					var inside := Geometry2D.point_is_inside_triangle(pos, p[0], p[1], p[2])
					for k in 3:
						inside = inside or Geometry2D.get_closest_point_to_segment(pos, p[k], p[(k + 1) % 3]).distance_squared_to(pos) < 0.36
					if inside:
						occupied[z * b + x] = 1
	# Houses without a floor consist only of walls. Whatever cannot be reached from outside belongs to them too.
	var outside := PackedByteArray()
	outside.resize(occupied.size())
	var open := PackedInt32Array([0])
	outside[0] = 1
	while open:
		var i := open[-1]
		open.remove_at(open.size() - 1)
		var x := i % b
		for k: int in [i - 1 if x > 0 else -1, i + 1 if x < b - 1 else -1, i - b, i + b]:
			if k >= 0 and k < occupied.size() and not outside[k] and not occupied[k]:
				outside[k] = 1
				open.append(k)
	slot.broad.resize(occupied.size())
	for i in occupied.size():
		slot.broad[i] = 1000.0 if outside[i] else 0.0
	# Distance in two passes, forward and back.
	const STRAIGHT := Data.CELL
	const SLANTED := Data.CELL * 1.4142
	var w := slot.broad
	for i in w.size():
		var x := i % b
		if x > 0: w[i] = minf(w[i], w[i - 1] + STRAIGHT)
		if i >= b:
			w[i] = minf(w[i], w[i - b] + STRAIGHT)
			if x > 0: w[i] = minf(w[i], w[i - b - 1] + SLANTED)
			if x < b - 1: w[i] = minf(w[i], w[i - b + 1] + SLANTED)
	for i in range(w.size() - 1, -1, -1):
		var x := i % b
		if x < b - 1: w[i] = minf(w[i], w[i + 1] + STRAIGHT)
		if i < w.size() - b:
			w[i] = minf(w[i], w[i + b] + STRAIGHT)
			if x < b - 1: w[i] = minf(w[i], w[i + b + 1] + SLANTED)
			if x > 0: w[i] = minf(w[i], w[i + b - 1] + SLANTED)
	slot.broad = w
