extends Control
## Small side-view tank drawing for research cards and other list entries.

var tank_id := "tiger"


func _init(p_tank := "tiger") -> void:
	tank_id = p_tank
	custom_minimum_size = Vector2(72.0, 42.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var w := size.x
	var h := size.y
	var base: Dictionary = Game.TANK_BASE.get(tank_id, {})
	var nation := str(base.get("nation_id", "de"))
	var body := Color(0.43, 0.48, 0.42) if nation == "de" else Color(0.42, 0.45, 0.25)
	var dark := body.darkened(0.35)
	var light := body.lightened(0.18)
	var special := bool(base.get("special", false))
	if special:
		body = Color(0.55, 0.47, 0.27)
		dark = Color(0.34, 0.27, 0.14)
		light = Color(0.7, 0.6, 0.36)
	var size_by_tank := {
		"pz1": 0.78, "pz2": 0.84, "pz3": 0.94, "tiger": 1.05,
		"t26": 0.82, "bt5": 0.88, "t28": 1.08, "t34": 0.98,
	}
	var barrel_by_tank := {
		"pz1": 0.35, "pz2": 0.52, "pz3": 0.75, "tiger": 0.92,
		"t26": 0.48, "bt5": 0.58, "t28": 0.78, "t34": 0.88,
	}
	var k := float(size_by_tank.get(tank_id, 0.9))
	var length := w * 0.7 * k
	var cx := w * 0.46
	var ground := h - 6.0
	var hull_h := h * 0.26
	var hull_top := ground - hull_h - 8.0
	var hull := PackedVector2Array([
		Vector2(cx - length * 0.5, ground - 9.0),
		Vector2(cx - length * 0.42, hull_top),
		Vector2(cx + length * 0.42, hull_top),
		Vector2(cx + length * 0.5, ground - 9.0),
	])
	draw_colored_polygon(hull, body)
	# Track band and road wheels.
	draw_rect(Rect2(cx - length * 0.5, ground - 10.0, length, 9.0), dark)
	for i in 5:
		draw_circle(Vector2(cx - length * 0.38 + i * length * 0.19, ground - 5.5), 2.6, light)
	# Turret and gun.
	var turret_center := Vector2(cx - length * 0.08, hull_top - h * 0.06)
	var turret_w := length * 0.38
	var turret_h := h * 0.2
	var turret := PackedVector2Array([
		Vector2(turret_center.x - turret_w * 0.5, hull_top + 1.0),
		Vector2(turret_center.x - turret_w * 0.33, turret_center.y - turret_h * 0.5),
		Vector2(turret_center.x + turret_w * 0.32, turret_center.y - turret_h * 0.5),
		Vector2(turret_center.x + turret_w * 0.5, hull_top + 1.0),
	])
	draw_colored_polygon(turret, light)
	draw_line(Vector2(turret_center.x + turret_w * 0.28, turret_center.y),
		Vector2(cx + length * 0.5 + w * float(barrel_by_tank.get(tank_id, 0.55)), turret_center.y),
		light, 2.4, true)
	# A tiny tier mark in the corner so the card's drawing and number agree.
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(2, h - 2), Game.tank_tier_label(tank_id), HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
		UIStyle.GOLD if special else UIStyle.MUTED)
