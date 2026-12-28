extends RefCounted
## Der Browser uebersetzt jeden Shader erst, wenn er ihn zum ersten Mal braucht, und haelt dafuer alles an. Auf dem iPad
## steht das Bild sonst beim ersten See, Baum oder Wasserfall sekundenlang. Darum zeichnet der Editor hinter dem Startbild
## einmal ein kleines Terrain, auf dem alles vorkommt.
##
## Die App uebersetzt ihre Shader ebenso, hebt sie aber auf. Dort kommen eigene Modelle in voller Form dazu: Jedes wird
## vorher in seine Stufen zerlegt und mit jedem seiner Materialien einmal gezeichnet, mit Anzeige, wie weit es ist.

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Aufkleberbild := preload("web_aufkleber.gd")
const Katalog := preload("web_katalog.gd")
const Objekte := preload("web_objekte.gd")
const W := Pinsel.Werkzeug
const BILDER := 3 ## So viele Bilder lang steht es da.
const JE_BILD := 12000 ## Mikrosekunden Arbeit, dann bekommt die Anzeige ein Bild.
const RUHE := 8 ## So viele Bilder lang darf kein Shader mehr dazukommen, dann sind alle fertig.
const GEDULD := 20000 ## Millisekunden. Danach geht es auch ohne den Rest los.

static var _behalten := [] ## Materialien, deren Shader Godot sonst mit dem Terrain wieder vergaesse.


## Bringt alle Bodentexturen auf ein Format, eine nach der anderen.
static func bereite_texturen_vor(baum: SceneTree, liste: Array[TerrainAussehen], melde: Callable) -> void:
	var texturen := {}
	for a in liste:
		for t in TerrainWelt.alle_bodentexturen(a if a else TerrainAussehen.new()):
			if not TerrainWelt.hat_stapel_mit(t):
				texturen[t] = true
	var da := 0
	for t: Texture2D in texturen:
		melde.call("Bereite Texturen vor", da, texturen.size())
		await baum.process_frame
		TerrainWelt.bereite_bild_vor(t)
		da += 1
	if texturen:
		melde.call("Bereite Texturen vor", da, texturen.size())
		await baum.process_frame


## Zerlegt alle Modelle, die sich setzen lassen, und merkt sie sich in terrain.vorrat. "melde" bekommt Text, Stand und Ziel.
static func bereite_modelle_vor(terrain: TerrainWelt, katalog: Katalog, melde: Callable) -> void:
	var szenen := {}
	for typ in katalog.objekte:
		for szene in typ.szenen:
			if szene:
				szenen[szene] = true
	for alt: Variant in terrain.vorrat.keys(): # Was es in Godot nicht mehr gibt.
		if not szenen.has(alt):
			terrain.vorrat.erase(alt)
	var da := 0
	var ab := 0
	for szene: PackedScene in szenen:
		if Time.get_ticks_usec() - ab > JE_BILD:
			melde.call("Bereite Modelle vor", da, szenen.size())
			await terrain.get_tree().process_frame
			ab = Time.get_ticks_usec()
		terrain._hole_vorlage(szene)
		da += 1
	melde.call("Bereite Modelle vor", da, szenen.size())


