extends Control
class_name RoomsPanel
## Szobák menu of the always-on server: open rooms with their players, joining one, and creating a new room.
## Every room is a separate game server on the server owner's machine; anyone logged in can open one.

const REFRESH := 2.0
const DIFFICULTY := ["Könnyű", "Normál", "Nehéz"]

var _list: VBoxContainer
var _status: Label
var _name_edit: LineEdit
var _size_opt: OptionButton
var _diff_opt: OptionButton
var _create_btn: Button
var _count_lbl: Label
var _t := 0.0
var _busy := false
var _loading := false
var _last_rooms: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UIStyle.panel(UIStyle.BG_SOLID)
	panel.custom_minimum_size = Vector2(760, 560)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	var title := UIStyle.label("Szobák", 28, UIStyle.GOLD)
	head.add_child(title)
	_count_lbl = UIStyle.label("", 14, UIStyle.MUTED)
	_count_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_count_lbl)
	var refresh := UIStyle.button("Frissítés")
	refresh.custom_minimum_size = Vector2(100, 34)
	refresh.pressed.connect(func(): _load())
	head.add_child(refresh)
	var close := UIStyle.button("X")
	close.custom_minimum_size = Vector2(38, 34)
	close.pressed.connect(func(): visible = false)
	head.add_child(close)

	# room list
	var list_panel := UIStyle.panel(UIStyle.BG)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(list_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 280)
	list_panel.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)

	# new room
	v.add_child(UIStyle.label("Új szoba", 20, UIStyle.GOLD))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	_name_edit = LineEdit.new()
	_name_edit.max_length = 24
	_name_edit.placeholder_text = "%s szobája" % Api.account_name
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.custom_minimum_size = Vector2(0, 38)
	_name_edit.text_submitted.connect(func(_t): _create())
	row.add_child(_name_edit)
	_size_opt = UIStyle.option()
	for n in range(1, 8):
		_size_opt.add_item("%d vs %d" % [n, n])
	_size_opt.select(clampi(Game.team_size, 1, 7) - 1)
	_size_opt.tooltip_text = "Csapatméret: a szabad helyeket botok töltik ki"
	row.add_child(_size_opt)
	_diff_opt = UIStyle.option()
	for s in DIFFICULTY:
		_diff_opt.add_item(s)
	_diff_opt.select(clampi(Game.difficulty, 0, 2))
	_diff_opt.tooltip_text = "Botok nehézsége"
	row.add_child(_diff_opt)
	_create_btn = UIStyle.button("SZOBA LÉTREHOZÁSA", true)
	_create_btn.custom_minimum_size = Vector2(210, 40)
	_create_btn.pressed.connect(_create)
	row.add_child(_create_btn)
	var hint := UIStyle.label("A szobát bárki létrehozhatja, a többiek a listából vagy a meghívó linkkel lépnek be. Az üresen maradt szoba másfél perc után magától bezárul.", 12, UIStyle.DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	_status = UIStyle.label("", 14, Color(1.0, 0.78, 0.5))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)
	Net.status_changed.connect(func():
		if is_instance_valid(_status) and _busy:
			_status.text = Net.status)
	visibility_changed.connect(func():
		if visible:
			_status.text = ""
			_load())


func open() -> void:
	visible = true
	_t = 0.0


func _process(dt: float) -> void:
	if not visible or _busy:
		return
	_t -= dt
	if _t <= 0.0:
		_t = REFRESH
		_load()


func _load() -> void:
	if _loading:
		return
	_loading = true
	var r := await Api.list_rooms()
	_loading = false
	if not is_inside_tree():
		return
	if not bool(r.get("ok", false)):
		if str(r.get("code", "")) == "auth":
			Game.goto_profile()
			return
		_status.text = str(r.get("error", "Nem sikerült lekérni a szobákat."))
		return
	_last_rooms = r.get("rooms", [])
	_count_lbl.text = "%d nyitott szoba (legfeljebb %d)" % [_last_rooms.size(), int(r.get("max_rooms", 0))]
	_render()


