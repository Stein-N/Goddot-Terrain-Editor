extends SceneTree
## Malt die Beispielkarte mit denselben Pinseln, die auch der Editor benutzt.
## Aufruf: godot --headless --path . --script res://tools/beispiel_bauen.gd

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const W := Pinsel.Werkzeug
const B := TerrainDaten.Boden

var d := TerrainDaten.neu(128)


func _init() -> void:
	seed(4)
	# Waldhuegel am Rand, das Tal bleibt flach.
	for i in 70:
		var w := randf() * TAU
		var ort := Vector2(cos(w) * randf_range(52, 66), sin(w) * randf_range(52, 66))
		_tupfe(_neu(W.HOEHER, randf_range(16, 26)), [ort, ort])
	for i in 4:
		_tupfe(_neu(W.GLAETTEN, 40), [Vector2(-50, -50), Vector2(0, -50), Vector2(50, -50), Vector2(50, 0), Vector2(50, 50), Vector2(0, 50), Vector2(-50, 50), Vector2(-50, 0)])

	# Hochebene in zwei Stufen im Nordwesten.
	var p := _neu(W.PLATEAU, 16)
	p.eckig = true
	_tupfe(p, [Vector2(-34, -30), Vector2(-26, -30), Vector2(-18, -30), Vector2(-18, -24)])
	p.radius = 5
	_tupfe(p, [Vector2(-34, -32), Vector2(-28, -32)])

	# Dorfplatz, Hauptstrasse, Feldweg auf die Hochebene.
	p = _neu(W.EBNEN, 26)
	_tupfe(p, [Vector2(4, -6)])
	_strasse([Vector2(4, -6), Vector2(20, -7), Vector2(36, -2), Vector2(62, -4)], B.PFLASTER, 3.0)
	_strasse([Vector2(-1, 22), Vector2(-20, 18), Vector2(-27, 4), Vector2(-26, -14), Vector2(-24, -24)], B.ERDE, 2.5)
	_strasse([Vector2(-24, -24), Vector2(-22, -31), Vector2(-28, -32)], B.ERDE, 2.0)
	_strasse([Vector2(4, 62), Vector2(5, 40), Vector2(-2, 24), Vector2(3, 8), Vector2(4, -6), Vector2(4, -62)], B.ASPHALT, 4.0)
	# Klippe im Nordosten, von der der Bach als Wasserfall stuerzt.
	p = _neu(W.PLATEAU, 15)
	p.stufe = 4.0
	_tupfe(p, [Vector2(27, -38), Vector2(34, -36)])

	# See im Suedosten, ein Bach aus den Huegeln und ein Steg fuer die Pflasterstrasse.
	p = _neu(W.SEE, 15)
	_tupfe(p, [Vector2(28, 24), Vector2(33, 27), Vector2(29, 30)])
	p = _neu(W.FLUSS, 4.5)
	p.tiefe = 1.0
	p.beginne(d, Vector2(29, -37))
	p.linie(_rund([Vector2(29, -37), Vector2(33, -28), Vector2(35, -20), Vector2(30, -10), Vector2(29, 4), Vector2(33, 13), Vector2(31, 24)]))
	p.beende()
	_reihe("6_steg", [Vector2(24.5, -5.7), Vector2(34.5, -2.6)], 1.0)

	# Sprungkanten auf der Wiese im Westen.
	p = _neu(W.KANTE, 1)
	for k: Array in [[Vector2(-19, 6), Vector2(-7, 7)], [Vector2(-17, -2), Vector2(-5, -3)]]:
		p.beginne(d, k[0])
		p.linie(PackedVector2Array(k))
		p.beende()

	p = _neu(W.BODEN, 13)
	p.boden = B.PFLASTER
	p.eckig = true
	_tupfe(p, [Vector2(15, -16)])

	# Waldrand.
	p = _neu(W.BODEN, 14)
	p.boden = B.WALDBODEN
	for i in 48:
		var w := i * TAU / 48.0
		var ort := Vector2(cos(w), sin(w)) * 56.0
		if absf(ort.x - 4) > 9 and not (ort.x > 0 and absf(ort.y + 4) < 9):
			_tupfe(p, [ort])
	_ring("4_nadelbaum", 54.0, 2.9, 4)
	_ring("3_laubbaum", 46.5, 4.2, 1)

	# Hecken um den Platz, Zaeune am Weg, Allee an der Hauptstrasse.
	_reihe("1_hecke", [Vector2(8, -24), Vector2(23, -24)])
	_reihe("1_hecke", [Vector2(23.3, -24.3), Vector2(23.3, -10)])
	_reihe("2_zaun", [Vector2(-3, 19), Vector2(-19, 15.4), Vector2(-24.3, 5)])
	_reihe("2_zaun", [Vector2(-41, -22.5), Vector2(-29, -22.5)])
	_reihe("3_laubbaum", [Vector2(10, 42), Vector2(4.5, 26), Vector2(8.5, 9)], 5.0)
	_tupfe(_neu(W.RADIERER, 20), [Vector2(31, 26), Vector2(35, 30)])
	_tupfe(_neu(W.RADIERER, 10), [Vector2(30, -37), Vector2(33, -30)])
	_reihe("5_busch", [Vector2(15, 20), Vector2(19, 36)], 1.8)
	_reihe("3_laubbaum", [Vector2(-37, -28)])

	# Mauern: geschwungene Steinmauer am Weg, Ziegelmauer am Platz, Stadtmauer vor dem Wald.
	_mauer("2a_steinmauer", _rund([Vector2(-31, 12), Vector2(-34, 5), Vector2(-31, -3), Vector2(-33, -11)]))
	_mauer("2b_ziegelmauer", PackedVector2Array([Vector2(8.2, -10), Vector2(8.2, -22.5)]))
	_mauer("2c_stadtmauer", _rund([Vector2(-38, 15), Vector2(-36, 23), Vector2(-30, 29), Vector2(-21, 31)]))

	# Hohes Gras.
	p = _neu(W.GRAS, 9)
	_tupfe(p, [Vector2(-12, 32), Vector2(-16, 34), Vector2(-20, 31), Vector2(-24, 34)])
	_tupfe(p, [Vector2(14, 6), Vector2(19, 7), Vector2(21, 11)])
	p.radius = 3.5
	_tupfe(p, [Vector2(-16, -34), Vector2(-15, -29)])

	# Blumen und Steine auf den Wiesen.
	p = _neu(W.STREUEN, 26)
	p.staerke = 0.45
	p.streu_typen = [load("res://addons/terrain_editor/objekte/7_blumen.tres"), load("res://addons/terrain_editor/objekte/8_steine.tres")] as Array[TerrainObjektTyp]
	_tupfe(p, [Vector2(-14, 12), Vector2(-20, -10), Vector2(18, -30), Vector2(44, -14), Vector2(18, 14), Vector2(12, 34), Vector2(-14, 40)])

	# Dichter Bewuchs: Wildblumen auf der Wiese, Farn unter den Baeumen, kurzes Gras am Bach.
	_foliage([2, 1], 20, 0.55, [Vector2(-10, 14), Vector2(-20, 14), Vector2(-14, 24)])
	_foliage([1, 3], 16, 0.6, [Vector2(12, 0), Vector2(16, 12), Vector2(12, 22)])
	_foliage([3], 14, 0.6, [Vector2(-12, -14), Vector2(0, -34)])
	for i in 14:
		var w := deg_to_rad(110.0 + i * 10.0)
		_foliage([4], 9, 0.7, [Vector2(cos(w), sin(w)) * 49.0])

	# Spawn-Zonen: Wiesen im Westen und Osten, dazu der See.
	_zone("wiese", "Wiesenmonster", Color(0.95, 0.35, 0.55), 8, [_monster("knubbel", Color(0.95, 0.62, 0.25), false, 8.0), _monster("moosi", Color(0.35, 0.72, 0.42), false, 4.0)],
		36, [Vector2(-18, 30), Vector2(-14, 8), Vector2(-14, -8)])
	_zone("see", "Seemonster", Color(0.35, 0.65, 1.0), 3, [_monster("plitsch", Color(0.35, 0.62, 0.95), true, 5.0)], 22, [Vector2(31, 26)])

	d.szene = "res://beispiel/beispiel.tscn"
	ResourceSaver.save(d, "res://beispiel/beispiel_karte.res", ResourceSaver.FLAG_COMPRESS)
	d.take_over_path("res://beispiel/beispiel_karte.res")
	_baue_szene("beispiel", Vector3(3, 0.5, 6))
	_baue_kueste()
	print("Beispiele fertig")
	quit()


