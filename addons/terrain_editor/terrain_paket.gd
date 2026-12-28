@tool
extends RefCounted
## Verpackt Karten fuer den Web-Editor und liest zurueck, was von dort kommt.
##
## Hin gehen bis zu vier zusammenhaengende Karten, ihr Aussehen und alle Typen. Eigene Texturen reisen als kleine Bilder
## mit, eigene Modelle nur als Box in ihrer Groesse. Die iPad-App bekommt beides vollstaendig ueber ein Lager, siehe
## terrain_lager.gd, und merkt es sich. Zurueck kommen nur die Karten, die sich geaendert haben. Zu welchem
## Typ etwas gehoert, sagt ein Schluessel, meist der Dateipfad.
## Zurueck kommen reine Zahlen und Texte, nie Ressourcen: In denen koennten Skripte stecken, die der Editor ausfuehrt.

const Vorschau := preload("terrain_vorschau.gd")
const Import := preload("terrain_import.gd")
const Lager := preload("terrain_lager.gd")
const Szene := preload("terrain_szene.gd")
const PROTOKOLL := 6 ## Erhoehen, wenn sich der Aufbau aendert. Webseite und Addon muessen dieselbe Zahl haben.
const KENNUNG := "GTE"
const HOECHSTENS := 4 ## So viele Karten auf einmal schafft ein Tablet noch.
const MAX_ENTPACKT := 256 * 1024 * 1024
const ADDON := "res://addons/terrain_editor/"
const BODEN_KANTE := 1024 ## Kantenlaenge verschickter Bodentexturen.
const AUFKLEBER_KANTE := 512
const FOLIAGE_KANTE := 256
const LISTEN: Array[StringName] = [&"typen", &"foliage_typen", &"aufkleber_typen", &"gras_typen"]
## Alles aus TerrainDaten, was der Web-Editor aendern kann. Gebiete und Spawn-Zonen bleiben in Godot.
const FELDER: Array[StringName] = [
	&"fassung", &"groesse", &"angeschlossen", &"hoehen", &"boden_a", &"boden_b", &"boden_c", &"boden_d", &"boden_e", &"boden_f", &"hang_art", &"hang_deckung", &"gras_form", &"gras_art",
	&"objekte", &"wasser", &"wasser_soll", &"wasser_art", &"stroemung_x", &"stroemung_z", &"faelle", &"toenung", &"aufkleber", &"foliage",
]
## Aus Pruefsummen gebaute Texturen und Szenen. Holt die App dieselbe Karte noch einmal, bleiben es dieselben, und nichts
## muss neu vorbereitet werden.
static var _gebaut := {}

const BOXFARBE := Color(0.72, 0.68, 0.62)


#region Godot -> Web

