extends RefCounted
## Macht aus den einzelnen Gliedern einer Hecke, eines Zauns oder einer Mauer eine durchgehende Reihe. Wo sich zwei
## Enden treffen, teilen sie sich Richtung und Querschnitt, dazwischen wird das Modell entlang der Kurve gebogen.

const Vorlage := preload("terrain_vorlage.gd")
const TREFFER := 0.35 ## So nah liegen zwei Enden beieinander, die zusammengehoeren.
const ECKE := deg_to_rad(30.0) ## Ein einzelner Knick darueber bleibt eine Ecke und wird auf Gehrung geschnitten.
const MEISTE_ECKEN := 40000 ## Groessere Modelle bleiben gerade, das Biegen dauerte zu lange.

## Ein Glied: von a nach b, mit Richtung (ta, tb), Gehrung (ka, kb) und Oben (oa, ob) an beiden Enden.
class Glied:
	var a: Vector3
	var b: Vector3
	var ta: Vector2
	var tb: Vector2
	var ka := 0.0
	var kb := 0.0
	var oa := Vector3.UP
	var ob := Vector3.UP
	var senkrecht := false
	var rund_a := false ## Endet die Reihe hier frei und soll sich runden?
	var rund_b := false

	func werte() -> Array:
		return [a, b, ta, tb, ka, kb, oa, ob, senkrecht]

	## Wie stark es sich insgesamt zur Seite biegt.
	func kruemmung() -> float:
		return absf(ta.angle_to(tb))


