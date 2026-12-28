extends SceneTree
## Erzeugt die mitgelieferten Beispielmodelle und Objekttypen.
## Aufruf: godot --headless --path . --script res://tools/modelle_bauen.gd
## Nur die Hangpflanzen: dahinter noch -- hang, nur die Bruecken: -- bruecken, nur Grasmodelle: -- gras
## Danach tools/vorschau_bauen.gd starten, sonst fehlen neuen Typen die Vorschaubilder.

const ZIEL := "res://addons/terrain_editor/modelle/"
const TYPEN := "res://addons/terrain_editor/objekte/"
const K := TerrainObjektTyp.Kategorie
const HOLZ := Color(0.50, 0.34, 0.24)
const WEISS := Color(0.93, 0.92, 0.88)

var _st: SurfaceTool
var _stufen := {} ## Eigene LOD-Stufen: Abweichung in Metern -> Felder.
var _steine: Array[Array] = [] ## Alle Steine einer Mauer: [Mitte, Masse, Farbe].
var _rauschen := FastNoiseLite.new()
var _material := StandardMaterial3D.new()


func _init() -> void:
	_rauschen.frequency = 1.1
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.95
	_material.metallic_specular = 0.2
	var nur_hang := "hang" in OS.get_cmdline_user_args()
	var nur_bruecken := "bruecken" in OS.get_cmdline_user_args()
	var nur_gras := "gras" in OS.get_cmdline_user_args()
	if not nur_hang and not nur_bruecken and not nur_gras:
		ResourceSaver.save(_material, ZIEL + "material.tres")
	_material = load(ZIEL + "material.tres")
	if nur_gras:
		_baue_gras()
		quit()
		return
	if not nur_hang:
		_baue_bruecken()
	if nur_bruecken:
		print("Bruecken fertig")
		quit()
		return
	_baue_hangpflanzen()
	if nur_hang:
		print("Hangpflanzen fertig")
		quit()
		return

	_beginne()
	_heckenkoerper(Color(0.36, 0.58, 0.26))
	var hecke := _speichere("hecke", _box_form(Vector3(2.0, 1.2, 0.86)), Vector3(0, 0.6, 0))

	_beginne()
	for x: float in [-0.7, 0.7]:
		_quader(Vector3(x, 0.5, 0), Vector3(0.14, 1.0, 0.14), WEISS)
		_quader(Vector3(x, 1.02, 0), Vector3(0.19, 0.06, 0.19), WEISS)
	for y: float in [0.38, 0.74]:
		_quader(Vector3(0, y, 0), Vector3(2.0, 0.13, 0.07), WEISS.darkened(0.04))
	_stufe(0.03, func() -> void:
		for x: float in [-0.7, 0.7]:
			_quader(Vector3(x, 0.525, 0), Vector3(0.15, 1.05, 0.15), WEISS, [0, 2])
		for y: float in [0.38, 0.74]:
			_quader(Vector3(0, y, 0), Vector3(2.0, 0.13, 0.07), WEISS.darkened(0.04), [1, 2]))
	var zaun := _speichere("zaun", _box_form(Vector3(2.0, 1.05, 0.16)), Vector3(0, 0.525, 0))

	var laub: Array[PackedScene] = []
	for v in 2:
		_beginne()
		_stamm(0.17, 0.12, 1.9)
		var g := Color(0.42, 0.66, 0.31) if v == 0 else Color(0.47, 0.69, 0.33)
		_kugel(Vector3(0, 2.75, 0), 1.18, g, v * 10)
		for i in 4:
			var w := i * TAU / 4.0 + v * 0.7
			_kugel(Vector3(cos(w) * 0.68, 2.25 + (i % 2) * 0.45, sin(w) * 0.68), 0.72 + (i % 2) * 0.1, g, v * 10 + i + 1)
		laub.append(_speichere("laubbaum_%d" % (v + 1), _stamm_form(0.3, 2.4), Vector3(0, 1.2, 0)))

	var nadel: Array[PackedScene] = []
	for v in 2:
		_beginne()
		_stamm(0.16, 0.1, 0.9)
		var hoch := 4.3 if v == 0 else 3.5
		var breit := 1.15 if v == 0 else 1.25
		for i in 5:
			var t := i / 5.0
			_kegel(0.55 + t * (hoch - 1.2), breit * (1.0 - t * 0.78), hoch * 0.36 * (1.0 - t * 0.35), Color(0.09, 0.42, 0.33).lerp(Color(0.24, 0.62, 0.44), t * 0.8 + v * 0.1), v * 7 + i)
		nadel.append(_speichere("nadelbaum_%d" % (v + 1), _stamm_form(0.32, 2.4), Vector3(0, 1.2, 0)))

	_beginne()
	for i in 3:
		var w := i * TAU / 3.0
		_kugel(Vector3(cos(w) * 0.26, 0.36 + i * 0.05, sin(w) * 0.26), 0.44, Color(0.40, 0.62, 0.29), 40 + i)
	var busch := _speichere("busch", _stamm_form(0.5, 0.9), Vector3(0, 0.45, 0))

	_beginne()
	for i in 3:
		_quader(Vector3(-0.333 + i / 3.0, 0.02, 0), Vector3(0.30, 0.08, 1.9), HOLZ.lightened(0.24 + (i * 2 % 3) * 0.04))
	for z: float in [-0.78, 0.78]:
		_quader(Vector3(0, -0.07, z), Vector3(1.0, 0.12, 0.14), HOLZ)
		_quader(Vector3(0, -0.55, z), Vector3(0.12, 1.2, 0.12), HOLZ)
	_stufe(0.06, func() -> void:
		_quader(Vector3(0, 0.02, 0), Vector3(1.0, 0.08, 1.9), HOLZ.lightened(0.28))
		for z: float in [-0.78, 0.78]:
			_quader(Vector3(0, -0.07, z), Vector3(1.0, 0.12, 0.14), HOLZ, [2])
			_quader(Vector3(0, -0.55, z), Vector3(0.12, 1.2, 0.12), HOLZ, [0, 2]))
	var steg := _speichere("steg", _box_form(Vector3(1.0, 0.2, 1.9)), Vector3(0, -0.04, 0))

	var blumen: Array[PackedScene] = []
	for v in 3:
		_beginne()
		for i in 3:
			var w := i * TAU / 3.0 + v
			_blume(Vector3(cos(w) * 0.17, 0, sin(w) * 0.17), 0.27 + i * 0.06, [Color(0.95, 0.45, 0.55), Color(0.97, 0.93, 0.85), Color(0.62, 0.48, 0.92)][v])
		_stufe(0.03, func() -> void:
			for i in 3:
				var w := i * TAU / 3.0 + v
				_blume_fern(Vector3(cos(w) * 0.17, 0, sin(w) * 0.17), 0.27 + i * 0.06, [Color(0.95, 0.45, 0.55), Color(0.97, 0.93, 0.85), Color(0.62, 0.48, 0.92)][v]))
		blumen.append(_speichere("blume_%d" % (v + 1), null, Vector3.ZERO))
	var steine: Array[PackedScene] = []
	for v in 2:
		_beginne()
		_stein(Vector3(0, 0.22 if v == 0 else 0.34, 0), 0.34 if v == 0 else 0.5, 60 + v)
		if v == 0:
			_stein(Vector3(0.36, 0.10, 0.14), 0.18, 63)
		steine.append(_speichere("stein_%d" % (v + 1), _stamm_form(0.3 if v == 0 else 0.45, 0.6), Vector3(0, 0.2, 0)))
	_baue_foliage()
	_baue_gras()
	_typ("7_blumen", "Blumen", K.PFLANZE, TerrainObjektTyp.Art.EINZELN, blumen, 1.1)
	_typ("8_steine", "Steine", K.SONSTIGES, TerrainObjektTyp.Art.EINZELN, steine, 3.0)
	_typ("6_steg", "Steg", K.STEG, TerrainObjektTyp.Art.KETTE, [steg], 1.0)
	_mauertyp("2a_steinmauer", "Steinmauer", [_steinmauer(1), _steinmauer(2)])
	_mauertyp("2b_ziegelmauer", "Ziegelmauer", [_ziegelmauer()])
	_mauertyp("2c_stadtmauer", "Stadtmauer", [_stadtmauer()])
	_typ("1_hecke", "Hecke", K.BUSCH, TerrainObjektTyp.Art.KETTE, [hecke])
	_typ("2_zaun", "Zaun", K.MAUER, TerrainObjektTyp.Art.KETTE, [zaun])
	_typ("3_laubbaum", "Laubbaum", K.BAUM, TerrainObjektTyp.Art.EINZELN, laub, 2.8)
	_typ("4_nadelbaum", "Nadelbaum", K.BAUM, TerrainObjektTyp.Art.EINZELN, nadel, 2.4)
	_typ("5_busch", "Busch", K.BUSCH, TerrainObjektTyp.Art.EINZELN, [busch], 1.3)
	print("Modelle fertig")
	quit()


