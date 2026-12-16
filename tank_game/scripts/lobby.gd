extends Node
## Multiplayer lobby: two team columns, own tank/module bar, collapsible invite link and chat.
## Network state lives in Net; this screen only presents and requests changes.

const FLAG := preload("res://scripts/flag_icon.gd")
const MODULE_SLOTS := [
	["gun", ["gun1", "gun2", "gun3"]],
	["turret", ["turretA", "turretB"]],
	["engine", ["engineA", "engineB"]],
	["tracks", ["tracksA", "tracksB"]],
]

var root: Control
var title_lbl: Label
var status_lbl: Label
var link_edit: LineEdit
var link_box: VBoxContainer
var link_toggle: Button
var link_copy: Button
var team_lists: Array = []
var tank_opt: OptionButton
var ready_btn: Button
var team_btn: Button
var start_btn: Button
var size_opt: OptionButton
var diff_opt: OptionButton
var chat_log: RichTextLabel
var chat_edit: LineEdit
var chat_preview: Button
var chat_area: VBoxContainer
var info_lbl: Label
var host_box: Control
var warm_lbl: Label
var warm_t := 0.0
var tank_ids: Array = []
var _module_row: HBoxContainer
var _module_opts := {}
var _module_tank := ""
var _link_open := false
var _chat_open := false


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
	if not Game.owns_tank(Game.selected_tank):
		Game.selected_tank = Game._first_owned_tank()
	_build()
	Net.lobby_updated.connect(_refresh)
	Net.status_changed.connect(_refresh)
	_refresh()


