extends Node3D
## Browser only: while the players sit in the lobby, the battlefield is generated and every battle material
## and effect is drawn once behind the lobby screen. WebGL compiles all their shaders here (on a first visit
## that takes ~30 s) instead of on the loading screen, and the battle then adopts the ready-made terrain.

var terrain: Node3D
var done := false
var terrain_ready := false
var quality := -1
var cam: Camera3D


func _ready() -> void:
	name = "Warmup"
	_run()


func _step(frames := 2) -> void:
	for i in frames:
		await get_tree().process_frame


func _run() -> void:
	await get_tree().create_timer(1.5).timeout
	if not is_inside_tree():
		return
	var t0 := Time.get_ticks_msec()
	quality = Game.quality_level()
	load("res://scripts/battle.gd").make_environment(self)
	terrain = Node3D.new()
	terrain.name = "Terrain"
	terrain.set_script(load("res://scripts/terrain.gd"))
	add_child(terrain)
	terrain.generate()
	terrain_ready = true
	await _step()
	if not _alive():
		return
	cam = Camera3D.new()
	cam.far = 2000.0
	add_child(cam)
	cam.current = true
	# one tank of each kind in front of the camera (their battle-lit variants differ from the garage's)
	var base: Vector3 = terrain.BASES[0]
	var spot := base + Vector3(-14, 0, 0)
	spot.y = terrain.height_at(spot.x, spot.z)
	var tanks: Array = []
	for i in 2:
		var t := Tank.new()
		add_child(t)
		t.setup(["tiger", "t34"][i], 0, "warmup", self)
		t.process_mode = Node.PROCESS_MODE_DISABLED
		var p: Vector3 = spot + Vector3(10.0 + i * 4.0, 0, -3.0 + i * 6.0)
		p.y = terrain.height_at(p.x, p.z)
		t.global_position = p
		tanks.append(t)
	# look around from the spawn and from the village / hill: every batched material gets drawn once
	var views: Array = [spot, Vector3(0, 0, 0), Vector3(0, 0, 120), Vector3(0, 0, -120), terrain.BASES[1] + Vector3(14, 0, 0)]
	for v: Vector3 in views:
		for k in 6:
			var yaw := k * TAU / 6.0
			var from: Vector3 = v + Vector3.UP * (terrain.height_at(v.x, v.z) - v.y + 4.0)
			cam.global_position = from
			cam.look_at(from + Vector3(cos(yaw), -0.18, sin(yaw)), Vector3.UP)
			await _step()
			if not _alive():
				return
	# then every effect next to the tanks - one at a time, so no single frame freezes the page for long
	cam.global_position = spot + Vector3(0, 3.5, 0)
	cam.look_at(tanks[0].global_position + Vector3.UP, Vector3.UP)
	var fwd: Vector3 = ((tanks[0].global_position - spot) * Vector3(1, 0, 1)).normalized()
	var ground: Vector3 = tanks[0].global_position - fwd * 3.0
	var p := ground + Vector3.UP * 1.5
	var holder := Node3D.new()
	add_child(holder)
	var steps: Array[Callable] = [
		func(): FX.muzzle_flash(holder, Transform3D(Basis(fwd, Vector3.UP, fwd.cross(Vector3.UP)), p), true),
		func(): FX.ground_blast(holder, ground, terrain),
		func(): FX.sparks(holder, p, Vector3.UP),
		func(): FX.penetration(holder, p, Vector3.UP),
		func(): FX.ricochet_streak(holder, p, Vector3.UP),
		func(): FX.dirt_hit(holder, ground),
		func(): FX.explosion(holder, p, 1.0),
		func(): FX.wreck_fire(holder, holder),
		func(): FX.smoke_trail(holder),
		func(): holder.add_child(FX.tracer_mesh()),
		func():
			for e: GPUParticles3D in [FX.exhaust_emitter(), FX.dust_emitter()]:
				holder.add_child(e)
				e.global_position = p
				e.emitting = true,
	]
	for s in steps:
		s.call()
		await _step(3)
		if not _alive():
			return
	holder.queue_free()
	for t: Tank in tanks:
		t.queue_free()
	cam.queue_free()
	# keep only the terrain (hidden) for the battle; drop sky and sun so they do not leak into other scenes
	for c in get_children():
		if c is WorldEnvironment or c is DirectionalLight3D:
			c.queue_free()
	terrain.visible = false
	done = true
	print("warmup %d ms" % (Time.get_ticks_msec() - t0))


## The battle takes the generated terrain if it is ready and was made for the current quality setting.
func _alive() -> bool:
	return is_inside_tree() and terrain != null and not is_queued_for_deletion()


func take_terrain() -> Node3D:
	if not terrain_ready or quality != Game.quality_level() or terrain == null:
		return null
	var t := terrain
	terrain = null
	remove_child(t)
	t.visible = true
	return t
