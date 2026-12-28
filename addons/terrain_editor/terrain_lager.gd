@tool
extends RefCounted
## Eigene Modelle und Bilder fuer die iPad-App. Jedes Teil heisst nach der Pruefsumme seines Inhalts. So fragt die App nur
## nach Teilen, die sie noch nicht hat, und ein geaendertes Modell bekommt von selbst einen neuen Namen.
##
## Modelle reisen als reine Zahlen und Texte: Meshes, Lagen und Materialien. Skripte, Animationen und Kollisionen bleiben in
## Godot, zum Zeichnen braucht sie niemand.

const Vorlage := preload("terrain_vorlage.gd")
const ADDON := "res://addons/terrain_editor/"
const BILD_KANTE := 1024 ## Kantenlaenge verschickter Modelltexturen.
const MAX_ENTPACKT := 256 * 1024 * 1024
const MAX_ANTWORT := 8 * 1024 * 1024 ## Mehr geht nicht in eine Antwort, die App fragt dann noch einmal.

var inhalt := {} ## Pruefsumme -> Bytes
var bilder_in := {} ## Pruefsumme eines Modells -> die seiner Bilder

var _bilder: Array[String] = [] ## Die des Modells, das gerade an der Reihe ist.
var _gemerkt := {} ## Ressource -> [Kennzeichen ihrer Fassung, Ergebnis]


func lege(bytes: PackedByteArray) -> String:
	if bytes.is_empty():
		return ""
	var name_ := summe(bytes)
	inhalt[name_] = bytes
	return name_


