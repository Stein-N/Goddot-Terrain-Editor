extends RefCounted
## Rechnet fuer den Pinsel "Ufer glaetten" aus, wo die Uferlinie weich verliefe.
##
## Wasser zaehlt 1, Land -1. Ueber die Umgebung gemittelt liegt die Null dort, wo Ecken und Kerben rund geworden sind, an
## geraden Ufern bleibt sie, wo sie war. Aus dem Mittelwert folgt auch der Abstand zu dieser Linie.
## Alles gilt fuer die Karte zu Beginn des Strichs, darum aendert mehrmaliges Darueberfahren nichts mehr.

const Daten := preload("terrain_daten.gd")
const HOECHSTENS := 2.5 ## So weit reicht das Mitteln bei grossen Pinseln, in Metern (eine Standardabweichung).
const KACHEL := 32
const STUFE := 0.7 ## Gewaesser mit groesserem Hoehenunterschied gehoeren nicht zusammen.
const UFER := 0.2 ## Wie im Pinsel: so hoch liegt das Ufer ueber dem Spiegel.

var _n := 0
var _h: PackedFloat32Array
var _w: PackedFloat32Array
var _weich := 1.0
var _abstaende := {} ## Kachel -> Abstand zum Ufer je Punkt, im Wasser positiv.
var _ziele := {}
var _kerne := {} ## Weite in Zentimetern -> [Schritte x, Schritte z, Gewichte], von innen nach aussen.


func _init(daten: TerrainDaten, hoehen: PackedFloat32Array, wasser: PackedFloat32Array, radius: float) -> void:
	_n = daten.punkte()
	_h = hoehen
	_w = wasser
	_weich = clampf(radius * 0.4, 0.6, HOECHSTENS)


## Fuer einen Punkt { alt, neu, spiegel, quelle }: Abstand zum bisherigen und zum weichen Ufer in Metern (im Wasser positiv),
## Hoehe des Wassers dort und die Nummer des naechsten nassen Punkts. Leer, wenn kein Ufer in der Naehe ist.
func ziel(i: int) -> Dictionary:
	if not _ziele.has(i):
		_ziele[i] = _rechne(i)
	return _ziele[i]


func _rechne(i: int) -> Dictionary:
	var grob := _abstand(i % _n, i / _n)
	if absf(grob) > _weich * 2.5:
		return {}
	# Schmale Baeche weniger weit mitteln, sonst trocknen sie aus.
	var weite := minf(_weich, maxf(_halbe_breite(i, grob) * 0.8, 0.4))
	var neu := _mittle(i, weite)
	if neu.is_empty():
		return {}
	# Weiter vom Ufer weg genuegt es ungenauer. Dort soll sich auch nichts mehr verschieben.
	var weite_alt := maxf(0.4, absf(grob) * 0.55)
	var alt := _mittle(i, weite_alt) if weite_alt < weite else neu
	return { alt = alt.weg if alt else grob, neu = neu.weg, spiegel = neu.spiegel, quelle = neu.quelle }


## Halbe Breite des Gewaessers an dieser Stelle. Im Wasser geht es dafuer Schritt fuer Schritt zur Mitte. An Land zaehlt das
## breiteste Wasser in der Naehe.
func _halbe_breite(i: int, grob: float) -> float:
	var x := i % _n
	var z := i / _n
	if grob <= 0.0:
		var aus := 0.0
		for ring: float in [0.6, 1.2]:
			for k in 8:
				var ab := Vector2.from_angle(k * TAU / 8.0) * ring * _weich / Daten.ZELLE
				aus = maxf(aus, _abstand(x + roundi(ab.x), z + roundi(ab.y)))
		return aus
	while grob * 0.8 < _weich:
		var bester := Vector2i.ZERO
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var dort := _abstand(x + dx, z + dz)
				if dort > grob + 0.01:
					grob = dort
					bester = Vector2i(dx, dz)
		if bester == Vector2i.ZERO:
			break
		x = clampi(x + bester.x, 0, _n - 1)
		z = clampi(z + bester.y, 0, _n - 1)
	return grob


