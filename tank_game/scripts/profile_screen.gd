extends Node
## Login / new profile screen of the always-on server. The profile (XP, silver, tanks, modules) is stored on the
## server, so the player can continue from any browser with the profile name and password.

var _name: LineEdit
var _pass: LineEdit
var _pass2: LineEdit
var _pass2_box: Control
var _title: Label
var _primary: Button
var _switch: Button
var _status: Label
var _register := false
var _busy := false


func _ready() -> void:
	_build()
	_set_mode(Game.account_token == "" and Game.player_name == "")
	_name.text = Game.player_name if not Game.player_name.begins_with("Tankos") else ""
	(_pass if _name.text != "" else _name).grab_focus.call_deferred()


func _build() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.035, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)
	var logo := UIStyle.label("ACÉLVIHAR", 54, UIStyle.GOLD)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(logo)
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	var sub := UIStyle.label("Kurszki sztyepp, 1943" + ("  •  v" + version if version != "" else ""), 14, UIStyle.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)

	var panel := UIStyle.panel(UIStyle.BG_SOLID)
	panel.custom_minimum_size = Vector2(440, 0)
	col.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	panel.add_child(v)
	_title = UIStyle.label("", 26, UIStyle.GOLD)
	v.add_child(_title)
	if Game.pending_room != "":
		var inv := UIStyle.label("Meghívtak egy szobába: belépés után egyből csatlakozol.", 14, UIStyle.GREEN)
		inv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(inv)
	v.add_child(UIStyle.label("Profilnév", 14, UIStyle.MUTED))
	_name = LineEdit.new()
	_name.max_length = ProfileStore.NAME_MAX
	_name.placeholder_text = "pl. Vadász"
	_name.custom_minimum_size = Vector2(0, 38)
	_name.text_submitted.connect(func(_t): _pass.grab_focus())
	v.add_child(_name)
	v.add_child(UIStyle.label("Jelszó", 14, UIStyle.MUTED))
	_pass = LineEdit.new()
	_pass.secret = true
	_pass.max_length = ProfileStore.PASSWORD_MAX
	_pass.custom_minimum_size = Vector2(0, 38)
	_pass.text_submitted.connect(func(_t):
		if _register:
			_pass2.grab_focus()
		else:
			_submit())
	v.add_child(_pass)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	v.add_child(box)
	_pass2_box = box
	box.add_child(UIStyle.label("Jelszó még egyszer", 14, UIStyle.MUTED))
	_pass2 = LineEdit.new()
	_pass2.secret = true
	_pass2.max_length = ProfileStore.PASSWORD_MAX
	_pass2.custom_minimum_size = Vector2(0, 38)
	_pass2.text_submitted.connect(func(_t): _submit())
	box.add_child(_pass2)
	_primary = UIStyle.button("", true)
	_primary.custom_minimum_size = Vector2(0, 50)
	_primary.add_theme_font_size_override("font_size", 21)
	_primary.pressed.connect(_submit)
	v.add_child(_primary)
	_status = UIStyle.label("", 14, Color(1.0, 0.72, 0.45))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)
	v.add_child(UIStyle.separator())
	_switch = UIStyle.button("")
	_switch.custom_minimum_size = Vector2(0, 36)
	_switch.add_theme_font_size_override("font_size", 14)
	_switch.pressed.connect(func():
		_set_mode(not _register)
		_status.text = "")
	v.add_child(_switch)
	var note := UIStyle.label("A profilod – XP, ezüst, tankok, modulok – a szerveren tárolódik, így bármelyik böngészőből folytathatod. A jelszót csak a szerver ellenőrzi, titkosítva tárolja.", 12, UIStyle.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)


func _set_mode(register: bool) -> void:
	_register = register
	_title.text = "Új profil" if register else "Belépés"
	_primary.text = "PROFIL LÉTREHOZÁSA" if register else "BELÉPÉS"
	_switch.text = "Van már profilom – belépés" if register else "Még nincs profilom – új profil létrehozása"
	_pass2_box.visible = register


func _submit() -> void:
	if _busy:
		return
	var n := _name.text.strip_edges()
	var p := _pass.text
	if n == "" or p == "":
		_status.text = "Add meg a profilnevet és a jelszót."
		return
	if _register and p != _pass2.text:
		_status.text = "A két jelszó nem egyezik."
		return
	_busy = true
	_primary.disabled = true
	_status.text = "Profil létrehozása..." if _register else "Belépés..."
	var r: Dictionary
	if _register:
		r = await Api.register(n, p)
	else:
		r = await Api.login(n, p)
	_busy = false
	if not is_inside_tree():
		return
	_primary.disabled = false
	if bool(r.get("ok", false)):
		Sounds.play_ui(self, "click", -6.0)
		Game.goto_garage()
	else:
		_status.text = str(r.get("error", "Nem sikerült."))
		_pass.text = ""
		_pass2.text = ""
		_pass.grab_focus()
