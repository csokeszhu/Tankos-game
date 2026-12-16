extends Node3D
## One battle (single-player or multiplayer).
## The authority (single-player, or the multiplayer host) simulates bots, shells, damage, spotting,
## capture and the end of the battle. Multiplayer clients drive only their own tank locally and render
## everything else from 20 Hz snapshots + reliable events.

const TIME_LIMIT := 600.0
const COUNTDOWN := 5.0
const CAPTURE_RATE := 1.6
const SNAP_RATE := 1.0 / 20.0
const STATE_RATE := 1.0 / 30.0
const SNAP_FIELDS := 12

var terrain: Node3D
var rig: Node3D
var hud: Control
var player: Tank
var tanks: Array = []
var spotted := [{}, {}]            # team -> {tank: last_seen_time}
var capture := [0.0, 0.0]          # progress against team's base (by the other team)
var time := 0.0
var countdown := COUNTDOWN
var finished := false
var spot_timer := 0.0
var player_was_spotted := false
var sun: DirectionalLight3D
var world_env: Environment
var kill_feed: Array = []
var messages: Array = []
var dmg_popups: Array = []
var hit_flash := 0.0
var result := ""
var autotest := false
var autotest_t := 0.0
var ready_done := false
var loading_label: Label
var server_perf := false
var perf_t := 0.0
var perf_n := 0
var perf_us := 0

# --- multiplayer
var mp := false
var server := true
var my_team := 0
var peer_tank := {}                # peer id -> Tank
var waiting_peers := {}            # peers that still load the battle (host side)
var wait_timeout := 60.0
var snap_timer := 0.0
var state_timer := 0.0
var cosmetic := {}                 # shell key -> Shell (client side visual shells)
var started := false
var visual_world := true           # false on the render-free dedicated server
var snap_seq := 0
var _last_snapshot_seq := -1
var _net_play_time := 0.0
var _net_play_ready := false
var _net_interp_delay := 0.1
var _last_snap_arrival := 0.0
var _snap_jitter := 0.0


func _ready() -> void:
	add_to_group("fx_host")
	if Game.dbg_has("perf"):
		var probe := PerfProbe.new()
		probe.name = "PerfProbe"
		add_child(probe)
	autotest = OS.get_cmdline_user_args().has("--autotest")
	mp = Net.online
	server = not mp or Net.is_host
	visual_world = not Net.dedicated
	# loading screen first, so the browser shows something while the map is generated
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	loading_label = Label.new()
	loading_label.text = "Pálya betöltése... (Kurszki sztyepp)"
	loading_label.add_theme_font_size_override("font_size", 30)
	loading_label.add_theme_color_override("font_color", Color(0.84, 0.75, 0.51))
	loading_label.set_anchors_preset(Control.PRESET_CENTER)
	loading_label.position = Vector2(-380, -20)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.045)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	layer.add_child(loading_label)
	await get_tree().process_frame
	await get_tree().process_frame
	_build()
	loading_label.text = "Grafika előkészítése... (első csatánál fél perc is lehet)"
	var t0 := Time.get_ticks_msec()
	await _prewarm()
	print("prewarm %d ms" % (Time.get_ticks_msec() - t0))
	bg.queue_free()
	loading_label.queue_free()


## Plays every effect once behind the loading screen, in front of the camera: the browser (WebGL) compiles
## their shaders now instead of freezing for a moment at the first shot, hit or explosion of the battle.
func _prewarm() -> void:
	await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	if cam == null or player == null or "--noprewarm" in Game.dbg_args:
		return
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var ground := player.global_position + fwd * 9.0
	ground.y = terrain.height_at(ground.x, ground.z)
	var tmp := FX.prewarm(self, ground, fwd, terrain)
	for i in 10:
		await get_tree().process_frame
	tmp.queue_free()
	FX.cancel_active(self)