## Alles, was der Web-Editor braucht. "welten" sind { terrain, name, karte, ort }: "karte" ist die Kennung, unter der sie
## zurueckkommt, "ort" ihr Platz neben den anderen. "formen" sind eigene Pinselformen: Name -> Bild.
## Mit einem Lager stehen darin statt Bildern und Boxen nur Pruefsummen, "teile" nennt alle mit ihrer Groesse.
## "objekte" sind die aus der Szene, siehe terrain_szene.gd. Der Browser hebt keine Teile auf, mit "am_stueck" reisen sie im
## Paket mit.
static func packe(welten: Array[Dictionary], formen := {}, lager: Lager = null, objekte := [], am_stueck := false) -> PackedByteArray:
	var daten: Array[TerrainDaten] = []
	var karten := []
	var aussehen := [] ## Meist haben alle dasselbe, das reist dann nur einmal.
	for w in welten:
		var t: TerrainWelt = w.terrain
		daten.append(t.daten)
		if not aussehen.has(t.aussehen):
			aussehen.append(t.aussehen)
		karten.append({ name = w.name, karte = w.karte, ort = w.ort, stand = stand(t.daten), inhalt = _lies_karte(t.daten), aussehen = aussehen.find(t.aussehen) })
	var t: TerrainWelt = welten[0].terrain
	var typen := alle_typen(daten)
	var bilder := {}
	for schluessel: String in formen:
		bilder[schluessel] = _packe_bild(formen[schluessel], 128, true)
	var inhalt := {
		protokoll = PROTOKOLL, karten = karten, objekte = objekte, aussehen = aussehen.map(_packe_aussehen.bind(lager)), formen = bilder,
		typen = _packe_typen(typen[0], func(typ: TerrainObjektTyp) -> Dictionary: return { boxen = _modelle(t, typ.szenen, lager), vorschau = _packe_bild(Vorschau.bild_von(typ), 72, true) }),
		foliage_typen = _packe_typen(typen[1], func(typ: TerrainFoliageTyp) -> Dictionary: return { boxen = _modelle(t, typ.modelle, lager), bilder = _packe_bilder(typ.bilder, FOLIAGE_KANTE, lager) }),
		aufkleber_typen = _packe_typen(typen[2], func(typ: TerrainAufkleberTyp) -> Dictionary: return { bilder = _packe_bilder(typ.bilder, AUFKLEBER_KANTE, lager) }),
		gras_typen = _packe_typen(typen[3], func(typ: TerrainGrasTyp) -> Dictionary: return { boxen = _modelle(t, typ.modelle, lager), bilder = _packe_bilder(typ.bilder, FOLIAGE_KANTE, lager), vorschau = _packe_bild(Vorschau.bild_von(typ), 72, true) }),
		ausgeblendet = PackedStringArray(Import.ausgeblendet.keys().filter(func(s: String) -> bool: return not s.contains("://"))), # Boeden und Haenge. Typen fehlen einfach.
	}
	if lager:
		inhalt.teile = {}
		_sammle_teile(inhalt, lager, inhalt.teile)
		if am_stueck:
			inhalt.inhalte = {}
			for name_: String in inhalt.teile:
				inhalt.inhalte[name_] = lager.inhalt[name_]
	return _schreibe(inhalt)


## Alle Pruefsummen, die im Paket stehen, dazu die Bilder in den Modellen.
static func _sammle_teile(wert: Variant, lager: Lager, teile: Dictionary) -> void:
	if wert is String and wert.length() == 64 and lager.inhalt.has(wert) and not teile.has(wert):
		teile[wert] = lager.inhalt[wert].size()
		if lager.bilder_in.has(wert):
			_sammle_teile(lager.bilder_in[wert], lager, teile)
	elif wert is Array:
		for w: Variant in wert:
			_sammle_teile(w, lager, teile)
	elif wert is Dictionary:
		for k: Variant in wert:
			if wert[k] is String or wert[k] is Array or wert[k] is Dictionary:
				_sammle_teile(wert[k], lager, teile)


## Ist das ein Paket in dieser Fassung?
static func entpackbar(bytes: PackedByteArray) -> bool:
	return _lies(bytes).fehler == ""


## Welche Teile ein Paket fuer die App braucht: Pruefsumme -> Groesse.
static func teile_in(bytes: PackedByteArray) -> Dictionary:
	var p := _lies(bytes)
	return p.get("teile", {}) if not p.fehler and p.get("teile", {}) is Dictionary else {}


## Kurze Pruefsumme der Karte. Hat sie sich nicht geaendert, wurde in Godot nicht weitergemalt.
static func stand(d: TerrainDaten) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(_lies_karte(d)))
	return h.finish().hex_encode().left(24)


