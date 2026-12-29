extends "res://tests/test_terrain.gd"
## Prueft eigene Boeden, ausgetauschte Texturen und Modelle sowie die Umstellung alter Karten.
## Aufruf: godot --headless --fixed-fps 60 --path . --script res://tests/test_austausch.gd


func _laufe() -> void:
	_pruefe_eigene_boeden()
	_pruefe_modelltausch()
	_pruefe_kollision()
	_pruefe_mauern()
	_pruefe_boegen()
	_pruefe_enden()
	_pruefe_vorlage()
	_pruefe_alte_karte()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe_eigene_boeden() -> void:
	print("Eigene Boeden")
	var a := TerrainAussehen.new()
	for i in TerrainAussehen.EIGENE_MAX:
		var typ := TerrainBodenTyp.new()
		typ.name = "Weg %d" % i
		a.setze_eigenen(a.freier_platz(), typ)
	_pruefe(a.freier_platz() == -1 and a.boeden().size() == 24, "Sechzehn eigene Typen passen hinein")
	var d := TerrainDaten.neu(64)
	var t := TerrainWelt.new()
	t.daten = d
	t.aussehen = a
	root.add_child(t)
	var p := _pinsel(W.STRASSE, 1.5)
	p.boden = 9
	var strich := _ziehe(p, d, Vector2(-20, 0), Vector2(20, 0))
	p.boden = 15
	_ziehe(p, d, Vector2(0, -20), Vector2(0, 20))
	_pruefe(t.boden_bei(Vector3(-10, 0, 0)) == &"Weg 1" and t.boden_bei(Vector3(0, 0, 10)) == &"Weg 7", "Strassen aus eigenen Typen, boden_bei() nennt ihren Namen")
	p = _pinsel(W.BODEN)
	p.boden = B.SAND
	_male(p, d, [Vector2(0, 10)])
	_pruefe(t.boden_bei(Vector3(0, 0, 10)) == &"Sand" and d.boden_d[_punkt(d, Vector2(0, 10)) + 3] == 0, "Sand ersetzt den eigenen Boden vollstaendig")
	a.setze_eigenen(9, null)
	_pruefe(t.boden_bei(Vector3(-10, 0, 0)) == &"Wiese" and a.eigener(15).name == "Weg 7", "Entfernter Typ wird zu Wiese, die anderen bleiben an ihrem Platz")
	d.schreibe(strich.vorher)
	_pruefe(d.boden_bei(Vector2(-10, 0)) == B.WIESE, "Rueckgaengig entfernt die Strasse")
	d.schreibe(d.in_groesse(128))
	_pruefe(d.ist_gueltig() and d.boden_bei(Vector2(0, 15)) == 15, "Kartengroesse aendern behaelt eigene Boeden")
	var pfad := "user://test_aussehen.tres"
	a.setze(5, &"textur", PlaceholderTexture2D.new())
	a.setze(15, &"lose", true)
	ResourceSaver.save(a, pfad)
	var b: TerrainAussehen = ResourceLoader.load(pfad, "", ResourceLoader.CACHE_MODE_IGNORE)
	_pruefe(b.lies(5, &"textur") != null and b.lies(15, &"lose") and b.lies(15, &"name") == "Weg 7" and b.eigener(9) == null, "Aussehen laedt unveraendert")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pfad))
	t.free()


func _punkt(d: TerrainDaten, ort: Vector2) -> int:
	return (roundi((ort.y + d.groesse * 0.5) * 2.0) * d.punkte() + roundi((ort.x + d.groesse * 0.5) * 2.0)) * 4


func _kasten(mass: Vector3) -> PackedScene:
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	(m.mesh as BoxMesh).size = mass
	m.position.y = mass.y * 0.5
	var wurzel := Node3D.new()
	wurzel.add_child(m)
	m.owner = wurzel
	var s := PackedScene.new()
	s.pack(wurzel)
	wurzel.free()
	return s


