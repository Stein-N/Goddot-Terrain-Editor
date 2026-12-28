extends RefCounted
## Legt Fluesse, Strassen und Reihen so ab, dass sie sich spaeter aendern lassen.
##
## Reihen sind Mauern, Zaeune, Hecken, Stege und Bruecken. Sie aendern den Boden nicht und stehen darum fuer sich, siehe
## _aendere_reihe(). Fuer Fluesse und Strassen gilt:
## Beim Aendern werden die Linie und alle spaeter darueber gezogenen der Reihe nach zurueckgenommen und neu gezeichnet. Was
## seitdem mit anderen Pinseln am Boden gemacht wurde, bleibt dabei erhalten.

const Daten := preload("terrain_daten.gd")
const Flussnetz := preload("terrain_flussnetz.gd")
const MITTE := 2048
const ECKE := deg_to_rad(30.0) ## Staerkere Knicke zwischen zwei verbundenen Reihen werden zur Ecke.
const TREFFER := 0.35 ## So nah liegen zwei Teile einer Reihe beieinander, siehe terrain_kette.gd.
## Diese Werte des Pinsels machen eine Linie aus.
const EINSTELLUNGEN := {
	TerrainLinie.Art.FLUSS: [&"radius", &"tiefe", &"tiefe_modus", &"tiefe_von", &"tiefe_bis", &"schwankung", &"stroemung", &"ufer_begehbar", &"sandufer"],
	TerrainLinie.Art.STRASSE: [&"radius", &"boden", &"strasse_ebnen", &"enden_hoehe", &"ungenau", &"ungenau_form"],
}
const EBENEN_REIHE := Daten.Ebene.OBJEKTE | Daten.Ebene.LINIEN
const EBENEN := Daten.Ebene.HOEHE | Daten.Ebene.BODEN | Daten.Ebene.GRAS | Daten.Ebene.WASSER | Daten.Ebene.LINIEN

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
		if linien[k].art == TerrainLinie.Art.REIHE:
			continue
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
## sich die neue nicht zeichnen laesst. "stelle" ist danach die Nummer der neuen Linie. "weg" ist die Nummer einer zweiten,
## die dabei ganz verschwindet, siehe verbinde(). "dazu" kommt aus haenge_an(). Linien, die an einer Kreuzung mit ihr
## zusammenhaengen, gehen mit.
static func aendere(d: TerrainDaten, stelle: int, neu: TerrainLinie, weg := -1, dazu := {}) -> Dictionary:
	if d.linien[stelle].art == TerrainLinie.Art.REIHE:
		return _aendere_reihe(d, stelle, neu, weg, dazu)
	var davor := _kopie(d)
	var linien: Array[TerrainLinie] = d.linien.duplicate()
	for k: int in dazu:
		linien[k] = dazu[k]
	var neue := mitgezogen(d, linien, stelle, neu, weg)
	var alte := linien[stelle]
	# Alles, was spaeter ueber die alte oder neue Lage gezogen wurde, und was wiederum darueber liegt.
	var beginn := stelle if weg < 0 else mini(stelle, weg)
	var lagen: Array[TerrainLinie] = []
	if weg >= 0:
		lagen.append(linien[weg])
	for k: int in neue:
		beginn = mini(beginn, k)
		lagen.append(linien[k])
		if neue[k]:
			lagen.append(neue[k])
	var betroffen: Array[int] = [beginn]
	var letzte := stelle
	for k: int in dazu: # Wer an einer anderen ansetzt, richtet sich nach ihr und liegt darum oben.
		letzte = maxi(letzte, k)
	for k in range(beginn + 1, linien.size()):
		if k == weg or neue.has(k):
			betroffen.append(k)
			continue
		if neu and k > stelle and _beruehren_sich(neu, linien[k], true) and not _beruehren_sich(alte, linien[k], true):
			letzte = maxi(letzte, k) # Hierhin wurde sie gerade erst geschoben, also liegt sie oben.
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
	reihenfolge.erase(weg)
	var liegen: Array[TerrainLinie] = []
	for k: int in reihenfolge:
		if k not in betroffen:
			liegen.append(linien[k])
			continue
		var l: TerrainLinie = neue.get(k, linien[k])
		if l == null:
			continue
		var r := _zeichne(d, l, liegen)
		if r.is_empty():
			if neue.has(k):
				_uebernimm(d, davor)
				return {}
			continue # Eine andere Linie hat hier keinen Platz mehr.
		bereich = _vereine(bereich, r.bereich)
		fertig[k] = r.linie
		liegen.append(r.linie)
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


## Macht aus zwei Linien derselben Art eine. Breite und alle anderen Einstellungen gibt "stelle" vor. Ergebnis wie aendere().
static func verbinde(d: TerrainDaten, stelle: int, andere: int) -> Dictionary:
	if stelle == andere or not passen_zusammen(d.linien[stelle], d.linien[andere]):
		return {}
	return aendere(d, stelle, verbunden(d.linien[stelle], d.linien[andere]), andere)


