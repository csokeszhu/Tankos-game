extends Control
## WoT-like battle HUD drawn with the CanvasItem API, plus pause / end-of-battle panels.

var battle: Node
var font: Font
var sixth := 0.0
var pause_panel: PanelContainer
var end_panel: PanelContainer
var help_t := 14.0
var help_reminder := false
var reload_ready_played := true
var was_captured := false
var auto_pause_ms := -10000
var _gun_query := PhysicsRayQueryParameters3D.new()
var _gun_exclude: Array[RID] = []
var _top_timer_text := ""
var _top_timer_sec := -1
var _top_score_text := ""
var _top_score_key := -1
var _hp_text := ""
var _hp_key := -1
var _speed_text := ""
var _speed_key := -1
var _reload_text := ""
var _reload_key := -1
var _dmg_text := ""
var _dmg_key := -1
var _pen_text := ""
var _pen_key := -1
var _fps_text := ""
var _fps_key := -1

const GREEN := Color(0.45, 0.95, 0.45)
const RED := Color(1.0, 0.35, 0.3)
const GOLD := Color(0.84, 0.75, 0.51)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = ThemeDB.fallback_font
	_gun_query.collision_mask = Tank.LAYER_TERRAIN | Tank.LAYER_OBSTACLE | Tank.LAYER_ARMOR
	perf_on = OS.get_cmdline_user_args().has("--perf")
	if OS.has_feature("web"):
		perf_on = str(JavaScriptBridge.eval("window.location.search")).contains("perf")
	var battles_played := int(Game.profile.get("stats", {}).get("battles", 0))
	help_t = 14.0 if battles_played < 3 else 0.0
	help_reminder = battles_played >= 3
	_build_pause()


var perf_t := 0.0
var perf_frames := 0
var hud_us := 0
var perf_on := false


