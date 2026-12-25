@tool
extends RefCounted
## Zerlegt Modelle in einzelne LOD-Stufen, die weich ineinander uebergehen. Godot selbst schaltet Stufen nur hart um.
## Kann ein Material das nicht (eigene Shader, Glas und Aehnliches), bleibt es bei Godots hartem Wechsel.

const RUMPF := preload("shader/modell.gdshaderinc")
const BLENDE := preload("shader/blende.gdshaderinc")
const PIXEL := 935.0 ## So weit weg ist ein Meter noch ein Pixel gross, bei 1080 Zeilen und 60 Grad.
const LOHNT := 0.65 ## Eine Stufe muss mindestens so viel kleiner sein als die davor, sonst kostet sie mehr, als sie spart.

## Diese Eigenschaften bildet der Shader nach. Weicht eine andere von der Voreinstellung ab, geht es nicht.
const BEKANNT: Array[StringName] = [&"transparency", &"alpha_scissor_threshold", &"cull_mode", &"diffuse_mode", &"specular_mode",
	&"vertex_color_use_as_albedo", &"vertex_color_is_srgb", &"albedo_color", &"albedo_texture", &"metallic", &"metallic_specular",
	&"metallic_texture", &"metallic_texture_channel", &"roughness", &"roughness_texture", &"roughness_texture_channel",
	&"emission_enabled", &"emission", &"emission_energy_multiplier", &"emission_texture", &"normal_enabled", &"normal_scale",
	&"normal_texture", &"ao_enabled", &"ao_light_affect", &"ao_texture", &"ao_texture_channel", &"uv1_scale", &"uv1_offset",
	&"texture_filter", &"texture_repeat", &"render_priority", &"script"]

static var _shader := {} ## Quelltext -> Shader
static var _vorgabe: StandardMaterial3D


static func geht(material: Material) -> bool:
	if material == null:
		return true
	if not material is StandardMaterial3D:
		return false
	if material.transparency not in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR]:
		return false
	if _vorgabe == null:
		_vorgabe = StandardMaterial3D.new()
	for e in _vorgabe.get_property_list():
		if e.usage & PROPERTY_USAGE_STORAGE and not e.name.begins_with("resource_") and e.name not in BEKANNT and material.get(e.name) != _vorgabe.get(e.name):
			return false
	return true


## Baut das Material nach. "von" und "bis" sind die Grenzen der Stufe in Metern, siehe blende.gdshaderinc.
static func baue_material(vorbild: Material, von: float, bis: float) -> ShaderMaterial:
	var v: StandardMaterial3D = vorbild if vorbild else StandardMaterial3D.new()
	var kopf := "shader_type spatial;\nrender_mode %s, %s, %s;\n" % [
		["cull_back", "cull_front", "cull_disabled"][v.cull_mode],
		["diffuse_burley", "diffuse_lambert", "diffuse_lambert_wrap", "diffuse_toon"][v.diffuse_mode],
		["specular_schlick_ggx", "specular_toon", "specular_disabled"][v.specular_mode]]
	kopf += "#define FILTER %s\n#define WIEDERHOLEN %s\n" % [
		["filter_nearest", "filter_linear", "filter_nearest_mipmap", "filter_linear_mipmap", "filter_nearest_mipmap_anisotropic", "filter_linear_mipmap_anisotropic"][v.texture_filter],
		"repeat_enable" if v.texture_repeat else "repeat_disable"]
	var schalter := {
		MIT_PUNKTFARBEN = v.vertex_color_use_as_albedo, PUNKTFARBEN_SRGB = v.vertex_color_is_srgb,
		MIT_NORMALEN = v.normal_enabled, MIT_LEUCHTEN = v.emission_enabled, MIT_AO = v.ao_enabled,
		MIT_AUSSCHNITT = v.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR }
	for s: String in schalter:
		if schalter[s]:
			kopf += "#define %s\n" % s
	if not _shader.has(kopf):
		var neu := Shader.new()
		neu.code = kopf + BLENDE.code + RUMPF.code
		_shader[kopf] = neu
	var m := ShaderMaterial.new()
	m.shader = _shader[kopf]
	m.render_priority = v.render_priority
	const KANAL: Array[Vector4] = [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(0.3333333, 0.3333333, 0.3333333, 0)]
	var werte := {
		farbe = v.albedo_color, textur = v.albedo_texture, metall = v.metallic, glanz = v.metallic_specular, rauheit = v.roughness,
		metall_textur = v.metallic_texture, metall_kanal = KANAL[v.metallic_texture_channel],
		rau_textur = v.roughness_texture, rau_kanal = KANAL[v.roughness_texture_channel],
		uv_groesse = v.uv1_scale, uv_versatz = v.uv1_offset, blende_von = von, blende_bis = bis }
	if v.normal_enabled:
		werte.merge({ normalen = v.normal_texture, normalen_staerke = v.normal_scale })
	if v.emission_enabled:
		werte.merge({ leuchten = v.emission, leucht_textur = v.emission_texture, leucht_staerke = v.emission_energy_multiplier })
	if v.ao_enabled:
		werte.merge({ ao_textur = v.ao_texture, ao_kanal = KANAL[v.ao_texture_channel], ao_licht = v.ao_light_affect })
	if v.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		werte.ausschnitt = v.alpha_scissor_threshold
	for w: String in werte:
		m.set_shader_parameter(w, werte[w])
	return m


## Waehlt aus den LOD-Stufen aller Flaechen eines Meshs die lohnenden aus. Liefert deren Abweichung in Metern, die erste
## ist 0 fuer das volle Modell.
static func waehle(lods: Array, volle: Array) -> PackedFloat32Array:
	var alle := {}
	for l: Dictionary in lods:
		alle.merge(l)
	var schwellen := alle.keys()
	schwellen.sort()
	var aus := PackedFloat32Array([0.0])
	var zuletzt := zaehle(lods, volle, 0.0)
	for s: float in schwellen:
		var hier := zaehle(lods, volle, s)
		if hier <= zuletzt * LOHNT:
			aus.append(s)
			zuletzt = hier
	return aus


static func zaehle(lods: Array, volle: Array, schwelle: float) -> int:
	var summe := 0
	for f in lods.size():
		summe += ecken_bei(lods[f], volle[f], schwelle).size()
	return summe


## Die groebste Stufe, die hoechstens so weit abweicht.
static func ecken_bei(lods: Dictionary, volle: PackedInt32Array, schwelle: float) -> PackedInt32Array:
	var aus := volle
	var beste := -1.0
	for s: float in lods:
		if s <= schwelle + 0.00001 and s > beste:
			beste = s
			aus = lods[s]
	return aus


## Nur die Punkte, die diese Ecken benutzen, ohne die Felder, die der Shader nicht kennt.
static func nur_benutzte(felder: Array, ecken: PackedInt32Array) -> Array:
	var nummern := {}
	var neue := PackedInt32Array()
	for e in ecken:
		if not nummern.has(e):
			nummern[e] = nummern.size()
		neue.append(nummern[e])
	var alte := nummern.keys()
	var punkte: int = felder[Mesh.ARRAY_VERTEX].size()
	var aus := []
	aus.resize(Mesh.ARRAY_MAX)
	for was: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		if felder[was] == null:
			continue
		var je := int(felder[was].size() / punkte)
		var werte: Variant = felder[was].duplicate()
		werte.resize(alte.size() * je)
		for n in alte.size():
			for k in je:
				werte[n * je + k] = felder[was][alte[n] * je + k]
		aus[was] = werte
	aus[Mesh.ARRAY_INDEX] = neue
	return aus
