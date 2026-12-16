extends RefCounted
## Bot driver/gunner: lane advance, team-shared spotting, engagement behaviour per tank type,
## base capture and defence, unstuck logic, aim error that tightens with difficulty.

var tank: Tank
var battle: Node
var lane := 0
var path := PackedVector2Array()
var path_i := 0
var repath := 0.0
var goal := Vector3.ZERO
var target: Tank = null
var target_time := 0.0
var think := 0.0
var stuck := 0.0
var reverse := 0.0
var reverse_steer := 0.0
var aim_err := Vector3.ZERO
var aim_err_t := 0.0
var strafe := 1.0
var strafe_t := 0.0
var hold_pos := Vector3.ZERO
var mode := "advance"


func _init(p_tank: Tank, p_battle: Node, p_lane: int) -> void:
	tank = p_tank
	battle = p_battle
	lane = p_lane
	think = randf_range(0.0, 0.5)


func _lane_points() -> Array:
	var s := 1.0 if tank.team == 0 else -1.0
	var pts: Array
	match lane:
		0:
			pts = [Vector3(-200, 0, -140), Vector3(-90, 0, -210), Vector3(40, 0, -215), Vector3(170, 0, -150), Vector3(260, 0, -50)]
		1:
			pts = [Vector3(-170, 0, -20), Vector3(-60, 0, -30), Vector3(10, 0, -10), Vector3(90, 0, 10), Vector3(200, 0, 0)]
		_:
			pts = [Vector3(-220, 0, 110), Vector3(-110, 0, 160), Vector3(20, 0, 168), Vector3(140, 0, 150), Vector3(250, 0, 80)]
	var out: Array = []
	for p: Vector3 in pts:
		out.append(Vector3(p.x * s, 0, p.z))
	out.append(battle.terrain.BASES[1 - tank.team])
	return out


func _choose_goal() -> void:
	var tr: Node = battle.terrain
	var my_base: Vector3 = tr.BASES[tank.team]
	var enemy_base: Vector3 = tr.BASES[1 - tank.team]
	# defend if our base is being captured
	if battle.capture[tank.team] > 12.0 and tank.global_position.distance_to(my_base) < 260.0:
		mode = "defend"
		goal = my_base
		return
	if target and is_instance_valid(target) and target.alive:
		var d := tank.global_position.distance_to(target.global_position)
		var engage := 170.0
		match str(tank.spec.get("role", "medium")):
			"heavy":
				engage = 230.0
			"scout":
				engage = 280.0
		if d > engage:
			mode = "close_in"
			goal = target.global_position
		else:
			mode = "engage"
		return
	if tank.global_position.distance_to(enemy_base) < 60.0 or battle.alive_count(1 - tank.team) == 0:
		mode = "capture"
		goal = enemy_base
		return
	mode = "advance"
	var pts := _lane_points()
	# pick the first lane point we have not passed yet (progress measured along the enemy direction)
	var s := 1.0 if tank.team == 0 else -1.0
	var px := tank.global_position.x * s
	for p: Vector3 in pts:
		if p.x * s > px + 25.0:
			goal = p
			return
	goal = enemy_base


func _pick_target() -> void:
	var best: Tank = null
	var bd := 1e9
	for e: Tank in battle.tanks:
		if e.team == tank.team or not e.alive:
			continue
		if not battle.is_spotted(e, tank.team):
			continue
		var d := tank.global_position.distance_to(e.global_position)
		if d > 520.0:
			continue
		# prefer targets we can actually see; also prefer damaged ones
		var score := d * (0.6 if e.hp < e.max_hp * 0.4 else 1.0)
		if not tank.can_see_point(e.global_position + Vector3.UP * 1.8):
			score += 250.0
		if score < bd:
			bd = score
			best = e
	if best != target:
		target = best
		target_time = 0.0


func update(t: Tank, dt: float) -> void:
	think -= dt
	target_time += dt
	if think <= 0.0:
		think = 0.35
		_pick_target()
		_choose_goal()
	_drive(dt)
	_gun(dt)


