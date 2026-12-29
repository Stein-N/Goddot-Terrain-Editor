@tool
@icon("icons/terrain.svg")
class_name TerrainWelt
extends Node3D
## Gelaende fuer 3D-Rollenspiele und offene Welten. Im Editor anklicken und mit den Pinseln links bemalen.
##
## Nuetzlich im Spiel: hoehe_bei(), ist_hohes_gras(), boden_bei() und die Signale fuer hohes Gras.

signal hohes_gras_betreten
signal hohes_gras_verlassen
## Kommt nach jedem Meter, den der Spieler im hohen Gras zuruecklegt. Praktisch fuer Geraeusche oder Ereignisse.
signal hohes_gras_schritt
## Der Spieler ist ins Wasser geraten, z. B. weil er surft oder hineingesprungen ist.
signal wasser_betreten
signal wasser_verlassen
## Ein Monster einer Spawn-Zone ist erschienen bzw. verschwindet, weil der Spieler zu weit weg ist.
signal monster_erschienen(monster: Node3D, zone: TerrainSpawnZone)
signal monster_verschwunden(monster: Node3D, zone: TerrainSpawnZone)
## Der Spieler hat eine Stadt, eine Route oder ein anderes gemaltes Gebiet betreten bzw. verlassen.
## Steht er beim Start schon darin, kommt das Signal gleich im ersten Physik-Schritt.
signal gebiet_betreten(gebiet: TerrainGebiet)
signal gebiet_verlassen(gebiet: TerrainGebiet)
## Der Spieler hat ein Gebiet betreten, bei dem unter "ereignis" etwas eingetragen ist.
signal gebiet_ereignis(ereignis: StringName, gebiet: TerrainGebiet)
## Die Rastergroesse wurde umgestellt.
signal raster_geaendert
## Der Boden-Shader wurde umgestellt.
signal boden_shader_geaendert

const Vorlage := preload("terrain_vorlage.gd")
const Kette := preload("terrain_kette.gd")
const Spawner := preload("terrain_spawner.gd")
const Foliage := preload("terrain_foliage.gd")
const Aufkleber := preload("terrain_aufkleber.gd")
const Relief := preload("terrain_relief.gd")
const Wellen := preload("terrain_wellen.gd")
const Meer := preload("terrain_meer.gd")
const Felsen := preload("terrain_felsen.gd")
const Sicht := preload("terrain_sicht.gd")
const Blende := preload("terrain_blende.gd")
const Verdecker := preload("terrain_verdecker.gd")
const Gebiete := preload("terrain_gebiete.gd")
const SHADER := preload("shader/terrain.gdshader")
const GRAS_SHADER := preload("shader/gras.gdshader")
const WASSER_SHADER := preload("shader/wasser.gdshader")
const FALL_SHADER := preload("shader/wasserfall.gdshader")
const FELS_SHADER := preload("shader/felsen.gdshader")
## Mitgelieferte Texturen in der Reihenfolge von TerrainDaten.Boden, dazu ihre Kachelgroesse in Metern.
const BODEN_TEXTUREN: Array[Texture2D] = [preload("boeden/wiese.res"), preload("boeden/erde.res"), preload("boeden/sand.res"), preload("boeden/fels.res"), preload("boeden/waldboden.res"), preload("boeden/pflaster.res"), preload("boeden/asphalt.res"), preload("boeden/kies.res")]
const BODEN_KACHELN: Array[float] = [5.0, 4.0, 4.0, TerrainAussehen.HANG_KACHEL, 4.0, 2.4, 4.0, 2.4]
## So tief reicht ihr Relief in Metern.
const BODEN_TIEFEN: Array[float] = [0.025, 0.02, 0.022, 0.30, 0.035, 0.04, 0.008, 0.035]
const EIGENE_TIEFE := 0.03
## So viele Plaetze kann der Boden-Shader haben. Benutzt wird die kleinste Fassung, die fuer die Karte reicht.
const PLATZZAHLEN: Array[int] = [8, 10, 12, 16, 24]
const EINZELN := 16 ## So viele Bodentexturen bindet der Shader einzeln in voller Aufloesung.
## Mittlere Farbe dieser Texturen, gemessen von tools/boeden_bauen.gd.
const MITTEL: Array[Color] = [Color(0.47, 0.70, 0.30), Color(0.77, 0.64, 0.47), Color(0.90, 0.82, 0.65), Color(0.54, 0.50, 0.45), Color(0.36, 0.39, 0.21), Color(0.72, 0.67, 0.56), Color(0.43, 0.43, 0.45), Color(0.63, 0.58, 0.49)]
const RASTER: Array[int] = [8, 16, 32] ## Waehlbare Kantenlaengen eines Blocks in Metern.
const ZELLE := TerrainDaten.ZELLE
const HANG_SCHWENK := deg_to_rad(28.0) ## So weit drehen sich Hangpflanzen hoechstens zur Seite.
const FERN_AB := 70.0 ## Ab hier zeichnet ein groeberes Gitter. Bis dahin hat sich das feine schon angeglichen.
const FERN_AB_SCHNELL := 35.0 ## Dasselbe mit dem schnellen Boden-Shader. Handys kosten viele Dreiecke mehr als Pixel in der Ferne.
const SCHUERZE := 1.0
const STUFE := 0.45 ## Groessere Spruenge des Spiegels zwischen zwei Punkten gehoeren zu einem Wasserfall.
const HALME_JE_MODELL := 7 ## So viele Halme hat das Modell eines Grasbueschels.
const WATEN := 0.3 ## Bis zu dieser Tiefe kann man ins Wasser laufen.
const WAND := 2.5 ## Hoehe der unsichtbaren Waende ueber dem Wasser.
const KEIN_WASSER := TerrainDaten.KEIN_WASSER
## So weit vor der Kante beginnt das Wasser zu ziehen, so weit hinter dem Aufprall beruhigt es sich.
const FALL_VORLAUF := 6.0
const UFER_VOR_KANTE := 0.8 ## So weit vor der Kante steht das Ufer noch, naeher bricht es schon mit ihr weg.
const FALL_AUSLAUF := 5.0
const FALL_TEMPO := 2.2 ## Meter je Sekunde an der Kante.

## Die Karte. Wird beim Speichern der Szene automatisch als eigene Datei abgelegt.
@export var daten: TerrainDaten: set = _setze_daten
## Farben und Texturen. Leer bedeutet Standard-Aussehen.
@export var aussehen: TerrainAussehen: set = _setze_aussehen
## Die Spielfigur. Laesst Gras zur Seite weichen und loest die Signale fuer hohes Gras aus.
@export var spieler: Node3D: set = _setze_spieler
## Laesst Monster aus den gemalten Spawn-Zonen erscheinen. Fuer Zwischensequenzen ausschalten.
@export var monster_spawnen := true
@export_group("Gebiete")
## Blendet die Musik der gemalten Gebiete ineinander. Ausschalten, wenn dein Spiel das selbst macht, oder fuer Kaempfe.
@export var gebiete_musik := true
## Laeuft, solange die Figur in keinem Gebiet mit eigener Musik ist.
@export var grundmusik: AudioStream
@export_range(-60.0, 12.0, 0.5, "suffix:dB") var grundmusik_lautstaerke := 0.0
@export var musik_bus := &"Master"
@export_group("Wasser")
## Fluesse nehmen die Spielfigur mit, sobald sie tiefer als bis zu den Knien darin steht. Dafuer muss sie ein CharacterBody3D sein.
@export var stroemung_schiebt := true
## Ringe und Kielwasser um Spielfigur, Monster und alles mit einem TerrainSchwimmer.
@export var wellen := true
@export_group("Meer", "meer_")
## So hoch werden die Wellen am Meer. Sie laufen auf den Strand und wieder zurueck. 0 laesst das Meer still liegen. Karten, die
## aneinandergrenzen, brauchen dieselben drei Werte.
@export_range(0.0, 1.5, 0.05, "suffix:m") var meer_wellenhoehe := 0.35: set = _setze_wellenhoehe
## Von einem Wellenkamm zum naechsten.
@export_range(4.0, 30.0, 0.5, "suffix:m") var meer_wellenabstand := 9.0: set = _setze_wellenabstand
## So schnell laufen sie auf das Ufer zu.
@export_range(0.3, 6.0, 0.1, "suffix:m/s") var meer_tempo := 2.2
@export_group("Wasserfall")
@export var wasserfall_nebel := true: set = _setze_nebel
## Wie dick das Wasser faellt. 1 passt zu Tiefe und Stroemung des Flusses.
@export_range(0.3, 3.0, 0.05, "suffix:×") var wasserfall_dicke := 1.0: set = _setze_fall_dicke
## Felsbrocken an Kante, Seiten und Fuss. Sie verdecken die Luecken zwischen Klippe und Wasser.
@export var wasserfall_felsen := true: set = _setze_felsen
@export_range(0.4, 2.5, 0.05, "suffix:×") var felsen_groesse := 1.0: set = _setze_felsen_groesse
## Jeder Wasserfall wuerfelt seine Felsen selbst. Gefallen sie nicht, eine andere Zahl ausprobieren.
@export_range(0, 999, 1) var felsen_zufall := 0: set = _setze_felsen_zufall
## Eigene Modelle statt der eingebauten Brocken. Sie werden zufaellig gemischt, gedreht und passend skaliert.
@export var eigene_felsen: Array[PackedScene] = []: set = _setze_eigene_felsen
## Eigenes Rauschen als Schleife. Leer nutzt das eingebaute.
@export var wasserfall_klang: AudioStream
@export_range(-60.0, 12.0, 0.5, "suffix:dB") var wasserfall_lautstaerke := -8.0
@export var wasserfall_bus := &"Master"
@export_group("Leistung")
## Schnell zeichnet den Boden etwas einfacher, ohne Parallax und mit hoechstens zwei Boeden je Bildpunkt. Handys schaffen die
## volle Fassung nicht fluessig. Automatisch nimmt auf Android und iOS die schnelle, sonst die volle.
@export_enum("Automatisch", "Voll", "Schnell") var boden_shader := 0: set = _setze_boden_shader
## Nur mit dem schnellen Boden-Shader: Das Licht des Himmels wird fuer den Boden einmal ausgerechnet und nicht je Bildpunkt.
## Aendert sich der Himmel, etwa im Lauf eines Tages, rechnet der Boden so lange wieder genau.
@export var himmelslicht_fest := true: set = _setze_himmelslicht_fest
## Normal Maps auf dem Boden.
@export var relief := true: set = _setze_relief
## Raeumliche Tiefe von Steinen und Fugen in der Naehe. Braucht das Relief.
@export var parallax := true: set = _setze_parallax
@export_range(3.0, 60.0, 1.0, "suffix:m") var parallax_weite := 18.0: set = _setze_parallax_weite
@export_range(10.0, 300.0, 1.0, "suffix:m") var gras_sichtweite := 80.0: set = _setze_gras_sichtweite
@export var gras_schatten := false: set = _setze_gras_schatten
## Wie lange gesetzte Modelle in der Ferne ihre Details behalten. 0,5 vereinfacht sie schon auf halber Entfernung.
@export_range(0.1, 4.0, 0.05, "suffix:×") var modell_details := 1.0: set = _setze_modell_details
## Wie weich eine Stufe in die naechste uebergeht, als Anteil der Entfernung. 0 schaltet hart um und spart etwas Leistung.
@export_range(0.0, 0.8, 0.05) var weicher_uebergang := 0.3: set = _setze_weicher_uebergang
## Kantenlaenge der Raster, aus denen das Terrain gebaut ist. Kleinere lassen sich genauer ausblenden, brauchen aber
## mehr Zeichenaufrufe. An der Karte selbst aendert das nichts.
@export_enum("8 m:8", "16 m:16", "32 m:32") var raster_groesse := 32: set = _setze_raster_groesse
## Blendet im Spiel jedes Raster samt Pflanzen, Wasser und Objekten aus, das die Kamera nicht sieht.
## Mit nur einer Kamera bringt das kaum Tempo, Godot zeichnet ausserhalb des Bildes ohnehin nichts.
## Zeigen mehrere Kameras das Terrain, etwa bei geteiltem Bildschirm oder einer Minikarte, besser aus lassen.
@export var nur_sichtbares := false
## So weit um das Blickfeld bleibt alles stehen, damit Schatten von Baeumen und Huegeln daneben nicht verschwinden.
@export_range(0.0, 100.0, 1.0, "suffix:m") var sicht_rand := 16.0
## Diese Kamera entscheidet, was zu sehen ist. Leer: die gerade aktive.
@export var sicht_kamera: Camera3D
## Zeichnet im Spiel nicht, was komplett hinter Huegeln und Klippen liegt, auch Figuren und Gebaeude (Occlusion Culling).
## Lohnt sich in bergigen Karten und kostet etwas CPU. Fuer Hoehlen und Keller unter dem Terrain aus lassen.
@export var huegel_verdecken := false: set = _setze_huegel_verdecken
@export_group("Kollision")
## Haelt die Spielfigur am Ufer auf. Zum Surfen im Spiel ausschalten.
@export var wasser_sperrt := true: set = _setze_wasser_sperrt
@export_flags_3d_physics var kollision_ebene := 1: set = _setze_ebene
@export_flags_3d_physics var kollision_maske := 1: set = _setze_maske

var _material: ShaderMaterial
var _gras_material: ShaderMaterial
var _wasser_material: ShaderMaterial
var _fall_material: ShaderMaterial
var _fels_material: ShaderMaterial
var _fels_blenden := {} ## [von, bis] -> Kopie davon fuer eine LOD-Stufe.
var _fels_stufen := {} ## Form -> ihre LOD-Stufen.
var _fels_koerper: StaticBody3D
var _formvorschau: MeshInstance3D ## Nur im Editor, siehe zeige_form().
var _objektvorschau: Node3D ## Ebenso, siehe zeige_objekt().
var _textur_h: ImageTexture
var _textur_a: ImageTexture
var _textur_b: ImageTexture
var _textur_c: ImageTexture
var _textur_d: ImageTexture
var _plaetze := PackedInt32Array(range(8)) ## Platz im Shader -> Nummer des Bodens.
var _eigene_gruppen := 0 ## Bit 0: Boeden 8 bis 11 sind gemalt, Bit 1: 12 bis 15 und so weiter.
var _textur_mehr: Texture2DArray ## boden_e und boden_f.
var _textur_hang: ImageTexture
var _hang_benutzt := PackedByteArray() ## Gemalte Werte aus daten.hang_art, die auf der Karte vorkommen.
var _kacheln: Array[MeshInstance3D] = [] ## Je Block erst das feine, dann das grobe Gitter.
var _gras: Array[MultiMeshInstance3D] = []
var _objekte: Array[Node3D] = []
var _gesetzt := {} ## Block -> was in _objekte steht. Bleibt es gleich, bleibt auch der Node.
var _wasser: Array[MeshInstance3D] = []
var _wasser_stand := {} ## Block -> Fingerabdruck von allem, woraus seine Wasserflaeche entstand.
var _meer: Meer ## Null ohne Meer oder ohne Wellen.
## Fuer die App auf dem Tablet: Alle Boeden und Hangtexturen stehen von Anfang an bereit, nicht nur die der Karte. Sonst
## muesste der Shader mitten im Malen neu uebersetzt werden, sobald ein weiterer dazukommt.
var alles_bereit := false
var vorrat := {} ## Dazu fertig zerlegte Modelle: Szene -> Vorlage. Mehrere Karten duerfen sich einen teilen.
var meer_spaeter := false ## Fuer den Editor auf dem Tablet: Nach einem Strich folgen die Wellen erst mit hole_meer_nach().
var _meer_offen := Rect2i() ## Dort hat sich seitdem etwas getan, wovon die Wellen abhaengen.
var _meer_ganz := false ## Auf einer Karte daneben ist ein neues Ufer, alles muss neu gemessen werden.
var meer_im_hintergrund := OS.has_feature("threads") ## Sonst geht es Schritt fuer Schritt, etwa im Browser.
var _meer_lauf := {} ## Eine laufende Messung: { messung, bereich, ganz, nr }. nr ist -1, wenn es Schritt fuer Schritt geht.
var _meer_bloecke := PackedInt32Array() ## Ihre Wasserflaeche fehlt noch.
var _meer_nebenan: Array[TerrainWelt] = [] ## Karten, deren Ufer dabei mitzaehlt.
var _textur_feuchte: ImageTexture
var _sperre: StaticBody3D ## Unsichtbare Waende am Wasser.
var _faelle: MeshInstance3D
var _fall_liste: Array[Dictionary] = [] ## Sichtbare Wasserfaelle, siehe _suche_faelle.
var _spawner: Node
var _foliage: Foliage
var _gras_modelle: Foliage ## Liefert Meshes und Materialien der Grasmodelle, zeichnet selbst nichts.
var _aufkleber: Aufkleber
var _sicht: Sicht ## Nur im Spiel.
var _verdecker: Verdecker ## Nur im Spiel und nur mit huegel_verdecken.
var _textur_toenung: ImageTexture
var merke_treffbar := Engine.is_editor_hint() ## Nur zum Bekleben noetig, im Spiel nicht.
var nur_zeichnen := false ## Fuer den Editor auf dem Tablet: ohne Kollision, Laufsperren und Decals, die dort niemand braucht.
var _treffbar := {} ## Block -> gesetzte Objekte mit ihrer Lage, damit der Aufkleber-Pinsel sie findet.
var _textur_zonen: ImageTexture
var _gebiet_gewaehlt: TerrainGebiet ## Liegt im Editor ueber allen anderen.
var _gebiet_oben := -1 ## Seine Nummer, 0 solange es nirgends gemalt ist. -1: gar keine Gebiete zeigen.
var _gebiet_bild := PackedByteArray() ## Je Punkt die Nummern der zwei obersten Gebiete.
var _koerper: StaticBody3D
var _form: CollisionShape3D
var _vorlagen := {}
var _biegbar := {} ## Vorlage und Laufrichtung -> Kette.Form oder null.
var _gebogen := {} ## Schon gebogene Glieder, damit ein neuer Strich nur die neuen rechnet.
var _boxen := {}
var _bereit := false
var _himmel_fest := false ## Rechnet der Boden gerade mit festem Himmelslicht?
var _himmel_stand := 0 ## Fingerabdruck des Himmels, siehe _pruefe_himmel().
var _himmel_ruhe := 0 ## So oft in Folge war er unveraendert.
var _himmel_uhr := 0.0
var _vorzeichnen := 3 ## So viele Bilder dauert der Start noch, siehe _zeichne_vor().
var _typen_offen := false
var _foliage_offen := false
var _gras_offen := false
var _im_gras := false
var _im_wasser := false
var _gras_weg := 0.0
var _letzter_ort := Vector3.INF

## Einmalige Ereignisse, die schon ausgeloest haben. Mit dem Spielstand speichern und beim Laden wieder setzen.
static var erledigte_ereignisse: Array[StringName] = []

static var _gitter := {} ## Rastergroesse -> feines und grobes Gitter.
static var _gras_mesh: ArrayMesh
static var _rauschen: ImageTexture
static var _mittelwerte := {}
static var merke_relief := Engine.is_editor_hint() ## Berechnete Reliefs im Aussehen speichern.
static var _relief_ebenen := {} ## Zusammenstellung der Bilder -> Texture2DArray
static var _boden_shader := {} ## [Plaetze, mit gemalten Hangtexturen, schnell] -> Shader
static var _hang_ebenen := {} ## Zusammenstellung der Hangtexturen -> Texture2DArray
static var _nebel_mesh: QuadMesh
static var _tropfen_mesh: SphereMesh
static var _klang: AudioStreamWAV


func _ready() -> void:
	if daten == null:
		daten = TerrainDaten.neu()
		# Neue Karten uebernehmen im Editor das gemeinsame Aussehen des Projekts.
		if Engine.is_editor_hint() and aussehen == null and ResourceLoader.exists(TerrainAussehen.GEMEINSAM):
			aussehen = load(TerrainAussehen.GEMEINSAM)
	add_to_group(&"terrain_welt")
	set_process(not Engine.is_editor_hint())
	_bereit = true
	baue_neu()
	_pruefe_meer_an_grenzen.call_deferred()
	_setze_spieler(spieler)
	set_notify_transform(true)
	if not Engine.is_editor_hint():
		_suche_spieler.call_deferred()
		Gebiete.stelle_bereit(self)


## Ohne zugewiesene Figur gilt der erste Node in der Gruppe "spieler".
func _suche_spieler() -> void:
	if spieler == null and is_inside_tree():
		spieler = get_tree().get_first_node_in_group(&"spieler") as Node3D


func _notification(was: int) -> void:
	if was == NOTIFICATION_TRANSFORM_CHANGED and _material:
		_setze_versatz()
	if was == NOTIFICATION_EDITOR_PRE_SAVE:
		_speichere_karte()


func _setze_versatz() -> void:
	var ort := global_position
	_material.set_shader_parameter(&"zur_karte", global_transform.affine_inverse())
	_material.set_shader_parameter(&"versatz", Vector2(ort.x, ort.z) - Vector2.ONE * daten.groesse * 0.5)


#region Abfragen fuer das Spiel

func _lokal(welt: Vector3) -> Vector2:
	var p := to_local(welt)
	return Vector2(p.x, p.z)


## Hoehe des Bodens an dieser Stelle in Weltkoordinaten.
func hoehe_bei(welt: Vector3) -> float:
	var p := _lokal(welt)
	return to_global(Vector3(p.x, daten.hoehe_bei(p), p.y)).y


## Steht an dieser Stelle hohes Gras?
func ist_hohes_gras(welt: Vector3) -> bool:
	return daten.grashoehe_bei(_lokal(welt)) >= TerrainDaten.HOHES_GRAS_AB


## Hoehe des Grases an dieser Stelle in Metern, 0 ohne Gras.
func grashoehe_bei(welt: Vector3) -> float:
	return daten.grashoehe_bei(_lokal(welt))


## Name des Bodens, z. B. fuer Schrittgeraeusche: Wiese, Erde, Sand, Fels, Waldboden, Pflaster, Asphalt, Kies, Wasser
## oder der Name eines eigenen Bodens.
func boden_bei(welt: Vector3) -> StringName:
	if ist_wasser(welt):
		return &"Wasser"
	var boden := daten.boden_bei(_lokal(welt))
	if boden >= TerrainAussehen.FEST:
		var typ := aussehen.eigener(boden) if aussehen else null
		return StringName(typ.name) if typ else &"Wiese"
	return TerrainDaten.BODEN_NAMEN[boden]


## Name der Felstextur an dieser Stelle, z. B. Bergwand oder Schiefer, auch wenn hier gerade Wiese waechst.
func fels_bei(welt: Vector3) -> StringName:
	var a := aussehen if aussehen else TerrainAussehen.new()
	var art := daten.hangart_bei(_lokal(welt))
	return StringName(a.hang_name(art if art >= 0 and art in a.haenge() else a.hang_standard))


## Liegt an dieser Stelle Wasser?
func ist_wasser(welt: Vector3) -> bool:
	return daten.wasser_bei(_lokal(welt)) > KEIN_WASSER


## Art des Wassers: Fluss, See, Meer, Teich oder leer an Land. Praktisch zum Angeln oder Surfen.
func wasserart_bei(welt: Vector3) -> StringName:
	var art := daten.wasserart_bei(_lokal(welt))
	return [&"Fluss", &"See", &"Meer", &"Teich"][mini(art, TerrainDaten.Wasserart.TEICH)] if art >= 0 else &""


## Wassertiefe in Metern, 0 an Land. Ohne die Wellen des Meers.
func wassertiefe_bei(welt: Vector3) -> float:
	return wasserhoehe_bei(welt, false) - hoehe_bei(welt)


## Hoehe des Wasserspiegels in Weltkoordinaten. Ohne Wasser die Hoehe des Bodens. Am Meer geht sie mit den Wellen auf und ab,
## mit "mit_wellen" false bleibt sie ruhig.
func wasserhoehe_bei(welt: Vector3, mit_wellen := true) -> float:
	var p := _lokal(welt)
	var h := daten.wasser_bei(p)
	if h <= KEIN_WASSER:
		return hoehe_bei(welt)
	return to_global(Vector3(p.x, h + (meereswelle_bei(welt) if mit_wellen else 0.0), p.y)).y


## Wie weit das Meer hier gerade ueber oder unter seinem ruhigen Spiegel steht, in Metern. 0 auf Fluessen, Seen und an Land.
func meereswelle_bei(welt: Vector3) -> float:
	if _meer == null or meer_wellenhoehe <= 0.0:
		return 0.0
	var p := _lokal(welt)
	if daten.wasserart_bei(p) != TerrainDaten.Wasserart.MEER:
		return 0.0
	var werte: Vector4 = _meer.werte_bei(p)
	return Meer.welle(Vector2(welt.x, welt.z), werte.x, _meer_takt(), meer_wellenhoehe, meer_wellenabstand) * werte.y


## Stroemung in Metern je Sekunde und Weltrichtung, null an Land und in stillem Wasser. Fuer eigene Figuren:
## velocity += terrain.stroemung_bei(ort) oder den Ort direkt damit verschieben.
func stroemung_bei(welt: Vector3) -> Vector3:
	var p := _lokal(welt)
	var h := daten.wasser_bei(p)
	if h == KEIN_WASSER:
		return Vector3.ZERO
	var v := daten.stroemung_bei(p)
	for f in _fall_liste:
		v = _stroemung_am_fall(f, p, h, v)
	return global_basis.orthonormalized() * Vector3(v.x, 0, v.y)


## Zur Kante hin zieht jeder Fluss an, am Fuss drueckt das Wasser vom Wasserfall weg.
static func _stroemung_am_fall(f: Dictionary, p: Vector2, spiegel: float, v: Vector2) -> Vector2:
	var vorn: Vector2 = f.vorn
	var ab: Vector2 = p - f.mitte
	var halb: float = f.a.distance_to(f.b) * 0.5
	var quer := ab.dot(Vector2(vorn.y, -vorn.x))
	var weg := ab.dot(vorn)
	if weg > -FALL_VORLAUF and _vor_kante(f, weg, spiegel):
		var d := maxf(-weg, 0.0)
		var naehe := (1.0 - smoothstep(0.5, FALL_VORLAUF, d)) * (1.0 - smoothstep(halb, halb + 1.0, absf(quer)))
		return v.lerp(vorn * lerpf(FALL_TEMPO, 0.7, d / FALL_VORLAUF), naehe)
	if weg < FALL_AUSLAUF + f.weit and _im_becken(f, weg, spiegel):
		var rest := Vector2(quer - clampf(quer, -halb, halb), maxf(weg - f.weit, 0.0))
		var naehe := 1.0 - smoothstep(0.0, FALL_AUSLAUF, rest.length())
		var weiter := (vorn * (rest.y + 0.3) + Vector2(vorn.y, -vorn.x) * rest.x).normalized()
		return v.lerp(weiter * 1.6, naehe)
	return v