func _beginne() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_stufen.clear()
	_steine.clear()


## Baut eine einfachere Fassung fuer die Ferne. Aus eckigen Modellen macht die Automatik von Godot nichts Brauchbares.
## Sie gilt, sobald die Abweichung auf dem Bildschirm kleiner als ein Pixel ist.
func _stufe(abweichung: float, baue: Callable) -> void:
	var haupt := _st
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	baue.call()
	_st.index()
	_stufen[abweichung] = _st.commit_to_arrays()
	_st = haupt


## Haengt die Punkte der Stufen hinten an. Nur deren eigene Eckennummern benutzen sie.
func _mit_stufen() -> ArrayMesh:
	if _stufen.is_empty():
		return _st.commit()
	var felder := _st.commit_to_arrays()
	var lods := {}
	for abweichung: float in _stufen:
		var stufe: Array = _stufen[abweichung]
		var ab: int = felder[Mesh.ARRAY_VERTEX].size()
		var ecken := PackedInt32Array()
		for e: int in stufe[Mesh.ARRAY_INDEX]:
			ecken.append(ab + e)
		lods[abweichung] = ecken
		for was: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR]:
			felder[was] += stufe[was]
	var aus := ArrayMesh.new()
	aus.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder, [], lods)
	return aus


## "mehr" sind weitere Kollisionsformen: [Masse der Box, Mitte].
func _speichere(name_: String, form: Shape3D, mitte: Vector3, mehr: Array[Array] = []) -> PackedScene:
	_st.index()
	var mesh := _mit_stufen()
	mesh.surface_set_material(0, _material)
	ResourceSaver.save(mesh, ZIEL + name_ + ".res", ResourceSaver.FLAG_COMPRESS)
	mesh = load(ZIEL + name_ + ".res")
	var k := StaticBody3D.new()
	k.name = name_.to_pascal_case()
	var m := MeshInstance3D.new()
	m.name = "Modell"
	m.mesh = mesh
	k.add_child(m)
	m.owner = k
	var f := CollisionShape3D.new()
	f.name = "Form"
	f.shape = form
	f.position = mitte
	k.add_child(f)
	f.owner = k
	if form == null:
		k.remove_child(f)
		f.free()
	for angaben in mehr:
		var g := CollisionShape3D.new()
		g.shape = _box_form(angaben[0])
		g.position = angaben[1]
		k.add_child(g)
		g.name = "Form%d" % k.get_child_count()
		g.owner = k
	var szene := PackedScene.new()
	szene.pack(k)
	ResourceSaver.save(szene, ZIEL + name_ + ".tscn")
	k.free()
	return load(ZIEL + name_ + ".tscn")


## Beide Bruecken sind einen Meter lange Teile entlang X. Die Lauflaeche liegt knapp ueber dem Ursprung.
func _baue_bruecken() -> void:
	const HALB := 1.15 # So weit sitzt das Gelaender von der Mitte.
	var gelaender := func(achsen: Array) -> void:
		for z: float in [-HALB, HALB]:
			_quader(Vector3(0, 0.98, z), Vector3(1.0, 0.10, 0.14), HOLZ.lightened(0.16), achsen)
			_quader(Vector3(0, 0.55, z), Vector3(1.0, 0.08, 0.07), HOLZ.lightened(0.06), achsen)
			_quader(Vector3(0, 0.40, z), Vector3(0.12, 1.10, 0.12), HOLZ, [0, 2])
			_quader(Vector3(0, -0.20, z * 0.8), Vector3(1.0, 0.28, 0.18), HOLZ.darkened(0.12), achsen)
	_beginne()
	for i in 4:
		_quader(Vector3(-0.375 + i / 4.0, 0.01, 0), Vector3(0.23, 0.08, 2.5), HOLZ.lightened(0.22 + (i * 3 % 4) * 0.035))
	gelaender.call([1, 2])
	_stufe(0.05, func() -> void:
		_quader(Vector3(0, 0.01, 0), Vector3(1.0, 0.08, 2.5), HOLZ.lightened(0.27), [1, 2])
		gelaender.call([2]))
	var rand: Array[Array] = []
	for z: float in [-HALB, HALB]:
		rand.append([Vector3(1.0, 1.05, 0.14), Vector3(0, 0.50, z)])
	var holz := _speichere("bruecke_holz", _box_form(Vector3(1.0, 0.30, 2.5)), Vector3(0, -0.10, 0), rand)

	var zufall := RandomNumberGenerator.new()
	zufall.seed = 31
	_beginne()
	var stein := Color(0.63, 0.60, 0.55)
	_quader(Vector3(0, -0.36, 0), Vector3(1.0, 0.78, 2.72), stein.darkened(0.38))
	# Platten auf der Lauflaeche, in jeder Reihe versetzt.
	for reihe in 5:
		var fugen: Array[float] = []
		fugen.assign([0.0] if reihe % 2 == 0 else [-0.25, 0.25])
		var grenzen: Array[float] = [-0.5]
		grenzen.append_array(fugen)
		grenzen.append(0.5)
		for i in grenzen.size() - 1:
			_quader(Vector3((grenzen[i] + grenzen[i + 1]) * 0.5, 0.02, -0.88 + reihe * 0.44), Vector3(grenzen[i + 1] - grenzen[i] - 0.03, 0.06, 0.41), stein.lightened(zufall.randf() * 0.14).darkened(zufall.randf() * 0.12))
	for z: float in [-1.26, 1.26]:
		_steine.clear()
		var haupt := _st # _steinreihe() baut um die Mitte. Hier zaehlt nur, was sie sich merkt.
		_st = SurfaceTool.new()
		_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 5:
			var fugen: Array[float] = []
			fugen.assign([0.0] if i % 2 == 0 else [-0.25, 0.25])
			_steinreihe(fugen, -0.75 + i * 0.27, 0.27, 0.32, stein, zufall, 0.012, 0.025)
		_steinreihe([], 0.60, 0.12, 0.44, stein.lightened(0.10), zufall, 0.0, 0.0)
		_st = haupt
		for s in _steine:
			_quader(s[0] + Vector3(0, 0, z), s[1], s[2])
	_stufe(0.06, func() -> void:
		_quader(Vector3(0, -0.36, 0), Vector3(1.0, 0.80, 2.72), stein.darkened(0.05), [1, 2])
		for z: float in [-1.26, 1.26]:
			_quader(Vector3(0, -0.07, z), Vector3(1.0, 1.36, 0.32), stein.darkened(0.04), [2])
			_quader(Vector3(0, 0.66, z), Vector3(1.0, 0.12, 0.44), stein.lightened(0.08), [1, 2]))
	rand = []
	for z: float in [-1.26, 1.26]:
		rand.append([Vector3(1.0, 1.05, 0.40), Vector3(0, 0.50, z)])
	var steinern := _speichere("bruecke_stein", _box_form(Vector3(1.0, 0.75, 2.5)), Vector3(0, -0.325, 0), rand)
	_typ("6a_holzbruecke", "Holzbrücke", K.BRUECKE, TerrainObjektTyp.Art.KETTE, [holz], 1.0, 0.04)
	_typ("6b_steinbruecke", "Steinbrücke", K.BRUECKE, TerrainObjektTyp.Art.KETTE, [steinern], 1.0, 0.08)


