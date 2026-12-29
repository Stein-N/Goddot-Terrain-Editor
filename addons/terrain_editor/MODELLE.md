# Spec-Sheet: Modelle, Texturen und Musik für den Goddot Terrain Editor

Was ein Modell oder eine Textur erfüllen muss, damit sie mit den Pinseln funktioniert. **Muss** heißt: sonst klappt es nicht richtig. **Empfohlen** heißt: sieht besser aus oder läuft schneller. Beim Hinzufügen prüft das Addon die wichtigsten Punkte und meldet Auffälligkeiten unten rechts im Editor.

## Kurzfassung

| | Hecke, Zaun, Mauer (Kette) | Baum, Busch, Laterne (Einzeln) | Steg, Brücke | Grasbüschel | Straße, Weg, Boden (Textur) |
| --- | --- | --- | --- | --- | --- |
| **Datei** | `.glb`, `.gltf`, `.tscn`, `.scn` | wie links | wie links | wie links | `.png`, `.jpg`, `.webp`, `.tga` |
| **Größe** | 1 bis 3 m lang, ideal 2 m | echte Größe in Metern | 1 m lang, ab 1,5 m breit | echte Größe, 0,05 bis 3 m hoch | 1024 × 1024 Pixel |
| **Ursprung** | unten in der Mitte | unten in der Mitte des Stamms | Mitte, auf Höhe der Lauffläche | unten in der Mitte | – |
| **Ausrichtung** | längere Seite auf X oder Z | egal | Laufrichtung auf X oder Z | egal | ohne Laufrichtung |
| **Dreiecke** | bis 5.000 je Teil | bis 10.000 | bis 1.000 | bis 200 | – |
| **Kollision** | optional, sonst automatisch | optional, sonst automatisch | **Muss** | keine | – |
| **Vorschaubild** | **Muss** | **Muss** | **Muss** | empfohlen | – |

## Eigene Typen einbauen

Ein Typ besteht aus einem oder mehreren Modellen und einem Vorschaubild. So kommt er in die Leiste:

1. Modell und Bild in einen Ordner deines Projekts legen, zum Beispiel `meine_bruecke.glb` und `meine_bruecke.png`.
2. Das passende Werkzeug wählen und auf **+ Eigene Brücke …**, **+ Eigener Steg …**, **+ Eigene Mauer …** und so weiter klicken.
3. Das Modell wählen. Heißt das Bild genauso, ist der Typ fertig. Sonst fragt ein zweiter Dialog danach, ohne Bild wird nichts angelegt.

Gespeichert wird er als `res://terrain_objekte/<Modellname>.tres`. Diesen Ordner lässt ein Update des Addons in Ruhe. Was ein Typ je Werkzeug braucht, stellt das Addon beim Anlegen ein:

| Werkzeug | *Kategorie* | Voreinstellung | Modell |
| --- | --- | --- | --- |
| Stege | *Steg* | Kette, *Schwimmt* | 1 m lang, mit eigener Kollision |
| Brücken | *Bruecke* | Kette, *Schwimmt*, *Spannt* | 1 m lang, mit eigener Kollision |
| Mauern | *Mauer* | Kette, *Senkrecht* | 1 bis 2 m lang, reicht etwas in den Boden |
| Bäume | *Baum* | Einzeln, Kollision am Stamm | Ursprung in der Stammmitte |
| Büsche | *Busch* | Einzeln, lange Modelle werden zur Hecke | rundum ansehnlich |
| Blumen | *Pflanze* | Einzeln, ohne Kollision, 60 m Sichtweite | bis 300 Dreiecke |
| Objekte | *Sonstiges* | Einzeln, lange Modelle werden zur Kette | beliebig |

Gras, Foliage und Aufkleber haben eigene Typen und eigene Knöpfe bei ihrem Werkzeug, siehe unten.

Von Hand geht es auch: im Dateisystem eine neue Ressource **TerrainObjektTyp** in `res://terrain_objekte/` anlegen und *Kategorie*, *Szenen* und die Spalte *Voreinstellung* selbst eintragen. Mehrere Modelle in *Szenen* werden gemischt.

## Viele Assets auf einmal: terrain_assets.cfg

Dateien in `res://assets/terrain_editor` macht das Addon selbst zu Typen. Welche Datei was wird, steht dort in `terrain_assets.cfg`:

1. Modelle und Bilder in den Ordner legen, gern in Unterordner wie `burg/` oder `baeume/`.
2. Oben in der Leiste erscheint **3 neue Dateien eintragen**. Ein Klick schreibt passende Einträge in die cfg, die Typen sind danach sofort da.
3. Die Art rät das Addon aus Ordner und Dateiname. Stimmt sie nicht, in der cfg ändern. Das wirkt nach dem Speichern von selbst.

**Eigene Assets …** ganz unten in der Leiste öffnet die cfg und legt sie beim ersten Mal mit einer kurzen Anleitung an.

```ini
[mauer/burgmauer]
name = "Burgmauer"
modelle = ["burg/mauer_a.glb", "burg/mauer_b.glb"]
vorschau = "burg/mauer.png"

[baum/eiche]
modelle = ["baeume/eiche_*.glb"]
groesse = [0.9, 1.3]

[boden/waldweg]
textur = "boden/waldweg.png"
kachel = 2.0

[ignorieren]
dateien = ["quellen/*"]
```

- **`[art/kennung]`:** Die Karten merken sich nur die Kennung. Dateien darfst du umbenennen und verschieben, solange in der cfg der neue Pfad steht. Eine geänderte Kennung ist ein neuer Typ. Erlaubt sind Kleinbuchstaben, Ziffern, `-` und `_`.
- **Pfade** zählen ab dem Ordner der cfg, `res://…` geht auch. `*` steht für beliebige Zeichen im Dateinamen, neue passende Dateien kommen von selbst dazu.
- **Die cfg hat Vorrang.** Was dort steht, lässt sich in der Leiste nicht dauerhaft ändern. Alles andere bekommt eine Voreinstellung und bleibt so, wie du es in der Leiste einstellst.
- **Bei einem Fehler** nennt die Leiste Eintrag und Zeile. Der bisherige Typ bleibt, die anderen Einträge gelten weiter.
- **Gelöschter Eintrag:** Der Typ verschwindet aus der Auswahl, Karten behalten ihn. Seine Datei `res://terrain_objekte/asset_<kennung>.tres` kannst du löschen, wenn ihn keine Karte mehr braucht. Böden und Hangtexturen bleiben, bis du sie in der Leiste entfernst.

| Art | Dateien | Weitere Werte |
| --- | --- | --- |
| `steg`, `bruecke`, `mauer`, `baum`, `busch`, `pflanze`, `objekt` | `modelle`, `vorschau` | `name`, `groesse` [von, bis], `abstand`, `drehen`, `versatz`, `reihe`, `laengsachse` (automatisch, x, z), `enden` (automatisch, gerade, rund), `senkrecht`, `standort` (boden, hang_aufrecht, hang_anliegend), `schwimmt`, `spannt`, `woelbung`, `sichtweite`, `kollision` |
| `gras` | `modelle`, `bilder`, `vorschau` | `name`, `dichte`, `hoehe` (nur Bilder), `farbe`, `farbvariation`, `wind`, `weicht_aus` |
| `foliage` | `modelle`, `bilder` | `name`, `dichte`, `hoehe`, `groesse` [von, bis], `farbe`, `farbvariation`, `wind`, `weicht_aus`, `sichtweite`, `schatten`, `waechst` (land, unter_wasser), `auf_wegen`, `auf_sand` |
| `boden`, `hang` | `textur`, `normalbild`, `hoehenbild` | `name`, `kachel`, `relief`, `farbe`, `ausgefranst`, `randstein` |
| `aufkleber` | `bilder`, `normalbilder` | `name`, `groesse`, `schwankt`, `deckkraft`, `farbe`, `drehen`, `folgt_strich`, `abstand`, `nass`, `sichtweite` |

Texte und Farben (`"#8fae5a"`) stehen in Anführungszeichen, Schalter sind `true` oder `false`. Böden und Hangtexturen kommen in das gemeinsame Aussehen `res://terrain_objekte/aussehen.tres`. Karten mit einem anderen Aussehen sehen sie nicht. Vorschaubilder neben dem Modell sowie Normal- und Höhenkarten neben der Textur findet das Addon auch ohne Eintrag.

### Mitgelieferte Assets ausblenden

Wer nur mit eigenen Assets arbeitet, nimmt die mitgelieferten in derselben cfg aus der Auswahl:

