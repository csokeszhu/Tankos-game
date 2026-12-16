class_name Tank
extends CharacterBody3D
## A playable / AI tank. Model space (from the .glb): +X forward, +Y up, -Z = left side.
## The body itself uses Godot convention: forward = -Z.

signal died(tank: Tank, killer: Tank, ammo_rack: bool)

const NET_LOCAL := 0      # simulated on this machine (own tank, or bots on the host)
const NET_REMOTE := 1     # puppet driven by network states
const NET_BUF_CAP := 24
const NET_BUF_FIELDS := 9      # server time, position xyz, yaw, speed, yaw rate, turret yaw, gun pitch

var idx := -1
var owner_peer := 0
var net_mode := NET_LOCAL
var shot_seq := 0
var net_buf := PackedFloat32Array()
var net_head := 0
var net_count := 0
var puppet_prev_pos := Vector3.ZERO
var puppet_prev_yaw := 0.0
var puppet_init := false

const LAYER_TERRAIN := 1
const LAYER_OBSTACLE := 2
const LAYER_TANKBODY := 4
const LAYER_ARMOR := 8
const LAYER_FOLIAGE := 16

var spec: Dictionary
var data: Dictionary
var team := 0
var display_name := ""
var marker_label := ""
var is_player := false
var battle: Node = null
var controller: Object = null

# --- controller inputs
var in_throttle := 0.0
var in_steer := 0.0
var in_brake := false
var aim_point := Vector3.ZERO
var want_fire := false
var turret_locked := false

# --- state
var hp := 1000.0
var max_hp := 1000.0
var alive := true
var frozen := true
var speed := 0.0
var yaw_rate := 0.0
var reload_left := 0.0
var bloom := 2.0
var turret_yaw := 0.0
var gun_pitch := 0.0
var turret_rate := 0.0
var track_broken := 0.0
var damage_dealt := 0.0
var kills := 0
var shots := 0
var hits := 0
var assisted_damage := 0.0
var blocked_damage := 0.0
var capture_defense_points := 0
var spotted_by_enemy := 0.0      # >0 while an enemy sees this tank
var visible_to_player := true
var last_seen_pos := Vector3.ZERO
var last_seen_time := -100.0
var last_attacker: Tank = null

# --- nodes
var visual: Node3D
var model_root: Node3D
var model: Node3D
var hull_node: Node3D
var turret: Node3D
var mantlet: Node3D
var barrel: Node3D
var barrel_rest := Vector3.ZERO
var muzzle_local := Vector3.ZERO
var turret_node_name := "Turret"
var mantlet_node_name := "Mantlet"
var barrel_node_name := "Barrel"
var turret_pivot_pos := Vector3.ZERO
var gun_pivot_pos := Vector3.ZERO
var wheels: Array = []           # {node, rest, radius, side}
var links := {}                  # side -> {mm, rest(Array[Transform3D]), q(Array[Quaternion]), sign, offset}
var pitch := 0.15
var track_sep := 1.3
var hull_len := 6.0
var hull_width := 3.0
var armor_bodies: Array = []
var exhaust_fx: Array = []
var dust_fx: Array = []
var engine_player: AudioStreamPlayer3D
var track_player: AudioStreamPlayer3D
var fire_fx: Node3D = null
var has_visuals := true
var fog_hidden := false
var _presentation_active := true
var _los_query := PhysicsRayQueryParameters3D.new()

# --- suspension spring (visual)
var sp_pitch := 0.0
var sp_pitch_v := 0.0
var sp_roll := 0.0
var sp_roll_v := 0.0
var prev_speed := 0.0
var ground_basis := Basis()
var anim_lod_timer := 0.0
var wheel_angle := {"L": 0.0, "R": 0.0}
var dist_acc := {"L": 0.0, "R": 0.0}


func setup(p_spec_id: String, p_team: int, p_name: String, p_battle: Node, visuals := true, loadout: Dictionary = {}) -> void:
	spec = Game.build_spec(p_spec_id, loadout)
	has_visuals = visuals
	_presentation_active = visuals
	team = p_team
	display_name = p_name
	marker_label = "%s  %s" % [spec.name, display_name]
	battle = p_battle
	max_hp = spec.hp
	hp = max_hp
	var f := FileAccess.open(spec.data, FileAccess.READ)
	data = JSON.parse_string(f.get_as_text())
	_resolve_module_geometry()
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = LAYER_TANKBODY
	collision_mask = LAYER_OBSTACLE | LAYER_TANKBODY
	_los_query.collision_mask = LAYER_TERRAIN | LAYER_OBSTACLE | LAYER_FOLIAGE
	if has_visuals:
		_build_visual()
	else:
		_build_sim_pivots()
	_build_collision()
	if has_visuals:
		_build_fx()
		_build_audio()


## Pick the turret/mantlet/barrel nodes and their pivots described by the JSON module list.
## Special tanks have no module list and keep the original single Turret/Mantlet/Barrel setup.
func _resolve_module_geometry() -> void:
	turret_node_name = "Turret"
	mantlet_node_name = "Mantlet"
	barrel_node_name = "Barrel"
	var tp := vec(data.turret_pivot)
	var gp := vec(data.gun_pivot)
	var muzzle_vec := vec(data.muzzle)
	var mods: Dictionary = data.get("modules", {})
	if mods is Dictionary and not mods.is_empty():
		var lo: Dictionary = spec.get("loadout", Game.default_loadout(spec.id))
		var tkey := str(lo.get("turret", "turretA")).trim_prefix("turret")
		for t: Dictionary in mods.get("turrets", []):
			if str(t.get("key", "")) == tkey:
				turret_node_name = str(t.get("node", "Turret"))
				mantlet_node_name = str(t.get("mantlet", "Mantlet"))
				tp = vec(t.get("pivot", data.turret_pivot))
				gp = vec(t.get("gun_pivot", data.gun_pivot))
				break
		var gidx := int(str(lo.get("gun", "gun1")).trim_prefix("gun"))
		for g: Dictionary in mods.get("guns", []):
			if int(g.get("idx", 0)) == gidx:
				barrel_node_name = str(g.get("node", "Barrel"))
				var glen := float(g.get("length", 0.0))
				if glen > 0.0:
					muzzle_vec = gp + Vector3(glen, 0.0, 0.0)
				break
	turret_pivot_pos = tp
	gun_pivot_pos = gp
	muzzle_local = muzzle_vec - gp