## Zeichnet jedes Material aller Modelle einmal, eines je Bild.
## "weitere" sind die Modelle aus der Szene.
static func _zeichne_modelle(terrain: TerrainWelt, kamera: Camera3D, melde: Callable, weitere: Array[Mesh]) -> void:
	var meshes := {} # Je Shader und Aufbau der Punkte genuegt eines, der Rest unterscheidet sich nur in Werten.
	for mesh in weitere: # Jedes ganz, dann liegen auch seine Texturen schon im Grafikspeicher.
		meshes[mesh] = mesh
	for vorlage: TerrainWelt.Vorlage in terrain.vorrat.values():
		var alle: Array = vorlage.meshes.duplicate()
		for stufen: Array in vorlage.stufen:
			for s: Dictionary in stufen:
				alle.append(s.mesh)
		for mesh: Mesh in alle:
			for i in mesh.get_surface_count():
				var m := mesh.surface_get_material(i)
				var womit: Variant = m.shader if m is ShaderMaterial else m
				meshes[[womit, mesh.surface_get_format(i) if mesh is ArrayMesh else -1]] = mesh
	var da := 0
	for mesh: Mesh in meshes.values():
		melde.call("Baue Shader", da, meshes.size())
		var teile: Array[GeometryInstance3D] = []
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		teile.append(MultiMeshInstance3D.new())
		(teile[0] as MultiMeshInstance3D).multimesh = mm
		teile.append(MeshInstance3D.new()) # Gebogene Mauern und Zaeune stehen einzeln da.
		(teile[1] as MeshInstance3D).mesh = mesh
		for teil in teile:
			teil.lod_bias = 1000.0
			kamera.add_child(teil)
			teil.position = Vector3(0, 0, -maxf(mesh.get_aabb().size.length() * 1.5, 1.0) - mesh.get_aabb().get_center().length())
		await kamera.get_tree().process_frame
		await kamera.get_tree().process_frame
		for teil in teile:
			teil.queue_free()
		da += 1
	melde.call("Baue Shader", da, meshes.size())


## Shader entstehen zum Teil nebenher in eigenen Threads. Wartet, bis keiner mehr dazukommt.
static func _warte_auf_shader(baum: SceneTree) -> void:
	var zahl := func() -> int:
		var summe := 0
		for was: RenderingServer.RenderingInfo in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
				RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
			summe += RenderingServer.get_rendering_info(was)
		return summe
	var ende := Time.get_ticks_msec() + GEDULD
	var ruhig := 0
	var zuletzt: int = zahl.call()
	while ruhig < RUHE and Time.get_ticks_msec() < ende:
		await baum.process_frame
		var jetzt: int = zahl.call()
		ruhig = ruhig + 1 if jetzt == zuletzt else 0
		zuletzt = jetzt


## In der App (terrain.alles_bereit) gruendlich, im Browser nur das Noetigste und die Modelle aus der Szene.
static func laufe(kamera: Camera3D, katalog: Katalog, terrain: TerrainWelt = null, melde := Callable(), weitere: Array[Mesh] = []) -> void:
	var gruendlich := terrain != null and terrain.alles_bereit
	if gruendlich or weitere:
		await _zeichne_modelle(terrain, kamera, melde, weitere)
	var t := TerrainWelt.new()
	if gruendlich:
		t.alles_bereit = true
		t.vorrat = terrain.vorrat
	t.nur_zeichnen = true
	t.boden_shader = 2
	t.merke_treffbar = true
	t.monster_spawnen = false
	t.gebiete_musik = false
	t.parallax = false
	t.aussehen = katalog.aussehen
	t.daten = _karte(katalog)
	kamera.get_parent().add_child(t)
	# Nah vor die Kamera, weiter weg blendet sich vieles aus.
	t.global_position = kamera.global_position - kamera.global_basis.z * 22.0 - Vector3(0, 3, 0)
	t._foliage.baue_alles()
	var bild := Aufkleberbild.new()
	bild.terrain = t
	t.add_child(bild)
	bild.baue_neu()
	if katalog.formen:
		t.zeige_form(Vector2.ZERO, 4.0, ImageTexture.create_from_image(katalog.formen.values()[0]), 0.0, 1.0)
	for kind in t._faelle.get_children():
		if kind is GPUParticles3D:
			_behalten.append(kind.process_material)
		elif kind is AudioStreamPlayer3D:
			kind.queue_free()
	# Der Boden hat je nach benutzten Texturen einen anderen Shader.
	var eigene: bool = katalog.aussehen != null and katalog.aussehen.boeden().size() > TerrainAussehen.FEST
	var boeden: Array[Material] = []
	for art: Array in [[8, true]] + ([[12, false], [12, true]] if eigene else []):
		var boden := ShaderMaterial.new()
		boden.shader = TerrainWelt._hole_shader(art[0], art[1], true, true, false, false, true)
		boeden.append(boden)
	if gruendlich:
		boeden.append_array(_boeden_der_app(terrain))
		boeden.append(Objekte.material())
	for material in boeden:
		var m := MeshInstance3D.new()
		m.mesh = t._kacheln[1].mesh
		m.material_override = material
		m.position.y = -4.0
		t.add_child(m)
	for i in BILDER:
		await kamera.get_tree().process_frame
	if gruendlich:
		await _warte_auf_shader(kamera.get_tree())
	t.queue_free()