```ini
[mitgeliefert]
ausblenden = true
```

Oder nur einen Teil:

```ini
[mitgeliefert]
ausblenden = ["baum", "gras", "mauer/zaun", "pflanze/hang*"]
behalten = ["baum/laubbaum"]
```

- **`ausblenden`:** `true` für alles, eine ganze Art oder einzelne als `art/name`. Es zählt der Name aus der Leiste, klein geschrieben: aus *Kurzes Gras* wird `foliage/kurzes_gras`. Umlaute gehen auch als `ae`, `oe`, `ue`. `*` steht für beliebige Zeichen.
- **`behalten`:** Ausnahmen davon, in derselben Schreibweise.
- **Karten behalten alles,** was schon darauf steht. Nimmst du den Eintrag heraus, ist auch die Auswahl wieder vollständig.
- **Angepasste** mitgelieferte Typen verschwinden mit. Was du mit **+ Eigener …** oder über die cfg angelegt hast, bleibt.
- **Böden und Hangtexturen:** Es bleibt stehen, was gerade benutzt wird, und die Standardtextur für Abhänge. Gibt es keine eigenen Böden, bleiben die mitgelieferten in der Auswahl. Der *Feldweg* bei den Straßen ist `boden/erde`.
- **Tablet:** Dort gilt dasselbe, sobald du die Karte neu öffnest. Typen, die auf der Karte schon vorkommen, bleiben dort wählbar.

| Art | Mitgeliefert |
| --- | --- |
| `steg` | `steg` |
| `bruecke` | `holzbruecke`, `steinbruecke` |
| `mauer` | `zaun`, `steinmauer`, `ziegelmauer`, `stadtmauer` |
| `baum` | `laubbaum`, `nadelbaum`, `hangkiefer`, `krummer_laubbaum` |
| `busch` | `hecke`, `busch`, `hangbusch` |
| `pflanze` | `blumen`, `hangfarn`, `efeu`, `polsterblumen` |
| `objekt` | `steine` |
| `gras` | `horstgras`, `wiesengras`, `weizen`, `schilf`, `pampasgras`, `trockengras` |
| `foliage` | `kurzes_gras`, `wildblumen`, `gaensebluemchen`, `farn`, `seegras` |
| `boden` | `wiese`, `erde`, `sand`, `fels`, `waldboden`, `pflaster`, `asphalt`, `kies` |
| `hang` | `bergwand`, `schichtfels`, `schiefer`, `moosfels`, `kalkfels`, `erdhang`, `eiswand`, `bruchstein` |
| `aufkleber` | `moos`, `risse`, `laub`, `schmutz`, `pfuetze`, `fussspuren` |

Pinselformen und die gezeichneten Halme beim Gras bleiben immer.

## Vorschaubild

- **Muss:** Jeder Typ bringt ein Bild für die Auswahl mit.
- **Format:** jedes, das Godot lesen kann, also PNG, WebP, JPG, SVG, BMP, TGA, EXR, HDR, DDS oder KTX.
- **Wo:** beim Anlegen wählen, später unter **Vorschau** in der Leiste ändern. Ohne Eintrag zählt ein Bild, das so heißt wie die `.tres`-Datei des Typs oder wie sein erstes Modell und im selben Ordner liegt.
- **Empfohlen:** quadratisch, 128 × 128 Pixel, durchsichtiger Hintergrund, das Modell schräg von vorn und fast bis zum Rand. Andere Größen und Seitenverhältnisse werden eingepasst, nicht verzerrt.
- **Fehlt es,** steht in der Auswahl ein Fragezeichen. Der Typ lässt sich trotzdem benutzen.
- Ins fertige Spiel muss das Bild nicht mit, es dient nur der Auswahl.

## Für alle Modelle

**Muss**
- **Maßstab:** 1 Einheit = 1 Meter. In Blender vor dem Export *Strg+A → Alle Transformationen anwenden*.
- **Oben ist +Y.** Der glTF-Export aus Blender stellt das mit *+Y oben* selbst um.
- **Ursprung am Boden:** Die Unterkante liegt bei Höhe 0. Wurzeln oder Fundament dürfen etwas darunter reichen, das hilft am Hang.
- **Feste Meshes:** Übernommen werden sichtbare `MeshInstance3D` mit ihren Materialien und alle `CollisionShape3D`.
- **Nicht übernommen** werden Skripte, Animationen, Skelette, Lichter, Partikel und Sounds. Solche Objekte stellst du als normale Szene auf die Karte.

