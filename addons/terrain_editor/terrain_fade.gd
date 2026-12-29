@tool
extends RefCounted
## Splits models into separate LOD levels that blend smoothly into each other. Godot itself only switches levels abruptly.
## If a material cannot do this (custom shaders, glass and the like), Godot's abrupt switch remains.

const TRUNK := preload("shader/model.gdshaderinc")
const FADE := preload("shader/fade.gdshaderinc")
const PIXEL := 935.0 ## At this distance a meter is still one pixel in size, at 1080 lines and 60 degrees.
const WORTHWHILE := 0.65 ## A level must be at least this much smaller than the one before, otherwise it costs more than it saves.

## The shader recreates these properties. If any other differs from its default, it does not work.
const KNOWN: Array[StringName] = [&"transparency", &"alpha_scissor_threshold", &"cull_mode", &"diffuse_mode", &"specular_mode",
	&"vertex_color_use_as_albedo", &"vertex_color_is_srgb", &"albedo_color", &"albedo_texture", &"metallic", &"metallic_specular",
	&"metallic_texture", &"metallic_texture_channel", &"roughness", &"roughness_texture", &"roughness_texture_channel",
	&"emission_enabled", &"emission", &"emission_energy_multiplier", &"emission_texture", &"normal_enabled", &"normal_scale",
	&"normal_texture", &"ao_enabled", &"ao_light_affect", &"ao_texture", &"ao_texture_channel", &"uv1_scale", &"uv1_offset",
	&"texture_filter", &"texture_repeat", &"render_priority", &"script"]

static var _shader := {} ## Source code -> shader
static var _preset: StandardMaterial3D


static func works(material: Material) -> bool:
	if material == null:
		return true
	if not material is StandardMaterial3D:
		return false
	if material.transparency not in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR]:
		return false
	if _preset == null:
		_preset = StandardMaterial3D.new()
	for e in _preset.get_property_list():
		if e.usage & PROPERTY_USAGE_STORAGE and not e.name.begins_with("resource_") and e.name not in KNOWN and material.get(e.name) != _preset.get(e.name):
			return false
	return true


## Recreates the material. "of" and "until" are the limits of the level in meters, see fade.gdshaderinc.
static func build_material(template_of: Material, of: float, until: float) -> ShaderMaterial:
	var v: StandardMaterial3D = template_of if template_of else StandardMaterial3D.new()
	var head := "shader_type spatial;\nrender_mode %s, %s, %s;\n" % [
		["cull_back", "cull_front", "cull_disabled"][v.cull_mode],
		["diffuse_burley", "diffuse_lambert", "diffuse_lambert_wrap", "diffuse_toon"][v.diffuse_mode],
		["specular_schlick_ggx", "specular_toon", "specular_disabled"][v.specular_mode]]
	head += "#define FILTER %s\n#define REDO %s\n" % [
		["filter_nearest", "filter_linear", "filter_nearest_mipmap", "filter_linear_mipmap", "filter_nearest_mipmap_anisotropic", "filter_linear_mipmap_anisotropic"][v.texture_filter],
		"repeat_enable" if v.texture_repeat else "repeat_disable"]
	var switch := {
		WITH_POINT_COLORS = v.vertex_color_use_as_albedo, POINT_COLORS_SRGB = v.vertex_color_is_srgb,
		WITH_NORMALS = v.normal_enabled, WITH_GLOW = v.emission_enabled, WITH_AO = v.ao_enabled,
		WITH_CUTOUT = v.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR }
	for s: String in switch:
		if switch[s]:
			head += "#define %s\n" % s
	if not _shader.has(head):
		var create_new := Shader.new()
		create_new.code = head + FADE.code + TRUNK.code
		_shader[head] = create_new
	var m := ShaderMaterial.new()
	m.shader = _shader[head]
	m.render_priority = v.render_priority
	const CHANNEL: Array[Vector4] = [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(0.3333333, 0.3333333, 0.3333333, 0)]
	var values := {
		color = v.albedo_color, texture_image = v.albedo_texture, metal = v.metallic, gloss = v.metallic_specular, rough_amount = v.roughness,
		metal_texture = v.metallic_texture, metal_channel = CHANNEL[v.metallic_texture_channel],
		rough_texture = v.roughness_texture, rough_channel = CHANNEL[v.roughness_texture_channel],
		uv_size = v.uv1_scale, uv_offset = v.uv1_offset, fade_from = of, fade_to = until }
	if v.normal_enabled:
		values.merge({ normals = v.normal_texture, normals_strength = v.normal_scale })
	if v.emission_enabled:
		values.merge({ glowing = v.emission, glow_texture = v.emission_texture, glow_strength = v.emission_energy_multiplier })
	if v.ao_enabled:
		values.merge({ ao_texture = v.ao_texture, ao_channel = CHANNEL[v.ao_texture_channel], ao_light = v.ao_light_affect })
	if v.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		values.crop = v.alpha_scissor_threshold
	for w: String in values:
		m.set_shader_parameter(w, values[w])
	return m


## Picks the worthwhile ones from the LOD levels of all surfaces of a mesh. Returns their deviation in meters, the first
## is 0 for the full model.
static func choose(lods: Array, full_items: Array) -> PackedFloat32Array:
	var all := {}
	for l: Dictionary in lods:
		all.merge(l)
	var thresholds := all.keys()
	thresholds.sort()
	var out := PackedFloat32Array([0.0])
	var most_recent := tally(lods, full_items, 0.0)
	for s: float in thresholds:
		var here := tally(lods, full_items, s)
		if here <= most_recent * WORTHWHILE:
			out.append(s)
			most_recent = here
	return out


static func tally(lods: Array, full_items: Array, threshold: float) -> int:
	var sum_total := 0
	for f in lods.size():
		sum_total += corners_at(lods[f], full_items[f], threshold).size()
	return sum_total


## The coarsest level that deviates by at most this much.
static func corners_at(lods: Dictionary, full_items: PackedInt32Array, threshold: float) -> PackedInt32Array:
	var out := full_items
	var best := -1.0
	for s: float in lods:
		if s <= threshold + 0.00001 and s > best:
			best = s
			out = lods[s]
	return out


## Only the points these corners use, without the arrays the shader does not know.
static func only_used(fields: Array, corners: PackedInt32Array) -> Array:
	var number_ids := {}
	var newly_found := PackedInt32Array()
	for e in corners:
		if not number_ids.has(e):
			number_ids[e] = number_ids.size()
		newly_found.append(number_ids[e])
	var older_item := number_ids.keys()
	var points: int = fields[Mesh.ARRAY_VERTEX].size()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for what: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		if fields[what] == null:
			continue
		var per := int(fields[what].size() / points)
		var values: Variant = fields[what].duplicate()
		values.resize(older_item.size() * per)
		for n in older_item.size():
			for k in per:
				values[n * per + k] = fields[what][older_item[n] * per + k]
		out[what] = values
	out[Mesh.ARRAY_INDEX] = newly_found
	return out
