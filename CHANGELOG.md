# Änderungen

Der Abschnitt zur jeweiligen Version wird zum Text des Releases auf GitHub.

## Nächste Version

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
