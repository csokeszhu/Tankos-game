class_name FX
extends RefCounted
## Procedural visual effects built from GPUParticles3D, lights and tweens.

static var _tex_smoke: Texture2D
static var _tex_soft: Texture2D
static var _tex_spark: Texture2D
static var _mats := {}


## The battle/lobby scene that owns the effect nodes is tagged with this group.
static func _pool_for(parent: Node) -> FXPool:
	var n: Node = parent
	while n != null:
		if n.is_in_group("fx_host"):
			var pool := n.get_node_or_null("FXPool") as FXPool
			if pool == null:
				pool = FXPool.new()
				pool.name = "FXPool"
				n.add_child(pool)
			return pool
		n = n.get_parent()
	# Fallback for unusual callers (should not happen in the game): the caller's scene owns the pool.
	var fallback := parent.get_node_or_null("FXPool") as FXPool
	if fallback == null:
		fallback = FXPool.new()
		fallback.name = "FXPool"
		parent.add_child(fallback)
	return fallback


static func cancel_active(host: Node) -> void:
	if host == null or not is_instance_valid(host):
		return
	var pool := host.get_node_or_null("FXPool") as FXPool
	if pool != null:
		pool.cancel_all()


static func _start_pooled(p: GPUParticles3D) -> GPUParticles3D:
	p.restart()
	p.emitting = true
	return p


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


static func flash_light(parent: Node, pos: Vector3, color: Color, energy: float, rng: float, dur: float) -> void:
	if Tank.HEADLESS:
		return
	if not _sphere_in_view(parent, pos, rng):
		return
	_pool_for(parent).flash_light(pos, color, energy, rng, dur)


## True when the light's influence sphere can touch the camera frustum. A light that cannot
## reach any visible surface is skipped without changing the rendered image.
static func _sphere_in_view(parent: Node, pos: Vector3, radius: float) -> bool:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return true
	var vp := parent.get_viewport()
	if vp == null:
		return true
	var cam := vp.get_camera_3d()
	if cam == null:
		return true
	for plane: Plane in cam.get_frustum():
		# Godot's camera frustum planes point to the outside of the frustum.
		if plane.distance_to(pos) > radius:
			return false
	return true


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
	var pool := _pool_for(parent)
	var fwd := mt.basis.x.normalized()
	var pos := mt.origin
	var xf := Transform3D(mt.basis.orthonormalized(), pos)
	# bright core flash, forward cone
	var p := pool.acquire_particle("muzzle_core")
	if p == null:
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
		p = particles(22, 0.14, pm, _draw_mat("fire_add", soft_texture(), true), 0.85)
		p.local_coords = false
		p.one_shot = true
		p.explosiveness = 1.0
		p = pool.adopt_particle("muzzle_core", p)
	p.global_transform = xf
	_start_pooled(p)
	if muzzle_brake:
		# side jets from the double-baffle muzzle brake
		for s: float in [-1.0, 1.0]:
			var key := "muzzle_jet_L" if s < 0.0 else "muzzle_jet_R"
			var p2 := pool.acquire_particle(key)
			if p2 == null:
				var pm2 := ParticleProcessMaterial.new()
				pm2.direction = Vector3(-0.25, 0, s)
				pm2.spread = 14.0
				pm2.initial_velocity_min = 8.0
				pm2.initial_velocity_max = 22.0
				pm2.damping_min = 30.0
				pm2.damping_max = 45.0
				pm2.gravity = Vector3.ZERO
				pm2.scale_min = 0.7
				pm2.scale_max = 1.6
				pm2.scale_curve = _curve([[0.0, 1.0], [1.0, 0.2]])
				pm2.color_ramp = _ramp([[0.0, Color(1.0, 0.75, 0.4, 0.8)], [0.3, Color(1.0, 0.45, 0.1, 0.6)], [1.0, Color(0.6, 0.15, 0.02, 0.0)]])
				p2 = particles(14, 0.14, pm2, _draw_mat("fire_add", soft_texture(), true), 1.0)
				p2.local_coords = false
				p2.one_shot = true
				p2.explosiveness = 1.0
				p2 = pool.adopt_particle(key, p2)
			p2.global_transform = xf * Transform3D(Basis(), Vector3(-0.2, 0, 0))
			_start_pooled(p2)
	# smoke cloud drifting forward
	var smoke_key := "muzzle_smoke_brake" if muzzle_brake else "muzzle_smoke"
	var ps := pool.acquire_particle(smoke_key)
	if ps == null:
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
		ps = particles(28, 3.5, sm, _draw_mat("smoke_s", smoke_texture(), false), 2.2)
		ps.local_coords = false
		ps.one_shot = true
		ps.explosiveness = 0.9
		ps = pool.adopt_particle(smoke_key, ps)
	ps.global_transform = xf
	_start_pooled(ps)
	flash_light(parent, pos + fwd * 1.0, Color(1.0, 0.65, 0.3), 7.0, 16.0, 0.15)


