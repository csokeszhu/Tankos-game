extends Node
## Minimal HTTP/1.1 server running inside the host's game.
## - serves the exported browser build (index.html, .wasm, .pck ...), pre-gzipped files when the browser accepts gzip
## - forwards WebSocket upgrades on /ws to the local WebSocketMultiplayerPeer server
## so a single `ngrok http <port>` tunnel is enough for friends to load AND play the game.

const CHUNK := 262144
const SEND_BUDGET := 6 * 1048576     # bytes per frame across all downloads

const MIME := {
	"html": "text/html; charset=utf-8", "js": "application/javascript", "wasm": "application/wasm",
	"pck": "application/octet-stream", "png": "image/png", "ico": "image/x-icon", "svg": "image/svg+xml",
	"json": "application/json", "css": "text/css", "txt": "text/plain",
}

const MAX_API_BODY := 65536

var tcp := TCPServer.new()
var root_dir := ""
var ws_port := 9080
var conns: Array = []
var bytes_served := 0
## Optional JSON API (the room hub): func(method: String, path: String, body: Dictionary) -> Dictionary.
## Requests to /api/* get the returned dictionary as a JSON response; without a handler they are 404.
var api_handler: Callable
## Optional WebSocket routing (the room hub): func(path: String) -> int port, or -1 when there is no such room.
## Without a router every WebSocket upgrade goes to ws_port (single-room server).
var ws_router: Callable


func start(port: int, dir: String, p_ws_port: int) -> int:
	root_dir = dir
	ws_port = p_ws_port
	return tcp.listen(port, "*")


func stop() -> void:
	for c in conns:
		_close(c)
	conns.clear()
	tcp.stop()


func _process(_dt: float) -> void:
	pump()


func _physics_process(_dt: float) -> void:
	pump()


func pump() -> void:
	if not tcp.is_listening():
		return
	while tcp.is_connection_available():
		var p := tcp.take_connection()
		p.set_no_delay(true)
		conns.append({"peer": p, "state": "req", "buf": PackedByteArray(), "age": 0, "file": null,
			"head": PackedByteArray(), "left": 0, "up": null})
	var budget := SEND_BUDGET
	var dead: Array = []
	for c in conns:
		var peer: StreamPeerTCP = c.peer
		peer.poll()
		var st := peer.get_status()
		if st == StreamPeerTCP.STATUS_ERROR or st == StreamPeerTCP.STATUS_NONE:
			dead.append(c)
			continue
		c.age += 1
		match c.state:
			"req":
				_read_request(c)
				if c.state == "req" and c.age > 60 * 30:
					dead.append(c)
			"send":
				budget -= _send(c, budget)
				if c.state == "done":
					dead.append(c)
			"proxy_connecting":
				var up: StreamPeerTCP = c.up
				up.poll()
				if up.get_status() == StreamPeerTCP.STATUS_CONNECTED:
					up.put_data(c.buf)
					c.state = "proxy"
				elif up.get_status() == StreamPeerTCP.STATUS_ERROR or c.age > 600:
					dead.append(c)
			"proxy":
				if not _pipe(c):
					dead.append(c)
			"done":
				dead.append(c)
	for c in dead:
		_close(c)
		conns.erase(c)


func _close(c: Dictionary) -> void:
	if c.file:
		c.file.close()
		c.file = null
	if c.up:
		c.up.disconnect_from_host()
	c.peer.disconnect_from_host()


func _read_request(c: Dictionary) -> void:
	var peer: StreamPeerTCP = c.peer
	var n := peer.get_available_bytes()
	if n <= 0:
		return
	var r := peer.get_partial_data(n)
	if r[0] != OK:
		return
	c.buf.append_array(r[1])
	var buf: PackedByteArray = c.buf
	var end := _header_end(buf)
	if end < 0:
		if buf.size() > 65536:
			c.state = "done"
		return
	var lines := buf.slice(0, end).get_string_from_ascii().split("\r\n")
	var first := lines[0].split(" ")
	if first.size() < 2:
		c.state = "done"
		return
	var method := first[0]
	var path := first[1].uri_decode()
	var headers := {}
	for i in range(1, lines.size()):
		var k := lines[i].find(":")
		if k > 0:
			headers[lines[i].substr(0, k).strip_edges().to_lower()] = lines[i].substr(k + 1).strip_edges()
	var q := path.find("?")
	if q >= 0:
		path = path.substr(0, q)
	# JSON API (profiles, rooms)
	if path.begins_with("/api/"):
		var body_len := int(headers.get("content-length", "0"))
		if body_len < 0 or body_len > MAX_API_BODY:
			_respond_json(c, "413 Payload Too Large", {"ok": false, "error": "Túl nagy kérés."})
			return
		var body_start := end + 4
		if buf.size() < body_start + body_len:
			return     # wait for the rest of the body
		if not api_handler.is_valid():
			_respond_json(c, "404 Not Found", {"ok": false, "error": "Ez a szerver nem kezel profilokat."})
			return
		var body: Dictionary = {}
		if body_len > 0:
			var parsed: Variant = JSON.parse_string(buf.slice(body_start, body_start + body_len).get_string_from_utf8())
			if parsed is Dictionary:
				body = parsed
		var out: Variant = api_handler.call(method, path, body)
		if not (out is Dictionary):
			out = {"ok": false, "error": "Szerverhiba."}
		_respond_json(c, "404 Not Found" if out.get("_not_found", false) else "200 OK", out)
		return
	# WebSocket -> game server (single room) or the room the path names (hub)
	if path.begins_with("/ws") or String(headers.get("upgrade", "")).to_lower() == "websocket":
		var port := ws_port
		if ws_router.is_valid():
			port = int(ws_router.call(path))
		if port <= 0:
			_respond_simple(c, "404 Not Found", "nincs ilyen szoba")
			return
		var up := StreamPeerTCP.new()
		up.connect_to_host("127.0.0.1", port)
		up.set_no_delay(true)
		c.up = up
		c.state = "proxy_connecting"
		c.age = 0
		return
	_serve_file(c, method, path, String(headers.get("accept-encoding", "")), String(headers.get("if-none-match", "")))


