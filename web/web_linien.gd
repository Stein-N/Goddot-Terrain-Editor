extends Control
## "Linie aendern" im Browser: Fluesse, Strassen und Sprungkanten antippen, ihre Punkte ziehen, einfuegen und loeschen.
## Dieselben Griffe wie im Addon (plugin.gd), aber groesser, damit Stift und Finger sie treffen.

signal geaendert(ergebnis: Dictionary, nr_vorher: int) ## Kommt aus terrain_linien.gd, fuer Rueckgaengig.
signal gewaehlt
signal gemeldet(text: String)

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Linien := preload("res://addons/terrain_editor/terrain_linien.gd")
const Achsen := preload("res://addons/terrain_editor/terrain_achsen.gd")
const FARBEN: Array[Color] = [Color(0.45, 0.8, 1.0), Color(1.0, 0.85, 0.55), Color(1.0, 0.55, 0.35)] ## Fluss, Strasse, Kante.
const HUB_MAX := 30.0
const RASTE := 0.5

var terrain: TerrainWelt
var kamera: Camera3D
var skala := 1.0
var rasten := false
var an := false: set = _schalte
var nummern := PackedInt32Array() ## Alle Linien, die es auf der Karte noch gibt.
var nr := -1 ## Die markierte.
var punkt := -1

var _entwurf := PackedVector2Array() ## Verlauf, waehrend ein Punkt gezogen wird.
var _entwurf_hub := PackedFloat32Array()
var _griff := {} ## { maus, versatz, neu }, an einer Achse { maus, neu, achse, ort, beginn, weg }.


func _schalte(wert: bool) -> void:
	an = wert
	nr = -1
	punkt = -1
	_griff = {}
	_entwurf.clear()
	lies()


func lies() -> void:
	nummern.clear()
	if an:
		for i in terrain.daten.linien.size():
			if Linien.lebt(terrain.daten, terrain.daten.linien[i]):
				nummern.append(i)
	if not nummern.has(nr):
		nr = -1
	if nr < 0 or punkt >= terrain.daten.linien[nr].punkte.size():
		punkt = -1
	gewaehlt.emit()
	queue_redraw()


func markiert() -> TerrainLinie:
	return terrain.daten.linien[nr] if nr >= 0 else null


#region Greifen und Ziehen

## Liefert false, wenn dort nichts ist. Dann darf der Zeiger die Kamera bewegen.
func greife(maus: Vector2) -> bool:
	_griff = {}
	if nr >= 0:
		var punkte := markiert().punkte
		var naechste := 22.0 * skala
		var getroffen := -1
		for i in punkte.size():
			var ab := _auf_schirm(punkte[i]).distance_to(maus)
			if ab < naechste:
				naechste = ab
				getroffen = i
		var achse := _achse_bei(maus)
		if achse >= 0 and (getroffen < 0 or (getroffen == punkt and naechste > 11.0 * skala)):
			var ort := _punkt_im_raum(punkt)
			var beginn := Achsen.weg(kamera, terrain.global_transform, ort, achse, maus)
			if not is_nan(beginn):
				_griff = { maus = maus, neu = -1, achse = achse, ort = ort, beginn = beginn, weg = 0.0 }
				queue_redraw()
				return true
		if getroffen >= 0:
			punkt = getroffen
			_griff = { maus = maus, versatz = punkte[getroffen] - _boden_unter(maus), neu = -1 }
			gewaehlt.emit()
			queue_redraw()
			return true
	var treffer := _linie_bei(maus)
	if treffer[0] >= 0 and treffer[0] == nr:
		punkt = -1
		# Erst wer zieht, bekommt hier einen neuen Punkt.
		_griff = { maus = maus, versatz = (treffer[1] as Vector2) - _boden_unter(maus), neu = _stelle_fuer(treffer[1]) }
	else:
		nr = treffer[0]
		punkt = -1
		_entwurf.clear()
	gewaehlt.emit()
	queue_redraw()
	return treffer[0] >= 0


