@tool
extends PanelContainer
## Werkzeugleiste links neben der 3D-Ansicht. Haelt alle Einstellungen des Pinsels.

signal werkzeug_gewechselt
signal einstellung_geaendert
signal groesse_gewuenscht(meter: int)
signal raster_gewuenscht(meter: int)
signal hoehenlinien_gewuenscht(abstand: float)
signal kopie_gewuenscht
signal boden_gewuenscht(boden: int, was: StringName, wert: Variant)
signal eigener_boden_gewuenscht(typ: TerrainBodenTyp, boden: int) ## typ null entfernt den Boden.
signal zone_gewuenscht(zone: TerrainSpawnZone, was: StringName, wert: Variant)
signal zone_weg_gewuenscht(zone: Resource) ## Spawn-Zone oder Gebiet.
signal gebiet_gewuenscht(gebiet: TerrainGebiet, was: StringName, wert: Variant)
signal gebiet_gewaehlt
signal foliage_gewuenscht(typ: TerrainFoliageTyp, was: StringName, wert: Variant)
signal aufkleber_gewuenscht(typ: TerrainAufkleberTyp, was: StringName, wert: Variant)
signal linie_gewuenscht(einstellungen: Dictionary) ## Fuer die markierte Linie.
signal linie_weg_gewuenscht
signal anschluss_gewuenscht(seite: int, datei: String, uebergang: float) ## Ohne Datei zaehlt der Nachbar in der Szene.
signal neue_karte_gewuenscht(seite: int, uebergang: float)
signal grenzen_gewuenscht(uebergang: float) ## Alle zusammenhaengenden Karten aneinander anpassen.
signal modelle_gewuenscht(typ: TerrainObjektTyp, szenen: Array[PackedScene])

const Pinsel := preload("terrain_pinsel.gd")
const Pinselform := preload("terrain_pinselform.gd")
const Vorlage := preload("terrain_vorlage.gd")
const Aktualisierung := preload("aktualisierung.gd")
const W := Pinsel.Werkzeug
const EIGENE := TerrainObjektTyp.EIGENE
const MITGELIEFERT := TerrainObjektTyp.MITGELIEFERT

## Werkzeug -> [Name, Symbol, Erklaerung, Durchmesser in m, Staerke in %]. Durchmesser 0: kein Regler.
const INFO := {
	W.AUSWAHL: ["Auswählen", "auswahl", "Kein Pinsel. Du kannst wie gewohnt Dinge in der Szene anklicken und verschieben.", 0, 0],
	W.HOEHER: ["Höher", "hoeher", "Hebt den Boden an, solange du die Maustaste hältst.\nUmschalt: tiefer.\nStrg: glätten.", 8, 40],
	W.TIEFER: ["Tiefer", "tiefer", "Senkt den Boden ab, solange du die Maustaste hältst.\nUmschalt: höher.\nStrg: glätten.", 8, 40],
	W.GLAETTEN: ["Glätten", "glaetten", "Macht Hügel und Kanten weicher.", 8, 50],
	W.EBNEN: ["Ebnen", "ebnen", "Zieht alles auf die Höhe, an der du zu malen beginnst, oder auf eine feste Höhe. Gut für Bauplätze.\nStrg: glätten.", 8, 100],
	W.PLATEAU: ["Plateau", "plateau", "Hebt den Boden genau eine Stufe an, mit steiler Kante. Beim Loslassen wird sie geglättet.\nUmschalt: eine Stufe hinab.\nStrg: glätten.", 8, 0],
	W.RAMPE: ["Rampe", "rampe", "Von unten nach oben ziehen und loslassen. Verbindet zwei Höhen mit einer Schräge.", 4, 0],
	W.HANG: ["Abhang", "hang", "", 6, 50],
	W.BODEN: ["Bemalen", "boden", "Malt den gewählten Boden. Steile Hänge werden von selbst zu Fels.\nUmschalt: zurück zu Wiese.", 5, 100],
	W.STRASSE: ["Straße", "strasse", "Weg ziehen und loslassen.\nStrg: gerade Linie.\nStrg + Umschalt: in 45°-Schritten.", 3, 0],
	W.REIHE: ["Reihen", "reihe", "Setzt Hecken, Zäune, Mauern und Bäume. Linie oder Kurve ziehen und loslassen, ein Klick setzt ein einzelnes Objekt.\nStrg: gerade Linie.\nStrg + Umschalt: in 45°-Schritten.", 0, 0],
	W.GRAS: ["Hohes Gras", "gras", "Malt hohes Gras, das sich im Wind wiegt und der Figur ausweicht. Dein Spiel kann abfragen, ob jemand darin steht.\nUmschalt: entfernen.", 4, 0],
	W.RADIERER: ["Radierer", "radierer", "Entfernt Hecken, Bäume, Zäune, Foliage, Aufkleber, hohes Gras und die Sperre von Sprungkanten.", 4, 0],
	W.SEE: ["See", "see", "Malt Wasser und gräbt das Becken gleich mit. Im Wasser ansetzen vergrößert den See.\nUmschalt: zuschütten.\nStrg: Ufer glätten.", 10, 0],
	W.FLUSS: ["Fluss", "fluss", "Flusslauf ziehen und loslassen. Das Wasser fließt von selbst zum tieferen Ende. An steilen Abbrüchen entsteht ein Wasserfall.\nStrg: gerade Linie.", 5, 0],
	W.KANTE: ["Sprungkante", "kante", "Linie ziehen und loslassen. Die Pfeile zeigen, wohin man hinunterspringen kann. Hinauf geht es nicht.\nUmschalt beim Ansetzen: andere Richtung.\nStrg: gerade Linie.", 0, 0],
	W.FOLIAGE: ["Foliage", "foliage", "Malt dichten Bewuchs wie Blumenwiesen, kurzes Gras oder Farn. Mehrere anklicken mischt sie.\nUmschalt: gewählte entfernen.", 8, 60],
	W.MEER: ["Meer", "meer", "Malt Meer mit flachem Sandstrand. Alle Teile einer Karte stehen gleich hoch. Den Kartenrand übermalen, dann geht es dort offen weiter.\nUmschalt: zuschütten.\nStrg: Ufer glätten.", 30, 0],
	W.UFER: ["Ufer glätten", "ufer", "Rundet harte Ecken, Spitzen und Kerben am Ufer von Flüssen, Seen und Meer, zum Beispiel wo ein Fluss mündet. Ein großer Pinsel rundet weiter, noch einmal darüberfahren macht es weicher.", 8, 100],
	W.AUFKLEBER: ["Aufkleber", "aufkleber", "Klebt Moos, Risse, Laub, Spuren und eigene Bilder auf Boden, Felsen, Mauern und Modelle. Klicken setzt einen, Ziehen eine Spur.\nUmschalt: entfernen.", 1.2, 0],
	W.TOENUNG: ["Tönung", "toenung", "Färbt den Boden heller, dunkler oder bunt, sein Muster bleibt sichtbar.\nUmschalt: zurück zur normalen Farbe.", 8, 50],
	W.STREUEN: ["Streuen", "streuen", "Verteilt einzelne größere Dinge wie Steine und Büsche locker auf der Fläche. Mehrere auswählen mischt sie. Typen für Abhänge wachsen nur dort, wo es steil ist.\nUmschalt: gewählte entfernen.", 8, 50],
	W.ZONE: ["Spawn-Zone", "zone", "Male, wo Monster sichtbar umherlaufen. Im Spiel ist die Zone unsichtbar.\nUmschalt: entfernen.", 12, 0],
	W.GEBIET: ["Gebiet", "gebiet", "Markiert Städte, Routen und Stellen für Ereignisse. Dein Spiel erfährt, wenn die Figur hinein- oder hinausgeht, und auf Wunsch wechselt die Musik. Gebiete dürfen sich überlappen.\nUmschalt: gewähltes entfernen.", 16, 0],
	W.LINIE: ["Linie ändern", "linie", "Fluss, Straße oder Sprungkante anklicken und Punkte ziehen. Ein markierter Punkt bekommt Achsen: X und Z verschieben, Y hebt und senkt. Strg rastet ein.\nAuf die Linie ziehen setzt einen neuen Punkt. Entf: Punkt löschen, ohne Punkt die ganze Linie.", 0, 0],
	W.ANSCHLUSS: ["Anschließen", "anschluss", "Verbindet zwei Karten nahtlos. Höhen, Wege und Wasser werden am Rand angeglichen.", 0, 0],
}
const GRUPPEN := {
	"": [W.AUSWAHL, W.RADIERER, W.LINIE],
	"Gelände": [W.HOEHER, W.TIEFER, W.GLAETTEN, W.EBNEN, W.PLATEAU, W.RAMPE, W.HANG],
	"Boden": [W.BODEN, W.STRASSE],
	"Wasser": [W.FLUSS, W.SEE, W.MEER, W.UFER],
	"Pflanzen & Kanten": [W.REIHE, W.STREUEN, W.FOLIAGE, W.GRAS, W.KANTE],
	"Details": [W.AUFKLEBER, W.TOENUNG],
	"Welt": [W.GEBIET, W.ZONE, W.ANSCHLUSS],
}
## Form des Abhang-Pinsels -> [Name, Erklaerung]
const HANG := {
	Pinsel.Hang.VORSPRUNG: ["Vorsprung", "Zeichnet eine ebene Nase in den Hang, auf der man stehen kann. Sie bleibt auf der Höhe, an der du ansetzt.\nUmschalt: Nische in den Hang graben.\nStrg: glätten."],
	Pinsel.Hang.AUSBEULEN: ["Ausbeulen", "Schiebt den Hang nach außen, solange du die Maustaste hältst. Fuß und Oberkante bleiben gleich hoch.\nUmschalt: eindrücken.\nStrg: glätten."],
	Pinsel.Hang.STEILER: ["Steiler", "Macht aus einem sanften Hang eine steile Wand, solange du die Maustaste hältst. Setz in der Mitte des Hangs an.\nUmschalt: weicher.\nStrg: glätten."],
	Pinsel.Hang.ZERKLUEFTEN: ["Zerklüften", "Gibt glatten Wänden Rippen und Rinnen. Ebener Boden bleibt, wie er ist.\nUmschalt: weicher.\nStrg: glätten."],
	Pinsel.Hang.TEXTUR: ["Textur", "Malt, aus welchem Fels ein Abhang besteht. Zu sehen ist das, wo es steil ist oder wo du Fels gemalt hast.\nUmschalt: zurück zum Standard."],
}
const ZONEN := "res://terrain_objekte/zonen"
const ZONEN_FARBEN: Array[Color] = [Color(0.95, 0.35, 0.55), Color(0.35, 0.65, 1.0), Color(1.0, 0.75, 0.2), Color(0.6, 0.4, 0.95), Color(0.2, 0.85, 0.75), Color(1.0, 0.5, 0.2)]
## Art -> [Name, erste Farbe, weitere Farben]
const GEBIET_ARTEN := {
	TerrainGebiet.Art.STADT: ["Stadt", Color(1.0, 0.72, 0.2), Color(0.95, 0.5, 0.25), Color(0.95, 0.85, 0.35)],
	TerrainGebiet.Art.ROUTE: ["Route", Color(0.3, 0.65, 1.0), Color(0.25, 0.85, 0.8), Color(0.5, 0.5, 1.0)],
	TerrainGebiet.Art.EREIGNIS: ["Ereignis", Color(1.0, 0.35, 0.45), Color(0.85, 0.35, 0.95), Color(1.0, 0.45, 0.75)],
	TerrainGebiet.Art.SONSTIGES: ["Sonstiges", Color(0.8, 0.8, 0.85), Color(0.6, 0.65, 0.7), Color(0.9, 0.85, 0.75)],
}
const SEITEN: Array[String] = ["Norden (−Z)", "Osten (+X)", "Süden (+Z)", "Westen (−X)"]
const TOENE := { "Hell": Color(0.80, 0.84, 0.62), "Dunkel": Color(0.13, 0.20, 0.10), "Trocken": Color(0.72, 0.62, 0.30), "Herbst": Color(0.70, 0.40, 0.16), "Moos": Color(0.28, 0.42, 0.14), "Schnee": Color(0.93, 0.96, 1.0) }
const HOEHENLINIEN: Array[float] = [0.0, 0.5, 1.0, 2.0, 5.0]
const BELAEGE := { 1: "Feldweg", 5: "Pflaster", 6: "Asphalt", 7: "Kies", 2: "Sand" }

var werkzeug := W.HOEHER
var groessen := {} ## Jedes Werkzeug merkt sich Durchmesser und Staerke.
var staerken := {}
var boden := 1
var belag := 1
var stufe := 2.0
var begrenzt := false
var hoehe_fest := false ## Ebnen zieht auf "feste_hoehe" statt auf die Hoehe des ersten Klicks.
var feste_hoehe := 0.0
var nimmt_hoehe := false ## Der naechste Klick ins Gelaende liest die Hoehe ab, statt zu malen.
var hoehenform := "" ## Schluessel aus Pinselform.MITGELIEFERT oder Pfad eines eigenen Bildes. Leer: runder oder eckiger Pinsel.
var hoehenform_bild: Image
var stempelt := true ## Ein Klick setzt die Form genau einmal, sonst waechst sie, solange gedrueckt ist.
var stempel_hoehe := 6.0
var form_drehung := 0.0 ## In Grad.
var form_wuerfelt := false ## Dreht die Form nach jedem Strich zufaellig.
var _eigene_formen := {} ## Pfad -> aufbereitetes Bild.
var _regler_drehung: HSlider
var nur_neigung := false
var neigung_von := 0.0 ## In Grad.
var neigung_bis := 30.0
var hoehenlinien := 0.0
var hang := Pinsel.Hang.VORSPRUNG
var hang_textur := 0
var unruhe := 40.0 ## In Prozent.
var hang_uebergang := 2.0
var eckig := false
var zonen_radieren := false
var linie: TerrainLinie ## Die markierte Linie beim Werkzeug "Linie aendern".
var linien_zahl := 0
var _linie_neu := {} ## Geaenderte Einstellungen, die noch nicht angewendet sind.
var _linie_uhr: Timer
var strasse_ebnen := true
var auch_boden := false
## Tiefe je Wasserart: Modus, fester Wert, Bereich und Schwankung in Prozent.
var tiefen := {
	W.FLUSS: { modus = 0, tiefe = 1.5, von = 1.0, bis = 3.0, schwankung = 25.0, begehbar = true, stroemung = 1.0 },
	W.SEE: { modus = 0, tiefe = 3.0, von = 1.0, bis = 8.0, schwankung = 25.0, begehbar = true },
	W.MEER: { modus = 2, tiefe = 12.0, von = 4.0, bis = 20.0, schwankung = 25.0, begehbar = true },
}
var sandufer := true
var foliage_gewaehlt: Array[TerrainFoliageTyp] = []
var foliage_aktiv: TerrainFoliageTyp ## Dessen Einstellungen die Leiste zeigt.
var kanten_hoehe := 0.8
var typ: TerrainObjektTyp
var abstand := 3.0
var reihen := 1

