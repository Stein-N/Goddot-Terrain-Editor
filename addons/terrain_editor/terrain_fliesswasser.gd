@tool
@icon("icons/fluss.svg")
class_name TerrainFliesswasser
extends Node3D
## Optional: Wasser, das wirklich fliesst. Es sucht sich seinen Weg, fuellt Becken, staut sich und laeuft ueber.
##
## Den Node ins Gelaende setzen, der Rahmen zeigt den Bereich. Gemalte Fluesse und Seen darin werden lebendig,
## vom Rand stroemt Wasser nach. Weitere Quellen und Abfluesse: TerrainQuelle als Kind. Koerper in der Gruppe
## "staut" sind Daemme. Rechnet auf der Grafikkarte und nur im Spiel, braucht Forward+ oder Mobile.
## Ohne passende Grafik bleibt das gemalte Wasser einfach stehen.

const Rechner := preload("terrain_rechner.gd")
const SHADER := preload("shader/fliesswasser.gdshader")
const STRANG_SHADER := preload("shader/wasserstrang.gdshader")
const SCHRITT := 1.0 / 60.0
const TROCKEN := 0.02 ## Weniger Tiefe zaehlt nicht als Wasser.
const NICHTS := -10000.0
const STURZ_AB := 0.7 ## Faellt der Boden so viele Meter ab, stuerzt das Wasser frei.

## Kantenlaenge des Bereichs.
@export_enum("16 m:16", "32 m:32", "48 m:48", "64 m:64") var groesse := 32: set = _setze_groesse
## Abstand der Rechenpunkte: grob 50 cm, fein 25 cm. Fein sieht besser aus, kostet aber viermal so viel.
@export_enum("Grob:2", "Fein:4") var feinheit := 2
## Gemaltes Wasser im Bereich fliesst mit. Aus: Es zaehlen nur die Quellen, gemaltes Wasser verschwindet hier.
@export var gemaltes_wasser := true
## Wie leicht das Wasser fliesst. Kleiner ist zaeher.
@export_range(0.9, 1.0, 0.001) var schwung := 0.998
## So viel verschwindet im Boden, damit Pfuetzen wieder trocknen.
@export_range(0.0, 0.1, 0.001, "suffix:m/s") var versickern := 0.0
@export var laeuft := true

var _karte: TerrainWelt
var _rechner: Rechner
var _bild: RID
var _n := 0
var _zelle := 0.5
var _ecke := Vector2.ZERO ## Weltort der ersten Zelle.
var _boden := PackedFloat32Array()
var _staut := PackedFloat32Array()
var _stand := PackedFloat32Array() ## Letzter Stand aus der Grafikkarte, vier Werte je Zelle.
var _puffer: Array[RID] = []
var _flaeche: MeshInstance3D
var _material: ShaderMaterial
var _textur: Texture2DRD
var _rest := 0.0
var _seit_abruf := 0.0
var _wartet := false
var _daemme := 0
var _formen := {}
var _zugaben: Array[Vector4] = []
var _kanten: Array[Dictionary] = [] ## Zellen an Klippen, siehe _finde_kanten().
var _straenge: MultiMeshInstance3D
var _strang_material: ShaderMaterial


func _ready() -> void:
	if Engine.is_editor_hint():
		_zeige_rahmen()
	else:
		_starte.call_deferred()


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		stoppe()


func _setze_groesse(wert: int) -> void:
	groesse = wert
	if Engine.is_editor_hint() and is_node_ready():
		_zeige_rahmen()


func _zeige_rahmen() -> void:
	if _flaeche:
		_flaeche.queue_free()
	_flaeche = Rechner.rahmen(Vector3(groesse, 6, groesse), Color(0.25, 0.7, 1.0))
	add_child(_flaeche, false, INTERNAL_MODE_BACK)


#region Aufbau

## Rechnet dieser Bereich gerade?
func ist_aktiv() -> bool:
	return _rechner != null