## Zweite Karte: Meer mit Strand, eine Bucht mit steilem Ufer und ein Fluss, der ins Meer muendet.
func _baue_kueste() -> void:
	d = TerrainDaten.neu(128)
	seed(8)
	for i in 26:
		var ort := Vector2(randf_range(-60, 60), randf_range(-62, -34))
		_tupfe(_neu(W.HOEHER, randf_range(14, 24)), [ort, ort])
	for i in 3:
		_tupfe(_neu(W.GLAETTEN, 40), [Vector2(-50, -46), Vector2(0, -46), Vector2(50, -46)])
	var p := _neu(W.MEER, 60)
	p.tiefe_modus = Pinsel.Tiefe.NATUERLICH
	p.tiefe = 14.0
	p.schwankung = 0.3
	_tupfe(p, [Vector2(-64, 42), Vector2(-30, 46), Vector2(0, 52), Vector2(30, 47), Vector2(64, 38), Vector2(64, 64), Vector2(0, 64), Vector2(-64, 64)])
	p = _neu(W.FLUSS, 7)
	p.tiefe_modus = Pinsel.Tiefe.VON_BIS
	p.tiefe_von = 1.0
	p.tiefe_bis = 2.0
	p.beginne(d, Vector2(20, -50))
	p.linie(_rund([Vector2(20, -50), Vector2(14, -30), Vector2(24, -12), Vector2(18, 4), Vector2(20, 28)]))
	p.beende()
	_strasse([Vector2(-62, -10), Vector2(-30, -6), Vector2(0, -8), Vector2(62, -12)], B.ERDE, 3.0)
	_reihe("6_steg", [Vector2(14, -9), Vector2(28, -9.6)], 1.0)
	_reihe("6_steg", [Vector2(-22, 15), Vector2(-22, 30)], 1.0)
	_reihe("3_laubbaum", [Vector2(-58, -24), Vector2(-20, -28), Vector2(8, -24)], 4.0, 2)
	_reihe("4_nadelbaum", [Vector2(30, -30), Vector2(60, -26)], 3.0, 3)
	_foliage([1, 2], 24, 0.6, [Vector2(-50, 2), Vector2(-30, 2), Vector2(-8, 0)])
	_foliage([1, 3], 20, 0.6, [Vector2(38, -2), Vector2(54, -2)])
	_foliage([5], 30, 0.7, [Vector2(-50, 32), Vector2(-10, 36), Vector2(40, 32)])
	p = _neu(W.STREUEN, 24)
	p.staerke = 0.4
	p.streu_typen = [load("res://addons/terrain_editor/objekte/8_steine.tres")] as Array[TerrainObjektTyp]
	_tupfe(p, [Vector2(-40, 8), Vector2(0, 10), Vector2(44, 6)])
	d.szene = "res://beispiel/kueste.tscn"
	ResourceSaver.save(d, "res://beispiel/kueste_karte.res", ResourceSaver.FLAG_COMPRESS)
	d.take_over_path("res://beispiel/kueste_karte.res")
	_baue_szene("kueste", Vector3(-10, 0.5, 4))