## Alle waehlbaren Typen und dazu die, die es nur auf diesen Karten gibt: je Liste aus LISTEN ein Verzeichnis Schluessel -> Typ.
## Mit "auch_versteckte" fuer den Rueckweg: Wer waehrenddessen etwas ausblendet, soll seine Karte trotzdem zurueckbekommen.
static func alle_typen(karten: Array[TerrainDaten], auch_versteckte := false) -> Array[Dictionary]:
	var aus: Array[Dictionary] = []
	for paar: Array in [[TerrainObjektTyp.MITGELIEFERT, TerrainObjektTyp.EIGENE, TerrainObjektTyp], [TerrainFoliageTyp.MITGELIEFERT, TerrainFoliageTyp.EIGENE, TerrainFoliageTyp],
			[TerrainAufkleberTyp.MITGELIEFERT, TerrainAufkleberTyp.EIGENE, TerrainAufkleberTyp], [TerrainGrasTyp.MITGELIEFERTES_GRAS, TerrainGrasTyp.EIGENES_GRAS, TerrainGrasTyp]]:
		var hier := {}
		for typ: Resource in lade_typen(paar[0], paar[1], paar[2], auch_versteckte):
			hier[schluessel_von(typ)] = typ
		for d in karten:
			for typ: Resource in d.get(LISTEN[aus.size()]):
				if typ:
					hier[schluessel_von(typ)] = typ
		aus.append(hier)
	return aus


## Mitgelieferte Typen, angepasste an ihrem Platz, ganz eigene dahinter.
static func lade_typen(mitgeliefert: String, eigene: String, klasse: Script, auch_versteckte := false) -> Array:
	var aus := []
	for ordner: String in [mitgeliefert, eigene]:
		if not DirAccess.dir_exists_absolute(ordner):
			continue
		# Im Export heissen die Dateien anders, list_directory nennt trotzdem die urspruenglichen Namen.
		for datei in ResourceLoader.list_directory(ordner):
			if datei.get_extension() != "tres" or not (auch_versteckte or Import.steht_zur_wahl(ordner.path_join(datei))):
				continue
			var typ := load(ordner.path_join(datei))
			if typ == null or not is_instance_of(typ, klasse):
				continue
			typ = typ.gueltige_fassung()
			if not aus.has(typ):
				aus.append(typ)
	return aus


## Im Web haben eigene Typen keinen Dateipfad, dort steht der Schluessel als Notiz dabei. Noch nie gespeicherte erkennt
## Godot an ihrer Nummer im Speicher, die auch auf mehreren Karten eindeutig ist.
static func schluessel_von(typ: Resource) -> String:
	if typ == null:
		return ""
	return typ.get_meta(&"schluessel", typ.resource_path if typ.resource_path else "karte:%d" % typ.get_instance_id())


static func _lies_karte(d: TerrainDaten) -> Dictionary:
	var aus := {}
	for feld in FELDER:
		aus[feld] = d.get(feld)
	for liste in LISTEN:
		var schluessel := PackedStringArray()
		for typ: Resource in d.get(liste):
			schluessel.append(schluessel_von(typ))
		aus[liste] = schluessel
	aus[&"linien"] = d.linien.map(func(l: TerrainLinie) -> Dictionary:
		var werte := _werte(l, true) if l else {}
		if l and l.typ:
			werte[&"typ"] = schluessel_von(l.typ) # Verweise reisen auch hier nur als Schluessel.
		return werte)
	return aus


## Einfache Eigenschaften einer Ressource, also alles ausser Verweisen auf andere.
static func _werte(r: Resource, mit_verzeichnissen := false) -> Dictionary:
	var aus := {}
	for p in r.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_STORAGE and p.type not in [TYPE_OBJECT, TYPE_ARRAY] and (p.type != TYPE_DICTIONARY or mit_verzeichnissen):
			aus[StringName(p.name)] = r.get(p.name)
	return aus


static func _packe_typen(typen: Dictionary, mehr: Callable) -> Array:
	var aus := []
	for schluessel: String in typen:
		var e := { schluessel = schluessel, name = typen[schluessel].name }
		if not schluessel.begins_with(ADDON) or schluessel.contains("::"):
			e.werte = _werte(typen[schluessel])
			e.merge(mehr.call(typen[schluessel]))
		aus.append(e)
	return aus