func _process(dt: float) -> void:
	if perf_on:
		perf_t += dt
		perf_frames += 1
		if perf_t > 3.0:
			print("PERF frame=%.1fms tanks=%.2fms/frame hud=%.2fms/frame" % [perf_t * 1000.0 / perf_frames, Tank.prof_us / 1000.0 / perf_frames, hud_us / 1000.0 / perf_frames])
			Tank.prof_us = 0
			hud_us = 0
			perf_frames = 0
			perf_t = 0.0
			print("PERF fps=%d process=%.1fms physics=%.1fms objects=%d prims=%dk draws=%d" % [Performance.get_monitor(Performance.TIME_FPS), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	sixth = maxf(0.0, sixth - dt)
	help_t -= dt
	# Browser: Esc / Alt-Tab releases the pointer lock without the page seeing the key -> open the menu
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if was_captured and not captured and OS.has_feature("web") and not pause_panel.visible and not battle.finished:
		toggle_pause()
		auto_pause_ms = Time.get_ticks_msec()
	was_captured = captured
	for i in range(battle.messages.size() - 1, -1, -1):
		var m: Dictionary = battle.messages[i]
		m.t -= dt
		if m.t <= 0.0:
			battle.messages.remove_at(i)
	for i in range(battle.kill_feed.size() - 1, -1, -1):
		var k: Dictionary = battle.kill_feed[i]
		k.t -= dt
		if k.t <= 0.0:
			battle.kill_feed.remove_at(i)
	for i in range(battle.dmg_popups.size() - 1, -1, -1):
		var p: Dictionary = battle.dmg_popups[i]
		p.t -= dt
		p.pos += Vector3.UP * dt * 1.5
		if p.t <= 0.0:
			battle.dmg_popups.remove_at(i)
	var pl: Tank = battle.player
	if pl and pl.alive:
		if pl.reload_left <= 0.0 and not reload_ready_played:
			reload_ready_played = true
			Sounds.play_ui(battle, "reload_done", -10.0)
		elif pl.reload_left > 0.0:
			reload_ready_played = false
	# While the pause menu covers the game the last HUD image stays on screen; redrawing it
	# (and its raycasts/draw strings) every frame would only waste main-thread time.
	if not (get_tree().paused and pause_panel != null and pause_panel.visible):
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and get_tree().paused:
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("help"):
		help_t = 14.0
		get_viewport().set_input_as_handled()


func sixth_sense() -> void:
	sixth = 3.0


# ============================================================================ drawing
func _text(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, shadow := true) -> void:
	if shadow:
		draw_string(font, pos + Vector2(1.5, 1.5), s, align, width, size, Color(0, 0, 0, 0.75 * col.a))
	draw_string(font, pos, s, align, width, size, col)


func _draw() -> void:
	if battle == null or battle.player == null:
		return
	if not perf_on:
		_draw_all()
		return
	var _t0 := Time.get_ticks_usec()
	_draw_all()
	hud_us += Time.get_ticks_usec() - _t0


func _draw_all() -> void:
	var vp := get_viewport_rect().size
	var rig: Node3D = battle.rig
	var cam: Camera3D = rig.cam
	var pl: Tank = battle.player
	if rig.sniper and pl.alive:
		_draw_sniper(vp)
	_draw_markers(cam, vp)
	if pl.alive:
		_draw_gun_marker(cam, vp, pl, rig)
	_draw_top_panel(vp)
	var fps := Engine.get_frames_per_second()
	var fc := Color(0.5, 1, 0.5) if fps >= 50 else (Color(1, 0.85, 0.3) if fps >= 30 else Color(1, 0.4, 0.3))
	if fps != _fps_key:
		_fps_key = fps
		_fps_text = "FPS: %d" % fps
	_text(Vector2(10, 22), _fps_text, 16, fc)
	_draw_kill_feed(vp)
	_draw_messages(vp)
	_draw_damage_panel(vp, pl)
	_draw_minimap(vp, pl, rig)
	if sixth > 0.0:
		var c := Vector2(vp.x * 0.5 - 220, vp.y * 0.5 - 120)
		var a := clampf(sixth, 0.0, 1.0)
		draw_circle(c, 26, Color(1.0, 0.6, 0.1, 0.85 * a))
		draw_arc(c, 26, 0, TAU, 32, Color(1, 0.9, 0.6, a), 2.5)
		_text(c + Vector2(-5, 11), "!", 32, Color(0.15, 0.08, 0.0, a), HORIZONTAL_ALIGNMENT_LEFT, -1, false)
		_text(c + Vector2(34, 8), "Felderítettek!", 18, Color(1, 0.8, 0.4, a))
	if battle.hit_flash > 0.0:
		var a: float = battle.hit_flash * 0.45
		draw_arc(vp * 0.5, vp.length() * 0.5 + 40, 0, TAU, 64, Color(0.8, 0.05, 0.0, a), 220)
	if battle.countdown > 0.0:
		_text(Vector2(0, vp.y * 0.36), "A csata kezdetéig", 26, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
		if battle.countdown > battle.COUNTDOWN or battle.waiting_for_players():
			_text(Vector2(0, vp.y * 0.36 + 60), "Várakozás a többi játékosra...", 30, GOLD, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
		else:
			_text(Vector2(0, vp.y * 0.36 + 80), str(int(ceil(battle.countdown))), 84, GOLD, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	if help_t > 0.0 and not battle.finished:
		var a := clampf(help_t, 0.0, 1.0)
		var lines := "W/S: előre/hátra    A/D: fordulás    Egér: célzás    Bal klikk: lövés    Jobb klikk (tartva): torony rögzítése    Shift / görgő: mesterlövész-nézet    Tab: eredmények    Esc: menü"
		draw_rect(Rect2(vp.x * 0.5 - 640, vp.y - 236, 1280, 34), Color(0, 0, 0, 0.45 * a))
		_text(Vector2(0, vp.y - 213), lines, 15, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	elif help_reminder and not battle.finished:
		_text(Vector2(20, vp.y - 16), "F1: irányítási súgó", 13, Color(1, 1, 1, 0.4))
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not pause_panel.visible and not battle.finished \
			and not Game.bot_player and not battle.autotest:
		draw_rect(Rect2(vp.x * 0.5 - 300, 84, 600, 44), Color(0, 0, 0, 0.6))
		_text(Vector2(0, 84 + 29), "Kattints a játéktérre az irányításhoz (egér rögzítése)", 19, GOLD, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	if Input.is_action_pressed("scoreboard") or battle.finished and false:
		_draw_scoreboard(vp)
	for p: Dictionary in battle.dmg_popups:
		if cam.is_position_behind(p.pos):
			continue
		var sp := cam.unproject_position(p.pos)
		var c: Color = p.color
		c.a = clampf(p.t, 0.0, 1.0)
		_text(sp + Vector2(-30, 0), p.text, 24, c, HORIZONTAL_ALIGNMENT_CENTER, 60)


func _draw_sniper(vp: Vector2) -> void:
	var c := vp * 0.5
	var r := vp.y * 0.47
	draw_arc(c, r + vp.x * 0.5, 0, TAU, 128, Color(0, 0, 0, 0.92), vp.x)
	draw_arc(c, r, 0, TAU, 128, Color(0.05, 0.05, 0.05, 1), 3)
	var rig: Node3D = battle.rig
	_text(Vector2(c.x + r * 0.45, c.y + r * 0.62), "%dx" % int(rig.zoom), 18, Color(0.9, 0.9, 0.8))


func _pen_color(pl: Tank, rig: Node3D) -> Color:
	var col: Object = rig.aim_collider
	if col == null or not col.has_meta("tank"):
		return Color(1, 1, 1, 0.9)
	var t: Tank = col.get_meta("tank")
	if t.team == pl.team or not t.alive:
		return Color(1, 1, 1, 0.9)
	var arm := t.armor_at(col.get_meta("part"), rig.aim_normal, rig.aim_point)
	var dir: Vector3 = (rig.aim_point - pl.muzzle_transform().origin).normalized()
	var ang := rad_to_deg(acos(clampf(-dir.dot(rig.aim_normal), 0.0, 1.0)))
	var ric := Shell.ricochet_chance(ang, arm.armor, pl.spec.caliber)
	if ric >= 0.5:
		return RED
	if ric > 0.0:
		return Color(1.0, 0.85, 0.2)
	if false:
		return RED
	var eff: float = arm.armor / maxf(cos(deg_to_rad(maxf(0.0, ang - 5.0))), 0.12)
	var pen: float = pl.spec.pen
	if pen > eff * 1.15:
		return Color(0.3, 1.0, 0.3)
	if pen > eff * 0.85:
		return Color(1.0, 0.85, 0.2)
	return RED


func _draw_gun_marker(cam: Camera3D, vp: Vector2, pl: Tank, rig: Node3D) -> void:
	# where the gun currently points
	var mt := pl.muzzle_transform()
	var dir := pl.gun_direction()
	_gun_exclude.clear()
	for b: Node in pl.armor_bodies:
		_gun_exclude.append(b.get_rid())
	_gun_query.from = mt.origin
	_gun_query.to = mt.origin + dir * 1500.0
	_gun_query.exclude = _gun_exclude
	var res := pl.get_world_3d().direct_space_state.intersect_ray(_gun_query)
	var hp: Vector3 = mt.origin + dir * 1500.0 if res.is_empty() else res.position
	if cam.is_position_behind(hp):
		return
	var sp := cam.unproject_position(hp)
	var disp := pl.dispersion_angle()
	var r := clampf(tan(disp) / tan(deg_to_rad(cam.fov) * 0.5) * vp.y * 0.5, 6.0, vp.y * 0.45)
	var cfg: Dictionary = Game.crosshair_sniper if rig.sniper else Game.crosshair_normal
	var enemy := _enemy_target(pl, rig)
	var col: Color = cfg.get("color", Color.WHITE)
	if bool(cfg.get("pen_color", true)) and enemy != null:
		col = _pen_color(pl, rig)
	var dist := pl.global_position.distance_to(hp)
	var frac: float = 1.0 - clampf(pl.reload_left / maxf(pl.spec.reload, 0.01), 0.0, 1.0)
	Crosshair.draw(self, sp, r, frac, col, cfg, dist)
	# reload arc
	if pl.reload_left > 0.0:
		_text(sp + Vector2(r + 22, 6), "%.1f" % pl.reload_left, 15, Color(1.0, 0.7, 0.4))
	if pl.turret_locked:
		_text(sp + Vector2(-60, r + 40), "TORONY RÖGZÍTVE", 14, Color(1, 0.8, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 120)


func _enemy_target(pl: Tank, rig: Node3D) -> Tank:
	var col: Object = rig.aim_collider
	if col != null and col.has_meta("tank"):
		var t: Tank = col.get_meta("tank")
		if t.team != pl.team and t.alive:
			return t
	return null


func _draw_markers(cam: Camera3D, vp: Vector2) -> void:
	for t: Tank in battle.tanks:
		if t == battle.player or not t.alive:
			continue
		var ally: bool = t.team == battle.player.team
		if not ally and not t.visible_to_player:
			continue
		var p: Vector3 = t.global_position + Vector3.UP * 4.2
		if cam.is_position_behind(p):
			continue
		var d := cam.global_position.distance_to(p)
		if d > 700.0:
			continue
		var sp := cam.unproject_position(p)
		if sp.x < -50 or sp.y < -50 or sp.x > vp.x + 50 or sp.y > vp.y + 50:
			continue
		var col := GREEN if ally else RED
		var w := 64.0
		var f: float = t.hp / t.max_hp
		_text(sp + Vector2(-w, -10), t.marker_label, 14, col, HORIZONTAL_ALIGNMENT_CENTER, w * 2)
		draw_rect(Rect2(sp + Vector2(-w * 0.5, -4), Vector2(w, 6)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(sp + Vector2(-w * 0.5 + 1, -3), Vector2((w - 2) * f, 4)), col)
		if not ally:
			# small red chevron
			draw_colored_polygon(PackedVector2Array([sp + Vector2(-7, 6), sp + Vector2(7, 6), sp + Vector2(0, 14)]), col)


func _tank_icon(pos: Vector2, t: Tank, col: Color) -> void:
	var c := col if t.alive else Color(0.35, 0.35, 0.35)
	draw_rect(Rect2(pos, Vector2(38, 26)), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(pos, Vector2(38, 26)), c, false, 1.5)
	_text(pos + Vector2(0, 10), Game.tank_tier_label(t.spec.id), 9, GOLD, HORIZONTAL_ALIGNMENT_CENTER, 38, false)
	_text(pos + Vector2(0, 22), Game.tank_short_name(t.spec.id), 11, c, HORIZONTAL_ALIGNMENT_CENTER, 38, false)
	if t.alive:
		draw_rect(Rect2(pos + Vector2(0, 28), Vector2(38, 4)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(pos + Vector2(0, 28), Vector2(38 * t.hp / t.max_hp, 4)), c)
	else:
		draw_line(pos + Vector2(4, 4), pos + Vector2(34, 22), Color(0.8, 0.2, 0.2), 2)
	if t == battle.player:
		draw_rect(Rect2(pos - Vector2(2, 2), Vector2(42, 38)), GOLD, false, 1.5)


func _draw_top_panel(vp: Vector2) -> void:
	var cx := vp.x * 0.5
	draw_rect(Rect2(cx - 70, 6, 140, 58), Color(0, 0, 0, 0.5))
	var left: float = battle.TIME_LIMIT - battle.time
	var sec := maxi(0, int(left))
	if sec != _top_timer_sec:
		_top_timer_sec = sec
		_top_timer_text = "%d:%02d" % [sec / 60, sec % 60]
	_text(Vector2(cx - 70, 26), _top_timer_text, 18, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, 140)
	var alive0: int = battle.alive_count(0)
	var alive1: int = battle.alive_count(1)
	var score_key := alive0 * 100 + alive1
	if score_key != _top_score_key:
		_top_score_key = score_key
		_top_score_text = "%d  :  %d" % [alive0, alive1]
	_text(Vector2(cx - 70, 56), _top_score_text, 26, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, 140)
	var ai := 0
	var ei := 0
	for t: Tank in battle.tanks:
		if t.team == battle.my_team:
			_tank_icon(Vector2(cx - 120 - ai * 44, 12), t, GREEN)
			ai += 1
		else:
			_tank_icon(Vector2(cx + 82 + ei * 44, 12), t, RED)
			ei += 1
	# capture bars
	var y := 78.0
	for team in 2:
		var cp: float = battle.capture[team]
		if cp > 0.0:
			var col := RED if team == battle.my_team else GREEN
			var lbl := "Bázisunk foglalása" if team == battle.my_team else "Ellenséges bázis foglalása"
			draw_rect(Rect2(cx - 160, y, 320, 20), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(cx - 158, y + 2, 316 * cp / 100.0, 16), col)
			_text(Vector2(cx - 160, y + 15), "%s  %d%%" % [lbl, int(cp)], 13, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, 320)
			y += 26.0


func _draw_kill_feed(vp: Vector2) -> void:
	var y := 90.0
	for k: Dictionary in battle.kill_feed:
		var c: Color = k.color
		c.a = clampf(k.t, 0.0, 1.0)
		draw_rect(Rect2(vp.x - 430, y - 17, 420, 24), Color(0, 0, 0, 0.45 * c.a))
		_text(Vector2(vp.x - 424, y), k.text, 15, c)
		y += 27.0


func _draw_messages(vp: Vector2) -> void:
	var y := vp.y * 0.5 + 95.0
	for m: Dictionary in battle.messages:
		var c: Color = m.color
		c.a = clampf(m.t / 0.4, 0.0, 1.0)
		_text(Vector2(0, y), m.text, 24, c, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
		y += 32.0


func _draw_damage_panel(vp: Vector2, pl: Tank) -> void:
	var o := Vector2(16, vp.y - 178)
	draw_rect(Rect2(o, Vector2(330, 162)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(o, Vector2(330, 162)), Color(GOLD, 0.5), false, 1.0)
	_text(o + Vector2(12, 26), "%s" % pl.spec.name, 22, GOLD)
	_text(o + Vector2(190, 26), str(pl.spec.get("role_label", "")), 13, Color(0.8, 0.8, 0.8))
	var f := pl.hp / pl.max_hp
	var hc := Color(0.35, 0.9, 0.35).lerp(Color(1, 0.3, 0.2), 1.0 - f)
	draw_rect(Rect2(o + Vector2(12, 40), Vector2(306, 20)), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(o + Vector2(14, 42), Vector2(302 * f, 16)), hc)
	var hp_key := int(pl.hp) * 100000 + int(pl.max_hp)
	if hp_key != _hp_key:
		_hp_key = hp_key
		_hp_text = "%d / %d" % [int(pl.hp), int(pl.max_hp)]
	_text(o + Vector2(12, 56), _hp_text, 14, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, 306)
	var speed_key := int(absf(pl.speed) * 3.6)
	if speed_key != _speed_key:
		_speed_key = speed_key
		_speed_text = "Sebesség: %d km/h" % speed_key
	_text(o + Vector2(12, 88), _speed_text, 16, Color(1, 1, 1))
	if pl.reload_left > 0.0:
		var reload_key := int(pl.reload_left * 10.0)
		if reload_key != _reload_key:
			_reload_key = reload_key
			_reload_text = "Töltés: %.1f s" % pl.reload_left
		_text(o + Vector2(180, 88), _reload_text, 16, Color(1.0, 0.65, 0.3))
	else:
		_reload_key = -1
		_text(o + Vector2(180, 88), "TÖLTVE", 16, Color(0.4, 1.0, 0.4))
	var dmg_key := int(pl.damage_dealt) * 10000 + pl.kills
	if dmg_key != _dmg_key:
		_dmg_key = dmg_key
		_dmg_text = "Sebzés: %d    Kilövés: %d" % [int(pl.damage_dealt), pl.kills]
	_text(o + Vector2(12, 116), _dmg_text, 16, Color(0.95, 0.85, 0.6))
	if pl.track_broken > 0.0:
		_text(o + Vector2(12, 146), "LÁNCTALP SÉRÜLT  (%.1f s)" % pl.track_broken, 16, Color(1.0, 0.35, 0.3))
	elif not pl.alive:
		_text(o + Vector2(12, 146), "MEGSEMMISÜLT", 16, RED)
	else:
		var pen_key := int(pl.spec.pen) * 100000 + int(pl.spec.damage)
		if pen_key != _pen_key:
			_pen_key = pen_key
			_pen_text = "Átütés: %d mm   Sebzés: %d" % [int(pl.spec.pen), int(pl.spec.damage)]
		_text(o + Vector2(12, 146), _pen_text, 14, Color(0.75, 0.75, 0.75))


func _draw_minimap(vp: Vector2, pl: Tank, rig: Node3D) -> void:
	var size := 270.0
	var o := Vector2(vp.x - size - 16, vp.y - size - 16)
	var tr: Node = battle.terrain
	draw_rect(Rect2(o - Vector2(3, 3), Vector2(size + 6, size + 6)), Color(0, 0, 0, 0.7))
	draw_texture_rect(tr.minimap_tex, Rect2(o, Vector2(size, size)), false)
	# grid
	for i in range(1, 10):
		var g := size * i / 10.0
		draw_line(o + Vector2(g, 0), o + Vector2(g, size), Color(0, 0, 0, 0.15), 1)
		draw_line(o + Vector2(0, g), o + Vector2(size, g), Color(0, 0, 0, 0.15), 1)
	# bases
	for team in 2:
		var bv: Vector3 = tr.BASES[team]
		var bp := o + Vector2((bv.x + tr.PLAY) / (2.0 * tr.PLAY), (bv.z + tr.PLAY) / (2.0 * tr.PLAY)) * size
		var c := GREEN if team == battle.my_team else RED
		draw_arc(bp, tr.BASE_R / (2.0 * tr.PLAY) * size, 0, TAU, 24, c, 2.0)
		draw_circle(bp, 3, c)
	# view range and camera direction
	var pp := o + Vector2((pl.global_position.x + tr.PLAY) / (2.0 * tr.PLAY), (pl.global_position.z + tr.PLAY) / (2.0 * tr.PLAY)) * size
	draw_arc(pp, pl.spec.view_range / (2.0 * tr.PLAY) * size, 0, TAU, 64, Color(1, 1, 1, 0.35), 1.0)
	var f := Vector2(-sin(rig.yaw), -cos(rig.yaw))
	draw_line(pp, pp + f * 40.0, Color(1, 1, 1, 0.5), 1.5)
	for t: Tank in battle.tanks:
		var ally: bool = t.team == pl.team
		var p := o + Vector2((t.global_position.x + tr.PLAY) / (2.0 * tr.PLAY), (t.global_position.z + tr.PLAY) / (2.0 * tr.PLAY)) * size
		if not t.alive:
			var c := Color(0.25, 0.25, 0.25)
			draw_line(p + Vector2(-4, -4), p + Vector2(4, 4), c, 2)
			draw_line(p + Vector2(-4, 4), p + Vector2(4, -4), c, 2)
			continue
		var col := GREEN if ally else RED
		if not ally and not t.visible_to_player:
			if battle.time - t.last_seen_time < 20.0 and t.last_seen_time > 0.0:
				p = o + Vector2((t.last_seen_pos.x + tr.PLAY) / (2.0 * tr.PLAY), (t.last_seen_pos.z + tr.PLAY) / (2.0 * tr.PLAY)) * size
				col = Color(0.75, 0.75, 0.75, 0.6)
			else:
				continue
		var fw := -t.global_transform.basis.z
		var d := Vector2(fw.x, fw.z).normalized()
		var s := 7.0 if t != pl else 9.0
		if t == pl:
			col = Color(1, 1, 1)
		var tri := PackedVector2Array([p + d * s, p + d.orthogonal() * s * 0.6 - d * s * 0.6, p - d.orthogonal() * s * 0.6 - d * s * 0.6])
		draw_colored_polygon(tri, col)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0, 0, 0, 0.7), 1.0)


func _draw_scoreboard(vp: Vector2) -> void:
	var w := 900.0
	var o := Vector2(vp.x * 0.5 - w * 0.5, 140)
	draw_rect(Rect2(o, Vector2(w, 360)), Color(0, 0, 0, 0.75))
	_text(o + Vector2(0, 30), "Eredmények", 22, GOLD, HORIZONTAL_ALIGNMENT_CENTER, w)
	for team in 2:
		var x := o.x + 20 + team * (w * 0.5)
		var y := o.y + 70
		_text(Vector2(x, y), "Szövetségesek" if team == battle.my_team else "Ellenség", 18, GREEN if team == battle.my_team else RED)
		y += 26
		for t: Tank in battle.tanks:
			if t.team != team:
				continue
			var c := Color(1, 1, 1) if t.alive else Color(0.5, 0.5, 0.5)
			_text(Vector2(x, y), t.display_name, 15, c)
			_text(Vector2(x + 120, y), t.spec.name, 15, c)
			_text(Vector2(x + 230, y), "%d sebzés" % int(t.damage_dealt), 15, c)
			_text(Vector2(x + 340, y), "%d kilövés" % t.kills, 15, c)
			y += 24


# ============================================================================ panels
func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 48)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	return b


func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.07, 0.92)
	sb.border_color = GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(28)
	return sb


func _build_pause() -> void:
	pause_panel = PanelContainer.new()
	pause_panel.add_theme_stylebox_override("panel", _panel_style())
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	pause_panel.add_child(v)
	var l := Label.new()
	l.text = "SZÜNET"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", GOLD)
	v.add_child(l)
	v.add_child(_btn("Folytatás", toggle_pause))
	v.add_child(_btn("Kilépés a szobából" if Net.online else "Vissza a garázsba", _to_garage))
	add_child(pause_panel)
	pause_panel.position = get_viewport_rect().size * 0.5 - Vector2(190, 120)


func pause_visible() -> bool:
	return pause_panel.visible


func toggle_pause() -> void:
	pause_panel.visible = not pause_panel.visible
	if not Net.online:
		get_tree().paused = pause_panel.visible
	pause_panel.position = get_viewport_rect().size * 0.5 - pause_panel.size * 0.5
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if pause_panel.visible else Input.MOUSE_MODE_CAPTURED


func _to_garage() -> void:
	get_tree().paused = false
	if Net.online:
		Net.leave()
		Net.status = ""
	Game.goto_garage()


func show_end(res: String, reason: String) -> void:
	end_panel = PanelContainer.new()
	end_panel.add_theme_stylebox_override("panel", _panel_style())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	end_panel.add_child(v)
	var title := Label.new()
	title.text = {"win": "GYŐZELEM!", "lose": "VERESÉG", "draw": "DÖNTETLEN"}[res]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", {"win": Color(0.5, 1, 0.45), "lose": Color(1, 0.4, 0.35), "draw": GOLD}[res])
	v.add_child(title)
	var rl := Label.new()
	rl.text = reason
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rl.add_theme_font_size_override("font_size", 20)
	v.add_child(rl)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 26)
	v.add_child(grid)
	for h in ["Játékos", "Harckocsi", "Sebzés", "Kilövés", "Állapot"]:
		var hl := Label.new()
		hl.text = h
		hl.add_theme_color_override("font_color", GOLD)
		grid.add_child(hl)
	var sorted: Array = battle.tanks.duplicate()
	var mt: int = battle.my_team
	sorted.sort_custom(func(a, b): return (a.team == mt and b.team != mt) or (a.team == b.team and a.damage_dealt > b.damage_dealt))
	for t: Tank in sorted:
		var col := GREEN if t.team == battle.my_team else RED
		if t == battle.player:
			col = Color(1, 0.9, 0.5)
		for s in [t.display_name, t.spec.name, str(int(t.damage_dealt)), str(t.kills), "él" if t.alive else "kilőve"]:
			var cl := Label.new()
			cl.text = s
			cl.add_theme_color_override("font_color", col)
			grid.add_child(cl)
	var pl: Tank = battle.player
	var acc := 0.0 if pl.shots == 0 else 100.0 * pl.hits / pl.shots
	var sl := Label.new()
	sl.text = "Lövések: %d   Átütések: %d (%d%%)   Okozott sebzés: %d" % [pl.shots, pl.hits, int(acc), int(pl.damage_dealt)]
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sl)
	var reward: Dictionary = Game.last_reward
	if not reward.is_empty():
		var xp_lbl := Label.new()
		xp_lbl.text = "+%d harckocsi-XP   •   +%d szabad XP" % [int(reward.tank_xp), int(reward.free_xp)]
		xp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		xp_lbl.add_theme_color_override("font_color", GOLD)
		v.add_child(xp_lbl)
		var silver_lbl := Label.new()
		silver_lbl.text = "Ezüst: +%d bevétel  -  %d javítás  -  %d lőszer  =  %+d" % [
			int(reward.gross_silver), int(reward.repair), int(reward.ammo), int(reward.net_silver)]
		silver_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		silver_lbl.add_theme_color_override("font_color",
			Color(0.55, 0.95, 0.55) if int(reward.net_silver) >= 0 else RED)
		v.add_child(silver_lbl)
	var b := _btn("Vissza a lobbiba", func(): Game.goto_lobby()) if Net.online else _btn("Vissza a garázsba", _to_garage)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)
	add_child(end_panel)
	await get_tree().process_frame
	end_panel.position = get_viewport_rect().size * 0.5 - end_panel.size * 0.5
