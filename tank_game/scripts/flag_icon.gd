extends Control
## Small nation icon for lobby rows and list entries. Neutral, modern flag colours.

var nation_id := "de"


func _init(p_nation := "de") -> void:
	nation_id = p_nation
	custom_minimum_size = Vector2(30.0, 20.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if nation_id == "su":
		draw_rect(r, Color(0.72, 0.09, 0.08))
		draw_rect(r, Color(0.95, 0.78, 0.22), false, 1.0)
		# Five-point star.
		var pts := PackedVector2Array()
		var c := r.position + r.size * Vector2(0.5, 0.5)
		var outer := minf(r.size.x, r.size.y) * 0.33
		for i in 10:
			var ang := -PI * 0.5 + TAU * float(i) / 10.0
			var rr := outer if i % 2 == 0 else outer * 0.43
			pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
		draw_colored_polygon(pts, Color(1.0, 0.86, 0.32))
	else:
		var h := r.size.y / 3.0
		draw_rect(Rect2(r.position, Vector2(r.size.x, h)), Color(0.06, 0.06, 0.06))
		draw_rect(Rect2(r.position + Vector2(0, h), Vector2(r.size.x, h)), Color(0.72, 0.1, 0.1))
		draw_rect(Rect2(r.position + Vector2(0, h * 2.0), Vector2(r.size.x, h)), Color(0.95, 0.75, 0.22))
		draw_rect(r, Color(1, 1, 1, 0.18), false, 1.0)
