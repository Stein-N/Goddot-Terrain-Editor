@tool
@icon("icons/terrain.svg")
class_name TerrainDaten
extends Resource
## Eine Karte: Hoehen, Boeden, hohes Gras und gesetzte Objekte. Wird als eigene .res-Datei gespeichert.
##
## Alle Positionen sind lokale Koordinaten des Terrain-Nodes, dessen Ursprung in der Kartenmitte liegt.

enum Boden { WIESE, ERDE, SAND, FELS, WALDBODEN, PFLASTER, ASPHALT, KIES }
enum Ebene { HOEHE = 1, BODEN = 2, GRAS = 4, OBJEKTE = 8, WASSER = 16, ZONEN = 64, FOLIAGE = 128, FARBE = 256, AUFKLEBER = 512, LINIEN = 1024, GEBIETE = 2048, ALLES = 4063 }
enum Wasserart { FLUSS, SEE, MEER, TEICH } ## Ab TEICH steckt mehr darin, siehe teichart().
const TEICH_RAND_MIN := 0.2 ## So hoch steht das Ufer mindestens ueber dem Wasser eines Teichs, in Metern.
const TEICH_RAND_MAX := 2.0
enum Seite { NORD, OST, SUED, WEST }

const BODEN_NAMEN: Array[StringName] = [&"Wiese", &"Erde", &"Sand", &"Fels", &"Waldboden", &"Pflaster", &"Asphalt", &"Kies"]
const ZELLE := 0.5 ## Abstand der Hoehenpunkte in Metern.
const GROESSEN: Array[int] = [64, 128, 192, 256]
const KEIN_WASSER := -10000.0
const SCHRITT := 6 ## Werte je Objekt: x, z, Drehung, Skala, Laenge in m (nur Ketten), Zufallszahl fuer die Variante.
const FASSUNG := 2
const STROEMUNG_MAX := 6.0 ## Meter je Sekunde.
## Werte je Aufkleber: Ort, Normale, Drehung, Groesse, Zufallszahl fuer das Bild, auf dem Boden, auf fremdem Modell.
const AUFKLEBER_SCHRITT := 11
const GRAS_BUESCHEL := 4.0 ## Uebliche Zahl der Grasbueschel je Quadratmeter.
const GRAS_HALME := 7.0 ## Uebliche Zahl der Halme je Bueschel.
const GRAS_HOEHE := 0.75 ## Uebliche Hoehe in Metern.
const GRAS_BREITE := 11.0 ## Uebliche Breite eines Halms am Boden in Zentimetern.
const GRAS_STUFEN := Vector4(10.0, 80.0, 8.0, 1.0) ## So viele Stufen je Einheit passen in die Bytes von gras_form.
const UEBLICHES_GRAS := Vector4(GRAS_BUESCHEL, GRAS_HOEHE, GRAS_BREITE, GRAS_HALME)
const HOHES_GRAS_AB := 0.5 ## Ab dieser Hoehe in Metern gilt Gras als hoch.
const GEBIETE_MAX := 31 ## So viele Bits passen je Punkt.

## Aufbau der Datei. Bis Fassung 1 stand bei Ketten statt der Laenge ein Faktor.
@export_storage var fassung := 1
@export_storage var groesse := 128
@export_storage var hoehen := PackedFloat32Array()
## Anteile von Erde, Sand, Fels, Waldboden (je ein Byte). Der Rest auf 255 ist Wiese.
@export_storage var boden_a := PackedByteArray()
## Anteile von Pflaster, Asphalt, Kies und als viertes Byte, ob hier Gras waechst.
@export_storage var boden_b := PackedByteArray()
## Wie das Gras je Punkt aussieht: Bueschel, Hoehe, Halmbreite und Halme je Bueschel, siehe gras_werte(). Leer, solange ueberall
## das uebliche waechst. Ob welches waechst, steht in boden_b.
@export_storage var gras_form := PackedByteArray()
## Welches Modell dort waechst: 0 sind gezeichnete Halme, sonst die Stelle in gras_typen plus 1. Leer: ueberall Halme.
## Bei Modellen steht in gras_form statt der Halmbreite ihre Breite, 10 sind 100 %.
@export_storage var gras_art := PackedByteArray()
@export_storage var gras_typen: Array[TerrainGrasTyp] = []
## Anteile der eigenen Boeden 8 bis 11 und 12 bis 15. Leer, solange keine gemalt sind.
@export_storage var boden_c := PackedByteArray()
@export_storage var boden_d := PackedByteArray()
## Dasselbe fuer 16 bis 19 und 20 bis 23. Belegt nur, wenn so viele eigene Boeden gemalt sind, und nie ohne boden_c.
@export_storage var boden_e := PackedByteArray()
@export_storage var boden_f := PackedByteArray()
## Textur des Felses je Punkt: 0 ist der Standard aus dem Aussehen, sonst die Nummer der Hangtextur plus 1.
## Zu sehen nur, wo es steil oder Fels gemalt ist. Leer, solange nichts gemalt ist.
@export_storage var hang_art := PackedByteArray()
## Wie dicht gemalter Boden den Fels eines Abhangs bedeckt, 0 bis 255. Ohne ihn zeigt sich dort immer Fels. Leer, solange
## kein Abhang bemalt ist.
@export_storage var hang_deckung := PackedByteArray()
@export_storage var typen: Array[TerrainObjektTyp] = []
## Zu jedem Typ die gesetzten Objekte, siehe SCHRITT.
@export_storage var objekte: Array[PackedFloat32Array] = []
## Hoehe des Wasserspiegels je Punkt oder KEIN_WASSER. Leer, solange die Karte kein Wasser hat.
@export_storage var wasser := PackedFloat32Array()
## Gewuenschte Tiefe je Punkt. Am Ufer ist es flacher, darum steht sie extra.
@export_storage var wasser_soll := PackedFloat32Array()
@export_storage var wasser_art := PackedByteArray()
## Fliessrichtung und Tempo je Punkt: 0 steht still, sonst 128 +- 127 fuer +- STROEMUNG_MAX. Leer ohne Fluesse.
@export_storage var stroemung_x := PackedByteArray()
@export_storage var stroemung_z := PackedByteArray()
## Wasserfaelle als Strecken x1, z1, x2, z2 quer zum Fluss. Das Wasser faellt nach rechts, siehe rechts_von().
@export_storage var faelle := PackedFloat32Array()
## Fluesse und Strassen in der Reihenfolge, in der sie gezogen wurden. Nur zum Bearbeiten, siehe terrain_linien.gd.
@export_storage var linien: Array[TerrainLinie] = []
## Farbtoenung des Bodens, RGBA mit vormultiplizierter Deckkraft. Leer, solange nichts getoent ist.
@export_storage var toenung := PackedByteArray()
@export_storage var aufkleber_typen: Array[TerrainAufkleberTyp] = []
@export_storage var aufkleber: Array[PackedFloat32Array] = []
## Dichter Bewuchs: zu jedem Typ die Dichte je Punkt, 0 bis 255.
@export_storage var foliage_typen: Array[TerrainFoliageTyp] = []
@export_storage var foliage: Array[PackedByteArray] = []
## Nummer der Spawn-Zone je Punkt, 0 ist keine. Leer, solange keine gemalt ist.
@export_storage var zonen := PackedByteArray()
## Zone Nummer 1 steht an Stelle 0.
@export_storage var zonen_typen: Array[TerrainSpawnZone] = []
## Staedte, Routen und Ereignisse je Punkt als Bits, denn sie duerfen sich ueberlappen. Leer, solange keine gemalt sind.
@export_storage var gebiete := PackedInt32Array()
## Bit 0 gehoert zu Stelle 0.
@export_storage var gebiete_typen: Array[TerrainGebiet] = []
## Schon angeschlossene Seiten als Bits, damit eine zweite die erste nicht wieder verzieht.
@export_storage var angeschlossen := 0
## Szene, zu der die Karte gehoert. Dient nur der Warnung bei versehentlich geteilten Karten.
@export_storage var szene := ""

