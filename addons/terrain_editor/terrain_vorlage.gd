@tool
extends RefCounted
## Zerlegt eine Szene in Meshes und Kollisionsformen, damit viele Kopien gebuendelt gezeichnet werden koennen.

const Blende := preload("terrain_blende.gd")

var meshes: Array[Mesh] = []
var mesh_lagen: Array[Transform3D] = []
var formen: Array[Shape3D] = []
var form_lagen: Array[Transform3D] = []
var masse := AABB()
var laenge := 1.0 ## Ausdehnung entlang der laengeren Seite.
var sichtweite := 0.0
var stufen: Array[Array] = [] ## Je Mesh die Stufen zum Ueberblenden: { schwelle, mesh, von, bis }. Leer, wenn es nicht geht.
var blenden := {} ## Alle Materialien dafuer: [Vorbild, von, bis] -> ShaderMaterial
var entlang_x := false ## Liegt die laengere Seite auf X (Zaun) oder Z (Hecke)?


func _init(szene: PackedScene) -> void:
	if szene == null or not szene.can_instantiate():
		return
	var wurzel := szene.instantiate()
	_sammle(wurzel, Transform3D.IDENTITY)
	wurzel.free()
	entlang_x = masse.size.x >= masse.size.z
	laenge = maxf(maxf(masse.size.x, masse.size.z), 0.1)


## Gibt allen Meshes ohne LOD-Stufen welche. Nur dort aufrufen, wo gezeichnet wird, es dauert ein paar ms je Modell.
func ergaenze_lods() -> void:
	for i in meshes.size():
		meshes[i] = mit_lods(meshes[i])


## Zerlegt alle Meshes in Stufen, die weich ineinander uebergehen.
func bereite_blenden_vor() -> void:
	for mesh in meshes:
		var aus := []
		var geht: bool = mesh is ArrayMesh and mesh.get_blend_shape_count() == 0
		var felder := []
		var lods := []
		var volle := []
		for i in mesh.get_surface_count() if geht else 0:
			geht = geht and mesh.surface_get_primitive_type(i) == Mesh.PRIMITIVE_TRIANGLES and Blende.geht(mesh.surface_get_material(i))
			felder.append(mesh.surface_get_arrays(i))
			if felder[i][Mesh.ARRAY_INDEX] == null:
				felder[i][Mesh.ARRAY_INDEX] = PackedInt32Array(range(felder[i][Mesh.ARRAY_VERTEX].size()))
			lods.append(lod_stufen(mesh, i))
			volle.append(felder[i][Mesh.ARRAY_INDEX])
		if geht:
			var schwellen := Blende.waehle(lods, volle)
			for k in schwellen.size():
				var teil := ArrayMesh.new()
				var von := schwellen[k] * Blende.PIXEL
				var bis := schwellen[k + 1] * Blende.PIXEL if k + 1 < schwellen.size() else 0.0
				for i in felder.size():
					teil.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, Blende.nur_benutzte(felder[i], Blende.ecken_bei(lods[i], volle[i], schwellen[k])))
					teil.surface_set_material(i, blend_material(mesh.surface_get_material(i), von, bis))
				aus.append({ schwelle = schwellen[k], mesh = teil, von = von, bis = bis })
		stufen.append(aus)


func blend_material(vorbild: Material, von: float, bis: float) -> ShaderMaterial:
	var schluessel := [vorbild, von, bis]
	if not blenden.has(schluessel):
		blenden[schluessel] = Blende.baue_material(vorbild, von, bis)
	return blenden[schluessel]


func stelle_blenden_ein(details: float, breite: float) -> void:
	for m: ShaderMaterial in blenden.values():
		m.set_shader_parameter(&"blende_details", details)
		m.set_shader_parameter(&"blende_breite", breite)
		m.set_shader_parameter(&"blende_ende", sichtweite)


