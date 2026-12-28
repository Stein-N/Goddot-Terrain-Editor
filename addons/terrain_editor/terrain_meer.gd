extends RefCounted
## Alles, was die Wellen am Meer brauchen: wie weit jeder Punkt vom Ufer weg ist und wie weit das Wasser den Strand
## hinauflaufen darf. Die Wellen selbst stehen doppelt da, hier fuer Schwimmer und in shader/meer.gdshaderinc fuers Bild.

const Daten := preload("terrain_daten.gd")
const WEIT := 24 ## Weiter draussen richten sich die Wellen nicht mehr nach dem Ufer, in Metern.
const AUFLAUF := 6.0 ## So weit laeuft Wasser hoechstens ueber den Strand, siehe meer.gdshaderinc.
const MUENDUNG := 12.0 ## Zu Fluessen und Seen hin laufen die Wellen auf so vielen Metern aus.
const LAND := -1.0
const GIPFEL := 1.2 ## So viel mal die Wellenhoehe laeuft das Wasser am Ufer auf.

var land_weg := PackedFloat32Array() ## Je Rasterpunkt der Weg bis zur Uferlinie, wo das Wasser hinkommt, sonst LAND.
var land_grat := PackedFloat32Array() ## Der hoechste Boden auf diesem Weg. Dahinter liegt nichts trocken, was tiefer ist.
var land_spiegel := PackedFloat32Array() ## Spiegel des Meers, von dem es kommt.
var land_kraft := PackedFloat32Array()

var _wasser := PackedFloat32Array() ## Wie es beim Messen war.
var _art := PackedByteArray() ## Ebenso.
var _n := 0
var _halb := 0.0
var _m := 0 ## Punkte je Seite des groben Rasters, ein Punkt je Meter.
var _rand := 0 ## Soviel davon liegt auf den Nachbarkarten.
var _abstand := PackedFloat32Array()
var _kraft := PackedFloat32Array()
var _hat_muendung := false ## Sonst ist _kraft ueberall 1.

var _schritt := 0 ## Wie weit die Messung ist, siehe weiter().
var _quelle := {} ## Woraus gemessen wird: { d, hoch, nebenan, nachbarn }. Leer, wenn alles fertig ist.
var _fluss := PackedFloat32Array() ## Abstand zu Fluessen und Seen, nur waehrend der Messung.
var _ufer := PackedInt32Array() ## Die Punkte am Ufer, ebenso.
var _zahl := Vector2i.ZERO ## Wie viele Punkte Meer und wie viele anderes Wasser sind.


## Null, wenn es auf der Karte kein Meer gibt. "nebenan" liefert zu einem Ort neben der Karte (Boden, Spiegel, Art), leer
## ohne Nachbarn. Liegen sie genau im Raster, geht es viel schneller mit "nachbarn", je { daten, ab }: "ab" ist ihre Ecke in
## Metern ab der eigenen. "hoch" ist, wie weit ueber den Spiegel Wellen steigen.
static func suche(d: TerrainDaten, hoch: float, nebenan := Callable(), nachbarn: Array[Dictionary] = []) -> RefCounted:
	var aus := beginne(d, hoch, nebenan, nachbarn)
	while aus and aus.weiter():
		pass
	return aus if aus and aus.ist_meer() else null


## Wie suche(), aber nur der Anfang. Danach weiter() aufrufen, bis es falsch liefert, und mit ist_meer() nachsehen, ob es
## ueberhaupt eines gibt. So verteilt sich die Messung auf mehrere Bilder. "d" darf sich dabei nicht aendern.
static func beginne(d: TerrainDaten, hoch: float, nebenan := Callable(), nachbarn: Array[Dictionary] = []) -> RefCounted:
	if d.wasser.is_empty() or hoch <= 0.0 or d.wasser_art.count(Daten.Wasserart.MEER) == 0:
		return null
	var aus: RefCounted = load("res://addons/terrain_editor/terrain_meer.gd").new()
	aus._n = d.punkte()
	aus._wasser = d.wasser.duplicate() # Sonst zeigte es auf die Karte und aenderte sich mit ihr.
	aus._art = d.wasser_art.duplicate()
	aus._halb = d.groesse * 0.5
	aus._quelle = { d = d, hoch = hoch, nebenan = nebenan, nachbarn = nachbarn }
	return aus


