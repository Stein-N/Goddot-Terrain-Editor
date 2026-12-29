# Goddot Terrain Editor

Leichtgewichtiges Godot-Addon zum Malen von Spielwelten für 3D-Rollenspiele: Gelände, Straßen, Flüsse, Seen, Meer, Hecken, Zäune, Bäume, Blumenwiesen, Gras, Stege, Brücken, Städte und Routen mit eigener Musik und Spawn-Zonen für sichtbare Monster. Reines GDScript, getestet mit Godot 4.8.

## Ausprobieren

Dieses Projekt in Godot öffnen und F5 drücken. Zum Malen `beispiel/beispiel.tscn` öffnen und den Node `TerrainWelt` anklicken. `beispiel/kueste.tscn` zeigt Meer, Strand und Flussmündung. `beispiel/schau.tscn` zeigt alle Werkzeuge auf zwei verbundenen Karten, dort mit F6 starten.

## Installieren

1. Auf der [Release-Seite](https://github.com/Stein-N/Goddot-Terrain-Editor/releases/latest) die Datei `godot_terrain_editor.zip` herunterladen.
2. Das ZIP in den Projektordner entpacken, in dem deine `project.godot` liegt. Danach gibt es dort `addons/terrain_editor/`.
3. Das Projekt in Godot öffnen und unter *Projekt → Projekteinstellungen → Plugins* den **Goddot Terrain Editor** aktivieren.
4. In einer 3D-Szene den Node **TerrainWelt** hinzufügen. Links erscheint die Werkzeugleiste.

## Aktualisieren

Ganz unten in der Werkzeugleiste steht **Version … · Update suchen**. Erst ein Klick darauf fragt bei GitHub nach, von selbst geht das Addon nie ins Netz. Ins Internet geht es sonst nur einmal je Version, wenn du [das Tablet](#auf-dem-tablet-zeichnen) benutzt.

Gibt es eine neue Version, siehst du zuerst, was sich geändert hat, und entscheidest dann. Das Paket wird vollständig geprüft, bevor etwas geschrieben wird. Danach werden offene Szenen gespeichert und Godot startet neu.

- Ersetzt wird nur `addons/terrain_editor/`. Eigene Änderungen in diesem Ordner gehen dabei verloren.
- Deine Karten und alles in `terrain_objekte/` bleiben unberührt.
- Klappt das Schreiben nicht, stellt das Addon die alte Version wieder her. Die letzte Sicherung liegt in `.godot/terrain_editor_update/sicherung/`.

Von Hand geht es auch: Godot schließen, den Ordner `addons/terrain_editor/` löschen und das neue ZIP entpacken.

## Werkzeuge

| Werkzeug | Was es macht | Mit Umschalt |
| --- | --- | --- |
| Höher / Tiefer | Boden anheben oder absenken, solange du drückst. Mit einer Form auch ganze Berge per Klick | umgekehrt |
| Glätten | Hügel und Kanten weicher machen. Geht auch mit **Strg** bei den anderen Höhenpinseln | |
| Ebnen | Alles auf die Höhe des ersten Klicks oder auf eine feste Höhe bringen | |
| Plateau | Genau eine Stufe hinauf, mit steiler Kante. Beim Loslassen wird sie geglättet | eine Stufe hinab |
| Rampe | Von unten nach oben ziehen | |
| Abhang | Vorsprünge einzeichnen, Hänge ausbeulen, steiler machen oder zerklüften | Nische, eindrücken, weicher |
| Bemalen | Wiese, Erde, Sand, Fels, Waldboden, Pflaster, Asphalt, Kies, auch auf Abhängen | zurück zu Wiese, am Abhang zu Fels |
| Hangtextur | Einen Abhang wählen und ihm als Ganzes eine Textur geben | |
| Straße | Weg ziehen, der Boden darunter wird geebnet. **Ungenau** lässt den Rand schwanken wie bei einem ausgetretenen Weg | |
| Mauern | Mauern und Zäune als Linie oder Kurve | |
| See | Wasser malen, das Becken entsteht von selbst. Im Wasser ansetzen vergrößert den See. Als **Teich** mit steilen Felswänden und dunklem Grund | zuschütten |
| Fluss | Lauf ziehen, das Wasser fließt zum tieferen Ende und mündet in Seen. An steilen Abbrüchen entsteht ein Wasserfall | |
| Meer | Wie See, mit breitem Sandstrand. Alle Teile einer Karte stehen gleich hoch | zuschütten |
| Ufer glätten | Harte Ecken, Spitzen und Kerben am Ufer von Flüssen, Seen und Meer runden, zum Beispiel an einer Mündung. Geht auch mit **Strg** bei See und Meer | |
| Stege | Vom Ufer aufs Wasser ziehen. Der Steg liegt knapp über dem Wasser, an Land auf dem Boden | |
| Brücken | Von einem Ufer zum anderen ziehen. Die Brücke spannt sich zwischen beiden Enden | |
| Bäume | Setzt einzelne Bäume genau an die Maus, mit Vorschau, Größe und Drehung | den nächsten Baum entfernen |
| Büsche / Blumen | Ein Klick setzt eines, Ziehen eine Reihe. Hecken stehen bei den Büschen | |
| Streuen | Einzelne größere Dinge wie Steine und Büsche locker verteilen, mehrere auswählen mischt sie. Eigene Typen für Abhänge | gewählte entfernen |
| Foliage | Dichter Bewuchs: Blumenwiese, kurzes Gras, Farn, Seegras | gewählte entfernen |
| Gras | Gras vom kurzen Rasen bis zur hohen Wiese, mit einstellbarer Dichte, Höhe und Halmbreite. Es wiegt sich im Wind und weicht der Figur aus | entfernen |
| Aufkleber | Moos, Risse, Laub, Pfützen, Spuren und eigene Bilder auf Boden, Felsen, Mauern und Modelle kleben | entfernen |
| Tönung | Boden heller, dunkler oder bunt färben | zurück zur normalen Farbe |
| Objekte | Steine und alles, was sonst nirgends hineinpasst, zum Beispiel Laternen | |
| Gebiet | Städte, Routen und Ereignisse markieren, zum Beispiel für Musik | gewähltes entfernen |
| Spawn-Zone | Malen, wo Monster sichtbar umherlaufen | entfernen |
| Anschließen | Zwei Karten nahtlos verbinden | |
| Linie ändern | Flüsse, Straßen, Mauern, Hecken, Stege und Brücken nachträglich verschieben, umstellen, verbinden oder löschen | |
| Radierer | Entfernt Pflanzen, Zäune und Gras, auf Wunsch auch Straßen | |

- **Strg + Mausrad** ändert die Pinselgröße, **Strg + Umschalt + Mausrad** dreht die Pinselform.
- Unten in der 3D-Ansicht stehen Höhe und Neigung unter der Maus, beim Malen auch der Unterschied zur Stelle, an der du angesetzt hast.
- **Höhenlinien** ganz unten in der Leiste zeichnet Linien gleicher Höhe auf den Boden, jede fünfte kräftiger. Im Spiel sind sie nicht zu sehen.
- Neben jedem Regler steht sein Wert. Hineinklicken, eintippen, **Enter**. **Esc** bricht ab.
- **Strg** bei Höher, Tiefer, Ebnen, Plateau und Abhang: glätten, solange du malst. Es zählt die Größe des gewählten Werkzeugs und die Stärke von *Glätten*. Strg vor dem Klick drücken, der Kreis wird dann blau.
- **Strg** beim Ziehen von Linien: gerade Linie. **Strg + Umschalt**: in 45°-Schritten.
- **Strg + Z** macht jeden Strich rückgängig.
- Mit **Auswählen** klickst du wieder normal in der Szene.
- Fels an Hängen heißt: ab 45° zu steil. Das passt zur Voreinstellung von `CharacterBody3D`.

## Pinsel oder Fläche

Bei den meisten Werkzeugen steht in den Optionen **Werkzeug: Pinsel / Fläche** und darunter **Form: Rund / Eckig**.

- **Pinsel** malt, solange du drückst.
- **Fläche** ziehst du mit gedrückter Maustaste von einer Ecke zur anderen auf. Beim Loslassen ist sie auf einmal fertig. *Rund* ergibt einen Kreis oder eine Ellipse, *Eckig* ein Rechteck. **Strg** beim Ziehen macht die Seiten gleich lang, **Esc** bricht ab. Unten steht, wie groß sie gerade ist.
- **Umschalt** beim Ansetzen kehrt das Werkzeug um wie beim Pinsel.
- Bei *Höher* und *Tiefer* stellst du ein, um wie viel Meter sich die Fläche ändert. *Rand* bestimmt, wie breit sie außen ausläuft, 0 gibt eine harte Kante.

Das geht mit Höher, Tiefer, Glätten, Ebnen, Plateau, Bemalen, Tönung, Gras, Foliage, Streuen, Radierer, See, Meer, Gebiet und Spawn-Zone. Flächen liegen immer parallel zum Kartenrand.

## Berge und Hügel stempeln

Bei *Höher* und *Tiefer* gibt es 16 fertige Formen: Hügel, Berge, Gipfel, Grate, ein Ringwall und ganze Bergmassive.

- **Als Stempel** setzt ein Klick die Form genau einmal, in der eingestellten Höhe und bis 100 m breit. Beim Anheben siehst du vorher als Vorschau, was entsteht. Ohne den Haken wächst die Form, solange du drückst.
- **Drehung** und **Jedes Mal anders drehen** sorgen dafür, dass sich Berge nicht gleichen.
- **+ Eigenes Bild …** nimmt ein Graustufenbild: Weiß hebt am stärksten, Schwarz gar nicht. Zum Rand hin blendet es von selbst aus, von breiten Bildern zählt die Mitte. Am feinsten sind Bilder im Format EXR, PNG kennt nur 256 Höhenstufen. Eigene Bilder bleiben in der Auswahl, bis du den Editor schließt.
- Das Gelände hat alle 50 cm einen Höhenpunkt. Feine Grate kommen deshalb erst ab etwa 20 m Größe gut heraus.

## Senken füllen und auf Höhe bringen

- **Nur Senken füllen** bei *Höher* hebt nur an, was tiefer liegt als die Stelle, an der du ansetzt. Gräben und Löcher füllen sich bis zu dieser Höhe, der Rest bleibt stehen.
- **Nur Kuppen abtragen** bei *Tiefer* ist das Gegenstück. **Umschalt** wechselt zwischen beiden.
- **Feste Höhe** bei *Ebnen* bringt getrennte Flächen auf genau dieselbe Höhe. Wert einstellen oder **Höhe aufnehmen** anklicken und danach eine Stelle im Gelände.

## Abhänge formen und bepflanzen

**Abhang** hat vier Formen:

- **Vorsprung** zeichnet eine ebene Nase in den Hang, auf der man stehen kann. Sie bleibt auf der Höhe, an der du ansetzt, auch wenn die Maus beim Ziehen wandert. Mit **Umschalt** gräbst du stattdessen eine Nische hinein. Ringsum läuft sie weich in den Hang aus, *Übergang* stellt ein, wie breit. An hohen Wänden wird er von selbst bis zu doppelt so breit. *Unruhig* macht den Rand unregelmäßig wie gewachsenen Fels.
- **Ausbeulen** schiebt den Hang nach außen, solange du drückst, mit **Umschalt** nach innen. Fuß und Oberkante bleiben gleich hoch. Ein Strich schiebt höchstens um gut die Hälfte des Pinselradius, für mehr noch einmal ansetzen.
- **Steiler** macht aus einem sanften Hang eine Wand. Setz dafür in seiner Mitte an, der Pinsel sollte von oben bis unten reichen.
- **Zerklüften** gibt glatten Wänden Rippen und Rinnen.

Auf ebenem Boden ändern die vier Formen nichts. Echte Überhänge, unter denen man hindurchgehen kann, sind mit diesem Terrain nicht möglich, siehe *Grenzen*.

**Texturen für Abhänge** gibst du mit **Hangtextur** unter *Boden*. Jeder Abhang besteht ganz aus einer Textur:

1. Den Abhang im Gelände anklicken oder in der Liste wählen. Dort steht der größte zuerst, mit Himmelsrichtung und Höhe. Der gewählte ist umrandet.
2. Die Textur anklicken. Der ganze Abhang ändert sich auf einmal. Bergwand, Schichtfels, Schiefer, Moosfels, Kalkfels, Erdhang, Eiswand und Bruchstein sind dabei.

- **Was ein Abhang ist:** zusammenhängender Boden, der als Fels zu sehen ist, weil er steil ist oder du mit **Bemalen** *Fels* darauf gemalt hast. Baust du ihn später aus, bekommt der neue Teil dieselbe Textur.
- **Feinheiten:** Mit **Bemalen** malst du Erde, Waldboden, Wiese oder jeden anderen Boden direkt auf den Fels, mit **Tönung** färbst du ihn. Eine kleinere *Stärke* deckt nur halb. **Umschalt** legt den Fels wieder frei.
- **Für alle Abhänge:** Textur wählen und **Als Standard für alle Abhänge** anklicken. Das gilt für jeden ohne eigene Textur, auf allen Karten mit demselben Aussehen.
- **Eigene:** **+ Eigene Textur …** macht aus einer kachelbaren Textur eine Felswand, mit Name, Kachelgröße und Relief. 24 sind möglich.
- **Austauschen:** Auch jede mitgelieferte lässt sich unter **Textur** ersetzen, der Papierkorb daneben holt das Original zurück.
- **Relief:** Der Regler stellt bei jeder Textur Normal Map und Parallax ein, 0 ist glatt.

Hatte ein Abhang in einer älteren Karte mehrere Texturen, steht *gemischt* dabei. Er bleibt so, bis du ihm eine neue gibst. Im Spiel liefert `terrain.fels_bei(ort)` den Namen, zum Beispiel für Schrittgeräusche. Die Bergwand ist zugleich der Boden *Fels*: Was du an einem von beiden änderst, gilt auch für den anderen.

**Pflanzen für Abhänge** stehen bei **Streuen** unter *Für Abhänge*: Hangkiefer, krummer Laubbaum, Hangbusch, Hangfarn, Efeu und Polsterblumen. Sie wachsen ab etwa 37° Neigung aus der Wand heraus, alle anderen Typen nur auf flacherem Boden. Wählst du beides, bepflanzt ein Strich Wand und Wiese zugleich. Formst du den Hang später um, gehen sie mit. Einzelne setzt du mit einem Klick bei **Bäume**, **Büsche** oder **Blumen**.

**+ Eigener Typ für Abhänge …** nimmt deine Modelle. Wie sie ausgerichtet sein müssen, steht im [Spec-Sheet](addons/terrain_editor/MODELLE.md).

## Linien nachträglich ändern

Mit **Linie ändern** zeigt die 3D-Ansicht alle Flüsse, Straßen, Mauern, Zäune, Hecken, Stege und Brücken als farbige Linien:

- **Anklicken** markiert eine Linie. Links stehen dann ihre Einstellungen, zum Beispiel Breite, Tiefe oder Belag.
- **Punkt ziehen** verschiebt sie. **Auf der Linie ziehen** setzt einen neuen Punkt.
- **Punkt anklicken** zeigt drei Achsen für genaues Verschieben. **X** (rot) und **Z** (blau) schieben ihn nur in diese Richtung, **Y** (grün) hebt oder senkt ihn. Neben dem Punkt steht, wo er gerade liegt. Mit **Strg** rastet er in Schritten von 0,5 m ein.
- **Entf** löscht den markierten Punkt, ohne markierten Punkt die ganze Linie. **Esc** hebt die Markierung auf.
- **Mit anderem Fluss verbinden …**, **Mit anderer Mauer verbinden …** und so weiter macht aus zwei Linien derselben Art eine. Danach die zweite Linie anklicken, grün siehst du vorab, was entsteht. Verbunden werden die beiden Enden, die sich am nächsten sind, eine Lücke dazwischen wird gefüllt. Breite, Tiefe, Belag und Modell gibt die zuerst markierte vor.
- **Kreuzungen:** Zieh einen Punkt auf eine andere Linie derselben Art, er rastet dort ein. Näheres unter [Kreuzungen und Einmündungen](#kreuzungen-und-einmündungen).
- **Ungenau** stellt bei Straßen ein, wie stark Rand und Breite schwanken. **Anderer Rand** würfelt sie neu.
- **An Gelände anpassen** zieht einen Fluss oder eine Straße auf demselben Weg noch einmal, zum Beispiel nachdem du dort einen Berg gestempelt hast. Flüsse aus älteren Versionen bekommen so die neuen Wasserfälle.

**Mauern, Zäune, Hecken, Stege und Brücken** haben zwei Dinge mehr:

- **Austauschen:** Links stehen alle Modelle derselben Kategorie. Ein Klick macht zum Beispiel aus der Steinmauer eine Stadtmauer.
- **Punkt ist eine Ecke:** Dort knickt die Reihe scharf ab, statt rund weiterzulaufen. Verbindest du zwei Mauern im Winkel, entsteht die Ecke von selbst.

Auch Reihen aus älteren Karten lassen sich so ändern, das Addon erkennt sie an ihren Teilen. Hat der Radierer eine Mauer zerteilt, wird aus jedem Rest eine eigene Linie. Eine Y-Achse haben Reihen nicht, sie folgen dem Boden, Brücken ihren beiden Enden. Zieht man ein Ende nah an eine andere Reihe desselben Modells, rastet es dort ein.

Die Höhe eines Punkts zählt ab dem Boden unter ihm, dazwischen läuft die Linie weich von einem zum nächsten. Jeder Punkt bewegt sich für sich, die anderen bleiben, wo sie sind. Straßen bekommen so einen Damm oder Einschnitt, Flüsse liegen höher oder tiefer. Bergauf fließt ein Fluss dabei nie: Von einem gehobenen Punkt läuft das Wasser nach beiden Seiten hinunter, in einen gesenkten von beiden Seiten hinein. Liegt ein Punkt in einem See oder einem anderen Fluss, gibt dessen Wasser die Höhe vor. Straßen, die den Boden nicht ebnen, haben keine Y-Achse.

Wo die Linie lag, kommt der alte Boden zurück. Was du seitdem mit anderen Pinseln gemacht hast, bleibt erhalten. Andere Linien, die sie kreuzen, werden passend neu gezeichnet. Mit *Ufer glätten* gerundete Stellen verschwinden mit dem alten Lauf, am neuen fährst du bei Bedarf noch einmal darüber. Flüsse und Straßen aus sehr alten Karten kennt das Addon nur als fertigen Boden, sie lassen sich nicht mehr ändern.

## Bäume setzen

**Bäume** zeigt den nächsten Baum durchsichtig an der Maus. Loslassen setzt genau diesen. Mit gedrückter Maustaste lässt er sich vorher noch verschieben, **Esc** bricht ab.

- **Größe** und **Drehung** stellst du links ein, schneller mit **Strg + Mausrad** und **Strg + Umschalt + Mausrad**.
- **Jeden etwas anders** dreht jeden Baum zufällig, ändert leicht seine Größe und wechselt die Modelle. Ohne den Haken werden alle genau wie eingestellt, und du wählst das Modell selbst.
- **Umschalt** umkreist den nächsten Baum rot, ein Klick entfernt ihn.
- Einen ganzen Wald malst du weiter mit **Streuen**.

## Gras

**Gras** malt gezeichnete *Halme* oder fertige Modelle: Horstgras, Wiesengras, Weizen, Schilf, Pampasgras und Trockengras. **+ Eigenes Grasmodell …** fügt eigene hinzu. Bei Modellen stellst du **Dichte** in Büscheln je Quadratmeter, **Höhe** und **Breite** ein, jede Stelle merkt sich Modell und Werte. Auch sie wiegen sich im Wind, weichen der Spielfigur aus und zählen ab 0,5 m Höhe als hohes Gras. Darübermalen tauscht das Modell. Bis 255 verschiedene passen auf eine Karte.

Die *Halme* haben vier Regler: **Dichte** sagt, wie viele Halme jedes Büschel hat, 1 bis 60. Dazu kommen **Höhe** in Metern, **Breite** der Halme in Zentimetern und **Büschel** je Quadratmeter. **Rasen**, **Wiese** und **Hoch** stellen sie passend ein. Jede Stelle der Karte merkt sich ihre Werte, kurzer Rasen und hohes Gras passen also nebeneinander. Nochmal darübermalen ändert vorhandenes.

Im Spiel gilt Gras ab 0,5 m als hohes Gras. Nur dann liefert `terrain.ist_hohes_gras(ort)` wahr, und nur dann kommen die Signale `hohes_gras_betreten`, `hohes_gras_verlassen` und `hohes_gras_schritt`. Die genaue Höhe nennt `terrain.grashoehe_bei(ort)`, 0 heißt kein Gras. Gras aus älteren Karten bleibt, wie es war, 0,75 m hoch.

## Eigene Modelle

Mitgeliefert sind Steg, zwei Brücken, Zaun, drei Mauern, Hecke, Bäume, Büsche, Blumen, Steine und Pflanzen für Abhänge. Jedes Werkzeug zeigt seine Typen mit Vorschaubild. Nach dem Anklicken stehen darunter die Modelle:

- **Auf ein Modell klicken** ersetzt es. Schon gesetzte Hecken und Bäume ändern sich mit.
- **+ Modell hinzufügen …** mischt weitere Varianten dazu.
- **Original wiederherstellen** holt das mitgelieferte Modell zurück.
- **Weitere Einstellungen …** öffnet Name, Kategorie, Zufall und Kollision im Inspektor.

**Eigene Stege, Brücken, Mauern, Bäume, Büsche, Pflanzen und Objekte** legst du bei ihrem Werkzeug an, zum Beispiel mit **+ Eigene Brücke …**. Erst wählst du die Modelle, dann ein **Vorschaubild**. Es gehört zu jedem Typ dazu, das Format ist egal. Liegt neben `meine_bruecke.glb` ein Bild `meine_bruecke.png`, wird es von selbst genommen. Die Einstellungen, die eine Brücke oder Mauer braucht, setzt das Addon gleich mit.

Eigene Typen aus älteren Versionen bleiben erhalten: Ketten stehen bei den Mauern, schwimmende bei den Stegen, alles andere bei *Objekte*. Unter *Kategorie* im Inspektor ziehst du sie um, unter **Vorschau** bekommen sie ihr Bild.

## Gebäude

Gebäude setzt du als normale Szenen in Godot, so behalten sie Türen, Skripte und Licht. Danach das Gebäude markieren und über der 3D-Ansicht auf **Boden anpassen** klicken:

- Der Boden wird unter der Grundfläche eben und läuft ringsum weich aus. Das Gebäude bleibt, wo es ist.
- Gras, Blumen, Bäume und Büsche auf dem Platz verschwinden. Hecken, Zäune und Mauern bleiben stehen.
- Als Höhe zählt der Ursprung des Gebäudes, wenn er nahe der Unterkante liegt, sonst die Unterkante. Ein Fundament darf also in den Boden reichen.
- Mehrere markierte Gebäude gehen auf einmal. **Strg + Z** nimmt alles zurück.

## Kreuzungen und Einmündungen

Beginnt oder endet eine Linie auf einer anderen derselben Art, hängen beide dort zusammen. Ein grüner Kreis zeigt vorher, wo sie einrastet. Das geht an den Enden der anderen und überall dazwischen, beim Ziehen und mit **Linie ändern**, und von einem Punkt können beliebig viele abgehen.

- **Verschieben:** Ziehst du an der Kreuzung, gehen alle Linien daran mit. Ihre übrigen Punkte bleiben. Ein Strg + Z nimmt alles zurück.
- **Lösen:** Den Punkt anklicken und **Von der Kreuzung lösen**, danach lässt sich diese Linie allein wegziehen.
- **Straßen** bekommen runde Ecken. Die zuerst gebaute behält Belag und Höhe, die andere läuft auf sie zu.
- **Mauern, Zäune, Hecken, Stege und Brücken** treffen sich genau im Punkt. Verbinden lassen sich Reihen derselben Art, zum Beispiel Zaun und Ziegelmauer.
- **Flüsse** vereinen oder teilen sich. Sie setzen nur mit ihren Enden an, den Wasserstand gibt der Fluss vor, auf den du sie ziehst.

Kreuzungen gelten auf einer Karte, nicht über ihren Rand hinweg.

## Straßen und Mauern an Objekte anschließen

Der Node **TerrainVerbinder** ist ein Anschluss für Linien, zum Beispiel vor einer Haustür oder an einem Stadttor:

1. Dem Haus einen **TerrainVerbinder** als Kind geben, am besten gleich in seiner Szene. Dann bringt jedes Haus dieser Art seine Anschlüsse mit.
2. Ihn dorthin schieben, wo die Linie ansetzen soll. Der gelbe Pfeil (-Z) zeigt, wohin sie weggeht.
3. Unter **Verbindet** anhaken, was andocken darf: Straße, Mauer und Zaun, Hecke, Steg, Brücke oder sonstige Reihen. **Reichweite** sagt, wie nah das Ende einer Linie kommen muss.

Beginnt oder endet eine passende Linie in seiner Nähe, wird der Pfeil grün, und sie rastet genau dort ein. Das gilt beim Ziehen und mit **Linie ändern**. Frei gezogene Linien laufen in Pfeilrichtung los, mit Strg gezogene bleiben gerade. Straßen, die den Boden ebnen, kommen auf der Höhe des Verbinders an, bis zu 4 m über oder unter dem Boden.

Verschiebst oder drehst du das Haus, ziehen die Linien nach dem Loslassen nach, das andere Ende bleibt, wo es ist. Ein Strg + Z nimmt beides zurück. Umbenennen stört nicht. Zum Lösen den Punkt mit **Linie ändern** wegziehen. Löschst du das Haus, bleiben die Linien liegen.

Das geschieht nur im Editor. Im Spiel sind Straßen und Mauern feste Teile der Karte. Auf dem Tablet sind deine Objekte nur Boxen, dort rastet nichts ein. Bestehende Verbindungen bleiben erhalten, solange du das Ende nicht verschiebst.

## Eigene Assets automatisch übernehmen

Modelle und Bilder in `res://assets/terrain_editor` legen, dann oben in der Leiste auf **… neue Dateien eintragen** klicken. Das Addon schreibt für jedes Asset einen Eintrag in `terrain_assets.cfg` und legt daraus Mauern, Bäume, Böden, Foliage oder Aufkleber an. In der cfg änderst du Art, Name und Einstellungen. Ersetzt du ein Modell, erscheint das neue auch auf fertigen Karten. Die mitgelieferten Assets lassen sich dort mit `[mitgeliefert]` ganz oder teilweise [ausblenden](addons/terrain_editor/MODELLE.md#mitgelieferte-assets-ausblenden). Alle Arten und Werte stehen in [MODELLE.md](addons/terrain_editor/MODELLE.md#viele-assets-auf-einmal-terrain_assetscfg).

## Eigene Straßen, Wege und Böden

Bei **Straße** oder **Bemalen** einen Boden anklicken und unter **Textur** austauschen. **+ Eigener Typ …** legt aus einer Textur einen neuen Belag an, zum Beispiel Holzweg oder Schotter, mit Name, Kachelgröße, Rand und Randstein. 16 eigene Typen sind möglich, Straßen und Böden zusammen. Eine Karte lädt nur, was darauf gemalt ist. Mehr als vier eigene auf derselben Karte kosten spürbar Grafikleistung.

**Relief:** Alle Böden haben eine Normal Map und in der Nähe einen Parallax-Effekt, der Steine und Fugen räumlich wirken lässt. Der Regler **Relief** stellt die Stärke je Boden ein, 0 ist glatt.

- Wählst du `stein_color.jpg`, nimmt das Addon `stein_normal.jpg` und `stein_height.jpg` aus demselben Ordner automatisch dazu.
- Fehlen sie, berechnet es das Relief aus der Helligkeit der Textur: hell ist oben, dunkel ist unten. Passt das nicht, lassen sich **Normal** und **Höhe** einzeln wählen.
- Im Inspektor des Terrains lassen sich *Relief* und *Parallax* unter **Leistung** abschalten, *Parallax Weite* bestimmt, wie weit der Effekt reicht.

Alles Eigene liegt in `res://terrain_objekte/` und bleibt bei einem Update des Addons erhalten. Das Aussehen gilt für alle Karten, die `terrain_objekte/aussehen.tres` benutzen. Neue Karten tun das automatisch, bei älteren weist du es im Inspektor unter **Aussehen** zu.

Was Modelle und Texturen erfüllen müssen, steht im **[Spec-Sheet](addons/terrain_editor/MODELLE.md)**.

## Foliage: Blumenwiesen und dichter Bewuchs

Einen oder mehrere Typen anklicken und malen, gewählte werden gemischt. **Dichte** stellt den Pinsel ein, **Je m²** den Typ. Bis 100 Pflanzen je Quadratmeter gehen am Regler, eintippen lässt sich auch mehr. Straßen, Sand, Klippen und Wasser bleiben von selbst frei. Malst du später eine Straße durch die Wiese, weicht der Bewuchs, ohne sie kommt er wieder.

- **+ Bild …** macht aus einem Bild mit durchsichtigem Hintergrund eine Pflanze, **+ Modell …** nimmt kleine 3D-Modelle. Mehrere auf einmal werden gemischt.
- Darunter ersetzt, ergänzt oder entfernt man Bilder und Modelle eines Typs. Schon Gemaltes ändert sich mit.
- **Weitere Einstellungen …** öffnet Größe, Farbe, Wind, Sichtweite, Schatten und Standort. Mit *Wo: Unter Wasser* wächst ein Typ nur am Grund.

**Sehr dichter Bewuchs** kostet Grafikleistung. Je Pflanze zählt die Sichtweite im Quadrat: Halb so weit braucht nur ein Viertel der Pflanzen. Für Handys lieber dicht und nah als dicht und weit. Die Leiste warnt ab 100.000 Pflanzen in Sichtweite.

Eigene Typen liegen in `res://terrain_objekte/foliage/`. Foliage hält nichts auf und zählt nicht als hohes Gras. Für Dinge mit Kollision ist **Streuen** da.

## Details: Aufkleber und Tönung

**Aufkleber** haften auf jeder Oberfläche. Unter der Maus siehst du vorab, was geklebt wird. Klicken setzt einen, Ziehen eine Spur. Mit **Streuung** verteilen sie sich zufällig um die Maus.

- **+ Eigene Bilder …** macht aus Bildern mit durchsichtigem Hintergrund einen neuen Typ. Bei jedem Typ lassen sich Bilder ersetzen, ergänzen und entfernen, schon Geklebtes ändert sich mit.
- **Weitere Einstellungen …** öffnet Farbe, Drehung, nassen Glanz und Sichtweite. *Folgt Strich* dreht die Bilder in Zugrichtung wie bei den Fußspuren.
- Auf eigene Modelle der Szene, etwa Häuser, klebt es nur, wenn sie eine Kollision haben. Dort kann ein Aufkleber auch auf vorbeilaufenden Figuren erscheinen, auf Gelände, Mauern und Bäumen nicht.
- Aufkleber auf dem Boden gehen mit, wenn du das Gelände änderst. An Mauern und Bäumen bleiben sie, wo sie sind.

**Tönung** färbt nur den Boden, sein Muster bleibt sichtbar. Sechs Töne sind vorbereitet, jede andere Farbe geht auch. Unter **Form** gibt ein eigenes Bild die Pinselform vor: Helle Stellen färben, dunkle nicht. Gespeichert wird ein Farbwert alle 50 cm, für feine Zeichnungen sind Aufkleber da. Gras und Blumen färbt die Tönung nicht mit.

**Nur bestimmte Neigung** bei *Bemalen* und *Tönung* malt nur dort, wo der Boden so steil ist wie eingestellt, zum Beispiel Schnee auf flachen Stellen oder Erde an Hängen. Im Pinselkreis leuchtet, was getroffen wird.

Eigene Aufkleber liegen in `res://terrain_objekte/aufkleber/`.

## Wassertiefe

| Gewässer | Tiefe |
| --- | --- |
| Fluss | 1 bis 5 m |
| See | 1 bis 15 m |
| Meer | 1 bis 30 m |

- **Fester Wert:** überall gleich tief.
- **Variabel (von – bis):** wechselt weiträumig zwischen flachen und tiefen Stellen.
- **Natürliche Schwankung:** unebener Grund, der um ±10 bis 50 % vom eingestellten Wert abweicht. Die Grenzen der Tabelle gelten trotzdem.

Zum Ufer hin wird es immer flacher. Damit die volle Tiefe erreicht wird, muss das Wasser breit genug sein, die Werkzeugleiste nennt die nötige Breite. Ohne **Ufer bleibt begehbar** wird das Ufer steiler und auch schmales Wasser sehr tief, dann kommt man zu Fuß aber nicht mehr heraus. Mit anderer Tiefe übermalen ändert ein vorhandenes Gewässer.

Im Spiel: `terrain.wasserart_bei(ort)` liefert `Fluss`, `See`, `Meer` oder `Teich`, `terrain.wassertiefe_bei(ort)` die Tiefe in Metern.

## Wasser und Brücken

**Teich:** Beim Werkzeug **See** unter *Art* wählen, in Godot, in der App und im Browser. Seine Wände sind steil und bekommen von selbst die Textur deiner Abhänge, mit **Hangtextur** gibst du ihnen eine andere. Drei Vorlagen stellen alles auf einmal ein: *Blau* mit blauem Wasser fast auf Höhe der Wiese, *Wald* mit klarem Wasser über Waldboden und *Schlamm* mit fast schwarzem Grund. *Grund*, *Klares Wasser*, *Felsrand* und Tiefe lassen sich auch einzeln ändern. Setzt du in einem Teich an, gelten sein Wasserspiegel und sein Felsrand weiter. Zu Fuß kommt man über die Wände nicht heraus, das zählt nur mit `terrain.wasser_sperrt = false`.

Ein Fluss folgt dem Gelände von oben nach unten. Sanfte Hänge fließt er hinab, zum Steilen hin wird er zur Stromschnelle. Ab etwa 27° und 0,7 m Höhe stürzt er als Wasserfall. An langen Berghängen gräbt er sich ein und fällt in mehreren Stufen mit Becken dazwischen: je steiler, desto weniger und höher. Dort ist das Ufer aus Fels statt aus Sand. Vor der Kante zieht das Wasser sichtbar an, fällt in Strähnen und läuft im Becken als Schaum aus. Wie dick er fällt, richtet sich nach Tiefe und Strömung des Flusses, *Wasserfall Dicke* im Inspektor macht ihn dünner oder wuchtiger. Steine, Figuren und Treibgut im Wasserfall bekommen von selbst einen Schaumsaum. An Kante, Seiten und Fuß liegen von selbst **Felsen**, die Lücken zur Klippe verdecken. Jeder Wasserfall würfelt sie selbst, nach dem Laden liegen sie wieder genauso. Im Inspektor unter **Wasserfall** lassen sie sich abschalten, vergrößern oder mit *Felsen Zufall* neu würfeln. Unter *Eigene Felsen* kannst du deine eigenen Modelle eintragen. Farbstufen und Schaumränder sind angeregt durch den [Waterfall shader](https://godotshaders.com/shader/waterfall-shader/) von BluePhoenix1 (CC0). Am Fuß breiter Flüsse spült der Fall das Bett tiefer aus, dazu kommen Sprühnebel und im Spiel ein Rauschen. Lautstärke, eigener Ton und Nebel stehen im Inspektor unter **Wasserfall**. Zuschütten (See mit Umschalt) entfernt auch den Wasserfall.

Die Spielfigur wird am Ufer aufgehalten, aus dem Wasser kommt sie immer heraus. Zum Surfen im Spiel `terrain.wasser_sperrt = false` setzen. Für einen Übergang **Brücken** wählen und von Ufer zu Ufer ziehen. Sie läuft gerade von einem Ende zum anderen, *Wölbung* hebt die Mitte an. Hebst du ein Ufer später an, geht sie mit. Ein **Steg** folgt dagegen dem Wasser und dem Boden. Eigene Brücken als normale Szene funktionieren auch: Die Sperre öffnet sich unter allem, was Kollision hat. Kommt eine Brücke erst im laufenden Spiel dazu, danach `terrain.aktualisiere_sperren()` aufrufen.

## Strömung, Auftrieb und Wellen

- **Strömung:** Ein Fluss merkt sich beim Ziehen, wohin er fließt. Der Regler **Strömung** stellt das Tempo ein, an Hängen und vor Wasserfällen fließt er von selbst schneller, in Seen läuft die Strömung aus. Auf ebenem Boden zählt die Richtung, in der du ziehst. Verbundene Flüsse stimmen sich beim Ziehen ab: Das Wasser läuft von Wasserfällen und Flussanfängen zum nächsten Wasserfall, See oder Flussende, auch wenn du einen Arm rückwärts ziehst. Flüsse aus älteren Karten einmal nachziehen, dann strömen sie auch.
- **Spielfigur:** Steht sie tiefer als bis zu den Knien im Wasser, nimmt der Fluss sie mit. Das klappt mit jedem `CharacterBody3D` und lässt sich im Inspektor unter **Wasser** mit *Strömung schiebt* abschalten. Ins tiefe Wasser kommt sie nur mit `terrain.wasser_sperrt = false`. Wie eine Figur schwimmt, zeigt `beispiel/spieler.gd`.
- **Treibende Dinge:** Einem `RigidBody3D` einen **TerrainSchwimmer** als Kind geben. Dann schwimmt es, treibt mit und stürzt Wasserfälle hinab. *Eintauchen* bestimmt, wie tief es im Wasser liegt. Beispiel: `beispiel/treibgut.gd`.
- **Meer:** Wellen heben sich, laufen auf den Strand zu, brechen kurz davor und ziehen sich wieder zurück. Der Sand bleibt nass und trocknet, bis die nächste kommt. Treibende Dinge gehen mit. Im Inspektor unter **Meer** stehen **Wellenhoehe** (0 lässt es still liegen), **Wellenabstand** und **Tempo**. Karten, die aneinandergrenzen, brauchen dieselben Werte.
- **Ringe:** Spielfigur, Monster und treibende Dinge ziehen Ringe und Kielwasser. Eigene Wellen, etwa für einen Angelhaken: `terrain.mache_welle(ort, 0.8)`.

```gdscript
# Eigene Monster oder Boote mitnehmen lassen
func _physics_process(delta: float) -> void:
	move_and_collide(terrain.stroemung_bei(global_position) * delta)
	terrain.mache_spur(self) # Wellen, bei Monstern aus Spawn-Zonen nicht noetig.
```

Je flacher der Strand, desto weiter läuft das Wasser hinauf, höchstens 6 m. An Steilküsten hebt und senkt es sich nur an der Wand, zu Flussmündungen hin laufen die Wellen aus. Seen und Flüsse bleiben ruhig. `wasserhoehe_bei(ort)` geht mit den Wellen mit, `wasserhoehe_bei(ort, false)` und `wassertiefe_bei(ort)` bleiben beim ruhigen Spiegel. Ebenso zählen `ist_wasser()`, die Laufsperre am Ufer und die Signale nur das gemalte Meer, nicht die Welle auf dem Strand. Den nassen Sand zeichnet nur der volle Boden-Shader mit Forward+ oder Mobile, nicht der schnelle für Handys und nicht der Tablet-Editor.

Das Wasser selbst bleibt dabei, wo du es gemalt hast. Es staut sich nicht und läuft nicht aus. Höchstens 64 Ringe sind gleichzeitig zu sehen, ältere verschwinden zuerst.

## Gebiete: Städte, Routen, Musik und Ereignisse

1. **Gebiet** wählen und auf **+ Stadt**, **+ Route** oder **+ Ereignis** klicken.
2. Die Fläche auf die Karte malen. Im Spiel ist sie unsichtbar.
3. Links Name, Farbe, Musik und Ereignis einstellen.

Gebiete dürfen sich überlappen, ein Ereignis kann also mitten in einer Stadt liegen. Radieren und **Umschalt** entfernen nur das gewählte Gebiet. Auf eine Karte passen 31, benutzen kannst du dasselbe Gebiet auf mehreren Karten. Die Dateien liegen in `res://terrain_objekte/gebiete/`.

**Musik** wechselt von selbst mit weicher Blende, sobald die Figur ein Gebiet betritt. Liegen mehrere übereinander, zählt der höchste *Rang*, bei Gleichstand das zuletzt betretene. Hat keines Musik, läuft die *Grundmusik* aus dem Inspektor (Gruppe **Gebiete**). Hat die nächste Szene dieselbe Musik, läuft sie beim Szenenwechsel weiter. Für Kämpfe blendet `terrain.gebiete_musik = false` sie aus.

**Im Spiel** meldet das Terrain, was passiert. Als Spieler gilt derselbe Node wie bei den Spawn-Zonen:

```gdscript
func _ready() -> void:
	terrain.gebiet_betreten.connect(_betreten)
	terrain.gebiet_ereignis.connect(_ereignis)

func _betreten(gebiet: TerrainGebiet) -> void:
	if gebiet.art == TerrainGebiet.Art.STADT:
		$Ortsname.text = gebiet.name

func _ereignis(ereignis: StringName, _gebiet: TerrainGebiet) -> void:
	if ereignis == &"wache_spricht":
		$Dialog.starte("wache")
```

- **Mehrere Karten in einer Szene:** Verbinde die Signale jeder Karte. Eine Route über die Grenze hinweg wird trotzdem nur einmal gemeldet.
- **Nur beim ersten Mal:** Was schon ausgelöst hat, steht in `TerrainWelt.erledigte_ereignisse`. Speichere die Liste mit dem Spielstand, setze sie beim Laden wieder und leere sie bei einem neuen Spiel.
- **Weitere Angaben** wie Wetter oder Stufe trägst du im Inspektor unter *Eigenschaften* ein und liest sie mit `gebiet.eigenschaften`.
- Es zählt nur der Ort auf der Karte, nicht die Höhe. Auf einer Brücke über dem Gebiet ist man also auch darin.

## Spawn-Zonen: sichtbare Monster in der offenen Welt

1. **Spawn-Zone** wählen, **+ Neue Zone …** anklicken und die Szenen deiner Monster auswählen.
2. Die Zone auf die Karte malen. Im Spiel ist sie unsichtbar.
3. Mit **Radieren** oder gedrückter Umschalttaste wieder wegnehmen, was zu viel ist.
4. Je Monster die Häufigkeit einstellen und mit dem Symbol daneben zwischen Land und Wasser wechseln.

Die Mülltonne neben dem Namen löscht eine Zone samt allem, was in der offenen Szene damit gemalt ist. **Strg + Z** holt sie zurück. Benutzt eine andere Karte sie noch, bleibt sie in der Liste, und ein Hinweis nennt die Datei.

Im Spiel erscheinen die Monster rund um die Figur, außerhalb des Blickfelds oder in einiger Entfernung. Läuft sie weit weg, verschwinden sie wieder. Für besiegte oder vom Spiel entfernte kommt nach einer Weile Nachschub.

Mit **Von Anfang an gefüllt** steht beim Spielstart schon die volle Anzahl über die ganze Zone verteilt da, auch direkt vor der Figur. Diese Monster bleiben, egal wie weit die Figur weg ist. Die Anzahl gilt dann für die ganze Zone.

**Anzahl** und **Nachschub** stehen in der Werkzeugleiste, Entfernungen, Gruppen und Platzbedarf unter **Weitere Einstellungen …**.

Die Zone setzt nur die Szenen, ihr Verhalten bringen die Monster selbst mit. Ihr Ort steht schon vor `_ready()` fest, sie können ihn also als Mitte ihres Reviers nehmen. Als Spieler gilt der im Inspektor zugewiesene Node, sonst der erste in der Gruppe `spieler`.

```gdscript
func _ready() -> void:
	terrain.monster_erschienen.connect(_neues_monster)

func _neues_monster(monster: Node3D, zone: TerrainSpawnZone) -> void:
	print(monster.name, " in ", zone.name)

func _nach_dem_kampf(monster: Node3D) -> void:
	monster.queue_free() # Die Zone sorgt spaeter fuer Nachschub.
```

Für Kämpfe oder Zwischensequenzen: `terrain.monster_spawnen = false` hält alles an, `terrain.entferne_monster()` räumt auf.

## Auf dem Tablet zeichnen

Die Karte lässt sich im Browser eines Tablets bearbeiten, zum Beispiel mit dem Stift auf dem iPad. Der Stift malt, Finger drehen und verschieben die Ansicht.

1. Szene speichern, **TerrainWelt** markieren und über der 3D-Ansicht auf **Auf dem Tablet bearbeiten** klicken. Beim ersten Mal lädt das Addon die Seite dafür von GitHub, etwa 13 MB.
2. Den QR-Code mit der Kamera des Tablets scannen. Tablet und Computer müssen im selben WLAN sein. Fragt Windows nach dem Netzwerkzugriff, erlaube ihn für private Netzwerke.
3. Zeichnen und oben auf **An Godot senden** tippen. Die Änderungen stehen sofort in der Szene, **Strg + Z** nimmt sie zurück. Gespeichert wird wie immer mit der Szene.

- **Mehrere Karten:** Liegen in der Szene Karten aneinander, kommen die markierte und bis zu drei Nachbarn mit. Striche laufen über die Grenze weiter. Unter **Karten** springst du zu einer Karte oder blendest sie mit dem Auge aus. Ausgeblendete bleiben unverändert. Gedrehte oder skalierte Karten fehlen, ebenso eine, die dieselbe Datei wie eine andere benutzt.
- **Grenzen angleichen:** Ebenfalls unter **Karten**. **Jetzt angleichen** schließt alle sichtbaren Grenzen in der Mitte zwischen beiden Karten. **Automatisch angleichen** tut das beim Einschalten und danach nach jedem Strich am Rand, dann richtet sich die Karte daneben nach der bemalten.
- **Eigene Texturen** für Böden, Straßen, Hänge, Aufkleber, Foliage und Pinselformen kommen mit. Eigene Modelle erscheinen im Browser als Box in ihrer Größe, mit *Alle Modelle laden* so, wie sie sind. In Godot ändert sich an ihnen nichts.
- **Objekte aus der Szene:** Was du in Godot selbst neben oder auf die Karten gestellt hast, etwa Figuren und Häuser, erscheint als graue Box, auf Wunsch auch als echtes Modell. Im Browser schaltest du das unter **Karte → Neu aus Godot holen** ein, in der App schon auf dem Startbildschirm. Unter **Ändern → Bewegen** wählst du es an oder springst aus der Liste hin. Am Objekt gezogen gleitet es über den Boden, an den farbigen Achsen verschiebst du es genau, auch nach oben und unten. Mit **Drehen** erscheinen dafür drei Ringe. *Einrasten* geht in Schritten von 50 cm und 15°. Nach dem Senden steht es auch in Godot so, **Strg + Z** nimmt es dort zurück. Stören die Namen über den Objekten, schalte **Namen zeigen** aus. Das Gerät merkt sich die Wahl. Lampen, Kameras und Unsichtbares fehlen.
- **Gebiete und Spawn-Zonen** fehlen auf dem Tablet und bleiben in Godot unverändert.
- Hat sich die Karte in Godot geändert, seit das Tablet sie geladen hat, fragt Godot nach, bevor es etwas ersetzt. *Karte → Neu aus Godot holen* bringt den neuesten Stand auf das Tablet.
- Nicht gesendete Änderungen merkt sich der Browser. Nach dem Neuladen geht es damit weiter.
- Der Server läuft nur, bis du ihn im selben Dialog beendest oder Godot schließt. Die Karte bekommt nur, wer den Code kennt. Die Verbindung ist nicht verschlüsselt, nutze sie also nur in Netzen, denen du vertraust.
- Ins fertige Spiel kommt davon nichts.

### App für iPad und iPhone

Dieselbe Bedienung gibt es als native App. Sie zeichnet mit Metal statt im Browser und zeigt **eigene Modelle so, wie sie sind**, nicht als Box. Modelle und Texturen bleiben auf dem Gerät gespeichert, beim nächsten Mal lädt sie nur, was sich geändert hat. Mit *Letzte Karte ohne Verbindung öffnen* geht es auch unterwegs weiter, gesendet wird dann später.

1. `TerrainEditor.ipa` vom [neuesten Release](https://github.com/Stein-N/Goddot-Terrain-Editor/releases/latest) herunterladen. Sie erscheint dort ein paar Minuten nach dem Addon.
2. Die Datei mit einem Werkzeug wie Sideloadly oder AltStore und deiner Apple-ID aufspielen. Mit einer kostenlosen Apple-ID gilt sie sieben Tage und muss dann erneuert werden, mit einem Entwicklerkonto ein Jahr. Auf dem Gerät muss dafür der Entwicklermodus an sein.
3. In Godot wie oben auf **Auf dem Tablet bearbeiten** klicken und in der App **QR-Code scannen** wählen. Beim ersten Mal fragt iOS nach der Kamera und dem lokalen Netzwerk, beides braucht sie.

App und Addon müssen zusammenpassen. Meldet die App verschiedene Versionen, installiere die neueste.

- **Alle Modelle laden** auf dem Startbildschirm holt auch die Modelle von allem, was in deiner Szene steht. Das dauert beim ersten Mal länger und braucht mehr Speicher. Figuren stehen in der Haltung da, die sie in Godot gerade haben.
- **Beim Verbinden** zeigt sie, wie viele Assets schon geladen sind, und bereitet danach alle Texturen, Modelle und Shader vor. Das dauert beim ersten Mal am längsten, dafür hängt später beim Malen nichts mehr.
- **Eigene Shader** an Modellen kommen mit, auch ihre eigenen `.gdshaderinc`. Skripte, Animationen und Kollisionen bleiben in Godot.
- **Entwickeln am PC:** `godot --path . res://app/app.tscn` startet die App, die Bedienung steht dann unter `http://127.0.0.1:8075`. Nach neuen Symbolen `tools/app_bauen.gd` aufrufen. Das native Modul liegt in `app/ios/modul` und lässt sich nur auf einem Mac bauen, das erledigt `.github/workflows/app.yml`.

## Karten verbinden

- **In einer Szene (offene Welt):** **Anschließen** wählen, Himmelsrichtung anklicken und **+ Neue Karte hier**. Die neue Karte liegt direkt daneben, Höhen, Wege und Flüsse laufen über die Grenze weiter.
- **Getrennte Szenen (Stadt und Umland):** **An andere Szene angleichen …** und die `_karte.res` des Nachbarn wählen.

Das ändert nur den Rand der gerade gewählten Karte. Für alle zusammenhängenden Karten einer Szene gibt es dort außerdem:

- **Alle Grenzen angleichen** passt sie in der Mitte aneinander an, und nur dort, wo sie sich unterscheiden.
- **Automatisch angleichen** lässt nach jedem Strich am Rand die Karte daneben nachziehen. **Strg + Z** nimmt beides zusammen zurück.

Bäume, Hecken, Gebiete und Zonen wandern nicht mit über die Grenze. Alle Karten einer Szene sind gleichzeitig geladen.

## LOD: weniger Details in der Ferne

Bäume, Büsche, Hecken, Zäune, Mauern, Stege, Blumen, Steine und die Felsen am Wasserfall werden mit der Entfernung stufenweise einfacher, auch in gebogenen Reihen. Die Stufen gehen weich ineinander über, statt umzuspringen.

- **Modell Details** im Inspektor unter **Leistung** verschiebt das für alle Modelle. 0,5 vereinfacht schon auf halber Entfernung, 2 erst auf doppelter.
- **Weicher Übergang** daneben stellt ein, über welche Strecke sich ein Wechsel zieht. 0,3 heißt: über die letzten 30 % der Entfernung. 0 schaltet hart um und spart etwas Leistung.
- Weich geht es bei Modellen mit `StandardMaterial3D`, wie sie auch aus `.glb`-Dateien kommen. Bei eigenen Shadern, Glas oder Sondereffekten wie Rim schaltet Godot hart um.
- Eigene Modelle ohne LOD-Stufen bekommen beim Laden automatisch welche. Stufen, die dem Modell nicht mehr ähnlich sehen, lässt das Addon weg.

Der Boden hat eine gröbere Stufe ab 70 m, ab 42 m verformt er sich stufenlos dorthin. Hohes Gras und Foliage schrumpfen vor ihrer Sichtweite weich weg, Aufkleber blenden aus.

## Nur sichtbare Raster zeichnen

Das Gelände besteht aus Rastern von 32 × 32 m. Mit **Raster** ganz unten in der Werkzeugleiste stellst du 8, 16 oder 32 m ein, im Inspektor heißt es *Raster Groesse*. Kleinere Raster lassen sich genauer ausblenden, brauchen aber mehr Zeichenaufrufe. Die gemalte Karte bleibt dabei unverändert.

Mit **Nur Sichtbares** im Inspektor unter **Leistung** blendet das Spiel jedes Raster aus, das die Spielkamera nicht sieht, samt Gras, Bäumen, Wasser, Aufklebern und Wasserfällen. Kollision, Ton und Monster laufen dort weiter.

- **Sicht Rand** lässt rund um das Blickfeld etwas stehen, damit Schatten von Bäumen und Hügeln daneben nicht verschwinden.
- **Sicht Kamera** legt fest, welche Kamera entscheidet. Leer gilt die gerade aktive.
- Raster hinter einem Hügel zählen hier als sichtbar, wenn sie im Blickfeld liegen. Dafür gibt es *Huegel Verdecken*, siehe unten.
- Bei geteiltem Bildschirm oder einer Minikarte besser aus lassen, sonst fehlen dort Raster.

Ist nur eine Kamera im Spiel, bringt das kaum Tempo: Godot zeichnet Raster außerhalb des Bildes ohnehin nicht. Es lohnt sich, wenn eine weitere Kamera dasselbe Gelände zeigt und dort nur der Ausschnitt der Spielfigur zu sehen sein soll.

In den Beispielszenen ist es an. **K** wechselt zur Übersichtskamera (`beispiel/uebersicht.gd`), die von oben zeigt, was gerade gezeichnet wird, **N** schaltet das Ausblenden aus und an. Im Code: `terrain.nur_sichtbares = true`, `terrain.sichtbare_raster()` liefert die Zahl der eingeblendeten und aller Raster.

## Spiele für Handys

Auf Android und iOS und beim [Zeichnen auf dem Tablet](#auf-dem-tablet-zeichnen) entsteht der Boden von selbst mit einem schnelleren Shader. Er mischt höchstens zwei Böden je Bildpunkt, lässt Parallax weg und zeigt das Relief nur bei Pflaster, Kies, Fels und Ähnlichem in der Nähe. Mit **Shader** ganz unten in der Werkzeugleiste legst du ihn für alle Karten der Szene fest: *Automatisch*, *Voll* oder *Schnell (Handy)*. Das gilt im Editor und im Spiel, du siehst also schon beim Malen, wie es auf dem Handy aussieht. Für eine einzelne Karte steht dasselbe im Inspektor unter **Leistung** als *Boden Shader*, im Code: `terrain.boden_shader = 2`. In den Beispielszenen schaltet **H** um. *Voll* gilt auch auf dem Handy und ist dort viel zu langsam, zum Exportieren also *Automatisch* oder *Schnell* wählen.

Im Spiel spart die schnelle Fassung noch an weiteren Stellen, ohne dass man es sieht:

- Aufkleber auf dem Boden werden zu dünnen Flächen, die dem Gelände folgen. Echte Decals bremsen Handys stark, und mehr als acht je Raster zeigen sie gar nicht. Aufkleber an Mauern und Modellen bleiben Decals, davon also sparsam setzen.
- Das Licht des Himmels rechnet der Boden nur einmal aus. Ändert sich der Himmel, etwa im Lauf eines Tages, rechnet er so lange wieder genau. Abschalten lässt sich das unter **Leistung** mit *Himmelslicht Fest*.
- Das gröbere Bodengitter beginnt schon bei 35 statt 70 m.

Ältere Handys ohne brauchbares Vulkan, etwa ein Galaxy S8, zeichnet Godot von selbst mit OpenGL (*Compatibility*). Eine Sonne mit Schatten ist dort viel heller als sonst. In den Beispielszenen gleicht das `beispiel/sonne.gd` an der Sonne aus und stellt auf Handys außerdem die Schatten sparsamer ein. Für dein Spiel kannst du das Skript an deine Sonne hängen, bei anderem Licht passt du die Werte oben im Skript an.

Diese Projekteinstellungen helfen am meisten, das Beispielprojekt nutzt sie schon:

- `rendering/scaling_3d/scale.mobile` auf 0.65: Das 3D-Bild wird kleiner gerechnet, Texte und Knöpfe bleiben scharf.
- `rendering/anti_aliasing/quality/msaa_3d.mobile` auf 0: keine Kantenglättung.
- `display/window/frame_pacing/android/enable_frame_pacing` aus: Sonst hielt Godot das Testgerät auf 20 Bildern je Sekunde fest, auch wenn es mehr schaffte.
- `rendering/rendering_device/pipeline_cache/save_chunk_size_mb` auf 0.001: Godot hebt sonst auf Android die übersetzten Shader nicht auf, und das Spiel hakt nach jedem Start wieder an denselben Stellen.

Und das bremst eigene Szenen am häufigsten:

- Schatten der Sonne: Mit zwei Stufen (*Directional Shadow Mode: PSSM 2 Splits*) und 50 m Reichweite kosten sie deutlich weniger als mit vier Stufen und 90 m. Jede Stufe zeichnet die Umgebung noch einmal.
- Godots Standardformen: Eine `SphereMesh` hat ab Werk über 4000 Dreiecke. Für kleine Figuren reichen *Radial Segments* 24 und *Rings* 12, für Augen die Hälfte.

## Verdecktes hinter Hügeln weglassen

Mit **Huegel Verdecken** im Inspektor unter **Leistung** zeichnet das Spiel nicht, was komplett hinter Hügeln und Klippen liegt: Gelände, Bäume, Wasser, aber auch Figuren und Gebäude (Occlusion Culling). Das Addon schaltet alles Nötige selbst ein, die Projekteinstellung brauchst du nicht.

- Es lohnt sich in bergigen Karten, am meisten mit kleinen Rastern. Auf flachen Karten bringt es nichts und kostet nur etwas CPU, deshalb ist es ab Werk aus.
- Für Höhlen und Keller unter dem Terrain aus lassen, der Boden würde sie verdecken.
- Mauern und Häuser verdecken von selbst nichts. Für große Gebäude einen `OccluderInstance3D` mit einer Box hineinsetzen, etwas kleiner als das Haus.
- Gräbt dein Spiel den Boden um, wird das Hindernis mit angepasst.

## Farben

Im Inspektor unter **Aussehen** lassen sich auch Farben von Boden, Gras und Wasser ändern. Die mitgelieferten Bodentexturen werden dabei umgefärbt. Dort steht auch der Winkel, ab dem Hänge zu Fels werden.

## Karten und Dateien

Beim Speichern der Szene legt das Addon die Karte daneben als `<szene>_karte.res` ab. War die Szene noch nie gespeichert, landet sie im Projektordner und heißt nach dem obersten Node. Kopierst du eine Szene, benutzen beide zunächst dieselbe Karte. Das Terrain zeigt dann eine Warnung, und **Eigene Kopie anlegen** trennt sie.

## Im Spiel abfragen

```gdscript
@onready var terrain: TerrainWelt = $TerrainWelt

func _ready() -> void:
	terrain.spieler = $Spieler # Oder die Figur in die Gruppe "spieler" legen.

func _schrittgeraeusch(ort: Vector3) -> void:
	print(terrain.boden_bei(ort)) # z. B. "Pflaster"

func _versteckt(ort: Vector3) -> bool:
	return terrain.ist_hohes_gras(ort) # Zum Anschleichen
```

Außerdem: `hoehe_bei(ort)`, `fels_bei(ort)`, `ist_hohes_gras(ort)`, `grashoehe_bei(ort)`, `ist_wasser(ort)`, `wasserhoehe_bei(ort)`, `meereswelle_bei(ort)`, `wassertiefe_bei(ort)`, `wasserart_bei(ort)`, `stroemung_bei(ort)`, `mache_welle(ort, staerke)`, `mache_spur(node)`, `gebiet_bei(ort)`, `gebiete_bei(ort)`, `gebiete_hier()`, `spawn_zone_bei(ort)`, `monster()`, `ist_auf_karte(ort)` sowie die Signale `gebiet_betreten`, `gebiet_verlassen`, `gebiet_ereignis`, `monster_erschienen`, `monster_verschwunden`, `hohes_gras_betreten`, `hohes_gras_verlassen`, `hohes_gras_schritt`, `wasser_betreten` und `wasser_verlassen`.

## Grenzen

- Keine Höhlen und Überhänge, auch ein *Vorsprung* reicht immer bis zum Boden hinab. Dafür eigene Modelle verwenden.
- Eine Karte ist höchstens 256 × 256 m groß. Größere Welten bestehen aus mehreren angeschlossenen Karten.
- Karten werden nicht automatisch nachgeladen, wenn der Spieler sich nähert.
- Aufkleber zeigt nur Forward+ und Mobile, nicht der Compatibility-Renderer. Forward+ stellt ab Werk höchstens 512 Lichter und Aufkleber gleichzeitig dar. Mobile zeigt höchstens acht je Mesh, bei vielen fehlen dort einzelne.
- Der Compatibility-Renderer zeigt alle Farben heller als Forward+, Foliage wirkt dort dunkler als der Boden.

## Für Entwickler

```
godot --headless --fixed-fps 60 --path . --script res://tests/test_terrain.gd   # Prüfungen
godot --headless --fixed-fps 60 --path . --script res://tests/test_wasser.gd    # Wasser und Stege
godot --headless --fixed-fps 60 --path . --script res://tests/test_austausch.gd # Eigene Modelle und Texturen
godot --headless --fixed-fps 60 --path . --script res://tests/test_stroemung.gd # Strömung, Auftrieb, Wellen
godot --headless --fixed-fps 60 --path . --script res://tests/test_welt.gd      # Streuen, Spawn-Zonen, Anschluss, Wasserfall
godot --headless --path . --script res://tests/test_bauplatz.gd                  # Boden unter Gebäuden anpassen
godot --headless --path . --script res://tests/test_hang.gd                      # Abhang-Pinsel
godot --headless --path . --script res://tests/test_formen.gd                    # Pinselformen, Stempel, Neigungsfilter
godot --headless --path . --script res://tests/test_bergfluss.gd                 # Flüsse und Wasserfälle an gestempelten Bergen
godot --headless --path . --script res://tests/test_hangtexturen.gd              # Abhänge finden, umtexturieren, bemalen
godot --headless --path . --script res://tests/test_flaechen.gd                  # Flächenwerkzeug
godot --headless --fixed-fps 60 --path . --script res://tests/test_typen.gd      # Kategorien, Vorschaubilder, Brücken
godot --headless --path . --script res://tests/test_verbinden.gd                 # Zwei Linien verbinden
godot --headless --path . --script res://tests/test_reihen.gd                    # Mauern und Brücken als Linien, Bäume, Gras
godot --headless --path . --script res://tests/test_verbinder.gd                 # Linien an Objekten, ungenaue Straßen
godot --headless --path . --script res://tests/test_import.gd                   # Eigene Assets über terrain_assets.cfg
godot --headless --path . --script res://tests/test_grasmodelle.gd              # Fertige Modelle für den Gras-Pinsel
godot --headless --path . --script res://tests/test_kreuzungen.gd                # Kreuzungen von Straßen, Mauern und Flüssen
godot --headless --path . --script res://tests/test_viele_texturen.gd            # Ersetzte Hangtexturen, eigene Straßen und Böden ab dem neunten
godot --headless --path . --script res://tests/test_hangpflanzen.gd              # Bäume und Pflanzen an Abhängen
godot --headless --fixed-fps 60 --path . --script res://tests/test_gebiete.gd    # Städte, Routen, Ereignisse, Musik
godot --headless --path . --script res://tests/test_linien.gd                    # Linien nachträglich ändern
godot --headless --path . --script res://tests/test_ufer.gd                      # Ufer glätten
godot --headless --path . --script res://tests/test_teich.gd                     # Teiche
godot --headless --fixed-fps 60 --path . --script res://tests/test_natur.gd     # Wassertiefen, Meer, Foliage
godot --headless --fixed-fps 60 --path . --script res://tests/test_meer.gd      # Meereswellen, Strand, Schwimmer
godot --headless --fixed-fps 60 --path . --script res://tests/test_details.gd   # Aufkleber, Tönung, Normal Maps und Parallax
godot --headless --path . --script res://tests/test_aktualisierung.gd                # Update-Knopf mit lokalem Testserver
godot --headless --fixed-fps 60 --path . --script res://tests/test_tablet.gd    # Austausch mit dem Tablet: Paket, QR-Code, Server
godot --headless --path . --script res://tools/web_bauen.gd        # release/godot_terrain_editor_web.zip erzeugen, die Seite für das Tablet
godot --headless --path . --script res://tools/release_bauen.gd    # release/godot_terrain_editor.zip erzeugen
godot --headless --path . --script res://tools/modelle_bauen.gd    # mitgelieferte Modelle neu erzeugen, mit "-- hang" nur die für Abhänge, mit "-- bruecken" nur die Brücken
godot --path . --script res://tools/vorschau_bauen.gd              # Vorschaubilder der Typen zeichnen, ohne --headless
godot --headless --path . --script res://tools/boeden_bauen.gd     # Bodentexturen und Reliefkarten neu zeichnen
godot --headless --path . --script res://tools/haenge_bauen.gd     # Bergwand und andere Hangtexturen, nach boeden_bauen.gd starten
godot --headless --path . --script res://tools/aufkleber_bauen.gd  # mitgelieferte Aufkleber neu zeichnen
godot --headless --path . --script res://tools/pinsel_bauen.gd -- <Ordner brushes aus Terrain3D>  # Pinselformen neu umrechnen
godot --headless --path . --script res://tools/schau_bauen.gd      # Schau-Szene neu erzeugen (überschreibt sie)
godot --headless --path . --script res://tools/beispiel_bauen.gd   # Beispielkarte neu erzeugen (überschreibt beide)
```

Neue Version veröffentlichen: `version` in `addons/terrain_editor/plugin.cfg` erhöhen, `release_bauen.gd` ausführen, committen und auf GitHub ein Release mit dem passenden Tag (z. B. `v1.0.0`) anlegen. Die Dateien `release/godot_terrain_editor.zip` und `release/godot_terrain_editor_web.zip` müssen unter genau diesen Namen angehängt sein.

Die Seite für das Tablet steht in `web/`. Ihr Export braucht `web_nothreads_release.zip` aus Godots Exportvorlagen in `release/web_vorlage/`. Ändert sich der Aufbau der Pakete in `terrain_paket.gd`, muss dort `PROTOKOLL` steigen.

## Lizenz

[MIT](LICENSE), Copyright (c) 2026 Stein-N. Das gilt auch für die mitgelieferten Modelle, Symbole und Beispiele.

Die Pinselformen stammen aus [Terrain3D](https://github.com/TokisanGames/Terrain3D), ebenfalls MIT. Der Lizenztext liegt in `addons/terrain_editor/pinsel/LICENSE` und muss dabeibleiben.

Dies ist ein unabhängiges Projekt und kein offizielles Angebot der Godot Foundation.