## Minimal, render-free transform hierarchy for the dedicated server. Aiming, gun direction
## and muzzle position are derived from the same pivots as the visual hierarchy, but without
## meshes, materials, wheels, particles or audio nodes.
func _build_sim_pivots() -> void:
	# Empty transform parent used only for terrain-following pose; it holds no drawable nodes,
	# but keeps the hull/turret hit boxes aligned exactly like the visual tank.
	visual = Node3D.new()
	visual.name = "VisualPose"
	add_child(visual)
	model_root = Node3D.new()
	model_root.name = "ModelRoot"
	visual.add_child(model_root)
	model_root.rotation.y = PI / 2.0
	model = Node3D.new()
	model.name = "Model"
	model_root.add_child(model)
	hull_node = Node3D.new()
	hull_node.name = "Hull"
	model.add_child(hull_node)
	turret = Node3D.new()
	turret.name = "Turret"
	turret.position = turret_pivot_pos
	model.add_child(turret)
	mantlet = Node3D.new()
	mantlet.name = "Mantlet"
	mantlet.position = gun_pivot_pos - turret_pivot_pos
	turret.add_child(mantlet)
	barrel = Node3D.new()
	barrel.name = "Barrel"
	mantlet.add_child(barrel)
	# Dimensions used by movement/armour calculations (the visual builder computes the same).
	var zl := 0.0
	var zr := 0.0
	var cl := 0
	var cr := 0
	for w in data.wheels:
		if w.side == "L":
			zl += w.center[2]; cl += 1
		else:
			zr += w.center[2]; cr += 1
	track_sep = abs(zr / max(cr, 1) - zl / max(cl, 1)) * 0.5
	var hmin := vec(data.hull_min)
	var hmax := vec(data.hull_max)
	hull_len = hmax.x - hmin.x
	hull_width = abs(hmax.z - hmin.z)


# =========================================================================== construction
static func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _build_visual() -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	model_root = Node3D.new()
	model_root.name = "ModelRoot"
	model_root.rotation.y = PI / 2.0          # model +X -> body -Z
	visual.add_child(model_root)
	var scene: PackedScene = load(spec.model)
	model = scene.instantiate()
	model_root.add_child(model)
	var lite_path: String = str(spec.model).replace(".glb", "_lite.glb")
	if ResourceLoader.exists(lite_path):
		lite_model = (load(lite_path) as PackedScene).instantiate()
	_select_visual_modules()
	barrel_rest = barrel.position
	_build_wheel_batches()
	# track separation from wheel centres
	var zl := 0.0
	var zr := 0.0
	var cl := 0
	var cr := 0
	for w in data.wheels:
		if w.side == "L":
			zl += w.center[2]; cl += 1
		else:
			zr += w.center[2]; cr += 1
	track_sep = abs(zr / max(cr, 1) - zl / max(cl, 1)) * 0.5
	var hmin := vec(data.hull_min)
	var hmax := vec(data.hull_max)
	hull_len = hmax.x - hmin.x
	hull_width = abs(hmax.z - hmin.z)
	# track links: one MultiMesh per side. All link positions are precomputed for FRACS sub-steps
	# of one pitch (links are identical, so only the fractional offset matters); while driving we
	# just swap the MultiMesh buffer - no per-link work, no custom shader, original materials.
	pitch = float(data.pitch)
	var link_node: MeshInstance3D = model.find_child("Link", true, false)
	var link_mesh: Mesh = link_node.mesh
	link_node.queue_free()
	for side: String in ["L", "R"]:
		var bufs: Array = _link_buffers(side)
		var n: int = data.links[side].size()
		var mms := _lod_multimesh(link_mesh, _lite_mesh("Link"), n, bufs[0], "Track_" + side)
		links[side] = {"mms": mms, "bufs": bufs, "count": n, "sign": _link_sign(side), "offset": 0.0, "last": 0}
	if lite_model:
		lite_model.free()
		lite_model = null


