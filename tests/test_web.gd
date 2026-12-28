extends SceneTree
## Prueft den sparsamen Neuaufbau nach einem Strich: Der Editor auf dem Tablet baut nur, was sich geaendert hat, und muss
## trotzdem dasselbe zeigen wie ein frisch aufgebautes Terrain.
## Aufruf: godot --headless --path . --script res://tests/test_web.gd

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Aufkleberbild := preload("res://web/web_aufkleber.gd")
const WebEditor := preload("res://web/web_editor.gd")
const W := Pinsel.Werkzeug

var _fehler := 0
var _anzahl := 0


func _init() -> void:
	_laufe.call_deferred()


func _laufe() -> void:
	_pruefe_wo_objekte()
	await _pruefe_striche()
	_pruefe_netz_spaeter()
	await _pruefe_meer_spaeter()
	await _pruefe_shader()
	await _pruefe_editor()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe(gut: bool, was: String) -> void:
	_anzahl += 1
	if not gut:
		_fehler += 1
	print("  %s  %s" % ["ok    " if gut else "FEHLER", was])


func _welt(d: TerrainDaten) -> TerrainWelt:
	var t := TerrainWelt.new()
	t.merke_treffbar = true
	t.nur_zeichnen = true
	t.monster_spawnen = false
	t.daten = d
	root.add_child(t)
	return t


func _aufkleber(t: TerrainWelt) -> Node3D:
	var b := Aufkleberbild.new()
	b.terrain = t
	t.add_child(b)
	b.baue_neu()
	return b


## Fingerabdruck von allem, was ein Node mit seinen Kindern zeichnet.
func _abdruck(knoten: Node) -> Array:
	var aus := []
	if knoten is MeshInstance3D or knoten is MultiMeshInstance3D:
		var mesh: Mesh = knoten.mesh if knoten is MeshInstance3D else knoten.multimesh.mesh if knoten.multimesh else null
		var teil := [knoten.position, knoten.multimesh.instance_count if knoten is MultiMeshInstance3D and knoten.multimesh else 0]
		for f in mesh.get_surface_count() if mesh else 0:
			teil.append(hash(mesh.surface_get_arrays(f)))
		aus.append(teil)
	if knoten:
		for kind in knoten.get_children():
			aus.append_array(_abdruck(kind))
	return aus


func _bild(t: TerrainWelt, b: Node3D) -> Dictionary:
	var gruppen := []
	for g: Array in b._gruppen:
		gruppen.append([g[0].resource_path, g[1], g[2], _abdruck(b._gruppen[g].knoten)])
	gruppen.sort_custom(func(x: Array, y: Array) -> bool: return str(x.slice(0, 3)) < str(y.slice(0, 3)))
	return {
		objekte = t._objekte.map(_abdruck), lagen = t._gesetzt.values().map(func(g: Array) -> Array: return g[0].values() + g[1].values()),
		faelle = _abdruck(t._faelle), wasser = t._wasser.map(_abdruck), aufkleber = gruppen }


func _pruefe_wo_objekte() -> void:
	print("Wo sich Objekte geaendert haben")
	var a := TerrainObjektTyp.new()
	var b := TerrainObjektTyp.new()
	var eins := PackedFloat32Array([1, 2, 0, 1, 1, 5])
	var zwei := PackedFloat32Array([30, -8, 0, 1, 1, 5])
	var vorher := { typen = [a, b], objekte = [eins + zwei, eins] }
	_pruefe(not WebEditor.wo_objekte(vorher, { typen = [b, a], objekte = [eins, zwei + eins] }).has_area(), "Nur umsortiert aendert nichts")
	var wo := WebEditor.wo_objekte(vorher, { typen = [a, b], objekte = [eins, eins] })
	_pruefe(wo.has_point(Vector2(30, -8)) and wo.get_area() < 1.0, "Entfernt zaehlt nur sein Ort")
	wo = WebEditor.wo_objekte({ typen = [], objekte = [] }, vorher)
	_pruefe(wo.has_point(Vector2(1, 2)) and wo.has_point(Vector2(30, -8)), "Neue umfasst der Bereich alle")


