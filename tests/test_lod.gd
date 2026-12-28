extends "res://tests/test_terrain.gd"
## Prueft die LOD-Stufen aller gesetzten Modelle, auch in gebogenen Reihen und an Wasserfaellen.
## Aufruf: godot --headless --path . --script res://tests/test_lod.gd

const Vorlage := TerrainWelt.Vorlage
const Kette := TerrainWelt.Kette


func _laufe() -> void:
	_pruefe_mitgeliefert()
	_pruefe_eigene()
	_pruefe_boegen()
	_pruefe_einstellung()
	_pruefe_uebergang()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _zeichne(zahlen: Array) -> String:
	return " > ".join(zahlen.map(func(n: int) -> String: return str(n)))


func _pruefe_mitgeliefert() -> void:
	print("Mitgelieferte Modelle")
	for datei in Array(DirAccess.get_files_at("res://addons/terrain_editor/objekte")).filter(func(d: String) -> bool: return d.get_extension() == "tres"):
		var typ: TerrainObjektTyp = load("res://addons/terrain_editor/objekte/" + datei)
		for szene in typ.szenen:
			var v := Vorlage.new(szene)
			var kiste := v.masse
			v.ergaenze_lods()
			for mesh in v.meshes:
				var felder := mesh.surface_get_arrays(0)
				var voll := Vorlage._eindruck(felder, felder[Mesh.ARRAY_INDEX])
				var stufen := Vorlage.lod_stufen(mesh, 0)
				var zahlen := [felder[Mesh.ARRAY_INDEX].size() / 3]
				var gut := not stufen.is_empty()
				var letzte := 0.0
				for abweichung: float in stufen:
					var ecken: PackedInt32Array = stufen[abweichung]
					var hier := Vorlage._eindruck(felder, ecken)
					gut = gut and ecken.size() / 3 < zahlen[-1] and abweichung > letzte
					for achse in 3:
						# Je Seite hoechstens so viel, wie die Stufe selbst als Abweichung angibt. Das ist dann unter einem Pixel.
						gut = gut and absf(hier.box.size[achse] - voll.box.size[achse]) < maxf(voll.box.size[achse] * 0.1, abweichung * 2.0)
					letzte = abweichung
					zahlen.append(ecken.size() / 3)
				_pruefe(gut and zahlen[-1] <= zahlen[0] * 0.55 and mesh.surface_get_material(0) != null and mesh.get_aabb().size.is_equal_approx(kiste.size), "%s: %s Dreiecke, Umriss bleibt" % [szene.resource_path.get_file(), _zeichne(zahlen)])
	_pruefe(TerrainWelt.Felsen.formen().all(func(m: Mesh) -> bool: return not Vorlage.lod_stufen(m, 0).is_empty()), "Felsen am Wasserfall haben Stufen")


func _szene(mesh: Mesh) -> PackedScene:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	var p := PackedScene.new()
	p.pack(m)
	m.free()
	return p


func _kugel() -> ArrayMesh:
	var k := SphereMesh.new()
	k.radial_segments = 32
	k.rings = 16
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, k.get_mesh_arrays())
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.RED
	mesh.surface_set_material(0, material)
	return mesh


func _pruefe_eigene() -> void:
	print("Eigene Modelle")
	var mesh := _kugel()
	var v := Vorlage.new(_szene(mesh))
	v.ergaenze_lods()
	_pruefe(not Vorlage.lod_stufen(v.meshes[0], 0).is_empty() and v.meshes[0].surface_get_material(0) == mesh.surface_get_material(0), "Ein Modell ohne Stufen bekommt welche und behaelt sein Material")
	_pruefe(Vorlage.lod_stufen(mesh, 0).is_empty(), "Das Original bleibt unveraendert")
	_pruefe(v.meshes[0].surface_get_arrays(0)[Mesh.ARRAY_INDEX] == mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX], "Aus der Naehe ist es dasselbe")
	_pruefe(Vorlage.mit_lods(v.meshes[0]) == v.meshes[0], "Vorhandene Stufen, etwa aus einer .glb, bleiben")
	var ohne_ecken := ArrayMesh.new()
	var felder := []
	felder.resize(Mesh.ARRAY_MAX)
	felder[Mesh.ARRAY_VERTEX] = mesh.get_faces()
	ohne_ecken.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder)
	_pruefe(Vorlage.mit_lods(ohne_ecken).get_faces().size() == mesh.get_faces().size(), "Meshes ohne Eckennummern machen keine Probleme")
	_pruefe(Vorlage.mit_lods(BoxMesh.new()) is BoxMesh, "Einfache Grundformen bleiben, wie sie sind")
	var linien := ArrayMesh.new()
	felder[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ONE])
	linien.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, felder)
	_pruefe(Vorlage.mit_lods(linien) == linien, "Linien auch")


