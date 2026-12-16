extends Node
## Builds a real Battle in dedicated-server mode without opening sockets and checks that
## no visual world/tank nodes are created. Run with:
##   godot --headless --path tank_game res://tests/test_dedicated.tscn


func _ready() -> void:
	Net.dedicated = true
	Net.online = true
	Net.is_host = true
	var slots: Array = []
	for i in 4:
		slots.append({"team": i % 2, "tank": "tiger" if i % 2 == 0 else "t34",
			"name": "Bot%d" % i, "peer": 0})
	Net.battle_config = {"slots": slots, "difficulty": 1}
	var battle := Node3D.new()
	battle.set_script(load("res://scripts/battle.gd"))
	add_child(battle)
	while not battle.ready_done:
		await get_tree().process_frame
	assert(not battle.visual_world, "dedicated server must use simulation-only mode")
	assert(battle.sun == null and battle.world_env == null, "server must not build environment")
	assert(battle.player == null and battle.rig == null and battle.hud == null,
		"server must not build local player presentation")
	assert(battle.terrain.get_node_or_null("TerrainMesh") == null, "server terrain must be render-free")
	assert(battle.tanks.size() == 4)
	for t: Tank in battle.tanks:
		assert(not t.has_visuals, "server tanks must be render-free")
		assert(_geometry_count(t) == 0, "server tanks must not create geometry nodes")
		assert(t.armor_bodies.size() == 3, "server tanks still need collision bodies")
		assert(t.engine_player == null, "server tanks must not create audio players")
	# The simulation loop must run without touching visual-only properties.
	await get_tree().create_timer(0.5).timeout
	print("DEDICATED_TEST ok tanks=%d obstacles=%d" % [battle.tanks.size(), battle.terrain.obstacles.size()])
	get_tree().quit()


func _geometry_count(n: Node) -> int:
	var total := 1 if n is GeometryInstance3D else 0
	for c in n.get_children():
		total += _geometry_count(c)
	return total
