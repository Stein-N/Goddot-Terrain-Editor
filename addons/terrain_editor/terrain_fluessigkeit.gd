@tool
@icon("icons/see.svg")
class_name TerrainFluessigkeit
extends Node3D
## Optional: echte Fluessigkeit aus Teilchen in einem kleinen Kasten. Sie spritzt, schwappt und weicht Figuren aus.
##
## Den Kasten ueber einen gemalten Wasserfall schieben, dann ersetzt sie ihn. Oder eine TerrainQuelle als Kind
## geben, etwa fuer Springbrunnen und Rohre. Rechnet auf der Grafikkarte und nur im Spiel, braucht Forward+ oder
## Mobile. Ohne passende Grafik bleibt der gemalte Wasserfall. Ein bis zwei Kaesten gleichzeitig genuegen.

const Rechner := preload("terrain_rechner.gd")
const SHADER := preload("shader/fluessigkeit.gdshader")
const SCHRITTE := 3 ## Rechenschritte je sechzigstel Sekunde.
const RUHE := 6.0 ## Teilchen je Zelle.
const NICHTS := -10000.0

## Groesse des Kastens in Metern. Der Node sitzt in seiner Mitte.
@export var groesse := Vector3(9, 8, 9): set = _setze_groesse
## Kantenlaenge einer Rechenzelle. Kleiner ist feiner und deutlich teurer.
@export_range(0.08, 0.3, 0.01, "suffix:m") var zelle := 0.14
## Hoechstens so viele Teilchen. Reichen sie nicht, laeuft weniger Wasser nach.
@export_range(2000, 120000, 1000) var teilchen := 60000
## Gemalte Wasserfaelle im Kasten durch echte Fluessigkeit ersetzen.
@export var ersetzt_wasserfall := true
## So viel Wasser bringt der ersetzte Wasserfall mit. 1 passt zum Fluss darueber.
@export_range(0.2, 3.0, 0.1) var wassermenge := 1.0
## So lange bleibt ein Teilchen hoechstens. Im gemalten Wasser geht es frueher auf.
@export_range(1.0, 60.0, 0.5, "suffix:s") var dauer := 8.0
## Die Spielfigur und Koerper der Gruppe "verdraengt" druecken das Wasser weg.
@export var figuren := true
## Ab dieser Entfernung zur Kamera steht die Rechnung still.
@export_range(10.0, 200.0, 5.0, "suffix:m") var sichtweite := 60.0
@export var laeuft := true

var lebende := 0 ## So viele Teilchen sind gerade unterwegs.

var _karte: TerrainWelt
var _rechner: Rechner
var _puffer: Array[RID] = []
var _bild: RID
var _dim := Vector3i.ZERO
var _ecke := Vector3.ZERO
var _faelle: Array[Dictionary] = []
var _kasten: MeshInstance3D
var _tropfen: MultiMeshInstance3D
var _material: ShaderMaterial
var _textur: Texture3DRD
var _rest := 0.0
var _samen := 0
var _uebrig := {}
var _orte := {} ## Wo die Koerper im letzten Schritt waren.
var _wartet := false


func _ready() -> void:
	if Engine.is_editor_hint():
		_zeige_rahmen()
	else:
		_starte.call_deferred()


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		stoppe()


func _setze_groesse(wert: Vector3) -> void:
	groesse = wert.clamp(Vector3.ONE * 2.0, Vector3.ONE * 24.0)
	if Engine.is_editor_hint() and is_node_ready():
		_zeige_rahmen()


func _zeige_rahmen() -> void:
	if _kasten:
		_kasten.queue_free()
	_kasten = Rechner.rahmen(groesse, Color(0.4, 0.9, 1.0))
	add_child(_kasten, false, INTERNAL_MODE_BACK)


#region Aufbau

func ist_aktiv() -> bool:
	return _rechner != null


func starte() -> void:
	_starte()


