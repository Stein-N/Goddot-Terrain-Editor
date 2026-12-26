extends RefCounted
## Legt Fluesse, Strassen und Sprungkanten so ab, dass sie sich spaeter aendern lassen.
##
## Beim Aendern werden die Linie und alle spaeter darueber gezogenen der Reihe nach zurueckgenommen und neu gezeichnet. Was
## seitdem mit anderen Pinseln am Boden gemacht wurde, bleibt dabei erhalten.

const Daten := preload("terrain_daten.gd")
const Flussnetz := preload("terrain_flussnetz.gd")
const MITTE := 2048
## Diese Werte des Pinsels machen eine Linie aus.
const EINSTELLUNGEN := {
	TerrainLinie.Art.FLUSS: [&"radius", &"tiefe", &"tiefe_modus", &"tiefe_von", &"tiefe_bis", &"schwankung", &"stroemung", &"ufer_begehbar", &"sandufer"],
	TerrainLinie.Art.STRASSE: [&"radius", &"boden", &"strasse_ebnen"],
	TerrainLinie.Art.KANTE: [&"kanten_hoehe", &"umkehren"],
}
const EBENEN := Daten.Ebene.HOEHE | Daten.Ebene.BODEN | Daten.Ebene.GRAS | Daten.Ebene.WASSER | Daten.Ebene.KANTEN | Daten.Ebene.LINIEN

#region Merken

static func _zu_ort(i: int, n: int) -> int:
	var mitte := (n - 1) / 2
	return (i / n - mitte + MITTE) * MITTE * 2 + i % n - mitte + MITTE


## Stelle in den Feldern der Karte oder -1, wenn sie nicht mehr darauf liegt.
static func _von_ort(ort: int, n: int) -> int:
	var mitte := (n - 1) / 2
	var x := ort % (MITTE * 2) - MITTE + mitte
	var z := ort / (MITTE * 2) - MITTE + mitte
	return z * n + x if x >= 0 and z >= 0 and x < n and z < n else -1


## Stellen, an denen sich zwei Felder unterscheiden. "je" ist die Zahl der Werte pro Stelle.
static func _unterschiede(alt: Variant, neu: Variant, je: int, bereich: Rect2i, n: int, aus: Dictionary) -> void:
	const STUECK := 32
	if alt.size() != n * n * je or neu.size() != alt.size():
		return
	for z in range(bereich.position.y, bereich.end.y):
		for ab in range(bereich.position.x, bereich.end.x, STUECK):
			var von := z * n + ab
			var bis := z * n + mini(ab + STUECK, bereich.end.x)
			if alt.slice(von * je, bis * je) == neu.slice(von * je, bis * je):
				continue
			for i in range(von, bis):
				for k in je:
					if alt[i * je + k] != neu[i * je + k]:
						aus[i] = true
						break


## Haelt fest, was ein Strich zwischen "alt" und "neu" veraendert hat.
static func merke(art: TerrainLinie.Art, pinsel: RefCounted, pfad: PackedVector2Array, alt: TerrainDaten, neu: TerrainDaten, bereich: Rect2i) -> TerrainLinie:
	var l := TerrainLinie.new()
	l.art = art
	l.gezogen = pfad.duplicate()
	l.punkte = vereinfache(pfad)
	for was: StringName in EINSTELLUNGEN[art]:
		l.einstellungen[was] = pinsel.get(was)
	var n := neu.punkte()
	bereich = bereich.intersection(neu.alles())
	var stellen := {}
	_unterschiede(alt.hoehen, neu.hoehen, 1, bereich, n, stellen)
	for i: int in stellen:
		l.hoehen_orte.append(_zu_ort(i, n))
		l.hoehen_vorher.append(alt.hoehen[i])
		l.hoehen_nachher.append(neu.hoehen[i])
	stellen.clear()
	_unterschiede(alt.boden_a, neu.boden_a, 4, bereich, n, stellen)
	_unterschiede(alt.boden_b, neu.boden_b, 4, bereich, n, stellen)
	if neu.boden_c:
		_unterschiede(alt.boden_c, neu.boden_c, 4, bereich, n, stellen)
		_unterschiede(alt.boden_d, neu.boden_d, 4, bereich, n, stellen)
	if neu.boden_e:
		_unterschiede(alt.boden_e, neu.boden_e, 4, bereich, n, stellen)
		_unterschiede(alt.boden_f, neu.boden_f, 4, bereich, n, stellen)
	var je_stelle := 24 if neu.boden_e else (16 if neu.boden_c else 8)
	for i: int in stellen:
		l.boden_orte.append(_zu_ort(i, n))
		l.boden_vorher.append_array(_boden(alt, i, je_stelle))
		l.boden_nachher.append_array(_boden(neu, i, je_stelle))
	stellen.clear()
	if neu.wasser and alt.wasser:
		_unterschiede(alt.wasser, neu.wasser, 1, bereich, n, stellen)
		_unterschiede(alt.wasser_soll, neu.wasser_soll, 1, bereich, n, stellen)
		_unterschiede(alt.wasser_art, neu.wasser_art, 1, bereich, n, stellen)
		if neu.stroemung_x:
			_unterschiede(alt.stroemung_x, neu.stroemung_x, 1, bereich, n, stellen)
			_unterschiede(alt.stroemung_z, neu.stroemung_z, 1, bereich, n, stellen)
		for i: int in stellen:
			l.wasser_orte.append(_zu_ort(i, n))
			for paar: Array in [[alt, l.wasser_vorher, l.fluss_vorher], [neu, l.wasser_nachher, l.fluss_nachher]]:
				var d: TerrainDaten = paar[0]
				paar[1].append_array(PackedFloat32Array([d.wasser[i], d.wasser_soll[i]]))
				paar[2].append_array(PackedByteArray([d.wasser_art[i], d.stroemung_x[i] if d.stroemung_x else 0, d.stroemung_z[i] if d.stroemung_z else 0]))
	l.kanten = _nur_in(neu.kanten, alt.kanten)
	l.faelle = _nur_in(neu.faelle, alt.faelle)
	l.faelle_vorher = _nur_in(alt.faelle, neu.faelle)
	return l


