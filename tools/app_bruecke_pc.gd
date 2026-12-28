extends RefCounted
## Ersetzt am PC das native Modul der App: Die Bedienung laeuft in einem Browser auf demselben Rechner, das Bild in Godot.
## Nur zum Entwickeln, im Export fehlt diese Datei. Aufruf: godot --path . res://app/app.tscn, dann http://127.0.0.1:8075

const PORT := 8075

var _tcp := TCPServer.new()
var _ws := TCPServer.new()
var _offen: Array[StreamPeerTCP] = []
var _peer: WebSocketPeer
var _html := ""
var _zeilen := PackedStringArray()
var _wartet := PackedStringArray() ## Was die Seite noch nicht bekommen konnte.


func starte(html: String) -> void:
	# Dieselbe Schnittstelle wie in WKWebView.
	_html = html.replace("<head>", "<head><script>(() => { const s = new WebSocket('ws://127.0.0.1:%d'); const alt = []; s.onopen = () => alt.splice(0).forEach((z) => s.send(z)); s.onmessage = (e) => (0, eval)(e.data); window.webkit = { messageHandlers: { terrain: { postMessage: (z) => s.readyState === 1 ? s.send(z) : alt.push(z) } } }; })();</script>" % (PORT + 1))
	_tcp.listen(PORT, "127.0.0.1")
	_ws.listen(PORT + 1, "127.0.0.1")
	print("Bedienung: http://127.0.0.1:%d" % PORT)


func fuehre_aus(js: String) -> void:
	if _peer and _peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_peer.send_text(js)
	else:
		_wartet.append(js)


func nimm() -> String:
	while _tcp.is_connection_available():
		_offen.append(_tcp.take_connection())
	for p: StreamPeerTCP in _offen.duplicate():
		p.poll()
		if p.get_available_bytes() > 0:
			p.get_data(p.get_available_bytes())
			var inhalt := _html.to_utf8_buffer()
			p.put_data(("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % inhalt.size()).to_ascii_buffer() + inhalt)
			_offen.erase(p)
	if _ws.is_connection_available():
		_peer = WebSocketPeer.new()
		_peer.inbound_buffer_size = 1 << 24
		_peer.outbound_buffer_size = 1 << 24
		_peer.max_queued_packets = 1 << 14
		_peer.accept_stream(_ws.take_connection())
	if _peer:
		_peer.poll()
		if _peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			for js in _wartet:
				_peer.send_text(js)
			_wartet.clear()
		while _peer.get_available_packet_count():
			_zeilen.append(_peer.get_packet().get_string_from_utf8())
	var aus := "\n".join(_zeilen)
	_zeilen.clear()
	return aus


func scanne() -> void:
	print("Am PC gibt es keine Kamera, gib die Adresse von Hand ein.")
	fuehre_aus("terrainApp.fehler('Am PC gibt es keine Kamera. Gib die Adresse von Hand ein.')")


func teile(pfad: String) -> void:
	print("Zum Teilen bereit: " + pfad)
