extends Node3D
## Garage / main menu: tank on a turntable, tank selection, stats, battle settings, BATTLE button.

const GOLD := Color(0.84, 0.75, 0.51)

var turntable: Node3D
var tank: Tank
var cam: Camera3D
var cam_yaw := 0.6
var spin := true
var stats_box: VBoxContainer
var desc: Label
var name_lbl: Label
var tank_buttons := {}


func _ready() -> void:
	add_to_group("fx_host")
	_build_scene()
	_build_ui()
	_show_tank(Game.selected_tank)


func _build_scene() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.52, 0.48)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.11, 0.1)
	env.fog_density = 0.02
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# hangar floor and walls
	var floor_m := StandardMaterial3D.new()
	floor_m.albedo_color = Color(0.22, 0.21, 0.2)
	floor_m.roughness = 0.55
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	fl.mesh = pm
	fl.material_override = floor_m
	add_child(fl)
	var wall_m := StandardMaterial3D.new()
	wall_m.albedo_color = Color(0.16, 0.16, 0.15)
	wall_m.roughness = 0.9
	for i in 3:
		var w := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(40, 14, 0.5)
		w.mesh = bm
		w.material_override = wall_m
		add_child(w)
		w.position = [Vector3(0, 7, -14), Vector3(-17, 7, 0), Vector3(17, 7, 0)][i]
		if i > 0:
			w.rotation.y = PI / 2
	# steel beams
	var beam_m := StandardMaterial3D.new()
	beam_m.albedo_color = Color(0.1, 0.1, 0.1)
	for x in range(-15, 16, 6):
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 14, 0.5)
		b.mesh = bm
		b.material_override = beam_m
		add_child(b)
		b.position = Vector3(x, 7, -13.6)
	# turntable
	turntable = Node3D.new()
	add_child(turntable)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 5.4
	cm.bottom_radius = 5.6
	cm.height = 0.25
	cm.radial_segments = 64
	disc.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.3, 0.29, 0.27)
	dm.metallic = 0.6
	dm.roughness = 0.4
	disc.material_override = dm
	disc.position.y = 0.12
	turntable.add_child(disc)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 5.45
	tm.outer_radius = 5.6
	tm.rings = 96
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = GOLD
	rm.emission_enabled = true
	rm.emission = GOLD * 0.6
	ring.material_override = rm
	ring.position.y = 0.25
	ring.scale = Vector3(1, 0.3, 1)
	turntable.add_child(ring)
	# lights
	var key := SpotLight3D.new()
	key.position = Vector3(6, 9, 7)
	key.look_at_from_position(key.position, Vector3(0, 1, 0))
	key.light_energy = 28.0
	key.spot_range = 30
	key.spot_angle = 35
	key.shadow_enabled = true
	if OS.has_feature("web"):
		key.shadow_bias = 0.12
		key.shadow_normal_bias = 3.0
	key.light_color = Color(1.0, 0.92, 0.8)
	add_child(key)
	var fill := SpotLight3D.new()
	fill.position = Vector3(-8, 6, 4)
	fill.look_at_from_position(fill.position, Vector3(0, 1, 0))
	fill.light_energy = 12.0
	fill.spot_range = 30
	fill.spot_angle = 45
	fill.light_color = Color(0.75, 0.82, 1.0)
	add_child(fill)
	var rim := SpotLight3D.new()
	rim.position = Vector3(0, 7, -9)
	rim.look_at_from_position(rim.position, Vector3(0, 1.5, 0))
	rim.light_energy = 22.0
	rim.spot_range = 25
	rim.spot_angle = 40
	add_child(rim)
	for x: int in [-9, 0, 9]:
		var l := OmniLight3D.new()
		l.position = Vector3(x, 12, -6)
		l.light_energy = 1.2
		l.omni_range = 14
		l.light_color = Color(1, 0.85, 0.6)
		add_child(l)
	cam = Camera3D.new()
	cam.fov = 42
	add_child(cam)
	cam.current = true