func _pruefe_boegen() -> void:
	print("Gebogene Reihen")
	for datei: String in ["1_hecke", "2_zaun", "2a_steinmauer", "2b_ziegelmauer", "2c_stadtmauer"]:
		var typ := _typ(datei)
		var d := TerrainDaten.neu(64)
		var p := _reihe(typ, 2.0)
		var kreis := PackedVector2Array()
		for i in 60:
			kreis.append(Vector2.from_angle(i * 0.08) * 9.0)
		p.beginne(d, kreis[0])
		p.linie(kreis)
		p.beende()
		var t := TerrainWelt.new()
		t.daten = d
		root.add_child(t)
		var boegen := 0
		var gut := true
		var kleinste := INF
		var zahlen := [0, 0]
		for block in t._objekte:
			for m in block.get_children() if block else []:
				if not m is MeshInstance3D:
					continue
				boegen += 1
				var felder: Array = m.mesh.surface_get_arrays(0)
				var stufen := Vorlage.lod_stufen(m.mesh, 0)
				gut = gut and not stufen.is_empty()
				var voll := Vorlage._eindruck(felder, felder[Mesh.ARRAY_INDEX])
				for abweichung: float in stufen:
					kleinste = minf(kleinste, abweichung)
					var hier := Vorlage._eindruck(felder, stufen[abweichung])
					# Auch vereinfacht folgt die Reihe dem Bogen.
					gut = gut and hier.box.grow(0.12).encloses(voll.box) and voll.box.grow(0.12).encloses(hier.box)
				zahlen[0] += felder[Mesh.ARRAY_INDEX].size() / 3
				zahlen[1] += stufen.values()[-1].size() / 3 if stufen else 0
		_pruefe(boegen > 0 and gut and zahlen[1] < zahlen[0] * 0.55, "%s: im Bogen %s Dreiecke, Verlauf bleibt" % [typ.name, _zeichne(zahlen)])
		t.free()
	var gerade := Kette.Glied.new()
	gerade.b = Vector3(2, 0, 0)
	gerade.ta = Vector2.RIGHT
	gerade.tb = Vector2.RIGHT
	var rund := Kette.Glied.new()
	rund.b = Vector3(2, 0, 0)
	rund.ta = Vector2.from_angle(-0.4)
	rund.tb = Vector2.from_angle(0.4)
	_pruefe(Kette.woelbung(Kette.rahmen(gerade, 0, 1, 8)) < 0.001 and absf(Kette.woelbung(Kette.rahmen(rund, 0, 1, 8)) - 0.2) < 0.03, "Je enger die Kurve, desto spaeter wird vereinfacht")


func _pruefe_einstellung() -> void:
	print("Einstellung")
	var t := TerrainWelt.new()
	t.modell_details = 0.5
	t.daten = load("res://beispiel/beispiel_karte.res")
	root.add_child(t)
	var teile := func() -> Array:
		var aus := []
		for block: Node in t._objekte + [t._faelle]:
			if block:
				aus.append_array(block.get_children().filter(func(m: Node) -> bool: return (m is MeshInstance3D or m is MultiMeshInstance3D) and not m.is_queued_for_deletion()))
		return aus
	_pruefe(teile.call().size() > 20 and teile.call().all(func(m: GeometryInstance3D) -> bool: return m.lod_bias == 0.5), "Gilt fuer alle Modelle und Felsen (%d Teile)" % teile.call().size())
	t.modell_details = 2.0
	_pruefe(teile.call().all(func(m: GeometryInstance3D) -> bool: return m.lod_bias == 2.0), "Laesst sich im Spiel umstellen")
	t._baue_alle_objekte()
	t._baue_faelle()
	_pruefe(teile.call().all(func(m: GeometryInstance3D) -> bool: return m.lod_bias == 2.0), "Gilt auch fuer neu Gebautes")
	_pruefe(t._kacheln.all(func(m: MeshInstance3D) -> bool: return m.lod_bias == 1.0 and Vorlage.lod_stufen(m.mesh, 0).is_empty()), "Das Gelaende bleibt, wie es war")
	t.free()


## Alle Nodes, die Modelle zeichnen, mit ihren Stufen.
func _modelle(t: TerrainWelt) -> Array:
	var aus := []
	for block: Node in t._objekte + [t._faelle]:
		if block:
			aus.append_array(block.get_children().filter(func(m: Node) -> bool: return (m is MeshInstance3D or m is MultiMeshInstance3D) and not m.is_queued_for_deletion()))
	return aus


