extends Node3D
## Main garage: tank on a turntable, module selection, profile resources and the
## Garázs / Kutatás / Beállítások tabs, plus the single-player battle and multiplayer modals.

const SLOT_OPTIONS := [
	["gun", ["gun1", "gun2", "gun3"]],
	["turret", ["turretA", "turretB"]],
	["engine", ["engineA", "engineB"]],
	["tracks", ["tracksA", "tracksB"]],
]
const STAT_KEYS := ["hp", "damage", "pen", "reload", "dpm", "speed", "traverse", "hull_armor", "turret_armor", "view"]
const STAT_CAPTIONS := {
	"hp": "Életerő", "damage": "Sebzés", "pen": "Átütés", "reload": "Újratöltés",
	"dpm": "Percenkénti sebzés", "speed": "Sebesség", "traverse": "Fordulékonyság",
	"hull_armor": "Test páncél", "turret_armor": "Torony páncél", "view": "Látótáv",
}

var turntable: Node3D
var tank: Tank
var cam: Camera3D
var cam_yaw := 0.6
var spin := true

# UI
var ui_layer: CanvasLayer
var ui_root: Control
var tab_content: Control
var garage_tab: Control
var research_panel: ResearchPanel
var settings_panel: SettingsPanel
var _tab_buttons := {}
var _current_tab := "garage"
var _name_lbl: Label
var _sub_lbl: Label
var _silver_lbl: Label
var _xp_lbl: Label
var _stats_panel: PanelContainer
var _stats_vbox: VBoxContainer
var _bars := {}
var _module_box: VBoxContainer
var _preview_note: Label
var _preview_clear: Button
var _desc: Label
var _tank_row: HBoxContainer
var _tank_buttons := {}
var _battle_btn: Button
var _mp_btn: Button
var _gear_btn: Button
var _preview_loadout := {}
var _preview_slot := ""
var _preview_module := ""

# modals
var _mp_modal: Control
var _mp_name_edit: LineEdit
var _mp_status: Label
var _battle_modal: Control
var _quit_btn: Button
var _rooms_panel: RoomsPanel
var _account_lbl: Label
var _toast: Label
var _toast_t := 0.0


func _ready() -> void:
	add_to_group("fx_host")
	_build_scene()
	_build_ui()
	if not Game.owns_tank(Game.selected_tank):
		Game.selected_tank = Game._first_owned_tank()
	_show_tank(Game.selected_tank)
	var initial_tab := "garage"
	var research_tank := ""
	for a in Game.dbg_args:
		if a.begins_with("--tab="):
			initial_tab = a.substr(6)
		elif a.begins_with("--research-tank="):
			research_tank = a.substr(16)
	_switch_tab(initial_tab)
	if initial_tab == "research" and research_tank != "":
		research_panel.focus_tank(research_tank)
	Game.profile_synced.connect(_on_profile_synced)
	Api.sync_failed.connect(_show_toast)
	if Api.enabled and Game.remote_profile:
		if Game.pending_room != "":
			var rid := Game.pending_room
			Game.pending_room = ""
			_rooms_panel.open()
			_rooms_panel.join_room(rid)
		elif Game.reopen_rooms:
			_rooms_panel.open()
			if Net.status != "":
				_show_toast(Net.status)
	Game.reopen_rooms = false


