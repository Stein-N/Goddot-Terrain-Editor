extends Node3D
## Zeigt Aufkleber im Browser. Der Compatibility-Renderer kennt keine Decals, darum liegt hier jeder als kleines Gitter
## auf der Flaeche. Gespeichert wird nichts davon, in Godot erscheinen dieselben Aufkleber wieder als Decals.

const Aufkleber := preload("res://addons/terrain_editor/terrain_aufkleber.gd")
const TEILE := 6 ## Felder je Seite auf dem Boden.
const BLOCK := 16.0 ## Kantenlaenge einer Gruppe in Metern.
const NACHBARN := 12.0 ## So weit um ein geaendertes Objekt koennen Aufkleber auf ihm liegen, in Metern.
const TEILE_OBJEKT := 3 ## Auf Mauern und Staemmen kostet jeder Punkt eine Suche.
const CODE := "
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;
uniform sampler2D bild : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 farbe : source_color = vec4(1.0);
uniform float rau = 0.9;
uniform float sichtweite = 45.0;
varying float weg;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	weg = length(v.xyz);
	// Zur Kamera hin gestaucht bleibt jeder Punkt am selben Ort im Bild, liegt aber vor dem Boden.
	POSITION = PROJECTION_MATRIX * vec4(v.xyz * 0.992, 1.0);
}

void fragment() {
	vec4 c = texture(bild, UV) * farbe;
	ALBEDO = c.rgb;
	ALPHA = c.a * (1.0 - smoothstep(sichtweite * 0.8, sichtweite, weg));
	ROUGHNESS = rau;
}
"

var terrain: TerrainWelt

static var _shader: Shader
var _gruppen := {} ## [Typ, Bild, Block] -> { werte, knoten }. Je Gruppe ein Mesh, so baut ein Strich nur seine Umgebung neu.
var _auf_objekten := {} ## [Typ, Werte des Aufklebers] -> [Orte, Normalen], das Abtasten der Objekte ist teuer.
var _vorschau: MeshInstance3D
var _materialien := {} ## [Typ, Bild] -> Material


## Fuer eine andere Karte: alles von vorn.
func baue_neu() -> void:
	for gruppe: Dictionary in _gruppen.values():
		remove_child(gruppe.knoten)
		gruppe.knoten.queue_free()
	_gruppen.clear()
	_auf_objekten.clear()
	aktualisiere()


## Baut nur Gruppen neu, in denen sich etwas geaendert hat. "boden" und "objekte" sagen, wo sich das Gelaende bewegt hat
## und wo jetzt andere Objekte stehen, in Metern.
func aktualisiere(boden := Rect2(), objekte := Rect2()) -> void:
	var d := terrain.daten
	var jetzt := {}
	var veraltet := {}
	for nr in d.aufkleber_typen.size():
		var typ := d.aufkleber_typen[nr]
		if typ == null or typ.bilder.is_empty():
			continue
		var l := d.aufkleber[nr]
		for i in range(0, l.size(), TerrainDaten.AUFKLEBER_SCHRITT):
			var ort := Vector2(l[i], l[i + 2])
			var gruppe := [typ, int(l[i + 8]) % typ.bilder.size(), Vector2i((ort / BLOCK).floor())]
			if not jetzt.has(gruppe):
				jetzt[gruppe] = PackedFloat32Array()
			jetzt[gruppe].append_array(l.slice(i, i + TerrainDaten.AUFKLEBER_SCHRITT))
			var liegt := l[i + 9] > 0.5
			# Hebt sich der Boden, heben sich auch die Objekte darauf.
			if (boden.has_area() and boden.grow(l[i + 7] + 1.0 if liegt else NACHBARN).has_point(ort)) or (not liegt and objekte.has_area() and objekte.grow(NACHBARN).has_point(ort)):
				veraltet[gruppe] = true
				_auf_objekten.erase([typ, l.slice(i, i + TerrainDaten.AUFKLEBER_SCHRITT)])
	for gruppe: Array in _gruppen.keys():
		if not jetzt.has(gruppe):
			remove_child(_gruppen[gruppe].knoten)
			_gruppen[gruppe].knoten.queue_free()
			_gruppen.erase(gruppe)
	for gruppe: Array in jetzt:
		var l: PackedFloat32Array = jetzt[gruppe]
		if not _gruppen.has(gruppe):
			var m := MeshInstance3D.new()
			m.material_override = _material(gruppe[0], gruppe[1])
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			_gruppen[gruppe] = { knoten = m, werte = PackedFloat32Array() }
		elif not veraltet.has(gruppe) and _gruppen[gruppe].werte == l:
			continue
		var felder := _leer()
		for i in range(0, l.size(), TerrainDaten.AUFKLEBER_SCHRITT):
			_haenge_an(felder, gruppe[0], gruppe[1], Vector3(l[i], l[i + 1], l[i + 2]), Vector3(l[i + 3], l[i + 4], l[i + 5]), l[i + 6], l[i + 7], l[i + 9] > 0.5,
					[gruppe[0], l.slice(i, i + TerrainDaten.AUFKLEBER_SCHRITT)])
		_gruppen[gruppe].werte = l
		_gruppen[gruppe].knoten.mesh = _mesh(felder) if felder.nummern else null


