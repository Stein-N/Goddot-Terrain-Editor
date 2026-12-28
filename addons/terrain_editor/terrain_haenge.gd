@tool
extends RefCounted
## Findet die Abhaenge einer Karte: zusammenhaengende Flaechen, die als Fels zu sehen sind, weil der Boden steil ist oder
## Fels darauf gemalt wurde. Jeder Abhang besteht ganz aus einer Textur.

const Daten := preload("terrain_daten.gd")
const SAUM := 5 ## So viele Punkte ringsum gehoeren noch dazu. Dort franst der Fels in den Boden aus.
const SPRUNG := 2 ## Ueber so viele Punkte hinweg haengt ein Abhang noch zusammen.
const KLEINSTE := 12 ## Weniger Punkte sind kein Abhang, sondern ein Absatz.
const KLIPPE := 1.9 ## Ab dieser Steigung auf nur einer Seite zeigt sich ebenfalls Fels.
const FELS_AB := 128 ## So viel gemalter Fels, bis 255, zaehlt als Felsflaeche.

## Je Rasterpunkt die Nummer seines Abhangs, ab 1. 0 gehoert zu keinem.
var nummern := PackedInt32Array()
## Die Abhaenge, der groesste zuerst: { stelle, punkte, bereich, mitte, tief, hoch, art, gemischt }. "stelle" ist ein Ort, der
## sicher darauf liegt. "art" ist die Nummer der
## Hangtextur oder -1 fuer den Standard, "gemischt" heisst, dass aeltere Karten hier mehrere hatten.
var liste: Array[Dictionary] = []

var _n := 0


## "winkel" ist die Neigung in Grad, ab der Fels erscheint, siehe TerrainAussehen.fels_ab_winkel.
func _init(d: TerrainDaten, winkel := 45.0) -> void:
	_n = d.punkte()
	nummern.resize(_n * _n)
	var kern := steile(d.hoehen, _n, d.alles(), winkel)
	for i in kern.size():
		if kern[i] == 0 and d.boden_a[i * 4 + 2] >= FELS_AB:
			kern[i] = 1
	var funde: Array[PackedInt32Array] = []
	var schon := PackedByteArray()
	schon.resize(kern.size())
	var start := kern.find(1)
	while start >= 0:
		if schon[start] == 0:
			var fund := _sammle(kern, schon, start)
			if fund.size() >= KLEINSTE:
				funde.append(fund)
		start = kern.find(1, start + 1)
	funde.sort_custom(func(a: PackedInt32Array, b: PackedInt32Array) -> bool: return a.size() > b.size())
	for fund in funde:
		_beschreibe(d, fund)
	_saeume(funde)


## Je Punkt des Bereichs 1, wo der Boden so steil ist, dass sich dort Fels zeigt.
static func steile(hoehen: PackedFloat32Array, n: int, r: Rect2i, winkel: float) -> PackedByteArray:
	var aus := PackedByteArray()
	aus.resize(r.get_area())
	if winkel >= 90.0:
		return aus
	# Verglichen wird das Quadrat der Hoehenunterschiede, das spart Wurzel und Teilung an jedem Punkt.
	var mitte_ab := pow(tan(deg_to_rad(winkel - 1.5)) * 2.0 * Daten.ZELLE, 2.0)
	var seite_ab := pow(KLIPPE * Daten.ZELLE, 2.0)
	var k := 0
	for z in range(r.position.y, r.end.y):
		var oben := -n if z > 0 else 0
		var unten := n if z < n - 1 else 0
		for x in range(r.position.x, r.end.x):
			var i := z * n + x
			var h := hoehen[i]
			var l := h - hoehen[i - 1] if x > 0 else 0.0
			var re := hoehen[i + 1] - h if x < n - 1 else 0.0
			var o := h - hoehen[i + oben]
			var u := hoehen[i + unten] - h
			var dx := l + re
			var dz := o + u
			if dx * dx + dz * dz > mitte_ab or maxf(l * l, re * re) + maxf(o * o, u * u) > seite_ab:
				aus[k] = 1
			k += 1
	return aus


## Nummer des Abhangs an einem Ort in "liste" oder -1.
func bei(ort: Vector2) -> int:
	var halb := (_n - 1) * Daten.ZELLE * 0.5
	if absf(ort.x) > halb or absf(ort.y) > halb:
		return -1
	var p := Vector2i(((ort + Vector2.ONE * halb) / Daten.ZELLE).round())
	return nummern[p.y * _n + p.x] - 1