func _build() -> void:
	if visual_world:
		_build_environment()
	terrain = Game.take_warm_terrain()
	if terrain:
		add_child(terrain)
		print("terrain: from lobby warm-up")
	else:
		terrain = Node3D.new()
		terrain.name = "Terrain"
		terrain.set_script(load("res://scripts/terrain.gd"))
		add_child(terrain)
		terrain.generate(not visual_world)
	_spawn_teams()
	if player == null:
		# dedicated server: simulation only - no camera, HUD, input or sound
		_build_server_only()
		return
	rig = Node3D.new()
	rig.set_script(load("res://scripts/camera_rig.gd"))
	rig.name = "CameraRig"
	add_child(rig)
	rig.battle = self
	rig.attach(player)
	player.controller = load("res://scripts/player_controller.gd").new(rig)
	if OS.get_cmdline_user_args().has("--botplayer") or Game.bot_player:
		player.controller = load("res://scripts/ai_controller.gd").new(player, self, 1)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Control.new()
	hud.set_script(load("res://scripts/hud.gd"))
	hud.name = "HUD"
	layer.add_child(hud)
	hud.battle = self
	for t: Tank in tanks:
		t.start_audio()
	if not autotest and not Game.bot_player:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if mp and server:
		for s in Net.battle_config.slots:
			if int(s.peer) > 1:
				waiting_peers[int(s.peer)] = true
	if mp and not server:
		Net.send_loaded()
	if server:
		_update_spotting()
	if "--dumpvis" in Game.dbg_args:
		get_tree().create_timer(6.0).timeout.connect(_dump_vis)
	for a in Game.dbg_args:
		if a.begins_with("--rs="):
			get_viewport().scaling_3d_scale = float(a.substr(5))
		if a == "--noshadow":
			sun.shadow_enabled = false
		if a == "--noglow":
			world_env.glow_enabled = false
		if a == "--noadj":
			world_env.adjustment_enabled = false
		if a.begins_with("--lod="):
			get_viewport().mesh_lod_threshold = float(a.substr(6))
		if a.begins_with("--hide="):
			var what := a.substr(7)
			if what == "tanks":
				for tk: Tank in tanks:
					if tk.has_visuals and tk.visual != null:
						tk.visual.hide()
			elif what == "terrain":
				terrain.get_node("TerrainMesh").hide()
			else:
				for nd in get_tree().get_nodes_in_group("dbg_" + what):
					nd.hide()
	ready_done = true


func _build_environment() -> void:
	var r := make_environment(self)
	world_env = r[0]
	sun = r[1]


## Sky, fog, post effects and the sun - shared with the lobby's shader warm-up (warmup.gd).
static func make_environment(parent: Node) -> Array:
	var web := OS.has_feature("web")
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.46, 0.68)
	sm.sky_horizon_color = Color(0.72, 0.74, 0.72)
	sm.ground_horizon_color = Color(0.6, 0.6, 0.55)
	sm.ground_bottom_color = Color(0.25, 0.24, 0.2)
	sm.sun_angle_max = 25.0
	sm.sky_curve = 0.12
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55 if not web else 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.72, 0.72)
	env.fog_density = 0.0016
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = not web
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_energy = 1.2
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	parent.add_child(sun)
	apply_quality(parent.get_viewport(), env, sun)
	return [env, sun]


## Graphics quality: render scale, LOD aggressiveness, shadows, AA, post effects.
static func apply_quality(vp: Viewport, env: Environment, sun: DirectionalLight3D) -> void:
	var q := Game.quality_level()
	var web := OS.has_feature("web")
	# WebGL: render scaling takes a slow extra path (measured: half the FPS), so the browser always renders native
	vp.mesh_lod_threshold = [6.0, 3.0, 1.0][q]
	vp.msaa_3d = Viewport.MSAA_DISABLED if (web or q < 2) else Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q >= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	sun.directional_shadow_max_distance = [90.0, 150.0, 260.0 if not web else 180.0][q]
	sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if not web else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS][q]
	RenderingServer.directional_shadow_atlas_set_size([2048, 2048, 4096][q], false)
	vp.scaling_3d_scale = [0.7, 0.85, 1.0][q] if not web else 1.0
	if web:
		# WebGL shadows are less precise: larger bias removes the striped "shadow acne"
		sun.shadow_bias = 0.12
		sun.shadow_normal_bias = 2.6
		vp.mesh_lod_threshold = maxf(vp.mesh_lod_threshold, 4.0)
	env.ssao_enabled = q == 2 and not web
	env.glow_enabled = q >= 1


func _singleplayer_config() -> Dictionary:
	var n := Game.team_size
	var player_tank := Game.selected_tank
	var player_loadout := Game.get_loadout(player_tank)
	var allow_special := Game.is_special_tank(player_tank)
	var average_level := float(Game.match_tier(player_tank))
	var slots: Array = []
	for team in 2:
		var names: Array = Game.ALLY_NAMES.duplicate() if team == 0 else Game.ENEMY_NAMES.duplicate()
		names.shuffle()
		for i in n:
			var is_pl := team == 0 and i == 0
			if is_pl:
				slots.append({"team": team, "tank": player_tank, "loadout": player_loadout,
					"name": "Te", "peer": 1})
				continue
			var tank: String = Game.bot_tank_for_level(average_level, allow_special)
			slots.append({"team": team, "tank": tank,
				"loadout": Game.bot_loadout(tank, randf() < 0.3),
				"name": str(names[i % names.size()]), "peer": 0})
	return {"slots": slots, "difficulty": Game.difficulty}


