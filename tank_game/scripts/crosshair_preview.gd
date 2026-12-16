extends Control
## Animated live preview of the currently edited reticle. The backdrop is a small real 3D scene
## with a T-34 target; the same Crosshair renderer is used as in battle.

var sniper := false
var _t := 0.0
var _vp: SubViewport = null
var _built := false
var _use_3d := false


func _ready() -> void:
	custom_minimum_size = Vector2(360.0, 230.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_process(true)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		if _vp != null:
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if not _built:
		_build_scene()
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_t += dt
	queue_redraw()


func _build_scene() -> void:
	_built = true
	if not ResourceLoader.exists("res://assets/tanks/t34/t34.glb"):
		return
	_vp = SubViewport.new()
	_vp.size = Vector2i(360, 230)
	_vp.own_world_3d = true
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.075, 0.085, 0.075)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.52)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -32, 0)
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.94, 0.82)
	_vp.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(3, 2.2, 3)
	fill.light_energy = 2.5
	fill.omni_range = 12.0
	fill.light_color = Color(0.72, 0.8, 1.0)
	_vp.add_child(fill)
	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(45, 45)
	floor_m.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.13, 0.12, 0.1)
	fm.roughness = 0.85
	floor_m.material_override = fm
	_vp.add_child(floor_m)
	var target := Tank.new()
	_vp.add_child(target)
	target.setup("t34", 0, "célpont", null, true, {})
	target.set_physics_process(false)
	target.position = Vector3(0, 0.05, 0)
	target.rotation.y = deg_to_rad(18.0)
	for d in target.dust_fx:
		d.emitting = false
	for e in target.exhaust_fx:
		e.emitting = false
	var cam := Camera3D.new()
	cam.fov = 36.0
	_vp.add_child(cam)
	cam.position = Vector3(7.2, 4.4, -10.2)
	cam.look_at(Vector3(0, 1.2, 0))
	cam.current = true
	_use_3d = true


func _draw() -> void:
	var w := size.x
	var h := size.y
	if _use_3d and _vp != null:
		draw_texture_rect(_vp.get_texture(), Rect2(0, 0, w, h), false)
		# Soft dark edge so the reticle stays readable over the render.
		draw_rect(Rect2(0, 0, w, 14), Color(0, 0, 0, 0.25))
		draw_rect(Rect2(0, h - 18, w, 18), Color(0, 0, 0, 0.28))
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.075, 0.085, 0.075, 1.0))
		draw_rect(Rect2(0, h * 0.68, w, h * 0.32), Color(0.13, 0.12, 0.09, 1.0))
		# Stylised fallback target when the 3D model is unavailable.
		var tx := w * 0.5
		var ty := h * 0.56
		draw_colored_polygon(PackedVector2Array([
			Vector2(tx - 92, ty - 8), Vector2(tx + 82, ty - 8), Vector2(tx + 96, ty + 24),
			Vector2(tx - 102, ty + 24),
		]), Color(0.19, 0.22, 0.17, 1.0))
		draw_colored_polygon(PackedVector2Array([
			Vector2(tx - 40, ty - 8), Vector2(tx - 28, ty - 34), Vector2(tx + 22, ty - 34),
			Vector2(tx + 38, ty - 8),
		]), Color(0.22, 0.25, 0.19, 1.0))
		draw_line(Vector2(tx + 20, ty - 22), Vector2(tx + 136, ty - 32), Color(0.16, 0.17, 0.14, 1.0), 5.0)
	var cfg: Dictionary = Game.crosshair_sniper if sniper else Game.crosshair_normal
	var radius := 26.0 + sin(_t * 1.7) * 9.0
	var reload_frac := 1.0 - fposmod(_t * 0.33, 1.0)
	var center := Vector2(w * 0.5, h * 0.5)
	if not _use_3d:
		center = Vector2(w * 0.5, h * 0.5)
	if sniper:
		draw_arc(center, minf(w, h) * 0.43, 0, TAU, 64, Color(0, 0, 0, 0.55), 22.0)
		draw_arc(center, minf(w, h) * 0.43, 0, TAU, 64, Color(0.05, 0.05, 0.05, 0.95), 2.0)
	Crosshair.draw(self, center, radius, reload_frac, cfg.get("color", Color.WHITE), cfg, 120.0)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(12, 20), "Előnézet – %s" % ("mesterlövész" if sniper else "normál nézet"),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.62))