## Gibt einem ganzen Abhang eine Textur, -1 ist der Standard. Liefert { vorher, nachher, bereich, ebenen } oder {}, wenn er
## sie schon hat.
func setze(d: TerrainDaten, nr: int, art: int) -> Dictionary:
	if nr < 0 or nr >= liste.size() or d.punkte() != _n:
		return {}
	var bereich: Rect2i = (liste[nr].bereich as Rect2i).grow(SAUM).intersection(d.alles())
	var vorher := d.lies(bereich, Daten.Ebene.BODEN)
	d.stelle_hangarten_bereit()
	var geaendert := false
	for z in range(bereich.position.y, bereich.end.y):
		for i in range(z * _n + bereich.position.x, z * _n + bereich.end.x):
			if nummern[i] == nr + 1 and d.hang_art[i] != art + 1:
				d.hang_art[i] = art + 1
				geaendert = true
	if not geaendert:
		return {}
	liste[nr].art = art
	liste[nr].gemischt = false
	d.geaendert = true
	return { vorher = vorher, nachher = d.lies(bereich, Daten.Ebene.BODEN), bereich = bereich, ebenen = Daten.Ebene.BODEN }


## Der Umriss eines Abhangs als Bild fuer die Karte: 1 auf dem Rand, sonst 0. Innen bleibt seine Textur zu sehen.
func umriss(nr: int) -> PackedByteArray:
	var aus := PackedByteArray()
	aus.resize(nummern.size())
	if nr < 0 or nr >= liste.size():
		return aus
	var r: Rect2i = (liste[nr].bereich as Rect2i).grow(SAUM).intersection(Rect2i(0, 0, _n, _n))
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := z * _n + x
			if nummern[i] != nr + 1:
				continue
			if x == 0 or z == 0 or x == _n - 1 or z == _n - 1 or nummern[i - 1] != nr + 1 or nummern[i + 1] != nr + 1 or nummern[i - _n] != nr + 1 or nummern[i + _n] != nr + 1:
				aus[i] = 1
	return aus


## Wo auf der Karte er liegt, z. B. "Nordosten". Norden ist -Z.
func gegend(nr: int) -> String:
	var weg: Vector2 = liste[nr].mitte / ((_n - 1) * Daten.ZELLE)
	var aus := "Norden" if weg.y < -0.15 else ("Süden" if weg.y > 0.15 else "")
	if absf(weg.x) > 0.15:
		var seite := "Osten" if weg.x > 0.0 else "Westen"
		aus = aus.trim_suffix("en") + seite.to_lower() if aus else seite
	return aus if aus else "Mitte"


func _sammle(kern: PackedByteArray, schon: PackedByteArray, start: int) -> PackedInt32Array:
	var fund := PackedInt32Array([start])
	schon[start] = 1
	var k := 0
	while k < fund.size():
		var i := fund[k]
		k += 1
		var x := i % _n
		var z := i / _n
		for nz in range(maxi(z - SPRUNG, 0), mini(z + SPRUNG, _n - 1) + 1):
			for j in range(nz * _n + maxi(x - SPRUNG, 0), nz * _n + mini(x + SPRUNG, _n - 1) + 1):
				if schon[j] == 0 and kern[j]:
					schon[j] = 1
					fund.append(j)
	return fund


func _beschreibe(d: TerrainDaten, fund: PackedInt32Array) -> void:
	var r := Rect2i(fund[0] % _n, fund[0] / _n, 1, 1)
	var tief := INF
	var hoch := -INF
	var summe := Vector2.ZERO
	var zahl := {}
	for i in fund:
		var p := Vector2i(i % _n, i / _n)
		r = r.expand(p).expand(p + Vector2i.ONE)
		summe += Vector2(p)
		tief = minf(tief, d.hoehen[i])
		hoch = maxf(hoch, d.hoehen[i])
		var art := d.hang_art[i] if d.hang_art else 0
		zahl[art] = zahl.get(art, 0) + 1
	var haeufigste := 0
	for art: int in zahl:
		if zahl[art] > zahl.get(haeufigste, 0):
			haeufigste = art
	var mitte := summe / fund.size() * Daten.ZELLE - Vector2.ONE * (_n - 1) * Daten.ZELLE * 0.5
	var stelle := Vector2(fund[fund.size() / 2] % _n, fund[fund.size() / 2] / _n) * Daten.ZELLE - Vector2.ONE * (_n - 1) * Daten.ZELLE * 0.5
	liste.append({ stelle = stelle, punkte = fund.size(), bereich = r, mitte = mitte, tief = tief, hoch = hoch, art = haeufigste - 1, gemischt = zahl.size() > 1 })


## Verteilt die Nummern und laesst jeden Abhang um den Saum wachsen. Wo sich zwei treffen, bekommt jeder die naeheren Punkte.
func _saeume(funde: Array[PackedInt32Array]) -> void:
	var rand := PackedInt32Array()
	for nr in funde.size():
		for i in funde[nr]:
			nummern[i] = nr + 1
		rand.append_array(funde[nr])
	for ring in SAUM:
		var neu := PackedInt32Array()
		for i in rand:
			var x := i % _n
			var nr := nummern[i]
			for j: int in [i - 1 if x > 0 else -1, i + 1 if x < _n - 1 else -1, i - _n, i + _n]:
				if j >= 0 and j < nummern.size() and nummern[j] == 0:
					nummern[j] = nr
					neu.append(j)
		rand = neu
