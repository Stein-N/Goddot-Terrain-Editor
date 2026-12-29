@tool
extends PanelContainer
## Werkzeugleiste links neben der 3D-Ansicht. Haelt alle Einstellungen des Pinsels.

signal werkzeug_gewechselt
signal einstellung_geaendert
signal groesse_gewuenscht(meter: int)
signal raster_gewuenscht(meter: int)
signal boden_shader_gewuenscht(fassung: int)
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
signal loesen_gewuenscht ## Der markierte Punkt soll nicht mehr an der Kreuzung haengen.
signal linie_weg_gewuenscht
signal anschluss_gewuenscht(seite: int, datei: String, uebergang: float) ## Ohne Datei zaehlt der Nachbar in der Szene.
signal neue_karte_gewuenscht(seite: int, uebergang: float)
signal grenzen_gewuenscht(uebergang: float) ## Alle zusammenhaengenden Karten aneinander anpassen.
signal modelle_gewuenscht(typ: TerrainObjektTyp, szenen: Array[PackedScene])
signal typ_gewuenscht(typ: TerrainObjektTyp, was: StringName, wert: Variant)
signal hang_gewaehlt(nr: int) ## Nummer in "haenge.liste", -1: keiner.
signal hangtextur_gewuenscht(art: int) ## Fuer den gewaehlten Abhang, -1 ist der Standard.
signal verbinden_gewuenscht ## Der naechste Klick auf eine Linie haengt sie an die markierte an.

const Pinsel := preload("terrain_pinsel.gd")
const Pinselform := preload("terrain_pinselform.gd")
const Vorlage := preload("terrain_vorlage.gd")
const Import := preload("terrain_import.gd")
const Vorschau := preload("terrain_vorschau.gd")
const Haenge := preload("terrain_haenge.gd")
const Aktualisierung := preload("aktualisierung.gd")
const W := Pinsel.Werkzeug
const EIGENE := TerrainObjektTyp.EIGENE
const MITGELIEFERT := TerrainObjektTyp.MITGELIEFERT

