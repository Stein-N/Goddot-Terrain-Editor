extends RefCounted
## Felsbrocken an Wasserfaellen. Sie verdecken die Luecken zwischen Klippe und Wasser. Form, Groesse und Lage sind
## je Wasserfall zufaellig, bleiben aber bei jedem Laden gleich.

const Vorlage := preload("terrain_vorlage.gd")
const FORMEN := 7

static var _formen: Array[ArrayMesh] = []


## Kantige Brocken mit etwa Radius 1: Zufaellige Ebenen schneiden sie zu, die Kanten sind leicht gebrochen.
static func formen() -> Array[ArrayMesh]:
	if _formen:
		return _formen
	var saat := 100
	while _formen.size() < FORMEN and saat < 2000:
		var zufall := RandomNumberGenerator.new()
		zufall.seed = saat
		saat += 1
		var ebenen: Array[Plane] = []
		# Damit kein Brocken ueber Radius 1 hinausschiesst.
		for achse: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
			ebenen.append(Plane((achse + Vector3(zufall.randfn(), zufall.randfn(), zufall.randfn()) * 0.12).normalized(), zufall.randf_range(0.86, 0.98)))
		# Erst ringsum grobe Seiten, dann ein paar zufaellige Bruchflaechen.
		var seiten := zufall.randi_range(5, 7)
		for i in seiten:
			var w := (i + zufall.randf_range(-0.25, 0.25)) * TAU / seiten
			var n := Vector3(cos(w), zufall.randf_range(-0.15, 0.40), sin(w)).normalized()
			ebenen.append(Plane(n, zufall.randf_range(0.66, 0.86)))
		for i in 7:
			var n := Vector3(zufall.randfn(), absf(zufall.randfn()) * (1.0 if i < 5 else -1.0), zufall.randfn()).normalized()
			ebenen.append(Plane(n, zufall.randf_range(0.70, 0.98)))
		var mesh := _schneide(ebenen)
		if mesh:
			_formen.append(mesh)
	return _formen