static func ground_blast(parent: Node, pos: Vector3, terrain: Node) -> void:
	if Tank.HEADLESS:
		return
	var pool := _pool_for(parent)
	var p := pool.acquire_particle("ground_blast")
	if p == null:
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
		p = particles(26, 2.4, pm, _draw_mat("smoke_s", smoke_texture(), false), 2.4)
		p.one_shot = true
		p.explosiveness = 0.95
		p = pool.adopt_particle("ground_blast", p)
	var gp := pos
	gp.y = terrain.height_at(pos.x, pos.z) + 0.4
	p.global_transform = Transform3D(Basis.IDENTITY, gp)
	_start_pooled(p)


static func sparks(parent: Node, pos: Vector3, normal: Vector3, count := 40, speed := 14.0) -> void:
	if Tank.HEADLESS:
		return
	var pool := _pool_for(parent)
	var key := "sparks_%d_%.2f" % [count, speed]
	var p := pool.acquire_particle(key)
	if p == null:
		var pm := ParticleProcessMaterial.new()
		pm.direction = normal
		pm.spread = 60.0
		pm.initial_velocity_min = speed * 0.4
		pm.initial_velocity_max = speed
		pm.gravity = Vector3(0, -9.8, 0)
		pm.scale_min = 0.08
		pm.scale_max = 0.18
		pm.color_ramp = _ramp([[0.0, Color(1.0, 0.95, 0.7, 1.0)], [0.5, Color(1.0, 0.55, 0.1, 1.0)], [1.0, Color(0.8, 0.2, 0.0, 0.0)]])
		p = particles(count, 0.7, pm, _draw_mat("fire_add", soft_texture(), true), 0.6)
		p.local_coords = false
		p.trail_enabled = false
		p.one_shot = true
		p.explosiveness = 1.0
		p = pool.adopt_particle(key, p)
	p.process_material.direction = normal
	p.global_transform = Transform3D(Basis.IDENTITY, pos)
	_start_pooled(p)
	flash_light(parent, pos + normal * 0.4, Color(1.0, 0.8, 0.5), 6.0, 7.0, 0.12)


static func impact_smoke(parent: Node, pos: Vector3, color: Color, amount := 16, size := 1.6, life := 2.5) -> void:
	if Tank.HEADLESS:
		return
	var pool := _pool_for(parent)
	var key := "impact_%s_%d_%.2f_%.2f" % [color.to_html(true), amount, size, life]
	var p := pool.acquire_particle(key)
	if p == null:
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
		p = particles(amount, life, pm, _draw_mat("smoke_s", smoke_texture(), false), size)
		p.one_shot = true
		p.explosiveness = 0.95
		p = pool.adopt_particle(key, p)
	p.global_transform = Transform3D(Basis.IDENTITY, pos)
	_start_pooled(p)


static func dirt_hit(parent: Node, pos: Vector3) -> void:
	if Tank.HEADLESS:
		return
	# fountain of earth + dust cloud
	var pool := _pool_for(parent)
	var p := pool.acquire_particle("dirt_hit")
	if p == null:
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
		p = particles(34, 1.4, pm, _draw_mat("smoke_s", smoke_texture(), false), 0.7)
		p.one_shot = true
		p.explosiveness = 0.95
		p = pool.adopt_particle("dirt_hit", p)
	p.global_transform = Transform3D(Basis.IDENTITY, pos)
	_start_pooled(p)
	impact_smoke(parent, pos, Color(0.6, 0.53, 0.42), 14, 2.6, 3.0)


static func penetration(parent: Node, pos: Vector3, normal: Vector3) -> void:
	if Tank.HEADLESS:
		return
	sparks(parent, pos, normal, 55, 18.0)
	var pool := _pool_for(parent)
	var p := pool.acquire_particle("penetration")
	if p == null:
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
		p = particles(18, 0.35, pm, _draw_mat("fire_add", soft_texture(), true), 1.6)
		p.one_shot = true
		p.explosiveness = 0.95
		p = pool.adopt_particle("penetration", p)
	p.process_material.direction = normal
	p.global_transform = Transform3D(Basis.IDENTITY, pos)
	_start_pooled(p)
	impact_smoke(parent, pos, Color(0.2, 0.19, 0.18), 14, 2.0, 3.0)
	flash_light(parent, pos + normal * 0.6, Color(1.0, 0.6, 0.25), 14.0, 12.0, 0.25)