## Schlaegt geglaettete Ufer dem Fluss zu, an dem sie liegen. Dann verschwinden sie mit ihm, wenn er verschoben oder geloescht
## wird, statt als Pfuetzen zurueckzubleiben. Liefert die Liste der Linien, unveraendert, wenn keine betroffen ist.
static func ergaenze(neu: TerrainDaten, alt: TerrainDaten, bereich: Rect2i) -> Array[TerrainLinie]:
	var linien: Array[TerrainLinie] = neu.linien.duplicate()
	var n := neu.punkte()
	bereich = bereich.intersection(neu.alles())
	var halb := neu.groesse * 0.5
	var flaeche := Rect2(Vector2(bereich.position) * Daten.ZELLE - Vector2.ONE * halb, Vector2(bereich.size) * Daten.ZELLE)
	var nah: Array[int] = []
	for k in linien.size():
		var umriss := Rect2(linien[k].punkte[0], Vector2.ZERO)
		for p in linien[k].verlauf():
			umriss = umriss.expand(p)
		if umriss.grow(_reicht(linien[k])).intersects(flaeche) and lebt(alt, linien[k]):
			nah.append(k)
	if not nah.any(func(k: int) -> bool: return linien[k].art == TerrainLinie.Art.FLUSS):
		return neu.linien
	# Merkt sich zu jeder Stelle, welche Linie sie zuletzt veraendert hat.
	var besitzer: Array[Dictionary] = [{}, {}, {}]
	for k in nah:
		linien[k] = linien[k].duplicate()
		var orte: Array[PackedInt32Array] = [linien[k].hoehen_orte, linien[k].boden_orte, linien[k].wasser_orte]
		for feld in 3:
			for s in orte[feld].size():
				besitzer[feld][orte[feld][s]] = Vector2i(k, s)
	var felder: Array[Dictionary] = [{}, {}, {}]
	_unterschiede(alt.hoehen, neu.hoehen, 1, bereich, n, felder[0])
	for was: Array in [[alt.boden_a, neu.boden_a], [alt.boden_b, neu.boden_b], [alt.boden_c, neu.boden_c], [alt.boden_d, neu.boden_d], [alt.boden_e, neu.boden_e], [alt.boden_f, neu.boden_f]]:
		if was[1]:
			_unterschiede(was[0], was[1], 4, bereich, n, felder[1])
	for was: Array in [[alt.wasser, neu.wasser], [alt.wasser_soll, neu.wasser_soll], [alt.wasser_art, neu.wasser_art], [alt.stroemung_x, neu.stroemung_x], [alt.stroemung_z, neu.stroemung_z]]:
		if was[1]:
			_unterschiede(was[0], was[1], 1, bereich, n, felder[2])
	for feld in 3:
		for i: int in felder[feld]:
			var ort := _zu_ort(i, n)
			var wem: Vector2i = besitzer[feld].get(ort, Vector2i(-1, -1))
			if wem.x < 0:
				wem.x = _naechster_fluss(linien, nah, Vector2(i % n, i / n) * Daten.ZELLE - Vector2.ONE * halb)
				if wem.x < 0:
					continue
			var l := linien[wem.x]
			var s := wem.y
			match feld:
				0:
					if s < 0:
						l.hoehen_orte.append(ort)
						l.hoehen_vorher.append(alt.hoehen[i])
						l.hoehen_nachher.append(neu.hoehen[i])
					else:
						l.hoehen_nachher[s] += neu.hoehen[i] - alt.hoehen[i]
				1:
					var je := l.boden_vorher.size() / maxi(l.boden_orte.size(), 1)
					if je == 0:
						je = 24 if neu.boden_e else (16 if neu.boden_c else 8)
					if s < 0:
						l.boden_orte.append(ort)
						l.boden_vorher.append_array(_boden(alt, i, je))
						l.boden_nachher.append_array(_boden(neu, i, je))
					elif l.boden_nachher.slice(s * je, s * je + je) == _boden(alt, i, je):
						var jetzt := _boden(neu, i, je)
						for c in je:
							l.boden_nachher[s * je + c] = jetzt[c]
				2:
					var werte := PackedFloat32Array([neu.wasser[i], neu.wasser_soll[i]])
					var fluss := PackedByteArray([neu.wasser_art[i], neu.stroemung_x[i] if neu.stroemung_x else 0, neu.stroemung_z[i] if neu.stroemung_z else 0])
					if s < 0:
						l.wasser_orte.append(ort)
						l.wasser_vorher.append_array(PackedFloat32Array([alt.wasser[i], alt.wasser_soll[i]]))
						l.fluss_vorher.append_array(PackedByteArray([alt.wasser_art[i], alt.stroemung_x[i] if alt.stroemung_x else 0, alt.stroemung_z[i] if alt.stroemung_z else 0]))
						l.wasser_nachher.append_array(werte)
						l.fluss_nachher.append_array(fluss)
					elif absf(alt.wasser[i] - l.wasser_nachher[s * 2]) < 0.002 and alt.wasser_art[i] == l.fluss_nachher[s * 3]:
						for c in 2:
							l.wasser_nachher[s * 2 + c] = werte[c]
						for c in 3:
							l.fluss_nachher[s * 3 + c] = fluss[c]
	return linien


