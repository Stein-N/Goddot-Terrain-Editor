extends RefCounted
## Macht unter Gebaeuden einen ebenen Bauplatz: Der Boden kommt auf ihre Hoehe und laeuft ringsum weich aus, Gras, Blumen
## und Baeume auf der Grundflaeche verschwinden. Das Gebaeude selbst bleibt, wo es ist.

const Daten := preload("terrain_daten.gd")
const RAND := 0.75 ## So weit bleibt der Boden rund um die Mauern eben und frei.
const UNTEN := 0.8 ## Nur was so tief liegt, gehoert zur Grundflaeche. Dachueberstaende zaehlen nicht.
const HOECHSTENS := 6.0 ## Schwebt oder steckt ein Gebaeude weiter weg vom Boden, stimmt etwas nicht.
const TIEFER := 0.03 ## So liegt der Boden knapp unter dem Fussboden, statt mit ihm zu flimmern.

## Grundflaeche eines Gebaeudes auf dem Raster der Karte.
class Platz:
	var hoehe := 0.0
	var bereich := Rect2i()
	var weit := PackedFloat32Array() ## Abstand jedes Punkts zur Grundflaeche in Metern.
	var boeschung := 0.0

	func abstand(x: int, z: int) -> float:
		if not bereich.has_point(Vector2i(x, z)):
			return INF
		return weit[(z - bereich.position.y) * bereich.size.x + x - bereich.position.x]


## Ebnet unter allen Gebaeuden, die auf diesem Terrain stehen. Liefert { vorher, nachher, bereich, ebenen, zahl, hinweis },
## "zahl" ist 0, wenn hier nichts zu tun war.
static func passe_an(terrain: TerrainWelt, gebaeude: Array[Node3D]) -> Dictionary:
	var d := terrain.daten
	var plaetze: Array[Platz] = []
	var hinweise := PackedStringArray()
	for g in gebaeude:
		var platz := _grundflaeche(terrain, g)
		if platz == null:
			continue
		var ab := _abstand_zum_boden(d, platz)
		if absf(ab) > HOECHSTENS:
			hinweise.append("%s ist %d m %s dem Boden und wurde ausgelassen. Setz es erst auf den Boden." % [g.name, roundi(absf(ab)), "über" if ab > 0.0 else "unter"])
			continue
		plaetze.append(platz)
	if plaetze.is_empty():
		return { zahl = 0, hinweis = " ".join(hinweise) }
	var bereich := Rect2i()
	for p in plaetze:
		var r := p.bereich.intersection(d.alles())
		bereich = bereich.merge(r) if bereich.has_area() else r
	var ebenen := Daten.Ebene.HOEHE | Daten.Ebene.GRAS | Daten.Ebene.OBJEKTE | Daten.Ebene.FOLIAGE
	var vorher := d.lies(bereich, ebenen)
	var n := d.punkte()
	var hoehen := d.hoehen.duplicate()
	for z in range(bereich.position.y, bereich.end.y):
		for x in range(bereich.position.x, bereich.end.x):
			# Zwischen zwei Haeusern geht der Boden vom einen zum anderen ueber.
			var kraft := 0.0
			var summe := 0.0
			var gewichte := 0.0
			var naechster := INF
			for p in plaetze:
				var e := p.abstand(x, z)
				if e >= RAND + p.boeschung:
					continue
				naechster = minf(naechster, e)
				var draussen := maxf(e - RAND, 0.0)
				var gewicht := 1.0 / (draussen * draussen + 0.0001)
				summe += (p.hoehe - TIEFER) * gewicht
				gewichte += gewicht
				kraft = maxf(kraft, 1.0 - smoothstep(0.0, p.boeschung, draussen))
			if gewichte == 0.0:
				continue
			var i := z * n + x
			hoehen[i] = lerpf(hoehen[i], summe / gewichte, kraft)
			if naechster <= RAND:
				d.boden_b[i * 4 + 3] = 0
				for k in d.foliage.size():
					if d.foliage[k].size() == n * n:
						d.foliage[k][i] = 0
	d.hoehen = hoehen
	_raeume_objekte(d, plaetze)
	d.geaendert = true
	return { zahl = plaetze.size(), hinweis = " ".join(hinweise), bereich = bereich, ebenen = ebenen, vorher = vorher, nachher = d.lies(bereich, ebenen) }