## Enden aller Teile entlang X, sortiert. Gemessen an der Kollision, denn ohne Grafikausgabe
## kennt Godot die Lage gebuendelter Meshes nicht. Beide entstehen aus derselben Lage.
func _strecken(t: TerrainWelt) -> Array[Vector2]:
	var aus: Array[Vector2] = []
	for block in t._objekte:
		if block == null:
			continue
		for k in block.get_children():
			if k is StaticBody3D:
				for besitzer: int in k.get_shape_owners():
					var form: BoxShape3D = k.shape_owner_get_shape(besitzer, 0)
					var x: float = k.shape_owner_get_transform(besitzer).origin.x
					aus.append(Vector2(x - form.size.x * 0.5, x + form.size.x * 0.5))
	aus.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	return aus


func _groesste_luecke(strecken: Array[Vector2]) -> float:
	var luecke := 0.0
	for i in range(1, strecken.size()):
		luecke = maxf(luecke, absf(strecken[i].x - strecken[i - 1].y))
	return luecke


func _pruefe_modelltausch() -> void:
	print("Modelle austauschen")
	var typ := TerrainObjektTyp.new()
	typ.art = TerrainObjektTyp.Art.KETTE
	typ.szenen = [_kasten(Vector3(2, 1, 0.5))] as Array[PackedScene]
	var d := TerrainDaten.neu(64)
	_ziehe(_reihe(typ, 2.0), d, Vector2(-10, 0), Vector2(10, 0))
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	_pruefe(_strecken(t).size() == 10, "Vorher: 10 Teile zu 2 m")
	for fall: Array in [[1.0, 20], [0.7, 30], [3.0, 10]]:
		typ.szenen = [_kasten(Vector3(fall[0], 1, 0.3))] as Array[PackedScene]
		t._baue_alle_objekte()
		var s := _strecken(t)
		_pruefe(s.size() == fall[1] and _groesste_luecke(s) < 0.01 and absf(s[0].x + 10.0) < 0.01, "Modell mit %.1f m: %d Teile, weiterhin lueckenlos (%.3f m)" % [fall[0], s.size(), _groesste_luecke(s)])
	typ.szenen = [_kasten(Vector3(2, 1, 0.5)), _kasten(Vector3(2, 2, 0.5))] as Array[PackedScene]
	t._baue_alle_objekte()
	var arten := {}
	for block in t._objekte:
		if block:
			for m in block.get_children():
				if m is MultiMeshInstance3D:
					arten[m.multimesh.mesh] = true
	_pruefe(arten.size() == 2 and _strecken(t).size() == 10, "Ein hinzugefuegtes Modell mischt sich in die vorhandene Reihe")
	t.free()


func _pruefe_kollision() -> void:
	print("Kollision ohne eigene Form")
	var v := TerrainWelt.Vorlage.new(_kasten(Vector3(2, 1, 0.5)))
	v.ergaenze_kollision(true)
	_pruefe(v.formen[0] is BoxShape3D and (v.formen[0] as BoxShape3D).size.is_equal_approx(Vector3(2, 1, 0.5)), "Ketten bekommen eine Box in Modellgroesse")
	v = TerrainWelt.Vorlage.new(_kasten(Vector3(3, 5, 3)))
	v.ergaenze_kollision(false)
	_pruefe(v.formen[0] is CylinderShape3D and (v.formen[0] as CylinderShape3D).radius <= 0.5, "Einzelne Objekte bekommen einen Stamm")
	v = TerrainWelt.Vorlage.new(load("res://addons/terrain_editor/modelle/hecke.tscn"))
	var vorher := v.formen.duplicate()
	v.ergaenze_kollision(true)
	_pruefe(v.formen == vorher, "Vorhandene Kollision bleibt")


