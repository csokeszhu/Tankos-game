extends Node
## Profile, research/purchase and reward regression test. Uses a temporary profile file.
## Run with:  godot --headless --path tank_game res://tests/test_progression.tscn -- --no-profile


func _ready() -> void:
	# A project-local absolute path avoids the harness/user:// sandbox while still exercising
	# the real JSON save/load code (the web build uses user:// as usual).
	Game.profile_path = ProjectSettings.globalize_path("res://tests/profile_test_runner.json")
	Game.profile_enabled = true
	if FileAccess.file_exists(Game.profile_path):
		DirAccess.remove_absolute(Game.profile_path)
	Game.load_profile()
	_test_starting_profile()
	_test_research_and_purchase()
	_test_rewards()
	DirAccess.remove_absolute(Game.profile_path)
	print("PROGRESSION_TEST ok")
	get_tree().quit()


func _test_starting_profile() -> void:
	assert(Game.profile.silver == 20000)
	assert(Game.profile.free_xp == 0)
	for id in ["pz1", "t26", "tiger", "t34"]:
		assert(Game.owns_tank(id), "%s should be owned at the start" % id)
	for id in ["pz2", "pz3", "bt5", "t28"]:
		assert(not Game.owns_tank(id), "%s should be locked at the start" % id)
	assert(Game.get_loadout("pz1") == Game.BASE_LOADOUT)
	assert(Game.get_loadout("tiger") == {})
	# A saved selected tank that is no longer owned falls back to an owned tank.
	Game.selected_tank = "pz3"
	if not Game.owns_tank(Game.selected_tank):
		Game.selected_tank = Game._first_owned_tank()
	assert(Game.owns_tank(Game.selected_tank))
	print("PROGRESSION_TEST profile ok")


func _test_research_and_purchase() -> void:
	# Give the starter tank enough experience and money for the whole research path.
	var pz1 := Game.tank_state("pz1")
	pz1["xp"] = 20000
	Game.profile.silver = 500000
	assert(not Game.can_research_module("pz1", "turretB"), "turret B needs tracks B first")
	assert(Game.research_module("pz1", "tracksB"), "tracks B research should succeed")
	assert(Game.module_researched("pz1", "tracksB"))
	assert(Game.research_module("pz1", "turretB"), "turret B research should succeed after prerequisites")
	assert(Game.research_module("pz1", "gun3"), "gun 3 needs turret B")
	assert(not Game.module_bought("pz1", "gun3"), "research must not install a module for free")
	assert(Game.buy_module("pz1", "tracksB"))
	assert(Game.buy_module("pz1", "turretB"))
	assert(Game.buy_module("pz1", "gun3"))
	assert(Game.set_loadout_slot("pz1", "gun", "gun3"), "gun 3 should auto-install turret B")
	var lo := Game.get_loadout("pz1")
	assert(lo.gun == "gun3" and lo.turret == "turretB", "loadout should contain the installed modules")
	# Next tank research needs the previous tank's top turret.
	assert(Game.can_research_tank("pz2"), "Pz II should be researchable")
	assert(Game.research_tank("pz2"))
	assert(Game.tank_status("pz2") == "researched")
	assert(Game.can_buy_tank("pz2"))
	assert(Game.buy_tank("pz2"))
	assert(Game.owns_tank("pz2") and Game.get_loadout("pz2") == Game.BASE_LOADOUT)
	# Reloading must preserve research, ownership and loadout.
	Game.load_profile()
	assert(Game.owns_tank("pz2"))
	assert(Game.module_researched("pz1", "gun3") and Game.module_bought("pz1", "gun3"))
	assert(Game.get_loadout("pz1").gun == "gun3" and Game.get_loadout("pz1").turret == "turretB")
	print("PROGRESSION_TEST research ok")


func _test_rewards() -> void:
	var silver_before := int(Game.profile.silver)
	var xp_before := int(Game.tank_state("pz2").xp)
	var reward := Game.battle_reward("pz2", {
		"damage": 1000.0, "assisted": 200.0, "blocked": 100.0, "kills": 2,
		"shots": 4, "capture_defense": 0, "hp": 320.0, "max_hp": 420.0,
	}, "win")
	# 60 + 600 + 60 + 10 + 40 = 770 tank XP, x1.5 for the win = 1155; free XP 5% = 58.
	assert(reward.tank_xp == 1155, "unexpected tank XP: %s" % str(reward.tank_xp))
	assert(reward.free_xp == 58, "unexpected free XP: %s" % str(reward.free_xp))
	# Income 1000 + 1500 + 500 + 2500 = 5500; repair 100 x 1.5 = 150; ammo 4 x 10 = 40.
	assert(reward.gross_silver == 5500)
	assert(reward.repair == 150 and reward.ammo == 40)
	assert(reward.net_silver == 5310)
	assert(int(Game.profile.silver) > silver_before)
	assert(int(Game.tank_state("pz2").xp) >= xp_before + 1155)
	# A special tank gets x1.25 income and x4 repair, but no module research.
	Game.profile.silver = 10000
	var special := Game.battle_reward("t34", {
		"damage": 1000.0, "kills": 1, "shots": 2, "hp": 900.0, "max_hp": 1200.0,
	}, "lose")
	assert(special.gross_silver == 3438, "special income should include x1.25")
	assert(special.repair == 1200, "special repair should be lost HP x4")
	print("PROGRESSION_TEST rewards ok")
