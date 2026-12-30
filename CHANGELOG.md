# Changes

The section for a version becomes the text of its release on GitHub. Up to 2.1.0 they are in German.

## 3.5.0

**Godot, browser and app now have the same functions.** All settings come from one place, so none of the three falls behind anymore.

**Before updating:** Areas and spawn zones are gone, see below. Maps saved with an older version still refer to them. Open each scene with a map once in Godot and save it. If a map had spawn zones painted on it, the game cannot load it before that.

**A new, much smaller toolbar, the same everywhere.** It lies over the map instead of next to it:

- A narrow rail on the left with five groups of tools, and a strip at the bottom with size, strength and what else you need all the time
- The picture in the strip opens the selection of what to paint. Trees, bushes, flowers and objects are in one list, so are walls, hedges, jetties and bridges. At most four rows are visible at a time, the rest scrolls
- All other settings open with the button at the end of the strip. Size of the map, contour lines, custom assets and updates are under *⋮*
- It also fits on a phone, upright and sideways

**Curbs for each road.** *Curb* in the settings of *Road* switches them on and off, for existing roads with *Edit line*:

- Five kinds: Concrete, Granite, Cobbles, Bricks and Sidewalk, 10 cm to 3 m wide
- *Curb height* lowers the road by up to 35 cm, with a real step that casts a shadow. The collision is a ramp, so nobody gets stuck. New curbs are 15 cm high, 0 is level
- The stones follow every bend, corner and road end without distortion and fit together at junctions. Corners are real circular arcs, and the curb is equally wide all the way around. Roads that already had a curb get this with *Edit line* → *Fit to terrain*
- *+ Custom curb …* makes your own from a texture that runs along the road
- The plain gray strip that paving and asphalt always had is gone. Existing roads have no curb until you switch it on

**Signals near water instead of sounds.** The add-on makes no sounds anymore, not even at waterfalls. `water_range_entered` and `water_range_exited` tell when the player character comes close to a river, the shore of the sea or a waterfall, so you can start your own there. The distances are in the inspector of the map under *Nearby Water*. *Waterfall Sound*, *Waterfall Volume* and *Waterfall Bus* are gone.

**Vertical walls for ponds.** *Vertical walls* in the settings of *Pond* makes them drop straight down instead of being a steep slope. The edge and the foot are slightly rounded, and tufts of grass grow over the edge. They stay that way when the pond is enlarged, partly filled in or smoothed, and also seen from a distance.

**Sets for custom roads, grounds and curbs.** 256 custom types instead of 16 are possible, and as many curbs. *Set* in the settings of a type puts it in a set such as *City* or *Forest*, and the selection can show one set at a time. Each map can mix up to 16 types from all sets, which costs no performance. In `terrain_assets.cfg` this is `set = "City"`.

New on the tablet and in the app:

- **Your own textures and models:** Everything with **+** works there too: grounds, roads, slope textures, walls, trees, objects, plants, grass and decals. Images may have any format, for example photos, models have to be GLB files. They end up in `terrain_objects/from_tablet/`
- **All settings:** Textures, tiles, relief, edges and colors, plus everything that the inspector shows for a type
- **New maps** next to the old one, also in Godot after sending
- **Buildings:** *Fit ground* levels the ground under them. Roads and walls dock to a TerrainConnector and follow when you move the building
- Each slider shows its value, and you can type in a number
- Grid size and shader of the maps

New everywhere:

- **Brush for trees, bushes, flowers and objects:** Under *Place*, *Draw: Brush* paints them freely, one kind or several mixed, with size and density. It replaces the *Scatter* tool
- *Remove*, *Smooth*, *Straight* and *45° steps* are also buttons, in addition to Shift and Ctrl
- **19 tools instead of 32.** *Height* is Raise and Lower, *Level* is Flatten and Plateau, *Smooth* also smooths shores, *Paint* also tints, *Lake & sea* also makes ponds. Walls, hedges, jetties and bridges are under *Build*, trees, bushes, flowers and objects under *Place*
- Bushes, flowers and objects are placed like trees: with a preview, size and rotation. **Shift** removes the nearest one. *Draw: Row* places several along a path, now for trees too
- Grass leaves paths clear, like foliage already did. *Only where it fits* switches that off
- If a map cannot hold any more grass models, you are told so. Before, painting simply did nothing
- *Edit line* can change how the depth of a river varies, not only the depth itself, and with **Ctrl** a point snaps in steps of 50 cm
- Roads and brushes can be as narrow as 10 cm in Godot too, as on the tablet