var streu_typen: Array[TerrainObjektTyp] = []
var nur_passend := true
var zone: TerrainSpawnZone
var seite := 0
var uebergang := 10.0
var haelt_grenzen := false ## Nach jedem Strich am Rand ziehen die Nachbarkarten nach.

var toenfarbe: Color = TOENE.Trocken
var form_bild: Image
var form_name := ""
var aufkleber_typ: TerrainAufkleberTyp
var streuung := 0.0
var _aufkleber_typen: Array[TerrainAufkleberTyp] = []
var _zonen: Array[TerrainSpawnZone] = []
var gebiet: TerrainGebiet
var _gebiete: Array[TerrainGebiet] = []
var geloescht: Array[Resource] = [] ## Aus der Liste entfernt, die Datei wartet noch aufs Speichern der Szene.
var _foliage_typen: Array[TerrainFoliageTyp] = []
var _tiefen_hinweis: Label
var _knoepfe := {}
var _hilfe: Label
var _titel: Label
var _optionen: VBoxContainer
var _baut_um := false ## Halb getippte Zahlen gelten beim Umbau der Optionen nicht mehr.
var _regler_groesse: HSlider
var _typen_liste: ItemList
var _typen: Array[TerrainObjektTyp] = []
var _dialog: EditorFileDialog
var _nach_wahl: Callable ## Bekommt die im Dialog gewaehlten Dateien.
var _terrain: TerrainWelt
var _karte: OptionButton
var _raster: OptionButton
var _kopie: Button
var _update: Aktualisierung


func _init() -> void:
	for w: int in INFO:
		groessen[w] = float(INFO[w][3])
		staerken[w] = float(INFO[w][4])


func _ready() -> void:
	var skala := EditorInterface.get_editor_scale()
	custom_minimum_size.x = 236 * skala
	var rollen := ScrollContainer.new()
	rollen.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(rollen)
	var spalte := VBoxContainer.new()
	spalte.size_flags_horizontal = SIZE_EXPAND_FILL
	rollen.add_child(spalte)

	var gruppe := ButtonGroup.new()
	for name_: String in GRUPPEN:
		if name_:
			spalte.add_child(_ueberschrift(name_))
		var raster := GridContainer.new()
		raster.columns = 2
		spalte.add_child(raster)
		for w: int in GRUPPEN[name_]:
			var k := Button.new()
			k.text = INFO[w][0]
			k.icon = _symbol(INFO[w][1])
			k.add_theme_constant_override(&"icon_max_width", int(20 * skala))
			k.alignment = HORIZONTAL_ALIGNMENT_LEFT
			k.custom_minimum_size = Vector2(0, 34) * skala
			k.size_flags_horizontal = SIZE_EXPAND_FILL
			k.toggle_mode = true
			k.button_group = gruppe
			k.tooltip_text = INFO[w][2] if INFO[w][2] else "Vorsprünge in einen Abhang zeichnen, ihn ausbeulen, steiler machen, zerklüften oder seine Textur ändern."
			k.button_pressed = w == werkzeug
			k.pressed.connect(waehle.bind(w))
			_markiere_auswahl(k)
			raster.add_child(k)
			_knoepfe[w] = k

	spalte.add_child(HSeparator.new())
	_titel = _ueberschrift("")
	spalte.add_child(_titel)
	_hilfe = Label.new()
	_hilfe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hilfe.modulate.a = 0.75
	spalte.add_child(_hilfe)
	_optionen = VBoxContainer.new()
	spalte.add_child(_optionen)

	spalte.add_child(HSeparator.new())
	_karte = OptionButton.new()
	for g in TerrainDaten.GROESSEN:
		_karte.add_item("%d × %d m" % [g, g], g)
	_karte.item_selected.connect(func(i: int) -> void: groesse_gewuenscht.emit(_karte.get_item_id(i)))
	_karte.tooltip_text = "Beim Verkleinern fällt der Rand weg. Rückgängig holt ihn zurück."
	spalte.add_child(_zeile("Karte", _karte))
	_raster = OptionButton.new()
	for g in TerrainWelt.RASTER:
		_raster.add_item("%d × %d m" % [g, g], g)
	_raster.item_selected.connect(func(i: int) -> void: raster_gewuenscht.emit(_raster.get_item_id(i)))
	_raster.tooltip_text = "Aus so großen Stücken ist das Terrain gebaut. Kleinere lassen sich im Spiel genauer ausblenden, brauchen aber mehr Zeichenaufrufe.\nDie Karte selbst ändert sich nicht."
	spalte.add_child(_zeile("Raster", _raster))
	var linien := OptionButton.new()
	for a in HOEHENLINIEN:
		linien.add_item("alle %s m" % String.num(a).trim_suffix(".0").replace(".", ",") if a > 0.0 else "aus")
	linien.item_selected.connect(func(i: int) -> void:
		hoehenlinien = HOEHENLINIEN[i]
		hoehenlinien_gewuenscht.emit(hoehenlinien))
	linien.tooltip_text = "Zeichnet Linien gleicher Höhe auf den Boden, jede fünfte kräftiger. Nur im Editor zu sehen, im Spiel nicht."
	spalte.add_child(_zeile("Höhenlinien", linien))
	_kopie = Button.new()
	_kopie.text = "Eigene Kopie anlegen"
	_kopie.tooltip_text = "Diese Karte wird auch in einer anderen Szene benutzt. Die Kopie trennt beide."
	_kopie.pressed.connect(kopie_gewuenscht.emit)
	spalte.add_child(_kopie)

	_update = Aktualisierung.new()
	add_child(_update)
	var suchen := Button.new()
	suchen.flat = true
	suchen.text = _update.knopf_text()
	suchen.tooltip_text = "Fragt bei GitHub nach einer neuen Version. Das passiert nur, wenn du hier klickst."
	suchen.pressed.connect(_update.starte)
	_update.zustand.connect(func(text: String, beschaeftigt: bool) -> void:
		suchen.text = text
		suchen.disabled = beschaeftigt)
	spalte.add_child(suchen)

	_dialog = EditorFileDialog.new()
	_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_dialog.files_selected.connect(func(pfade: PackedStringArray) -> void: _nach_wahl.call(pfade))
	_dialog.file_selected.connect(func(pfad: String) -> void: _nach_wahl.call(PackedStringArray([pfad])))
	add_child(_dialog)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(lade_typen.bind(true))
	lade_typen()
	_zeige_optionen()


func zeige_terrain(terrain: TerrainWelt) -> void:
	if is_instance_valid(_terrain) and _terrain.raster_geaendert.is_connected(_zeige_raster):
		_terrain.raster_geaendert.disconnect(_zeige_raster)
	_terrain = terrain
	_terrain.raster_geaendert.connect(_zeige_raster)
	_karte.select(_karte.get_item_index(terrain.daten.groesse))
	_zeige_raster()
	_kopie.visible = terrain.ist_geteilt()
	_zeige_optionen()


## Auch der Inspektor und Rueckgaengig koennen die Rastergroesse aendern.
func _zeige_raster() -> void:
	_raster.select(_raster.get_item_index(_terrain.raster_groesse))


## Baut die Optionen neu auf, sobald der gerade gedrueckte Knopf fertig ist.
func zeige_spaeter() -> void:
	_zeige_optionen.call_deferred()


func waehle(w: int) -> void:
	werkzeug = w as Pinsel.Werkzeug
	nimmt_hoehe = false
	(_knoepfe[w] as Button).button_pressed = true
	_zeige_optionen()
	werkzeug_gewechselt.emit()


func aendere_groesse(richtung: int) -> void:
	if groessen[werkzeug] > 0.0 and _regler_groesse:
		var g: float = groessen[werkzeug]
		_regler_groesse.value = g + richtung * (maxf(0.05, snappedf(g * 0.12, 0.05)) if werkzeug == W.AUFKLEBER else maxf(0.5, snappedf(g * 0.12, 0.5)))


func radius() -> float:
	return groessen[werkzeug] * 0.5 if groessen[werkzeug] > 0.0 else 0.5


## Uebertraegt alle Einstellungen auf den Pinsel. Mit "glaetten" glaettet er, in Groesse und Form des gewaehlten Werkzeugs.
func stelle_ein(p: Pinsel, terrain: TerrainWelt, glaetten := false) -> void:
	p.werkzeug = (W.UFER if werkzeug in [W.SEE, W.MEER] else W.GLAETTEN) if glaetten else werkzeug
	p.radius = radius()
	p.staerke = staerken[p.werkzeug] / 100.0
	p.eckig = eckig and hat_ecken()
	p.boden = belag if werkzeug == W.STRASSE else boden
	p.stufe = stufe
	p.begrenzt = begrenzt
	p.form = hoehenform_bild if hat_form() else null
	p.form_drehung = deg_to_rad(form_drehung)
	p.stempel_hoehe = stempel_hoehe if stempelt else 0.0
	var bereich := neigungsbereich()
	p.neigung_von = bereich.x
	p.neigung_bis = bereich.y
	p.feste_hoehe = feste_hoehe if hoehe_fest else NAN
	p.hang = hang
	p.hang_textur = hang_textur
	p.unruhe = unruhe / 100.0
	p.hang_uebergang = hang_uebergang
	p.strasse_ebnen = strasse_ebnen
	p.auch_boden = auch_boden
	if tiefen.has(werkzeug):
		var t: Dictionary = tiefen[werkzeug]
		p.tiefe_modus = t.modus
		p.tiefe = t.tiefe
		p.tiefe_von = t.von
		p.tiefe_bis = t.bis
		p.schwankung = t.schwankung / 100.0
		p.ufer_begehbar = t.begehbar
		p.stroemung = t.get("stroemung", 1.0)
	p.foliage_typen = foliage_gewaehlt
	p.toenfarbe = toenfarbe
	p.form_bild = form_bild
	p.aufkleber_typ = aufkleber_typ
	p.streuung = streuung
	p.sandufer = sandufer
	p.kanten_hoehe = kanten_hoehe
	p.streu_typen = streu_typen
	p.nur_passend = nur_passend
	p.zone = zone
	p.gebiet = gebiet
	p.typ = typ
	p.reihen = reihen
	if typ:
		p.abstand = terrain.laenge_von(typ) if typ.art == TerrainObjektTyp.Art.KETTE else abstand


func radiert() -> bool:
	return werkzeug in [W.ZONE, W.GEBIET] and zonen_radieren


## Glaettet dieses Werkzeug, solange Strg gedrueckt ist? Das gilt fuer alle, die Hoehen aendern, ausser Linien. See und Meer
## glaetten das Ufer.
func kann_glaetten() -> bool:
	return werkzeug in [W.HOEHER, W.TIEFER, W.GLAETTEN, W.EBNEN, W.PLATEAU, W.SEE, W.MEER] or (werkzeug == W.HANG and hang != Pinsel.Hang.TEXTUR)


func hat_ecken() -> bool:
	return not hat_form() and werkzeug in [W.HOEHER, W.TIEFER, W.EBNEN, W.PLATEAU, W.BODEN, W.GRAS, W.RADIERER, W.SEE, W.MEER, W.ZONE, W.GEBIET, W.FOLIAGE, W.TOENUNG]


## Formt das gewaehlte Werkzeug den Boden mit einem Bild?
func hat_form() -> bool:
	return hoehenform_bild != null and werkzeug in [W.HOEHER, W.TIEFER]


## Boden mit dieser Neigung in Grad wird bemalt, von x bis y.
func neigungsbereich() -> Vector2:
	return Vector2(neigung_von, neigung_bis) if nur_neigung and werkzeug in [W.BODEN, W.TOENUNG] else Vector2(0.0, 90.0)


func drehe_form(grad: float) -> void:
	if _regler_drehung:
		_regler_drehung.value = fposmod(form_drehung + grad, 360.0)


func wuerfle_drehung() -> void:
	if form_wuerfelt and _regler_drehung:
		_regler_drehung.value = randi_range(0, 359)


## Macht den gewaehlten Knopf deutlich sichtbar und laesst die Farben seines Symbols unveraendert.
func _markiere_auswahl(k: Button) -> void:
	var akzent := get_theme_color(&"accent_color", &"Editor")
	var skala := EditorInterface.get_editor_scale()
	var kasten := StyleBoxFlat.new()
	kasten.bg_color = Color(akzent, 0.32)
	kasten.border_color = akzent
	kasten.set_border_width_all(maxi(1, int(skala)))
	kasten.set_corner_radius_all(int(4 * skala))
	var normal := k.get_theme_stylebox(&"normal")
	for seite in 4:
		kasten.set_content_margin(seite, normal.get_margin(seite))
	k.add_theme_stylebox_override(&"pressed", kasten)
	k.add_theme_stylebox_override(&"hover_pressed", kasten)
	k.add_theme_color_override(&"icon_pressed_color", Color.WHITE)
	k.add_theme_color_override(&"icon_hover_pressed_color", Color.WHITE)
	k.add_theme_color_override(&"icon_focus_color", Color.WHITE)
	k.add_theme_color_override(&"font_pressed_color", Color.WHITE)
	k.add_theme_color_override(&"font_hover_pressed_color", Color.WHITE)


## Liest das SVG direkt ein. Beim allerersten Start sind die Symbole noch nicht importiert.
func _symbol(name_: String) -> Texture2D:
	var bild := Image.new()
	var svg := FileAccess.get_file_as_string("res://addons/terrain_editor/icons/%s.svg" % name_)
	if bild.load_svg_from_string(svg, EditorInterface.get_editor_scale()) != OK:
		return null
	return ImageTexture.create_from_image(bild)


#region Optionen

func _ueberschrift(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override(&"font", get_theme_font(&"bold", &"EditorFonts"))
	return l


func _zeile(text: String, inhalt: Control) -> HBoxContainer:
	var z := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 62 * EditorInterface.get_editor_scale()
	z.add_child(l)
	inhalt.size_flags_horizontal = SIZE_EXPAND_FILL
	z.add_child(inhalt)
	return z


func _regler(text: String, von: float, bis: float, schritt: float, wert: float, einheit: String, setze: Callable, kurve := false) -> HSlider:
	var kasten := HBoxContainer.new()
	var s := HSlider.new()
	s.min_value = von
	s.max_value = bis
	s.step = schritt
	s.exp_edit = kurve
	s.value = wert
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	kasten.add_child(s)
	kasten.add_child(_zahlenfeld(s, wert, einheit))
	s.value_changed.connect(func(w: float) -> void:
		setze.call(w)
		einstellung_geaendert.emit())
	_optionen.add_child(_zeile(text, kasten))
	return s


## Zeigt den Wert eines Reglers und nimmt ihn auch getippt an, mit Komma oder Punkt, mit oder ohne Einheit.
func _zahlenfeld(s: HSlider, wert: float, einheit: String) -> LineEdit:
	var schreibe := func(w: float) -> String:
		return (String.num(w, 2 if s.step < 0.1 else 1).trim_suffix(".0").replace(".", ",") + " " + einheit).strip_edges()
	var feld := LineEdit.new()
	feld.custom_minimum_size.x = 58 * EditorInterface.get_editor_scale()
	feld.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	feld.select_all_on_focus = true
	feld.context_menu_enabled = false
	feld.tooltip_text = "Wert eintippen, %s bis %s.\nEnter übernimmt, Esc bricht ab." % [schreibe.call(s.min_value), schreibe.call(s.max_value)]
	var stand := [schreibe.call(wert)] # Was zuletzt im Feld stand, bevor jemand tippt.
	feld.text = stand[0]
	var zeige := func(w: float) -> void:
		stand[0] = schreibe.call(w)
		feld.text = stand[0]
	s.value_changed.connect(zeige)
	feld.text_submitted.connect(func(_text: String) -> void: feld.release_focus())
	feld.focus_exited.connect(func() -> void:
		if _baut_um or feld.text == stand[0]:
			return
		var text := feld.text.strip_edges().trim_suffix(einheit).strip_edges().replace(",", ".")
		if text.is_valid_float():
			s.value = text.to_float()
			zeige.call(s.value) # Auch wenn der Regler den Wert nur begrenzt oder rundet.
		else:
			feld.text = stand[0])
	feld.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed(&"ui_cancel"):
			feld.text = stand[0]
			feld.release_focus()
			feld.accept_event())
	return feld