static func _packe_aussehen(quelle: TerrainAussehen, lager: Lager = null) -> Dictionary:
	var a := quelle if quelle else TerrainAussehen.new()
	var texturen := {}
	for i in TerrainAussehen.FEST:
		if a.lies(i, &"textur"):
			texturen[i] = _packe_boden(a, i, lager)
	for ab: Array in [[TerrainAussehen.FEST, a.eigene], [TerrainAussehen.HANG, a.eigene_haenge], [TerrainAussehen.HANG_ERSATZ, a.hang_ersatz]]:
		for i in ab[1].size():
			if ab[1][i]:
				texturen[ab[0] + i] = _packe_boden(a, ab[0] + i, lager)
	return { werte = _werte(a), boeden = texturen }


## Ein Boden mit eigener Textur. Das fertige Relief kommt mit, sonst muesste das Tablet es berechnen.
static func _packe_boden(a: TerrainAussehen, nr: int, lager: Lager = null) -> Dictionary:
	var textur: Texture2D = a.lies(nr, &"textur")
	var aus := { bild = lager.lege_bild(textur, BODEN_KANTE) if lager else _packe_bild(textur.get_image() if textur else null, BODEN_KANTE) }
	if a.eigener(nr):
		aus.werte = _werte(a.eigener(nr))
	if lager: # Die App hebt es auf, also lohnt es sich, ein fehlendes hier zu berechnen.
		var relief: String = lager.einmal(textur, "relief%d|%s|%s" % [nr, a.lies(nr, &"normalbild"), a.lies(nr, &"hoehenbild")], func() -> String: return lager.lege(TerrainWelt.packe_relief(a, nr)))
		if relief:
			aus.relief = relief
	elif a.reliefdaten.has(nr):
		aus.relief = a.reliefdaten[nr][1]
	return aus


static func _packe_bilder(texturen: Array[Texture2D], kante: int, lager: Lager = null) -> Array:
	if lager:
		return texturen.map(func(t: Texture2D) -> String: return lager.lege_bild(t, kante))
	return texturen.map(func(t: Texture2D) -> PackedByteArray: return _packe_bild(t.get_image() if t else null, kante))


static func _packe_bild(quelle: Image, kante: int, verlustfrei := false) -> PackedByteArray:
	if quelle == null or quelle.is_empty():
		return PackedByteArray()
	var bild := quelle.duplicate() as Image
	if bild.is_compressed() and bild.decompress() != OK:
		return PackedByteArray()
	bild.clear_mipmaps()
	var alpha := bild.detect_alpha() != Image.ALPHA_NONE
	bild.convert(Image.FORMAT_RGBA8 if alpha else Image.FORMAT_RGB8)
	var faktor := kante / float(maxi(bild.get_width(), bild.get_height()))
	if faktor < 1.0:
		bild.resize(maxi(roundi(bild.get_width() * faktor), 1), maxi(roundi(bild.get_height() * faktor), 1), Image.INTERPOLATE_LANCZOS)
	return bild.save_webp_to_buffer(not verlustfrei, 0.88)


## Mit Lager die Pruefsummen der Modelle, sonst ihre Boxen.
static func _modelle(t: TerrainWelt, szenen: Array[PackedScene], lager: Lager) -> Array:
	if lager == null:
		return _boxen(t, szenen)
	var aus := []
	for szene in szenen:
		var name_ := lager.lege_modell(szene) if szene else ""
		if name_:
			aus.append(name_)
		else:
			aus.append_array(_boxen(t, [szene] as Array[PackedScene]))
	return aus


## Je Modell seine Ausdehnung und Farbe.
static func _boxen(t: TerrainWelt, szenen: Array[PackedScene]) -> Array:
	var aus := []
	for szene in szenen:
		if szene == null:
			continue
		var vorlage := t._hole_vorlage(szene)
		var farbe := BOXFARBE
		for mesh: Mesh in vorlage.meshes:
			for i in mesh.get_surface_count():
				var m := mesh.surface_get_material(i) as BaseMaterial3D
				if m and m.albedo_texture == null and farbe == BOXFARBE:
					farbe = Color(m.albedo_color, 1.0)
		aus.append([vorlage.masse, farbe])
	return aus