**Empfohlen**
- **Wenige Materialien:** 1 bis 2 je Modell. Jedes weitere kostet pro Raster (8, 16 oder 32 m) einen Zeichenaufruf mehr.
- **Texturen** 512 bis 1024 Pixel. Blätter mit *Alpha-Schnitt* (Alpha Scissor) statt weicher Transparenz.
- **LODs an:** Godot erzeugt sie beim Import von `.glb` von selbst, sofern *Generate LODs* an bleibt. Fehlen sie, erzeugt das Addon beim Laden welche und verwirft Stufen, bei denen sich Umriss, Oberfläche oder Punktfarben zu stark ändern. Eckige Modelle aus vielen Einzelteilen bekommen so oft keine, dafür lohnen sich eigene Stufen.
- **`StandardMaterial3D` ohne Sondereffekte:** Nur damit gehen die LOD-Stufen weich ineinander über. Textur, Farbe, Punktfarben, Metall, Rauheit, Normal Map, Leuchten, AO und Alpha-Schnitt sind möglich. Mit anderen Materialien springt das Modell zwischen den Stufen.
- **Farbvielfalt über Varianten:** Mehrere Modelle in einem Typ werden zufällig gemischt.

## Ketten: Hecke, Zaun, Mauer

Teile werden entlang der gezogenen Linie lückenlos aneinandergesetzt. In Kurven biegt das Addon jedes Teil mit, ein einzelner Knick ab 30° wird als Ecke auf Gehrung geschnitten.

**Muss**
- **Beide Enden passen aneinander.** Das linke Ende eines Teils stößt direkt an das rechte des nächsten.
- **Nichts ragt über die Enden hinaus.** Als Länge zählt die gesamte Ausdehnung, auch ein einzelnes abstehendes Blatt.
- **Quer zur Laufrichtung mittig** auf dem Ursprung. In Laufrichtung gleicht das Addon selbst aus.
- **Längere Seite = Laufrichtung.** Ist ein Modell breiter als lang, unter *Weitere Einstellungen …* die *Laengsachse* auf X oder Z stellen.
- **Mauern:** Im Typ *Senkrecht* einschalten, dann bleiben sie am Hang aufrecht. Das Modell etwa 15 bis 40 cm unter den Boden ziehen, damit unten kein Spalt bleibt.

**Empfohlen**
- **Pfosten nur an einem Ende oder in der Mitte.** Stehen sie an beiden Enden, verdoppeln sie sich an jeder Naht.
- **2 m lang.** Kürzere Teile (1 m) folgen engen Kurven und Hügeln besser.
- **Mehrere Varianten gleich lang** bauen. Die Länge des ersten Modells bestimmt die Einteilung.
- **Gerade abschließende Enden** mit gleichem Querschnitt. In Kurven treffen sie genau aufeinander.
- **Höchstens 40.000 Ecken und keine Knochen.** Sonst wird das Teil nicht gebogen und bleibt in Kurven gerade.

Gut zu wissen: Damit die Linie genau aufgeht, werden Teile in der Länge leicht angepasst. Tauschst du ein Modell aus, füllt das neue die vorhandenen Plätze. Kürzere Teile werden wiederholt, deutlich längere gestaucht. Ist das neue Modell länger als etwa 3 m, die Reihe besser neu ziehen. Eigene Eck- oder Endstücke gibt es nicht.

**Freie Enden von Hecken sind rund.** Das Addon legt dafür das Modell mit Blättern und Texturen im Halbkreis um das Ende, die Reihe bleibt so lang wie gezogen. Dabei zählt die Hälfte links der Laufrichtung, beide Seiten sollten also ähnlich aussehen. Unter *Weitere Einstellungen …* stellt *Enden* das für jeden Typ um: *Gerade* lässt die Schnittfläche stehen, *Rund* gilt auch für Mauern.

**An Kreuzungen** treffen sich Reihen genau in einem Punkt, ihre Teile stecken dort ineinander. Sauber sieht das aus, wenn Mauern überall gleich dick und gleich hoch sind. Ein Pfosten oder Turm darüber ist ein einzelnes Objekt und wird von Hand gesetzt.

## Häuser und Tore zum Anschließen

