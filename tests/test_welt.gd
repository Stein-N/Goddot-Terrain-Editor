extends "res://tests/test_terrain.gd"
## Prueft Streupinsel, Spawn-Zonen, Kartenanschluss sowie Becken, Nebel und Ton am Wasserfall.
## Aufruf: godot --headless --fixed-fps 60 --path . --script res://tests/test_welt.gd

const S := TerrainDaten.Seite


func _laufe() -> void:
	_pruefe_streuen()
	_pruefe_zonen()
	_pruefe_anschluss()
	_pruefe_wasserfall()
	await _pruefe_spawner()
	await _pruefe_gefuellte_zone()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _orte(d: TerrainDaten, typ: TerrainObjektTyp) -> PackedVector2Array:
	var aus := PackedVector2Array()
	var nr := d.typen.find(typ)
	if nr >= 0:
		for i in range(0, d.objekte[nr].size(), 6):
			aus.append(Vector2(d.objekte[nr][i], d.objekte[nr][i + 1]))
	return aus


func _pruefe_streuen() -> void:
	print("Streupinsel")
	var blumen := _typ("7_blumen")
	var steine := _typ("8_steine")
	var d := TerrainDaten.neu(64)
	var weg := _pinsel(W.STRASSE, 1.5)
	weg.boden = B.PFLASTER
	_ziehe(weg, d, Vector2(-20, 0), Vector2(20, 0))
	_male(_pinsel(W.SEE, 4.0), d, [Vector2(0, 14)])
	var p := _pinsel(W.STREUEN, 6.0)
	p.streu_typen = [blumen, steine] as Array[TerrainObjektTyp]
	var strecke: Array[Vector2] = []
	for i in 21:
		strecke.append(Vector2(-10 + i, 6))
	var strich := _male(p, d, strecke)
	var orte := _orte(d, blumen)
	_pruefe(orte.size() > 25 and _orte(d, steine).size() > 3, "Blumen (%d) und Steine (%d) gemischt" % [orte.size(), _orte(d, steine).size()])
	var enge := INF
	var falsch := 0
	for i in orte.size():
		if d.boden_bei(orte[i]) == B.PFLASTER or d.wasser_bei(orte[i]) > TerrainDaten.KEIN_WASSER:
			falsch += 1
		for k in i:
			enge = minf(enge, orte[i].distance_to(orte[k]))
	_pruefe(falsch == 0, "Strasse und Wasser bleiben frei")
	_pruefe(enge > 0.6, "Nichts steht aufeinander (kleinster Abstand %.2f m)" % enge)
	var anzahl := orte.size()
	_male(p, d, strecke)
	_male(p, d, strecke)
	_pruefe(_orte(d, blumen).size() < anzahl * 1.5, "Mehrfaches Uebermalen ueberfuellt nicht (%d -> %d)" % [anzahl, _orte(d, blumen).size()])
	var steine_vorher := _orte(d, steine).size()
	p.umkehren = true
	p.streu_typen = [blumen] as Array[TerrainObjektTyp]
	_male(p, d, strecke)
	_pruefe(_orte(d, blumen).size() < anzahl / 4 and _orte(d, steine).size() == steine_vorher, "Umschalt entfernt nur den gewaehlten Typ")
	d.schreibe(strich.vorher)
	_pruefe(_orte(d, blumen).is_empty(), "Rueckgaengig raeumt auf")


func _einfache_szene() -> PackedScene:
	var n := CharacterBody3D.new()
	var f := CollisionShape3D.new()
	f.shape = SphereShape3D.new()
	f.position.y = 0.5
	n.add_child(f)
	f.owner = n
	var s := PackedScene.new()
	s.pack(n)
	n.free()
	return s


