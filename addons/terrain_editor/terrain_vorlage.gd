@tool
extends RefCounted
## Zerlegt eine Szene in Meshes und Kollisionsformen, damit viele Kopien gebuendelt gezeichnet werden koennen.

var meshes: Array[Mesh] = []
var mesh_lagen: Array[Transform3D] = []
var formen: Array[Shape3D] = []
var form_lagen: Array[Transform3D] = []
var masse := AABB()
var laenge := 1.0 ## Ausdehnung entlang der laengeren Seite.
var sichtweite := 0.0
var entlang_x := false ## Liegt die laengere Seite auf X (Zaun) oder Z (Hecke)?


func _init(szene: PackedScene) -> void:
	if szene == null or not szene.can_instantiate():
		return
	var wurzel := szene.instantiate()
	_sammle(wurzel, Transform3D.IDENTITY)
	wurzel.free()
	entlang_x = masse.size.x >= masse.size.z
	laenge = maxf(maxf(masse.size.x, masse.size.z), 0.1)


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
func pruefe(kette: bool, schwimmt: bool) -> PackedStringArray:
	if meshes.is_empty():
		return ["enthält kein sichtbares 3D-Modell"]
	var aus := PackedStringArray()
	var g := masse.size
	var groesste := maxf(g.x, maxf(g.y, g.z))
	if groesste > 30.0 or groesste < 0.1:
		aus.append("ist %s m groß, vermutlich stimmt der Maßstab nicht" % String.num(groesste, 2))
	if absf(masse.position.y) > maxf(0.15, g.y * 0.15) and not schwimmt:
		aus.append("steht nicht auf dem Ursprung (Unterkante bei %s m)" % String.num(masse.position.y, 2))
	var mitte := masse.get_center()
	var quer := absf(mitte.z if g.x >= g.z else mitte.x) if kette else maxf(absf(mitte.x), absf(mitte.z))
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