# ------------------------------------------------------------------ driving
func _drive(dt: float) -> void:
	var p := tank.global_position
	if reverse > 0.0:
		reverse -= dt
		tank.in_throttle = -1.0
		tank.in_steer = reverse_steer
		return
	var dest := goal
	var throttle := 1.0
	if mode == "engage" and target:
		var to_t := target.global_position - p
		to_t.y = 0
		var dist := to_t.length()
		var role := str(tank.spec.get("role", "medium"))
		if role == "heavy":
			# stop and angle the hull ~25-30 degrees towards the enemy
			var want := atan2(-to_t.x, -to_t.z) + deg_to_rad(28.0) * strafe
			var diff := wrapf(want - tank.rotation.y, -PI, PI)
			tank.in_steer = clampf(diff * 2.0, -1.0, 1.0)
			tank.in_throttle = 0.0 if dist > 90.0 else -0.4
			strafe_t -= dt
			if strafe_t <= 0.0:
				strafe_t = randf_range(6.0, 12.0)
				strafe = -strafe
			_unstuck(dt, 0.0)
			return
		elif role == "scout":
			# Fast scout: stay at long range, keep moving and disengage when crowded.
			strafe_t -= dt
			if strafe_t <= 0.0:
				strafe_t = randf_range(3.0, 6.0)
				strafe = -strafe if randf() < 0.5 else strafe
			var side := Vector3(-to_t.z, 0, to_t.x).normalized() * strafe
			var radial := to_t.normalized() * (1.0 if dist > 240.0 else (-1.0 if dist < 130.0 else 0.2))
			dest = p + (side * 0.8 + radial).normalized() * 50.0
			throttle = 1.0
			var tr: Node = battle.terrain
			if absf(dest.x) > tr.PLAY - 20.0 or absf(dest.z) > tr.PLAY - 20.0:
				strafe = -strafe
		else:
			# Medium: keep moving, circle at medium range, flank the side
			strafe_t -= dt
			if strafe_t <= 0.0:
				strafe_t = randf_range(4.0, 8.0)
				strafe = -strafe if randf() < 0.5 else strafe
			var side := Vector3(-to_t.z, 0, to_t.x).normalized() * strafe
			var radial := to_t.normalized() * (1.0 if dist > 140.0 else (-0.6 if dist < 80.0 else 0.0))
			dest = p + (side + radial).normalized() * 40.0
			throttle = 0.8
			var tr: Node = battle.terrain
			if absf(dest.x) > tr.PLAY - 20.0 or absf(dest.z) > tr.PLAY - 20.0:
				strafe = -strafe
	elif mode == "capture" or mode == "defend":
		var b := goal
		if p.distance_to(b) < 15.0:
			tank.in_throttle = 0.0
			tank.in_steer = 0.0
			return
	# path following
	repath -= dt
	if repath <= 0.0 or path_i >= path.size():
		repath = 3.0 + randf()
		path = battle.terrain.find_path(p, dest)
		path_i = 1 if path.size() > 1 else 0
	var wp := Vector3(dest.x, 0, dest.z)
	if path_i < path.size():
		var w := path[path_i]
		wp = Vector3(w.x, 0, w.y)
		if Vector2(p.x, p.z).distance_to(w) < 11.0:
			path_i += 1
	var to := wp - p
	to.y = 0
	var want := atan2(-to.x, -to.z)
	var diff := wrapf(want - tank.rotation.y, -PI, PI)
	tank.in_steer = clampf(diff * 2.2, -1.0, 1.0)
	var th := throttle if absf(diff) < 0.5 else (0.35 if absf(diff) < 1.2 else 0.0)
	# avoid ramming allies directly ahead
	var fwd := -tank.global_transform.basis.z
	for o: Tank in battle.tanks:
		if o == tank:
			continue
		var d := o.global_position - p
		if d.length() < 13.0 and d.normalized().dot(fwd) > 0.6:
			th = minf(th, 0.15)
			tank.in_steer = 1.0 if (o.global_position - p).cross(fwd).y > 0 else -1.0
	tank.in_throttle = th
	_unstuck(dt, th)


func _unstuck(dt: float, th: float) -> void:
	if absf(th) > 0.3 and absf(tank.speed) < 0.6 and tank.track_broken <= 0.0:
		stuck += dt
		if stuck > 2.2:
			stuck = 0.0
			reverse = randf_range(1.2, 2.2)
			reverse_steer = 1.0 if randf() < 0.5 else -1.0
			repath = 0.0
	else:
		stuck = maxf(0.0, stuck - dt * 0.5)


# ------------------------------------------------------------------ gunnery
func _gun(dt: float) -> void:
	tank.want_fire = false
	if target == null or not is_instance_valid(target) or not target.alive or not battle.is_spotted(target, tank.team):
		# look where we are going / towards the enemy base
		var fwd := -tank.global_transform.basis.z
		var look := tank.global_position + fwd * 120.0 + Vector3.UP * 2.0
		if mode != "advance" and goal != Vector3.ZERO:
			look = goal + Vector3.UP * 2.0
		tank.aim_point = tank.aim_point.lerp(look, clampf(dt * 2.0, 0.0, 1.0))
		return
	var tp := target.global_position + Vector3.UP * 1.4
	var dist := tank.global_position.distance_to(tp)
	var lead: Vector3 = target.velocity * (dist / float(tank.spec.shell_speed))
	aim_err_t -= dt
	if aim_err_t <= 0.0:
		aim_err_t = randf_range(1.2, 2.4)
		var base_err: float = [1.4, 0.8, 0.4][Game.difficulty]
		aim_err = Vector3(randf_range(-1, 1), randf_range(-0.5, 0.6), randf_range(-1, 1)) * base_err * (dist / 150.0)
	tank.aim_point = tp + lead + aim_err
	# reaction time after acquiring a target
	var react: float = [1.6, 1.0, 0.6][Game.difficulty]
	if target_time < react or tank.reload_left > 0.0:
		return
	var settle: float = [2.2, 1.5, 0.9][Game.difficulty]
	if tank.bloom > settle and dist > 60.0:
		return
	var mt := tank.muzzle_transform()
	var gdir := tank.gun_direction()
	var to := (tank.aim_point - mt.origin).normalized()
	if gdir.angle_to(to) > maxf(tank.dispersion_angle() * 1.5, 0.004):
		return
	# make sure the shot would hit the target first (no friendly fire, no hill in the way)
	var q := PhysicsRayQueryParameters3D.create(mt.origin, mt.origin + gdir * (dist + 10.0),
		Tank.LAYER_TERRAIN | Tank.LAYER_OBSTACLE | Tank.LAYER_ARMOR)
	var ex: Array[RID] = []
	for b: Node in tank.armor_bodies:
		ex.append(b.get_rid())
	q.exclude = ex
	var res := tank.get_world_3d().direct_space_state.intersect_ray(q)
	if res.is_empty():
		return
	var col: Object = res.collider
	if col and col.has_meta("tank") and col.get_meta("tank") == target:
		tank.want_fire = true