static func summe(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()


## Verpackt eine Ressource nur einmal, solange sich ihre Datei nicht aendert.
func einmal(r: Resource, art: String, packe: Callable) -> Variant:
	if r == null:
		return packe.call()
	var schluessel := "%d|%s" % [r.get_instance_id(), art]
	var fassung := FileAccess.get_modified_time(r.resource_path) if r.resource_path and not r.resource_path.contains("::") and FileAccess.file_exists(r.resource_path) else -1
	if fassung < 0: # Ohne eigene Datei faellt eine Aenderung sonst nicht auf.
		return packe.call()
	if not _gemerkt.has(schluessel) or _gemerkt[schluessel][0] != fassung:
		_gemerkt[schluessel] = [fassung, packe.call()]
	return _gemerkt[schluessel][1]


## So viele der gewuenschten Teile, wie in eine Antwort passen, mindestens eines.
func hole(namen: PackedStringArray) -> PackedByteArray:
	var aus := {}
	var gross := 0
	for name_ in namen:
		if not inhalt.has(name_):
			continue
		var bytes: PackedByteArray = inhalt[name_]
		if aus and gross + bytes.size() > MAX_ANTWORT:
			break
		aus[name_] = bytes
		gross += bytes.size()
	return var_to_bytes(aus)


#region Einpacken

## Legt das Modell mit seinen Bildern ab. Leer, wenn die Szene nichts Sichtbares enthaelt.
func lege_modell(szene: PackedScene) -> String:
	return einmal(szene, "modell", func() -> String:
		var vorlage := Vorlage.new(szene)
		if vorlage.meshes.is_empty():
			return ""
		_bilder = []
		vorlage.ergaenze_lods() # Dauert auf dem Tablet laenger als hier.
		var teile := []
		for i in vorlage.meshes.size():
			var mesh := vorlage.meshes[i]
			var flaechen := []
			for k in mesh.get_surface_count():
				# PrimitiveMesh kennt surface_get_primitive_type() nicht, es besteht immer aus Dreiecken.
				var art: int = mesh.surface_get_primitive_type(k) if mesh is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
				flaechen.append({ art = art, felder = _nur_sichtbares(mesh.surface_get_arrays(k)), lods = Vorlage.lod_stufen(mesh, k), material = _packe_material(mesh.surface_get_material(k)) })
			teile.append({ lage = vorlage.mesh_lagen[i], flaechen = flaechen })
		var name_ := lege(verpacke(teile))
		bilder_in[name_] = _bilder
		return name_)


## Knochen bewegen hier nichts.
static func _nur_sichtbares(felder: Array) -> Array:
	felder[Mesh.ARRAY_BONES] = null
	felder[Mesh.ARRAY_WEIGHTS] = null
	return felder


func _packe_material(m: Material) -> Dictionary:
	if m is ShaderMaterial and m.shader:
		var werte := {}
		var bilder := {}
		for u in m.shader.get_shader_uniform_list():
			var wert: Variant = m.get_shader_parameter(u.name)
			if wert is Texture2D:
				bilder[u.name] = lege_bild(wert)
				_bilder.append(bilder[u.name])
			elif wert != null and not _hat_objekt(wert):
				werte[u.name] = wert
		return { art = "shader", code = loese_einbindungen(m.shader.code), werte = werte, bilder = bilder, rang = m.render_priority }
	if m is BaseMaterial3D:
		var frisch: Object = ClassDB.instantiate(m.get_class())
		var werte := {}
		var bilder := {}
		for p in m.get_property_list():
			if not p.usage & PROPERTY_USAGE_STORAGE or String(p.name).begins_with("resource_") or p.name in ["script", "next_pass"]:
				continue
			var wert: Variant = m.get(p.name)
			if wert is Texture2D:
				bilder[p.name] = lege_bild(wert)
				_bilder.append(bilder[p.name])
			elif wert != null and not _hat_objekt(wert) and wert != frisch.get(p.name):
				werte[p.name] = wert
		return { art = m.get_class(), werte = werte, bilder = bilder }
	return {}


static func _hat_objekt(wert: Variant) -> bool:
	return wert is Object or wert is Callable or wert is Signal or wert is RID or (wert is Array and wert.any(_hat_objekt)) or wert is Dictionary


func lege_bild(t: Texture2D, kante := BILD_KANTE) -> String:
	return einmal(t, "bild%d" % kante, func() -> String:
		return lege(load(ADDON + "terrain_paket.gd")._packe_bild(t.get_image() if t else null, kante)))


## Eigene .gdshaderinc gibt es in der App nicht, ihr Text kommt darum an Ort und Stelle. Die des Addons kennt sie.
static func loese_einbindungen(code: String, tiefe := 0) -> String:
	var suche := RegEx.create_from_string("(?m)^[ \\t]*#include[ \\t]+\"([^\"]+)\"[^\\n]*$")
	var aus := ""
	var bis := 0
	for fund in suche.search_all(code):
		aus += code.substr(bis, fund.get_start() - bis)
		bis = fund.get_end()
		var pfad := fund.get_string(1)
		var datei := load(pfad) as ShaderInclude if not pfad.begins_with(ADDON) and tiefe < 8 and ResourceLoader.exists(pfad) else null
		aus += loese_einbindungen(datei.code, tiefe + 1) if datei else fund.get_string()
	return aus + code.substr(bis)


static func verpacke(wert: Variant) -> PackedByteArray:
	var roh := var_to_bytes(wert)
	var aus := PackedByteArray()
	aus.resize(4)
	aus.encode_u32(0, roh.size())
	aus.append_array(roh.compress(FileAccess.COMPRESSION_ZSTD))
	return aus

#endregion

#region Auspacken

static func packe_aus(bytes: PackedByteArray) -> Variant:
	if bytes.size() < 8 or bytes.decode_u32(0) > MAX_ENTPACKT:
		return null
	var roh := bytes.slice(4).decompress(bytes.decode_u32(0), FileAccess.COMPRESSION_ZSTD)
	return bytes_to_var(roh) if roh.size() == bytes.decode_u32(0) else null


## Baut aus einem Modell wieder eine Szene. "bild" liefert zu einer Pruefsumme die Textur. null, wenn etwas nicht stimmt.
static func baue_modell(bytes: PackedByteArray, bild: Callable) -> PackedScene:
	var teile: Variant = packe_aus(bytes)
	if not teile is Array or teile.is_empty():
		return null
	var wurzel := Node3D.new()
	for teil: Variant in teile:
		var mesh := _baue_mesh(teil, bild)
		if mesh == null:
			wurzel.free()
			return null
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.transform = teil.lage
		wurzel.add_child(m)
		m.owner = wurzel
	var szene := PackedScene.new()
	szene.pack(wurzel)
	wurzel.free()
	return szene


static func _baue_mesh(teil: Variant, bild: Callable) -> Mesh:
	if not (teil is Dictionary and teil.get("lage") is Transform3D and teil.get("flaechen") is Array):
		return null
	var neu := ImporterMesh.new()
	for f: Variant in teil.flaechen:
		if not (f is Dictionary and f.get("felder") is Array and f.felder.size() == Mesh.ARRAY_MAX and f.felder[Mesh.ARRAY_VERTEX] is PackedVector3Array and f.get("lods") is Dictionary and f.get("material") is Dictionary):
			return null
		var format := 0 # Zusatzfelder brauchen ihr Format, sonst nimmt das Mesh sie nicht an.
		for i in 4:
			var feld: Variant = f.felder[Mesh.ARRAY_CUSTOM0 + i]
			if feld != null:
				var je: int = feld.size() / maxi(f.felder[Mesh.ARRAY_VERTEX].size(), 1)
				var art: int = Mesh.ARRAY_CUSTOM_RGBA8_UNORM if feld is PackedByteArray else [Mesh.ARRAY_CUSTOM_R_FLOAT, Mesh.ARRAY_CUSTOM_RG_FLOAT, Mesh.ARRAY_CUSTOM_RGB_FLOAT, Mesh.ARRAY_CUSTOM_RGBA_FLOAT][clampi(je, 1, 4) - 1]
				format |= art << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + i * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
		neu.add_surface(int(f.art) as Mesh.PrimitiveType, f.felder, [], f.lods, _baue_material(f.material, bild), "", format)
	return neu.get_mesh()


static func _baue_material(e: Dictionary, bild: Callable) -> Material:
	var m: Material
	match e.get("art", ""):
		"shader":
			m = ShaderMaterial.new()
			m.shader = Shader.new()
			m.shader.code = String(e.code)
			m.render_priority = int(e.rang)
			for was: String in e.werte:
				m.set_shader_parameter(was, e.werte[was])
			for was: String in e.bilder:
				m.set_shader_parameter(was, bild.call(e.bilder[was]))
			return m
		"StandardMaterial3D": m = StandardMaterial3D.new()
		"ORMMaterial3D": m = ORMMaterial3D.new()
		_: return null
	for was: String in e.werte:
		m.set(was, e.werte[was])
	for was: String in e.bilder:
		m.set(was, bild.call(e.bilder[was]))
	return m

#endregion
