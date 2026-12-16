extends Node
## Headless regression tests for the simulation/visual split and timestamped interpolation.
## Run with:  godot --headless --path tank_game res://tests/test_sim.tscn


class FakeBattle:
	extends Node
	var play_time := 0.0
	var terrain: Node = null
	func net_playback_time() -> float:
		return play_time


class FlatTerrain:
	extends Node
	func height_at(_x: float, _z: float) -> float:
		return 0.0


func _ready() -> void:
	_test_terrain_parity()
	_test_tank_parity()
	_test_interpolation()
	print("SIM_TEST ok")
	get_tree().quit()


func _test_terrain_parity() -> void:
	var vis := Node3D.new()
	vis.set_script(load("res://scripts/terrain.gd"))
	add_child(vis)
	vis.generate(false)
	var sim := Node3D.new()
	sim.set_script(load("res://scripts/terrain.gd"))
	add_child(sim)
	sim.generate(true)
	assert(vis.visual_only and not sim.visual_only)
	assert(vis.heights == sim.heights, "simulation-only terrain heights must match")
	assert(vis.obstacles.size() == sim.obstacles.size(), "obstacle count must match")
	for i in vis.obstacles.size():
		var a: Dictionary = vis.obstacles[i]
		var b: Dictionary = sim.obstacles[i]
		assert(a.p.distance_to(b.p) < 0.001 and absf(float(a.r) - float(b.r)) < 0.001,
			"obstacle %d differs between visual and simulation terrain" % i)
	assert(vis.astar.get_point_count() == sim.astar.get_point_count(), "AI navigation grid must match")
	assert(vis.house_rects.size() == sim.house_rects.size(), "house footprints must match")
	assert(sim.get_node_or_null("TerrainMesh") == null, "simulation-only terrain must not build a visual mesh")
	assert(sim.minimap_tex == null, "simulation-only terrain must not build the minimap texture")
	print("SIM_TEST terrain obstacles=%d nav=%d" % [sim.obstacles.size(), sim.astar.get_point_count()])


func _test_tank_parity() -> void:
	var xf := Transform3D(Basis(Vector3.UP, 0.7), Vector3(120, 0, -40))
	var vis := Tank.new()
	add_child(vis)
	vis.setup("tiger", 0, "visual", null, true)
	vis.global_transform = xf
	vis.set_physics_process(false)
	var sim := Tank.new()
	add_child(sim)
	sim.setup("tiger", 0, "sim", null, false)
	sim.global_transform = xf
	sim.set_physics_process(false)
	assert(not sim.has_visuals)
	# The sim-only tank has an empty pose parent for terrain-following hit boxes, but no drawable nodes.
	assert(_geometry_count(sim) == 0, "simulation-only tank must not create geometry nodes")
	assert(_geometry_count(vis) > 0, "visual tank should create geometry nodes")
	assert(vis.armor_bodies.size() == 3 and sim.armor_bodies.size() == 3,
		"both variants need hull/turret/mantlet hit bodies")
	var aim := xf.origin + Vector3(30, 2.2, 40)
	vis.aim_point = aim
	sim.aim_point = aim
	for i in 200:
		vis._aim(0.05)
		sim._aim(0.05)
	assert(vis.muzzle_transform().origin.distance_to(sim.muzzle_transform().origin) < 0.001,
		"muzzle positions must match between visual and simulation-only tanks")
	assert(vis.gun_direction().distance_to(sim.gun_direction()) < 0.001,
		"gun directions must match between visual and simulation-only tanks")
	print("SIM_TEST tank muzzle_delta=%.6f" % vis.muzzle_transform().origin.distance_to(sim.muzzle_transform().origin))
	vis.queue_free()
	sim.queue_free()


func _test_interpolation() -> void:
	var fb := FakeBattle.new()
	add_child(fb)
	fb.terrain = FlatTerrain.new()
	add_child(fb.terrain)
	var t := Tank.new()
	add_child(t)
	t.setup("t34", 0, "remote", fb, false)
	t.set_physics_process(false)
	t.net_mode = Tank.NET_REMOTE
	t.push_state(10.0, Vector3(0, 0, 0), 0.0, 10.0, 0.0, 0.0, 0.0)
	t.push_state(10.05, Vector3(5, 0, 0), 0.0, 10.0, 0.0, 0.0, 0.0)
	t.push_state(10.1, Vector3(10, 0, 0), 0.0, 10.0, 0.0, 0.0, 0.0)
	assert(t.net_count == 3, "three samples should be buffered")
	fb.play_time = 10.075
	t._puppet(1.0 / 60.0)
	assert(absf(t.global_position.x - 7.5) < 0.05, "interpolation at the midpoint should be 7.5 m")
	# Out-of-order samples must not rewind the buffer or corrupt the next sample slot.
	t.push_state(10.02, Vector3(999, 0, 0), 0.0, 0.0, 0.0, 0.0, 0.0)
	assert(t.net_count == 3, "late sample must be ignored")
	for i in 40:
		t.push_state(10.15 + i * 0.05, Vector3(11 + i, 0, 0), 0.0, 10.0, 0.0, 0.0, 0.0)
	assert(t.net_count == Tank.NET_BUF_CAP, "ring buffer capacity must stay bounded")
	assert(t.net_buf.size() == Tank.NET_BUF_CAP * Tank.NET_BUF_FIELDS, "ring buffer storage must be reused")
	fb.play_time = 10.15 + 39 * 0.05
	t._puppet(1.0 / 60.0)
	assert(absf(t.global_position.x - 50.0) < 0.1, "newest sample after wraparound should play")
	fb.queue_free()
	t.queue_free()


func _geometry_count(n: Node) -> int:
	var total := 1 if n is GeometryInstance3D else 0
	for c in n.get_children():
		total += _geometry_count(c)
	return total
