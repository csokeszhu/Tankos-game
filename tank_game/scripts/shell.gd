class_name Shell
extends Node3D
## Armour-piercing shell: ballistic flight, ray-cast collisions, WoT-style penetration model.
## Authoritative shells (single-player / host) resolve hits and broadcast them; cosmetic shells
## (multiplayer clients) only fly and disappear - effects come from the host's events.
##
## Ricochet ("pattanás") depends on the armour: above 70 degrees the shell always bounces unless it
## overmatches the plate (caliber > 3x armour). Below that there is an armour-dependent band where a
## bounce becomes more and more likely - thick plates relative to the caliber start deflecting shells
## from ~55 degrees, thin plates only near 70. Hitting 2x-overmatched plates raises the angle to 80.

const GRAVITY := 9.81
const RICOCHET_ANGLE := 70.0
const NORMALIZATION := 5.0

var shooter: Tank
var vel := Vector3.ZERO
var pen := 150.0
var damage := 200.0
var caliber := 88.0
var life := 0.0
var ricochets := 0
var battle: Node
var tracer: MeshInstance3D
var exclude: Array[RID] = []
var whizzed := false
var travelled := 0.0
var cosmetic := false
var key := ""
var _query := PhysicsRayQueryParameters3D.new()


func setup(p_shooter: Tank, pos: Vector3, p_vel: Vector3, p_battle: Node) -> void:
	shooter = p_shooter
	battle = p_battle
	vel = p_vel
	pen = p_shooter.spec.pen
	damage = p_shooter.spec.damage
	caliber = p_shooter.spec.caliber
	for b: Node in p_shooter.armor_bodies:
		exclude.append(b.get_rid())
	exclude.append(p_shooter.get_rid())
	_query.collision_mask = Tank.LAYER_TERRAIN | Tank.LAYER_OBSTACLE | Tank.LAYER_ARMOR
	_query.exclude = exclude
	tracer = FX.tracer_mesh()
	add_child(tracer)
	global_position = pos
	_orient()


static func ricochet_chance(angle_deg: float, armor: float, cal: float) -> float:
	if cal > armor * 3.0:
		return 0.0
	var limit := RICOCHET_ANGLE
	if cal > armor * 2.0:
		limit = 80.0
	if angle_deg >= limit:
		return 1.0
	var ratio := clampf(armor / cal, 0.0, 1.3)
	var start := limit - 12.0 * ratio
	if angle_deg <= start:
		return 0.0
	var t := (angle_deg - start) / maxf(limit - start, 0.001)
	return t * t


func _orient() -> void:
	if vel.length() < 0.01:
		return
	var d := vel.normalized()
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	look_at(global_position + d, up)
	var L := clampf(travelled, 0.3, 9.0)
	tracer.rotation = Vector3(-PI / 2.0, 0, 0)
	tracer.scale = Vector3(1, L / 9.0, 1)
	tracer.position = Vector3(0, 0, L * 0.5)


func _physics_process(dt: float) -> void:
	life += dt
	if life > 3.0:
		queue_free()
		return
	var from := global_position
	vel.y -= GRAVITY * dt
	var to := from + vel * dt
	_query.from = from
	_query.to = to
	var res := get_world_3d().direct_space_state.intersect_ray(_query)
	# near-miss "whizz" for the local player
	if not whizzed and battle.player and battle.player.alive and shooter != battle.player:
		var pp: Vector3 = battle.player.global_position + Vector3.UP * 1.8
		var seg := to - from
		var t := clampf((pp - from).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
		if (from + seg * t).distance_to(pp) < 6.0:
			whizzed = true
			Sounds.play3d(battle, "whizz", from + seg * t, -4.0, randf_range(0.9, 1.2), 60.0)
	if res.is_empty():
		travelled += from.distance_to(to)
		global_position = to
		_orient()
		return
	if cosmetic:
		# visual only: stop here, the host's event plays the impact
		global_position = res.position
		set_physics_process(false)
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_callback(queue_free)
		return
	_hit(res, vel.normalized())


static func play_hit_fx(parent: Node, result: String, pos: Vector3, normal: Vector3) -> void:
	match result:
		"pen":
			FX.penetration(parent, pos, normal)
			Sounds.play3d(parent, "pen", pos, 2.0, randf_range(0.9, 1.1), 500.0)
		"nopen":
			FX.sparks(parent, pos, normal, 45, 15.0)
			Sounds.play3d(parent, "nonpen", pos, 0.0, randf_range(0.9, 1.1), 400.0)
		"ricochet":
			FX.sparks(parent, pos, normal, 34, 13.0)
			FX.ricochet_streak(parent, pos, normal)
			Sounds.play3d(parent, "ricochet", pos, 1.0, randf_range(0.9, 1.15), 450.0)


static func play_ground_fx(parent: Node, pos: Vector3) -> void:
	FX.dirt_hit(parent, pos)
	Sounds.play3d(parent, "ground", pos, -2.0, randf_range(0.85, 1.1), 350.0)


func _hit(res: Dictionary, dir: Vector3) -> void:
	var pos: Vector3 = res.position
	var normal: Vector3 = res.normal
	var col: Object = res.collider
	if col and col.has_meta("tank"):
		var tank: Tank = col.get_meta("tank")
		var part: String = col.get_meta("part")
		if not tank.alive:
			FX.sparks(battle, pos, normal, 20, 8.0)
			Sounds.play3d(battle, "nonpen", pos, -6.0, 0.8, 300.0)
			Net.send_event("wreck", [key, pos, normal])
			queue_free()
			return
		var arm := tank.armor_at(part, normal, pos)
		var cosang := clampf(-dir.dot(normal), 0.0, 1.0)
		var ang := rad_to_deg(acos(cosang))
		var nominal: float = arm.armor
		var result := ""
		var dealt := 0.0
		if ricochets == 0 and randf() < ricochet_chance(ang, nominal, caliber):
			result = "ricochet"
		else:
			var a := maxf(0.0, ang - NORMALIZATION)
			var eff := nominal / maxf(cos(deg_to_rad(a)), 0.12)
			var roll := pen * randf_range(0.75, 1.25)
			if roll >= eff:
				result = "pen"
				dealt = round(damage * randf_range(0.75, 1.25))
			else:
				result = "nopen"
		var new_vel := Vector3.ZERO
		if result == "ricochet":
			new_vel = vel.bounce(normal) * 0.75
		Net.send_event("hit", [key, pos, normal, result, tank.idx, dealt, arm.zone, part, shooter.idx, new_vel])
		if arm.track and result != "ricochet" and randf() < 0.7:
			tank.break_track()
			battle.on_track_broken(tank, shooter)
		battle.on_shell_result(shooter, tank, result, dealt, arm.zone, part)
		play_hit_fx(battle, result, pos, normal)
		match result:
			"pen":
				tank.apply_damage(dealt, shooter)
				queue_free()
			"nopen":
				queue_free()
			"ricochet":
				# the deflected shell keeps flying (and can still hit something else)
				ricochets += 1
				vel = new_vel
				pen *= 0.75
				global_position = pos + normal * 0.08
				exclude.append(col.get_rid())
				_orient()
	else:
		if col and col.has_method("on_shell_hit"):
			col.on_shell_hit(pos, dir)
		Net.send_event("ground", [key, pos])
		play_ground_fx(battle, pos)
		queue_free()