const REIHE := "\nStrg: gerade Linie.\nStrg + Umschalt: in 45°-Schritten."
const K := TerrainObjektTyp.Kategorie
## Werkzeuge, die etwas aus einer Kategorie als Reihe setzen -> [Kategorie, Text fuer "neu", Wort fuer den Dialog].
const REIHEN := {
	W.STEG: [K.STEG, "+ Eigener Steg …", "den Steg"],
	W.BRUECKE: [K.BRUECKE, "+ Eigene Brücke …", "die Brücke"],
	W.MAUER: [K.MAUER, "+ Eigene Mauer …", "die Mauer"],
	W.BAUM: [K.BAUM, "+ Eigener Baum …", "den Baum"],
	W.BUSCH: [K.BUSCH, "+ Eigener Busch …", "den Busch"],
	W.PFLANZE: [K.PFLANZE, "+ Eigene Pflanze …", "die Pflanze"],
	W.OBJEKT: [K.SONSTIGES, "+ Eigenes Objekt …", "das Objekt"],
}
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
	W.BODEN: ["Bemalen", "boden", "Malt den gewählten Boden. Steile Hänge werden von selbst zu Fels, auch darauf lässt sich malen.\nUmschalt: zurück zu Wiese, am Abhang zurück zu Fels.", 5, 100],
	W.STRASSE: ["Straße", "strasse", "Weg ziehen und loslassen.\nStrg: gerade Linie.\nStrg + Umschalt: in 45°-Schritten.", 3, 0],
	W.HANGTEXTUR: ["Hangtextur", "hangtextur", "Gibt einem ganzen Abhang eine Textur. Im Gelände anklicken oder in der Liste wählen, dann die Textur.\nFeinheiten malst du mit „Bemalen“ und „Tönung“ direkt darauf.", 0, 0],
	W.MAUER: ["Mauern", "mauer", "Mauern und Zäune. Linie oder Kurve ziehen und loslassen, in Kurven biegen sie sich mit." + REIHE, 0, 0],
	W.STEG: ["Stege", "steg", "Vom Ufer aufs Wasser ziehen und loslassen. Der Steg liegt knapp über dem Wasser und an Land auf dem Boden." + REIHE, 0, 0],
	W.BRUECKE: ["Brücken", "bruecke", "Von einem Ufer zum anderen ziehen und loslassen. Die Brücke spannt sich zwischen beiden Enden." + REIHE, 0, 0],
	W.BAUM: ["Bäume", "baum", "Setzt einzelne Bäume genau an die Maus. Mit gedrückter Maustaste lässt er sich noch verschieben, Loslassen setzt ihn.\nStrg + Mausrad: Größe. Strg + Umschalt + Mausrad: drehen.\nUmschalt: den nächsten Baum entfernen.\nEinen Wald malst du mit „Streuen“.", 0, 0],
	W.BUSCH: ["Büsche", "busch", "Klicken setzt einen Busch, Ziehen eine Reihe. Hecken schließen lückenlos an." + REIHE, 0, 0],
	W.PFLANZE: ["Blumen", "pflanze", "Blumen und kleine Pflanzen. Klicken setzt eine, Ziehen eine Reihe. Ganze Wiesen malst du mit „Foliage“." + REIHE, 0, 0],
	W.OBJEKT: ["Objekte", "objekt", "Steine und alles, was sonst nirgends hineinpasst, zum Beispiel Laternen. Klicken setzt eines, Ziehen eine Reihe." + REIHE, 0, 0],
	W.GRAS: ["Gras", "gras", "Malt Gras, das sich im Wind wiegt und der Figur ausweicht, vom kurzen Rasen bis zur hohen Wiese. Nochmal darübermalen ändert vorhandenes. Dein Spiel kann abfragen, ob jemand in hohem Gras steht.\nUmschalt: entfernen.", 4, 0],
	W.RADIERER: ["Radierer", "radierer", "Entfernt Hecken, Bäume, Zäune, Foliage, Aufkleber und Gras.", 4, 0],
	W.SEE: ["See", "see", "Malt Wasser und gräbt das Becken gleich mit. Im Wasser ansetzen vergrößert ihn. „Teich“ hat steile Felswände und einen dunklen Grund.\nUmschalt: zuschütten.\nStrg: Ufer glätten.", 10, 0],
	W.FLUSS: ["Fluss", "fluss", "Flusslauf ziehen und loslassen. Das Wasser fließt von selbst zum tieferen Ende. An steilen Abbrüchen entsteht ein Wasserfall.\nStrg: gerade Linie.", 5, 0],
	W.FOLIAGE: ["Foliage", "foliage", "Malt dichten Bewuchs wie Blumenwiesen, kurzes Gras oder Farn. Mehrere anklicken mischt sie.\nUmschalt: gewählte entfernen.", 8, 60],
	W.MEER: ["Meer", "meer", "Malt Meer mit flachem Sandstrand. Alle Teile einer Karte stehen gleich hoch. Den Kartenrand übermalen, dann geht es dort offen weiter.\nUmschalt: zuschütten.\nStrg: Ufer glätten.", 30, 0],
	W.UFER: ["Ufer glätten", "ufer", "Rundet harte Ecken, Spitzen und Kerben am Ufer von Flüssen, Seen und Meer, zum Beispiel wo ein Fluss mündet. Ein großer Pinsel rundet weiter, noch einmal darüberfahren macht es weicher.", 8, 100],
	W.AUFKLEBER: ["Aufkleber", "aufkleber", "Klebt Moos, Risse, Laub, Spuren und eigene Bilder auf Boden, Felsen, Mauern und Modelle. Klicken setzt einen, Ziehen eine Spur.\nUmschalt: entfernen.", 1.2, 0],
	W.TOENUNG: ["Tönung", "toenung", "Färbt den Boden heller, dunkler oder bunt, sein Muster bleibt sichtbar.\nUmschalt: zurück zur normalen Farbe.", 8, 50],
	W.STREUEN: ["Streuen", "streuen", "Verteilt einzelne größere Dinge wie Steine und Büsche locker auf der Fläche. Mehrere auswählen mischt sie. Typen für Abhänge wachsen nur dort, wo es steil ist.\nUmschalt: gewählte entfernen.", 8, 50],
	W.ZONE: ["Spawn-Zone", "zone", "Male, wo Monster sichtbar umherlaufen. Im Spiel ist die Zone unsichtbar.\nUmschalt: entfernen.", 12, 0],
	W.GEBIET: ["Gebiet", "gebiet", "Markiert Städte, Routen und Stellen für Ereignisse. Dein Spiel erfährt, wenn die Figur hinein- oder hinausgeht, und auf Wunsch wechselt die Musik. Gebiete dürfen sich überlappen.\nUmschalt: gewähltes entfernen.", 16, 0],
	W.LINIE: ["Linie ändern", "linie", "Fluss, Straße, Mauer, Hecke, Steg oder Brücke anklicken und Punkte ziehen. Ein markierter Punkt bekommt Achsen: X und Z verschieben, Y hebt und senkt. Strg rastet ein.\nAuf die Linie ziehen setzt einen neuen Punkt. Entf: Punkt löschen, ohne Punkt die ganze Linie.\nMit „Verbinden“ werden zwei Linien derselben Art zu einer.", 0, 0],
	W.ANSCHLUSS: ["Anschließen", "anschluss", "Verbindet zwei Karten nahtlos. Höhen, Wege und Wasser werden am Rand angeglichen.", 0, 0],
}
const GRUPPEN := {
	"": [W.AUSWAHL, W.RADIERER, W.LINIE],
	"Gelände": [W.HOEHER, W.TIEFER, W.GLAETTEN, W.EBNEN, W.PLATEAU, W.RAMPE, W.HANG],
	"Boden": [W.BODEN, W.HANGTEXTUR, W.STRASSE, W.MAUER],
	"Wasser": [W.FLUSS, W.SEE, W.MEER, W.UFER, W.STEG, W.BRUECKE],
	"Pflanzen": [W.BAUM, W.BUSCH, W.PFLANZE, W.STREUEN, W.FOLIAGE, W.GRAS],
	"Details": [W.AUFKLEBER, W.TOENUNG, W.OBJEKT],
	"Welt": [W.GEBIET, W.ZONE, W.ANSCHLUSS],
}
## Form des Abhang-Pinsels -> [Name, Erklaerung]
const HANG := {
	Pinsel.Hang.VORSPRUNG: ["Vorsprung", "Zeichnet eine ebene Nase in den Hang, auf der man stehen kann. Sie bleibt auf der Höhe, an der du ansetzt.\nUmschalt: Nische in den Hang graben.\nStrg: glätten."],
	Pinsel.Hang.AUSBEULEN: ["Ausbeulen", "Schiebt den Hang nach außen, solange du die Maustaste hältst. Fuß und Oberkante bleiben gleich hoch.\nUmschalt: eindrücken.\nStrg: glätten."],
	Pinsel.Hang.STEILER: ["Steiler", "Macht aus einem sanften Hang eine steile Wand, solange du die Maustaste hältst. Setz in der Mitte des Hangs an.\nUmschalt: weicher.\nStrg: glätten."],
	Pinsel.Hang.ZERKLUEFTEN: ["Zerklüften", "Gibt glatten Wänden Rippen und Rinnen. Ebener Boden bleibt, wie er ist.\nUmschalt: weicher.\nStrg: glätten."],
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
var hang_textur := 0 ## Deren Einstellungen zeigt die Leiste.
var haenge: Haenge ## Die Abhaenge der Karte, nur beim Werkzeug "Hangtextur".
var hang_nr := -1 ## Der gewaehlte in "haenge.liste".
var als_flaeche := false ## Statt zu malen wird eine Flaeche aufgezogen.
var flaechen_hoehe := 2.0
var flaechen_rand := 3.0
var unruhe := 40.0 ## In Prozent.
var hang_uebergang := 2.0
var eckig := false
var zonen_radieren := false
var linie: TerrainLinie ## Die markierte Linie beim Werkzeug "Linie aendern".
var linien_zahl := 0
var linien_punkt := -1 ## Der markierte Punkt darauf.
var linien_am_punkt := 0 ## So viele Linien haengen dort zusammen.
var verbindet := false ## Der naechste Klick auf eine Linie haengt sie an die markierte an.
var _linie_neu := {} ## Geaenderte Einstellungen, die noch nicht angewendet sind.
var _linie_uhr: Timer
var gras_modell: TerrainGrasTyp ## Fertiges Modell statt gezeichneter Halme, null: Halme.
var modell_dichte := 5.0 ## Je Quadratmeter.
var modell_hoehe := 0.5
var modell_breite := 100.0 ## In Prozent.
var _gras_typen: Array[TerrainGrasTyp] = []
var gras_halme := TerrainDaten.GRAS_HALME
var gras_bueschel := TerrainDaten.GRAS_BUESCHEL
var gras_hoehe := TerrainDaten.GRAS_HOEHE
var gras_breite := TerrainDaten.GRAS_BREITE
var baum_groesse := 100.0 ## In Prozent.
var baum_drehung := 0.0 ## In Grad.
var baum_wuerfelt := true ## Jeder Baum wird etwas anders gross und gedreht.
var baum_modell := 0 ## Welches Modell der naechste bekommt, erst beim Anzeigen auf ihre Zahl gekuerzt.
var _baum_faktor := 1.0
var strasse_ebnen := true
var strasse_ungenau := 0.0 ## In Prozent.
var auch_boden := false
## Tiefe je Wasserart: Modus, fester Wert, Bereich und Schwankung in Prozent.
var tiefen := {
	W.FLUSS: { modus = 0, tiefe = 1.5, von = 1.0, bis = 3.0, schwankung = 25.0, begehbar = true, stroemung = 1.0 },
	W.SEE: { modus = 0, tiefe = 3.0, von = 1.0, bis = 8.0, schwankung = 25.0, begehbar = true },
	W.MEER: { modus = 2, tiefe = 12.0, von = 4.0, bis = 20.0, schwankung = 25.0, begehbar = true },
}
var sandufer := true
## Der See als Teich, mit eigener Tiefe.
var teich := false
var teich_klar := true
var teich_rand := 0.6
var teich_grund := Pinsel.Grund.SCHLAMM
var teich_tiefe := { modus = 0, tiefe = 1.5, von = 1.0, bis = 3.0, schwankung = 25.0, begehbar = false }
var foliage_gewaehlt: Array[TerrainFoliageTyp] = []
var foliage_aktiv: TerrainFoliageTyp ## Dessen Einstellungen die Leiste zeigt.
var typ: TerrainObjektTyp
var _reihentyp := {} ## Jedes Reihen-Werkzeug merkt sich seinen Typ.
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
var _dichte_hinweis: Label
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
var _shader: OptionButton
var _kopie: Button
var _update: Aktualisierung
var _import := Import.new()
var _assets: VBoxContainer ## Meldet neue Dateien und Fehler aus dem Asset-Ordner, sonst unsichtbar.
var _assets_offen := false
var _assets_zeit := 0 ## Wann die cfg zuletzt geaendert wurde.
var _assets_gemeldet := ["", ""] ## Fehler und neue Dateien, die schon als Meldung kamen.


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

	_assets = VBoxContainer.new()
	_assets.visible = false
	spalte.add_child(_assets)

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
			k.tooltip_text = INFO[w][2] if INFO[w][2] else "Vorsprünge in einen Abhang zeichnen, ihn ausbeulen, steiler machen oder zerklüften."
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
	_shader = OptionButton.new()
	for name_: String in ["Automatisch", "Voll", "Schnell (Handy)"]:
		_shader.add_item(name_)
	_shader.item_selected.connect(boden_shader_gewuenscht.emit)
	_shader.tooltip_text = "Womit der Boden gezeichnet wird, hier und im Spiel, für alle Karten der Szene.\nAutomatisch: schnell auf Android und iOS, sonst voll.\nVoll: alle Details, auf Handys viel zu langsam.\nSchnell: etwas einfacher, so sieht es auf dem Handy aus."
	spalte.add_child(_zeile("Shader", _shader))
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

	var assets := Button.new()
	assets.flat = true
	assets.text = "Eigene Assets …"
	assets.tooltip_text = "Öffnet %s.\nDort steht, welche deiner Dateien welcher Typ wird. Fehlt sie, wird sie mit einer kurzen Anleitung angelegt." % _import.cfg_pfad()
	assets.pressed.connect(_oeffne_assets)
	spalte.add_child(assets)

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
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(_pruefe_assets_spaeter)
	EditorInterface.get_resource_filesystem().resources_reimported.connect(_modelle_neu_importiert)
	# Aenderungen an der cfg meldet Godot nicht zuverlaessig, vor allem nicht aus anderen Programmen.
	var uhr := Timer.new()
	uhr.wait_time = 1.5
	uhr.autostart = true
	uhr.timeout.connect(func() -> void:
		var pfad := _import.cfg_pfad()
		if (FileAccess.get_modified_time(pfad) if FileAccess.file_exists(pfad) else 0) != _assets_zeit:
			_pruefe_assets_spaeter())
	add_child(uhr)
	_pruefe_assets_spaeter()
	lade_typen()
	_zeige_optionen()


func zeige_terrain(terrain: TerrainWelt) -> void:
	if is_instance_valid(_terrain) and _terrain.raster_geaendert.is_connected(_zeige_raster):
		_terrain.raster_geaendert.disconnect(_zeige_raster)
		_terrain.boden_shader_geaendert.disconnect(_zeige_shader)
	_terrain = terrain
	_terrain.raster_geaendert.connect(_zeige_raster)
	_terrain.boden_shader_geaendert.connect(_zeige_shader)
	_karte.select(_karte.get_item_index(terrain.daten.groesse))
	_zeige_raster()
	_zeige_shader()
	_kopie.visible = terrain.ist_geteilt()
	_zeige_optionen()


## Auch der Inspektor und Rueckgaengig koennen die Rastergroesse aendern.
func _zeige_raster() -> void:
	_raster.select(_raster.get_item_index(_terrain.raster_groesse))


func _zeige_shader() -> void:
	_shader.select(_terrain.boden_shader)


## Baut die Optionen neu auf, sobald der gerade gedrueckte Knopf fertig ist.
func zeige_spaeter() -> void:
	_zeige_optionen.call_deferred()


func waehle(w: int) -> void:
	werkzeug = w as Pinsel.Werkzeug
	nimmt_hoehe = false
	verbindet = false
	if REIHEN.has(w):
		_waehle_typ(_reihentyp.get(w))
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
	p.werkzeug = (W.UFER if werkzeug in [W.SEE, W.MEER] else W.GLAETTEN) if glaetten else (W.REIHE if REIHEN.has(werkzeug) and werkzeug != W.BAUM else werkzeug)
	p.radius = radius()
	p.staerke = staerken.get(p.werkzeug, 0.0) / 100.0
	p.eckig = ist_eckig()
	p.boden = belag if werkzeug == W.STRASSE else boden
	p.stufe = stufe
	p.begrenzt = begrenzt
	p.form = hoehenform_bild if hat_form() else null
	p.form_drehung = deg_to_rad(form_drehung)
	p.stempel_hoehe = flaechen_hoehe if zieht_flaeche() else (stempel_hoehe if stempelt else 0.0)
	p.flaechen_rand = flaechen_rand
	var bereich := neigungsbereich()
	p.neigung_von = bereich.x
	p.neigung_bis = bereich.y
	p.feste_hoehe = feste_hoehe if hoehe_fest else NAN
	p.hang = hang
	p.fels_ab = terrain.aussehen.fels_ab_winkel if terrain.aussehen else 45.0
	p.unruhe = unruhe / 100.0
	p.hang_uebergang = hang_uebergang
	p.strasse_ebnen = strasse_ebnen
	p.ungenau = strasse_ungenau / 100.0
	p.gras_halme = gras_halme
	p.gras_bueschel = gras_bueschel
	p.gras_hoehe = gras_hoehe
	p.gras_breite = gras_breite
	p.gras_typ = gras_modell
	if gras_modell:
		p.gras_halme = 1.0
		p.gras_bueschel = modell_dichte
		p.gras_hoehe = modell_hoehe
		p.gras_breite = modell_breite / 10.0
	p.setz_drehung = deg_to_rad(baum_drehung)
	p.setz_skala = baum_skala()
	p.setz_modell = baum_modell
	p.auch_boden = auch_boden
	if tiefen.has(werkzeug):
		var t := _tiefe_jetzt()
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
	p.teich = teich and werkzeug == W.SEE
	p.teich_klar = teich_klar
	p.teich_rand = teich_rand
	p.teich_grund = teich_grund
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
	return not zieht_flaeche() and werkzeug in [W.HOEHER, W.TIEFER, W.GLAETTEN, W.EBNEN, W.PLATEAU, W.SEE, W.MEER, W.HANG]


## Groesse des naechsten Baums als Faktor.
func baum_skala() -> float:
	return baum_groesse / 100.0 * (_baum_faktor if baum_wuerfelt else 1.0)


## Nach jedem Baum: Der naechste sieht etwas anders aus.
func wuerfle_baum() -> void:
	if not baum_wuerfelt or typ == null:
		return
	baum_modell = randi() % 10000
	_baum_faktor = randf_range(typ.skala_min, typ.skala_max)
	baum_drehung = randi_range(0, 359)
	if _regler_drehung:
		_regler_drehung.value = baum_drehung


## Mausrad beim Setzen von Baeumen.
func stelle_baum(richtung: int, dreht: bool) -> void:
	if dreht and _regler_drehung:
		_regler_drehung.value = fposmod(baum_drehung + richtung * 15.0, 360.0)
	elif not dreht and _regler_groesse:
		_regler_groesse.value = baum_groesse + richtung * 10.0


func hat_ecken() -> bool:
	return not hat_form() and werkzeug in [W.HOEHER, W.TIEFER, W.EBNEN, W.PLATEAU, W.BODEN, W.GRAS, W.RADIERER, W.SEE, W.MEER, W.ZONE, W.GEBIET, W.FOLIAGE, W.TOENUNG]


func ist_eckig() -> bool:
	return eckig and (hat_ecken() or zieht_flaeche())


func kann_flaeche() -> bool:
	return werkzeug in Pinsel.FLAECHEN and not hat_form()


## Zieht das Werkzeug gerade eine Flaeche auf, statt zu malen?
func zieht_flaeche() -> bool:
	return als_flaeche and kann_flaeche()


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


## Mitgelieferte und eigene Boeden, ohne die in der cfg ausgeblendeten. "benutzt" steht immer dabei.
func _waehlbare_boeden(mitgeliefert: Dictionary, benutzt := -1) -> Dictionary:
	var namen := mitgeliefert.duplicate()
	namen.merge(_eigene_boeden())
	var aus := {}
	for i: int in Import.waehlbar("boden", namen.keys(), [benutzt]):
		aus[i] = namen[i]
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
			var satz := Import.begleiter_von(neue.resource_path)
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
		_zeige_herkunft(_aussehen().eigener(i))
		var weg := Button.new()
		weg.text = "Typ entfernen"
		weg.tooltip_text = "Schon gemalte Stellen bekommen wieder %s. Rückgängig holt alles zurück." % ("den Standardfels" if am_hang else "Wiese")
		weg.pressed.connect(func() -> void: eigener_boden_gewuenscht.emit(null, i))
		_optionen.add_child(weg)


func _waehle_textur(titel: String, danach: Callable) -> void:
	_oeffne_dialog(titel, false, "*.png, *.jpg, *.jpeg, *.webp, *.tga, *.bmp, *.tres", "Texturen",
		func(pfade: PackedStringArray) -> void: _nimm_textur(pfade[0], danach))


func _boden_aus_textur(textur: Texture2D) -> TerrainBodenTyp:
	var t := TerrainBodenTyp.new()
	t.name = textur.resource_path.get_file().get_basename().capitalize()
	t.textur = textur
	var satz := Import.begleiter_von(textur.resource_path)
	t.normalbild = satz[&"normalbild"]
	t.hoehenbild = satz[&"hoehenbild"]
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
func _schalte_mipmaps_ein(pfad: String, sofort := true) -> bool:
	var datei := ConfigFile.new()
	if datei.load(pfad + ".import") != OK or not datei.has_section_key("params", "mipmaps/generate") or datei.get_value("params", "mipmaps/generate"):
		return false
	datei.set_value("params", "mipmaps/generate", true)
	if datei.save(pfad + ".import") != OK:
		return false
	if sofort:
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
			namen = _waehlbare_boeden(namen)
			if not namen.has(boden):
				boden = 1 if namen.has(1) else namen.keys()[0]
			_boden_wahl(namen, boden, func(i: int) -> void: boden = i)
			_zeige_boden(boden)
		W.STRASSE:
			var namen := _waehlbare_boeden(BELAEGE)
			if not namen.has(belag):
				belag = 1 if namen.has(1) else namen.keys()[0]
			_boden_wahl(namen, belag, func(i: int) -> void: belag = i)
			_zeige_boden(belag)
		W.HANGTEXTUR:
			_zeige_hangtexturen()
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
	if REIHEN.has(werkzeug):
		_zeige_typen()
	if kann_flaeche():
		_zeige_form_wahl()
	if groessen[werkzeug] > 0.0 and werkzeug != W.AUFKLEBER and not zieht_flaeche():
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
	elif zieht_flaeche() and werkzeug in [W.HOEHER, W.TIEFER]:
		_regler("Höhe" if werkzeug == W.HOEHER else "Tiefe", 0.1, 40.0, 0.1, flaechen_hoehe, "m", func(w: float) -> void: flaechen_hoehe = w, true).tooltip_text = "So viel ändert sich die ganze Fläche auf einmal."
	elif staerken[werkzeug] > 0.0 and not (hat_form() and stempelt):
		_regler("Dichte" if werkzeug in [W.STREUEN, W.FOLIAGE] else "Stärke", 5.0, 100.0, 5.0, staerken[werkzeug], "%", func(w: float) -> void: staerken[werkzeug] = w)
	if zieht_flaeche() and werkzeug in [W.HOEHER, W.TIEFER, W.GLAETTEN, W.EBNEN, W.TOENUNG]:
		_regler("Rand", 0.0, 30.0, 0.5, flaechen_rand, "m", func(w: float) -> void: flaechen_rand = w).tooltip_text = "So breit läuft die Fläche am Rand weich aus. 0 gibt eine harte Kante."
	if hat_form():
		_zeige_form_einstellungen()
	if werkzeug in [W.BODEN, W.TOENUNG]:
		_zeige_neigung()
	if werkzeug in [W.HOEHER, W.TIEFER]:
		_haken("Nur Senken füllen" if werkzeug == W.HOEHER else "Nur Kuppen abtragen",
			"Hebt nur an, was tiefer liegt als die Stelle, an der du ansetzt, und nie darüber hinaus.\nUmschalt: Kuppen bis auf diese Höhe abtragen." if werkzeug == W.HOEHER
			else "Senkt nur ab, was höher liegt als die Stelle, an der du ansetzt, und nie tiefer.\nUmschalt: Senken bis auf diese Höhe füllen.",
			begrenzt, func(w: bool) -> void: begrenzt = w)
	if werkzeug == W.GRAS:
		_zeige_gras()
	if werkzeug == W.EBNEN:
		_zeige_feste_hoehe()
	if werkzeug == W.PLATEAU:
		_regler("Stufe", 0.5, 6.0, 0.5, stufe, "m", func(w: float) -> void: stufe = w)
	if werkzeug == W.SEE:
		_zeige_teich()
	if tiefen.has(werkzeug):
		_zeige_tiefe()
		if not _ist_teich():
			_haken("Sandufer", "Malt einen Streifen Sand rund um das Wasser.", sandufer, func(w: bool) -> void: sandufer = w)
	if werkzeug == W.STRASSE:
		_regler("Ungenau", 0.0, 100.0, 5.0, strasse_ungenau, "%", func(w: float) -> void: strasse_ungenau = w).tooltip_text = UNGENAU
		_haken("Boden darunter ebnen", "Glättet den Boden unter der Straße. Führt sie über eine Stufe, entsteht eine Rampe.", strasse_ebnen, func(w: bool) -> void: strasse_ebnen = w)
	if werkzeug == W.RADIERER:
		_haken("Auch Straßen und Boden", "Setzt den Boden zusätzlich auf Wiese zurück und entfernt Tönungen.", auch_boden, func(w: bool) -> void: auch_boden = w)


const UNGENAU := "Lässt den Rand zufällig schwanken, wie bei einem ausgetretenen Weg. Bei 0 ist er glatt und überall gleich breit."

## Pinsel oder Flaeche, rund oder eckig.
func _zeige_form_wahl() -> void:
	_optionen.add_child(_zeile("Werkzeug", _umschalter([
		["Pinsel", "Malt, solange du die Maustaste hältst.", not als_flaeche, func() -> void: als_flaeche = false],
		["Fläche", "Mit gedrückter Maustaste aufziehen und loslassen, dann ist die ganze Fläche fertig.\nStrg: gleich lange Seiten. Esc bricht ab.", als_flaeche, func() -> void: als_flaeche = true]])))
	if hat_ecken() or als_flaeche:
		_optionen.add_child(_zeile("Form", _umschalter([
			["Rund", "Kreis, als Fläche auch Ellipse.", not eckig, func() -> void: eckig = false],
			["Eckig", "Für gerade Kanten und rechte Winkel.", eckig, func() -> void: eckig = true]])))


## Knoepfe nebeneinander, von denen immer einer gedrueckt ist: [Text, Erklaerung, gewaehlt, was er tut].
func _umschalter(knoepfe: Array) -> HBoxContainer:
	var kasten := HBoxContainer.new()
	var gruppe := ButtonGroup.new()
	for angaben: Array in knoepfe:
		var k := Button.new()
		k.text = angaben[0]
		k.tooltip_text = angaben[1]
		k.toggle_mode = true
		k.button_group = gruppe
		k.button_pressed = angaben[2]
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.pressed.connect(func() -> void:
			angaben[3].call()
			einstellung_geaendert.emit()
			zeige_spaeter())
		_markiere_auswahl(k)
		kasten.add_child(k)
	return kasten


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


func _zeige_gras() -> void:
	var skala := EditorInterface.get_editor_scale()
	var liste := ItemList.new()
	liste.auto_height = true
	liste.icon_mode = ItemList.ICON_MODE_TOP
	liste.fixed_icon_size = Vector2i.ONE * int(56 * skala)
	liste.fixed_column_width = int(66 * skala)
	liste.add_theme_font_size_override(&"font_size", int(get_theme_font_size(&"main_size", &"EditorFonts") * 0.72))
	liste.max_columns = 0
	liste.same_column_width = true
	liste.max_text_lines = 2
	liste.add_item("Halme", _symbol("gras"))
	liste.set_item_tooltip(0, "Gezeichnete Halme, deren Zahl, Höhe und Breite du frei einstellst.")
	for g in _gras_typen:
		var i := liste.add_item(g.name, _typbild(g))
		liste.set_item_tooltip(i, "%s\nFertiges Modell, etwa %s m hoch\n%s" % [g.name, String.num(g.eigene_hoehe(), 2).replace(".", ","), g.resource_path])
	liste.select(_gras_typen.find(gras_modell) + 1)
	liste.item_selected.connect(func(i: int) -> void: _waehle_grasmodell(_gras_typen[i - 1] if i else null))
	_optionen.add_child(liste)
	var neu := Button.new()
	neu.text = "+ Eigenes Grasmodell …"
	neu.tooltip_text = "Ein ganzes Büschel je Modell, Ursprung am Fuß, möglichst unter 200 Dreiecken. Mehrere werden gemischt.\nHeißt ein Bild im selben Ordner wie das Modell, wird es zum Vorschaubild."
	neu.pressed.connect(func() -> void: _waehle_foliage(false, _erstelle_gras))
	_optionen.add_child(neu)
	if gras_modell:
		_zeige_grasmodell()
		return
	var arten := HBoxContainer.new()
	for art: Array in [["Rasen", 24.0, 0.15, 2.0, 8.0], ["Wiese", 16.0, 0.4, 4.0, 5.0], ["Hoch", TerrainDaten.GRAS_HALME, TerrainDaten.GRAS_HOEHE, TerrainDaten.GRAS_BREITE, TerrainDaten.GRAS_BUESCHEL]]:
		var k := Button.new()
		k.text = art[0]
		k.size_flags_horizontal = SIZE_EXPAND_FILL
		k.tooltip_text = "Stellt die Regler darunter passend ein."
		k.pressed.connect(func() -> void:
			gras_halme = art[1]
			gras_hoehe = art[2]
			gras_breite = art[3]
			gras_bueschel = art[4]
			zeige_spaeter())
		arten.add_child(k)
	_optionen.add_child(arten)
	_regler("Dichte", 1.0, 60.0, 1.0, gras_halme, "Halme", func(w: float) -> void: gras_halme = w, true).tooltip_text = "So viele Halme hat jedes Büschel.\nDichtes Gras kostet Leistung, vor allem auf Handys."
	_regler("Höhe", 0.05, 3.0, 0.05, gras_hoehe, "m", func(w: float) -> void: gras_hoehe = w, true).tooltip_text = "Ab 0,5 m gilt es im Spiel als hohes Gras und löst dessen Signale aus."
	_regler("Breite", 0.5, 30.0, 0.5, gras_breite, "cm", func(w: float) -> void: gras_breite = w, true).tooltip_text = "Breite eines Halms am Boden. Schmale Halme wirken feiner, brauchen aber mehr Dichte."
	_regler("Büschel", 0.5, 20.0, 0.5, gras_bueschel, "/m²", func(w: float) -> void: gras_bueschel = w, true).tooltip_text = "So viele Büschel stehen auf einem Quadratmeter. Mehr schließt Lücken zwischen ihnen."


## Waehlt ein Modell mit seiner eigenen Groesse und der Dichte, die dazu passt.
func _waehle_grasmodell(g: TerrainGrasTyp) -> void:
	gras_modell = g
	if g:
		modell_dichte = clampf(g.dichte, 0.5, 20.0)
		modell_hoehe = snappedf(clampf(g.eigene_hoehe(), 0.05, 3.0), 0.05)
		modell_breite = 100.0
	zeige_spaeter()


func _zeige_grasmodell() -> void:
	_regler("Dichte", 0.5, 20.0, 0.5, modell_dichte, "/m²", func(w: float) -> void: modell_dichte = w, true).tooltip_text = "So viele Büschel stehen auf einem Quadratmeter.\nDichtes Gras kostet Leistung, vor allem auf Handys."
	_regler("Höhe", 0.05, 3.0, 0.05, modell_hoehe, "m", func(w: float) -> void: modell_hoehe = w, true).tooltip_text = "Das Modell wächst als Ganzes mit. Ab 0,5 m gilt es im Spiel als hohes Gras und löst dessen Signale aus."
	_regler("Breite", 30.0, 300.0, 5.0, modell_breite, "%", func(w: float) -> void: modell_breite = w, true).tooltip_text = "Macht die Büschel schmaler oder ausladender, ohne die Höhe zu ändern."
	var mehr := Button.new()
	mehr.text = "Weitere Einstellungen …"
	mehr.tooltip_text = "Name, Modelle, Farbe, Wind und Ausweichen im Inspektor ändern."
	mehr.pressed.connect(func() -> void:
		_mache_gras_eigen()
		EditorInterface.inspect_object(gras_modell, "", true))
	_optionen.add_child(mehr)
	_zeige_herkunft(gras_modell)


## Mitgelieferte Typen nie im Addon-Ordner aendern, siehe _mache_eigen().
func _mache_gras_eigen() -> void:
	if not gras_modell.resource_path.begins_with(TerrainGrasTyp.MITGELIEFERTES_GRAS):
		return
	var ziel := TerrainGrasTyp.EIGENES_GRAS.path_join(gras_modell.resource_path.get_file())
	DirAccess.make_dir_recursive_absolute(TerrainGrasTyp.EIGENES_GRAS)
	if speichere(gras_modell.duplicate(), ziel):
		gras_modell = load(ziel)
		if is_instance_valid(_terrain):
			_terrain.baue_neu()
		lade_typen()


func _erstelle_gras(dateien: Array) -> void:
	var g := TerrainGrasTyp.new()
	var stamm: String = dateien[0].resource_path.get_file().get_basename()
	g.name = stamm.capitalize()
	g.modelle.assign(dateien)
	g.vorschau = Vorschau.neben(dateien[0].resource_path)
	g.dichte = 5.0
	DirAccess.make_dir_recursive_absolute(TerrainGrasTyp.EIGENES_GRAS)
	var ziel := "%s/%s.tres" % [TerrainGrasTyp.EIGENES_GRAS, stamm]
	var nr := 2
	while FileAccess.file_exists(ziel):
		ziel = "%s/%s_%d.tres" % [TerrainGrasTyp.EIGENES_GRAS, stamm, nr]
		nr += 1
	if speichere(g, ziel):
		_waehle_grasmodell(load(ziel))
		lade_typen()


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


## Erst den Abhang waehlen, dann seine Textur.
func _zeige_hangtexturen() -> void:
	var a := _aussehen() if _aussehen() else TerrainAussehen.new()
	var arten := a.haenge()
	var standard := a.hang_standard if a.hang_standard in arten else 0
	var da := haenge.liste if haenge else ([] as Array[Dictionary])
	if hang_nr >= da.size():
		hang_nr = -1
	if hang_nr >= 0:
		hang_textur = da[hang_nr].art if da[hang_nr].art in arten else standard
	elif hang_textur not in arten:
		hang_textur = standard
	var wahl := OptionButton.new()
	wahl.fit_to_longest_item = false
	wahl.clip_text = true
	wahl.add_item("Bitte wählen …" if da else "Kein Abhang auf dieser Karte", 0)
	for nr in da.size():
		var art: int = da[nr].art if da[nr].art in arten else standard
		wahl.add_icon_item(_hang_bild(a, art, int(18 * EditorInterface.get_editor_scale())), "%d · %s · %d m hoch%s" % [nr + 1, haenge.gegend(nr), maxi(roundi(da[nr].hoch - da[nr].tief), 1), " · gemischt" if da[nr].gemischt else ""], nr + 1)
	wahl.select(hang_nr + 1)
	wahl.disabled = da.is_empty()
	wahl.tooltip_text = "Die Abhänge dieser Karte, der größte zuerst. Der gewählte ist im Gelände umrandet.\nAnklicken im Gelände geht auch. Was als Fels zu sehen ist, zählt als Abhang."
	wahl.item_selected.connect(func(i: int) -> void: hang_gewaehlt.emit(i - 1))
	_optionen.add_child(_zeile("Abhang", wahl))
	_optionen.add_child(_ueberschrift("Textur für Abhang %d" % (hang_nr + 1) if hang_nr >= 0 else "Texturen"))
	var raster := GridContainer.new()
	raster.columns = 2
	var gruppe := ButtonGroup.new()
	for art: int in Import.waehlbar("hang", Array(arten), [standard, hang_textur]):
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
			if hang_nr >= 0:
				hangtextur_gewuenscht.emit(art)
			zeige_spaeter())
		_markiere_auswahl(k)
		raster.add_child(k)
	_optionen.add_child(raster)
	if hang_nr >= 0 and da[hang_nr].art >= 0:
		var zurueck := Button.new()
		zurueck.text = "Zurück zum Standard"
		zurueck.tooltip_text = "Dieser Abhang richtet sich wieder nach der Textur für alle Abhänge."
		zurueck.pressed.connect(func() -> void: hangtextur_gewuenscht.emit(-1))
		_optionen.add_child(zurueck)
	var alle := Button.new()
	alle.text = "Ist Standard für alle Abhänge" if hang_textur == standard else "Als Standard für alle Abhänge"
	alle.disabled = hang_textur == standard
	alle.tooltip_text = "Gilt für jeden Abhang, dem du keine eigene Textur gegeben hast, auf allen Karten mit diesem Aussehen."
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
	if hang_nr >= 0:
		hangtextur_gewuenscht.emit(hang_textur)

