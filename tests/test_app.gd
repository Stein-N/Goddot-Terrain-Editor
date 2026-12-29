extends SceneTree
## Prueft die App fuer iPad und iPhone am PC: eigene Modelle in voller Form, den Zwischenspeicher und den Weg hin und zurueck.
## Aufruf: godot --headless --path . --script res://tests/test_app.gd

const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const Lager := preload("res://addons/terrain_editor/terrain_lager.gd")
const Vorlage := preload("res://addons/terrain_editor/terrain_vorlage.gd")
const Tablet := preload("res://addons/terrain_editor/terrain_tablet.gd")
const AppBauen := preload("res://tools/app_bauen.gd")
const Speicher := preload("res://app/app_speicher.gd")

var _fehler := 0
var _anzahl := 0


func _init() -> void:
	_laufe.call_deferred()


func _laufe() -> void:
	_pruefe_mitgelieferte()
	_pruefe_materialien()
	_pruefe_paket()
	_pruefe_symbole()
	_pruefe_speicher()
	await _pruefe_ablauf()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe(gut: bool, was: String) -> void:
	_anzahl += 1
	if not gut:
		_fehler += 1
	print("  %s  %s" % ["ok    " if gut else "FEHLER", was])


func _textur(farbe: Color, kante := 16) -> ImageTexture:
	var bild := Image.create_empty(kante, kante, false, Image.FORMAT_RGB8)
	bild.fill(farbe)
	return ImageTexture.create_from_image(bild)


func _bild_aus(lager: Lager) -> Callable:
	return func(name_: String) -> Texture2D: return Paket._textur_aus(lager.inhalt[name_]) if name_ else null


## Kommt dieselbe Form an? Verglichen wird, was am Ende gezeichnet wird.
func _gleich(a: Vorlage, b: Vorlage) -> bool:
	if a.meshes.size() != b.meshes.size() or not a.masse.is_equal_approx(b.masse):
		return false
	for i in a.meshes.size():
		if not a.mesh_lagen[i].is_equal_approx(b.mesh_lagen[i]) or a.meshes[i].get_surface_count() != b.meshes[i].get_surface_count():
			return false
		for k in a.meshes[i].get_surface_count():
			var x := a.meshes[i].surface_get_arrays(k)
			var y := b.meshes[i].surface_get_arrays(k)
			if x[Mesh.ARRAY_VERTEX].size() != y[Mesh.ARRAY_VERTEX].size() or (x[Mesh.ARRAY_TEX_UV] == null) != (y[Mesh.ARRAY_TEX_UV] == null) or (x[Mesh.ARRAY_COLOR] == null) != (y[Mesh.ARRAY_COLOR] == null):
				return false
			if Vorlage.lod_stufen(a.meshes[i], k).size() != Vorlage.lod_stufen(b.meshes[i], k).size():
				return false
			var m := a.meshes[i].surface_get_material(k)
			var n := b.meshes[i].surface_get_material(k)
			if (m == null) != (n == null) or (m and m.get_class() != n.get_class()):
				return false
			if m is BaseMaterial3D and (m.albedo_color != n.albedo_color or m.vertex_color_use_as_albedo != n.vertex_color_use_as_albedo or m.transparency != n.transparency or m.cull_mode != n.cull_mode or m.roughness != n.roughness):
				return false
	return true


func _pruefe_mitgelieferte() -> void:
	print("Hin und zurueck")
	var lager := Lager.new()
	var schlecht := PackedStringArray()
	var zahl := 0
	for datei in ResourceLoader.list_directory("res://addons/terrain_editor/modelle"):
		if datei.get_extension() != "tscn":
			continue
		var szene := load("res://addons/terrain_editor/modelle/" + datei) as PackedScene
		var name_ := lager.lege_modell(szene)
		var neu := Lager.baue_modell(lager.inhalt[name_], _bild_aus(lager)) if name_ else null
		var vorher := Vorlage.new(szene)
		vorher.ergaenze_lods()
		zahl += 1
		if neu == null or not _gleich(vorher, Vorlage.new(neu)):
			schlecht.append(datei)
	_pruefe(zahl > 20 and schlecht.is_empty(), "Alle %d mitgelieferten Modelle ueberstehen die Reise %s" % [zahl, ", ".join(schlecht)])