Faster and smaller:

- The standard ground shader takes about a third less time, with many ground textures or curbs about half. It looks the same
- **Phones:** Hard road edges and curbs hardly take any extra time. In the game, the ground along them is a small mesh of its own, and only that one draws them
- **Phones:** The ground is faster on maps without vertical pond walls or tinted spots, and with many ground textures of your own
- **Tablet:** Ground textures of your own only take up memory once they are used
- **Phones, tablet and browser:** The included ground textures take up 14 instead of 43 MB of graphics memory, without looking any different
- Maps load faster. A scene with three maps took about 40 % less time in a test on a PC, and models that several maps use are prepared only once
- Painting grounds and lakes on large maps no longer stutters, only what has changed goes to the graphics card

Fixed:

- A new map next to the sea lay too low, so water ran along the whole border
- Browser: After sending and reloading, changes that were already in Godot came back as unsent
- *Fit ground* counted the arrow of a TerrainConnector as part of the building

Removed:

- **Areas and spawn zones**, with their music, events and monsters. Their files in `terrain_objects/areas/` and `terrain_objects/zones/` are no longer needed
- *Only Visible* in the inspector. Godot leaves out what the camera does not see by itself
- Your own image as the shape of the *Tint* brush, and *Match to* for a single neighboring map. *Match all borders* does the same
- Converting projects from version 2.1.0 or older. Update to 3.0.0 first, which still does it
- `TerrainFoliageType.Wo` is now called `TerrainFoliageType.Where`
- The switch *Curb* of a look and of custom surfaces, and `curb` in `terrain_assets.cfg`. It now belongs to the road
- App and add-on must both be version 3.5.0

## 3.0.0

**The add-on is now completely in English:** the toolbar, dialogs, tablet page and app, but also all files, classes, functions and properties. Older projects have to be converted once.

- **Converting an older project:** After the update Godot restarts, and the add-on offers to do it for you. It renames `terrain_objekte/` to `terrain_objects/` and adjusts scenes, maps, types and your own scripts to the new names. Before that it copies every file it touches to `.godot/terrain_editor_update/before_english/`. Making your own backup first is still a good idea
- **Rings and rectangles:** River, Road, Walls, Jetties, Bushes, Flowers and Objects can draw just an *Outline*, for example a hedge around a garden or a river around a castle. The inside stays empty
- **Resizing shapes:** With *Edit line*, closed shapes get a frame. Its corners make them larger or smaller in proportion, its sides change only the width or the depth, and the cross in the middle moves them
- **Roads with a hard edge:** *Hard edge* ends a road exactly at its edge or curb, without grass and stones blending into each other. Brushes no longer change such a road, neither its surface nor its height. Existing roads get it with *Edit line*
- Rivers drawn by hand that end where they started close into a ring
- All of this also works on the tablet, in the browser and in the app
- App and add-on must both be version 3.0.0

## 2.1.0

- **Teich:** Beim Werkzeug *See* gibt es jetzt die Art *Teich*, in Godot, in der App und im Browser. Steile Wände mit der Textur deiner Abhänge, dunkler Grund und klares Wasser. Die Vorlagen *Blau*, *Wald* und *Schlamm* stellen alles auf einmal ein, Grund, klares Wasser, Felsrand und Tiefe gehen auch einzeln
- `wasserart_bei()` liefert dort `Teich`
- **Hecken** enden rund statt mit einer glatten Schnittfläche, auch eigene Modelle und schon gezogene Reihen. Im Typ stellt *Enden* das um
- Tablet: Beim Werkzeug *Bewegen* lassen sich die Namen über den Objekten mit *Namen zeigen* ausblenden, in der App und im Browser. Das Gerät merkt sich die Wahl
- App und Addon müssen beide Version 2.1.0 haben

## 2.0.0