func _spawn_teams() -> void:
	var cfg: Dictionary = Net.battle_config if mp else _singleplayer_config()
	if mp:
		Game.difficulty = int(cfg.difficulty)
	var me := Net.my_id() if mp else 1
	var lanes := [1, 0, 2, 0, 2, 1, 0, 2, 1]
	var per_team := [0, 0]
	for s in cfg.slots:
		var team := int(s.team)
		var i: int = per_team[team]
		per_team[team] += 1
		var base: Vector3 = terrain.BASES[team]
		var sgn := 1.0 if team == 0 else -1.0
		var row := i / 4
		var col := i % 4
		var pos := base + Vector3(-sgn * (10.0 + row * 16.0), 0, (col - 1.5) * 17.0 + row * 6.0)
		pos.y = terrain.height_at(pos.x, pos.z)
		var t := Tank.new()
		t.name = "Tank_%d" % tanks.size()
		t.idx = tanks.size()
		t.owner_peer = int(s.peer)
		add_child(t)
		t.setup(str(s.tank), team, str(s.name), self, visual_world, s.get("loadout", {}))
		t.global_position = pos
		t.rotation.y = -PI / 2.0 if team == 0 else PI / 2.0
		t.died.connect(_on_tank_died)
		var mine := t.owner_peer == me
		t.is_player = mine
		if mine:
			player = t
			t.net_mode = Tank.NET_LOCAL
		elif server and t.owner_peer == 0:
			t.net_mode = Tank.NET_LOCAL
			t.controller = load("res://scripts/ai_controller.gd").new(t, self, lanes[i % lanes.size()])
		else:
			t.net_mode = Tank.NET_REMOTE
		if t.owner_peer > 0:
			peer_tank[t.owner_peer] = t
		t.aim_point = pos + (-t.global_transform.basis.z) * 100.0 + Vector3.UP * 2.0
		tanks.append(t)
	my_team = player.team if player else 0


# ============================================================================ loop
func _process(dt: float) -> void:
	if not ready_done:
		return
	if autotest and player:
		_autotest(dt)
	if server_perf:
		_server_perf(dt)
	hit_flash = maxf(0.0, hit_flash - dt * 1.5)
	if mp and not server:
		if _net_play_ready and countdown <= 0.0 and not finished:
			_net_play_time += dt
		_client_tick(dt)
		return
	if finished:
		return
	# host waits until every client has loaded the battle
	if not waiting_peers.is_empty():
		wait_timeout -= dt
		if wait_timeout <= 0.0:
			waiting_peers.clear()
	elif countdown > 0.0:
		countdown -= dt
		if countdown <= 0.0:
			_on_battle_start()
	else:
		time += dt
	spot_timer -= dt
	if spot_timer <= 0.0:
		spot_timer = 0.35
		_update_spotting()
	_update_capture(dt)
	_check_end()
	if mp and OS.get_cmdline_user_args().has("--debug-shots") and int(time / 15.0) != int((time - dt) / 15.0):
		for pt: Tank in peer_tank.values():
			print("REMOTE_POS t=%d %s %s alive=%s" % [int(time), pt.display_name, str(pt.global_position.round()), str(pt.alive)])
	if mp:
		snap_timer -= dt
		if snap_timer <= 0.0:
			snap_timer = SNAP_RATE
			_send_snapshot()


func _on_battle_start() -> void:
	if started:
		return
	started = true
	for t: Tank in tanks:
		t.frozen = false
	add_message("A CSATA ELKEZDŐDÖTT!", Color(1, 0.9, 0.5), 2.5)


func _client_tick(dt: float) -> void:
	if player and player.alive and not finished:
		state_timer -= dt
		if state_timer <= 0.0:
			state_timer = STATE_RATE
			var p := player.global_position
			var a := player.aim_point
			Net.send_state(PackedFloat32Array([p.x, p.y, p.z, player.rotation.y, player.speed, player.yaw_rate,
				player.turret_yaw, player.gun_pitch, a.x, a.y, a.z]))
	# cosmetic shells that live too long are dropped
	for k in cosmetic.keys():
		if not is_instance_valid(cosmetic[k]):
			cosmetic.erase(k)


