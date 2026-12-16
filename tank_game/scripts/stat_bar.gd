class_name StatBar
extends Control
## Compact stat row with a gold base bar and a green/red delta segment for module previews.

const LABEL_W := 168.0
const VALUE_W := 108.0
const BAR_H := 10.0

var caption := ""
var value_text := ""
var base_frac := 0.0
var preview_frac := 0.0
var delta_color := Color.WHITE
var value_color := UIStyle.TEXT


func _init() -> void:
	custom_minimum_size = Vector2(350.0, 24.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_stat(p_caption: String, p_value: String, frac: float, preview_frac := -1.0, improved := true, p_delta_text := "") -> void:
	caption = p_caption
	value_text = p_value + (("  " + p_delta_text) if p_delta_text != "" else "")
	value_color = UIStyle.TEXT
	if preview_frac >= 0.0 and absf(preview_frac - frac) > 0.0001:
		base_frac = frac
		self.preview_frac = clampf(preview_frac, 0.0, 1.0)
		delta_color = UIStyle.GREEN if improved else UIStyle.RED
		value_color = delta_color
	else:
		base_frac = clampf(frac, 0.0, 1.0)
		self.preview_frac = base_frac
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(0, 17), caption, HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 6, 14, UIStyle.MUTED)
	var bx := LABEL_W
	var bw := maxf(20.0, size.x - LABEL_W - VALUE_W)
	var by := 8.0
	draw_rect(Rect2(bx, by, bw, BAR_H), Color(0.18, 0.18, 0.16, 0.9))
	draw_rect(Rect2(bx, by, bw * clampf(base_frac, 0.0, 1.0), BAR_H), UIStyle.GOLD)
	if absf(preview_frac - base_frac) > 0.0001:
		var left := minf(base_frac, preview_frac)
		var width := absf(preview_frac - base_frac)
		draw_rect(Rect2(bx + bw * left, by, bw * width, BAR_H), delta_color)
	var vx := size.x - VALUE_W
	draw_string(font, Vector2(vx, 17), value_text, HORIZONTAL_ALIGNMENT_LEFT, VALUE_W, 14, value_color)
