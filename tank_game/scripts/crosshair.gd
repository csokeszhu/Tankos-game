class_name Crosshair
extends RefCounted
## Configurable reticle renderer shared by the battle HUD and the settings preview.
## All drawing happens inside the caller's _draw() via the passed CanvasItem.

const SHAPE_LABELS := [
	["Kör", "circle"], ["Kereszt", "cross"], ["Pont", "dot"],
	["V-alak", "chevron"], ["Kör + kereszt", "circle_cross"],
]
const DISPERSION_LABELS := [
	["Teljes", "full"], ["Szaggatott", "dashed"], ["Csak sarkok", "corners"], ["Ki", "off"],
]
const RELOAD_LABELS := [["A szóródási körön", "ring"], ["A célkereszt alatt", "below"]]
const COLOR_MODE_LABELS := [["A célkereszt színe", "crosshair"], ["Saját szín", "custom"]]

const DEFAULT_NORMAL := {
	"shape": "circle_cross",
	"color": Color(1.0, 1.0, 1.0, 1.0),
	"pen_color": true,
	"size": 100.0,
	"thickness": 2.0,
	"opacity": 90.0,
	"center_dot": true,
	"center_size": 2.0,
	"dispersion": "full",
	"dispersion_color_mode": "crosshair",
	"dispersion_color": Color(1.0, 1.0, 1.0, 1.0),
	"reload_arc": true,
	"reload_pos": "ring",
	"distance": false,
}

const DEFAULT_SNIPER := {
	"shape": "cross",
	"color": Color(0.45, 0.95, 0.45, 1.0),
	"pen_color": true,
	"size": 100.0,
	"thickness": 2.0,
	"opacity": 90.0,
	"center_dot": true,
	"center_size": 2.0,
	"dispersion": "corners",
	"dispersion_color_mode": "crosshair",
	"dispersion_color": Color(1.0, 1.0, 1.0, 1.0),
	"reload_arc": true,
	"reload_pos": "ring",
	"distance": true,
}


static func defaults(sniper: bool) -> Dictionary:
	return (DEFAULT_SNIPER if sniper else DEFAULT_NORMAL).duplicate(true)


static func normalize(cfg: Variant, sniper: bool) -> Dictionary:
	var out := defaults(sniper)
	if cfg is Dictionary:
		for key in out.keys():
			if (cfg as Dictionary).has(key):
				out[key] = (cfg as Dictionary)[key]
	out["size"] = clampf(float(out["size"]), 50.0, 200.0)
	out["thickness"] = clampf(float(out["thickness"]), 1.0, 4.0)
	out["opacity"] = clampf(float(out["opacity"]), 20.0, 100.0)
	out["center_size"] = clampf(float(out["center_size"]), 1.0, 6.0)
	if not out["color"] is Color:
		out["color"] = Color.WHITE
	if not out["dispersion_color"] is Color:
		out["dispersion_color"] = Color.WHITE
	return out


static func _labeled(labels: Array, key: String) -> String:
	for pair in labels:
		if pair[1] == key:
			return pair[0]
	return key


static func _draw_shapes(canvas: CanvasItem, center: Vector2, half: float, gap: float, color: Color, thickness: float, shape: String) -> void:
	if shape == "circle" or shape == "circle_cross":
		canvas.draw_arc(center, half, 0.0, TAU, 56, color, thickness, true)
	if shape == "cross" or shape == "circle_cross":
		canvas.draw_line(center + Vector2(gap, 0), center + Vector2(half, 0), color, thickness, true)
		canvas.draw_line(center - Vector2(gap, 0), center - Vector2(half, 0), color, thickness, true)
		canvas.draw_line(center + Vector2(0, gap), center + Vector2(0, half), color, thickness, true)
		canvas.draw_line(center - Vector2(0, gap), center - Vector2(0, half), color, thickness, true)
	elif shape == "chevron":
		canvas.draw_polyline(PackedVector2Array([
			center + Vector2(-half, -half * 0.25),
			center + Vector2(0, half * 0.45),
			center + Vector2(half, -half * 0.25),
		]), color, thickness * 1.2, true)


static func _draw_dispersion(canvas: CanvasItem, center: Vector2, radius: float, color: Color, thickness: float, style: String) -> void:
	if style == "full":
		canvas.draw_arc(center, radius, 0.0, TAU, 64, color, thickness, true)
	elif style == "dashed":
		for i in 16:
			var a0 := TAU * float(i) / 16.0
			canvas.draw_arc(center, radius, a0, a0 + TAU / 32.0, 8, color, thickness, true)
	elif style == "corners":
		for i in 4:
			var a0 := PI * 0.5 * float(i) - PI * 0.25
			canvas.draw_arc(center, radius, a0, a0 + PI * 0.5, 14, color, thickness, true)


static func draw(canvas: CanvasItem, center: Vector2, radius: float, reload_frac: float, color: Color, cfg: Dictionary, distance := -1.0) -> void:
	var alpha := clampf(float(cfg.get("opacity", 90.0)) / 100.0, 0.0, 1.0)
	var size_k := clampf(float(cfg.get("size", 100.0)) / 100.0, 0.5, 2.0)
	var thickness := clampf(float(cfg.get("thickness", 2.0)), 1.0, 4.0)
	var c := color
	c.a = clampf(color.a, 0.0, 1.0) * alpha
	var half := 18.0 * size_k
	var gap := 5.0 * size_k
	var shape := str(cfg.get("shape", "circle_cross"))
	_draw_shapes(canvas, center, half, gap, c, thickness, shape)
	if bool(cfg.get("center_dot", true)) or shape == "dot":
		var dot_radius := clampf(float(cfg.get("center_size", 2.0)), 1.0, 6.0) * 0.5
		canvas.draw_circle(center, dot_radius, c)
	var style := str(cfg.get("dispersion", "full"))
	var dr := maxf(radius, 6.0) * size_k
	if style != "off":
		var dc := c
		if str(cfg.get("dispersion_color_mode", "crosshair")) == "custom":
			dc = cfg.get("dispersion_color", Color.WHITE)
			dc.a = clampf(dc.a, 0.0, 1.0) * alpha
		_draw_dispersion(canvas, center, dr, dc, maxf(1.0, thickness * 0.85), style)
	var rf := clampf(reload_frac, 0.0, 1.0)
	if bool(cfg.get("reload_arc", true)) and rf > 0.0 and rf < 0.999:
		var rc := Color(1.0, 0.62, 0.22, alpha)
		if str(cfg.get("reload_pos", "ring")) == "ring":
			canvas.draw_arc(center, dr + 8.0 * size_k, -PI * 0.5, -PI * 0.5 + TAU * rf, 48, rc, thickness + 0.5, true)
		else:
			var w := half * 1.4
			var y := center.y + half + 15.0 * size_k
			canvas.draw_line(center + Vector2(-w, y), center + Vector2(w, y), Color(0, 0, 0, 0.45 * alpha), thickness + 2.0, true)
			canvas.draw_line(center + Vector2(-w, y), center + Vector2(-w + 2.0 * w * rf, y), rc, thickness, true)
	if bool(cfg.get("distance", false)) and distance >= 0.0:
		var font := ThemeDB.fallback_font
		var text := "%d m" % int(round(distance))
		var pos := center + Vector2(-30.0, dr + 25.0 * size_k)
		canvas.draw_string(font, pos + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_CENTER, 60, 13, Color(0, 0, 0, 0.55 * alpha))
		canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 60, 13, Color(1, 1, 1, 0.9 * alpha))
