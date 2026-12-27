extends RefCounted
## Ordnet die Stroemung verbundener Fluesse. Jeder Strich kennt nur seine eigene Richtung, auf ebenem Boden also die, in
## der gezogen wurde. Muendet er in andere Fluesse, liefe das Wasser sonst an manchen Stellen gegeneinander.
##
## Das Wasser eines Netzes wird in meterbreite Abschnitte zerlegt. Quellen sind der Fuss von Wasserfaellen und Flussanfaenge,
## Ausgaenge die Kante des naechsten Falls, Seen und Flussenden. Daraus folgt fuer jeden Abschnitt, wohin er fliesst.

const Daten := preload("terrain_daten.gd")
const STUFE := 0.45 ## Groessere Spruenge des Spiegels trennen zwei Netze, dort ist ein Wasserfall.
const GERADE := 5 ## Laenge eines Schritts zum Nachbarn, schraeg sind es 7.
const BAND := 10 ## Laenge eines Abschnitts, das ist ein Meter.
const GEFAELLE := 0.03 ## Ab hier entscheidet das Gefaelle und nicht das Netz.

var _d: TerrainDaten
var _n: int
var _schritte: Array[Vector2i]
var _gemerkte := {} ## Punkt -> seine Nachbarn im Wasser.
var _abstand := PackedInt32Array() ## Weg zur Wurzel des Netzes, -1 ausserhalb.
var _knoten := PackedInt32Array() ## Nummer des Abschnitts, -1 ausserhalb.
var _zellen: Array[PackedInt32Array] = [] ## Je Abschnitt seine Punkte, von der Wurzel weg geordnet.
var _eltern: Array[PackedInt32Array] = [] ## Angrenzende Abschnitte zur Wurzel hin.
var _kinder: Array[PackedInt32Array] = [] ## Und von ihr weg.
var _breite := 0.0 ## Uebliche Breite der Fluesse im Netz.
var _bis := PackedInt32Array() ## Je Abschnitt, wie weit es hinter ihm von der Wurzel weg noch geht.


## Ordnet alle Netze, zu denen die Punkte "start" gehoeren. "enden" sind Anfang und Ende des neuen Strichs. Liefert den
## veraenderten Bereich.
static func ordne(daten: TerrainDaten, start: PackedInt32Array, enden: PackedVector2Array, radius: float) -> Rect2i:
	var netz := new()
	netz._d = daten
	netz._n = daten.punkte()
	for z in [-1, 0, 1]:
		for x in [-1, 0, 1]:
			if x != 0 or z != 0:
				netz._schritte.append(Vector2i(x, z))
	var aus := Rect2i()
	var erledigt := {}
	for i in start:
		if erledigt.has(i) or not netz._ist_fluss(i):
			continue
		var liste := netz._breite_aus(netz._breite_aus(i)[-1]) # Vom aeussersten Punkt aus, dann ist die Wurzel ein Ende.
		for k in liste:
			erledigt[k] = true
		var r := netz._ordne_netz(liste, enden, radius)
		if r.has_area():
			aus = aus.merge(r) if aus.has_area() else r
	return aus


func _ist_fluss(i: int) -> bool:
	return _d.wasser[i] > _d.hoehen[i] and _d.wasser_art[i] == Daten.Wasserart.FLUSS


## Hoehen und Wasser bleiben beim Ordnen, wie sie sind. Darum wird jeder Punkt nur einmal gerechnet und dann nachgeschlagen.
func _nachbarn(i: int) -> PackedInt32Array:
	var gemerkt: Variant = _gemerkte.get(i)
	if gemerkt != null:
		return gemerkt
	var aus := PackedInt32Array()
	var x := i % _n
	var z := i / _n
	var wasser := _d.wasser
	var hoehen := _d.hoehen
	var hier := wasser[i]
	for s in _schritte:
		if x + s.x >= 0 and x + s.x < _n and z + s.y >= 0 and z + s.y < _n:
			var k := i + s.y * _n + s.x
			if wasser[k] > hoehen[k] and absf(wasser[k] - hier) < STUFE:
				aus.append(k)
	_gemerkte[i] = aus
	return aus