Gebäude sind normale Szenen und kommen nicht über den Editor auf die Karte. Straßen und Mauern können trotzdem daran andocken, mit dem Node **TerrainVerbinder** als Kind in der Szene des Gebäudes:

- **Ort:** dort, wo die Straße oder Mauer ansetzen soll, also vor der Türschwelle oder mittig am Ende der Tormauer.
- **Richtung:** Der gelbe Pfeil zeigt nach −Z und vom Gebäude weg.
- **Höhe:** die der Türschwelle. Straßen, die den Boden ebnen, kommen genau dort an.
- **Tore:** zwei Verbinder für die Mauer, links und rechts, und zwei für die Straße, davor und dahinter. Unter *Verbindet* jeweils nur das Passende anhaken.

## Einzelne Objekte: Bäume, Büsche, Laternen

- **Ursprung in der Stammmitte**, nicht in der Mitte der Krone. Darum wird gedreht.
- **Rundum ansehnlich**, denn jedes Stück wird zufällig gedreht. Für Laternen *Zufaellig Drehen* ausschalten.
- **Größe** schwankt ab Werk zwischen 90 und 115 %, einstellbar je Typ.
- **Wurzeln 0,1 bis 0,3 m tief** unter den Ursprung ziehen, dann schwebt am Hang nichts.

Bäume setzt man einzeln, 20 bis 300 % groß. Modelle also in normaler Größe bauen und bei weiten Unterschieden lieber eigene Varianten anlegen.

## Bäume und Pflanzen für Abhänge

Sie wachsen aus einer Wand heraus oder liegen an ihr an. Was von beidem gilt, legt *Standort* im Typ fest, zu finden bei **Bäume**, **Büsche** und **Blumen** unter *Weitere Einstellungen …*:

| | *Hang aufrecht* | *Hang anliegend* |
| --- | --- | --- |
| **Für** | Bäume, Büsche, Farne | Efeu, Ranken, Moos, Polsterblumen |
| **+Y des Modells** | zeigt immer senkrecht nach oben | zeigt an der Wand hinauf |
| **+Z des Modells** | zeigt waagerecht vom Hang weg | zeigt aus der Wand heraus |
| **Ursprung** | dort, wo der Stamm aus dem Fels tritt | auf der Wandfläche, bei Ranken im oberen Drittel |
| **Dreiecke** | bis 10.000 | bis 1.500 |

**Muss**
- **Vorderseite auf +Z.** In Blender ist das −Y, also die Ansicht *Vorne* (Numpad 1). Zeigt das Modell nach hinten, meldet es das Addon.
- **Stamm und Wurzeln reichen in den Hang:** 0,4 bis 0,6 m nach −Z und etwas nach unten. An sanften Hängen schwebt sonst der Stammfuß.
- **Seitlich mittig** auf dem Ursprung. Nach vorn darf es beliebig ausladen.

**Empfohlen**
- **Erst hinaus, dann hinauf:** Der Stamm führt 0,5 bis 1 m vom Hang weg, bevor er sich aufrichtet. So steckt die Krone auch an einer senkrechten Wand nicht im Fels.
- **Die Rückseite darf fehlen,** man sieht sie nicht. Blätter, die weit abstehen, brauchen beide Seiten.
- **Anliegende Pflanzen höchstens 2 m breit** und 5 bis 15 cm dick. An unebenem Fels steckt sonst ein Teil im Boden, und ein anderer steht ab.
- **Gedreht** wird nur leicht zur Seite, bis etwa 28°. Mehr Abwechslung bringen zwei oder drei Varianten.
- **Kollision:** Für begehbare oder feste Stämme eine Kapsel entlang des Stamms. Anliegende Pflanzen bekommen von selbst keine, bei aufrechten Pflanzen *Auto Kollision* ausschalten.

Steil genug ist es ab etwa 37°. Auf flacherem Boden setzt der Streupinsel diese Typen nur, wenn *Nur wo es passt* aus ist.

## Foliage: Bilder und Modelle für dichten Bewuchs