func _serve_file(c: Dictionary, method: String, path: String, accept: String, if_none_match := "") -> void:
	if path == "/" or path == "":
		path = "/index.html"
	if path.contains(".."):
		_respond_simple(c, "403 Forbidden", "tilos")
		return
	var full := root_dir.path_join(path.substr(1))
	var enc := ""
	if accept.contains("gzip") and FileAccess.file_exists(full + ".gz"):
		full += ".gz"
		enc = "gzip"
	if not FileAccess.file_exists(full):
		if path == "/index.html":
			_respond_simple(c, "503 Service Unavailable",
				"A böngészős build hiányzik (web_build mappa). Futtasd a tank_game/tools/build_web.ps1 szkriptet.")
		else:
			_respond_simple(c, "404 Not Found", "nincs ilyen fájl")
		return
	var f := FileAccess.open(full, FileAccess.READ)
	var ext := path.get_extension().to_lower()
	var mime: String = MIME.get(ext, "application/octet-stream")
	var size := f.get_length()
	# ETag = size + modification time: browsers keep their cached copy until a new build is exported,
	# then fetch the new one immediately (no stale game versions after an update).
	var etag := "\"%d-%d%s\"" % [size, FileAccess.get_modified_time(full), enc]
	if if_none_match == etag:
		f.close()
		c.head = ("HTTP/1.1 304 Not Modified\r\nETag: %s\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n" % etag).to_utf8_buffer()
		c.file = null
		c.left = 0
		c.state = "send"
		return
	var h := "HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %d\r\n" % [mime, size]
	if enc != "":
		h += "Content-Encoding: gzip\r\n"
	h += "Cache-Control: no-cache\r\nETag: %s\r\n" % etag
	h += "Access-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
	c.head = h.to_utf8_buffer()
	if method == "HEAD":
		f.close()
		c.file = null
		c.left = 0
	else:
		c.file = f
		c.left = size
	c.state = "send"


func _respond_simple(c: Dictionary, status: String, body: String) -> void:
	var b := ("<html><head><meta charset='utf-8'></head><body style='font-family:sans-serif;background:#222;color:#ddd'><h2>%s</h2><p>%s</p></body></html>" % [status, body]).to_utf8_buffer()
	var h := "HTTP/1.1 %s\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [status, b.size()]
	c.head = h.to_utf8_buffer()
	c.head.append_array(b)
	c.file = null
	c.left = 0
	c.state = "send"


## Byte offset of the blank line that ends the HTTP headers, or -1 (the body may be UTF-8, so no String search).
static func _header_end(buf: PackedByteArray) -> int:
	var n := buf.size()
	var i := 0
	while i + 3 < n:
		if buf[i] == 13 and buf[i + 1] == 10 and buf[i + 2] == 13 and buf[i + 3] == 10:
			return i
		i += 1
	return -1


func _respond_json(c: Dictionary, status: String, data: Dictionary) -> void:
	data.erase("_not_found")
	var b := JSON.stringify(data).to_utf8_buffer()
	var h := "HTTP/1.1 %s\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n" % [status, b.size()]
	c.head = h.to_utf8_buffer()
	c.head.append_array(b)
	c.file = null
	c.left = 0
	c.state = "send"


func _send(c: Dictionary, budget: int) -> int:
	var peer: StreamPeerTCP = c.peer
	var sent := 0
	if c.head.size() > 0:
		var r := peer.put_partial_data(c.head)
		if r[0] != OK:
			c.state = "done"
			return 0
		var n: int = r[1]
		sent += n
		c.head = c.head.slice(n)
		if c.head.size() > 0:
			return sent
	while c.left > 0 and sent < budget:
		var f: FileAccess = c.file
		var pos := f.get_position()
		var data := f.get_buffer(mini(CHUNK, c.left))
		var r := peer.put_partial_data(data)
		if r[0] != OK:
			c.state = "done"
			return sent
		var n: int = r[1]
		sent += n
		bytes_served += n
		c.left -= n
		if n < data.size():
			f.seek(pos + n)
			return sent
	if c.left <= 0 and c.head.size() == 0:
		c.state = "done"
	return sent


func _pipe(c: Dictionary) -> bool:
	var a: StreamPeerTCP = c.peer
	var b: StreamPeerTCP = c.up
	b.poll()
	if a.get_status() != StreamPeerTCP.STATUS_CONNECTED or b.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	var n := a.get_available_bytes()
	if n > 0:
		var r := a.get_partial_data(n)
		if r[0] == OK and r[1].size() > 0:
			b.put_data(r[1])
	var m := b.get_available_bytes()
	if m > 0:
		var r2 := b.get_partial_data(m)
		if r2[0] == OK and r2[1].size() > 0:
			a.put_data(r2[1])
	return true