## Der naechste Schritt der Messung. Liefert, ob noch etwas zu tun ist.
func weiter() -> bool:
	if _quelle.is_empty():
		return false
	match _schritt:
		0: _lies_karten(_quelle.d, _quelle.nebenan, _quelle.nachbarn)
		1: _breite_aus(_abstand, WEIT)
		2: _glaette()
		3: _miss_muendung()
		4: _suche_ufer(_quelle.d)
		5: _folge_dem_strand(_quelle.d, _quelle.hoch)
	_schritt += 1
	if _schritt > 5 or not ist_meer():
		_quelle = {}
		_fluss.clear()
		_ufer.clear()
	return not _quelle.is_empty()


func ist_meer() -> bool:
	return _zahl.x > 0


#region Felder

## Wo Land ist, wo Meer und wo anderes Wasser.
func _lies_karten(d: TerrainDaten, nebenan: Callable, nachbarn: Array[Dictionary]) -> void:
	_rand = WEIT if nebenan.is_valid() or nachbarn else 0
	_m = d.groesse + 1 + _rand * 2
	var fluss := PackedFloat32Array()
	_abstand.resize(_m * _m)
	_abstand.fill(INF)
	fluss.resize(_m * _m)
	fluss.fill(INF)
	var h := d.hoehen
	var w := d.wasser
	var arten := d.wasser_art
	var zahl := _lies_nachbarn(d.groesse, nachbarn, fluss)
	var meer := zahl.x
	var anderes := zahl.y
	for z in _m:
		var zeile := z - _rand
		var drin := zeile >= 0 and zeile <= d.groesse
		var von := zeile * 2 * _n
		var trocken := drin and w.slice(von, von + _n).count(Daten.KEIN_WASSER) == _n
		for x in _m:
			var spalte := x - _rand
			var boden: float
			var spiegel: float
			var art: int
			if drin and spalte >= 0 and spalte <= d.groesse:
				if trocken:
					_abstand[z * _m + x] = 0.0
					continue
				var i := von + spalte * 2
				boden = h[i]
				spiegel = w[i]
				art = arten[i]
			elif nachbarn:
				continue
			else:
				var dort: Vector3 = nebenan.call(Vector2(spalte - _halb, zeile - _halb))
				if dort.z < 0.0:
					continue # Hier endet die Welt, das ist kein Ufer.
				boden = dort.x
				spiegel = dort.y
				art = int(dort.z)
			if spiegel <= boden:
				_abstand[z * _m + x] = 0.0
			elif art == Daten.Wasserart.MEER:
				meer += 1
			else:
				fluss[z * _m + x] = 0.0
				anderes += 1
	_zahl = Vector2i(meer, anderes)
	_fluss = fluss


## Zu Fluessen und Seen hin laufen die Wellen aus.
func _miss_muendung() -> void:
	var fluss := _fluss
	_kraft.resize(_m * _m)
	_kraft.fill(1.0)
	_hat_muendung = _zahl.y > 0
	if _hat_muendung:
		_breite_aus(fluss, MUENDUNG)
		for i in fluss.size():
			if fluss[i] < MUENDUNG:
				_kraft[i] = smoothstep(1.5, MUENDUNG, fluss[i])


## Traegt den Streifen auf den Nachbarkarten ein, zeilenweise statt Punkt fuer Punkt. Liefert, wie viele Punkte dort Meer
## und wie viele anderes Wasser sind.
func _lies_nachbarn(groesse: int, nachbarn: Array[Dictionary], fluss: PackedFloat32Array) -> Vector2i:
	var zahl := Vector2i.ZERO
	var fertig := PackedByteArray() # Wo zwei sich beruehren, gilt die erste.
	if nachbarn:
		fertig.resize(_m * _m)
	for nb in nachbarn:
		var d: TerrainDaten = nb.daten
		var n := d.punkte()
		var h := d.hoehen
		var w := d.wasser
		var arten := d.wasser_art
		var ab: Vector2i = nb.ab + Vector2i.ONE * _rand
		for z in range(maxi(ab.y, 0), mini(ab.y + d.groesse, _m - 1) + 1):
			var drin := z >= _rand and z <= _rand + groesse
			var von := (z - ab.y) * 2 * n
			var trocken := w.is_empty() or w.slice(von, von + n).count(Daten.KEIN_WASSER) == n
			for x in range(maxi(ab.x, 0), mini(ab.x + d.groesse, _m - 1) + 1):
				if drin and x >= _rand and x <= _rand + groesse:
					continue
				var k := z * _m + x
				if fertig[k]:
					continue
				fertig[k] = 1
				var i := von + (x - ab.x) * 2
				if trocken or w[i] <= h[i]:
					_abstand[k] = 0.0
				elif arten and arten[i] == Daten.Wasserart.MEER:
					zahl.x += 1
				else:
					fluss[k] = 0.0
					zahl.y += 1
	return zahl


