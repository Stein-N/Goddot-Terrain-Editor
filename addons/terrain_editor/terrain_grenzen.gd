@tool
extends RefCounted
## Passt die Grenzen benachbarter Karten aneinander an: Hoehen, Boeden, Toenung und Wasser.
##
## Anders als TerrainDaten.schliesse_an() gleicht es nur aus, was sich unterscheidet. Wo zwei Karten schon zueinander
## passen, aendert sich nichts, darum darf es nach jedem Strich laufen, ohne den Rand nach und nach platt zu ziehen.

const Daten := preload("terrain_daten.gd")
const EBENEN := Daten.Ebene.HOEHE | Daten.Ebene.BODEN | Daten.Ebene.GRAS | Daten.Ebene.WASSER | Daten.Ebene.FARBE
const BODEN_AB := 8 ## Kleinere Unterschiede sieht niemand, die gleicht allein der Randpunkt aus.
const FELDER: Array[StringName] = [&"boden_a", &"boden_b", &"boden_c", &"boden_d", &"boden_e", &"boden_f", &"toenung", &"gras_form"]

var karten: Array[TerrainDaten] = []

var _hoehe := PackedFloat32Array() ## Wie hoch jede Karte in der Szene liegt.
var _punkte: Array[PackedInt32Array] = [] ## Je Stelle, an der sich Karten beruehren: Karte, Rasterpunkt, Karte, Rasterpunkt, ...
var _partner: Array[Array] = [] ## Je Karte und Seite zu jedem Randpunkt die Nummer in _punkte oder -1. Leer: dort liegt niemand.


## "orte" sind die Mittelpunkte der Karten in der Szene.
func _init(karten_: Array[TerrainDaten], orte: Array[Vector3]) -> void:
	karten = karten_
	var belegt := {} ## Stelle im gemeinsamen Raster -> Karte und Rasterpunkt aller Beteiligten.
	for k in karten.size():
		_hoehe.append(orte[k].y)
		var d := karten[k]
		var n := d.punkte()
		var ecke := Vector2i(((Vector2(orte[k].x, orte[k].z) - Vector2.ONE * d.groesse * 0.5) / Daten.ZELLE).round())
		var schon := {}
		for seite: Daten.Seite in 4:
			for laengs in n:
				var i := d._randpunkt(seite, laengs, 0)
				if schon.has(i):
					continue
				schon[i] = true
				var stelle := ecke + Vector2i(i % n, i / n)
				if not belegt.has(stelle):
					belegt[stelle] = PackedInt32Array()
				belegt[stelle].append(k)
				belegt[stelle].append(i)
	var nummer: Array[Dictionary] = []
	for k in karten.size():
		nummer.append({})
	for beteiligt: PackedInt32Array in belegt.values():
		if beteiligt.size() < 4:
			continue
		for b in range(0, beteiligt.size(), 2):
			nummer[beteiligt[b]][beteiligt[b + 1]] = _punkte.size()
		_punkte.append(beteiligt)
	for k in karten.size():
		var seiten := []
		for seite: Daten.Seite in 4:
			var hier := PackedInt32Array()
			var zahl := 0
			for laengs in karten[k].punkte():
				hier.append(nummer[k].get(karten[k]._randpunkt(seite, laengs, 0), -1))
				zahl += int(hier[-1] >= 0)
			seiten.append(hier if zahl > 1 else PackedInt32Array()) # Eine Ecke allein gehoert zur Seite daneben.
		_partner.append(seiten)


## Beruehrt ein Bereich den Rand, an dem eine andere Karte liegt?
func am_rand(karte: int, bereich: Rect2i) -> bool:
	var n := karten[karte].punkte()
	return bereich.has_area() and ((_partner[karte][Daten.Seite.NORD] and bereich.position.y <= 0) or (_partner[karte][Daten.Seite.WEST] and bereich.position.x <= 0) \
			or (_partner[karte][Daten.Seite.SUED] and bereich.end.y >= n) or (_partner[karte][Daten.Seite.OST] and bereich.end.x >= n))