## Mittelt rund um einen Punkt und schliesst daraus auf den Abstand zum Ufer.
func _mittle(i: int, weite: float) -> Dictionary:
	var kern := _kern(weite)
	var xe: PackedInt32Array = kern[0]
	var ze: PackedInt32Array = kern[1]
	var gewichte: PackedFloat32Array = kern[2]
	var x := i % _n
	var z := i / _n
	var summe := 0.0
	var gesamt := 0.0
	var spiegel := 0.0
	var nass := 0.0
	var quelle := -1
	for k in xe.size():
		# Am Kartenrand geht es so weiter, wie es dort aussieht.
		var ort := clampi(z + ze[k], 0, _n - 1) * _n + clampi(x + xe[k], 0, _n - 1)
		var g := gewichte[k]
		gesamt += g
		var w := _w[ort]
		if w > _h[ort] - UFER and w > Daten.KEIN_WASSER:
			if quelle < 0:
				quelle = ort
			if absf(w - _w[quelle]) < STUFE + weite * 0.5:
				summe += g * minf((w - _h[ort]) / UFER, 1.0)
				spiegel += w * g
				nass += g
				continue
		summe -= g
	if quelle < 0:
		return {}
	# Die Boeschung selbst verwischt das Ufer auch ein wenig.
	return { weg = _umkehr(summe / gesamt) * sqrt(2.0 * (weite * weite + 0.027)), spiegel = spiegel / nass, quelle = quelle }


## Umkehrung der Fehlerfunktion, nach Winitzki.
static func _umkehr(u: float) -> float:
	u = clampf(u, -0.999, 0.999)
	var l := log(1.0 - u * u)
	var a := 4.3307 + l * 0.5
	return signf(u) * sqrt(sqrt(a * a - l / 0.147) - a)


func _kern(weite: float) -> Array:
	var schluessel := roundi(weite * 100.0)
	if not _kerne.has(schluessel):
		var liste := []
		var r := ceili(weite * 2.5 / Daten.ZELLE)
		for z in range(-r, r + 1):
			for x in range(-r, r + 1):
				var q := (x * x + z * z) * Daten.ZELLE * Daten.ZELLE
				if q <= r * r * Daten.ZELLE * Daten.ZELLE:
					liste.append([q, x, z])
		liste.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var kern := [PackedInt32Array(), PackedInt32Array(), PackedFloat32Array()]
		for e: Array in liste:
			kern[0].append(e[1])
			kern[1].append(e[2])
			kern[2].append(exp(-e[0] / (2.0 * weite * weite)))
		_kerne[schluessel] = kern
	return _kerne[schluessel]


func _abstand(x: int, z: int) -> float:
	x = clampi(x, 0, _n - 1)
	z = clampi(z, 0, _n - 1)
	var kachel := Vector2i(x / KACHEL, z / KACHEL)
	if not _abstaende.has(kachel):
		_abstaende[kachel] = _miss_kachel(kachel)
	return _abstaende[kachel][(z % KACHEL) * KACHEL + x % KACHEL]


## Ungefaehrer Abstand zum Ufer, im Wasser positiv.
func _miss_kachel(kachel: Vector2i) -> PackedFloat32Array:
	const GERADE := Daten.ZELLE
	const SCHRAEG := Daten.ZELLE * 1.4142
	var rand := ceili(HOECHSTENS * 2.5 / Daten.ZELLE) + 1
	var b := KACHEL + 2 * rand
	var ecke := kachel * KACHEL - Vector2i.ONE * rand
	var nass := PackedByteArray()
	for z in b:
		for x in b:
			var i := clampi(ecke.y + z, 0, _n - 1) * _n + clampi(ecke.x + x, 0, _n - 1)
			nass.append(int(_w[i] > _h[i]))
	var weg := PackedFloat32Array()
	if nass.count(nass[0]) == nass.size(): # Weit und breit kein Ufer.
		weg.resize(KACHEL * KACHEL)
		weg.fill(1000.0 if nass[0] else -1000.0)
		return weg
	weg.resize(b * b)
	weg.fill(1000.0)
	# Hin und zurueck ueber das Raster. Zwischen einem nassen und einem trockenen Punkt liegt das Ufer in der Mitte.
	for richtung: int in [1, -1]:
		for k_ in b * b:
			var k := k_ if richtung == 1 else b * b - 1 - k_
			var x := k % b
			var z := k / b
			for schritt: Vector3 in [Vector3(-1, 0, GERADE), Vector3(0, -1, GERADE), Vector3(-1, -1, SCHRAEG), Vector3(1, -1, SCHRAEG)]:
				var nx := x + int(schritt.x) * richtung
				var nz := z + int(schritt.y) * richtung
				if nx < 0 or nz < 0 or nx >= b or nz >= b:
					continue
				var m := nz * b + nx
				if nass[m] != nass[k]:
					weg[k] = minf(weg[k], schritt.z * 0.5)
					weg[m] = minf(weg[m], schritt.z * 0.5)
				else:
					weg[k] = minf(weg[k], weg[m] + schritt.z)
	var aus := PackedFloat32Array()
	for z in KACHEL:
		for x in KACHEL:
			var k := (z + rand) * b + x + rand
			aus.append(weg[k] if nass[k] else -weg[k])
	return aus