var geaendert := false ## true, solange Aenderungen noch nicht auf der Platte sind.


static func neu(kanten_laenge := 128) -> TerrainDaten:
	var d := TerrainDaten.new()
	d.fassung = FASSUNG
	d.groesse = kanten_laenge
	var n := d.punkte()
	d.hoehen.resize(n * n)
	d.boden_a.resize(n * n * 4)
	d.boden_b.resize(n * n * 4)
	return d


## Hoehenpunkte je Kante.
func punkte() -> int:
	return roundi(groesse / ZELLE) + 1


func alles() -> Rect2i:
	return Rect2i(0, 0, punkte(), punkte())


func ist_gueltig() -> bool:
	var n := punkte()
	return hoehen.size() == n * n and boden_a.size() == n * n * 4 and boden_b.size() == n * n * 4 and typen.size() == objekte.size() and (wasser.is_empty() or wasser.size() == n * n) \
			and (zonen.is_empty() or zonen.size() == n * n) and (gebiete.is_empty() or gebiete.size() == n * n) and foliage.size() == foliage_typen.size() \
			and (toenung.is_empty() or toenung.size() == n * n * 4) and aufkleber.size() == aufkleber_typen.size() \
			and boden_c.size() == boden_d.size() and (boden_c.is_empty() or boden_c.size() == n * n * 4) \
			and boden_e.size() == boden_f.size() and (boden_e.is_empty() or boden_e.size() == boden_c.size()) \
			and (hang_art.is_empty() or hang_art.size() == n * n) and (hang_deckung.is_empty() or hang_deckung.size() == n * n) \
			and (gras_form.is_empty() or gras_form.size() == n * n * 4) and (gras_art.is_empty() or gras_art.size() == n * n)


func ist_auf_karte(ort: Vector2) -> bool:
	return absf(ort.x) <= groesse * 0.5 and absf(ort.y) <= groesse * 0.5


## Punkte des Rasters, die ein Kreis mit diesem Radius beruehren kann.
func bereich_um(ort: Vector2, radius: float) -> Rect2i:
	return bereich_zwischen(ort, ort, radius)


## Dasselbe fuer eine Strecke. Ihre Enden duerfen neben der Karte liegen.
func bereich_zwischen(a: Vector2, b: Vector2, radius: float) -> Rect2i:
	var mitte := Vector2.ONE * groesse * 0.5
	var r := Vector2.ONE * radius
	var von := Vector2i(((a.min(b) + mitte - r) / ZELLE).floor())
	return Rect2i(von, Vector2i(((a.max(b) + mitte + r) / ZELLE).ceil()) - von + Vector2i.ONE).intersection(alles())


## Neigung des Bodens in Grad, 0 ist eben.
func neigung_bei(ort: Vector2) -> float:
	var dx := hoehe_bei(ort + Vector2(ZELLE, 0.0)) - hoehe_bei(ort - Vector2(ZELLE, 0.0))
	var dz := hoehe_bei(ort + Vector2(0.0, ZELLE)) - hoehe_bei(ort - Vector2(0.0, ZELLE))
	return rad_to_deg(atan(Vector2(dx, dz).length() / (2.0 * ZELLE)))


func hoehe_bei(ort: Vector2) -> float:
	var n := punkte()
	var p := ((ort + Vector2.ONE * groesse * 0.5) / ZELLE).clamp(Vector2.ZERO, Vector2.ONE * (n - 1))
	var x := mini(int(p.x), n - 2)
	var z := mini(int(p.y), n - 2)
	var fx := p.x - x
	var fz := p.y - z
	var i := z * n + x
	var oben_rechts := hoehen[i + 1]
	var unten_links := hoehen[i + n]
	# Gleiche Teilung in Dreiecke wie Mesh und Kollision.
	if fx + fz <= 1.0:
		var a := hoehen[i]
		return a + fx * (oben_rechts - a) + fz * (unten_links - a)
	var b := hoehen[i + n + 1]
	return b + (1.0 - fx) * (unten_links - b) + (1.0 - fz) * (oben_rechts - b)


func normale_bei(ort: Vector2) -> Vector3:
	return normale_um(ort, ZELLE)


## Normale aus den Hoehen "e" Meter rund um diese Stelle.
func normale_um(ort: Vector2, e: float) -> Vector3:
	return Vector3(
		hoehe_bei(ort - Vector2(e, 0)) - hoehe_bei(ort + Vector2(e, 0)),
		2.0 * e,
		hoehe_bei(ort - Vector2(0, e)) - hoehe_bei(ort + Vector2(0, e))).normalized()


## Normale der Dreiecksflaeche genau an dieser Stelle, auch an Klippen.
func flaeche_bei(ort: Vector2) -> Vector3:
	return normale_um(ort, 0.02)


func stelle_toenung_bereit() -> void:
	if toenung.is_empty():
		toenung.resize(boden_a.size())


func _naechster_punkt(ort: Vector2) -> int:
	var n := punkte()
	var p := Vector2i(((ort + Vector2.ONE * groesse * 0.5) / ZELLE).round()).clampi(0, n - 1)
	return p.y * n + p.x