func ziehe(maus: Vector2) -> void:
	if _griff.is_empty():
		return
	if _entwurf.is_empty():
		if maus.distance_to(_griff.maus) < 6.0 * skala:
			return
		_entwurf = markiert().punkte.duplicate()
		_entwurf_hub = _hub_je_punkt()
		if _griff.neu >= 0:
			punkt = _griff.neu
			_entwurf_hub.insert(punkt, (_entwurf_hub[punkt - 1] + _entwurf_hub[punkt]) * 0.5)
			_entwurf.insert(punkt, Vector2.ZERO)
	if _griff.has("achse"):
		_ziehe_an_achse(maus)
		return
	var ort := _boden_unter(maus)
	if ort != Vector2.INF:
		var halb := terrain.daten.groesse * 0.5
		ort += _griff.versatz
		_entwurf[punkt] = (ort.snapped(Vector2.ONE * RASTE) if rasten else ort).clamp(Vector2(-halb, -halb), Vector2(halb, halb))
	queue_redraw()


func _ziehe_an_achse(maus: Vector2) -> void:
	var weg := Achsen.weg(kamera, terrain.global_transform, _griff.ort, _griff.achse, maus)
	if is_nan(weg):
		return
	weg -= _griff.beginn
	if rasten:
		weg = snappedf(weg, RASTE)
	var l := markiert()
	var halb := terrain.daten.groesse * 0.5
	var neu := l.punkte[punkt]
	match _griff.achse:
		0:
			neu.x = clampf(neu.x + weg, -halb, halb)
			weg = neu.x - l.punkte[punkt].x
		1:
			_entwurf_hub[punkt] = clampf(l.hub_von(punkt) + weg, -HUB_MAX, HUB_MAX)
			weg = _entwurf_hub[punkt] - l.hub_von(punkt)
		2:
			neu.y = clampf(neu.y + weg, -halb, halb)
			weg = neu.y - l.punkte[punkt].y
	_entwurf[punkt] = neu
	_griff.weg = weg
	queue_redraw()


func lege_ab() -> void:
	var hoeher: bool = _griff.get("achse", -1) == 1
	_griff = {}
	if _entwurf.is_empty():
		return
	var punkte := _entwurf.duplicate()
	var hub := _entwurf_hub.duplicate()
	_entwurf.clear()
	setze(Linien.geaendert(markiert(), punkte, {}, hub))
	if hoeher and punkt >= 0 and absf(markiert().hub_von(punkt) - hub[punkt]) > 0.05:
		gemeldet.emit("In einem See oder anderen Fluss gibt dessen Wasser die Höhe vor. Daneben lässt sich der Punkt frei bewegen.")


## Ein zweiter Finger meint die Kamera, der Punkt bleibt, wo er war.
func verwirf() -> void:
	_griff = {}
	_entwurf.clear()
	lies()


func loesche_punkt() -> void:
	if punkt < 0:
		return
	var punkte := markiert().punkte.duplicate()
	if punkte.size() < 3:
		gemeldet.emit("Zwei Punkte braucht eine Linie. Lösche sonst die ganze Linie.")
		return
	var hub := _hub_je_punkt()
	punkte.remove_at(punkt)
	hub.remove_at(punkt)
	punkt = -1
	setze(Linien.geaendert(markiert(), punkte, {}, hub))


func stelle_ein(einstellungen: Dictionary) -> void:
	if nr >= 0:
		setze(Linien.geaendert(markiert(), markiert().punkte, einstellungen))


## Ersetzt die markierte Linie, null loescht sie.
func setze(neu: TerrainLinie) -> void:
	if nr < 0:
		return
	var e := Linien.aendere(terrain.daten, nr, neu)
	if e.is_empty():
		gemeldet.emit("So lässt sich die Linie nicht zeichnen, sie ist zu kurz oder liegt neben der Karte.")
		lies()
		return
	var vorher := nr
	nr = e.stelle
	geaendert.emit(e, vorher)
	lies()

#endregion

#region Orte

func _hub_je_punkt() -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	for i in markiert().punkte.size():
		aus.append(markiert().hub_von(i))
	return aus


func _zieht_hoehe() -> bool:
	return not _entwurf.is_empty() and _griff.get("achse", -1) == 1


