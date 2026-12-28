@tool
extends Node3D
## Zeigt die Aufkleber einer Karte als Decals und findet im Editor die Flaeche unter der Maus.

## Gelaende und gesetzte Objekte liegen zusaetzlich auf dieser Ebene. Aufkleber wirken nur dort,
## sonst wuerden sie auch auf vorbeilaufende Figuren abgebildet.
const EBENE := 1 << 19
const ALLE_EBENEN := 0xFFFFF
const FLACH_SHADER := preload("shader/aufkleber.gdshader")
const FLACH_SCHRITT := 0.25 ## So fein folgt eine Flaeche dem Boden, in Metern.

var terrain: TerrainWelt

static var _nass: ImageTexture
static var _fertige := {} ## Bild -> dasselbe mit Mipmaps.


func baue_neu() -> void:
	terrain._sicht_neu()
	for kind in get_children():
		remove_child(kind)
		kind.queue_free()
	if terrain.nur_zeichnen:
		return
	var d := terrain.daten
	var flach_zeichnen := terrain.ist_schnell() and not Engine.is_editor_hint()
	for nr in d.aufkleber_typen.size():
		var typ := d.aufkleber_typen[nr]
		if typ == null or typ.bilder.is_empty():
			continue
		var l := d.aufkleber[nr]
		var flaechen := {} # Block und Bild -> [SurfaceTool, Lage des Meshes]
		for i in range(0, l.size(), TerrainDaten.AUFKLEBER_SCHRITT):
			var ort := Vector3(l[i], l[i + 1], l[i + 2])
			var normale := Vector3(l[i + 3], l[i + 4], l[i + 5])
			if l[i + 9] > 0.5: # Auf dem Boden: folgt dem Gelaende, auch wenn es sich aendert.
				var flach := Vector2(ort.x, ort.z)
				ort.y = d.hoehe_bei(flach)
				normale = d.flaeche_bei(flach)
				if flach_zeichnen:
					var ziel := Vector2i(terrain._block_bei(flach), int(l[i + 8]) % typ.bilder.size())
					if not flaechen.has(ziel):
						flaechen[ziel] = [SurfaceTool.new(), ort]
						flaechen[ziel][0].begin(Mesh.PRIMITIVE_TRIANGLES)
					_lege_flaeche(flaechen[ziel][0], flaechen[ziel][1], typ, ziel.y, ort, normale, l[i + 6], l[i + 7])
					continue
			var decal := Decal.new()
			richte_ein(decal, typ, int(l[i + 8]), ort, normale, l[i + 6], l[i + 7], l[i + 10] > 0.5)
			add_child(decal)
		for ziel: Vector2i in flaechen:
			_zeige_flaechen(flaechen[ziel][0], typ, ziel.y, flaechen[ziel][1])


## Handys pruefen jedes Decal in der Naehe fuer jeden Bildpunkt des Bodens und zeigen hoechstens acht je Raster. Mit dem
## schnellen Boden-Shader wird aus einem Aufkleber auf dem Boden darum ein kleines Gitter, das dem Gelaende folgt.
func _lege_flaeche(st: SurfaceTool, mitte: Vector3, typ: TerrainAufkleberTyp, bild_nr: int, ort: Vector3, normale: Vector3, drehung: float, groesse: float) -> void:
	var bild := typ.bilder[bild_nr]
	if bild == null:
		return
	var masse := _masse(bild, groesse)
	var um := lage(ort, normale, drehung)
	var eben := normale.y > 0.9
	var schritt := FLACH_SCHRITT if eben else FLACH_SCHRITT * 0.5
	var tief := masse.y * 0.5
	var teile := Vector2i((Vector2(masse.x, masse.z) / schritt).ceil()).clampi(1, 24)
	var erste := st.get_meta(&"punkte", 0) as int
	for z in teile.y + 1:
		for x in teile.x + 1:
			var uv := Vector2(x, z) / Vector2(teile)
			var p := um * Vector3((uv.x - 0.5) * masse.x, 0.0, (uv.y - 0.5) * masse.z)
			var ab := 2.0 # Abstand vom Aufkleber im Vergleich zu seiner Tiefe. Ab 1 zeichnet der Shader nichts mehr.
			if eben:
				p.y = _sichtbare_hoehe(Vector2(p.x, p.z))
				ab = (p - ort).dot(normale) / tief
			else:
				var treffer := _triff_boden(p, normale, tief * 2.0)
				if treffer < INF:
					p += normale * treffer
					ab = treffer / tief
			var flach := Vector2(p.x, p.z)
			var n := terrain.daten.normale_um(flach, FLACH_SCHRITT)
			# Wie beim Decal: Was quer zu ihm steht, bleibt frei.
			st.set_color(Color(1, 1, 1, smoothstep(0.2, 0.5, n.dot(normale))))
			st.set_uv(uv)
			st.set_uv2(Vector2(_grobe_hoehe(flach) - p.y, ab))
			st.set_normal(n)
			st.set_tangent(Plane(um.basis.x.slide(n).normalized(), 1.0))
			st.add_vertex(p - mitte + n * 0.01)
	for z in teile.y:
		for x in teile.x:
			var a := erste + z * (teile.x + 1) + x
			for ecke: int in [a, a + 1, a + teile.x + 1, a + 1, a + teile.x + 2, a + teile.x + 1]:
				st.add_index(ecke)
	st.set_meta(&"punkte", erste + (teile.x + 1) * (teile.y + 1))