## Gehoert Wasser auf dieser Hoehe zum Fluss vor der Kante? Der darf dorthin steil abfallen, "weg" zaehlt nach vorn.
static func _vor_kante(f: Dictionary, weg: float, spiegel: float) -> bool:
	return weg < 1.0 and spiegel > f.oben - STUFE and spiegel < f.oben + STUFE + maxf(-weg, 0.0) * 0.5


## Und gehoert es zum Becken am Fuss? Auch von dort kann es steil weitergehen.
static func _im_becken(f: Dictionary, weg: float, spiegel: float) -> bool:
	return weg > -1.0 and spiegel < f.unten + STUFE and spiegel > f.unten - STUFE - maxf(weg, 0.0) * 0.5


## Setzt eine Ringwelle auf das Wasser, z. B. fuer einen Angelhaken oder einen Steinwurf. "staerke" von 0 bis 1,5.
func mache_welle(welt: Vector3, staerke := 0.8) -> void:
	if wellen and ist_wasser(welt):
		var v := stroemung_bei(welt)
		Wellen.ring(Vector3(welt.x, wasserhoehe_bei(welt, false), welt.z), staerke, Vector2(v.x, v.z))


## Laesst einen Node im Wasser Wellen ziehen. Jeden Physik-Schritt aufrufen. "unten" ist sein tiefster Punkt.
func mache_spur(wer: Node3D, unten := INF) -> void:
	var ort := wer.global_position
	if not wellen or not ist_wasser(ort):
		return
	var spiegel := wasserhoehe_bei(ort)
	unten = minf(unten, ort.y)
	if unten > spiegel - 0.05 or unten < spiegel - 2.5:
		return # Darueber oder weit unter der Oberflaeche.
	var v := stroemung_bei(ort)
	Wellen.spur(wer.get_instance_id(), Vector3(ort.x, wasserhoehe_bei(ort, false), ort.z), unten, Vector2(v.x, v.z))


## Die Karte unter diesem Ort, wenn mehrere in der Szene liegen. Sonst null.
static func karte_bei(wer: Node, welt: Vector3) -> TerrainWelt:
	for karte: TerrainWelt in wer.get_tree().get_nodes_in_group(&"terrain_welt"):
		if karte.ist_auf_karte(welt):
			return karte
	return null


## Die Spawn-Zone an dieser Stelle oder null.
func spawn_zone_bei(welt: Vector3) -> TerrainSpawnZone:
	var nr := daten.zone_bei(_lokal(welt))
	return daten.zonen_typen[nr - 1] if nr > 0 and nr <= daten.zonen_typen.size() else null


## Das wichtigste Gebiet an dieser Stelle oder null: zuerst zaehlt der Rang, dann das zuletzt angelegte.
func gebiet_bei(welt: Vector3) -> TerrainGebiet:
	var bestes: TerrainGebiet
	for g in gebiete_bei(welt):
		if bestes == null or g.rang >= bestes.rang:
			bestes = g
	return bestes


## Alle Gebiete an dieser Stelle, denn sie duerfen sich ueberlappen.
func gebiete_bei(welt: Vector3) -> Array[TerrainGebiet]:
	var aus: Array[TerrainGebiet] = []
	var bits := daten.gebiete_bits(_lokal(welt))
	for i in daten.gebiete_typen.size() if bits else 0:
		if bits & (1 << i) and daten.gebiete_typen[i]:
			aus.append(daten.gebiete_typen[i])
	return aus


## Die Gebiete, in denen die Spielfigur gerade steht.
func gebiete_hier() -> Array[TerrainGebiet]:
	return Gebiete.hier()


## Alle Monster, die gerade durch Spawn-Zonen da sind.
func monster() -> Array[Node3D]:
	return _spawner.alle() if _spawner else ([] as Array[Node3D])


## Raeumt alle Monster weg, z. B. vor einem Kampf in eigener Szene.
func entferne_monster() -> void:
	if _spawner:
		_spawner.entferne_alle()


func _eigene_koerper() -> Array[RID]:
	var aus: Array[RID] = []
	for k: StaticBody3D in [_koerper, _sperre, _fels_koerper]:
		if k:
			aus.append(k.get_rid())
	return aus


## Die Kamera, durch die gespielt wird, auch wenn gerade eine andere das Bild zeigt.
func spielkamera() -> Camera3D:
	if is_instance_valid(sicht_kamera) and sicht_kamera.is_inside_tree():
		return sicht_kamera
	return get_viewport().get_camera_3d()


## x: gerade eingeblendete Raster, y: alle Raster der Karte.
func sichtbare_raster() -> Vector2i:
	var alle := _wasser.size()
	return Vector2i(_sicht.sichtbar.count(1) if _sicht and _sicht.sichtbar else alle, alle)


func ist_auf_karte(welt: Vector3) -> bool:
	return daten.ist_auf_karte(_lokal(welt))


func _process(delta: float) -> void:
	Wellen.weiter(delta)
	Wellen.stelle_ein(_wasser_material)
	if _meer:
		_wasser_material.set_shader_parameter(&"meer_takt", _meer_takt())
		if _textur_feuchte:
			_material.set_shader_parameter(&"meer_takt", _meer_takt())
	if Engine.is_editor_hint():
		return
	if himmelslicht_fest and _material and not Engine.is_editor_hint() and ist_schnell():
		_himmel_uhr -= delta
		if _himmel_uhr <= 0.0:
			_himmel_uhr = 0.5
			_pruefe_himmel()
	if _vorzeichnen > 0:
		_zeichne_vor()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(spieler) or not spieler.is_inside_tree():
		return
	var ort := spieler.global_position
	_gras_material.set_shader_parameter(&"spieler", ort)
	# Auf Bruecken oder im Sprung hoch ueber dem Gras zaehlt es nicht.
	var drin := ist_hohes_gras(ort) and absf(ort.y - hoehe_bei(ort)) < 1.5
	if drin != _im_gras:
		_im_gras = drin
		_gras_weg = 0.0
		if drin:
			hohes_gras_betreten.emit()
		else:
			hohes_gras_verlassen.emit()
	elif drin:
		_gras_weg += Vector2(ort.x - _letzter_ort.x, ort.z - _letzter_ort.z).length()
		if _gras_weg >= 1.0:
			_gras_weg = fmod(_gras_weg, 1.0)
			hohes_gras_schritt.emit()
	# Auf einem Steg steht man ueber dem Wasser, nicht darin.
	# Im Meer zaehlt auch der ruhige Spiegel, sonst ginge man mit jeder Welle rein und raus.
	var spiegel := maxf(wasserhoehe_bei(ort), wasserhoehe_bei(ort, false))
	var nass := ist_wasser(ort) and ort.y < spiegel - 0.05
	if nass:
		mache_spur(spieler)
		if stroemung_schiebt and spieler is CharacterBody3D:
			# Im flachen Wasser steht man fest, brusttief nimmt es einen ganz mit.
			var halt := smoothstep(WATEN, 1.2, spiegel - ort.y)
			var schub := stroemung_bei(ort) * halt * delta
			for versuch in 3: # An Ufer und Steinen entlanggleiten statt haengen zu bleiben.
				if schub.length_squared() < 0.0000001:
					break
				var stoss := (spieler as CharacterBody3D).move_and_collide(schub)
				if stoss == null:
					break
				schub = stoss.get_remainder().slide(stoss.get_normal())
	if wellen:
		for m in monster():
			if is_instance_valid(m) and m.is_inside_tree():
				mache_spur(m, m.global_position.y - 0.1)
	if nass != _im_wasser:
		_im_wasser = nass
		if nass:
			wasser_betreten.emit()
		else:
			wasser_verlassen.emit()
	_letzter_ort = ort


#endregion

#region Einstellungen

func _setze_daten(wert: TerrainDaten) -> void:
	daten = wert
	if _bereit:
		if daten == null:
			daten = TerrainDaten.neu()
		baue_neu()
	update_configuration_warnings()


func _setze_aussehen(wert: TerrainAussehen) -> void:
	if aussehen and aussehen.changed.is_connected(_aktualisiere_aussehen):
		aussehen.changed.disconnect(_aktualisiere_aussehen)
	aussehen = wert
	if aussehen:
		aussehen.changed.connect(_aktualisiere_aussehen)
	_aktualisiere_aussehen()


func _setze_spieler(wert: Node3D) -> void:
	spieler = wert
	set_physics_process(wert != null and not Engine.is_editor_hint())


func _setze_boden_shader(wert: int) -> void:
	boden_shader = wert
	_aktualisiere_aussehen()
	if _material:
		_stelle_ferne_ein()
		if not Engine.is_editor_hint():
			_aufkleber.baue_neu() # Mit der schnellen Fassung sind sie Flaechen statt Decals.
	boden_shader_geaendert.emit()


func _setze_himmelslicht_fest(wert: bool) -> void:
	himmelslicht_fest = wert
	_himmel_stand = 0
	if not wert and _himmel_fest:
		_himmel_fest = false
		_waehle_shader()


func _setze_relief(wert: bool) -> void:
	relief = wert
	_aktualisiere_aussehen()


func _setze_parallax(wert: bool) -> void:
	parallax = wert
	_aktualisiere_aussehen()


func _setze_parallax_weite(wert: float) -> void:
	parallax_weite = wert
	_aktualisiere_aussehen()


func _setze_gras_sichtweite(wert: float) -> void:
	gras_sichtweite = wert
	if _gras_material:
		_gras_material.set_shader_parameter(&"sichtweite", wert)
	if _gras_modelle:
		_gras_modelle.stelle_sichtweite_ein(wert)
	for g in _gras:
		for m: GeometryInstance3D in [g] + g.get_children():
			m.visibility_range_end = wert + raster_groesse * 0.75


func _setze_gras_schatten(wert: bool) -> void:
	gras_schatten = wert
	for g in _gras:
		for m: GeometryInstance3D in [g] + g.get_children():
			m.cast_shadow = _schatten(wert)


func _setze_modell_details(wert: float) -> void:
	modell_details = wert
	_stelle_blenden_ein()


func _setze_weicher_uebergang(wert: float) -> void:
	var umbau := (wert > 0.0) != (weicher_uebergang > 0.0)
	weicher_uebergang = wert
	if umbau and _bereit:
		_baue_alle_objekte()
		_baue_faelle()
	else:
		_stelle_blenden_ein()


func _stelle_blenden_ein() -> void:
	for v: Vorlage in _vorlagen.values():
		v.stelle_blenden_ein(modell_details, weicher_uebergang)
	for m: ShaderMaterial in _fels_blenden.values():
		m.set_shader_parameter(&"blende_details", modell_details)
		m.set_shader_parameter(&"blende_breite", weicher_uebergang)
	for block: Node in _objekte + ([_faelle] if _faelle else []):
		if block:
			for m in block.get_children():
				if m is MeshInstance3D or m is MultiMeshInstance3D:
					m.lod_bias = modell_details
					for stufe in m.get_children():
						_begrenze_stufe(stufe)


## Haengt die LOD-Stufen als Kinder an. Das Original wirft dann nur noch den Schatten.
## Jede Stufe: { von, bis, mesh }. "baue" macht daraus den Node.
func _fuege_stufen_an(original: GeometryInstance3D, stufen: Array, sicht: float, baue: Callable) -> void:
	if weicher_uebergang <= 0.0 or stufen.is_empty() or (stufen.size() == 1 and sicht <= 0.0):
		return
	original.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var umkreis := original.get_aabb().size.length() * 0.5
	for s: Dictionary in stufen:
		var stufe: GeometryInstance3D = baue.call(s)
		stufe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stufe.layers = original.layers
		stufe.lod_bias = 1000.0 # Sie ist schon die richtige Stufe.
		stufe.set_meta(&"stufe", [s.von, s.bis, sicht, umkreis])
		_begrenze_stufe(stufe)
		original.add_child(stufe)


## Godot misst zur Mitte des Blocks, der Shader zu jedem Pixel. Gezeichnet wird deshalb, solange ein Pixel zu sehen sein kann.
func _begrenze_stufe(stufe: GeometryInstance3D) -> void:
	var w: Array = stufe.get_meta(&"stufe")
	stufe.visibility_range_begin = maxf(w[0] * modell_details * (1.0 - weicher_uebergang) - w[3], 0.0)
	var ende := INF
	if w[1] > 0.0:
		ende = w[1] * modell_details
	if w[2] > 0.0:
		ende = minf(ende, w[2])
	stufe.visibility_range_end = ende + w[3] if ende < INF else 0.0


func _setze_raster_groesse(wert: int) -> void:
	# Aus Code kann alles kommen, es gilt die naechste erlaubte Groesse.
	var neu := RASTER[0]
	for r in RASTER:
		if absi(r - wert) < absi(neu - wert):
			neu = r
	if neu == raster_groesse:
		return
	raster_groesse = neu
	if _bereit:
		baue_neu()
	raster_geaendert.emit()


func _setze_huegel_verdecken(wert: bool) -> void:
	huegel_verdecken = wert
	if _bereit:
		_baue_verdecker()


func _baue_verdecker(bereich := Rect2i()) -> void:
	if Engine.is_editor_hint():
		return
	if not huegel_verdecken:
		if _verdecker:
			remove_child(_verdecker)
			_verdecker.queue_free()
			_verdecker = null
		_schalte_culling()
		return
	if _verdecker == null:
		_verdecker = Verdecker.new()
		add_child(_verdecker, false, INTERNAL_MODE_BACK)
	_verdecker.baue(daten, bereich)
	_schalte_culling()


## Godot prueft Verdeckung nur, wenn das Bild es verlangt. Ohne Terrain, das es braucht, gilt wieder die Projekteinstellung.
func _schalte_culling(ohne_mich := false) -> void:
	if not is_inside_tree() or Engine.is_editor_hint():
		return
	var bild := get_viewport()
	bild.use_occlusion_culling = ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false) \
			or get_tree().get_nodes_in_group(&"terrain_welt").any(func(t: TerrainWelt) -> bool: return t.huegel_verdecken and t.get_viewport() == bild and not (ohne_mich and t == self))


func _setze_wasser_sperrt(wert: bool) -> void:
	wasser_sperrt = wert
	if _sperre:
		for form: CollisionShape3D in _sperre.get_children():
			form.set_deferred(&"disabled", not wert)


func _setze_ebene(wert: int) -> void:
	kollision_ebene = wert
	_aktualisiere_ebenen()


func _setze_maske(wert: int) -> void:
	kollision_maske = wert
	_aktualisiere_ebenen()


func _aktualisiere_ebenen() -> void:
	for k: StaticBody3D in find_children("*", "StaticBody3D", true, false):
		if k.owner == null and k.has_meta(&"terrain_welt"):
			k.collision_layer = kollision_ebene
			k.collision_mask = kollision_maske


func _schatten(an: bool) -> GeometryInstance3D.ShadowCastingSetting:
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON if an else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _aktualisiere_aussehen() -> void:
	if _material == null:
		return
	var a := aussehen if aussehen else TerrainAussehen.new()
	if alles_bereit:
		_hang_benutzt = _alle_haenge(a)
	var farben := PackedColorArray()
	var texturen: Array = []
	var groessen := PackedFloat32Array()
	var mit_textur: Array = []
	var randsteine: Array = []
	var lose: Array = []
	var vorhanden: Array = []
	var faktoren := PackedVector3Array()
	_plaetze = PackedInt32Array(Array(a.boeden()).filter(func(i: int) -> bool: return i < TerrainAussehen.FEST or alles_bereit or _eigene_gruppen & (1 << (i / 4 - 2))))
	for platz in TerrainAussehen.FEST + TerrainAussehen.EIGENE_MAX:
		var i := _plaetze[platz] if platz < _plaetze.size() else 0
		var da := platz < _plaetze.size()
		var eigene: Texture2D = a.lies(i, &"textur") if da else null
		var t := eigene if eigene else (BODEN_TEXTUREN[i] if da and i < TerrainAussehen.FEST else null)
		var farbe: Color = a.lies(i, &"farbe") if da else Color.WHITE
		var faktor := Vector3.ONE
		if eigene:
			farbe = _mittlere_farbe(t) if daten.toenung else farbe
		elif t:
			# Die Farbe im Inspektor faerbt die mitgelieferte Textur um.
			var ist := MITTEL[i].srgb_to_linear()
			var soll := farbe.srgb_to_linear()
			faktor = Vector3(soll.r / ist.r, soll.g / ist.g, soll.b / ist.b)
		vorhanden.append(da)
		texturen.append(t)
		mit_textur.append(t != null)
		farben.append(farbe)
		faktoren.append(faktor)
		groessen.append(maxf(a.lies(i, &"groesse"), 0.1) if eigene else (BODEN_KACHELN[i] if t else 1.0))
		randsteine.append(da and a.lies(i, &"randstein"))
		lose.append(da and a.lies(i, &"lose"))
	_material.set_shader_parameter(&"faktoren", faktoren)
	var haenge := _stelle_haenge_ein(a, texturen)
	_stelle_relief_ein(a, haenge)
	var quellen := _plaetze.duplicate()
	while quellen.size() < TerrainAussehen.FEST + TerrainAussehen.EIGENE_MAX:
		quellen.append(-1)
	_material.set_shader_parameter(&"quellen", quellen)
	_waehle_shader()
	_material.set_shader_parameter(&"farben", farben)
	if not _stapelt():
		_material.set_shader_parameter(&"texturen", texturen.slice(0, EINZELN))
	_material.set_shader_parameter(&"mit_textur", mit_textur)
	_material.set_shader_parameter(&"textur_groessen", groessen)
	_material.set_shader_parameter(&"mit_randstein", randsteine)
	var stein := randsteine.map(func(an: bool) -> float: return float(an))
	_material.set_shader_parameter(&"randstein_a", Vector4(stein[1], stein[2], 0.0, stein[4]))
	_material.set_shader_parameter(&"randstein_b", Vector4(stein[5], stein[6], stein[7], 0.0))
	_material.set_shader_parameter(&"lose", lose)
	_material.set_shader_parameter(&"vorhanden", vorhanden)
	# Bei 90 Grad liegt die Grenze unter null, dann erscheint nie Fels.
	_material.set_shader_parameter(&"fels_ab", cos(deg_to_rad(a.fels_ab_winkel)) if a.fels_ab_winkel < 90.0 else -1.0)
	_gras_material.set_shader_parameter(&"farbe", a.hohes_gras)
	for m: ShaderMaterial in [_fels_material] + _fels_blenden.values():
		m.set_shader_parameter(&"farbe", farben[TerrainDaten.Boden.FELS] if haenge[0].art == 0 else haenge[0].farbe)
		m.set_shader_parameter(&"moos", farben[TerrainDaten.Boden.WIESE])
	for material: ShaderMaterial in [_wasser_material, _fall_material]:
		material.set_shader_parameter(&"farbe_flach", a.wasser_flach)
		material.set_shader_parameter(&"farbe_tief", a.wasser_tief)
	_wasser_material.set_shader_parameter(&"farbe_tiefsee", a.wasser_tiefsee)


func _waehle_shader() -> void:
	var plaetze := PLATZZAHLEN[PLATZZAHLEN.find_custom(func(zahl: int) -> bool: return zahl >= _plaetze.size())]
	# Auf dem Tablet haelt jeder neue Shader den Browser an. Darum steckt die Einfaerbung dort von Anfang an mit drin.
	_material.shader = _hole_shader(plaetze, _textur_hang != null or alles_bereit, ist_schnell(), _textur_toenung != null or nur_zeichnen, _himmel_fest, _textur_feuchte != null, nur_zeichnen)


## Ab wo das grobe Gitter zeichnet.
func _fern_ab() -> float:
	return FERN_AB_SCHNELL if ist_schnell() else FERN_AB


func _stelle_ferne_ein() -> void:
	_material.set_shader_parameter(&"grob_von", _fern_ab() * 0.6)
	_material.set_shader_parameter(&"grob_ab", _fern_ab())
	for i in _kacheln.size() / 2:
		_trenne_gitter(i)


## Umgeschaltet wird erst, wenn jeder Punkt des Blocks weit genug weg ist, um schon ganz angeglichen zu sein.
func _trenne_gitter(i: int) -> void:
	var ab := _fern_ab() + _kacheln[i * 2].custom_aabb.size.length() * 0.5
	_kacheln[i * 2].visibility_range_end = ab
	_kacheln[i * 2 + 1].visibility_range_begin = ab


## Misst das Licht des Himmels, sobald er eine Weile gleich geblieben ist. Bewegt er sich, gilt wieder die genaue Rechnung.
func _pruefe_himmel() -> void:
	var umgebung := _hole_umgebung()
	var stand := _himmel_merkmale(umgebung)
	if stand != _himmel_stand:
		# Beim Start gilt er als ruhig. So uebersetzt der Grafikchip gleich den richtigen Shader und haengt nicht kurz danach.
		_himmel_ruhe = 1 if _himmel_stand == 0 else 0
		_himmel_stand = stand
		if _himmel_ruhe == 1 and _miss_himmel(umgebung):
			_himmel_ruhe = 2
			_himmel_fest = true
			_waehle_shader()
			if _vorzeichnen > 0: # Vor dem ersten Bild ist der Himmel noch schwarz. _zeichne_vor() misst gleich noch einmal.
				_material.set_shader_parameter(&"himmel_oben", Vector3.ONE * 0.4)
				_material.set_shader_parameter(&"himmel_seite", Vector3.ONE * 0.4)
		elif _himmel_fest:
			_himmel_fest = false
			_waehle_shader()
	elif not _himmel_fest and _himmel_ruhe < 2:
		_himmel_ruhe += 1
		if _himmel_ruhe == 2 and _miss_himmel(umgebung):
			_himmel_fest = true
			_waehle_shader()