## Zwei Fluesse, zwei Strassen oder zwei Reihen derselben Kategorie, also Mauer mit Mauer.
static func passen_zusammen(a: TerrainLinie, b: TerrainLinie) -> bool:
	return a.art == b.art and (a.art != TerrainLinie.Art.REIHE or a.typ.gruppe() == b.typ.gruppe())


## Die beiden Enden, die am naechsten beieinander liegen: x ist 1, wenn es bei "a" das letzte ist, y dasselbe fuer "b".
static func naechste_enden(a: TerrainLinie, b: TerrainLinie) -> Vector2i:
	var beste := Vector2i(1, 0)
	var naechste := INF
	for enden: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0)]:
		var ab := a.punkte[-enden.x].distance_to(b.punkte[-enden.y])
		if ab < naechste:
			naechste = ab
			beste = enden
	return beste


## Der gemeinsame Verlauf zweier Linien. Die Punkte beider bleiben, wo sie sind. Nur wo sich die Enden fast treffen, wird aus
## zweien einer. Gezogen gilt sie in der Richtung von "a".
static func verbunden(a: TerrainLinie, b: TerrainLinie) -> TerrainLinie:
	var enden := naechste_enden(a, b)
	var punkte := a.punkte.duplicate()
	var dazu := b.punkte.duplicate()
	var hub := _voller_hub(a)
	var hub_dazu := _voller_hub(b)
	var ecken := a.ecken.duplicate()
	ecken.resize(punkte.size())
	var ecken_dazu := b.ecken.duplicate()
	ecken_dazu.resize(dazu.size())
	var knoten := a.knoten.duplicate()
	knoten.resize(punkte.size())
	var knoten_dazu := b.knoten.duplicate()
	knoten_dazu.resize(dazu.size())
	if enden.x == 0:
		punkte.reverse()
		hub.reverse()
		ecken.reverse()
		knoten.reverse()
	if enden.y == 1:
		dazu.reverse()
		hub_dazu.reverse()
		ecken_dazu.reverse()
		knoten_dazu.reverse()
	var naht := punkte.size() - 1
	var eine := knoten[-1] == 0 or knoten_dazu[0] == 0 or knoten[-1] == knoten_dazu[0] # Zwei Kreuzungen bleiben zwei.
	if eine and punkte[-1].distance_to(dazu[0]) < maxf(a.radius(), 1.5):
		# Eine Kreuzung bleibt, wo sie ist, sonst rueckten auch die anderen Linien daran.
		punkte[-1] = punkte[-1] if knoten[-1] else dazu[0] if knoten_dazu[0] else (punkte[-1] + dazu[0]) * 0.5
		knoten[-1] = maxi(knoten[-1], knoten_dazu[0])
		knoten_dazu.remove_at(0)
		hub[-1] = (hub[-1] + hub_dazu[0]) * 0.5
		dazu.remove_at(0)
		hub_dazu.remove_at(0)
		ecken_dazu.remove_at(0)
	punkte.append_array(dazu)
	hub.append_array(hub_dazu)
	ecken.append_array(ecken_dazu)
	knoten.append_array(knoten_dazu)
	if a.art == TerrainLinie.Art.REIHE: # Zwei Mauern im Winkel sollen eine Ecke bilden und keinen Bogen.
		for i in range(maxi(naht, 1), mini(naht + 2, punkte.size() - 1)):
			if absf((punkte[i] - punkte[i - 1]).angle_to(punkte[i + 1] - punkte[i])) > ECKE:
				ecken[i] = 1
	if enden.x == 0:
		punkte.reverse()
		hub.reverse()
		ecken.reverse()
		knoten.reverse()
	var neu := geaendert(a, punkte, { &"ecken": ecken, &"knoten": knoten }, hub)
	neu.gezogen = PackedVector2Array()
	# Das ferne Ende der zweiten nimmt mit, woran es haengt.
	verknuepfe(neu, enden.x, b.verbinder[1 - enden.y] if b.haengt(1 - enden.y) else "", b.richtungen[1 - enden.y] if b.haengt(1 - enden.y) else Vector2.ZERO,
			(b.einstellungen.get(&"enden_hoehe", FREI) as Vector2)[1 - enden.y])
	return neu


const FREI := Vector2(INF, INF) ## Beide Enden einer Strasse liegen auf dem Boden, wie er ist.

