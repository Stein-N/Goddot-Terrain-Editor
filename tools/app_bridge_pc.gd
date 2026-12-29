extends RefCounted
## Replaces the app's native module on a PC: the interface runs in a browser on the same computer, the picture in Godot.
## For development only, this file is missing from the export. Usage: godot --path . res://app/app.tscn, then http://127.0.0.1:8075

const PORT := 8075

var _tcp := TCPServer.new()
var _ws := TCPServer.new()
var _open: Array[StreamPeerTCP] = []
var _peer: WebSocketPeer
var _html := ""
var _text_lines := PackedStringArray()
var _waiting := PackedStringArray() ## What the page could not receive yet.


func start_up(html: String) -> void:
	# The same interface as in WKWebView.
	_html = html.replace("<head>", "<head><script>(() => { const s = new WebSocket('ws://127.0.0.1:%d'); const old = []; s.onopen = () => old.splice(0).forEach((z) => s.send(z)); s.onmessage = (e) => (0, eval)(e.data); window.webkit = { messageHandlers: { terrain: { postMessage: (z) => s.readyState === 1 ? s.send(z) : old.push(z) } } }; })();</script>" % (PORT + 1))
	_tcp.listen(PORT, "127.0.0.1")
	_ws.listen(PORT + 1, "127.0.0.1")
	print("Interface: http://127.0.0.1:%d" % PORT)


func execute(js: String) -> void:
	if _peer and _peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_peer.send_text(js)
	else:
		_waiting.append(js)


func take() -> String:
	while _tcp.is_connection_available():
		_open.append(_tcp.take_connection())
	for p: StreamPeerTCP in _open.duplicate():
		p.poll()
		if p.get_available_bytes() > 0:
			p.get_data(p.get_available_bytes())
			var content := _html.to_utf8_buffer()
			p.put_data(("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % content.size()).to_ascii_buffer() + content)
			_open.erase(p)
	if _ws.is_connection_available():
		_peer = WebSocketPeer.new()
		_peer.inbound_buffer_size = 1 << 24
		_peer.outbound_buffer_size = 1 << 24
		_peer.max_queued_packets = 1 << 14
		_peer.accept_stream(_ws.take_connection())
	if _peer:
		_peer.poll()
		if _peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			for js in _waiting:
				_peer.send_text(js)
			_waiting.clear()
		while _peer.get_available_packet_count():
			_text_lines.append(_peer.get_packet().get_string_from_utf8())
	var out := "\n".join(_text_lines)
	_text_lines.clear()
	return out


func scan() -> void:
	print("There is no camera on a PC, enter the address by hand.")
	execute("terrainApp.error('There is no camera on a PC. Enter the address by hand.')")


func share(path: String) -> void:
	print("Ready to share: " + path)
