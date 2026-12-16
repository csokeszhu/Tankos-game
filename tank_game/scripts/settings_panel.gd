class_name SettingsPanel
extends PanelContainer
## Settings tab: graphics, mouse, audio, name and the full reticle editor.

var _name: LineEdit
var _quality: OptionButton
var _sens: HSlider
var _sens_lbl: Label
var _sniper: HSlider
var _sniper_lbl: Label
var _master: HSlider
var _master_lbl: Label
var _effects: HSlider
var _effects_lbl: Label
var _engine: HSlider
var _engine_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", UIStyle.style_box(UIStyle.BG_SOLID))
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 18)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(columns)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(360, 0)
	left.add_theme_constant_override("separation", 8)
	columns.add_child(left)
	left.add_child(UIStyle.title("Beállítások"))
	left.add_child(_section("Grafika"))
	_quality = UIStyle.option()
	for s in ["Alacsony (leggyorsabb)", "Közepes", "Magas"]:
		_quality.add_item(s)
	_quality.select(Game.quality_level())
	_quality.item_selected.connect(func(i):
		Game.quality = i
		Game.save_settings())
	left.add_child(_quality)
	left.add_child(_section("Egér"))
	var s1 := _slider_row("Érzékenység", 0.3, 2.5, 0.05)
	left.add_child(s1[0])
	_sens = s1[1]
	_sens_lbl = s1[2]
	_sens.value = Game.mouse_sensitivity
	_sens_lbl.text = "%.2f" % Game.mouse_sensitivity
	_sens.value_changed.connect(func(v):
		Game.mouse_sensitivity = v
		_sens_lbl.text = "%.2f" % v
		Game.save_settings())
	var s2 := _slider_row("Mesterlövész-érzékenység", 0.2, 2.5, 0.05)
	left.add_child(s2[0])
	_sniper = s2[1]
	_sniper_lbl = s2[2]
	_sniper.value = Game.sniper_sensitivity
	_sniper_lbl.text = "%.2f" % Game.sniper_sensitivity
	_sniper.value_changed.connect(func(v):
		Game.sniper_sensitivity = v
		_sniper_lbl.text = "%.2f" % v
		Game.save_settings())
	left.add_child(_section("Hang"))
	var s3 := _slider_row("Fő hangerő", 0.0, 100.0, 5.0)
	left.add_child(s3[0])
	_master = s3[1]
	_master_lbl = s3[2]
	_master.value = Game.master_volume * 100.0
	_master_lbl.text = "%d%%" % int(Game.master_volume * 100.0)
	_master.value_changed.connect(func(v):
		Game.master_volume = v / 100.0
		_master_lbl.text = "%d%%" % int(v)
		Game.apply_audio_settings()
		Game.save_settings())
	var s4 := _slider_row("Effektek", 0.0, 100.0, 5.0)
	left.add_child(s4[0])
	_effects = s4[1]
	_effects_lbl = s4[2]
	_effects.value = Game.sfx_volume * 100.0
	_effects_lbl.text = "%d%%" % int(Game.sfx_volume * 100.0)
	_effects.value_changed.connect(func(v):
		Game.sfx_volume = v / 100.0
		_effects_lbl.text = "%d%%" % int(v)
		Game.apply_audio_settings()
		Game.save_settings())
	var s5 := _slider_row("Motor", 0.0, 100.0, 5.0)
	left.add_child(s5[0])
	_engine = s5[1]
	_engine_lbl = s5[2]
	_engine.value = Game.engine_volume * 100.0
	_engine_lbl.text = "%d%%" % int(Game.engine_volume * 100.0)
	_engine.value_changed.connect(func(v):
		Game.engine_volume = v / 100.0
		_engine_lbl.text = "%d%%" % int(v)
		Game.apply_audio_settings()
		Game.save_settings())
	left.add_child(_section("Játékos"))
	left.add_child(UIStyle.label("Név", UIStyle.FONT_SMALL, UIStyle.MUTED))
	_name = LineEdit.new()
	_name.max_length = 16
	_name.placeholder_text = "Tankos123"
	_name.text = Game.player_name
	_name.text_changed.connect(func(t):
		Game.player_name = t.strip_edges()
		Game.save_settings())
	left.add_child(_name)
	var hint_text := "A játékosnév a többjátékos-lobbiban látszik. A csapatméret és a botok nehézsége a garázs CSATA gombja melletti fogaskerék-menüben állítható."
	if Game.remote_profile:
		_name.text = Api.account_name
		_name.editable = false
		hint_text = "A lobbiban a profilneved látszik; a profil a szerveren tárolódik. Másik profilhoz a felső sáv Kijelentkezés gombja visz."
	var hint := UIStyle.label(hint_text, UIStyle.FONT_SMALL, UIStyle.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(340, 0)
	left.add_child(hint)

	columns.add_child(CrosshairSettings.new())


func _section(text: String) -> Label:
	var l := UIStyle.label(text, 20, UIStyle.GOLD)
	l.custom_minimum_size = Vector2(0, 30)
	return l


func _slider_row(text: String, mn: float, mx: float, step: float) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := UIStyle.label(text, UIStyle.FONT_BODY, UIStyle.MUTED)
	l.custom_minimum_size = Vector2(178, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.custom_minimum_size = Vector2(100, 20)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s)
	var val := UIStyle.label("", UIStyle.FONT_SMALL, UIStyle.GOLD)
	val.custom_minimum_size = Vector2(52, 0)
	row.add_child(val)
	return [row, s, val]