func _haken(text: String, tipp: String, an: bool, setze: Callable) -> void:
	var c := CheckBox.new()
	c.text = text
	c.tooltip_text = tipp
	c.button_pressed = an
	c.toggled.connect(func(w: bool) -> void:
		setze.call(w)
		einstellung_geaendert.emit())
	_optionen.add_child(c)


func _boden_wahl(namen: Dictionary, gewaehlt: int, setze: Callable) -> void:
	var raster := GridContainer.new()
	raster.columns = 2
	var gruppe := ButtonGroup.new()
	var skala := EditorInterface.get_editor_scale()
	for i: int in namen:
		var k := Button.new()
		k.text = namen[i]
		k.clip_text = true # Lange Namen sollen die Leiste nicht verbreitern.
		k.tooltip_text = namen[i]
		k.icon = _boden_bild(i, int(18 * skala))
		k.alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.toggle_mode = true
		k.button_group = gruppe
		k.button_pressed = i == gewaehlt
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			setze.call(i)
			_zeige_optionen.call_deferred())
		_markiere_auswahl(k)
		raster.add_child(k)
	_optionen.add_child(raster)


func _aussehen() -> TerrainAussehen:
	return _terrain.aussehen if is_instance_valid(_terrain) else null


func _lies_boden(i: int, was: StringName) -> Variant:
	var a := _aussehen()
	return (a if a else TerrainAussehen.new()).lies(i, was)


func _eigene_boeden() -> Dictionary:
	var aus := {}
	var a := _aussehen()
	if a:
		for i in a.boeden():
			if i >= TerrainAussehen.FEST:
				aus[i] = a.eigener(i).name
	return aus


## Kleines Vorschaubild: die eigene Textur oder die Farbe des Bodens.
func _boden_bild(i: int, groesse: int) -> Texture2D:
	var t: Texture2D = _lies_boden(i, &"textur")
	if t == null and i < TerrainAussehen.FEST:
		t = TerrainWelt.BODEN_TEXTUREN[i]
	# Kopie: get_image() kann im Editor Godots eigenen Zwischenspeicher liefern.
	var bild: Image = t.get_image().duplicate() if t and t.get_image() else null
	if bild and (not bild.is_compressed() or bild.decompress() == OK):
		bild.clear_mipmaps()
		bild.convert(Image.FORMAT_RGBA8)
		bild.resize(groesse, groesse, Image.INTERPOLATE_LANCZOS)
	else:
		bild = Image.create_empty(groesse, groesse, false, Image.FORMAT_RGBA8)
		bild.fill(_lies_boden(i, &"farbe"))
	return ImageTexture.create_from_image(bild)


## Eigene Typen anlegen und den gewaehlten Boden anpassen.
func _zeige_boden(i: int) -> void:
	var neu := Button.new()
	neu.text = "+ Eigener Typ …"
	var a := _aussehen()
	if a and a.freier_platz() < 0:
		neu.disabled = true
		neu.tooltip_text = "Alle %d Plätze sind belegt." % TerrainAussehen.EIGENE_MAX
	else:
		neu.tooltip_text = "Eigenen Weg oder Boden aus einer Textur anlegen, z. B. Holzweg oder Schotter."
	neu.pressed.connect(func() -> void:
		_waehle_textur("Textur für den neuen Typ (nahtlos kachelbar)", _erstelle_boden))
	_optionen.add_child(neu)
	_zeige_boden_einstellungen(i)


## Name, Textur, Kachel und Relief eines Bodens oder einer eigenen Hangtextur.
func _zeige_boden_einstellungen(i: int, titel := "") -> void:
	var eigen := i >= TerrainAussehen.FEST and i < TerrainAussehen.HANG_ERSATZ # Mitgelieferte bleiben, nur ihr Aussehen wechselt.
	var am_hang := i >= TerrainAussehen.HANG
	_optionen.add_child(_ueberschrift(titel if titel else ("Abhang: " if am_hang else "Boden: ") + String(_lies_boden(i, &"name"))))
	if eigen:
		var feld := LineEdit.new()
		feld.text = _lies_boden(i, &"name")
		feld.tooltip_text = "Diesen Namen liefert auch boden_bei() im Spiel."
		var fertig := func(_text := "") -> void:
			var text := feld.text.strip_edges()
			if text and text != _lies_boden(i, &"name"):
				boden_gewuenscht.emit(i, &"name", text)
		feld.text_submitted.connect(fertig)
		feld.focus_exited.connect(fertig)
		_optionen.add_child(_zeile("Name", feld))
	var t: Texture2D = _lies_boden(i, &"textur")
	var kasten := HBoxContainer.new()
	var k := Button.new()
	k.text = t.resource_path.get_file() if t else "Austauschen …"
	k.clip_text = true
	k.size_flags_horizontal = SIZE_EXPAND_FILL
	k.tooltip_text = "Andere Textur wählen. Sie gilt auch für alles, was schon damit gemalt ist."
	k.pressed.connect(func() -> void:
		_waehle_textur("Textur wählen (nahtlos kachelbar)", func(neue: Texture2D) -> void:
			var satz := _finde_begleiter(neue.resource_path)
			satz.textur = neue
			boden_gewuenscht.emit(i, &"textursatz", satz)))
	kasten.add_child(k)
	if t and not eigen:
		kasten.add_child(_kleiner_knopf("Remove", "Zurück zum eingebauten Aussehen", func() -> void: boden_gewuenscht.emit(i, &"textursatz", { textur = null, normalbild = null, hoehenbild = null })))
	_optionen.add_child(_zeile("Textur", kasten))
	if t:
		var s := _regler("Kachel", 0.5, 16.0, 0.1, _lies_boden(i, &"groesse"), "m", func(w: float) -> void: boden_gewuenscht.emit(i, &"groesse", w), true)
		s.tooltip_text = "So viele Meter deckt die Textur einmal ab."
		for art: Array in [["Normal", &"normalbild", "Normal Map im OpenGL-Format, für Licht und Schatten auf der Oberfläche."], ["Höhe", &"hoehenbild", "Höhenkarte für den Parallax-Effekt, hell ist oben."]]:
			var da: Texture2D = _lies_boden(i, art[1])
			var reihe := HBoxContainer.new()
			var b := Button.new()
			b.text = da.resource_path.get_file() if da else "automatisch"
			b.clip_text = true
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.tooltip_text = art[2] + "\nAutomatisch: wird aus der Textur berechnet."
			b.pressed.connect(func() -> void:
				_waehle_textur("%s wählen" % art[0], func(neue: Texture2D) -> void: boden_gewuenscht.emit(i, art[1], neue)))
			reihe.add_child(b)
			if da:
				reihe.add_child(_kleiner_knopf("Remove", "Wieder automatisch berechnen", func() -> void: boden_gewuenscht.emit(i, art[1], null)))
			_optionen.add_child(_zeile(art[0], reihe))
	if t or not eigen:
		_regler("Relief", 0.0, 3.0, 0.05, _lies_boden(i, &"relief"), "×", func(w: float) -> void: boden_gewuenscht.emit(i, &"relief", w)).tooltip_text = "Stärke von Normal Map und Parallax. 0 lässt den Boden glatt."
	if eigen and not am_hang:
		_haken("Ausgefranster Rand", "An für Erde, Schotter oder Laub. Aus für Platten, Holz oder Asphalt.", _lies_boden(i, &"lose"), func(w: bool) -> void: boden_gewuenscht.emit(i, &"lose", w))
		_haken("Randstein", "Heller Streifen am Rand wie bei Asphalt.", _lies_boden(i, &"randstein"), func(w: bool) -> void: boden_gewuenscht.emit(i, &"randstein", w))
	if eigen:
		var weg := Button.new()
		weg.text = "Typ entfernen"
		weg.tooltip_text = "Schon gemalte Stellen bekommen wieder %s. Rückgängig holt alles zurück." % ("den Standardfels" if am_hang else "Wiese")
		weg.pressed.connect(func() -> void: eigener_boden_gewuenscht.emit(null, i))
		_optionen.add_child(weg)


func _waehle_textur(titel: String, danach: Callable) -> void:
	_oeffne_dialog(titel, false, "*.png, *.jpg, *.jpeg, *.webp, *.tga, *.bmp, *.tres", "Texturen",
		func(pfade: PackedStringArray) -> void: _nimm_textur(pfade[0], danach))


## Sucht neben "stein_color.jpg" nach "stein_normal.jpg" und "stein_height.jpg".
func _finde_begleiter(pfad: String) -> Dictionary:
	var satz := { normalbild = null, hoehenbild = null }
	var stamm := pfad.get_file().get_basename()
	for endung: String in ["_basecolor", "_albedo", "_diffuse", "_color", "_diff", "_col"]:
		if stamm.to_lower().ends_with(endung):
			stamm = stamm.left(-endung.length())
			break
	var gesucht := { normalbild = ["_normal", "_normal_gl", "_nor_gl", "_nor", "_nrm"], hoehenbild = ["_height", "_disp", "_displacement", "_bump"] }
	for datei in ResourceLoader.list_directory(pfad.get_base_dir()):
		var name_ := datei.get_basename()
		for was: String in gesucht:
			for endung: String in gesucht[was]:
				if satz[was] == null and name_.nocasecmp_to(stamm + endung) == 0:
					satz[was] = load(pfad.get_base_dir().path_join(datei)) as Texture2D
	return satz


func _boden_aus_textur(textur: Texture2D) -> TerrainBodenTyp:
	var t := TerrainBodenTyp.new()
	t.name = textur.resource_path.get_file().get_basename().capitalize()
	t.textur = textur
	var satz := _finde_begleiter(textur.resource_path)
	t.normalbild = satz.normalbild
	t.hoehenbild = satz.hoehenbild
	return t


func _erstelle_boden(textur: Texture2D) -> void:
	var t := _boden_aus_textur(textur)
	var a := _aussehen()
	var platz := a.freier_platz() if a else TerrainAussehen.FEST
	if werkzeug == W.STRASSE:
		belag = platz
	else:
		boden = platz
	eigener_boden_gewuenscht.emit(t, platz)


func _nimm_textur(pfad: String, danach: Callable) -> void:
	var t := load(pfad) as Texture2D
	if t == null:
		_melde("Diese Datei ist keine Textur: " + pfad.get_file(), true)
		return
	if _schalte_mipmaps_ein(pfad):
		t = load(pfad)
	if t.get_width() != t.get_height():
		_melde("%s ist nicht quadratisch und wird verzerrt." % pfad.get_file())
	danach.call(t)


## Ohne Mipmaps flimmern Boeden in der Ferne. Godot importiert Bilder ab Werk ohne.
func _schalte_mipmaps_ein(pfad: String) -> bool:
	var datei := ConfigFile.new()
	if datei.load(pfad + ".import") != OK or not datei.has_section_key("params", "mipmaps/generate") or datei.get_value("params", "mipmaps/generate"):
		return false
	datei.set_value("params", "mipmaps/generate", true)
	if datei.save(pfad + ".import") != OK:
		return false
	EditorInterface.get_resource_filesystem().reimport_files(PackedStringArray([pfad]))
	return true


func _kleiner_knopf(symbol: String, tipp: String, tu: Callable) -> Button:
	var k := Button.new()
	k.icon = get_theme_icon(symbol, &"EditorIcons")
	k.tooltip_text = tipp
	k.pressed.connect(tu)
	return k


func _oeffne_dialog(titel: String, mehrere: bool, muster: String, art: String, danach: Callable) -> void:
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES if mehrere else EditorFileDialog.FILE_MODE_OPEN_FILE
	_dialog.clear_filters()
	_dialog.add_filter(muster, art)
	_dialog.title = titel # Erst nach dem Modus, der setzt seinen eigenen Titel.
	_nach_wahl = danach
	_dialog.popup_file_dialog()


func _melde(text: String, fehler := false) -> void:
	EditorInterface.get_editor_toaster().push_toast("Terrain: " + text, EditorToaster.SEVERITY_ERROR if fehler else EditorToaster.SEVERITY_WARNING)


