extends Node
## Tracks which areas the character is in during the game and cross-fades their music.
##
## There is only one of these for all maps. This way, a town spanning two connected maps counts as one,
## and the music keeps playing across the border and even across a scene change.

const EDGE := 0.75 ## An area only counts as left this far outside it. Otherwise it flickers when you stand on the border.

static var _singleton: Node

var active := {} ## TerrainArea -> map on which it was last found. In the order of entering.

var _player := {} ## AudioStream -> [AudioStreamPlayer, share 0 to 1, volume in dB]
var _music: AudioStream
var _fade := 2.0


## Makes sure that it exists. Every map calls this in the game.
static func make_available(map: TerrainWorld) -> void:
	if not is_instance_valid(_singleton) or _singleton.is_queued_for_deletion():
		_singleton = new()
		_singleton.name = "TerrainAreas"
		# Music should keep playing even while the game is paused in a menu.
		_singleton.process_mode = Node.PROCESS_MODE_ALWAYS
		map.get_tree().root.add_child.call_deferred(_singleton)


## The areas the character is currently in.
static func here() -> Array[TerrainArea]:
	var out: Array[TerrainArea] = []
	if is_instance_valid(_singleton):
		out.assign(_singleton.active.keys())
	return out


func _physics_process(_delta: float) -> void:
	var maps := get_tree().get_nodes_in_group(&"terrain_world")
	if maps.is_empty():
		active.clear()
		_music = null
		if _player.is_empty():
			queue_free()
		return
	_search(maps)
	if is_inside_tree(): # A signal may have changed the scene.
		_choose_music(get_tree().get_nodes_in_group(&"terrain_world"))


func _search(maps: Array[Node]) -> void:
	var now := {}
	for map: TerrainWorld in maps:
		if map.data == null or map.data.areas.is_empty() or not is_instance_valid(map.player) or not map.player.is_inside_tree():
			continue
		var pos := map._local(map.player.global_position)
		var exact := map.data.area_bits(pos)
		var near := exact
		if active:
			for dist: Vector2 in [Vector2(EDGE, 0), Vector2(-EDGE, 0), Vector2(0, EDGE), Vector2(0, -EDGE)]:
				near |= map.data.area_bits(pos + dist)
		if near == 0:
			continue
		for i in map.data.area_types.size():
			var g := map.data.area_types[i]
			if g and (exact & (1 << i) or (near & (1 << i) and active.has(g))):
				now[g] = map
	for g: TerrainArea in active.keys():
		if now.has(g):
			continue
		var map: Variant = active[g]
		active.erase(g)
		if is_instance_valid(map):
			(map as TerrainWorld).area_exited.emit(g)
	for g: TerrainArea in now:
		var create_new := not active.has(g)
		var map: Variant = now[g]
		active[g] = map
		if not create_new or not is_instance_valid(map):
			continue
		(map as TerrainWorld).area_entered.emit(g)
		if g.event and is_instance_valid(map) and not (g.only_once and TerrainWorld.finished_events.has(g.event)):
			if g.only_once:
				TerrainWorld.finished_events.append(g.event)
			(map as TerrainWorld).area_event.emit(g.event, g)


func _choose_music(maps: Array[Node]) -> void:
	var best_match: TerrainArea
	var map: TerrainWorld
	for g: TerrainArea in active:
		if g.music and is_instance_valid(active[g]) and active[g].area_music and (best_match == null or g.rank >= best_match.rank):
			best_match = g
			map = active[g]
	if best_match:
		_play(best_match.music, best_match.volume, best_match.crossfade, map.music_bus)
		return
	# No area with music: the background music of the map the character is on, otherwise that of any map.
	for k: TerrainWorld in maps:
		if k.area_music and k.base_music and (map == null or (is_instance_valid(k.player) and k.player.is_inside_tree() and k.is_on_map(k.player.global_position))):
			map = k
	if map:
		_play(map.base_music, map.base_music_volume, _fade, map.music_bus)
	else:
		_music = null


func _play(music: AudioStream, db: float, fade: float, bus: StringName) -> void:
	_music = music
	_fade = fade
	if not _player.has(music):
		var p := AudioStreamPlayer.new()
		p.stream = music
		p.volume_db = -80.0
		# Files not imported as a loop start over by themselves.
		p.finished.connect(p.play)
		add_child(p)
		p.play()
		_player[music] = [p, 0.0, db]
	_player[music][0].bus = bus
	_player[music][2] = db


func _process(delta: float) -> void:
	for music: AudioStream in _player.keys():
		var s: Array = _player[music]
		var target := 1.0 if music == _music else 0.0
		s[1] = move_toward(s[1], target, delta / _fade) if _fade > 0.0 else target
		if s[1] <= 0.0 and target == 0.0:
			s[0].queue_free()
			_player.erase(music)
			continue
		# With the square root the volume stays the same in the middle of the change.
		s[0].volume_db = maxf(linear_to_db(sqrt(s[1])) + s[2], -80.0)