func _typ(datei: String, name_: String, kategorie: TerrainObjektTyp.Kategorie, art: TerrainObjektTyp.Art, szenen: Array[PackedScene], abstand := 3.0, woelbung := 0.0) -> void:
	var t := TerrainObjektTyp.new()
	t.name = name_
	t.kategorie = kategorie
	t.art = art
	t.szenen = szenen
	t.abstand = abstand
	t.schwimmt = kategorie in [K.STEG, K.BRUECKE]
	t.spannt = kategorie == K.BRUECKE
	t.woelbung = woelbung
	if datei == "7_blumen":
		t.auto_kollision = false # Blumen sollen niemanden aufhalten.
		t.sichtweite = 60.0
		t.skala_min = 0.8
		t.skala_max = 1.25
	elif datei == "8_steine":
		t.sichtweite = 120.0
		t.skala_min = 0.6
		t.skala_max = 1.4
	if t.schwimmt:
		t.laengsachse = TerrainObjektTyp.Achse.X
	ResourceSaver.save(t, TYPEN + datei + ".tres")


func _box_form(mass: Vector3) -> BoxShape3D:
	var f := BoxShape3D.new()
	f.size = mass
	return f


func _stamm_form(radius: float, hoehe: float) -> CylinderShape3D:
	var f := CylinderShape3D.new()
	f.radius = radius
	f.height = hoehe
	return f


func _punkt(p: Vector3, n: Vector3, farbe: Color) -> void:
	_st.set_normal(n.normalized())
	_st.set_color(farbe)
	_st.add_vertex(p)


func _flaeche(a: Vector3, b: Vector3, c: Vector3, n: Array, f: Array) -> void:
	_punkt(a, n[0], f[0])
	_punkt(b, n[1], f[1])
	_punkt(c, n[2], f[2])


func _quader(mitte: Vector3, mass: Vector3, farbe: Color, achsen: Array = [0, 1, 2]) -> void:
	for achse: int in achsen:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[achse] = s
			var u := Vector3.ZERO
			u[(achse + 1) % 3] = 1.0
			var v := n.cross(u)
			var e := func(a: float, b: float) -> Vector3: return mitte + (n + u * a + v * b) * mass * 0.5
			var hell := farbe.darkened(0.08 if achse == 1 else 0.0)
			_flaeche(e.call(-1, -1), e.call(-1, 1), e.call(1, 1), [n, n, n], [hell, hell, hell])
			_flaeche(e.call(-1, -1), e.call(1, 1), e.call(1, -1), [n, n, n], [hell, hell, hell])


func _stamm(unten: float, oben: float, hoehe: float) -> void:
	for i in 7:
		var a := i * TAU / 7.0
		var b := (i + 1) * TAU / 7.0
		var ra := Vector3(cos(a), 0, sin(a))
		var rb := Vector3(cos(b), 0, sin(b))
		var o := Vector3.UP * hoehe
		var tief := Vector3.DOWN * 0.3
		_flaeche(ra * unten + tief, o + rb * oben, o + ra * oben, [ra, rb, ra], [HOLZ, HOLZ, HOLZ])
		_flaeche(ra * unten + tief, rb * unten + tief, o + rb * oben, [ra, rb, rb], [HOLZ, HOLZ, HOLZ])


## Unregelmaessige Laubkugel, unten dunkler.
func _kugel(mitte: Vector3, radius: float, farbe: Color, saat: int, form := Vector3(1, 0.9, 1), ringe := 7, teile := 11) -> void:
	_rauschen.seed = saat
	var p := func(r: int, t: int) -> Array:
		var w := r * PI / ringe
		var d := Vector3(sin(w) * cos(t * TAU / teile), cos(w), sin(w) * sin(t * TAU / teile))
		var x := _rauschen.get_noise_3dv(d * 2.0)
		return [mitte + d * radius * (1.0 + x * 0.32) * form, d, farbe.darkened(clampf(0.28 - d.y * 0.32, 0.0, 0.5)).lightened(clampf(x * 0.35, 0.0, 0.2))]
	for r in ringe:
		for t in teile:
			var a: Array = p.call(r, t)
			var b: Array = p.call(r, (t + 1) % teile)
			var c: Array = p.call(r + 1, (t + 1) % teile)
			var d: Array = p.call(r + 1, t)
			if r > 0:
				_flaeche(a[0], c[0], b[0], [a[1], c[1], b[1]], [a[2], c[2], b[2]])
			if r < ringe - 1:
				_flaeche(a[0], d[0], c[0], [a[1], d[1], c[1]], [a[2], d[2], c[2]])


## Mauern reichen etwas in den Boden, damit am Hang kein Spalt bleibt.
func _mauertyp(datei: String, name_: String, szenen: Array[PackedScene]) -> void:
	var t := TerrainObjektTyp.new()
	t.name = name_
	t.kategorie = K.MAUER
	t.art = TerrainObjektTyp.Art.KETTE
	t.szenen = szenen
	t.laengsachse = TerrainObjektTyp.Achse.X
	t.senkrecht = true
	ResourceSaver.save(t, TYPEN + datei + ".tres")


## Fuellt eine Reihe von -0,5 bis 0,5 m mit Steinen. "fugen" sind die Stellen dazwischen.
func _steinreihe(fugen: Array[float], y: float, hoch: float, dick: float, farbe: Color, zufall: RandomNumberGenerator, streuung: float, fuge := 0.018) -> void:
	var grenzen: Array[float] = [-0.5]
	grenzen.append_array(fugen)
	grenzen.append(0.5)
	for i in grenzen.size() - 1:
		# An den Enden liegt nur die halbe Fuge, die andere Haelfte bringt das Nachbarteil mit.
		var von := grenzen[i] + fuge * 0.5
		var bis := grenzen[i + 1] - fuge * 0.5
		var tief := dick + zufall.randf_range(-streuung, streuung)
		# Jeder Stein bekommt einen eigenen Ton, mal waermer, mal kuehler.
		var ton := farbe.lightened(zufall.randf() * 0.16).darkened(zufall.randf() * 0.20)
		ton = ton.lerp([Color(0.62, 0.50, 0.38), Color(0.52, 0.52, 0.54)][zufall.randi() % 2], zufall.randf() * 0.22)
		_steine.append([Vector3((von + bis) * 0.5, y + hoch * 0.5, 0), Vector3(bis - von, hoch - fuge, tief), ton])
		_quader(_steine[-1][0], _steine[-1][1], ton)


## Mittlere Farbe einer Mauer von vorn, zwischen zwei Hoehen. Zwischen den Steinen sieht man die Fugen.
func _mischton(von: float, bis: float, fugen: Color) -> Color:
	var summe := Color(0, 0, 0)
	var rest := bis - von
	for s in _steine:
		if s[0].y > von and s[0].y < bis:
			var gross: float = s[1].x * s[1].y
			summe += (s[2] as Color).srgb_to_linear() * gross
			rest -= gross
	summe += fugen.srgb_to_linear() * maxf(rest, 0.0)
	return Color(summe.r / (bis - von), summe.g / (bis - von), summe.b / (bis - von)).linear_to_srgb()


## Nur Vorder- und Rueckseite der Steine bis zu dieser Hoehe, die schmalen Seiten in den Fugen fallen weg.
func _steinfronten(bis: float) -> void:
	for s in _steine:
		if s[0].y < bis:
			_quader(s[0], s[1], s[2], [2])