## Sucht zu allen Gliedern einer Liste (siehe TerrainDaten.SCHRITT) die Nachbarn. Liefert { Stelle in der Liste: Glied } fuer
## alle, die nicht einfach gerade weitergehen. "auflage" nennt zu einem Ort die Hoehe.
## Mit "alle" sind auch die geraden dabei. Freie Enden runden sich, wenn sie in X und Z naeher als "rund_bis" an der Mitte
## der Karte liegen. Am Kartenrand geht die Reihe vielleicht nebenan weiter.
static func verbinde(liste: PackedFloat32Array, senkrecht: bool, auflage: Callable, alle := false, rund_bis := 0.0) -> Dictionary:
	# Je Glied zwei Enden: 2 * nr ist der Anfang, 2 * nr + 1 das Ende.
	var orte := PackedVector2Array()
	var aussen := PackedVector2Array()
	var faecher := {}
	for i in range(0, liste.size(), TerrainDaten.SCHRITT):
		var ort := Vector2(liste[i], liste[i + 1])
		var weg := Vector2.from_angle(liste[i + 2])
		for seite: float in [-1.0, 1.0]:
			orte.append(ort + weg * liste[i + 4] * 0.5 * seite)
			aussen.append(weg * seite)
			var fach := Vector2i((orte[-1] / TREFFER).floor())
			if not faecher.has(fach):
				faecher[fach] = PackedInt32Array()
			faecher[fach].append(orte.size() - 1)
	# Der beste Partner ist nah und geht moeglichst geradeaus weiter. Er muss es gegenseitig sein.
	var bester := PackedInt32Array()
	for e in orte.size():
		var fach := Vector2i((orte[e] / TREFFER).floor())
		var gewaehlt := -1
		var note := INF
		for z in [-1, 0, 1]:
			for x in [-1, 0, 1]:
				for k: int in faecher.get(fach + Vector2i(x, z), PackedInt32Array()):
					var weit := orte[e].distance_to(orte[k])
					var knick := absf(aussen[e].angle_to(-aussen[k]))
					if k / 2 != e / 2 and weit <= TREFFER and knick < deg_to_rad(130.0) and weit * 4.0 + knick < note:
						note = weit * 4.0 + knick
						gewaehlt = k
		bester.append(gewaehlt)
	var partner := PackedInt32Array()
	var knicke := PackedFloat32Array() # Mit Vorzeichen, in Laufrichtung des Glieds.
	for e in orte.size():
		var k := bester[e]
		partner.append(k if k >= 0 and bester[k] == e else -1)
		knicke.append(0.0 if partner[e] < 0 else aussen[k].angle_to(-aussen[e]) if e % 2 == 0 else aussen[e].angle_to(-aussen[k]))
	var aus := {}
	for nr in orte.size() / 2:
		var a := 2 * nr
		var b := a + 1
		var rund := [a, b].map(func(e: int) -> bool: return partner[e] < 0 and maxf(absf(orte[e].x), absf(orte[e].y)) < rund_bis)
		if partner[a] < 0 and partner[b] < 0 and not alle and not rund.has(true):
			continue
		var g := Glied.new()
		var ort_a := orte[a] if partner[a] < 0 else (orte[a] + orte[partner[a]]) * 0.5
		var ort_b := orte[b] if partner[b] < 0 else (orte[b] + orte[partner[b]]) * 0.5
		var d := aussen[b]
		var lang := maxf(ort_a.distance_to(ort_b), 0.01)
		g.senkrecht = senkrecht
		g.rund_a = rund[0]
		g.rund_b = rund[1]
		g.a = Vector3(ort_a.x, auflage.call(ort_a), ort_a.y)
		g.b = Vector3(ort_b.x, auflage.call(ort_b), ort_b.y)
		var oben := Vector3.UP if senkrecht else _oben(d, (g.b.y - g.a.y) / lang)
		g.ta = d
		g.tb = d
		g.oa = oben
		g.ob = oben
		var weich := [false, false]
		for e: int in [a, b]:
			var p := partner[e]
			if p < 0:
				continue
			var gemeinsam := d.rotated(knicke[e] * (-0.5 if e == a else 0.5))
			# Biegen sich auch die Nachbarn, ist es eine Kurve. Steht der Knick allein, ist es eine Ecke.
			var ringsum := maxf(absf(knicke[e ^ 1]), absf(knicke[p ^ 1]))
			if absf(knicke[e]) > ECKE and ringsum < absf(knicke[e]) * 0.35:
				var k := clampf(tan(knicke[e] * 0.5), -1.5, 1.5) * (1.0 if e == b else -1.0)
				if e == a: g.ka = k
				else: g.kb = k
			else:
				weich[e % 2] = true
				if e == a: g.ta = gemeinsam
				else: g.tb = gemeinsam
			# Am Hang neigen sich beide Enden gleich.
			if not senkrecht:
				var q := p / 2 * 2
				var drueben := _oben(aussen[q + 1], (auflage.call(orte[q + 1]) - auflage.call(orte[q])) / maxf(orte[q].distance_to(orte[q + 1]), 0.01))
				if e == a: g.oa = (oben + drueben).normalized()
				else: g.ob = (oben + drueben).normalized()
		# Ein freies Ende laeuft im Bogen aus.
		if weich[0] and partner[b] < 0:
			g.tb = d.rotated(clampf(g.ta.angle_to(d), -0.45, 0.45))
		if weich[1] and partner[a] < 0:
			g.ta = d.rotated(-clampf(d.angle_to(g.tb), -0.45, 0.45))
		var verschoben := maxf(ort_a.distance_to(orte[a]), ort_b.distance_to(orte[b])) > 0.01
		var neigung := maxf(g.oa.distance_to(oben), g.ob.distance_to(oben))
		if alle or rund.has(true) or verschoben or neigung > 0.02 or absf(g.ka) + absf(g.kb) > 0.01 or absf(g.ta.angle_to(d)) + absf(d.angle_to(g.tb)) > 0.01:
			aus[nr * TerrainDaten.SCHRITT] = g
	return aus


static func _oben(richtung: Vector2, steigung: float) -> Vector3:
	return Vector3(-richtung.x * steigung, 1.0, -richtung.y * steigung).normalized()