## Der Fluss, dessen Ufer hier noch dazugehoert, oder -1.
static func _naechster_fluss(linien: Array[TerrainLinie], nah: Array[int], p: Vector2) -> int:
	var aus := -1
	var naechste := INF
	for k in nah:
		var l := linien[k]
		if l.art != TerrainLinie.Art.FLUSS:
			continue
		var pfad := l.punkte
		for s in maxi(pfad.size() - 1, 1):
			var weg := p.distance_to(Geometry2D.get_closest_point_to_segment(p, pfad[s], pfad[mini(s + 1, pfad.size() - 1)])) - _reicht(l)
			if weg < minf(naechste, 0.0):
				naechste = weg
				aus = k
	return aus


## Die Anteile aller Boeden an einer Stelle. "je" ist 8, mit eigenen 16 und ab dem neunten eigenen 24.
static func _boden(d: TerrainDaten, i: int, je: int) -> PackedByteArray:
	var aus := d.boden_a.slice(i * 4, i * 4 + 4) + d.boden_b.slice(i * 4, i * 4 + 4)
	if je >= 16:
		aus += (d.boden_c.slice(i * 4, i * 4 + 4) + d.boden_d.slice(i * 4, i * 4 + 4)) if d.boden_c else PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	if je >= 24:
		aus += (d.boden_e.slice(i * 4, i * 4 + 4) + d.boden_f.slice(i * 4, i * 4 + 4)) if d.boden_e else PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	return aus