func _punkt_im_raum(i: int) -> Vector3:
	var ort := _entwurf[i] if _entwurf else markiert().punkte[i]
	return Vector3(ort.x, _oberflaeche(ort) + (_entwurf_hub[i] - markiert().hub_von(i) if _zieht_hoehe() else 0.0), ort.y)


func _achse_bei(maus: Vector2) -> int:
	if nr < 0 or punkt < 0:
		return -1
	var ort := _punkt_im_raum(punkt)
	if kamera.is_position_behind(terrain.to_global(ort)):
		return -1
	# Gezeichnet wird mit "skala", getroffen etwas grosszuegiger.
	return Achsen.treffer(kamera.unproject_position(terrain.to_global(ort)), Achsen.spitzen(kamera, terrain.global_transform, ort, markiert().hat_hoehe(), skala), maus, skala * 1.8)


## Ort auf der Karte unter dem Zeiger oder Vector2.INF.
func _boden_unter(maus: Vector2) -> Vector2:
	var um := terrain.global_transform.affine_inverse()
	var start := um * kamera.project_ray_origin(maus)
	var richtung := (um.basis * kamera.project_ray_normal(maus)).normalized()
	var treffer := terrain.daten.strahl(start, richtung)
	if treffer == Vector3.INF:
		return Vector2.INF
	# Ueber Wasser zaehlt die Oberflaeche, sonst springt der Punkt am Ufer zur Seite.
	var spiegel := terrain.daten.wasser_bei(Vector2(treffer.x, treffer.z))
	if spiegel > treffer.y and richtung.y < -0.01:
		treffer = start + richtung * ((spiegel - start.y) / richtung.y)
	return Vector2(treffer.x, treffer.z)


func _oberflaeche(ort: Vector2) -> float:
	return maxf(terrain.daten.hoehe_bei(ort), terrain.daten.wasser_bei(ort)) + 0.05


func _auf_schirm(ort: Vector2, hoeher := 0.0) -> Vector2:
	var welt := terrain.to_global(Vector3(ort.x, _oberflaeche(ort) + hoeher, ort.y))
	return Vector2.INF if kamera.is_position_behind(welt) else kamera.unproject_position(welt)


## Naechste Linie unter dem Zeiger: [Nummer oder -1, Ort auf der Karte]. Die markierte hat Vorrang, sonst die oberste.
func _linie_bei(maus: Vector2) -> Array:
	var beste := [-1, Vector2.ZERO]
	var naechste := 20.0 * skala
	for i in nummern:
		var pfad := Pinsel.verteile(terrain.daten.linien[i].verlauf(), 1.0)
		pfad.append(terrain.daten.linien[i].punkte[-1])
		var davor := Vector2.INF
		for k in pfad.size():
			var hier := _auf_schirm(pfad[k])
			if davor != Vector2.INF and hier != Vector2.INF:
				var am := Geometry2D.get_closest_point_to_segment(maus, davor, hier)
				var ab := am.distance_to(maus) - (6.0 * skala if i == nr else 0.0)
				if ab <= naechste:
					naechste = ab
					beste = [i, pfad[k - 1].lerp(pfad[k], davor.distance_to(am) / maxf(davor.distance_to(hier), 0.01))]
			davor = hier
	return beste


## Zwischen welche Punkte ein neuer an diesem Ort gehoert.
func _stelle_fuer(ort: Vector2) -> int:
	var punkte := markiert().punkte
	var pfad := markiert().verlauf()
	var hier := _naechster_im(pfad, ort, 0)
	var ab := 0
	for i in range(1, punkte.size()):
		ab = _naechster_im(pfad, punkte[i], ab)
		if ab >= hier:
			return i
	return punkte.size() - 1


static func _naechster_im(pfad: PackedVector2Array, ort: Vector2, von: int) -> int:
	var bester := von
	for i in range(von, pfad.size()):
		if pfad[i].distance_squared_to(ort) < pfad[bester].distance_squared_to(ort):
			bester = i
	return bester

#endregion

#region Zeichnen

