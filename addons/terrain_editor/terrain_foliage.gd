@tool
extends Node3D
## Zeichnet den dichten Bewuchs. Baut nur Bloecke in Sichtweite und verteilt die Arbeit auf mehrere Bilder.

const Vorlage := preload("terrain_vorlage.gd")
const SHADER := preload("shader/foliage.gdshader")
const KANTE := 16 ## Hoechste Kantenlaenge eines Blocks in Metern.
const ZEIT_JE_BILD := 4000 ## Mikrosekunden, die der Aufbau je Bild kosten darf.

var terrain: TerrainWelt

var _bloecke := {} ## Nummer -> Node3D mit den Meshes.
var _offen := {} ## Nummern, die noch gebaut werden muessen.
var _varianten := {} ## Typ -> Array aus { mesh, lage, hoehe }.
var _materialien: Array[ShaderMaterial] = []
var _belegt := {} ## Nummern mit gemaltem Bewuchs.
var _muster: Node3D ## Nur kurz beim Start da, siehe zeige_muster().
var _auftrag: Auftrag ## Der Block, der gerade ueber mehrere Bilder hinweg entsteht.

## Ein halb fertiger Block. Bei dichtem Bewuchs dauert einer laenger, als ein Bild Zeit hat.
class Auftrag:
	var nr := 0
	var block := Node3D.new()
	var sorte := 0 ## Stelle in foliage_typen.
	var zeile := 0 ## Rasterzeile im Block, bis zu der diese Sorte fertig ist.
	var puffer: Array[PackedFloat32Array] = [] ## Je Pflanzenart die Lagen fuer das MultiMesh.
	var belegt := PackedInt32Array() ## So viele Werte davon sind schon geschrieben.


## Nie groesser als ein Raster des Terrains, damit er mit ihm ausgeblendet werden kann.
func _kante() -> int:
	return mini(KANTE, terrain.raster_groesse)


func _je_seite() -> int:
	return terrain.daten.groesse / _kante()


## Verwirft alles und plant den Neuaufbau, z. B. nach Aenderungen an einem Typ.
func baue_neu() -> void:
	_verwirf_auftrag()
	for nr: int in _bloecke:
		_entferne(nr)
	_bloecke.clear()
	_varianten.clear()
	_materialien.clear()
	_offen.clear()
	_belegt.clear()
	if terrain.daten.foliage:
		for nr in _je_seite() * _je_seite():
			_plane(nr)


## Plant alle Bloecke, die dieser Bereich beruehrt. "sofort" baut sie gleich, fuer die Vorschau beim Malen.
func aktualisiere(bereich: Rect2i, sofort := false) -> void:
	if terrain.daten.foliage.is_empty():
		if _bloecke:
			baue_neu()
		return
	var je := roundi(_kante() / TerrainDaten.ZELLE)
	var letzte := _je_seite() - 1
	var von := ((bereich.position - Vector2i.ONE) / je).clampi(0, letzte)
	var bis := (bereich.end / je).clampi(0, letzte)
	for z in range(von.y, bis.y + 1):
		for x in range(von.x, bis.x + 1):
			var nr := z * (letzte + 1) + x
			_plane(nr)
			if sofort and _offen.has(nr):
				_baue(nr)


## Fuer Grasmodelle, die TerrainWelt selbst verteilt: Von diesem Node braucht sie nur Meshes und Materialien.
func vergiss_modelle() -> void:
	_varianten.clear()
	_materialien.clear()


func stelle_sichtweite_ein(meter: float) -> void:
	for m in _materialien:
		m.set_shader_parameter(&"sichtweite", meter)


## Baut alles auf einmal, unabhaengig von der Entfernung.
func baue_alles() -> void:
	if _auftrag:
		_baue_weiter(_auftrag)
	for nr: int in _offen.keys():
		_baue(nr)


func anzahl() -> int:
	var summe := 0
	for block: Node3D in _bloecke.values():
		for m: MultiMeshInstance3D in block.get_children():
			summe += m.multimesh.instance_count
	return summe


func _exit_tree() -> void:
	_verwirf_auftrag()


func _verwirf_auftrag() -> void:
	if _auftrag:
		_offen[_auftrag.nr] = true
		_auftrag.block.free()
		_auftrag = null