**Aus Bildern**
- **Muss:** PNG, WebP oder TGA mit durchsichtigem Hintergrund. Die Pflanze steht unten auf der Bildkante, ohne leeren Rand darunter.
- **Harte Kanten:** Alles unter 50 % Deckkraft wird weggelassen, weiche Übergänge fransen aus.
- **256 bis 512 Pixel** hoch reichen. Das Seitenverhältnis bleibt erhalten, die Höhe in Metern stellt man im Typ ein.
- **Ohne Schatten** im Bild und von der Seite gesehen. Daraus entstehen drei gekreuzte Flächen.

**Aus Modellen**
- **Sehr sparsam:** 5 bis 200 Dreiecke, ein Material. Auf einer Wiese stehen schnell Tausende.
- **Ursprung am Fuß**, der Wind biegt alles ab dort nach oben.
- **Material:** Bei Wind über 0 übernimmt das Addon Farbe, Textur und Punktfarben eines normalen Materials. Eigene Shader bleiben unverändert und bekommen keinen Wind.
- **Kollision** wird ignoriert.

## Grasmodelle

Für den Pinsel **Gras**, anzulegen mit **+ Eigenes Grasmodell …** oder über die cfg als `gras`.

- **Ein ganzes Büschel je Modell,** nicht ein einzelner Halm. Üblich sind 1 bis 10 davon je Quadratmeter.
- **Ursprung am Fuß,** in der Mitte des Büschels. Der Wind biegt alles ab dort nach oben.
- **Höchstens 200 Dreiecke,** ein Material. Auf einer Wiese stehen schnell Tausende.
- **Größe:** Beim Auswählen gilt die Höhe des Modells. Der Pinsel skaliert es auf die eingestellte.
- **Material:** wie bei Foliage. Farbe, Textur und Punktfarben eines normalen Materials werden übernommen, eigene Shader bleiben, bekommen aber keinen Wind.
- **Vorschaubild** neben dem Modell mit gleichem Namen. Fehlt es, steht in der Auswahl ein Fragezeichen.
- Mehrere Modelle in einem Typ werden gemischt. Gespeichert wird er in `res://terrain_objekte/gras`.

## Bilder für Aufkleber und Pinselformen

**Aufkleber**
- **Muss:** PNG, WebP oder TGA mit durchsichtigem Hintergrund. Weiche Übergänge sind hier erwünscht.
- **256 bis 512 Pixel** reichen. Das Seitenverhältnis bleibt erhalten.
- **Etwas Rand frei lassen,** sonst wirkt der Aufkleber abgeschnitten.
- **Oberkante:** An Wänden zeigt sie nach oben, bei *Folgt Strich* in Zugrichtung.
- **Mehrere Varianten** eines Motivs fallen weniger als Wiederholung auf.
- **Ohne Schatten und Glanz** zeichnen, das Licht kommt aus der Szene.
- **Normal Maps** lassen sich im Inspektor unter *Normalbilder* in derselben Reihenfolge ergänzen.

**Eigene Modelle bekleben:** Häuser und andere Szenen brauchen einen `StaticBody3D` mit `CollisionShape3D`.

**Pinselform für die Tönung**
- Quadratisch, Schwarz-Weiß genügt. Hell färbt voll, Schwarz oder Durchsichtig gar nicht.
- Nur grobe Formen wirken: Bei einem 10 m breiten Pinsel bleiben etwa 20 × 20 Farbpunkte übrig.

## Kleines zum Streuen: Pilze, Muscheln, Steine

- **Sparsam:** bis 300 Dreiecke, ein Material. Davon stehen schnell Hunderte auf der Karte.
- **Kleine Gruppen** (3 bis 5 Pilze) in einem Modell wirken voller als einzelne.
- **Sichtweite** im Typ setzen, 60 m reichen für Blumen. *Auto Kollision* für Blumen ausschalten.

## Monster für Spawn-Zonen

- **Muss:** Die Szene hat einen 3D-Node als Wurzel, am besten `CharacterBody3D`. Hier bleiben Skripte und Animationen erhalten.
- **Muss:** Ursprung zwischen den Füßen. Bei Schwimmern auf Höhe der Wasserlinie.
- **Muss:** Es bewegt sich selbst. Die Zone sorgt nur für Erscheinen und Verschwinden.
- **Revier:** `global_position` in `_ready()` ist der Erscheinungsort. Darum herum wandern lassen, sonst verlässt es die Zone.
- **Blickrichtung** gibt die Zone zufällig vor.
- **Schwimmer:** als *Wasser* markieren und *Platz* auf den Schwimmradius stellen, damit es nicht ans Ufer stößt.
- **Dreiecke:** bis 10.000, denn oft sind 10 bis 20 gleichzeitig zu sehen.

