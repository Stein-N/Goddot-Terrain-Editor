extends "res://tests/test_terrain.gd"
## Checks ready-made grass models for the grass brush: painting, undo, drawing, map borders, tablet and the included ones.
## Usage: godot --headless --path . --script res://tests/test_grass_models.gd

const Lines := preload("res://addons/terrain_editor/terrain_lines.gd")
const Borders := preload("res://addons/terrain_editor/terrain_borders.gd")
const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const Preview := preload("res://addons/terrain_editor/terrain_preview.gd")
const Template := preload("res://addons/terrain_editor/terrain_template.gd")

var _wheat: TerrainGrassType
var _reeds: TerrainGrassType


func _run() -> void:
	_wheat = load(TerrainGrassType.BUNDLED_GRASS + "/3_wheat.tres")
	_reeds = load(TerrainGrassType.BUNDLED_GRASS + "/4_reeds.tres")
	_check_bundled_items()
	_check_paint()
	_check_draw()
	_check_map()
	_check_grass_borders()
	_check_package()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _grass(d: TerrainData, pos: Vector2, type: TerrainGrassType, high := 0.75, density := 4.0, percent := 100.0, radius := 3.0, way := false) -> Dictionary:
	var p := Brush.new()
	p.active_tool = Brush.Tool.GRASS
	p.radius = radius
	p.reverse = way
	p.grass_type = type
	if type:
		p.grass_blades = 1.0
		p.grass_height = high
		p.grass_tuft = density
		p.grass_width = percent / 10.0
	p.begin(d, pos)
	p.dab(pos, 0.03)
	return p.finish()


func _type_at(d: TerrainData, pos: Vector2) -> TerrainGrassType:
	return d.grass_type_at(d._nearest_point(pos)) if d.grass_at(pos) else null


func _check_bundled_items() -> void:
	print("Included models")
	var all := Package.load_types(TerrainGrassType.BUNDLED_GRASS, "res://does_not_exist", TerrainGrassType)
	_check(all.size() == 6, "%d in total: %s" % [all.size(), ", ".join(all.map(func(g: TerrainGrassType) -> String: return g.name))])
	for g: TerrainGrassType in all:
		var triangles := 0
		var deep := 0.0
		for scene in g.models:
			var v := Template.new(scene)
			triangles = maxi(triangles, v.triangles())
			deep = maxf(deep, absf(v.bounds.position.y))
		var image := Preview.image_of(g)
		_check(triangles > 0 and triangles <= 200 and deep < 0.02 and g.custom_height() > 0.2 and image != null, "%s: %d triangles, %.2f m high, with preview image" % [g.name, triangles, g.custom_height()])


func _check_paint() -> void:
	print("Painting")
	var d := TerrainData.create_new(64)
	_grass(d, Vector2(-20, 0), null)
	_check(d.grass_kind.is_empty() and d.grass_types.is_empty(), "Blades alone cost no memory")
	var stroke := _grass(d, Vector2(-10, 0), _wheat, 0.95, 8.0)
	_grass(d, Vector2(0, 0), _reeds, 1.8, 3.0, 150.0)
	_check(_type_at(d, Vector2(-20, 0)) == null and _type_at(d, Vector2(-10, 0)) == _wheat and _type_at(d, Vector2(0, 0)) == _reeds, "Blades, wheat and reeds side by side")
	_check(d.grass_at(Vector2(-20, 0)) and is_equal_approx(d.grass_height_at(Vector2(-20, 0)), 0.75) and absf(d.grass_height_at(Vector2(0, 0)) - 1.8) < 0.02, "Each keeps its height")
	var kind := d.grass_kind.duplicate()
	var last_item := _grass(d, Vector2(-10, 0), _reeds, 1.2, 3.0)
	_check(_type_at(d, Vector2(-10, 0)) == _reeds, "Painting over swaps the model")
	d.write(last_item.previous)
	_check(d.grass_kind == kind and _type_at(d, Vector2(-10, 0)) == _wheat, "Undo")
	d.write(last_item.following)
	_check(_type_at(d, Vector2(-10, 0)) == _reeds, "Redo")
	_grass(d, Vector2(-10, 0), null)
	_check(_type_at(d, Vector2(-10, 0)) == null and d.grass_at(Vector2(-10, 0)), "Blades replace a model")
	_grass(d, Vector2(0, 0), _reeds, 1.0, 3.0, 100.0, 5.0, true)
	_check(not d.grass_at(Vector2(0, 0)), "Removing")
	d = TerrainData.create_new(64)
	stroke = _grass(d, Vector2(-10, 0), _wheat)
	d.write(stroke.previous)
	_check(d.grass_types.is_empty() and not d.grass_at(Vector2(-10, 0)), "The first stroke can be undone completely")


func _tuft(t: TerrainWorld) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for g in t._grass:
		for m: MultiMeshInstance3D in g.get_children():
			if m.is_queued_for_deletion():
				continue
			var b := m.multimesh.buffer
			for k in range(0, b.size(), 12):
				out.append(Transform3D(Basis(Vector3(b[k], b[k + 4], b[k + 8]), Vector3(b[k + 1], b[k + 5], b[k + 9]), Vector3(b[k + 2], b[k + 6], b[k + 10])), Vector3(b[k + 3], b[k + 7], b[k + 11])))
	return out


