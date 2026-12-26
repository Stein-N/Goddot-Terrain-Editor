extends "res://tests/test_terrain.gd"
## Prueft gemalte Gebiete: Staedte, Routen und Ereignisse samt Signalen und Musik.
## Aufruf: godot --headless --fixed-fps 60 --path . --script res://tests/test_gebiete.gd

const Art := TerrainGebiet.Art

var _gemeldet := []


func _laufe() -> void:
	_pruefe_malen()
	_pruefe_loeschen()
	_pruefe_speichern_gebiete()
	_pruefe_anzeige()
	await _pruefe_signale()
	await _pruefe_ereignisse()
	await _pruefe_zwei_karten()
	await _pruefe_musik()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _gebiet(name_: String, art := Art.STADT) -> TerrainGebiet:
	var g := TerrainGebiet.new()
	g.name = name_
	g.art = art
	return g


func _klang() -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	var stille := PackedByteArray()
	stille.resize(8000)
	s.data = stille
	s.mix_rate = 8000
	return s


func _setze(d: TerrainDaten, g: TerrainGebiet, ort: Vector2, radius: float, weg := false) -> Dictionary:
	var p := _pinsel(W.GEBIET, radius)
	p.gebiet = g
	p.umkehren = weg
	return _male(p, d, [ort])


func _namen(liste: Array[TerrainGebiet]) -> Array:
	return liste.map(func(g: TerrainGebiet) -> String: return g.name)


func _bits(d: TerrainDaten, x: float, z: float) -> int:
	return d.gebiete_bits(Vector2(x, z))


func _pruefe_malen() -> void:
	print("Malen")
	var d := TerrainDaten.neu(64)
	var stadt := _gebiet("Stadt")
	var wache := _gebiet("Wache", Art.EREIGNIS)
	var erster := _setze(d, stadt, Vector2.ZERO, 10.0)
	var zweiter := _setze(d, wache, Vector2(5, 0), 3.0)
	_pruefe(_bits(d, 0, 0) == 1 and _bits(d, 5, 0) == 3 and _bits(d, 20, 0) == 0, "Ein Ereignis liegt in der Stadt, ohne ein Loch hineinzuschneiden")
	d.schreibe(zweiter.vorher)
	_pruefe(_bits(d, 5, 0) == 1 and d.gebiete_typen == [stadt], "Rueckgaengig")
	d.schreibe(zweiter.nachher)
	_pruefe(_bits(d, 5, 0) == 3 and d.gebiete_typen == [stadt, wache], "Wiederholen")
	_setze(d, stadt, Vector2(5, 0), 2.0, true)
	_pruefe(_bits(d, 5, 0) == 2 and _bits(d, 0, 0) == 1, "Radieren nimmt nur das gewaehlte weg")
	d.schreibe(d.in_groesse(128))
	_pruefe(d.ist_gueltig() and _bits(d, 5, 0) == 2 and _bits(d, 0, 0) == 1 and _bits(d, 50, 50) == 0, "Kartengroesse aendern behaelt sie")
	d = TerrainDaten.neu(64)
	d.schreibe(_setze(d, stadt, Vector2.ZERO, 10.0).vorher)
	_pruefe(_bits(d, 0, 0) == 0 and d.gebiete_typen.is_empty() and d.ist_gueltig() and not erster.is_empty(), "Der allererste Strich laesst sich zuruecknehmen")
	_pruefe(_setze(d, _gebiet("Nie gemalt"), Vector2.ZERO, 5.0, true).is_empty(), "Radieren ohne gemaltes Gebiet aendert nichts")
	for i in 40:
		_setze(d, _gebiet("G%d" % i), Vector2.ZERO, 2.0)
	_pruefe(d.gebiete_typen.size() == TerrainDaten.GEBIETE_MAX and _bits(d, 0, 0) == (1 << 31) - 1, "31 uebereinander gehen, danach ist Schluss")