#endregion

#region Eigene Assets

func _pruefe_assets_spaeter() -> void:
	if not _assets_offen:
		_assets_offen = true
		_pruefe_assets.call_deferred()


## Bringt die Typen auf den Stand der cfg und zeigt, was dabei auffiel.
func _pruefe_assets() -> void:
	_assets_offen = false
	if EditorInterface.get_resource_filesystem().is_scanning():
		return # Danach meldet sich Godot noch einmal.
	var pfad := _import.cfg_pfad()
	_assets_zeit = FileAccess.get_modified_time(pfad) if FileAccess.file_exists(pfad) else 0
	var davor := [Import.verwaist.duplicate(), Import.ausgeblendet.duplicate()]
	_import.laufe(speichere)
	if _import.geaendert or davor != [Import.verwaist, Import.ausgeblendet]:
		lade_typen()
		zeige_spaeter()
		if is_instance_valid(_terrain):
			_terrain._typ_geaendert()
	if _import.boden_texturen:
		# Nicht selbst neu importieren: Mitten in einem verzoegerten Aufruf bringt das Godot zum Absturz. Beim Durchsuchen
		# des Projekts sieht es die geaenderte Einstellung und erledigt das in Ruhe.
		var umgestellt := false
		for textur in _import.boden_texturen:
			umgestellt = _schalte_mipmaps_ein(textur, false) or umgestellt
		if umgestellt:
			EditorInterface.get_resource_filesystem().scan.call_deferred()
	for text in _import.hinweise if _import.geaendert else PackedStringArray():
		_melde(text)
	var fehler := "\n".join(_import.fehler)
	if fehler and fehler != _assets_gemeldet[0]:
		_melde("%s: %s" % [Import.DATEI, _import.fehler[0]] + (" Und %d weitere." % (_import.fehler.size() - 1) if _import.fehler.size() > 1 else ""), true)
	var neue := "\n".join(_import.neue)
	if neue and neue != _assets_gemeldet[1]:
		_melde("%s in %s. Links in der Leiste eintragen." % [_anzahl_dateien(_import.neue.size()), _import.ordner])
	_assets_gemeldet = [fehler, neue]
	_zeige_assets()


