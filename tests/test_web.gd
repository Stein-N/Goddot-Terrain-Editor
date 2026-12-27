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
		faelle = _abdruck(t._faelle), wasser = t._wasser.map(_abdruck), kanten = _abdruck(t._kanten), aufkleber = gruppen }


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
	_pruefe(t._sperre == null and t._kanten_sperre == null and t.find_children("*", "CollisionShape3D", true, false).all(func(f: Node) -> bool: return f == t._form), "Auf dem Tablet gibt es keine Kollision")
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
	e.free()