func _pruefe_mauern() -> void:
	print("Mauern")
	for name_: String in ["2a_steinmauer", "2b_ziegelmauer", "2c_stadtmauer"]:
		var typ := _typ(name_)
		var d := TerrainDaten.neu(64)
		# Ein Bogen ueber einen Hang mit 25 Grad.
		for i in d.hoehen.size():
			d.hoehen[i] = clampf((i % 129) * 0.5 - 24.0, 0.0, 16.0) * 0.47
		var pfad := PackedVector2Array()
		for i in 41:
			pfad.append(Vector2.from_angle(PI + i * PI / 40.0) * 12.0)
		var p := _reihe(typ, 1.0)
		p.beginne(d, pfad[0])
		p.linie(pfad)
		p.beende()
		var t := TerrainWelt.new()
		t.daten = d
		root.add_child(t)
		var v := t._hole_vorlage(typ.szenen[0])
		var liste := d.objekte[0]
		var spalt := 0.0
		var schief := 0.0
		var letztes := Vector3.INF
		for i in range(0, liste.size(), 6):
			var lage := t._lage_kette(v, typ, Vector2(liste[i], liste[i + 1]), liste[i + 2], liste[i + 4])
			schief = maxf(schief, lage.basis.y.angle_to(Vector3.UP))
			# Oberkante am Anfang dieses Teils gegen das Ende des vorigen.
			var anfang := lage * Vector3(v.masse.position.x, v.masse.end.y, 0)
			if letztes != Vector3.INF:
				spalt = maxf(spalt, anfang.distance_to(letztes))
			letztes = lage * Vector3(v.masse.end.x, v.masse.end.y, 0)
		_pruefe(liste.size() / 6 >= 37 and spalt < 0.03 and schief < 0.001, "%s: im Bogen am Hang geschlossen und senkrecht (Spalt %.3f m)" % [typ.name, spalt])
		var formen := 0
		for block in t._objekte:
			if block:
				for k in block.get_children():
					if k is StaticBody3D:
						formen += k.get_shape_owners().size()
		_pruefe(formen >= liste.size() / 6, "%s: jedes Teil haelt auf" % typ.name)
		t.free()


## Groesster Abstand zwischen den Endquerschnitten benachbarter Glieder, gemessen an den gebogenen Modellen.
func _fuge(t: TerrainWelt, typ: TerrainObjektTyp) -> Array:
	var liste := t.daten.objekte[t.daten.typen.find(typ)]
	var v := t._hole_vorlage(typ.szenen[0])
	var form := TerrainWelt.Kette.bereite_vor(v, t._folgt_x(typ, v))
	var glieder := TerrainWelt.Kette.verbinde(liste, typ.senkrecht, t._auflage.bind(typ.schwimmt), true)
	var enden := []
	for i: int in glieder:
		var stellen := TerrainWelt.Kette.rahmen(glieder[i], 0.0, 1.0, form.stuecke)
		for k: int in [0, form.stuecke * 4]:
			# Vier Ecken des Querschnitts.
			var ecken := PackedVector3Array()
			for quer: float in [-0.4, 0.4]:
				for hoch: float in [0.0, 1.0]:
					ecken.append(stellen[k] + stellen[k + 1] * quer + stellen[k + 2] * hoch)
			enden.append(ecken)
	var groesste := 0.0
	var freie := 0
	for e in enden.size():
		var naechste := INF
		for f in enden.size():
			if e == f:
				continue
			var ab := 0.0
			for ecke: Vector3 in enden[e]:
				var nah := INF
				for andere: Vector3 in enden[f]:
					nah = minf(nah, ecke.distance_to(andere))
				ab = maxf(ab, nah)
			naechste = minf(naechste, ab)
		if naechste > 0.5:
			freie += 1
		else:
			groesste = maxf(groesste, naechste)
	return [groesste, freie, glieder.size()]