## null, wenn die Form nicht sauber geschlossen ist, weil zum Beispiel zwei Ecken fast aufeinander liegen.
static func _schneide(ebenen: Array[Plane]) -> ArrayMesh:
	const FASE := 0.13 ## So weit ruecken die Flaechen von ihren Kanten ab, dazwischen liegt eine runde Fase.
	var ecken: Array[Vector3] = []
	for p in Geometry3D.compute_convex_mesh_points(ebenen):
		if not ecken.any(func(e: Vector3) -> bool: return e.distance_squared_to(p) < 0.0004):
			ecken.append(p)
	for i in ecken.size():
		for k in i:
			if ecken[i].distance_to(ecken[k]) < 0.09:
				return null
	# Je Ebene ihr Vieleck, der Reihe nach um die Mitte.
	var flaechen: Array[Dictionary] = []
	for e in ebenen:
		var nummern: Array[int] = []
		var mitte := Vector3.ZERO
		for i in ecken.size():
			if absf(e.distance_to(ecken[i])) < 0.02:
				nummern.append(i)
				mitte += ecken[i]
		if nummern.size() < 3:
			continue
		mitte /= nummern.size()
		var u := (ecken[nummern[0]] - mitte).normalized()
		var v := e.normal.cross(u)
		nummern.sort_custom(func(i: int, k: int) -> bool:
			var a := ecken[i] - mitte
			var b := ecken[k] - mitte
			return atan2(a.dot(v), a.dot(u)) < atan2(b.dot(v), b.dot(u)))
		var innen := {}
		for i in nummern:
			innen[i] = ecken[i].lerp(mitte, FASE)
		flaechen.append({ n = e.normal, nummern = nummern, innen = innen, mitte = mitte })
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dreieck := func(orte: Array[Vector3], normalen: Array[Vector3]) -> void:
		var aussen := normalen[0] + normalen[1] + normalen[2]
		var folge := [0, 1, 2] if (orte[1] - orte[0]).cross(orte[2] - orte[0]).dot(aussen) < 0.0 else [0, 2, 1]
		for i: int in folge:
			st.set_normal(normalen[i])
			st.add_vertex(orte[i])
	var kanten := {} # Zwei Ecken -> die Flaechen daran.
	for nr in flaechen.size():
		var f := flaechen[nr]
		var zahl: int = f.nummern.size()
		for k in zahl:
			var i: int = f.nummern[k]
			var j: int = f.nummern[(k + 1) % zahl]
			dreieck.call([f.mitte, f.innen[i], f.innen[j]] as Array[Vector3], [f.n, f.n, f.n] as Array[Vector3])
			var kante := Vector2i(mini(i, j), maxi(i, j))
			if not kanten.has(kante):
				kanten[kante] = []
			kanten[kante].append(nr)
	if ecken.size() - kanten.size() + flaechen.size() != 2:
		return null
	for kante: Vector2i in kanten:
		if kanten[kante].size() != 2:
			return null
		var f := flaechen[kanten[kante][0]]
		var g := flaechen[kanten[kante][1]]
		dreieck.call([f.innen[kante.x], f.innen[kante.y], g.innen[kante.x]] as Array[Vector3], [f.n, f.n, g.n] as Array[Vector3])
		dreieck.call([g.innen[kante.x], f.innen[kante.y], g.innen[kante.y]] as Array[Vector3], [g.n, f.n, g.n] as Array[Vector3])
	# Die Ecken schliessen.
	for i in ecken.size():
		var dran := flaechen.filter(func(f: Dictionary) -> bool: return f.innen.has(i))
		if dran.size() < 3:
			continue
		var achse := ecken[i].normalized()
		var u := achse.cross(Vector3.UP if absf(achse.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := achse.cross(u)
		dran.sort_custom(func(f: Dictionary, g: Dictionary) -> bool:
			var a: Vector3 = f.innen[i] - ecken[i]
			var b: Vector3 = g.innen[i] - ecken[i]
			return atan2(a.dot(v), a.dot(u)) < atan2(b.dot(v), b.dot(u)))
		for k in range(1, dran.size() - 1):
			dreieck.call([dran[0].innen[i], dran[k].innen[i], dran[k + 1].innen[i]] as Array[Vector3], [dran[0].n, dran[k].n, dran[k + 1].n] as Array[Vector3])
	st.index()
	return Vorlage.mit_lods(st.commit())


## Stellt die Brocken fuer einen Wasserfall zusammen, siehe TerrainWelt._suche_faelle().
## Je Brocken: Form (Zahl), Lage (Transform3D), Radius und Ton (0 bis 1).
static func verteile(f: Dictionary, groesse: float, saat: int) -> Array[Dictionary]:
	var zufall := RandomNumberGenerator.new()
	zufall.seed = hash([snappedf(f.mitte.x, 0.5), snappedf(f.mitte.y, 0.5), saat])
	var aus: Array[Dictionary] = []
	var fall: float = f.oben - f.unten
	var halb: float = f.a.distance_to(f.b) * 0.5
	var vorn := Vector3(f.vorn.x, 0, f.vorn.y)
	var quer := Vector3(f.vorn.y, 0, -f.vorn.x)
	var ursprung := Vector3(f.mitte.x, 0, f.mitte.y)
	# Grosse Faelle bekommen grosse Brocken.
	var r := clampf(0.36 + fall * 0.035 + f.dick * 0.30, 0.42, 1.25) * groesse
	# "hoch" streckt ihn: Pfeiler an der Klippe sind schlank, Brocken am Fuss breit und flach.
	var setze := func(weg: float, seitlich: float, hoehe: float, radius: float, hoch: float) -> void:
		var masse := Vector3(zufall.randf_range(0.90, 1.25), hoch * zufall.randf_range(0.85, 1.2), zufall.randf_range(0.90, 1.25)) * radius
		var schief := 0.28 if hoch > 1.0 else 0.45
		var dreh := Basis.from_euler(Vector3(zufall.randf_range(-schief, schief), zufall.randf() * TAU, zufall.randf_range(-schief, schief)))
		aus.append({ form = zufall.randi(), radius = radius, ton = zufall.randf(),
			lage = Transform3D(dreh * Basis.from_scale(masse), ursprung + vorn * weg + quer * seitlich + Vector3.UP * hoehe) })
	for seite: float in [-1.0, 1.0]:
		# An der Kante: ein Brocken, der aus dem Wasser ragt, oft mit einem kleineren daneben.
		var gross := r * zufall.randf_range(0.9, 1.25)
		setze.call(zufall.randf_range(0.05, 0.35), seite * (halb + gross * zufall.randf_range(0.30, 0.55)), f.oben - gross * zufall.randf_range(0.45, 0.80), gross, 1.45)
		if zufall.randf() < 0.65:
			var klein := gross * zufall.randf_range(0.40, 0.65)
			setze.call(zufall.randf_range(-1.1, -0.5) * groesse, seite * (halb + klein * zufall.randf_range(0.5, 1.1)), f.oben - klein * zufall.randf_range(0.2, 0.5), klein, 0.9)
		# An der Klippe hinab, unregelmaessig gross und versetzt. Weiter unten darf auch mal einer fehlen.
		var y: float = f.oben - gross * 1.7
		while y > f.unten + r * 0.7:
			var hier := r * zufall.randf_range(0.60, 1.10)
			var tiefer: float = (f.oben - y) / fall
			if tiefer < 0.45 or zufall.randf() < 0.8:
				# Zwischen Klippe und Wasser, das nach unten immer weiter vorn faellt.
				var weg: float = lerpf(0.25, f.weit * 0.50, sqrt(tiefer)) + zufall.randf_range(-0.20, 0.20) * r
				setze.call(weg, seite * (halb + hier * zufall.randf_range(0.20, 0.70)), y, hier, zufall.randf_range(1.2, 1.9))
			y -= hier * zufall.randf_range(1.0, 1.7)
		# Am Fuss ein Haufen aus zwei bis vier Brocken.
		for i in zufall.randi_range(2, 4):
			var hier := r * ([1.15, 0.8, 0.55, 0.4][i] as float) * zufall.randf_range(0.85, 1.2)
			var weg: float = f.weit + [-0.35, 0.45, -0.9, 1.2][i] * r + zufall.randf_range(-0.2, 0.2)
			setze.call(maxf(weg, 0.35), seite * (halb + hier * zufall.randf_range(0.25, 0.7) + (0.5 * r if i == 3 else 0.0)), f.unten + hier * zufall.randf_range(-0.10, 0.25), hier, zufall.randf_range(0.7, 1.25))
	# Ab und zu liegt einer vor dem Wasserfall im Becken.
	if zufall.randf() < 0.45 and halb > 1.2:
		var hier := r * zufall.randf_range(0.35, 0.6)
		setze.call(f.weit + zufall.randf_range(1.0, 2.0), zufall.randf_range(0.5, 0.95) * halb * (1.0 if zufall.randf() < 0.5 else -1.0), f.unten - hier * 0.15, hier, 0.8)
	return aus
