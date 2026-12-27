# Änderungen

Der Abschnitt zur jeweiligen Version wird zum Text des Releases auf GitHub.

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