## Der Boden der Karte mit und ohne festes Licht vom Himmel. Zwischen beiden wechselt das Terrain von selbst. Dazu die
## Durchschnittsfarben, nach denen es beim ersten Einfaerben fragt.
static func _boeden_der_app(terrain: TerrainWelt) -> Array[Material]:
	var aus: Array[Material] = []
	var plaetze := TerrainWelt.PLATZZAHLEN[TerrainWelt.PLATZZAHLEN.find_custom(func(zahl: int) -> bool: return zahl >= terrain._plaetze.size())]
	for fest: bool in [false, true]:
		var boden: ShaderMaterial = terrain._material.duplicate()
		boden.shader = TerrainWelt._hole_shader(plaetze, true, true, true, fest, false, true)
		aus.append(boden)
	var a := terrain.aussehen if terrain.aussehen else TerrainAussehen.new()
	for nr in a.boeden():
		if a.lies(nr, &"textur"):
			TerrainWelt._mittlere_farbe(a.lies(nr, &"textur"))
	return aus


## Ein Absatz, ueber den ein Fluss faellt, daneben ein See, Gras, Bewuchs, Aufkleber und jedes Objekt einmal.
static func _karte(katalog: Katalog) -> TerrainDaten:
	var d := TerrainDaten.neu(64)
	var n := d.punkte()
	for i in d.hoehen.size():
		d.hoehen[i] = 3.0 if i % n < n / 2 else 0.0
	var p := Pinsel.new()
	p.radius = 2.0
	p.werkzeug = W.FLUSS
	p.beginne(d, Vector2(-14, -6))
	p.linie(PackedVector2Array([Vector2(-14, -6), Vector2(14, -6)]))
	p.beende()
	for art: Array in [[W.SEE, Vector2(12, 4)], [W.GRAS, Vector2(4, 4)]]:
		p.werkzeug = art[0]
		p.radius = 4.0
		p.staerke = 1.0
		p.beginne(d, art[1])
		p.tupfe(art[1], 0.5)
		p.beende()
	for typ in katalog.foliage:
		var feld := PackedByteArray()
		feld.resize(n * n)
		for z in range(n / 2 - 4, n / 2 + 4):
			for x in range(n / 2 - 4, n / 2 + 4):
				feld[z * n + x] = 255
		d.foliage_typen.append(typ)
		d.foliage.append(feld)
	for k in katalog.objekte.size():
		var typ := katalog.objekte[k]
		var ort := Vector2(k % 6 * 3.0 - 8.0, k / 6 * 3.0)
		var liste := PackedFloat32Array([ort.x, ort.y, 0.0, 1.0, 1.0, 0.0])
		if typ.art == TerrainObjektTyp.Art.KETTE: # Ein gerades Glied und zwei im Bogen, sie werden verschieden gezeichnet.
			var knick := Vector2.from_angle(0.4)
			var b := ort + Vector2(0.5, 1.5) + knick * 0.5
			liste.append_array(PackedFloat32Array([ort.x, ort.y + 1.5, 0.0, 1.0, 1.0, 0.0, b.x, b.y, 0.4, 1.0, 1.0, 0.0]))
		d.typen.append(typ)
		d.objekte.append(liste)
	for typ in katalog.aufkleber.slice(0, 1):
		var werte := PackedFloat32Array([-3.0, 0.0, 3.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0])
		werte.resize(TerrainDaten.AUFKLEBER_SCHRITT)
		d.aufkleber_typen.append(typ)
		d.aufkleber.append(werte)
	return d