- App: *Alle Modelle laden* auf dem Startbildschirm holt auch die Modelle von allem, was du selbst in die Szene gestellt hast. Häuser und Figuren sehen dann aus wie in Godot. Ausgeschaltet stehen dort wie bisher graue Boxen
- Browser: *Alle Modelle laden* gibt es auch dort, unter *Karte → Neu aus Godot holen* oder direkt beim Werkzeug *Bewegen*. Der Browser merkt sich die Wahl. Ihre Texturen sind dort kleiner als in der App
- Tablet: Objekte aus der Szene lassen sich auf allen drei Achsen verschieben und um alle drei drehen, mit farbigen Pfeilen und Ringen wie in Godot, auf Wunsch eingerastet. *Auf den Boden stellen* setzt sie wieder ab
- Tablet: Das Werkzeug heißt jetzt *Bewegen* und zeigt Ort und Drehung in der Statuszeile
- Tablet: See und Meer zeigen beim Malen nur eine blaue Fläche, wie Fluss und Straße. Becken, Ufer und Wasser entstehen beim Loslassen auf einmal, das kann bei großen Strichen kurz dauern. Das Malen selbst bleibt dafür flüssig
- Tablet: Nach anderen Strichen in der Nähe von Wasser hängt der Editor kaum noch. Das Meer wird nur neu gemessen, wenn es die Änderung etwas angeht, und in der App im Hintergrund
- iPad: Kritzeln, die Handschrifterkennung, hält Striche mit dem Apple Pencil nicht mehr zurück
- Tablet: Hängt der Editor kurz, folgt der Strich danach trotzdem dem ganzen Weg des Stifts. Vorher wurde daraus eine gerade Strecke zwischen Anfang und Ende
- Tablet: App und Browser zeichnen höchstens 60 Bilder je Sekunde, nach 15 Sekunden ohne Eingabe 30 und nach 60 Sekunden 10. Die nächste Berührung weckt sie sofort. Das spart Akku und hält das Gerät kühler
- Seen und Meer: Das Loslassen geht deutlich schneller, auch in Godot, und Rückgängig braucht weniger Speicher
- Behoben: *Ufer bleibt begehbar* flachte auch fremde Ufer in bis zu 50 m Entfernung ab. Jetzt ändert ein Strich nur noch sein eigenes Gewässer
- App und Addon müssen beide Version 2.0.0 haben

## 1.9.0

- **App für iPad und iPhone:** dieselbe Bedienung wie im Browser, gezeichnet wird nativ mit Metal. Sie wird unsigniert auf GitHub gebaut, das README beschreibt, wie sie aufs Gerät kommt
- App: Eigene Modelle erscheinen mit ihren Materialien, Texturen und Shadern statt als graue Box. Sie bleiben auf dem Gerät gespeichert, danach lädt die App nur, was neu ist
- App: Beim Verbinden steht da, wie viele Assets schon geladen sind. Danach bereitet sie alle Böden, Modelle und Shader vor, damit beim Malen nichts mehr hängt
- App: Die letzte Karte lässt sich auch ohne Verbindung öffnen und später senden
- Tablet: Figuren, Häuser und anderes, was du selbst in die Szene gestellt hast, erscheint als graue Box und lässt sich unter *Ändern → Verschieben* mit dem Stift versetzen. In Godot nimmt Strg + Z es zurück

## 1.8.2

- Tablet: Der Boden wird mit dem schnellen Shader gezeichnet, der bisher nur auf Android und iOS von selbst galt. Das Bild braucht deutlich weniger Grafikzeit, Pinselkreis und Höhenlinien bleiben
- Tablet: Weitermalen an einem vorhandenen Meer ist wieder so flüssig wie vor den Wellen
- Tablet: Nach einem Strich am Meer hängt der Editor viel kürzer. Wasser und Wellen folgen in den Bildern danach
- Meer: Wasserflächen entstehen auch in Godot schneller, sie sehen genauso aus wie vorher

## 1.8.1

- Eigene Assets: `[mitgeliefert]` in `terrain_assets.cfg` nimmt mitgelieferte Typen, Böden und Hangtexturen aus der Auswahl, alle mit `ausblenden = true` oder einzeln. Fertige Karten behalten sie, auch auf dem Tablet stehen sie nicht mehr zur Wahl

## 1.8.0