func _neue_zone(hoechstens: int, wasser := false) -> TerrainSpawnZone:
	var z := TerrainSpawnZone.new()
	z.hoechstens = hoechstens
	z.nachschub = 3.0
	z.naechstens = 5.0
	z.weitestens = 25.0
	z.verschwindet_ab = 40.0
	var e := TerrainSpawnEintrag.new()
	e.szene = _einfache_szene()
	e.im_wasser = wasser
	e.platz = 1.5 if wasser else 0.7
	z.monster = [e] as Array[TerrainSpawnEintrag]
	return z


func _pruefe_zonen() -> void:
	print("Spawn-Zonen malen")
	var d := TerrainDaten.neu(64)
	var p := _pinsel(W.ZONE, 8.0)
	p.zone = _neue_zone(3)
	var strich := _male(p, d, [Vector2(-10, 0)])
	p.zone = _neue_zone(4)
	_male(p, d, [Vector2(10, 0)])
	_pruefe(d.zone_bei(Vector2(-10, 0)) == 1 and d.zone_bei(Vector2(10, 0)) == 2 and d.zone_bei(Vector2(0, 20)) == 0, "Zwei Zonen nebeneinander")
	d.schreibe(d.in_groesse(128))
	_pruefe(d.ist_gueltig() and d.zone_bei(Vector2(10, 0)) == 2, "Kartengroesse aendern behaelt sie")
	d = TerrainDaten.neu(64)
	p.zone = _neue_zone(3)
	strich = _male(p, d, [Vector2(-10, 0)])
	d.schreibe(strich.vorher)
	_pruefe(d.zone_bei(Vector2(-10, 0)) == 0 and d.zonen_typen.is_empty(), "Rueckgaengig")
	d.schreibe(strich.nachher)
	_pruefe(d.zone_bei(Vector2(-10, 0)) == 1, "Wiederholen")
	var erste := p.zone
	for i in 2:
		p.zone = _neue_zone(4 + i)
		_male(p, d, [Vector2(-10 + 20 * (i + 1), 0)])
	var vorher := d.lies(d.alles(), TerrainDaten.Ebene.ZONEN)
	var mitte := d.zonen_typen[1]
	var letzte := d.zonen_typen[2]
	d.schreibe(d.ohne_zone(mitte))
	_pruefe(d.ist_gueltig() and not d.zonen_typen.has(mitte) and d.zone_bei(Vector2(10, 0)) == 0, "Geloeschte Zone ist von der Karte weg")
	_pruefe(d.zonen_typen[d.zone_bei(Vector2(-10, 0)) - 1] == erste and d.zonen_typen[d.zone_bei(Vector2(30, 0)) - 1] == letzte, "Die anderen Zonen bleiben, wo sie sind")
	d.schreibe(vorher)
	_pruefe(d.zonen_typen[d.zone_bei(Vector2(10, 0)) - 1] == mitte and d.zonen_typen[d.zone_bei(Vector2(30, 0)) - 1] == letzte, "Loeschen rueckgaengig")
	for z in d.zonen_typen.duplicate():
		d.schreibe(d.ohne_zone(z))
	_pruefe(d.ist_gueltig() and d.zonen.is_empty() and d.zonen_typen.is_empty(), "Nach der letzten Zone ist nichts mehr uebrig")


