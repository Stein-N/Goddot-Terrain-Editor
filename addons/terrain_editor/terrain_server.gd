@tool
extends Node
## Small web server for the web editor on the local network. Only runs while someone has started it.
##
## Anyone on the network may load the page itself, it contains nothing personal. Maps are only exchanged with the key from the
## QR code. Network and files run in a separate thread so that neither Godot nor the tablet has to wait.
## Requests for the map are answered by the main thread through "answer".

const Package := preload("terrain_package.gd")
const PORT := 8060
const PORTS := 10 ## How many ports it tries in case one is already in use.
const MAX_HEAD := 16 * 1024
const MAX_CONTENT := 64 * 1024 * 1024
const MAX_LINKS := 64
const PATIENCE := 30000 ## Milliseconds without a sign of life.
const KINDS := { "html": "text/html; charset=utf-8", "js": "text/javascript", "wasm": "application/wasm", "svg": "image/svg+xml", "png": "image/png" }

enum State { READS, WAITING, IS_SENDING, FINISHED }

class Link:
	var peer: StreamPeerTCP
	var state := State.READS
	var enabled := PackedByteArray()
	var head_end := -1
	var kind := "" ## GET or POST
	var way := ""
	var head := {}
	var length_m := 0
	var out: Array[PackedByteArray] = []
	var sent := 0
	var most_recent := 0

var first_port := PORT
var port := 0
var key := ""
## Receives method, path and content of a request and returns { code, content, kind }. Runs in the main thread.
var answer: Callable

var _tcp := TCPServer.new()
var _thread: Thread
var _lock := Mutex.new()
var _end_point := false
var _side := {} ## Path -> { content, packed, kind, mark }. Only the thread touches this.
var _open: Array[Link] = []
var _waiting_items: Array[Link] = [] ## Guarded by _lock.


## Starts with the web page from this ZIP file. Empty text means success.
func start_up(file: String, address := "*") -> String:
	finish()
	for i in PORTS:
		if _tcp.listen(first_port + i, address) == OK:
			port = first_port + i
			break
	if port == 0:
		return "No port is free. Is the web editor already running in another Godot?"
	_end_point = false
	_thread = Thread.new()
	_thread.start(_run.bind(file))
	return ""


func finish() -> void:
	if _thread:
		_lock.lock()
		_end_point = true
		_lock.unlock()
		_thread.wait_to_finish()
		_thread = null
	_tcp.stop()
	_open.clear()
	_waiting_items.clear()
	_side.clear()
	port = 0


func running() -> bool:
	return _thread != null


func _exit_tree() -> void:
	finish()


static func new_key() -> String:
	return Crypto.new().generate_random_bytes(9).hex_encode()


## Addresses at which other devices can reach this computer, the most likely one first.
static func addresses() -> PackedStringArray:
	var good := []
	for net in IP.get_local_interfaces():
		var name_ := (String(net.friendly) + " " + String(net.name)).to_lower()
		var virtual := ["vethernet", "wsl", "virtual", "vmware", "hyper-v", "docker", "vpn", "tailscale", "bridge", "utun"].any(func(w: String) -> bool: return name_.contains(w))
		for a: String in net.addresses:
			var parts := a.split(".")
			if parts.size() != 4:
				continue
			var rank := 0 if a.begins_with("192.168.") else (1 if parts[0] == "10" or (parts[0] == "172" and parts[1].to_int() in range(16, 32)) else 9)
			if rank < 9:
				good.append([rank + (5 if virtual else 0), a])
	good.sort()
	return PackedStringArray(good.map(func(e: Array) -> String: return e[1]))


#region Main thread

func _process(_delta: float) -> void:
	if _thread == null:
		return
	_lock.lock()
	var list := _waiting_items.duplicate()
	_waiting_items.clear()
	_lock.unlock()
	for v: Link in list:
		var a: Dictionary = answer.call(v.kind, v.way, v.enabled) if answer.is_valid() else { code = 503, content = PackedByteArray() }
		_lock.lock()
		_respond(v, a.code, a.content, a.get("kind", "application/octet-stream"))
		_lock.unlock()

#endregion

#region Thread

func _run(file: String) -> void:
	_load_page(file)
	while true:
		_lock.lock()
		var ending := _end_point
		while not ending and _tcp.is_connection_available():
			var v := Link.new()
			v.peer = _tcp.take_connection()
			v.most_recent = Time.get_ticks_msec()
			if _open.size() < MAX_LINKS:
				v.peer.set_no_delay(true)
				_open.append(v)
		var moved := false
		for v in _open:
			moved = _serve(v) or moved
		_open.assign(_open.filter(func(v: Link) -> bool: return v.peer != null))
		_lock.unlock()
		if ending:
			break
		OS.delay_msec(1 if moved else 10)
	for v in _open:
		if v.peer:
			v.peer.disconnect_from_host()