func _process(dt: float) -> void:
	if spin:
		turntable.rotation.y += dt * 0.22
	var target := Vector3(0.3, 1.25, 0)
	var r := 15.5
	cam.position = target + Vector3(sin(cam_yaw) * r, 4.2, cos(cam_yaw) * r)
	cam.look_at(target)
	cam.h_offset = -1.7


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		turntable.rotation.y += event.relative.x * 0.008
		spin = false


func _show_tank(id: String) -> void:
	Game.selected_tank = id
	Game.save_settings()
	if tank:
		tank.queue_free()
	tank = Tank.new()
	turntable.add_child(tank)
	tank.setup(id, 0, "garázs", null)
	tank.set_physics_process(false)
	tank.position = Vector3(0, 0.25, 0)
	for d in tank.dust_fx:
		d.emitting = false
	for e in tank.exhaust_fx:
		e.amount_ratio = 0.35
	tank.turret.basis = Basis(Vector3.UP, 0.25)
	tank.mantlet.basis = Basis(Vector3(0, 0, 1), deg_to_rad(4))
	for k in tank_buttons:
		tank_buttons[k].button_pressed = k == id
	_fill_stats(id)


# ============================================================================ UI
func _style(bg: Color, border: Color, radius := 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(14)
	return sb


func _label(text: String, size: int, col := Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	# title
	var title := _label("ACÉLVIHAR", 46, GOLD)
	title.position = Vector2(34, 18)
	root.add_child(title)
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	var subtitle := "Kurszki sztyepp, 1943 - harckocsicsata botok ellen"
	if version != "":
		subtitle += "   •   v" + version
	var sub := _label(subtitle, 16, Color(0.8, 0.8, 0.8))
	sub.position = Vector2(38, 80)
	root.add_child(sub)
	# BATTLE button
	var battle_btn := Button.new()
	battle_btn.text = "CSATA!"
	battle_btn.add_theme_font_size_override("font_size", 34)
	battle_btn.add_theme_stylebox_override("normal", _style(Color(0.55, 0.12, 0.06), GOLD, 6))
	battle_btn.add_theme_stylebox_override("hover", _style(Color(0.75, 0.18, 0.08), GOLD, 6))
	battle_btn.add_theme_stylebox_override("pressed", _style(Color(0.4, 0.08, 0.04), GOLD, 6))
	battle_btn.add_theme_color_override("font_color", Color(1, 0.92, 0.7))
	battle_btn.custom_minimum_size = Vector2(300, 70)
	battle_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	battle_btn.position = Vector2(-150, 18)
	battle_btn.pressed.connect(_start_battle)
	root.add_child(battle_btn)
	# tank selection cards (bottom)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 18)
	cards.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	cards.position = Vector2(-150, -150)
	root.add_child(cards)
	for id in ["tiger", "t34"]:
		var sp: Dictionary = Game.spec(id)
		var b := Button.new()
		b.toggle_mode = true
		b.text = "%s\n%s - %s" % [sp.name, sp.nation, sp.role]
		b.custom_minimum_size = Vector2(320, 110)
		b.add_theme_font_size_override("font_size", 20)
		b.add_theme_stylebox_override("normal", _style(Color(0.1, 0.1, 0.09, 0.9), Color(0.4, 0.4, 0.35)))
		b.add_theme_stylebox_override("hover", _style(Color(0.16, 0.15, 0.12, 0.95), GOLD))
		b.add_theme_stylebox_override("pressed", _style(Color(0.24, 0.2, 0.12, 0.95), GOLD))
		b.pressed.connect(_show_tank.bind(id))
		cards.add_child(b)
		tank_buttons[id] = b
	# stats panel (right)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.06, 0.06, 0.05, 0.82), Color(GOLD, 0.5)))
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-420, 120)
	panel.custom_minimum_size = Vector2(390, 0)
	root.add_child(panel)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	panel.add_child(pv)
	name_lbl = _label("", 28, GOLD)
	pv.add_child(name_lbl)
	stats_box = VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 4)
	pv.add_child(stats_box)
	desc = _label("", 15, Color(0.85, 0.85, 0.8))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(360, 0)
	pv.add_child(desc)
	# settings (left)
	var sp2 := PanelContainer.new()
	sp2.add_theme_stylebox_override("panel", _style(Color(0.06, 0.06, 0.05, 0.82), Color(GOLD, 0.5)))
	left_col = VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 12)
	left_col.position = Vector2(34, 118)
	root.add_child(left_col)
	left_col.add_child(sp2)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	sp2.add_child(sv)
	sv.add_child(_label("Csata beállításai", 20, GOLD))
	sv.add_child(_label("Csapatméret", 15))
	var ts := OptionButton.new()
	for n in [3, 5, 7]:
		ts.add_item("%d vs %d" % [n, n], n)
	ts.select([3, 5, 7].find(Game.team_size))
	ts.item_selected.connect(func(i): Game.team_size = [3, 5, 7][i])
	sv.add_child(ts)
	sv.add_child(_label("Botok nehézsége", 15))
	var df := OptionButton.new()
	for s in ["Könnyű", "Normál", "Nehéz"]:
		df.add_item(s)
	df.select(Game.difficulty)
	df.item_selected.connect(func(i): Game.difficulty = i)
	sv.add_child(df)
	sv.add_child(_label("Egér érzékenység", 15))
	var ms := HSlider.new()
	ms.min_value = 0.3
	ms.max_value = 2.5
	ms.step = 0.05
	ms.value = Game.mouse_sensitivity
	ms.custom_minimum_size = Vector2(220, 20)
	ms.value_changed.connect(func(v): Game.mouse_sensitivity = v)
	sv.add_child(ms)
	sv.add_child(_label("Grafika", 15))
	var gq := OptionButton.new()
	for s in ["Alacsony (leggyorsabb)", "Közepes", "Magas"]:
		gq.add_item(s)
	gq.select(Game.quality_level())
	gq.item_selected.connect(func(i):
		Game.quality = i
		Game.save_settings())
	sv.add_child(gq)
	if not Game.last_result.is_empty():
		var lr: String = {"win": "Győzelem", "lose": "Vereség", "draw": "Döntetlen"}.get(Game.last_result.result, "")
		sv.add_child(_label("Előző csata: " + lr, 15, Color(0.9, 0.85, 0.6)))
	var help := _label("Irányítás: WASD mozgás, egér célzás, bal klikk lövés,\njobb klikk torony rögzítése, Shift/görgő mesterlövész-nézet,\nTab eredmények, Esc menü.   Forgasd a tankot bal egérgombbal.", 13, Color(0.7, 0.7, 0.68))
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(34, -70)
	root.add_child(help)
	var quit := Button.new()
	quit.text = "Kilépés"
	quit.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	quit.position = Vector2(-130, -60)
	quit.custom_minimum_size = Vector2(100, 36)
	quit.pressed.connect(func(): get_tree().quit())
	root.add_child(quit)
	if OS.has_feature("web"):
		quit.visible = false
	_build_mp(root)