## Nummer des Bodens, siehe Boden. Ab 8 beginnen die eigenen Typen.
func boden_bei(ort: Vector2) -> int:
	var i := _naechster_punkt(ort) * 4
	var anteile: Array[int] = [255, boden_a[i], boden_a[i + 1], boden_a[i + 2], boden_a[i + 3], boden_b[i], boden_b[i + 1], boden_b[i + 2]]
	if boden_c:
		for k in 4:
			anteile.append(boden_c[i + k])
		for k in 4:
			anteile.append(boden_d[i + k])
	if boden_e:
		for k in 4:
			anteile.append(boden_e[i + k])
		for k in 4:
			anteile.append(boden_f[i + k])
	for k in range(1, anteile.size()):
		anteile[0] -= anteile[k]
	return anteile.find(anteile.max())


func gras_bei(ort: Vector2) -> bool:
	return ist_auf_karte(ort) and boden_b[_naechster_punkt(ort) * 4 + 3] > 127


## Das Gras an einem Rasterpunkt: Bueschel je Quadratmeter, Hoehe in Metern, Halmbreite in Zentimetern, Halme je Bueschel.
func gras_werte(i: int) -> Vector4:
	if gras_form.is_empty():
		return UEBLICHES_GRAS
	return Vector4(gras_form[i * 4], gras_form[i * 4 + 1], gras_form[i * 4 + 2], gras_form[i * 4 + 3] if gras_form[i * 4 + 3] else int(GRAS_HALME)) / GRAS_STUFEN


## Hoehe des Grases in Metern, 0 ohne Gras.
func grashoehe_bei(ort: Vector2) -> float:
	return gras_werte(_naechster_punkt(ort)).y if gras_bei(ort) else 0.0


static func als_grasbytes(werte: Vector4) -> PackedByteArray:
	var b := (werte * GRAS_STUFEN).round().clampf(1.0, 255.0)
	return PackedByteArray([int(b.x), int(b.y), int(b.z), int(b.w)])


static func _uebliche_grasform(punkte_: int) -> PackedByteArray:
	var worte := PackedInt32Array()
	worte.resize(punkte_)
	worte.fill(als_grasbytes(UEBLICHES_GRAS).decode_s32(0))
	return worte.to_byte_array()


## Nummer eines Modells fuer gras_art, 0 fuer Halme (null). Mehr als 255 passen nicht, dann -1.
func gras_nummer(typ: TerrainGrasTyp) -> int:
	if typ == null:
		return 0
	var nr := gras_typen.find(typ)
	if nr < 0:
		if gras_typen.size() >= 255:
			return -1
		gras_typen.append(typ)
		nr = gras_typen.size() - 1
	return nr + 1


## Das Modell an einem Rasterpunkt, null bei Halmen.
func gras_typ_an(i: int) -> TerrainGrasTyp:
	var nr := gras_art[i] if gras_art else 0
	return gras_typen[nr - 1] if nr > 0 and nr <= gras_typen.size() else null


func stelle_grasart_bereit() -> void:
	if gras_art.is_empty():
		gras_art.resize(hoehen.size())


func stelle_grasform_bereit() -> void:
	if gras_form.is_empty():
		gras_form = _uebliche_grasform(hoehen.size())



## Hoehe des Wasserspiegels oder KEIN_WASSER, wenn der Boden hier trocken liegt.
func wasser_bei(ort: Vector2) -> float:
	if wasser.is_empty() or not ist_auf_karte(ort):
		return KEIN_WASSER
	var spiegel := wasser[_naechster_punkt(ort)]
	return spiegel if spiegel > hoehe_bei(ort) else KEIN_WASSER


## Legt den Wasserspeicher an. Erst beim ersten See, damit trockene Karten klein bleiben.
func stelle_wasser_bereit() -> void:
	if wasser.is_empty():
		wasser.resize(hoehen.size())
		wasser.fill(KEIN_WASSER)
	if wasser_soll.size() != wasser.size():
		# Neu oder aus einer aelteren Karte: Was schon da ist, gilt als See mit seiner jetzigen Tiefe.
		wasser_soll.resize(wasser.size())
		wasser_art.resize(wasser.size())
		for i in wasser.size():
			wasser_soll[i] = maxf(wasser[i] - hoehen[i], 0.0) if wasser[i] > KEIN_WASSER else 0.0
			wasser_art[i] = Wasserart.SEE


## Art des Gewaessers an dieser Stelle oder -1, wenn es trocken ist.
func wasserart_bei(ort: Vector2) -> int:
	if wasser_bei(ort) == KEIN_WASSER:
		return -1
	return wasser_art[_naechster_punkt(ort)] if wasser_art else Wasserart.SEE


## Ein Teich merkt sich in seiner Art, ob sein Wasser klar ist und wie hoch das Ufer darueber steht.
static func teichart(klar: bool, rand: float) -> int:
	return Wasserart.TEICH + int(klar) + 2 * roundi((clampf(rand, TEICH_RAND_MIN, TEICH_RAND_MAX) - TEICH_RAND_MIN) * 10.0)


static func ist_teich(art: int) -> bool:
	return art >= Wasserart.TEICH


static func ist_klar(art: int) -> bool:
	return art >= Wasserart.TEICH and (art - Wasserart.TEICH) & 1 == 1


## Hoehe des Ufers ueber dem Wasser eines Teichs.
static func teich_rand(art: int) -> float:
	return TEICH_RAND_MIN + ((art - Wasserart.TEICH) >> 1) * 0.1


## Legt den Speicher fuer Stroemung an, erst beim ersten Fluss.
func stelle_stroemung_bereit() -> void:
	if stroemung_x.size() != hoehen.size():
		stroemung_x.resize(hoehen.size())
		stroemung_z.resize(hoehen.size())


func setze_stroemung(i: int, v: Vector2) -> void:
	v = v.limit_length(STROEMUNG_MAX) / STROEMUNG_MAX * 127.0
	var still := v.length_squared() < 1.0
	stroemung_x[i] = 0 if still else 128 + roundi(v.x)
	stroemung_z[i] = 0 if still else 128 + roundi(v.y)


func stroemung_an(i: int) -> Vector2:
	if stroemung_x.is_empty() or stroemung_x[i] == 0:
		return Vector2.ZERO
	return Vector2(stroemung_x[i] - 128, stroemung_z[i] - 128) / 127.0 * STROEMUNG_MAX


