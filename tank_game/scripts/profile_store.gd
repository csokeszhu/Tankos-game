extends RefCounted
class_name ProfileStore
## Server-side player profiles for the room hub (runs on the server owner's machine).
## Layout under the data directory:
##   profiles/<id>.json  - one account: name, password salt+hash, game profile (XP, silver, tanks, modules)
##   sessions.json       - login tokens -> account id (the browser remembers its token)
## The game rules (research, purchases, rewards) are the same Game functions the client uses: the store swaps
## the account's profile into Game.profile, runs the action and saves the result.

const HASH_ROUNDS := 3000
const SESSION_DAYS := 120
const NAME_MIN := 3
const NAME_MAX := 16
const PASSWORD_MIN := 4
const PASSWORD_MAX := 64
const LOCK_AFTER := 5
const LOCK_SECONDS := 30
const REWARD_MIN_INTERVAL := 20.0
const ACTIONS := ["research_module", "buy_module", "research_tank", "buy_tank", "set_loadout_slot", "battle_reward"]

var dir := ""
var accounts := {}        # id -> {id, name, salt, hash, created, profile}
var by_name := {}         # lower-case name -> id
var sessions := {}        # token -> {id, created}
var _fails := {}          # lower-case name -> {count, until}
var _last_reward := {}    # id -> unix time of the last accepted battle reward
var _name_re := RegEx.new()
var _crypto := Crypto.new()


func open(data_dir: String) -> String:
	dir = data_dir
	_name_re.compile("^[\\p{L}\\p{N}][\\p{L}\\p{N} _.\\-]*$")
	var err := DirAccess.make_dir_recursive_absolute(dir.path_join("profiles"))
	if err != OK and not DirAccess.dir_exists_absolute(dir.path_join("profiles")):
		return "Nem hozható létre az adatmappa: %s (%s)" % [dir, error_string(err)]
	accounts.clear()
	by_name.clear()
	var d := DirAccess.open(dir.path_join("profiles"))
	if d:
		for f in d.get_files():
			if not f.ends_with(".json"):
				continue
			var acc: Variant = _read_json(dir.path_join("profiles").path_join(f))
			if acc is Dictionary and acc.has("id") and acc.has("name"):
				if not (acc.get("profile") is Dictionary):
					acc["profile"] = {}
				accounts[str(acc.id)] = acc
				by_name[str(acc.name).to_lower()] = str(acc.id)
	var s: Variant = _read_json(dir.path_join("sessions.json"))
	sessions = s if s is Dictionary else {}
	_expire_sessions()
	return ""


# ============================================================================ accounts
func check_name(name: String) -> String:
	var n := name.strip_edges()
	if n.length() < NAME_MIN or n.length() > NAME_MAX:
		return "A profilnév %d–%d karakter legyen." % [NAME_MIN, NAME_MAX]
	if _name_re.search(n) == null:
		return "A profilnévben csak betű, szám, szóköz, pont, kötőjel és aláhúzás lehet."
	if n.begins_with("[BOT]"):
		return "Ez a név nem használható."
	return ""


func register(name: String, password: String) -> Dictionary:
	var n := name.strip_edges()
	var e := check_name(n)
	if e != "":
		return {"ok": false, "error": e}
	if password.length() < PASSWORD_MIN or password.length() > PASSWORD_MAX:
		return {"ok": false, "error": "A jelszó %d–%d karakter legyen." % [PASSWORD_MIN, PASSWORD_MAX]}
	if by_name.has(n.to_lower()):
		return {"ok": false, "error": "Ez a profilnév már foglalt. Ha a tiéd, lépj be vele."}
	var id := _crypto.generate_random_bytes(8).hex_encode()
	while accounts.has(id):
		id = _crypto.generate_random_bytes(8).hex_encode()
	var salt := _crypto.generate_random_bytes(16).hex_encode()
	var acc := {
		"id": id, "name": n, "salt": salt, "hash": _hash(password, salt),
		"created": Time.get_datetime_string_from_system(true), "profile": {},
	}
	accounts[id] = acc
	by_name[n.to_lower()] = id
	# a fresh profile: the same starting state a local player gets
	with_profile(id, func(): return true)
	return {"ok": true, "token": _new_session(id), "id": id}


func login(name: String, password: String) -> Dictionary:
	var key := name.strip_edges().to_lower()
	var now := Time.get_unix_time_from_system()
	var f: Dictionary = _fails.get(key, {})
	if float(f.get("until", 0.0)) > now:
		return {"ok": false, "error": "Túl sok hibás próbálkozás. Várj %d másodpercet." % int(ceil(float(f.until) - now))}
	var id := str(by_name.get(key, ""))
	if id == "" or not _password_ok(accounts[id], password):
		var count := int(f.get("count", 0)) + 1
		_fails[key] = {"count": 0 if count >= LOCK_AFTER else count,
			"until": now + LOCK_SECONDS if count >= LOCK_AFTER else 0.0}
		return {"ok": false, "error": "Hibás profilnév vagy jelszó."}
	_fails.erase(key)
	return {"ok": true, "token": _new_session(id), "id": id}


func session_account(token: String) -> String:
	if token == "" or not sessions.has(token):
		return ""
	var id := str(sessions[token].get("id", ""))
	return id if accounts.has(id) else ""


func logout(token: String) -> void:
	if sessions.erase(token):
		_save_sessions()