## Zahl der Stellen, an denen die Karten nicht zueinander passen.
func offene() -> int:
	var zahl := 0
	for p in _punkte.size():
		zahl += int(not _passt(p, karten))
	return zahl


## Gleicht alle Grenzen an. "fuehrt" sind die Karten, nach denen sich die anderen richten, ohne trifft man sich in der Mitte.
## Mit "davor", dem Stand der Karten vor dem letzten Strich, nur dort, wo sie da noch zueinander passten und "fuehrt"
## mehrere davon veraendert hat. So reisst ein Strich ueber die Grenze keine Luecke.
## Liefert je geaenderter Karte { karte, bereich, ebenen, vorher, nachher }.
func gleiche_an(uebergang: float, fuehrt := PackedInt32Array(), davor: Array[TerrainDaten] = []) -> Array[Dictionary]:
	if karten.any(func(d: TerrainDaten) -> bool: return not d.gras_form.is_empty()): # Sonst mischte sich "ueblich" als 0 ein.
		for d in karten:
			d.stelle_grasform_bereit()
	var ziele := {}
	for p in _punkte.size():
		if _passt(p, karten):
			continue
		if davor:
			var gemalt := 0
			for b in range(0, _punkte[p].size(), 2):
				gemalt += int(_punkte[p][b] in fuehrt)
			if gemalt < 2 or not _passt(p, davor):
				continue
		ziele[p] = _ziel(p, fuehrt)
	var aus: Array[Dictionary] = []
	if ziele.is_empty():
		return aus
	var tiefe := maxi(ceili(uebergang / Daten.ZELLE), 2)
	if davor.is_empty():
		_glaette_ecken(ziele, fuehrt, tiefe)
	for k in karten.size():
		var schritt := _passe_an(k, ziele, tiefe)
		if schritt:
			aus.append(schritt)
	return aus


static func _wort(feld: PackedByteArray, i: int) -> int:
	return feld.decode_u32(i * 4) if feld else 0


func _passt(p: int, von: Array[TerrainDaten]) -> bool:
	var beteiligt := _punkte[p]
	var a := von[beteiligt[0]]
	var i := beteiligt[1]
	var hoch := _hoehe[beteiligt[0]]
	for b in range(2, beteiligt.size(), 2):
		var c := von[beteiligt[b]]
		var j := beteiligt[b + 1]
		var ab := hoch - _hoehe[beteiligt[b]]
		if absf(a.hoehen[i] + ab - c.hoehen[j]) > 0.0005:
			return false
		var hier := a.wasser[i] if a.wasser else Daten.KEIN_WASSER
		var dort := c.wasser[j] if c.wasser else Daten.KEIN_WASSER
		if (hier > Daten.KEIN_WASSER) != (dort > Daten.KEIN_WASSER) or (hier > Daten.KEIN_WASSER and absf(hier + ab - dort) > 0.0005):
			return false
		if _wort(a.boden_a, i) != _wort(c.boden_a, j) or _wort(a.boden_b, i) != _wort(c.boden_b, j) or _wort(a.toenung, i) != _wort(c.toenung, j) or not a.gras_werte(i).is_equal_approx(c.gras_werte(j)) or a.gras_typ_an(i) != c.gras_typ_an(j) \
				or _wort(a.boden_c, i) != _wort(c.boden_c, j) or _wort(a.boden_d, i) != _wort(c.boden_d, j) \
				or _wort(a.boden_e, i) != _wort(c.boden_e, j) or _wort(a.boden_f, i) != _wort(c.boden_f, j):
			return false
		if (a.hang_art[i] if a.hang_art else 0) != (c.hang_art[j] if c.hang_art else 0) or (a.hang_deckung[i] if a.hang_deckung else 0) != (c.hang_deckung[j] if c.hang_deckung else 0):
			return false
	return true