## Lage, Seite und Oben an n + 1 Stellen des Glieds zwischen den Anteilen von und bis.
## Die Gehrung steckt in der Seite. Vier Werte je Stelle: Ort, Seite, Oben, Laufrichtung.
static func rahmen(g: Glied, von: float, bis: float, n: int) -> PackedVector3Array:
	var aus := PackedVector3Array()
	var a := Vector2(g.a.x, g.a.z)
	var b := Vector2(g.b.x, g.b.z)
	var lang := a.distance_to(b)
	var steigung := (g.b.y - g.a.y) / maxf(lang, 0.01)
	# Mit dieser Laenge wird aus einem gleichmaessigen Bogen ein Kreis.
	var zug := lang * (1.0 + pow(g.ta.angle_to(g.tb), 2.0) / 16.0)
	for i in n + 1:
		var t := lerpf(von, bis, i / float(n))
		var t2 := t * t
		var t3 := t2 * t
		var ort := a * (2.0 * t3 - 3.0 * t2 + 1.0) + g.ta * zug * (t3 - 2.0 * t2 + t) + b * (3.0 * t2 - 2.0 * t3) + g.tb * zug * (t3 - t2)
		var weg := (a * (6.0 * t2 - 6.0 * t) + g.ta * zug * (3.0 * t2 - 4.0 * t + 1.0) + b * (6.0 * t - 6.0 * t2) + g.tb * zug * (3.0 * t2 - 2.0 * t)).normalized()
		var vorn := Vector3(weg.x, 0, weg.y)
		var seite := Vector3.UP.cross(vorn)
		var oben := Vector3.UP
		if not g.senkrecht:
			oben = _oben(weg, steigung)
			oben = (g.oa.lerp(oben, t * 2.0) if t < 0.5 else oben.lerp(g.ob, t * 2.0 - 1.0)).normalized()
		var gehrung := g.ka * (1.0 - t * 2.0) if t < 0.5 else g.kb * (t * 2.0 - 1.0)
		var laufend := (vorn + Vector3.UP * steigung if g.senkrecht else seite.cross(oben)).normalized()
		aus.append(Vector3(ort.x, lerpf(g.a.y, g.b.y, t), ort.y))
		aus.append(seite + vorn * gehrung)
		aus.append(oben)
		aus.append(laufend)
	return aus


## Dasselbe fuer ein rundes Ende: n + 1 Stellen im Halbkreis um den Ort beim Anteil t. "tief" ist, wie weit es in Laufrichtung
## hinausreicht, "radius" die halbe Breite des Modells. Dazu gehoert biege() mit "halb".
static func kappe(g: Glied, t: float, am_ende: bool, tief: float, radius: float, n: int) -> PackedVector3Array:
	var hier := rahmen(g, t, t, 1)
	var hinaus := 1.0 if am_ende else -1.0
	var seite := hier[1] * hinaus
	var vorn := hier[3] * hinaus * tief / radius
	var aus := PackedVector3Array()
	for i in n + 1:
		var w := PI * i / n
		aus.append(hier[0])
		aus.append(seite * cos(w) + vorn * sin(w))
		aus.append(hier[2])
		aus.append((vorn * cos(w) - seite * sin(w)).normalized())
	return aus


## Wie weit die Kurve hoechstens neben der geraden Verbindung ihrer Enden liegt, in Metern.
static func woelbung(stellen: PackedVector3Array) -> float:
	var weit := 0.0
	var letzte := stellen.size() - 4
	for i in range(4, letzte, 4):
		weit = maxf(weit, stellen[i].distance_to(Geometry3D.get_closest_point_to_segment(stellen[i], stellen[0], stellen[letzte])))
	return weit


## Ein Modell, fertig zum Biegen: in Laufrichtung fein unterteilt und in Koordinaten entlang der Reihe.
class Form:
	var stuecke := 4
	var radius := 0.05 ## Halbe Breite quer zur Reihe.
	var flaechen: Array[Dictionary] = [] ## { mesh, flaeche, felder, laengs, stelle, quer, hoch, normalen (laengs, hoch, quer), tangenten, lods }


