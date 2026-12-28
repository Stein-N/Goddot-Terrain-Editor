extends RefCounted
## Alles, was sich im Web-Editor auswaehlen laesst: Boeden, Hangtexturen, Objekte, Foliage, Aufkleber und Pinselformen.
## Eigene Typen aus res://terrain_objekte sind dabei, wenn es sie beim Bauen der Webseite im Projekt gab.

const Pinselform := preload("res://addons/terrain_editor/terrain_pinselform.gd")
const Paket := preload("res://addons/terrain_editor/terrain_paket.gd")
const Vorschau := preload("res://addons/terrain_editor/terrain_vorschau.gd")
const BILD := 52 ## Kantenlaenge der kleinen Vorschaubilder.

var objekte: Array[TerrainObjektTyp] = []
var foliage: Array[TerrainFoliageTyp] = []
var aufkleber: Array[TerrainAufkleberTyp] = []
var gras: Array[TerrainGrasTyp] = []
var formen := {} ## Schluessel -> Bild. Eigene Bilder kommen dazu.
var aussehen: TerrainAussehen
var ausgeblendet := PackedStringArray() ## "boden/3" und "hang/2", siehe terrain_import.gd.


func _init() -> void:
	aussehen = load(TerrainAussehen.GEMEINSAM) as TerrainAussehen if ResourceLoader.exists(TerrainAussehen.GEMEINSAM) else null
	objekte.assign(Paket.lade_typen(TerrainObjektTyp.MITGELIEFERT, TerrainObjektTyp.EIGENE, TerrainObjektTyp))
	foliage.assign(Paket.lade_typen(TerrainFoliageTyp.MITGELIEFERT, TerrainFoliageTyp.EIGENE, TerrainFoliageTyp))
	aufkleber.assign(Paket.lade_typen(TerrainAufkleberTyp.MITGELIEFERT, TerrainAufkleberTyp.EIGENE, TerrainAufkleberTyp))
	gras.assign(Paket.lade_typen(TerrainGrasTyp.MITGELIEFERTES_GRAS, TerrainGrasTyp.EIGENES_GRAS, TerrainGrasTyp))
	_lade_formen()


func _lade_formen() -> void:
	formen.clear()
	for schluessel: String in Pinselform.MITGELIEFERT:
		formen[schluessel] = load(Pinselform.ORDNER + schluessel + ".res") as Image


## Uebernimmt Typen, Aussehen und Pinselformen aus Godot, siehe terrain_paket.gd.
func nimm(paket: Dictionary) -> void:
	aussehen = paket.karten[0].aussehen
	objekte.assign(paket.typen)
	foliage.assign(paket.foliage_typen)
	aufkleber.assign(paket.aufkleber_typen)
	gras.assign(paket.gras_typen)
	ausgeblendet = paket.ausgeblendet
	_lade_formen()
	formen.merge(paket.formen)


func als_json() -> String:
	var a := aussehen if aussehen else TerrainAussehen.new()
	var boeden := []
	for i in a.boeden():
		boeden.append({ nr = i, name = String(TerrainDaten.BODEN_NAMEN[i]) if i < TerrainAussehen.FEST else String(a.lies(i, &"name")), farbe = _farbe(a.lies(i, &"farbe")), bild = _klein(a.lies(i, &"textur")), aus = ausgeblendet.has("boden/%d" % i) })
	var haenge := []
	for i in a.haenge():
		haenge.append({ nr = i, name = a.hang_name(i), farbe = _farbe(TerrainAussehen.HANGARTEN[i].farbe if i < TerrainAussehen.HANG_FEST else a.lies(TerrainAussehen.HANG + i - TerrainAussehen.HANG_FEST, &"farbe")),
			bild = _klein(a.lies(TerrainAussehen.HANG_ERSATZ + i if i < TerrainAussehen.HANG_FEST else TerrainAussehen.HANG + i - TerrainAussehen.HANG_FEST, &"textur")), aus = ausgeblendet.has("hang/%d" % i) })
	return JSON.stringify({
		boeden = boeden,
		haenge = haenge,
		hang_standard = a.hang_standard,
		objekte = range(objekte.size()).map(func(i: int) -> Dictionary:
			return { nr = i, name = objekte[i].name, gruppe = objekte[i].gruppe(), bild = _vorschau(objekte[i]), kette = objekte[i].art == TerrainObjektTyp.Art.KETTE, hang = objekte[i].am_hang(), abstand = objekte[i].abstand, datei = objekte[i].resource_path.get_file() }),
		foliage = range(foliage.size()).map(func(i: int) -> Dictionary:
			return { nr = i, name = foliage[i].name, wasser = foliage[i].wo == TerrainFoliageTyp.Wo.UNTER_WASSER }),
		aufkleber = range(aufkleber.size()).map(func(i: int) -> Dictionary:
			return { nr = i, name = aufkleber[i].name, groesse = aufkleber[i].groesse, bild = _klein(aufkleber[i].bilder[0] if aufkleber[i].bilder else null) }),
		gras = range(gras.size()).map(func(i: int) -> Dictionary:
			return { nr = i, name = gras[i].name, bild = _vorschau(gras[i]), hoehe = snappedf(gras[i].eigene_hoehe(), 0.05), dichte = gras[i].dichte }),
		formen = formen.keys().map(func(k: String) -> Dictionary: return form_als_eintrag(k)),
		groessen = TerrainDaten.GROESSEN,
	})


func form_als_eintrag(schluessel: String) -> Dictionary:
	return { nr = schluessel, name = Pinselform.MITGELIEFERT.get(schluessel, "Eigenes Bild"), bild = _png(_relief(formen[schluessel])) }


func _vorschau(typ: Resource) -> String:
	var bild := Vorschau.bild_von(typ)
	if bild == null:
		return ""
	bild = bild.duplicate()
	bild.resize(72, 72, Image.INTERPOLATE_LANCZOS)
	return _png(bild)


func _farbe(wert: Variant) -> String:
	return "#" + (wert as Color).to_html(false) if wert is Color else "#888888"


func _klein(textur: Texture2D) -> String:
	var bild := textur.get_image() if textur else null
	if bild == null or bild.is_empty():
		return ""
	bild = bild.duplicate()
	if bild.is_compressed() and bild.decompress() != OK:
		return ""
	bild.clear_mipmaps()
	bild.convert(Image.FORMAT_RGBA8)
	bild.resize(BILD, BILD, Image.INTERPOLATE_BILINEAR)
	return _png(bild)


## Kleines Relief einer Pinselform mit Licht von links oben, wie in der Werkzeugleiste des Addons.
func _relief(form: Image) -> Image:
	var klein := form.duplicate() as Image
	klein.resize(BILD, BILD, Image.INTERPOLATE_TRILINEAR)
	klein.clear_mipmaps()
	klein.convert(Image.FORMAT_RF)
	var werte := klein.get_data().to_float32_array()
	var bild := Image.create_empty(BILD, BILD, false, Image.FORMAT_RGBA8)
	for y in BILD:
		for x in BILD:
			var hier := werte[y * BILD + x]
			var licht := 2.0 * hier - werte[y * BILD + maxi(x - 1, 0)] - werte[maxi(y - 1, 0) * BILD + x]
			bild.set_pixel(x, y, Color.from_hsv(0.0, 0.0, clampf(0.35 + hier * 0.5 + licht * 1.5, 0.0, 1.0), smoothstep(0.0, 0.12, hier)))
	return bild


func _png(bild: Image) -> String:
	return "data:image/png;base64," + Marshalls.raw_to_base64(bild.save_png_to_buffer())