func waiting_for_players() -> bool:
	return mp and server and not waiting_peers.is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if hud == null:
		return
	if event.is_action_pressed("pause") and not finished:
		# the same Esc press may already have opened the menu by releasing the browser's pointer lock
		if Time.get_ticks_msec() - hud.auto_pause_ms > 400:
			hud.toggle_pause()
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not hud.pause_visible() and not finished:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _autotest(dt: float) -> void:
	autotest_t += dt
	var args := OS.get_cmdline_user_args()
	if args.has("--botplayer"):
		return
	if autotest_t > 5.5:
		player.controller = null
		player.in_throttle = 1.0
		player.in_steer = 0.15 * sin(autotest_t * 0.5)
		var fwd := -player.global_transform.basis.z
		player.aim_point = player.global_position + fwd * 200 + Vector3.UP * 2
		player.want_fire = false
		for a in args:
			if a.begins_with("--fire-at="):
				if absf(autotest_t - float(a.substr(10))) < dt:
					player.want_fire = true
					player.reload_left = 0.0
	for a in args:
		if a.begins_with("--boom-at=") and autotest_t >= float(a.substr(10)) and autotest_t - dt < float(a.substr(10)):
			var near: Tank = null
			for o: Tank in tanks:
				if o != player and o.alive and (near == null or o.global_position.distance_to(player.global_position) < near.global_position.distance_to(player.global_position)):
					near = o
			if near:
				near.die(player, true)
		if a.begins_with("--view="):
			var v := a.substr(7)
			if v == "side":
				rig.yaw = player.rotation.y + 1.25
				rig.pitch = 0.1
				rig.dist = 8.0
			elif v == "front":
				rig.yaw = player.rotation.y + PI - 0.5
				rig.pitch = 0.08
				rig.dist = 11.0


# ============================================================================ spotting
func is_spotted(t: Tank, by_team: int) -> bool:
	if not t.alive:
		return true
	return spotted[by_team].has(t) and time - float(spotted[by_team][t]) < 2.0


func _update_spotting() -> void:
	for team in 2:
		for e: Tank in tanks:
			if e.team == team or not e.alive:
				continue
			var seen := false
			for o: Tank in tanks:
				if o.team != team or not o.alive:
					continue
				var d: float = o.global_position.distance_to(e.global_position)
				if d < 50.0:
					seen = true
					break
				if d > o.spec.view_range:
					continue
				if o.can_see_point(e.global_position + Vector3.UP * 2.0) or o.can_see_point(e.global_position + Vector3.UP * 1.0 + (-e.global_transform.basis.z) * 2.5):
					seen = true
					break
			if seen:
				spotted[team][e] = time
	_apply_visibility()


func _apply_visibility() -> void:
	if player == null:
		return
	for e: Tank in tanks:
		if e.team != my_team:
			var vis: bool = is_spotted(e, my_team) or not e.alive
			if vis:
				e.last_seen_pos = e.global_position
				e.last_seen_time = time
			e.visible_to_player = vis
			e.set_hidden_in_fog(not vis)
	var now_spotted := is_spotted(player, 1 - my_team) and player.alive
	if now_spotted and not player_was_spotted and countdown <= 0.0:
		hud.sixth_sense()
		Sounds.play_ui(self, "sixth_sense", -6.0)
	player_was_spotted = now_spotted


func alive_count(team: int) -> int:
	var c := 0
	for t: Tank in tanks:
		if t.team == team and t.alive:
			c += 1
	return c


# ============================================================================ capture & end
func _update_capture(dt: float) -> void:
	if countdown > 0.0 or not waiting_peers.is_empty():
		return
	var before0: float = capture[0]
	var before1: float = capture[1]
	for team in 2:
		var b: Vector3 = terrain.BASES[team]
		var inside := 0
		for t: Tank in tanks:
			if t.team != team and t.alive:
				var d := Vector2(t.global_position.x - b.x, t.global_position.z - b.z).length()
				if d < terrain.BASE_R:
					inside += 1
		if inside > 0:
			capture[team] = minf(100.0, capture[team] + CAPTURE_RATE * mini(inside, 3) * dt)
		else:
			capture[team] = maxf(0.0, capture[team] - 25.0 * dt)
	_capture_messages(before0, before1)


func _capture_messages(before0: float, before1: float) -> void:
	if before0 == 0.0 and capture[0] > 0.0:
		if 0 == my_team:
			add_message("A BÁZISUNKAT FOGLALJÁK!", Color(1, 0.35, 0.3), 3.0)
		else:
			add_message("Foglaljuk az ellenséges bázist!", Color(0.5, 1, 0.5), 3.0)
	if before1 == 0.0 and capture[1] > 0.0:
		if 1 == my_team:
			add_message("A BÁZISUNKAT FOGLALJÁK!", Color(1, 0.35, 0.3), 3.0)
		else:
			add_message("Foglaljuk az ellenséges bázist!", Color(0.5, 1, 0.5), 3.0)


func _check_end() -> void:
	if countdown > 0.0 or not waiting_peers.is_empty():
		return
	if alive_count(1) == 0:
		_finish_team(0, "kills")
	elif alive_count(0) == 0:
		_finish_team(1, "kills")
	elif capture[1] >= 100.0:
		_finish_team(0, "capture")
	elif capture[0] >= 100.0:
		_finish_team(1, "capture")
	elif time >= TIME_LIMIT:
		_finish_team(-1, "time")


