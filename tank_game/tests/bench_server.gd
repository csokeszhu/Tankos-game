extends Node
## Dedicated-server simulation benchmark. Starts a 7v7 bot battle without sockets and lets
## PerfProbe print a report. Example:
##   godot --headless --path tank_game res://tests/bench_server.tscn -- --perf --perf-skip=3 --bench=15


func _ready() -> void:
	Net.dedicated = true
	Net.online = true
	Net.is_host = true
	var slots: Array = []
	for team in 2:
		for i in 7:
			slots.append({"team": team, "tank": "tiger" if i % 2 == 0 else "t34",
				"name": "Bot%d_%d" % [team, i], "peer": 0})
	Net.battle_config = {"slots": slots, "difficulty": 1}
	var battle := Node3D.new()
	battle.set_script(load("res://scripts/battle.gd"))
	add_child(battle)
	while not battle.ready_done:
		await get_tree().process_frame
	battle.countdown = 0.05
	print("BENCH_SERVER ready tanks=%d sim_only=%s" % [battle.tanks.size(), str(not battle.visual_world)])