func _pruefe_loeschen() -> void:
	print("Loeschen")
	var d := TerrainDaten.neu(64)
	var alle: Array[TerrainGebiet] = []
	for i in TerrainDaten.GEBIETE_MAX:
		alle.append(_gebiet("G%d" % i))
		_setze(d, alle[i], Vector2(-20 + (i % 3) * 20, 0), 6.0)
	var vorher := d.lies(d.alles(), TerrainDaten.Ebene.GEBIETE)
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var davor := [_namen(t.gebiete_bei(Vector3(-20, 0, 0))), _namen(t.gebiete_bei(Vector3.ZERO)), _namen(t.gebiete_bei(Vector3(20, 0, 0)))]
	for weg: int in [0, 13, 30]:
		d.schreibe(d.ohne_gebiet(alle[weg]))
	var gut := true
	for i in 3:
		davor[i] = davor[i].filter(func(n: String) -> bool: return n not in ["G0", "G13", "G30"])
		gut = gut and _namen(t.gebiete_bei(Vector3(-20 + i * 20, 0, 0))) == davor[i]
	_pruefe(gut and d.ist_gueltig() and d.gebiete_typen.size() == 28, "Erstes, mittleres und letztes geloescht, alle anderen bleiben, wo sie sind")
	d.schreibe(vorher)
	_pruefe(d.gebiete_typen == alle and t.gebiete_bei(Vector3(20, 0, 0)).size() == 10, "Rueckgaengig")
	for g in alle:
		d.schreibe(d.ohne_gebiet(g))
	_pruefe(d.gebiete.is_empty() and d.gebiete_typen.is_empty() and d.ist_gueltig(), "Nach dem letzten ist nichts mehr uebrig")
	t.free()


func _pruefe_speichern_gebiete() -> void:
	print("Speichern")
	var d := TerrainDaten.neu(64)
	var g := _gebiet("Hafen")
	g.musik = _klang()
	g.eigenschaften = { "stufe": 12 }
	_setze(d, g, Vector2(3, 4), 5.0)
	var pfad := "user://test_gebiete.res"
	ResourceSaver.save(d, pfad, ResourceSaver.FLAG_COMPRESS)
	var neu := ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE) as TerrainDaten
	_pruefe(neu.gebiete == d.gebiete and neu.gebiete_typen[0].name == "Hafen" and neu.gebiete_typen[0].eigenschaften.stufe == 12 and neu.gebiete_typen[0].musik != null, "Gebiet, Musik und Eigenschaften kommen zurueck")
	DirAccess.remove_absolute(pfad)
	var alt := load("res://beispiel/beispiel_karte.res") as TerrainDaten
	_pruefe(alt.ist_gueltig() and alt.gebiete_bits(Vector2.ZERO) == 0, "Karten aus Version 1.0.0 laden weiter")