func _pruefe_striche() -> void:
	print("Striche auf der Schaukarte")
	var t := _welt((load("res://beispiel/schau_karte.res") as TerrainDaten).duplicate(true))
	var bild := _aufkleber(t)
	await process_frame
	var d := t.daten
	_pruefe(t._sperre == null and t.find_children("*", "CollisionShape3D", true, false).all(func(f: Node) -> bool: return f == t._form), "Auf dem Tablet gibt es keine Kollision")
	_pruefe(t._aufkleber.get_child_count() == 0 and bild._gruppen.size() > 3, "Aufkleber liegen als Gitter da, nicht als Decals (%d Gruppen)" % bild._gruppen.size())
	var fall: Vector2 = t._fall_liste[0].mitte
	var klebt := Vector2(d.aufkleber[0][0], d.aufkleber[0][2])
	var kette := d.typen.filter(func(typ: TerrainObjektTyp) -> bool: return typ.art == TerrainObjektTyp.Art.KETTE)
	for fall_: Array in [
			["Huegel an einem Aufkleber", W.HOEHER, [klebt], false], ["Huegel am Wasserfall", W.HOEHER, [fall], false],
			["Neue Reihe", W.REIHE, [Vector2(-20, 30), Vector2(-5, 36)], false], ["Reihe durch andere", W.REIHE, [klebt + Vector2(-6, 0), klebt + Vector2(6, 2)], false],
			["Objekte entfernen", W.STREUEN, [Vector2(d.objekte[0][0], d.objekte[0][1])], true], ["Fluss", W.FLUSS, [Vector2(-60, -60), Vector2(-40, -50)], false]]:
		var vorher := t._objekte.duplicate()
		var p := Pinsel.new()
		p.werkzeug = fall_[1]
		p.radius = 5.0 if fall_[1] != W.FLUSS else 2.0
		p.typ = kette[0]
		p.umkehren = fall_[3]
		p.beginne(d, fall_[2][0])
		if Pinsel.ist_linie(p.werkzeug):
			p.linie(PackedVector2Array(fall_[2]))
		else:
			for k in 10:
				p.tupfe(fall_[2][0], 0.05)
		var strich := p.beende()
		_pruefe(not strich.is_empty(), "%s: aendert etwas" % fall_[0])
		if strich.is_empty():
			continue
		for zurueck in 2:
			if zurueck == 0:
				t.aktualisiere(p.bereich, p.ebenen)
				bild.aktualisiere(_wo_boden(d, strich.nachher), WebEditor.wo_objekte(strich.vorher, strich.nachher))
			else:
				t.wende_an(strich.vorher)
				bild.aktualisiere(_wo_boden(d, strich.vorher), WebEditor.wo_objekte(strich.nachher, strich.vorher))
			var frisch := _welt(d.duplicate(true))
			var bild_frisch := _aufkleber(frisch)
			var a := _bild(t, bild)
			var b := _bild(frisch, bild_frisch)
			var anders := a.keys().filter(func(was: String) -> bool: return a[was] != b[was])
			var geblieben := range(vorher.size()).filter(func(i: int) -> bool: return is_same(vorher[i], t._objekte[i])).size()
			_pruefe(anders.is_empty(), "%s%s: wie frisch gebaut, %d von %d Bloecken blieben stehen %s" % [fall_[0], ", rueckgaengig" if zurueck else "", geblieben, vorher.size(), anders])
			if zurueck == 0:
				_pruefe(geblieben >= vorher.size() * 0.7, "%s: das meiste bleibt stehen" % fall_[0])
			frisch.free()
	t.free()


func _wo_boden(d: TerrainDaten, zustand: Dictionary) -> Rect2:
	if not zustand.has("hoehen"):
		return Rect2()
	return Rect2(Vector2(zustand.bereich.position) * TerrainDaten.ZELLE - Vector2.ONE * d.groesse * 0.5, Vector2(zustand.bereich.size) * TerrainDaten.ZELLE)


func _fluss(d: TerrainDaten, pfad: PackedVector2Array, spaeter: bool) -> void:
	var p := Pinsel.new()
	p.werkzeug = W.FLUSS
	p.radius = 2.5
	p.netz_spaeter = spaeter
	p.beginne(d, pfad[0])
	p.linie(pfad)
	p.beende()


func _pruefe_netz_spaeter() -> void:
	print("Fluss zeigen, bevor das Flussnetz geordnet ist")
	var karten: Array[TerrainDaten] = []
	for spaeter: bool in [false, true]:
		var d := TerrainDaten.neu(128)
		_fluss(d, PackedVector2Array([Vector2(-40, 0), Vector2(0, 4), Vector2(40, 0)]), spaeter)
		_fluss(d, PackedVector2Array([Vector2(0, 45), Vector2(4, 20), Vector2(0, 4)]), spaeter) # Muendet, also ordnet das Netz um.
		karten.append(d)
	var gleich := func(was: StringName) -> bool: return karten[0].get(was) == karten[1].get(was)
	_pruefe([&"hoehen", &"wasser", &"boden_a", &"stroemung_x", &"stroemung_z"].all(gleich), "Am Ende steht dieselbe Karte da")