## Alle verbundenen Flusspunkte, nach ihrem Weg vom Start geordnet.
func _breite_aus(start: int) -> PackedInt32Array:
	_abstand.resize(_n * _n)
	_abstand.fill(-1)
	var liste := PackedInt32Array()
	var faecher := { 0: PackedInt32Array([start]) }
	_abstand[start] = 0
	var weit := 0
	var letzte := 0
	while weit <= letzte:
		for i: int in faecher.get(weit, PackedInt32Array()):
			if _abstand[i] != weit:
				continue # Inzwischen auf kuerzerem Weg erreicht.
			liste.append(i)
			for k in _nachbarn(i):
				var neu := weit + (GERADE if absi(k - i) in [1, _n] else 7)
				if (_abstand[k] < 0 or neu < _abstand[k]) and _ist_fluss(k):
					_abstand[k] = neu
					if not faecher.has(neu):
						faecher[neu] = PackedInt32Array()
					faecher[neu].append(k)
					letzte = maxi(letzte, neu)
		faecher.erase(weit)
		weit += 1
	return liste


func _zerlege(liste: PackedInt32Array) -> void:
	_knoten.resize(_n * _n)
	_knoten.fill(-1)
	_zellen.clear()
	_eltern.clear()
	_kinder.clear()
	for start in liste:
		if _knoten[start] >= 0:
			continue
		var nr := _zellen.size()
		var band := _abstand[start] / BAND
		var zellen := PackedInt32Array([start])
		var eltern := {}
		_knoten[start] = nr
		var k := 0
		while k < zellen.size():
			for j in _nachbarn(zellen[k]):
				if _abstand[j] < 0:
					continue
				if _abstand[j] / BAND == band and _knoten[j] < 0:
					_knoten[j] = nr
					zellen.append(j)
				elif _abstand[j] / BAND == band - 1:
					eltern[_knoten[j]] = true
			k += 1
		_zellen.append(zellen)
		_eltern.append(PackedInt32Array(eltern.keys()))
		_kinder.append(PackedInt32Array())
		for e: int in eltern:
			_kinder[e].append(nr)
	var breiten := PackedInt32Array()
	for zellen in _zellen:
		breiten.append(zellen.size())
	breiten.sort()
	_breite = breiten[breiten.size() / 2] * Daten.ZELLE * Daten.ZELLE / (BAND * 0.1)
	_bis.resize(_zellen.size())
	for nr in range(_zellen.size() - 1, -1, -1):
		_bis[nr] = _abstand[_zellen[nr][0]] / BAND
		for k in _kinder[nr]:
			_bis[nr] = maxi(_bis[nr], _bis[k])


## Fluesse, die hier von der Wurzel weg weitergehen, der laengste zuerst. Kleine Ausbuchtungen des Ufers zaehlen nicht.
func _arme(nr: int) -> Array:
	var aus := Array(_kinder[nr])
	aus.sort_custom(func(p: int, q: int) -> bool: return _bis[p] > _bis[q])
	return aus.filter(func(k: int) -> bool: return k == aus[0] or _bis[k] - _abstand[_zellen[nr][0]] / BAND > maxf(_breite * 0.8, 2.0))


## Richtung von der Wurzel weg.
func _weg_von_wurzel(i: int) -> Vector2:
	var aus := Vector2.ZERO
	for k in _nachbarn(i):
		if _abstand[k] >= 0:
			aus += Vector2(k % _n - i % _n, k / _n - i / _n).normalized() * (_abstand[k] - _abstand[i])
	return aus.normalized()


func _ort(i: int) -> Vector2:
	return Vector2(i % _n, i / _n) * Daten.ZELLE - Vector2.ONE * _d.groesse * 0.5


## Abschnitte im Umkreis, je mit der Zahl der Schritte dorthin.
func _umkreis(nr: int, weite: int) -> Dictionary:
	var aus := { nr: 0 }
	var offen := [nr]
	while offen:
		var k: int = offen.pop_front()
		if aus[k] < weite:
			for j in _eltern[k] + _kinder[k]:
				if not aus.has(j):
					aus[j] = aus[k] + 1
					offen.append(j)
	return aus


## Fliesst es bisher zu diesem Ende hin (> 0) oder von ihm weg (< 0)?
func _fliesst_hin(nr: int) -> float:
	var summe := 0.0
	var alles := 0.0
	var umkreis := _umkreis(nr, 7)
	for k: int in umkreis:
		var hin := 1.0 if k < nr or (k == nr and nr > 0) else -1.0
		for i in _zellen[k]:
			var v := _d.stroemung_an(i)
			summe += v.dot(_weg_von_wurzel(i)) * hin
			alles += v.length()
	return summe / alles if alles > 0.0 else 0.0


