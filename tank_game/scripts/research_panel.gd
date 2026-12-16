class_name ResearchPanel
extends PanelContainer
## Research tab: two nation columns of tank cards, tank research/purchase and the module tree.

signal profile_changed
signal edit_tank(tank_id)

const GLYPH := preload("res://scripts/tank_glyph.gd")

var _selected := ""
var _tree_cols: HBoxContainer
var _special_box: HBoxContainer
var _modules_title: Label
var _modules_sub: Label
var _modules_box: VBoxContainer
var _modal: Control = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", UIStyle.style_box(UIStyle.BG_SOLID))
	_selected = Game.selected_tank if Game.TANK_BASE.has(Game.selected_tank) else "tiger"
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 18)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(columns)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(610, 0)
	left.add_theme_constant_override("separation", 6)
	columns.add_child(left)
	left.add_child(UIStyle.title("Kutatás"))
	left.add_child(UIStyle.label("A következő tank kutatásához az előző tank B tornya kell. Válassz tankot a modulfához.", UIStyle.FONT_SMALL, UIStyle.MUTED))
	_tree_cols = HBoxContainer.new()
	_tree_cols.add_theme_constant_override("separation", 12)
	left.add_child(_tree_cols)
	left.add_child(UIStyle.label("KÜLÖNLEGES TANKOK (fán kívül, kezdettől megvan)", 17, UIStyle.GOLD))
	_special_box = HBoxContainer.new()
	_special_box.add_theme_constant_override("separation", 12)
	left.add_child(_special_box)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	columns.add_child(right)
	_modules_title = UIStyle.label("", 24, UIStyle.GOLD)
	right.add_child(_modules_title)
	_modules_sub = UIStyle.label("", 13, UIStyle.MUTED)
	_modules_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_modules_sub)
	right.add_child(UIStyle.label("Kutatási lánc: Lánctalp B -> Torony B -> Löveg 3. A Löveg 2 és a Motor B önállóan kutatható. A kikutatott modult ezüstért kell megvenni.", UIStyle.FONT_SMALL, UIStyle.MUTED))
	_modules_box = VBoxContainer.new()
	_modules_box.add_theme_constant_override("separation", 4)
	right.add_child(_modules_box)
	_refresh()


func refresh() -> void:
	_refresh()


func focus_tank(tank_id: String) -> void:
	if Game.TANK_BASE.has(tank_id):
		_selected = tank_id
		_refresh()


func _refresh() -> void:
	for c in _tree_cols.get_children():
		c.queue_free()
	for c in _special_box.get_children():
		c.queue_free()
	for c in _modules_box.get_children():
		c.queue_free()
	for nation in ["de", "su"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 4)
		_tree_cols.add_child(col)
		col.add_child(UIStyle.label("NÉMETORSZÁG" if nation == "de" else "SZOVJETUNIÓ", 18, UIStyle.GOLD))
		var ids: Array = Game.TANK_TREE.get(nation, [])
		for i in ids.size():
			col.add_child(_tank_card(str(ids[i])))
			if i < ids.size() - 1:
				var arrow := UIStyle.label("v", 12, UIStyle.DIM)
				arrow.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				col.add_child(arrow)
	for id in Game.SPECIAL_TANKS:
		_special_box.add_child(_tank_card(str(id), true))
	_build_modules()