func _foliage(nummern: Array[int], durchmesser: float, dichte: float, orte: Array[Vector2]) -> void:
	const NAMEN := ["", "1_kurzes_gras", "2_wildblumen", "3_gaensebluemchen", "4_farn", "5_seegras"]
	var p := _neu(W.FOLIAGE, durchmesser)
	p.staerke = dichte
	for nr in nummern:
		p.foliage_typen.append(load("res://addons/terrain_editor/foliage/%s.tres" % NAMEN[nr]))
	_tupfe(p, orte)


func _zone(datei: String, name_: String, farbe: Color, hoechstens: int, monster: Array[TerrainSpawnEintrag], durchmesser: float, orte: Array[Vector2]) -> void:
	var z := TerrainSpawnZone.new()
	z.name = name_
	z.farbe = farbe
	z.hoechstens = hoechstens
	z.monster = monster
	ResourceSaver.save(z, "res://beispiel/zone_%s.tres" % datei)
	var p := _neu(W.ZONE, durchmesser)
	p.zone = load("res://beispiel/zone_%s.tres" % datei)
	_tupfe(p, orte)


func _monster(name_: String, farbe: Color, schwimmt: bool, haeufigkeit: float) -> TerrainSpawnEintrag:
	var k := CharacterBody3D.new()
	k.name = name_.capitalize()
	k.set_script(load("res://beispiel/monster.gd"))
	k.bezeichnung = name_.capitalize()
	k.schwimmt = schwimmt
	k.collision_layer = 2
	var form := CollisionShape3D.new()
	form.name = "Form"
	form.shape = SphereShape3D.new()
	form.shape.radius = 0.4
	form.position.y = 0.4
	_haenge(k, form)
	var modell := Node3D.new()
	modell.name = "Modell"
	_haenge(k, modell)
	_teil(modell, "Koerper", SphereMesh.new(), Vector3(0, 0.4 if not schwimmt else 0.2, 0), Vector3(0.9, 0.8, 0.9), farbe)
	for x: float in [-1.0, 1.0]:
		var y := 0.5 if not schwimmt else 0.3
		_teil(modell, "Auge" + ("L" if x < 0 else "R"), SphereMesh.new(), Vector3(x * 0.16, y, -0.38), Vector3(0.12, 0.16, 0.08), Color(0.08, 0.08, 0.1))
		_teil(modell, "Ohr" + ("L" if x < 0 else "R"), SphereMesh.new(), Vector3(x * 0.24, y + 0.36, 0), Vector3(0.16, 0.34, 0.12), farbe.darkened(0.15))
	var naehe := Area3D.new()
	naehe.name = "Naehe"
	naehe.monitorable = false
	_haenge(k, naehe)
	var kugel := CollisionShape3D.new()
	kugel.name = "Form"
	kugel.shape = SphereShape3D.new()
	kugel.shape.radius = 0.95 if not schwimmt else 1.6
	kugel.position.y = 0.5
	_haenge(naehe, kugel)
	var szene := PackedScene.new()
	szene.pack(k)
	ResourceSaver.save(szene, "res://beispiel/monster_%s.tscn" % name_)
	k.free()
	var e := TerrainSpawnEintrag.new()
	e.szene = load("res://beispiel/monster_%s.tscn" % name_)
	e.haeufigkeit = haeufigkeit
	e.im_wasser = schwimmt
	e.platz = 2.0 if schwimmt else 0.7
	if name_ == "moosi":
		e.gruppe_min = 2
		e.gruppe_max = 3
	return e