func _build() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.035, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	root = MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right", "top", "bottom"]:
		root.add_theme_constant_override("margin_" + s, 22)
	layer.add_child(root)
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", 9)
	root.add_child(main)

	# header
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	main.add_child(head)
	title_lbl = UIStyle.title("ACÉLVIHAR  •  LOBBI")
	head.add_child(title_lbl)
	status_lbl = UIStyle.label("", 14, UIStyle.MUTED)
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(status_lbl)
	var leave := UIStyle.button("Kilépés a szobából")
	leave.pressed.connect(_on_leave)
	head.add_child(leave)
	warm_lbl = UIStyle.label("", 13, Color(0.68, 0.8, 0.62))
	main.add_child(warm_lbl)

	# collapsible invite link
	var link_row := HBoxContainer.new()
	main.add_child(link_row)
	link_toggle = UIStyle.button("Meghívó link >")
	link_toggle.custom_minimum_size = Vector2(166, 32)
	link_toggle.add_theme_font_size_override("font_size", 14)
	link_toggle.pressed.connect(func():
		_link_open = not _link_open
		_refresh())
	link_row.add_child(link_toggle)
	link_row.add_child(UIStyle.label("A linket böngészőben megnyitva a barátaid egyből a szobába jutnak.", 13, UIStyle.DIM))
	link_box = VBoxContainer.new()
	link_box.add_theme_constant_override("separation", 5)
	link_box.visible = false
	main.add_child(link_box)
	var link_h := HBoxContainer.new()
	link_h.add_theme_constant_override("separation", 8)
	link_box.add_child(link_h)
	link_h.add_child(UIStyle.label("Meghívó link:", 16, UIStyle.GOLD))
	link_edit = LineEdit.new()
	link_edit.editable = false
	link_edit.custom_minimum_size = Vector2(460, 36)
	link_edit.add_theme_font_size_override("font_size", 16)
	link_h.add_child(link_edit)
	link_copy = UIStyle.button("Link másolása")
	link_copy.custom_minimum_size = Vector2(150, 36)
	link_copy.pressed.connect(func():
		DisplayServer.clipboard_set(link_edit.text)
		link_copy.text = "Kimásolva!")
	link_h.add_child(link_copy)

	# two team columns
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 14)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(mid)
	for team in 2:
		var panel := UIStyle.panel(UIStyle.BG)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		mid.add_child(panel)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 5)
		panel.add_child(v)
		var title_row := HBoxContainer.new()
		v.add_child(title_row)
		title_row.add_child(UIStyle.label("A CSAPAT" if team == 0 else "B CSAPAT", 20, UIStyle.GREEN if team == 0 else UIStyle.RED))
		title_row.add_child(UIStyle.label("  (nyugati bázis)" if team == 0 else "  (keleti bázis)", 13, UIStyle.MUTED))
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 5)
		list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(list)
		team_lists.append(list)

	# own settings bar
	var own_panel := UIStyle.panel(UIStyle.BG)
	main.add_child(own_panel)
	var own_v := VBoxContainer.new()
	own_v.add_theme_constant_override("separation", 6)
	own_panel.add_child(own_v)
	own_v.add_child(UIStyle.label("Saját beállítások", 18, UIStyle.GOLD))
	var own_row := HBoxContainer.new()
	own_row.add_theme_constant_override("separation", 8)
	own_v.add_child(own_row)
	own_row.add_child(UIStyle.label("Harckocsi", 13, UIStyle.MUTED))
	tank_opt = UIStyle.option()
	tank_opt.custom_minimum_size = Vector2(196, 34)
	for id in Game.owned_tank_ids():
		tank_ids.append(id)
		tank_opt.add_item("%s  %s" % [Game.tank_tier_label(str(id)), str(Game.TANK_BASE[id].name)])
	tank_opt.item_selected.connect(_on_tank_selected)
	own_row.add_child(tank_opt)
	_module_row = HBoxContainer.new()
	_module_row.add_theme_constant_override("separation", 6)
	_module_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	own_row.add_child(_module_row)
	team_btn = UIStyle.button("Csapatváltás")
	team_btn.custom_minimum_size = Vector2(130, 36)
	team_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	team_btn.pressed.connect(func():
		var me: Dictionary = Net.players.get(Net.my_id(), {})
		if not me.is_empty():
			Net.request("team", 1 - int(me.team)))
	own_row.add_child(team_btn)
	ready_btn = UIStyle.button("KÉSZ VAGYOK")
	ready_btn.toggle_mode = true
	ready_btn.custom_minimum_size = Vector2(160, 36)
	ready_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ready_btn.toggled.connect(func(on): Net.request("ready", on))
	own_row.add_child(ready_btn)

	# host controls
	var host_panel := UIStyle.panel(UIStyle.BG)
	main.add_child(host_panel)
	host_box = host_panel
	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 8)
	host_panel.add_child(host_row)
	host_row.add_child(UIStyle.label("Host", 18, UIStyle.GOLD))
	host_row.add_child(UIStyle.label("Csapatméret", 13, UIStyle.MUTED))
	size_opt = UIStyle.option()
	for n in [1, 2, 3, 4, 5, 6, 7]:
		size_opt.add_item("%d vs %d" % [n, n], n)
	size_opt.item_selected.connect(func(i): Net.set_setting("team_size", i + 1))
	host_row.add_child(size_opt)
	host_row.add_child(UIStyle.label("Botok nehézsége", 13, UIStyle.MUTED))
	diff_opt = UIStyle.option()
	for s in ["Könnyű", "Normál", "Nehéz"]:
		diff_opt.add_item(s)
	diff_opt.item_selected.connect(func(i): Net.set_setting("difficulty", i))
	host_row.add_child(diff_opt)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_row.add_child(spacer)
	start_btn = UIStyle.button("CSATA INDÍTÁSA", true)
	start_btn.custom_minimum_size = Vector2(250, 42)
	start_btn.add_theme_font_size_override("font_size", 20)
	start_btn.pressed.connect(func(): Net.owner_start())
	host_row.add_child(start_btn)

	# collapsible chat
	var chat_panel := UIStyle.panel(UIStyle.BG)
	main.add_child(chat_panel)
	var chat_v := VBoxContainer.new()
	chat_v.add_theme_constant_override("separation", 6)
	chat_panel.add_child(chat_v)
	chat_preview = UIStyle.button("Chat >")
	chat_preview.alignment = HORIZONTAL_ALIGNMENT_LEFT
	chat_preview.clip_text = true
	chat_preview.custom_minimum_size = Vector2(0, 32)
	chat_preview.add_theme_font_size_override("font_size", 14)
	chat_preview.pressed.connect(func():
		_chat_open = not _chat_open
		_refresh())
	chat_v.add_child(chat_preview)
	chat_area = VBoxContainer.new()
	chat_area.visible = false
	chat_area.add_theme_constant_override("separation", 5)
	chat_v.add_child(chat_area)
	chat_log = RichTextLabel.new()
	chat_log.scroll_following = true
	chat_log.custom_minimum_size = Vector2(0, 106)
	chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_area.add_child(chat_log)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 6)
	chat_area.add_child(ch)
	chat_edit = LineEdit.new()
	chat_edit.placeholder_text = "Üzenet a szobának..."
	chat_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_edit.text_submitted.connect(func(t):
		Net.send_chat(t)
		chat_edit.text = "")
	ch.add_child(chat_edit)
	var send := UIStyle.button("Küldés")
	send.pressed.connect(func():
		Net.send_chat(chat_edit.text)
		chat_edit.text = "")
	ch.add_child(send)

	info_lbl = UIStyle.label("A host gépe futtatja a csatát (botok, találatok, sérülés). A szabad helyeket botok töltik ki.  Irányítás: WASD, egér, bal klikk lövés, Shift/görgő mesterlövész-nézet.", 13, UIStyle.DIM)
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main.add_child(info_lbl)