func _draw() -> void:
	if not an:
		return
	for i in nummern:
		if i != nr:
			_male_verlauf(terrain.daten.linien[i].verlauf(), Color(FARBEN[terrain.daten.linien[i].art], 0.85), 3.0 * skala)
	if nr < 0:
		return
	var l := markiert()
	var punkte := _entwurf if _entwurf else l.punkte
	var pfad := TerrainLinie.kurve(_entwurf) if _entwurf and _entwurf != l.punkte else l.verlauf()
	if l.art != TerrainLinie.Art.KANTE:
		for seite: float in [-1.0, 1.0]:
			_male_verlauf(Pinsel._versetze(pfad, l.radius() * seite), Color(FARBEN[l.art], 0.6), 1.5 * skala)
	_male_verlauf(pfad, Color(1, 1, 1, 0.35 if _zieht_hoehe() else 1.0), 3.5 * skala)
	if _zieht_hoehe():
		_male_gehoben(pfad, l)
	if punkt >= 0:
		_male_achsen(l)
	for i in punkte.size():
		var ort := _auf_schirm(punkte[i], _punkt_im_raum(i).y - _oberflaeche(punkte[i]))
		if ort != Vector2.INF:
			draw_circle(ort, 11.0 * skala, Color(0.1, 0.1, 0.1, 0.8))
			draw_circle(ort, 8.5 * skala, Color(1.0, 0.82, 0.3) if i == punkt else FARBEN[l.art])


func _male_gehoben(pfad: PackedVector2Array, l: TerrainLinie) -> void:
	var fein := Pinsel._mit_ende(Pinsel.verteile(pfad, 0.75), pfad[-1])
	var hoeher := TerrainLinie.hub_entlang(fein, _entwurf, _entwurf_hub)
	var bisher := TerrainLinie.hub_entlang(fein, _entwurf, l.hub)
	var davor := Vector2.INF
	for i in fein.size():
		var hier := _auf_schirm(fein[i], (hoeher[i] if hoeher else 0.0) - (bisher[i] if bisher else 0.0))
		if davor != Vector2.INF and hier != Vector2.INF:
			draw_line(davor, hier, Color.WHITE, 3.5 * skala, true)
		davor = hier


func _male_achsen(l: TerrainLinie) -> void:
	var ort := _punkt_im_raum(punkt)
	var welt := terrain.to_global(ort)
	if kamera.is_position_behind(welt):
		return
	var mitte := kamera.unproject_position(welt)
	Achsen.zeichne(self, mitte, Achsen.spitzen(kamera, terrain.global_transform, ort, l.hat_hoehe(), skala), _griff.get("achse", -1), skala)
	if _entwurf.is_empty() or not _griff.has("achse"):
		return
	var wert: float = [ort.x, ort.y - 0.05, ort.z][_griff.achse]
	var text := ("%s %.2f m  (%+.2f)" % [Achsen.NAMEN[_griff.achse], wert, _griff.weg]).replace(".", ",")
	var schrift := get_theme_default_font()
	var hoch := int(16 * skala)
	var platz := mitte + Vector2(-schrift.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, hoch).x * 0.5, (Achsen.LAENGE + 35.0) * skala)
	draw_string_outline(schrift, platz, text, HORIZONTAL_ALIGNMENT_LEFT, -1, hoch, int(5 * skala), Color(0, 0, 0, 0.75))
	draw_string(schrift, platz, text, HORIZONTAL_ALIGNMENT_LEFT, -1, hoch, Color.WHITE)


func _male_verlauf(pfad: PackedVector2Array, farbe: Color, breite: float) -> void:
	if pfad.is_empty():
		return
	var stueck := PackedVector2Array()
	for p in Pinsel.verteile(pfad, 0.75) + PackedVector2Array([pfad[-1]]):
		var ort := _auf_schirm(p)
		if ort != Vector2.INF:
			stueck.append(ort)
			continue
		if stueck.size() > 1:
			draw_polyline(stueck, farbe, breite, true)
		stueck.clear()
	if stueck.size() > 1:
		draw_polyline(stueck, farbe, breite, true)

#endregion