func _pruefe_boegen() -> void:
	print("Reihen haengen in Kurven zusammen")
	for name_: String in ["1_hecke", "2_zaun", "2b_ziegelmauer", "2c_stadtmauer", "6_steg"]:
		var typ := _typ(name_)
		for hang: float in [0.0, 0.35]:
			var d := TerrainDaten.neu(64)
			for i in d.hoehen.size():
				d.hoehen[i] = clampf((i % 129) * 0.5 - 24.0, 0.0, 16.0) * hang
			var t := TerrainWelt.new()
			t.daten = d
			root.add_child(t)
			var bogen := PackedVector2Array()
			for i in 25:
				bogen.append(Vector2.from_angle(PI - i * PI / 24.0) * 3.0)
			# Ein enger Bogen, eine Ecke und ein Strich, der das Ende knapp verfehlt, einmal rueckwaerts gezogen.
			for pfad: PackedVector2Array in [bogen, PackedVector2Array([Vector2(-3, -8), Vector2(-3, 0)]), PackedVector2Array([Vector2(3.1, -0.2), Vector2(3, -8)]), PackedVector2Array([Vector2(3, -8), Vector2(12, -8)])]:
				var p := _reihe(typ, t.laenge_von(typ))
				p.beginne(d, pfad[0])
				p.linie(pfad)
				p.beende()
			var f := _fuge(t, typ)
			_pruefe(f[0] < 0.005 and f[1] <= 2, "%s%s: groesste Fuge %.4f m, %d freie Enden" % [typ.name, " am Hang" if hang else "", f[0], f[1]])
			t.free()
	# Ein rechter Winkel aus zwei Strichen bleibt eckig, eine gerade Reihe bleibt unveraendert gebuendelt.
	var typ := _typ("1_hecke")
	var d := TerrainDaten.neu(64)
	_ziehe(_reihe(typ, 2.0), d, Vector2(-10, 0), Vector2(0, 0))
	var gerade := TerrainWelt.Kette.verbinde(d.objekte[0], false, func(_o: Vector2) -> float: return 0.0)
	_ziehe(_reihe(typ, 2.0), d, Vector2(0, 0), Vector2(0, 10))
	var ecke := TerrainWelt.Kette.verbinde(d.objekte[0], false, func(_o: Vector2) -> float: return 0.0)
	_pruefe(gerade.is_empty() and ecke.size() == 2 and ecke.values().all(func(g: TerrainWelt.Kette.Glied) -> bool: return g.kruemmung() < 0.001 and absf(absf(g.ka) + absf(g.kb) - 1.0) < 0.01), "Ein rechter Winkel wird auf Gehrung geschnitten")
	# Ein Kreis schliesst sich.
	d = TerrainDaten.neu(64)
	var kreis := PackedVector2Array()
	for i in 40:
		kreis.append(Vector2.from_angle(i * TAU / 40.0) * 6.0)
	var p := _reihe(typ, 2.0)
	p.beginne(d, kreis[0])
	p.linie(kreis)
	p.beende()
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var f := _fuge(t, typ)
	_pruefe(f[0] < 0.005 and f[1] == 0, "Ein Kreis schliesst sich (Fuge %.4f m, %d freie Enden)" % [f[0], f[1]])
	# Alle Ecken der gebogenen Kollision liegen dort, wo auch das Modell steht.
	var weit := 0.0
	var boxen := 0
	for block in t._objekte:
		if block:
			for k in block.get_children():
				if k is StaticBody3D:
					for wer in k.get_shape_owners():
						boxen += 1
						weit = maxf(weit, absf(Vector2(k.shape_owner_get_transform(wer).origin.x, k.shape_owner_get_transform(wer).origin.z).length() - 6.0))
	_pruefe(boxen > d.objekte[0].size() / 6 and weit < 0.12, "Die Kollision folgt der Kurve (%d Boxen, hoechstens %.2f m daneben)" % [boxen, weit])
	t.free()


func _pruefe_vorlage() -> void:
	print("Modellpruefung")
	for datei in Array(DirAccess.get_files_at("res://addons/terrain_editor/objekte")).filter(func(d: String) -> bool: return d.get_extension() == "tres"):
		var typ: TerrainObjektTyp = load("res://addons/terrain_editor/objekte/" + datei)
		var hinweise := PackedStringArray()
		for szene in typ.szenen:
			hinweise.append_array(TerrainWelt.Vorlage.new(szene).pruefe(typ.art == TerrainObjektTyp.Art.KETTE, typ.schwimmt, typ.am_hang()))
		_pruefe(hinweise.is_empty(), "%s haelt das Spec-Sheet ein %s" % [typ.name, hinweise if hinweise else ""])
	_pruefe(TerrainWelt.Vorlage.new(_kasten(Vector3(200, 100, 50))).pruefe(true, false).size() >= 2, "Falscher Massstab wird gemeldet")
	var leer := PackedScene.new()
	var n := Node3D.new()
	leer.pack(n)
	n.free()
	_pruefe(TerrainWelt.Vorlage.new(leer).pruefe(true, false)[0].contains("kein sichtbares"), "Leere Szene wird gemeldet")


func _pruefe_alte_karte() -> void:
	print("Karte aus Version 1.0")
	var d := TerrainDaten.neu(64)
	_ziehe(_reihe(_typ("2_zaun"), 2.0), d, Vector2(-9, 0), Vector2(10, 0))
	var soll := d.objekte[0].duplicate()
	# So stand es bis Fassung 1 in der Datei: Faktor statt Meter.
	d.fassung = 1
	for i in range(0, d.objekte[0].size(), 6):
		d.objekte[0][i + 4] /= 2.0
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var gleich := true
	for i in soll.size():
		gleich = gleich and absf(soll[i] - d.objekte[0][i]) < 0.001
	_pruefe(gleich and d.fassung == TerrainDaten.FASSUNG, "Zaeune werden beim Laden umgestellt")
	t.baue_neu()
	_pruefe(absf(d.objekte[0][4] - soll[4]) < 0.001, "und nur einmal")
	t.free()


