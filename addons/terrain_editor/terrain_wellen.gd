extends RefCounted
## Ringwellen um Figuren und treibende Dinge. Jede Bewegung im Wasser hinterlaesst Ringe, viele Ringe
## hintereinander ergeben das Kielwasser. Der Wasser-Shader zeichnet sie, alle Karten teilen sich eine Liste.

const HOECHSTENS := 64 ## So viele Ringe rechnet der Shader gleichzeitig, siehe wasser.gdshader.
const DAUER := 3.0
const SCHRITT := 0.22 ## Alle so viele Meter ein Ring.
const RUHE := 1.4 ## Wer still im Wasser steht, erzeugt alle so viele Sekunden einen kleinen.

static var zeit := 0.0
static var _bild := -1
static var _ringe: Array[Dictionary] = []
static var _spuren := {} ## Nummer des Nodes -> wo er zuletzt war.
static var _orte := PackedVector4Array()
static var _hoehen := PackedFloat32Array()
static var _kreis := Vector4.ZERO


## Setzt einen Ring. "stroemung" traegt ihn in Metern je Sekunde mit.
static func ring(ort: Vector3, staerke: float, stroemung := Vector2.ZERO) -> void:
	if _ringe.size() >= HOECHSTENS:
		_ringe.pop_front()
	_ringe.append({ ort = ort, start = zeit, staerke = staerke, stroemung = stroemung })


## Verfolgt einen Node im Wasser und setzt passende Ringe. "ort" liegt auf dem Wasserspiegel.
static func spur(nummer: int, ort: Vector3, unten: float, stroemung: Vector2) -> void:
	var hier := Vector2(ort.x, ort.z)
	var s: Dictionary = _spuren.get(nummer, {})
	if s.is_empty() or zeit - s.zuletzt > 0.3 or s.ort.distance_to(hier) > 3.0:
		# Frisch im Wasser: Je schneller es hineinfaellt, desto groesser der Ring.
		var wucht := clampf(((s.unten as float) - unten) * 6.0, 0.0, 1.0) if s else 0.4
		ring(ort, 0.5 + wucht, stroemung)
		_spuren[nummer] = { ort = hier, zuletzt = zeit, ring = zeit, weg = 0.0, unten = unten }
		return
	var vergangen: float = zeit - s.zuletzt
	# Wer mit der Stroemung treibt, bewegt sich gegenueber dem Wasser nicht.
	var weg: Vector2 = hier - s.ort - stroemung * vergangen
	s.weg += weg.length()
	s.ort = hier
	s.unten = unten
	s.zuletzt = zeit
	var tempo: float = s.weg / maxf(zeit - s.ring, 0.01)
	if s.weg >= SCHRITT * maxf(1.0, tempo * 0.28):
		ring(ort, clampf(0.18 + tempo * 0.09, 0.2, 0.7), stroemung)
		s.weg = 0.0
		s.ring = zeit
	elif zeit - s.ring > RUHE:
		ring(ort, 0.5, stroemung)
		s.weg = 0.0
		s.ring = zeit


## Einmal je Bild, egal wie viele Karten es gibt.
static func weiter(delta: float) -> void:
	if _bild == Engine.get_process_frames():
		return
	_bild = Engine.get_process_frames()
	zeit += delta
	while _ringe and zeit - _ringe[0].start > DAUER:
		_ringe.pop_front()
	for nummer: int in _spuren.keys():
		if zeit - _spuren[nummer].zuletzt > 2.0:
			_spuren.erase(nummer)
	_orte.resize(HOECHSTENS)
	_hoehen.resize(HOECHSTENS)
	var flaeche := Rect2()
	for i in _ringe.size():
		var r := _ringe[i]
		var alter: float = zeit - r.start
		var ort: Vector2 = Vector2(r.ort.x, r.ort.z) + r.stroemung * alter
		_orte[i] = Vector4(ort.x, ort.y, alter, r.staerke)
		_hoehen[i] = r.ort.y
		flaeche = Rect2(ort, Vector2.ZERO) if i == 0 else flaeche.expand(ort)
	var mitte := flaeche.get_center()
	_kreis = Vector4(mitte.x, mitte.y, flaeche.size.length() * 0.5 + 4.5, _ringe.size())


static func stelle_ein(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"ring_kreis", _kreis)
	if _kreis.w > 0.0:
		material.set_shader_parameter(&"ringe", _orte)
		material.set_shader_parameter(&"ring_hoehen", _hoehen)


static func leere() -> void:
	_ringe.clear()
	_spuren.clear()
	_kreis = Vector4.ZERO