func _pruefe_spawner() -> void:
	print("Monster erscheinen")
	seed(9)
	var d := TerrainDaten.neu(128)
	_male(_pinsel(W.SEE, 10.0), d, [Vector2(30, 0)])
	var zone := _neue_zone(6)
	zone.monster.append(_neue_zone(1, true).monster[0])
	var p := _pinsel(W.ZONE, 22.0)
	p.zone = zone
	_male(p, d, [Vector2(0, 0), Vector2(24, 0)])
	var t := TerrainWelt.new()
	t.daten = d
	t.position = Vector3(200, 3, 50)
	root.add_child(t)
	var s := Node3D.new()
	s.add_to_group(&"spieler")
	root.add_child(s)
	s.global_position = t.position + Vector3(15, 0, 0)
	t.spieler = s
	var orte: Array[Vector3] = []
	var weg := [0]
	t.monster_erschienen.connect(func(m: Node3D, z: TerrainSpawnZone) -> void:
		orte.append(m.global_position)
		if z != zone:
			_fehler += 1)
	t.monster_verschwunden.connect(func(_m: Node3D, _z: TerrainSpawnZone) -> void: weg[0] += 1)
	for i in 360:
		await physics_frame
	_pruefe(t.monster().size() == 6, "Es werden genau so viele wie eingestellt (%d)" % t.monster().size())
	var falsch := 0
	var nass := 0
	for o in orte:
		if t.spawn_zone_bei(o) != zone or o.distance_to(s.global_position) < 4.9:
			falsch += 1
		if t.ist_wasser(o):
			nass += 1
			if absf(o.y - t.wasserhoehe_bei(o)) > 0.01:
				falsch += 1
		elif absf(o.y - t.hoehe_bei(o)) > 0.1:
			falsch += 1
	_pruefe(falsch == 0, "Alle in der Zone, mit Abstand zum Spieler und auf dem Boden oder Wasser")
	_pruefe(nass > 0 and nass < orte.size(), "Schwimmer im See (%d), die anderen an Land (%d)" % [nass, orte.size() - nass])
	t.monster()[0].queue_free()
	for i in 90:
		await physics_frame
	_pruefe(t.monster().size() == 5, "Nach dem Entfernen kommt nicht sofort Ersatz")
	for i in 180:
		await physics_frame
	_pruefe(t.monster().size() == 6, "aber nach der eingestellten Zeit")
	s.global_position = t.position + Vector3(-60, 0, -60)
	for i in 60:
		await physics_frame
	_pruefe(t.monster().is_empty() and weg[0] == 6, "Weit weg vom Spieler verschwinden sie")
	s.global_position = t.position + Vector3(10, 0, 0)
	t.monster_spawnen = false
	for i in 60:
		await physics_frame
	_pruefe(t.monster().is_empty(), "monster_spawnen schaltet alles aus")
	t.queue_free()
	s.queue_free()
	await process_frame


