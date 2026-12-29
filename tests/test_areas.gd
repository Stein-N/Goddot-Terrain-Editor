extends "res://tests/test_terrain.gd"
## Checks painted areas: towns, routes and events including signals and music.
## Usage: godot --headless --fixed-fps 60 --path . --script res://tests/test_areas.gd

const Kind := TerrainArea.Kind

var _reported := []


func _run() -> void:
	_check_paint()
	_check_delete()
	_check_save_areas()
	_check_display()
	await _check_signals()
	await _check_events()
	await _check_two_maps()
	await _check_music()
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _area(name_: String, kind := Kind.TOWN) -> TerrainArea:
	var g := TerrainArea.new()
	g.name = name_
	g.kind = kind
	return g


func _sound() -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	var still_items := PackedByteArray()
	still_items.resize(8000)
	s.data = still_items
	s.mix_rate = 8000
	return s


func _assign(d: TerrainData, g: TerrainArea, pos: Vector2, radius: float, way := false) -> Dictionary:
	var p := _brush(W.AREA, radius)
	p.area = g
	p.reverse = way
	return _paint(p, d, [pos])


func _names(list: Array[TerrainArea]) -> Array:
	return list.map(func(g: TerrainArea) -> String: return g.name)


func _bits(d: TerrainData, x: float, z: float) -> int:
	return d.area_bits(Vector2(x, z))


func _check_paint() -> void:
	print("Painting")
	var d := TerrainData.create_new(64)
	var town := _area("Town")
	var watch := _area("Watch", Kind.EVENT)
	var first_index := _assign(d, town, Vector2.ZERO, 10.0)
	var second_index := _assign(d, watch, Vector2(5, 0), 3.0)
	_check(_bits(d, 0, 0) == 1 and _bits(d, 5, 0) == 3 and _bits(d, 20, 0) == 0, "An event lies in the town without cutting a fetch into it")
	d.write(second_index.previous)
	_check(_bits(d, 5, 0) == 1 and d.area_types == [town], "Undo")
	d.write(second_index.following)
	_check(_bits(d, 5, 0) == 3 and d.area_types == [town, watch], "Redo")
	_assign(d, town, Vector2(5, 0), 2.0, true)
	_check(_bits(d, 5, 0) == 2 and _bits(d, 0, 0) == 1, "Erasing only removes the selected one")
	d.write(d.in_size(128))
	_check(d.is_valid() and _bits(d, 5, 0) == 2 and _bits(d, 0, 0) == 1 and _bits(d, 50, 50) == 0, "Resizing the map keeps them")
	d = TerrainData.create_new(64)
	d.write(_assign(d, town, Vector2.ZERO, 10.0).previous)
	_check(_bits(d, 0, 0) == 0 and d.area_types.is_empty() and d.is_valid() and not first_index.is_empty(), "The very first stroke can be undone")
	_check(_assign(d, _area("Never painted"), Vector2.ZERO, 5.0, true).is_empty(), "Erasing without a painted area changes nothing")
	for i in 40:
		_assign(d, _area("G%d" % i), Vector2.ZERO, 2.0)
	_check(d.area_types.size() == TerrainData.AREA_MAX and _bits(d, 0, 0) == (1 << 31) - 1, "31 can overlap, after that it stops")


func _check_delete() -> void:
	print("Deleting")
	var d := TerrainData.create_new(64)
	var all: Array[TerrainArea] = []
	for i in TerrainData.AREA_MAX:
		all.append(_area("G%d" % i))
		_assign(d, all[i], Vector2(-20 + (i % 3) * 20, 0), 6.0)
	var previous := d.read(d.everything(), TerrainData.Layer.AREAS)
	var t := TerrainWorld.new()
	t.data = d
	root.add_child(t)
	var before := [_names(t.areas_at(Vector3(-20, 0, 0))), _names(t.areas_at(Vector3.ZERO)), _names(t.areas_at(Vector3(20, 0, 0)))]
	for way: int in [0, 13, 30]:
		d.write(d.without_area(all[way]))
	var good := true
	for i in 3:
		before[i] = before[i].filter(func(n: String) -> bool: return n not in ["G0", "G13", "G30"])
		good = good and _names(t.areas_at(Vector3(-20 + i * 20, 0, 0))) == before[i]
	_check(good and d.is_valid() and d.area_types.size() == 28, "First, middle and last deleted, all others stay where they are")
	d.write(previous)
	_check(d.area_types == all and t.areas_at(Vector3(20, 0, 0)).size() == 10, "Undo")
	for g in all:
		d.write(d.without_area(g))
	_check(d.areas.is_empty() and d.area_types.is_empty() and d.is_valid(), "After the last one nothing is left")
	t.free()


