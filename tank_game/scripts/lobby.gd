extends Node
## Multiplayer lobby: invite link (host), teams, tank choice, ready state, chat, battle settings, start.

const GOLD := Color(0.84, 0.75, 0.51)
const GREEN := Color(0.45, 0.95, 0.45)
const RED := Color(1.0, 0.4, 0.35)

var root: Control
var status_lbl: Label
var link_edit: LineEdit
var link_box: HBoxContainer
var team_lists := []
var tank_opt: OptionButton
var ready_btn: Button
var start_btn: Button
var size_opt: OptionButton
var diff_opt: OptionButton
var chat_log: RichTextLabel
var chat_edit: LineEdit
var info_lbl: Label
var host_box: VBoxContainer
var warm_lbl: Label
var warm_t := 0.0


func _process(dt: float) -> void:
	warm_t -= dt
	if warm_t > 0.0 or warm_lbl == null:
		return
	warm_t = 0.5
	var w: Node = Game.warmup
	if not is_instance_valid(w):
		warm_lbl.text = ""
	elif w.done:
		warm_lbl.text = "Csatatér betöltve - a csata azonnal indulhat."
	else:
		warm_lbl.text = "Csatatér és grafika előkészítése a háttérben... (első alkalommal kb. fél perc, a lobbi addig kicsit akadhat)"


func _ready() -> void:
	_build()
	Net.lobby_updated.connect(_refresh)
	Net.status_changed.connect(_refresh)
	_refresh()


func _style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(14)
	return sb


func _label(text: String, size: int, col := Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _panel(parent: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(Color(0.07, 0.07, 0.06, 0.92), Color(GOLD, 0.45)))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	return v


func _build() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.045, 0.045, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	root = MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right", "top", "bottom"]:
		root.add_theme_constant_override("margin_" + s, 28)
	layer.add_child(root)
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", 12)
	root.add_child(main)
	# header
	var head := HBoxContainer.new()
	main.add_child(head)
	head.add_child(_label("ACÉLVIHAR - LOBBI", 38, GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var leave := Button.new()
	leave.text = "Kilépés a szobából"
	leave.custom_minimum_size = Vector2(190, 40)
	leave.pressed.connect(_on_leave)
	head.add_child(leave)
	status_lbl = _label("", 16, Color(0.85, 0.85, 0.8))
	main.add_child(status_lbl)
	warm_lbl = _label("", 14, Color(0.7, 0.8, 0.6))
	main.add_child(warm_lbl)
	# invite link
	link_box = HBoxContainer.new()
	link_box.add_theme_constant_override("separation", 8)
	main.add_child(link_box)
	link_box.add_child(_label("Meghívó link:", 18, GOLD))
	link_edit = LineEdit.new()
	link_edit.editable = false
	link_edit.custom_minimum_size = Vector2(420, 38)
	link_edit.add_theme_font_size_override("font_size", 18)
	link_box.add_child(link_edit)
	var copy := Button.new()
	copy.text = "Link másolása"
	copy.custom_minimum_size = Vector2(150, 38)
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(link_edit.text)
		copy.text = "Kimásolva!")
	link_box.add_child(copy)
	var hint := _label("Küldd el a barátaidnak - böngészőben megnyitva egyből a lobbiba jutnak.", 14, Color(0.7, 0.7, 0.68))
	link_box.add_child(hint)
	# teams + side panel
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 14)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(mid)
	for team in 2:
		var v := _panel(mid)
		v.add_child(_label("A csapat (nyugati bázis)" if team == 0 else "B csapat (keleti bázis)", 22, GREEN if team == 0 else RED))
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 6)
		v.add_child(list)
		team_lists.append(list)
	var side := _panel(mid)
	side.custom_minimum_size = Vector2(300, 0)
	side.add_child(_label("Saját beállítások", 20, GOLD))
	side.add_child(_label("Harckocsi", 15))
	tank_opt = OptionButton.new()
	tank_opt.add_item("Tiger I (nehéz)")
	tank_opt.add_item("T-34-85 (közepes)")
	tank_opt.item_selected.connect(func(i):
		Game.selected_tank = ["tiger", "t34"][i]
		Game.save_settings()
		Net.request("tank", Game.selected_tank))
	side.add_child(tank_opt)
	var sw := Button.new()
	sw.text = "Csapatváltás"
	sw.pressed.connect(func():
		var me: Dictionary = Net.players.get(Net.my_id(), {})
		if not me.is_empty():
			Net.request("team", 1 - int(me.team)))
	side.add_child(sw)
	ready_btn = Button.new()
	ready_btn.toggle_mode = true
	ready_btn.text = "KÉSZ VAGYOK"
	ready_btn.custom_minimum_size = Vector2(0, 46)
	ready_btn.add_theme_font_size_override("font_size", 20)
	ready_btn.toggled.connect(func(on): Net.request("ready", on))
	side.add_child(ready_btn)
	host_box = VBoxContainer.new()
	host_box.add_theme_constant_override("separation", 8)
	side.add_child(host_box)
	host_box.add_child(_label("Szoba beállításai (host)", 20, GOLD))
	host_box.add_child(_label("Tankok csapatonként (botokkal feltöltve)", 15))
	size_opt = OptionButton.new()
	for n in [1, 2, 3, 4, 5, 6, 7]:
		size_opt.add_item("%d vs %d" % [n, n], n)
	size_opt.item_selected.connect(func(i): Net.set_setting("team_size", i + 1))
	host_box.add_child(size_opt)
	host_box.add_child(_label("Botok nehézsége", 15))
	diff_opt = OptionButton.new()
	for s in ["Könnyű", "Normál", "Nehéz"]:
		diff_opt.add_item(s)
	diff_opt.item_selected.connect(func(i): Net.set_setting("difficulty", i))
	host_box.add_child(diff_opt)
	start_btn = Button.new()
	start_btn.text = "CSATA INDÍTÁSA"
	start_btn.custom_minimum_size = Vector2(0, 58)
	start_btn.add_theme_font_size_override("font_size", 24)
	start_btn.add_theme_stylebox_override("normal", _style(Color(0.55, 0.12, 0.06), GOLD))
	start_btn.add_theme_stylebox_override("hover", _style(Color(0.75, 0.18, 0.08), GOLD))
	start_btn.add_theme_stylebox_override("disabled", _style(Color(0.2, 0.18, 0.17), Color(0.4, 0.4, 0.4)))
	start_btn.pressed.connect(func(): Net.owner_start())
	host_box.add_child(start_btn)
	info_lbl = _label("", 14, Color(0.75, 0.75, 0.72))
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(info_lbl)
	# chat
	var cv := _panel(main)
	cv.custom_minimum_size = Vector2(0, 190)
	cv.size_flags_vertical = Control.SIZE_SHRINK_END
	chat_log = RichTextLabel.new()
	chat_log.scroll_following = true
	chat_log.custom_minimum_size = Vector2(0, 120)
	chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(chat_log)
	var ch := HBoxContainer.new()
	cv.add_child(ch)
	chat_edit = LineEdit.new()
	chat_edit.placeholder_text = "Üzenet a szobának..."
	chat_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_edit.text_submitted.connect(func(t):
		Net.send_chat(t)
		chat_edit.text = "")
	ch.add_child(chat_edit)
	var send := Button.new()
	send.text = "Küldés"
	send.pressed.connect(func():
		Net.send_chat(chat_edit.text)
		chat_edit.text = "")
	ch.add_child(send)


