extends RefCounted
## Keyboard + mouse control of the player's tank.

var rig: Node3D


func _init(p_rig: Node3D) -> void:
	rig = p_rig


func update(tank: Tank, _dt: float) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	tank.in_throttle = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	tank.in_steer = Input.get_action_strength("turn_left") - Input.get_action_strength("turn_right")
	tank.in_brake = Input.is_action_pressed("brake")
	tank.aim_point = rig.aim_point
	tank.turret_locked = captured and Input.is_action_pressed("lock_turret")
	tank.want_fire = captured and Input.is_action_pressed("fire")