## Stege und Brücken

- **Muss: eigene Kollision** mit ebener Lauffläche. Hier ergänzt das Addon nichts, weil Geländer sonst den Weg versperren.
- **1 m kurze Teile,** die an beiden Enden bündig schließen. Aus ihnen setzt sich jede Länge zusammen, in Kurven biegen sie sich mit.
- **Laufrichtung:** Teile sind meist breiter als lang. Bis 4 m Größe nimmt das Addon die kürzere Seite. Liegt das Modell quer, unter **Längs** in der Leiste X oder Z wählen.
- **Lauffläche auf Höhe 0 bis 0,06 m** über dem Ursprung. Bei Stegen liegt der 0,2 m über dem Wasser, bei Brücken an beiden Enden auf dem Boden. So entsteht keine Stufe.
- **Geländer** nur an den Seiten, mit eigener schmaler Kollision. Mindestens 1,5 m Platz dazwischen lassen.
- **Quer mittig** auf dem Ursprung.

**Stege**
- *Schwimmt* ist an: Das Modell liegt knapp über dem Wasser und an Land auf dem Boden.
- **Pfosten** 1 bis 1,5 m nach unten ziehen, sie verschwinden im Wasser.

**Brücken**
- *Schwimmt* und *Spannt* sind an: Die Brücke läuft gerade von einem Ende zum anderen, egal, wie tief es darunter ist. Ragt der Boden dazwischen höher, liegt sie auf ihm.
- **Wölbung** (*Woelbung*) hebt die Mitte an, als Anteil der Länge. 4 bis 8 % wirken natürlich, ab etwa 15 % wird der Anfang für viele Figuren zu steil.
- **Unterseite** mitbauen: Träger oder Mauerwerk 0,3 bis 0,8 m tief, man sieht sie vom Ufer aus.
- **Keine Pfeiler im Teil.** Sie wiederholten sich jeden Meter. Stelle sie als eigene Szene darunter.
- **Am Bogen** werden die Teile leicht geneigt aneinandergesetzt. Weit nach unten reichende Seiten klaffen dort etwas auf.
- Vorbilder: `modelle/bruecke_holz.tscn` und `modelle/bruecke_stein.tscn` im Addon.

## Kollision

Ohne eigene Form ergänzt das Addon eine einfache: Ketten bekommen eine Box in Modellgröße, einzelne Objekte einen Zylinder am Stamm. Abschalten lässt sich das je Typ mit *Auto Kollision*, etwa für Büsche zum Durchlaufen.

Eigene Formen legst du so an:
- **In Godot:** Szene mit `StaticBody3D` und `CollisionShape3D`. Box, Zylinder und Kapsel sind am schnellsten.
- **In Blender:** Ein einfaches Objekt mit der Endung `-colonly` (nur Kollision) oder `-convcolonly` (konvex) benennen.

Hecken und Zäune am besten höher als die Sprunghöhe deiner Figur machen.

## Texturen für Straßen, Wege und Böden

**Muss**
- **Nahtlos kachelbar** in beide Richtungen.
- **Quadratisch.** Andere Formate werden verzerrt.
- **Farbe** (Albedo, sRGB) als Grundlage. Roughness-Maps nutzt das Gelände nicht.
- **Keine Laufrichtung.** Die Textur liegt von oben auf der Karte und dreht sich nicht mit der Straße. Mittelstreifen, Fahrspuren oder Schienen gehen daher nicht. Bretter und Platten schon, sie zeigen aber überall in dieselbe Richtung.

**Empfohlen**
- **1024 × 1024 Pixel** auf 2 m. 512 reicht für ruhige Böden, mehr als 2048 lohnt nicht.
- **Keine Schatten oder Glanzlichter** in der Textur, das Licht kommt aus der Szene.
- **Gleichmäßig:** Auffällige Flecken oder einzelne Blumen wiederholen sich sichtbar.
- **Motiv passend zur Kachel:** Ein 25 cm breiter Pflasterstein ist bei 2 m Kachel und 1024 Pixeln 128 Pixel breit.
- **Transparenz** weglassen, sie wird ignoriert.

