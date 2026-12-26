extends "res://tests/test_terrain.gd"
## Prueft Bilder als Pinselform, den Stempel, den Neigungsfilter und was die Vorschau dafuer braucht.
## Aufruf: godot --headless --path . --script res://tests/test_formen.gd

const Pinselform := preload("res://addons/terrain_editor/terrain_pinselform.gd")


func _laufe() -> void:
	_pruefe_bilder()
	_pruefe_aufbereitung()
	_pruefe_stempel()
	_pruefe_drehung()
	_pruefe_neigung()
	_pruefe_kleinen_pinsel()
	_pruefe_anzeige()
	_miss_tempo()
	print("%d von %d Pruefungen bestanden" % [_anzahl - _fehler, _anzahl])
	quit(1 if _fehler else 0)


func _werte(form: Image) -> PackedFloat32Array:
	var b := form.duplicate() as Image
	b.convert(Image.FORMAT_RF)
	return b.get_data().to_float32_array()


## Links hell, rechts schwarz. Daran laesst sich die Drehung ablesen.
func _halbe_form() -> Image:
	var b := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	b.fill(Color.BLACK)
	b.fill_rect(Rect2i(0, 0, 32, 64), Color.WHITE)
	return Pinselform.aus_bild(b)


func _pruefe_bilder() -> void:
	print("Mitgelieferte Formen")
	var gut := 0
	for name_: String in Pinselform.MITGELIEFERT:
		var form := load(Pinselform.ORDNER + name_ + ".res") as Image
		if form == null or form.get_size() != Vector2i.ONE * Pinselform.KANTE:
			continue
		var w := _werte(form)
		var rand := 0.0
		for i in w.size():
			if Vector2(i % 128 - 63.5, i / 128 - 63.5).length() >= 63.5:
				rand = maxf(rand, w[i])
		if rand < 0.001 and absf(Array(w).max() - 1.0) < 0.01 and Array(w).min() >= 0.0:
			gut += 1
	_pruefe(gut == Pinselform.MITGELIEFERT.size(), "%d von %d laden, reichen bis 1 und enden am Rand bei 0" % [gut, Pinselform.MITGELIEFERT.size()])
	_pruefe(FileAccess.file_exists(Pinselform.ORDNER + "LICENSE"), "Lizenz liegt bei")


func _pruefe_aufbereitung() -> void:
	print("Eigene Bilder")
	_pruefe(Pinselform.aus_bild(null) == null and Pinselform.aus_bild(Image.new()) == null, "Kein Bild, keine Form")
	var b := Image.create_empty(16, 16, false, Image.FORMAT_RGB8)
	b.fill(Color.GRAY)
	_pruefe(Pinselform.aus_bild(b) == null, "Einfarbiges Bild wird abgelehnt")
	b = Image.create_empty(200, 100, false, Image.FORMAT_RGB8)
	b.fill(Color.GRAY)
	_pruefe(Pinselform.aus_bild(b) == null, "Auch ein breites")
	b = Image.create_empty(300, 100, true, Image.FORMAT_RGBA8)
	b.fill(Color.BLACK)
	b.fill_rect(Rect2i(140, 40, 20, 20), Color(0.5, 0.5, 0.5))
	var form := Pinselform.aus_bild(b)
	_pruefe(form != null and form.get_size() == Vector2i(128, 128) and absf(_werte(form)[64 * 128 + 64] - 1.0) < 0.01, "Breites, dunkles Bild wird quadratisch und auf 1 gestreckt")
	b = Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	b.fill(Color(1, 1, 1, 0))
	b.fill_rect(Rect2i(24, 24, 16, 16), Color.WHITE)
	var w := _werte(Pinselform.aus_bild(b))
	_pruefe(w[64 * 128 + 64] > 0.99 and w[64 * 128 + 20] < 0.01, "Durchsichtiges zaehlt nicht")
	b.generate_mipmaps()
	b.compress(Image.COMPRESS_S3TC)
	_pruefe(not b.is_compressed() or Pinselform.aus_bild(b) != null, "Auch komprimierte Bilder gehen")
	var klein := Pinselform.fuer_radius(form, 3.0)
	_pruefe(klein.get_width() == 13 and form.get_width() == 128, "Kleiner Pinsel bekommt ein kleines Bild, das Original bleibt")
	_pruefe(Pinselform.lies(PackedFloat32Array([0, 1, 0, 1]), 2, 0.0, 0.3) == 0.5 and Pinselform.lies(PackedFloat32Array([1, 1, 1, 1]), 2, 1.01, 0.0) == 0.0, "Dazwischen wird gemittelt, ausserhalb ist 0")


