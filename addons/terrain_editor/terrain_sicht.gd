@tool
extends Node3D
## Blendet im Spiel alle Raster aus, die die Spielkamera nicht sieht: Boden, Gras, Wasser, Objekte, Bewuchs, Aufkleber,
## Sprungkanten und Wasserfaelle. Godot ueberspringt sie sonst nur beim Bild dieser einen Kamera, fuer Schatten und jede
## weitere Kamera zeichnet es sie trotzdem. Kollision, Ton und Monster laufen weiter.

var terrain: TerrainWelt
var sichtbar := PackedByteArray() ## Je Block 1 oder 0. Leer, solange nichts ausgeblendet wird.

var _teile: Array[Array] = [] ## Je Block alle Nodes, die dazu gehoeren.
var _boxen: Array[AABB] = [] ## Leer heisst: neu zusammensuchen.
var _blick: Array[Plane] = []
var _stuecke := {} ## _kanten und _faelle -> { mesh, teile }. Beide sind ein Mesh fuer die ganze Karte.


func _init() -> void:
	process_priority = 1000 # Erst, wenn sich Figur und Kamera bewegt haben.


## Nach jeder Aenderung an der Karte: Nodes und Groessen gelten nicht mehr.
func neu() -> void:
	_boxen.clear()


## Nimmt einen spaeter gebauten Teil auf, ohne alles neu zusammenzusuchen.
func ergaenze(teil: Node3D, ort: Vector3) -> void:
	if _boxen.is_empty():
		return
	var i := terrain._block_bei(Vector2(ort.x, ort.z))
	_teile[i] = _teile[i].filter(is_instance_valid)
	_teile[i].append(teil)
	_boxen[i] = _huelle(teil, _boxen[i])
	teil.visible = sichtbar[i] == 1


func _process(_delta: float) -> void:
	var kamera := terrain.spielkamera() if terrain.nur_sichtbares else null
	if kamera == null:
		_zeige_alles()
		return
	var alles := _boxen.is_empty()
	if alles:
		_sammle()
	var lokal := terrain.global_transform.affine_inverse()
	var blick: Array[Plane] = []
	for ebene in kamera.get_frustum():
		ebene = lokal * ebene
		ebene.d += terrain.sicht_rand # Die Ebenen zeigen nach aussen.
		blick.append(ebene)
	if blick == _blick and not alles:
		return
	_blick = blick
	for i in _boxen.size():
		var an := int(_im_blick(_boxen[i]))
		if alles or an != sichtbar[i]:
			sichtbar[i] = an
			for teil: Variant in _teile[i]:
				if is_instance_valid(teil):
					teil.visible = an == 1


func _im_blick(box: AABB) -> bool:
	var mitte := box.get_center()
	var halb := box.size * 0.5
	for ebene in _blick:
		if ebene.distance_to(mitte) > ebene.normal.abs().dot(halb):
			return false
	return true


func _zeige_alles() -> void:
	if sichtbar.is_empty():
		return
	sichtbar.clear()
	for liste in _teile:
		for teil: Variant in liste:
			if is_instance_valid(teil):
				teil.visible = true
	_teile.clear()
	_boxen.clear()
	for quelle: MeshInstance3D in _stuecke.keys():
		_verwirf_stuecke(quelle)


func _sammle() -> void:
	var t := terrain
	_teile.clear()
	for i in t._wasser.size():
		_teile.append([t._kacheln[i * 2], t._kacheln[i * 2 + 1], t._gras[i], t._wasser[i]])
		if t._objekte[i]:
			_teile[i].append(t._objekte[i])
	for nr: int in t._foliage._bloecke:
		var ort: Vector3 = t._foliage._mitte(nr)
		_teile[t._block_bei(Vector2(ort.x, ort.z))].append(t._foliage._bloecke[nr])
	for decal: Node3D in t._aufkleber.get_children():
		_teile[t._block_bei(Vector2(decal.position.x, decal.position.z))].append(decal)
	_zerlege(t._kanten, t._block_bei)
	_zerlege(t._faelle, t._block_am_fall)
	for kind in t._faelle.get_children():
		if kind is VisualInstance3D:
			_teile[kind.get_meta(&"block") if kind.has_meta(&"block") else t._block_bei(Vector2(kind.position.x, kind.position.z))].append(kind)
	_boxen.clear()
	for i in _teile.size():
		# Das Gitter selbst ist flach, erst der Shader hebt es an. Seine Hoehe steht in custom_aabb.
		var kachel: MeshInstance3D = _teile[i][0]
		var box := kachel.transform * kachel.custom_aabb
		for k in range(2, _teile[i].size()):
			box = _huelle(_teile[i][k], box)
		_boxen.append(box)
	sichtbar.resize(_teile.size())