## Muss nach einer Aenderung in diesem Bereich neu gemessen werden? Nur wo Meer in der Naehe ist. Huegel im Land, Seen und
## Fluesse weiter weg gehen es nichts an.
func betrifft(d: TerrainDaten, bereich: Rect2i) -> bool:
	if _wasser.size() != d.wasser.size():
		return true
	var weit := bereich.grow(roundi(MUENDUNG / Daten.ZELLE) + 2).intersection(d.alles())
	# Am Rand zaehlt auch das Meer nebenan, das ist von hier aus nicht zu sehen.
	var nah := _rand > 0 and not d.alles().encloses(bereich.grow(roundi(WEIT / Daten.ZELLE) + 2))
	for z in range(weit.position.y, weit.end.y):
		var von := z * _n + weit.position.x
		var bis := z * _n + weit.end.x
		if _art.slice(von, bis).count(Daten.Wasserart.MEER) or d.wasser_art.slice(von, bis).count(Daten.Wasserart.MEER):
			nah = true
			break
	if not nah:
		return false
	for z in range(bereich.position.y, bereich.end.y):
		var von := z * _n + bereich.position.x
		var bis := z * _n + bereich.end.x
		for feld: PackedFloat32Array in [_wasser, d.wasser]:
			var stueck := feld.slice(von, bis)
			if stueck.count(Daten.KEIN_WASSER) < stueck.size():
				return true
		var strand := land_weg.slice(von, bis)
		if strand.count(LAND) < strand.size():
			return true
	return false


## Traegt von allen Punkten mit 0 aus den Abstand ein, hoechstens "weit".
func _breite_aus(feld: PackedFloat32Array, weit: float) -> void:
	const SCHRAEG := 1.4142
	for z in _m:
		for x in _m:
			var i := z * _m + x
			var a := feld[i]
			if a == 0.0:
				continue
			if x > 0: a = minf(a, feld[i - 1] + 1.0)
			if z > 0:
				a = minf(a, feld[i - _m] + 1.0)
				if x > 0: a = minf(a, feld[i - _m - 1] + SCHRAEG)
				if x < _m - 1: a = minf(a, feld[i - _m + 1] + SCHRAEG)
			feld[i] = a
	for z in range(_m - 1, -1, -1):
		for x in range(_m - 1, -1, -1):
			var i := z * _m + x
			var a := feld[i]
			if a == 0.0:
				continue
			if x < _m - 1: a = minf(a, feld[i + 1] + 1.0)
			if z < _m - 1:
				a = minf(a, feld[i + _m] + 1.0)
				if x < _m - 1: a = minf(a, feld[i + _m + 1] + SCHRAEG)
				if x > 0: a = minf(a, feld[i + _m - 1] + SCHRAEG)
			feld[i] = minf(a, weit)


## Rundet die Ecken, die das Messen in acht Richtungen hinterlaesst. Der erste Punkt im Wasser liegt im Mittel einen halben
## Meter vom Ufer.
func _glaette() -> void:
	var alt := _abstand.duplicate()
	for z in range(1, _m - 1):
		for x in range(1, _m - 1):
			var i := z * _m + x
			if alt[i] > 0.0 and alt[i] < WEIT:
				_abstand[i] = maxf(alt[i] * 0.4 + (alt[i - 1] + alt[i + 1] + alt[i - _m] + alt[i + _m]) * 0.15 - 0.5, 0.0)