func _starte() -> void:
	if not is_inside_tree() or _rechner:
		return
	_karte = TerrainWelt.karte_bei(self, global_position)
	if _karte == null:
		push_warning("%s: liegt auf keiner Karte und bleibt aus." % name)
		return
	if not Rechner.moeglich():
		print("%s: Dieser Renderer kann nicht rechnen, das gemalte Wasser bleibt." % name)
		return
	_n = groesse * feinheit
	_zelle = 1.0 / feinheit
	var mitte := Vector2(global_position.x, global_position.z).snapped(Vector2.ONE * 0.5)
	_ecke = mitte - Vector2.ONE * (groesse * 0.5 - _zelle * 0.5)
	var anzahl := _n * _n
	_boden.resize(anzahl)
	_staut.resize(anzahl)
	_staut.fill(NICHTS)
	_stand.resize(anzahl * 4)
	var tiefen := PackedFloat32Array()
	tiefen.resize(anzahl)
	var rand := PackedFloat32Array()
	rand.resize(anzahl * 4)
	var fluss := PackedFloat32Array()
	fluss.resize(anzahl * 4)
	var schwellen := _karte.wasserfaelle() if gemaltes_wasser else ([] as Array[Dictionary])
	for z in _n:
		for x in _n:
			var i := z * _n + x
			var ort := Vector3(_ecke.x + x * _zelle, 0, _ecke.y + z * _zelle)
			var h := _hoehe_mit_schwelle(ort, schwellen)
			_boden[i] = h
			rand[i * 4] = NICHTS
			if gemaltes_wasser and _karte.ist_wasser(ort):
				tiefen[i] = maxf(_karte.wasserhoehe_bei(ort) - h, 0.0)
				# Es stroemt von Anfang an, je Richtung in Kubikmetern je Sekunde.
				var v := _karte.stroemung_bei(ort)
				for k in 4:
					fluss[i * 4 + k] = maxf([v.x, -v.x, v.z, -v.z][k], 0.0) * tiefen[i] * _zelle
				if x == 0 or z == 0 or x == _n - 1 or z == _n - 1:
					var hinein := Vector2(1 if x == 0 else -1 if x == _n - 1 else 0, 1 if z == 0 else -1 if z == _n - 1 else 0).dot(Vector2(v.x, v.z))
					rand[i * 4] = h + tiefen[i]
					rand[i * 4 + 1] = 0.0 if absf(hinein) < 0.05 else 1.0 if hinein > 0.0 else 2.0
					rand[i * 4 + 2] = maxf(hinein, 0.0) * tiefen[i] / _zelle
			_stand[i * 4] = h + tiefen[i]
			_stand[i * 4 + 1] = tiefen[i]
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"zelle", _zelle)
	_karte.richte_wasser_ein(_material)
	_textur = Texture2DRD.new()
	RenderingServer.call_on_render_thread(_baue_rechner.bind(tiefen, rand, fluss))
	_material.set_shader_parameter(&"zustand", _textur)
	_flaeche = MeshInstance3D.new()
	_flaeche.mesh = _gitter()
	_flaeche.material_override = _material
	_flaeche.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flaeche.custom_aabb = AABB(Vector3(-1, -1000, -1), Vector3(groesse + 2, 2000, groesse + 2))
	_flaeche.top_level = true
	add_child(_flaeche, false, INTERNAL_MODE_BACK)
	_flaeche.global_transform = Transform3D(Basis(), Vector3(_ecke.x, 0, _ecke.y))
	_finde_kanten()
	_karte.melde_bereich(self)


## Vor gemalten Wasserfaellen haelt eine unsichtbare Schwelle den Fluss auf seiner Hoehe, sonst liefe er leer.
func _hoehe_mit_schwelle(ort: Vector3, schwellen: Array[Dictionary]) -> float:
	var h := _karte.hoehe_bei(ort)
	for f in schwellen:
		var ab: Vector3 = ort - f.ort
		var weg := ab.dot(f.vorn)
		if weg > -1.3 and weg < 0.15 and absf(ab.dot(f.vorn.cross(Vector3.UP))) < f.breite * 0.5 + 0.6 and h > f.ort.y - f.hoehe * 0.5:
			h = maxf(h, f.ort.y - 0.32)
	return h