func _zeige_optionen() -> void:
	if _optionen == null:
		return
	_baut_um = true
	for kind in _optionen.get_children():
		_optionen.remove_child(kind)
		kind.queue_free()
	_baut_um = false
	_regler_groesse = null
	_regler_drehung = null
	_typen_liste = null
	_tiefen_hinweis = null
	_titel.text = INFO[werkzeug][0]
	_hilfe.text = INFO[werkzeug][2]
	match werkzeug:
		W.HOEHER, W.TIEFER:
			_zeige_formen()
		W.HANG:
			_zeige_hang()
		W.BODEN:
			var namen := {}
			for i in TerrainAussehen.FEST:
				namen[i] = String(TerrainDaten.BODEN_NAMEN[i])
			namen.merge(_eigene_boeden())
			if not namen.has(boden):
				boden = 1
			_boden_wahl(namen, boden, func(i: int) -> void: boden = i)
			_zeige_boden(boden)
		W.STRASSE:
			var namen := BELAEGE.duplicate()
			namen.merge(_eigene_boeden())
			if not namen.has(belag):
				belag = 1
			_boden_wahl(namen, belag, func(i: int) -> void: belag = i)
			_zeige_boden(belag)
		W.REIHE:
			_zeige_typen()
		W.STREUEN:
			_zeige_streuen()
		W.FOLIAGE:
			_zeige_foliage()
		W.AUFKLEBER:
			_zeige_aufkleber()
		W.TOENUNG:
			_zeige_toenung()
		W.ZONE:
			_zeige_zonen()
		W.GEBIET:
			_zeige_gebiete()
		W.ANSCHLUSS:
			_zeige_anschluss()
		W.LINIE:
			_zeige_linie()
	if groessen[werkzeug] > 0.0 and werkzeug != W.AUFKLEBER:
		# Ein einzelner Abdruck darf groesser sein, dauernd angewendet wuerde es ruckeln.
		var weit := 100.0 if hat_form() and stempelt else (60.0 if werkzeug in [W.MEER, W.GEBIET] else 40.0)
		groessen[werkzeug] = minf(groessen[werkzeug], weit)
		_regler_groesse = _regler("Breite" if Pinsel.ist_linie(werkzeug) else "Größe", 1.0, weit, 0.5, groessen[werkzeug], "m", func(w: float) -> void:
			groessen[werkzeug] = w
			_zeige_tiefen_hinweis(), true)
		_regler_groesse.tooltip_text = "Schneller: Strg + Mausrad in der 3D-Ansicht"
	if werkzeug == W.HANG and hang == Pinsel.Hang.VORSPRUNG:
		_regler("Übergang", 0.5, 6.0, 0.5, hang_uebergang, "m", func(w: float) -> void: hang_uebergang = w).tooltip_text = "So breit läuft der Rand in den Hang aus, an hohen Wänden bis doppelt so weit. Klein wirkt er wie abgebrochen, groß wie eine sanfte Kuppe."
		_regler("Unruhig", 0.0, 100.0, 5.0, unruhe, "%", func(w: float) -> void: unruhe = w).tooltip_text = "0 zeichnet glatte Ränder. Darüber wirkt der Vorsprung wie gewachsener Fels."
	elif staerken[werkzeug] > 0.0 and not (werkzeug == W.HANG and hang == Pinsel.Hang.TEXTUR) and not (hat_form() and stempelt):
		_regler("Dichte" if werkzeug in [W.STREUEN, W.FOLIAGE] else "Stärke", 5.0, 100.0, 5.0, staerken[werkzeug], "%", func(w: float) -> void: staerken[werkzeug] = w)
	if hat_form():
		_zeige_form_einstellungen()
	if werkzeug in [W.BODEN, W.TOENUNG]:
		_zeige_neigung()
	if werkzeug in [W.HOEHER, W.TIEFER]:
		_haken("Nur Senken füllen" if werkzeug == W.HOEHER else "Nur Kuppen abtragen",
			"Hebt nur an, was tiefer liegt als die Stelle, an der du ansetzt, und nie darüber hinaus.\nUmschalt: Kuppen bis auf diese Höhe abtragen." if werkzeug == W.HOEHER
			else "Senkt nur ab, was höher liegt als die Stelle, an der du ansetzt, und nie tiefer.\nUmschalt: Senken bis auf diese Höhe füllen.",
			begrenzt, func(w: bool) -> void: begrenzt = w)
	if werkzeug == W.EBNEN:
		_zeige_feste_hoehe()
	if werkzeug == W.PLATEAU:
		_regler("Stufe", 0.5, 6.0, 0.5, stufe, "m", func(w: float) -> void: stufe = w)
	if tiefen.has(werkzeug):
		_zeige_tiefe()
		_haken("Sandufer", "Malt einen Streifen Sand rund um das Wasser.", sandufer, func(w: bool) -> void: sandufer = w)
	if werkzeug == W.KANTE:
		_regler("Höhe", 0.5, 2.0, 0.1, kanten_hoehe, "m", func(w: float) -> void: kanten_hoehe = w)
	if werkzeug == W.STRASSE:
		_haken("Boden darunter ebnen", "Glättet den Boden unter der Straße. Führt sie über eine Stufe, entsteht eine Rampe.", strasse_ebnen, func(w: bool) -> void: strasse_ebnen = w)
	if werkzeug == W.RADIERER:
		_haken("Auch Straßen und Boden", "Setzt den Boden zusätzlich auf Wiese zurück und entfernt Tönungen.", auch_boden, func(w: bool) -> void: auch_boden = w)
	if hat_ecken():
		_haken("Eckiger Pinsel", "Für gerade Kanten und rechte Winkel.", eckig, func(w: bool) -> void: eckig = w)


## Auswahl der Pinselform fuer Hoeher und Tiefer.
func _zeige_formen() -> void:
	if hat_form() and stempelt:
		_hilfe.text = "Ein Klick %s. Die Vorschau zeigt, was entsteht.\nUmschalt: %s.\nStrg: glätten." % (["setzt die Form einmal auf den Boden", "in den Boden drücken"] if werkzeug == W.HOEHER else ["drückt die Form einmal in den Boden", "auf den Boden setzen"])
	var skala := EditorInterface.get_editor_scale()
	var raster := GridContainer.new()
	raster.columns = 6
	var gruppe := ButtonGroup.new()
	for schluessel: String in [""] + Pinselform.MITGELIEFERT.keys() + _eigene_formen.keys():
		var k := Button.new()
		k.icon = _formsymbol(_lies_hoehenform(schluessel), int(26 * skala))
		k.tooltip_text = "Rund oder eckig" if schluessel.is_empty() else String(Pinselform.MITGELIEFERT.get(schluessel, schluessel.get_file()))
		k.toggle_mode = true
		k.button_group = gruppe
		k.button_pressed = schluessel == hoehenform
		k.pressed.connect(func() -> void: waehle_form(schluessel))
		_markiere_auswahl(k)
		raster.add_child(k)
	_optionen.add_child(raster)
	var eigenes := Button.new()
	eigenes.text = "+ Eigenes Bild …"
	eigenes.tooltip_text = "Graustufenbild als Pinselform: Weiß hebt am stärksten, Schwarz gar nicht. Zum Rand hin blendet es von selbst aus, von breiten Bildern zählt die Mitte.\nAm feinsten werden Bilder im Format EXR, PNG kennt nur 256 Höhenstufen."
	eigenes.pressed.connect(func() -> void:
		_oeffne_dialog("Bild für die Pinselform wählen", false, "*.exr, *.png, *.jpg, *.jpeg, *.webp, *.tga, *.bmp, *.hdr", "Bilder",
			func(pfade: PackedStringArray) -> void: nimm_hoehenform(pfade[0])))
	_optionen.add_child(eigenes)


func waehle_form(schluessel: String) -> void:
	hoehenform = schluessel
	hoehenform_bild = _lies_hoehenform(schluessel)
	einstellung_geaendert.emit()
	zeige_spaeter()


func nimm_hoehenform(pfad: String) -> void:
	var t := load(pfad) as Texture2D
	var form := Pinselform.aus_bild(t.get_image() if t else null)
	if form == null:
		_melde("%s lässt sich nicht als Pinselform verwenden. Es braucht helle und dunkle Stellen." % pfad.get_file(), true)
		return
	_eigene_formen[pfad] = form
	waehle_form(pfad)


## Alle selbst gewaehlten Pinselformen fuer das Tablet: Name -> Bild.
func eigene_formen() -> Dictionary:
	return _eigene_formen


## Die Seite fuer das Tablet: { fehler, pfad }. Beim ersten Mal kommt sie von GitHub.
func lade_webseite() -> Dictionary:
	return await _update.lade_webseite()


func _lies_hoehenform(schluessel: String) -> Image:
	if schluessel.is_empty():
		return null
	return _eigene_formen[schluessel] if _eigene_formen.has(schluessel) else load(Pinselform.ORDNER + schluessel + ".res") as Image


## Kleines Relief der Form mit Licht von links oben, ohne Form ein weicher Kreis.
func _formsymbol(form: Image, kante: int) -> Texture2D:
	var werte := PackedFloat32Array()
	if form:
		var klein := form.duplicate() as Image
		klein.resize(kante, kante, Image.INTERPOLATE_TRILINEAR)
		klein.clear_mipmaps()
		klein.convert(Image.FORMAT_RF)
		werte = klein.get_data().to_float32_array()
	var bild := Image.create_empty(kante, kante, false, Image.FORMAT_RGBA8)
	for y in kante:
		for x in kante:
			var c := Color.WHITE
			if form:
				var hier := werte[y * kante + x]
				var licht := 2.0 * hier - werte[y * kante + maxi(x - 1, 0)] - werte[maxi(y - 1, 0) * kante + x]
				c = Color.from_hsv(0.0, 0.0, clampf(0.35 + hier * 0.5 + licht * 1.5, 0.0, 1.0), smoothstep(0.0, 0.12, hier))
			else:
				c.a = 1.0 - smoothstep(0.2, 1.0, (Vector2(x, y) * 2.0 / (kante - 1) - Vector2.ONE).length())
			bild.set_pixel(x, y, c)
	return ImageTexture.create_from_image(bild)


func _zeige_form_einstellungen() -> void:
	_haken("Als Stempel", "Ein Klick setzt die Form genau einmal, in der eingestellten Höhe. \nAus: Der Boden wächst, solange du die Maustaste hältst.", stempelt, func(w: bool) -> void:
		stempelt = w
		zeige_spaeter())
	if stempelt:
		var s := _regler("Höhe" if werkzeug == W.HOEHER else "Tiefe", 0.5, 40.0, 0.1, stempel_hoehe, "m", func(w: float) -> void: stempel_hoehe = w, true)
		s.tooltip_text = "So viel ändert ein Klick an der höchsten Stelle der Form."
	_regler_drehung = _regler("Drehung", 0.0, 360.0, 1.0, form_drehung, "°", func(w: float) -> void: form_drehung = w)
	_regler_drehung.tooltip_text = "Schneller: Strg + Umschalt + Mausrad in der 3D-Ansicht"
	_haken("Jedes Mal anders drehen", "Dreht die Form nach jedem Strich zufällig, damit sich Berge nicht gleichen.", form_wuerfelt, func(w: bool) -> void: form_wuerfelt = w)


## Bemalen und Toenung nur auf flachem oder nur auf steilem Boden.
func _zeige_neigung() -> void:
	_haken("Nur bestimmte Neigung", "Malt nur dort, wo der Boden so steil ist wie eingestellt. 0° ist eben, 45° ein steiler Hang.\nIm Pinselkreis leuchtet, was getroffen wird.", nur_neigung, func(w: bool) -> void:
		nur_neigung = w
		zeige_spaeter())
	if not nur_neigung:
		return
	# Die Regler schieben sich gegenseitig weiter, damit "ab" nie ueber "bis" liegt.
	var regler: Array[HSlider] = []
	regler.append(_regler("Ab", 0.0, 90.0, 1.0, neigung_von, "°", func(w: float) -> void:
		neigung_von = w
		if neigung_bis < w:
			regler[1].value = w))
	regler.append(_regler("Bis", 0.0, 90.0, 1.0, neigung_bis, "°", func(w: float) -> void:
		neigung_bis = w
		if neigung_von > w:
			regler[0].value = w))


func _zeige_feste_hoehe() -> void:
	_haken("Feste Höhe", "Zieht den Boden auf eine eingestellte Höhe statt auf die, an der du ansetzt.\nGemessen wird vom Ursprung des Terrains aus.", hoehe_fest, func(w: bool) -> void:
		hoehe_fest = w
		zeige_spaeter())
	if hoehe_fest:
		var s := _regler("Höhe", -30.0, 60.0, 0.05, feste_hoehe, "m", func(w: float) -> void: feste_hoehe = w)
		# Hohe Berge und tiefe Seen liegen ausserhalb des Reglers, eintippen und aufnehmen geht trotzdem.
		s.allow_greater = true
		s.allow_lesser = true
		s.set_value_no_signal(feste_hoehe)
	var k := Button.new()
	k.text = "Jetzt ins Gelände klicken …" if nimmt_hoehe else "Höhe aufnehmen"
	k.icon = get_theme_icon(&"ColorPick", &"EditorIcons")
	k.toggle_mode = true
	k.button_pressed = nimmt_hoehe
	k.tooltip_text = "Danach ins Gelände klicken: Die Höhe dort wird zur festen Höhe. Esc bricht ab."
	k.toggled.connect(func(an: bool) -> void:
		nimmt_hoehe = an
		zeige_spaeter())
	_optionen.add_child(k)


## Uebernimmt eine Hoehe aus dem Gelaende, siehe "nimmt_hoehe".
func uebernimm_hoehe(hoehe: float) -> void:
	nimmt_hoehe = false
	hoehe_fest = true
	feste_hoehe = snappedf(hoehe, 0.05)
	zeige_spaeter()


func _zeige_hang() -> void:
	_hilfe.text = HANG[hang][1]
	var raster := GridContainer.new()
	raster.columns = 2
	var gruppe := ButtonGroup.new()
	for form: int in HANG:
		var k := Button.new()
		k.text = HANG[form][0]
		k.tooltip_text = HANG[form][1]
		k.toggle_mode = true
		k.button_group = gruppe
		k.button_pressed = form == hang
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			hang = form as Pinsel.Hang
			einstellung_geaendert.emit()
			zeige_spaeter())
		_markiere_auswahl(k)
		raster.add_child(k)
	_optionen.add_child(raster)
	if hang == Pinsel.Hang.TEXTUR:
		_zeige_hangtexturen()


func _zeige_hangtexturen() -> void:
	var a := _aussehen() if _aussehen() else TerrainAussehen.new()
	var arten := a.haenge()
	var standard := a.hang_standard if a.hang_standard in arten else 0
	if hang_textur not in arten:
		hang_textur = standard
	var raster := GridContainer.new()
	raster.columns = 2
	var gruppe := ButtonGroup.new()
	for art in arten:
		var k := Button.new()
		k.text = a.hang_name(art)
		k.icon = _hang_bild(a, art, int(24 * EditorInterface.get_editor_scale()))
		k.tooltip_text = "Standard für alle Abhänge" if art == standard else ""
		k.alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.clip_text = true
		k.toggle_mode = true
		k.button_group = gruppe
		k.button_pressed = art == hang_textur
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			hang_textur = art
			zeige_spaeter())
		_markiere_auswahl(k)
		raster.add_child(k)
	_optionen.add_child(raster)
	var alle := Button.new()
	alle.text = "Ist Standard für alle Abhänge" if hang_textur == standard else "Als Standard für alle Abhänge"
	alle.disabled = hang_textur == standard
	alle.tooltip_text = "Gilt überall, wo nichts anderes gemalt ist, auf allen Karten mit diesem Aussehen."
	alle.pressed.connect(func() -> void: boden_gewuenscht.emit(TerrainDaten.Boden.FELS, &"hang_standard", hang_textur))
	_optionen.add_child(alle)
	var neu := Button.new()
	neu.text = "+ Eigene Textur …"
	neu.disabled = a.freier_hang() < 0
	neu.tooltip_text = "Alle %d Plätze sind belegt." % TerrainAussehen.HANG_MAX if neu.disabled else "Eigene Felswand aus einer nahtlos kachelbaren Textur."
	neu.pressed.connect(func() -> void: _waehle_textur("Textur für Abhänge (nahtlos kachelbar)", _erstelle_hangtextur))
	_optionen.add_child(neu)
	if hang_textur >= TerrainAussehen.HANG_FEST:
		_zeige_boden_einstellungen(TerrainAussehen.HANG + hang_textur - TerrainAussehen.HANG_FEST)
	elif hang_textur == 0:
		_zeige_boden_einstellungen(TerrainDaten.Boden.FELS, "Abhang: " + a.hang_name(0))
	else:
		_zeige_boden_einstellungen(TerrainAussehen.HANG_ERSATZ + hang_textur)


