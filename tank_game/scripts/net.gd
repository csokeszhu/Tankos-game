extends Node
## Multiplayer layer (autoload "Net").
## Host: WebSocketMultiplayerPeer server + built-in web server (serves the browser build and proxies /ws)
##       + ngrok tunnel -> invite link. Clients: browser (auto-connects to the page's host) or desktop.
## All RPCs live on this autoload so node paths are identical on every peer.

signal lobby_updated
signal status_changed

var WS_PORT := 9080
var HTTP_PORT := 8060
const PROTOCOL := 5

var online := false
var is_host := false
var my_name := "Játékos"
var players := {}                 # peer id -> {name, team, tank, ready}
var settings := {"team_size": 5, "difficulty": 1}
var public_url := ""
var local_url := ""
var status := ""
var chat: Array = []
var in_battle := false
var battle_config := {}
var web: Node = null
var ngrok_pid := -1
var ngrok_poll := 0.0
var ngrok_tries := 0
var ngrok_started := false
var http: HTTPRequest
var net_peer: WebSocketMultiplayerPeer
## Browser host: the room creator's machine runs this process headless (no window, no tank of its own) and the
## creator plays in the browser like everyone else; the page opened with ?admin=<token> is the host (owner).
var dedicated := false
var owner_id := 1
var admin_token := ""
var external_public_url := ""
## Room hub (always-on server): profiles + room list; it starts one dedicated room process per room (see hub.gd).
var hub_mode := false
## Room process started by the hub: no web server of its own, writes its state for the hub's room list.
var room_id := ""
var room_name := ""
var room_status_path := ""
var no_web := false
var _hub_check: HTTPRequest
var _hub_misses := 0
var join_token := ""              # owner token of the room we are joining (room creator), see Api.join_room
const MAX_HUMANS := 14
const ROOM_IDLE_QUIT := 90.0
var _room_tick := 0.0
var _room_empty_for := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--http-port="):
			HTTP_PORT = int(a.substr(12))
		elif a.begins_with("--ws-port="):
			WS_PORT = int(a.substr(10))
		elif a == "--dedicated":
			dedicated = true
		elif a == "--hub":
			hub_mode = true
		elif a == "--no-web":
			no_web = true
		elif a.begins_with("--room-id="):
			room_id = a.substr(10)
		elif a.begins_with("--room-name="):
			room_name = a.substr(12).uri_decode()
		elif a.begins_with("--room-status="):
			room_status_path = a.substr(14)
		elif a.begins_with("--admin-token="):
			admin_token = a.substr(14)
		elif a.begins_with("--public-url="):
			external_public_url = a.substr(13)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)
	http = HTTPRequest.new()
	http.timeout = 3.0
	add_child(http)
	http.request_completed.connect(_on_ngrok_api)
	if room_id != "":
		_hub_check = HTTPRequest.new()
		_hub_check.timeout = 3.0
		add_child(_hub_check)
		_hub_check.request_completed.connect(_on_hub_check)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_kill_ngrok()


func _set_status(s: String) -> void:
	status = s
	status_changed.emit()


func my_id() -> int:
	return multiplayer.get_unique_id() if online else 1


func battle() -> Node:
	var c: Node = Game.current
	if c and is_instance_valid(c) and c.name == "Battle" and c.is_inside_tree():
		return c
	return null


# ============================================================================ host
func host(p_name: String) -> String:
	leave()
	net_peer = WebSocketMultiplayerPeer.new()
	net_peer.inbound_buffer_size = 1048576
	net_peer.handshake_timeout = 15.0
	net_peer.outbound_buffer_size = 4 * 1048576
	net_peer.max_queued_packets = 16384
	var err := net_peer.create_server(WS_PORT)
	if err != OK:
		return "Nem sikerült megnyitni a %d-es portot (%s). Fut már egy szoba?" % [WS_PORT, error_string(err)]
	multiplayer.multiplayer_peer = net_peer
	online = true
	is_host = true
	in_battle = false
	my_name = p_name
	players = {} if dedicated else {1: {"name": p_name, "team": 0, "tank": Game.selected_tank,
		"loadout": Game.get_loadout(Game.selected_tank), "ready": true}}
	owner_id = 0 if dedicated else 1
	if dedicated and admin_token == "":
		var c := Crypto.new()
		admin_token = c.generate_random_bytes(6).hex_encode()
	chat = []
	local_url = "http://localhost:%d/" % HTTP_PORT
	if room_name != "":
		settings["room_name"] = room_name
	if not no_web:
		web = load("res://scripts/web_server.gd").new()
		web.name = "WebServer"
		add_child(web)
		var dir := ProjectSettings.globalize_path("res://").path_join("../web_build").simplify_path()
		var e2: int = web.start(HTTP_PORT, dir, WS_PORT)
		if e2 != OK:
			_set_status("A webszerver nem indult el a %d-es porton (%s)." % [HTTP_PORT, error_string(e2)])
		elif not FileAccess.file_exists(dir.path_join("index.html")):
			_set_status("Figyelem: hiányzik a böngészős build (web_build). Futtasd: tank_game\\tools\\build_web.ps1")
	_start_ngrok()
	_write_room_status()
	_broadcast_lobby()
	return ""


