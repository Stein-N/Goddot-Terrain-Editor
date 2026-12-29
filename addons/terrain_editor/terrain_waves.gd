extends RefCounted
## Ripples around characters and floating things. Every movement in the water leaves ripples, many ripples
## in a row make up the wake. The water shader draws them, all maps share one list.

const MAX_COUNT := 64 ## The shader calculates this many ripples at the same time, see water.gdshader.
const DURATION := 3.0
const STEP_SIZE := 0.22 ## One ripple every this many meters.
const REST := 1.4 ## Someone standing still in the water creates a small one every this many seconds.

static var clock_time := 0.0
static var _image := -1
static var _rings: Array[Dictionary] = []
static var _traces := {} ## Number of the node -> where it was last.
static var _positions := PackedVector4Array()
static var _heights := PackedFloat32Array()
static var _circle := Vector4.ZERO


## Adds a ripple. "current" carries it along in meters per second.
static func ring(pos: Vector3, strength: float, current := Vector2.ZERO) -> void:
	if _rings.size() >= MAX_COUNT:
		_rings.pop_front()
	_rings.append({ pos = pos, start = clock_time, strength = strength, current = current })


## Tracks a node in the water and adds matching ripples. "pos" lies on the water surface.
static func trace(number_id: int, pos: Vector3, bottom: float, current: Vector2) -> void:
	var here := Vector2(pos.x, pos.z)
	var s: Dictionary = _traces.get(number_id, {})
	if s.is_empty() or clock_time - s.most_recent > 0.3 or s.pos.distance_to(here) > 3.0:
		# Just entered the water: The faster it falls in, the larger the ripple.
		var momentum := clampf(((s.bottom as float) - bottom) * 6.0, 0.0, 1.0) if s else 0.4
		ring(pos, 0.5 + momentum, current)
		_traces[number_id] = { pos = here, most_recent = clock_time, ring = clock_time, way = 0.0, bottom = bottom }
		return
	var elapsed: float = clock_time - s.most_recent
	# Someone drifting with the current does not move relative to the water.
	var way: Vector2 = here - s.pos - current * elapsed
	s.way += way.length()
	s.pos = here
	s.bottom = bottom
	s.most_recent = clock_time
	var tempo: float = s.way / maxf(clock_time - s.ring, 0.01)
	if s.way >= STEP_SIZE * maxf(1.0, tempo * 0.28):
		ring(pos, clampf(0.18 + tempo * 0.09, 0.2, 0.7), current)
		s.way = 0.0
		s.ring = clock_time
	elif clock_time - s.ring > REST:
		ring(pos, 0.5, current)
		s.way = 0.0
		s.ring = clock_time


## Once per frame, no matter how many maps there are.
static func further(delta: float) -> void:
	if _image == Engine.get_process_frames():
		return
	_image = Engine.get_process_frames()
	clock_time += delta
	while _rings and clock_time - _rings[0].start > DURATION:
		_rings.pop_front()
	for number_id: int in _traces.keys():
		if clock_time - _traces[number_id].most_recent > 2.0:
			_traces.erase(number_id)
	_positions.resize(MAX_COUNT)
	_heights.resize(MAX_COUNT)
	var patch_area := Rect2()
	for i in _rings.size():
		var r := _rings[i]
		var age: float = clock_time - r.start
		var pos: Vector2 = Vector2(r.pos.x, r.pos.z) + r.current * age
		_positions[i] = Vector4(pos.x, pos.y, age, r.strength)
		_heights[i] = r.pos.y
		patch_area = Rect2(pos, Vector2.ZERO) if i == 0 else patch_area.expand(pos)
	var center := patch_area.get_center()
	_circle = Vector4(center.x, center.y, patch_area.size.length() * 0.5 + 4.5, _rings.size())


static func apply_settings(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"ring_circle", _circle)
	if _circle.w > 0.0:
		material.set_shader_parameter(&"rings", _positions)
		material.set_shader_parameter(&"ring_heights", _heights)


static func clear_out() -> void:
	_rings.clear()
	_traces.clear()
	_circle = Vector4.ZERO