## Geht vom Wasser aus ueber den Strand, bis er zu hoch oder zu weit weg ist.
func _suche_ufer(d: TerrainDaten) -> void:
	land_weg.resize(_n * _n)
	land_weg.fill(LAND)
	land_grat.resize(_n * _n)
	land_spiegel.resize(_n * _n)
	land_kraft.resize(_n * _n)
	var h := d.hoehen
	var w := d.wasser
	var arten := d.wasser_art
	var neu := PackedInt32Array()
	for z in _n:
		if w.slice(z * _n, z * _n + _n).count(Daten.KEIN_WASSER) == _n:
			continue
		for x in _n:
			var i := z * _n + x
			if w[i] > h[i] and arten[i] == Daten.Wasserart.MEER and ((x > 0 and w[i - 1] <= h[i - 1]) or (x < _n - 1 and w[i + 1] <= h[i + 1]) or (z > 0 and w[i - _n] <= h[i - _n]) or (z < _n - 1 and w[i + _n] <= h[i + _n])):
				neu.append(i)
				land_spiegel[i] = w[i]
				land_grat[i] = w[i]
				land_kraft[i] = werte_an(x, z).y
	_ufer = neu


func _folge_dem_strand(d: TerrainDaten, hoch: float) -> void:
	var h := d.hoehen
	var w := d.wasser
	var hoechstens := hoch * GIPFEL + 0.1 # Etwas mehr, damit die Flaeche nie im Sand endet.
	var neu := _ufer.duplicate()
	while neu:
		var jetzt := neu
		neu = PackedInt32Array()
		for i in jetzt:
			var x := i % _n
			var z := i / _n
			var weg := maxf(land_weg[i], 0.0)
			for ab: Vector3 in RINGS:
				var kx := x + int(ab.x)
				var kz := z + int(ab.y)
				if kx < 0 or kz < 0 or kx >= _n or kz >= _n:
					continue
				var k := kz * _n + kx
				if w[k] > h[k]:
					continue
				# Vom letzten nassen Punkt bis zur Uferlinie zaehlt nicht.
				var dort := weg + ab.z * (1.0 if land_weg[i] >= 0.0 else 0.5)
				if dort >= AUFLAUF or (land_weg[k] >= 0.0 and land_weg[k] <= dort):
					continue
				var grat := maxf(land_grat[i], h[k])
				if noetig(grat - land_spiegel[i], dort) > hoechstens:
					continue
				land_weg[k] = dort
				land_grat[k] = grat
				land_spiegel[k] = land_spiegel[i]
				land_kraft[k] = land_kraft[i]
				neu.append(k)


const RINGS: Array[Vector3] = [Vector3(-1, 0, 0.5), Vector3(1, 0, 0.5), Vector3(0, -1, 0.5), Vector3(0, 1, 0.5), Vector3(-1, -1, 0.707), Vector3(1, -1, 0.707), Vector3(-1, 1, 0.707), Vector3(1, 1, 0.707)]

## Wie hoch die Welle am Ufer sein muss, um hier noch anzukommen. "ueber" ist die Hoehe ueber dem Spiegel.
static func noetig(ueber: float, weg: float) -> float:
	return maxf(ueber, 0.0) / maxf(1.0 - weg / AUFLAUF, 0.01)


## An einem Rasterpunkt der Karte: Abstand zum Ufer, Kraft der Wellen, Richtung aufs Meer hinaus.
func werte_an(x: int, z: int) -> Vector4:
	var gx := minf(x * Daten.ZELLE + _rand, _m - 1.001)
	var gz := minf(z * Daten.ZELLE + _rand, _m - 1.001)
	var i := int(gz) * _m + int(gx)
	if not _hat_muendung and _abstand[i] == WEIT and _abstand[i + 1] == WEIT and _abstand[i + _m] == WEIT and _abstand[i + _m + 1] == WEIT: # Weit draussen, dort laeuft jede Welle gleich.
		return Vector4(WEIT, 1.0, 0.0, 0.0)
	return werte_bei(Vector2(x, z) * Daten.ZELLE - Vector2.ONE * _halb)


func werte_bei(ort: Vector2) -> Vector4:
	var g := (ort + Vector2.ONE * (_halb + _rand)).clampf(0.0, _m - 1.001)
	var x := int(g.x)
	var z := int(g.y)
	var tx := g.x - x
	var tz := g.y - z
	var i := z * _m + x
	var a := _abstand[i]
	var b := _abstand[i + 1]
	var c := _abstand[i + _m]
	var e := _abstand[i + _m + 1]
	var hinaus := Vector2(lerpf(b - a, e - c, tz), lerpf(c - a, e - b, tx)).limit_length()
	return Vector4(lerpf(lerpf(a, b, tx), lerpf(c, e, tx), tz), lerpf(lerpf(_kraft[i], _kraft[i + 1], tx), lerpf(_kraft[i + _m], _kraft[i + _m + 1], tx), tz), hinaus.x, hinaus.y)