## Was an dieser Stelle auf allen Karten stehen soll. Die Hoehen gelten in der Szene, nicht in einer Karte.
func _ziel(p: int, fuehrt: PackedInt32Array) -> Dictionary:
	var beteiligt := _punkte[p]
	var wer := PackedInt32Array()
	for b in range(0, beteiligt.size(), 2):
		if beteiligt[b] in fuehrt:
			wer.append(b)
	if wer.is_empty():
		wer = PackedInt32Array(range(0, beteiligt.size(), 2))
	var aus := { hoehe = 0.0, wasser = Daten.KEIN_WASSER, art = 0, stroemung = Vector2.ZERO, hang = 0, deckung = 0, gras = null, felder = {} }
	var spiegel := 0.0
	var nass := 0
	for b in wer:
		var d := karten[beteiligt[b]]
		var i := beteiligt[b + 1]
		aus.hoehe += (d.hoehen[i] + _hoehe[beteiligt[b]]) / wer.size()
		if d.wasser and d.wasser[i] > Daten.KEIN_WASSER:
			if nass == 0:
				aus.art = d.wasser_art[i] if d.wasser_art else Daten.Wasserart.SEE
				aus.stroemung = d.stroemung_an(i)
			spiegel += d.wasser[i] + _hoehe[beteiligt[b]]
			nass += 1
		if d.hang_art and aus.hang == 0:
			aus.hang = d.hang_art[i]
		if d.hang_deckung:
			aus.deckung = maxi(aus.deckung, d.hang_deckung[i])
	if nass:
		aus.wasser = spiegel / nass
	for feld in FELDER:
		var summe := PackedInt32Array([0, 0, 0, 0])
		for b in wer:
			var werte: PackedByteArray = karten[beteiligt[b]].get(feld)
			if werte:
				for c in 4:
					summe[c] += werte[beteiligt[b + 1] * 4 + c]
		var bytes := PackedByteArray([0, 0, 0, 0])
		for c in 4:
			bytes[c] = roundi(summe[c] / float(wer.size()))
		aus.felder[feld] = bytes
	if wer.size() > 1: # Hohes Gras gibt es ganz oder gar nicht.
		aus.felder[&"boden_b"][3] = karten[beteiligt[wer[0]]].boden_b[beteiligt[wer[0] + 1] * 4 + 3]
	# Ein Modell und seine Masse lassen sich nicht mitteln, hier gibt eine Karte alles vor.
	aus.gras = karten[beteiligt[wer[0]]].gras_typ_an(beteiligt[wer[0] + 1])
	if aus.gras or Array(wer).any(func(b: int) -> bool: return karten[beteiligt[b]].gras_typ_an(beteiligt[b + 1]) != null):
		aus.felder[&"gras_form"] = Daten.als_grasbytes(karten[beteiligt[wer[0]]].gras_werte(beteiligt[wer[0] + 1]))
	return aus