var mp_status: Label
var left_col: VBoxContainer
var name_edit: LineEdit


func _build_mp(root: Control) -> void:
	var web := OS.has_feature("web")
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(Color(0.06, 0.06, 0.05, 0.88), GOLD if web else Color(GOLD, 0.5)))
	p.custom_minimum_size = Vector2(300, 0)
	left_col.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(_label("Többjátékos mód" if not web else "Csatlakozás a barátaidhoz", 20, GOLD))
	v.add_child(_label("A neved", 15))
	name_edit = LineEdit.new()
	name_edit.max_length = 16
	if Game.player_name == "":
		Game.player_name = "Tankos%d" % (randi() % 900 + 100)
	name_edit.text = Game.player_name
	name_edit.text_changed.connect(func(t):
		Game.player_name = t
		Game.save_settings())
	v.add_child(name_edit)
	if web:
		var jb := Button.new()
		jb.text = "BELÉPÉS A SZOBÁBA"
		jb.custom_minimum_size = Vector2(0, 54)
		jb.add_theme_font_size_override("font_size", 22)
		jb.add_theme_stylebox_override("normal", _style(Color(0.55, 0.12, 0.06), GOLD, 6))
		jb.add_theme_stylebox_override("hover", _style(Color(0.75, 0.18, 0.08), GOLD, 6))
		jb.pressed.connect(func(): _mp_join(Net.page_ws_url()))
		v.add_child(jb)
		v.add_child(_label("A tankot a lobbiban is választhatod.", 13, Color(0.7, 0.7, 0.68)))
	else:
		var hb := Button.new()
		hb.text = "Szoba létrehozása (host + meghívó link)"
		hb.custom_minimum_size = Vector2(0, 44)
		hb.pressed.connect(_mp_host)
		v.add_child(hb)
		v.add_child(_label("Csatlakozás meghívó linkkel:", 15))
		var row := HBoxContainer.new()
		v.add_child(row)
		var url := LineEdit.new()
		url.placeholder_text = "https://....ngrok-free.app"
		url.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(url)
		var jb2 := Button.new()
		jb2.text = "Csatlakozás"
		jb2.pressed.connect(func(): _mp_join(url.text))
		row.add_child(jb2)
	mp_status = _label(Net.status, 14, Color(1.0, 0.8, 0.5))
	mp_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mp_status.custom_minimum_size = Vector2(350, 0)
	v.add_child(mp_status)
	Net.status_changed.connect(func():
		if is_instance_valid(mp_status):
			mp_status.text = Net.status)


