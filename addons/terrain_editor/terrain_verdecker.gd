@tool
extends OccluderInstance3D
## Unsichtbares Hindernis fuer Godots Occlusion Culling: Was komplett hinter einem Huegel liegt, wird nicht gezeichnet.
## Es liegt ueberall auf oder unter dem Boden. So verdeckt es eher etwas zu wenig, aber nie etwas Sichtbares.

const ZELLEN := 4 ## So viele Rasterzellen fasst ein Feld je Richtung zusammen, das sind 2 m.
const LUFT := 0.05 ## So tief liegt es mindestens unter dem Boden, in Metern.
const LOHNT_AB := 2.0 ## Auf flacheren Karten verdeckt der Boden nichts.

var _tiefste := PackedFloat32Array() ## Je Feld der tiefste Punkt des Bodens.


## Baut das Hindernis neu, nach einer Aenderung nur mit den Feldern in diesem Bereich.
func baue(daten: TerrainDaten, bereich := Rect2i()) -> void:
	var n := daten.punkte()
	var je := (n - 1) / ZELLEN
	if _tiefste.size() != je * je or not bereich.has_area():
		_tiefste.resize(je * je)
		bereich = Rect2i(0, 0, n, n)
	# Punkte auf der Grenze gehoeren zu beiden Feldern.
	var von := ((bereich.position - Vector2i.ONE) / ZELLEN).clampi(0, je - 1)
	var bis := (bereich.end / ZELLEN).clampi(0, je - 1)
	var h := daten.hoehen
	for fz in range(von.y, bis.y + 1):
		for fx in range(von.x, bis.x + 1):
			var tief := INF
			for z in range(fz * ZELLEN, (fz + 1) * ZELLEN + 1):
				for i in range(z * n + fx * ZELLEN, z * n + (fx + 1) * ZELLEN + 1):
					if h[i] < tief:
						tief = h[i]
			_tiefste[fz * je + fx] = tief
	var ganz_tief := INF
	var ganz_hoch := -INF
	for t in _tiefste:
		ganz_tief = minf(ganz_tief, t)
		ganz_hoch = maxf(ganz_hoch, t)
	if ganz_hoch - ganz_tief < LOHNT_AB:
		occluder = null
		return
	# Jede Ecke liegt so tief wie das tiefste Feld daran. Damit bleibt die Flaeche dazwischen ueberall unter dem Boden.
	var breite := ZELLEN * TerrainDaten.ZELLE
	var halb := daten.groesse * 0.5
	var ecken := PackedVector3Array()
	var dreiecke := PackedInt32Array()
	for z in je + 1:
		for x in je + 1:
			var x0 := maxi(x - 1, 0)
			var x1 := mini(x, je - 1)
			var z0 := maxi(z - 1, 0) * je
			var z1 := mini(z, je - 1) * je
			var tief := minf(minf(_tiefste[z0 + x0], _tiefste[z0 + x1]), minf(_tiefste[z1 + x0], _tiefste[z1 + x1]))
			ecken.append(Vector3(x * breite - halb, tief - LUFT, z * breite - halb))
			if x < je and z < je:
				var i := z * (je + 1) + x
				dreiecke.append_array(PackedInt32Array([i, i + 1, i + je + 1, i + 1, i + je + 2, i + je + 1]))
	var form := ArrayOccluder3D.new()
	form.set_arrays(ecken, dreiecke)
	occluder = form
