extends RefCounted
## Drei Achsen an einem Punkt, wie beim Bewegungswerkzeug von Godot: zeichnen, treffen und daran entlang ziehen. Dazu drei
## Ringe, an denen sich etwas um sie drehen laesst.
## Kennt weder Plugin noch Karte und laesst sich darum einzeln testen. "lage" ist die Lage der Karte in der Welt,
## "ort" der Punkt in ihren Koordinaten.

const RICHTUNGEN: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const NAMEN: Array[String] = ["X", "Y", "Z"]
const FARBEN: Array[Color] = [Color(0.96, 0.2, 0.32), Color(0.53, 0.84, 0.01), Color(0.16, 0.55, 0.96)]
const HELL := Color(1.0, 0.95, 0.4) ## Achse unter der Maus oder in der Hand.
const LAENGE := 85.0 ## Auf dem Schirm in Pixeln, egal wie weit die Kamera weg ist.
const ANFANG := 14.0 ## Bis hier gehoert die Maus dem Punkt selbst.
const KUERZESTE := 24.0 ## Zeigt eine Achse fast auf die Kamera, laesst sie sich nicht sinnvoll ziehen.


## Spitzen der Achsen auf dem Schirm, Vector2.INF fuer alle, die gerade nicht greifbar sind.
static func spitzen(kamera: Camera3D, lage: Transform3D, ort: Vector3, mit_hoehe: bool, skala := 1.0) -> PackedVector2Array:
	var aus := PackedVector2Array([Vector2.INF, Vector2.INF, Vector2.INF])
	var welt := lage * ort
	if kamera.is_position_behind(welt):
		return aus
	var mitte := kamera.unproject_position(welt)
	var je_meter := mitte.distance_to(kamera.unproject_position(welt + kamera.global_basis.x.normalized()))
	if je_meter < 0.0001:
		return aus
	for i in 3:
		if i == 1 and not mit_hoehe:
			continue
		var ende := welt + (lage.basis * RICHTUNGEN[i]).normalized() * LAENGE * skala / je_meter
		if kamera.is_position_behind(ende):
			continue
		var spitze := kamera.unproject_position(ende)
		if spitze.distance_to(mitte) >= KUERZESTE * skala:
			aus[i] = spitze
	return aus


## Nummer der Achse unter der Maus oder -1.
static func treffer(mitte: Vector2, enden: PackedVector2Array, maus: Vector2, skala := 1.0) -> int:
	var aus := -1
	var naechste := 9.0 * skala
	for i in enden.size():
		if enden[i] == Vector2.INF:
			continue
		var von := mitte + (enden[i] - mitte).normalized() * ANFANG * skala
		var ab := maus.distance_to(Geometry2D.get_closest_point_to_segment(maus, von, enden[i]))
		if ab < naechste:
			naechste = ab
			aus = i
	return aus


## Wie viele Meter der Karte die Stelle der Achse, die der Maus am naechsten liegt, vom Punkt weg ist. NAN, wenn die Kamera
## genau an der Achse entlangschaut.
static func weg(kamera: Camera3D, lage: Transform3D, ort: Vector3, achse: int, maus: Vector2) -> float:
	var um := lage.affine_inverse()
	var start := um * kamera.project_ray_origin(maus)
	var blick := (um.basis * kamera.project_ray_normal(maus)).normalized()
	var a := RICHTUNGEN[achse]
	var schraeg := a.dot(blick)
	var nenner := 1.0 - schraeg * schraeg
	if nenner < 0.0005:
		return NAN
	var ab := start - ort
	return (ab.dot(a) - ab.dot(blick) * schraeg) / nenner


static func zeichne(flaeche: Control, mitte: Vector2, enden: PackedVector2Array, aktiv: int, skala := 1.0) -> void:
	var schrift := flaeche.get_theme_default_font()
	for i in enden.size():
		if enden[i] == Vector2.INF:
			continue
		var hin := (enden[i] - mitte).normalized()
		var farbe := HELL if i == aktiv else FARBEN[i]
		var hals := enden[i] - hin * 15.0 * skala
		var von := mitte + hin * 8.0 * skala
		# Dunkel unterlegt, damit sie sich von Wiese und Wasser gleich gut abheben.
		flaeche.draw_line(von, hals, Color(0, 0, 0, 0.55), 6.0 * skala, true)
		flaeche.draw_line(von, hals, farbe, 3.0 * skala, true)
		var quer := hin.orthogonal() * 6.5 * skala
		flaeche.draw_colored_polygon(PackedVector2Array([enden[i], hals + quer, hals - quer]), farbe)
		var gross := int(13 * skala)
		var platz := enden[i] + hin * 11.0 * skala + Vector2(-gross * 0.32, gross * 0.36)
		flaeche.draw_string_outline(schrift, platz, NAMEN[i], HORIZONTAL_ALIGNMENT_LEFT, -1, gross, int(4 * skala), Color(0, 0, 0, 0.7))
		flaeche.draw_string(schrift, platz, NAMEN[i], HORIZONTAL_ALIGNMENT_LEFT, -1, gross, farbe)