## Baut eine gerade Reihe entlang X und liefert [Terrain, Meshes der runden Enden].
func _baue_reihe(typ: TerrainObjektTyp, von: float, bis: float) -> Array:
	var d := TerrainDaten.neu(64)
	_ziehe(_reihe(typ, 2.0), d, Vector2(von, 0), Vector2(bis, 0))
	var t := TerrainWelt.new()
	t.daten = d
	root.add_child(t)
	var enden := []
	for schluessel: Array in t._gebogen:
		if schluessel[4] > 0.0:
			enden.append(t._gebogen[schluessel][0][0])
	return [t, enden]


func _pruefe_enden() -> void:
	print("Freie Enden")
	var hecke := _typ("1_hecke")
	var a := _baue_reihe(hecke, -8.0, 8.0)
	var t: TerrainWelt = a[0]
	var orte := PackedVector3Array()
	for e: Array in a[1]:
		orte.append_array(e[0])
	var weit := Vector2(INF, -INF)
	var eckig := 0.0
	for p in orte:
		weit = Vector2(minf(weit.x, p.x), maxf(weit.y, p.x))
		if absf(p.x) > 7.9:
			eckig = maxf(eckig, absf(p.z))
	_pruefe(a[1].size() == 2 and absf(weit.x + 8.0) < 0.1 and absf(weit.y - 8.0) < 0.1, "Eine Hecke hat zwei runde Enden und bleibt so lang wie gezogen (%.2f bis %.2f)" % [weit.x, weit.y])
	_pruefe(eckig < 0.3, "Ganz aussen ist sie schmal statt flach abgeschnitten (%.2f m)" % eckig)
	var ecken: PackedInt32Array = (t._biegbar.values()[0] as TerrainWelt.Kette.Form).flaechen[0].felder[Mesh.ARRAY_INDEX]
	var falsch := 0
	for e: Array in a[1]:
		for i in range(0, ecken.size(), 3):
			var p: Vector3 = e[0][ecken[i]]
			var n := (e[0][ecken[i + 2]] - p).cross(e[0][ecken[i + 1]] - p) as Vector3
			var glatt: Vector3 = e[1][ecken[i]] + e[1][ecken[i + 1]] + e[1][ecken[i + 2]]
			falsch += int(n.length() > 0.001 and n.normalized().dot(glatt.normalized()) < -0.5)
	_pruefe(falsch == 0, "Alle Dreiecke zeigen nach aussen (%d falsch)" % falsch)
	var zylinder := 0
	for k in t.find_children("*", "StaticBody3D", true, false):
		for besitzer in (k as StaticBody3D).get_shape_owners():
			zylinder += int((k as StaticBody3D).shape_owner_get_shape(besitzer, 0) is CylinderShape3D)
	_pruefe(zylinder == 2, "Auch die Kollision ist dort rund")
	t.free()
	var gerade := hecke.duplicate() as TerrainObjektTyp
	gerade.enden = TerrainObjektTyp.Enden.GERADE
	var runde_mauer := _typ("2b_ziegelmauer").duplicate() as TerrainObjektTyp
	runde_mauer.enden = TerrainObjektTyp.Enden.RUND
	for fall: Array in [[gerade, 8.0, 0, "Auf Wunsch bleiben die Enden gerade"], [_typ("2b_ziegelmauer"), 8.0, 0, "Mauern enden gerade"], [runde_mauer, 8.0, 2, "ausser man stellt sie um"],
			[hecke, 32.0, 1, "Am Kartenrand bleibt sie offen, nebenan kann sie weitergehen"], [hecke, -7.0, 2, "Auch ein einzelnes kurzes Stueck ist rund"]]:
		var b := _baue_reihe(fall[0], -8.0, fall[1])
		_pruefe(b[1].size() == fall[2], fall[3] + " (%d)" % b[1].size())
		b[0].free()