func _tank_card(tank_id: String, special := false) -> PanelContainer:
	var base: Dictionary = Game.TANK_BASE[tank_id]
	var selected := tank_id == _selected
	var card := PanelContainer.new()
	var sb := UIStyle.style_box(UIStyle.ROW_ACTIVE if selected else UIStyle.ROW)
	if special:
		sb.border_color = UIStyle.GOLD
		sb.set_border_width_all(1)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 9
		sb.content_margin_bottom = 9
	card.add_theme_stylebox_override("panel", sb)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_select(tank_id))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var glyph = GLYPH.new(tank_id)
	top.add_child(glyph)
	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 0)
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(text_box)
	text_box.add_child(UIStyle.label("%s  %s" % [Game.tank_tier_label(tank_id), str(base.name)], 16, UIStyle.TEXT))
	text_box.add_child(UIStyle.label(str(base.role_label), 12, UIStyle.MUTED))
	var status := Game.tank_status(tank_id)
	var status_text := "Megvéve" if status == "owned" else ("Kikutatva" if status == "researched" else "Zárolva")
	text_box.add_child(UIStyle.label(status_text, 13,
		UIStyle.GREEN if status == "owned" else (UIStyle.GOLD if status == "researched" else UIStyle.DIM)))
	var reason := _tank_lock_reason(tank_id) if status == "locked" else ""
	if reason != "":
		var rl := UIStyle.label(reason, 12, UIStyle.DIM)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(rl)
	var action := HBoxContainer.new()
	action.alignment = BoxContainer.ALIGNMENT_END
	action.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(action)
	if status == "owned":
		var go := UIStyle.button("Garázsba")
		go.add_theme_font_size_override("font_size", 13)
		go.pressed.connect(func(): edit_tank.emit(tank_id))
		action.add_child(go)
	elif status == "researched":
		var info: Dictionary = Game.tank_research_info(tank_id)
		var buy := UIStyle.button("Megvétel  %d ezüst" % int(info.get("silver", 0)), true)
		buy.add_theme_font_size_override("font_size", 13)
		buy.disabled = not Game.can_buy_tank(tank_id)
		buy.pressed.connect(func(): _confirm("Megveszed: %s – %d ezüst?" % [base.name, int(info.get("silver", 0))],
			func(): _do(func(): return Game.buy_tank(tank_id))))
		action.add_child(buy)
	else:
		var info := Game.tank_research_info(tank_id)
		if not info.is_empty():
			var research := UIStyle.button("Kutatás  %d XP" % int(info.get("xp", 0)))
			research.add_theme_font_size_override("font_size", 13)
			research.disabled = not Game.can_research_tank(tank_id)
			research.pressed.connect(func(): _confirm("Kikutatod: %s – %d XP?" % [base.name, int(info.get("xp", 0))],
				func(): _do(func(): return Game.research_tank(tank_id))))
			action.add_child(research)
	return card


func _tank_lock_reason(tank_id: String) -> String:
	var info := Game.tank_research_info(tank_id)
	if info.is_empty():
		return ""
	var from_id := str(info.get("from", ""))
	if not Game.owns_tank(from_id):
		return "Előbb: %s megvétele" % str(Game.TANK_BASE.get(from_id, {}).get("name", from_id))
	if not Game.module_researched(from_id, "turretB"):
		return "Előbb: %s B torony kikutatása" % str(Game.TANK_BASE.get(from_id, {}).get("name", from_id))
	if Game.xp_available(from_id) < int(info.get("xp", 0)):
		return "Kevés XP (a(z) %s XP-jéből és szabad XP-ből)" % str(Game.TANK_BASE.get(from_id, {}).get("name", from_id))
	return ""


func _select(tank_id: String) -> void:
	_selected = tank_id
	_refresh()


func _module_short(module_id: String) -> String:
	var slot := ""
	match module_id:
		"gun1", "gun2", "gun3":
			slot = "Löveg"
		"turretA", "turretB":
			slot = "Torony"
		"engineA", "engineB":
			slot = "Motor"
		"tracksA", "tracksB":
			slot = "Lánctalp"
	return "%s %s" % [slot, module_id.substr(module_id.length() - 1).to_upper()]


func _build_modules() -> void:
	for c in _modules_box.get_children():
		c.queue_free()
	_modules_title.text = ""
	_modules_sub.text = ""
	if not Game.TANK_BASE.has(_selected):
		return
	var base: Dictionary = Game.TANK_BASE[_selected]
	_modules_title.text = "%s  •  %s  •  %s" % [str(base.name), Game.tank_tier_label(_selected), str(base.role_label)]
	if Game.owns_tank(_selected):
		_modules_sub.text = "Tank-XP: %d   •   Szabad XP: %d" % [
			int(Game.tank_state(_selected).get("xp", 0)), int(Game.profile.get("free_xp", 0))]
	if not Game.MODULES.has(_selected):
		_modules_box.add_child(UIStyle.label("Különleges tank – nincs modulja, teljesen kifejlesztett állapotban van.", UIStyle.FONT_BODY, UIStyle.MUTED))
		return
	if not Game.owns_tank(_selected):
		_modules_box.add_child(UIStyle.label("A modulok kutatásához előbb meg kell venni a tankot.", UIStyle.FONT_BODY, UIStyle.GOLD))
	var loadout := Game.get_loadout(_selected)
	var layout := [
		["gun", ["gun1", "gun2", "gun3"]],
		["turret", ["turretA", "turretB"]],
		["engine", ["engineA", "engineB"]],
		["tracks", ["tracksA", "tracksB"]],
	]
	for group in layout:
		var slot: String = group[0]
		_modules_box.add_child(UIStyle.label(str(Game.SLOT_LABELS[slot]), 18, UIStyle.TEXT))
		for mid in group[1]:
			_modules_box.add_child(_module_row(slot, str(mid), loadout))