## Haengt ein Ende an einen Verbinder oder loest es mit einem leeren Pfad. Nur fuer Linien, die noch nicht auf der Karte sind.
static func verknuepfe(l: TerrainLinie, ende: int, pfad: String, richtung := Vector2.ZERO, hoehe := INF) -> void:
	if l.verbinder.size() != 2:
		if pfad.is_empty():
			return
		l.verbinder = PackedStringArray(["", ""])
		l.richtungen = PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	l.verbinder[ende] = pfad
	l.richtungen[ende] = richtung if pfad else Vector2.ZERO
	if l.art == TerrainLinie.Art.STRASSE:
		var hoehen: Vector2 = l.einstellungen.get(&"enden_hoehe", FREI)
		hoehen[ende] = hoehe if pfad else INF
		l.einstellungen[&"enden_hoehe"] = hoehen
	if l.verbinder[0].is_empty() and l.verbinder[1].is_empty():
		l.verbinder = PackedStringArray()
		l.richtungen = PackedVector2Array()


## Fuehrt einen gezogenen Verlauf an seinen Enden genau in die Verbinder. "lagen" wie bei nachgezogen(). Liefert { pfad,
## richtungen }. Mit "gerade" bleibt er gerade, ebenso, wenn der Pfeil von der Linie wegzeigt.
static func eingerastet(pfad: PackedVector2Array, lagen: Array[Dictionary], gerade: bool) -> Dictionary:
	const FREI_AB := 1.5
	if pfad.size() < 2 or (lagen[0].is_empty() and lagen[1].is_empty()):
		return { pfad = pfad, richtungen = PackedVector2Array() }
	var enden := PackedVector2Array([lagen[0].ort if lagen[0] else pfad[0], lagen[1].ort if lagen[1] else pfad[-1]])
	var orte := PackedVector2Array([enden[0]])
	if not gerade:
		# Auf die letzten Meter zielt niemand genau, dort gibt der Verbinder den Weg vor.
		var weg := 0.0
		for i in range(1, pfad.size() - 1):
			weg += pfad[i].distance_to(pfad[i - 1])
			var nah := (lagen[0] and pfad[i].distance_to(enden[0]) < TerrainLinie.ANLAUF * FREI_AB) or (lagen[1] and pfad[i].distance_to(enden[1]) < TerrainLinie.ANLAUF * FREI_AB)
			if weg >= FREI_AB and not nah:
				orte.append(pfad[i])
				weg = 0.0
	orte.append(enden[1])
	var wohin := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	for ende in 2:
		if lagen[ende] and not gerade:
			wohin[ende] = passende_richtung(orte, ende, lagen[ende].richtung)
	return { pfad = TerrainLinie.kurve_ab(orte, PackedByteArray(), wohin), richtungen = wohin }


## Die Richtung eines Verbinders oder null, wenn die Linie sonst eine Kehre machen muesste.
static func passende_richtung(punkte: PackedVector2Array, ende: int, richtung: Vector2) -> Vector2:
	var hin := punkte[1] - punkte[0] if ende == 0 else punkte[-2] - punkte[-1]
	return richtung if hin.normalized().dot(richtung) > -0.2 else Vector2.ZERO


## Die Linie, nachdem ihr Verbinder an einen anderen Ort gekommen ist. "lagen" nennt je Ende die neue Lage wie
## TerrainVerbinder.lage_auf() oder {}. Punkte in der Naehe gehen mit, je weiter weg, desto weniger. Das andere Ende bleibt.
static func nachgezogen(l: TerrainLinie, lagen: Array[Dictionary]) -> TerrainLinie:
	var p := l.punkte
	var weg := PackedFloat32Array([0.0])
	for i in range(1, p.size()):
		weg.append(weg[-1] + p[i].distance_to(p[i - 1]))
	var punkte := p.duplicate()
	var gewicht := PackedFloat32Array()
	var ab := PackedVector2Array()
	gewicht.resize(p.size())
	ab.resize(p.size())
	for ende in 2:
		if lagen[ende].is_empty():
			continue
		var alt := p[-ende]
		var neu: Vector2 = lagen[ende].ort
		var drehung := l.richtungen[ende].angle_to(lagen[ende].richtung) if l.richtungen[ende] and lagen[ende].richtung else 0.0
		var weit := maxf(minf(maxf(12.0, alt.distance_to(neu) * 3.0), weg[-1]), 0.01)
		for i in p.size():
			var s := weg[i] if ende == 0 else weg[-1] - weg[i]
			var g := 1.0 - smoothstep(0.0, weit, s)
			gewicht[i] += g
			ab[i] += (neu + (p[i] - alt).rotated(drehung) - p[i]) * g
	for i in p.size():
		punkte[i] += ab[i] / maxf(gewicht[i], 1.0)
	for ende in 2:
		if not lagen[ende].is_empty():
			punkte[-ende] = lagen[ende].ort
	var aus := geaendert(l, punkte, { &"verbinder": l.verbinder, &"richtungen": l.richtungen })
	aus.gezogen = PackedVector2Array()
	for ende in 2:
		if not lagen[ende].is_empty():
			# Wer gerade gezogen wurde, bleibt gerade.
			verknuepfe(aus, ende, l.verbinder[ende], lagen[ende].richtung if l.richtungen[ende] else Vector2.ZERO, lagen[ende].hoehe)
	return aus