#endregion

#region Im Web auspacken

## Liefert { fehler } oder dazu { karten, formen, typen, foliage_typen, aufkleber_typen, verzeichnis, ausgeblendet }. Je Karte
## { name, karte, ort, stand, daten, aussehen }. "teil" liefert in der App zu einer Pruefsumme ihren Inhalt.
static func entpacke(bytes: PackedByteArray, teil := Callable()) -> Dictionary:
	var p := _lies(bytes)
	if p.fehler:
		return p
	if not teil.is_valid() and p.get("inhalte") is Dictionary:
		var inhalte: Dictionary = p.inhalte
		teil = func(name_: String) -> PackedByteArray: return inhalte.get(name_, PackedByteArray())
	var texturen := _gebaut # Dasselbe Bild steckt oft in vielen Modellen.
	var textur := func(wert: Variant) -> Texture2D:
		if not wert is String:
			return _textur_aus(wert)
		if not texturen.has(wert):
			texturen[wert] = _textur_aus(teil.call(wert)) if wert and teil.is_valid() else null
		return texturen[wert]
	var modelle := func(liste: Array) -> Array[PackedScene]:
		var aus: Array[PackedScene] = []
		for e: Variant in liste:
			if e is String:
				if not _gebaut.has(e) and teil.is_valid():
					_gebaut[e] = Lager.baue_modell(teil.call(e), textur)
				if _gebaut.get(e):
					aus.append(_gebaut[e])
			else:
				aus.append_array(_baue_boxen([e]))
		return aus
	var bilder := func(liste: Array) -> Array[Texture2D]:
		var aus: Array[Texture2D] = []
		aus.assign(liste.map(textur))
		return aus
	var listen: Array[Dictionary] = [{}, {}, {}, {}]
	for e: Dictionary in p.typen:
		listen[0][e.schluessel] = _baue_typ(e, TerrainObjektTyp, func(typ: TerrainObjektTyp) -> void:
			typ.szenen = modelle.call(e.boxen)
			var bild := _bild_aus(e.vorschau)
			if bild:
				typ.set_meta(&"vorschaubild", bild))
	for e: Dictionary in p.foliage_typen:
		listen[1][e.schluessel] = _baue_typ(e, TerrainFoliageTyp, func(typ: TerrainFoliageTyp) -> void:
			typ.modelle = modelle.call(e.boxen)
			typ.bilder = bilder.call(e.bilder))
	for e: Dictionary in p.aufkleber_typen:
		listen[2][e.schluessel] = _baue_typ(e, TerrainAufkleberTyp, func(typ: TerrainAufkleberTyp) -> void: typ.bilder = bilder.call(e.bilder))
	for e: Dictionary in p.gras_typen:
		listen[3][e.schluessel] = _baue_typ(e, TerrainGrasTyp, func(typ: TerrainGrasTyp) -> void:
			typ.modelle = modelle.call(e.boxen)
			typ.bilder = bilder.call(e.bilder)
			var bild := _bild_aus(e.vorschau)
			if bild:
				typ.set_meta(&"vorschaubild", bild))
	var aussehen := []
	for i in p.aussehen.size():
		aussehen.append(_baue_aussehen(p.aussehen[i], i, teil))
	var karten: Array[Dictionary] = []
	for e: Dictionary in p.karten:
		var karte := _baue_karte(e.inhalt, listen)
		if karte.fehler:
			return karte
		karten.append({ name = e.name, karte = e.karte, ort = e.ort, stand = e.stand, daten = karte.daten, aussehen = aussehen[e.aussehen] })
	var formen := {}
	for schluessel: String in p.formen:
		var bild := _bild_aus(p.formen[schluessel])
		if bild:
			formen[schluessel] = bild
	var aus := { fehler = "", karten = karten, formen = formen }
	for i in LISTEN.size():
		aus[LISTEN[i]] = listen[i].values().filter(func(typ: Resource) -> bool: return typ != null)
	aus.verzeichnis = listen
	aus.ausgeblendet = p.get("ausgeblendet", PackedStringArray())
	aus.objekte = p.get("objekte", [])
	for o: Variant in aus.objekte: # Mit ihren Modellen nur, wenn die App danach gefragt hat.
		if o is Dictionary and o.get("modell") is String and o.modell:
			var gebaut: Array[PackedScene] = modelle.call([o.modell])
			if gebaut:
				o.szene = gebaut[0]
	return aus


