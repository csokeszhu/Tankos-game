extends Node3D
## WoT-style camera: third-person orbit (arcade) and gun-sight sniper mode with 2x/4x/8x zoom.

var cam: Camera3D
var battle: Node
var tank: Tank
var yaw := 0.0
var pitch := 0.25
var dist := 13.0
var sniper := false
var zoom := 2.0
var shake := 0.0
var aim_point := Vector3.ZERO
var aim_collider: Object = null
var aim_normal := Vector3.UP
var aim_dist := 100.0
var free_look_yaw := 0.0
var _aim_query := PhysicsRayQueryParameters3D.new()
var _aim_exclude: Array[RID] = []

const ARC_MIN := 6.5
const ARC_MAX := 30.0
const ZOOMS := [2.0, 4.0, 8.0]


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.1
	cam.far = 2200.0
	add_child(cam)
	cam.current = true
	_aim_query.collision_mask = Tank.LAYER_TERRAIN | Tank.LAYER_OBSTACLE | Tank.LAYER_ARMOR


func attach(t: Tank) -> void:
	tank = t
	yaw = t.rotation.y
	pitch = 0.22


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var sens := 0.0022 * Game.mouse_sensitivity
		if sniper:
			sens *= 1.6 / zoom * Game.sniper_sensitivity
		yaw -= event.relative.x * sens
		pitch += event.relative.y * sens
		if sniper:
			pitch = clampf(pitch, -0.5, 0.45)
		else:
			pitch = clampf(pitch, -0.35, 1.25)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_in()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_out()
	elif event.is_action_pressed("sniper"):
		set_sniper(not sniper)


func _zoom_in() -> void:
	if sniper:
		var i := ZOOMS.find(zoom)
		zoom = ZOOMS[mini(i + 1, ZOOMS.size() - 1)]
	elif dist <= ARC_MIN + 0.01:
		set_sniper(true)
	else:
		dist = maxf(ARC_MIN, dist - 2.5)


func _zoom_out() -> void:
	if sniper:
		var i := ZOOMS.find(zoom)
		if i <= 0:
			set_sniper(false)
		else:
			zoom = ZOOMS[i - 1]
	else:
		dist = minf(ARC_MAX, dist + 2.5)


func set_sniper(on: bool) -> void:
	if on == sniper:
		return
	sniper = on
	if on:
		zoom = 2.0
		pitch = clampf(-pitch * 0.15, -0.3, 0.3)
	else:
		pitch = 0.22
		dist = ARC_MIN + 2.0
	if tank:
		tank.visual.visible = not on or not tank.alive


func add_shake(a: float) -> void:
	shake = maxf(shake, a)


func _forward() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), -sin(pitch), -cos(yaw) * cos(pitch)).normalized()


func _process(dt: float) -> void:
	if tank == null:
		return
	if sniper and not tank.alive:
		set_sniper(false)
	var f := _forward()
	var pos: Vector3
	if sniper:
		pos = tank.mantlet.global_position + Vector3.UP * 0.55 - f * 0.2
		cam.fov = lerpf(cam.fov, 62.0 / zoom, clampf(dt * 12.0, 0.0, 1.0))
	else:
		var pivot := tank.global_position + Vector3.UP * 2.9
		pos = pivot - f * dist + Vector3.UP * 0.4
		var ground: float = battle.terrain.height_at(pos.x, pos.z) + 0.8
		if pos.y < ground:
			pos.y = ground
		cam.fov = lerpf(cam.fov, 72.0, clampf(dt * 8.0, 0.0, 1.0))
	var basis := Basis.looking_at(f, Vector3.UP)
	if shake > 0.001:
		var s := shake * shake
		basis = basis * Basis.from_euler(Vector3(randf_range(-1, 1) * 0.02 * s, randf_range(-1, 1) * 0.02 * s, randf_range(-1, 1) * 0.015 * s))
		pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.12 * s
		shake = maxf(0.0, shake - dt * 1.8)
	global_transform = Transform3D(basis, pos)
	cam.transform = Transform3D.IDENTITY
	_update_aim(pos, f)


func _update_aim(from: Vector3, f: Vector3) -> void:
	_aim_exclude.clear()
	_aim_exclude.append(tank.get_rid())
	for b: Node in tank.armor_bodies:
		if is_instance_valid(b):
			_aim_exclude.append(b.get_rid())
	var start := from + f * (0.5 if sniper else 3.0)
	_aim_query.from = start
	_aim_query.to = from + f * 1500.0
	_aim_query.exclude = _aim_exclude
	var res := get_world_3d().direct_space_state.intersect_ray(_aim_query)
	if res.is_empty():
		aim_point = from + f * 1500.0
		aim_collider = null
		aim_normal = Vector3.UP
	else:
		aim_point = res.position
		aim_collider = res.collider
		aim_normal = res.normal
	aim_dist = tank.global_position.distance_to(aim_point)