func _baue_rechner(tiefen: PackedFloat32Array, rand: PackedFloat32Array, fluss: PackedFloat32Array) -> void:
	_rechner = Rechner.new("res://addons/terrain_editor/shader/fliesswasser.glsl")
	_puffer = [
		_rechner.puffer(_boden.to_byte_array()),
		_rechner.puffer(_staut.to_byte_array()),
		_rechner.puffer(fluss.to_byte_array()),
		_rechner.puffer(tiefen.to_byte_array()),
		_rechner.puffer(rand.to_byte_array()),
		_rechner.leerer_puffer(16 * 16),
	]
	_bild = _rechner.textur(Vector3i(_n, _n, 1), RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
	_rechner.rechne([_auftrag(2, 0)])
	_textur.texture_rd_rid = _bild


## Beendet die Rechnung, das gemalte Wasser ist wieder da. starte() faengt von vorn an.
func stoppe() -> void:
	if _rechner == null:
		return
	if is_instance_valid(_karte):
		_karte.vergiss_bereich(self)
	_textur.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_rechner.gib_frei)
	_rechner = null
	_flaeche.queue_free()
	_flaeche = null
	if _straenge:
		_straenge.queue_free()
		_straenge = null


func starte() -> void:
	_starte()


func _gitter() -> ArrayMesh:
	var punkte := PackedVector3Array()
	var zellen := PackedVector2Array()
	var indizes := PackedInt32Array()
	for z in _n:
		for x in _n:
			punkte.append(Vector3(x * _zelle, 0, z * _zelle))
			zellen.append(Vector2(x + 0.5, z + 0.5))
			if x > 0 and z > 0:
				var i := z * _n + x
				indizes.append_array(PackedInt32Array([i - _n - 1, i - _n, i - 1, i - _n, i, i - 1]))
	var felder := []
	felder.resize(Mesh.ARRAY_MAX)
	felder[Mesh.ARRAY_VERTEX] = punkte
	felder[Mesh.ARRAY_TEX_UV] = zellen
	felder[Mesh.ARRAY_INDEX] = indizes
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder)
	return mesh

#endregion

#region Rechnen

func _auftrag(modus: int, quellen: int) -> Array:
	var ganze := PackedInt32Array([_n, modus, quellen]).to_byte_array()
	ganze.append_array(PackedFloat32Array([_zelle, SCHRITT, versickern, schwung, 0.0]).to_byte_array())
	var gruppen := ceili(_n / 8.0)
	return [ganze, Vector3i(gruppen, gruppen, 1)]


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _rechner == null:
		return
	_karte.stelle_wellen_ein(_material)
	if not laeuft:
		return
	_rest += minf(delta, 0.1)
	var schritte := mini(int(_rest / SCHRITT), 5)
	if schritte == 0:
		return
	_rest = fmod(_rest, SCHRITT)
	_seit_abruf += delta
	var staut := PackedByteArray()
	if _seit_abruf > 0.1 and _suche_daemme():
		staut = _staut.to_byte_array()
	var holen := _seit_abruf > 0.1 and not _wartet
	if _seit_abruf > 0.1:
		_seit_abruf = 0.0
	var quellen := _sammle_quellen(schritte)
	_wartet = _wartet or holen
	RenderingServer.call_on_render_thread(_rechne.bind(schritte, quellen, staut, holen))


func _rechne(schritte: int, quellen: PackedFloat32Array, staut: PackedByteArray, holen: bool) -> void:
	if _rechner == null:
		return
	var rd := _rechner.rd
	if staut:
		rd.buffer_update(_puffer[1], 0, staut.size(), staut)
	if quellen:
		rd.buffer_update(_puffer[5], 0, quellen.size() * 4, quellen.to_byte_array())
	var liste := []
	for i in schritte:
		liste.append(_auftrag(0, quellen.size() / 4))
		liste.append(_auftrag(1, quellen.size() / 4))
	liste.append(_auftrag(2, 0))
	_rechner.rechne(liste)
	if holen:
		rd.texture_get_data_async(_bild, 0, _angekommen)


func _angekommen(daten: PackedByteArray) -> void:
	_uebernimm.call_deferred(daten.to_float32_array())


func _uebernimm(stand: PackedFloat32Array) -> void:
	_wartet = false
	if _rechner and stand.size() == _stand.size():
		_stand = stand
		_stelle_straenge()