static func _anzahl_dateien(zahl: int) -> String:
	return "Eine neue Datei" if zahl == 1 else "%d neue Dateien" % zahl


func _zeige_assets() -> void:
	for kind in _assets.get_children():
		_assets.remove_child(kind)
		kind.queue_free()
	_assets.visible = _import.neue.size() > 0 or _import.fehler.size() > 0
	if not _assets.visible:
		return
	_assets.add_child(_ueberschrift("Eigene Assets"))
	if _import.neue:
		var neu := Button.new()
		neu.text = "%s eintragen" % _anzahl_dateien(_import.neue.size())
		neu.icon = get_theme_icon(&"Add", &"EditorIcons")
		neu.tooltip_text = "Schreibt passende Einträge in %s. Die Art rät das Addon aus Ordner und Dateiname, dort lässt sie sich ändern.\n\n%s" % [Import.DATEI, "\n".join(_import.neue.slice(0, 20)) + ("\n…" if _import.neue.size() > 20 else "")]
		neu.pressed.connect(_trage_assets_ein)
		_assets.add_child(neu)
	for text in _import.fehler.slice(0, 3):
		var zeile := Label.new()
		zeile.text = text
		zeile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		zeile.add_theme_color_override(&"font_color", get_theme_color(&"error_color", &"Editor"))
		_assets.add_child(zeile)
	if _import.fehler:
		var auf := Button.new()
		auf.text = "%s öffnen" % Import.DATEI
		if _import.fehler.size() > 3:
			auf.text += " (%d Fehler)" % _import.fehler.size()
		auf.tooltip_text = "\n".join(_import.fehler)
		auf.pressed.connect(_oeffne_assets)
		_assets.add_child(auf)
	_assets.add_child(HSeparator.new())