func _hang_bild(a: TerrainAussehen, art: int, groesse: int) -> Texture2D:
	if art == 0:
		return _boden_bild(TerrainDaten.Boden.FELS, groesse)
	if art >= TerrainAussehen.HANG_FEST:
		return _boden_bild(TerrainAussehen.HANG + art - TerrainAussehen.HANG_FEST, groesse)
	if a.lies(TerrainAussehen.HANG_ERSATZ + art, &"textur"):
		return _boden_bild(TerrainAussehen.HANG_ERSATZ + art, groesse)
	return _vorschaubild(load("res://addons/terrain_editor/boeden/hang_%s.res" % TerrainAussehen.HANGARTEN[art].datei), groesse)


func _erstelle_hangtextur(textur: Texture2D) -> void:
	var a := _aussehen()
	var platz := a.freier_hang() if a else TerrainAussehen.HANG
	var t := _boden_aus_textur(textur)
	t.groesse = 6.0 # Felswaende wirken mit grossen Kacheln besser.
	hang_textur = platz - TerrainAussehen.HANG + TerrainAussehen.HANG_FEST
	eigener_boden_gewuenscht.emit(t, platz)

#endregion

#region Objekttypen

## Sucht mitgelieferte und eigene Objekttypen. Angepasste ersetzen das Original an seinem Platz.
## Mit nur_neue bauen sich die Optionen nur neu auf, wenn wirklich Typen dazukamen oder fehlen. Jeder Regler,
## der einen Typ speichert, meldet eine geaenderte Datei und risse sonst unter der Maus ab.
func lade_typen(nur_neue := false) -> void:
	var vorher := [_typen.duplicate(), _zonen.duplicate(), _gebiete.duplicate()]
	_typen.clear()
	for datei in _tres_dateien(MITGELIEFERT):
		var t := load(MITGELIEFERT.path_join(datei)) as TerrainObjektTyp
		if t:
			_typen.append(t.gueltige_fassung())
	for datei in _tres_dateien(EIGENE):
		var t := load(EIGENE.path_join(datei)) as TerrainObjektTyp
		if t and not _typen.has(t):
			_typen.append(t)
	if typ == null or not _typen.has(typ):
		_waehle_typ(typ.gueltige_fassung() if typ and _typen.has(typ.gueltige_fassung()) else (_typen[0] if _typen else null))
	for i in streu_typen.size():
		streu_typen[i] = streu_typen[i].gueltige_fassung()
	streu_typen.assign(streu_typen.filter(func(t: TerrainObjektTyp) -> bool: return _typen.has(t)))
	if streu_typen.is_empty():
		streu_typen.assign(_typen.filter(func(t: TerrainObjektTyp) -> bool: return t.resource_path.get_file() in ["7_blumen.tres", "8_steine.tres"]))
	_zonen.clear()
	for datei in _tres_dateien(ZONEN):
		var z := load(ZONEN.path_join(datei)) as TerrainSpawnZone
		if z and not geloescht.has(z):
			_zonen.append(z)
	if not _zonen.has(zone):
		zone = _zonen[0] if _zonen else null
	_gebiete.clear()
	for datei in _tres_dateien(TerrainGebiet.EIGENE):
		var g := load(TerrainGebiet.EIGENE.path_join(datei)) as TerrainGebiet
		if g and not geloescht.has(g):
			_gebiete.append(g)
	if not _gebiete.has(gebiet):
		gebiet = _gebiete[0] if _gebiete else null
	var bisher := _foliage_typen.duplicate()
	_foliage_typen.clear()
	for datei in _tres_dateien(TerrainFoliageTyp.MITGELIEFERT):
		var f := load(TerrainFoliageTyp.MITGELIEFERT.path_join(datei)) as TerrainFoliageTyp
		if f:
			_foliage_typen.append(f.gueltige_fassung())
	for datei in _tres_dateien(TerrainFoliageTyp.EIGENE):
		var f := load(TerrainFoliageTyp.EIGENE.path_join(datei)) as TerrainFoliageTyp
		if f and not _foliage_typen.has(f):
			_foliage_typen.append(f)
	foliage_gewaehlt.assign(foliage_gewaehlt.filter(func(f: TerrainFoliageTyp) -> bool: return _foliage_typen.has(f)))
	if foliage_gewaehlt.is_empty() and _foliage_typen:
		foliage_gewaehlt.append(_foliage_typen[0])
	if not _foliage_typen.has(foliage_aktiv):
		foliage_aktiv = foliage_gewaehlt[-1] if foliage_gewaehlt else null
	var bisherige := _aufkleber_typen.duplicate()
	_aufkleber_typen.clear()
	for datei in _tres_dateien(TerrainAufkleberTyp.MITGELIEFERT):
		var a := load(TerrainAufkleberTyp.MITGELIEFERT.path_join(datei)) as TerrainAufkleberTyp
		if a:
			_aufkleber_typen.append(a.gueltige_fassung())
	for datei in _tres_dateien(TerrainAufkleberTyp.EIGENE):
		var a := load(TerrainAufkleberTyp.EIGENE.path_join(datei)) as TerrainAufkleberTyp
		if a and not _aufkleber_typen.has(a):
			_aufkleber_typen.append(a)
	if not _aufkleber_typen.has(aufkleber_typ):
		_waehle_aufkleber(_aufkleber_typen[0] if _aufkleber_typen else null)
	if (werkzeug in [W.REIHE, W.STREUEN] and (not nur_neue or vorher[0] != _typen)) or (werkzeug == W.ZONE and (not nur_neue or vorher[1] != _zonen)) \
			or (werkzeug == W.GEBIET and (not nur_neue or vorher[2] != _gebiete)) \
			or (werkzeug == W.FOLIAGE and bisher != _foliage_typen) or (werkzeug == W.AUFKLEBER and bisherige != _aufkleber_typen):
		_zeige_optionen()


func _tres_dateien(ordner: String) -> Array:
	return Array(DirAccess.get_files_at(ordner)).filter(func(d: String) -> bool: return d.get_extension() == "tres") if DirAccess.dir_exists_absolute(ordner) else []


func _waehle_typ(t: TerrainObjektTyp) -> void:
	typ = t
	if t:
		abstand = t.abstand


func _zeige_typen() -> void:
	var liste := ItemList.new()
	liste.auto_height = true
	liste.fixed_icon_size = Vector2i.ONE * int(18 * EditorInterface.get_editor_scale())
	for t in _typen:
		var i := liste.add_item(t.name, _symbol("kette" if t.art == TerrainObjektTyp.Art.KETTE else "reihe"))
		liste.set_item_tooltip(i, "%s\n%s" % ["Schließt lückenlos an" if t.art == TerrainObjektTyp.Art.KETTE else ("Einzeln, wächst an Abhängen" if t.am_hang() else "Einzeln mit Abstand"), t.resource_path])
		if t == typ:
			liste.select(i)
	liste.item_selected.connect(func(i: int) -> void:
		_waehle_typ(_typen[i])
		einstellung_geaendert.emit()
		_zeige_optionen.call_deferred())
	_typen_liste = liste
	_optionen.add_child(liste)
	var neu := Button.new()
	neu.text = "+ Neuer Typ …"
	neu.tooltip_text = "Eigene Art von Hecke, Baum, Zaun, Laterne … anlegen. Lange Modelle werden automatisch zu Ketten."
	neu.pressed.connect(func() -> void: _waehle_modelle("Modelle für den neuen Typ (mehrere werden gemischt)", true, _erstelle_typ))
	_optionen.add_child(neu)
	if typ == null:
		return
	if typ.art == TerrainObjektTyp.Art.EINZELN:
		_regler("Abstand", 0.5, 15.0, 0.1, abstand, "m", func(w: float) -> void: abstand = w)
		_regler("Reihen", 1, 5, 1, reihen, "×", func(w: float) -> void: reihen = int(w))
	_zeige_modelle()


## Die Modelle des gewaehlten Typs mit Knoepfen zum Ersetzen und Entfernen.
func _zeige_modelle() -> void:
	_optionen.add_child(_ueberschrift("Modelle: " + typ.name))
	for i in typ.szenen.size():
		var szene := typ.szenen[i]
		var zeile := HBoxContainer.new()
		var k := Button.new()
		k.text = szene.resource_path.get_file() if szene else "(fehlt)"
		k.clip_text = true
		k.alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.icon = get_theme_icon(&"Load", &"EditorIcons")
		k.tooltip_text = "Durch ein anderes Modell ersetzen. Schon gesetzte Objekte ändern sich mit.\n" + (szene.resource_path if szene else "")
		k.pressed.connect(func() -> void: _waehle_modelle("Modell ersetzen", false, func(pfade: PackedStringArray) -> void: _ersetze_modell(i, pfade[0])))
		zeile.add_child(k)
		if typ.szenen.size() > 1:
			zeile.add_child(_kleiner_knopf("Remove", "Dieses Modell nicht mehr verwenden", func() -> void:
				var rest := typ.szenen.duplicate()
				rest.remove_at(i)
				_aendere_modelle(rest)))
		_optionen.add_child(zeile)
	var dazu := Button.new()
	dazu.text = "+ Modell hinzufügen …"
	dazu.tooltip_text = "Weitere Varianten. Sie werden zufällig gemischt, auch bei schon gesetzten Objekten."
	dazu.pressed.connect(func() -> void: _waehle_modelle("Modelle hinzufügen", true, _fuege_modelle_hinzu))
	_optionen.add_child(dazu)
	var original := _original()
	if original and original.szenen != typ.szenen:
		var zurueck := Button.new()
		zurueck.text = "Original wiederherstellen"
		zurueck.pressed.connect(func() -> void: _aendere_modelle(original.szenen.duplicate()))
		_optionen.add_child(zurueck)
	var mehr := Button.new()
	mehr.text = "Weitere Einstellungen …"
	mehr.tooltip_text = "Name, Kette oder einzeln, Zufall und Kollision im Inspektor ändern."
	mehr.pressed.connect(func() -> void:
		_mache_eigen()
		EditorInterface.inspect_object(typ, "", true))
	_optionen.add_child(mehr)


func _original() -> TerrainObjektTyp:
	var pfad := MITGELIEFERT.path_join(typ.resource_path.get_file())
	return load(pfad) as TerrainObjektTyp if typ.resource_path != pfad and ResourceLoader.exists(pfad) else null


func _waehle_modelle(titel: String, mehrere: bool, danach: Callable) -> void:
	_oeffne_dialog(titel, mehrere, "*.tscn, *.scn, *.glb, *.gltf", "Szenen und Modelle", danach)


#region Aufkleber und Toenung

func _waehle_aufkleber(t: TerrainAufkleberTyp) -> void:
	aufkleber_typ = t
	if t:
		groessen[W.AUFKLEBER] = t.groesse


func _zeige_aufkleber() -> void:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		var warnung := Label.new()
		warnung.text = "Der Compatibility-Renderer zeigt keine Aufkleber. Nutze Forward+ oder Mobile."
		warnung.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warnung.modulate = Color(1.0, 0.8, 0.4)
		_optionen.add_child(warnung)
	var liste := ItemList.new()
	liste.auto_height = true
	liste.fixed_icon_size = Vector2i.ONE * int(24 * EditorInterface.get_editor_scale())
	for t in _aufkleber_typen:
		var i := liste.add_item(t.name, _vorschaubild(t.bilder[0], 48) if t.bilder and t.bilder[0] else null)
		if t == aufkleber_typ:
			liste.select(i)
	liste.item_selected.connect(func(i: int) -> void:
		_waehle_aufkleber(_aufkleber_typen[i])
		einstellung_geaendert.emit()
		zeige_spaeter())
	_optionen.add_child(liste)
	var neu := Button.new()
	neu.text = "+ Eigene Bilder …"
	neu.tooltip_text = "Neuer Typ aus Bildern mit durchsichtigem Hintergrund. Mehrere werden gemischt."
	neu.pressed.connect(func() -> void: _waehle_foliage(true, _erstelle_aufkleber))
	_optionen.add_child(neu)
	if aufkleber_typ == null:
		return
	_regler_groesse = _regler("Größe", 0.1, 10.0, 0.05, groessen[W.AUFKLEBER], "m", func(w: float) -> void: groessen[W.AUFKLEBER] = w, true)
	_regler_groesse.tooltip_text = "Schneller: Strg + Mausrad in der 3D-Ansicht"
	_regler("Streuung", 0.0, 5.0, 0.1, streuung, "m", func(w: float) -> void: streuung = w).tooltip_text = "0 klebt genau unter die Maus. Darüber verteilen sich die Bilder zufällig um sie herum."
	_optionen.add_child(_ueberschrift("Typ: " + aufkleber_typ.name))
	_regler("Deckkraft", 0.05, 1.0, 0.05, aufkleber_typ.deckkraft, "", func(w: float) -> void: _aendere_aufkleber(&"deckkraft", w))
	for i in aufkleber_typ.bilder.size():
		var bild := aufkleber_typ.bilder[i]
		var zeile := HBoxContainer.new()
		var k := Button.new()
		k.text = bild.resource_path.get_file() if bild else "(fehlt)"
		k.icon = _vorschaubild(bild, 32) if bild else null
		k.clip_text = true
		k.alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.tooltip_text = "Durch ein eigenes Bild ersetzen. Schon Geklebtes ändert sich mit."
		k.pressed.connect(func() -> void: _waehle_foliage(true, func(dateien: Array) -> void:
			var neue: Array = aufkleber_typ.bilder.duplicate()
			neue[i] = dateien[0]
			_aendere_aufkleber(&"bilder", neue), false))
		zeile.add_child(k)
		if aufkleber_typ.bilder.size() > 1:
			zeile.add_child(_kleiner_knopf("Remove", "Dieses Bild nicht mehr verwenden", func() -> void:
				var rest: Array = aufkleber_typ.bilder.duplicate()
				rest.remove_at(i)
				_aendere_aufkleber(&"bilder", rest)))
		_optionen.add_child(zeile)
	var dazu := Button.new()
	dazu.text = "+ Bild dazu …"
	dazu.pressed.connect(func() -> void: _waehle_foliage(true, func(dateien: Array) -> void:
		var mehr_: Array = aufkleber_typ.bilder.duplicate()
		mehr_.append_array(dateien)
		_aendere_aufkleber(&"bilder", mehr_)))
	_optionen.add_child(dazu)
	var mehr := Button.new()
	mehr.text = "Weitere Einstellungen …"
	mehr.tooltip_text = "Farbe, Drehung, Zugrichtung, nasser Glanz, Abstand und Sichtweite im Inspektor ändern."
	mehr.pressed.connect(func() -> void:
		_mache_aufkleber_eigen()
		EditorInterface.inspect_object(aufkleber_typ, "", true))
	_optionen.add_child(mehr)


func _aendere_aufkleber(was: StringName, wert: Variant) -> void:
	_mache_aufkleber_eigen()
	aufkleber_gewuenscht.emit(aufkleber_typ, was, wert)


func _mache_aufkleber_eigen() -> void:
	var alt := aufkleber_typ
	if not alt.resource_path.begins_with(TerrainAufkleberTyp.MITGELIEFERT):
		return
	var ziel := TerrainAufkleberTyp.EIGENE.path_join(alt.resource_path.get_file())
	DirAccess.make_dir_recursive_absolute(TerrainAufkleberTyp.EIGENE)
	if not speichere(alt.duplicate(), ziel):
		return
	aufkleber_typ = load(ziel)
	_aufkleber_typen[_aufkleber_typen.find(alt)] = aufkleber_typ
	if is_instance_valid(_terrain):
		_terrain.baue_neu()