## Tech-tree models carry every module variant (Turret_2, Mantlet_2, Barrel_2, Barrel_3).
## Keep only the installed turret and gun. The gun mesh is re-parented under the selected
## mantlet when the chosen combination is not its modelled default (e.g. 2 cm gun on Ausf. B).
func _select_visual_modules() -> void:
	hull_node = model.find_child("Hull", true, false)
	turret = model.find_child(turret_node_name, true, false)
	if turret == null:
		turret = model.find_child("Turret", true, false)
	mantlet = turret.find_child(mantlet_node_name, true, false) if turret else null
	if mantlet == null and turret:
		mantlet = turret.find_child("Mantlet", true, false)
	var all_barrels: Array[Node3D] = []
	for n in model.find_children("Barrel*", "MeshInstance3D", true, false):
		if n.name == "Barrel" or String(n.name).begins_with("Barrel_"):
			all_barrels.append(n)
	barrel = model.find_child(barrel_node_name, true, false) as Node3D
	if barrel == null and not all_barrels.is_empty():
		barrel = all_barrels[0]
	# Move the selected gun to the selected mantlet and zero its local transform.
	if barrel.get_parent() != mantlet:
		barrel.get_parent().remove_child(barrel)
		mantlet.add_child(barrel)
	barrel.position = Vector3.ZERO
	# Remove every other turret/mantlet/barrel variant so only the installed modules render
	# and receive collision shapes.
	var drop: Array[Node] = []
	for n in model.find_children("*", "", true, false):
		var nm := String(n.name)
		if n == barrel or n == turret or n == mantlet:
			continue
		if nm.begins_with("Turret") or nm.begins_with("Mantlet") or nm.begins_with("Barrel"):
			drop.append(n)
	for n in drop:
		if is_instance_valid(n) and n != barrel and n != turret and n != mantlet:
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	# The JSON pivot is authoritative; pivot positions in the GLB and data agree.
	turret.position = turret_pivot_pos
	mantlet.position = gun_pivot_pos - turret_pivot_pos


const FRACS := 24
const SPIN_STEPS := 120
static var _buf_cache := {}
static var _armor_shapes := {}


static func _xf_to_buf(arr: PackedFloat32Array, i: int, t: Transform3D) -> void:
	var o := i * 12
	arr[o] = t.basis.x.x; arr[o + 1] = t.basis.y.x; arr[o + 2] = t.basis.z.x; arr[o + 3] = t.origin.x
	arr[o + 4] = t.basis.x.y; arr[o + 5] = t.basis.y.y; arr[o + 6] = t.basis.z.y; arr[o + 7] = t.origin.y
	arr[o + 8] = t.basis.x.z; arr[o + 9] = t.basis.y.z; arr[o + 10] = t.basis.z.z; arr[o + 11] = t.origin.z


func _rest_links(side: String) -> Array:
	var rest: Array = []
	for m in data.links[side]:
		var b := Basis(Vector3(m[0], m[1], m[2]), Vector3(m[3], m[4], m[5]), Vector3(m[6], m[7], m[8]))
		rest.append(Transform3D(b.orthonormalized(), Vector3(m[9], m[10], m[11])))
	return rest


func _link_sign(side: String) -> float:
	var rest := _rest_links(side)
	var top := 0
	for i in rest.size():
		if rest[i].origin.y > rest[top].origin.y:
			top = i
	var nxt: int = (top + 1) % rest.size()
	return 1.0 if rest[nxt].origin.x > rest[top].origin.x else -1.0


func _link_buffers(side: String) -> Array:
	var key := "%s_links_%s" % [spec.id, side]
	if _buf_cache.has(key):
		return _buf_cache[key]
	var rest := _rest_links(side)
	var n := rest.size()
	var qs: Array = []
	for t: Transform3D in rest:
		qs.append(t.basis.get_rotation_quaternion())
	var bufs: Array = []
	for k in FRACS:
		var f := float(k) / FRACS
		var arr := PackedFloat32Array()
		arr.resize(n * 12)
		for i in n:
			var j := (i + 1) % n
			var o: Vector3 = rest[i].origin.lerp(rest[j].origin, f)
			var q: Quaternion = qs[i].slerp(qs[j], f)
			_xf_to_buf(arr, i, Transform3D(Basis(q), o))
		bufs.append(arr)
	_buf_cache[key] = bufs
	return bufs


## All road wheels / sprockets / idlers of one kind and side become one MultiMesh (1 draw call instead
## of up to 24 nodes). Their spin is precomputed in SPIN_STEPS steps and applied by swapping the buffer.
func _build_wheel_batches() -> void:
	var groups := {}
	for w in data.wheels:
		var n: MeshInstance3D = model.find_child(w.node, true, false)
		if n == null:
			continue
		var key := "%s_%s" % [w.kind, w.side]
		if not groups.has(key):
			groups[key] = {"mesh": n.mesh, "side": w.side, "radius": float(w.radius), "xf": [], "node": str(w.node)}
		groups[key].xf.append(n.transform)
		n.queue_free()
	for key in groups:
		var g: Dictionary = groups[key]
		var cache_key := "%s_wheels_%s" % [spec.id, key]
		var bufs: Array
		if _buf_cache.has(cache_key):
			bufs = _buf_cache[cache_key]
		else:
			bufs = []
			var cnt: int = g.xf.size()
			for k in SPIN_STEPS:
				var ang := TAU * k / SPIN_STEPS
				var rot := Basis(Vector3(0, 0, 1), ang)
				var arr := PackedFloat32Array()
				arr.resize(cnt * 12)
				for i in cnt:
					var t: Transform3D = g.xf[i]
					_xf_to_buf(arr, i, Transform3D(rot * t.basis, t.origin))
				bufs.append(arr)
			_buf_cache[cache_key] = bufs
		var mms := _lod_multimesh(g.mesh, _lite_mesh(g.node), g.xf.size(), bufs[0], "Wheels_" + key)
		wheels.append({"mms": mms, "bufs": bufs, "radius": g.radius, "side": g.side, "last": 0})

## Shared convex hit shapes: one set per tank type and installed turret/mantlet variant.
## Clients derive them from the live mesh instances, the render-free server from a temporary
## scene instance, and every tank of the same variant then shares the resource.
func _armor_cache_key() -> String:
	return "%s|%s|%s" % [spec.id, turret_node_name, mantlet_node_name]