## Beim Loslassen darf das Meer den Editor nicht aufhalten. Die Wellen folgen in den Bildern danach und sind am Ende dieselben.
func _pruefe_meer_spaeter() -> void:
	print("Wellen erst nach dem Strich")
	var paare := [] # Je zwei Karten nebeneinander: einmal sofort gerechnet, einmal spaeter.
	for spaeter: bool in [false, true]:
		var paar: Array[TerrainWelt] = []
		for k in 2:
			var t := _welt(TerrainDaten.neu(64))
			t.position = Vector3(64 * k, 0, 1000 * int(spaeter)) # Die Paare liegen weit auseinander.
			t.meer_spaeter = spaeter
			paar.append(t)
		paare.append(paar)
	await process_frame
	var male := func(t: TerrainWelt, werkzeug: int, von: Vector2, bis: Vector2, radius: float) -> void:
		var p := Pinsel.new()
		p.werkzeug = werkzeug
		p.radius = radius
		p.staerke = 0.6
		p.beginne(t.daten, von)
		for i in 9:
			t.vorschau(p.tupfe(von.lerp(bis, i / 8.0), 0.05), p.tupfer_ebenen)
		p.beende()
		t.aktualisiere(p.bereich, p.ebenen)
	var hole := func(paar: Array[TerrainWelt]) -> int:
		var aufrufe := 0
		while aufrufe < 500 and paar.any(func(t: TerrainWelt) -> bool: return t.hole_meer_nach()):
			aufrufe += 1
			OS.delay_msec(1) # Gemessen wird nebenher.
		return aufrufe
	var wasser := func(paar: Array[TerrainWelt]) -> Array:
		return paar.map(func(t: TerrainWelt) -> Array: return t._wasser.map(func(m: MeshInstance3D) -> Array: return _abdruck(m).slice(1)))
	for schritt: Array in [
			["Neues Meer", 0, W.MEER, Vector2(-10, 10), Vector2(10, 12), 7.0],
			["Meer an der Grenze", 1, W.MEER, Vector2(-30, 10), Vector2(-15, 12), 6.0],
			["Meer bis zur Karte daneben", 0, W.MEER, Vector2(15, 10), Vector2(30, 12), 6.0],
			["Insel nahe der Grenze", 0, W.HOEHER, Vector2(24, 10), Vector2(27, 11), 3.0],
			["Huegel am Strand", 0, W.HOEHER, Vector2(-14, 2), Vector2(-4, 2), 4.0]]:
		for paar in paare:
			male.call(paar[schritt[1]], schritt[2], schritt[3], schritt[4], schritt[5])
		var davor: RefCounted = paare[1][schritt[1]]._meer
		var aufrufe: int = hole.call(paare[1])
		_pruefe(aufrufe > 0 and aufrufe < 500 and paare[1][schritt[1]]._meer != davor and wasser.call(paare[0]) == wasser.call(paare[1]), "%s: am Ende dieselben Wellen auf beiden Karten" % schritt[0])
	_pruefe(not paare[1][0].hole_meer_nach() and not paare[1][1].hole_meer_nach(), "Danach ist nichts mehr offen")
	var t: TerrainWelt = paare[1][0]
	male.call(t, W.MEER, Vector2(-20, -20), Vector2(-10, -20), 5.0)
	t.daten = TerrainDaten.neu(32) # Mitten in der Nacharbeit kommt eine kleinere Karte.
	_pruefe(not t.hole_meer_nach() and t._meer == null, "Eine neue Karte vergisst, was von der alten offen war")
	for paar in paare:
		for w: TerrainWelt in paar:
			w.free()


func _pruefe_shader() -> void:
	print("Schneller Boden")
	var e: Node = load("res://web/web_editor.tscn").instantiate()
	root.add_child(e)
	await process_frame
	var t: TerrainWelt = e._terrain
	var code := t._material.shader.code
	_pruefe(t.ist_schnell() and "#define SCHNELL 1" in code, "Der Editor im Browser nimmt den schnellen Shader")
	_pruefe("#define ANZEIGEN 1" in code, "Pinselkreis und Hoehenlinien bleiben trotzdem")
	var shader := t._material.shader
	t.daten.stelle_toenung_bereit()
	t.aktualisiere(t.daten.alles(), TerrainDaten.Ebene.FARBE)
	_pruefe(t._material.shader == shader, "Beim ersten Einfaerben muss der Browser nichts neu uebersetzen")
	e.free()