- **Entfernt: Sprungkanten,** mit ihrem Signal `sprungkante`. Karten mit Sprungkanten laden weiter, der Boden behält seine Form. Verbindungen zu dem Signal im eigenen Code bitte löschen
- Abhänge: Die Textur steht jetzt als *Hangtextur* unter *Boden*. Einen Abhang anklicken oder in der Liste wählen, dann bekommt er als Ganzes die neue Textur
- Abhänge: *Bemalen* wirkt auch auf Fels. So kommen Erde, Moos oder Wiese stellenweise darauf, Umschalt legt den Fels wieder frei
- Fläche statt Pinsel: Bei 15 Werkzeugen lässt sich eine runde oder eckige Fläche aufziehen, die beim Loslassen auf einmal fertig ist
- *Reihen* ist aufgeteilt: Stege und Brücken stehen bei *Wasser*, Mauern bei *Boden*, Bäume, Büsche und Blumen bei *Pflanzen*, der Rest als *Objekte* bei *Details*
- Zwei Brücken aus Holz und Stein, die sich von Ufer zu Ufer spannen
- Jeder Typ hat ein Vorschaubild. Eigene Stege, Brücken, Mauern und Pflanzen lassen sich je Werkzeug anlegen, das Spec-Sheet beschreibt wie
- *Linie ändern* geht auch mit Mauern, Zäunen, Hecken, Stegen und Brücken: Punkte verschieben, Ecken setzen, gegen ein anderes Modell tauschen, löschen. Reihen aus älteren Karten werden erkannt
- *Linie ändern*: Zwei Linien derselben Art zu einer verbinden, zum Beispiel zwei Flüsse oder zwei Mauern
- *Gras*: Neben gezeichneten Halmen gibt es fertige Modelle, sechs mitgeliefert (Horstgras, Wiesengras, Weizen, Schilf, Pampasgras, Trockengras) und beliebig viele eigene. Dichte, Höhe und Breite gelten je Stelle, auch auf dem Tablet
- Eigene Assets: Dateien in `res://assets/terrain_editor` werden zu Typen. `terrain_assets.cfg` ordnet sie zu, für neue schreibt ein Klick in der Leiste den Eintrag
- Behoben: Tauschte man das Modell eines gerade erst benutzten Typs, zeigte die Karte es erst nach dem nächsten Laden
- Meer: Wellen heben sich, laufen auf den Strand und wieder zurück und lassen nassen Sand zurück. Treibende Dinge gehen mit. Höhe, Abstand und Tempo stehen im Inspektor unter *Meer*, Höhe 0 lässt es still liegen wie bisher. `wasserhoehe_bei()` geht mit den Wellen, neu ist `meereswelle_bei()`
- Kreuzungen: Straßen, Mauern, Zäune, Hecken, Stege, Brücken und Flüsse rasten an beliebigen Stellen aneinander ein und bewegen sich dort gemeinsam. Straßen münden mit runden Ecken, Flüsse teilen und vereinen sich. Auch auf dem Tablet
- Neuer Node *TerrainVerbinder*: An ein Haus oder Tor gehängt, rasten Straßen, Mauern, Hecken, Stege und Brücken daran ein. Verschiebst du das Objekt, ziehen sie nach
- Straßen: *Ungenau* lässt Rand und Breite zufällig schwanken, auch nachträglich unter *Linie ändern*
- *Bäume* werden einzeln von Hand gesetzt, mit Vorschau an der Maus, Größe und Drehung. Baumreihen gibt es nicht mehr, Wälder malt *Streuen*
- *Hohes Gras* heißt jetzt *Gras*: Einstellbar sind Dichte (Halme je Büschel), Höhe und Breite der Halme und die Zahl der Büschel je Quadratmeter, auch verschieden auf einer Karte. Als hohes Gras zählt es im Spiel ab 0,5 m. Neu ist `grashoehe_bei()`
- Foliage: Bis 100 statt 16 Pflanzen je Quadratmeter, eingetippt auch mehr. Dichter Bewuchs entsteht im Spiel über mehrere Bilder verteilt
- Behoben: Rückgängig nach dem Ändern einer Linie löschte daneben gewählte Hangtexturen
- Hangtextur, Fläche, Stege, Brücken, einzelne Bäume, das neue Gras und das Verbinden gibt es auch auf dem Tablet
- Handys: Der Boden hat eine schnelle Fassung, die auf Android und iOS von selbst gilt. Auf einem OnePlus 7 Pro war die volle rund zehnmal langsamer. Mit *Shader* unten in der Werkzeugleiste gilt sie auch im Editor und am PC
- Handys: Die Beispielszene läuft auf einem OnePlus 7 Pro jetzt mit 60 statt 42 Bildern je Sekunde. Der Boden wird nach Bäumen und Gras gezeichnet, liest weniger Texturen, rechnet das Himmelslicht nur einmal aus (*Himmelslicht Fest*) und wird in der Ferne früher gröber
- Handys: Kein Haken mehr beim ersten Umsehen. Das Terrain übersetzt seine Shader schon beim Laden, und das Beispielprojekt hebt sie bis zum nächsten Start auf
- Handys: Aufkleber auf dem Boden bremsen nicht mehr, und es sind alle zu sehen, nicht nur acht je Raster
- Beispielszenen: Monster und Spielfigur haben nur noch einen Bruchteil der Dreiecke, die Sonne nutzt auf Handys zwei Schattenstufen bis 50 m
- Compatibility-Renderer (OpenGL, auch ältere Handys und der Tablet-Editor): Bäume, Steine, Mauern, Gras und Randsteine sind nicht mehr zu dunkel, Farben mischen sich wie in den anderen Renderern
- Beispielszenen: Unter OpenGL ist das Licht nicht mehr viel zu hell
- Felskanten: Das Gras wächst oben und unten weiter in den Fels und zieht sich an Ecken hoch, die harten Kanten am Fuß der Klippen verschwinden
- Beispielszenen: Touch-Steuerung für Handy und Tablet, Anzeige der Bildrate und ein Export-Preset für Android