func _pruefe_gefuellte_zone() -> void:
	print("Zone von Anfang an gefuellt")
	seed(4)
	var d := TerrainDaten.neu(128)
	# Eine grosse Zone rund um den Spieler und eine kleine weit weg.
	var nah := _neue_zone(20)
	var fern := _neue_zone(5)
	for z: TerrainSpawnZone in [nah, fern]:
		z.von_anfang_an = true
		var p := _pinsel(W.ZONE, 18.0 if z == nah else 5.0)
		p.zone = z
		_male(p, d, [Vector2.ZERO if z == nah else Vector2(52, 52)])
	var t := TerrainWelt.new()
	t.daten = d
	t.position = Vector3(30, 2, -20)
	root.add_child(t)
	var s := Node3D.new()
	root.add_child(s)
	s.global_position = t.position
	t.spieler = s
	for i in 6:
		await physics_frame
	var in_zone := func(z: TerrainSpawnZone) -> Array: return t.monster().filter(func(m: Node3D) -> bool: return m.get_meta(&"spawn_zone") == z)
	_pruefe(in_zone.call(nah).size() == 20 and in_zone.call(fern).size() == 5, "Nach einer Zehntelsekunde sind beide voll (%d und %d)" % [in_zone.call(nah).size(), in_zone.call(fern).size()])
	var falsch := 0
	var viertel := {}
	for m: Node3D in t.monster():
		if t.spawn_zone_bei(m.global_position) != m.get_meta(&"spawn_zone") or m.global_position.distance_to(s.global_position) < 2.9:
			falsch += 1
		if m.get_meta(&"spawn_zone") == nah:
			viertel[Vector2i(int(m.global_position.x > t.position.x), int(m.global_position.z > t.position.z))] = true
	_pruefe(falsch == 0 and viertel.size() == 4, "Alle in ihrer Zone, ueber die ganze Flaeche verteilt und keines auf dem Spieler")
	s.global_position = t.position + Vector3(-500, 0, 0)
	for i in 60:
		await physics_frame
	_pruefe(t.monster().size() == 25, "Sie bleiben, auch wenn der Spieler weit weg ist")
	s.global_position = t.position
	for m: Node3D in in_zone.call(nah).slice(0, 2):
		m.queue_free()
	for i in 60:
		await physics_frame
	_pruefe(in_zone.call(nah).size() == 18, "Besiegte werden nicht sofort ersetzt")
	var neue: Array[Node3D] = []
	t.monster_erschienen.connect(func(m: Node3D, _z: TerrainSpawnZone) -> void: neue.append(m))
	for i in 240:
		await physics_frame
	_pruefe(in_zone.call(nah).size() == 20 and neue.size() == 2 and neue.all(func(m: Node3D) -> bool: return m.global_position.distance_to(s.global_position) >= nah.naechstens - 0.1), "Danach kommt Nachschub, mit Abstand zum Spieler")
	t.entferne_monster()
	t.monster_spawnen = false
	for i in 40:
		await physics_frame
	var leer := t.monster().is_empty()
	t.monster_spawnen = true
	for i in 20:
		await physics_frame
	_pruefe(leer and t.monster().size() == 25, "Nach entferne_monster() fuellt sich die Zone neu, sobald es wieder erlaubt ist")
	t.free()
	s.free()

	# Ohne Spieler, und mit mehr Monstern, als hineinpassen.
	d = TerrainDaten.neu(64)
	var eng := _neue_zone(40)
	eng.von_anfang_an = true
	var p := _pinsel(W.ZONE, 2.5)
	p.zone = eng
	_male(p, d, [Vector2.ZERO])
	t = TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var zeit := Time.get_ticks_msec()
	for i in 6:
		await physics_frame
	_pruefe(t.monster().size() > 4 and t.monster().size() < 40, "Ohne Spieler gefuellt, und nur so viele, wie Platz haben (%d, %d ms)" % [t.monster().size(), Time.get_ticks_msec() - zeit])
	t.free()
	await process_frame


func _huegel(d: TerrainDaten, saat: int) -> void:
	seed(saat)
	for i in 60:
		_male(_pinsel(W.HOEHER, 9.0), d, [Vector2(randf_range(-34, 34), randf_range(-34, 34))])


func _groesste_kluft(a: TerrainDaten, seite: S, b: TerrainDaten) -> float:
	var kluft := 0.0
	for i in a.punkte():
		kluft = maxf(kluft, absf(a.hoehen[a._randpunkt(seite, i, 0)] - b.hoehen[b._randpunkt(TerrainDaten.gegenueber(seite), i, 0)]))
	return kluft


