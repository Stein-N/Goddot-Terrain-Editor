extends SceneTree
## Prueft, ob benachbarte Karten an ihren Grenzen zusammenpassen: beim Angleichen und bei Strichen ueber die Grenze.
## Aufruf: godot --headless --path . --script res://tests/test_grenzen.gd

const Grenzen := preload("res://addons/terrain_editor/terrain_grenzen.gd")
const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const W := Pinsel.Werkzeug
const S := TerrainDaten.Seite

var _fehler := 0
var _anzahl := 0


func _init() -> void:
	_laufe.call_deferred()


func _laufe() -> void:
	_pruefe_mitte()
	_pruefe_fuehrung()
	_pruefe_wasser()
	_pruefe_versatz()
	_pruefe_nachbarn()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _pruefe(gut: bool, was: String) -> void:
	_anzahl += 1
	if not gut:
		_fehler += 1
	print("  %s  %s" % ["ok    " if gut else "FEHLER", was])


## Vier Karten im Quadrat, jede mit eigenen Huegeln und eigenem Boden.
func _vier() -> Array[TerrainDaten]:
	var aus: Array[TerrainDaten] = []
	for k in 4:
		var d := TerrainDaten.neu(64)
		var n := d.punkte()
		for i in d.hoehen.size():
			d.hoehen[i] = sin((i % n) * 0.09 + k * 2.0) * 1.5 + cos((i / n) * 0.07 + k) * 1.2 + k * 0.8
			if k == 1:
				d.boden_a[i * 4] = 255
			elif k == 2:
				d.boden_a[i * 4 + 1] = 200
		aus.append(d)
	return aus


func _orte() -> Array[Vector3]:
	return [Vector3.ZERO, Vector3(64, 0, 0), Vector3(0, 0, 64), Vector3(64, 0, 64)]


func _summen_stimmen(d: TerrainDaten) -> bool:
	for i in d.hoehen.size():
		var summe := d.boden_a[i * 4] + d.boden_a[i * 4 + 1] + d.boden_a[i * 4 + 2] + d.boden_a[i * 4 + 3] + d.boden_b[i * 4] + d.boden_b[i * 4 + 1] + d.boden_b[i * 4 + 2]
		if summe > 258:
			return false
	return true


func _pruefe_mitte() -> void:
	print("Vier Karten treffen sich in der Mitte")
	var karten := _vier()
	var vorher := karten.map(func(d: TerrainDaten) -> TerrainDaten: return d.duplicate(true))
	var g := Grenzen.new(karten, _orte())
	_pruefe(g.offene() > 400, "Vorher passt nichts zusammen (%d Stellen)" % g.offene())
	var beginn := Time.get_ticks_msec()
	var schritte := g.gleiche_an(8.0)
	print("  Dauer: %d ms" % (Time.get_ticks_msec() - beginn))
	_pruefe(g.offene() == 0 and schritte.size() == 4, "Danach passen alle Grenzen, auch die Ecke in der Mitte")
	_pruefe(range(4).all(func(k: int) -> bool: return karten[k].hoehen[64 * 129 + 64] == vorher[k].hoehen[64 * 129 + 64]), "Die Kartenmitten bleiben unberuehrt")
	_pruefe(karten.all(_summen_stimmen), "Nirgends liegt mehr als ein ganzer Boden")
	var steilste := 0.0
	for k in 4:
		var d := karten[k]
		for z in 128:
			for x in 128:
				steilste = maxf(steilste, maxf(absf(d.hoehen[z * 129 + x + 1] - d.hoehen[z * 129 + x]), absf(d.hoehen[z * 129 + x + 129] - d.hoehen[z * 129 + x])))
	_pruefe(steilste < 0.45, "Es entsteht keine Stufe (hoechstens %.2f m auf 0,5 m)" % steilste)
	_pruefe(g.gleiche_an(8.0).is_empty(), "Noch einmal angleichen aendert nichts")
	for s: Dictionary in schritte:
		karten[s.karte].schreibe(s.vorher)
	_pruefe(range(4).all(func(k: int) -> bool: return karten[k].hoehen == vorher[k].hoehen and karten[k].boden_a == vorher[k].boden_a), "Rueckgaengig stellt alles wieder her")
	for s: Dictionary in schritte:
		karten[s.karte].schreibe(s.nachher)
	_pruefe(g.offene() == 0, "Wiederholen gleicht wieder an")