func _plane(nr: int) -> void:
	if _auftrag and _auftrag.nr == nr:
		_verwirf_auftrag()
	if _ist_bewachsen(nr):
		_belegt[nr] = true
		_offen[nr] = true
	else:
		_belegt.erase(nr)
		_offen.erase(nr)
		_entferne(nr)
		_bloecke.erase(nr)


func _ist_bewachsen(nr: int) -> bool:
	var n := terrain.daten.punkte()
	var je := roundi(_kante() / TerrainDaten.ZELLE)
	var start := Vector2i(nr % _je_seite(), nr / _je_seite()) * je
	for feld in terrain.daten.foliage:
		for z in range(start.y, start.y + je):
			var zeile := feld.slice(z * n + start.x, z * n + start.x + je)
			if zeile.count(0) < je:
				return true
	return false


func _mitte(nr: int) -> Vector3:
	var halb := terrain.daten.groesse * 0.5
	return Vector3((nr % _je_seite() + 0.5) * _kante() - halb, 0, (nr / _je_seite() + 0.5) * _kante() - halb)


func _process(_delta: float) -> void:
	if terrain == null:
		return
	if is_instance_valid(terrain.spieler) and terrain.spieler.is_inside_tree():
		for m in _materialien:
			m.set_shader_parameter(&"spieler", terrain.spieler.global_position)
	if _belegt.is_empty():
		return
	var kamera := terrain.spielkamera() if not Engine.is_editor_hint() else null
	if kamera == null:
		if _offen and Engine.is_editor_hint():
			_arbeite(_offen.keys())
		return
	var hier := to_local(kamera.global_position)
	var weit := 0.0
	for t in terrain.daten.foliage_typen:
		if t:
			weit = maxf(weit, t.sichtweite)
	weit += _kante()
	for nr: int in _bloecke.keys():
		if _abstand(nr, hier) > weit + _kante() * 2:
			_entferne(nr)
			_bloecke.erase(nr)
			_offen[nr] = true
	if _offen.is_empty() and _auftrag == null:
		return
	var nah := _offen.keys().filter(func(nr: int) -> bool: return _abstand(nr, hier) < weit)
	nah.sort_custom(func(a: int, b: int) -> bool: return _abstand(a, hier) < _abstand(b, hier))
	_arbeite(nah)


func _abstand(nr: int, hier: Vector3) -> float:
	var m := _mitte(nr)
	return Vector2(m.x - hier.x, m.z - hier.z).length()


## Baut ein Bild lang an diesen Bloecken weiter, einen nach dem anderen.
func _arbeite(nummern: Array) -> void:
	var ende := Time.get_ticks_usec() + ZEIT_JE_BILD
	var k := 0
	while Time.get_ticks_usec() < ende:
		if _auftrag == null:
			if k >= nummern.size():
				return
			_beginne(nummern[k])
			k += 1
		_baue_weiter(_auftrag, ende)


func _entferne(nr: int) -> void:
	if _bloecke.has(nr):
		var block: Node3D = _bloecke[nr]
		remove_child(block)
		block.queue_free()


func _baue(nr: int) -> void:
	_verwirf_auftrag()
	_beginne(nr)
	_baue_weiter(_auftrag)


func _beginne(nr: int) -> void:
	_offen.erase(nr)
	_auftrag = Auftrag.new()
	_auftrag.nr = nr


## Arbeitet, bis der Block steht oder "ende" erreicht ist, eine Zeit wie von Time.get_ticks_usec().
func _baue_weiter(a: Auftrag, ende := INF) -> void:
	var je := roundi(_kante() / TerrainDaten.ZELLE)
	var typen := terrain.daten.foliage_typen
	while a.sorte < typen.size():
		var typ := typen[a.sorte]
		var varianten := _hole_varianten(typ) if typ and not typ.ist_leer() else []
		if varianten:
			if a.zeile == 0:
				a.puffer.clear()
				for v in int(varianten[-1].art) + 1:
					a.puffer.append(PackedFloat32Array())
				a.belegt.resize(a.puffer.size())
				a.belegt.fill(0)
			while a.zeile < je:
				_baue_zeile(a, typ)
				a.zeile += 1
				if Time.get_ticks_usec() > ende:
					return
			_zeige_sorte(a, typ, varianten)
		a.sorte += 1
		a.zeile = 0
	_auftrag = null
	_entferne(a.nr)
	_bloecke[a.nr] = a.block
	add_child(a.block)
	if terrain._sicht:
		terrain._sicht.ergaenze(a.block, _mitte(a.nr))