func _refresh() -> void:
	if not is_inside_tree():
		return
	if not Net.online:
		status_lbl.text = Net.status
		return
	status_lbl.text = Net.status
	if Net.dedicated == false and Net.owner_id == 0 and not Net.is_host:
		status_lbl.text = "A host még nem lépett be a szobába - várj rá egy kicsit."
	if Net.in_battle and not Net.is_owner():
		status_lbl.text = "Csata folyik - a következő körben csatlakozhatsz."
	var url := Net.public_url
	if url == "":
		url = Net.local_url + "   (helyi teszt - az ngrok link még nincs kész)" if Net.is_host else ""
	link_edit.text = url
	link_box.visible = Net.is_host or Net.public_url != ""
	for l in team_lists:
		for c in l.get_children():
			c.queue_free()
	var ids: Array = Net.players.keys()
	ids.sort()
	for id in ids:
		var p: Dictionary = Net.players[id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var nm := _label(("[HOST] " if int(id) == Net.owner_id else "") + str(p.name) + ("  (te)" if int(id) == Net.my_id() else ""), 18,
			GOLD if int(id) == Net.my_id() else Color(1, 1, 1))
		nm.custom_minimum_size = Vector2(170, 0)
		row.add_child(nm)
		row.add_child(_label("Tiger I" if p.tank == "tiger" else "T-34-85", 17, Color(0.85, 0.85, 0.8)))
		row.add_child(_label("KÉSZ" if p.ready else "vár...", 16, GREEN if p.ready else Color(0.65, 0.65, 0.6)))
		team_lists[int(p.team)].add_child(row)
	var size := int(Net.settings.team_size)
	for team in 2:
		var humans := 0
		for id in ids:
			if int(Net.players[id].team) == team:
				humans += 1
		var bots := maxi(0, size - humans)
		if bots > 0:
			team_lists[team].add_child(_label("+ %d bot" % bots, 15, Color(0.6, 0.6, 0.58)))
	var me: Dictionary = Net.players.get(Net.my_id(), {})
	if not me.is_empty():
		tank_opt.select(0 if me.tank == "tiger" else 1)
		ready_btn.set_pressed_no_signal(bool(me.ready))
	ready_btn.visible = not Net.is_owner()
	host_box.visible = Net.is_owner()
	size_opt.select(clampi(size - 1, 0, 6))
	diff_opt.select(int(Net.settings.difficulty))
	start_btn.disabled = not Net.all_ready() or Net.in_battle
	start_btn.text = "CSATA INDÍTÁSA" if Net.all_ready() else "Várakozás: mindenki legyen KÉSZ"
	info_lbl.text = "A host gépe futtatja a csatát (botok, találatok, sérülés). A szabad helyeket botok töltik ki.\nIrányítás: WASD, egér, bal klikk lövés, Shift/görgő mesterlövész-nézet."
	chat_log.text = "\n".join(Net.chat)


func _on_leave() -> void:
	Net.leave()
	Game.goto_garage()