func _trage_assets_ein() -> void:
	var titel := _import.trage_ein()
	if titel.is_empty():
		_melde("%s lässt sich nicht schreiben." % _import.cfg_pfad(), true)
		return
	_melde("Eingetragen: %s. Stimmt eine Art nicht, ändere sie in %s." % [", ".join(titel), Import.DATEI])
	_pruefe_assets_spaeter()


func _oeffne_assets() -> void:
	if not _import.bereite_vor():
		_melde("%s lässt sich nicht anlegen." % _import.cfg_pfad(), true)
		return
	OS.shell_open(ProjectSettings.globalize_path(_import.cfg_pfad()))
	EditorInterface.get_resource_filesystem().scan()


## Ersetzte Modelle sollen auch auf den Karten neu erscheinen, die offen sind.
func _modelle_neu_importiert(pfade: PackedStringArray) -> void:
	for t: Resource in _typen + _foliage_typen + _gras_typen:
		var feld := &"szenen" if t is TerrainObjektTyp else &"modelle"
		var szenen: Array[PackedScene] = t.get(feld).duplicate()
		var betroffen := false
		for i in szenen.size():
			if szenen[i] and pfade.has(szenen[i].resource_path):
				# Godot behaelt die alte Fassung im Speicher, solange ein Typ sie benutzt.
				szenen[i] = ResourceLoader.load(szenen[i].resource_path, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP)
				betroffen = true
		if betroffen:
			t.set(feld, szenen) # Meldet die Aenderung an alle offenen Karten.


