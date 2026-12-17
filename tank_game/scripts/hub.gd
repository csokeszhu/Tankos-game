extends Node
class_name RoomHub
## The always-on server ("hub"): one process on the owner's machine, one public link.
## - serves the browser build and the JSON API on HTTP_PORT (the ngrok tunnel points here)
## - keeps the player profiles (ProfileStore) - created and used from the browser
## - starts one headless game-server process per room; each room listens on its own local WebSocket port and the
##   hub forwards /ws/<room id> to it, so every room is reachable through the single tunnel
## Rooms close themselves when they stay empty, or when the hub stops.

const ROOM_IDLE_GRACE := 90.0     # documented here, enforced by the room process (Net)
const ROOM_START_TIMEOUT := 45.0
const ROOM_NAME_MAX := 24

var http_port := 8060
var room_port_base := 9100
var max_rooms := 8
var data_dir := ""
var admin_token := ""
var public_url := ""
var web: Node
var store := ProfileStore.new()
var rooms := {}            # id -> {id, name, owner_id, owner_name, port, pid, token, created, team_size, difficulty}
## The always-on guard writes the current public tunnel address here (a Cloudflare quick tunnel gets a new
## address whenever it restarts); new rooms get the new invite link without restarting the hub.
var public_url_file := ""
var _tick := 0.0
var _crypto := Crypto.new()


func start() -> String:
	http_port = Net.HTTP_PORT
	admin_token = Net.admin_token
	public_url = Net.external_public_url.trim_suffix("/")
	if public_url != "":
		public_url += "/"
	data_dir = OS.get_user_data_dir().path_join("server_data")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data-dir="):
			data_dir = a.substr(11)
		elif a.begins_with("--room-port-base="):
			room_port_base = int(a.substr(17))
		elif a.begins_with("--max-rooms="):
			max_rooms = clampi(int(a.substr(12)), 1, 32)
		elif a.begins_with("--public-url-file="):
			public_url_file = a.substr(18)
	_read_public_url_file()
	data_dir = data_dir.replace("\\", "/").simplify_path()
	var e := store.open(data_dir)
	if e != "":
		return e
	DirAccess.make_dir_recursive_absolute(_rooms_dir())
	DirAccess.make_dir_recursive_absolute(_logs_dir())
	_clear_room_files()
	web = load("res://scripts/web_server.gd").new()
	web.name = "WebServer"
	web.api_handler = _api
	web.ws_router = _ws_route
	add_child(web)
	var site := ProjectSettings.globalize_path("res://").path_join("../web_build").simplify_path()
	var err: int = web.start(http_port, site, 0)
	if err != OK:
		return "A webszerver nem indult el a %d-es porton (%s)." % [http_port, error_string(err)]
	if not FileAccess.file_exists(site.path_join("index.html")):
		printerr("Figyelem: hiányzik a böngészős build (web_build). Futtasd: tank_game\\tools\\build_web.ps1")
	print("KÖZPONT fut: http://localhost:%d/  profilok: %d  adatok: %s" % [http_port, store.accounts.size(), data_dir])
	if public_url != "" and public_url_file == "":
		print("Publikus link: ", public_url)
	return ""


func _rooms_dir() -> String:
	return data_dir.path_join("rooms")


func _logs_dir() -> String:
	return data_dir.path_join("room_logs")


func _clear_room_files() -> void:
	var d := DirAccess.open(_rooms_dir())
	if d:
		for f in d.get_files():
			DirAccess.remove_absolute(_rooms_dir().path_join(f))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		for r in rooms.values():
			OS.kill(int(r.pid))
		rooms.clear()


func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 1.0
	_read_public_url_file()
	var now := Time.get_unix_time_from_system()
	for id in rooms.keys():
		var r: Dictionary = rooms[id]
		if not OS.is_process_running(int(r.pid)):
			print("Szoba bezárult: %s (%s)" % [r.name, id])
			_forget_room(id)
		elif _status(r).is_empty() and now - float(r.created) > ROOM_START_TIMEOUT:
			print("A szoba nem indult el időben, leállítom: %s" % r.name)
			OS.kill(int(r.pid))
			_forget_room(id)