## Zeichnet beim Start zwei Bilder lang alles: was ausserhalb des Blicks liegt, ausgeblendete Raster, ferne LOD-Stufen und
## jede Pflanzensorte. Jedes Material wird beim ersten Zeichnen uebersetzt, das dauert auf Handys bis zu 0,2 s und soll
## beim Laden passieren, nicht beim Umsehen. Die Nodes selbst bleiben unveraendert.
func _zeichne_vor() -> void:
	_vorzeichnen -= 1
	if _vorzeichnen < 2 and _himmel_fest and not _miss_himmel(_hole_umgebung()):
		_himmel_fest = false
		_waehle_shader()
	if _vorzeichnen == 1 or not _hat_grafikgeraet():
		return
	var alles := _vorzeichnen == 2
	if _foliage:
		_foliage.zeige_muster(alles)
	for n: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		var rid := n.get_instance()
		RenderingServer.instance_set_extra_visibility_margin(rid, 16384.0 if alles else n.extra_cull_margin)
		RenderingServer.instance_set_visible(rid, alles or n.is_visible_in_tree())
		if alles:
			RenderingServer.instance_geometry_set_visibility_range(rid, 0.0, 0.0, 0.0, 0.0, RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
		else:
			RenderingServer.instance_geometry_set_visibility_range(rid, n.visibility_range_begin, n.visibility_range_end, n.visibility_range_begin_margin, n.visibility_range_end_margin, n.visibility_range_fade_mode as int)


func _hole_umgebung() -> Environment:
	var kamera := spielkamera()
	if kamera and kamera.environment:
		return kamera.environment
	var welt := get_world_3d()
	return welt.environment if welt.environment else welt.fallback_environment


static func _himmel_merkmale(umgebung: Environment) -> int:
	if umgebung == null:
		return 1
	var werte := [umgebung.get_rid(), umgebung.background_mode, umgebung.background_color, umgebung.background_energy_multiplier,
			umgebung.ambient_light_source, umgebung.ambient_light_color, umgebung.ambient_light_energy, umgebung.ambient_light_sky_contribution]
	var himmel := umgebung.sky.sky_material if umgebung.sky else null
	if himmel:
		for e in himmel.get_property_list():
			if e.usage & PROPERTY_USAGE_STORAGE:
				var wert: Variant = himmel.get(e.name)
				werte.append(wert.get_instance_id() if wert is Object else wert)
	return hash(werte)


## Zeichnet Godot mit Vulkan oder Aehnlichem statt mit OpenGL? Im Browser fehlt schon die Abfrage dafuer. Stuende sie hier
## fest im Code, liesse sich dieses Skript dort gar nicht laden.
static func _hat_grafikgeraet() -> bool:
	return RenderingServer.has_method(&"get_rendering_device") and RenderingServer.call(&"get_rendering_device") != null


## Legt fest, wie hell und in welcher Farbe der Himmel ebenen Boden und senkrechte Waende beleuchtet. Falsch, wenn das nicht geht.
func _miss_himmel(umgebung: Environment) -> bool:
	if umgebung == null or not _hat_grafikgeraet():
		return false
	# Andere Himmel haengen von der Sonne oder der Zeit ab.
	var himmel := umgebung.sky.sky_material if umgebung.sky else null
	if himmel and not (himmel is ProceduralSkyMaterial or himmel is PanoramaSkyMaterial):
		return false
	# Eingebackenes Licht und Spiegelungssonden bringen ihr eigenes Umgebungslicht mit.
	for art: String in ["ReflectionProbe", "LightmapGI"]:
		if get_tree().root.find_children("*", art, true, false):
			return false
	var bild := RenderingServer.environment_bake_panorama(umgebung.get_rid(), true, Vector2i(32, 16))
	if bild == null or bild.is_empty():
		return false
	# Die oberste Zeile blickt senkrecht nach oben, die beiden mittleren zum Horizont.
	var oben := Vector3.ZERO
	var seite := Vector3.ZERO
	for x in 32:
		var o := bild.get_pixel(x, 0)
		oben += Vector3(o.r, o.g, o.b) / 32.0
		for y: int in [7, 8]:
			var s := bild.get_pixel(x, y)
			seite += Vector3(s.r, s.g, s.b) / 64.0
	_material.set_shader_parameter(&"himmel_oben", oben)
	_material.set_shader_parameter(&"himmel_seite", seite)
	return true

#endregion

#region Aufbau

## Baut die gesamte Anzeige aus den Kartendaten neu auf.
func baue_neu() -> void:
	if not daten.ist_gueltig():
		push_error("TerrainWelt: Die Kartendaten sind unvollstaendig.")
		return
	_raeume_auf()
	_vorlagen.clear()
	_fels_blenden.clear()
	_biegbar.clear()
	_gebogen.clear()
	_boxen.clear()
	_stelle_fassung_um()
	_vergiss_alte_linien()
	_ergaenze_halme()
	_nutze_eigene_typen()
	if _material == null:
		_material = ShaderMaterial.new()
		if not alles_bereit: # Dort waere es einer, den niemand braucht.
			_material.shader = _hole_shader(8, false, ist_schnell(), true, false, false, nur_zeichnen)
		# Der Boden fuellt das Bild. Zuletzt gezeichnet, rechnet er nichts aus, was hinter Baeumen und Figuren liegt.
		# Davor kommen Gras und Bewuchs, ebenfalls erst nach den Baeumen.
		_material.render_priority = 2
		_gras_material = ShaderMaterial.new()
		_gras_material.render_priority = 1
		_gras_material.shader = GRAS_SHADER
		_wasser_material = ShaderMaterial.new()
		_wasser_material.shader = WASSER_SHADER
		_fels_material = ShaderMaterial.new()
		_fels_material.shader = FELS_SHADER
		_fall_material = ShaderMaterial.new()
		_fall_material.shader = FALL_SHADER
		_fall_material.render_priority = 1 # Vor der Wasserflaeche dahinter zeichnen.
	_erzeuge_gemeinsames()
	if not _gitter.has(raster_groesse):
		_gitter[raster_groesse] = [_baue_gitter(raster_groesse, ZELLE, true), _baue_gitter(raster_groesse, ZELLE * 2.0)]
	_wasser_material.set_shader_parameter(&"rauschen", _rauschen)
	_fall_material.set_shader_parameter(&"rauschen", _rauschen)
	_fels_material.set_shader_parameter(&"rauschen", _rauschen)
	_material.set_shader_parameter(&"zelle", ZELLE)
	_material.set_shader_parameter(&"grob_von", _fern_ab() * 0.6)
	_material.set_shader_parameter(&"grob_ab", _fern_ab())
	_gras_material.set_shader_parameter(&"sichtweite", gras_sichtweite)
	_material.set_shader_parameter(&"punkte", daten.punkte())
	_material.set_shader_parameter(&"rauschen", _rauschen)
	_aktualisiere_aussehen()

	_textur_h = null
	_lade_texturen(TerrainDaten.Ebene.ALLES)
	for i in _bloecke() * _bloecke():
		var kachel := _kachel_start(i)
		for grob in 2:
			var m := MeshInstance3D.new()
			m.mesh = _gitter[raster_groesse][grob]
			m.material_override = _material
			m.layers |= Aufkleber.EBENE
			m.position = Vector3(kachel.x - daten.groesse * 0.5, 0, kachel.y - daten.groesse * 0.5)
			add_child(m, false, INTERNAL_MODE_BACK)
			_kacheln.append(m)
		var g := MultiMeshInstance3D.new()
		g.material_override = _gras_material
		g.visibility_range_end = gras_sichtweite + raster_groesse * 0.75 # Dort ist es schon weggeschrumpft.
		g.cast_shadow = _schatten(gras_schatten)
		add_child(g, false, INTERNAL_MODE_BACK)
		_gras.append(g)
		_objekte.append(null)
		var w := MeshInstance3D.new()
		w.material_override = _wasser_material
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(w, false, INTERNAL_MODE_BACK)
		_wasser.append(w)

	_faelle = MeshInstance3D.new()
	_faelle.material_override = _fall_material
	_faelle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_faelle, false, INTERNAL_MODE_BACK)

	_koerper = _neuer_koerper()
	_form = CollisionShape3D.new()
	_form.shape = HeightMapShape3D.new()
	# Die Form hat einen festen Punktabstand von einem Meter und wird gleichmaessig skaliert.
	_form.scale = Vector3.ONE * ZELLE
	_koerper.add_child(_form)
	add_child(_koerper, false, INTERNAL_MODE_BACK)
	_foliage = Foliage.new()
	_foliage.terrain = self
	add_child(_foliage, false, INTERNAL_MODE_BACK)
	_gras_modelle = Foliage.new()
	_gras_modelle.terrain = self
	add_child(_gras_modelle, false, INTERNAL_MODE_BACK)
	aktualisiere(daten.alles(), TerrainDaten.Ebene.ALLES)
	_foliage.baue_neu()
	_aufkleber = Aufkleber.new()
	_aufkleber.terrain = self
	add_child(_aufkleber, false, INTERNAL_MODE_BACK)
	_aufkleber.baue_neu()
	_setze_versatz()
	if not Engine.is_editor_hint():
		_sicht = Sicht.new()
		_sicht.terrain = self
		add_child(_sicht, false, INTERNAL_MODE_BACK)
	if not Engine.is_editor_hint() and daten.zonen_typen:
		_spawner = Spawner.new()
		_spawner.terrain = self
		_spawner.name = "Monster"
		add_child(_spawner, false, INTERNAL_MODE_BACK)


## Aeltere Karten: aus dem Laengenfaktor der Ketten echte Meter machen.
func _stelle_fassung_um() -> void:
	if daten.fassung >= TerrainDaten.FASSUNG:
		return
	for nr in daten.typen.size():
		var typ := daten.typen[nr]
		if typ == null or typ.art != TerrainObjektTyp.Art.KETTE:
			continue
		var laenge := laenge_von(typ)
		var liste := daten.objekte[nr].duplicate()
		for i in range(0, liste.size(), TerrainDaten.SCHRITT):
			liste[i + 4] *= laenge
		daten.objekte[nr] = liste
	daten.fassung = TerrainDaten.FASSUNG
	daten.geaendert = true


## Traegt nach, wie viele Halme ein Bueschel hat, wo die Karte es noch nicht wusste. Sonst mischte sich an Kartengrenzen
## eine 0 ein.
func _ergaenze_halme() -> void:
	if daten.gras_form.is_empty() or daten.gras_form.count(0) == 0:
		return
	for i in range(3, daten.gras_form.size(), 4):
		if daten.gras_form[i] == 0:
			daten.gras_form[i] = int(TerrainDaten.GRAS_HALME)


## Bis Version 1.6 gab es auch Sprungkanten. Ihr Boden bleibt, wie er ist, als Linie gibt es sie nicht mehr.
func _vergiss_alte_linien() -> void:
	var bleibt := daten.linien.filter(func(l: TerrainLinie) -> bool: return l != null and l.art in TerrainLinie.Art.values() and (l.art != TerrainLinie.Art.REIHE or l.typ != null))
	if bleibt.size() != daten.linien.size():
		daten.linien.assign(bleibt)
		daten.geaendert = true


## Tauscht mitgelieferte Typen gegen deine angepassten und beobachtet alle auf Aenderungen.
func _nutze_eigene_typen() -> void:
	for nr in daten.typen.size():
		var typ := daten.typen[nr]
		if typ == null:
			continue
		var gueltig := typ.gueltige_fassung()
		if gueltig != typ:
			daten.typen[nr] = gueltig
			daten.geaendert = true
		if Engine.is_editor_hint() and not gueltig.changed.is_connected(_typ_geaendert):
			gueltig.changed.connect(_typ_geaendert)
	for l in daten.linien:
		if l.typ:
			l.typ = l.typ.gueltige_fassung()
	for nr in daten.foliage_typen.size():
		var typ := daten.foliage_typen[nr]
		if typ == null:
			continue
		var gueltig := typ.gueltige_fassung()
		if gueltig != typ:
			daten.foliage_typen[nr] = gueltig
			daten.geaendert = true
		if Engine.is_editor_hint() and not gueltig.changed.is_connected(_foliage_geaendert):
			gueltig.changed.connect(_foliage_geaendert)
	for nr in daten.gras_typen.size():
		var typ := daten.gras_typen[nr]
		if typ == null:
			continue
		var gueltig := typ.gueltige_fassung() as TerrainGrasTyp
		if gueltig != typ:
			daten.gras_typen[nr] = gueltig
			daten.geaendert = true
		if Engine.is_editor_hint() and not gueltig.changed.is_connected(_gras_geaendert):
			gueltig.changed.connect(_gras_geaendert)
	for nr in daten.aufkleber_typen.size():
		var typ := daten.aufkleber_typen[nr]
		if typ == null:
			continue
		var gueltig := typ.gueltige_fassung()
		if gueltig != typ:
			daten.aufkleber_typen[nr] = gueltig
			daten.geaendert = true
		if Engine.is_editor_hint() and not gueltig.changed.is_connected(_aufkleber_geaendert):
			gueltig.changed.connect(_aufkleber_geaendert)


func _typ_geaendert() -> void:
	if is_inside_tree() and not _typen_offen:
		_typen_offen = true
		_baue_alle_objekte.call_deferred()


## Ein Grasmodell sieht anders aus als bisher.
func _gras_geaendert() -> void:
	if not is_inside_tree() or _gras_modelle == null or _gras_offen:
		return
	_gras_offen = true
	(func() -> void:
		_gras_offen = false
		if _gras_modelle:
			_gras_modelle.vergiss_modelle()
			for i in _gras.size():
				_baue_gras(i)).call_deferred()


func _aufkleber_geaendert() -> void:
	if is_inside_tree() and _aufkleber:
		_aufkleber.baue_neu()


func _foliage_geaendert() -> void:
	if is_inside_tree() and _foliage and not _foliage_offen:
		_foliage_offen = true
		(func() -> void:
			_foliage_offen = false
			if _foliage:
				_foliage.baue_neu()).call_deferred()


func _baue_alle_objekte() -> void:
	_typen_offen = false
	_vorlagen.clear()
	_biegbar.clear()
	_gebogen.clear()
	_gesetzt.clear()
	_baue_objekte(range(_objekte.size()))


func _raeume_auf() -> void:
	for liste: Array in [_kacheln, _gras, _objekte, _wasser, [_koerper, _sperre, _faelle, _spawner, _foliage, _gras_modelle, _aufkleber, _sicht, _verdecker]]:
		for knoten: Node in liste:
			if knoten:
				remove_child(knoten)
				knoten.queue_free()
	_kacheln.clear()
	_gras.clear()
	_objekte.clear()
	_gesetzt.clear()
	_wasser.clear()
	_wasser_stand.clear()
	_verwirf_messung()
	_meer_offen = Rect2i()
	_meer_ganz = false
	_meer_bloecke.clear()
	_spawner = null
	_foliage = null
	_gras_modelle = null
	_aufkleber = null
	_sicht = null
	_verdecker = null
	_treffbar.clear()
	_koerper = null
	_sperre = null
	_form = null


func _neuer_koerper() -> StaticBody3D:
	var k := StaticBody3D.new()
	k.set_meta(&"terrain_welt", true)
	k.collision_layer = kollision_ebene
	k.collision_mask = kollision_maske
	return k


func _bloecke() -> int:
	return daten.groesse / raster_groesse


func _kachel_start(i: int) -> Vector2:
	return Vector2(i % _bloecke(), i / _bloecke()) * raster_groesse


## Nummer des Blocks an dieser Stelle, ausserhalb der Karte des naechsten.
func _block_bei(ort: Vector2) -> int:
	var p := Vector2i(((ort + Vector2.ONE * daten.groesse * 0.5) / raster_groesse).floor()).clampi(0, _bloecke() - 1)
	return p.y * _bloecke() + p.x


## Nummer des Blocks, in dem der naechste Wasserfall steht. So bleibt jeder am Stueck.
func _block_am_fall(ort: Vector2) -> int:
	var nah := INF
	var mitte := ort
	for f in _fall_liste:
		var abstand := ort.distance_squared_to(f.mitte)
		if abstand < nah:
			nah = abstand
			mitte = f.mitte
	return _block_bei(mitte)


func _sicht_neu() -> void:
	if _sicht:
		_sicht.neu()


## Nummern der Bloecke, die ein Bereich von Rasterpunkten beruehrt.
func _bloecke_in(bereich: Rect2i, rand := 0) -> PackedInt32Array:
	var aus := PackedInt32Array()
	var je := roundi(raster_groesse / ZELLE)
	var letzte := _bloecke() - 1
	var von := ((bereich.position - Vector2i.ONE * rand) / je).clampi(0, letzte)
	var bis := ((bereich.end - Vector2i.ONE + Vector2i.ONE * rand) / je).clampi(0, letzte)
	# Punkte auf der Grenze gehoeren beiden Nachbarn.
	if (bereich.position.x - rand) % je == 0: von.x = maxi(von.x - 1, 0)
	if (bereich.position.y - rand) % je == 0: von.y = maxi(von.y - 1, 0)
	for z in range(von.y, bis.y + 1):
		for x in range(von.x, bis.x + 1):
			aus.append(z * (letzte + 1) + x)
	return aus


## Waehrend eines Strichs: nur das Noetigste fuer eine fluessige Vorschau.
func vorschau(bereich: Rect2i, ebenen: int) -> void:
	if not bereich.has_area() and not ebenen & (TerrainDaten.Ebene.OBJEKTE | TerrainDaten.Ebene.AUFKLEBER):
		return
	_lade_texturen(ebenen)
	if ebenen & TerrainDaten.Ebene.GEBIETE:
		_zeichne_gebiete(bereich)
	if ebenen & TerrainDaten.Ebene.HOEHE:
		for i in _bloecke_in(bereich):
			_passe_box_an(i, _hoehen_spanne(bereich))
	if ebenen & TerrainDaten.Ebene.GRAS:
		for i in _bloecke_in(bereich):
			_baue_gras(i)
	if ebenen & TerrainDaten.Ebene.WASSER:
		for i in _bloecke_in(bereich):
			_baue_wasser(i)
	if ebenen & TerrainDaten.Ebene.AUFKLEBER:
		_aufkleber.baue_neu()
	if ebenen & TerrainDaten.Ebene.FOLIAGE:
		_foliage.aktualisiere(bereich, true)
	if ebenen & TerrainDaten.Ebene.OBJEKTE:
		_baue_objekte(_bloecke_in(bereich, 2) if bereich.has_area() else range(_objekte.size()))
	_sicht_neu()


## Nach einem Strich: alles, was von diesem Bereich abhaengt.
func aktualisiere(bereich: Rect2i, ebenen: int) -> void:
	_lade_texturen(ebenen)
	var e := TerrainDaten.Ebene
	if Engine.is_editor_hint() and ebenen & (e.OBJEKTE | e.FOLIAGE | e.AUFKLEBER | e.GRAS):
		_nutze_eigene_typen() # Auch ein gerade erst benutzter Typ soll melden, wenn er sich aendert.
	if ebenen & e.GEBIETE and _gebiet_oben >= 0:
		zeige_gebiete(_gebiet_gewaehlt)
	if ebenen & e.HOEHE:
		if not nur_zeichnen:
			_stelle_boden_fest()
		for i in _bloecke_in(bereich):
			var start := Vector2i(_kachel_start(i) / ZELLE)
			_setze_box(i, _hoehen_spanne(Rect2i(start, Vector2i.ONE * (roundi(raster_groesse / ZELLE) + 1))))
		if huegel_verdecken:
			_baue_verdecker(bereich)
	if ebenen & (e.HOEHE | e.GRAS | e.BODEN):
		for i in _bloecke_in(bereich):
			_baue_gras(i)
	if ebenen & (e.HOEHE | e.AUFKLEBER) and _aufkleber:
		_aufkleber.baue_neu()
	if ebenen & (e.HOEHE | e.WASSER | e.BODEN | e.FOLIAGE):
		_foliage.aktualisiere(bereich)
	if ebenen & (e.HOEHE | e.WASSER):
		var bloecke := _bloecke_in(bereich)
		var faelle_davor := _fall_liste
		for i in _suche_faelle():
			if i not in bloecke:
				bloecke.append(i)
		if meer_spaeter and bereich != daten.alles(): # Eine ganze Karte ist neu geladen, da passt vom alten Meer nichts mehr.
			_meer_offen = _meer_offen.merge(bereich) if _meer_offen.has_area() else bereich
			if _meer or daten.wasser_art.count(TerrainDaten.Wasserart.MEER): # Dann aendern die Wellen die Flaechen gleich noch einmal.
				for i in bloecke:
					if i not in _meer_bloecke:
						_meer_bloecke.append(i)
				bloecke.clear()
		else:
			for i in _miss_meer(bereich):
				if i not in bloecke:
					bloecke.append(i)
		for i in bloecke:
			_baue_wasser(i)
		var ort := Rect2(Vector2(bereich.position) * ZELLE - Vector2.ONE * daten.groesse * 0.5, Vector2(bereich.size) * ZELLE)
		if faelle_davor != _fall_liste or _fall_liste.any(func(f: Dictionary) -> bool: return ort.grow(_reichweite(f)).has_point(f.mitte)):
			_baue_faelle()
	if ebenen & (e.HOEHE | e.WASSER) and _braucht_kollision():
		_baue_sperren()
	if ebenen & e.OBJEKTE:
		_baue_objekte(range(_objekte.size()))
	elif ebenen & (e.HOEHE | e.WASSER):
		# Objekte am Rand reichen in den Nachbarblock, und eine Bruecke richtet sich nach ihren Enden, die weit weg sein koennen.
		var spannt := daten.typen.any(func(typ: TerrainObjektTyp) -> bool: return typ != null and typ.spannt)
		_baue_objekte(range(_objekte.size()) if spannt else _bloecke_in(bereich, 8))
	_sicht_neu()


## Waende und die Kollision der Objekte gibt es nur im Spiel.
func _braucht_kollision() -> bool:
	return not Engine.is_editor_hint() and not nur_zeichnen


## Gibt die Hoehen an die Kollision des Bodens weiter.
func _stelle_boden_fest() -> void:
	var form := _form.shape as HeightMapShape3D
	var n := daten.punkte()
	var hoehen := daten.hoehen.duplicate()
	for i in hoehen.size():
		hoehen[i] /= ZELLE
	if form.map_width != n:
		form = HeightMapShape3D.new()
		form.map_width = n
		form.map_depth = n
		form.map_data = hoehen
		_form.shape = form
	else:
		form.map_data = hoehen


## Blendet die Spawn-Zonen farbig ein. Nur fuer den Editor.
func zeige_zonen(an: bool) -> void:
	if _material == null:
		return
	_gebiet_oben = -1
	_gebiet_bild.clear()
	_material.set_shader_parameter(&"zeige_zonen", an)
	if not an:
		_textur_zonen = null
		_material.set_shader_parameter(&"zonenkarte", null)
		return
	var farben := PackedColorArray()
	farben.resize(32)
	for i in mini(daten.zonen_typen.size(), 31):
		if daten.zonen_typen[i]:
			farben[i + 1] = daten.zonen_typen[i].farbe
	_material.set_shader_parameter(&"zonen_farben", farben)
	var n := daten.punkte()
	if daten.zonen:
		_textur_zonen = ImageTexture.create_from_image(_bild(daten.zonen, Image.FORMAT_R8, n))
	else:
		_textur_zonen = null
	_material.set_shader_parameter(&"zonenkarte", _textur_zonen)


## Umrandet im Editor einen Abhang. "umriss" kommt aus terrain_haenge.gd, leer blendet ihn aus.
func zeige_umriss(umriss: PackedByteArray, farbe := Color.WHITE) -> void:
	if _material == null:
		return
	zeige_zonen(false)
	if umriss.is_empty():
		return
	var farben := PackedColorArray()
	farben.resize(32)
	farben[1] = farbe
	_textur_zonen = ImageTexture.create_from_image(_bild(umriss, Image.FORMAT_R8, daten.punkte()))
	_material.set_shader_parameter(&"zonen_farben", farben)
	_material.set_shader_parameter(&"zonenkarte", _textur_zonen)
	_material.set_shader_parameter(&"zeige_zonen", true)


## Blendet die Gebiete farbig ein, das gewaehlte zuoberst. Wo sich zwei ueberlappen, wechseln sich ihre Farben in Streifen ab.
func zeige_gebiete(gewaehlt: TerrainGebiet) -> void:
	if _material == null:
		return
	zeige_zonen(false)
	_gebiet_gewaehlt = gewaehlt
	_gebiet_oben = daten.gebiete_typen.find(gewaehlt) + 1
	var farben := PackedColorArray()
	farben.resize(32)
	for i in daten.gebiete_typen.size():
		if daten.gebiete_typen[i]:
			farben[i + 1] = daten.gebiete_typen[i].farbe
	_material.set_shader_parameter(&"zonen_farben", farben)
	_material.set_shader_parameter(&"zeige_zonen", true)
	_zeichne_gebiete(daten.alles())


func _zeichne_gebiete(bereich: Rect2i) -> void:
	if _gebiet_oben < 0:
		return
	if _gebiet_oben != daten.gebiete_typen.find(_gebiet_gewaehlt) + 1:
		zeige_gebiete(_gebiet_gewaehlt) # Mit dem ersten Abdruck bekommt ein neues Gebiet erst seine Nummer.
		return
	var n := daten.punkte()
	if daten.gebiete.is_empty():
		_textur_zonen = null
		_gebiet_bild.clear()
		_material.set_shader_parameter(&"zonenkarte", null)
		return
	if _gebiet_bild.size() != n * n * 2:
		_gebiet_bild.resize(n * n * 2)
		bereich = daten.alles()
	var oben := 1 << (_gebiet_oben - 1) if _gebiet_oben > 0 else 0
	var gemerkt := { 0: [0, 0] } # Dieselben Bits kommen meist viele Male vor.
	for z in range(bereich.position.y, bereich.end.y):
		for i in range(z * n + bereich.position.x, z * n + bereich.end.x):
			var bits := daten.gebiete[i]
			if not gemerkt.has(bits):
				var nummern := []
				if bits & oben:
					nummern.append(_gebiet_oben)
				for k in range(TerrainDaten.GEBIETE_MAX, 0, -1):
					if bits & (1 << (k - 1)) and k != _gebiet_oben:
						nummern.append(k)
				nummern.append(0)
				gemerkt[bits] = nummern
			var paar: Array = gemerkt[bits]
			_gebiet_bild[i * 2] = paar[0]
			_gebiet_bild[i * 2 + 1] = paar[1] if paar[0] else 0
	var bild := _bild(_gebiet_bild, Image.FORMAT_RG8, n)
	if _textur_zonen and _textur_zonen.get_format() == Image.FORMAT_RG8 and _textur_zonen.get_width() == n:
		_textur_zonen.update(bild)
	else:
		_textur_zonen = ImageTexture.create_from_image(bild)
	_material.set_shader_parameter(&"zonenkarte", _textur_zonen)


func _lade_texturen(ebenen: int) -> void:
	var n := daten.punkte()
	var e := TerrainDaten.Ebene
	if ebenen & e.FARBE or _textur_h == null:
		_lade_toenung(n)
	if ebenen & e.ZONEN and _gebiet_oben < 0 and Engine.is_editor_hint() and _material.get_shader_parameter(&"zeige_zonen"):
		zeige_zonen(true)
	if _textur_h == null:
		_textur_h = ImageTexture.create_from_image(_bild(daten.hoehen.to_byte_array(), Image.FORMAT_RF, n))
		_textur_a = ImageTexture.create_from_image(_bild(daten.boden_a, Image.FORMAT_RGBA8, n))
		_textur_b = ImageTexture.create_from_image(_bild(daten.boden_b, Image.FORMAT_RGBA8, n))
		_material.set_shader_parameter(&"hoehenkarte", _textur_h)
		_material.set_shader_parameter(&"boden_a", _textur_a)
		_material.set_shader_parameter(&"boden_b", _textur_b)
		_textur_c = null
		_textur_mehr = null
		_textur_hang = null
		_lade_eigene_boeden(n)
		_lade_hangarten(n)
		return
	if ebenen & e.HOEHE:
		_textur_h.update(_bild(daten.hoehen.to_byte_array(), Image.FORMAT_RF, n))
	if ebenen & e.BODEN:
		_textur_a.update(_bild(daten.boden_a, Image.FORMAT_RGBA8, n))
		_textur_b.update(_bild(daten.boden_b, Image.FORMAT_RGBA8, n))
		_lade_eigene_boeden(n)
		_lade_hangarten(n)


func _lade_toenung(n: int) -> void:
	var erste := _textur_toenung == null
	if daten.toenung.is_empty():
		_textur_toenung = null
	elif erste or _textur_toenung.get_width() != n:
		_textur_toenung = ImageTexture.create_from_image(_bild(daten.toenung, Image.FORMAT_RGBA8, n))
	else:
		_textur_toenung.update(_bild(daten.toenung, Image.FORMAT_RGBA8, n))
		return
	_material.set_shader_parameter(&"toenung", _textur_toenung)
	if erste and _textur_toenung:
		_aktualisiere_aussehen() # Erst jetzt werden die Durchschnittsfarben eigener Texturen gebraucht.