## Wo sich mehr als zwei Karten treffen, liegt der gemeinsame Punkt meist anders als die Grenzen, die dort zusammenlaufen.
## Sie steigen oder fallen darum weich zu ihm hin.
func _glaette_ecken(ziele: Dictionary, fuehrt: PackedInt32Array, tiefe: int) -> void:
	var fertig := {}
	for ecke: int in ziele.keys():
		if _punkte[ecke].size() < 6:
			continue
		for b in range(0, _punkte[ecke].size(), 2):
			for partner: PackedInt32Array in _partner[_punkte[ecke][b]]:
				var beginn := partner.find(ecke)
				if beginn < 0:
					continue
				for sinn: int in [-1, 1]:
					for ab in range(1, tiefe):
						var stelle := beginn + ab * sinn
						if stelle < 0 or stelle >= partner.size() or partner[stelle] < 0 or _punkte[partner[stelle]].size() != 4:
							break
						var p := partner[stelle]
						if fertig.has(p):
							continue
						fertig[p] = true
						# Wie hoch die Ecke laege, wenn sich dort nur diese beiden Karten traefen.
						var summe := 0.0
						var zahl := 0
						var beide := PackedInt32Array([_punkte[p][0], _punkte[p][2]])
						var fuehren := Array(beide).filter(func(k: int) -> bool: return k in fuehrt)
						for c in range(0, _punkte[ecke].size(), 2):
							var k := _punkte[ecke][c]
							if k in (fuehren if fuehren else Array(beide)):
								summe += karten[k].hoehen[_punkte[ecke][c + 1]] + _hoehe[k]
								zahl += 1
						var unterschied: float = ziele[ecke].hoehe - summe / maxi(zahl, 1)
						if zahl == 0 or absf(unterschied) < 0.0005:
							continue
						if not ziele.has(p):
							ziele[p] = _ziel(p, fuehrt)
						ziele[p].hoehe += unterschied * (1.0 - smoothstep(0.0, tiefe, ab))