func _pruefe_fuehrung() -> void:
	print("Eine Karte gibt vor")
	var karten := _vier()
	var g := Grenzen.new(karten, _orte())
	var alt := karten[0].hoehen.duplicate()
	g.gleiche_an(8.0, PackedInt32Array([0]))
	_pruefe(g.offene() == 0 and karten[0].hoehen == alt, "Sie selbst bleibt dabei, wie sie ist")
	# Nur ein Stueck am Rand geaendert: Der Rest der Grenze bleibt stehen.
	var b := karten[1].hoehen.duplicate()
	var p := Pinsel.new()
	p.werkzeug = W.HOEHER
	p.radius = 5.0
	p.beginne(karten[0], Vector2(32, 0))
	for i in 10:
		p.tupfe(Vector2(32, 0), 0.1)
	p.beende()
	_pruefe(g.am_rand(0, p.bereich) and not g.am_rand(0, Rect2i(20, 20, 9, 9)), "Merkt, ob ein Strich den Rand beruehrt")
	_pruefe(not g.am_rand(0, Rect2i(0, 20, 9, 9)), "Ein Rand ohne Nachbarn zaehlt nicht")
	var schritte := g.gleiche_an(8.0, PackedInt32Array([0]))
	_pruefe(schritte.size() == 1 and schritte[0].karte == 1 and schritte[0].bereich.size.y < 30, "Nur das Stueck daneben zieht nach (%s)" % str(schritte.map(func(s: Dictionary) -> Rect2i: return s.bereich)))
	_pruefe(g.offene() == 0 and karten[1].hoehen[10 * 129] == b[10 * 129], "Weiter oben bleibt die Grenze stehen")
	# Ohne die Option zaehlt nur, was vorher schon gepasst hat und wo auf beiden Seiten gemalt wurde.
	var davor: Array[TerrainDaten] = []
	for d in karten:
		davor.append(d.duplicate(true))
	karten[0].hoehen[64 * 129 + 128] += 0.3
	karten[1].hoehen[64 * 129] += 0.1
	karten[2].hoehen[60] += 1.0
	g.gleiche_an(8.0, PackedInt32Array([0, 1]), davor)
	_pruefe(is_equal_approx(karten[0].hoehen[64 * 129 + 128], karten[1].hoehen[64 * 129]) and g.offene() == 1, "Ein Strich ueber die Grenze reisst keine Luecke, anderes bleibt")


func _pruefe_wasser() -> void:
	print("Wasser und Hoehenversatz")
	var a := TerrainDaten.neu(64)
	var b := TerrainDaten.neu(64)
	var p := Pinsel.new()
	p.werkzeug = W.FLUSS
	p.radius = 2.5
	p.beginne(a, Vector2(0, 0))
	p.linie(PackedVector2Array([Vector2(0, 0), Vector2(20, 2), Vector2(32, 2)]))
	p.beende()
	var g := Grenzen.new([a, b] as Array[TerrainDaten], [Vector3.ZERO, Vector3(64, 3, 0)] as Array[Vector3])
	g.gleiche_an(10.0, PackedInt32Array([0]))
	_pruefe(g.offene() == 0, "Fluss und Hoehen passen, obwohl die Nachbarkarte 3 m hoeher liegt")
	_pruefe(b.wasser_bei(Vector2(-31.5, 2)) > TerrainDaten.KEIN_WASSER and b.stroemung_bei(Vector2(-31.5, 2)).x > 0.2, "Er fliesst nebenan weiter")
	_pruefe(b.wasser_bei(Vector2(-31.5, 20)) == TerrainDaten.KEIN_WASSER and b.wasser_bei(Vector2(0, 2)) == TerrainDaten.KEIN_WASSER, "Aber nur dort")
	var knapp := Vector2(32, 2)
	_pruefe(absf(a.wasser_bei(knapp) - b.wasser_bei(Vector2(-32, 2)) - 3.0) < 0.001, "Der Spiegel ist gleich hoch")


func _pruefe_versatz() -> void:
	print("Versetzte und verschieden grosse Karten")
	var karten: Array[TerrainDaten] = [TerrainDaten.neu(128), TerrainDaten.neu(64)]
	karten[1].hoehen.fill(2.0)
	var g := Grenzen.new(karten, [Vector3.ZERO, Vector3(96, 0, 10)] as Array[Vector3])
	g.gleiche_an(8.0, PackedInt32Array([1]))
	var d := karten[0]
	_pruefe(g.offene() == 0 and is_equal_approx(d.hoehen[d._randpunkt(S.OST, 150, 0)], 2.0), "Die kleine Karte passt an die grosse")
	var rand := range(257).map(func(i: int) -> float: return d.hoehen[d._randpunkt(S.OST, i, 0)])
	var sprung: float = range(256).map(func(i: int) -> float: return absf(rand[i + 1] - rand[i])).max()
	_pruefe(sprung < 0.5 and rand[0] == 0.0 and rand[256] == 0.0, "Daneben laeuft der Rand weich aus (%.2f m je Punkt)" % sprung)


func _pruefe_nachbarn() -> void:
	print("Zusammenhaengende Karten finden")
	var szene := Node3D.new()
	root.add_child(szene)
	var welten: Array[TerrainWelt] = []
	for ort: Vector3 in [Vector3.ZERO, Vector3(64, 0, 0), Vector3(128, 0, 0), Vector3(0, 0, 64), Vector3(300, 0, 0), Vector3(-64, 0, 0)]:
		var t := TerrainWelt.new()
		t.daten = TerrainDaten.neu(64)
		t.position = ort
		t.add_to_group(&"terrain_welt_editor") # Im Editor geschieht das von selbst.
		szene.add_child(t)
		t.owner = szene
		welten.append(t)
	var alle := welten[0].zusammenhang()
	_pruefe(alle.size() == 5 and not alle.has(welten[4]), "Alle, die sich beruehren, aber keine entfernte")
	_pruefe(alle[4] == welten[2] and welten[0].zusammenhang(4).size() == 4, "Die naechsten zuerst, auf Wunsch begrenzt")
	welten[1].daten = welten[0].daten
	_pruefe(welten[0].zusammenhang().size() == 3, "Eine Karte zaehlt nur einmal, auch wenn zwei Nodes sie zeigen")
	szene.free()