## Liefert null, wenn sich das Modell nicht biegen laesst.
static func bereite_vor(vorlage: Vorlage, entlang_x: bool) -> Form:
	var form := Form.new()
	var achse := 0 if entlang_x else 2
	var von := vorlage.masse.position[achse]
	var lang := maxf(vorlage.masse.size[achse], 0.1)
	form.stuecke = clampi(ceili(lang / 0.25), 4, 10)
	var zahl := 0
	for m in vorlage.meshes.size():
		var mesh := vorlage.meshes[m]
		for f in mesh.get_surface_count():
			if mesh is ArrayMesh and mesh.surface_get_primitive_type(f) != Mesh.PRIMITIVE_TRIANGLES:
				return null
			var felder := mesh.surface_get_arrays(f)
			for was in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_INDEX):
				if felder[was] != null:
					return null # Knochen und eigene Werte lassen sich nicht sinnvoll unterteilen.
			var lage := vorlage.mesh_lagen[m]
			_unterteile(felder, lage, achse, von, lang, form.stuecke)
			if lage.basis.determinant() < 0.0: # Gespiegelte Teile zeigten sonst ihre Rueckseite.
				var ecken: PackedInt32Array = felder[Mesh.ARRAY_INDEX]
				for i in range(0, ecken.size(), 3):
					var e := ecken[i]
					ecken[i] = ecken[i + 1]
					ecken[i + 1] = e
				felder[Mesh.ARRAY_INDEX] = ecken
			var orte: PackedVector3Array = lage * (felder[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			zahl += orte.size()
			if zahl > MEISTE_ECKEN:
				return null
			var stelle := PackedInt32Array()
			var anteil := PackedFloat32Array()
			var quer := PackedFloat32Array()
			var hoch := PackedFloat32Array()
			for p in orte:
				var u := clampf((p[achse] - von) / lang, 0.0, 1.0) * form.stuecke
				var k := mini(int(u), form.stuecke - 1)
				stelle.append(k)
				anteil.append(u - k)
				quer.append(-p.z if entlang_x else p.x)
				form.radius = maxf(form.radius, absf(quer[-1]))
				hoch.append(p.y)
			var drehen := lage.basis.inverse().transposed()
			var teil := { mesh = m, flaeche = f, felder = felder, stelle = stelle, anteil = anteil, quer = quer, hoch = hoch, normalen = PackedVector3Array(), tangenten = PackedVector3Array() }
			if felder[Mesh.ARRAY_NORMAL] != null:
				for v: Vector3 in felder[Mesh.ARRAY_NORMAL]:
					teil.normalen.append(_entlang((drehen * v).normalized(), entlang_x))
			if felder[Mesh.ARRAY_TANGENT] != null:
				var t: PackedFloat32Array = felder[Mesh.ARRAY_TANGENT]
				for i in range(0, t.size(), 4):
					teil.tangenten.append(_entlang((lage.basis * Vector3(t[i], t[i + 1], t[i + 2])).normalized(), entlang_x))
			# Neue Punkte kommen beim Unterteilen hinten dazu, die Nummern der LOD-Stufen gelten also weiter.
			teil.lods = {}
			var stufen := Vorlage.lod_stufen(mesh, f)
			for abweichung: float in stufen:
				var stufe: PackedInt32Array = stufen[abweichung]
				if lage.basis.determinant() < 0.0:
					stufe.reverse()
				var groesse := lage.basis.get_scale().abs()
				teil.lods[abweichung * groesse[groesse.max_axis_index()]] = stufe
			form.flaechen.append(teil)
	return form


static func _entlang(v: Vector3, entlang_x: bool) -> Vector3:
	return Vector3(v.x, v.y, -v.z) if entlang_x else Vector3(v.z, v.y, v.x)


## Schneidet alle Dreiecke an den Grenzen der Stuecke durch, sonst blieben lange Bretter in der Kurve gerade.
static func _unterteile(felder: Array, lage: Transform3D, achse: int, von: float, lang: float, stuecke: int) -> void:
	var orte: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
	var weit := PackedFloat32Array()
	for p in lage * orte:
		weit.append(p[achse])
	var ecken := PackedInt32Array()
	if felder[Mesh.ARRAY_INDEX] != null:
		ecken = felder[Mesh.ARRAY_INDEX]
	else:
		ecken = PackedInt32Array(range(orte.size()))
	for k in range(1, stuecke):
		var schnitt := von + lang * k / stuecke
		var neu := PackedInt32Array()
		var schon := {}
		for i in range(0, ecken.size(), 3):
			var e := [ecken[i], ecken[i + 1], ecken[i + 2]]
			var lagen := e.map(func(j: int) -> int: return 0 if absf(weit[j] - schnitt) < 0.002 else signi(1 if weit[j] > schnitt else -1))
			if not (lagen.has(1) and lagen.has(-1)):
				neu.append_array(PackedInt32Array(e))
				continue
			# So drehen, dass vorn die Ecke steht, die allein auf ihrer Seite liegt. Oder die genau auf dem Schnitt.
			var allein := 0
			for j in 3:
				if lagen.has(0):
					if lagen[j] == 0: allein = j
				elif lagen[j] != lagen[(j + 1) % 3] and lagen[j] != lagen[(j + 2) % 3]:
					allein = j
			var p: int = e[allein]
			var q: int = e[(allein + 1) % 3]
			var r: int = e[(allein + 2) % 3]
			if lagen.has(0):
				var m := _teile_kante(felder, weit, q, r, schnitt, schon)
				neu.append_array(PackedInt32Array([p, q, m, p, m, r]))
			else:
				var pq := _teile_kante(felder, weit, p, q, schnitt, schon)
				var pr := _teile_kante(felder, weit, p, r, schnitt, schon)
				neu.append_array(PackedInt32Array([p, pq, pr, pq, q, r, pq, r, pr]))
		ecken = neu
	felder[Mesh.ARRAY_INDEX] = ecken


static func _teile_kante(felder: Array, weit: PackedFloat32Array, a: int, b: int, schnitt: float, schon: Dictionary) -> int:
	var schluessel := Vector2i(mini(a, b), maxi(a, b))
	if schon.has(schluessel):
		return schon[schluessel]
	var t := (schnitt - weit[a]) / (weit[b] - weit[a])
	for was in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if felder[was] != null:
			var feld: Variant = felder[was]
			feld.append(feld[a].lerp(feld[b], t))
			felder[was] = feld
	if felder[Mesh.ARRAY_TANGENT] != null:
		var tangenten: PackedFloat32Array = felder[Mesh.ARRAY_TANGENT]
		for k in 3:
			tangenten.append(lerpf(tangenten[a * 4 + k], tangenten[b * 4 + k], t))
		tangenten.append(tangenten[a * 4 + 3])
		felder[Mesh.ARRAY_TANGENT] = tangenten
	weit.append(schnitt)
	schon[schluessel] = weit.size() - 1
	return weit.size() - 1


## Biegt eine Flaeche entlang der Stellen aus rahmen(). Liefert Punkte, Normalen und Tangenten. "halb" nimmt nur die eine
## Haelfte des Modells, die andere faellt auf der Mittellinie zusammen.
static func biege(teil: Dictionary, stellen: PackedVector3Array, halb := false) -> Array:
	var stelle: PackedInt32Array = teil.stelle
	var anteil: PackedFloat32Array = teil.anteil
	var quer: PackedFloat32Array = teil.quer
	var hoch: PackedFloat32Array = teil.hoch
	if halb:
		quer = quer.duplicate()
		for i in quer.size():
			quer[i] = maxf(quer[i], 0.0)
	var punkte := PackedVector3Array()
	punkte.resize(stelle.size())
	for i in stelle.size():
		var k := stelle[i] * 4
		var t := anteil[i]
		var von := stellen[k] + stellen[k + 1] * quer[i] + stellen[k + 2] * hoch[i]
		punkte[i] = von + (stellen[k + 4] + stellen[k + 5] * quer[i] + stellen[k + 6] * hoch[i] - von) * t
	var richtungen := []
	for was: PackedVector3Array in [teil.normalen, teil.tangenten]:
		var gedreht := PackedVector3Array()
		gedreht.resize(was.size())
		for i in was.size():
			var k := stelle[i] * 4
			var v := was[i]
			var von := stellen[k + 3] * v.x + stellen[k + 2] * v.y + stellen[k + 1] * v.z
			gedreht[i] = von.lerp(stellen[k + 7] * v.x + stellen[k + 6] * v.y + stellen[k + 5] * v.z, anteil[i]).normalized()
		richtungen.append(gedreht)
	return [punkte, richtungen[0], richtungen[1]]
