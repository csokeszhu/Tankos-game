class_name CrosshairSettings
extends HBoxContainer
## Retune either reticle (normal / sniper) with a live preview. Every change is written to
## settings.cfg immediately; the HUD reads Game.crosshair_normal/sniper.

const QUICK_COLORS := [
	["Fehér", Color(1.0, 1.0, 1.0)],
	["Zöld", Color(0.45, 0.95, 0.45)],
	["Cián", Color(0.3, 0.9, 0.95)],
	["Sárga", Color(1.0, 0.85, 0.2)],
	["Piros", Color(1.0, 0.35, 0.3)],
	["Rózsaszín", Color(1.0, 0.55, 0.8)],
]

var sniper := false
var _loading := false
var _preview = null
var _mode_normal: Button
var _mode_sniper: Button
var _shape: OptionButton
var _color: ColorPickerButton
var _pen_color: CheckButton
var _size: HSlider
var _size_lbl: Label
var _thickness: HSlider
var _thickness_lbl: Label
var _opacity: HSlider
var _opacity_lbl: Label
var _center_dot: CheckButton
var _center_size: HSlider
var _center_size_lbl: Label
var _dispersion: OptionButton
var _disp_mode: OptionButton
var _disp_color: ColorPickerButton
var _reload_arc: CheckButton
var _reload_pos: OptionButton
var _distance: CheckButton


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 18)
	_build()
	_load_mode(false)


func _cfg() -> Dictionary:
	return Game.crosshair_sniper if sniper else Game.crosshair_normal


func _store(cfg: Dictionary) -> void:
	if sniper:
		Game.crosshair_sniper = cfg
	else:
		Game.crosshair_normal = cfg
	Game.save_settings()
	if _preview:
		_preview.sniper = sniper
		_preview.queue_redraw()


func _mode_btn(text: String, sn: bool) -> Button:
	var b := UIStyle.button(text)
	b.toggle_mode = true
	b.button_pressed = false
	b.custom_minimum_size = Vector2(170, 38)
	b.pressed.connect(func(): _load_mode(sn))
	return b


func _labeled_row(text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := UIStyle.label(text, UIStyle.FONT_BODY, UIStyle.MUTED)
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	if control is ColorPickerButton:
		control.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	else:
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _slider_row(text: String, mn: float, mx: float, step: float, suffix := "") -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := UIStyle.label(text, UIStyle.FONT_BODY, UIStyle.MUTED)
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.custom_minimum_size = Vector2(150, 20)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s)
	var val := UIStyle.label("", UIStyle.FONT_SMALL, UIStyle.GOLD)
	val.custom_minimum_size = Vector2(54, 0)
	row.add_child(val)
	return [row, s, val, suffix]