func _steinmauer(saat: int) -> PackedScene:
	var zufall := RandomNumberGenerator.new()
	zufall.seed = saat
	_beginne()
	_quader(Vector3(0, 0.35, 0), Vector3(1.0, 1.0, 0.30), Color(0.45, 0.38, 0.29))
	var y := -0.15
	for hoch: float in [0.27, 0.22, 0.24, 0.19]:
		var mitte := zufall.randf_range(-0.12, 0.12)
		var fugen: Array[float] = []
		fugen.assign([mitte] if zufall.randf() < 0.4 else [mitte - 0.2, mitte + 0.16])
		_steinreihe(fugen, y, hoch, 0.42, Color(0.72, 0.65, 0.53), zufall, 0.035)
		y += hoch
	_steinreihe([zufall.randf_range(-0.1, 0.1)], y, 0.13, 0.52, Color(0.83, 0.77, 0.64), zufall, 0.02)
	var oben: float = _steine[-1][0].y
	_stufe(0.1, func() -> void:
		_quader(Vector3(0, (y - 0.15) * 0.5, 0), Vector3(1.0, y + 0.15, 0.42), _mischton(-0.15, y, Color(0.45, 0.38, 0.29)))
		_quader(Vector3(0, oben, 0), Vector3(1.0, 0.112, 0.52), _mischton(y, y + 0.13, Color(0.45, 0.38, 0.29))))
	return _speichere("mauer_stein_%d" % saat, _box_form(Vector3(1.0, 1.05, 0.46)), Vector3(0, 0.375, 0))


func _ziegelmauer() -> PackedScene:
	var zufall := RandomNumberGenerator.new()
	zufall.seed = 7
	_beginne()
	_quader(Vector3(0, 0.70, 0), Vector3(1.0, 1.7, 0.25), Color(0.60, 0.52, 0.44))
	var ziegel := Color(0.63, 0.29, 0.25)
	for i in 14:
		var fugen: Array[float] = []
		fugen.assign([-0.25, 0.0, 0.25] if i % 2 == 0 else [-0.375, -0.125, 0.125, 0.375])
		_steinreihe(fugen, -0.15 + i * 0.118, 0.118, 0.28, ziegel, zufall, 0.004, 0.016)
	_steinreihe([0.0], 1.50, 0.09, 0.40, Color(0.80, 0.74, 0.61), zufall, 0.0)
	var fuge := Color(0.60, 0.52, 0.44)
	var sims := func() -> void: _quader(Vector3(0, 1.545, 0), Vector3(1.0, 0.074, 0.40), _mischton(1.50, 1.59, fuge))
	_stufe(0.02, func() -> void:
		_quader(Vector3(0, 0.70, 0), Vector3(1.0, 1.7, 0.25), fuge)
		_steinfronten(1.50)
		sims.call())
	_stufe(0.08, func() -> void:
		_quader(Vector3(0, 0.6775, 0), Vector3(1.0, 1.655, 0.28), _mischton(-0.15, 1.502, fuge))
		sims.call())
	return _speichere("mauer_ziegel", _box_form(Vector3(1.0, 1.75, 0.32)), Vector3(0, 0.72, 0))


func _stadtmauer() -> PackedScene:
	var zufall := RandomNumberGenerator.new()
	zufall.seed = 12
	_beginne()
	var stein := Color(0.62, 0.60, 0.57)
	_quader(Vector3(0, 1.35, 0), Vector3(1.0, 3.5, 0.72), stein.darkened(0.45))
	for i in 7:
		var fugen: Array[float] = []
		fugen.assign([0.0] if i % 2 == 0 else [-0.25, 0.25])
		_steinreihe(fugen, -0.4 + i * 0.49, 0.49, 0.80, stein, zufall, 0.015, 0.03)
	_steinreihe([], 3.03, 0.16, 0.98, stein.lightened(0.10), zufall, 0.0)
	_quader(Vector3(0, 3.47, 0), Vector3(0.56, 0.56, 0.80), stein)
	_quader(Vector3(0, 3.78, 0), Vector3(0.64, 0.08, 0.90), stein.lightened(0.12))
	var kopf := func() -> void:
		_quader(Vector3(0, 3.11, 0), Vector3(1.0, 0.13, 0.98), _steine[-1][2])
	_stufe(0.03, func() -> void:
		_quader(Vector3(0, 1.35, 0), Vector3(1.0, 3.5, 0.72), stein.darkened(0.45))
		_steinfronten(3.0)
		kopf.call()
		_quader(Vector3(0, 3.47, 0), Vector3(0.56, 0.56, 0.80), stein, [0, 2])
		_quader(Vector3(0, 3.78, 0), Vector3(0.64, 0.08, 0.90), stein.lightened(0.12)))
	_stufe(0.15, func() -> void:
		_quader(Vector3(0, 1.33, 0), Vector3(1.0, 3.46, 0.80), _mischton(-0.4, 3.03, stein.darkened(0.45)))
		kopf.call()
		_quader(Vector3(0, 3.505, 0), Vector3(0.58, 0.63, 0.82), stein))
	return _speichere("mauer_stadt", _box_form(Vector3(1.0, 4.1, 0.84)), Vector3(0, 1.65, 0))


#region Hangpflanzen