func _cache_armor_from_nodes() -> void:
	var key := _armor_cache_key()
	if _armor_shapes.has(key):
		return
	var shapes := {}
	for pair in [["hull", hull_node], ["turret", turret], ["mantlet", mantlet]]:
		var node: Node = pair[1]
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			shapes[pair[0]] = (node as MeshInstance3D).mesh.create_convex_shape(true, true)
	_armor_shapes[key] = shapes


func _cache_armor_from_model() -> void:
	var key := _armor_cache_key()
	if _armor_shapes.has(key):
		return
	var packed: PackedScene = load(spec.model)
	var root := packed.instantiate()
	var node_names := {"hull": "Hull", "turret": turret_node_name, "mantlet": mantlet_node_name}
	var shapes := {}
	for part in node_names:
		var n := root.find_child(node_names[part], true, false) as MeshInstance3D
		if n != null and n.mesh != null:
			shapes[part] = n.mesh.create_convex_shape(true, true)
	_armor_shapes[key] = shapes
	root.free()


func _armor_body(mesh_node: Node3D, part: String) -> void:
	var shapes: Dictionary = _armor_shapes.get(_armor_cache_key(), {})
	var shape = shapes.get(part)
	if shape == null:
		return
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = LAYER_ARMOR
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.set_meta("tank", self)
	body.set_meta("part", part)
	mesh_node.add_child(body)
	armor_bodies.append(body)


func _build_collision() -> void:
	if has_visuals:
		_cache_armor_from_nodes()
	else:
		_cache_armor_from_model()
	_armor_body(hull_node, "hull")
	_armor_body(turret, "turret")
	_armor_body(mantlet, "mantlet")
	# movement box (raised above the ground so terrain bumps never snag it)
	var hmin := vec(data.hull_min)
	var hmax := vec(data.hull_max)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var bottom := 0.55
	box.size = Vector3(hull_width, hmax.y - bottom, hull_len * 0.96)
	cs.shape = box
	var cx := (hmin.x + hmax.x) * 0.5       # model forward offset -> body -Z
	cs.position = Vector3(0, bottom + box.size.y * 0.5, -cx)
	add_child(cs)


func _build_fx() -> void:
	for e in data.exhausts:
		var p: GPUParticles3D = FX.exhaust_emitter()
		model.add_child(p)
		p.visibility_range_end = 140.0
		p.position = vec(e)
		exhaust_fx.append(p)
	var hmin := vec(data.hull_min)
	for side: float in [-1.0, 1.0]:
		var d: GPUParticles3D = FX.dust_emitter()
		model.add_child(d)
		d.visibility_range_end = 110.0
		d.position = Vector3(hmin.x + 0.4, 0.15, side * track_sep)
		dust_fx.append(d)


func _build_audio() -> void:
	engine_player = AudioStreamPlayer3D.new()
	engine_player.stream = Sounds.loop("engine")
	engine_player.bus = "Engine"
	engine_player.unit_size = 12.0
	engine_player.max_distance = 260.0
	engine_player.volume_db = -6.0
	add_child(engine_player)
	track_player = AudioStreamPlayer3D.new()
	track_player.stream = Sounds.loop("tracks")
	track_player.bus = "SFX"
	track_player.unit_size = 10.0
	track_player.max_distance = 180.0
	track_player.volume_db = -40.0
	add_child(track_player)


func start_audio() -> void:
	engine_player.play()
	track_player.play()


## Called for enemy tanks when the fog-of-war state changes. A hidden tank keeps its
## network/simulation state and audible engine sound, but skips every visual update.
func set_hidden_in_fog(hidden: bool) -> void:
	if not has_visuals or visual == null or fog_hidden == hidden:
		return
	fog_hidden = hidden
	_presentation_active = not hidden
	anim_lod_timer = 0.0
	if hidden:
		for e: GPUParticles3D in exhaust_fx:
			e.emitting = false
		for d: GPUParticles3D in dust_fx:
			d.emitting = false
		visual.visible = false
	else:
		visual.visible = true
		# The tank was not drawn while hidden, so snap to the current pose instead of
		# interpolating from a stale one. The turret/gun angles are already up to date.
		_update_visual_pose(0.0, -global_transform.basis.z, true)
		_animate_tracks(0.0, 0.0, 0.0)


# =========================================================================== per frame
## dedicated server / headless: no visual-only animation, particles or sound
static var HEADLESS := DisplayServer.get_name() == "headless"
static var PROFILE := false
static var prof_us := 0


func _physics_process(dt: float) -> void:
	if not PROFILE:
		_physics_step(dt)
		return
	var t0 := Time.get_ticks_usec()
	_physics_step(dt)
	prof_us += Time.get_ticks_usec() - t0


func _physics_step(dt: float) -> void:
	if net_mode == NET_REMOTE:
		_puppet(dt)
		if reload_left > 0.0:
			reload_left = maxf(0.0, reload_left - dt)
		return
	if controller and alive:
		controller.update(self, dt)
	if frozen or not alive:
		in_throttle = 0.0
		in_steer = 0.0
		want_fire = false
	_drive(dt)
	if alive:
		_aim(dt)
		_update_bloom(dt)
		if reload_left > 0.0:
			reload_left = max(0.0, reload_left - dt)
		if track_broken > 0.0:
			track_broken = max(0.0, track_broken - dt)
		if want_fire and reload_left <= 0.0 and not frozen:
			fire()
	spotted_by_enemy = max(0.0, spotted_by_enemy - dt)