func _finish_team(winner: int, why: String) -> void:
	if finished:
		return
	var stats := _collect_stats()
	if mp and server:
		Net.send_event("end", [winner, why, stats])
		Net.battle_over()
	_finish_local(winner, why, stats)


## Authoritative per-tank combat statistics sent to every client at the end of the battle.
func _collect_stats() -> Array:
	var out: Array = []
	for t: Tank in tanks:
		out.append({
			"tank": t.spec.id,
			"damage": t.damage_dealt,
			"assisted": t.assisted_damage,
			"blocked": t.blocked_damage,
			"kills": t.kills,
			"shots": t.shots,
			"capture_defense": t.capture_defense_points,
			"hp": t.hp,
			"max_hp": t.max_hp,
		})
	return out


func _apply_stats(stats: Array) -> void:
	for i in mini(stats.size(), tanks.size()):
		var s: Dictionary = stats[i]
		var t: Tank = tanks[i]
		t.damage_dealt = float(s.get("damage", t.damage_dealt))
		t.assisted_damage = float(s.get("assisted", t.assisted_damage))
		t.blocked_damage = float(s.get("blocked", t.blocked_damage))
		t.kills = int(s.get("kills", t.kills))
		t.shots = int(s.get("shots", t.shots))
		t.capture_defense_points = int(s.get("capture_defense", t.capture_defense_points))
		t.hp = maxf(0.0, float(s.get("hp", t.hp)))
		t.max_hp = maxf(1.0, float(s.get("max_hp", t.max_hp)))


func _finish_local(winner: int, why: String, stats: Array = []) -> void:
	if finished:
		return
	finished = true
	if not stats.is_empty():
		_apply_stats(stats)
	var res := "draw" if winner < 0 else ("win" if winner == my_team else "lose")
	var reason := "Lejárt az idő"
	match why:
		"kills":
			reason = "Minden ellenséges harckocsi megsemmisült" if res == "win" else "Csapatunk minden harckocsija megsemmisült"
		"capture":
			reason = "Elfoglaltuk az ellenséges bázist" if res == "win" else "Az ellenség elfoglalta a bázisunkat"
	result = res
	for t: Tank in tanks:
		t.frozen = true
	Game.last_reward = {}
	var local_stats: Dictionary = {}
	if player != null and stats.size() > player.idx:
		local_stats = stats[player.idx]
	elif player != null:
		local_stats = {
			"damage": player.damage_dealt, "assisted": player.assisted_damage,
			"blocked": player.blocked_damage, "kills": player.kills, "shots": player.shots,
			"capture_defense": player.capture_defense_points, "hp": player.hp, "max_hp": player.max_hp,
		}
	if player != null and not _reward_suppressed():
		Game.battle_reward(player.spec.id, local_stats, res)
	Game.last_result = {"result": res, "reason": reason, "reward": Game.last_reward}
	print("RESULT ", res, " - ", reason, " time=", int(time), "s alive=", alive_count(0), ":", alive_count(1))
	if hud == null:
		# dedicated server: back to the lobby so the room owner can start the next battle
		get_tree().create_timer(6.0).timeout.connect(func(): Game.goto_lobby())
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_end(res, reason)


func _reward_suppressed() -> bool:
	return Game.bot_player or autotest or Game.dbg_has("no-reward") \
		or OS.get_cmdline_user_args().has("--botplayer")


# ============================================================================ shells & events
func spawn_shell(shooter: Tank, pos: Vector3, vel: Vector3) -> void:
	shooter.shot_seq += 1
	if server:
		_spawn_auth(shooter, pos, vel, shooter.shot_seq)
	else:
		_spawn_cosmetic(shooter, pos, vel, shooter.shot_seq)
		Net.send_fire(pos, vel.normalized(), shooter.shot_seq)


func _spawn_auth(shooter: Tank, pos: Vector3, vel: Vector3, seq: int) -> void:
	var s := Shell.new()
	add_child(s)
	s.key = "%d:%d" % [shooter.idx, seq]
	s.setup(shooter, pos, vel, self)
	if mp:
		Net.send_event("shot", [shooter.idx, pos, vel, seq])


func _spawn_cosmetic(shooter: Tank, pos: Vector3, vel: Vector3, seq: int) -> void:
	var key := "%d:%d" % [shooter.idx, seq]
	if cosmetic.has(key) and is_instance_valid(cosmetic[key]):
		cosmetic[key].queue_free()
	var s := Shell.new()
	s.cosmetic = true
	s.key = key
	add_child(s)
	s.setup(shooter, pos, vel, self)
	cosmetic[key] = s