## Alle zeigen mit +Z vom Hang weg, der Ursprung liegt auf seiner Oberflaeche. Was dahinter liegt, steckt im Fels.
func _baue_hangpflanzen() -> void:
	var S := TerrainObjektTyp.Standort
	var kiefern: Array[PackedScene] = []
	for v in 2:
		var s := 1.0 if v == 0 else -1.0
		_beginne()
		var stamm: Array[Vector3] = []
		stamm.assign([Vector3(0, -0.35, -0.6), Vector3(0, -0.05, 0.05), Vector3(0.08 * s, 0.22, 0.6), Vector3(0.22 * s, 0.75, 1.0), Vector3(0.12 * s, 1.45, 1.12), Vector3(-0.1 * s, 2.1, 1.3)])
		if v == 1:
			stamm.assign([Vector3(0, -0.3, -0.6), Vector3(0, 0.0, 0.05), Vector3(-0.15, 0.1, 0.75), Vector3(-0.35, 0.4, 1.35), Vector3(-0.3, 0.95, 1.75)])
		_rohr(stamm, 0.21, 0.07, HOLZ)
		_wurzeln(0.2, v)
		var gruen := Color(0.13, 0.42, 0.28)
		var kronen := [[Vector3(-0.1, 2.3, 1.3), 0.78], [Vector3(0.75, 1.55, 1.35), 0.6], [Vector3(-0.65, 1.3, 1.5), 0.55]] if v == 0 else [[Vector3(-0.3, 1.15, 1.8), 0.72], [Vector3(0.35, 0.75, 1.5), 0.52], [Vector3(-0.95, 0.65, 1.45), 0.45]]
		for i in kronen.size():
			var ort: Vector3 = kronen[i][0]
			if i > 0:
				var ast: Array[Vector3] = []
				ast.assign([stamm[-2].lerp(stamm[-3], 0.3 * i), ort + Vector3.DOWN * 0.08])
				_rohr(ast, 0.07, 0.035, HOLZ)
			_kugel(ort, kronen[i][1], gruen.lightened(0.08 * i), 70 + v * 5 + i, Vector3(1.0, 0.42, 0.85))
		kiefern.append(_speichere_hang("hangkiefer_%d" % (v + 1), stamm))
	_hangtyp("9a_hangkiefer", "Hangkiefer", kiefern, 3.2, S.HANG_AUFRECHT, 0.0, 0.75, 1.25)

	var baeume: Array[PackedScene] = []
	for v in 2:
		var s := 1.0 if v == 0 else -1.0
		_beginne()
		var stamm: Array[Vector3] = []
		stamm.assign([Vector3(0, -0.3, -0.6), Vector3(0, -0.03, 0.05), Vector3(0.1 * s, 0.3, 0.55), Vector3(0.05 * s, 0.95, 0.85 + v * 0.2), Vector3(-0.1 * s, 1.7 - v * 0.4, 1.0 + v * 0.3)])
		_rohr(stamm, 0.18, 0.09, HOLZ.lightened(0.05))
		_wurzeln(0.17, 4 + v)
		var laub := Color(0.42, 0.66, 0.31) if v == 0 else Color(0.55, 0.70, 0.30)
		var krone: Vector3 = stamm[-1] + Vector3(0, 0.45, 0.05)
		_kugel(krone, 0.85 - v * 0.1, laub, 80 + v * 5)
		for i in 3:
			var w := i * TAU / 3.0 + 0.5 * v
			_kugel(krone + Vector3(cos(w) * 0.6, -0.25 + (i % 2) * 0.3, sin(w) * 0.45 + 0.1), 0.52 + (i % 2) * 0.08, laub, 81 + v * 5 + i)
		baeume.append(_speichere_hang("hangbaum_%d" % (v + 1), stamm))
	_hangtyp("9b_hangbaum", "Krummer Laubbaum", baeume, 3.0, S.HANG_AUFRECHT, 0.0, 0.75, 1.25)

	_beginne()
	_wurzeln(0.1, 9)
	for i in 4:
		_kugel([Vector3(0, 0.22, 0.32), Vector3(0.36, 0.08, 0.24), Vector3(-0.34, 0.02, 0.26), Vector3(0.05, -0.18, 0.3)][i], [0.42, 0.32, 0.34, 0.28][i], Color(0.38, 0.60, 0.27), 90 + i)
	_hangtyp("9c_hangbusch", "Hangbusch", [_speichere("hangbusch", null, Vector3.ZERO)], 1.5, S.HANG_AUFRECHT, 0.0, 0.7, 1.3)

	_beginne()
	var wedel := func(teile: int) -> void:
		for i in 9:
			_hangwedel(lerpf(-1.35, 1.35, i / 8.0), 0.75 + 0.16 * (i % 3), 0.95 - 0.35 * (i % 2), Color(0.33, 0.58, 0.22).lightened(0.05 * (i % 3)), teile)
	wedel.call(6)
	_stufe(0.03, wedel.bind(3))
	var farn := _speichere("hangfarn", null, Vector3.ZERO)
	_hangtyp("9d_hangfarn", "Hangfarn", [farn], 1.0, S.HANG_AUFRECHT, 90.0, 0.7, 1.3)

	_hangtyp("9e_efeu", "Efeu", [_efeu(1, 7, 0.85, 1.7), _efeu(2, 5, 0.6, 3.0)], 1.5, S.HANG_ANLIEGEND, 120.0, 0.8, 1.35)

	var polster: Array[PackedScene] = []
	for v in 2:
		_beginne()
		var bunt: Color = [Color(0.93, 0.45, 0.68), Color(0.97, 0.94, 0.86)][v]
		var kissen := func(fern: bool) -> void:
			for i in 3:
				_kugel([Vector3(0, 0, 0.0), Vector3(0.24, -0.14, 0.0), Vector3(-0.22, -0.18, 0.0)][i], [0.3, 0.22, 0.24][i], Color(0.36, 0.56, 0.27), 100 + v * 4 + i, Vector3(1.0, 0.85, 0.5), 5 if fern else 7, 8 if fern else 11)
			var zufall := RandomNumberGenerator.new()
			zufall.seed = 30 + v
			for i in 26:
				var w := zufall.randf() * TAU
				var weit := sqrt(zufall.randf())
				var ab := Vector2(cos(w) * weit, sin(w) * weit)
				var n := Vector3(ab.x * 0.6, ab.y * 0.6 + 0.25, 1.0).normalized()
				_rosette(Vector3(ab.x * 0.36, ab.y * 0.27 - 0.08, 0.17 - weit * weit * 0.09), n, 0.05 + zufall.randf() * 0.02, bunt.darkened(zufall.randf() * 0.15), fern)
		kissen.call(false)
		_stufe(0.03, kissen.bind(true))
		polster.append(_speichere("hangblumen_%d" % (v + 1), null, Vector3.ZERO))
	_hangtyp("9f_hangblumen", "Polsterblumen", polster, 0.9, S.HANG_ANLIEGEND, 70.0, 0.75, 1.4)


func _hangtyp(datei: String, name_: String, szenen: Array[PackedScene], abstand: float, standort: TerrainObjektTyp.Standort, sicht: float, klein: float, gross: float) -> void:
	var t := TerrainObjektTyp.new()
	t.name = name_
	t.kategorie = K.BAUM if "kiefer" in datei or "baum" in datei else (K.BUSCH if "busch" in datei else K.PFLANZE)
	t.art = TerrainObjektTyp.Art.EINZELN
	t.szenen = szenen
	t.abstand = abstand
	t.standort = standort
	t.sichtweite = sicht
	t.auto_kollision = false # Baeume bringen ihre Form mit, Pflanzen halten niemanden auf.
	t.skala_min = klein
	t.skala_max = gross
	ResourceSaver.save(t, TYPEN + datei + ".tres")


## Speichert einen Baum mit einer Kapsel am Stamm, vom Austritt aus dem Fels bis zur Krone.
func _speichere_hang(name_: String, stamm: Array[Vector3]) -> PackedScene:
	var weg := stamm[-1] - stamm[1]
	var form := CapsuleShape3D.new()
	form.radius = 0.2
	form.height = weg.length()
	var szene := _speichere(name_, form, (stamm[-1] + stamm[1]) * 0.5)
	var k := szene.instantiate()
	(k.get_node("Form") as Node3D).quaternion = Quaternion(Vector3.UP, weg.normalized())
	var neu := PackedScene.new()
	neu.pack(k)
	k.free()
	neu.take_over_path(ZIEL + name_ + ".tscn")
	ResourceSaver.save(neu, ZIEL + name_ + ".tscn")
	return load(ZIEL + name_ + ".tscn")


## Ein gebogenes Rohr entlang der Punkte, das duenner wird.
func _rohr(punkte: Array[Vector3], dick: float, duenn: float, farbe: Color, teile := 6) -> void:
	var ringe := []
	for i in punkte.size():
		var d := (punkte[mini(i + 1, punkte.size() - 1)] - punkte[maxi(i - 1, 0)]).normalized()
		var u := d.cross(Vector3.RIGHT if absf(d.x) < 0.8 else Vector3.UP).normalized()
		var v := u.cross(d)
		var r := lerpf(dick, duenn, i / float(punkte.size() - 1))
		var ring := []
		for k in teile:
			var aussen := u * cos(k * TAU / teile) + v * sin(k * TAU / teile)
			ring.append([punkte[i] + aussen * r, aussen])
		ringe.append(ring)
	for i in ringe.size() - 1:
		for k in teile:
			var a: Array = ringe[i][k]
			var b: Array = ringe[i][(k + 1) % teile]
			var c: Array = ringe[i + 1][(k + 1) % teile]
			var d: Array = ringe[i + 1][k]
			_flaeche(a[0], c[0], d[0], [a[1], c[1], d[1]], [farbe, farbe, farbe])
			_flaeche(a[0], b[0], c[0], [a[1], b[1], c[1]], [farbe, farbe, farbe])


## Wurzeln, die sich am Fels festhalten.
func _wurzeln(dick: float, saat: int) -> void:
	for i in 4:
		var w := i * TAU / 4.0 + 0.4 + saat * 0.7
		var weit := 0.42 + 0.1 * ((i + saat) % 3)
		var weg: Array[Vector3] = []
		weg.assign([Vector3(0, 0.02, 0.12), Vector3(cos(w) * weit * 0.5, sin(w) * weit * 0.5, 0.05), Vector3(cos(w) * weit, sin(w) * weit, -0.1)])
		_rohr(weg, dick * 0.55, dick * 0.12, HOLZ.darkened(0.1), 5)


## Ein Farnwedel, der erst hinaus und dann hinab haengt, von beiden Seiten sichtbar.
func _hangwedel(winkel: float, laenge: float, auf: float, farbe: Color, teile := 6) -> void:
	var aussen := Vector3(sin(winkel), 0, cos(winkel) * 0.8 + 0.15).normalized()
	var quer := aussen.cross(Vector3.UP).normalized()
	var mitte := func(t: float) -> Vector3: return aussen * laenge * t + Vector3.UP * laenge * (auf * t - 1.25 * t * t)
	for i in teile:
		var t := 0.06 + i * 0.9 / teile
		var a: Vector3 = mitte.call(t)
		var b: Vector3 = mitte.call(t + 0.94 / teile + 0.033)
		var breit := laenge * 0.25 * (1.0 - t * 0.8)
		var n := quer.cross((b - a).normalized())
		n *= signf(n.y) if absf(n.y) > 0.01 else 1.0
		for s: float in [-1.0, 1.0]:
			var ecken := [a, b + quer * s * breit, b]
			var toene := [farbe.darkened(0.25), farbe.lightened(0.12), farbe]
			_flaeche(ecken[0], ecken[1], ecken[2], [n, n, n], toene)
			_flaeche(ecken[0], ecken[2], ecken[1], [n, n, n], [toene[0], toene[2], toene[1]])