func _start_ngrok() -> void:
	public_url = ""
	if room_id != "":
		# room of the hub: the invite link is the hub's link plus the room id
		var base := external_public_url.trim_suffix("/") + "/" if external_public_url != "" else local_url
		public_url = base + "?room=" + room_id
		ngrok_poll = 0.0
		_set_status("Szoba: " + room_name)
		return
	if external_public_url != "":
		public_url = external_public_url.trim_suffix("/") + "/"
		ngrok_poll = 0.0
		_set_status("Az állandó szerver fut: " + public_url)
		return
	if OS.get_cmdline_user_args().has("--no-ngrok"):
		_set_status("Helyi teszt mód (ngrok nélkül): " + local_url)
		return
	ngrok_tries = 0
	ngrok_started = false
	ngrok_poll = 0.01
	_set_status("Meghívó link készítése (ngrok)...")


func _process(dt: float) -> void:
	if room_id != "" and online and is_host:
		_room_process(dt)
	if not (online and is_host) or public_url != "" or ngrok_poll <= 0.0:
		return
	ngrok_poll -= dt
	if ngrok_poll <= 0.0 and http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		http.request("http://127.0.0.1:4040/api/tunnels")


func _on_ngrok_api(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not (online and is_host):
		return
	var found := ""
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var j: Variant = JSON.parse_string(body.get_string_from_utf8())
		if j is Dictionary and j.has("tunnels"):
			for t in j.tunnels:
				var addr := str(t.get("config", {}).get("addr", ""))
				var pu := str(t.get("public_url", ""))
				if addr.ends_with(":%d" % HTTP_PORT) or addr == str(HTTP_PORT):
					if pu.begins_with("https") or found == "":
						found = pu
	if found != "":
		public_url = found.trim_suffix("/") + "/"
		ngrok_poll = 0.0
		_set_status("A meghívó link kész - küldd el a barátaidnak!")
		_broadcast_lobby()
		return
	ngrok_tries += 1
	if OS.get_cmdline_user_args().has("--no-ngrok"):
		_set_status("Helyi teszt mód (ngrok nélkül): " + local_url)
		ngrok_poll = 0.0
		return
	if not ngrok_started:
		# nothing running on :4040 for our port -> start our own agent
		ngrok_started = true
		ngrok_pid = OS.create_process("ngrok", PackedStringArray(["http", str(HTTP_PORT), "--log", "stdout"]))
		if ngrok_pid < 0:
			_set_status("Az ngrok nem indult el. Indítsd kézzel: ngrok http %d  (helyi teszt: %s)" % [HTTP_PORT, local_url])
			ngrok_poll = 0.0
			return
	if ngrok_tries > 25:
		_set_status("Nem kaptam ngrok linket. Indítsd kézzel egy terminálban: ngrok http %d" % HTTP_PORT)
		ngrok_poll = 4.0
		ngrok_tries = 0
		return
	ngrok_poll = 1.0


## Room process: keep the hub's room list up to date, and quit when the hub is gone or the room stays empty.
func _room_process(dt: float) -> void:
	_room_empty_for = _room_empty_for + dt if players.is_empty() else 0.0
	_room_tick -= dt
	if _room_tick > 0.0:
		return
	_room_tick = 2.0
	_write_room_status()
	if _room_empty_for > ROOM_IDLE_QUIT:
		print("A szoba %d másodperce üres - bezárul." % int(ROOM_IDLE_QUIT))
		_quit_room()
		return
	if _hub_check.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_hub_check.request("http://127.0.0.1:%d/api/room_alive" % HTTP_PORT, PackedStringArray(["Content-Type: application/json"]),
			HTTPClient.METHOD_POST, JSON.stringify({"id": room_id, "token": admin_token}))


## The hub answers whether it still runs this room; a restarted hub (or none at all) means the room is orphaned.
func _on_hub_check(result: int, _code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_hub_misses += 1
		if _hub_misses >= 8:
			print("A központ nem érhető el - a szoba bezárul.")
			_quit_room()
		return
	var j: Variant = JSON.parse_string(body.get_string_from_utf8())
	if j is Dictionary and not bool(j.get("ok", false)):
		print("A központ már nem tartja nyilván a szobát - a szoba bezárul.")
		_quit_room()
		return
	_hub_misses = 0


func _quit_room() -> void:
	if room_status_path != "" and FileAccess.file_exists(room_status_path):
		DirAccess.remove_absolute(room_status_path)
	leave()
	get_tree().quit()


func _write_room_status() -> void:
	if room_status_path == "" or not is_host:
		return
	var names: Array = []
	var ids: Array = players.keys()
	ids.sort()
	for id in ids:
		names.append(str(players[id].name))
	var owner_name := str(players[owner_id].name) if players.has(owner_id) else ""
	var data := {"id": room_id, "name": room_name, "players": names, "owner_name": owner_name,
		"in_battle": in_battle, "team_size": int(settings.get("team_size", 5)),
		"difficulty": int(settings.get("difficulty", 1)), "t": Time.get_unix_time_from_system()}
	var tmp := room_status_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	if FileAccess.file_exists(room_status_path):
		DirAccess.remove_absolute(room_status_path)
	DirAccess.rename_absolute(tmp, room_status_path)


func _kill_ngrok() -> void:
	if ngrok_pid > 0:
		OS.kill(ngrok_pid)
		ngrok_pid = -1


# ============================================================================ client
static func to_ws_url(u: String) -> String:
	u = u.strip_edges()
	if u == "":
		return ""
	var scheme := "ws://"
	if u.begins_with("https://") or u.begins_with("wss://"):
		scheme = "wss://"
	for p in ["https://", "http://", "wss://", "ws://"]:
		if u.begins_with(p):
			u = u.substr(p.length())
	var slash := u.find("/")
	if slash >= 0:
		u = u.substr(0, slash)
	return scheme + u + "/ws"


func page_ws_url() -> String:
	if not OS.has_feature("web"):
		return ""
	var proto := str(JavaScriptBridge.eval("window.location.protocol"))
	var hst := str(JavaScriptBridge.eval("window.location.host"))
	return ("wss://" if proto == "https:" else "ws://") + hst + "/ws"


func join(url: String, p_name: String) -> String:
	leave()
	var ws := url if url.begins_with("ws://") or url.begins_with("wss://") else to_ws_url(url)
	if ws == "":
		return "Adj meg egy címet (a meghívó linket)."
	net_peer = WebSocketMultiplayerPeer.new()
	net_peer.inbound_buffer_size = 4 * 1048576
	net_peer.handshake_timeout = 15.0
	net_peer.max_queued_packets = 16384
	var err := net_peer.create_client(ws)
	if err != OK:
		return "Nem sikerült csatlakozni: %s" % error_string(err)
	multiplayer.multiplayer_peer = net_peer
	online = true
	is_host = false
	my_name = p_name
	chat = []
	_set_status("Csatlakozás: %s ..." % ws)
	return ""


func leave() -> void:
	if web:
		web.stop()
		web.queue_free()
		web = null
	_kill_ngrok()
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	online = false
	is_host = false
	in_battle = false
	players = {}
	public_url = ""


func _on_connected() -> void:
	_set_status("Kapcsolódva, belépés a lobbiba...")
	var token := join_token
	if token == "":
		for a in Game.dbg_args:
			if a.begins_with("--admin="):
				token = a.substr(8)
	_register.rpc_id(1, my_name, Game.selected_tank, PROTOCOL, token, Game.get_loadout(Game.selected_tank))


func _on_failed() -> void:
	online = false
	multiplayer.multiplayer_peer = null
	_set_status("Nem sikerült csatlakozni a szobához.")
	Game.goto_garage()


func _on_server_gone() -> void:
	online = false
	multiplayer.multiplayer_peer = null
	players = {}
	in_battle = false
	_set_status("A host bezárta a szobát vagy megszakadt a kapcsolat.")
	Game.goto_garage()


func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if not is_host:
		return
	if players.has(id):
		add_chat_system("%s kilépett." % players[id].name)
		players.erase(id)
	if id == owner_id:
		owner_id = 0     # the room creator left - the room waits until they come back
		if room_id != "" and not players.is_empty():
			# hub room: the longest-present player takes over (the creator gets it back on rejoining)
			var rest: Array = players.keys()
			rest.sort()
			_set_owner(int(rest[0]))
			add_chat_system("%s lett a szoba vezetője." % players[owner_id].name)
	var b := battle()
	if b:
		b.net_peer_left(id)
	_broadcast_lobby()


# ============================================================================ lobby
@rpc("any_peer", "reliable")
func _register(p_name: String, tank: String, proto: int, token: String, loadout: Dictionary) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	if proto != PROTOCOL:
		_kicked.rpc_id(id, "Eltérő játékverzió - frissítsd az oldalt (Ctrl+F5).")
		return
	if players.size() >= MAX_HUMANS:
		_kicked.rpc_id(id, "A szoba megtelt (%d játékos)." % MAX_HUMANS)
		return
	var n := p_name.strip_edges().substr(0, 16)
	if n == "":
		n = "Játékos"
	var taken := []
	for p in players.values():
		taken.append(p.name)
	var base := n
	var k := 2
	while taken.has(n):
		n = "%s %d" % [base, k]
		k += 1
	var counts := [0, 0]
	for p in players.values():
		counts[p.team] += 1
	var team := 0 if counts[0] <= counts[1] else 1
	var chosen_tank := tank if Game.is_tank_id(tank) else "t34"
	var chosen_loadout := loadout if Game.loadout_is_compatible(chosen_tank, loadout) else Game.default_loadout(chosen_tank)
	players[id] = {"name": n, "team": team, "tank": chosen_tank,
		"loadout": chosen_loadout, "ready": false}
	add_chat_system("%s csatlakozott." % n)
	if dedicated and admin_token != "" and token == admin_token:
		_set_owner(id)
	_broadcast_lobby()


@rpc("authority", "reliable")
func _kicked(reason: String) -> void:
	_set_status(reason)
	leave()
	Game.goto_garage()


func request(field: String, value: Variant) -> void:
	if is_host:
		_apply_request(1, field, value)
	else:
		_request.rpc_id(1, field, value)


@rpc("any_peer", "reliable")
func _request(field: String, value: Variant) -> void:
	if is_host:
		_apply_request(multiplayer.get_remote_sender_id(), field, value)


func _apply_request(id: int, field: String, value: Variant) -> void:
	if not players.has(id):
		return
	match field:
		"team":
			players[id].team = clampi(int(value), 0, 1)
			players[id].ready = id == owner_id
		"tank":
			if Game.is_tank_id(str(value)):
				players[id].tank = str(value)
				players[id]["loadout"] = Game.default_loadout(str(value))
		"loadout":
			if Game.loadout_is_compatible(str(players[id].tank), value):
				players[id]["loadout"] = Game.normalize_loadout(str(players[id].tank), value)
		"ready":
			players[id].ready = bool(value)
	_broadcast_lobby()


func set_setting(key: String, value: Variant) -> void:
	if is_host:
		settings[key] = value
		_broadcast_lobby()
	elif is_owner():
		_owner_cmd.rpc_id(1, "setting", [key, value])


## Lobby owner: the host itself, or on a dedicated server the player picked by _set_owner().
func is_owner() -> bool:
	return online and my_id() == owner_id


func owner_start() -> void:
	if is_host:
		start_battle()
	elif is_owner():
		_owner_cmd.rpc_id(1, "start", [])


@rpc("any_peer", "reliable")
func _owner_cmd(cmd: String, args: Array) -> void:
	if not is_host or multiplayer.get_remote_sender_id() != owner_id:
		return
	match cmd:
		"setting":
			if str(args[0]) in ["team_size", "difficulty"]:
				settings[str(args[0])] = int(args[1])
				_broadcast_lobby()
		"start":
			if all_ready() and not in_battle:
				start_battle()



func _set_owner(id: int) -> void:
	owner_id = id
	if players.has(id):
		players[id].ready = true
	_broadcast_lobby()



func _broadcast_lobby() -> void:
	if not online:
		return
	if is_host:
		_lobby_state.rpc(players, settings, public_url, in_battle, owner_id)
		_write_room_status()
	lobby_updated.emit()


@rpc("authority", "reliable")
func _lobby_state(p: Dictionary, s: Dictionary, url: String, ib: bool, own: int) -> void:
	players = p
	owner_id = own
	settings = s
	public_url = url
	in_battle = ib
	if status.begins_with("Csatlakozás") or status.begins_with("Kapcsolódva"):
		_set_status("A lobbiban vagy.")
	if Game.current and Game.current.name == "Garage":
		Game.goto_lobby()
	if Game.auto_ready and not in_battle and players.has(my_id()) and not players[my_id()].ready:
		request("ready", true)
	lobby_updated.emit()


func send_chat(text: String) -> void:
	text = text.strip_edges().substr(0, 160)
	if text == "":
		return
	if is_host:
		_chat_msg.rpc(players[1].name if players.has(1) else "szerver", text)
	else:
		_chat_req.rpc_id(1, text)


@rpc("any_peer", "reliable")
func _chat_req(text: String) -> void:
	if is_host:
		var id := multiplayer.get_remote_sender_id()
		if players.has(id):
			_chat_msg.rpc(players[id].name, text.substr(0, 160))


@rpc("authority", "call_local", "reliable")
func _chat_msg(who: String, text: String) -> void:
	chat.append("[%s] %s" % [who, text])
	if chat.size() > 60:
		chat.pop_front()
	lobby_updated.emit()


func add_chat_system(text: String) -> void:
	if is_host:
		_chat_msg.rpc("*", text)


func all_ready() -> bool:
	for id in players:
		if not players[id].ready:
			return false
	return true


func start_battle() -> void:
	if not is_host:
		return
	var humans := [[], []]
	var ids: Array = players.keys()
	ids.sort()
	var human_level_sum := 0.0
	var allow_special := false
	for id in ids:
		humans[players[id].team].append(id)
		human_level_sum += float(Game.match_tier(str(players[id].tank)))
		if Game.is_special_tank(str(players[id].tank)):
			allow_special = true
	var average_level := human_level_sum / maxf(1.0, float(ids.size()))
	var size := maxi(int(settings.team_size), maxi(humans[0].size(), humans[1].size()))
	var slots: Array = []
	for team in 2:
		var bot_names: Array = (Game.ALLY_NAMES if team == 0 else Game.ENEMY_NAMES).duplicate()
		bot_names.shuffle()
		var team_slots: Array = []
		for id in humans[team]:
			var human_tank := str(players[id].tank)
			var human_loadout: Dictionary = players[id].get("loadout", Game.default_loadout(human_tank))
			if not Game.loadout_is_compatible(human_tank, human_loadout):
				human_loadout = Game.default_loadout(human_tank)
			team_slots.append({"team": team, "tank": human_tank, "name": players[id].name,
				"peer": id, "loadout": human_loadout})
		var b := 0
		while team_slots.size() < size:
			var tank: String = Game.bot_tank_for_level(average_level, allow_special)
			var bot_loadout := Game.bot_loadout(tank, randf() < 0.3)
			team_slots.append({"team": team, "tank": tank, "name": "[BOT] " + str(bot_names[b % bot_names.size()]),
				"peer": 0, "loadout": bot_loadout})
			b += 1
		slots.append_array(team_slots)
	var cfg := {"slots": slots, "difficulty": int(settings.difficulty)}
	in_battle = true
	for id in players:
		players[id].ready = id == owner_id
	_broadcast_lobby()
	_start.rpc(cfg)


@rpc("authority", "call_local", "reliable")
func _start(cfg: Dictionary) -> void:
	battle_config = cfg
	in_battle = true
	Game.goto_battle()


func battle_over() -> void:
	if is_host:
		in_battle = false
		_broadcast_lobby()


# ============================================================================ battle relay
func send_state(arr: PackedFloat32Array) -> void:
	if online and multiplayer.has_multiplayer_peer():
		_c_state.rpc_id(1, arr)


@rpc("any_peer", "unreliable_ordered")
func _c_state(arr: PackedFloat32Array) -> void:
	var b := battle()
	if is_host and b:
		b.net_remote_state(multiplayer.get_remote_sender_id(), arr)


func send_fire(origin: Vector3, dir: Vector3, seq: int) -> void:
	_c_fire.rpc_id(1, origin, dir, seq)


@rpc("any_peer", "reliable")
func _c_fire(origin: Vector3, dir: Vector3, seq: int) -> void:
	var b := battle()
	if is_host and b:
		b.net_remote_fire(multiplayer.get_remote_sender_id(), origin, dir, seq)


func send_loaded() -> void:
	_c_loaded.rpc_id(1)


@rpc("any_peer", "reliable")
func _c_loaded() -> void:
	var b := battle()
	if is_host and b:
		b.net_client_loaded(multiplayer.get_remote_sender_id())


func send_snapshot_to(peer: int, arr: PackedFloat32Array) -> void:
	_s_snap.rpc_id(peer, arr)


@rpc("authority", "unreliable_ordered")
func _s_snap(arr: PackedFloat32Array) -> void:
	var b := battle()
	if b:
		b.net_snapshot(arr)


func send_event(kind: String, data: Array) -> void:
	if online and is_host:
		_s_event.rpc(kind, data)


@rpc("authority", "reliable")
func _s_event(kind: String, data: Array) -> void:
	var b := battle()
	if b:
		b.net_event(kind, data)