# ============================================================================ 3D scene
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
	rm.albedo_color = UIStyle.GOLD
	rm.emission_enabled = true
	rm.emission = UIStyle.GOLD * 0.6
	ring.material_override = rm
	ring.position.y = 0.25
	ring.scale = Vector3(1, 0.3, 1)
	turntable.add_child(ring)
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
	if _toast_t > 0.0:
		_toast_t -= dt
		if _toast_t <= 0.0:
			_toast.visible = false
	if spin and turntable.visible:
		turntable.rotation.y += dt * 0.22
	var target := Vector3(0.3, 1.25, 0)
	var r := 15.5
	cam.position = target + Vector3(sin(cam_yaw) * r, 4.2, cos(cam_yaw) * r)
	cam.look_at(target)
	cam.h_offset = -1.7


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if _rooms_panel and _rooms_panel.visible:
			_rooms_panel.visible = false
			get_viewport().set_input_as_handled()
		elif _mp_modal and _mp_modal.visible:
			_mp_modal.visible = false
			get_viewport().set_input_as_handled()
		elif _battle_modal and _battle_modal.visible:
			_battle_modal.visible = false
			get_viewport().set_input_as_handled()
		elif _current_tab != "garage":
			_switch_tab("garage")
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			and _current_tab == "garage" and not _mp_modal.visible and not _battle_modal.visible \
			and not _rooms_panel.visible:
		turntable.rotation.y += event.relative.x * 0.008
		spin = false


# ============================================================================ UI construction
func _anchor(c: Control, l: float, t: float, r: float, b: float, ol: float, ot: float, orr: float, ob: float) -> void:
	c.anchor_left = l
	c.anchor_top = t
	c.anchor_right = r
	c.anchor_bottom = b
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = orr
	c.offset_bottom = ob