func _starte() -> void:
	if not is_inside_tree() or _rechner:
		return
	_karte = TerrainWelt.karte_bei(self, global_position)
	if _karte == null:
		push_warning("%s: liegt auf keiner Karte und bleibt aus." % name)
		return
	if not Rechner.moeglich():
		print("%s: Dieser Renderer kann nicht rechnen, der gemalte Wasserfall bleibt." % name)
		return
	_dim = Vector3i((groesse / zelle).ceil())
	_ecke = global_position - Vector3(_dim) * zelle * 0.5
	_faelle = _suche_faelle() if ersetzt_wasserfall else ([] as Array[Dictionary])
	var boden := PackedFloat32Array()
	var pegel := PackedFloat32Array()
	boden.resize(_dim.x * _dim.z)
	pegel.resize(_dim.x * _dim.z)
	for z in _dim.z:
		for x in _dim.x:
			var ort := _ecke + Vector3(x, 0, z) * zelle
			var i := z * _dim.x + x
			boden[i] = (_karte.hoehe_bei(ort) - _ecke.y) / zelle
			pegel[i] = NICHTS
			if _karte.ist_wasser(ort):
				var spiegel := _karte.wasserhoehe_bei(ort)
				# Oben an der Kante beginnt der Sturz erst, dort faengt ihn kein Becken auf.
				if not _faelle.any(func(f: Dictionary) -> bool: return absf(f.ort.y - spiegel) < 0.3):
					pegel[i] = (spiegel - _ecke.y) / zelle
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.render_priority = 1
	_karte.richte_wasser_ein(_material)
	_material.set_shader_parameter(&"kasten", Vector3(_dim) * zelle)
	_material.set_shader_parameter(&"zelle", zelle)
	_kasten = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(_dim) * zelle
	_kasten.mesh = _verschoben(box)
	_kasten.material_override = _material
	_kasten.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tropfen = MultiMeshInstance3D.new()
	_tropfen.multimesh = MultiMesh.new()
	_tropfen.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_tropfen.multimesh.mesh = _tropfen_mesh()
	_tropfen.multimesh.instance_count = teilchen
	var leer := PackedFloat32Array()
	leer.resize(teilchen * 12)
	_tropfen.multimesh.buffer = leer
	_tropfen.multimesh.custom_aabb = AABB(Vector3.ZERO, box.size)
	_tropfen.custom_aabb = AABB(Vector3.ZERO, box.size)
	_tropfen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for m: Node3D in [_kasten, _tropfen]:
		m.top_level = true
		add_child(m, false, INTERNAL_MODE_BACK)
		m.global_transform = Transform3D(Basis(), _ecke)
	_textur = Texture3DRD.new()
	RenderingServer.call_on_render_thread(_baue_rechner.bind(boden, pegel, _tropfen.multimesh.get_rid()))
	_material.set_shader_parameter(&"fuellung", _textur)
	_karte.melde_bereich(self)


func _verschoben(box: BoxMesh) -> ArrayMesh:
	var felder := box.get_mesh_arrays()
	var orte: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
	for i in orte.size():
		orte[i] += box.size * 0.5
	felder[Mesh.ARRAY_VERTEX] = orte
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder)
	return mesh


func _tropfen_mesh() -> SphereMesh:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.86, 0.95, 0.99, 0.95)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.3
	material.render_priority = 2
	var kugel := SphereMesh.new()
	kugel.radius = 0.5
	kugel.height = 1.0
	kugel.radial_segments = 6
	kugel.rings = 3
	kugel.material = material
	return kugel