func _pruefe_stempel() -> void:
	print("Stempel")
	var p := _pinsel(W.HOEHER, 15.0)
	p.form = load(Pinselform.ORDNER + "berg_1.res")
	p.stempel_hoehe = 12.0
	p.staerke = 0.1
	_pruefe(p.stempelt(), "Form mit Hoehe ist ein Stempel")
	var d := TerrainDaten.neu(64)
	var strich := _male(p, d, [Vector2.ZERO])
	var hoch: float = Array(d.hoehen).max()
	_pruefe(hoch > 10.5 and hoch <= 12.001 and Array(d.hoehen).min() == 0.0, "Ein Klick wird %.1f von 12 m hoch, egal wie stark" % hoch)
	var rand := 0.0
	for x in d.punkte():
		for z in d.punkte():
			var ort := Vector2(x, z) * 0.5 - Vector2.ONE * 32.0
			if ort.length() >= 14.9:
				rand = maxf(rand, absf(d.hoehen[z * d.punkte() + x]))
	_pruefe(rand < 0.05, "Am Rand keine Stufe (%.3f m)" % rand)
	d.schreibe(strich.vorher)
	_pruefe(Array(d.hoehen).max() == 0.0, "Rueckgaengig")
	p.umkehren = true
	_male(p, d, [Vector2.ZERO])
	_pruefe(absf(Array(d.hoehen).min() + hoch) < 0.001, "Umschalt drueckt sie genauso tief hinein")
	d = TerrainDaten.neu(64)
	p.umkehren = false
	p.begrenzt = true
	_male(p, d, [Vector2.ZERO])
	_pruefe(Array(d.hoehen).max() == 0.0, "Nur Senken fuellen gilt auch fuer Formen")
	p.begrenzt = false
	p.stempel_hoehe = 0.0
	p.staerke = 1.0
	_pruefe(not p.stempelt(), "Ohne Hoehe waechst die Form")
	_male(p, d, [Vector2.ZERO])
	var einmal: float = Array(d.hoehen).max()
	_male(p, d, [Vector2.ZERO, Vector2.ZERO])
	_pruefe(einmal > 0.0 and absf(Array(d.hoehen).max() - einmal * 3.0) < 0.001, "Und zwar mit jedem Abdruck weiter")
	d = TerrainDaten.neu(64)
	p.werkzeug = W.GLAETTEN
	p.stempel_hoehe = 5.0
	_pruefe(not p.stempelt(), "Andere Werkzeuge stempeln nie")


func _pruefe_drehung() -> void:
	print("Drehung")
	var p := _pinsel(W.HOEHER, 10.0)
	p.form = _halbe_form()
	p.stempel_hoehe = 4.0
	var hoehen: Array[String] = []
	for grad: float in [0.0, 90.0, 180.0, 270.0]:
		p.form_drehung = deg_to_rad(grad)
		var d := TerrainDaten.neu(64)
		_male(p, d, [Vector2.ZERO])
		var hoch := ""
		for seite: Array in [["links", Vector2(-4, 0)], ["rechts", Vector2(4, 0)], ["hinten", Vector2(0, -4)], ["vorn", Vector2(0, 4)]]:
			if d.hoehe_bei(seite[1]) > 3.0:
				hoch += seite[0]
		hoehen.append(hoch)
	_pruefe(hoehen == (["links", "vorn", "rechts", "hinten"] as Array[String]), "Vierteldrehungen: %s" % [hoehen])