func _mp_host() -> void:
	var err := Net.host(_mp_name())
	if err != "":
		mp_status.text = err
		return
	Game.goto_lobby()


func _mp_join(url: String) -> void:
	var err := Net.join(url, _mp_name())
	if err != "":
		mp_status.text = err


func _mp_name() -> String:
	var n := name_edit.text.strip_edges()
	if n == "":
		n = "Játékos"
	Game.player_name = n
	return n


func _bar(label: String, value: String, frac: float, better_high := true) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := _label(label, 15, Color(0.85, 0.85, 0.85))
	l.custom_minimum_size = Vector2(150, 0)
	h.add_child(l)
	var bg := ColorRect.new()
	bg.color = Color(0.2, 0.2, 0.18)
	bg.custom_minimum_size = Vector2(130, 10)
	bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fg := ColorRect.new()
	fg.color = GOLD
	fg.size = Vector2(130 * clampf(frac, 0.04, 1.0), 10)
	bg.add_child(fg)
	h.add_child(bg)
	var v := _label("  " + value, 15)
	h.add_child(v)
	return h


func _fill_stats(id: String) -> void:
	var s: Dictionary = Game.spec(id)
	name_lbl.text = "%s  (%s)" % [s.name, s.nation]
	for c in stats_box.get_children():
		c.queue_free()
	var a: Dictionary = s.armor
	stats_box.add_child(_bar("Életerő", str(int(s.hp)), s.hp / 1600.0))
	stats_box.add_child(_bar("Sebzés", str(int(s.damage)), s.damage / 250.0))
	stats_box.add_child(_bar("Átütés", "%d mm" % int(s.pen), s.pen / 200.0))
	stats_box.add_child(_bar("Újratöltés", "%.1f s" % s.reload, 1.0 - (s.reload - 3.0) / 5.0))
	stats_box.add_child(_bar("Percenkénti sebzés", str(int(s.damage * 60.0 / s.reload)), s.damage * 60.0 / s.reload / 2600.0))
	stats_box.add_child(_bar("Sebesség", "%d km/h" % int(s.fwd_speed), s.fwd_speed / 60.0))
	stats_box.add_child(_bar("Fordulékonyság", "%d°/s" % int(s.hull_traverse), s.hull_traverse / 50.0))
	stats_box.add_child(_bar("Test páncél", "%d/%d/%d" % [a.hull.front, a.hull.side, a.hull.rear], a.hull.front / 120.0))
	stats_box.add_child(_bar("Torony páncél", "%d/%d/%d" % [a.turret.front, a.turret.side, a.turret.rear], a.turret.front / 120.0))
	stats_box.add_child(_bar("Látótáv", "%d m" % int(s.view_range), s.view_range / 420.0))
	desc.text = s.desc


func _start_battle() -> void:
	Sounds.play_ui(self, "click", -6.0)
	Game.goto_battle()