## 1.6.0

- Tablet: Bis zu vier zusammenhängende Karten auf einmal bearbeiten. Alle Werkzeuge malen über die Grenze weiter, *An Godot senden* bringt alle geänderten Karten zurück, mit einem Strg + Z rücknehmbar
- Tablet: Unter *Karten* einzelne Karten ausblenden. Sie bleiben dann unverändert
- Kartengrenzen automatisch angleichen, auf dem Tablet unter *Karten*, in Godot unter *Anschließen*: für alle zusammenhängenden Karten auf Knopfdruck oder nach jedem Strich am Rand
- Tablet: Flüsse, Straßen, Reihen und Sprungkanten zeigen beim Ziehen wieder ihre Spur, Flüsse gleich in Wasserfarbe. Sie bleibt stehen, bis das Ergebnis da ist
- Tablet: Das Wasser ist nach dem Loslassen deutlich früher zu sehen, Strömung und Umgebung folgen kurz danach
- Tablet: Auf langsamen Geräten wird das 3D-Bild von selbst etwas gröber, damit es flüssig bleibt
- Lange Flüsse sind auch in Godot schneller fertig
- Behoben: An Wasserfällen standen neben der Kante weiße Zacken und Streifen ab, vor allem bei schrägen Flüssen und am Berg
- Behoben: Schwimmende Gegenstände schaukelten in Pause und Zeitlupe nach der echten Uhr weiter
- Behoben: Flach auf den Kartenrand geschaut, traf der Pinsel dort manchmal nichts

## 1.5.0

