class_name UIStyle
extends RefCounted
## Shared visual language for the garage, research and settings screens:
## one dark graphite panel, one gold accent, green/red for good/bad, 3 font sizes.

const GOLD := Color(0.84, 0.75, 0.51)
const GREEN := Color(0.45, 0.95, 0.45)
const RED := Color(1.0, 0.4, 0.35)
const TEXT := Color(0.92, 0.92, 0.88)
const MUTED := Color(0.68, 0.68, 0.65)
const DIM := Color(0.48, 0.48, 0.46)
const BG := Color(0.055, 0.055, 0.05, 0.86)
const BG_SOLID := Color(0.045, 0.045, 0.04, 0.96)
const ROW := Color(0.10, 0.10, 0.09, 0.72)
const ROW_HOVER := Color(0.16, 0.15, 0.12, 0.95)
const ROW_ACTIVE := Color(0.25, 0.21, 0.12, 0.96)
const FONT_TITLE := 28
const FONT_BODY := 16
const FONT_SMALL := 13


static func style_box(bg: Color, radius := 6, shadow := true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.28)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	return sb


static func panel(bg := BG) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style_box(bg))
	return p


static func label(text: String, size := FONT_BODY, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func title(text: String) -> Label:
	return label(text, FONT_TITLE, GOLD)


static func apply_button_style(b: Button, accent := false, active := false) -> void:
	var base := ROW
	var hover := ROW_HOVER
	var pressed := ROW_ACTIVE
	if accent:
		base = Color(0.36, 0.28, 0.12, 0.95)
		hover = Color(0.46, 0.36, 0.15, 0.98)
		pressed = Color(0.28, 0.21, 0.09, 0.98)
	elif active:
		base = ROW_ACTIVE
		hover = ROW_ACTIVE.lightened(0.08)
	b.add_theme_stylebox_override("normal", style_box(base, 6, false))
	b.add_theme_stylebox_override("hover", style_box(hover, 6, false))
	b.add_theme_stylebox_override("pressed", style_box(pressed, 6, false))
	b.add_theme_stylebox_override("focus", style_box(hover, 6, false))
	b.add_theme_stylebox_override("disabled", style_box(Color(0.08, 0.08, 0.075, 0.5), 6, false))
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", GOLD)
	b.add_theme_color_override("font_focus_color", TEXT)
	b.add_theme_color_override("font_disabled_color", DIM)


static func button(text: String, accent := false, active := false) -> Button:
	var b := Button.new()
	b.text = text
	apply_button_style(b, accent, active)
	b.add_theme_font_size_override("font_size", FONT_BODY)
	return b


static func option() -> OptionButton:
	var o := OptionButton.new()
	apply_button_style(o)
	o.add_theme_font_size_override("font_size", FONT_BODY)
	o.add_theme_color_override("font_color", TEXT)
	o.add_theme_color_override("font_hover_color", Color.WHITE)
	o.add_theme_color_override("font_pressed_color", GOLD)
	return o


static func checkbox(text: String) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.add_theme_font_size_override("font_size", FONT_BODY)
	c.add_theme_color_override("font_color", TEXT)
	c.add_theme_color_override("font_pressed_color", GOLD)
	return c


static func separator() -> HSeparator:
	return HSeparator.new()