## Quellen und Ausgaenge des Netzes: { knoten, gibt (1 Quelle, -1 Ausgang, 0 offen), fest, see, neu, kurz }.
func _suche_enden(striche: PackedVector2Array, radius: float) -> Array[Dictionary]:
	var aus: Array[Dictionary] = []
	for i in range(0, _d.faelle.size(), 4):
		var a := Vector2(_d.faelle[i], _d.faelle[i + 1])
		var b := Vector2(_d.faelle[i + 2], _d.faelle[i + 3])
		var vorn := TerrainDaten.sprungrichtung(a, b)
		for seite: float in [1.0, -1.0]: # Am Fuss kommt Wasser an, oben verlaesst es das Netz.
			for weite: float in [0.8, 1.3, 1.8, 2.3]:
				var ort := (a + b) * 0.5 + vorn * weite * seite
				var hier := _d._naechster_punkt(ort) if _d.ist_auf_karte(ort) else -1
				if hier < 0 or _knoten[hier] < 0:
					continue
				var drueben := _d.wasser_bei((a + b) * 0.5 - vorn * 1.3 * seite)
				if drueben > Daten.KEIN_WASSER and (drueben - _d.wasser[hier]) * seite > STUFE:
					aus.append({ knoten = _knoten[hier], gibt = seite, fest = true, see = false, neu = false })
				break
	# Seen und Meer: je zusammenhaengendem Rand eine Muendung.
	var rand := {}
	for nr in _zellen.size():
		for i in _zellen[nr]:
			for k in _nachbarn(i):
				if _d.wasser_art[k] != Daten.Wasserart.FLUSS:
					rand[nr] = rand.get(nr, 0) + 1
	while rand:
		var gruppe: Array = [rand.keys()[0]]
		var bester: int = gruppe[0]
		var zahl: int = rand[bester]
		rand.erase(bester)
		while gruppe:
			for j: int in _umkreis(gruppe.pop_back(), 2):
				if rand.has(j):
					if rand[j] > zahl:
						zahl = rand[j]
						bester = j
					rand.erase(j)
					gruppe.append(j)
		aus.append({ knoten = bester, gibt = _vorzeichen(_fliesst_hin(bester)), fest = false, see = true, neu = false })
	# Enden im Land.
	var spitzen := { 0: INF } # Mit der Laenge bis zur naechsten Muendung.
	var offen := [[0, -INF]]
	var gesehen := {}
	while offen:
		var stelle: Array = offen.pop_back()
		var nr: int = stelle[0]
		if gesehen.has(nr):
			continue
		gesehen[nr] = true
		var hier := _abstand[_zellen[nr][0]] / BAND
		if _kinder[nr].is_empty() and nr > 0:
			spitzen[nr] = hier - stelle[1]
		var arme := _arme(nr)
		if arme.size() > 1:
			spitzen[0] = minf(spitzen[0], hier)
		for k: int in arme:
			offen.append([k, float(hier) if arme.size() > 1 else stelle[1]])
	for nr: int in spitzen:
		var nah := _umkreis(nr, ceili(radius + 3.0))
		if aus.any(func(e: Dictionary) -> bool: return nah.has(e.knoten)):
			continue
		var ort := _ort(_zellen[nr][0])
		var neu := false
		for p in striche:
			neu = neu or p.distance_to(ort) < radius + 2.0
		aus.append({ knoten = nr, gibt = _vorzeichen(_fliesst_hin(nr)), fest = false, see = false, neu = neu, kurz = spitzen[nr] < _breite * 1.4 })
	return aus


static func _vorzeichen(hin: float) -> float:
	return -1.0 if hin > 0.1 else 1.0 if hin < -0.1 else 0.0