## Einzelne Baeume, Buesche und Steine auf dem Platz. Hecken, Zaeune und Mauern bleiben, sie stossen oft mit Absicht ans Haus.
static func _raeume_objekte(d: TerrainDaten, plaetze: Array[Platz]) -> void:
	for nr in d.typen.size():
		if d.typen[nr] == null or d.typen[nr].art != TerrainObjektTyp.Art.EINZELN:
			continue
		var liste := d.objekte[nr]
		var bleibt := PackedFloat32Array()
		for i in range(0, liste.size(), Daten.SCHRITT):
			var ort := (Vector2(liste[i], liste[i + 1]) + Vector2.ONE * d.groesse * 0.5) / Daten.ZELLE
			if not plaetze.any(func(p: Platz) -> bool: return p.abstand(roundi(ort.x), roundi(ort.y)) <= RAND):
				bleibt.append_array(liste.slice(i, i + Daten.SCHRITT))
		if bleibt.size() != liste.size():
			d.objekte[nr] = bleibt


## Mittlerer Abstand zum jetzigen Boden, positiv schwebt es. Ist der Platz schon eben, entfaellt die Boeschung, damit
## wiederholtes Druecken den Boden ringsum nicht immer weiter abtraegt.
static func _abstand_zum_boden(d: TerrainDaten, p: Platz) -> float:
	var summe := 0.0
	var zahl := 0
	var groesster := 0.0
	for z in range(p.bereich.position.y, p.bereich.end.y):
		for x in range(p.bereich.position.x, p.bereich.end.x):
			if x >= 0 and z >= 0 and x < d.punkte() and z < d.punkte() and p.abstand(x, z) <= RAND:
				var ab := p.hoehe - d.hoehen[z * d.punkte() + x]
				summe += ab
				groesster = maxf(groesster, absf(ab - TIEFER))
				zahl += 1
	if groesster < 0.02:
		p.boeschung = 0.001
	return summe / zahl if zahl else INF


static func _grundflaeche(terrain: TerrainWelt, gebaeude: Node3D) -> Platz:
	var um := terrain.global_transform.affine_inverse()
	var flaechen: Array[PackedVector3Array] = []
	var kasten := AABB()
	for teil: Node in [gebaeude] + gebaeude.find_children("*", "GeometryInstance3D", true, false):
		var form := teil as GeometryInstance3D
		if form == null or not form.is_visible_in_tree() or form is GPUParticles3D or form is CPUParticles3D or form is Label3D:
			continue
		var f := _dreiecke(form)
		if f.is_empty():
			continue
		f = (um * form.global_transform) * f
		for p in f:
			if kasten.size == Vector3.ZERO and flaechen.is_empty():
				kasten.position = p
				break
		flaechen.append(f)
		for p in f:
			kasten = kasten.expand(p)
	if flaechen.is_empty():
		return null
	# Meist liegt der Ursprung auf Hoehe des Fussbodens, das Fundament reicht tiefer. Sonst gilt die Unterkante.
	var platz := Platz.new()
	var ursprung := (um * gebaeude.global_position).y
	var unten := kasten.position.y
	platz.hoehe = ursprung if ursprung >= unten and ursprung <= unten + minf(kasten.size.y * 0.35, 2.0) else unten
	var d := terrain.daten
	var grenzen := Rect2(Vector2(kasten.position.x, kasten.position.z), Vector2(kasten.size.x, kasten.size.z))
	if not grenzen.intersects(Rect2(-Vector2.ONE * d.groesse * 0.5, Vector2.ONE * d.groesse)):
		return null
	# So weit muss die Boeschung reichen, damit man sie noch hinauflaufen kann.
	var ab := 0.0
	for x in 5:
		for z in 5:
			var ort := grenzen.position + grenzen.size * Vector2(x, z) * 0.25
			if d.ist_auf_karte(ort):
				ab = maxf(ab, absf(d.hoehe_bei(ort) - platz.hoehe))
	platz.boeschung = clampf(ab * 2.5, 1.5, 12.0)
	var halb := Vector2.ONE * d.groesse * 0.5
	var weite := RAND + platz.boeschung + Daten.ZELLE
	var von := Vector2i(((grenzen.position + halb) / Daten.ZELLE - Vector2.ONE * weite / Daten.ZELLE).floor())
	var bis := Vector2i(((grenzen.end + halb) / Daten.ZELLE + Vector2.ONE * weite / Daten.ZELLE).ceil())
	platz.bereich = Rect2i(von, bis - von + Vector2i.ONE)
	if platz.bereich.get_area() > 4000000:
		return null
	_miss_abstand(platz, flaechen, halb)
	return platz