func _baue_rechner(boden: PackedFloat32Array, pegel: PackedFloat32Array, tropfen: RID) -> void:
	_rechner = Rechner.new("res://addons/terrain_editor/shader/fluessigkeit.glsl")
	_puffer = [
		_rechner.leerer_puffer(teilchen * 80),
		_rechner.leerer_puffer(_dim.x * _dim.y * _dim.z * 16),
		_rechner.puffer(boden.to_byte_array()),
		_rechner.puffer(pegel.to_byte_array()),
		_rechner.leerer_puffer(8 * 48),
		_rechner.leerer_puffer(16 * 16),
		_rechner.leerer_puffer(9 * 4),
	]
	_bild = _rechner.textur(_dim, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_rechner.binde(RenderingServer.multimesh_get_buffer_rd_rid(tropfen), RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER)
	_textur.texture_rd_rid = _bild


## Beendet die Rechnung, der gemalte Wasserfall ist wieder da.
func stoppe() -> void:
	if _rechner == null:
		return
	if is_instance_valid(_karte):
		_karte.vergiss_bereich(self)
	_textur.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_rechner.gib_frei)
	_rechner = null
	lebende = 0
	_kasten.queue_free()
	_tropfen.queue_free()
	_kasten = null


## Fuer die Karte: Hier rechnet kein gemaltes Wasser mit, die Flaechen bleiben stehen.
func deckt(_welt: Vector3) -> bool:
	return false


func aussparung() -> Rect2:
	return Rect2()


func ersetzt_fall(ort: Vector3) -> bool:
	return _faelle.any(func(f: Dictionary) -> bool: return f.ort.distance_to(ort) < 0.5)


func _suche_faelle() -> Array[Dictionary]:
	var aus: Array[Dictionary] = []
	var innen := AABB(_ecke, Vector3(_dim) * zelle).grow(-0.3)
	for f in _karte.wasserfaelle():
		if innen.has_point(f.ort):
			aus.append(f)
	return aus

#endregion

#region Rechnen

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _rechner == null or not laeuft:
		return
	var kamera := get_viewport().get_camera_3d()
	if kamera and kamera.global_position.distance_to(global_position) > sichtweite + groesse.length() * 0.5:
		return
	_rest += minf(delta, 0.05)
	var bilder := mini(int(_rest * 60.0), 3)
	if bilder == 0:
		return
	_rest = fmod(_rest, 1.0 / 60.0)
	var dt := 1.0 / 60.0 / SCHRITTE
	var schritte := bilder * SCHRITTE
	var quellen := _sammle_quellen(bilder / 60.0)
	var kugeln := _sammle_kugeln(bilder / 60.0)
	_samen += 1
	RenderingServer.call_on_render_thread(_rechne.bind(schritte, dt, quellen, kugeln, _samen))


func _rechne(schritte: int, dt: float, quellen: PackedFloat32Array, kugeln: PackedFloat32Array, samen: int) -> void:
	if _rechner == null:
		return
	var rd := _rechner.rd
	if quellen:
		rd.buffer_update(_puffer[4], 0, quellen.size() * 4, quellen.to_byte_array())
	if kugeln:
		rd.buffer_update(_puffer[5], 0, kugeln.size() * 4, kugeln.to_byte_array())
	var zellen := _dim.x * _dim.y * _dim.z
	var auftrag := func(modus: int, wie_viele: int) -> Array:
		var w := PackedInt32Array([_dim.x, _dim.y, _dim.z, teilchen]).to_byte_array()
		w.append_array(PackedFloat32Array([dt, zelle]).to_byte_array())
		w.append_array(PackedInt32Array([modus, samen, quellen.size() / 12, kugeln.size() / 8]).to_byte_array())
		w.append_array(PackedFloat32Array([RUHE, 6.0 / zelle, 9.81 / zelle, 0.01 / (zelle * zelle), dauer, zelle * 0.55, schritte * dt, 0, 0, 0]).to_byte_array())
		return [w, Vector3i(ceili(wie_viele / 64.0), 1, 1)]
	var liste := [auftrag.call(8, 9), auftrag.call(5, teilchen)]
	for i in schritte:
		liste.append(auftrag.call(0, zellen * 4))
		liste.append(auftrag.call(1, teilchen))
		liste.append(auftrag.call(2, teilchen))
		liste.append(auftrag.call(3, zellen))
		liste.append(auftrag.call(4, teilchen))
	liste.append(auftrag.call(6, zellen))
	liste.append(auftrag.call(7, teilchen))
	_rechner.rechne(liste)
	if samen % 20 == 0 and not _wartet:
		_wartet = true
		rd.buffer_get_data_async(_puffer[6], func(daten: PackedByteArray) -> void: _zaehle.call_deferred(daten.decode_s32(32)))