func _drive(dt: float) -> void:
	var maxf: float = spec.fwd_speed / 3.6
	var maxr: float = spec.rev_speed / 3.6
	var thr := in_throttle
	var steer := in_steer
	if track_broken > 0.0:
		thr = 0.0
		steer = 0.0
	var fwd := -global_transform.basis.z
	var tr: Node = battle.terrain
	var p := global_position
	var hf: float = tr.height_at(p.x + fwd.x * hull_len * 0.45, p.z + fwd.z * hull_len * 0.45)
	var hb: float = tr.height_at(p.x - fwd.x * hull_len * 0.45, p.z - fwd.z * hull_len * 0.45)
	var grade := (hf - hb) / (hull_len * 0.9)
	var target := thr * maxf if thr >= 0.0 else thr * maxr
	if in_brake:
		target = 0.0
	if target * signf(speed) > 0.0 and grade * signf(speed) > 0.02:
		target *= clampf(1.0 - abs(grade) * 2.2, 0.3, 1.0)
	elif grade * signf(speed) < -0.04:
		target *= 1.0 + min(abs(grade), 0.3)
	var acc: float = spec.accel
	if absf(target) < absf(speed) or target * speed < 0.0:
		acc = 7.0
	speed = move_toward(speed, target, acc * dt)
	var max_yaw := deg_to_rad(spec.hull_traverse) * lerpf(1.0, 0.65, clampf(absf(speed) / maxf, 0.0, 1.0))
	var yaw_target := steer * max_yaw
	yaw_rate = move_toward(yaw_rate, yaw_target, deg_to_rad(spec.hull_traverse) * 3.5 * dt)
	rotation.y += yaw_rate * dt
	fwd = -global_transform.basis.z
	var prev := global_position
	velocity = fwd * speed
	if absf(speed) > 0.01:
		move_and_slide()
		for i in get_slide_collision_count():
			var col := get_slide_collision(i).get_collider()
			if col and col.has_method("knock_down"):
				col.knock_down(fwd * signf(speed), self)
	var np := global_position
	np.y = tr.height_at(np.x, np.z)
	global_position = np
	var moved := np - prev
	moved.y = 0.0
	var real := moved.dot(fwd) / maxf(dt, 0.0001)
	speed = clampf(speed, real - 1.2, real + 1.2)
	# track side distances for animation
	var d := real * dt
	var turn := yaw_rate * dt * track_sep
	_animate_tracks(d + turn, d - turn, dt)   # right track faster when turning left
	_update_visual_pose(dt, fwd)


func _animate_tracks(dist_r: float, dist_l: float, dt: float) -> void:
	if HEADLESS or not has_visuals:
		return
	dist_acc["L"] += dist_l
	dist_acc["R"] += dist_r
	if not _presentation_active:
		return
	# animation LOD: far, invisible tanks update less often
	anim_lod_timer -= dt
	if anim_lod_timer > 0.0:
		return
	var cam := get_viewport().get_camera_3d()
	var far := 0.0
	if cam:
		var dcam := cam.global_position.distance_to(global_position)
		far = 0.0 if dcam < 70.0 else (0.05 if dcam < 160.0 else 0.15)
		if not visual.visible:
			far = 0.3
	anim_lod_timer = far
	for side: String in ["L", "R"]:
		var dd: float = dist_acc[side]
		dist_acc[side] = 0.0
		if absf(dd) < 0.00001:
			continue
		wheel_angle[side] -= dd
		var lk: Dictionary = links[side]
		lk.offset = fposmod(lk.offset + lk.sign * dd / pitch, float(lk.count))
		var fi := int(fposmod(lk.offset, 1.0) * FRACS) % FRACS
		if fi != lk.last:
			lk.last = fi
			for mm: MultiMesh in lk.mms:
				mm.buffer = lk.bufs[fi]
		for w: Dictionary in wheels:
			if w.side == side:
				var si := int(fposmod(wheel_angle[side] / w.radius, TAU) / TAU * SPIN_STEPS) % SPIN_STEPS
				if si != w.last:
					w.last = si
					for mm: MultiMesh in w.mms:
						mm.buffer = w.bufs[si]


func _update_visual_pose(dt: float, fwd: Vector3, snap := false) -> void:
	if visual == null:
		return
	var accel := _update_body_pose(dt, fwd, snap)
	if not has_visuals:
		return
	if not _presentation_active:
		_update_audio_players()
		return
	if HEADLESS:
		return
	# exhaust & dust intensity
	var load := clampf(absf(in_throttle) * 0.7 + absf(accel) * 0.15, 0.15, 1.0) if alive else 0.0
	var camv := get_viewport().get_camera_3d()
	var near_cam := camv == null or camv.global_position.distance_to(global_position) < 130.0
	for e: GPUParticles3D in exhaust_fx:
		e.amount_ratio = load
		e.emitting = alive and near_cam
	var dust := clampf((absf(speed) - 1.5) / 8.0, 0.0, 1.0)
	for d: GPUParticles3D in dust_fx:
		d.amount_ratio = max(dust, 0.001)
		d.emitting = dust > 0.02 and near_cam
	_update_audio_players()