## Alle Dreiecke in lokalen Koordinaten, je drei Punkte.
static func _dreiecke(form: GeometryInstance3D) -> PackedVector3Array:
	if form is MeshInstance3D:
		return (form as MeshInstance3D).mesh.get_faces() if (form as MeshInstance3D).mesh else PackedVector3Array()
	if form is CSGShape3D:
		var meshes := (form as CSGShape3D).get_meshes() # Nur die oberste Form einer Gruppe liefert etwas.
		return (meshes[1] as Mesh).get_faces() if meshes.size() > 1 and meshes[1] else PackedVector3Array()
	var k := form.get_aabb()
	if k.size == Vector3.ZERO:
		return PackedVector3Array()
	var a := k.position
	var b := a + Vector3(k.size.x, 0, 0)
	var c := a + Vector3(k.size.x, 0, k.size.z)
	var e := a + Vector3(0, 0, k.size.z)
	return PackedVector3Array([a, b, c, a, c, e])


static func _miss_abstand(platz: Platz, flaechen: Array[PackedVector3Array], halb: Vector2) -> void:
	var r := platz.bereich
	var b := r.size.x
	var belegt := PackedByteArray()
	belegt.resize(r.get_area())
	var grenze := platz.hoehe + UNTEN
	for f in flaechen:
		for i in range(0, f.size(), 3):
			if minf(f[i].y, minf(f[i + 1].y, f[i + 2].y)) > grenze:
				continue
			var p := PackedVector2Array()
			for k in 3:
				p.append((Vector2(f[i + k].x, f[i + k].z) + halb) / Daten.ZELLE - Vector2(r.position))
			var klein := p[0].min(p[1]).min(p[2])
			var gross := p[0].max(p[1]).max(p[2])
			for z in range(maxi(floori(klein.y - 0.5), 0), mini(ceili(gross.y + 0.5), r.size.y - 1) + 1):
				for x in range(maxi(floori(klein.x - 0.5), 0), mini(ceili(gross.x + 0.5), b - 1) + 1):
					if belegt[z * b + x]:
						continue
					# Waende sind von oben nur Striche, darum zaehlt auch die Naehe zu einer Seite.
					var ort := Vector2(x, z)
					var drin := Geometry2D.point_is_inside_triangle(ort, p[0], p[1], p[2])
					for k in 3:
						drin = drin or Geometry2D.get_closest_point_to_segment(ort, p[k], p[(k + 1) % 3]).distance_squared_to(ort) < 0.36
					if drin:
						belegt[z * b + x] = 1
	# Haeuser ohne Fussboden bestehen nur aus Waenden. Was von aussen nicht zu erreichen ist, gehoert auch dazu.
	var aussen := PackedByteArray()
	aussen.resize(belegt.size())
	var offen := PackedInt32Array([0])
	aussen[0] = 1
	while offen:
		var i := offen[-1]
		offen.remove_at(offen.size() - 1)
		var x := i % b
		for k: int in [i - 1 if x > 0 else -1, i + 1 if x < b - 1 else -1, i - b, i + b]:
			if k >= 0 and k < belegt.size() and not aussen[k] and not belegt[k]:
				aussen[k] = 1
				offen.append(k)
	platz.weit.resize(belegt.size())
	for i in belegt.size():
		platz.weit[i] = 1000.0 if aussen[i] else 0.0
	# Abstand in zwei Durchgaengen, vor und zurueck.
	const GERADE := Daten.ZELLE
	const SCHRAEG := Daten.ZELLE * 1.4142
	var w := platz.weit
	for i in w.size():
		var x := i % b
		if x > 0: w[i] = minf(w[i], w[i - 1] + GERADE)
		if i >= b:
			w[i] = minf(w[i], w[i - b] + GERADE)
			if x > 0: w[i] = minf(w[i], w[i - b - 1] + SCHRAEG)
			if x < b - 1: w[i] = minf(w[i], w[i - b + 1] + SCHRAEG)
	for i in range(w.size() - 1, -1, -1):
		var x := i % b
		if x < b - 1: w[i] = minf(w[i], w[i + 1] + GERADE)
		if i < w.size() - b:
			w[i] = minf(w[i], w[i + b] + GERADE)
			if x < b - 1: w[i] = minf(w[i], w[i + b + 1] + SCHRAEG)
			if x > 0: w[i] = minf(w[i], w[i + b - 1] + SCHRAEG)
	platz.weit = w
