extends Node
## Client side of the room hub's JSON API (autoload "Api").
## When the page is served by a hub (always-on server), players log in to a server profile and pick rooms from
## the Szobák menu. On any other server (or the desktop client) `enabled` stays false and the game keeps the
## local profile and the old single-room flow.

signal sync_failed(message: String)

var enabled := false          # the page's server is a room hub
var base_url := ""            # http(s)://host[:port]
var account_name := ""
var public_url := ""
var _actions: Array = []      # queued [op, args]
var _action_busy := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		base_url = str(JavaScriptBridge.eval("window.location.origin"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--api-base="):      # desktop testing against a hub
			base_url = a.substr(11).trim_suffix("/")


## Admin (server owner) token of the page: ?admin=<token>.
func admin_token() -> String:
	for a in Game.dbg_args:
		if a.begins_with("--admin="):
			return a.substr(8)
	return ""


## One JSON request; always returns a dictionary with "ok" (and "error" on failure).
func call_api(path: String, body: Dictionary = {}, method := HTTPClient.METHOD_POST, timeout := 10.0) -> Dictionary:
	if base_url == "":
		return {"ok": false, "error": "Nincs szerver."}
	var req := HTTPRequest.new()
	req.timeout = timeout
	add_child(req)
	var headers := PackedStringArray(["Content-Type: application/json", "ngrok-skip-browser-warning: 1"])
	var err := req.request(base_url + path, headers, method, "" if method == HTTPClient.METHOD_GET else JSON.stringify(body))
	if err != OK:
		req.queue_free()
		return {"ok": false, "error": "Nem sikerült elküldeni a kérést (%s)." % error_string(err)}
	var res: Array = await req.request_completed
	req.queue_free()
	var result: int = res[0]
	var code: int = res[1]
	if result != HTTPRequest.RESULT_SUCCESS:
		print("API hiba: ", path, " result=", result)
		return {"ok": false, "error": "Nem érem el a szervert.", "offline": true}
	var parsed: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if not (parsed is Dictionary):
		return {"ok": false, "error": "Hibás válasz a szervertől (HTTP %d)." % code, "http": code}
	parsed["http"] = code
	return parsed


## Is the page's server a room hub? Sets `enabled`.
func probe() -> bool:
	if base_url == "":
		enabled = false
		return false
	var r := {}
	# The first frames of the browser build can take seconds (they count toward HTTPRequest's timeout), and a
	# busy or just-restarting server must not drop the page into the old local mode: long timeout + retries.
	for attempt in 3:
		r = await call_api("/api/info", {}, HTTPClient.METHOD_GET, 20.0)
		if not bool(r.get("offline", false)):
			break
		await get_tree().create_timer(1.0).timeout
	enabled = bool(r.get("ok", false)) and bool(r.get("hub", false))
	public_url = str(r.get("public_url", ""))
	return enabled


# ============================================================================ account
func _logged_in(r: Dictionary) -> void:
	account_name = str(r.get("name", ""))
	if r.has("token"):
		Game.account_token = str(r.token)
		Game.save_settings()
	Game.player_name = account_name
	Game.remote_profile = true
	Game.apply_server_profile(r.get("profile", {}))


## Log in with the remembered token. Returns true when the session is still valid.
func resume() -> bool:
	if Game.account_token == "":
		return false
	var r := await call_api("/api/me", {"token": Game.account_token})
	if bool(r.get("ok", false)):
		_logged_in(r)
		return true
	if not bool(r.get("offline", false)):
		Game.account_token = ""       # expired or deleted on the server
		Game.save_settings()
	return false


func login(name: String, password: String) -> Dictionary:
	var r := await call_api("/api/login", {"name": name, "password": password})
	if bool(r.get("ok", false)):
		_logged_in(r)
	return r


func register(name: String, password: String) -> Dictionary:
	var r := await call_api("/api/register", {"name": name, "password": password})
	if bool(r.get("ok", false)):
		_logged_in(r)
	return r


func logout() -> void:
	var token := Game.account_token
	Game.account_token = ""
	Game.save_settings()
	account_name = ""
	_actions.clear()
	Game.use_local_profile()
	if token != "":
		await call_api("/api/logout", {"token": token})


# ============================================================================ profile actions
## Research, purchase, loadout and reward changes are sent in order; the server's profile is applied once the
## queue is empty (so a slower earlier answer never undoes a newer local change).
func push_action(op: String, args: Array) -> void:
	_actions.append([op, args])
	if not _action_busy:
		_run_actions()


func _run_actions() -> void:
	_action_busy = true
	var last: Dictionary = {}
	while not _actions.is_empty():
		var a: Array = _actions.pop_front()
		var r := await call_api("/api/action", {"token": Game.account_token, "op": a[0], "args": a[1]})
		if r.has("profile"):
			last = r
		if not bool(r.get("ok", false)):
			if r.get("error", "") != "":
				sync_failed.emit(str(r.error))
			if str(r.get("code", "")) == "auth":
				_actions.clear()
				_action_busy = false
				Game.goto_profile()
				return
	_action_busy = false
	if not last.is_empty() and Game.remote_profile:
		Game.apply_server_profile(last.profile)


# ============================================================================ rooms
func list_rooms() -> Dictionary:
	return await call_api("/api/rooms", {"token": Game.account_token, "admin": admin_token()}, HTTPClient.METHOD_POST, 6.0)


func create_room(room_name: String, team_size: int, difficulty: int) -> Dictionary:
	return await call_api("/api/create_room", {"token": Game.account_token, "admin": admin_token(),
		"name": room_name, "team_size": team_size, "difficulty": difficulty})


func join_room(room_id: String) -> Dictionary:
	return await call_api("/api/join_room", {"token": Game.account_token, "admin": admin_token(), "id": room_id})


func close_room(room_id: String) -> Dictionary:
	return await call_api("/api/close_room", {"token": Game.account_token, "admin": admin_token(), "id": room_id})


## ws(s)://<page host>/ws/<room>
func room_ws_url(ws_path: String) -> String:
	var u := base_url
	if u.begins_with("https://"):
		return "wss://" + u.substr(8) + ws_path
	if u.begins_with("http://"):
		return "ws://" + u.substr(7) + ws_path
	return ""