## Ohne Quelle oder ohne Ausgang ginge die Rechnung nicht auf. Dann gibt das zuletzt gemalte Ende nach.
func _ergaenze(enden: Array[Dictionary]) -> bool:
	for gesucht: float in [-1.0, 1.0]:
		if enden.any(func(e: Dictionary) -> bool: return e.gibt == gesucht):
			continue
		var frei := enden.filter(func(e: Dictionary) -> bool: return not e.fest)
		if frei.is_empty():
			return false
		var fest := enden.filter(func(e: Dictionary) -> bool: return e.fest)
		var wert := func(e: Dictionary) -> float:
			var aus := (1000.0 if e.gibt == 0.0 else 0.0) + (500.0 if e.neu else 0.0) + (250.0 if e.see and gesucht < 0.0 else 0.0)
			for f: Dictionary in fest: # Sonst das Ende, das am weitesten von den Wasserfaellen weg ist.
				aus += absf(_abstand[_zellen[f.knoten][0]] - _abstand[_zellen[e.knoten][0]]) * 0.01
			return aus
		frei.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return wert.call(p) > wert.call(q))
		frei[0].gibt = gesucht
	for e in enden:
		if e.gibt == 0.0:
			e.gibt = -1.0
	return enden.any(func(e: Dictionary) -> bool: return e.gibt > 0.0) and enden.any(func(e: Dictionary) -> bool: return e.gibt < 0.0)


func _ordne_netz(liste: PackedInt32Array, striche: PackedVector2Array, radius: float) -> Rect2i:
	_zerlege(liste)
	var enden := _suche_enden(striche, radius)
	# Ein kurzer Stummel neben einer Muendung ist nur dann ein Ausgang, wenn es keinen richtigen gibt.
	if enden.any(func(e: Dictionary) -> bool: return e.gibt < 0.0 and not e.get("kurz", false)):
		enden = enden.filter(func(e: Dictionary) -> bool: return e.gibt > 0.0 or not e.get("kurz", false))
	if enden.size() < 2 or not _ergaenze(enden):
		return Rect2i()
	# Ab hier zaehlt der Weg von einem Ausgang aus. So laufen an einer Muendung alle Arme in den gemeinsamen Fluss.
	var orte := enden.map(func(e: Dictionary) -> int: return _zellen[e.knoten][0])
	var ausgang: int = range(enden.size()).filter(func(k: int) -> bool: return enden[k].gibt < 0.0)[0]
	_zerlege(_breite_aus(orte[ausgang]))
	# Was die Quellen liefern, verteilt sich auf die Ausgaenge. Von aussen nach innen aufsummiert ergibt das den Durchfluss
	# jedes Abschnitts zur Wurzel hin, negativ fliesst er von ihr weg.
	var quellen := enden.filter(func(e: Dictionary) -> bool: return e.gibt > 0.0).size()
	var durchfluss := PackedFloat32Array()
	durchfluss.resize(_zellen.size())
	for k in enden.size():
		durchfluss[_knoten[orte[k]]] += 1.0 / quellen if enden[k].gibt > 0.0 else -1.0 / (enden.size() - quellen)
	for nr in range(_zellen.size() - 1, 0, -1):
		for e in _eltern[nr]:
			durchfluss[e] += durchfluss[nr] / _eltern[nr].size()
	# Die Wurzel hat niemanden mehr ueber sich, fuer sie gilt die Richtung der Abschnitte daneben.
	if _kinder[0]:
		durchfluss[0] = durchfluss[_arme(0)[0]]

	# In einem Lauf gilt die gemeinsame Richtung seines Abschnitts. Rund um Muendungen und Gabelungen gibt es keine,
	# dort wird spaeter zwischen den angrenzenden Armen ueberblendet.
	var muendung := {}
	for nr in _zellen.size():
		if _arme(nr).size() > 1:
			muendung.merge(_umkreis(nr, ceili(_breite * 0.7)))
	for ort in orte:
		for k: int in _umkreis(_knoten[ort], 2):
			muendung.erase(k)
	var gemeinsam := PackedVector2Array()
	for nr in _zellen.size():
		var summe := Vector2.ZERO
		for i in _zellen[nr]:
			summe += _weg_von_wurzel(i) * -signf(durchfluss[nr])
		gemeinsam.append(Vector2.ZERO if absf(durchfluss[nr]) < 0.01 else summe.normalized())
	# Quellen und Ausgaenge liegen mitten im Wasser. Bis zum Ufer dahinter gilt die Richtung, die ein Stueck davor herrscht.
	var weite := ceili(_breite * 0.6) + 1
	for ort in orte:
		var umkreis := _umkreis(_knoten[ort], weite)
		var summe := Vector2.ZERO
		for k: int in umkreis:
			summe += gemeinsam[k] if umkreis[k] == weite else Vector2.ZERO
		if summe != Vector2.ZERO:
			for k: int in umkreis:
				if umkreis[k] < weite and not muendung.has(k):
					gemeinsam[k] = summe.normalized()
	var neu := {}
	var offen := {}
	var still := {} # Sackgassen: Hier steht das Wasser fast und gibt an Muendungen keine Richtung vor.
	for nr in _zellen.size():
		for i in _zellen[nr]:
			var v := _d.stroemung_an(i)
			if v == Vector2.ZERO or not (gemeinsam[nr] == Vector2.ZERO or muendung.has(nr) or v.dot(gemeinsam[nr]) < 0.0):
				continue # Fliesst schon richtig.
			if absf(_faellt(i, v)) > GEFAELLE:
				continue
			if gemeinsam[nr] == Vector2.ZERO:
				neu[i] = v * 0.15
				still[i] = true
			elif muendung.has(nr):
				offen[i] = v.length()
			elif v.dot(gemeinsam[nr]) < 0.0:
				neu[i] = -v
	_blende_ueber(offen, neu, still)
	_drehe_im_see(neu)
	if neu.is_empty():
		return Rect2i()
	var aus := Rect2i()
	for i: int in neu:
		_d.setze_stroemung(i, neu[i])
		var p := Vector2i(i % _n, i / _n)
		aus = aus.expand(p).expand(p + Vector2i.ONE) if aus.has_area() else Rect2i(p, Vector2i.ONE)
	return aus