func _erstelle_aufkleber(dateien: Array) -> void:
	var t := TerrainAufkleberTyp.new()
	var stamm: String = dateien[0].resource_path.get_file().get_basename()
	t.name = stamm.capitalize()
	t.bilder.assign(dateien)
	DirAccess.make_dir_recursive_absolute(TerrainAufkleberTyp.EIGENE)
	var ziel := "%s/%s.tres" % [TerrainAufkleberTyp.EIGENE, stamm]
	var nr := 2
	while FileAccess.file_exists(ziel):
		ziel = "%s/%s_%d.tres" % [TerrainAufkleberTyp.EIGENE, stamm, nr]
		nr += 1
	if speichere(t, ziel):
		_waehle_aufkleber(load(ziel))
		lade_typen()


func _vorschaubild(textur: Texture2D, groesse: int) -> Texture2D:
	var bild: Image = textur.get_image().duplicate() if textur.get_image() else null
	if bild == null or (bild.is_compressed() and bild.decompress() != OK):
		return null
	bild.clear_mipmaps()
	bild.convert(Image.FORMAT_RGBA8)
	bild.resize(groesse, groesse, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(bild)


func _zeige_toenung() -> void:
	var raster := GridContainer.new()
	raster.columns = 3
	for name_: String in TOENE:
		var bild := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		bild.fill(TOENE[name_])
		var k := Button.new()
		k.text = name_
		k.icon = ImageTexture.create_from_image(bild)
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			toenfarbe = TOENE[name_]
			zeige_spaeter())
		raster.add_child(k)
	_optionen.add_child(raster)
	var wahl := ColorPickerButton.new()
	wahl.color = toenfarbe
	wahl.edit_alpha = false
	wahl.custom_minimum_size.y = 28 * EditorInterface.get_editor_scale()
	wahl.color_changed.connect(func(c: Color) -> void: toenfarbe = c)
	_optionen.add_child(_zeile("Farbe", wahl))
	var kasten := HBoxContainer.new()
	var form := Button.new()
	form.text = form_name if form_bild else "Eigenes Bild …"
	form.clip_text = true
	form.size_flags_horizontal = SIZE_EXPAND_FILL
	form.tooltip_text = "Eigene Pinselform: Helle, deckende Stellen des Bildes färben, dunkle oder durchsichtige nicht."
	form.pressed.connect(func() -> void:
		_oeffne_dialog("Bild für die Pinselform wählen", false, "*.png, *.jpg, *.jpeg, *.webp, *.tga, *.bmp, *.svg", "Bilder",
			func(pfade: PackedStringArray) -> void: _nimm_form(pfade[0])))
	kasten.add_child(form)
	if form_bild:
		kasten.add_child(_kleiner_knopf("Remove", "Zurück zum weichen Kreis", func() -> void:
			form_bild = null
			zeige_spaeter()))
	_optionen.add_child(_zeile("Form", kasten))


func _nimm_form(pfad: String) -> void:
	var t := load(pfad) as Texture2D
	var bild: Image = t.get_image().duplicate() if t and t.get_image() else null
	if bild == null or (bild.is_compressed() and bild.decompress() != OK):
		_melde("%s lässt sich nicht als Pinselform verwenden." % pfad.get_file(), true)
		return
	bild.clear_mipmaps()
	bild.convert(Image.FORMAT_RGBA8)
	# Der Boden kennt nur alle 50 cm eine Farbe, mehr Aufloesung braucht die Form nicht.
	bild.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	form_bild = bild
	form_name = pfad.get_file()
	zeige_spaeter()

#endregion

#region Wassertiefe

func _wasserart() -> int:
	return { W.FLUSS: TerrainDaten.Wasserart.FLUSS, W.SEE: TerrainDaten.Wasserart.SEE, W.MEER: TerrainDaten.Wasserart.MEER }[werkzeug]


func _zeige_tiefe() -> void:
	var t: Dictionary = tiefen[werkzeug]
	var hoechstens: float = Pinsel.MAX_TIEFE[_wasserart()]
	var wahl := OptionButton.new()
	wahl.add_item("Fester Wert")
	wahl.add_item("Variabel (von – bis)")
	wahl.add_item("Natürliche Schwankung")
	wahl.select(t.modus)
	wahl.tooltip_text = "Fest: überall gleich tief.\nVariabel: wechselt zwischen flachen und tiefen Stellen.\nNatürlich: unebener Grund rund um den eingestellten Wert."
	wahl.item_selected.connect(func(i: int) -> void:
		t.modus = i
		zeige_spaeter())
	_optionen.add_child(_zeile("Tiefe", wahl))
	var setze := func(was: StringName) -> Callable:
		return func(w: float) -> void:
			t[was] = w
			_zeige_tiefen_hinweis()
	if t.modus == Pinsel.Tiefe.VON_BIS:
		_regler("Von", Pinsel.MIN_TIEFE, hoechstens, 0.5, t.von, "m", setze.call(&"von"))
		_regler("Bis", Pinsel.MIN_TIEFE, hoechstens, 0.5, t.bis, "m", setze.call(&"bis"))
	else:
		_regler("Meter", Pinsel.MIN_TIEFE, hoechstens, 0.5, t.tiefe, "m", setze.call(&"tiefe"))
	if t.modus == Pinsel.Tiefe.NATUERLICH:
		_regler("Schwankt", 10, 50, 5, t.schwankung, "%", setze.call(&"schwankung")).tooltip_text = "So weit weicht der Grund nach oben und unten ab, höchstens bis zur erlaubten Tiefe."
	if werkzeug == W.FLUSS:
		_regler("Strömung", 0.0, 4.0, 0.1, t.get("stroemung", 1.0), "m/s", setze.call(&"stroemung")).tooltip_text = "So schnell fließt der Fluss in der Mitte. Er nimmt Figuren und treibende Dinge mit.\n0 ist stilles Wasser. An Hängen fließt er von selbst schneller.\nNochmal nachziehen ändert einen vorhandenen Fluss."
	_haken("Ufer bleibt begehbar", "An: flacher als 45°, man kommt aus dem Wasser wieder heraus.\nAus: steiles Ufer, dafür auch in schmalem Wasser sehr tief.", t.begehbar, func(w: bool) -> void:
		t.begehbar = w
		_zeige_tiefen_hinweis())
	_tiefen_hinweis = Label.new()
	_tiefen_hinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_optionen.add_child(_tiefen_hinweis)
	_zeige_tiefen_hinweis()


## Sagt, wie breit das Wasser fuer die gewuenschte Tiefe sein muss.
func _zeige_tiefen_hinweis() -> void:
	if not is_instance_valid(_tiefen_hinweis) or not tiefen.has(werkzeug):
		return
	var t: Dictionary = tiefen[werkzeug]
	var hoechstens: float = Pinsel.MAX_TIEFE[_wasserart()]
	var tief: float = maxf(t.von, t.bis) if t.modus == Pinsel.Tiefe.VON_BIS else t.tiefe
	if t.modus == Pinsel.Tiefe.NATUERLICH:
		tief = minf(tief * (1.0 + t.schwankung / 100.0), hoechstens)
	var breite := Pinsel.noetige_breite(tief, _wasserart(), t.begehbar)
	_tiefen_hinweis.text = "Für %s m Tiefe mindestens %d m breit malen." % [String.num(tief, 1).trim_suffix(".0").replace(".", ","), ceili(breite)]
	var zu_schmal: bool = werkzeug == W.FLUSS and groessen[werkzeug] < breite
	if zu_schmal:
		_tiefen_hinweis.text += " Der Fluss ist gerade schmaler und wird flacher."
	_tiefen_hinweis.modulate = Color(1.0, 0.8, 0.4) if zu_schmal else Color(1, 1, 1, 0.75)

#endregion

#region Foliage

func _zeige_foliage() -> void:
	var liste := ItemList.new()
	liste.auto_height = true
	liste.select_mode = ItemList.SELECT_TOGGLE
	liste.fixed_icon_size = Vector2i.ONE * int(18 * EditorInterface.get_editor_scale())
	liste.tooltip_text = "Anklicken wählt aus oder ab. Alle gewählten werden zusammen gemalt."
	for f in _foliage_typen:
		var i := liste.add_item(f.name, _symbol("see" if f.wo == TerrainFoliageTyp.Wo.UNTER_WASSER else "foliage"))
		if foliage_gewaehlt.has(f):
			liste.select(i, false)
	liste.multi_selected.connect(func(i: int, an: bool) -> void:
		if an:
			foliage_gewaehlt.append(_foliage_typen[i])
			foliage_aktiv = _foliage_typen[i]
		else:
			foliage_gewaehlt.erase(_foliage_typen[i])
			if foliage_aktiv == _foliage_typen[i]:
				foliage_aktiv = foliage_gewaehlt[-1] if foliage_gewaehlt else null
		zeige_spaeter())
	_optionen.add_child(liste)
	var neu := HBoxContainer.new()
	for art: Array in [["+ Bild …", "Eigene Pflanze aus einem Bild mit durchsichtigem Hintergrund.", true], ["+ Modell …", "Eigene Pflanze aus kleinen 3D-Modellen.", false]]:
		var k := Button.new()
		k.text = art[0]
		k.tooltip_text = "Neuer Typ: " + art[1] + " Mehrere werden gemischt."
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void: _waehle_foliage(art[2], func(dateien: Array) -> void: _erstelle_foliage(dateien, art[2])))
		neu.add_child(k)
	_optionen.add_child(neu)
	if foliage_aktiv == null:
		return
	_optionen.add_child(_ueberschrift("Typ: " + foliage_aktiv.name))
	_regler("Je m²", 0.1, 16.0, 0.1, foliage_aktiv.dichte, "", func(w: float) -> void: _aendere_foliage(&"dichte", w), true).tooltip_text = "Pflanzen je Quadratmeter bei voller Pinseldichte."
	if foliage_aktiv.bilder:
		_regler("Höhe", 0.05, 3.0, 0.05, foliage_aktiv.bild_hoehe, "m", func(w: float) -> void: _aendere_foliage(&"bild_hoehe", w))
	_regler("Wind", 0.0, 1.0, 0.05, foliage_aktiv.wind, "", func(w: float) -> void: _aendere_foliage(&"wind", w))
	for art: Array in [[&"modelle", foliage_aktiv.modelle, false], [&"bilder", foliage_aktiv.bilder, true]]:
		var quelle: Array = art[1]
		for i in quelle.size():
			var zeile := HBoxContainer.new()
			var k := Button.new()
			k.text = quelle[i].resource_path.get_file() if quelle[i] else "(fehlt)"
			k.clip_text = true
			k.alignment = HORIZONTAL_ALIGNMENT_LEFT
			k.size_flags_horizontal = SIZE_EXPAND_FILL
			k.icon = get_theme_icon(&"Load", &"EditorIcons")
			k.tooltip_text = "Ersetzen. Schon Gemaltes ändert sich mit."
			k.pressed.connect(func() -> void: _waehle_foliage(art[2], func(dateien: Array) -> void:
				var liste_neu: Array = foliage_aktiv.get(art[0]).duplicate()
				liste_neu[i] = dateien[0]
				_aendere_foliage(art[0], liste_neu), false))
			zeile.add_child(k)
			if foliage_aktiv.modelle.size() + foliage_aktiv.bilder.size() > 1:
				zeile.add_child(_kleiner_knopf("Remove", "Nicht mehr verwenden", func() -> void:
					var rest: Array = foliage_aktiv.get(art[0]).duplicate()
					rest.remove_at(i)
					_aendere_foliage(art[0], rest)))
			_optionen.add_child(zeile)
	var dazu := HBoxContainer.new()
	for art: Array in [["+ Bild dazu …", &"bilder", true], ["+ Modell dazu …", &"modelle", false]]:
		var k := Button.new()
		k.text = art[0]
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void: _waehle_foliage(art[2], func(dateien: Array) -> void:
			var mehr_: Array = foliage_aktiv.get(art[1]).duplicate()
			mehr_.append_array(dateien)
			_aendere_foliage(art[1], mehr_)))
		dazu.add_child(k)
	_optionen.add_child(dazu)
	var mehr := Button.new()
	mehr.text = "Weitere Einstellungen …"
	mehr.tooltip_text = "Name, Größe, Farbe, Schatten, Sichtweite und Standort im Inspektor ändern."
	mehr.pressed.connect(func() -> void:
		_mache_foliage_eigen()
		EditorInterface.inspect_object(foliage_aktiv, "", true))
	_optionen.add_child(mehr)


func _aendere_foliage(was: StringName, wert: Variant) -> void:
	_mache_foliage_eigen()
	foliage_gewuenscht.emit(foliage_aktiv, was, wert)


## Mitgelieferte Typen bleiben unangetastet, geaendert wird eine Kopie im eigenen Ordner.
func _mache_foliage_eigen() -> void:
	var alt := foliage_aktiv
	if not alt.resource_path.begins_with(TerrainFoliageTyp.MITGELIEFERT):
		return
	var ziel := TerrainFoliageTyp.EIGENE.path_join(alt.resource_path.get_file())
	DirAccess.make_dir_recursive_absolute(TerrainFoliageTyp.EIGENE)
	if not speichere(alt.duplicate(), ziel):
		return
	foliage_aktiv = load(ziel)
	for liste: Array in [_foliage_typen, foliage_gewaehlt]:
		if liste.has(alt):
			liste[liste.find(alt)] = foliage_aktiv
	if is_instance_valid(_terrain):
		_terrain.baue_neu()


func _waehle_foliage(bild: bool, danach: Callable, mehrere := true) -> void:
	var fertig := func(pfade: PackedStringArray) -> void:
		var dateien := []
		for pfad in pfade:
			var r := load(pfad)
			if bild and r is Texture2D:
				if _schalte_mipmaps_ein(pfad):
					r = load(pfad)
				var inhalt: Image = r.get_image().duplicate() if r.get_image() else null
				if inhalt and (not inhalt.is_compressed() or inhalt.decompress() == OK) and inhalt.detect_alpha() == Image.ALPHA_NONE:
					_melde("%s hat keinen durchsichtigen Hintergrund und erscheint als Rechteck." % pfad.get_file())
				dateien.append(r)
			elif not bild and r is PackedScene:
				var vorlage := Vorlage.new(r)
				for hinweis in vorlage.pruefe(false, false):
					_melde("%s %s." % [pfad.get_file(), hinweis], vorlage.meshes.is_empty())
				if vorlage.dreiecke() > 500:
					_melde("%s hat %d Dreiecke. Für dichten Bewuchs sind höchstens 200 ratsam." % [pfad.get_file(), vorlage.dreiecke()])
				if vorlage.meshes:
					dateien.append(r)
			else:
				_melde("%s passt hier nicht." % pfad.get_file(), true)
		if dateien:
			danach.call(dateien)
	if bild:
		_oeffne_dialog("Bilder mit durchsichtigem Hintergrund wählen", mehrere, "*.png, *.webp, *.tga, *.svg", "Bilder", fertig)
	else:
		_oeffne_dialog("Kleine Pflanzenmodelle wählen", mehrere, "*.tscn, *.scn, *.glb, *.gltf", "Szenen und Modelle", fertig)