## Muss dieses Ende einem Verbinder in dieser Lage noch folgen?
static func ist_verrutscht(l: TerrainLinie, ende: int, lage: Dictionary) -> bool:
	if l.punkte[-ende].distance_to(lage.ort) > 0.01 or (l.richtungen[ende] and lage.richtung and absf(l.richtungen[ende].angle_to(lage.richtung)) > 0.005):
		return true
	return l.art == TerrainLinie.Art.STRASSE and absf((l.einstellungen.get(&"enden_hoehe", FREI) as Vector2)[ende] - lage.hoehe) > 0.005


static func _voller_hub(l: TerrainLinie) -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	for i in l.punkte.size():
		aus.append(l.hub_von(i))
	return aus


## Eine Linie mit anderem Verlauf oder anderen Einstellungen. Ohne "hub" behaelt jeder Punkt seine Hoehe ueber dem Boden.
## Unter den Einstellungen duerfen auch "ecken", "typ", "knoten", "verbinder" und "richtungen" sein. Ohne die letzten beiden
## loest sich ein Ende von seinem Verbinder, sobald es woanders liegt.
static func geaendert(l: TerrainLinie, punkte: PackedVector2Array, einstellungen: Dictionary, hub := PackedFloat32Array()) -> TerrainLinie:
	var neu := TerrainLinie.new()
	neu.art = l.art
	neu.punkte = punkte.duplicate()
	neu.hub = hub.duplicate() if hub else l.hub.duplicate()
	if neu.hub.size() != punkte.size():
		neu.hub = PackedFloat32Array()
	neu.gezogen = l.gezogen.duplicate() if punkte == l.punkte else PackedVector2Array()
	neu.einstellungen = l.einstellungen.merged(einstellungen, true)
	neu.einstellungen.erase(&"ecken")
	neu.einstellungen.erase(&"typ")
	neu.typ = einstellungen.get(&"typ", l.typ)
	neu.ecken = einstellungen.get(&"ecken", l.ecken_fuer(punkte))
	if einstellungen.has(&"ecken"):
		neu.gezogen = PackedVector2Array()
	neu.einstellungen.erase(&"knoten")
	neu.knoten = einstellungen.get(&"knoten", l.knoten_fuer(punkte))
	if neu.knoten.count(0) == neu.knoten.size():
		neu.knoten = PackedInt32Array()
	neu.einstellungen.erase(&"verbinder")
	neu.einstellungen.erase(&"richtungen")
	neu.verbinder = (einstellungen.get(&"verbinder", l.verbinder) as PackedStringArray).duplicate()
	neu.richtungen = (einstellungen.get(&"richtungen", l.richtungen) as PackedVector2Array).duplicate()
	if not einstellungen.has(&"verbinder"):
		for ende in 2:
			if neu.haengt(ende) and not punkte[-ende].is_equal_approx(l.punkte[-ende]):
				verknuepfe(neu, ende, "")
	if neu.ecken.count(0) == neu.ecken.size():
		neu.ecken = PackedByteArray()
	return neu


## "davor" sind die Linien, die schon auf der Karte liegen. An Kreuzungen richtet sie sich nach ihnen.
static func _zeichne(d: TerrainDaten, l: TerrainLinie, davor: Array[TerrainLinie]) -> Dictionary:
	var pinsel: RefCounted = load("res://addons/terrain_editor/terrain_pinsel.gd").new()
	pinsel.werkzeug = pinsel.werkzeug_von(l.art)
	for was: StringName in l.einstellungen:
		pinsel.set(was, l.einstellungen[was])
	var pfad := l.verlauf()
	var zahl := d.linien.size()
	pinsel.hub_punkte = l.punkte
	pinsel.hub = l.hub.duplicate()
	pinsel.partner = partner_von(l, davor)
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
	neu.verbinder = l.verbinder
	neu.richtungen = l.richtungen
	neu.knoten = l.knoten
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
	if l.art == TerrainLinie.Art.FLUSS:
		return l.radius() + 8.0
	return l.radius() + ausschlag(l.radius(), l.einstellungen.get(&"ungenau", 0.0)) + (5.0 if l.hub.count(0.0) == l.hub.size() else 10.0)


## So weit weicht der Rand einer ungenauen Strasse hoechstens nach aussen oder innen ab.
static func ausschlag(radius: float, ungenau: float) -> float:
	return minf(radius * 0.7, 2.5) * ungenau