## Kopie des Meshs mit vereinfachten Stufen fuer die Ferne. Hat es schon welche, etwa aus einer .glb, bleibt es, wie es ist.
static func mit_lods(mesh: Mesh) -> Mesh:
	if not mesh is ArrayMesh or mesh.get_blend_shape_count() > 0:
		return mesh
	for i in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES or mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_BONES:
			return mesh
	var alt := ImporterMesh.from_mesh(mesh)
	var neu := ImporterMesh.new()
	var gibt_es := false
	for i in alt.get_surface_count():
		if alt.get_surface_lod_count(i) > 0:
			return mesh
		var felder := alt.get_surface_arrays(i)
		var stufen := _gute_stufen(felder)
		gibt_es = gibt_es or not stufen.is_empty()
		neu.add_surface(Mesh.PRIMITIVE_TRIANGLES, felder, [], stufen, alt.get_surface_material(i), alt.get_surface_name(i), alt.get_surface_format(i))
	return neu.get_mesh() if gibt_es else mesh


## Die LOD-Stufen einer Flaeche: { erlaubte Abweichung in Metern: Eckennummern }.
static func lod_stufen(mesh: Mesh, flaeche: int) -> Dictionary:
	var aus := {}
	if mesh is ArrayMesh:
		var stufen := ImporterMesh.from_mesh(mesh)
		for i in stufen.get_surface_lod_count(flaeche):
			aus[stufen.get_surface_lod_size(flaeche, i)] = stufen.get_surface_lod_indices(flaeche, i)
	return aus


## Laesst Godot vereinfachen und behaelt nur, was dem Modell noch aehnlich sieht. Sonst verlieren Baeume ihren Stamm,
## Zaeune ihre Pfosten und Mauern ihre Steine.
static func _gute_stufen(felder: Array) -> Dictionary:
	if felder[Mesh.ARRAY_INDEX] == null:
		felder[Mesh.ARRAY_INDEX] = PackedInt32Array(range(felder[Mesh.ARRAY_VERTEX].size()))
	var stufen := ImporterMesh.new()
	stufen.add_surface(Mesh.PRIMITIVE_TRIANGLES, felder)
	stufen.generate_lods(60.0, 25.0, [])
	var aus := {}
	if stufen.get_surface_lod_count(0) == 0 or stufen.get_surface_arrays(0)[Mesh.ARRAY_VERTEX].size() != felder[Mesh.ARRAY_VERTEX].size():
		return aus
	var voll := _eindruck(felder, felder[Mesh.ARRAY_INDEX])
	for i in stufen.get_surface_lod_count(0):
		var ecken := stufen.get_surface_lod_indices(0, i)
		var hier := _eindruck(felder, ecken)
		var umriss := true
		for achse in 3:
			umriss = umriss and hier.box.size[achse] >= voll.box.size[achse] * 0.92 - 0.001
		if not umriss or hier.flaeche < voll.flaeche * 0.8 or (hier.farbe as Vector3).distance_to(voll.farbe) > 0.05:
			break # Weitere Stufen sind noch groeber.
		# Godot rechnet auch verdrehte Normalen als Abweichung und schaltet damit viel spaeter um als noetig.
		aus[maxf(stufen.get_surface_lod_size(0, i) * 0.35, 0.01)] = ecken
	return aus