func _drop_cosmetic(key: String) -> void:
	if cosmetic.has(key):
		if is_instance_valid(cosmetic[key]):
			cosmetic[key].queue_free()
		cosmetic.erase(key)


func camera_shake(a: float) -> void:
	if rig:
		rig.add_shake(a)


func add_message(text: String, color: Color, dur := 2.2) -> void:
	messages.append({"text": text, "color": color, "t": dur, "dur": dur})
	if messages.size() > 4:
		messages.pop_front()


func on_shell_result(shooter: Tank, target: Tank, res: String, dealt: float, zone: String, part: String) -> void:
	if OS.get_cmdline_user_args().has("--debug-shots"):
		print("SHOT ", shooter.spec.id, "->", target.spec.id, " ", res, " ", part, " ", zone)
	shooter.hits += 1 if res == "pen" else 0
	if res == "pen":
		shooter.damage_dealt += dealt
		if server:
			# Spotting assistance for human allies who currently see the target.
			for ally: Tank in tanks:
				if ally == shooter or ally == target or not ally.alive or ally.owner_peer <= 0:
					continue
				if ally.team != shooter.team:
					continue
				if ally.global_position.distance_to(target.global_position) <= ally.spec.view_range \
						and ally.can_see_point(target.global_position + Vector3.UP * 1.8):
					ally.assisted_damage += dealt
	else:
		if server:
			target.blocked_damage += shooter.spec.damage
	if shooter == player:
		match res:
			"pen":
				add_message("Átütés! -%d" % int(dealt), Color(1.0, 0.6, 0.2))
			"nopen":
				add_message("Nem ütötte át!", Color(0.85, 0.85, 0.85))
			"ricochet":
				add_message("Gellert kapott! (lepattant)", Color(0.7, 0.85, 1.0))
	if target == player:
		hit_flash = 1.0 if res == "pen" else 0.45
		camera_shake(0.6 if res == "pen" else 0.35)
		match res:
			"pen":
				add_message("Átütöttek minket! -%d (%s)" % [int(dealt), _zone_hu(zone, part)], Color(1.0, 0.3, 0.25))
			"nopen":
				add_message("A páncél felfogta!", Color(0.6, 1.0, 0.6))
			"ricochet":
				add_message("Lepattant rólunk a lövedék!", Color(0.6, 1.0, 0.6))
	if res == "pen" and target.visible_to_player:
		dmg_popups.append({"pos": target.global_position + Vector3.UP * 3.2, "text": "-%d" % int(dealt),
			"t": 1.6, "color": Color(1, 0.75, 0.3) if shooter == player else Color(1, 0.35, 0.3)})


func _zone_hu(zone: String, part: String) -> String:
	var z: String = {"front": "elöl", "side": "oldalt", "rear": "hátul", "roof": "felülről"}.get(zone, zone)
	var p: String = {"hull": "test", "turret": "torony", "mantlet": "lövegpajzs"}.get(part, part)
	return "%s, %s" % [p, z]


func on_track_broken(target: Tank, shooter: Tank) -> void:
	if mp and server:
		Net.send_event("track", [target.idx, shooter.idx if shooter else -1])
	if target == player:
		add_message("Elszakadt a lánctalp! Javítás...", Color(1.0, 0.8, 0.3), 3.0)
	elif shooter == player:
		add_message("Lánctalp leverve!", Color(0.9, 0.9, 0.5))


func on_tank_damaged(target: Tank, attacker: Tank, _amount: float) -> void:
	for team in 2:
		if target.team != team and capture[team] > 0.0:
			var b: Vector3 = terrain.BASES[team]
			if Vector2(target.global_position.x - b.x, target.global_position.z - b.z).length() < terrain.BASE_R:
				capture[team] = maxf(0.0, capture[team] - 40.0)
				if server and attacker != null and attacker.team != target.team:
					attacker.capture_defense_points += 1
	if attacker and attacker.team != target.team:
		spotted[target.team][attacker] = time


func _on_tank_died(t: Tank, killer: Tank, ammo_rack: bool) -> void:
	if mp and server:
		Net.send_event("die", [t.idx, killer.idx if killer else -1, ammo_rack])
	var kname := killer.display_name if killer else "?"
	var kc := Color(0.45, 0.95, 0.45) if killer and killer.team == my_team else Color(1.0, 0.4, 0.35)
	kill_feed.append({"text": "%s (%s)  ->  %s (%s)" % [kname, killer.spec.name if killer else "", t.display_name, t.spec.name],
		"color": kc, "t": 8.0})
	if kill_feed.size() > 6:
		kill_feed.pop_front()
	if killer:
		killer.kills += 1
	print("KILL t=%d %s -> %s" % [int(time), kname, t.display_name])
	if killer == player:
		add_message("KILŐVE: %s" % t.display_name, Color(1.0, 0.85, 0.3), 3.0)
		camera_shake(0.3)
	if t == player:
		add_message("Megsemmisítettek. Nézd a csatát, vagy Esc -> menü.", Color(1.0, 0.4, 0.35), 5.0)