## Sagt bei einem Typ aus der cfg, was dort festgelegt ist. Das gewinnt immer gegen die Leiste.
func _zeige_herkunft(t: Resource) -> void:
	var marke: Dictionary = t.get_meta(&"asset", {}) if t else {}
	if marke.is_empty():
		return
	var zeile := Label.new()
	zeile.text = "Aus %s: %s" % [Import.DATEI, ", ".join(marke.schluessel)]
	zeile.tooltip_text = "[%s/%s]\nDiese Werte bestimmt die cfg, Änderungen hier halten nicht. Alles andere kannst du hier einstellen." % [marke.art, marke.kennung]
	zeile.mouse_filter = Control.MOUSE_FILTER_STOP
	zeile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	zeile.modulate.a = 0.75
	_optionen.add_child(zeile)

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
	for w: int in REIHEN:
		var bisher := (_reihentyp.get(w) as TerrainObjektTyp).gueltige_fassung() if _reihentyp.get(w) else null
		var passende := _typen_fuer(w)
		_reihentyp[w] = bisher if bisher in passende else (passende[0] if passende else null)
	if REIHEN.has(werkzeug) and typ != _reihentyp[werkzeug]:
		_waehle_typ(_reihentyp[werkzeug])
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
	var bisheriges := _foliage_typen.duplicate()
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
	var bisheriges_gras := _gras_typen.duplicate()
	_gras_typen.clear()
	for datei in _tres_dateien(TerrainGrasTyp.MITGELIEFERTES_GRAS):
		var g := load(TerrainGrasTyp.MITGELIEFERTES_GRAS.path_join(datei)) as TerrainGrasTyp
		if g:
			_gras_typen.append(g.gueltige_fassung())
	for datei in _tres_dateien(TerrainGrasTyp.EIGENES_GRAS):
		var g := load(TerrainGrasTyp.EIGENES_GRAS.path_join(datei)) as TerrainGrasTyp
		if g and not _gras_typen.has(g):
			_gras_typen.append(g)
	if gras_modell and not _gras_typen.has(gras_modell):
		gras_modell = null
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
	if ((REIHEN.has(werkzeug) or werkzeug == W.STREUEN) and (not nur_neue or vorher[0] != _typen)) or (werkzeug == W.ZONE and (not nur_neue or vorher[1] != _zonen)) \
			or (werkzeug == W.GEBIET and (not nur_neue or vorher[2] != _gebiete)) \
			or (werkzeug == W.GRAS and bisheriges_gras != _gras_typen) or (werkzeug == W.FOLIAGE and bisheriges != _foliage_typen) or (werkzeug == W.AUFKLEBER and bisherige != _aufkleber_typen):
		_zeige_optionen()


func _tres_dateien(ordner: String) -> Array:
	return Array(DirAccess.get_files_at(ordner)).filter(func(d: String) -> bool: return d.get_extension() == "tres" and Import.steht_zur_wahl(ordner.path_join(d))) if DirAccess.dir_exists_absolute(ordner) else []


func _waehle_typ(t: TerrainObjektTyp) -> void:
	typ = t
	if t:
		abstand = t.abstand
	if REIHEN.has(werkzeug):
		_reihentyp[werkzeug] = t


## Alle Typen, die unter diesem Werkzeug stehen.
func _typen_fuer(w: int) -> Array[TerrainObjektTyp]:
	return _typen.filter(func(t: TerrainObjektTyp) -> bool: return t.gruppe() == REIHEN[w][0])


## Das Vorschaubild eines Typs. Fehlt es, steht dort ein Fragezeichen.
func _typbild(t: Resource) -> Texture2D:
	var bild := Vorschau.bild_von(t)
	return ImageTexture.create_from_image(bild) if bild else _symbol("ohne_bild")


## Auswahl mit Vorschaubildern. "gewaehlt" bekommt bei jedem Klick den Typ und ob er jetzt an ist.
func _typenliste(typen: Array[TerrainObjektTyp], an: Array, mehrere: bool, gewaehlt: Callable) -> ItemList:
	var skala := EditorInterface.get_editor_scale()
	var liste := ItemList.new()
	liste.auto_height = true
	liste.icon_mode = ItemList.ICON_MODE_TOP
	liste.fixed_icon_size = Vector2i.ONE * int(56 * skala)
	liste.fixed_column_width = int(66 * skala)
	liste.add_theme_font_size_override(&"font_size", int(get_theme_font_size(&"main_size", &"EditorFonts") * 0.72)) # Sonst brechen laengere Namen mitten im Wort um.
	liste.max_columns = 0
	liste.same_column_width = true
	liste.max_text_lines = 2
	liste.select_mode = ItemList.SELECT_TOGGLE if mehrere else ItemList.SELECT_SINGLE
	for t in typen:
		var i := liste.add_item(t.name, _typbild(t))
		liste.set_item_tooltip(i, "%s\n%s\n%s%s" % [t.name, "Schließt lückenlos an" if t.art == TerrainObjektTyp.Art.KETTE else ("Einzeln, wächst an Abhängen" if t.am_hang() else "Einzeln, Abstand etwa %s m" % String.num(t.abstand, 1).replace(".", ",")),
				t.resource_path, "" if Vorschau.pfad_von(t) else "\nDas Vorschaubild fehlt noch."])
		if t in an:
			liste.select(i, not mehrere)
	if mehrere:
		liste.multi_selected.connect(func(i: int, ist_an: bool) -> void: gewaehlt.call(typen[i], ist_an))
	else:
		liste.item_selected.connect(func(i: int) -> void: gewaehlt.call(typen[i], true))
	return liste


func _zeige_typen() -> void:
	var liste := _typenliste(_typen_fuer(werkzeug), [typ], false, func(t: TerrainObjektTyp, _an: bool) -> void:
		_waehle_typ(t)
		einstellung_geaendert.emit()
		_zeige_optionen.call_deferred())
	_typen_liste = liste
	_optionen.add_child(liste)
	var angaben: Array = REIHEN[werkzeug]
	var neu := Button.new()
	neu.text = angaben[1]
	neu.tooltip_text = "Erst die Modelle wählen, dann ein Vorschaubild. Heißt ein Bild im selben Ordner wie das Modell, wird es von selbst genommen.\nWas die Modelle erfüllen müssen, steht in addons/terrain_editor/MODELLE.md."
	neu.pressed.connect(func() -> void: _waehle_modelle("Modelle für %s (mehrere werden gemischt)" % angaben[2], true, func(pfade: PackedStringArray) -> void: _erstelle_typ(pfade, angaben[0])))
	_optionen.add_child(neu)
	if typ == null:
		return
	if werkzeug == W.BAUM:
		_zeige_baum()
	elif typ.art == TerrainObjektTyp.Art.EINZELN:
		_regler("Abstand", 0.5, 15.0, 0.1, abstand, "m", func(w: float) -> void: abstand = w)
		_regler("Reihen", 1, 5, 1, reihen, "×", func(w: float) -> void: reihen = int(w))
	else:
		var achse := OptionButton.new()
		for name_: String in ["Längere Seite", "X", "Z"]:
			achse.add_item(name_)
		achse.select(typ.laengsachse)
		achse.tooltip_text = "Welche Seite des Modells der Linie folgt. Liegen die Teile quer, hier umstellen."
		achse.item_selected.connect(func(i: int) -> void: _aendere_typ(&"laengsachse", i))
		_optionen.add_child(_zeile("Längs", achse))
	if typ.spannt:
		_regler("Wölbung", 0.0, 25.0, 1.0, typ.woelbung * 100.0, "%", func(w: float) -> void: _aendere_typ(&"woelbung", w / 100.0)).tooltip_text = "So weit hebt sich die Mitte, gemessen an der Länge der Brücke. 0 ist gerade."
	_zeige_vorschau()
	_zeige_modelle()