## Ranken, die an der Wand hinabwachsen. Der Ursprung liegt im oberen Drittel.
func _efeu(saat: int, ranken: int, breit: float, lang: float) -> PackedScene:
	# Der Zufall zieht die Ranken zur Seite. Erst messen, dann mittig bauen.
	_beginne()
	_ranken(saat, ranken, breit, lang, 0.0, false)
	var mitte := _st.commit().get_aabb().get_center().x
	_beginne()
	_ranken(saat, ranken, breit, lang, -mitte, false)
	_stufe(0.04, _ranken.bind(saat, ranken, breit, lang, -mitte, true))
	return _speichere("efeu_%d" % saat, null, Vector3.ZERO)


## "fern" behaelt nur jedes dritte Blattpaar und macht es groesser.
func _ranken(saat: int, ranken: int, breit: float, lang: float, versatz: float, fern: bool) -> void:
	var zufall := RandomNumberGenerator.new()
	zufall.seed = 50 + saat
	var gruen := Color(0.20, 0.44, 0.19)
	for r in ranken:
		var x := lerpf(-breit, breit, (r + 0.5) / ranken) * 0.75
		var meter := lang * zufall.randf_range(0.6, 1.0) * (1.0 - 0.35 * absf(x) / breit)
		var ort := Vector3(x + versatz, lang * 0.3 - absf(x) * 0.3, 0.03)
		var weg: Array[Vector3] = [ort]
		for i in 5: # Ein Blattschopf verdeckt den Anfang des Stiels.
			_blatt(ort + Vector3(0, -0.05, 0.06), Vector3(lerpf(-1.0, 1.0, i / 4.0), 0.6, 0), Vector3(0, 0.4, 1.0).normalized(), 0.2, gruen.lightened(0.05 * i))
		var richtung := x * 0.25
		var schritte := ceili(meter / 0.11)
		for i in schritte:
			richtung = clampf(richtung + zufall.randf_range(-0.35, 0.35), -0.8, 0.8)
			ort += Vector3(richtung * 0.09, -0.105, 0)
			if i % (8 if fern else 4) == 3 or i == schritte - 1:
				weg.append(ort)
			var klein := 1.0 - 0.45 * i / schritte
			for seite: float in [-1.0, 1.0]:
				var hin := Vector3(seite * zufall.randf_range(0.5, 1.2), -zufall.randf_range(0.3, 1.0), 0).normalized()
				var n := Vector3(seite * 0.25 + zufall.randf_range(-0.25, 0.25), zufall.randf_range(0.0, 0.5), 1.0).normalized()
				var fuss := ort + Vector3(seite * 0.02, zufall.randf_range(-0.04, 0.04), zufall.randf_range(0.03, 0.13))
				var gross := zufall.randf_range(0.17, 0.25) * klein
				var farbe := gruen.lightened(zufall.randf() * 0.22).lerp(Color(0.5, 0.62, 0.25), zufall.randf() * 0.25)
				if not fern:
					_blatt(fuss, hin, n, gross, farbe)
				elif (schritte - 1 - i) % 3 == 0: # Das letzte Paar bleibt, sonst wird die Ranke kuerzer.
					_blatt(fuss, hin, n, gross * 1.6, farbe)
		_rohr(weg, 0.022, 0.01, HOLZ.darkened(0.2), 3)


## Ein spitzes Blatt mit Mittelfalte. "n" zeigt zum Betrachter.
func _blatt(fuss: Vector3, hin: Vector3, n: Vector3, gross: float, farbe: Color) -> void:
	hin = (hin - n * hin.dot(n)).normalized()
	var quer := hin.cross(n)
	var spitze := fuss + hin * gross
	var bauch := fuss + hin * gross * 0.35 + n * gross * 0.12
	var dunkel := farbe.darkened(0.18)
	_flaeche(fuss, bauch - quer * gross * 0.45, spitze, [n, n, n], [dunkel, farbe, farbe])
	_flaeche(fuss, spitze, bauch + quer * gross * 0.45, [n, n, n], [dunkel, farbe, farbe])


## Kleine Bluete mit fuenf Blaettern, die flach in Richtung "n" schaut.
func _rosette(mitte: Vector3, n: Vector3, gross: float, farbe: Color, fern := false) -> void:
	var u := n.cross(Vector3.RIGHT).normalized()
	if fern:
		_blatt(mitte - u * gross, u, n, gross * 2.0, farbe.lerp(Color(0.98, 0.80, 0.25), 0.1))
		return
	for i in 5:
		var w := i * TAU / 5.0
		_blatt(mitte, u.rotated(n, w), n, gross, farbe)
	var gelb := Color(0.98, 0.80, 0.25)
	var v := u.cross(n)
	var hoch := mitte + n * gross * 0.25
	_flaeche(hoch - v * gross * 0.25 - u * gross * 0.15, hoch + u * gross * 0.3, hoch + v * gross * 0.25 - u * gross * 0.15, [n, n, n], [gelb, gelb, gelb])

#endregion

func _baue_foliage() -> void:
	var gruen := Color(0.45, 0.70, 0.29)
	_beginne()
	for i in 6:
		_halm(i * TAU / 6.0 + 0.3 * (i % 2), 0.05, 0.17 + 0.05 * (i % 3), 0.012, 0.05, gruen)
	var gras := _speichere("foliage_gras", null, Vector3.ZERO)
	_foliage("1_kurzes_gras", "Kurzes Gras", [gras], 7.0, 0.5, 40.0)

	var wild: Array[PackedScene] = []
	for v in 3:
		_beginne()
		_blume(Vector3.ZERO, 0.34 + v * 0.05, [Color(0.93, 0.32, 0.30), Color(0.99, 0.80, 0.25), Color(0.45, 0.50, 0.95)][v])
		for i in 3:
			_halm(i * TAU / 3.0 + v, 0.03, 0.2, 0.012, 0.06, gruen)
		wild.append(_speichere("foliage_wildblume_%d" % (v + 1), null, Vector3.ZERO))
	_foliage("2_wildblumen", "Wildblumen", wild, 3.0, 0.45, 55.0)

	_beginne()
	_blume(Vector3.ZERO, 0.15, Color(0.98, 0.98, 0.95))
	_blume(Vector3(0.13, 0, 0.05), 0.12, Color(0.98, 0.98, 0.95))
	_foliage("3_gaensebluemchen", "Gänseblümchen", [_speichere("foliage_gaensebluemchen", null, Vector3.ZERO)], 2.5, 0.25, 40.0)

	_beginne()
	for i in 7:
		_wedel(i * TAU / 7.0 + 0.2 * (i % 2), 0.55 + 0.08 * (i % 3), Color(0.33, 0.58, 0.22))
	_foliage("4_farn", "Farn", [_speichere("foliage_farn", null, Vector3.ZERO)], 0.9, 0.3, 60.0)

	_beginne()
	for i in 6:
		_halm(i * TAU / 6.0, 0.08, 0.7 + 0.25 * (i % 3), 0.03, 0.1, Color(0.18, 0.45, 0.30))
	_foliage("5_seegras", "Seegras", [_speichere("foliage_seegras", null, Vector3.ZERO)], 1.5, 0.9, 40.0, true)


