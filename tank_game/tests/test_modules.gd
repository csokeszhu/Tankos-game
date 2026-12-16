extends Node
## Checks the tank/module data model and that every installed gun/turret combination
## produces the same muzzle geometry in the visual and render-free tank paths.
## Run with:  godot --headless --path tank_game res://tests/test_modules.tscn -- --no-profile


func _ready() -> void:
	_test_specs()
	_test_visual_parity()
	print("MODULE_TEST ok")
	get_tree().quit()


func _test_specs() -> void:
	assert(Game.TANK_BASE.size() == 8, "eight tanks should be defined")
	for id in ["pz1", "pz2", "pz3", "t26", "bt5", "t28"]:
		assert(Game.MODULES.has(id), "%s needs a module table" % id)
		var base := Game.build_spec(id, {})
		assert(absf(base.reload) > 0.0 and int(base.hp) > 0)
	var best := Game.build_spec("pz3", {"gun": "gun3", "turret": "turretB", "engine": "engineB", "tracks": "tracksB"})
	assert(best.pen == 90.0 and best.hp == 720.0 and best.fwd_speed == 42.0 and best.hull_traverse == 40.0)
	assert(best.armor.turret.front == 57.0 and best.armor.mantlet.front == 57.0)
	# Gun 3 does not fit the stock turret: normalisation must fall back to a fitting gun.
	var fixed := Game.build_spec("pz3", {"gun": "gun3", "turret": "turretA"})
	assert(fixed.loadout.turret == "turretA" and Game.gun_fits_turret("pz3", fixed.loadout.gun, "turretA"))
	assert(Game.build_spec("tiger").role == "heavy" and Game.build_spec("t34").role == "medium")
	assert(Game.tank_tier_label("pz1") == "I" and Game.tank_tier_label("tiger") == "*")
	# Module cost table and unlock chain.
	assert(Game.MODULE_COSTS[1]["turretB"].xp == 1200)
	assert(Game.MODULE_PREREQS["turretB"] == ["tracksB"])
	assert(Game.tank_research_info("pz2").xp == 4500 and Game.tank_research_info("t28").silver == 160000)
	print("MODULE_TEST specs ok")


func _test_visual_parity() -> void:
	var cases := [
		["pz1", {"gun": "gun1", "turret": "turretA", "engine": "engineA", "tracks": "tracksA"}],
		["pz1", {"gun": "gun2", "turret": "turretB", "engine": "engineA", "tracks": "tracksB"}],
		["pz1", {"gun": "gun3", "turret": "turretB", "engine": "engineB", "tracks": "tracksB"}],
		["pz2", {"gun": "gun3", "turret": "turretB", "engine": "engineB", "tracks": "tracksB"}],
		["pz3", {"gun": "gun1", "turret": "turretB", "engine": "engineB", "tracks": "tracksB"}],
		["t26", {"gun": "gun2", "turret": "turretB", "engine": "engineB", "tracks": "tracksB"}],
		["bt5", {"gun": "gun3", "turret": "turretB", "engine": "engineB", "tracks": "tracksB"}],
		["t28", {"gun": "gun2", "turret": "turretB", "engine": "engineB", "tracks": "tracksB"}],
		["tiger", {}],
		["t34", {}],
	]
	var xf := Transform3D(Basis(Vector3.UP, 0.4), Vector3(30, 2, -25))
	for c in cases:
		var id: String = c[0]
		var loadout: Dictionary = c[1]
		var vis := Tank.new()
		add_child(vis)
		vis.setup(id, 0, "visual", null, true, loadout)
		vis.set_physics_process(false)
		vis.global_transform = xf
		var sim := Tank.new()
		add_child(sim)
		sim.setup(id, 0, "sim", null, false, loadout)
		sim.set_physics_process(false)
		sim.global_transform = xf
		assert(_count_mesh_children(vis) > 0, "%s visual tank has no meshes" % id)
		assert(_geometry_count(sim) == 0, "%s sim tank must not create geometry" % id)
		assert(vis.spec.loadout == sim.spec.loadout)
		var turret_nodes := vis.model.find_children("Turret*", "", true, false)
		assert(turret_nodes.size() == 1, "%s should show exactly one turret, found %d" % [id, turret_nodes.size()])
		var barrel_nodes := vis.model.find_children("Barrel*", "", true, false)
		assert(barrel_nodes.size() == 1, "%s should show exactly one barrel, found %d" % [id, barrel_nodes.size()])
		var aim := xf.origin + Vector3(-20, 2.5, 35)
		vis.aim_point = aim
		sim.aim_point = aim
		for i in 160:
			vis._aim(0.05)
			sim._aim(0.05)
		var dv := vis.muzzle_transform().origin.distance_to(sim.muzzle_transform().origin)
		var dd := vis.gun_direction().distance_to(sim.gun_direction())
		assert(dv < 0.002, "%s %s muzzle mismatch %.4f" % [id, str(loadout), dv])
		assert(dd < 0.002, "%s %s gun direction mismatch %.4f" % [id, str(loadout), dd])
		vis.queue_free()
		sim.queue_free()
	print("MODULE_TEST parity ok (%d variants)" % cases.size())


func _count_mesh_children(n: Node) -> int:
	var total := 1 if n is MeshInstance3D else 0
	for c in n.get_children():
		total += _count_mesh_children(c)
	return total


func _geometry_count(n: Node) -> int:
	var total := 1 if n is GeometryInstance3D else 0
	for c in n.get_children():
		total += _geometry_count(c)
	return total
