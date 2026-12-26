@tool
extends RefCounted
## Kleiner QR-Code fuer die Adresse des Web-Editors: Bytes, Fehlerkorrektur M, Version 1 bis 6 (bis 106 Zeichen).

## Je Version: Codewoerter insgesamt, Korrekturwoerter je Block, Zahl der Bloecke.
const BAU := [[26, 10, 1], [44, 16, 1], [70, 26, 1], [100, 18, 2], [134, 24, 2], [172, 16, 4]]


## Liefert die Felder zeilenweise, 1 ist schwarz. Leer, wenn der Text zu lang ist.
static func felder(text: String) -> PackedByteArray:
	var inhalt := text.to_utf8_buffer()
	for version in range(1, BAU.size() + 1):
		var bau: Array = BAU[version - 1]
		var platz: int = bau[0] - bau[1] * bau[2]
		if inhalt.size() + 2 <= platz:
			return _zeichne(version, _woerter(inhalt, platz, bau))
	return PackedByteArray()


static func bild(text: String) -> Image:
	var f := felder(text)
	var n := roundi(sqrt(f.size()))
	var b := Image.create_empty(n + 8, n + 8, false, Image.FORMAT_L8) # Ringsum gehoeren vier Felder Rand dazu.
	b.fill(Color.WHITE)
	for i in f.size():
		if f[i]:
			b.set_pixel(i % n + 4, i / n + 4, Color.BLACK)
	return b


static func _woerter(inhalt: PackedByteArray, platz: int, bau: Array) -> PackedByteArray:
	var bits := PackedByteArray()
	_haenge_an(bits, 4, 4) # Bytes
	_haenge_an(bits, inhalt.size(), 8)
	for b in inhalt:
		_haenge_an(bits, b, 8)
	_haenge_an(bits, 0, mini(4, platz * 8 - bits.size()))
	while bits.size() % 8:
		bits.append(0)
	var daten := PackedByteArray()
	for i in range(0, bits.size(), 8):
		var w := 0
		for k in 8:
			w = w << 1 | bits[i + k]
		daten.append(w)
	var fuell := 0xEC
	while daten.size() < platz:
		daten.append(fuell)
		fuell ^= 0xEC ^ 0x11
	# In Stufe M sind bis Version 6 alle Bloecke gleich lang.
	var zahl: int = bau[2]
	var laenge := platz / zahl
	var bloecke: Array[PackedByteArray] = []
	var pruef: Array[PackedByteArray] = []
	for k in zahl:
		bloecke.append(daten.slice(k * laenge, (k + 1) * laenge))
		pruef.append(korrektur(bloecke[k], bau[1]))
	var aus := PackedByteArray()
	for i in laenge:
		for b in bloecke:
			aus.append(b[i])
	for i: int in bau[1]:
		for p in pruef:
			aus.append(p[i])
	return aus


static func _haenge_an(bits: PackedByteArray, wert: int, zahl: int) -> void:
	for i in range(zahl - 1, -1, -1):
		bits.append(wert >> i & 1)


## Malnehmen im Koerper mit 256 Elementen, Polynom 0x11D.
static func mal(a: int, b: int) -> int:
	var aus := 0
	while b:
		if b & 1:
			aus ^= a
		a <<= 1
		if a & 0x100:
			a ^= 0x11D
		b >>= 1
	return aus


## Reed-Solomon-Korrekturwoerter.
static func korrektur(daten: PackedByteArray, zahl: int) -> PackedByteArray:
	var teiler := PackedByteArray([1])
	var wurzel := 1
	for i in zahl:
		var neu := PackedByteArray()
		neu.resize(teiler.size() + 1)
		for k in teiler.size():
			neu[k] ^= teiler[k]
			neu[k + 1] ^= mal(teiler[k], wurzel)
		teiler = neu
		wurzel = mal(wurzel, 2)
	var rest := daten.duplicate()
	rest.resize(daten.size() + zahl)
	for i in daten.size():
		var f := rest[i]
		if f:
			for k in teiler.size():
				rest[i + k] ^= mal(teiler[k], f)
	return rest.slice(daten.size())


static func _zeichne(version: int, woerter: PackedByteArray) -> PackedByteArray:
	var n := 17 + version * 4
	var f := PackedByteArray()
	f.resize(n * n)
	var fest := f.duplicate()
	var setze := func(x: int, y: int, an: bool) -> void:
		if x >= 0 and y >= 0 and x < n and y < n:
			f[y * n + x] = int(an)
			fest[y * n + x] = 1
	for ecke: Vector2i in [Vector2i(3, 3), Vector2i(n - 4, 3), Vector2i(3, n - 4)]:
		for y in range(-4, 5):
			for x in range(-4, 5):
				var weg := maxi(absi(x), absi(y))
				setze.call(ecke.x + x, ecke.y + y, weg != 2 and weg != 4)
	if version > 1:
		for y in range(-2, 3):
			for x in range(-2, 3):
				setze.call(n - 7 + x, n - 7 + y, maxi(absi(x), absi(y)) != 1)
	for i in range(8, n - 8):
		setze.call(i, 6, i % 2 == 0)
		setze.call(6, i, i % 2 == 0)
	# Stufe M ist 00, dazu immer Maske 0. Eine schoenere Maske zu suchen lohnt bei so kurzen Texten nicht.
	const FORMAT := 0x5412
	for i in 15:
		var an := bool(FORMAT >> i & 1)
		if i < 6: setze.call(8, i, an)
		elif i < 8: setze.call(8, i + 1, an)
		elif i == 8: setze.call(7, 8, an)
		else: setze.call(14 - i, 8, an)
		if i < 8: setze.call(n - 1 - i, 8, an)
		else: setze.call(8, n - 15 + i, an)
	setze.call(8, n - 8, true)
	var nr := 0
	var x := n - 1
	var hinauf := true
	while x > 0:
		if x == 6: # Hier laeuft die Taktlinie.
			x -= 1
		for i in n:
			var y := n - 1 - i if hinauf else i
			for k: int in [x, x - 1]:
				if fest[y * n + k]:
					continue
				var an := nr < woerter.size() * 8 and woerter[nr >> 3] >> (7 - (nr & 7)) & 1
				f[y * n + k] = int(bool(an) != ((y + k) % 2 == 0))
				nr += 1
		hinauf = not hinauf
		x -= 2
	return f