## Strecken zu je vier Werten, die in "a" vorkommen, aber nicht in "b".
static func _nur_in(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var da := {}
	for i in range(0, b.size(), 4):
		da[b.slice(i, i + 4)] = true
	var aus := PackedFloat32Array()
	for i in range(0, a.size(), 4):
		if not da.has(a.slice(i, i + 4)):
			aus.append_array(a.slice(i, i + 4))
	return aus


## Moeglichst wenige Punkte, deren Kurve den Verlauf auf 40 cm genau trifft.
static func vereinfache(pfad: PackedVector2Array) -> PackedVector2Array:
	if pfad.size() < 3:
		return pfad.duplicate()
	var bleibt := { 0: true, pfad.size() - 1: true }
	var offen := [[0, pfad.size() - 1]]
	while offen:
		var paar: Array = offen.pop_back()
		var weit := 0.3
		var stelle := -1
		for i in range(paar[0] + 1, paar[1]):
			var ab := pfad[i].distance_to(Geometry2D.get_closest_point_to_segment(pfad[i], pfad[paar[0]], pfad[paar[1]]))
			if ab > weit:
				weit = ab
				stelle = i
		if stelle >= 0:
			bleibt[stelle] = true
			offen.append([paar[0], stelle])
			offen.append([stelle, paar[1]])
	var nummern := bleibt.keys()
	nummern.sort()
	# Jeden Punkt weglassen, den die Kurve nicht braucht. Dicht nebeneinander liessen sie sich auch kaum anfassen.
	var k := 1
	while k < nummern.size() - 1:
		var teil := nummern.slice(maxi(k - 2, 0), k) + nummern.slice(k + 1, k + 3)
		var kurve := TerrainLinie.kurve(PackedVector2Array(teil.map(func(i: int) -> Vector2: return pfad[i])))
		var weit := 0.0
		for i in range(nummern[k - 1], nummern[k + 1] + 1):
			var naechste := INF
			for s in range(1, kurve.size()):
				naechste = minf(naechste, pfad[i].distance_squared_to(Geometry2D.get_closest_point_to_segment(pfad[i], kurve[s - 1], kurve[s])))
			weit = maxf(weit, naechste)
		var eng := pfad[nummern[k]].distance_to(pfad[nummern[k - 1]]) < 1.5
		if weit < (0.8 if eng else 0.16):
			nummern.remove_at(k)
		else:
			k += 1
	return PackedVector2Array(nummern.map(func(i: int) -> Vector2: return pfad[i]))

#endregion

#region Aendern

## Setzt an die Stelle einer Linie eine andere, null loescht sie. Liefert { vorher, nachher, bereich, ebenen } oder {}, wenn
## sich die neue nicht zeichnen laesst. "stelle" ist danach die Nummer der neuen Linie.
static func aendere(d: TerrainDaten, stelle: int, neu: TerrainLinie) -> Dictionary:
	var davor := _kopie(d)
	var linien: Array[TerrainLinie] = d.linien.duplicate()
	var alte := linien[stelle]
	# Alles, was spaeter ueber die alte oder neue Lage gezogen wurde, und was wiederum darueber liegt.
	var betroffen: Array[int] = [stelle]
	var lagen := [alte] + ([neu] if neu else [])
	var letzte := stelle
	for k in range(stelle + 1, linien.size()):
		if neu and _beruehren_sich(neu, linien[k], true) and not _beruehren_sich(alte, linien[k], true):
			letzte = k # Hierhin wurde sie gerade erst geschoben, also liegt sie oben.
		if lagen.any(func(l: TerrainLinie) -> bool: return _beruehren_sich(l, linien[k])):
			betroffen.append(k)
			lagen.append(linien[k])
	var bereich := Rect2i()
	var gewaesser := PackedInt32Array()
	for i in range(betroffen.size() - 1, -1, -1):
		var l := linien[betroffen[i]]
		bereich = _vereine(bereich, _nimm_zurueck(d, l))
		if l.art == TerrainLinie.Art.FLUSS:
			gewaesser.append_array(l.wasser_orte)
	var fertig := {}
	var reihenfolge := range(linien.size())
	reihenfolge.erase(stelle)
	reihenfolge.insert(letzte, stelle)
	for k: int in reihenfolge:
		if k not in betroffen:
			continue
		var l := neu if k == stelle else linien[k]
		if l == null:
			continue
		var r := _zeichne(d, l)
		if r.is_empty():
			if k == stelle:
				_uebernimm(d, davor)
				return {}
			continue # Eine andere Linie hat hier keinen Platz mehr.
		bereich = _vereine(bereich, r.bereich)
		fertig[k] = r.linie
	var ergebnis: Array[TerrainLinie] = []
	for k: int in reihenfolge:
		if fertig.has(k):
			ergebnis.append(fertig[k])
		elif k not in betroffen:
			ergebnis.append(linien[k])
	d.linien = ergebnis
	# Fluesse, die in den alten Lauf muendeten, brauchen vielleicht eine neue Richtung.
	var n := d.punkte()
	var start := {}
	for ort in gewaesser:
		var i := _von_ort(ort, n)
		for k: int in [i, i - 2, i + 2, i - 2 * n, i + 2 * n]:
			if i >= 0 and k >= 0 and k < d.wasser.size() and d.wasser[k] > d.hoehen[k]:
				start[k] = true
	if start:
		bereich = _vereine(bereich, Flussnetz.ordne(d, PackedInt32Array(start.keys()), PackedVector2Array(), alte.radius()))
	bereich = bereich.intersection(d.alles())
	d.geaendert = true
	return { vorher = davor.lies(bereich, EBENEN), nachher = d.lies(bereich, EBENEN), bereich = bereich, ebenen = EBENEN, stelle = ergebnis.find(fertig.get(stelle)) }


## Eine Linie mit anderem Verlauf oder anderen Einstellungen. Ohne "hub" behaelt jeder Punkt seine Hoehe ueber dem Boden.
static func geaendert(l: TerrainLinie, punkte: PackedVector2Array, einstellungen: Dictionary, hub := PackedFloat32Array()) -> TerrainLinie:
	var neu := TerrainLinie.new()
	neu.art = l.art
	neu.punkte = punkte.duplicate()
	neu.hub = hub.duplicate() if hub else l.hub.duplicate()
	if neu.hub.size() != punkte.size():
		neu.hub = PackedFloat32Array()
	neu.gezogen = l.gezogen.duplicate() if punkte == l.punkte else PackedVector2Array()
	neu.einstellungen = l.einstellungen.merged(einstellungen, true)
	return neu


static func _zeichne(d: TerrainDaten, l: TerrainLinie) -> Dictionary:
	var pinsel: RefCounted = load("res://addons/terrain_editor/terrain_pinsel.gd").new()
	pinsel.werkzeug = pinsel.werkzeug_von(l.art)
	for was: StringName in l.einstellungen:
		pinsel.set(was, l.einstellungen[was])
	var pfad := l.verlauf()
	var zahl := d.linien.size()
	pinsel.hub_punkte = l.punkte
	pinsel.hub = l.hub.duplicate()
	pinsel.beginne(d, pfad[0])
	pinsel.linie(pfad)
	if pinsel.beende().is_empty() or d.linien.size() == zahl:
		return {}
	var neu := d.linien[-1]
	d.linien = d.linien.slice(0, zahl)
	# Die Punkte bleiben, wie sie gesetzt wurden.
	neu.punkte = l.punkte
	neu.gezogen = l.gezogen
	neu.hub = pinsel.hub
	return { linie = neu, bereich = pinsel.bereich }


## Macht rueckgaengig, was die Linie veraendert hat. Wurde eine Stelle seitdem weiter bearbeitet, bleibt diese Arbeit.
static func _nimm_zurueck(d: TerrainDaten, l: TerrainLinie) -> Rect2i:
	var n := d.punkte()
	var bereich := Rect2i()
	var h := d.hoehen
	for k in l.hoehen_orte.size():
		var i := _von_ort(l.hoehen_orte[k], n)
		if i < 0:
			continue
		h[i] = l.hoehen_vorher[k] if absf(h[i] - l.hoehen_nachher[k]) < 0.002 else h[i] - (l.hoehen_nachher[k] - l.hoehen_vorher[k])
		bereich = _erweitere(bereich, i, n)
	d.hoehen = h
	var je := l.boden_vorher.size() / maxi(l.boden_orte.size(), 1)
	for k in l.boden_orte.size():
		var i := _von_ort(l.boden_orte[k], n)
		if i < 0:
			continue
		if je >= 16:
			d.stelle_eigene_boeden_bereit()
		if je >= 24:
			d.stelle_weitere_boeden_bereit()
		if _boden(d, i, je) == l.boden_nachher.slice(k * je, k * je + je):
			for c in 4:
				d.boden_a[i * 4 + c] = l.boden_vorher[k * je + c]
				d.boden_b[i * 4 + c] = l.boden_vorher[k * je + 4 + c]
				if je >= 16:
					d.boden_c[i * 4 + c] = l.boden_vorher[k * je + 8 + c]
					d.boden_d[i * 4 + c] = l.boden_vorher[k * je + 12 + c]
				if je >= 24:
					d.boden_e[i * 4 + c] = l.boden_vorher[k * je + 16 + c]
					d.boden_f[i * 4 + c] = l.boden_vorher[k * je + 20 + c]
		bereich = _erweitere(bereich, i, n)
	if l.wasser_orte:
		d.stelle_wasser_bereit()
		d.stelle_stroemung_bereit()
	for k in l.wasser_orte.size():
		var i := _von_ort(l.wasser_orte[k], n)
		if i < 0:
			continue
		# Zugeschuettet oder als See uebermalt: Dann gehoert die Stelle nicht mehr dieser Linie.
		if absf(d.wasser[i] - l.wasser_nachher[k * 2]) < 0.002 and d.wasser_art[i] == l.fluss_nachher[k * 3]:
			d.wasser[i] = l.wasser_vorher[k * 2]
			d.wasser_soll[i] = l.wasser_vorher[k * 2 + 1]
			d.wasser_art[i] = l.fluss_vorher[k * 3]
			d.stroemung_x[i] = l.fluss_vorher[k * 3 + 1]
			d.stroemung_z[i] = l.fluss_vorher[k * 3 + 2]
		bereich = _erweitere(bereich, i, n)
	if l.kanten:
		d.kanten = _nur_in(d.kanten, l.kanten)
		for k in range(0, l.kanten.size(), 4):
			for ort: Vector2 in [Vector2(l.kanten[k], l.kanten[k + 1]), Vector2(l.kanten[k + 2], l.kanten[k + 3])]:
				bereich = _vereine(bereich, d.bereich_um(ort, 1.0))
	if l.faelle or l.faelle_vorher:
		d.faelle = _nur_in(d.faelle, l.faelle) + _nur_in(l.faelle_vorher, d.faelle)
	return bereich


static func _erweitere(r: Rect2i, i: int, n: int) -> Rect2i:
	var p := Vector2i(i % n, i / n)
	return r.expand(p).expand(p + Vector2i.ONE) if r.has_area() else Rect2i(p, Vector2i.ONE)


static func _vereine(a: Rect2i, b: Rect2i) -> Rect2i:
	return a.merge(b) if a.has_area() and b.has_area() else a if a.has_area() else b


## So weit neben ihrem Verlauf veraendert eine Linie den Boden.
static func _reicht(l: TerrainLinie) -> float:
	match l.art:
		TerrainLinie.Art.KANTE: return l.einstellungen.get(&"kanten_hoehe", 0.8) * 4.0 + 5.0
		TerrainLinie.Art.FLUSS: return l.radius() + 8.0
	return l.radius() + (5.0 if l.hub.count(0.0) == l.hub.size() else 10.0)


## Mit "decken" muessen sie sich wirklich ueberlagern, sonst genuegt es, dass sich die Boeschungen treffen.
static func _beruehren_sich(a: TerrainLinie, b: TerrainLinie, decken := false) -> bool:
	var weit := a.radius() + b.radius() if decken else _reicht(a) + _reicht(b)
	var p := a.punkte
	var q := b.punkte
	for i in maxi(p.size() - 1, 1):
		for k in maxi(q.size() - 1, 1):
			var naechste := Geometry2D.get_closest_points_between_segments(p[i], p[mini(i + 1, p.size() - 1)], q[k], q[mini(k + 1, q.size() - 1)])
			if naechste[0].distance_to(naechste[1]) < weit:
				return true
	return false


const FELDER: Array[StringName] = [&"hoehen", &"boden_a", &"boden_b", &"boden_c", &"boden_d", &"boden_e", &"boden_f", &"wasser", &"wasser_soll", &"wasser_art", &"stroemung_x", &"stroemung_z", &"kanten", &"faelle", &"linien"]

static func _kopie(d: TerrainDaten) -> TerrainDaten:
	var k := TerrainDaten.new()
	k.groesse = d.groesse
	for was in FELDER:
		k.set(was, d.get(was).duplicate())
	return k


static func _uebernimm(d: TerrainDaten, von: TerrainDaten) -> void:
	for was in FELDER:
		d.set(was, von.get(was))


## Gibt es sie noch? Zugeschuettete Fluesse, uebermalte Strassen und wegradierte Kanten zaehlen nicht mehr.
static func lebt(d: TerrainDaten, l: TerrainLinie) -> bool:
	if l.art == TerrainLinie.Art.KANTE:
		return _nur_in(l.kanten, d.kanten).size() < l.kanten.size()
	var pfad := l.verlauf()
	var da := 0
	for p in pfad:
		if l.art == TerrainLinie.Art.FLUSS:
			da += int(d.wasser_bei(p) > Daten.KEIN_WASSER)
		else:
			da += int(d.boden_bei(p) == l.einstellungen[&"boden"])
	return da * 4 >= pfad.size()

#endregion