## Der naechste Aufkleber unter der Maus. Ohne "treffer" verschwindet er.
func zeige_vorschau(typ: TerrainAufkleberTyp, a: Dictionary, treffer: Dictionary, weg := false) -> void:
	if treffer.is_empty() or typ == null or typ.bilder.is_empty():
		if _vorschau:
			_vorschau.visible = false
		return
	if _vorschau == null:
		_vorschau = MeshInstance3D.new()
		_vorschau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_vorschau)
	var welches: int = a.bild % typ.bilder.size()
	var felder := _leer()
	_haenge_an(felder, typ, welches, treffer.ort, treffer.normale, a.drehung, a.groesse, treffer.boden)
	_vorschau.mesh = _mesh(felder)
	var m := _material(typ, welches).duplicate() as ShaderMaterial
	m.set_shader_parameter(&"farbe", Color(1.0, 0.25, 0.2, 0.7) if weg else Color(typ.farbe, typ.farbe.a * typ.deckkraft * 0.75))
	_vorschau.material_override = m
	_vorschau.visible = true


func _leer() -> Dictionary:
	return { orte = PackedVector3Array(), normalen = PackedVector3Array(), uv = PackedVector2Array(), nummern = PackedInt32Array() }


func _mesh(felder: Dictionary) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = felder.orte
	a[Mesh.ARRAY_NORMAL] = felder.normalen
	a[Mesh.ARRAY_TEX_UV] = felder.uv
	a[Mesh.ARRAY_INDEX] = felder.nummern
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh


func _material(typ: TerrainAufkleberTyp, welches: int) -> ShaderMaterial:
	var schluessel := [typ, welches]
	if not _materialien.has(schluessel):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = CODE
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter(&"bild", typ.bilder[welches])
		m.set_shader_parameter(&"farbe", Color(typ.farbe, typ.farbe.a * typ.deckkraft))
		m.set_shader_parameter(&"rau", 0.05 if typ.nass else 0.9)
		m.set_shader_parameter(&"sichtweite", typ.sichtweite)
		_materialien[schluessel] = m
	return _materialien[schluessel]


func _haenge_an(felder: Dictionary, typ: TerrainAufkleberTyp, welches: int, ort: Vector3, normale: Vector3, drehung: float, groesse: float, boden: bool, schluessel := []) -> void:
	var bild := typ.bilder[welches]
	if bild == null:
		return
	var seiten := Vector2(bild.get_width(), bild.get_height())
	seiten *= groesse / maxf(maxf(seiten.x, seiten.y), 1.0)
	var d := terrain.daten
	if boden: # Folgt dem Gelaende, auch wenn es sich aendert.
		var flach := Vector2(ort.x, ort.z)
		ort.y = d.hoehe_bei(flach)
		normale = d.flaeche_bei(flach)
	var lage := Aufkleber.lage(ort, normale, drehung)
	var teile := TEILE if boden else TEILE_OBJEKT
	var orte := PackedVector3Array()
	var normalen := PackedVector3Array()
	if not boden and _auf_objekten.has(schluessel):
		orte = _auf_objekten[schluessel][0]
		normalen = _auf_objekten[schluessel][1]
	else:
		for z in teile + 1:
			for x in teile + 1:
				var p := lage * Vector3((x / float(teile) - 0.5) * seiten.x, 0.0, (z / float(teile) - 0.5) * seiten.y)
				var n := normale
				if boden and normale.y > 0.35:
					p.y = d.hoehe_bei(Vector2(p.x, p.z))
					n = d.normale_bei(Vector2(p.x, p.z))
				else:
					var t: Dictionary = terrain._aufkleber.taste_ab(p + normale * 0.6, -normale, 1.3)
					if t:
						p = t.ort
						n = t.normale
				orte.append(p + normale * 0.008)
				normalen.append(n)
		if not boden and schluessel:
			_auf_objekten[schluessel] = [orte, normalen]
	var ab: int = felder.orte.size()
	felder.orte.append_array(orte)
	felder.normalen.append_array(normalen)
	for z in teile + 1:
		for x in teile + 1:
			felder.uv.append(Vector2(x, z) / teile)
	for z in teile:
		for x in teile:
			var i := ab + z * (teile + 1) + x
			felder.nummern.append_array(PackedInt32Array([i, i + 1, i + teile + 1, i + 1, i + teile + 2, i + teile + 1]))
