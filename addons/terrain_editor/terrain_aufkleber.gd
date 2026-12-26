@tool
extends Node3D
## Zeigt die Aufkleber einer Karte als Decals und findet im Editor die Flaeche unter der Maus.

## Gelaende und gesetzte Objekte liegen zusaetzlich auf dieser Ebene. Aufkleber wirken nur dort,
## sonst wuerden sie auch auf vorbeilaufende Figuren abgebildet.
const EBENE := 1 << 19
const ALLE_EBENEN := 0xFFFFF

var terrain: TerrainWelt

static var _nass: ImageTexture


func baue_neu() -> void:
	terrain._sicht_neu()
	for kind in get_children():
		remove_child(kind)
		kind.queue_free()
	if terrain.nur_zeichnen:
		return
	var d := terrain.daten
	for nr in d.aufkleber_typen.size():
		var typ := d.aufkleber_typen[nr]
		if typ == null or typ.bilder.is_empty():
			continue
		var l := d.aufkleber[nr]
		for i in range(0, l.size(), TerrainDaten.AUFKLEBER_SCHRITT):
			var ort := Vector3(l[i], l[i + 1], l[i + 2])
			var normale := Vector3(l[i + 3], l[i + 4], l[i + 5])
			if l[i + 9] > 0.5: # Auf dem Boden: folgt dem Gelaende, auch wenn es sich aendert.
				var flach := Vector2(ort.x, ort.z)
				ort.y = d.hoehe_bei(flach)
				normale = d.flaeche_bei(flach)
			var decal := Decal.new()
			richte_ein(decal, typ, int(l[i + 8]), ort, normale, l[i + 6], l[i + 7], l[i + 10] > 0.5)
			add_child(decal)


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
	var seiten := Vector2(bild.get_width(), bild.get_height())
	seiten *= groesse / maxf(maxf(seiten.x, seiten.y), 1.0)
	# Tief genug fuer Unebenheiten, aber nicht so tief, dass es durch duenne Mauern reicht.
	decal.size = Vector3(seiten.x, clampf(groesse * 0.5, 0.3, 1.5), seiten.y)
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

## Sucht die naechste Flaeche: Gelaende, Sprungkanten, gesetzte Objekte und andere Koerper der Szene.
## Alles in lokalen Koordinaten. Liefert { ort, normale, boden, fremd } oder {}.
func taste_ab(start: Vector3, richtung: Vector3, weite := 1000.0) -> Dictionary:
	var bestes := {}
	var naechste := weite
	var d := terrain.daten
	var p := d.strahl(start, richtung, weite)
	if p != Vector3.INF:
		naechste = start.distance_to(p)
		bestes = { ort = p, normale = d.flaeche_bei(Vector2(p.x, p.z)), boden = true, fremd = false }
	if terrain._kanten.mesh:
		var t := _strahl_mesh(terrain._kanten.mesh, Transform3D.IDENTITY, start, richtung)
		if t and start.distance_to(t.ort) < naechste:
			naechste = start.distance_to(t.ort)
			bestes = t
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