## The engine is 32 MB, so everything is sent compressed.
func _load_page(file: String) -> void:
	var zip := ZIPReader.new()
	if zip.open(file) != OK:
		return
	for name_ in zip.get_files():
		if name_.ends_with("/"):
			continue
		var content := zip.read_file(name_)
		var e := { content = content, kind = KINDS.get(name_.get_extension(), "application/octet-stream"), packed = false }
		if name_.get_extension() in ["html", "js", "wasm", "svg", "pck"]:
			e.content = content.compress(FileAccess.COMPRESSION_GZIP)
			e.packed = true
		var h := HashingContext.new()
		h.start(HashingContext.HASH_MD5)
		h.update(content)
		e.mark = "\"%s\"" % h.finish().hex_encode()
		_side["/" + name_] = e
		_lock.lock()
		var ending := _end_point
		_lock.unlock()
		if ending:
			break
	zip.close()


## Returns true as long as something is happening.
func _serve(v: Link) -> bool:
	v.peer.poll()
	var now := Time.get_ticks_msec()
	if v.peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or (v.state != State.WAITING and now - v.most_recent > PATIENCE):
		if v.state != State.WAITING: # Otherwise the main thread is still writing to it.
			_close_up(v)
		return false
	match v.state:
		State.READS:
			var there := v.peer.get_available_bytes()
			if there <= 0:
				return false
			v.most_recent = now
			v.enabled.append_array(v.peer.get_partial_data(mini(there, 1 << 20))[1])
			if v.head_end < 0 and not _read_head(v):
				return true
			if v.state == State.READS and v.enabled.size() - v.head_end >= v.length_m:
				v.enabled = v.enabled.slice(v.head_end, v.head_end + v.length_m)
				_decide(v)
			return true
		State.IS_SENDING:
			while v.out:
				var piece := v.out[0].slice(v.sent, v.sent + (1 << 18))
				var result := v.peer.put_partial_data(piece)
				if result[0] != OK:
					_close_up(v)
					return false
				if result[1] == 0:
					return true
				v.most_recent = now
				v.sent += result[1]
				if v.sent >= v.out[0].size():
					v.out.pop_front()
					v.sent = 0
			v.state = State.FINISHED
			return true
		State.FINISHED:
			# The browser hangs up as soon as everything has arrived. Hanging up first could cut off the rest for it.
			if now - v.most_recent > 2000:
				_close_up(v)
	return false


func _close_up(v: Link) -> void:
	v.peer.disconnect_from_host()
	v.peer = null


## Returns false as long as the header is incomplete or the request has already been answered.
func _read_head(v: Link) -> bool:
	var text := v.enabled.slice(0, MAX_HEAD).get_string_from_ascii()
	var end_point := text.find("\r\n\r\n")
	if end_point < 0:
		if v.enabled.size() >= MAX_HEAD:
			_respond(v, 431)
		return false
	v.head_end = end_point + 4
	var text_lines := text.left(end_point).split("\r\n")
	var first_item := text_lines[0].split(" ")
	if first_item.size() != 3:
		_respond(v, 400)
		return false
	v.kind = first_item[0]
	v.way = first_item[1].get_slice("?", 0).uri_decode()
	for i in range(1, text_lines.size()):
		v.head[text_lines[i].get_slice(":", 0).strip_edges().to_lower()] = text_lines[i].substr(text_lines[i].find(":") + 1).strip_edges()
	v.length_m = maxi(String(v.head.get("content-length", "0")).to_int(), 0)
	if v.length_m > MAX_CONTENT:
		_respond(v, 413)
		return false
	if v.length_m > 1 << 16 and not _may(v): # Strangers should not dump anything large here.
		_respond(v, 403)
		return false
	return true


func _may(v: Link) -> bool:
	return key != "" and v.head.get("x-key", "") == key


func _decide(v: Link) -> void:
	if v.way.begins_with("/godot/"):
		if not _may(v):
			_respond(v, 403)
			return
		v.state = State.WAITING
		_waiting_items.append(v)
	elif v.kind == "POST" and v.way == "/message": # Error messages from the browser, there is no console for them on the tablet.
		var text := v.enabled.slice(0, 1500).get_string_from_utf8()
		if _may(v) and (text.begins_with("Error") or text.contains("ERROR") or text.begins_with("Start:")):
			print("Web-Editor: " + text.c_escape())
		_respond(v, 204)
	elif v.kind != "GET":
		_respond(v, 405)
	else:
		var e: Dictionary = _side.get("/index.html" if v.way == "/" else v.way, {})
		if e.is_empty():
			_respond(v, 404)
		elif v.head.get("if-none-match", "") == e.mark:
			_respond(v, 304, PackedByteArray(), e.kind, "ETag: %s\r\n" % e.mark)
		else:
			_respond(v, 200, e.content, e.kind, "ETag: %s\r\nCache-Control: no-cache\r\n%s" % [e.mark, "Content-Encoding: gzip\r\n" if e.packed else ""])


func _respond(v: Link, code: int, content := PackedByteArray(), kind := "text/plain", more := "Cache-Control: no-store\r\n") -> void:
	var text: String = { 200: "OK", 204: "No Content", 304: "Not Modified", 403: "Forbidden", 404: "Not Found" }.get(code, "Error")
	v.out = [("HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n%s\r\n" % [code, text, kind, content.size(), more]).to_ascii_buffer()]
	if content:
		v.out.append(content)
	v.sent = 0
	v.most_recent = Time.get_ticks_msec()
	v.state = State.IS_SENDING

#endregion
