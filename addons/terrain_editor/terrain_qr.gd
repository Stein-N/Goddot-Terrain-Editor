@tool
extends RefCounted
## Small QR code for the address of the web editor: bytes, error correction M, version 1 to 6 (up to 106 characters).

## For each version: total codewords, correction words per block, number of blocks.
const CONSTRUCTION := [[26, 10, 1], [44, 16, 1], [70, 26, 1], [100, 18, 2], [134, 24, 2], [172, 16, 4]]


## Returns the modules row by row, 1 is black. Empty if the text is too long.
static func fields(text: String) -> PackedByteArray:
	var content := text.to_utf8_buffer()
	for version in range(1, CONSTRUCTION.size() + 1):
		var construction: Array = CONSTRUCTION[version - 1]
		var slot: int = construction[0] - construction[1] * construction[2]
		if content.size() + 2 <= slot:
			return _render(version, _words(content, slot, construction))
	return PackedByteArray()


static func image(text: String) -> Image:
	var f := fields(text)
	var n := roundi(sqrt(f.size()))
	var b := Image.create_empty(n + 8, n + 8, false, Image.FORMAT_L8) # A margin of four modules all around is part of it.
	b.fill(Color.WHITE)
	for i in f.size():
		if f[i]:
			b.set_pixel(i % n + 4, i / n + 4, Color.BLACK)
	return b


static func _words(content: PackedByteArray, slot: int, construction: Array) -> PackedByteArray:
	var bits := PackedByteArray()
	_attach_ends(bits, 4, 4) # Bytes
	_attach_ends(bits, content.size(), 8)
	for b in content:
		_attach_ends(bits, b, 8)
	_attach_ends(bits, 0, mini(4, slot * 8 - bits.size()))
	while bits.size() % 8:
		bits.append(0)
	var data := PackedByteArray()
	for i in range(0, bits.size(), 8):
		var w := 0
		for k in 8:
			w = w << 1 | bits[i + k]
		data.append(w)
	var fill := 0xEC
	while data.size() < slot:
		data.append(fill)
		fill ^= 0xEC ^ 0x11
	# At level M all blocks have the same length up to version 6.
	var amount: int = construction[2]
	var length_m := slot / amount
	var blocks: Array[PackedByteArray] = []
	var verification: Array[PackedByteArray] = []
	for k in amount:
		blocks.append(data.slice(k * length_m, (k + 1) * length_m))
		verification.append(correction(blocks[k], construction[1]))
	var out := PackedByteArray()
	for i in length_m:
		for b in blocks:
			out.append(b[i])
	for i: int in construction[1]:
		for p in verification:
			out.append(p[i])
	return out


static func _attach_ends(bits: PackedByteArray, value: int, amount: int) -> void:
	for i in range(amount - 1, -1, -1):
		bits.append(value >> i & 1)


## Multiplication in the field with 256 elements, polynomial 0x11D.
static func times(a: int, b: int) -> int:
	var out := 0
	while b:
		if b & 1:
			out ^= a
		a <<= 1
		if a & 0x100:
			a ^= 0x11D
		b >>= 1
	return out


## Reed-Solomon correction words.
static func correction(data: PackedByteArray, amount: int) -> PackedByteArray:
	var divisor := PackedByteArray([1])
	var root_node := 1
	for i in amount:
		var create_new := PackedByteArray()
		create_new.resize(divisor.size() + 1)
		for k in divisor.size():
			create_new[k] ^= divisor[k]
			create_new[k + 1] ^= times(divisor[k], root_node)
		divisor = create_new
		root_node = times(root_node, 2)
	var rest := data.duplicate()
	rest.resize(data.size() + amount)
	for i in data.size():
		var f := rest[i]
		if f:
			for k in divisor.size():
				rest[i + k] ^= times(divisor[k], f)
	return rest.slice(data.size())


static func _render(version: int, words: PackedByteArray) -> PackedByteArray:
	var n := 17 + version * 4
	var f := PackedByteArray()
	f.resize(n * n)
	var is_fixed := f.duplicate()
	var assign := func(x: int, y: int, on: bool) -> void:
		if x >= 0 and y >= 0 and x < n and y < n:
			f[y * n + x] = int(on)
			is_fixed[y * n + x] = 1
	for corner: Vector2i in [Vector2i(3, 3), Vector2i(n - 4, 3), Vector2i(3, n - 4)]:
		for y in range(-4, 5):
			for x in range(-4, 5):
				var way := maxi(absi(x), absi(y))
				assign.call(corner.x + x, corner.y + y, way != 2 and way != 4)
	if version > 1:
		for y in range(-2, 3):
			for x in range(-2, 3):
				assign.call(n - 7 + x, n - 7 + y, maxi(absi(x), absi(y)) != 1)
	for i in range(8, n - 8):
		assign.call(i, 6, i % 2 == 0)
		assign.call(6, i, i % 2 == 0)
	# Level M is 00, always with mask 0. Looking for a nicer mask is not worth it for texts this short.
	const FORMAT := 0x5412
	for i in 15:
		var on := bool(FORMAT >> i & 1)
		if i < 6: assign.call(8, i, on)
		elif i < 8: assign.call(8, i + 1, on)
		elif i == 8: assign.call(7, 8, on)
		else: assign.call(14 - i, 8, on)
		if i < 8: assign.call(n - 1 - i, 8, on)
		else: assign.call(8, n - 15 + i, on)
	assign.call(8, n - 8, true)
	var index := 0
	var x := n - 1
	var up := true
	while x > 0:
		if x == 6: # The timing pattern runs here.
			x -= 1
		for i in n:
			var y := n - 1 - i if up else i
			for k: int in [x, x - 1]:
				if is_fixed[y * n + k]:
					continue
				var on := index < words.size() * 8 and words[index >> 3] >> (7 - (index & 7)) & 1
				f[y * n + k] = int(bool(on) != ((y + k) % 2 == 0))
				index += 1
		up = not up
		x -= 2
	return f
