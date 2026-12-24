@tool
extends Resource
## Reliefkarten der Boeden. Je Bild stehen in Rot und Gruen die Neigung (wie eine Normal Map) und in Blau die Hoehe.
## Gespeichert als WebP-Daten, damit sie ohne Import und ohne Grafikkarte lesbar sind.

const N := 512

@export_storage var bilder: Array[PackedByteArray] = []


func lies(nummer: int) -> Image:
	return aus_bytes(bilder[nummer]) if nummer < bilder.size() else null


static func aus_bytes(bytes: PackedByteArray) -> Image:
	var bild := Image.new()
	return _fertig(bild) if bild.load_webp_from_buffer(bytes) == OK else null


static func _fertig(bild: Image) -> Image:
	if bild.get_size() != Vector2i(N, N):
		bild.resize(N, N, Image.INTERPOLATE_LANCZOS)
	bild.convert(Image.FORMAT_RGBA8)
	bild.generate_mipmaps()
	return bild


## Baut eine Reliefkarte aus eigenen Bildern. Ohne Hoehenbild zaehlt die Helligkeit der Textur, ohne
## Normal Map wird die Neigung aus der Hoehe berechnet.
static func aus_bildern(textur: Texture2D, normalbild: Texture2D, hoehenbild: Texture2D) -> Image:
	var quelle := _hole(hoehenbild if hoehenbild else textur)
	if quelle == null:
		return null
	quelle.convert(Image.FORMAT_L8)
	# Leicht weichzeichnen, feines Korn ergaebe sonst ein kratziges Relief.
	quelle.resize(N / 2, N / 2, Image.INTERPOLATE_LANCZOS)
	quelle.resize(N, N, Image.INTERPOLATE_CUBIC)
	var bytes := quelle.get_data()
	var tief := 255
	var hoch := 0
	for b in bytes:
		tief = mini(tief, b)
		hoch = maxi(hoch, b)
	var hoehen := PackedFloat32Array()
	hoehen.resize(N * N)
	for i in N * N:
		hoehen[i] = (bytes[i] - tief) / maxf(hoch - tief, 1.0)
	var bild := aus_hoehen(hoehen, 4.0)
	var fertige := _hole(normalbild)
	if fertige:
		fertige.convert(Image.FORMAT_RGBA8)
		var ziel := bild.get_data()
		var n := fertige.get_data()
		for i in N * N:
			ziel[i * 3] = n[i * 4]
			ziel[i * 3 + 1] = n[i * 4 + 1]
		bild = Image.create_from_data(N, N, false, Image.FORMAT_RGB8, ziel)
	return _fertig(bild)


static func _hole(textur: Texture2D) -> Image:
	var bild: Image = textur.get_image().duplicate() if textur and textur.get_image() else null
	if bild == null or (bild.is_compressed() and bild.decompress() != OK):
		return null
	bild.clear_mipmaps()
	bild.resize(N, N, Image.INTERPOLATE_LANCZOS)
	return bild


## Neigung aus Hoehen von 0 bis 1. "steil" ist die groesste Tiefe in Bildpunkten. Die Raender kacheln.
static func aus_hoehen(hoehen: PackedFloat32Array, steil: float) -> Image:
	var n := roundi(sqrt(hoehen.size()))
	var bytes := PackedByteArray()
	bytes.resize(n * n * 3)
	for y in n:
		var oben := posmod(y - 1, n) * n
		var unten := posmod(y + 1, n) * n
		for x in n:
			var i := y * n + x
			var dx := (hoehen[y * n + posmod(x - 1, n)] - hoehen[y * n + posmod(x + 1, n)]) * 0.5 * steil
			var dy := (hoehen[unten + x] - hoehen[oben + x]) * 0.5 * steil # Gruen zeigt nach oben, wie in Godot ueblich.
			var l := 1.0 / sqrt(dx * dx + dy * dy + 1.0)
			bytes[i * 3] = clampi(roundi((dx * l * 0.5 + 0.5) * 255.0), 0, 255)
			bytes[i * 3 + 1] = clampi(roundi((dy * l * 0.5 + 0.5) * 255.0), 0, 255)
			bytes[i * 3 + 2] = clampi(roundi(hoehen[i] * 255.0), 0, 255)
	return Image.create_from_data(n, n, false, Image.FORMAT_RGB8, bytes)