func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(ui_root)

	# ---- top bar
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", UIStyle.style_box(Color(0.045, 0.045, 0.04, 0.95), 0, false))
	_anchor(top, 0, 0, 1, 0, 0, 0, 0, 64)
	ui_root.add_child(top)
	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 18)
	top.add_child(top_h)
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	top_h.add_child(title_box)
	var title := UIStyle.label("ACÉLVIHAR", 28, UIStyle.GOLD)
	title_box.add_child(title)
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	var subtitle := "Kurszki sztyepp, 1943"
	if version != "":
		subtitle += "  •  v" + version
	title_box.add_child(UIStyle.label(subtitle, 12, UIStyle.MUTED))

	for tab in [["garage", "Garázs"], ["research", "Kutatás"], ["settings", "Beállítások"]]:
		var tb := UIStyle.button(str(tab[1]))
		tb.toggle_mode = true
		tb.custom_minimum_size = Vector2(122, 38)
		tb.add_theme_font_size_override("font_size", 18)
		tb.pressed.connect(func(): _switch_tab(str(tab[0])))
		top_h.add_child(tb)
		_tab_buttons[str(tab[0])] = tb
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_h.add_child(spacer)
	_silver_lbl = UIStyle.label("", 16, UIStyle.GOLD)
	top_h.add_child(_silver_lbl)
	_xp_lbl = UIStyle.label("", 16, Color(0.75, 0.85, 1.0))
	top_h.add_child(_xp_lbl)
	if Api.enabled and Game.remote_profile:
		_account_lbl = UIStyle.label("PROFIL  " + Api.account_name, 16, UIStyle.TEXT)
		_account_lbl.tooltip_text = "A profilod a szerveren tárolódik."
		top_h.add_child(_account_lbl)
		var logout := UIStyle.button("Kijelentkezés")
		logout.custom_minimum_size = Vector2(120, 34)
		logout.add_theme_font_size_override("font_size", 13)
		logout.pressed.connect(func():
			await Api.logout()
			Game.goto_profile())
		top_h.add_child(logout)
	_quit_btn = UIStyle.button("Kilépés")
	_quit_btn.custom_minimum_size = Vector2(86, 34)
	_quit_btn.add_theme_font_size_override("font_size", 13)
	_quit_btn.pressed.connect(func(): get_tree().quit())
	if OS.has_feature("web"):
		_quit_btn.visible = false
	top_h.add_child(_quit_btn)

	# ---- content below the top bar
	tab_content = Control.new()
	_anchor(tab_content, 0, 0, 1, 1, 0, 64, 0, 0)
	tab_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(tab_content)

	garage_tab = Control.new()
	garage_tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	garage_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_content.add_child(garage_tab)

	# stats panel on the right
	_stats_panel = UIStyle.panel(UIStyle.BG)
	_anchor(_stats_panel, 1, 0, 1, 1, -424, 14, -16, -178)
	garage_tab.add_child(_stats_panel)
	var stats_scroll := ScrollContainer.new()
	stats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_stats_panel.add_child(stats_scroll)
	var stats_margin := MarginContainer.new()
	stats_margin.add_theme_constant_override("margin_left", 4)
	stats_margin.add_theme_constant_override("margin_right", 4)
	stats_margin.add_theme_constant_override("margin_top", 2)
	stats_margin.add_theme_constant_override("margin_bottom", 2)
	stats_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_scroll.add_child(stats_margin)
	_stats_vbox = VBoxContainer.new()
	_stats_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_vbox.add_theme_constant_override("separation", 4)
	stats_margin.add_child(_stats_vbox)
	_name_lbl = UIStyle.label("", 26, UIStyle.GOLD)
	_stats_vbox.add_child(_name_lbl)
	_sub_lbl = UIStyle.label("", 13, UIStyle.MUTED)
	_stats_vbox.add_child(_sub_lbl)
	var sep := UIStyle.separator()
	_stats_vbox.add_child(sep)
	for key in STAT_KEYS:
		var bar := StatBar.new()
		_stats_vbox.add_child(bar)
		_bars[key] = bar
	_stats_vbox.add_child(UIStyle.separator())
	_stats_vbox.add_child(UIStyle.label("Modulok", 18, UIStyle.TEXT))
	_module_box = VBoxContainer.new()
	_module_box.add_theme_constant_override("separation", 4)
	_stats_vbox.add_child(_module_box)
	_preview_note = UIStyle.label("", 13, UIStyle.GOLD)
	_preview_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_vbox.add_child(_preview_note)
	_preview_clear = UIStyle.button("Előnézet törlése")
	_preview_clear.custom_minimum_size = Vector2(0, 30)
	_preview_clear.add_theme_font_size_override("font_size", 13)
	_preview_clear.pressed.connect(func():
		_preview_loadout = {}
		_preview_slot = ""
		_preview_module = ""
		_refresh_modules()
		_refresh_stats())
	_stats_vbox.add_child(_preview_clear)
	_desc = UIStyle.label("", 13, UIStyle.TEXT)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size = Vector2(0, 0)
	_stats_vbox.add_child(_desc)

	# bottom strip: tank row + battle buttons
	var bottom := UIStyle.panel(UIStyle.BG)
	_anchor(bottom, 0, 1, 1, 1, 0, -172, 0, -10)
	garage_tab.add_child(bottom)
	var bottom_v := VBoxContainer.new()
	bottom_v.add_theme_constant_override("separation", 8)
	bottom.add_child(bottom_v)
	_tank_row = HBoxContainer.new()
	_tank_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tank_row.add_theme_constant_override("separation", 5)
	bottom_v.add_child(_tank_row)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 10)
	bottom_v.add_child(buttons)
	_battle_btn = UIStyle.button("CSATA!", true)
	_battle_btn.custom_minimum_size = Vector2(330, 58)
	_battle_btn.add_theme_font_size_override("font_size", 28)
	_battle_btn.add_theme_color_override("font_color", UIStyle.GOLD)
	_battle_btn.pressed.connect(_start_battle)
	buttons.add_child(_battle_btn)
	if Api.enabled and Game.remote_profile:
		_mp_btn = UIStyle.button("SZOBÁK", true)
		_mp_btn.tooltip_text = "Szobák a barátokkal: létrehozás és csatlakozás"
		_mp_btn.custom_minimum_size = Vector2(190, 50)
		_mp_btn.add_theme_font_size_override("font_size", 22)
		_mp_btn.pressed.connect(func(): _rooms_panel.open())
	else:
		_mp_btn = UIStyle.button("Szoba / barátok")
		_mp_btn.custom_minimum_size = Vector2(190, 46)
		_mp_btn.pressed.connect(_open_mp)
	_mp_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buttons.add_child(_mp_btn)
	_gear_btn = UIStyle.button("Beáll.")
	_gear_btn.tooltip_text = "Csata beállításai (csapatméret, botok nehézsége)"
	_gear_btn.custom_minimum_size = Vector2(82, 46)
	_gear_btn.add_theme_font_size_override("font_size", 14)
	_gear_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gear_btn.pressed.connect(_open_battle_settings)
	buttons.add_child(_gear_btn)

	# ---- research + settings tabs
	research_panel = ResearchPanel.new()
	tab_content.add_child(research_panel)
	_anchor(research_panel, 0, 0, 1, 1, 0, 0, 0, 0)
	research_panel.visible = false
	research_panel.profile_changed.connect(_on_profile_changed)
	research_panel.edit_tank.connect(_on_edit_tank)
	settings_panel = SettingsPanel.new()
	tab_content.add_child(settings_panel)
	_anchor(settings_panel, 0, 0, 1, 1, 0, 0, 0, 0)
	settings_panel.visible = false

	_build_mp_modal()
	_build_battle_modal()
	_rooms_panel = RoomsPanel.new()
	_rooms_panel.visible = false
	ui_root.add_child(_rooms_panel)
	_toast = UIStyle.label("", 15, Color(1.0, 0.8, 0.5))
	_toast.add_theme_stylebox_override("normal", UIStyle.style_box(UIStyle.BG_SOLID, 6, true))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_anchor(_toast, 0.5, 0, 0.5, 0, -320, 74, 320, 110)
	_toast.visible = false
	ui_root.add_child(_toast)
	_refresh_resources()