**Normal Map und Höhenkarte** (optional)
- **Benennung:** `name_color`, `name_normal` und `name_height` im selben Ordner werden zusammen erkannt. Auch `_albedo`, `_nor` und `_disp` gehen.
- **Normal Map im OpenGL-Format:** Grün zeigt nach oben. Bei DirectX-Karten wirken Beulen wie Dellen, dann im Import *Invert Y* einschalten.
- **Höhenkarte:** Graustufen, hell ist oben. Sie steuert den Parallax-Effekt. Weiche Übergänge wirken besser als harte Stufen.
- **Gleiche Kachelung** wie die Farbtextur. Intern werden beide auf 512 × 512 Pixel verkleinert.
- **Ohne beide** zählt die Helligkeit der Farbtextur. Das klappt gut bei hellen Steinen mit dunklen Fugen und schlecht bei dunklen Steinen mit hellen Fugen.

**Texturen für Abhänge**
- Es gilt dasselbe wie für Böden: quadratisch und nahtlos kachelbar.
- **Oben im Bild ist oben an der Wand.** Schichten und Laufspuren dürfen hier also eine Richtung haben.
- **Große Kacheln:** 6 bis 10 m mit großen Formen. Kleine Kacheln wiederholen sich an hohen Wänden sichtbar.
- **Keine Fugen** rund um jede Fläche, sonst wirkt der Fels gemauert.
- **1024 × 1024 Pixel.** Andere Größen rechnet das Addon darauf um.

Mipmaps schaltet das Addon beim Auswählen selbst ein. Kachelgröße (0,5 bis 16 m), Rand und Randstein stellst du in der Werkzeugleiste ein. Je Aussehen sind 16 eigene Straßen und Böden möglich, dazu 24 eigene Texturen für Abhänge. Die ersten acht Straßen und Böden behalten ihre volle Auflösung, ab dem neunten rechnet das Addon sie auf 1024 × 1024 Pixel um.

## Musik für Gebiete

- **Muss:** `.ogg`, `.mp3` oder `.wav`, von Godot importiert.
- **Empfohlen:** Ogg Vorbis, für lange Stücke deutlich kleiner als WAV.
- **Schleife:** Im Import *Loop* einschalten, dann geht das Ende nahtlos in den Anfang über. Ohne *Loop* beginnt das Stück nach dem Ende von selbst neu, dabei kann eine kurze Lücke zu hören sein.
- **Ähnlich laut** abmischen. Kleine Unterschiede gleicht der Regler *Lautstärke* je Gebiet aus.

## Zum Vergleich

Gemessen an Modellen aus einem echten Spielprojekt, die alle funktionieren:

| Modell | Größe (B × H × T) | Dreiecke | Materialien |
| --- | --- | --- | --- |
| Hecke im Holzkasten | 1,10 × 1,30 × 2,05 m | 15.728 | 6 Oberflächen in 2 Meshes |
| Zaun | 2,07 × 0,97 × 0,14 m | 616 | 1 |
| Laubbaum | 3,61 × 5,01 × 3,44 m | 2.356 | 4 |
| Zehn Nadelbäume | 1,8 bis 4,9 m breit, 2,6 bis 7,5 m hoch | 5.830 bis 15.748 | 1 |

Der Zaun ist ein gutes Vorbild. Die Hecke darf für lange Reihen gern sparsamer sein: weniger Dreiecke und höchstens zwei Materialien.

## Checkliste vor dem Export

- [ ] Transformationen angewendet, Größe in Metern stimmt
- [ ] Unterkante auf Höhe 0, Ursprung mittig
- [ ] Hangpflanze: +Z zeigt vom Hang weg, Wurzeln reichen nach −Z in den Fels
- [ ] Kette: Enden schließen bündig, nichts steht über
- [ ] Höchstens zwei Materialien, Dreiecke im Rahmen
- [ ] Vorschaubild liegt daneben und heißt wie das Modell
- [ ] Steg, Brücke: 1 m lang, Lauffläche auf Höhe 0, eigene Kollision
- [ ] Gras: ein ganzes Büschel, höchstens 200 Dreiecke, ein Material
- [ ] Haus, Tor: TerrainVerbinder an jeder Stelle, an der etwas ansetzen soll, Pfeil nach außen
- [ ] Kollision vorhanden oder automatische gewünscht
- [ ] Textur: quadratisch, nahtlos, ohne Richtung und Schatten