## Terrain following, suspension and hull pose. This feeds the collision bodies as well as
## the rendered meshes, so it must run even when a tank is hidden by fog or has no visuals.
func _update_body_pose(dt: float, fwd: Vector3, snap := false) -> float:
	var tr: Node = battle.terrain
	var p := global_position
	var right := global_transform.basis.x
	var L := hull_len * 0.42
	var W := track_sep
	var hf: float = tr.height_at(p.x + fwd.x * L, p.z + fwd.z * L)
	var hb: float = tr.height_at(p.x - fwd.x * L, p.z - fwd.z * L)
	var hr: float = tr.height_at(p.x + right.x * W, p.z + right.z * W)
	var hl: float = tr.height_at(p.x - right.x * W, p.z - right.z * W)
	var f := (fwd * (2.0 * L) + Vector3.UP * (hf - hb)).normalized()
	var r := (right * (2.0 * W) + Vector3.UP * (hr - hl)).normalized()
	var up := r.cross(f).normalized()
	r = f.cross(up).normalized()
	var world := Basis(r, up, -f)
	var local := global_transform.basis.inverse() * world
	ground_basis = local.orthonormalized() if snap else ground_basis.slerp(local.orthonormalized(), clampf(dt * 10.0, 0.0, 1.0))
	# suspension springs driven by acceleration and turning
	var accel := 0.0 if snap else (speed - prev_speed) / maxf(dt, 0.0001)
	prev_speed = speed
	var tgt_pitch := clampf(accel * 0.012, -0.05, 0.05)
	var tgt_roll := clampf(-yaw_rate * absf(speed) * 0.006, -0.04, 0.04)
	if snap:
		sp_pitch = tgt_pitch
		sp_pitch_v = 0.0
		sp_roll = tgt_roll
		sp_roll_v = 0.0
	else:
		sp_pitch_v += ((tgt_pitch - sp_pitch) * 60.0 - sp_pitch_v * 7.0) * dt
		sp_pitch += sp_pitch_v * dt
		sp_roll_v += ((tgt_roll - sp_roll) * 50.0 - sp_roll_v * 6.0) * dt
		sp_roll += sp_roll_v * dt
	var avg := (hf + hb + hr + hl) * 0.25
	visual.basis = ground_basis * Basis.from_euler(Vector3(sp_pitch, 0.0, sp_roll))
	visual.position.y = (avg - p.y) if snap else lerpf(visual.position.y, avg - p.y, clampf(dt * 10.0, 0.0, 1.0))
	return accel


func _update_audio_players() -> void:
	if HEADLESS or engine_player == null or track_player == null:
		return
	if not engine_player.is_inside_tree():
		return
	# distant tanks: no engine/track audio (saves a lot of mixing work in the browser)
	var cam3 := get_viewport().get_camera_3d()
	var audible := alive and engine_player.is_inside_tree() and (cam3 == null or cam3.global_position.distance_to(global_position) < 170.0)
	if audible != engine_player.playing and battle != null:
		if audible:
			engine_player.play()
			track_player.play()
		else:
			engine_player.stop()
			track_player.stop()
	if alive:
		var maxf: float = spec.fwd_speed / 3.6
		var rpm := clampf(absf(speed) / maxf, 0.0, 1.0) * 0.6 + absf(in_throttle) * 0.35 + absf(yaw_rate) * 0.2
		engine_player.pitch_scale = spec.engine_pitch * (0.75 + rpm * 0.7)
		engine_player.volume_db = -9.0 + rpm * 7.0
		track_player.volume_db = linear_to_db(clampf(absf(speed) / 6.0 + absf(yaw_rate) * 0.6, 0.0005, 1.0)) - 6.0
		track_player.pitch_scale = 0.7 + clampf(absf(speed) / maxf, 0.0, 1.0) * 0.6


# =========================================================================== aiming & firing
func _aim(dt: float) -> void:
	if turret_locked:
		turret_rate = 0.0
		return
	# desired yaw in the model (hull) frame
	var inv := model.global_transform.affine_inverse()
	var local := inv * aim_point
	var tp := turret.position
	var dir := local - tp
	var want_yaw := atan2(-dir.z, dir.x)
	var max_step := deg_to_rad(spec.turret_traverse) * dt
	var dyaw := wrapf(want_yaw - turret_yaw, -PI, PI)
	var step := clampf(dyaw, -max_step, max_step)
	turret_yaw = wrapf(turret_yaw + step, -PI, PI)
	turret_rate = absf(step) / maxf(dt, 0.0001)
	turret.basis = Basis(Vector3.UP, turret_yaw)
	# gun pitch in the turret frame
	var tl := turret.global_transform.affine_inverse() * aim_point
	var gd := tl - mantlet.position
	var want_pitch := atan2(gd.y, Vector2(gd.x, gd.z).length())
	want_pitch = clampf(want_pitch, deg_to_rad(spec.elev_min), deg_to_rad(spec.elev_max))
	gun_pitch = move_toward(gun_pitch, want_pitch, deg_to_rad(12.0) * dt)
	mantlet.basis = Basis(Vector3(0, 0, 1), gun_pitch)


func _update_bloom(dt: float) -> void:
	var maxf: float = spec.fwd_speed / 3.6
	var target := absf(speed) / maxf * 2.6 + absf(yaw_rate) / deg_to_rad(spec.hull_traverse) * 1.8
	target += turret_rate / deg_to_rad(spec.turret_traverse) * 1.2
	if bloom > target:
		bloom = target + (bloom - target) * exp(-dt * 2.6 / spec.aim_time)
	else:
		bloom = lerpf(bloom, target, clampf(dt * 8.0, 0.0, 1.0))


func dispersion_angle() -> float:
	var spread: float = spec.dispersion / 100.0 * (1.0 + bloom)
	# Improved tracks reduce the moving dispersion penalty (the gun's base value is unchanged).
	if absf(speed) > 0.5:
		spread *= float(spec.get("moving_dispersion_mult", 1.0))
	return spread


func muzzle_transform() -> Transform3D:
	return barrel.global_transform.translated_local(muzzle_local)


func gun_direction() -> Vector3:
	return barrel.global_basis.x.normalized()