func _build_mp_modal() -> void:
	_mp_modal = Control.new()
	_mp_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mp_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_mp_modal.visible = false
	ui_root.add_child(_mp_modal)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mp_modal.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mp_modal.add_child(center)
	var panel := UIStyle.panel(UIStyle.BG_SOLID)
	panel.custom_minimum_size = Vector2(470, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UIStyle.label("Többjátékos", 26, UIStyle.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := UIStyle.button("X")
	close.custom_minimum_size = Vector2(38, 34)
	close.pressed.connect(func(): _mp_modal.visible = false)
	head.add_child(close)
	v.add_child(UIStyle.label("A neved", 14, UIStyle.MUTED))
	_mp_name_edit = LineEdit.new()
	_mp_name_edit.max_length = 16
	_mp_name_edit.placeholder_text = "Tankos123"
	if Game.player_name == "":
		Game.player_name = "Tankos%d" % (randi() % 900 + 100)
		Game.save_settings()
	_mp_name_edit.text = Game.player_name
	_mp_name_edit.text_changed.connect(func(t):
		Game.player_name = t.strip_edges()
		Game.save_settings())
	v.add_child(_mp_name_edit)
	if OS.has_feature("web"):
		var jb := UIStyle.button("BELÉPÉS A SZOBÁBA", true)
		jb.custom_minimum_size = Vector2(0, 50)
		jb.add_theme_font_size_override("font_size", 20)
		jb.pressed.connect(func(): _mp_join(Net.page_ws_url()))
		v.add_child(jb)
		v.add_child(UIStyle.label("A tankot a lobbiban is választhatod.", 13, UIStyle.MUTED))
	else:
		var hb := UIStyle.button("Szoba létrehozása (host + meghívó link)", true)
		hb.custom_minimum_size = Vector2(0, 44)
		hb.pressed.connect(_mp_host)
		v.add_child(hb)
		v.add_child(UIStyle.label("Csatlakozás meghívó linkkel:", 14, UIStyle.MUTED))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		v.add_child(row)
		var url := LineEdit.new()
		url.placeholder_text = "https://....ngrok-free.app"
		url.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(url)
		var jb2 := UIStyle.button("Csatlakozás")
		jb2.pressed.connect(func(): _mp_join(url.text))
		row.add_child(jb2)
	_mp_status = UIStyle.label(Net.status, 13, Color(1.0, 0.8, 0.5))
	_mp_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_mp_status)
	Net.status_changed.connect(func():
		if is_instance_valid(_mp_status):
			_mp_status.text = Net.status)


func _build_battle_modal() -> void:
	_battle_modal = Control.new()
	_battle_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_battle_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_battle_modal.visible = false
	ui_root.add_child(_battle_modal)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_battle_modal.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_battle_modal.add_child(center)
	var panel := UIStyle.panel(UIStyle.BG_SOLID)
	panel.custom_minimum_size = Vector2(430, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UIStyle.label("Csata beállításai", 24, UIStyle.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := UIStyle.button("X")
	close.custom_minimum_size = Vector2(38, 34)
	close.pressed.connect(func(): _battle_modal.visible = false)
	head.add_child(close)
	v.add_child(UIStyle.label("Csapatméret (botokkal feltöltve)", 14, UIStyle.MUTED))
	var sizes: Array = [3, 5, 7]
	if not sizes.has(Game.team_size):
		sizes.append(Game.team_size)
		sizes.sort()
	var ts := UIStyle.option()
	for n in sizes:
		ts.add_item("%d vs %d" % [int(n), int(n)], int(n))
	ts.select(sizes.find(Game.team_size))
	ts.item_selected.connect(func(i): Game.team_size = int(sizes[i]))
	v.add_child(ts)
	v.add_child(UIStyle.label("Botok nehézsége", 14, UIStyle.MUTED))
	var df := UIStyle.option()
	for s in ["Könnyű", "Normál", "Nehéz"]:
		df.add_item(s)
	df.select(clampi(Game.difficulty, 0, 2))
	df.item_selected.connect(func(i): Game.difficulty = i)
	v.add_child(df)
	v.add_child(UIStyle.label("A csapatméret a többjátékos-lobbiban külön állítható.", 13, UIStyle.MUTED))


func _open_mp() -> void:
	_mp_name_edit.text = Game.player_name
	_mp_status.text = Net.status
	_mp_modal.visible = true


func _open_battle_settings() -> void:
	_battle_modal.visible = true


func _show_toast(msg: String) -> void:
	if _toast == null or msg == "":
		return
	_toast.text = msg
	_toast.visible = true
	_toast_t = 5.0


## The server answered a profile action (or a reward): show its authoritative state.
func _on_profile_synced() -> void:
	if not is_inside_tree():
		return
	_refresh_resources()
	_refresh_tank_row()
	var id := Game.selected_tank
	var shown := str(tank.spec.get("id", "")) if tank and is_instance_valid(tank) else ""
	if shown != id or (Game.MODULES.has(id) and tank.spec.get("loadout", {}) != Game.get_loadout(id)):
		_show_tank(id)
	else:
		_refresh_modules()
		_refresh_stats()
	if research_panel.visible:
		research_panel.refresh()


func _close_popups() -> void:
	if _rooms_panel:
		_rooms_panel.visible = false
	if _mp_modal:
		_mp_modal.visible = false
	if _battle_modal:
		_battle_modal.visible = false


func _switch_tab(tab_id: String) -> void:
	_current_tab = tab_id
	for key in _tab_buttons:
		(_tab_buttons[key] as Button).button_pressed = key == tab_id
	garage_tab.visible = tab_id == "garage"
	research_panel.visible = tab_id == "research"
	settings_panel.visible = tab_id == "settings"
	turntable.visible = tab_id == "garage"
	_close_popups()
	if tab_id == "research":
		research_panel.refresh()
	elif tab_id == "garage":
		_refresh_resources()
		_refresh_tank_row()
		_refresh_modules()
		_refresh_stats()


# ============================================================================ profile & tank UI
func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _refresh_resources() -> void:
	if _silver_lbl == null:
		return
	_silver_lbl.text = "EZÜST  %s" % _fmt(int(Game.profile.get("silver", 0)))
	_xp_lbl.text = "SZABAD XP  %s" % _fmt(int(Game.profile.get("free_xp", 0)))
	_silver_lbl.tooltip_text = "Ezüst"
	_xp_lbl.tooltip_text = "Szabad XP – bármelyik kutatásra fordítható"


func _refresh_tank_row() -> void:
	if _tank_row == null:
		return
	for c in _tank_row.get_children():
		c.queue_free()
	_tank_buttons.clear()
	var groups := [
		["NÉMET", Game.TANK_TREE.get("de", []) + ["tiger"]],
		["SZOVJET", Game.TANK_TREE.get("su", []) + ["t34"]],
	]
	for gi in groups.size():
		var g: Array = groups[gi]
		var gl := UIStyle.label(str(g[0]), 11, UIStyle.MUTED)
		gl.custom_minimum_size = Vector2(58, 0)
		_tank_row.add_child(gl)
		for id in g[1]:
			var bid := str(id)
			var owned := Game.owns_tank(bid)
			var b := UIStyle.button("%s  %s" % [Game.tank_tier_label(bid), str(Game.TANK_BASE[bid].name)])
			b.toggle_mode = true
			b.button_pressed = bid == Game.selected_tank
			b.custom_minimum_size = Vector2(128, 36)
			b.add_theme_font_size_override("font_size", 13)
			if not owned:
				b.disabled = true
				b.text = "× " + b.text
				b.tooltip_text = "Kutassd ki és vedd meg a Kutatás fülön."
			else:
				b.tooltip_text = str(Game.TANK_BASE[bid].desc)
				b.pressed.connect(func(): _show_tank(bid))
			_tank_row.add_child(b)
			_tank_buttons[bid] = b


func _show_tank(id: String) -> void:
	if not Game.TANK_BASE.has(id) or not Game.owns_tank(id):
		return
	if not Game.set_selected_tank(id):
		return
	if tank and is_instance_valid(tank):
		tank.queue_free()
	tank = Tank.new()
	turntable.add_child(tank)
	tank.setup(id, 0, "garázs", null, true, Game.get_loadout(id))
	tank.set_physics_process(false)
	tank.position = Vector3(0, 0.25, 0)
	for d in tank.dust_fx:
		d.emitting = false
	for e in tank.exhaust_fx:
		e.amount_ratio = 0.35
	tank.turret.basis = Basis(Vector3.UP, 0.25)
	tank.mantlet.basis = Basis(Vector3(0, 0, 1), deg_to_rad(4))
	_preview_loadout = {}
	_preview_slot = ""
	_preview_module = ""
	_refresh_resources()
	_refresh_tank_row()
	_refresh_modules()
	_refresh_stats()


func _on_profile_changed() -> void:
	_refresh_resources()
	_refresh_tank_row()
	if tank and is_instance_valid(tank) and Game.owns_tank(Game.selected_tank):
		_refresh_stats()


func _on_edit_tank(tank_id: String) -> void:
	if not Game.owns_tank(tank_id):
		return
	_show_tank(tank_id)
	_switch_tab("garage")


# ============================================================================ module selectors & stats
func _refresh_modules() -> void:
	if _module_box == null:
		return
	for c in _module_box.get_children():
		c.queue_free()
	if tank == null or not is_instance_valid(tank):
		return
	var id := Game.selected_tank
	if not Game.MODULES.has(id):
		_module_box.add_child(UIStyle.label("Különleges tank – nincs modulja.", UIStyle.FONT_SMALL, UIStyle.MUTED))
		return
	var lo := Game.get_loadout(id)
	for def in SLOT_OPTIONS:
		var slot: String = def[0]
		var ids: Array = def[1]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl := UIStyle.label(str(Game.SLOT_LABELS[slot]), 14, UIStyle.MUTED)
		lbl.custom_minimum_size = Vector2(64, 0)
		row.add_child(lbl)
		var opt := UIStyle.option()
		opt.fit_to_longest_item = false
		opt.clip_text = true
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt.tooltip_text = "A zárral jelölt modul még nincs megvéve; válaszd ki a Kutatás fülön."
		var current_idx := 0
		for i in ids.size():
			var mid := str(ids[i])
			var mdef := Game.module_def(id, slot, mid)
			var owned := Game.module_is_base(mid) or Game.module_bought(id, mid)
			var researched := Game.module_researched(id, mid)
			var prefix := ""
			if str(lo.get(slot, "")) == mid:
				prefix = "> "
			elif not owned:
				prefix = "× "
			var suffix := ""
			if not owned:
				var cost := Game.module_cost(id, mid)
				if researched:
					suffix = "  –  %d ezüst" % int(cost.get("silver", 0))
				else:
					suffix = "  –  %d XP" % int(cost.get("xp", 0))
			opt.add_item(prefix + str(mdef.get("name", mid)) + suffix)
			if str(lo.get(slot, "")) == mid:
				current_idx = i
		opt.select(current_idx)
		opt.item_selected.connect(func(i): _on_module_selected(slot, str(ids[i])))
		row.add_child(opt)
		_module_box.add_child(row)


func _on_module_selected(slot: String, module_id: String) -> void:
	if tank == null or not is_instance_valid(tank):
		return
	var id := Game.selected_tank
	var current := Game.get_loadout(id)
	if str(current.get(slot, "")) == module_id:
		_preview_loadout = {}
		_preview_slot = ""
		_preview_module = ""
		_refresh_modules()
		_refresh_stats()
		return
	var owned := Game.module_is_base(module_id) or Game.module_bought(id, module_id)
	if owned:
		if Game.set_loadout_slot(id, slot, module_id):
			_show_tank(id)
		else:
			_refresh_modules()
			_refresh_stats()
	else:
		_preview_loadout = Game.preview_loadout_slot(id, current, slot, module_id)
		_preview_slot = slot
		_preview_module = module_id
		_refresh_stats()


func _stat_value(key: String, s: Dictionary) -> float:
	match key:
		"hp":
			return float(s.get("hp", 0.0))
		"damage":
			return float(s.get("damage", 0.0))
		"pen":
			return float(s.get("pen", 0.0))
		"reload":
			return float(s.get("reload", 1.0))
		"dpm":
			return float(s.get("damage", 0.0)) * 60.0 / maxf(float(s.get("reload", 1.0)), 0.01)
		"speed":
			return float(s.get("fwd_speed", 0.0))
		"traverse":
			return float(s.get("hull_traverse", 0.0))
		"hull_armor":
			return float(s.get("armor", {}).get("hull", {}).get("front", 0.0))
		"turret_armor":
			return float(s.get("armor", {}).get("turret", {}).get("front", 0.0))
		"view":
			return float(s.get("view_range", 0.0))
	return 0.0


func _stat_frac(key: String, s: Dictionary) -> float:
	match key:
		"hp":
			return clampf(float(s.get("hp", 0.0)) / 1600.0, 0.0, 1.0)
		"damage":
			return clampf(float(s.get("damage", 0.0)) / 250.0, 0.0, 1.0)
		"pen":
			return clampf(float(s.get("pen", 0.0)) / 200.0, 0.0, 1.0)
		"reload":
			return clampf(1.0 - (float(s.get("reload", 1.0)) - 2.0) / 6.0, 0.0, 1.0)
		"dpm":
			return clampf(_stat_value("dpm", s) / 2600.0, 0.0, 1.0)
		"speed":
			return clampf(float(s.get("fwd_speed", 0.0)) / 60.0, 0.0, 1.0)
		"traverse":
			return clampf(float(s.get("hull_traverse", 0.0)) / 50.0, 0.0, 1.0)
		"hull_armor":
			return clampf(_stat_value("hull_armor", s) / 120.0, 0.0, 1.0)
		"turret_armor":
			return clampf(_stat_value("turret_armor", s) / 120.0, 0.0, 1.0)
		"view":
			return clampf(float(s.get("view_range", 0.0)) / 420.0, 0.0, 1.0)
	return 0.0


func _stat_text(key: String, s: Dictionary) -> String:
	match key:
		"hp":
			return "%d" % int(s.get("hp", 0.0))
		"damage":
			return "%d" % int(s.get("damage", 0.0))
		"pen":
			return "%d mm" % int(s.get("pen", 0.0))
		"reload":
			return "%.1f s" % float(s.get("reload", 0.0))
		"dpm":
			return "%d" % int(_stat_value("dpm", s))
		"speed":
			return "%d km/h" % int(s.get("fwd_speed", 0.0))
		"traverse":
			return "%d°/s" % int(s.get("hull_traverse", 0.0))
		"hull_armor":
			var a: Dictionary = s.get("armor", {}).get("hull", {})
			return "%d/%d/%d" % [int(a.get("front", 0.0)), int(a.get("side", 0.0)), int(a.get("rear", 0.0))]
		"turret_armor":
			var t: Dictionary = s.get("armor", {}).get("turret", {})
			return "%d/%d/%d" % [int(t.get("front", 0.0)), int(t.get("side", 0.0)), int(t.get("rear", 0.0))]
		"view":
			return "%d m" % int(s.get("view_range", 0.0))
	return ""


func _stat_delta_text(key: String, delta: float) -> String:
	match key:
		"hp", "damage", "dpm", "speed", "traverse":
			return "%+d" % int(round(delta))
		"pen", "view", "hull_armor", "turret_armor":
			return "%+d mm" % int(round(delta))
		"reload":
			return "%+.1f s" % delta
	return "%+.1f" % delta


func _refresh_stats() -> void:
	if tank == null or not is_instance_valid(tank):
		return
	var id := Game.selected_tank
	if not Game.TANK_BASE.has(id):
		return
	var base: Dictionary = Game.TANK_BASE[id]
	var current := tank.spec
	var preview := current
	var previewing := not _preview_loadout.is_empty()
	if previewing:
		preview = Game.build_spec(id, _preview_loadout)
	_name_lbl.text = str(current.name)
	_sub_lbl.text = "%s  •  %s  •  %s" % [Game.tank_tier_label(id), str(current.get("role_label", "")), str(base.get("nation", ""))]
	for key in STAT_KEYS:
		var bar: StatBar = _bars.get(key)
		if bar == null:
			continue
		var cv := _stat_value(key, current)
		var pv := _stat_value(key, preview)
		var delta := pv - cv
		var changed := absf(delta) > 0.0001
		var better_high: bool = key != "reload"
		var improved: bool = (delta > 0.0) == better_high
		var delta_txt := _stat_delta_text(key, delta) if changed else ""
		bar.show_stat(str(STAT_CAPTIONS[key]), _stat_text(key, preview), _stat_frac(key, current),
			_stat_frac(key, preview) if changed else -1.0, improved, delta_txt)
	_desc.text = str(current.get("desc", ""))
	if previewing:
		var mdef := Game.module_def(id, _preview_slot, _preview_module)
		_preview_note.text = "Előnézet: %s – még nincs megvéve. Zöld szegmens = nyereség, piros = veszteség. A Kutatás fülön szerezhető meg." % str(mdef.get("name", _preview_module))
		_preview_note.visible = true
		_preview_clear.visible = true
	else:
		_preview_note.visible = false
		_preview_clear.visible = false


# ============================================================================ actions & multiplayer
func _mp_name() -> String:
	var n := _mp_name_edit.text.strip_edges()
	if n == "":
		n = "Játékos"
	Game.player_name = n
	return n


func _mp_host() -> void:
	var err := Net.host(_mp_name())
	if err != "":
		_mp_status.text = err
		return
	Game.goto_lobby()


func _mp_join(url: String) -> void:
	var err := Net.join(url, _mp_name())
	if err != "":
		_mp_status.text = err


func _start_battle() -> void:
	Sounds.play_ui(self, "click", -6.0)
	Game.goto_battle()