## Setzt alle Pflanzen einer Sorte in einer Rasterzeile.
func _baue_zeile(a: Auftrag, typ: TerrainFoliageTyp) -> void:
	const ZELLE := TerrainDaten.ZELLE
	var d := terrain.daten
	var feld := d.foliage[a.sorte]
	var n := d.punkte()
	var h := d.hoehen
	var w := d.wasser
	var boden_a := d.boden_a
	var boden_b := d.boden_b
	var weitere: Array[PackedByteArray] = []
	for anteile: PackedByteArray in [d.boden_c, d.boden_d, d.boden_e, d.boden_f]:
		if anteile:
			weitere.append(anteile)
	var je := roundi(_kante() / ZELLE)
	var links := a.nr % _je_seite() * je
	var z := a.nr / _je_seite() * je + a.zeile
	var halb := d.groesse * 0.5
	var je_zelle := typ.dichte * ZELLE * ZELLE / 255.0
	var unter_wasser := typ.wo == TerrainFoliageTyp.Wo.UNTER_WASSER
	var klein := typ.skala_min
	var gross := typ.skala_max
	var arten := a.puffer.size()
	var zufall := RandomNumberGenerator.new()
	for x in range(links, links + je):
		var i := z * n + x
		if feld[i] == 0:
			continue
		var hier := h[i]
		if (not w.is_empty() and w[i] > hier) != unter_wasser:
			continue
		var rechts := h[i + 1] - hier
		var unten := h[i + n] - hier
		if absf(rechts) > 0.45 or absf(unten) > 0.45:
			continue # An Klippen waechst nichts.
		var m := i * 4
		if not unter_wasser:
			if not typ.auf_sand and boden_a[m + 1] > 110:
				continue
			if not typ.auf_wegen:
				var weg := boden_a[m] + boden_a[m + 2] + boden_b[m] + boden_b[m + 1] + boden_b[m + 2] # Erde, Fels, Pflaster, Asphalt, Kies.
				for anteile in weitere:
					weg += anteile[m] + anteile[m + 1] + anteile[m + 2] + anteile[m + 3]
				if weg > 100:
					continue
		# Fester Zufall je Punkt, damit beim Malen nichts springt.
		zufall.seed = hash(i * 31 + a.sorte)
		for pflanze in int(feld[i] * je_zelle + zufall.randf()):
			var fx := zufall.randf()
			var fz := zufall.randf()
			var winkel := zufall.randf() * TAU
			var skala := zufall.randf_range(klein, gross)
			var co := cos(winkel) * skala
			var si := sin(winkel) * skala
			var art := zufall.randi() % arten
			var b := a.puffer[art]
			var k := a.belegt[art]
			if k == b.size():
				b.resize(maxi(k * 2, 1536)) # Was zu viel ist, faellt am Ende weg. Neues ist ueberall 0.
			b[k] = co
			b[k + 2] = si
			b[k + 3] = (x + fx) * ZELLE - halb
			b[k + 5] = skala
			b[k + 7] = hier + rechts * fx + unten * fz - 0.02
			b[k + 8] = -si
			b[k + 10] = co
			b[k + 11] = (z + fz) * ZELLE - halb
			a.belegt[art] = k + 12


func _zeige_sorte(a: Auftrag, typ: TerrainFoliageTyp, varianten: Array) -> void:
	for art in a.puffer.size():
		a.puffer[art].resize(a.belegt[art])
	for v: Dictionary in varianten:
		var daten_ := a.puffer[v.art]
		if daten_.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = v.mesh
		mm.instance_count = daten_.size() / 12
		mm.buffer = daten_
		var anzeige := MultiMeshInstance3D.new()
		anzeige.multimesh = mm
		if v.lage != Transform3D.IDENTITY:
			for i in mm.instance_count:
				mm.set_instance_transform(i, mm.get_instance_transform(i) * v.lage)
		# Vorher ist jede Pflanze im Shader schon weggeschrumpft, hier verschwindet nur noch Unsichtbares.
		anzeige.visibility_range_end = typ.sichtweite + _kante() * 0.75
		anzeige.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if typ.schatten else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		a.block.add_child(anzeige)