func _pruefe_anzeige() -> void:
	print("Anzeige im Editor")
	var t := TerrainWelt.new()
	t.daten = TerrainDaten.neu(64)
	root.add_child(t)
	var a := _gebiet("A")
	var b := _gebiet("B")
	a.farbe = Color.RED
	t.zeige_gebiete(a)
	var strich := _setze(t.daten, a, Vector2.ZERO, 8.0)
	t.vorschau(strich.nachher.bereich, TerrainDaten.Ebene.GEBIETE)
	var farben: PackedColorArray = t._material.get_shader_parameter(&"zonen_farben")
	var mitte := (64 * 129 + 64) * 2
	_pruefe(farben[1] == Color.RED and t._gebiet_bild[mitte] == 1 and t._gebiet_bild[mitte + 1] == 0, "Ein neues Gebiet ist schon beim ersten Abdruck farbig")
	strich = _setze(t.daten, b, Vector2(2, 0), 4.0)
	t.vorschau(strich.nachher.bereich, TerrainDaten.Ebene.GEBIETE)
	_pruefe(t._gebiet_bild[mitte] == 1 and t._gebiet_bild[mitte + 1] == 2, "Das gewaehlte liegt oben, das andere darunter")
	var teil := t._gebiet_bild.duplicate()
	t.zeige_gebiete(a)
	_pruefe(teil == t._gebiet_bild, "Teilweise neu gezeichnet gleicht ganz neu gezeichnet")
	t.zeige_gebiete(b)
	_pruefe(t._gebiet_bild[mitte] == 2 and t._gebiet_bild[mitte + 1] == 1, "Nach dem Wechsel liegt das andere oben")
	t.wende_an(strich.vorher)
	_pruefe(t._gebiet_bild[mitte] == 1 and t._gebiet_bild[mitte + 1] == 0, "Rueckgaengig aktualisiert die Anzeige")
	t.zeige_zonen(true)
	_pruefe(t._gebiet_bild.is_empty() and t._gebiet_oben == -1, "Spawn-Zonen loesen die Anzeige ab")
	t.free()
	var gross := TerrainWelt.new()
	gross.daten = TerrainDaten.neu(256)
	root.add_child(gross)
	_setze(gross.daten, a, Vector2.ZERO, 30.0)
	gross.zeige_gebiete(a)
	var start := Time.get_ticks_usec()
	gross.zeige_gebiete(a)
	print("  Ganze Karte mit 256 m zeigen: %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	start = Time.get_ticks_usec()
	for i in 10:
		var s := _pinsel(W.GEBIET, 10.0)
		s.gebiet = a
		s.beginne(gross.daten, Vector2.ZERO)
		gross.vorschau(s.tupfe(Vector2(i, 0)), TerrainDaten.Ebene.GEBIETE)
	print("  Pinsel 20 m, je Abdruck: %.1f ms" % ((Time.get_ticks_usec() - start) / 10000.0))
	gross.free()


func _horche(t: TerrainWelt) -> void:
	t.gebiet_betreten.connect(func(g: TerrainGebiet) -> void: _gemeldet.append("+" + g.name))
	t.gebiet_verlassen.connect(func(g: TerrainGebiet) -> void: _gemeldet.append("-" + g.name))
	t.gebiet_ereignis.connect(func(e: StringName, g: TerrainGebiet) -> void: _gemeldet.append("!%s@%s" % [e, g.name]))


func _geh(figur: Node3D, x: float, z := 0.0) -> Array:
	_gemeldet.clear()
	figur.global_position = Vector3(x, 0, z)
	await physics_frame
	await physics_frame
	return _gemeldet.duplicate()


func _neue_welt(d: TerrainDaten, figur: Node3D, ort := Vector3.ZERO) -> TerrainWelt:
	var t := TerrainWelt.new()
	t.daten = d
	t.spieler = figur
	t.position = ort
	return t


func _pruefe_signale() -> void:
	print("Signale")
	var d := TerrainDaten.neu(64)
	var stadt := _gebiet("Stadt")
	var markt := _gebiet("Markt", Art.SONSTIGES)
	_setze(d, stadt, Vector2.ZERO, 10.0)
	_setze(d, markt, Vector2(6, 0), 3.0)
	var figur := Node3D.new()
	root.add_child(figur)
	var t := _neue_welt(d, figur)
	_horche(t)
	root.add_child(t)
	await process_frame
	var hier := await _geh(figur, 0.0)
	_pruefe(t.gebiete_hier() == [stadt], "Wer beim Start schon darin steht, ist drin")
	hier = await _geh(figur, 6.0)
	_pruefe(hier == ["+Markt"] and t.gebiete_hier() == [stadt, markt] and t.gebiet_bei(figur.global_position) == markt, "In den Markt, ohne die Stadt zu verlassen")
	stadt.rang = 1
	_pruefe(t.gebiet_bei(figur.global_position) == stadt, "Der Rang entscheidet, welches das wichtigste ist")
	stadt.rang = 0
	hier = await _geh(figur, 0.0)
	_pruefe(hier == ["-Markt"], "Und wieder hinaus")
	_gemeldet.clear()
	for i in 20:
		figur.global_position.x = -10.0 + (0.3 if i % 2 else -0.3)
		await physics_frame
	_pruefe(_gemeldet.is_empty(), "Auf der Grenze flackert nichts")
	hier = await _geh(figur, 25.0)
	_pruefe(hier == ["-Stadt"] and t.gebiet_bei(figur.global_position) == null, "Draussen")
	hier = await _geh(figur, -200.0)
	_pruefe(hier.is_empty(), "Neben der Karte passiert nichts")
	hier = await _geh(figur, 0.0)
	root.remove_child(t)
	for i in 3:
		await physics_frame
	root.add_child(t)
	await process_frame
	hier = await _geh(figur, 0.0)
	_pruefe(t.gebiete_hier() == [stadt], "Eine Karte, die aus dem Baum genommen wurde, meldet danach wieder")
	figur.free()
	await physics_frame
	await physics_frame
	_pruefe(t.gebiete_hier().is_empty(), "Verschwindet die Figur, ist sie nirgends mehr")
	t.free()


func _pruefe_ereignisse() -> void:
	print("Ereignisse")
	var d := TerrainDaten.neu(64)
	var immer := _gebiet("Tor", Art.EREIGNIS)
	immer.ereignis = &"tor"
	var einmal := _gebiet("Wache", Art.EREIGNIS)
	einmal.ereignis = &"wache"
	einmal.einmalig = true
	_setze(d, immer, Vector2(-10, 0), 3.0)
	_setze(d, einmal, Vector2(10, 0), 3.0)
	var figur := Node3D.new()
	root.add_child(figur)
	var t := _neue_welt(d, figur)
	_horche(t)
	root.add_child(t)
	await process_frame
	await _geh(figur, 0.0)
	var erst := await _geh(figur, -10.0)
	await _geh(figur, 0.0)
	_pruefe(erst == ["+Tor", "!tor@Tor"] and await _geh(figur, -10.0) == erst, "Loest jedes Mal aus")
	await _geh(figur, 0.0)
	erst = await _geh(figur, 10.0)
	await _geh(figur, 0.0)
	_pruefe(erst == ["+Wache", "!wache@Wache"] and await _geh(figur, 10.0) == ["+Wache"], "Einmalig nur beim ersten Mal")
	_pruefe(TerrainWelt.erledigte_ereignisse == [&"wache"], "Steht zum Speichern bereit")
	TerrainWelt.erledigte_ereignisse.clear()
	await _geh(figur, 0.0)
	_pruefe(await _geh(figur, 10.0) == ["+Wache", "!wache@Wache"], "Neuer Spielstand, neues Ereignis")
	TerrainWelt.erledigte_ereignisse.clear()
	t.free()
	figur.free()


func _pruefe_zwei_karten() -> void:
	print("Zwei Karten")
	var route := _gebiet("Route", Art.ROUTE)
	var links := TerrainDaten.neu(64)
	var rechts := TerrainDaten.neu(64)
	_setze(links, route, Vector2(32, 0), 8.0)
	_setze(rechts, route, Vector2(-32, 0), 8.0)
	var figur := Node3D.new()
	root.add_child(figur)
	figur.global_position = Vector3(20, 0, 0)
	for reihenfolge: Array in [[links, 0.0, rechts, 64.0], [rechts, 64.0, links, 0.0]]:
		var a := _neue_welt(reihenfolge[0], figur, Vector3(reihenfolge[1], 0, 0))
		var b := _neue_welt(reihenfolge[2], figur, Vector3(reihenfolge[3], 0, 0))
		for t: TerrainWelt in [a, b]:
			_horche(t)
			root.add_child(t)
		await process_frame
		await _geh(figur, 10.0)
		_gemeldet.clear()
		for i in 81:
			figur.global_position = Vector3(20 + i * 0.3, 0, 0)
			await physics_frame
		await physics_frame
		_pruefe(_gemeldet == ["+Route", "-Route"], "Ueber die Kartengrenze bleibt es eine Route %s" % [_gemeldet])
		a.free()
		b.free()
	figur.free()


func _laeuft(k: Node) -> Dictionary:
	var aus := {}
	for musik: AudioStream in k._spieler:
		aus[musik] = snappedf(k._spieler[musik][1], 0.01)
	return aus


func _pruefe_musik() -> void:
	print("Musik")
	var stadt := _gebiet("Stadt")
	stadt.musik = _klang()
	stadt.ueberblendung = 0.5
	var laden := _gebiet("Laden")
	laden.musik = _klang()
	laden.ueberblendung = 0.5
	var stumm := _gebiet("Platz")
	var d := TerrainDaten.neu(64)
	_setze(d, stadt, Vector2.ZERO, 12.0)
	_setze(d, laden, Vector2(8, 0), 3.0)
	_setze(d, stumm, Vector2(-8, 0), 3.0)
	var figur := Node3D.new()
	root.add_child(figur)
	figur.global_position = Vector3(25, 0, 0)
	var t := _neue_welt(d, figur)
	t.grundmusik = _klang()
	root.add_child(t)
	for i in 180:
		await process_frame
	var k: Node = root.get_node("TerrainGebiete")
	_pruefe(_laeuft(k) == { t.grundmusik: 1.0 }, "Draussen laeuft die Grundmusik")
	await _geh(figur, 0.0)
	for i in 12:
		await process_frame
	var mitten := _laeuft(k)
	_pruefe(mitten.size() == 2 and mitten[stadt.musik] > 0.2 and mitten[stadt.musik] < 0.8 and absf(mitten[stadt.musik] + mitten[t.grundmusik] - 1.0) < 0.05, "In der Stadt blendet beides ineinander")
	for i in 40:
		await process_frame
	_pruefe(_laeuft(k) == { stadt.musik: 1.0 }, "Danach laeuft nur noch die Stadt")
	var spieler: AudioStreamPlayer = k._spieler[stadt.musik][0]
	await _geh(figur, -8.0)
	await create_timer(1.0).timeout
	_pruefe(_laeuft(k) == { stadt.musik: 1.0 } and spieler.playing, "Ein Gebiet ohne Musik laesst sie weiterlaufen, auch ohne Schleife in der Datei")
	await _geh(figur, 8.0)
	await create_timer(1.0).timeout
	_pruefe(_laeuft(k) == { laden.musik: 1.0 }, "Bei gleichem Rang gewinnt das zuletzt betretene")
	stadt.rang = 1
	await create_timer(1.0).timeout
	_pruefe(_laeuft(k) == { stadt.musik: 1.0 }, "Sonst der hoehere Rang")
	stadt.lautstaerke = -12.0
	await create_timer(0.1).timeout
	_pruefe(is_equal_approx(k._spieler[stadt.musik][0].volume_db, -12.0), "Lautstaerke")
	t.gebiete_musik = false
	await create_timer(1.0).timeout
	_pruefe(_laeuft(k).is_empty(), "Fuer einen Kampf abschalten")
	t.gebiete_musik = true
	await create_timer(1.0).timeout
	# Szenenwechsel: Die neue Karte hat dieselbe Musik.
	spieler = k._spieler[stadt.musik][0]
	t.free()
	await physics_frame
	await physics_frame
	var zweite := _neue_welt(d, figur)
	figur.global_position = Vector3.ZERO
	root.add_child(zweite)
	await create_timer(1.0).timeout
	_pruefe(is_instance_valid(spieler) and _laeuft(k) == { stadt.musik: 1.0 } and k._spieler[stadt.musik][0] == spieler, "Nach einem Szenenwechsel laeuft dieselbe Musik ohne Neustart weiter")
	zweite.free()
	figur.free()
	await create_timer(1.5).timeout
	_pruefe(not is_instance_valid(k) and root.find_children("*", "AudioStreamPlayer", true, false).is_empty(), "Ohne Karte klingt sie aus und raeumt auf")