func _sammle_quellen(schritte: int) -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	for q in find_children("*", "TerrainQuelle", true, false):
		if q.an and q.menge and aus.size() < 64:
			_fuege_quelle_an(aus, q.global_position, q.radius, q.menge)
	for z in _zugaben:
		if aus.size() < 64:
			_fuege_quelle_an(aus, Vector3(z.x, 0, z.y), z.z, z.w / (schritte * SCHRITT))
	_zugaben.clear()
	return aus


func _fuege_quelle_an(aus: PackedFloat32Array, ort: Vector3, radius: float, menge: float) -> void:
	var p := (Vector2(ort.x, ort.z) - _ecke) / _zelle
	var r := maxf(radius / _zelle, 0.75)
	# Die Zellen im Kreis zaehlen, damit die Menge genau stimmt.
	var zahl := 0
	for z in range(maxi(ceili(p.y - r), 0), mini(floori(p.y + r), _n - 1) + 1):
		for x in range(maxi(ceili(p.x - r), 0), mini(floori(p.x + r), _n - 1) + 1):
			if Vector2(x, z).distance_to(p) <= r:
				zahl += 1
	if zahl:
		aus.append_array(PackedFloat32Array([p.x, p.y, r, menge / (zahl * _zelle * _zelle)]))


## Traegt alle Koerper der Gruppe "staut" ins Raster ein. true, wenn sich etwas geaendert hat.
func _suche_daemme() -> bool:
	var formen: Array[CollisionShape3D] = []
	var stand := 0
	for k in get_tree().get_nodes_in_group(&"staut"):
		for form: CollisionShape3D in k.find_children("*", "CollisionShape3D", true, false):
			if form.shape and not form.disabled:
				formen.append(form)
				var dreh := form.global_basis.get_euler()
				stand = hash([stand, form.shape, form.global_position.snappedf(0.03), dreh.snappedf(0.02)])
	if stand == _daemme:
		return false
	_daemme = stand
	_staut.fill(NICHTS)
	for form in formen:
		if not _formen.has(form.shape):
			_formen[form.shape] = form.shape.get_debug_mesh().get_aabb()
		var box: AABB = _formen[form.shape]
		var lage := form.global_transform
		var zurueck := lage.affine_inverse()
		var aussen := lage * box
		var von := (Vector2(aussen.position.x, aussen.position.z) - _ecke) / _zelle
		var bis := (Vector2(aussen.end.x, aussen.end.z) - _ecke) / _zelle
		for z in range(maxi(ceili(von.y), 0), mini(floori(bis.y), _n - 1) + 1):
			for x in range(maxi(ceili(von.x), 0), mini(floori(bis.x), _n - 1) + 1):
				var i := z * _n + x
				# Was hoch ueber dem Grund haengt, etwa eine Bruecke, staut nicht.
				if aussen.position.y > _boden[i] + 0.5:
					continue
				var p := zurueck * Vector3(_ecke.x + x * _zelle, aussen.get_center().y, _ecke.y + z * _zelle)
				if box.grow(_zelle * 0.3).has_point(p):
					_staut[i] = maxf(_staut[i], aussen.end.y)
	return true


## Nach Aenderungen am Gelaende im laufenden Spiel aufrufen.
func aktualisiere_boden() -> void:
	if _rechner == null:
		return
	var schwellen := _karte.wasserfaelle() if gemaltes_wasser else ([] as Array[Dictionary])
	for i in _boden.size():
		_boden[i] = _hoehe_mit_schwelle(Vector3(_ecke.x + (i % _n) * _zelle, 0, _ecke.y + (i / _n) * _zelle), schwellen)
	_finde_kanten()
	var bytes := _boden.to_byte_array()
	RenderingServer.call_on_render_thread(func() -> void:
		if _rechner:
			_rechner.rd.buffer_update(_puffer[0], 0, bytes.size(), bytes))

#endregion

#region Wasserfaelle