func _pruefe_editor() -> void:
	print("Bedienung")
	var e: Node = load("res://web/web_editor.tscn").instantiate()
	root.add_child(e)
	await process_frame
	e._stelle_ein("werkzeug", "fluss")
	var stift := func(vorgang: String, x: float) -> String: return "z|%s|7|pen|%.3f|0.6|0.5|0|0|0" % [vorgang, x]
	e._rueckstand = PackedStringArray([stift.call("ab", 0.4), stift.call("zieht", 0.45), stift.call("zieht", 0.5), stift.call("zieht", 0.55)])
	_pruefe(e._ist_ueberholt(1) and not e._ist_ueberholt(3) and not e._ist_ueberholt(0), "Vom schwebenden Stift zaehlt nur der letzte Punkt")
	e._verarbeite(e._rueckstand[0])
	_pruefe(e._maler == 7 and not e._ist_ueberholt(1), "Eine Linie bekommt jeden Punkt")
	for i in [1, 2, 3]:
		e._verarbeite(e._rueckstand[i])
	e._rueckstand.clear()
	e._verarbeite(stift.call("auf", 0.6))
	var d: TerrainDaten = e._terrain.daten
	_pruefe(e._linie_fertig and d.wasser.count(TerrainDaten.KEIN_WASSER) == d.wasser.size(), "Beim Loslassen steht erst die Spur im Bild")
	e._process(0.016)
	_pruefe(d.wasser.count(TerrainDaten.KEIN_WASSER) < d.wasser.size() and e._terrain._wasser.any(func(m: MeshInstance3D) -> bool: return m.mesh != null) and e._zurueck.is_empty(), "Im naechsten das Wasser")
	e._process(0.016)
	_pruefe(e._zurueck.size() == 1 and e._maler == -1 and not e._linie_fertig, "Dann die Nacharbeit")
	e._befiehl("zurueck", "")
	_pruefe(d.wasser.count(TerrainDaten.KEIN_WASSER) == d.wasser.size() and e._terrain._wasser.all(func(m: MeshInstance3D) -> bool: return m.mesh == null), "Rueckgaengig nimmt ihn ganz weg")
	var bild := root.get_viewport()
	for fall: Array in [["Zu langsam: das Bild wird groeber", 0.04, 0.02, true], ["Bringt es nichts, bleibt es scharf", 0.04, 0.04, false]]:
		bild.scaling_3d_scale = 0.7
		e._schaerfe_min = 0.4
		e._schaerfe_davor = 0.0
		e._messung = Vector2.ZERO
		for dauer: float in [fall[1], fall[2]]:
			for i in ceili(1.6 / dauer):
				e._bild_um = Time.get_ticks_usec() - int(dauer * 1000000.0)
				e._miss_tempo()
		_pruefe((bild.scaling_3d_scale < 0.69) == fall[3], "%s (%.2f)" % [fall[0], bild.scaling_3d_scale])
	bild.scaling_3d_scale = 1.0
	var zaehle := func(ab: int, takt: float) -> float: # Etwas ungenau, wie ein echter Bildschirm.
		var gezeichnet := 0
		for i in roundi(takt * 4.0):
			gezeichnet += int(e._ist_bild_faellig(ab + roundi(i * 1000000.0 / takt) + (i * 7919) % 1500))
		return gezeichnet / 4.0
	const START := 5000000
	for fall: Array in [[60.0, 0, 60], [120.0, 0, 60], [40.0, 0, 40], [60.0, 10, 60], [60.0, 16, 30], [120.0, 55, 30], [60.0, 61, 10], [120.0, 600, 10]]:
		e._aktiv_um = START
		e._faellig = 0
		var je_sekunde: float = zaehle.call(START + int(fall[1]) * 1000000, fall[0])
		_pruefe(absf(je_sekunde - fall[2]) < 0.8, "Seit %d s keine Eingabe, Bildschirm mit %.0f Hz: %.1f Bilder je Sekunde" % [fall[1], fall[0], je_sekunde])
	e._aktiv_um = START + 700000000
	_pruefe(e._ist_bild_faellig(START + 700000001), "Bei der naechsten Eingabe wird sofort gezeichnet")
	RenderingServer.render_loop_enabled = false
	e._laedt = true
	_pruefe(RenderingServer.render_loop_enabled, "Beim Laden zeichnet der Editor jedes Bild")
	e._laedt = false
	RenderingServer.render_loop_enabled = false
	e.free()
	_pruefe(RenderingServer.render_loop_enabled, "Und auch, wenn der Editor weg ist")