func _neu(w: Pinsel.Werkzeug, durchmesser: float) -> Pinsel:
	var p := Pinsel.new()
	p.werkzeug = w
	p.radius = durchmesser * 0.5
	p.staerke = 1.0
	return p


func _tupfe(p: Pinsel, orte: Array[Vector2]) -> void:
	p.beginne(d, orte[0])
	p.tupfe(orte[0], 0.1)
	for i in range(1, orte.size()):
		for k in 4:
			p.tupfe(orte[i - 1].lerp(orte[i], (k + 1) / 4.0), 0.025)
	p.beende()


func _strasse(pfad: Array[Vector2], boden: int, breite: float) -> void:
	var p := _neu(W.STRASSE, breite)
	p.boden = boden
	p.beginne(d, pfad[0])
	p.linie(_rund(pfad))
	p.beende()


func _reihe(typ: String, pfad: Array[Vector2], abstand := 2.0, reihen := 1) -> void:
	var p := _neu(W.REIHE, 1)
	p.typ = load("res://addons/terrain_editor/objekte/%s.tres" % typ)
	p.abstand = abstand
	p.reihen = reihen
	p.beginne(d, pfad[0])
	p.linie(PackedVector2Array(pfad))
	p.beende()


func _mauer(typ: String, pfad: PackedVector2Array) -> void:
	var p := _neu(W.REIHE, 1)
	p.typ = load("res://addons/terrain_editor/objekte/%s.tres" % typ)
	p.abstand = 1.0
	p.beginne(d, pfad[0])
	p.linie(pfad)
	p.beende()


