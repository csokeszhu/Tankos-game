extends Node
## Global state: tank specifications, selected tank, battle settings, input map, scene switching.

const TD = preload("res://scripts/tank_data.gd")
const TANK_BASE: Dictionary = TD.TANK_BASE
const MODULES: Dictionary = TD.MODULES
const SLOT_LABELS: Dictionary = TD.SLOT_LABELS
const BASE_LOADOUT: Dictionary = TD.BASE_LOADOUT
const BASE_MODULES: Array = TD.BASE_MODULES
const STARTER_TANKS: Array = TD.STARTER_TANKS
const SPECIAL_TANKS: Array = TD.SPECIAL_TANKS
const TANK_TREE: Dictionary = TD.TANK_TREE
const MODULE_PREREQS: Dictionary = TD.MODULE_PREREQS
const MODULE_COSTS: Dictionary = TD.MODULE_COSTS
const CROSSHAIR = preload("res://scripts/crosshair.gd")
const BUS_SFX := "SFX"
const BUS_ENGINE := "Engine"

const ALLY_NAMES := ["Hegedűs", "Bartos", "Kozák", "Vadász", "Fekete", "Somogyi", "Rácz", "Pintér", "Gál"]
const ENEMY_NAMES := ["Wolf", "Iwanow", "Krüger", "Petrow", "Bauer", "Sokolow", "Richter", "Orlow", "Hahn"]

var selected_tank := "tiger"
var player_name := ""
var quality := -1              # -1 auto, 0 low, 1 medium, 2 high


func quality_level() -> int:
	if quality >= 0:
		return quality
	return 2
var team_size := 7
var difficulty := 1            # 0 easy, 1 normal, 2 hard
var mouse_sensitivity := 1.0
var sniper_sensitivity := 1.0
var master_volume := 1.0
var sfx_volume := 1.0
var engine_volume := 1.0
var crosshair_normal := {}
var crosshair_sniper := {}
var last_result := {}
var last_reward := {}
var main: Node = null
var current: Node = null

# --- player profile (XP, silver, researched/bought modules and loadouts)
const PROFILE_PATH := "user://profile.json"
const PROFILE_VERSION := 1
var profile_path := PROFILE_PATH
var profile := {}
var profile_enabled := true
var settings_path := "user://settings.cfg"
## Server profile mode (the page is served by the room hub): the profile lives on the server. Local changes are
## applied at once for a responsive UI and every action is also sent to the server (Api), whose answer is final.
var remote_profile := false
## Hub only: when set, save_profile() calls this instead of writing a file (see ProfileStore.with_profile).
var profile_sink: Callable
var account_token := ""        # remembered login of the server profile (browser: IndexedDB per site)
var pending_room := ""         # ?room=<id> in the invite link: join it after logging in
var preferred_tank := ""       # the remembered tank, restored once the server profile (which may own it) arrives
var reopen_rooms := false      # back in the garage after a room: show the Szobák menu again
signal profile_synced


var shot_path := ""
var shot_delay := 10.0
var shot_timer := 0.0
var auto_battle := false
var auto_wait := 0.0
var auto_delay := 0.0         # --startdelay=S : tests - wait S seconds in the lobby before the auto start
var auto_host := 0          # --host=N : host and start when N players are ready
var auto_join := ""
var auto_ready := false
var bot_player := false


## Debug/benchmark switches: command line user args + (web) URL parameters as --key=value.
var dbg_args := PackedStringArray()


func _ready() -> void:
	_setup_input()
	Engine.max_fps = 144
	dbg_args.append_array(OS.get_cmdline_user_args())
	profile_enabled = not dbg_args.has("--no-profile")
	for a in dbg_args:
		if a.begins_with("--profile="):
			profile_path = a.substr(10)
		elif a.begins_with("--settings="):
			settings_path = a.substr(11)
	load_profile()
	load_settings()
	_setup_audio_buses()
	apply_audio_settings()
	if OS.has_feature("web"):
		# URL switches for testing/benchmarking in a real browser: ?autojoin=1&bot=1&q=1&perf=1
		var q := str(JavaScriptBridge.eval("window.location.search"))
		if q.contains("autojoin"):
			auto_join = Net.page_ws_url()
			auto_ready = true
		bot_player = q.contains("bot=1")
		for part in q.trim_prefix("?").split("&"):
			if part.begins_with("q="):
				quality = int(part.substr(2))
			elif part.begins_with("room="):
				pending_room = part.substr(5).uri_decode()
			elif part != "":
				dbg_args.append("--" + part)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--shot-delay="):
			shot_delay = float(a.substr(13))
		elif a.begins_with("--tank="):
			selected_tank = a.substr(7)
		elif a.begins_with("--size="):
			team_size = int(a.substr(7))
		elif a.begins_with("--timescale="):
			Engine.time_scale = float(a.substr(12))
		elif a.begins_with("--host="):
			auto_host = int(a.substr(7))
		elif a.begins_with("--join="):
			auto_join = a.substr(7)
		elif a == "--ready":
			auto_ready = true
		elif a.begins_with("--quality="):
			quality = int(a.substr(10))
		elif a == "--novsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = 0
		elif a.begins_with("--startdelay="):
			auto_delay = float(a.substr(13))
		elif a == "--battle":
			auto_battle = true
	for a in dbg_args:
		if a == "--perf" or a.begins_with("--perf="):
			Tank.PROFILE = true
			break
	for a in dbg_args:
		if a.begins_with("--seed="):
			seed(int(a.substr(7)))
			break
	# Browser benchmark convenience: ?battle starts a single-player battle directly (with bot=1
	# the local tank is bot-driven too, so an unattended 7v7 benchmark can run).
	if not auto_battle:
		for a in dbg_args:
			if a == "--battle" or a == "--battle=1":
				auto_battle = true
				break