## Mit "decken" muessen sie sich wirklich ueberlagern, sonst genuegt es, dass sich die Boeschungen treffen.
static func _beruehren_sich(a: TerrainLinie, b: TerrainLinie, decken := false) -> bool:
	if a.art == TerrainLinie.Art.REIHE or b.art == TerrainLinie.Art.REIHE:
		return false # Sie liegt auf dem Boden, ohne ihn zu aendern.
	var weit := a.radius() + b.radius() + ausschlag(a.radius(), a.einstellungen.get(&"ungenau", 0.0)) + ausschlag(b.radius(), b.einstellungen.get(&"ungenau", 0.0)) if decken else _reicht(a) + _reicht(b)
	var p := a.punkte
	var q := b.punkte
	for i in maxi(p.size() - 1, 1):
		for k in maxi(q.size() - 1, 1):
			var naechste := Geometry2D.get_closest_points_between_segments(p[i], p[mini(i + 1, p.size() - 1)], q[k], q[mini(k + 1, q.size() - 1)])
			if naechste[0].distance_to(naechste[1]) < weit:
				return true
	return false


const FELDER: Array[StringName] = [&"hoehen", &"boden_a", &"boden_b", &"boden_c", &"boden_d", &"boden_e", &"boden_f", &"hang_art", &"hang_deckung", &"gras_form", &"gras_art", &"gras_typen", &"wasser", &"wasser_soll", &"wasser_art", &"stroemung_x", &"stroemung_z", &"faelle", &"linien"]

static func _kopie(d: TerrainDaten) -> TerrainDaten:
	var k := TerrainDaten.new()
	k.groesse = d.groesse
	for was in FELDER:
		k.set(was, d.get(was).duplicate())
	return k


static func _uebernimm(d: TerrainDaten, von: TerrainDaten) -> void:
	for was in FELDER:
		d.set(was, von.get(was))


## Gibt es sie noch? Zugeschuettete Fluesse und uebermalte Strassen zaehlen nicht mehr.
static func lebt(d: TerrainDaten, l: TerrainLinie) -> bool:
	if l.art == TerrainLinie.Art.REIHE:
		var nr := d.typen.find(l.typ)
		return nr >= 0 and _finde_teil(d.objekte[nr], l.objekte.slice(0, Daten.SCHRITT)) >= 0
	var pfad := l.verlauf()
	var da := 0
	for p in pfad:
		if l.art == TerrainLinie.Art.FLUSS:
			da += int(d.wasser_bei(p) > Daten.KEIN_WASSER)
		else:
			da += int(d.boden_bei(p) == l.einstellungen[&"boden"])
	return da * 4 >= pfad.size()

#endregion

#region Kreuzungen

## Die Nummern aller Linien, die an einer Kreuzung haengen.
static func an_knoten(d: TerrainDaten, nummer: int) -> PackedInt32Array:
	var aus := PackedInt32Array()
	if nummer:
		for k in d.linien.size():
			if d.linien[k].knoten.has(nummer) and lebt(d, d.linien[k]):
				aus.append(k)
	return aus


## Wo eine Linie dieser Art an einer anderen ansetzen kann: { nr, ort } oder {}. Vorhandene Punkte gehen vor. "ausser" ist
## die Linie, die gerade bewegt wird, "knoten" die Kreuzung, die mit ihr geht.
static func anschluss_bei(d: TerrainDaten, ort: Vector2, art: TerrainLinie.Art, typ: TerrainObjektTyp = null, ausser := -1, knoten := 0) -> Dictionary:
	var aus := {}
	var naechste := INF
	for k in d.linien.size():
		var l := d.linien[k]
		if k == ausser or l.art != art or l.punkte.size() < 2 or (knoten and l.knoten.has(knoten)):
			continue
		if art == TerrainLinie.Art.REIHE and (typ == null or l.typ.gruppe() != typ.gruppe()):
			continue
		var weit := maxf(l.radius(), 0.6) + 0.4
		var umriss := Rect2(l.punkte[0], Vector2.ZERO)
		for p in l.punkte:
			umriss = umriss.expand(p)
		if not umriss.grow(weit + umriss.size.length() * 0.5).has_point(ort):
			continue
		var pfad := l.verlauf()
		var am := pfad[0]
		for s in range(1, pfad.size()):
			var hier := Geometry2D.get_closest_point_to_segment(ort, pfad[s - 1], pfad[s])
			if hier.distance_squared_to(ort) < am.distance_squared_to(ort):
				am = hier
		var ab := am.distance_to(ort)
		if ab > weit or ab >= naechste or not d.ist_auf_karte(am) or not lebt(d, l):
			continue
		naechste = ab
		var griff := maxf(1.0, l.radius() * 0.6)
		for p in l.punkte:
			if p.distance_to(am) < griff:
				griff = p.distance_to(am)
				aus = { nr = k, ort = p }
		if griff == maxf(1.0, l.radius() * 0.6):
			aus = { nr = k, ort = am }
	return aus