func _on_tank_selected(i: int) -> void:
	if i < 0 or i >= tank_ids.size():
		return
	var id := str(tank_ids[i])
	Game.selected_tank = id
	Game.preferred_tank = id
	Game.save_settings()
	Net.request("tank", id)
	Net.request("loadout", Game.get_loadout(id))


func _on_module_selected(tank_id: String, slot: String, module_id: String) -> void:
	if not Game.set_loadout_slot(tank_id, slot, module_id):
		_refresh()
		return
	Net.request("loadout", Game.get_loadout(tank_id))


func _loadout_short(tank_id: String, loadout: Dictionary) -> String:
	if not Game.MODULES.has(tank_id):
		return ""
	var lo := Game.normalize_loadout(tank_id, loadout)
	return "Lv%s  T-%s  M-%s  Lc-%s" % [
		str(lo.gun).trim_prefix("gun"), str(lo.turret).trim_prefix("turret"),
		str(lo.engine).trim_prefix("engine"), str(lo.tracks).trim_prefix("tracks")]


func _rebuild_modules(tank_id: String, loadout: Dictionary) -> void:
	for c in _module_row.get_children():
		c.queue_free()
	_module_opts.clear()
	_module_tank = tank_id
	if not Game.MODULES.has(tank_id):
		_module_row.add_child(UIStyle.label("Különleges tank – nincs modulja.", 13, UIStyle.MUTED))
		return
	var current := Game.normalize_loadout(tank_id, loadout)
	for def in MODULE_SLOTS:
		var slot: String = def[0]
		var all_ids: Array = def[1]
		var owned: Array = []
		for mid in all_ids:
			if Game.module_is_base(str(mid)) or Game.module_bought(tank_id, str(mid)):
				owned.append(str(mid))
		if owned.is_empty():
			continue
		var lbl := UIStyle.label(str(Game.SLOT_LABELS[slot]), 12, UIStyle.MUTED)
		_module_row.add_child(lbl)
		var opt := UIStyle.option()
		opt.fit_to_longest_item = false
		opt.clip_text = true
		opt.custom_minimum_size = Vector2(108, 34)
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for mid in owned:
			var mdef := Game.module_def(tank_id, slot, str(mid))
			opt.add_item(str(mdef.get("name", mid)))
			opt.set_item_metadata(opt.item_count - 1, str(mid))
		var cur := str(current.get(slot, ""))
		for i in opt.item_count:
			if str(opt.get_item_metadata(i)) == cur:
				opt.select(i)
				break
		opt.item_selected.connect(func(i):
			_on_module_selected(tank_id, slot, str(opt.get_item_metadata(i))))
		_module_row.add_child(opt)
		_module_opts[slot] = opt