## Fuellt die Punkte "offen" (mit ihrem bisherigen Tempo) aus der Stroemung ringsum: erst vom Rand nach innen, dann glatt.
func _blende_ueber(offen: Dictionary, neu: Dictionary, still: Dictionary) -> void:
	var fertig := {}
	var rest := offen.keys()
	while rest:
		var schicht := {}
		var bleibt := []
		for i: int in rest:
			var summe := Vector2.ZERO
			for k in _nachbarn(i):
				if fertig.has(k):
					summe += fertig[k]
				elif not offen.has(k) and not still.has(k):
					summe += neu.get(k, _d.stroemung_an(k))
			if summe.length() > 0.01:
				schicht[i] = summe.normalized()
			else:
				bleibt.append(i)
		if schicht.is_empty():
			break
		fertig.merge(schicht)
		rest = bleibt
	for durchgang in 14:
		var glatt := {}
		for i: int in fertig:
			var summe: Vector2 = fertig[i]
			var zahl := 1
			for k in _nachbarn(i):
				if fertig.has(k):
					summe += fertig[k]
				elif offen.has(k) or still.has(k) or not _ist_fluss(k):
					continue
				else:
					summe += (neu.get(k, _d.stroemung_an(k)) as Vector2).normalized()
				zahl += 1
			glatt[i] = summe / zahl
		fertig = glatt
	for i: int in fertig:
		# Wo sich Arme treffen, wird es etwas ruhiger, aber nie ganz still.
		neu[i] = (fertig[i] as Vector2).normalized() * offen[i] * clampf((fertig[i] as Vector2).length() * 1.2, 0.3, 1.0)


## In Seen laeuft die Stroemung eines Flusses noch ein paar Meter aus. Dreht er sich, muss sie mit.
func _drehe_im_see(neu: Dictionary) -> void:
	var rand := []
	for i: int in neu:
		if (neu[i] as Vector2).dot(_d.stroemung_an(i)) < 0.0:
			rand.append(i)
	while rand:
		for k in _nachbarn(rand.pop_back()):
			if not neu.has(k) and _abstand[k] < 0 and not _ist_fluss(k) and _d.stroemung_an(k) != Vector2.ZERO:
				neu[k] = -_d.stroemung_an(k)
				rand.append(k)


## Gefaelle des Wasserspiegels in diese Richtung.
func _faellt(i: int, v: Vector2) -> float:
	var weg := v.normalized() * 1.5
	var vorn := _d.wasser_bei(_ort(i) + weg) - _d.wasser[i]
	var hinten := _d.wasser_bei(_ort(i) - weg) - _d.wasser[i]
	# Springt der Spiegel auf beiden Seiten, ist es kein Wasserfall, sondern ein steiler Lauf.
	if absf(vorn) > STUFE and absf(hinten) > STUFE and absf(vorn) < 10.0 and absf(hinten) < 10.0 and vorn * hinten < 0.0:
		return (hinten - vorn) / 3.0
	return ((hinten if absf(hinten) <= STUFE else 0.0) - (vorn if absf(vorn) <= STUFE else 0.0)) / 3.0