## Vergroessert die Box um alles Sichtbare in diesem Teil, etwa Baumkronen, die in den Nachbarblock ragen.
func _huelle(teil: Node3D, box: AABB) -> AABB:
	if teil is VisualInstance3D:
		var eigene := (teil as VisualInstance3D).get_aabb()
		if eigene.has_surface():
			box = box.merge(teil.transform * eigene)
	else:
		for kind in teil.get_children():
			if kind is VisualInstance3D and kind.get_aabb().has_surface():
				box = box.merge(teil.transform * kind.transform * kind.get_aabb())
	return box


## Teilt das grosse Mesh auf die Bloecke auf. Das Original bleibt fuer Kollision und Abfragen, wird aber nicht gezeichnet.
func _zerlege(quelle: MeshInstance3D, block_zu: Callable) -> void:
	if _stuecke.has(quelle) and _stuecke[quelle].mesh != quelle.mesh:
		_verwirf_stuecke(quelle)
	if quelle.mesh == null:
		return
	if not _stuecke.has(quelle):
		var meshes := {}
		for f in quelle.mesh.get_surface_count():
			_teile_flaeche(quelle.mesh, f, block_zu, meshes)
		var teile := {}
		for block: int in meshes:
			var m := MeshInstance3D.new()
			m.mesh = meshes[block]
			for was: StringName in [&"material_override", &"layers", &"cast_shadow", &"extra_cull_margin"]:
				m.set(was, quelle.get(was))
			add_child(m)
			teile[block] = m
		_stuecke[quelle] = { mesh = quelle.mesh, teile = teile, ebenen = quelle.layers }
		quelle.layers = 0
	for block: int in _stuecke[quelle].teile:
		_teile[block].append(_stuecke[quelle].teile[block])


func _verwirf_stuecke(quelle: MeshInstance3D) -> void:
	quelle.layers = _stuecke[quelle].ebenen
	for m: Node in _stuecke[quelle].teile.values():
		remove_child(m)
		m.queue_free()
	_stuecke.erase(quelle)


## Sortiert die Dreiecke einer Flaeche nach Bloecken und haengt sie an deren Meshes an.
static func _teile_flaeche(mesh: ArrayMesh, flaeche: int, block_zu: Callable, meshes: Dictionary) -> void:
	var felder := mesh.surface_get_arrays(flaeche)
	var orte: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
	var ecken: PackedInt32Array = felder[Mesh.ARRAY_INDEX]
	var nummern := {} # Block -> { alte Nummer: neue Nummer }
	var neue_ecken := {}
	for i in range(0, ecken.size(), 3):
		var mitte := (orte[ecken[i]] + orte[ecken[i + 1]] + orte[ecken[i + 2]]) / 3.0
		var block: int = block_zu.call(Vector2(mitte.x, mitte.z))
		if not nummern.has(block):
			nummern[block] = {}
			neue_ecken[block] = PackedInt32Array()
		var bekannt: Dictionary = nummern[block]
		for k in 3:
			var alt := ecken[i + k]
			if not bekannt.has(alt):
				bekannt[alt] = bekannt.size()
			neue_ecken[block].append(bekannt[alt])
	var format := 0
	for stelle: int in [Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT]:
		format |= mesh.surface_get_format(flaeche) & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << stelle)
	for block: int in nummern:
		var alte: Array = nummern[block].keys()
		var teil := []
		teil.resize(Mesh.ARRAY_MAX)
		for was in Mesh.ARRAY_INDEX:
			if felder[was] == null:
				continue
			var je := int(felder[was].size() / orte.size())
			var werte: Variant = felder[was].duplicate()
			werte.resize(alte.size() * je)
			for n in alte.size():
				for k in je:
					werte[n * je + k] = felder[was][alte[n] * je + k]
			teil[was] = werte
		teil[Mesh.ARRAY_INDEX] = neue_ecken[block]
		if not meshes.has(block):
			meshes[block] = ArrayMesh.new()
		meshes[block].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, teil, [], {}, format)