func _pruefe_anschluss() -> void:
	print("Karten anschliessen")
	var stadt := TerrainDaten.neu(64)
	_huegel(stadt, 1)
	var weg := _pinsel(W.STRASSE, 2.0)
	weg.boden = B.PFLASTER
	_ziehe(weg, stadt, Vector2(5, 0), Vector2(5, -32))
	_ziehe(_pinsel(W.FLUSS, 2.0), stadt, Vector2(-15, 0), Vector2(-15, -32))
	for seite: S in [S.NORD, S.OST, S.SUED, S.WEST]:
		var route := TerrainDaten.neu(64)
		_huegel(route, 2)
		var vorher := route.hoehen.duplicate()
		var davor := _groesste_kluft(route, seite, stadt)
		route.schliesse_an(seite, stadt, 8.0)
		_pruefe(davor > 0.3 and _groesste_kluft(route, seite, stadt) < 0.0001, "%s: Kante passt genau (vorher %.1f m Versatz)" % [S.keys()[seite], davor])
		var mitte := 64 * 129 + 64
		_pruefe(route.hoehen[mitte] == vorher[mitte], "%s: die Kartenmitte bleibt unberuehrt" % S.keys()[seite])
	var route := TerrainDaten.neu(64)
	route.schliesse_an(S.SUED, stadt, 8.0)
	_pruefe(route.boden_bei(Vector2(5, 31.5)) == B.PFLASTER and route.boden_bei(Vector2(5, 20)) == B.WIESE, "Die Strasse geht auf der Nachbarkarte weiter")
	_pruefe(route.wasser_bei(Vector2(-15, 32)) > TerrainDaten.KEIN_WASSER, "Der Fluss ebenso")
	var knick := 0.0
	for i in 129:
		var hier := route.hoehen[route._randpunkt(S.SUED, i, 1)] - route.hoehen[route._randpunkt(S.SUED, i, 0)]
		var dort := stadt.hoehen[stadt._randpunkt(S.NORD, i, 0)] - stadt.hoehen[stadt._randpunkt(S.NORD, i, 1)]
		knick = maxf(knick, absf(hier - dort))
	_pruefe(knick < 0.25, "Kein sichtbarer Knick an der Grenze (%.2f m auf 0,5 m)" % knick)
	# Zweite Seite darf die erste nicht wieder verziehen.
	var ost := TerrainDaten.neu(64)
	_huegel(ost, 3)
	route.schliesse_an(S.OST, ost, 8.0)
	var kluft := 0.0
	for i in 128:
		kluft = maxf(kluft, absf(route.hoehen[route._randpunkt(S.SUED, i, 0)] - stadt.hoehen[stadt._randpunkt(S.NORD, i, 0)]))
	_pruefe(kluft < 0.0001, "Ein zweiter Anschluss erhaelt den ersten")
	# Verschieden grosse Karten, Hoehenversatz.
	var gross := TerrainDaten.neu(128)
	gross.schliesse_an(S.NORD, stadt, 8.0, 0, 1.5)
	var i_gross := gross._randpunkt(S.NORD, 128 + 20, 0)
	var i_klein := stadt._randpunkt(S.SUED, 64 + 20, 0)
	_pruefe(is_equal_approx(gross.hoehen[i_gross], stadt.hoehen[i_klein] + 1.5) and gross.hoehen[0] == 0.0, "Kleinere Nachbarn sitzen mittig, Hoehenversatz wird beachtet")

	var a := TerrainWelt.new()
	var b := TerrainWelt.new()
	a.daten = TerrainDaten.neu(64)
	b.daten = TerrainDaten.neu(64)
	b.position = Vector3(64, 2, 8)
	for t: TerrainWelt in [a, b]:
		root.add_child(t)
		t.add_to_group(&"terrain_welt_editor")
	var n := a.nachbar_an(S.OST)
	_pruefe(n.get("terrain") == b and n.laengs == 16 and is_equal_approx(n.hoehe, 2.0) and a.nachbar_an(S.WEST).is_empty(), "Nachbar in der Szene wird erkannt")
	a.free()
	b.free()