# ============================================================================ network: host side
## Time on the server's simulation timeline that the client should render. Playback runs on
## its own clock and is nudged toward "newest snapshot - jitter margin" instead of using packet
## arrival times, so network jitter cannot change the visible playback speed.
func net_playback_time() -> float:
	if mp and not server:
		return _net_play_time
	return time - 0.1


func _observe_snapshot(server_t: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _last_snap_arrival > 0.0:
		var interval := now - _last_snap_arrival
		_snap_jitter = lerpf(_snap_jitter, absf(interval - SNAP_RATE), 0.12)
	_last_snap_arrival = now
	_net_interp_delay = clampf(0.09 + _snap_jitter * 1.6, 0.1, 0.2)
	var desired := server_t - _net_interp_delay
	if not _net_play_ready or absf(desired - _net_play_time) > 0.25:
		# First packet or returning from a hidden/paused tab: never fast-forward through
		# stale snapshots, snap the timeline once instead.
		_net_play_time = desired
		_net_play_ready = true
	else:
		_net_play_time += clampf((desired - _net_play_time) * 0.08, -0.012, 0.012)


func _send_snapshot() -> void:
	snap_seq += 1
	var arr := PackedFloat32Array([time, countdown if waiting_peers.is_empty() else COUNTDOWN + 0.99, capture[0], capture[1], snap_seq])
	for t: Tank in tanks:
		var p := t.global_position
		var flags := 0
		if t.alive:
			flags |= 1
		if is_spotted(t, 0):
			flags |= 2
		if is_spotted(t, 1):
			flags |= 4
		arr.append_array([p.x, p.y, p.z, t.rotation.y, t.speed, t.yaw_rate, t.turret_yaw, t.gun_pitch,
			t.hp, float(flags), t.reload_left, t.track_broken])
	for peer in peer_tank:
		if int(peer) > 1 and not waiting_peers.has(peer):
			Net.send_snapshot_to(int(peer), arr)


func net_client_loaded(peer: int) -> void:
	waiting_peers.erase(peer)


func net_remote_state(peer: int, a: PackedFloat32Array) -> void:
	if not peer_tank.has(peer) or a.size() < 11:
		return
	var t: Tank = peer_tank[peer]
	if t.net_mode != Tank.NET_REMOTE or not t.alive:
		return
	t.push_state(time, Vector3(a[0], a[1], a[2]), a[3], a[4], a[5], a[6], a[7])
	t.aim_point = Vector3(a[8], a[9], a[10])


func net_remote_fire(peer: int, origin: Vector3, dir: Vector3, seq: int) -> void:
	if not peer_tank.has(peer) or finished:
		return
	var t: Tank = peer_tank[peer]
	if not t.alive or t.frozen or t.reload_left > 0.6:
		return
	if origin.distance_to(t.global_position) > 12.0:
		origin = t.muzzle_transform().origin
	t.reload_left = t.spec.reload
	t.shots += 1
	if OS.get_cmdline_user_args().has("--debug-shots"):
		print("REMOTE_FIRE from peer ", peer, " tank ", t.display_name, " at ", t.global_position.round())
	t.shot_fx(origin, dir.normalized())
	_spawn_auth(t, origin, dir.normalized() * float(t.spec.shell_speed), seq)


func net_peer_left(peer: int) -> void:
	if not peer_tank.has(peer):
		return
	var t: Tank = peer_tank[peer]
	peer_tank.erase(peer)
	waiting_peers.erase(peer)
	if t.alive:
		t.net_mode = Tank.NET_LOCAL
		t.owner_peer = 0
		t.frozen = not started
		t.controller = load("res://scripts/ai_controller.gd").new(t, self, 1)
		t.display_name += " (bot)"
		t.marker_label = "%s  %s" % [t.spec.name, t.display_name]
	add_message("%s elhagyta a csatát - egy bot veszi át." % t.display_name, Color(0.9, 0.9, 0.6), 3.0)


# ============================================================================ network: client side
func net_snapshot(a: PackedFloat32Array) -> void:
	if not ready_done or finished:
		return
	var n := tanks.size()
	if a.size() < 5 + n * SNAP_FIELDS:
		return
	var seq := int(a[4])
	if seq <= _last_snapshot_seq:
		return
	_last_snapshot_seq = seq
	time = a[0]
	_observe_snapshot(time)
	var cd := a[1]
	var before0: float = capture[0]
	var before1: float = capture[1]
	capture[0] = a[2]
	capture[1] = a[3]
	if countdown > 0.0 and cd <= 0.0:
		_on_battle_start()
	countdown = cd
	_capture_messages(before0, before1)
	for i in n:
		var t: Tank = tanks[i]
		var o := 5 + i * SNAP_FIELDS
		var flags := int(a[o + 9])
		if t.alive:
			t.hp = a[o + 8]
		for team in 2:
			if flags & (2 << team):
				spotted[team][t] = time
		if t.net_mode == Tank.NET_REMOTE:
			t.push_state(time, Vector3(a[o], a[o + 1], a[o + 2]), a[o + 3], a[o + 4], a[o + 5], a[o + 6], a[o + 7])
			t.reload_left = a[o + 10]
			t.track_broken = a[o + 11]
	_apply_visibility()


func net_event(kind: String, d: Array) -> void:
	if not ready_done:
		return
	match kind:
		"shot":
			var t: Tank = tanks[int(d[0])]
			if t == player:
				return
			var vel: Vector3 = d[2]
			t.shot_fx(d[1], vel.normalized())
			_spawn_cosmetic(t, d[1], vel, int(d[3]))
		"hit":
			# [key, pos, normal, res, target, dealt, zone, part, shooter, new_vel]
			var key: String = d[0]
			_drop_cosmetic(key)
			var pos: Vector3 = d[1]
			var nrm: Vector3 = d[2]
			var res: String = d[3]
			var target: Tank = tanks[int(d[4])]
			var shooter: Tank = tanks[int(d[8])]
			Shell.play_hit_fx(self, res, pos, nrm)
			on_shell_result(shooter, target, res, float(d[5]), d[6], d[7])
			if res == "ricochet":
				var nv: Vector3 = d[9]
				var s := Shell.new()
				s.cosmetic = true
				s.key = key
				s.ricochets = 1
				add_child(s)
				s.setup(shooter, pos + nrm * 0.08, nv, self)
				cosmetic[key] = s
		"ground":
			_drop_cosmetic(d[0])
			Shell.play_ground_fx(self, d[1])
		"wreck":
			_drop_cosmetic(d[0])
			FX.sparks(self, d[1], d[2], 20, 8.0)
			Sounds.play3d(self, "nonpen", d[1], -6.0, 0.8, 300.0)
		"track":
			var t: Tank = tanks[int(d[0])]
			t.break_track()
			on_track_broken(t, tanks[int(d[1])] if int(d[1]) >= 0 else null)
		"die":
			var t: Tank = tanks[int(d[0])]
			t.die(tanks[int(d[1])] if int(d[1]) >= 0 else null, bool(d[2]))
		"end":
			var stats: Array = d[2] if d.size() > 2 else []
			_finish_local(int(d[0]), str(d[1]), stats)


func _dump_vis() -> void:
	var st := {}
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is GeometryInstance3D and n.is_visible_in_tree():
			var gi := n as GeometryInstance3D
			var surf := 1
			if gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
				surf = (gi as MeshInstance3D).mesh.get_surface_count()
			elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh and (gi as MultiMeshInstance3D).multimesh.mesh:
				surf = (gi as MultiMeshInstance3D).multimesh.mesh.get_surface_count()
			var key := "%s<%s %s sh=%d" % [n.get_parent().name.left(12), gi.get_class(), String(n.name).left(14).rstrip("0123456789_"), int(gi.cast_shadow)]
			if not st.has(key):
				st[key] = [0, 0]
			st[key][0] += 1
			st[key][1] += surf
	for k in st:
			print("VIS %4d nodes %4d surf  %s" % [st[k][0], st[k][1], k])


func _build_server_only() -> void:
	Engine.max_fps = 60
	server_perf = "--perf" in Game.dbg_args
	for s in Net.battle_config.slots:
		if int(s.peer) > 1:
			waiting_peers[int(s.peer)] = true
	_update_spotting()
	ready_done = true
	print("SERVER battle ready: %d tanks, waiting for %d players" % [tanks.size(), waiting_peers.size()])


func _server_perf(dt: float) -> void:
	perf_t += dt
	perf_n += 1
	if perf_t >= 5.0:
		print("SPERF fps=%d process=%.2fms physics=%.2fms tanks=%.2fms/frame objects=%d" % [Performance.get_monitor(Performance.TIME_FPS),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Tank.prof_us / 1000.0 / perf_n, Performance.get_monitor(Performance.OBJECT_COUNT)])
		Tank.prof_us = 0
		perf_t = 0.0
		perf_n = 0