## Alles, wovon die Wasserflaeche in einem Stueck Karte abhaengt.
func stand(von: Vector2i, bis: Vector2i) -> Array:
	var aus := []
	var a := von / 2 + Vector2i.ONE * _rand
	var b := (bis + Vector2i.ONE) / 2 + Vector2i.ONE * (_rand + 2)
	for z in range(a.y, mini(b.y, _m)):
		aus.append(_abstand.slice(z * _m + a.x, z * _m + mini(b.x, _m)))
		aus.append(_kraft.slice(z * _m + a.x, z * _m + mini(b.x, _m)))
	return aus


## Fuer den Boden: je Rasterpunkt, wie hoch eine Welle sein muss, um ihn nass zu machen. 255 sind 2 m oder nie.
func feuchte(d: TerrainDaten) -> PackedByteArray:
	var aus := PackedByteArray()
	aus.resize(_n * _n)
	aus.fill(255)
	for i in aus.size():
		if land_weg[i] >= 0.0:
			aus[i] = mini(roundi(noetig(land_grat[i] - land_spiegel[i], land_weg[i]) * 127.5), 255)
		elif d.wasser[i] > d.hoehen[i] and d.wasser_art[i] == Daten.Wasserart.MEER:
			aus[i] = 0
	return aus

#endregion

#region Wellen

# Ab hier Zeile fuer Zeile dasselbe wie in shader/meer.gdshaderinc. Wer eines aendert, aendert beide.

static func _versatz(p: Vector2) -> float:
	return 0.22 * sin(p.x * 0.11 + p.y * 0.07 + 1.3) + 0.16 * sin(p.y * 0.13 - p.x * 0.05) + 0.08 * sin(p.x * 0.31 - p.y * 0.27)


static func _staerke(nummer: float, p: Vector2) -> float:
	return 0.8 + 0.2 * sin(nummer * 2.4 + p.x * 0.05 + p.y * 0.04)


## Wasserstand an der Uferlinie: laeuft schnell auf und langsam zurueck.
static func auflauf(p: Vector2, takt: float, hoch: float) -> float:
	var t := takt + _versatz(p)
	var u := t - floorf(t)
	var steigt := smoothstep(0.0, 0.3, u) if u < 0.3 else 1.0 - smoothstep(0.3, 1.0, u)
	return hoch * lerpf(-0.3, GIPFEL * _staerke(floorf(t), p), steigt)


## Wie weit das Meer an diesem Ort der Welt ueber (oder unter) seinem Spiegel steht. "takt" zaehlt die Wellen, "d" ist der
## Abstand zum Ufer, an Land negativ.
static func welle(p: Vector2, d: float, takt: float, hoch: float, laenge: float) -> float:
	var ufer := auflauf(p, takt, hoch)
	if d <= 0.0:
		return ufer * maxf(1.0 + d / AUFLAUF, 0.0)
	var t := takt + d / laenge + _versatz(p)
	var nummer := floorf(t + 0.5)
	var c := t - nummer
	var nah := 1.0 - smoothstep(3.0, 14.0, d)
	c = maxf(c * (1.0 + nah), -0.5) if c < 0.0 else c
	var kamm := pow(0.5 + 0.5 * cos(c * TAU), lerpf(1.2, 3.0, nah))
	var brandung := hoch * (1.0 - smoothstep(6.0, 22.0, d)) * lerpf(0.55, 1.0, smoothstep(0.0, 3.5, d)) * (_staerke(nummer, p) * kamm - 0.18)
	var k := TAU / (laenge * 1.4)
	var duenung := hoch * 0.45 * smoothstep(7.0, 22.0, d) * (0.6 * sin((p.x * 0.8 + p.y * 0.6) * k - takt * TAU * 0.71) + 0.4 * sin((p.x * -0.35 + p.y * 0.94) * k * 1.37 - takt * TAU * 0.83))
	return lerpf(ufer, brandung, smoothstep(0.5, 4.0, d)) + duenung

#endregion