## Macht aus einem Ort auf einer Linie eine Kreuzung und liefert ihre Nummer. In "linien" steht danach eine Kopie der Linie mit
## diesem Punkt, ihr Verlauf bleibt genau, wie er war. Mit "nummer" bekommt sie diese, und auch alles, was dort schon haengt.
static func knuepfe(linien: Array[TerrainLinie], nr: int, ort: Vector2, nummer := 0) -> int:
	var l := linien[nr].duplicate() as TerrainLinie
	var stelle := -1
	for i in l.punkte.size():
		if l.punkte[i].distance_to(ort) < 0.02:
			stelle = i
	var knoten := l.knoten.duplicate()
	knoten.resize(l.punkte.size())
	if stelle < 0:
		var pfad := l.verlauf()
		var fein: PackedVector2Array = PackedVector2Array([pfad[0]])
		for s in range(1, pfad.size()): # Den Ort als eigenen Punkt in den Verlauf nehmen, sonst faende stellen() nur den naechsten.
			if stelle < 0 and Geometry2D.get_closest_point_to_segment(ort, pfad[s - 1], pfad[s]).distance_to(ort) < 0.02:
				stelle = fein.size()
				fein.append(ort)
			fein.append(pfad[s])
		if stelle < 0:
			return 0
		var hoeher := TerrainLinie.hub_entlang(fein, l.punkte, l.hub)
		var wo := TerrainLinie.stellen(fein, l.punkte)
		var auf_pfad := stelle
		stelle = 1
		while stelle < wo.size() - 1 and wo[stelle] <= auf_pfad:
			stelle += 1
		var punkte := l.punkte.duplicate()
		punkte.insert(stelle, ort)
		knoten.insert(stelle, 0)
		if l.ecken:
			var ecken := l.ecken.duplicate()
			ecken.insert(stelle, 0)
			l.ecken = ecken
		if l.hub:
			var hub := l.hub.duplicate()
			hub.insert(stelle, hoeher[auf_pfad] if hoeher else 0.0)
			l.hub = hub
		l.gezogen = fein
		l.punkte = punkte
	var bisher := knoten[stelle]
	if nummer == 0:
		nummer = bisher
	if nummer == 0:
		nummer = 1
		for andere in linien:
			for wert in andere.knoten:
				nummer = maxi(nummer, wert + 1)
	knoten[stelle] = nummer
	l.knoten = knoten
	linien[nr] = l
	if bisher and bisher != nummer:
		for k in linien.size():
			var i := linien[k].knoten.find(bisher)
			if i >= 0:
				linien[k] = linien[k].duplicate()
				var ihre := linien[k].knoten.duplicate()
				ihre[i] = nummer
				linien[k].knoten = ihre
	return nummer


## Haengt einen Punkt einer geaenderten Linie an eine andere, "anschluss" kommt aus anschluss_bei(). Liefert, was aendere()
## als "dazu" braucht.
static func haenge_an(d: TerrainDaten, stelle: int, neu: TerrainLinie, punkt: int, anschluss: Dictionary) -> Dictionary:
	var linien: Array[TerrainLinie] = d.linien.duplicate()
	var knoten := neu.knoten.duplicate()
	knoten.resize(neu.punkte.size())
	var nummer := knuepfe(linien, anschluss.nr, anschluss.ort, knoten[punkt])
	if nummer == 0 or (knoten.has(nummer) and knoten[punkt] != nummer):
		return {} # Zweimal dieselbe Kreuzung ergaebe eine Schlaufe.
	knoten[punkt] = nummer
	neu.knoten = knoten
	if neu.hub: # Die Hoehe gibt jetzt die andere vor.
		var hub := neu.hub.duplicate()
		hub[punkt] = 0.0
		neu.hub = hub
	var aus := {}
	for k in linien.size():
		if k != stelle and linien[k] != d.linien[k]:
			aus[k] = linien[k]
	return aus


## Dieselbe Linie ohne die Kreuzung an diesem Punkt.
static func geloest(l: TerrainLinie, punkt: int) -> TerrainLinie:
	var knoten := l.knoten.duplicate()
	knoten[punkt] = 0
	return geaendert(l, l.punkte, { &"knoten": knoten })


## Alle Linien, die sich mit dieser aendern: { Nummer: neue Linie }. An jeder Kreuzung ruecken die anderen nach.
static func mitgezogen(d: TerrainDaten, linien: Array[TerrainLinie], stelle: int, neu: TerrainLinie, weg := -1) -> Dictionary:
	var aus := { stelle: neu }
	if neu == null:
		return aus
	var alte := linien[stelle]
	for i in neu.knoten.size():
		var nummer := neu.knoten[i]
		if nummer == 0:
			continue
		var davor := alte.knoten.find(nummer)
		var gehoben := neu.hub_von(i) - alte.hub_von(davor) if davor >= 0 else 0.0
		for k in linien.size():
			if k == stelle or k == weg or not linien[k].knoten.has(nummer):
				continue
			var l: TerrainLinie = aus.get(k, linien[k])
			var m := l.knoten.find(nummer)
			if (l.punkte[m] == neu.punkte[i] and is_zero_approx(gehoben)) or not lebt(d, linien[k]):
				continue
			var punkte := l.punkte.duplicate()
			punkte[m] = neu.punkte[i]
			var hub := _voller_hub(l)
			hub[m] += gehoben
			aus[k] = geaendert(l, punkte, {}, hub)
	return aus