func _erstelle_foliage(dateien: Array, bild: bool) -> void:
	var f := TerrainFoliageTyp.new()
	var stamm: String = dateien[0].resource_path.get_file().get_basename()
	f.name = stamm.capitalize()
	if bild:
		f.bilder.assign(dateien)
	else:
		f.modelle.assign(dateien)
	DirAccess.make_dir_recursive_absolute(TerrainFoliageTyp.EIGENE)
	var ziel := "%s/%s.tres" % [TerrainFoliageTyp.EIGENE, stamm]
	var nr := 2
	while FileAccess.file_exists(ziel):
		ziel = "%s/%s_%d.tres" % [TerrainFoliageTyp.EIGENE, stamm, nr]
		nr += 1
	if speichere(f, ziel):
		foliage_aktiv = load(ziel)
		foliage_gewaehlt = [foliage_aktiv] as Array[TerrainFoliageTyp]
		lade_typen()

#endregion


## Auswahl fuer den Streupinsel, mehrere moeglich.
func _zeige_streuen() -> void:
	for am_hang: bool in [false, true]:
		if am_hang:
			_optionen.add_child(_ueberschrift("Für Abhänge"))
		for t in _typen:
			if t.art != TerrainObjektTyp.Art.EINZELN or t.am_hang() != am_hang:
				continue
			_haken(t.name, "Abstand etwa %s m" % String.num(t.abstand, 1).replace(".", ","), streu_typen.has(t), func(an: bool) -> void:
				if an:
					streu_typen.append(t)
				else:
					streu_typen.erase(t))
	var neu := Button.new()
	neu.text = "+ Eigener Typ …"
	neu.tooltip_text = "Eigene Modelle zum Verstreuen, z. B. Pilze, Muscheln oder Baumstümpfe. Mehrere werden gemischt."
	neu.pressed.connect(func() -> void: _waehle_modelle("Modelle zum Verstreuen", true, func(pfade: PackedStringArray) -> void: _erstelle_typ(pfade, true)))
	_optionen.add_child(neu)
	var haengend := Button.new()
	haengend.text = "+ Eigener Typ für Abhänge …"
	haengend.tooltip_text = "Eigene Modelle, die aus einer Wand wachsen. +Z des Modells muss vom Hang weg zeigen.\nFür anliegende Pflanzen wie Efeu danach bei Reihen unter „Weitere Einstellungen …“ den Standort umstellen."
	haengend.pressed.connect(func() -> void: _waehle_modelle("Modelle für Abhänge", true, func(pfade: PackedStringArray) -> void: _erstelle_typ(pfade, true, true)))
	_optionen.add_child(haengend)
	_haken("Nur wo es passt", "Lässt Wege und Wasser frei. An Abhängen ab etwa 37° wachsen nur die Typen für Abhänge, alle anderen nur auf flacherer Wiese, Waldboden und Sand.", nur_passend, func(w: bool) -> void: nur_passend = w)


#region Spawn-Zonen

## Umschalter zwischen Malen und Radieren.
func _zeige_malen_oder_radieren(symbol: String, tipp_malen: String, tipp_radieren: String) -> void:
	var wahl := HBoxContainer.new()
	var gruppe := ButtonGroup.new()
	for weg: bool in [false, true]:
		var k := Button.new()
		k.text = "Radieren" if weg else "Malen"
		k.icon = _symbol("radierer" if weg else symbol)
		k.add_theme_constant_override(&"icon_max_width", int(18 * EditorInterface.get_editor_scale()))
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.toggle_mode = true
		k.button_group = gruppe
		k.button_pressed = weg == zonen_radieren
		k.tooltip_text = tipp_radieren if weg else tipp_malen
		k.pressed.connect(func() -> void:
			zonen_radieren = weg
			einstellung_geaendert.emit())
		_markiere_auswahl(k)
		wahl.add_child(k)
	_optionen.add_child(wahl)


## Liste mit Farbe, Name und Muelltonne. "waehle_" bekommt den angeklickten Eintrag.
func _zeige_zonenliste(eintraege: Array, gewaehlt: Resource, tipp_weg: String, waehle_: Callable) -> void:
	if eintraege.is_empty():
		return
	var liste := Tree.new()
	liste.hide_root = true
	liste.scroll_vertical_enabled = false
	liste.scroll_horizontal_enabled = false
	liste.allow_search = false
	_optionen.add_child(liste)
	var wurzel := liste.create_item()
	for z: Resource in eintraege:
		var bild := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		bild.fill(z.farbe)
		var eintrag := liste.create_item(wurzel)
		eintrag.set_text(0, z.name)
		eintrag.set_icon(0, ImageTexture.create_from_image(bild))
		eintrag.set_metadata(0, z)
		eintrag.add_button(0, get_theme_icon(&"Remove", &"EditorIcons"), -1, false, tipp_weg)
		if z == gewaehlt:
			eintrag.select(0)
	liste.item_selected.connect(func() -> void:
		waehle_.call(liste.get_selected().get_metadata(0))
		zonen_radieren = false
		_zeige_optionen.call_deferred())
	# Erst nach dem Klick, denn beim Loeschen baut sich die Liste neu auf.
	liste.button_clicked.connect(func(eintrag: TreeItem, _spalte: int, _id: int, _maus: int) -> void:
		zone_weg_gewuenscht.emit.call_deferred(eintrag.get_metadata(0)))


func _zeige_zonen() -> void:
	_zeige_malen_oder_radieren("zone", "Malt die gewählte Zone.", "Entfernt jede Zone unter dem Pinsel. Geht auch mit Umschalt beim Malen.")
	_zeige_zonenliste(_zonen, zone, "Zone löschen, auch alles, was damit gemalt ist.\nRückgängig holt sie zurück.", func(z: TerrainSpawnZone) -> void: zone = z)
	var neu := Button.new()
	neu.text = "+ Neue Zone …"
	neu.tooltip_text = "Szenen der Monster wählen, die hier leben sollen."
	neu.pressed.connect(func() -> void: _waehle_monster("Monster für die neue Zone", _erstelle_zone))
	_optionen.add_child(neu)
	if zone == null:
		return
	_optionen.add_child(_ueberschrift("Zone: " + zone.name))
	var feld := LineEdit.new()
	feld.text = zone.name
	var gemeint := zone
	var fertig := func(_text := "") -> void:
		var text := feld.text.strip_edges()
		if text and text != gemeint.name:
			zone_gewuenscht.emit(gemeint, &"name", text)
	feld.text_submitted.connect(fertig)
	feld.focus_exited.connect(fertig)
	_optionen.add_child(_zeile("Name", feld))
	for i in zone.monster.size():
		_zeige_monster(i)
	var dazu := Button.new()
	dazu.text = "+ Monster hinzufügen …"
	dazu.pressed.connect(func() -> void: _waehle_monster("Monster hinzufügen", func(pfade: PackedStringArray) -> void:
		var liste := gemeint.monster.duplicate()
		liste.append_array(_lade_monster(pfade))
		zone_gewuenscht.emit(gemeint, &"monster", liste)))
	_optionen.add_child(dazu)
	_regler("Anzahl", 1, 40, 1, zone.hoechstens, "", func(w: float) -> void: zone_gewuenscht.emit(gemeint, &"hoechstens", int(w))).tooltip_text = "So viele sind höchstens gleichzeitig rund um den Spieler da."
	_regler("Nachschub", 0, 120, 1, zone.nachschub, "s", func(w: float) -> void: zone_gewuenscht.emit(gemeint, &"nachschub", w)).tooltip_text = "Wartezeit, bis für ein besiegtes oder vom Spiel entferntes Monster ein neues kommt."
	_haken("Von Anfang an gefüllt", "Beim Spielstart steht die volle Anzahl schon über die ganze Zone verteilt da, auch direkt vor der Figur.\nDie Monster bleiben, egal wie weit sie weg ist. Für besiegte kommt weiter Nachschub, aber nicht vor ihren Augen.", zone.von_anfang_an,
			func(w: bool) -> void: zone_gewuenscht.emit(gemeint, &"von_anfang_an", w))
	var mehr := Button.new()
	mehr.text = "Weitere Einstellungen …"
	mehr.tooltip_text = "Farbe, Entfernungen, Gruppengröße und Platzbedarf im Inspektor ändern."
	mehr.pressed.connect(func() -> void: EditorInterface.inspect_object(gemeint, "", true))
	_optionen.add_child(mehr)


func _zeige_monster(i: int) -> void:
	var z := zone
	var e := z.monster[i]
	if e == null:
		return
	var zeile := HBoxContainer.new()
	var l := Label.new()
	l.text = (e.szene.resource_path.get_file().get_basename().capitalize() if e.szene else "(fehlt)") + (" ~" if e.im_wasser else "")
	l.tooltip_text = "Erscheint auf dem Wasser" if e.im_wasser else "Erscheint an Land"
	l.mouse_filter = MOUSE_FILTER_PASS
	l.clip_text = true
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	zeile.add_child(l)
	var haeufig := SpinBox.new()
	haeufig.min_value = 0.5
	haeufig.max_value = 10.0
	haeufig.step = 0.5
	haeufig.value = e.haeufigkeit
	haeufig.tooltip_text = "Häufigkeit: 10 kommt zehnmal so oft wie 1."
	haeufig.value_changed.connect(func(w: float) -> void: _aendere_monster(z, i, &"haeufigkeit", w))
	zeile.add_child(haeufig)
	var wasser := _kleiner_knopf("Node3D", "An Land oder auf dem Wasser", func() -> void:
		_aendere_monster(z, i, &"im_wasser", not e.im_wasser)
		zeige_spaeter())
	wasser.icon = _symbol("see" if e.im_wasser else "hoeher")
	wasser.add_theme_constant_override(&"icon_max_width", int(16 * EditorInterface.get_editor_scale()))
	zeile.add_child(wasser)
	zeile.add_child(_kleiner_knopf("Remove", "Aus der Zone entfernen", func() -> void:
		var liste := z.monster.duplicate()
		liste.remove_at(i)
		zone_gewuenscht.emit(z, &"monster", liste)))
	_optionen.add_child(zeile)


## Ersetzt den Eintrag durch eine geaenderte Kopie, damit Rueckgaengig funktioniert.
func _aendere_monster(z: TerrainSpawnZone, i: int, was: StringName, wert: Variant) -> void:
	var liste := z.monster.duplicate()
	liste[i] = liste[i].duplicate()
	liste[i].set(was, wert)
	if was == &"im_wasser" and wert:
		liste[i].platz = maxf(liste[i].platz, 2.0)
	zone_gewuenscht.emit(z, &"haeufigkeit" if was == &"haeufigkeit" else &"monster", liste)


func _waehle_monster(titel: String, danach: Callable) -> void:
	_oeffne_dialog(titel, true, "*.tscn, *.scn, *.glb, *.gltf", "Monster-Szenen", danach)


func _lade_monster(pfade: PackedStringArray) -> Array[TerrainSpawnEintrag]:
	var aus: Array[TerrainSpawnEintrag] = []
	for pfad in pfade:
		var szene := load(pfad) as PackedScene
		if szene == null or not ClassDB.is_parent_class(szene.get_state().get_node_type(0) if szene.get_state().get_node_type(0) else &"Node3D", &"Node3D"):
			_melde("%s ist keine 3D-Szene." % pfad.get_file(), true)
			continue
		var e := TerrainSpawnEintrag.new()
		e.szene = szene
		aus.append(e)
	return aus


func _erstelle_zone(pfade: PackedStringArray) -> void:
	var z := TerrainSpawnZone.new()
	z.monster = _lade_monster(pfade)
	if z.monster.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ZONEN)
	var nr := 1
	# Geloeschte Zonen leben fuer Rueckgaengig weiter und behalten ihren Pfad.
	while FileAccess.file_exists("%s/zone_%d.tres" % [ZONEN, nr]) or ResourceLoader.has_cached("%s/zone_%d.tres" % [ZONEN, nr]):
		nr += 1
	z.name = "Zone %d" % nr
	z.farbe = ZONEN_FARBEN[(nr - 1) % ZONEN_FARBEN.size()]
	var ziel := "%s/zone_%d.tres" % [ZONEN, nr]
	if speichere(z, ziel):
		zone = load(ziel)
		zonen_radieren = false
		lade_typen()

#endregion

#region Gebiete

func _zeige_gebiete() -> void:
	_zeige_malen_oder_radieren("gebiet", "Malt das gewählte Gebiet.", "Entfernt das gewählte Gebiet unter dem Pinsel, andere bleiben. Geht auch mit Umschalt beim Malen.")
	_zeige_zonenliste(_gebiete, gebiet, "Gebiet löschen, auch alles, was damit gemalt ist.\nRückgängig holt es zurück.", func(g: TerrainGebiet) -> void:
		gebiet = g
		gebiet_gewaehlt.emit())
	var neu := HBoxContainer.new()
	for art: int in [TerrainGebiet.Art.STADT, TerrainGebiet.Art.ROUTE, TerrainGebiet.Art.EREIGNIS]:
		var k := Button.new()
		k.text = "+ " + GEBIET_ARTEN[art][0]
		k.tooltip_text = ["Ort mit Namen und eigener Musik.", "Weg oder Landschaft zwischen den Orten.", "Stelle, die beim Betreten ein Ereignis auslöst. Sie darf mitten in einer Stadt liegen."][art]
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void: _erstelle_gebiet(art as TerrainGebiet.Art))
		neu.add_child(k)
	_optionen.add_child(neu)
	if gebiet == null:
		return
	var g := gebiet
	_optionen.add_child(_ueberschrift("Gebiet: " + g.name))
	_optionen.add_child(_zeile("Name", _textfeld(g.name, "Den Namen bekommt dein Spiel mit, zum Beispiel für eine Einblendung.", func(text: String) -> void:
		if text:
			gebiet_gewuenscht.emit(g, &"name", text))))
	var farbe := ColorPickerButton.new()
	farbe.color = g.farbe
	farbe.edit_alpha = false
	farbe.custom_minimum_size.y = 28 * EditorInterface.get_editor_scale()
	farbe.popup_closed.connect(func() -> void:
		if farbe.color != g.farbe:
			gebiet_gewuenscht.emit(g, &"farbe", farbe.color)
			zeige_spaeter())
	_optionen.add_child(_zeile("Farbe", farbe))
	var kasten := HBoxContainer.new()
	var musik := Button.new()
	musik.text = g.musik.resource_path.get_file() if g.musik else "Wählen …"
	musik.clip_text = true
	musik.size_flags_horizontal = SIZE_EXPAND_FILL
	musik.tooltip_text = "Spielt, solange die Figur im Gebiet ist. Leer: Es zählt die Musik eines Gebiets darunter, sonst die Grundmusik der Karte."
	musik.pressed.connect(func() -> void:
		_oeffne_dialog("Musik wählen", false, "*.ogg, *.mp3, *.wav, *.tres, *.res", "Musik", func(pfade: PackedStringArray) -> void:
			var klang := load(pfade[0]) as AudioStream
			if klang:
				gebiet_gewuenscht.emit(g, &"musik", klang)
			else:
				_melde("%s ist keine Musikdatei." % pfade[0].get_file(), true)))
	kasten.add_child(musik)
	if g.musik:
		kasten.add_child(_kleiner_knopf("Remove", "Ohne eigene Musik", func() -> void: gebiet_gewuenscht.emit(g, &"musik", null)))
	_optionen.add_child(_zeile("Musik", kasten))
	if g.musik:
		_regler("Lautstärke", -40.0, 12.0, 0.5, g.lautstaerke, "dB", func(w: float) -> void: gebiet_gewuenscht.emit(g, &"lautstaerke", w))
		_regler("Blende", 0.0, 10.0, 0.1, g.ueberblendung, "s", func(w: float) -> void: gebiet_gewuenscht.emit(g, &"ueberblendung", w)).tooltip_text = "So lange dauert der Wechsel zu dieser Musik."
	_optionen.add_child(_zeile("Ereignis", _textfeld(String(g.ereignis), "Dieses Stichwort meldet das Signal gebiet_ereignis beim Betreten, z. B. „wache_spricht“. Leer: kein Ereignis.", func(text: String) -> void: gebiet_gewuenscht.emit(g, &"ereignis", StringName(text)))))
	if g.ereignis:
		_haken("Nur beim ersten Mal", "Löst je Spielstand nur einmal aus. Damit das nach dem Laden so bleibt, TerrainWelt.erledigte_ereignisse mitspeichern.", g.einmalig, func(w: bool) -> void: gebiet_gewuenscht.emit(g, &"einmalig", w))
	var mehr := Button.new()
	mehr.text = "Weitere Einstellungen …"
	mehr.tooltip_text = "Art, Rang bei Überlappung und eigene Eigenschaften im Inspektor ändern."
	mehr.pressed.connect(func() -> void: EditorInterface.inspect_object(g, "", true))
	_optionen.add_child(mehr)