func _zeige_flaechen(st: SurfaceTool, typ: TerrainAufkleberTyp, bild_nr: int, mitte: Vector3) -> void:
	if not st.has_meta(&"punkte"):
		return
	var material := ShaderMaterial.new()
	material.shader = FLACH_SHADER
	material.render_priority = -1 # Unter das Wasser.
	material.set_shader_parameter(&"bild", _mit_mipmaps(typ.bilder[bild_nr]))
	material.set_shader_parameter(&"normalbild", _mit_mipmaps(typ.normalbilder[bild_nr]) if bild_nr < typ.normalbilder.size() else null)
	material.set_shader_parameter(&"farbe", Color(typ.farbe, typ.farbe.a * typ.deckkraft))
	material.set_shader_parameter(&"rauheit", 0.04 if typ.nass else 1.0)
	material.set_shader_parameter(&"sichtweite", typ.sichtweite)
	material.set_shader_parameter(&"grob_von", terrain._fern_ab() * 0.6)
	material.set_shader_parameter(&"grob_ab", terrain._fern_ab())
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = material
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = typ.sichtweite + terrain.raster_groesse * 0.75
	m.position = mitte
	add_child(m)


## Sucht von aussen nach innen, wo der Boden diese Gerade schneidet, hoechstens "weite" vor oder hinter dem Punkt.
## Liefert den Abstand entlang der Normale oder INF.
func _triff_boden(p: Vector3, normale: Vector3, weite: float) -> float:
	const SCHRITTE := 16
	var davor := 0.0
	for k in SCHRITTE + 1:
		var s := weite * (1.0 - 2.0 * k / SCHRITTE)
		var q := p + normale * s
		var ueber := q.y - _sichtbare_hoehe(Vector2(q.x, q.z))
		if ueber <= 0.0:
			if k == 0:
				return INF # Schon aussen im Boden.
			return s + 2.0 * weite / SCHRITTE * ueber / (ueber - davor)
		davor = ueber
	return INF


## Hoehe des feinen Gitters, wie es terrain.gdshader zeichnet: vier Dreiecke je Zelle um einen Punkt in der Mitte.
func _sichtbare_hoehe(ort: Vector2) -> float:
	var d := terrain.daten
	var n := d.punkte()
	var p := ((ort + Vector2.ONE * d.groesse * 0.5) / TerrainDaten.ZELLE).clamp(Vector2.ZERO, Vector2.ONE * (n - 1))
	var x := mini(int(p.x), n - 2)
	var z := mini(int(p.y), n - 2)
	var i := z * n + x
	var a := d.hoehen[i]
	var b := d.hoehen[i + 1]
	var c := d.hoehen[i + n]
	var e := d.hoehen[i + n + 1]
	var mitte := (a + e) * 0.5 if absf(a - e) < absf(b - c) else (b + c) * 0.5
	var f := p - Vector2(x + 0.5, z + 0.5)
	var quer := absf(f.x) >= absf(f.y)
	var t := maxf(absf(f.x), absf(f.y)) * 2.0 # 0 in der Mitte, 1 am Rand der Zelle.
	if t < 0.0001:
		return mitte
	var rand := 0.0
	if quer:
		rand = lerpf(a, c, f.y / t + 0.5) if f.x < 0.0 else lerpf(b, e, f.y / t + 0.5)
	else:
		rand = lerpf(a, b, f.x / t + 0.5) if f.y < 0.0 else lerpf(c, e, f.x / t + 0.5)
	return lerpf(mitte, rand, t)