func fire() -> void:
	reload_left = spec.reload
	shots += 1
	var mt := muzzle_transform()
	var dir := gun_direction()
	var r := dispersion_angle() * clampf(absf(randfn(0.0, 0.45)), 0.0, 1.0)
	var phi := randf() * TAU
	var right := dir.cross(Vector3.UP).normalized()
	var upv := right.cross(dir).normalized()
	var sdir := (dir + (right * cos(phi) + upv * sin(phi)) * tan(r)).normalized()
	battle.spawn_shell(self, mt.origin + dir * 0.2, sdir * float(spec.shell_speed))
	bloom += 3.5
	shot_fx(mt.origin, dir)
	if is_player:
		battle.camera_shake(0.35)
		Sounds.play_ui(battle, "reload_start", -18.0)


## Purely visual/audio side of a shot (also used for remote tanks from network events).
func shot_fx(origin: Vector3, dir: Vector3) -> void:
	if not has_visuals:
		return
	var mt := muzzle_transform()
	mt.origin = origin
	# recoil animation
	var tw := create_tween()
	tw.tween_property(barrel, "position", barrel_rest - Vector3(spec.recoil, 0, 0), 0.05).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(barrel, "position", barrel_rest, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# hull rocks back against the gun direction
	var ld := global_transform.basis.inverse() * dir
	sp_pitch_v += -ld.z * 0.9
	sp_roll_v += ld.x * 0.7
	FX.muzzle_flash(battle, mt, float(spec.get("caliber", 0.0)) >= 70.0)
	FX.ground_blast(battle, global_position, battle.terrain)
	Sounds.play3d(battle, spec.gun_sound, mt.origin, 0.0, randf_range(0.95, 1.05), 600.0)


func can_see_point(p: Vector3) -> bool:
	var from := global_position + Vector3.UP * 2.6
	_los_query.from = from
	_los_query.to = p
	var res := get_world_3d().direct_space_state.intersect_ray(_los_query)
	return res.is_empty()


# =========================================================================== damage
func armor_at(part: String, world_normal: Vector3, world_pos: Vector3) -> Dictionary:
	var ref: Node3D = hull_node
	if part == "turret" or part == "mantlet":
		ref = turret
	var n := (ref.global_basis.inverse() * world_normal).normalized()
	var zone := "side"
	var h := Vector2(n.x, n.z)
	if h.length() < 0.28:
		zone = "roof"
	else:
		h = h.normalized()
		if h.x > 0.7:
			zone = "front"
		elif h.x < -0.7:
			zone = "rear"
	var value: float = spec.armor[part][zone]
	var track_hit := false
	if part == "hull" and zone == "side":
		var lp := model.global_transform.affine_inverse() * world_pos
		if lp.y < 1.05 and absf(lp.z) > track_sep - 0.45:
			track_hit = true
			value += 20.0
	return {"zone": zone, "armor": value, "track": track_hit}


func apply_damage(amount: float, attacker: Tank) -> void:
	if not alive:
		return
	last_attacker = attacker
	hp = max(0.0, hp - amount)
	battle.on_tank_damaged(self, attacker, amount)
	if hp <= 0.0:
		die(attacker, randf() < 0.3)
	else:
		# hit reaction
		sp_pitch_v += randf_range(-0.6, 0.6)
		sp_roll_v += randf_range(-0.6, 0.6)


func break_track() -> void:
	track_broken = 7.5
	speed *= 0.2


func die(killer: Tank, ammo_rack: bool) -> void:
	if not alive:
		return
	alive = false
	hp = 0.0
	speed = 0.0
	yaw_rate = 0.0
	visible_to_player = true
	if has_visuals and visual != null:
		set_hidden_in_fog(false)
		visual.visible = true
	if engine_player != null:
		engine_player.stop()
	if track_player != null:
		track_player.stop()
	if has_visuals:
		for e: GPUParticles3D in exhaust_fx:
			e.emitting = false
		for d: GPUParticles3D in dust_fx:
			d.emitting = false
	var center := global_position + Vector3.UP * 1.6
	if has_visuals:
		FX.explosion(battle, center, 1.0 if not ammo_rack else 1.8)
		Sounds.play3d(battle, "explosion", center, 4.0, randf_range(0.9, 1.05), 900.0)
		_darken(model)
		fire_fx = FX.wreck_fire(battle, self)
		if ammo_rack:
			_pop_turret()
	died.emit(self, killer, ammo_rack)


func _darken(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var base := mi.get_active_material(s)
			if base is BaseMaterial3D:
				var m: BaseMaterial3D = base.duplicate()
				m.albedo_color = Color(0.22, 0.2, 0.18)
				m.roughness = 1.0
				mi.set_surface_override_material(s, m)
	if n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		var src: Material = mmi.multimesh.mesh.surface_get_material(0) if mmi.multimesh and mmi.multimesh.mesh else null
		if src is BaseMaterial3D:
			var dm: BaseMaterial3D = src.duplicate()
			dm.albedo_color = Color(0.22, 0.2, 0.18)
			dm.roughness = 1.0
			mmi.material_override = dm
	for c in n.get_children():
		_darken(c)


func _pop_turret() -> void:
	var xf := turret.global_transform
	var rb := RigidBody3D.new()
	rb.mass = 8000.0
	rb.collision_layer = LAYER_OBSTACLE
	rb.collision_mask = LAYER_TERRAIN | LAYER_OBSTACLE
	battle.add_child(rb)
	rb.global_transform = xf
	turret.get_parent().remove_child(turret)
	rb.add_child(turret)
	turret.transform = Transform3D.IDENTITY
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 0.8, 2.2)
	cs.shape = box
	cs.position = Vector3(0, 0.4, 0)
	rb.add_child(cs)
	rb.linear_velocity = Vector3(randf_range(-3, 3), randf_range(11, 15), randf_range(-3, 3))
	rb.angular_velocity = Vector3(randf_range(-2.5, 2.5), randf_range(-1.5, 1.5), randf_range(-2.5, 2.5))
	FX.smoke_trail(rb)
	for b: Node in armor_bodies:
		if is_instance_valid(b) and b.get_meta("part") != "hull":
			b.collision_layer = 0

# =========================================================================== network puppet
## Store a snapshot sample in the fixed ring buffer. Samples are stamped with the server's
## simulation time, so playback speed does not depend on packet arrival jitter.
func push_state(server_t: float, p: Vector3, yaw: float, spd: float, yr: float, ty: float, gp: float) -> void:
	if net_buf.is_empty():
		net_buf.resize(NET_BUF_CAP * NET_BUF_FIELDS)
	if net_count > 0:
		var newest := (net_head + net_count - 1) % NET_BUF_CAP
		if server_t <= net_buf[newest * NET_BUF_FIELDS]:
			return
	var slot: int
	if net_count < NET_BUF_CAP:
		slot = (net_head + net_count) % NET_BUF_CAP
		net_count += 1
	else:
		slot = net_head
		net_head = (net_head + 1) % NET_BUF_CAP
	var o := slot * NET_BUF_FIELDS
	net_buf[o] = server_t
	net_buf[o + 1] = p.x
	net_buf[o + 2] = p.y
	net_buf[o + 3] = p.z
	net_buf[o + 4] = yaw
	net_buf[o + 5] = spd
	net_buf[o + 6] = yr
	net_buf[o + 7] = ty
	net_buf[o + 8] = gp


func _puppet(dt: float) -> void:
	if net_count == 0 or battle == null:
		return
	var rt: float = battle.net_playback_time()
	var buf := net_buf
	var f := NET_BUF_FIELDS
	var oldest := net_head
	var newest := (net_head + net_count - 1) % NET_BUF_CAP
	var t_old := buf[oldest * f]
	var t_new := buf[newest * f]
	var ai := oldest
	var bi := oldest
	var extrapolate := false
	if rt <= t_old:
		bi = oldest
	elif rt >= t_new:
		ai = newest
		bi = newest
		extrapolate = rt > t_new
	else:
		for i in range(net_count - 1):
			var i0 := (net_head + i) % NET_BUF_CAP
			var i1 := (i0 + 1) % NET_BUF_CAP
			if buf[i0 * f] <= rt and buf[i1 * f] >= rt:
				ai = i0
				bi = i1
				break
	var ao := ai * f
	var bo := bi * f
	var at := buf[ao]
	var bt := buf[bo]
	var k := 0.0
	if bt > at:
		k = clampf((rt - at) / (bt - at), 0.0, 1.0)
	var p := Vector3(buf[ao + 1], buf[ao + 2], buf[ao + 3]).lerp(Vector3(buf[bo + 1], buf[bo + 2], buf[bo + 3]), k)
	var yaw := lerp_angle(buf[ao + 4], buf[bo + 4], k)
	var spd := lerpf(buf[ao + 5], buf[bo + 5], k)
	var yr_now := lerpf(buf[ao + 6], buf[bo + 6], k)
	var tyaw := lerp_angle(buf[ao + 7], buf[bo + 7], k)
	var pitch := lerpf(buf[ao + 8], buf[bo + 8], k)
	if extrapolate and alive:
		# short extrapolation when packets are late
		var ext := minf(rt - t_new, 0.25)
		yaw += yr_now * ext
		p += Vector3(-sin(yaw), 0, -cos(yaw)) * spd * ext
	if not puppet_init:
		puppet_init = true
		puppet_prev_pos = p
		puppet_prev_yaw = yaw
	global_position = p
	rotation.y = yaw
	speed = spd
	yaw_rate = yr_now
	if alive:
		turret_yaw = tyaw
		gun_pitch = pitch
		turret.basis = Basis(Vector3.UP, turret_yaw)
		mantlet.basis = Basis(Vector3(0, 0, 1), gun_pitch)
	var fwd := -global_transform.basis.z
	velocity = fwd * speed
	var moved := p - puppet_prev_pos
	moved.y = 0.0
	var d := moved.dot(fwd)
	if absf(d) > 6.0:
		d = 0.0
	var turn := wrapf(yaw - puppet_prev_yaw, -PI, PI) * track_sep
	puppet_prev_pos = p
	puppet_prev_yaw = yaw
	in_throttle = clampf(speed / (float(spec.fwd_speed) / 3.6), -1.0, 1.0)
	_animate_tracks(d + turn, d - turn, dt)
	_update_visual_pose(dt, fwd)

# --- distance LOD for wheels and tracks: full detail up to LOD_DIST, light proxy beyond (no shadows)
const LOD_DIST := 70.0
var lite_model: Node = null


func _lite_mesh(node_name: String) -> Mesh:
	if lite_model == null:
		return null
	var n := lite_model.find_child(node_name, true, false) as MeshInstance3D
	return n.mesh if n else null


func _lod_multimesh(mesh: Mesh, lite: Mesh, count: int, buf: PackedFloat32Array, nm: String) -> Array:
	var out: Array = []
	for level in (2 if lite else 1):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh if level == 0 else lite
		mm.instance_count = count
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.name = nm + ("" if level == 0 else "_far")
		# wheels and tracks sit under the fenders: the hull's shadow covers theirs
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if lite:
			if level == 0:
				mmi.visibility_range_end = LOD_DIST
			else:
				mmi.visibility_range_begin = LOD_DIST
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(mmi)
		out.append(mm)
	return out