func account_name(id: String) -> String:
	return str(accounts.get(id, {}).get("name", ""))


func profile_of(id: String) -> Dictionary:
	return accounts.get(id, {}).get("profile", {})


# ============================================================================ game actions
## Runs fn with the account's profile installed as Game.profile, then stores the (possibly changed) profile.
func with_profile(id: String, fn: Callable) -> Variant:
	var acc: Dictionary = accounts[id]
	var keep_profile: Dictionary = Game.profile
	var keep_enabled: bool = Game.profile_enabled
	var keep_sink: Callable = Game.profile_sink
	var keep_reward: Dictionary = Game.last_reward
	var keep_remote: bool = Game.remote_profile
	Game.profile = acc.get("profile", {})
	Game.profile_enabled = true
	Game.remote_profile = false
	Game.profile_sink = func(): pass
	if Game.profile.is_empty():
		Game.profile = Game._default_profile()
	Game._normalize_profile()
	var result: Variant = fn.call()
	acc["profile"] = Game.profile
	Game.profile = keep_profile
	Game.profile_enabled = keep_enabled
	Game.profile_sink = keep_sink
	Game.last_reward = keep_reward
	Game.remote_profile = keep_remote
	_save_account(id)
	return result


func action(id: String, op: String, args: Array) -> Dictionary:
	if not ACTIONS.has(op):
		return {"ok": false, "error": "Ismeretlen művelet."}
	for a in args:
		if not (a is String or a is Dictionary or a is float or a is int):
			return {"ok": false, "error": "Hibás kérés."}
	var done := false
	var extra := {}
	match op:
		"research_module", "buy_module":
			if args.size() == 2:
				done = with_profile(id, func(): return Game.call(op, str(args[0]), str(args[1])))
		"research_tank", "buy_tank":
			if args.size() == 1:
				done = with_profile(id, func(): return Game.call(op, str(args[0])))
		"set_loadout_slot":
			if args.size() == 3:
				done = with_profile(id, func(): return Game.set_loadout_slot(str(args[0]), str(args[1]), str(args[2])))
		"battle_reward":
			if args.size() == 3 and args[1] is Dictionary:
				var now := Time.get_unix_time_from_system()
				if now - float(_last_reward.get(id, 0.0)) < REWARD_MIN_INTERVAL:
					return {"ok": false, "error": "A jutalmat már jóváírtuk."}
				var stats := _clean_stats(args[1])
				var res := str(args[2])
				if not res in ["win", "lose", "draw"]:
					res = "draw"
				var reward: Variant = with_profile(id, func(): return Game.battle_reward(str(args[0]), stats, res))
				done = reward is Dictionary and not (reward as Dictionary).is_empty()
				if done:
					_last_reward[id] = now
					extra["reward"] = reward
	var out := {"ok": done}
	out.merge(extra)
	if not done and not out.has("error"):
		out["error"] = "A művelet nem hajtható végre."
	return out


## Battle statistics arrive from the player's browser: keep them within what one battle can produce.
func _clean_stats(s: Dictionary) -> Dictionary:
	return {
		"damage": clampf(float(s.get("damage", 0.0)), 0.0, 20000.0),
		"assisted": clampf(float(s.get("assisted", 0.0)), 0.0, 20000.0),
		"blocked": clampf(float(s.get("blocked", 0.0)), 0.0, 40000.0),
		"kills": clampi(int(s.get("kills", 0)), 0, 7),
		"shots": clampi(int(s.get("shots", 0)), 0, 400),
		"capture_defense": clampi(int(s.get("capture_defense", 0)), 0, 200),
		"hp": maxf(0.0, float(s.get("hp", 0.0))),
		"max_hp": maxf(1.0, float(s.get("max_hp", 1.0))),
	}


# ============================================================================ storage
func _hash(password: String, salt: String) -> String:
	var key := password.to_utf8_buffer()
	var h := salt.hex_decode()
	for i in HASH_ROUNDS:
		h = _crypto.hmac_digest(HashingContext.HASH_SHA256, key, h)
	return h.hex_encode()


func _password_ok(acc: Dictionary, password: String) -> bool:
	var want := str(acc.get("hash", "")).hex_decode()
	var got := _hash(password, str(acc.get("salt", ""))).hex_decode()
	return want.size() == got.size() and want.size() > 0 and _crypto.constant_time_compare(want, got)


func _new_session(id: String) -> String:
	var token := _crypto.generate_random_bytes(24).hex_encode()
	sessions[token] = {"id": id, "created": Time.get_unix_time_from_system()}
	_expire_sessions()
	_save_sessions()
	return token


func _expire_sessions() -> void:
	var limit := Time.get_unix_time_from_system() - SESSION_DAYS * 86400.0
	for t in sessions.keys():
		var s: Variant = sessions[t]
		if not (s is Dictionary) or float(s.get("created", 0.0)) < limit or not accounts.has(str(s.get("id", ""))):
			sessions.erase(t)


func _save_account(id: String) -> void:
	_write_json(dir.path_join("profiles").path_join(id + ".json"), accounts[id])


func _save_sessions() -> void:
	_write_json(dir.path_join("sessions.json"), sessions)


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## Write to a temporary file first, so a crash mid-write cannot leave a half-written profile behind.
static func _write_json(path: String, data: Variant) -> void:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Nem írható: %s" % tmp)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(tmp, path)