## Merkt sich alle Zellen, hinter denen es steil hinabgeht. Laeuft dort Wasser, stuerzt es als Strang hinunter.
func _finde_kanten() -> void:
	_kanten.clear()
	var weit := ceili(1.25 / _zelle)
	for z in range(1, _n - 1):
		for x in range(1, _n - 1):
			var i := z * _n + x
			var h := _boden[i]
			# Schnell aussortieren, was eben ist.
			if h - minf(minf(_boden[i - 1], _boden[i + 1]), minf(_boden[i - _n], _boden[i + _n])) < 0.25:
				continue
			var tief := h
			var ab := Vector2.ZERO
			for k in 8:
				var weg := Vector2i(Vector2.from_angle(k * PI / 4.0).round())
				var ziel := (Vector2i(x, z) + weg * (weit if k % 2 == 0 else roundi(weit * 0.71))).clampi(0, _n - 1)
				var dort := _boden[ziel.y * _n + ziel.x]
				# Nur die oberste Zelle zaehlt, nicht die Klippe selbst.
				var hinter := (Vector2i(x, z) - weg).clampi(0, _n - 1)
				if h - dort > STURZ_AB:
					ab += Vector2(weg).normalized() * (h - dort)
				if dort < tief and _boden[hinter.y * _n + hinter.x] - h < 0.35:
					tief = dort
			if h - tief < STURZ_AB or ab.length() < 0.1:
				continue
			ab = ab.normalized()
			var fuss := (Vector2(x, z) + ab * weit).round().clampf(0, _n - 1)
			var davor := (Vector2(x, z) + ab).round().clampf(0, _n - 1)
			if h - _boden[int(davor.y) * _n + int(davor.x)] < 0.25:
				continue
			_kanten.append({ zelle = i, fuss = int(fuss.y) * _n + int(fuss.x), ab = ab, ort = _ecke + Vector2(x, z) * _zelle, menge = 0.0 })
	if _straenge:
		_straenge.queue_free()
		_straenge = null
	if _kanten.is_empty():
		return
	_strang_material = ShaderMaterial.new()
	_strang_material.shader = STRANG_SHADER
	_strang_material.render_priority = 1
	_strang_material.set_shader_parameter(&"zelle", _zelle)
	_karte.richte_wasser_ein(_strang_material)
	_straenge = MultiMeshInstance3D.new()
	_straenge.multimesh = MultiMesh.new()
	_straenge.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_straenge.multimesh.use_custom_data = true
	_straenge.multimesh.mesh = _strang_mesh()
	_straenge.multimesh.instance_count = _kanten.size()
	_straenge.multimesh.visible_instance_count = 0
	_straenge.material_override = _strang_material
	_straenge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_straenge.top_level = true
	_straenge.custom_aabb = _flaeche.custom_aabb
	add_child(_straenge, false, INTERNAL_MODE_BACK)
	_straenge.global_transform = Transform3D(Basis(), Vector3(_ecke.x, 0, _ecke.y))


## Ein Schlauch mit 12 Seiten. UV.x laeuft rundherum, UV.y vom Rand nach unten, die Form macht der Shader.
func _strang_mesh() -> ArrayMesh:
	const RUND := 12
	const LANG := 18
	var orte := PackedVector3Array()
	var lagen := PackedVector2Array()
	var indizes := PackedInt32Array()
	for y in LANG + 1:
		for x in RUND + 1:
			orte.append(Vector3.ZERO)
			lagen.append(Vector2(x / float(RUND), y / float(LANG)))
			if x and y:
				var i := y * (RUND + 1) + x
				indizes.append_array(PackedInt32Array([i - RUND - 2, i - 1, i - RUND - 1, i - RUND - 1, i - 1, i]))
	var felder := []
	felder.resize(Mesh.ARRAY_MAX)
	felder[Mesh.ARRAY_VERTEX] = orte
	felder[Mesh.ARRAY_TEX_UV] = lagen
	felder[Mesh.ARRAY_INDEX] = indizes
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder)
	return mesh