## Stroemung in Metern je Sekunde, weich zwischen den Punkten. An Land und in Seen null.
func stroemung_bei(ort: Vector2) -> Vector2:
	if stroemung_x.is_empty() or wasser_bei(ort) == KEIN_WASSER:
		return Vector2.ZERO
	var n := punkte()
	var p := ((ort + Vector2.ONE * groesse * 0.5) / ZELLE).clampf(0.0, n - 1.001)
	var i := int(p.y) * n + int(p.x)
	var t := p - p.floor()
	return stroemung_an(i).lerp(stroemung_an(i + 1), t.x).lerp(stroemung_an(i + n).lerp(stroemung_an(i + n + 1), t.x), t.y)


## Hoehe eines schon vorhandenen Meeres, damit alle Teile gleich hoch stehen.
func meeresspiegel() -> float:
	var i := wasser_art.find(Wasserart.MEER)
	while i >= 0:
		if wasser[i] > KEIN_WASSER:
			return wasser[i]
		i = wasser_art.find(Wasserart.MEER, i + 1)
	return KEIN_WASSER


## Dichte-Feld eines Typs, wird bei Bedarf angelegt.
func foliage_nummer(typ: TerrainFoliageTyp) -> int:
	var nr := foliage_typen.find(typ)
	if nr < 0:
		var leer := PackedByteArray()
		leer.resize(hoehen.size())
		foliage_typen.append(typ)
		foliage.append(leer)
		nr = foliage.size() - 1
	return nr


func stelle_eigene_boeden_bereit() -> void:
	if boden_c.is_empty():
		boden_c.resize(boden_a.size())
		boden_d.resize(boden_a.size())


## Auch die Plaetze ab 16.
func stelle_weitere_boeden_bereit() -> void:
	stelle_eigene_boeden_bereit()
	if boden_e.is_empty():
		boden_e.resize(boden_a.size())
		boden_f.resize(boden_a.size())


func stelle_hangarten_bereit() -> void:
	if hang_art.is_empty():
		hang_art.resize(hoehen.size())


func stelle_deckung_bereit() -> void:
	if hang_deckung.is_empty():
		hang_deckung.resize(hoehen.size())


## Gemalte Hangtextur an dieser Stelle oder -1, wenn der Standard gilt.
func hangart_bei(ort: Vector2) -> int:
	return hang_art[_naechster_punkt(ort)] - 1 if hang_art else -1


## Nummer der Spawn-Zone an dieser Stelle, 0 ohne Zone.
func zone_bei(ort: Vector2) -> int:
	return zonen[_naechster_punkt(ort)] if zonen and ist_auf_karte(ort) else 0


func stelle_zonen_bereit() -> void:
	if zonen.is_empty():
		zonen.resize(hoehen.size())


## Zustand fuer schreibe(), in dem diese Zone nirgends mehr gemalt ist. Die Nummern dahinter ruecken auf.
func ohne_zone(zone: TerrainSpawnZone) -> Dictionary:
	var z := lies(alles(), Ebene.ZONEN)
	var stelle := zonen_typen.find(zone)
	if stelle < 0:
		return z
	z.zonen_typen.remove_at(stelle)
	var neu := PackedByteArray()
	if z.zonen_typen:
		neu = zonen.duplicate()
		for i in neu.size():
			if neu[i] > stelle:
				neu[i] = 0 if neu[i] == stelle + 1 else neu[i] - 1
	z.zonen = neu
	return z


## Alle Gebiete an dieser Stelle als Bits, siehe gebiete_typen.
func gebiete_bits(ort: Vector2) -> int:
	return gebiete[_naechster_punkt(ort)] if gebiete and ist_auf_karte(ort) else 0


func stelle_gebiete_bereit() -> void:
	if gebiete.is_empty():
		gebiete.resize(hoehen.size())


## Zustand fuer schreibe(), in dem dieses Gebiet nirgends mehr gemalt ist. Die Bits dahinter ruecken auf.
func ohne_gebiet(gebiet: TerrainGebiet) -> Dictionary:
	var z := lies(alles(), Ebene.GEBIETE)
	var stelle := gebiete_typen.find(gebiet)
	if stelle < 0:
		return z
	z.gebiete_typen.remove_at(stelle)
	var neu := PackedInt32Array()
	if z.gebiete_typen:
		neu = gebiete.duplicate()
		var davor := (1 << stelle) - 1
		for i in neu.size():
			if neu[i]:
				neu[i] = (neu[i] & davor) | ((neu[i] >> (stelle + 1)) << stelle)
	z.gebiete = neu
	return z


## Die Richtung quer zu einer Strecke, von a nach b gesehen nach rechts.
static func rechts_von(a: Vector2, b: Vector2) -> Vector2:
	var d := (b - a).normalized()
	return Vector2(-d.y, d.x)


## Trifft ein Strahl (lokale Koordinaten) das Gelaende? Liefert Vector3.INF, wenn nicht.
func strahl(start: Vector3, richtung: Vector3, weite := 2000.0) -> Vector3:
	var h := groesse * 0.5
	var von := 0.0
	var bis := weite
	for achse: int in [0, 2]:
		if absf(richtung[achse]) < 0.00001:
			if absf(start[achse]) > h:
				return Vector3.INF
			continue
		var t1 := (-h - start[achse]) / richtung[achse]
		var t2 := (h - start[achse]) / richtung[achse]
		von = maxf(von, minf(t1, t2))
		bis = minf(bis, maxf(t1, t2))
	var t := von
	var davor := von
	while t <= bis:
		var p := start + richtung * t
		var abstand := p.y - hoehe_bei(Vector2(p.x, p.z))
		if abstand <= 0.0:
			if t == von:
				return Vector3.INF # Kamera unter dem Gelaende oder Blick von der Seite.
			for k in 12:
				var mitte := (davor + t) * 0.5
				p = start + richtung * mitte
				if p.y > hoehe_bei(Vector2(p.x, p.z)):
					davor = mitte
				else:
					t = mitte
			p = start + richtung * t
			p.y = hoehe_bei(Vector2(p.x, p.z))
			return p
		davor = t
		t += clampf(abstand * 0.25, ZELLE * 0.5, 8.0)
		if davor < bis:
			t = minf(t, bis) # Sonst ginge der Strahl kurz vor dem Kartenrand am Boden vorbei.
	return Vector3.INF


#region Ausschnitte fuer Rueckgaengig

