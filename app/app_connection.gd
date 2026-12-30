extends Node
## Talks to the add-on in Godot, using the same server and key as the web page.

const Package := preload("res://addons/terrain_editor/terrain_package.gd")
const Storage := preload("app_storage.gd")
const NO_GODOT := "Godot cannot be reached. Is it still running, is the server on, and are you on the same Wi-Fi? Is the app allowed to access your local network? You can check that in the iPad's settings."
const LAST_PACKAGE := "user://last_package.bin" ## Allows carrying on even without a connection.
const KNOCK := 6000 ## Milliseconds. The first time, iOS asks about the local network.
const PER_REQUEST := 12 ## This many parts at once, so that the progress display advances often enough.

## "more" goes after the numbers. With everything = 0 there is only the text.
signal progress(text: String, there: int, everything: int, more: String)

var storage := Storage.new()
var basis := ""
var key := ""
var deadline := 60.0 ## Seconds a request may take. 0: any length of time.
var with_models := false ## Also the models of the objects that are in the scene.


## Takes over the address from the QR code. Returns false if it is not one.
func apply_settings(address: String) -> bool:
	var parts := address.strip_edges().split("#k=")
	if parts.size() != 2 or not parts[0].begins_with("http://") or not parts[1].is_valid_hex_number() or parts[0].contains("\n"):
		return false
	basis = parts[0].trim_suffix("/")
	key = parts[1]
	return true


func address() -> String:
	return "%s/#k=%s" % [basis, key] if basis else ""


## Fetches the maps and everything custom that is still missing here. Returns { error, content }.
func get_maps() -> Dictionary:
	progress.emit("Connecting to Godot …", 0, 0, "")
	if basis and not await _knock():
		return { error = NO_GODOT }
	progress.emit("Godot is packing map and assets …", 0, 0, "")
	var a := await _ask(HTTPClient.METHOD_GET, "/godot/app/map/models" if with_models else "/godot/app/map")
	if a.error:
		return a
	var parts := Package.split_into(a.content)
	var is_missing := storage.missing(parts)
	var everything := 0
	for name_ in is_missing:
		everything += int(parts[name_])
	var there := 0
	while is_missing:
		progress.emit("Loading assets", parts.size() - is_missing.size(), parts.size(), "%s of %s MB" % [_mb(there), _mb(everything)])
		var b := await _ask(HTTPClient.METHOD_POST, "/godot/app/parts", "\n".join(is_missing.slice(0, PER_REQUEST)).to_ascii_buffer())
		if b.error:
			return b
		var pieces: Variant = bytes_to_var(b.content)
		var create_new := 0
		for name_: Variant in pieces if pieces is Dictionary else {}:
			if pieces[name_] is PackedByteArray and storage.write(name_, pieces[name_]):
				create_new += 1
				there += pieces[name_].size()
		if create_new == 0: # Otherwise the app would keep asking for the same thing forever.
			return { error = "One of your models or images could not be loaded. Is there still space on the device? Otherwise fetch the map again." }
		is_missing = storage.missing(parts)
	if parts:
		progress.emit("Loading assets", parts.size(), parts.size(), "%s MB loaded" % _mb(everything) if everything else "all already on the device")
	storage.tidy_up(parts)
	var file := FileAccess.open(LAST_PACKAGE, FileAccess.WRITE)
	if file:
		file.store_buffer(a.content)
	return a


## The most recently fetched package, empty if there is none or parts of it are missing.
func last_package() -> PackedByteArray:
	var bytes := FileAccess.get_file_as_bytes(LAST_PACKAGE) if FileAccess.file_exists(LAST_PACKAGE) else PackedByteArray()
	return bytes if bytes and Package.unpackable(bytes) and storage.missing(Package.split_into(bytes)).is_empty() else PackedByteArray()


## Sends changed maps back. Returns { error } or additionally { text, states, renamed }.
func send(content: PackedByteArray) -> Dictionary:
	if basis and not await _knock():
		return { error = NO_GODOT }
	var a := await _ask(HTTPClient.METHOD_POST, "/godot/map", content)
	if a.error:
		return a
	var response: Variant = JSON.parse_string((a.content as PackedByteArray).get_string_from_utf8())
	if not response is Dictionary:
		return { error = "Godot's response could not be read." }
	return { error = "", text = String(response.get("text", "")), states = response.get("states", {}), renamed = response.get("renamed", {}) }


static func _mb(bytes: int) -> String:
	return ("%.1f" % (bytes / 1048576.0)).replace(".", ",")


## Is anyone listening there? The app waits a long time for the actual response, because Godot may be busy. But if it is off,
## the app should say so right away.
func _knock() -> bool:
	var target := basis.trim_prefix("http://")
	var peer := StreamPeerTCP.new()
	if peer.connect_to_host(target.get_slice(":", 0), target.get_slice(":", 1).to_int() if target.contains(":") else 80) != OK:
		return false
	var end_point := Time.get_ticks_msec() + KNOCK
	while peer.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() < end_point:
		await get_tree().process_frame
		peer.poll()
	var there := peer.get_status() == StreamPeerTCP.STATUS_CONNECTED
	peer.disconnect_from_host()
	return there


func _ask(kind: HTTPClient.Method, way: String, content := PackedByteArray()) -> Dictionary:
	if basis.is_empty():
		return { error = "Connect to Godot first." }
	var request := HTTPRequest.new()
	request.timeout = deadline
	request.use_threads = true
	request.download_chunk_size = 1 << 18
	add_child(request)
	var head := PackedStringArray(["X-Key: " + key, "Accept-Encoding: identity"])
	var error := request.request_raw(basis + way, head, kind, content)
	var e: Array = await request.request_completed if error == OK else [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray()]
	request.queue_free()
	if e[0] != HTTPRequest.RESULT_SUCCESS:
		return { error = NO_GODOT }
	if e[1] == 403:
		return { error = "This code is no longer valid. Scan the QR code in Godot again." }
	if e[1] == 404:
		return { error = "The add-on in Godot does not know the app yet. Update it." }
	if e[1] != 200:
		var a: Variant = JSON.parse_string((e[3] as PackedByteArray).get_string_from_utf8())
		return { error = String(a.text) if a is Dictionary and a.get("text") is String else "Godot declined the request (%d)." % e[1] }
	return { error = "", content = e[3] }