- Karten auf dem Tablet zeichnen: *Auf dem Tablet bearbeiten* öffnet die Karte per QR-Code im Browser, etwa auf dem iPad mit Stift. *An Godot senden* bringt die Änderungen zurück, mit Strg + Z rücknehmbar. Eigene Texturen kommen mit, eigene Modelle erscheinen dort als Box
- Neues Werkzeug *Abhang*: Vorsprünge und Nischen einzeichnen, Hänge ausbeulen, steiler machen oder zerklüften
- Abhänge sehen jetzt wie eine Bergwand aus. Acht Texturen zur Wahl, für alle Hänge oder stellenweise gemalt, alle austauschbar, dazu bis zu 24 eigene. Die bisherige heißt *Bruchstein*
- Bis zu 16 eigene Straßen und Böden statt acht
- Der Boden braucht weniger Grafikzeit: Der Shader lädt und rechnet nur noch, was auf der Karte gemalt ist
- Behoben: Strg + Z nach *Linie ändern* stellte auf Karten ohne Wasser nicht alles wieder her
- Bäume und Pflanzen für Abhänge: Hangkiefer, krummer Laubbaum, Hangbusch, Hangfarn, Efeu und Polsterblumen, eigene Modelle möglich
- Neues Werkzeug *Gebiet*: Städte, Routen und Ereignisse markieren, mit Signalen für dein Spiel und weich wechselnder Musik
- Verdecktes hinter Hügeln und Klippen lässt sich beim Zeichnen weglassen (*Huegel Verdecken*)
- **Strg** glättet jetzt bei allen Höhenpinseln, ohne das Werkzeug zu wechseln
- *Höher* und *Tiefer* können nur Senken füllen oder nur Kuppen abtragen
- *Ebnen* auf eine feste Höhe, eingetippt oder aus dem Gelände aufgenommen
- *Höher* und *Tiefer* mit 16 Formen für Berge, Hügel und Grate, als Stempel mit Vorschau oder wachsend, drehbar, auch mit eigenen Bildern
- *Bemalen* und *Tönung* nur auf flachem oder nur auf steilem Boden
- Höhe und Neigung unter der Maus in der 3D-Ansicht, dazu Höhenlinien auf dem Boden
- Flüsse an Bergen überarbeitet: Sie graben sich in den Hang und fallen in Stufen mit Becken, statt als schräge weiße Fläche hinunterzulaufen. Mäßig steile Stücke werden zu Stromschnellen, das Ufer an Steilhängen ist aus Fels
- Neuer Pinsel *Ufer glätten* rundet Ecken, Spitzen und Kerben an Flüssen, Seen und Meer. Mit **Strg** geht das auch direkt bei *See* und *Meer*
- Unter einem Wasserfall ist der Fluss so breit wie überall, das runde Becken am Fuß ist weg
- *Linie ändern* zeigt am markierten Punkt Achsen: X und Z verschieben ihn genau, Y hebt oder senkt ihn, Strg rastet ein. Jeder Punkt behält seine Höhe, wenn du andere bewegst
- *Linie ändern* passt Flüsse und Straßen mit einem Klick an verändertes Gelände an
- Behoben: *Entf* bei *Linie ändern* fragte zusätzlich, ob das ganze Terrain gelöscht werden soll
- Behoben: Neben Wasserfällen am Berg hing Wasser in der Luft, und schräge Flüsse stießen mit harter Kante an den Fall
- Behoben: *Glätten* ließ mit großen Pinseln manche kurzen Wellen einfach stehen

## 1.0.0

Erste öffentliche Version des Goddot Terrain Editors für Godot 4.8.

**Enthalten**
- Gelände formen: anheben, absenken, glätten, ebnen, Plateaus und Rampen
- Böden und Straßen mit Normal Maps und Parallax-Effekt, eigene Texturen und Typen möglich
- Flüsse, Seen und Meer mit einstellbarer Tiefe, dazu automatische Wasserfälle und Stege
- Flüsse mit Strömung: Figuren und Treibgut werden mitgenommen, im Wasser entstehen Wellen und Kielwasser
- Hecken, Zäune, Mauern, Bäume, Streuobjekte und dichter Bewuchs, alles durch eigene Modelle ersetzbar
- Aufkleber für alle Oberflächen und Farbtönung des Bodens, auch mit eigenen Bildern
- Hohes Gras, Sprungkanten und Spawn-Zonen für sichtbare Monster, auf Wunsch von Anfang an gefüllt
- Flüsse, Straßen und Sprungkanten nachträglich verschieben, umstellen oder löschen
- Gebäude setzen und den Boden darunter anpassen
- LOD-Stufen für Modelle und Boden mit weichen Übergängen
- Rastergröße wählbar (8, 16 oder 32 m), nicht sichtbare Raster lassen sich im Spiel ausblenden
- Karten nahtlos aneinander anschließen
- Update-Knopf in der Werkzeugleiste

**Installieren:** `godot_terrain_editor.zip` in den Projektordner entpacken und das Plugin in den Projekteinstellungen aktivieren. Mehr dazu in der README.