## Was der Shader zu jedem Wert in daten.hang_art wissen muss. Geladen wird nur, was die Karte braucht.
## Boeden ab EINZELN liegen mit im selben Texturstapel, denn einzeln gebundene Texturen sind knapp. Mit _stapelt() alle.
func _stelle_haenge_ein(a: TerrainAussehen, boeden: Array) -> Array[Dictionary]:
	var da := a.haenge()
	var standard := a.hang_standard if a.hang_standard in da else 0
	var angaben: Array[Dictionary] = []
	var texturen: Array[Texture2D] = []
	for wert in 1 + TerrainAussehen.HANG_FEST + TerrainAussehen.HANG_MAX:
		var art := wert - 1 if wert > 0 and wert - 1 in da else standard
		var e := { art = art, lage = -1, farbe = a.fels, kachel = 1.0, textur = null }
		if art >= TerrainAussehen.HANG_FEST:
			var typ := a.eigener(TerrainAussehen.HANG + art - TerrainAussehen.HANG_FEST)
			e.textur = typ.textur
			e.kachel = maxf(typ.groesse, 0.1)
			e.farbe = _mittlere_farbe(typ.textur) if typ.textur and daten.toenung else typ.farbe
			e.lage = -2 # Ohne Textur zaehlt nur die Farbe.
		elif art > 0:
			var mit := TerrainAussehen.HANGARTEN[art]
			var ersatz: Texture2D = a.lies(TerrainAussehen.HANG_ERSATZ + art, &"textur")
			e.kachel = mit.kachel
			e.farbe = mit.farbe
			if ersatz:
				e.textur = ersatz
				e.kachel = maxf(a.lies(TerrainAussehen.HANG_ERSATZ + art, &"groesse"), 0.1)
				e.farbe = _mittlere_farbe(ersatz)
			elif wert == 0 or wert in _hang_benutzt:
				e.textur = load("res://addons/terrain_editor/boeden/hang_%s.res" % mit.datei)
		if e.textur and (wert == 0 or wert in _hang_benutzt):
			if not texturen.has(e.textur):
				texturen.append(e.textur)
			e.lage = texturen.find(e.textur)
		angaben.append(e)
	var boden_lagen := PackedInt32Array()
	for i in boeden.size():
		var t: Texture2D = boeden[i] if i >= EINZELN or _stapelt() else null
		if t and not texturen.has(t):
			texturen.append(t)
		boden_lagen.append(texturen.find(t) if t else -1)
	_material.set_shader_parameter(&"boden_lagen", boden_lagen)
	_material.set_shader_parameter(&"hang_lagen", PackedInt32Array(angaben.map(func(e: Dictionary) -> int: return e.lage)))
	_material.set_shader_parameter(&"hang_farben", PackedColorArray(angaben.map(func(e: Dictionary) -> Color: return e.farbe)))
	_material.set_shader_parameter(&"hang_kacheln", PackedFloat32Array(angaben.map(func(e: Dictionary) -> float: return e.kachel)))
	_material.set_shader_parameter(&"hangtexturen", _hole_hangtexturen(texturen))
	return angaben


## Der Compatibility-Renderer laeuft auch dort, wo ein Shader nur 16 Texturen lesen darf, etwa im Browser und auf dem iPad.
## Dann kommen alle Bodentexturen in einen Stapel, der nur einen dieser Plaetze braucht. Die schnelle Fassung liest sie immer so.
func _stapelt() -> bool:
	return ist_schnell() or _wenig_texturen()


static func _wenig_texturen() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## Zeichnet gerade die schnelle Fassung des Boden-Shaders?
func ist_schnell() -> bool:
	return boden_shader == 2 or boden_shader == 0 and OS.has_feature("mobile")


## Der Boden-Shader mit so vielen Plaetzen und nur dem, was die Karte braucht. Ungenutzte Plaetze kosten sonst spuerbar
## Zeit: Mit allen 24 dauert der Boden fast dreimal so lang wie mit 8.
## "anzeigen" laesst auch der schnellen Fassung Pinselkreis und Hoehenlinien, im Editor hat sie die immer.
static func _hole_shader(plaetze: int, hangkarte: bool, schnell := false, toenung := true, himmel_fest := false, meer := false, anzeigen := false) -> Shader:
	anzeigen = anzeigen or not schnell or Engine.is_editor_hint()
	meer = meer and not schnell and not _wenig_texturen()
	var schluessel := [plaetze, hangkarte, schnell, toenung or not schnell, himmel_fest and schnell, meer, anzeigen]
	if not _boden_shader.has(schluessel):
		var s := Shader.new()
		s.code = SHADER.code.replace("#define PLAETZE 24", "#define PLAETZE %d" % plaetze).replace("#define HANGKARTE 1", "#define HANGKARTE %d" % int(hangkarte)).replace("#define STAPEL 0", "#define STAPEL %d" % int(schnell or _wenig_texturen())).replace("#define SCHNELL 0", "#define SCHNELL %d" % int(schnell)).replace("#define ANZEIGEN 1", "#define ANZEIGEN %d" % int(anzeigen)).replace("#define MEER 0", "#define MEER %d" % int(meer))
		if schnell:
			s.code = s.code.replace("#define TOENUNG 1", "#define TOENUNG %d" % int(toenung)).replace("#define LICHTFEST 0", "#define LICHTFEST %d" % int(himmel_fest))
		_boden_shader[schluessel] = s
	return _boden_shader[schluessel]


static var _fertige_bilder := {} ## Textur -> Bild fuer den Stapel, nur bis er gebaut ist.

## Bringt eine Bodentextur auf das Format des Stapels. Die App tut das vorher Bild fuer Bild, um den Fortschritt zu zeigen.
static func bereite_bild_vor(t: Texture2D) -> void:
	const KANTE := 1024
	if _fertige_bilder.has(t):
		return
	var bild: Image = t.get_image().duplicate() if t.get_image() else null
	if bild == null or (bild.is_compressed() and bild.decompress() != OK):
		bild = Image.create_empty(KANTE, KANTE, false, Image.FORMAT_RGBA8)
		bild.fill(Color(0.5, 0.5, 0.5))
	bild.clear_mipmaps()
	bild.convert(Image.FORMAT_RGBA8)
	if bild.get_size() != Vector2i(KANTE, KANTE):
		bild.resize(KANTE, KANTE, Image.INTERPOLATE_CUBIC)
	bild.generate_mipmaps()
	_fertige_bilder[t] = bild


## Alle Texturen, die mit alles_bereit im Stapel liegen.
static func alle_bodentexturen(a: TerrainAussehen) -> Array[Texture2D]:
	var aus: Array[Texture2D] = []
	for i in a.boeden():
		aus.append(a.lies(i, &"textur") if a.lies(i, &"textur") or i >= TerrainAussehen.FEST else BODEN_TEXTUREN[i])
	for art in a.haenge():
		if art >= TerrainAussehen.HANG_FEST:
			aus.append(a.lies(TerrainAussehen.HANG + art - TerrainAussehen.HANG_FEST, &"textur"))
		elif art > 0:
			var ersatz: Texture2D = a.lies(TerrainAussehen.HANG_ERSATZ + art, &"textur")
			aus.append(ersatz if ersatz else load("res://addons/terrain_editor/boeden/hang_%s.res" % TerrainAussehen.HANGARTEN[art].datei))
	return aus.filter(func(t: Texture2D) -> bool: return t != null)


## Ist dieser Stapel schon gebaut?
static func hat_stapel_mit(t: Texture2D) -> bool:
	return _hang_ebenen.keys().any(func(liste: Array) -> bool: return liste.has(t))


## Das Relief einer eigenen Textur, gepackt wie im Aussehen. So rechnet es der Computer aus und nicht das Tablet.
static func packe_relief(a: TerrainAussehen, nr: int) -> PackedByteArray:
	if a.reliefdaten.has(nr):
		return a.reliefdaten[nr][1]
	if a.lies(nr, &"textur") == null or a.lies(nr, &"relief") <= 0.0:
		return PackedByteArray()
	var bild := Relief.aus_bildern(a.lies(nr, &"textur"), a.lies(nr, &"normalbild"), a.lies(nr, &"hoehenbild"))
	return _packe_relief(bild) if bild else PackedByteArray()


static func _packe_relief(bild: Image) -> PackedByteArray:
	var klein := bild.duplicate() as Image
	klein.clear_mipmaps()
	klein.convert(Image.FORMAT_RGB8)
	return klein.save_webp_to_buffer(true, 0.93)


static func _hole_hangtexturen(texturen: Array[Texture2D]) -> Texture2DArray:
	if texturen.is_empty():
		return null
	if _hang_ebenen.has(texturen):
		return _hang_ebenen[texturen]
	if _hang_ebenen.size() > 3: # Beim Ausprobieren im Editor nicht endlos sammeln.
		_hang_ebenen.clear()
	var bilder: Array[Image] = []
	for t in texturen:
		bereite_bild_vor(t)
		bilder.append(_fertige_bilder[t])
	_fertige_bilder.clear() # Von hier an liegen sie im Grafikspeicher.
	var ebenen := Texture2DArray.new()
	if ebenen.create_from_images(bilder) != OK:
		return null
	_hang_ebenen[texturen.duplicate()] = ebenen
	return ebenen


## Stellt die Reliefkarten zusammen: erst die acht mitgelieferten, dahinter die eigener Texturen und der Abhaenge.
func _stelle_relief_ein(a: TerrainAussehen, haenge: Array[Dictionary]) -> void:
	var lagen := PackedInt32Array()
	var tiefen := PackedFloat32Array()
	var eigene := []
	for platz in TerrainAussehen.FEST + TerrainAussehen.EIGENE_MAX:
		var i := _plaetze[platz] if platz < _plaetze.size() else 0
		var da := platz < _plaetze.size()
		var textur: Texture2D = a.lies(i, &"textur") if da else null
		var staerke: float = a.lies(i, &"relief") if da and relief else 0.0
		if staerke <= 0.0 or (i >= TerrainAussehen.FEST and textur == null):
			lagen.append(-1)
			tiefen.append(0.0)
		elif textur:
			lagen.append(TerrainAussehen.FEST + eigene.size())
			tiefen.append(EIGENE_TIEFE * staerke)
			eigene.append([i, textur, a.lies(i, &"normalbild"), a.lies(i, &"hoehenbild")])
		else:
			lagen.append(i)
			tiefen.append(BODEN_TIEFEN[i] * staerke)
	var hang_lagen := PackedInt32Array()
	var hang_tiefen := PackedFloat32Array()
	var hang_staerken := PackedFloat32Array()
	for e in haenge:
		var lage := -1
		var tiefe := 0.0
		var staerke := 0.0
		if e.art == 0: # Wie der Boden "Fels".
			lage = lagen[TerrainDaten.Boden.FELS]
			tiefe = tiefen[TerrainDaten.Boden.FELS]
			staerke = a.lies(TerrainDaten.Boden.FELS, &"relief") if lage >= 0 else 0.0
		elif relief and e.lage >= 0:
			var nr: int = e.art - TerrainAussehen.HANG_FEST
			var eintrag: Array = ["hang", e.art]
			staerke = 1.0
			tiefe = EIGENE_TIEFE
			var platz: int = TerrainAussehen.HANG + nr if nr >= 0 else TerrainAussehen.HANG_ERSATZ + e.art
			staerke = a.lies(platz, &"relief")
			if a.lies(platz, &"textur"):
				eintrag = [platz, a.lies(platz, &"textur"), a.lies(platz, &"normalbild"), a.lies(platz, &"hoehenbild")]
			else:
				tiefe = TerrainAussehen.HANGARTEN[e.art].tiefe
			tiefe *= staerke
			if staerke > 0.0:
				if not eigene.has(eintrag):
					eigene.append(eintrag)
				lage = TerrainAussehen.FEST + eigene.find(eintrag)
		hang_lagen.append(lage)
		hang_tiefen.append(tiefe)
		hang_staerken.append(staerke)
	_material.set_shader_parameter(&"hang_relief_lagen", hang_lagen)
	_material.set_shader_parameter(&"hang_relief_tiefen", hang_tiefen)
	_material.set_shader_parameter(&"hang_relief_staerken", hang_staerken)
	if merke_relief: # Reliefs entfernter Texturen nicht weiter mitspeichern.
		for boden: int in a.reliefdaten.keys():
			if (boden >= TerrainAussehen.FEST and a.eigener(boden) == null) or a.lies(boden, &"textur") == null:
				a.reliefdaten.erase(boden)
				a.geaendert = true
	var staerken := PackedFloat32Array()
	for i in lagen.size():
		staerken.append(tiefen[i] / (EIGENE_TIEFE if lagen[i] >= TerrainAussehen.FEST else BODEN_TIEFEN[mini(i, 7)]) if lagen[i] >= 0 else 0.0)
	_material.set_shader_parameter(&"relief_lagen", lagen)
	_material.set_shader_parameter(&"relief_tiefen", tiefen)
	_material.set_shader_parameter(&"relief_staerken", staerken)
	_material.set_shader_parameter(&"parallax_weite", parallax_weite if parallax and relief else 0.0)
	_material.set_shader_parameter(&"relief", _hole_relief(eigene, a) if relief else null)


static func _hole_relief(eigene: Array, a: TerrainAussehen) -> Texture2DArray:
	if _relief_ebenen.has(eigene):
		return _relief_ebenen[eigene]
	if _relief_ebenen.size() > 6: # Beim Ausprobieren im Editor nicht endlos sammeln.
		_relief_ebenen.clear()
	var karte: Relief = load("res://addons/terrain_editor/boeden/relief.res")
	var bilder: Array[Image] = []
	for i in TerrainAussehen.FEST:
		bilder.append(karte.lies(i))
	for bild: Array in eigene:
		var fertig := (load("res://addons/terrain_editor/boeden/hang_relief.res") as Relief).lies(bild[1]) if bild[0] is String else _relief_von(bild, a)
		if fertig == null:
			fertig = Image.create_empty(Relief.N, Relief.N, true, Image.FORMAT_RGBA8)
			fertig.fill(Color(0.5, 0.5, 1.0))
		bilder.append(fertig)
	var ebenen := Texture2DArray.new()
	if ebenen.create_from_images(bilder) != OK:
		return null
	_relief_ebenen[eigene.duplicate(true)] = ebenen
	return ebenen


## Nimmt das gespeicherte Relief einer eigenen Textur oder berechnet es. Der Editor merkt es sich im Aussehen.
static func _relief_von(bild: Array, a: TerrainAussehen) -> Image:
	var kennung := ""
	for k in range(1, 4):
		kennung += (bild[k].resource_path if bild[k] else "") + "|"
	var da: Array = a.reliefdaten.get(bild[0], ["", PackedByteArray()])
	if kennung.length() > 3 and da[0] == kennung:
		var fertig := Relief.aus_bytes(da[1])
		if fertig:
			return fertig
	var neu := Relief.aus_bildern(bild[1], bild[2], bild[3])
	if neu and merke_relief and kennung.length() > 3:
		a.reliefdaten[bild[0]] = [kennung, _packe_relief(neu)]
		a.geaendert = true
	return neu


## Mittlere Farbe einer Textur. Die Toenung vergleicht damit, wo das Muster heller oder dunkler ist.
static func _mittlere_farbe(textur: Texture2D) -> Color:
	if not _mittelwerte.has(textur):
		var bild: Image = textur.get_image().duplicate() if textur.get_image() else null
		if bild and (not bild.is_compressed() or bild.decompress() == OK):
			bild.clear_mipmaps()
			bild.convert(Image.FORMAT_RGBA8)
			bild.resize(8, 8, Image.INTERPOLATE_BILINEAR)
			var summe := Color(0, 0, 0)
			for i in 64:
				summe += bild.get_pixel(i % 8, i / 8) / 64.0
			_mittelwerte[textur] = Color(summe, 1.0)
		else:
			_mittelwerte[textur] = Color(0.5, 0.5, 0.5)
	return _mittelwerte[textur]


## Die Zusatztexturen gibt es nur, wenn eigene Boeden gemalt sind.
func _lade_eigene_boeden(n: int) -> void:
	_lade_weitere_boeden(n)
	var gruppen := 0
	for k in 4:
		var feld: PackedByteArray = [daten.boden_c, daten.boden_d, daten.boden_e, daten.boden_f][k]
		if feld and feld.count(0) < feld.size():
			gruppen |= 1 << k
	if gruppen != _eigene_gruppen:
		_eigene_gruppen = gruppen
		if not alles_bereit:
			_aktualisiere_aussehen() # Texturen und Shader fuer die jetzt gemalten Boeden.
	if daten.boden_c.is_empty():
		_textur_c = null
		_textur_d = null
	elif _textur_c == null:
		_textur_c = ImageTexture.create_from_image(_bild(daten.boden_c, Image.FORMAT_RGBA8, n))
		_textur_d = ImageTexture.create_from_image(_bild(daten.boden_d, Image.FORMAT_RGBA8, n))
	else:
		_textur_c.update(_bild(daten.boden_c, Image.FORMAT_RGBA8, n))
		_textur_d.update(_bild(daten.boden_d, Image.FORMAT_RGBA8, n))
		return
	_material.set_shader_parameter(&"boden_c", _textur_c)
	_material.set_shader_parameter(&"boden_d", _textur_d)


func _lade_weitere_boeden(n: int) -> void:
	var gab_es := _textur_mehr != null
	if daten.boden_e.is_empty():
		_textur_mehr = null
	else:
		var bilder: Array[Image] = [_bild(daten.boden_e, Image.FORMAT_RGBA8, n), _bild(daten.boden_f, Image.FORMAT_RGBA8, n)]
		if gab_es and _textur_mehr.get_width() == n:
			for i in 2:
				_textur_mehr.update_layer(bilder[i], i)
			return
		_textur_mehr = Texture2DArray.new()
		_textur_mehr.create_from_images(bilder)
	_material.set_shader_parameter(&"boden_mehr", _textur_mehr)
	_material.set_shader_parameter(&"mit_boden_mehr", _textur_mehr != null)


static func _alle_haenge(a: TerrainAussehen) -> PackedByteArray:
	return PackedByteArray(Array(a.haenge()).map(func(art: int) -> int: return art + 1))


func _lade_hangarten(n: int) -> void:
	var benutzt := PackedByteArray()
	for wert in range(1, 1 + TerrainAussehen.HANG_FEST + TerrainAussehen.HANG_MAX) if daten.hang_art else []:
		if daten.hang_art.has(wert):
			benutzt.append(wert)
	if alles_bereit:
		benutzt = _alle_haenge(aussehen if aussehen else TerrainAussehen.new())
	var bedeckt := daten.hang_deckung.count(0) < daten.hang_deckung.size()
	var ohne := _textur_hang == null
	if benutzt.is_empty() and not bedeckt and not alles_bereit:
		_textur_hang = null
	else:
		var leer := PackedByteArray()
		leer.resize(n * n)
		var bild := _verschraenke(daten.hang_art if daten.hang_art else leer, daten.hang_deckung if bedeckt else leer, n)
		if _textur_hang and _textur_hang.get_width() == n:
			_textur_hang.update(bild)
		else:
			_textur_hang = ImageTexture.create_from_image(bild)
	_material.set_shader_parameter(&"hangkarte", _textur_hang)
	if benutzt != _hang_benutzt or ohne != (_textur_hang == null):
		_hang_benutzt = benutzt
		_aktualisiere_aussehen() # Laedt neu benutzte Texturen nach und laesst andere wieder los.


## Zwei Felder als Rot und Gruen eines Bildes. Gedreht wird, weil Image das viel schneller kann als eine Schleife hier.
func _verschraenke(rot: PackedByteArray, gruen: PackedByteArray, n: int) -> Image:
	var streifen := Image.create_from_data(n * n, 2, false, Image.FORMAT_R8, gruen + rot)
	streifen.rotate_90(CLOCKWISE)
	return _bild(streifen.get_data(), Image.FORMAT_RG8, n)


func _bild(bytes: PackedByteArray, format: Image.Format, n: int) -> Image:
	return Image.create_from_data(n, n, false, format, bytes)


func _hoehen_spanne(r: Rect2i) -> Vector2:
	var n := daten.punkte()
	var h := daten.hoehen
	var tief := INF
	var hoch := -INF
	for z in range(r.position.y, r.end.y):
		for i in range(z * n + r.position.x, z * n + r.end.x):
			var w := h[i]
			if w < tief: tief = w
			if w > hoch: hoch = w
	return Vector2(tief, hoch)


func _setze_box(i: int, spanne: Vector2) -> void:
	var box := AABB(Vector3(0, spanne.x - SCHUERZE, 0), Vector3(raster_groesse, spanne.y - spanne.x + SCHUERZE + 0.1, raster_groesse))
	_kacheln[i * 2].custom_aabb = box
	_kacheln[i * 2 + 1].custom_aabb = box
	_trenne_gitter(i)


func _passe_box_an(i: int, spanne: Vector2) -> void:
	var box := _kacheln[i * 2].custom_aabb
	_setze_box(i, Vector2(minf(spanne.x, box.position.y + SCHUERZE), maxf(spanne.y, box.end.y - 0.1)))

#endregion

#region Hohes Gras

func _baue_gras(block: int) -> void:
	var b := daten.boden_b
	var h := daten.hoehen
	var wasser := daten.wasser
	var n := daten.punkte()
	var je := roundi(raster_groesse / ZELLE)
	var start := Vector2i(_kachel_start(block) / ZELLE)
	var halb := daten.groesse * 0.5
	var form := daten.gras_form
	var puffer := PackedFloat32Array()
	var ende := 0
	var je_punkt := TerrainDaten.GRAS_BUESCHEL * ZELLE * ZELLE
	var halme := int(TerrainDaten.GRAS_HALME)
	var hoch := 1.0 # Hoehe und Breite im Vergleich zum ueblichen Bueschel.
	var breit := 1.0
	var arten := daten.gras_art
	var modelle := {} ## Nummer -> { hoch, zahl, puffer }, siehe _hole_grasmodell().
	for z in range(start.y, start.y + je):
		for x in range(start.x, start.x + je):
			var i := z * n + x
			if b[i * 4 + 3] < 128 or (wasser and wasser[i] > h[i]):
				continue
			var hier := h[i]
			var rechts := h[i + 1] - hier
			var unten := h[i + n] - hier
			if absf(rechts) > 0.5 or absf(unten) > 0.5:
				continue # An Steilhaengen waechst nichts.
			if form:
				je_punkt = form[i * 4] / TerrainDaten.GRAS_STUFEN.x * ZELLE * ZELLE
				hoch = form[i * 4 + 1] / TerrainDaten.GRAS_STUFEN.y / TerrainDaten.GRAS_HOEHE
				breit = form[i * 4 + 2] / TerrainDaten.GRAS_STUFEN.z / TerrainDaten.GRAS_BREITE
				halme = maxi(form[i * 4 + 3], 1)
			# Fester Zufall je Punkt, damit das Gras beim Malen nicht springt.
			var zufall := hash(i)
			if arten and arten[i]:
				if not modelle.has(arten[i]):
					modelle[arten[i]] = _hole_grasmodell(daten.gras_typ_an(i))
				var modell: Dictionary = modelle[arten[i]]
				if modell.zahl:
					# Hoehe in Metern durch die des Modells, die Breite waechst mit und laesst sich eigens strecken.
					var skala: float = hoch * TerrainDaten.GRAS_HOEHE / modell.hoch
					_setze_grasmodelle(modell, zufall, je_punkt, Vector2(x * ZELLE - halb, z * ZELLE - halb), Vector3(hier, rechts, unten), skala, skala * breit * TerrainDaten.GRAS_BREITE / 10.0)
				continue
			var weite := 0.6 if je_punkt <= 1.0 else 1.0
			for k in int(je_punkt + ((zufall >> 24) & 0xff) / 256.0):
				if k:
					zufall = hash(zufall + k)
				var u := (zufall & 0xff) / 255.0
				var v := ((zufall >> 8) & 0xff) / 255.0
				var w := ((zufall >> 16) & 0xff) / 255.0
				var fx := u * weite
				var fz := v * weite
				# Das Modell hat HALME_JE_MODELL Halme. Fuer mehr stehen mehrere gedreht ineinander, was beim letzten zu viel ist,
				# laesst der Shader weg.
				var rest := halme
				while rest > 0:
					var c := cos(w * TAU) * (0.9 + u * 0.3)
					var s := sin(w * TAU) * (0.9 + u * 0.3)
					if ende == puffer.size():
						puffer.resize(maxi(ende * 2, 4096)) # Neues ist ueberall 0.
					puffer[ende] = c
					puffer[ende + 2] = s
					puffer[ende + 3] = x * ZELLE - halb + fx * ZELLE
					puffer[ende + 5] = (0.85 + v * 0.35) * hoch
					puffer[ende + 7] = hier + rechts * fx + unten * fz - 0.03
					puffer[ende + 8] = -s
					puffer[ende + 10] = c
					puffer[ende + 11] = z * ZELLE - halb + fz * ZELLE
					puffer[ende + 12] = breit
					puffer[ende + 13] = mini(rest, HALME_JE_MODELL)
					ende += 16
					rest -= HALME_JE_MODELL
					# Das naechste steht gedreht und ein Stueck enger oder weiter, damit sich keine Halme decken.
					w = fposmod(w + 0.382, 1.0)
					u = fposmod(u + 0.618, 1.0)
					v = fposmod(v + 0.414, 1.0)
	puffer.resize(ende)
	var g := _gras[block]
	for kind in g.get_children():
		g.remove_child(kind)
		kind.queue_free()
	for modell: Dictionary in modelle.values():
		_zeige_grasmodelle(g, modell)
	if puffer.is_empty():
		g.multimesh = null
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true # Rot ist die Breite der Halme, Gruen ihre Zahl.
	mm.mesh = _gras_mesh
	mm.instance_count = puffer.size() / 16
	mm.buffer = puffer
	g.multimesh = mm


func _hole_grasmodell(typ: TerrainGrasTyp) -> Dictionary:
	var varianten := _gras_modelle._hole_varianten(typ) if typ and not typ.ist_leer() else []
	var puffer: Array[PackedFloat32Array] = []
	for k in int(varianten[-1].art) + 1 if varianten else 0:
		puffer.append(PackedFloat32Array())
	return { hoch = typ.eigene_hoehe() if typ else 1.0, zahl = puffer.size(), puffer = puffer, varianten = varianten }


## Setzt die Modelle rund um einen Rasterpunkt. "boden" ist die Hoehe hier und der Unterschied zum naechsten Punkt.
func _setze_grasmodelle(modell: Dictionary, zufall: int, zahl: float, ort: Vector2, boden: Vector3, hoch: float, breit: float) -> void:
	var weite := 0.6 if zahl <= 1.0 else 1.0
	for k in int(zahl + ((zufall >> 24) & 0xff) / 256.0):
		if k:
			zufall = hash(zufall + k)
		var u := (zufall & 0xff) / 255.0 * weite
		var v := ((zufall >> 8) & 0xff) / 255.0 * weite
		var w := ((zufall >> 16) & 0xff) / 255.0 * TAU
		var gross := 0.85 + (zufall & 0x1f) / 31.0 * 0.3
		var c := cos(w) * breit * gross
		var s := sin(w) * breit * gross
		modell.puffer[(zufall >> 5) % modell.zahl].append_array(PackedFloat32Array([c, 0.0, s, ort.x + u * ZELLE, 0.0, hoch * gross, 0.0, boden.x + boden.y * u + boden.z * v - 0.02, -s, 0.0, c, ort.y + v * ZELLE]))