func _passe_an(k: int, ziele: Dictionary, tiefe: int) -> Dictionary:
	var d := karten[k]
	var n := d.punkte()
	# Je Seite, was sich an welchem Randpunkt aendert: laengs -> [Hoehe, Ziel, Anteil]. Neben dem Nachbarn laeuft es weich aus.
	var spalten: Array[Dictionary] = [{}, {}, {}, {}]
	var bereich := Rect2i()
	for seite: Daten.Seite in 4:
		var partner: PackedInt32Array = _partner[k][seite]
		if partner.is_empty():
			continue
		for laengs in n:
			if partner[laengs] >= 0:
				var ziel: Variant = ziele.get(partner[laengs])
				if ziel and not _erreicht(k, d._randpunkt(seite, laengs, 0), ziel):
					spalten[seite][laengs] = [ziel.hoehe - _hoehe[k] - d.hoehen[d._randpunkt(seite, laengs, 0)], ziel, 1.0]
				continue
			for ab in range(1, tiefe):
				var neben := laengs - ab if laengs >= ab and partner[laengs - ab] >= 0 else laengs + ab
				if neben < n and partner[neben] >= 0:
					var ziel: Variant = ziele.get(partner[neben])
					if ziel and not _erreicht(k, d._randpunkt(seite, neben, 0), ziel):
						spalten[seite][laengs] = [ziel.hoehe - _hoehe[k] - d.hoehen[d._randpunkt(seite, neben, 0)], ziel, 1.0 - smoothstep(0.0, tiefe, ab)]
					break
		if spalten[seite].is_empty():
			continue
		var von: int = spalten[seite].keys().min()
		var bis: int = spalten[seite].keys().max()
		for laengs: int in [von, bis]:
			for t: int in [0, mini(tiefe, n) - 1]:
				var i := d._randpunkt(seite, laengs, t)
				var hier := Rect2i(i % n, i / n, 1, 1)
				bereich = bereich.merge(hier) if bereich.has_area() else hier
	if not bereich.has_area():
		return {}

	for ziel: Dictionary in ziele.values():
		if ziel.wasser > Daten.KEIN_WASSER: d.stelle_wasser_bereit()
		if ziel.stroemung: d.stelle_stroemung_bereit()
		if ziel.hang: d.stelle_hangarten_bereit()
		if ziel.deckung: d.stelle_deckung_bereit()
		if ziel.gras: d.stelle_grasart_bereit()
		if ziel.felder[&"toenung"].decode_u32(0): d.stelle_toenung_bereit()
		if ziel.felder[&"boden_c"].decode_u32(0) or ziel.felder[&"boden_d"].decode_u32(0): d.stelle_eigene_boeden_bereit()
		if ziel.felder[&"boden_e"].decode_u32(0) or ziel.felder[&"boden_f"].decode_u32(0): d.stelle_weitere_boeden_bereit()
	var vorher := d.lies(bereich, EBENEN)
	vorher.angeschlossen = d.angeschlossen
	var felder := {}
	for feld in FELDER:
		if d.get(feld):
			felder[feld] = d.get(feld)

	for seite: Daten.Seite in 4:
		for laengs: int in spalten[seite]:
			var ab: float = spalten[seite][laengs][0]
			var ziel: Dictionary = spalten[seite][laengs][1]
			var seitlich: float = spalten[seite][laengs][2]
			var rand := d._randpunkt(seite, laengs, 0)
			var frei: bool = _partner[k][seite][laengs] < 0
			var anderer_boden := _anders(felder, ziel, rand)
			var anderer_hang: bool = d.hang_art and d.hang_art[rand] != ziel.hang
			var andere_deckung: bool = d.hang_deckung and d.hang_deckung[rand] != ziel.deckung
			if absf(ab) < 0.0005 and not anderer_boden and not anderer_hang and not andere_deckung:
				continue
			var mit_modell: bool = d.gras_art and (ziel.gras or d.gras_typ_an(rand))
			for t in range(0 if frei else 1, mini(tiefe, n)):
				var anteil := (1.0 - smoothstep(0.0, tiefe, t)) * seitlich * _vorrang(k, seite, laengs, t)
				if anteil <= 0.0:
					continue
				var i := d._randpunkt(seite, laengs, t)
				d.hoehen[i] += ab * anteil
				if anderer_boden:
					var deckt := clampf(anteil * 1.6, 0.0, 1.0)
					for feld: StringName in felder:
						var soll: PackedByteArray = ziel.felder[feld]
						for c in 4:
							if (feld != &"boden_b" or c < 3) and not (feld == &"gras_form" and mit_modell): # Masse von Modellen und Halmen mischen sich nicht.
								felder[feld][i * 4 + c] = roundi(lerpf(felder[feld][i * 4 + c], soll[c], deckt))
				if anderer_hang and anteil > 0.5:
					d.hang_art[i] = ziel.hang
				if andere_deckung:
					d.hang_deckung[i] = roundi(lerpf(d.hang_deckung[i], ziel.deckung, clampf(anteil * 1.6, 0.0, 1.0)))
	# Die Randpunkte selbst stimmen genau ueberein, auch an Ecken, an denen sich mehr als zwei Karten treffen.
	for seite: Daten.Seite in 4:
		for laengs: int in spalten[seite]:
			if _partner[k][seite][laengs] < 0:
				continue
			var ziel: Dictionary = spalten[seite][laengs][1]
			var i := d._randpunkt(seite, laengs, 0)
			d.hoehen[i] = ziel.hoehe - _hoehe[k]
			for feld: StringName in felder:
				for c in 4:
					felder[feld][i * 4 + c] = ziel.felder[feld][c]
			if d.hang_art:
				d.hang_art[i] = ziel.hang
			if d.hang_deckung:
				d.hang_deckung[i] = ziel.deckung
			if d.gras_art:
				d.gras_art[i] = maxi(d.gras_nummer(ziel.gras), 0)
	for feld: StringName in felder:
		d.set(feld, felder[feld])
	if d.wasser:
		for seite: Daten.Seite in 4:
			for laengs: int in spalten[seite]:
				if _partner[k][seite][laengs] >= 0:
					_fuehre_wasser(k, seite, laengs, spalten[seite][laengs][1], mini(tiefe, n))
	for seite in 4:
		if spalten[seite]:
			d.angeschlossen |= 1 << seite
	d.geaendert = true
	var nachher := d.lies(bereich, EBENEN)
	nachher.angeschlossen = d.angeschlossen
	return { karte = k, bereich = bereich, ebenen = EBENEN, vorher = vorher, nachher = nachher }


