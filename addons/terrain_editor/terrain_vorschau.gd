@tool
extends RefCounted
## Die kleinen Bilder in der Auswahl der Typen. Jeder Typ bringt eines mit, das Format ist egal.

const ENDUNGEN: Array[String] = ["png", "webp", "jpg", "jpeg", "svg", "bmp", "tga", "exr", "hdr", "dds", "ktx"]
const KANTE := 128 ## Groesser braucht sie niemand, mehr kostet nur Speicher.

static var _gemerkt := {} ## Pfad -> [Aenderungszeit, Bild].


## Die Bilddatei eines Typs: die eingetragene, sonst eine mit dem Namen des Typs, seines Originals oder des ersten Modells.
## Leer, wenn er keine mitbringt.
static func pfad_von(typ: Resource) -> String:
	if typ.vorschau and _gibt_es(typ.vorschau):
		return typ.vorschau
	var orte := PackedStringArray()
	if typ.resource_path and not typ.resource_path.contains("::"):
		orte.append(typ.resource_path)
		orte.append((TerrainGrasTyp.MITGELIEFERTES_GRAS if typ is TerrainGrasTyp else TerrainObjektTyp.MITGELIEFERT).path_join(typ.resource_path.get_file()))
	var szenen: Array[PackedScene] = typ.modelle if typ is TerrainGrasTyp else typ.szenen
	if szenen and szenen[0]:
		orte.append(szenen[0].resource_path)
	if typ is TerrainGrasTyp and typ.bilder and typ.bilder[0]:
		return typ.bilder[0].resource_path if typ.bilder[0].resource_path.get_extension() in ENDUNGEN else ""
	for ort in orte:
		var gefunden := neben(ort)
		if gefunden:
			return gefunden
	return ""


## Ein Bild, das im selben Ordner genauso heisst wie diese Datei, oder "".
static func neben(datei: String) -> String:
	for endung in ENDUNGEN:
		var pfad := "%s.%s" % [datei.get_basename(), endung]
		if datei and _gibt_es(pfad):
			return pfad
	return ""


## Das Bild eines Typs, hoechstens KANTE breit und quadratisch. null, wenn er keines mitbringt oder es nicht lesbar ist.
static func bild_von(typ: Resource) -> Image:
	if typ.has_meta(&"vorschaubild"): # Auf dem Tablet, dort gibt es die Dateien des Projekts nicht.
		return typ.get_meta(&"vorschaubild")
	var pfad := pfad_von(typ)
	return lies(pfad) if pfad else null


static func lies(pfad: String) -> Image:
	var zeit := FileAccess.get_modified_time(pfad) if FileAccess.file_exists(pfad) else 0
	if not _gemerkt.has(pfad) or _gemerkt[pfad][0] != zeit:
		_gemerkt[pfad] = [zeit, _bereite_vor(_lade(pfad))]
	return _gemerkt[pfad][1]


static func _gibt_es(pfad: String) -> bool:
	return FileAccess.file_exists(pfad) or ResourceLoader.exists(pfad)


## Erst die Datei selbst, denn ein eben erst abgelegtes Bild hat Godot noch nicht importiert. Im fertigen Spiel und bei
## selteneren Formaten gibt es nur die importierte Fassung.
static func _lade(pfad: String) -> Image:
	var bild := Image.new()
	var bytes := FileAccess.get_file_as_bytes(pfad) if FileAccess.file_exists(pfad) else PackedByteArray()
	if bytes:
		var fehler := ERR_UNAVAILABLE
		match pfad.get_extension().to_lower():
			"png": fehler = bild.load_png_from_buffer(bytes)
			"webp": fehler = bild.load_webp_from_buffer(bytes)
			"jpg", "jpeg": fehler = bild.load_jpg_from_buffer(bytes)
			"svg": fehler = bild.load_svg_from_buffer(bytes, 2.0)
			"bmp": fehler = bild.load_bmp_from_buffer(bytes)
			"tga": fehler = bild.load_tga_from_buffer(bytes)
		if fehler == OK:
			return bild
	var textur := load(pfad) as Texture2D if ResourceLoader.exists(pfad) else null
	return textur.get_image() if textur else null


## Quadratisch, mit durchsichtigem Rand, wenn das Bild es nicht ist.
static func _bereite_vor(quelle: Image) -> Image:
	if quelle == null or quelle.is_empty():
		return null
	var bild := quelle.duplicate() as Image
	if bild.is_compressed() and bild.decompress() != OK:
		return null
	bild.clear_mipmaps()
	bild.convert(Image.FORMAT_RGBA8)
	var gross := maxi(bild.get_width(), bild.get_height())
	var breit := maxi(roundi(bild.get_width() * KANTE / float(gross)), 1)
	var hoch := maxi(roundi(bild.get_height() * KANTE / float(gross)), 1)
	bild.resize(breit, hoch, Image.INTERPOLATE_LANCZOS)
	var aus := Image.create_empty(KANTE, KANTE, false, Image.FORMAT_RGBA8)
	aus.blit_rect(bild, Rect2i(0, 0, breit, hoch), Vector2i((KANTE - breit) / 2, (KANTE - hoch) / 2))
	return aus
