extends RefCounted
## Kleine Huelle um den RenderingDevice fuer Berechnungen auf der Grafikkarte. Alles laeuft im Render-Thread.

var rd: RenderingDevice
var _shader: RID
var _ablauf: RID
var _satz: RID
var _eigene: Array[RID] = []
var _uniformen: Array[RDUniform] = []


## Der Compatibility-Renderer und Programme ohne Fenster koennen nicht rechnen.
static func moeglich() -> bool:
	return RenderingServer.get_rendering_device() != null


func _init(datei: String) -> void:
	rd = RenderingServer.get_rendering_device()
	_shader = rd.shader_create_from_spirv((load(datei) as RDShaderFile).get_spirv())
	_ablauf = rd.compute_pipeline_create(_shader)


## Die Nummer der Bindung ist die Reihenfolge der Aufrufe.
func puffer(daten: PackedByteArray) -> RID:
	var p := rd.storage_buffer_create(daten.size(), daten)
	_eigene.append(p)
	binde(p, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER)
	return p


func leerer_puffer(bytes: int) -> RID:
	var leer := PackedByteArray()
	leer.resize(bytes)
	return puffer(leer)


func textur(groesse: Vector3i, format: RenderingDevice.DataFormat) -> RID:
	var f := RDTextureFormat.new()
	f.format = format
	f.width = groesse.x
	f.height = groesse.y
	f.depth = groesse.z
	f.texture_type = RenderingDevice.TEXTURE_TYPE_3D if groesse.z > 1 else RenderingDevice.TEXTURE_TYPE_2D
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT \
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	var t := rd.texture_create(f, RDTextureView.new())
	rd.texture_clear(t, Color(0, 0, 0, 0), 0, 1, 0, 1)
	_eigene.append(t)
	binde(t, RenderingDevice.UNIFORM_TYPE_IMAGE)
	return t


func binde(rid: RID, art: RenderingDevice.UniformType) -> void:
	var u := RDUniform.new()
	u.binding = _uniformen.size()
	u.uniform_type = art
	u.add_id(rid)
	_uniformen.append(u)


## "schritte" sind Paare aus den Konstanten fuer den Shader und der Zahl der Arbeitsgruppen.
func rechne(schritte: Array) -> void:
	if not _satz.is_valid():
		_satz = rd.uniform_set_create(_uniformen, _shader, 0)
	var liste := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(liste, _ablauf)
	rd.compute_list_bind_uniform_set(liste, _satz, 0)
	for s: Array in schritte:
		var werte: PackedByteArray = s[0]
		var gruppen: Vector3i = s[1]
		rd.compute_list_set_push_constant(liste, werte, werte.size())
		rd.compute_list_dispatch(liste, gruppen.x, gruppen.y, gruppen.z)
		rd.compute_list_add_barrier(liste)
	rd.compute_list_end()


func gib_frei() -> void:
	if _satz.is_valid() and rd.uniform_set_is_valid(_satz):
		rd.free_rid(_satz)
	for rid in _eigene:
		rd.free_rid(rid)
	_eigene.clear()
	rd.free_rid(_ablauf)
	rd.free_rid(_shader)


## Rahmen, der im Editor zeigt, wie weit ein Bereich reicht.
static func rahmen(groesse: Vector3, farbe: Color) -> MeshInstance3D:
	var linien := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = farbe
	linien.surface_begin(Mesh.PRIMITIVE_LINES, material)
	var box := AABB(groesse * -0.5, groesse)
	for i in 8:
		for bit: int in [1, 2, 4]:
			if i & bit == 0:
				linien.surface_add_vertex(box.get_endpoint(i))
				linien.surface_add_vertex(box.get_endpoint(i | bit))
	linien.surface_end()
	var m := MeshInstance3D.new()
	m.mesh = linien
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m
