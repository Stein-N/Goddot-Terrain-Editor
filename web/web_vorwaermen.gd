extends RefCounted
## Der Browser uebersetzt jeden Shader erst, wenn er ihn zum ersten Mal braucht, und haelt dafuer alles an. Auf dem iPad
## steht das Bild sonst beim ersten See, Baum oder Wasserfall sekundenlang. Darum zeichnet der Editor hinter dem Startbild
## einmal ein kleines Terrain, auf dem alles vorkommt.

const Pinsel := preload("res://addons/terrain_editor/terrain_pinsel.gd")
const Aufkleberbild := preload("web_aufkleber.gd")
const Katalog := preload("web_katalog.gd")
const W := Pinsel.Werkzeug
const BILDER := 3 ## So viele Bilder lang steht es da.

static var _behalten := [] ## Materialien, deren Shader Godot sonst mit dem Terrain wieder vergaesse.


## Zeichnet zusaetzlich "band", das Material der Linie, die man gerade zieht.
static func laufe(kamera: Camera3D, katalog: Katalog, band: Material) -> void:
	var t := TerrainWelt.new()
	t.nur_zeichnen = true
	t.merke_treffbar = true
	t.monster_spawnen = false
	t.gebiete_musik = false
	t.parallax = false
	t.aussehen = katalog.aussehen
	t.daten = _karte(katalog)
	kamera.get_parent().add_child(t)
	# Nah vor die Kamera, weiter weg blendet sich vieles aus.
	t.global_position = kamera.global_position - kamera.global_basis.z * 22.0 - Vector3(0, 3, 0)
	t._foliage.baue_alles()
	var bild := Aufkleberbild.new()
	bild.terrain = t
	t.add_child(bild)
	bild.baue_neu()
	if katalog.formen:
		t.zeige_form(Vector2.ZERO, 4.0, ImageTexture.create_from_image(katalog.formen.values()[0]), 0.0, 1.0)
	for kind in t._faelle.get_children():
		if kind is GPUParticles3D:
			_behalten.append(kind.process_material)
		elif kind is AudioStreamPlayer3D:
			kind.queue_free()
	# Der Boden hat je nach benutzten Texturen einen anderen Shader.
	var eigene: bool = katalog.aussehen != null and katalog.aussehen.boeden().size() > TerrainAussehen.FEST
	var weitere: Array[Material] = [band]
	for art: Array in [[8, true]] + ([[12, false], [12, true]] if eigene else []):
		var boden := ShaderMaterial.new()
		boden.shader = TerrainWelt._hole_shader(art[0], art[1])
		weitere.append(boden)
	for material in weitere:
		var m := MeshInstance3D.new()
		m.mesh = t._kacheln[1].mesh
		m.material_override = material
		m.position.y = -4.0
		t.add_child(m)
	for i in BILDER:
		await kamera.get_tree().process_frame
	t.queue_free()


## Ein Absatz, ueber den ein Fluss faellt, daneben ein See, Gras, Bewuchs, Aufkleber und jedes Objekt einmal.
static func _karte(katalog: Katalog) -> TerrainDaten:
	var d := TerrainDaten.neu(64)
	var n := d.punkte()
	for i in d.hoehen.size():
		d.hoehen[i] = 3.0 if i % n < n / 2 else 0.0
	var p := Pinsel.new()
	p.radius = 2.0
	p.werkzeug = W.FLUSS
	p.beginne(d, Vector2(-14, -6))
	p.linie(PackedVector2Array([Vector2(-14, -6), Vector2(14, -6)]))
	p.beende()
	for art: Array in [[W.SEE, Vector2(12, 4)], [W.GRAS, Vector2(4, 4)]]:
		p.werkzeug = art[0]
		p.radius = 4.0
		p.staerke = 1.0
		p.beginne(d, art[1])
		p.tupfe(art[1], 0.5)
		p.beende()
	for typ in katalog.foliage:
		var feld := PackedByteArray()
		feld.resize(n * n)
		for z in range(n / 2 - 4, n / 2 + 4):
			for x in range(n / 2 - 4, n / 2 + 4):
				feld[z * n + x] = 255
		d.foliage_typen.append(typ)
		d.foliage.append(feld)
	for k in katalog.objekte.size():
		var typ := katalog.objekte[k]
		var ort := Vector2(k % 6 * 3.0 - 8.0, k / 6 * 3.0)
		var liste := PackedFloat32Array([ort.x, ort.y, 0.0, 1.0, 1.0, 0.0])
		if typ.art == TerrainObjektTyp.Art.KETTE: # Ein gerades Glied und zwei im Bogen, sie werden verschieden gezeichnet.
			var knick := Vector2.from_angle(0.4)
			var b := ort + Vector2(0.5, 1.5) + knick * 0.5
			liste.append_array(PackedFloat32Array([ort.x, ort.y + 1.5, 0.0, 1.0, 1.0, 0.0, b.x, b.y, 0.4, 1.0, 1.0, 0.0]))
		d.typen.append(typ)
		d.objekte.append(liste)
	for typ in katalog.aufkleber.slice(0, 1):
		var werte := PackedFloat32Array([-3.0, 0.0, 3.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0])
		werte.resize(TerrainDaten.AUFKLEBER_SCHRITT)
		d.aufkleber_typen.append(typ)
		d.aufkleber.append(werte)
	return d
