class_name FX
extends RefCounted
## Procedural visual effects built from GPUParticles3D, lights and tweens.

static var _tex_smoke: Texture2D
static var _tex_soft: Texture2D
static var _tex_spark: Texture2D
static var _mats := {}


static func smoke_texture() -> Texture2D:
	if _tex_smoke:
		return _tex_smoke
	var n := FastNoiseLite.new()
	n.frequency = 0.045
	n.fractal_octaves = 4
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var dx := (x - s * 0.5) / (s * 0.5)
			var dy := (y - s * 0.5) / (s * 0.5)
			var r := sqrt(dx * dx + dy * dy)
			var fall := clampf(1.0 - r, 0.0, 1.0)
			fall = fall * fall * (3.0 - 2.0 * fall)
			var v := n.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf(fall * (0.45 + v * 0.9), 0.0, 1.0)
			var c := 0.75 + v * 0.25
			img.set_pixel(x, y, Color(c, c, c, a))
	_tex_smoke = ImageTexture.create_from_image(img)
	return _tex_smoke


static func soft_texture() -> Texture2D:
	if _tex_soft:
		return _tex_soft
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.7))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_tex_soft = t
	return t


static func _draw_mat(key: String, tex: Texture2D, additive: bool, shaded := false) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if shaded else BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.disable_receive_shadows = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not additive:
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 0.8
	_mats[key] = m
	return m


static func _ramp(points: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for p: Array in points:
		offs.append(p[0])
		cols.append(p[1])
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p: Array in points:
		c.add_point(Vector2(p[0], p[1]))
	var t := CurveTexture.new()
	t.curve = c
	return t


static func particles(amount: int, lifetime: float, pm: ParticleProcessMaterial, mat: Material, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 60, 60))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if "--noparticles" in Game.dbg_args:
		p.visible = false
	return p


static func one_shot(parent: Node, p: GPUParticles3D, pos: Vector3, explosiveness := 0.95) -> GPUParticles3D:
	p.one_shot = true
	p.explosiveness = explosiveness
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


static func flash_light(parent: Node, pos: Vector3, color: Color, energy: float, rng: float, dur: float) -> void:
	if Tank.HEADLESS:
		return
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, dur).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


# ------------------------------------------------------------------ continuous emitters
static func exhaust_emitter() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(-0.4, 1, 0)
	pm.spread = 18.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.8
	pm.gravity = Vector3(0, 0.6, 0)
	pm.damping_min = 0.4
	pm.damping_max = 0.8
	pm.scale_min = 0.6
	pm.scale_max = 1.1
	pm.scale_curve = _curve([[0.0, 0.25], [1.0, 1.0]])
	pm.angle_min = 0
	pm.angle_max = 360
	pm.color_ramp = _ramp([[0.0, Color(0.15, 0.14, 0.13, 0.0)], [0.12, Color(0.18, 0.17, 0.16, 0.45)], [1.0, Color(0.4, 0.38, 0.36, 0.0)]])
	var p := particles(36, 2.2, pm, _draw_mat("smoke_s", smoke_texture(), false), 0.9)
	p.local_coords = false
	return p


static func dust_emitter() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(-1, 0.4, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0, 0.15, 0)
	pm.damping_min = 0.8
	pm.damping_max = 1.4
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.3, 0.1, 0.35)
	pm.scale_min = 1.0
	pm.scale_max = 1.8
	pm.scale_curve = _curve([[0.0, 0.3], [1.0, 1.0]])
	pm.angle_max = 360
	pm.color_ramp = _ramp([[0.0, Color(0.62, 0.54, 0.42, 0.0)], [0.15, Color(0.62, 0.54, 0.42, 0.38)], [1.0, Color(0.7, 0.64, 0.54, 0.0)]])
	var p := particles(40, 2.6, pm, _draw_mat("smoke_s", smoke_texture(), false), 1.8)
	p.local_coords = false
	return p