func _pruefe_neigung() -> void:
	print("Neigungsfilter")
	# Links eben, rechts ein Hang mit 45 Grad.
	var d := TerrainDaten.neu(64)
	for z in d.punkte():
		for x in d.punkte():
			d.hoehen[z * d.punkte() + x] = maxf(0.0, x * 0.5 - 32.0)
	_pruefe(d.neigung_bei(Vector2(-10, 0)) < 0.01 and absf(d.neigung_bei(Vector2(10, 0)) - 45.0) < 0.1, "Neigung wird in Grad gemessen")
	var eben := (64 * d.punkte() + 64 - 8) * 4
	var steil := (64 * d.punkte() + 64 + 8) * 4
	for flach: bool in [true, false]:
		for w: int in [W.BODEN, W.TOENUNG]:
			var k := TerrainDaten.neu(64)
			k.hoehen = d.hoehen.duplicate()
			var p := _pinsel(w, 8.0)
			p.staerke = 1.0
			p.boden = 1
			p.neigung_von = 0.0 if flach else 30.0
			p.neigung_bis = 30.0 if flach else 90.0
			_male(p, k, [Vector2.ZERO])
			var feld := k.boden_a if w == W.BODEN else k.toenung
			var stelle := 0 if w == W.BODEN else 3
			var hier := feld[(eben if flach else steil) + stelle]
			var dort := feld[(steil if flach else eben) + stelle]
			_pruefe(hier > 200 and dort == 0, "%s nur auf %s (%d und %d)" % ["Bemalen" if w == W.BODEN else "Toenung", "flachem Boden" if flach else "dem Hang", hier, dort])
	var p := _pinsel(W.HOEHER, 8.0)
	p.neigung_von = 80.0
	var vorher := d.hoehe_bei(Vector2.ZERO)
	_male(p, d, [Vector2.ZERO])
	_pruefe(d.hoehe_bei(Vector2.ZERO) > vorher, "Andere Werkzeuge kuemmert der Filter nicht")


## Zwischen den Rasterpunkten liegen 50 cm. Ein Pinsel von 10 cm muss ueberall etwas bewirken, auch mitten in einer Zelle.
func _pruefe_kleinen_pinsel() -> void:
	print("Kleiner Pinsel")
	var W := Pinsel.Werkzeug
	var namen := { W.HOEHER: "Hoeher", W.EBNEN: "Ebnen", W.PLATEAU: "Plateau", W.BODEN: "Bemalen", W.GRAS: "Hohes Gras", W.TOENUNG: "Toenung" }
	for w: int in namen:
		var gut := 0
		var orte := [Vector2(3.25, 4.25), Vector2(3.1, 4.4), Vector2(3.0, 4.0), Vector2(-7.74, 1.26)]
		for ort: Vector2 in orte:
			var d := TerrainDaten.neu(64)
			var p := Pinsel.new()
			p.werkzeug = w
			p.radius = 0.05
			p.staerke = 1.0
			p.feste_hoehe = 3.0
			p.beginne(d, ort)
			p.tupfe(ort, 0.1)
			var strich := p.beende()
			if strich and strich.vorher != strich.nachher:
				gut += 1
		_pruefe(gut == orte.size(), "%s mit 10 cm wirkt an %d von %d Stellen" % [namen[w], gut, orte.size()])
	var d := TerrainDaten.neu(64)
	var p := Pinsel.new()
	p.werkzeug = W.HOEHER
	p.radius = 0.05
	p.beginne(d, Vector2(3.2, 4.2))
	p.tupfe(Vector2(3.2, 4.2), 0.1)
	p.beende()
	var punkte := 0
	for h in d.hoehen:
		punkte += int(h > 0.0)
	_pruefe(punkte == 1, "Er hebt genau einen Rasterpunkt an (%d)" % punkte)


func _pruefe_anzeige() -> void:
	print("Anzeige im Editor")
	var t := TerrainWelt.new()
	t.daten = TerrainDaten.neu(64)
	root.add_child(t)
	var form := ImageTexture.create_from_image(Pinselform.fuer_radius(load(Pinselform.ORDNER + "berg_1.res"), 10.0))
	t.zeige_form(Vector2(3, 4), 10.0, form, 0.0, 5.0)
	_pruefe(t._formvorschau.visible and t._formvorschau.owner == null and not t._formvorschau in t.get_children(), "Vorschau erscheint und landet nicht in der Szene")
	t.zeige_form(Vector2.ZERO, 0.0, null)
	_pruefe(not t._formvorschau.visible, "Und verschwindet wieder")
	t.zeige_hoehenlinien(2.0)
	_pruefe(t._material.get_shader_parameter(&"hoehenlinien") == 2.0, "Hoehenlinien kommen beim Shader an")
	t.free()


func _miss_tempo() -> void:
	print("Tempo")
	for groesse: float in [40.0, 100.0]:
		var d := TerrainDaten.neu(128)
		var p := _pinsel(W.HOEHER, groesse * 0.5)
		p.form = load(Pinselform.ORDNER + "berg_1.res")
		p.stempel_hoehe = 5.0
		p.beginne(d, Vector2.ZERO)
		var start := Time.get_ticks_usec()
		p.tupfe(Vector2.ZERO)
		print("  Abdruck %d m: %.1f ms" % [groesse, (Time.get_ticks_usec() - start) / 1000.0])