func _pruefe_uebergang() -> void:
	print("Weicher Uebergang")
	const NUR_SCHATTEN := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var t := TerrainWelt.new()
	t.daten = load("res://beispiel/beispiel_karte.res")
	root.add_child(t)
	var alle := _modelle(t)
	_pruefe(alle.all(func(m: GeometryInstance3D) -> bool: return m.get_child_count() >= 2 and m.cast_shadow == NUR_SCHATTEN), "Jedes mitgelieferte Modell blendet zwischen seinen Stufen (%d Teile)" % alle.size())
	# Jede Stufe beginnt genau dort, wo die davor endet, sonst gaebe es Loecher oder doppelte Bilder.
	var luecken := 0
	var zu_frueh := 0
	var kopien := 0
	for m: GeometryInstance3D in alle:
		var stufen := m.get_children()
		luecken += int(stufen[0].get_meta(&"stufe")[0] != 0.0 or stufen[-1].get_meta(&"stufe")[1] != 0.0)
		for k in stufen.size():
			var w: Array = stufen[k].get_meta(&"stufe")
			luecken += int(k > 0 and w[0] != stufen[k - 1].get_meta(&"stufe")[1])
			var material: ShaderMaterial = stufen[k].material_override if stufen[k].material_override else (stufen[k].mesh if stufen[k] is MeshInstance3D else stufen[k].multimesh.mesh).surface_get_material(0)
			luecken += int(material.get_shader_parameter(&"blende_von") != w[0] or material.get_shader_parameter(&"blende_bis") != w[1])
			# Ein Block darf erst wegfallen, wenn auch sein naechster Punkt schon ausgeblendet ist.
			zu_frueh += int(w[1] > 0.0 and stufen[k].visibility_range_end < w[1] + w[3] - 0.01) + int(stufen[k].visibility_range_begin > maxf(w[0] * 0.7 - w[3], 0.0) + 0.01)
			if m is MultiMeshInstance3D:
				kopien += int(stufen[k].multimesh.instance_count != m.multimesh.instance_count or stufen[k].multimesh.get_instance_transform(0) != m.multimesh.get_instance_transform(0))
	_pruefe(luecken == 0, "Die Stufen schliessen lueckenlos aneinander an (%d Fehler)" % luecken)
	_pruefe(zu_frueh == 0, "Kein Block verschwindet, bevor er ausgeblendet ist (%d)" % zu_frueh)
	_pruefe(kopien == 0, "Alle Stufen stehen an derselben Stelle")
	t.modell_details = 0.5
	var halb := alle.all(func(m: GeometryInstance3D) -> bool: return m.get_children().all(func(k: GeometryInstance3D) -> bool:
		var w: Array = k.get_meta(&"stufe")
		return w[1] == 0.0 or absf(k.visibility_range_end - (minf(w[1] * 0.5, w[2] if w[2] > 0.0 else INF) + w[3])) < 0.01))
	_pruefe(halb and t._vorlagen.values().all(func(v: Vorlage) -> bool: return v.blenden.values().all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter(&"blende_details") == 0.5)), "Modell Details verschiebt auch den Uebergang")
	t.weicher_uebergang = 0.0
	_pruefe(_modelle(t).size() == alle.size() and _modelle(t).all(func(m: GeometryInstance3D) -> bool: return m.get_child_count() == 0 and m.cast_shadow != NUR_SCHATTEN), "Abschaltbar")
	t.weicher_uebergang = 0.5
	_pruefe(_modelle(t).all(func(m: GeometryInstance3D) -> bool: return m.get_child_count() >= 2), "Und wieder an")

	# Das feine Gitter ist beim Umschalten schon ueberall angeglichen.
	var ab: float = t._material.get_shader_parameter(&"grob_ab")
	var gut := 0
	for i in t._wasser.size():
		var fein := t._kacheln[i * 2]
		gut += int(fein.visibility_range_end == t._kacheln[i * 2 + 1].visibility_range_begin and fein.visibility_range_end - fein.custom_aabb.size.length() * 0.5 >= ab - 0.01)
	_pruefe(gut == t._wasser.size(), "Der Boden wechselt erst, wenn er sich angeglichen hat")
	t.free()

	print("Materialien")
	const Blende := Vorlage.Blende
	var glas := StandardMaterial3D.new()
	glas.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rand := StandardMaterial3D.new()
	rand.rim_enabled = true
	_pruefe(Blende.geht(null) and Blende.geht(StandardMaterial3D.new()) and not Blende.geht(glas) and not Blende.geht(rand) and not Blende.geht(ShaderMaterial.new()), "Nur was sich genau nachbauen laesst, wird ueberblendet")
	var kugel := _kugel()
	kugel.surface_set_material(0, glas)
	var v := Vorlage.new(_szene(kugel))
	v.ergaenze_lods()
	v.bereite_blenden_vor()
	_pruefe(v.stufen[0].is_empty() and not Vorlage.lod_stufen(v.meshes[0], 0).is_empty(), "Der Rest behaelt Godots LOD")