## Kopiert die Werte eines Bereichs. "ebenen" ist eine Kombination aus Ebene.
func lies(bereich: Rect2i, ebenen: int) -> Dictionary:
	var z := { bereich = bereich }
	if ebenen & Ebene.HOEHE:
		z.hoehen = _schneide_f(hoehen, bereich)
	if ebenen & (Ebene.BODEN | Ebene.GRAS):
		z.boden_a = _schneide_b(boden_a, bereich)
		z.boden_b = _schneide_b(boden_b, bereich)
		z.gras_form = PackedByteArray() if gras_form.is_empty() else _schneide_b(gras_form, bereich)
		z.gras_art = PackedByteArray() if gras_art.is_empty() else _schneide_z(gras_art, bereich)
		z.gras_typen = gras_typen.duplicate()
		z.boden_c = PackedByteArray() if boden_c.is_empty() else _schneide_b(boden_c, bereich)
		z.boden_d = PackedByteArray() if boden_d.is_empty() else _schneide_b(boden_d, bereich)
		z.boden_e = PackedByteArray() if boden_e.is_empty() else _schneide_b(boden_e, bereich)
		z.boden_f = PackedByteArray() if boden_f.is_empty() else _schneide_b(boden_f, bereich)
		z.hang_art = PackedByteArray() if hang_art.is_empty() else _schneide_z(hang_art, bereich)
		z.hang_deckung = PackedByteArray() if hang_deckung.is_empty() else _schneide_z(hang_deckung, bereich)
	if ebenen & Ebene.OBJEKTE:
		z.typen = typen.duplicate()
		z.objekte = objekte.duplicate()
	if ebenen & Ebene.WASSER:
		z.wasser = PackedFloat32Array() if wasser.is_empty() else _schneide_f(wasser, bereich)
		z.faelle = faelle.duplicate()
		z.wasser_soll = PackedFloat32Array() if wasser_soll.is_empty() else _schneide_f(wasser_soll, bereich)
		z.wasser_art = PackedByteArray() if wasser_art.is_empty() else _schneide_z(wasser_art, bereich)
		z.stroemung_x = PackedByteArray() if stroemung_x.is_empty() else _schneide_z(stroemung_x, bereich)
		z.stroemung_z = PackedByteArray() if stroemung_z.is_empty() else _schneide_z(stroemung_z, bereich)
	if ebenen & Ebene.FARBE:
		z.toenung = PackedByteArray() if toenung.is_empty() else _schneide_b(toenung, bereich)
	if ebenen & Ebene.AUFKLEBER:
		z.aufkleber_typen = aufkleber_typen.duplicate()
		z.aufkleber = aufkleber.duplicate()
	if ebenen & Ebene.FOLIAGE:
		var felder: Array[PackedByteArray] = []
		for feld in foliage:
			felder.append(_schneide_z(feld, bereich))
		z.foliage_typen = foliage_typen.duplicate()
		z.foliage = felder
	if ebenen & Ebene.LINIEN:
		z.linien = linien.duplicate()
	if ebenen & Ebene.ZONEN:
		z.zonen = PackedByteArray() if zonen.is_empty() else _schneide_z(zonen, bereich)
		z.zonen_typen = zonen_typen.duplicate()
	if ebenen & Ebene.GEBIETE:
		z.gebiete = PackedInt32Array() if gebiete.is_empty() else _schneide_i(gebiete, bereich)
		z.gebiete_typen = gebiete_typen.duplicate()
	return z


func schreibe(z: Dictionary) -> void:
	var bereich: Rect2i = z.bereich
	if z.has("groesse"):
		groesse = z.groesse
	if z.has("hoehen"):
		if bereich == alles():
			hoehen = (z.hoehen as PackedFloat32Array).duplicate()
		else:
			_setze_f(hoehen, z.hoehen, bereich)
	if z.has("boden_a"):
		if bereich == alles():
			boden_a = (z.boden_a as PackedByteArray).duplicate()
			boden_b = (z.boden_b as PackedByteArray).duplicate()
			boden_c = (z.boden_c as PackedByteArray).duplicate()
			boden_d = (z.boden_d as PackedByteArray).duplicate()
			boden_e = (z.boden_e as PackedByteArray).duplicate()
			boden_f = (z.boden_f as PackedByteArray).duplicate()
		else:
			_setze_b(boden_a, z.boden_a, bereich)
			_setze_b(boden_b, z.boden_b, bereich)
			if z.boden_c or boden_c:
				stelle_eigene_boeden_bereit()
				var leer := PackedByteArray()
				leer.resize(z.boden_a.size())
				_setze_b(boden_c, z.boden_c if z.boden_c else leer, bereich)
				_setze_b(boden_d, z.boden_d if z.boden_d else leer, bereich)
				if z.boden_e or boden_e:
					stelle_weitere_boeden_bereit()
					_setze_b(boden_e, z.boden_e if z.boden_e else leer, bereich)
					_setze_b(boden_f, z.boden_f if z.boden_f else leer, bereich)
	if z.has("gras_form"):
		if bereich == alles():
			gras_form = (z.gras_form as PackedByteArray).duplicate()
		elif z.gras_form or gras_form:
			stelle_grasform_bereit()
			var form: PackedByteArray = z.gras_form
			if form.is_empty(): # Damals wuchs ueberall noch das uebliche.
				form = _uebliche_grasform(bereich.get_area())
			_setze_b(gras_form, form, bereich)
	if z.has("gras_art"):
		gras_typen = (z.gras_typen as Array[TerrainGrasTyp]).duplicate()
		if bereich == alles():
			gras_art = (z.gras_art as PackedByteArray).duplicate()
		elif z.gras_art or gras_art:
			stelle_grasart_bereit()
			var art: PackedByteArray = z.gras_art
			if art.is_empty():
				art = PackedByteArray()
				art.resize(bereich.get_area())
			_setze_z(gras_art, art, bereich)
	if z.has("hang_art"):
		if bereich == alles():
			hang_art = (z.hang_art as PackedByteArray).duplicate()
		elif z.hang_art or hang_art:
			stelle_hangarten_bereit()
			_setze_z(hang_art, z.hang_art, bereich)
	if z.has("hang_deckung"):
		if bereich == alles():
			hang_deckung = (z.hang_deckung as PackedByteArray).duplicate()
		elif z.hang_deckung or hang_deckung:
			stelle_deckung_bereit()
			_setze_z(hang_deckung, z.hang_deckung, bereich)
	if z.has("objekte"):
		typen = (z.typen as Array[TerrainObjektTyp]).duplicate()
		objekte = (z.objekte as Array[PackedFloat32Array]).duplicate()
	if z.has("wasser"):
		if bereich == alles():
			wasser = (z.wasser as PackedFloat32Array).duplicate()
			wasser_soll = (z.wasser_soll as PackedFloat32Array).duplicate()
			wasser_art = (z.wasser_art as PackedByteArray).duplicate()
		elif z.wasser or wasser:
			stelle_wasser_bereit()
			var spiegel: PackedFloat32Array = z.wasser
			if spiegel.is_empty(): # Als dieser Zustand entstand, hatte die Karte noch gar kein Wasser.
				spiegel = PackedFloat32Array()
				spiegel.resize(bereich.get_area())
				spiegel.fill(KEIN_WASSER)
			_setze_f(wasser, spiegel, bereich)
			if z.wasser_soll:
				_setze_f(wasser_soll, z.wasser_soll, bereich)
				_setze_z(wasser_art, z.wasser_art, bereich)
	if z.has("stroemung_x"):
		if bereich == alles():
			stroemung_x = (z.stroemung_x as PackedByteArray).duplicate()
			stroemung_z = (z.stroemung_z as PackedByteArray).duplicate()
		elif z.stroemung_x or stroemung_x:
			stelle_stroemung_bereit()
			var still := PackedByteArray()
			still.resize(bereich.get_area())
			_setze_z(stroemung_x, z.stroemung_x if z.stroemung_x else still, bereich)
			_setze_z(stroemung_z, z.stroemung_z if z.stroemung_z else still, bereich)
	if z.has("faelle"):
		faelle = (z.faelle as PackedFloat32Array).duplicate()
	if z.has("angeschlossen"):
		angeschlossen = z.angeschlossen
	if z.has("zonen"):
		zonen_typen = (z.zonen_typen as Array[TerrainSpawnZone]).duplicate()
		if bereich == alles():
			zonen = (z.zonen as PackedByteArray).duplicate()
		else:
			stelle_zonen_bereit()
			_setze_z(zonen, z.zonen, bereich)
	if z.has("gebiete"):
		gebiete_typen = (z.gebiete_typen as Array[TerrainGebiet]).duplicate()
		if bereich == alles():
			gebiete = (z.gebiete as PackedInt32Array).duplicate()
		else:
			stelle_gebiete_bereit()
			_setze_i(gebiete, z.gebiete, bereich)
	if z.has("toenung"):
		if bereich == alles():
			toenung = (z.toenung as PackedByteArray).duplicate()
		elif z.toenung or toenung: # Sonst war und bleibt nichts getoent.
			stelle_toenung_bereit()
			var q: PackedByteArray = z.toenung
			if q.is_empty():
				q.resize(bereich.get_area() * 4)
			_setze_b(toenung, q, bereich)
	if z.has("aufkleber"):
		aufkleber_typen = (z.aufkleber_typen as Array[TerrainAufkleberTyp]).duplicate()
		aufkleber = (z.aufkleber as Array[PackedFloat32Array]).duplicate()
	if z.has("foliage"):
		var typen_neu := z.foliage_typen as Array[TerrainFoliageTyp]
		var felder := z.foliage as Array[PackedByteArray]
		foliage_typen = typen_neu.duplicate()
		foliage.resize(felder.size())
		for k in felder.size():
			if bereich == alles():
				foliage[k] = felder[k].duplicate()
			else:
				if foliage[k].size() != hoehen.size():
					foliage[k].resize(hoehen.size())
				_setze_z(foliage[k], felder[k], bereich)
	if z.has("linien"):
		linien = (z.linien as Array[TerrainLinie]).duplicate()
	geaendert = true