func _zeige_baum() -> void:
	_regler_groesse = _regler("Größe", 20.0, 300.0, 5.0, baum_groesse, "%", func(w: float) -> void: baum_groesse = w, true)
	_regler_groesse.tooltip_text = "Schneller: Strg + Mausrad in der 3D-Ansicht"
	_regler_drehung = _regler("Drehung", 0.0, 360.0, 1.0, baum_drehung, "°", func(w: float) -> void: baum_drehung = w)
	_regler_drehung.tooltip_text = "Schneller: Strg + Umschalt + Mausrad in der 3D-Ansicht"
	_haken("Jeden etwas anders", "Dreht jeden Baum zufällig, macht ihn etwas größer oder kleiner und wechselt die Modelle. Aus: Alle werden genau wie eingestellt.", baum_wuerfelt, func(w: bool) -> void:
		baum_wuerfelt = w
		wuerfle_baum()
		zeige_spaeter())
	if baum_wuerfelt or typ.szenen.size() < 2:
		return
	var modell := OptionButton.new()
	modell.fit_to_longest_item = false
	modell.clip_text = true
	for szene in typ.szenen:
		modell.add_item(szene.resource_path.get_file().get_basename().capitalize() if szene else "(fehlt)")
	modell.select(baum_modell % typ.szenen.size())
	modell.item_selected.connect(func(i: int) -> void:
		baum_modell = i
		einstellung_geaendert.emit())
	_optionen.add_child(_zeile("Modell", modell))


## Das Vorschaubild des gewaehlten Typs, zum Austauschen.
func _zeige_vorschau() -> void:
	var pfad := Vorschau.pfad_von(typ)
	var k := Button.new()
	k.text = pfad.get_file() if pfad else "Fehlt, bitte wählen …"
	k.icon = _typbild(typ)
	k.add_theme_constant_override(&"icon_max_width", int(24 * EditorInterface.get_editor_scale()))
	k.clip_text = true
	k.alignment = HORIZONTAL_ALIGNMENT_LEFT
	k.tooltip_text = "Vorschaubild für die Auswahl ändern, in jedem Bildformat.\n" + pfad
	k.pressed.connect(func() -> void: _waehle_vorschau("Vorschaubild für %s wählen" % typ.name, func(neu: String) -> void: _aendere_typ(&"vorschau", neu)))
	_optionen.add_child(_zeile("Vorschau", k))


func _waehle_vorschau(titel: String, danach: Callable) -> void:
	_oeffne_dialog(titel, false, ", ".join(Vorschau.ENDUNGEN.map(func(e: String) -> String: return "*." + e)), "Bilder", func(pfade: PackedStringArray) -> void:
		if Vorschau.lies(pfade[0]) == null:
			_melde("%s lässt sich nicht als Bild lesen." % pfade[0].get_file(), true)
			return
		danach.call(pfade[0]))


func _aendere_typ(was: StringName, wert: Variant) -> void:
	_mache_eigen()
	typ_gewuenscht.emit(typ, was, wert)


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
	_zeige_herkunft(typ)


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
	_zeige_herkunft(aufkleber_typ)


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


func _ist_teich() -> bool:
	return teich and werkzeug == W.SEE


func _tiefe_jetzt() -> Dictionary:
	return teich_tiefe if _ist_teich() else tiefen[werkzeug]


## See oder Teich, dazu fertige Vorlagen und was einen Teich ausmacht.
func _zeige_teich() -> void:
	_optionen.add_child(_zeile("Art", _umschalter([
		["See", "Flaches Ufer, auf Wunsch mit Sand.", not teich, func() -> void: teich = false],
		["Teich", "Steile Wände mit der Textur deiner Abhänge und dunkler Grund.", teich, func() -> void: teich = true]])))
	if not teich:
		return
	var vorlagen := []
	for v: Array in Pinsel.TEICHE:
		vorlagen.append([v[0], v[1], teich_klar == v[2] and is_equal_approx(teich_rand, v[3]) and teich_grund == v[4], func() -> void:
			teich_klar = v[2]
			teich_rand = v[3]
			teich_grund = v[4]])
	_optionen.add_child(_zeile("Vorlage", _umschalter(vorlagen)))
	_optionen.add_child(_zeile("Grund", _umschalter([
		["Waldboden", "Dunkelgrün mit Laub.", teich_grund == Pinsel.Grund.WALDBODEN, func() -> void: teich_grund = Pinsel.Grund.WALDBODEN],
		["Schlamm", "Fast schwarz.", teich_grund == Pinsel.Grund.SCHLAMM, func() -> void: teich_grund = Pinsel.Grund.SCHLAMM]])))
	_haken("Klares Wasser", "An: Man sieht Wände und Grund.\nAus: blaues Wasser wie bei einem See.", teich_klar, func(w: bool) -> void:
		teich_klar = w
		zeige_spaeter())
	_regler("Felsrand", TerrainDaten.TEICH_RAND_MIN, TerrainDaten.TEICH_RAND_MAX, 0.1, teich_rand, "m", func(w: float) -> void:
		teich_rand = w
		_zeige_tiefen_hinweis()).tooltip_text = "So hoch steht die Wand über dem Wasser. Setzt du in einem Teich an, gilt dessen Rand weiter."


func _zeige_tiefe() -> void:
	var t := _tiefe_jetzt()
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
	if not _ist_teich():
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
	var t := _tiefe_jetzt()
	var hoechstens: float = Pinsel.MAX_TIEFE[_wasserart()]
	var tief: float = maxf(t.von, t.bis) if t.modus == Pinsel.Tiefe.VON_BIS else t.tiefe
	if t.modus == Pinsel.Tiefe.NATUERLICH:
		tief = minf(tief * (1.0 + t.schwankung / 100.0), hoechstens)
	var breite := Pinsel.noetige_breite(tief, _wasserart(), t.begehbar, teich_rand if _ist_teich() else Pinsel.UFER)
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
	var dichte := _regler("Je m²", 0.1, 100.0, 0.1, foliage_aktiv.dichte, "", func(w: float) -> void:
		_aendere_foliage(&"dichte", w)
		_zeige_dichte_hinweis(), true)
	dichte.tooltip_text = "Pflanzen je Quadratmeter bei voller Pinseldichte. Eintippen geht auch über den Regler hinaus.\nSehr dichter Bewuchs kostet Leistung, vor allem auf Handys. Eine kleinere Sichtweite gleicht das aus."
	dichte.allow_greater = true
	dichte.set_value_no_signal(foliage_aktiv.dichte)
	_dichte_hinweis = Label.new()
	_dichte_hinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dichte_hinweis.modulate = Color(1.0, 0.8, 0.4)
	_optionen.add_child(_dichte_hinweis)
	_zeige_dichte_hinweis()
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
	_zeige_herkunft(foliage_aktiv)