# ------------------------------------------------------------------ one-shot effects
static func muzzle_flash(parent: Node, mt: Transform3D, muzzle_brake: bool) -> void:
	if Tank.HEADLESS:
		return
	var fwd := mt.basis.x.normalized()
	var pos := mt.origin
	# bright core flash, forward cone
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(1, 0, 0)
	pm.spread = 12.0
	pm.initial_velocity_min = 8.0
	pm.initial_velocity_max = 22.0
	pm.damping_min = 30.0
	pm.damping_max = 45.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.7
	pm.scale_max = 1.6
	pm.scale_curve = _curve([[0.0, 1.0], [1.0, 0.2]])
	pm.color_ramp = _ramp([[0.0, Color(1.0, 0.75, 0.4, 0.8)], [0.3, Color(1.0, 0.45, 0.1, 0.6)], [1.0, Color(0.6, 0.15, 0.02, 0.0)]])
	var p := particles(22, 0.14, pm, _draw_mat("fire_add", soft_texture(), true), 0.85)
	p.local_coords = false
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_transform = Transform3D(mt.basis.orthonormalized(), pos)
	holder.add_child(p)
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = true
	if muzzle_brake:
		# side jets from the double-baffle muzzle brake
		for s: float in [-1.0, 1.0]:
			var pm2: ParticleProcessMaterial = pm.duplicate()
			pm2.direction = Vector3(-0.25, 0, s)
			pm2.spread = 14.0
			var p2 := particles(14, 0.14, pm2, _draw_mat("fire_add", soft_texture(), true), 1.0)
			p2.local_coords = false
			holder.add_child(p2)
			p2.position = Vector3(-0.2, 0, 0)
			p2.one_shot = true
			p2.explosiveness = 1.0
			p2.emitting = true
	# smoke cloud drifting forward
	var sm := ParticleProcessMaterial.new()
	sm.direction = Vector3(1, 0.1, 0)
	sm.spread = 30.0 if not muzzle_brake else 75.0
	sm.initial_velocity_min = 3.0
	sm.initial_velocity_max = 11.0
	sm.damping_min = 4.0
	sm.damping_max = 7.0
	sm.gravity = Vector3(0, 0.35, 0)
	sm.scale_min = 1.0
	sm.scale_max = 2.0
	sm.scale_curve = _curve([[0.0, 0.3], [1.0, 1.0]])
	sm.angle_max = 360
	sm.angular_velocity_min = -30
	sm.angular_velocity_max = 30
	sm.color_ramp = _ramp([[0.0, Color(0.55, 0.52, 0.48, 0.65)], [1.0, Color(0.72, 0.7, 0.66, 0.0)]])
	var ps := particles(28, 3.5, sm, _draw_mat("smoke_s", smoke_texture(), false), 2.2)
	ps.local_coords = false
	holder.add_child(ps)
	ps.one_shot = true
	ps.explosiveness = 0.9
	ps.emitting = true
	flash_light(parent, pos + fwd * 1.0, Color(1.0, 0.65, 0.3), 7.0, 16.0, 0.15)
	var t := holder.get_tree().create_timer(4.0)
	t.timeout.connect(holder.queue_free)