## Stellt von jeder gemalten Sorte eine Pflanze auf, damit ihr Material schon beim Laden uebersetzt wird, siehe TerrainWelt._zeichne_vor().
func zeige_muster(an: bool) -> void:
	if _muster:
		_muster.free()
		_muster = null
	if not an or _belegt.is_empty():
		return
	_muster = Node3D.new()
	add_child(_muster)
	for k in terrain.daten.foliage_typen.size():
		var typ := terrain.daten.foliage_typen[k]
		if typ == null or typ.ist_leer() or terrain.daten.foliage[k].count(0) == terrain.daten.foliage[k].size():
			continue
		for v: Dictionary in _hole_varianten(typ):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = v.mesh
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			var anzeige := MultiMeshInstance3D.new()
			anzeige.multimesh = mm
			anzeige.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if typ.schatten else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_muster.add_child(anzeige)


#region Meshes und Materialien

## Alle Meshes eines Typs. "art" zaehlt die Pflanzen, ein Modell kann aus mehreren Meshes bestehen.
func _hole_varianten(typ: TerrainFoliageTyp) -> Array:
	if _varianten.has(typ):
		return _varianten[typ]
	var aus := []
	var art := 0
	for szene in typ.modelle:
		if szene == null:
			continue
		var v := Vorlage.new(szene)
		if v.meshes.is_empty():
			continue
		for i in v.meshes.size():
			aus.append({ art = art, mesh = _faerbe_modell(v.meshes[i], typ, maxf(v.masse.end.y, 0.05)), lage = v.mesh_lagen[i] })
		art += 1
	for bild in typ.bilder:
		if bild == null:
			continue
		aus.append({ art = art, mesh = _kreuz(bild, typ), lage = Transform3D.IDENTITY })
		art += 1
	_varianten[typ] = aus
	return aus


func _neues_material(typ: TerrainFoliageTyp, hoehe: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.render_priority = 1 # Nach den Baeumen, siehe TerrainWelt.baue_neu().
	m.set_shader_parameter(&"farbe", typ.farbe)
	m.set_shader_parameter(&"hoehe", hoehe)
	m.set_shader_parameter(&"wind", typ.wind)
	m.set_shader_parameter(&"variation", typ.farbvariation)
	m.set_shader_parameter(&"weicht_aus", typ.weicht_aus)
	m.set_shader_parameter(&"sichtweite", terrain.gras_sichtweite if typ is TerrainGrasTyp else typ.sichtweite)
	_materialien.append(m)
	return m


## Uebertraegt Farbe und Textur eines Modells in den Wind-Shader. Eigene Shader bleiben unangetastet.
func _faerbe_modell(mesh: Mesh, typ: TerrainFoliageTyp, hoehe: float) -> Mesh:
	if typ.wind <= 0.0:
		return mesh
	var kopie := mesh.duplicate() as Mesh
	for i in mesh.get_surface_count():
		var alt := mesh.surface_get_material(i)
		if alt is ShaderMaterial:
			continue
		var neu := _neues_material(typ, hoehe)
		var standard := alt as BaseMaterial3D
		if standard:
			neu.set_shader_parameter(&"farbe", standard.albedo_color * typ.farbe)
			neu.set_shader_parameter(&"textur", standard.albedo_texture)
			neu.set_shader_parameter(&"mit_punktfarben", standard.vertex_color_use_as_albedo)
			neu.set_shader_parameter(&"punktfarben_srgb", standard.vertex_color_is_srgb)
			if standard.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				neu.set_shader_parameter(&"ausschnitt", standard.alpha_scissor_threshold)
		kopie.surface_set_material(i, neu)
	return kopie


## Drei gekreuzte Flaechen mit dem Bild, unten auf dem Boden.
func _kreuz(bild: Texture2D, typ: TerrainFoliageTyp) -> Mesh:
	var hoch := typ.bild_hoehe
	var breit := hoch * bild.get_width() / maxf(bild.get_height(), 1.0) * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var quer := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3.0) * breit
		var oben := Vector3.UP * hoch
		for p: Array in [[-quer, 0, 1], [-quer + oben, 0, 0], [quer + oben, 1, 0], [-quer, 0, 1], [quer + oben, 1, 0], [quer, 1, 1]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p[1], p[2]))
			st.add_vertex(p[0])
	st.index()
	var m := _neues_material(typ, hoch)
	m.set_shader_parameter(&"textur", bild)
	m.set_shader_parameter(&"ausschnitt", 0.5)
	st.set_material(m)
	return st.commit()

#endregion