## Hoehe des groben Gitters, das der Boden in der Ferne zeigt: doppelte Zellen, geteilt von rechts oben nach links unten.
func _grobe_hoehe(ort: Vector2) -> float:
	var d := terrain.daten
	var weite := TerrainDaten.ZELLE * 2.0
	var rand := Vector2.ONE * d.groesse * 0.5
	var p := (ort + rand) / weite
	var e := p.floor().clamp(Vector2.ZERO, Vector2.ONE * (d.groesse / weite - 1.0))
	var f := p - e
	var vorn := f.x + f.y <= 1.0
	var ecke := d.hoehe_bei((e if vorn else e + Vector2.ONE) * weite - rand)
	var g := f if vorn else Vector2(1.0 - f.y, 1.0 - f.x)
	var rechts := d.hoehe_bei((e + Vector2.RIGHT) * weite - rand)
	var unten := d.hoehe_bei((e + Vector2.DOWN) * weite - rand)
	return ecke * (1.0 - g.x - g.y) + rechts * g.x + unten * g.y


## Bilder fuer Aufkleber haben meist keine Mipmaps, fuer Decals erzeugt Godot sie selbst. Ohne flimmern sie in der Ferne.
static func _mit_mipmaps(textur: Texture2D) -> Texture2D:
	if textur == null:
		return null
	if not _fertige.has(textur):
		var bild := textur.get_image()
		if bild == null or bild.has_mipmaps():
			return textur
		bild = bild.duplicate()
		if bild.is_compressed() and bild.decompress() != OK:
			return textur
		bild.fix_alpha_edges()
		bild.generate_mipmaps()
		_fertige[textur] = ImageTexture.create_from_image(bild)
	return _fertige[textur]


static func _masse(bild: Texture2D, groesse: float) -> Vector3:
	var seiten := Vector2(bild.get_width(), bild.get_height())
	seiten *= groesse / maxf(maxf(seiten.x, seiten.y), 1.0)
	# Tief genug fuer Unebenheiten, aber nicht so tief, dass es durch duenne Mauern reicht.
	return Vector3(seiten.x, clampf(groesse * 0.5, 0.3, 1.5), seiten.y)


## Stellt ein Decal so ein, wie der Aufkleber aussehen soll. Auch fuer die Vorschau unter der Maus.
static func richte_ein(decal: Decal, typ: TerrainAufkleberTyp, bild_nr: int, ort: Vector3, normale: Vector3, drehung: float, groesse: float, fremd: bool) -> void:
	var bild := typ.bilder[bild_nr % typ.bilder.size()]
	if bild == null:
		return
	decal.texture_albedo = bild
	var nr := bild_nr % typ.bilder.size()
	decal.texture_normal = typ.normalbilder[nr] if nr < typ.normalbilder.size() else null
	decal.texture_orm = _nasse_flaeche() if typ.nass else null
	decal.modulate = Color(typ.farbe, typ.farbe.a * typ.deckkraft)
	decal.size = _masse(bild, groesse)
	decal.normal_fade = 0.35 # Verschmiert nicht auf quer stehenden Flaechen.
	decal.upper_fade = 0.05
	decal.lower_fade = 0.05
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = typ.sichtweite * 0.8
	decal.distance_fade_length = typ.sichtweite * 0.2
	decal.cull_mask = ALLE_EBENEN if fremd else EBENE
	decal.transform = lage(ort, normale, drehung)


## Y zeigt aus der Flaeche heraus, -Z zur Oberkante des Bildes: an Waenden nach oben, am Boden nach Norden.
static func lage(ort: Vector3, normale: Vector3, drehung: float) -> Transform3D:
	var n := normale.normalized()
	var oben := Vector3.UP if absf(n.y) < 0.75 else Vector3.FORWARD
	var z := -(oben - n * oben.dot(n)).normalized()
	return Transform3D(Basis(n.cross(z), n, z), ort).rotated_local(Vector3.UP, drehung)