func _read_public_url_file() -> void:
	if public_url_file == "" or not FileAccess.file_exists(public_url_file):
		return
	var u := FileAccess.get_file_as_string(public_url_file).strip_edges()
	if u != "" and not u.ends_with("/"):
		u += "/"
	if u != public_url and (u == "" or u.begins_with("http")):
		public_url = u
		print("Publikus link: ", public_url if public_url != "" else "(nincs)")


func _forget_room(id: String) -> void:
	rooms.erase(id)
	var f := _rooms_dir().path_join(id + ".json")
	if FileAccess.file_exists(f):
		DirAccess.remove_absolute(f)


# ============================================================================ WebSocket routing
func _ws_route(path: String) -> int:
	var id := path.trim_prefix("/ws/").trim_suffix("/")
	if rooms.has(id):
		return int(rooms[id].port)
	return -1


# ============================================================================ API
func _api(method: String, path: String, body: Dictionary) -> Dictionary:
	if path == "/api/info":
		return {"ok": true, "hub": true, "protocol": Net.PROTOCOL, "public_url": public_url,
			"version": str(ProjectSettings.get_setting("application/config/version", ""))}
	if method != "POST":
		return {"ok": false, "error": "POST kérés kell.", "_not_found": true}
	match path:
		"/api/room_alive":
			# a room process asking whether this hub still runs it (see Net._room_process)
			var rid := str(body.get("id", ""))
			return {"ok": rooms.has(rid) and str(rooms[rid].token) == str(body.get("token", ""))}
		"/api/register":
			var r := store.register(str(body.get("name", "")), str(body.get("password", "")))
			return _with_account(r)
		"/api/login":
			var r := store.login(str(body.get("name", "")), str(body.get("password", "")))
			return _with_account(r)
		"/api/logout":
			store.logout(str(body.get("token", "")))
			return {"ok": true}
	# everything below needs a logged-in profile
	var id := store.session_account(str(body.get("token", "")))
	if id == "":
		return {"ok": false, "code": "auth", "error": "Lépj be újra a profiloddal."}
	var admin := admin_token != "" and str(body.get("admin", "")) == admin_token
	match path:
		"/api/me":
			return {"ok": true, "name": store.account_name(id), "profile": store.profile_of(id), "admin": admin}
		"/api/action":
			var args: Variant = body.get("args", [])
			var r := store.action(id, str(body.get("op", "")), args if args is Array else [])
			r["profile"] = store.profile_of(id)
			return r
		"/api/rooms":
			var list: Array = []
			for r in rooms.values():
				list.append(_room_info(r, id, admin))
			list.sort_custom(func(a, b): return float(a.created) < float(b.created))
			return {"ok": true, "rooms": list, "max_rooms": max_rooms, "admin": admin}
		"/api/create_room":
			return _create_room(id, body, admin)
		"/api/join_room":
			var rid := str(body.get("id", ""))
			if not rooms.has(rid):
				return {"ok": false, "error": "Ez a szoba már nem létezik."}
			var r: Dictionary = rooms[rid]
			if _status(r).is_empty():
				return {"ok": false, "error": "A szoba még indul, próbáld újra pár másodperc múlva.", "starting": true}
			var owner := str(r.owner_id) == id or admin
			return {"ok": true, "ws_path": "/ws/" + rid, "token": str(r.token) if owner else "", "name": r.name}
		"/api/close_room":
			var rid := str(body.get("id", ""))
			if not rooms.has(rid):
				return {"ok": true}
			var r: Dictionary = rooms[rid]
			if str(r.owner_id) != id and not admin:
				return {"ok": false, "error": "Csak a szoba létrehozója zárhatja be."}
			OS.kill(int(r.pid))
			print("Szoba bezárva (%s): %s" % [store.account_name(id), r.name])
			_forget_room(rid)
			return {"ok": true}
	return {"ok": false, "error": "Ismeretlen kérés.", "_not_found": true}