## Dasselbe fuer eine neue Linie, die an diesem Ort einer anderen ansetzt.
static func partner_an(linien: Array[TerrainLinie], nr: int, ort: Vector2) -> Array[Dictionary]:
	var nummer := 0
	for i in linien[nr].punkte.size():
		if linien[nr].punkte[i].distance_to(ort) < 0.02:
			nummer = linien[nr].knoten_von(i)
	var aus: Array[Dictionary] = []
	for k in linien.size():
		if k == nr or (nummer and linien[k].knoten.has(nummer)):
			aus.append({ ort = ort, pfad = linien[k].verlauf(), radius = linien[k].radius() })
	return aus


## Die Linien aus "davor", die mit dieser an einer Kreuzung haengen: { ort, pfad, radius } fuer den Pinsel.
static func partner_von(l: TerrainLinie, davor: Array[TerrainLinie]) -> Array[Dictionary]:
	var aus: Array[Dictionary] = []
	for i in l.knoten.size():
		if l.knoten[i] == 0:
			continue
		for andere in davor:
			if andere.knoten.has(l.knoten[i]):
				aus.append({ ort = l.punkte[i], pfad = andere.verlauf(), radius = andere.radius() })
	return aus

#endregion

#region Reihen

## Bringt die Linien der Reihen auf den Stand der gesetzten Teile. Fuer Reihen ohne Linie, etwa aus aelteren Karten, entsteht
## eine. Hat der Radierer eine zerteilt, wird aus jedem Rest eine eigene. "laenge_von" nennt die Laenge eines Teils.
static func ordne_reihen(d: TerrainDaten, laenge_von: Callable) -> void:
	var offen: Array[Dictionary] = [] # Zu jedem Typ die Teile, die noch zu keiner Linie gehoeren.
	for nr in d.typen.size():
		var teile := {}
		if d.typen[nr] and d.typen[nr].art == TerrainObjektTyp.Art.KETTE:
			for i in range(0, d.objekte[nr].size(), Daten.SCHRITT):
				teile[d.objekte[nr].slice(i, i + Daten.SCHRITT)] = true
		offen.append(teile)
	var linien: Array[TerrainLinie] = []
	for l in d.linien:
		if l.art != TerrainLinie.Art.REIHE:
			linien.append(l)
			continue
		var nr := d.typen.find(l.typ)
		var eigene := []
		for i in range(0, l.objekte.size(), Daten.SCHRITT):
			eigene.append(l.objekte.slice(i, i + Daten.SCHRITT))
		if nr >= 0 and eigene and eigene.all(func(teil: PackedFloat32Array) -> bool: return offen[nr].has(teil)):
			for teil: PackedFloat32Array in eigene:
				offen[nr].erase(teil)
			linien.append(l)
	for nr in d.typen.size():
		var reihe := PackedFloat32Array()
		for teil: PackedFloat32Array in offen[nr]:
			if reihe and _enden(reihe.slice(-Daten.SCHRITT))[1].distance_to(_enden(teil)[0]) > TREFFER:
				linien.append(_aus_teilen(d.typen[nr], reihe, laenge_von))
				reihe = PackedFloat32Array()
			reihe.append_array(teil)
		if reihe:
			linien.append(_aus_teilen(d.typen[nr], reihe, laenge_von))
	if linien != d.linien:
		d.linien = linien


static func _aus_teilen(typ: TerrainObjektTyp, teile: PackedFloat32Array, laenge_von: Callable) -> TerrainLinie:
	var pfad := PackedVector2Array()
	for i in range(0, teile.size(), Daten.SCHRITT):
		var enden := _enden(teile.slice(i, i + Daten.SCHRITT))
		if pfad.is_empty():
			pfad.append(enden[0])
		pfad.append(enden[1])
	return merke_reihe(typ, laenge_von.call(typ), pfad, teile)


## Anfang und Ende eines Teils.
static func _enden(teil: PackedFloat32Array) -> PackedVector2Array:
	var halb := Vector2.from_angle(teil[2]) * teil[4] * 0.5
	return PackedVector2Array([Vector2(teil[0], teil[1]) - halb, Vector2(teil[0], teil[1]) + halb])


static func merke_reihe(typ: TerrainObjektTyp, abstand: float, pfad: PackedVector2Array, teile: PackedFloat32Array) -> TerrainLinie:
	var l := TerrainLinie.new()
	l.art = TerrainLinie.Art.REIHE
	l.typ = typ
	l.objekte = teile.duplicate()
	l.gezogen = pfad if pfad.size() > 1 else _enden(teile.slice(0, Daten.SCHRITT)) # Ein Klick setzt ein einzelnes Teil.
	l.punkte = vereinfache(l.gezogen)
	l.einstellungen = { &"abstand": abstand }
	return l