static func _baue_typ(e: Dictionary, klasse: Script, mehr: Callable) -> Resource:
	if not e.has("werte"):
		return load(e.schluessel) if ResourceLoader.exists(e.schluessel) else null
	var typ: Resource = klasse.new()
	for was: StringName in e.werte:
		typ.set(was, e.werte[was])
	mehr.call(typ)
	typ.set_meta(&"schluessel", e.schluessel)
	return typ


static func _baue_boxen(boxen: Array) -> Array[PackedScene]:
	var aus: Array[PackedScene] = []
	for b: Array in boxen:
		var masse: AABB = b[0]
		var wurzel := Node3D.new()
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		(m.mesh as BoxMesh).size = masse.size.max(Vector3.ONE * 0.02)
		m.position = masse.get_center()
		var material := StandardMaterial3D.new()
		material.albedo_color = b[1]
		material.roughness = 0.9
		(m.mesh as BoxMesh).material = material
		wurzel.add_child(m)
		m.owner = wurzel
		var szene := PackedScene.new()
		szene.pack(wurzel)
		wurzel.free()
		aus.append(szene)
	return aus


static func _bild_aus(bytes: PackedByteArray) -> Image:
	var bild := Image.new()
	return bild if bytes and bild.load_webp_from_buffer(bytes) == OK else null


static func _textur_aus(bytes: PackedByteArray) -> Texture2D:
	var bild := _bild_aus(bytes)
	if bild == null:
		return null
	bild.generate_mipmaps()
	return ImageTexture.create_from_image(bild)


static func _baue_aussehen(p: Dictionary, welches: int, teil: Callable) -> TerrainAussehen:
	var a := TerrainAussehen.new()
	for was: StringName in p.werte:
		a.set(was, p.werte[was])
	for nr: int in p.boeden:
		var e: Dictionary = p.boeden[nr]
		# Immer eine eigene, denn an ihrem Namen haengt gleich das Relief.
		var textur: Texture2D
		if e.bild is String:
			var schluessel := "%s|%d|%d" % [e.bild, welches, nr]
			if not _gebaut.has(schluessel) and e.bild and teil.is_valid():
				_gebaut[schluessel] = _textur_aus(teil.call(e.bild))
			textur = _gebaut.get(schluessel)
		else:
			textur = _textur_aus(e.bild)
		if e.has("werte"):
			var typ := TerrainBodenTyp.new()
			for was: StringName in e.werte:
				typ.set(was, e.werte[was])
			typ.textur = textur
			if nr >= TerrainAussehen.HANG_ERSATZ:
				var liste := a.hang_ersatz.duplicate()
				liste.resize(maxi(liste.size(), nr - TerrainAussehen.HANG_ERSATZ + 1))
				liste[nr - TerrainAussehen.HANG_ERSATZ] = typ
				a.hang_ersatz = liste
			else:
				a.setze_eigenen(nr, typ)
		else:
			a.setze(nr, &"textur", textur)
		if textur and e.has("relief"):
			# Unter diesem Namen findet terrain_welt.gd das mitgeschickte Relief.
			textur.take_over_path("res://paket/%d/boden_%d" % [welches, nr])
			a.reliefdaten[nr] = [textur.resource_path + "|||", teil.call(e.relief) if e.relief is String else e.relief]
	return a