#region Drehen

const ECKEN := 48 ## So viele Stuecke hat ein Ring.
const FLACHSTE := 0.12 ## Blickt die Kamera fast in der Ebene des Rings, laesst er sich nicht mehr greifen.


## Zwei Richtungen in der Ebene des Rings. Von der ersten zur zweiten dreht er sich nach vorn.
static func _ebene(achse: int) -> Array[Vector3]:
	return [RICHTUNGEN[(achse + 1) % 3], RICHTUNGEN[(achse + 2) % 3]]


## Je Achse der Ring auf dem Schirm, leer, wenn er gerade nicht greifbar ist.
static func ringe(kamera: Camera3D, lage: Transform3D, ort: Vector3, skala := 1.0) -> Array[PackedVector2Array]:
	var aus: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	var welt := lage * ort
	if kamera.is_position_behind(welt):
		return aus
	var je_meter := kamera.unproject_position(welt).distance_to(kamera.unproject_position(welt + kamera.global_basis.x.normalized()))
	if je_meter < 0.0001:
		return aus
	var weit := LAENGE * skala / je_meter
	var blick := (welt - kamera.global_position).normalized()
	for i in 3:
		if absf(blick.dot((lage.basis * RICHTUNGEN[i]).normalized())) < FLACHSTE:
			continue
		var e := _ebene(i)
		for k in ECKEN + 1:
			var w := TAU * k / ECKEN
			var p := welt + (lage.basis * (e[0] * cos(w) + e[1] * sin(w))).normalized() * weit
			if kamera.is_position_behind(p):
				aus[i].clear()
				break
			aus[i].append(kamera.unproject_position(p))
	return aus


## Nummer des Rings unter der Maus oder -1.
static func ring_treffer(kreise: Array[PackedVector2Array], maus: Vector2, skala := 1.0) -> int:
	var aus := -1
	var naechste := 10.0 * skala
	for i in kreise.size():
		for k in range(1, kreise[i].size()):
			var ab := maus.distance_to(Geometry2D.get_closest_point_to_segment(maus, kreise[i][k - 1], kreise[i][k]))
			if ab < naechste:
				naechste = ab
				aus = i
	return aus


## In welchem Winkel um die Achse die Maus auf der Ebene des Rings steht. NAN, wenn die Kamera daran entlangschaut.
static func winkel(kamera: Camera3D, lage: Transform3D, ort: Vector3, achse: int, maus: Vector2) -> float:
	var um := lage.affine_inverse()
	var blick := (um.basis * kamera.project_ray_normal(maus)).normalized()
	if absf(blick.dot(RICHTUNGEN[achse])) < FLACHSTE * 0.5:
		return NAN
	var p: Variant = Plane(RICHTUNGEN[achse], ort).intersects_ray(um * kamera.project_ray_origin(maus), blick)
	if p == null:
		return NAN
	var e := _ebene(achse)
	return atan2(((p as Vector3) - ort).dot(e[1]), ((p as Vector3) - ort).dot(e[0]))


static func zeichne_ringe(flaeche: Control, kreise: Array[PackedVector2Array], aktiv: int, skala := 1.0) -> void:
	var schrift := flaeche.get_theme_default_font()
	for i in kreise.size():
		if kreise[i].size() < 2:
			continue
		var farbe := HELL if i == aktiv else FARBEN[i]
		flaeche.draw_polyline(kreise[i], Color(0, 0, 0, 0.5), 6.5 * skala, true)
		flaeche.draw_polyline(kreise[i], farbe, 3.5 * skala, true)
		var gross := int(13 * skala)
		var platz := kreise[i][ECKEN / 8] + Vector2(6, -6) * skala
		flaeche.draw_string_outline(schrift, platz, NAMEN[i], HORIZONTAL_ALIGNMENT_LEFT, -1, gross, int(4 * skala), Color(0, 0, 0, 0.7))
		flaeche.draw_string(schrift, platz, NAMEN[i], HORIZONTAL_ALIGNMENT_LEFT, -1, gross, farbe)

#endregion