## Umriss, Oberflaeche und mittlere Farbe der Dreiecke.
static func _eindruck(felder: Array, ecken: PackedInt32Array) -> Dictionary:
	var orte: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
	var farben: PackedColorArray = felder[Mesh.ARRAY_COLOR] if felder[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var box := AABB(orte[ecken[0]], Vector3.ZERO)
	var summe := 0.0
	var farbe := Vector3.ZERO
	for i in range(0, ecken.size(), 3):
		var a := ecken[i]
		var b := ecken[i + 1]
		var c := ecken[i + 2]
		var gross := (orte[b] - orte[a]).cross(orte[c] - orte[a]).length() * 0.5
		summe += gross
		box = box.expand(orte[a]).expand(orte[b]).expand(orte[c])
		if farben:
			var f := farben[a] + farben[b] + farben[c]
			farbe += Vector3(f.r, f.g, f.b) * gross / 3.0
	return { box = box, flaeche = summe, farbe = farbe / maxf(summe, 0.000001) }


## Gibt Modellen ohne Kollision eine einfache Form.
func ergaenze_kollision(kette: bool) -> void:
	if formen or meshes.is_empty():
		return
	if kette:
		var box := BoxShape3D.new()
		box.size = masse.size.maxf(0.05)
		formen.append(box)
		form_lagen.append(Transform3D(Basis.IDENTITY, masse.get_center()))
	else:
		var stamm := CylinderShape3D.new()
		stamm.radius = clampf(minf(masse.size.x, masse.size.z) * 0.2, 0.1, 0.5)
		stamm.height = clampf(masse.end.y, 0.3, 3.0)
		formen.append(stamm)
		form_lagen.append(Transform3D(Basis.IDENTITY, Vector3.UP * stamm.height * 0.5))


func dreiecke() -> int:
	var summe := 0
	for mesh in meshes:
		for i in mesh.get_surface_count():
			var felder := mesh.surface_get_arrays(i)
			var indizes: Variant = felder[Mesh.ARRAY_INDEX]
			summe += (indizes.size() if indizes else felder[Mesh.ARRAY_VERTEX].size()) / 3
	return summe


## Prueft ein Modell gegen das Spec-Sheet (MODELLE.md) und nennt Auffaelligkeiten.
func pruefe(kette: bool, schwimmt: bool, am_hang := false) -> PackedStringArray:
	if meshes.is_empty():
		return ["enthält kein sichtbares 3D-Modell"]
	var aus := PackedStringArray()
	var g := masse.size
	var groesste := maxf(g.x, maxf(g.y, g.z))
	if groesste > 30.0 or groesste < 0.1:
		aus.append("ist %s m groß, vermutlich stimmt der Maßstab nicht" % String.num(groesste, 2))
	if am_hang:
		if masse.get_center().z < -0.05:
			aus.append("zeigt nach hinten in den Hang, +Z muss vom Hang weg zeigen")
	elif absf(masse.position.y) > maxf(0.15, g.y * 0.15) and not schwimmt:
		aus.append("steht nicht auf dem Ursprung (Unterkante bei %s m)" % String.num(masse.position.y, 2))
	var mitte := masse.get_center()
	var quer := absf(mitte.z if g.x >= g.z else mitte.x) if kette else maxf(absf(mitte.x), absf(mitte.z))
	if am_hang:
		quer = absf(mitte.x) # Nach vorn darf es ausladen.
	if quer > maxf(0.2, minf(g.x, g.z) * 0.3):
		aus.append("liegt %s m neben dem Ursprung" % String.num(quer, 2))
	if kette and (laenge < 0.5 or laenge > 4.0):
		aus.append("ist %s m lang, für Ketten passen 1 bis 3 m" % String.num(laenge, 1))
	if schwimmt and formen.is_empty():
		aus.append("hat keine Kollision, über Stege und Brücken kann man so nicht laufen")
	var anzahl := dreiecke()
	if anzahl > 20000:
		aus.append("hat %d Dreiecke, das bremst bei vielen Kopien" % anzahl)
	return aus


func _sammle(knoten: Node, lage: Transform3D) -> void:
	var node := knoten as Node3D
	if node:
		if not node.visible:
			return
		lage = lage * node.transform
	var modell := knoten as MeshInstance3D
	if modell and modell.mesh:
		var mesh := modell.mesh
		var kopie := false
		for i in mesh.get_surface_count():
			var ersatz := modell.material_override if modell.material_override else modell.get_surface_override_material(i)
			if ersatz:
				if not kopie:
					mesh = mesh.duplicate()
					kopie = true
				mesh.surface_set_material(i, ersatz)
		var box := lage * mesh.get_aabb()
		masse = box if meshes.is_empty() else masse.merge(box)
		meshes.append(mesh)
		mesh_lagen.append(lage)
	var form := knoten as CollisionShape3D
	if form and form.shape and not form.disabled:
		formen.append(form.shape)
		form_lagen.append(lage)
	for kind in knoten.get_children():
		_sammle(kind, lage)