#endregion

#region Web -> Godot

## Die geaenderten Karten fuer den Rueckweg, je { daten, karte, stand, ersetzt }. "ersetzt" heisst, dass im Web eine ganz andere
## Karte geoeffnet wurde. "objekte" sind die bewegten, je { id, vorher, lage }.
static func packe_antwort(karten: Array[Dictionary], objekte := []) -> PackedByteArray:
	return _schreibe({ protokoll = PROTOKOLL, objekte = objekte, karten = karten.map(func(k: Dictionary) -> Dictionary:
		return { karte = k.karte, stand = k.stand, ersetzt = k.ersetzt, inhalt = _lies_karte(k.daten) }) })


## Liest den Rueckweg. "typen" ist das Verzeichnis aus alle_typen() oder entpacke(), nur daraus kommen Typen.
## Liefert { fehler } oder dazu { karten, objekte }, je Karte { karte, stand, ersetzt, daten }.
static func lies_antwort(bytes: PackedByteArray, typen: Array[Dictionary]) -> Dictionary:
	var p := _lies(bytes)
	if p.fehler:
		return p
	var kaputt := { fehler = "Die Karte ist beschädigt angekommen." }
	var objekte: Variant = p.get("objekte", [])
	if not p.get("karten") is Array or not objekte is Array or (p.karten.is_empty() and objekte.is_empty()) or p.karten.size() > HOECHSTENS or objekte.size() > Szene.HOECHSTENS:
		return kaputt
	for o: Variant in objekte:
		if not (o is Dictionary and o.get("id") is String and o.get("vorher") is Transform3D and o.get("lage") is Transform3D and o.vorher.is_finite() and o.lage.is_finite() and absf(o.lage.basis.determinant()) > 0.000001):
			return kaputt
	var karten: Array[Dictionary] = []
	for e: Variant in p.karten:
		if not (e is Dictionary and e.get("karte") is String and e.get("stand") is String and e.get("ersetzt") is bool and e.get("inhalt") is Dictionary):
			return kaputt
		if karten.any(func(k: Dictionary) -> bool: return k.karte == e.karte):
			return kaputt
		var karte := _baue_karte(e.inhalt, typen)
		if karte.fehler:
			return karte
		karten.append({ karte = e.karte, stand = e.stand, ersetzt = e.ersetzt, daten = karte.daten })
	return { fehler = "", karten = karten, objekte = objekte }


## Uebernimmt Gebiete und Spawn-Zonen aus der Karte in Godot, notfalls auf die neue Groesse gebracht.
static func ergaenze_zonen(neu: TerrainDaten, alt: TerrainDaten) -> void:
	var z := { zonen = alt.zonen, gebiete = alt.gebiete }
	if alt.groesse != neu.groesse and (alt.zonen or alt.gebiete):
		z = alt.in_groesse(neu.groesse)
	neu.zonen = (z.zonen as PackedByteArray).duplicate()
	neu.zonen_typen = alt.zonen_typen.duplicate()
	neu.gebiete = (z.gebiete as PackedInt32Array).duplicate()
	neu.gebiete_typen = alt.gebiete_typen.duplicate()


