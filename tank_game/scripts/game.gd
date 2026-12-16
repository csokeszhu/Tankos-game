extends Node
## Global state: tank specifications, selected tank, battle settings, input map, scene switching.

const TANKS := {
	"tiger": {
		"id": "tiger",
		"name": "Tiger I",
		"nation": "Németország",
		"role": "nehéz harckocsi",
		"model": "res://assets/tanks/tiger/tiger.glb",
		"data": "res://assets/tanks/tiger/tiger.json",
		"hp": 1500.0,
		"damage": 220.0,
		"pen": 165.0,
		"caliber": 88.0,
		"reload": 6.6,
		"shell_speed": 810.0,
		"aim_time": 2.3,
		"dispersion": 0.34,          # metres at 100 m
		"fwd_speed": 40.0,           # km/h
		"rev_speed": 12.0,
		"accel": 2.0,                # m/s^2
		"hull_traverse": 26.0,       # deg/s
		"turret_traverse": 24.0,
		"elev_min": -8.0,
		"elev_max": 15.0,
		"view_range": 380.0,
		"recoil": 0.42,
		"armor": {
			"hull": {"front": 100.0, "side": 80.0, "rear": 80.0, "roof": 25.0},
			"turret": {"front": 100.0, "side": 80.0, "rear": 80.0, "roof": 25.0},
			"mantlet": {"front": 120.0, "side": 100.0, "rear": 80.0, "roof": 100.0},
		},
		"engine_pitch": 0.85,
		"gun_sound": "shot_heavy",
		"desc": "Vastag, közel függőleges páncél, pontos 8,8 cm-es löveg. Lassú, de szemből nagyon nehéz átütni. Állj be szögben (\"sidescrape\"), és használd ki a páncélod.",
	},
	"t34": {
		"id": "t34",
		"name": "T-34-85",
		"nation": "Szovjetunió",
		"role": "közepes harckocsi",
		"model": "res://assets/tanks/t34/t34.glb",
		"data": "res://assets/tanks/t34/t34.json",
		"hp": 1200.0,
		"damage": 180.0,
		"pen": 145.0,
		"caliber": 85.0,
		"reload": 4.3,
		"shell_speed": 800.0,
		"aim_time": 2.3,
		"dispersion": 0.40,
		"fwd_speed": 54.0,
		"rev_speed": 16.0,
		"accel": 3.2,
		"hull_traverse": 42.0,
		"turret_traverse": 40.0,
		"elev_min": -5.0,
		"elev_max": 22.0,
		"view_range": 360.0,
		"recoil": 0.34,
		"armor": {
			"hull": {"front": 45.0, "side": 45.0, "rear": 40.0, "roof": 20.0},
			"turret": {"front": 90.0, "side": 75.0, "rear": 52.0, "roof": 20.0},
			"mantlet": {"front": 90.0, "side": 75.0, "rear": 52.0, "roof": 90.0},
		},
		"engine_pitch": 1.0,
		"gun_sound": "shot_medium",
		"desc": "Gyors és fordulékony, döntött páncéllal. Kerüld a Tiger homlokát, oldalazz be, és lőj oldalba vagy hátba - a gyors újratöltés a fegyvered.",
	},
}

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
var last_result := {}
var main: Node = null
var current: Node = null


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
	load_settings()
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


func spec(id: String) -> Dictionary:
	if TANKS.has(id):
		return TANKS[id]
	return _dev_spec(id)


## Development only: the tech-tree tanks (docs/FEJLESZTESI_FA_TERV.md) have models but no stats yet.
## `-- --battle --tank=pz3` drives one with the Tiger's numbers; the garage and lobby do not offer them.
static var _dev_specs := {}


func _dev_spec(id: String) -> Dictionary:
	if _dev_specs.has(id):
		return _dev_specs[id]
	var data := "res://assets/tanks/%s/%s.json" % [id, id]
	if not FileAccess.file_exists(data):
		return TANKS.tiger
	var s: Dictionary = TANKS.tiger.duplicate(true)
	s.id = id
	s.name = id.to_upper()
	s.model = "res://assets/tanks/%s/%s.glb" % [id, id]
	s.data = data
	_dev_specs[id] = s
	return s


# ---------------------------------------------------------------- remembered settings (browser: IndexedDB)
const SETTINGS_PATH := "user://settings.cfg"


func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(SETTINGS_PATH) != OK:
		return
	player_name = str(c.get_value("player", "name", player_name))
	var tk := str(c.get_value("player", "tank", selected_tank))
	if TANKS.has(tk):
		selected_tank = tk
	quality = int(c.get_value("graphics", "quality", quality))


func save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("player", "name", player_name)
	c.set_value("player", "tank", selected_tank)
	c.set_value("graphics", "quality", quality)
	c.save(SETTINGS_PATH)