## Eingabefeld, das erst mit Enter oder beim Verlassen gilt, und nur, wenn sich etwas geaendert hat.
func _textfeld(text: String, tipp: String, setze: Callable) -> LineEdit:
	var feld := LineEdit.new()
	feld.text = text
	feld.tooltip_text = tipp
	var stand := [text]
	var fertig := func(_text := "") -> void:
		var neu := feld.text.strip_edges()
		if neu != stand[0]:
			stand[0] = neu
			setze.call(neu)
	feld.text_submitted.connect(fertig)
	feld.focus_exited.connect(fertig)
	return feld


func _erstelle_gebiet(art: TerrainGebiet.Art) -> void:
	var angaben: Array = GEBIET_ARTEN[art]
	var stamm := "%s/%s" % [TerrainGebiet.EIGENE, String(angaben[0]).to_lower()]
	DirAccess.make_dir_recursive_absolute(TerrainGebiet.EIGENE)
	var nr := 1
	# Geloeschte Gebiete leben fuer Rueckgaengig weiter und behalten ihren Pfad.
	while FileAccess.file_exists("%s_%d.tres" % [stamm, nr]) or ResourceLoader.has_cached("%s_%d.tres" % [stamm, nr]):
		nr += 1
	var g := TerrainGebiet.new()
	g.art = art
	g.name = "%s %d" % [angaben[0], nr]
	g.farbe = angaben[1 + (nr - 1) % 3]
	if art == TerrainGebiet.Art.EREIGNIS:
		g.ereignis = StringName("ereignis_%d" % nr)
	var ziel := "%s_%d.tres" % [stamm, nr]
	if speichere(g, ziel):
		gebiet = load(ziel)
		zonen_radieren = false
		lade_typen()
		gebiet_gewaehlt.emit()

#endregion

#region Linien

func _zeige_linie() -> void:
	_linie_neu = {}
	var text := Label.new()
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if linie == null:
		text.text = "Klick eine der farbigen Linien an." if linien_zahl else "Auf dieser Karte gibt es noch keine. Nur Linien, die ab jetzt gezogen werden, lassen sich nachträglich ändern."
		_optionen.add_child(text)
		return
	var e := linie.einstellungen
	_optionen.add_child(_ueberschrift(["Fluss", "Straße", "Sprungkante"][linie.art]))
	if linie.art != TerrainLinie.Art.KANTE:
		_regler("Breite", 1.0, 40.0, 0.5, linie.radius() * 2.0, "m", func(w: float) -> void: _aendere_linie(&"radius", w * 0.5), true)
	match linie.art:
		TerrainLinie.Art.FLUSS:
			var hoechstens: float = Pinsel.MAX_TIEFE[TerrainDaten.Wasserart.FLUSS]
			if e[&"tiefe_modus"] == Pinsel.Tiefe.VON_BIS:
				_regler("Von", Pinsel.MIN_TIEFE, hoechstens, 0.5, e[&"tiefe_von"], "m", func(w: float) -> void: _aendere_linie(&"tiefe_von", w))
				_regler("Bis", Pinsel.MIN_TIEFE, hoechstens, 0.5, e[&"tiefe_bis"], "m", func(w: float) -> void: _aendere_linie(&"tiefe_bis", w))
			else:
				_regler("Tiefe", Pinsel.MIN_TIEFE, hoechstens, 0.5, e[&"tiefe"], "m", func(w: float) -> void: _aendere_linie(&"tiefe", w))
			_regler("Strömung", 0.0, 4.0, 0.1, e[&"stroemung"], "m/s", func(w: float) -> void: _aendere_linie(&"stroemung", w))
			_haken("Ufer bleibt begehbar", "An: flacher als 45°. Aus: steiles Ufer, auch schmal sehr tief.", e[&"ufer_begehbar"], func(w: bool) -> void: _aendere_linie(&"ufer_begehbar", w))
			_haken("Sandufer", "Ein Streifen Sand rund um das Wasser. An Steilhängen wird daraus Fels.", e[&"sandufer"], func(w: bool) -> void: _aendere_linie(&"sandufer", w))
		TerrainLinie.Art.STRASSE:
			var namen := BELAEGE.duplicate()
			namen.merge(_eigene_boeden())
			_boden_wahl(namen, e[&"boden"], func(i: int) -> void: _aendere_linie(&"boden", i))
			_haken("Boden darunter ebnen", "Glättet den Boden unter der Straße.", e[&"strasse_ebnen"], func(w: bool) -> void: _aendere_linie(&"strasse_ebnen", w))
		TerrainLinie.Art.KANTE:
			_regler("Höhe", 0.5, 2.0, 0.1, e[&"kanten_hoehe"], "m", func(w: float) -> void: _aendere_linie(&"kanten_hoehe", w))
			var drehen := Button.new()
			drehen.text = "Richtung umdrehen"
			drehen.pressed.connect(func() -> void: _aendere_linie(&"umkehren", not linie.einstellungen[&"umkehren"]))
			_optionen.add_child(drehen)
	if linie.art != TerrainLinie.Art.KANTE:
		var neu := Button.new()
		neu.text = "An Gelände anpassen"
		neu.icon = get_theme_icon(&"Reload", &"EditorIcons")
		neu.tooltip_text = "Zieht die Linie auf demselben Weg noch einmal, zum Beispiel nachdem du dort einen Berg gestempelt hast."
		neu.pressed.connect(func() -> void: linie_gewuenscht.emit({}))
		_optionen.add_child(neu)
	var weg := Button.new()
	weg.text = "Linie löschen"
	weg.icon = get_theme_icon(&"Remove", &"EditorIcons")
	weg.tooltip_text = "Der Boden darunter wird wieder, wie er vorher war."
	weg.pressed.connect(func() -> void: linie_weg_gewuenscht.emit())
	_optionen.add_child(weg)


## Sammelt kurz, damit nicht jeder Zwischenwert eines Reglers den ganzen Fluss neu zeichnet.
func _aendere_linie(was: StringName, wert: Variant) -> void:
	_linie_neu[was] = wert
	if _linie_uhr == null:
		_linie_uhr = Timer.new()
		_linie_uhr.one_shot = true
		_linie_uhr.timeout.connect(func() -> void:
			var neu := _linie_neu
			_linie_neu = {}
			if neu and linie:
				linie_gewuenscht.emit(neu))
		add_child(_linie_uhr)
	_linie_uhr.start(0.35)

#endregion

#region Anschluss

func _zeige_anschluss() -> void:
	var gruppe := ButtonGroup.new()
	var raster := GridContainer.new()
	raster.columns = 2
	for i in 4:
		var k := Button.new()
		k.text = SEITEN[i]
		k.toggle_mode = true
		k.button_group = gruppe
		k.button_pressed = i == seite
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			seite = i
			zeige_spaeter())
		_markiere_auswahl(k)
		raster.add_child(k)
	_optionen.add_child(raster)
	_regler("Übergang", 2.0, 30.0, 1.0, uebergang, "m", func(w: float) -> void: uebergang = w).tooltip_text = "So weit in die Karte hinein wird angeglichen."
	if not is_instance_valid(_terrain) or not _terrain.is_inside_tree():
		return
	if _terrain.zusammenhang(2).size() > 1:
		var alle := Button.new()
		alle.text = "Alle Grenzen angleichen"
		alle.tooltip_text = "Passt alle Karten, die hier zusammenhängen, in der Mitte aneinander an. Geändert wird nur, wo sie sich unterscheiden."
		alle.pressed.connect(func() -> void: grenzen_gewuenscht.emit(uebergang))
		_optionen.add_child(alle)
		_haken("Automatisch angleichen", "Malst du am Rand einer Karte, zieht die Karte daneben von selbst nach. Strg + Z nimmt beides zusammen zurück.", haelt_grenzen,
				func(an: bool) -> void: haelt_grenzen = an)
	var nachbar := _terrain.nachbar_an(seite as TerrainDaten.Seite)
	var los := Button.new()
	if nachbar:
		los.text = "An %s angleichen" % nachbar.terrain.name
		los.tooltip_text = "Passt nur den Rand dieser Karte an. Nach Änderungen am Nachbarn einfach wiederholen."
		los.pressed.connect(func() -> void: anschluss_gewuenscht.emit(seite, "", uebergang))
		_optionen.add_child(los)
		return
	los.text = "+ Neue Karte hier"
	los.tooltip_text = "Legt in dieser Szene eine zweite Karte daneben an, mit passendem Rand."
	los.pressed.connect(func() -> void: neue_karte_gewuenscht.emit(seite, uebergang))
	_optionen.add_child(los)
	var datei := Button.new()
	datei.text = "An andere Szene angleichen …"
	datei.tooltip_text = "Für Karten in getrennten Szenen, z. B. Stadt und Umland. Wähle die Kartendatei (…_karte.res) des Nachbarn."
	datei.pressed.connect(func() -> void:
		_oeffne_dialog("Karte des Nachbarn wählen", false, "*.res", "Karten", func(pfade: PackedStringArray) -> void: anschluss_gewuenscht.emit(seite, pfade[0], uebergang)))
	_optionen.add_child(datei)

#endregion


## Laedt Modelle, sortiert Unbrauchbares aus und meldet Auffaelligkeiten.
func _lade_modelle(pfade: PackedStringArray, kette: bool, schwimmt: bool, am_hang := false) -> Array[PackedScene]:
	var aus: Array[PackedScene] = []
	for pfad in pfade:
		var szene := load(pfad) as PackedScene
		if szene == null:
			_melde(pfad.get_file() + " lässt sich nicht als Szene laden.", true)
			continue
		var vorlage := Vorlage.new(szene)
		for hinweis in vorlage.pruefe(kette, schwimmt, am_hang):
			_melde("%s %s." % [pfad.get_file(), hinweis], vorlage.meshes.is_empty())
		if vorlage.meshes:
			aus.append(szene)
	return aus


func _ersetze_modell(i: int, pfad: String) -> void:
	var neu := _lade_modelle([pfad], typ.art == TerrainObjektTyp.Art.KETTE, typ.schwimmt, typ.am_hang())
	if neu:
		var liste := typ.szenen.duplicate()
		liste[i] = neu[0]
		_aendere_modelle(liste)


func _fuege_modelle_hinzu(pfade: PackedStringArray) -> void:
	var neu := _lade_modelle(pfade, typ.art == TerrainObjektTyp.Art.KETTE, typ.schwimmt, typ.am_hang())
	if neu:
		var liste := typ.szenen.duplicate()
		liste.append_array(neu)
		_aendere_modelle(liste)


func _aendere_modelle(szenen: Array[PackedScene]) -> void:
	_mache_eigen()
	modelle_gewuenscht.emit(typ, szenen)


## Mitgelieferte Typen nie im Addon-Ordner aendern, sonst gehen sie beim naechsten Update verloren.
func _mache_eigen() -> void:
	if not typ.resource_path.begins_with(MITGELIEFERT):
		return
	var kopie := typ.duplicate() as TerrainObjektTyp
	var ziel := EIGENE.path_join(typ.resource_path.get_file())
	if speichere(kopie, ziel):
		_waehle_typ(load(ziel))
		if is_instance_valid(_terrain):
			_terrain.baue_neu()
		lade_typen()


## Speichert einen Objekttyp oder ein Aussehen im Ordner fuer eigene Inhalte.
func speichere(was: Resource, ziel := "") -> bool:
	DirAccess.make_dir_recursive_absolute(EIGENE)
	var pfad := ziel if ziel else was.resource_path
	if ResourceSaver.save(was, pfad) != OK:
		_melde("%s konnte nicht gespeichert werden." % pfad, true)
		return false
	if ziel:
		EditorInterface.get_resource_filesystem().update_file(ziel)
	return true


func _erstelle_typ(pfade: PackedStringArray, zum_streuen := false, am_hang := false) -> void:
	var t := TerrainObjektTyp.new()
	var breite := 0.5
	var ketten := 0
	var szenen := _lade_modelle(pfade, false, false, am_hang)
	if szenen.is_empty():
		return
	for szene in szenen:
		var vorlage := Vorlage.new(szene)
		breite = maxf(breite, vorlage.laenge)
		if vorlage.laenge > minf(vorlage.masse.size.x, vorlage.masse.size.z) * 1.5:
			ketten += 1
	t.szenen = szenen
	if am_hang:
		t.standort = TerrainObjektTyp.Standort.HANG_AUFRECHT
	t.name = pfade[0].get_file().get_basename().capitalize()
	if ketten == szenen.size() and not zum_streuen:
		t.art = TerrainObjektTyp.Art.KETTE
	else:
		t.abstand = snappedf(breite * 0.9, 0.1)
	var stamm := EIGENE.path_join(pfade[0].get_file().get_basename())
	var ziel := stamm + ".tres"
	var nr := 2
	while FileAccess.file_exists(ziel):
		ziel = "%s_%d.tres" % [stamm, nr]
		nr += 1
	if speichere(t, ziel):
		if zum_streuen:
			streu_typen.append(load(ziel))
		else:
			_waehle_typ(load(ziel))
		lade_typen()

#endregion
