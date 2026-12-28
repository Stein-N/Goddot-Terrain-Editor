extends SceneTree
## Zeichnet die Vorschaubilder der mitgelieferten Typen nach addons/terrain_editor/objekte, je Typ ein PNG mit seinem Namen.
## Aufruf ohne --headless, denn gezeichnet wird wirklich: godot --path . --script res://tools/vorschau_bauen.gd
## Nur einzelne: dahinter noch -- 6a_holzbruecke 1_hecke

const Vorlage := preload("res://addons/terrain_editor/terrain_vorlage.gd")
const KANTE := 128
const ORDNER := TerrainObjektTyp.MITGELIEFERT


func _init() -> void:
	_zeichne.call_deferred()


func _zeichne() -> void:
	var nur := OS.get_cmdline_user_args()
	var bild := SubViewport.new()
	bild.size = Vector2i.ONE * KANTE * 4 # Verkleinert wird erst am Ende, das glaettet die Kanten.
	bild.transparent_bg = true
	bild.own_world_3d = true
	bild.msaa_3d = Viewport.MSAA_4X
	bild.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(bild)
	var umgebung := WorldEnvironment.new()
	umgebung.environment = Environment.new()
	umgebung.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	umgebung.environment.ambient_light_color = Color(0.72, 0.80, 0.92)
	umgebung.environment.ambient_light_energy = 0.75
	bild.add_child(umgebung)
	var sonne := DirectionalLight3D.new()
	sonne.light_energy = 1.25
	sonne.shadow_enabled = true
	bild.add_child(sonne)
	sonne.look_at_from_position(Vector3(-2, 5, 3.5), Vector3.ZERO)
	var kamera := Camera3D.new()
	kamera.projection = Camera3D.PROJECTION_ORTHOGONAL
	bild.add_child(kamera)
	var dateien: Array[String] = []
	for ordner: String in [ORDNER, TerrainGrasTyp.MITGELIEFERTES_GRAS]:
		for datei in DirAccess.get_files_at(ordner):
			dateien.append(ordner.path_join(datei))
	for datei in dateien:
		var name_ := datei.get_file().get_basename()
		if datei.get_extension() != "tres" or (nur and name_ not in nur):
			continue
		var gras := load(datei) as TerrainGrasTyp
		var typ := load(datei) as TerrainObjektTyp
		if gras: # Ein paar Bueschel nebeneinander, sonst waere es nur ein Halm.
			typ = TerrainObjektTyp.new()
			typ.szenen.assign([gras.modelle[0], gras.modelle[-1], gras.modelle[0]])
		var gruppe := _stelle_auf(typ)
		bild.add_child(gruppe)
		_richte_aus(kamera, gruppe, typ)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var fertig := bild.get_texture().get_image()
		fertig.convert(Image.FORMAT_RGBA8)
		fertig = _beschneide(fertig)
		fertig.resize(KANTE, KANTE, Image.INTERPOLATE_LANCZOS)
		fertig.save_png(datei.get_basename() + ".png")
		print(name_)
		gruppe.free()
	quit()


## Ein paar Teile einer Kette hintereinander, von Einzelnen das erste Modell, von kleinen eine Gruppe.
func _stelle_auf(typ: TerrainObjektTyp) -> Node3D:
	var gruppe := Node3D.new()
	var vorlage := Vorlage.new(typ.szenen[0])
	var lang := maxf(vorlage.masse.size.x, 0.1)
	var zahl := clampi(roundi((4.0 if typ.schwimmt else 3.0) / lang), 1, 5) if typ.art == TerrainObjektTyp.Art.KETTE else 1
	for i in zahl:
		var teil := typ.szenen[i % typ.szenen.size()].instantiate() as Node3D
		gruppe.add_child(teil)
		teil.position.x = (i - (zahl - 1) * 0.5) * lang
	if typ.art == TerrainObjektTyp.Art.EINZELN and typ.szenen.size() > 1 and vorlage.masse.size.y < 1.2 and not typ.am_hang():
		for i in range(1, typ.szenen.size()):
			var teil := typ.szenen[i].instantiate() as Node3D
			gruppe.add_child(teil)
			teil.position = Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * vorlage.masse.size.x * 0.9
	return gruppe


func _richte_aus(kamera: Camera3D, gruppe: Node3D, typ: TerrainObjektTyp) -> void:
	var masse := AABB()
	for m: MeshInstance3D in gruppe.find_children("*", "MeshInstance3D", true, false):
		var box := (m.get_parent() as Node3D).transform * m.transform * m.get_aabb()
		masse = masse.merge(box) if masse.has_surface() else box
	var weg := Vector3(0.55, 0.42, 1.0) if typ.art == TerrainObjektTyp.Art.EINZELN else Vector3(0.75, 0.55, 1.0)
	if typ.standort == TerrainObjektTyp.Standort.HANG_ANLIEGEND:
		weg = Vector3(0.25, 0.1, 1.0)
	kamera.look_at_from_position(masse.get_center() + weg.normalized() * 20.0, masse.get_center())
	kamera.size = masse.size.length() * 1.05


## Schneidet leere Raender weg und laesst ringsum etwas Luft.
func _beschneide(bild: Image) -> Image:
	var r := bild.get_used_rect()
	var kante := roundi(maxi(r.size.x, r.size.y) * 1.08)
	var aus := Image.create_empty(kante, kante, false, Image.FORMAT_RGBA8)
	aus.blit_rect(bild, r, (Vector2i.ONE * kante - r.size) / 2)
	return aus