## Sagt, wie viele Pflanzen rund um die Kamera stehen koennen, wenn es viele sind.
func _zeige_dichte_hinweis() -> void:
	var rundum := foliage_aktiv.dichte * PI * foliage_aktiv.sichtweite * foliage_aktiv.sichtweite
	_dichte_hinweis.visible = rundum > 100000.0
	_dichte_hinweis.text = "Bis zu %d.000 Pflanzen in Sichtweite. Für Handys Sichtweite verkleinern oder dünner malen." % roundi(rundum / 1000.0)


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
		var passende := _typen.filter(func(t: TerrainObjektTyp) -> bool: return t.art == TerrainObjektTyp.Art.EINZELN and t.am_hang() == am_hang)
		var liste := _typenliste(passende, streu_typen, true, func(t: TerrainObjektTyp, an: bool) -> void:
			streu_typen.erase(t)
			if an:
				streu_typen.append(t)
			einstellung_geaendert.emit())
		liste.tooltip_text = "Anklicken wählt aus oder ab. Alle gewählten werden gemischt."
		_optionen.add_child(liste)
	var neu := Button.new()
	neu.text = "+ Eigener Typ …"
	neu.tooltip_text = "Eigene Modelle zum Verstreuen, z. B. Pilze, Muscheln oder Baumstümpfe. Mehrere werden gemischt."
	neu.pressed.connect(func() -> void: _waehle_modelle("Modelle zum Verstreuen", true, func(pfade: PackedStringArray) -> void: _erstelle_typ(pfade, K.SONSTIGES, true)))
	_optionen.add_child(neu)
	var haengend := Button.new()
	haengend.text = "+ Eigener Typ für Abhänge …"
	haengend.tooltip_text = "Eigene Modelle, die aus einer Wand wachsen. +Z des Modells muss vom Hang weg zeigen.\nFür anliegende Pflanzen wie Efeu danach bei „Blumen“ unter „Weitere Einstellungen …“ den Standort umstellen."
	haengend.pressed.connect(func() -> void: _waehle_modelle("Modelle für Abhänge", true, func(pfade: PackedStringArray) -> void: _erstelle_typ(pfade, K.PFLANZE, true, true)))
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
		text.text = "Klick eine der farbigen Linien an." if linien_zahl else "Auf dieser Karte gibt es noch keine. Flüsse und Straßen aus Karten vor Version 1.3 lassen sich nicht nachträglich ändern."
		_optionen.add_child(text)
		return
	var e := linie.einstellungen
	if linie.art == TerrainLinie.Art.REIHE:
		_zeige_reihenlinie()
		_zeige_linienknoepfe(REIHEN_NAMEN[linie.typ.gruppe()])
		return
	_optionen.add_child(_ueberschrift(["Fluss", "Straße"][linie.art]))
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
			_boden_wahl(_waehlbare_boeden(BELAEGE, e[&"boden"]), e[&"boden"], func(i: int) -> void: _aendere_linie(&"boden", i))
			var ungenau: float = e.get(&"ungenau", 0.0)
			_regler("Ungenau", 0.0, 100.0, 5.0, ungenau * 100.0, "%", func(w: float) -> void: _aendere_linie(&"ungenau", w / 100.0)).tooltip_text = UNGENAU
			var anders := Button.new()
			anders.text = "Anderer Rand"
			anders.icon = get_theme_icon(&"RandomNumberGenerator", &"EditorIcons")
			anders.tooltip_text = "Würfelt den ungenauen Rand neu."
			anders.pressed.connect(func() -> void:
				if linie and linie.einstellungen.get(&"ungenau", 0.0) > 0.0:
					_aendere_linie(&"ungenau_form", randi() % 100000)
				else:
					_melde("Stell erst „Ungenau“ über 0."))
			_optionen.add_child(anders)
			_haken("Boden darunter ebnen", "Glättet den Boden unter der Straße.", e[&"strasse_ebnen"], func(w: bool) -> void: _aendere_linie(&"strasse_ebnen", w))
	var neu := Button.new()
	neu.text = "An Gelände anpassen"
	neu.icon = get_theme_icon(&"Reload", &"EditorIcons")
	neu.tooltip_text = "Zieht die Linie auf demselben Weg noch einmal, zum Beispiel nachdem du dort einen Berg gestempelt hast."
	neu.pressed.connect(func() -> void: linie_gewuenscht.emit({}))
	_optionen.add_child(neu)
	_zeige_linienknoepfe(["anderem Fluss", "anderer Straße"][linie.art])


const REIHEN_NAMEN := { K.STEG: "anderem Steg", K.BRUECKE: "anderer Brücke", K.MAUER: "anderer Mauer", K.BUSCH: "anderer Hecke", K.BAUM: "anderer Reihe", K.PFLANZE: "anderer Reihe", K.SONSTIGES: "anderer Reihe" }

## Woraus eine Mauer, Hecke, Bruecke oder ein Steg besteht und wo sie Ecken hat.
func _zeige_reihenlinie() -> void:
	_optionen.add_child(_ueberschrift(linie.typ.name))
	var passende := _typen.filter(func(t: TerrainObjektTyp) -> bool: return t.art == TerrainObjektTyp.Art.KETTE and t.gruppe() == linie.typ.gruppe())
	var liste := _typenliste(passende, [linie.typ], false, func(t: TerrainObjektTyp, _an: bool) -> void: _aendere_linie(&"typ", t))
	liste.tooltip_text = "Tauscht die ganze Reihe gegen eine andere aus."
	_optionen.add_child(liste)
	var innen := linien_punkt > 0 and linien_punkt < linie.punkte.size() - 1
	_haken("Punkt ist eine Ecke", "Hier knickt die Reihe scharf ab, statt rund weiterzulaufen.", innen and linien_punkt < linie.ecken.size() and linie.ecken[linien_punkt] == 1, func(an: bool) -> void:
		var ecken := linie.ecken.duplicate()
		ecken.resize(linie.punkte.size())
		ecken[linien_punkt] = int(an)
		_aendere_linie(&"ecken", ecken))
	var haken := _optionen.get_child(-1) as CheckBox
	haken.disabled = not innen
	if not innen:
		haken.tooltip_text = "Markiere erst einen Punkt mitten auf der Linie."


## Verbinden und loeschen, fuer alle Arten von Linien.
func _zeige_linienknoepfe(anderer: String) -> void:
	if linien_am_punkt > 1:
		var los := Button.new()
		los.text = "Von der Kreuzung lösen"
		los.icon = get_theme_icon(&"Unlinked", &"EditorIcons")
		los.tooltip_text = "Hier hängen %d Linien zusammen und bewegen sich gemeinsam. Danach lässt sich diese allein wegziehen." % linien_am_punkt
		los.pressed.connect(func() -> void: loesen_gewuenscht.emit())
		_optionen.add_child(los)
	for ende in 2:
		if linie.haengt(ende):
			var an := Label.new()
			var pfad := linie.verbinder[ende]
			an.text = "%s hängt an „%s“." % [["Der Anfang", "Das Ende"][ende], pfad.get_slice("/", maxi(pfad.get_slice_count("/") - 2, 0))]
			an.tooltip_text = "%s\nBewegst du das Objekt, zieht die Linie nach. Zieh den Punkt weg, um sie zu lösen." % pfad
			an.mouse_filter = Control.MOUSE_FILTER_STOP
			an.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_optionen.add_child(an)
	var dazu := Button.new()
	dazu.text = "Jetzt die andere Linie anklicken …" if verbindet else "Mit %s verbinden …" % anderer
	dazu.icon = _symbol("verbinden")
	dazu.add_theme_constant_override(&"icon_max_width", int(16 * EditorInterface.get_editor_scale()))
	dazu.toggle_mode = true
	dazu.button_pressed = verbindet
	dazu.tooltip_text = "Macht aus zwei Linien eine. Verbunden werden die beiden Enden, die am nächsten beieinander liegen, eine Lücke dazwischen wird gefüllt.\nModell, Breite und alle anderen Einstellungen gibt die markierte Linie vor. Esc bricht ab."
	dazu.toggled.connect(func(an: bool) -> void:
		verbindet = an
		verbinden_gewuenscht.emit()
		zeige_spaeter())
	_optionen.add_child(dazu)
	var weg := Button.new()
	weg.text = "Linie löschen"
	weg.icon = get_theme_icon(&"Remove", &"EditorIcons")
	weg.tooltip_text = "Entfernt alle ihre Teile." if linie.art == TerrainLinie.Art.REIHE else "Der Boden darunter wird wieder, wie er vorher war."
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


## Ein Typ braucht ein Vorschaubild. Liegt keines neben dem ersten Modell, fragt ein zweiter Dialog danach.
func _erstelle_typ(pfade: PackedStringArray, kategorie: TerrainObjektTyp.Kategorie, zum_streuen := false, am_hang := false) -> void:
	var szenen := _lade_modelle(pfade, kategorie in [K.STEG, K.BRUECKE, K.MAUER], kategorie in [K.STEG, K.BRUECKE], am_hang)
	if szenen.is_empty():
		return
	var t := Import.typ_aus(szenen, kategorie, zum_streuen, am_hang)
	t.name = pfade[0].get_file().get_basename().capitalize()
	if Vorschau.neben(pfade[0]):
		t.vorschau = Vorschau.neben(pfade[0])
		_lege_typ_an(t, pfade[0], zum_streuen)
		return
	# Erst wenn der Dialog fuer die Modelle ganz zu ist, geht der naechste auf.
	(func() -> void:
		_melde("Jeder Typ braucht ein Vorschaubild. Wähle eines für „%s“, sonst wird er nicht angelegt." % t.name)
		_waehle_vorschau("Vorschaubild für „%s“ wählen (nötig)" % t.name, func(bild: String) -> void:
			t.vorschau = bild
			_lege_typ_an(t, pfade[0], zum_streuen))).call_deferred()


func _lege_typ_an(t: TerrainObjektTyp, modell: String, zum_streuen: bool) -> void:
	var stamm := EIGENE.path_join(modell.get_file().get_basename())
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