func _pruefe_materialien() -> void:
	print("Materialien")
	var lager := Lager.new()
	var shader := ShaderMaterial.new()
	shader.shader = Shader.new()
	shader.shader.code = "shader_type spatial;\n#include \"res://addons/terrain_editor/shader/farbraum.gdshaderinc\"\nuniform vec4 ton : source_color = vec4(1.0);\nuniform sampler2D muster;\nvoid fragment() { ALBEDO = ton.rgb * texture(muster, UV).rgb; }\n"
	shader.set_shader_parameter(&"ton", Color.RED)
	shader.set_shader_parameter(&"muster", _textur(Color.WHITE))
	var standard := StandardMaterial3D.new()
	standard.albedo_texture = _textur(Color.BLUE, 2048)
	standard.normal_enabled = true
	standard.normal_texture = _textur(Color(0.5, 0.5, 1.0))
	standard.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	standard.uv1_scale = Vector3(2, 3, 1)
	var wurzel := Node3D.new()
	for m: Material in [shader, standard]:
		var teil := MeshInstance3D.new()
		teil.mesh = BoxMesh.new()
		teil.material_override = m
		teil.position = Vector3(wurzel.get_child_count() * 2.0, 0.5, 0)
		wurzel.add_child(teil)
		teil.owner = wurzel
	var skript := GDScript.new()
	skript.source_code = "extends Node3D\n"
	skript.reload()
	wurzel.set_script(skript)
	var szene := PackedScene.new()
	szene.pack(wurzel)
	wurzel.free()
	var name_ := lager.lege_modell(szene)
	_pruefe(name_.length() == 64 and lager.bilder_in[name_].size() == 3 and lager.inhalt.size() == 4, "Modell und Bilder liegen einzeln im Lager")
	var knoten := Lager.baue_modell(lager.inhalt[name_], _bild_aus(lager)).instantiate()
	_pruefe(knoten.get_script() == null, "Skripte bleiben in Godot")
	var a := (knoten.get_child(0) as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
	_pruefe(a and a.shader.code == shader.shader.code and a.get_shader_parameter(&"ton") == Color.RED and a.get_shader_parameter(&"muster") is Texture2D, "Eigener Shader mit Werten und Bild")
	var b := (knoten.get_child(1) as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	_pruefe(b and b.albedo_texture.get_width() == Lager.BILD_KANTE and b.normal_enabled and b.normal_texture and b.transparency == standard.transparency and b.uv1_scale == standard.uv1_scale, "Standardmaterial mit verkleinerten Bildern")
	knoten.free()
	_pruefe(lager.lege_modell(szene) == name_ and lager.inhalt.size() == 4, "Unveraendert bleibt die Pruefsumme gleich")
	_pruefe(Lager.baue_modell("Unsinn, kein Modell".to_utf8_buffer(), _bild_aus(lager)) == null and Lager.baue_modell(Lager.verpacke([{ lage = 3 }]), _bild_aus(lager)) == null, "Kaputtes ergibt kein Modell")
	var teile: Dictionary = bytes_to_var(lager.hole(PackedStringArray([name_, "gibt es nicht"])))
	_pruefe(teile.size() == 1 and Lager.summe(teile[name_]) == name_, "Geliefert wird nur, was es gibt")


func _pruefe_paket() -> void:
	print("Paket fuer die App")
	var turm := TerrainObjektTyp.new()
	turm.name = "Eigener Turm"
	turm.szenen = [load("res://addons/terrain_editor/modelle/busch.tscn"), null]
	var blume := TerrainFoliageTyp.new()
	blume.name = "Eigene Blume"
	blume.bilder = [_textur(Color.YELLOW)]
	var d := TerrainDaten.neu(64)
	d.typen = [turm]
	d.objekte = [PackedFloat32Array(range(TerrainDaten.SCHRITT))]
	d.foliage_typen = [blume]
	var dichte := PackedByteArray()
	dichte.resize(d.punkte() * d.punkte())
	d.foliage = [dichte]
	var t := TerrainWelt.new()
	t.monster_spawnen = false
	t.daten = d
	t.aussehen = TerrainAussehen.new()
	t.aussehen.setze(TerrainDaten.Boden.ERDE, &"textur", _textur(Color.ORANGE, 64))
	root.add_child(t)
	var welten: Array[Dictionary] = [{ terrain = t, name = "Karte", karte = "a|b", ort = Vector3.ZERO }]
	var lager := Lager.new()
	var bytes := Paket.packe(welten, {}, lager)
	var teile := Paket.teile_in(bytes)
	_pruefe(teile.size() >= 3 and teile.keys().all(func(k: String) -> bool: return lager.inhalt[k].size() == teile[k]), "Das Paket nennt alle Teile mit Groesse (%d)" % teile.size())
	_pruefe(Paket.teile_in(Paket.packe(welten)).is_empty(), "Der Browser bekommt weiter alles auf einmal")
	var gefragt := {}
	var p := Paket.entpacke(bytes, func(name_: String) -> PackedByteArray:
		gefragt[name_] = true
		return lager.inhalt[name_])
	_pruefe(p.fehler == "" and gefragt.keys().all(func(k: String) -> bool: return teile.has(k)), "Gebraucht wird nichts, was nicht genannt war %s" % p.fehler)
	var neu: TerrainObjektTyp = p.karten[0].daten.typen[0]
	_pruefe(neu.name == "Eigener Turm" and neu.szenen.size() == 1 and Vorlage.new(neu.szenen[0]).dreiecke() == Vorlage.new(turm.szenen[0]).dreiecke(), "Das echte Modell statt einer Box")
	_pruefe(p.karten[0].daten.foliage_typen[0].bilder[0] is Texture2D and p.karten[0].aussehen.lies(TerrainDaten.Boden.ERDE, &"textur") is Texture2D, "Bilder von Bewuchs und Boden sind da")
	# Der Browser kann nichts nachladen, dort steckt alles im Paket.
	var web_lager := Lager.new()
	web_lager.kante = 32
	var objekte := [{ id = "Haus", name = "Haus", lage = Transform3D.IDENTITY, box = AABB(Vector3.ZERO, Vector3.ONE), modell = web_lager.lege_modell(turm.szenen[0]) }]
	var am_stueck := Paket.entpacke(Paket.packe(welten, {}, web_lager, objekte, true))
	_pruefe(am_stueck.fehler == "" and Vorlage.new(am_stueck.karten[0].daten.typen[0].szenen[0]).dreiecke() == Vorlage.new(turm.szenen[0]).dreiecke() and am_stueck.objekte[0].szene is PackedScene, "Fuer den Browser reisen echte Modelle im Paket mit %s" % am_stueck.fehler)
	_pruefe(am_stueck.karten[0].daten.foliage_typen[0].bilder[0] is Texture2D and web_lager.lege_bild(_textur(Color.RED, 64)) != "" and Paket._bild_aus(web_lager.inhalt[web_lager.lege_bild(_textur(Color.RED, 64))]).get_width() == 32, "Mit kleineren Modelltexturen")
	var antwort := Paket.lies_antwort(Paket.packe_antwort([{ daten = p.karten[0].daten, karte = "a|b", stand = "", ersetzt = false }] as Array[Dictionary]), Paket.alle_typen([d] as Array[TerrainDaten], true))
	_pruefe(antwort.fehler == "" and antwort.karten[0].daten.typen[0] == turm, "Zurueck kommt nur der Schluessel, in Godot bleibt das Original %s" % antwort.fehler)
	t.free()


## Steht im Test dort, wo auf dem iPad das native Modul sitzt.
class Bruecke:
	var html := ""
	var js := PackedStringArray()
	var zeilen := PackedStringArray()
	var geteilt := ""
	func starte(seite: String) -> void: html = seite
	func fuehre_aus(neu: String) -> void: js.append(neu)
	func scanne() -> void: zeilen.append("a|gescannt|https://woanders.example/")
	func teile(pfad: String) -> void: geteilt = pfad
	func nimm() -> String:
		var aus := "\n".join(zeilen)
		zeilen.clear()
		return aus
	func hat(anfang: String) -> bool:
		return Array(js).any(func(z: String) -> bool: return z.begins_with(anfang))


func _pruefe_symbole() -> void:
	print("Symbole")
	_pruefe(FileAccess.get_file_as_string("res://app/symbole.json") == AppBauen.symbole(), "app/symbole.json ist aktuell, sonst tools/app_bauen.gd aufrufen")


func _pruefe_speicher() -> void:
	print("Zwischenspeicher")
	const ORDNER := "user://test_teile"
	for datei in DirAccess.get_files_at(ORDNER) if DirAccess.dir_exists_absolute(ORDNER) else PackedStringArray():
		DirAccess.remove_absolute(ORDNER.path_join(datei))
	var s := Speicher.new(ORDNER)
	var eins := "eins".to_utf8_buffer()
	var zwei := "zwei, etwas laenger".to_utf8_buffer()
	var name_ := Lager.summe(eins)
	_pruefe(s.fehlende({ name_: 4 }) == PackedStringArray([name_]) and s.schreibe(name_, eins) and s.fehlende({ name_: 4 }).is_empty() and s.lies(name_) == eins, "Was da ist, wird nicht noch einmal geholt")
	_pruefe(not s.schreibe(name_, zwei) and s.lies(name_) == eins, "Inhalt, der nicht zum Namen passt, wird abgelehnt")
	_pruefe(not s.schreibe("../../boese", eins) and s.fehlende({ "../../boese": 4 }).is_empty() and s.lies("../../boese").is_empty(), "Fremde Pfade sind kein Name")
	s.schreibe(Lager.summe(zwei), zwei)
	s.raeume_auf({ name_: 4 }, 5)
	_pruefe(s.hat(name_) and not s.hat(Lager.summe(zwei)), "Wird es zu viel, bleibt das Gebrauchte")
	s.raeume_auf({ name_: 4 }, 0)
	_pruefe(s.hat(name_), "Gebrauchtes bleibt immer")
	DirAccess.remove_absolute(ORDNER.path_join(name_))
	DirAccess.remove_absolute(ORDNER)


## Haengt die App, kommen alle Stiftpunkte auf einmal. Der Strich muss trotzdem dem Bogen folgen, nicht der Geraden ans Ende.
func _pruefe_bogen(b: Bruecke, e: Node) -> void:
	var gross: Vector2 = e.get_viewport().get_visible_rect().size
	var d: TerrainDaten = e._terrain.daten
	var orte := range(41).map(func(i: int) -> Vector2: return Vector2.from_angle(PI + PI * i / 40.0) * 12.0)
	var zeile := func(vorgang: String, p: Vector2) -> String:
		var s: Vector2 = e._kamera.unproject_position(Vector3(p.x, e._hoehe_bei(p), p.y)) / gross
		return "z|%s|7|pen|%.5f|%.5f|0.8|-1|0|0" % [vorgang, s.x, s.y]
	b.zeilen.append_array(["e|werkzeug|boden", "e|groesse|3", "e|staerke|100", "e|boden|2", zeile.call("ab", orte[0])])
	await process_frame
	await process_frame
	var vorher := d.boden_a.duplicate()
	for p: Vector2 in orte.slice(1):
		b.zeilen.append(zeile.call("zieht", p))
	b.zeilen.append(zeile.call("auf", orte[-1]))
	for i in 3:
		await process_frame
	var anders := func(p: Vector2) -> bool:
		var i := d._naechster_punkt(p) * 4
		return d.boden_a.slice(i, i + 4) != vorher.slice(i, i + 4)
	_pruefe(orte.slice(4).all(anders) and not anders.call(Vector2(0, 0)), "Auch nach einem Haenger folgt der Strich dem Stift")
	b.zeilen.append("b|zurueck|")
	await process_frame


## See und Meer legen beim Malen nur Farbe auf den Boden, gerechnet wird beim Loslassen.
func _pruefe_ueberzug(b: Bruecke, e: Node) -> void:
	var gross: Vector2 = e.get_viewport().get_visible_rect().size
	var d: TerrainDaten = e._terrain.daten
	var zeile := func(vorgang: String, p: Vector2) -> String:
		var s: Vector2 = e._kamera.unproject_position(Vector3(p.x, e._hoehe_bei(p), p.y)) / gross
		return "z|%s|7|pen|%.5f|%.5f|0.8|-1|0|0" % [vorgang, s.x, s.y]
	var schritte: int = e._zurueck.size()
	var hoehen := d.hoehen.duplicate()
	b.js.clear()
	b.zeilen.append_array(["e|werkzeug|see", "e|groesse|6", "e|umkehren|0", zeile.call("ab", Vector2(-12, 0))])
	await process_frame
	await process_frame
	for i in range(1, 25):
		b.zeilen.append(zeile.call("zieht", Vector2(-12 + i, 4.0 * sin(i / 4.0))))
		await process_frame
	await process_frame
	var stuecke := Array(b.js).filter(func(z: String) -> bool: return z.begins_with("terrainWeb.ueberzug(\"M"))
	_pruefe(stuecke.size() > 15 and stuecke.all(func(z: String) -> bool: return z.ends_with(",false)")) and d.hoehen == hoehen and e._maler == 7, "Beim Malen von Wasser kommt nur Farbe dazu, der Boden bleibt (%d Stuecke)" % stuecke.size())
	b.js.clear()
	e._stelle_kamera()
	await process_frame
	await process_frame
	_pruefe(b.hat("terrainWeb.spur(\"\"") and Array(b.js).filter(func(z: String) -> bool: return z.begins_with("terrainWeb.ueberzug(")).size() == 1, "Bewegt sich die Kamera, wird die Farbe neu gelegt")
	b.js.clear()
	b.zeilen.append(zeile.call("auf", Vector2(12, 4.0 * sin(6.0))))
	_pruefe(await _warte(func() -> bool: return e._zurueck.size() == schritte + 1) and range(25).all(func(i: int) -> bool: return d.wasser_bei(Vector2(-12 + i, 4.0 * sin(i / 4.0))) > TerrainDaten.KEIN_WASSER), "Nach dem Loslassen steht das Wasser auf dem ganzen Weg")
	var zu_frueh: bool = b.hat("terrainWeb.spur(\"\"") and e._terrain.hole_meer_nach()
	_pruefe(await _warte(func() -> bool: return b.hat("terrainWeb.spur(\"\"")) and not zu_frueh and e._maler == -1 and e._terrain._wasser.any(func(m: MeshInstance3D) -> bool: return m.mesh != null), "Die Farbe geht erst, wenn das Wasser zu sehen ist")
	b.zeilen.append("b|zurueck|")
	await process_frame
	await process_frame
	_pruefe(d.hoehen == hoehen and d.wasser.count(TerrainDaten.KEIN_WASSER) == d.wasser.size(), "Ein Schritt nimmt den ganzen See zurueck")
	b.js.clear()
	b.zeilen.append_array(["e|umkehren|1", zeile.call("ab", Vector2(0, 0))])
	await process_frame
	await process_frame
	_pruefe(Array(b.js).any(func(z: String) -> bool: return z.begins_with("terrainWeb.ueberzug(") and z.ends_with(",true)")), "Zuschuetten zeigt eine andere Farbe")
	b.zeilen.append_array([zeile.call("auf", Vector2(0, 0)), "e|umkehren|0"])
	for i in 4:
		await process_frame
	while e._zurueck.size() > schritte:
		e._befiehl("zurueck", "")


func _warte(auf: Callable, sekunden := 20.0) -> bool:
	var ende := Time.get_ticks_msec() + int(sekunden * 1000)
	while Time.get_ticks_msec() < ende:
		if auf.call():
			return true
		await process_frame
	return false


## Einmal alles: verbinden, malen, senden, neu holen. Mit dem echten Server, aber nur auf diesem Rechner.
func _pruefe_ablauf() -> void:
	print("App und Godot")
	var t := TerrainWelt.new()
	t.name = "Karte"
	t.monster_spawnen = false
	t.daten = TerrainDaten.neu(64)
	var turm := TerrainObjektTyp.new()
	turm.name = "Turm"
	var modell := Node3D.new()
	var teil := MeshInstance3D.new()
	teil.mesh = BoxMesh.new()
	teil.mesh.size = Vector3(1, randf_range(2.0, 9.0), 1) # Jedes Mal ein neues Modell, das der Speicher noch nicht kennt.
	modell.add_child(teil)
	teil.owner = modell
	var szene := PackedScene.new()
	szene.pack(modell)
	modell.free()
	turm.szenen = [szene]
	t.daten.typen = [turm]
	t.daten.objekte = [PackedFloat32Array([0.0, 0.0, 0.0, 1.0, 1.0, 0.0])]
	t.aussehen = TerrainAussehen.new()
	var typ := TerrainBodenTyp.new()
	typ.name = "Eigener"
	typ.textur = _textur(Color.PINK, 64)
	t.aussehen.setze_eigenen(TerrainAussehen.FEST, typ)
	# Eine Szene wie im Editor: Karte und Figur unter einem Node, dazu Dinge, die nicht aufs Tablet gehoeren.
	var welt := Node3D.new()
	root.add_child(welt)
	welt.add_child(t)
	t.owner = welt
	var ordner := Node3D.new()
	ordner.name = "Figuren"
	ordner.position = Vector3(1, 0, 0)
	welt.add_child(ordner)
	ordner.owner = welt
	var figur := CharacterBody3D.new()
	figur.name = "Hilbert"
	var koerper := MeshInstance3D.new()
	koerper.mesh = BoxMesh.new()
	koerper.mesh.size = Vector3(1, 2, 1)
	koerper.position.y = 1.0
	koerper.material_override = StandardMaterial3D.new()
	koerper.material_override.albedo_color = Color.CORNFLOWER_BLUE
	figur.add_child(koerper)
	figur.rotation.y = 0.5
	figur.position = Vector3(5, 0, 4)
	ordner.add_child(figur)
	figur.owner = welt
	for k: Node3D in [DirectionalLight3D.new(), Camera3D.new(), CharacterBody3D.new()]:
		welt.add_child(k)
		k.owner = welt
	var tablet := Tablet.new()
	root.add_child(tablet)
	tablet.server.erster_port = 8230
	tablet.teile(t, "", "0123456789abcdef01", "127.0.0.1")
	var app: Node = load("res://app/app.tscn").instantiate()
	var b := Bruecke.new()
	app.bruecke = b
	app.verbindung.frist = 0.0 # Mit --fixed-fps laeuft die Uhr viel zu schnell ab. Wie lange es hoechstens dauert, regelt _warte().
	root.add_child(app)
	_pruefe(b.html.contains("window.APP = ") and not b.html.contains("$GODOT") and b.html.contains("data:image/svg+xml;base64,"), "Die Seite kommt ohne Engine und mit Symbolen")
	b.scanne()
	await process_frame
	await process_frame
	_pruefe(b.hat("terrainApp.fehler(\"Das ist kein Code") and app.editor == null, "Ein fremder QR-Code wird abgelehnt")
	b.zeilen.append("a|verbinde|http://127.0.0.1:%d/#k=ffffffffffffffffff" % tablet.server.port)
	_pruefe(await _warte(func() -> bool: return b.hat("terrainApp.fehler(\"Dieser Code gilt nicht mehr")), "Ein alter Code auch")
	b.zeilen.append("a|modelle|0") # Vielleicht hat sie sich den Schalter von vorhin gemerkt.
	b.zeilen.append("a|verbinde|" + tablet.adresse("127.0.0.1"))
	_pruefe(await _warte(func() -> bool: return b.hat("terrainWeb.bereit(")), "Mit dem richtigen startet der Editor")
	var anzeigen := Array(b.js).filter(func(z: String) -> bool: return z.begins_with("terrainWeb.fortschritt("))
	var letzte := func(text: String) -> String: return anzeigen.filter(func(z: String) -> bool: return z.contains(text)).back()
	var alle_teile: int = tablet._lager.inhalt.size()
	_pruefe(letzte.call("Lade Assets").contains("%d,%d," % [alle_teile, alle_teile]) and letzte.call("Bereite Modelle vor") != null and letzte.call("Bereite Texturen vor") != null, "Die Anzeige nennt geladene und alle Assets: " + letzte.call("Lade Assets"))
	var e: Node = app.editor
	var da: TerrainObjektTyp = e._terrain.daten.typen[0]
	_pruefe(is_equal_approx(Vorlage.new(da.szenen[0]).masse.size.y, teil_hoehe(szene)) and tablet._lager.inhalt.keys().all(func(k: String) -> bool: return app.verbindung.speicher.hat(k)), "Das eigene Modell ist da und bleibt auf dem Geraet")
	_pruefe(not app.verbindung.letztes().is_empty(), "Damit geht es auch ohne Verbindung weiter")
	var shader: Shader = e._terrain._material.shader
	b.zeilen.append_array(["e|werkzeug|hoeher", "e|groesse|8", "e|staerke|60", "z|ab|7|pen|0.5|0.5|0.8|0|0|0"])
	for i in 15:
		b.zeilen.append("z|zieht|7|pen|%.3f|0.5|0.8|-1|0|0" % (0.5 + i * 0.004))
		await process_frame
	b.zeilen.append("z|auf|7|pen|0.56|0.5|0|0|0|0")
	_pruefe(await _warte(func() -> bool: return e._zurueck.size() == 1) and e._ungesendet, "Der Stift malt")
	await _pruefe_bogen(b, e)
	await _pruefe_ueberzug(b, e)
	b.zeilen.append("b|senden|")
	_pruefe(await _warte(func() -> bool: return b.hat("terrainWeb.gesendet(")) and t.daten.hoehen == e._terrain.daten.hoehen and t.daten.typen[0] == turm, "Die Aenderung kommt in Godot an, mit dem Original")
	_pruefe(await _warte(func() -> bool: return not e._ungesendet), "Danach ist nichts mehr offen")
	# Ein Boden, der bisher nirgends lag, und eine Hangtextur. Beides darf nichts neu uebersetzen.
	var stapel: Variant = e._terrain._material.get_shader_parameter(&"hangtexturen")
	b.zeilen.append_array(["e|werkzeug|boden", "e|groesse|6", "e|staerke|100", "e|boden|8", "z|ab|7|pen|0.5|0.5|0.8|0|0|0", "z|auf|7|pen|0.5|0.5|0|0|0|0"])
	_pruefe(await _warte(func() -> bool: return e._terrain._textur_c != null), "Ein eigener Boden laesst sich malen")
	_pruefe(e._terrain._material.shader == shader and e._terrain._material.get_shader_parameter(&"hangtexturen") == stapel, "Dabei bleiben Shader und Texturstapel dieselben")
	b.zeilen.append("b|zurueck|")
	await _pruefe_objekte(b, e, t, figur, tablet)
	t.daten.hoehen[10] = 4.0
	b.js.clear()
	b.zeilen.append("a|hole|")
	_pruefe(await _warte(func() -> bool: return b.hat("terrainWeb.bereit(")) and e._terrain.daten.hoehen[10] == 4.0, "Neu holen tauscht die Karte aus")
	b.js.clear()
	b.zeilen.append("a|neu_geladen|")
	_pruefe(await _warte(func() -> bool: return b.hat("terrainWeb.bereit(")), "Startet iOS die Oberflaeche neu, bekommt sie alles noch einmal")
	b.zeilen.append("b|export|")
	_pruefe(await _warte(func() -> bool: return b.geteilt != "") and FileAccess.file_exists(b.geteilt), "Exportieren gibt eine Datei zum Teilen")
	var teile: Array = tablet._lager.inhalt.keys()
	tablet.beende()
	b.js.clear()
	b.zeilen.append("a|hole|")
	_pruefe(await _warte(func() -> bool: return b.hat("terrainApp.fehler(\"Godot ist nicht zu erreichen")), "Ohne Godot gibt es einen Hinweis")
	for name_: String in teile:
		DirAccess.remove_absolute(app.verbindung.speicher._pfad(name_))
	for datei: String in ["user://letztes_paket.bin", "user://app.cfg", "user://terrain_karte.res"]:
		DirAccess.remove_absolute(datei)
	app.free()
	tablet.free()
	welt.free()


## Eine Figur aus der Szene: als Box da, verschiebbar, und in Godot kommt genau das an.
func _pruefe_objekte(b: Bruecke, e: Node, t: TerrainWelt, figur: Node3D, tablet: Node) -> void:
	print("Objekte aus der Szene")
	var o: Node3D = e._objekte
	_pruefe(o.liste.size() == 1 and o.liste[0].name == "Hilbert" and o.liste[0].id == "Figuren/Hilbert", "Nur die Figur ist da, ohne Licht, Kamera und Leeres")
	_pruefe(o.liste[0].box.size.is_equal_approx(Vector3(1, 2, 1)) and o.liste[0].knoten.global_position.is_equal_approx(Vector3(6, 0, 4)) and not o.liste[0].modell, "Ihre graue Box ist so gross und steht dort wie sie")
	var bild := func(p: Vector3) -> Vector2: return e._kamera.unproject_position(p) / e.get_viewport().get_visible_rect().size
	var von: Vector2 = bild.call(Vector3(6, 1, 4))
	var nach: Vector2 = von + bild.call(Vector3(12, 0, -6)) - bild.call(Vector3(6, 0, 4))
	var drehung := figur.global_basis
	b.zeilen.append_array(["e|werkzeug|verschieben", "z|ab|7|pen|%.5f|%.5f|0.8|0|0|0" % [von.x, von.y], "z|zieht|7|pen|%.5f|%.5f|0.8|-1|0|0" % [nach.x, nach.y], "z|auf|7|pen|%.5f|%.5f|0|0|0|0" % [nach.x, nach.y]])
	_pruefe(await _warte(func() -> bool: return not o.bewegte().is_empty()) and e._ungesendet and b.hat("terrainWeb.objekte("), "Mit dem Stift laesst sie sich verschieben")
	var ziel: Vector3 = o.liste[0].lage.origin
	_pruefe(o.liste[0].schild.visible and o.liste[0].schild.text == "Hilbert", "Beim Verschieben steht ihr Name darueber")
	b.zeilen.append_array(["e|namen|0", "a|namen|0"])
	_pruefe(await _warte(func() -> bool: return not o.liste[0].schild.visible) and o.visible, "Die Namen lassen sich ausblenden, die Objekte bleiben")
	b.zeilen.append_array(["e|werkzeug|hoeher", "e|werkzeug|verschieben"])
	await process_frame
	await process_frame
	var c := ConfigFile.new()
	_pruefe(o.an and not o.liste[0].schild.visible and c.load("user://app.cfg") == OK and c.get_value("ansicht", "namen") == false, "Das bleibt so, auch nach einem Neustart")
	b.zeilen.append_array(["e|namen|1", "a|namen|1"])
	_pruefe(await _warte(func() -> bool: return o.liste[0].schild.visible), "Und wieder einblenden")
	_pruefe(Vector2(ziel.x - 12, ziel.z + 6).length() < 1.5 and absf(ziel.y - e._hoehe_bei(Vector2(ziel.x, ziel.z))) < 0.01, "Sie landet unter dem Stift und auf dem Boden (%s)" % ziel)
	e._befiehl("zurueck", "")
	_pruefe(o.bewegte().is_empty(), "Rueckgaengig stellt sie zurueck")
	e._befiehl("vor", "")
	e._befiehl("objekt", "0")
	_pruefe(e._ziel.distance_to(ziel) < 2.0 and e._abstand < 30.0, "Aus der Liste gewaehlt, faehrt die Kamera hin")
	b.js.clear()
	b.zeilen.append("b|senden|")
	_pruefe(await _warte(func() -> bool: return b.hat("terrainWeb.gesendet(")) and figur.global_position.distance_to(ziel) < 0.01 and figur.global_basis.is_equal_approx(drehung), "In Godot steht sie jetzt auch dort, gedreht wie vorher")
	_pruefe(await _warte(func() -> bool: return o.bewegte().is_empty() and not e._ungesendet), "Danach ist nichts mehr offen")
	# Inzwischen hat sie jemand in Godot bewegt: Erst fragen.
	var fragen := []
	tablet.frage = func(text: String, ja: Callable) -> void: fragen.append([text, ja])
	figur.position.x += 3.0
	var hier := figur.global_position
	o.stelle(0, Transform3D(o.liste[0].lage.basis, ziel + Vector3(1, 0, 0)))
	b.js.clear()
	b.zeilen.append("b|senden|")
	_pruefe(await _warte(func() -> bool: return b.hat("terrainWeb.gesendet(")) and fragen.size() == 1 and fragen[0][0].contains("Hilbert") and figur.global_position == hier, "Steht sie in Godot woanders, fragt es nach")
	fragen[0][1].call(true)
	_pruefe(figur.global_position.distance_to(ziel + Vector3(1, 0, 0)) < 0.01, "Nach dem Ja gilt der Platz vom Tablet")
	await _pruefe_griffe(b, e, figur, tablet)
	var Szene := load("res://addons/terrain_editor/terrain_szene.gd")
	_pruefe(Szene.finde(t, "../" + String(t.name)) == null and Szene.finde(t, "/root") == null and Szene.finde(t, String(t.name)) == null, "Anderes als Objekte der Szene laesst sich nicht verschieben")


## Zieht mit dem Stift von einer Stelle im Bild zur anderen.
func _zieh(b: Bruecke, e: Node, von: Vector2, nach: Vector2) -> void:
	var breit: Vector2 = e.get_viewport().get_visible_rect().size
	b.zeilen.append("z|ab|7|pen|%.6f|%.6f|0.8|0|0|0" % [von.x / breit.x, von.y / breit.y])
	for i in range(1, 9):
		var p := von.lerp(nach, i / 8.0) / breit
		b.zeilen.append("z|zieht|7|pen|%.6f|%.6f|0.8|-1|0|0" % [p.x, p.y])
		await process_frame # Nur der letzte Punkt je Bild zaehlt.
	b.zeilen.append("z|auf|7|pen|%.6f|%.6f|0|0|0|0" % [nach.x / breit.x, nach.y / breit.y])
	for i in 3:
		await process_frame


## Achsen und Ringe: genau in eine Richtung, um genau eine Achse, und in Godot kommt beides an.
func _pruefe_griffe(b: Bruecke, e: Node, figur: Node3D, tablet: Node) -> void:
	print("Achsen und Ringe")
	var o: Node3D = e._objekte
	var Achsen := load("res://addons/terrain_editor/terrain_achsen.gd")
	b.zeilen.append("a|hole|")
	b.js.clear()
	await _warte(func() -> bool: return b.hat("terrainWeb.bereit("))
	b.zeilen.append_array(["e|werkzeug|verschieben", "e|objekt_dreht|0", "e|rasten|0", "b|objekt|0"])
	await process_frame
	await process_frame
	var gerade := PackedStringArray()
	for achse in 3:
		var vor: Transform3D = o.liste[0].lage
		var mitte: Vector2 = e._kamera.unproject_position(vor.origin)
		var spitze: Vector2 = Achsen.spitzen(e._kamera, Transform3D.IDENTITY, vor.origin, true, o.skala)[achse]
		await _zieh(b, e, mitte.lerp(spitze, 0.7), mitte.lerp(spitze, 1.5))
		var weg: Vector3 = o.liste[0].lage.origin - vor.origin
		var quer: Vector3 = weg - Achsen.RICHTUNGEN[achse] * weg[achse]
		if weg[achse] > 0.2 and quer.length() < 0.001 and o.liste[0].lage.basis.is_equal_approx(vor.basis):
			gerade.append("%s %.2f" % [Achsen.NAMEN[achse], weg[achse]])
	_pruefe(gerade.size() == 3, "Jede Achse verschiebt nur in ihre Richtung (%s)" % ", ".join(gerade))
	b.zeilen.append_array(["e|objekt_dreht|1", "e|rasten|1"])
	await process_frame
	var gedreht := PackedStringArray()
	for achse in 3:
		var vor: Transform3D = o.liste[0].lage
		var ring: PackedVector2Array = Achsen.ringe(e._kamera, Transform3D.IDENTITY, vor.origin, o.skala)[achse]
		if ring.is_empty():
			continue
		# Eine Stelle, an der sich keine zwei Ringe kreuzen.
		var andere: Array[PackedVector2Array] = Achsen.ringe(e._kamera, Transform3D.IDENTITY, vor.origin, o.skala)
		andere[achse] = PackedVector2Array()
		var ab := range(40).filter(func(k: int) -> bool: return Achsen.ring_treffer(andere, ring[k], o.skala * 1.6) < 0)
		if ab.is_empty():
			print("    Ring %s liegt ganz unter den anderen" % Achsen.NAMEN[achse])
			continue
		await _zieh(b, e, ring[ab[0]], ring[ab[0] + 6])
		var soll: Basis = Basis(Achsen.RICHTUNGEN[achse], deg_to_rad(45.0)) * vor.basis
		if o.liste[0].lage.basis.is_equal_approx(soll) and o.liste[0].lage.origin.is_equal_approx(vor.origin):
			gedreht.append(Achsen.NAMEN[achse])
	_pruefe(gedreht.size() == 3, "Jeder Ring dreht um seine Achse, eingerastet auf 45 Grad (%s)" % ", ".join(gedreht))
	var lage: Transform3D = o.liste[0].lage
	e._befiehl("zurueck", "")
	_pruefe(not o.liste[0].lage.basis.is_equal_approx(lage.basis), "Auch eine Drehung laesst sich zuruecknehmen")
	e._befiehl("vor", "")
	b.js.clear()
	b.zeilen.append("b|senden|")
	await _warte(func() -> bool: return b.hat("terrainWeb.gesendet("))
	_pruefe(figur.global_transform.is_equal_approx(lage), "Godot bekommt Ort, Hoehe und Drehung")
	_pruefe(await _warte(func() -> bool: return o.bewegte().is_empty()), "Danach ist auch das verbucht")
	b.zeilen.append("b|objekt_boden|")
	await _warte(func() -> bool: return not o.bewegte().is_empty(), 2.0)
	var tief: float = (o.liste[0].lage * (o.liste[0].box as AABB)).position.y
	_pruefe(absf(tief - e._hoehe_bei(Vector2(lage.origin.x, lage.origin.z))) < 0.01, "Auf den Boden gestellt, beruehrt der tiefste Punkt den Boden (%.3f)" % tief)
	b.zeilen.append("b|objekt_zurueck|")
	await _warte(func() -> bool: return o.bewegte().is_empty(), 2.0)
	_pruefe(o.liste[0].lage.is_equal_approx(lage), "Und zurueck steht sie wieder wie in Godot")
	# Mit eingeschaltetem Schalter kommt das Modell mit.
	b.zeilen.append_array(["a|modelle|1", "a|hole|"])
	b.js.clear()
	await _warte(func() -> bool: return b.hat("terrainWeb.bereit("))
	var m: Array[Mesh] = o.meshes()
	_pruefe(o.liste[0].modell and m.size() == 1 and m[0].get_aabb().size.is_equal_approx(Vector3(1, 2, 1)) and o.liste[0].knoten.global_transform.is_equal_approx(figur.global_transform), "Mit \"Alle Modelle laden\" steht dort das echte Modell")
	_pruefe(m.size() == 1 and (m[0].surface_get_material(0) as StandardMaterial3D).albedo_color == Color.CORNFLOWER_BLUE, "Mit seinem Material aus der Szene")
	b.zeilen.append("a|modelle|0")


func teil_hoehe(szene: PackedScene) -> float:
	return Vorlage.new(szene).masse.size.y