func _zaehle(zahl: int) -> void:
	_wartet = false
	lebende = zahl if _rechner else 0


func _sammle_quellen(zeit: float) -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	for f in _faelle:
		# Der Fall beginnt ein Stueck vor der Kante, so breit wie der Fluss.
		var tempo: float = TerrainWelt.FALL_TEMPO
		# So dick wie beim gemalten Wasserfall, aber nie mehr, als mit den Teilchen dauerhaft zu schaffen ist.
		var dick: float = f.dick * wassermenge
		var je_sekunde: float = f.breite * dick * tempo / pow(zelle, 3) * RUHE
		dick *= minf(1.0, teilchen * 0.85 / (je_sekunde * (0.9 + sqrt(f.hoehe / 4.9))))
		var ort: Vector3 = f.ort - f.vorn * 0.7 + Vector3.DOWN * (dick - 0.05)
		_fuege_quelle_an(aus, ort, f.vorn * tempo, f.breite * 0.5 - 0.1, dick, f.breite * dick * tempo * zeit)
	for q in find_children("*", "TerrainQuelle", true, false):
		if q.an and q.menge > 0.0:
			_fuege_quelle_an(aus, q.global_position, -q.global_basis.z.normalized() * q.druck, q.radius, q.radius * 0.5, q.menge * zeit)
	return aus


func _fuege_quelle_an(aus: PackedFloat32Array, ort: Vector3, tempo: Vector3, halb: float, dick: float, kubikmeter: float) -> void:
	if aus.size() >= 96:
		return
	var nummer := aus.size()
	var p := (ort - _ecke) / zelle
	var v := tempo / zelle
	var quer := Vector3(tempo.z, 0, -tempo.x).normalized() if Vector2(tempo.x, tempo.z).length() > 0.05 else Vector3.RIGHT
	# Bruchteile aufheben, damit die Menge ueber die Zeit stimmt.
	var genau: float = kubikmeter / pow(zelle, 3) * RUHE + _uebrig.get(nummer, 0.0)
	_uebrig[nummer] = genau - floorf(genau)
	aus.append_array(PackedFloat32Array([p.x, p.y, p.z, halb / zelle, v.x, v.y, v.z, dick / zelle, quer.x, quer.y, quer.z, floorf(genau)]))


func _sammle_kugeln(zeit: float) -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	if not figuren:
		return aus
	var innen := AABB(_ecke, Vector3(_dim) * zelle).grow(1.0)
	var alle: Array[Node3D] = []
	if is_instance_valid(_karte.spieler) and _karte.spieler.is_inside_tree():
		alle.append(_karte.spieler)
	for k in get_tree().get_nodes_in_group(&"verdraengt"):
		if k is Node3D and k not in alle:
			alle.append(k)
	for k in alle:
		if not innen.has_point(k.global_position):
			_orte.erase(k.get_instance_id())
			continue
		var tempo: Vector3 = (k.global_position - _orte.get(k.get_instance_id(), k.global_position)) / zeit
		_orte[k.get_instance_id()] = k.global_position
		var figur := k is CharacterBody3D
		# Eine Figur steht auf ihrem Ursprung und bekommt zwei Kugeln, andere Koerper eine um die Mitte.
		for h: float in ([0.45, 1.15] if figur else [0.0]):
			if aus.size() < 64:
				var p: Vector3 = (k.global_position + Vector3.UP * h - _ecke) / zelle
				var v := tempo.limit_length(10.0) / zelle
				aus.append_array(PackedFloat32Array([p.x, p.y, p.z, 0.45 / zelle, v.x, v.y, v.z, 0]))
	return aus

#endregion