func _render() -> void:
	for c in _list.get_children():
		c.queue_free()
	if _last_rooms.is_empty():
		var empty := UIStyle.label("Még nincs nyitott szoba. Hozz létre egyet lent, és hívd meg a barátaidat!", 15, UIStyle.MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(empty)
		return
	for room in _last_rooms:
		_list.add_child(_room_row(room))


func _room_row(room: Dictionary) -> PanelContainer:
	var row := UIStyle.panel(UIStyle.ROW_ACTIVE if bool(room.get("mine", false)) else UIStyle.ROW)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	row.add_child(h)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	h.add_child(info)
	var title := str(room.get("name", "Szoba"))
	if bool(room.get("mine", false)):
		title += "  (a te szobád)"
	info.add_child(UIStyle.label(title, 18, UIStyle.GOLD))
	var state := "indul..."
	if bool(room.get("ready", false)):
		state = "csata folyik" if bool(room.get("in_battle", false)) else "lobbi"
	var n := int(room.get("team_size", 5))
	var det := "Létrehozta: %s   •   %d vs %d, botok: %s   •   %s" % [str(room.get("owner", "?")), n, n,
		str(DIFFICULTY[clampi(int(room.get("difficulty", 1)), 0, 2)]).to_lower(), state]
	info.add_child(UIStyle.label(det, 13, UIStyle.MUTED))
	var players: Array = room.get("players", [])
	var who := "Senki sincs bent." if players.is_empty() else "Bent: " + ", ".join(PackedStringArray(players))
	var who_lbl := UIStyle.label(who, 13, UIStyle.TEXT)
	who_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(who_lbl)
	if bool(room.get("can_close", false)):
		var close := UIStyle.button("Bezárás")
		close.custom_minimum_size = Vector2(90, 38)
		close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		close.tooltip_text = "A szoba megszűnik, a bent lévők visszakerülnek a garázsba."
		close.pressed.connect(func(): _close(str(room.id)))
		h.add_child(close)
	var join := UIStyle.button("CSATLAKOZÁS", true)
	join.custom_minimum_size = Vector2(150, 42)
	join.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	join.disabled = not bool(room.get("ready", false)) or _busy
	join.pressed.connect(func(): join_room(str(room.id)))
	h.add_child(join)
	return row


func _set_busy(on: bool) -> void:
	_busy = on
	_create_btn.disabled = on
	_render()


func _create() -> void:
	if _busy:
		return
	_set_busy(true)
	_status.text = "Szoba létrehozása..."
	var r := await Api.create_room(_name_edit.text.strip_edges(), _size_opt.selected + 1, _diff_opt.selected)
	if not is_inside_tree():
		return
	if not bool(r.get("ok", false)):
		_status.text = str(r.get("error", "Nem sikerült létrehozni a szobát."))
		_set_busy(false)
		return
	Game.team_size = _size_opt.selected + 1
	Game.difficulty = _diff_opt.selected
	Game.save_settings()
	var room: Dictionary = r.get("room", {})
	if bool(r.get("existing", false)):
		_status.text = "Már van egy nyitott szobád (%s) – belépés oda..." % str(room.get("name", ""))
	_set_busy(false)
	await join_room(str(room.get("id", "")))


## Join a room (also used for the ?room=<id> invite link). Waits while a freshly created room is starting.
func join_room(room_id: String) -> void:
	if _busy or room_id == "":
		return
	_set_busy(true)
	_status.text = "Csatlakozás a szobához..."
	var r: Dictionary = {}
	for attempt in 40:
		r = await Api.join_room(room_id)
		if not is_inside_tree():
			return
		if bool(r.get("ok", false)) or not bool(r.get("starting", false)):
			break
		_status.text = "A szoba szervere indul..."
		await get_tree().create_timer(0.5).timeout
	if not bool(r.get("ok", false)):
		if str(r.get("code", "")) == "auth":
			Game.goto_profile()
			return
		_status.text = str(r.get("error", "Nem sikerült csatlakozni."))
		_set_busy(false)
		_load()
		return
	Net.join_token = str(r.get("token", ""))
	var err := Net.join(Api.room_ws_url(str(r.ws_path)), Api.account_name)
	if err != "":
		_status.text = err
		_set_busy(false)
		return
	_status.text = "Belépés a lobbiba..."
	Game.reopen_rooms = true
	# Net switches to the lobby on the first lobby state; a failed connection returns to the garage.


func _close(room_id: String) -> void:
	var r := await Api.close_room(room_id)
	if not is_inside_tree():
		return
	if not bool(r.get("ok", false)):
		_status.text = str(r.get("error", "Nem sikerült bezárni a szobát."))
	_load()