static func _baue_karte(inhalt: Dictionary, typen: Array[Dictionary]) -> Dictionary:
	var kaputt := { fehler = "Die Karte ist beschädigt angekommen." }
	var d := TerrainDaten.new()
	for feld in FELDER:
		var wert: Variant = inhalt.get(feld)
		if typeof(wert) != typeof(d.get(feld)):
			return kaputt
		if wert is Array:
			var teil := TYPE_PACKED_BYTE_ARRAY if feld == &"foliage" else TYPE_PACKED_FLOAT32_ARRAY
			if not (wert as Array).all(func(w: Variant) -> bool: return typeof(w) == teil):
				return kaputt
			(d.get(feld) as Array).assign(wert)
		else:
			d.set(feld, wert)
	for i in LISTEN.size():
		var liste: Variant = inhalt.get(LISTEN[i])
		if not liste is PackedStringArray:
			return kaputt
		for schluessel: String in liste:
			if schluessel and typen[i].get(schluessel) == null:
				return { fehler = "„%s“ gibt es hier nicht." % schluessel.get_file() }
			(d.get(LISTEN[i]) as Array).append(typen[i].get(schluessel) if schluessel else null)
	if not inhalt.get(&"linien") is Array:
		return kaputt
	for werte: Variant in inhalt[&"linien"]:
		var l := TerrainLinie.new()
		if not werte is Dictionary:
			return kaputt
		for was: Variant in werte:
			if was is StringName and was == &"typ" and werte[was] is String:
				l.typ = typen[0].get(werte[was])
				continue
			if not was is StringName or l.get(was) == null or typeof(l.get(was)) != typeof(werte[was]) or was in [&"script", &"resource_path"]:
				return kaputt
			l.set(was, werte[was])
		if not l.art in TerrainLinie.Art.values() or l.objekte.size() % TerrainDaten.SCHRITT:
			return kaputt
		if l.art == TerrainLinie.Art.REIHE and (l.typ == null or l.objekte.is_empty() or l.punkte.size() < 2 or not l.einstellungen.get(&"abstand") is float):
			continue # Aus den gesetzten Teilen entsteht sie neu, siehe terrain_linien.gd.
		d.linien.append(l)
	return { fehler = "", daten = d } if _passt(d) else kaputt


## Stimmen alle Laengen? Sonst wuerde spaeter beim Malen etwas danebengreifen.
static func _passt(d: TerrainDaten) -> bool:
	if d.fassung != TerrainDaten.FASSUNG or not d.groesse in TerrainDaten.GROESSEN or not d.ist_gueltig():
		return false
	var n := d.punkte() * d.punkte()
	for feld: Variant in [d.wasser_soll, d.wasser_art, d.stroemung_x, d.stroemung_z]:
		if feld.size() != n and not feld.is_empty():
			return false
	for feld in d.foliage:
		if feld.size() != n:
			return false
	for liste in d.objekte:
		if liste.size() % TerrainDaten.SCHRITT:
			return false
	for liste in d.aufkleber:
		if liste.size() % TerrainDaten.AUFKLEBER_SCHRITT:
			return false
	for hoehe in d.hoehen:
		if not is_finite(hoehe):
			return false
	return d.faelle.size() % 4 == 0

#endregion

#region Umschlag

static func _schreibe(inhalt: Dictionary) -> PackedByteArray:
	var roh := var_to_bytes(inhalt)
	var aus := KENNUNG.to_ascii_buffer()
	aus.append(PROTOKOLL)
	aus.resize(8)
	aus.encode_u32(4, roh.size())
	aus.append_array(roh.compress(FileAccess.COMPRESSION_ZSTD))
	return aus


static func _lies(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 12 or bytes.slice(0, 3).get_string_from_ascii() != KENNUNG:
		return { fehler = "Die Daten sind keine Karte." }
	if bytes[3] != PROTOKOLL:
		return { fehler = "Tablet und Addon haben verschiedene Versionen. Lade die Seite neu und starte sie in Godot noch einmal, in der App brauchst du ein Update." }
	var laenge := bytes.decode_u32(4)
	if laenge > MAX_ENTPACKT:
		return { fehler = "Die Karte ist unerwartet groß." }
	var roh := bytes.slice(8).decompress(laenge, FileAccess.COMPRESSION_ZSTD)
	var p: Variant = bytes_to_var(roh) if roh.size() == laenge else null
	if not p is Dictionary:
		return { fehler = "Die Karte ist unvollständig angekommen." }
	p.fehler = ""
	return p

#endregion
