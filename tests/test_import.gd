extends "res://tests/test_terrain.gd"
## Prueft den Import aus dem Asset-Ordner: cfg lesen, Typen anlegen und nachfuehren, Fehler melden, neue Dateien vorschlagen.
## Arbeitet nur in user://. Die Meldungen und Knoepfe in der Leiste gibt es nur im Editor.
## Aufruf: godot --headless --path . --script res://tests/test_import.gd

const Import := preload("res://addons/terrain_editor/terrain_import.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const BASIS := "user://test_import"
const MODELL := "res://addons/terrain_editor/modelle/"
const BILD := "res://addons/terrain_editor/objekte/8_steine.png"

var _gespeichert := PackedStringArray()


func _laufe() -> void:
	_raeume(BASIS)
	_pruefe_objekte()
	_pruefe_nachfuehren()
	_pruefe_fehler()
	_pruefe_boeden()
	_pruefe_foliage_und_aufkleber()
	_pruefe_vorschlag()
	_pruefe_verwaist()
	_pruefe_ausgeblendet()
	_raeume(BASIS)
	Import.verwaist.clear()
	Import.ausgeblendet.clear()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _raeume(wo: String) -> void:
	if not wo.begins_with("user://") or not DirAccess.dir_exists_absolute(wo):
		return
	for d in DirAccess.get_directories_at(wo):
		_raeume(wo.path_join(d))
	for d in DirAccess.get_files_at(wo):
		DirAccess.remove_absolute(wo.path_join(d))
	DirAccess.remove_absolute(wo)


func _speichere(was: Resource, ziel: String) -> bool:
	_gespeichert.append(ziel if ziel else was.resource_path)
	return ResourceSaver.save(was, ziel if ziel else was.resource_path) == OK


## Ein Import in einem eigenen Ordner.
func _neu(name_: String) -> Import:
	var i := Import.new()
	i.ordner = BASIS.path_join(name_).path_join("assets")
	i.ziel_objekte = BASIS.path_join(name_).path_join("objekte")
	i.ziel_foliage = i.ziel_objekte.path_join("foliage")
	i.ziel_aufkleber = i.ziel_objekte.path_join("aufkleber")
	i.ziel_gras = i.ziel_objekte.path_join("gras")
	i.ziel_aussehen = i.ziel_objekte.path_join("aussehen.tres")
	DirAccess.make_dir_recursive_absolute(i.ordner)
	return i


func _cfg(i: Import, text: String) -> void:
	var d := FileAccess.open(i.cfg_pfad(), FileAccess.WRITE)
	d.store_string(text)


func _modell(i: Import, wohin: String, was := "mauer_ziegel_1.tscn") -> void:
	DirAccess.make_dir_recursive_absolute(i.ordner.path_join(wohin).get_base_dir())
	DirAccess.copy_absolute(MODELL + was, i.ordner.path_join(wohin))


func _bild(i: Import, wohin: String, durchsichtig := false, breit := 32) -> void:
	DirAccess.make_dir_recursive_absolute(i.ordner.path_join(wohin).get_base_dir())
	var b := Image.create_empty(breit, 32, false, Image.FORMAT_RGBA8)
	b.fill(Color(1, 0, 0, 0 if durchsichtig else 1))
	b.fill_rect(Rect2i(8, 8, 16, 16), Color.GREEN)
	b.save_png(i.ordner.path_join(wohin))


func _start(i: Import) -> void:
	_gespeichert.clear()
	i.laufe(_speichere)


func _pruefe_objekte() -> void:
	print("Objekte")
	var i := _neu("objekte")
	_start(i)
	_pruefe(i.fehler.is_empty() and i.neue.is_empty() and _gespeichert.is_empty(), "Ohne cfg geschieht nichts")
	var m := _erstes("mauer")
	_modell(i, "burg/mauer_a.tscn", m)
	_modell(i, "burg/mauer_b.tscn", m)
	_bild(i, "burg/mauer.png")
	_modell(i, "eiche_1.tscn", _erstes("laubbaum"))
	_modell(i, "eiche_2.tscn", _erstes("laubbaum"))
	_cfg(i, """; Kommentar
[mauer/burgmauer]
name = "Alte Mauer"
modelle = ["burg/mauer_a.tscn", "burg/mauer_b.tscn"]
vorschau = "burg/mauer.png"

[baum/eiche] ; mit Muster
modelle = "eiche_*.tscn"
groesse = [1.4, 0.8]
""")
	_start(i)
	var mauer := load(i.ziel_objekte + "/asset_burgmauer.tres") as TerrainObjektTyp
	_pruefe(i.fehler.is_empty() and mauer != null and mauer.name == "Alte Mauer" and mauer.szenen.size() == 2 and mauer.vorschau.ends_with("mauer.png"), "Eine Mauer aus zwei Modellen %s" % i.fehler)
	_pruefe(mauer.gruppe() == TerrainObjektTyp.Kategorie.MAUER and mauer.art == TerrainObjektTyp.Art.KETTE and mauer.senkrecht, "  mit den Voreinstellungen einer Mauer")
	var eiche := load(i.ziel_objekte + "/asset_eiche.tres") as TerrainObjektTyp
	_pruefe(eiche.szenen.size() == 2 and eiche.art == TerrainObjektTyp.Art.EINZELN and is_equal_approx(eiche.skala_min, 0.8) and is_equal_approx(eiche.skala_max, 1.4) and eiche.name == "Eiche", "Ein Muster findet beide Eichen, die Groesse gilt")
	_pruefe(i.geaendert == PackedStringArray(["mauer/burgmauer", "baum/eiche"]) and i.neue.is_empty(), "Alles ist zugeordnet")
	_start(i)
	_pruefe(_gespeichert.is_empty() and i.geaendert.is_empty(), "Beim naechsten Mal wird nichts neu geschrieben")
	_modell(i, "eiche_3.tscn", _erstes("laubbaum"))
	_start(i)
	_pruefe(eiche.szenen.size() == 3 and _gespeichert.size() == 1, "Eine dritte passt zum Muster und kommt von selbst dazu")


func _erstes(teil: String) -> String:
	for d in DirAccess.get_files_at(MODELL):
		if d.contains(teil) and d.get_extension() == "tscn":
			return d
	return ""


func _pruefe_nachfuehren() -> void:
	print("Nachfuehren")
	var i := _neu("nach")
	_modell(i, "a.tscn", _erstes("mauer"))
	_modell(i, "b.tscn", _erstes("mauer"))
	_cfg(i, "[mauer/wall]\nmodelle = [\"a.tscn\"]\nsichtweite = 80\n")
	_start(i)
	var t := load(i.ziel_objekte + "/asset_wall.tres") as TerrainObjektTyp
	var d := TerrainDaten.neu(64) # Eine Karte, auf der sie schon steht.
	d.typen.append(t)
	t.auto_kollision = false # In der Leiste eingestellt.
	t.sichtweite = 10.0
	_cfg(i, "[mauer/wall]\nname = \"Neu\"\nmodelle = [\"b.tscn\"]\nsichtweite = 80\n")
	_start(i)
	_pruefe(d.typen[0].szenen[0].resource_path.ends_with("b.tscn") and d.typen[0].name == "Neu", "Karten bekommen das neue Modell")
	_pruefe(not t.auto_kollision and t.sichtweite == 80.0, "Was in der cfg steht, gilt. Der Rest bleibt, wie er eingestellt ist")
	DirAccess.rename_absolute(i.ordner + "/b.tscn", i.ordner + "/umbenannt.tscn")
	_cfg(i, "[mauer/wall]\nmodelle = [\"umbenannt.tscn\"]\n")
	_start(i)
	_pruefe(load(i.ziel_objekte + "/asset_wall.tres") == t and t.szenen[0].resource_path.ends_with("umbenannt.tscn"), "Eine umbenannte Datei bleibt derselbe Typ")
	_cfg(i, "[objekt/wall]\nmodelle = [\"umbenannt.tscn\"]\nreihe = false\n")
	_start(i)
	_pruefe(i.fehler.is_empty() and t.gruppe() == TerrainObjektTyp.Kategorie.SONSTIGES and t.art == TerrainObjektTyp.Art.EINZELN and not t.senkrecht, "Eine andere Art stellt ihn um")


func _pruefe_fehler() -> void:
	print("Fehler")
	var i := _neu("fehler")
	_modell(i, "a.tscn", _erstes("mauer"))
	_cfg(i, "[mauer/gut]\nmodelle = [\"a.tscn\"]\n")
	_start(i)
	var kopf := "[mauer/gut]\nmodelle = [\"a.tscn\"]\n"
	for fall: Array in [
		["[mauer/x]\nmodelle = [\"weg.tscn\"]", "weg.tscn", "Fehlende Datei"],
		["[mauer/x]\nmodele = [\"a.tscn\"]", "Meintest du „modelle“", "Tippfehler im Schluessel"],
		["[mauern/x]\nmodelle = [\"a.tscn\"]", "Meintest du „mauer“", "Tippfehler in der Art"],
		["[mauer/x]\nmodelle = [\"a.tscn\"", "Schreibweise", "Klammer vergessen"],
		["[mauer/x]\nmodelle = [\"a.tscn\"]\nabstand = 500", "zwischen 0.5 und 20", "Ausserhalb der Grenzen"],
		["[mauer/x]\nmodelle = [\"a.tscn\"]\nsenkrecht = \"ja\"", "true oder false", "Falscher Wert"],
		["[mauer/x]\nmodelle = [\"a.tscn\"]\nstandort = \"dach\"", "hang_aufrecht", "Unbekanntes Wort"],
		["[mauer/x]\nname = \"X\"", "Es fehlt „modelle“", "Ohne Modell"],
		["[baum/gut]\nmodelle = [\"a.tscn\"]", "gibt es schon in Zeile 1", "Doppelte Kennung"],
		["[mauer/Große Mauer]\nmodelle = [\"a.tscn\"]", "„grosse_mauer“", "Unerlaubte Kennung"],
		["[mauer]\nmodelle = [\"a.tscn\"]", "[art/kennung]", "Ohne Kennung"],
	]:
		_cfg(i, kopf + fall[0] + "\n")
		_start(i)
		_pruefe(i.fehler.size() == 1 and i.fehler[0].contains(fall[1]) and i.fehler[0].contains("Zeile 3") and not ResourceLoader.exists(i.ziel_objekte + "/asset_x.tres") and _gespeichert.is_empty() and i.neue.is_empty(), "%s: %s" % [fall[2], i.fehler])
	var t := load(i.ziel_objekte + "/asset_gut.tres") as TerrainObjektTyp
	_cfg(i, "[mauer/gut]\nmodelle = [\"weg.tscn\"]\n")
	_start(i)
	_pruefe(t.szenen.size() == 1 and i.fehler.size() == 1 and not Import.verwaist.has(t.resource_path), "Bei einem Fehler bleibt der bisherige Typ")


func _pruefe_boeden() -> void:
	print("Boeden")
	var i := _neu("boeden")
	var eintrag := "[%s/%s]\ntextur = \"%s\"\n"
	_cfg(i, eintrag % ["boden", "eins", BILD] + eintrag % ["boden", "zwei", BILD] + "kachel = 3\nausgefranst = true\n" + eintrag % ["hang", "wand", BILD])
	_start(i)
	var a := load(i.ziel_aussehen) as TerrainAussehen
	_pruefe(i.fehler.is_empty() and a.eigene.size() == 2 and a.eigene[1].name == "Zwei" and is_equal_approx(a.eigene[1].groesse, 3.0) and a.eigene[1].lose, "Zwei Boeden im gemeinsamen Aussehen %s" % i.fehler)
	_pruefe(a.eigene_haenge.size() == 1 and is_equal_approx(a.eigene_haenge[0].groesse, 6.0) and i.boden_texturen.size() == 3, "Und eine Hangtextur")
	_cfg(i, eintrag % ["boden", "drei", BILD] + eintrag % ["boden", "zwei", BILD] + eintrag % ["boden", "eins", BILD] + "name = \"Umbenannt\"\n" + eintrag % ["hang", "wand", BILD])
	_start(i)
	_pruefe(a.eigene.map(func(b: TerrainBodenTyp) -> String: return b.name) == ["Umbenannt", "Zwei", "Drei"], "Umsortiert behaelt jeder seinen Platz")
	_start(i)
	_pruefe(_gespeichert.is_empty(), "Danach ist nichts mehr zu tun")
	var viele := ""
	for k in 20:
		viele += eintrag % ["boden", "b%d" % k, BILD]
	_cfg(i, viele)
	_start(i)
	_pruefe(i.fehler.size() == 7 and i.fehler[0].contains("16 Plätze") and a.eigene.size() == 16, "Mehr als 16 passen nicht, das wird gesagt")


func _pruefe_foliage_und_aufkleber() -> void:
	print("Foliage und Aufkleber")
	var i := _neu("rest")
	_cfg(i, "[foliage/farn]\nbilder = [\"%s\"]\ndichte = 250\nhoehe = 0.8\nfarbe = \"#80ff00\"\nwaechst = \"unter_wasser\"\n[aufkleber/farn]\nbilder = [\"%s\"]\ngroesse = 2\nnass = true\n" % [BILD, BILD]
			+ "[gras/hafer]\nmodelle = [\"%sgras_weizen_1.tscn\"]\ndichte = 9\nwind = 0.2\n" % MODELL)
	_start(i)
	var g := load(i.ziel_gras + "/asset_hafer.tres") as TerrainGrasTyp
	_pruefe(g != null and g.modelle.size() == 1 and g.dichte == 9.0 and is_equal_approx(g.wind, 0.2) and g.name == "Hafer", "Ein Grasmodell")
	var f := load(i.ziel_foliage + "/asset_farn.tres") as TerrainFoliageTyp
	var a := load(i.ziel_aufkleber + "/asset_farn.tres") as TerrainAufkleberTyp
	_pruefe(i.fehler.is_empty() and f.bilder.size() == 1 and f.dichte == 250.0 and f.wo == TerrainFoliageTyp.Wo.UNTER_WASSER and f.farbe.is_equal_approx(Color("#80ff00")), "Foliage %s" % i.fehler)
	_pruefe(a.bilder.size() == 1 and a.groesse == 2.0 and a.nass, "Ein Aufkleber darf dieselbe Kennung haben")


func _pruefe_vorschlag() -> void:
	print("Vorschlaege")
	var i := _neu("vorschlag")
	var m := _erstes("mauer")
	_modell(i, "Burg/Mauer_a.tscn", m)
	_modell(i, "Burg/Mauer_b.tscn", m)
	_bild(i, "Burg/Mauer.png")
	_modell(i, "bäume/Große Eiche.tscn", _erstes("laubbaum"))
	_modell(i, "dinge/kiste7.tscn", m)
	_modell(i, "graeser/hafer.tscn", "gras_weizen_1.tscn")
	_bild(i, "boden/waldweg_color.png")
	_bild(i, "boden/waldweg_normal.png")
	_bild(i, "sonst/fleck.png", true)
	_bild(i, "sonst/platte.png", false, 64)
	_modell(i, "quellen/tief/alt.tscn", m)
	var anfang := "; Meine Notiz\n[ignorieren]\ndateien = [\"quellen/*\"]" # Ohne Zeilenende.
	_cfg(i, anfang)
	_start(i)
	_pruefe(i.neue.size() == 8 and not i.neue.has("Burg/Mauer.png") and not i.neue.has("boden/waldweg_normal.png"), "Neu sind 8 Dateien, Vorschaubild, Normal Map und Ignoriertes zaehlen nicht %s" % i.neue)
	var titel := i.trage_ein()
	var soll := ["gras/hafer", "mauer/mauer", "baum/grosse_eiche", "objekt/kiste", "boden/waldweg", "aufkleber/fleck", "boden/platte"]
	_pruefe(titel.size() == soll.size() and soll.all(func(s: String) -> bool: return titel.has(s)), "Geraten: %s" % ", ".join(titel))
	var text := FileAccess.get_file_as_string(i.cfg_pfad())
	_pruefe(text.begins_with(anfang + "\n") and text.contains("modelle = [\"Burg/Mauer_a.tscn\", \"Burg/Mauer_b.tscn\"]") and text.contains("vorschau = \"Burg/Mauer.png\""), "Was schon in der cfg stand, bleibt unangetastet")
	_start(i)
	# Bilder in user:// importiert Godot nicht, darum warten die Boeden hier.
	_pruefe(i.fehler.is_empty() and i.neue.is_empty() and i.wartet and i.geaendert.size() == 4, "Danach ist alles zugeordnet und die Modelle sind Typen %s %s" % [i.fehler, i.neue])
	_pruefe((load(i.ziel_objekte + "/asset_grosse_eiche.tres") as TerrainObjektTyp).name == "Große Eiche", "Umlaute bleiben im Namen")
	_modell(i, "Burg/Mauer_c.tscn", m)
	_start(i)
	_pruefe(i.trage_ein() == PackedStringArray(["mauer/mauer_2"]), "Eine vergebene Kennung wird nicht noch einmal benutzt")
	var leer := _neu("leer")
	_pruefe(leer.bereite_vor() and FileAccess.get_file_as_string(leer.cfg_pfad()) == Import.KOPF, "Eine neue cfg beginnt mit der Anleitung")
	_start(leer)
	_pruefe(leer.fehler.is_empty() and leer.eintraege.is_empty(), "  und die stoert beim Lesen nicht")


func _pruefe_verwaist() -> void:
	print("Eintrag geloescht")
	var i := _neu("weg")
	_modell(i, "a.tscn", _erstes("mauer"))
	_cfg(i, "[mauer/eins]\nmodelle = [\"a.tscn\"]\n[mauer/zwei]\nmodelle = [\"a.tscn\"]\n")
	_start(i)
	var pfad := i.ziel_objekte + "/asset_zwei.tres"
	_cfg(i, "[mauer/eins]\nmodelle = [\"a.tscn\"]\n")
	_start(i)
	var liste := Paket.lade_typen("res://gibt_es_nicht", i.ziel_objekte, TerrainObjektTyp)
	_pruefe(ResourceLoader.exists(pfad) and Import.verwaist.has(pfad) and liste.size() == 1, "Der Typ bleibt fuer die Karten, steht aber nicht mehr in der Auswahl")
	DirAccess.remove_absolute(i.cfg_pfad())
	_start(i)
	_pruefe(Import.verwaist.is_empty(), "Fehlt die ganze cfg, verschwindet nichts")


func _pruefe_ausgeblendet() -> void:
	print("Mitgelieferte ausblenden")
	var i := _neu("aus")
	var alle := Import.mitgelieferte()
	_pruefe(alle.size() == 52 and alle.has_all(["baum/laubbaum", "bruecke/holzbruecke", "foliage/gaensebluemchen", "aufkleber/pfuetze", "gras/weizen", "boden/wiese", "hang/bergwand"]), "Alle mitgelieferten haben eine eigene Kennung (%d)" % alle.size())
	_cfg(i, "[mitgeliefert]\nausblenden = [\"baum\", \"Mauer/Zaun\", \"pflanze/hang*\", \"foliage/Gänseblümchen\", \"boden/erde\"]\nbehalten = \"baum/laubbaum\"\n")
	_start(i)
	var namen := _namen(TerrainObjektTyp.MITGELIEFERT, TerrainObjektTyp)
	_pruefe(i.fehler.is_empty() and namen.has("Laubbaum") and namen.has("Steinmauer") and namen.has("Efeu") and not ["Nadelbaum", "Hangkiefer", "Zaun", "Hangfarn"].any(namen.has), "Arten, einzelne und Muster, mit Ausnahme %s" % i.fehler)
	_pruefe(_namen(TerrainFoliageTyp.MITGELIEFERT, TerrainFoliageTyp).size() == 4, "Umlaute gehen auch")
	_pruefe(Import.ausgeblendet.has(TerrainObjektTyp.EIGENE + "/2_zaun.tres"), "Die angepasste Fassung verschwindet mit")
	_pruefe(Import.waehlbar("boden", [0, 1, 2]) == [0, 2] and Import.waehlbar("boden", [0, 1, 2], [1]) == [0, 1, 2] and Import.waehlbar("hang", [0, 1]) == [0, 1], "Der Boden fehlt, ausser er ist gerade benutzt")
	var zaun := load(TerrainObjektTyp.MITGELIEFERT + "/2_zaun.tres") as TerrainObjektTyp
	var d := TerrainDaten.neu(64)
	var keine: Array[TerrainDaten] = []
	_pruefe(not Paket.alle_typen(keine)[0].has(zaun.resource_path) and Paket.alle_typen(keine, true)[0].has(zaun.resource_path), "Vom Tablet kommt er trotzdem heil zurueck")
	d.typen.append(zaun)
	_pruefe(Paket.alle_typen([d] as Array[TerrainDaten])[0].has(zaun.resource_path), "Karten behalten ihn")
	_modell(i, "a.tscn", _erstes("mauer"))
	_cfg(i, "[mitgeliefert]\nausblenden = true\n[mauer/meine]\nmodelle = [\"a.tscn\"]\n")
	_start(i)
	var rest := Paket.lade_typen(TerrainObjektTyp.MITGELIEFERT, i.ziel_objekte, TerrainObjektTyp)
	_pruefe(i.fehler.is_empty() and rest.size() == 1 and rest[0].name == "Meine", "Alles aus, nur das Eigene steht noch da")
	_pruefe(Import.waehlbar("boden", [0, 1]) == [0, 1] and Import.waehlbar("boden", [0, 1, 8]) == [8], "Ohne eigenen Boden bleiben die mitgelieferten")
	for fall: Array in [
		["ausblenden = [\"baun\", \"gras\"]", "Meintest du „baum“", "Tippfehler in der Art"],
		["ausblenden = [\"baum/laubaum\", \"gras\"]", "Meintest du „baum/laubbaum“", "Tippfehler im Namen"],
		["ausblende = true\nausblenden = \"gras\"", "Meintest du „ausblenden“", "Tippfehler im Schluessel"],
		["ausblenden = \"gras\"\nbehalten = 3", "muss true oder eine Liste sein", "Falscher Wert"],
	]:
		_cfg(i, "[mitgeliefert]\n%s\n" % fall[0])
		_start(i)
		_pruefe(i.fehler.size() == 1 and i.fehler[0].contains(fall[1]) and i.fehler[0].contains("Zeile 1") and Import.ausgeblendet.size() == 12, "%s: %s" % [fall[2], i.fehler])
	_cfg(i, "")
	_start(i)
	_pruefe(Import.ausgeblendet.is_empty() and _namen(TerrainObjektTyp.MITGELIEFERT, TerrainObjektTyp).size() == 19, "Ohne den Eintrag sind alle wieder da")


func _namen(ordner: String, klasse: Script) -> Array:
	return Paket.lade_typen(ordner, "res://gibt_es_nicht", klasse).map(func(t: Resource) -> String: return t.name)