## Steht an diesem Randpunkt schon, was dort hin soll?
func _erreicht(k: int, i: int, ziel: Dictionary) -> bool:
	var d := karten[k]
	var spiegel := d.wasser[i] if d.wasser else Daten.KEIN_WASSER
	if absf(d.hoehen[i] + _hoehe[k] - ziel.hoehe) > 0.0001 or (spiegel > Daten.KEIN_WASSER) != (ziel.wasser > Daten.KEIN_WASSER) \
			or (spiegel > Daten.KEIN_WASSER and absf(spiegel + _hoehe[k] - ziel.wasser) > 0.0001) or (d.hang_art[i] if d.hang_art else 0) != ziel.hang \
			or (d.hang_deckung[i] if d.hang_deckung else 0) != ziel.deckung:
		return false
	return FELDER.all(func(feld: StringName) -> bool: return _wort(d.get(feld), i) == ziel.felder[feld].decode_u32(0))


static func _anders(felder: Dictionary, ziel: Dictionary, i: int) -> bool:
	for feld: StringName in felder:
		for c in 4:
			if absi(felder[feld][i * 4 + c] - ziel.felder[feld][c]) > BODEN_AB and (feld != &"boden_b" or c < 3):
				return true
	return false


## In den Ecken teilen sich mehrere Seiten einen Punkt. Je naeher er an einer liegt, desto mehr zaehlt sie. Punkte auf der
## Grenze zu einer anderen Karte gehoeren ganz dorthin, sonst passte die nicht mehr.
func _vorrang(k: int, seite: Daten.Seite, laengs: int, t: int) -> float:
	var n := karten[k].punkte()
	var summe := 1.0 / maxf(t, 0.5)
	var hier := summe
	var anfang := Daten.Seite.WEST if seite in [Daten.Seite.NORD, Daten.Seite.SUED] else Daten.Seite.NORD
	var stelle := t if seite in [Daten.Seite.NORD, Daten.Seite.WEST] else n - 1 - t
	for andere: Array in [[anfang, laengs, stelle], [Daten.gegenueber(anfang), n - 1 - laengs, stelle], [Daten.gegenueber(seite), n - 1 - t, laengs]]:
		var partner: PackedInt32Array = _partner[k][andere[0]]
		if partner.is_empty() or partner[andere[2]] < 0:
			continue
		if andere[1] == 0:
			return 0.0
		summe += 1.0 / andere[1]
	return hier / summe


## Setzt den Randpunkt auf das Wasser des Ziels und fuehrt es so weit in die Karte, wie das Gelaende darunter liegt.
func _fuehre_wasser(k: int, seite: Daten.Seite, laengs: int, ziel: Dictionary, tiefe: int) -> void:
	var d := karten[k]
	var rand := d._randpunkt(seite, laengs, 0)
	var alt := d.wasser[rand]
	if ziel.wasser <= Daten.KEIN_WASSER:
		if alt > Daten.KEIN_WASSER:
			d.wasser[rand] = Daten.KEIN_WASSER
			if d.stroemung_x:
				d.setze_stroemung(rand, Vector2.ZERO)
		return
	var spiegel: float = ziel.wasser - _hoehe[k]
	var war_nass := alt > Daten.KEIN_WASSER
	for t in tiefe:
		var i := d._randpunkt(seite, laengs, t)
		if t > 0 and _vorrang(k, seite, laengs, t) <= 0.0:
			break
		if war_nass:
			if d.wasser[i] <= Daten.KEIN_WASSER:
				break
			d.wasser[i] += (spiegel - alt) * (1.0 - smoothstep(0.0, tiefe, t))
		else:
			if t > 0 and (d.wasser[i] > Daten.KEIN_WASSER or d.hoehen[i] >= spiegel):
				break
			d.wasser[i] = spiegel
			d.wasser_art[i] = ziel.art
			if d.stroemung_x:
				d.setze_stroemung(i, ziel.stroemung)
		d.wasser_soll[i] = maxf(d.wasser[i] - d.hoehen[i], 0.0)
	d.wasser[rand] = spiegel