## Baumring mit Luecken, wo Strassen die Karte verlassen.
func _ring(typ: String, radius: float, abstand: float, reihen: int) -> void:
	for teil: Array in [[8.0, 78.0], [98.0, 262.0], [280.0, 350.0]]:
		var pfad: Array[Vector2] = []
		var w: float = teil[0]
		while w <= teil[1]:
			pfad.append(Vector2.from_angle(deg_to_rad(w)) * radius)
			w += 4.0
		_reihe(typ, pfad, abstand, reihen)


func _rund(pfad: Array[Vector2]) -> PackedVector2Array:
	var k := Curve2D.new()
	for i in pfad.size():
		var tangente := (pfad[mini(i + 1, pfad.size() - 1)] - pfad[maxi(i - 1, 0)]) / 6.0
		k.add_point(pfad[i], -tangente, tangente)
	return k.get_baked_points()


func _baue_szene(datei: String, start: Vector3, mehr := Callable()) -> void:
	var wurzel := Node3D.new()
	wurzel.name = datei.capitalize()
	wurzel.set_script(load("res://beispiel/beispiel.gd"))
	var sonne := DirectionalLight3D.new()
	sonne.name = "Sonne"
	sonne.rotation_degrees = Vector3(-48, -35, 0)
	sonne.light_color = Color(1.0, 0.96, 0.88)
	sonne.light_energy = 1.15
	sonne.shadow_enabled = true
	sonne.directional_shadow_max_distance = 90.0
	_haenge(wurzel, sonne)
	var himmel := ProceduralSkyMaterial.new()
	himmel.sky_top_color = Color(0.30, 0.55, 0.88)
	himmel.sky_horizon_color = Color(0.74, 0.86, 0.94)
	himmel.ground_horizon_color = Color(0.74, 0.86, 0.94)
	himmel.ground_bottom_color = Color(0.60, 0.74, 0.84)
	var umgebung := Environment.new()
	umgebung.background_mode = Environment.BG_SKY
	umgebung.sky = Sky.new()
	umgebung.sky.sky_material = himmel
	umgebung.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	umgebung.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var welt := WorldEnvironment.new()
	welt.name = "Umgebung"
	welt.environment = umgebung
	_haenge(wurzel, welt)

	var t := TerrainWelt.new()
	t.name = "TerrainWelt"
	t.daten = d
	_haenge(wurzel, t)

	var s := CharacterBody3D.new()
	s.name = "Spieler"
	s.set_script(load("res://beispiel/spieler.gd"))
	s.position = start
	s.floor_max_angle = deg_to_rad(45)
	s.floor_snap_length = 0.4
	s.add_to_group(&"spieler", true)
	_haenge(wurzel, s)
	var form := CollisionShape3D.new()
	form.name = "Form"
	form.shape = CapsuleShape3D.new()
	form.shape.radius = 0.3
	form.shape.height = 1.6
	form.position.y = 0.8
	_haenge(s, form)
	var figur := Node3D.new()
	figur.name = "Figur"
	_haenge(s, figur)
	_teil(figur, "Koerper", CapsuleMesh.new(), Vector3(0, 0.65, 0), Vector3(0.6, 0.65, 0.6), Color(0.85, 0.22, 0.20))
	_teil(figur, "Kopf", SphereMesh.new(), Vector3(0, 1.42, 0), Vector3(0.46, 0.46, 0.46), Color(0.95, 0.78, 0.62))
	_teil(figur, "Muetze", CylinderMesh.new(), Vector3(0, 1.6, -0.06), Vector3(0.46, 0.07, 0.6), Color(0.85, 0.22, 0.20))
	var arm := SpringArm3D.new()
	arm.name = "Arm"
	arm.position.y = 1.4
	arm.rotation_degrees.x = -28
	arm.spring_length = 7.0
	_haenge(s, arm)
	var kamera := Camera3D.new()
	kamera.name = "Kamera"
	kamera.fov = 60
	_haenge(arm, kamera)
	t.spieler = s
	if mehr:
		mehr.call(wurzel, t)
	# Gezeichnet wird nur, was die Spielkamera sieht. Die zweite Kamera zeigt das von oben.
	for karte in wurzel.get_children():
		if karte is TerrainWelt:
			karte.nur_sichtbares = true
			karte.sicht_kamera = kamera
	var uebersicht := Camera3D.new()
	uebersicht.name = "Uebersicht"
	uebersicht.set_script(load("res://beispiel/uebersicht.gd"))
	uebersicht.fov = 60
	uebersicht.position = Vector3(0, 120, 48)
	uebersicht.rotation.x = -atan2(120, 48)
	uebersicht.spielkamera = kamera
	_haenge(wurzel, uebersicht)

	var ebene := CanvasLayer.new()
	ebene.name = "Oberflaeche"
	_haenge(wurzel, ebene)
	var hilfe := _text(ebene, "Hilfe", "WASD laufen · Umschalt rennen · Leertaste springen · K Übersicht · N Ausblenden aus/an · Esc Maus freigeben", 18, Control.PRESET_TOP_LEFT)
	hilfe.position = Vector2(16, 12)
	var boden := _text(ebene, "Boden", "Boden: Wiese", 18, Control.PRESET_TOP_LEFT)
	boden.position = Vector2(16, 40)
	var meldung := _text(ebene, "Meldung", "", 34, Control.PRESET_BOTTOM_WIDE)
	meldung.offset_top = -110
	meldung.offset_bottom = -50
	meldung.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var szene := PackedScene.new()
	szene.pack(wurzel)
	ResourceSaver.save(szene, "res://beispiel/%s.tscn" % datei)
	wurzel.free()


func _haenge(eltern: Node, kind: Node) -> void:
	eltern.add_child(kind)
	kind.owner = eltern if eltern.owner == null else eltern.owner


func _teil(eltern: Node, name_: String, mesh: PrimitiveMesh, ort: Vector3, mass: Vector3, farbe: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = farbe
	mesh.material = material
	var m := MeshInstance3D.new()
	m.name = name_
	m.mesh = mesh
	m.position = ort
	m.scale = mass
	_haenge(eltern, m)


func _text(eltern: Node, name_: String, text: String, groesse: int, lage: Control.LayoutPreset) -> Label:
	var l := Label.new()
	l.name = name_
	l.text = text
	l.set_anchors_preset(lage)
	l.add_theme_font_size_override(&"font_size", groesse)
	l.add_theme_constant_override(&"outline_size", 6)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.7))
	_haenge(eltern, l)
	return l