func _pruefe_wasserfall() -> void:
	print("Wasserfall")
	var d := TerrainDaten.neu(64)
	var p := _pinsel(W.PLATEAU, 9.0)
	p.eckig = true
	p.stufe = 5.0
	_male(p, d, [Vector2(-15, 0)])
	_ziehe(_pinsel(W.FLUSS, 2.0), d, Vector2(-20, 0), Vector2(20, 0))
	var breite := func(x: float) -> int:
		var punkte := 0
		for i in range(-20, 21):
			punkte += int(d.wasser_bei(Vector2(x, i * 0.5)) > TerrainDaten.KEIN_WASSER)
		return punkte
	_pruefe(range(-5, 6).all(func(x: int) -> bool: return breite.call(x) == breite.call(12.0)), "Am Fuss ist der Fluss so breit wie ueberall (%d und %d Punkte)" % [breite.call(-3.5), breite.call(12.0)])
	var breit := TerrainDaten.neu(64)
	_male(p, breit, [Vector2(-15, 0)])
	_ziehe(_pinsel(W.FLUSS, 5.0), breit, Vector2(-20, 0), Vector2(20, 0))
	_pruefe(breit.hoehe_bei(Vector2(-2.5, 0)) < breit.hoehe_bei(Vector2(12, 0)) - 0.2, "Ein breiter ist dort tiefer")
	# Schraeg zur Klippe: Der Fall landet auf ganzer Breite im Wasser, danach ist der Fluss gleich wieder so breit wie sonst.
	var quer := TerrainDaten.neu(64)
	for z: float in [-14, 0, 14]:
		_male(p, quer, [Vector2(-15, z)])
	var von := Vector2(-20, -9)
	var bis := Vector2(20, 11)
	_ziehe(_pinsel(W.FLUSS, 2.5), quer, von, bis)
	var a := Vector2(quer.faelle[0], quer.faelle[1])
	var b := Vector2(quer.faelle[2], quer.faelle[3])
	var trocken := 0
	for i in range(1, 10):
		for weg: float in [0.8, 1.3, 1.8]:
			trocken += int(quer.wasser_bei(a.lerp(b, i * 0.1) + TerrainDaten.sprungrichtung(a, b) * weg) == TerrainDaten.KEIN_WASSER)
	var daneben := 0
	var lauf := (bis - von).normalized()
	for i in range(8, 30):
		for seite: float in [-3.2, 3.2]:
			daneben += int(quer.wasser_bei((a + b) * 0.5 + lauf * i * 0.5 + lauf.orthogonal() * seite) > TerrainDaten.KEIN_WASSER)
	_pruefe(trocken == 0 and daneben == 0, "Schraeg zur Klippe faellt nichts auf die Wiese (%d trocken, %d zu breit)" % [trocken, daneben])
	_pruefe(d.hoehe_bei(Vector2(-10, 5)) == 5.0, "Die Klippe daneben bleibt stehen")
	# Runde Klippe: davor duerfen keine einzelnen Felsspitzen entstehen.
	var rund := TerrainDaten.neu(64)
	p = _pinsel(W.PLATEAU, 8.0)
	p.stufe = 4.0
	_male(p, rund, [Vector2(-12, 0)])
	var vorher := rund.hoehen.duplicate()
	_ziehe(_pinsel(W.FLUSS, 2.0), rund, Vector2(-16, 0), Vector2(20, 0))
	var spitzen := 0
	for i in rund.hoehen.size():
		var ort := Vector2(i % 129, i / 129) * 0.5 - Vector2.ONE * 32.0
		if absf(ort.y) > 2.5 and rund.hoehen[i] > vorher[i] + 1.0:
			spitzen += 1
	_pruefe(spitzen == 0, "Neben dem Fall wird kein Boden vor der Klippe angehoben (%d Punkte)" % spitzen)
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var klang: AudioStreamPlayer3D
	var nebel: GPUParticles3D
	for k in t._faelle.get_children():
		if k is AudioStreamPlayer3D: klang = k
		if k is GPUParticles3D: nebel = k
	_pruefe(klang != null and nebel != null and klang.position.distance_to(nebel.position) < 0.5, "Ton und Nebel sitzen am Fuss")
	var w := klang.stream as AudioStreamWAV
	var sprung := absi(w.data.decode_s16(0) - w.data.decode_s16(w.data.size() - 2))
	var spitze := 0
	for i in range(0, w.data.size(), 2):
		spitze = maxi(spitze, absi(w.data.decode_s16(i)))
	_pruefe(w.loop_mode == AudioStreamWAV.LOOP_FORWARD and spitze > 4000 and spitze < 32767 and sprung < spitze, "Rauschen ist eine Schleife ohne Uebersteuern (Spitze %d)" % spitze)
	t.wasserfall_nebel = false
	_pruefe(t._faelle.get_children().filter(func(k: Node) -> bool: return k is GPUParticles3D and not k.is_queued_for_deletion()).is_empty(), "Nebel laesst sich abschalten")
	t.free()