func dbg_has(name: String) -> bool:
	var plain := "--" + name
	var with_value := plain + "="
	for a in dbg_args:
		if a == plain or a.begins_with(with_value):
			return true
	return false


func _process(dt: float) -> void:
	if auto_host > 0 and Net.is_host and not Net.in_battle and Net.players.size() >= auto_host and Net.all_ready() and (current == null or current.name != "Battle"):
		auto_wait += dt
		if auto_wait >= auto_delay:
			auto_wait = 0.0
			Net.start_battle()
	if shot_path == "":
		return
	shot_timer += dt
	if shot_timer >= shot_delay:
		var img := get_viewport().get_texture().get_image()
		img.save_png(shot_path)
		print("SCREENSHOT ", shot_path, "  fps=", Engine.get_frames_per_second())
		shot_path = ""
		get_tree().quit()


func _key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _mouse(action: String, button: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _setup_input() -> void:
	_key("move_forward", [KEY_W, KEY_UP])
	_key("move_back", [KEY_S, KEY_DOWN])
	_key("turn_left", [KEY_A, KEY_LEFT])
	_key("turn_right", [KEY_D, KEY_RIGHT])
	_key("sniper", [KEY_SHIFT])
	_key("scoreboard", [KEY_TAB])
	_key("pause", [KEY_ESCAPE])
	_key("brake", [KEY_SPACE])
	_key("help", [KEY_F1])
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_mouse("lock_turret", MOUSE_BUTTON_RIGHT)


func _switch(node: Node) -> void:
	if current and is_instance_valid(current):
		current.queue_free()
	current = node
	get_tree().root.add_child.call_deferred(node)


func goto_garage() -> void:
	_drop_warmup()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var g := Node3D.new()
	g.set_script(load("res://scripts/garage.gd"))
	g.name = "Garage"
	_switch(g)


## Server profile login / registration screen.
func goto_profile() -> void:
	_drop_warmup()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	var p := Node.new()
	p.set_script(load("res://scripts/profile_screen.gd"))
	p.name = "Profile"
	_switch(p)


func goto_battle() -> void:
	var b := Node3D.new()
	b.set_script(load("res://scripts/battle.gd"))
	b.name = "Battle"
	_switch(b)


func goto_lobby() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	var l := Node.new()
	l.set_script(load("res://scripts/lobby.gd"))
	l.name = "Lobby"
	_switch(l)
	if OS.has_feature("web") and not (is_instance_valid(warmup) and warmup.is_inside_tree()):
		warmup = Node3D.new()
		warmup.set_script(load("res://scripts/warmup.gd"))
		add_child(warmup)


## Lobby warm-up (browser): pre-generated terrain + compiled shaders for the next battle.
var warmup: Node3D = null


func take_warm_terrain() -> Node3D:
	var t: Node3D = null
	if is_instance_valid(warmup):
		t = warmup.take_terrain()
	_drop_warmup()
	return t


func _drop_warmup() -> void:
	if is_instance_valid(warmup):
		warmup.queue_free()
	warmup = null


# ============================================================================ tank specifications
const SLOT_GROUPS := {"gun": "guns", "turret": "turrets", "engine": "engines", "tracks": "tracks"}
const ROMAN_TIERS := ["I", "II", "III"]


func is_tank_id(id: String) -> bool:
	return TANK_BASE.has(id)


func tank_tier_label(tank_id: String) -> String:
	var base: Dictionary = TANK_BASE.get(tank_id, {})
	if base.is_empty():
		return ""
	if bool(base.get("special", false)):
		return "*"
	return ROMAN_TIERS[clampi(int(base.get("tier", 1)) - 1, 0, 2)]


func tank_short_name(tank_id: String) -> String:
	return {
		"tiger": "TIG", "t34": "T34", "pz1": "PZ1", "pz2": "PZ2", "pz3": "PZ3",
		"t26": "T26", "bt5": "BT5", "t28": "T28",
	}.get(tank_id, tank_id.to_upper().left(5))


func tank_role_label(tank_id: String) -> String:
	return str(TANK_BASE.get(tank_id, {}).get("role_label", ""))


func is_special_tank(tank_id: String) -> bool:
	return bool(TANK_BASE.get(tank_id, {}).get("special", false))


## Matchmaking tier: a special tank counts as the top tier so bots still bring comparable vehicles.
func match_tier(tank_id: String) -> int:
	var tier := int(TANK_BASE.get(tank_id, {}).get("tier", 1))
	return tier if tier > 0 else 3


func bot_tank_for_level(level: float, allow_special: bool) -> String:
	if allow_special and randf() < 0.15:
		return str(SPECIAL_TANKS[randi() % SPECIAL_TANKS.size()])
	var target := clampi(roundi(level), 1, 3)
	var choices: Array = []
	for id in TANK_BASE:
		var base: Dictionary = TANK_BASE[id]
		if bool(base.get("special", false)):
			continue
		if absi(int(base.get("tier", 1)) - target) <= 1:
			choices.append(id)
	if choices.is_empty():
		return "t34"
	return str(choices[randi() % choices.size()])


## 70% of bots use stock modules; 30% get the fully upgraded tree of their tank.
func bot_loadout(tank_id: String, upgraded: bool) -> Dictionary:
	if not upgraded or not MODULES.has(tank_id):
		return default_loadout(tank_id)
	var mods: Dictionary = MODULES[tank_id]
	var lo := default_loadout(tank_id)
	lo["engine"] = "engineB"
	lo["tracks"] = "tracksB"
	lo["turret"] = "turretB"
	var gun := "gun2"
	if mods.get("guns", {}).has("gun3") and gun_fits_turret(tank_id, "gun3", "turretB"):
		gun = "gun3"
	lo["gun"] = gun
	return normalize_loadout(tank_id, lo)


func loadout_is_compatible(tank_id: String, loadout: Variant) -> bool:
	if not (loadout is Dictionary):
		return false
	if not TANK_BASE.has(tank_id):
		return false
	if not MODULES.has(tank_id):
		return (loadout as Dictionary).is_empty()
	var mods: Dictionary = MODULES[tank_id]
	for slot in SLOT_GROUPS:
		if not loadout.has(slot):
			return false
		if not mods[SLOT_GROUPS[slot]].has(str(loadout[slot])):
			return false
	return gun_fits_turret(tank_id, str(loadout["gun"]), str(loadout["turret"]))


func module_group(slot: String) -> String:
	return str(SLOT_GROUPS.get(slot, ""))


func default_loadout(tank_id: String) -> Dictionary:
	if not MODULES.has(tank_id):
		return {}
	return BASE_LOADOUT.duplicate()


func module_ids(tank_id: String) -> Array:
	var out: Array = []
	var mods: Dictionary = MODULES.get(tank_id, {})
	for group in ["guns", "turrets", "engines", "tracks"]:
		for mid in mods.get(group, {}):
			out.append(mid)
	return out


func module_def(tank_id: String, slot: String, module_id: String) -> Dictionary:
	var mods: Dictionary = MODULES.get(tank_id, {})
	return mods.get(module_group(slot), {}).get(module_id, {})


func module_name(tank_id: String, slot: String, module_id: String) -> String:
	return str(module_def(tank_id, slot, module_id).get("name", module_id))


func gun_fits_turret(tank_id: String, gun_id: String, turret_id: String) -> bool:
	var gun: Dictionary = module_def(tank_id, "gun", gun_id)
	return str(turret_id).trim_prefix("turret") in gun.get("turrets", [])


## Make any loadout structurally valid for a tank. It does not check ownership/research;
## those are enforced when a player installs/buys a module.
func normalize_loadout(tank_id: String, loadout: Dictionary = {}) -> Dictionary:
	var mods: Dictionary = MODULES.get(tank_id, {})
	if mods.is_empty():
		return {}
	var out: Dictionary = BASE_LOADOUT.duplicate()
	for slot in out:
		var group := module_group(slot)
		if loadout.has(slot) and mods.get(group, {}).has(str(loadout[slot])):
			out[slot] = str(loadout[slot])
	if not gun_fits_turret(tank_id, str(out["gun"]), str(out["turret"])):
		for candidate in ["gun1", "gun2", "gun3"]:
			if mods.get("guns", {}).has(candidate) and gun_fits_turret(tank_id, candidate, str(out["turret"])):
				out["gun"] = candidate
				break
	return out


## Merge the base tank and its selected modules into the dictionary consumed by Tank.
func build_spec(tank_id: String, loadout: Dictionary = {}) -> Dictionary:
	if not TANK_BASE.has(tank_id):
		return TANK_BASE["tiger"].duplicate(true)
	var base: Dictionary = TANK_BASE[tank_id].duplicate(true)
	base["id"] = tank_id
	if not MODULES.has(tank_id):
		base["loadout"] = {}
		return base
	var mods: Dictionary = MODULES[tank_id]
	var lo := normalize_loadout(tank_id, loadout)
	base["loadout"] = lo
	var gun: Dictionary = mods["guns"][lo["gun"]]
	for field in ["damage", "pen", "caliber", "reload", "shell_speed", "aim_time", "dispersion", "recoil", "gun_sound"]:
		base[field] = gun[field]
	base["gun_name"] = gun["name"]
	var turret: Dictionary = mods["turrets"][lo["turret"]]
	base["hp"] = turret["hp"]
	base["turret_traverse"] = turret["turret_traverse"]
	base["view_range"] = turret["view_range"]
	var tarmor: Dictionary = turret["armor"].duplicate(true)
	base["armor"]["turret"] = tarmor
	base["armor"]["mantlet"] = tarmor.duplicate(true)
	base["turret_name"] = turret["name"]
	var engine: Dictionary = mods["engines"][lo["engine"]]
	base["fwd_speed"] = engine["fwd_speed"]
	base["accel"] = engine["accel"]
	base["engine_pitch"] = engine["engine_pitch"]
	base["engine_name"] = engine["name"]
	var tracks: Dictionary = mods["tracks"][lo["tracks"]]
	base["hull_traverse"] = tracks["hull_traverse"]
	base["moving_dispersion_mult"] = tracks["moving_dispersion_mult"]
	base["tracks_name"] = tracks["name"]
	return base


## Backwards-friendly lookup with an optional loadout. Battle and UI code should prefer
## build_spec() when they already know which modules are installed.
func spec(id: String, loadout: Dictionary = {}) -> Dictionary:
	if loadout.is_empty() and MODULES.has(id):
		loadout = get_loadout(id)
	return build_spec(id, loadout)


# ============================================================================ profile
func _default_profile() -> Dictionary:
	var p := {
		"version": PROFILE_VERSION,
		"silver": 20000,
		"free_xp": 0,
		"tanks": {},
		"researched_tanks": [],
		"stats": {"battles": 0, "wins": 0},
	}
	for id in STARTER_TANKS:
		p["tanks"][id] = _fresh_tank_state(id, true)
	return p


func _fresh_tank_state(tank_id: String, owned: bool) -> Dictionary:
	var st := {
		"owned": owned,
		"xp": 0,
		"researched": [],
		"bought": [],
		"loadout": default_loadout(tank_id),
	}
	if owned and MODULES.has(tank_id):
		st["researched"] = BASE_MODULES.duplicate()
		st["bought"] = BASE_MODULES.duplicate()
	if not MODULES.has(tank_id):
		st["loadout"] = {}
	return st


func load_profile() -> void:
	profile = {}
	if profile_enabled and FileAccess.file_exists(profile_path):
		var text := FileAccess.get_file_as_string(profile_path)
		if text.strip_edges() != "":
			var parsed = JSON.parse_string(text)
			if parsed is Dictionary:
				profile = parsed
	if profile.is_empty():
		profile = _default_profile()
	_normalize_profile()
	save_profile()


func _normalize_profile() -> void:
	profile["version"] = PROFILE_VERSION
	profile["silver"] = maxi(0, int(profile.get("silver", 20000)))
	profile["free_xp"] = maxi(0, int(profile.get("free_xp", 0)))
	if not (profile.get("tanks") is Dictionary):
		profile["tanks"] = {}
	var tanks: Dictionary = profile["tanks"]
	var researched_tanks: Array = profile.get("researched_tanks", [])
	if not (researched_tanks is Array):
		researched_tanks = []
	var clean_tanks := {}
	for id in TANK_BASE:
		var st: Dictionary
		if tanks.has(id) and tanks[id] is Dictionary:
			st = tanks[id]
		else:
			st = _fresh_tank_state(id, STARTER_TANKS.has(id))
		if STARTER_TANKS.has(id):
			st["owned"] = true
		st["xp"] = maxi(0, int(st.get("xp", 0)))
		st["owned"] = bool(st.get("owned", false))
		var valid_modules: Array = module_ids(id)
		var researched: Array = []
		for mid in st.get("researched", []):
			if valid_modules.has(mid) and not researched.has(mid):
				researched.append(mid)
		var bought: Array = []
		for mid in st.get("bought", []):
			if valid_modules.has(mid) and not bought.has(mid):
				bought.append(mid)
		if bool(st["owned"]) and not valid_modules.is_empty():
			for mid in BASE_MODULES:
				if not researched.has(mid):
					researched.append(mid)
				if not bought.has(mid):
					bought.append(mid)
		var lo: Dictionary = st.get("loadout", {})
		if not (lo is Dictionary):
			lo = {}
		if bool(st["owned"]):
			st["loadout"] = _sanitize_owned_loadout(id, lo, bought)
		else:
			st["loadout"] = default_loadout(id)
		st["researched"] = researched
		st["bought"] = bought
		clean_tanks[id] = st
	profile["tanks"] = clean_tanks
	if not (profile.get("researched_tanks") is Array):
		profile["researched_tanks"] = researched_tanks
	else:
		var clean_researched: Array = []
		for id in researched_tanks:
			if TANK_BASE.has(id) and not clean_researched.has(id):
				clean_researched.append(id)
		profile["researched_tanks"] = clean_researched
	if not (profile.get("stats") is Dictionary):
		profile["stats"] = {"battles": 0, "wins": 0}
	var stats: Dictionary = profile["stats"]
	stats["battles"] = maxi(0, int(stats.get("battles", 0)))
	stats["wins"] = maxi(0, int(stats.get("wins", 0)))


func save_profile() -> void:
	if profile_sink.is_valid():
		profile_sink.call()
		return
	if remote_profile or not profile_enabled:
		return
	var f := FileAccess.open(profile_path, FileAccess.WRITE)
	if f == null:
		push_warning("Nem írható a profil: %s" % profile_path)
		return
	f.store_string(JSON.stringify(profile, "\t"))


## Server profile mode: forward a successful local action to the server (no-op otherwise).
func _sync(op: String, args: Array) -> void:
	if remote_profile and not profile_sink.is_valid():
		Api.push_action(op, args)


## Install the profile the server sent (login, or the authoritative answer to an action).
func apply_server_profile(p: Dictionary) -> void:
	profile = p.duplicate(true)
	if profile.is_empty():
		profile = _default_profile()
	_normalize_profile()
	if owns_tank(preferred_tank):
		selected_tank = preferred_tank
	if not owns_tank(selected_tank):
		selected_tank = _first_owned_tank()
	profile_synced.emit()


## Logged out of the server profile: back to the local (browser) profile until the next login.
func use_local_profile() -> void:
	remote_profile = false
	load_profile()
	if not owns_tank(selected_tank):
		selected_tank = _first_owned_tank()
	profile_synced.emit()


func tank_state(tank_id: String) -> Dictionary:
	if not profile.has("tanks") or not (profile["tanks"] is Dictionary):
		return _fresh_tank_state(tank_id, false)
	return profile["tanks"].get(tank_id, _fresh_tank_state(tank_id, false))


func owns_tank(tank_id: String) -> bool:
	return TANK_BASE.has(tank_id) and bool(tank_state(tank_id).get("owned", false))


func _first_owned_tank() -> String:
	for id in STARTER_TANKS:
		if owns_tank(id):
			return id
	for id in TANK_BASE:
		if owns_tank(id):
			return id
	return "tiger"


func owned_tank_ids() -> Array:
	var ids: Array = []
	for nation in ["de", "su"]:
		for id in TANK_TREE.get(nation, []):
			if owns_tank(str(id)):
				ids.append(id)
	for id in SPECIAL_TANKS:
		if owns_tank(str(id)):
			ids.append(id)
	return ids


func get_loadout(tank_id: String) -> Dictionary:
	if not MODULES.has(tank_id):
		return {}
	var st := tank_state(tank_id)
	if not bool(st.get("owned", false)):
		return default_loadout(tank_id)
	return _sanitize_owned_loadout(tank_id, st.get("loadout", {}), st.get("bought", []))


func _sanitize_owned_loadout(tank_id: String, desired: Dictionary, bought: Array) -> Dictionary:
	var mods: Dictionary = MODULES.get(tank_id, {})
	if mods.is_empty():
		return {}
	var owned: Array = BASE_MODULES.duplicate()
	for mid in bought:
		if not owned.has(mid):
			owned.append(mid)
	var lo := normalize_loadout(tank_id, desired)
	for slot in lo.keys():
		if not owned.has(str(lo[slot])):
			lo[slot] = BASE_LOADOUT[slot]
	if not gun_fits_turret(tank_id, str(lo["gun"]), str(lo["turret"])):
		var picked := "gun1"
		for candidate in ["gun3", "gun2", "gun1"]:
			if owned.has(candidate) and gun_fits_turret(tank_id, candidate, str(lo["turret"])):
				picked = candidate
				break
		lo["gun"] = picked
	return lo


func set_selected_tank(tank_id: String) -> bool:
	if not owns_tank(tank_id):
		return false
	selected_tank = tank_id
	preferred_tank = tank_id
	save_settings()
	return true


func set_loadout_slot(tank_id: String, slot: String, module_id: String) -> bool:
	if not MODULES.has(tank_id) or not owns_tank(tank_id):
		return false
	if not SLOT_GROUPS.has(slot) or not module_def(tank_id, slot, module_id).size():
		return false
	var st := tank_state(tank_id)
	var bought: Array = st.get("bought", [])
	if not BASE_MODULES.has(module_id) and not bought.has(module_id):
		return false
	var lo := get_loadout(tank_id)
	if slot == "gun":
		if not gun_fits_turret(tank_id, module_id, str(lo["turret"])):
			var turret_choice := ""
			for candidate in ["turretB", "turretA"]:
				if (BASE_MODULES.has(candidate) or bought.has(candidate)) and gun_fits_turret(tank_id, module_id, candidate):
					turret_choice = candidate
					break
			if turret_choice == "":
				return false
			lo["turret"] = turret_choice
		lo["gun"] = module_id
	elif slot == "turret":
		if not gun_fits_turret(tank_id, str(lo["gun"]), module_id):
			var gun_choice := ""
			for candidate in ["gun3", "gun2", "gun1"]:
				if (BASE_MODULES.has(candidate) or bought.has(candidate)) and gun_fits_turret(tank_id, candidate, module_id):
					gun_choice = candidate
					break
			if gun_choice == "":
				return false
			lo["gun"] = gun_choice
		lo["turret"] = module_id
	else:
		lo[slot] = module_id
	st["loadout"] = _sanitize_owned_loadout(tank_id, lo, bought)
	save_profile()
	_sync("set_loadout_slot", [tank_id, slot, module_id])
	return true


## What the loadout would look like if an arbitrary variant were installed. Used only for
## the garage's stats preview; it deliberately ignores ownership and research.
func preview_loadout_slot(tank_id: String, current: Dictionary, slot: String, module_id: String) -> Dictionary:
	if not MODULES.has(tank_id) or not SLOT_GROUPS.has(slot):
		return {}
	if not module_def(tank_id, slot, module_id).size():
		return {}
	var lo := normalize_loadout(tank_id, current)
	var mods: Dictionary = MODULES[tank_id]
	if slot == "gun":
		if not gun_fits_turret(tank_id, module_id, str(lo["turret"])):
			for candidate in ["turretA", "turretB"]:
				if gun_fits_turret(tank_id, module_id, candidate):
					lo["turret"] = candidate
					break
		lo["gun"] = module_id
	elif slot == "turret":
		if not gun_fits_turret(tank_id, str(lo["gun"]), module_id):
			for candidate in ["gun3", "gun2", "gun1"]:
				if mods.get("guns", {}).has(candidate) and gun_fits_turret(tank_id, candidate, module_id):
					lo["gun"] = candidate
					break
		lo["turret"] = module_id
	else:
		lo[slot] = module_id
	return normalize_loadout(tank_id, lo)


func tank_status(tank_id: String) -> String:
	if owns_tank(tank_id):
		return "owned"
	if profile.get("researched_tanks", []).has(tank_id):
		return "researched"
	return "locked"


# ============================================================================ research & purchases
func module_cost(tank_id: String, module_id: String) -> Dictionary:
	var tier := int(TANK_BASE.get(tank_id, {}).get("tier", 0))
	return MODULE_COSTS.get(tier, {}).get(module_id, {})


func module_researched(tank_id: String, module_id: String) -> bool:
	return tank_state(tank_id).get("researched", []).has(module_id)


func module_bought(tank_id: String, module_id: String) -> bool:
	return tank_state(tank_id).get("bought", []).has(module_id)


func module_prereqs_met(tank_id: String, module_id: String) -> bool:
	for prereq in MODULE_PREREQS.get(module_id, []):
		if not module_researched(tank_id, prereq):
			return false
	return true


func xp_available(tank_id: String) -> int:
	return int(tank_state(tank_id).get("xp", 0)) + int(profile.get("free_xp", 0))


func can_research_module(tank_id: String, module_id: String) -> bool:
	if not owns_tank(tank_id) or module_is_base(module_id):
		return false
	if not module_ids(tank_id).has(module_id) or module_researched(tank_id, module_id):
		return false
	if not module_prereqs_met(tank_id, module_id):
		return false
	var cost: Dictionary = module_cost(tank_id, module_id)
	return not cost.is_empty() and xp_available(tank_id) >= int(cost.get("xp", 0))


func module_is_base(module_id: String) -> bool:
	return BASE_MODULES.has(module_id)


func _spend_xp(tank_id: String, amount: int) -> bool:
	var st := tank_state(tank_id)
	var have := int(st.get("xp", 0)) + int(profile.get("free_xp", 0))
	if have < amount:
		return false
	var from_tank := mini(amount, int(st.get("xp", 0)))
	st["xp"] = int(st.get("xp", 0)) - from_tank
	profile["free_xp"] = int(profile.get("free_xp", 0)) - (amount - from_tank)
	return true


func research_module(tank_id: String, module_id: String) -> bool:
	if not can_research_module(tank_id, module_id):
		return false
	var cost := module_cost(tank_id, module_id)
	if not _spend_xp(tank_id, int(cost.get("xp", 0))):
		return false
	var st := tank_state(tank_id)
	st["researched"].append(module_id)
	save_profile()
	_sync("research_module", [tank_id, module_id])
	return true


func can_buy_module(tank_id: String, module_id: String) -> bool:
	if not owns_tank(tank_id) or module_is_base(module_id):
		return false
	if not module_researched(tank_id, module_id) or module_bought(tank_id, module_id):
		return false
	var cost := module_cost(tank_id, module_id)
	return not cost.is_empty() and int(profile.get("silver", 0)) >= int(cost.get("silver", 0))


func buy_module(tank_id: String, module_id: String) -> bool:
	if not can_buy_module(tank_id, module_id):
		return false
	var cost := module_cost(tank_id, module_id)
	profile["silver"] = int(profile.get("silver", 0)) - int(cost.get("silver", 0))
	tank_state(tank_id)["bought"].append(module_id)
	save_profile()
	_sync("buy_module", [tank_id, module_id])
	return true


func tank_research_info(tank_id: String) -> Dictionary:
	return TANK_BASE.get(tank_id, {}).get("research", {})


func can_research_tank(tank_id: String) -> bool:
	if owns_tank(tank_id) or profile.get("researched_tanks", []).has(tank_id):
		return false
	var info: Dictionary = tank_research_info(tank_id)
	if info.is_empty():
		return false
	var from_id := str(info.get("from", ""))
	if not owns_tank(from_id):
		return false
	if not module_researched(from_id, "turretB"):
		return false
	return xp_available(from_id) >= int(info.get("xp", 0))


func research_tank(tank_id: String) -> bool:
	if not can_research_tank(tank_id):
		return false
	var info: Dictionary = tank_research_info(tank_id)
	if not _spend_xp(str(info.get("from", "")), int(info.get("xp", 0))):
		return false
	if not profile["researched_tanks"].has(tank_id):
		profile["researched_tanks"].append(tank_id)
	save_profile()
	_sync("research_tank", [tank_id])
	return true


func can_buy_tank(tank_id: String) -> bool:
	if not TANK_BASE.has(tank_id) or owns_tank(tank_id):
		return false
	if not profile.get("researched_tanks", []).has(tank_id):
		return false
	var info: Dictionary = tank_research_info(tank_id)
	return not info.is_empty() and int(profile.get("silver", 0)) >= int(info.get("silver", 0))


func buy_tank(tank_id: String) -> bool:
	if not can_buy_tank(tank_id):
		return false
	var info: Dictionary = tank_research_info(tank_id)
	profile["silver"] = int(profile.get("silver", 0)) - int(info.get("silver", 0))
	var st := tank_state(tank_id)
	st["owned"] = true
	if MODULES.has(tank_id):
		for mid in BASE_MODULES:
			if not st["researched"].has(mid):
				st["researched"].append(mid)
			if not st["bought"].has(mid):
				st["bought"].append(mid)
		st["loadout"] = default_loadout(tank_id)
	save_profile()
	_sync("buy_tank", [tank_id])
	return true


# ============================================================================ rewards
func battle_reward(tank_id: String, stats: Dictionary, result: String) -> Dictionary:
	if not profile_enabled or not owns_tank(tank_id):
		return {}
	var base: Dictionary = TANK_BASE.get(tank_id, {})
	if base.is_empty():
		return {}
	var won := result == "win"
	var xp_result_mult := 1.5 if won else (1.0 if result == "draw" else 0.8)
	var damage := float(stats.get("damage", 0.0))
	var assisted := float(stats.get("assisted", 0.0))
	var blocked := float(stats.get("blocked", 0.0))
	var kills := int(stats.get("kills", 0))
	var shots := int(stats.get("shots", 0))
	var capture_defense := int(stats.get("capture_defense", 0))
	var hp := maxf(0.0, float(stats.get("hp", 0.0)))
	var max_hp := maxf(1.0, float(stats.get("max_hp", 1.0)))
	var special := bool(base.get("special", false))
	var tier := int(base.get("tier", 1))
	var xp_base := 60.0 + 0.6 * damage + 0.3 * assisted + 0.1 * blocked + 20.0 * kills + 3.0 * capture_defense
	var tank_xp := int(round(xp_base * xp_result_mult))
	var free_xp := int(round(float(tank_xp) * 0.05))
	var silver_income := 1000.0 + 1.5 * damage + 250.0 * kills + (2500.0 if won else 0.0)
	if special:
		silver_income *= 1.25
	var repair_mult := 4.0 if special else float([1.0, 1.0, 1.5, 2.0][clampi(tier, 1, 3)])
	var repair_cost := maxf(0.0, max_hp - hp) * repair_mult
	var ammo_price := 60 if special else int([0, 5, 10, 20][clampi(tier, 0, 3)])
	var ammo_cost := float(shots * ammo_price)
	var net_silver := silver_income - repair_cost - ammo_cost
	var silver_before := int(profile.get("silver", 0))
	profile["silver"] = maxi(0, silver_before + int(round(net_silver)))
	var st := tank_state(tank_id)
	st["xp"] = int(st.get("xp", 0)) + tank_xp
	profile["free_xp"] = int(profile.get("free_xp", 0)) + free_xp
	profile["stats"]["battles"] = int(profile["stats"].get("battles", 0)) + 1
	if won:
		profile["stats"]["wins"] = int(profile["stats"].get("wins", 0)) + 1
	save_profile()
	_sync("battle_reward", [tank_id, stats, result])
	var reward := {
		"tank_id": tank_id,
		"tank_xp": tank_xp,
		"free_xp": free_xp,
		"gross_silver": int(round(silver_income)),
		"repair": int(round(repair_cost)),
		"ammo": int(round(ammo_cost)),
		"net_silver": int(round(net_silver)),
		"silver_before": silver_before,
		"silver_after": int(profile["silver"]),
	}
	last_reward = reward
	return reward


# ---------------------------------------------------------------- remembered settings (browser: IndexedDB)
const SETTINGS_PATH := "user://settings.cfg"


func load_settings() -> void:
	var c := ConfigFile.new()
	var ok := c.load(settings_path) == OK
	if ok:
		player_name = str(c.get_value("player", "name", player_name))
		var tk := str(c.get_value("player", "tank", selected_tank))
		if TANK_BASE.has(tk):
			selected_tank = tk
			preferred_tank = tk
		quality = int(c.get_value("graphics", "quality", quality))
		mouse_sensitivity = float(c.get_value("mouse", "sensitivity", mouse_sensitivity))
		sniper_sensitivity = float(c.get_value("mouse", "sniper_sensitivity", sniper_sensitivity))
		master_volume = float(c.get_value("audio", "master", master_volume))
		sfx_volume = float(c.get_value("audio", "effects", sfx_volume))
		engine_volume = float(c.get_value("audio", "engine", engine_volume))
		team_size = int(c.get_value("battle", "team_size", team_size))
		difficulty = int(c.get_value("battle", "difficulty", difficulty))
		crosshair_normal = _section_dict(c, "crosshair_normal")
		crosshair_sniper = _section_dict(c, "crosshair_sniper")
		account_token = str(c.get_value("account", "token", ""))
	crosshair_normal = CROSSHAIR.normalize(crosshair_normal, false)
	crosshair_sniper = CROSSHAIR.normalize(crosshair_sniper, true)
	if not owns_tank(selected_tank):
		selected_tank = _first_owned_tank()


func save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("player", "name", player_name)
	c.set_value("player", "tank", selected_tank)
	c.set_value("graphics", "quality", quality)
	c.set_value("mouse", "sensitivity", mouse_sensitivity)
	c.set_value("mouse", "sniper_sensitivity", sniper_sensitivity)
	c.set_value("audio", "master", master_volume)
	c.set_value("audio", "effects", sfx_volume)
	c.set_value("audio", "engine", engine_volume)
	c.set_value("battle", "team_size", team_size)
	c.set_value("battle", "difficulty", difficulty)
	if account_token != "":
		c.set_value("account", "token", account_token)
	for key in crosshair_normal:
		c.set_value("crosshair_normal", key, crosshair_normal[key])
	for key in crosshair_sniper:
		c.set_value("crosshair_sniper", key, crosshair_sniper[key])
	c.save(settings_path)


func _section_dict(c: ConfigFile, section: String) -> Dictionary:
	var out := {}
	if c.has_section(section):
		for key in c.get_section_keys(section):
			out[key] = c.get_value(section, key)
	return out


func _setup_audio_buses() -> void:
	for bus_name in [BUS_SFX, BUS_ENGINE]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func apply_audio_settings() -> void:
	var master := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(master, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(master, master_volume <= 0.001)
	var sfx := AudioServer.get_bus_index(BUS_SFX)
	if sfx >= 0:
		AudioServer.set_bus_volume_db(sfx, linear_to_db(maxf(sfx_volume, 0.0001)))
		AudioServer.set_bus_mute(sfx, sfx_volume <= 0.001)
	var engine := AudioServer.get_bus_index(BUS_ENGINE)
	if engine >= 0:
		AudioServer.set_bus_volume_db(engine, linear_to_db(maxf(engine_volume, 0.0001)))
		AudioServer.set_bus_mute(engine, engine_volume <= 0.001)