## Stelle eines Teils in einer Liste oder -1.
static func _finde_teil(liste: PackedFloat32Array, teil: PackedFloat32Array) -> int:
	for i in range(0, liste.size(), Daten.SCHRITT):
		if liste[i] == teil[0] and liste[i + 1] == teil[1] and liste.slice(i, i + Daten.SCHRITT) == teil:
			return i
	return -1


## Wie aendere(), fuer Reihen: Die alten Teile verschwinden, entlang des neuen Verlaufs entstehen neue.
static func _aendere_reihe(d: TerrainDaten, stelle: int, neu: TerrainLinie, weg: int, dazu: Dictionary) -> Dictionary:
	var davor := d.lies(Rect2i(), EBENEN_REIHE)
	var linien: Array[TerrainLinie] = d.linien.duplicate()
	for k: int in dazu:
		linien[k] = dazu[k]
	var neue := mitgezogen(d, linien, stelle, neu, weg)
	var bereich := Rect2i()
	for k: int in neue.keys() + ([weg] if weg >= 0 else []):
		_nimm_teile_weg(d, linien[k])
		bereich = _vereine(bereich, _bereich_von(d, linien[k]))
	var fertig := {}
	for k: int in neue:
		if neue[k] == null:
			continue
		var l := _baue_reihe(d, neue[k], linien[k].objekte)
		if l == null:
			d.schreibe(davor)
			return {}
		fertig[k] = l
		bereich = _vereine(bereich, _bereich_von(d, l))
	var ergebnis: Array[TerrainLinie] = []
	for k in linien.size():
		if fertig.has(k):
			ergebnis.append(fertig[k])
		elif k != weg and k != stelle:
			ergebnis.append(linien[k])
	d.linien = ergebnis
	d.geaendert = true
	davor.bereich = bereich
	return { vorher = davor, nachher = d.lies(bereich, EBENEN_REIHE), bereich = bereich, ebenen = EBENEN_REIHE, stelle = ergebnis.find(fertig.get(stelle)) }


## Setzt die Teile einer Reihe neu. "vorbild" sind die bisherigen, damit Groessen und Modelle bleiben. Liefert die fertige
## Linie oder null, wenn sich nichts setzen liess. d.linien ist danach leer.
static func _baue_reihe(d: TerrainDaten, neu: TerrainLinie, vorbild: PackedFloat32Array) -> TerrainLinie:
	var pinsel: RefCounted = load("res://addons/terrain_editor/terrain_pinsel.gd").new()
	pinsel.werkzeug = pinsel.Werkzeug.REIHE
	pinsel.typ = neu.typ
	pinsel.abstand = neu.einstellungen[&"abstand"]
	pinsel.reihen_vorbild = vorbild
	pinsel.verbinder = neu.verbinder
	pinsel.richtungen = neu.richtungen
	pinsel.feste_enden = Vector2i(neu.knoten_von(0), neu.knoten_von(neu.punkte.size() - 1))
	var pfad := neu.verlauf()
	d.linien = [] as Array[TerrainLinie]
	pinsel.beginne(d, pfad[0])
	pinsel.linie(pfad)
	pinsel.beende()
	if d.linien.is_empty():
		return null
	var fertig := d.linien[0]
	# Die Punkte bleiben, wie sie gesetzt wurden. Nur Enden, die an einer anderen Reihe eingerastet sind, gehen mit.
	var enden := [fertig.gezogen[0], fertig.gezogen[-1]]
	fertig.punkte = neu.punkte.duplicate()
	fertig.ecken = neu.ecken
	fertig.knoten = neu.knoten
	fertig.hub = neu.hub
	if neu.gezogen.is_empty():
		fertig.punkte[0] = enden[0]
		fertig.punkte[-1] = enden[1]
		fertig.gezogen = PackedVector2Array()
	return fertig


static func _nimm_teile_weg(d: TerrainDaten, l: TerrainLinie) -> void:
	var nr := d.typen.find(l.typ)
	if nr < 0:
		return
	var weg := {}
	for i in range(0, l.objekte.size(), Daten.SCHRITT):
		weg[l.objekte.slice(i, i + Daten.SCHRITT)] = true
	var bleibt := PackedFloat32Array()
	for i in range(0, d.objekte[nr].size(), Daten.SCHRITT):
		var teil := d.objekte[nr].slice(i, i + Daten.SCHRITT)
		if not weg.has(teil):
			bleibt.append_array(teil)
	d.objekte[nr] = bleibt


static func _bereich_von(d: TerrainDaten, l: TerrainLinie) -> Rect2i:
	var r := Rect2i()
	for p in l.verlauf():
		r = _vereine(r, d.bereich_um(p, 1.0))
	return r

#endregion