static func explosion(parent: Node, pos: Vector3, scale := 1.0) -> void:
	if Tank.HEADLESS:
		return
	var pool := _pool_for(parent)
	var fire_key := "explosion_fire_%.2f" % scale
	var p := pool.acquire_particle(fire_key)
	if p == null:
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
		p = particles(int(28 * scale), 1.1, pm, _draw_mat("fire_add", soft_texture(), true), 2.0 * scale)
		p.one_shot = true
		p.explosiveness = 0.95
		p = pool.adopt_particle(fire_key, p)
	p.global_transform = Transform3D(Basis.IDENTITY, pos)
	_start_pooled(p)
	impact_smoke(parent, pos + Vector3.UP, Color(0.1, 0.09, 0.08), int(30 * scale), 4.0 * scale, 5.0)
	sparks(parent, pos, Vector3.UP, int(70 * scale), 22.0 * scale)
	# debris chunks
	var debris_key := "explosion_debris_%.2f" % scale
	var pd := pool.acquire_particle(debris_key)
	if pd == null:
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
		pd = particles(24, 2.0, dm, _draw_mat("debris", soft_texture(), false), 0.5)
		pd.one_shot = true
		pd.explosiveness = 0.95
		pd = pool.adopt_particle(debris_key, pd)
	pd.global_transform = Transform3D(Basis.IDENTITY, pos)
	_start_pooled(pd)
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
	var pool := _pool_for(parent)
	var p := pool.acquire_particle("ricochet_streak")
	if p == null:
		var pm := ParticleProcessMaterial.new()
		pm.direction = normal
		pm.spread = 25.0
		pm.initial_velocity_min = 18.0
		pm.initial_velocity_max = 30.0
		pm.gravity = Vector3(0, -4, 0)
		pm.scale_min = 0.05
		pm.scale_max = 0.12
		pm.color_ramp = _ramp([[0.0, Color(0.85, 0.92, 1.0, 1.0)], [1.0, Color(1.0, 0.6, 0.2, 0.0)]])
		p = particles(16, 0.35, pm, _draw_mat("fire_add", soft_texture(), true), 0.5)
		p.one_shot = true
		p.explosiveness = 1.0
		p = pool.adopt_particle("ricochet_streak", p)
	p.process_material.direction = normal
	p.global_transform = Transform3D(Basis.IDENTITY, pos)
	_start_pooled(p)
	flash_light(parent, pos + normal * 0.3, Color(0.8, 0.9, 1.0), 9.0, 8.0, 0.1)


## Every effect variant used in battle, once each. The lobby warm-up plays these one at a time
## behind its UI, the battle loading screen plays them together; both use this same list so a
## newly added effect cannot silently miss the browser shader warm-up.
static func warm_steps(holder: Node, ground: Vector3, fwd: Vector3, terrain: Node) -> Array[Callable]:
	var p := ground + Vector3.UP * 1.5
	var xf := Transform3D(Basis(fwd, Vector3.UP, fwd.cross(Vector3.UP)), p)
	var steps: Array[Callable] = [
		func(): muzzle_flash(holder, xf, true),
		func(): muzzle_flash(holder, xf, false),
		func(): ground_blast(holder, ground, terrain),
		func(): sparks(holder, p, Vector3.UP),
		func(): penetration(holder, p, Vector3.UP),
		func(): ricochet_streak(holder, p, Vector3.UP),
		func(): dirt_hit(holder, ground),
		func(): explosion(holder, p, 1.0),
		func(): explosion(holder, p, 1.8),
		func(): wreck_fire(holder, holder),
		func(): smoke_trail(holder),
		func(): holder.add_child(tracer_mesh()),
		func():
			for e: GPUParticles3D in [exhaust_emitter(), dust_emitter()]:
				holder.add_child(e)
				e.global_position = p
				e.emitting = true,
	]
	return steps


## Every effect once (one node to free afterwards): played behind a loading screen or the lobby so the
## browser compiles all effect shaders before the battle instead of stuttering at the first shot.
static func prewarm(parent: Node, ground: Vector3, fwd: Vector3, terrain: Node) -> Node3D:
	var p := ground + Vector3.UP * 1.5
	var tmp := Node3D.new()
	parent.add_child(tmp)
	tmp.global_position = p
	for step in warm_steps(tmp, ground, fwd, terrain):
		step.call()
	return tmp