func _module_row(slot: String, mid: String, loadout: Dictionary) -> PanelContainer:
	var def: Dictionary = Game.module_def(_selected, slot, mid)
	var row := UIStyle.panel(UIStyle.ROW)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	row.add_child(h)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	h.add_child(info)
	var name_lbl := UIStyle.label(str(def.get("name", mid)), UIStyle.FONT_BODY,
		UIStyle.GOLD if str(loadout.get(slot, "")) == mid else UIStyle.TEXT)
	info.add_child(name_lbl)
	var base_mid := Game.module_is_base(mid)
	var researched := Game.module_researched(_selected, mid)
	var bought := Game.module_bought(_selected, mid)
	var state_text := "Alap"
	if not base_mid:
		if not researched:
			state_text = "Zárolva"
		elif not bought:
			state_text = "Kikutatva – még nincs megvéve"
		elif str(loadout.get(slot, "")) == mid:
			state_text = "Felszerelve"
		else:
			state_text = "Megvéve, a raktárban"
	info.add_child(UIStyle.label(state_text, UIStyle.FONT_SMALL,
		UIStyle.DIM if not researched and not base_mid else UIStyle.MUTED))
	if not base_mid:
		var cost := Game.module_cost(_selected, mid)
		if not researched:
			var note := "Kutatás: %d XP" % int(cost.get("xp", 0))
			var missing := false
			for preq in Game.MODULE_PREREQS.get(mid, []):
				if not Game.module_researched(_selected, preq):
					missing = true
					note += "  •  Előbb: %s" % _module_short(str(preq))
			if not missing and Game.owns_tank(_selected) and Game.xp_available(_selected) < int(cost.get("xp", 0)):
				note += "  •  Kevés XP"
			info.add_child(UIStyle.label(note, UIStyle.FONT_SMALL, UIStyle.DIM))
			var btn := UIStyle.button("Kutatás  %d XP" % int(cost.get("xp", 0)))
			btn.disabled = not Game.can_research_module(_selected, mid)
			btn.pressed.connect(func(): _confirm("Kikutatod: %s – %d XP?" % [def.name, int(cost.get("xp", 0))],
				func(): _do(func(): return Game.research_module(_selected, mid))))
			h.add_child(btn)
		elif not bought:
			info.add_child(UIStyle.label("Vétel: %d ezüst" % int(cost.get("silver", 0)), UIStyle.FONT_SMALL, UIStyle.DIM))
			var btn := UIStyle.button("Megvétel  %d ezüst" % int(cost.get("silver", 0)), true)
			btn.disabled = not Game.can_buy_module(_selected, mid)
			btn.pressed.connect(func(): _confirm("Megveszed: %s – %d ezüst?" % [def.name, int(cost.get("silver", 0))],
				func(): _do(func(): return Game.buy_module(_selected, mid))))
			h.add_child(btn)
	return row


func _do(action: Callable) -> void:
	action.call()
	profile_changed.emit()
	_refresh()


func _confirm(text: String, action: Callable) -> void:
	if _modal != null and is_instance_valid(_modal):
		_modal.queue_free()
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var panel := UIStyle.panel(UIStyle.BG_SOLID)
	panel.custom_minimum_size = Vector2(520, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var lbl := UIStyle.label(text, 20, UIStyle.TEXT)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(lbl)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 10)
	v.add_child(buttons)
	var cancel := UIStyle.button("Mégse")
	cancel.pressed.connect(func(): layer.queue_free())
	buttons.add_child(cancel)
	var ok := UIStyle.button("Megerősítés", true)
	ok.pressed.connect(func():
		layer.queue_free()
		action.call())
	buttons.add_child(ok)
	_modal = layer
