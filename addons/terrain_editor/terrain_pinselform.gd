@tool
extends RefCounted
## Bilder als Pinselform fuer Hoeher und Tiefer: hell hebt den Boden stark, dunkel gar nicht.

const KANTE := 128 ## Bildpunkte je Seite. Mehr braucht es bei einem Hoehenpunkt je 50 cm nicht.
const ORDNER := "res://addons/terrain_editor/pinsel/"
## Datei -> Name. Aus Terrain3D, siehe pinsel/LICENSE.
const MITGELIEFERT := {
	"huegel_1": "Hügel mit Rinnen", "huegel_2": "Runder Hügel", "wolke": "Sanfte Kuppe", "schollen": "Zerklüftete Kuppe",
	"berg_1": "Berg", "berg_2": "Krater", "berg_3": "Berg mit Schulter", "berg_4": "Berg mit Ausläufern",
	"gipfel_1": "Grate in Sternform", "gipfel_2": "Verzweigte Grate", "gipfel_3": "Schroffer Gipfel", "ring": "Ringwall",
	"massiv_1": "Bergmassiv", "massiv_2": "Faltengebirge", "massiv_3": "Täler und Kämme", "massiv_4": "Gratkreuz",
}


## Macht aus einem beliebigen Bild eine Pinselform: quadratisch, von 0 bis 1 und nach aussen ausgeblendet,
## damit am Rand des Pinsels keine Stufe entsteht. "rand_ab" ist der Anteil des Radius, ab dem es ausblendet.
static func aus_bild(quelle: Image, rand_ab := 0.8) -> Image:
	if quelle == null or quelle.is_empty():
		return null
	var bild := quelle.duplicate() as Image
	if bild.is_compressed() and bild.decompress() != OK:
		return null
	bild.clear_mipmaps()
	bild.convert(Image.FORMAT_RGBAF)
	# Nur die Mitte zaehlt. Aufgefuellt staende am Rand des Bildes eine Wand.
	var seite := mini(bild.get_width(), bild.get_height())
	if bild.get_width() != bild.get_height():
		bild = bild.get_region(Rect2i((bild.get_size() - Vector2i.ONE * seite) / 2, Vector2i.ONE * seite))
	bild.resize(KANTE, KANTE, Image.INTERPOLATE_TRILINEAR)
	var werte := PackedFloat32Array()
	var tief := INF
	var hoch := -INF
	for y in KANTE:
		for x in KANTE:
			var c := bild.get_pixel(x, y)
			var wert := c.v * c.a
			werte.append(wert)
			tief = minf(tief, wert)
			hoch = maxf(hoch, wert)
	if hoch - tief < 0.01:
		return null # Einfarbig, daraus wird keine Form.
	var mitte := (KANTE - 1) * 0.5
	for i in werte.size():
		var weg := Vector2(i % KANTE - mitte, i / KANTE - mitte).length() / mitte
		werte[i] = (werte[i] - tief) / (hoch - tief) * (1.0 - smoothstep(rand_ab, 1.0, weg))
	var spitze: float = Array(werte).max()
	if spitze < 0.01:
		return null
	for i in werte.size():
		werte[i] /= spitze
	var fertig := Image.create_from_data(KANTE, KANTE, false, Image.FORMAT_RF, werte.to_byte_array())
	fertig.convert(Image.FORMAT_RH)
	return fertig


## Verkleinert eine Form auf so viele Bildpunkte, wie der Pinsel Hoehenpunkte trifft. Sonst wuerden feine Grate zu Zacken.
static func fuer_radius(form: Image, radius: float) -> Image:
	var kante := clampi(ceili(radius * 2.0 / TerrainDaten.ZELLE) + 1, 4, KANTE)
	var klein := form.duplicate() as Image
	if kante < KANTE:
		klein.resize(kante, kante, Image.INTERPOLATE_TRILINEAR)
		klein.clear_mipmaps()
	return klein


## Wert der Form an einer Stelle, gemessen von der Pinselmitte in Anteilen des Radius.
static func lies(werte: PackedFloat32Array, kante: int, x: float, y: float) -> float:
	x = (x + 1.0) * 0.5 * (kante - 1)
	y = (y + 1.0) * 0.5 * (kante - 1)
	if x < 0.0 or y < 0.0 or x > kante - 1 or y > kante - 1:
		return 0.0
	var ix := mini(int(x), kante - 2)
	var iy := mini(int(y), kante - 2)
	var i := iy * kante + ix
	return lerpf(lerpf(werte[i], werte[i + 1], x - ix), lerpf(werte[i + kante], werte[i + kante + 1], x - ix), y - iy)
