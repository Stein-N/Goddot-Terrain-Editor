@tool
extends OccluderInstance3D
## Invisible obstacle for Godot's occlusion culling: Whatever lies completely behind a hill is not drawn.
## It lies on or below the ground everywhere. So it tends to hide slightly too little, but never anything visible.

const CELLS := 4 ## A field combines this many grid cells in each direction, which is 2 m.
const AIR := 0.05 ## It lies at least this far below the ground, in meters.
const WORTHWHILE_FROM := 2.0 ## On flatter maps the ground does not hide anything.

var _deepest := PackedFloat32Array() ## For each field the lowest point of the ground.


## Rebuilds the obstacle, after a change only with the fields in this area.
func build(data: TerrainData, region := Rect2i()) -> void:
	var n := data.points()
	var per := (n - 1) / CELLS
	if _deepest.size() != per * per or not region.has_area():
		_deepest.resize(per * per)
		region = Rect2i(0, 0, n, n)
	# Points on the border belong to both fields.
	var of := ((region.position - Vector2i.ONE) / CELLS).clampi(0, per - 1)
	var until := (region.end / CELLS).clampi(0, per - 1)
	var h := data.heights
	for fz in range(of.y, until.y + 1):
		for fx in range(of.x, until.x + 1):
			var deep := INF
			for z in range(fz * CELLS, (fz + 1) * CELLS + 1):
				for i in range(z * n + fx * CELLS, z * n + (fx + 1) * CELLS + 1):
					if h[i] < deep:
						deep = h[i]
			_deepest[fz * per + fx] = deep
	var full_deep := INF
	var full_high := -INF
	for t in _deepest:
		full_deep = minf(full_deep, t)
		full_high = maxf(full_high, t)
	if full_high - full_deep < WORTHWHILE_FROM:
		occluder = null
		return
	# Each corner lies as low as the lowest field next to it. This keeps the surface in between below the ground everywhere.
	var width := CELLS * TerrainData.CELL
	var half := data.size * 0.5
	var corners := PackedVector3Array()
	var triangles := PackedInt32Array()
	for z in per + 1:
		for x in per + 1:
			var x0 := maxi(x - 1, 0)
			var x1 := mini(x, per - 1)
			var z0 := maxi(z - 1, 0) * per
			var z1 := mini(z, per - 1) * per
			var deep := minf(minf(_deepest[z0 + x0], _deepest[z0 + x1]), minf(_deepest[z1 + x0], _deepest[z1 + x1]))
			corners.append(Vector3(x * width - half, deep - AIR, z * width - half))
			if x < per and z < per:
				var i := z * (per + 1) + x
				triangles.append_array(PackedInt32Array([i, i + 1, i + per + 1, i + 1, i + per + 2, i + per + 1]))
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(corners, triangles)
	occluder = shape