func _schneide_f(quelle: PackedFloat32Array, r: Rect2i) -> PackedFloat32Array:
	if r == alles():
		return quelle.duplicate()
	var n := punkte()
	var aus := PackedFloat32Array()
	for y in range(r.position.y, r.end.y):
		aus.append_array(quelle.slice(y * n + r.position.x, y * n + r.end.x))
	return aus


func _schneide_b(quelle: PackedByteArray, r: Rect2i) -> PackedByteArray:
	if r == alles():
		return quelle.duplicate()
	var n := punkte()
	var aus := PackedByteArray()
	for y in range(r.position.y, r.end.y):
		aus.append_array(quelle.slice((y * n + r.position.x) * 4, (y * n + r.end.x) * 4))
	return aus


func _schneide_z(quelle: PackedByteArray, r: Rect2i) -> PackedByteArray:
	if r == alles():
		return quelle.duplicate()
	var n := punkte()
	var aus := PackedByteArray()
	for y in range(r.position.y, r.end.y):
		aus.append_array(quelle.slice(y * n + r.position.x, y * n + r.end.x))
	return aus


func _schneide_i(quelle: PackedInt32Array, r: Rect2i) -> PackedInt32Array:
	if r == alles():
		return quelle.duplicate()
	var n := punkte()
	var aus := PackedInt32Array()
	for y in range(r.position.y, r.end.y):
		aus.append_array(quelle.slice(y * n + r.position.x, y * n + r.end.x))
	return aus


## Leere Quellen bedeuten ueberall 0.
func _setze_i(ziel: PackedInt32Array, q: PackedInt32Array, r: Rect2i) -> void:
	var n := punkte()
	var k := 0
	for y in range(r.position.y, r.end.y):
		for i in range(y * n + r.position.x, y * n + r.end.x):
			ziel[i] = q[k] if q else 0
			k += 1


## Leere Quellen bedeuten ueberall 0.
func _setze_z(ziel: PackedByteArray, q: PackedByteArray, r: Rect2i) -> void:
	var n := punkte()
	var k := 0
	for y in range(r.position.y, r.end.y):
		for i in range(y * n + r.position.x, y * n + r.end.x):
			ziel[i] = q[k] if q else 0
			k += 1


func _setze_f(ziel: PackedFloat32Array, q: PackedFloat32Array, r: Rect2i) -> void:
	var n := punkte()
	var k := 0
	for y in range(r.position.y, r.end.y):
		for i in range(y * n + r.position.x, y * n + r.end.x):
			ziel[i] = q[k]
			k += 1


func _setze_b(ziel: PackedByteArray, q: PackedByteArray, r: Rect2i) -> void:
	var n := punkte()
	var k := 0
	for y in range(r.position.y, r.end.y):
		for i in range((y * n + r.position.x) * 4, (y * n + r.end.x) * 4):
			ziel[i] = q[k]
			k += 1

#endregion