func _zeige_grasmodelle(g: MultiMeshInstance3D, modell: Dictionary) -> void:
	for v: Dictionary in modell.varianten:
		var werte: PackedFloat32Array = modell.puffer[v.art]
		if werte.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = v.mesh
		mm.instance_count = werte.size() / 12
		mm.buffer = werte
		if v.lage != Transform3D.IDENTITY:
			for i in mm.instance_count:
				mm.set_instance_transform(i, mm.get_instance_transform(i) * v.lage)
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		m.visibility_range_end = g.visibility_range_end
		m.cast_shadow = g.cast_shadow
		g.add_child(m)

#endregion

#region Wasser

## "ganz": Eine Karte daneben hat Bescheid gesagt. Dann darf es nicht wieder zurueckgehen, sonst hoert es nie auf.
func _merke_meer_bloecke(bereich: Rect2i, ganz: bool, gibt_es: bool) -> void:
	if not gibt_es:
		return
	for i in _bloecke_in(bereich) if ganz else _bloecke_am_meer(bereich):
		if i not in _meer_bloecke:
			_meer_bloecke.append(i)


## Wartet eine laufende Messung ab, ihr Ergebnis zaehlt nicht mehr.
func _verwirf_messung() -> void:
	if _meer_lauf and _meer_lauf.nr >= 0:
		WorkerThreadPool.wait_for_task_completion(_meer_lauf.nr)
	_meer_lauf = {}


## Misst nach einer Aenderung das Meer neu, wenn es sie etwas angeht. Liefert die Bloecke, deren Wasserflaeche danach nicht
## mehr stimmt: Eine neue Uferlinie veraendert die Wellen auch weiter draussen.
func _miss_meer(bereich: Rect2i) -> PackedInt32Array:
	if _meer and not _meer.betrifft(daten, bereich.grow(1).intersection(daten.alles())):
		return PackedInt32Array()
	return _bloecke_am_meer(bereich) if _pruefe_meer() else PackedInt32Array()


## Die Bloecke, deren Wellen sich mit diesem Bereich geaendert haben. Sagt auch den Karten daneben Bescheid.
func _bloecke_am_meer(bereich: Rect2i) -> PackedInt32Array:
	var rand := roundi(Meer.WEIT / ZELLE) + 2
	# Beim Malen am Rand sollen auch die Wellen nebenan stimmen. Weiter innen aendert sich dort nichts.
	if (Engine.is_editor_hint() or nur_zeichnen) and not daten.alles().encloses(bereich.grow(rand)):
		for t in _meer_nebenan:
			if is_instance_valid(t) and t._bereit and t._meer:
				if t.meer_spaeter:
					t._meer_ganz = true
				else:
					t._baue_meer_neu()
	return _bloecke_in(bereich, rand)


## Holt einen Teil dessen nach, was meer_spaeter aufgeschoben hat, hoechstens ein paar Millisekunden je Aufruf. Falsch, wenn
## nichts mehr offen ist.
func hole_meer_nach() -> bool:
	if _meer_lauf:
		if _meer_lauf.nr >= 0:
			if not WorkerThreadPool.is_task_completed(_meer_lauf.nr):
				return true
			WorkerThreadPool.wait_for_task_completion(_meer_lauf.nr)
		else:
			var bis := Time.get_ticks_usec() + 4000
			while _meer_lauf.messung.weiter():
				if Time.get_ticks_usec() > bis:
					return true
		var lauf := _meer_lauf
		_meer_lauf = {}
		_merke_meer_bloecke(lauf.bereich, lauf.ganz, _uebernimm_meer(lauf.messung))
		return true
	if _meer_offen.has_area() or _meer_ganz:
		var bereich := daten.alles() if _meer_ganz else _meer_offen
		var ganz := _meer_ganz
		var noetig := ganz or _meer == null or _meer.betrifft(daten, bereich.grow(1).intersection(daten.alles()))
		_meer_offen = Rect2i()
		_meer_ganz = false
		if noetig:
			# Gerechnet wird mit Kopien, denn bis das fertig ist, kann schon der naechste Strich beginnen.
			var messung := _bereite_messung_vor(true)
			if messung == null:
				_merke_meer_bloecke(bereich, ganz, _uebernimm_meer(null))
				return not _meer_bloecke.is_empty()
			_meer_lauf = { messung = messung, bereich = bereich, ganz = ganz, nr = -1 }
			if meer_im_hintergrund and not messung._quelle.nebenan.is_valid(): # Karten daneben fragen geht nur hier.
				_meer_lauf.nr = WorkerThreadPool.add_task(func() -> void:
					while messung.weiter():
						pass)
			return true
		return not _meer_bloecke.is_empty()
	var ende := Time.get_ticks_usec() + 4000
	while _meer_bloecke and Time.get_ticks_usec() < ende:
		_baue_wasser(_meer_bloecke[-1])
		_meer_bloecke.resize(_meer_bloecke.size() - 1)
	return not _meer_bloecke.is_empty()


## Misst das Meer neu. Liefert, ob es eines gibt oder gab.
func _pruefe_meer() -> bool:
	_verwirf_messung() # Sonst kaeme spaeter ein aelterer Stand nach.
	var messung := _bereite_messung_vor()
	while messung and messung.weiter():
		pass
	return _uebernimm_meer(messung)


## Beginnt eine Messung, null ohne Meer. Mit "kopie" darf sich die Karte aendern, bevor sie fertig ist.
func _bereite_messung_vor(kopie := false) -> RefCounted:
	_meer_nebenan = _karten_nebenan() if daten.wasser_art.count(TerrainDaten.Wasserart.MEER) else ([] as Array[TerrainWelt])
	var nachbarn: Array[Dictionary] = []
	for t in _meer_nebenan:
		var ab := global_transform.affine_inverse() * t.global_position + Vector3.ONE * (daten.groesse - t.daten.groesse) * 0.5
		if t.global_basis.is_equal_approx(Basis.IDENTITY) and global_basis.is_equal_approx(Basis.IDENTITY) and is_equal_approx(ab.x, roundf(ab.x)) and is_equal_approx(ab.z, roundf(ab.z)):
			nachbarn.append({ daten = _fuers_meer(t.daten) if kopie else t.daten, ab = Vector2i(roundi(ab.x), roundi(ab.z)) })
	var d := _fuers_meer(daten) if kopie else daten
	if nachbarn.size() == _meer_nebenan.size():
		return Meer.beginne(d, meer_wellenhoehe, Callable(), nachbarn)
	# Eine Karte daneben ist gedreht oder verrueckt. Dann muss jeder Punkt einzeln gefragt werden.
	return Meer.beginne(d, meer_wellenhoehe, _boden_nebenan.bind(_meer_nebenan))


## Eine Kopie mit nur dem, was die Messung braucht.
static func _fuers_meer(d: TerrainDaten) -> TerrainDaten:
	var aus := TerrainDaten.new()
	aus.groesse = d.groesse
	aus.hoehen = d.hoehen.duplicate()
	aus.wasser = d.wasser.duplicate()
	aus.wasser_art = d.wasser_art.duplicate()
	return aus


func _uebernimm_meer(neu: RefCounted) -> bool:
	var davor := _meer
	_meer = neu if neu and neu.ist_meer() else null
	var hatte := _textur_feuchte != null
	_textur_feuchte = null
	if _meer and not ist_schnell() and not _wenig_texturen():
		_textur_feuchte = ImageTexture.create_from_image(_bild(_meer.feuchte(daten), Image.FORMAT_R8, daten.punkte()))
	_material.set_shader_parameter(&"feuchte", _textur_feuchte)
	if hatte != (_textur_feuchte != null) and _kacheln:
		_waehle_shader()
	_stelle_wellen_ein()
	if Engine.is_editor_hint():
		set_process(_meer != null)
	return _meer != null or davor != null


## Karten, die so nah liegen, dass ihr Ufer die Wellen hier mitbestimmt.
func _karten_nebenan() -> Array[TerrainWelt]:
	var aus: Array[TerrainWelt] = []
	if not is_inside_tree():
		return aus
	for t: TerrainWelt in get_tree().get_nodes_in_group(&"terrain_welt"):
		if t == self or t.daten == null or t.get_world_3d() != get_world_3d():
			continue
		var ab := (t.global_position - global_position).abs()
		var soll := (daten.groesse + t.daten.groesse) * 0.5 + 0.1
		if ab.x < soll and ab.z < soll and ab.y < 1.0:
			aus.append(t)
	return aus


## Boden, Spiegel und Art des Wassers auf den Karten daneben, z ist -1, wo keine liegt.
func _boden_nebenan(ort: Vector2, andere: Array[TerrainWelt]) -> Vector3:
	var welt := to_global(Vector3(ort.x, 0, ort.y))
	for t in andere:
		var p := t._lokal(welt)
		if t.daten.ist_auf_karte(p):
			var ab := t.global_position.y - global_position.y
			var spiegel := t.daten.wasser_bei(p)
			return Vector3(t.daten.hoehe_bei(p) + ab, spiegel + ab if spiegel > KEIN_WASSER else KEIN_WASSER, maxi(t.daten.wasserart_bei(p), 0))
	return Vector3(0, KEIN_WASSER, -1)


## Beim Laden kennen sich die Karten noch nicht. Danach passen die Wellen auch ueber die Grenze zusammen.
func _pruefe_meer_an_grenzen() -> void:
	for t in _karten_nebenan() + ([self] as Array[TerrainWelt]):
		if t._meer and t._karten_nebenan() != t._meer_nebenan:
			t._baue_meer_neu()


func _baue_meer_neu() -> void:
	if _pruefe_meer():
		for i in _wasser.size():
			_baue_wasser(i)


## Wie viele Wellen seit dem Start am Ufer angekommen sind. Alle Karten zaehlen nach derselben Uhr.
func _meer_takt() -> float:
	return Wellen.zeit * meer_tempo / meer_wellenabstand


func _stelle_wellen_ein() -> void:
	for m: ShaderMaterial in [_wasser_material, _material]:
		if m:
			m.set_shader_parameter(&"meer_hoehe", meer_wellenhoehe if _meer else 0.0)
			m.set_shader_parameter(&"meer_laenge", meer_wellenabstand)


func _setze_wellenhoehe(wert: float) -> void:
	meer_wellenhoehe = wert
	if _bereit:
		_baue_meer_neu()


func _setze_wellenabstand(wert: float) -> void:
	meer_wellenabstand = wert
	_stelle_wellen_ein()


## Baut die Wasserflaeche eines Blocks, nur dort, wo der Spiegel ueber dem Grund liegt.
func _baue_wasser(block: int) -> void:
	var anzeige := _wasser[block]
	var w := daten.wasser
	if w.is_empty():
		anzeige.mesh = null
		_wasser_stand.erase(block)
		return
	var h := daten.hoehen
	var n := daten.punkte()
	var je := roundi(raster_groesse / ZELLE)
	var start := Vector2i(_kachel_start(block) / ZELLE)
	var halb := daten.groesse * 0.5
	var faelle := _faelle_bei(block)
	# Ein Strich beruehrt oft Bloecke, in denen sich am Wasser nichts getan hat. Die bleiben stehen.
	var nass := PackedByteArray() ## Je Zeile, ob dort Wasser gespeichert ist.
	var stand := [faelle, _meer.stand(start, start + Vector2i.ONE * je) if _meer else []]
	for z in range(start.y - 1, start.y + je + 2):
		var zeile := clampi(z, 0, n - 1) * n
		var von := zeile + maxi(start.x - 1, 0)
		var bis := zeile + mini(start.x + je + 2, n)
		var spiegel := w.slice(von, bis)
		nass.append(int(spiegel.count(KEIN_WASSER) < spiegel.size()))
		if _meer:
			var strand: PackedFloat32Array = _meer.land_weg.slice(von, bis)
			if strand.count(Meer.LAND) < strand.size():
				nass[-1] = 1
				stand.append_array([strand, _meer.land_grat.slice(von, bis)])
		if nass[-1]:
			stand.append_array([z, spiegel, daten.wasser_art.slice(von, bis), h.slice(von, bis), daten.stroemung_x.slice(von, bis), daten.stroemung_z.slice(von, bis)])
	var abdruck := hash(stand)
	if _wasser_stand.get(block) == abdruck:
		return
	_wasser_stand[block] = abdruck
	anzeige.mesh = null
	var punkte := PackedVector3Array()
	var tiefen := PackedVector2Array()
	var gefaelle := PackedVector2Array()
	var normalen := PackedVector3Array()
	var davor := PackedFloat32Array()
	var danach := PackedFloat32Array()
	var fluss := PackedFloat32Array()
	var indizes := PackedInt32Array()
	# Einmal geholt statt fuer jeden Punkt: Beim Malen am Meer laeuft das hier zehntausende Male je Bild.
	var meer := _meer != null
	var land_weg := _meer.land_weg if meer else PackedFloat32Array()
	var land_grat := _meer.land_grat if meer else PackedFloat32Array()
	var land_spiegel := _meer.land_spiegel if meer else PackedFloat32Array()
	var land_kraft := _meer.land_kraft if meer else PackedFloat32Array()
	var arten := daten.wasser_art
	const TEICH := TerrainDaten.Wasserart.TEICH
	var mit_art := not arten.is_empty() # Karten aus alten Fassungen haben keine.
	var fliesst := not daten.stroemung_x.is_empty()
	var breit := je + 1
	var nummern := PackedInt32Array() ## Je Rasterpunkt des Blocks seine Nummer im Mesh, -1: noch keine.
	nummern.resize(breit * breit)
	nummern.fill(-1)
	var ergaenzte := {} ## Ergaenzte Ecken koennen in Nachbarzellen verschieden hoch liegen und zaehlen dann getrennt.
	var ecken := PackedInt32Array([0, 0, 0, 0])
	for z in range(start.y, start.y + je):
		if not nass[z - start.y + 1] and not nass[z - start.y + 2]:
			continue
		for x in range(start.x, start.x + je):
			var i := z * n + x
			var am_strand := meer and (land_weg[i] >= 0.0 or land_weg[i + 1] >= 0.0 or land_weg[i + n] >= 0.0 or land_weg[i + n + 1] >= 0.0)
			var wa := w[i]
			var wb := w[i + 1]
			var wc := w[i + n]
			var wd := w[i + n + 1]
			if not am_strand and not (wa > h[i] or wb > h[i + 1] or wc > h[i + n] or wd > h[i + n + 1]):
				continue
			# Am Rand fehlende Ecken auf Hoehe der Nachbarn ergaenzen, das Ufer verdeckt sie.
			var ersatz := wa
			if wa != wb or wa != wc or wa != wd:
				if _ist_stufe(wa, wb, wc, wd):
					continue # Hier stuerzt ein Wasserfall hinab, der hat sein eigenes Mesh.
				ersatz = maxf(maxf(wa, wb), maxf(wc, wd))
			if am_strand and ersatz <= KEIN_WASSER:
				for k: int in [i, i + 1, i + n, i + n + 1]:
					if land_weg[k] >= 0.0:
						ersatz = maxf(ersatz, land_spiegel[k])
			var klar := mit_art and (arten[i] >= TEICH or arten[i + 1] >= TEICH or arten[i + n] >= TEICH or arten[i + n + 1] >= TEICH)
			if klar: # Trockene Punkte koennen noch die Art eines zugeschuetteten Teichs haben.
				klar = [i, i + 1, i + n, i + n + 1].any(func(k: int) -> bool: return w[k] > KEIN_WASSER and TerrainDaten.ist_klar(arten[k]))
			for e in 4:
				var kx := x + (e & 1)
				var kz := z + (e >> 1)
				var k := kz * n + kx
				var y := w[k]
				var gefuellt := y > KEIN_WASSER
				var weg := land_weg[k] if meer else Meer.LAND
				var platz := (kz - start.y) * breit + kx - start.x
				var nr: int
				if gefuellt or weg >= 0.0:
					nr = nummern[platz]
					if nr < 0:
						nummern[platz] = punkte.size()
						if not gefuellt:
							y = land_spiegel[k]
				else:
					y = ersatz
					var schluessel := Vector2i(k, roundi(y * 20.0))
					nr = ergaenzte.get(schluessel, -1)
					if nr < 0:
						ergaenzte[schluessel] = punkte.size()
				if nr >= 0:
					ecken[e] = nr
					continue
				ecken[e] = punkte.size()
				var punkt := Vector3(kx * ZELLE - halb, y, kz * ZELLE - halb)
				punkte.append(punkt)
				var see := Vector4.ZERO # Abstand zum Ufer, Kraft, Richtung hinaus.
				var tiefe := y - h[k]
				if weg >= 0.0:
					tiefe = y - maxf(h[k], land_grat[k])
					see = Vector4(-weg, land_kraft[k], 0.0, 0.0)
				else:
					# Neben einem Wasserfall verdeckt kein Ufer die ergaenzte Ecke: dort laeuft das Wasser unsichtbar aus.
					if not gefuellt:
						tiefe = minf(tiefe, -0.15)
					for f in faelle:
						tiefe = minf(tiefe, _platz_am_fall(f, punkt))
					if meer and y > h[k] and gefuellt and arten[k] == TerrainDaten.Wasserart.MEER:
						see = _meer.werte_an(kx, kz)
					elif am_strand:
						tiefe = minf(y - h[k], -0.15)
				tiefen.append(Vector2(tiefe, see.x))
				var hier := w[k]
				var g := Vector2.ZERO
				if kx > 0 and kx < n - 1:
					var links := w[k - 1]
					var rechts := w[k + 1]
					if links != rechts and absf(links - hier) < STUFE and absf(rechts - hier) < STUFE:
						g.x = links - rechts
				if kz > 0 and kz < n - 1:
					var oben := w[k - n]
					var unten := w[k + n]
					if oben != unten and absf(oben - hier) < STUFE and absf(unten - hier) < STUFE:
						g.y = oben - unten
				gefaelle.append(g / (2.0 * ZELLE))
				if see.y > 0.0:
					normalen.append(Vector3(see.z, sqrt(maxf(1.0 - see.z * see.z - see.w * see.w, 0.0)), see.w))
				else:
					normalen.append(Vector3(g.x, 2.0 * ZELLE, g.y).normalized())
				if faelle:
					_fuege_stroemung_an(davor, danach, faelle, punkt)
				var v := daten.stroemung_an(k) if fliesst else Vector2.ZERO
				fluss.append(v.x)
				fluss.append(v.y)
				fluss.append(see.y)
				fluss.append(1.0 if klar and (not gefuellt or TerrainDaten.ist_klar(arten[k])) else 0.0)
			indizes.append(ecken[0])
			indizes.append(ecken[1])
			indizes.append(ecken[2])
			indizes.append(ecken[1])
			indizes.append(ecken[3])
			indizes.append(ecken[2])
	if faelle.is_empty(): # Ueberall null: kein Fall in der Naehe.
		davor.resize(punkte.size() * 4)
		danach.resize(punkte.size() * 4)
	if punkte.is_empty():
		return
	var felder := []
	felder.resize(Mesh.ARRAY_MAX)
	felder[Mesh.ARRAY_VERTEX] = punkte
	felder[Mesh.ARRAY_NORMAL] = normalen
	felder[Mesh.ARRAY_TEX_UV] = tiefen
	felder[Mesh.ARRAY_TEX_UV2] = gefaelle
	felder[Mesh.ARRAY_CUSTOM0] = davor
	felder[Mesh.ARRAY_CUSTOM1] = danach
	felder[Mesh.ARRAY_CUSTOM2] = fluss
	felder[Mesh.ARRAY_INDEX] = indizes
	var mesh := ArrayMesh.new()
	const VIER := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder, [], {},
			VIER << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | VIER << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT | VIER << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	anzeige.mesh = mesh
	anzeige.extra_cull_margin = meer_wellenhoehe if _meer else 0.0


## Hoehe des Gelaendes, wie man es sieht: Der Shader teilt jede Zelle auf der Diagonale mit dem kleineren Unterschied.
func _gezeichnete_hoehe(ort: Vector2) -> float:
	var g := (ort + Vector2.ONE * daten.groesse * 0.5) / ZELLE
	var n := daten.punkte()
	var e := Vector2i(g.floor()).clampi(0, n - 2)
	var t := (g - Vector2(e)).clampf(0.0, 1.0)
	var i := e.y * n + e.x
	var a := daten.hoehen[i]
	var b := daten.hoehen[i + 1]
	var c := daten.hoehen[i + n]
	var d := daten.hoehen[i + n + 1]
	if absf(a - d) < absf(b - c):
		return a + (b - a) * t.x + (d - b) * t.y if t.x > t.y else a + (d - c) * t.x + (c - a) * t.y
	return a + (b - a) * t.x + (c - a) * t.y if t.x + t.y < 1.0 else d + (c - d) * (1.0 - t.x) + (b - d) * (1.0 - t.y)


## Springt der Wasserspiegel innerhalb einer Zelle?
func _ist_stufe(a: float, b: float, c: float, d: float) -> bool:
	var hoch := maxf(maxf(a, b), maxf(c, d))
	var tief := hoch
	for w: float in [a, b, c, d]:
		if w > KEIN_WASSER:
			tief = minf(tief, w)
	return hoch - tief > STUFE


## Wasserspiegel in der Naehe eines Ortes, vom Fall aus gesehen. KEIN_WASSER, wenn dort nichts ist.
func _spiegel_um(ort: Vector2, richtung: Vector2) -> float:
	for weite: float in [0.8, 1.3, 1.8]:
		var w := daten.wasser_bei(ort + richtung * weite)
		if w > KEIN_WASSER:
			return w
	return KEIN_WASSER


## Sammelt die sichtbaren Wasserfaelle. Ohne Wasser oben und unten verschwinden sie von selbst.
## Liefert die Bloecke, deren Wasserflaeche sich dadurch anders bewegt.
func _suche_faelle() -> PackedInt32Array:
	var vorher := _fall_liste
	_fall_liste = []
	for i in range(0, daten.faelle.size(), 4):
		var a := Vector2(daten.faelle[i], daten.faelle[i + 1])
		var b := Vector2(daten.faelle[i + 2], daten.faelle[i + 3])
		var vorn := TerrainDaten.rechts_von(a, b)
		var mitte := (a + b) * 0.5
		var oben := _spiegel_um(mitte, -vorn)
		var unten := _spiegel_um(mitte, vorn)
		if oben == KEIN_WASSER or unten == KEIN_WASSER or oben - unten < STUFE:
			continue
		# So breit wie das Wasser im Fluss, nicht wie der Pinsel: Die Boeschung nimmt davon einen Teil weg.
		var laengs := Vector2(vorn.y, -vorn.x)
		var weite := a.distance_to(b) * 0.5 + 1.0
		var links := _ufer_an_kante(mitte, vorn, -laengs, oben, weite)
		var rechts := _ufer_an_kante(mitte, vorn, laengs, oben, weite)
		# Am Steilhang fehlt seitlich das Ufer. Dann ist er so breit wie der Fall, der ihn speist.
		var frei := links >= weite or rechts >= weite
		if frei:
			var hoechstens := weite - 1.0
			for f in _fall_liste:
				if absf(f.unten - oben) < STUFE and f.mitte.distance_to(mitte) < weite + 4.0:
					hoechstens = minf(hoechstens, f.a.distance_to(f.b) * 0.5)
			links = minf(links, hoechstens)
			rechts = minf(rechts, hoechstens)
		if links + rechts < 0.4:
			continue
		a = mitte - laengs * links
		b = mitte + laengs * rechts
		mitte = (a + b) * 0.5
		# Ueber die Kante geht, was der Fluss bringt: Je tiefer und schneller, desto dicker und weiter faellt es.
		var tiefe := 0.0
		for d: float in [0.8, 1.4, 2.0]:
			tiefe = maxf(tiefe, oben - daten.hoehe_bei(mitte - vorn * d))
		var tempo := maxf(daten.stroemung_bei(mitte - vorn * 2.0).length(), 0.5)
		var dick := clampf(tiefe * 0.85 * pow(tempo, 0.35), 0.25, 2.6) * wasserfall_dicke
		dick = minf(dick, maxf((oben - unten) * 0.45, 0.3)) # Kleine Stufen bleiben flach.
		var weit := 0.85 + minf((oben - unten) * 0.07, 0.45) + dick * 0.8
		# Am Steilhang ist das Becken kurz. Er landet darin und nicht erst hinter der naechsten Kante.
		var becken := 1.0
		while becken < weit + 0.6 and daten.wasser_bei(mitte + vorn * becken) > unten - STUFE:
			becken += 0.1
		weit = clampf(becken - 0.6, minf(weit, 1.0), weit)
		_fall_liste.append({ ufer = [_letztes_ufer(mitte, vorn, -laengs, oben, (links + rechts) * 0.5), _letztes_ufer(mitte, vorn, laengs, oben, (links + rechts) * 0.5)], a = a, b = b, vorn = vorn, mitte = mitte, oben = oben, unten = unten, dick = dick, weit = weit })
	var aus := PackedInt32Array()
	for f in vorher + _fall_liste:
		if f in vorher and f in _fall_liste:
			continue
		for i in _wasser.size():
			if i not in aus and _reicht_bis(f, i):
				aus.append(i)
	return aus


## Abstand von der Mitte des Falls bis zum Ufer des Flusses, gemessen kurz vor der Kante und bis zu ihr verlaengert.
func _ufer_an_kante(mitte: Vector2, vorn: Vector2, seite: Vector2, spiegel: float, weite: float) -> float:
	var nah := _bis_zum_ufer(mitte - vorn * UFER_VOR_KANTE, seite, spiegel, weite)
	var fern := _bis_zum_ufer(mitte - vorn * UFER_VOR_KANTE * 2.0, seite, spiegel, weite)
	# Steht das Ufer direkt an der Kante noch enger, gilt das.
	var kante := minf(_bis_zum_ufer(mitte - vorn * 0.4, seite, spiegel, weite), _bis_zum_ufer(mitte - vorn * 0.1, seite, spiegel, weite))
	return clampf(minf(nah + clampf(nah - fern, -0.5, 0.5), kante), 0.0, weite)


## Letzte Stelle vor der Kante, an der auf dieser Seite noch ein Ufer steht: x Abstand von der Mitte, y Weg bis zur
## Kante. Am Steilhang bricht es frueher weg. Steht nirgends eines, ist der Fluss so breit wie der Fall.
func _letztes_ufer(mitte: Vector2, vorn: Vector2, seite: Vector2, spiegel: float, halb: float) -> Vector2:
	for k in 9:
		var weg := UFER_VOR_KANTE + k * 0.2
		var quer := _bis_zum_nassen_ufer(mitte - vorn * weg, seite, spiegel, halb + 1.0)
		if quer < INF:
			return Vector2(minf(quer, halb + 0.6), weg)
	return Vector2(halb, UFER_VOR_KANTE)