## Fertige Modelle fuer den Gras-Pinsel. Jedes ist ein ganzes Bueschel.
func _baue_gras() -> void:
	var gruen := Color(0.40, 0.62, 0.26)
	var stroh := Color(0.80, 0.67, 0.38)
	var zufall := RandomNumberGenerator.new()
	zufall.seed = 4

	var horst: Array[PackedScene] = []
	for v in 2:
		_beginne()
		for i in 18:
			_grasblatt(i * 2.4 + v, zufall.randf_range(0.0, 0.13), zufall.randf_range(0.26, 0.48), 0.024, zufall.randf_range(0.08, 0.30), gruen.lerp(Color(0.52, 0.66, 0.28), zufall.randf()))
		horst.append(_speichere("gras_horst_%d" % (v + 1), null, Vector3.ZERO))
	_gras("1_horstgras", "Horstgras", horst, 7.0, 0.45)

	var wiese: Array[PackedScene] = []
	for v in 2:
		_beginne()
		for i in 12:
			_grasblatt(i * 2.4 + v, zufall.randf_range(0.0, 0.15), zufall.randf_range(0.22, 0.42), 0.020, zufall.randf_range(0.06, 0.22), gruen.lightened(0.12 * zufall.randf()))
		for i in 5:
			_rispe(i * TAU / 5.0 + v, 0.09, zufall.randf_range(0.48, 0.68), 0.09, 0.020, Color(0.52, 0.64, 0.30), Color(0.80, 0.69, 0.48), 0.19)
		wiese.append(_speichere("gras_wiese_%d" % (v + 1), null, Vector3.ZERO))
	_gras("2_wiesengras", "Wiesengras", wiese, 6.0, 0.5)

	var weizen: Array[PackedScene] = []
	for v in 2:
		_beginne()
		for i in 8:
			_rispe(i * 2.4 + v, 0.02 + i * 0.022, zufall.randf_range(0.78, 0.96), 0.08, 0.024, stroh, Color(0.94, 0.77, 0.38), 0.17)
		for i in 6:
			_grasblatt(i * TAU / 6.0 + v, 0.08, zufall.randf_range(0.35, 0.6), 0.018, 0.2, stroh.lerp(gruen, 0.2))
		weizen.append(_speichere("gras_weizen_%d" % (v + 1), null, Vector3.ZERO))
	_gras("3_weizen", "Weizen", weizen, 7.0, 0.4)

	var schilf: Array[PackedScene] = []
	for v in 2:
		_beginne()
		for i in 13:
			_grasblatt(i * 2.4 + v, zufall.randf_range(0.02, 0.22), zufall.randf_range(1.0, 1.7), 0.034, zufall.randf_range(0.10, 0.55), Color(0.38, 0.58, 0.29).lerp(Color(0.60, 0.68, 0.38), zufall.randf()))
		for i in 3:
			_rispe(i * TAU / 3.0 + v * 0.7, 0.12, zufall.randf_range(1.45, 1.85), 0.06, 0.032, Color(0.52, 0.62, 0.32), Color(0.47, 0.30, 0.17), 0.26, true)
		schilf.append(_speichere("gras_schilf_%d" % (v + 1), null, Vector3.ZERO))
	_gras("4_schilf", "Schilf", schilf, 3.0, 0.35)

	_beginne()
	for i in 30:
		_grasblatt(i * 2.4, zufall.randf_range(0.0, 0.16), zufall.randf_range(0.55, 1.0), 0.020, zufall.randf_range(0.30, 0.80), Color(0.52, 0.62, 0.36).lerp(stroh, zufall.randf() * 0.5))
	for i in 6:
		_rispe(i * TAU / 6.0, 0.06, zufall.randf_range(1.3, 1.7), 0.26, 0.070, stroh, Color(0.96, 0.91, 0.79), 0.55)
	_gras("5_pampasgras", "Pampasgras", [_speichere("gras_pampas", null, Vector3.ZERO)], 1.0, 0.4)

	var trocken: Array[PackedScene] = []
	for v in 2:
		_beginne()
		for i in 16:
			_grasblatt(i * 2.4 + v, zufall.randf_range(0.0, 0.13), zufall.randf_range(0.28, 0.55), 0.019, zufall.randf_range(0.08, 0.30), stroh.lightened(0.08).lerp(Color(0.72, 0.60, 0.36), zufall.randf()))
		trocken.append(_speichere("gras_trocken_%d" % (v + 1), null, Vector3.ZERO))
	_gras("6_trockengras", "Trockengras", trocken, 7.0, 0.5)
	print("Gras fertig")


func _gras(datei: String, name_: String, modelle: Array[PackedScene], dichte: float, wind: float) -> void:
	var g := TerrainGrasTyp.new()
	g.name = name_
	g.modelle = modelle
	g.dichte = dichte
	g.wind = wind
	DirAccess.make_dir_recursive_absolute(TerrainGrasTyp.MITGELIEFERTES_GRAS)
	ResourceSaver.save(g, "%s/%s.tres" % [TerrainGrasTyp.MITGELIEFERTES_GRAS, datei])


## Ein Blatt, das sich nach aussen biegt und spitz zulaeuft.
func _grasblatt(winkel: float, abstand: float, hoehe: float, breite: float, neigung: float, farbe: Color) -> void:
	var aussen := Vector3(cos(winkel), 0, sin(winkel))
	var quer := aussen.cross(Vector3.UP)
	var up := Vector3.UP
	var n := [up, up, up]
	var ort := func(t: float) -> Vector3: return aussen * (abstand + neigung * t * t) + up * hoehe * (t * 1.15 - t * t * 0.15 * (1.0 + neigung / hoehe))
	var unten := farbe.darkened(0.28)
	var mitte := farbe
	var a: Vector3 = ort.call(0.0)
	var b: Vector3 = ort.call(0.55)
	_flaeche(a - quer * breite, b - quer * breite * 0.75, a + quer * breite, n, [unten, mitte, unten])
	_flaeche(a + quer * breite, b - quer * breite * 0.75, b + quer * breite * 0.75, n, [unten, mitte, mitte])
	_flaeche(b - quer * breite * 0.75, ort.call(1.0), b + quer * breite * 0.75, n, [mitte, farbe.lightened(0.18), mitte])


## Ein Stiel mit Aehre, Kolben oder Wedel an der Spitze, aus zwei gekreuzten Flaechen.
func _rispe(winkel: float, abstand: float, hoehe: float, neigung: float, dick: float, stiel: Color, farbe: Color, lang: float, walze := false) -> void:
	var aussen := Vector3(cos(winkel), 0, sin(winkel))
	var up := Vector3.UP
	var n := [up, up, up]
	var fuss := aussen * abstand
	var hals := fuss + aussen * neigung * 0.6 + up * (hoehe - lang)
	var spitze := fuss + aussen * neigung + up * hoehe
	for k in 2:
		var quer := aussen.rotated(up, PI * 0.25 + k * PI * 0.5)
		_flaeche(fuss - quer * 0.011, hals, fuss + quer * 0.011, n, [stiel.darkened(0.25), stiel, stiel.darkened(0.25)])
		# Unten schnell dick, oben spitz. Ein Kolben ist fast ueberall gleich dick.
		var b := hals.lerp(spitze, 0.12 if walze else 0.28)
		var c := hals.lerp(spitze, 0.88 if walze else 0.62)
		var oben := dick * (1.0 if walze else 0.72)
		_flaeche(hals, b - quer * dick, b + quer * dick, n, [farbe.darkened(0.2), farbe.darkened(0.08), farbe.darkened(0.08)])
		_flaeche(b - quer * dick, c - quer * oben, b + quer * dick, n, [farbe.darkened(0.08), farbe, farbe.darkened(0.08)])
		_flaeche(b + quer * dick, c - quer * oben, c + quer * oben, n, [farbe.darkened(0.08), farbe, farbe])
		_flaeche(c - quer * oben, spitze, c + quer * oben, n, [farbe, farbe.lightened(0.15), farbe])


func _foliage(datei: String, name_: String, modelle: Array[PackedScene], dichte: float, wind: float, sicht: float, unter_wasser := false) -> void:
	var f := TerrainFoliageTyp.new()
	f.name = name_
	f.modelle = modelle
	f.dichte = dichte
	f.wind = wind
	f.sichtweite = sicht
	if unter_wasser:
		f.wo = TerrainFoliageTyp.Wo.UNTER_WASSER
	ResourceSaver.save(f, "res://addons/terrain_editor/foliage/%s.tres" % datei)