static func ground_blast(parent: Node, pos: Vector3, terrain: Node) -> void:
	if Tank.HEADLESS:
		return
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.25, 0)
	pm.spread = 180.0
	pm.flatness = 0.85
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 9.0
	pm.damping_min = 3.0
	pm.damping_max = 5.0
	pm.gravity = Vector3(0, 0.2, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.5
	pm.scale_min = 1.2
	pm.scale_max = 2.4
	pm.scale_curve = _curve([[0.0, 0.4], [1.0, 1.0]])
	pm.angle_max = 360
	pm.color_ramp = _ramp([[0.0, Color(0.6, 0.53, 0.42, 0.45)], [1.0, Color(0.7, 0.64, 0.55, 0.0)]])
	var p := particles(26, 2.4, pm, _draw_mat("smoke_s", smoke_texture(), false), 2.4)
	var gp := pos
	gp.y = terrain.height_at(pos.x, pos.z) + 0.4
	one_shot(parent, p, gp)


static func sparks(parent: Node, pos: Vector3, normal: Vector3, count := 40, speed := 14.0) -> void:
	if Tank.HEADLESS:
		return
	var pm := ParticleProcessMaterial.new()
	pm.direction = normal
	pm.spread = 60.0
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.08
	pm.scale_max = 0.18
	pm.color_ramp = _ramp([[0.0, Color(1.0, 0.95, 0.7, 1.0)], [0.5, Color(1.0, 0.55, 0.1, 1.0)], [1.0, Color(0.8, 0.2, 0.0, 0.0)]])
	var p := particles(count, 0.7, pm, _draw_mat("fire_add", soft_texture(), true), 0.6)
	p.local_coords = false
	p.trail_enabled = false
	one_shot(parent, p, pos, 1.0)
	flash_light(parent, pos + normal * 0.4, Color(1.0, 0.8, 0.5), 6.0, 7.0, 0.12)


static func impact_smoke(parent: Node, pos: Vector3, color: Color, amount := 16, size := 1.6, life := 2.5) -> void:
	if Tank.HEADLESS:
		return
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 50.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 4.5
	pm.damping_min = 2.0
	pm.damping_max = 3.0
	pm.gravity = Vector3(0, 0.5, 0)
	pm.scale_min = 0.8
	pm.scale_max = 1.6
	pm.scale_curve = _curve([[0.0, 0.3], [1.0, 1.0]])
	pm.angle_max = 360
	var c2 := color
	c2.a = 0.0
	var c1 := color
	c1.a = 0.7
	pm.color_ramp = _ramp([[0.0, c1], [1.0, c2]])
	var p := particles(amount, life, pm, _draw_mat("smoke_s", smoke_texture(), false), size)
	one_shot(parent, p, pos)


static func dirt_hit(parent: Node, pos: Vector3) -> void:
	if Tank.HEADLESS:
		return
	# fountain of earth + dust cloud
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 22.0
	pm.initial_velocity_min = 5.0
	pm.initial_velocity_max = 13.0
	pm.gravity = Vector3(0, -12, 0)
	pm.scale_min = 0.3
	pm.scale_max = 0.8
	pm.angle_max = 360
	pm.color_ramp = _ramp([[0.0, Color(0.32, 0.26, 0.18, 1.0)], [1.0, Color(0.36, 0.3, 0.22, 0.0)]])
	var p := particles(34, 1.4, pm, _draw_mat("smoke_s", smoke_texture(), false), 0.7)
	one_shot(parent, p, pos)
	impact_smoke(parent, pos, Color(0.6, 0.53, 0.42), 14, 2.6, 3.0)


static func penetration(parent: Node, pos: Vector3, normal: Vector3) -> void:
	if Tank.HEADLESS:
		return
	sparks(parent, pos, normal, 55, 18.0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = normal
	pm.spread = 70.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 7.0
	pm.damping_min = 6.0
	pm.damping_max = 9.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.scale_curve = _curve([[0.0, 1.0], [1.0, 0.2]])
	pm.color_ramp = _ramp([[0.0, Color(1.0, 0.85, 0.5, 1.0)], [0.4, Color(1.0, 0.4, 0.05, 0.8)], [1.0, Color(0.3, 0.1, 0.0, 0.0)]])
	var p := particles(18, 0.35, pm, _draw_mat("fire_add", soft_texture(), true), 1.6)
	one_shot(parent, p, pos)
	impact_smoke(parent, pos, Color(0.2, 0.19, 0.18), 14, 2.0, 3.0)
	flash_light(parent, pos + normal * 0.6, Color(1.0, 0.6, 0.25), 14.0, 12.0, 0.25)


static func explosion(parent: Node, pos: Vector3, scale := 1.0) -> void:
	if Tank.HEADLESS:
		return
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 80.0
	pm.initial_velocity_min = 3.0 * scale
	pm.initial_velocity_max = 11.0 * scale
	pm.damping_min = 4.0
	pm.damping_max = 6.0
	pm.gravity = Vector3(0, 2.0, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.0
	pm.scale_min = 1.5
	pm.scale_max = 3.0
	pm.scale_curve = _curve([[0.0, 0.4], [0.3, 1.0], [1.0, 0.6]])
	pm.angle_max = 360
	pm.color_ramp = _ramp([[0.0, Color(1.0, 0.7, 0.35, 0.55)], [0.25, Color(1.0, 0.4, 0.08, 0.45)], [0.6, Color(0.35, 0.12, 0.03, 0.25)], [1.0, Color(0.1, 0.08, 0.07, 0.0)]])
	var p := particles(int(28 * scale), 1.1, pm, _draw_mat("fire_add", soft_texture(), true), 2.0 * scale)
	one_shot(parent, p, pos)
	impact_smoke(parent, pos + Vector3.UP, Color(0.1, 0.09, 0.08), int(30 * scale), 4.0 * scale, 5.0)
	sparks(parent, pos, Vector3.UP, int(70 * scale), 22.0 * scale)
	# debris chunks
	var dm := ParticleProcessMaterial.new()
	dm.direction = Vector3(0, 1, 0)
	dm.spread = 70.0
	dm.initial_velocity_min = 6.0 * scale
	dm.initial_velocity_max = 16.0 * scale
	dm.gravity = Vector3(0, -14, 0)
	dm.scale_min = 0.15
	dm.scale_max = 0.4
	dm.angle_max = 360
	dm.color_ramp = _ramp([[0.0, Color(0.15, 0.13, 0.1, 1)], [1.0, Color(0.15, 0.13, 0.1, 1)]])
	var pd := particles(24, 2.0, dm, _draw_mat("debris", soft_texture(), false), 0.5)
	one_shot(parent, pd, pos)
	flash_light(parent, pos + Vector3.UP, Color(1.0, 0.55, 0.2), 9.0 * scale, 28.0, 0.8)


static func wreck_fire(parent: Node, tank: Node3D) -> Node3D:
	var holder := Node3D.new()
	tank.add_child(holder)
	if Tank.HEADLESS:
		return holder
	holder.position = Vector3(0, 1.6, 0.9)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 12.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 3.5
	pm.gravity = Vector3(0, 1.0, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.6
	pm.scale_min = 0.8
	pm.scale_max = 1.6
	pm.scale_curve = _curve([[0.0, 1.0], [1.0, 0.1]])
	pm.angle_max = 360
	pm.color_ramp = _ramp([[0.0, Color(1.0, 0.8, 0.4, 0.9)], [0.4, Color(1.0, 0.35, 0.05, 0.8)], [1.0, Color(0.2, 0.05, 0.0, 0.0)]])
	var fire := particles(46, 0.9, pm, _draw_mat("fire_add", soft_texture(), true), 1.3)
	fire.local_coords = false
	holder.add_child(fire)
	fire.emitting = true
	var sm := ParticleProcessMaterial.new()
	sm.direction = Vector3(0.15, 1, 0)
	sm.spread = 10.0
	sm.initial_velocity_min = 2.5
	sm.initial_velocity_max = 4.5
	sm.gravity = Vector3(0.4, 0.6, 0)
	sm.scale_min = 1.6
	sm.scale_max = 2.6
	sm.scale_curve = _curve([[0.0, 0.3], [1.0, 1.0]])
	sm.angle_max = 360
	sm.angular_velocity_min = -20
	sm.angular_velocity_max = 20
	sm.color_ramp = _ramp([[0.0, Color(0.08, 0.07, 0.06, 0.0)], [0.08, Color(0.08, 0.07, 0.06, 0.75)], [1.0, Color(0.3, 0.29, 0.28, 0.0)]])
	var smoke := particles(60, 9.0, sm, _draw_mat("smoke_s", smoke_texture(), false), 3.2)
	smoke.local_coords = false
	smoke.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 90, 80))
	holder.add_child(smoke)
	smoke.emitting = true
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.5, 0.18)
	l.light_energy = 3.0
	l.omni_range = 10.0
	holder.add_child(l)
	var tw := l.create_tween().set_loops()
	tw.tween_property(l, "light_energy", 1.8, 0.13)
	tw.tween_property(l, "light_energy", 3.4, 0.17)
	# the fire dies down after a while, the smoke keeps going
	var tw2 := fire.create_tween()
	tw2.tween_interval(25.0)
	tw2.tween_property(fire, "amount_ratio", 0.25, 10.0)
	return holder


static func smoke_trail(node: Node3D) -> void:
	if Tank.HEADLESS:
		return
	var sm := ParticleProcessMaterial.new()
	sm.direction = Vector3(0, 1, 0)
	sm.spread = 20.0
	sm.initial_velocity_min = 0.5
	sm.initial_velocity_max = 1.5
	sm.scale_min = 1.0
	sm.scale_max = 1.8
	sm.angle_max = 360
	sm.color_ramp = _ramp([[0.0, Color(0.1, 0.09, 0.08, 0.7)], [1.0, Color(0.3, 0.3, 0.3, 0.0)]])
	var p := particles(40, 3.0, sm, _draw_mat("smoke_s", smoke_texture(), false), 1.8)
	p.local_coords = false
	node.add_child(p)
	p.emitting = true


static func tracer_mesh() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.06
	cyl.bottom_radius = 0.03
	cyl.height = 9.0
	cyl.radial_segments = 6
	cyl.rings = 1
	if not _mats.has("tracer"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.55, 0.15)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.5, 0.12)
		m.emission_energy_multiplier = 6.0
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mats["tracer"] = m
	cyl.material = _mats["tracer"]
	mi.mesh = cyl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func ricochet_streak(parent: Node, pos: Vector3, normal: Vector3) -> void:
	if Tank.HEADLESS:
		return
	# a short bright glint where the shell skipped off the armour
	var pm := ParticleProcessMaterial.new()
	pm.direction = normal
	pm.spread = 25.0
	pm.initial_velocity_min = 18.0
	pm.initial_velocity_max = 30.0
	pm.gravity = Vector3(0, -4, 0)
	pm.scale_min = 0.05
	pm.scale_max = 0.12
	pm.color_ramp = _ramp([[0.0, Color(0.85, 0.92, 1.0, 1.0)], [1.0, Color(1.0, 0.6, 0.2, 0.0)]])
	var p := particles(16, 0.35, pm, _draw_mat("fire_add", soft_texture(), true), 0.5)
	one_shot(parent, p, pos, 1.0)
	flash_light(parent, pos + normal * 0.3, Color(0.8, 0.9, 1.0), 9.0, 8.0, 0.1)


## Every effect once (one node to free afterwards): played behind a loading screen or the lobby so the
## browser compiles all effect shaders before the battle instead of stuttering at the first shot.
static func prewarm(parent: Node, ground: Vector3, fwd: Vector3, terrain: Node) -> Node3D:
	var p := ground + Vector3.UP * 1.5
	var tmp := Node3D.new()
	parent.add_child(tmp)
	tmp.global_position = p
	muzzle_flash(tmp, Transform3D(Basis(fwd, Vector3.UP, fwd.cross(Vector3.UP)), p), true)
	ground_blast(tmp, ground, terrain)
	sparks(tmp, p, Vector3.UP)
	penetration(tmp, p, Vector3.UP)
	ricochet_streak(tmp, p, Vector3.UP)
	dirt_hit(tmp, ground)
	explosion(tmp, p, 1.0)
	wreck_fire(tmp, tmp)
	smoke_trail(tmp)
	tmp.add_child(tracer_mesh())
	for e: GPUParticles3D in [exhaust_emitter(), dust_emitter()]:
		tmp.add_child(e)
		e.global_position = p
		e.emitting = true
	return tmp