## Wie _bis_zum_ufer(), aber INF, wenn das Wasser schon vorher endet: Dann ist es nur der naechste Buckel im Hang.
func _bis_zum_nassen_ufer(von: Vector2, seite: Vector2, spiegel: float, weite: float) -> float:
	var quer := _bis_zum_ufer(von, seite, spiegel, weite)
	return quer if quer < weite and daten.wasser_bei(von + seite * maxf(quer - 0.35, 0.0)) > KEIN_WASSER else INF


## Uferlinie auf dem Stueck danach: Abstand von der Mitte des Falls, gerade weitergefuehrt bis zu seinem Rand an der
## Kante. Dort ist der Boden schon weggebrochen, Fluss und Tuch muessen sich trotzdem am selben Rand treffen.
static func _ufer_bei(f: Dictionary, quer: float, weg: float) -> float:
	var ufer: Vector2 = f.ufer[int(quer > 0.0)]
	return lerpf(ufer.x, f.a.distance_to(f.b) * 0.5, clampf(weg / ufer.y + 1.0, 0.0, 1.0))


func _bis_zum_ufer(von: Vector2, seite: Vector2, spiegel: float, weite: float) -> float:
	var d := 0.0
	while d < weite and daten.hoehe_bei(von + seite * d) < spiegel:
		d += 0.05
	return minf(d, weite)


func _reichweite(f: Dictionary) -> float:
	return f.a.distance_to(f.b) * 0.5 + maxf(FALL_VORLAUF, FALL_AUSLAUF + f.weit) + 1.0


func _reicht_bis(f: Dictionary, block: int) -> bool:
	return Rect2(_kachel_start(block) - Vector2.ONE * daten.groesse * 0.5, Vector2.ONE * raster_groesse).grow(_reichweite(f)).has_point(f.mitte)


func _faelle_bei(block: int) -> Array[Dictionary]:
	return _fall_liste.filter(func(f: Dictionary) -> bool: return _reicht_bis(f, block))


## Sekunden, die das Wasser im Fluss noch bis zur Kante braucht, negativ. Es wird von 0,7 m/s an schneller.
static func _zeit_davor(abstand: float) -> float:
	var steigung := (FALL_TEMPO - 0.7) / FALL_VORLAUF
	if abstand > FALL_VORLAUF:
		return _zeit_davor(FALL_VORLAUF) - (abstand - FALL_VORLAUF) / 0.7
	return log((FALL_TEMPO - steigung * abstand) / FALL_TEMPO) / steigung


## Bewegung eines Wasserpunkts vor und hinter den Wasserfaellen: je Bahn quer, Zeit, Naehe und Schaum.
static func _fuege_stroemung_an(davor: PackedFloat32Array, danach: PackedFloat32Array, faelle: Array[Dictionary], punkt: Vector3) -> void:
	var v := PackedFloat32Array([0, 0, 0, 0])
	var n := PackedFloat32Array([0, 0, 0, 0])
	var ort := Vector2(punkt.x, punkt.z)
	for f in faelle:
		var vorn: Vector2 = f.vorn
		var laengs := Vector2(vorn.y, -vorn.x)
		var halb: float = f.a.distance_to(f.b) * 0.5
		var ab: Vector2 = ort - f.mitte
		var quer := ab.dot(laengs)
		var weg := ab.dot(vorn)
		if _vor_kante(f, weg, punkt.y):
			var d := maxf(-weg, 0.0)
			var seite := 1.0 - smoothstep(halb + 0.5, halb + 3.0, absf(quer))
			var naehe := (1.0 - smoothstep(FALL_VORLAUF * 0.25, FALL_VORLAUF, d)) * seite
			if naehe > v[2] or v[1] == 0.0:
				v = PackedFloat32Array([quer + f.mitte.x, _zeit_davor(d), naehe, (1.0 - smoothstep(0.0, 3.0, d)) * 0.45 * seite])
		elif _im_becken(f, weg, punkt.y):
			# Vom Aufprall laeuft das Wasser nach vorn und um die Enden herum nach aussen weg.
			var rest := Vector2(quer - clampf(quer, -halb, halb), maxf(weg - f.weit, 0.0))
			var d := rest.length()
			var bogen := atan2(rest.x, rest.y + 0.3) * 1.5
			var naehe := 1.0 - smoothstep(0.3, FALL_AUSLAUF, d)
			if naehe > n[2] or n[1] == 0.0:
				# Es wird langsamer: Die Wurzel dehnt das Muster nah am Aufprall und staucht es weiter draussen.
				n = PackedFloat32Array([clampf(quer, -halb, halb) + bogen + f.mitte.y, 0.01 + d / 1.6 + d * d * 0.09, naehe, 0])
	davor.append_array(v)
	danach.append_array(n)


## Abstand eines Wasserpunkts zum Rand des Falls, negativ daneben und ab der Kante. An der Kante haelt den Fluss kein Ufer mehr, seine
## Ecken hingen sonst neben dem Tuch in der Luft.
static func _platz_am_fall(f: Dictionary, punkt: Vector3) -> float:
	var ab := Vector2(punkt.x, punkt.z) - f.mitte as Vector2
	var weg := ab.dot(f.vorn)
	var quer := ab.dot(Vector2(f.vorn.y, -f.vorn.x))
	if weg < -f.ufer[int(quer > 0.0)].y or absf(quer) > f.a.distance_to(f.b) * 0.5 + 2.0 or not _vor_kante(f, weg, punkt.y):
		return INF
	# Das letzte Stueck traegt allein das Tuch, dort laeuft die Flaeche in Stufen aus.
	return minf(_ufer_bei(f, quer, weg) - absf(quer), -0.1 - weg)


## Hoehe der sichtbaren Wasserflaeche vor der Kante, x nach vorn und quer in Metern. Neben dem Wasser gilt die naechste
## Stelle zur Mitte hin. Rechnet mit denselben Dreiecken und ergaenzten Ecken wie _baue_wasser.
func _spiegel_vor_kante(f: Dictionary, quer: float, x: float) -> float:
	var laengs := Vector2(f.vorn.y, -f.vorn.x)
	var n := daten.punkte()
	for anteil: float in [1.0, 0.85, 0.7, 0.5, 0.25, 0.0]:
		var ort: Vector2 = (f.mitte + laengs * quer * anteil + f.vorn * x) / ZELLE + Vector2.ONE * (n - 1) * 0.5
		var ecke := Vector2i(ort.floor())
		if not Rect2i(0, 0, n - 1, n - 1).has_point(ecke):
			continue
		var i := ecke.y * n + ecke.x
		var w := [daten.wasser[i], daten.wasser[i + 1], daten.wasser[i + n], daten.wasser[i + n + 1]]
		var ersatz: float = w.max()
		w = w.map(func(y: float) -> float: return y if y > KEIN_WASSER else ersatz)
		if _ist_stufe(w[0], w[1], w[2], w[3]) or w.any(func(y: float) -> bool: return not _vor_kante(f, x, y)):
			continue
		var t := ort - Vector2(ecke)
		if t.x + t.y <= 1.0:
			return w[0] + (w[1] - w[0]) * t.x + (w[2] - w[0]) * t.y
		return w[3] + (w[2] - w[3]) * (1.0 - t.x) + (w[1] - w[3]) * (1.0 - t.y)
	return f.oben


## Hoehe, auf der ein Wasserfall endet: knapp unter dem tiefsten Wasserspiegel an seinem Fuss.
func _tauchtiefe(f: Dictionary) -> float:
	var laengs := Vector2(f.vorn.y, -f.vorn.x)
	var halb: float = f.a.distance_to(f.b) * 0.5
	var spiegel: float = f.unten
	for x: float in [f.weit, f.weit + 0.7]:
		for quer: float in [-0.9, -0.45, 0.0, 0.45, 0.9]:
			var w := daten.wasser_bei(f.mitte + laengs * halb * quer + f.vorn * x)
			if w > f.unten - STUFE: # Tiefer beginnt schon der naechste Fall.
				spiegel = minf(spiegel, w)
	# Der Shader schiebt die Wuelste schraeg nach oben heraus, umso mehr, je flacher das Wasser auftrifft.
	var schraeg: float = (f.weit - 0.55) / (2.0 * (f.oben - f.unten))
	return spiegel - 0.2 - 0.82 * minf(f.dick / 0.56, 1.0) * schraeg / sqrt(1.0 + schraeg * schraeg)


## Baut die Wasserfaelle: ein Tuch, das schon auf dem Fluss beginnt, sich ueber die Kante legt und frei faellt.
func _baue_faelle() -> void:
	_sicht_neu()
	_faelle.mesh = null
	for kind in _faelle.get_children():
		_faelle.remove_child(kind)
		kind.queue_free()
	_fels_koerper = null
	var orte := PackedVector3Array()
	var uvs := PackedVector2Array()
	var masse := PackedVector2Array()
	var farben := PackedColorArray()
	var normalen := PackedVector3Array()
	var koerper := PackedFloat32Array()
	var rueckseite := PackedVector3Array()
	var indizes := PackedInt32Array()
	var hinten := PackedInt32Array() # Rueckseite, erst hinter der Kante.
	for f in _fall_liste:
		var vorn: Vector2 = f.vorn
		var oben: float = f.oben
		var unten: float = f.unten
		var weit: float = f.weit
		var fall := oben - unten
		var breite: float = f.a.distance_to(f.b)
		var v3 := Vector3(vorn.x, 0, vorn.y)
		var laengs := Vector2(vorn.y, -vorn.x)
		var fuss := Transform3D(Basis(Vector3(laengs.x, 0, laengs.y), Vector3.UP, v3), Vector3(f.mitte.x, unten + 0.1, f.mitte.y) + v3 * weit)
		if wasserfall_nebel and fall > 1.0:
			_faelle.add_child(_neuer_nebel(fuss, breite, fall))
			_faelle.add_child(_neue_spritzer(fuss, breite, fall))
		if not Engine.is_editor_hint():
			_faelle.add_child(_neuer_klang(fuss.origin, breite, fall))
		# Laengsschnitt: x nach vorn, y Hoehe. Flach auf dem Fluss, weich ueber die Kante, dann eine Wurfbahn.
		const LIPPE := 0.55
		var schnitt := PackedVector2Array()
		# Dicht unter einem anderen Fall beginnt das Tuch erst vor dessen Fuss.
		var anlauf := 2.2
		for anderer in _fall_liste:
			var hinauf := -(anderer.mitte - f.mitte as Vector2).dot(vorn)
			if anderer != f and hinauf > 0.0 and f.mitte.distance_to(anderer.mitte) < breite + 3.0:
				anlauf = clampf(hinauf - anderer.weit - 0.2, 0.7, anlauf)
		for teil: float in [1.0, 0.7, 0.4, 0.1]:
			schnitt.append(Vector2(-anlauf * teil, oben + 0.02))
		for x: float in [0.1, 0.35, LIPPE]:
			schnitt.append(Vector2(x, oben + 0.02 - 0.12 * pow((x + 0.2) / (LIPPE + 0.2), 2.0)))
		var ab := schnitt[-1].y
		# Die Wurfbahn geht durch die Oberflaeche hindurch und endet darunter, die Wasserflaeche schneidet sie ab.
		var ende := _tauchtiefe(f)
		var stufen := clampi(ceili((ab - ende) / 0.28), 8, 40)
		var auftreffen := sqrt((ab - unten) / (ab - ende))
		for k in range(1, stufen + 1):
			var t := k / float(stufen)
			schnitt.append(Vector2(LIPPE + (weit - LIPPE) * t / auftreffen, lerpf(ab, ende, t * t)))
		var teile := clampi(ceili(breite / 0.17) + 6, 12, 120)
		var zeit := 0.0
		for z in schnitt.size():
			var p := schnitt[z]
			var gefallen := clampf((oben - p.y) / fall, 0.0, 1.0)
			if p.x <= 0.0:
				zeit = _zeit_davor(-p.x)
			else:
				# Im Fallen schneller, aber gemaechlicher als in echt: So lassen sich die Straehnen verfolgen.
				zeit += p.distance_to(schnitt[z - 1]) / sqrt(FALL_TEMPO * FALL_TEMPO + 9.0 * (oben - (p.y + schnitt[z - 1].y) * 0.5))
			var davor := schnitt[maxi(z - 1, 0)]
			var folge := schnitt[mini(z + 1, schnitt.size() - 1)]
			var hang := (folge - davor).normalized()
			# Auf dem Fluss reicht das Tuch bis unter die Boeschung, die schneidet es passend zu.
			var halb := breite * 0.5 + 0.9 * (1.0 - smoothstep(-1.2, -0.3, p.x))
			# Bis hierher reicht das Wasser auf beiden Seiten. Hinter einem schmalen Ufer kann es wieder hinabgehen.
			var ufer := [0.0, 0.0]
			for s in 2:
				var letztes: Vector2 = f.ufer[s]
				ufer[s] = _ufer_bei(f, s - 0.5, p.x)
				if p.x <= -letztes.y:
					var reihe: Vector2 = f.mitte + vorn * p.x
					var seite := laengs * (s * 2 - 1)
					ufer[s] = _bis_zum_nassen_ufer(reihe, seite, _spiegel_vor_kante(f, 0.0, p.x), breite * 0.5 + 1.0)
					if ufer[s] == INF and daten.wasser_bei(reihe + seite * (breite * 0.5 + 0.5)) == KEIN_WASSER:
						ufer[s] = breite * 0.5
			for t in teile + 1:
				# Zu den Seiten hin dichter, damit sie rund werden.
				var anteil := t / float(teile) * 2.0 - 1.0
				var q := lerpf(anteil, sin(anteil * PI * 0.5), 0.8) * halb
				var bauch := cos(clampf(q / (breite * 0.5), -1.0, 1.0) * PI * 0.5) * 0.14 * smoothstep(0.0, 1.0, p.x)
				var ort: Vector2 = f.mitte + laengs * q + vorn * (p.x + bauch)
				# Hat der Fluss Gefaelle, liegt das Tuch mit ihm schraeg. Sonst taucht es unter und reisst hart ab.
				var spiegel := _spiegel_vor_kante(f, q, minf(p.x, -0.8)) if p.x < LIPPE else oben
				orte.append(Vector3(ort.x, p.y + (spiegel - oben) * (1.0 - smoothstep(0.0, LIPPE, p.x)), ort.y))
				uvs.append(Vector2(q + f.mitte.x, zeit))
				# Die Tiefe kurz vor der Kante gilt auch dahinter, dort ist der Boden ja weg. Laeuft das Ufer schraeg auf
				# die Kante zu, rueckt sie mit ihm nach aussen oder innen, sonst waere das Tuch schmaler als der Fluss.
				var letztes: Vector2 = f.ufer[int(q > 0.0)]
				var platz: float = ufer[int(q > 0.0)]
				var grund: Vector2 = f.mitte + laengs * q * (letztes.x / maxf(platz, 0.1) if p.x > -letztes.y else 1.0) + vorn * minf(p.x, -letztes.y)
				masse.append(Vector2(lerpf(minf(spiegel - daten.hoehe_bei(grund), platz - absf(q)), 1.0, smoothstep(0.0, LIPPE, p.x)), maxf(p.y - unten, 0.0)))
				farben.append(Color(smoothstep(-anlauf, -anlauf * 0.4, p.x), lerpf(0.45, 0.62, smoothstep(0.0, 0.6, gefallen)) if p.x > 0.0 else (1.0 - smoothstep(0.0, 3.0, -p.x)) * 0.45,
						gefallen, clampf((halb - absf(q)) / 0.6, 0.0, 1.0)))
				normalen.append(v3 * -hang.y + Vector3.UP * hang.x)
				# Querschnitt: ein flacher, an den Seiten runder Wulst. Hinter der Kante reicht er bis zum Grund des
				# Flusses, im Fallen wird das Wasser schneller und damit duenner, am Fuss bauscht es sich auf.
				var rund := sqrt(maxf(1.0 - pow(absf(q) / halb, 4.0), 0.0))
				var duenner := sqrt(FALL_TEMPO / sqrt(FALL_TEMPO * FALL_TEMPO + 6.0 * gefallen * fall))
				var dick: float = f.dick * smoothstep(-0.4, LIPPE, p.x) * maxf(duenner, 0.62) * (1.0 + 0.35 * smoothstep(0.8, 1.0, gefallen))
				# Die Straehnen woelben sich erst im Fallen, an der Kante bleibt die Flaeche ruhig.
				var wulst := minf(dick * 0.45, 0.34) * (0.2 + 0.8 * smoothstep(0.0, minf(1.6 / fall, 0.6), gefallen)) * rund
				# Der Rand sinkt erst hinter der Kante, davor schaute sonst die Wasserflaeche darueber hinaus.
				orte[-1] -= normalen[-1] * dick * 0.5 * (1.0 - rund) * smoothstep(0.0, LIPPE, p.x)
				rueckseite.append(orte[-1] - normalen[-1] * dick * rund)
				koerper.append_array(PackedFloat32Array([laengs.x, laengs.y, wulst, 1.0]))
				if z > 0 and t > 0:
					var k := orte.size() - 1
					var d := k - teile - 1
					indizes.append_array(PackedInt32Array([d - 1, d, k - 1, d, k, k - 1]))
					if p.x > 0.0:
						hinten.append_array(PackedInt32Array([d - 1, k - 1, d, d, k - 1, k]))
	if indizes.is_empty():
		return
	if wasserfall_felsen:
		_setze_brocken()
	var felder := []
	felder.resize(Mesh.ARRAY_MAX)
	felder[Mesh.ARRAY_VERTEX] = orte
	felder[Mesh.ARRAY_NORMAL] = normalen
	felder[Mesh.ARRAY_CUSTOM0] = koerper
	felder[Mesh.ARRAY_TEX_UV] = uvs
	felder[Mesh.ARRAY_TEX_UV2] = masse
	felder[Mesh.ARRAY_COLOR] = farben
	felder[Mesh.ARRAY_INDEX] = indizes
	var mesh := ArrayMesh.new()
	const VIER := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder, [], {}, VIER)
	for i in range(3, koerper.size(), 4):
		koerper[i] = -1.0
	felder[Mesh.ARRAY_VERTEX] = rueckseite
	felder[Mesh.ARRAY_CUSTOM0] = koerper
	felder[Mesh.ARRAY_INDEX] = hinten
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder, [], {}, VIER)
	_faelle.mesh = mesh
	_faelle.extra_cull_margin = 0.6


## Zeichnet alle Brocken der Wasserfaelle, je Block und Form in einem Rutsch, und macht sie im Spiel fest.
func _setze_brocken() -> void:
	# Je Form: Mesh und die Lage, in der es einen Radius von 1 hat.
	var formen: Array[Array] = []
	for szene in eigene_felsen:
		var v := _hole_vorlage(szene)
		if v.meshes:
			var klein := Transform3D(Basis.from_scale(Vector3.ONE * 2.0 / maxf(v.laenge, v.masse.size.y)), Vector3.ZERO)
			var teile := []
			for i in v.meshes.size():
				teile.append([v.meshes[i], klein * Transform3D(Basis(), -v.masse.get_center()) * v.mesh_lagen[i]])
			formen.append(teile)
	var eingebaut := formen.is_empty()
	if eingebaut:
		for mesh in Felsen.formen():
			formen.append([[mesh, Transform3D.IDENTITY]])
	var gruppen := {} # Block und Form -> Brocken
	if _braucht_kollision():
		_fels_koerper = _neuer_koerper()
	for f in _fall_liste:
		for b in Felsen.verteile(f, felsen_groesse, felsen_zufall):
			var moos := clampf((b.ton * 13.7 - floorf(b.ton * 13.7)) * 1.6 - 0.3, 0.0, 1.0)
			var gruppe := Vector2i(_block_bei(f.mitte), b.form % formen.size())
			if not gruppen.has(gruppe):
				gruppen[gruppe] = []
			gruppen[gruppe].append([b.lage, Color(f.unten + global_position.y, f.oben + global_position.y, b.ton, moos)])
			if _fels_koerper:
				var form := CollisionShape3D.new()
				form.shape = SphereShape3D.new()
				form.shape.radius = b.radius * 0.88
				form.position = b.lage.origin
				_fels_koerper.add_child(form)
	if _fels_koerper:
		_faelle.add_child(_fels_koerper)
	for gruppe: Vector2i in gruppen:
		var brocken: Array = gruppen[gruppe]
		for teil: Array in formen[gruppe.y]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = teil[0]
			mm.instance_count = brocken.size()
			for k in brocken.size():
				mm.set_instance_transform(k, brocken[k][0] * teil[1])
				mm.set_instance_custom_data(k, brocken[k][1])
			var m := MultiMeshInstance3D.new()
			m.set_meta(&"block", gruppe.x)
			m.lod_bias = modell_details
			m.multimesh = mm
			if eingebaut:
				m.material_override = _fels_material
			_faelle.add_child(m)
			_fuege_stufen_an(m, _stufen_vom_fels(teil[0], eingebaut), 0.0, func(s: Dictionary) -> MultiMeshInstance3D:
				var kind := _kopiere_multimesh(s, mm)
				if eingebaut:
					kind.material_override = s.material
				return kind)


## LOD-Stufen einer Form. Die eingebauten Felsen haben einen eigenen Shader, der selbst ueberblenden kann.
func _stufen_vom_fels(mesh: Mesh, eingebaut: bool) -> Array:
	if weicher_uebergang <= 0.0:
		return []
	if not eingebaut:
		for v: Vorlage in _vorlagen.values():
			var nr := v.meshes.find(mesh)
			if nr >= 0 and v.stufen:
				return v.stufen[nr]
		return []
	if not _fels_stufen.has(mesh):
		var v := Vorlage.new(null)
		v.meshes = [mesh]
		v.bereite_blenden_vor()
		_fels_stufen[mesh] = v.stufen[0]
	for s: Dictionary in _fels_stufen[mesh]:
		var schluessel := [s.von, s.bis]
		if not _fels_blenden.has(schluessel):
			var m: ShaderMaterial = _fels_material.duplicate()
			for wert: Array in [[&"blende_von", s.von], [&"blende_bis", s.bis], [&"blende_details", modell_details], [&"blende_breite", weicher_uebergang]]:
				m.set_shader_parameter(wert[0], wert[1])
			_fels_blenden[schluessel] = m
		s.material = _fels_blenden[schluessel]
	return _fels_stufen[mesh]


## Tropfen, die am Aufprall hochspringen und zurueckfallen.
func _neue_spritzer(lage: Transform3D, breite: float, fall: float) -> GPUParticles3D:
	if _tropfen_mesh == null:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.albedo_color = Color(0.93, 0.97, 0.98)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA # Erst nach dem Wasser zeichnen.
		material.render_priority = 3
		_tropfen_mesh = SphereMesh.new()
		_tropfen_mesh.radius = 0.05
		_tropfen_mesh.height = 0.1
		_tropfen_mesh.radial_segments = 6
		_tropfen_mesh.rings = 3
		_tropfen_mesh.material = material
	var wucht := sqrt(minf(fall, 10.0))
	var ablauf := ParticleProcessMaterial.new()
	ablauf.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	ablauf.emission_box_extents = Vector3(breite * 0.45, 0.02, 0.15)
	ablauf.direction = Vector3(0, 1, 0.45)
	ablauf.spread = 28.0
	ablauf.initial_velocity_min = 0.6 * wucht
	ablauf.initial_velocity_max = 1.35 * wucht
	ablauf.gravity = Vector3(0, -7.0, 0)
	ablauf.scale_min = 0.4
	ablauf.scale_max = 1.1
	var tropfen := GPUParticles3D.new()
	tropfen.transform = lage
	tropfen.amount = clampi(roundi(breite * 5.0), 10, 80)
	tropfen.lifetime = 0.8
	tropfen.randomness = 0.6
	tropfen.process_material = ablauf
	tropfen.draw_pass_1 = _tropfen_mesh
	tropfen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tropfen.visibility_aabb = AABB(Vector3(-breite, -1, -2), Vector3(breite * 2.0, 5, 7))
	tropfen.visibility_range_end = 50.0
	tropfen.visibility_range_end_margin = 10.0
	tropfen.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return tropfen


## Spruehnebel, der am Fuss des Falls aufsteigt.
func _neuer_nebel(lage: Transform3D, breite: float, fall: float) -> GPUParticles3D:
	if _nebel_mesh == null:
		var verlauf := GradientTexture2D.new()
		verlauf.width = 64
		verlauf.height = 64
		verlauf.fill = GradientTexture2D.FILL_RADIAL
		verlauf.fill_from = Vector2(0.5, 0.5)
		verlauf.fill_to = Vector2(0.5, 0.0)
		verlauf.gradient = Gradient.new()
		verlauf.gradient.set_color(0, Color.WHITE)
		verlauf.gradient.set_color(1, Color(1, 1, 1, 0))
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.vertex_color_use_as_albedo = true
		material.albedo_texture = verlauf
		material.render_priority = 2
		_nebel_mesh = QuadMesh.new()
		_nebel_mesh.size = Vector2.ONE * 2.2
		_nebel_mesh.center_offset.y = 0.95 # Steht auf dem Wasser, sonst schneidet die Flaeche ihn gerade ab.
		_nebel_mesh.material = material
	var ablauf := ParticleProcessMaterial.new()
	ablauf.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	ablauf.emission_box_extents = Vector3(breite * 0.45, 0.1, 0.35)
	ablauf.direction = Vector3(0, 1, 0.7)
	ablauf.spread = 35.0
	ablauf.initial_velocity_min = 0.3
	ablauf.initial_velocity_max = 0.9 + minf(fall, 8.0) * 0.1
	ablauf.gravity = Vector3(0, -0.15, 0)
	ablauf.damping_min = 0.2
	ablauf.damping_max = 0.4
	ablauf.scale_min = 0.6
	ablauf.scale_max = 1.3
	var blende := Gradient.new()
	blende.set_color(0, Color(1, 1, 1, 0))
	blende.set_color(1, Color(1, 1, 1, 0))
	blende.add_point(0.25, Color(0.96, 0.99, 1.0, 0.42))
	var rampe := GradientTexture1D.new()
	rampe.gradient = blende
	ablauf.color_ramp = rampe
	var nebel := GPUParticles3D.new()
	nebel.transform = lage
	nebel.amount = clampi(roundi(breite * (2.0 + minf(fall, 8.0) * 0.5)), 8, 64)
	nebel.lifetime = 2.6
	nebel.preprocess = 2.6
	nebel.process_material = ablauf
	nebel.draw_pass_1 = _nebel_mesh
	nebel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nebel.visibility_aabb = AABB(Vector3(-breite, -1, -2), Vector3(breite * 2.0, 5, 7))
	nebel.visibility_range_end = 90.0
	nebel.visibility_range_end_margin = 20.0
	nebel.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return nebel