func _build() -> void:
	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.custom_minimum_size = Vector2(560, 420)
	add_child(left_scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	left_scroll.add_child(left)
	left.add_child(UIStyle.title("Célkereszt"))
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 8)
	_mode_normal = _mode_btn("Normál nézet", false)
	_mode_sniper = _mode_btn("Mesterlövész-nézet", true)
	modes.add_child(_mode_normal)
	modes.add_child(_mode_sniper)
	left.add_child(modes)

	_shape = UIStyle.option()
	for pair in Crosshair.SHAPE_LABELS:
		_shape.add_item(pair[0])
	left.add_child(_labeled_row("Forma", _shape))
	_color = ColorPickerButton.new()
	_color.custom_minimum_size = Vector2(90, 30)
	left.add_child(_labeled_row("Szín", _color))
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 5)
	quick.add_child(UIStyle.label("Gyors színek", UIStyle.FONT_SMALL, UIStyle.MUTED))
	for qc in QUICK_COLORS:
		var qb := Button.new()
		qb.custom_minimum_size = Vector2(24, 24)
		qb.tooltip_text = str(qc[0])
		var sb := UIStyle.style_box(qc[1], 4, false)
		sb.content_margin_left = 2
		sb.content_margin_right = 2
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		qb.add_theme_stylebox_override("normal", sb)
		qb.add_theme_stylebox_override("hover", sb)
		qb.add_theme_stylebox_override("pressed", sb)
		var chosen: Color = qc[1]
		qb.pressed.connect(func():
			if _loading:
				return
			var cfg := _cfg()
			cfg["color"] = chosen
			_color.color = chosen
			_store(cfg))
		quick.add_child(qb)
	left.add_child(quick)
	_pen_color = UIStyle.checkbox("Átütésjelző színezés (zöld / sárga / piros)")
	left.add_child(_pen_color)
	var sr := _slider_row("Méret", 50.0, 200.0, 5.0, "%")
	left.add_child(sr[0])
	_size = sr[1]
	_size_lbl = sr[2]
	var tr := _slider_row("Vonalvastagság", 1.0, 4.0, 1.0, " px")
	left.add_child(tr[0])
	_thickness = tr[1]
	_thickness_lbl = tr[2]
	var orow := _slider_row("Átlátszóság", 20.0, 100.0, 5.0, "%")
	left.add_child(orow[0])
	_opacity = orow[1]
	_opacity_lbl = orow[2]
	_center_dot = UIStyle.checkbox("Középpont")
	left.add_child(_center_dot)
	var csr := _slider_row("Középpont mérete", 1.0, 6.0, 1.0, " px")
	left.add_child(csr[0])
	_center_size = csr[1]
	_center_size_lbl = csr[2]
	_dispersion = UIStyle.option()
	for pair in Crosshair.DISPERSION_LABELS:
		_dispersion.add_item(pair[0])
	left.add_child(_labeled_row("Szóródási kör", _dispersion))
	_disp_mode = UIStyle.option()
	for pair in Crosshair.COLOR_MODE_LABELS:
		_disp_mode.add_item(pair[0])
	left.add_child(_labeled_row("A kör színe", _disp_mode))
	_disp_color = ColorPickerButton.new()
	_disp_color.custom_minimum_size = Vector2(90, 30)
	left.add_child(_labeled_row("Saját körszín", _disp_color))
	_reload_arc = UIStyle.checkbox("Töltésjelző")
	left.add_child(_reload_arc)
	_reload_pos = UIStyle.option()
	for pair in Crosshair.RELOAD_LABELS:
		_reload_pos.add_item(pair[0])
	left.add_child(_labeled_row("Töltésjelző helye", _reload_pos))
	_distance = UIStyle.checkbox("Távolságkijelzés")
	left.add_child(_distance)
	var reset := UIStyle.button("Alaphelyzet")
	reset.pressed.connect(func():
		var cfg := Crosshair.defaults(sniper)
		if sniper:
			Game.crosshair_sniper = cfg
		else:
			Game.crosshair_normal = cfg
		_load_mode(sniper)
		_store(cfg))
	left.add_child(reset)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_SHRINK_END
	right.custom_minimum_size = Vector2(360, 0)
	right.add_theme_constant_override("separation", 10)
	add_child(right)
	_preview = Control.new()
	_preview.set_script(load("res://scripts/crosshair_preview.gd"))
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.sniper = sniper
	right.add_child(_preview)
	var hint := UIStyle.label("A szóródási kör lassan összehúzódik és kitágul, a töltésjelző újraindul. A változások azonnal a beállításfájlba kerülnek.", UIStyle.FONT_SMALL, UIStyle.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(hint)

	_shape.item_selected.connect(func(i):
		if _loading: return
		var cfg := _cfg(); cfg["shape"] = Crosshair.SHAPE_LABELS[i][1]; _store(cfg))
	_color.color_changed.connect(func(c):
		if _loading: return
		var cfg := _cfg(); cfg["color"] = c; _store(cfg))
	_pen_color.toggled.connect(func(on):
		if _loading: return
		var cfg := _cfg(); cfg["pen_color"] = on; _store(cfg))
	_size.value_changed.connect(func(v):
		if _loading: return
		var cfg := _cfg(); cfg["size"] = v; _size_lbl.text = "%d%%" % int(v); _store(cfg))
	_thickness.value_changed.connect(func(v):
		if _loading: return
		var cfg := _cfg(); cfg["thickness"] = v; _thickness_lbl.text = "%d px" % int(v); _store(cfg))
	_opacity.value_changed.connect(func(v):
		if _loading: return
		var cfg := _cfg(); cfg["opacity"] = v; _opacity_lbl.text = "%d%%" % int(v); _store(cfg))
	_center_dot.toggled.connect(func(on):
		if _loading: return
		var cfg := _cfg(); cfg["center_dot"] = on; _store(cfg))
	_center_size.value_changed.connect(func(v):
		if _loading: return
		var cfg := _cfg(); cfg["center_size"] = v; _center_size_lbl.text = "%d px" % int(v); _store(cfg))
	_dispersion.item_selected.connect(func(i):
		if _loading: return
		var cfg := _cfg(); cfg["dispersion"] = Crosshair.DISPERSION_LABELS[i][1]; _store(cfg))
	_disp_mode.item_selected.connect(func(i):
		if _loading: return
		var cfg := _cfg(); cfg["dispersion_color_mode"] = Crosshair.COLOR_MODE_LABELS[i][1]
		_disp_color.disabled = cfg["dispersion_color_mode"] != "custom"
		_store(cfg))
	_disp_color.color_changed.connect(func(c):
		if _loading: return
		var cfg := _cfg(); cfg["dispersion_color"] = c; _store(cfg))
	_reload_arc.toggled.connect(func(on):
		if _loading: return
		var cfg := _cfg(); cfg["reload_arc"] = on; _store(cfg))
	_reload_pos.item_selected.connect(func(i):
		if _loading: return
		var cfg := _cfg(); cfg["reload_pos"] = Crosshair.RELOAD_LABELS[i][1]; _store(cfg))
	_distance.toggled.connect(func(on):
		if _loading: return
		var cfg := _cfg(); cfg["distance"] = on; _store(cfg))


func _key_index(labels: Array, key: String) -> int:
	for i in labels.size():
		if labels[i][1] == key:
			return i
	return 0


func _load_mode(sn: bool) -> void:
	sniper = sn
	_loading = true
	var cfg := Crosshair.normalize(_cfg(), sniper)
	if sniper:
		Game.crosshair_sniper = cfg
	else:
		Game.crosshair_normal = cfg
	_mode_normal.button_pressed = not sniper
	_mode_sniper.button_pressed = sniper
	_shape.select(_key_index(Crosshair.SHAPE_LABELS, cfg["shape"]))
	_color.color = cfg["color"]
	_pen_color.button_pressed = bool(cfg["pen_color"])
	_size.value = float(cfg["size"])
	_size_lbl.text = "%d%%" % int(cfg["size"])
	_thickness.value = float(cfg["thickness"])
	_thickness_lbl.text = "%d px" % int(cfg["thickness"])
	_opacity.value = float(cfg["opacity"])
	_opacity_lbl.text = "%d%%" % int(cfg["opacity"])
	_center_dot.button_pressed = bool(cfg["center_dot"])
	_center_size.value = float(cfg["center_size"])
	_center_size_lbl.text = "%d px" % int(cfg["center_size"])
	_dispersion.select(_key_index(Crosshair.DISPERSION_LABELS, cfg["dispersion"]))
	_disp_mode.select(_key_index(Crosshair.COLOR_MODE_LABELS, cfg["dispersion_color_mode"]))
	_disp_color.color = cfg["dispersion_color"]
	_disp_color.disabled = cfg["dispersion_color_mode"] != "custom"
	_reload_arc.button_pressed = bool(cfg["reload_arc"])
	_reload_pos.select(_key_index(Crosshair.RELOAD_LABELS, cfg["reload_pos"]))
	_distance.button_pressed = bool(cfg["distance"])
	_loading = false
	if _preview:
		_preview.sniper = sniper
		_preview.queue_redraw()