## Liefert die Karte in neuer Groesse als Zustand fuer schreibe(). Die Mitte bleibt, wo sie ist.
func in_groesse(neue_groesse: int) -> Dictionary:
	var d := TerrainDaten.neu(neue_groesse)
	var n_alt := punkte()
	var n_neu := d.punkte()
	var versatz := (n_neu - n_alt) / 2
	var h := d.hoehen
	var a := d.boden_a
	var b := d.boden_b
	if wasser:
		d.stelle_wasser_bereit()
	if stroemung_x:
		d.stelle_stroemung_bereit()
	var w := d.wasser
	if boden_c:
		d.stelle_eigene_boeden_bereit()
	var neue_foliage: Array[PackedByteArray] = []
	for feld in foliage:
		var leer := PackedByteArray()
		leer.resize(n_neu * n_neu)
		neue_foliage.append(leer)
	if toenung:
		d.stelle_toenung_bereit()
	var neue_toenung := d.toenung
	if zonen:
		d.stelle_zonen_bereit()
	var neue_zonen := d.zonen
	if gebiete:
		d.stelle_gebiete_bereit()
	var neue_gebiete := d.gebiete
	if boden_e:
		d.stelle_weitere_boeden_bereit()
	if hang_art:
		d.stelle_hangarten_bereit()
	if hang_deckung:
		d.stelle_deckung_bereit()
	if gras_form:
		d.stelle_grasform_bereit()
	if gras_art:
		d.stelle_grasart_bereit()
	var eigene_c := d.boden_c
	var eigene_d := d.boden_d
	for y in n_neu:
		var y_alt := clampi(y - versatz, 0, n_alt - 1)
		for x in n_neu:
			# Neue Flaechen setzen die Randwerte fort, damit keine Kante entsteht.
			var i := y_alt * n_alt + clampi(x - versatz, 0, n_alt - 1)
			var k := y * n_neu + x
			h[k] = hoehen[i]
			if gras_art:
				d.gras_art[k] = gras_art[i]
			if hang_art:
				d.hang_art[k] = hang_art[i]
			if hang_deckung:
				d.hang_deckung[k] = hang_deckung[i]
			var innen := y - versatz == y_alt and x - versatz >= 0 and x - versatz < n_alt
			for c in 4:
				a[k * 4 + c] = boden_a[i * 4 + c]
				if c < 3 or innen:
					b[k * 4 + c] = boden_b[i * 4 + c]
				if gras_form:
					d.gras_form[k * 4 + c] = gras_form[i * 4 + c]
				if boden_c:
					eigene_c[k * 4 + c] = boden_c[i * 4 + c]
					eigene_d[k * 4 + c] = boden_d[i * 4 + c]
				if boden_e:
					d.boden_e[k * 4 + c] = boden_e[i * 4 + c]
					d.boden_f[k * 4 + c] = boden_f[i * 4 + c]
			if innen and wasser:
				w[k] = wasser[i]
				if wasser_soll:
					d.wasser_soll[k] = wasser_soll[i]
					d.wasser_art[k] = wasser_art[i]
			if innen and stroemung_x:
				d.stroemung_x[k] = stroemung_x[i]
				d.stroemung_z[k] = stroemung_z[i]
			if innen:
				for f in foliage.size():
					neue_foliage[f][k] = foliage[f][i]
			if innen and toenung:
				for c in 4:
					neue_toenung[k * 4 + c] = toenung[i * 4 + c]
			if innen and zonen:
				neue_zonen[k] = zonen[i]
			if innen and gebiete:
				neue_gebiete[k] = gebiete[i]
	var neue_objekte: Array[PackedFloat32Array] = []
	for liste in objekte:
		var bleibt := PackedFloat32Array()
		for i in range(0, liste.size(), SCHRITT):
			if d.ist_auf_karte(Vector2(liste[i], liste[i + 1])):
				bleibt.append_array(liste.slice(i, i + SCHRITT))
		neue_objekte.append(bleibt)
	var neue_aufkleber: Array[PackedFloat32Array] = []
	for liste in aufkleber:
		var bleibt := PackedFloat32Array()
		for i in range(0, liste.size(), AUFKLEBER_SCHRITT):
			if d.ist_auf_karte(Vector2(liste[i], liste[i + 2])):
				bleibt.append_array(liste.slice(i, i + AUFKLEBER_SCHRITT))
		neue_aufkleber.append(bleibt)
	return {
		bereich = d.alles(), groesse = neue_groesse, hoehen = h, boden_a = a, boden_b = b,
		typen = typen.duplicate(), objekte = neue_objekte, wasser = w, faelle = d._strecken_auf_karte(faelle), boden_c = eigene_c, boden_d = eigene_d, boden_e = d.boden_e, boden_f = d.boden_f, hang_art = d.hang_art, hang_deckung = d.hang_deckung, gras_form = d.gras_form,
		gras_art = d.gras_art, gras_typen = gras_typen.duplicate(),
		zonen = neue_zonen, zonen_typen = zonen_typen.duplicate(), angeschlossen = 0,
		gebiete = neue_gebiete, gebiete_typen = gebiete_typen.duplicate(),
		wasser_soll = d.wasser_soll, wasser_art = d.wasser_art, stroemung_x = d.stroemung_x, stroemung_z = d.stroemung_z,
		toenung = neue_toenung, aufkleber_typen = aufkleber_typen.duplicate(), aufkleber = neue_aufkleber,
		foliage = neue_foliage, foliage_typen = foliage_typen.duplicate(),
	}


func _strecken_auf_karte(strecken: PackedFloat32Array) -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	for i in range(0, strecken.size(), 4):
		if ist_auf_karte(Vector2(strecken[i], strecken[i + 1])) and ist_auf_karte(Vector2(strecken[i + 2], strecken[i + 3])):
			aus.append_array(strecken.slice(i, i + 4))
	return aus


## Gesamter Inhalt als Zustand fuer schreibe().
func gesamt() -> Dictionary:
	var z := lies(alles(), Ebene.ALLES)
	z.groesse = groesse
	z.angeschlossen = angeschlossen
	return z


#region Anschluss an Nachbarkarten

## Richtung aus der Karte heraus.
static func aussen(seite: Seite) -> Vector2i:
	return [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][seite]


static func gegenueber(seite: Seite) -> Seite:
	return ((seite + 2) % 4) as Seite


## Nummer des Rasterpunkts "laengs" Punkte an einer Seite entlang und "tief" Punkte in die Karte hinein.
func _randpunkt(seite: Seite, laengs: int, tief: int) -> int:
	var n := punkte()
	match seite:
		Seite.NORD: return tief * n + laengs
		Seite.SUED: return (n - 1 - tief) * n + laengs
		Seite.WEST: return laengs * n + tief
	return laengs * n + n - 1 - tief


## Der Streifen, den ein Anschluss mit diesem Uebergang veraendert.
func randstreifen(seite: Seite, uebergang: float) -> Rect2i:
	var n := punkte()
	var t := clampi(ceili(uebergang / ZELLE) + 1, 2, n)
	match seite:
		Seite.NORD: return Rect2i(0, 0, n, t)
		Seite.SUED: return Rect2i(0, n - t, n, t)
		Seite.WEST: return Rect2i(0, 0, t, n)
	return Rect2i(n - t, 0, t, n)