func _refresh() -> void:
	if not is_inside_tree() or status_lbl == null:
		return
	status_lbl.text = Net.status
	var rn := str(Net.settings.get("room_name", ""))
	title_lbl.text = ("SZOBA  •  " + rn) if rn != "" else "ACÉLVIHAR  •  LOBBI"
	# invite link
	var url := Net.public_url
	if url == "" and Net.is_host:
		url = Net.local_url
	link_toggle.visible = Net.is_host or Net.public_url != ""
	link_toggle.text = "Meghívó link v" if _link_open else "Meghívó link >"
	link_copy.text = "Link másolása"
	link_box.visible = link_toggle.visible and _link_open
	if link_box.visible:
		link_edit.text = url
	# team columns
	for l in team_lists:
		for c in l.get_children():
			c.queue_free()
	var ids: Array = Net.players.keys()
	ids.sort()
	for id in ids:
		var p: Dictionary = Net.players[id]
		team_lists[int(p.team)].add_child(_player_row(int(id), p))
	var size := int(Net.settings.team_size)
	for team in 2:
		var humans := 0
		for id in ids:
			if int(Net.players[id].team) == team:
				humans += 1
		var bots := maxi(0, size - humans)
		if bots > 0:
			var bl := UIStyle.label("+ %d bot (a szint és a modulok a csapat összetételéhez igazodnak)" % bots, 13, UIStyle.DIM)
			team_lists[team].add_child(bl)
	# own settings
	var me: Dictionary = Net.players.get(Net.my_id(), {})
	tank_opt.disabled = Net.in_battle or me.is_empty()
	team_btn.disabled = Net.in_battle or me.is_empty()
	ready_btn.visible = not Net.is_owner()
	ready_btn.disabled = Net.in_battle or me.is_empty()
	if not me.is_empty():
		var idx := tank_ids.find(str(me.tank))
		tank_opt.select(maxi(idx, 0))
		var my_tank := str(me.tank)
		var my_loadout: Dictionary = me.get("loadout", Game.get_loadout(my_tank))
		if _module_tank != my_tank:
			_rebuild_modules(my_tank, my_loadout)
		else:
			for slot in _module_opts:
				var opt: OptionButton = _module_opts[slot]
				var cur := str(Game.normalize_loadout(my_tank, my_loadout).get(slot, ""))
				for i in opt.item_count:
					if str(opt.get_item_metadata(i)) == cur:
						opt.select(i)
						break
		ready_btn.set_pressed_no_signal(bool(me.ready))
	# host controls
	host_box.visible = Net.is_owner()
	var ts := int(Net.settings.team_size)
	size_opt.select(clampi(ts - 1, 0, 6))
	diff_opt.select(clampi(int(Net.settings.difficulty), 0, 2))
	size_opt.disabled = Net.in_battle
	diff_opt.disabled = Net.in_battle
	start_btn.disabled = not Net.all_ready() or Net.in_battle
	start_btn.text = "CSATA INDÍTÁSA" if Net.all_ready() else "Várakozás: mindenki legyen KÉSZ"
	# chat
	var lines: Array = Net.chat
	var last := "Nincs üzenet."
	if not lines.is_empty():
		last = str(lines[lines.size() - 1])
	chat_preview.text = ("Chat v  " if _chat_open else "Chat >  ") + last
	chat_preview.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chat_area.visible = _chat_open
	chat_log.text = "\n".join(lines)


func _player_row(id: int, p: Dictionary) -> PanelContainer:
	var row := UIStyle.panel(UIStyle.ROW)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 9)
	row.add_child(h)
	var tank_id := str(p.tank)
	var base: Dictionary = Game.TANK_BASE.get(tank_id, {})
	var flag = FLAG.new(str(base.get("nation_id", "de")))
	h.add_child(flag)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	h.add_child(info)
	var nm := "(HOST) " if id == Net.owner_id else ""
	nm += str(p.name)
	if id == Net.my_id():
		nm += "  (te)"
	info.add_child(UIStyle.label(nm, 16, UIStyle.GOLD if id == Net.my_id() else UIStyle.TEXT))
	var det := HBoxContainer.new()
	det.add_theme_constant_override("separation", 7)
	info.add_child(det)
	det.add_child(UIStyle.label(Game.tank_tier_label(tank_id), 13, UIStyle.GOLD))
	var loadout: Dictionary = p.get("loadout", {})
	var spec := Game.build_spec(tank_id, loadout)
	det.add_child(UIStyle.label(str(spec.get("name", tank_id)), 13, UIStyle.TEXT))
	var short := _loadout_short(tank_id, loadout)
	if short != "":
		det.add_child(UIStyle.label(short, 12, UIStyle.MUTED))
	var ready_lbl := UIStyle.label("KÉSZ" if bool(p.ready) else "vár...", 14,
		UIStyle.GREEN if bool(p.ready) else UIStyle.DIM)
	ready_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(ready_lbl)
	return row


func _on_leave() -> void:
	Net.leave()
	Net.status = ""       # left on purpose: nothing to report in the garage
	Game.goto_garage()