## Drehung, mit der die Oberkante des Bildes in diese Richtung zeigt.
static func drehung_nach(normale: Vector3, richtung: Vector3) -> float:
	var b := lage(Vector3.ZERO, normale, 0.0).basis
	return atan2(-richtung.dot(b.x), -richtung.dot(b.z)) if richtung else 0.0


static func _nasse_flaeche() -> Texture2D:
	if _nass == null:
		var bild := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
		bild.fill(Color(1.0, 0.04, 0.0, 1.0)) # Verdeckung, Rauheit, Metall.
		_nass = ImageTexture.create_from_image(bild)
	return _nass


#region Flaeche unter der Maus

## Sucht die naechste Flaeche: Gelaende, gesetzte Objekte und andere Koerper der Szene.
## Alles in lokalen Koordinaten. Liefert { ort, normale, boden, fremd } oder {}.
func taste_ab(start: Vector3, richtung: Vector3, weite := 1000.0) -> Dictionary:
	var bestes := {}
	var naechste := weite
	var d := terrain.daten
	var p := d.strahl(start, richtung, weite)
	if p != Vector3.INF:
		naechste = start.distance_to(p)
		bestes = { ort = p, normale = d.flaeche_bei(Vector2(p.x, p.z)), boden = true, fremd = false }
	for gruppen: Dictionary in terrain._treffbar.values():
		for vorlage: TerrainWelt.Vorlage in gruppen:
			var radius: float = vorlage.masse.get_center().length() + vorlage.masse.size.length() * 0.5
			for lage_: Transform3D in gruppen[vorlage]:
				var ab := lage_.origin - start
				var entlang := ab.dot(richtung)
				var gross := radius * maxf(lage_.basis.x.length(), lage_.basis.y.length())
				if entlang < -gross or entlang - gross > naechste or (ab - richtung * entlang).length_squared() > gross * gross:
					continue
				for i in vorlage.meshes.size():
					var t := _strahl_mesh(vorlage.meshes[i], lage_ * vorlage.mesh_lagen[i], start, richtung)
					if t and start.distance_to(t.ort) < naechste:
						naechste = start.distance_to(t.ort)
						bestes = t
	var fremd := _strahl_koerper(start, richtung, naechste)
	return fremd if fremd else bestes


var _dreiecke := {} ## Mesh -> TriangleMesh


func _strahl_mesh(mesh: Mesh, lage_: Transform3D, start: Vector3, richtung: Vector3) -> Dictionary:
	var um := lage_.affine_inverse()
	var von := um * start
	var nach := um.basis * richtung
	if mesh.get_aabb().grow(0.01).intersects_ray(von, nach) == null:
		return {}
	if not _dreiecke.has(mesh):
		_dreiecke[mesh] = mesh.generate_triangle_mesh()
	var t: Dictionary = _dreiecke[mesh].intersect_ray(von, nach.normalized()) if _dreiecke[mesh] else {}
	if t.is_empty():
		return {}
	var normale: Vector3 = (um.basis.transposed() * t.normal).normalized()
	return { ort = lage_ * t.position, normale = -normale if normale.dot(richtung) > 0.0 else normale, boden = false, fremd = false }


## Eigene Modelle in der Szene, etwa Haeuser. Sie brauchen eine Kollision.
func _strahl_koerper(start: Vector3, richtung: Vector3, weite: float) -> Dictionary:
	var raum := get_world_3d().direct_space_state if is_inside_tree() else null
	if raum == null:
		return {}
	var ausser := terrain._eigene_koerper()
	for versuch in 8:
		var frage := PhysicsRayQueryParameters3D.create(to_global(start), to_global(start + richtung * weite), 0xFFFFFFFF, ausser)
		var t := raum.intersect_ray(frage)
		if t.is_empty() or start.distance_to(to_local(t.position)) > weite - 0.01:
			return {}
		if t.collider is Node and (t.collider as Node).has_meta(&"terrain_welt"):
			ausser.append(t.rid) # Kollision eines Terrains, dafuer gibt es genauere Wege.
			continue
		return { ort = to_local(t.position), normale = (global_basis.inverse() * t.normal).normalized(), boden = false, fremd = true }
	return {}

#endregion