func _neuer_klang(ort: Vector3, breite: float, fall: float) -> AudioStreamPlayer3D:
	var klang := AudioStreamPlayer3D.new()
	klang.stream = wasserfall_klang if wasserfall_klang else _rauschklang()
	klang.position = ort
	klang.bus = wasserfall_bus
	# Grosse Faelle sind lauter, weiter zu hoeren und klingen tiefer.
	var wucht := clampf(fall * breite / 20.0, 0.1, 2.0)
	klang.volume_db = wasserfall_lautstaerke + linear_to_db(sqrt(wucht))
	klang.unit_size = 4.0 + wucht * 3.0
	klang.max_distance = 25.0 + wucht * 20.0
	klang.pitch_scale = lerpf(1.25, 0.8, clampf(fall / 8.0, 0.0, 1.0))
	klang.autoplay = true
	return klang


## Drei Sekunden Wasserrauschen, einmal berechnet, damit das Addon keine Tondatei braucht.
static func _rauschklang() -> AudioStreamWAV:
	if _klang:
		return _klang
	const RATE := 22050
	var laenge := RATE * 3
	var blende := RATE / 4
	var zufall := RandomNumberGenerator.new()
	zufall.seed = 11
	var werte := PackedFloat32Array()
	werte.resize(laenge + blende)
	var tief := 0.0
	var mittel := 0.0
	for i in werte.size():
		var weiss := zufall.randf_range(-1.0, 1.0)
		tief += (weiss - tief) * 0.03
		mittel += (weiss - mittel) * 0.25
		werte[i] = tief * 2.2 + mittel * 0.45 + weiss * 0.05
	var bytes := PackedByteArray()
	bytes.resize(laenge * 2)
	for i in laenge:
		var w := werte[i]
		if i < blende: # Das Ende in den Anfang ueberblenden, dann knackt die Schleife nicht.
			var t := i / float(blende)
			w = w * sqrt(t) + werte[laenge + i] * sqrt(1.0 - t)
		bytes.encode_s16(i * 2, int(clampf(w * 0.6, -1.0, 1.0) * 32767.0))
	_klang = AudioStreamWAV.new()
	_klang.format = AudioStreamWAV.FORMAT_16_BITS
	_klang.mix_rate = RATE
	_klang.data = bytes
	_klang.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_klang.loop_end = laenge
	return _klang


func _setze_felsen(wert: bool) -> void:
	wasserfall_felsen = wert
	if _bereit:
		_baue_faelle()


func _setze_felsen_groesse(wert: float) -> void:
	felsen_groesse = wert
	if _bereit:
		_baue_faelle()


func _setze_felsen_zufall(wert: int) -> void:
	felsen_zufall = wert
	if _bereit:
		_baue_faelle()


func _setze_eigene_felsen(wert: Array[PackedScene]) -> void:
	eigene_felsen = wert
	if _bereit:
		_baue_faelle()


func _setze_fall_dicke(wert: float) -> void:
	wasserfall_dicke = wert
	if _bereit:
		for i in _suche_faelle():
			_baue_wasser(i)
		_baue_faelle()


func _setze_nebel(wert: bool) -> void:
	wasserfall_nebel = wert
	if _faelle:
		_baue_faelle()


## Unsichtbare Waende am Ufer. Sie halten nur von einer Seite auf: Aus dem Wasser kommt man immer.
func _baue_sperren() -> void:
	if _sperre:
		remove_child(_sperre)
		_sperre.queue_free()
	_sperre = null
	if daten.wasser.is_empty():
		return
	var ufer := _finde_ufer()
	_sperre = _neue_sperre(_ufer_waende(ufer, PackedFloat32Array()))
	_setze_wasser_sperrt(wasser_sperrt)
	if _sperre:
		_oeffne_bruecken(ufer)


func _neue_sperre(flaechen: PackedVector3Array) -> StaticBody3D:
	if flaechen.is_empty():
		return null
	var koerper := _neuer_koerper()
	var form := CollisionShape3D.new()
	form.shape = ConcavePolygonShape3D.new()
	(form.shape as ConcavePolygonShape3D).set_faces(flaechen)
	koerper.add_child(form)
	add_child(koerper, false, INTERNAL_MODE_BACK)
	return koerper


## Senkrechte Flaeche zwischen a und b, die nur aus Richtung "vorn" aufhaelt.
func _wand(flaechen: PackedVector3Array, a: Vector2, b: Vector2, unten: float, oben: float, vorn: Vector2) -> void:
	if (b - a).orthogonal().dot(vorn) < 0.0:
		var c := a
		a = b
		b = c
	var a_u := Vector3(a.x, unten, a.y)
	var a_o := Vector3(a.x, oben, a.y)
	var b_u := Vector3(b.x, unten, b.y)
	var b_o := Vector3(b.x, oben, b.y)
	flaechen.append_array(PackedVector3Array([a_u, b_u, a_o, b_u, b_o, a_o]))


## Verfolgt die Linie, an der das Wasser tiefer als WATEN wird.
## Je Strecke: Anfang (x, z), Ende (x, z), Richtung zum Land (x, z), Wasserspiegel.
func _finde_ufer() -> PackedFloat32Array:
	var aus := PackedFloat32Array()
	var n := daten.punkte()
	var h := daten.hoehen
	var w := daten.wasser
	var halb := daten.groesse * 0.5
	for z in n - 1:
		for x in n - 1:
			var i := z * n + x
			if w[i] == KEIN_WASSER and w[i + 1] == KEIN_WASSER and w[i + n] == KEIN_WASSER and w[i + n + 1] == KEIN_WASSER:
				continue
			for dreieck: Array in [[i, i + 1, i + n], [i + 1, i + n + 1, i + n]]:
				var orte: Array[Vector2] = []
				var tief := Vector2.ZERO
				var flach := Vector2.ZERO
				var spiegel := KEIN_WASSER
				for e in 3:
					var a: int = dreieck[e]
					var b: int = dreieck[(e + 1) % 3]
					var ta := maxf(w[a] - h[a], -1.0) - WATEN
					var tb := maxf(w[b] - h[b], -1.0) - WATEN
					spiegel = maxf(spiegel, w[a])
					if (ta > 0.0) != (tb > 0.0):
						var pa := Vector2(a % n, a / n) * ZELLE - Vector2.ONE * halb
						var pb := Vector2(b % n, b / n) * ZELLE - Vector2.ONE * halb
						orte.append(pa.lerp(pb, ta / (ta - tb)))
						tief = pa if ta > 0.0 else pb
						flach = pb if ta > 0.0 else pa
				if orte.size() == 2 and orte[0].distance_squared_to(orte[1]) > 0.0001:
					var quer := (orte[1] - orte[0]).orthogonal().normalized()
					if quer.dot(flach - tief) < 0.0:
						quer = -quer
					aus.append_array(PackedFloat32Array([orte[0].x, orte[0].y, orte[1].x, orte[1].y, quer.x, quer.y, spiegel]))
	return aus


func _ufer_waende(ufer: PackedFloat32Array, hoehen: PackedFloat32Array) -> PackedVector3Array:
	var flaechen := PackedVector3Array()
	for i in ufer.size() / 7:
		var k := i * 7
		var oben := ufer[k + 6] + (hoehen[i] if hoehen else WAND)
		_wand(flaechen, Vector2(ufer[k], ufer[k + 1]), Vector2(ufer[k + 2], ufer[k + 3]), ufer[k + 6] - 1.0, oben, Vector2(ufer[k + 4], ufer[k + 5]))
	return flaechen


## Laesst die Wand unter Stegen und Bruecken enden, sonst kaeme man nicht hinueber.
func _oeffne_bruecken(ufer: PackedFloat32Array) -> void:
	var sperre := _sperre
	for i in 3: # Stege und Bruecken muessen erst in der Physik angekommen sein.
		await get_tree().physics_frame
		if not is_inside_tree() or sperre != _sperre:
			return
	var raum := get_world_3d().direct_space_state
	var hoehen := PackedFloat32Array()
	hoehen.resize(ufer.size() / 7)
	hoehen.fill(WAND)
	var offen := false
	var ausser: Array[RID] = [_sperre.get_rid(), _koerper.get_rid()]
	if _fels_koerper:
		ausser.append(_fels_koerper.get_rid())
	if spieler is CollisionObject3D:
		ausser.append((spieler as CollisionObject3D).get_rid())
	for i in hoehen.size():
		var k := i * 7
		var ort := Vector3((ufer[k] + ufer[k + 2]) * 0.5, ufer[k + 6], (ufer[k + 1] + ufer[k + 3]) * 0.5)
		var strahl := PhysicsRayQueryParameters3D.create(to_global(ort + Vector3.UP * (WAND + 0.1)), to_global(ort), kollision_maske | kollision_ebene, ausser)
		var treffer := raum.intersect_ray(strahl)
		if treffer:
			hoehen[i] = maxf(to_local(treffer.position).y - ort.y - 0.12, -0.5)
			offen = true
	if offen:
		var form := _sperre.get_child(0) as CollisionShape3D
		(form.shape as ConcavePolygonShape3D).set_faces(_ufer_waende(ufer, hoehen))


## Nach dem Hinzufuegen oder Entfernen einer Bruecke im laufenden Spiel aufrufen.
func aktualisiere_sperren() -> void:
	_baue_sperren()

#endregion

#region Hecken, Zaeune, Baeume

func _hole_vorlage(szene: PackedScene) -> Vorlage:
	if not _vorlagen.has(szene) and vorrat.has(szene):
		_vorlagen[szene] = vorrat[szene]
	if not _vorlagen.has(szene):
		_vorlagen[szene] = Vorlage.new(szene)
		_vorlagen[szene].ergaenze_lods()
		if weicher_uebergang > 0.0:
			_vorlagen[szene].bereite_blenden_vor()
			_vorlagen[szene].stelle_blenden_ein(modell_details, weicher_uebergang)
		if alles_bereit:
			vorrat[szene] = _vorlagen[szene]
	return _vorlagen[szene]


## Laenge eines Kettenglieds in Metern.
## Bei mehreren Modellen zaehlt das erste.
func laenge_von(typ: TerrainObjektTyp) -> float:
	if typ.szenen.is_empty() or typ.szenen[0] == null:
		return 1.0
	var masse := _hole_vorlage(typ.szenen[0]).masse.size
	return maxf(masse.x if _folgt_x(typ, _hole_vorlage(typ.szenen[0])) else masse.z, 0.1)


func _folgt_x(typ: TerrainObjektTyp, vorlage: Vorlage) -> bool:
	return vorlage.entlang_x if typ.laengsachse == TerrainObjektTyp.Achse.AUTOMATISCH else typ.laengsachse == TerrainObjektTyp.Achse.X


func _baue_objekte(bloecke: Variant) -> void:
	_sicht_neu()
	if _gebogen.size() > 3000: # Beim langen Bearbeiten sammeln sich laengst geloeschte an.
		_gebogen.clear()
	var gemeint := {}
	var boegen := {}
	for i: int in bloecke:
		gemeint[i] = {}
		boegen[i] = {}
	var halb := daten.groesse * 0.5
	var letzte := _bloecke() - 1
	for nr in daten.typen.size():
		var typ := daten.typen[nr]
		if typ == null or typ.szenen.is_empty():
			continue
		var liste := daten.objekte[nr]
		var auflage := _spanne(typ, liste) if typ.spannt and typ.art == TerrainObjektTyp.Art.KETTE else _auflage.bind(typ.schwimmt)
		var glieder := Kette.verbinde(liste, typ.senkrecht, auflage, false, halb - Kette.TREFFER if typ.hat_runde_enden() else 0.0) if typ.art == TerrainObjektTyp.Art.KETTE else {}
		for i in range(0, liste.size(), TerrainDaten.SCHRITT):
			var bx := clampi(int((liste[i] + halb) / raster_groesse), 0, letzte)
			var bz := clampi(int((liste[i + 1] + halb) / raster_groesse), 0, letzte)
			var block := bz * (letzte + 1) + bx
			if not gemeint.has(block):
				continue
			var ort := Vector2(liste[i], liste[i + 1])
			if typ.art == TerrainObjektTyp.Art.EINZELN:
				_merke_objekt(gemeint[block], typ, int(liste[i + 5]), func(_v: Vorlage) -> Transform3D: return _lage_am_hang(ort, liste[i + 2], liste[i + 3], typ.standort) if typ.am_hang() else _lage_einzeln(ort, liste[i + 2], liste[i + 3]))
				continue
			# Ist das Modell kuerzer als sein Platz, fuellen mehrere die Laenge aus.
			var meter := liste[i + 4]
			var teile := maxi(1, roundi(meter / laenge_von(typ)))
			var weg := Vector2.from_angle(liste[i + 2]) * meter / teile
			# Ein rundes Ende nimmt sich seinen Platz vom Glied, die Reihe bleibt so lang wie gezogen.
			var von := 0.0
			var bis := 1.0
			var glied: Kette.Glied = glieder.get(i)
			if glied and glied.rund_a:
				von = _merke_kappe(boegen[block], typ, int(liste[i + 5]), glied, false, auflage)
			if glied and glied.rund_b:
				bis = 1.0 - _merke_kappe(boegen[block], typ, int(liste[i + 5]) + teile - 1, glied, true, auflage)
			for k in teile:
				if glied and _merke_bogen(boegen[block], typ, int(liste[i + 5]) + k, glied, lerpf(von, bis, k / float(teile)), lerpf(von, bis, (k + 1.0) / teile), auflage):
					continue
				var mitte := ort + weg * (k - (teile - 1) * 0.5)
				_merke_objekt(gemeint[block], typ, int(liste[i + 5]) + k, func(v: Vorlage) -> Transform3D: return _lage_kette(v, typ, mitte, liste[i + 2], meter / teile, auflage))
	for block: int in gemeint:
		var gesetzt := [gemeint[block], {}]
		for vorlage: Vorlage in boegen[block]:
			gesetzt[1][vorlage] = boegen[block][vorlage].map(func(b: Dictionary) -> Array: return [b.entlang_x, b.von, b.bis, b.lage, b.kappe, b.am_ende] + (b.glied as Kette.Glied).werte())
		if _gesetzt.get(block) == gesetzt:
			continue
		_gesetzt[block] = gesetzt
		if _objekte[block]:
			remove_child(_objekte[block])
			_objekte[block].queue_free()
			_objekte[block] = null
		_treffbar.erase(block)
		if gemeint[block] or boegen[block]:
			if merke_treffbar:
				_treffbar[block] = gemeint[block].duplicate()
				for vorlage: Vorlage in boegen[block]:
					# Zum Bekleben genuegt das gerade Glied an derselben Stelle.
					_treffbar[block][vorlage] = _treffbar[block].get(vorlage, []) + boegen[block][vorlage].map(func(b: Dictionary) -> Transform3D: return b.lage)
			_objekte[block] = _baue_objekt_block(gemeint[block], boegen[block])
			add_child(_objekte[block], false, INTERNAL_MODE_BACK)


func _waehle_vorlage(typ: TerrainObjektTyp, zufall: int) -> Vorlage:
	var szene := typ.szenen[zufall % typ.szenen.size()]
	if szene == null:
		return null
	var vorlage := _hole_vorlage(szene)
	if typ.auto_kollision and not typ.schwimmt and typ.standort != TerrainObjektTyp.Standort.HANG_ANLIEGEND:
		vorlage.ergaenze_kollision(typ.art == TerrainObjektTyp.Art.KETTE)
	if vorlage.sichtweite != typ.sichtweite:
		vorlage.sichtweite = typ.sichtweite
		vorlage.stelle_blenden_ein(modell_details, weicher_uebergang)
	return vorlage


## Merkt ein Glied, das sich zwischen den Anteilen von und bis biegt. false, wenn das Modell gerade bleiben muss.
func _merke_bogen(gruppen: Dictionary, typ: TerrainObjektTyp, zufall: int, glied: Kette.Glied, von: float, bis: float, auflage: Callable) -> bool:
	var vorlage := _waehle_vorlage(typ, zufall)
	if vorlage == null:
		return false
	return _fuege_bogen_an(gruppen, typ, vorlage, glied, von, bis, auflage)


## Merkt ein rundes Ende. Liefert, welchen Anteil des Glieds es einnimmt, 0, wenn sich das Modell nicht biegen laesst.
func _merke_kappe(gruppen: Dictionary, typ: TerrainObjektTyp, zufall: int, glied: Kette.Glied, am_ende: bool, auflage: Callable) -> float:
	var vorlage := _waehle_vorlage(typ, zufall)
	var form := _biegbare_form(vorlage, _folgt_x(typ, vorlage)) if vorlage else null
	if form == null:
		return 0.0
	var meter := maxf(Vector2(glied.a.x, glied.a.z).distance_to(Vector2(glied.b.x, glied.b.z)), 0.01)
	var tief := minf(form.radius, meter * (0.3 if glied.rund_a and glied.rund_b else 0.5))
	var anteil := tief / meter
	_fuege_bogen_an(gruppen, typ, vorlage, glied, 1.0 - anteil if am_ende else 0.0, 1.0 if am_ende else anteil, auflage, tief, am_ende)
	return anteil


func _biegbare_form(vorlage: Vorlage, entlang_x: bool) -> Kette.Form:
	var schluessel := [vorlage, entlang_x]
	if not _biegbar.has(schluessel):
		_biegbar[schluessel] = Kette.bereite_vor(vorlage, entlang_x)
	return _biegbar[schluessel]


## "kappe" ist die Tiefe eines runden Endes, 0 fuer ein gewoehnliches Glied.
func _fuege_bogen_an(gruppen: Dictionary, typ: TerrainObjektTyp, vorlage: Vorlage, glied: Kette.Glied, von: float, bis: float, auflage: Callable, kappe := 0.0, am_ende := false) -> bool:
	var entlang_x := _folgt_x(typ, vorlage)
	var form := _biegbare_form(vorlage, entlang_x)
	if form == null:
		return false
	var enden := Kette.rahmen(glied, von, bis, 1)
	var a := Vector2(enden[0].x, enden[0].z)
	var b := Vector2(enden[4].x, enden[4].z)
	if not gruppen.has(vorlage):
		gruppen[vorlage] = []
	gruppen[vorlage].append({ form = form, glied = glied, von = von, bis = bis, entlang_x = entlang_x, kappe = kappe, am_ende = am_ende,
			lage = _lage_kette(vorlage, typ, (a + b) * 0.5, (b - a).angle(), a.distance_to(b), auflage) })
	return true


func _merke_objekt(gruppen: Dictionary, typ: TerrainObjektTyp, zufall: int, lage: Callable) -> void:
	var vorlage := _waehle_vorlage(typ, zufall)
	if vorlage == null:
		return
	if not gruppen.has(vorlage):
		gruppen[vorlage] = []
	gruppen[vorlage].append(lage.call(vorlage))


func _lage_einzeln(ort: Vector2, drehung: float, skala: float) -> Transform3D:
	# Tiefster Punkt unter dem Stamm, damit am Hang nichts schwebt.
	var h := daten.hoehe_bei(ort)
	for ab: Vector2 in [Vector2(0.25, 0), Vector2(-0.25, 0), Vector2(0, 0.25), Vector2(0, -0.25)]:
		h = minf(h, daten.hoehe_bei(ort + ab))
	return Transform3D(Basis(Vector3.UP, drehung).scaled(Vector3.ONE * skala), Vector3(ort.x, h, ort.y))


## Dreht ein Modell so, dass seine Rueckseite im Hang steckt. Auf ebenem Boden zeigt es irgendwohin.
func _lage_am_hang(ort: Vector2, drehung: float, skala: float, standort: TerrainObjektTyp.Standort) -> Transform3D:
	const EBEN := 0.97
	var n := daten.normale_um(ort, 0.3)
	var aufrecht := standort == TerrainObjektTyp.Standort.HANG_AUFRECHT
	var vorn := Vector3(n.x, 0, n.z).normalized()
	var schwenk := wrapf(drehung, -PI, PI) / PI * HANG_SCHWENK
	if n.y > EBEN:
		vorn = Vector3(cos(drehung), 0, sin(drehung))
		schwenk = 0.0
	if not aufrecht:
		# Entlang der Flaeche hinauf. Auf ebenem Boden gibt es kein Hinauf, dann zaehlt die Zufallsrichtung.
		var hinauf := (-vorn - n * n.dot(-vorn)).normalized()
		vorn = n
		var flach := Basis(hinauf.cross(n), hinauf, n)
		return Transform3D(Basis(n, schwenk * 0.6) * flach.scaled(Vector3.ONE * skala), Vector3(ort.x, _gezeichnete_hoehe(ort), ort.y))
	var lage := Basis(Vector3.UP.cross(vorn), Vector3.UP, vorn)
	return Transform3D(Basis(Vector3.UP, schwenk) * lage.scaled(Vector3.ONE * skala), Vector3(ort.x, _gezeichnete_hoehe(ort), ort.y))


## Worauf ein Objekt liegt: auf dem Grund oder knapp ueber dem Wasser.
func _auflage(ort: Vector2, schwimmt: bool) -> float:
	var h := daten.hoehe_bei(ort)
	return maxf(h, daten.wasser_bei(ort) + 0.2) if schwimmt else h


## Die Auflage fuer Bruecken: Jede spannt sich von einem Ende zum anderen, in der Mitte um die Woelbung hoeher. Ragt der Boden
## dazwischen darueber hinaus, liegt sie auf ihm.
func _spanne(typ: TerrainObjektTyp, liste: PackedFloat32Array) -> Callable:
	var bruecken: Array[PackedVector2Array] = []
	for i in range(0, liste.size(), TerrainDaten.SCHRITT):
		var ort := Vector2(liste[i], liste[i + 1])
		var halb := Vector2.from_angle(liste[i + 2]) * liste[i + 4] * 0.5
		var hier := PackedVector2Array([ort - halb, ort + halb])
		# Haengt das Glied an vorhandenen Bruecken, werden sie zusammen eine. Es kann auch zwei verbinden.
		for k in range(bruecken.size() - 1, -1, -1):
			var verbunden := _fuege_an(bruecken[k], hier)
			if verbunden:
				hier = verbunden
				bruecken.remove_at(k)
		bruecken.append(hier)
	var hoehen: Array[PackedFloat32Array] = []
	for b in bruecken:
		var weg := PackedFloat32Array([0.0])
		for k in range(1, b.size()):
			weg.append(weg[-1] + b[k].distance_to(b[k - 1]))
		var von := _auflage(b[0], typ.schwimmt)
		var bis := _auflage(b[-1], typ.schwimmt)
		var hoch := PackedFloat32Array()
		for k in b.size():
			var t := weg[k] / maxf(weg[-1], 0.01)
			hoch.append(maxf(lerpf(von, bis, t) + 4.0 * t * (1.0 - t) * weg[-1] * typ.woelbung, _auflage(b[k], typ.schwimmt)))
		hoehen.append(hoch)
	return func(ort: Vector2) -> float:
		var naechste := INF
		var aus := 0.0
		for nr in bruecken.size():
			var b := bruecken[nr]
			for k in range(1, b.size()):
				var am := Geometry2D.get_closest_point_to_segment(ort, b[k - 1], b[k])
				var ab := am.distance_squared_to(ort)
				if ab < naechste:
					naechste = ab
					aus = lerpf(hoehen[nr][k - 1], hoehen[nr][k], b[k - 1].distance_to(am) / maxf(b[k - 1].distance_to(b[k]), 0.001))
		return aus