func _with_account(r: Dictionary) -> Dictionary:
	if not bool(r.get("ok", false)):
		return r
	var id := str(r.id)
	r.erase("id")
	r["name"] = store.account_name(id)
	r["profile"] = store.profile_of(id)
	return r


# ============================================================================ rooms
func _status(r: Dictionary) -> Dictionary:
	var f := _rooms_dir().path_join(str(r.id) + ".json")
	if not FileAccess.file_exists(f):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(f))
	return parsed if parsed is Dictionary else {}


func _room_info(r: Dictionary, viewer: String, admin: bool) -> Dictionary:
	var st := _status(r)
	var players: Array = st.get("players", [])
	return {
		"id": r.id, "name": r.name, "owner": r.owner_name, "created": r.created,
		"mine": str(r.owner_id) == viewer, "can_close": str(r.owner_id) == viewer or admin,
		"ready": not st.is_empty(), "players": players, "count": players.size(),
		"in_battle": bool(st.get("in_battle", false)),
		"team_size": int(st.get("team_size", r.team_size)), "difficulty": int(st.get("difficulty", r.difficulty)),
	}


func _create_room(owner_id: String, body: Dictionary, admin: bool) -> Dictionary:
	var owner_name := store.account_name(owner_id)
	if not admin:
		for r in rooms.values():
			if str(r.owner_id) == owner_id:
				return {"ok": true, "existing": true, "room": _room_info(r, owner_id, admin)}
	if rooms.size() >= max_rooms:
		return {"ok": false, "error": "Most nem nyitható több szoba (legfeljebb %d). Lépj be egy meglévőbe." % max_rooms}
	var room_name := str(body.get("name", "")).strip_edges().replace("\n", " ").substr(0, ROOM_NAME_MAX)
	if room_name.length() < 2:
		room_name = "%s szobája" % owner_name
	var team_size := clampi(int(body.get("team_size", 5)), 1, 7)
	var difficulty := clampi(int(body.get("difficulty", 1)), 0, 2)
	var port := _free_port()
	if port <= 0:
		return {"ok": false, "error": "Nincs szabad hálózati port a szobának."}
	var id := _crypto.generate_random_bytes(4).hex_encode()
	while rooms.has(id):
		id = _crypto.generate_random_bytes(4).hex_encode()
	var token := _crypto.generate_random_bytes(9).hex_encode()
	var args := PackedStringArray([
		"--headless", "--path", ProjectSettings.globalize_path("res://").trim_suffix("/"),
		"--log-file", _logs_dir().path_join(id + ".log"),
		"--", "--dedicated", "--no-web", "--no-ngrok", "--no-profile",
		"--http-port=%d" % http_port, "--ws-port=%d" % port, "--admin-token=" + token,
		"--room-id=" + id, "--room-name=" + room_name.uri_encode(),
		"--room-status=" + _rooms_dir().path_join(id + ".json"),
		"--size=%d" % team_size, "--difficulty=%d" % difficulty,
	])
	if public_url != "":
		args.append("--public-url=" + public_url)
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid <= 0:
		return {"ok": false, "error": "A szoba szervere nem indult el."}
	rooms[id] = {"id": id, "name": room_name, "owner_id": owner_id, "owner_name": owner_name, "port": port,
		"pid": pid, "token": token, "created": Time.get_unix_time_from_system(),
		"team_size": team_size, "difficulty": difficulty}
	print("Új szoba: %s (%s), létrehozta: %s, port %d, pid %d" % [room_name, id, owner_name, port, pid])
	return {"ok": true, "room": _room_info(rooms[id], owner_id, admin)}


func _free_port() -> int:
	var used := {}
	for r in rooms.values():
		used[int(r.port)] = true
	for p in range(room_port_base, room_port_base + max_rooms * 4):
		if used.has(p):
			continue
		var probe := TCPServer.new()
		if probe.listen(p) == OK:
			probe.stop()
			return p
	return -1