## Gleicht eine Seite an die gegenueberliegende Kante des Nachbarn an: Hoehen, Boeden, Strassen, Gras und Wasser.
## "laengs_versatz" sind Rasterpunkte, um die der Nachbar entlang der Kante verschoben ist, "hoehen_versatz" Meter.
func schliesse_an(seite: Seite, nachbar: TerrainDaten, uebergang := 8.0, laengs_versatz := 0, hoehen_versatz := 0.0) -> void:
	var n := punkte()
	var dort := nachbar.punkte()
	var tiefe := mini(ceili(uebergang / ZELLE), n - 1)
	var drueben := gegenueber(seite)
	if nachbar.wasser:
		stelle_wasser_bereit()
	if nachbar.stroemung_x:
		stelle_stroemung_bereit()
	if nachbar.boden_c:
		stelle_eigene_boeden_bereit()
	if nachbar.boden_e:
		stelle_weitere_boeden_bereit()
	if nachbar.toenung:
		stelle_toenung_bereit()
	if nachbar.hang_art:
		stelle_hangarten_bereit()
	if nachbar.hang_deckung:
		stelle_deckung_bereit()
	if nachbar.gras_form:
		stelle_grasform_bereit()
	if nachbar.gras_art:
		stelle_grasart_bereit()
	for laengs in n:
		var l := laengs - (n - 1) / 2 + (dort - 1) / 2 - laengs_versatz
		var daneben := maxi(maxi(-l, l - dort + 1), 0) # Punkte neben dem Nachbarn laufen weich aus.
		if daneben > tiefe:
			continue
		var j := nachbar._randpunkt(drueben, clampi(l, 0, dort - 1), 0)
		var innen := nachbar._randpunkt(drueben, clampi(l, 0, dort - 1), 1)
		var kante := nachbar.hoehen[j] + hoehen_versatz
		# Die Neigung des Nachbarn kurz weiterfuehren, sonst entsteht ein Knick.
		var neigung := clampf((nachbar.hoehen[j] - nachbar.hoehen[innen]) / ZELLE, -1.0, 1.0)
		var spiegel := nachbar.wasser[j] if nachbar.wasser else KEIN_WASSER
		var seitlich := 1.0 - smoothstep(0.0, float(tiefe), float(daneben))
		for t in tiefe:
			var i := _randpunkt(seite, laengs, t)
			var anteil := (1.0 - smoothstep(0.0, float(tiefe), float(t))) * seitlich * _schutz(seite, laengs, t)
			if anteil <= 0.0:
				continue
			var d := t * ZELLE
			hoehen[i] = lerpf(hoehen[i], kante + neigung * d * exp(-d * 0.5), anteil)
			var k := i * 4
			var m := j * 4
			var deckend := clampf(anteil * 1.6, 0.0, 1.0)
			for c in 4:
				boden_a[k + c] = roundi(lerpf(boden_a[k + c], nachbar.boden_a[m + c], deckend))
				if c < 3:
					boden_b[k + c] = roundi(lerpf(boden_b[k + c], nachbar.boden_b[m + c], deckend))
				if boden_c:
					boden_c[k + c] = roundi(lerpf(boden_c[k + c], nachbar.boden_c[m + c] if nachbar.boden_c else 0, deckend))
					boden_d[k + c] = roundi(lerpf(boden_d[k + c], nachbar.boden_d[m + c] if nachbar.boden_d else 0, deckend))
				if boden_e:
					boden_e[k + c] = roundi(lerpf(boden_e[k + c], nachbar.boden_e[m + c] if nachbar.boden_e else 0, deckend))
					boden_f[k + c] = roundi(lerpf(boden_f[k + c], nachbar.boden_f[m + c] if nachbar.boden_f else 0, deckend))
			if toenung:
				for c in 4:
					toenung[k + c] = roundi(lerpf(toenung[k + c], nachbar.toenung[m + c] if nachbar.toenung else 0, deckend))
			if hang_deckung:
				hang_deckung[i] = roundi(lerpf(hang_deckung[i], nachbar.hang_deckung[j] if nachbar.hang_deckung else 0, deckend))
			if gras_form:
				var form := als_grasbytes(gras_werte(i).lerp(nachbar.gras_werte(j), deckend))
				for c in 4:
					gras_form[k + c] = form[c]
			if anteil > 0.5:
				boden_b[k + 3] = nachbar.boden_b[m + 3]
				if gras_art and nachbar.boden_b[m + 3] > 127: # Mit seiner Form, sonst stuende dort ein verzogenes Modell.
					gras_art[i] = maxi(gras_nummer(nachbar.gras_typ_an(j)), 0)
					if gras_form:
						var ganz := als_grasbytes(nachbar.gras_werte(j))
						for c in 4:
							gras_form[k + c] = ganz[c]
				if hang_art:
					hang_art[i] = nachbar.hang_art[j] if nachbar.hang_art else 0
			if wasser and anteil > 0.3:
				if spiegel > KEIN_WASSER:
					wasser[i] = spiegel + hoehen_versatz
					wasser_soll[i] = maxf(wasser[i] - hoehen[i], 0.0)
					wasser_art[i] = nachbar.wasser_art[j] if nachbar.wasser_art else Wasserart.SEE
					# Was schon fliesst, behaelt seine Richtung. Neues Wasser fliesst weiter wie nebenan.
					if stroemung_x and stroemung_an(i) == Vector2.ZERO:
						setze_stroemung(i, nachbar.stroemung_an(j))
				elif anteil > 0.6:
					wasser[i] = KEIN_WASSER
	angeschlossen |= 1 << seite
	geaendert = true


## Haelt Raender fest, die schon an andere Nachbarn angeschlossen sind. An der eigenen Kante gilt immer 1.
func _schutz(seite: Seite, laengs: int, t: int) -> float:
	if t == 0:
		return 1.0
	var anfang := Seite.WEST if seite in [Seite.NORD, Seite.SUED] else Seite.NORD
	var schutz := 1.0
	if angeschlossen & (1 << anfang):
		schutz *= laengs / float(laengs + t)
	if angeschlossen & (1 << gegenueber(anfang)):
		var rest := punkte() - 1 - laengs
		schutz *= rest / float(rest + t)
	if angeschlossen & (1 << gegenueber(seite)):
		var rest := punkte() - 1 - t
		schutz *= rest / float(rest + t)
	return schutz

#endregion