## Nach jedem neuen Stand: Wo laeuft Wasser ueber eine Kante, und wie viel?
func _stelle_straenge() -> void:
	if _straenge == null:
		return
	var mm := _straenge.multimesh
	var zahl := 0
	var fuesse := PackedVector4Array() # Wo die Straenge aufschlagen, schaeumt das Becken.
	var jeder := maxi(ceili(_kanten.size() / 40.0) if mm.visible_instance_count > 40 else 1, 1)
	for k in _kanten:
		var i: int = k.zelle * 4
		var oben := _stand[i]
		var unten := maxf(_stand[k.fuss * 4], _boden[k.fuss])
		var tiefe := _stand[i + 1]
		var tempo := maxf(Vector2(_stand[i + 2], _stand[i + 3]).dot(k.ab), 0.0)
		# Direkt an der Kante ist es schon schnell und flach. Was zaehlt, sind Kubikmeter je Sekunde und Meter Breite.
		var strom := tiefe * tempo
		var soll := clampf(strom * 3.0, 0.0, 1.0) if oben - unten > 0.5 else 0.0
		k.menge = lerpf(k.menge, soll, 0.35)
		if k.menge < 0.03:
			continue
		var dick := clampf(strom * 1.3, 0.12, 2.2) * _karte.wasserfall_dicke
		var quer := Vector3(k.ab.y, 0, -k.ab.x)
		var vorn := Vector3(k.ab.x, 0, k.ab.y)
		var ort := Vector3(k.ort.x - _ecke.x, maxf(oben, _boden[k.zelle] + dick * 0.55), k.ort.y - _ecke.y)
		mm.set_instance_transform(zahl, Transform3D(quer, Vector3.UP, vorn, ort))
		mm.set_instance_custom_data(zahl, Color(0.9 + dick * 0.75, oben - unten, k.menge, dick))
		if zahl % jeder == 0 and fuesse.size() < 40:
			var auf: Vector2 = k.ort + k.ab * (0.9 + dick * 0.6)
			fuesse.append(Vector4(auf.x, auf.y, unten, k.menge * minf(0.5 + dick * 0.5, 1.2)))
		zahl += 1
	mm.visible_instance_count = zahl
	_material.set_shader_parameter(&"fuesse", fuesse.size())
	fuesse.resize(40)
	_material.set_shader_parameter(&"fuss", fuesse)

#endregion

#region Abfragen

## Giesst Wasser hinein, z. B. bei einem Dammbruch oder einer Attacke. "menge" in Kubikmetern, negativ schoepft ab.
func giesse(welt: Vector3, menge: float, radius := 1.0) -> void:
	_zugaben.append(Vector4(welt.x, welt.z, radius, menge))


## Gilt dieser Ort als Teil des Bereichs?
func deckt(welt: Vector3) -> bool:
	return _rechner != null and Rect2(_ecke, Vector2.ONE * (groesse - _zelle)).has_point(Vector2(welt.x, welt.z))


## Hier verschwindet das gemalte Wasser. Am Rand ueberlappen sich beide zwei Zellen weit.
func aussparung() -> Rect2:
	return Rect2(_ecke, Vector2.ONE * (groesse - _zelle)).grow(-_zelle * 2.0)


func tiefe_bei(welt: Vector3) -> float:
	return _lies(welt).y


func spiegel_bei(welt: Vector3) -> float:
	return _lies(welt).x


func stroemung_bei(welt: Vector3) -> Vector3:
	var w := _lies(welt)
	return Vector3(w.z, 0, w.w) if w.y > TROCKEN else Vector3.ZERO


## Kubikmeter im ganzen Bereich.
func wassermenge() -> float:
	var summe := 0.0
	for i in _n * _n:
		summe += _stand[i * 4 + 1]
	return summe * _zelle * _zelle


## Mittelt die nassen Zellen rundum: Spiegel, Tiefe, Stroemung. Ohne Wasser null Tiefe.
func _lies(welt: Vector3) -> Vector4:
	var p := ((Vector2(welt.x, welt.z) - _ecke) / _zelle).clampf(0.0, _n - 1.001)
	var x := int(p.x)
	var z := int(p.y)
	var t := p - Vector2(x, z)
	var summe := Vector4.ZERO
	var gewicht := 0.0
	var tiefe := 0.0
	for k in 4:
		var g := (t.x if k & 1 else 1.0 - t.x) * (t.y if k & 2 else 1.0 - t.y)
		var i := ((z + (k >> 1)) * _n + x + (k & 1)) * 4
		tiefe += _stand[i + 1] * g
		if _stand[i + 1] > TROCKEN:
			summe += Vector4(_stand[i], 0, _stand[i + 2], _stand[i + 3]) * g
			gewicht += g
	if gewicht < 0.25:
		return Vector4(_stand[(z * _n + x) * 4], 0, 0, 0)
	summe /= gewicht
	summe.y = maxf(tiefe, TROCKEN * 1.5)
	return summe

#endregion