func _check_draw() -> void:
	print("Drawing")
	var d := TerrainData.create_new(64)
	var stroke := _grass(d, Vector2(5, 5), _wheat, 2.0 * _wheat.custom_height(), 6.0, 50.0, 4.0)
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var all := _tuft(t)
	var patch_area := 0
	for i in d.heights.size():
		patch_area += int(d.ground_b[i * 4 + 3] > 127)
	var per_meter := all.size() / (patch_area * 0.25)
	_check(absf(per_meter - 6.0) < 0.6, "%.1f tufts per square meter" % per_meter)
	var high := 0.0
	var wide := 0.0
	var broad := 0.0
	for a in all:
		high += a.basis.y.length() / all.size()
		wide += a.basis.x.length() / all.size()
		broad = maxf(broad, Vector2(a.origin.x - 5, a.origin.z - 5).length())
	_check(absf(high - 2.0) < 0.06 and absf(wide - 1.0) < 0.05, "Twice as high, half as wide in proportion (%.2f, %.2f)" % [high, wide])
	_check(broad < 5.0 and t._grass.all(func(g: MultiMeshInstance3D) -> bool: return g.multimesh == null), "Only where it was painted, and without blades in between")
	_check(t.is_tall_grass(Vector3(5, 0, 5)) and absf(t.grass_height_at(Vector3(5, 0, 5)) - 2.0 * _wheat.custom_height()) < 0.02, "In the game it counts as tall grass")
	t.grass_view_distance = 30.0
	var remote := true
	for g in t._grass:
		for m: MultiMeshInstance3D in g.get_children():
			remote = remote and is_equal_approx(m.visibility_range_end, 30.0 + t.grid_size * 0.75)
	_check(remote, "The view distance of the grass applies here too")
	t.apply_state(stroke.previous)
	_check(_tuft(t).is_empty(), "After undoing it is gone")
	t.free()


func _check_map() -> void:
	print("Map")
	var d := TerrainData.create_new(64)
	_grass(d, Vector2(-10, 0), _wheat, 0.95)
	# Drawing, changing and undoing a road beside it must not touch the grass.
	var p := Brush.new()
	p.active_tool = Brush.Tool.ROAD
	p.radius = 1.5
	p.ground = TerrainData.Ground.DIRT
	p.begin(d, Vector2(-10, 8))
	p.line(PackedVector2Array([Vector2(-20, 8), Vector2(20, 8)]))
	p.finish()
	var e := Lines.change(d, 0, Lines.modified(d.lines[0], PackedVector2Array([Vector2(-20, 12), Vector2(20, 12)]), {}))
	d.write(e.previous)
	_check(_type_at(d, Vector2(-10, 0)) == _wheat and d.grass_types.size() == 1, "Lines and their undo leave the model in place")
	d.write(d.in_size(128))
	_check(d.size == 128 and _type_at(d, Vector2(-10, 0)) == _wheat, "A larger map keeps it in its place")
	var file := "user://test_grass.res"
	ResourceSaver.save(d, file)
	var create_new := ResourceLoader.load(file, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainData
	_check(create_new.is_valid() and _type_at(create_new, Vector2(-10, 0)) == _wheat, "Saving and loading")
	DirAccess.remove_absolute(file)


func _check_grass_borders() -> void:
	print("Map borders")
	var a := TerrainData.create_new(64)
	var b := TerrainData.create_new(64)
	_grass(b, Vector2(-30, 5), null) # The other model first, so that the numbers differ.
	_grass(b, Vector2(0, 0), _reeds, 1.5)
	_grass(a, Vector2(31, 0), _wheat, 0.95, 6.0, 100.0, 4.0)
	var g := Borders.new([a, b] as Array[TerrainData], [Vector3.ZERO, Vector3(64, 0, 0)] as Array[Vector3])
	g.match_borders(8.0, PackedInt32Array([0]))
	_check(g.open_items() == 0 and _type_at(b, Vector2(-32, 0)) == _wheat and absf(b.grass_height_at(Vector2(-32, 0)) - 0.95) < 0.02, "At the edge both have the same model")
	_check(_type_at(b, Vector2(0, 0)) == _reeds, "Further in the other one stays")
	var c := TerrainData.create_new(64)
	c.connect_side(TerrainData.MapSide.WEST, a, 8.0)
	_check(_type_at(c, Vector2(-32, 0)) == _wheat and absf(c.grass_height_at(Vector2(-31, 0)) - 0.95) < 0.02, "Also when connecting a new map")


func _check_package() -> void:
	print("Journey to the tablet and back")
	var d := TerrainData.create_new(64)
	_grass(d, Vector2(-10, 0), _wheat)
	var is_custom := TerrainGrassType.new()
	is_custom.name = "OwnItem"
	is_custom.models.assign([load("res://addons/terrain_editor/models/grass_dry_1.tscn")])
	_grass(d, Vector2(10, 0), is_custom, 0.6)
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var p := Package.unpack(Package.pack([{ terrain = t, name = "a", map = "k", pos = Vector3.ZERO }] as Array[Dictionary]))
	var over_there: TerrainData = p.maps[0].data if p.error == "" else null
	_check(over_there != null and _type_at(over_there, Vector2(-10, 0)) == _wheat and _type_at(over_there, Vector2(10, 0)).name == "OwnItem" and p.grass_types.size() == 7, "Included and custom ones arrive %s" % p.error)
	var back := Package._build_map(bytes_to_var(var_to_bytes(Package._read_map(over_there))), Package.all_types([d] as Array[TerrainData]))
	_check(back.error == "" and _type_at(back.data, Vector2(10, 0)) == is_custom and back.data.grass_kind == d.grass_kind, "And back again")
	t.free()