## Ein spitz zulaufender Halm, der sich nach aussen neigt.
func _halm(winkel: float, abstand: float, hoehe: float, breite: float, neigung: float, farbe: Color) -> void:
	var aussen := Vector3(cos(winkel), 0, sin(winkel))
	var quer := aussen.cross(Vector3.UP) * breite
	var fuss := aussen * abstand
	var up := Vector3.UP
	_flaeche(fuss - quer, fuss + aussen * neigung + up * hoehe, fuss + quer, [up, up, up], [farbe.darkened(0.35), farbe.lightened(0.12), farbe.darkened(0.35)])


func _wedel(winkel: float, laenge: float, farbe: Color) -> void:
	var aussen := Vector3(cos(winkel), 0, sin(winkel))
	var quer := aussen.cross(Vector3.UP)
	var up := Vector3.UP
	var mitte := func(t: float) -> Vector3: return aussen * laenge * t + up * laenge * (t * 1.1 - t * t * 0.75)
	for i in 5:
		var t := 0.12 + i * 0.17
		var a: Vector3 = mitte.call(t)
		var b: Vector3 = mitte.call(t + 0.2)
		var w := laenge * 0.26 * (1.0 - t * 0.8)
		for s: float in [-1.0, 1.0]:
			_flaeche(a, b + quer * s * w, b, [up, up, up], [farbe.darkened(0.25), farbe.lightened(0.12), farbe])


func _blume(fuss: Vector3, hoehe: float, farbe: Color) -> void:
	var gruen := Color(0.30, 0.52, 0.20)
	var kopf := fuss + Vector3(fuss.x * 0.25, hoehe, fuss.z * 0.25)
	for q: Vector3 in [Vector3(0.012, 0, 0), Vector3(0, 0, 0.012)]:
		for s: float in [1.0, -1.0]:
			_flaeche(fuss - q * s, kopf, fuss + q * s, [Vector3.UP, Vector3.UP, Vector3.UP], [gruen, gruen, gruen])
	for i in 5:
		var w := i * TAU / 5.0
		var aussen := Vector3(cos(w), 0.25, sin(w)) * 0.11
		var quer := Vector3(-sin(w), 0, cos(w)) * 0.055
		for s: float in [1.0, -1.0]:
			_flaeche(kopf, kopf + aussen - quer * s, kopf + aussen + quer * s, [Vector3.UP, Vector3.UP, Vector3.UP], [farbe.darkened(0.15), farbe, farbe])
	var gelb := Color(0.98, 0.80, 0.25)
	for i in 5:
		var a := Vector3(cos(i * TAU / 5.0), 0.3, sin(i * TAU / 5.0)) * 0.034
		var b := Vector3(cos((i + 1) * TAU / 5.0), 0.3, sin((i + 1) * TAU / 5.0)) * 0.034
		_flaeche(kopf + a, kopf + b, kopf + Vector3.UP * 0.03, [Vector3.UP, Vector3.UP, Vector3.UP], [gelb, gelb, gelb])


## Stiel und Bluete als je eine Flaeche von beiden Seiten.
func _blume_fern(fuss: Vector3, hoehe: float, farbe: Color) -> void:
	var gruen := Color(0.30, 0.52, 0.20)
	var kopf := fuss + Vector3(fuss.x * 0.25, hoehe, fuss.z * 0.25)
	var up := [Vector3.UP, Vector3.UP, Vector3.UP]
	var bunt := farbe.darkened(0.05)
	for s: float in [1.0, -1.0]:
		var q := Vector3(0.010, 0, 0.007) * s
		_flaeche(fuss - q, kopf, fuss + q, up, [gruen, gruen, gruen])
		var ecke := func(k: int) -> Vector3: return kopf + Vector3(cos(k * TAU / 5.0 * s), 0.25, sin(k * TAU / 5.0 * s)) * 0.115 # Gleiche Flaeche wie die fuenf Blaetter.
		for k: int in [1, 2, 3]:
			_flaeche(ecke.call(0), ecke.call(k), ecke.call(k + 1), up, [bunt, bunt, bunt])


func _stein(mitte: Vector3, radius: float, saat: int) -> void:
	_kugel(mitte, radius, Color(0.62, 0.59, 0.54), saat)


func _kegel(unten: float, radius: float, hoehe: float, farbe: Color, saat: int) -> void:
	var teile := 12
	for i in teile:
		var rand := func(k: int) -> Vector3:
			var w := (k + saat * 0.37) * TAU / teile
			var r := radius * (1.0 if k % 2 == 0 else 0.8)
			return Vector3(cos(w) * r, unten - (0.1 if k % 2 == 0 else 0.0), sin(w) * r)
		var a: Vector3 = rand.call(i)
		var b: Vector3 = rand.call((i + 1) % teile)
		var s := Vector3.UP * (unten + hoehe)
		var na := Vector3(a.x, radius * 0.6, a.z)
		var nb := Vector3(b.x, radius * 0.6, b.z)
		_flaeche(a, b, s, [na, nb, na + nb], [farbe.darkened(0.18), farbe.darkened(0.18), farbe.lightened(0.10)])
		var m := Vector3.UP * (unten + 0.15)
		var u := Vector3.DOWN
		var dunkel := farbe.darkened(0.45)
		_flaeche(a, m, b, [u, u, u], [dunkel, dunkel, dunkel])


## Zwei Meter Hecke entlang X. Das Rauschen wiederholt sich, damit Teile nahtlos anschliessen.
func _heckenkoerper(farbe: Color) -> void:
	_rauschen.seed = 21
	var profil: Array[Vector2] = []
	for i in 17:
		var w := lerpf(-0.12, PI + 0.12, i / 16.0)
		# Abgerundetes Rechteck als Superellipse.
		var c := cos(w)
		var s := sin(w)
		var r := pow(pow(absf(c), 5.0) + pow(absf(s), 5.0), -0.2)
		profil.append(Vector2(c * r * 0.43, maxf(s * r, 0.0) * 1.16 + 0.0))
	var laengs := 20
	var p := func(i: int, k: int) -> Array:
		var x := -1.0 + 2.0 * i / laengs
		var q := profil[k]
		var w := x * PI
		var n := _rauschen.get_noise_3d(cos(w) * 1.5 + q.x * 1.5, sin(w) * 1.5, q.y * 4.0 + q.x * 3.0) * 1.3
		var aussen := Vector3(0, q.y - 0.55, q.x * 1.5).normalized()
		var ort := Vector3(x, q.y, q.x) + aussen * n * (0.15 if q.y > 0.05 else 0.04)
		var hell := farbe.darkened(clampf(0.42 - q.y * 0.42, 0.0, 0.45)).lightened(clampf(n * 0.22, 0.0, 0.12)).darkened(clampf(-n * 0.6, 0.0, 0.25))
		return [ort, aussen, hell]
	for i in laengs:
		for k in profil.size() - 1:
			var a: Array = p.call(i, k)
			var b: Array = p.call(i + 1, k)
			var c: Array = p.call(i + 1, k + 1)
			var d: Array = p.call(i, k + 1)
			_flaeche(a[0], c[0], b[0], [a[1], c[1], b[1]], [a[2], c[2], b[2]])
			_flaeche(a[0], d[0], c[0], [a[1], d[1], c[1]], [a[2], d[2], c[2]])
	for ende: int in [0, laengs]:
		var n := Vector3.LEFT if ende == 0 else Vector3.RIGHT
		var m := Vector3(n.x, 0.5, 0)
		var f := farbe.darkened(0.2)
		for k in profil.size() - 1:
			var a: Array = p.call(ende, k)
			var b: Array = p.call(ende, k + 1)
			if ende == 0:
				_flaeche(m, b[0], a[0], [n, n, n], [f, b[2], a[2]])
			else:
				_flaeche(m, a[0], b[0], [n, n, n], [f, a[2], b[2]])