## Haengt zwei Verlaeufe aneinander, wenn sich ihre Enden treffen. Leer, wenn nicht.
static func _fuege_an(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	for wende_a: bool in [false, true]:
		for wende_b: bool in [false, true]:
			var vorn := a.duplicate()
			var hinten := b.duplicate()
			if wende_a: vorn.reverse()
			if wende_b: hinten.reverse()
			if vorn[-1].distance_to(hinten[0]) <= Kette.TREFFER:
				return vorn + hinten.slice(1)
	return PackedVector2Array()


func _lage_kette(vorlage: Vorlage, typ: TerrainObjektTyp, ort: Vector2, drehung: float, meter: float, auflage := Callable()) -> Transform3D:
	if auflage.is_null():
		auflage = _auflage.bind(typ.schwimmt)
	var entlang_x := _folgt_x(typ, vorlage)
	var laenge := maxf(vorlage.masse.size.x if entlang_x else vorlage.masse.size.z, 0.1)
	var halb := Vector2.from_angle(drehung) * meter * 0.5
	var a := ort - halb
	var b := ort + halb
	var von := Vector3(a.x, auflage.call(a), a.y)
	var bis := Vector3(b.x, auflage.call(b), b.y)
	var weg := bis - von
	var streckung := weg.length() / laenge
	var d := weg.normalized()
	var seite := Vector3.UP.cross(d).normalized()
	# Senkrechte Ketten werden geschert: Die Unterkante folgt dem Hang, die Fugen bleiben geschlossen.
	var oben := Vector3.UP if typ.senkrecht else d.cross(seite)
	var basis_ := Basis(d * streckung, oben, -seite) if entlang_x else Basis(seite, oben, d * streckung)
	var mitte := vorlage.masse.get_center()
	var ausgleich := Vector3(mitte.x, 0, 0) if entlang_x else Vector3(0, 0, mitte.z)
	return Transform3D(basis_, (von + bis) * 0.5 - basis_ * ausgleich)


func _baue_objekt_block(gruppen: Dictionary, boegen := {}) -> Node3D:
	var block := Node3D.new()
	var koerper: StaticBody3D
	for vorlage: Vorlage in boegen:
		# Runde Enden sind viel staerker gebogen. Fuer sich gezeichnet, halten sie die LOD-Stufen der Reihe nicht auf.
		for rund: bool in [false, true]:
			var hier: Array = boegen[vorlage].filter(func(b: Dictionary) -> bool: return (b.kappe > 0.0) == rund)
			if hier:
				_biege_glieder(block, vorlage, hier)
		if not _braucht_kollision():
			continue
		for f in vorlage.formen.size():
			if koerper == null:
				koerper = _neuer_koerper()
				block.add_child(koerper)
			for bogen: Dictionary in boegen[vorlage]:
				_fuege_gebogene_form_hinzu(koerper, vorlage, f, bogen)
	for vorlage: Vorlage in gruppen:
		var lagen: Array = gruppen[vorlage]
		for m in vorlage.meshes.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = vorlage.meshes[m]
			mm.instance_count = lagen.size()
			for i in lagen.size():
				mm.set_instance_transform(i, lagen[i] * vorlage.mesh_lagen[m])
			var anzeige := MultiMeshInstance3D.new()
			anzeige.multimesh = mm
			anzeige.lod_bias = modell_details
			anzeige.layers |= Aufkleber.EBENE
			if vorlage.sichtweite > 0.0:
				anzeige.visibility_range_end = vorlage.sichtweite
				anzeige.visibility_range_end_margin = 4.0
			block.add_child(anzeige)
			if vorlage.stufen:
				_fuege_stufen_an(anzeige, vorlage.stufen[m], vorlage.sichtweite, _kopiere_multimesh.bind(mm))
		if not _braucht_kollision():
			continue
		for f in vorlage.formen.size():
			if koerper == null:
				koerper = _neuer_koerper()
				block.add_child(koerper)
			for lage: Transform3D in lagen:
				_fuege_form_hinzu(koerper, vorlage.formen[f], lage * vorlage.form_lagen[f])
	return block


## Dieselben Kopien an denselben Stellen, aber mit dem Mesh dieser Stufe.
func _kopiere_multimesh(stufe: Dictionary, vorbild: MultiMesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = vorbild.use_custom_data
	mm.mesh = stufe.mesh
	mm.instance_count = vorbild.instance_count
	var puffer := vorbild.buffer
	if puffer:
		mm.buffer = puffer
	else: # Ohne Bildausgabe, etwa auf einem Server, gibt es keinen Puffer.
		for i in vorbild.instance_count:
			mm.set_instance_transform(i, vorbild.get_instance_transform(i))
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	return m


## Zeichnet alle gebogenen Glieder eines Modells in einem Rutsch.
func _biege_glieder(block: Node3D, vorlage: Vorlage, boegen: Array) -> void:
	var form: Kette.Form = boegen[0].form
	var fehlt := []
	for b: Dictionary in boegen:
		b.schluessel = [vorlage, b.entlang_x, b.von, b.bis, b.kappe, b.am_ende] + (b.glied as Kette.Glied).werte()
		if not _gebogen.has(b.schluessel):
			_gebogen[b.schluessel] = []
			fehlt.append(b)
	if fehlt:
		# Jedes Glied rechnet fuer sich, das verteilt sich gut auf alle Prozessorkerne.
		var fertig := []
		fertig.resize(fehlt.size())
		var rechne := func(i: int) -> void:
			var b: Dictionary = fehlt[i]
			if b.kappe > 0.0:
				var rund := Kette.kappe(b.glied, b.von if b.am_ende else b.bis, b.am_ende, b.kappe, form.radius, form.stuecke)
				fertig[i] = [form.flaechen.map(func(teil: Dictionary) -> Array: return Kette.biege(teil, rund, true)), b.kappe]
				return
			var stellen := Kette.rahmen(b.glied, b.von, b.bis, form.stuecke)
			fertig[i] = [form.flaechen.map(func(teil: Dictionary) -> Array: return Kette.biege(teil, stellen)), Kette.woelbung(stellen)]
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(rechne, fehlt.size(), -1, true))
		for i in fehlt.size():
			_gebogen[fehlt[i].schluessel] = fertig[i]
	# In den einfachen Stufen ist jedes Glied gerade. Sie duerfen erst greifen, wenn auch das nicht mehr auffaellt.
	var woelbung := 0.0
	for b: Dictionary in boegen:
		woelbung = maxf(woelbung, _gebogen[b.schluessel][1])
	var mesh := ArrayMesh.new()
	var alle_felder := []
	var alle_lods := []
	for f in form.flaechen.size():
		var teil := form.flaechen[f]
		var felder := []
		felder.resize(Mesh.ARRAY_MAX)
		var punkte := PackedVector3Array()
		var normalen := PackedVector3Array()
		var tangenten := PackedFloat32Array()
		var ecken := PackedInt32Array()
		var vorlage_ecken: PackedInt32Array = teil.felder[Mesh.ARRAY_INDEX]
		var alte: Variant = teil.felder[Mesh.ARRAY_TANGENT]
		var vorlage_punkte: int = teil.felder[Mesh.ARRAY_VERTEX].size()
		for b: Dictionary in boegen:
			var ab := punkte.size()
			var gebogen: Array = _gebogen[b.schluessel][0][f]
			punkte.append_array(gebogen[0])
			normalen.append_array(gebogen[1])
			for i in (gebogen[2] as PackedVector3Array).size():
				var t: Vector3 = gebogen[2][i]
				tangenten.append_array(PackedFloat32Array([t.x, t.y, t.z, alte[i * 4 + 3]]))
			for e in vorlage_ecken:
				ecken.append(ab + e)
			for was: int in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				if teil.felder[was] != null:
					if felder[was] == null:
						felder[was] = teil.felder[was].duplicate()
					else:
						felder[was].append_array(teil.felder[was])
		felder[Mesh.ARRAY_VERTEX] = punkte
		felder[Mesh.ARRAY_INDEX] = ecken
		if normalen:
			felder[Mesh.ARRAY_NORMAL] = normalen
		if tangenten:
			felder[Mesh.ARRAY_TANGENT] = tangenten
		var lods := {}
		for abweichung: float in teil.lods:
			var stufe: PackedInt32Array = teil.lods[abweichung]
			var alle := PackedInt32Array()
			for k in boegen.size():
				var ab := k * vorlage_punkte
				for e in stufe:
					alle.append(ab + e)
			lods[abweichung + woelbung] = alle
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder, [], lods)
		alle_felder.append(felder)
		alle_lods.append(lods)
		mesh.surface_set_material(f, vorlage.meshes[teil.mesh].surface_get_material(teil.flaeche))
	var anzeige := MeshInstance3D.new()
	anzeige.mesh = mesh
	anzeige.lod_bias = modell_details
	anzeige.layers |= Aufkleber.EBENE
	if vorlage.sichtweite > 0.0:
		anzeige.visibility_range_end = vorlage.sichtweite
		anzeige.visibility_range_end_margin = 4.0
	block.add_child(anzeige)
	if vorlage.stufen and vorlage.stufen.all(func(l: Array) -> bool: return not l.is_empty()):
		_fuege_stufen_an(anzeige, _stufen_im_bogen(vorlage, mesh, alle_felder, alle_lods), vorlage.sichtweite, func(s: Dictionary) -> MeshInstance3D:
			var m := MeshInstance3D.new()
			m.mesh = s.mesh
			return m)


func _stufen_im_bogen(vorlage: Vorlage, mesh: ArrayMesh, felder: Array, lods: Array) -> Array:
	var volle := felder.map(func(f: Array) -> PackedInt32Array: return f[Mesh.ARRAY_INDEX])
	var schwellen := Blende.waehle(lods, volle)
	var aus := []
	# Gerundet, damit sich viele Boegen dieselben Materialien teilen.
	var weit := func(k: int) -> float: return ceilf(schwellen[k] * Blende.PIXEL / 4.0) * 4.0 if k < schwellen.size() else 0.0
	for k in schwellen.size():
		var teil := ArrayMesh.new()
		for i in felder.size():
			var f: Array = felder[i].duplicate()
			f[Mesh.ARRAY_INDEX] = Blende.ecken_bei(lods[i], volle[i], schwellen[k])
			teil.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f)
			teil.surface_set_material(i, vorlage.blend_material(mesh.surface_get_material(i), weit.call(k), weit.call(k + 1)))
		aus.append({ mesh = teil, von = weit.call(k), bis = weit.call(k + 1) })
	vorlage.stelle_blenden_ein(modell_details, weicher_uebergang)
	return aus


## Boxen folgen der Kurve in kurzen Stuecken. Andere Formen lassen sich nicht biegen und bleiben gerade.
func _fuege_gebogene_form_hinzu(koerper: StaticBody3D, vorlage: Vorlage, f: int, bogen: Dictionary) -> void:
	var box := vorlage.formen[f] as BoxShape3D
	var lage := vorlage.form_lagen[f]
	if bogen.kappe > 0.0:
		if f == 0: # Ein Zylinder rundet das Ende auch fuer die Figur.
			var masse := AABB(lage.origin - box.size * 0.5, box.size) if box and lage.basis.is_equal_approx(Basis.IDENTITY) else vorlage.masse
			var zylinder := CylinderShape3D.new()
			zylinder.radius = minf(bogen.kappe, (masse.size.z if bogen.entlang_x else masse.size.x) * 0.5)
			zylinder.height = masse.size.y
			var r := Kette.rahmen(bogen.glied, bogen.von if bogen.am_ende else bogen.bis, bogen.von if bogen.am_ende else bogen.bis, 1)
			_fuege_form_hinzu(koerper, zylinder, Transform3D(Basis.IDENTITY, r[0] + Vector3.UP * masse.get_center().y))
		return
	var kruemmung: float = (bogen.glied as Kette.Glied).kruemmung() * (bogen.bis - bogen.von)
	if box == null or kruemmung < 0.15 or not lage.basis.is_equal_approx(Basis.IDENTITY):
		_fuege_form_hinzu(koerper, vorlage.formen[f], bogen.lage * lage)
		return
	var achse := 0 if bogen.entlang_x else 2
	var anfang := vorlage.masse.position[achse]
	var lang := maxf(vorlage.masse.size[achse], 0.1)
	var stuecke := clampi(ceili(kruemmung / 0.2), 2, 5)
	for k in stuecke:
		var von: float = (lage.origin[achse] + box.size[achse] * (k / float(stuecke) - 0.5) - anfang) / lang
		var bis: float = von + box.size[achse] / stuecke / lang
		var r := Kette.rahmen(bogen.glied, lerpf(bogen.von, bogen.bis, von), lerpf(bogen.von, bogen.bis, bis), 2)
		var vorn := (r[8] - r[0]).normalized()
		var seite := Vector3.UP.cross(vorn).normalized()
		var oben: Vector3 = Vector3.UP if (bogen.glied as Kette.Glied).senkrecht else vorn.cross(seite)
		var gross := box.size
		gross[achse] = r[0].distance_to(r[8]) + 0.04
		var stueck := BoxShape3D.new()
		stueck.size = gross
		var quer := -lage.origin.z if bogen.entlang_x else lage.origin.x
		_fuege_form_hinzu(koerper, stueck, Transform3D(Basis(vorn, oben, -seite) if bogen.entlang_x else Basis(seite, oben, vorn), r[4] + seite * quer + oben * lage.origin.y))


func _fuege_form_hinzu(koerper: StaticBody3D, form: Shape3D, lage: Transform3D) -> void:
	var skala := lage.basis.get_scale()
	var box := form as BoxShape3D
	if box:
		# Ungleich skalierte Formen mag die Physik nicht, darum die Box selbst anpassen.
		var mass := (box.size * skala).snappedf(0.01)
		if not _boxen.has(mass):
			var neu := BoxShape3D.new()
			neu.size = mass
			_boxen[mass] = neu
		form = _boxen[mass]
		lage.basis = lage.basis.orthonormalized()
	elif not is_equal_approx(skala.x, skala.y) or not is_equal_approx(skala.y, skala.z):
		lage.basis = lage.basis.orthonormalized()
	var besitzer := koerper.create_shape_owner(koerper)
	koerper.shape_owner_set_transform(besitzer, lage)
	koerper.shape_owner_add_shape(besitzer, form)

#endregion

#region Gemeinsame Bausteine

static func _erzeuge_gemeinsames() -> void:
	if _gras_mesh:
		return
	_gras_mesh = _baue_grasbueschel()
	var rauschen := FastNoiseLite.new()
	rauschen.seed = 7
	rauschen.frequency = 0.03
	rauschen.fractal_octaves = 4
	var bild := rauschen.get_seamless_image(256, 256)
	bild.generate_mipmaps()
	_rauschen = ImageTexture.create_from_image(bild)


## Ein flaches Gitter von einem Block Groesse mit herabhaengender Schuerze gegen Ritzen.
## Mit "mitte" bekommt jede Zelle einen Punkt in der Mitte. Der Shader legt ihn auf die passendere Diagonale, so
## verlaufen Klippen in allen Richtungen gleich glatt.
static func _baue_gitter(kante: int, zelle: float, mitte := false) -> ArrayMesh:
	var n := roundi(kante / zelle) + 1
	var punkte := PackedVector3Array()
	var indizes := PackedInt32Array()
	for z in n:
		for x in n:
			punkte.append(Vector3(x * zelle, 0, z * zelle))
	for z in n - 1:
		for x in n - 1:
			var i := z * n + x
			if mitte:
				var m := punkte.size()
				punkte.append(Vector3(x + 0.5, 0, z + 0.5) * zelle)
				indizes.append_array(PackedInt32Array([i, i + 1, m, i + 1, i + n + 1, m, i + n + 1, i + n, m, i + n, i, m]))
			else:
				indizes.append_array(PackedInt32Array([i, i + 1, i + n, i + 1, i + n + 1, i + n]))
	# Rand im Uhrzeigersinn (von oben gesehen) umlaufen.
	var rand := PackedInt32Array()
	for x in n - 1: rand.append(x)
	for z in n - 1: rand.append(z * n + n - 1)
	for x in range(n - 1, 0, -1): rand.append((n - 1) * n + x)
	for z in range(n - 1, 0, -1): rand.append(z * n)
	var unten := punkte.size()
	for i in rand:
		punkte.append(punkte[i] + Vector3.DOWN * SCHUERZE)
	for k in rand.size():
		var k2 := (k + 1) % rand.size()
		indizes.append_array(PackedInt32Array([rand[k], unten + k, rand[k2], rand[k2], unten + k, unten + k2]))
	var felder := []
	felder.resize(Mesh.ARRAY_MAX)
	felder[Mesh.ARRAY_VERTEX] = punkte
	felder[Mesh.ARRAY_INDEX] = indizes
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder)
	return mesh


## Ein Bueschel aus sieben Halmen. UV.y laeuft vom Fuss (0) zur Spitze (1).
static func _baue_grasbueschel() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zufall := RandomNumberGenerator.new()
	zufall.seed = 3
	for i in HALME_JE_MODELL:
		var winkel := i * TAU / HALME_JE_MODELL + zufall.randf() * 0.5
		var aussen := Vector3(cos(winkel), 0, sin(winkel))
		var quer := aussen.cross(Vector3.UP) * 0.055
		var fuss := aussen * (0.05 + zufall.randf() * 0.2)
		var hoch := 0.6 + zufall.randf() * 0.3
		var mitte := fuss + aussen * 0.07 + Vector3.UP * hoch * 0.55
		var spitze := fuss + aussen * (0.2 + zufall.randf() * 0.1) + Vector3.UP * hoch
		# Die Breite steht extra, erst der Shader zieht den Halm auseinander. So laesst sie sich fuer jedes Bueschel einstellen.
		for p: Array in [[fuss, 0.0, -1.0], [fuss, 0.0, 1.0], [mitte, 0.55, -0.8], [mitte, 0.55, -0.8], [fuss, 0.0, 1.0], [mitte, 0.55, 0.8], [mitte, 0.55, -0.8], [mitte, 0.55, 0.8], [spitze, 1.0, 0.0]]:
			st.set_normal(Vector3.UP)
			# In dieser Reihenfolge fallen Halme weg, reihum statt von einer Seite.
			st.set_uv(Vector2(i * 3 % HALME_JE_MODELL + 0.5, p[1]))
			st.set_uv2(Vector2(quer.x, quer.z) * p[2])
			st.add_vertex(p[0])
	st.index()
	return st.commit()

#endregion

#region Editor

## Zeigt den Pinselkreis an einer lokalen Stelle. Radius 0 blendet ihn aus. Mit "halb" ist es stattdessen eine Flaeche mit
## diesen halben Kantenlaengen, rund oder eckig.
func zeige_pinsel(ort: Vector2, radius: float, eckig: bool, farbe: Color, neigung := Vector2(0.0, 90.0), halb := Vector2.ZERO) -> void:
	if _material:
		_material.set_shader_parameter(&"pinsel_halb", halb)
		_material.set_shader_parameter(&"pinsel", Vector4(ort.x + daten.groesse * 0.5, ort.y + daten.groesse * 0.5, radius, 1.0 if eckig else 0.0))
		_material.set_shader_parameter(&"pinsel_farbe", farbe)
		_material.set_shader_parameter(&"pinsel_neigung", neigung)


## Hoehenlinien alle so viele Meter, 0 blendet sie aus. Nur fuer den Editor.
func zeige_hoehenlinien(abstand: float) -> void:
	if _material:
		_material.set_shader_parameter(&"hoehenlinien", abstand)


## Zeigt im Editor vorab, was der Pinsel mit einer Form aus dem Boden macht. Ohne "form" verschwindet die Vorschau.
## "form" muss schon verkleinert sein, "hub" ist die Hoehe des Stempels. 0 oder weniger faerbt nur den Boden ein.
func zeige_form(ort: Vector2, radius: float, form: Texture2D, drehung := 0.0, hub := 0.0, grenze := INF, farbe := Color.WHITE) -> void:
	if form == null or _textur_h == null:
		if is_instance_valid(_formvorschau):
			_formvorschau.visible = false
		return
	if not is_instance_valid(_formvorschau):
		_formvorschau = MeshInstance3D.new()
		_formvorschau.mesh = PlaneMesh.new()
		_formvorschau.material_override = ShaderMaterial.new()
		(_formvorschau.material_override as ShaderMaterial).shader = preload("shader/pinselform.gdshader")
		_formvorschau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_formvorschau, false, Node.INTERNAL_MODE_BACK)
	_formvorschau.visible = true
	var zellen := ceili(radius * 2.0 / ZELLE) + 2
	var mesh := _formvorschau.mesh as PlaneMesh
	if mesh.subdivide_width != zellen - 1:
		mesh.size = Vector2.ONE * zellen * ZELLE
		mesh.subdivide_width = zellen - 1
		mesh.subdivide_depth = zellen - 1
	var weit := daten.groesse * 0.5
	_formvorschau.custom_aabb = AABB(Vector3(-weit, -10000.0, -weit), Vector3(weit * 2.0, 20000.0, weit * 2.0))
	var m := _formvorschau.material_override as ShaderMaterial
	var werte := { hoehenkarte = _textur_h, form = form, punkte = daten.punkte(), zelle = ZELLE, ort = ort + Vector2.ONE * weit, radius = radius, drehung = drehung, hub = hub, grenze = minf(grenze, 1e9), farbe = farbe }
	for was: StringName in werte:
		m.set_shader_parameter(was, werte[was])


## Zeigt vorab, wie ein einzelnes Objekt an dieser Stelle steht. Ohne "typ" verschwindet es.
func zeige_objekt(typ: TerrainObjektTyp, ort := Vector2.ZERO, drehung := 0.0, skala := 1.0, zufall := 0) -> void:
	var vorlage := _waehle_vorlage(typ, zufall) if typ and typ.szenen else null
	if is_instance_valid(_objektvorschau) and (vorlage == null or _objektvorschau.get_meta(&"vorlage") != vorlage):
		_objektvorschau.queue_free()
		_objektvorschau = null
	if vorlage == null:
		return
	if not is_instance_valid(_objektvorschau):
		_objektvorschau = Node3D.new()
		_objektvorschau.set_meta(&"vorlage", vorlage)
		for i in vorlage.meshes.size():
			var m := MeshInstance3D.new()
			m.mesh = vorlage.meshes[i]
			m.transform = vorlage.mesh_lagen[i]
			m.transparency = 0.35
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_objektvorschau.add_child(m)
		add_child(_objektvorschau, false, Node.INTERNAL_MODE_BACK)
	_objektvorschau.transform = _lage_am_hang(ort, drehung, skala, typ.standort) if typ.am_hang() else _lage_einzeln(ort, drehung, skala)


## Stellt einen Ausschnitt wieder her (Rueckgaengig und Wiederholen).
func wende_an(zustand: Dictionary) -> void:
	daten.schreibe(zustand)
	if zustand.has("groesse"):
		baue_neu()
		return
	var ebenen := 0
	if zustand.has("hoehen"): ebenen |= TerrainDaten.Ebene.HOEHE
	if zustand.has("boden_a"): ebenen |= TerrainDaten.Ebene.BODEN | TerrainDaten.Ebene.GRAS
	if zustand.has("objekte"):
		ebenen |= TerrainDaten.Ebene.OBJEKTE
		_nutze_eigene_typen()
	if zustand.has("wasser"): ebenen |= TerrainDaten.Ebene.WASSER
	if zustand.has("zonen"): ebenen |= TerrainDaten.Ebene.ZONEN
	if zustand.has("gebiete"): ebenen |= TerrainDaten.Ebene.GEBIETE
	if zustand.has("toenung"): ebenen |= TerrainDaten.Ebene.FARBE
	if zustand.has("aufkleber"):
		ebenen |= TerrainDaten.Ebene.AUFKLEBER
		_nutze_eigene_typen()
	if zustand.has("foliage"):
		ebenen |= TerrainDaten.Ebene.FOLIAGE
		_nutze_eigene_typen()
	aktualisiere(zustand.bereich, ebenen)


## Das Terrain derselben Szene, das an dieser Seite anliegt: { terrain, laengs, hoehe } oder {}.
func nachbar_an(seite: TerrainDaten.Seite) -> Dictionary:
	var alle := nachbarn_an(seite)
	return alle[0] if alle else {}


## An einer grossen Karte koennen mehrere kleine nebeneinander liegen.
func nachbarn_an(seite: TerrainDaten.Seite) -> Array[Dictionary]:
	var aus: Array[Dictionary] = []
	var weg := TerrainDaten.aussen(seite)
	for anderes: Node in get_tree().get_nodes_in_group(&"terrain_welt_editor"):
		var t := anderes as TerrainWelt
		if t == self or t == null or t.daten == null or not (t.owner == owner or t.owner == self or t == owner):
			continue
		var ab := t.global_position - global_position
		var quer := ab.x * weg.x + ab.z * weg.y
		var laengs := ab.x if weg.x == 0 else ab.z
		var soll := (daten.groesse + t.daten.groesse) * 0.5
		if absf(quer - soll) < 0.1 and absf(laengs) < soll - 1.0:
			aus.append({ terrain = t, laengs = roundi(laengs / ZELLE), hoehe = ab.y })
	return aus


## Diese Karte und alle, die mit ihr zusammenhaengen, die naechsten zuerst. 0: so viele es gibt.
func zusammenhang(hoechstens := 0) -> Array[TerrainWelt]:
	var aus: Array[TerrainWelt] = [self]
	var i := 0
	while i < aus.size():
		for seite: TerrainDaten.Seite in 4:
			for n in aus[i].nachbarn_an(seite):
				var t: TerrainWelt = n.terrain
				# Benutzen zwei dieselbe Karte, wuerden sie sich gegenseitig ueberschreiben. Gedrehte haben kein gemeinsames Raster.
				if aus.any(func(da: TerrainWelt) -> bool: return da == t or da.daten == t.daten) or not t.global_basis.is_equal_approx(Basis.IDENTITY) or not global_basis.is_equal_approx(Basis.IDENTITY):
					continue
				if hoechstens and aus.size() >= hoechstens:
					return aus
				aus.append(t)
		i += 1
	return aus


func _speichere_karte() -> void:
	if daten == null or not Engine.is_editor_hint():
		return
	if aussehen and aussehen.geaendert and aussehen.resource_path.get_extension() == "tres":
		if ResourceSaver.save(aussehen) == OK:
			aussehen.geaendert = false
	var wurzel := owner if owner else self
	var szene := wurzel.scene_file_path
	var neu := daten.resource_path.is_empty() or daten.resource_path.contains("::")
	if not neu and not daten.geaendert:
		return
	var pfad := daten.resource_path
	if neu:
		var stamm := szene.get_basename() if szene else "res://" + String(wurzel.name).to_snake_case()
		pfad = stamm + "_karte.res"
		var nr := 2
		while FileAccess.file_exists(pfad) or ResourceLoader.exists(pfad):
			pfad = "%s_karte_%d.res" % [stamm, nr]
			nr += 1
	if daten.szene.is_empty():
		daten.szene = szene
	var fehler := ResourceSaver.save(daten, pfad, ResourceSaver.FLAG_COMPRESS)
	if fehler != OK:
		push_error("TerrainWelt: Karte konnte nicht gespeichert werden (%s): %s" % [pfad, error_string(fehler)])
		return
	daten.take_over_path(pfad)
	daten.geaendert = false


## Trennt die Karte von anderen Szenen. Beim naechsten Speichern entsteht eine eigene Datei.
func eigene_kopie() -> TerrainDaten:
	var kopie := TerrainDaten.new()
	kopie.fassung = daten.fassung
	kopie.angeschlossen = daten.angeschlossen
	kopie.schreibe(daten.gesamt())
	return kopie


func ist_geteilt() -> bool:
	if daten == null or not is_inside_tree():
		return false
	var wurzel := owner if owner else self
	if daten.szene and wurzel.scene_file_path and daten.szene != wurzel.scene_file_path and FileAccess.file_exists(daten.szene):
		return true
	for anderes: Node in get_tree().get_nodes_in_group(&"terrain_welt_editor"):
		if anderes != self and anderes.owner == owner and (anderes as TerrainWelt).daten == daten:
			return true
	return false


func _exit_tree() -> void:
	if _meer_lauf:
		_verwirf_messung()
		_meer_ganz = true
	if huegel_verdecken:
		_schalte_culling(true)


func _enter_tree() -> void:
	if _bereit and not Engine.is_editor_hint():
		Gebiete.stelle_bereit(self)
	if _bereit and huegel_verdecken:
		_schalte_culling()
	if Engine.is_editor_hint():
		add_to_group(&"terrain_welt_editor")
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	if ist_geteilt():
		return ["Diese Karte wird auch an anderer Stelle benutzt. Änderungen wirken sich dort ebenfalls aus. Klicke links in der Werkzeugleiste auf „Eigene Kopie“."]
	return []

#endregion