func _check_save_areas() -> void:
	print("Saving")
	var d := TerrainData.create_new(64)
	var g := _area("Hafen")
	g.music = _sound()
	g.properties = { "step_height": 12 }
	_assign(d, g, Vector2(3, 4), 5.0)
	var path := "user://test_areas.res"
	ResourceSaver.save(d, path, ResourceSaver.FLAG_COMPRESS)
	var create_new := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainData
	_check(create_new.areas == d.areas and create_new.area_types[0].name == "Hafen" and create_new.area_types[0].properties.step_height == 12 and create_new.area_types[0].music != null, "Area, music and properties come back")
	DirAccess.remove_absolute(path)
	var old := load("res://example/example_map.res") as TerrainData
	_check(old.is_valid() and old.area_bits(Vector2.ZERO) == 0, "Maps from version 1.0.0 still load")


func _check_display() -> void:
	print("Display in the editor")
	var t := TerrainWorld.new()
	t.data = TerrainData.create_new(64)
	root.add_child(t)
	var a := _area("A")
	var b := _area("B")
	a.color = Color.RED
	t.show_areas(a)
	var stroke := _assign(t.data, a, Vector2.ZERO, 8.0)
	t.preview(stroke.following.region, TerrainData.Layer.AREAS)
	var colors: PackedColorArray = t._material.get_shader_parameter(&"zone_colors")
	var center := (64 * 129 + 64) * 2
	_check(colors[1] == Color.RED and t._area_image[center] == 1 and t._area_image[center + 1] == 0, "A new area is colored from the first dab on")
	stroke = _assign(t.data, b, Vector2(2, 0), 4.0)
	t.preview(stroke.following.region, TerrainData.Layer.AREAS)
	_check(t._area_image[center] == 1 and t._area_image[center + 1] == 2, "The selected one is on top, the other below")
	var part := t._area_image.duplicate()
	t.show_areas(a)
	_check(part == t._area_image, "Partly redrawn equals fully redrawn")
	t.show_areas(b)
	_check(t._area_image[center] == 2 and t._area_image[center + 1] == 1, "After switching, the other one is on top")
	t.apply_state(stroke.previous)
	_check(t._area_image[center] == 1 and t._area_image[center + 1] == 0, "Undo updates the display")
	t.show_zones(true)
	_check(t._area_image.is_empty() and t._area_top == -1, "Spawn zones replace the display")
	t.free()
	var big := TerrainWorld.new()
	big.data = TerrainData.create_new(256)
	root.add_child(big)
	_assign(big.data, a, Vector2.ZERO, 30.0)
	big.show_areas(a)
	var start := Time.get_ticks_usec()
	big.show_areas(a)
	print("  Showing a whole map of 256 m: %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	start = Time.get_ticks_usec()
	for i in 10:
		var s := _brush(W.AREA, 10.0)
		s.area = a
		s.begin(big.data, Vector2.ZERO)
		big.preview(s.dab(Vector2(i, 0)), TerrainData.Layer.AREAS)
	print("  Brush 20 m, per dab: %.1f ms" % ((Time.get_ticks_usec() - start) / 10000.0))
	big.free()


func _listen(t: TerrainWorld) -> void:
	t.area_entered.connect(func(g: TerrainArea) -> void: _reported.append("+" + g.name))
	t.area_exited.connect(func(g: TerrainArea) -> void: _reported.append("-" + g.name))
	t.area_event.connect(func(e: StringName, g: TerrainArea) -> void: _reported.append("!%s@%s" % [e, g.name]))


func _go(character: Node3D, x: float, z := 0.0) -> Array:
	_reported.clear()
	character.global_position = Vector3(x, 0, z)
	await physics_frame
	await physics_frame
	return _reported.duplicate()


func _new_world(d: TerrainData, character: Node3D, pos := Vector3.ZERO) -> TerrainWorld:
	var t := TerrainWorld.new()
	t.data = d
	t.player = character
	t.position = pos
	return t


func _check_signals() -> void:
	print("Signals")
	var d := TerrainData.create_new(64)
	var town := _area("Town")
	var market := _area("Market", Kind.OTHER)
	_assign(d, town, Vector2.ZERO, 10.0)
	_assign(d, market, Vector2(6, 0), 3.0)
	var character := Node3D.new()
	root.add_child(character)
	var t := _new_world(d, character)
	_listen(t)
	root.add_child(t)
	await process_frame
	var here := await _go(character, 0.0)
	_check(t.areas_here() == [town], "Whoever is already inside at the start is in")
	here = await _go(character, 6.0)
	_check(here == ["+Market"] and t.areas_here() == [town, market] and t.area_at(character.global_position) == market, "Into the market without leaving the town")
	town.rank = 1
	_check(t.area_at(character.global_position) == town, "The rank decides which one is the most important")
	town.rank = 0
	here = await _go(character, 0.0)
	_check(here == ["-Market"], "And out again")
	_reported.clear()
	for i in 20:
		character.global_position.x = -10.0 + (0.3 if i % 2 else -0.3)
		await physics_frame
	_check(_reported.is_empty(), "Nothing flickers on the border")
	here = await _go(character, 25.0)
	_check(here == ["-Town"] and t.area_at(character.global_position) == null, "Outside")
	here = await _go(character, -200.0)
	_check(here.is_empty(), "Nothing happens beside the map")
	here = await _go(character, 0.0)
	root.remove_child(t)
	for i in 3:
		await physics_frame
	root.add_child(t)
	await process_frame
	here = await _go(character, 0.0)
	_check(t.areas_here() == [town], "A map that was removed from the tree reports again afterwards")
	character.free()
	await physics_frame
	await physics_frame
	_check(t.areas_here().is_empty(), "If the character disappears, it is nowhere anymore")
	t.free()


func _check_events() -> void:
	print("Events")
	var d := TerrainData.create_new(64)
	var always := _area("Tor", Kind.EVENT)
	always.event = &"tor"
	var once := _area("Watch", Kind.EVENT)
	once.event = &"watch"
	once.only_once = true
	_assign(d, always, Vector2(-10, 0), 3.0)
	_assign(d, once, Vector2(10, 0), 3.0)
	var character := Node3D.new()
	root.add_child(character)
	var t := _new_world(d, character)
	_listen(t)
	root.add_child(t)
	await process_frame
	await _go(character, 0.0)
	var first := await _go(character, -10.0)
	await _go(character, 0.0)
	_check(first == ["+Tor", "!tor@Tor"] and await _go(character, -10.0) == first, "Triggers every time")
	await _go(character, 0.0)
	first = await _go(character, 10.0)
	await _go(character, 0.0)
	_check(first == ["+Watch", "!watch@Watch"] and await _go(character, 10.0) == ["+Watch"], "One-time only the first time")
	_check(TerrainWorld.finished_events == [&"watch"], "Is ready for saving")
	TerrainWorld.finished_events.clear()
	await _go(character, 0.0)
	_check(await _go(character, 10.0) == ["+Watch", "!watch@Watch"], "New save game, new event")
	TerrainWorld.finished_events.clear()
	t.free()
	character.free()


func _check_two_maps() -> void:
	print("Two maps")
	var route := _area("Route", Kind.ROUTE)
	var left := TerrainData.create_new(64)
	var right := TerrainData.create_new(64)
	_assign(left, route, Vector2(32, 0), 8.0)
	_assign(right, route, Vector2(-32, 0), 8.0)
	var character := Node3D.new()
	root.add_child(character)
	character.global_position = Vector3(20, 0, 0)
	for order: Array in [[left, 0.0, right, 64.0], [right, 64.0, left, 0.0]]:
		var a := _new_world(order[0], character, Vector3(order[1], 0, 0))
		var b := _new_world(order[2], character, Vector3(order[3], 0, 0))
		for t: TerrainWorld in [a, b]:
			_listen(t)
			root.add_child(t)
		await process_frame
		await _go(character, 10.0)
		_reported.clear()
		for i in 81:
			character.global_position = Vector3(20 + i * 0.3, 0, 0)
			await physics_frame
		await physics_frame
		_check(_reported == ["+Route", "-Route"], "Across the map border it stays one route %s" % [_reported])
		a.free()
		b.free()
	character.free()


func _running(k: Node) -> Dictionary:
	var out := {}
	for music: AudioStream in k._player:
		out[music] = snappedf(k._player[music][1], 0.01)
	return out


func _check_music() -> void:
	print("Music")
	var town := _area("Town")
	town.music = _sound()
	town.crossfade = 0.5
	var loading := _area("Loading")
	loading.music = _sound()
	loading.crossfade = 0.5
	var mute := _area("Slot")
	var d := TerrainData.create_new(64)
	_assign(d, town, Vector2.ZERO, 12.0)
	_assign(d, loading, Vector2(8, 0), 3.0)
	_assign(d, mute, Vector2(-8, 0), 3.0)
	var character := Node3D.new()
	root.add_child(character)
	character.global_position = Vector3(25, 0, 0)
	var t := _new_world(d, character)
	t.base_music = _sound()
	root.add_child(t)
	await create_timer(3.0).timeout
	var k: Node = root.get_node("TerrainAreas")
	_check(_running(k) == { t.base_music: 1.0 }, "Outside, the base music plays")
	await _go(character, 0.0)
	await create_timer(0.2).timeout
	var centers := _running(k)
	_check(centers.size() == 2 and centers[town.music] > 0.2 and centers[town.music] < 0.8 and absf(centers[town.music] + centers[t.base_music] - 1.0) < 0.05, "In the town both crossfade")
	await create_timer(0.7).timeout
	_check(_running(k) == { town.music: 1.0 }, "After that only the town plays")
	var player: AudioStreamPlayer = k._player[town.music][0]
	await _go(character, -8.0)
	await create_timer(1.0).timeout
	_check(_running(k) == { town.music: 1.0 } and player.playing, "An area without music lets it keep playing, even without a loop in the file")
	await _go(character, 8.0)
	await create_timer(1.0).timeout
	_check(_running(k) == { loading.music: 1.0 }, "With equal rank the last one entered wins")
	town.rank = 1
	await create_timer(1.0).timeout
	_check(_running(k) == { town.music: 1.0 }, "Otherwise the higher rank")
	town.volume = -12.0
	await create_timer(0.1).timeout
	_check(is_equal_approx(k._player[town.music][0].volume_db, -12.0), "Volume")
	t.area_music = false
	await create_timer(1.0).timeout
	_check(_running(k).is_empty(), "Switch off for a battle")
	t.area_music = true
	await create_timer(1.0).timeout
	# Scene change: the new map has the same music.
	player = k._player[town.music][0]
	t.free()
	await physics_frame
	await physics_frame
	var second_item := _new_world(d, character)
	character.global_position = Vector3.ZERO
	root.add_child(second_item)
	await create_timer(1.0).timeout
	_check(is_instance_valid(player) and _running(k) == { town.music: 1.0 } and k._player[town.music][0] == player, "After a scene change the same music continues without restarting")
	second_item.free()
	character.free()
	await create_timer(1.5).timeout
	_check(not is_instance_valid(k) and root.find_children("*", "AudioStreamPlayer", true, false).is_empty(), "Without a map it fades out and cleans up")
